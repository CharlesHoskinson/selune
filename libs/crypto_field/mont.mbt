///|
/// Internal branchless modular, zero-allocation 8×32 CIOS Montgomery arithmetic,
/// and pure-portable public Binary Extended GCD modular inversion (`ALG-Q3`, `ALG-F2`).
///
/// Invariants:
/// - Zero `/` or `%` anywhere.
/// - Zero secret-dependent branches in all CT/Montgomery functions.
/// - Zero closures, zero `MutLocal`, zero intermediate struct allocations in hot loops.

///|
/// Branchless 64-bit unsigned borrow bit of `a - b`: `1UL` iff `a < b`, else `0UL`.
fn sbb_borrow_bit(a : UInt64, b : UInt64, diff : UInt64) -> UInt64 {
  ((a.lnot() & b) | ((a.lnot() | b) & diff)) >> 63
}

///|
/// Branchless single conditional subtraction: returns `x - m` if `x >= m`, else `x`.
/// Pure bitwise (zero branches, zero intermediate struct allocations).
fn ct_sub_if_ge(x : @core.U256, m : @core.U256) -> @core.U256 {
  ct_sub_if_ge_pure(x, m)
}

///|
/// Branchless single conditional subtraction of `m` from `x` (pure bitwise, zero `if`).
fn ct_sub_if_ge_pure(x : @core.U256, m : @core.U256) -> @core.U256 {
  let d0 = x.l0 - m.l0
  let b0 = sbb_borrow_bit(x.l0, m.l0, d0)
  let d1_a = x.l1 - m.l1
  let b1_a = sbb_borrow_bit(x.l1, m.l1, d1_a)
  let d1 = d1_a - b0
  let b1 = b1_a | sbb_borrow_bit(d1_a, b0, d1)
  let d2_a = x.l2 - m.l2
  let b2_a = sbb_borrow_bit(x.l2, m.l2, d2_a)
  let d2 = d2_a - b1
  let b2 = b2_a | sbb_borrow_bit(d2_a, b1, d2)
  let d3_a = x.l3 - m.l3
  let b3_a = sbb_borrow_bit(x.l3, m.l3, d3_a)
  let d3 = d3_a - b2
  let borrow = b3_a | sbb_borrow_bit(d3_a, b2, d3)
  let mask = 0UL - (1UL ^ borrow)
  @core.U256::from_limbs(
    x.l0 ^ (mask & (x.l0 ^ d0)),
    x.l1 ^ (mask & (x.l1 ^ d1)),
    x.l2 ^ (mask & (x.l2 ^ d2)),
    x.l3 ^ (mask & (x.l3 ^ d3)),
  )
}

///|
/// Zero-allocation, branchless 8×32-bit CIOS Montgomery multiplication:
/// computes `a * b * R^{-1} mod m` where `R = 2^256`, `m` is odd with `m < 2^256`,
/// `m0inv` is the 64-bit value `-m^{-1} mod 2^64` matching `UInt64` (the 8×32 CIOS
/// reduction step reads its low 32 bits `m0inv & 0xFFFF_FFFFUL == -m^{-1} mod 2^32`),
/// and `0 <= a, b < m`. Output strictly in `[0, m - 1]`.
///
/// Bound proof: at every step, `t0..t7 <= 2^32 - 1`, `ai <= 2^32 - 1`, `b_j <= 2^32 - 1`,
/// `m_j <= 2^32 - 1`, `q <= 2^32 - 1`, and `carry <= 2^32 - 1`, so each multiply-accumulate
/// `t_j + ai * b_j + carry` (and `u_j + q * m_j + carry`) is bounded by
/// `(2^32 - 1) + (2^32 - 1)^2 + (2^32 - 1) = (2^32 - 1)(2^32 + 1) = 2^64 - 1`: exact zero
/// `UInt64` overflow. The unmasked overflow word `t8` is never multiplied (`0 <= t8 <= 1`
/// at loop entry and exit because the partial accumulator stays strictly below `2 * m < 2^257`;
/// within a pass `p8 = t8 + (p7 >> 32) <= 2^32`), and triggers the final branchless subtraction
/// of `m` when `t8 == 1`. Zero closures, zero intermediate allocations.
fn mont_mul_u256(
  a : @core.U256,
  b : @core.U256,
  m : @core.U256,
  m0inv : UInt64,
) -> @core.U256 {
  let mask32 = 0xFFFF_FFFFUL
  let m0inv32 = m0inv & mask32

  let b0 = b.l0 & mask32
  let b1 = b.l0 >> 32
  let b2 = b.l1 & mask32
  let b3 = b.l1 >> 32
  let b4 = b.l2 & mask32
  let b5 = b.l2 >> 32
  let b6 = b.l3 & mask32
  let b7 = b.l3 >> 32

  let m0 = m.l0 & mask32
  let m1 = m.l0 >> 32
  let m2 = m.l1 & mask32
  let m3 = m.l1 >> 32
  let m4 = m.l2 & mask32
  let m5 = m.l2 >> 32
  let m6 = m.l3 & mask32
  let m7 = m.l3 >> 32

  let mut t0 = 0UL
  let mut t1 = 0UL
  let mut t2 = 0UL
  let mut t3 = 0UL
  let mut t4 = 0UL
  let mut t5 = 0UL
  let mut t6 = 0UL
  let mut t7 = 0UL
  let mut t8 = 0UL

  // Fully unrolled 8-pass CIOS over the 8 32-bit limbs of `a`:
  // zero loop, zero switch/jump-table (`jmp *%rdx`), zero extra shift-register
  // state, and identical straight-line execution on both x86-64 and ARM64.
  {
    let ai = a.l0 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }
  {
    let ai = a.l0 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }
  {
    let ai = a.l1 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }
  {
    let ai = a.l1 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }
  {
    let ai = a.l2 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }
  {
    let ai = a.l2 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }
  {
    let ai = a.l3 & mask32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }
  {
    let ai = a.l3 >> 32
    let p0 = t0 + ai * b0
    let p1 = t1 + ai * b1 + (p0 >> 32)
    let p2 = t2 + ai * b2 + (p1 >> 32)
    let p3 = t3 + ai * b3 + (p2 >> 32)
    let p4 = t4 + ai * b4 + (p3 >> 32)
    let p5 = t5 + ai * b5 + (p4 >> 32)
    let p6 = t6 + ai * b6 + (p5 >> 32)
    let p7 = t7 + ai * b7 + (p6 >> 32)
    let p8 = t8 + (p7 >> 32)
    let u0 = p0 & mask32
    let u1 = p1 & mask32
    let u2 = p2 & mask32
    let u3 = p3 & mask32
    let u4 = p4 & mask32
    let u5 = p5 & mask32
    let u6 = p6 & mask32
    let u7 = p7 & mask32
    let u8 = p8 & mask32
    let u9 = p8 >> 32
    let q = (u0 * m0inv32) & mask32
    let r0 = u0 + q * m0
    let r1 = u1 + q * m1 + (r0 >> 32)
    let r2 = u2 + q * m2 + (r1 >> 32)
    let r3 = u3 + q * m3 + (r2 >> 32)
    let r4 = u4 + q * m4 + (r3 >> 32)
    let r5 = u5 + q * m5 + (r4 >> 32)
    let r6 = u6 + q * m6 + (r5 >> 32)
    let r7 = u7 + q * m7 + (r6 >> 32)
    let r8 = u8 + (r7 >> 32)
    t0 = r1 & mask32
    t1 = r2 & mask32
    t2 = r3 & mask32
    t3 = r4 & mask32
    t4 = r5 & mask32
    t5 = r6 & mask32
    t6 = r7 & mask32
    t7 = r8 & mask32
    t8 = u9 + (r8 >> 32)
  }

  let l0 = t0 | (t1 << 32)
  let l1 = t2 | (t3 << 32)
  let l2 = t4 | (t5 << 32)
  let l3 = t6 | (t7 << 32)

  // Final branchless conditional subtraction of `m` (bound: t8 * 2^256 + l < 2 * m)
  let d0 = l0 - m.l0
  let br0 = sbb_borrow_bit(l0, m.l0, d0)
  let d1_a = l1 - m.l1
  let br1_a = sbb_borrow_bit(l1, m.l1, d1_a)
  let d1 = d1_a - br0
  let br1 = br1_a | sbb_borrow_bit(d1_a, br0, d1)
  let d2_a = l2 - m.l2
  let br2_a = sbb_borrow_bit(l2, m.l2, d2_a)
  let d2 = d2_a - br1
  let br2 = br2_a | sbb_borrow_bit(d2_a, br1, d2)
  let d3_a = l3 - m.l3
  let br3_a = sbb_borrow_bit(l3, m.l3, d3_a)
  let d3 = d3_a - br2
  let borrow = br3_a | sbb_borrow_bit(d3_a, br2, d3)

  let do_sub = t8 | (1UL ^ borrow)
  let mask = 0UL - do_sub
  @core.U256::from_limbs(
    l0 ^ (mask & (l0 ^ d0)),
    l1 ^ (mask & (l1 ^ d1)),
    l2 ^ (mask & (l2 ^ d2)),
    l3 ^ (mask & (l3 ^ d3)),
  )
}

///|
/// Convert canonical `0 <= x < m` into Montgomery form `(x * R) mod m`.
fn mont_from_normal(
  x : @core.U256,
  r2 : @core.U256,
  m : @core.U256,
  m0inv : UInt64,
) -> @core.U256 {
  mont_mul_u256(x, r2, m, m0inv)
}

///|
/// Convert Montgomery form `(x * R) mod m` back to canonical normal form `x mod m` in `[0, m - 1]`.
fn mont_to_normal(
  x_mont : @core.U256,
  m : @core.U256,
  m0inv : UInt64,
) -> @core.U256 {
  mont_mul_u256(x_mont, @core.U256::one(), m, m0inv)
}

///|
/// Total branchless `U512` reduction into Montgomery form `((x mod m) * R) mod m`.
/// Valid for ALL `x : U512` up to `2^512 - 1` whenever `2^255 < m < 2^256` (`P-256 p` and `n`).
fn mont_reduce_u512_total(
  x : @core.U512,
  r2 : @core.U256,
  m : @core.U256,
  m0inv : UInt64,
) -> @core.U256 {
  let lo_c = ct_sub_if_ge_pure(x.lo, m)
  let hi_c = ct_sub_if_ge_pure(x.hi, m)
  let hi_times_r = mont_mul_u256(hi_c, r2, m, m0inv)
  let sum_norm = lo_c.add_mod(hi_times_r, m)
  mont_from_normal(sum_norm, r2, m, m0inv)
}

///|
/// Exact restoring binary modular remainder `a mod m` for any non-zero `m` (ZERO `/` or `%`).
/// Fast-paths `a < m` and `m <= a < 2m` in O(1); handles arbitrary small odd moduli `m >= 3`
/// with 256-bit `a` cleanly in `<= 256` shift-and-subtract steps (`LOW-01`).
fn rem_u256_by_u256_public(a : @core.U256, m : @core.U256) -> @core.U256 {
  if @core.ct_lt_u256(a, m).to_bool() {
    return a
  }
  let sub1 = a.sbb(m, 0UL)
  if sub1.borrow == 0UL && @core.ct_lt_u256(sub1.value, m).to_bool() {
    return sub1.value
  }
  let mut r0 = 0UL
  let mut r1 = 0UL
  let mut r2 = 0UL
  let mut r3 = 0UL
  for limb_idx = 3; limb_idx >= 0; limb_idx = limb_idx - 1 {
    let w = match limb_idx {
      0 => a.l0
      1 => a.l1
      2 => a.l2
      _ => a.l3
    }
    for bit = 63; bit >= 0; bit = bit - 1 {
      let hi = r3 >> 63
      let in_bit = (w >> bit) & 1UL
      r3 = (r3 << 1) | (r2 >> 63)
      r2 = (r2 << 1) | (r1 >> 63)
      r1 = (r1 << 1) | (r0 >> 63)
      r0 = (r0 << 1) | in_bit
      let cur = @core.U256::from_limbs(r0, r1, r2, r3)
      if hi != 0UL || !@core.ct_lt_u256(cur, m).to_bool() {
        let diff = cur.sbb(m, 0UL).value
        r0 = diff.l0
        r1 = diff.l1
        r2 = diff.l2
        r3 = diff.l3
      }
    }
  }
  @core.U256::from_limbs(r0, r1, r2, r3)
}

///|
/// Pure portable public modular inverse `a^{-1} mod m` via Binary Extended Euclidean Algorithm
/// (Hankerson–Menezes–Vanstone Alg 2.22): ZERO `/` or `%`, ZERO heap allocations inside loop!
///
/// SECURITY: Data-dependent branches — MUST ONLY be used on PUBLIC verification values
/// (such as ECDSA signature scalar `s`), NEVER on secret nonces `k` or secret keys `d`!
/// Total & guaranteed-terminating for all `(a, m)`:
/// - Rejects even `m` or `m <= 2` returning `U256::zero()`.
/// - Reduces `a` modulo `m` exactly (O(1) for `a < 2m`, exact binary restoring reduction for
///   arbitrary small odd moduli `m >= 3`); if `a mod m == 0`, returns `U256::zero()` in O(1).
/// - Enforces hard deterministic loop bound (`<= 512` iterations) and guards `u != 0 && v != 0`.
fn inv_mod_odd_u256_public(a : @core.U256, m : @core.U256) -> @core.U256 {
  let m0 = m.l0
  let m1 = m.l1
  let m2 = m.l2
  let m3 = m.l3
  if (m0 & 1UL) == 0UL || (m0 <= 2UL && m1 == 0UL && m2 == 0UL && m3 == 0UL) {
    return @core.U256::zero()
  }

  let a_red = rem_u256_by_u256_public(a, m)
  if (a_red.l0 | a_red.l1 | a_red.l2 | a_red.l3) == 0UL {
    return @core.U256::zero()
  }

  let mut u0 = a_red.l0
  let mut u1 = a_red.l1
  let mut u2 = a_red.l2
  let mut u3 = a_red.l3

  let mut v0 = m0
  let mut v1 = m1
  let mut v2 = m2
  let mut v3 = m3

  let mut x1_0 = 1UL
  let mut x1_1 = 0UL
  let mut x1_2 = 0UL
  let mut x1_3 = 0UL

  let mut x2_0 = 0UL
  let mut x2_1 = 0UL
  let mut x2_2 = 0UL
  let mut x2_3 = 0UL

  let mut steps = 0
  while steps < 512 &&
        !((u0 == 1UL && u1 == 0UL && u2 == 0UL && u3 == 0UL) ||
          (v0 == 1UL && v1 == 0UL && v2 == 0UL && v3 == 0UL)) {
    steps = steps + 1
    if (u0 | u1 | u2 | u3) == 0UL || (v0 | v1 | v2 | v3) == 0UL {
      return @core.U256::zero()
    }
    // Strip trailing zeros from u (guaranteed u != 0)
    while (u0 & 1UL) == 0UL {
      u0 = (u0 >> 1) | (u1 << 63)
      u1 = (u1 >> 1) | (u2 << 63)
      u2 = (u2 >> 1) | (u3 << 63)
      u3 = u3 >> 1
      if (x1_0 & 1UL) == 0UL {
        x1_0 = (x1_0 >> 1) | (x1_1 << 63)
        x1_1 = (x1_1 >> 1) | (x1_2 << 63)
        x1_2 = (x1_2 >> 1) | (x1_3 << 63)
        x1_3 = x1_3 >> 1
      } else {
        // x1 = (x1 + m) >> 1 (exact 257-bit shift)
        let s0 = x1_0 + m0
        let c0 = if s0 < x1_0 { 1UL } else { 0UL }
        let s1a = x1_1 + m1
        let c1a = if s1a < x1_1 { 1UL } else { 0UL }
        let s1 = s1a + c0
        let c1 = c1a | (if s1 < s1a { 1UL } else { 0UL })
        let s2a = x1_2 + m2
        let c2a = if s2a < x1_2 { 1UL } else { 0UL }
        let s2 = s2a + c1
        let c2 = c2a | (if s2 < s2a { 1UL } else { 0UL })
        let s3a = x1_3 + m3
        let c3a = if s3a < x1_3 { 1UL } else { 0UL }
        let s3 = s3a + c2
        let c3 = c3a | (if s3 < s3a { 1UL } else { 0UL })
        x1_0 = (s0 >> 1) | (s1 << 63)
        x1_1 = (s1 >> 1) | (s2 << 63)
        x1_2 = (s2 >> 1) | (s3 << 63)
        x1_3 = (s3 >> 1) | (c3 << 63)
      }
    }

    // Strip trailing zeros from v (guaranteed v != 0)
    while (v0 & 1UL) == 0UL {
      v0 = (v0 >> 1) | (v1 << 63)
      v1 = (v1 >> 1) | (v2 << 63)
      v2 = (v2 >> 1) | (v3 << 63)
      v3 = v3 >> 1
      if (x2_0 & 1UL) == 0UL {
        x2_0 = (x2_0 >> 1) | (x2_1 << 63)
        x2_1 = (x2_1 >> 1) | (x2_2 << 63)
        x2_2 = (x2_2 >> 1) | (x2_3 << 63)
        x2_3 = x2_3 >> 1
      } else {
        let s0 = x2_0 + m0
        let c0 = if s0 < x2_0 { 1UL } else { 0UL }
        let s1a = x2_1 + m1
        let c1a = if s1a < x2_1 { 1UL } else { 0UL }
        let s1 = s1a + c0
        let c1 = c1a | (if s1 < s1a { 1UL } else { 0UL })
        let s2a = x2_2 + m2
        let c2a = if s2a < x2_2 { 1UL } else { 0UL }
        let s2 = s2a + c1
        let c2 = c2a | (if s2 < s2a { 1UL } else { 0UL })
        let s3a = x2_3 + m3
        let c3a = if s3a < x2_3 { 1UL } else { 0UL }
        let s3 = s3a + c2
        let c3 = c3a | (if s3 < s3a { 1UL } else { 0UL })
        x2_0 = (s0 >> 1) | (s1 << 63)
        x2_1 = (s1 >> 1) | (s2 << 63)
        x2_2 = (s2 >> 1) | (s3 << 63)
        x2_3 = (s3 >> 1) | (c3 << 63)
      }
    }

    // Compare u >= v
    let u_ge_v = if u3 != v3 {
      u3 > v3
    } else if u2 != v2 {
      u2 > v2
    } else if u1 != v1 {
      u1 > v1
    } else {
      u0 >= v0
    }

    if u_ge_v {
      // u = u - v
      let d0 = u0 - v0
      let b0 = if u0 < v0 { 1UL } else { 0UL }
      let d1a = u1 - v1
      let b1a = if u1 < v1 { 1UL } else { 0UL }
      let d1 = d1a - b0
      let b1 = b1a | (if d1a < b0 { 1UL } else { 0UL })
      let d2a = u2 - v2
      let b2a = if u2 < v2 { 1UL } else { 0UL }
      let d2 = d2a - b1
      let b2 = b2a | (if d2a < b1 { 1UL } else { 0UL })
      let d3 = u3 - v3 - b2
      u0 = d0
      u1 = d1
      u2 = d2
      u3 = d3

      // x1 = (x1 - x2) mod m
      let q0 = x1_0 - x2_0
      let qb0 = if x1_0 < x2_0 { 1UL } else { 0UL }
      let q1a = x1_1 - x2_1
      let qb1a = if x1_1 < x2_1 { 1UL } else { 0UL }
      let q1 = q1a - qb0
      let qb1 = qb1a | (if q1a < qb0 { 1UL } else { 0UL })
      let q2a = x1_2 - x2_2
      let qb2a = if x1_2 < x2_2 { 1UL } else { 0UL }
      let q2 = q2a - qb1
      let qb2 = qb2a | (if q2a < qb1 { 1UL } else { 0UL })
      let q3a = x1_3 - x2_3
      let qb3a = if x1_3 < x2_3 { 1UL } else { 0UL }
      let q3 = q3a - qb2
      let qborrow = qb3a | (if q3a < qb2 { 1UL } else { 0UL })
      if qborrow != 0UL {
        let a0 = q0 + m0
        let ac0 = if a0 < q0 { 1UL } else { 0UL }
        let a1a = q1 + m1
        let ac1a = if a1a < q1 { 1UL } else { 0UL }
        let a1 = a1a + ac0
        let ac1 = ac1a | (if a1 < a1a { 1UL } else { 0UL })
        let a2a = q2 + m2
        let ac2a = if a2a < q2 { 1UL } else { 0UL }
        let a2 = a2a + ac1
        let ac2 = ac2a | (if a2 < a2a { 1UL } else { 0UL })
        let a3 = q3 + m3 + ac2
        x1_0 = a0
        x1_1 = a1
        x1_2 = a2
        x1_3 = a3
      } else {
        x1_0 = q0
        x1_1 = q1
        x1_2 = q2
        x1_3 = q3
      }
    } else {
      // v = v - u
      let d0 = v0 - u0
      let b0 = if v0 < u0 { 1UL } else { 0UL }
      let d1a = v1 - u1
      let b1a = if v1 < u1 { 1UL } else { 0UL }
      let d1 = d1a - b0
      let b1 = b1a | (if d1a < b0 { 1UL } else { 0UL })
      let d2a = v2 - u2
      let b2a = if v2 < u2 { 1UL } else { 0UL }
      let d2 = d2a - b1
      let b2 = b2a | (if d2a < b1 { 1UL } else { 0UL })
      let d3 = v3 - u3 - b2
      v0 = d0
      v1 = d1
      v2 = d2
      v3 = d3

      // x2 = (x2 - x1) mod m
      let q0 = x2_0 - x1_0
      let qb0 = if x2_0 < x1_0 { 1UL } else { 0UL }
      let q1a = x2_1 - x1_1
      let qb1a = if x2_1 < x1_1 { 1UL } else { 0UL }
      let q1 = q1a - qb0
      let qb1 = qb1a | (if q1a < qb0 { 1UL } else { 0UL })
      let q2a = x2_2 - x1_2
      let qb2a = if x2_2 < x1_2 { 1UL } else { 0UL }
      let q2 = q2a - qb1
      let qb2 = qb2a | (if q2a < qb1 { 1UL } else { 0UL })
      let q3a = x2_3 - x1_3
      let qb3a = if x2_3 < x1_3 { 1UL } else { 0UL }
      let q3 = q3a - qb2
      let qborrow = qb3a | (if q3a < qb2 { 1UL } else { 0UL })
      if qborrow != 0UL {
        let a0 = q0 + m0
        let ac0 = if a0 < q0 { 1UL } else { 0UL }
        let a1a = q1 + m1
        let ac1a = if a1a < q1 { 1UL } else { 0UL }
        let a1 = a1a + ac0
        let ac1 = ac1a | (if a1 < a1a { 1UL } else { 0UL })
        let a2a = q2 + m2
        let ac2a = if a2a < q2 { 1UL } else { 0UL }
        let a2 = a2a + ac1
        let ac2 = ac2a | (if a2 < a2a { 1UL } else { 0UL })
        let a3 = q3 + m3 + ac2
        x2_0 = a0
        x2_1 = a1
        x2_2 = a2
        x2_3 = a3
      } else {
        x2_0 = q0
        x2_1 = q1
        x2_2 = q2
        x2_3 = q3
      }
    }
  }

  if u0 == 1UL && u1 == 0UL && u2 == 0UL && u3 == 0UL {
    @core.U256::from_limbs(x1_0, x1_1, x1_2, x1_3)
  } else if v0 == 1UL && v1 == 0UL && v2 == 0UL && v3 == 0UL {
    @core.U256::from_limbs(x2_0, x2_1, x2_2, x2_3)
  } else {
    @core.U256::zero()
  }
}
