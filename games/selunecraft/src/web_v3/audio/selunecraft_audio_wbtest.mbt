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

  // Midpoint at t = 12.0 s (progress = 0.5): equal-power constant sum of squares = 0.75^2 = 0.5625
  let mid = eng.step_frame(12.0)
  assert_true(mid.active)
  assert_true(approx_eq(mid.progress, 0.5))
  assert_true(
    approx_eq(
      mid.incoming_gain * mid.incoming_gain +
      mid.outgoing_gain * mid.outgoing_gain,
      0.75 * 0.75,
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
  // Unlock automatically fetched & decoded all 29 core takes without any manual preload_take()
  assert_eq(sfx_v3_core_preload_cues.length(), 29)
  assert_eq(ap.fetched_urls.length(), 29)
  assert_true(eng.snapshot().telemetry.cached_buffers >= 29)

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
  assert_true(approx_eq(eng.ost_base_volume(), 0.75))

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

  // Toggle mute off -> immediately restores running gains
  assert_false(eng.toggle_mute())
  assert_true(approx_eq(eng.ost_base_volume(), 0.75))
  assert_true(approx_eq(mp.gain_log[mp.gain_log.length() - 1].gain, 0.75))

  // set_volumes -> immediately scales running SFX, ambient, and OST (0.5 * 0.4 = 0.20, no fixed 0.75!)
  eng.set_volumes(master=0.5, music=0.4, ambience=0.6, sfx=0.5)
  assert_true(approx_eq(eng.ost_base_volume(), 0.20))
  assert_true(approx_eq(mp.gain_log[mp.gain_log.length() - 1].gain, 0.20))
  let last_amb = ap.voice_gain_updates[ap.voice_gain_updates.length() - 1]
  assert_eq(last_amb.0, bed_h.val)
  assert_true(approx_eq(last_amb.1, 0.5 * (0.5 * 0.6)))

  // apply_default_volumes -> restores defaults (master=1.0, music=0.75, ambience=0.80, sfx=0.90)
  eng.apply_default_volumes()
  assert_false(eng.is_muted())
  assert_true(approx_eq(eng.ost_base_volume(), 0.75))
  assert_true(approx_eq(mp.gain_log[mp.gain_log.length() - 1].gain, 0.75))
}
