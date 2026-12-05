///|
/// High-speed zero-allocation flat `Fe9` (`9×29-bit` + zero-mul Solinas) elliptic curve
/// engine for `P-256` (`secp256r1`, `a = -3`):
/// - Public verification: Jacobian `dbl-2001-b` (`3M+5S`) + `madd-2004-hmv` (`8M+3S`),
///   precomputed `w=12` (`1,024` affine odd multiples) table for `G`, online Co-Z effective-affine `w=5` table for `Q`
///   with single SafeGCD30 inversion folded into the backward pass, 2-way Joint Straus wNAF
///   (`<= 256` doublings), and inversion-free `verify_x_matches_r_p256` (`X == r*Z^2` or `(r+n)*Z^2`).
/// - Constant-time signing: 16×15 affine Comb (`240` points, `33.75 KiB` / `34,560 B`) with `12` complete
///   flat-`Fe9` RCB Theorem 1 (`a = -3`, proved equal to Alg 4/5/6) doublings + `64` unconditional
///   CT linear scans + `64` complete flat-`Fe9` RCB Theorem 1 (`a = -3`, proved equal to Alg 4/5/6)
///   mixed additions (zero secret branches, zero secret indexing, zero `/` or `%`).

///|
/// Package-private stage instrumentation counters for `V032-H-010` / `V032-H-013`.
#warnings("-unused_value")
let p256_stage_decompress_calls : Ref[Int] = { val: 0 }

///|
#warnings("-unused_value")
let p256_stage_native_verify_calls : Ref[Int] = { val: 0 }

///|
let p256_stage_portable_reverify_calls : Ref[Int] = { val: 0 }

///|
let p256_stage_infinity_disambig_calls : Ref[Int] = { val: 0 }

///|
priv struct P256Ws {
  t0 : @field.Fe9P256
  t1 : @field.Fe9P256
  t2 : @field.Fe9P256
  t3 : @field.Fe9P256
  t4 : @field.Fe9P256
  t5 : @field.Fe9P256
  t6 : @field.Fe9P256
  t7 : @field.Fe9P256
  t8 : @field.Fe9P256
  t9 : @field.Fe9P256
  t10 : @field.Fe9P256
}

///|
fn P256Ws::new() -> P256Ws {
  {
    t0: @field.fe9_p256_zero(),
    t1: @field.fe9_p256_zero(),
    t2: @field.fe9_p256_zero(),
    t3: @field.fe9_p256_zero(),
    t4: @field.fe9_p256_zero(),
    t5: @field.fe9_p256_zero(),
    t6: @field.fe9_p256_zero(),
    t7: @field.fe9_p256_zero(),
    t8: @field.fe9_p256_zero(),
    t9: @field.fe9_p256_zero(),
    t10: @field.fe9_p256_zero(),
  }
}

///|
fn P256Ws::wipe(self : P256Ws) -> Unit {
  @field.fe9_p256_wipe(self.t0)
  @field.fe9_p256_wipe(self.t1)
  @field.fe9_p256_wipe(self.t2)
  @field.fe9_p256_wipe(self.t3)
  @field.fe9_p256_wipe(self.t4)
  @field.fe9_p256_wipe(self.t5)
  @field.fe9_p256_wipe(self.t6)
  @field.fe9_p256_wipe(self.t7)
  @field.fe9_p256_wipe(self.t8)
  @field.fe9_p256_wipe(self.t9)
  @field.fe9_p256_wipe(self.t10)
}

///|
fn make_p256_b3_fe9() -> @field.Fe9P256 {
  let out = @field.fe9_p256_zero()
  @field.fe9_p256_from_u256(
    out,
    @core.U256::from_limbs(
      0xB36A_B4BA_7777_20E2UL,
      0x2F57_1411_64FB_12E2UL,
      0x1BC3_3800_63C9_9435UL,
      0x1052_A18A_FEAF_BBB6UL,
    ),
  )
  out
}

///|
let k_p256_b3_fe9 : @field.Fe9P256 = make_p256_b3_fe9()

///|
/// Jacobian doubling for `P-256` (`a = -3`, `dbl-2001-b`: `3M + 5S`), in-place `(rx, ry, rz)`.
fn p256_jac_dbl(
  rx : @field.Fe9P256,
  ry : @field.Fe9P256,
  rz : @field.Fe9P256,
  ws : P256Ws,
) -> Unit {
  if @field.fe9_p256_is_zero(rz) || @field.fe9_p256_is_zero(ry) {
    @field.fe9_p256_set_u64(rx, 0UL)
    @field.fe9_p256_set_u64(ry, 1UL)
    @field.fe9_p256_set_u64(rz, 0UL)
    return
  }
  let delta = ws.t0
  let gamma = ws.t1
  let beta = ws.t2
  let alpha = ws.t3
  let t4 = ws.t4
  let t5 = ws.t5

  // delta = Z1^2, gamma = Y1^2, beta = X1 * gamma
  @field.fe9_p256_sqr(delta, rz)
  @field.fe9_p256_sqr(gamma, ry)
  @field.fe9_p256_mul(beta, rx, gamma)
  // alpha = 3 * (X1 - delta) * (X1 + delta)
  @field.fe9_p256_sub(t4, rx, delta)
  @field.fe9_p256_add(t5, rx, delta)
  @field.fe9_p256_mul(alpha, t4, t5)
  @field.fe9_p256_mul3(alpha, alpha)
  // Z3 = (Y1 + Z1)^2 - gamma - delta
  @field.fe9_p256_add(t4, ry, rz)
  @field.fe9_p256_sqr(t4, t4)
  @field.fe9_p256_sub(t4, t4, gamma)
  @field.fe9_p256_sub(rz, t4, delta)
  // t4 = 4 * beta, t5 = 8 * beta
  @field.fe9_p256_dbl(t4, beta)
  @field.fe9_p256_dbl(t4, t4)
  @field.fe9_p256_dbl(t5, t4)
  // X3 = alpha^2 - 8 * beta
  @field.fe9_p256_sqr(rx, alpha)
  @field.fe9_p256_sub(rx, rx, t5)
  // Y3 = alpha * (4 * beta - X3) - 8 * gamma^2
  @field.fe9_p256_sub(t4, t4, rx)
  @field.fe9_p256_mul(ry, alpha, t4)
  @field.fe9_p256_sqr(t5, gamma)
  @field.fe9_p256_dbl(t5, t5)
  @field.fe9_p256_dbl(t5, t5)
  @field.fe9_p256_dbl(t5, t5)
  @field.fe9_p256_sub(ry, ry, t5)
}

///|
/// Mixed Jacobian + Affine addition (`madd-2004-hmv`: `8M + 3S`, only 7 linear ops)
/// for `P-256` with exact edge cases.
fn p256_jac_add_mixed(
  rx : @field.Fe9P256,
  ry : @field.Fe9P256,
  rz : @field.Fe9P256,
  qx : @field.Fe9P256,
  qy : @field.Fe9P256,
  ws : P256Ws,
) -> Unit {
  if @field.fe9_p256_is_zero(rz) {
    @field.fe9_p256_copy(rx, qx)
    @field.fe9_p256_copy(ry, qy)
    @field.fe9_p256_set_u64(rz, 1UL)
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

  @field.fe9_p256_sqr(z1z1, rz)
  @field.fe9_p256_mul(u2, qx, z1z1)
  @field.fe9_p256_mul(tmp, rz, z1z1)
  @field.fe9_p256_mul(s2, qy, tmp)
  @field.fe9_p256_sub(h, u2, rx)
  @field.fe9_p256_sub(r, s2, ry)

  if @field.fe9_p256_is_zero(h) {
    if @field.fe9_p256_is_zero(r) {
      p256_jac_dbl(rx, ry, rz, ws)
    } else {
      @field.fe9_p256_set_u64(rx, 0UL)
      @field.fe9_p256_set_u64(ry, 1UL)
      @field.fe9_p256_set_u64(rz, 0UL)
    }
    return
  }

  @field.fe9_p256_sqr(hh, h)
  @field.fe9_p256_mul(hhh, h, hh)
  // Reuse u2 as V = X1 * HH
  @field.fe9_p256_mul(u2, rx, hh)
  // Z3 = Z1 * H
  @field.fe9_p256_mul(rz, rz, h)
  // X3 = r^2 - HHH - 2*V
  @field.fe9_p256_sqr(tmp, r)
  @field.fe9_p256_sub(tmp, tmp, hhh)
  @field.fe9_p256_dbl(z1z1, u2)
  @field.fe9_p256_sub(rx, tmp, z1z1)
  // Y3 = r * (V - X3) - Y1 * HHH
  @field.fe9_p256_sub(tmp, u2, rx)
  @field.fe9_p256_mul(s2, r, tmp)
  @field.fe9_p256_mul(tmp, ry, hhh)
  @field.fe9_p256_sub(ry, s2, tmp)
}

///|
/// General Jacobian + Jacobian addition (`add-2007-bl`: `11M + 5S`) for `P-256`.
fn p256_jac_add(
  rx : @field.Fe9P256,
  ry : @field.Fe9P256,
  rz : @field.Fe9P256,
  x2 : @field.Fe9P256,
  y2 : @field.Fe9P256,
  z2 : @field.Fe9P256,
  ws : P256Ws,
) -> Unit {
  if @field.fe9_p256_is_zero(rz) {
    @field.fe9_p256_copy(rx, x2)
    @field.fe9_p256_copy(ry, y2)
    @field.fe9_p256_copy(rz, z2)
    return
  }
  if @field.fe9_p256_is_zero(z2) {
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

  @field.fe9_p256_sqr(z1z1, rz)
  @field.fe9_p256_sqr(z2z2, z2)
  @field.fe9_p256_mul(u1, rx, z2z2)
  @field.fe9_p256_mul(u2, x2, z1z1)
  @field.fe9_p256_mul(s1, z2, z2z2)
  @field.fe9_p256_mul(s1, ry, s1)
  @field.fe9_p256_mul(s2, rz, z1z1)
  @field.fe9_p256_mul(s2, y2, s2)
  @field.fe9_p256_sub(h, u2, u1)
  @field.fe9_p256_sub(r, s2, s1)

  if @field.fe9_p256_is_zero(h) {
    if @field.fe9_p256_is_zero(r) {
      p256_jac_dbl(rx, ry, rz, ws)
    } else {
      @field.fe9_p256_set_u64(rx, 0UL)
      @field.fe9_p256_set_u64(ry, 1UL)
      @field.fe9_p256_set_u64(rz, 0UL)
    }
    return
  }

  // Z3 = ((Z1 + Z2)^2 - Z1Z1 - Z2Z2) * H
  @field.fe9_p256_add(s2, rz, z2)
  @field.fe9_p256_sqr(s2, s2)
  @field.fe9_p256_sub(s2, s2, z1z1)
  @field.fe9_p256_sub(s2, s2, z2z2)
  @field.fe9_p256_mul(rz, s2, h)

  @field.fe9_p256_dbl(z1z1, h)
  @field.fe9_p256_sqr(z1z1, z1z1) // I
  @field.fe9_p256_mul(z2z2, h, z1z1) // J
  @field.fe9_p256_dbl(r, r) // r
  @field.fe9_p256_mul(u2, u1, z1z1) // V

  @field.fe9_p256_sqr(rx, r)
  @field.fe9_p256_sub(rx, rx, z2z2)
  @field.fe9_p256_dbl(u1, u2)
  @field.fe9_p256_sub(rx, rx, u1)

  @field.fe9_p256_sub(u1, u2, rx)
  @field.fe9_p256_mul(ry, r, u1)
  @field.fe9_p256_mul(u1, s1, z2z2)
  @field.fe9_p256_dbl(u1, u1)
  @field.fe9_p256_sub(ry, ry, u1)
}

///|
/// Montgomery's trick batch Jacobian -> Affine conversion for `P-256`.
fn p256_batch_jac_to_affine(
  count : Int,
  jx : @field.Fe9TableP256,
  jy : @field.Fe9TableP256,
  jz : @field.Fe9TableP256,
  ax : @field.Fe9TableP256,
  ay : @field.Fe9TableP256,
  ws : P256Ws,
) -> Unit {
  if count <= 0 {
    return
  }
  let prods = @field.Fe9TableP256::new(count)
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
    @field.fe9_p256_mul(cur, cur, zi)
    if !prods.store_from(i, cur) {
      abort("fe9_table_index_out_of_bounds")
    }
  }

  @field.fe9_p256_inv_public(inv, cur)

  for i = count - 1; i >= 1; i = i - 1 {
    if !prods.load_into(i - 1, cur) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_p256_mul(zinv, inv, cur)
    if !jz.load_into(i, zi) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_p256_mul(inv, inv, zi)

    @field.fe9_p256_sqr(z2, zinv)
    @field.fe9_p256_mul(z3, z2, zinv)
    if !jx.load_into(i, px) {
      abort("fe9_table_index_out_of_bounds")
    }
    if !jy.load_into(i, py) {
      abort("fe9_table_index_out_of_bounds")
    }
    @field.fe9_p256_mul(px, px, z2)
    @field.fe9_p256_mul(py, py, z3)
    if !ax.store_from(i, px) {
      abort("fe9_table_index_out_of_bounds")
    }
    if !ay.store_from(i, py) {
      abort("fe9_table_index_out_of_bounds")
    }
  }

  @field.fe9_p256_sqr(z2, inv)
  @field.fe9_p256_mul(z3, z2, inv)
  if !jx.load_into(0, px) {
    abort("fe9_table_index_out_of_bounds")
  }
  if !jy.load_into(0, py) {
    abort("fe9_table_index_out_of_bounds")
  }
  @field.fe9_p256_mul(px, px, z2)
  @field.fe9_p256_mul(py, py, z3)
  if !ax.store_from(0, px) {
    abort("fe9_table_index_out_of_bounds")
  }
  if !ay.store_from(0, py) {
    abort("fe9_table_index_out_of_bounds")
  }
}

// ============================================================================
// Precomputed Static Tables for P-256 (Initialized ONCE lazily!)
// ============================================================================

///|
/// Window width for precomputed `P-256` `G` affine odd-multiples table (`2^(w-2) = 1024` points).
const P256_G_WNAF_W : Int = 12

///|
const P256_G_TABLE_SIZE : Int = 1024

///|
priv struct P256PrecompTables {
  /// w=12 odd multiples of G: [G, 3G, ..., 2047G] (1024 affine points, built lazily at init)
  g_x : @field.Fe9TableP256
  g_y : @field.Fe9TableP256
  /// CT 16×15 affine Comb: T[g][d-1] = d * 2^(16*g) * G (240 points = 33.75 KiB / 34,560 B)
  comb_x : @field.Fe9TableP256
  comb_y : @field.Fe9TableP256
}

///|
/// Build a 16×15 affine Comb table `T[g][d-1] = d * 2^(16*g) * G` (240 points)
/// for an arbitrary generator `(gx, gy)` on `y^2 = x^3 - 3x + b mod p_P256`.
fn build_p256_comb_table_for_gen(
  gx : @field.Fe9P256,
  gy : @field.Fe9P256,
  ws : P256Ws,
) -> (@field.Fe9TableP256, @field.Fe9TableP256) {
  let comb_jx = @field.Fe9TableP256::new(240)
  let comb_jy = @field.Fe9TableP256::new(240)
  let comb_jz = @field.Fe9TableP256::new(240)
  let is_inf = FixedArray::make(240, false)
  let base_x = @field.fe9_p256_zero()
  let base_y = @field.fe9_p256_zero()
  let base_z = @field.fe9_p256_zero()
  let dx = @field.fe9_p256_zero()
  let dy = @field.fe9_p256_zero()
  let dz = @field.fe9_p256_zero()
  let one_fe = @field.fe9_p256_zero()
  @field.fe9_p256_set_u64(one_fe, 1UL)
  @field.fe9_p256_copy(base_x, gx)
  @field.fe9_p256_copy(base_y, gy)
  @field.fe9_p256_set_u64(base_z, 1UL)

  let mut any_inf = false
  for g = 0; g < 16; g = g + 1 {
    if g > 0 {
      for _step = 0; _step < 16; _step = _step + 1 {
        p256_jac_dbl(base_x, base_y, base_z, ws)
      }
    }
    @field.fe9_p256_copy(dx, base_x)
    @field.fe9_p256_copy(dy, base_y)
    @field.fe9_p256_copy(dz, base_z)
    let g_base = g * 15
    if @field.fe9_p256_is_zero(dz) {
      any_inf = true
      is_inf[g_base] = true
      if !comb_jx.store_from(g_base, @field.fe9_p256_zero()) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !comb_jy.store_from(g_base, @field.fe9_p256_zero()) {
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
      p256_jac_add(dx, dy, dz, base_x, base_y, base_z, ws)
      let idx = g_base + d
      if @field.fe9_p256_is_zero(dz) {
        any_inf = true
        is_inf[idx] = true
        if !comb_jx.store_from(idx, @field.fe9_p256_zero()) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !comb_jy.store_from(idx, @field.fe9_p256_zero()) {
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
  let comb_x = @field.Fe9TableP256::new(240)
  let comb_y = @field.Fe9TableP256::new(240)
  p256_batch_jac_to_affine(240, comb_jx, comb_jy, comb_jz, comb_x, comb_y, ws)
  if any_inf {
    let z = @field.fe9_p256_zero()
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
/// Build `count >= 2` true-affine odd multiples `[Q, 3Q, ..., (2*count - 1)Q]` for `P-256`
/// via Co-Z forward steps (`5M + 2S` per point, zero intermediate `Fe9Table` churn) plus
/// ONE SafeGCD30 inversion folded directly into the backward pass.
/// Note: Unlike `secp256k1` (`a = 0`), P-256 has `a = -3 != 0`, so leaving points in
/// un-inverted `Z_global` would break the `a = -3` doubling shortcut (`+128M` loop overhead vs
/// `~15M` for one SafeGCD30 inversion). Folding 1 SafeGCD30 inversion into Co-Z achieves both
/// zero `batch_jac_to_affine` overhead and zero loop overhead (`3M+5S` doublings preserved!).
fn p256_build_odd_multiples_affine(
  q0x : @field.Fe9P256,
  q0y : @field.Fe9P256,
  count : Int,
  out_x : @field.Fe9TableP256,
  out_y : @field.Fe9TableP256,
  ws : P256Ws,
) -> Bool {
  if count < 2 || @field.fe9_p256_is_zero(q0y) {
    return false
  }
  if !out_x.store_from(0, q0x) || !out_y.store_from(0, q0y) {
    return false
  }

  let px = @field.fe9_p256_zero()
  let py = @field.fe9_p256_zero()
  let dx = @field.fe9_p256_zero()
  let dy = @field.fe9_p256_zero()
  let z_prod = @field.fe9_p256_zero()
  let rzr = @field.Fe9TableP256::new(count)

  // 1. Compute 2Q = (dx, dy, z2q) from affine Q = (q0x, q0y, 1) (`a = -3, Z = 1`: 3M + 3S)
  let gamma = ws.t0
  let beta = ws.t1
  let alpha = ws.t2
  let t4 = ws.t3
  let t5 = ws.t4
  let one_fe = ws.t5
  @field.fe9_p256_set_u64(one_fe, 1UL)
  @field.fe9_p256_sqr(gamma, q0y)
  @field.fe9_p256_mul(beta, q0x, gamma)
  @field.fe9_p256_sub(t4, q0x, one_fe)
  @field.fe9_p256_add(t5, q0x, one_fe)
  @field.fe9_p256_mul(alpha, t4, t5)
  @field.fe9_p256_mul3(alpha, alpha)
  @field.fe9_p256_dbl(z_prod, q0y) // z2q = 2 * q0y
  @field.fe9_p256_dbl(t4, beta)
  @field.fe9_p256_dbl(t4, t4) // 4*beta
  @field.fe9_p256_dbl(t5, t4) // 8*beta
  @field.fe9_p256_sqr(dx, alpha)
  @field.fe9_p256_sub(dx, dx, t5)
  @field.fe9_p256_sub(t4, t4, dx)
  @field.fe9_p256_mul(dy, alpha, t4)
  @field.fe9_p256_sqr(t5, gamma)
  @field.fe9_p256_dbl(t5, t5)
  @field.fe9_p256_dbl(t5, t5)
  @field.fe9_p256_dbl(t5, t5)
  @field.fe9_p256_sub(dy, dy, t5)

  // 2. Rescale Q to share z2q: P = (q0x * z2q^2, q0y * z2q^3)
  let z2 = ws.t0
  let z3 = ws.t1
  @field.fe9_p256_sqr(z2, z_prod)
  @field.fe9_p256_mul(z3, z2, z_prod)
  @field.fe9_p256_mul(px, q0x, z2)
  @field.fe9_p256_mul(py, q0y, z3)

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
    @field.fe9_p256_sub(h, dx, px)
    if @field.fe9_p256_is_zero(h) {
      return false
    }
    @field.fe9_p256_sub(r, dy, py)
    @field.fe9_p256_sqr(hh, h)
    @field.fe9_p256_mul(hhh, h, hh)
    @field.fe9_p256_mul(u1, px, hh)
    @field.fe9_p256_mul(s1, py, hhh)
    @field.fe9_p256_sqr(t6, r)
    @field.fe9_p256_sub(t6, t6, hhh)
    @field.fe9_p256_dbl(t7, u1)
    @field.fe9_p256_sub(px, t6, t7)
    @field.fe9_p256_sub(t6, u1, px)
    @field.fe9_p256_mul(t7, r, t6)
    @field.fe9_p256_sub(py, t7, s1)
    if !out_x.store_from(i, px) ||
      !out_y.store_from(i, py) ||
      !rzr.store_from(i, h) {
      return false
    }
    @field.fe9_p256_mul(z_prod, z_prod, h)
    if i + 1 < count {
      @field.fe9_p256_add(dx, u1, hhh)
      @field.fe9_p256_mul(dy, dy, hhh)
    }
  }

  // 4. Single SafeGCD30 inversion of Z_global folded directly into the backward pass
  let inv_z = ws.t0
  let iz2 = ws.t1
  let iz3 = ws.t2
  let hk = ws.t3
  @field.fe9_p256_inv_public(inv_z, z_prod)
  for k = count - 1; k >= 1; k = k - 1 {
    @field.fe9_p256_sqr(iz2, inv_z)
    @field.fe9_p256_mul(iz3, iz2, inv_z)
    if !out_x.load_into(k, px) || !out_y.load_into(k, py) {
      return false
    }
    @field.fe9_p256_mul(px, px, iz2)
    @field.fe9_p256_mul(py, py, iz3)
    if !out_x.store_from(k, px) || !out_y.store_from(k, py) {
      return false
    }
    if k > 1 {
      if !rzr.load_into(k, hk) {
        return false
      }
      @field.fe9_p256_mul(inv_z, inv_z, hk)
    }
  }
  true
}

///|
/// Checked `P-256` precomputation table builder (`V032-H-012`, `C02-F05`, `WD-ERR-001`).
/// Fails closed with `Err(...)` and leaves tables unavailable on any rejected
/// bounded table write (`g_cap < g_table_size`) or invalid generator fault.
fn try_build_p256_precomp_tables(
  gx : @field.Fe9P256,
  gy : @field.Fe9P256,
  g_table_size : Int,
  g_cap : Int,
) -> Result[P256PrecompTables, String] {
  if g_table_size < 2 || g_cap < 0 {
    return Err("p256_precomp_invalid_bounds")
  }
  let ws = P256Ws::new()
  // 1. Build 1,024 odd multiples of G: [G, 3G, ..., 2047G] (w=12) via Co-Z + 1 SafeGCD30 inv
  let g_x = @field.Fe9TableP256::new(g_cap)
  let g_y = @field.Fe9TableP256::new(g_cap)
  if !p256_build_odd_multiples_affine(gx, gy, g_table_size, g_x, g_y, ws) {
    return Err("p256_g_table_write_or_input_fault")
  }

  // 2. Build 16×15 affine Comb table: T[g][d-1] = d * 2^(16*g) * G
  let (comb_x, comb_y) = build_p256_comb_table_for_gen(gx, gy, ws)

  Ok({ g_x, g_y, comb_x, comb_y })
}

///|
fn build_p256_precomp_tables() -> P256PrecompTables {
  let gx = @field.fe9_p256_zero()
  let gy = @field.fe9_p256_zero()
  @field.fe9_p256_from_fp(gx, k_p256_params.g.x)
  @field.fe9_p256_from_fp(gy, k_p256_params.g.y)
  match
    try_build_p256_precomp_tables(gx, gy, P256_G_TABLE_SIZE, P256_G_TABLE_SIZE) {
    Ok(tbls) => tbls
    Err(msg) => abort(msg)
  }
}

///|
let k_p256_tables : P256PrecompTables = build_p256_precomp_tables()

// ============================================================================
// Fast 2-Way Joint Straus wNAF Verification (`P-256`)
// ============================================================================

///|
/// Compute Jacobian `R = u1 * G + u2 * Q` using Joint Straus wNAF (`w=12` for G,
/// Co-Z `w=5` for Q) in flat `Fe9` scratch (stores into `rx, ry, rz`).
fn p256_verify_linear_comb_jac(
  u1 : @field.FnP256,
  u2 : @field.FnP256,
  q : AffinePointP256,
  rx : @field.Fe9P256,
  ry : @field.Fe9P256,
  rz : @field.Fe9P256,
  ws : P256Ws,
) -> Unit {
  let w1 = FixedArray::make(258, 0)
  let w2 = FixedArray::make(258, 0)
  let l1 = wnaf_encode_u256(u1.to_u256(), P256_G_WNAF_W, w1)
  let l2 = wnaf_encode_u256(u2.to_u256(), 5, w2)
  let max_len = if l1 > l2 { l1 } else { l2 }

  @field.fe9_p256_set_u64(rx, 0UL)
  @field.fe9_p256_set_u64(ry, 1UL)
  @field.fe9_p256_set_u64(rz, 0UL)
  if max_len == 0 {
    return
  }

  let tbl = k_p256_tables
  let px = @field.fe9_p256_zero()
  let py = @field.fe9_p256_zero()

  if l2 == 0 {
    for bit = max_len - 1; bit >= 0; bit = bit - 1 {
      if !@field.fe9_p256_is_zero(rz) {
        p256_jac_dbl(rx, ry, rz, ws)
      }
      let d1 = w1[bit]
      if d1 != 0 {
        let idx = ((if d1 < 0 { -d1 } else { d1 }) - 1) >> 1
        if !tbl.g_x.load_into(idx, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !tbl.g_y.load_into(idx, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if d1 < 0 {
          @field.fe9_p256_neg(py, py)
        }
        p256_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
    }
    return
  }

  // Online w=5 affine odd-multiples table for Q ([Q, 3Q, ..., 15Q], 8 points) via Co-Z + SafeGCD30
  let q_x = @field.Fe9TableP256::new(8)
  let q_y = @field.Fe9TableP256::new(8)
  @field.fe9_p256_from_fp(px, q.x)
  @field.fe9_p256_from_fp(py, q.y)
  let ok = p256_build_odd_multiples_affine(px, py, 8, q_x, q_y, ws)
  if !ok {
    // Defensive fallback (unreachable for prime-order P-256 points)
    if !q_x.store_from(0, px) {
      abort("fe9_table_index_out_of_bounds")
    }
    if !q_y.store_from(0, py) {
      abort("fe9_table_index_out_of_bounds")
    }
    let l2_1 = wnaf_encode_u256(u2.to_u256(), 2, w2)
    let ml = if l1 > l2_1 { l1 } else { l2_1 }
    for bit = ml - 1; bit >= 0; bit = bit - 1 {
      if !@field.fe9_p256_is_zero(rz) {
        p256_jac_dbl(rx, ry, rz, ws)
      }
      let d1 = w1[bit]
      if d1 != 0 {
        let idx = ((if d1 < 0 { -d1 } else { d1 }) - 1) >> 1
        if !tbl.g_x.load_into(idx, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !tbl.g_y.load_into(idx, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if d1 < 0 {
          @field.fe9_p256_neg(py, py)
        }
        p256_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
      let d2 = w2[bit]
      if d2 != 0 {
        if !q_x.load_into(0, px) {
          abort("fe9_table_index_out_of_bounds")
        }
        if !q_y.load_into(0, py) {
          abort("fe9_table_index_out_of_bounds")
        }
        if d2 < 0 {
          @field.fe9_p256_neg(py, py)
        }
        p256_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
    }
    return
  }

  for bit = max_len - 1; bit >= 0; bit = bit - 1 {
    if bit < max_len - 1 {
      p256_jac_dbl(rx, ry, rz, ws)
    }
    let d1 = w1[bit]
    if d1 != 0 {
      let idx = ((if d1 < 0 { -d1 } else { d1 }) - 1) >> 1
      if !tbl.g_x.load_into(idx, px) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !tbl.g_y.load_into(idx, py) {
        abort("fe9_table_index_out_of_bounds")
      }
      if d1 < 0 {
        @field.fe9_p256_neg(py, py)
      }
      p256_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
    let d2 = w2[bit]
    if d2 != 0 {
      let idx = ((if d2 < 0 { -d2 } else { d2 }) - 1) >> 1
      if !q_x.load_into(idx, px) {
        abort("fe9_table_index_out_of_bounds")
      }
      if !q_y.load_into(idx, py) {
        abort("fe9_table_index_out_of_bounds")
      }
      if d2 < 0 {
        @field.fe9_p256_neg(py, py)
      }
      p256_jac_add_mixed(rx, ry, rz, px, py, ws)
    }
  }
}

///|
/// Convert flat Jacobian `(rx, ry, rz)` to homogeneous `ProjectivePointP256` without inversion.
fn p256_jac_to_projective(
  rx : @field.Fe9P256,
  ry : @field.Fe9P256,
  rz : @field.Fe9P256,
  ws : P256Ws,
) -> ProjectivePointP256 {
  if @field.fe9_p256_is_zero(rz) {
    return ProjectivePointP256::identity()
  }
  let z2 = ws.t0
  let z3 = ws.t1
  let px = ws.t2
  @field.fe9_p256_mul(px, rx, rz)
  @field.fe9_p256_sqr(z2, rz)
  @field.fe9_p256_mul(z3, z2, rz)
  {
    x: @field.fe9_p256_to_fp(px),
    y: @field.fe9_p256_to_fp(ry),
    z: @field.fe9_p256_to_fp(z3),
  }
}

///|
fn verify_x_matches_r_p256_portable(
  u1 : @field.FnP256,
  u2 : @field.FnP256,
  q : AffinePointP256,
  r : @field.NonZeroScalarP256,
) -> VerifyXOutcome {
  p256_stage_portable_reverify_calls.val = p256_stage_portable_reverify_calls.val +
    1
  let ws = P256Ws::new()
  let rx = @field.fe9_p256_zero()
  let ry = @field.fe9_p256_zero()
  let rz = @field.fe9_p256_zero()
  p256_verify_linear_comb_jac(u1, u2, q, rx, ry, rz, ws)
  if @field.fe9_p256_is_zero(rz) {
    return InfinityResult
  }
  let z2 = ws.t0
  let rf = ws.t1
  let lhs = ws.t2
  @field.fe9_p256_sqr(z2, rz)
  let r_u = r.to_u256()
  @field.fe9_p256_from_u256(rf, r_u)
  @field.fe9_p256_mul(lhs, rf, z2)
  if @field.fe9_p256_eq(rx, lhs) {
    return Matches
  }
  let r_plus_n = r_u.adc(k_p256_params.n, 0UL)
  if r_plus_n.carry == 0UL &&
    @core.ct_lt_u256(r_plus_n.value, @field.p256_p()).to_bool() {
    @field.fe9_p256_from_u256(rf, r_plus_n.value)
    @field.fe9_p256_mul(lhs, rf, z2)
    if @field.fe9_p256_eq(rx, lhs) {
      return Matches
    }
  }
  Mismatch
}

///|
/// Dispatch a native 4-code P-256 ECDSA status (`0 = SFJ_OK`, `1 = SFJ_INVALID`,
/// `2 = SFJ_RETRY`, `3 = SFJ_ERROR`, `-1 = backend unavailable`) per
/// `receipts/verification-precedence-v032.json` (`V032-H-010`, `C02-F02`).
/// Kept pure-MoonBit for 4-target whitebox verification.
#warnings("-unused_value")
fn dispatch_p256_verify_x_native_rc(
  rc : Int,
  u1 : @field.FnP256,
  u2 : @field.FnP256,
  u2_inv : @field.FnP256,
  q : AffinePointP256,
  r : @field.NonZeroScalarP256,
) -> VerifyXOutcome {
  if rc == 0 {
    Matches
  } else if rc == 1 {
    if u1.to_nonzero() is None {
      return Mismatch
    }
    p256_stage_infinity_disambig_calls.val = p256_stage_infinity_disambig_calls.val +
      1
    let k_inf = u1.mul(u2_inv).neg()
    if p256_scalar_mul_base_public_fast(k_inf) ==
      ProjectivePointP256::from_affine(q) {
      InfinityResult
    } else {
      Mismatch
    }
  } else {
    verify_x_matches_r_p256_portable(u1, u2, q, r)
  }
}

///|
/// Fast inversion-free `P-256` ECDSA verification check (`Rung 4`):
/// computes `R = u1 * G + u2 * Q` in flat `Fe9` Jacobian coordinates (or native
/// verify-only Jasmin/AArch64 kernel on `native`) and checks
/// `X == r * Z^2 (mod p)` OR (`r + n < p` AND `X == (r + n) * Z^2 (mod p)`).
pub fn verify_x_matches_r_p256(
  u1 : @field.FnP256,
  u2 : @field.FnP256,
  q : AffinePointP256,
  r : @field.NonZeroScalarP256,
) -> VerifyXOutcome {
  verify_x_matches_r_p256_fast(u1, u2, q, r)
}

// ============================================================================
// Constant-Time Complete Flat-Fe9 RCB Comb for `scalar_mul_base_ct_p256`
// ============================================================================

///|
/// Parameterized complete homogeneous projective doubling for `y^2 = x^3 - 3x + b`
/// (RCB Theorem 1 formula at `a = -3`, proved equal to Alg 4/5/6 — specifically Alg 6)
/// in-place on flat `Fe9` `(x, y, z)` — ZERO branches, ZERO allocations.
fn p256_rcb_dbl_ct(
  x : @field.Fe9P256,
  y : @field.Fe9P256,
  z : @field.Fe9P256,
  b3 : @field.Fe9P256,
  ws : P256Ws,
) -> Unit {
  let t0 = ws.t0
  let t1 = ws.t1
  let t2 = ws.t2
  let t3 = ws.t3
  let t4 = ws.t4
  let u = ws.t5
  let s = ws.t6
  let plus_term = ws.t7
  let minus_term = ws.t8
  let p_term = ws.t9
  let q_term = ws.t10

  @field.fe9_p256_sqr(t0, x)
  @field.fe9_p256_sqr(t1, y)
  @field.fe9_p256_sqr(t2, z)
  @field.fe9_p256_mul(t3, x, y)
  @field.fe9_p256_dbl(t3, t3) // 2*X*Y
  @field.fe9_p256_mul(u, x, z)
  @field.fe9_p256_dbl(u, u) // 2*X*Z
  @field.fe9_p256_mul(t4, y, z)
  @field.fe9_p256_dbl(t4, t4) // 2*Y*Z

  // s = 3*u - b3*t2
  @field.fe9_p256_mul3(s, u)
  @field.fe9_p256_mul(q_term, b3, t2)
  @field.fe9_p256_sub(s, s, q_term)
  @field.fe9_p256_sub(plus_term, t1, s)
  @field.fe9_p256_add(minus_term, t1, s)

  // p_term = b3*u - 3*(t0 + 3*t2)
  @field.fe9_p256_mul(p_term, b3, u)
  @field.fe9_p256_mul3(q_term, t2)
  @field.fe9_p256_add(q_term, t0, q_term)
  @field.fe9_p256_mul3(q_term, q_term)
  @field.fe9_p256_sub(p_term, p_term, q_term)

  // q_term = 3*(t0 - t2)
  @field.fe9_p256_sub(q_term, t0, t2)
  @field.fe9_p256_mul3(q_term, q_term)

  // x3 = t3*minus_term - t4*p_term
  @field.fe9_p256_mul(x, t3, minus_term)
  @field.fe9_p256_mul(u, t4, p_term)
  @field.fe9_p256_sub(x, x, u)

  // y3 = plus_term*minus_term + q_term*p_term
  @field.fe9_p256_mul(y, plus_term, minus_term)
  @field.fe9_p256_mul(u, q_term, p_term)
  @field.fe9_p256_add(y, y, u)

  // z3 = 4 * t1 * t4
  @field.fe9_p256_dbl(u, t1)
  @field.fe9_p256_dbl(u, u)
  @field.fe9_p256_mul(z, u, t4)
}

///|
/// Parameterized complete mixed homogeneous projective + affine addition for `y^2 = x^3 - 3x + b`
/// (RCB Theorem 1 formula at `a = -3`, proved equal to Alg 4/5/6 — specifically Alg 5)
/// writing into `(ox, oy, oz)` — ZERO branches, ZERO allocations.
fn p256_rcb_add_mixed_ct(
  ox : @field.Fe9P256,
  oy : @field.Fe9P256,
  oz : @field.Fe9P256,
  x1 : @field.Fe9P256,
  y1 : @field.Fe9P256,
  z1 : @field.Fe9P256,
  x2 : @field.Fe9P256,
  y2 : @field.Fe9P256,
  b3 : @field.Fe9P256,
  ws : P256Ws,
) -> Unit {
  let t0 = ws.t0
  let t1 = ws.t1
  let t3 = ws.t2
  let t4 = ws.t3
  let u = ws.t4
  let s = ws.t5
  let plus_term = ws.t6
  let minus_term = ws.t7
  let p_term = ws.t8
  let q_term = ws.t9
  let tmp = ws.t10

  @field.fe9_p256_mul(t0, x1, x2)
  @field.fe9_p256_mul(t1, y1, y2)
  @field.fe9_p256_add(t3, x1, y1)
  @field.fe9_p256_add(tmp, x2, y2)
  @field.fe9_p256_mul(t3, t3, tmp)
  @field.fe9_p256_add(tmp, t0, t1)
  @field.fe9_p256_sub(t3, t3, tmp)

  @field.fe9_p256_mul(t4, y2, z1)
  @field.fe9_p256_add(t4, y1, t4)
  @field.fe9_p256_mul(u, x2, z1)
  @field.fe9_p256_add(u, x1, u)

  // s = 3*u - b3*z1
  @field.fe9_p256_mul3(s, u)
  @field.fe9_p256_mul(tmp, b3, z1)
  @field.fe9_p256_sub(s, s, tmp)
  @field.fe9_p256_sub(plus_term, t1, s)
  @field.fe9_p256_add(minus_term, t1, s)

  // p_term = b3*u - 3*(t0 + 3*z1)
  @field.fe9_p256_mul(p_term, b3, u)
  @field.fe9_p256_mul3(tmp, z1)
  @field.fe9_p256_add(tmp, t0, tmp)
  @field.fe9_p256_mul3(tmp, tmp)
  @field.fe9_p256_sub(p_term, p_term, tmp)

  // q_term = 3*(t0 - z1)
  @field.fe9_p256_sub(q_term, t0, z1)
  @field.fe9_p256_mul3(q_term, q_term)

  // ox = t3*minus_term - t4*p_term
  @field.fe9_p256_mul(ox, t3, minus_term)
  @field.fe9_p256_mul(tmp, t4, p_term)
  @field.fe9_p256_sub(ox, ox, tmp)

  // oy = plus_term*minus_term + q_term*p_term
  @field.fe9_p256_mul(oy, plus_term, minus_term)
  @field.fe9_p256_mul(tmp, q_term, p_term)
  @field.fe9_p256_add(oy, oy, tmp)

  // oz = t4*plus_term + t3*q_term
  @field.fe9_p256_mul(oz, t4, plus_term)
  @field.fe9_p256_mul(tmp, t3, q_term)
  @field.fe9_p256_add(oz, oz, tmp)
}

///|
/// Parameterized constant-time 16×15 L1-resident affine Comb base-point scalar multiplication
/// (`240` points, `33.75 KiB` / `34,560 B`) for `y^2 = x^3 - 3x + b mod p_P256` (`a = -3`):
/// Consumes `SecretScalarP256` directly via `ct_comb_lookup` (zero raw scalar escape).
/// `12` complete RCB doublings + `64` unconditional 15-entry CT linear scans +
/// `64` complete RCB mixed additions + branchless `fe9_p256_ct_select(nib != 0)`.
/// ZERO secret branches, ZERO secret array indexing, ZERO `udiv`/`sdiv`, ZERO allocations in loop.
fn p256_scalar_mul_base_comb_ct_with(
  k : @field.SecretScalarP256,
  comb_x : @field.Fe9TableP256,
  comb_y : @field.Fe9TableP256,
  b3 : @field.Fe9P256,
) -> ProjectivePointP256 {
  let ws = P256Ws::new()

  let ax = @field.fe9_p256_zero()
  let ay = @field.fe9_p256_zero()
  let az = @field.fe9_p256_zero()
  @field.fe9_p256_set_u64(ay, 1UL) // Identity (0 : 1 : 0)

  let nx = @field.fe9_p256_zero()
  let ny = @field.fe9_p256_zero()
  let nz = @field.fe9_p256_zero()
  let px = @field.fe9_p256_zero()
  let py = @field.fe9_p256_zero()

  for phase = 3; phase >= 0; phase = phase - 1 {
    if phase < 3 {
      p256_rcb_dbl_ct(ax, ay, az, b3, ws)
      p256_rcb_dbl_ct(ax, ay, az, b3, ws)
      p256_rcb_dbl_ct(ax, ay, az, b3, ws)
      p256_rcb_dbl_ct(ax, ay, az, b3, ws)
    }
    for g = 0; g < 16; g = g + 1 {
      let use_added = k.ct_comb_lookup(comb_x, comb_y, phase, g, px, py)

      p256_rcb_add_mixed_ct(nx, ny, nz, ax, ay, az, px, py, b3, ws)
      @field.fe9_p256_ct_select(ax, use_added, nx, ax)
      @field.fe9_p256_ct_select(ay, use_added, ny, ay)
      @field.fe9_p256_ct_select(az, use_added, nz, az)
    }
  }

  let res : ProjectivePointP256 = {
    x: @field.fe9_p256_to_fp(ax),
    y: @field.fe9_p256_to_fp(ay),
    z: @field.fe9_p256_to_fp(az),
  }
  @field.fe9_p256_wipe(ax)
  @field.fe9_p256_wipe(ay)
  @field.fe9_p256_wipe(az)
  @field.fe9_p256_wipe(nx)
  @field.fe9_p256_wipe(ny)
  @field.fe9_p256_wipe(nz)
  @field.fe9_p256_wipe(px)
  @field.fe9_p256_wipe(py)
  ws.wipe()
  res
}

///|
/// Constant-time 16×15 L1-resident affine Comb base-point scalar multiplication for `P-256`.
fn p256_scalar_mul_base_comb_ct(
  k : @field.SecretScalarP256,
) -> ProjectivePointP256 {
  let tbl = k_p256_tables
  p256_scalar_mul_base_comb_ct_with(k, tbl.comb_x, tbl.comb_y, k_p256_b3_fe9)
}

///|
/// Parameterized fast public base-point scalar multiplication `[k]G` using a 16×15 Comb table.
fn p256_scalar_mul_base_public_with(
  k : @field.FnP256,
  comb_x : @field.Fe9TableP256,
  comb_y : @field.Fe9TableP256,
) -> ProjectivePointP256 {
  let ws = P256Ws::new()
  let rx = @field.fe9_p256_zero()
  let ry = @field.fe9_p256_zero()
  let rz = @field.fe9_p256_zero()
  @field.fe9_p256_set_u64(ry, 1UL)
  let px = @field.fe9_p256_zero()
  let py = @field.fe9_p256_zero()

  let k_u = k.to_u256()
  let l0 = k_u.l0
  let l1 = k_u.l1
  let l2 = k_u.l2
  let l3 = k_u.l3

  for phase = 3; phase >= 0; phase = phase - 1 {
    if phase < 3 && !@field.fe9_p256_is_zero(rz) {
      p256_jac_dbl(rx, ry, rz, ws)
      p256_jac_dbl(rx, ry, rz, ws)
      p256_jac_dbl(rx, ry, rz, ws)
      p256_jac_dbl(rx, ry, rz, ws)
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
        p256_jac_add_mixed(rx, ry, rz, px, py, ws)
      }
    }
  }
  p256_jac_to_projective(rx, ry, rz, ws)
}

///|
/// Fast public base-point scalar multiplication `[k]G` using the precomputed Comb table.
fn p256_scalar_mul_base_public_fast(k : @field.FnP256) -> ProjectivePointP256 {
  let tbl = k_p256_tables
  p256_scalar_mul_base_public_with(k, tbl.comb_x, tbl.comb_y)
}
