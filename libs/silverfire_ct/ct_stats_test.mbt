///|
const SYNTH_BIN_HEX : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
fn synthetic_clean_disasm() -> String {
  "000000000001e350 <_M0FP29hoskinson21agentic__crypto__core16ct__select__u256.isra.0>:\n" +
  "   1e350:\tcb0003e3 \tneg\tx3, x0\n" +
  "   1e354:\tca020024 \teor\tx4, x1, x2\n" +
  "   1e358:\t8a030084 \tand\tx4, x4, x3\n" +
  "   1e35c:\tca040040 \teor\tx0, x2, x4\n" +
  "   1e360:\td65f03c0 \tret\n" +
  "000000000001e7c0 <_M0FP29hoskinson22agentic__crypto__field14fe9__secp__mul.isra.0>:\n" +
  "   1e7c0:\t9b017c02 \tmul\tx2, x0, x1\n" +
  "   1e7c4:\t9bc17c03 \tumulh\tx3, x0, x1\n" +
  "   1e7c8:\td65f03c0 \tret\n"
}

///|
fn synthetic_tuple(
  target : @silverfire_ct.TargetArch,
) -> @silverfire_ct.ConstantTimeTuple {
  {
    primitive_id: "silverfire.test.ct_select_u256",
    suite: @silverfire_ct.CtSuite::Digest,
    target,
    source_digest: "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    build_flags: ["--target", "native", "--release"],
    toolchain_version: "moonc-v1.0.0-rc1+3c0520448",
    binary_digest: "sha256:" + SYNTH_BIN_HEX,
  }
}

///|
fn synthetic_audit(
  target : @silverfire_ct.TargetArch,
) -> @silverfire_ct.CtAuditMetadata {
  let scan = @silverfire_ct.parse_objdump_disassembly(
    synthetic_clean_disasm(),
    "/tmp/silverfire_test_bin",
    SYNTH_BIN_HEX,
  )
  {
    suite_name: @silverfire_ct.DEFAULT_ECDSA_SUITE_NAME,
    tuple: synthetic_tuple(target),
    leakage_model: @silverfire_ct.LeakageModel::BranchMemoryAndOperandTiming,
    objdump_scan: scan,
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
    kernel_release: "7.3-test",
    timer_source: "aarch64:cntvct_el0",
    timer_freq_hz: 62_500_000UL,
    nominal_timer_freq_hz: 1_000_000_000UL,
    timer_tick_step_ticks: 16UL,
    timer_step_ns_milli: 16000L,
    hwcap_dit: true,
    pstate_dit: 0,
    pinned_cpu: 0,
    cpu_features: [
      "arch:aarch64",
      "timer_step_ticks:16",
      "timer_eff_hz:62500000",
      "hwcap_dit:1",
      "pstate_dit:0",
    ],
  }
}

///|
fn make_synthetic_report(
  name : String,
  role : @silverfire_ct.CtWorkloadRole,
  classes : FixedArray[Byte],
  ticks : FixedArray[UInt64],
  cfg : @silverfire_ct.CtBatchConfig,
  timer_step_ticks? : UInt64 = 16UL,
) -> @silverfire_ct.CtMeasurementReport {
  let stats = @silverfire_ct.compute_welch_t(
    classes,
    ticks,
    crop_percentile=cfg.crop_percentile,
  )
  let outcome = @silverfire_ct.evaluate_measurement_outcome(
    role,
    stats,
    cfg,
    @silverfire_ct.ConstantTimeGatePolicy::default_v030().min_samples,
    timer_step_ticks~,
  )
  {
    spec: { name, description: "synthetic " + name, role, inner_reps: 1 },
    wall_ns: 1000UL,
    stats,
    outcome,
    passed: outcome == @silverfire_ct.CtTimingOutcome::Pass,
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

  // Identical distributions across 12,000 interleaved samples -> |t| < 4.500 and non-zero variance
  let classes = @silverfire_ct.build_interleaved_schedule(
    6000, 0x1234_5678_9ABC_DEF0UL,
  )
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
  assert_false(res_same.zero_variance)
  assert_true(res_same.distinct_tick_values > 1)
  assert_eq(res_same.min_nonzero_tick_delta, 1UL)
  assert_true(res_same.abs_t_milli < 4500L)

  // Shifted distributions (class 1 slower by +40 ticks) -> |t| >> 10.000
  let shifted_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    let base = 1000UL + (rng.next_u64() % 21UL)
    shifted_ticks[i] = if classes[i] == b'\x00' { base } else { base + 40UL }
  }
  let res_shifted = @silverfire_ct.compute_welch_t(classes, shifted_ticks)
  assert_false(res_shifted.zero_variance)
  assert_true(res_shifted.abs_t_milli_floor > 10000L)
  assert_true(res_shifted.t_milli < -10000L)
}

///|
test "zero_variance_and_insufficient_timer_resolution_return_unknown_never_pass" {
  let cfg = @silverfire_ct.CtBatchConfig::default()
  let classes = @silverfire_ct.build_interleaved_schedule(
    6000, 0x7777_8888_9999_AAAAUL,
  )

  // Case 1: Every sample has identical tick count (e.g. coarse timer quantizes every sample to 16)
  let flat_ticks = FixedArray::make(12000, 16UL)
  let flat_stats = @silverfire_ct.compute_welch_t(classes, flat_ticks)
  assert_true(flat_stats.zero_variance)
  assert_eq(flat_stats.distinct_tick_values, 1)
  assert_eq(flat_stats.min_nonzero_tick_delta, 0UL)
  assert_eq(flat_stats.var0, 0.0)
  assert_eq(flat_stats.var1, 0.0)
  let flat_outcome = @silverfire_ct.evaluate_measurement_outcome(
    CandidatePrimitive,
    flat_stats,
    cfg,
    10000L,
    timer_step_ticks=16UL,
  )
  assert_eq(
    flat_outcome,
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::ZeroVariance,
    ),
  )
  assert_false(
    @silverfire_ct.evaluate_measurement_passed(
      CandidatePrimitive,
      flat_stats,
      cfg,
      10000L,
      timer_step_ticks=16UL,
    ),
  )

  // Case 2: All zero ticks -> Unknown(ZeroVariance), NEVER Pass
  let zero_ticks = FixedArray::make(12000, 0UL)
  let zero_stats = @silverfire_ct.compute_welch_t(classes, zero_ticks)
  assert_true(zero_stats.zero_variance)
  let zero_outcome = @silverfire_ct.evaluate_measurement_outcome(
    CandidatePrimitive,
    zero_stats,
    cfg,
    10000L,
    timer_step_ticks=16UL,
  )
  assert_eq(
    zero_outcome,
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::ZeroVariance,
    ),
  )

  // Case 3: Non-zero variance (0 vs 16 ticks) but mean below timer quantum (step=16, mean=1.6)
  // -> Unknown(TimerResolutionInsufficient), NEVER Pass
  let sub_quantum_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    if (i % 10) == 0 {
      sub_quantum_ticks[i] = 16UL
    }
  }
  let sub_stats = @silverfire_ct.compute_welch_t(classes, sub_quantum_ticks)
  assert_false(sub_stats.zero_variance)
  assert_eq(sub_stats.min_nonzero_tick_delta, 16UL)
  let sub_outcome = @silverfire_ct.evaluate_measurement_outcome(
    CandidatePrimitive,
    sub_stats,
    cfg,
    10000L,
    timer_step_ticks=16UL,
  )
  assert_eq(
    sub_outcome,
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::TimerResolutionInsufficient,
    ),
  )
  assert_false(
    @silverfire_ct.evaluate_measurement_passed(
      CandidatePrimitive,
      sub_stats,
      cfg,
      10000L,
      timer_step_ticks=16UL,
    ),
  )

  // Case 4: Full receipt with zero-variance candidate MUST be Rejected and StaticSourceOnly
  let rng = @silverfire_ct.SplitMix64::new(0x1111_2222_3333_4444UL)
  let good_ticks = FixedArray::make(12000, 0UL)
  let leaky_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    let b = 256UL + ((rng.next_u64() % 5UL) * 16UL)
    good_ticks[i] = b
    leaky_ticks[i] = if classes[i] == b'\x00' { b } else { b + 160UL }
  }
  let clean_rep = make_synthetic_report(
    "clean_baseline", CleanBaseline, classes, good_ticks, cfg,
  )
  let leaky_rep = make_synthetic_report(
    "leaky_control", LeakyPositiveControl, classes, leaky_ticks, cfg,
  )
  let flat_cand = make_synthetic_report(
    "flat_cand", CandidatePrimitive, classes, flat_ticks, cfg,
  )
  let rep = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [flat_cand],
  )
  assert_false(rep.verdict.is_admitted())
  assert_eq(
    rep.receipt.evidence_tier,
    @silverfire_ct.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
  let json = @silverfire_ct.suite_report_to_json(rep)
  assert_true(json.contains("\"outcome\":\"Unknown(ZeroVariance)\""))
}

///|
test "power_of_two_and_shared_pool_size_validation" {
  assert_eq(@silverfire_ct.validate_shared_pool_size(1, 1), Ok(1))
  assert_eq(@silverfire_ct.validate_shared_pool_size(3, 3), Ok(3))
  assert_eq(@silverfire_ct.validate_shared_pool_size(6, 6), Ok(6))
  assert_eq(@silverfire_ct.validate_shared_pool_size(64, 64), Ok(64))
  assert_true(
    match @silverfire_ct.validate_shared_pool_size(0, 0) {
      Err(_) => true
      Ok(_) => false
    },
  )
  assert_true(
    match @silverfire_ct.validate_shared_pool_size(3, 4) {
      Err(_) => true
      Ok(_) => false
    },
  )
  assert_eq(@silverfire_ct.validate_power_of_two_pool_size(1, 1), Ok(1))
  assert_eq(@silverfire_ct.validate_power_of_two_pool_size(64, 64), Ok(64))
  assert_eq(@silverfire_ct.validate_power_of_two_pool_size(512, 512), Ok(512))
  assert_true(
    match @silverfire_ct.validate_power_of_two_pool_size(0, 0) {
      Err(_) => true
      Ok(_) => false
    },
  )
  assert_true(
    match @silverfire_ct.validate_power_of_two_pool_size(6, 6) {
      Err(_) => true
      Ok(_) => false
    },
  )
  assert_true(
    match @silverfire_ct.validate_power_of_two_pool_size(64, 32) {
      Err(_) => true
      Ok(_) => false
    },
  )
}

///|
test "objdump_parser_and_gate_reject_skipped_scan_div_and_secret_branches" {
  // 1. Clean branchless CT disassembly -> passes gate
  let clean_scan = @silverfire_ct.parse_objdump_disassembly(
    synthetic_clean_disasm(),
    "/tmp/silverfire_test_bin",
    SYNTH_BIN_HEX,
  )
  assert_true(clean_scan.scan_executed)
  assert_eq(clean_scan.scanned_symbol_count, 2)
  assert_eq(clean_scan.branchless_kernel_count, 2)
  assert_eq(clean_scan.mul_instruction_count, 2)
  assert_eq(clean_scan.branch_leak_count, 0)
  assert_true(clean_scan.flagged_instructions.is_empty())
  assert_eq(
    @silverfire_ct.verify_objdump_scan_gate(
      clean_scan,
      "sha256:" + SYNTH_BIN_HEX,
    ),
    Ok(()),
  )

  // 2. Skipped scan -> MUST fail closed
  let not_run = @silverfire_ct.ObjdumpScanResult::not_run("skipped by flag")
  assert_true(
    match
      @silverfire_ct.verify_objdump_scan_gate(
        not_run,
        "sha256:" + SYNTH_BIN_HEX,
      ) {
      Err(_) => true
      Ok(_) => false
    },
  )

  // 3. Binary digest mismatch -> MUST fail closed
  assert_true(
    match
      @silverfire_ct.verify_objdump_scan_gate(
        clean_scan,
        "sha256:ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      ) {
      Err(_) => true
      Ok(_) => false
    },
  )

  // 4. Disassembly with udiv in CT kernel -> flagged & rejected
  let div_disasm = "000000000001e7c0 <_M0FP29hoskinson22agentic__crypto__field14fe9__secp__mul.isra.0>:\n" +
    "   1e7c0:\t9ac10800 \tudiv\tx0, x0, x1\n" +
    "   1e7c4:\td65f03c0 \tret\n"
  let div_scan = @silverfire_ct.parse_objdump_disassembly(
    div_disasm, "/tmp/bad_div", SYNTH_BIN_HEX,
  )
  assert_eq(div_scan.branch_leak_count, 1)
  assert_true(div_scan.flagged_instructions.contains("udiv"))
  assert_true(
    match
      @silverfire_ct.verify_objdump_scan_gate(
        div_scan,
        "sha256:" + SYNTH_BIN_HEX,
      ) {
      Err(_) => true
      Ok(_) => false
    },
  )

  // 5. Disassembly with compiler-lowered conditional branch `b.ne` in `ct__select__u256` -> flagged & rejected
  let branch_disasm = "000000000001e350 <_M0FP29hoskinson21agentic__crypto__core16ct__select__u256.isra.0>:\n" +
    "   1e350:\tf100001f \tcmp\tx0, #0x0\n" +
    "   1e354:\t54000041 \tb.ne\t1e35c\n" +
    "   1e358:\taa0203e0 \tmov\tx0, x2\n" +
    "   1e35c:\td65f03c0 \tret\n"
  let branch_scan = @silverfire_ct.parse_objdump_disassembly(
    branch_disasm, "/tmp/bad_branch", SYNTH_BIN_HEX,
  )
  assert_eq(branch_scan.branch_leak_count, 1)
  assert_true(branch_scan.flagged_instructions.contains("b.ne"))
  assert_true(
    match
      @silverfire_ct.verify_objdump_scan_gate(
        branch_scan,
        "sha256:" + SYNTH_BIN_HEX,
      ) {
      Err(_) => true
      Ok(_) => false
    },
  )
}

///|
test "crop_p95_strips_injected_os_scheduler_outliers" {
  let classes = @silverfire_ct.build_interleaved_schedule(
    6000, 0xAAAA_BBBB_CCCC_DDDDUL,
  )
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
  let uncropped = @silverfire_ct.compute_welch_t(
    classes, ticks, crop_percentile=100,
  )
  assert_true(uncropped.abs_t_milli > 8000L)
  // p95 cropping strips all injected spikes cleanly -> |t| < 4.500
  let cutoff = @silverfire_ct.crop_p95(ticks)
  assert_true(cutoff <= 515UL)
  let cropped = @silverfire_ct.compute_welch_t(
    classes, ticks, crop_percentile=95,
  )
  assert_true(cropped.cropped_samples >= 10000L)
  assert_true(cropped.abs_t_milli < 4500L)
}

///|
test "target_ct_support_posture_non_tautological_tuple_and_objdump_gate_fail_closed" {
  // Honest target capability posture
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@silverfire_ct.TargetArch::Native),
    @silverfire_ct.EvidenceCheckStatus::Passed,
  )
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@silverfire_ct.TargetArch::Wasm),
    @silverfire_ct.EvidenceCheckStatus::Unsupported,
  )
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@silverfire_ct.TargetArch::WasmGc),
    @silverfire_ct.EvidenceCheckStatus::Unsupported,
  )
  assert_eq(
    @silverfire_ct.check_target_ct_supported(@silverfire_ct.TargetArch::Js),
    @silverfire_ct.EvidenceCheckStatus::Unsupported,
  )

  let cfg = @silverfire_ct.CtBatchConfig::default()
  let classes = @silverfire_ct.build_interleaved_schedule(
    6000, 0x0102_0304_0506_0708UL,
  )
  let rng = @silverfire_ct.SplitMix64::new(0x1020_3040_5060_7080UL)
  let clean_ticks = FixedArray::make(12000, 0UL)
  let leaky_ticks = FixedArray::make(12000, 0UL)
  let cand_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    let b1 = 256UL + ((rng.next_u64() % 9UL) * 16UL)
    let b2 = 256UL + ((rng.next_u64() % 9UL) * 16UL)
    let b3 = 256UL + ((rng.next_u64() % 9UL) * 16UL)
    clean_ticks[i] = b1
    leaky_ticks[i] = if classes[i] == b'\x00' { b2 } else { b2 + 160UL }
    cand_ticks[i] = b3
  }
  let clean_rep = make_synthetic_report(
    "clean_baseline", CleanBaseline, classes, clean_ticks, cfg,
  )
  let leaky_rep = make_synthetic_report(
    "leaky_control", LeakyPositiveControl, classes, leaky_ticks, cfg,
  )
  let cand_rep = make_synthetic_report(
    "ct_select_u256", CandidatePrimitive, classes, cand_ticks, cfg,
  )

  // 1. Valid Native suite -> Admitted + authentic "SilverfireEcdsa" suite + real objdump metadata
  let admitted = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [cand_rep],
  )
  assert_true(admitted.verdict.is_admitted())
  let json = @silverfire_ct.suite_report_to_json(admitted)
  assert_true(json.contains("\"verdict\":\"Admitted\""))
  assert_true(json.contains("\"suite\":\"SilverfireEcdsa\""))
  assert_false(json.contains("Ed25519Pure"))
  assert_true(json.contains("\"scan_executed\":true"))
  assert_true(json.contains("\"scanned_symbol_count\":2"))
  assert_true(json.contains("\"timer_freq_hz\":62500000"))
  assert_true(json.contains("\"timer_tick_step_ticks\":16"))

  // 2. Non-self-comparing tuple binding: expected_tuple differs from audit.tuple -> Rejected (TupleMismatch)
  let mismatched_expected : @silverfire_ct.ConstantTimeTuple = {
    ..synthetic_tuple(@silverfire_ct.TargetArch::Native),
    binary_digest: "sha256:ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
  }
  let r_mismatch = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    mismatched_expected,
    clean_rep,
    leaky_rep,
    [cand_rep],
  )
  assert_false(r_mismatch.verdict.is_admitted())
  let mismatch_json = @silverfire_ct.suite_report_to_json(r_mismatch)
  assert_true(mismatch_json.contains("TupleMismatch:binary_digest"))

  // 3. Skipped objdump scan -> MUST refuse promotion to TargetVerified (NotRun + Rejected)
  let skipped_audit : @silverfire_ct.CtAuditMetadata = {
    ..synthetic_audit(@silverfire_ct.TargetArch::Native),
    objdump_scan: @silverfire_ct.ObjdumpScanResult::not_run("scan omitted"),
  }
  let r_no_scan = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    skipped_audit,
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [cand_rep],
  )
  assert_false(r_no_scan.verdict.is_admitted())
  assert_eq(
    r_no_scan.receipt.evidence_tier,
    @silverfire_ct.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
  assert_eq(
    r_no_scan.receipt.branch_trace.status,
    @silverfire_ct.EvidenceCheckStatus::NotRun,
  )
  assert_eq(
    r_no_scan.receipt.operand_check.status,
    @silverfire_ct.EvidenceCheckStatus::NotRun,
  )

  // 4. Non-native target (Js, Wasm, WasmGc) -> MUST fail closed as Rejected + Unsupported
  for bad_target in [
    @silverfire_ct.TargetArch::Js,
    @silverfire_ct.TargetArch::Wasm,
    @silverfire_ct.TargetArch::WasmGc,
  ] {
    let non_native = @silverfire_ct.build_ct_receipt(
      cfg,
      synthetic_hw(),
      synthetic_audit(bad_target),
      synthetic_tuple(bad_target),
      clean_rep,
      leaky_rep,
      [cand_rep],
    )
    assert_false(non_native.verdict.is_admitted())
    assert_eq(
      non_native.receipt.timing.status,
      @silverfire_ct.EvidenceCheckStatus::Unsupported,
    )
    assert_eq(
      non_native.receipt.evidence_tier,
      @silverfire_ct.ConstantTimeEvidenceTier::StaticSourceOnly,
    )
  }

  // 5. Undetected leaky control (passing clean ticks as leaky control) -> Rejected
  let no_leak_detected = make_synthetic_report(
    "bad_leaky", LeakyPositiveControl, classes, clean_ticks, cfg,
  )
  let r_no_pos = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    no_leak_detected,
    [cand_rep],
  )
  assert_false(r_no_pos.verdict.is_admitted())

  // 6. Leaky candidate workload -> Rejected
  let leaky_cand = make_synthetic_report(
    "leaky_cand", CandidatePrimitive, classes, leaky_ticks, cfg,
  )
  let r_leaky_cand = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [leaky_cand],
  )
  assert_false(r_leaky_cand.verdict.is_admitted())

  // 7. Permissive self-declared config threshold (max_abs_t_milli = 50_000) -> Rejected by independent policy!
  let permissive_cfg : @silverfire_ct.CtBatchConfig = {
    ..cfg,
    max_abs_t_milli: 50000L,
  }
  let r_perm = @silverfire_ct.build_ct_receipt(
    permissive_cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [cand_rep],
  )
  assert_false(r_perm.verdict.is_admitted())
}

///|
test "post_crop_degenerate_and_under_floor_classes_rejected_as_unknown" {
  let cfg = @silverfire_ct.CtBatchConfig::default()
  let rng = @silverfire_ct.SplitMix64::new(0x3141_5926_5358_9793UL)

  // Baseline valid controls for full receipt admission tests
  let valid_classes = @silverfire_ct.build_interleaved_schedule(
    6000, 0x2718_2818_2845_9045UL,
  )
  let clean_ticks = FixedArray::make(12000, 0UL)
  let leaky_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    let b = 256UL + ((rng.next_u64() % 9UL) * 16UL)
    clean_ticks[i] = b
    leaky_ticks[i] = if valid_classes[i] == b'\x00' { b } else { b + 160UL }
  }
  let clean_rep = make_synthetic_report(
    "clean_baseline", CleanBaseline, valid_classes, clean_ticks, cfg,
  )
  let leaky_rep = make_synthetic_report(
    "leaky_control", LeakyPositiveControl, valid_classes, leaky_ticks, cfg,
  )

  // Case 1: Post-cropping leaves n0 = 1, n1 = 11399 (total cropped = 11400 >= 10000).
  // MUST return Unknown(InsufficientSamples) — NEVER Pass!
  let n0_one_classes = FixedArray::make(12000, b'\x01')
  let n0_one_ticks = FixedArray::make(12000, 0UL)
  n0_one_classes[0] = b'\x00'
  n0_one_ticks[0] = 256UL
  for i = 1; i <= 600; i = i + 1 {
    n0_one_classes[i] = b'\x00'
    n0_one_ticks[i] = 500_000UL
  }
  for i = 601; i < 12000; i = i + 1 {
    n0_one_classes[i] = b'\x01'
    n0_one_ticks[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  let stats_n0_one = @silverfire_ct.compute_welch_t(
    n0_one_classes, n0_one_ticks,
  )
  assert_eq(stats_n0_one.cropped_samples, 11400L)
  assert_eq(stats_n0_one.n0, 1L)
  assert_eq(stats_n0_one.n1, 11399L)
  assert_eq(
    @silverfire_ct.evaluate_measurement_outcome(
      CandidatePrimitive,
      stats_n0_one,
      cfg,
      10000L,
      timer_step_ticks=16UL,
    ),
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::InsufficientSamples,
    ),
  )
  // Even with explicit min_per_class = 0, n0 = 1 MUST still be Unknown(InsufficientSamples)
  assert_eq(
    @silverfire_ct.classify_welch_outcome(
      false,
      stats_n0_one,
      4500L,
      10000L,
      10000L,
      timer_step_ticks=16UL,
      min_per_class=0L,
    ),
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::InsufficientSamples,
    ),
  )
  assert_false(
    @silverfire_ct.evaluate_measurement_passed(
      CandidatePrimitive,
      stats_n0_one,
      cfg,
      10000L,
      timer_step_ticks=16UL,
    ),
  )
  // Receipt admission MUST reject a degenerate n0 = 1 candidate even if forged as Pass
  let forged_n0_one : @silverfire_ct.CtMeasurementReport = {
    spec: {
      name: "degenerate_n0_one",
      description: "cropped n0 = 1",
      role: CandidatePrimitive,
      inner_reps: 1,
    },
    wall_ns: 1000UL,
    stats: stats_n0_one,
    outcome: @silverfire_ct.CtTimingOutcome::Pass,
    passed: true,
    sink_acc: 0UL,
  }
  let rep_n0_one = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [forged_n0_one],
  )
  assert_false(rep_n0_one.verdict.is_admitted())
  assert_eq(
    rep_n0_one.receipt.evidence_tier,
    @silverfire_ct.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
  assert_eq(
    rep_n0_one.workloads[0].outcome,
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::InsufficientSamples,
    ),
  )
  assert_false(rep_n0_one.workloads[0].passed)
  let json_n0_one = @silverfire_ct.suite_report_to_json(rep_n0_one)
  assert_true(json_n0_one.contains("\"outcome\":\"Unknown(InsufficientSamples)\""))
  assert_true(json_n0_one.contains("\"min_samples_per_class\":100"))
  assert_true(json_n0_one.contains("\"min_cropped_class_samples\":1"))

  // Case 2: Post-cropping leaves n0 = 11400, n1 = 0 (total cropped = 11400 >= 10000).
  // MUST return Unknown(InsufficientSamples) — NEVER Pass!
  let n1_zero_classes = FixedArray::make(12000, b'\x00')
  let n1_zero_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 600; i = i + 1 {
    n1_zero_classes[i] = b'\x01'
    n1_zero_ticks[i] = 500_000UL
  }
  for i = 600; i < 12000; i = i + 1 {
    n1_zero_classes[i] = b'\x00'
    n1_zero_ticks[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  let stats_n1_zero = @silverfire_ct.compute_welch_t(
    n1_zero_classes, n1_zero_ticks,
  )
  assert_eq(stats_n1_zero.cropped_samples, 11400L)
  assert_eq(stats_n1_zero.n0, 11400L)
  assert_eq(stats_n1_zero.n1, 0L)
  assert_eq(
    @silverfire_ct.evaluate_measurement_outcome(
      CleanBaseline,
      stats_n1_zero,
      cfg,
      10000L,
      timer_step_ticks=16UL,
    ),
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::InsufficientSamples,
    ),
  )
  let bad_clean = make_synthetic_report(
    "degenerate_clean_n1_zero", CleanBaseline, n1_zero_classes, n1_zero_ticks, cfg,
  )
  let good_cand = make_synthetic_report(
    "good_cand", CandidatePrimitive, valid_classes, clean_ticks, cfg,
  )
  let rep_n1_zero = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    bad_clean,
    leaky_rep,
    [good_cand],
  )
  assert_false(rep_n1_zero.verdict.is_admitted())
  assert_eq(
    rep_n1_zero.receipt.evidence_tier,
    @silverfire_ct.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
  assert_eq(
    rep_n1_zero.clean_baseline.outcome,
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::InsufficientSamples,
    ),
  )

  // Case 3: Post-cropping leaves n0 = 11350, n1 = 50 (total = 11400 >= 10000,
  // n1 >= 2 so Welch t is finite, but n1 < 100 release-admission floor!).
  // MUST return Unknown(InsufficientSamples) under release admission!
  let skewed_classes = FixedArray::make(12000, b'\x00')
  let skewed_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 600; i = i + 1 {
    skewed_classes[i] = b'\x01'
    skewed_ticks[i] = 500_000UL
  }
  for i = 600; i < 650; i = i + 1 {
    skewed_classes[i] = b'\x01'
    skewed_ticks[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  for i = 650; i < 12000; i = i + 1 {
    skewed_classes[i] = b'\x00'
    skewed_ticks[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  let stats_skewed = @silverfire_ct.compute_welch_t(
    skewed_classes, skewed_ticks,
  )
  assert_eq(stats_skewed.cropped_samples, 11400L)
  assert_eq(stats_skewed.n0, 11350L)
  assert_eq(stats_skewed.n1, 50L)
  assert_false(stats_skewed.zero_variance)
  assert_true(stats_skewed.abs_t_milli < 4500L)
  assert_eq(
    @silverfire_ct.evaluate_measurement_outcome(
      CandidatePrimitive,
      stats_skewed,
      cfg,
      10000L,
      timer_step_ticks=16UL,
    ),
    @silverfire_ct.CtTimingOutcome::Unknown(
      @silverfire_ct.CtUnknownReason::InsufficientSamples,
    ),
  )
  // Explicit min_per_class = 2 allows n1 = 50, confirming the two-tier floor (2 vs 100)
  assert_eq(
    @silverfire_ct.classify_welch_outcome(
      false,
      stats_skewed,
      4500L,
      10000L,
      10000L,
      timer_step_ticks=16UL,
      min_per_class=2L,
    ),
    @silverfire_ct.CtTimingOutcome::Pass,
  )
  let skewed_cand = make_synthetic_report(
    "skewed_n1_50", CandidatePrimitive, skewed_classes, skewed_ticks, cfg,
  )
  let rep_skewed = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    synthetic_audit(@silverfire_ct.TargetArch::Native),
    synthetic_tuple(@silverfire_ct.TargetArch::Native),
    clean_rep,
    leaky_rep,
    [skewed_cand],
  )
  assert_false(rep_skewed.verdict.is_admitted())
  assert_eq(
    rep_skewed.receipt.evidence_tier,
    @silverfire_ct.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
}

///|
test "C9 objdump_required_symbol_families: enforces signing, rfc6979, hmac, ct_inv, sf_ecdsa_vault_sign_s_rfc6979_ct, and rfc6979_select_ct fail-closed" {
  let sym_sign_guarded = "0000000000010000 <_M0FP29hoskinson22agentic__crypto__ecdsa30sign__guarded__secp256k1__attempt>:\n" +
    "   10000:\taa0003e1 \tmov\tx1, x0\n" +
    "   10004:\td65f03c0 \tret\n"
  let sym_rfc6979 = "0000000000010100 <mbcrypto_rfc6979_sha256_derive_k>:\n" +
    "   10100:\taa0003e1 \tmov\tx1, x0\n" +
    "   10104:\td65f03c0 \tret\n"
  let sym_hmac = "0000000000010200 <mbcrypto_hmac_sha256_core>:\n" +
    "   10200:\taa0003e1 \tmov\tx1, x0\n" +
    "   10204:\td65f03c0 \tret\n"
  let sym_ct_inv = "0000000000010300 <_M0MP29hoskinson22agentic__crypto__field21SecretScalarSecp256k17ct__inv.isra.0>:\n" +
    "   10300:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   10304:\td65f03c0 \tret\n"
  let sym_vault_sign = "0000000000010400 <sf_ecdsa_vault_sign_s_rfc6979_ct>:\n" +
    "   10400:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   10404:\td65f03c0 \tret\n"
  let sym_rfc6979_select_ct = "0000000000010500 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   10500:\tcb0003e3 \tneg\tx3, x0\n" +
    "   10504:\tca020024 \teor\tx4, x1, x2\n" +
    "   10508:\t8a030084 \tand\tx4, x4, x3\n" +
    "   1050c:\tca040040 \teor\tx0, x2, x4\n" +
    "   10510:\td65f03c0 \tret\n"

  let full_disasm = sym_sign_guarded +
    sym_rfc6979 +
    sym_hmac +
    sym_ct_inv +
    sym_vault_sign +
    sym_rfc6979_select_ct
  let full_scan = @silverfire_ct.parse_objdump_disassembly(
    full_disasm, "/tmp/shipped_signer.exe", SYNTH_BIN_HEX,
  )
  assert_eq(full_scan.scanned_symbol_count, 6)
  assert_eq(full_scan.branchless_kernel_count, 1)
  assert_eq(full_scan.branch_leak_count, 0)
  assert_eq(
    @silverfire_ct.verify_ecdsa_objdump_scan_gate(
      full_scan,
      "sha256:" + SYNTH_BIN_HEX,
    ),
    Ok(()),
  )
  assert_eq(
    @silverfire_ct.verify_shipped_signer_objdump_scan_gate(
      full_scan,
      "sha256:" + SYNTH_BIN_HEX,
    ),
    Ok(()),
  )

  // Drop each required symbol family one at a time -> shipped-signer gate MUST fail closed!
  let drop_cases : Array[(String, String)] = [
    (
      "sign_guarded",
      sym_rfc6979 + sym_hmac + sym_ct_inv + sym_vault_sign + sym_rfc6979_select_ct,
    ),
    (
      "rfc6979",
      sym_sign_guarded + sym_hmac + sym_ct_inv + sym_vault_sign + sym_rfc6979_select_ct,
    ),
    (
      "hmac",
      sym_sign_guarded + sym_rfc6979 + sym_ct_inv + sym_vault_sign + sym_rfc6979_select_ct,
    ),
    (
      "ct_inv",
      sym_sign_guarded + sym_rfc6979 + sym_hmac + sym_vault_sign + sym_rfc6979_select_ct,
    ),
    (
      "sf_ecdsa_vault_sign_s_rfc6979_ct",
      sym_sign_guarded + sym_rfc6979 + sym_hmac + sym_ct_inv + sym_rfc6979_select_ct,
    ),
    (
      "rfc6979_select_ct",
      sym_sign_guarded + sym_rfc6979 + sym_hmac + sym_ct_inv + sym_vault_sign,
    ),
  ]
  for pair in drop_cases {
    let (dropped_name, partial_disasm) = pair
    let partial_scan = @silverfire_ct.parse_objdump_disassembly(
      partial_disasm, "/tmp/partial_signer.exe", SYNTH_BIN_HEX,
    )
    match
      @silverfire_ct.verify_shipped_signer_objdump_scan_gate(
        partial_scan,
        "sha256:" + SYNTH_BIN_HEX,
      ) {
      Err(msg) => {
        assert_true(msg.contains("missing required symbol families"))
        assert_true(msg.contains(dropped_name))
      }
      Ok(_) =>
        fail(
          "C9 gate MUST fail closed when required family '" +
          dropped_name +
          "' is missing",
        )
    }
  }

  // Division inside sf_ecdsa_vault_sign_s_rfc6979_ct MUST be flagged and rejected!
  let bad_vault = sym_sign_guarded +
    sym_rfc6979 +
    sym_hmac +
    sym_ct_inv +
    "0000000000010400 <sf_ecdsa_vault_sign_s_rfc6979_ct>:\n" +
    "   10400:\t9ac10800 \tudiv\tx0, x0, x1\n" +
    "   10404:\td65f03c0 \tret\n" +
    sym_rfc6979_select_ct
  let bad_scan = @silverfire_ct.parse_objdump_disassembly(
    bad_vault, "/tmp/bad_vault_signer.exe", SYNTH_BIN_HEX,
  )
  assert_eq(bad_scan.branch_leak_count, 1)
  assert_true(bad_scan.flagged_instructions.contains("udiv"))
  assert_true(
    @silverfire_ct.verify_ecdsa_objdump_scan_gate(
      bad_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "SF-01 objdump strict_branchless_gate: rejects ARM64 cbz and x86_64 je inside mbcrypto_rfc6979_select_candidate_ct" {
  // 1. Clean branchless selector passes verify_objdump_scan_gate
  let clean_selector = "0000000000010500 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   10500:\tcb0003e3 \tneg\tx3, x0\n" +
    "   10504:\tca020024 \teor\tx4, x1, x2\n" +
    "   10508:\t8a030084 \tand\tx4, x4, x3\n" +
    "   1050c:\tca040040 \teor\tx0, x2, x4\n" +
    "   10510:\td65f03c0 \tret\n"
  let clean_scan = @silverfire_ct.parse_objdump_disassembly(
    clean_selector, "/tmp/sf01_clean_selector.exe", SYNTH_BIN_HEX,
  )
  assert_eq(clean_scan.scanned_symbol_count, 1)
  assert_eq(clean_scan.branchless_kernel_count, 1)
  assert_eq(clean_scan.branch_leak_count, 0)
  assert_eq(
    @silverfire_ct.verify_objdump_scan_gate(
      clean_scan,
      "sha256:" + SYNTH_BIN_HEX,
    ),
    Ok(()),
  )

  // 2. ARM64 conditional jump `cbz` inside mbcrypto_rfc6979_select_candidate_ct -> FAIL CLOSED
  let arm64_cbz_disasm = "0000000000010500 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   10500:\tb4000040 \tcbz\tx0, 10508\n" +
    "   10504:\taa0103e0 \tmov\tx0, x1\n" +
    "   10508:\td65f03c0 \tret\n"
  let arm64_scan = @silverfire_ct.parse_objdump_disassembly(
    arm64_cbz_disasm, "/tmp/sf01_arm64_cbz.exe", SYNTH_BIN_HEX,
  )
  assert_eq(arm64_scan.scanned_symbol_count, 1)
  assert_eq(arm64_scan.branchless_kernel_count, 1)
  assert_true(arm64_scan.branch_leak_count > 0)
  assert_true(arm64_scan.flagged_instructions.contains("cbz"))
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      arm64_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 3. x86_64 conditional jump `je` inside mbcrypto_rfc6979_select_candidate_ct -> FAIL CLOSED
  let x86_je_disasm = "0000000000010500 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   10500:\t48 85 ff             \ttest   %rdi,%rdi\n" +
    "   10503:\t74 03                \tje     10508\n" +
    "   10505:\t48 89 f0             \tmov    %rsi,%rax\n" +
    "   10508:\tc3                   \tret\n"
  let x86_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_je_disasm, "/tmp/sf01_x86_je.exe", SYNTH_BIN_HEX,
  )
  assert_eq(x86_scan.scanned_symbol_count, 1)
  assert_eq(x86_scan.branchless_kernel_count, 1)
  assert_true(x86_scan.branch_leak_count > 0)
  assert_true(x86_scan.flagged_instructions.contains("je"))
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      x86_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 4. ARM64 hinted conditional branch `bc.eq` inside mbcrypto_rfc6979_select_candidate_ct -> FAIL CLOSED
  let arm64_bceq_disasm = "0000000000010500 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   10500:\tf100001f \tcmp\tx0, #0x0\n" +
    "   10504:\t54000050 \tbc.eq\t1050c\n" +
    "   10508:\taa0103e0 \tmov\tx0, x1\n" +
    "   1050c:\td65f03c0 \tret\n"
  let arm64_bceq_scan = @silverfire_ct.parse_objdump_disassembly(
    arm64_bceq_disasm, "/tmp/sf01_arm64_bceq.exe", SYNTH_BIN_HEX,
  )
  assert_eq(arm64_bceq_scan.scanned_symbol_count, 1)
  assert_eq(arm64_bceq_scan.branchless_kernel_count, 1)
  assert_true(arm64_bceq_scan.branch_leak_count > 0)
  assert_true(arm64_bceq_scan.flagged_instructions.contains("bc.eq"))
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      arm64_bceq_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 5. x86_64 loop-family conditional transfer `loopne` inside mbcrypto_rfc6979_select_candidate_ct -> FAIL CLOSED
  let x86_loopne_disasm = "0000000000010500 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   10500:\t48 85 ff             \ttest   %rdi,%rdi\n" +
    "   10503:\te0 fb                \tloopne 10500\n" +
    "   10505:\tc3                   \tret\n"
  let x86_loopne_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_loopne_disasm, "/tmp/sf01_x86_loopne.exe", SYNTH_BIN_HEX,
  )
  assert_eq(x86_loopne_scan.scanned_symbol_count, 1)
  assert_eq(x86_loopne_scan.branchless_kernel_count, 1)
  assert_true(x86_loopne_scan.branch_leak_count > 0)
  assert_true(x86_loopne_scan.flagged_instructions.contains("loopne"))
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      x86_loopne_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "SF-01 objdump required_symbol_families: omitting mbcrypto_rfc6979_select_candidate_ct fails closed" {
  let missing_selector_disasm = "0000000000010000 <_M0FP29hoskinson22agentic__crypto__ecdsa30sign__guarded__secp256k1__attempt>:\n" +
    "   10000:\taa0003e1 \tmov\tx1, x0\n" +
    "   10004:\td65f03c0 \tret\n" +
    "0000000000010100 <mbcrypto_rfc6979_sha256_derive_k>:\n" +
    "   10100:\taa0003e1 \tmov\tx1, x0\n" +
    "   10104:\td65f03c0 \tret\n" +
    "0000000000010200 <mbcrypto_hmac_sha256_core>:\n" +
    "   10200:\taa0003e1 \tmov\tx1, x0\n" +
    "   10204:\td65f03c0 \tret\n" +
    "0000000000010300 <_M0MP29hoskinson22agentic__crypto__field21SecretScalarSecp256k17ct__inv.isra.0>:\n" +
    "   10300:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   10304:\td65f03c0 \tret\n" +
    "0000000000010400 <sf_ecdsa_vault_sign_s_rfc6979_ct>:\n" +
    "   10400:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   10404:\td65f03c0 \tret\n"
  let scan = @silverfire_ct.parse_objdump_disassembly(
    missing_selector_disasm, "/tmp/sf01_missing_selector.exe", SYNTH_BIN_HEX,
  )
  assert_eq(scan.scanned_symbol_count, 5)
  assert_eq(scan.branch_leak_count, 0)
  match
    @silverfire_ct.verify_objdump_scan_gate(
      scan,
      "sha256:" + SYNTH_BIN_HEX,
      required_symbol_families=@silverfire_ct.default_required_ecdsa_symbol_families(),
    ) {
    Err(msg) => {
      assert_true(msg.contains("missing required symbol families"))
      assert_true(msg.contains("rfc6979_select_ct"))
    }
    Ok(_) =>
      fail(
        "verify_objdump_scan_gate MUST fail closed when mbcrypto_rfc6979_select_candidate_ct is omitted (ECDSA families)",
      )
  }
  match
    @silverfire_ct.verify_objdump_scan_gate(
      scan,
      "sha256:" + SYNTH_BIN_HEX,
      required_symbol_families=@silverfire_ct.default_required_shipped_signer_symbol_families(),
    ) {
    Err(msg) => {
      assert_true(msg.contains("missing required symbol families"))
      assert_true(msg.contains("rfc6979_select_ct"))
    }
    Ok(_) =>
      fail(
        "verify_objdump_scan_gate MUST fail closed when mbcrypto_rfc6979_select_candidate_ct is omitted (shipped-signer families)",
      )
  }
  assert_true(
    @silverfire_ct.verify_ecdsa_objdump_scan_gate(
      scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
  assert_true(
    @silverfire_ct.verify_shipped_signer_objdump_scan_gate(
      scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "V032-H-001: exact symbol identity prevents fe9__secp__mul__small prefix shadowing and rejects duplicate/overlapping spans and conflicting policies" {
  // 1. Canonical leaf extraction for MoonBit mangled names + compiler clone suffixes
  assert_eq(
    @silverfire_ct.extract_canonical_symbol_name(
      "_M0FP29hoskinson22agentic__crypto__field21fe9__secp__mul__small.isra.0",
    ),
    "fe9__secp__mul__small",
  )
  assert_eq(
    @silverfire_ct.extract_canonical_symbol_name(
      "_M0FP29hoskinson22agentic__crypto__field30fe9__secp__mul__small__bounded.isra.0",
    ),
    "fe9__secp__mul__small__bounded",
  )
  assert_eq(
    @silverfire_ct.extract_canonical_symbol_name(
      "_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct",
    ),
    "fe9__secp__mul__small__ct",
  )

  // 2. Acceptance: general fe9__secp__mul__small (with public k <= 64 branch) follows its
  //    exact exclusion policy WITHOUT shadowing __bounded or __ct (both StrictBranchless).
  let fe9_small_disasm = "000000000001fa80 <_M0FP29hoskinson22agentic__crypto__field30fe9__secp__mul__small__bounded.isra.0>:\n" +
    "   1fa80:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1fa84:\td65f03c0 \tret\n" +
    "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fb00:\t92401442 \tand\tx2, x2, #0x3f\n" +
    "   1fb04:\t94000000 \tbl\t1fa80\n" +
    "   1fb08:\td65f03c0 \tret\n" +
    "0000000000024388 <_M0FP29hoskinson22agentic__crypto__field21fe9__secp__mul__small.isra.0>:\n" +
    "   24388:\tf101005f \tcmp\tx2, #0x40\n" +
    "   2438c:\t54000088 \tb.hi\t2439c\n" +
    "   24390:\td65f03c0 \tret\n"
  let fe9_scan = @silverfire_ct.parse_objdump_disassembly(
    fe9_small_disasm, "/tmp/fe9_small.exe", SYNTH_BIN_HEX,
  )
  assert_eq(fe9_scan.scanned_symbol_count, 2)
  assert_eq(fe9_scan.branchless_kernel_count, 2)
  assert_eq(fe9_scan.branch_leak_count, 0)
  assert_true(fe9_scan.resolution_errors.is_empty())
  assert_true(
    fe9_scan.inspected_symbols.contains(
      "_M0FP29hoskinson22agentic__crypto__field30fe9__secp__mul__small__bounded.isra.0",
    ),
  )
  assert_true(
    fe9_scan.inspected_symbols.contains(
      "_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct",
    ),
  )
  assert_true(
    fe9_scan.excluded_symbols.contains(
      "_M0FP29hoskinson22agentic__crypto__field21fe9__secp__mul__small.isra.0",
    ),
  )
  match
    @silverfire_ct.verify_fe9_mul_small_identity_gate(
      fe9_scan,
      "sha256:" + SYNTH_BIN_HEX,
    ) {
    Ok(ranges) => {
      assert_eq(ranges.length(), 3)
      assert_eq(ranges[0].canonical_name, "fe9__secp__mul__small__bounded")
      assert_eq(ranges[0].policy, @silverfire_ct.SymbolCtPolicy::StrictBranchless)
      assert_eq(ranges[0].instruction_count, 2)
      assert_eq(ranges[1].canonical_name, "fe9__secp__mul__small__ct")
      assert_eq(ranges[1].policy, @silverfire_ct.SymbolCtPolicy::StrictBranchless)
      assert_eq(ranges[1].instruction_count, 3)
      assert_eq(ranges[2].canonical_name, "fe9__secp__mul__small")
      assert_eq(ranges[2].policy, @silverfire_ct.SymbolCtPolicy::Excluded)
      assert_eq(ranges[2].instruction_count, 3)
    }
    Err(msg) => fail("V032-H-001 acceptance failed: " + msg)
  }

  // 3. Negative control: branch inside fe9__secp__mul__small__bounded is caught immediately
  let leaky_bounded = "000000000001fa80 <_M0FP29hoskinson22agentic__crypto__field30fe9__secp__mul__small__bounded.isra.0>:\n" +
    "   1fa80:\tb4000040 \tcbz\tx0, 1fa88\n" +
    "   1fa84:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1fa88:\td65f03c0 \tret\n" +
    "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fb00:\td65f03c0 \tret\n"
  let leaky_bounded_scan = @silverfire_ct.parse_objdump_disassembly(
    leaky_bounded, "/tmp/fe9_small_leaky.exe", SYNTH_BIN_HEX,
  )
  assert_true(leaky_bounded_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_fe9_mul_small_identity_gate(
      leaky_bounded_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 4. Negative control: legacy prefix-shadowing exclusion fails closed
  let shadowed_scan = @silverfire_ct.parse_objdump_disassembly(
    fe9_small_disasm,
    "/tmp/fe9_shadowed.exe",
    SYNTH_BIN_HEX,
    excluded_substrings=["fe9__secp__mul__small"],
  )
  assert_false(shadowed_scan.resolution_errors.is_empty())
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      shadowed_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 5. Negative control: duplicate/aliased start address span fails closed
  let aliased_disasm = "000000000001fa80 <_M0FP29hoskinson22agentic__crypto__field30fe9__secp__mul__small__bounded>:\n" +
    "   1fa80:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1fa84:\td65f03c0 \tret\n" +
    "000000000001fa80 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fa80:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1fa84:\td65f03c0 \tret\n"
  let aliased_scan = @silverfire_ct.parse_objdump_disassembly(
    aliased_disasm, "/tmp/fe9_aliased.exe", SYNTH_BIN_HEX,
  )
  assert_false(aliased_scan.resolution_errors.is_empty())
  assert_true(
    @silverfire_ct.verify_fe9_mul_small_identity_gate(
      aliased_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 6. Negative control: overlapping address spans fail closed
  let overlapping_disasm = "000000000001fa80 <_M0FP29hoskinson22agentic__crypto__field30fe9__secp__mul__small__bounded>:\n" +
    "   1fa80:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1fa88:\td65f03c0 \tret\n" +
    "000000000001fa84 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fa84:\t92401442 \tand\tx2, x2, #0x3f\n" +
    "   1fa8c:\td65f03c0 \tret\n"
  let overlapping_scan = @silverfire_ct.parse_objdump_disassembly(
    overlapping_disasm, "/tmp/fe9_overlap.exe", SYNTH_BIN_HEX,
  )
  assert_false(overlapping_scan.resolution_errors.is_empty())
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      overlapping_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 7. Negative control: conflicting policies (StrictBranchless + PublicCountedLoop) fail closed
  let conflict_scan = @silverfire_ct.parse_objdump_disassembly(
    fe9_small_disasm,
    "/tmp/fe9_conflict.exe",
    SYNTH_BIN_HEX,
    no_zero_bit_branch_substrings=["fe9__secp__mul__small__ct"],
  )
  assert_false(conflict_scan.resolution_errors.is_empty())
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      conflict_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "V032-H-002 / R1-18 / A2-04: SafeGCD30 verifies standalone 4 kernels, rejects inlined_into on StrictBranchless, and enforces exact 2 public counted-loop back-edges on sg30_invert_ct_core" {
  let sym_de = "000000000001edc0 <_M0FP29hoskinson22agentic__crypto__field20sg30__update__de__30.isra.0>:\n" +
    "   1edc0:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1edc4:\td65f03c0 \tret\n"
  let sym_fg = "000000000001ef00 <_M0FP29hoskinson22agentic__crypto__field24sg30__update__fg__30__ct>:\n" +
    "   1ef00:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1ef04:\td65f03c0 \tret\n"
  let sym_norm = "000000000001ec04 <_M0FP29hoskinson22agentic__crypto__field19sg30__normalize__30.isra.0>:\n" +
    "   1ec04:\t8a010000 \tand\tx0, x0, x1\n" +
    "   1ec08:\td65f03c0 \tret\n"
  // Exact 2 nested public counted-loop back-edges (30 inner in caller-saved w3 + 20 outer
  // in callee-saved w25 surviving bl calls), both backward with immediate mov + subs #0x1
  let sym_inv = "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   2620c:\t54ffffe1 \tb.ne\t26208 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core+0x8>\n" +
    "   26210:\t97fffec0 \tbl\t1edc0\n" +
    "   26214:\t97ffff5b \tbl\t1ef00\n" +
    "   26218:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   2621c:\t54ffff41 \tb.ne\t26204 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core+0x4>\n" +
    "   26220:\t97fffe44 \tbl\t1ec04\n" +
    "   26224:\td65f03c0 \tret\n"
  let sym_public_var = "0000000000034040 <_M0FP29hoskinson22agentic__crypto__field25sg30__update__fg__30__var>:\n" +
    "   34040:\tb4000040 \tcbz\tx0, 34048\n" +
    "   34044:\td65f03c0 \tret\n"

  // 1. Standalone emission of all 4 SafeGCD30 kernels (+ excluded public var routine) passes
  let full_sg30 = sym_de + sym_fg + sym_norm + sym_inv + sym_public_var
  let full_scan = @silverfire_ct.parse_objdump_disassembly(
    full_sg30, "/tmp/safegcd30_full.exe", SYNTH_BIN_HEX,
  )
  assert_eq(full_scan.scanned_symbol_count, 4)
  assert_eq(full_scan.branchless_kernel_count, 3)
  assert_eq(full_scan.branch_leak_count, 0)
  match
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      full_scan,
      "sha256:" + SYNTH_BIN_HEX,
    ) {
    Ok(ranges) => {
      assert_eq(ranges.length(), 4)
      assert_eq(ranges[0].policy, @silverfire_ct.SymbolCtPolicy::StrictBranchless)
      assert_eq(ranges[0].inlined_into, "")
      assert_eq(ranges[1].policy, @silverfire_ct.SymbolCtPolicy::StrictBranchless)
      assert_eq(ranges[1].inlined_into, "")
      assert_eq(ranges[2].policy, @silverfire_ct.SymbolCtPolicy::StrictBranchless)
      assert_eq(ranges[2].inlined_into, "")
      assert_eq(ranges[3].policy, @silverfire_ct.SymbolCtPolicy::PublicCountedLoop)
      assert_eq(ranges[3].inlined_into, "")
    }
    Err(msg) => fail("SafeGCD30 standalone gate failed: " + msg)
  }

  // 2. R1-18 / A2-04: NEVER allow StrictBranchless SafeGCD30 kernel to inherit
  //    PublicCountedLoop host policy via `inlined_bindings` or non-empty `inlined_into`!
  let inlined_sg30 = sym_de + sym_norm + sym_inv
  let inlined_scan = @silverfire_ct.parse_objdump_disassembly(
    inlined_sg30, "/tmp/safegcd30_inlined.exe", SYNTH_BIN_HEX,
  )
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      inlined_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
  match
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      inlined_scan,
      "sha256:" + SYNTH_BIN_HEX,
      inlined_bindings=[("sg30_update_fg_30_ct", "sg30__invert__ct__core")],
    ) {
    Err(msg) => assert_true(msg.contains("StrictBranchless"))
    Ok(_) =>
      fail(
        "R1-18/A2-04: inlined_bindings on StrictBranchless sg30_update_fg_30_ct MUST fail closed",
      )
  }
  // Even if all 4 symbols exist, passing inlined_bindings for a StrictBranchless routine MUST fail closed
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      full_scan,
      "sha256:" + SYNTH_BIN_HEX,
      inlined_bindings=[("sg30_update_de_30", "sg30__invert__ct__core")],
    )
    is Err(_),
  )
  // Direct non-empty `inlined_into` on a StrictBranchless AuditedSymbolRange MUST fail both gates
  let forged_inlined_ranges = full_scan.audited_ranges.copy()
  for i = 0; i < forged_inlined_ranges.length(); i = i + 1 {
    if forged_inlined_ranges[i].canonical_name == "sg30__update__fg__30__ct" {
      forged_inlined_ranges[i] = {
        ..forged_inlined_ranges[i],
        inlined_into: "sg30__invert__ct__core",
      }
    }
  }
  let forged_scan : @silverfire_ct.ObjdumpScanResult = {
    ..full_scan,
    audited_ranges: forged_inlined_ranges,
  }
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      forged_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      forged_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 3. Negative control: omitting ANY of the 4 SafeGCD30 routines fails admission
  let omit_cases : Array[(String, String)] = [
    ("sg30_update_de_30", sym_fg + sym_norm + sym_inv),
    ("sg30_update_fg_30_ct", sym_de + sym_norm + sym_inv),
    ("sg30_normalize_30", sym_de + sym_fg + sym_inv),
    ("sg30_invert_ct_core", sym_de + sym_fg + sym_norm),
  ]
  for pair in omit_cases {
    let (omitted, disasm) = pair
    let s = @silverfire_ct.parse_objdump_disassembly(
      disasm, "/tmp/sg30_omit.exe", SYNTH_BIN_HEX,
    )
    match
      @silverfire_ct.verify_safegcd30_objdump_scan_gate(
        s,
        "sha256:" + SYNTH_BIN_HEX,
      ) {
      Err(msg) => assert_true(msg.contains(omitted))
      Ok(_) => fail("omitting " + omitted + " MUST fail SafeGCD30 gate")
    }
  }

  // 4. Negative control: secret cbz inside sg30__invert__ct__core fails admission
  let leaky_inv = sym_de +
    sym_fg +
    sym_norm +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\tb4000040 \tcbz\tx0, 26208\n" +
    "   26208:\td65f03c0 \tret\n"
  let leaky_inv_scan = @silverfire_ct.parse_objdump_disassembly(
    leaky_inv, "/tmp/sg30_leaky_inv.exe", SYNTH_BIN_HEX,
  )
  assert_true(leaky_inv_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      leaky_inv_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 5. Negative control (R1-18 / A2-04): extra secret cmp + b.lt inside sg30__invert__ct__core
  //    (3 conditional branches instead of exact 2 public back-edges) MUST fail closed!
  let extra_branch_inv = sym_de +
    sym_fg +
    sym_norm +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800285 \tmov\tw5, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t6b01001f \tcmp\tw0, w1\n" +
    "   2620c:\t5400004b \tb.lt\t26214\n" +
    "   26210:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   26214:\t54ffffe1 \tb.ne\t26210\n" +
    "   26218:\t710004a5 \tsubs\tw5, w5, #0x1\n" +
    "   2621c:\t54ffff41 \tb.ne\t26204\n" +
    "   26220:\td65f03c0 \tret\n"
  let extra_branch_scan = @silverfire_ct.parse_objdump_disassembly(
    extra_branch_inv, "/tmp/sg30_extra_branch.exe", SYNTH_BIN_HEX,
  )
  assert_true(extra_branch_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      extra_branch_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 6. Negative control (R1-18 / A2-04): 2 conditional branches where one uses a secret
  //    register-vs-register `cmp w0, w1` (non-public controlling operand) MUST fail closed!
  let secret_cmp_inv = sym_de +
    sym_fg +
    sym_norm +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t6b01001f \tcmp\tw0, w1\n" +
    "   26204:\t54ffffe1 \tb.ne\t26200\n" +
    "   26208:\t710004a5 \tsubs\tw5, w5, #0x1\n" +
    "   2620c:\t54ffffa1 \tb.ne\t26200\n" +
    "   26210:\td65f03c0 \tret\n"
  let secret_cmp_scan = @silverfire_ct.parse_objdump_disassembly(
    secret_cmp_inv, "/tmp/sg30_secret_cmp.exe", SYNTH_BIN_HEX,
  )
  assert_true(secret_cmp_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      secret_cmp_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // 7. Negative control (A2-04): only 1 back-edge branch (wrong loop count) MUST fail closed!
  let one_loop_inv = sym_de +
    sym_fg +
    sym_norm +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   26204:\t54ffffe1 \tb.ne\t26200\n" +
    "   26208:\td65f03c0 \tret\n"
  let one_loop_scan = @silverfire_ct.parse_objdump_disassembly(
    one_loop_inv, "/tmp/sg30_one_loop.exe", SYNTH_BIN_HEX,
  )
  assert_true(one_loop_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      one_loop_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "V032-H-004: build_ct_receipt enforces profile mandatory symbol families and rejects missing family even when reported symbols pass" {
  let cfg = @silverfire_ct.CtBatchConfig::default()
  let classes = @silverfire_ct.build_interleaved_schedule(
    6000, 0xCAFE_1234_5678_90ABUL,
  )
  let rng = @silverfire_ct.SplitMix64::new(0x0102_0304_0506_0708UL)
  let clean_ticks = FixedArray::make(12000, 0UL)
  let leaky_ticks = FixedArray::make(12000, 0UL)
  for i = 0; i < 12000; i = i + 1 {
    let base = 320UL + (rng.next_u64() % 5UL) * 16UL
    clean_ticks[i] = base
    leaky_ticks[i] = if classes[i] == b'\x00' { base } else { base + 256UL }
  }
  let clean_rep = make_synthetic_report(
    "clean_baseline", CleanBaseline, classes, clean_ticks, cfg,
  )
  let leaky_rep = make_synthetic_report(
    "leaky_control", LeakyPositiveControl, classes, leaky_ticks, cfg,
  )
  let cand_rep = make_synthetic_report(
    "ecdsa_cand", CandidatePrimitive, classes, clean_ticks, cfg,
  )

  let sym_sign = "0000000000010000 <_M0FP29hoskinson22agentic__crypto__ecdsa30sign__guarded__secp256k1__attempt>:\n" +
    "   10000:\taa0003e1 \tmov\tx1, x0\n" +
    "   10004:\td65f03c0 \tret\n"
  let sym_rfc6979 = "0000000000010100 <mbcrypto_rfc6979_sha256_derive_k>:\n" +
    "   10100:\taa0003e1 \tmov\tx1, x0\n" +
    "   10104:\td65f03c0 \tret\n"
  let sym_hmac = "0000000000010200 <mbcrypto_hmac_sha256_core>:\n" +
    "   10200:\taa0003e1 \tmov\tx1, x0\n" +
    "   10204:\td65f03c0 \tret\n"
  let sym_inv = "0000000000010300 <_M0MP29hoskinson22agentic__crypto__field21SecretScalarSecp256k17ct__inv.isra.0>:\n" +
    "   10300:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   10304:\td65f03c0 \tret\n"
  let sym_vault = "0000000000010400 <sf_ecdsa_vault_sign_s_rfc6979_ct>:\n" +
    "   10400:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   10404:\td65f03c0 \tret\n"
  let sym_sel = "0000000000010500 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   10500:\tcb0003e3 \tneg\tx3, x0\n" +
    "   10504:\td65f03c0 \tret\n"

  let full_scan = @silverfire_ct.parse_objdump_disassembly(
    sym_sign + sym_rfc6979 + sym_hmac + sym_inv + sym_vault + sym_sel,
    "/tmp/ecdsa_full.exe",
    SYNTH_BIN_HEX,
  )
  let base_tuple = synthetic_tuple(@silverfire_ct.TargetArch::Native)
  let ecdsa_tuple : @silverfire_ct.ConstantTimeTuple = {
    ..base_tuple,
    primitive_id: "silverfire.ecdsa.shipped_signer",
  }
  let full_audit : @silverfire_ct.CtAuditMetadata = {
    suite_name: @silverfire_ct.DEFAULT_ECDSA_SUITE_NAME,
    tuple: ecdsa_tuple,
    leakage_model: @silverfire_ct.LeakageModel::BranchMemoryAndOperandTiming,
    objdump_scan: full_scan,
    tool_limitations: ["Synthetic ECDSA receipt test."],
  }
  let admitted = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    full_audit,
    ecdsa_tuple,
    clean_rep,
    leaky_rep,
    [cand_rep],
    profile=Some(@silverfire_ct.CtReceiptProfile::ShippedSigner),
  )
  assert_true(admitted.verdict.is_admitted())
  assert_eq(
    admitted.receipt.evidence_tier,
    @silverfire_ct.ConstantTimeEvidenceTier::TargetVerified,
  )

  // Negative control: omit `hmac` while all other reported symbols pass with 0 leaks ->
  // MUST fail receipt admission under both explicit ShippedSigner profile and inferred ECDSA profile!
  let missing_hmac_scan = @silverfire_ct.parse_objdump_disassembly(
    sym_sign + sym_rfc6979 + sym_inv + sym_vault + sym_sel,
    "/tmp/ecdsa_no_hmac.exe",
    SYNTH_BIN_HEX,
  )
  assert_eq(missing_hmac_scan.branch_leak_count, 0)
  let partial_audit : @silverfire_ct.CtAuditMetadata = {
    ..full_audit,
    objdump_scan: missing_hmac_scan,
  }
  let rej_explicit = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    partial_audit,
    ecdsa_tuple,
    clean_rep,
    leaky_rep,
    [cand_rep],
    profile=Some(@silverfire_ct.CtReceiptProfile::ShippedSigner),
  )
  assert_false(rej_explicit.verdict.is_admitted())
  assert_eq(
    rej_explicit.receipt.evidence_tier,
    @silverfire_ct.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
  assert_eq(
    rej_explicit.receipt.branch_trace.status,
    @silverfire_ct.EvidenceCheckStatus::Failed,
  )
  assert_true(rej_explicit.receipt.branch_trace.notes.contains("hmac"))

  // Also fails closed via inferred profile when profile argument is omitted!
  let rej_inferred = @silverfire_ct.build_ct_receipt(
    cfg,
    synthetic_hw(),
    partial_audit,
    ecdsa_tuple,
    clean_rep,
    leaky_rep,
    [cand_rep],
  )
  assert_false(rej_inferred.verdict.is_admitted())
  assert_eq(
    rej_inferred.receipt.branch_trace.status,
    @silverfire_ct.EvidenceCheckStatus::Failed,
  )
}

///|
test "A2-05 / A2-08: not_run populates resolution_errors, audited_ranges non-empty enforced, and bc.eq/b.hs/loop/br/.cold/unclassified sg30 caught" {
  // 1. A2-05: not_run() populates resolution_errors with explicit reason (never vacuous)
  let nr = @silverfire_ct.ObjdumpScanResult::not_run("binary missing")
  assert_false(nr.scan_executed)
  assert_false(nr.resolution_errors.is_empty())
  assert_true(nr.resolution_errors[0].contains("binary missing"))
  let nr_empty = @silverfire_ct.ObjdumpScanResult::not_run("")
  assert_false(nr_empty.resolution_errors.is_empty())

  // 2. A2-05: empty audited_ranges or 0-instruction required family fails closed
  let base_disasm = "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fb00:\t92401442 \tand\tx2, x2, #0x3f\n" +
    "   1fb04:\td65f03c0 \tret\n"
  let base_scan = @silverfire_ct.parse_objdump_disassembly(
    base_disasm, "/tmp/a205.exe", SYNTH_BIN_HEX,
  )
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      { ..base_scan, audited_ranges: [] },
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
  let zero_insn_ranges : Array[@silverfire_ct.AuditedSymbolRange] = [
    { ..base_scan.audited_ranges[0], instruction_count: 0 },
  ]
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      { ..base_scan, audited_ranges: zero_insn_ranges },
      "sha256:" + SYNTH_BIN_HEX,
      required_symbol_families=[
        ("fe9_small_ct", ["fe9__secp__mul__small__ct"]),
      ],
    )
    is Err(_),
  )

  // 3. A2-08: synthetic disassembly catching `bc.eq`, `b.hs`, `loop`, `br`, `jmp *%rax`
  let bc_eq_disasm = "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fb00:\t54000050 \tbc.eq\t1fb08\n" +
    "   1fb04:\td65f03c0 \tret\n"
  let bc_eq_scan = @silverfire_ct.parse_objdump_disassembly(
    bc_eq_disasm, "/tmp/bc_eq.exe", SYNTH_BIN_HEX,
  )
  assert_true(bc_eq_scan.branch_leak_count > 0)
  assert_true(bc_eq_scan.flagged_instructions.contains("bc.eq"))
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(bc_eq_scan, "sha256:" + SYNTH_BIN_HEX)
    is Err(_),
  )

  let b_hs_disasm = "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fb00:\t54000042 \tb.hs\t1fb08\n" +
    "   1fb04:\td65f03c0 \tret\n"
  let b_hs_scan = @silverfire_ct.parse_objdump_disassembly(
    b_hs_disasm, "/tmp/b_hs.exe", SYNTH_BIN_HEX,
  )
  assert_true(b_hs_scan.branch_leak_count > 0)
  assert_true(b_hs_scan.flagged_instructions.contains("b.hs"))

  let loop_disasm = "000000000001fb00 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   1fb00:\te2 fe                \tloop   1fb00\n" +
    "   1fb02:\tc3                   \tret\n"
  let loop_scan = @silverfire_ct.parse_objdump_disassembly(
    loop_disasm, "/tmp/x86_loop.exe", SYNTH_BIN_HEX,
  )
  assert_true(loop_scan.branch_leak_count > 0)
  assert_true(loop_scan.flagged_instructions.contains("loop"))

  let br_disasm = "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
    "   1fb00:\td61f0000 \tbr\tx0\n" +
    "   1fb04:\td65f03c0 \tret\n"
  let br_scan = @silverfire_ct.parse_objdump_disassembly(
    br_disasm, "/tmp/arm_br.exe", SYNTH_BIN_HEX,
  )
  assert_true(br_scan.branch_leak_count > 0)
  assert_true(br_scan.flagged_instructions.contains("br"))

  let jmp_ind_disasm = "000000000001fb00 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   1fb00:\tff e0                \tjmp    *%rax\n" +
    "   1fb02:\tc3                   \tret\n"
  let jmp_ind_scan = @silverfire_ct.parse_objdump_disassembly(
    jmp_ind_disasm, "/tmp/x86_jmp_ind.exe", SYNTH_BIN_HEX,
  )
  assert_true(jmp_ind_scan.branch_leak_count > 0)
  assert_true(jmp_ind_scan.flagged_instructions.contains("jmp"))

  // 4. A2-08: `.cold` fragment with `cbz` in a strict symbol (including `fe9__secp__mul.cold`
  //    matched via trailing `>` and `fe9__secp__mul__small__ct.cold`) MUST be scanned as
  //    StrictBranchless and rejected!
  let cold_disasm = "000000000001fa00 <_M0FP29hoskinson22agentic__crypto__field14fe9__secp__mul>:\n" +
    "   1fa00:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1fa04:\td65f03c0 \tret\n" +
    "000000000002fa00 <_M0FP29hoskinson22agentic__crypto__field14fe9__secp__mul.cold>:\n" +
    "   2fa00:\tb4000040 \tcbz\tx0, 2fa08\n" +
    "   2fa04:\td65f03c0 \tret\n"
  let cold_scan = @silverfire_ct.parse_objdump_disassembly(
    cold_disasm, "/tmp/cold_strict.exe", SYNTH_BIN_HEX,
  )
  assert_eq(cold_scan.branchless_kernel_count, 2)
  assert_true(cold_scan.branch_leak_count > 0)
  assert_true(cold_scan.flagged_instructions.contains("cbz"))
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(cold_scan, "sha256:" + SYNTH_BIN_HEX)
    is Err(_),
  )

  // 5. A2-08: `fe9__secp__mul__small__ct` (bare and clone suffixes `.part.0`, `.lto_priv.0`)
  //    is NEVER excluded by `fe9__secp__mul__small` exact exclusion.
  let ct_clones = "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct.part.0>:\n" +
    "   1fb00:\t92401442 \tand\tx2, x2, #0x3f\n" +
    "   1fb04:\td65f03c0 \tret\n" +
    "000000000001fc00 <_M0FP29hoskinson22agentic__crypto__field21fe9__secp__mul__small.lto_priv.0>:\n" +
    "   1fc00:\tf101005f \tcmp\tx2, #0x40\n" +
    "   1fc04:\t54000088 \tb.hi\t1fc14\n" +
    "   1fc08:\td65f03c0 \tret\n"
  let ct_clones_scan = @silverfire_ct.parse_objdump_disassembly(
    ct_clones, "/tmp/ct_clones.exe", SYNTH_BIN_HEX,
  )
  assert_eq(ct_clones_scan.scanned_symbol_count, 1)
  assert_eq(ct_clones_scan.branchless_kernel_count, 1)
  assert_eq(ct_clones_scan.branch_leak_count, 0)
  assert_true(ct_clones_scan.resolution_errors.is_empty())
  assert_true(
    ct_clones_scan.inspected_symbols.contains(
      "_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct.part.0",
    ),
  )
  assert_true(
    ct_clones_scan.excluded_symbols.contains(
      "_M0FP29hoskinson22agentic__crypto__field21fe9__secp__mul__small.lto_priv.0",
    ),
  )

  // 6. A2-08: Unclassified `sg30__*` symbol absent from both policy lists fails closed
  let unclass_sg30 = "0000000000027000 <_M0FP29hoskinson22agentic__crypto__field17sg30__unknown__ct>:\n" +
    "   27000:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   27004:\td65f03c0 \tret\n"
  let unclass_scan = @silverfire_ct.parse_objdump_disassembly(
    unclass_sg30, "/tmp/unclass_sg30.exe", SYNTH_BIN_HEX,
  )
  assert_false(unclass_scan.resolution_errors.is_empty())
  assert_true(
    @silverfire_ct.verify_objdump_scan_gate(
      unclass_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "R1-18 / A2-04: PublicCountedLoop def-use provenance rejects secret cmp #0, CFG-join taint, memory/call-clobbered counters, and extra 3rd back-edge" {
  let sym_de = "000000000001edc0 <_M0FP29hoskinson22agentic__crypto__field20sg30__update__de__30.isra.0>:\n" +
    "   1edc0:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1edc4:\td65f03c0 \tret\n"
  let sym_fg = "000000000001ef00 <_M0FP29hoskinson22agentic__crypto__field24sg30__update__fg__30__ct>:\n" +
    "   1ef00:\t9b017c02 \tmul\tx2, x0, x1\n" +
    "   1ef04:\td65f03c0 \tret\n"
  let sym_norm = "000000000001ec04 <_M0FP29hoskinson22agentic__crypto__field19sg30__normalize__30.isra.0>:\n" +
    "   1ec04:\t8a010000 \tand\tx0, x0, x1\n" +
    "   1ec08:\td65f03c0 \tret\n"
  let helpers = sym_de + sym_fg + sym_norm

  // Positive control 1: x86_64 AT&T nested 20x30 public counted loops using callee-saved %r12d
  // across callq and %ecx inside the inner loop MUST PASS.
  let x86_clean_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t41 bc 14 00 00 00    \tmov    $0x14,%r12d\n" +
    "   26206:\tb9 1e 00 00 00       \tmov    $0x1e,%ecx\n" +
    "   2620b:\t83 e9 01             \tsub    $0x1,%ecx\n" +
    "   2620e:\t75 fb                \tjne    2620b\n" +
    "   26210:\te8 ab 8b ff ff       \tcallq  1edc0\n" +
    "   26215:\te8 e6 8c ff ff       \tcallq  1ef00\n" +
    "   2621a:\t41 83 ec 01          \tsub    $0x1,%r12d\n" +
    "   2621e:\t75 e6                \tjne    26206\n" +
    "   26220:\te8 df 89 ff ff       \tcallq  1ec04\n" +
    "   26225:\tc3                   \tretq\n"
  let x86_clean_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_clean_inv, "/tmp/sg30_x86_clean.exe", SYNTH_BIN_HEX,
  )
  assert_eq(x86_clean_scan.branch_leak_count, 0)
  assert_true(x86_clean_scan.resolution_errors.is_empty())
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      x86_clean_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Ok(_),
  )

  // Positive control 2: ARM64 count-up public induction (`mov #0`, `add #1`, `cmp #imm`, `b.lt`) MUST PASS.
  let arm_countup_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800019 \tmov\tw25, #0x0\n" +
    "   26204:\t52800003 \tmov\tw3, #0x0\n" +
    "   26208:\t11000463 \tadd\tw3, w3, #0x1\n" +
    "   2620c:\t7100787f \tcmp\tw3, #0x1e\n" +
    "   26210:\t54ffffcb \tb.lt\t26208\n" +
    "   26214:\t97fffec0 \tbl\t1edc0\n" +
    "   26218:\t11000739 \tadd\tw25, w25, #0x1\n" +
    "   2621c:\t7100533f \tcmp\tw25, #0x14\n" +
    "   26220:\t54ffff2b \tb.lt\t26204\n" +
    "   26224:\td65f03c0 \tret\n"
  let arm_countup_scan = @silverfire_ct.parse_objdump_disassembly(
    arm_countup_inv, "/tmp/sg30_arm_countup.exe", SYNTH_BIN_HEX,
  )
  assert_eq(arm_countup_scan.branch_leak_count, 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      arm_countup_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Ok(_),
  )

  // Negative control (a1): `cmp <secret_reg>, #0; b.ne <back>` MUST FAIL even with exact 2 backward branches!
  let secret_cmp_imm_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t7100001f \tcmp\tw0, #0x0\n" +
    "   26208:\t54ffffe1 \tb.ne\t26204\n" +
    "   2620c:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   26210:\t54ffffa1 \tb.ne\t26204\n" +
    "   26214:\td65f03c0 \tret\n"
  let secret_cmp_imm_scan = @silverfire_ct.parse_objdump_disassembly(
    secret_cmp_imm_inv, "/tmp/sg30_secret_cmp_imm.exe", SYNTH_BIN_HEX,
  )
  assert_true(secret_cmp_imm_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      secret_cmp_imm_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (a2): `subs <secret_reg>, <secret_reg>, #1; b.ne <back>` (never initialized by immediate mov) MUST FAIL!
  let secret_subs_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t71000400 \tsubs\tw0, w0, #0x1\n" +
    "   26208:\t54ffffe1 \tb.ne\t26204\n" +
    "   2620c:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   26210:\t54ffffa1 \tb.ne\t26204\n" +
    "   26214:\td65f03c0 \tret\n"
  let secret_subs_scan = @silverfire_ct.parse_objdump_disassembly(
    secret_subs_inv, "/tmp/sg30_secret_subs.exe", SYNTH_BIN_HEX,
  )
  assert_true(secret_subs_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      secret_subs_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (a3): counter initialized from memory load (`ldr w3, [x0]`) MUST FAIL!
  let mem_init_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\tb9400003 \tldr\tw3, [x0]\n" +
    "   26208:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   2620c:\t54ffffe1 \tb.ne\t26208\n" +
    "   26210:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   26214:\t54ffff81 \tb.ne\t26204\n" +
    "   26218:\td65f03c0 \tret\n"
  let mem_init_scan = @silverfire_ct.parse_objdump_disassembly(
    mem_init_inv, "/tmp/sg30_mem_init.exe", SYNTH_BIN_HEX,
  )
  assert_true(mem_init_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      mem_init_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (b1): register tainted on loop back-edge across CFG join (`add w3, w3, w0` after `subs`) MUST FAIL!
  let backedge_taint_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   2620c:\t0b000063 \tadd\tw3, w3, w0\n" +
    "   26210:\t54ffffc1 \tb.ne\t26208\n" +
    "   26214:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   26218:\t54ffff61 \tb.ne\t26204\n" +
    "   2621c:\td65f03c0 \tret\n"
  let backedge_taint_scan = @silverfire_ct.parse_objdump_disassembly(
    backedge_taint_inv, "/tmp/sg30_backedge_taint.exe", SYNTH_BIN_HEX,
  )
  assert_true(backedge_taint_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      backedge_taint_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (b2): register tainted across an unconditional/diamond CFG join MUST FAIL!
  let join_taint_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t14000002 \tb\t26210\n" +
    "   2620c:\tb9400003 \tldr\tw3, [x0]\n" +
    "   26210:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   26214:\t54ffffe1 \tb.ne\t26210\n" +
    "   26218:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   2621c:\t54ffff41 \tb.ne\t26204\n" +
    "   26220:\td65f03c0 \tret\n"
  let join_taint_scan = @silverfire_ct.parse_objdump_disassembly(
    join_taint_inv, "/tmp/sg30_join_taint.exe", SYNTH_BIN_HEX,
  )
  assert_true(join_taint_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      join_taint_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (b3): flags carried across a CFG join (branch target label) MUST FAIL!
  let flags_join_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   2620c:\td503201f \tnop\n" +
    "   26210:\t54ffffe1 \tb.ne\t2620c\n" +
    "   26214:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   26218:\t54ffff61 \tb.ne\t26204\n" +
    "   2621c:\td65f03c0 \tret\n"
  let flags_join_scan = @silverfire_ct.parse_objdump_disassembly(
    flags_join_inv, "/tmp/sg30_flags_join.exe", SYNTH_BIN_HEX,
  )
  assert_true(flags_join_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      flags_join_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (b4): caller-saved induction counter `w5` clobbered by `bl` inside outer loop MUST FAIL!
  let call_clobber_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800285 \tmov\tw5, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   2620c:\t54ffffe1 \tb.ne\t26208\n" +
    "   26210:\t97fffec0 \tbl\t1edc0\n" +
    "   26214:\t710004a5 \tsubs\tw5, w5, #0x1\n" +
    "   26218:\t54ffff61 \tb.ne\t26204\n" +
    "   2621c:\td65f03c0 \tret\n"
  let call_clobber_scan = @silverfire_ct.parse_objdump_disassembly(
    call_clobber_inv, "/tmp/sg30_call_clobber.exe", SYNTH_BIN_HEX,
  )
  assert_true(call_clobber_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      call_clobber_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (c): extra 3rd backward counted-loop branch (even cleanly initialized) MUST FAIL!
  let three_back_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   2620c:\t54ffffe1 \tb.ne\t26208\n" +
    "   26210:\t52800144 \tmov\tw4, #0x0a\n" +
    "   26214:\t71000484 \tsubs\tw4, w4, #0x1\n" +
    "   26218:\t54ffffe1 \tb.ne\t26214\n" +
    "   2621c:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   26220:\t54ffff21 \tb.ne\t26204\n" +
    "   26224:\td65f03c0 \tret\n"
  let three_back_scan = @silverfire_ct.parse_objdump_disassembly(
    three_back_inv, "/tmp/sg30_three_back.exe", SYNTH_BIN_HEX,
  )
  assert_true(three_back_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      three_back_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (d): backward branch targeting outside symbol start MUST FAIL!
  let outside_back_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t528003c3 \tmov\tw3, #0x1e\n" +
    "   26208:\t71000463 \tsubs\tw3, w3, #0x1\n" +
    "   2620c:\t54ffffe1 \tb.ne\t1edc0\n" +
    "   26210:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   26214:\t54ffff81 \tb.ne\t26204\n" +
    "   26218:\td65f03c0 \tret\n"
  let outside_back_scan = @silverfire_ct.parse_objdump_disassembly(
    outside_back_inv, "/tmp/sg30_outside_back.exe", SYNTH_BIN_HEX,
  )
  assert_true(outside_back_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      outside_back_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (e1, R1-18): x86 `dec %rcx; jb .loop` MUST FAIL!
  // On x86, `dec`/`inc` preserve `CF` without defining it from the induction counter,
  // so `jb` reads a potentially secret-tainted carry flag!
  let x86_dec_jb_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t41 bc 14 00 00 00    \tmov    $0x14,%r12d\n" +
    "   26206:\t48 c7 c1 1e 00 00 00 \tmov    $0x1e,%rcx\n" +
    "   2620d:\t48 39 f7             \tcmp    %rsi,%rdi\n" +
    "   26210:\t48 ff c9             \tdec    %rcx\n" +
    "   26213:\t72 f8                \tjb     2620d\n" +
    "   26215:\te8 a6 8b ff ff       \tcallq  1edc0\n" +
    "   2621a:\t41 83 ec 01          \tsub    $0x1,%r12d\n" +
    "   2621e:\t75 e6                \tjne    26206\n" +
    "   26220:\tc3                   \tretq\n"
  let x86_dec_jb_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_dec_jb_inv, "/tmp/sg30_x86_dec_jb.exe", SYNTH_BIN_HEX,
  )
  assert_true(x86_dec_jb_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      x86_dec_jb_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (e2, R1-18): x86 `inc %rcx; jb .loop` (even after an earlier
  // public `cmp $0x1e, %rcx`) MUST ALSO FAIL because `inc` invalidates CF provenance!
  let x86_inc_jb_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t41 bc 14 00 00 00    \tmov    $0x14,%r12d\n" +
    "   26206:\t48 c7 c1 00 00 00 00 \tmov    $0x0,%rcx\n" +
    "   2620d:\t48 83 f9 1e          \tcmp    $0x1e,%rcx\n" +
    "   26211:\t48 ff c1             \tinc    %rcx\n" +
    "   26214:\t72 f7                \tjb     2620d\n" +
    "   26216:\te8 a5 8b ff ff       \tcallq  1edc0\n" +
    "   2621b:\t41 83 ec 01          \tsub    $0x1,%r12d\n" +
    "   2621f:\t75 e5                \tjne    26206\n" +
    "   26221:\tc3                   \tretq\n"
  let x86_inc_jb_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_inc_jb_inv, "/tmp/sg30_x86_inc_jb.exe", SYNTH_BIN_HEX,
  )
  assert_true(x86_inc_jb_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      x86_inc_jb_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Positive control (e3, R1-18): x86 `dec %rcx; jne .loop` (reads ZF defined by `dec`)
  // and `inc %r12; cmp $0x14, %r12; jb .outer` (reads CF freshly defined by `cmp`) MUST PASS!
  let x86_dec_jne_cmp_jb_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t49 c7 c4 00 00 00 00 \tmov    $0x0,%r12\n" +
    "   26207:\t48 c7 c1 1e 00 00 00 \tmov    $0x1e,%rcx\n" +
    "   2620e:\t48 ff c9             \tdec    %rcx\n" +
    "   26211:\t75 fb                \tjne    2620e\n" +
    "   26213:\te8 a8 8b ff ff       \tcallq  1edc0\n" +
    "   26218:\t49 ff c4             \tinc    %r12\n" +
    "   2621b:\t49 83 fc 14          \tcmp    $0x14,%r12\n" +
    "   2621f:\t72 e6                \tjb     26207\n" +
    "   26221:\tc3                   \tretq\n"
  let x86_dec_jne_cmp_jb_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_dec_jne_cmp_jb_inv, "/tmp/sg30_x86_dec_jne_cmp_jb.exe", SYNTH_BIN_HEX,
  )
  assert_eq(x86_dec_jne_cmp_jb_scan.branch_leak_count, 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      x86_dec_jne_cmp_jb_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Ok(_),
  )

  // Negative control (f1, Opus R3-A2 H1): ARM64 `ldpsw x8, x9, [x0]` loads secret into
  // second destination `x9` — MUST taint `arm:r9` and FAIL!
  let arm_ldpsw_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t52800299 \tmov\tw25, #0x14\n" +
    "   26204:\t528003c9 \tmov\tw9, #0x1e\n" +
    "   26208:\t69402408 \tldpsw\tx8, x9, [x0]\n" +
    "   2620c:\t71000529 \tsubs\tw9, w9, #0x1\n" +
    "   26210:\t54ffffe1 \tb.ne\t2620c\n" +
    "   26214:\t97ffe32b \tbl\t1edc0\n" +
    "   26218:\t71000739 \tsubs\tw25, w25, #0x1\n" +
    "   2621c:\t54ffff41 \tb.ne\t26204\n" +
    "   26220:\td65f03c0 \tret\n"
  let arm_ldpsw_scan = @silverfire_ct.parse_objdump_disassembly(
    arm_ldpsw_inv, "/tmp/sg30_arm_ldpsw.exe", SYNTH_BIN_HEX,
  )
  assert_true(arm_ldpsw_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      arm_ldpsw_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (f2, Opus R3-A2 H1): x86_64 `mulx %rcx, %r10, %r11` writes BOTH
  // `%r10` and `%r11` — MUST taint `%r10` and FAIL!
  let x86_mulx_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t41 bc 14 00 00 00    \tmov    $0x14,%r12d\n" +
    "   26206:\t41 ba 05 00 00 00    \tmov    $0x5,%r10d\n" +
    "   2620c:\tc4 62 ab f6 d9       \tmulx   %rcx,%r10,%r11\n" +
    "   26211:\t41 ff ca             \tdec    %r10d\n" +
    "   26214:\t75 fb                \tjne    26211\n" +
    "   26216:\te8 a5 8b ff ff       \tcallq  1edc0\n" +
    "   2621b:\t41 83 ec 01          \tsub    $0x1,%r12d\n" +
    "   2621f:\t75 e5                \tjne    26206\n" +
    "   26221:\tc3                   \tretq\n"
  let x86_mulx_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_mulx_inv, "/tmp/sg30_x86_mulx.exe", SYNTH_BIN_HEX,
  )
  assert_true(x86_mulx_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      x86_mulx_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (f3, Opus R3-A2 H2): x86_64 8-bit `mov $0x5, %al` leaves secret
  // upper bits of `%eax`/`%rax` intact — MUST NOT initialize `x86:ax` as public!
  let x86_mov_al_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t41 bc 14 00 00 00    \tmov    $0x14,%r12d\n" +
    "   26206:\tb0 05                \tmov    $0x5,%al\n" +
    "   26208:\tff c8                \tdec    %eax\n" +
    "   2620a:\t75 fc                \tjne    26208\n" +
    "   2620c:\te8 af 8b ff ff       \tcallq  1edc0\n" +
    "   26211:\t41 83 ec 01          \tsub    $0x1,%r12d\n" +
    "   26215:\t75 ef                \tjne    26206\n" +
    "   26217:\tc3                   \tretq\n"
  let x86_mov_al_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_mov_al_inv, "/tmp/sg30_x86_mov_al.exe", SYNTH_BIN_HEX,
  )
  assert_true(x86_mov_al_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      x86_mov_al_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )

  // Negative control (f4, Opus R3-A2 H2): x86_64 8-bit `xor %al, %al` MUST ALSO taint!
  let x86_xor_al_inv = helpers +
    "0000000000026200 <_M0FP29hoskinson22agentic__crypto__field22sg30__invert__ct__core>:\n" +
    "   26200:\t41 bc 14 00 00 00    \tmov    $0x14,%r12d\n" +
    "   26206:\t30 c0                \txor    %al,%al\n" +
    "   26208:\tff c0                \tinc    %eax\n" +
    "   2620a:\t83 f8 1e             \tcmp    $0x1e,%eax\n" +
    "   2620d:\t72 f9                \tjb     26208\n" +
    "   2620f:\te8 ac 8b ff ff       \tcallq  1edc0\n" +
    "   26214:\t41 83 ec 01          \tsub    $0x1,%r12d\n" +
    "   26218:\t75 ec                \tjne    26206\n" +
    "   2621a:\tc3                   \tretq\n"
  let x86_xor_al_scan = @silverfire_ct.parse_objdump_disassembly(
    x86_xor_al_inv, "/tmp/sg30_x86_xor_al.exe", SYNTH_BIN_HEX,
  )
  assert_true(x86_xor_al_scan.branch_leak_count > 0)
  assert_true(
    @silverfire_ct.verify_safegcd30_objdump_scan_gate(
      x86_xor_al_scan,
      "sha256:" + SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "A2-08: indirect call opcodes (blr/blra*/call*), x86 prefixes (notrack/bnd), and non-AT&T Intel syntax rejected fail-closed" {
  // 1. ARM64 indirect calls: blr, blraa, blrab, blraaz, blrabz
  let arm_icalls : Array[(String, String)] = [
    ("blr", "   1fb00:\td63f0000 \tblr\tx0\n"),
    ("blraa", "   1fb00:\td73f0801 \tblraa\tx0, x1\n"),
    ("blrab", "   1fb00:\td73f0c01 \tblrab\tx0, x1\n"),
    ("blraaz", "   1fb00:\td63f081f \tblraaz\tx0\n"),
    ("blrabz", "   1fb00:\td63f0c1f \tblrabz\tx0\n"),
  ]
  for pair in arm_icalls {
    let (op_name, insn_line) = pair
    let d = "000000000001fb00 <_M0FP29hoskinson22agentic__crypto__field25fe9__secp__mul__small__ct>:\n" +
      insn_line +
      "   1fb04:\td65f03c0 \tret\n"
    let s = @silverfire_ct.parse_objdump_disassembly(
      d, "/tmp/a208_" + op_name + ".exe", SYNTH_BIN_HEX,
    )
    assert_true(s.branch_leak_count > 0)
    assert_true(s.flagged_instructions.contains(op_name))
    assert_true(
      @silverfire_ct.verify_objdump_scan_gate(s, "sha256:" + SYNTH_BIN_HEX)
      is Err(_),
    )
  }

  // 2. x86_64 AT&T indirect calls: call *%rax, callq *(%rdi)
  let x86_icalls : Array[(String, String)] = [
    ("call", "   1fb00:\tff d0                \tcall   *%rax\n"),
    ("callq", "   1fb00:\tff 17                \tcallq  *(%rdi)\n"),
  ]
  for pair in x86_icalls {
    let (op_name, insn_line) = pair
    let d = "000000000001fb00 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
      insn_line +
      "   1fb02:\tc3                   \tret\n"
    let s = @silverfire_ct.parse_objdump_disassembly(
      d, "/tmp/a208_" + op_name + ".exe", SYNTH_BIN_HEX,
    )
    assert_true(s.branch_leak_count > 0)
    assert_true(s.flagged_instructions.contains(op_name))
    assert_true(
      @silverfire_ct.verify_objdump_scan_gate(s, "sha256:" + SYNTH_BIN_HEX)
      is Err(_),
    )
  }

  // 3. x86_64 prefixed forms: notrack jmp *%rax, bnd jmp *%rax, notrack callq *%rax, bnd notrack call *%rax, bnd jne
  let x86_prefixed : Array[(String, String)] = [
    ("jmp", "   1fb00:\t3e ff e0             \tnotrack jmp    *%rax\n"),
    ("jmp", "   1fb00:\tf2 ff e0             \tbnd jmp    *%rax\n"),
    ("callq", "   1fb00:\t3e ff d0             \tnotrack callq  *%rax\n"),
    ("call", "   1fb00:\tf2 3e ff d0          \tbnd notrack call *%rax\n"),
    ("jne", "   1fb00:\tf2 75 04             \tbnd jne    1fb06\n"),
  ]
  for pair in x86_prefixed {
    let (expected_op, insn_line) = pair
    let d = "000000000001fb00 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
      insn_line +
      "   1fb06:\tc3                   \tret\n"
    let s = @silverfire_ct.parse_objdump_disassembly(
      d, "/tmp/a208_pfx.exe", SYNTH_BIN_HEX,
    )
    assert_true(s.branch_leak_count > 0)
    assert_true(s.flagged_instructions.contains(expected_op))
    assert_true(
      @silverfire_ct.verify_objdump_scan_gate(s, "sha256:" + SYNTH_BIN_HEX)
      is Err(_),
    )
  }

  // 4. Non-AT&T Intel-syntax x86 disassembly MUST FAIL CLOSED (jmp rax, notrack jmp rax,
  //    call rdx, jmp QWORD PTR [rax], mov rax, rdi)
  let intel_cases : Array[String] = [
    "   1fb00:\tff e0                \tjmp    rax\n",
    "   1fb00:\t3e ff e0             \tnotrack jmp rax\n",
    "   1fb00:\tff d2                \tcall   rdx\n",
    "   1fb00:\tff 20                \tjmp    QWORD PTR [rax]\n",
    "   1fb00:\t48 89 f8             \tmov    rax, rdi\n",
  ]
  for insn_line in intel_cases {
    let d = "000000000001fb00 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
      insn_line +
      "   1fb04:\tc3                   \tret\n"
    let s = @silverfire_ct.parse_objdump_disassembly(
      d, "/tmp/a208_intel.exe", SYNTH_BIN_HEX,
    )
    assert_true(s.branch_leak_count > 0)
    assert_false(s.resolution_errors.is_empty())
    assert_true(
      @silverfire_ct.verify_objdump_scan_gate(s, "sha256:" + SYNTH_BIN_HEX)
      is Err(_),
    )
  }
}
