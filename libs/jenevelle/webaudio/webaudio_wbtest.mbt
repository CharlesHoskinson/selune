///|
/// Whitebox tests for `libs/jenevelle/webaudio` covering all 12 Web Audio &
/// Streaming OST requirements (`SWB3-022` through `SWB3-032`, `SWB3-078`) and
/// negative controls across `native`, `js`, and `wasm-gc`.

///|
fn test_sha256(tag : String) -> String {
  let base = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789ab"
  let suffix = match tag.length() {
    0 => "0000"
    1 => "000" + tag
    2 => "00" + tag
    3 => "0" + tag
    _ => tag.unsafe_substring(start=0, end=4)
  }
  base + suffix
}

///|
fn mk_take(
  take_id : String,
  path : String,
  tag : String,
  flagged~ : Bool = false,
  lufs~ : Double = -18.0,
) -> TakeSpec {
  {
    take_id,
    path,
    sha256: test_sha256(tag),
    bytes: 8192,
    sample_rate_hz: 48000,
    channels: 2,
    measured_lufs: lufs,
    true_peak_dbtp: -3.2,
    audition_flag: flagged,
  }
}

///|
fn mk_cue(
  cue_id : String,
  category : String,
  takes : Array[TakeSpec],
  replaces_v2~ : String? = None,
  looping~ : Bool = false,
  cooldown_ms~ : Int = 0,
  max_voices~ : Int = 2,
  priority~ : Int = 5,
  spatial~ : Bool = false,
  ref_distance~ : Double = 2.0,
  max_distance~ : Double = 26.0,
  duck_eligible~ : Bool = false,
) -> CueSpec {
  {
    cue_id,
    category,
    replaces_v2,
    looping,
    target_lufs: -18.0,
    cooldown_ms,
    max_voices,
    priority,
    spatial,
    ref_distance,
    max_distance,
    rolloff_factor: 0.85,
    duck_eligible,
    takes,
  }
}

///|
fn approx(a : Double, b : Double, eps~ : Double = 1.0e-4) -> Bool {
  (a - b).abs() <= eps
}

///|
test "SWB3-022: gesture admission resumes single context and ignores stale decodes after dispose" {
  let port = MockWebAudioPort::new()
  let mixer = WebAudioMixer::new(port)

  // Untrusted gesture cannot unlock and playing before unlock is rejected
  let mut err_seen = false
  mixer.unlock_with_gesture(false, fn(r) {
    match r {
      Err(GestureRequired) => err_seen = true
      _ => ()
    }
  })
  assert_true(err_seen)
  assert_eq(mixer.phase(), NeedsGesture)
  assert_eq(port.contexts_created, 0)
  assert_eq(
    mixer.play(PlayRequest::new("dir.ui.click", 100.0)),
    RejectedNotUnlocked,
  )

  // First trusted gesture creates and resumes ONE AudioContext
  let mut unlocked_phase = Uninitialized
  mixer.unlock_with_gesture(true, fn(r) {
    match r {
      Ok(p) => unlocked_phase = p
      Err(_) => ()
    }
  })
  assert_eq(unlocked_phase, Running)
  assert_eq(port.contexts_created, 1)

  // Suspend + second trusted gesture resumes SAME context (no 2nd context created)
  mixer.suspend(fn(_) { () })
  assert_eq(mixer.phase(), Suspended)
  mixer.unlock_with_gesture(true, fn(_) { () })
  assert_eq(mixer.phase(), Running)
  assert_eq(port.contexts_created, 1)

  // Deferred decode delivered AFTER dispose is ignored and never leaks buffers
  port.defer_decodes = true
  let mut late_callback_ran = false
  let _ = mixer.decode_take("stale_take", Bytes::make(64, b'\x01'), fn(r) {
    match r {
      Ok(_) => late_callback_ran = true
      Err(_) => ()
    }
  })
  mixer.dispose()
  assert_eq(mixer.phase(), Disposed)
  let _ = port.force_deliver_stale_decode(0)
  assert_false(late_callback_ran)
  assert_eq(mixer.telemetry().stale_callbacks_ignored, 1)
  assert_eq(port.buffers_live, 0)
  assert_eq(
    mixer.play(PlayRequest::new("dir.ui.click", 200.0)),
    RejectedNotUnlocked,
  )
}

///|
test "SWB3-023: manifest integrity validates cue/take counts and rejects missing or duplicate takes" {
  let c1 = mk_cue("dir.ui.click", "ui", [
    mk_take("ui_1", "dir.ui.click/v1.mp3", "0001"),
    mk_take("ui_2", "dir.ui.click/v2.mp3", "0002"),
  ])
  let c2 = mk_cue("act.step.grass", "footstep", [
    mk_take("step_1", "act.step.grass/v1.mp3", "0003"),
  ])
  let good : SoundBankManifest = {
    schema: "selunecraft-sfx-v3-manifest/1",
    expected_cue_count: 2,
    expected_take_count: 3,
    cues: [c1, c2],
  }
  assert_true(validate_sound_bank_manifest(good) is Ok(_))

  // Negative control 1: dropped take fails expected_take_count
  let dropped : SoundBankManifest = { ..good, expected_take_count: 4 }
  assert_true(validate_sound_bank_manifest(dropped) is Err(_))

  // Negative control 2: duplicate take_id rejected
  let dup_cue = mk_cue("act.step.stone", "footstep", [
    mk_take("ui_1", "act.step.stone/v1.mp3", "0004"),
  ])
  let dup_manifest : SoundBankManifest = {
    schema: "selunecraft-sfx-v3-manifest/1",
    expected_cue_count: 2,
    expected_take_count: 3,
    cues: [c1, dup_cue],
  }
  assert_true(validate_sound_bank_manifest(dup_manifest) is Err(_))

  // Negative control 3: malformed non-64-hex sha256 rejected
  let bad_hash = mk_cue("act.bad", "ui", [
    {
      take_id: "bad_1",
      path: "act.bad/v1.mp3",
      sha256: "not-a-sha256",
      bytes: 1024,
      sample_rate_hz: 48000,
      channels: 2,
      measured_lufs: -18.0,
      true_peak_dbtp: -3.0,
      audition_flag: false,
    },
  ])
  assert_true(
    validate_sound_bank_manifest({
      schema: "selunecraft-sfx-v3-manifest/1",
      expected_cue_count: 1,
      expected_take_count: 1,
      cues: [bad_hash],
    })
    is Err(_),
  )
}

///|
test "SWB3-024: decoded-first round-robin uses ready unflagged takes without stalling on undecoded takes" {
  let port = MockWebAudioPort::new()
  port.defer_decodes = true
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })

  mixer.register_cue(
    mk_cue("act.item.pickup", "item", [
      mk_take("pick_0", "act.item.pickup/v1.mp3", "0010", flagged=true),
      mk_take("pick_1", "act.item.pickup/v2.mp3", "0011", flagged=false),
      mk_take("pick_2", "act.item.pickup/v3.mp3", "0012", flagged=false),
    ]),
  )

  // Start decoding all 3, but complete ONLY pick_2 out of order first
  let _ = mixer.decode_take("pick_0", Bytes::make(32, b'\x01'), fn(_) { () })
  let _ = mixer.decode_take("pick_1", Bytes::make(32, b'\x02'), fn(_) { () })
  let _ = mixer.decode_take("pick_2", Bytes::make(32, b'\x03'), fn(_) { () })
  assert_true(port.complete_decode(2)) // pick_2 ready first

  // Play twice before pick_1 finishes -> must reuse ready pick_2 instead of stalling!
  match mixer.play(PlayRequest::new("act.item.pickup", 100.0)) {
    Admitted(h, tid, _) => {
      assert_eq(tid, "pick_2")
      port.fire_voice_ended(h)
    }
    _ => assert_true(false)
  }
  match mixer.play(PlayRequest::new("act.item.pickup", 200.0)) {
    Admitted(h, tid, _) => {
      assert_eq(tid, "pick_2")
      port.fire_voice_ended(h)
    }
    _ => assert_true(false)
  }

  // Now complete flagged pick_0 and unflagged pick_1 -> rotates strictly over unflagged pick_1 <-> pick_2
  assert_true(port.complete_decode(0))
  assert_true(port.complete_decode(1))
  let seq : Array[String] = []
  let mut t = 300.0
  for _i = 0; _i < 4; _i = _i + 1 {
    match mixer.play(PlayRequest::new("act.item.pickup", t)) {
      Admitted(h, tid, _) => {
        seq.push(tid)
        port.fire_voice_ended(h)
      }
      _ => assert_true(false)
    }
    t = t + 100.0
  }
  assert_eq(seq, ["pick_1", "pick_2", "pick_1", "pick_2"])
}

///|
test "SWB3-025: per-emitter cooldown isolates simultaneous mobs without advancing cursor on suppression" {
  let port = MockWebAudioPort::new()
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })

  mixer.register_cue(
    mk_cue(
      "mob.glowsheep.hurt",
      "creature",
      [
        mk_take("sheep_0", "mob.glowsheep.hurt/v1.mp3", "0020"),
        mk_take("sheep_1", "mob.glowsheep.hurt/v2.mp3", "0021"),
      ],
      cooldown_ms=500,
      max_voices=2,
    ),
  )
  let _ = mixer.decode_take("sheep_0", Bytes::make(32, b'\x01'), fn(_) { () })
  let _ = mixer.decode_take("sheep_1", Bytes::make(32, b'\x02'), fn(_) { () })

  // Emitter A plays take 0
  let h_a = match
    mixer.play(PlayRequest::new("mob.glowsheep.hurt", 1000.0, emitter_id="mob-a")) {
    Admitted(h, tid, _) => {
      assert_eq(tid, "sheep_0")
      h
    }
    _ => {
      assert_true(false)
      { id: 0, gen: 0 }
    }
  }
  // Repeat emitter A within 500 ms -> RejectedCooldown (must NOT advance cursor!)
  assert_eq(
    mixer.play(PlayRequest::new("mob.glowsheep.hurt", 1100.0, emitter_id="mob-a")),
    RejectedCooldown,
  )
  // Distinct simultaneous emitter B at same time -> admitted with next cursor take 1
  let h_b = match
    mixer.play(PlayRequest::new("mob.glowsheep.hurt", 1100.0, emitter_id="mob-b")) {
    Admitted(h, tid, _) => {
      assert_eq(tid, "sheep_1")
      h
    }
    _ => {
      assert_true(false)
      { id: 0, gen: 0 }
    }
  }
  port.fire_voice_ended(h_a)
  port.fire_voice_ended(h_b)
}

///|
test "SWB3-026 & SWB3-027: priority >= 10 reservation, priority 9 category cap, and hard act.player.hurt cap 1" {
  let port = MockWebAudioPort::new()
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })

  // Register 4 low-priority creature idles (category "creature" limit = 4) + telegraph (p10) + hurt (p8, max_voices=1)
  let idle_ids = [
    "mob.glowsheep.idle",
    "mob.petalhare.idle",
    "mob.pinehorn.idle",
    "mob.moonwisp.idle",
  ]
  for i = 0; i < idle_ids.length(); i = i + 1 {
    let cid = idle_ids[i]
    let tid = "idle_" + i.to_string()
    mixer.register_cue(
      mk_cue(cid, "creature", [mk_take(tid, cid + "/v1.mp3", "003" + i.to_string())], priority=2, max_voices=2),
    )
    let _ = mixer.decode_take(tid, Bytes::make(32, b'\x01'), fn(_) { () })
  }
  mixer.register_cue(
    mk_cue(
      "mob.shadowstalker.telegraph",
      "creature",
      [
        mk_take("tele_0", "mob.shadowstalker.telegraph/v1.mp3", "0040"),
        mk_take("tele_1", "mob.shadowstalker.telegraph/v2.mp3", "0041"),
        mk_take("tele_2", "mob.shadowstalker.telegraph/v3.mp3", "0042"),
      ],
      priority=10,
      max_voices=4,
    ),
  )
  let _ = mixer.decode_take("tele_0", Bytes::make(32, b'\x01'), fn(_) { () })
  let _ = mixer.decode_take("tele_1", Bytes::make(32, b'\x02'), fn(_) { () })
  let _ = mixer.decode_take("tele_2", Bytes::make(32, b'\x03'), fn(_) { () })
  mixer.register_cue(
    mk_cue(
      "act.player.hurt",
      "combat",
      [mk_take("hurt_0", "act.player.hurt/v1.mp3", "0043")],
      priority=8,
      max_voices=1,
    ),
  )
  let _ = mixer.decode_take("hurt_0", Bytes::make(32, b'\x04'), fn(_) { () })

  // Saturate creature category (4 voices active)
  for i = 0; i < idle_ids.length(); i = i + 1 {
    assert_true(
      mixer.play(PlayRequest::new(idle_ids[i], 100.0 + i.to_double()))
      is Admitted(_, _, _),
    )
  }
  assert_eq(mixer.telemetry().active_voices, 4)

  // Priority 9 obeys ordinary category cap -> RejectedCategoryCap
  assert_eq(
    mixer.play(
      PlayRequest::new(
        "mob.shadowstalker.telegraph",
        150.0,
        priority_override=Some(9),
      ),
    ),
    RejectedCategoryCap,
  )

  // Three simultaneous priority-10 telegraphs bypass soft category cap & preempt 3 low-priority idles
  for k = 0; k < 3; k = k + 1 {
    assert_true(
      mixer.play(
        PlayRequest::new(
          "mob.shadowstalker.telegraph",
          200.0 + k.to_double(),
          emitter_id="stalker-" + k.to_string(),
        ),
      )
      is Admitted(_, _, _),
    )
  }
  assert_eq(mixer.telemetry().active_voices, 4)
  assert_eq(mixer.telemetry().retiring_voices, 3)

  // Priority 11 also uses the priority admission path (preempts the 4th idle into retiring slot 4)
  assert_true(
    mixer.play(
      PlayRequest::new(
        "mob.shadowstalker.telegraph",
        250.0,
        emitter_id="stalker-boss",
        priority_override=Some(11),
      ),
    )
    is Admitted(_, _, _),
  )
  assert_eq(mixer.telemetry().active_voices, 4)
  assert_eq(mixer.telemetry().retiring_voices, 4)

  // SWB3-028: Full retiring pool (4/4) MUST refuse a 5th preemption!
  assert_eq(
    mixer.play(
      PlayRequest::new(
        "act.player.hurt",
        260.0,
        bypass_cooldown=true,
        priority_override=Some(12),
      ),
    ),
    RejectedRetiringPoolFull,
  )

  // Reset and verify SWB3-027: hard per-cue cap=1 on act.player.hurt blocks overlapping hurt even at p8/p10
  mixer.reset()
  let _ = mixer.decode_take("hurt_0", Bytes::make(32, b'\x04'), fn(_) { () })
  assert_true(
    mixer.play(PlayRequest::new("act.player.hurt", 500.0, bypass_cooldown=true))
    is Admitted(_, _, _),
  )
  assert_eq(
    mixer.play(PlayRequest::new("act.player.hurt", 501.0, bypass_cooldown=true)),
    RejectedCueCap,
  )
  assert_eq(
    mixer.play(
      PlayRequest::new(
        "act.player.hurt",
        502.0,
        bypass_cooldown=true,
        priority_override=Some(10),
      ),
    ),
    RejectedCueCap,
  )
}

///|
test "SWB3-028: 30 ms choke fade scheduled before stop and retiring slot frees on end" {
  let port = MockWebAudioPort::new()
  port.now_sec = 5.0
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })

  for i = 0; i < 5; i = i + 1 {
    let cid = "cue_" + i.to_string()
    let tid = "t_" + i.to_string()
    let prio = if i == 4 { 10 } else { 3 }
    mixer.register_cue(
      mk_cue(cid, "creature", [mk_take(tid, cid + "/v1.mp3", "005" + i.to_string())], priority=prio, max_voices=4),
    )
    let _ = mixer.decode_take(tid, Bytes::make(32, b'\x01'), fn(_) { () })
  }

  let handles : Array[VoiceNodeHandle] = []
  for i = 0; i < 4; i = i + 1 {
    match mixer.play(PlayRequest::new("cue_" + i.to_string(), 100.0 + i.to_double())) {
      Admitted(h, _, _) => handles.push(h)
      _ => assert_true(false)
    }
  }
  // Preempt oldest voice (handles[0]) at t = 5.0 s -> ramp reaches 0.0 at t = 5.030 s
  assert_true(mixer.play(PlayRequest::new("cue_4", 200.0)) is Admitted(_, _, _))
  assert_eq(port.choke_ramps.length(), 1)
  let ramp = port.choke_ramps[0]
  assert_eq(ramp.handle, handles[0])
  assert_eq(ramp.target_gain, 0.0)
  assert_true(approx(ramp.end_time_sec - ramp.start_time_sec, 0.030))
  assert_eq(mixer.telemetry().retiring_voices, 1)

  // Once retiring tail finishes, retiring slot returns to 0
  port.fire_voice_ended(handles[0])
  assert_eq(mixer.telemetry().retiring_voices, 0)
}

///|
test "SWB3-029: floating listener origin works past 1,000 blocks including x=2147483656 with zero-taper cutoff" {
  // Wide world coordinate past 2^31: listener at x = 2147483656.0, cue 5 blocks away
  let wide_listener : ListenerPose = {
    pos: { x: 2147483656.0, y: 64.0, z: -500000.0 },
    forward: { x: 0.0, y: 0.0, z: -1.0 },
    up: { x: 0.0, y: 1.0, z: 0.0 },
  }
  let near_source : Vec3d = { x: 2147483661.0, y: 64.0, z: -500000.0 }
  let sp_wide = compute_spatial_sample(wide_listener, near_source, 2.0, 26.0, 0.85)
  assert_true(sp_wide.audible)
  assert_true(approx(sp_wide.relative_pos.x, 5.0))
  assert_true(approx(sp_wide.distance, 5.0))
  assert_true(sp_wide.attenuation_gain > 0.0 && sp_wide.attenuation_gain < 1.0)

  // Inside ref_distance -> unity gain 1.0
  let at_ref = compute_spatial_sample(
    wide_listener,
    { x: 2147483658.0, y: 64.0, z: -500000.0 },
    2.0,
    26.0,
    0.85,
  )
  assert_eq(at_ref.attenuation_gain, 1.0)
  assert_true(at_ref.audible)

  // At and beyond max_distance -> strictly zero gain & inaudible
  let at_max = compute_spatial_sample(
    wide_listener,
    { x: 2147483682.0, y: 64.0, z: -500000.0 },
    2.0,
    26.0,
    0.85,
  )
  assert_eq(at_max.attenuation_gain, 0.0)
  assert_false(at_max.audible)

  // End-to-end mixer play at wide coordinate transmits relative offset (5, 0, 0) to panner
  let port = MockWebAudioPort::new()
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })
  mixer.set_listener_pose(wide_listener)
  mixer.register_cue(
    mk_cue(
      "mob.shadowstalker.telegraph",
      "creature",
      [mk_take("st_0", "st/v1.mp3", "0060")],
      spatial=true,
      ref_distance=2.0,
      max_distance=26.0,
      priority=10,
    ),
  )
  let _ = mixer.decode_take("st_0", Bytes::make(32, b'\x01'), fn(_) { () })
  assert_true(
    mixer.play(
      PlayRequest::new(
        "mob.shadowstalker.telegraph",
        100.0,
        world_pos=Some(near_source),
      ),
    )
    is Admitted(_, _, _),
  )
  assert_eq(port.started_voices[0].relative_pos, Some({ x: 5.0, y: 0.0, z: 0.0 }))
  // Beyond max_distance -> RejectedOutOfRange
  assert_eq(
    mixer.play(
      PlayRequest::new(
        "mob.shadowstalker.telegraph",
        200.0,
        world_pos=Some({ x: 2147483700.0, y: 64.0, z: -500000.0 }),
      ),
    ),
    RejectedOutOfRange,
  )
}

///|
test "SWB3-030: ambient loop ownership transfers cleanly on world epoch and ignores late old-world decodes" {
  let port = MockWebAudioPort::new()
  port.defer_decodes = true
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })

  mixer.register_cue(
    mk_cue(
      "amb.bed.moonmeadow",
      "ambience",
      [mk_take("bed_meadow", "amb.bed.moonmeadow/v1.mp3", "0070")],
      looping=true,
    ),
  )
  mixer.register_cue(
    mk_cue(
      "amb.bed.cave_depths",
      "ambience",
      [mk_take("bed_cave", "amb.bed.cave_depths/v1.mp3", "0071")],
      looping=true,
    ),
  )

  // Start meadow bed in epoch 1 (completes) and cave bed in epoch 1 (stays pending)
  let mut meadow_started = false
  let mut stale_cave_started = false
  let _ = mixer.start_ambient_bed(
    "wind",
    "amb.bed.moonmeadow",
    Bytes::make(64, b'\x01'),
    fn(r) { if r is Ok(_) { meadow_started = true } },
  )
  let _ = mixer.start_ambient_bed(
    "cave",
    "amb.bed.cave_depths",
    Bytes::make(64, b'\x02'),
    fn(r) { if r is Ok(_) { stale_cave_started = true } },
  )
  assert_true(port.complete_decode(0))
  assert_true(meadow_started)
  assert_eq(mixer.telemetry().active_ambient_beds, 1)

  // Change world -> epoch 2 stops epoch-1 beds and aborts pending epoch-1 decodes
  assert_eq(mixer.advance_world_epoch(), 2)
  assert_eq(mixer.telemetry().active_ambient_beds, 0)
  assert_eq(port.live_nodes(), 0)

  // Force-delivering stale epoch-1 cave decode MUST NOT restart the old-world loop
  let _ = port.force_deliver_stale_decode(1)
  assert_false(stale_cave_started)
  assert_eq(mixer.telemetry().active_ambient_beds, 0)
  assert_eq(port.live_nodes(), 0)
}

///|
test "SWB3-031 & SWB3-032: gameplay combat routing and idempotent once-only voice/node settlement" {
  // SWB3-031: outgoing melee hit routes to combat_swing + fx.combat.contact, NEVER act.player.hurt
  let hit_cues = route_gameplay_combat_cues(PlayerMeleeHit)
  assert_eq(hit_cues, ["combat_swing", "fx.combat.contact"])
  assert_false(hit_cues.contains("act.player.hurt"))
  assert_eq(route_gameplay_combat_cues(PlayerIncomingDamage), ["act.player.hurt"])
  assert_eq(route_gameplay_combat_cues(PlayerMeleeGlance), ["fx.combat.glance"])
  assert_eq(route_gameplay_combat_cues(PlayerMeleeAirSwing), ["combat_swing"])

  // SWB3-032: duplicate on_ended callbacks settle once; reset returns live nodes & bytes to 0
  let port = MockWebAudioPort::new()
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })
  mixer.register_cue(
    mk_cue("fx.combat.contact", "combat", [
      mk_take("hit_0", "fx.combat.contact/v1.mp3", "0080"),
    ]),
  )
  let _ = mixer.decode_take("hit_0", Bytes::make(128, b'\x01'), fn(_) { () })
  let h = match mixer.play(PlayRequest::new("fx.combat.contact", 100.0)) {
    Admitted(vh, _, _) => vh
    _ => {
      assert_true(false)
      { id: 0, gen: 0 }
    }
  }
  port.fire_duplicate_voice_ended(h)
  assert_eq(mixer.telemetry().active_voices, 0)
  assert_eq(mixer.telemetry().duplicate_end_callbacks_ignored, 1)

  // Inject decode failure -> reported cleanly without leaking buffers
  port.fail_next_decode = true
  let mut saw_decode_err = false
  let _ = mixer.decode_take("bad_take", Bytes::make(32, b'\x09'), fn(r) {
    match r {
      Err(DecodeFailed(_)) => saw_decode_err = true
      _ => ()
    }
  })
  assert_true(saw_decode_err)

  mixer.reset()
  let tel = mixer.telemetry()
  assert_eq(tel.active_voices, 0)
  assert_eq(tel.retiring_voices, 0)
  assert_eq(tel.active_ambient_beds, 0)
  assert_eq(tel.cached_buffers, 0)
  assert_eq(tel.cached_pcm_bytes, 0)
  assert_eq(tel.live_host_nodes, 0)
  assert_eq(port.buffers_live, 0)
  assert_eq(port.buffer_bytes_live, 0)
}

///|
test "SWB3-078: 4.0-second equal-power streaming OST crossfade preserves constant power at midpoint" {
  // Pure curve check: out^2 + in^2 == 1.0 across entire 4.0s curve (never linear 0.5 dip)
  for step = 0; step <= 8; step = step + 1 {
    let u = step.to_double() / 8.0
    let (w_out, w_in) = equal_power_crossfade_gains(u)
    assert_true(approx(w_out * w_out + w_in * w_in, 1.0, eps=1.0e-6))
  }
  let (mid_out, mid_in) = equal_power_crossfade_gains(0.5)
  assert_true(approx(mid_out, 0.70710678, eps=1.0e-5))
  assert_true(approx(mid_in, 0.70710678, eps=1.0e-5))
  // Negative control comparison: linear midpoint 0.5^2 + 0.5^2 = 0.5 dips 3 dB below equal-power 1.0
  assert_true(mid_out * mid_out + mid_in * mid_in > 0.99)

  // End-to-end OstCrossfadeDirector driving two streaming HTMLMediaElement decks from MoonBit
  let deck_port = MockMediaDeckPort::new()
  let director = OstCrossfadeDirector::new(deck_port, base_volume=1.0)
  let ctx : ContextHandle = { id: 1, gen: 1 }
  assert_true(director.init_decks(ctx) is Ok(_))
  assert_eq(deck_port.live_decks.length(), 2)

  // Track 1 starts immediately on DeckA
  let mut ready1 = false
  let _ = director.switch_track(
    "ost_02_sunlit_moonmeadow",
    "./audio/ost/ost_02.mp3",
    true,
    10.0,
    fn(r) { if r is Ok(_) { ready1 = true } },
  )
  assert_true(ready1)

  // Switch to Track 2 at t = 20.0 s -> 4.0 s equal-power crossfade to DeckB
  let mut ready2 = false
  let _ = director.switch_track(
    "ost_08_astral_midnight",
    "./audio/ost/ost_08.mp3",
    true,
    20.0,
    fn(r) { if r is Ok(_) { ready2 = true } },
  )
  assert_true(ready2)

  // At midpoint t = 22.0 s (progress = 0.5): equal-power gains = sqrt(0.5) each, sum of squares = 1.0
  let mid = director.tick(22.0)
  assert_true(mid.active)
  assert_eq(mid.active_deck, DeckB)
  assert_eq(mid.outgoing_deck, Some(DeckA))
  assert_true(approx(mid.progress, 0.5))
  assert_true(
    approx(
      mid.incoming_gain * mid.incoming_gain +
      mid.outgoing_gain * mid.outgoing_gain,
      1.0,
      eps=1.0e-5,
    ),
  )

  // At t = 24.0 s (progress = 1.0): crossfade completes and DeckA is stopped cleanly
  let done = director.tick(24.0)
  assert_false(done.active)
  assert_true(approx(done.incoming_gain, 1.0))
  assert_true(approx(done.outgoing_gain, 0.0))
  assert_eq(deck_port.stopped_decks.length(), 1)

  director.dispose()
  assert_eq(deck_port.live_decks.length(), 0)
}

///|
test "SWB3-022 & SWB3-078: BrowserWebAudioPort and BrowserMediaDeckPort default cleanly to headless NotBootstrapped" {
  let audio_port = BrowserWebAudioPort::new_headless()
  let deck_port = BrowserMediaDeckPort::new_headless()
  assert_false(audio_port.is_bootstrapped())
  assert_false(deck_port.is_bootstrapped())

  let mixer = WebAudioMixer::new(audio_port)
  let mut saw_unavail = false
  mixer.unlock_with_gesture(true, fn(r) {
    match r {
      Err(BackendUnavailable(_)) => saw_unavail = true
      _ => ()
    }
  })
  assert_true(saw_unavail)

  let director = OstCrossfadeDirector::new(deck_port)
  assert_true(director.init_decks({ id: 1, gen: 1 }) is Err(BackendUnavailable(_)))
}

///|
test "GA P0-1: fetch_and_decode_take fetches URLs, deduplicates in-flight/cached takes, and ignores stale callbacks after dispose" {
  let port = MockWebAudioPort::new()
  port.defer_decodes = true
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })

  mixer.register_cue(
    mk_cue("dir.ui.click", "ui", [
      mk_take("ui_0", "dir.ui.click/v1.mp3", "0090"),
      mk_take("ui_1", "dir.ui.click/v2.mp3", "0091"),
    ]),
  )

  // Before fetch completes -> RejectedNoDecodedTake
  assert_eq(
    mixer.play(PlayRequest::new("dir.ui.click", 100.0)),
    RejectedNoDecodedTake,
  )

  // First fetch queues URL; duplicate in-flight fetch returns existing AbortHandle without double-fetching
  let mut cb1_ok = false
  let _ = mixer.fetch_and_decode_take(
    "ui_0",
    "./audio/sfx_v3/dir.ui.click/v1.mp3",
    fn(r) { if r is Ok(_) { cb1_ok = true } },
  )
  assert_true(mixer.is_decoding_take("ui_0"))
  let _ = mixer.fetch_and_decode_take(
    "ui_0",
    "./audio/sfx_v3/dir.ui.click/v1.mp3",
    fn(_) { () },
  )
  assert_eq(port.fetched_urls, [("ui_0", "./audio/sfx_v3/dir.ui.click/v1.mp3")])

  // Complete fetch -> cached buffer available -> play succeeds immediately
  assert_true(port.complete_decode(0))
  assert_true(cb1_ok)
  assert_true(mixer.has_decoded_take("ui_0"))
  assert_false(mixer.is_decoding_take("ui_0"))
  assert_true(
    mixer.play(PlayRequest::new("dir.ui.click", 200.0)) is Admitted(_, "ui_0", _),
  )

  // Cached hit invokes callback immediately without issuing a second network fetch
  let mut cache_hit = false
  let _ = mixer.fetch_and_decode_take(
    "ui_0",
    "./audio/sfx_v3/dir.ui.click/v1.mp3",
    fn(r) { if r is Ok(_) { cache_hit = true } },
  )
  assert_true(cache_hit)
  assert_eq(port.fetched_urls.length(), 1)

  // Stale fetch completing AFTER dispose is ignored and never leaks buffers
  let mut stale_ran = false
  let _ = mixer.fetch_and_decode_take(
    "ui_1",
    "./audio/sfx_v3/dir.ui.click/v2.mp3",
    fn(r) { if r is Ok(_) { stale_ran = true } },
  )
  mixer.dispose()
  let _ = port.force_deliver_stale_decode(1)
  assert_false(stale_ran)
  assert_eq(mixer.telemetry().stale_callbacks_ignored, 1)
  assert_eq(port.buffers_live, 0)
}

///|
test "GA P2-24: live SFX, ambient, and OST volume/mute setters push gains immediately without double-scaling" {
  let port = MockWebAudioPort::new()
  port.now_sec = 2.0
  let mixer = WebAudioMixer::new(port)
  mixer.unlock_with_gesture(true, fn(_) { () })

  mixer.register_cue(
    mk_cue("fx.combat.contact", "combat", [
      mk_take("hit_v1", "fx.combat.contact/v1.mp3", "0100"),
    ]),
  )
  mixer.register_cue(
    mk_cue(
      "amb.bed.moonmeadow",
      "ambience",
      [mk_take("bed_v1", "amb.bed.moonmeadow/v1.mp3", "0101")],
      looping=true,
    ),
  )
  let _ = mixer.fetch_and_decode_take(
    "hit_v1",
    "./audio/sfx_v3/fx.combat.contact/v1.mp3",
    fn(_) { () },
  )

  // Start one live SFX voice (base_gain = 0.8) and one live ambient bed (base_gain = 0.5)
  let sfx_h = match
    mixer.play(PlayRequest::new("fx.combat.contact", 100.0, gain_scale=0.8)) {
    Admitted(h, _, g) => {
      assert_true(approx(g, 0.8))
      h
    }
    _ => {
      assert_true(false)
      { id: 0, gen: 0 }
    }
  }
  let bed_h : Ref[VoiceNodeHandle] = Ref({ id: 0, gen: 0 })
  let _ = mixer.start_ambient_bed_url(
    "meadow",
    "amb.bed.moonmeadow",
    "./audio/sfx_v3/amb.bed.moonmeadow/v1.mp3",
    initial_gain=0.5,
    fn(r) {
      match r {
        Ok(h) => bed_h.val = h
        Err(_) => ()
      }
    },
  )
  assert_true(bed_h.val.id > 0)

  // Live mute -> immediately pushes gain 0.0 to running SFX voice and ambient bed
  mixer.set_live_sfx_volume(0.0)
  mixer.set_live_ambient_volume(0.0)
  assert_eq(mixer.live_sfx_volume(), 0.0)
  assert_eq(mixer.live_ambient_volume(), 0.0)
  assert_eq(port.voice_gain_updates.length(), 2)
  assert_eq(port.voice_gain_updates[0].0, sfx_h)
  assert_true(approx(port.voice_gain_updates[0].1, 0.0))
  assert_eq(port.voice_gain_updates[1].0, bed_h.val)
  assert_true(approx(port.voice_gain_updates[1].1, 0.0))

  // Unmute to 0.5 -> restores true unscaled base_gain * 0.5 (0.4 and 0.25), NOT stuck at 0.0!
  mixer.set_live_sfx_volume(0.5)
  mixer.set_live_ambient_volume(0.5)
  assert_eq(port.voice_gain_updates.length(), 4)
  assert_true(approx(port.voice_gain_updates[2].1, 0.4))
  assert_true(approx(port.voice_gain_updates[3].1, 0.25))

  // OstCrossfadeDirector live volume/mute updates active & crossfading decks immediately (no fixed 0.75!)
  let deck_port = MockMediaDeckPort::new()
  let ost = OstCrossfadeDirector::new(deck_port, base_volume=0.6)
  assert_true(approx(ost.base_volume(), 0.6))
  assert_true(ost.init_decks({ id: 1, gen: 1 }) is Ok(_))
  let _ = ost.switch_track("ost_01", "./audio/ost/ost_01.mp3", true, 5.0, fn(_) {
    ()
  })
  assert_eq(ost.active_track(), "ost_01")
  ost.set_volume(0.0, 6.0)
  assert_true(approx(ost.base_volume(), 0.0))
  let last_mute = deck_port.gain_log[deck_port.gain_log.length() - 1]
  assert_true(approx(last_mute.gain, 0.0))

  // Crossfade to ost_02 and adjust live volume mid-fade at t = 12.0 s (progress = 0.5)
  let _ = ost.switch_track("ost_02", "./audio/ost/ost_02.mp3", true, 10.0, fn(_) {
    ()
  })
  ost.set_volume(0.4, 12.0)
  assert_true(approx(ost.base_volume(), 0.4))
  let n = deck_port.gain_log.length()
  let expected_mid = 0.4 * 0.70710678
  assert_true(approx(deck_port.gain_log[n - 2].gain, expected_mid, eps=1.0e-3))
  assert_true(approx(deck_port.gain_log[n - 1].gain, expected_mid, eps=1.0e-3))
}

///|
test "GA wasm-gc bridge: BrowserWebAudioPort and BrowserMediaDeckPort attach cleanly to V3 bridge + StagingArena" {
  let arena = match @arena.StagingArena::init() {
    Ok(a) => a
    Err(_) => {
      assert_true(false)
      return
    }
  }
  let next_h = Ref(10)
  let ctx_created = Ref(0)
  let listener_pose_offset = Ref(-1)
  let fetched_len = Ref(0)
  let ramp_calls = Ref(0)
  let gain_sets = Ref(0)
  let media_src_len = Ref(0)
  let media_vol = Ref(-1.0)
  let ended_cbs : Map[Int, () -> Unit] = Map([])

  let audio_bridge : WasmAudioV3Bridge = {
    audio_ctx_create: fn(_inst) {
      ctx_created.val = ctx_created.val + 1
      100
    },
    audio_ctx_resume: fn(_inst, _ch, ok, _err) {
      ok(1)
      0
    },
    audio_ctx_suspend: fn(_inst, _ch, ok, _err) {
      ok(2)
      0
    },
    audio_ctx_close: fn(_inst, _ch) { () },
    audio_ctx_state: fn(_inst, _ch) { 1 },
    audio_ctx_current_time: fn(_inst, _ch) { 3.5 },
    audio_ctx_decode_arena: fn(_inst, _ch, _off, _len, ok, _err) {
      next_h.val = next_h.val + 1
      ok(next_h.val)
      0
    },
    audio_fetch_decode_arena: fn(_inst, _ch, _off, len, ok, _err) {
      fetched_len.val = len
      next_h.val = next_h.val + 1
      ok(next_h.val)
      0
    },
    audio_create_buffer_source: fn(_inst, _ch) {
      next_h.val = next_h.val + 1
      next_h.val
    },
    audio_create_gain: fn(_inst, _ch) {
      next_h.val = next_h.val + 1
      next_h.val
    },
    audio_create_panner: fn(_inst, _ch) {
      next_h.val = next_h.val + 1
      next_h.val
    },
    audio_node_connect: fn(_inst, _s, _d) { 0 },
    audio_node_disconnect: fn(_inst, _n) { () },
    audio_source_set_buffer: fn(_inst, _s, _b) { 0 },
    audio_source_set_loop: fn(_inst, _s, _l) { 0 },
    audio_source_start: fn(_inst, _s, _w) { 0 },
    audio_source_stop: fn(_inst, _s, _w) { 0 },
    audio_source_on_ended: fn(_inst, sh, cb) {
      ended_cbs[sh] = cb
      0
    },
    audio_param_set_value: fn(_inst, _n, _pid, _v) { 0 },
    audio_param_set_value_at_time: fn(_inst, _n, pid, _v, _t) {
      if pid == 0 {
        gain_sets.val = gain_sets.val + 1
      }
      0
    },
    audio_param_linear_ramp: fn(_inst, _n, _pid, _v, _t) {
      ramp_calls.val = ramp_calls.val + 1
      0
    },
    audio_param_cancel_scheduled: fn(_inst, _n, _pid, _t) { 0 },
    audio_listener_set_pose_arena: fn(_inst, _ch, off) {
      listener_pose_offset.val = off
      0
    },
    handle_release: fn(_inst, _h) { () },
  }

  let media_bridge : WasmMediaV3Bridge = {
    media_audio_create: fn(_inst) {
      next_h.val = next_h.val + 1
      next_h.val
    },
    media_audio_set_src_arena: fn(_inst, _mh, _off, len) {
      media_src_len.val = len
      0
    },
    media_audio_set_loop: fn(_inst, _mh, _l) { 0 },
    media_audio_set_volume: fn(_inst, _mh, v) {
      media_vol.val = v
      0
    },
    media_audio_play: fn(_inst, _mh, ok, _err) {
      ok(1)
      0
    },
    media_audio_pause: fn(_inst, _mh) { () },
    media_audio_current_time: fn(_inst, _mh) { 0.0 },
    handle_release: fn(_inst, _h) { () },
  }

  let audio_port = BrowserWebAudioPort::new_headless()
  audio_port.bootstrap(1, arena)
  audio_port.attach_v3_bridge(audio_bridge)
  assert_true(audio_port.is_bootstrapped())
  assert_true(audio_port.has_v3_bridge())

  let mixer = WebAudioMixer::new(audio_port)
  mixer.unlock_with_gesture(true, fn(_) { () })
  assert_eq(mixer.phase(), Running)
  assert_eq(ctx_created.val, 1)
  assert_true(approx(mixer.current_time_sec(), 3.5))
  assert_eq(listener_pose_offset.val, arena.base_offset() + @arena.ARENA_UNIFORM_OFFSET)

  mixer.register_cue(
    mk_cue(
      "dir.ui.click",
      "ui",
      [mk_take("ui_b", "dir.ui.click/v1.mp3", "0110")],
      spatial=true,
    ),
  )
  let _ = mixer.fetch_and_decode_take(
    "ui_b",
    "./audio/sfx_v3/dir.ui.click/v1.mp3",
    fn(_) { () },
  )
  assert_eq(fetched_len.val, "./audio/sfx_v3/dir.ui.click/v1.mp3".length())

  let vh = match
    mixer.play(
      PlayRequest::new(
        "dir.ui.click",
        100.0,
        world_pos=Some({ x: 3.0, y: 0.0, z: 0.0 }),
      ),
    ) {
    Admitted(h, "ui_b", _) => h
    _ => {
      assert_true(false)
      { id: 0, gen: 0 }
    }
  }
  assert_eq(mixer.telemetry().live_host_nodes, 1)

  // Live volume push invokes audio_param_set_value_at_time on the voice's gain node
  let before_g = gain_sets.val
  mixer.set_live_sfx_volume(0.25)
  assert_eq(gain_sets.val, before_g + 1)

  // Voice ended callback cleans up live host node count back to 0
  match ended_cbs.get(vh.id) {
    Some(cb) => cb()
    None => assert_true(false)
  }
  assert_eq(mixer.telemetry().live_host_nodes, 0)

  // MediaDeck bridge round-trip
  let deck_port = BrowserMediaDeckPort::new_headless()
  deck_port.bootstrap(1, arena)
  deck_port.attach_v3_bridge(media_bridge)
  assert_true(deck_port.is_bootstrapped())
  assert_true(deck_port.has_v3_bridge())
  let ost = OstCrossfadeDirector::new(deck_port, base_volume=0.8)
  assert_true(ost.init_decks({ id: 100, gen: 1 }) is Ok(_))
  let _ = ost.switch_track(
    "ost_01_moonlit_overture",
    "./audio/ost/ost_01_moonlit_overture.mp3",
    true,
    4.0,
    fn(_) { () },
  )
  assert_eq(media_src_len.val, "./audio/ost/ost_01_moonlit_overture.mp3".length())
  assert_true(approx(media_vol.val, 0.8))
  ost.set_volume(0.35, 5.0)
  assert_true(approx(media_vol.val, 0.35))
  ost.dispose()
  mixer.dispose()
}

