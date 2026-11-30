///|
/// Whitebox tests for the Cell 04 anti-churn OST director (`src/audio_kernel/ost_state.mbt`).
/// Verifies SC2-OST-001..007 contracts and live wiring of `@formal_kernels`:
/// - `ost_switch_allowed` (20 s standard / 8 s urgent dwell, 6 s confirm, rolling 60 s caps)
/// - `ost_single_flight` (100 ms ticks return NoChange, commit-only `last_switch_at_ms`, stale rejection)
/// - `wrap_ost_track_index` & `step_ost_track_index`
/// - `equal_power_mix_envelope` (`ost_equal_power_weights`)
/// - `lufs_trim_delta` (`ost_lufs_to_trim_gain`)
/// - `sky_light <= 4` cave classification (never `player_y < 18.0`)

///|
fn ost_approx_eq(a : Double, b : Double, eps~ : Double = 1.0e-5) -> Bool {
  (a - b).abs() <= eps
}

///|
test "OST anti-churn constants satisfy strict dwell > crossfade invariants" {
  assert_eq(OST_DWELL_STANDARD_MS, 20000.0)
  assert_eq(OST_DWELL_URGENT_MS, 8000.0)
  assert_eq(OST_CONFIRM_MS, 6000.0)
  assert_eq(OST_DEFAULT_CROSSFADE_SEC, 4.0)
  assert_eq(OST_CHURN_WINDOW_MS, 60000.0)
  assert_eq(OST_CHURN_MAX_ADAPTIVE_60S, 3)
  assert_eq(OST_CHURN_MAX_BIOME_60S, 2)
  assert_eq(OST_CAVE_MAX_SKY_LIGHT, 4)
  assert_true(OST_DWELL_STANDARD_MS > OST_DEFAULT_CROSSFADE_SEC * 1000.0)
  assert_true(OST_DWELL_URGENT_MS > OST_DEFAULT_CROSSFADE_SEC * 1000.0)
}

///|
test "SC2-OST-001: cave classification uses sky_light <= 4 and never player_y < 18" {
  let ost = OstPlaylistState::new()

  // Sunlit Starlight Canyon well below y=18 MUST NOT classify as cave
  let low_sunlit_canyon : OstAdaptiveContext = {
    ..OstAdaptiveContext::default(),
    player_y: 12.0,
    sky_light: 15,
    biome: "Starlight Canyon",
  }
  assert_eq(
    ost.select_adaptive_track(low_sunlit_canyon).track_id,
    "ost_04_starlight_canyon",
  )
  assert_false(is_ost_cave_context(15))

  // Sunlit Moonmeadow at y=8 MUST stay Moonmeadow
  let low_sunlit_meadow : OstAdaptiveContext = {
    ..OstAdaptiveContext::default(),
    player_y: 8.0,
    sky_light: 14,
    biome: "Moonmeadow",
  }
  assert_eq(
    ost.select_adaptive_track(low_sunlit_meadow).track_id,
    "ost_02_sunlit_moonmeadow",
  )

  // Missing sky light (< 0) MUST NOT select cave
  let missing_light : OstAdaptiveContext = {
    ..OstAdaptiveContext::default(),
    player_y: 10.0,
    sky_light: -1,
    biome: "Starlight Canyon",
  }
  assert_false(is_ost_cave_context(-1))
  assert_eq(
    ost.select_adaptive_track(missing_light).track_id,
    "ost_04_starlight_canyon",
  )

  // sky_light == 5 is above threshold 4 -> NOT cave
  assert_false(is_ost_cave_context(5))
  assert_eq(
    ost.select_adaptive_track({
      ..OstAdaptiveContext::default(),
      player_y: 14.0,
      sky_light: 5,
      biome: "Silverpine Highlands",
    }).track_id,
    "ost_03_silverpine_highlands",
  )

  // Verified roofed cave (sky_light <= 4) selects caverns regardless of high player_y
  assert_true(is_ost_cave_context(4))
  assert_true(is_ost_cave_context(0))
  assert_eq(
    ost.select_adaptive_track({
      ..OstAdaptiveContext::default(),
      player_y: 36.0,
      sky_light: 4,
      biome: "Silverpine Highlands",
    }).track_id,
    "ost_05_caverns_of_liquid_starlight",
  )
  assert_eq(
    ost.select_adaptive_track({
      ..OstAdaptiveContext::default(),
      player_y: 15.0,
      sky_light: 0,
    }).track_id,
    "ost_05_caverns_of_liquid_starlight",
  )

  // Defense-in-depth: stale moonbit_ost_track cave hint with sky_light=15 is rejected
  ost.mark_all_tracks_rendered()
  ost.mark_track_started("ost_02_sunlit_moonmeadow", now_ms=Some(0.0))
  let bogus_cave_hint : OstAdaptiveContext = {
    ..OstAdaptiveContext::default(),
    player_y: 12.0,
    sky_light: 15,
    biome: "Starlight Canyon",
    moonbit_ost_track: Some("ost_05_caverns_of_liquid_starlight"),
  }
  assert_eq(ost.update(bogus_cave_hint, 20000.0), NoChange)
  assert_eq(ost.switch_pending_id, Some("ost_04_starlight_canyon"))
}

///|
test "SC2-OST-003: no !has_switched bypass; initial seed distinct from first 20s adaptive replacement" {
  let ost = OstPlaylistState::new()
  ost.mark_all_tracks_rendered()
  ost.seed_initial_track("ost_02_sunlit_moonmeadow")
  assert_true(ost.initial_seeded)
  assert_false(ost.has_switched)
  assert_eq(ost.adaptive_switches_in_60s(0.0), 0)

  // Initial seed playback issues single-flight attempt 1
  let meadow = OstAdaptiveContext::default()
  match ost.update(meadow, 1000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_02_sunlit_moonmeadow")
    _ => abort("expected initial PlayOstTrack")
  }
  assert_eq(ost.pending_attempt_id, 1)
  assert_eq(ost.issued_start_attempt_id, 1)
  // last_switch_at_ms MUST NOT update until mark_track_started commits
  assert_eq(ost.last_switch_at_ms, 0.0)

  // Commit initial start at 1500 ms
  ost.mark_track_started(
    "ost_02_sunlit_moonmeadow",
    attempt_id=1,
    now_ms=Some(1500.0),
  )
  assert_eq(ost.last_switch_at_ms, 1500.0)
  assert_eq(ost.pending_attempt_id, 0)
  assert_eq(ost.adaptive_switch_count, 0)
  assert_false(ost.has_switched)

  // First adaptive replacement (Moonmeadow -> Silverpine Highlands) MUST NOT bypass 20s dwell
  let highlands = {
    ..OstAdaptiveContext::default(),
    biome: "Silverpine Highlands",
  }
  assert_eq(ost.update(highlands, 2000.0), NoChange)
  assert_eq(ost.update(highlands, 2100.0), NoChange) // old !has_switched snapped here
  assert_eq(ost.update(highlands, 8000.0), NoChange) // confirm=6000ms, dwell=6500ms < 20000ms
  assert_eq(ost.update(highlands, 21499.0), NoChange) // dwell=19999ms < 20000ms
  assert_eq(ost.current_track_id, "ost_02_sunlit_moonmeadow")

  // At 21500 ms (dwell = 20000 ms >= 20000 ms, confirm = 19500 ms >= 6000 ms): switch allowed
  let sw = ost.update(highlands, 21500.0)
  match sw {
    PlayOstTrack(track_id~, crossfade_sec~, ..) => {
      assert_eq(track_id, "ost_03_silverpine_highlands")
      assert_eq(crossfade_sec, 4.0)
    }
    _ => abort("expected PlayOstTrack after 20s dwell and 6s confirmation")
  }
  // Still uncommitted until mark_track_started
  assert_eq(ost.last_switch_at_ms, 1500.0)
  assert_eq(ost.pending_attempt_id, 2)
  assert_eq(ost.adaptive_switch_count, 0)

  ost.mark_track_started(
    "ost_03_silverpine_highlands",
    attempt_id=2,
    now_ms=Some(21900.0),
  )
  assert_eq(ost.last_switch_at_ms, 21900.0)
  assert_eq(ost.fade_end_ms, 25900.0)
  assert_true(ost.has_switched)
  assert_eq(ost.adaptive_switch_count, 1)
  assert_eq(ost.adaptive_switches_in_60s(21900.0), 1)
  assert_eq(ost.biome_switches_in_60s(21900.0), 1)
}

///|
test "SC2-OST-003/004: 6s confirmation reset on candidate or urgency change, 8s urgent dwell, and fade guard" {
  let ost = OstPlaylistState::new()
  ost.mark_all_tracks_rendered()
  ost.mark_track_started("ost_02_sunlit_moonmeadow", now_ms=Some(0.0))

  // Candidate arrives at 18000 ms: at 20000 ms dwell is met, but confirm is only 2000 ms < 6000 ms
  let canyon = { ..OstAdaptiveContext::default(), biome: "Starlight Canyon", }
  let highlands = {
    ..OstAdaptiveContext::default(),
    biome: "Silverpine Highlands",
  }
  assert_eq(ost.update(canyon, 18000.0), NoChange)
  assert_eq(ost.update(canyon, 20000.0), NoChange)
  assert_eq(ost.update(canyon, 23999.0), NoChange)

  // Candidate changes to highlands at 23999 -> resets 6s confirmation timer
  assert_eq(ost.update(highlands, 24000.0), NoChange)
  assert_eq(ost.switch_pending_id, Some("ost_03_silverpine_highlands"))
  assert_eq(ost.update(highlands, 29999.0), NoChange)

  // Switching candidate back to canyon resets again
  assert_eq(ost.update(canyon, 30000.0), NoChange)
  assert_eq(ost.update(canyon, 35999.0), NoChange)
  match ost.update(canyon, 36000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_04_starlight_canyon")
    _ => abort("expected canyon switch after full 6s continuous confirmation")
  }
  ost.mark_track_started(
    "ost_04_starlight_canyon",
    attempt_id=ost.pending_attempt_id,
    now_ms=Some(36000.0),
  )
  // Active 4.0s fade runs [36000, 40000)
  assert_true(ost.is_fade_active(36000.0))
  assert_true(ost.is_fade_active(39999.0))
  assert_false(ost.is_fade_active(40000.0))

  // Urgent switch requires >= 8s dwell AND >= 6s confirm
  let threat : OstAdaptiveContext = {
    ..OstAdaptiveContext::default(),
    is_night: true,
    tod: Some(0.75),
    nearby_hostile: true,
  }
  assert_eq(ost.update(threat, 37000.0), NoChange) // starts urgent confirm at 37000
  assert_eq(ost.update(threat, 43000.0), NoChange) // confirm=6000, dwell=7000 < 8000
  assert_eq(ost.update(threat, 43999.0), NoChange) // dwell=7999 < 8000
  match ost.update(threat, 44000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, OST_URGENT_TRACK_ID)
    _ => abort("expected urgent switch at 8000ms dwell and 7000ms confirm")
  }
  ost.mark_track_started(
    OST_URGENT_TRACK_ID,
    attempt_id=ost.pending_attempt_id,
    now_ms=Some(44000.0),
  )

  // Active fade guard blocks switch even when dwell >= 20s and confirm >= 6s
  ost.fade_end_ms = 80000.0
  assert_eq(ost.update(highlands, 65000.0), NoChange)
  assert_eq(ost.update(highlands, 79999.0), NoChange)
  match ost.update(highlands, 80000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_03_silverpine_highlands")
    _ => abort("expected switch once active fade completes at fade_end_ms")
  }
}

///|
test "SC2-OST-004: urgency change resets confirmation timer even on same track" {
  let ost = OstPlaylistState::new()
  ost.mark_all_tracks_rendered()
  ost.mark_track_started("ost_02_sunlit_moonmeadow", now_ms=Some(0.0))

  // Start pending non-urgent candidate at t=20000
  let highlands = {
    ..OstAdaptiveContext::default(),
    biome: "Silverpine Highlands",
  }
  assert_eq(ost.update(highlands, 20000.0), NoChange)
  assert_eq(ost.switch_pending_since_ms, 20000.0)
  assert_false(ost.switch_pending_urgent)

  // Simulate urgency flip on same pending id (e.g. non-urgent -> urgent)
  ost.switch_pending_id = Some(OST_URGENT_TRACK_ID)
  ost.switch_pending_urgent = false
  ost.switch_pending_since_ms = 20000.0
  let threat : OstAdaptiveContext = {
    ..OstAdaptiveContext::default(),
    is_night: true,
    tod: Some(0.75),
    nearby_hostile: true,
  }
  // At 26000 ms, urgency changed (false -> true) so confirmation MUST reset to 26000 ms
  assert_eq(ost.update(threat, 26000.0), NoChange)
  assert_eq(ost.switch_pending_since_ms, 26000.0)
  assert_true(ost.switch_pending_urgent)
  assert_eq(ost.update(threat, 31999.0), NoChange)
  match ost.update(threat, 32000.0) {
    PlayOstTrack(track_id~, ..) => assert_eq(track_id, OST_URGENT_TRACK_ID)
    _ => abort("expected urgent switch 6s after urgency reset")
  }
}

///|
test "SC2-OST-004: rolling 60s churn cap (<=2 non-urgent biome, <=3 adaptive) and separate manual tracking" {
  let ost = OstPlaylistState::new()
  ost.mark_all_tracks_rendered()
  ost.mark_track_started("ost_02_sunlit_moonmeadow", now_ms=Some(0.0))

  let meadow = OstAdaptiveContext::default()
  let highlands = {
    ..OstAdaptiveContext::default(),
    biome: "Silverpine Highlands",
  }
  let canyon = { ..OstAdaptiveContext::default(), biome: "Starlight Canyon", }
  let threat : OstAdaptiveContext = {
    ..OstAdaptiveContext::default(),
    is_night: true,
    tod: Some(0.75),
    nearby_hostile: true,
  }
  let craft = { ..OstAdaptiveContext::default(), open_screen: "crafting", }

  // Biome switch #1 at t=20000 (Moonmeadow -> Highlands)
  assert_eq(ost.update(highlands, 14000.0), NoChange)
  match ost.update(highlands, 20000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_03_silverpine_highlands")
    _ => abort("expected biome switch #1")
  }
  ost.mark_track_started(
    "ost_03_silverpine_highlands",
    attempt_id=ost.pending_attempt_id,
    now_ms=Some(20000.0),
  )
  assert_eq(ost.adaptive_switches_in_60s(20000.0), 1)
  assert_eq(ost.biome_switches_in_60s(20000.0), 1)

  // Biome switch #2 at t=40000 (Highlands -> Canyon)
  assert_eq(ost.update(canyon, 34000.0), NoChange)
  match ost.update(canyon, 40000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_04_starlight_canyon")
    _ => abort("expected biome switch #2")
  }
  ost.mark_track_started(
    "ost_04_starlight_canyon",
    attempt_id=ost.pending_attempt_id,
    now_ms=Some(40000.0),
  )
  assert_eq(ost.adaptive_switches_in_60s(40000.0), 2)
  assert_eq(ost.biome_switches_in_60s(40000.0), 2)

  // Biome switch #3 at t=60000 (Canyon -> Moonmeadow) MUST BE BLOCKED (biome_in_60s == 2)
  assert_eq(ost.update(meadow, 54000.0), NoChange)
  assert_eq(ost.update(meadow, 60000.0), NoChange)
  assert_eq(ost.update(meadow, 65000.0), NoChange)
  assert_eq(ost.current_track_id, "ost_04_starlight_canyon")

  // Adaptive switch #3 (urgent threat) IS ALLOWED at t=72000 (adaptive=2 < 3, urgent bypasses biome cap)
  assert_eq(ost.update(threat, 66000.0), NoChange)
  match ost.update(threat, 72000.0) {
    PlayOstTrack(track_id~, ..) => assert_eq(track_id, OST_URGENT_TRACK_ID)
    _ => abort("expected 3rd adaptive switch (urgent)")
  }
  ost.mark_track_started(
    OST_URGENT_TRACK_ID,
    attempt_id=ost.pending_attempt_id,
    now_ms=Some(72000.0),
  )
  assert_eq(ost.adaptive_switches_in_60s(72000.0), 3)

  // Adaptive switch #4 (crafting) at t=79999 MUST BE BLOCKED (adaptive_in_60s == 3)
  // Wait: dwell from 72000 to 79999 is 7999, so test at 92000 would expire 20000;
  // check with urgent-to-standard after 80000 expiry on a fresh state below AND check cap at t=79999 with urgent.
  let ost2 = OstPlaylistState::new()
  ost2.mark_all_tracks_rendered()
  ost2.mark_track_started("ost_02_sunlit_moonmeadow", now_ms=Some(0.0))
  // 3 rapid adaptive switches: urgent at 8000, craft at 28000, urgent at 36000
  assert_eq(ost2.update(threat, 2000.0), NoChange)
  match ost2.update(threat, 8000.0) {
    PlayOstTrack(..) => ()
    _ => abort("expected adaptive #1")
  }
  ost2.mark_track_started(
    OST_URGENT_TRACK_ID,
    attempt_id=ost2.pending_attempt_id,
    now_ms=Some(8000.0),
  )
  assert_eq(ost2.update(craft, 22000.0), NoChange)
  match ost2.update(craft, 28000.0) {
    PlayOstTrack(..) => ()
    _ => abort("expected adaptive #2")
  }
  ost2.mark_track_started(
    "ost_06_hands_of_silverfire",
    attempt_id=ost2.pending_attempt_id,
    now_ms=Some(28000.0),
  )
  assert_eq(ost2.update(threat, 30000.0), NoChange)
  match ost2.update(threat, 36000.0) {
    PlayOstTrack(..) => ()
    _ => abort("expected adaptive #3")
  }
  ost2.mark_track_started(
    OST_URGENT_TRACK_ID,
    attempt_id=ost2.pending_attempt_id,
    now_ms=Some(36000.0),
  )
  assert_eq(ost2.adaptive_switches_in_60s(36000.0), 3)

  // 4th adaptive switch at t=56000 (dwell=20s, confirm=6s) MUST BE BLOCKED until t=68000 (8000+60000)
  assert_eq(ost2.update(craft, 50000.0), NoChange)
  assert_eq(ost2.update(craft, 56000.0), NoChange)
  assert_eq(ost2.update(craft, 67999.0), NoChange)
  assert_eq(ost2.current_track_id, OST_URGENT_TRACK_ID)
  match ost2.update(craft, 68000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_06_hands_of_silverfire")
    _ => abort("expected 4th switch once 1st switch aged out of 60s window")
  }

  // Manual album selection is tracked separately and NEVER consumes adaptive 60s budget
  let ost3 = OstPlaylistState::new()
  ost3.mark_all_tracks_rendered()
  for i = 0; i < 5; i = i + 1 {
    let (_, _) = ost3.select_track_by_index(i, preview=false)
    ost3.mark_track_started(
      ost3.current_track_id,
      attempt_id=ost3.pending_attempt_id,
      now_ms=Some((i * 1000).to_double()),
    )
  }
  assert_eq(ost3.manual_switch_count, 5)
  assert_eq(ost3.adaptive_switch_count, 0)
  assert_eq(ost3.adaptive_switches_in_60s(5000.0), 0)
  assert_eq(ost3.biome_switches_in_60s(5000.0), 0)
}

///|
test "SC2-OST-005: single-flight 100ms ticks return NoChange, reject stale commits, and preserve old deck on fail" {
  let ost = OstPlaylistState::new()
  ost.mark_all_tracks_rendered()
  let meadow = OstAdaptiveContext::default()

  // Initial play emits once
  match ost.update(meadow, 1000.0) {
    PlayOstTrack(track_id~, crossfade_sec~, ..) => {
      assert_eq(track_id, "ost_02_sunlit_moonmeadow")
      assert_eq(crossfade_sec, 4.0)
    }
    _ => abort("expected initial PlayOstTrack")
  }
  assert_eq(ost.pending_attempt_id, 1)
  assert_eq(ost.issued_start_attempt_id, 1)

  // Ten 100ms ticks while loading MUST ALL return NoChange (never re-emit PlayOstTrack(..., 2.0))
  for tick = 1; tick <= 10; tick = tick + 1 {
    assert_eq(ost.update(meadow, 1000.0 + (tick * 100).to_double()), NoChange)
    assert_eq(ost.pending_attempt_id, 1)
    assert_eq(ost.issued_start_attempt_id, 1)
  }

  // Commit attempt 1
  ost.mark_track_started(
    "ost_02_sunlit_moonmeadow",
    attempt_id=1,
    now_ms=Some(2000.0),
  )
  assert_eq(ost.active_playing_id, Some("ost_02_sunlit_moonmeadow"))
  assert_eq(ost.last_switch_at_ms, 2000.0)
  assert_eq(ost.pending_attempt_id, 0)

  // Trigger adaptive switch to Starlight Canyon at t=22000
  let canyon = { ..OstAdaptiveContext::default(), biome: "Starlight Canyon", }
  assert_eq(ost.update(canyon, 16000.0), NoChange)
  match ost.update(canyon, 22000.0) {
    PlayOstTrack(track_id~, crossfade_sec~, ..) => {
      assert_eq(track_id, "ost_04_starlight_canyon")
      assert_eq(crossfade_sec, 4.0)
    }
    _ => abort("expected single-flight adaptive switch")
  }
  assert_eq(ost.pending_attempt_id, 2)
  assert_eq(ost.issued_start_attempt_id, 2)
  assert_eq(ost.active_playing_id, Some("ost_02_sunlit_moonmeadow"))
  assert_eq(ost.last_switch_at_ms, 2000.0)

  // 100ms ticks during network delay MUST return NoChange and keep outgoing deck alive
  for tick = 1; tick <= 10; tick = tick + 1 {
    assert_eq(ost.update(canyon, 22000.0 + (tick * 100).to_double()), NoChange)
    assert_eq(ost.pending_attempt_id, 2)
    assert_eq(ost.issued_start_attempt_id, 2)
    assert_eq(ost.active_playing_id, Some("ost_02_sunlit_moonmeadow"))
    assert_eq(ost.last_switch_at_ms, 2000.0)
  }

  // Stale attempt_id=1 commit MUST be rejected
  ost.mark_track_started(
    "ost_04_starlight_canyon",
    attempt_id=1,
    now_ms=Some(23500.0),
  )
  assert_eq(ost.pending_attempt_id, 2)
  assert_eq(ost.active_playing_id, Some("ost_02_sunlit_moonmeadow"))
  assert_eq(ost.last_switch_at_ms, 2000.0)

  // Legacy 1-arg stale track commit MUST ALSO be rejected
  ost.mark_track_started("ost_02_sunlit_moonmeadow")
  assert_eq(ost.pending_attempt_id, 2)
  assert_eq(ost.last_switch_at_ms, 2000.0)

  // Failed attempt 2 preserves still-active outgoing deck and leaves last_switch_at_ms unchanged
  ost.mark_track_failed(attempt_id=2)
  assert_eq(ost.pending_attempt_id, 0)
  assert_eq(ost.active_playing_id, Some("ost_02_sunlit_moonmeadow"))
  assert_eq(ost.current_track_id, "ost_02_sunlit_moonmeadow")
  assert_eq(ost.last_switch_at_ms, 2000.0)
  assert_eq(ost.adaptive_switch_count, 0)

  // Late commit for cancelled attempt 2 after failure MUST be rejected
  ost.mark_track_started(
    "ost_04_starlight_canyon",
    attempt_id=2,
    now_ms=Some(24000.0),
  )
  assert_eq(ost.active_playing_id, Some("ost_02_sunlit_moonmeadow"))
  assert_eq(ost.last_switch_at_ms, 2000.0)
}

///|
test "Proved kernels: wrap_ost_track_index, step_ost_track_index, equal_power_mix_envelope, lufs_trim_delta" {
  // wrap_ost_track_index & step_ost_track_index live navigation parity
  let ost = OstPlaylistState::new()
  ost.mark_all_tracks_rendered()
  for idx = 0; idx < 10; idx = idx + 1 {
    let (m, _) = ost.select_track_by_index(idx)
    assert_eq(
      m.unwrap().track_number,
      @formal_kernels.wrap_ost_track_index(idx) + 1,
    )
    let (fwd, _) = ost.step_track(delta=1)
    assert_eq(
      fwd.unwrap().track_number,
      @formal_kernels.step_ost_track_index(idx, 1) + 1,
    )
    let (_, _) = ost.select_track_by_index(idx)
    let (bwd, _) = ost.step_track(delta=-1)
    assert_eq(
      bwd.unwrap().track_number,
      @formal_kernels.step_ost_track_index(idx, -1) + 1,
    )
  }

  // Large positive/negative delta wrapping via wrap_ost_track_index
  let (_, _) = ost.select_track_by_index(1)
  let (big_neg, _) = ost.step_track(delta=-12)
  assert_eq(big_neg.unwrap().track_number, 10)
  let (big_pos, _) = ost.step_track(delta=23)
  assert_eq(big_pos.unwrap().track_number, 3)

  // equal_power_mix_envelope via ost_equal_power_weights
  let (out0, in0) = ost_equal_power_weights(0.0)
  assert_true(ost_approx_eq(out0, 1.0))
  assert_true(ost_approx_eq(in0, 0.0))

  let (out1, in1) = ost_equal_power_weights(1.0)
  assert_true(ost_approx_eq(out1, 0.0))
  assert_true(in1 >= 0.99 && in1 <= 1.0)

  for step = 0; step <= 20; step = step + 1 {
    let p = step.to_double() / 20.0
    let (og, ig) = ost_equal_power_weights(p)
    assert_true(og >= 0.0 && og <= 1.0)
    assert_true(ig >= 0.0 && ig <= 1.0)
    let pwr = og * og + ig * ig
    assert_true(pwr >= 0.95 && pwr <= 1.05)
  }

  // NaN / out-of-range safety for ost_equal_power_weights
  let nan = 0.0 / 0.0
  let pos_inf = 1.0 / 0.0
  let neg_inf = -1.0 / 0.0
  assert_eq(ost_equal_power_weights(nan), ost_equal_power_weights(0.0))
  assert_eq(ost_equal_power_weights(neg_inf), ost_equal_power_weights(0.0))
  assert_eq(ost_equal_power_weights(pos_inf), ost_equal_power_weights(1.0))

  // current_fade_weights during an active 4s crossfade
  let ost_fade = OstPlaylistState::new()
  ost_fade.fade_start_ms = 10000.0
  ost_fade.fade_end_ms = 14000.0
  let (mo, mi) = ost_fade.current_fade_weights(12000.0)
  assert_true(ost_approx_eq(mo, 0.708, eps=0.01))
  assert_true(ost_approx_eq(mi, 0.707, eps=0.01))

  // lufs_trim_delta sign monotonicity through ost_lufs_to_trim_gain
  let loud = ost_lufs_to_trim_gain(-14.0)
  let mid = ost_lufs_to_trim_gain(-18.5)
  let quiet = ost_lufs_to_trim_gain(-22.0)
  assert_true(loud < mid)
  assert_true(mid < quiet)
  assert_true(ost_approx_eq(mid, 0.6899028, eps=1.0e-4))
  assert_eq(ost_lufs_to_trim_gain(-5.0), OST_TRIM_MIN)
  assert_eq(ost_lufs_to_trim_gain(-40.0), OST_TRIM_MAX)
  assert_eq(ost_lufs_to_trim_gain(nan), mid)
}

///|
test "SC2-OST-004/005/007: exact 60s biome cap expiry, manual superseding pending attempt, and selective stop" {
  // Exact 60s biome expiry: switches at 20000 and 40000 -> 3rd biome blocked at 79999, allowed at 80000
  let ost = OstPlaylistState::new()
  ost.mark_all_tracks_rendered()
  ost.mark_track_started("ost_02_sunlit_moonmeadow", now_ms=Some(0.0))
  let meadow = OstAdaptiveContext::default()
  let highlands = {
    ..OstAdaptiveContext::default(),
    biome: "Silverpine Highlands",
  }
  let canyon = { ..OstAdaptiveContext::default(), biome: "Starlight Canyon", }

  assert_eq(ost.update(highlands, 14000.0), NoChange)
  match ost.update(highlands, 20000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_03_silverpine_highlands")
    _ => abort("expected biome switch 1")
  }
  ost.mark_track_started(
    "ost_03_silverpine_highlands",
    attempt_id=ost.pending_attempt_id,
    now_ms=Some(20000.0),
  )

  assert_eq(ost.update(canyon, 34000.0), NoChange)
  match ost.update(canyon, 40000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_04_starlight_canyon")
    _ => abort("expected biome switch 2")
  }
  ost.mark_track_started(
    "ost_04_starlight_canyon",
    attempt_id=ost.pending_attempt_id,
    now_ms=Some(40000.0),
  )

  // Candidate meadow starts at 60000 -> dwell & confirm satisfied at 66000, still capped at 79999
  assert_eq(ost.update(meadow, 60000.0), NoChange)
  assert_eq(ost.update(meadow, 79999.0), NoChange)
  assert_eq(ost.biome_switches_in_60s(79999.0), 2)
  // At 80000, switch at 20000 ages out (80000 - 20000 == 60000) -> biome_in_60s == 1 < 2 -> allowed
  match ost.update(meadow, 80000.0) {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_02_sunlit_moonmeadow")
    _ => abort("expected biome switch 3 after 60s expiry at t=80000")
  }
  let adaptive_attempt = ost.pending_attempt_id

  // While adaptive attempt is pending, manual album selection supersedes it,
  // preserves old active deck until new commit, and rejects stale adaptive commit
  let (sel, act) = ost.select_track_by_id("ost_08_astral_midnight")
  assert_eq(sel.unwrap().id, "ost_08_astral_midnight")
  match act {
    PlayOstTrack(track_id~, ..) =>
      assert_eq(track_id, "ost_08_astral_midnight")
    _ => abort("expected manual album PlayOstTrack")
  }
  let manual_attempt = ost.pending_attempt_id
  assert_true(manual_attempt > adaptive_attempt)
  assert_eq(ost.active_playing_id, Some("ost_04_starlight_canyon"))

  // Late commit for superseded adaptive attempt is rejected
  ost.mark_track_started(
    "ost_02_sunlit_moonmeadow",
    attempt_id=adaptive_attempt,
    now_ms=Some(80500.0),
  )
  assert_eq(ost.pending_attempt_id, manual_attempt)
  assert_eq(ost.active_playing_id, Some("ost_04_starlight_canyon"))

  // Stopping the outgoing deck clears active_playing_id without cancelling the pending manual attempt
  ost.mark_track_stopped(track_id="ost_04_starlight_canyon")
  assert_eq(ost.active_playing_id, None)
  assert_eq(ost.pending_attempt_id, manual_attempt)
  assert_eq(ost.update(meadow, 80600.0), NoChange)

  // Matching manual attempt commits cleanly
  ost.mark_track_started(
    "ost_08_astral_midnight",
    attempt_id=manual_attempt,
    now_ms=Some(80700.0),
  )
  assert_eq(ost.active_playing_id, Some("ost_08_astral_midnight"))
  assert_eq(ost.pending_attempt_id, 0)
  assert_eq(ost.last_switch_at_ms, 80700.0)
}
