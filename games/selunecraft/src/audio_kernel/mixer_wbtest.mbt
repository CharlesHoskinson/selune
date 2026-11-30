///|
/// Whitebox tests for Cell 05 SFX mixer calibration, sign-correct LUFS trim,
/// closed 26-cue registry, spatial ordering & coordinate validation, 4-frame
/// footstep grace, dirt/grass landing material, headroom plan, bounded SFX queue
/// admission, and event-driven non-stacking music ducking (`SC2-SFX-001..007`).

///|
test "SC2-SFX-005: sign-correct LUFS trim via lufs_trim_delta, compressor limiter constants, and headroom_plan" {
  // Limiter constants match Sol spec exactly
  assert_eq(COMPRESSOR_THRESHOLD_DB, -1.5)
  assert_eq(COMPRESSOR_RATIO, 12.0)
  assert_eq(COMPRESSOR_KNEE_DB, 2.0)
  assert_eq(COMPRESSOR_ATTACK_SEC, 0.002)
  assert_eq(COMPRESSOR_RELEASE_SEC, 0.08)
  assert_eq(MASTER_MAX_GAIN, 1.0)
  assert_eq(POST_COMPRESSOR_BOOST, 1.0)
  assert_eq(FOOTSTEP_GAIN, 0.58)
  assert_true(FOOTSTEP_GAIN >= CUE_GAIN_FLOOR)

  // Quiet cues receive positive trim (> 1.0); loud cues receive negative trim (< 1.0); strictly monotone
  let quiet_trim = lufs_to_trim_gain(-19.0, Sfx)
  let ref_trim = lufs_to_trim_gain(-16.0, Sfx)
  let loud_trim = lufs_to_trim_gain(-13.0, Sfx)
  assert_true(quiet_trim > 1.0)
  assert_true(approx_eq(ref_trim, 1.0))
  assert_true(loud_trim < 1.0)
  assert_true(quiet_trim > ref_trim && ref_trim > loud_trim)

  // Headroom plan caps pre-limiter master <= 1.0 and forces zero post-compressor boost
  let k = AudioMixerKernel::new()
  let hr_default = k.plan_headroom()
  assert_true(hr_default.valid)
  assert_eq(hr_default.pre_limiter_master, 1.0)
  assert_eq(hr_default.downstream_boost, 1.0)
  assert_eq(hr_default.limiter_threshold_db, -1.5)
  assert_eq(hr_default.limiter_ratio, 12.0)

  // Attempting to push master above 1.0 or inject downstream boost is clamped/flagged
  let _ = k.set_volumes(master=Some(1.8))
  assert_eq(k.volumes.master, 1.0)
  assert_eq(k.bus_gain_targets().master, 1.0)
  let bad_boost = compute_headroom_plan(1.35, downstream_boost=1.35)
  assert_eq(bad_boost.pre_limiter_master, 1.0)
  assert_eq(bad_boost.downstream_boost, 1.0)
  assert_false(bad_boost.valid)

  // Effective bus percentages respect mute via effective_volume_pct
  assert_eq(k.effective_bus_pct(Sfx), 90)
  let _ = k.set_muted(true)
  assert_eq(k.effective_bus_pct(Sfx), 0)
  assert_eq(k.plan_headroom().pre_limiter_master, 0.0)
}

///|
test "SC2-SFX-004 & SC2-SFX-006: closed 26-cue registry, exact spatial flags, and unregistered cue rejection" {
  let k = AudioMixerKernel::new()
  assert_eq(k.cue_count(), TOTAL_REGISTERED_CUES)
  assert_eq(k.cue_count(), 26)

  let player_origin_cues = [
    "step_grass", "step_stone", "step_sand", "step_water", "mine_stone", "mine_wood",
    "mine_crystal", "place_block", "combat_swing", "combat_glance", "hurt_impact",
    "eat_food", "craft_anvil", "smelt_fire", "chest_open", "shrine_chime", "splash_water",
    "ui_click",
  ]
  for id in player_origin_cues {
    assert_true(k.is_registered_cue(id))
    assert_true(is_player_origin_cue(id))
    assert_false(k.cue_meta.get(id).unwrap().spatial)
  }

  let remote_spatial_cues = [
    "mob_slime", "mob_stalker", "stalker_telegraph", "amb_shrine_hum",
  ]
  for id in remote_spatial_cues {
    assert_true(k.is_registered_cue(id))
    assert_false(is_player_origin_cue(id))
    assert_true(k.cue_meta.get(id).unwrap().spatial)
  }

  let bed_cues = [
    "amb_wind_meadow", "amb_cave_depths", "music_day_meadow", "music_astral_midnight",
  ]
  for id in bed_cues {
    assert_true(k.is_registered_cue(id))
    assert_false(k.cue_meta.get(id).unwrap().spatial)
  }

  // Even if manifest attempts to mark a player-origin cue spatial, CueMeta keeps it non-spatial
  let forced = k.register_cue(
    "mine_stone", "mine_stone.mp3", "mining", "sfx", false, true, -15.0,
  )
  assert_false(forced.spatial)

  // Unregistered cues are rejected and explicitly counted (zero silent unknown cues)
  assert_eq(k.plan_cue("not_a_real_cue"), None)
  assert_eq(k.unregistered_cue_count, 1)

  // New combat & telegraph planners resolve with deliberate procedural fallback tones
  let swing = k.plan_combat_swing().unwrap()
  assert_eq(swing.cue_id, "combat_swing")
  assert_false(swing.spatial)
  assert_true(swing.fallback_tone.start_hz > 0.0)
  let glance = k.plan_combat_glance().unwrap()
  assert_eq(glance.cue_id, "combat_glance")
  assert_false(glance.spatial)
  assert_true(glance.fallback_tone.start_hz > 0.0)
}

///|
test "SC2-SFX-006: listener-before-spatial epoch validation and NaN/OOB degradation without (0,0,0) coercion" {
  let k = AudioMixerKernel::new()
  let remote_pos : Vec3 = { x: 60.0, y: 20.0, z: 58.0 }

  // 1. Before any update_listener write, remote spatial cue MUST degrade to non-spatial & record order violation
  let pre_listener = k.plan_stalker_telegraph(pos=Some(remote_pos)).unwrap()
  assert_eq(pre_listener.cue_id, "stalker_telegraph")
  assert_false(pre_listener.spatial)
  assert_eq(pre_listener.panner, None)
  assert_eq(k.listener_order_violations, 1)
  assert_eq(k.spatial_degraded_count, 1)

  // 2. Publish valid current-frame listener pose -> remote spatial cue uses equalpower panner
  k.begin_frame(10)
  let (pose, valid) = k.update_listener(56.5, 21.6, 56.5, 0.25, 0.1)
  assert_true(valid)
  assert_true(validate_listener_pose(pose))
  assert_eq(k.listener_writes, 1)

  let spatial_ok = k.plan_stalker_telegraph(pos=Some(remote_pos)).unwrap()
  assert_true(spatial_ok.spatial)
  let pan = spatial_ok.panner.unwrap()
  assert_eq(pan.panning_model, "equalpower")
  assert_true(validate_panner_config(pan))

  // 3. NaN source coordinates degrade to non-spatial WITHOUT coercing NaN to (0,0,0)
  let nan = 0.0 / 0.0
  let bad_pos : Vec3 = { x: nan, y: 20.0, z: 58.0 }
  assert_false(validate_panner_config(default_panner_config(bad_pos)))
  let degraded_nan = k.plan_cue("mob_slime", pos=Some(bad_pos)).unwrap()
  assert_false(degraded_nan.spatial)
  assert_eq(degraded_nan.panner, None)
  assert_eq(k.spatial_degraded_count, 2)

  // 4. Out-of-bounds world coordinates (> 1000 blocks = 1,000,000 mm) degrade to non-spatial
  let oob_pos : Vec3 = { x: 2500.0, y: 20.0, z: 58.0 }
  assert_false(validate_panner_config(default_panner_config(oob_pos)))
  let degraded_oob = k.plan_cue("mob_slime", pos=Some(oob_pos)).unwrap()
  assert_false(degraded_oob.spatial)
  assert_eq(degraded_oob.panner, None)

  // 5. Epoch bump (respawn/teleport) invalidates previous listener until update_listener runs again
  let _ = k.bump_epoch()
  let stale_epoch = k.plan_cue("mob_stalker", pos=Some(remote_pos)).unwrap()
  assert_false(stale_epoch.spatial)
  assert_eq(stale_epoch.panner, None)
  assert_eq(k.listener_order_violations, 2)

  // 6. Non-finite listener update marks listener invalid without coercing to (0,0,0)
  let (bad_pose, bad_ok) = k.update_listener(nan, 20.0, 56.5, 0.0, 0.0)
  assert_false(bad_ok)
  assert_true(bad_pose.x.is_nan())
  let after_bad_listener = k
    .plan_cue("mob_stalker", pos=Some(remote_pos))
    .unwrap()
  assert_false(after_bad_listener.spatial)
  assert_eq(after_bad_listener.panner, None)

  // 7. Shrine panner uses equalpower model and validates cleanly
  let sh = shrine_panner_config()
  assert_eq(sh.panning_model, "equalpower")
  assert_true(validate_panner_config(sh))
}

///|
test "SC2-SFX-001: 4-frame air grace retains stride across step-downs and maps dirt/grass landing to step_grass" {
  let k = AudioMixerKernel::new()
  // Walk 1.20 blocks on dirt (block_id = 2)
  assert_eq(k.update_footsteps(1.20, ground_block_id=2), None)
  assert_true(approx_eq(k.walk_accum, 1.20))

  // Step down 1 block (3 airborne frames < 4 grace): stride MUST be retained!
  for i in 1..<=3 {
    assert_eq(k.update_footsteps(0.20, on_ground=false, in_water=false), None)
    assert_eq(k.air_frames, i)
    assert_true(approx_eq(k.walk_accum, 1.20))
  }

  // Land on dirt and travel 0.50 more blocks -> 1.20 + 0.50 = 1.70 >= 1.65 fires step_grass immediately!
  let step = k
    .update_footsteps(
      0.50,
      on_ground=true,
      ground_block_id=2,
      unit_jitter=Some(0.5),
    )
    .unwrap()
  assert_eq(step.cue_id, "step_grass")
  assert_eq(k.air_frames, 0)
  assert_true(step.gain >= CUE_GAIN_FLOOR)

  // Landing on Grass (1) or Dirt (2) MUST map to step_grass, NEVER step_stone!
  let (dirt_cue, dirt_rate, dirt_scale) = land_cue_params(
    4.5,
    ground_block_id=2,
  )
  assert_eq(dirt_cue, "step_grass")
  assert_eq(dirt_rate, 0.85)
  assert_true(dirt_scale >= CUE_GAIN_FLOOR)
  let (grass_cue, _, _) = land_cue_params(3.0, ground_block_id=1)
  assert_eq(grass_cue, "step_grass")
  let (sand_cue, _, _) = land_cue_params(3.0, ground_block_id=4)
  assert_eq(sand_cue, "step_sand")
  let (stone_cue, _, _) = land_cue_params(3.0, ground_block_id=3)
  assert_eq(stone_cue, "step_stone")
  let (water_cue, _, _) = land_cue_params(3.0, ground_block_id=5)
  assert_eq(water_cue, "step_water")
}

///|
test "SC2-SFX-004 & SC2-SFX-007: bounded SFX queue admission via sfx_queue_step and non-stacking -3.0 dB ducking" {
  let k = AudioMixerKernel::new()
  k.set_sfx_queue_cap(2)
  k.set_sfx_context_running(false)

  // Queue up to capacity 2 while context is suspended
  let q1 = k.admit_sfx_event(101, "combat_swing", 1000.0, expires_at_ms=Some(1300.0))
  assert_eq(q1.disposition, Queued)
  assert_eq(q1.queue_len, 1)

  // Duplicate ID while queued is rejected without growing queue
  let dup = k.admit_sfx_event(101, "combat_swing", 1010.0, expires_at_ms=Some(1300.0))
  assert_eq(dup.disposition, RejectedDuplicate)
  assert_eq(dup.queue_len, 1)

  let q2 = k.admit_sfx_event(102, "step_grass", 1050.0, expires_at_ms=Some(1500.0))
  assert_eq(q2.disposition, Queued)
  assert_eq(q2.queue_len, 2)

  // 3rd event overflows cap=2 explicitly (no silent drop!)
  let ovf = k.admit_sfx_event(103, "mine_stone", 1060.0, expires_at_ms=Some(1500.0))
  assert_eq(ovf.disposition, OverflowDropped)
  assert_eq(k.sfx_dropped_count, 1)

  // Already-expired event expires immediately
  let exp = k.admit_sfx_event(104, "hurt_impact", 1400.0, expires_at_ms=Some(1200.0))
  assert_eq(exp.disposition, Expired)
  assert_eq(k.sfx_expired_count, 1)

  // Context resumes at t=1400ms: event 101 (expires 1300) expires; event 102 (expires 1500) plays!
  k.set_sfx_context_running(true)
  let drained = k.drain_sfx_queue(1400.0)
  assert_eq(drained.length(), 2)
  assert_eq(drained[0].id, 101)
  assert_eq(drained[0].disposition, Expired)
  assert_eq(drained[0].command, None)
  assert_eq(drained[1].id, 102)
  assert_eq(drained[1].disposition, Played)
  let cmd2 = drained[1].command.unwrap()
  assert_eq(cmd2.cue_id, "step_grass")
  assert_eq(k.sfx_queue.length(), 0)
  assert_eq(k.sfx_expired_count, 2)
  assert_eq(k.sfx_played_count, 1)

  // Re-submitting terminal ID 102 is strictly rejected (at most one terminal disposition)
  let replay = k.admit_sfx_event(102, "step_grass", 1410.0)
  assert_eq(replay.disposition, RejectedDuplicate)

  // Event-driven -3.0 dB ducking plan on footsteps, combat, and mining (non-stacking)
  assert_true(cmd2.duck.active)
  assert_eq(cmd2.duck.gain_db, -3.0)
  assert_true(cmd2.duck.gain_db >= -3.5 && cmd2.duck.gain_db <= -2.5)
  let mine_cmd = k.plan_break(3).unwrap()
  assert_true(mine_cmd.duck.active)
  assert_eq(mine_cmd.duck.gain_db, -3.0)
  let swing_cmd = k.plan_combat_swing().unwrap()
  assert_true(swing_cmd.duck.active)
  assert_eq(swing_cmd.duck.gain_db, -3.0)
  // Non-stacking: repeated ducking cues keep last_duck_db at -3.0 dB, never -6.0 dB
  assert_eq(k.last_duck_db, -3.0)

  // UI click does not duck music
  let ui_cmd = k.plan_ui_click().unwrap()
  assert_false(ui_cmd.duck.active)
  assert_eq(ui_cmd.duck.gain_db, 0.0)
}
