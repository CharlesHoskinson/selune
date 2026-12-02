///|
/// Blinded cryptographic arithmetic for linear-memory Wasm secp256k1 signing:
/// 1. 384-bit fixed-width scalar blinding `K = k + r1 * n` (`WASM-SIGN-015`)
///    using proved 32-bit limb MAC carry kernels (`@prove.widened_mac32_in_u64`).
/// 2. Homogeneous RCB complete addition & doubling (Alg 7 & Alg 9, `a = 0, b3 = 21`)
///    in flat wipeable `Fe9Secp256k1` coordinates with uniform nonzero projective
///    randomization `(X, Y, Z) -> (lambda*X, lambda*Y, lambda*Z)` (`WASM-SIGN-016`).
/// 3. Multiplicative inversion blinding `v = (b * k mod n)^(-1)` (fixed Fermat
///    addition chain) + additive private-key sharing `d = d0 + d1 mod n`
///    (admitting `d0 == 0` via `ZeroShareScalar`) computing
///    `s = b * (v * (z + r * d0) + (v * r) * d1) mod n` without ever materializing
///    standalone `r * d` or `k^(-1)` (`WASM-SIGN-017`, `WASM-SIGN-050`).
///
/// Compiles ONLY on `["wasm", "native"]`.

///|
/// Unreduced 384-bit widened scalar `K = k + r1 * n` stored as 12 little-endian
/// 32-bit limbs (`n + 1 <= K <= 2^128 * n - 1 < 2^384`).
/// Intentionally omits `Show`, `Debug`, and `Eq`.
priv struct WidenedScalar384 {
  limbs : FixedArray[UInt]
}

///|
fn WidenedScalar384::wipe(self : WidenedScalar384) -> Unit {
  wipe_u32s(self.limbs)
}

///|
fn u256_to_8x32_le(u : @core.U256) -> FixedArray[UInt] {
  [
    (u.l0 & 0xFFFF_FFFFUL).to_uint(),
    ((u.l0 >> 32) & 0xFFFF_FFFFUL).to_uint(),
    (u.l1 & 0xFFFF_FFFFUL).to_uint(),
    ((u.l1 >> 32) & 0xFFFF_FFFFUL).to_uint(),
    (u.l2 & 0xFFFF_FFFFUL).to_uint(),
    ((u.l2 >> 32) & 0xFFFF_FFFFUL).to_uint(),
    (u.l3 & 0xFFFF_FFFFUL).to_uint(),
    ((u.l3 >> 32) & 0xFFFF_FFFFUL).to_uint(),
  ]
}

///|
/// Compute exact unreduced `K = k + r1 * n` in 12x32-bit limbs (`384` bits total).
/// Rejects `k == 0`, `k >= n`, or `r1 == 0`.
fn WidenedScalar384::from_k_and_r1(
  k : @core.U256,
  r1_limbs : FixedArray[UInt],
) -> Result[WidenedScalar384, Int] {
  let n = @field.secp256k1_n()
  if @core.ct_is_zero_u256(k).to_bool() || !@core.ct_lt_u256(k, n).to_bool() {
    return Err(ERR_ZERO_COMPONENT)
  }
  if r1_limbs.length() != @prove.R1_LIMBS_32 {
    return Err(ERR_ENTROPY_INVALID)
  }
  let r1_lo = r1_limbs[0].to_uint64() | (r1_limbs[1].to_uint64() << 32)
  let r1_hi = r1_limbs[2].to_uint64() | (r1_limbs[3].to_uint64() << 32)
  if !@prove.r1_candidate_admitted(r1_lo, r1_hi) {
    return Err(ERR_ZERO_COMPONENT)
  }

  let n32 = u256_to_8x32_le(n)
  let k32 = u256_to_8x32_le(k)
  let acc = FixedArray::make(@prove.WIDENED_SCALAR_LIMBS, 0U)

  // Step 1: exact schoolbook product acc[0..12) = r1 (4x32) * n (8x32).
  for i = 0; i < @prove.R1_LIMBS_32; i = i + 1 {
    let mut carry = 0UL
    let a = r1_limbs[i].to_uint64()
    for j = 0; j < @prove.ORDER_LIMBS_32; j = j + 1 {
      if !@prove.widened_384_schoolbook_index_ok(i, j) {
        wipe_u32s(k32)
        wipe_u32s(acc)
        return Err(ERR_INVALID_REQUEST)
      }
      let prod = @prove.widened_mac32_in_u64(
        a,
        n32[j].to_uint64(),
        acc[i + j].to_uint64(),
        carry,
      )
      acc[i + j] = (prod & 0xFFFF_FFFFUL).to_uint()
      carry = prod >> 32
    }
    acc[i + @prove.ORDER_LIMBS_32] = (carry & 0xFFFF_FFFFUL).to_uint()
  }

  // Step 2: add k (8x32) into acc[0..12) with carry propagation.
  let mut add_carry = 0UL
  for i = 0; i < @prove.ORDER_LIMBS_32; i = i + 1 {
    let sum = @prove.widened_add32_carry_in_u64(
      acc[i].to_uint64(),
      k32[i].to_uint64(),
      add_carry,
    )
    acc[i] = (sum & 0xFFFF_FFFFUL).to_uint()
    add_carry = sum >> 32
  }
  for i = @prove.ORDER_LIMBS_32; i < @prove.WIDENED_SCALAR_LIMBS; i = i + 1 {
    let sum = @prove.widened_add32_carry_in_u64(
      acc[i].to_uint64(),
      0UL,
      add_carry,
    )
    acc[i] = (sum & 0xFFFF_FFFFUL).to_uint()
    add_carry = sum >> 32
  }
  wipe_u32s(k32)
  if add_carry != 0UL {
    wipe_u32s(acc)
    return Err(ERR_INVALID_REQUEST)
  }
  Ok({ limbs: acc })
}

///|
/// Constant-time bit extraction at `bit_idx in [0, 383]` returning `0UL` or `1UL`.
fn WidenedScalar384::bit_u64(self : WidenedScalar384, bit_idx : Int) -> UInt64 {
  let limb_idx = bit_idx >> 5
  let shift = bit_idx & 31
  ((self.limbs[limb_idx] >> shift) & 1U).to_uint64()
}

///|
/// Mutable homogeneous projective point `(X : Y : Z)` on `secp256k1` (`Y^2 Z = X^3 + 7 Z^3`)
/// backed by flat wipeable `Fe9Secp256k1` limbs (zero heap allocations inside loops).
priv struct HomogPointSecp256k1 {
  x : @field.Fe9Secp256k1
  y : @field.Fe9Secp256k1
  z : @field.Fe9Secp256k1
}

///|
fn HomogPointSecp256k1::zero_alloc() -> HomogPointSecp256k1 {
  {
    x: @field.fe9_secp_zero(),
    y: @field.fe9_secp_zero(),
    z: @field.fe9_secp_zero(),
  }
}

///|
fn HomogPointSecp256k1::identity() -> HomogPointSecp256k1 {
  let pt = HomogPointSecp256k1::zero_alloc()
  @field.fe9_secp_set_u64(pt.x, 0UL)
  @field.fe9_secp_set_u64(pt.y, 1UL)
  @field.fe9_secp_set_u64(pt.z, 0UL)
  pt
}

///|
fn HomogPointSecp256k1::from_affine(
  p : @curve.AffinePointSecp256k1,
) -> HomogPointSecp256k1 {
  let pt = HomogPointSecp256k1::zero_alloc()
  @field.fe9_secp_from_fp(pt.x, p.x())
  @field.fe9_secp_from_fp(pt.y, p.y())
  @field.fe9_secp_set_u64(pt.z, 1UL)
  pt
}

///|
fn HomogPointSecp256k1::wipe(self : HomogPointSecp256k1) -> Unit {
  @field.fe9_secp_wipe(self.x)
  @field.fe9_secp_wipe(self.y)
  @field.fe9_secp_wipe(self.z)
}

///|
fn homog_ct_select(
  out : HomogPointSecp256k1,
  mask : UInt64,
  if_true : HomogPointSecp256k1,
  if_false : HomogPointSecp256k1,
) -> Unit {
  @field.fe9_secp_ct_select(out.x, mask, if_true.x, if_false.x)
  @field.fe9_secp_ct_select(out.y, mask, if_true.y, if_false.y)
  @field.fe9_secp_ct_select(out.z, mask, if_true.z, if_false.z)
}

///|
/// Homogeneous projective coordinate randomization `(X, Y, Z) -> (lam*X, lam*Y, lam*Z)`
/// (`WASM-SIGN-016`). Strictly rejects `lam == 0` (`ERR_ZERO_COMPONENT`).
/// Preserves both finite points `(X/Z, Y/Z)` AND the valid infinity class `(0 : Y : 0)`.
fn HomogPointSecp256k1::scale_homogeneous(
  self : HomogPointSecp256k1,
  lam : @field.FpSecp256k1,
) -> Result[Unit, Int] {
  if lam.is_zero_choice().to_bool() {
    return Err(ERR_ZERO_COMPONENT)
  }
  let lam_fe = @field.fe9_secp_zero()
  @field.fe9_secp_from_fp(lam_fe, lam)
  @field.fe9_secp_mul(self.x, self.x, lam_fe)
  @field.fe9_secp_mul(self.y, self.y, lam_fe)
  @field.fe9_secp_mul(self.z, self.z, lam_fe)
  @field.fe9_secp_wipe(lam_fe)
  Ok(())
}

///|
/// Convert a homogeneous projective point to canonical affine coordinates
/// using constant-time Fermat inversion `fe9_secp_inv_ct`. Rejects `Z == 0`.
fn HomogPointSecp256k1::to_affine(
  self : HomogPointSecp256k1,
) -> Result[@curve.AffinePointSecp256k1, Int] {
  let z_zero_mask = @field.fe9_secp_is_zero_mask(self.z)
  if z_zero_mask != 0UL {
    return Err(ERR_ZERO_COMPONENT)
  }
  let z_inv = @field.fe9_secp_zero()
  let ax = @field.fe9_secp_zero()
  let ay = @field.fe9_secp_zero()
  @field.fe9_secp_inv_ct(z_inv, self.z)
  @field.fe9_secp_mul(ax, self.x, z_inv)
  @field.fe9_secp_mul(ay, self.y, z_inv)
  let fx = @field.fe9_secp_to_fp(ax)
  let fy = @field.fe9_secp_to_fp(ay)
  @field.fe9_secp_wipe(z_inv)
  @field.fe9_secp_wipe(ax)
  @field.fe9_secp_wipe(ay)
  match @curve.AffinePointSecp256k1::from_coords_checked(fx, fy) {
    Ok(pt) => Ok(pt)
    Err(_) => Err(ERR_VERIFY_FAILED)
  }
}

///|
/// Preallocated wipeable `Fe9Secp256k1` workspace for complete homogeneous RCB ops.
priv struct RcbHomogWs {
  t0 : @field.Fe9Secp256k1
  t1 : @field.Fe9Secp256k1
  t2 : @field.Fe9Secp256k1
  t3 : @field.Fe9Secp256k1
  t4 : @field.Fe9Secp256k1
  x3 : @field.Fe9Secp256k1
  y3 : @field.Fe9Secp256k1
  z3 : @field.Fe9Secp256k1
}

///|
fn RcbHomogWs::new() -> RcbHomogWs {
  {
    t0: @field.fe9_secp_zero(),
    t1: @field.fe9_secp_zero(),
    t2: @field.fe9_secp_zero(),
    t3: @field.fe9_secp_zero(),
    t4: @field.fe9_secp_zero(),
    x3: @field.fe9_secp_zero(),
    y3: @field.fe9_secp_zero(),
    z3: @field.fe9_secp_zero(),
  }
}

///|
fn RcbHomogWs::wipe(self : RcbHomogWs) -> Unit {
  @field.fe9_secp_wipe(self.t0)
  @field.fe9_secp_wipe(self.t1)
  @field.fe9_secp_wipe(self.t2)
  @field.fe9_secp_wipe(self.t3)
  @field.fe9_secp_wipe(self.t4)
  @field.fe9_secp_wipe(self.x3)
  @field.fe9_secp_wipe(self.y3)
  @field.fe9_secp_wipe(self.z3)
}

///|
/// Complete homogeneous projective addition for `secp256k1` (`a = 0, b3 = 21`).
/// Exact Renes–Costello–Batina Algorithm 7 (ePrint 2015/1060):
/// valid on arbitrarily scaled projective operands `(lambda1*P, lambda2*Q)`
/// and complete on `P == Q`, `P == -Q`, `P == O`, `Q == O`.
fn rcb_alg7_add_homog(
  out : HomogPointSecp256k1,
  p : HomogPointSecp256k1,
  q : HomogPointSecp256k1,
  ws : RcbHomogWs,
) -> Unit {
  let x1 = p.x
  let y1 = p.y
  let z1 = p.z
  let x2 = q.x
  let y2 = q.y
  let z2 = q.z
  let t0 = ws.t0
  let t1 = ws.t1
  let t2 = ws.t2
  let t3 = ws.t3
  let t4 = ws.t4
  let x3 = ws.x3
  let y3 = ws.y3
  let z3 = ws.z3

  @field.fe9_secp_mul(t0, x1, x2)
  @field.fe9_secp_mul(t1, y1, y2)
  @field.fe9_secp_mul(t2, z1, z2)
  @field.fe9_secp_add(t3, x1, y1)
  @field.fe9_secp_add(t4, x2, y2)
  @field.fe9_secp_mul(t3, t3, t4)
  @field.fe9_secp_add(t4, t0, t1)
  @field.fe9_secp_sub(t3, t3, t4)
  @field.fe9_secp_add(t4, y1, z1)
  @field.fe9_secp_add(x3, y2, z2)
  @field.fe9_secp_mul(t4, t4, x3)
  @field.fe9_secp_add(x3, t1, t2)
  @field.fe9_secp_sub(t4, t4, x3)
  @field.fe9_secp_add(x3, x1, z1)
  @field.fe9_secp_add(y3, x2, z2)
  @field.fe9_secp_mul(x3, x3, y3)
  @field.fe9_secp_add(y3, t0, t2)
  @field.fe9_secp_sub(y3, x3, y3)
  @field.fe9_secp_dbl(x3, t0)
  @field.fe9_secp_add(t0, x3, t0)
  @field.fe9_secp_mul21(t2, t2)
  @field.fe9_secp_add(z3, t1, t2)
  @field.fe9_secp_sub(t1, t1, t2)
  @field.fe9_secp_mul21(y3, y3)
  @field.fe9_secp_mul(x3, t4, y3)
  @field.fe9_secp_mul(t2, t3, t1)
  @field.fe9_secp_sub(x3, t2, x3)
  @field.fe9_secp_mul(y3, y3, t0)
  @field.fe9_secp_mul(t1, t1, z3)
  @field.fe9_secp_add(y3, t1, y3)
  @field.fe9_secp_mul(t0, t0, t3)
  @field.fe9_secp_mul(z3, z3, t4)
  @field.fe9_secp_add(z3, z3, t0)

  @field.fe9_secp_copy(out.x, x3)
  @field.fe9_secp_copy(out.y, y3)
  @field.fe9_secp_copy(out.z, z3)
}

///|
/// Complete homogeneous projective doubling for `secp256k1` (`a = 0, b3 = 21`).
/// Exact Renes–Costello–Batina Algorithm 9 (ePrint 2015/1060).
fn rcb_alg9_double_homog(
  out : HomogPointSecp256k1,
  p : HomogPointSecp256k1,
  ws : RcbHomogWs,
) -> Unit {
  let x = p.x
  let y = p.y
  let z = p.z
  let t0 = ws.t0
  let t1 = ws.t1
  let t2 = ws.t2
  let x3 = ws.x3
  let y3 = ws.y3
  let z3 = ws.z3

  @field.fe9_secp_sqr(t0, y)
  @field.fe9_secp_mul8(z3, t0)
  @field.fe9_secp_mul(t1, y, z)
  @field.fe9_secp_sqr(t2, z)
  @field.fe9_secp_mul21(t2, t2)
  @field.fe9_secp_mul(x3, t2, z3)
  @field.fe9_secp_add(y3, t0, t2)
  @field.fe9_secp_mul(z3, t1, z3)
  @field.fe9_secp_dbl(t1, t2)
  @field.fe9_secp_add(t2, t1, t2)
  @field.fe9_secp_sub(t0, t0, t2)
  @field.fe9_secp_mul(y3, t0, y3)
  @field.fe9_secp_add(y3, x3, y3)
  @field.fe9_secp_mul(t1, x, y)
  @field.fe9_secp_mul(x3, t0, t1)
  @field.fe9_secp_dbl(x3, x3)

  @field.fe9_secp_copy(out.x, x3)
  @field.fe9_secp_copy(out.y, y3)
  @field.fe9_secp_copy(out.z, z3)
}

///|
/// Fixed 384-bit double-and-add scalar multiplication `[k + r1*n]G` using
/// homogeneous RCB Alg 7 & Alg 9 on projectively randomized points (`WASM-SIGN-015`, `016`).
///
/// - Computes exact unreduced 384-bit `K = k + r1 * n` (`1 <= r1 < 2^128`), never truncating
///   or reducing `K` to 256 bits before multiplication.
/// - Randomizes BOTH base point `G` and working accumulator by `lambda1 in F_p*`.
/// - Processes all 384 bits (383 down to 0, including leading zeros) unconditionally.
/// - Applies an independent fresh `lambda2 in F_p*` before constant-time affine conversion.
/// - Wipes all secret scalar limbs and `Fe9` workspace registers before returning.
fn scalar_mul_base_widened_384_blinded(
  k : @core.U256,
  r1_limbs : FixedArray[UInt],
  lambda1 : @field.FpSecp256k1,
  lambda2 : @field.FpSecp256k1,
) -> Result[@curve.AffinePointSecp256k1, Int] {
  let widened = match WidenedScalar384::from_k_and_r1(k, r1_limbs) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let base_g = HomogPointSecp256k1::from_affine(@curve.generator_secp256k1())
  let acc = HomogPointSecp256k1::identity()
  let dbl_pt = HomogPointSecp256k1::zero_alloc()
  let sum_pt = HomogPointSecp256k1::zero_alloc()
  let ws = RcbHomogWs::new()

  match base_g.scale_homogeneous(lambda1) {
    Ok(_) => ()
    Err(e) => {
      widened.wipe()
      base_g.wipe()
      acc.wipe()
      dbl_pt.wipe()
      sum_pt.wipe()
      ws.wipe()
      return Err(e)
    }
  }
  match acc.scale_homogeneous(lambda1) {
    Ok(_) => ()
    Err(e) => {
      widened.wipe()
      base_g.wipe()
      acc.wipe()
      dbl_pt.wipe()
      sum_pt.wipe()
      ws.wipe()
      return Err(e)
    }
  }

  // Fixed 384-bit MSB-to-LSB schedule (all 384 bits processed unconditionally).
  let mut bit = @prove.WIDENED_SCALAR_BITS - 1
  while bit >= 0 {
    let (ok, next_bit) = @prove.widened_384_bit_schedule_step(bit)
    if !ok {
      widened.wipe()
      base_g.wipe()
      acc.wipe()
      dbl_pt.wipe()
      sum_pt.wipe()
      ws.wipe()
      return Err(ERR_INVALID_REQUEST)
    }
    rcb_alg9_double_homog(dbl_pt, acc, ws)
    rcb_alg7_add_homog(sum_pt, dbl_pt, base_g, ws)
    let bit_u = widened.bit_u64(bit)
    let mask = 0UL - bit_u
    homog_ct_select(acc, mask, sum_pt, dbl_pt)
    bit = next_bit
  }

  // Independent fresh projective randomization before affine inversion.
  let res = match acc.scale_homogeneous(lambda2) {
    Ok(_) => acc.to_affine()
    Err(e) => Err(e)
  }

  widened.wipe()
  base_g.wipe()
  acc.wipe()
  dbl_pt.wipe()
  sum_pt.wipe()
  ws.wipe()
  res
}

///|
/// Multiplicative inversion blinding + additive private-key sharing for secp256k1 ECDSA
/// (`WASM-SIGN-017`, `WASM-SIGN-050`):
/// ```text
///   u  = b * k mod n
///   v  = u^(-1) mod n           (fixed Fermat addition chain n - 2)
///   d1 = (d - d0) mod n         (d0, d1 in ZeroShareScalar; both admit 0)
///   s0 = v * (z + r * d0) mod n
///   s1 = (v * r) * d1 mod n
///   s  = b * (s0 + s1) mod n
/// ```
/// Never materializes standalone `r * d` or `k^(-1)`.
fn compute_masked_ecdsa_s(
  k : @field.NonZeroScalarSecp256k1,
  d : @field.NonZeroScalarSecp256k1,
  z : @field.FnSecp256k1,
  r : @field.NonZeroScalarSecp256k1,
  inv_mask_b : @field.NonZeroScalarSecp256k1,
  share_d0 : ZeroShareScalar,
) -> Result[@field.NonZeroScalarSecp256k1, Int] {
  let b_fn = inv_mask_b.to_fn()
  let k_fn = k.to_fn()
  let u = b_fn.mul(k_fn)
  if u.is_zero_choice().to_bool() {
    return Err(ERR_ZERO_COMPONENT)
  }
  let v = u.inv_ct()
  let d0_fn = share_d0.to_fn_internal()
  let d1_share = ZeroShareScalar::from_fn(d.to_fn().sub(d0_fn))
  let d1_fn = d1_share.to_fn_internal()
  let r_fn = r.to_fn()

  let s0 = v.mul(z.add(r_fn.mul(d0_fn)))
  let s1 = v.mul(r_fn).mul(d1_fn)
  let s_fn = b_fn.mul(s0.add(s1))
  match s_fn.to_nonzero() {
    Some(s_nz) => Ok(s_nz)
    None => Err(ERR_ZERO_COMPONENT)
  }
}

///|
/// Additive private-key shared BIP-340 signature scalar `s = (k_eff + e*d0 + e*d1) mod n`.
/// Never applies ECDSA low-S transformation (`WASM-SIGN-014`).
fn compute_shared_bip340_s(
  k_eff : @field.NonZeroScalarSecp256k1,
  d_eff : @field.NonZeroScalarSecp256k1,
  e : @field.FnSecp256k1,
  share_d0 : ZeroShareScalar,
) -> @field.FnSecp256k1 {
  let d0_fn = share_d0.to_fn_internal()
  let d1_share = ZeroShareScalar::from_fn(d_eff.to_fn().sub(d0_fn))
  let d1_fn = d1_share.to_fn_internal()
  k_eff.to_fn().add(e.mul(d0_fn)).add(e.mul(d1_fn))
}
