// White-box unit and empirical self-tests for the Selune ECDSA native CT harness.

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
  // All 40 injected spikes MUST be cropped out because p95_cutoff <= 115
  assert_true(res.p95_cutoff <= 115UL)
  assert_true(res.cropped_samples >= 1800L)
  assert_true(res.abs_t_milli_ceil < 4500L)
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
test "hardware probe reports real non-empty architecture, monotonic clock, and valid DIT state" {
  let hw = probe_hardware()
  assert_true(hw.machine.length() > 0)
  assert_true(hw.cntfrq_hz > 0UL)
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
    200,
    2000,
    1,
    0x1010_2020_3030_4040UL,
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
    200,
    2000,
    1,
    0x5050_6060_7070_8080UL,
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
test "receipt gate validation admits clean synthetic suite and rejects leaky or tampered tuples" {
  let hw = probe_hardware()
  let ok_stats : WelchResult = {
    raw_samples: 20000L,
    cropped_samples: 19000L,
    n0: 9500L,
    n1: 9500L,
    p95_cutoff: 500UL,
    mean0: 420.0,
    mean1: 420.2,
    stddev0: 12.0,
    stddev1: 12.1,
    t_stat: -1.14,
    t_milli_signed: -1140L,
    abs_t_milli_ceil: 1140L,
    abs_t_milli_floor: 1140L,
  }
  let pos_stats : WelchResult = {
    raw_samples: 20000L,
    cropped_samples: 19000L,
    n0: 9500L,
    n1: 9500L,
    p95_cutoff: 12000UL,
    mean0: 4000.0,
    mean1: 9500.0,
    stddev0: 25.0,
    stddev1: 45.0,
    t_stat: -1040.0,
    t_milli_signed: -1040000L,
    abs_t_milli_ceil: 1040000L,
    abs_t_milli_floor: 1040000L,
  }
  let clean_suite : WorkloadSuiteResults = {
    shipped_ct: [
      {
        name: "crypto_curve.scalar_mul_base_ct_secp256k1",
        role: "shipped_ct",
        inner_reps: 1,
        wall_ns: 1000000UL,
        stats: ok_stats,
        sink_acc: 1UL,
      },
    ],
    clean_baseline: {
      name: "clean_baseline",
      role: "clean_baseline",
      inner_reps: 1,
      wall_ns: 1000000UL,
      stats: ok_stats,
      sink_acc: 1UL,
    },
    positive_control: {
      name: "positive_control",
      role: "positive_control",
      inner_reps: 1,
      wall_ns: 1000000UL,
      stats: pos_stats,
      sink_acc: 1UL,
    },
  }
  let audit : BinaryAuditInput = {
    source_digest: "sha256:aaaa",
    binary_digest: "sha256:bbbb",
    binary_sha256: "bbbb",
    source_files_hashed: ["libs/crypto_core/ct.mbt"],
    toolchain_version: "moonc-v1.0.0-rc1",
    build_flags: ["moon build --release --target native"],
    branch_tool_name: "objdump-aarch64-disasm-cfg-and-dudect",
    branch_leak_count: 0,
    branch_notes: "0 secret-dependent branches in audited CT symbols",
    checked_instructions: ["udiv", "sdiv", "mul", "umulh"],
    flagged_instructions: [],
    inspected_symbols: ["scalar_mul_base_ct_secp256k1"],
    pinned_cpu: 5,
  }
  let eval = build_and_validate_receipt(hw, clean_suite, audit)
  assert_true(eval.verdict.is_admitted())
  let rendered = render_receipt_json(hw, clean_suite, audit, eval)
  assert_true(rendered.contains("\"wasm_signing\": \"unsupported\""))
  assert_true(rendered.contains("\"pure_moonbit_heap_zeroization\": \"unsupported\""))

  // Tampered binary digest MUST be rejected with BoundaryMismatch
  let tampered_tuple = { ..eval.expected_tuple, binary_digest: "sha256:cccc" }
  let v_tamper = @core.validate_constant_time_receipt(
    eval.receipt,
    tampered_tuple,
    eval.policy,
  )
  assert_false(v_tamper.is_admitted())
  assert_eq(v_tamper.error_code(), @ct.ProtocolErrorCode::BoundaryMismatch)

  // Honest high |t| (>= 4.5) on a shipped primitive MUST be rejected (never faked)
  let leaky_shipped_stats = { ..ok_stats, abs_t_milli_ceil: 5200L, abs_t_milli_floor: 5200L }
  let leaky_suite : WorkloadSuiteResults = {
    ..clean_suite,
    shipped_ct: [
      {
        name: "crypto_curve.scalar_mul_base_ct_secp256k1",
        role: "shipped_ct",
        inner_reps: 1,
        wall_ns: 1000000UL,
        stats: leaky_shipped_stats,
        sink_acc: 1UL,
      },
    ],
  }
  let eval_fail = build_and_validate_receipt(hw, leaky_suite, audit)
  assert_false(eval_fail.verdict.is_admitted())
  assert_eq(eval_fail.receipt.timing.status, @core.EvidenceCheckStatus::Failed)
  assert_eq(
    eval_fail.receipt.evidence_tier,
    @core.ConstantTimeEvidenceTier::StaticSourceOnly,
  )
}

///|
test "tool-computed sha256 matches FIPS 180-4 vectors, /proc/self/exe, and canonical crypto sources" {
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

  // /proc/self/exe hashing succeeds deterministically and ignores bogus argv0 on Linux
  let (bin1, hex1) = compute_self_binary_digest("bogus-nonexistent-argv0").unwrap()
  let (bin2, hex2) = compute_self_binary_digest("another-bogus-argv0").unwrap()
  assert_eq(bin1, bin2)
  assert_eq(hex1, hex2)
  assert_eq(hex1.length(), 64)
  assert_eq(bin1, "sha256:" + hex1)

  // Canonical source digest resolves repo root, hashes all 34 files, and fails closed on missing root
  let root = resolve_repo_root("").unwrap()
  let (src1, files1) = compute_canonical_source_digest(root).unwrap()
  let (src2, _) = compute_canonical_source_digest(root).unwrap()
  assert_eq(src1, src2)
  assert_eq(src1.length(), 71)
  assert_true(src1.has_prefix("sha256:"))
  assert_eq(files1.length(), 34)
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
