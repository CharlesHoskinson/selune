///|
fn random_heap_u256(rng : @sfct.SplitMix64) -> @core.U256 {
  @native_runner.heap_u256(
    rng.next_u64(),
    rng.next_u64(),
    rng.next_u64(),
    rng.next_u64(),
  )
}

///|
fn live_audit_metadata(primitive_id : String) -> @sfct.CtAuditMetadata {
  {
    tuple: {
      primitive_id,
      suite: @crypto_types.CryptoSuite::Sha256,
      target: @crypto_types.TargetArch::Native,
      source_digest: "silverfire_ct.v0.3.0.crypto_core_sample",
      build_flags: [ "--target", "native" ],
      toolchain_version: "moonbit-1.0-rc1",
      binary_digest: "silverfire_ct.native_runner.live_test",
    },
    leakage_model: @core.LeakageModel::BranchMemoryAndOperandTiming,
    branch_tool_name: "silverfire-branch-free-audit",
    branch_leak_count: 0,
    branch_notes: "ct_select_u256, ct_eq_u256, ct_lookup_u256 use branchless bitmask arithmetic only",
    checked_instructions: [ "cbz", "cbnz", "csel", "and", "eor", "orr" ],
    flagged_instructions: [],
    tool_limitations: [
      "Live single-host aarch64/native dudect verification; non-native targets (wasm, wasm-gc, js) are explicitly unsupported.",
      "PSTATE.DIT is probed honestly without mutation; pure-MoonBit managed memory zeroization remains unsupported.",
    ],
  }
}

///|
test "live_native_dudect_suite_on_crypto_core_primitives_admitted" {
  let rng = @sfct.SplitMix64::new(0x5346_2026_CAFE_F00DUL)
  let pool_len = 64

  // Shared heap-allocated operands so timing measures ONLY secret-value dependence
  // in the CT primitive, with zero heap-pointer cache-set layout asymmetry.
  let op_a = random_heap_u256(rng)
  let op_b = random_heap_u256(rng)

  // Workload 1: @core.ct_select_u256 (class 0: Choice bit 0 vs class 1: Choice bit 1)
  let sel_p0 = FixedArray::make(pool_len, 0UL)
  let sel_p1 = FixedArray::make(pool_len, 1UL)
  for i = 0; i < pool_len; i = i + 1 {
    sel_p0[i] = @native_runner.black_box_u64(0UL)
    sel_p1[i] = @native_runner.black_box_u64(1UL)
  }
  let w_select = @native_runner.CtRunnerWorkload::from_shared_pool(
    "ct_select_u256",
    "@core.ct_select_u256 secret Choice::false vs Choice::true",
    sel_p0,
    sel_p1,
    fn(bit : UInt64) -> UInt64 {
      let ch = @core.Choice::from_bit(bit)
      let r = @core.ct_select_u256(ch, op_a, op_b)
      r.l0 ^ r.l1 ^ r.l2 ^ r.l3
    },
    inner_reps=128,
  )

  // Workload 2: @core.ct_eq_u256 (class 0: zero diff mask -> equal vs class 1: non-zero MSB/LSB diff -> unequal)
  let eq_p0 = FixedArray::make(pool_len, 0UL)
  let eq_p1 = FixedArray::make(pool_len, 1UL)
  for i = 0; i < pool_len; i = i + 1 {
    eq_p0[i] = @native_runner.black_box_u64(0UL)
    eq_p1[i] = if (i & 1) == 0 {
      @native_runner.black_box_u64(1UL)
    } else {
      @native_runner.black_box_u64(0x8000_0000_0000_0000UL)
    }
  }
  let w_eq = @native_runner.CtRunnerWorkload::from_shared_pool(
    "ct_eq_u256",
    "@core.ct_eq_u256 equal pairs vs MSB/LSB-mismatched pairs",
    eq_p0,
    eq_p1,
    fn(diff_mask : UInt64) -> UInt64 {
      let rhs = @core.U256::from_limbs(
        op_a.l0 ^ diff_mask,
        op_a.l1,
        op_a.l2,
        op_a.l3 ^ (diff_mask >> 63),
      )
      @core.ct_eq_u256(op_a, rhs).to_u64()
    },
    inner_reps=128,
  )

  // Workload 3: @core.ct_lookup_u256 (index 0 vs random 1..15 over 16-entry U256 table)
  let table = FixedArray::make(16, @native_runner.heap_u256(0UL, 0UL, 0UL, 0UL))
  for j = 0; j < 16; j = j + 1 {
    table[j] = random_heap_u256(rng)
  }
  let lut_p0 = FixedArray::make(pool_len, 0U)
  let lut_p1 = FixedArray::make(pool_len, 15U)
  for i = 0; i < pool_len; i = i + 1 {
    lut_p0[i] = @native_runner.black_box_u64(0UL).to_uint()
    lut_p1[i] = (1 + (i % 15)).reinterpret_as_uint()
  }
  let w_lookup = @native_runner.CtRunnerWorkload::from_shared_pool(
    "ct_lookup_u256",
    "@core.ct_lookup_u256 index 0 vs indices 1..15 over 16-entry U256 table",
    lut_p0,
    lut_p1,
    fn(idx : UInt) -> UInt64 {
      let v = @core.ct_lookup_u256(table, idx)
      v.l0 ^ v.l1 ^ v.l2 ^ v.l3
    },
    inner_reps=32,
  )

  let cfg : @sfct.CtBatchConfig = {
    ..@sfct.CtBatchConfig::default(),
    samples_per_class: 6000,
    warmup_iters: 512,
    inner_reps: 128,
  }
  let report = @native_runner.run_dudect_suite(
    cfg,
    live_audit_metadata("crypto_core.{ct_select_u256,ct_eq_u256,ct_lookup_u256}"),
    [ w_select, w_eq, w_lookup ],
  )

  println(
    "SILVERFIRE_CT_LIVE host=" +
    report.hardware.hostname +
    " arch=" +
    report.hardware.arch +
    " timer=" +
    report.hardware.timer_source +
    " freq=" +
    report.hardware.timer_freq_hz.to_string() +
    " dit_hwcap=" +
    report.hardware.hwcap_dit.to_string() +
    " dit_pstate=" +
    report.hardware.pstate_dit.to_string() +
    " cpu=" +
    report.hardware.pinned_cpu.to_string(),
  )
  println(
    "SILVERFIRE_CT_STAT clean_baseline t=" +
    @sfct.format_milli_i64(report.clean_baseline.stats.t_milli) +
    " m0=" +
    report.clean_baseline.stats.mean0.to_int().to_string() +
    " m1=" +
    report.clean_baseline.stats.mean1.to_int().to_string() +
    " s0=" +
    report.clean_baseline.stats.stddev0.to_int().to_string() +
    " s1=" +
    report.clean_baseline.stats.stddev1.to_int().to_string() +
    " cropped=" +
    report.clean_baseline.stats.cropped_samples.to_string(),
  )
  println(
    "SILVERFIRE_CT_STAT leaky_control |t|_floor=" +
    @sfct.format_milli_i64(report.leaky_control.stats.abs_t_milli_floor) +
    " m0=" +
    report.leaky_control.stats.mean0.to_int().to_string() +
    " m1=" +
    report.leaky_control.stats.mean1.to_int().to_string() +
    " cropped=" +
    report.leaky_control.stats.cropped_samples.to_string(),
  )
  for w in report.workloads {
    println(
      "SILVERFIRE_CT_STAT " +
      w.spec.name +
      " t=" +
      @sfct.format_milli_i64(w.stats.t_milli) +
      " m0=" +
      w.stats.mean0.to_int().to_string() +
      " m1=" +
      w.stats.mean1.to_int().to_string() +
      " s0=" +
      w.stats.stddev0.to_int().to_string() +
      " s1=" +
      w.stats.stddev1.to_int().to_string() +
      " cropped=" +
      w.stats.cropped_samples.to_string() +
      " passed=" +
      w.passed.to_string(),
    )
  }

  assert_true(report.clean_baseline.passed)
  assert_true(report.clean_baseline.stats.abs_t_milli < 4500L)
  assert_true(report.leaky_control.passed)
  assert_true(report.leaky_control.stats.abs_t_milli_floor >= 10000L)
  assert_eq(report.workloads.length(), 3)
  for w in report.workloads {
    assert_true(w.passed)
    assert_true(w.stats.abs_t_milli < 4500L)
    assert_true(w.stats.cropped_samples >= 10000L)
  }
  assert_true(report.verdict.is_admitted())
  assert_eq(
    report.receipt.evidence_tier,
    @core.ConstantTimeEvidenceTier::TargetVerified,
  )

  let json = @native_runner.suite_report_to_json(report)
  assert_true(json.contains("\"verdict\":\"Admitted\""))
  assert_true(json.contains("\"ct_select_u256\""))
  assert_true(json.contains("\"ct_eq_u256\""))
  assert_true(json.contains("\"ct_lookup_u256\""))
}

///|
test "live_native_dudect_suite_rejects_leaky_candidate_fail_closed" {
  let pool0 = FixedArray::make(64, 1)
  let pool1 = FixedArray::make(64, 40)
  let w_leaky = @native_runner.CtRunnerWorkload::from_shared_pool(
    "deliberate_leaky_candidate",
    "Secret-dependent loop candidate MUST be rejected by gate",
    pool0,
    pool1,
    fn(iters : Int) -> UInt64 {
      let mut acc = 0xDEAD_BEEF_CAFE_BABEUL
      for i = 0; i < iters; i = i + 1 {
        acc = (acc ^ (acc >> 11)) * 0x94D0_49BB_1331_11EBUL + i.to_uint64()
      }
      acc
    },
    inner_reps=16,
  )
  let cfg : @sfct.CtBatchConfig = {
    ..@sfct.CtBatchConfig::default(),
    samples_per_class: 6000,
    warmup_iters: 256,
    inner_reps: 32,
  }
  let report = @native_runner.run_dudect_suite(
    cfg,
    live_audit_metadata("deliberate_leaky_candidate"),
    [ w_leaky ],
  )
  println(
    "SILVERFIRE_CT_NEG_CONTROL deliberate_leaky |t|=" +
    @sfct.format_milli_i64(report.workloads[0].stats.abs_t_milli) +
    " admitted=" +
    report.verdict.is_admitted().to_string(),
  )
  assert_false(report.workloads[0].passed)
  assert_true(report.workloads[0].stats.abs_t_milli_floor >= 10000L)
  assert_false(report.verdict.is_admitted())
  assert_eq(
    report.receipt.evidence_tier,
    @core.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
  let json = @native_runner.suite_report_to_json(report)
  assert_true(json.contains("\"verdict\":\"Rejected\""))
}
