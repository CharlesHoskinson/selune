///|
/// Blackbox public-API contract tests verifying nominal type isolation,
/// `SecretScalar` encapsulation, and cross-package consumption (`ECDSA-002`).

///|
test "public API smoke: secp256k1, P-256, Fp79/Fn67, and opaque SecretScalar" {
  // secp256k1 Fp & Fn
  let a = @agentic_crypto_field.FpSecp256k1::from_u64(13UL)
  let a_inv = a.inv_ct()
  assert_eq(a.mul(a_inv), @agentic_crypto_field.FpSecp256k1::one())
  assert_eq(
    @agentic_crypto_field.FpSecp256k1::zero().inv_ct(),
    @agentic_crypto_field.FpSecp256k1::zero(),
  )

  let s_hi = @agentic_crypto_field.NonZeroScalarSecp256k1::from_u256_checked(
    @agentic_crypto_field.secp256k1_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  assert_false(@agentic_crypto_field.is_low_s_secp256k1(s_hi))
  let (s_lo, flipped) = @agentic_crypto_field.normalize_low_s_secp256k1(s_hi)
  assert_true(flipped)
  assert_true(@agentic_crypto_field.is_low_s_secp256k1(s_lo))

  // SecretScalarSecp256k1 checked strictly via sealed CT ops (zero raw escape)
  let sk = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    s_lo.to_be_bytes(),
  ).unwrap()
  let sk_nz = @agentic_crypto_field.SecretScalarSecp256k1::from_nonzero(s_lo)
  assert_true(sk.ct_eq(sk_nz).to_bool())
  assert_eq(sk.key_material_fingerprint(), sk_nz.key_material_fingerprint())
  assert_eq(sk.key_material_fingerprint().length(), 32)
  let k_smoke_k1 = sk.derive_rfc6979_k(@crypto_types.Digest32::zero()).unwrap()
  assert_true(
    @agentic_crypto_field.SecretScalarSecp256k1::ct_sign_s(
      k_smoke_k1,
      s_lo,
      sk,
      @agentic_crypto_field.FnSecp256k1::from_u64(1UL),
    )
    is Some(_),
  )

  // P-256 Fp & Fn (CIOS Montgomery hidden behind canonical boundary)
  let p_a = @agentic_crypto_field.FpP256::from_u64(17UL)
  assert_eq(p_a.mul(p_a.inv_ct()), @agentic_crypto_field.FpP256::one())
  assert_eq(p_a.to_u256(), @core.U256::from_u64(17UL))
  let p_s = @agentic_crypto_field.NonZeroScalarP256::from_u256_checked(
    @agentic_crypto_field.p256_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  let (p_lo, p_flipped) = @agentic_crypto_field.normalize_low_s_p256(p_s)
  assert_true(p_flipped)
  assert_true(@agentic_crypto_field.is_low_s_p256(p_lo))
  let p_sk = @agentic_crypto_field.SecretScalarP256::from_nonzero(p_lo)
  let p_sk_bytes = @agentic_crypto_field.SecretScalarP256::from_be_bytes(
    p_lo.to_be_bytes(),
  ).unwrap()
  assert_true(p_sk.ct_eq(p_sk_bytes).to_bool())
  assert_eq(
    p_sk.key_material_fingerprint(),
    p_sk_bytes.key_material_fingerprint(),
  )
  let k_smoke_p2 = p_sk.derive_rfc6979_k(@crypto_types.Digest32::zero()).unwrap()
  assert_true(
    @agentic_crypto_field.SecretScalarP256::ct_sign_s(
      k_smoke_p2,
      p_lo,
      p_sk,
      @agentic_crypto_field.FnP256::from_u64(1UL),
    )
    is Some(_),
  )

  // Digest32 bits2int crossing
  let z = @crypto_types.Digest32::zero()
  assert_eq(
    @agentic_crypto_field.bits2int_mod_n_secp256k1(z),
    @agentic_crypto_field.FnSecp256k1::zero(),
  )
  assert_eq(
    @agentic_crypto_field.bits2int_mod_n_p256(z),
    @agentic_crypto_field.FnP256::zero(),
  )

  // Toy Fp79 / Fn67
  let x75 = @agentic_crypto_field.Fp79::from_int_checked(75).unwrap()
  assert_eq(@agentic_crypto_field.fp79_to_fn67(x75).to_int(), 8)
}

///|
test "public API: Bones 1, 4a & 5a (nominal Fe9*, LowSScalar* quotient, SecretScalar* CT ops)" {
  // Bone 1: nominal Fe9Secp256k1 & Fe9P256 same-curve roundtrips + table isolation
  let k1_fe = @agentic_crypto_field.fe9_secp_zero()
  let k1_fp = @agentic_crypto_field.FpSecp256k1::from_u64(42UL)
  @agentic_crypto_field.fe9_secp_from_fp(k1_fe, k1_fp)
  let k1_tbl = @agentic_crypto_field.Fe9TableSecp256k1::new(2)
  assert_true(k1_tbl.store_from(0, k1_fe))
  let k1_out = @agentic_crypto_field.fe9_secp_zero()
  assert_true(k1_tbl.load_into(0, k1_out))
  assert_eq(@agentic_crypto_field.fe9_secp_to_fp(k1_out), k1_fp)

  let p2_fe = @agentic_crypto_field.fe9_p256_zero()
  let p2_fp = @agentic_crypto_field.FpP256::from_u64(99UL)
  @agentic_crypto_field.fe9_p256_from_fp(p2_fe, p2_fp)
  let p2_tbl = @agentic_crypto_field.Fe9TableP256::new(2)
  assert_true(p2_tbl.store_from(1, p2_fe))
  let p2_out = @agentic_crypto_field.fe9_p256_zero()
  assert_true(p2_tbl.load_into(1, p2_out))
  assert_eq(@agentic_crypto_field.fe9_p256_to_fp(p2_out), p2_fp)

  // Bone 4a: LowSScalar* checked admission & split quotient section q(j(x)) = (x, false)
  let k1_hi = @agentic_crypto_field.NonZeroScalarSecp256k1::from_u256_checked(
    @agentic_crypto_field.secp256k1_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  assert_true(
    @agentic_crypto_field.LowSScalarSecp256k1::from_nonzero_checked(k1_hi)
    is None,
  )
  let (k1_q, k1_flipped) = @agentic_crypto_field.normalize_low_s_typed_secp256k1(
    k1_hi,
  )
  assert_true(k1_flipped)
  assert_true(k1_q.is_low_s())
  let (k1_qj, k1_qj_flipped) = @agentic_crypto_field.normalize_low_s_typed_secp256k1(
    k1_q.as_nonzero(),
  )
  assert_eq(k1_qj, k1_q)
  assert_false(k1_qj_flipped)

  let p2_hi = @agentic_crypto_field.NonZeroScalarP256::from_u256_checked(
    @agentic_crypto_field.p256_half_n().wrapping_add(@core.U256::one()),
  ).unwrap()
  assert_true(
    @agentic_crypto_field.LowSScalarP256::from_nonzero_checked(p2_hi) is None,
  )
  let (p2_q, p2_flipped) = @agentic_crypto_field.normalize_low_s_typed_p256(p2_hi)
  assert_true(p2_flipped)
  assert_true(p2_q.is_low_s())
  let (p2_qj, p2_qj_flipped) = @agentic_crypto_field.normalize_low_s_typed_p256(
    p2_q.as_nonzero(),
  )
  assert_eq(p2_qj, p2_q)
  assert_false(p2_qj_flipped)

  // Bone 5a: SecretScalar* CT signing with zero raw scalar escape
  let d_k1 = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(7UL).to_be_bytes(),
  ).unwrap()
  let k_k1 = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(11UL).to_be_bytes(),
  ).unwrap()
  let r_k1 = @agentic_crypto_field.NonZeroScalarSecp256k1::from_u256_checked(
    @core.U256::from_u64(5UL),
  ).unwrap()
  let z_k1 = @agentic_crypto_field.FnSecp256k1::from_u64(19UL)
  // s = 11^{-1} * (19 + 5 * 7) = 11^{-1} * 54 => 11 * s == 54 mod n
  let s_k1 = @agentic_crypto_field.SecretScalarSecp256k1::ct_sign_s(
    k_k1,
    r_k1,
    d_k1,
    z_k1,
  ).unwrap()
  assert_eq(
    s_k1.to_fn().mul(@agentic_crypto_field.FnSecp256k1::from_u64(11UL)),
    @agentic_crypto_field.FnSecp256k1::from_u64(54UL),
  )

  let d_p2 = @agentic_crypto_field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(7UL).to_be_bytes(),
  ).unwrap()
  let k_p2 = @agentic_crypto_field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(11UL).to_be_bytes(),
  ).unwrap()
  let r_p2 = @agentic_crypto_field.NonZeroScalarP256::from_u256_checked(
    @core.U256::from_u64(5UL),
  ).unwrap()
  let z_p2 = @agentic_crypto_field.FnP256::from_u64(19UL)
  let s_p2 = @agentic_crypto_field.SecretScalarP256::ct_sign_s(
    k_p2,
    r_p2,
    d_p2,
    z_p2,
  ).unwrap()
  assert_eq(
    s_p2.to_fn().mul(@agentic_crypto_field.FnP256::from_u64(11UL)),
    @agentic_crypto_field.FnP256::from_u64(54UL),
  )
}

///|
test "public API: Gate 5A SecretScalar* derive_rfc6979_k, key_material_fingerprint, and Fe9Table memmove" {
  let x_rfc = @core.U256::from_hex_be(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  ).unwrap().to_be_bytes()
  let dig_sample = @crypto_types.Digest32::from_bytes(
    @core.U256::from_hex_be(
      "af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf",
    ).unwrap().to_be_bytes(),
  ).unwrap()

  // P-256 RFC 6979 A.2.5 "sample" KAT through opaque SecretScalarP256::ct_eq
  let d_p2 = @agentic_crypto_field.SecretScalarP256::from_be_bytes(x_rfc).unwrap()
  let k_p2 = d_p2.derive_rfc6979_k(dig_sample).unwrap()
  let want_k_p2 = @agentic_crypto_field.SecretScalarP256::from_be_bytes(
    @core.U256::from_hex_be(
      "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60",
    ).unwrap().to_be_bytes(),
  ).unwrap()
  assert_true(k_p2.ct_eq(want_k_p2).to_bool())

  // secp256k1 priv=1 "sample" KAT through opaque SecretScalarSecp256k1::ct_eq
  let d_k1 = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::one().to_be_bytes(),
  ).unwrap()
  let k_k1 = d_k1.derive_rfc6979_k(dig_sample).unwrap()
  let want_k_k1 = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_hex_be(
      "0f23d7a2ba580b716ff2a03d43e26b3148eea2eb3a1fc6e7abf7cef3877b35be",
    ).unwrap().to_be_bytes(),
  ).unwrap()
  assert_true(k_k1.ct_eq(want_k_k1).to_bool())

  // key_material_fingerprint cross-curve commitment parity & length
  let d_k1_rfc = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    x_rfc,
  ).unwrap()
  let fp_p2 = d_p2.key_material_fingerprint()
  let fp_k1 = d_k1_rfc.key_material_fingerprint()
  assert_eq(fp_p2.length(), 32)
  assert_eq(fp_p2, fp_k1)
  assert_not_eq(fp_k1, d_k1.key_material_fingerprint())

  // Fe9Table overlapping right-shift copy_range_from through public API
  let tbl = @agentic_crypto_field.Fe9TableSecp256k1::new(5)
  let fe = @agentic_crypto_field.fe9_secp_zero()
  for i = 0; i < 5; i = i + 1 {
    @agentic_crypto_field.fe9_secp_from_fp(
      fe,
      @agentic_crypto_field.FpSecp256k1::from_u64((i + 10).to_uint64()),
    )
    assert_true(tbl.store_from(i, fe))
  }
  assert_true(tbl.copy_range_from(2, tbl, 0, 3))
  let expect_vals : Array[UInt64] = [10UL, 11UL, 10UL, 11UL, 12UL]
  for i = 0; i < 5; i = i + 1 {
    assert_true(tbl.load_into(i, fe))
    assert_eq(
      @agentic_crypto_field.fe9_secp_to_fp(fe),
      @agentic_crypto_field.FpSecp256k1::from_u64(expect_vals[i]),
    )
  }
}

///|
test "public API: mutating returned addition-chain copies cannot corrupt schedules or inv_ct" {
  // Reference scalar inverses prior to schedule mutation attempts
  let k1_x = @agentic_crypto_field.FnSecp256k1::from_u64(13UL)
  let k1_inv_before = k1_x.inv_ct()
  assert_eq(k1_x.mul(k1_inv_before), @agentic_crypto_field.FnSecp256k1::one())
  let k1_sk = @agentic_crypto_field.SecretScalarSecp256k1::from_be_bytes(
    @core.U256::from_u64(13UL).to_be_bytes(),
  ).unwrap()
  let k1_sk_inv_before = k1_sk.ct_inv()

  let p2_x = @agentic_crypto_field.FnP256::from_u64(17UL)
  let p2_inv_before = p2_x.inv_ct()
  assert_eq(p2_x.mul(p2_inv_before), @agentic_crypto_field.FnP256::one())
  let p2_sk = @agentic_crypto_field.SecretScalarP256::from_be_bytes(
    @core.U256::from_u64(17UL).to_be_bytes(),
  ).unwrap()
  let p2_sk_inv_before = p2_sk.ct_inv()

  // Capture pristine snapshots of all six public schedule getters
  let orig_k1_n = @agentic_crypto_field.secp256k1_n_inv_chain()
  let orig_p2_n = @agentic_crypto_field.p256_n_inv_chain()
  let orig_k1_p = @agentic_crypto_field.secp256k1_p_inv_chain()
  let orig_k1_sq = @agentic_crypto_field.secp256k1_sqrt_chain()
  let orig_p2_p = @agentic_crypto_field.p256_p_inv_chain()
  let orig_p2_sq = @agentic_crypto_field.p256_sqrt_chain()

  // Aggressively corrupt detached ops arrays from every getter (out-of-bounds slots,
  // extra ops, and full clearing): neither the returned AdditionChain nor cached schedules change
  let poison_op = @agentic_crypto_field.ChainOp::Sqr(999, 999, 999)
  let poison_mul = @agentic_crypto_field.ChainOp::Mul(999, 999, 999)

  let m_k1_n = @agentic_crypto_field.secp256k1_n_inv_chain()
  let m_k1_n_ops = m_k1_n.ops()
  m_k1_n_ops[0] = poison_op
  m_k1_n_ops.push(poison_mul)
  let m_k1_n_clear = m_k1_n.ops()
  m_k1_n_clear.clear()
  assert_eq(m_k1_n, orig_k1_n)
  assert_eq(m_k1_n.ops(), orig_k1_n.ops())
  assert_eq(m_k1_n.out_slot(), orig_k1_n.out_slot())

  let m_p2_n = @agentic_crypto_field.p256_n_inv_chain()
  let m_p2_n_ops = m_p2_n.ops()
  m_p2_n_ops[0] = poison_op
  m_p2_n_ops.push(poison_mul)
  let m_p2_n_clear = m_p2_n.ops()
  m_p2_n_clear.clear()
  assert_eq(m_p2_n, orig_p2_n)
  assert_eq(m_p2_n.out_slot(), orig_p2_n.out_slot())

  let m_k1_p = @agentic_crypto_field.secp256k1_p_inv_chain()
  let m_k1_p_ops = m_k1_p.ops()
  m_k1_p_ops[0] = poison_op
  m_k1_p_ops.clear()
  assert_eq(m_k1_p, orig_k1_p)

  let m_k1_sq = @agentic_crypto_field.secp256k1_sqrt_chain()
  let m_k1_sq_ops = m_k1_sq.ops()
  m_k1_sq_ops[0] = poison_op
  m_k1_sq_ops.clear()
  assert_eq(m_k1_sq, orig_k1_sq)

  let m_p2_p = @agentic_crypto_field.p256_p_inv_chain()
  let m_p2_p_ops = m_p2_p.ops()
  m_p2_p_ops[0] = poison_op
  m_p2_p_ops.clear()
  assert_eq(m_p2_p, orig_p2_p)

  let m_p2_sq = @agentic_crypto_field.p256_sqrt_chain()
  let m_p2_sq_ops = m_p2_sq.ops()
  m_p2_sq_ops[0] = poison_op
  m_p2_sq_ops.clear()
  assert_eq(m_p2_sq, orig_p2_sq)

  // Fresh getter calls remain identical to the original schedules
  assert_eq(@agentic_crypto_field.secp256k1_n_inv_chain(), orig_k1_n)
  assert_eq(@agentic_crypto_field.p256_n_inv_chain(), orig_p2_n)
  assert_eq(@agentic_crypto_field.secp256k1_p_inv_chain(), orig_k1_p)
  assert_eq(@agentic_crypto_field.secp256k1_sqrt_chain(), orig_k1_sq)
  assert_eq(@agentic_crypto_field.p256_p_inv_chain(), orig_p2_p)
  assert_eq(@agentic_crypto_field.p256_sqrt_chain(), orig_p2_sq)

  // Subsequent constant-time scalar inversions remain uncorrupted and never abort
  let k1_inv_after = k1_x.inv_ct()
  assert_eq(k1_inv_after, k1_inv_before)
  assert_eq(k1_x.mul(k1_inv_after), @agentic_crypto_field.FnSecp256k1::one())
  assert_true(k1_sk.ct_inv().ct_eq(k1_sk_inv_before).to_bool())
  let k1_nz = @agentic_crypto_field.NonZeroScalarSecp256k1::from_fn(k1_x).unwrap()
  assert_eq(k1_nz.inv().to_fn(), k1_inv_before)

  let p2_inv_after = p2_x.inv_ct()
  assert_eq(p2_inv_after, p2_inv_before)
  assert_eq(p2_x.mul(p2_inv_after), @agentic_crypto_field.FnP256::one())
  assert_true(p2_sk.ct_inv().ct_eq(p2_sk_inv_before).to_bool())
  let p2_nz = @agentic_crypto_field.NonZeroScalarP256::from_fn(p2_x).unwrap()
  assert_eq(p2_nz.inv().to_fn(), p2_inv_before)
}

///|
test "D5 (CAG-22): Debug formatting on secret-carrying scalar types is strictly redacted" {
  let secret_u256 = @core.U256::from_limbs(
    0x1357_9BDF_2468_ACE0UL,
    0xCAFE_BABE_DEAD_BEEFUL,
    0x0123_4567_89AB_CDEFUL,
    0x0F1E_2D3C_4B5A_6978UL,
  )
  let k1_fn = @agentic_crypto_field.FnSecp256k1::from_u256_checked(secret_u256).unwrap()
  let k1_nz = @agentic_crypto_field.NonZeroScalarSecp256k1::from_fn(k1_fn).unwrap()
  let p2_fn = @agentic_crypto_field.FnP256::from_u256_checked(secret_u256).unwrap()
  let p2_nz = @agentic_crypto_field.NonZeroScalarP256::from_fn(p2_fn).unwrap()

  let s_k1_fn = @debug.to_string(k1_fn)
  let s_k1_nz = @debug.to_string(k1_nz)
  let s_p2_fn = @debug.to_string(p2_fn)
  let s_p2_nz = @debug.to_string(p2_nz)

  assert_eq(s_k1_fn, "FnSecp256k1(\"<redacted>\")")
  assert_eq(s_k1_nz, "NonZeroScalarSecp256k1(\"<redacted>\")")
  assert_eq(s_p2_fn, "FnP256(\"<redacted>\")")
  assert_eq(s_p2_nz, "NonZeroScalarP256(\"<redacted>\")")

  // Verify no limb decimal or hex representations leak into any formatted scalar
  let leak_tokens : Array[String] = [
    secret_u256.l0.to_string(),
    secret_u256.l1.to_string(),
    secret_u256.l2.to_string(),
    secret_u256.l3.to_string(),
    "13579bdf",
    "cafebabe",
    "deadbeef",
    "01234567",
    "0f1e2d3c",
    k1_fn.to_hex_be(),
    p2_fn.to_hex_be(),
  ]
  for out in [s_k1_fn, s_k1_nz, s_p2_fn, s_p2_nz] {
    assert_true(out.contains("<redacted>"))
    for tok in leak_tokens {
      assert_false(out.contains(tok))
    }
  }
}
