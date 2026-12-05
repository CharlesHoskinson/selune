///|
/// Blackbox public-API contract tests verifying external consumption of
/// `hoskinson/agentic_crypto_core` alongside `hoskinson/agentic_crypto_types`.

///|
test "public API smoke across limbs, CT helpers, U256, and CT evidence gate" {
  let max64 = 0xFFFF_FFFF_FFFF_FFFFUL
  let p = @agentic_crypto_core.mul_wide_u64(max64, max64)
  assert_eq(p, { lo: 1UL, hi: max64 - 1UL })

  let p32 = @agentic_crypto_core.mul_wide_u32(0xFFFF_FFFFU, 0xFFFF_FFFFU)
  assert_eq(p32, { lo: 1U, hi: 0xFFFF_FFFEU })

  let s = @agentic_crypto_core.adc_u64(max64, 0UL, 1UL)
  assert_eq(s, { value: 0UL, carry: 1UL })

  let d = @agentic_crypto_core.sbb_u64(0UL, 0UL, 1UL)
  assert_eq(d, { value: max64, borrow: 1UL })

  let c_true = @agentic_crypto_core.ct_eq_u64(42UL, 42UL)
  let c_false = @agentic_crypto_core.ct_eq_u64(42UL, 43UL)
  assert_eq(@agentic_crypto_core.ct_select_u64(c_true, 10UL, 20UL), 10UL)
  assert_eq(@agentic_crypto_core.ct_select_u64(c_false, 10UL, 20UL), 20UL)
  assert_eq(@agentic_crypto_core.ct_swap_u64(c_true, 10UL, 20UL), (20UL, 10UL))

  let a = @agentic_crypto_core.U256::max()
  let sum = a.adc(@agentic_crypto_core.U256::one(), 0UL)
  assert_eq(sum.value, @agentic_crypto_core.U256::zero())
  assert_eq(sum.carry, 1UL)

  let prod = a.mul_wide(a)
  assert_eq(prod, a.square_wide())
  assert_eq(prod.lo, @agentic_crypto_core.U256::one())
  assert_eq(prod.lo, a.wrapping_mul(a))
  assert_eq(
    prod.hi,
    @agentic_crypto_core.U256::max().wrapping_sub(
      @agentic_crypto_core.U256::one(),
    ),
  )
  assert_eq(
    prod.to_hex_be(),
    "fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffe0000000000000000000000000000000000000000000000000000000000000001",
  )
  assert_eq(prod.to_be_bytes().length(), 64)
  assert_eq(prod.to_le_bytes().length(), 64)
  assert_eq(
    @agentic_crypto_core.U256::max().wrapping_add(
      @agentic_crypto_core.U256::one(),
    ),
    @agentic_crypto_core.U256::zero(),
  )
  assert_eq(
    @agentic_crypto_core.U256::max().add_with_carry(
      @agentic_crypto_core.U256::one(),
    ).carry,
    1UL,
  )
  assert_eq(
    @agentic_crypto_core.U256::zero().sub_with_borrow(
      @agentic_crypto_core.U256::one(),
    ).borrow,
    1UL,
  )

  assert_eq(
    @agentic_crypto_core.U256::from_le_bytes(b"short"),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    @agentic_crypto_core.target_default_ct_posture(@ct.TargetArch::Js).default_tier,
    @agentic_crypto_core.ConstantTimeEvidenceTier::NotClaimed,
  )

  // Verify independent SCR-002 policy gate rejects permissive self-declared threshold
  let policy = @agentic_crypto_core.ConstantTimeGatePolicy::default_v030()
  let tuple : @agentic_crypto_core.ConstantTimeTuple = {
    primitive_id: "crypto_core.mul_wide_u64",
    suite: @ct.CryptoSuite::Ed25519Pure,
    target: @ct.TargetArch::Native,
    source_digest: "sha256:src",
    build_flags: ["-O2"],
    toolchain_version: "moonc-v1.0.0-rc1",
    binary_digest: "sha256:bin",
  }
  let permissive_rcpt : @agentic_crypto_core.ConstantTimeEvidenceReceipt = {
    schema_version: @agentic_crypto_core.CT_EVIDENCE_SCHEMA_VERSION,
    tuple,
    leakage_model: @agentic_crypto_core.LeakageModel::BranchMemoryAndOperandTiming,
    evidence_tier: @agentic_crypto_core.ConstantTimeEvidenceTier::TargetVerified,
    branch_trace: {
      status: @agentic_crypto_core.EvidenceCheckStatus::Passed,
      tool_name: "ctgrind",
      leak_count: 0,
      notes: "ok",
    },
    operand_check: {
      status: @agentic_crypto_core.EvidenceCheckStatus::Passed,
      checked_instructions: ["mul"],
      flagged_instructions: [],
    },
    timing: {
      status: @agentic_crypto_core.EvidenceCheckStatus::Passed,
      hardware_profile: "aarch64-host",
      cpu_features: ["aarch64", "dit"],
      fixed_vs_random_samples: 100000L,
      max_abs_t_statistic_milli: 12000L,
      threshold_t_statistic_milli: 100000L,
      positive_control_detected: true,
      positive_control_t_milli: 200000L,
      clean_baseline_passed: true,
      clean_baseline_t_milli: 500L,
    },
    tool_limitations: ["Single host"],
  }
  assert_eq(
    @agentic_crypto_core.validate_constant_time_receipt(
      permissive_rcpt,
      tuple,
      policy,
    ),
    @agentic_crypto_core.ConstantTimeGateVerdict::Rejected(
      @ct.ProtocolErrorCode::InvalidProof,
      [
        @agentic_crypto_core.ConstantTimeRejectionReason::PermissiveReceiptThreshold,
        @agentic_crypto_core.ConstantTimeRejectionReason::EmpiricalTimingFailed,
      ],
    ),
  )
}

///|
test "V032-H-008: U256::from_hex_be strictly enforces lowercase-only 64-char canonical hex policy" {
  // Valid canonical lowercase boundary vectors
  let lower_hex = "0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let parsed = @agentic_crypto_core.U256::from_hex_be(lower_hex).unwrap()
  assert_eq(parsed.to_hex_be(), lower_hex)

  // Negative controls: uppercase anywhere (all-upper, first char, last char, mixed) -> InvalidEncoding
  assert_eq(
    @agentic_crypto_core.U256::from_hex_be(
      "0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF0123456789ABCDEF",
    ),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    @agentic_crypto_core.U256::from_hex_be(
      "F000000000000000000000000000000000000000000000000000000000000000",
    ),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    @agentic_crypto_core.U256::from_hex_be(
      "000000000000000000000000000000000000000000000000000000000000000A",
    ),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  // Negative control: 64-code-unit string containing a 2-byte UTF-8 char -> InvalidEncoding (not TrailingBytes)
  assert_eq(
    @agentic_crypto_core.U256::from_hex_be(
      "000000000000000000000000000000000000000000000000000000000000000é",
    ),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  // Negative controls: short (< 64) -> InvalidEncoding; overlong (> 64) -> TrailingBytes
  assert_eq(
    @agentic_crypto_core.U256::from_hex_be(""),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    @agentic_crypto_core.U256::from_hex_be(
      "000000000000000000000000000000000000000000000000000000000000000",
    ),
    Err(@ct.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    @agentic_crypto_core.U256::from_hex_be(
      "00000000000000000000000000000000000000000000000000000000000000000",
    ),
    Err(@ct.ProtocolErrorCode::TrailingBytes),
  )
}
