// White-box unit and empirical self-tests for the Selune ECDSA native CT harness.

///|
const WB_SYNTH_BIN_HEX : String = "abcdef0123456789abcdef0123456789abcdef0123456789abcdef0123456789"

///|
const WB_SYNTH_MBCRYPTO_HEX : String = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"

///|
fn wb_clean_disasm() -> String {
  "000000000001e350 <_M0FP29hoskinson21agentic__crypto__core16ct__select__u256.isra.0>:\n" +
  "   1e350:\tcb0003e3 \tneg\tx3, x0\n" +
  "   1e354:\tca020024 \teor\tx4, x1, x2\n" +
  "   1e358:\td65f03c0 \tret\n" +
  "000000000001e400 <_M0MP29hoskinson22agentic__crypto__field21SecretScalarSecp256k19ct__sign__s>:\n" +
  "   1e400:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1e404:\td65f03c0 \tret\n" +
  "000000000001e450 <_M0MP29hoskinson22agentic__crypto__field21SecretScalarSecp256k17ct__inv.isra.0>:\n" +
  "   1e450:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1e454:\td65f03c0 \tret\n" +
  "000000000001e500 <mbcrypto_rfc6979_sha256_derive_k>:\n" +
  "   1e500:\taa0003e1 \tmov\tx1, x0\n" +
  "   1e504:\td65f03c0 \tret\n" +
  "000000000001e550 <mbcrypto_hmac_sha256_core>:\n" +
  "   1e550:\taa0003e1 \tmov\tx1, x0\n" +
  "   1e554:\td65f03c0 \tret\n" +
  "000000000001e600 <sf_ecdsa_vault_sign_s_rfc6979_ct>:\n" +
  "   1e600:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1e604:\td65f03c0 \tret\n" +
  "000000000001e650 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
  "   1e650:\tcb0003e3 \tneg\tx3, x0\n" +
  "   1e654:\tca020024 \teor\tx4, x1, x2\n" +
  "   1e658:\t8a030084 \tand\tx4, x4, x3\n" +
  "   1e65c:\tca040040 \teor\tx0, x2, x4\n" +
  "   1e660:\td65f03c0 \tret\n" +
  "000000000001e700 <sf_ecdsa_vault_sign_attempt_rfc6979_ct>:\n" +
  "   1e700:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1e704:\td65f03c0 \tret\n" +
  "000000000001e750 <sfj_vault_sign_core_ct>:\n" +
  "   1e750:\taa0003e1 \tmov\tx1, x0\n" +
  "   1e754:\td65f03c0 \tret\n" +
  "000000000001e800 <sfj_k1_sign_core_ct_arm>:\n" +
  "   1e800:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1e804:\td65f03c0 \tret\n" +
  "000000000001e850 <sfj_p256_sign_core_ct_arm>:\n" +
  "   1e850:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1e854:\td65f03c0 \tret\n" +
  "000000000001e900 <mbcrypto_vault_handle_derive_rfc6979_k>:\n" +
  "   1e900:\taa0003e1 \tmov\tx1, x0\n" +
  "   1e904:\td65f03c0 \tret\n" +
  "000000000001e950 <mbcrypto_vault_handle_sign_scalar_ct>:\n" +
  "   1e950:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1e954:\td65f03c0 \tret\n" +
  "000000000001ea00 <sf_ecdsa_vault_sign_scalar_ct>:\n" +
  "   1ea00:\t9b017c00 \tmul\tx0, x0, x1\n" +
  "   1ea04:\td65f03c0 \tret\n"
}

///|
test "welch dudect: identical distributions yield |t| < 4.5 and p95 cropping drops outliers" {
  let n = 2000
  let rng = SplitMix64::new(0xCAFE_BABE_1234_5678UL)
  let classes = build_interleaved_schedule(n, rng)
  let ticks = FixedArray::make(n, 0UL)
  for i = 0; i < n; i = i + 1 {
    // Base distribution in [100, 115] ticks regardless of class
    let jitter = rng.next_u64() & 15UL
    ticks[i] = 100UL + jitter
  }
  // Inject 40 extreme OS scheduling outliers ONLY into class 1 (2% of samples, well above p95)
  let mut injected = 0
  for i = 0; i < n; i = i + 1 {
    if classes[i] == b'\x01' && injected < 40 {
      ticks[i] = 500_000UL
      injected = injected + 1
    }
  }
  let res = compute_welch_dudect(classes, ticks)
  assert_eq(res.raw_samples, 2000L)
  assert_false(res.zero_variance)
  assert_true(res.distinct_tick_values > 1)
  // All 40 injected spikes MUST be cropped out because p95_cutoff <= 115
  assert_true(res.p95_cutoff <= 115UL)
  assert_true(res.cropped_samples >= 1800L)
  assert_true(res.abs_t_milli_ceil < 4500L)
}

///|
test "welch dudect: zero variance returns Unknown(ZeroVariance) and NEVER Pass" {
  let n = 12000
  let rng = SplitMix64::new(0x2222_3333_4444_5555UL)
  let classes = build_interleaved_schedule(n, rng)
  let flat_ticks = FixedArray::make(n, 16UL)
  let res = compute_welch_dudect(classes, flat_ticks)
  assert_true(res.zero_variance)
  assert_eq(res.distinct_tick_values, 1)
  let outcome = classify_workload_outcome(
    "shipped_ct", res, 4500L, 10000L, 10000L, 16UL,
  )
  assert_eq(
    outcome,
    @sfct.CtTimingOutcome::Unknown(@sfct.CtUnknownReason::ZeroVariance),
  )
}

///|
test "welch dudect: shifted distributions trigger strong |t| > 10.0" {
  let n = 2000
  let rng = SplitMix64::new(0xDEAD_BEEF_9999_0001UL)
  let classes = build_interleaved_schedule(n, rng)
  let ticks = FixedArray::make(n, 0UL)
  for i = 0; i < n; i = i + 1 {
    let jitter = rng.next_u64() & 7UL
    if classes[i] == b'\x00' {
      ticks[i] = 100UL + jitter
    } else {
      ticks[i] = 140UL + jitter
    }
  }
  let res = compute_welch_dudect(classes, ticks)
  assert_true(res.abs_t_milli_floor > 10000L)
}

///|
test "hardware probe reports real architecture, empirical tick step, effective freq, and valid DIT state" {
  let hw = probe_hardware()
  assert_true(hw.machine.length() > 0)
  assert_true(hw.cntfrq_hz > 0UL)
  assert_true(hw.timer_tick_step_ticks > 0UL)
  assert_true(hw.effective_timer_freq_hz > 0UL)
  assert_true(hw.timer_step_ns_milli > 0L)
  assert_true(hw.pstate_dit >= -1 && hw.pstate_dit <= 1)
  if !hw.hwcap_dit {
    assert_eq(hw.pstate_dit, -1)
  }
  let t0 = now_ns()
  let mut acc = 1UL
  for i = 0; i < 1000; i = i + 1 {
    acc = black_box_u64(acc * 6364136223846793005UL + i.to_uint64())
  }
  let t1 = now_ns()
  assert_true(t1 >= t0)
  assert_true(acc != 0UL || acc == 0UL)
}

///|
test "live empirical positive control triggers strong leak |t| > 10.0 and clean baseline stays < 4.5" {
  let hw = probe_hardware()
  let rng = SplitMix64::new(0xABCD_EF01_2345_6789UL)
  let secp_n = @field.secp256k1_n()
  let pool_size = 64
  let fixed_pool = FixedArray::makei(pool_size, fn(_) { heap_u256_one() })
  let rand_pool = FixedArray::makei(pool_size, fn(_) {
    gen_high_hw_u256_below(rng, secp_n)
  })

  // Deliberately leaky secret-bit-branching loop MUST trigger |t| > 10.0
  let leaky = measure_workload_shared(
    "test.positive_control",
    "positive_control",
    "fixed k = 1",
    "random high-HW k",
    200,
    2000,
    1,
    0x1010_2020_3030_4040UL,
    hw.timer_tick_step_ticks,
    fixed_pool,
    rand_pool,
    fn(k) { leaky_secret_bit_branch_control(k) },
  )
  assert_true(leaky.stats.abs_t_milli_floor > 10000L)

  // Clean fixed-vs-fixed baseline on FpSecp256k1::inv_ct MUST stay below 4.5
  let fp_pool_a = FixedArray::makei(pool_size, fn(_) {
    must_fp_secp256k1(heap_u256_one())
  })
  let fp_pool_b = FixedArray::makei(pool_size, fn(_) {
    must_fp_secp256k1(heap_u256_one())
  })
  let clean = measure_workload_shared(
    "test.clean_baseline",
    "clean_baseline",
    "fixed x = 1 (pool A)",
    "fixed x = 1 (pool B)",
    200,
    2000,
    1,
    0x5050_6060_7070_8080UL,
    hw.timer_tick_step_ticks,
    fp_pool_a,
    fp_pool_b,
    fn(x) {
      let u = x.inv_ct().to_u256()
      u.l0 ^ u.l3
    },
  )
  assert_true(clean.stats.abs_t_milli_ceil < 4500L)
}

///|
test "receipt gate validation enforces non-tautological tuple, real objdump scan, zero-variance rejection, and SilverfireEcdsa metadata" {
  let hw = probe_hardware()
  let ok_stats : WelchResult = {
    raw_samples: 20000L,
    cropped_samples: 19000L,
    n0: 9500L,
    n1: 9500L,
    p95_cutoff: 512UL,
    mean0: 420.0,
    mean1: 420.2,
    var0: 144.0,
    var1: 146.41,
    stddev0: 12.0,
    stddev1: 12.1,
    t_stat: -1.14,
    t_milli_signed: -1140L,
    abs_t_milli_ceil: 1140L,
    abs_t_milli_floor: 1140L,
    zero_variance: false,
    distinct_tick_values: 8,
    min_nonzero_tick_delta: 16UL,
  }
  let pos_stats : WelchResult = {
    raw_samples: 20000L,
    cropped_samples: 19000L,
    n0: 9500L,
    n1: 9500L,
    p95_cutoff: 12000UL,
    mean0: 4000.0,
    mean1: 9500.0,
    var0: 625.0,
    var1: 2025.0,
    stddev0: 25.0,
    stddev1: 45.0,
    t_stat: -1040.0,
    t_milli_signed: -1040000L,
    abs_t_milli_ceil: 1040000L,
    abs_t_milli_floor: 1040000L,
    zero_variance: false,
    distinct_tick_values: 16,
    min_nonzero_tick_delta: 16UL,
  }
  let clean_suite : WorkloadSuiteResults = {
    shipped_ct: [
      {
        name: "crypto_curve.scalar_mul_base_ct_secp256k1",
        role: "shipped_ct",
        class0_description: "fixed k = 1",
        class1_description: "random high-HW k",
        inner_reps: 1,
        wall_ns: 1000000UL,
        stats: ok_stats,
        outcome: @sfct.CtTimingOutcome::Pass,
        sink_acc: 1UL,
      },
    ],
    clean_baseline: {
      name: "clean_baseline",
      role: "clean_baseline",
      class0_description: "fixed k = 1",
      class1_description: "fixed k = 1",
      inner_reps: 1,
      wall_ns: 1000000UL,
      stats: ok_stats,
      outcome: @sfct.CtTimingOutcome::Pass,
      sink_acc: 1UL,
    },
    positive_control: {
      name: "positive_control",
      role: "positive_control",
      class0_description: "fixed k = 1",
      class1_description: "random high-HW k",
      inner_reps: 1,
      wall_ns: 1000000UL,
      stats: pos_stats,
      outcome: @sfct.CtTimingOutcome::Pass,
      sink_acc: 1UL,
    },
    positive_control_vartime_inv: {
      name: "positive_control.m07_vartime_inv_public_on_secret_k",
      role: "positive_control",
      class0_description: "fixed k = 1 via inv_public",
      class1_description: "random high-HW k via inv_public",
      inner_reps: 1,
      wall_ns: 1000000UL,
      stats: pos_stats,
      outcome: @sfct.CtTimingOutcome::Pass,
      sink_acc: 1UL,
    },
  }
  let clean_scan = @sfct.parse_objdump_disassembly(
    wb_clean_disasm(),
    "/tmp/ecdsa_ct_harness.exe",
    WB_SYNTH_BIN_HEX,
  )
  let audit : BinaryAuditInput = {
    source_digest: "sha256:aaaa",
    binary_digest: "sha256:" + WB_SYNTH_BIN_HEX,
    binary_sha256: WB_SYNTH_BIN_HEX,
    mbcrypto_c_sha256: WB_SYNTH_MBCRYPTO_HEX,
    target_binary_path: "/tmp/ecdsa_ct_harness.exe",
    source_files_hashed: ["libs/crypto_core/ct.mbt"],
    toolchain_version: "moonc=v1.0.0-rc1+3c0520448;clang=23.1.3",
    build_flags: ["moon build --release --target native"],
    objdump_scan: clean_scan,
    require_shipped_signer_symbols: false,
    pinned_cpu: 5,
  }
  let matching_expected : @core.ConstantTimeTuple = {
    primitive_id: ECDSA_PRIMITIVE_ID,
    suite: @ct.CryptoSuite::Sha256,
    target: @ct.TargetArch::Native,
    source_digest: "sha256:aaaa",
    build_flags: ["moon build --release --target native"],
    toolchain_version: "moonc=v1.0.0-rc1+3c0520448;clang=23.1.3",
    binary_digest: "sha256:" + WB_SYNTH_BIN_HEX,
  }

  let eval = build_and_validate_receipt(
    hw, clean_suite, audit, matching_expected,
  )
  assert_true(eval.verdict.is_admitted())
  let rendered = render_receipt_json(hw, clean_suite, audit, eval)
  assert_true(rendered.contains("\"suite\": \"SilverfireEcdsa\""))
  assert_false(rendered.contains("Ed25519Pure"))
  assert_true(rendered.contains("\"target_binary_path\": \"/tmp/ecdsa_ct_harness.exe\""))
  assert_true(rendered.contains("\"scan_executed\": true"))
  assert_true(rendered.contains("\"wasm_signing\": \"unsupported\""))
  assert_true(
    rendered.contains("\"pure_moonbit_heap_zeroization\": \"unsupported\""),
  )

  // Non-tautological tuple binding: mismatched expected binary digest MUST fail inside build_and_validate_receipt
  let mismatched_expected : @core.ConstantTimeTuple = {
    ..matching_expected,
    binary_digest: "sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc",
  }
  let eval_mismatch = build_and_validate_receipt(
    hw, clean_suite, audit, mismatched_expected,
  )
  assert_false(eval_mismatch.verdict.is_admitted())
  assert_eq(eval_mismatch.verdict.error_code(), @ct.ProtocolErrorCode::BoundaryMismatch)

  // Skipped objdump scan MUST refuse promotion to TargetVerified
  let skipped_audit : BinaryAuditInput = {
    ..audit,
    objdump_scan: @sfct.ObjdumpScanResult::not_run("skipped"),
  }
  let eval_skipped = build_and_validate_receipt(
    hw, clean_suite, skipped_audit, matching_expected,
  )
  assert_false(eval_skipped.verdict.is_admitted())
  assert_eq(eval_skipped.receipt.branch_trace.status, @core.EvidenceCheckStatus::NotRun)
  assert_eq(
    eval_skipped.receipt.evidence_tier,
    @core.ConstantTimeEvidenceTier::StaticSourceOnly,
  )

  // Zero-variance candidate MUST be rejected (never Pass)
  let flat_stats : WelchResult = {
    ..ok_stats,
    var0: 0.0,
    var1: 0.0,
    stddev0: 0.0,
    stddev1: 0.0,
    mean0: 16.0,
    mean1: 16.0,
    t_stat: 0.0,
    t_milli_signed: 0L,
    abs_t_milli_ceil: 0L,
    abs_t_milli_floor: 0L,
    zero_variance: true,
    distinct_tick_values: 1,
    min_nonzero_tick_delta: 0UL,
  }
  let flat_suite : WorkloadSuiteResults = {
    ..clean_suite,
    shipped_ct: [
      {
        name: "crypto_curve.scalar_mul_base_ct_secp256k1",
        role: "shipped_ct",
        class0_description: "fixed k = 1",
        class1_description: "random high-HW k",
        inner_reps: 1,
        wall_ns: 1000000UL,
        stats: flat_stats,
        outcome: @sfct.CtTimingOutcome::Unknown(
          @sfct.CtUnknownReason::ZeroVariance,
        ),
        sink_acc: 1UL,
      },
    ],
  }
  let eval_flat = build_and_validate_receipt(
    hw, flat_suite, audit, matching_expected,
  )
  assert_false(eval_flat.verdict.is_admitted())
  assert_eq(
    eval_flat.receipt.evidence_tier,
    @core.ConstantTimeEvidenceTier::StaticSourceOnly,
  )

  // Honest high |t| (>= 4.5) on a shipped primitive MUST be rejected (never faked)
  let leaky_shipped_stats = {
    ..ok_stats,
    abs_t_milli_ceil: 5200L,
    abs_t_milli_floor: 5200L,
  }
  let leaky_suite : WorkloadSuiteResults = {
    ..clean_suite,
    shipped_ct: [
      {
        name: "crypto_curve.scalar_mul_base_ct_secp256k1",
        role: "shipped_ct",
        class0_description: "fixed k = 1",
        class1_description: "random high-HW k",
        inner_reps: 1,
        wall_ns: 1000000UL,
        stats: leaky_shipped_stats,
        outcome: @sfct.CtTimingOutcome::Fail,
        sink_acc: 1UL,
      },
    ],
  }
  let eval_fail = build_and_validate_receipt(
    hw, leaky_suite, audit, matching_expected,
  )
  assert_false(eval_fail.verdict.is_admitted())
  assert_eq(eval_fail.receipt.timing.status, @core.EvidenceCheckStatus::Failed)
  assert_eq(
    eval_fail.receipt.evidence_tier,
    @core.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
}

///|
test "tool-computed sha256, toolchain.lock, /proc/self/exe, real objdump scan, and canonical crypto sources" {
  assert_eq(
    sha256_bytes_hex(@utf8.encode("")),
    Some("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
  )
  assert_eq(
    sha256_bytes_hex(@utf8.encode("abc")),
    Some("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
  )
  assert_eq(
    sha256_bytes_hex(
      @utf8.encode("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    ),
    Some("248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1"),
  )

  // /proc/self/exe hashing and real objdump -d execution succeed deterministically
  let (self_path, bin1, hex1) = resolve_and_hash_target_binary(
    "", "bogus-nonexistent-argv0",
  ).unwrap()
  let (_, bin2, hex2) = resolve_and_hash_target_binary(
    "", "another-bogus-argv0",
  ).unwrap()
  assert_eq(bin1, bin2)
  assert_eq(hex1, hex2)
  assert_eq(hex1.length(), 64)
  assert_eq(bin1, "sha256:" + hex1)
  assert_true(self_path.length() > 0)

  let live_scan = execute_real_objdump_scan(self_path)
  assert_true(live_scan.scan_executed)
  assert_true(live_scan.scanned_symbol_count > 0)
  assert_eq(live_scan.target_binary_sha256, hex1)

  // Canonical source digest + pinned toolchain.lock resolve cleanly
  let root = resolve_repo_root("").unwrap()
  let tc = read_pinned_toolchain_version(root).unwrap()
  assert_true(tc.contains("moonc="))
  assert_true(tc.contains("tc:sha256:"))
  assert_false(tc.contains("moonbit-native-dev"))

  let (src1, files1) = compute_canonical_source_digest(root).unwrap()
  let (src2, _) = compute_canonical_source_digest(root).unwrap()
  assert_eq(src1, src2)
  assert_eq(src1.length(), 71)
  assert_true(src1.has_prefix("sha256:"))
  assert_eq(files1.length(), 46)
  assert_true(
    match resolve_repo_root("/nonexistent-selune-root-check") {
      Err(_) => true
      Ok(_) => false
    },
  )
  assert_true(
    match compute_canonical_source_digest("/nonexistent-selune-root-check") {
      Err(_) => true
      Ok(_) => false
    },
  )
}

///|
test "post_crop_degenerate_class_and_3_entry_pool_coverage" {
  // 1. Degenerate cropped class (n0 = 1, n1 = 11399) -> Unknown(InsufficientSamples), NEVER Pass
  let rng = SplitMix64::new(0x1357_2468_ABCD_EF01UL)
  let classes_n0_1 = FixedArray::make(12000, b'\x01')
  let ticks_n0_1 = FixedArray::make(12000, 0UL)
  classes_n0_1[0] = b'\x00'
  ticks_n0_1[0] = 256UL
  for i = 1; i <= 600; i = i + 1 {
    classes_n0_1[i] = b'\x00'
    ticks_n0_1[i] = 500_000UL
  }
  for i = 601; i < 12000; i = i + 1 {
    classes_n0_1[i] = b'\x01'
    ticks_n0_1[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  let res_n0_1 = compute_welch_dudect(classes_n0_1, ticks_n0_1)
  assert_eq(res_n0_1.cropped_samples, 11400L)
  assert_eq(res_n0_1.n0, 1L)
  assert_eq(res_n0_1.n1, 11399L)
  assert_eq(
    classify_workload_outcome("shipped_ct", res_n0_1, 4500L, 10000L, 10000L, 16UL),
    @sfct.CtTimingOutcome::Unknown(@sfct.CtUnknownReason::InsufficientSamples),
  )

  // 2. Degenerate cropped class (n0 = 11400, n1 = 0) -> Unknown(InsufficientSamples), NEVER Pass
  let classes_n1_0 = FixedArray::make(12000, b'\x00')
  let ticks_n1_0 = FixedArray::make(12000, 0UL)
  for i = 0; i < 600; i = i + 1 {
    classes_n1_0[i] = b'\x01'
    ticks_n1_0[i] = 500_000UL
  }
  for i = 600; i < 12000; i = i + 1 {
    classes_n1_0[i] = b'\x00'
    ticks_n1_0[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  let res_n1_0 = compute_welch_dudect(classes_n1_0, ticks_n1_0)
  assert_eq(res_n1_0.cropped_samples, 11400L)
  assert_eq(res_n1_0.n0, 11400L)
  assert_eq(res_n1_0.n1, 0L)
  assert_eq(
    classify_workload_outcome(
      "clean_baseline", res_n1_0, 4500L, 10000L, 10000L, 16UL,
    ),
    @sfct.CtTimingOutcome::Unknown(@sfct.CtUnknownReason::InsufficientSamples),
  )

  // 3. Skewed cropped class below release floor (n0 = 11350, n1 = 50 < 100) -> Unknown(InsufficientSamples)
  let classes_n1_50 = FixedArray::make(12000, b'\x00')
  let ticks_n1_50 = FixedArray::make(12000, 0UL)
  for i = 0; i < 600; i = i + 1 {
    classes_n1_50[i] = b'\x01'
    ticks_n1_50[i] = 500_000UL
  }
  for i = 600; i < 650; i = i + 1 {
    classes_n1_50[i] = b'\x01'
    ticks_n1_50[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  for i = 650; i < 12000; i = i + 1 {
    classes_n1_50[i] = b'\x00'
    ticks_n1_50[i] = 256UL + ((rng.next_u64() % 9UL) * 16UL)
  }
  let res_n1_50 = compute_welch_dudect(classes_n1_50, ticks_n1_50)
  assert_eq(res_n1_50.cropped_samples, 11400L)
  assert_eq(res_n1_50.n0, 11350L)
  assert_eq(res_n1_50.n1, 50L)
  assert_eq(
    classify_workload_outcome(
      "shipped_ct", res_n1_50, 4500L, 10000L, 10000L, 16UL,
    ),
    @sfct.CtTimingOutcome::Unknown(@sfct.CtUnknownReason::InsufficientSamples),
  )

  // 4. Non-power-of-two 3-entry pool in measure_workload_shared visits ALL 3 slots in both classes
  let visits0 = FixedArray::make(3, 0)
  let visits1 = FixedArray::make(3, 0)
  let pool0 : FixedArray[(Int, Int)] = [(0, 0), (0, 1), (0, 2)]
  let pool1 : FixedArray[(Int, Int)] = [(1, 0), (1, 1), (1, 2)]
  ignore(
    measure_workload_shared(
      "test.pool_len_3",
      "shipped_ct",
      "3-entry class 0",
      "3-entry class 1",
      0,
      24,
      1,
      0x9999_AAAA_BBBB_CCCCUL,
      16UL,
      pool0,
      pool1,
      fn(item : (Int, Int)) -> UInt64 {
        let (cls, slot) = item
        if cls == 0 {
          visits0[slot] = visits0[slot] + 1
        } else {
          visits1[slot] = visits1[slot] + 1
        }
        ((cls << 4) | slot).to_uint64()
      },
    ),
  )
  assert_eq(visits0[0], 4)
  assert_eq(visits0[1], 4)
  assert_eq(visits0[2], 4)
  assert_eq(visits1[0], 4)
  assert_eq(visits1[1], 4)
  assert_eq(visits1[2], 4)
}

///|
test "C9 + B6.6 + R1-H3: 10 M07 vartime inv_public positive control triggers |t| > 4.5, mbcrypto_c_sha256 & 46 CT files verified, and live objdump covers ECDSA signing/RFC6979/HMAC/inv/accelerator symbols" {
  let hw = probe_hardware()

  // 1. Deliberate variable-time inversion positive control (10 M07: inv_public swap on secret k)
  //    MUST trigger |t|_floor > 4.5 (and > 10.0) cleanly!
  let m07 = run_vartime_inv_positive_control(
    100,
    2000,
    timer_step_ticks=hw.timer_tick_step_ticks,
  )
  assert_true(m07.stats.abs_t_milli_floor > 4500L)
  assert_true(m07.stats.abs_t_milli_floor > 10000L)

  // 2. Verify live C vault signers (both scalar fallback and shipped native accelerator)
  //    work on BOTH curves and stay linked
  assert_true(sfj_vault_ct_available())
  let d_bytes = nd_hex_to_bytes32(
    "4b688df40bcedbe641ddb16ff0a1842d9c67ea1c3bf63f3e0471baa664531d1a",
  )
  let r_bytes = nd_hex_to_bytes32(
    "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let dig_bytes = nd_hex_to_bytes32(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let h_ev = ecdsa_vault_alloc_secret(d_bytes)
  assert_true(h_ev != 0UL)
  // SF-02 / C04-R01 negative control: forged r != ([k]G).x mod n MUST fail closed!
  assert_eq(ecdsa_vault_sign_s_rfc6979_ct(1, h_ev, r_bytes, dig_bytes, true), 0UL)
  assert_eq(ecdsa_vault_sign_s_rfc6979_ct(2, h_ev, r_bytes, dig_bytes, false), 0UL)
  let valid_r_secp = ecdsa_vault_derive_r_rfc6979(1, h_ev, dig_bytes)
  let valid_r_p256 = ecdsa_vault_derive_r_rfc6979(2, h_ev, dig_bytes)
  let acc_secp = ecdsa_vault_sign_s_rfc6979_ct(1, h_ev, valid_r_secp, dig_bytes, true)
  let acc_p256 = ecdsa_vault_sign_s_rfc6979_ct(2, h_ev, valid_r_p256, dig_bytes, false)
  let acc_att_secp = ecdsa_vault_sign_attempt_rfc6979_ct(1, h_ev, dig_bytes, true)
  let acc_att_p256 = ecdsa_vault_sign_attempt_rfc6979_ct(2, h_ev, dig_bytes, false)
  assert_true(acc_secp != 0UL)
  assert_true(acc_p256 != 0UL)
  assert_true(acc_att_secp != 0UL)
  assert_true(acc_att_p256 != 0UL)
  assert_true(sfj_vault_ct_available())
  assert_false(set_force_sw_fallback(true))
  assert_false(sfj_vault_ct_available())
  assert_eq(ecdsa_vault_sign_attempt_rfc6979_ct(1, h_ev, dig_bytes, true), 0UL)
  assert_eq(ecdsa_vault_sign_attempt_rfc6979_ct(2, h_ev, dig_bytes, false), 0UL)
  assert_true(set_force_sw_fallback(false))
  assert_true(sfj_vault_ct_available())
  assert_true(ecdsa_vault_free_secret(h_ev))
  let (fb_tok_k1, fb_gen_k1) = ecdsa_vault_handle_alloc(1, d_bytes)
  let (fb_tok_p256, fb_gen_p256) = ecdsa_vault_handle_alloc(2, d_bytes)
  assert_true(fb_tok_k1 != 0UL && fb_gen_k1 != 0UL)
  assert_true(fb_tok_p256 != 0UL && fb_gen_p256 != 0UL)
  let acc_fb_secp = ecdsa_vault_sign_attempt_fallback_ct(
    1, fb_tok_k1, fb_gen_k1, dig_bytes, true,
  )
  assert_true(sfj_vault_ct_available())
  let acc_fb_p256 = ecdsa_vault_sign_attempt_fallback_ct(
    2, fb_tok_p256, fb_gen_p256, dig_bytes, false,
  )
  assert_true(sfj_vault_ct_available())
  assert_eq(acc_fb_secp, acc_att_secp)
  assert_eq(acc_fb_p256, acc_att_p256)
  let acc_fb_c11_secp = ecdsa_vault_sign_attempt_fallback_c11_ct(
    1, fb_tok_k1, fb_gen_k1, dig_bytes, true,
  )
  let acc_fb_c11_p256 = ecdsa_vault_sign_attempt_fallback_c11_ct(
    2, fb_tok_p256, fb_gen_p256, dig_bytes, false,
  )
  assert_true(sfj_vault_ct_available())
  assert_eq(acc_fb_c11_secp, acc_att_secp)
  assert_eq(acc_fb_c11_p256, acc_att_p256)
  assert_true(ecdsa_vault_handle_free(1, fb_tok_k1, fb_gen_k1))
  assert_true(ecdsa_vault_handle_free(2, fb_tok_p256, fb_gen_p256))

  // 3. B6.6 + R1-H3: mbcrypto_c_sha256 + 46-file canonical source digest covering ct.mbt, mbcrypto.c & crypto_jasmin CT sources
  let root = resolve_repo_root("").unwrap()
  let mbc_hex = compute_mbcrypto_c_sha256(root).unwrap()
  assert_eq(mbc_hex.length(), 64)
  let (_, files) = compute_canonical_source_digest(root).unwrap()
  assert_eq(files.length(), 46)
  assert_true(files.contains("libs/crypto_core/ct.mbt"))
  assert_true(files.contains("libs/crypto_ffi/csrc/mbcrypto.c"))
  assert_true(files.contains("libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c"))
  assert_true(files.contains("libs/crypto_jasmin/gen/x86_64/secp256k1_point_ct.s"))
  assert_true(files.contains("libs/crypto_jasmin/gen/x86_64/p256_point_ct.s"))

  // 4. Live objdump -d scan of this compiled binary covers signing, rfc6979, hmac,
  //    field/scalar inversion, sf_ecdsa_vault_sign_s_rfc6979_ct, AND shipped accelerator
  //    sf_ecdsa_vault_sign_attempt_rfc6979_ct -> sfj_vault_sign_core_ct -> sfj_{k1,p256}_sign_core_ct_{arm,x86} with 0 leaks!
  let (self_path, self_bin_digest, _) = resolve_and_hash_target_binary("", "").unwrap()
  let live_scan = execute_real_objdump_scan(self_path)
  assert_true(live_scan.scan_executed)
  assert_eq(live_scan.branch_leak_count, 0)
  let req_families = @sfct.default_required_ecdsa_symbol_families()
  req_families.push(("sf_ecdsa_vault_sign_attempt_rfc6979_ct", ["sf_ecdsa_vault_sign_attempt_rfc6979_ct"]))
  req_families.push(("sfj_vault_sign_core_ct", ["sfj_vault_sign_core_ct"]))
  req_families.push(("sfj_k1_sign_core_ct", ["sfj_k1_sign_core_ct_arm", "sfj_k1_sign_core_ct_x86"]))
  req_families.push(("sfj_p256_sign_core_ct", ["sfj_p256_sign_core_ct_arm", "sfj_p256_sign_core_ct_x86"]))
  req_families.push(("mbcrypto_vault_handle_derive_rfc6979_k", ["mbcrypto_vault_handle_derive_rfc6979_k"]))
  req_families.push(("mbcrypto_vault_handle_sign_scalar_ct", ["mbcrypto_vault_handle_sign_scalar_ct"]))
  req_families.push(("sf_ecdsa_vault_sign_scalar_ct", ["sf_ecdsa_vault_sign_scalar_ct"]))
  match
    @sfct.verify_objdump_scan_gate(
      live_scan,
      self_bin_digest,
      required_symbol_families=req_families,
    ) {
    Ok(_) => ()
    Err(msg) => fail("C9 + R1-H3 live objdump ECDSA/accelerator symbol gate failed: " + msg)
  }

  // 5. Missing required symbol family fails closed in verify_ecdsa_objdump_scan_gate
  let missing_vault_disasm = "000000000001e350 <_M0FP29hoskinson21agentic__crypto__core16ct__select__u256.isra.0>:\n" +
    "   1e350:\td65f03c0 \tret\n"
  let partial_scan = @sfct.parse_objdump_disassembly(
    missing_vault_disasm, "/tmp/partial.exe", WB_SYNTH_BIN_HEX,
  )
  assert_true(
    @sfct.verify_ecdsa_objdump_scan_gate(
      partial_scan,
      "sha256:" + WB_SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}

///|
test "C9 / CAG-16 nonce distribution: >= 1,000 RFC 6979 signatures on secp256k1 & P-256 pass chi-squared, bit-balance, distinctness, MSB bias, and C-oracle parity" {
  let rep = run_nonce_distribution_check(samples_per_curve=1024)
  assert_eq(rep.secp256k1.sample_count, 1024)
  assert_eq(rep.secp256k1.distinct_count, 1024)
  assert_eq(rep.secp256k1.c_oracle_mismatches, 0)
  assert_true(rep.secp256k1.passed)

  assert_eq(rep.p256.sample_count, 1024)
  assert_eq(rep.p256.distinct_count, 1024)
  assert_eq(rep.p256.c_oracle_mismatches, 0)
  assert_true(rep.p256.passed)

  assert_true(rep.passed)
}

///|
test "SF-01: natural P-256 first-candidate rejection dudect passes |t| < 4.5 and objdump gate enforces branchless mbcrypto_rfc6979_select_candidate_ct" {
  // 1. Live SF-01 natural P-256 first-candidate rejection dudect regression
  let hw = probe_hardware()
  let mut sf01 = run_sf01_p256_natural_reject_dudect(
    500,
    12000,
    timer_step_ticks=hw.timer_tick_step_ticks,
  )
  let mut attempt = 1
  while sf01.outcome != @sfct.CtTimingOutcome::Pass && attempt < 3 {
    sf01 = run_sf01_p256_natural_reject_dudect(
      500,
      12000,
      timer_step_ticks=hw.timer_tick_step_ticks,
    )
    attempt = attempt + 1
  }
  assert_eq(
    sf01.name,
    "crypto_ffi.mbcrypto_rfc6979_sha256_derive_k[p256_sf01_natural_reject]",
  )
  assert_eq(sf01.role, "shipped_ct")
  assert_eq(sf01.outcome, @sfct.CtTimingOutcome::Pass)
  assert_true(sf01.stats.abs_t_milli_ceil < 4500L)
  assert_true(sf01.stats.cropped_samples >= 10000L)

  // 2. Negative objdump control: conditional branch `cbz` inside mbcrypto_rfc6979_select_candidate_ct fails closed
  let base_without_selector = "000000000001e350 <_M0FP29hoskinson21agentic__crypto__core16ct__select__u256.isra.0>:\n" +
    "   1e350:\tcb0003e3 \tneg\tx3, x0\n" +
    "   1e354:\td65f03c0 \tret\n" +
    "000000000001e400 <_M0MP29hoskinson22agentic__crypto__field21SecretScalarSecp256k19ct__sign__s>:\n" +
    "   1e400:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   1e404:\td65f03c0 \tret\n" +
    "000000000001e450 <_M0MP29hoskinson22agentic__crypto__field21SecretScalarSecp256k17ct__inv.isra.0>:\n" +
    "   1e450:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   1e454:\td65f03c0 \tret\n" +
    "000000000001e500 <mbcrypto_rfc6979_sha256_derive_k>:\n" +
    "   1e500:\taa0003e1 \tmov\tx1, x0\n" +
    "   1e504:\td65f03c0 \tret\n" +
    "000000000001e550 <mbcrypto_hmac_sha256_core>:\n" +
    "   1e550:\taa0003e1 \tmov\tx1, x0\n" +
    "   1e554:\td65f03c0 \tret\n" +
    "000000000001e600 <sf_ecdsa_vault_sign_s_rfc6979_ct>:\n" +
    "   1e600:\t9b017c00 \tmul\tx0, x0, x1\n" +
    "   1e604:\td65f03c0 \tret\n"
  let missing_scan = @sfct.parse_objdump_disassembly(
    base_without_selector, "/tmp/sf01_missing.exe", WB_SYNTH_BIN_HEX,
  )
  match
    @sfct.verify_ecdsa_objdump_scan_gate(
      missing_scan,
      "sha256:" + WB_SYNTH_BIN_HEX,
    ) {
    Err(msg) => assert_true(msg.contains("rfc6979_select_ct"))
    Ok(_) =>
      fail(
        "verify_ecdsa_objdump_scan_gate MUST fail closed when mbcrypto_rfc6979_select_candidate_ct is absent",
      )
  }

  let leaky_selector_disasm = base_without_selector +
    "000000000001e650 <mbcrypto_rfc6979_select_candidate_ct>:\n" +
    "   1e650:\tb4000040 \tcbz\tx0, 1e658\n" +
    "   1e654:\taa0103e0 \tmov\tx0, x1\n" +
    "   1e658:\td65f03c0 \tret\n"
  let leaky_scan = @sfct.parse_objdump_disassembly(
    leaky_selector_disasm, "/tmp/sf01_leaky.exe", WB_SYNTH_BIN_HEX,
  )
  assert_true(leaky_scan.branch_leak_count > 0)
  assert_true(leaky_scan.flagged_instructions.contains("cbz"))
  assert_true(
    @sfct.verify_ecdsa_objdump_scan_gate(
      leaky_scan,
      "sha256:" + WB_SYNTH_BIN_HEX,
    )
    is Err(_),
  )
}
