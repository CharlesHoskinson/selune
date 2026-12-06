///|
/// Pure-MoonBit 3-target (`native`, `js`, `wasm-gc`) parity test suite for
/// `games/selunecraft/src/web_v3/audio` (`SWB3-064`, `SWB3-078`).
/// Covers all audio scenarios from `games/selunecraft/web/test_rc4_web.mjs`
/// directly in MoonBit with zero hand-written JS!

///|
fn approx_eq(a : Double, b : Double, eps~ : Double = 1.0e-4) -> Bool {
  (a - b).abs() <= eps
}

///|
fn boot_test_engine() -> (
  @webaudio.MockWebAudioPort,
  @webaudio.MockMediaDeckPort,
  SelunecraftAudioEngine[@webaudio.MockWebAudioPort, @webaudio.MockMediaDeckPort],
) {
  let aport = @webaudio.MockWebAudioPort::new()
  let mport = @webaudio.MockMediaDeckPort::new()
  let eng = SelunecraftAudioEngine::new(aport, mport)
  eng.unlock(true, fn(_) { () })
  (aport, mport, eng)
}

///|
fn preload_one(
  eng : SelunecraftAudioEngine[
    @webaudio.MockWebAudioPort,
    @webaudio.MockMediaDeckPort,
  ],
  take_id : String,
) -> Unit {
  let _ = eng.preload_take(take_id, Bytes::make(64, b'\x01'), fn(_) { () })
}

///|
test "SWB3-023 & SWB3-064: full 206-cue / 554-take SeluneCraft v3 manifest validates cleanly with all 23 legacy aliases" {
  let bank = build_selunecraft_v3_sound_bank()
  assert_eq(bank.expected_cue_count, 206)
  assert_eq(bank.expected_take_count, 554)
  assert_eq(bank.cues.length(), 206)
  assert_true(@webaudio.validate_sound_bank_manifest(bank) is Ok(_))

  let (_ap, _mp, eng) = boot_test_engine()
  assert_true(eng.is_manifest_valid())
  let snap = eng.snapshot()
  assert_eq(snap.total_cues, 206)
  assert_eq(snap.total_takes, 554)
  assert_eq(snap.ost_track_count, 10)

  // Verify all 23 replaced legacy v2 IDs resolve to canonical v3 cue IDs
  let legacy_pairs : Array[(String, String)] = [
    ("ui_click", "dir.ui.click"),
    ("step_grass", "act.step.grass"),
    ("step_stone", "act.step.stone"),
    ("step_sand", "act.step.sand"),
    ("step_water", "act.step.water_wade"),
    ("mine_stone", "act.mine.stone_hit"),
    ("mine_wood", "act.mine.wood_hit"),
    ("mine_crystal", "act.mine.crystal_hit"),
    ("place_block", "act.place.stone"),
    ("craft_anvil", "act.craft.complete"),
    ("smelt_fire", "act.smelt.ignite"),
    ("chest_open", "act.chest.open"),
    ("eat_food", "act.eat.bite"),
    ("hurt_impact", "act.player.hurt"),
    ("amb_wind_meadow", "amb.bed.moonmeadow"),
    ("amb_cave_depths", "amb.bed.cave_depths"),
    ("amb_shrine_hum", "amb.shrine.hum"),
    ("mob_slime", "mob.umbraslime_large.attack"),
    ("stalker_telegraph", "mob.shadowstalker.telegraph"),
    ("mob_stalker", "mob.shadowstalker.attack"),
    ("combat_swing", "fx.combat.weapon_swing"),
    ("combat_glance", "fx.combat.glance"),
    ("splash_water", "fx.water.entry"),
  ]
  assert_eq(legacy_pairs.length(), 23)
  for pair in legacy_pairs {
    assert_eq(eng.resolve_cue_id(pair.0), Some(pair.1))
  }
}

///|
test "SWB3-030 & SWB3-064: all 3 looping ambient beds start under world epoch and stop on world transition" {
  let (ap, _mp, eng) = boot_test_engine()
  let mut wind_ok = false
  let mut cave_ok = false
  let mut shrine_ok = false
  let _ = eng.start_ambient_bed(
    "wind",
    "amb_wind_meadow",
    Bytes::make(64, b'\x01'),
    fn(r) { if r is Ok(_) { wind_ok = true } },
  )
  let _ = eng.start_ambient_bed(
    "cave",
    "amb_cave_depths",
    Bytes::make(64, b'\x02'),
    fn(r) { if r is Ok(_) { cave_ok = true } },
  )
  let _ = eng.start_ambient_bed(
    "shrine",
    "amb_shrine_hum",
    Bytes::make(64, b'\x03'),
    world_pos=Some({ x: 56.0, y: 20.0, z: 67.0 }),
    fn(r) { if r is Ok(_) { shrine_ok = true } },
  )
  assert_true(wind_ok && cave_ok && shrine_ok)
  assert_eq(eng.snapshot().telemetry.active_ambient_beds, 3)

  // World transition advances epoch and tears down all 3 old-world ambient loops cleanly
  assert_eq(eng.advance_world_epoch(), 2)
  assert_eq(eng.snapshot().telemetry.active_ambient_beds, 0)
  assert_eq(ap.live_nodes(), 0)
}

///|
test "SWB3-024: decoded-first round-robin prevents V3 -> fallback oscillation and prefers unflagged takes" {
  let ap = @webaudio.MockWebAudioPort::new()
  let mp = @webaudio.MockMediaDeckPort::new()
  let eng = SelunecraftAudioEngine::new(ap, mp)
  eng.unlock(true, preload_core=false, fn(_) { () })
  ap.set_defer_decodes(true)

  // Queue dir.ui.click v1 and v2; complete ONLY v1 first
  let _ = eng.preload_take("dir.ui.click#v1", Bytes::make(32, b'\x01'), fn(_) { () })
  let _ = eng.preload_take("dir.ui.click#v2", Bytes::make(32, b'\x02'), fn(_) { () })
  assert_true(ap.complete_decode(0))

  // Two rapid triggers while v2 is still pending -> both stay on decoded v1!
  match eng.play_cue("dir.ui.click", 100.0, bypass_cooldown=true) {
    Admitted(h, tid, _) => {
      assert_eq(tid, "dir.ui.click#v1")
      ap.fire_voice_ended(h)
    }
    _ => assert_true(false)
  }
  match eng.play_cue("dir.ui.click", 120.0, bypass_cooldown=true) {
    Admitted(h, tid, _) => {
      assert_eq(tid, "dir.ui.click#v1")
      ap.fire_voice_ended(h)
    }
    _ => assert_true(false)
  }

  // Once v2 finishes decoding, next trigger rotates cleanly to v2
  assert_true(ap.complete_decode(1))
  match eng.play_cue("dir.ui.click", 140.0, bypass_cooldown=true) {
    Admitted(h, tid, _) => {
      assert_eq(tid, "dir.ui.click#v2")
      ap.fire_voice_ended(h)
    }
    _ => assert_true(false)
  }
}

///|
test "SWB3-029: floating listener origin past 1,000 blocks (x=2147483656) + zero-taper spatial cutoff" {
  let (ap, _mp, eng) = boot_test_engine()
  preload_one(eng, "mob.shadowstalker.telegraph#v1")
  eng.set_listener_pose(2147483656.0, 64.0, -500000.0, 0.0, 0.0)

  // Cue 5 blocks away at wide coordinate plays with exact relative offset (5, 0, 0)
  match
    eng.play_stalker_telegraph(
      100.0,
      { x: 2147483661.0, y: 64.0, z: -500000.0 },
      emitter_id="stalker-far-world",
    ) {
    Admitted(h, _, gain) => {
      assert_true(gain > 0.0)
      assert_eq(ap.started_voices[0].relative_pos, Some({ x: 5.0, y: 0.0, z: 0.0 }))
      assert_eq(ap.started_voices[0].ref_distance, 2.0)
      assert_eq(ap.started_voices[0].max_distance, 26.0)
      ap.fire_voice_ended(h)
    }
    _ => assert_true(false)
  }

  // Cue 30 blocks away (> max_distance 26.0) is silenced cleanly (`RejectedOutOfRange`)
  assert_eq(
    eng.play_stalker_telegraph(
      200.0,
      { x: 2147483686.0, y: 64.0, z: -500000.0 },
      emitter_id="stalker-too-far",
    ),
    RejectedOutOfRange,
  )
}

///|
test "SWB3-026, SWB3-027, SWB3-028: telegraph p10 reservation + 30ms choke + act.player.hurt hard cap 1" {
  let (ap, _mp, eng) = boot_test_engine()
  preload_one(eng, "mob.glowsheep.idle#v1")
  preload_one(eng, "mob.petalhare.idle#v1")
  preload_one(eng, "mob.pinehorn.idle#v1")
  preload_one(eng, "mob.moonwisp.idle#v1")
  preload_one(eng, "mob.silverwolf.idle#v1")
  preload_one(eng, "mob.shadowstalker.telegraph#v1")
  preload_one(eng, "act.player.hurt#v1")

  // Saturate creature category (4 active low-priority idles)
  let idles = [
    "mob.glowsheep.idle",
    "mob.petalhare.idle",
    "mob.pinehorn.idle",
    "mob.moonwisp.idle",
  ]
  for i = 0; i < idles.length(); i = i + 1 {
    assert_true(
      eng.play_cue(idles[i], 100.0 + i.to_double(), bypass_cooldown=true)
      is Admitted(_, _, _),
    )
  }
  // 5th low-priority creature idle is rejected by category cap
  assert_eq(
    eng.play_cue("mob.silverwolf.idle", 120.0, bypass_cooldown=true),
    RejectedCategoryCap,
  )
  // Priority-10 telegraph bypasses soft category cap and preempts with 30 ms choke fade
  assert_true(
    eng.play_stalker_telegraph(130.0, { x: 3.0, y: 0.0, z: 0.0 })
    is Admitted(_, _, _),
  )
  assert_eq(eng.snapshot().telemetry.active_voices, 4)
  assert_eq(eng.snapshot().telemetry.retiring_voices, 1)
  assert_eq(ap.choke_ramps.length(), 1)
  assert_true(
    approx_eq(
      ap.choke_ramps[0].end_time_sec - ap.choke_ramps[0].start_time_sec,
      0.030,
    ),
  )

  // Reset and verify SWB3-027: act.player.hurt hard per-cue cap = 1 even with cooldown bypassed
  eng.reset()
  preload_one(eng, "act.player.hurt#v1")
  assert_true(
    eng.play_player_hurt(500.0, bypass_cooldown=true) is Admitted(_, _, _),
  )
  assert_eq(
    eng.play_player_hurt(501.0, bypass_cooldown=true),
    RejectedCueCap,
  )
}

///|
test "SWB3-025: per-emitter cooldown and consume_events with 2 simultaneous mob_slime emitters" {
  let (_ap, _mp, eng) = boot_test_engine()
  preload_one(eng, "mob.umbraslime_large.attack#v1")
  preload_one(eng, "mob.glowsheep.hurt#v1")

  // Two simultaneous mob_slime packets with distinct emitter_ids BOTH play via consume_events
  let played = eng.consume_events(
    [
      FrameAudioEvent::new("mob_slime", emitter_id="slime-1"),
      FrameAudioEvent::new("mob_slime", emitter_id="slime-2"),
    ],
    1000.0,
  )
  assert_eq(played, 2)

  // Repeated packet for slime-1 within cooldown is suppressed; distinct sheep-1 & sheep-2 both play
  assert_true(
    eng.play_cue("mob.glowsheep.hurt", 2000.0, emitter_id="sheep-1")
    is Admitted(_, _, _),
  )
  assert_eq(
    eng.play_cue("mob.glowsheep.hurt", 2010.0, emitter_id="sheep-1"),
    RejectedCooldown,
  )
  assert_true(
    eng.play_cue("mob.glowsheep.hurt", 2010.0, emitter_id="sheep-2")
    is Admitted(_, _, _),
  )
}

///|
test "SWB3-031: fx.combat.contact melee hit routing and Moonglow/Forge/Conduit/Creature/Stinger v3 event helpers" {
  let (ap, _mp, eng) = boot_test_engine()
  let preload_ids = [
    "fx.combat.weapon_swing#v1",
    "fx.combat.contact#v1",
    "fx.combat.critical#v1",
    "fx.combat.glance#v1",
    "act.player.hurt#v1",
    "amb.moonglow.spawn#v1",
    "act.forge.ignite#v1",
    "act.conduit.power_on#v1",
    "dir.stinger.full_moon#v1",
    "mob.glowsheep.idle#v1",
    "mob.silverwolf.notice#v1",
    "mob.shadowstalker.hurt#v1",
    "mob.pinehorn.death#v1",
    "mob.petalhare.move#v1",
  ]
  for tid in preload_ids {
    preload_one(eng, tid)
  }

  // Outgoing player melee hit emits combat_swing + fx.combat.contact, NEVER act.player.hurt
  let hit_res = eng.play_gameplay_combat_event(PlayerMeleeHit, 100.0)
  assert_eq(hit_res.length(), 2)
  assert_eq(hit_res[0].0, "combat_swing")
  assert_eq(hit_res[1].0, "fx.combat.contact")
  assert_true(hit_res[0].1 is Admitted(_, _, _))
  assert_true(hit_res[1].1 is Admitted(_, _, _))
  for rec in hit_res {
    match rec.1 {
      Admitted(h, _, _) => ap.fire_voice_ended(h)
      _ => ()
    }
  }

  // Aliases (`melee_hit`, `combat_contact`) route directly to fx.combat.contact
  assert_eq(eng.resolve_cue_id("melee_hit"), Some("fx.combat.contact"))
  assert_eq(eng.resolve_cue_id("combat_contact"), Some("fx.combat.contact"))

  // Typed v3 gameplay events (Moonglow, Forge, Conduit, Stinger, Creature lifecycle)
  let events : Array[@audio_kernel.SfxV3GameplayEvent] = [
    Moonglow(Spawn),
    Forge(Ignite),
    Conduit(PowerOn),
    Stinger(FullMoon),
    Creature(Glowsheep, Idle),
    Creature(Silverwolf, Notice),
    Creature(Shadowstalker, Hurt),
    Creature(Pinehorn, Death),
    Creature(Petalhare, Move),
  ]
  let mut t = 300.0
  for ev in events {
    match eng.play_v3_event(ev, t) {
      Admitted(h, _, _) => ap.fire_voice_ended(h)
      _ => assert_true(false)
    }
    t = t + 100.0
  }
}

///|
test "SWB3-032 & SWB3-078: 10-track streaming OST 4.0s equal-power crossfade, steady-state step, and zero-leak dispose" {
  let (ap, mp, eng) = boot_test_engine()
  assert_eq(selunecraft_ost_tracks().length(), 10)
  assert_eq(
    eng.ost_track_url("ost_02_sunlit_moonmeadow"),
    Some("./audio/ost/ost_02_sunlit_moonmeadow.mp3"),
  )

  let mut ok1 = false
  let _ = eng.switch_ost_track("ost_02_sunlit_moonmeadow", 0.0, fn(r) {
    if r is Ok(_) {
      ok1 = true
    }
  })
  assert_true(ok1)

  let mut ok2 = false
  let _ = eng.switch_ost_track("ost_08_astral_midnight", 10.0, fn(r) {
    if r is Ok(_) {
      ok2 = true
    }
  })
  assert_true(ok2)

  // Midpoint at t = 12.0 s (progress = 0.5): equal-power constant sum of squares = 0.48^2 (0.60 * 0.80)
  let mid = eng.step_frame(12.0)
  assert_true(mid.active)
  assert_true(approx_eq(mid.progress, 0.5))
  assert_true(
    approx_eq(
      mid.incoming_gain * mid.incoming_gain +
      mid.outgoing_gain * mid.outgoing_gain,
      0.48 * 0.48,
      eps=1.0e-4,
    ),
  )

  // Completion at t = 14.0 s stops outgoing DeckA cleanly
  let done = eng.step_frame(14.0)
  assert_false(done.active)
  assert_eq(mp.stopped_decks.length(), 1)

  // Dispose settles all resources cleanly to baseline 0
  eng.dispose()
  let tel = eng.snapshot().telemetry
  assert_eq(tel.phase, Disposed)
  assert_eq(tel.active_voices, 0)
  assert_eq(tel.retiring_voices, 0)
  assert_eq(tel.active_ambient_beds, 0)
  assert_eq(tel.cached_buffers, 0)
  assert_eq(tel.cached_pcm_bytes, 0)
  assert_eq(tel.live_host_nodes, 0)
  assert_eq(ap.buffers_live, 0)
  assert_eq(mp.live_decks.length(), 0)
}

///|
test "GA P0-1: unlock auto-fetches & decodes 29 core ./audio/sfx_v3 MP3s and lazy-heals non-core cues" {
  let (ap, _mp, eng) = boot_test_engine()
  // Unlock automatically fetched & decoded all core v3 takes + 3 legacy core MP3s (26/26 core cues)
  let expected_fetches = sfx_v3_core_preload_cues.length() + 3
  assert_true(sfx_v3_core_preload_cues.length() >= 29)
  assert_eq(ap.fetched_urls.length(), expected_fetches)
  assert_true(eng.snapshot().telemetry.cached_buffers >= expected_fetches)

  // Immediate gameplay calls succeed (zero RejectedNoDecodedTake!)
  match eng.play_ui_click(100.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  match eng.play_slot(200.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  match eng.play_combat_contact(300.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  match
    eng.play_stalker_telegraph(
      400.0,
      { x: 4.0, y: 0.0, z: 0.0 },
      emitter_id="stalker-auto",
    ) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }

  // URL-based ambient bed starts immediately under world epoch
  let mut wind_started = false
  let _ = eng.start_ambient_bed_url("wind", "amb_wind_meadow", fn(r) {
    if r is Ok(_) {
      wind_started = true
    }
  })
  assert_true(wind_started)
  assert_eq(eng.snapshot().telemetry.active_ambient_beds, 1)

  // Non-core cue lazily fetches on first RejectedNoDecodedTake and succeeds on next trigger
  assert_eq(eng.play_cue("dir.stinger.full_moon", 500.0), RejectedNoDecodedTake)
  assert_true(
    eng.play_cue("dir.stinger.full_moon", 600.0) is Admitted(_, _, _),
  )
}

///|
test "GA P2-24: live set_muted, toggle_mute, set_volumes, and apply_default_volumes update active SFX, ambient, and OST decks" {
  let (ap, mp, eng) = boot_test_engine()

  // Start a running SFX voice, a running ambient bed, and an active OST track
  let sfx_h = match eng.play_combat_contact(100.0) {
    Admitted(h, _, _) => h
    _ => {
      assert_true(false)
      { id: 0, gen: 0 }
    }
  }
  let bed_h : Ref[@webaudio.VoiceNodeHandle] = Ref({ id: 0, gen: 0 })
  let _ = eng.start_ambient_bed_url(
    "wind",
    "amb_wind_meadow",
    initial_gain=0.5,
    fn(r) {
      match r {
        Ok(h) => bed_h.val = h
        Err(_) => ()
      }
    },
  )
  assert_true(bed_h.val.id > 0)
  let _ = eng.switch_ost_track("ost_02_sunlit_moonmeadow", 4.0, fn(_) { () })
  assert_true(approx_eq(eng.ost_base_volume(), 0.48))

  // Live mute -> immediately silences SFX voice, ambient bed, and OST deck
  let updates_before = ap.voice_gain_updates.length()
  eng.set_muted(true)
  assert_true(eng.is_muted())
  assert_true(approx_eq(eng.ost_base_volume(), 0.0))
  assert_eq(ap.voice_gain_updates.length(), updates_before + 2)
  assert_eq(ap.voice_gain_updates[updates_before].0, sfx_h)
  assert_true(approx_eq(ap.voice_gain_updates[updates_before].1, 0.0))
  assert_eq(ap.voice_gain_updates[updates_before + 1].0, bed_h.val)
  assert_true(approx_eq(ap.voice_gain_updates[updates_before + 1].1, 0.0))
  assert_true(approx_eq(mp.gain_log[mp.gain_log.length() - 1].gain, 0.0))

  // Toggle mute off -> immediately restores running gains (0.60 * 0.80 = 0.48)
  assert_false(eng.toggle_mute())
  assert_true(approx_eq(eng.ost_base_volume(), 0.48))
  assert_true(approx_eq(mp.gain_log[mp.gain_log.length() - 1].gain, 0.48))

  // set_volumes -> immediately scales running SFX, ambient, and OST (0.5 * 0.4 * 0.80 = 0.16!)
  eng.set_volumes(master=0.5, music=0.4, ambience=0.6, sfx=0.5)
  assert_true(approx_eq(eng.ost_base_volume(), 0.16))
  assert_true(approx_eq(mp.gain_log[mp.gain_log.length() - 1].gain, 0.16))
  let last_amb = ap.voice_gain_updates[ap.voice_gain_updates.length() - 1]
  assert_eq(last_amb.0, bed_h.val)
  assert_true(approx_eq(last_amb.1, 0.5 * (0.5 * 0.6)))

  // apply_default_volumes -> restores defaults (master=1.0, music=0.60 * 0.80 = 0.48, ambience=0.80, sfx=0.90)
  eng.apply_default_volumes()
  assert_false(eng.is_muted())
  assert_true(approx_eq(eng.ost_base_volume(), 0.48))
  assert_true(approx_eq(mp.gain_log[mp.gain_log.length() - 1].gain, 0.48))
}

///|
test "F1..F3: strict autoplay gate, delayed ost/manifest recovery, 404 retry, and non-blocking album.json failure" {
  let ost_manifest_ok = "{\"cue_count\":2,\"cues\":{\"ost_02_sunlit_moonmeadow\":{\"id\":\"ost_02_sunlit_moonmeadow\",\"filename\":\"ost_02_sunlit_moonmeadow.mp3\",\"measured_lufs\":-16.3},\"ost_03_silverpine_highlands\":{\"id\":\"ost_03_silverpine_highlands\",\"filename\":\"ost_03_silverpine_highlands.mp3\",\"measured_lufs\":-16.4}}}"

  // F1 + F2: Passive preload_manifests NEVER creates AudioContext; delayed manifest preserves intent
  let ap = @webaudio.MockWebAudioPort::new()
  let mp = @webaudio.MockMediaDeckPort::new()
  ap.set_defer_text_fetches(true)
  ap.set_mock_text_response("./audio/ost/manifest.json", Ok(ost_manifest_ok))
  ap.set_mock_text_response("./audio/ost/album.json", Err("HTTP 404"))
  ap.set_mock_text_response("./audio/manifest.json", Ok("{\"cues\":[]}"))
  let eng = SelunecraftAudioEngine::new(ap, mp)
  eng.preload_manifests()
  assert_eq(ap.contexts_created, 0)
  assert_eq(eng.context_state(), "uninitialized")
  assert_false(eng.is_sfx_ready())
  assert_false(eng.is_ost_deck_playing())
  assert_true(eng.is_prompt_visible())

  // Trusted gesture arrives while ost/manifest.json is still delayed (F2)
  eng.unlock(true, fn(_) { () })
  assert_eq(eng.context_state(), "running")
  assert_true(eng.is_sfx_ready())
  let _ = eng.switch_ost_track("ost_02_sunlit_moonmeadow", 1.0, fn(_) { () })
  assert_eq(eng.ost_desired_id(), "ost_02_sunlit_moonmeadow")
  assert_eq(eng.ost_route_status(), "Loading")
  assert_false(eng.is_ost_deck_playing())

  // F3b: album.json returns 404 -> non-fatal! Then ost/manifest.json returns 200 -> starts preserved track!
  assert_true(ap.complete_text_fetch(0)) // album.json -> 404
  assert_true(ap.complete_text_fetch(1)) // ost/manifest.json -> 200
  assert_true(ap.complete_text_fetch(2)) // manifest.json -> 200
  assert_true(eng.is_ost_deck_playing())
  assert_eq(eng.ost_active_id(), "ost_02_sunlit_moonmeadow")
  assert_eq(eng.ost_route_status(), "Verified")

  // F3a: 404 on ost/manifest.json -> Retry status, prompt visible, NEVER Verified
  let ap3 = @webaudio.MockWebAudioPort::new()
  let mp3 = @webaudio.MockMediaDeckPort::new()
  ap3.set_mock_text_response("./audio/ost/manifest.json", Err("HTTP 404"))
  ap3.set_mock_text_response("./audio/ost/album.json", Ok("{\"tracks\":[]}"))
  ap3.set_mock_text_response("./audio/manifest.json", Ok("{\"cues\":[]}"))
  let eng3 = SelunecraftAudioEngine::new(ap3, mp3)
  eng3.preload_manifests()
  eng3.unlock(true, fn(_) { () })
  let mut failed_3a = false
  let _ = eng3.switch_ost_track("ost_02_sunlit_moonmeadow", 1.0, fn(r) {
    if r is Err(_) {
      failed_3a = true
    }
  })
  assert_true(failed_3a)
  assert_eq(eng3.ost_route_status(), "Retry")
  assert_false(eng3.is_ost_deck_playing())
  assert_true(eng3.is_prompt_visible())
}

///|
test "F4, F5, F6 & playtest_bot cueRegistry: deck NotAllowedError, stall probe, single-flight stale attempt, and debug_json" {
  let (ap, mp, eng) = boot_test_engine()

  // F4: deck NotAllowedError keeps context running & sfxReady=true, preserves intent, recovers via retry_from_gesture
  mp.set_fail_next_play(Some("NotAllowedError: play() blocked"))
  let mut saw_not_allowed = false
  let _ = eng.switch_ost_track("ost_02_sunlit_moonmeadow", 1.0, fn(r) {
    if r is Err(_) {
      saw_not_allowed = true
    }
  })
  assert_true(saw_not_allowed)
  assert_eq(eng.context_state(), "running")
  assert_true(eng.is_sfx_ready())
  assert_false(eng.is_ost_deck_playing())
  assert_eq(eng.ost_route_status(), "NeedsGesture")
  assert_eq(eng.ost_desired_id(), "ost_02_sunlit_moonmeadow")
  assert_true(eng.is_prompt_visible())

  // SFX works independently while OST deck is blocked
  match eng.play_cue("step_grass", 100.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }

  // Fresh gesture retries same preserved track and succeeds
  let mut recovered = false
  eng.retry_from_gesture("ost_01_awakening_in_the_dream", 2.0, fn(r) {
    if r is Ok(_) {
      recovered = true
    }
  })
  assert_true(recovered)
  assert_true(eng.is_ost_deck_playing())
  assert_eq(eng.ost_active_id(), "ost_02_sunlit_moonmeadow")
  assert_eq(eng.ost_route_status(), "Verified")

  // F6a/F6c: Single-flight dedup & stale delayed Track A resolving AFTER Track B never steals ownership
  mp.set_defer_deck_plays(true)
  let loads_before = mp.loaded_tracks.length()
  let _ = eng.switch_ost_track("ost_03_silverpine_highlands", 5.0, fn(_) { () })
  let _ = eng.switch_ost_track("ost_03_silverpine_highlands", 5.1, fn(_) { () })
  assert_eq(mp.loaded_tracks.length(), loads_before + 1) // single-flight: no duplicate fetch!
  let _ = eng.switch_ost_track("ost_04_starlight_canyon", 5.2, fn(_) { () })
  assert_true(mp.complete_deck_play(1)) // Track B resolves first -> becomes active
  assert_eq(eng.ost_active_id(), "ost_04_starlight_canyon")
  assert_true(mp.complete_deck_play(0)) // Stale Track A resolves LAST -> rejected!
  assert_eq(eng.ost_active_id(), "ost_04_starlight_canyon")
  assert_true(@webaudio.MediaDeckPort::live_deck_voices(mp) <= 2)

  // F5: 3 zero-progress watchdog windows trigger proved mc_audio_probe_step stall recovery -> Retry
  mp.set_defer_deck_plays(false)
  let _ = eng.step_frame(6.0)
  let _ = eng.step_frame(6.6)
  let _ = eng.step_frame(7.2)
  assert_false(eng.is_ost_deck_playing())
  assert_eq(eng.ost_route_status(), "Retry")

  // Verify debug_json parses cleanly and satisfies playtest_bot.cueRegistry (26/26 core cues + 206 v3 cues)
  let dbg = eng.debug_json(ost_index=3, adaptive=true)
  assert_eq(json_bool_field(dbg, "manifestLoaded", false), true)
  assert_eq(json_int_field(dbg, "totalCues", 0), 26)
  assert_eq(json_int_field(dbg, "loadedCues", 0), 26)
  assert_eq(json_int_field(dbg, "fallbackCount", -1), 0)
  assert_eq(json_str_field(dbg, "ostTransport", ""), "unrouted_dual_deck")
  assert_eq(json_int_field(dbg, "ostFullTrackDecodes", -1), 0)
  assert_eq(json_int_field(dbg, "ostRoutedNodes", -1), 0)
  assert_eq(json_str_field(dbg, "contextState", ""), "running")
  assert_eq(json_bool_field(dbg, "sfxReady", false), true)
  assert_eq(json_int_field(dbg, "eventsPlayed", 0), 1)
  assert_eq(json_int_field(dbg, "footstepsRecorded", 0), 1)
  assert_eq(json_str_field(dbg, "lastCue", ""), "step_grass")
  assert_eq(json_nested_int_field(dbg, "sfxV3", "totalCues", 0), 206)
  assert_eq(json_nested_int_field(dbg, "sfxV3", "totalTakes", 0), 554)
}

///|
test "Regression #444/#445: switch_ost_track before unlock never stales CtxResumed, decodes 26/26 core cues, and preserves F4 retry" {
  let ap = @webaudio.MockWebAudioPort::new()
  let mp = @webaudio.MockMediaDeckPort::new()
  let eng = SelunecraftAudioEngine::new(ap, mp)

  // Simulate app_v3.mbt:1423 calling switch_ost_track synchronously before AudioContext exists
  let _ = eng.switch_ost_track("ost_02_sunlit_moonmeadow", 0.0, fn(_) { () })
  assert_eq(eng.ost_desired_id(), "ost_02_sunlit_moonmeadow")
  assert_eq(eng.ost_route_status(), "Loading")

  // Unlock succeeds -> CtxResumed applied, sfxReady=true, all 26/26 core cues decoded
  let mut unlocked_ok = false
  eng.unlock(true, preload_core=true, fn(r) {
    if r is Ok(_) {
      unlocked_ok = true
    }
  })
  assert_true(unlocked_ok)
  assert_true(eng.is_sfx_ready())
  let dbg1 = eng.debug_json()
  assert_eq(json_bool_field(dbg1, "sfxReady", false), true)
  assert_eq(json_int_field(dbg1, "loadedCues", 0), 26)
  assert_eq(json_int_field(dbg1, "totalCues", 0), 26)

  // Inject F4 NotAllowedError on first deck play -> sfxReady stays true, needs_gesture_retry=true, retry recovers
  mp.set_fail_next_play(Some("NotAllowedError: user didn't interact"))
  let _ = eng.switch_ost_track("ost_02_sunlit_moonmeadow", 1.0, fn(_) { () })
  assert_true(eng.is_sfx_ready())
  assert_false(eng.is_ost_deck_playing())
  assert_true(eng.needs_gesture_retry())
  assert_eq(eng.ost_route_status(), "NeedsGesture")
  assert_true(eng.play_cue("step_grass", 200.0) is Admitted(_, _, _))
  let mut retried_ok = false
  eng.retry_from_gesture("ost_02_sunlit_moonmeadow", 2.0, fn(r) {
    if r is Ok(_) {
      retried_ok = true
    }
  })
  assert_true(retried_ok)
  assert_true(eng.is_ost_deck_playing())
  assert_false(eng.needs_gesture_retry())
  // Crossfade to night track increments ostSwitchCount and populates ostCrossfadeHistory
  let _ = eng.switch_ost_track("ost_08_astral_midnight", 3.0, fn(_) { () })
  assert_eq(eng.ost_active_id(), "ost_08_astral_midnight")
  let dbg2 = eng.debug_json()
  assert_eq(json_bool_field(dbg2, "sfxReady", false), true)
  assert_eq(json_bool_field(dbg2, "ostDeckPlaying", false), true)
  assert_eq(json_int_field(dbg2, "loadedCues", 0), 26)
  assert_eq(json_int_field(dbg2, "eventsPlayed", 0), 1)
  assert_eq(json_int_field(dbg2, "footstepsRecorded", 0), 1)
  assert_eq(json_int_field(dbg2, "ostSwitchCount", 0), 1)
  assert_true(dbg2.contains("\"ostCrossfadeHistory\":[{\"from\":\"ost_02_sunlit_moonmeadow\",\"to\":\"ost_08_astral_midnight\"}]"))
}

///|
test "Regression #458: pitch straight down (-1.54) and up (+1.54) keeps orthonormal listener basis and routes player-origin cues non-spatially" {
  let (ap, _mp, eng) = boot_test_engine()
  let pitches = [-1.54, 1.54, -1.5, 0.0, 0.75]
  let yaws = [0.0, 1.23, -2.45]
  for y in yaws {
    for p in pitches {
      eng.set_listener_pose(10.0, 20.0, 30.0, y, p)
      let f = ap.last_listener_forward
      let u = ap.last_listener_up
      let f_len = (f.x * f.x + f.y * f.y + f.z * f.z).sqrt()
      let u_len = (u.x * u.x + u.y * u.y + u.z * u.z).sqrt()
      let dot = f.x * u.x + f.y * u.y + f.z * u.z
      let cx = f.y * u.z - f.z * u.y
      let cy = f.z * u.x - f.x * u.z
      let cz = f.x * u.y - f.y * u.x
      let cross_len = (cx * cx + cy * cy + cz * cz).sqrt()
      assert_true(approx_eq(f_len, 1.0, eps=1.0e-5))
      assert_true(approx_eq(u_len, 1.0, eps=1.0e-5))
      assert_true(dot.abs() < 1.0e-5)
      assert_true(cross_len > 0.999)
    }
  }

  // Looking straight down (-1.54): player-origin cues route non-spatially (relative_pos == None)
  // even if world pos is passed, and near-listener (< 0.75m) cues also bypass PannerNode
  eng.set_listener_pose(10.0, 20.0, 30.0, 0.0, -1.54)
  let base_n = ap.started_voices.length()
  assert_true(
    eng.play_cue("step_grass", 100.0, pos=Some({ x: 10.0, y: 18.0, z: 30.0 }))
    is Admitted(_, _, _),
  )
  assert_eq(ap.started_voices[base_n].relative_pos, None)
  assert_true(
    eng.play_cue("mine_stone", 200.0, pos=Some({ x: 11.0, y: 19.0, z: 30.0 }))
    is Admitted(_, _, _),
  )
  assert_eq(ap.started_voices[base_n + 1].relative_pos, None)
  assert_true(
    eng.play_stalker_telegraph(
      300.0,
      { x: 10.2, y: 20.0, z: 30.0 },
      emitter_id="near-stalker",
    )
    is Admitted(_, _, _),
  )
  assert_eq(ap.started_voices[base_n + 2].relative_pos, None)
  // Distant (> 0.75m) non-player spatial cue still gets exact relative_pos
  assert_true(
    eng.play_stalker_telegraph(
      400.0,
      { x: 15.0, y: 20.0, z: 30.0 },
      emitter_id="far-stalker",
    )
    is Admitted(_, _, _),
  )
  assert_eq(ap.started_voices[base_n + 3].relative_pos, Some({ x: 5.0, y: 0.0, z: 0.0 }))
}

///|
test "Upgrade #466: -20% music volume, step_footstep, update_world_ambience, and material break/place/swing/shrine SFX" {
  let (ap, _mp, eng) = boot_test_engine()
  assert_true(approx_eq(eng.snapshot().music_vol, 0.60))
  assert_true(approx_eq(eng.ost_base_volume(), 0.48))

  // Material break/place/swing/shrine SFX all play cleanly on non-spatial player bus
  match eng.play_block_break(1, 100.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  match eng.play_block_place(3, 200.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  match eng.play_weapon_swing(300.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  match eng.play_shrine_chime(400.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }

  // step_footstep fires footsteps when walking on grass & jump/land events
  let before_steps = json_int_field(eng.debug_json(), "footstepsRecorded", 0)
  eng.step_footstep(0.6, true, false, true, 1, false, 0.0, false, false, 500.0)
  eng.step_footstep(0.6, true, false, true, 1, false, 0.0, false, false, 800.0)
  let after_steps = json_int_field(eng.debug_json(), "footstepsRecorded", 0)
  assert_true(after_steps > before_steps)

  // update_world_ambience starts & dynamically updates meadow/night/shrine ambient beds
  eng.update_world_ambience(10.0, true, 0.85, false, 20.0, 15, "Moonmeadow", 1.0, 1000.0)
  assert_true(eng.snapshot().telemetry.active_ambient_beds >= 2)
  let gain_updates_before = ap.voice_gain_updates.length()
  eng.update_world_ambience(60.0, false, 0.30, false, 14.0, 0, "Lunar Grotto", 2.0, 1500.0)
  assert_true(ap.voice_gain_updates.length() > gain_updates_before)
}

///|
test "zone crossfade: 4.75 s between two biome zones, 4.0 s otherwise, and the setting is one-shot" {
  assert_true(ost_track_is_biome_zone("ost_02_sunlit_moonmeadow"))
  assert_true(ost_track_is_biome_zone("ost_03_silverpine_highlands"))
  assert_true(ost_track_is_biome_zone("ost_04_starlight_canyon"))
  assert_true(ost_track_is_biome_zone("ost_05_caverns_of_liquid_starlight"))
  assert_false(ost_track_is_biome_zone("ost_08_astral_midnight"))
  assert_false(ost_track_is_biome_zone(""))
  let zone = ost_adaptive_crossfade_sec(
    "ost_02_sunlit_moonmeadow", "ost_03_silverpine_highlands",
  )
  assert_true(zone >= 4.5 && zone <= 5.0)
  assert_true(
    approx_eq(
      ost_adaptive_crossfade_sec(
        "ost_02_sunlit_moonmeadow", "ost_08_astral_midnight",
      ),
      @webaudio.OST_CROSSFADE_DURATION_SEC,
    ),
  )
  assert_true(
    approx_eq(
      ost_adaptive_crossfade_sec("", "ost_03_silverpine_highlands"),
      @webaudio.OST_CROSSFADE_DURATION_SEC,
    ),
  )
  // Director: the requested length applies to one crossfade, then the default returns.
  let mport = @webaudio.MockMediaDeckPort::new()
  let dir = @webaudio.OstCrossfadeDirector::new(mport)
  assert_true(approx_eq(dir.next_crossfade_sec(), 4.0))
  dir.set_next_crossfade_sec(zone)
  assert_true(approx_eq(dir.next_crossfade_sec(), 4.75))
  dir.set_next_crossfade_sec(0.0 / 0.0)
  assert_true(approx_eq(dir.next_crossfade_sec(), 4.75))
  dir.set_next_crossfade_sec(99.0)
  assert_true(approx_eq(dir.next_crossfade_sec(), 12.0))
}

///|
test "Track 2B: distinct combat hit and kill SFX separate from weapon swing" {
  let (ap, _mp, eng) = boot_test_engine()
  // Air swing plays fx.combat.weapon_swing
  match eng.play_weapon_swing(100.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  assert_eq(eng.last_v3_cue, "fx.combat.weapon_swing")

  // Confirmed weapon hit plays fx.combat.contact (distinct from swing)
  match eng.play_combat_hit(160.0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  assert_eq(eng.last_v3_cue, "fx.combat.contact")

  // Critical weapon hit plays fx.combat.critical
  match eng.play_combat_hit(220.0, critical=true) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  assert_eq(eng.last_v3_cue, "fx.combat.critical")

  // Kill impact plays fx.combat.critical (pitched down 0.92) + optional species death cue
  let voices_before_kill = ap.started_voices.length()
  match eng.play_combat_kill(300.0, species_id=0) {
    Admitted(h, _, _) => ap.fire_voice_ended(h)
    _ => assert_true(false)
  }
  assert_true(ap.started_voices.length() >= voices_before_kill + 2)
  assert_true(approx_eq(ap.started_voices[voices_before_kill].playback_rate, 0.92))
  assert_eq(eng.last_v3_cue, "mob.glowsheep.death")
}

///|
test "Track 2B: formal OST switch admission via ost_switch_allowed and equal-power weights" {
  // Formal equal-power weights preserve unit energy w_out^2 + w_in^2 = 1.0
  let (o0, i0) = ost_formal_equal_power_weights(0.0)
  assert_true(approx_eq(o0, 1.0) && approx_eq(i0, 0.0))
  let (o5, i5) = ost_formal_equal_power_weights(0.5)
  assert_true((o5 * o5 + i5 * i5 - 1.0).abs() < 0.002)
  let (o1, i1) = ost_formal_equal_power_weights(1.0)
  assert_true(approx_eq(o1, 0.0) && approx_eq(i1, 1.0))

  let (_ap, _mp, eng) = boot_test_engine()
  // Initial adaptive start commits immediately at t=0.0
  assert_true(
    eng.request_adaptive_ost_track("ost_02_sunlit_moonmeadow", 0.0, fn(_) { () }),
  )
  let _ = eng.step_frame(0.1)

  // Candidate starts confirmation at t=5.0 -> rejected (< 6s confirm and < 20s dwell)
  assert_false(
    eng.request_adaptive_ost_track(
      "ost_03_silverpine_highlands",
      5.0,
      fn(_) { () },
    ),
  )
  // Still < 20s standard dwell at t=12.0 (even with 7s confirm) -> rejected
  assert_false(
    eng.request_adaptive_ost_track(
      "ost_03_silverpine_highlands",
      12.0,
      fn(_) { () },
    ),
  )
  // Urgent track with >= 8s dwell and >= 6s confirm is admitted at t=19.0
  assert_false(
    eng.request_adaptive_ost_track(
      "ost_09_ripples_at_the_edge_of_sleep",
      12.5,
      fn(_) { () },
      urgent=true,
    ),
  )
  assert_true(
    eng.request_adaptive_ost_track(
      "ost_09_ripples_at_the_edge_of_sleep",
      19.0,
      fn(_) { () },
      urgent=true,
    ),
  )
  // During active 4.0s crossfade (t=21.0), equal-power weights are synced via @audio_kernel
  let mid_sample = eng.step_frame(21.0)
  assert_true(mid_sample.active)
  let base = eng.ost_base_volume()
  let (ew_out, ew_in) = ost_formal_equal_power_weights(mid_sample.progress)
  assert_true((mid_sample.outgoing_gain - base * ew_out).abs() < 1.0e-5)
  assert_true((mid_sample.incoming_gain - base * ew_in).abs() < 1.0e-5)
  // Cannot switch again while fade is active even with override
  assert_false(
    eng.can_admit_adaptive_ost_switch(
      "ost_04_starlight_canyon",
      21.0,
      confirm_ms_override=Some(8000),
    ),
  )
  // Finish crossfade at t=24.0
  let done_sample = eng.step_frame(24.0)
  assert_false(done_sample.active)

  // Standard biome switch admitted once >= 20s dwell past t=19.0 (t=40.0) and >= 6s confirm
  assert_false(
    eng.request_adaptive_ost_track(
      "ost_03_silverpine_highlands",
      33.5,
      fn(_) { () },
    ),
  )
  assert_true(
    eng.request_adaptive_ost_track(
      "ost_03_silverpine_highlands",
      40.0,
      fn(_) { () },
    ),
  )
  let _ = eng.step_frame(46.0)
  let (adapt60, biome60) = eng.ost_switches_in_60s(46.0)
  assert_eq(adapt60, 2)
  assert_eq(biome60, 1)

  // Manual switch_ost_track (F6 parity) still bypasses adaptive dwell/confirmation immediately
  let _ = eng.switch_ost_track("ost_04_starlight_canyon", 46.5, fn(_) { () })
  assert_eq(eng.snapshot().active_ost_track, "ost_04_starlight_canyon")
}
