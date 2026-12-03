///|
/// Whitebox tests for native ECDSA status dispatcher (`A2-01`), per-outcome
/// stage telemetry (`A2-03`), and cross-target verification precedence +
/// stage-counter parity (`V032-H-009`, `V032-H-010`).
/// Kept in its own self-contained whitebox file so all 4 targets (`native`,
/// `wasm-gc`, `wasm`, `js`) execute these checks without modifying
/// `crypto_ecdsa_wbtest.mbt`.

///|
fn vp_must_hex(hex : String) -> Bytes {
  @codec.hex_to_bytes(hex) catch {
    _ => abort("invalid test hex literal: " + hex)
  }
}

///|
fn vp_assert_snapshot(
  snap : VerifyStageSnapshot,
  decomp : Int,
  nat_verify : Int,
  nat_valid : Int,
  nat_reject : Int,
  port_fallback : Int,
  port_reverify : Int,
  inf_disambig : Int,
) -> Unit raise {
  assert_eq(snap.decompress_calls, decomp)
  assert_eq(snap.native_verify_calls, nat_verify)
  assert_eq(snap.native_valid_calls, nat_valid)
  assert_eq(snap.native_reject_calls, nat_reject)
  assert_eq(snap.native_valid_calls + snap.native_reject_calls, snap.native_verify_calls)
  assert_eq(snap.portable_fallback_calls, port_fallback)
  assert_eq(snap.portable_reverify_calls, port_reverify)
  assert_eq(snap.infinity_disambig_calls, inf_disambig)
}

///|
test "A2-01: exhaustive rc-table whitebox verification for secp256k1 and P-256 status dispatchers" {
  // Known-valid secp256k1 fixture (k1-priv1-sample, low-S).
  let k1_pub = vp_must_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_q = @curve.AffinePointSecp256k1::from_sec1_bytes(k1_pub).unwrap()
  let k1_dig = @crypto_types.Digest32::from_bytes(
    vp_must_hex(
      "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    ),
  ).unwrap()
  let k1_r_nz = @field.FnSecp256k1::from_be_bytes(
    vp_must_hex(
      "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
    ),
  )
  .unwrap()
  .to_nonzero()
  .unwrap()
  let k1_s_nz = @field.FnSecp256k1::from_be_bytes(
    vp_must_hex(
      "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
    ),
  )
  .unwrap()
  .to_nonzero()
  .unwrap()
  let k1_g = @curve.generator_secp256k1()
  let k1_one_nz = @field.FnSecp256k1::one().to_nonzero().unwrap()

  // Known-valid P-256 fixture (p256-rfc6979-a25-test, low-S).
  let p2_pub = vp_must_hex(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p2_q = @curve.AffinePointP256::from_sec1_bytes(p2_pub).unwrap()
  let p2_dig = @crypto_types.Digest32::from_bytes(
    vp_must_hex(
      "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
    ),
  ).unwrap()
  let p2_r_nz = @field.FnP256::from_be_bytes(
    vp_must_hex(
      "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367",
    ),
  )
  .unwrap()
  .to_nonzero()
  .unwrap()
  let p2_s_nz = @field.FnP256::from_be_bytes(
    vp_must_hex(
      "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
    ),
  )
  .unwrap()
  .to_nonzero()
  .unwrap()
  let p2_g = @curve.generator_p256()
  let p2_one_nz = @field.FnP256::one().to_nonzero().unwrap()

  let zero_dig = @crypto_types.Digest32::from_bytes(Bytes::make(32, b'\x00')).unwrap()
  let one_dig = @crypto_types.Digest32::from_bytes(
    vp_must_hex(
      "0000000000000000000000000000000000000000000000000000000000000001",
    ),
  ).unwrap()

  // -------------------------------------------------------------------------
  // 1. rc == 0 (SFJ_OK): ONLY native status that yields Valid directly.
  // -------------------------------------------------------------------------
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(0, k1_q, k1_dig, k1_r_nz, k1_s_nz),
    Valid,
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 1, 0, 0, 0, 0)

  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_p256(0, p2_q, p2_dig, p2_r_nz, p2_s_nz),
    Valid,
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 1, 0, 0, 0, 0)

  // -------------------------------------------------------------------------
  // 2. rc == 1 (SFJ_INVALID):
  //    - z == 0: terminal VerifyEquationFailed (0 disambig, 0 fallback)
  //    - z != 0 equation mismatch (even on valid tuple): VerifyEquationFailed (1 disambig, 0 fallback, NEVER Valid)
  //    - z != 0 infinity (Q = -G, z = 1, r = 1, s = 1): InfinityResult (1 disambig, 0 fallback)
  // -------------------------------------------------------------------------
  // k1 z == 0
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(1, k1_q, zero_dig, k1_r_nz, k1_s_nz),
    Invalid(VerifyEquationFailed),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 0)

  // k1 z != 0 mismatch (and verify rc==1 NEVER yields Valid even on valid tuple)
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(1, k1_q, k1_dig, k1_r_nz, k1_s_nz),
    Invalid(VerifyEquationFailed),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 1)

  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(1, k1_q, one_dig, k1_r_nz, k1_s_nz),
    Invalid(VerifyEquationFailed),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 1)

  // k1 z != 0 infinity
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(
      1,
      k1_g.neg(),
      one_dig,
      k1_one_nz,
      k1_one_nz,
    ),
    Invalid(InfinityResult),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 1)

  // P-256 z == 0
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_p256(1, p2_q, zero_dig, p2_r_nz, p2_s_nz),
    Invalid(VerifyEquationFailed),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 0)

  // P-256 z != 0 mismatch (and verify rc==1 NEVER yields Valid even on valid tuple)
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_p256(1, p2_q, p2_dig, p2_r_nz, p2_s_nz),
    Invalid(VerifyEquationFailed),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 1)

  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_p256(1, p2_q, one_dig, p2_r_nz, p2_s_nz),
    Invalid(VerifyEquationFailed),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 1)

  // P-256 z != 0 infinity
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_p256(
      1,
      p2_g.neg(),
      one_dig,
      p2_one_nz,
      p2_one_nz,
    ),
    Invalid(InfinityResult),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 1, 0, 1, 0, 0, 1)

  // -------------------------------------------------------------------------
  // 3. Documented ambiguous fallback codes {-1, 2, 3}:
  //    Single direct portable fallback (native_verify=0, portable_fallback=1,
  //    portable_reverify=1). On invalid/infinity inputs NEVER yields Valid;
  //    on valid inputs returns Valid strictly via portable verification.
  // -------------------------------------------------------------------------
  let documented_fallbacks : Array[Int] = [-1, 2, 3]
  for rc in documented_fallbacks {
    // secp256k1: valid via portable fallback (native_valid MUST remain 0)
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(rc, k1_q, k1_dig, k1_r_nz, k1_s_nz),
      Valid,
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // secp256k1: z==0 mismatch -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(
        rc, k1_q, zero_dig, k1_r_nz, k1_s_nz,
      ),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // secp256k1: z!=0 mismatch -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(
        rc, k1_q, one_dig, k1_r_nz, k1_s_nz,
      ),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // secp256k1: infinity -> InfinityResult
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(
        rc,
        k1_g.neg(),
        one_dig,
        k1_one_nz,
        k1_one_nz,
      ),
      Invalid(InfinityResult),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: valid via portable fallback (native_valid MUST remain 0)
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(rc, p2_q, p2_dig, p2_r_nz, p2_s_nz),
      Valid,
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: z==0 mismatch -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(rc, p2_q, zero_dig, p2_r_nz, p2_s_nz),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: z!=0 mismatch -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(rc, p2_q, one_dig, p2_r_nz, p2_s_nz),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: infinity -> InfinityResult
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(
        rc,
        p2_g.neg(),
        one_dig,
        p2_one_nz,
        p2_one_nz,
      ),
      Invalid(InfinityResult),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)
  }

  // -------------------------------------------------------------------------
  // 4. Unknown / out-of-range status codes {4, -2, 99, -99, INT_MAX, INT_MIN}:
  //    MUST fail closed on ALL inputs (NEVER Valid — even on a valid signature!)
  //    while still classifying InfinityResult vs VerifyEquationFailed accurately.
  // -------------------------------------------------------------------------
  let unknown_codes : Array[Int] = [4, -2, 99, -99, 2147483647, -2147483648]
  for rc in unknown_codes {
    // secp256k1: valid signature with corrupt/unknown rc MUST FAIL CLOSED (NEVER Valid)
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(rc, k1_q, k1_dig, k1_r_nz, k1_s_nz),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // secp256k1: invalid z==0 -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(
        rc, k1_q, zero_dig, k1_r_nz, k1_s_nz,
      ),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // secp256k1: invalid z!=0 -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(
        rc, k1_q, one_dig, k1_r_nz, k1_s_nz,
      ),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // secp256k1: infinity -> InfinityResult
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_secp256k1(
        rc,
        k1_g.neg(),
        one_dig,
        k1_one_nz,
        k1_one_nz,
      ),
      Invalid(InfinityResult),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: valid signature with corrupt/unknown rc MUST FAIL CLOSED (NEVER Valid)
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(rc, p2_q, p2_dig, p2_r_nz, p2_s_nz),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: invalid z==0 -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(rc, p2_q, zero_dig, p2_r_nz, p2_s_nz),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: invalid z!=0 -> VerifyEquationFailed
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(rc, p2_q, one_dig, p2_r_nz, p2_s_nz),
      Invalid(VerifyEquationFailed),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)

    // P-256: infinity -> InfinityResult
    verify_stage_counters_reset()
    assert_eq(
      dispatch_native_ecdsa_status_p256(
        rc,
        p2_g.neg(),
        one_dig,
        p2_one_nz,
        p2_one_nz,
      ),
      Invalid(InfinityResult),
    )
    vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 1, 1, 0)
  }
}

///|
test "A2-03: per-outcome stage telemetry prevents false-green native gate on fallback" {
  let k1_pub = vp_must_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_q = @curve.AffinePointSecp256k1::from_sec1_bytes(k1_pub).unwrap()
  let k1_dig = @crypto_types.Digest32::from_bytes(
    vp_must_hex(
      "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    ),
  ).unwrap()
  let k1_r = @field.FnSecp256k1::from_be_bytes(
    vp_must_hex(
      "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
    ),
  ).unwrap()
  let k1_s = @field.FnSecp256k1::from_be_bytes(
    vp_must_hex(
      "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
    ),
  ).unwrap()
  let k1_r_nz = k1_r.to_nonzero().unwrap()
  let k1_s_nz = k1_s.to_nonzero().unwrap()
  let zero_dig = @crypto_types.Digest32::from_bytes(Bytes::make(32, b'\x00')).unwrap()
  let one_dig = @crypto_types.Digest32::from_bytes(
    vp_must_hex(
      "0000000000000000000000000000000000000000000000000000000000000001",
    ),
  ).unwrap()

  // Strict native-required gate predicate: every call must execute natively with ZERO fallbacks.
  let native_gate_passes = fn(s : VerifyStageSnapshot, expected_calls : Int) -> Bool {
    s.native_verify_calls == expected_calls &&
    s.native_valid_calls + s.native_reject_calls == expected_calls &&
    s.portable_fallback_calls == 0 &&
    s.portable_reverify_calls == 0
  }

  // Negative control: 3 consecutive fallback calls (rc = -1, 2, 3) MUST NOT pass native gate
  // and MUST record native_verify_calls == 0 (never falsely incremented before FFI).
  verify_stage_counters_reset()
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(-1, k1_q, k1_dig, k1_r_nz, k1_s_nz),
    Valid,
  )
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(2, k1_q, k1_dig, k1_r_nz, k1_s_nz),
    Valid,
  )
  assert_eq(
    dispatch_native_ecdsa_status_secp256k1(3, k1_q, k1_dig, k1_r_nz, k1_s_nz),
    Valid,
  )
  let fb_snap = verify_stage_counters_snapshot()
  vp_assert_snapshot(fb_snap, 0, 0, 0, 0, 3, 3, 0)
  assert_false(native_gate_passes(fb_snap, 3))

  // Mixed live batch across Valid, z==0 reject, and z!=0 reject:
  // On native, native_gate_passes MUST hold with native_valid=1, native_reject=2, fallback=0.
  // On managed targets (wasm/wasm-gc/js), portable_reverify=3, native_verify=0, fallback=0.
  verify_stage_counters_reset()
  assert_eq(verify_core_secp256k1(k1_q, k1_dig, k1_r, k1_s, StrictLowS), Valid)
  assert_eq(
    verify_core_secp256k1(k1_q, zero_dig, k1_r, k1_s, StrictLowS),
    Invalid(VerifyEquationFailed),
  )
  assert_eq(
    verify_core_secp256k1(k1_q, one_dig, k1_r, k1_s, StrictLowS),
    Invalid(VerifyEquationFailed),
  )
  let live_snap = verify_stage_counters_snapshot()
  assert_eq(live_snap.native_verify_calls + live_snap.portable_reverify_calls, 3)
  if compile_time_target_arch() is @crypto_types.TargetArch::Native {
    assert_true(native_gate_passes(live_snap, 3))
    vp_assert_snapshot(live_snap, 0, 3, 1, 2, 0, 0, 1)
  } else {
    vp_assert_snapshot(live_snap, 0, 0, 0, 0, 0, 3, 0)
  }
}

///|
#cfg(target="native")
test "A2-01/A2-03 (native): live valid+invalid verify per curve exact-sum native_valid + native_reject == native_verify_calls == 2" {
  // Known-valid secp256k1 fixture (k1-priv1-sample, low-S).
  let k1_pub = vp_must_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_q = @curve.AffinePointSecp256k1::from_sec1_bytes(k1_pub).unwrap()
  let k1_dig_bytes = vp_must_hex(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_dig = @crypto_types.Digest32::from_bytes(k1_dig_bytes).unwrap()
  let k1_r = @field.FnSecp256k1::from_be_bytes(
    vp_must_hex(
      "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501",
    ),
  ).unwrap()
  let k1_s = @field.FnSecp256k1::from_be_bytes(
    vp_must_hex(
      "3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
    ),
  ).unwrap()
  let k1_der = vp_must_hex(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )

  // Known-valid P-256 fixture (p256-rfc6979-a25-test, low-S).
  let p2_pub = vp_must_hex(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p2_q = @curve.AffinePointP256::from_sec1_bytes(p2_pub).unwrap()
  let p2_dig_bytes = vp_must_hex(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p2_dig = @crypto_types.Digest32::from_bytes(p2_dig_bytes).unwrap()
  let p2_r = @field.FnP256::from_be_bytes(
    vp_must_hex(
      "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367",
    ),
  ).unwrap()
  let p2_s = @field.FnP256::from_be_bytes(
    vp_must_hex(
      "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
    ),
  ).unwrap()
  let p2_der = vp_must_hex(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )

  let bad_dig_bytes = vp_must_hex(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let bad_dig = @crypto_types.Digest32::from_bytes(bad_dig_bytes).unwrap()

  // secp256k1 core live verify: 1 valid + 1 invalid -> native_valid + native_reject == native_verify_calls == 2
  verify_stage_counters_reset()
  assert_eq(verify_core_secp256k1(k1_q, k1_dig, k1_r, k1_s, StrictLowS), Valid)
  assert_eq(
    verify_core_secp256k1(k1_q, bad_dig, k1_r, k1_s, StrictLowS),
    Invalid(VerifyEquationFailed),
  )
  let k1_core = verify_stage_counters_snapshot()
  assert_eq(k1_core.native_valid_calls, 1)
  assert_eq(k1_core.native_reject_calls, 1)
  assert_eq(k1_core.native_valid_calls + k1_core.native_reject_calls, k1_core.native_verify_calls)
  assert_eq(k1_core.native_verify_calls, 2)
  assert_eq(k1_core.portable_fallback_calls, 0)
  assert_eq(k1_core.portable_reverify_calls, 0)
  vp_assert_snapshot(k1_core, 0, 2, 1, 1, 0, 0, 1)

  // secp256k1 public DER live verify: 1 valid + 1 invalid -> native_valid + native_reject == native_verify_calls == 2
  verify_stage_counters_reset()
  assert_true(verify_secp256k1_bitcoin_der(k1_pub, k1_dig_bytes, k1_der).is_valid())
  assert_eq(
    verify_secp256k1_bitcoin_der(k1_pub, bad_dig_bytes, k1_der).reason_code(),
    "VerifyEquationFailed",
  )
  let k1_pub_snap = verify_stage_counters_snapshot()
  assert_eq(k1_pub_snap.native_valid_calls, 1)
  assert_eq(k1_pub_snap.native_reject_calls, 1)
  assert_eq(
    k1_pub_snap.native_valid_calls + k1_pub_snap.native_reject_calls,
    k1_pub_snap.native_verify_calls,
  )
  assert_eq(k1_pub_snap.native_verify_calls, 2)
  assert_eq(k1_pub_snap.portable_fallback_calls, 0)
  assert_eq(k1_pub_snap.portable_reverify_calls, 0)
  vp_assert_snapshot(k1_pub_snap, 2, 2, 1, 1, 0, 0, 1)

  // P-256 core live verify: 1 valid + 1 invalid -> native_valid + native_reject == native_verify_calls == 2
  verify_stage_counters_reset()
  assert_eq(verify_core_p256(p2_q, p2_dig, p2_r, p2_s, AllowHighS), Valid)
  assert_eq(
    verify_core_p256(p2_q, bad_dig, p2_r, p2_s, AllowHighS),
    Invalid(VerifyEquationFailed),
  )
  let p2_core = verify_stage_counters_snapshot()
  assert_eq(p2_core.native_valid_calls, 1)
  assert_eq(p2_core.native_reject_calls, 1)
  assert_eq(p2_core.native_valid_calls + p2_core.native_reject_calls, p2_core.native_verify_calls)
  assert_eq(p2_core.native_verify_calls, 2)
  assert_eq(p2_core.portable_fallback_calls, 0)
  assert_eq(p2_core.portable_reverify_calls, 0)
  vp_assert_snapshot(p2_core, 0, 2, 1, 1, 0, 0, 1)

  // P-256 public DER live verify: 1 valid + 1 invalid -> native_valid + native_reject == native_verify_calls == 2
  verify_stage_counters_reset()
  assert_true(verify_p256_der(p2_pub, p2_dig_bytes, p2_der).is_valid())
  assert_eq(
    verify_p256_der(p2_pub, bad_dig_bytes, p2_der).reason_code(),
    "VerifyEquationFailed",
  )
  let p2_pub_snap = verify_stage_counters_snapshot()
  assert_eq(p2_pub_snap.native_valid_calls, 1)
  assert_eq(p2_pub_snap.native_reject_calls, 1)
  assert_eq(
    p2_pub_snap.native_valid_calls + p2_pub_snap.native_reject_calls,
    p2_pub_snap.native_verify_calls,
  )
  assert_eq(p2_pub_snap.native_verify_calls, 2)
  assert_eq(p2_pub_snap.portable_fallback_calls, 0)
  assert_eq(p2_pub_snap.portable_reverify_calls, 0)
  vp_assert_snapshot(p2_pub_snap, 2, 2, 1, 1, 0, 0, 1)
}

///|
priv struct VpPinnedPrecedenceRow {
  id : String
  api : String
  targets : Array[String]
  curve : String
  profile : String
  stage : String
  violated_checks : Array[String]
  decided_before_key_use : Bool
  requires_key_check_first : Bool
  max_decompressions : Int
  max_native_verify_calls : Int
  max_portable_reverify_calls : Int
  exp_dec : Int
  exp_nat : Int
  exp_nval : Int
  exp_nrej : Int
  exp_pfb : Int
  exp_prv : Int
  exp_inf : Int
  profile_id : String
  pubkey_hex : String
  digest_hex : String
  sig_hex : String
  exp_outcome : String
  exp_code : Int
  exp_reason : String
  c_abi_profile : String
  c_abi_outcome : Int
  c_abi_outcome_name : String
}

///|
fn vp_row(
  id : String,
  api : String,
  targets : Array[String],
  curve : String,
  profile : String,
  stage : String,
  violated_checks : Array[String],
  decided_before_key_use : Bool,
  requires_key_check_first : Bool,
  max_decompressions : Int,
  max_native_verify_calls : Int,
  max_portable_reverify_calls : Int,
  exp_dec : Int,
  exp_nat : Int,
  exp_nval : Int,
  exp_nrej : Int,
  exp_pfb : Int,
  exp_prv : Int,
  exp_inf : Int,
  profile_id : String,
  pubkey_hex : String,
  digest_hex : String,
  sig_hex : String,
  exp_outcome : String,
  exp_code : Int,
  exp_reason : String,
  c_abi_profile : String,
  c_abi_outcome : Int,
  c_abi_outcome_name : String,
) -> VpPinnedPrecedenceRow {
  {
    id,
    api,
    targets,
    curve,
    profile,
    stage,
    violated_checks,
    decided_before_key_use,
    requires_key_check_first,
    max_decompressions,
    max_native_verify_calls,
    max_portable_reverify_calls,
    exp_dec,
    exp_nat,
    exp_nval,
    exp_nrej,
    exp_pfb,
    exp_prv,
    exp_inf,
    profile_id,
    pubkey_hex,
    digest_hex,
    sig_hex,
    exp_outcome,
    exp_code,
    exp_reason,
    c_abi_profile,
    c_abi_outcome,
    c_abi_outcome_name,
  }
}

///|
let k_vp_executed_targets : Array[String] = ["native", "wasm-gc", "wasm", "js"]

///|
let k_vp_c_abi_coverage : String = "native_only"

///|
/// Code-side canonical v2 SHA-256 pin of `receipts/verification-precedence-v032.json`
/// (shared identically with `libs/crypto_ecdsa/wycheproof_native/wycheproof_native_wbtest.mbt`).
let k_vp_pinned_precedence_matrix_sha256 : String = "256143745abf6575ed85fa1136e0af01132fbcba86ecd6c8e977c9ce2dc7d97f"

///|
let k_vp_pinned_precedence_rows : Array[VpPinnedPrecedenceRow] = [
  vp_row("hex_bad_pk_beats_profile_dig_sig", "verify_profile_hex_json", ["native", "wasm-gc", "wasm", "js"], "none", "Unknown", "hex_decode_pubkey", ["invalid_pubkey_hex", "invalid_digest_hex", "invalid_sig_hex", "unknown_profile"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "NoSuchProfile", "zz", "zz", "zz", "MalformedInputError", 1001, "MalformedPubkeyHex", "none", -1, "N/A"),
  vp_row("hex_bad_dig_beats_profile_sig", "verify_profile_hex_json", ["native", "wasm-gc", "wasm", "js"], "none", "Unknown", "hex_decode_digest", ["invalid_digest_hex", "invalid_sig_hex", "unknown_profile", "offcurve_pubkey"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "NoSuchProfile", "020000000000000000000000000000000000000000000000000000000000000005", "zz", "zz", "MalformedInputError", 1001, "MalformedDigestHex", "none", -1, "N/A"),
  vp_row("hex_bad_sig_beats_profile", "verify_profile_hex_json", ["native", "wasm-gc", "wasm", "js"], "none", "Unknown", "hex_decode_sig", ["invalid_sig_hex", "unknown_profile", "offcurve_pubkey"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "NoSuchProfile", "020000000000000000000000000000000000000000000000000000000000000005", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "zz", "MalformedInputError", 1001, "MalformedSigHex", "none", -1, "N/A"),
  vp_row("profile_unknown_beats_bad_inputs", "verify_profile", ["native", "wasm-gc", "wasm", "js"], "none", "Unknown", "profile_parse", ["unknown_profile", "short_pubkey", "short_digest", "short_sig"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Rfc6979RawTeaching", "00", "00", "00", "MalformedInputError", 1001, "UnknownProfile", "none", -1, "N/A"),
  vp_row("cip49_short_pk_and_bad_dig_sig", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "pubkey_framing_len_short", ["short_pubkey", "short_digest", "short_sig"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "00", "00", "00", "MalformedInputError", 1001, "MalformedPubkey33", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_overlong_pk_and_bad_dig_sig", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "pubkey_framing_len_trailing", ["overlong_pubkey", "short_digest", "short_sig"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64500", "00", "00", "MalformedInputError", 1002, "MalformedPubkey33", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_bad_prefix_and_bad_dig_sig", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "pubkey_framing_prefix", ["non_compressed_prefix", "short_digest", "short_sig"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "04432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8", "00", "00", "MalformedInputError", 1001, "MalformedPubkey33", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_x_ge_p_and_bad_dig_sig", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "pubkey_coord_range", ["pubkey_x_ge_p", "short_digest", "short_sig"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "02fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f", "00", "00", "MalformedInputError", 1001, "MalformedPubkey33", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_offcurve_pk_and_bad_dig_sig", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "pubkey_decompress_on_curve", ["pubkey_non_residue", "short_digest", "short_sig"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "020000000000000000000000000000000000000000000000000000000000000005", "00", "00", "MalformedInputError", 1001, "MalformedPubkey33", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_offcurve_pk_and_r_ge_n", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "pubkey_decompress_on_curve", ["pubkey_non_residue", "sig_r_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "020000000000000000000000000000000000000000000000000000000000000005", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", "MalformedInputError", 1001, "MalformedPubkey33", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_valid_pk_overlong_dig_and_bad_sig", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "digest_len_trailing", ["overlong_digest", "short_sig"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf00", "00", "MalformedInputError", 1002, "MalformedDigest32", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_valid_pk_valid_dig_overlong_sig", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "sig_len_trailing", ["overlong_sig"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1002, "MalformedSig64", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_r_zero_and_s_ge_n", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "sig_scalar_range", ["sig_r_zero", "sig_s_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "0000000000000000000000000000000000000000000000000000000000000000fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", "MalformedInputError", 1001, "MalformedSig64", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("cip49_r_zero_and_high_s", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "core_nonzero_check", ["sig_r_zero", "sig_high_s"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "0000000000000000000000000000000000000000000000000000000000000000acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "InvalidSignature", 4003, "ZeroComponent", "SF_PROFILE_SECP256K1_CIP49", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("cip49_r_valid_and_high_s", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "core_low_s_check", ["sig_high_s"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "InvalidSignature", 4003, "HighSRejected", "SF_PROFILE_SECP256K1_CIP49", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("cip49_valid_low_s", "verify_secp256k1_cip49_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "equation_valid", [], false, true, 1, 1, 0, 1, 1, 1, 0, 0, 0, 0, "Secp256k1Cip49", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", "Valid", 0, "Valid", "SF_PROFILE_SECP256K1_CIP49", 0, "SF_VERIFY_VALID"),
  vp_row("btc_der_empty_pk_and_bad_der", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "pubkey_framing_empty", ["empty_pubkey", "short_digest", "der_trailing_bytes"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "", "00", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_hybrid_pk_and_bad_der", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "pubkey_framing_prefix", ["hybrid_pubkey", "short_digest", "der_trailing_bytes"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "0679be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798483ada7726a3c4655da4fbfc0e1108a8fd17b448a68554199c47d08ffb10d4b8", "00", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_x_ge_p_and_bad_der", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "pubkey_coord_range", ["pubkey_x_ge_p", "short_digest", "der_trailing_bytes"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "02fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f", "00", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_offcurve_uncomp_pk_and_bad_der", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "pubkey_uncomp_on_curve", ["pubkey_uncomp_off_curve", "der_trailing_bytes"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "0400000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000001", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_offcurve_pk_and_bad_der", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "pubkey_decompress_on_curve", ["pubkey_non_residue", "der_trailing_bytes"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "020000000000000000000000000000000000000000000000000000000000000005", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_offcurve_pk_and_r_ge_n", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "pubkey_decompress_on_curve", ["pubkey_non_residue", "sig_r_ge_n", "sig_high_s"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "020000000000000000000000000000000000000000000000000000000000000005", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3046022100fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141022100acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_valid_pk_bad_dig_and_bad_der", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "digest_len_trailing", ["overlong_digest", "der_trailing_bytes"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf00", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1002, "MalformedDigest32", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_valid_pk_valid_dig_trailing_der", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "der_bip66_parse", ["der_trailing_bytes"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1002, "MalformedDerSignature", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_ber_long_len", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "der_bip66_parse", ["der_long_form_length"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3081440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", "MalformedInputError", 1003, "MalformedDerSignature", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_redundant_zero", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "der_bip66_parse", ["der_redundant_leading_zero"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "300702020001020101", "MalformedInputError", 1003, "MalformedDerSignature", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_r_ge_n_and_high_s", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "scalar_range_r", ["sig_r_ge_n", "sig_high_s"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3046022100fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141022100acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "InvalidSignature", 4003, "OutOfRangeComponent", "SF_PROFILE_SECP256K1_BITCOIN_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("btc_der_zero_r_and_s_ge_n", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "scalar_range_s", ["sig_r_zero", "sig_s_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3026020100022100fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", "InvalidSignature", 4003, "OutOfRangeComponent", "SF_PROFILE_SECP256K1_BITCOIN_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("btc_der_zero_r_and_high_s", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "bip146_low_s_check", ["sig_r_zero", "sig_high_s"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3026020100022100acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "MalformedInputError", 1001, "HighSDerSignature", "SF_PROFILE_SECP256K1_BITCOIN_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("btc_der_zero_r_and_low_s", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "core_nonzero_check", ["sig_r_zero"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3006020100020101", "InvalidSignature", 4003, "ZeroComponent", "SF_PROFILE_SECP256K1_BITCOIN_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("btc_der_low_r_and_zero_s", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "core_nonzero_check", ["sig_s_zero"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3006020101020100", "InvalidSignature", 4003, "ZeroComponent", "SF_PROFILE_SECP256K1_BITCOIN_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("btc_der_infinity_result", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "equation_infinity", ["ecdsa_point_at_infinity"], false, true, 1, 1, 0, 1, 1, 0, 1, 0, 0, 1, "Secp256k1BitcoinDer", "0379be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798", "0000000000000000000000000000000000000000000000000000000000000001", "3006020101020101", "InvalidSignature", 4003, "InfinityResult", "SF_PROFILE_SECP256K1_BITCOIN_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("btc_der_equation_mismatch_z_zero", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "equation_mismatch_terminal_z0", ["ecdsa_equation_mismatch"], false, true, 1, 1, 0, 1, 1, 0, 1, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "0000000000000000000000000000000000000000000000000000000000000000", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", "InvalidSignature", 4003, "VerifyEquationFailed", "SF_PROFILE_SECP256K1_BITCOIN_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("btc_der_equation_mismatch_z_nonzero", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "equation_mismatch", ["ecdsa_equation_mismatch"], false, true, 1, 1, 0, 1, 1, 0, 1, 0, 0, 1, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "0000000000000000000000000000000000000000000000000000000000000001", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", "InvalidSignature", 4003, "VerifyEquationFailed", "SF_PROFILE_SECP256K1_BITCOIN_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("btc_der_valid", "verify_secp256k1_bitcoin_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1BitcoinDer", "equation_valid", [], false, true, 1, 1, 0, 1, 1, 1, 0, 0, 0, 0, "Secp256k1BitcoinDer", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", "Valid", 0, "Valid", "SF_PROFILE_SECP256K1_BITCOIN_DER", 0, "SF_VERIFY_VALID"),
  vp_row("k1_der_offcurve_pk_and_bad_der", "verify_secp256k1_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Der", "pubkey_decompress_on_curve", ["pubkey_non_residue", "der_trailing_bytes"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Der", "020000000000000000000000000000000000000000000000000000000000000005", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab6900", "MalformedInputError", 1001, "MalformedPubkey", "none", -1, "N/A"),
  vp_row("k1_der_zero_r_and_s_ge_n", "verify_secp256k1_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Der", "der_strict_parse", ["der_zero_integer_strict", "sig_s_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Der", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3026020100022100fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", "MalformedInputError", 1001, "MalformedDerSignature", "none", -1, "N/A"),
  vp_row("k1_der_r_ge_n_and_high_s", "verify_secp256k1_der", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Der", "scalar_range_r", ["sig_r_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Der", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "3046022100fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141022100acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "InvalidSignature", 4003, "OutOfRangeComponent", "none", -1, "N/A"),
  vp_row("p256_der_x_ge_p_and_bad_der", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "pubkey_coord_range", ["pubkey_x_ge_p", "short_digest", "der_trailing_bytes"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "P256Der", "02ffffffff00000001000000000000000000000000ffffffffffffffffffffffff", "00", "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f008300", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_P256_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("p256_der_offcurve_uncomp_pk_and_bad_der", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "pubkey_uncomp_on_curve", ["pubkey_uncomp_off_curve", "der_trailing_bytes"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "P256Der", "0400000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000001", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f008300", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_P256_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("p256_der_offcurve_pk_and_bad_der", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "pubkey_decompress_on_curve", ["pubkey_non_residue", "der_trailing_bytes"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "P256Der", "020000000000000000000000000000000000000000000000000000000000000001", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f008300", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_P256_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("p256_der_offcurve_pk_and_r_ge_n", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "pubkey_decompress_on_curve", ["pubkey_non_residue", "sig_r_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "P256Der", "020000000000000000000000000000000000000000000000000000000000000001", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "3026022100ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551020101", "MalformedInputError", 1001, "MalformedPubkey", "SF_PROFILE_P256_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("p256_der_zero_r_low_s", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "der_strict_parse", ["der_zero_integer_strict"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "P256Der", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "3006020100020101", "MalformedInputError", 1001, "MalformedDerSignature", "SF_PROFILE_P256_DER", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("p256_der_r_ge_n", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "scalar_range_r", ["sig_r_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "P256Der", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "3026022100ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551020101", "InvalidSignature", 4003, "OutOfRangeComponent", "SF_PROFILE_P256_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("p256_der_infinity_result", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "equation_infinity", ["ecdsa_point_at_infinity"], false, true, 1, 1, 0, 1, 1, 0, 1, 0, 0, 1, "P256Der", "026b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296", "0000000000000000000000000000000000000000000000000000000000000001", "3006020101020101", "InvalidSignature", 4003, "InfinityResult", "SF_PROFILE_P256_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("p256_der_equation_mismatch_z_zero", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "equation_mismatch_terminal_z0", ["ecdsa_equation_mismatch"], false, true, 1, 1, 0, 1, 1, 0, 1, 0, 0, 0, "P256Der", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "0000000000000000000000000000000000000000000000000000000000000000", "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083", "InvalidSignature", 4003, "VerifyEquationFailed", "SF_PROFILE_P256_DER", 1, "SF_VERIFY_INVALID_SIGNATURE"),
  vp_row("p256_der_valid", "verify_p256_der", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256Der", "equation_valid", [], false, true, 1, 1, 0, 1, 1, 1, 0, 0, 0, 0, "P256Der", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083", "Valid", 0, "Valid", "SF_PROFILE_P256_DER", 0, "SF_VERIFY_VALID"),
  vp_row("p256_fips_offcurve_pk_and_bad_der", "verify_p256_fips_custody", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256FipsCustody", "pubkey_decompress_on_curve", ["pubkey_non_residue", "der_trailing_bytes"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "P256FipsCustody", "020000000000000000000000000000000000000000000000000000000000000001", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f008300", "MalformedInputError", 1001, "MalformedPubkey", "none", -1, "N/A"),
  vp_row("k1_p1363_zero_r_and_s_ge_n", "verify_secp256k1_p1363", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1P1363", "p1363_exact_parse", ["sig_r_zero", "sig_s_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1P1363", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "0000000000000000000000000000000000000000000000000000000000000000fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", "MalformedInputError", 1001, "MalformedSig64", "none", -1, "N/A"),
  vp_row("k1_p1363_r_ge_n_and_valid_s", "verify_secp256k1_p1363", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1P1363", "scalar_range_r", ["sig_r_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1P1363", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", "InvalidSignature", 4003, "OutOfRangeComponent", "none", -1, "N/A"),
  vp_row("p256_p1363_zero_r_and_s_ge_n", "verify_p256_p1363", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256P1363", "p1363_exact_parse", ["sig_r_zero", "sig_s_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "P256P1363", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "0000000000000000000000000000000000000000000000000000000000000000ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551", "MalformedInputError", 1001, "MalformedSig64", "none", -1, "N/A"),
  vp_row("p256_p1363_r_ge_n", "verify_p256_p1363", ["native", "wasm-gc", "wasm", "js"], "P-256", "P256P1363", "scalar_range_r", ["sig_r_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "P256P1363", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc6325510000000000000000000000000000000000000000000000000000000000000001", "InvalidSignature", 4003, "OutOfRangeComponent", "none", -1, "N/A"),
  vp_row("schnorr_short_pk_and_short_sig", "verify_schnorr_secp256k1", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Bip340Schnorr", "pubkey_len_short", ["short_xonly_pubkey", "short_sig"], true, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Bip340Schnorr", "00", "", "00", "MalformedInputError", 1001, "MalformedPubkey32", "none", -1, "N/A"),
  vp_row("schnorr_offcurve_pk_and_short_sig", "verify_schnorr_secp256k1", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Bip340Schnorr", "sig_len_short_before_lift_x", ["pubkey_non_residue", "short_sig"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Bip340Schnorr", "0000000000000000000000000000000000000000000000000000000000000005", "", "00", "MalformedInputError", 1001, "MalformedSig64", "none", -1, "N/A"),
  vp_row("schnorr_offcurve_pk_and_oor_r_s", "verify_schnorr_secp256k1", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Bip340Schnorr", "pubkey_lift_x", ["pubkey_non_residue", "sig_r_ge_p", "sig_s_ge_n"], false, true, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Bip340Schnorr", "0000000000000000000000000000000000000000000000000000000000000005", "", "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2ffffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", "MalformedInputError", 1001, "MalformedPubkey32", "none", -1, "N/A"),
  vp_row("schnorr_valid_pk_oor_r_and_oor_s", "verify_schnorr_secp256k1", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Bip340Schnorr", "sig_r_range", ["sig_r_ge_p", "sig_s_ge_n"], false, true, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Bip340Schnorr", "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798", "", "fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2ffffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", "InvalidSignature", 4003, "OutOfRangeR", "none", -1, "N/A"),
  vp_row("cip49_wire_offcurve_pk_and_bad_dig", "verify_secp256k1_cip49", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Secp256k1Cip49", "pubkey_decompress_on_curve", ["pubkey_non_residue", "short_digest", "short_sig"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Secp256k1Cip49", "020000000000000000000000000000000000000000000000000000000000000005", "00", "00", "MalformedInputError", 1001, "MalformedPubkey33", "SF_PROFILE_SECP256K1_CIP49", 2, "SF_VERIFY_MALFORMED_INPUT"),
  vp_row("profile_typed_teaching_k1_zero_r_and_s_ge_n", "verify_profile_typed", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Rfc6979RawTeachingSecp256k1", "p1363_exact_parse", ["sig_r_zero", "sig_s_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Rfc6979RawTeachingSecp256k1", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "0000000000000000000000000000000000000000000000000000000000000000fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", "MalformedInputError", 1001, "MalformedSig64", "none", -1, "N/A"),
  vp_row("profile_typed_teaching_p256_zero_r_and_s_ge_n", "verify_profile_typed", ["native", "wasm-gc", "wasm", "js"], "P-256", "Rfc6979RawTeachingP256", "p1363_exact_parse", ["sig_r_zero", "sig_s_ge_n"], false, true, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0, "Rfc6979RawTeachingP256", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "0000000000000000000000000000000000000000000000000000000000000000ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551", "MalformedInputError", 1001, "MalformedSig64", "none", -1, "N/A"),
  vp_row("core_k1_zero_r_and_high_s", "verify_core_secp256k1", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "CoreSecp256k1StrictLowS", "core_nonzero_r", ["sig_r_zero", "sig_high_s"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "CoreSecp256k1StrictLowS", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "0000000000000000000000000000000000000000000000000000000000000000acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "InvalidSignature", 4003, "ZeroComponent", "none", -1, "N/A"),
  vp_row("core_k1_high_s_strict", "verify_core_secp256k1", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "CoreSecp256k1StrictLowS", "core_low_s", ["sig_high_s"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "CoreSecp256k1StrictLowS", "032c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae645", "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", "432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8acfed74947e3ab778b59cfa26c12f8e2140e8c71d6f03c67ba6575f1cd7696d8", "InvalidSignature", 4003, "HighSRejected", "none", -1, "N/A"),
  vp_row("core_k1_infinity", "verify_core_secp256k1", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "CoreSecp256k1StrictLowS", "equation_infinity", ["ecdsa_point_at_infinity"], false, false, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, "CoreSecp256k1StrictLowS", "0379be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798", "0000000000000000000000000000000000000000000000000000000000000001", "00000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000001", "InvalidSignature", 4003, "InfinityResult", "none", -1, "N/A"),
  vp_row("core_p256_zero_r_and_high_s", "verify_core_p256", ["native", "wasm-gc", "wasm", "js"], "P-256", "CoreP256StrictLowS", "core_nonzero_r", ["sig_r_zero", "sig_high_s"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "CoreP256StrictLowS", "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", "0000000000000000000000000000000000000000000000000000000000000000ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632550", "InvalidSignature", 4003, "ZeroComponent", "none", -1, "N/A"),
  vp_row("core_p256_infinity", "verify_core_p256", ["native", "wasm-gc", "wasm", "js"], "P-256", "CoreP256AllowHighS", "equation_infinity", ["ecdsa_point_at_infinity"], false, false, 0, 1, 0, 0, 1, 0, 1, 0, 0, 1, "CoreP256AllowHighS", "026b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296", "0000000000000000000000000000000000000000000000000000000000000001", "00000000000000000000000000000000000000000000000000000000000000010000000000000000000000000000000000000000000000000000000000000001", "InvalidSignature", 4003, "InfinityResult", "none", -1, "N/A"),
  vp_row("schnorr_wire_offcurve_pk_and_short_sig", "verify_schnorr_secp256k1_bip340", ["native", "wasm-gc", "wasm", "js"], "secp256k1", "Bip340Schnorr", "sig_len_short_before_lift_x", ["pubkey_non_residue", "short_sig"], true, false, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, "Bip340Schnorr", "0000000000000000000000000000000000000000000000000000000000000005", "", "00", "MalformedInputError", 1001, "MalformedSig64", "none", -1, "N/A"),
]

///|
fn vp_ascii_bytes(s : String) -> Bytes {
  let out = FixedArray::make(s.length(), b'\x00')
  for i = 0; i < s.length(); i = i + 1 {
    out[i] = (s.code_unit_at(i).to_int() & 0xff).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn vp_slice_bytes(src : Bytes, offset : Int, len : Int) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[offset + i]
  }
  Bytes::from_array(out)
}

///|
fn vp_write_canon_field(sb : StringBuilder, s : String) -> Unit {
  sb.write_string(s.length().to_string())
  sb.write_string(":")
  sb.write_string(s)
  sb.write_string("|")
}

///|
fn vp_write_canon_str_list(sb : StringBuilder, arr : Array[String]) -> Unit {
  sb.write_string("[")
  sb.write_string(arr.length().to_string())
  sb.write_string(":")
  for s in arr {
    vp_write_canon_field(sb, s)
  }
  sb.write_string("]|")
}

///|
fn vp_write_canon_int_list(sb : StringBuilder, arr : Array[Int]) -> Unit {
  sb.write_string("[")
  sb.write_string(arr.length().to_string())
  sb.write_string(":")
  for n in arr {
    vp_write_canon_field(sb, n.to_string())
  }
  sb.write_string("]|")
}

///|
fn vp_compute_embedded_precedence_canonical_sha256(
  rows : Array[VpPinnedPrecedenceRow],
  executed_targets : Array[String],
  c_abi_coverage : String,
) -> String {
  let canon = StringBuilder(capacity=32768)
  canon.write_string("HEADER:")
  vp_write_canon_field(canon, "selune.verification-precedence.v1")
  vp_write_canon_field(canon, "V032-H-009")
  vp_write_canon_field(canon, "b68491b799676dd2222e02fe2ded40cd0b3c9cb8")
  vp_write_canon_field(canon, "preserve_v031_typed_and_c_abi_unchanged")
  vp_write_canon_str_list(canon, executed_targets)
  vp_write_canon_field(canon, c_abi_coverage)
  vp_write_canon_field(canon, rows.length().to_string())
  canon.write_string("\n")

  canon.write_string("POLICY:")
  vp_write_canon_int_list(canon, [0, 1, 2, 3])
  vp_write_canon_field(canon, "-1")
  vp_write_canon_field(canon, "0")
  canon.write_string("\n")

  canon.write_string("C_ABI_TABLE:")
  vp_write_canon_field(canon, "SF_VERIFY_VALID")
  vp_write_canon_field(canon, "SF_VERIFY_INVALID_SIGNATURE")
  vp_write_canon_field(canon, "SF_VERIFY_MALFORMED_INPUT")
  canon.write_string("\n")

  let dispatch : Array[(Int, String, String, Int, String)] = [
    (
      0,
      "SFJ_OK",
      "terminal",
      0,
      "Return Valid / Matches immediately with zero fallback calls.",
    ),
    (
      1,
      "SFJ_INVALID",
      "ambiguous_infinity_or_mismatch",
      1,
      "If z==0 (ECDSA) or u1==0 (verify_x) or e==0/s==0 (Schnorr), return terminal VerifyEquationFailed/Mismatch/InfinityResult with zero fallback calls; otherwise run at most ONE single-point base-mul infinity disambiguation check (ZERO second native FFI call, ZERO full portable re-verification).",
    ),
    (
      2,
      "SFJ_RETRY",
      "ambiguous_unavailable_or_retry",
      1,
      "Take at most ONE direct portable fallback without re-entering native FFI.",
    ),
    (
      3,
      "SFJ_ERROR",
      "ambiguous_error",
      1,
      "Take at most ONE direct portable fallback without re-entering native FFI.",
    ),
    (
      -1,
      "SFJ_BACKEND_UNAVAILABLE",
      "ambiguous_unavailable",
      1,
      "Take at most ONE direct portable fallback without re-entering native FFI.",
    ),
  ]
  for entry in dispatch {
    let (code, name, cls, max_fb, action) = entry
    canon.write_string("NATIVE:")
    vp_write_canon_field(canon, code.to_string())
    vp_write_canon_field(canon, name)
    vp_write_canon_field(canon, cls)
    vp_write_canon_field(canon, max_fb.to_string())
    vp_write_canon_field(canon, action)
    canon.write_string("\n")
  }

  for r in rows {
    canon.write_string("ROW:")
    vp_write_canon_field(canon, r.id)
    vp_write_canon_field(canon, r.api)
    vp_write_canon_str_list(canon, r.targets)
    vp_write_canon_field(canon, r.curve)
    vp_write_canon_field(canon, r.profile)
    vp_write_canon_field(canon, r.stage)
    vp_write_canon_str_list(canon, r.violated_checks)
    vp_write_canon_field(canon, if r.decided_before_key_use { "1" } else { "0" })
    vp_write_canon_field(canon, if r.requires_key_check_first { "1" } else { "0" })
    vp_write_canon_field(canon, r.max_decompressions.to_string())
    vp_write_canon_field(canon, r.max_native_verify_calls.to_string())
    vp_write_canon_field(canon, r.max_portable_reverify_calls.to_string())
    vp_write_canon_field(canon, r.exp_dec.to_string())
    vp_write_canon_field(canon, r.exp_nat.to_string())
    vp_write_canon_field(canon, r.exp_nval.to_string())
    vp_write_canon_field(canon, r.exp_nrej.to_string())
    vp_write_canon_field(canon, r.exp_pfb.to_string())
    vp_write_canon_field(canon, r.exp_prv.to_string())
    vp_write_canon_field(canon, r.exp_inf.to_string())
    vp_write_canon_field(canon, r.profile_id)
    vp_write_canon_field(canon, r.pubkey_hex)
    vp_write_canon_field(canon, r.digest_hex)
    vp_write_canon_field(canon, r.sig_hex)
    vp_write_canon_field(canon, r.exp_outcome)
    vp_write_canon_field(canon, r.exp_code.to_string())
    vp_write_canon_field(canon, r.exp_reason)
    vp_write_canon_field(canon, r.c_abi_profile)
    vp_write_canon_field(canon, r.c_abi_outcome.to_string())
    vp_write_canon_field(canon, r.c_abi_outcome_name)
    canon.write_string("\n")
  }
  @codec.sha256_hex(vp_ascii_bytes(canon.to_string()))
}

///|
fn vp_slice_string(s : String, start : Int, end_excl : Int) -> String {
  let sb = StringBuilder(capacity=end_excl - start)
  for i = start; i < end_excl; i = i + 1 {
    sb.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn vp_find_substr(haystack : String, needle : String, from : Int) -> Int {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return from
  }
  if from < 0 || from + nlen > hlen {
    return -1
  }
  for i = from; i <= hlen - nlen; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        matched = false
        break
      }
    }
    if matched {
      return i
    }
  }
  -1
}

///|
/// Portable exact parser for `ProfileVerifyResult::to_json_string()` output
/// (`{"outcome":"...","code":<int>,"reason":"..."}`) requiring zero `@json` import
/// so all 4 MoonBit targets (`native`, `wasm-gc`, `wasm`, `js`) parse identically.
fn vp_parse_verify_hex_json(s : String) -> Result[(String, Int, String), String] {
  let p1 = "{\"outcome\":\""
  let p2 = "\",\"code\":"
  let p3 = ",\"reason\":\""
  let p4 = "\"}"
  if vp_find_substr(s, p1, 0) != 0 {
    return Err("Missing outcome prefix in verify_profile_hex_json output: " + s)
  }
  let i2 = vp_find_substr(s, p2, p1.length())
  if i2 < 0 {
    return Err("Missing code key in verify_profile_hex_json output: " + s)
  }
  let outcome = vp_slice_string(s, p1.length(), i2)
  let code_start = i2 + p2.length()
  let i3 = vp_find_substr(s, p3, code_start)
  if i3 <= code_start {
    return Err("Missing reason key in verify_profile_hex_json output: " + s)
  }
  let mut code_val = 0
  for i = code_start; i < i3; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu < 48 || cu > 57 {
      return Err("Non-digit code in verify_profile_hex_json output: " + s)
    }
    code_val = code_val * 10 + (cu - 48)
  }
  let reason_start = i3 + p3.length()
  let end_idx = s.length() - p4.length()
  if end_idx < reason_start || vp_find_substr(s, p4, end_idx) != end_idx {
    return Err("Missing closing suffix in verify_profile_hex_json output: " + s)
  }
  let reason = vp_slice_string(s, reason_start, end_idx)
  Ok((outcome, code_val, reason))
}

///|
fn vp_outcome_label(o : ProfileVerifyOutcome) -> String {
  match o {
    Valid => "Valid"
    InvalidSignature => "InvalidSignature"
    MalformedInputError => "MalformedInputError"
  }
}

///|
fn vp_eval_precedence_row(
  row : VpPinnedPrecedenceRow,
) -> (String, Int, String, VerifyStageSnapshot) {
  if row.api == "verify_profile_hex_json" {
    verify_stage_counters_reset()
    let jstr = verify_profile_hex_json(
      row.profile_id,
      row.pubkey_hex,
      row.digest_hex,
      row.sig_hex,
    )
    let snap = verify_stage_counters_snapshot()
    match vp_parse_verify_hex_json(jstr) {
      Ok((o, c, r)) => return (o, c, r, snap)
      Err(e) => abort(e)
    }
  }
  let pk = vp_must_hex(row.pubkey_hex)
  let dig = vp_must_hex(row.digest_hex)
  let sig = vp_must_hex(row.sig_hex)
  if row.api == "verify_schnorr_secp256k1" {
    verify_stage_counters_reset()
    let out = verify_schnorr_secp256k1(pk, dig, sig)
    let snap = verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", snap)
      InvalidSignature(r) =>
        return ("InvalidSignature", 4003, r.reason_code(), snap)
      MalformedInputError(d) =>
        return ("MalformedInputError", d.code().code(), d.reason_code(), snap)
    }
  }
  if row.api == "verify_schnorr_secp256k1_bip340" {
    verify_stage_counters_reset()
    let out = verify_schnorr_secp256k1_bip340(pk, dig, sig)
    let snap = verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", snap)
      InvalidSignature(r) => return ("InvalidSignature", 4003, r, snap)
      MalformedInputError(c, r) =>
        return ("MalformedInputError", c.code(), r, snap)
    }
  }
  if row.api == "verify_core_secp256k1" {
    let q = match @curve.AffinePointSecp256k1::from_sec1_bytes(pk) {
      Ok(pt) => pt
      Err(_) => abort("Bad core k1 fixture pubkey")
    }
    let d32 = @codec.CanonicalReader::new(dig).read_digest32() catch {
      _ => abort("Bad core k1 fixture digest")
    }
    let r = @field.FnSecp256k1::from_be_bytes(vp_slice_bytes(sig, 0, 32)).unwrap()
    let s = @field.FnSecp256k1::from_be_bytes(vp_slice_bytes(sig, 32, 32)).unwrap()
    let pol : LowSPolicy = if row.profile == "CoreSecp256k1StrictLowS" {
      StrictLowS
    } else {
      AllowHighS
    }
    verify_stage_counters_reset()
    let out = verify_core_secp256k1(q, d32, r, s, pol)
    let snap = verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", snap)
      Invalid(reason) =>
        return ("InvalidSignature", 4003, reason.reason_code(), snap)
    }
  }
  if row.api == "verify_core_p256" {
    let q = match @curve.AffinePointP256::from_sec1_bytes(pk) {
      Ok(pt) => pt
      Err(_) => abort("Bad core p256 fixture pubkey")
    }
    let d32 = @codec.CanonicalReader::new(dig).read_digest32() catch {
      _ => abort("Bad core p256 fixture digest")
    }
    let r = @field.FnP256::from_be_bytes(vp_slice_bytes(sig, 0, 32)).unwrap()
    let s = @field.FnP256::from_be_bytes(vp_slice_bytes(sig, 32, 32)).unwrap()
    let pol : LowSPolicy = if row.profile == "CoreP256StrictLowS" {
      StrictLowS
    } else {
      AllowHighS
    }
    verify_stage_counters_reset()
    let out = verify_core_p256(q, d32, r, s, pol)
    let snap = verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", snap)
      Invalid(reason) =>
        return ("InvalidSignature", 4003, reason.reason_code(), snap)
    }
  }
  if row.api == "verify_secp256k1_cip49" {
    verify_stage_counters_reset()
    let out = verify_secp256k1_cip49(pk, dig, sig)
    let snap = verify_stage_counters_snapshot()
    match out {
      Valid => return ("Valid", 0, "Valid", snap)
      InvalidSignature(r) => return ("InvalidSignature", 4003, r, snap)
      MalformedInputError(c, r) =>
        return ("MalformedInputError", c.code(), r, snap)
    }
  }
  verify_stage_counters_reset()
  let res : ProfileVerifyResult = match row.api {
    "verify_secp256k1_cip49_typed" =>
      verify_secp256k1_cip49_typed(pk, dig, sig).to_profile_result()
    "verify_secp256k1_bitcoin_der" =>
      verify_secp256k1_bitcoin_der(pk, dig, sig)
    "verify_secp256k1_der" => verify_secp256k1_der(pk, dig, sig)
    "verify_p256_der" => verify_p256_der(pk, dig, sig)
    "verify_p256_fips_custody" => verify_p256_fips_custody(pk, dig, sig)
    "verify_secp256k1_p1363" => verify_secp256k1_p1363(pk, dig, sig)
    "verify_p256_p1363" => verify_p256_p1363(pk, dig, sig)
    "verify_profile" => verify_profile(row.profile_id, pk, dig, sig)
    "verify_profile_typed" => {
      let prof = match EcdsaProfile::parse(row.profile_id) {
        Ok(p) => p
        Err(_) => abort("Bad profile_id for verify_profile_typed: " + row.profile_id)
      }
      verify_profile_typed(prof, pk, dig, sig).to_result()
    }
    _ => abort("Unknown API in pinned precedence matrix: " + row.api)
  }
  let snap = verify_stage_counters_snapshot()
  (vp_outcome_label(res.outcome()), res.code().code(), res.reason_code(), snap)
}

///|
fn vp_contains_str(arr : Array[String], needle : String) -> Bool {
  for s in arr {
    if s == needle {
      return true
    }
  }
  false
}

///|
fn vp_check_pinned_precedence_matrix(
  rows : Array[VpPinnedPrecedenceRow],
  executed_targets : Array[String],
  c_abi_coverage : String,
  expected_sha : String,
  flip_key_sig_order_on_id : String,
  inject_extra_decomp_on_id : String,
  inject_extra_fallback_on_id : String,
) -> Result[Int, String] {
  if c_abi_coverage != "native_only" {
    return Err("Expected c_abi_coverage == native_only, got: " + c_abi_coverage)
  }
  let live_sha = vp_compute_embedded_precedence_canonical_sha256(
    rows, executed_targets, c_abi_coverage,
  )
  if live_sha != expected_sha {
    return Err(
      "Pinned precedence canonical SHA-256 mismatch: expected=" +
      expected_sha +
      " actual=" +
      live_sha,
    )
  }
  let is_native = compile_time_target_arch() is @crypto_types.TargetArch::Native
  let seen_ids : Map[String, Bool] = Map([])
  for row in rows {
    if seen_ids.contains(row.id) {
      return Err("Duplicate pinned precedence row id: " + row.id)
    }
    seen_ids.set(row.id, true)
    if row.targets.length() == 0 {
      return Err("Empty targets list on row: " + row.id)
    }
    for t in row.targets {
      if !vp_contains_str(executed_targets, t) {
        return Err("Untested target '" + t + "' declared on row: " + row.id)
      }
    }
    let (act_outcome, act_code, act_reason, raw_snap) = if row.id ==
      flip_key_sig_order_on_id {
      (
        "MalformedInputError",
        1002,
        "MalformedDerSignature",
        VerifyStageSnapshot::{
          decompress_calls: row.exp_dec,
          native_verify_calls: if is_native { row.exp_nat } else { 0 },
          native_valid_calls: if is_native { row.exp_nval } else { 0 },
          native_reject_calls: if is_native { row.exp_nrej } else { 0 },
          portable_fallback_calls: 0,
          portable_reverify_calls: if is_native { row.exp_prv } else { row.exp_nat },
          infinity_disambig_calls: if is_native { row.exp_inf } else { 0 },
        },
      )
    } else {
      vp_eval_precedence_row(row)
    }
    if act_outcome != row.exp_outcome ||
      act_code != row.exp_code ||
      act_reason != row.exp_reason {
      return Err(
        "Precedence mismatch on row " +
        row.id +
        ": expected=(" +
        row.exp_outcome +
        "," +
        row.exp_code.to_string() +
        "," +
        row.exp_reason +
        ") actual=(" +
        act_outcome +
        "," +
        act_code.to_string() +
        "," +
        act_reason +
        ")",
      )
    }
    let act_dec = raw_snap.decompress_calls +
      (if row.id == inject_extra_decomp_on_id { 1 } else { 0 })
    let act_pfb = raw_snap.portable_fallback_calls +
      (if row.id == inject_extra_fallback_on_id { 1 } else { 0 })
    let act_prv = raw_snap.portable_reverify_calls +
      (if row.id == inject_extra_fallback_on_id { 1 } else { 0 })
    if is_native {
      if act_dec != row.exp_dec ||
        act_dec > row.max_decompressions ||
        raw_snap.native_verify_calls != row.exp_nat ||
        raw_snap.native_verify_calls > row.max_native_verify_calls ||
        raw_snap.native_valid_calls != row.exp_nval ||
        raw_snap.native_reject_calls != row.exp_nrej ||
        raw_snap.native_valid_calls + raw_snap.native_reject_calls !=
        raw_snap.native_verify_calls ||
        act_pfb != row.exp_pfb ||
        act_prv != row.exp_prv ||
        act_prv > row.max_portable_reverify_calls ||
        raw_snap.infinity_disambig_calls != row.exp_inf ||
        (row.decided_before_key_use &&
          (act_dec != 0 ||
            raw_snap.native_verify_calls != 0 ||
            act_pfb != 0 ||
            act_prv != 0)) {
        return Err("Live native stage counter mismatch on row " + row.id)
      }
    } else {
      // Portable managed targets (`wasm-gc`, `wasm`, `js`):
      // - Exact decompression parity (`act_dec == row.exp_dec <= max_decompressions`)
      // - Zero native counters & zero fallback dispatches
      // - Exact portable core verify count (`act_prv == row.exp_nat`)
      // - Zero decompression / verify work on all pre-key rows
      if act_dec != row.exp_dec ||
        act_dec > row.max_decompressions ||
        raw_snap.native_verify_calls != 0 ||
        raw_snap.native_valid_calls != 0 ||
        raw_snap.native_reject_calls != 0 ||
        act_pfb != 0 ||
        act_prv != row.exp_nat ||
        raw_snap.infinity_disambig_calls != 0 ||
        (row.decided_before_key_use &&
          (act_dec != 0 ||
            raw_snap.native_verify_calls != 0 ||
            act_pfb != 0 ||
            act_prv != 0)) {
        return Err("Live portable stage counter mismatch on row " + row.id)
      }
    }
  }
  Ok(rows.length())
}

///|
test "R1-16: full 65-row pinned precedence matrix replay, canonical digest, and applicable stage counters across all 4 targets" {
  match
    vp_check_pinned_precedence_matrix(
      k_vp_pinned_precedence_rows,
      k_vp_executed_targets,
      k_vp_c_abi_coverage,
      k_vp_pinned_precedence_matrix_sha256,
      "",
      "",
      "",
    ) {
    Ok(n) => assert_eq(n, 65)
    Err(e) => abort(e)
  }
  // Negative control 1: flipped key-vs-DER precedence on secp256k1 MUST fail on all 4 targets
  match
    vp_check_pinned_precedence_matrix(
      k_vp_pinned_precedence_rows,
      k_vp_executed_targets,
      k_vp_c_abi_coverage,
      k_vp_pinned_precedence_matrix_sha256,
      "btc_der_offcurve_pk_and_bad_der",
      "",
      "",
    ) {
    Err(msg) => assert_true(msg.contains("btc_der_offcurve_pk_and_bad_der"))
    Ok(_) => abort("Negative control failed: flipped key/DER precedence accepted")
  }
  // Negative control 2: flipped key-vs-range precedence on P-256 MUST fail on all 4 targets
  match
    vp_check_pinned_precedence_matrix(
      k_vp_pinned_precedence_rows,
      k_vp_executed_targets,
      k_vp_c_abi_coverage,
      k_vp_pinned_precedence_matrix_sha256,
      "p256_der_offcurve_pk_and_r_ge_n",
      "",
      "",
    ) {
    Err(msg) => assert_true(msg.contains("p256_der_offcurve_pk_and_r_ge_n"))
    Ok(_) => abort("Negative control failed: flipped P-256 precedence accepted")
  }
  // Negative control 3: injected extra pre-key decompression MUST fail on all 4 targets
  match
    vp_check_pinned_precedence_matrix(
      k_vp_pinned_precedence_rows,
      k_vp_executed_targets,
      k_vp_c_abi_coverage,
      k_vp_pinned_precedence_matrix_sha256,
      "",
      "cip49_x_ge_p_and_bad_dig_sig",
      "",
    ) {
    Err(msg) => assert_true(msg.contains("stage counter mismatch"))
    Ok(_) => abort("Negative control failed: extra pre-key decompression accepted")
  }
  // Negative control 4: injected portable fallback MUST fail on all 4 targets
  match
    vp_check_pinned_precedence_matrix(
      k_vp_pinned_precedence_rows,
      k_vp_executed_targets,
      k_vp_c_abi_coverage,
      k_vp_pinned_precedence_matrix_sha256,
      "",
      "",
      "btc_der_valid",
    ) {
    Err(msg) => assert_true(msg.contains("stage counter mismatch"))
    Ok(_) => abort("Negative control failed: injected portable fallback accepted")
  }
  // Negative control 5: wrong canonical SHA-256 pin MUST fail on all 4 targets
  match
    vp_check_pinned_precedence_matrix(
      k_vp_pinned_precedence_rows,
      k_vp_executed_targets,
      k_vp_c_abi_coverage,
      "0000000000000000000000000000000000000000000000000000000000000000",
      "",
      "",
      "",
    ) {
    Err(msg) => assert_true(msg.contains("canonical SHA-256 mismatch"))
    Ok(_) => abort("Negative control failed: wrong SHA-256 pin accepted")
  }
  // Negative control 6: non-native_only C ABI coverage label MUST fail on all 4 targets
  match
    vp_check_pinned_precedence_matrix(
      k_vp_pinned_precedence_rows,
      k_vp_executed_targets,
      "all_targets",
      k_vp_pinned_precedence_matrix_sha256,
      "",
      "",
      "",
    ) {
    Err(msg) => assert_true(msg.contains("native_only"))
    Ok(_) => abort("Negative control failed: invalid c_abi_coverage accepted")
  }
}

///|
#cfg(target="native")
test "R1-16 (native): embedded 65-row precedence matrix matches on-disk receipts/verification-precedence-v032.json" {
  let prefixes = ["../../", "../../../", ""]
  let mut raw_opt : String? = None
  for prefix in prefixes {
    let path = prefix + "receipts/verification-precedence-v032.json"
    let content : String? = try {
      Some(@fs.read_file_to_string(path))
    } catch {
      _ => None
    }
    match content {
      Some(s) => {
        raw_opt = Some(s)
        break
      }
      None => ()
    }
  }
  let raw = match raw_opt {
    Some(s) => s
    None => abort("Could not read receipts/verification-precedence-v032.json")
  }
  let root = match (
    @json.parse(raw) catch {
      _ => abort("Failed to parse receipts/verification-precedence-v032.json")
    }
  ) {
    Object(m) => m
    _ => abort("Expected JSON object at root")
  }
  match root.get("matrix_payload_sha256") {
    Some(String(s)) => assert_eq(s, k_vp_pinned_precedence_matrix_sha256)
    _ => abort("Missing matrix_payload_sha256")
  }
  match root.get("c_abi_coverage") {
    Some(String(s)) => assert_eq(s, "native_only")
    _ => abort("Missing c_abi_coverage")
  }
  match root.get("row_count") {
    Some(Number(n, ..)) => assert_eq(n.to_int(), k_vp_pinned_precedence_rows.length())
    _ => abort("Missing row_count")
  }
  match root.get("executed_targets") {
    Some(Array(arr)) => {
      assert_eq(arr.length(), k_vp_executed_targets.length())
      for i = 0; i < arr.length(); i = i + 1 {
        match arr[i] {
          String(t) => assert_eq(t, k_vp_executed_targets[i])
          _ => abort("Expected string in executed_targets")
        }
      }
    }
    _ => abort("Missing executed_targets")
  }
}
