///|
/// Pure MoonBit Multi-World Save Slot Manager (`SCG-001`).
///
/// Gives every world its own unique `world_id` (even when two worlds share the
/// exact same seed), performs strict one-way migration of legacy `selunecraft-save-v2`
/// saves via `WORLD_MIGRATED_KEY`, stages every write into a unique per-write buffer
/// key (`selunecraft:slot:<id>:w:<target_rev>:<nonce>`), enforces real expected
/// revision CAS checks on every write, and gates every index commit directly through
/// `@formal_kernels.slot_ab_commit_step` within the proved domain `0..=1_000_000`.

///|
pub const WORLD_INDEX_KEY : String = "selunecraft-worlds-v3"

///|
pub const WORLD_MIGRATED_KEY : String = "selunecraft:slots:migrated_v2"

///|
pub const LEGACY_SAVE_KEY : String = "selunecraft-save-v2"

///|
pub const WORLD_SLOT_PREFIX : String = "selunecraft-world-"

///|
pub const MAX_SLOT_REV : Int32 = 1000000

///|
pub(all) struct WorldSlotMeta {
  id : String
  name : String
  seed : String
  mode : String
  difficulty : String
  mut active_buf : Int32
  mut active_key : String
  mut rev : Int32
  mut updated_ms : Double
  mut voxel_edits : Int32
  mut inv_items : Int32
}

///|
pub(all) struct WorldIndex {
  version : Int32
  mut active_id : String
  mut next_seq : Int32
  slots : Array[WorldSlotMeta]
}

///|
#derive(Eq, Debug)
pub(all) enum SaveSlotStatus {
  Saved(Int32)
  QuotaError(String)
  RaceError(String)
}

///|
pub fn slot_buf_key(world_id : String, buf_idx : Int32) -> String {
  let suffix = if buf_idx == 1 { ":b" } else { ":a" }
  WORLD_SLOT_PREFIX + world_id + suffix
}

///|
let write_nonce_seq : Ref[Int32] = { val: 0, }

///|
let browser_session_tag : Ref[String] = { val: "", }

///|
fn get_browser_session_tag() -> String {
  if browser_session_tag.val.length() == 0 {
    let r1 = (@browser.random_f64() * 1000000000.0).to_int64()
    let r2 = (@browser.random_f64() * 1000000000.0).to_int64()
    browser_session_tag.val = "b" + r1.to_string() + "x" + r2.to_string()
  }
  browser_session_tag.val
}

///|
fn next_write_nonce(port : @browser.StoragePort) -> String {
  write_nonce_seq.val = write_nonce_seq.val + 1
  let seq = write_nonce_seq.val
  match port {
    LiveBrowser => {
      let ts = @browser.now_ms().to_int64()
      let salt = (@browser.random_f64() * 1000000.0).to_int64()
      get_browser_session_tag() +
      "-" +
      ts.to_string() +
      "-" +
      seq.to_string() +
      "-" +
      salt.to_string()
    }
    Mock(_) => "m-" + seq.to_string()
  }
}

///|
/// Builds a unique per-write staging buffer key so concurrent writers on the
/// same world slot never stage to or roll back each other's buffer key.
pub fn slot_write_buf_key(
  world_id : String,
  target_rev : Int32,
  nonce : String,
) -> String {
  "selunecraft:slot:" +
  world_id +
  ":w:" +
  target_rev.to_string() +
  ":" +
  nonce
}

///|
/// Builds a unique immutable per-commit metadata record key so concurrent writers
/// and readers can detect races and resolve a deterministic winner without
/// relying solely on a single mutable index key (`SCG-001`).
pub fn slot_commit_key(
  world_id : String,
  target_rev : Int32,
  nonce : String,
) -> String {
  "selunecraft:slot:" +
  world_id +
  ":c:" +
  target_rev.to_string() +
  ":" +
  nonce
}

///|
fn slot_commit_prefix(world_id : String) -> String {
  "selunecraft:slot:" + world_id + ":c:"
}

///|
fn slot_write_prefix(world_id : String) -> String {
  "selunecraft:slot:" + world_id + ":w:"
}

///|
fn parse_slot_key_rev(key : String, prefix : String) -> Int32? {
  if !key.has_prefix(prefix) {
    return None
  }
  let start = prefix.length()
  let len = key.length()
  if start >= len {
    return None
  }
  let mut i = start
  let mut acc = 0
  let mut digits = 0
  while i < len {
    let c = key[i].to_int()
    if c == 58 {
      if digits == 0 || i + 1 >= len {
        return None
      }
      return if acc >= 0 && acc <= MAX_SLOT_REV {
        Some(acc)
      } else {
        None
      }
    }
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10 + (c - 48)
    if acc > MAX_SLOT_REV {
      return None
    }
    digits = digits + 1
    i = i + 1
  }
  None
}

///|
fn parse_any_commit_key(key : String) -> (String, Int32)? {
  let head = "selunecraft:slot:"
  if !key.has_prefix(head) {
    return None
  }
  let start = head.length()
  let len = key.length()
  let mut sep = -1
  let mut i = start
  while i + 2 < len {
    if key[i].to_int() == 58 &&
      key[i + 1].to_int() == 99 &&
      key[i + 2].to_int() == 58 {
      sep = i
      break
    }
    i = i + 1
  }
  if sep <= start {
    return None
  }
  let wid_buf = StringBuilder(capacity=sep - start)
  for j in start..<sep {
    let c = key[j].to_int()
    if c <= 0 || (c >= 0xD800 && c <= 0xDFFF) {
      return None
    }
    wid_buf.write_char(c.unsafe_to_char())
  }
  let wid = wid_buf.to_string()
  match parse_slot_key_rev(key, slot_commit_prefix(wid)) {
    Some(rev) => Some((wid, rev))
    None => None
  }
}

///|
/// Strict deterministic total order for selecting the winning committed slot
/// metadata across concurrent commit records (`SCG-001`):
/// higher `rev` wins; same `rev` breaks ties by earlier `updated_ms`,
/// then lexicographically smaller `active_key`.
fn meta_beats(candidate : WorldSlotMeta, incumbent : WorldSlotMeta) -> Bool {
  if candidate.rev != incumbent.rev {
    return candidate.rev > incumbent.rev
  }
  if candidate.updated_ms != incumbent.updated_ms {
    return candidate.updated_ms < incumbent.updated_ms
  }
  candidate.active_key < incumbent.active_key
}

///|
fn default_world_index() -> WorldIndex {
  { version: 1, active_id: "", next_seq: 1, slots: [], }
}

///|
fn parse_world_slot_meta(j : Json) -> WorldSlotMeta? {
  match j {
    Object(m) => {
      let id = match m.get("id") {
        Some(String(s)) if s.length() > 0 => s
        _ => return None
      }
      let name = match m.get("name") {
        Some(String(s)) if s.length() > 0 => s
        _ => "World " + id
      }
      let seed = match m.get("seed") {
        Some(String(s)) if s.length() > 0 => s
        _ => "42"
      }
      let mode = match m.get("mode") {
        Some(String(s)) => s
        _ => "survival"
      }
      let difficulty = match m.get("difficulty") {
        Some(String(s)) => s
        _ => "moonmeadow"
      }
      let active_buf = match m.get("activeBuf") {
        Some(v) =>
          match json_exact_int(v) {
            Some(b) if b == 0 || b == 1 => b
            _ => return None
          }
        None => 0
      }
      let active_key = match m.get("activeKey") {
        Some(String(s)) if s.length() > 0 => s
        _ => slot_buf_key(id, active_buf)
      }
      // Strictly enforce formal contract revision domain `0 <= rev <= MAX_SLOT_REV`
      let rev = match m.get("rev") {
        Some(v) =>
          match json_exact_int(v) {
            Some(r) if r >= 0 && r <= MAX_SLOT_REV => r
            _ => return None
          }
        None => 0
      }
      let updated_ms = match m.get("updatedMs") {
        Some(v) => json_finite_double(v).unwrap_or(0.0)
        None => 0.0
      }
      let voxel_edits = match m.get("voxelEdits") {
        Some(v) => json_exact_int(v).unwrap_or(0)
        None => 0
      }
      let inv_items = match m.get("invItems") {
        Some(v) => json_exact_int(v).unwrap_or(0)
        None => 0
      }
      Some({
        id,
        name,
        seed,
        mode,
        difficulty,
        active_buf,
        active_key,
        rev,
        updated_ms,
        voxel_edits,
        inv_items,
      })
    }
    _ => None
  }
}

///|
pub fn parse_world_index_json(raw : String) -> WorldIndex? {
  let parsed = @json.parse(raw) catch { _ => return None }
  match parsed {
    Object(m) => {
      let version = match m.get("version") {
        Some(v) => json_exact_int(v).unwrap_or(1)
        None => 1
      }
      let active_id = match m.get("activeId") {
        Some(String(s)) => s
        _ => ""
      }
      let next_seq = match m.get("nextSeq") {
        Some(v) => json_exact_int(v).unwrap_or(1).max(1)
        None => 1
      }
      let slots : Array[WorldSlotMeta] = []
      match m.get("slots") {
        Some(Array(arr)) =>
          for item in arr {
            match parse_world_slot_meta(item) {
              Some(meta) => slots.push(meta)
              None => return None
            }
          }
        None => ()
        _ => return None
      }
      Some({ version, active_id, next_seq, slots, })
    }
    _ => None
  }
}

///|
fn write_world_slot_meta_json(buf : StringBuilder, s : WorldSlotMeta) -> Unit {
  let akey = if s.active_key.length() > 0 {
    s.active_key
  } else {
    slot_buf_key(s.id, s.active_buf)
  }
  buf.write_string("{\"id\":")
  write_json_str(buf, s.id)
  buf.write_string(",\"name\":")
  write_json_str(buf, s.name)
  buf.write_string(",\"seed\":")
  write_json_str(buf, s.seed)
  buf.write_string(",\"mode\":")
  write_json_str(buf, s.mode)
  buf.write_string(",\"difficulty\":")
  write_json_str(buf, s.difficulty)
  buf.write_string(",\"activeBuf\":")
  buf.write_string(s.active_buf.to_string())
  buf.write_string(",\"activeKey\":")
  write_json_str(buf, akey)
  buf.write_string(",\"rev\":")
  buf.write_string(s.rev.to_string())
  buf.write_string(",\"updatedMs\":")
  write_json_num3(buf, s.updated_ms)
  buf.write_string(",\"voxelEdits\":")
  buf.write_string(s.voxel_edits.to_string())
  buf.write_string(",\"invItems\":")
  buf.write_string(s.inv_items.to_string())
  buf.write_char('}')
}

///|
fn serialize_world_slot_meta_json(s : WorldSlotMeta) -> String {
  let buf = StringBuilder(capacity=192)
  write_world_slot_meta_json(buf, s)
  buf.to_string()
}

///|
pub fn serialize_world_index_json(idx : WorldIndex) -> String {
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"version\":")
  buf.write_string(idx.version.to_string())
  buf.write_string(",\"activeId\":")
  write_json_str(buf, idx.active_id)
  buf.write_string(",\"nextSeq\":")
  buf.write_string(idx.next_seq.to_string())
  buf.write_string(",\"slots\":[")
  for i in 0..<idx.slots.length() {
    if i > 0 {
      buf.write_char(',')
    }
    write_world_slot_meta_json(buf, idx.slots[i])
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
/// Inspects a `selunecraft-save/2` JSON string to extract summary metadata for slot indexing.
fn inspect_save_payload_meta(
  payload : String,
  fallback_id : String,
  fallback_name : String,
) -> WorldSlotMeta? {
  let parsed = @json.parse(payload) catch { _ => return None }
  match parsed {
    Object(m) => {
      match m.get("schema") {
        Some(String(sc)) if sc == SAVE_SCHEMA => ()
        _ => return None
      }
      let seed = match m.get("seed") {
        Some(String(s)) if s.length() > 0 => s
        Some(Number(n, ..)) => n.to_int64().to_string()
        _ => "42"
      }
      let mode = match m.get("mode") {
        Some(String(s)) => s
        _ => "survival"
      }
      let difficulty = match m.get("player") {
        Some(Object(pm)) =>
          match pm.get("difficulty") {
            Some(String(ds)) => ds
            _ => "moonmeadow"
          }
        _ => "moonmeadow"
      }
      let id = match m.get("world_id") {
        Some(String(s)) if s.length() > 0 => s
        _ =>
          if fallback_id.length() > 0 {
            fallback_id
          } else {
            "legacy-" + seed
          }
      }
      let name = match m.get("world_name") {
        Some(String(s)) if s.length() > 0 => s
        _ => fallback_name
      }
      let rev = match m.get("save_rev") {
        Some(v) =>
          match json_exact_int(v) {
            Some(r) if r >= 0 && r <= MAX_SLOT_REV => r
            _ => return None
          }
        None => 0
      }
      let voxel_edits = match m.get("voxel_delta") {
        Some(Array(arr)) => arr.length()
        _ => 0
      }
      let inv_items = match m.get("inventory") {
        Some(Array(arr)) => {
          let mut total = 0
          for e in arr {
            match e {
              Array(t) if t.length() >= 3 =>
                total = total + json_exact_int(t[2]).unwrap_or(0)
              _ => ()
            }
          }
          total
        }
        _ => 0
      }
      Some({
        id,
        name,
        seed,
        mode,
        difficulty,
        active_buf: 0,
        active_key: "",
        rev,
        updated_ms: @browser.now_ms(),
        voxel_edits,
        inv_items,
      })
    }
    _ => None
  }
}

///|
fn index_find_slot(idx : WorldIndex, world_id : String) -> Int32 {
  for i in 0..<idx.slots.length() {
    if idx.slots[i].id == world_id {
      return i
    }
  }
  -1
}

///|
fn is_key_referenced_by_index(idx : WorldIndex, key : String) -> Bool {
  if key.length() == 0 {
    return false
  }
  for s in idx.slots {
    if s.active_key == key || slot_buf_key(s.id, s.active_buf) == key {
      return true
    }
  }
  false
}

///|
fn keys_to_set(keys : Array[String]) -> Map[String, Bool] {
  let set : Map[String, Bool] = Map([])
  for k in keys {
    set[k] = true
  }
  set
}

///|
fn parse_commit_record_entry(
  port : @browser.StoragePort,
  key : String,
  key_set : Map[String, Bool],
) -> WorldSlotMeta? {
  let (wid, key_rev) = match parse_any_commit_key(key) {
    Some(pair) => pair
    None => return None
  }
  let raw = match port.get(key) {
    Some(r) => r
    None => return None
  }
  let parsed = @json.parse(raw) catch { _ => return None }
  match parse_world_slot_meta(parsed) {
    Some(meta) if meta.id == wid &&
      meta.rev == key_rev &&
      meta.active_key.length() > 0 &&
      key_set.contains(meta.active_key) => Some(meta)
    _ => None
  }
}

///|
/// Merges all valid immutable `:c:<rev>:<nonce>` commit records in `keys` into `idx`
/// without reading any payload buffers (`key_set.contains` verifies presence).
/// Returns `true` if `idx` changed.
fn merge_commit_records(
  port : @browser.StoragePort,
  idx : WorldIndex,
  keys : Array[String],
  exclude_commit_key~ : String = "",
) -> Bool {
  let key_set = keys_to_set(keys)
  let best_by_id : Map[String, WorldSlotMeta] = Map([])
  let commit_active_keys : Map[String, Bool] = Map([])
  let seen_ids : Array[String] = []
  for k in keys {
    if k == exclude_commit_key {
      continue
    }
    match parse_commit_record_entry(port, k, key_set) {
      Some(cm) => {
        commit_active_keys[cm.active_key] = true
        match best_by_id.get(cm.id) {
          Some(prev) =>
            if meta_beats(cm, prev) {
              best_by_id[cm.id] = cm
            }
          None => {
            seen_ids.push(cm.id)
            best_by_id[cm.id] = cm
          }
        }
      }
      None => ()
    }
  }
  let mut changed = false
  for wid in seen_ids {
    match best_by_id.get(wid) {
      Some(best_c) => {
        let pos = index_find_slot(idx, wid)
        if pos < 0 {
          idx.slots.push(best_c)
          changed = true
        } else {
          let cur = idx.slots[pos]
          if best_c.rev > cur.rev {
            idx.slots[pos] = best_c
            changed = true
          } else if best_c.rev == cur.rev && best_c.active_key != cur.active_key {
            if !key_set.contains(cur.active_key) {
              idx.slots[pos] = best_c
              changed = true
            } else if commit_active_keys.contains(cur.active_key) &&
              meta_beats(best_c, cur) {
              idx.slots[pos] = best_c
              changed = true
            }
          }
        }
      }
      None => ()
    }
  }
  if idx.next_seq <= idx.slots.length() {
    idx.next_seq = idx.slots.length() + 1
  }
  if idx.active_id == "" && !idx.slots.is_empty() {
    idx.active_id = idx.slots[0].id
  }
  changed
}

///|
/// Removes `key` from `port` ONLY if neither the persisted index nor any live
/// immutable commit record references `key`. Prevents any rollback or cleanup
/// from deleting a live winning buffer.
fn safe_remove_unreferenced_key(
  port : @browser.StoragePort,
  key : String,
) -> Unit {
  if key.length() == 0 {
    return
  }
  let keys = port.keys()
  let key_set = keys_to_set(keys)
  match port.get(WORLD_INDEX_KEY) {
    Some(raw) =>
      match parse_world_index_json(raw) {
        Some(cur_idx) =>
          if is_key_referenced_by_index(cur_idx, key) {
            return
          }
        None => return
      }
    None => ()
  }
  for k in keys {
    match parse_commit_record_entry(port, k, key_set) {
      Some(cm) if cm.active_key == key => return
      _ => ()
    }
  }
  let _ = port.remove(key)
}

///|
/// Loads the multi-world index from `port`, merging any immutable `:c:<rev>:<nonce>`
/// commit records and performing strict ONE-WAY migration of any pre-existing
/// legacy `selunecraft-save-v2` save into its own unique slot buffer (`SCG-001`).
/// Once migrated or once any v2/v3 slot index exists, `WORLD_MIGRATED_KEY` is
/// persisted and `LEGACY_SAVE_KEY` is never read again.
pub fn load_or_migrate_world_index(port : @browser.StoragePort) -> WorldIndex {
  let raw_idx = port.get(WORLD_INDEX_KEY)
  let already_migrated = port.get(WORLD_MIGRATED_KEY) is Some(_)
  let all_keys = port.keys()
  match raw_idx {
    Some(raw) => {
      if !already_migrated {
        let _ = port.set(WORLD_MIGRATED_KEY, "1")
      }
      let idx = parse_world_index_json(raw).unwrap_or(default_world_index())
      let _ = merge_commit_records(port, idx, all_keys)
      idx
    }
    None => {
      let idx = default_world_index()
      let merged_commits = merge_commit_records(port, idx, all_keys)
      if already_migrated || merged_commits {
        return idx
      }
      match port.get(LEGACY_SAVE_KEY) {
        Some(legacy_payload) if legacy_payload.contains(SAVE_SCHEMA) =>
          match
            inspect_save_payload_meta(
              legacy_payload, "", "Legacy Browser World",
            ) {
            Some(meta) =>
              if index_find_slot(idx, meta.id) < 0 {
                let key = slot_write_buf_key(
                  meta.id,
                  meta.rev,
                  next_write_nonce(port),
                )
                if port.set(key, legacy_payload) {
                  meta.active_key = key
                  idx.slots.push(meta)
                  if idx.active_id == "" {
                    idx.active_id = meta.id
                  }
                  if idx.next_seq <= idx.slots.length() {
                    idx.next_seq = idx.slots.length() + 1
                  }
                  if port.set(WORLD_INDEX_KEY, serialize_world_index_json(idx)) {
                    let _ = port.set(WORLD_MIGRATED_KEY, "1")
                  } else {
                    safe_remove_unreferenced_key(port, key)
                  }
                }
              }
            None => ()
          }
        _ => ()
      }
      idx
    }
  }
}

///|
let local_world_seq : Ref[Int32] = { val: 0, }

///|
/// Allocates a unique `(world_id, world_name)` guaranteed distinct from every
/// existing slot in `port` and across concurrent unsaved browser instances
/// opening the exact same seed before either saves (`SCG-001`, `C1`).
pub fn allocate_unique_world_identity_with_tag(
  port : @browser.StoragePort,
  seed_str : String,
  mode_name : String,
  instance_tag : String,
) -> (String, String) {
  let idx = load_or_migrate_world_index(port)
  let mut seq = idx.next_seq.max(local_world_seq.val + 1)
  let suffix = if instance_tag.length() > 0 { "-" + instance_tag } else { "" }
  let mut candidate_id = "w-" + seed_str + "-" + seq.to_string() + suffix
  while index_find_slot(idx, candidate_id) >= 0 {
    seq = seq + 1
    candidate_id = "w-" + seed_str + "-" + seq.to_string() + suffix
  }
  local_world_seq.val = seq
  let label_mode = if mode_name == "creative" { "Creative" } else { "Survival" }
  let name = label_mode + " #" + seq.to_string() + " (Seed " + seed_str + ")"
  (candidate_id, name)
}

///|
/// Allocates a unique `(world_id, world_name)` guaranteed distinct from every
/// existing slot in `port` and across concurrent fresh browser contexts (`SCG-001`).
pub fn allocate_unique_world_identity(
  port : @browser.StoragePort,
  seed_str : String,
  mode_name : String,
) -> (String, String) {
  let tag = match port {
    LiveBrowser =>
      if @browser.is_browser() {
        get_browser_session_tag()
      } else {
        ""
      }
    Mock(_) => ""
  }
  allocate_unique_world_identity_with_tag(port, seed_str, mode_name, tag)
}

///|
/// Atomically commits `payload_json` for `meta.id` using unique per-write staging
/// buffers (`:w:<rev>:<nonce>`), immutable per-commit records (`:c:<rev>:<nonce>`),
/// real expected-revision CAS checks, post-write TOCTOU healing, and authorization
/// directly driven by `@formal_kernels.slot_ab_commit_step` (`SCG-001`, `H5`, `C1`).
///
/// If staging fails (e.g. `QuotaExceededError`), index update fails, the expected
/// revision is stale or out of the formal domain `0..=1_000_000`, or a competing
/// writer commits before, during, or after our index write, ONLY this writer's own
/// unreferenced staging and commit keys are removed, any temporarily clobbered
/// index is healed to the winning commit, and the winning buffer stays intact.
pub fn save_world_slot_atomic(
  port : @browser.StoragePort,
  meta : WorldSlotMeta,
  payload_json : String,
  expected_rev? : Int32,
) -> SaveSlotStatus {
  let check_rev = match expected_rev {
    Some(r) => r
    None => meta.rev
  }
  if check_rev < 0 || check_rev > MAX_SLOT_REV {
    return RaceError(
      "Expected save revision is out of contract range (0..=1000000); prior save preserved.",
    )
  }
  if meta.rev < 0 || meta.rev > MAX_SLOT_REV {
    return RaceError(
      "Save revision is out of contract range (0..=1000000); prior save preserved.",
    )
  }
  // Ensure one-way legacy migration completes before taking our CAS snapshot
  let _ = load_or_migrate_world_index(port)
  let raw_before = port.get(WORLD_INDEX_KEY)
  let keys_before = port.keys()
  let idx = match raw_before {
    Some(r) =>
      match parse_world_index_json(r) {
        Some(parsed) => parsed
        None =>
          return RaceError(
            "Saved world index is invalid or out of revision range; prior storage preserved.",
          )
      }
    None => default_world_index()
  }
  let _ = merge_commit_records(port, idx, keys_before)
  let existing_pos = index_find_slot(idx, meta.id)
  let (prev_buf, prev_rev, prev_key) = if existing_pos >= 0 {
    let cur = idx.slots[existing_pos]
    let pk = if cur.active_key.length() > 0 {
      cur.active_key
    } else {
      slot_buf_key(cur.id, cur.active_buf)
    }
    (cur.active_buf, cur.rev, pk)
  } else {
    (1, 0, "")
  }
  if prev_buf < 0 || prev_buf > 1 || prev_rev < 0 || prev_rev >= MAX_SLOT_REV {
    return RaceError(
      "Save revision limit (1000000) reached or invalid slot state; prior save preserved.",
    )
  }
  if existing_pos >= 0 && prev_rev != check_rev {
    let (committed, _nb, _nr) = @formal_kernels.slot_ab_commit_step(
      prev_buf, prev_rev, 0, 0, 1,
    )
    if committed == 0 {
      return RaceError("Concurrent save detected; prior save preserved.")
    }
  }
  // Derive the planned transition `(planned_buf, planned_rev)` directly from the proved kernel
  let (plan_ok, planned_buf, planned_rev) = @formal_kernels.slot_ab_commit_step(
    prev_buf, prev_rev, 1, 1, 0,
  )
  if plan_ok == 0 || planned_rev > MAX_SLOT_REV {
    return RaceError(
      "Save revision contract rejected commit; prior save preserved.",
    )
  }
  // Stage payload into a unique per-write key so concurrent writers never collide
  let nonce = next_write_nonce(port)
  let stage_key = slot_write_buf_key(meta.id, planned_rev, nonce)
  let stage_ok = if port.set(stage_key, payload_json) { 1 } else { 0 }
  // Pre-commit check #1: detect racing index update or competing `:c:` record during staging
  let raw_now = port.get(WORLD_INDEX_KEY)
  let keys_after_stage = port.keys()
  let after_stage_set = keys_to_set(keys_after_stage)
  let commit_prefix = slot_commit_prefix(meta.id)
  let write_prefix = slot_write_prefix(meta.id)
  let mut raced_early = if raw_now != raw_before { 1 } else { 0 }
  if raced_early == 0 {
    for k in keys_after_stage {
      if parse_slot_key_rev(k, commit_prefix) is Some(r) && r >= planned_rev {
        if parse_commit_record_entry(port, k, after_stage_set) is Some(_) {
          raced_early = 1
          break
        }
      }
    }
  }
  // Evaluate proved commit contract BEFORE publishing commit record / index
  let (allow_commit, next_buf, next_rev) = @formal_kernels.slot_ab_commit_step(
    prev_buf, prev_rev, stage_ok, 1, raced_early,
  )
  if allow_commit == 0 ||
    next_buf != planned_buf ||
    next_rev != planned_rev ||
    next_rev > MAX_SLOT_REV {
    safe_remove_unreferenced_key(port, stage_key)
    if raced_early == 1 {
      return RaceError(
        "Browser save index changed concurrently; prior save preserved.",
      )
    }
    return QuotaError(
      "Could not write save (storage quota unavailable). Prior save preserved; export this world to a file.",
    )
  }
  let next_entry : WorldSlotMeta = {
    id: meta.id,
    name: meta.name,
    seed: meta.seed,
    mode: meta.mode,
    difficulty: meta.difficulty,
    active_buf: next_buf,
    active_key: stage_key,
    rev: next_rev,
    updated_ms: meta.updated_ms,
    voxel_edits: meta.voxel_edits,
    inv_items: meta.inv_items,
  }
  // Publish immutable per-commit record so concurrent writers can linearize deterministically
  let commit_key = slot_commit_key(meta.id, next_rev, nonce)
  let commit_json = serialize_world_slot_meta_json(next_entry)
  if !port.set(commit_key, commit_json) {
    safe_remove_unreferenced_key(port, stage_key)
    return QuotaError(
      "Could not write save commit record (storage quota unavailable). Prior save preserved; export this world to a file.",
    )
  }
  // Pre-index check #2: verify index unchanged and no competing `:c:` record beats us
  let raw_before_idx = port.get(WORLD_INDEX_KEY)
  let keys_before_idx = port.keys()
  let before_idx_set = keys_to_set(keys_before_idx)
  let mut raced_pre_idx = if raw_before_idx != raw_before { 1 } else { 0 }
  if raced_pre_idx == 0 {
    for k in keys_before_idx {
      if k == commit_key {
        continue
      }
      if parse_slot_key_rev(k, commit_prefix) is Some(r) && r >= next_rev {
        match parse_commit_record_entry(port, k, before_idx_set) {
          Some(cm) if meta_beats(cm, next_entry) => {
            raced_pre_idx = 1
            break
          }
          _ => ()
        }
      }
    }
  }
  if raced_pre_idx == 1 {
    let _ = port.remove(commit_key)
    safe_remove_unreferenced_key(port, stage_key)
    let (_c, _nb, _nr) = @formal_kernels.slot_ab_commit_step(
      prev_buf, prev_rev, stage_ok, 0, 1,
    )
    return RaceError(
      "Browser save index changed concurrently; prior save preserved.",
    )
  }
  let slot_pos = if existing_pos >= 0 {
    idx.slots[existing_pos] = next_entry
    existing_pos
  } else {
    let p = idx.slots.length()
    idx.slots.push(next_entry)
    p
  }
  idx.active_id = meta.id
  if idx.next_seq <= idx.slots.length() {
    idx.next_seq = idx.slots.length() + 1
  }
  let idx_json = serialize_world_index_json(idx)
  let index_ok = if port.set(WORLD_INDEX_KEY, idx_json) { 1 } else { 0 }
  if index_ok == 0 {
    let _ = port.remove(commit_key)
    safe_remove_unreferenced_key(port, stage_key)
    let (_c, _nb, _nr) = @formal_kernels.slot_ab_commit_step(
      prev_buf, prev_rev, stage_ok, 0, 0,
    )
    return QuotaError(
      "Could not update world index (storage quota unavailable). Prior save preserved; export this world to a file.",
    )
  }
  // Post-write verification: detect both post-write overwrites AND late TOCTOU races
  // that committed right before our `set(WORLD_INDEX_KEY)` executed (`C1`).
  if port.get(WORLD_INDEX_KEY) != Some(idx_json) {
    let _ = port.remove(commit_key)
    safe_remove_unreferenced_key(port, stage_key)
    let (_c, _nb, _nr) = @formal_kernels.slot_ab_commit_step(
      prev_buf, prev_rev, stage_ok, index_ok, 1,
    )
    return RaceError(
      "Browser save index changed concurrently; prior save preserved.",
    )
  }
  let keys_after_idx = port.keys()
  let after_idx_set = keys_to_set(keys_after_idx)
  let commit_active_after : Map[String, Bool] = Map([])
  let mut competing_winner : WorldSlotMeta? = None
  // 1. Check competing protocol `:c:` records for `meta.id` under strict total order `meta_beats`
  for k in keys_after_idx {
    if k == commit_key {
      continue
    }
    if parse_slot_key_rev(k, commit_prefix) is Some(r) && r >= next_rev {
      match parse_commit_record_entry(port, k, after_idx_set) {
        Some(cm) => {
          commit_active_after[cm.active_key] = true
          if meta_beats(cm, next_entry) {
            competing_winner = match competing_winner {
              Some(cur) if !meta_beats(cm, cur) => Some(cur)
              _ => Some(cm)
            }
          }
        }
        None => ()
      }
    }
  }
  // 2. Check newly-appeared external `:w:<r>:*` commits that arrived DURING `set(WORLD_INDEX_KEY)`
  for k in keys_after_idx {
    if k == stage_key ||
      before_idx_set.contains(k) ||
      commit_active_after.contains(k) {
      continue
    }
    if parse_slot_key_rev(k, write_prefix) is Some(k_rev) && k_rev >= next_rev {
      match port.get(k) {
        Some(wp) if wp.contains(SAVE_SCHEMA) =>
          match inspect_save_payload_meta(wp, meta.id, meta.name) {
            Some(wm) if wm.id == meta.id => {
              let eff_rev = if wm.rev >= k_rev { wm.rev } else { k_rev }
              if eff_rev >= next_rev && eff_rev <= MAX_SLOT_REV {
                wm.rev = eff_rev
                wm.active_key = k
                wm.active_buf = if eff_rev == next_rev {
                  next_buf
                } else {
                  (prev_buf + (eff_rev - prev_rev)) % 2
                }
                competing_winner = match competing_winner {
                  Some(cur) if !meta_beats(wm, cur) => Some(cur)
                  _ => Some(wm)
                }
              }
            }
            _ => ()
          }
        _ => ()
      }
    }
  }
  match competing_winner {
    Some(winner_meta) => {
      // We lost the late TOCTOU race: remove our commit record first, heal `WORLD_INDEX_KEY`
      // back to the winning commit (if nobody else overwrote it after us), and remove ONLY
      // our own unreferenced staging key.
      let _ = port.remove(commit_key)
      if port.get(WORLD_INDEX_KEY) == Some(idx_json) {
        idx.slots[slot_pos] = winner_meta
        let _ = merge_commit_records(
          port,
          idx,
          keys_after_idx,
          exclude_commit_key=commit_key,
        )
        let _ = port.set(WORLD_INDEX_KEY, serialize_world_index_json(idx))
      }
      safe_remove_unreferenced_key(port, stage_key)
      let (_c, _nb, _nr) = @formal_kernels.slot_ab_commit_step(
        prev_buf, prev_rev, stage_ok, index_ok, 1,
      )
      return RaceError(
        "Browser save index changed concurrently; prior save preserved.",
      )
    }
    None => ()
  }
  // Preserve concurrent commits made to OTHER world slots during our index write
  if merge_commit_records(port, idx, keys_after_idx) &&
    port.get(WORLD_INDEX_KEY) == Some(idx_json) {
    let _ = port.set(WORLD_INDEX_KEY, serialize_world_index_json(idx))
  }
  let (committed, final_buf, final_rev) = @formal_kernels.slot_ab_commit_step(
    prev_buf, prev_rev, stage_ok, index_ok, 0,
  )
  if committed == 0 || final_buf != next_buf || final_rev != next_rev {
    let _ = port.remove(commit_key)
    safe_remove_unreferenced_key(port, stage_key)
    return QuotaError(
      "Could not update world index (storage quota unavailable). Prior save preserved; export this world to a file.",
    )
  }
  // Persist one-way migration marker once any v2/v3 index is committed
  if port.get(WORLD_MIGRATED_KEY) is None {
    let _ = port.set(WORLD_MIGRATED_KEY, "1")
  }
  // Clean up superseded older `:c:<r>:*` records for this slot (`r < final_rev`)
  for k in keys_after_idx {
    if parse_slot_key_rev(k, commit_prefix) is Some(r) && r < final_rev {
      let _ = port.remove(k)
    }
  }
  // Reclaim ONLY the superseded previous buffer if it differs from the winning key
  if existing_pos >= 0 && prev_key.length() > 0 && prev_key != stage_key {
    safe_remove_unreferenced_key(port, prev_key)
  }
  Saved(final_rev)
}

///|
fn extract_payload_save_rev(payload : String) -> Int32? {
  let parsed = @json.parse(payload) catch { _ => return None }
  match parsed {
    Object(m) =>
      match m.get("save_rev") {
        Some(v) =>
          match json_exact_int(v) {
            Some(r) if r >= 0 && r <= MAX_SLOT_REV => Some(r)
            _ => None
          }
        None => None
      }
    _ => None
  }
}

///|
/// Reads a world slot's payload and its bound revision from a single already-loaded
/// index snapshot (`SCG-001`, `R1`). Prefers the payload's own valid embedded `save_rev`,
/// otherwise uses `meta.rev` captured from that exact snapshot without re-reading the index.
pub fn read_world_slot_snapshot_from_index(
  port : @browser.StoragePort,
  idx : WorldIndex,
  world_id : String,
) -> (String, Int32)? {
  let pos = index_find_slot(idx, world_id)
  if pos < 0 {
    return None
  }
  let meta = idx.slots[pos]
  let snapshot_rev = meta.rev
  let primary_key = if meta.active_key.length() > 0 {
    meta.active_key
  } else {
    slot_buf_key(meta.id, meta.active_buf)
  }
  let payload_opt = match port.get(primary_key) {
    Some(p) if p.contains(SAVE_SCHEMA) => Some(p)
    _ => {
      let compat_key = slot_buf_key(meta.id, meta.active_buf)
      if compat_key != primary_key {
        match port.get(compat_key) {
          Some(p) if p.contains(SAVE_SCHEMA) => Some(p)
          _ => None
        }
      } else {
        None
      }
    }
  }
  match payload_opt {
    Some(p) => {
      let bound_rev = match extract_payload_save_rev(p) {
        Some(r) => r
        None => snapshot_rev
      }
      Some((p, bound_rev))
    }
    None => None
  }
}

///|
/// Reads the world index ONCE, captures `(meta.active_key, meta.rev)` from that single
/// snapshot, reads the payload, and returns `(payload, bound_rev)` (`SCG-001`, `R1`).
pub fn read_world_slot_snapshot(
  port : @browser.StoragePort,
  world_id : String,
) -> (String, Int32)? {
  let idx = load_or_migrate_world_index(port)
  read_world_slot_snapshot_from_index(port, idx, world_id)
}

///|
/// Reads the currently committed readable save payload for `world_id` from `port`.
pub fn read_world_slot_payload(
  port : @browser.StoragePort,
  world_id : String,
) -> String? {
  match read_world_slot_snapshot(port, world_id) {
    Some((payload, _rev)) => Some(payload)
    None => None
  }
}

///|
/// Builds the pure-MoonBit HTML for the Saved Worlds list rendered inside `#title-overlay`.
pub fn render_world_list_html(idx : WorldIndex, active_id : String) -> String {
  if idx.slots.is_empty() {
    return "<div class=\"mbt-worlds-empty\">No saved browser worlds yet. Enter a world to create an independent save slot.</div>"
  }
  let buf = StringBuilder(capacity=512)
  buf.write_string("<div class=\"mbt-worlds-header\">Saved Worlds (")
  buf.write_string(idx.slots.length().to_string())
  buf.write_string(")</div><ul class=\"mbt-worlds-items\">")
  for s in idx.slots {
    let is_cur = s.id == active_id
    buf.write_string("<li class=\"mbt-world-row")
    if is_cur {
      buf.write_string(" is-active")
    }
    buf.write_string("\" data-world-id=\"")
    buf.write_string(@browser.html_escape(s.id))
    buf.write_string("\"><div class=\"mbt-world-meta\"><strong>")
    buf.write_string(@browser.html_escape(s.name))
    buf.write_string("</strong><span>Seed ")
    buf.write_string(@browser.html_escape(s.seed))
    buf.write_string(" &middot; ")
    buf.write_string(@browser.html_escape(s.mode))
    buf.write_string(" &middot; ")
    buf.write_string(s.voxel_edits.to_string())
    buf.write_string(" edits &middot; ")
    buf.write_string(s.inv_items.to_string())
    buf.write_string(" items</span></div><div class=\"mbt-world-actions\">")
    buf.write_string(
      "<button type=\"button\" class=\"mbt-btn-mini\" data-mbt-load-world=\"",
    )
    buf.write_string(@browser.html_escape(s.id))
    buf.write_string("\">Load</button>")
    buf.write_string(
      "<button type=\"button\" class=\"mbt-btn-mini\" data-mbt-export-world=\"",
    )
    buf.write_string(@browser.html_escape(s.id))
    buf.write_string("\">Export</button></div></li>")
  }
  buf.write_string("</ul>")
  buf.to_string()
}

///|
priv struct LegacyInspectionResult {
  snapshots : Array[WorldSnapshot]
  active_id : String
  next_seq : Int32
  unreadable : Array[LegacyUnreadableSlot]
}

///|
fn parse_ab_slot_world_id(key : String) -> String? {
  if !key.has_prefix(WORLD_SLOT_PREFIX) {
    return None
  }
  let suffix_len = 2
  let prefix_len = WORLD_SLOT_PREFIX.length()
  let len = key.length()
  if len <= prefix_len + suffix_len {
    return None
  }
  if !(key.has_suffix(":a") || key.has_suffix(":b")) {
    return None
  }
  let end = len - suffix_len
  let sb = StringBuilder(capacity=end - prefix_len)
  for i in prefix_len..<end {
    let c = key[i].to_int()
    if c <= 0 || (c >= 0xD800 && c <= 0xDFFF) {
      return None
    }
    sb.write_char(c.unsafe_to_char())
  }
  let wid = sb.to_string()
  if wid.length() > 0 {
    Some(wid)
  } else {
    None
  }
}

///|
fn build_migrated_snapshot(
  st : EngineState,
  id : String,
  name : String,
  rev : Int32,
  updated_ms : Double,
) -> WorldSnapshot {
  let clamped_rev = if rev < 0 {
    0
  } else if rev > MAX_SLOT_REV {
    MAX_SLOT_REV
  } else {
    rev
  }
  st.world_id = id
  st.world_name = name
  st.save_rev = clamped_rev
  let ts = if updated_ms > 0.0 && !updated_ms.is_nan() && !updated_ms.is_inf() {
    updated_ms
  } else {
    @browser.now_ms()
  }
  build_snapshot_from_engine(st, true, ts)
}

///|
/// Strictly read-only inspection of all legacy `localStorage` world saves (`SCJ-003`):
/// covers `selunecraft-worlds-v3`, immutable `:c:<rev>:<nonce>` commit records,
/// A/B slot fallback keys (`selunecraft-world-<id>:a` / `:b`), and `selunecraft-save-v2`.
/// NEVER writes to or deletes any key in `port`.
fn collect_legacy_local_storage_readonly(
  port : @browser.StoragePort,
) -> LegacyInspectionResult {
  let all_keys = @idb.sort_strings_lexical(port.keys())
  let unreadable : Array[LegacyUnreadableSlot] = []
  let snapshots : Array[WorldSnapshot] = []
  let recovered_ids : Map[String, Bool] = Map([])
  let reported_ids : Map[String, Bool] = Map([])

  // 1. Parse v3 world index (read-only; report corrupt index without losing commit/A-B/v2 recovery)
  let raw_idx = port.get(WORLD_INDEX_KEY)
  let idx = match raw_idx {
    Some(raw) =>
      match parse_world_index_json(raw) {
        Some(parsed) => parsed
        None => {
          unreadable.push({
            source_key: WORLD_INDEX_KEY,
            world_id: "",
            reason: "corrupt selunecraft-worlds-v3 index JSON",
          })
          default_world_index()
        }
      }
    None => default_world_index()
  }

  // 2. Merge immutable `:c:<rev>:<nonce>` commit records in memory (read-only)
  let _ = merge_commit_records(port, idx, all_keys)

  // Track any corrupt `:c:` commit keys so unreadable orphans are still reported
  let key_set = keys_to_set(all_keys)
  let bad_commit_keys : Array[(String, String)] = []
  for k in all_keys {
    match parse_any_commit_key(k) {
      Some((wid, _rev)) =>
        if parse_commit_record_entry(port, k, key_set) is None {
          bad_commit_keys.push((k, wid))
        }
      None => ()
    }
  }

  // 3. Recover each v3 / commit-record slot using primary key + A/B fallback buffers
  for meta in idx.slots {
    if recovered_ids.contains(meta.id) {
      continue
    }
    let primary_key = if meta.active_key.length() > 0 {
      meta.active_key
    } else {
      slot_buf_key(meta.id, meta.active_buf)
    }
    let candidate_keys : Array[String] = [primary_key]
    let ab_primary = slot_buf_key(meta.id, meta.active_buf)
    if ab_primary != primary_key {
      candidate_keys.push(ab_primary)
    }
    let ab_alt = slot_buf_key(meta.id, 1 - meta.active_buf)
    if ab_alt != primary_key && ab_alt != ab_primary {
      candidate_keys.push(ab_alt)
    }
    let mut found : WorldSnapshot? = None
    for ck_idx = 0; ck_idx < candidate_keys.length(); ck_idx = ck_idx + 1 {
      let ck = candidate_keys[ck_idx]
      match port.get(ck) {
        Some(payload) =>
          match decode_engine_state_internal(payload, None) {
            Some(st) => {
              let payload_rev = extract_payload_save_rev(payload)
              let preserved_rev = if ck_idx == 0 {
                match payload_rev {
                  Some(pr) => if pr > meta.rev { pr } else { meta.rev }
                  None => meta.rev
                }
              } else {
                match payload_rev {
                  Some(pr) if pr > 0 => pr
                  _ => meta.rev
                }
              }
              found = Some(
                build_migrated_snapshot(
                  st,
                  meta.id,
                  meta.name,
                  preserved_rev,
                  meta.updated_ms,
                ),
              )
              break
            }
            None => ()
          }
        None => ()
      }
    }
    match found {
      Some(snap) => {
        recovered_ids[meta.id] = true
        snapshots.push(snap)
      }
      None => {
        reported_ids[meta.id] = true
        unreadable.push({
          source_key: primary_key,
          world_id: meta.id,
          reason: "legacy slot payload missing or failed validation",
        })
      }
    }
  }

  // 4. Recover standalone A/B slot keys not already recovered via v3 index or commit records
  let ab_wids : Array[String] = []
  let ab_seen : Map[String, Bool] = Map([])
  for k in all_keys {
    match parse_ab_slot_world_id(k) {
      Some(wid) =>
        if !recovered_ids.contains(wid) && !ab_seen.contains(wid) {
          ab_seen[wid] = true
          ab_wids.push(wid)
        }
      None => ()
    }
  }
  for wid in ab_wids {
    let ka = slot_buf_key(wid, 0)
    let kb = slot_buf_key(wid, 1)
    let mut best_snap : WorldSnapshot? = None
    let mut first_bad_key = ""
    for k in [ka, kb] {
      match port.get(k) {
        Some(payload) =>
          match decode_engine_state_internal(payload, None) {
            Some(st) => {
              let fallback_name = "Recovered World " + wid
              let name = match inspect_save_payload_meta(payload, wid, fallback_name) {
                Some(pm) => pm.name
                None => fallback_name
              }
              let rev = extract_payload_save_rev(payload).unwrap_or(st.save_rev)
              let cand = build_migrated_snapshot(
                st,
                wid,
                name,
                rev,
                @browser.now_ms(),
              )
              best_snap = match best_snap {
                Some(prev) if prev.meta.rev >= cand.meta.rev => Some(prev)
                _ => Some(cand)
              }
            }
            None =>
              if first_bad_key.length() == 0 {
                first_bad_key = k
              }
          }
        None => ()
      }
    }
    match best_snap {
      Some(snap) => {
        recovered_ids[wid] = true
        snapshots.push(snap)
      }
      None =>
        if first_bad_key.length() > 0 && !reported_ids.contains(wid) {
          reported_ids[wid] = true
          unreadable.push({
            source_key: first_bad_key,
            world_id: wid,
            reason: "legacy A/B slot payload failed validation",
          })
        }
    }
  }

  // Report any corrupt `:c:` commit records whose world_id could not be recovered
  for pair in bad_commit_keys {
    let (ck, wid) = pair
    if !recovered_ids.contains(wid) && !reported_ids.contains(wid) {
      reported_ids[wid] = true
      unreadable.push({
        source_key: ck,
        world_id: wid,
        reason: "corrupt or orphaned legacy commit record",
      })
    }
  }

  // 5. Inspect legacy `selunecraft-save-v2` key when unmigrated or no v3/A-B slots were found
  let already_migrated_v2 = port.get(WORLD_MIGRATED_KEY) is Some(_)
  let should_check_v2 = !already_migrated_v2 ||
    (idx.slots.is_empty() && snapshots.is_empty())
  let mut legacy_v2_id = ""
  if should_check_v2 {
    match port.get(LEGACY_SAVE_KEY) {
      Some(legacy_payload) =>
        match decode_engine_state_internal(legacy_payload, None) {
          Some(st) => {
            let meta_info = inspect_save_payload_meta(
              legacy_payload, "", "Legacy Browser World",
            )
            let (wid, wname, wrev) = match meta_info {
              Some(pm) => (pm.id, pm.name, pm.rev)
              None => (st.world_id, "Legacy Browser World", st.save_rev)
            }
            if !recovered_ids.contains(wid) {
              recovered_ids[wid] = true
              legacy_v2_id = wid
              snapshots.push(
                build_migrated_snapshot(st, wid, wname, wrev, @browser.now_ms()),
              )
            }
          }
          None =>
            unreadable.push({
              source_key: LEGACY_SAVE_KEY,
              world_id: "",
              reason: "legacy selunecraft-save-v2 payload failed validation",
            })
        }
      None => ()
    }
  }

  let active_id = if idx.active_id.length() > 0 &&
    recovered_ids.contains(idx.active_id) {
    idx.active_id
  } else if legacy_v2_id.length() > 0 && recovered_ids.contains(legacy_v2_id) {
    legacy_v2_id
  } else if !snapshots.is_empty() {
    snapshots[0].meta.id
  } else {
    ""
  }
  let next_seq = idx.next_seq.max(snapshots.length() + 1)
  { snapshots, active_id, next_seq, unreadable }
}
