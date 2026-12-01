///|
/// High-speed zero-allocation flat `Fe9` (`9×29-bit`) elliptic curve engine for `secp256k1`:
/// - Public verification: Jacobian `dbl-2009-l` (`2M+5S`) + `madd-2007-bl` (`7M+4S`),
///   GLV endomorphism (`lambda`, `beta`) splitting 256-bit scalars into 128-bit halves,
///   precomputed `w=6` affine tables for `G` & `phi(G)`, online Montgomery-batch-inverted
///   `w=5` affine tables for `Q` & `phi(Q)`, 4-way Joint Straus wNAF (`<= 129` doublings),
///   and inversion-free `verify_x_matches_r_secp256k1` (`X == r*Z^2` or `(r+n)*Z^2`).
/// - Constant-time signing: L1-resident 16×16 affine Comb (`34.5 KiB`) with `12` complete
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
/// Mixed Jacobian + Affine addition (`madd-2007-bl`: `7M + 4S`) with exact edge-case handling.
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
  let r_half = ws.t4
  let hh = ws.t5
  let i_val = ws.t6
  let tmp = ws.t7

  @field.fe9_secp_sqr(z1z1, rz)
  @field.fe9_secp_mul(u2, qx, z1z1)
  @field.fe9_secp_mul(tmp, rz, z1z1)
  @field.fe9_secp_mul(s2, qy, tmp)
  @field.fe9_secp_sub(h, u2, rx)
  @field.fe9_secp_sub(r_half, s2, ry)

  if @field.fe9_secp_is_zero(h) {
    if @field.fe9_secp_is_zero(r_half) {
      secp_jac_dbl(rx, ry, rz, ws)
    } else {
      @field.fe9_secp_set_u64(rx, 0UL)
      @field.fe9_secp_set_u64(ry, 1UL)
      @field.fe9_secp_set_u64(rz, 0UL)
    }
    return
  }

  @field.fe9_secp_sqr(hh, h)
  @field.fe9_secp_mul_small(i_val, hh, 4UL)
  // j_val in u2 (no longer needed), r in r_half (doubled), v in s2 (no longer needed)
  @field.fe9_secp_mul(u2, h, i_val) // u2 = J = H * I
  @field.fe9_secp_dbl(r_half, r_half) // r_half = r = 2*(S2 - Y1)
  @field.fe9_secp_mul(s2, rx, i_val) // s2 = V = X1 * I

  // Z3 = (Z1 + H)^2 - Z1Z1 - HH
  @field.fe9_secp_add(tmp, rz, h)
  @field.fe9_secp_sqr(tmp, tmp)
  @field.fe9_secp_sub(tmp, tmp, z1z1)
  @field.fe9_secp_sub(rz, tmp, hh)

  // X3 = r^2 - J - 2*V
  @field.fe9_secp_sqr(tmp, r_half)
  @field.fe9_secp_sub(tmp, tmp, u2)
  @field.fe9_secp_dbl(i_val, s2)
  @field.fe9_secp_sub(rx, tmp, i_val)

  // Y3 = r * (V - X3) - 2 * Y1 * J
  @field.fe9_secp_sub(tmp, s2, rx)
  @field.fe9_secp_mul(s2, r_half, tmp)
  @field.fe9_secp_mul(tmp, ry, u2)
  @field.fe9_secp_dbl(tmp, tmp)
  @field.fe9_secp_sub(ry, s2, tmp)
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

  let _ = jz.load_into(0, cur)
  let _ = prods.store_from(0, cur)
  for i = 1; i < count; i = i + 1 {
    let _ = jz.load_into(i, zi)
    @field.fe9_secp_mul(cur, cur, zi)
    let _ = prods.store_from(i, cur)
  }

  @field.fe9_secp_inv_public(inv, cur)

  for i = count - 1; i >= 1; i = i - 1 {
    let _ = prods.load_into(i - 1, cur)
    @field.fe9_secp_mul(zinv, inv, cur)
    let _ = jz.load_into(i, zi)
    @field.fe9_secp_mul(inv, inv, zi)

    @field.fe9_secp_sqr(z2, zinv)
    @field.fe9_secp_mul(z3, z2, zinv)
    let _ = jx.load_into(i, px)
    let _ = jy.load_into(i, py)
    @field.fe9_secp_mul(px, px, z2)
    @field.fe9_secp_mul(py, py, z3)
    let _ = ax.store_from(i, px)
    let _ = ay.store_from(i, py)
  }

  @field.fe9_secp_sqr(z2, inv)
  @field.fe9_secp_mul(z3, z2, inv)
  let _ = jx.load_into(0, px)
  let _ = jy.load_into(0, py)
  @field.fe9_secp_mul(px, px, z2)
  @field.fe9_secp_mul(py, py, z3)
  let _ = ax.store_from(0, px)
  let _ = ay.store_from(0, py)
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
/// Exact rounded `((a * b) + 2^383) >> 384` for 256-bit `a, b` (zero `/` or `%`, zero allocations).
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

  // Compute exact 16-word 32-bit product p0..p15 using 32-bit schoolbook passes
  let p = FixedArray::make(16, 0UL)
  for pass = 0; pass < 8; pass = pass + 1 {
    let ai = match pass {
      0 => a0
      1 => a1
      2 => a2
      3 => a3
      4 => a4
      5 => a5
      6 => a6
      _ => a7
    }
    let mut c = 0UL
    let s0 = p.unsafe_get(pass) + ai * b0 + c
    p.unsafe_set(pass, s0 & m32)
    c = s0 >> 32
    let s1 = p.unsafe_get(pass + 1) + ai * b1 + c
    p.unsafe_set(pass + 1, s1 & m32)
    c = s1 >> 32
    let s2 = p.unsafe_get(pass + 2) + ai * b2 + c
    p.unsafe_set(pass + 2, s2 & m32)
    c = s2 >> 32
    let s3 = p.unsafe_get(pass + 3) + ai * b3 + c
    p.unsafe_set(pass + 3, s3 & m32)
    c = s3 >> 32
    let s4 = p.unsafe_get(pass + 4) + ai * b4 + c
    p.unsafe_set(pass + 4, s4 & m32)
    c = s4 >> 32
    let s5 = p.unsafe_get(pass + 5) + ai * b5 + c
    p.unsafe_set(pass + 5, s5 & m32)
    c = s5 >> 32
    let s6 = p.unsafe_get(pass + 6) + ai * b6 + c
    p.unsafe_set(pass + 6, s6 & m32)
    c = s6 >> 32
    let s7 = p.unsafe_get(pass + 7) + ai * b7 + c
    p.unsafe_set(pass + 7, s7 & m32)
    p.unsafe_set(pass + 8, s7 >> 32)
  }

  // Round bit is bit 383 = bit 31 of p[11]
  let rbit = (p.unsafe_get(11) >> 31) & 1UL
  let w0 = p.unsafe_get(12) + rbit
  let w1 = p.unsafe_get(13) + (w0 >> 32)
  let w2 = p.unsafe_get(14) + (w1 >> 32)
  let w3 = p.unsafe_get(15) + (w2 >> 32)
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
        out.unsafe_set(i, d)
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
        out.unsafe_set(i, d_u)
        k0 = k0 - d_u.to_uint64()
      }
    } else {
      out.unsafe_set(i, 0)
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
priv struct SecpPrecompTables {
  /// w=8 odd multiples of G: [G, 3G, ..., 127G] (64 affine points, 9 KiB)
  g_x : @field.Fe9TableSecp256k1
  g_y : @field.Fe9TableSecp256k1
  /// w=8 odd multiples of phi(G) = (beta*Gx, Gy) (shares g_y!)
  phig_x : @field.Fe9TableSecp256k1
  /// CT 16×15 affine Comb: T[g][d-1] = d * 2^(16*g) * G (240 points, 34.5 KiB total)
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
      let _ = comb_jx.store_from(g_base, @field.fe9_secp_zero())
      let _ = comb_jy.store_from(g_base, @field.fe9_secp_zero())
      let _ = comb_jz.store_from(g_base, one_fe)
    } else {
      let _ = comb_jx.store_from(g_base, dx)
      let _ = comb_jy.store_from(g_base, dy)
      let _ = comb_jz.store_from(g_base, dz)
    }
    for d = 1; d < 15; d = d + 1 {
      secp_jac_add(dx, dy, dz, base_x, base_y, base_z, ws)
      let idx = g_base + d
      if @field.fe9_secp_is_zero(dz) {
        any_inf = true
        is_inf[idx] = true
        let _ = comb_jx.store_from(idx, @field.fe9_secp_zero())
        let _ = comb_jy.store_from(idx, @field.fe9_secp_zero())
        let _ = comb_jz.store_from(idx, one_fe)
      } else {
        let _ = comb_jx.store_from(idx, dx)
        let _ = comb_jy.store_from(idx, dy)
        let _ = comb_jz.store_from(idx, dz)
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
        let _ = comb_x.store_from(i, z)
        let _ = comb_y.store_from(i, z)
      }
    }
  }
  (comb_x, comb_y)
}

///|
fn build_secp_precomp_tables() -> SecpPrecompTables {
  let ws = SecpWs::new()
  let gx = @field.fe9_secp_zero()
  let gy = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(gx, k_secp256k1_params.g.x)
  @field.fe9_secp_from_fp(gy, k_secp256k1_params.g.y)

  // 1. Build 64 odd multiples of G: [G, 3G, ..., 127G] (w=8)
  let g_jx = @field.Fe9TableSecp256k1::new(64)
  let g_jy = @field.Fe9TableSecp256k1::new(64)
  let g_jz = @field.Fe9TableSecp256k1::new(64)
  let dx = @field.fe9_secp_zero()
  let dy = @field.fe9_secp_zero()
  let dz = @field.fe9_secp_zero()
  @field.fe9_secp_copy(dx, gx)
  @field.fe9_secp_copy(dy, gy)
  @field.fe9_secp_set_u64(dz, 1UL)
  let _ = g_jx.store_from(0, dx)
  let _ = g_jy.store_from(0, dy)
  let _ = g_jz.store_from(0, dz)

  // Compute 2G in (two_x, two_y, two_z)
  let two_x = @field.fe9_secp_zero()
  let two_y = @field.fe9_secp_zero()
  let two_z = @field.fe9_secp_zero()
  @field.fe9_secp_copy(two_x, gx)
  @field.fe9_secp_copy(two_y, gy)
  @field.fe9_secp_set_u64(two_z, 1UL)
  secp_jac_dbl(two_x, two_y, two_z, ws)

  for i = 1; i < 64; i = i + 1 {
    secp_jac_add(dx, dy, dz, two_x, two_y, two_z, ws)
    let _ = g_jx.store_from(i, dx)
    let _ = g_jy.store_from(i, dy)
    let _ = g_jz.store_from(i, dz)
  }
  let g_x = @field.Fe9TableSecp256k1::new(64)
  let g_y = @field.Fe9TableSecp256k1::new(64)
  secp_batch_jac_to_affine(64, g_jx, g_jy, g_jz, g_x, g_y, ws)

  // phi(G) odd multiples = (beta * x_i, y_i) (shares g_y!)
  let phig_x = @field.Fe9TableSecp256k1::new(64)
  let tmp = @field.fe9_secp_zero()
  for i = 0; i < 64; i = i + 1 {
    let _ = g_x.load_into(i, tmp)
    @field.fe9_secp_mul(tmp, tmp, k_secp_beta_fe9)
    let _ = phig_x.store_from(i, tmp)
  }

  // 2. Build 16×15 affine Comb table: T[g][d-1] = d * 2^(16*g) * G
  let (comb_x, comb_y) = build_secp_comb_table_for_gen(gx, gy, ws)

  { g_x, g_y, phig_x, comb_x, comb_y }
}

///|
let k_secp_tables : SecpPrecompTables = build_secp_precomp_tables()

// ============================================================================
// Fast 4-Way GLV Joint Straus wNAF Verification (`secp256k1`)
// ============================================================================

///|
/// Compute Jacobian `R = u1 * G + u2 * Q` using GLV 4-way Joint Straus wNAF
/// (`<= 129` doublings) in flat `Fe9` scratch (stores into `rx, ry, rz`).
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

  // Encode all 4 128-bit scalars into wNAF (w=8 for G/phi(G), w=5 for Q/phi(Q))
  let w1 = FixedArray::make(132, 0)
  let w2 = FixedArray::make(132, 0)
  let w3 = FixedArray::make(132, 0)
  let w4 = FixedArray::make(132, 0)
  let l1 = wnaf_encode_u256(abs1, 8, w1)
  let l2 = wnaf_encode_u256(abs2, 8, w2)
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

  // Online w=5 affine odd-multiples table for Q ([Q, 3Q, ..., 15Q], 8 points) via 1 batch inversion
  let q_x = @field.Fe9TableSecp256k1::new(8)
  let q_y = @field.Fe9TableSecp256k1::new(8)
  let has_q = l3 > 0 || l4 > 0
  if has_q {
    let q0x = @field.fe9_secp_zero()
    let q0y = @field.fe9_secp_zero()
    @field.fe9_secp_from_fp(q0x, q.x)
    @field.fe9_secp_from_fp(q0y, q.y)
    let _ = q_x.store_from(0, q0x)
    let _ = q_y.store_from(0, q0y)

    // 2Q in Jacobian
    let two_x = @field.fe9_secp_zero()
    let two_y = @field.fe9_secp_zero()
    let two_z = @field.fe9_secp_zero()
    @field.fe9_secp_copy(two_x, q0x)
    @field.fe9_secp_copy(two_y, q0y)
    @field.fe9_secp_set_u64(two_z, 1UL)
    secp_jac_dbl(two_x, two_y, two_z, ws)

    // 3Q, 5Q, ..., 15Q (7 points to batch invert)
    let jx = @field.Fe9TableSecp256k1::new(7)
    let jy = @field.Fe9TableSecp256k1::new(7)
    let jz = @field.Fe9TableSecp256k1::new(7)
    let cx = @field.fe9_secp_zero()
    let cy = @field.fe9_secp_zero()
    let cz = @field.fe9_secp_zero()
    @field.fe9_secp_copy(cx, two_x)
    @field.fe9_secp_copy(cy, two_y)
    @field.fe9_secp_copy(cz, two_z)
    secp_jac_add_mixed(cx, cy, cz, q0x, q0y, ws)
    let _ = jx.store_from(0, cx)
    let _ = jy.store_from(0, cy)
    let _ = jz.store_from(0, cz)
    for idx = 1; idx < 7; idx = idx + 1 {
      secp_jac_add(cx, cy, cz, two_x, two_y, two_z, ws)
      let _ = jx.store_from(idx, cx)
      let _ = jy.store_from(idx, cy)
      let _ = jz.store_from(idx, cz)
    }
    let ax7 = @field.Fe9TableSecp256k1::new(7)
    let ay7 = @field.Fe9TableSecp256k1::new(7)
    secp_batch_jac_to_affine(7, jx, jy, jz, ax7, ay7, ws)
    let _ = q_x.copy_range_from(1, ax7, 0, 7)
    let _ = q_y.copy_range_from(1, ay7, 0, 7)
  }

  let tbl = k_secp_tables
  let px = @field.fe9_secp_zero()
  let py = @field.fe9_secp_zero()

  for bit = max_len - 1; bit >= 0; bit = bit - 1 {
    if !@field.fe9_secp_is_zero(rz) {
      secp_jac_dbl(rx, ry, rz, ws)
    }
    let d1 = w1.unsafe_get(bit)
    if d1 != 0 {
      let eff_neg = if d1 < 0 { !neg1 } else { neg1 }
      let idx = ((if d1 < 0 { -d1 } else { d1 }) - 1) >> 1
      let _ = tbl.g_x.load_into(idx, px)
      let _ = tbl.g_y.load_into(idx, py)
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
    let d2 = w2.unsafe_get(bit)
    if d2 != 0 {
      let eff_neg = if d2 < 0 { !neg2 } else { neg2 }
      let idx = ((if d2 < 0 { -d2 } else { d2 }) - 1) >> 1
      let _ = tbl.phig_x.load_into(idx, px)
      let _ = tbl.g_y.load_into(idx, py)
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
    let d3 = w3.unsafe_get(bit)
    if d3 != 0 {
      let eff_neg = if d3 < 0 { !neg3 } else { neg3 }
      let idx = ((if d3 < 0 { -d3 } else { d3 }) - 1) >> 1
      let _ = q_x.load_into(idx, px)
      let _ = q_y.load_into(idx, py)
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
    let d4 = w4.unsafe_get(bit)
    if d4 != 0 {
      let eff_neg = if d4 < 0 { !neg4 } else { neg4 }
      let idx = ((if d4 < 0 { -d4 } else { d4 }) - 1) >> 1
      let _ = q_x.load_into(idx, px)
      @field.fe9_secp_mul(px, px, k_secp_beta_fe9)
      let _ = q_y.load_into(idx, py)
      if eff_neg {
        @field.fe9_secp_neg(py, py)
      }
      secp_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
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
/// Fast inversion-free `secp256k1` ECDSA verification check (`Rung 4`):
/// computes `R = u1 * G + u2 * Q` in flat `Fe9` Jacobian coordinates and checks
/// `X == r * Z^2 (mod p)` OR (`r + n < p` AND `X == (r + n) * Z^2 (mod p)`).
/// 100% mathematically equivalent to `fp_to_fn(R.to_affine().x) == r` without `Z^{-1}`!
pub fn verify_x_matches_r_secp256k1(
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
  r : @field.NonZeroScalarSecp256k1,
) -> VerifyXOutcome {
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
/// Fast BIP-340 Schnorr `secp256k1` verification check:
/// computes `R = [s]G + [neg_e]P` in flat `Fe9` Jacobian coordinates, checks
/// `Z != 0`, checks `X == r_fp * Z^2 (mod p)` inversion-free first, and only
/// then recovers `y_R = Y * Z^{-3} mod p` to enforce `has_even_y(R)`.
pub fn verify_schnorr_r_secp256k1(
  s : @field.FnSecp256k1,
  neg_e : @field.FnSecp256k1,
  p : AffinePointSecp256k1,
  r_fp : @field.FpSecp256k1,
) -> VerifyXOutcome {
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
/// Parameterized constant-time 16×16 L1-resident affine Comb base-point scalar multiplication
/// for `y^2 = x^3 + b mod p_secp256k1` (`a = 0, b3 = 3*b <= 63`):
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
/// Constant-time 16×16 L1-resident affine Comb base-point scalar multiplication for `secp256k1`.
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
        let _ = comb_x.load_into(idx, px)
        let _ = comb_y.load_into(idx, py)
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
