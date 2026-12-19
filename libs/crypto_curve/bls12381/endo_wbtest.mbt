// Tests of `endo.mbt`. Each test compares a function that uses an
// endomorphism with the plain definition: multiplication by `r` for the
// subgroup, and the fixed-window multiplication `g1_mul_be` / `g2_mul_be`.

///|
/// `[k] p` for a non-negative scalar given as big-endian bytes. The function
/// uses a fixed window of 4 bits. It is correct for every point of the curve,
/// in or out of the subgroup. It is the reference for the tests.
fn g1_mul_be(p : G1, k : Bytes) -> G1 {
  let n = k.length()
  let mut start = 0
  while start < n && k[start] == b'\x00' {
    start = start + 1
  }
  if start == n || g1_is_zero(p) {
    return g1_zero()
  }
  let table : FixedArray[G1] = FixedArray::make(16, g1_zero())
  table[1] = p
  for i = 2; i < 16; i = i + 1 {
    table[i] = if i % 2 == 0 {
      g1_double(table[i / 2])
    } else {
      g1_add(table[i - 1], p)
    }
  }
  let mut acc = g1_zero()
  for i = start; i < n; i = i + 1 {
    let b = k[i].to_int()
    let hi = b >> 4
    let lo = b & 15
    acc = g1_double(g1_double(g1_double(g1_double(acc))))
    if hi != 0 {
      acc = g1_add(acc, table[hi])
    }
    acc = g1_double(g1_double(g1_double(g1_double(acc))))
    if lo != 0 {
      acc = g1_add(acc, table[lo])
    }
  }
  acc
}

///|
/// `true` if `[r] p` is the point at infinity. This is the definition of
/// the subgroup. Tests compare `g1_in_subgroup` with it.
fn g1_in_subgroup_slow(p : G1) -> Bool {
  g1_is_zero(g1_mul_be(p, scalar_r_be))
}

///|
/// `[k] p` for a non-negative scalar given as big-endian bytes. The function
/// uses a fixed window of 4 bits. It is correct for every point of the curve,
/// in or out of the subgroup. It is the reference for the tests.
fn g2_mul_be(p : G2, k : Bytes) -> G2 {
  let n = k.length()
  let mut start = 0
  while start < n && k[start] == b'\x00' {
    start = start + 1
  }
  if start == n || g2_is_zero(p) {
    return g2_zero()
  }
  let table : FixedArray[G2] = FixedArray::make(16, g2_zero())
  table[1] = p
  for i = 2; i < 16; i = i + 1 {
    table[i] = if i % 2 == 0 {
      g2_double(table[i / 2])
    } else {
      g2_add(table[i - 1], p)
    }
  }
  let mut acc = g2_zero()
  for i = start; i < n; i = i + 1 {
    let b = k[i].to_int()
    let hi = b >> 4
    let lo = b & 15
    acc = g2_double(g2_double(g2_double(g2_double(acc))))
    if hi != 0 {
      acc = g2_add(acc, table[hi])
    }
    acc = g2_double(g2_double(g2_double(g2_double(acc))))
    if lo != 0 {
      acc = g2_add(acc, table[lo])
    }
  }
  acc
}

///|
/// `true` if `[r] p` is the point at infinity. This is the definition of
/// the subgroup. Tests compare `g2_in_subgroup` with it.
fn g2_in_subgroup_slow(p : G2) -> Bool {
  g2_is_zero(g2_mul_be(p, scalar_r_be))
}

///|
/// A deterministic sequence of integers below `2^(8 n)`.
fn endo_test_scalar(seed : Int, n : Int) -> @bigint.BigInt {
  let b : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  let mut s = (seed * 2654435 + 12345).reinterpret_as_uint()
  for i = 0; i < n; i = i + 1 {
    s = s * 1664525U + 1013904223U
    b[i] = (s >> 24).to_byte()
  }
  @bigint.BigInt::from_octets(Bytes::from_array(b))
}

///|
fn endo_test_scalars() -> Array[@bigint.BigInt] {
  let one = @bigint.BigInt::from_int(1)
  let out : Array[@bigint.BigInt] = [
    @bigint.BigInt::from_int(0),
    one,
    @bigint.BigInt::from_int(2),
    @bigint.BigInt::from_int(-1),
    @bigint.BigInt::from_int(-7),
    scalar_r,
    scalar_r - one,
    scalar_r + one,
    scalar_z,
    scalar_z - one,
    scalar_z + one,
    scalar_z2,
    scalar_z2 - one,
    scalar_z2 + one,
    scalar_z2 * scalar_z,
    scalar_z2 * scalar_z - one,
    (one << 4095) - one,
    -(one << 4095),
    (one << 128) - one,
    (one << 64) - one,
  ]
  for i = 0; i < 24; i = i + 1 {
    out.push(endo_test_scalar(i, 32))
  }
  for i = 0; i < 6; i = i + 1 {
    out.push(-endo_test_scalar(100 + i, 40))
  }
  out
}

///|
/// `k mod r` in `[0, r)`, as 32 big-endian bytes.
fn endo_test_be(k : @bigint.BigInt) -> Bytes {
  scalar_reduce(k).to_octets(length=32)
}

///|
test "g1: beta is a cube root of 1 and phi is the multiplication by -z^2" {
  assert_true(fp_eq(fp_mul(fp_sq(g1_beta), g1_beta), fp_one))
  assert_false(fp_eq(g1_beta, fp_one))
  let z2 = scalar_z2.to_octets(length=32)
  for i = 1; i < 5; i = i + 1 {
    let p = g1_mul_be(g1_gen, endo_test_be(endo_test_scalar(i, 32)))
    assert_true(g1_equal(g1_endo(p), g1_neg(g1_mul_be(p, z2))))
    assert_true(g1_equal(g1_mul_z(p), g1_mul_be(p, bls_x_abs_be)))
  }
}

///|
test "g2: psi is the multiplication by -z on G2" {
  for i = 1; i < 5; i = i + 1 {
    let p = g2_mul_be(g2_gen, endo_test_be(endo_test_scalar(i, 32)))
    assert_true(g2_equal(g2_psi(p), g2_neg(g2_mul_be(p, bls_x_abs_be))))
    assert_true(g2_equal(g2_mul_z(p), g2_mul_be(p, bls_x_abs_be)))
  }
}

///|
test "g1: the fast subgroup check equals the multiplication by r" {
  let mut inside = 0
  let mut outside = 0
  assert_true(g1_in_subgroup(g1_zero()))
  for i = 1; i <= 24; i = i + 1 {
    // A point of the curve. It is outside G1 with a very high probability.
    let c = g1_map_to_curve(fp_from_uint(i.reinterpret_as_uint()))
    // Its part in the cofactor torsion, and its part in G1.
    let torsion = g1_mul_be(c, scalar_r_be)
    let cleared = g1_clear_cofactor(c)
    let pts = [c, torsion, cleared, g1_add(torsion, cleared), g1_double(c)]
    for p in pts {
      let slow = g1_in_subgroup_slow(p)
      assert_eq(g1_in_subgroup(p), slow)
      if slow {
        inside = inside + 1
      } else {
        outside = outside + 1
      }
    }
  }
  assert_true(inside >= 24)
  assert_true(outside >= 48)
}

///|
test "g2: the fast subgroup check equals the multiplication by r" {
  let mut inside = 0
  let mut outside = 0
  assert_true(g2_in_subgroup(g2_zero()))
  for i = 1; i <= 12; i = i + 1 {
    let u : Fp2 = {
      c0: fp_from_uint(i.reinterpret_as_uint()),
      c1: fp_from_uint((7 * i + 1).reinterpret_as_uint()),
    }
    let c = g2_map_to_curve(u)
    let torsion = g2_mul_be(c, scalar_r_be)
    let cleared = g2_clear_cofactor(c)
    let pts = [c, torsion, cleared, g2_add(torsion, cleared), g2_double(c)]
    for p in pts {
      let slow = g2_in_subgroup_slow(p)
      assert_eq(g2_in_subgroup(p), slow)
      if slow {
        inside = inside + 1
      } else {
        outside = outside + 1
      }
    }
  }
  assert_true(inside >= 12)
  assert_true(outside >= 24)
}

///|
test "wnaf: the digits give the integer, and non-zero digits are odd and apart" {
  let cases : Array[(UInt64, UInt64)] = [
    (0UL, 0UL),
    (1UL, 0UL),
    (0xffff_ffff_ffff_ffffUL, 0UL),
    (0xffff_ffff_ffff_fff9UL, 0xac45_a401_0001_a402UL),
    (0xffff_ffff_ffff_ffefUL, 0xffff_ffff_ffff_ffffUL),
    (0x0123_4567_89ab_cdefUL, 0xfedc_ba98_7654_3210UL),
  ]
  for c in cases {
    let d = wnaf(c.0, c.1)
    let mut v = @bigint.BigInt::from_int(0)
    let mut last = -WNAF_W
    for i = d.length() - 1; i >= 0; i = i - 1 {
      v = v * @bigint.BigInt::from_int(2) + @bigint.BigInt::from_int(d[i])
    }
    for i = 0; i < d.length(); i = i + 1 {
      if d[i] != 0 {
        assert_true(d[i] % 2 != 0)
        assert_true(d[i] > -8 && d[i] < 8)
        assert_true(i - last >= WNAF_W)
        last = i
      }
    }
    assert_eq(
      v,
      (@bigint.BigInt::from_uint64(c.1) << 64) + @bigint.BigInt::from_uint64(c.0),
    )
  }
}

///|
test "g1: scalar multiplication equals the fixed-window multiplication" {
  let ks = endo_test_scalars()
  let p = g1_mul_be(g1_gen, endo_test_be(endo_test_scalar(77, 32)))
  for k in ks {
    assert_true(g1_equal(g1_scalar_mul(k, p), g1_mul_be(p, endo_test_be(k))))
  }
  assert_true(g1_is_zero(g1_scalar_mul(ks[10], g1_zero())))
  assert_true(g1_equal(g1_scalar_mul(ks[25], g1_gen), g1_mul_be(g1_gen, endo_test_be(ks[25]))))
}

///|
test "g2: scalar multiplication equals the fixed-window multiplication" {
  let ks = endo_test_scalars()
  let p = g2_mul_be(g2_gen, endo_test_be(endo_test_scalar(78, 32)))
  for k in ks {
    assert_true(g2_equal(g2_scalar_mul(k, p), g2_mul_be(p, endo_test_be(k))))
  }
  assert_true(g2_is_zero(g2_scalar_mul(ks[10], g2_zero())))
  assert_true(g2_equal(g2_scalar_mul(ks[25], g2_gen), g2_mul_be(g2_gen, endo_test_be(ks[25]))))
}

///|
test "multi-scalar multiplication equals the sum of the products" {
  let ks = endo_test_scalars()
  // 32 terms and more use the bucket method.
  for n in [0, 1, 2, 3, 17, 32, 33, 70] {
    let s : Array[@bigint.BigInt] = []
    let p1 : Array[G1] = []
    let p2 : Array[G2] = []
    let mut e1 = g1_zero()
    let mut e2 = g2_zero()
    for i = 0; i < n; i = i + 1 {
      let k = ks[(5 * i + n) % ks.length()]
      // Some points are the point at infinity, and some points repeat.
      // Each third point has `Z = 1`.
      let a0 = g1_mul_be(g1_gen, endo_test_be(endo_test_scalar(i % 5, 32)))
      let a = if i % 7 == 3 {
        g1_zero()
      } else if i % 3 == 0 {
        g1_normalize(a0)
      } else {
        a0
      }
      let b0 = g2_mul_be(g2_gen, endo_test_be(endo_test_scalar(i % 5, 32)))
      let b = if i % 7 == 4 {
        g2_zero()
      } else if i % 3 == 0 {
        g2_normalize(b0)
      } else {
        b0
      }
      s.push(k)
      p1.push(a)
      p2.push(b)
      e1 = g1_add(e1, g1_mul_be(a, endo_test_be(k)))
      e2 = g2_add(e2, g2_mul_be(b, endo_test_be(k)))
    }
    assert_true(g1_equal(g1_multi_scalar_mul(s, p1), e1))
    assert_true(g2_equal(g2_multi_scalar_mul(s, p2), e2))
  }
  // Opposite terms cancel: the sum passes through the point at infinity.
  let k = ks[30]
  assert_true(
    g1_is_zero(g1_multi_scalar_mul([k, k], [g1_gen, g1_neg(g1_gen)])),
  )
  assert_true(
    g2_is_zero(g2_multi_scalar_mul([k, -k], [g2_gen, g2_gen])),
  )
}

///|
test "signed_digits: the digits give the integer and respect the bound" {
  let cases : Array[(UInt64, UInt64)] = [
    (0UL, 0UL),
    (1UL, 0UL),
    (0xffff_ffff_ffff_ffffUL, 0UL),
    (0xffff_ffff_ffff_ffffUL, 0xffff_ffff_ffff_ffffUL),
    (0x8000_0000_0000_0000UL, 0x8000_0000_0000_0000UL),
    (0x0123_4567_89ab_cdefUL, 0xfedc_ba98_7654_3210UL),
  ]
  for c = 2; c <= 14; c = c + 1 {
    for x in cases {
      let n = (128 + c) / c
      let d = signed_digits(x.0, x.1, c, n)
      let mut v = @bigint.BigInt::from_int(0)
      for i = n - 1; i >= 0; i = i - 1 {
        assert_true(d[i] >= -(1 << (c - 1)) && d[i] <= (1 << (c - 1)))
        v = (v << c) + @bigint.BigInt::from_int(d[i])
      }
      assert_eq(
        v,
        (@bigint.BigInt::from_uint64(x.1) << 64) +
        @bigint.BigInt::from_uint64(x.0),
      )
    }
  }
}

///|
test "multi-scalar multiplication: the bucket method with the edge scalars" {
  let ks = endo_test_scalars()
  let s : Array[@bigint.BigInt] = []
  let p1 : Array[G1] = []
  let p2 : Array[G2] = []
  let mut e1 = g1_zero()
  let mut e2 = g2_zero()
  let mut a = g1_gen
  let mut b = g2_gen
  for k in ks {
    a = g1_normalize(g1_add(g1_double(a), g1_gen))
    b = g2_normalize(g2_add(g2_double(b), g2_gen))
    s.push(k)
    p1.push(a)
    p2.push(b)
    e1 = g1_add(e1, g1_mul_be(a, endo_test_be(k)))
    e2 = g2_add(e2, g2_mul_be(b, endo_test_be(k)))
  }
  assert_true(ks.length() >= MSM_BUCKET_MIN)
  assert_true(g1_equal(g1_multi_scalar_mul(s, p1), e1))
  assert_true(g2_equal(g2_multi_scalar_mul(s, p2), e2))
  assert_true(g1_equal(g1_msm_buckets(s, p1, 5), g1_multi_scalar_mul(s[0:5].to_owned(), p1)))
  assert_true(g2_equal(g2_msm_buckets(s, p2, 5), g2_multi_scalar_mul(s[0:5].to_owned(), p2)))
}

///|
test "fp: inverse and power against BigInt, edge values" {
  for x in fp_edge_values() {
    let a = fp_from_big(x)
    assert_eq(fp_to_big(fp_inv(a)), x.pow(tb_p - tb_int(2), modulus=tb_p))
  }
  // Small values and values next to p give the longest and the shortest
  // runs of the Euclidean algorithm.
  for i = 1; i < 40; i = i + 1 {
    for x in [tb_int(i), tb_p - tb_int(i), tb_one << (9 * i)] {
      let a = fp_from_big(x)
      assert_eq(fp_to_big(fp_mul(a, fp_inv(a))), tb_one)
    }
  }
  // Exponents with each length of the top window, and with zero windows.
  let a = fp_from_big(tb_int(0x1234567))
  let exps : Array[FixedArray[UInt]] = [
    [0U, 0U],
    [1U],
    [2U],
    [8U],
    [15U],
    [16U],
    [0x10000U],
    [0x1f00f0U, 0x3U],
    [0xffffffffU, 0x7fffffffU, 0x1U],
    fp_exp_sqrt,
    fp_exp_p34,
  ]
  for e in exps {
    let mut big = tb_zero
    for i = e.length() - 1; i >= 0; i = i - 1 {
      big = (big << 32) + @bigint.BigInt::from_uint(e[i])
    }
    assert_eq(fp_to_big(fp_pow(a, e)), tb_int(0x1234567).pow(big, modulus=tb_p))
  }
}

///|
fn endo_test_gcd(a : @bigint.BigInt, b : @bigint.BigInt) -> @bigint.BigInt {
  let mut a = a
  let mut b = b
  while b != tb_zero {
    let t = a % b
    a = b
    b = t
  }
  a
}

///|
test "subgroup checks: the integer facts of the proofs" {
  let x = -scalar_z
  let x2 = x * x
  let x4 = x2 * x2
  let r = x4 - x2 + tb_one
  assert_eq(r, scalar_r)
  // G1: with lambda = -x^2, lambda^2 + lambda + 1 = r.
  let lambda = -x2
  assert_eq(lambda * lambda + lambda + tb_one, r)
  // G2: p - x = h1 r, and gcd(h1, h2) = 1.
  let h1 = (x - tb_one) * (x - tb_one) / tb_int(3)
  assert_eq(h1 * tb_int(3), (x - tb_one) * (x - tb_one))
  assert_eq(h1 * r + x, tb_p)
  let x3 = x2 * x
  let h2_9 = x4 * x4 - tb_int(4) * x4 * x3 + tb_int(5) * x4 * x2 -
    tb_int(4) * x4 +
    tb_int(6) * x3 -
    tb_int(4) * x2 -
    tb_int(4) * x +
    tb_int(13)
  let h2 = h2_9 / tb_int(9)
  assert_eq(h2 * tb_int(9), h2_9)
  assert_eq(endo_test_gcd(h1, h2), tb_one)
  assert_eq(endo_test_gcd(h1, r), tb_one)
  assert_eq(endo_test_gcd(h2, r), tb_one)
  // h2 r is a multiple of the order of each point of E2, and h1 r of E.
  let n2 = (h2 * r).to_octets()
  let n1 = (h1 * r).to_octets()
  for i = 1; i <= 3; i = i + 1 {
    let u : Fp2 = {
      c0: fp_from_uint(i.reinterpret_as_uint()),
      c1: fp_from_uint((3 * i + 2).reinterpret_as_uint()),
    }
    let c2 = g2_map_to_curve(u)
    assert_true(g2_is_zero(g2_mul_be(c2, n2)))
    assert_false(g2_is_zero(g2_mul_be(c2, scalar_r_be)))
    let c1 = g1_map_to_curve(fp_from_uint((i + 40).reinterpret_as_uint()))
    assert_true(g1_is_zero(g1_mul_be(c1, n1)))
    assert_false(g1_is_zero(g1_mul_be(c1, scalar_r_be)))
  }
}

///|
/// The integer value of 12 plain limbs.
fn endo_test_limbs_big(a : FixedArray[UInt]) -> @bigint.BigInt {
  let mut v = tb_zero
  for i = 11; i >= 0; i = i - 1 {
    v = (v << 32) + @bigint.BigInt::from_uint(a[i])
  }
  v
}

///|
test "fp: multiplication and squaring with the largest limbs" {
  // `fp_mul(a, b)` accepts each `a` below 2^384. The limbs of the result are
  // the integer `a b / R mod p`. Operands with every bit set give the largest
  // intermediate values, which matters for the JavaScript implementation: it
  // holds sums of products in floating-point numbers.
  let r_inv = (tb_one << 384).pow(tb_p - tb_int(2), modulus=tb_p)
  let ones : FixedArray[UInt] = FixedArray::make(12, 0xffffffffU)
  let p_minus_1 : FixedArray[UInt] = FixedArray::make(12, 0U)
  for j = 0; j < 12; j = j + 1 {
    p_minus_1[j] = fp_p[j]
  }
  p_minus_1[0] = p_minus_1[0] - 1U
  // Below p, with as many set bits as possible: 2^380 - 1.
  let dense : FixedArray[UInt] = FixedArray::make(12, 0xffffffffU)
  dense[11] = 0x0fffffffU
  let lefts : Array[FixedArray[UInt]] = [ones, p_minus_1, dense, fp_p]
  let rights : Array[FixedArray[UInt]] = [p_minus_1, dense]
  let rng : Rng = { s: 4242UL }
  for i = 0; i < 100; i = i + 1 {
    lefts.push(limbs_from_be48(rng.bytes(48), 0))
  }
  for a in lefts {
    for b in rights {
      assert_eq(
        endo_test_limbs_big(fp_mul(a, b)),
        tb_mod(endo_test_limbs_big(a) * endo_test_limbs_big(b) * r_inv, tb_p),
      )
    }
  }
  for a in rights {
    let v = endo_test_limbs_big(a)
    assert_eq(endo_test_limbs_big(fp_sq(a)), tb_mod(v * v * r_inv, tb_p))
  }
}
