///|
/// Authoritative v2-to-v3 save migration (`SC3-A-018`).
/// Copies v2 generated terrain and voxel edits directly into v3 chunk records,
/// preserves player state and inventory, keeps the source save intact until the
/// destination validates, and reopens the prior committed revision if interrupted.

///|
#derive(Eq, Debug)
pub(all) struct MigratedPlayerState {
  x : Double
  y : Double
  z : Double
  yaw : Double
  pitch : Double
  health : Int32
  hunger : Int32
  oxygen : Int32
  difficulty : String
}

///|
#derive(Eq, Debug)
pub(all) struct MigratedInvSlot {
  slot : Int32
  item_key : String
  count : Int32
  durability : Int32
}

///|
#derive(Eq, Debug)
pub(all) struct MigratedWorld {
  world_id : String
  world_name : String
  seed : UInt64
  source_save_rev : Int64
  tod : Double
  lunar_phase : Int32
  day_length_s : Int32
  player : MigratedPlayerState
  inventory : Array[MigratedInvSlot]
  chunks : Map[StoreChunkKey, Bytes]
  world_hash : UInt64
  validated : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct V2MigrationReceipt {
  world_id : String
  committed_rev : Int64
  migrated_chunks : Int32
  world_hash : UInt64
  source_released : Bool
}

///|
fn parse_decimal_u64(s : String) -> Result[UInt64, String] {
  if s.length() == 0 {
    return Err("empty seed string")
  }
  let mut acc : UInt64 = 0UL
  for i in 0..<s.length() {
    let ch = s[i]
    if ch < '0' || ch > '9' {
      return Err("non-digit character in seed: " + s)
    }
    let digit = (ch.to_int() - '0'.to_int()).to_uint64()
    acc = acc * 10UL + digit
  }
  Ok(acc)
}

///|
fn json_get_double(
  obj : Map[String, Json],
  key : String,
  fallback : Double,
) -> Result[Double, String] {
  match obj.get(key) {
    None => Ok(fallback)
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() {
        Err("non-finite numeric field: " + key)
      } else {
        Ok(n)
      }
    _ => Err("expected number for field: " + key)
  }
}

///|
fn json_get_int(
  obj : Map[String, Json],
  key : String,
  fallback : Int32,
) -> Result[Int32, String] {
  match obj.get(key) {
    None => Ok(fallback)
    Some(Number(n, ..)) =>
      if n.is_nan() || n.is_inf() {
        Err("non-finite integer field: " + key)
      } else {
        Ok(n.to_int())
      }
    _ => Err("expected integer for field: " + key)
  }
}

///|
fn json_get_string(
  obj : Map[String, Json],
  key : String,
  fallback : String,
) -> Result[String, String] {
  match obj.get(key) {
    None => Ok(fallback)
    Some(String(s)) => Ok(s)
    _ => Err("expected string for field: " + key)
  }
}

///|
fn parse_migrated_player(
  obj : Map[String, Json],
) -> Result[MigratedPlayerState, String] {
  let p_obj = match obj.get("player") {
    Some(Object(m)) => m
    _ => return Err("missing or invalid player object in v2 save")
  }
  let x = match json_get_double(p_obj, "x", 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let y = match json_get_double(p_obj, "y", 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let z = match json_get_double(p_obj, "z", 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let yaw = match json_get_double(p_obj, "yaw", 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let pitch = match json_get_double(p_obj, "pitch", 0.0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let health = match json_get_int(p_obj, "health", 20) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let hunger = match json_get_int(p_obj, "hunger", 20) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let oxygen = match json_get_int(p_obj, "oxygen", 10) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let difficulty = match json_get_string(p_obj, "difficulty", "normal") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({ x, y, z, yaw, pitch, health, hunger, oxygen, difficulty })
}

///|
fn parse_migrated_inventory(
  obj : Map[String, Json],
) -> Result[Array[MigratedInvSlot], String] {
  let out : Array[MigratedInvSlot] = []
  match obj.get("inventory") {
    None => return Ok(out)
    Some(Array(items)) =>
      for entry in items {
        match entry {
          Array(
            [
              Number(slot_n, ..),
              String(item_key),
              Number(count_n, ..),
              Number(dur_n, ..),
            ]
          ) =>
            out.push({
              slot: slot_n.to_int(),
              item_key,
              count: count_n.to_int(),
              durability: dur_n.to_int(),
            })
          _ => return Err("malformed inventory tuple in v2 save")
        }
      }
    _ => return Err("invalid inventory field in v2 save")
  }
  Ok(out)
}

///|
/// Migrates a valid `selunecraft-save/2` JSON document into v3 chunks (`SC3-A-018`).
/// Copies the exact v2 generated terrain plus all v2 voxel edits into binary
/// chunk payloads without invoking any v3 terrain generator.
pub fn migrate_v2(save : Json) -> Result[MigratedWorld, String] {
  let obj = match save {
    Object(m) => m
    _ => return Err("v2 save root must be a JSON object")
  }
  match obj.get("schema") {
    Some(String(s)) if s == SAVE_SCHEMA => ()
    Some(String(other)) => return Err("unsupported save schema: " + other)
    _ => return Err("missing schema field in v2 save")
  }
  let world_id = match json_get_string(obj, "world_id", "migrated-v2") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let world_name = match json_get_string(obj, "world_name", "Migrated World") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let save_rev = match json_get_int(obj, "save_rev", 1) {
    Ok(v) => v.to_int64()
    Err(e) => return Err(e)
  }
  let seed = match obj.get("seed") {
    Some(String(s)) =>
      match parse_decimal_u64(s) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
    Some(Number(n, ..)) =>
      if n < 0.0 || n.is_nan() || n.is_inf() {
        return Err("invalid numeric seed in v2 save")
      } else {
        n.to_uint64()
      }
    _ => return Err("missing or invalid seed in v2 save")
  }
  let tod = match json_get_double(obj, "tod", 0.28) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let lunar_phase = match json_get_int(obj, "lunar_phase", 0) {
    Ok(v) =>
      (v % @survival.LUNAR_PHASES + @survival.LUNAR_PHASES) %
      @survival.LUNAR_PHASES
    Err(e) => return Err(e)
  }
  let (day_length_s, _) = load_day_length(save)
  let player = match parse_migrated_player(obj) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let inventory = match parse_migrated_inventory(obj) {
    Ok(inv) => inv
    Err(e) => return Err(e)
  }
  // Reconstruct exact v2 terrain deterministically from the v2 generator
  let v2_world = @world.World::generate(seed)
  match obj.get("voxel_delta") {
    None => ()
    Some(Array(deltas)) =>
      for entry in deltas {
        match entry {
          Array([Number(vidx_n, ..), Number(bid_n, ..), Number(meta_n, ..)]) => {
            let vidx = vidx_n.to_int()
            let bid = bid_n.to_int()
            let meta = meta_n.to_int()
            let (wx, wy, wz) = @world.unpack_voxel_index(vidx)
            if !v2_world.set_block_with_meta(wx, wy, wz, bid, meta) {
              return Err(
                "voxel_delta coordinate or block out of bounds at index " +
                vidx.to_string(),
              )
            }
          }
          _ => return Err("malformed voxel_delta entry in v2 save")
        }
      }
    _ => return Err("invalid voxel_delta field in v2 save")
  }
  let world_hash = v2_world.world_hash()
  // Copy all 7x7 = 49 v2 chunks into v3 chunk records and validate every binary payload
  let chunks : Map[StoreChunkKey, Bytes] = Map([])
  for cz in 0..<@world.WORLD_CHUNKS_Z {
    for cx in 0..<@world.WORLD_CHUNKS_X {
      let cidx = cz * @world.WORLD_CHUNKS_X + cx
      let ch = v2_world.chunks[cidx]
      let encoded = encode_chunk_binary(ch)
      match validate_chunk_binary(encoded) {
        Ok(_) => chunks.set({ cx, cz }, encoded)
        Err(err) =>
          return Err(
            "migrated chunk (" +
            cx.to_string() +
            "," +
            cz.to_string() +
            ") failed validation: " +
            err,
          )
      }
    }
  }
  Ok({
    world_id,
    world_name,
    seed,
    source_save_rev: save_rev,
    tod,
    lunar_phase,
    day_length_s,
    player,
    inventory,
    chunks,
    world_hash,
    validated: true,
  })
}

///|
/// Extracts a block id at world coordinates `(x, y, z)` from a `MigratedWorld`
/// by decoding the owning migrated v3 chunk payload (`SC3-A-018`).
pub fn MigratedWorld::get_block(
  self : MigratedWorld,
  x : Int32,
  y : Int32,
  z : Int32,
) -> Int32? {
  if y < 0 || y >= @world.CHUNK_H {
    return None
  }
  let cx = x / @world.CHUNK_W
  let cz = z / @world.CHUNK_D
  let lx = x % @world.CHUNK_W
  let lz = z % @world.CHUNK_D
  if lx < 0 || lz < 0 {
    return None
  }
  match self.chunks.get({ cx, cz }) {
    None => None
    Some(encoded) =>
      match decode_chunk_binary(cx, cz, encoded) {
        Ok(ch) => {
          let idx = (y * @world.CHUNK_D + lz) * @world.CHUNK_W + lx
          Some(ch.blocks[idx].to_int() & 0xFF)
        }
        Err(_) => None
      }
  }
}

///|
/// Crash-safe transactional migration session (`SC3-A-018`).
/// Keeps `source_save` intact until every migrated chunk is durably written and
/// verified in `dest_store`; if interrupted mid-flight, the active revision stays
/// at `source_committed_rev` so reopening recovers the prior committed state.
pub struct V2MigrationSession {
  priv source_save : Json
  priv source_committed_rev : Int64
  priv mut active_rev : Int64
  priv mut source_retained : Bool
  priv mut destination_valid : Bool
}

///|
pub fn V2MigrationSession::new(
  source_save : Json,
  source_committed_rev : Int64,
) -> V2MigrationSession {
  {
    source_save,
    source_committed_rev,
    active_rev: source_committed_rev,
    source_retained: true,
    destination_valid: false,
  }
}

///|
pub fn V2MigrationSession::source_intact(self : V2MigrationSession) -> Bool {
  self.source_retained
}

///|
pub fn V2MigrationSession::source_save(self : V2MigrationSession) -> Json {
  self.source_save
}

///|
pub fn V2MigrationSession::active_committed_rev(
  self : V2MigrationSession,
) -> Int64 {
  self.active_rev
}

///|
pub fn V2MigrationSession::destination_validated(
  self : V2MigrationSession,
) -> Bool {
  self.destination_valid
}

///|
/// Runs the migration into `dest_store`.
/// Set `interrupt_after_chunks >= 0` to simulate a crash/interruption after
/// writing that many chunks: the source save remains intact and the active
/// committed revision stays at `source_committed_rev`.
pub fn V2MigrationSession::run(
  self : V2MigrationSession,
  dest_store : ChunkStore,
  interrupt_after_chunks? : Int32 = -1,
) -> Result[V2MigrationReceipt, String] {
  let migrated = match migrate_v2(self.source_save) {
    Ok(w) => w
    Err(err) => return Err(err)
  }
  let target_rev = self.source_committed_rev + 1L
  let mut written : Int32 = 0
  for pair in migrated.chunks {
    if interrupt_after_chunks >= 0 && written >= interrupt_after_chunks {
      // Interrupted before destination validation: keep source intact & prior revision active
      self.source_retained = true
      self.destination_valid = false
      self.active_rev = self.source_committed_rev
      return Err(
        "v2 migration interrupted after " +
        written.to_string() +
        " chunks; prior committed revision " +
        self.source_committed_rev.to_string() +
        " remains active",
      )
    }
    let (key, payload) = pair
    match
      dest_store.write(
        key,
        target_rev,
        payload,
        format_version=3,
        generator_version=2,
      ) {
      Durable => written = written + 1
      Failed(msg) => {
        self.source_retained = true
        self.destination_valid = false
        self.active_rev = self.source_committed_rev
        return Err("v2 migration chunk write failed: " + msg)
      }
      RejectedStale => {
        self.source_retained = true
        self.destination_valid = false
        self.active_rev = self.source_committed_rev
        return Err("v2 migration chunk write rejected as stale")
      }
      RejectedConflict => {
        self.source_retained = true
        self.destination_valid = false
        self.active_rev = self.source_committed_rev
        return Err("v2 migration chunk write rejected as conflict")
      }
    }
  }
  // Verify every migrated chunk read back from dest_store matches byte-for-byte
  for pair in migrated.chunks {
    let (key, expected) = pair
    match dest_store.read(key) {
      Some(rec) if rec.rev == target_rev && rec.bytes == expected => ()
      _ => {
        self.source_retained = true
        self.destination_valid = false
        self.active_rev = self.source_committed_rev
        return Err("v2 migration destination verification failed")
      }
    }
  }
  // Destination fully validated: commit new active revision and allow releasing source
  self.destination_valid = true
  self.active_rev = target_rev
  self.source_retained = false
  Ok({
    world_id: migrated.world_id,
    committed_rev: target_rev,
    migrated_chunks: written,
    world_hash: migrated.world_hash,
    source_released: true,
  })
}
