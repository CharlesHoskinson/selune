///|
/// Whitebox tests and `SFC-022` constant-time convergence guard negative controls for
/// `libs/crypto_field/safegcd30.mbt`.
///
/// Covers:
/// - Live `sg30_invert_ct_core` across all 4 pinned moduli (`secp256k1 p, n`, `P-256 p, n`)
///   for `a = 0`, `1`, `2`, `3`, `4`, `m - 2`, `m - 1`, and deterministic canonical samples,
///   asserting `valid_mask == -1`, exact modular inverse `(a * inv) % m == 1` (or `0 -> 0`),
///   and full post-return zeroization of transient workspaces `e`, `f`, `g`.
/// - Realized terminal `f == +1` and `f == -1` coverage on all 4 moduli.
/// - Direct fault injection into `sg30_apply_convergence_guard` for every limb of `g` (`v0..v8`),
///   invalid `f` (`0, 2, 3, -2, m`, non-canonical limb encodings), and faulted zero inputs.
/// - Shorter-schedule fault injection (`0 x 30`, `1 x 30`, `10 x 30`, and `19 x 30 = 570` on a
///   real 256-bit coprime pair requiring `573` divsteps) proving non-convergence is detected,
///   output `d` is masked to `0`, and `e, f, g` are wiped in constant time.
/// - Live production `sg30_invert_ct_core` rejection on non-unit gcd (`g = m`, composite `m = 15, g = 6`).
/// - Downstream ECDSA signature withholding (`ct_sign_s` returns `None` when inverse is masked to `0`).

///|
fn sg30_wb_zero() -> Signed30 {
  { v0: 0, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: 0 }
}

///|
fn sg30_wb_one() -> Signed30 {
  { v0: 1, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: 0 }
}

///|
fn sg30_wb_neg_one() -> Signed30 {
  {
    v0: SG30_M30,
    v1: SG30_M30,
    v2: SG30_M30,
    v3: SG30_M30,
    v4: SG30_M30,
    v5: SG30_M30,
    v6: SG30_M30,
    v7: SG30_M30,
    v8: -1,
  }
}

///|
fn sg30_wb_from_mod(m : ModInfo30) -> Signed30 {
  {
    v0: m.m0,
    v1: m.m1,
    v2: m.m2,
    v3: m.m3,
    v4: m.m4,
    v5: m.m5,
    v6: m.m6,
    v7: m.m7,
    v8: m.m8,
  }
}

///|
fn sg30_wb_is_all_zero(x : Signed30) -> Bool {
  x.v0 == 0 &&
  x.v1 == 0 &&
  x.v2 == 0 &&
  x.v3 == 0 &&
  x.v4 == 0 &&
  x.v5 == 0 &&
  x.v6 == 0 &&
  x.v7 == 0 &&
  x.v8 == 0
}

///|
fn sg30_wb_is_pos1(x : Signed30) -> Bool {
  x.v0 == 1 &&
  x.v1 == 0 &&
  x.v2 == 0 &&
  x.v3 == 0 &&
  x.v4 == 0 &&
  x.v5 == 0 &&
  x.v6 == 0 &&
  x.v7 == 0 &&
  x.v8 == 0
}

///|
fn sg30_wb_is_neg1(x : Signed30) -> Bool {
  x.v0 == SG30_M30 &&
  x.v1 == SG30_M30 &&
  x.v2 == SG30_M30 &&
  x.v3 == SG30_M30 &&
  x.v4 == SG30_M30 &&
  x.v5 == SG30_M30 &&
  x.v6 == SG30_M30 &&
  x.v7 == SG30_M30 &&
  x.v8 == -1
}

///|
fn sg30_wb_mod_to_u256(m : ModInfo30) -> @core.U256 {
  signed30_to_u256(sg30_wb_from_mod(m))
}

///|
fn sg30_wb_clone(x : Signed30) -> Signed30 {
  {
    v0: x.v0,
    v1: x.v1,
    v2: x.v2,
    v3: x.v3,
    v4: x.v4,
    v5: x.v5,
    v6: x.v6,
    v7: x.v7,
    v8: x.v8,
  }
}

///|
fn sg30_wb_bi_to_u256(x : @bigint.BigInt) -> @core.U256 {
  let mask64 = (@bigint.BigInt::from_int(1) << 64) - @bigint.BigInt::from_int(1)
  let l0 = (x & mask64).to_uint64()
  let l1 = ((x >> 64) & mask64).to_uint64()
  let l2 = ((x >> 128) & mask64).to_uint64()
  let l3 = ((x >> 192) & mask64).to_uint64()
  @core.U256::from_limbs(l0, l1, l2, l3)
}

///|
/// Fault-injection harness executing `batches` x 30 divsteps using the exact production
/// `sg30_update_de_30`, `sg30_update_fg_30_ct`, `sg30_normalize_30`,
/// `sg30_apply_convergence_guard`, and `.wipe()` routines.
fn sg30_wb_run_with_batches(
  batches : Int,
  d : Signed30,
  e : Signed30,
  f : Signed30,
  g : Signed30,
  m : ModInfo30,
) -> Int {
  let in_is_zero_mask = sg30_signed30_is_zero_mask(g)
  let mut zeta = -1
  for _iter = 0; _iter < batches; _iter = _iter + 1 {
    let mut fl = f.v0.reinterpret_as_uint()
    let mut gl = g.v0.reinterpret_as_uint()
    let mut u = 1U
    let mut v = 0U
    let mut q = 0U
    let mut r = 1U
    for _step = 0; _step < 30; _step = _step + 1 {
      let mask1 = (zeta >> 31).reinterpret_as_uint()
      let mask2 = 0U - (gl & 1U)
      let x = (fl ^ mask1) - mask1
      let y = (u ^ mask1) - mask1
      let z = (v ^ mask1) - mask1
      gl = gl + (x & mask2)
      q = q + (y & mask2)
      r = r + (z & mask2)
      let cm = mask1 & mask2
      zeta = (zeta ^ cm.reinterpret_as_int()) - 1
      fl = fl + (gl & cm)
      u = u + (q & cm)
      v = v + (r & cm)
      gl = gl >> 1
      u = u << 1
      v = v << 1
    }
    let ui = u.reinterpret_as_int()
    let vi = v.reinterpret_as_int()
    let qi = q.reinterpret_as_int()
    let ri = r.reinterpret_as_int()
    sg30_update_de_30(d, e, ui, vi, qi, ri, m)
    sg30_update_fg_30_ct(f, g, ui, vi, qi, ri)
  }
  let f_sign = f.v8
  sg30_normalize_30(d, f_sign, m)
  let valid_mask = sg30_apply_convergence_guard(d, f, g, m, in_is_zero_mask)
  e.wipe()
  f.wipe()
  g.wipe()
  valid_mask
}

///|
/// Instrumented 20-batch runner returning terminal `(f, g)` before wipe so tests can
/// witness both `f == +1` and `f == -1` terminal cases directly.
fn sg30_wb_run_20_capture_terminal(
  a : @core.U256,
  m : ModInfo30,
) -> (Signed30, Signed30, Signed30, Int) {
  let d = sg30_wb_zero()
  let e = sg30_wb_one()
  let f = sg30_wb_from_mod(m)
  let g = signed30_from_u256(a)
  let in_is_zero_mask = sg30_signed30_is_zero_mask(g)
  let mut zeta = -1
  for _iter = 0; _iter < 20; _iter = _iter + 1 {
    let mut fl = f.v0.reinterpret_as_uint()
    let mut gl = g.v0.reinterpret_as_uint()
    let mut u = 1U
    let mut v = 0U
    let mut q = 0U
    let mut r = 1U
    for _step = 0; _step < 30; _step = _step + 1 {
      let mask1 = (zeta >> 31).reinterpret_as_uint()
      let mask2 = 0U - (gl & 1U)
      let x = (fl ^ mask1) - mask1
      let y = (u ^ mask1) - mask1
      let z = (v ^ mask1) - mask1
      gl = gl + (x & mask2)
      q = q + (y & mask2)
      r = r + (z & mask2)
      let cm = mask1 & mask2
      zeta = (zeta ^ cm.reinterpret_as_int()) - 1
      fl = fl + (gl & cm)
      u = u + (q & cm)
      v = v + (r & cm)
      gl = gl >> 1
      u = u << 1
      v = v << 1
    }
    let ui = u.reinterpret_as_int()
    let vi = v.reinterpret_as_int()
    let qi = q.reinterpret_as_int()
    let ri = r.reinterpret_as_int()
    sg30_update_de_30(d, e, ui, vi, qi, ri, m)
    sg30_update_fg_30_ct(f, g, ui, vi, qi, ri)
  }
  let f_term = sg30_wb_clone(f)
  let g_term = sg30_wb_clone(g)
  sg30_normalize_30(d, f.v8, m)
  let valid_mask = sg30_apply_convergence_guard(d, f, g, m, in_is_zero_mask)
  e.wipe()
  f.wipe()
  g.wipe()
  (d, f_term, g_term, valid_mask)
}

///|
test "sfc022_guard_valid_nonzero_and_zero_all_four_moduli" {
  let moduli : Array[ModInfo30] = [
    k_modinfo30_secp_p, k_modinfo30_secp_n, k_modinfo30_p256_p, k_modinfo30_p256_n,
  ]
  let one_bi = @bigint.BigInt::from_int(1)
  let mut rng = 0x5FC0_2201_CAFE_BEEFUL
  for mi = 0; mi < moduli.length(); mi = mi + 1 {
    let m = moduli[mi]
    let m_u256 = sg30_wb_mod_to_u256(m)
    let m_bi = u256_to_bi(m_u256)

    // 1. Zero input convention: valid_mask == -1, d == 0, transient e/f/g wiped.
    let d0 = sg30_wb_zero()
    let e0 = sg30_wb_one()
    let f0 = sg30_wb_from_mod(m)
    let g0 = sg30_wb_zero()
    let vm0 = sg30_invert_ct_core(d0, e0, f0, g0, m)
    assert_eq(vm0, -1)
    assert_true(sg30_wb_is_all_zero(d0))
    assert_true(sg30_wb_is_all_zero(e0))
    assert_true(sg30_wb_is_all_zero(f0))
    assert_true(sg30_wb_is_all_zero(g0))

    // 2. Boundary & pseudo-random canonical nonzero inputs.
    let samples : Array[@bigint.BigInt] = [
      @bigint.BigInt::from_int(1),
      @bigint.BigInt::from_int(2),
      @bigint.BigInt::from_int(3),
      @bigint.BigInt::from_int(4),
      m_bi - @bigint.BigInt::from_int(2),
      m_bi - @bigint.BigInt::from_int(1),
    ]
    for _k = 0; _k < 24; _k = _k + 1 {
      rng = splitmix64_field(rng)
      let l0 = rng
      rng = splitmix64_field(rng)
      let l1 = rng
      rng = splitmix64_field(rng)
      let l2 = rng
      rng = splitmix64_field(rng)
      let l3 = rng
      let raw = u256_to_bi(@core.U256::from_limbs(l0, l1, l2, l3))
      let reduced = raw % m_bi
      if reduced > @bigint.BigInt::from_int(0) {
        samples.push(reduced)
      }
    }
    for si = 0; si < samples.length(); si = si + 1 {
      let a_bi = samples[si]
      let a_u256 = sg30_wb_bi_to_u256(a_bi)
      let d = sg30_wb_zero()
      let e = sg30_wb_one()
      let f = sg30_wb_from_mod(m)
      let g = signed30_from_u256(a_u256)
      let vm = sg30_invert_ct_core(d, e, f, g, m)
      assert_eq(vm, -1)
      assert_true(sg30_wb_is_all_zero(e))
      assert_true(sg30_wb_is_all_zero(f))
      assert_true(sg30_wb_is_all_zero(g))
      let inv_bi = u256_to_bi(signed30_to_u256(d))
      assert_true(inv_bi > @bigint.BigInt::from_int(0) && inv_bi < m_bi)
      assert_eq((a_bi * inv_bi) % m_bi, one_bi)
    }
  }
}

///|
test "sfc022_guard_hits_both_pos1_and_neg1_terminal_f" {
  // Known inputs exercising both f == +1 and f == -1 across all 4 moduli:
  // secp256k1_p: a=1 (f=-1), a=m-1 (f=+1)
  // secp256k1_n: a=1 (f=+1), a=m-2 (f=-1)
  // p256_p:      a=1 (f=-1), a=m-1 (f=+1)
  // p256_n:      a=1 (f=+1), a=4   (f=-1)
  let moduli : Array[ModInfo30] = [
    k_modinfo30_secp_p, k_modinfo30_secp_n, k_modinfo30_p256_p, k_modinfo30_p256_n,
  ]
  let one_bi = @bigint.BigInt::from_int(1)
  for mi = 0; mi < moduli.length(); mi = mi + 1 {
    let m = moduli[mi]
    let m_bi = u256_to_bi(sg30_wb_mod_to_u256(m))
    let candidates : Array[@bigint.BigInt] = [
      @bigint.BigInt::from_int(1),
      @bigint.BigInt::from_int(4),
      m_bi - @bigint.BigInt::from_int(2),
      m_bi - @bigint.BigInt::from_int(1),
    ]
    let mut saw_pos1 = false
    let mut saw_neg1 = false
    for ci = 0; ci < candidates.length(); ci = ci + 1 {
      let a_bi = candidates[ci]
      let (d, f_term, g_term, vm) = sg30_wb_run_20_capture_terminal(
        sg30_wb_bi_to_u256(a_bi),
        m,
      )
      assert_eq(vm, -1)
      assert_true(sg30_wb_is_all_zero(g_term))
      if sg30_wb_is_pos1(f_term) {
        saw_pos1 = true
      } else if sg30_wb_is_neg1(f_term) {
        saw_neg1 = true
      } else {
        abort("unexpected terminal f outside {-1, +1}")
      }
      let inv_bi = u256_to_bi(signed30_to_u256(d))
      assert_eq((a_bi * inv_bi) % m_bi, one_bi)
    }
    assert_true(saw_pos1)
    assert_true(saw_neg1)
  }
}

///|
test "sfc022_guard_injected_invalid_terminal_g_every_limb" {
  let m = k_modinfo30_secp_p
  // Inject a nonzero fault into every single signed limb v0..v8 of terminal g,
  // testing both valid f == +1 and valid f == -1.
  let fault_vals : Array[Int] = [1, -1, 0x1234_5678, SG30_M30]
  for limb_idx = 0; limb_idx < 9; limb_idx = limb_idx + 1 {
    for fi = 0; fi < fault_vals.length(); fi = fi + 1 {
      let fv = fault_vals[fi]
      for f_sign_case = 0; f_sign_case < 2; f_sign_case = f_sign_case + 1 {
        let d : Signed30 = {
          v0: 0x1111_1111,
          v1: 0x2222_2222,
          v2: 0x3333_3333,
          v3: 0x0404_0404,
          v4: 0x0505_0505,
          v5: 0x0606_0606,
          v6: 0x0707_0707,
          v7: 0x0808_0808,
          v8: 0x0000_0009,
        }
        let f = if f_sign_case == 0 { sg30_wb_one() } else { sg30_wb_neg_one() }
        let g = sg30_wb_zero()
        match limb_idx {
          0 => g.v0 = fv
          1 => g.v1 = fv
          2 => g.v2 = fv
          3 => g.v3 = fv
          4 => g.v4 = fv
          5 => g.v5 = fv
          6 => g.v6 = fv
          7 => g.v7 = fv
          _ => g.v8 = fv
        }
        let vm = sg30_apply_convergence_guard(d, f, g, m, 0)
        assert_eq(vm, 0)
        assert_true(sg30_wb_is_all_zero(d))
      }
    }
  }
}

///|
test "sfc022_guard_injected_invalid_terminal_f_cases" {
  let m = k_modinfo30_p256_n
  let invalid_fs : Array[Signed30] = [
    // f == 0
    sg30_wb_zero(),
    // f == 2
    { v0: 2, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: 0 },
    // f == 3
    { v0: 3, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: 0 },
    // f == -2 in canonical signed-top-limb encoding
    {
      v0: SG30_M30 - 1,
      v1: SG30_M30,
      v2: SG30_M30,
      v3: SG30_M30,
      v4: SG30_M30,
      v5: SG30_M30,
      v6: SG30_M30,
      v7: SG30_M30,
      v8: -1,
    },
    // f == m on a nonzero input (detects skipped loop / zero-block fault!)
    sg30_wb_from_mod(m),
    // Non-canonical limb encoding (-1 in v0 instead of signed-top-limb)
    { v0: -1, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: 0 },
    // Corrupted upper limb with v0 == 1
    { v0: 1, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: -1 },
    // Corrupted top limb with v0..v7 == SG30_M30 and v8 == 0
    {
      v0: SG30_M30,
      v1: SG30_M30,
      v2: SG30_M30,
      v3: SG30_M30,
      v4: SG30_M30,
      v5: SG30_M30,
      v6: SG30_M30,
      v7: SG30_M30,
      v8: 0,
    },
  ]
  for i = 0; i < invalid_fs.length(); i = i + 1 {
    let d : Signed30 = {
      v0: 42,
      v1: 1,
      v2: 2,
      v3: 3,
      v4: 4,
      v5: 5,
      v6: 6,
      v7: 7,
      v8: 8,
    }
    let g = sg30_wb_zero()
    let vm = sg30_apply_convergence_guard(d, invalid_fs[i], g, m, 0)
    assert_eq(vm, 0)
    assert_true(sg30_wb_is_all_zero(d))
  }
}

///|
test "sfc022_guard_faulted_zero_input_rejected_and_masked" {
  let m = k_modinfo30_secp_n
  // Valid zero input: in_is_zero_mask == -1, g == 0, f == m, d == 0 -> valid_mask == -1, d == 0
  let d_ok = sg30_wb_zero()
  assert_eq(
    sg30_apply_convergence_guard(d_ok, sg30_wb_from_mod(m), sg30_wb_zero(), m, -1),
    -1,
  )
  assert_true(sg30_wb_is_all_zero(d_ok))

  // Fault 1: g != 0 on zero input
  let d1 = sg30_wb_one()
  let g1 = sg30_wb_one()
  assert_eq(
    sg30_apply_convergence_guard(d1, sg30_wb_from_mod(m), g1, m, -1),
    0,
  )
  assert_true(sg30_wb_is_all_zero(d1))

  // Fault 2: f != m (e.g. f == 1) on zero input
  let d2 = sg30_wb_one()
  assert_eq(
    sg30_apply_convergence_guard(d2, sg30_wb_one(), sg30_wb_zero(), m, -1),
    0,
  )
  assert_true(sg30_wb_is_all_zero(d2))

  // Fault 3: corrupted nonzero d on zero input -> rejected AND masked to 0
  let d3 = sg30_wb_one()
  assert_eq(
    sg30_apply_convergence_guard(d3, sg30_wb_from_mod(m), sg30_wb_zero(), m, -1),
    0,
  )
  assert_true(sg30_wb_is_all_zero(d3))
}

///|
test "sfc022_fault_injected_shorter_schedule_negative_controls" {
  // 1. Shorter schedules (0, 1, 10 batches) on real moduli must fail closed and wipe state.
  let moduli : Array[ModInfo30] = [
    k_modinfo30_secp_p, k_modinfo30_secp_n, k_modinfo30_p256_p, k_modinfo30_p256_n,
  ]
  for mi = 0; mi < moduli.length(); mi = mi + 1 {
    let m = moduli[mi]
    let m_bi = u256_to_bi(sg30_wb_mod_to_u256(m))
    let a_u256 = sg30_wb_bi_to_u256(m_bi - @bigint.BigInt::from_int(1))
    let short_counts : Array[Int] = [0, 1, 10]
    for si = 0; si < short_counts.length(); si = si + 1 {
      let d = sg30_wb_zero()
      let e = sg30_wb_one()
      let f = sg30_wb_from_mod(m)
      let g = signed30_from_u256(a_u256)
      let vm = sg30_wb_run_with_batches(short_counts[si], d, e, f, g, m)
      assert_eq(vm, 0)
      assert_true(sg30_wb_is_all_zero(d))
      assert_true(sg30_wb_is_all_zero(e))
      assert_true(sg30_wb_is_all_zero(f))
      assert_true(sg30_wb_is_all_zero(g))
    }
  }

  // 2. Exact 19 x 30 = 570 divstep fault-injection negative control on a real 256-bit
  //    coprime pair (0 < g < f < 2^256, f odd) requiring 573 divsteps to converge:
  //    - At 19 batches (570 steps): non-converged (g != 0), guard MUST reject & zero d!
  //    - At 20 batches (600 steps, production sg30_invert_ct_core): converges (f == -1, g == 0)
  //      and produces exact g^{-1} mod f!
  let hard_m : ModInfo30 = {
    m0: 0x2306_0EDF,
    m1: 0x1703_065F,
    m2: 0x396D_192C,
    m3: 0x07AF_1337,
    m4: 0x240B_2639,
    m5: 0x35BA_96E6,
    m6: 0x09D2_CCE5,
    m7: 0x028C_5CE8,
    m8: 0x0000_4262,
    inv30: 0x1E39_2D1FU,
  }
  let hard_g_init : Signed30 = {
    v0: 0x3BB6_6A5C,
    v1: 0x2B1C_6EA6,
    v2: 0x304F_27AB,
    v3: 0x2903_5B23,
    v4: 0x1078_DA21,
    v5: 0x3F97_B0CB,
    v6: 0x3805_B000,
    v7: 0x007D_6A9F,
    v8: 0x0000_33BD,
  }
  // 19 x 30 = 570 steps -> FAIL CLOSED!
  let d19 = sg30_wb_zero()
  let e19 = sg30_wb_one()
  let f19 = sg30_wb_from_mod(hard_m)
  let g19 = sg30_wb_clone(hard_g_init)
  let vm19 = sg30_wb_run_with_batches(19, d19, e19, f19, g19, hard_m)
  assert_eq(vm19, 0)
  assert_true(sg30_wb_is_all_zero(d19))
  assert_true(sg30_wb_is_all_zero(e19))
  assert_true(sg30_wb_is_all_zero(f19))
  assert_true(sg30_wb_is_all_zero(g19))

  // 20 x 30 = 600 steps (live production sg30_invert_ct_core) -> PASS!
  let d20 = sg30_wb_zero()
  let e20 = sg30_wb_one()
  let f20 = sg30_wb_from_mod(hard_m)
  let g20 = sg30_wb_clone(hard_g_init)
  let vm20 = sg30_invert_ct_core(d20, e20, f20, g20, hard_m)
  assert_eq(vm20, -1)
  assert_true(sg30_wb_is_all_zero(e20))
  assert_true(sg30_wb_is_all_zero(f20))
  assert_true(sg30_wb_is_all_zero(g20))
  let hard_m_bi = u256_to_bi(sg30_wb_mod_to_u256(hard_m))
  let hard_g_bi = u256_to_bi(signed30_to_u256(hard_g_init))
  let hard_inv_bi = u256_to_bi(signed30_to_u256(d20))
  assert_eq((hard_g_bi * hard_inv_bi) % hard_m_bi, @bigint.BigInt::from_int(1))

  // 3. Live production sg30_invert_ct_core on non-unit gcd inputs:
  //    (a) g = m on secp256k1 p (gcd(p, p) = p != 1, nonzero input)
  let dm = sg30_wb_zero()
  let em = sg30_wb_one()
  let fm = sg30_wb_from_mod(k_modinfo30_secp_p)
  let gm = sg30_wb_from_mod(k_modinfo30_secp_p)
  let vmm = sg30_invert_ct_core(dm, em, fm, gm, k_modinfo30_secp_p)
  assert_eq(vmm, 0)
  assert_true(sg30_wb_is_all_zero(dm))
  assert_true(sg30_wb_is_all_zero(em))
  assert_true(sg30_wb_is_all_zero(fm))
  assert_true(sg30_wb_is_all_zero(gm))

  //    (b) composite modulus m = 15, g = 6 (gcd(15, 6) = 3 != 1)
  let comp_m : ModInfo30 = {
    m0: 15,
    m1: 0,
    m2: 0,
    m3: 0,
    m4: 0,
    m5: 0,
    m6: 0,
    m7: 0,
    m8: 0,
    inv30: 0x3777_7777U, // 15 * 0x37777777 mod 2^30 = 1 (check: 15 * (2^30+1)/15? wait: 2^30 mod 15 = 4 -> 15*inv = 1 mod 2^30)
  }
  // Exact inverse of 15 mod 2^30: 15 * 0x11111111 = 0xFFFFFFFF = -1 mod 2^32, so 15 * 0x2EEEEEEE?
  // 15 * 0x2EEEEEFF: check 15 * (-0x11111111) mod 2^30 = 15 * (0x40000000 - 0x11111111) = 15 * 0x2EEEEEEF = 1 mod 2^30!
  let comp_m_exact : ModInfo30 = { ..comp_m, inv30: 0x2EEE_EEEFU }
  assert_eq((15U * comp_m_exact.inv30) & SG30_M30_U, 1U)
  let dc = sg30_wb_zero()
  let ec = sg30_wb_one()
  let fc = sg30_wb_from_mod(comp_m_exact)
  let gc : Signed30 = { v0: 6, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: 0 }
  let vmc = sg30_invert_ct_core(dc, ec, fc, gc, comp_m_exact)
  assert_eq(vmc, 0)
  assert_true(sg30_wb_is_all_zero(dc))
  assert_true(sg30_wb_is_all_zero(ec))
  assert_true(sg30_wb_is_all_zero(fc))
  assert_true(sg30_wb_is_all_zero(gc))
}

///|
test "sfc022_end_to_end_signature_withheld_on_zeroed_inverse" {
  // When SafeGCD30 masks a failed/zero inverse to 0, ECDSA ct_sign_s MUST withhold the signature (None).
  let r_secp = FnSecp256k1::from_u64(7UL).to_nonzero().unwrap()
  let d_secp = SecretScalarSecp256k1::from_nonzero(
    FnSecp256k1::from_u64(11UL).to_nonzero().unwrap(),
  )
  let z_secp = FnSecp256k1::from_u64(13UL)
  let k_zero_secp : SecretScalarSecp256k1 = { inner: @core.U256::zero() }
  assert_true(
    SecretScalarSecp256k1::ct_sign_s(k_zero_secp, r_secp, d_secp, z_secp)
    is None,
  )
  // Valid nonzero k succeeds:
  let k_ok_secp = SecretScalarSecp256k1::from_nonzero(
    FnSecp256k1::from_u64(19UL).to_nonzero().unwrap(),
  )
  assert_true(
    SecretScalarSecp256k1::ct_sign_s(k_ok_secp, r_secp, d_secp, z_secp)
    is Some(_),
  )

  // Same for P-256:
  let r_p256 = FnP256::from_u64(7UL).to_nonzero().unwrap()
  let d_p256 = SecretScalarP256::from_nonzero(
    FnP256::from_u64(11UL).to_nonzero().unwrap(),
  )
  let z_p256 = FnP256::from_u64(13UL)
  let k_zero_p256 : SecretScalarP256 = { inner: @core.U256::zero() }
  assert_true(
    SecretScalarP256::ct_sign_s(k_zero_p256, r_p256, d_p256, z_p256) is None,
  )
  let k_ok_p256 = SecretScalarP256::from_nonzero(
    FnP256::from_u64(19UL).to_nonzero().unwrap(),
  )
  assert_true(
    SecretScalarP256::ct_sign_s(k_ok_p256, r_p256, d_p256, z_p256) is Some(_),
  )
}

///|
test "sfc022_checked_field_and_scalar_mask_propagation" {
  // 1. Branchless valid_mask converters accept ONLY -1 and fail closed on 0 or corrupted values.
  assert_eq(sg30_valid_mask_to_u64(-1), 0xFFFF_FFFF_FFFF_FFFFUL)
  assert_true(sg30_valid_mask_to_choice(-1).to_bool())
  let bad_masks : Array[Int] = [0, 1, -2, 42, 0x7FFF_FFFF, -0x7FFF_FFFF]
  for i = 0; i < bad_masks.length(); i = i + 1 {
    assert_eq(sg30_valid_mask_to_u64(bad_masks[i]), 0UL)
    assert_false(sg30_valid_mask_to_choice(bad_masks[i]).to_bool())
  }

  // 2. Legitimate zero convention yields (0, true) / (0, -1) (distinct from faulted false / 0!).
  let (fp_k1_z, fp_k1_z_ok) = FpSecp256k1::zero().inv_ct_checked()
  assert_eq(fp_k1_z, FpSecp256k1::zero())
  assert_true(fp_k1_z_ok.to_bool())
  let (fp_p2_z, fp_p2_z_ok) = FpP256::zero().inv_ct_checked()
  assert_eq(fp_p2_z, FpP256::zero())
  assert_true(fp_p2_z_ok.to_bool())
  let (fn_k1_z, fn_k1_z_vm) = FnSecp256k1::zero().inv_ct_checked()
  assert_eq(fn_k1_z, FnSecp256k1::zero())
  assert_eq(fn_k1_z_vm, -1)
  let (fn_p2_z, fn_p2_z_vm) = FnP256::zero().inv_ct_checked()
  assert_eq(fn_p2_z, FnP256::zero())
  assert_eq(fn_p2_z_vm, -1)

  // 3. Valid nonzero inputs return (x^-1, true/-1) with x * x^-1 == 1 on all 4 field/scalar types.
  let fp_k1 = FpSecp256k1::from_u64(23UL)
  let (fp_k1_inv, fp_k1_ok) = fp_k1.inv_ct_checked()
  assert_true(fp_k1_ok.to_bool())
  assert_eq(fp_k1.mul(fp_k1_inv), FpSecp256k1::one())

  let fp_p2 = FpP256::from_u64(29UL)
  let (fp_p2_inv, fp_p2_ok) = fp_p2.inv_ct_checked()
  assert_true(fp_p2_ok.to_bool())
  assert_eq(fp_p2.mul(fp_p2_inv), FpP256::one())

  let fn_k1 = FnSecp256k1::from_u64(31UL)
  let (fn_k1_inv, fn_k1_vm) = fn_k1.inv_ct_checked()
  assert_eq(fn_k1_vm, -1)
  assert_eq(fn_k1.mul(fn_k1_inv), FnSecp256k1::one())

  let fn_p2 = FnP256::from_u64(37UL)
  let (fn_p2_inv, fn_p2_vm) = fn_p2.inv_ct_checked()
  assert_eq(fn_p2_vm, -1)
  assert_eq(fn_p2.mul(fn_p2_inv), FnP256::one())

  // 4. SecretScalar*::ct_inv_checked returns valid_mask == -1 on valid nonzero secrets.
  let sk_k1 = SecretScalarSecp256k1::from_nonzero(fn_k1.to_nonzero().unwrap())
  let (_, vm_k1) = sk_k1.ct_inv_checked()
  assert_eq(vm_k1, -1)
  let sk_p2 = SecretScalarP256::from_nonzero(fn_p2.to_nonzero().unwrap())
  let (_, vm_p2) = sk_p2.ct_inv_checked()
  assert_eq(vm_p2, -1)

  // 5. Out-of-range faulted input g == M on safegcd30_*_n_inv_ct returns (0, valid_mask == 0)
  //    and Fn*::inv_ct_checked surfaces valid_mask == 0 (distinct from 0 -> (0, -1))!
  let (bad_k1_inv, bad_k1_vm) = safegcd30_secp_n_inv_ct(k_secp256k1_n)
  assert_eq(bad_k1_vm, 0)
  assert_eq(bad_k1_inv, @core.U256::zero())
  let (bad_p2_inv, bad_p2_vm) = safegcd30_p256_n_inv_ct(k_p256_n)
  assert_eq(bad_p2_vm, 0)
  assert_eq(bad_p2_inv, @core.U256::zero())
  let bad_fn_k1 : FnSecp256k1 = { inner: k_secp256k1_n }
  let (bad_fn_k1_inv, bad_fn_k1_vm) = bad_fn_k1.inv_ct_checked()
  assert_eq(bad_fn_k1_inv, FnSecp256k1::zero())
  assert_eq(bad_fn_k1_vm, 0)
  let bad_fn_p2 : FnP256 = { mont: k_p256_n }
  let (bad_fn_p2_inv, bad_fn_p2_vm) = bad_fn_p2.inv_ct_checked()
  assert_eq(bad_fn_p2_inv, FnP256::zero())
  assert_eq(bad_fn_p2_vm, 0)
}

///|
test "sfc022_forced_nonconvergence_signer_withholds" {
  // Force non-convergence with < 20 batches (1, 10 batches) on real secp256k1 & P-256
  // scalar moduli using valid nonzero nonces k, and verify BOTH:
  //   (a) the faulted inverse returns valid_mask == 0 and ct_sign_s_from_inv withholds (None);
  //   (b) even with a FORGED NONZERO k_inv paired with valid_mask == 0 (or non-(-1) mask),
  //       ct_sign_s_from_inv explicitly withholds (None), proving mask folding is active!
  let r_secp = FnSecp256k1::from_u64(7UL).to_nonzero().unwrap()
  let d_secp = SecretScalarSecp256k1::from_nonzero(
    FnSecp256k1::from_u64(11UL).to_nonzero().unwrap(),
  )
  let z_secp = FnSecp256k1::from_u64(13UL)
  let k_u256_secp = sg30_wb_bi_to_u256(
    u256_to_bi(k_secp256k1_n) - @bigint.BigInt::from_int(2),
  )
  let k_secp : SecretScalarSecp256k1 = { inner: k_u256_secp }

  let short_batches : Array[Int] = [1, 10]
  for bi = 0; bi < short_batches.length(); bi = bi + 1 {
    let d = sg30_wb_zero()
    let e = sg30_wb_one()
    let f = sg30_wb_from_mod(k_modinfo30_secp_n)
    let g = signed30_from_u256(k_u256_secp)
    let vm = sg30_wb_run_with_batches(
      short_batches[bi], d, e, f, g, k_modinfo30_secp_n,
    )
    assert_eq(vm, 0)
    let k_inv_faulted : SecretScalarSecp256k1 = { inner: signed30_to_u256(d) }
    assert_true(
      SecretScalarSecp256k1::ct_sign_s_from_inv(
        k_inv_faulted, vm, r_secp, d_secp, z_secp,
      )
      is None,
    )
  }

  // Positive control at full 20 batches matches live ct_sign_s bit-identically:
  let (k_inv_ok_k1, vm_ok_k1) = k_secp.ct_inv_checked()
  assert_eq(vm_ok_k1, -1)
  let sig_ok_k1 = SecretScalarSecp256k1::ct_sign_s_from_inv(
    k_inv_ok_k1, vm_ok_k1, r_secp, d_secp, z_secp,
  )
  assert_eq(
    sig_ok_k1,
    SecretScalarSecp256k1::ct_sign_s(k_secp, r_secp, d_secp, z_secp),
  )
  assert_true(sig_ok_k1 is Some(_))

  // Negative control: forged NONZERO k_inv with valid_mask == 0 or 1 MUST still return None!
  assert_true(
    SecretScalarSecp256k1::ct_sign_s_from_inv(
      k_inv_ok_k1, 0, r_secp, d_secp, z_secp,
    )
    is None,
  )
  assert_true(
    SecretScalarSecp256k1::ct_sign_s_from_inv(
      k_inv_ok_k1, 1, r_secp, d_secp, z_secp,
    )
    is None,
  )

  // Mirror checks for P-256:
  let r_p256 = FnP256::from_u64(7UL).to_nonzero().unwrap()
  let d_p256 = SecretScalarP256::from_nonzero(
    FnP256::from_u64(11UL).to_nonzero().unwrap(),
  )
  let z_p256 = FnP256::from_u64(13UL)
  let k_u256_p256 = sg30_wb_bi_to_u256(
    u256_to_bi(k_p256_n) - @bigint.BigInt::from_int(2),
  )
  let k_p256 : SecretScalarP256 = { inner: k_u256_p256 }

  for bi = 0; bi < short_batches.length(); bi = bi + 1 {
    let d = sg30_wb_zero()
    let e = sg30_wb_one()
    let f = sg30_wb_from_mod(k_modinfo30_p256_n)
    let g = signed30_from_u256(k_u256_p256)
    let vm = sg30_wb_run_with_batches(
      short_batches[bi], d, e, f, g, k_modinfo30_p256_n,
    )
    assert_eq(vm, 0)
    let k_inv_faulted : SecretScalarP256 = { inner: signed30_to_u256(d) }
    assert_true(
      SecretScalarP256::ct_sign_s_from_inv(
        k_inv_faulted, vm, r_p256, d_p256, z_p256,
      )
      is None,
    )
  }

  let (k_inv_ok_p2, vm_ok_p2) = k_p256.ct_inv_checked()
  assert_eq(vm_ok_p2, -1)
  let sig_ok_p2 = SecretScalarP256::ct_sign_s_from_inv(
    k_inv_ok_p2, vm_ok_p2, r_p256, d_p256, z_p256,
  )
  assert_eq(
    sig_ok_p2,
    SecretScalarP256::ct_sign_s(k_p256, r_p256, d_p256, z_p256),
  )
  assert_true(sig_ok_p2 is Some(_))

  assert_true(
    SecretScalarP256::ct_sign_s_from_inv(
      k_inv_ok_p2, 0, r_p256, d_p256, z_p256,
    )
    is None,
  )
  assert_true(
    SecretScalarP256::ct_sign_s_from_inv(
      k_inv_ok_p2, 1, r_p256, d_p256, z_p256,
    )
    is None,
  )
}
