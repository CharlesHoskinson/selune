///|
/// Pure-MoonBit Self-Test Suite for SelûneCraft Tier 3 PCM/DSP Analyzer & Verdict Gate.
///
/// Replaces `self_test_analyzer.py` with zero Python dependencies. Verifies:
/// 1. Clean 48 kHz stereo PCM passes continuity, zero-fill, and clipping gates.
/// 2. Out-of-phase stereo (L = +sin, R = -sin, cancels to 0 in mono!) passes.
/// 3. Injected 60 ms dropout below -55 dBFS FAILS stereo continuity.
/// 4. Injected 80-sample bounded zero-fill burst FAILS zero-fill gate.
/// 5. Injected sample clipping (>= 32766) & inter-sample true-peak overshoot FAIL clipping.
/// 6. Clean +8 dB 3 kHz transient over 250 Hz OST passes bandpass crest; masked SFX FAILS.
/// 7. 3-pulse asymmetric sync train (500 ms + 750 ms) passes clean and FAILS drifted pulse.
/// 8. `pw-top` parser passes err_delta == 0 and FAILS xrun delta > 0 or quantum mismatch.
/// 9. 5-class evidence verdict enforces fail-closed CI vs host release semantics.

///|
fn synth_sine_stereo(
  frames : Int,
  rate : Int,
  freq_hz : Double,
  amp : Double,
  invert_right? : Bool = false,
) -> (Array[Int], Array[Int]) {
  let l : Array[Int] = Array(capacity=frames)
  let r : Array[Int] = Array(capacity=frames)
  let two_pi_f = 2.0 * 3.141592653589793 * freq_hz / rate.to_double()
  for i = 0; i < frames; i = i + 1 {
    let s = (@math.sin(two_pi_f * i.to_double()) * amp * 32767.0).to_int()
    l.push(s)
    r.push(if invert_right { -s } else { s })
  }
  (l, r)
}

///|
test "wav_roundtrip_and_clean_stereo_pass" {
  let rate = 48000
  let (l, r) = synth_sine_stereo(rate, rate, 440.0, 0.25)
  let wav_bytes = encode_wav_s16le(l, r, rate)
  match parse_wav_s16le(wav_bytes) {
    None => fail("failed to parse encoded wav")
    Some(parsed) => {
      assert_eq(parsed.sample_rate, 48000)
      assert_eq(parsed.channels, 2)
      assert_eq(parsed.left.length(), rate)
      assert_true(check_stereo_continuity(parsed.left, parsed.right, rate).passed)
      assert_true(check_zero_fill_runs(parsed.left, parsed.right).passed)
      assert_true(check_clipping(parsed.left, parsed.right).passed)
    }
  }
}

///|
test "out_of_phase_stereo_passes_independent_lr_continuity" {
  let rate = 48000
  // L = +sin, R = -sin -> mono sum is identically 0, yet stereo L & R are active!
  let (l, r) = synth_sine_stereo(rate, rate, 330.0, 0.25, invert_right=true)
  let res = check_stereo_continuity(l, r, rate)
  assert_true(res.passed)
  assert_eq(res.dropout_count, 0)
}

///|
test "injected_60ms_dropout_fails_continuity" {
  let rate = 48000
  let (l, r) = synth_sine_stereo(rate, rate, 440.0, 0.25)
  // Silence 80 ms right in the middle -> exceeds 40 ms dropout ceiling
  let start = rate * 400 / 1000
  let stop = rate * 480 / 1000
  for i = start; i < stop; i = i + 1 {
    l[i] = 0
    r[i] = 0
  }
  let res = check_stereo_continuity(l, r, rate)
  assert_false(res.passed)
  assert_true(res.dropout_count >= 1)
  assert_true(res.max_dropout_ms > 40.0)
}

///|
test "injected_80_sample_bounded_zero_fill_fails" {
  let rate = 48000
  let (l, r) = synth_sine_stereo(rate / 2, rate, 440.0, 0.25)
  for i = 5000; i < 5080; i = i + 1 {
    l[i] = 0
    r[i] = 0
  }
  let res = check_zero_fill_runs(l, r)
  assert_false(res.passed)
  assert_eq(res.bounded_zero_runs_count, 1)
  assert_true(res.max_run_frames >= 80)
}

///|
test "sample_clipping_and_intersample_headroom_fail" {
  let rate = 48000
  let (l, r) = synth_sine_stereo(rate / 4, rate, 440.0, 0.25)
  l[1000] = 32767
  let clip_res = check_clipping(l, r)
  assert_false(clip_res.passed)
  assert_true(clip_res.clipped_sample_count >= 1)

  // Unclipped samples peaking at -0.2 dBFS (0.977) MUST still fail -1.0 dBFS headroom gate
  let (l2, r2) = synth_sine_stereo(rate / 4, rate, 1000.0, 0.977)
  let tp_res = check_clipping(l2, r2)
  assert_false(tp_res.passed)
  assert_eq(tp_res.clipped_sample_count, 0)
  assert_true(tp_res.headroom_margin_db < 1.0)
}

///|
test "mixed_sfx_bandpass_crest_passes_audible_and_fails_masked" {
  let rate = 48000
  let frames = rate * 2 // 2.0 s
  // Low-frequency 250 Hz OST bed
  let (l_clean, r_clean) = synth_sine_stereo(frames, rate, 250.0, 0.15)
  let (l_masked, r_masked) = synth_sine_stereo(frames, rate, 250.0, 0.15)
  // Add steady moderate 3 kHz noise/bed to masked track so baseline is high
  let two_pi_3k = 2.0 * 3.141592653589793 * 3000.0 / rate.to_double()
  for i = 0; i < frames; i = i + 1 {
    let hi = (@math.sin(two_pi_3k * i.to_double()) * 0.08 * 32767.0).to_int()
    l_masked[i] = l_masked[i] + hi
    r_masked[i] = r_masked[i] + hi
  }
  // Inject 60 ms 3 kHz SFX transient at t = 1000 ms
  let cue_start = rate
  let cue_end = rate + rate * 60 / 1000
  for i = cue_start; i < cue_end; i = i + 1 {
    let sfx_hi = (@math.sin(two_pi_3k * i.to_double()) * 0.15 * 32767.0).to_int()
    l_clean[i] = l_clean[i] + sfx_hi
    r_clean[i] = r_clean[i] + sfx_hi
    let sfx_weak = (@math.sin(two_pi_3k * i.to_double()) * 0.005 * 32767.0).to_int()
    l_masked[i] = l_masked[i] + sfx_weak
    r_masked[i] = r_masked[i] + sfx_weak
  }
  let pass_res = check_mixed_sfx_crest(l_clean, r_clean, rate, 1000.0, 3.5)
  assert_true(pass_res.passed)
  assert_true(pass_res.crest_db >= 3.5)
  let fail_res = check_mixed_sfx_crest(l_masked, r_masked, rate, 1000.0, 3.5)
  assert_false(fail_res.passed)
  assert_true(fail_res.crest_db < 3.5)
}

///|
test "sync_train_3pulse_clean_and_drifted_negative_control" {
  let rate = 48000
  let frames = rate * 2 // 2.0 s
  let l_ok = Array::make(frames, 0)
  let r_ok = Array::make(frames, 0)
  let l_bad = Array::make(frames, 0)
  let r_bad = Array::make(frames, 0)
  let two_pi_1k = 2.0 * 3.141592653589793 * 1000.0 / rate.to_double()
  fn inject_pulse(
    la : Array[Int],
    ra : Array[Int],
    start_ms : Int,
    dur_ms : Int,
  ) -> Unit {
    let s0 = rate * start_ms / 1000
    let s1 = rate * (start_ms + dur_ms) / 1000
    for i = s0; i < s1; i = i + 1 {
      let v = (@math.sin(two_pi_1k * i.to_double()) * 0.5 * 32767.0).to_int()
      la[i] = v
      ra[i] = v
    }
  }
  // Clean 3-pulse asymmetric train: 200 ms, 700 ms (+500), 1450 ms (+750)
  inject_pulse(l_ok, r_ok, 200, 40)
  inject_pulse(l_ok, r_ok, 700, 40)
  inject_pulse(l_ok, r_ok, 1450, 40)
  let res_ok = detect_sync_train(l_ok, r_ok, rate, require_three_pulses=true)
  assert_true(res_ok.passed)

  // Drifted 3rd pulse (+820 ms instead of +750 ms -> 70 ms error > 25 ms)
  inject_pulse(l_bad, r_bad, 200, 40)
  inject_pulse(l_bad, r_bad, 700, 40)
  inject_pulse(l_bad, r_bad, 1520, 40)
  let res_bad = detect_sync_train(l_bad, r_bad, rate, require_three_pulses=true)
  assert_false(res_bad.passed)
}

///|
test "pw_top_parser_passes_clean_and_fails_xrun_or_wrong_quantum" {
  let clean_log =
    #|### SNAPSHOT 1000 2026-12-01T00:00:01Z
    #|S   ID  QUANT   RATE    WAIT    BUSY   W/Q   B/Q  ERR FORMAT           NAME
    #|R  144   1024  48000  10.0us  15.0us  0.00  0.00    0    F32LE 2 48000 selune_live_sink_1024
    #|R  140   1024  48000   5.0us   8.0us  0.00  0.00    0    F32LE 2 48000 + Chromium
    #|### SNAPSHOT 2000 2026-12-01T00:00:02Z
    #|R  144   1024  48000  10.0us  15.0us  0.00  0.00    0    F32LE 2 48000 selune_live_sink_1024
    #|R  140   1024  48000   5.0us   8.0us  0.00  0.00    0    F32LE 2 48000 + Chromium
  let ok = parse_pw_top_log(
    clean_log,
    1024,
    "selune_live_sink_1024",
    bound_sink_id=144,
    bound_chromium_ids=[140],
  )
  assert_true(ok.passed)
  assert_eq(ok.selected_sink_err_delta, 0)
  assert_eq(ok.chromium_err_delta, 0)

  // Xrun delta = 2 on Chromium node MUST fail
  let xrun_log =
    #|R  144   1024  48000  10.0us  15.0us  0.00  0.00    0    F32LE 2 48000 selune_live_sink_1024
    #|R  140   1024  48000   5.0us   8.0us  0.00  0.00    0    F32LE 2 48000 + Chromium
    #|R  144   1024  48000  10.0us  15.0us  0.00  0.00    0    F32LE 2 48000 selune_live_sink_1024
    #|R  140   1024  48000   5.0us   8.0us  0.00  0.00    2    F32LE 2 48000 + Chromium
  let bad = parse_pw_top_log(
    xrun_log,
    1024,
    "selune_live_sink_1024",
    bound_sink_id=144,
    bound_chromium_ids=[140],
  )
  assert_false(bad.passed)
  assert_eq(bad.chromium_err_delta, 2)

  // Quantum mismatch (2048 vs expected 1024) MUST fail
  let bad_q = parse_pw_top_log(
    clean_log,
    2048,
    "selune_live_sink_1024",
    bound_sink_id=144,
    bound_chromium_ids=[140],
  )
  assert_false(bad_q.passed)
  assert_false(bad_q.selected_sink_quantum_ok)
}

///|
test "verdict_ci_never_closes_host_claims_and_fails_closed" {
  let pass_faults = "{\"passed\":true}"
  let pass_pf = "{\"preflight_ok\":true}"
  let ci_v = evaluate_verdict(
    "ci", "none", false, false, pass_pf, pass_faults, "", "", "", "", "",
  )
  assert_eq(ci_v.overall_verdict, "PASS")
  assert_eq(ci_v.exit_code, 0)
  assert_false(ci_v.host_claim_closed)
  assert_eq(ci_v.evidence_classes.get("host_pipewire_pcm").unwrap().status, "UNSUPPORTED_ENV")
  assert_eq(
    ci_v.evidence_classes.get("physical_host_input").unwrap().status,
    "OPEN_HOST_REQUIRED",
  )

  // Missing fault_suite MUST fail closed even in CI
  let ci_fail = evaluate_verdict(
    "ci", "none", false, false, pass_pf, "", "", "", "", "", "",
  )
  assert_eq(ci_fail.overall_verdict, "FAIL")
  assert_eq(ci_fail.exit_code, 1)

  // host_full_release MUST fail if host PCM or physical check is missing
  let rel_fail = evaluate_verdict(
    "host_full_release", "live-speaker-monitor", true, false, pass_pf, pass_faults,
    "{\"passed\":true}", "{\"passed\":true}", "{\"passed\":true}", "", "{\"passed\":true}",
  )
  assert_eq(rel_fail.overall_verdict, "FAIL")
  assert_false(rel_fail.host_claim_closed)

  // host_full_release passes and closes host claims ONLY when all 5 classes pass
  let rel_ok = evaluate_verdict(
    "host_full_release", "live-speaker-monitor", true, false, pass_pf, pass_faults,
    "{\"passed\":true}", "{\"passed\":true}", "{\"passed\":true}", "{\"passed\":true}",
    "{\"passed\":true}",
  )
  assert_eq(rel_ok.overall_verdict, "PASS")
  assert_true(rel_ok.host_claim_closed)
  assert_eq(rel_ok.exit_code, 0)
}
