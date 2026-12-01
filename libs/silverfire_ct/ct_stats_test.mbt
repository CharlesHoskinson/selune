///|
fn synthetic_audit(
  target : @crypto_types.TargetArch,
) -> @silverfire_ct.CtAuditMetadata {
  {
    tuple: {
      primitive_id: "silverfire.test.ct_select_u256",
      suite: @crypto_types.CryptoSuite::Sha256,
      target,
      source_digest: "src-sha256-0123456789abcdef",
      build_flags: [ "--target", "native", "--release" ],
      toolchain_version: "moonbit-1.0-rc1",
      binary_digest: "bin-sha256-fedcba9876543210",
    },
    leakage_model: @core.LeakageModel::BranchMemoryAndOperandTiming,
    branch_tool_name: "objdump-cfg-audit",
    branch_leak_count: 0,
    branch_notes: "zero secret-dependent branches verified",
    checked_instructions: [ "cbz", "cbnz", "csel", "mul", "umulh" ],
    flagged_instructions: [],
    tool_limitations: [
      "Synthetic unit-test fixture; single-host native target scope.",
    ],
  }
}

///|
fn synthetic_hw() -> @silverfire_ct.CtHardwareMetadata {
  {
    hostname: "synthetic-host",
    arch: "aarch64",
    kernel_release: "6.18-test",
    timer_source: "synthetic",
    timer_freq_hz: 1_000_000_000UL,
    hwcap_dit: true,
    pstate_dit: 0,
    pinned_cpu: 0,
    cpu_features: [ "arch:aarch64", "hwcap_dit:1", "pstate_dit:0" ],
  }
}

///|
fn make_synthetic_report(
  name : String,
  role : @silverfire_ct.CtWorkloadRole,
  classes : FixedArray[Byte],
  ticks : FixedArray[UInt64],
  cfg : @silverfire_ct.CtBatchConfig,
) -> @silverfire_ct.CtMeasurementReport {
  let stats = @silverfire_ct.compute_welch_t(
    classes,
    ticks,
    crop_percentile=cfg.crop_percentile,
  )
  let passed = @silverfire_ct.evaluate_measurement_passed(
    role,
    stats,
    cfg,
    @core.ConstantTimeGatePolicy::default_v030().min_samples,
  )
  {
    spec: { name, description: "synthetic " + name, role, inner_reps: 1 },
    wall_ns: 1000UL,
    stats,
    passed,
    sink_acc: 0UL,
  }
}

///|
test "welford_and_welch_identical_vs_shifted_distributions" {
  // Verify Welford online variance matches exact closed-form on [2, 4, 4, 4, 5, 5, 7, 9]
  let w = @silverfire_ct.WelfordStats::new()
  for x in [2.0, 4.0, 4.0, 4.0, 5.0, 5.0, 7.0, 9.0] {
    w.push(x)
  }
  assert_eq(w.count(), 8L)
  assert_eq(w.mean(), 5.0)
  // Sample variance = 32 / 7 ~= 4.57142857
  assert_true(w.variance() > 4.57 && w.variance() < 4.58)

  // Identical distributions across 12,000 interleaved samples -> |t| < 4.500
  let classes = @silverfire_ct.build_interleaved_schedule(6000, 0x1234_5678_9ABC_DEF0UL)
  assert_eq(classes.length(), 12000)
  let mut c0 = 0
  let mut c1 = 0
  for i = 0; i < classes.length(); i = i + 1 {
    if classes[i] == b'\x00' {
      c0 = c0 + 1
    } else {
      c1 = c1 + 1
    }
  }
  assert_eq(c0, 6000)
  assert_eq(c1, 6000)

  let rng = @silverfire_ct.SplitMix64::new(0xCAFE_BABE_1111_2222UL)
  let same_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    same_ticks[i] = 1000UL + (rng.next_u64() % 21UL)
  }
  let res_same = @silverfire_ct.compute_welch_t(classes, same_ticks)
  assert_eq(res_same.raw_samples, 12000L)
  assert_true(res_same.cropped_samples >= 10000L)
  assert_true(res_same.abs_t_milli < 4500L)

  // Shifted distributions (class 1 slower by +40 ticks) -> |t| >> 10.000
  let shifted_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    let base = 1000UL + (rng.next_u64() % 21UL)
    shifted_ticks[i] = if classes[i] == b'\x00' { base } else { base + 40UL }
  }
  let res_shifted = @silverfire_ct.compute_welch_t(classes, shifted_ticks)
  assert_true(res_shifted.abs_t_milli_floor > 10000L)
  assert_true(res_shifted.t_milli < -10000L)
}

///|
test "crop_p95_strips_injected_os_scheduler_outliers" {
  let classes = @silverfire_ct.build_interleaved_schedule(6000, 0xAAAA_BBBB_CCCC_DDDDUL)
  let rng = @silverfire_ct.SplitMix64::new(0x9999_8888_7777_6666UL)
  let ticks = FixedArray::make(12000, 0UL)
  let mut spikes = 0
  for i = 0; i < 12000; i = i + 1 {
    let base = 500UL + (rng.next_u64() % 11UL)
    // Inject 2% giant 500,000-tick OS preemption spikes exclusively into class 0
    if classes[i] == b'\x00' && spikes < 240 && (i % 40) == 0 {
      ticks[i] = 500_000UL
      spikes = spikes + 1
    } else {
      ticks[i] = base
    }
  }
  assert_true(spikes >= 100)
  // Uncropped (100th percentile) sees massive false leak from OS preemption spikes
  let uncropped = @silverfire_ct.compute_welch_t(classes, ticks, crop_percentile=100)
  assert_true(uncropped.abs_t_milli > 8000L)
  // p95 cropping strips all injected spikes cleanly -> |t| < 4.500
  let cutoff = @silverfire_ct.crop_p95(ticks)
  assert_true(cutoff <= 515UL)
  let cropped = @silverfire_ct.compute_welch_t(classes, ticks, crop_percentile=95)
  assert_true(cropped.cropped_samples >= 10000L)
  assert_true(cropped.abs_t_milli < 4500L)
}

///|
test "target_ct_support_posture_and_receipt_gate_fail_closed" {
  // Honest target capability posture
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@crypto_types.TargetArch::Native),
    @core.EvidenceCheckStatus::Passed,
  )
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@crypto_types.TargetArch::Wasm),
    @core.EvidenceCheckStatus::Unsupported,
  )
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@crypto_types.TargetArch::WasmGc),
    @core.EvidenceCheckStatus::Unsupported,
  )
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@crypto_types.TargetArch::Js),
    @core.EvidenceCheckStatus::Unsupported,
  )

  let cfg = @silverfire_ct.CtBatchConfig::default()
  let classes = @silverfire_ct.build_interleaved_schedule(6000, 0x0102_0304_0506_0708UL)
  let rng = @silverfire_ct.SplitMix64::new(0x1020_3040_5060_7080UL)
  let clean_ticks = FixedArray::make(12000, 0UL)
  let leaky_ticks = FixedArray::make(12000, 0UL)
  let cand_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    let b1 = 200UL + (rng.next_u64() % 9UL)
    let b2 = 200UL + (rng.next_u64() % 9UL)
    let b3 = 200UL + (rng.next_u64() % 9UL)
    clean_ticks[i] = b1
    leaky_ticks[i] = if classes[i] == b'\x00' { b2 } else { b2 + 50UL }
    cand_ticks[i] = b3
  }
  let clean_rep = make_synthetic_report("clean_baseline", CleanBaseline, classes, clean_ticks, cfg)
  let leaky_rep = make_synthetic_report("leaky_control", LeakyPositiveControl, classes, leaky_ticks, cfg)
  let cand_rep = make_synthetic_report("ct_select_u256", CandidatePrimitive, classes, cand_ticks, cfg)

  // 1. Valid Native suite -> Admitted + valid JSON serialization
  let admitted = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@crypto_types.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [ cand_rep ],
  )
  assert_true(admitted.verdict.is_admitted())
  let json = @silverfire_ct.suite_report_to_json(admitted)
  assert_true(json.contains("\"verdict\":\"Admitted\""))
  assert_true(json.contains("\"ct_select_u256\""))
  assert_true(json.contains("\"positive_control_detected\":true"))

  // 2. Non-native target (Js, Wasm, WasmGc) -> MUST fail closed as Rejected + Unsupported
  for bad_target in [
    @crypto_types.TargetArch::Js,
    @crypto_types.TargetArch::Wasm,
    @crypto_types.TargetArch::WasmGc,
  ] {
    let non_native = @silverfire_ct.build_ct_receipt(
      cfg,
      synthetic_hw(),
      synthetic_audit(bad_target),
      clean_rep,
      leaky_rep,
      [ cand_rep ],
    )
    assert_false(non_native.verdict.is_admitted())
    assert_eq(non_native.receipt.timing.status, @core.EvidenceCheckStatus::Unsupported)
    assert_eq(
      non_native.receipt.evidence_tier,
      @core.ConstantTimeEvidenceTier::StaticSourceOnly,
    )
  }

  // 3. Undetected leaky control (passing clean ticks as leaky control) -> Rejected
  let no_leak_detected = make_synthetic_report("bad_leaky", LeakyPositiveControl, classes, clean_ticks, cfg)
  let r_no_pos = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@crypto_types.TargetArch::Native),
    clean_rep,
    no_leak_detected,
    [ cand_rep ],
  )
  assert_false(r_no_pos.verdict.is_admitted())

  // 4. Leaky candidate workload -> Rejected
  let leaky_cand = make_synthetic_report("leaky_cand", CandidatePrimitive, classes, leaky_ticks, cfg)
  let r_leaky_cand = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@crypto_types.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [ leaky_cand ],
  )
  assert_false(r_leaky_cand.verdict.is_admitted())

  // 5. Permissive self-declared config threshold (max_abs_t_milli = 50_000) -> Rejected by independent policy!
  let permissive_cfg : @silverfire_ct.CtBatchConfig = { ..cfg, max_abs_t_milli: 50000L }
  let r_perm = @silverfire_ct.build_ct_receipt(
    permissive_cfg,
    synthetic_hw(),
    synthetic_audit(@crypto_types.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [ cand_rep ],
  )
  assert_false(r_perm.verdict.is_admitted())

  // 6. Tampered tuple against strict validate_constant_time_receipt -> Rejected (TupleMismatch)
  let tampered_tuple : @core.ConstantTimeTuple = {
    ..admitted.receipt.tuple,
    binary_digest: "tampered-digest",
  }
  let v_tampered = @core.validate_constant_time_receipt(
    admitted.receipt,
    tampered_tuple,
    @core.ConstantTimeGatePolicy::default_v030(),
  )
  assert_false(v_tampered.is_admitted())
}
