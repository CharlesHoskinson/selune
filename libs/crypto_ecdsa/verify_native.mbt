///|
/// Native-target single-call ECDSA verification fast path (`JASMIN-SF-020`).
/// Calls strictly public verify-only symbols defined in `libs/crypto_curve/sfj_pub_stub.c`
/// (ZERO signing, secret, comb, vault, or DIT symbols referenced or linked).

///|
extern "c" fn ffi_ecdsa_sfj_k1_verify(
  z0 : UInt64,
  z1 : UInt64,
  z2 : UInt64,
  z3 : UInt64,
  r0 : UInt64,
  r1 : UInt64,
  r2 : UInt64,
  r3 : UInt64,
  s0 : UInt64,
  s1 : UInt64,
  s2 : UInt64,
  s3 : UInt64,
  qx0 : UInt64,
  qx1 : UInt64,
  qx2 : UInt64,
  qx3 : UInt64,
  qy0 : UInt64,
  qy1 : UInt64,
  qy2 : UInt64,
  qy3 : UInt64,
) -> Int = "sfj_mbt_k1_verify_ecdsa"

///|
extern "c" fn ffi_ecdsa_sfj_p256_verify(
  z0 : UInt64,
  z1 : UInt64,
  z2 : UInt64,
  z3 : UInt64,
  r0 : UInt64,
  r1 : UInt64,
  r2 : UInt64,
  r3 : UInt64,
  s0 : UInt64,
  s1 : UInt64,
  s2 : UInt64,
  s3 : UInt64,
  qx0 : UInt64,
  qx1 : UInt64,
  qx2 : UInt64,
  qx3 : UInt64,
  qy0 : UInt64,
  qy1 : UInt64,
  qy2 : UInt64,
  qy3 : UInt64,
) -> Int = "sfj_mbt_p256_verify_ecdsa"

///|
fn verify_core_secp256k1_fast(
  q : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarSecp256k1,
  s_nz : @field.NonZeroScalarSecp256k1,
) -> EcdsaVerifyOutcome {
  let zu = @core.U256::from_digest32_be(digest)
  let ru = r_nz.to_u256()
  let su = s_nz.to_u256()
  let qxu = q.x().to_u256()
  let qyu = q.y().to_u256()
  let rc = ffi_ecdsa_sfj_k1_verify(
    zu.l0,
    zu.l1,
    zu.l2,
    zu.l3,
    ru.l0,
    ru.l1,
    ru.l2,
    ru.l3,
    su.l0,
    su.l1,
    su.l2,
    su.l3,
    qxu.l0,
    qxu.l1,
    qxu.l2,
    qxu.l3,
    qyu.l0,
    qyu.l1,
    qyu.l2,
    qyu.l3,
  )
  if rc == 0 {
    Valid
  } else {
    // Preserves exact InfinityResult vs VerifyEquationFailed distinction and non-ADX fallback.
    verify_core_secp256k1_portable(q, digest, r_nz, s_nz)
  }
}

///|
fn verify_core_p256_fast(
  q : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarP256,
  s_nz : @field.NonZeroScalarP256,
) -> EcdsaVerifyOutcome {
  let zu = @core.U256::from_digest32_be(digest)
  let ru = r_nz.to_u256()
  let su = s_nz.to_u256()
  let qxu = q.x().to_u256()
  let qyu = q.y().to_u256()
  let rc = ffi_ecdsa_sfj_p256_verify(
    zu.l0,
    zu.l1,
    zu.l2,
    zu.l3,
    ru.l0,
    ru.l1,
    ru.l2,
    ru.l3,
    su.l0,
    su.l1,
    su.l2,
    su.l3,
    qxu.l0,
    qxu.l1,
    qxu.l2,
    qxu.l3,
    qyu.l0,
    qyu.l1,
    qyu.l2,
    qyu.l3,
  )
  if rc == 0 {
    Valid
  } else {
    // Preserves exact InfinityResult vs VerifyEquationFailed distinction and non-ADX fallback.
    verify_core_p256_portable(q, digest, r_nz, s_nz)
  }
}
