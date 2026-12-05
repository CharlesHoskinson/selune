///|
/// Live production integration tests for SelûneCraft v3 bridge/save wiring:
/// - SC3-C-007: full-precision `tod` save/reload across midnight (`0.7498 -> 0.75+`)
/// - SC3-C-015/C-016: live `day_length_s` persistence, invalid-save fallback with diagnostic, and `mc_set_day_length`
/// - Live v3 exports: `mc_v3_stream_step`, `mc_v3_generate_chunk_digest`, `mc_v3_packed_mesh_bytes`,
///   `mc_v3_forge_place_and_step`, and `mc_v3_conduit_toggle`.

///|
test "SC3-H5: live save/load preserves sub-millisecond tod across midnight and persists day_length_s" {
  let _ = mc_new_world(0, 9101, 0, 0)
  let st = get_or_init_state()
  st.sky.tod = 0.7498
  st.sky.lunar_phase = 0

  // Save and reload: tod MUST stay < 0.75 (no 3-decimal rounding to 0.75 that skips midnight!)
  let saved = mc_save()
  assert_true(mc_load(saved) != 0)
  let reloaded = get_or_init_state()
  assert_true(reloaded.sky.tod < 0.75)
  assert_true((reloaded.sky.tod - 0.7498).abs() < 1.0e-9)
  assert_eq(reloaded.sky.lunar_phase, 0)

  // Step 8 x 50 ms (= 0.4 s -> +0.0003333 tod -> 0.7501333) crosses midnight and advances phase to 1
  for _ in 0..<8 {
    let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  }
  assert_eq(reloaded.sky.lunar_phase, 1)

  // Valid live edit updates day_length_s; invalid live edit keeps 1800 untouched
  let ok_res = mc_set_day_length(1800)
  assert_true(ok_res.contains("\"ok\":true"))
  assert_eq(reloaded.sky.day_length_s, 1800)
  let bad_res = mc_set_day_length(0)
  assert_true(bad_res.contains("\"ok\":false"))
  assert_eq(reloaded.sky.day_length_s, 1800)

  // Save/reload persists day_length_s = 1800 cleanly
  let saved_1800 = mc_save()
  assert_true(saved_1800.contains("\"day_length_s\":1800"))
  assert_true(mc_load(saved_1800) != 0)
  let after_1800 = get_or_init_state()
  assert_eq(after_1800.sky.day_length_s, 1800)
  assert_eq(after_1800.last_day_length_error, "")

  // Corrupted stored day_length_s ("abc") falls back to default 1200 with a diagnostic
  let bad_saved = saved_1800.replace(
    old="\"day_length_s\":1800",
    new="\"day_length_s\":\"abc\"",
  )
  assert_true(bad_saved.contains("\"day_length_s\":\"abc\""))
  assert_true(mc_load(bad_saved) != 0)
  let after_bad = get_or_init_state()
  assert_eq(after_bad.sky.day_length_s, DEFAULT_DAY_LENGTH_S)
  assert_true(after_bad.last_day_length_error.length() > 0)
  assert_true(after_bad.hud_message.length() > 0)
}

///|
test "SC3-V3-LIVE: exported v3 bridge streamer, digest, packed mesh, forge, and conduit smoke" {
  let _ = mc_new_world(0, 9102, 1, 0)
  let stream_json = mc_v3_stream_step(16.0, -32.0)
  assert_true(stream_json.contains("\"resident\":"))
  assert_true(stream_json.contains("\"cached\":"))
  let st = get_or_init_state()
  assert_true(st.v3_streamer.resident_count() > 0)

  let d1 = mc_v3_generate_chunk_digest(-1, 2)
  let d2 = mc_v3_generate_chunk_digest(-1, 2)
  assert_eq(d1.length(), 64)
  assert_eq(d1, d2)

  let packed = mc_v3_packed_mesh_bytes(0, 0, 4)
  assert_eq(packed.length() % 8, 0)

  let forge_json = mc_v3_forge_place_and_step(56, 20, 56, 250)
  assert_true(forge_json.contains("\"count\":1"))

  let conduit_json = mc_v3_conduit_toggle(56, 20, 57)
  assert_true(conduit_json.contains("\"settled\":true"))

  // RC2 live v3 unlimited world across negative & beyond-7x7 coordinates + PortalGraph + pending guard
  let mode_json = mc_v3_enable_mode(true)
  assert_true(mode_json.contains("\"v3Mode\":true"))
  let moved_neg = mc_v3_move_to_chunk(-10, 10)
  assert_true(moved_neg.contains("\"cx\":-10"))
  assert_true(moved_neg.contains("\"cz\":10"))
  assert_true(moved_neg.contains("\"pending\":false"))
  assert_true(!mc_v3_is_pending(-10, 10))
  // A far unstreamed chunk is pending (SC3-A-017)
  assert_true(mc_v3_is_pending(100, -100))
  assert_true(mc_v3_pending_move_guard(1608.0, -1592.0))
  let vis_json = mc_v3_visible_subchunks(-10, 4, 10)
  assert_true(vis_json.contains("\"visibleCount\":"))
  assert_true(vis_json.contains("\"portalGraphNodes\":"))
  let canon = mc_v3_chunk_canonical_bytes(-10, 10)
  assert_true(canon.length() > 0)

  // Progressive queue drain: repeated mc_v3_stream_step advances loaded count without dropping loads
  let loaded_before = st.v3_streamer.loaded_count()
  let pending_before = st.v3_streamer.pending_load_count()
  let _ = mc_v3_stream_step(-152.0, 168.0)
  let _ = mc_v3_stream_step(-152.0, 168.0)
  assert_true(st.v3_streamer.loaded_count() > loaded_before)
  assert_true(st.v3_streamer.pending_load_count() < pending_before)

  // Steady-state frame allocation tracker stays clean across live mc_step ticks
  let _ = mc_step(0.05, 0.0, 0.0, 0.0, 0.0, 0.0, false, false, 0.0, 0)
  assert_true(st.v3_alloc_tracker.is_clean())
  assert_true(st.v3_alloc_tracker.checked_frames() > 0)
}
