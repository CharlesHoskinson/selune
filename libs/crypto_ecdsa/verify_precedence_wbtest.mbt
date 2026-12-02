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
  if live_snap.native_verify_calls > 0 {
    assert_true(native_gate_passes(live_snap, 3))
    vp_assert_snapshot(live_snap, 0, 3, 1, 2, 0, 0, 1)
  } else {
    vp_assert_snapshot(live_snap, 0, 0, 0, 0, 0, 3, 0)
  }
}

///|
test "R1-16 cross-target precedence & live per-case stage counters across public APIs" {
  let k1_pub = vp_must_hex(
    "0279be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
  )
  let k1_dig = vp_must_hex(
    "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
  )
  let k1_sig64 = vp_must_hex(
    "58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d65013a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let k1_der = vp_must_hex(
    "3044022058db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d650102203a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57",
  )
  let p2_pub = vp_must_hex(
    "0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6",
  )
  let p2_dig = vp_must_hex(
    "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
  )
  let p2_der = vp_must_hex(
    "3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  let k1_off = vp_must_hex(
    "020000000000000000000000000000000000000000000000000000000000000005",
  )
  let k1_x_eq_p = vp_must_hex(
    "02fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2f",
  )
  let bad_dig = vp_must_hex("00")
  let bad_der = vp_must_hex("3000")

  // 1. Pre-key-decided invalid rows execute 0 decompressions and 0 verify calls on ALL 4 targets.
  verify_stage_counters_reset()
  assert_true(
    verify_profile_hex_json("NoSuchProfile", "zz", "zz", "zz").contains(
      "\"reason\":\"MalformedPubkeyHex\"",
    ),
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 0, 0, 0)

  verify_stage_counters_reset()
  assert_eq(
    verify_profile("NoSuchProfile", k1_pub, k1_dig, k1_der).reason_code(),
    "UnknownProfile",
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 0, 0, 0)

  verify_stage_counters_reset()
  assert_eq(
    verify_secp256k1_cip49_typed(k1_x_eq_p, bad_dig, bad_der)
    .to_profile_result()
    .reason_code(),
    "MalformedPubkey33",
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 0, 0, 0)

  verify_stage_counters_reset()
  assert_eq(
    verify_secp256k1_bitcoin_der(k1_x_eq_p, bad_dig, bad_der).reason_code(),
    "MalformedPubkey",
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 0, 0, 0, 0, 0, 0, 0)

  // 2. Compressed off-curve key executes exactly 1 decompression and 0 verify calls.
  verify_stage_counters_reset()
  assert_eq(
    verify_secp256k1_bitcoin_der(k1_off, bad_dig, bad_der).reason_code(),
    "MalformedPubkey",
  )
  vp_assert_snapshot(verify_stage_counters_snapshot(), 1, 0, 0, 0, 0, 0, 0)

  // 3. Valid CIP-49, Bitcoin DER, and P-256 DER execute exactly 1 decompression + 1 core verify.
  verify_stage_counters_reset()
  assert_true(verify_secp256k1_cip49_typed(k1_pub, k1_dig, k1_sig64).is_valid())
  let s1 = verify_stage_counters_snapshot()
  assert_eq(s1.decompress_calls, 1)
  assert_eq(s1.native_verify_calls + s1.portable_reverify_calls, 1)
  assert_eq(s1.portable_fallback_calls, 0)

  verify_stage_counters_reset()
  assert_true(verify_secp256k1_bitcoin_der(k1_pub, k1_dig, k1_der).is_valid())
  let s2 = verify_stage_counters_snapshot()
  assert_eq(s2.decompress_calls, 1)
  assert_eq(s2.native_verify_calls + s2.portable_reverify_calls, 1)
  assert_eq(s2.portable_fallback_calls, 0)

  verify_stage_counters_reset()
  assert_true(verify_p256_der(p2_pub, p2_dig, p2_der).is_valid())
  let s3 = verify_stage_counters_snapshot()
  assert_eq(s3.decompress_calls, 1)
  assert_eq(s3.native_verify_calls + s3.portable_reverify_calls, 1)
  assert_eq(s3.portable_fallback_calls, 0)
}
