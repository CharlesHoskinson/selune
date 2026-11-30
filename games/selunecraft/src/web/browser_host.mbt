///|
/// Pure MoonBit Browser Host Runtime (`src/web/browser_host.mbt`).
/// Unifies async transactional IndexedDB world storage (`WorldStoreIdb`, `SCJ-001`..`SCJ-010`)
/// and scoped accessible Jenevelle `kit` menu widgets (`MenuController`, `SCJ-011`..`SCJ-019`)
/// with zero dynamic `<style>` injection, zero untrusted `innerHTML`, and clean remount lifecycle.

///|
let browser_mounted : Ref[Bool] = { val: false, }

///|
let menu_ctrl : Ref[@menu_widgets.MenuController[@jweb.BrowserHost]?] = {
  val: None,
}

///|
let held_gameplay_keys : Ref[@menu_widgets.HeldGameplayKeys] = {
  val: @menu_widgets.HeldGameplayKeys::new(),
}

///|
let dom_listener_ids : Array[Int32] = []

///|
let win_storage_lid : Ref[Int32] = { val: 0, }

///|
let autosave_interval_id : Ref[Int32] = { val: 0, }

///|
let toast_interval_id : Ref[Int32] = { val: 0, }

///|
let idb_store : Ref[WorldStoreIdb?] = { val: None, }

///|
let idb_opening : Ref[Bool] = { val: false, }

///|
let idb_ready : Ref[Bool] = { val: false, }

///|
let idb_client_id : Ref[String] = { val: "", }

///|
let idb_unavailable_reason : Ref[String?] = { val: None, }

///|
let idb_rev_sub_abort : Ref[@jweb.AbortHandle?] = { val: None, }

///|
let idb_directory : Ref[WorldSlotDirectory] = {
  val: {
    schema_version: IDB_SCHEMA_VERSION,
    active_id: "",
    next_seq: 1,
    slots: [],
  },
}

///|
let idb_migration_report : Ref[LegacyMigrationReport?] = { val: None, }

///|
let idb_storage_status : Ref[StorageStatus?] = { val: None, }

///|
let idb_ready_waiters : Array[() -> Unit] = []

///|
let idb_save_inflight : Ref[Bool] = { val: false, }

///|
let pending_followup_autosave : Ref[Bool] = { val: false, }

///|
let host_mount_gen : Ref[Int32] = { val: 0, }

///|
let host_load_seq : Ref[Int32] = { val: 0, }

///|
let current_inflight_load_seq : Ref[Int32] = { val: 0, }

///|
let current_inflight_load_request_id : Ref[Int32?] = { val: None, }

///|
let host_stale_loads_dropped : Ref[Int32] = { val: 0, }

///|
let idb_save_waiters : Array[(Result[WorldSaveOutcome, WorldStoreError]) -> Unit] = []

///|
let idb_next_save_expected_rev : Ref[Int32?] = { val: None, }

///|
let idb_has_failed_save : Ref[Bool] = { val: false, }

///|
let idb_remote_rev_events : Ref[Int32] = { val: 0, }

///|
let committed_baseline_world_id : Ref[String] = { val: "", }

///|
let committed_baseline_rev : Ref[Int32] = { val: -1, }

///|
let committed_baseline_fingerprint : Ref[UInt64] = { val: 0UL, }

///|
let committed_baseline_valid : Ref[Bool] = { val: false, }

///|
let last_world_list_sig : Ref[String] = { val: "", }

///|
let last_pv_show : Ref[Bool] = { val: false, }

///|
let last_pv_valid : Ref[Bool] = { val: true, }

///|
let last_pv_bid : Ref[Int32] = { val: -1, }

///|
let last_pv_x : Ref[Int32] = { val: 0, }

///|
let last_pv_y : Ref[Int32] = { val: 0, }

///|
let last_pv_z : Ref[Int32] = { val: 0, }

///|
let last_pv_face : Ref[String] = { val: "", }

///|
let last_pv_shape : Ref[String] = { val: "", }

///|
let last_pv_reason : Ref[String] = { val: "", }

///|
let last_pv_name : Ref[String] = { val: "", }

///|
let last_captions_sig : Ref[String] = { val: "", }

///|
let last_captions_keys : Array[(String, String, String)] = []

///|
let last_stalker_active : Ref[Bool] = { val: false, }

///|
let last_stalker_dir : Ref[String] = { val: "none", }

///|
let last_stalker_rem : Ref[Int32] = { val: 0, }

///|
let last_bearing_shown : Ref[Bool] = { val: false, }

///|
let last_bearing_title : Ref[String] = { val: "", }

///|
let last_bearing_stage : Ref[String] = { val: "", }

///|
let last_bearing_dist : Ref[Int32] = { val: -1, }

///|
let last_bearing_dir : Ref[String] = { val: "", }

///|
let last_outpost_shown : Ref[Bool] = { val: false, }

///|
let last_outpost_sig : Ref[String] = { val: "", }

///|
let last_outpost_px : Ref[Int32] = { val: -9999, }

///|
let last_outpost_py : Ref[Int32] = { val: -9999, }

///|
let last_outpost_pz : Ref[Int32] = { val: -9999, }

///|
let last_outpost_edits : Ref[Int32] = { val: -1, }

///|
let last_outpost_count : Ref[Int32] = { val: -1, }

///|
let last_journal_sig : Ref[String] = { val: "", }

///|
let outpost_bar_open : Ref[Bool] = { val: false, }

///|
let shrine_panel_open : Ref[Bool] = { val: false, }

///|
let last_shrine_shown : Ref[Bool] = { val: false, }

///|
let last_shrine_sig : Ref[String] = { val: "", }

///|
let background_inert_ids : Array[String] = [
  "gl-canvas", "hud-left", "hud-right", "hotbar-wrap", "journey", "title-overlay",
  "screen-backdrop", "audio-unlock-banner", "mbt-outpost-bar", "mbt-shrine-panel",
]

///|
fn count_voxel_edits_fast(st : EngineState) -> Int32 {
  st.player.blocks_broken + st.player.blocks_placed
}

///|
fn count_inventory_items_fast(st : EngineState) -> Int32 {
  let mut total = 0
  for i in 0..<@survival.INVENTORY_SLOTS {
    match st.inv.slots[i] {
      Stack(_, c, _) => total = total + c
      Empty => ()
    }
  }
  total
}

///|
fn fnv_mix_u64(h : UInt64, v : UInt64) -> UInt64 {
  (h ^ v) * 1099511628211UL
}

///|
fn fnv_mix_i32(h : UInt64, v : Int32) -> UInt64 {
  fnv_mix_u64(h, v.to_int64().reinterpret_as_uint64())
}

///|
fn fnv_mix_bool(h : UInt64, b : Bool) -> UInt64 {
  fnv_mix_u64(h, if b { 1UL } else { 0UL })
}

///|
fn fnv_mix_str(h : UInt64, s : String) -> UInt64 {
  let mut acc = fnv_mix_i32(h, s.length())
  for i = 0; i < s.length(); i = i + 1 {
    acc = fnv_mix_u64(acc, s[i].to_int().to_uint64())
  }
  acc
}

///|
fn fnv_mix_slot(h : UInt64, slot : @survival.Slot) -> UInt64 {
  match slot {
    Empty => fnv_mix_u64(h, 0UL)
    Stack(it, cnt, dur) => {
      let h1 = fnv_mix_u64(h, 1UL)
      let h2 = fnv_mix_str(h1, it.to_key())
      let h3 = fnv_mix_i32(h2, cnt)
      fnv_mix_i32(h3, dur)
    }
  }
}

///|
fn compare_block_pos(a : @survival.BlockPos, b : @survival.BlockPos) -> Int32 {
  if a.x != b.x {
    if a.x < b.x { -1 } else { 1 }
  } else if a.y != b.y {
    if a.y < b.y { -1 } else { 1 }
  } else if a.z != b.z {
    if a.z < b.z { -1 } else { 1 }
  } else {
    0
  }
}

///|
fn fnv_mix_num3(h : UInt64, raw : Double) -> UInt64 {
  let v = safe_finite(raw)
  let scaled = @math.round(v * 1000.0).to_int64()
  fnv_mix_u64(h, scaled.reinterpret_as_uint64())
}

///|
/// Computes a deterministic 64-bit dirty fingerprint covering the full mutable world
/// and player state (`SCJ-010`): all voxels + decoded region chunks (`engine_world_hash`),
/// voxel edit counters, player pose/slot/flight, vitals, inventory/gear/cursor/craft grid,
/// furnace & chest contents, daytime/lunar/journey/expedition progression, outposts,
/// and every persisted entity field (mobs, dropped items, pending loot, falling blocks).
fn compute_engine_dirty_fingerprint(st : EngineState) -> UInt64 {
  let mut h = engine_world_hash(st)
  h = fnv_mix_str(h, st.world_id)
  h = fnv_mix_str(h, st.world_name)
  h = fnv_mix_i32(h, st.mode.to_int())
  h = fnv_mix_i32(h, st.difficulty.to_int())
  // Player pose, edit counters & selected slot
  h = fnv_mix_i32(h, st.player.blocks_broken)
  h = fnv_mix_i32(h, st.player.blocks_placed)
  h = fnv_mix_i32(h, st.player.selected_slot)
  h = fnv_mix_bool(h, st.player.flying)
  h = fnv_mix_num3(h, st.player.x)
  h = fnv_mix_num3(h, st.player.y)
  h = fnv_mix_num3(h, st.player.z)
  h = fnv_mix_num3(h, st.player.yaw)
  h = fnv_mix_num3(h, st.player.pitch)
  // Vitals
  h = fnv_mix_i32(h, st.vitals.health)
  h = fnv_mix_i32(h, st.vitals.hunger)
  h = fnv_mix_i32(h, st.vitals.oxygen)
  h = fnv_mix_bool(h, st.vitals.dead)
  h = fnv_mix_str(h, st.vitals.death_cause)
  // Full inventory, tools/durability, cursor, and crafting grid
  for i = 0; i < @survival.INVENTORY_SLOTS; i = i + 1 {
    h = fnv_mix_slot(h, st.inv.slots[i])
  }
  h = fnv_mix_slot(h, st.inv.cursor)
  for i = 0; i < @survival.CRAFT_GRID_SLOTS; i = i + 1 {
    h = fnv_mix_slot(h, st.inv.craft_grid[i])
  }
  // Furnaces (sorted deterministically by BlockPos)
  let fkeys : Array[@survival.BlockPos] = []
  for pos, _ in st.furnaces.furnaces {
    fkeys.push(pos)
  }
  fkeys.sort_by(compare_block_pos)
  h = fnv_mix_i32(h, fkeys.length())
  for pos in fkeys {
    h = fnv_mix_i32(h, pos.x)
    h = fnv_mix_i32(h, pos.y)
    h = fnv_mix_i32(h, pos.z)
    match st.furnaces.furnaces.get(pos) {
      Some(f) => {
        h = fnv_mix_slot(h, f.input)
        h = fnv_mix_slot(h, f.fuel)
        h = fnv_mix_slot(h, f.output)
        h = fnv_mix_i32(h, f.burn_left_ms)
        h = fnv_mix_i32(h, f.progress_ms)
        h = fnv_mix_bool(h, f.alloy_primed)
      }
      None => ()
    }
  }
  // Chests (sorted deterministically by BlockPos)
  let ckeys : Array[@survival.BlockPos] = []
  for pos, _ in st.chests.chests {
    ckeys.push(pos)
  }
  ckeys.sort_by(compare_block_pos)
  h = fnv_mix_i32(h, ckeys.length())
  for pos in ckeys {
    h = fnv_mix_i32(h, pos.x)
    h = fnv_mix_i32(h, pos.y)
    h = fnv_mix_i32(h, pos.z)
    match st.chests.chests.get(pos) {
      Some(c) =>
        for i = 0; i < c.slots.length(); i = i + 1 {
          h = fnv_mix_slot(h, c.slots[i])
        }
      None => ()
    }
  }
  // Progression, daytime, journey, expeditions & outposts
  h = fnv_mix_num3(h, st.sky.tod)
  h = fnv_mix_i32(h, st.sky.lunar_phase)
  h = fnv_mix_bool(h, st.has_seen_night)
  h = fnv_mix_i32(h, st.discoveries_claimed)
  h = fnv_mix_i32(h, st.discoveries_visited)
  h = fnv_mix_bool(h, st.shrine_workshop_restored)
  h = fnv_mix_bool(h, st.shrine_bearing_enabled)
  h = fnv_mix_bool(h, st.captions_enabled)
  h = fnv_mix_str(h, st.active_beacon_target)
  match st.prospector_journey {
    None => h = fnv_mix_u64(h, 0UL)
    Some(journey) => {
      h = fnv_mix_u64(h, 1UL)
      h = fnv_mix_i32(h, journey.floor_y)
      h = fnv_mix_i32(h, journey.stage.save_id())
    }
  }
  match st.expeditions {
    None => h = fnv_mix_u64(h, 0UL)
    Some(ex) => {
      h = fnv_mix_u64(h, 1UL)
      h = fnv_mix_i32(h, ex.observatory.x)
      h = fnv_mix_i32(h, ex.observatory.y)
      h = fnv_mix_i32(h, ex.observatory.z)
      h = fnv_mix_i32(h, ex.lightwell.x)
      h = fnv_mix_i32(h, ex.lightwell.y)
      h = fnv_mix_i32(h, ex.lightwell.z)
      h = fnv_mix_i32(h, ex.prospect_cave.x)
      h = fnv_mix_i32(h, ex.prospect_cave.y)
      h = fnv_mix_i32(h, ex.prospect_cave.z)
      h = fnv_mix_i32(h, ex.prospect_cave.deposit_x)
      h = fnv_mix_i32(h, ex.prospect_cave.deposit_y)
      h = fnv_mix_i32(h, ex.prospect_cave.deposit_z)
    }
  }
  h = fnv_mix_i32(h, st.outposts.length())
  for op in st.outposts {
    h = fnv_mix_str(h, op.name)
    h = fnv_mix_i32(h, op.x)
    h = fnv_mix_i32(h, op.y)
    h = fnv_mix_i32(h, op.z)
  }
  // Persisted entities: hash every field saved by `serialize_engine_state_json`
  h = fnv_mix_i32(h, st.entities.mob_count)
  for i = 0; i < @entities.MAX_MOBS; i = i + 1 {
    match st.entities.mobs[i] {
      None => ()
      Some(m) => {
        h = fnv_mix_u64(h, 0x4D4F42UL)
        h = fnv_mix_str(h, m.kind.to_key())
        h = fnv_mix_num3(h, m.x)
        h = fnv_mix_num3(h, m.y)
        h = fnv_mix_num3(h, m.z)
        h = fnv_mix_i32(h, m.health)
        h = fnv_mix_bool(h, m.is_small)
      }
    }
  }
  h = fnv_mix_i32(h, st.entities.item_count)
  for i = 0; i < @entities.MAX_ITEMS; i = i + 1 {
    match st.entities.items[i] {
      None => ()
      Some(ent) => {
        h = fnv_mix_u64(h, 0x4954454DUL)
        h = fnv_mix_str(h, ent.item.to_key())
        h = fnv_mix_i32(h, ent.count)
        h = fnv_mix_i32(h, ent.durability)
        h = fnv_mix_num3(h, ent.x)
        h = fnv_mix_num3(h, ent.y)
        h = fnv_mix_num3(h, ent.z)
        h = fnv_mix_i32(h, ent.age_ms)
        h = fnv_mix_i32(h, ent.pickup_delay_ms)
      }
    }
  }
  h = fnv_mix_i32(h, st.entities.pending_loot.length())
  for pl in st.entities.pending_loot {
    h = fnv_mix_u64(h, 0x4C4F4F54UL)
    h = fnv_mix_str(h, pl.item.to_key())
    h = fnv_mix_i32(h, pl.count)
    h = fnv_mix_i32(h, pl.durability)
    h = fnv_mix_num3(h, pl.x)
    h = fnv_mix_num3(h, pl.y)
    h = fnv_mix_num3(h, pl.z)
  }
  h = fnv_mix_i32(h, st.entities.falling_count)
  for i = 0; i < @entities.MAX_FALLING_BLOCKS; i = i + 1 {
    match st.entities.falling[i] {
      None => ()
      Some(fb) => {
        h = fnv_mix_u64(h, 0x46414C4CUL)
        h = fnv_mix_i32(h, fb.block_id)
        h = fnv_mix_i32(h, fb.meta)
        h = fnv_mix_i32(h, fb.x)
        h = fnv_mix_i32(h, fb.y)
        h = fnv_mix_i32(h, fb.z)
        h = fnv_mix_i32(h, fb.tick_acc_ms)
      }
    }
  }
  h
}

///|
fn active_world_has_unsaved_edits() -> Bool {
  if idb_has_failed_save.val {
    return true
  }
  match engine_state.val {
    None => false
    Some(st) =>
      if !committed_baseline_valid.val ||
        committed_baseline_world_id.val != st.world_id ||
        committed_baseline_rev.val != st.save_rev {
        true
      } else {
        compute_engine_dirty_fingerprint(st) !=
        committed_baseline_fingerprint.val
      }
  }
}

///|
fn record_committed_baseline_with_fp(
  world_id : String,
  rev : Int32,
  fingerprint : UInt64,
) -> Unit {
  committed_baseline_world_id.val = world_id
  committed_baseline_rev.val = rev
  committed_baseline_fingerprint.val = fingerprint
  committed_baseline_valid.val = true
  idb_has_failed_save.val = false
}

///|
fn record_committed_baseline(st : EngineState, rev : Int32) -> Unit {
  record_committed_baseline_with_fp(
    st.world_id,
    rev,
    compute_engine_dirty_fingerprint(st),
  )
}

///|
/// Marks a save commit against the `pre_save_fingerprint` captured BEFORE the async
/// write started (`SCJ-010`). Only clears dirty state if live state STILL equals
/// `pre_save_fingerprint`; returns `true` when mid-save edits left the world dirty.
fn apply_committed_save_baseline(
  st : EngineState,
  committed_rev : Int32,
  pre_save_fingerprint : UInt64,
) -> Bool {
  st.save_rev = committed_rev
  record_committed_baseline_with_fp(
    st.world_id,
    committed_rev,
    pre_save_fingerprint,
  )
  compute_engine_dirty_fingerprint(st) != pre_save_fingerprint
}

///|
/// Triggers an immediate hidden-tab autosave or queues `pending_followup_autosave`
/// when a save is already in flight (`SCJ-010`) so visibility triggers are never dropped.
fn trigger_or_queue_hidden_autosave(
  has_engine : Bool,
  session_active : Bool,
  start_save : () -> Unit,
) -> Bool {
  if !has_engine || !session_active {
    return false
  }
  if idb_save_inflight.val {
    pending_followup_autosave.val = true
    return false
  }
  start_save()
  true
}

///|
fn begin_guarded_load_token(request_id : Int32?) -> (Int32, Int32) {
  let mount_gen = host_mount_gen.val
  host_load_seq.val = host_load_seq.val + 1
  let seq = host_load_seq.val
  current_inflight_load_seq.val = seq
  current_inflight_load_request_id.val = request_id
  (mount_gen, seq)
}

///|
fn is_guarded_load_current(
  mount_gen : Int32,
  seq : Int32,
  request_id : Int32?,
) -> Bool {
  if host_mount_gen.val != mount_gen {
    return false
  }
  if current_inflight_load_seq.val != seq {
    return false
  }
  if current_inflight_load_request_id.val != request_id {
    return false
  }
  match request_id {
    Some(rid) =>
      match menu_ctrl.val {
        Some(ctrl) if ctrl.is_mounted() =>
          ctrl.model().inflight_load_request_id == Some(rid)
        _ => true
      }
    None => true
  }
}

///|
/// Guards async load completion (`SCJ-018`) BEFORE calling `apply_world_snapshot_to_engine`:
/// verifies `mount_gen`, `seq`, and `request_id` still match the current active load and
/// have not been superseded by a newer load or unmount/remount. Drops stale snapshots
/// completely without mutating live engine state.
fn try_apply_guarded_load_snapshot(
  mount_gen : Int32,
  seq : Int32,
  request_id : Int32?,
  snapshot : WorldSnapshot,
) -> Result[UInt64, WorldStoreError] {
  if !is_guarded_load_current(mount_gen, seq, request_id) {
    host_stale_loads_dropped.val = host_stale_loads_dropped.val + 1
    return Err(Cancelled)
  }
  current_inflight_load_seq.val = 0
  current_inflight_load_request_id.val = None
  match apply_world_snapshot_to_engine(snapshot) {
    Ok(h) => Ok(h)
    Err(reason) => Err(ValidationError(reason))
  }
}

///|
fn active_slot_meta(st : EngineState) -> WorldSlotMeta {
  {
    id: st.world_id,
    name: st.world_name,
    seed: st.world.seed.to_string(),
    mode: st.mode.to_name(),
    difficulty: st.difficulty.to_name(),
    active_buf: 0,
    active_key: "",
    rev: st.save_rev,
    updated_ms: @browser.now_ms(),
    voxel_edits: count_voxel_edits_fast(st),
    inv_items: count_inventory_items_fast(st),
  }
}

///|
/// Formats a `WorldStoreError` into a clear player-facing diagnostic string.
pub fn format_world_store_error(err : WorldStoreError) -> String {
  match err {
    StoreUnavailable(msg) => "World storage unavailable: " + msg
    LockUnavailable(msg) => "Storage lock unavailable: " + msg
    NotFound(msg) => "World not found: " + msg
    RevisionConflict(world_id~, expected_rev~, actual_rev~) =>
      "Revision conflict on " +
      world_id +
      " (expected rev " +
      expected_rev.to_string() +
      ", found rev " +
      actual_rev.to_string() +
      ")"
    QuotaExceeded(world_id~, reason~, ..) =>
      "Storage quota exceeded saving " + world_id + ": " + reason
    TxAborted(msg) => "Storage transaction aborted: " + msg
    InvalidBackup(msg) => "Invalid backup file: " + msg
    UnsupportedBackupVersion(v) =>
      "Unsupported backup format version " + v.to_string()
    BackupTooLarge(actual_bytes~, max_bytes~, reason~) =>
      "Backup too large (" +
      actual_bytes.to_string() +
      " / " +
      max_bytes.to_string() +
      " bytes): " +
      reason
    ValidationError(msg) => "World validation failed: " + msg
    StorageLost(msg) => "Browser storage lost: " + msg
    Cancelled => "Storage request cancelled"
  }
}

///|
/// Maps `WorldStoreIdb` persistence status into `@menu_widgets.PersistenceStatus`.
pub fn map_store_persistence_status(
  p : PersistenceStatus,
) -> @menu_widgets.PersistenceStatus {
  match p {
    Persisted => @menu_widgets.PersistenceGranted
    NotPersisted => @menu_widgets.PersistenceUnknown
    PersistenceDenied => @menu_widgets.PersistenceDenied
    PersistenceUnavailable(reason) =>
      @menu_widgets.PersistenceUnavailable(reason)
  }
}

///|
/// Converts `StorageStatus` into `@menu_widgets.StorageQuotaView` (`SCJ-009`).
pub fn storage_status_to_quota_view(
  status : StorageStatus,
  warning_message? : String? = None,
  failed_save_world_id? : String? = None,
) -> @menu_widgets.StorageQuotaView {
  let mapped_persist = map_store_persistence_status(status.persistence)
  match status.estimate {
    @idb.EstimateAvailable(usage_bytes~, quota_bytes~) =>
      @menu_widgets.StorageQuotaView::from_estimate(
        usage_bytes,
        quota_bytes,
        persistence=mapped_persist,
        warning_message~,
        failed_save_world_id~,
      )
    @idb.EstimateUnavailable(_) | @idb.EstimateFailed(_) => {
      let base = @menu_widgets.StorageQuotaView::unknown()
      {
        ..base,
        persistence: mapped_persist,
        warning_message,
        failed_save_world_id,
      }
    }
  }
}

///|
/// Projects a `WorldSlotDirectory` into keyed `@menu_widgets.WorldSlotRow` items (`SCJ-014`, `SCJ-017`).
pub fn directory_to_menu_rows(
  dir : WorldSlotDirectory,
  active_world_id : String,
  active_has_unsaved : Bool,
) -> Array[@menu_widgets.WorldSlotRow] {
  let out : Array[@menu_widgets.WorldSlotRow] = []
  for slot in dir.slots {
    let is_active = slot.id == active_world_id
    out.push(
      @menu_widgets.WorldSlotRow::new(
        slot.id,
        slot.name,
        seed=slot.seed,
        mode=slot.mode,
        difficulty=slot.difficulty,
        rev=slot.rev,
        voxel_edits=slot.voxel_edits,
        inv_items=slot.inv_items,
        is_active~,
        has_unsaved_edits=is_active && active_has_unsaved,
        can_load=true,
        can_export=true,
        can_rename=true,
        can_delete=true,
      ),
    )
  }
  out
}

///|
/// Pure decision helper governing whether an autosave may be armed (`SCJ-010`).
/// Autosave is strictly disabled during passive title screens, passive `?autostart=1` previews,
/// or while another commit is already in flight.
pub fn should_arm_autosave(
  has_engine : Bool,
  session_active : Bool,
  save_inflight : Bool,
) -> Bool {
  has_engine && session_active && !save_inflight
}

///|
/// Saves the currently active world into its own independent slot via `port` (`SCG-001`).
/// Retained for legacy localStorage-port regression tests (`m1_recovery_wbtest.mbt`, `m3_properties_wbtest.mbt`).
pub fn save_active_world_to_port(
  port : @browser.StoragePort,
  expected_rev? : Int32,
) -> SaveSlotStatus {
  let st = get_or_init_state()
  let prev_rev = st.save_rev
  let check_rev = match expected_rev {
    Some(r) => r
    None => prev_rev
  }
  if check_rev < 0 || check_rev > MAX_SLOT_REV {
    let msg = "Expected save revision is out of contract range (0..=1000000); prior save preserved."
    st.set_hud_message(msg)
    return RaceError(msg)
  }
  let idx_before = load_or_migrate_world_index(port)
  let existing_pos = index_find_slot(idx_before, st.world_id)
  let target_rev = if existing_pos >= 0 {
    if idx_before.slots[existing_pos].rev != check_rev {
      check_rev
    } else {
      check_rev + 1
    }
  } else {
    1
  }
  if target_rev > MAX_SLOT_REV {
    let msg = "Save revision limit (1000000) reached; export this world to a file."
    st.set_hud_message(msg)
    return RaceError(msg)
  }
  st.save_rev = target_rev
  let payload = mc_save()
  st.save_rev = prev_rev
  let meta = active_slot_meta(st)
  let res = save_world_slot_atomic(
    port,
    meta,
    payload,
    expected_rev=check_rev,
  )
  match res {
    Saved(next_rev) => {
      st.save_rev = next_rev
      refresh_browser_world_list(true)
    }
    QuotaError(msg) => st.set_hud_message(msg)
    RaceError(msg) => st.set_hud_message(msg)
  }
  res
}

///|
pub fn save_active_world_with_loaded_rev(
  port : @browser.StoragePort,
) -> SaveSlotStatus {
  let loaded_rev = get_or_init_state().save_rev
  save_active_world_to_port(port, expected_rev=loaded_rev)
}

///|
/// Binds the loaded world's `world_id` and `save_rev` directly from a single snapshot.
fn bind_loaded_slot_identity(world_id : String, snapshot_rev : Int32) -> Unit {
  if engine_state.val is Some(st) {
    st.world_id = world_id
    st.save_rev = snapshot_rev
    record_committed_baseline(st, snapshot_rev)
  }
}

///|
fn dispatch_menu_msg(msg : @menu_widgets.MenuMsg) -> Unit {
  match menu_ctrl.val {
    Some(ctrl) if ctrl.is_mounted() => ctrl.dispatch(msg)
    _ => ()
  }
}

///|
fn menu_has_open_modal() -> Bool {
  match menu_ctrl.val {
    Some(ctrl) if ctrl.is_mounted() => ctrl.model().has_open_modal()
    _ => false
  }
}

///|
fn enqueue_host_toast(
  message : String,
  level? : @menu_widgets.ToastLevel = @menu_widgets.ToastInfo,
  duration_ms? : Int32 = @menu_widgets.DEFAULT_TOAST_DURATION_MS,
  dedupe_key? : String? = None,
) -> Unit {
  match menu_ctrl.val {
    Some(ctrl) if ctrl.is_mounted() =>
      ctrl.dispatch(
        @menu_widgets.EnqueueToast(
          message~,
          level~,
          duration_ms~,
          dedupe_key~,
        ),
      )
    _ => browser_show_toast(message)
  }
}

///|
fn browser_show_toast(msg : String) -> Unit {
  match @browser.dom_get("hud-toast") {
    Some(el) => {
      @browser.el_set_text(el, msg)
      @browser.el_toggle_class(el, "hidden", false)
    }
    None => ()
  }
}

///|
fn is_overlay_hidden() -> Bool {
  match @browser.dom_get("title-overlay") {
    Some(el) => @browser.el_has_class(el, "hidden")
    None => false
  }
}

///|
fn is_modal_open() -> Bool {
  if menu_has_open_modal() {
    return true
  }
  match @browser.dom_get("screen-backdrop") {
    Some(el) => !@browser.el_has_class(el, "hidden")
    None => false
  }
}

///|
fn is_container_backdrop_open() -> Bool {
  if @browser.host_is_container_open() {
    return true
  }
  match @browser.dom_get("screen-backdrop") {
    Some(el) => !@browser.el_has_class(el, "hidden")
    None => false
  }
}

///|
fn active_screen_dom_id() -> String {
  for
    sid in [
      "screen-inventory", "screen-crafting", "screen-furnace", "screen-chest",
    ] {
    match @browser.dom_get(sid) {
      Some(el) if !@browser.el_has_class(el, "hidden") => return sid
      _ => ()
    }
  }
  ""
}

///|
fn set_background_inert_dom(inert : Bool) -> Unit {
  if !@browser.is_browser() {
    return
  }
  for id in background_inert_ids {
    match @browser.dom_get(id) {
      Some(el) => @browser.el_set_inert(el, inert)
      None => ()
    }
  }
}

///|
fn try_focus_dom_id(id : String) -> Bool {
  if id.length() == 0 {
    return false
  }
  if id == @menu_widgets.INVENTORY_SLOT_FALLBACK_ID {
    match @browser.dom_get(id) {
      Some(el) if !@browser.el_has_class(el, "hidden") &&
        !@browser.el_has_attr(el, "inert") => {
        @browser.el_focus(el)
        return true
      }
      _ => {
        let sid = active_screen_dom_id()
        if sid.length() > 0 {
          return @browser.focus_slot_or_fallback("", 0, sid)
        }
        return false
      }
    }
  }
  match @browser.dom_get(id) {
    Some(el) if !@browser.el_has_class(el, "hidden") &&
      !@browser.el_has_attr(el, "inert") => {
      @browser.el_focus(el)
      true
    }
    _ => false
  }
}

///|
fn apply_focus_command_dom(fc : @menu_widgets.FocusCommand) -> Unit {
  if !@browser.is_browser() {
    return
  }
  match fc {
    @menu_widgets.NoFocus => ()
    @menu_widgets.FocusElement(id) =>
      if !try_focus_dom_id(id) {
        ignore(try_focus_dom_id(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID))
      }
    @menu_widgets.RestoreFocus(preferred~, fallback~) => {
      let focused_pref = match preferred {
        Some(pid) => try_focus_dom_id(pid)
        None => false
      }
      if !focused_pref && !try_focus_dom_id(fallback) {
        if !try_focus_dom_id(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID) {
          ignore(try_focus_dom_id("gl-canvas"))
        }
      }
    }
  }
}

///|
fn sync_menu_world_slots_from_directory() -> Unit {
  let active_id = match engine_state.val {
    Some(st) => st.world_id
    None => idb_directory.val.active_id
  }
  let rows = directory_to_menu_rows(
    idb_directory.val,
    active_id,
    active_world_has_unsaved_edits(),
  )
  dispatch_menu_msg(
    @menu_widgets.SyncWorldSlots(slots=rows, active_world_id=active_id),
  )
  @browser.host_sync_resume_button(!idb_directory.val.slots.is_empty())
  refresh_browser_world_list(true)
}

///|
fn sync_menu_recipe_snapshot_from_engine() -> Unit {
  match engine_state.val {
    Some(st) => {
      let furn = match st.open_pos {
        Some(op) =>
          match st.furnaces.furnaces.get(op) {
            Some(f) => f
            None => @survival.Furnace::new()
          }
        None => @survival.Furnace::new()
      }
      let snap = @menu_widgets.build_recipe_snapshot(st.inv, furn)
      dispatch_menu_msg(@menu_widgets.SyncRecipeSnapshot(snap))
    }
    None => ()
  }
}

///|
fn build_initial_menu_model() -> @menu_widgets.MenuModel {
  let active_id = match engine_state.val {
    Some(st) => st.world_id
    None => idb_directory.val.active_id
  }
  let rows = directory_to_menu_rows(
    idb_directory.val,
    active_id,
    active_world_has_unsaved_edits(),
  )
  let quota = match idb_storage_status.val {
    Some(s) => storage_status_to_quota_view(s)
    None => @menu_widgets.StorageQuotaView::unknown()
  }
  let snap = match engine_state.val {
    Some(st) =>
      @menu_widgets.build_recipe_snapshot(st.inv, @survival.Furnace::new())
    None =>
      @menu_widgets.build_recipe_snapshot(
        @survival.Inventory::new(),
        @survival.Furnace::new(),
      )
  }
  @menu_widgets.MenuModel::new(
    world_slots=rows,
    active_world_id=active_id,
    storage_quota=quota,
    settings=host_settings.val,
    recipe_snapshot=snap,
  )
}

///|
fn flush_idb_waiters() -> Unit {
  let queued = idb_ready_waiters.copy()
  idb_ready_waiters.clear()
  for cb in queued {
    cb()
  }
}

///|
fn with_idb_store(
  on_ready : (Result[WorldStoreIdb, WorldStoreError]) -> Unit,
) -> Unit {
  match idb_store.val {
    Some(store) if store.is_open() => on_ready(Ok(store))
    _ =>
      if idb_ready.val {
        let reason = idb_unavailable_reason.val.unwrap_or(
          "IndexedDB world storage is closed or unavailable",
        )
        on_ready(Err(StoreUnavailable(reason)))
      } else {
        idb_ready_waiters.push(fn() {
          match idb_store.val {
            Some(store) if store.is_open() => on_ready(Ok(store))
            _ => {
              let reason = idb_unavailable_reason.val.unwrap_or(
                "IndexedDB world storage unavailable",
              )
              on_ready(Err(StoreUnavailable(reason)))
            }
          }
        })
        if !idb_opening.val {
          boot_idb_store()
        }
      }
  }
}

///|
fn refresh_idb_directory_and_quota(
  store : WorldStoreIdb,
  on_done : () -> Unit,
) -> Unit {
  let _ = store.list_slots(fn(res) {
    match res {
      Ok(dir) => {
        idb_directory.val = dir
        sync_menu_world_slots_from_directory()
      }
      Err(_) => ()
    }
    let _ = store.query_storage_status(fn(status) {
      idb_storage_status.val = Some(status)
      let active_wid = match engine_state.val {
        Some(st) => st.world_id
        None => ""
      }
      let raw_failed = match menu_ctrl.val {
        Some(ctrl) if ctrl.is_mounted() =>
          ctrl.model().storage_quota.failed_save_world_id
        _ => None
      }
      let raw_warn = match menu_ctrl.val {
        Some(ctrl) if ctrl.is_mounted() =>
          ctrl.model().storage_quota.warning_message
        _ => None
      }
      let (prev_failed, prev_warn) = match raw_failed {
        Some(fwid) if active_wid.length() > 0 && fwid != active_wid =>
          (None, None)
        _ => (raw_failed, raw_warn)
      }
      dispatch_menu_msg(
        @menu_widgets.SetStorageQuota(
          storage_status_to_quota_view(
            status,
            warning_message=prev_warn,
            failed_save_world_id=prev_failed,
          ),
        ),
      )
      on_done()
    })
  })
}

///|
fn handle_remote_revision_event(
  store : WorldStoreIdb,
  ev : WorldRevisionEvent,
) -> Unit {
  if !browser_mounted.val || !store.is_open() {
    return
  }
  idb_remote_rev_events.val = idb_remote_rev_events.val + 1
  let _ = store.list_slots(fn(res) {
    match res {
      Ok(dir) => {
        idb_directory.val = dir
        sync_menu_world_slots_from_directory()
        // If another tab advanced the active world's committed revision, notify politely
        if engine_state.val is Some(st) {
          for slot in dir.slots {
            if slot.id == st.world_id && slot.rev > st.save_rev {
              enqueue_host_toast(
                "World " +
                slot.name +
                " updated in another tab (rev " +
                slot.rev.to_string() +
                ").",
                level=@menu_widgets.ToastWarning,
                dedupe_key=Some(
                  "remote-rev-" +
                  slot.id +
                  "-" +
                  ev.db_revision.revision.to_string(),
                ),
              )
              break
            }
          }
        }
      }
      Err(_) => ()
    }
  })
}

///|
fn make_browser_client_id() -> String {
  let ms = @browser.now_ms().to_int64().to_string()
  let rnd = (@browser.random_f64() * 1000000.0).to_int().to_string()
  "sc-tab-" + ms + "-" + rnd
}

///|
fn boot_idb_store() -> Unit {
  if !@browser.is_browser() || idb_opening.val || idb_store.val is Some(_) {
    return
  }
  idb_opening.val = true
  idb_ready.val = false
  idb_unavailable_reason.val = None
  let cid = make_browser_client_id()
  idb_client_id.val = cid
  let _ = WorldStoreIdb::open_browser(
    client_id=cid,
    on_state=fn(st) {
      match st {
        @idb.OpenBlocked(..) =>
          enqueue_host_toast(
            "World storage upgrade waiting on another tab.",
            level=@menu_widgets.ToastWarning,
            dedupe_key=Some("idb-blocked"),
          )
        @idb.OpenVersionChange(..) =>
          enqueue_host_toast(
            "Another tab requested a storage schema update.",
            level=@menu_widgets.ToastInfo,
            dedupe_key=Some("idb-versionchange"),
          )
      }
    },
    fn(res) {
      idb_opening.val = false
      match res {
        Ok(store) => {
          idb_store.val = Some(store)
          idb_unavailable_reason.val = None
          match idb_rev_sub_abort.val {
            Some(prev) => prev.abort()
            None => ()
          }
          idb_rev_sub_abort.val = Some(
            store.subscribe_revisions(fn(ev) {
              handle_remote_revision_event(store, ev)
            }),
          )
          let _ = store.migrate_legacy_snapshots(LiveBrowser, fn(mres) {
            match mres {
              Ok(report) => {
                idb_migration_report.val = Some(report)
                if !report.migrated_ids.is_empty() {
                  enqueue_host_toast(
                    "Migrated " +
                    report.migrated_ids.length().to_string() +
                    " legacy browser save(s) to IndexedDB.",
                    level=@menu_widgets.ToastInfo,
                    dedupe_key=Some("idb-legacy-migrated"),
                  )
                }
                if !report.unreadable_slots.is_empty() {
                  enqueue_host_toast(
                    report.unreadable_slots.length().to_string() +
                    " legacy save slot(s) were unreadable; original browser data preserved.",
                    level=@menu_widgets.ToastWarning,
                    dedupe_key=Some("idb-legacy-unreadable"),
                  )
                }
              }
              Err(err) =>
                enqueue_host_toast(
                  "Legacy migration warning: " + format_world_store_error(err),
                  level=@menu_widgets.ToastWarning,
                  dedupe_key=Some("idb-legacy-err"),
                )
            }
            refresh_idb_directory_and_quota(store, fn() {
              idb_ready.val = true
              flush_idb_waiters()
            })
          })
        }
        Err(err) => {
          let detail = format_world_store_error(err)
          idb_store.val = None
          idb_unavailable_reason.val = Some(detail)
          idb_ready.val = true
          enqueue_host_toast(
            detail + " In-memory backup export remains available.",
            level=@menu_widgets.ToastError,
            duration_ms=0,
            dedupe_key=Some("idb-unavailable"),
          )
          flush_idb_waiters()
        }
      }
    },
  )
}

///|
fn ensure_distinct_unsaved_world_id(st : EngineState) -> Unit {
  if st.save_rev != 0 {
    return
  }
  let mut collides = false
  for slot in idb_directory.val.slots {
    if slot.id == st.world_id {
      collides = true
      break
    }
  }
  if collides {
    let (wid, wname) = WorldStoreIdb::allocate_slot_id(
      idb_directory.val,
      st.world.seed.to_string(),
      st.mode.to_name(),
      instance_tag=idb_client_id.val,
    )
    st.world_id = wid
    st.world_name = wname
  }
}

///|
fn notify_save_failure(
  world_id : String,
  request_id : Int32?,
  silent : Bool,
  err : WorldStoreError,
) -> Unit {
  idb_has_failed_save.val = true
  match request_id {
    Some(rid) => {
      let outcome = match err {
        RevisionConflict(expected_rev~, actual_rev~, ..) =>
          @menu_widgets.SaveConflict(expected_rev~, actual_rev~)
        QuotaExceeded(reason~, ..) =>
          @menu_widgets.SaveQuotaExceeded(detail=reason)
        other =>
          @menu_widgets.SaveFailed(detail=format_world_store_error(other))
      }
      dispatch_menu_msg(
        @menu_widgets.AsyncStorageCompleted(
          request_id=rid,
          world_id~,
          outcome~,
        ),
      )
    }
    None =>
      match err {
        QuotaExceeded(world_id=ewid, reason~, ..) => {
          let failed_wid = if ewid.length() > 0 { ewid } else { world_id }
          let msg = "Storage quota exceeded while saving " +
            failed_wid +
            ": " +
            reason +
            " Export a .slnbk backup to preserve in-memory edits."
          let base_q = match idb_storage_status.val {
            Some(status) =>
              storage_status_to_quota_view(
                status,
                warning_message=Some(msg),
                failed_save_world_id=Some(failed_wid),
              )
            None =>
              match menu_ctrl.val {
                Some(ctrl) if ctrl.is_mounted() =>
                  {
                    ..ctrl.model().storage_quota,
                    warning_message: Some(msg),
                    failed_save_world_id: Some(failed_wid),
                  }
                _ =>
                  {
                    ..@menu_widgets.StorageQuotaView::unknown(),
                    warning_message: Some(msg),
                    failed_save_world_id: Some(failed_wid),
                  }
              }
          }
          dispatch_menu_msg(@menu_widgets.SetStorageQuota(base_q))
          enqueue_host_toast(
            msg,
            level=@menu_widgets.ToastError,
            duration_ms=0,
            dedupe_key=Some("quota-" + failed_wid),
          )
          if !silent {
            match menu_ctrl.val {
              Some(ctrl) if ctrl.is_mounted() &&
                !ctrl.model().is_modal_open(@menu_widgets.WorldSlots) =>
                dispatch_menu_msg(
                  @menu_widgets.OpenModal(
                    kind=@menu_widgets.WorldSlots,
                    opener_ref=Some("btn-save-world"),
                    fallback_ref=Some(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID),
                  ),
                )
              _ => ()
            }
          }
        }
        other =>
          if !silent {
            enqueue_host_toast(
              format_world_store_error(other),
              level=@menu_widgets.ToastError,
              duration_ms=0,
              dedupe_key=Some("save-err-" + world_id),
            )
          } else {
            match other {
              RevisionConflict(..) | StorageLost(_) =>
                enqueue_host_toast(
                  format_world_store_error(other),
                  level=@menu_widgets.ToastError,
                  duration_ms=0,
                  dedupe_key=Some("autosave-err-" + world_id),
                )
              _ => ()
            }
          }
      }
  }
}

///|
fn flush_save_waiters(res : Result[WorldSaveOutcome, WorldStoreError]) -> Unit {
  if idb_save_waiters.is_empty() {
    return
  }
  let waiters = idb_save_waiters.copy()
  idb_save_waiters.clear()
  for cb in waiters {
    cb(res)
  }
}

///|
fn save_active_world_async(
  silent? : Bool = false,
  force? : Bool = false,
  request_id? : Int32? = None,
  expected_rev_override? : Int32? = None,
  on_done? : (Result[WorldSaveOutcome, WorldStoreError]) -> Unit = fn(_) { () },
) -> Unit {
  let complete = fn(res : Result[WorldSaveOutcome, WorldStoreError]) {
    on_done(res)
    flush_save_waiters(res)
  }
  if engine_state.val is None {
    complete(Err(ValidationError("engine not initialized")))
    return
  }
  if !force && !@browser.host_is_session_active() {
    complete(
      Err(ValidationError("passive preview session is not armed for save")),
    )
    return
  }
  if idb_save_inflight.val {
    if silent {
      pending_followup_autosave.val = true
      on_done(Err(Cancelled))
      return
    }
    let wid = get_or_init_state().world_id
    let err = ValidationError("save already in progress")
    notify_save_failure(wid, request_id, silent, err)
    on_done(Err(err))
    return
  }
  with_idb_store(fn(sres) {
    match sres {
      Err(e) => {
        let wid = match engine_state.val {
          Some(st) => st.world_id
          None => ""
        }
        notify_save_failure(wid, request_id, silent, e)
        complete(Err(e))
      }
      Ok(store) => {
        let st = get_or_init_state()
        ensure_distinct_unsaved_world_id(st)
        let exp = match expected_rev_override {
          Some(r) => r
          None => st.save_rev
        }
        let pre_save_fingerprint = compute_engine_dirty_fingerprint(st)
        let req = capture_active_world_save_request(
          expected_rev=exp,
          only_changed_chunks=true,
          replace_all_chunks=true,
          set_active=true,
        )
        idb_save_inflight.val = true
        let _ = store.save_world(req, fn(res) {
          idb_save_inflight.val = false
          match res {
            Ok(outcome) => {
              let mut edited_during_save = false
              if engine_state.val is Some(cur) && cur.world_id == outcome.world_id {
                edited_during_save = apply_committed_save_baseline(
                  cur,
                  outcome.committed_rev,
                  pre_save_fingerprint,
                )
              }
              refresh_idb_directory_and_quota(store, fn() {
                match request_id {
                  Some(rid) =>
                    dispatch_menu_msg(
                      @menu_widgets.AsyncStorageCompleted(
                        request_id=rid,
                        world_id=outcome.world_id,
                        outcome=@menu_widgets.SaveSucceeded(
                          rev=outcome.committed_rev,
                        ),
                      ),
                    )
                  None =>
                    if !silent {
                      let wname = match engine_state.val {
                        Some(cur) => cur.world_name
                        None => outcome.world_id
                      }
                      enqueue_host_toast(
                        "Saved " +
                        wname +
                        " (rev " +
                        outcome.committed_rev.to_string() +
                        ")",
                        level=@menu_widgets.ToastSuccess,
                        dedupe_key=Some(
                          "save-ok-" +
                          outcome.world_id +
                          "-" +
                          outcome.committed_rev.to_string(),
                        ),
                      )
                    }
                }
                complete(Ok(outcome))
                if pending_followup_autosave.val {
                  pending_followup_autosave.val = false
                  if @browser.host_is_session_active() &&
                    (edited_during_save || active_world_has_unsaved_edits()) {
                    save_active_world_async(silent=true)
                  }
                }
              })
            }
            Err(err) => {
              pending_followup_autosave.val = false
              notify_save_failure(req.meta.id, request_id, silent, err)
              complete(Err(err))
            }
          }
        })
      }
    }
  })
}

///|
fn load_world_async(
  world_id : String,
  enter_after? : Bool = true,
  request_id? : Int32? = None,
  on_done? : (Result[WorldLoadOutcome, WorldStoreError]) -> Unit = fn(_) { () },
) -> Unit {
  let (mount_gen, my_seq) = begin_guarded_load_token(request_id)
  let handle_stale_drop = fn() {
    host_stale_loads_dropped.val = host_stale_loads_dropped.val + 1
    if host_mount_gen.val == mount_gen {
      match request_id {
        Some(rid) =>
          dispatch_menu_msg(
            @menu_widgets.AsyncStorageCompleted(
              request_id=rid,
              world_id~,
              outcome=@menu_widgets.LoadFailed(detail="superseded"),
            ),
          )
        None => ()
      }
    }
    on_done(Err(Cancelled))
  }
  with_idb_store(fn(sres) {
    if !is_guarded_load_current(mount_gen, my_seq, request_id) {
      handle_stale_drop()
      return
    }
    match sres {
      Err(e) => {
        current_inflight_load_seq.val = 0
        current_inflight_load_request_id.val = None
        if enter_after && !@browser.host_is_playing() {
          @browser.host_exit_pointer_lock()
        }
        match request_id {
          Some(rid) =>
            dispatch_menu_msg(
              @menu_widgets.AsyncStorageCompleted(
                request_id=rid,
                world_id~,
                outcome=@menu_widgets.LoadFailed(
                  detail=format_world_store_error(e),
                ),
              ),
            )
          None =>
            enqueue_host_toast(
              format_world_store_error(e),
              level=@menu_widgets.ToastError,
            )
        }
        on_done(Err(e))
      }
      Ok(store) => {
        let _ = store.load_world(world_id, fn(res) {
          if !is_guarded_load_current(mount_gen, my_seq, request_id) {
            handle_stale_drop()
            return
          }
          match res {
            Err(e) => {
              current_inflight_load_seq.val = 0
              current_inflight_load_request_id.val = None
              if enter_after && !@browser.host_is_playing() {
                @browser.host_exit_pointer_lock()
              }
              match request_id {
                Some(rid) =>
                  dispatch_menu_msg(
                    @menu_widgets.AsyncStorageCompleted(
                      request_id=rid,
                      world_id~,
                      outcome=@menu_widgets.LoadFailed(
                        detail=format_world_store_error(e),
                      ),
                    ),
                  )
                None =>
                  enqueue_host_toast(
                    format_world_store_error(e),
                    level=@menu_widgets.ToastError,
                  )
              }
              on_done(Err(e))
            }
            Ok(loaded) =>
              match
                try_apply_guarded_load_snapshot(
                  mount_gen,
                  my_seq,
                  request_id,
                  loaded.snapshot,
                ) {
                Err(Cancelled) => {
                  if host_mount_gen.val == mount_gen {
                    match request_id {
                      Some(rid) =>
                        dispatch_menu_msg(
                          @menu_widgets.AsyncStorageCompleted(
                            request_id=rid,
                            world_id~,
                            outcome=@menu_widgets.LoadFailed(
                              detail="superseded",
                            ),
                          ),
                        )
                      None => ()
                    }
                  }
                  on_done(Err(Cancelled))
                }
                Err(ve) => {
                  let reason = format_world_store_error(ve)
                  if enter_after && !@browser.host_is_playing() {
                    @browser.host_exit_pointer_lock()
                  }
                  match request_id {
                    Some(rid) =>
                      dispatch_menu_msg(
                        @menu_widgets.AsyncStorageCompleted(
                          request_id=rid,
                          world_id~,
                          outcome=@menu_widgets.LoadFailed(detail=reason),
                        ),
                      )
                    None =>
                      enqueue_host_toast(
                        "Failed to apply world snapshot: " + reason,
                        level=@menu_widgets.ToastError,
                      )
                  }
                  on_done(Err(ve))
                }
                Ok(world_hash) => {
                  if engine_state.val is Some(st) {
                    record_committed_baseline(st, loaded.snapshot.meta.rev)
                    @browser.host_sync_loaded_world(
                      st.world.seed.to_string(),
                      st.mode.to_name(),
                      st.difficulty.to_name(),
                      st.player.yaw,
                      st.player.pitch,
                      world_hash.to_string(),
                    )
                  }
                  sync_menu_world_slots_from_directory()
                  sync_menu_recipe_snapshot_from_engine()
                  match request_id {
                    Some(rid) =>
                      dispatch_menu_msg(
                        @menu_widgets.AsyncStorageCompleted(
                          request_id=rid,
                          world_id~,
                          outcome=@menu_widgets.LoadSucceeded(
                            rev=loaded.snapshot.meta.rev,
                          ),
                        ),
                      )
                    None =>
                      enqueue_host_toast(
                        "Loaded " +
                        loaded.snapshot.meta.name +
                        " (rev " +
                        loaded.snapshot.meta.rev.to_string() +
                        ")",
                        level=@menu_widgets.ToastSuccess,
                        dedupe_key=Some(
                          "load-ok-" +
                          world_id +
                          "-" +
                          loaded.snapshot.meta.rev.to_string(),
                        ),
                      )
                  }
                  if enter_after {
                    dispatch_menu_msg(@menu_widgets.CloseAllModals)
                    @browser.host_enter_world(true)
                  }
                  on_done(Ok(loaded))
                }
              }
          }
        })
      }
    }
  })
}

///|
fn resume_active_world_async(
  on_done? : (Result[WorldLoadOutcome, WorldStoreError]) -> Unit = fn(_) { () },
) -> Unit {
  let (mount_gen, my_seq) = begin_guarded_load_token(None)
  with_idb_store(fn(sres) {
    if !is_guarded_load_current(mount_gen, my_seq, None) {
      host_stale_loads_dropped.val = host_stale_loads_dropped.val + 1
      on_done(Err(Cancelled))
      return
    }
    match sres {
      Err(e) => {
        current_inflight_load_seq.val = 0
        current_inflight_load_request_id.val = None
        if !@browser.host_is_playing() {
          @browser.host_exit_pointer_lock()
        }
        enqueue_host_toast(
          format_world_store_error(e),
          level=@menu_widgets.ToastError,
        )
        on_done(Err(e))
      }
      Ok(store) => {
        let _ = store.list_slots(fn(lres) {
          if !is_guarded_load_current(mount_gen, my_seq, None) {
            host_stale_loads_dropped.val = host_stale_loads_dropped.val + 1
            on_done(Err(Cancelled))
            return
          }
          match lres {
            Err(e) => {
              current_inflight_load_seq.val = 0
              current_inflight_load_request_id.val = None
              if !@browser.host_is_playing() {
                @browser.host_exit_pointer_lock()
              }
              enqueue_host_toast(
                format_world_store_error(e),
                level=@menu_widgets.ToastError,
              )
              on_done(Err(e))
            }
            Ok(dir) => {
              idb_directory.val = dir
              sync_menu_world_slots_from_directory()
              let mut target_id = ""
              if dir.active_id.length() > 0 {
                for s in dir.slots {
                  if s.id == dir.active_id {
                    target_id = dir.active_id
                    break
                  }
                }
              }
              if target_id.length() == 0 && !dir.slots.is_empty() {
                target_id = dir.slots[0].id
              }
              if target_id.length() == 0 {
                current_inflight_load_seq.val = 0
                current_inflight_load_request_id.val = None
                if !@browser.host_is_playing() {
                  @browser.host_exit_pointer_lock()
                }
                let err = NotFound("no saved world in IndexedDB")
                enqueue_host_toast(
                  "No saved browser world available to resume.",
                  level=@menu_widgets.ToastInfo,
                )
                on_done(Err(err))
              } else {
                load_world_async(target_id, enter_after=true, on_done~)
              }
            }
          }
        })
      }
    }
  })
}

///|
fn backup_filename(exp : WorldBackupExport) -> String {
  "selunecraft-" + exp.world_id + "-r" + exp.rev.to_string() + ".slnbk"
}

///|
fn export_world_async(
  world_id : String,
  in_memory : Bool,
  trigger_download? : Bool = true,
  request_id? : Int32? = None,
  on_done? : (Result[WorldBackupExport, WorldStoreError]) -> Unit = fn(_) { () },
) -> Unit {
  let finish = fn(res : Result[WorldBackupExport, WorldStoreError]) {
    match res {
      Ok(exp) => {
        let fname = backup_filename(exp)
        if trigger_download {
          ignore(
            @browser.trigger_bytes_download(
              fname,
              "application/octet-stream",
              exp.encoded,
            ),
          )
        }
        match request_id {
          Some(rid) =>
            dispatch_menu_msg(
              @menu_widgets.AsyncStorageCompleted(
                request_id=rid,
                world_id=exp.world_id,
                outcome=@menu_widgets.ExportSucceeded(filename=fname),
              ),
            )
          None =>
            enqueue_host_toast(
              "Exported SHA-256 backup " + fname,
              level=@menu_widgets.ToastSuccess,
              dedupe_key=Some("export-ok-" + fname),
            )
        }
        on_done(Ok(exp))
      }
      Err(err) => {
        let detail = format_world_store_error(err)
        match request_id {
          Some(rid) =>
            dispatch_menu_msg(
              @menu_widgets.AsyncStorageCompleted(
                request_id=rid,
                world_id~,
                outcome=@menu_widgets.ExportFailed(detail~),
              ),
            )
          None =>
            enqueue_host_toast(detail, level=@menu_widgets.ToastError)
        }
        on_done(Err(err))
      }
    }
  }
  if in_memory {
    // Strictly bind in-memory export to the active world's ID (`SCJ-009`):
    // NEVER export the active world's in-memory state under an empty or mismatched world_id!
    if world_id.length() == 0 {
      finish(
        Err(
          ValidationError(
            "In-memory export rejected: world_id must be non-empty",
          ),
        ),
      )
      return
    }
    let active_wid = match engine_state.val {
      Some(st) => st.world_id
      None => ""
    }
    let matches_active = active_wid.length() > 0 && world_id == active_wid
    if matches_active {
      // Works even when IndexedDB or Web Locks are unavailable (`SCJ-006`, `SCJ-007`)
      let snap = capture_active_world_snapshot(only_changed_chunks=true)
      match idb_store.val {
        Some(store) if store.is_open() => {
          let _ = store.export_world_backup(InMemorySnapshot(snap), finish)
        }
        _ => finish(WorldStoreIdb::export_snapshot_bytes(snap))
      }
      return
    }
    // Requested world_id does not match the active in-memory world:
    // export the matching StoredWorld(world_id) if IDB is open, otherwise fail cleanly.
    match idb_store.val {
      Some(store) if store.is_open() => {
        let _ = store.export_world_backup(StoredWorld(world_id), finish)
      }
      _ =>
        finish(
          Err(
            ValidationError(
              "In-memory export rejected: requested world " +
              world_id +
              " does not match active world " +
              active_wid,
            ),
          ),
        )
    }
    return
  }
  with_idb_store(fn(sres) {
    match sres {
      Err(e) => finish(Err(e))
      Ok(store) => {
        let _ = store.export_world_backup(StoredWorld(world_id), finish)
      }
    }
  })
}

///|
fn import_world_bytes_async(
  raw_bytes : Bytes,
  target : WorldImportTarget,
  load_after? : Bool = true,
  on_done? : (Result[WorldImportOutcome, WorldStoreError]) -> Unit = fn(_) { () },
) -> Unit {
  with_idb_store(fn(sres) {
    match sres {
      Err(e) => {
        enqueue_host_toast(
          format_world_store_error(e),
          level=@menu_widgets.ToastError,
        )
        on_done(Err(e))
      }
      Ok(store) => {
        let _ = store.import_world_backup(raw_bytes, target~, fn(res) {
          match res {
            Err(e) => {
              enqueue_host_toast(
                format_world_store_error(e),
                level=@menu_widgets.ToastError,
              )
              on_done(Err(e))
            }
            Ok(outcome) =>
              refresh_idb_directory_and_quota(store, fn() {
                enqueue_host_toast(
                  "Imported " +
                  outcome.world_name +
                  " (" +
                  outcome.source_format +
                  ", rev " +
                  outcome.committed_rev.to_string() +
                  ")",
                  level=@menu_widgets.ToastSuccess,
                  dedupe_key=Some(
                    "import-ok-" +
                    outcome.world_id +
                    "-" +
                    outcome.committed_rev.to_string(),
                  ),
                )
                if load_after {
                  load_world_async(outcome.world_id, enter_after=false, on_done=fn(
                    _,
                  ) {
                    on_done(Ok(outcome))
                  })
                } else {
                  on_done(Ok(outcome))
                }
              })
          }
        })
      }
    }
  })
}

///|
fn lookup_dir_slot_rev(world_id : String) -> Int32? {
  for s in idb_directory.val.slots {
    if s.id == world_id {
      return Some(s.rev)
    }
  }
  None
}

///|
fn rename_world_async(
  world_id : String,
  new_name : String,
  request_id? : Int32? = None,
  on_done? : (Result[WorldRecordMeta, WorldStoreError]) -> Unit = fn(_) { () },
) -> Unit {
  with_idb_store(fn(sres) {
    match sres {
      Err(e) => {
        match request_id {
          Some(rid) =>
            dispatch_menu_msg(
              @menu_widgets.AsyncStorageCompleted(
                request_id=rid,
                world_id~,
                outcome=@menu_widgets.RenameFailed(
                  detail=format_world_store_error(e),
                ),
              ),
            )
          None =>
            enqueue_host_toast(
              format_world_store_error(e),
              level=@menu_widgets.ToastError,
            )
        }
        on_done(Err(e))
      }
      Ok(store) => {
        let expected_rev = lookup_dir_slot_rev(world_id)
        let _ = store.rename_slot(world_id, new_name, expected_rev?, fn(res) {
          match res {
            Err(e) => {
              match request_id {
                Some(rid) =>
                  dispatch_menu_msg(
                    @menu_widgets.AsyncStorageCompleted(
                      request_id=rid,
                      world_id~,
                      outcome=@menu_widgets.RenameFailed(
                        detail=format_world_store_error(e),
                      ),
                    ),
                  )
                None =>
                  enqueue_host_toast(
                    format_world_store_error(e),
                    level=@menu_widgets.ToastError,
                  )
              }
              on_done(Err(e))
            }
            Ok(meta) => {
              if engine_state.val is Some(st) && st.world_id == world_id {
                st.world_name = meta.name
                st.save_rev = meta.rev
                record_committed_baseline(st, meta.rev)
              }
              refresh_idb_directory_and_quota(store, fn() {
                match request_id {
                  Some(rid) =>
                    dispatch_menu_msg(
                      @menu_widgets.AsyncStorageCompleted(
                        request_id=rid,
                        world_id~,
                        outcome=@menu_widgets.RenameSucceeded(
                          new_name=meta.name,
                        ),
                      ),
                    )
                  None =>
                    enqueue_host_toast(
                      "Renamed world to " + meta.name,
                      level=@menu_widgets.ToastSuccess,
                    )
                }
                on_done(Ok(meta))
              })
            }
          }
        })
      }
    }
  })
}

///|
fn delete_world_async(
  world_id : String,
  request_id? : Int32? = None,
  on_done? : (Result[WorldSlotDirectory, WorldStoreError]) -> Unit = fn(_) { () },
) -> Unit {
  with_idb_store(fn(sres) {
    match sres {
      Err(e) => {
        match request_id {
          Some(rid) =>
            dispatch_menu_msg(
              @menu_widgets.AsyncStorageCompleted(
                request_id=rid,
                world_id~,
                outcome=@menu_widgets.DeleteFailed(
                  detail=format_world_store_error(e),
                ),
              ),
            )
          None =>
            enqueue_host_toast(
              format_world_store_error(e),
              level=@menu_widgets.ToastError,
            )
        }
        on_done(Err(e))
      }
      Ok(store) => {
        let expected_rev = lookup_dir_slot_rev(world_id)
        let _ = store.delete_slot(world_id, expected_rev?, fn(res) {
          match res {
            Err(e) => {
              match request_id {
                Some(rid) =>
                  dispatch_menu_msg(
                    @menu_widgets.AsyncStorageCompleted(
                      request_id=rid,
                      world_id~,
                      outcome=@menu_widgets.DeleteFailed(
                        detail=format_world_store_error(e),
                      ),
                    ),
                  )
                None =>
                  enqueue_host_toast(
                    format_world_store_error(e),
                    level=@menu_widgets.ToastError,
                  )
              }
              on_done(Err(e))
            }
            Ok(dir) => {
              idb_directory.val = dir
              if engine_state.val is Some(st) && st.world_id == world_id {
                st.save_rev = 0
              }
              match request_id {
                Some(rid) =>
                  dispatch_menu_msg(
                    @menu_widgets.AsyncStorageCompleted(
                      request_id=rid,
                      world_id~,
                      outcome=@menu_widgets.DeleteSucceeded,
                    ),
                  )
                None =>
                  dispatch_menu_msg(
                    @menu_widgets.WorldRowDeleted(world_id~),
                  )
              }
              refresh_idb_directory_and_quota(store, fn() { on_done(Ok(dir)) })
            }
          }
        })
      }
    }
  })
}

///|
fn request_quit_with_commit_check(
  discard_unsaved : Bool,
  on_done? : (Bool, String) -> Unit = fn(_, _) { () },
) -> Unit {
  if discard_unsaved || !@browser.host_is_session_active() {
    idb_has_failed_save.val = false
    dispatch_menu_msg(@menu_widgets.CloseAllModals)
    @browser.host_show_pause_overlay(true)
    on_done(true, "quit_to_title")
    return
  }
  // SCJ-010: Commit before quitting; report failed commit before offering to discard edits!
  save_active_world_async(silent=false, force=false, on_done=fn(res) {
    match res {
      Ok(_) => {
        dispatch_menu_msg(@menu_widgets.CloseAllModals)
        @browser.host_show_pause_overlay(true)
        on_done(true, "saved_and_quit")
      }
      Err(err) => {
        let reason = format_world_store_error(err)
        dispatch_menu_msg(
          @menu_widgets.RequestQuitClicked(has_unsaved_edits=true),
        )
        on_done(false, reason)
      }
    }
  })
}

///|
fn handle_menu_effect(eff : @menu_widgets.MenuEffect) -> Unit {
  match eff {
    @menu_widgets.ClearHeldGameplayInput => {
      mc_cancel_held_input()
      held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
      @browser.host_clear_held_keys()
      @browser.host_exit_pointer_lock()
    }
    @menu_widgets.SetBackgroundInert(inert) => set_background_inert_dom(inert)
    @menu_widgets.ApplyFocus(fc) => apply_focus_command_dom(fc)
    @menu_widgets.RequestSaveWorld(world_id=_, request_id~) => {
      let exp_override = idb_next_save_expected_rev.val
      idb_next_save_expected_rev.val = None
      save_active_world_async(
        silent=false,
        force=true,
        request_id=Some(request_id),
        expected_rev_override=exp_override,
      )
    }
    @menu_widgets.RequestLoadWorld(world_id~, request_id~) => {
      @browser.host_unlock_audio_gesture()
      load_world_async(world_id, enter_after=true, request_id=Some(request_id))
    }
    @menu_widgets.RequestExportWorld(world_id~, in_memory~, request_id~) =>
      export_world_async(
        world_id,
        in_memory,
        trigger_download=true,
        request_id=Some(request_id),
      )
    @menu_widgets.RequestRenameWorld(world_id~, new_name~, request_id~) =>
      rename_world_async(world_id, new_name, request_id=Some(request_id))
    @menu_widgets.RequestDeleteWorld(world_id~, request_id~) =>
      delete_world_async(world_id, request_id=Some(request_id))
    @menu_widgets.RequestStoragePersistence =>
      with_idb_store(fn(sres) {
        match sres {
          Ok(store) => {
            let _ = store.request_storage_persistence(fn(status) {
              idb_storage_status.val = Some(status)
              dispatch_menu_msg(
                @menu_widgets.SetStorageQuota(
                  storage_status_to_quota_view(status),
                ),
              )
              dispatch_menu_msg(
                @menu_widgets.AsyncStorageCompleted(
                  request_id=0,
                  world_id="",
                  outcome=@menu_widgets.PersistenceResult(
                    map_store_persistence_status(status.persistence),
                  ),
                ),
              )
            })
          }
          Err(e) =>
            dispatch_menu_msg(
              @menu_widgets.AsyncStorageCompleted(
                request_id=0,
                world_id="",
                outcome=@menu_widgets.PersistenceResult(
                  @menu_widgets.PersistenceUnavailable(
                    format_world_store_error(e),
                  ),
                ),
              ),
            )
        }
      })
    @menu_widgets.RequestRefreshWorldSlots =>
      with_idb_store(fn(sres) {
        match sres {
          Ok(store) => refresh_idb_directory_and_quota(store, fn() { () })
          Err(_) => sync_menu_world_slots_from_directory()
        }
      })
    @menu_widgets.RequestQuitToTitle(discard_unsaved~) =>
      request_quit_with_commit_check(discard_unsaved)
    @menu_widgets.ApplyHostSettings(cfg) => {
      let clamped = cfg.clamped()
      host_settings.val = clamped
      @browser.host_apply_settings(clamped.to_json_string())
    }
    @menu_widgets.ResumeGameplay =>
      if is_overlay_hidden() && !@browser.host_is_playing() {
        @browser.host_enter_world(false)
      }
    @menu_widgets.CloseInventoryOverlay =>
      if is_container_backdrop_open() {
        @browser.host_close_screen()
      }
    @menu_widgets.ActivateInventorySlot(_) => ()
    @menu_widgets.AnnounceToast(..) => ()
  }
}

///|
fn render_world_list_dom(
  container : @browser.DomEl,
  dir : WorldSlotDirectory,
  active_id : String,
) -> Unit {
  @browser.el_set_text(container, "")
  let header = @browser.dom_create("div")
  @browser.el_set_class(header, "mbt-worlds-header")
  let title = @browser.dom_create("span")
  @browser.el_set_text(
    title,
    "Saved Browser Worlds (" + dir.slots.length().to_string() + ")",
  )
  @browser.el_append(header, title)
  let manage_btn = @browser.dom_create("button")
  @browser.el_set_attr(manage_btn, "type", "button")
  @browser.el_set_class(manage_btn, "mbt-btn-mini")
  @browser.el_set_attr(manage_btn, "data-mbt-open-worlds-modal", "1")
  @browser.el_set_text(manage_btn, "Manage Slots")
  @browser.el_append(header, manage_btn)
  @browser.el_append(container, header)
  if dir.slots.is_empty() {
    let empty = @browser.dom_create("div")
    @browser.el_set_class(empty, "mbt-worlds-empty")
    @browser.el_set_text(
      empty,
      "No saved worlds in IndexedDB yet. Enter a world to save.",
    )
    @browser.el_append(container, empty)
    return
  }
  let ul = @browser.dom_create("ul")
  @browser.el_set_class(ul, "mbt-worlds-items")
  for s in dir.slots {
    let li = @browser.dom_create("li")
    @browser.el_set_class(
      li,
      if s.id == active_id {
        "mbt-world-row is-active"
      } else {
        "mbt-world-row"
      },
    )
    @browser.el_set_attr(li, "data-world-id", s.id)
    let meta = @browser.dom_create("div")
    @browser.el_set_class(meta, "mbt-world-meta")
    let strong = @browser.dom_create("strong")
    @browser.el_set_text(strong, s.name)
    let sub = @browser.dom_create("span")
    @browser.el_set_text(
      sub,
      "Seed " +
      s.seed +
      " · " +
      s.mode +
      " · " +
      s.difficulty +
      " · rev " +
      s.rev.to_string(),
    )
    @browser.el_append(meta, strong)
    @browser.el_append(meta, sub)
    let actions = @browser.dom_create("div")
    @browser.el_set_class(actions, "mbt-world-actions")
    let load_btn = @browser.dom_create("button")
    @browser.el_set_attr(load_btn, "type", "button")
    @browser.el_set_class(load_btn, "mbt-btn-mini")
    @browser.el_set_attr(load_btn, "data-mbt-load-world", s.id)
    @browser.el_set_text(load_btn, "Load")
    let export_btn = @browser.dom_create("button")
    @browser.el_set_attr(export_btn, "type", "button")
    @browser.el_set_class(export_btn, "mbt-btn-mini")
    @browser.el_set_attr(export_btn, "data-mbt-export-world", s.id)
    @browser.el_set_text(export_btn, "Export")
    @browser.el_append(actions, load_btn)
    @browser.el_append(actions, export_btn)
    @browser.el_append(li, meta)
    @browser.el_append(li, actions)
    @browser.el_append(ul, li)
  }
  @browser.el_append(container, ul)
}

///|
fn refresh_browser_world_list(force : Bool) -> Unit {
  if !@browser.is_browser() {
    return
  }
  match @browser.dom_get("mbt-world-list") {
    Some(container) => {
      let dir = idb_directory.val
      let active_id = match engine_state.val {
        Some(st) => st.world_id
        None => dir.active_id
      }
      let sb = StringBuilder(capacity=256)
      sb.write_string(active_id)
      sb.write_char('|')
      sb.write_string(dir.active_id)
      sb.write_char('|')
      for s in dir.slots {
        sb.write_string(s.id)
        sb.write_char(':')
        sb.write_string(s.name)
        sb.write_char(':')
        sb.write_string(s.rev.to_string())
        sb.write_char(';')
      }
      let sig = sb.to_string()
      if !force && sig == last_world_list_sig.val {
        return
      }
      last_world_list_sig.val = sig
      render_world_list_dom(container, dir, active_id)
    }
    None => ()
  }
}

///|
fn track_listener(id : Int32) -> Unit {
  if id > 0 {
    dom_listener_ids.push(id)
  }
}

///|
fn mount_world_list_panel() -> Unit {
  let panel = match @browser.dom_get("mbt-world-list") {
    Some(existing) => existing
    None => {
      let el = @browser.dom_create("section")
      @browser.el_set_id(el, "mbt-world-list")
      @browser.el_set_class(el, "mbt-world-list")
      @browser.el_set_attr(el, "aria-label", "Saved Browser Worlds")
      match @browser.dom_get("world-create-panel") {
        Some(wcp) => @browser.el_append(wcp, el)
        None =>
          match @browser.dom_get("title-overlay") {
            Some(ov) => @browser.el_append(ov, el)
            None => ()
          }
      }
      el
    }
  }
  track_listener(
    @browser.el_on_click_attr_handle(panel, "data-mbt-open-worlds-modal", fn(
      _v,
    ) {
      dispatch_menu_msg(
        @menu_widgets.OpenModal(
          kind=@menu_widgets.WorldSlots,
          opener_ref=Some("sc-btn-worlds"),
          fallback_ref=Some(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID),
        ),
      )
    }),
  )
  track_listener(
    @browser.el_on_click_attr_handle(panel, "data-mbt-load-world", fn(wid) {
      // Preserve trusted gesture for AudioContext unlock before awaiting IndexedDB (`SCJ-010`)
      @browser.host_unlock_audio_gesture()
      load_world_async(wid, enter_after=true)
    }),
  )
  track_listener(
    @browser.el_on_click_attr_handle(panel, "data-mbt-export-world", fn(wid) {
      let in_mem = match engine_state.val {
        Some(st) => st.world_id == wid && active_world_has_unsaved_edits()
        None => false
      }
      export_world_async(wid, in_mem, trigger_download=true)
    }),
  )
  refresh_browser_world_list(true)
}

///|
fn mount_m2_overlays() -> Unit {
  let body = @browser.dom_body()
  if @browser.dom_get("mbt-placement-preview") is None {
    let pv = @browser.dom_create("div")
    @browser.el_set_id(pv, "mbt-placement-preview")
    @browser.el_set_class(pv, "mbt-place-preview hidden")
    @browser.el_set_attr(pv, "aria-live", "off")
    @browser.el_append(body, pv)
  }
  if @browser.dom_get("mbt-stalker-direction-cue") is None {
    let cue = @browser.dom_create("div")
    @browser.el_set_id(cue, "mbt-stalker-direction-cue")
    @browser.el_set_class(cue, "mbt-stalker-cue hidden")
    @browser.el_set_attr(cue, "data-stalker-direction-cue", "none")
    @browser.el_set_attr(cue, "data-active", "false")
    @browser.el_set_attr(cue, "data-dir", "none")
    @browser.el_set_attr(cue, "data-arrow", "")
    @browser.el_set_attr(cue, "role", "alert")
    @browser.el_set_attr(cue, "aria-live", "assertive")
    @browser.el_set_attr(cue, "aria-label", "Stalker Attack Direction")
    @browser.el_append(body, cue)
  }
  if @browser.dom_get("mbt-shrine-bearing") is None {
    let sb = @browser.dom_create("div")
    @browser.el_set_id(sb, "mbt-shrine-bearing")
    @browser.el_set_class(sb, "mbt-shrine-bearing hidden")
    @browser.el_set_attr(sb, "data-shrine-bearing", "false")
    @browser.el_set_attr(sb, "role", "status")
    @browser.el_set_attr(sb, "aria-live", "off")
    @browser.el_set_attr(sb, "aria-label", "Shrine Return Bearing")
    @browser.el_append(body, sb)
  }
  if @browser.dom_get("mbt-gameplay-captions") is None {
    let cap = @browser.dom_create("aside")
    @browser.el_set_id(cap, "mbt-gameplay-captions")
    @browser.el_set_class(cap, "mbt-captions")
    @browser.el_set_attr(cap, "role", "status")
    @browser.el_set_attr(cap, "aria-live", "polite")
    @browser.el_set_attr(cap, "aria-label", "Gameplay Cue Captions")
    @browser.el_append(body, cap)
  }
  let bar = match @browser.dom_get("mbt-outpost-bar") {
    Some(existing) => existing
    None => {
      let el = @browser.dom_create("section")
      @browser.el_set_id(el, "mbt-outpost-bar")
      @browser.el_set_class(el, "mbt-outpost-bar hidden")
      @browser.el_set_attr(el, "aria-label", "Shelter and Outposts")
      let status_line = @browser.dom_create("div")
      @browser.el_set_id(status_line, "mbt-outpost-status-line")
      @browser.el_set_text(status_line, "Shelter: checking...")
      @browser.el_append(el, status_line)
      let row = @browser.dom_create("div")
      @browser.el_set_class(row, "mbt-outpost-row")
      let inp = @browser.dom_create("input")
      @browser.el_set_id(inp, "mbt-outpost-name")
      @browser.el_set_class(inp, "mbt-outpost-input")
      @browser.el_set_attr(inp, "type", "text")
      @browser.el_set_value(inp, "North Ridge Outpost")
      @browser.el_set_attr(inp, "aria-label", "Outpost Name")
      let reg_btn = @browser.dom_create("button")
      @browser.el_set_attr(reg_btn, "type", "button")
      @browser.el_set_class(reg_btn, "mbt-btn-mini")
      @browser.el_set_attr(reg_btn, "data-mbt-register-outpost", "1")
      @browser.el_set_text(reg_btn, "Register")
      let shrine_btn = @browser.dom_create("button")
      @browser.el_set_attr(shrine_btn, "type", "button")
      @browser.el_set_class(shrine_btn, "mbt-btn-mini")
      @browser.el_set_attr(shrine_btn, "data-mbt-beacon-shrine", "1")
      @browser.el_set_text(shrine_btn, "Shrine")
      @browser.el_append(row, inp)
      @browser.el_append(row, reg_btn)
      @browser.el_append(row, shrine_btn)
      @browser.el_append(el, row)
      let list = @browser.dom_create("div")
      @browser.el_set_id(list, "mbt-outpost-list")
      @browser.el_set_class(list, "mbt-outpost-row")
      @browser.el_append(el, list)
      @browser.el_append(body, el)
      el
    }
  }
  track_listener(
    @browser.el_on_click_attr_handle(bar, "data-mbt-register-outpost", fn(_v) {
      let name = match @browser.dom_get("mbt-outpost-name") {
        Some(inp) => @browser.el_get_value(inp)
        None => "Outpost"
      }
      let res = mc_register_outpost(name)
      if res.contains("\"ok\":true") {
        save_active_world_async(silent=true)
        enqueue_host_toast(
          "Registered outpost: " + name,
          level=@menu_widgets.ToastSuccess,
        )
      } else {
        enqueue_host_toast(
          "Shelter needs walls, roof, closed door, and light",
          level=@menu_widgets.ToastWarning,
        )
      }
      last_outpost_sig.val = ""
      if engine_state.val is Some(st) {
        browser_sync_hud_overlays(st)
      }
    }),
  )
  track_listener(
    @browser.el_on_click_attr_handle(bar, "data-mbt-beacon-shrine", fn(_v) {
      let _ = mc_set_beacon_target("shrine")
      enqueue_host_toast("Return beacon: Moonstone Shrine")
    }),
  )
  track_listener(
    @browser.el_on_click_attr_handle(bar, "data-mbt-beacon-outpost", fn(oname) {
      let _ = mc_set_beacon_target(oname)
      enqueue_host_toast("Return beacon: " + oname)
    }),
  )
  // Mount read-only recipe journals inside inventory, crafting table, and furnace modals (`SCG-006`)
  for
    pair in [
      ("screen-inventory", "mbt-recipe-journal-inv"),
      ("screen-crafting", "mbt-recipe-journal-crafting"),
      ("screen-furnace", "mbt-recipe-journal-furnace"),
    ] {
    let (screen_id, jid) = pair
    let sec = match @browser.dom_get(jid) {
      Some(existing) => Some(existing)
      None =>
        match @browser.dom_get(screen_id) {
          Some(screen_el) => {
            let el = @browser.dom_create("section")
            @browser.el_set_id(el, jid)
            @browser.el_set_class(el, "mbt-journal")
            @browser.el_set_attr(el, "aria-label", "Recipe Journal")
            @browser.el_append(screen_el, el)
            Some(el)
          }
          None => None
        }
    }
    match sec {
      Some(el) =>
        track_listener(
          @browser.el_on_click_attr_handle(el, "data-mbt-recipe-id", fn(rid) {
            let _ = mc_select_journal_recipe(rid)
          }),
        )
      None => ()
    }
  }
}

///|
fn journal_pattern_cols_class(cols : Int32) -> String {
  if cols <= 1 {
    "mbt-journal-pattern mbt-journal-pattern--cols-1"
  } else if cols == 2 {
    "mbt-journal-pattern mbt-journal-pattern--cols-2"
  } else {
    "mbt-journal-pattern mbt-journal-pattern--cols-3"
  }
}

///|
fn render_crafting_journal_dom(
  el : @browser.DomEl,
  st : EngineState,
  station : String,
) -> Unit {
  let list = @survival.recipes_for_station(station)
  let sel_id = if st.selected_journal_recipe.length() > 0 {
    st.selected_journal_recipe
  } else if !list.is_empty() {
    list[0].id
  } else {
    ""
  }
  @browser.el_set_text(el, "")
  let head = @browser.dom_create("div")
  @browser.el_set_class(head, "mbt-journal-head")
  let h_left = @browser.dom_create("span")
  @browser.el_set_text(h_left, "Recipe Journal (Read-Only)")
  let h_right = @browser.dom_create("span")
  @browser.el_set_text(
    h_right,
    if station == "crafting" { "3x3 Table" } else { "2x2 Hand" },
  )
  @browser.el_append(head, h_left)
  @browser.el_append(head, h_right)
  @browser.el_append(el, head)
  let list_div = @browser.dom_create("div")
  @browser.el_set_class(list_div, "mbt-journal-list")
  for r in list {
    let craftable = match @survival.inspect_crafting_recipe(r.id, st.inv) {
      Some(ins) => ins.craftable
      None => false
    }
    let btn = @browser.dom_create("button")
    @browser.el_set_attr(btn, "type", "button")
    let cls = "mbt-journal-btn" +
      (if craftable { " is-ready" } else { "" }) +
      (if r.id == sel_id { " is-selected" } else { "" })
    @browser.el_set_class(btn, cls)
    @browser.el_set_attr(btn, "data-mbt-recipe-id", r.id)
    @browser.el_set_text(btn, r.output.display_name())
    @browser.el_append(list_div, btn)
  }
  @browser.el_append(el, list_div)
  match @survival.inspect_crafting_recipe(sel_id, st.inv) {
    Some(ins) => {
      let detail = @browser.dom_create("div")
      @browser.el_set_class(detail, "mbt-journal-detail")
      let title_el = @browser.dom_create("strong")
      let title_txt = if ins.output_count > 1 {
        ins.output.display_name() + " ×" + ins.output_count.to_string()
      } else {
        ins.output.display_name()
      }
      @browser.el_set_text(title_el, title_txt)
      @browser.el_append(detail, title_el)
      let sep = @browser.dom_create("span")
      @browser.el_set_text(sep, " · ")
      @browser.el_append(detail, sep)
      let status_span = @browser.dom_create("span")
      if ins.craftable {
        @browser.el_set_class(status_span, "mbt-journal-ready")
        @browser.el_set_text(status_span, "Ready to craft")
      } else {
        @browser.el_set_class(status_span, "mbt-journal-missing")
        let mbuf = StringBuilder(capacity=96)
        mbuf.write_string("Missing: ")
        let mut first = true
        for m in ins.missing {
          if m.missing > 0 {
            if !first {
              mbuf.write_string(", ")
            }
            first = false
            mbuf.write_string(m.missing.to_string())
            mbuf.write_char(' ')
            mbuf.write_string(m.item.display_name())
          }
        }
        @browser.el_set_text(status_span, mbuf.to_string())
      }
      @browser.el_append(detail, status_span)
      let cols = if ins.width > 0 { ins.width } else { 1 }
      let pat_wrap = @browser.dom_create("div")
      let pat = @browser.dom_create("div")
      @browser.el_set_class(pat, journal_pattern_cols_class(cols))
      for cell in ins.pattern {
        let cell_el = @browser.dom_create("span")
        match cell {
          Some(it) => {
            @browser.el_set_class(cell_el, "mbt-journal-cell")
            @browser.el_set_text(cell_el, it.display_name())
          }
          None => {
            @browser.el_set_class(cell_el, "mbt-journal-cell is-empty")
            @browser.el_set_text(cell_el, "·")
          }
        }
        @browser.el_append(pat, cell_el)
      }
      @browser.el_append(pat_wrap, pat)
      @browser.el_append(detail, pat_wrap)
      @browser.el_append(el, detail)
    }
    None => ()
  }
}

///|
fn render_furnace_journal_dom(
  el : @browser.DomEl,
  st : EngineState,
  fx : Int32,
  fy : Int32,
  fz : Int32,
) -> Unit {
  let pos : @survival.BlockPos = { x: fx, y: fy, z: fz, }
  let furn = match st.furnaces.furnaces.get(pos) {
    Some(f) => f
    None =>
      match st.open_pos {
        Some(op) =>
          match st.furnaces.furnaces.get(op) {
            Some(f2) => f2
            None => @survival.Furnace::new()
          }
        None => @survival.Furnace::new()
      }
  }
  let info = @survival.inspect_furnace_recipes(furn)
  @browser.el_set_text(el, "")
  let head = @browser.dom_create("div")
  @browser.el_set_class(head, "mbt-journal-head")
  let h_left = @browser.dom_create("span")
  @browser.el_set_text(h_left, "Furnace Smelting Guide")
  let h_right = @browser.dom_create("span")
  @browser.el_set_text(
    h_right,
    if info.primed { "CRUCIBLE PRIMED" } else { "Standard" },
  )
  @browser.el_append(head, h_left)
  @browser.el_append(head, h_right)
  @browser.el_append(el, head)
  let detail = @browser.dom_create("div")
  @browser.el_set_class(detail, "mbt-journal-detail")
  let line1 = @browser.dom_create("div")
  let strong1 = @browser.dom_create("strong")
  @browser.el_set_text(strong1, info.active_title)
  let hint_span = @browser.dom_create("span")
  @browser.el_set_text(hint_span, " — " + info.hint)
  @browser.el_append(line1, strong1)
  @browser.el_append(line1, hint_span)
  let line2 = @browser.dom_create("div")
  let lbl_in = @browser.dom_create("span")
  @browser.el_set_text(lbl_in, "Next input: ")
  let val_in = @browser.dom_create("strong")
  @browser.el_set_text(val_in, info.next_input_name)
  let lbl_out = @browser.dom_create("span")
  @browser.el_set_text(lbl_out, " → Output: ")
  let val_out = @browser.dom_create("strong")
  @browser.el_set_text(val_out, info.expected_output_name)
  @browser.el_append(line2, lbl_in)
  @browser.el_append(line2, val_in)
  @browser.el_append(line2, lbl_out)
  @browser.el_append(line2, val_out)
  @browser.el_append(detail, line1)
  @browser.el_append(detail, line2)
  @browser.el_append(el, detail)
}

///|
fn crafting_journal_sig(st : EngineState, station : String) -> String {
  let list = @survival.recipes_for_station(station)
  let sb = StringBuilder(capacity=160)
  sb.write_string(station)
  sb.write_char('|')
  sb.write_string(st.selected_journal_recipe)
  sb.write_char('|')
  sb.write_string(count_inventory_items_fast(st).to_string())
  for r in list {
    let ok = match @survival.inspect_crafting_recipe(r.id, st.inv) {
      Some(ins) => ins.craftable
      None => false
    }
    sb.write_char(if ok { '1' } else { '0' })
  }
  sb.to_string()
}

///|
fn browser_sync_recipe_journal(
  st : EngineState,
  active_screen : String,
  cx : Int32,
  cy : Int32,
  cz : Int32,
) -> Unit {
  if !@browser.is_browser() {
    return
  }
  if active_screen == "crafting" {
    match @browser.dom_get("mbt-recipe-journal-crafting") {
      Some(el) => {
        let sig = crafting_journal_sig(st, "crafting")
        if sig != last_journal_sig.val {
          last_journal_sig.val = sig
          render_crafting_journal_dom(el, st, "crafting")
        }
      }
      None => ()
    }
  } else if active_screen == "inventory" {
    match @browser.dom_get("mbt-recipe-journal-inv") {
      Some(el) => {
        let sig = crafting_journal_sig(st, "inventory")
        if sig != last_journal_sig.val {
          last_journal_sig.val = sig
          render_crafting_journal_dom(el, st, "inventory")
        }
      }
      None => ()
    }
  } else if active_screen == "furnace" {
    match @browser.dom_get("mbt-recipe-journal-furnace") {
      Some(el) => {
        let pos : @survival.BlockPos = { x: cx, y: cy, z: cz, }
        let furn = match st.furnaces.furnaces.get(pos) {
          Some(f) => f
          None => @survival.Furnace::new()
        }
        let info = @survival.inspect_furnace_recipes(furn)
        let sig = "furnace|" +
          info.active_title +
          "|" +
          info.next_input_name +
          "|" +
          info.expected_output_name +
          "|" +
          (if info.primed { "1" } else { "0" })
        if sig != last_journal_sig.val {
          last_journal_sig.val = sig
          render_furnace_journal_dom(el, st, cx, cy, cz)
        }
      }
      None => ()
    }
  }
}

///|
/// Formats an unconditional directional Stalker attack cue from live telegraph
/// state, completely independent of gameplay captions or audio mute state (`SCG-020`, `H4`).
/// Returns `(active, dir_label, arrow, display_text)`.
pub fn format_stalker_direction_cue(
  active : Bool,
  px : Double,
  pz : Double,
  yaw : Double,
  ox : Double,
  oz : Double,
) -> (Bool, String, String, String) {
  if !active {
    return (false, "none", "", "")
  }
  let (dir_label, arrow) = @audio_kernel.caption_relative_direction(
    px, pz, yaw, ox, oz,
  )
  let text = match dir_label {
    "left" => arrow + " Stalker Left"
    "right" => arrow + " Stalker Right"
    "ahead" => arrow + " Stalker Ahead"
    "behind" => arrow + " Stalker Behind"
    _ => arrow + " Stalker Nearby"
  }
  (true, dir_label, arrow, text)
}

///|
fn captions_match_cache(captions : Array[@audio_kernel.GameplayCaption]) -> Bool {
  let n = captions.length()
  if n != last_captions_keys.length() {
    return false
  }
  for i in 0..<n {
    let c = captions[i]
    let (k_cue, k_dir, k_text) = last_captions_keys[i]
    if c.cue != k_cue || c.direction != k_dir || c.text != k_text {
      return false
    }
  }
  true
}

///|
fn browser_sync_hud_overlays(st : EngineState) -> Unit {
  if !@browser.is_browser() {
    return
  }
  browser_sync_hud_overlays_with_preview(st, compute_placement_preview(st))
}

///|
/// Per-frame HUD overlay sync — kept strictly free of storage calls, VDOM view creation,
/// and widget subscriptions (`SCJ-018`) to preserve the 5-round hillclimb HUD fast path.
fn browser_sync_hud_overlays_with_preview(
  st : EngineState,
  pv : PlacementPreview,
) -> Unit {
  if !@browser.is_browser() {
    return
  }
  let playing = is_overlay_hidden() && !is_modal_open()
  // 1. Unified Placement Preview pill (`SCG-010`)
  let pv_show = playing && pv.active
  if pv_show || last_pv_show.val {
    let pv_changed = if !pv_show {
      last_pv_show.val
    } else {
      !last_pv_show.val ||
      pv.valid != last_pv_valid.val ||
      pv.block_id != last_pv_bid.val ||
      pv.target_x != last_pv_x.val ||
      pv.target_y != last_pv_y.val ||
      pv.target_z != last_pv_z.val ||
      pv.face_name != last_pv_face.val ||
      pv.shape != last_pv_shape.val ||
      pv.reason != last_pv_reason.val ||
      pv.item_name != last_pv_name.val
    }
    if pv_changed {
      match @browser.dom_get("mbt-placement-preview") {
        Some(el) => {
          let prev_show = last_pv_show.val
          let prev_valid = last_pv_valid.val
          last_pv_show.val = pv_show
          last_pv_valid.val = pv.valid
          last_pv_bid.val = pv.block_id
          last_pv_x.val = pv.target_x
          last_pv_y.val = pv.target_y
          last_pv_z.val = pv.target_z
          last_pv_face.val = pv.face_name
          last_pv_shape.val = pv.shape
          last_pv_reason.val = pv.reason
          last_pv_name.val = pv.item_name
          if pv_show != prev_show {
            @browser.el_toggle_class(el, "hidden", !pv_show)
          }
          if pv.valid != prev_valid {
            @browser.el_toggle_class(el, "is-invalid", !pv.valid)
          }
          let text = if !pv_show {
            ""
          } else if pv.valid {
            let sb = StringBuilder(capacity=64)
            sb.write_string("Place ")
            sb.write_string(pv.item_name)
            sb.write_string(" (")
            sb.write_string(pv.shape)
            sb.write_string(" · ")
            sb.write_string(pv.face_name)
            sb.write_string(" @ ")
            sb.write_string(pv.target_x.to_string())
            sb.write_char(',')
            sb.write_string(pv.target_y.to_string())
            sb.write_char(',')
            sb.write_string(pv.target_z.to_string())
            sb.write_char(')')
            sb.to_string()
          } else {
            "Blocked: " + pv.item_name + " (" + pv.reason + ")"
          }
          @browser.el_set_text(el, text)
        }
        None => ()
      }
    }
  }
  // 1b. Unconditional Stalker directional attack cue (`SCG-020`, `H4`)
  let (st_active, st_ox, st_oz, _st_dx, _st_dz, st_rem) = st.entities.active_stalker_telegraph()
  if st_active || last_stalker_active.val {
    match @browser.dom_get("mbt-stalker-direction-cue") {
      Some(el) =>
        if st_active {
          let (cue_active, dir_label, arrow, text) = format_stalker_direction_cue(
            true,
            st.player.x,
            st.player.z,
            st.player.yaw,
            st_ox,
            st_oz,
          )
          if !last_stalker_active.val || dir_label != last_stalker_dir.val {
            last_stalker_active.val = cue_active
            last_stalker_dir.val = dir_label
            last_stalker_rem.val = st_rem
            @browser.el_set_class(el, "mbt-stalker-cue dir-" + dir_label)
            @browser.el_set_attr(el, "data-stalker-direction-cue", dir_label)
            @browser.el_set_attr(el, "data-active", "true")
            @browser.el_set_attr(el, "data-dir", dir_label)
            @browser.el_set_attr(el, "data-arrow", arrow)
            @browser.el_set_attr(el, "data-remaining-ms", st_rem.to_string())
            @browser.el_set_text(el, text)
          } else if st_rem != last_stalker_rem.val {
            last_stalker_rem.val = st_rem
            @browser.el_set_attr(el, "data-remaining-ms", st_rem.to_string())
          }
        } else {
          last_stalker_active.val = false
          last_stalker_dir.val = "none"
          last_stalker_rem.val = 0
          @browser.el_set_class(el, "mbt-stalker-cue hidden")
          @browser.el_set_attr(el, "data-stalker-direction-cue", "none")
          @browser.el_set_attr(el, "data-active", "false")
          @browser.el_set_attr(el, "data-dir", "none")
          @browser.el_set_attr(el, "data-arrow", "")
          @browser.el_set_attr(el, "data-remaining-ms", "0")
          @browser.el_set_text(el, "")
        }
      None => ()
    }
  }
  // 1c. Dedicated Shrine/Outpost return bearing pill (`SCG-008`, `M1`)
  if playing && st.shrine_bearing_enabled {
    match resolve_return_beacon(st) {
      Some((title, stage, _hint, tx, _ty, tz)) => {
        let dx = tx - st.player.x
        let dz = tz - st.player.z
        let dist = @math.round((dx * dx + dz * dz).sqrt()).to_int()
        let (dir_label, arrow) = @audio_kernel.caption_relative_direction(
          st.player.x,
          st.player.z,
          st.player.yaw,
          tx,
          tz,
        )
        if !last_bearing_shown.val ||
          dist != last_bearing_dist.val ||
          dir_label != last_bearing_dir.val ||
          title != last_bearing_title.val ||
          stage != last_bearing_stage.val {
          match @browser.dom_get("mbt-shrine-bearing") {
            Some(el) => {
              let was_shown = last_bearing_shown.val
              let prev_stage = last_bearing_stage.val
              let prev_dir = last_bearing_dir.val
              last_bearing_shown.val = true
              last_bearing_title.val = title
              last_bearing_stage.val = stage
              last_bearing_dist.val = dist
              last_bearing_dir.val = dir_label
              if !was_shown {
                @browser.el_toggle_class(el, "hidden", false)
                @browser.el_set_attr(el, "data-shrine-bearing", "true")
              }
              if !was_shown || stage != prev_stage {
                @browser.el_set_attr(el, "data-stage", stage)
              }
              if !was_shown || dir_label != prev_dir {
                @browser.el_set_attr(el, "data-dir", dir_label)
              }
              let sb = StringBuilder(capacity=48)
              sb.write_string(arrow)
              sb.write_char(' ')
              sb.write_string(title)
              sb.write_string(" (")
              sb.write_string(dist.to_string())
              sb.write_string("m · ")
              sb.write_string(dir_label)
              sb.write_char(')')
              @browser.el_set_text(el, sb.to_string())
            }
            None => ()
          }
        }
      }
      None =>
        if last_bearing_shown.val {
          match @browser.dom_get("mbt-shrine-bearing") {
            Some(el) => {
              last_bearing_shown.val = false
              last_bearing_dist.val = -1
              @browser.el_toggle_class(el, "hidden", true)
              @browser.el_set_attr(el, "data-shrine-bearing", "false")
              @browser.el_set_text(el, "")
            }
            None => ()
          }
        }
    }
  } else if last_bearing_shown.val {
    match @browser.dom_get("mbt-shrine-bearing") {
      Some(el) => {
        last_bearing_shown.val = false
        last_bearing_dist.val = -1
        @browser.el_toggle_class(el, "hidden", true)
        @browser.el_set_attr(el, "data-shrine-bearing", "false")
        @browser.el_set_text(el, "")
      }
      None => ()
    }
  }
  // 2. Gameplay Cue Captions (`SCG-015`, `SCJ-015` — independent from Toast queue, safe DOM text nodes)
  if !st.captions_enabled || st.captions.is_empty() {
    if last_captions_sig.val.length() > 0 {
      match @browser.dom_get("mbt-gameplay-captions") {
        Some(el) => {
          last_captions_sig.val = ""
          last_captions_keys.clear()
          @browser.el_set_text(el, "")
        }
        None => ()
      }
    }
  } else if !captions_match_cache(st.captions) {
    match @browser.dom_get("mbt-gameplay-captions") {
      Some(el) => {
        last_captions_keys.clear()
        let sig_sb = StringBuilder(capacity=128)
        @browser.el_set_text(el, "")
        for c in st.captions {
          last_captions_keys.push((c.cue, c.direction, c.text))
          sig_sb.write_string(c.cue)
          sig_sb.write_char('|')
          sig_sb.write_string(c.direction)
          sig_sb.write_char('|')
          sig_sb.write_string(c.text)
          sig_sb.write_char(';')
          let hostile = c.cue == "mob_stalker" ||
            c.cue == "stalker_telegraph" ||
            c.cue == "mob_slime" ||
            c.cue == "hurt_impact"
          let pill = @browser.dom_create("div")
          @browser.el_set_class(
            pill,
            if hostile { "mbt-caption-pill is-hostile" } else { "mbt-caption-pill" },
          )
          @browser.el_set_attr(pill, "data-cue", c.cue)
          @browser.el_set_attr(pill, "data-dir", c.direction)
          @browser.el_set_text(pill, c.text)
          @browser.el_append(el, pill)
        }
        last_captions_sig.val = sig_sb.to_string()
      }
      None => ()
    }
  }
  // 3. Outpost bar status when open (`SCG-009`, `SCJ-017` — safe DOM nodes only)
  let show_outpost = playing && outpost_bar_open.val
  if show_outpost || last_outpost_shown.val {
    match @browser.dom_get("mbt-outpost-bar") {
      Some(bar) => {
        if show_outpost != last_outpost_shown.val {
          last_outpost_shown.val = show_outpost
          @browser.el_toggle_class(bar, "hidden", !show_outpost)
        }
        if show_outpost {
          let px = @math.floor(st.player.x).to_int()
          let py = @math.floor(st.player.y).to_int()
          let pz = @math.floor(st.player.z).to_int()
          let edits = count_voxel_edits_fast(st)
          let ocount = st.outposts.length()
          if last_outpost_sig.val.length() == 0 ||
            px != last_outpost_px.val ||
            py != last_outpost_py.val ||
            pz != last_outpost_pz.val ||
            edits != last_outpost_edits.val ||
            ocount != last_outpost_count.val {
            last_outpost_px.val = px
            last_outpost_py.val = py
            last_outpost_pz.val = pz
            last_outpost_edits.val = edits
            last_outpost_count.val = ocount
            let rep = @world.validate_shelter_room(st.world, px, py, pz)
            let line = "Shelter here: " +
              rep.status +
              " (cells " +
              rep.cell_count.to_string() +
              ", light " +
              rep.max_block_light.to_string() +
              ")"
            let sig_sb = StringBuilder(capacity=160)
            sig_sb.write_string(line)
            for o in st.outposts {
              let orep = @world.validate_shelter_room(st.world, o.x, o.y, o.z)
              sig_sb.write_char('|')
              sig_sb.write_string(o.name)
              sig_sb.write_char(':')
              sig_sb.write_string(orep.status)
            }
            let sig = sig_sb.to_string()
            if sig != last_outpost_sig.val {
              last_outpost_sig.val = sig
              match @browser.dom_get("mbt-outpost-status-line") {
                Some(sl) => @browser.el_set_text(sl, line)
                None => ()
              }
              match @browser.dom_get("mbt-outpost-list") {
                Some(ol) => {
                  @browser.el_set_text(ol, "")
                  for o in st.outposts {
                    let orep = @world.validate_shelter_room(
                      st.world,
                      o.x,
                      o.y,
                      o.z,
                    )
                    let btn = @browser.dom_create("button")
                    @browser.el_set_attr(btn, "type", "button")
                    @browser.el_set_class(btn, "mbt-btn-mini")
                    @browser.el_set_attr(btn, "data-mbt-beacon-outpost", o.name)
                    @browser.el_set_text(
                      btn,
                      o.name + " (" + orep.status + ")",
                    )
                    @browser.el_append(ol, btn)
                  }
                }
                None => ()
              }
            }
          }
        }
      }
      None => ()
    }
  }
  browser_sync_shrine_panel_with_playing(st, playing)
}

///|
fn serialize_directory_json(dir : WorldSlotDirectory) -> String {
  let buf = StringBuilder(capacity=512)
  buf.write_string("{\"schemaVersion\":")
  buf.write_string(dir.schema_version.to_string())
  buf.write_string(",\"activeId\":")
  write_json_str(buf, dir.active_id)
  buf.write_string(",\"nextSeq\":")
  buf.write_string(dir.next_seq.to_string())
  buf.write_string(",\"slots\":[")
  for i = 0; i < dir.slots.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let s = dir.slots[i]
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
    buf.write_string(",\"rev\":")
    buf.write_string(s.rev.to_string())
    buf.write_string(",\"worldHash\":")
    write_json_str(buf, s.world_hash)
    buf.write_string(",\"chunksSha256\":")
    write_json_str(buf, s.chunks_sha256)
    buf.write_string(",\"voxelEdits\":")
    buf.write_string(s.voxel_edits.to_string())
    buf.write_string(",\"invItems\":")
    buf.write_string(s.inv_items.to_string())
    buf.write_string(",\"chunkCount\":")
    buf.write_string(s.chunk_count.to_string())
    buf.write_char('}')
  }
  buf.write_string("]}")
  buf.to_string()
}

///|
fn serialize_storage_status_json(status : StorageStatus) -> String {
  let buf = StringBuilder(capacity=256)
  buf.write_string("{\"savesUsable\":")
  buf.write_string(if status.saves_usable { "true" } else { "false" })
  match status.estimate {
    @idb.EstimateAvailable(usage_bytes~, quota_bytes~) => {
      buf.write_string(",\"estimateAvailable\":true,\"usageBytes\":")
      buf.write_string(usage_bytes.to_string())
      buf.write_string(",\"quotaBytes\":")
      buf.write_string(quota_bytes.to_string())
    }
    @idb.EstimateUnavailable(r) => {
      buf.write_string(",\"estimateAvailable\":false,\"estimateReason\":")
      write_json_str(buf, r)
    }
    @idb.EstimateFailed(r) => {
      buf.write_string(",\"estimateAvailable\":false,\"estimateReason\":")
      write_json_str(buf, r)
    }
  }
  buf.write_string(",\"persistence\":")
  match status.persistence {
    Persisted => buf.write_string("\"granted\"")
    NotPersisted => buf.write_string("\"not_persisted\"")
    PersistenceDenied => buf.write_string("\"denied\"")
    PersistenceUnavailable(r) => write_json_str(buf, "unavailable:" + r)
  }
  buf.write_char('}')
  buf.to_string()
}

///|
fn serialize_save_result_json(
  res : Result[WorldSaveOutcome, WorldStoreError],
) -> String {
  let buf = StringBuilder(capacity=256)
  match res {
    Ok(o) => {
      buf.write_string("{\"ok\":true,\"worldId\":")
      write_json_str(buf, o.world_id)
      buf.write_string(",\"rev\":")
      buf.write_string(o.committed_rev.to_string())
      buf.write_string(",\"dbRevision\":")
      buf.write_string(o.db_revision.revision.to_string())
      buf.write_string(",\"chunksWritten\":")
      buf.write_string(o.chunks_written.to_string())
      buf.write_string(",\"bytesWritten\":")
      buf.write_string(o.bytes_written.to_string())
      buf.write_string(",\"conflict\":false,\"quotaExceeded\":false,\"error\":\"\"}")
    }
    Err(e) => {
      let is_conflict = e is RevisionConflict(..)
      let is_quota = e is QuotaExceeded(..)
      buf.write_string("{\"ok\":false,\"conflict\":")
      buf.write_string(if is_conflict { "true" } else { "false" })
      buf.write_string(",\"quotaExceeded\":")
      buf.write_string(if is_quota { "true" } else { "false" })
      match e {
        RevisionConflict(world_id~, expected_rev~, actual_rev~) => {
          buf.write_string(",\"worldId\":")
          write_json_str(buf, world_id)
          buf.write_string(",\"expectedRev\":")
          buf.write_string(expected_rev.to_string())
          buf.write_string(",\"actualRev\":")
          buf.write_string(actual_rev.to_string())
        }
        _ => ()
      }
      buf.write_string(",\"error\":")
      write_json_str(buf, format_world_store_error(e))
      buf.write_char('}')
    }
  }
  buf.to_string()
}

///|
fn serialize_load_result_json(
  res : Result[WorldLoadOutcome, WorldStoreError],
) -> String {
  let buf = StringBuilder(capacity=256)
  match res {
    Ok(l) => {
      buf.write_string("{\"ok\":true,\"worldId\":")
      write_json_str(buf, l.snapshot.meta.id)
      buf.write_string(",\"worldName\":")
      write_json_str(buf, l.snapshot.meta.name)
      buf.write_string(",\"seed\":")
      write_json_str(buf, l.snapshot.meta.seed)
      buf.write_string(",\"rev\":")
      buf.write_string(l.snapshot.meta.rev.to_string())
      buf.write_string(",\"worldHash\":")
      write_json_str(buf, l.snapshot.meta.world_hash)
      buf.write_string(",\"chunkCount\":")
      buf.write_string(l.snapshot.chunks.length().to_string())
      buf.write_string(",\"error\":\"\"}")
    }
    Err(Cancelled) =>
      return "{\"ok\":false,\"cancelled\":true,\"error\":\"Operation cancelled\"}"
    Err(e) => {
      buf.write_string("{\"ok\":false,\"cancelled\":false,\"error\":")
      write_json_str(buf, format_world_store_error(e))
      buf.write_char('}')
    }
  }
  buf.to_string()
}

///|
fn serialize_host_diagnostics_json() -> String {
  let buf = StringBuilder(capacity=384)
  let (menu_mounted, transitions, modal_depth, bg_inert, active_focus, stale_ign, err_cnt, has_last_err) = match
    menu_ctrl.val {
    Some(ctrl) => {
      let m = ctrl.model()
      let rt = ctrl.runtime()
      (
        ctrl.is_mounted(),
        m.transition_count,
        m.modal_stack.length(),
        m.background_inert,
        m.active_focus_id.unwrap_or(""),
        m.stale_completions_ignored,
        rt.command_errors().length(),
        rt.last_error() is Some(_),
      )
    }
    None => (false, 0, 0, false, "", 0, 0, false)
  }
  let (open_idb, schema_ver, db_rev) = match idb_store.val {
    Some(s) => (s.is_open(), s.schema_version(), s.current_db_revision().revision)
    None => (false, 0, 0)
  }
  let (wid, wname, wrev, whash) = match engine_state.val {
    Some(st) =>
      (
        st.world_id,
        st.world_name,
        st.save_rev,
        engine_world_hash(st).to_string(),
      )
    None => ("", "", 0, "")
  }
  buf.write_string("{\"mounted\":")
  buf.write_string(if browser_mounted.val { "true" } else { "false" })
  buf.write_string(",\"menuMounted\":")
  buf.write_string(if menu_mounted { "true" } else { "false" })
  buf.write_string(",\"listenerCount\":")
  buf.write_string(@browser.active_dom_listener_count().to_string())
  buf.write_string(",\"intervalCount\":")
  buf.write_string(@browser.active_win_interval_count().to_string())
  buf.write_string(",\"transitionCount\":")
  buf.write_string(transitions.to_string())
  buf.write_string(",\"modalDepth\":")
  buf.write_string(modal_depth.to_string())
  buf.write_string(",\"backgroundInert\":")
  buf.write_string(if bg_inert { "true" } else { "false" })
  buf.write_string(",\"activeFocusId\":")
  write_json_str(buf, active_focus)
  buf.write_string(",\"staleCompletionsIgnored\":")
  buf.write_string(stale_ign.to_string())
  buf.write_string(",\"commandErrorCount\":")
  buf.write_string(err_cnt.to_string())
  buf.write_string(",\"hasRuntimeError\":")
  buf.write_string(if has_last_err { "true" } else { "false" })
  buf.write_string(",\"remoteRevisionEvents\":")
  buf.write_string(idb_remote_rev_events.val.to_string())
  buf.write_string(",\"idbOpen\":")
  buf.write_string(if open_idb { "true" } else { "false" })
  buf.write_string(",\"idbSchemaVersion\":")
  buf.write_string(schema_ver.to_string())
  buf.write_string(",\"dbRevision\":")
  buf.write_string(db_rev.to_string())
  buf.write_string(",\"slotCount\":")
  buf.write_string(idb_directory.val.slots.length().to_string())
  buf.write_string(",\"worldId\":")
  write_json_str(buf, wid)
  buf.write_string(",\"worldName\":")
  write_json_str(buf, wname)
  buf.write_string(",\"saveRev\":")
  buf.write_string(wrev.to_string())
  buf.write_string(",\"worldHash\":")
  write_json_str(buf, whash)
  buf.write_string(",\"clientId\":")
  write_json_str(buf, idb_client_id.val)
  buf.write_string(",\"mountGen\":")
  buf.write_string(host_mount_gen.val.to_string())
  buf.write_string(",\"staleLoadsDropped\":")
  buf.write_string(host_stale_loads_dropped.val.to_string())
  buf.write_string(",\"unavailableReason\":")
  write_json_str(buf, idb_unavailable_reason.val.unwrap_or(""))
  buf.write_char('}')
  buf.to_string()
}

///|
/// Unmounts the scoped TEA menu controller, all DOM/storage listeners, intervals,
/// IndexedDB revision subscription, and background inert state (`SCJ-018`).
pub fn browser_host_unmount() -> Unit {
  if !browser_mounted.val {
    return
  }
  host_mount_gen.val = host_mount_gen.val + 1
  current_inflight_load_seq.val = 0
  current_inflight_load_request_id.val = None
  match menu_ctrl.val {
    Some(ctrl) => {
      ctrl.unmount()
      menu_ctrl.val = None
    }
    None => ()
  }
  match @browser.dom_get("sc-menu-root") {
    Some(root_el) => {
      @browser.el_set_text(root_el, "")
      @browser.el_remove_attr(root_el, "data-sc-host-mounted")
    }
    None => ()
  }
  for lid in dom_listener_ids {
    @browser.remove_dom_listener(lid)
  }
  dom_listener_ids.clear()
  if win_storage_lid.val > 0 {
    @browser.remove_win_storage_listener(win_storage_lid.val)
    win_storage_lid.val = 0
  }
  if autosave_interval_id.val > 0 {
    @browser.clear_win_interval(autosave_interval_id.val)
    autosave_interval_id.val = 0
  }
  if toast_interval_id.val > 0 {
    @browser.clear_win_interval(toast_interval_id.val)
    toast_interval_id.val = 0
  }
  match idb_rev_sub_abort.val {
    Some(sub) => {
      sub.abort()
      idb_rev_sub_abort.val = None
    }
    None => ()
  }
  match idb_store.val {
    Some(store) => {
      store.close()
      idb_store.val = None
    }
    None => ()
  }
  idb_opening.val = false
  idb_ready.val = false
  idb_save_inflight.val = false
  pending_followup_autosave.val = false
  idb_save_waiters.clear()
  idb_next_save_expected_rev.val = None
  idb_ready_waiters.clear()
  set_background_inert_dom(false)
  held_gameplay_keys.val = @menu_widgets.HeldGameplayKeys::new()
  last_world_list_sig.val = ""
  last_journal_sig.val = ""
  last_outpost_sig.val = ""
  last_shrine_sig.val = ""
  browser_mounted.val = false
}

///|
/// Cleanly unmounts and re-boots the browser host without leaking listeners or DOM handles (`SCJ-018`).
pub fn browser_host_remount() -> Unit {
  browser_host_unmount()
  browser_host_boot()
}

///|
fn open_named_menu_modal(kind_slug : String) -> Unit {
  let kind_opt : @menu_widgets.ModalKind? = match kind_slug {
    "pause" => Some(@menu_widgets.Pause)
    "settings" => Some(@menu_widgets.Settings)
    "worlds" | "world_slots" | "world-slots" => Some(@menu_widgets.WorldSlots)
    "recipes" | "recipe_journal" | "recipe-journal" =>
      Some(@menu_widgets.RecipeJournal)
    _ => None
  }
  match kind_opt {
    Some(kind) => {
      if kind == @menu_widgets.RecipeJournal {
        sync_menu_recipe_snapshot_from_engine()
      }
      let opener = @browser.active_element_id()
      let opener_ref : String? = if opener.length() > 0 {
        Some(opener)
      } else {
        Some(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID)
      }
      dispatch_menu_msg(
        @menu_widgets.OpenModal(
          kind~,
          opener_ref~,
          fallback_ref=Some(@menu_widgets.DEFAULT_FALLBACK_FOCUS_ID),
        ),
      )
    }
    None => ()
  }
}

///|
/// Idempotently mounts the pure-MoonBit browser runtime controller on first entry in a real browser.
/// Uses CSP-safe external `web/styles.css` (zero `<style>` injection), mounts `MenuController`
/// onto `#sc-menu-root`, opens `WorldStoreIdb`, migrates legacy saves non-destructively,
/// and wires single-path keyboard routing and cross-tab revision reconciliation.
pub fn browser_host_boot() -> Unit {
  if !@browser.is_browser() || browser_mounted.val {
    return
  }
  // Guard against secondary isolated ES module imports (e.g. test probes) hijacking an already-mounted primary host
  match @browser.dom_get("sc-menu-root") {
    Some(root_el) => {
      if @browser.el_get_attr(root_el, "data-sc-host-mounted") == "true" {
        return
      }
      @browser.el_set_text(root_el, "")
      @browser.el_set_attr(root_el, "data-sc-host-mounted", "true")
    }
    None => ()
  }
  host_mount_gen.val = host_mount_gen.val + 1
  browser_mounted.val = true
  held_gameplay_keys.val = @menu_widgets.HeldGameplayKeys::new()

  // 1. Mount scoped Jenevelle `MenuController` onto `#sc-menu-root` (`SCJ-011`..`SCJ-018`)
  let bhost = @jweb.BrowserHost::new()
  match bhost.mount_by_id("sc-menu-root") {
    Ok(root_nid) =>
      match
        @menu_widgets.MenuController::mount(
          bhost,
          root_nid,
          initial=build_initial_menu_model(),
          on_effect=handle_menu_effect,
          auto_flush=true,
        ) {
        Ok(ctrl) => menu_ctrl.val = Some(ctrl)
        Err(_) => ()
      }
    Err(_) => ()
  }

  // 2. Mount safe-DOM HUD overlays & world list panel (zero `<style>` injection, zero `innerHTML`)
  mount_world_list_panel()
  mount_m2_overlays()
  mount_shrine_panel()

  // 3. Open unified async IndexedDB World Store + non-destructive legacy migration + BroadcastChannel (`SCJ-001`..`SCJ-010`)
  boot_idb_store()

  // 4. Intercept conflict recovery buttons inside `#sc-menu-root` so Reload / Export act directly (`SCJ-004`, `SCJ-007`)
  track_listener(
    @browser.win_on_click_id_capture_handle(fn(clicked_id) {
      if clicked_id == "sc-conflict-export" {
        let wid = match menu_ctrl.val {
          Some(ctrl) if ctrl.is_mounted() =>
            match ctrl.model().save_conflict {
              Some(c) => c.world_id
              None =>
                match engine_state.val {
                  Some(st) => st.world_id
                  None => ""
                }
            }
          _ => ""
        }
        if wid.length() > 0 {
          export_world_async(wid, true, trigger_download=true)
          return true
        }
      } else if clicked_id == "sc-conflict-reload" {
        let wid = match menu_ctrl.val {
          Some(ctrl) if ctrl.is_mounted() =>
            match ctrl.model().save_conflict {
              Some(c) => c.world_id
              None => ""
            }
          _ => ""
        }
        if wid.length() > 0 {
          @browser.host_unlock_audio_gesture()
          load_world_async(wid, enter_after=false)
          return true
        }
      }
      false
    }),
  )

  // 5. Track active DOM focus inside modals and settings inputs (`SCJ-012`, `SCJ-016`)
  track_listener(
    @browser.doc_on_focusin_handle(fn(el_id, tag) {
      if menu_ctrl.val is Some(ctrl) && ctrl.is_mounted() {
        let m = ctrl.model()
        if m.has_open_modal() && el_id.length() > 0 {
          if m.active_focus_id != Some(el_id) {
            ctrl.dispatch(@menu_widgets.SetActiveFocus(Some(el_id)))
          }
        } else if !m.has_open_modal() && @browser.is_input_tag_name(tag) {
          let sid = if el_id.length() > 0 { el_id } else { tag }
          if m.focused_settings_input != Some(sid) {
            ctrl.dispatch(@menu_widgets.SettingsFocusChanged(input_id=Some(sid)))
          }
        } else if m.focused_settings_input is Some(_) &&
          !@browser.is_input_tag_name(tag) {
          ctrl.dispatch(@menu_widgets.SettingsFocusChanged(input_id=None))
        }
      }
    }),
  )

  // 6. Keyboard inventory / crafting / furnace / chest activation with focus preservation (`SCG-005`, `SCJ-016`)
  match @browser.dom_get("screen-backdrop") {
    Some(backdrop) =>
      track_listener(
        @browser.el_on_keydown_slot_handle(backdrop, fn(
          code,
          key,
          shift,
          parent_id,
          idx,
        ) {
          match resolve_slot_key_action(code, key, shift) {
            ActivatePrimary(use_shift) => {
              let sid = active_screen_dom_id()
              let dispatched = @browser.dispatch_slot_mousedown(
                parent_id, idx, use_shift,
              )
              if dispatched {
                @browser.win_queue_microtask(fn() {
                  let _ = @browser.focus_slot_or_fallback(parent_id, idx, sid)
                })
              }
              dispatched
            }
            NoSlotAction => false
          }
        }),
      )
    None => ()
  }

  // 7. Shift + Right-Click explicit placement against interactive blocks (`SCG-018`)
  match @browser.dom_get("gl-canvas") {
    Some(canvas) =>
      track_listener(
        @browser.el_on_mousedown_capture_handle(canvas, fn(button, shift) {
          if button == 2 && shift && is_overlay_hidden() && !is_modal_open() {
            if mc_place_explicit() > 0 {
              @browser.host_stream_all()
            }
            true
          } else {
            false
          }
        }),
      )
    None => ()
  }

  // 8. Scoped window-capture key routing (`SCJ-011`..`SCJ-016`, `SCJ-018`)
  track_listener(
    @browser.win_on_keydown_handle(true, fn(
      code,
      key,
      repeat,
      shift,
      ctrl_k,
      meta,
      alt,
      composing,
    ) {
      let kp = make_key_payload(
        code, key, repeat, shift, ctrl_k, meta, alt, composing,
      )
      let model = match menu_ctrl.val {
        Some(c) if c.is_mounted() => c.model()
        _ => @menu_widgets.MenuModel::new()
      }
      let active_id = @browser.active_element_id()
      let editable = @browser.active_element_is_editable()
      let overlay_vis = !is_overlay_hidden()
      let container_open = is_container_backdrop_open()
      let locked = @browser.pointer_locked()
      match
        classify_host_keydown(
          model,
          kp,
          active_id,
          editable,
          overlay_vis,
          container_open,
          locked,
          now_ms=@browser.now_ms(),
        ) {
        DispatchMenu(msg~, prevent_default~, stop_prop~) => {
          if msg is @menu_widgets.OpenModal(..) {
            mc_cancel_held_input()
            held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
            @browser.host_clear_held_keys()
          }
          dispatch_menu_msg(msg)
          (if prevent_default { 1 } else { 0 }) |
          (if stop_prop { 2 } else { 0 })
        }
        CloseContainerScreen => {
          mc_cancel_held_input()
          held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
          @browser.host_close_screen()
          3
        }
        SwallowInScope(prevent_default~, stop_prop~) =>
          (if prevent_default { 1 } else { 0 }) |
          (if stop_prop { 2 } else { 0 })
        RouteGameplay => {
          if ctrl_k || meta || alt {
            return 0
          }
          if code == "KeyE" {
            mc_cancel_held_input()
            held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
            return 0
          }
          let (next_held, accepted) = held_gameplay_keys.val.on_key_down(
            code, repeat,
          )
          held_gameplay_keys.val = next_held
          if code == "KeyX" {
            if accepted {
              if mc_keyboard_mine(true, false, false) > 0 {
                @browser.host_stream_all()
              }
            }
            return 3
          }
          if !repeat && (code == "KeyO" || (code == "KeyP" && shift)) {
            if mc_place_explicit() > 0 {
              @browser.host_stream_all()
            }
            return 3
          }
          if !repeat && code == "KeyV" {
            let on = mc_toggle_shrine_bearing()
            enqueue_host_toast(
              if on { "Return bearing shown" } else { "Return bearing hidden" },
            )
            return 3
          }
          if !repeat && code == "KeyH" {
            outpost_bar_open.val = !outpost_bar_open.val
            last_outpost_sig.val = ""
            if engine_state.val is Some(st) {
              browser_sync_hud_overlays(st)
            }
            return 3
          }
          if !repeat && code == "KeyG" {
            let st = get_or_init_state()
            let on = mc_set_captions_enabled(!st.captions_enabled)
            enqueue_host_toast(
              if on {
                "Gameplay captions enabled"
              } else {
                "Gameplay captions muted"
              },
            )
            return 3
          }
          if !repeat && code == "KeyN" {
            shrine_panel_open.val = !shrine_panel_open.val
            last_shrine_sig.val = ""
            if engine_state.val is Some(st) {
              browser_sync_shrine_panel(st)
            }
            return 3
          }
          0
        }
      }
    }),
  )
  track_listener(
    @browser.win_on_keyup_handle(true, fn(code, _key) {
      held_gameplay_keys.val = held_gameplay_keys.val.on_key_up(code)
      if code == "KeyX" {
        let _ = mc_keyboard_mine(false, false, false)
      }
    }),
  )
  track_listener(
    @browser.win_on_blur_handle(fn() {
      mc_cancel_held_input()
      held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
      @browser.host_clear_held_keys()
    }),
  )

  // 9. Focus & Visibility Reconciliation (`SCJ-005`) + Active-Session-Only Autosave (`SCJ-010`)
  let reconcile_now = fn() {
    match idb_store.val {
      Some(store) if store.is_open() => {
        let _ = store.reconcile_on_focus(fn(res) {
          match res {
            Ok((_changed, dir)) => {
              idb_directory.val = dir
              sync_menu_world_slots_from_directory()
            }
            Err(StorageLost(reason)) =>
              enqueue_host_toast(
                "Browser storage lost: " +
                reason +
                " Export a backup to preserve in-memory edits.",
                level=@menu_widgets.ToastError,
                duration_ms=0,
                dedupe_key=Some("idb-storage-lost"),
              )
            Err(_) => ()
          }
        })
      }
      _ => ()
    }
  }
  track_listener(@browser.win_on_focus_handle(reconcile_now))
  track_listener(
    @browser.doc_on_visibility_change_handle(fn(hidden) {
      if hidden {
        mc_cancel_held_input()
        held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
        ignore(
          trigger_or_queue_hidden_autosave(
            engine_state.val is Some(_),
            @browser.host_is_session_active(),
            fn() { save_active_world_async(silent=true) },
          ),
        )
      } else {
        reconcile_now()
      }
    }),
  )
  let on_unload = fn() {
    mc_cancel_held_input()
    held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
    ignore(
      trigger_or_queue_hidden_autosave(
        engine_state.val is Some(_),
        @browser.host_is_session_active(),
        fn() { save_active_world_async(silent=true) },
      ),
    )
  }
  track_listener(@browser.win_on_pagehide_handle(on_unload))
  track_listener(@browser.win_on_beforeunload_handle(on_unload))

  // Off-frame-loop periodic autosave (armed ONLY for active player session, `SCJ-010`, `SCJ-018`)
  autosave_interval_id.val = @browser.win_set_interval_handle(15000, fn() {
    if @browser.host_is_playing() &&
      !menu_has_open_modal() &&
      should_arm_autosave(
        engine_state.val is Some(_),
        @browser.host_is_session_active(),
        idb_save_inflight.val,
      ) &&
      active_world_has_unsaved_edits() {
      save_active_world_async(silent=true)
    }
  })

  // Off-frame-loop toast auto-dismiss ticker (`SCJ-015`, `SCJ-018`)
  toast_interval_id.val = @browser.win_set_interval_handle(500, fn() {
    match menu_ctrl.val {
      Some(ctrl) if ctrl.is_mounted() && !ctrl.model().toasts.is_empty() =>
        ctrl.dispatch(@menu_widgets.TickToasts(500))
      _ => ()
    }
  })

  // Keep cross-tab legacy storage listener minimal & removable
  win_storage_lid.val = @browser.win_on_storage_handle(fn(key) {
    if key == WORLD_INDEX_KEY || key.length() == 0 {
      reconcile_now()
    }
  })

  // 10. Expose synchronous & async bridges on `window.__SELUNECRAFT_MBT__`
  expose_host_bridges()
}

///|
fn parse_json_str_field(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn parse_json_bool_field(
  obj : Map[String, Json],
  key : String,
  default_val : Bool,
) -> Bool {
  match obj.get(key) {
    Some(True) => true
    Some(False) => false
    _ => default_val
  }
}

///|
fn parse_json_int_field(obj : Map[String, Json], key : String) -> Int32? {
  match obj.get(key) {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
fn expose_host_bridges() -> Unit {
  // Legacy sync bridges preserved intact for compatibility & diagnostics
  @browser.expose_bridge("listWorlds", fn(_arg) {
    serialize_directory_json(idb_directory.val)
  })
  @browser.expose_bridge("autosaveWorld", fn(_arg) { mc_autosave_world() })
  @browser.expose_bridge("loadWorldSlot", fn(wid) {
    mc_load_world_slot(wid).to_string()
  })
  @browser.expose_bridge("worldId", fn(_arg) { mc_world_id() })
  @browser.expose_bridge("pendingLootCount", fn(_arg) {
    mc_pending_loot_count().to_string()
  })
  @browser.expose_bridge("placementPreview", fn(_arg) { mc_placement_preview() })
  @browser.expose_bridge("placeExplicit", fn(_arg) {
    let r = mc_place_explicit()
    if r > 0 {
      @browser.host_stream_all()
    }
    r.to_string()
  })
  @browser.expose_bridge("recipeJournal", fn(arg) {
    let station = if arg.length() > 0 { arg } else { "crafting" }
    mc_recipe_journal(station, "", 0, 0, 0)
  })
  @browser.expose_bridge("selectJournalRecipe", fn(rid) {
    mc_select_journal_recipe(rid)
  })
  @browser.expose_bridge("toggleShrineBearing", fn(_arg) {
    if mc_toggle_shrine_bearing() { "true" } else { "false" }
  })
  @browser.expose_bridge("setBeaconTarget", fn(t) { mc_set_beacon_target(t) })
  @browser.expose_bridge("registerOutpost", fn(name) {
    mc_register_outpost(name)
  })
  @browser.expose_bridge("outpostStatus", fn(_arg) { mc_outpost_status() })
  @browser.expose_bridge("captions", fn(_arg) { mc_captions() })
  @browser.expose_bridge("setCaptionsEnabled", fn(arg) {
    let on = arg != "false" && arg != "0"
    if mc_set_captions_enabled(on) { "true" } else { "false" }
  })
  @browser.expose_bridge("keyboardMine", fn(arg) {
    let pressed = arg == "down" || arg == "true" || arg == "1"
    mc_keyboard_mine(pressed, false, is_modal_open()).to_string()
  })
  @browser.expose_bridge("cancelHeldInput", fn(_arg) {
    mc_cancel_held_input()
    held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
    "ok"
  })
  @browser.expose_bridge("expeditions", fn(_arg) { mc_expeditions() })
  @browser.expose_bridge("claimDiscovery", fn(kind) {
    let res = mc_claim_discovery(kind)
    last_shrine_sig.val = ""
    res
  })
  @browser.expose_bridge("restoreShrineWorkshop", fn(_arg) {
    let res = mc_restore_shrine_workshop()
    last_shrine_sig.val = ""
    res
  })
  @browser.expose_bridge("shrineRepair", fn(slot_str) {
    let s = parse_decimal_int(slot_str).unwrap_or(0)
    let res = mc_shrine_repair(s)
    last_shrine_sig.val = ""
    res
  })
  @browser.expose_bridge("emitTestCue", fn(arg) {
    let st = get_or_init_state()
    if arg == "stalker_left" {
      let lx = @math.cos(st.player.yaw) * 6.0
      let lz = -@math.sin(st.player.yaw) * 6.0
      st.push_audio(
        "mob_stalker",
        st.player.x + lx,
        st.player.y,
        st.player.z + lz,
      )
      browser_sync_hud_overlays(st)
      return mc_captions()
    }
    st.push_audio(arg, st.player.x, st.player.y, st.player.z)
    browser_sync_hud_overlays(st)
    mc_captions()
  })

  // Menu widget & host diagnostics sync bridges (`SCJ-011`..`SCJ-018`)
  @browser.expose_bridge("openMenuModal", fn(kind) {
    open_named_menu_modal(kind)
    serialize_host_diagnostics_json()
  })
  @browser.expose_bridge("closeMenuModals", fn(_arg) {
    dispatch_menu_msg(@menu_widgets.CloseAllModals)
    serialize_host_diagnostics_json()
  })
  @browser.expose_bridge("isMenuModalOpen", fn(_arg) {
    if menu_has_open_modal() { "true" } else { "false" }
  })
  @browser.expose_bridge("onContainerScreenChanged", fn(screen_name) {
    if screen_name.length() > 0 {
      mc_cancel_held_input()
      held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
      sync_menu_recipe_snapshot_from_engine()
      let sec = match screen_name {
        "crafting" => @menu_widgets.CraftingTableSection
        "furnace" => @menu_widgets.FurnaceSection
        _ => @menu_widgets.InventorySection
      }
      dispatch_menu_msg(@menu_widgets.SelectRecipeTab(sec.index()))
      dispatch_menu_msg(
        @menu_widgets.InventoryOverlayStateChanged(
          open=true,
          focused_slot_id=Some(@menu_widgets.INVENTORY_SLOT_FALLBACK_ID),
        ),
      )
    } else {
      dispatch_menu_msg(
        @menu_widgets.InventoryOverlayStateChanged(
          open=false,
          focused_slot_id=None,
        ),
      )
    }
    "ok"
  })
  @browser.expose_bridge("enqueueMenuToast", fn(arg) {
    let parsed : Json? = try Some(@json.parse(arg)) catch { _ => None }
    match parsed {
      Some(Object(m)) => {
        let msg = parse_json_str_field(m, "message")
        let lvl = match parse_json_str_field(m, "level") {
          "success" => @menu_widgets.ToastSuccess
          "warning" => @menu_widgets.ToastWarning
          "error" => @menu_widgets.ToastError
          _ => @menu_widgets.ToastInfo
        }
        let dur = parse_json_int_field(m, "durationMs").unwrap_or(
          @menu_widgets.DEFAULT_TOAST_DURATION_MS,
        )
        let dk = parse_json_str_field(m, "dedupeKey")
        let dedupe_key : String? = if dk.length() > 0 { Some(dk) } else { None }
        if msg.length() > 0 {
          enqueue_host_toast(msg, level=lvl, duration_ms=dur, dedupe_key~)
        }
      }
      _ =>
        if arg.length() > 0 {
          enqueue_host_toast(arg)
        }
    }
    "ok"
  })
  @browser.expose_bridge("syncInitialHost", fn(_arg) {
    @browser.host_sync_resume_button(!idb_directory.val.slots.is_empty())
    sync_menu_world_slots_from_directory()
    serialize_host_diagnostics_json()
  })
  @browser.expose_bridge("syncMenuSettings", fn(raw_json) {
    let clamped = @host_kernel.HostSettings::from_json(raw_json)
    host_settings.val = clamped
    dispatch_menu_msg(@menu_widgets.SyncSettings(clamped))
    clamped.to_json_string()
  })
  @browser.expose_bridge("hostDiagnostics", fn(_arg) {
    serialize_host_diagnostics_json()
  })
  @browser.expose_bridge("remountHost", fn(_arg) {
    browser_host_remount()
    serialize_host_diagnostics_json()
  })
  @browser.expose_bridge("setWorldIdentityForTest", fn(arg) {
    let parsed : Json? = try Some(@json.parse(arg)) catch { _ => None }
    match (parsed, engine_state.val) {
      (Some(Object(m)), Some(st)) => {
        let wid = parse_json_str_field(m, "worldId")
        let wname = parse_json_str_field(m, "worldName")
        if wid.length() > 0 {
          st.world_id = wid
        }
        if wname.length() > 0 {
          st.world_name = wname
        }
        match parse_json_int_field(m, "saveRev") {
          Some(r) => st.save_rev = r
          None => ()
        }
        sync_menu_world_slots_from_directory()
        "ok"
      }
      _ => "err"
    }
  })

  // Unified async IndexedDB World Store bridges (`SCJ-001`..`SCJ-010`)
  @browser.expose_async_bridge("waitStoreReady", fn(_arg, resolve) {
    with_idb_store(fn(_res) { resolve(serialize_host_diagnostics_json()) })
  })
  @browser.expose_async_bridge("listWorldsAsync", fn(_arg, resolve) {
    with_idb_store(fn(sres) {
      match sres {
        Err(e) =>
          resolve(
            "{\"ok\":false,\"error\":" +
            Json::string(format_world_store_error(e)).stringify() +
            ",\"slots\":[]}",
          )
        Ok(store) => {
          let _ = store.list_slots(fn(lres) {
            match lres {
              Ok(dir) => {
                idb_directory.val = dir
                sync_menu_world_slots_from_directory()
                resolve(serialize_directory_json(dir))
              }
              Err(e) =>
                resolve(
                  "{\"ok\":false,\"error\":" +
                  Json::string(format_world_store_error(e)).stringify() +
                  ",\"slots\":[]}",
                )
            }
          })
        }
      }
    })
  })
  @browser.expose_async_bridge("saveWorldAsync", fn(arg, resolve) {
    let mut silent = false
    let mut force = false
    let mut exp_override : Int32? = None
    let mut via_menu = false
    if arg == "manual" {
      force = true
      via_menu = true
    } else if arg == "force" {
      silent = true
      force = true
    } else if arg == "autosave" {
      silent = true
      force = false
    } else if arg.length() > 0 {
      let parsed : Json? = try Some(@json.parse(arg)) catch { _ => None }
      match parsed {
        Some(Object(m)) => {
          silent = parse_json_bool_field(m, "silent", false)
          force = parse_json_bool_field(m, "force", false)
          via_menu = parse_json_bool_field(m, "viaMenu", false)
          exp_override = parse_json_int_field(m, "expectedRev")
        }
        _ => ()
      }
    }
    if via_menu {
      match (menu_ctrl.val, engine_state.val) {
        (Some(ctrl), Some(st)) if ctrl.is_mounted() => {
          idb_next_save_expected_rev.val = exp_override
          idb_save_waiters.push(fn(res) {
            resolve(serialize_save_result_json(res))
          })
          ctrl.dispatch(@menu_widgets.BeginSaveWorld(world_id=st.world_id))
          return
        }
        _ => ()
      }
    }
    save_active_world_async(
      silent~,
      force~,
      expected_rev_override=exp_override,
      on_done=fn(res) { resolve(serialize_save_result_json(res)) },
    )
  })
  @browser.expose_async_bridge("loadWorldAsync", fn(arg, resolve) {
    let mut wid = arg
    let mut enter_after = true
    let parsed : Json? = try Some(@json.parse(arg)) catch { _ => None }
    match parsed {
      Some(Object(m)) => {
        wid = parse_json_str_field(m, "worldId")
        enter_after = parse_json_bool_field(m, "enter", true)
      }
      _ => ()
    }
    load_world_async(wid, enter_after~, on_done=fn(res) {
      resolve(serialize_load_result_json(res))
    })
  })
  @browser.expose_async_bridge("resumeActiveWorldAsync", fn(_arg, resolve) {
    resume_active_world_async(on_done=fn(res) {
      resolve(serialize_load_result_json(res))
    })
  })
  @browser.expose_async_bridge("renameWorldAsync", fn(arg, resolve) {
    let parsed : Json? = try Some(@json.parse(arg)) catch { _ => None }
    match parsed {
      Some(Object(m)) => {
        let wid = parse_json_str_field(m, "worldId")
        let new_name = parse_json_str_field(m, "newName")
        rename_world_async(wid, new_name, on_done=fn(res) {
          match res {
            Ok(meta) => {
              let buf = StringBuilder(capacity=160)
              buf.write_string("{\"ok\":true,\"worldId\":")
              write_json_str(buf, meta.id)
              buf.write_string(",\"name\":")
              write_json_str(buf, meta.name)
              buf.write_string(",\"rev\":")
              buf.write_string(meta.rev.to_string())
              buf.write_string(",\"error\":\"\"}")
              resolve(buf.to_string())
            }
            Err(e) =>
              resolve(
                "{\"ok\":false,\"error\":" +
                Json::string(format_world_store_error(e)).stringify() +
                "}",
              )
          }
        })
      }
      _ => resolve("{\"ok\":false,\"error\":\"invalid rename payload\"}")
    }
  })
  @browser.expose_async_bridge("deleteWorldAsync", fn(wid, resolve) {
    delete_world_async(wid, on_done=fn(res) {
      match res {
        Ok(dir) =>
          resolve(
            "{\"ok\":true,\"slotCount\":" +
            dir.slots.length().to_string() +
            ",\"error\":\"\"}",
          )
        Err(e) =>
          resolve(
            "{\"ok\":false,\"error\":" +
            Json::string(format_world_store_error(e)).stringify() +
            "}",
          )
      }
    })
  })
  @browser.expose_export_bridge("exportWorldAsync", fn(arg, resolve) {
    let mut wid = match engine_state.val {
      Some(st) => st.world_id
      None => ""
    }
    let mut in_mem = true
    let mut download = true
    if arg == "in_memory" || arg.length() == 0 {
      in_mem = true
    } else {
      let parsed : Json? = try Some(@json.parse(arg)) catch { _ => None }
      match parsed {
        Some(Object(m)) => {
          if m.contains("worldId") {
            wid = parse_json_str_field(m, "worldId")
          }
          in_mem = parse_json_bool_field(m, "inMemory", false)
          download = parse_json_bool_field(m, "download", true)
        }
        _ => {
          wid = arg
          in_mem = false
        }
      }
    }
    export_world_async(wid, in_mem, trigger_download=download, on_done=fn(res) {
      match res {
        Ok(exp) => {
          let buf = StringBuilder(capacity=256)
          buf.write_string("{\"ok\":true,\"filename\":")
          write_json_str(buf, backup_filename(exp))
          buf.write_string(",\"worldId\":")
          write_json_str(buf, exp.world_id)
          buf.write_string(",\"worldName\":")
          write_json_str(buf, exp.world_name)
          buf.write_string(",\"rev\":")
          buf.write_string(exp.rev.to_string())
          buf.write_string(",\"worldHash\":")
          write_json_str(buf, exp.world_hash)
          buf.write_string(",\"sha256\":")
          write_json_str(buf, exp.sha256)
          buf.write_string(",\"byteLen\":")
          buf.write_string(exp.byte_len.to_string())
          buf.write_string(",\"chunkCount\":")
          buf.write_string(exp.chunk_count.to_string())
          buf.write_string(",\"error\":\"\"}")
          resolve(buf.to_string(), exp.encoded)
        }
        Err(e) =>
          resolve(
            "{\"ok\":false,\"error\":" +
            Json::string(format_world_store_error(e)).stringify() +
            "}",
            Bytes::make(0, b'\x00'),
          )
      }
    })
  })
  @browser.expose_bytes_bridge("importWorldBackupAsync", fn(
    raw_bytes,
    opts_str,
    resolve,
  ) {
    let mut target = WorldImportTarget::new_slot()
    let mut load_after = true
    if opts_str.length() > 0 {
      let parsed : Json? = try Some(@json.parse(opts_str)) catch { _ => None }
      match parsed {
        Some(Object(m)) => {
          load_after = parse_json_bool_field(m, "loadAfter", true)
          let replace_id = parse_json_str_field(m, "replaceWorldId")
          let pref_name = parse_json_str_field(m, "preferredName")
          if replace_id.length() > 0 {
            let exp_rev = parse_json_int_field(m, "expectedRev").unwrap_or(0)
            target = WorldImportTarget::replace(replace_id, exp_rev)
          } else if pref_name.length() > 0 {
            target = WorldImportTarget::new_slot(preferred_name=pref_name)
          }
        }
        _ => ()
      }
    }
    import_world_bytes_async(raw_bytes, target, load_after~, on_done=fn(res) {
      match res {
        Ok(o) => {
          let buf = StringBuilder(capacity=256)
          buf.write_string("{\"ok\":true,\"worldId\":")
          write_json_str(buf, o.world_id)
          buf.write_string(",\"worldName\":")
          write_json_str(buf, o.world_name)
          buf.write_string(",\"rev\":")
          buf.write_string(o.committed_rev.to_string())
          buf.write_string(",\"worldHash\":")
          write_json_str(buf, o.world_hash)
          buf.write_string(",\"sourceFormat\":")
          write_json_str(buf, o.source_format)
          buf.write_string(",\"replacedExisting\":")
          buf.write_string(if o.replaced_existing { "true" } else { "false" })
          buf.write_string(",\"chunkCount\":")
          buf.write_string(o.chunk_count.to_string())
          buf.write_string(",\"error\":\"\"}")
          resolve(buf.to_string())
        }
        Err(e) =>
          resolve(
            "{\"ok\":false,\"error\":" +
            Json::string(format_world_store_error(e)).stringify() +
            "}",
          )
      }
    })
  })
  @browser.expose_async_bridge("storageStatusAsync", fn(_arg, resolve) {
    with_idb_store(fn(sres) {
      match sres {
        Err(e) =>
          resolve(
            "{\"savesUsable\":false,\"estimateAvailable\":false,\"persistence\":\"unavailable\",\"error\":" +
            Json::string(format_world_store_error(e)).stringify() +
            "}",
          )
        Ok(store) => {
          let _ = store.query_storage_status(fn(status) {
            idb_storage_status.val = Some(status)
            dispatch_menu_msg(
              @menu_widgets.SetStorageQuota(
                storage_status_to_quota_view(status),
              ),
            )
            resolve(serialize_storage_status_json(status))
          })
        }
      }
    })
  })
  @browser.expose_async_bridge("requestPersistenceAsync", fn(_arg, resolve) {
    with_idb_store(fn(sres) {
      match sres {
        Err(e) =>
          resolve(
            "{\"savesUsable\":false,\"estimateAvailable\":false,\"persistence\":\"unavailable\",\"error\":" +
            Json::string(format_world_store_error(e)).stringify() +
            "}",
          )
        Ok(store) => {
          let _ = store.request_storage_persistence(fn(status) {
            idb_storage_status.val = Some(status)
            dispatch_menu_msg(
              @menu_widgets.SetStorageQuota(
                storage_status_to_quota_view(status),
              ),
            )
            dispatch_menu_msg(
              @menu_widgets.AsyncStorageCompleted(
                request_id=0,
                world_id="",
                outcome=@menu_widgets.PersistenceResult(
                  map_store_persistence_status(status.persistence),
                ),
              ),
            )
            resolve(serialize_storage_status_json(status))
          })
        }
      }
    })
  })
  @browser.expose_async_bridge("reconcileOnFocusAsync", fn(_arg, resolve) {
    with_idb_store(fn(sres) {
      match sres {
        Err(e) =>
          resolve(
            "{\"ok\":false,\"changed\":false,\"error\":" +
            Json::string(format_world_store_error(e)).stringify() +
            "}",
          )
        Ok(store) => {
          let _ = store.reconcile_on_focus(fn(res) {
            match res {
              Ok((changed, dir)) => {
                idb_directory.val = dir
                sync_menu_world_slots_from_directory()
                resolve(
                  "{\"ok\":true,\"changed\":" +
                  (if changed { "true" } else { "false" }) +
                  ",\"slotCount\":" +
                  dir.slots.length().to_string() +
                  ",\"directory\":" +
                  serialize_directory_json(dir) +
                  "}",
                )
              }
              Err(e) =>
                resolve(
                  "{\"ok\":false,\"changed\":false,\"error\":" +
                  Json::string(format_world_store_error(e)).stringify() +
                  "}",
                )
            }
          })
        }
      }
    })
  })
  @browser.expose_async_bridge("requestQuitAsync", fn(arg, resolve) {
    let discard = arg == "discard" || arg == "true"
    request_quit_with_commit_check(discard, on_done=fn(ok, status) {
      resolve(
        "{\"ok\":" +
        (if ok { "true" } else { "false" }) +
        ",\"status\":" +
        Json::string(status).stringify() +
        "}",
      )
    })
  })
}

///|
fn parse_decimal_int(s : String) -> Int32? {
  let t = s.trim().to_owned()
  if t.length() == 0 {
    return None
  }
  let mut acc = 0
  for i = 0; i < t.length(); i = i + 1 {
    let c = t[i].to_int()
    if c < 48 || c > 57 {
      return None
    }
    acc = acc * 10 + (c - 48)
  }
  Some(acc)
}

///|
fn mount_shrine_panel() -> Unit {
  let panel = match @browser.dom_get("mbt-shrine-panel") {
    Some(existing) => existing
    None => {
      let el = @browser.dom_create("section")
      @browser.el_set_id(el, "mbt-shrine-panel")
      @browser.el_set_class(el, "mbt-shrine-panel hidden")
      @browser.el_set_attr(el, "aria-label", "Shrine Workshop and Expeditions")
      @browser.el_append(@browser.dom_body(), el)
      el
    }
  }
  track_listener(
    @browser.el_on_click_attr_handle(panel, "data-mbt-restore-shrine", fn(_v) {
      let res = mc_restore_shrine_workshop()
      if res.contains("\"ok\":true") {
        save_active_world_async(silent=true)
      } else if engine_state.val is Some(st) && st.hud_message.length() > 0 {
        enqueue_host_toast(st.hud_message, level=@menu_widgets.ToastWarning)
      }
      last_shrine_sig.val = ""
      if engine_state.val is Some(st) {
        browser_sync_shrine_panel(st)
      }
    }),
  )
  track_listener(
    @browser.el_on_click_attr_handle(panel, "data-mbt-repair-slot", fn(s) {
      let idx = parse_decimal_int(s).unwrap_or(0)
      let res = mc_shrine_repair(idx)
      if res.contains("\"ok\":true") {
        save_active_world_async(silent=true)
      } else if engine_state.val is Some(st) && st.hud_message.length() > 0 {
        enqueue_host_toast(st.hud_message, level=@menu_widgets.ToastWarning)
      } else {
        enqueue_host_toast(
          "Need matching repair material for worn tool",
          level=@menu_widgets.ToastWarning,
        )
      }
      last_shrine_sig.val = ""
      if engine_state.val is Some(st) {
        browser_sync_shrine_panel(st)
      }
    }),
  )
  track_listener(
    @browser.el_on_click_attr_handle(panel, "data-mbt-claim-site", fn(kind) {
      let res = mc_claim_discovery(kind)
      if res.contains("\"granted\":true") {
        save_active_world_async(silent=true)
      } else if engine_state.val is Some(st) && st.hud_message.length() > 0 {
        enqueue_host_toast(st.hud_message, level=@menu_widgets.ToastWarning)
      }
      last_shrine_sig.val = ""
      if engine_state.val is Some(st) {
        browser_sync_shrine_panel(st)
      }
    }),
  )
}

///|
fn browser_sync_shrine_panel(st : EngineState) -> Unit {
  if !@browser.is_browser() {
    return
  }
  let playing = is_overlay_hidden() && !is_modal_open()
  browser_sync_shrine_panel_with_playing(st, playing)
}

///|
fn browser_sync_shrine_panel_with_playing(
  st : EngineState,
  playing : Bool,
) -> Unit {
  if !@browser.is_browser() {
    return
  }
  let show = playing && shrine_panel_open.val
  if !show && !last_shrine_shown.val {
    return
  }
  match @browser.dom_get("mbt-shrine-panel") {
    Some(panel) => {
      if show != last_shrine_shown.val {
        last_shrine_shown.val = show
        @browser.el_toggle_class(panel, "hidden", !show)
      }
      if !show {
        return
      }
      let sig_sb = StringBuilder(capacity=160)
      sig_sb.write_string(if st.shrine_workshop_restored { "R|" } else { "U|" })
      for i in 0..<@survival.HOTBAR_SLOTS {
        match st.inv.slots[i] {
          Stack(it, c, dur) if c > 0 &&
            it.is_tool() &&
            dur < it.max_durability() => {
            sig_sb.write_string(i.to_string())
            sig_sb.write_char(':')
            sig_sb.write_string(dur.to_string())
            sig_sb.write_char(',')
          }
          _ => ()
        }
      }
      sig_sb.write_char('|')
      sig_sb.write_string(st.discoveries_claimed.to_string())
      let sig = sig_sb.to_string()
      if sig == last_shrine_sig.val {
        return
      }
      last_shrine_sig.val = sig
      @browser.el_set_text(panel, "")
      let header = @browser.dom_create("div")
      @browser.el_set_class(header, "mbt-worlds-header")
      @browser.el_set_text(header, "Shrine Workshop & Expeditions")
      @browser.el_append(panel, header)
      if !st.shrine_workshop_restored {
        let btn = @browser.dom_create("button")
        @browser.el_set_attr(btn, "type", "button")
        @browser.el_set_class(btn, "mbt-btn-mini")
        @browser.el_set_attr(btn, "data-mbt-restore-shrine", "1")
        @browser.el_set_text(btn, "Restore Shrine Workshop")
        @browser.el_append(panel, btn)
      } else {
        let status_div = @browser.dom_create("div")
        let lbl = @browser.dom_create("span")
        @browser.el_set_text(lbl, "Workshop: ")
        let strong = @browser.dom_create("strong")
        @browser.el_set_text(strong, "Restored")
        @browser.el_append(status_div, lbl)
        @browser.el_append(status_div, strong)
        @browser.el_append(panel, status_div)
        let row = @browser.dom_create("div")
        @browser.el_set_class(row, "mbt-shrine-row")
        for i in 0..<@survival.HOTBAR_SLOTS {
          match st.inv.slots[i] {
            Stack(it, c, dur) if c > 0 &&
              it.is_tool() &&
              dur < it.max_durability() => {
              let btn = @browser.dom_create("button")
              @browser.el_set_attr(btn, "type", "button")
              @browser.el_set_class(btn, "mbt-btn-mini")
              @browser.el_set_attr(btn, "data-mbt-repair-slot", i.to_string())
              @browser.el_set_text(
                btn,
                "Repair " +
                it.display_name() +
                " (" +
                dur.to_string() +
                "/" +
                it.max_durability().to_string() +
                ")",
              )
              @browser.el_append(row, btn)
            }
            _ => ()
          }
        }
        @browser.el_append(panel, row)
      }
      if st.expeditions is Some(ex) {
        let row = @browser.dom_create("div")
        @browser.el_set_class(row, "mbt-shrine-row")
        for
          pair in [
            (ex.observatory, 1),
            (ex.lightwell, 2),
            (ex.prospect_cave, 4),
          ] {
          let (site, bit) = pair
          let claimed = (st.discoveries_claimed & bit) != 0
          let btn = @browser.dom_create("button")
          @browser.el_set_attr(btn, "type", "button")
          @browser.el_set_class(btn, "mbt-btn-mini")
          @browser.el_set_attr(btn, "data-mbt-claim-site", site.kind)
          @browser.el_set_text(
            btn,
            site.name + (if claimed { " ✓" } else { " (Claim)" }),
          )
          @browser.el_append(row, btn)
        }
        @browser.el_append(panel, row)
      }
    }
    None => ()
  }
}
