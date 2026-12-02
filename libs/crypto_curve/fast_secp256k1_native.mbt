///|
/// Native-target verify-only `secp256k1` bridge (`JASMIN-SF-020` / `CAG-26`).
/// Calls strictly public verification and decompression kernels (x86-64 Jasmin
/// ADX/BMI2 with runtime CPUID fallback, or AArch64 single-TU C11).
/// ZERO secret, CT, comb, vault, signing, or DIT symbols referenced or linked.

///|
#borrow(out_y4)
extern "c" fn ffi_sfj_k1_pub_decompress(
  x0 : UInt64,
  x1 : UInt64,
  x2 : UInt64,
  x3 : UInt64,
  y_odd : Int,
  out_y4 : FixedArray[UInt64],
) -> Int = "sfj_mbt_k1_pub_decompress"

///|
extern "c" fn ffi_sfj_k1_verify_ecdsa(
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
extern "c" fn ffi_sfj_k1_verify_bip340(
  e0 : UInt64,
  e1 : UInt64,
  e2 : UInt64,
  e3 : UInt64,
  rx0 : UInt64,
  rx1 : UInt64,
  rx2 : UInt64,
  rx3 : UInt64,
  s0 : UInt64,
  s1 : UInt64,
  s2 : UInt64,
  s3 : UInt64,
  px0 : UInt64,
  px1 : UInt64,
  px2 : UInt64,
  px3 : UInt64,
  py0 : UInt64,
  py1 : UInt64,
  py2 : UInt64,
  py3 : UInt64,
) -> Int = "sfj_mbt_k1_verify_bip340"

///|
fn k1_decompress_y_fast(
  x : @field.FpSecp256k1,
  y_is_odd : Bool,
) -> @field.FpSecp256k1? {
  let xu = x.to_u256()
  let out_y : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  let rc = ffi_sfj_k1_pub_decompress(
    xu.l0,
    xu.l1,
    xu.l2,
    xu.l3,
    if y_is_odd { 1 } else { 0 },
    out_y,
  )
  if rc == 0 {
    let yu = @core.U256::from_limbs(out_y[0], out_y[1], out_y[2], out_y[3])
    match @field.FpSecp256k1::from_u256_checked(yu) {
      Ok(y) => Some(y)
      Err(_) => None
    }
  } else if rc == 1 {
    None
  } else {
    k1_decompress_y_portable(x, y_is_odd)
  }
}

///|
fn verify_x_matches_r_secp256k1_fast(
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
  r : @field.NonZeroScalarSecp256k1,
) -> VerifyXOutcome {
  match u2.to_nonzero() {
    None => verify_x_matches_r_secp256k1_portable(u1, u2, q, r)
    Some(u2_nz) => {
      let u2_inv = u2_nz.inv_public().to_fn()
      let s_fn = r.to_fn().mul(u2_inv)
      let z_fn = u1.mul(s_fn)
      let zu = z_fn.to_u256()
      let ru = r.to_u256()
      let su = s_fn.to_u256()
      let qxu = q.x.to_u256()
      let qyu = q.y.to_u256()
      let rc = ffi_sfj_k1_verify_ecdsa(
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
        Matches
      } else {
        // Preserves exact InfinityResult vs Mismatch distinction and non-ADX fallback.
        verify_x_matches_r_secp256k1_portable(u1, u2, q, r)
      }
    }
  }
}

///|
fn verify_schnorr_r_secp256k1_fast(
  s : @field.FnSecp256k1,
  neg_e : @field.FnSecp256k1,
  p : AffinePointSecp256k1,
  r_fp : @field.FpSecp256k1,
) -> VerifyXOutcome {
  if p.y.is_odd_choice().to_bool() {
    return verify_schnorr_r_secp256k1_portable(s, neg_e, p, r_fp)
  }
  let e = neg_e.neg()
  let eu = e.to_u256()
  let rxu = r_fp.to_u256()
  let su = s.to_u256()
  let pxu = p.x.to_u256()
  let pyu = p.y.to_u256()
  let rc = ffi_sfj_k1_verify_bip340(
    eu.l0,
    eu.l1,
    eu.l2,
    eu.l3,
    rxu.l0,
    rxu.l1,
    rxu.l2,
    rxu.l3,
    su.l0,
    su.l1,
    su.l2,
    su.l3,
    pxu.l0,
    pxu.l1,
    pxu.l2,
    pxu.l3,
    pyu.l0,
    pyu.l1,
    pyu.l2,
    pyu.l3,
  )
  if rc == 0 {
    Matches
  } else {
    // Preserves exact InfinityResult vs Mismatch distinction and non-ADX fallback.
    verify_schnorr_r_secp256k1_portable(s, neg_e, p, r_fp)
  }
}
