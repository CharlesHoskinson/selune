///|
/// High-speed zero-allocation flat `Fe9` (`9×29-bit`) elliptic curve engine for `secp256k1`:
/// - Public verification: Jacobian `dbl-2009-l` (`2M+5S`) + `madd-2004-hmv` (`8M+3S`),
///   GLV endomorphism (`lambda`, `beta`) splitting 256-bit scalars into 128-bit halves,
///   precomputed `w=12` (`1,024` affine odd multiples) tables for `G` & `phi(G)`, inversion-free Global-Z
///   effective-affine `w=5` online tables for `Q` & pre-multiplied `phi(Q)`, 4-way Joint
///   Straus wNAF (`<= 129` doublings), and inversion-free `verify_x_matches_r_secp256k1`.
/// - Constant-time signing: 16×15 affine Comb (`240` points, `33.75 KiB` / `34,560 B`) with `12` complete
///   flat-`Fe9` RCB Alg 9 doublings + `64` unconditional CT linear scans + `64` complete
///   flat-`Fe9` RCB Alg 8 mixed additions (zero secret branches, zero secret indexing, zero `/` or `%`).

///|
/// Inversion-free ECDSA verification x-coordinate check outcome (`ECDSA-013`).
#derive(Eq, Debug)
pub(all) enum VerifyXOutcome {
  InfinityResult
  Matches
  Mismatch
}

///|
/// Package-private stage instrumentation counters for `V032-H-010` / `V032-H-013`.
/// Count `secp256k1` compressed-key decompressions, native verify FFI calls,
/// full portable re-verifications, and single-pass infinity disambiguations.
#warnings("-unused_value")
let k1_stage_decompress_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let k1_stage_native_verify_calls : Ref[Int] = { val: 0 }

///|
let k1_stage_portable_reverify_calls : Ref[Int] = { val: 0 }

///|
let k1_stage_infinity_disambig_calls : Ref[Int] = { val: 0 }

///|
/// Preallocated opaque `Fe9` scratch workspace for zero-allocation Jacobian & RCB ops.
priv struct SecpWs {
  t0 : @field.Fe9Secp256k1
  t1 : @field.Fe9Secp256k1
  t2 : @field.Fe9Secp256k1
  t3 : @field.Fe9Secp256k1
  t4 : @field.Fe9Secp256k1
  t5 : @field.Fe9Secp256k1
  t6 : @field.Fe9Secp256k1
  t7 : @field.Fe9Secp256k1
}

///|
fn SecpWs::new() -> SecpWs {
  {
    t0: @field.fe9_secp_zero(),
    t1: @field.fe9_secp_zero(),
    t2: @field.fe9_secp_zero(),
    t3: @field.fe9_secp_zero(),
    t4: @field.fe9_secp_zero(),
    t5: @field.fe9_secp_zero(),
    t6: @field.fe9_secp_zero(),
    t7: @field.fe9_secp_zero(),
  }
}

///|
fn SecpWs::wipe(self : SecpWs) -> Unit {
  @field.fe9_secp_wipe(self.t0)
  @field.fe9_secp_wipe(self.t1)
  @field.fe9_secp_wipe(self.t2)
  @field.fe9_secp_wipe(self.t3)
  @field.fe9_secp_wipe(self.t4)
  @field.fe9_secp_wipe(self.t5)
  @field.fe9_secp_wipe(self.t6)
  @field.fe9_secp_wipe(self.t7)
}

///|
/// Jacobian doubling for `secp256k1` (`a = 0`, `dbl-2009-l`: `2M + 5S`), in-place `(rx, ry, rz)`.
fn secp_jac_dbl(
  rx : @field.Fe9Secp256k1,
  ry : @field.Fe9Secp256k1,
  rz : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> Unit {
  if @field.fe9_secp_is_zero(rz) || @field.fe9_secp_is_zero(ry) {
    @field.fe9_secp_set_u64(rx, 0UL)
    @field.fe9_secp_set_u64(ry, 1UL)
    @field.fe9_secp_set_u64(rz, 0UL)
    return
  }
  let a = ws.t0
  let b = ws.t1
  let c = ws.t2
  let d = ws.t3
  let e = ws.t4
  let f = ws.t5
  let tmp = ws.t6

  // A = X1^2, B = Y1^2, C = B^2
  @field.fe9_secp_sqr(a, rx)
  @field.fe9_secp_sqr(b, ry)
  @field.fe9_secp_sqr(c, b)
  // D = 2 * ((X1 + B)^2 - A - C) = 4 * X1 * Y1^2
  @field.fe9_secp_add(tmp, rx, b)
  @field.fe9_secp_sqr(tmp, tmp)
  @field.fe9_secp_sub(tmp, tmp, a)
  @field.fe9_secp_sub(tmp, tmp, c)
  @field.fe9_secp_dbl(d, tmp)
  // E = 3 * A, F = E^2
  @field.fe9_secp_mul3(e, a)
  @field.fe9_secp_sqr(f, e)
  // Z3 = 2 * Y1 * Z1 (compute before overwriting ry)
  @field.fe9_secp_mul(tmp, ry, rz)
  @field.fe9_secp_dbl(rz, tmp)
  // X3 = F - 2 * D
  @field.fe9_secp_dbl(tmp, d)
  @field.fe9_secp_sub(rx, f, tmp)
  // Y3 = E * (D - X3) - 8 * C
  @field.fe9_secp_sub(tmp, d, rx)
  @field.fe9_secp_mul(ry, e, tmp)
  @field.fe9_secp_mul8(tmp, c)
  @field.fe9_secp_sub(ry, ry, tmp)
}

///|
/// Mixed Jacobian + Affine addition (`madd-2004-hmv`: `8M + 3S`, only 7 linear ops)
/// with exact edge-case handling.
fn secp_jac_add_mixed(
  rx : @field.Fe9Secp256k1,
  ry : @field.Fe9Secp256k1,
  rz : @field.Fe9Secp256k1,
  qx : @field.Fe9Secp256k1,
  qy : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> Unit {
  if @field.fe9_secp_is_zero(rz) {
    @field.fe9_secp_copy(rx, qx)
    @field.fe9_secp_copy(ry, qy)
    @field.fe9_secp_set_u64(rz, 1UL)
    return
  }
  let z1z1 = ws.t0
  let u2 = ws.t1
  let s2 = ws.t2
  let h = ws.t3
  let r = ws.t4
  let hh = ws.t5
  let hhh = ws.t6
  let tmp = ws.t7

  @field.fe9_secp_sqr(z1z1, rz)
  @field.fe9_secp_mul(u2, qx, z1z1)
  @field.fe9_secp_mul(tmp, rz, z1z1)
  @field.fe9_secp_mul(s2, qy, tmp)
  @field.fe9_secp_sub(h, u2, rx)
  @field.fe9_secp_sub(r, s2, ry)

  if @field.fe9_secp_is_zero(h) {
    if @field.fe9_secp_is_zero(r) {
      secp_jac_dbl(rx, ry, rz, ws)
    } else {
      @field.fe9_secp_set_u64(rx, 0UL)
      @field.fe9_secp_set_u64(ry, 1UL)
      @field.fe9_secp_set_u64(rz, 0UL)
    }
    return
  }

  @field.fe9_secp_sqr(hh, h)
  @field.fe9_secp_mul(hhh, h, hh)
  // Reuse u2 as V = X1 * HH
  @field.fe9_secp_mul(u2, rx, hh)
  // Z3 = Z1 * H
  @field.fe9_secp_mul(rz, rz, h)
  // X3 = r^2 - HHH - 2*V
  @field.fe9_secp_sqr(tmp, r)
  @field.fe9_secp_sub(tmp, tmp, hhh)
  @field.fe9_secp_dbl(z1z1, u2)
  @field.fe9_secp_sub(rx, tmp, z1z1)
  // Y3 = r * (V - X3) - Y1 * HHH
  @field.fe9_secp_sub(tmp, u2, rx)
  @field.fe9_secp_mul(s2, r, tmp)
  @field.fe9_secp_mul(tmp, ry, hhh)
  @field.fe9_secp_sub(ry, s2, tmp)
}

///|
/// Global-Z scaled mixed addition (`9M + 3S`): adds true-affine `(gx, gy)` (`Z = 1`)
/// to `(rx, ry, rz)` living on the `Z_global`-isomorphic curve (`Z_true = rz * zg`),
/// keeping the output on the same `Z_global`-isomorphic curve (ZERO field inversions).
fn secp_jac_add_mixed_zscaled(
  rx : @field.Fe9Secp256k1,
  ry : @field.Fe9Secp256k1,
  rz : @field.Fe9Secp256k1,
  gx : @field.Fe9Secp256k1,
  gy : @field.Fe9Secp256k1,
  zg : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> Unit {
  if @field.fe9_secp_is_zero(rz) {
    let z2 = ws.t0
    let z3 = ws.t1
    @field.fe9_secp_sqr(z2, zg)
    @field.fe9_secp_mul(z3, z2, zg)
    @field.fe9_secp_mul(rx, gx, z2)
    @field.fe9_secp_mul(ry, gy, z3)
    @field.fe9_secp_set_u64(rz, 1UL)
    return
  }
  let az = ws.t0
  let az2 = ws.t1
  let u2 = ws.t2
  let s2 = ws.t3
  let h = ws.t4
  let r = ws.t5
  let hh = ws.t6
  let hhh = ws.t7

  @field.fe9_secp_mul(az, rz, zg)
  @field.fe9_secp_sqr(az2, az)
  @field.fe9_secp_mul(u2, gx, az2)
  @field.fe9_secp_mul(s2, az, az2)
  @field.fe9_secp_mul(s2, gy, s2)
  @field.fe9_secp_sub(h, u2, rx)
  @field.fe9_secp_sub(r, s2, ry)

  if @field.fe9_secp_is_zero(h) {
    if @field.fe9_secp_is_zero(r) {
      secp_jac_dbl(rx, ry, rz, ws)
    } else {
      @field.fe9_secp_set_u64(rx, 0UL)
      @field.fe9_secp_set_u64(ry, 1UL)
      @field.fe9_secp_set_u64(rz, 0UL)
    }
    return
  }

  @field.fe9_secp_sqr(hh, h)
  @field.fe9_secp_mul(hhh, h, hh)
  // Reuse u2 as V = X1 * HH, az as tmp
  @field.fe9_secp_mul(u2, rx, hh)
  @field.fe9_secp_mul(rz, rz, h)
  @field.fe9_secp_sqr(az, r)
  @field.fe9_secp_sub(az, az, hhh)
  @field.fe9_secp_dbl(az2, u2)
  @field.fe9_secp_sub(rx, az, az2)
  @field.fe9_secp_sub(az, u2, rx)
  @field.fe9_secp_mul(s2, r, az)
  @field.fe9_secp_mul(az, ry, hhh)
  @field.fe9_secp_sub(ry, s2, az)
}

///|
/// General Jacobian + Jacobian addition (`add-2007-bl`: `11M + 5S`), storing into `(rx, ry, rz)`.
fn secp_jac_add(
  rx : @field.Fe9Secp256k1,
  ry : @field.Fe9Secp256k1,
  rz : @field.Fe9Secp256k1,
  x2 : @field.Fe9Secp256k1,
  y2 : @field.Fe9Secp256k1,
  z2 : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> Unit {
  if @field.fe9_secp_is_zero(rz) {
    @field.fe9_secp_copy(rx, x2)
    @field.fe9_secp_copy(ry, y2)
    @field.fe9_secp_copy(rz, z2)
    return
  }
  if @field.fe9_secp_is_zero(z2) {
    return
  }
  let z1z1 = ws.t0
  let z2z2 = ws.t1
  let u1 = ws.t2
  let u2 = ws.t3
  let s1 = ws.t4
  let s2 = ws.t5
  let h = ws.t6
  let r = ws.t7

  @field.fe9_secp_sqr(z1z1, rz)
  @field.fe9_secp_sqr(z2z2, z2)
  @field.fe9_secp_mul(u1, rx, z2z2)
  @field.fe9_secp_mul(u2, x2, z1z1)
  @field.fe9_secp_mul(s1, z2, z2z2)
  @field.fe9_secp_mul(s1, ry, s1)
  @field.fe9_secp_mul(s2, rz, z1z1)
  @field.fe9_secp_mul(s2, y2, s2)
  @field.fe9_secp_sub(h, u2, u1)
  @field.fe9_secp_sub(r, s2, s1)

  if @field.fe9_secp_is_zero(h) {
    if @field.fe9_secp_is_zero(r) {
      secp_jac_dbl(rx, ry, rz, ws)
    } else {
      @field.fe9_secp_set_u64(rx, 0UL)
      @field.fe9_secp_set_u64(ry, 1UL)
      @field.fe9_secp_set_u64(rz, 0UL)
    }
    return
  }

  // Z3 = ((Z1 + Z2)^2 - Z1Z1 - Z2Z2) * H
  @field.fe9_secp_add(s2, rz, z2)
  @field.fe9_secp_sqr(s2, s2)
  @field.fe9_secp_sub(s2, s2, z1z1)
  @field.fe9_secp_sub(s2, s2, z2z2)
  @field.fe9_secp_mul(rz, s2, h)

  // I = (2*H)^2, J = H*I, r = 2*(S2 - S1), V = U1*I
  @field.fe9_secp_dbl(z1z1, h)
  @field.fe9_secp_sqr(z1z1, z1z1) // z1z1 = I
  @field.fe9_secp_mul(z2z2, h, z1z1) // z2z2 = J
  @field.fe9_secp_dbl(r, r) // r = 2*(S2 - S1)
  @field.fe9_secp_mul(u2, u1, z1z1) // u2 = V

  // X3 = r^2 - J - 2*V
  @field.fe9_secp_sqr(rx, r)
  @field.fe9_secp_sub(rx, rx, z2z2)
  @field.fe9_secp_dbl(u1, u2)
  @field.fe9_secp_sub(rx, rx, u1)

  // Y3 = r*(V - X3) - 2*S1*J
  @field.fe9_secp_sub(u1, u2, rx)
  @field.fe9_secp_mul(ry, r, u1)
  @field.fe9_secp_mul(u1, s1, z2z2)
  @field.fe9_secp_dbl(u1, u1)
  @field.fe9_secp_sub(ry, ry, u1)
}

///|
/// Montgomery's trick batch conversion of `count` Jacobian points stored in flat
/// `jx, jy, jz` (`count * 9` each) into affine coordinates in `ax, ay`.
fn secp_batch_jac_to_affine(
  count : Int,
  jx : @field.Fe9TableSecp256k1,
  jy : @field.Fe9TableSecp256k1,
  jz : @field.Fe9TableSecp256k1,
  ax : @field.Fe9TableSecp256k1,
  ay : @field.Fe9TableSecp256k1,
  ws : SecpWs,
) -> Unit {
  if count <= 0 {
    return
  }
  let prods = @field.Fe9TableSecp256k1::new(count)
  let cur = ws.t0
  let zi = ws.t1
  let inv = ws.t2
  let zinv = ws.t3
  let z2 = ws.t4
  let z3 = ws.t5
  let px = ws.t6
  let py = ws.t7

  if !jz.load_into(0, cur) {
    abort("fe9_table_index_out_of_bounds")
  }
  if !prods.store_from(0, cur) {
    abort("fe9_table_index_out_of_bounds")
  }
  for i = 1; i < count; i = i + 1 {
    if !jz.load_into(i, zi) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_secp_mul(cur, cur, zi)
    if !prods.store_from(i, cur) {
      abort("fe9_table_index_out_of_bounds")
    }
  }

  @field.fe9_secp_inv_public(inv, cur)

  for i = count - 1; i >= 1; i = i - 1 {
    if !prods.load_into(i - 1, cur) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_secp_mul(zinv, inv, cur)
    if !jz.load_into(i, zi) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_secp_mul(inv, inv, zi)

    @field.fe9_secp_sqr(z2, zinv)
    @field.fe9_secp_mul(z3, z2, zinv)
    if !jx.load_into(i, px) {
      abort("fe9_table_index_out_of_bounds")
    }
    if !jy.load_into(i, py) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_secp_mul(px, px, z2)
    @field.fe9_secp_mul(py, py, z3)
    if !ax.store_from(i, px) {
      abort("fe9_table_index_out_of_bounds")
    }
    if !ay.store_from(i, py) {
      abort("fe9_table_index_out_of_bounds")
    }
  }

  @field.fe9_secp_sqr(z2, inv)
  @field.fe9_secp_mul(z3, z2, inv)
  if !jx.load_into(0, px) {
    abort("fe9_table_index_out_of_bounds")
  }
  if !jy.load_into(0, py) {
    abort("fe9_table_index_out_of_bounds")
  }
  @field.fe9_secp_mul(px, px, z2)
  @field.fe9_secp_mul(py, py, z3)
  if !ax.store_from(0, px) {
    abort("fe9_table_index_out_of_bounds")
  }
  if !ay.store_from(0, py) {
    abort("fe9_table_index_out_of_bounds")
  }
}

// ============================================================================
// GLV Endomorphism Constants & Babai Decomposition (`secp256k1`)
// ============================================================================

///|
fn make_secp_beta_fe9() -> @field.Fe9Secp256k1 {
  let out = @field.fe9_secp_zero()
  @field.fe9_secp_from_u256(
    out,
    @core.U256::from_limbs(
      0xC139_6C28_7195_01EEUL,
      0x9CF0_4975_12F5_8995UL,
      0x6E64_479E_AC34_34E9UL,
      0x7AE9_6A2B_657C_0710UL,
    ),
  )
  out
}

///|
let k_secp_beta_fe9 : @field.Fe9Secp256k1 = make_secp_beta_fe9()

///|
let k_secp_glv_lam : @field.FnSecp256k1 = @field.FnSecp256k1::from_u256_checked(
  @core.U256::from_limbs(
    0xDF02_967C_1B23_BD72UL,
    0x122E_22EA_2081_6678UL,
    0xA526_1C02_8812_645AUL,
    0x5363_AD4C_C05C_30E0UL,
  ),
).unwrap()

///|
let k_secp_glv_mb1 : @field.FnSecp256k1 = @field.FnSecp256k1::from_u256_checked(
  @core.U256::from_limbs(
    0x6F54_7FA9_0ABF_E4C3UL,
    0xE443_7ED6_010E_8828UL,
    0UL,
    0UL,
  ),
).unwrap()

///|
let k_secp_glv_b2 : @field.FnSecp256k1 = @field.FnSecp256k1::from_u256_checked(
  @core.U256::from_limbs(
    0xE86C_90E4_9284_EB15UL,
    0x3086_D221_A7D4_6BCDUL,
    0UL,
    0UL,
  ),
).unwrap()

///|
let k_secp_glv_g1 : @core.U256 = @core.U256::from_limbs(
  0xE893_209A_45DB_B031UL,
  0x3DAA_8A14_71E8_CA7FUL,
  0xE86C_90E4_9284_EB15UL,
  0x3086_D221_A7D4_6BCDUL,
)

///|
let k_secp_glv_g2 : @core.U256 = @core.U256::from_limbs(
  0x1571_B4AE_8AC4_7F71UL,
  0x2212_08AC_9DF5_06C6UL,
  0x6F54_7FA9_0ABF_E4C4UL,
  0xE443_7ED6_010E_8828UL,
)

///|
/// Exact rounded `((a * b) + 2^383) >> 384` for 256-bit `a, b` (zero `/` or `%`, ZERO heap allocations).
fn mul_shift_384(a : @core.U256, b : @core.U256) -> @core.U256 {
  let m32 = 0xFFFF_FFFFUL
  let a0 = a.l0 & m32
  let a1 = a.l0 >> 32
  let a2 = a.l1 & m32
  let a3 = a.l1 >> 32
  let a4 = a.l2 & m32
  let a5 = a.l2 >> 32
  let a6 = a.l3 & m32
  let a7 = a.l3 >> 32

  let b0 = b.l0 & m32
  let b1 = b.l0 >> 32
  let b2 = b.l1 & m32
  let b3 = b.l1 >> 32
  let b4 = b.l2 & m32
  let b5 = b.l2 >> 32
  let b6 = b.l3 & m32
  let b7 = b.l3 >> 32

  // Column-wise 32-bit schoolbook accumulation: each column splits products into
  // lo (< 2^37) and hi (< 2^35) so carries stay strictly < 2^36 with zero overflow.
  let mut carry = 0UL

  // col 0
  let p00 = a0 * b0
  carry = (p00 >> 32) + ((p00 & m32) >> 32)

  // col 1
  let p01 = a0 * b1
  let p10 = a1 * b0
  let lo1 = carry + (p01 & m32) + (p10 & m32)
  carry = (p01 >> 32) + (p10 >> 32) + (lo1 >> 32)

  // col 2
  let p02 = a0 * b2
  let p11 = a1 * b1
  let p20 = a2 * b0
  let lo2 = carry + (p02 & m32) + (p11 & m32) + (p20 & m32)
  carry = (p02 >> 32) + (p11 >> 32) + (p20 >> 32) + (lo2 >> 32)

  // col 3
  let p03 = a0 * b3
  let p12 = a1 * b2
  let p21 = a2 * b1
  let p30 = a3 * b0
  let lo3 = carry + (p03 & m32) + (p12 & m32) + (p21 & m32) + (p30 & m32)
  carry = (p03 >> 32) + (p12 >> 32) + (p21 >> 32) + (p30 >> 32) + (lo3 >> 32)

  // col 4
  let p04 = a0 * b4
  let p13 = a1 * b3
  let p22 = a2 * b2
  let p31 = a3 * b1
  let p40 = a4 * b0
  let lo4 = carry +
    (p04 & m32) +
    (p13 & m32) +
    (p22 & m32) +
    (p31 & m32) +
    (p40 & m32)
  carry = (p04 >> 32) +
    (p13 >> 32) +
    (p22 >> 32) +
    (p31 >> 32) +
    (p40 >> 32) +
    (lo4 >> 32)

  // col 5
  let p05 = a0 * b5
  let p14 = a1 * b4
  let p23 = a2 * b3
  let p32 = a3 * b2
  let p41 = a4 * b1
  let p50 = a5 * b0
  let lo5 = carry +
    (p05 & m32) +
    (p14 & m32) +
    (p23 & m32) +
    (p32 & m32) +
    (p41 & m32) +
    (p50 & m32)
  carry = (p05 >> 32) +
    (p14 >> 32) +
    (p23 >> 32) +
    (p32 >> 32) +
    (p41 >> 32) +
    (p50 >> 32) +
    (lo5 >> 32)

  // col 6
  let p06 = a0 * b6
  let p15 = a1 * b5
  let p24 = a2 * b4
  let p33 = a3 * b3
  let p42 = a4 * b2
  let p51 = a5 * b1
  let p60 = a6 * b0
  let lo6 = carry +
    (p06 & m32) +
    (p15 & m32) +
    (p24 & m32) +
    (p33 & m32) +
    (p42 & m32) +
    (p51 & m32) +
    (p60 & m32)
  carry = (p06 >> 32) +
    (p15 >> 32) +
    (p24 >> 32) +
    (p33 >> 32) +
    (p42 >> 32) +
    (p51 >> 32) +
    (p60 >> 32) +
    (lo6 >> 32)

  // col 7
  let p07 = a0 * b7
  let p16 = a1 * b6
  let p25 = a2 * b5
  let p34 = a3 * b4
  let p43 = a4 * b3
  let p52 = a5 * b2
  let p61 = a6 * b1
  let p70 = a7 * b0
  let lo7 = carry +
    (p07 & m32) +
    (p16 & m32) +
    (p25 & m32) +
    (p34 & m32) +
    (p43 & m32) +
    (p52 & m32) +
    (p61 & m32) +
    (p70 & m32)
  carry = (p07 >> 32) +
    (p16 >> 32) +
    (p25 >> 32) +
    (p34 >> 32) +
    (p43 >> 32) +
    (p52 >> 32) +
    (p61 >> 32) +
    (p70 >> 32) +
    (lo7 >> 32)

  // col 8
  let p17 = a1 * b7
  let p26 = a2 * b6
  let p35 = a3 * b5
  let p44 = a4 * b4
  let p53 = a5 * b3
  let p62 = a6 * b2
  let p71 = a7 * b1
  let lo8 = carry +
    (p17 & m32) +
    (p26 & m32) +
    (p35 & m32) +
    (p44 & m32) +
    (p53 & m32) +
    (p62 & m32) +
    (p71 & m32)
  carry = (p17 >> 32) +
    (p26 >> 32) +
    (p35 >> 32) +
    (p44 >> 32) +
    (p53 >> 32) +
    (p62 >> 32) +
    (p71 >> 32) +
    (lo8 >> 32)

  // col 9
  let p27 = a2 * b7
  let p36 = a3 * b6
  let p45 = a4 * b5
  let p54 = a5 * b4
  let p63 = a6 * b3
  let p72 = a7 * b2
  let lo9 = carry +
    (p27 & m32) +
    (p36 & m32) +
    (p45 & m32) +
    (p54 & m32) +
    (p63 & m32) +
    (p72 & m32)
  carry = (p27 >> 32) +
    (p36 >> 32) +
    (p45 >> 32) +
    (p54 >> 32) +
    (p63 >> 32) +
    (p72 >> 32) +
    (lo9 >> 32)

  // col 10
  let p37 = a3 * b7
  let p46 = a4 * b6
  let p55 = a5 * b5
  let p64 = a6 * b4
  let p73 = a7 * b3
  let lo10 = carry +
    (p37 & m32) +
    (p46 & m32) +
    (p55 & m32) +
    (p64 & m32) +
    (p73 & m32)
  carry = (p37 >> 32) +
    (p46 >> 32) +
    (p55 >> 32) +
    (p64 >> 32) +
    (p73 >> 32) +
    (lo10 >> 32)

  // col 11 (round bit is bit 31)
  let p47 = a4 * b7
  let p56 = a5 * b6
  let p65 = a6 * b5
  let p74 = a7 * b4
  let lo11 = carry + (p47 & m32) + (p56 & m32) + (p65 & m32) + (p74 & m32)
  let rbit = (lo11 >> 31) & 1UL
  carry = (p47 >> 32) + (p56 >> 32) + (p65 >> 32) + (p74 >> 32) + (lo11 >> 32)

  // col 12
  let p57 = a5 * b7
  let p66 = a6 * b6
  let p75 = a7 * b5
  let lo12 = carry + (p57 & m32) + (p66 & m32) + (p75 & m32)
  let w0 = (lo12 & m32) + rbit
  carry = (p57 >> 32) + (p66 >> 32) + (p75 >> 32) + (lo12 >> 32)

  // col 13
  let p67 = a6 * b7
  let p76 = a7 * b6
  let lo13 = carry + (p67 & m32) + (p76 & m32)
  let w1 = (lo13 & m32) + (w0 >> 32)
  carry = (p67 >> 32) + (p76 >> 32) + (lo13 >> 32)

  // col 14
  let p77 = a7 * b7
  let lo14 = carry + (p77 & m32)
  let w2 = (lo14 & m32) + (w1 >> 32)
  carry = (p77 >> 32) + (lo14 >> 32)

  // col 15
  let w3 = carry + (w2 >> 32)
  let l0 = (w0 & m32) | ((w1 & m32) << 32)
  let l1 = (w2 & m32) | ((w3 & m32) << 32)
  let l2 = w3 >> 32
  @core.U256::from_limbs(l0, l1, l2, 0UL)
}

///|
/// Decompose `k in [0, n - 1]` into `(neg1, abs1, neg2, abs2)` such that
/// `((-1)^neg1 * abs1) + ((-1)^neg2 * abs2) * lambda == k (mod n)` with `abs1, abs2 < 2^128`.
fn glv_split_secp256k1(
  k : @field.FnSecp256k1,
) -> (Bool, @core.U256, Bool, @core.U256) {
  let k_u = k.to_u256()
  let c1_u = mul_shift_384(k_u, k_secp_glv_g1)
  let c2_u = mul_shift_384(k_u, k_secp_glv_g2)
  let c1 = @field.FnSecp256k1::from_u256_checked(c1_u).unwrap()
  let c2 = @field.FnSecp256k1::from_u256_checked(c2_u).unwrap()

  let r2 = c1.mul(k_secp_glv_mb1).sub(c2.mul(k_secp_glv_b2))
  let r1 = k.sub(r2.mul(k_secp_glv_lam))

  let half_n = @field.secp256k1_half_n()
  let r1_u = r1.to_u256()
  let (neg1, abs1) = if @core.ct_lt_u256(half_n, r1_u).to_bool() {
    (true, r1.neg().to_u256())
  } else {
    (false, r1_u)
  }
  let r2_u = r2.to_u256()
  let (neg2, abs2) = if @core.ct_lt_u256(half_n, r2_u).to_bool() {
    (true, r2.neg().to_u256())
  } else {
    (false, r2_u)
  }
  (neg1, abs1, neg2, abs2)
}

///|
/// Encode non-negative 256-bit `k` into width-`w` signed wNAF digits in `out[0..max_len-1]`.
/// Returns `highest_bit_index + 1` (0 if `k == 0`). Zero `/` or `%`.
fn wnaf_encode_u256(
  k : @core.U256,
  w : Int,
  out : FixedArray[Int],
) -> Int {
  let mut k0 = k.l0
  let mut k1 = k.l1
  let mut k2 = k.l2
  let mut k3 = k.l3
  let two_w = 1 << w
  let half = two_w >> 1
  let mask_w = (two_w - 1).to_uint64()
  let mut i = 0
  while k0 != 0UL || k1 != 0UL || k2 != 0UL || k3 != 0UL {
    if (k0 & 1UL) == 1UL {
      let d_u = (k0 & mask_w).to_int()
      if d_u >= half {
        let d = d_u - two_w
        out[i] = d
        // k += (-d)
        let add_v = (-d).to_uint64()
        let s0 = k0 + add_v
        if s0 < k0 {
          let s1 = k1 + 1UL
          k1 = s1
          if s1 == 0UL {
            let s2 = k2 + 1UL
            k2 = s2
            if s2 == 0UL {
              k3 = k3 + 1UL
            }
          }
        }
        k0 = s0
      } else {
        out[i] = d_u
        k0 = k0 - d_u.to_uint64()
      }
    } else {
      out[i] = 0
    }
    k0 = (k0 >> 1) | (k1 << 63)
    k1 = (k1 >> 1) | (k2 << 63)
    k2 = (k2 >> 1) | (k3 << 63)
    k3 = k3 >> 1
    i = i + 1
  }
  i
}

// ============================================================================
// Precomputed Static Tables for secp256k1 (Initialized ONCE lazily!)
// ============================================================================

///|
/// Window width for precomputed `G` & `phi(G)` affine odd-multiples tables (`2^(w-2) = 1024` points).
const SECP_G_WNAF_W : Int = 12

///|
const SECP_G_TABLE_SIZE : Int = 1024

///|
priv struct SecpPrecompTables {
  /// w=12 odd multiples of G: [G, 3G, ..., 2047G] (1024 affine points, built lazily at init)
  g_x : @field.Fe9TableSecp256k1
  g_y : @field.Fe9TableSecp256k1
  /// w=12 odd multiples of phi(G) = (beta*Gx, Gy) (shares g_y!)
  phig_x : @field.Fe9TableSecp256k1
  /// CT 16×15 affine Comb: T[g][d-1] = d * 2^(16*g) * G (240 points, 33.75 KiB / 34,560 B)
  comb_x : @field.Fe9TableSecp256k1
  comb_y : @field.Fe9TableSecp256k1
}

///|
/// Build a 16×15 affine Comb table `T[g][d-1] = d * 2^(16*g) * G` (240 points)
/// for an arbitrary generator `(gx, gy)` on `y^2 = x^3 + b mod p_secp256k1`.
/// Handles degenerate `Z == 0` slots (possible only on small-order test subgroups `ord <= 15`)
/// by substituting `Z = 1` in the Montgomery batch product and storing `(0, 0)` for those slots.
fn build_secp_comb_table_for_gen(
  gx : @field.Fe9Secp256k1,
  gy : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> (@field.Fe9TableSecp256k1, @field.Fe9TableSecp256k1) {
  let comb_jx = @field.Fe9TableSecp256k1::new(240)
  let comb_jy = @field.Fe9TableSecp256k1::new(240)
  let comb_jz = @field.Fe9TableSecp256k1::new(240)
  let is_inf = FixedArray::make(240, false)
  let base_x = @field.fe9_secp_zero()
  let base_y = @field.fe9_secp_zero()
  let base_z = @field.fe9_secp_zero()
  let dx = @field.fe9_secp_zero()
  let dy = @field.fe9_secp_zero()
  let dz = @field.fe9_secp_zero()
  let one_fe = @field.fe9_secp_zero()
  @field.fe9_secp_set_u64(one_fe, 1UL)
  @field.fe9_secp_copy(base_x, gx)
  @field.fe9_secp_copy(base_y, gy)
  @field.fe9_secp_set_u64(base_z, 1UL)

  let mut any_inf = false
  for g = 0; g < 16; g = g + 1 {
    if g > 0 {
      for _step = 0; _step < 16; _step = _step + 1 {
        secp_jac_dbl(base_x, base_y, base_z, ws)
      }
    }
    @field.fe9_secp_copy(dx, base_x)
    @field.fe9_secp_copy(dy, base_y)
    @field.fe9_secp_copy(dz, base_z)
    let g_base = g * 15
    if @field.fe9_secp_is_zero(dz) {
      any_inf = true
      is_inf[g_base] = true
      if !comb_jx.store_from(g_base, @field.fe9_secp_zero()) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !comb_jy.store_from(g_base, @field.fe9_secp_zero()) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !comb_jz.store_from(g_base, one_fe) {
        abort("fe9_table_index_out_of_bounds")
      }
    } else {
      if !comb_jx.store_from(g_base, dx) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !comb_jy.store_from(g_base, dy) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !comb_jz.store_from(g_base, dz) {
        abort("fe9_table_index_out_of_bounds")
      }
    }
    for d = 1; d < 15; d = d + 1 {
      secp_jac_add(dx, dy, dz, base_x, base_y, base_z, ws)
      let idx = g_base + d
      if @field.fe9_secp_is_zero(dz) {
        any_inf = true
        is_inf[idx] = true
        if !comb_jx.store_from(idx, @field.fe9_secp_zero()) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !comb_jy.store_from(idx, @field.fe9_secp_zero()) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !comb_jz.store_from(idx, one_fe) {
          abort("fe9_table_index_out_of_bounds")
        }
      } else {
        if !comb_jx.store_from(idx, dx) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !comb_jy.store_from(idx, dy) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !comb_jz.store_from(idx, dz) {
          abort("fe9_table_index_out_of_bounds")
        }
      }
    }
  }
  let comb_x = @field.Fe9TableSecp256k1::new(240)
  let comb_y = @field.Fe9TableSecp256k1::new(240)
  secp_batch_jac_to_affine(240, comb_jx, comb_jy, comb_jz, comb_x, comb_y, ws)
  if any_inf {
    let z = @field.fe9_secp_zero()
    for i = 0; i < 240; i = i + 1 {
      if is_inf[i] {
        if !comb_x.store_from(i, z) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !comb_y.store_from(i, z) {
          abort("fe9_table_index_out_of_bounds")
        }
      }
    }
  }
  (comb_x, comb_y)
}

///|
/// Compute Jacobian `2Q = (dx, dy, dz)` from affine `Q = (q0x, q0y, 1)` (`a = 0, Z = 1`: `1M + 5S`).
fn secp_dbl_affine(
  dx : @field.Fe9Secp256k1,
  dy : @field.Fe9Secp256k1,
  dz : @field.Fe9Secp256k1,
  q0x : @field.Fe9Secp256k1,
  q0y : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> Unit {
  let a = ws.t0
  let b = ws.t1
  let c = ws.t2
  let d = ws.t3
  let e = ws.t4
  let f = ws.t5
  let tmp = ws.t6
  @field.fe9_secp_sqr(a, q0x)
  @field.fe9_secp_sqr(b, q0y)
  @field.fe9_secp_sqr(c, b)
  @field.fe9_secp_add(tmp, q0x, b)
  @field.fe9_secp_sqr(tmp, tmp)
  @field.fe9_secp_sub(tmp, tmp, a)
  @field.fe9_secp_sub(tmp, tmp, c)
  @field.fe9_secp_dbl(d, tmp)
  @field.fe9_secp_mul3(e, a)
  @field.fe9_secp_sqr(f, e)
  @field.fe9_secp_dbl(dz, q0y)
  @field.fe9_secp_dbl(tmp, d)
  @field.fe9_secp_sub(dx, f, tmp)
  @field.fe9_secp_sub(tmp, d, dx)
  @field.fe9_secp_mul(dy, e, tmp)
  @field.fe9_secp_mul8(tmp, c)
  @field.fe9_secp_sub(dy, dy, tmp)
}

///|
/// Build `count >= 2` effective-affine odd multiples `[Q, 3Q, ..., (2*count - 1)Q]`
/// sharing ONE common `z_global` via Co-Z forward steps (`5M + 2S` per point) and
/// suffix-product rescaling — ZERO field inversions!
/// Returns `false` only if a degenerate `Z == 0` occurs (impossible on prime-order `secp256k1`).
fn secp_build_odd_multiples_globalz(
  q0x : @field.Fe9Secp256k1,
  q0y : @field.Fe9Secp256k1,
  count : Int,
  out_x : @field.Fe9TableSecp256k1,
  out_y : @field.Fe9TableSecp256k1,
  z_global : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> Bool {
  if count < 2 || @field.fe9_secp_is_zero(q0y) {
    return false
  }
  let px = @field.fe9_secp_zero()
  let py = @field.fe9_secp_zero()
  let dx = @field.fe9_secp_zero()
  let dy = @field.fe9_secp_zero()
  let rzr = @field.Fe9TableSecp256k1::new(count)

  // 1. Compute 2Q = (dx, dy, z2q) from affine Q = (q0x, q0y, 1)
  secp_dbl_affine(dx, dy, z_global, q0x, q0y, ws)

  // 2. Rescale Q to share z2q: P = (q0x * z2q^2, q0y * z2q^3)
  let z2 = ws.t0
  let z3 = ws.t1
  @field.fe9_secp_sqr(z2, z_global)
  @field.fe9_secp_mul(z3, z2, z_global)
  @field.fe9_secp_mul(px, q0x, z2)
  @field.fe9_secp_mul(py, q0y, z3)

  // 3. Co-Z forward steps: P_i = (2i+1)Q, D = 2Q updated to share Z_i = Z_{i-1} * h_i
  let h = ws.t0
  let r = ws.t1
  let hh = ws.t2
  let hhh = ws.t3
  let u1 = ws.t4
  let s1 = ws.t5
  let t6 = ws.t6
  let t7 = ws.t7
  for i = 1; i < count; i = i + 1 {
    @field.fe9_secp_sub(h, dx, px)
    if @field.fe9_secp_is_zero(h) {
      return false
    }
    @field.fe9_secp_sub(r, dy, py)
    @field.fe9_secp_sqr(hh, h)
    @field.fe9_secp_mul(hhh, h, hh)
    @field.fe9_secp_mul(u1, px, hh)
    @field.fe9_secp_mul(s1, py, hhh)
    if i == 1 {
      // (u1, s1) is 1Q already scaled to Z_1 = z2q * h_1 (shares Z_1 with 3Q!)
      if !out_x.store_from(0, u1) || !out_y.store_from(0, s1) {
        return false
      }
    }
    @field.fe9_secp_sqr(t6, r)
    @field.fe9_secp_sub(t6, t6, hhh)
    @field.fe9_secp_dbl(t7, u1)
    @field.fe9_secp_sub(px, t6, t7)
    @field.fe9_secp_sub(t6, u1, px)
    @field.fe9_secp_mul(t7, r, t6)
    @field.fe9_secp_sub(py, t7, s1)
    if !out_x.store_from(i, px) ||
      !out_y.store_from(i, py) ||
      !rzr.store_from(i, h) {
      return false
    }
    if i + 1 < count {
      // dx * hh == u1 + hhh (zero-mul update of 2Q's x-coordinate!)
      @field.fe9_secp_add(dx, u1, hhh)
      @field.fe9_secp_mul(dy, dy, hhh)
    }
  }

  // 4. Backward suffix-product scaling bringing out[0..count-2] to common Z_global
  let zs = ws.t0
  let zs2 = ws.t1
  let zs3 = ws.t2
  let hk = ws.t3
  if count == 2 {
    if !rzr.load_into(1, hk) {
      return false
    }
    @field.fe9_secp_mul(z_global, z_global, hk)
  } else {
    if !rzr.load_into(count - 1, zs) {
      return false
    }
    for k = count - 2; k >= 1; k = k - 1 {
      @field.fe9_secp_sqr(zs2, zs)
      @field.fe9_secp_mul(zs3, zs2, zs)
      if !out_x.load_into(k, px) || !out_y.load_into(k, py) {
        return false
      }
      @field.fe9_secp_mul(px, px, zs2)
      @field.fe9_secp_mul(py, py, zs3)
      if !out_x.store_from(k, px) || !out_y.store_from(k, py) {
        return false
      }
      if k == 1 {
        // out[0] shares Z_1 with out[1] -> reuse zs2, zs3 directly!
        if !out_x.load_into(0, px) || !out_y.load_into(0, py) {
          return false
        }
        @field.fe9_secp_mul(px, px, zs2)
        @field.fe9_secp_mul(py, py, zs3)
        if !out_x.store_from(0, px) || !out_y.store_from(0, py) {
          return false
        }
      } else {
        if !rzr.load_into(k, hk) {
          return false
        }
        @field.fe9_secp_mul(zs, zs, hk)
      }
    }
    if !rzr.load_into(1, hk) {
      return false
    }
    @field.fe9_secp_mul(zs, zs, hk)
    @field.fe9_secp_mul(z_global, z_global, zs)
  }
  true
}

///|
/// Build `count >= 2` true-affine odd multiples `[G, 3G, ..., (2*count - 1)G]`
/// via Co-Z forward steps + ONE SafeGCD30 inversion folded into the backward pass.
/// Returns `false` on any rejected bounded table read/write or degenerate `y == 0` / `h == 0`
/// input fault (`V032-H-012`, `C02-F05`).
fn secp_build_odd_multiples_affine(
  q0x : @field.Fe9Secp256k1,
  q0y : @field.Fe9Secp256k1,
  count : Int,
  out_x : @field.Fe9TableSecp256k1,
  out_y : @field.Fe9TableSecp256k1,
  ws : SecpWs,
) -> Bool {
  if count < 2 || @field.fe9_secp_is_zero(q0y) {
    return false
  }
  if !out_x.store_from(0, q0x) || !out_y.store_from(0, q0y) {
    return false
  }
  let px = @field.fe9_secp_zero()
  let py = @field.fe9_secp_zero()
  let dx = @field.fe9_secp_zero()
  let dy = @field.fe9_secp_zero()
  let z_prod = @field.fe9_secp_zero()
  let rzr = @field.Fe9TableSecp256k1::new(count)

  // 2Q from affine Q (Z = 1)
  secp_dbl_affine(dx, dy, z_prod, q0x, q0y, ws)

  let z2 = ws.t0
  let z3 = ws.t1
  @field.fe9_secp_sqr(z2, z_prod)
  @field.fe9_secp_mul(z3, z2, z_prod)
  @field.fe9_secp_mul(px, q0x, z2)
  @field.fe9_secp_mul(py, q0y, z3)

  let h = ws.t0
  let r = ws.t1
  let hh = ws.t2
  let hhh = ws.t3
  let u1 = ws.t4
  let s1 = ws.t5
  let t6 = ws.t6
  let t7 = ws.t7
  for i = 1; i < count; i = i + 1 {
    @field.fe9_secp_sub(h, dx, px)
    if @field.fe9_secp_is_zero(h) {
      return false
    }
    @field.fe9_secp_sub(r, dy, py)
    @field.fe9_secp_sqr(hh, h)
    @field.fe9_secp_mul(hhh, h, hh)
    @field.fe9_secp_mul(u1, px, hh)
    @field.fe9_secp_mul(s1, py, hhh)
    @field.fe9_secp_sqr(t6, r)
    @field.fe9_secp_sub(t6, t6, hhh)
    @field.fe9_secp_dbl(t7, u1)
    @field.fe9_secp_sub(px, t6, t7)
    @field.fe9_secp_sub(t6, u1, px)
    @field.fe9_secp_mul(t7, r, t6)
    @field.fe9_secp_sub(py, t7, s1)
    if !out_x.store_from(i, px) ||
      !out_y.store_from(i, py) ||
      !rzr.store_from(i, h) {
      return false
    }
    @field.fe9_secp_mul(z_prod, z_prod, h)
    if i + 1 < count {
      @field.fe9_secp_add(dx, u1, hhh)
      @field.fe9_secp_mul(dy, dy, hhh)
    }
  }

  let inv_z = ws.t0
  let iz2 = ws.t1
  let iz3 = ws.t2
  let hk = ws.t3
  @field.fe9_secp_inv_public(inv_z, z_prod)
  for k = count - 1; k >= 1; k = k - 1 {
    @field.fe9_secp_sqr(iz2, inv_z)
    @field.fe9_secp_mul(iz3, iz2, inv_z)
    if !out_x.load_into(k, px) || !out_y.load_into(k, py) {
      return false
    }
    @field.fe9_secp_mul(px, px, iz2)
    @field.fe9_secp_mul(py, py, iz3)
    if !out_x.store_from(k, px) || !out_y.store_from(k, py) {
      return false
    }
    if k > 1 {
      if !rzr.load_into(k, hk) {
        return false
      }
      @field.fe9_secp_mul(inv_z, inv_z, hk)
    }
  }
  true
}

///|
/// Checked `secp256k1` precomputation table builder (`V032-H-012`, `C02-F05`).
/// Fails closed with `Err(...)` and leaves tables unavailable on any rejected
/// bounded table write (`g_cap < g_table_size`) or invalid generator fault.
fn try_build_secp_precomp_tables(
  gx : @field.Fe9Secp256k1,
  gy : @field.Fe9Secp256k1,
  g_table_size : Int,
  g_cap : Int,
) -> Result[SecpPrecompTables, String] {
  if g_table_size < 2 || g_cap < 0 {
    return Err("secp256k1_precomp_invalid_bounds")
  }
  let ws = SecpWs::new()
  // 1. Build 1,024 odd multiples of G: [G, 3G, ..., 2047G] (w=12) via Co-Z + 1 SafeGCD30 inv
  let g_x = @field.Fe9TableSecp256k1::new(g_cap)
  let g_y = @field.Fe9TableSecp256k1::new(g_cap)
  if !secp_build_odd_multiples_affine(gx, gy, g_table_size, g_x, g_y, ws) {
    return Err("secp256k1_g_table_write_or_input_fault")
  }

  // phi(G) odd multiples = (beta * x_i, y_i) (shares g_y!)
  let phig_x = @field.Fe9TableSecp256k1::new(g_cap)
  let tmp = @field.fe9_secp_zero()
  for i = 0; i < g_table_size; i = i + 1 {
    if !g_x.load_into(i, tmp) {
      return Err("secp256k1_g_table_read_fault")
    }
    @field.fe9_secp_mul(tmp, tmp, k_secp_beta_fe9)
    if !phig_x.store_from(i, tmp) {
      return Err("secp256k1_phig_table_write_fault")
    }
  }

  // 2. Build 16×15 affine Comb table: T[g][d-1] = d * 2^(16*g) * G
  let (comb_x, comb_y) = build_secp_comb_table_for_gen(gx, gy, ws)

  Ok({ g_x, g_y, phig_x, comb_x, comb_y })
}

///|
fn build_secp_precomp_tables() -> SecpPrecompTables {
  let gx = @field.fe9_secp_zero()
  let gy = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(gx, k_secp256k1_params.g.x)
  @field.fe9_secp_from_fp(gy, k_secp256k1_params.g.y)
  match
    try_build_secp_precomp_tables(gx, gy, SECP_G_TABLE_SIZE, SECP_G_TABLE_SIZE) {
    Ok(tbls) => tbls
    Err(msg) => abort(msg)
  }
}

///|
let k_secp_tables : SecpPrecompTables = build_secp_precomp_tables()

// ============================================================================
// Fast 4-Way GLV Joint Straus wNAF Verification (`secp256k1`)
// ============================================================================

///|
/// Compute Jacobian `R = u1 * G + u2 * Q` using GLV 4-way Joint Straus wNAF
/// (`<= 129` doublings, `w=12` for G/phi(G), inversion-free Global-Z `w=5` for Q/phi(Q))
/// in flat `Fe9` scratch (stores into `rx, ry, rz`).
fn secp_verify_linear_comb_jac(
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
  rx : @field.Fe9Secp256k1,
  ry : @field.Fe9Secp256k1,
  rz : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> Unit {
  let (neg1, abs1, neg2, abs2) = glv_split_secp256k1(u1)
  let (neg3, abs3, neg4, abs4) = glv_split_secp256k1(u2)

  // Encode all 4 128-bit scalars into wNAF (w=12 for G/phi(G), w=5 for Q/phi(Q))
  let w1 = FixedArray::make(132, 0)
  let w2 = FixedArray::make(132, 0)
  let w3 = FixedArray::make(132, 0)
  let w4 = FixedArray::make(132, 0)
  let l1 = wnaf_encode_u256(abs1, SECP_G_WNAF_W, w1)
  let l2 = wnaf_encode_u256(abs2, SECP_G_WNAF_W, w2)
  let l3 = wnaf_encode_u256(abs3, 5, w3)
  let l4 = wnaf_encode_u256(abs4, 5, w4)

  let mut max_len = l1
  if l2 > max_len {
    max_len = l2
  }
  if l3 > max_len {
    max_len = l3
  }
  if l4 > max_len {
    max_len = l4
  }

  @field.fe9_secp_set_u64(rx, 0UL)
  @field.fe9_secp_set_u64(ry, 1UL)
  @field.fe9_secp_set_u64(rz, 0UL)
  if max_len == 0 {
    return
  }

  let tbl = k_secp_tables
  let px = @field.fe9_secp_zero()
  let py = @field.fe9_secp_zero()
  let has_q = l3 > 0 || l4 > 0

  if !has_q {
    for bit = max_len - 1; bit >= 0; bit = bit - 1 {
      if !@field.fe9_secp_is_zero(rz) {
        secp_jac_dbl(rx, ry, rz, ws)
      }
      let d1 = w1[bit]
      if d1 != 0 {
        let eff_neg = if d1 < 0 { !neg1 } else { neg1 }
        let idx = ((if d1 < 0 { -d1 } else { d1 }) - 1) >> 1
        if !tbl.g_x.load_into(idx, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !tbl.g_y.load_into(idx, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if eff_neg {
          @field.fe9_secp_neg(py, py)
        }
        secp_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
      let d2 = w2[bit]
      if d2 != 0 {
        let eff_neg = if d2 < 0 { !neg2 } else { neg2 }
        let idx = ((if d2 < 0 { -d2 } else { d2 }) - 1) >> 1
        if !tbl.phig_x.load_into(idx, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !tbl.g_y.load_into(idx, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if eff_neg {
          @field.fe9_secp_neg(py, py)
        }
        secp_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
    }
    return
  }

  // Build online w=5 effective-affine odd-multiples table for Q ([Q, 3Q, ..., 15Q])
  // sharing ONE common z_global with ZERO field inversions!
  let q_x = @field.Fe9TableSecp256k1::new(8)
  let q_y = @field.Fe9TableSecp256k1::new(8)
  let z_global = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(px, q.x)
  @field.fe9_secp_from_fp(py, q.y)
  let use_globalz = secp_build_odd_multiples_globalz(
    px, py, 8, q_x, q_y, z_global, ws,
  )
  if !use_globalz {
    // Defensive fallback (unreachable for prime-order secp256k1 points)
    if !q_x.store_from(0, px) {
      abort("fe9_table_index_out_of_bounds")
    }
    if !q_y.store_from(0, py) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_secp_set_u64(z_global, 1UL)
    let l3_1 = wnaf_encode_u256(abs3, 2, w3)
    let l4_1 = wnaf_encode_u256(abs4, 2, w4)
    let mut ml = l1
    if l2 > ml {
      ml = l2
    }
    if l3_1 > ml {
      ml = l3_1
    }
    if l4_1 > ml {
      ml = l4_1
    }
    for bit = ml - 1; bit >= 0; bit = bit - 1 {
      if !@field.fe9_secp_is_zero(rz) {
        secp_jac_dbl(rx, ry, rz, ws)
      }
      let d1 = w1[bit]
      if d1 != 0 {
        let eff_neg = if d1 < 0 { !neg1 } else { neg1 }
        let idx = ((if d1 < 0 { -d1 } else { d1 }) - 1) >> 1
        if !tbl.g_x.load_into(idx, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !tbl.g_y.load_into(idx, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if eff_neg {
          @field.fe9_secp_neg(py, py)
        }
        secp_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
      let d2 = w2[bit]
      if d2 != 0 {
        let eff_neg = if d2 < 0 { !neg2 } else { neg2 }
        let idx = ((if d2 < 0 { -d2 } else { d2 }) - 1) >> 1
        if !tbl.phig_x.load_into(idx, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !tbl.g_y.load_into(idx, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if eff_neg {
          @field.fe9_secp_neg(py, py)
        }
        secp_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
      let d3 = w3[bit]
      if d3 != 0 {
        let eff_neg = if d3 < 0 { !neg3 } else { neg3 }
        if !q_x.load_into(0, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !q_y.load_into(0, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if eff_neg {
          @field.fe9_secp_neg(py, py)
        }
        secp_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
      let d4 = w4[bit]
      if d4 != 0 {
        let eff_neg = if d4 < 0 { !neg4 } else { neg4 }
        if !q_x.load_into(0, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        @field.fe9_secp_mul(px, px, k_secp_beta_fe9)
        if !q_y.load_into(0, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if eff_neg {
          @field.fe9_secp_neg(py, py)
        }
        secp_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
    }
    return
  }

  // Pre-multiply phi(Q) x-coordinates ONCE (8 muls instead of ~21 muls in loop!)
  let phiq_x = @field.Fe9TableSecp256k1::new(8)
  if l4 > 0 {
    for i = 0; i < 8; i = i + 1 {
      if !q_x.load_into(i, px) {
        abort("fe9_table_index_out_of_bounds")
      }
      @field.fe9_secp_mul(px, px, k_secp_beta_fe9)
      if !phiq_x.store_from(i, px) {
        abort("fe9_table_index_out_of_bounds")
      }
    }
  }

  for bit = max_len - 1; bit >= 0; bit = bit - 1 {
    if bit < max_len - 1 {
      secp_jac_dbl(rx, ry, rz, ws)
    }
    let d1 = w1[bit]
    if d1 != 0 {
      let eff_neg = if d1 < 0 { !neg1 } else { neg1 }
      let idx = ((if d1 < 0 { -d1 } else { d1 }) - 1) >> 1
      if !tbl.g_x.load_into(idx, px) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !tbl.g_y.load_into(idx, py) {
        abort("fe9_table_index_out_of_bounds")
      }
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed_zscaled(rx, ry, rz, px, py, z_global, ws)
    }
    let d2 = w2[bit]
    if d2 != 0 {
      let eff_neg = if d2 < 0 { !neg2 } else { neg2 }
      let idx = ((if d2 < 0 { -d2 } else { d2 }) - 1) >> 1
      if !tbl.phig_x.load_into(idx, px) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !tbl.g_y.load_into(idx, py) {
        abort("fe9_table_index_out_of_bounds")
      }
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed_zscaled(rx, ry, rz, px, py, z_global, ws)
    }
    let d3 = w3[bit]
    if d3 != 0 {
      let eff_neg = if d3 < 0 { !neg3 } else { neg3 }
      let idx = ((if d3 < 0 { -d3 } else { d3 }) - 1) >> 1
      if !q_x.load_into(idx, px) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !q_y.load_into(idx, py) {
        abort("fe9_table_index_out_of_bounds")
      }
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
    let d4 = w4[bit]
    if d4 != 0 {
      let eff_neg = if d4 < 0 { !neg4 } else { neg4 }
      let idx = ((if d4 < 0 { -d4 } else { d4 }) - 1) >> 1
      if !phiq_x.load_into(idx, px) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !q_y.load_into(idx, py) {
        abort("fe9_table_index_out_of_bounds")
      }
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
  }
  // Apply final Z_global factor to return true Jacobian coordinates on secp256k1
  if !@field.fe9_secp_is_zero(rz) {
    @field.fe9_secp_mul(rz, rz, z_global)
  }
}

///|
/// Convert flat Jacobian `(rx, ry, rz)` to homogeneous `ProjectivePointSecp256k1`
/// with zero inversion: `(X*Z : Y : Z^3)` if `Z != 0`, else `(0 : 1 : 0)`.
fn secp_jac_to_projective(
  rx : @field.Fe9Secp256k1,
  ry : @field.Fe9Secp256k1,
  rz : @field.Fe9Secp256k1,
  ws : SecpWs,
) -> ProjectivePointSecp256k1 {
  if @field.fe9_secp_is_zero(rz) {
    return ProjectivePointSecp256k1::identity()
  }
  let z2 = ws.t0
  let z3 = ws.t1
  let px = ws.t2
  @field.fe9_secp_mul(px, rx, rz)
  @field.fe9_secp_sqr(z2, rz)
  @field.fe9_secp_mul(z3, z2, rz)
  {
    x: @field.fe9_secp_to_fp(px),
    y: @field.fe9_secp_to_fp(ry),
    z: @field.fe9_secp_to_fp(z3),
  }
}

///|
fn verify_x_matches_r_secp256k1_portable(
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
  r : @field.NonZeroScalarSecp256k1,
) -> VerifyXOutcome {
  k1_stage_portable_reverify_calls.val = k1_stage_portable_reverify_calls.val + 1
  let ws = SecpWs::new()
  let rx = @field.fe9_secp_zero()
  let ry = @field.fe9_secp_zero()
  let rz = @field.fe9_secp_zero()
  secp_verify_linear_comb_jac(u1, u2, q, rx, ry, rz, ws)
  if @field.fe9_secp_is_zero(rz) {
    return InfinityResult
  }
  let z2 = ws.t0
  let rf = ws.t1
  let lhs = ws.t2
  @field.fe9_secp_sqr(z2, rz)
  let r_u = r.to_u256()
  @field.fe9_secp_from_u256(rf, r_u)
  @field.fe9_secp_mul(lhs, rf, z2)
  if @field.fe9_secp_eq(rx, lhs) {
    return Matches
  }
  let r_plus_n = r_u.adc(k_secp256k1_params.n, 0UL)
  if r_plus_n.carry == 0UL &&
    @core.ct_lt_u256(r_plus_n.value, @field.secp256k1_p()).to_bool() {
    @field.fe9_secp_from_u256(rf, r_plus_n.value)
    @field.fe9_secp_mul(lhs, rf, z2)
    if @field.fe9_secp_eq(rx, lhs) {
      return Matches
    }
  }
  Mismatch
}

///|
/// Fast inversion-free `secp256k1` ECDSA verification check (`Rung 4`):
/// computes `R = u1 * G + u2 * Q` in flat `Fe9` Jacobian coordinates (or native
/// verify-only Jasmin/AArch64 kernel on `native`) and checks
/// `X == r * Z^2 (mod p)` OR (`r + n < p` AND `X == (r + n) * Z^2 (mod p)`).
/// 100% mathematically equivalent to `fp_to_fn(R.to_affine().x) == r` without `Z^{-1}`!
pub fn verify_x_matches_r_secp256k1(
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
  r : @field.NonZeroScalarSecp256k1,
) -> VerifyXOutcome {
  verify_x_matches_r_secp256k1_fast(u1, u2, q, r)
}

///|
fn verify_schnorr_r_secp256k1_portable(
  s : @field.FnSecp256k1,
  neg_e : @field.FnSecp256k1,
  p : AffinePointSecp256k1,
  r_fp : @field.FpSecp256k1,
) -> VerifyXOutcome {
  k1_stage_portable_reverify_calls.val = k1_stage_portable_reverify_calls.val + 1
  let ws = SecpWs::new()
  let rx = @field.fe9_secp_zero()
  let ry = @field.fe9_secp_zero()
  let rz = @field.fe9_secp_zero()
  secp_verify_linear_comb_jac(s, neg_e, p, rx, ry, rz, ws)
  if @field.fe9_secp_is_zero(rz) {
    return InfinityResult
  }
  let z2 = ws.t0
  let rf = ws.t1
  let lhs = ws.t2
  @field.fe9_secp_sqr(z2, rz)
  @field.fe9_secp_from_fp(rf, r_fp)
  @field.fe9_secp_mul(lhs, rf, z2)
  if !@field.fe9_secp_eq(rx, lhs) {
    return Mismatch
  }
  let z_inv = ws.t3
  let z3_inv = ws.t4
  let aff_y = ws.t5
  @field.fe9_secp_inv_public(z_inv, rz)
  @field.fe9_secp_sqr(z2, z_inv)
  @field.fe9_secp_mul(z3_inv, z2, z_inv)
  @field.fe9_secp_mul(aff_y, ry, z3_inv)
  let y_fp = @field.fe9_secp_to_fp(aff_y)
  if y_fp.is_odd_choice().to_bool() {
    Mismatch
  } else {
    Matches
  }
}

///|
/// Dispatch a native 4-code ECDSA status (`0 = SFJ_OK`, `1 = SFJ_INVALID`,
/// `2 = SFJ_RETRY`, `3 = SFJ_ERROR`, `-1 = backend unavailable`) per
/// `receipts/verification-precedence-v032.json` (`V032-H-010`, `C02-F02`).
/// Terminal statuses return immediately with zero fallback passes; ambiguous
/// statuses take at most the single matrix-specified fallback (zero re-entry
/// into native FFI). Kept pure-MoonBit for 4-target whitebox verification.
#warnings("-unused_value")
fn dispatch_k1_verify_x_native_rc(
  rc : Int,
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  u2_inv : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
  r : @field.NonZeroScalarSecp256k1,
) -> VerifyXOutcome {
  if rc == 0 {
    Matches
  } else if rc == 1 {
    if u1.to_nonzero() is None {
      return Mismatch
    }
    k1_stage_infinity_disambig_calls.val = k1_stage_infinity_disambig_calls.val +
      1
    let k_inf = u1.mul(u2_inv).neg()
    if secp_scalar_mul_base_public_fast(k_inf) ==
      ProjectivePointSecp256k1::from_affine(q) {
      InfinityResult
    } else {
      Mismatch
    }
  } else {
    verify_x_matches_r_secp256k1_portable(u1, u2, q, r)
  }
}

///|
/// Dispatch a native 4-code BIP-340 Schnorr status (`0..3`, `-1`) per
/// `receipts/verification-precedence-v032.json` (`V032-H-010`, `C02-F02`).
#warnings("-unused_value")
fn dispatch_k1_schnorr_native_rc(
  rc : Int,
  s : @field.FnSecp256k1,
  e : @field.FnSecp256k1,
  neg_e : @field.FnSecp256k1,
  p : AffinePointSecp256k1,
  r_fp : @field.FpSecp256k1,
) -> VerifyXOutcome {
  if rc == 0 {
    Matches
  } else if rc == 1 {
    match e.to_nonzero() {
      None => if s.to_nonzero() is None { InfinityResult } else { Mismatch }
      Some(e_nz) => {
        if s.to_nonzero() is None {
          return Mismatch
        }
        k1_stage_infinity_disambig_calls.val = k1_stage_infinity_disambig_calls.val +
          1
        let k_inf = s.mul(e_nz.inv_public().to_fn())
        if secp_scalar_mul_base_public_fast(k_inf) ==
          ProjectivePointSecp256k1::from_affine(p) {
          InfinityResult
        } else {
          Mismatch
        }
      }
    }
  } else {
    verify_schnorr_r_secp256k1_portable(s, neg_e, p, r_fp)
  }
}

///|
/// Fast BIP-340 Schnorr `secp256k1` verification check:
/// computes `R = [s]G + [neg_e]P` in flat `Fe9` Jacobian coordinates (or native
/// verify-only Jasmin/AArch64 kernel on `native`), checks `Z != 0`, checks
/// `X == r_fp * Z^2 (mod p)` inversion-free first, and only then recovers
/// `y_R = Y * Z^{-3} mod p` to enforce `has_even_y(R)`.
pub fn verify_schnorr_r_secp256k1(
  s : @field.FnSecp256k1,
  neg_e : @field.FnSecp256k1,
  p : AffinePointSecp256k1,
  r_fp : @field.FpSecp256k1,
) -> VerifyXOutcome {
  verify_schnorr_r_secp256k1_fast(s, neg_e, p, r_fp)
}

// ============================================================================
// Constant-Time Complete Flat-Fe9 RCB Comb for `scalar_mul_base_ct_secp256k1`
// ============================================================================

///|
/// Parameterized complete homogeneous projective doubling for `y^2 = x^3 + b`
/// (`a = 0, b3 = 3*b <= 63`, exact Renes–Costello–Batina Algorithm 9, ePrint 2015/1060)
/// in-place on opaque `Fe9` `(x, y, z)` — ZERO branches, ZERO allocations.
fn secp_rcb_dbl_ct(
  x : @field.Fe9Secp256k1,
  y : @field.Fe9Secp256k1,
  z : @field.Fe9Secp256k1,
  b3_small : UInt64,
  ws : SecpWs,
) -> Unit {
  let t0 = ws.t0
  let t1 = ws.t1
  let t2 = ws.t2
  let x3 = ws.t3
  let y3 = ws.t4
  let z3 = ws.t5

  @field.fe9_secp_sqr(t0, y)
  @field.fe9_secp_mul8(z3, t0)
  @field.fe9_secp_mul(t1, y, z)
  @field.fe9_secp_sqr(t2, z)
  @field.fe9_secp_mul_small_ct(t2, t2, b3_small)
  @field.fe9_secp_mul(x3, t2, z3)
  @field.fe9_secp_add(y3, t0, t2)
  @field.fe9_secp_mul(z3, t1, z3)
  @field.fe9_secp_mul3(t2, t2)
  @field.fe9_secp_sub(t0, t0, t2)
  @field.fe9_secp_mul(y3, t0, y3)
  @field.fe9_secp_add(y3, x3, y3)
  @field.fe9_secp_mul(t1, x, y)
  @field.fe9_secp_mul(x3, t0, t1)
  @field.fe9_secp_dbl(x, x3)
  @field.fe9_secp_copy(y, y3)
  @field.fe9_secp_copy(z, z3)
}

///|
/// Parameterized complete mixed homogeneous projective + affine addition for `y^2 = x^3 + b`
/// (`a = 0, b3 = 3*b <= 63`, exact Renes–Costello–Batina Algorithm 8, ePrint 2015/1060)
/// writing into `(ox, oy, oz)` — ZERO branches, ZERO allocations.
fn secp_rcb_add_mixed_ct(
  ox : @field.Fe9Secp256k1,
  oy : @field.Fe9Secp256k1,
  oz : @field.Fe9Secp256k1,
  x1 : @field.Fe9Secp256k1,
  y1 : @field.Fe9Secp256k1,
  z1 : @field.Fe9Secp256k1,
  x2 : @field.Fe9Secp256k1,
  y2 : @field.Fe9Secp256k1,
  b3_small : UInt64,
  ws : SecpWs,
) -> Unit {
  let t0 = ws.t0
  let t1 = ws.t1
  let t2 = ws.t2
  let t3 = ws.t3
  let t4 = ws.t4
  let x3 = ws.t5
  let y3 = ws.t6
  let z3 = ws.t7

  @field.fe9_secp_mul(t0, x1, x2)
  @field.fe9_secp_mul(t1, y1, y2)
  @field.fe9_secp_add(t3, x2, y2)
  @field.fe9_secp_add(t4, x1, y1)
  @field.fe9_secp_mul(t3, t3, t4)
  @field.fe9_secp_add(t4, t0, t1)
  @field.fe9_secp_sub(t3, t3, t4)
  @field.fe9_secp_mul(t4, y2, z1)
  @field.fe9_secp_add(t4, t4, y1)
  @field.fe9_secp_mul(y3, x2, z1)
  @field.fe9_secp_add(y3, y3, x1)
  @field.fe9_secp_mul3(t0, t0)
  @field.fe9_secp_mul_small_ct(t2, z1, b3_small)
  @field.fe9_secp_add(z3, t1, t2)
  @field.fe9_secp_sub(t1, t1, t2)
  @field.fe9_secp_mul_small_ct(y3, y3, b3_small)
  @field.fe9_secp_mul(x3, t4, y3)
  @field.fe9_secp_mul(t2, t3, t1)
  @field.fe9_secp_sub(ox, t2, x3)
  @field.fe9_secp_mul(y3, y3, t0)
  @field.fe9_secp_mul(t1, t1, z3)
  @field.fe9_secp_add(oy, t1, y3)
  @field.fe9_secp_mul(t0, t0, t3)
  @field.fe9_secp_mul(z3, z3, t4)
  @field.fe9_secp_add(oz, z3, t0)
}

///|
/// Parameterized constant-time 16×15 L1-resident affine Comb base-point scalar multiplication
/// (`240` points, `33.75 KiB` / `34,560 B`) for `y^2 = x^3 + b mod p_secp256k1` (`a = 0, b3 = 3*b <= 63`):
/// Consumes `SecretScalarSecp256k1` directly via `ct_comb_lookup` (zero raw scalar escape).
/// `12` complete RCB Alg 9 doublings + `64` unconditional 15-entry CT linear scans +
/// `64` complete RCB Alg 8 mixed additions + branchless `fe9_secp_ct_select(nib != 0)`.
/// ZERO secret branches, ZERO secret array indexing, ZERO `udiv`/`sdiv`, ZERO allocations in loop.
/// Explicitly wipes all transient secret-derived `Fe9Secp256k1` scratch buffers before returning (`CAG-24/25`).
fn secp_scalar_mul_base_comb_ct_with(
  k : @field.SecretScalarSecp256k1,
  comb_x : @field.Fe9TableSecp256k1,
  comb_y : @field.Fe9TableSecp256k1,
  b3_small : UInt64,
) -> ProjectivePointSecp256k1 {
  let ws = SecpWs::new()

  let ax = @field.fe9_secp_zero()
  let ay = @field.fe9_secp_zero()
  let az = @field.fe9_secp_zero()
  @field.fe9_secp_set_u64(ay, 1UL) // Identity (0 : 1 : 0)

  let nx = @field.fe9_secp_zero()
  let ny = @field.fe9_secp_zero()
  let nz = @field.fe9_secp_zero()
  let px = @field.fe9_secp_zero()
  let py = @field.fe9_secp_zero()

  for phase = 3; phase >= 0; phase = phase - 1 {
    if phase < 3 {
      secp_rcb_dbl_ct(ax, ay, az, b3_small, ws)
      secp_rcb_dbl_ct(ax, ay, az, b3_small, ws)
      secp_rcb_dbl_ct(ax, ay, az, b3_small, ws)
      secp_rcb_dbl_ct(ax, ay, az, b3_small, ws)
    }
    for g = 0; g < 16; g = g + 1 {
      let use_added = k.ct_comb_lookup(comb_x, comb_y, phase, g, px, py)

      // Unconditional complete RCB mixed add + branchless select if nib != 0
      secp_rcb_add_mixed_ct(nx, ny, nz, ax, ay, az, px, py, b3_small, ws)
      @field.fe9_secp_ct_select(ax, use_added, nx, ax)
      @field.fe9_secp_ct_select(ay, use_added, ny, ay)
      @field.fe9_secp_ct_select(az, use_added, nz, az)
    }
  }

  let out : ProjectivePointSecp256k1 = {
    x: @field.fe9_secp_to_fp(ax),
    y: @field.fe9_secp_to_fp(ay),
    z: @field.fe9_secp_to_fp(az),
  }
  @field.fe9_secp_wipe(ax)
  @field.fe9_secp_wipe(ay)
  @field.fe9_secp_wipe(az)
  @field.fe9_secp_wipe(nx)
  @field.fe9_secp_wipe(ny)
  @field.fe9_secp_wipe(nz)
  @field.fe9_secp_wipe(px)
  @field.fe9_secp_wipe(py)
  ws.wipe()
  out
}

///|
/// Constant-time 16×15 L1-resident affine Comb base-point scalar multiplication for `secp256k1`.
fn secp_scalar_mul_base_comb_ct(
  k : @field.SecretScalarSecp256k1,
) -> ProjectivePointSecp256k1 {
  let tbl = k_secp_tables
  secp_scalar_mul_base_comb_ct_with(
    k,
    tbl.comb_x,
    tbl.comb_y,
    k_secp256k1_params.b3_small,
  )
}

///|
/// Parameterized fast public base-point scalar multiplication `[k]G` using a 16×15 Comb table.
fn secp_scalar_mul_base_public_with(
  k : @field.FnSecp256k1,
  comb_x : @field.Fe9TableSecp256k1,
  comb_y : @field.Fe9TableSecp256k1,
) -> ProjectivePointSecp256k1 {
  let ws = SecpWs::new()
  let rx = @field.fe9_secp_zero()
  let ry = @field.fe9_secp_zero()
  let rz = @field.fe9_secp_zero()
  @field.fe9_secp_set_u64(ry, 1UL)
  let px = @field.fe9_secp_zero()
  let py = @field.fe9_secp_zero()

  let k_u = k.to_u256()
  let l0 = k_u.l0
  let l1 = k_u.l1
  let l2 = k_u.l2
  let l3 = k_u.l3

  for phase = 3; phase >= 0; phase = phase - 1 {
    if phase < 3 && !@field.fe9_secp_is_zero(rz) {
      secp_jac_dbl(rx, ry, rz, ws)
      secp_jac_dbl(rx, ry, rz, ws)
      secp_jac_dbl(rx, ry, rz, ws)
      secp_jac_dbl(rx, ry, rz, ws)
    }
    let p_shift = phase << 2
    for g = 0; g < 16; g = g + 1 {
      let limb = match g >> 2 {
        0 => l0
        1 => l1
        2 => l2
        _ => l3
      }
      let shift = ((g & 3) << 4) + p_shift
      let nib = ((limb >> shift) & 0xFUL).to_int()
      if nib != 0 {
        let idx = g * 15 + (nib - 1)
        if !comb_x.load_into(idx, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !comb_y.load_into(idx, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        secp_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
    }
  }
  secp_jac_to_projective(rx, ry, rz, ws)
}

///|
/// Fast public base-point scalar multiplication `[k]G` using the precomputed Comb table.
fn secp_scalar_mul_base_public_fast(
  k : @field.FnSecp256k1,
) -> ProjectivePointSecp256k1 {
  let tbl = k_secp_tables
  secp_scalar_mul_base_public_with(k, tbl.comb_x, tbl.comb_y)
}
