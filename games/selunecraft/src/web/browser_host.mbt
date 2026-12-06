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
let jweb_listener_ids : Array[Int32] = []

///|
let held_key_epochs : Map[String, Int32] = Map([])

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
let tracked_voxel_world_id : Ref[String] = { val: "", }

///|
let tracked_voxel_seed : Ref[UInt64] = { val: 0UL, }

///|
let tracked_blocks_broken : Ref[Int32] = { val: 0, }

///|
let tracked_blocks_placed : Ref[Int32] = { val: 0, }

///|
let tracked_update_queue_len : Ref[Int32] = { val: 0, }

///|
let tracked_update_head : Ref[Int32] = { val: 0, }

///|
let tracked_region_chunk_count : Ref[Int32] = { val: 0, }

///|
let chunk_edit_epoch : Ref[Int32] = { val: 0, }

///|
let initial_world_mesh_drained : Ref[Bool] = { val: false, }

///|
let dirty_chunk_gen : FixedArray[Int32] = FixedArray::make(49, 0)

///|
let committed_chunk_gen : FixedArray[Int32] = FixedArray::make(49, 0)

///|
let committed_chunk_hashes : FixedArray[UInt64] = FixedArray::make(49, 0UL)

///|
let committed_chunks_world_id : Ref[String] = { val: "", }

///|
let committed_chunks_rev : Ref[Int32] = { val: -1, }

///|
let committed_voxel_edits_count : Ref[Int32] = { val: 0, }

///|
let prefix_valid_up_to : Ref[Int32] = { val: 0, }

///|
let cached_voxel_hash_valid : Ref[Bool] = { val: false, }

///|
let cached_voxel_hash_world_id : Ref[String] = { val: "", }

///|
let cached_voxel_hash_seed : Ref[UInt64] = { val: 0UL, }

///|
let cached_voxel_hash_broken : Ref[Int32] = { val: 0, }

///|
let cached_voxel_hash_placed : Ref[Int32] = { val: 0, }

///|
let cached_voxel_hash_epoch : Ref[Int32] = { val: -1, }

///|
let cached_voxel_hash_region_len : Ref[Int32] = { val: -1, }

///|
let cached_world_voxel_hash : Ref[UInt64] = { val: 0UL, }

///|
let cached_chunk_prefix_hashes : FixedArray[UInt64] = FixedArray::make(49, 0UL)

///|
let cached_chunk_hash_gen : FixedArray[Int32] = FixedArray::make(49, -1)

///|
let cached_chunk_prefix_valid : Ref[Bool] = { val: false, }

///|
let cached_voxel_hash_hits : Ref[Int32] = { val: 0, }

///|
let cached_voxel_hash_recomputes : Ref[Int32] = { val: 0, }

///|
let last_autosave_work_ms : Ref[Double] = { val: 0.0, }

///|
let last_autosave_slice_ms : Ref[Double] = { val: 0.0, }

///|
let max_autosave_slice_ms : Ref[Double] = { val: 0.0, }

///|
let autosave_slice_count : Ref[Int32] = { val: 0, }

///|
let autosave_commits_count : Ref[Int32] = { val: 0, }

///|
let last_autosave_dirty_chunks : Ref[Int32] = { val: 0, }

///|
let last_autosave_changed_chunks : Ref[Int32] = { val: 0, }

///|
let last_autosave_clean_chunks_skipped : Ref[Int32] = { val: 0, }

///|
let last_autosave_edited_during_prep : Ref[Bool] = { val: false, }

///|
let current_frame_seq : Ref[Int32] = { val: 0, }

///|
let last_frame_dom_ms : Ref[Double] = { val: 0.0, }

///|
let current_frame_save_ms : Ref[Double] = { val: 0.0, }

///|
let max_frame_dom_ms : Ref[Double] = { val: 0.0, }

///|
let max_frame_dom_perf_ms : Ref[Double] = { val: 0.0, }

///|
let max_autosave_slice_perf_ms : Ref[Double] = { val: 0.0, }

///|
let max_combined_save_dom_ms : Ref[Double] = { val: 0.0, }

///|
let max_combined_save_dom_perf_ms : Ref[Double] = { val: 0.0, }

///|
/// Per-frame DOM duration samples in hundredths of a millisecond (0.01 ms units),
/// capped at 12,000 frames (~120 s at 100 Hz) for exact replay derivation (`R1-13`).
let frame_dom_samples_hundredths : Array[Int32] = []

///|
/// Per-slice autosave + DOM combined timing trace `(frame_seq, dom_ms, save_ms, combined_ms, perf_ms)`
/// capped at 1,024 entries (`R1-04`, `R1-13`).
let autosave_slice_trace : Array[(Int32, Double, Double, Double, Double)] = []

///|
/// Private module-local yield scheduler override used ONLY by whitebox unit tests
/// (`world_store_idb_wbtest.mbt`) to drive real multi-frame yields and mid-yield edits.
/// Never exported to JS (`R1-07`).
let autosave_yield_hook : Ref[((( ) -> Unit) -> Unit)?] = { val: None, }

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
const AUTOSAVE_SLICE_BUDGET_US : Int = 8000

///|
const MAX_FRAME_DOM_SAMPLES : Int = 12000

///|
const MAX_AUTOSAVE_SLICE_TRACE : Int = 1024

///|
fn clamp_budget_us(v : Int) -> Int {
  if v < 0 {
    0
  } else if v > AUTOSAVE_SLICE_BUDGET_US {
    AUTOSAVE_SLICE_BUDGET_US
  } else {
    v
  }
}

///|
fn autosave_can_yield(immediate : Bool) -> Bool {
  !immediate && (@browser.is_browser() || autosave_yield_hook.val is Some(_))
}

///|
fn schedule_autosave_yield(cb : () -> Unit) -> Unit {
  match autosave_yield_hook.val {
    Some(hook) => hook(cb)
    None => @browser.win_request_animation_frame(cb)
  }
}

///|
fn safe_nonneg_ms(v : Double) -> Double {
  if v.is_nan() || v.is_inf() || v < 0.0 { 0.0 } else { v }
}

///|
fn push_frame_dom_sample(dom_ms : Double) -> Unit {
  if frame_dom_samples_hundredths.length() < MAX_FRAME_DOM_SAMPLES {
    let h = @math.round(safe_nonneg_ms(dom_ms) * 100.0).to_int()
    frame_dom_samples_hundredths.push(h)
  }
}

///|
fn push_autosave_slice_trace(
  frame_seq : Int32,
  dom_ms : Double,
  save_ms : Double,
  combined_ms : Double,
  perf_now_ms : Double,
) -> Unit {
  if autosave_slice_trace.length() < MAX_AUTOSAVE_SLICE_TRACE {
    autosave_slice_trace.push(
      (
        frame_seq,
        safe_nonneg_ms(dom_ms),
        safe_nonneg_ms(save_ms),
        safe_nonneg_ms(combined_ms),
        safe_nonneg_ms(perf_now_ms),
      ),
    )
  }
}

///|
fn record_frame_dom_timing(
  frame_seq : Int32,
  dom_ms : Double,
  perf_now_ms : Double,
) -> Unit {
  let safe_dom = safe_nonneg_ms(dom_ms)
  let safe_ts = safe_nonneg_ms(perf_now_ms)
  if frame_seq != current_frame_seq.val {
    if current_frame_seq.val > 0 {
      push_frame_dom_sample(last_frame_dom_ms.val)
    }
    current_frame_seq.val = frame_seq
    last_frame_dom_ms.val = safe_dom
    current_frame_save_ms.val = 0.0
  } else {
    last_frame_dom_ms.val = last_frame_dom_ms.val + safe_dom
  }
  let frame_dom = last_frame_dom_ms.val
  if frame_dom > max_frame_dom_ms.val {
    max_frame_dom_ms.val = frame_dom
    max_frame_dom_perf_ms.val = safe_ts
  }
  let combined = frame_dom + current_frame_save_ms.val
  if current_frame_save_ms.val > 0.0 {
    push_autosave_slice_trace(
      current_frame_seq.val,
      frame_dom,
      current_frame_save_ms.val,
      combined,
      safe_ts,
    )
  }
  if combined > max_combined_save_dom_ms.val {
    max_combined_save_dom_ms.val = combined
    max_combined_save_dom_perf_ms.val = safe_ts
  }
}

///|
fn reset_frame_pacing_peaks() -> Unit {
  max_frame_dom_ms.val = 0.0
  max_frame_dom_perf_ms.val = 0.0
  max_autosave_slice_ms.val = 0.0
  max_autosave_slice_perf_ms.val = 0.0
  max_combined_save_dom_ms.val = 0.0
  max_combined_save_dom_perf_ms.val = 0.0
  autosave_slice_count.val = 0
  frame_dom_samples_hundredths.clear()
  autosave_slice_trace.clear()
}

///|
fn charge_frame_save_setup(setup_ms : Double, perf_now_ms : Double) -> Unit {
  let safe_setup = safe_nonneg_ms(setup_ms)
  let safe_ts = safe_nonneg_ms(perf_now_ms)
  current_frame_save_ms.val = current_frame_save_ms.val + safe_setup
  let combined = current_frame_save_ms.val + last_frame_dom_ms.val
  if current_frame_save_ms.val > max_autosave_slice_ms.val {
    max_autosave_slice_ms.val = current_frame_save_ms.val
    max_autosave_slice_perf_ms.val = safe_ts
  }
  if combined > max_combined_save_dom_ms.val {
    max_combined_save_dom_ms.val = combined
    max_combined_save_dom_perf_ms.val = safe_ts
  }
}

///|
fn record_autosave_slice_timing(
  slice_ms : Double,
  dom_ms : Double,
  perf_now_ms : Double,
) -> Unit {
  let safe_slice = safe_nonneg_ms(slice_ms)
  let safe_dom = safe_nonneg_ms(dom_ms)
  let safe_ts = safe_nonneg_ms(perf_now_ms)
  current_frame_save_ms.val = current_frame_save_ms.val + safe_slice
  let combined = current_frame_save_ms.val + safe_dom
  last_autosave_slice_ms.val = current_frame_save_ms.val
  autosave_slice_count.val = autosave_slice_count.val + 1
  push_autosave_slice_trace(
    current_frame_seq.val,
    safe_dom,
    current_frame_save_ms.val,
    combined,
    safe_ts,
  )
  if current_frame_save_ms.val > max_autosave_slice_ms.val {
    max_autosave_slice_ms.val = current_frame_save_ms.val
    max_autosave_slice_perf_ms.val = safe_ts
  }
  if combined > max_combined_save_dom_ms.val {
    max_combined_save_dom_ms.val = combined
    max_combined_save_dom_perf_ms.val = safe_ts
  }
}

///|
fn reset_voxel_hash_tracking() -> Unit {
  tracked_voxel_world_id.val = ""
  tracked_voxel_seed.val = 0UL
  tracked_blocks_broken.val = 0
  tracked_blocks_placed.val = 0
  tracked_update_queue_len.val = 0
  tracked_update_head.val = 0
  tracked_region_chunk_count.val = 0
  chunk_edit_epoch.val = 0
  initial_world_mesh_drained.val = false
  committed_chunks_world_id.val = ""
  committed_chunks_rev.val = -1
  committed_voxel_edits_count.val = 0
  prefix_valid_up_to.val = 0
  cached_voxel_hash_valid.val = false
  cached_voxel_hash_world_id.val = ""
  cached_voxel_hash_seed.val = 0UL
  cached_voxel_hash_broken.val = 0
  cached_voxel_hash_placed.val = 0
  cached_voxel_hash_epoch.val = -1
  cached_voxel_hash_region_len.val = -1
  cached_world_voxel_hash.val = 0UL
  cached_chunk_prefix_valid.val = false
  last_autosave_work_ms.val = 0.0
  last_autosave_slice_ms.val = 0.0
  max_autosave_slice_ms.val = 0.0
  autosave_slice_count.val = 0
  autosave_commits_count.val = 0
  last_autosave_dirty_chunks.val = 0
  last_autosave_changed_chunks.val = 0
  last_autosave_clean_chunks_skipped.val = 0
  last_autosave_edited_during_prep.val = false
  current_frame_seq.val = 0
  last_frame_dom_ms.val = 0.0
  current_frame_save_ms.val = 0.0
  max_frame_dom_ms.val = 0.0
  max_frame_dom_perf_ms.val = 0.0
  max_autosave_slice_perf_ms.val = 0.0
  max_combined_save_dom_ms.val = 0.0
  max_combined_save_dom_perf_ms.val = 0.0
  frame_dom_samples_hundredths.clear()
  autosave_slice_trace.clear()
  for i = 0; i < 49; i = i + 1 {
    dirty_chunk_gen[i] = 0
    committed_chunk_gen[i] = 0
    committed_chunk_hashes[i] = 0UL
    cached_chunk_prefix_hashes[i] = 0UL
    cached_chunk_hash_gen[i] = -1
  }
}

///|
/// Exact `"SLNEXTRA"` tail matching `engine_world_hash(st)` bit-for-bit.
fn hash_saved_region_chunks_tail(h_in : UInt64, st : EngineState) -> UInt64 {
  if st.saved_region_chunks.is_empty() {
    return h_in
  }
  let mut h = h_in
  let prime : UInt64 = 1099511628211UL
  let vc = @world.CHUNK_VOXEL_COUNT
  let payload_len = vc * 2
  let coords : Array[(Int32, Int32)] = []
  for k, _ in st.saved_region_chunks {
    coords.push(k)
  }
  coords.sort_by(fn(a, b) { compare_chunk_coords(a.0, a.1, b.0, b.1) })
  h = (h ^ 0x534C4E4558545241UL) * prime
  h = (h ^ coords.length().to_uint64()) * prime
  let hdr0 = (b'S'.to_int() & 0xFF).to_uint64()
  let hdr1 = (b'L'.to_int() & 0xFF).to_uint64()
  let hdr2 = (b'N'.to_int() & 0xFF).to_uint64()
  let hdr3 = (b'C'.to_int() & 0xFF).to_uint64()
  let hdr4 = (WORLD_CHUNK_FORMAT_VERSION & 0xFF).to_uint64()
  let hdr5 = 0UL
  let hdr6 = ((@world.CHUNK_W >> 8) & 0xFF).to_uint64()
  let hdr7 = (@world.CHUNK_W & 0xFF).to_uint64()
  let hdr8 = ((@world.CHUNK_H >> 8) & 0xFF).to_uint64()
  let hdr9 = (@world.CHUNK_H & 0xFF).to_uint64()
  let hdr10 = ((@world.CHUNK_D >> 8) & 0xFF).to_uint64()
  let hdr11 = (@world.CHUNK_D & 0xFF).to_uint64()
  let hdr12 = ((payload_len >> 24) & 0xFF).to_uint64()
  let hdr13 = ((payload_len >> 16) & 0xFF).to_uint64()
  let hdr14 = ((payload_len >> 8) & 0xFF).to_uint64()
  let hdr15 = (payload_len & 0xFF).to_uint64()
  for coord in coords {
    h = (h ^ coord.0.to_int64().reinterpret_as_uint64()) * prime
    h = (h ^ coord.1.to_int64().reinterpret_as_uint64()) * prime
    match st.saved_region_chunks.get(coord) {
      Some(ch) => {
        h = (h ^ hdr0) * prime
        h = (h ^ hdr1) * prime
        h = (h ^ hdr2) * prime
        h = (h ^ hdr3) * prime
        h = (h ^ hdr4) * prime
        h = (h ^ hdr5) * prime
        h = (h ^ hdr6) * prime
        h = (h ^ hdr7) * prime
        h = (h ^ hdr8) * prime
        h = (h ^ hdr9) * prime
        h = (h ^ hdr10) * prime
        h = (h ^ hdr11) * prime
        h = (h ^ hdr12) * prime
        h = (h ^ hdr13) * prime
        h = (h ^ hdr14) * prime
        h = (h ^ hdr15) * prime
        let blocks = ch.blocks
        let meta = ch.meta
        for i = 0; i < vc; i = i + 1 {
          h = (h ^ (blocks[i].to_int() & 0xFF).to_uint64()) * prime
        }
        for i = 0; i < vc; i = i + 1 {
          h = (h ^ (meta[i].to_int() & 0xFF).to_uint64()) * prime
        }
      }
      None => ()
    }
  }
  h
}

///|
fn mark_chunk_index_edited(cidx : Int32, epoch : Int32) -> Unit {
  if cidx >= 0 && cidx < 49 {
    dirty_chunk_gen[cidx] = epoch
    if cidx < prefix_valid_up_to.val {
      prefix_valid_up_to.val = cidx
    }
  }
}

///|
fn mark_player_neighborhood_chunks(st : EngineState, epoch : Int32) -> Unit {
  let pcx = @math.floor(safe_finite(st.player.x)).to_int() / @world.CHUNK_W
  let pcz = @math.floor(safe_finite(st.player.z)).to_int() / @world.CHUNK_D
  for dz = -1; dz <= 1; dz = dz + 1 {
    for dx = -1; dx <= 1; dx = dx + 1 {
      let cx = pcx + dx
      let cz = pcz + dz
      if cx >= 0 &&
        cx < @world.WORLD_CHUNKS_X &&
        cz >= 0 &&
        cz < @world.WORLD_CHUNKS_Z {
        mark_chunk_index_edited(@world.World::chunk_index(cx, cz), epoch)
      }
    }
  }
}

///|
fn mark_player_neighborhood_voxel_touched(st : EngineState) -> Unit {
  observe_engine_voxel_activity(st)
  chunk_edit_epoch.val = chunk_edit_epoch.val + 1
  mark_player_neighborhood_chunks(st, chunk_edit_epoch.val)
  cached_voxel_hash_valid.val = false
}

///|
/// O(1) per-frame observer for voxel edits (`SC2-NAV-013`).
/// Advances `chunk_edit_epoch` and per-chunk `dirty_chunk_gen` ONLY when blocks,
/// dirty mesh chunks, fluid/gravity updates, or region chunks actually changed.
fn observe_engine_voxel_activity(st : EngineState) -> Unit {
  let region_len = st.saved_region_chunks.length()
  let q_len = st.world.update_queue.length()
  let q_head = st.world.update_head
  if tracked_voxel_world_id.val != st.world_id ||
    tracked_voxel_seed.val != st.world.seed {
    tracked_voxel_world_id.val = st.world_id
    tracked_voxel_seed.val = st.world.seed
    tracked_blocks_broken.val = st.player.blocks_broken
    tracked_blocks_placed.val = st.player.blocks_placed
    tracked_update_queue_len.val = q_len
    tracked_update_head.val = q_head
    tracked_region_chunk_count.val = region_len
    chunk_edit_epoch.val = if st.world.voxel_edit_epoch > chunk_edit_epoch.val {
      st.world.voxel_edit_epoch
    } else {
      chunk_edit_epoch.val + 1
    }
    initial_world_mesh_drained.val = st.world.dirty_count() == 0
    prefix_valid_up_to.val = 0
    cached_voxel_hash_valid.val = false
    cached_chunk_prefix_valid.val = false
    for i = 0; i < 49; i = i + 1 {
      dirty_chunk_gen[i] = st.world.chunk_edit_gen[i]
      committed_chunk_gen[i] = 0
      cached_chunk_hash_gen[i] = -1
    }
    return
  }
  let dirty_n = st.world.dirty_count()
  if !initial_world_mesh_drained.val && dirty_n == 0 {
    initial_world_mesh_drained.val = true
  }
  let mut bumped = false
  let bump_epoch = fn() -> Int32 {
    if !bumped {
      chunk_edit_epoch.val = chunk_edit_epoch.val + 1
      bumped = true
    }
    chunk_edit_epoch.val
  }
  // Exact per-chunk generation sync from World::chunk_edit_gen (only actually mutated chunks!)
  for c = 0; c < 49; c = c + 1 {
    let wgen = st.world.chunk_edit_gen[c]
    if wgen > dirty_chunk_gen[c] {
      dirty_chunk_gen[c] = wgen
      if wgen > chunk_edit_epoch.val {
        chunk_edit_epoch.val = wgen
      }
      bumped = true
    }
  }
  if st.world.voxel_edit_epoch > chunk_edit_epoch.val {
    chunk_edit_epoch.val = st.world.voxel_edit_epoch
    bumped = true
  }
  let world_gen_bumped = bumped
  if st.player.blocks_broken != tracked_blocks_broken.val ||
    st.player.blocks_placed != tracked_blocks_placed.val {
    tracked_blocks_broken.val = st.player.blocks_broken
    tracked_blocks_placed.val = st.player.blocks_placed
    let ep = bump_epoch()
    // Only fall back to player-neighborhood marking if World::chunk_edit_gen didn't already mark a chunk
    if !world_gen_bumped {
      mark_player_neighborhood_chunks(st, ep)
    }
  }
  if initial_world_mesh_drained.val && dirty_n > 0 {
    let ep = bump_epoch()
    for cidx in st.world.dirty_list {
      if cidx >= 0 && cidx < 49 && st.world.chunk_edit_gen[cidx] > dirty_chunk_gen[cidx] {
        mark_chunk_index_edited(cidx, ep)
      }
    }
  }
  if q_len != tracked_update_queue_len.val || q_head != tracked_update_head.val {
    tracked_update_queue_len.val = q_len
    tracked_update_head.val = q_head
    ignore(bump_epoch())
  }
  if region_len != tracked_region_chunk_count.val {
    tracked_region_chunk_count.val = region_len
    ignore(bump_epoch())
  }
  if bumped {
    cached_voxel_hash_valid.val = false
  }
}

///|
/// Returns `true` iff `cached_world_voxel_hash` is guaranteed bit-exact for `st`
/// without scanning 602,112 voxels (`SC2-NAV-013`).
fn cached_voxel_hash_is_fresh(st : EngineState) -> Bool {
  cached_voxel_hash_valid.val &&
  st.world.dirty_count() == 0 &&
  cached_voxel_hash_world_id.val == st.world_id &&
  cached_voxel_hash_seed.val == st.world.seed &&
  cached_voxel_hash_broken.val == st.player.blocks_broken &&
  cached_voxel_hash_placed.val == st.player.blocks_placed &&
  cached_voxel_hash_epoch.val == chunk_edit_epoch.val &&
  cached_voxel_hash_region_len.val == st.saved_region_chunks.length()
}

///|
fn store_cached_world_voxel_hash(
  st : EngineState,
  voxel_hash : UInt64,
  prefix_valid : Bool,
) -> Unit {
  cached_world_voxel_hash.val = voxel_hash
  cached_voxel_hash_world_id.val = st.world_id
  cached_voxel_hash_seed.val = st.world.seed
  cached_voxel_hash_broken.val = st.player.blocks_broken
  cached_voxel_hash_placed.val = st.player.blocks_placed
  cached_voxel_hash_epoch.val = chunk_edit_epoch.val
  cached_voxel_hash_region_len.val = st.saved_region_chunks.length()
  cached_voxel_hash_valid.val = st.world.dirty_count() == 0
  cached_chunk_prefix_valid.val = prefix_valid && st.world.dirty_count() == 0
  if cached_chunk_prefix_valid.val {
    prefix_valid_up_to.val = 49
  }
}

///|
/// Returns the exact `engine_world_hash(st)` using `cached_world_voxel_hash`
/// and per-chunk independent FNV-1a caches (`cached_chunk_prefix_hashes[0..48]`):
/// - Unchanged ticks: O(1) cache hit (ZERO voxel loops).
/// - Dirty ticks: O(dirty_chunks) re-hash ONLY chunks whose `dirty_chunk_gen`
///   changed since last hash, then O(49) `World::fold_chunk_hashes` (`SC2-NAV-013`).
fn get_or_compute_world_voxel_hash(st : EngineState) -> UInt64 {
  observe_engine_voxel_activity(st)
  if cached_voxel_hash_is_fresh(st) {
    cached_voxel_hash_hits.val = cached_voxel_hash_hits.val + 1
    return cached_world_voxel_hash.val
  }
  cached_voxel_hash_recomputes.val = cached_voxel_hash_recomputes.val + 1
  let same_world = cached_chunk_prefix_valid.val &&
    cached_voxel_hash_world_id.val == st.world_id &&
    cached_voxel_hash_seed.val == st.world.seed
  for c = 0; c < 49; c = c + 1 {
    if !same_world || cached_chunk_hash_gen[c] != dirty_chunk_gen[c] {
      cached_chunk_prefix_hashes[c] = @world.World::chunk_hash(
        st.world.chunks[c],
      )
      cached_chunk_hash_gen[c] = dirty_chunk_gen[c]
    }
  }
  let base_h = @world.World::fold_chunk_hashes(
    st.world.seed,
    cached_chunk_prefix_hashes,
  )
  let full_h = hash_saved_region_chunks_tail(base_h, st)
  store_cached_world_voxel_hash(st, full_h, true)
  full_h
}

///|
fn sync_committed_chunks_after_load(st : EngineState, rev : Int32) -> Unit {
  observe_engine_voxel_activity(st)
  for c = 0; c < 49; c = c + 1 {
    let ch_h = @world.World::chunk_hash(st.world.chunks[c])
    cached_chunk_prefix_hashes[c] = ch_h
    cached_chunk_hash_gen[c] = dirty_chunk_gen[c]
    committed_chunk_hashes[c] = ch_h
    committed_chunk_gen[c] = dirty_chunk_gen[c]
  }
  let base_h = @world.World::fold_chunk_hashes(
    st.world.seed,
    committed_chunk_hashes,
  )
  let full_h = hash_saved_region_chunks_tail(base_h, st)
  committed_chunks_world_id.val = st.world_id
  committed_chunks_rev.val = rev
  committed_voxel_edits_count.val = count_voxel_edits_fast(st)
  store_cached_world_voxel_hash(st, full_h, true)
}

///|
fn has_uncommitted_dirty_chunks(st : EngineState) -> Bool {
  if committed_chunks_world_id.val != st.world_id ||
    committed_chunks_rev.val <= 0 {
    return false
  }
  for c = 0; c < 49; c = c + 1 {
    if dirty_chunk_gen[c] > committed_chunk_gen[c] {
      return true
    }
  }
  false
}

///|
fn count_dirty_save_chunks(st : EngineState) -> Int32 {
  observe_engine_voxel_activity(st)
  if committed_chunks_world_id.val == st.world_id &&
    committed_chunks_rev.val > 0 {
    let mut n = 0
    for c = 0; c < 49; c = c + 1 {
      if dirty_chunk_gen[c] > committed_chunk_gen[c] {
        n = n + 1
      }
    }
    n
  } else {
    st.world.dirty_count()
  }
}

///|
/// Cheap metadata-only dirty fingerprint covering player pose, edit counters,
/// vitals, full inventory/gear/cursor/craft grid, furnaces, chests, daytime/lunar/
/// progression/outposts, and every persisted entity field (`SC2-NAV-013`).
/// Performs ZERO 602k-voxel loops.
fn compute_engine_metadata_fingerprint(st : EngineState) -> UInt64 {
  let mut h : UInt64 = 14695981039346656037UL ^ st.world.seed
  h = fnv_mix_str(h, st.world_id)
  h = fnv_mix_str(h, st.world_name)
  h = fnv_mix_i32(h, st.mode.to_int())
  h = fnv_mix_i32(h, st.difficulty.to_int())
  h = fnv_mix_i32(h, st.saved_region_chunks.length())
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
fn combine_engine_dirty_fingerprints(
  voxel_hash : UInt64,
  meta_fp : UInt64,
) -> UInt64 {
  fnv_mix_u64(fnv_mix_u64(voxel_hash, 0x4D4554415F465031UL), meta_fp)
}

///|
/// Computes a deterministic 64-bit dirty fingerprint covering both cached voxel
/// state (`get_or_compute_world_voxel_hash`) and cheap metadata state
/// (`compute_engine_metadata_fingerprint`) (`SCJ-010`, `SC2-NAV-013`).
fn compute_engine_dirty_fingerprint(st : EngineState) -> UInt64 {
  let voxel_h = get_or_compute_world_voxel_hash(st)
  let meta_h = compute_engine_metadata_fingerprint(st)
  combine_engine_dirty_fingerprints(voxel_h, meta_h)
}

///|
fn active_world_has_unsaved_edits() -> Bool {
  if idb_has_failed_save.val {
    return true
  }
  match engine_state.val {
    None => false
    Some(st) => {
      observe_engine_voxel_activity(st)
      if !committed_baseline_valid.val ||
        committed_baseline_world_id.val != st.world_id ||
        committed_baseline_rev.val != st.save_rev {
        true
      } else if has_uncommitted_dirty_chunks(st) {
        true
      } else {
        compute_engine_dirty_fingerprint(st) !=
        committed_baseline_fingerprint.val
      }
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
  observe_engine_voxel_activity(st)
  for c = 0; c < 49; c = c + 1 {
    committed_chunk_gen[c] = dirty_chunk_gen[c]
  }
  record_committed_baseline_with_fp(
    st.world_id,
    rev,
    compute_engine_dirty_fingerprint(st),
  )
}

///|
/// Marks a save commit against the `pre_save_fingerprint` captured BEFORE the async
/// write started (`SCJ-010`, `SC2-NAV-013`). Only clears dirty state if live state
/// STILL equals `pre_save_fingerprint` and no chunk has uncommitted edits; returns
/// `true` when mid-save edits left the world dirty.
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
  has_uncommitted_dirty_chunks(st) ||
  compute_engine_dirty_fingerprint(st) != pre_save_fingerprint
}

///|
/// Advances the formally proved navigation input epoch (`@formal_kernels.nav_reset_epoch`)
/// whenever gameplay loses focus or modal ownership (`SC2-NAV-007`), clearing held
/// keys, active presses, and stale key-up epochs while preserving bounded angles.
fn reset_nav_input_ownership() -> Int32 {
  let (yaw_mrad, pitch_mrad) = match engine_state.val {
    Some(st) =>
      (
        @math.round(safe_finite(st.player.yaw) * 1000.0).to_int(),
        @math.round(safe_finite(st.player.pitch) * 1000.0).to_int(),
      )
    None => (0, 0)
  }
  let (next_epoch, kept_yaw_mrad, kept_pitch_mrad, held_cleared, press_cleared) = @formal_kernels.nav_reset_epoch(
    nav_input_epoch.val,
    yaw_mrad,
    pitch_mrad,
  )
  nav_input_epoch.val = next_epoch
  cam_ctrl.val.input_epoch = next_epoch
  audio_mixer.val.begin_frame(
    audio_mixer.val.current_frame,
    epoch=Some(next_epoch),
  )
  if engine_state.val is Some(st) {
    if st.player.yaw.is_nan() || st.player.yaw.is_inf() {
      st.player.yaw = kept_yaw_mrad.to_double() / 1000.0
    }
    if st.player.pitch.is_nan() ||
      st.player.pitch.is_inf() ||
      st.player.pitch < -1.54 ||
      st.player.pitch > 1.54 {
      st.player.pitch = kept_pitch_mrad.to_double() / 1000.0
    }
  }
  if held_cleared || press_cleared {
    mc_cancel_held_input()
    held_gameplay_keys.val = held_gameplay_keys.val.clear_on_modal_open()
    held_key_epochs.clear()
    @browser.host_clear_held_keys()
  }
  nav_input_epoch.val
}

///|
fn is_settings_modal_control_id(id : String) -> Bool {
  id == "sc-settings-sensitivity" ||
  id == "sc-settings-fov" ||
  id == "sc-settings-render-dist" ||
  id == "sc-settings-invert-y" ||
  id == "sc-settings-vol-master" ||
  id == "sc-settings-vol-music" ||
  id == "sc-settings-vol-ambience" ||
  id == "sc-settings-vol-sfx"
}

///|
/// Re-checks `document.activeElement` after focus settles (`focusout`, `blur`,
/// `visibilitychange`, or key routing) so range/checkbox controls and blur events
/// never leave `focused_settings_input` permanently stuck (`SC2-NAV-007`, `SC2-NAV-013`).
fn reconcile_settings_input_focus_from_dom() -> Unit {
  if !@browser.is_browser() {
    return
  }
  match menu_ctrl.val {
    Some(ctrl) if ctrl.is_mounted() => {
      let m = ctrl.model()
      if m.focused_settings_input is Some(_) {
        let still_editable = @browser.active_element_is_editable()
        if !still_editable {
          let aid = @browser.active_element_id()
          let in_settings_modal_ctrl = m.has_open_modal() &&
            is_settings_modal_control_id(aid)
          if !in_settings_modal_ctrl {
            ctrl.dispatch(@menu_widgets.SettingsFocusChanged(input_id=None))
          }
        }
      }
    }
    _ => ()
  }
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
    if snapshot_rev > 0 {
      sync_committed_chunks_after_load(st, snapshot_rev)
    }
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
///|
priv struct PreparedWorldSave {
  req : WorldSaveRequest
  pre_save_fingerprint : UInt64
  voxel_hash : UInt64
  next_chunk_hashes : FixedArray[UInt64]
  next_prefix_hashes : FixedArray[UInt64]
  has_chunk_hashes : Bool
  snap_dirty_chunk_gen : FixedArray[Int32]
  snap_edit_epoch : Int32
  snap_broken : Int32
  snap_placed : Int32
  voxel_edits : Int32
  edited_during_prep : Bool
}

///|
/// Builds a `WorldSaveRequest` without freezing foreground frames (`SC2-NAV-013`):
/// - Metadata-only autosave (zero voxel changes since last commit): O(1) cached
///   `world_hash`, empty `changed_chunks`, `replace_all_chunks = false` (~0.3 ms).
/// - Dirty-chunk or initial save: steps chunks `0..48` within `<= 8 ms` per slice
///   governed by `@formal_kernels.budgeted_slice_admit(used_us, cost_us, 8000)`,
///   yielding via `win_set_timeout(0, ...)` between slices when running in a browser
///   and `!immediate`, while preserving exact bit-for-bit `SaveDeterminism`.
fn prepare_world_save_request_budgeted(
  st : EngineState,
  expected_rev : Int32,
  immediate : Bool,
  on_ready : (Result[PreparedWorldSave, WorldStoreError]) -> Unit,
) -> Unit {
  let prep_start_ms = @browser.now_ms()
  observe_engine_voxel_activity(st)
  let snap_world_id = st.world_id
  let snap_seed = st.world.seed
  let snap_edit_epoch = chunk_edit_epoch.val
  let snap_broken = st.player.blocks_broken
  let snap_placed = st.player.blocks_placed
  let snap_dirty_chunk_gen = dirty_chunk_gen.copy()
  let prep_mount_gen = host_mount_gen.val

  let is_incremental = st.save_rev > 0 &&
    committed_chunks_world_id.val == st.world_id &&
    committed_chunks_rev.val > 0
  let allow_yield_init = autosave_can_yield(immediate)

  // 1. Metadata-only O(1) fast path: ALWAYS admitted through `@formal_kernels.budgeted_slice_admit`
  //    sharing the exact same `frame_seq` 8000 us foreground budget BEFORE serializing (`R1-04`).
  if is_incremental &&
    cached_voxel_hash_is_fresh(st) &&
    !has_uncommitted_dirty_chunks(st) {
    let meta_yield_from_seq : Ref[Int32] = { val: -1 }
    let setup_t1 = @browser.now_ms()
    charge_frame_save_setup(setup_t1 - prep_start_ms, setup_t1)
    fn run_metadata_save() -> Unit {
      if host_mount_gen.val != prep_mount_gen {
        on_ready(Err(Cancelled))
        return
      }
      let cur = match engine_state.val {
        Some(s) if s.world_id == snap_world_id && s.world.seed == snap_seed => s
        _ => {
          on_ready(Err(Cancelled))
          return
        }
      }
      let slice_t0 = @browser.now_ms()
      if allow_yield_init &&
        meta_yield_from_seq.val >= 0 &&
        current_frame_seq.val == meta_yield_from_seq.val {
        push_frame_dom_sample(last_frame_dom_ms.val)
        current_frame_seq.val = meta_yield_from_seq.val + 1
        last_frame_dom_ms.val = 0.0
        current_frame_save_ms.val = 0.0
      }
      meta_yield_from_seq.val = -1
      let frame_dom_ms = if allow_yield_init { last_frame_dom_ms.val } else { 0.0 }
      let frame_prior_save_ms = if allow_yield_init { current_frame_save_ms.val } else { 0.0 }
      let base_used_us_raw = ((frame_dom_ms + frame_prior_save_ms) * 1000.0).to_int()
      let used_us = clamp_budget_us(base_used_us_raw)
      if allow_yield_init && used_us > 0 {
        let (_, meta_admitted) = @formal_kernels.budgeted_slice_admit(
          used_us,
          1200,
          AUTOSAVE_SLICE_BUDGET_US,
        )
        if !meta_admitted {
          let now_y = @browser.now_ms()
          record_autosave_slice_timing(now_y - slice_t0, frame_dom_ms, now_y)
          meta_yield_from_seq.val = current_frame_seq.val
          schedule_autosave_yield(run_metadata_save)
          return
        }
      }
      observe_engine_voxel_activity(cur)
      let edited_now = chunk_edit_epoch.val != snap_edit_epoch ||
        cur.player.blocks_broken != snap_broken ||
        cur.player.blocks_placed != snap_placed
      let voxel_h = cached_world_voxel_hash.val
      cached_voxel_hash_hits.val = cached_voxel_hash_hits.val + 1
      let meta_fp = compute_engine_metadata_fingerprint(cur)
      let pre_save_fp = combine_engine_dirty_fingerprints(voxel_h, meta_fp)
      let state_json = serialize_engine_state_json(cur, false)
      let updated_ms = @browser.now_ms()
      let inv_items = count_inventory_items_fast(cur)
      let meta : WorldRecordMeta = {
        id: cur.world_id,
        name: cur.world_name,
        seed: cur.world.seed.to_string(),
        mode: cur.mode.to_name(),
        difficulty: cur.difficulty.to_name(),
        rev: cur.save_rev,
        created_ms: updated_ms,
        updated_ms,
        world_hash: voxel_h.to_string(),
        chunks_sha256: "",
        voxel_edits: committed_voxel_edits_count.val,
        inv_items,
        chunk_count: 0,
      }
      let req : WorldSaveRequest = {
        meta,
        state_json,
        changed_chunks: [],
        removed_chunks: [],
        replace_all_chunks: false,
        expected_rev: Some(expected_rev),
        set_active: true,
      }
      let now_end = @browser.now_ms()
      let slice_ms = now_end - slice_t0
      last_autosave_work_ms.val = (now_end - prep_start_ms)
      last_autosave_dirty_chunks.val = 0
      last_autosave_changed_chunks.val = 0
      last_autosave_clean_chunks_skipped.val = 49
      last_autosave_edited_during_prep.val = edited_now
      record_autosave_slice_timing(slice_ms, frame_dom_ms, now_end)
      on_ready(
        Ok({
          req,
          pre_save_fingerprint: pre_save_fp,
          voxel_hash: voxel_h,
          next_chunk_hashes: committed_chunk_hashes.copy(),
          next_prefix_hashes: committed_chunk_hashes.copy(),
          has_chunk_hashes: false,
          snap_dirty_chunk_gen,
          snap_edit_epoch,
          snap_broken,
          snap_placed,
          voxel_edits: committed_voxel_edits_count.val,
          edited_during_prep: edited_now,
        }),
      )
    }
    run_metadata_save()
    return
  }

  // 2. True O(dirty_chunks) budgeted slice pass governed by `@formal_kernels.budgeted_slice_admit`
  //    sharing the 8000 us foreground budget with DOM work (`SC2-NAV-013`, `R1-04`).
  //    Dirty snapshot setup is charged into the current `frame_seq` BEFORE chunk work begins,
  //    and non-incremental base-world generation is admitted inside `step_slice` so cold init
  //    also respects the shared 8 ms frame ceiling.
  let work_chunks : Array[Int32] = []
  if is_incremental {
    for c = 0; c < 49; c = c + 1 {
      if snap_dirty_chunk_gen[c] > committed_chunk_gen[c] {
        work_chunks.push(c)
      }
    }
  } else {
    for c = 0; c < 49; c = c + 1 {
      work_chunks.push(c)
    }
  }
  let next_chunk_hashes = if is_incremental {
    committed_chunk_hashes.copy()
  } else {
    FixedArray::make(49, 0UL)
  }
  let base_opt_ref : Ref[@world.World?] = { val: None }
  let base_stepper_ref : Ref[@world.WorldGenStepper?] = { val: None }
  let est_init_us : Ref[Int] = { val: 700 }
  let est_gen_unit_us : Ref[Int] = { val: 650 }
  let changed_chunks : Array[WorldChunkRecord] = []
  let work_idx : Ref[Int32] = { val: 0 }
  let work_voxel_idx : Ref[Int] = { val: 0 }
  let cur_world_cgen : Ref[Int32] = { val: -1 }
  let cur_dirty_cgen : Ref[Int32] = { val: -1 }
  let cur_chunk_hash : Ref[UInt64] = { val: 14695981039346656037UL }
  let cur_chunk_edits : Ref[Int] = { val: 0 }
  let voxel_edits_ref : Ref[Int32] = {
    val: if is_incremental { committed_voxel_edits_count.val } else { 0 },
  }
  let setup_end_ms = @browser.now_ms()
  let setup_ms = setup_end_ms - prep_start_ms
  charge_frame_save_setup(setup_ms, setup_end_ms)
  let total_work_ms : Ref[Double] = { val: setup_ms }
  let est_chunk_us : Ref[Int] = { val: 550 }
  let est_finish_us : Ref[Int] = { val: 900 }
  let consecutive_denials : Ref[Int32] = { val: 0 }
  let yield_from_frame_seq : Ref[Int32] = { val: -1 }
  let vc = @world.CHUNK_VOXEL_COUNT
  let voxel_slice_len = 1024
  let dirty_scanned_count = work_chunks.length()
  let clean_skipped_count = 49 - dirty_scanned_count

  fn finish_prep(cur : EngineState, slice_dom_ms : Double, slice_prior_ms : Double) -> Unit {
    let fin_start = @browser.now_ms()
    observe_engine_voxel_activity(cur)
    if !is_incremental && !cur.saved_region_chunks.is_empty() {
      let region_coords : Array[(Int32, Int32)] = []
      for k, _ in cur.saved_region_chunks {
        region_coords.push(k)
      }
      region_coords.sort_by(fn(a, b) {
        compare_chunk_coords(a.0, a.1, b.0, b.1)
      })
      for coord in region_coords {
        match cur.saved_region_chunks.get(coord) {
          Some(ch) =>
            changed_chunks.push({
              cx: coord.0,
              cz: coord.1,
              bytes: encode_chunk_binary(ch),
            })
          None => ()
        }
      }
    }
    let folded_voxel_h = @world.World::fold_chunk_hashes(
      cur.world.seed,
      next_chunk_hashes,
    )
    let full_voxel_h = hash_saved_region_chunks_tail(folded_voxel_h, cur)
    cached_voxel_hash_recomputes.val = cached_voxel_hash_recomputes.val + 1
    let mut chunk_edited_after_snap = false
    for c = 0; c < 49; c = c + 1 {
      if dirty_chunk_gen[c] > snap_dirty_chunk_gen[c] {
        chunk_edited_after_snap = true
        break
      }
    }
    let edited_during_prep = chunk_edited_after_snap ||
      chunk_edit_epoch.val != snap_edit_epoch ||
      cur.player.blocks_broken != snap_broken ||
      cur.player.blocks_placed != snap_placed
    let meta_fp = compute_engine_metadata_fingerprint(cur)
    let pre_save_fp = combine_engine_dirty_fingerprints(full_voxel_h, meta_fp)
    let state_json = serialize_engine_state_json(cur, false)
    let updated_ms = @browser.now_ms()
    let inv_items = count_inventory_items_fast(cur)
    let eff_voxel_edits = if is_incremental {
      let fast_cnt = count_voxel_edits_fast(cur)
      if fast_cnt > voxel_edits_ref.val {
        fast_cnt
      } else {
        voxel_edits_ref.val
      }
    } else {
      voxel_edits_ref.val
    }
    let meta : WorldRecordMeta = {
      id: cur.world_id,
      name: cur.world_name,
      seed: cur.world.seed.to_string(),
      mode: cur.mode.to_name(),
      difficulty: cur.difficulty.to_name(),
      rev: cur.save_rev,
      created_ms: updated_ms,
      updated_ms,
      world_hash: full_voxel_h.to_string(),
      chunks_sha256: "",
      voxel_edits: eff_voxel_edits,
      inv_items,
      chunk_count: changed_chunks.length(),
    }
    let req : WorldSaveRequest = {
      meta,
      state_json,
      changed_chunks,
      removed_chunks: [],
      replace_all_chunks: !is_incremental,
      expected_rev: Some(expected_rev),
      set_active: true,
    }
    let fin_end = @browser.now_ms()
    let fin_ms = fin_end - fin_start
    total_work_ms.val = total_work_ms.val + fin_ms
    last_autosave_work_ms.val = total_work_ms.val
    last_autosave_dirty_chunks.val = dirty_scanned_count
    last_autosave_changed_chunks.val = changed_chunks.length()
    last_autosave_clean_chunks_skipped.val = clean_skipped_count
    last_autosave_edited_during_prep.val = edited_during_prep
    record_autosave_slice_timing(slice_prior_ms + fin_ms, slice_dom_ms, fin_end)
    on_ready(
      Ok({
        req,
        pre_save_fingerprint: pre_save_fp,
        voxel_hash: full_voxel_h,
        next_chunk_hashes,
        next_prefix_hashes: next_chunk_hashes.copy(),
        has_chunk_hashes: true,
        snap_dirty_chunk_gen,
        snap_edit_epoch,
        snap_broken,
        snap_placed,
        voxel_edits: eff_voxel_edits,
        edited_during_prep,
      }),
    )
  }

  fn step_slice() -> Unit {
    if host_mount_gen.val != prep_mount_gen {
      on_ready(Err(Cancelled))
      return
    }
    let cur = match engine_state.val {
      Some(s) if s.world_id == snap_world_id && s.world.seed == snap_seed => s
      _ => {
        on_ready(Err(Cancelled))
        return
      }
    }
    let slice_start_ms = @browser.now_ms()
    let allow_yield = autosave_can_yield(immediate)
    if allow_yield &&
      yield_from_frame_seq.val >= 0 &&
      current_frame_seq.val == yield_from_frame_seq.val {
      // Our RAF callback fired on the next vsync before main.js reported this frame's DOM:
      // advance frame_seq to N+1 so main.js's upcoming DOM report on frame N+1 sums with this slice.
      push_frame_dom_sample(last_frame_dom_ms.val)
      current_frame_seq.val = yield_from_frame_seq.val + 1
      last_frame_dom_ms.val = 0.0
      current_frame_save_ms.val = 0.0
    }
    yield_from_frame_seq.val = -1
    let frame_dom_ms = if allow_yield { last_frame_dom_ms.val } else { 0.0 }
    let frame_prior_save_ms = if allow_yield { current_frame_save_ms.val } else { 0.0 }
    let base_used_us_raw = ((frame_dom_ms + frame_prior_save_ms) * 1000.0).to_int()
    let mut used_us = clamp_budget_us(base_used_us_raw)
    let mut done_in_slice = 0
    // Resumable cold-cache non-incremental baseline generation (`R1-04`, `SC2-NAV-013`, `R6-1/R6-2`):
    // O(1) warm hit when resident; on a cold cache, steps `WorldGenStepper` in tiny micro-units (~0.1-0.25 ms)
    // strictly admitted through `@formal_kernels.budgeted_slice_admit` with denial-decay starvation protection
    // so foreground saves both stay <= 8.0 ms AND always complete under sustained DOM load.
    if !is_incremental && base_opt_ref.val is None {
      match get_cached_base_blocks_fast(cur.world.seed) {
        Some(cached_w) => base_opt_ref.val = Some(cached_w)
        None => {
          let stepper = match base_stepper_ref.val {
            Some(s) => s
            None => {
              let (admitted_init, init_ok) = @formal_kernels.budgeted_slice_admit(
                used_us,
                est_init_us.val,
                AUTOSAVE_SLICE_BUDGET_US,
              )
              if allow_yield && !init_ok && used_us > 0 && consecutive_denials.val < 4 {
                consecutive_denials.val = consecutive_denials.val + 1
                let next_est = est_init_us.val * 3 / 4
                est_init_us.val = if next_est < 250 { 250 } else { next_est }
                let now_yield = @browser.now_ms()
                let slice_ms = now_yield - slice_start_ms
                total_work_ms.val = total_work_ms.val + slice_ms
                record_autosave_slice_timing(slice_ms, frame_dom_ms, now_yield)
                yield_from_frame_seq.val = current_frame_seq.val
                schedule_autosave_yield(step_slice)
                return
              }
              let forced_init = allow_yield && !init_ok
              consecutive_denials.val = 0
              let s = @world.WorldGenStepper::new(
                cur.world.seed,
                compute_light=false,
              )
              base_stepper_ref.val = Some(s)
              done_in_slice = done_in_slice + 1
              let elapsed_init = base_used_us_raw +
                ((@browser.now_ms() - slice_start_ms) * 1000.0).to_int()
              used_us = clamp_budget_us(
                if elapsed_init > admitted_init {
                  elapsed_init
                } else {
                  admitted_init
                },
              )
              if forced_init {
                let now_yield = @browser.now_ms()
                let slice_ms = now_yield - slice_start_ms
                total_work_ms.val = total_work_ms.val + slice_ms
                record_autosave_slice_timing(slice_ms, frame_dom_ms, now_yield)
                yield_from_frame_seq.val = current_frame_seq.val
                schedule_autosave_yield(step_slice)
                return
              }
              s
            }
          }
          while !stepper.is_done() {
            let gen_cap_us = if done_in_slice > 0 {
              AUTOSAVE_SLICE_BUDGET_US - 1200
            } else {
              AUTOSAVE_SLICE_BUDGET_US - 300
            }
            let (admitted_u, unit_ok) = @formal_kernels.budgeted_slice_admit(
              used_us,
              est_gen_unit_us.val,
              gen_cap_us,
            )
            let force_one_unit = allow_yield &&
              !unit_ok &&
              done_in_slice == 0 &&
              consecutive_denials.val >= 4
            if allow_yield && !unit_ok && !force_one_unit && (done_in_slice > 0 || used_us > 0) {
              if done_in_slice == 0 {
                consecutive_denials.val = consecutive_denials.val + 1
                let next_est = est_gen_unit_us.val * 3 / 4
                est_gen_unit_us.val = if next_est < 200 { 200 } else { next_est }
              } else {
                consecutive_denials.val = 0
              }
              let now_yield = @browser.now_ms()
              let slice_ms = now_yield - slice_start_ms
              total_work_ms.val = total_work_ms.val + slice_ms
              record_autosave_slice_timing(slice_ms, frame_dom_ms, now_yield)
              yield_from_frame_seq.val = current_frame_seq.val
              schedule_autosave_yield(step_slice)
              return
            }
            consecutive_denials.val = 0
            let unit_t0 = @browser.now_ms()
            let _ = stepper.step_unit()
            done_in_slice = done_in_slice + 1
            let unit_dt_us = ((@browser.now_ms() - unit_t0) * 1000.0).to_int()
            let clamped_u = if unit_dt_us < 250 {
              250
            } else if unit_dt_us > 1800 {
              1800
            } else {
              unit_dt_us
            }
            est_gen_unit_us.val = if clamped_u > est_gen_unit_us.val {
              clamped_u
            } else {
              (est_gen_unit_us.val * 3 + clamped_u) / 4
            }
            let elapsed_u = base_used_us_raw +
              ((@browser.now_ms() - slice_start_ms) * 1000.0).to_int()
            used_us = clamp_budget_us(
              if elapsed_u > admitted_u { elapsed_u } else { admitted_u },
            )
            if force_one_unit {
              let now_yield = @browser.now_ms()
              let slice_ms = now_yield - slice_start_ms
              total_work_ms.val = total_work_ms.val + slice_ms
              record_autosave_slice_timing(slice_ms, frame_dom_ms, now_yield)
              yield_from_frame_seq.val = current_frame_seq.val
              schedule_autosave_yield(step_slice)
              return
            }
          }
          let bw = stepper.into_world()
          store_cached_base_blocks(cur.world.seed, bw)
          base_opt_ref.val = Some(bw)
          base_stepper_ref.val = None
        }
      }
    }
    while work_idx.val < work_chunks.length() {
      let chunk_cap_us = if done_in_slice > 0 {
        AUTOSAVE_SLICE_BUDGET_US - 1200
      } else {
        AUTOSAVE_SLICE_BUDGET_US - 300
      }
      let (admitted_used, admitted) = @formal_kernels.budgeted_slice_admit(
        used_us,
        est_chunk_us.val,
        chunk_cap_us,
      )
      let force_one_chunk = allow_yield &&
        !admitted &&
        done_in_slice == 0 &&
        consecutive_denials.val >= 4
      if allow_yield && !admitted && !force_one_chunk && (done_in_slice > 0 || used_us > 0) {
        if done_in_slice == 0 {
          consecutive_denials.val = consecutive_denials.val + 1
          let next_est = est_chunk_us.val * 3 / 4
          est_chunk_us.val = if next_est < 200 { 200 } else { next_est }
        } else {
          consecutive_denials.val = 0
        }
        let now_yield = @browser.now_ms()
        let slice_ms = now_yield - slice_start_ms
        total_work_ms.val = total_work_ms.val + slice_ms
        record_autosave_slice_timing(slice_ms, frame_dom_ms, now_yield)
        yield_from_frame_seq.val = current_frame_seq.val
        schedule_autosave_yield(step_slice)
        return
      }
      consecutive_denials.val = 0
      let c = work_chunks[work_idx.val]
      let ch = cur.world.chunks[c]
      let chunk_t0 = @browser.now_ms()
      // R7-02: if chunk `c` was mutated across a rAF yield after hashing began,
      // discard the stale partial prefix hash and restart chunk `c` on the new generation
      // so `next_chunk_hashes[c]` and `encode_chunk_binary(ch)` always reflect one exact state.
      if work_voxel_idx.val > 0 &&
        (cur.world.chunk_edit_gen[c] != cur_world_cgen.val ||
          dirty_chunk_gen[c] != cur_dirty_cgen.val) {
        work_voxel_idx.val = 0
        cur_chunk_hash.val = 14695981039346656037UL
        cur_chunk_edits.val = 0
      }
      if work_voxel_idx.val == 0 {
        cur_world_cgen.val = cur.world.chunk_edit_gen[c]
        cur_dirty_cgen.val = dirty_chunk_gen[c]
        cur_chunk_hash.val = 14695981039346656037UL
        cur_chunk_edits.val = 0
      }
      let v_start = work_voxel_idx.val
      let v_end = if v_start + voxel_slice_len < vc {
        v_start + voxel_slice_len
      } else {
        vc
      }
      cur_chunk_hash.val = @world.World::chunk_hash_step(
        cur_chunk_hash.val,
        ch,
        v_start,
        v_end,
      )
      if !is_incremental {
        match base_opt_ref.val {
          Some(base) => {
            let base_ch = base.chunks[c]
            let mut slice_edits = 0
            for i = v_start; i < v_end; i = i + 1 {
              if ch.blocks[i] != base_ch.blocks[i] ||
                ch.meta[i] != base_ch.meta[i] {
                slice_edits = slice_edits + 1
              }
            }
            cur_chunk_edits.val = cur_chunk_edits.val + slice_edits
          }
          None => ()
        }
      }
      work_voxel_idx.val = v_end
      if work_voxel_idx.val >= vc {
        if cur.world.chunk_edit_gen[c] != cur_world_cgen.val ||
          dirty_chunk_gen[c] != cur_dirty_cgen.val {
          work_voxel_idx.val = 0
          cur_chunk_hash.val = 14695981039346656037UL
          cur_chunk_edits.val = 0
        } else {
          let ch_hash = cur_chunk_hash.val
          next_chunk_hashes[c] = ch_hash
          if is_incremental {
            if ch_hash != committed_chunk_hashes[c] {
              changed_chunks.push({
                cx: ch.cx,
                cz: ch.cz,
                bytes: encode_chunk_binary(ch),
              })
            }
          } else {
            voxel_edits_ref.val = voxel_edits_ref.val + cur_chunk_edits.val
            if cur_chunk_edits.val > 0 {
              changed_chunks.push({
                cx: ch.cx,
                cz: ch.cz,
                bytes: encode_chunk_binary(ch),
              })
            }
          }
          work_voxel_idx.val = 0
          work_idx.val = work_idx.val + 1
        }
      }
      done_in_slice = done_in_slice + 1
      let chunk_dt_us = ((@browser.now_ms() - chunk_t0) * 1000.0).to_int()
      let clamped_dt = if chunk_dt_us < 250 {
        250
      } else if chunk_dt_us > 1800 {
        1800
      } else {
        chunk_dt_us
      }
      est_chunk_us.val = if clamped_dt > est_chunk_us.val {
        clamped_dt
      } else {
        (est_chunk_us.val * 3 + clamped_dt) / 4
      }
      let elapsed_us = base_used_us_raw +
        ((@browser.now_ms() - slice_start_ms) * 1000.0).to_int()
      used_us = clamp_budget_us(
        if elapsed_us > admitted_used { elapsed_us } else { admitted_used },
      )
      if force_one_chunk {
        let now_yield = @browser.now_ms()
        let slice_ms = now_yield - slice_start_ms
        total_work_ms.val = total_work_ms.val + slice_ms
        record_autosave_slice_timing(slice_ms, frame_dom_ms, now_yield)
        yield_from_frame_seq.val = current_frame_seq.val
        schedule_autosave_yield(step_slice)
        return
      }
    }
    let now_fin_check = @browser.now_ms()
    let slice_ms = now_fin_check - slice_start_ms
    // Finalization (hash fold + JSON snapshot) ALWAYS passes through `@formal_kernels.budgeted_slice_admit`
    // sharing the same frame_seq 8000 us foreground budget with DOM & prior save slices!
    if allow_yield && (done_in_slice > 0 || used_us > 0) {
      let fin_cap_us = if done_in_slice > 0 {
        AUTOSAVE_SLICE_BUDGET_US - 1200
      } else {
        AUTOSAVE_SLICE_BUDGET_US - 300
      }
      let (_, fin_admitted) = @formal_kernels.budgeted_slice_admit(
        used_us,
        est_finish_us.val,
        fin_cap_us,
      )
      let force_finish = !fin_admitted &&
        done_in_slice == 0 &&
        consecutive_denials.val >= 4
      if !fin_admitted && !force_finish {
        if done_in_slice == 0 {
          consecutive_denials.val = consecutive_denials.val + 1
          let next_est = est_finish_us.val * 3 / 4
          est_finish_us.val = if next_est < 250 { 250 } else { next_est }
        } else {
          consecutive_denials.val = 0
        }
        total_work_ms.val = total_work_ms.val + slice_ms
        record_autosave_slice_timing(slice_ms, frame_dom_ms, now_fin_check)
        yield_from_frame_seq.val = current_frame_seq.val
        schedule_autosave_yield(step_slice)
        return
      }
    }
    consecutive_denials.val = 0
    total_work_ms.val = total_work_ms.val + slice_ms
    finish_prep(cur, frame_dom_ms, slice_ms)
  }

  step_slice()
}

///|
fn save_active_world_async(
  silent? : Bool = false,
  force? : Bool = false,
  immediate? : Bool = false,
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
        idb_save_inflight.val = true
        prepare_world_save_request_budgeted(
          st,
          exp,
          immediate || !silent,
          fn(prep_res) {
            match prep_res {
              Err(err) => {
                idb_save_inflight.val = false
                pending_followup_autosave.val = false
                complete(Err(err))
              }
              Ok(prep) => {
                let req = prep.req
                let pre_save_fingerprint = prep.pre_save_fingerprint
                let _ = store.save_world(req, fn(res) {
                  idb_save_inflight.val = false
                  match res {
                    Ok(outcome) => {
                      let mut edited_during_save = prep.edited_during_prep
                      if engine_state.val is Some(cur) &&
                        cur.world_id == outcome.world_id {
                        committed_chunks_world_id.val = outcome.world_id
                        committed_chunks_rev.val = outcome.committed_rev
                        committed_voxel_edits_count.val = prep.voxel_edits
                        if prep.has_chunk_hashes {
                          for c = 0; c < 49; c = c + 1 {
                            committed_chunk_hashes[c] = prep.next_chunk_hashes[c]
                            if committed_chunk_gen[c] <
                              prep.snap_dirty_chunk_gen[c] {
                              committed_chunk_gen[c] = prep.snap_dirty_chunk_gen[c]
                            }
                          }
                        } else {
                          for c = 0; c < 49; c = c + 1 {
                            if committed_chunk_gen[c] <
                              prep.snap_dirty_chunk_gen[c] {
                              committed_chunk_gen[c] = prep.snap_dirty_chunk_gen[c]
                            }
                          }
                        }
                        observe_engine_voxel_activity(cur)
                        let voxels_untouched_since_prep = !prep.edited_during_prep &&
                          chunk_edit_epoch.val == prep.snap_edit_epoch &&
                          cur.player.blocks_broken == prep.snap_broken &&
                          cur.player.blocks_placed == prep.snap_placed &&
                          cur.world.dirty_count() == 0
                        if voxels_untouched_since_prep && prep.has_chunk_hashes {
                          for c = 0; c < 49; c = c + 1 {
                            cached_chunk_prefix_hashes[c] = prep.next_chunk_hashes[c]
                            cached_chunk_hash_gen[c] = prep.snap_dirty_chunk_gen[c]
                          }
                          store_cached_world_voxel_hash(
                            cur,
                            prep.voxel_hash,
                            true,
                          )
                        }
                        autosave_commits_count.val = autosave_commits_count.val + 1
                        if apply_committed_save_baseline(
                            cur,
                            outcome.committed_rev,
                            pre_save_fingerprint,
                          ) {
                          edited_during_save = true
                        }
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
                        if pending_followup_autosave.val ||
                          (silent && edited_during_save) {
                          pending_followup_autosave.val = false
                          if @browser.host_is_session_active() &&
                            (edited_during_save ||
                            active_world_has_unsaved_edits()) {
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
          },
        )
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
                    sync_committed_chunks_after_load(
                      st,
                      loaded.snapshot.meta.rev,
                    )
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
                committed_chunks_rev.val = -1
                committed_chunks_world_id.val = ""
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
      ignore(reset_nav_input_ownership())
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
    @menu_widgets.ResumeGameplay => {
      reconcile_settings_input_focus_from_dom()
      if is_overlay_hidden() && !@browser.host_is_playing() {
        @browser.host_enter_world(false)
      }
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
  let raw_list = @survival.recipes_for_station(station)
  // Deduplicate variants that produce the same display name (preferring a craftable variant)
  let list = []
  let name_to_idx : Map[String, Int] = Map([])
  for r in raw_list {
    let dname = r.output.display_name()
    let is_ready = match @survival.inspect_crafting_recipe(r.id, st.inv) {
      Some(ins) => ins.craftable
      None => false
    }
    match name_to_idx.get(dname) {
      None => {
        name_to_idx[dname] = list.length()
        list.push(r)
      }
      Some(existing_idx) =>
        if is_ready {
          let prev = list[existing_idx]
          let prev_ready = match
            @survival.inspect_crafting_recipe(prev.id, st.inv) {
            Some(ins) => ins.craftable
            None => false
          }
          if !prev_ready {
            list[existing_idx] = r
          }
        }
    }
  }
  let mut sel_in_list = false
  if st.selected_journal_recipe.length() > 0 {
    for r in list {
      if r.id == st.selected_journal_recipe {
        sel_in_list = true
        break
      }
    }
  }
  let sel_id = if sel_in_list {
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
  observe_engine_voxel_activity(st)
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
  let buf = StringBuilder(capacity=512)
  let (
    menu_mounted,
    transitions,
    modal_depth,
    bg_inert,
    active_focus,
    focused_settings,
    stale_ign,
    err_cnt,
    has_last_err,
  ) = match menu_ctrl.val {
    Some(ctrl) => {
      let m = ctrl.model()
      let rt = ctrl.runtime()
      (
        ctrl.is_mounted(),
        m.transition_count,
        m.modal_stack.length(),
        m.background_inert,
        m.active_focus_id.unwrap_or(""),
        m.focused_settings_input.unwrap_or(""),
        m.stale_completions_ignored,
        rt.command_errors().length(),
        rt.last_error() is Some(_),
      )
    }
    None => (false, 0, 0, false, "", "", 0, 0, false)
  }
  let (open_idb, schema_ver, db_rev) = match idb_store.val {
    Some(s) => (s.is_open(), s.schema_version(), s.current_db_revision().revision)
    None => (false, 0, 0)
  }
  let (wid, wname, wrev, whash, dirty_chunks) = match engine_state.val {
    Some(st) =>
      (
        st.world_id,
        st.world_name,
        st.save_rev,
        get_or_compute_world_voxel_hash(st).to_string(),
        count_dirty_save_chunks(st),
      )
    None => ("", "", 0, "", 0)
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
  buf.write_string(",\"focusedSettingsInput\":")
  write_json_str(buf, focused_settings)
  buf.write_string(",\"inputEpoch\":")
  buf.write_string(nav_input_epoch.val.to_string())
  buf.write_string(",\"lastSaveMs\":")
  buf.write_string(last_autosave_work_ms.val.to_string())
  buf.write_string(",\"dirtyChunkCount\":")
  buf.write_string(dirty_chunks.to_string())
  buf.write_string(",\"lastAutosaveDirtyChunks\":")
  buf.write_string(last_autosave_dirty_chunks.val.to_string())
  buf.write_string(",\"voxelHashCacheHits\":")
  buf.write_string(cached_voxel_hash_hits.val.to_string())
  buf.write_string(",\"voxelHashRecomputes\":")
  buf.write_string(cached_voxel_hash_recomputes.val.to_string())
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
  for jlid in jweb_listener_ids {
    @jweb.el_remove_event_listener(jlid)
  }
  jweb_listener_ids.clear()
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
  held_key_epochs.clear()
  nav_input_epoch.val = 1
  reset_voxel_hash_tracking()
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
  held_key_epochs.clear()
  nav_input_epoch.val = 1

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

  // 5. Track active DOM focus inside modals and settings inputs (`SCJ-012`, `SCJ-016`, `SC2-NAV-007`, `SC2-NAV-013`)
  track_listener(
    @browser.doc_on_focusin_handle(fn(el_id, tag) {
      if menu_ctrl.val is Some(ctrl) && ctrl.is_mounted() {
        let m = ctrl.model()
        if m.has_open_modal() && el_id.length() > 0 {
          if m.active_focus_id != Some(el_id) {
            ctrl.dispatch(@menu_widgets.SetActiveFocus(Some(el_id)))
          }
        } else if !m.has_open_modal() &&
          @browser.is_input_tag_name(tag) &&
          @browser.active_element_is_editable() {
          let sid = if el_id.length() > 0 { el_id } else { tag }
          if m.focused_settings_input != Some(sid) {
            ignore(reset_nav_input_ownership())
            ctrl.dispatch(@menu_widgets.SettingsFocusChanged(input_id=Some(sid)))
          }
        } else if m.focused_settings_input is Some(_) {
          ctrl.dispatch(@menu_widgets.SettingsFocusChanged(input_id=None))
        }
      }
    }),
  )
  // Document `focusout` listener re-checks `document.activeElement` after focus settles so
  // blurring an input or interacting with range/checkbox controls never leaves `focused_settings_input` stuck.
  let focusout_lid = @jweb.doc_add_event_listener("focusout", true, true, fn(
    _target,
    _raw,
  ) {
    reconcile_settings_input_focus_from_dom()
    @browser.win_queue_microtask(fn() {
      reconcile_settings_input_focus_from_dom()
    })
    false
  })
  if focusout_lid > 0 {
    jweb_listener_ids.push(focusout_lid)
  }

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
  // and right-click voxel metadata edit tracking (e.g., door toggle `set_meta`).
  match @browser.dom_get("gl-canvas") {
    Some(canvas) =>
      track_listener(
        @browser.el_on_mousedown_capture_handle(canvas, fn(button, shift) {
          if button == 2 && is_overlay_hidden() && !is_modal_open() {
            if engine_state.val is Some(st) {
              mark_player_neighborhood_voxel_touched(st)
            }
            if shift {
              if mc_place_explicit() > 0 {
                @browser.host_stream_all()
              }
              return true
            }
          }
          false
        }),
      )
    None => ()
  }

  // 8. Scoped window-capture key routing (`SCJ-011`..`SCJ-016`, `SCJ-018`, `SC2-NAV-007`, `SC2-NAV-008`)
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
      reconcile_settings_input_focus_from_dom()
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
            ignore(reset_nav_input_ownership())
          }
          dispatch_menu_msg(msg)
          (if prevent_default { 1 } else { 0 }) |
          (if stop_prop { 2 } else { 0 })
        }
        CloseContainerScreen => {
          ignore(reset_nav_input_ownership())
          @browser.host_close_screen()
          3
        }
        SwallowInScope(prevent_default~, stop_prop~) =>
          (if prevent_default { 1 } else { 0 }) |
          (if stop_prop { 2 } else { 0 })
        RouteGameplay => {
          if meta || alt {
            return 0
          }
          // Allow gameplay Ctrl+X/O/E paths without browser shortcut suppression (`SC2-NAV-008`),
          // while preserving normal browser Ctrl shortcuts (Ctrl+R/T/C/V/W/etc.).
          if ctrl_k && code != "KeyX" && code != "KeyO" && code != "KeyE" {
            return 0
          }
          if code == "KeyE" {
            ignore(reset_nav_input_ownership())
            return 0
          }
          let (next_held, accepted) = held_gameplay_keys.val.on_key_down(
            code, repeat,
          )
          held_gameplay_keys.val = next_held
          if accepted {
            held_key_epochs[code] = nav_input_epoch.val
          }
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
      let matches_epoch = held_key_epochs.get(code) == Some(nav_input_epoch.val)
      if held_key_epochs.contains(code) {
        held_key_epochs.remove(code)
      }
      held_gameplay_keys.val = held_gameplay_keys.val.on_key_up(code)
      if code == "KeyX" && matches_epoch {
        let _ = mc_keyboard_mine(false, false, false)
      }
    }),
  )
  track_listener(
    @browser.win_on_blur_handle(fn() {
      ignore(reset_nav_input_ownership())
      dispatch_menu_msg(@menu_widgets.SettingsFocusChanged(input_id=None))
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
        ignore(reset_nav_input_ownership())
        dispatch_menu_msg(@menu_widgets.SettingsFocusChanged(input_id=None))
        ignore(
          trigger_or_queue_hidden_autosave(
            engine_state.val is Some(_),
            @browser.host_is_session_active(),
            fn() { save_active_world_async(silent=true, immediate=true) },
          ),
        )
      } else {
        reconcile_settings_input_focus_from_dom()
        reconcile_now()
      }
    }),
  )
  let on_unload = fn() {
    ignore(reset_nav_input_ownership())
    ignore(
      trigger_or_queue_hidden_autosave(
        engine_state.val is Some(_),
        @browser.host_is_session_active(),
        fn() { save_active_world_async(silent=true, immediate=true) },
      ),
    )
  }
  track_listener(@browser.win_on_pagehide_handle(on_unload))
  track_listener(@browser.win_on_beforeunload_handle(on_unload))

  // Off-frame-loop periodic autosave (armed ONLY for active legacy v2 player session, `SCJ-010`, `SCJ-018`;
  // v3 worlds persist via OPFS/IDB chunk writes so legacy v2 15s IDB autosave must not allocate during v3 frames).
  autosave_interval_id.val = @browser.win_set_interval_handle(15000, fn() {
    let in_v3 = match engine_state.val {
      Some(st) => st.v3_mode_enabled
      None => false
    }
    if !in_v3 &&
      @browser.host_is_playing() &&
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
    ignore(reset_nav_input_ownership())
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
      ignore(reset_nav_input_ownership())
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
      reconcile_settings_input_focus_from_dom()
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
          Some(r) => {
            st.save_rev = r
            if r == 0 {
              committed_chunks_rev.val = -1
              committed_chunks_world_id.val = ""
            }
          }
          None => ()
        }
        observe_engine_voxel_activity(st)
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
  // Acknowledged iframe launcher exit (`SC2-NAV-013`):
  // Parent sends `{ type: "selunecraft:request-exit", requestId }` -> child `main.js`
  // validates parent/origin/requestId, awaits `requestLauncherExitAsync`, and replies
  // with explicit `outcome: "saved" | "clean" | "failed"` + committed `saveRev`.
  @browser.expose_async_bridge("requestLauncherExitAsync", fn(arg, resolve) {
    handle_launcher_exit_request(arg, fn(saved, rev, err_msg) {
      let outcome = if !saved {
        "failed"
      } else if rev > 0 {
        "saved"
      } else {
        "clean"
      }
      let buf = StringBuilder(capacity=192)
      buf.write_string("{\"type\":\"selunecraft:exit-ready\",\"outcome\":")
      write_json_str(buf, outcome)
      buf.write_string(",\"saved\":")
      buf.write_string(if saved { "true" } else { "false" })
      buf.write_string(",\"rev\":")
      buf.write_string(rev.to_string())
      buf.write_string(",\"saveRev\":")
      buf.write_string(rev.to_string())
      buf.write_string(",\"error\":")
      write_json_str(buf, err_msg)
      buf.write_char('}')
      resolve(buf.to_string())
    })
  })
}

///|
/// Handles an acknowledged launcher exit request (`{ type: "selunecraft:request-exit" }`):
/// resets navigation ownership epoch, awaits any in-flight save, flushes remaining
/// unsaved edits (when session is active), and invokes `on_done(saved, rev, error)`.
fn handle_launcher_exit_request(
  arg : String,
  on_done : (Bool, Int32, String) -> Unit,
) -> Unit {
  ignore(reset_nav_input_ownership())
  @browser.host_exit_pointer_lock()
  dispatch_menu_msg(@menu_widgets.SettingsFocusChanged(input_id=None))
  let mut discard = false
  if arg == "discard" || arg == "true" {
    discard = true
  } else if arg.length() > 0 {
    let parsed : Json? = try Some(@json.parse(arg)) catch { _ => None }
    match parsed {
      Some(Object(m)) => discard = parse_json_bool_field(m, "discard", false)
      _ => ()
    }
  }
  if discard {
    let cur_rev = match engine_state.val {
      Some(st) => st.save_rev
      None => 0
    }
    on_done(false, cur_rev, "discarded_by_user")
    return
  }
  let st = match engine_state.val {
    Some(s) => s
    None => {
      on_done(true, 0, "")
      return
    }
  }
  if !@browser.host_is_session_active() {
    // Passive preview session has zero user edits to commit; never create a passive save.
    on_done(true, st.save_rev, "")
    return
  }
  let flush_or_finish = fn() {
    if !active_world_has_unsaved_edits() && st.save_rev > 0 {
      on_done(true, st.save_rev, "")
      return
    }
    save_active_world_async(silent=true, force=false, immediate=true, on_done=fn(
      res,
    ) {
      match res {
        Ok(outcome) => on_done(true, outcome.committed_rev, "")
        Err(err) => on_done(false, st.save_rev, format_world_store_error(err))
      }
    })
  }
  if idb_save_inflight.val {
    idb_save_waiters.push(fn(res) {
      match res {
        Err(err) => on_done(false, st.save_rev, format_world_store_error(err))
        Ok(outcome) =>
          if active_world_has_unsaved_edits() {
            flush_or_finish()
          } else {
            on_done(true, outcome.committed_rev, "")
          }
      }
    })
    return
  }
  flush_or_finish()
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

///|
test "SC2-NAV-013: cached voxel hash avoids 602k recomputes on metadata edits and detects voxel changes" {
  reset_voxel_hash_tracking()
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  st.world_id = "w-cache-perf"
  st.world_name = "Cache Perf World"
  st.save_rev = 1
  // Drain initial mesh dirty_list to emulate live gameplay after initial frame uploads
  while st.world.pop_dirty_chunk() >= 0 {
    ()
  }
  assert_eq(st.world.dirty_count(), 0)
  let rec0 = cached_voxel_hash_recomputes.val
  let hit0 = cached_voxel_hash_hits.val

  // First call computes and caches the exact bit-for-bit engine_world_hash(st)
  let h0 = get_or_compute_world_voxel_hash(st)
  assert_eq(h0, engine_world_hash(st))
  assert_eq(cached_voxel_hash_recomputes.val, rec0 + 1)
  record_committed_baseline(st, 1)
  // record_committed_baseline should hit the cache (zero extra 602k recomputes!)
  assert_eq(cached_voxel_hash_recomputes.val, rec0 + 1)
  assert_true(cached_voxel_hash_hits.val > hit0)

  // Metadata-only edits (pose, time, inventory) MUST trigger zero voxel hash recomputes!
  let rec_before_meta = cached_voxel_hash_recomputes.val
  let hits_before_meta = cached_voxel_hash_hits.val
  st.player.x = st.player.x + 1.5
  assert_true(active_world_has_unsaved_edits())
  st.sky.tod = wrap_tod(st.sky.tod + 0.05)
  ignore(compute_engine_dirty_fingerprint(st))
  st.vitals.hunger = st.vitals.hunger - 1
  ignore(compute_engine_dirty_fingerprint(st))
  assert_eq(cached_voxel_hash_recomputes.val, rec_before_meta)
  assert_true(cached_voxel_hash_hits.val >= hits_before_meta + 3)

  // Real voxel edit (even after renderer drains dirty_list) MUST invalidate cache & match exact engine_world_hash!
  let bx = @math.floor(st.player.x).to_int()
  let bz = @math.floor(st.player.z).to_int()
  let _ = st.world.set_block(bx, 20, bz, @world.BLOCK_LANTERN)
  st.player.blocks_placed = st.player.blocks_placed + 1
  while st.world.pop_dirty_chunk() >= 0 {
    ()
  }
  let h1 = get_or_compute_world_voxel_hash(st)
  assert_eq(h1, engine_world_hash(st))
  assert_true(h1 != h0)
  assert_eq(cached_voxel_hash_recomputes.val, rec_before_meta + 1)
}

///|
test "SC2-NAV-013: metadata-only & dirty-chunk incremental autosave preserve SaveDeterminism and mid-save dirtiness" {
  reset_voxel_hash_tracking()
  let port = @idb.MockIndexedDbPort::new(client_id="tab-sc2-nav-013")
  let store_ref : Ref[WorldStoreIdb?] = { val: None }
  let _ = WorldStoreIdb::open_mock(port, fn(r) {
    match r {
      Ok(s) => store_ref.val = Some(s)
      Err(_) => abort("open_mock failed")
    }
  })
  let store = store_ref.val.unwrap()

  ignore(mc_new_world_with_journey(0, 77, 0, 0))
  let st = get_or_init_state()
  st.world_id = "w-inc-autosave"
  st.world_name = "Incremental Autosave"
  st.save_rev = 0
  while st.world.pop_dirty_chunk() >= 0 {
    ()
  }

  // Rev 1: initial save (full baseline)
  let p1 : Ref[PreparedWorldSave?] = { val: None }
  prepare_world_save_request_budgeted(st, 0, true, fn(r) {
    match r {
      Ok(p) => p1.val = Some(p)
      Err(_) => abort("prep rev 1 failed")
    }
  })
  let prep1 = p1.val.unwrap()
  assert_true(prep1.req.replace_all_chunks)
  assert_eq(prep1.req.meta.world_hash, engine_world_hash(st).to_string())
  let r1 : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = { val: None }
  let _ = store.save_world(prep1.req, fn(res) { r1.val = Some(res) })
  let out1 = r1.val.unwrap().unwrap()
  assert_eq(out1.committed_rev, 1)
  st.save_rev = 1
  committed_chunks_world_id.val = st.world_id
  committed_chunks_rev.val = 1
  committed_voxel_edits_count.val = prep1.voxel_edits
  for c = 0; c < 49; c = c + 1 {
    committed_chunk_hashes[c] = prep1.next_chunk_hashes[c]
    cached_chunk_prefix_hashes[c] = prep1.next_prefix_hashes[c]
    committed_chunk_gen[c] = prep1.snap_dirty_chunk_gen[c]
  }
  store_cached_world_voxel_hash(st, prep1.voxel_hash, true)
  assert_false(apply_committed_save_baseline(st, 1, prep1.pre_save_fingerprint))

  // Rev 2: metadata-only change (player moved) -> ZERO changed_chunks, ZERO voxel recomputes, replace_all_chunks=false!
  let rec_before_r2 = cached_voxel_hash_recomputes.val
  st.player.x = st.player.x + 2.0
  let p2 : Ref[PreparedWorldSave?] = { val: None }
  prepare_world_save_request_budgeted(st, 1, true, fn(r) {
    match r {
      Ok(p) => p2.val = Some(p)
      Err(_) => abort("prep rev 2 failed")
    }
  })
  let prep2 = p2.val.unwrap()
  assert_false(prep2.req.replace_all_chunks)
  assert_eq(prep2.req.changed_chunks.length(), 0)
  assert_eq(cached_voxel_hash_recomputes.val, rec_before_r2)
  assert_eq(prep2.req.meta.world_hash, engine_world_hash(st).to_string())
  let r2 : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = { val: None }
  let _ = store.save_world(prep2.req, fn(res) { r2.val = Some(res) })
  assert_eq(r2.val.unwrap().unwrap().committed_rev, 2)
  st.save_rev = 2
  assert_false(apply_committed_save_baseline(st, 2, prep2.pre_save_fingerprint))

  // Rev 3: single voxel edit in player's chunk -> ONLY 1 dirty chunk written, replace_all_chunks=false, SaveDeterminism exact!
  let bx = @math.floor(st.player.x).to_int()
  let bz = @math.floor(st.player.z).to_int()
  let _ = st.world.set_block(bx, 22, bz, @world.BLOCK_MARBLE)
  st.player.blocks_placed = st.player.blocks_placed + 1
  while st.world.pop_dirty_chunk() >= 0 {
    ()
  }
  let p3 : Ref[PreparedWorldSave?] = { val: None }
  prepare_world_save_request_budgeted(st, 2, true, fn(r) {
    match r {
      Ok(p) => p3.val = Some(p)
      Err(_) => abort("prep rev 3 failed")
    }
  })
  let prep3 = p3.val.unwrap()
  assert_false(prep3.req.replace_all_chunks)
  assert_eq(prep3.req.changed_chunks.length(), 1)
  let expected_hash_r3 = engine_world_hash(st)
  assert_eq(prep3.req.meta.world_hash, expected_hash_r3.to_string())
  let r3 : Ref[Result[WorldSaveOutcome, WorldStoreError]?] = { val: None }
  let _ = store.save_world(prep3.req, fn(res) { r3.val = Some(res) })
  assert_eq(r3.val.unwrap().unwrap().committed_rev, 3)

  // Verify SaveDeterminism: load rev 3 from IDB and check exact load hash == save hash!
  assert_eq(last_autosave_dirty_chunks.val, 1)
  assert_eq(last_autosave_clean_chunks_skipped.val, 48)
  assert_true(autosave_slice_count.val >= 2)
  let tel_json = mc_autosave_telemetry()
  assert_true(tel_json.contains("\"lastDirtyChunks\":1"))
  assert_true(tel_json.contains("\"lastCleanChunksSkipped\":48"))

  let loaded_ref : Ref[Result[WorldLoadOutcome, WorldStoreError]?] = { val: None }
  let _ = store.load_world("w-inc-autosave", fn(res) { loaded_ref.val = Some(res) })
  let loaded = loaded_ref.val.unwrap().unwrap()
  assert_eq(loaded.snapshot.meta.rev, 3)
  assert_eq(loaded.snapshot.meta.world_hash, expected_hash_r3.to_string())
  assert_eq(apply_world_snapshot_to_engine(loaded.snapshot), Ok(expected_hash_r3))
}

///|
test "SC2-NAV-007/013: nav_reset_epoch clears held input and launcher exit replies cleanly" {
  ignore(mc_new_world_with_journey(0, 42, 0, 0))
  let st = get_or_init_state()
  st.player.pitch = 9.0 // out-of-bounds pitch should be clamped by nav_reset_epoch
  let ep0 = nav_input_epoch.val
  let (next_held, _) = held_gameplay_keys.val.on_key_down("KeyX", false)
  held_gameplay_keys.val = next_held
  held_key_epochs["KeyX"] = ep0
  let ep1 = reset_nav_input_ownership()
  assert_true(ep1 > ep0)
  assert_eq(nav_input_epoch.val, ep1)
  assert_false(held_key_epochs.contains("KeyX"))
  assert_true(st.player.pitch <= 1.54 && st.player.pitch >= -1.54)

  // Launcher exit with discard=true reports saved=false and advances epoch
  let exit_saved : Ref[Bool] = { val: true }
  let exit_err : Ref[String] = { val: "" }
  handle_launcher_exit_request("{\"discard\":true}", fn(saved, _rev, err) {
    exit_saved.val = saved
    exit_err.val = err
  })
  assert_false(exit_saved.val)
  assert_eq(exit_err.val, "discarded_by_user")
  assert_true(nav_input_epoch.val > ep1)

  // Launcher exit on passive preview (non-browser host_is_session_active == false) reports saved=true cleanly
  let passive_saved : Ref[Bool] = { val: false }
  handle_launcher_exit_request("", fn(saved, _rev, _err) {
    passive_saved.val = saved
  })
  assert_true(passive_saved.val)
}
