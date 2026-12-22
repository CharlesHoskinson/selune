///|
const G1_GEN_HEX : String = "97f1d3a73197d7942695638c4fa9ac0fc3688c4f9774b905a14e3a3f171bac586c55e83ff97a1aeffb3af00adb22c6bb"

///|
const G2_GEN_HEX : String = "93e02b6052719f607dacd3a088274f65596bd0d09920b61ab5da61bbdc7f5049334cf11213945d57e5ac7d055d042b7e024aa2b2f08f0a91260805272dc51051c6e47ad4fa403b02b4510b647ae3d1770bac0326a805bbefd48056c8c121bdb8"

///|
test "g1: generator, order and encoding" {
  let g = g1_generator()
  let (x, y) = g1_to_affine(g).unwrap()
  assert_true(g1_on_curve(x, y))
  assert_true(g1_in_subgroup(g))
  assert_eq(g1_hex(g), G1_GEN_HEX)
  assert_true(g1_equal(g1_uncompress(bytes_from_hex(G1_GEN_HEX)).unwrap(), g))
  let r = scalar_r
  assert_true(g1_is_zero(g1_scalar_mul(r, g)))
  assert_true(g1_equal(g1_scalar_mul(r - tb_one, g), g1_neg(g)))
  assert_true(g1_equal(g1_scalar_mul(r + tb_one, g), g))
  assert_true(g1_equal(g1_scalar_mul(tb_int(-1), g), g1_neg(g)))
  assert_true(g1_is_zero(g1_scalar_mul(tb_zero, g)))
  assert_true(g1_is_zero(g1_mul_be(g, scalar_r_be)))
  assert_eq(
    hex_of(g1_compress(g1_zero())),
    "c00000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
  )
  // The negated generator has the sign flag.
  assert_eq(g1_hex(g1_neg(g)), "b" + G1_GEN_HEX[1:].to_owned())
}

///|
test "g2: generator, order and encoding" {
  let g = g2_generator()
  let (x, y) = g2_to_affine(g).unwrap()
  assert_true(g2_on_curve(x, y))
  assert_true(g2_in_subgroup(g))
  assert_eq(g2_hex(g), G2_GEN_HEX)
  assert_true(g2_equal(g2_uncompress(bytes_from_hex(G2_GEN_HEX)).unwrap(), g))
  let r = scalar_r
  assert_true(g2_is_zero(g2_scalar_mul(r, g)))
  assert_true(g2_equal(g2_scalar_mul(r - tb_one, g), g2_neg(g)))
  assert_true(g2_equal(g2_scalar_mul(r + tb_one, g), g))
  assert_true(g2_equal(g2_scalar_mul(tb_int(-1), g), g2_neg(g)))
  assert_true(g2_is_zero(g2_scalar_mul(tb_zero, g)))
  assert_eq(g2_hex(g2_zero()).length(), 192)
  assert_true(g2_hex(g2_zero()).has_prefix("c00000"))
  assert_eq(g2_hex(g2_neg(g)), "b" + G2_GEN_HEX[1:].to_owned())
}

///|
test "g1: group laws" {
  let rng : Rng = { s: 1001UL }
  let g = g1_generator()
  let o = g1_zero()
  for i = 0; i < 6; i = i + 1 {
    let a = rng.big(40)
    let b = rng.big(40)
    let c = rng.big(40)
    let pa = g1_scalar_mul(a, g)
    let pb = g1_scalar_mul(b, g)
    let pc = g1_scalar_mul(c, g)
    assert_true(g1_equal(g1_add(pa, pb), g1_add(pb, pa)))
    assert_true(
      g1_equal(g1_add(g1_add(pa, pb), pc), g1_add(pa, g1_add(pb, pc))),
    )
    assert_true(g1_equal(g1_add(pa, o), pa))
    assert_true(g1_equal(g1_add(o, pa), pa))
    assert_true(g1_is_zero(g1_add(pa, g1_neg(pa))))
    assert_true(g1_equal(g1_add(pa, pa), g1_double(pa)))
    assert_true(g1_equal(g1_add(pa, pb), g1_scalar_mul(a + b, g)))
    assert_true(g1_equal(g1_scalar_mul(b, pa), g1_scalar_mul(a * b, g)))
    assert_true(g1_equal(g1_scalar_mul(tb_zero - a, g), g1_neg(pa)))
    assert_true(!g1_equal(pa, pb))
    assert_true(!g1_equal(pa, o))
    let (x, y) = g1_to_affine(pa).unwrap()
    assert_true(g1_on_curve(x, y))
    // Round trip through the encoding, and equality across representations.
    let back = g1_uncompress(g1_compress(pa)).unwrap()
    assert_true(g1_equal(back, pa))
    assert_true(fp_eq(back.z, fp_one))
    assert_eq(g1_hex(back), g1_hex(pa))
    // Multi-scalar multiplication against separate multiplications.
    assert_true(
      g1_equal(
        g1_multi_scalar_mul([a, b, tb_zero - c], [pb, pc, pa]),
        g1_add(
          g1_add(g1_scalar_mul(a, pb), g1_scalar_mul(b, pc)),
          g1_scalar_mul(tb_zero - c, pa),
        ),
      ),
    )
  }
  assert_true(g1_is_zero(g1_double(o)))
  assert_true(g1_is_zero(g1_add(o, o)))
  assert_true(g1_equal(o, g1_neg(o)))
  assert_true(g1_is_zero(g1_multi_scalar_mul([], [])))
  // The shorter length decides.
  assert_true(g1_equal(g1_multi_scalar_mul([tb_int(3), tb_int(5)], [g]), g1_scalar_mul(tb_int(3), g)))
  assert_true(g1_equal(g1_multi_scalar_mul([tb_int(3)], [g, g]), g1_scalar_mul(tb_int(3), g)))
  // Small multiples by repeated addition.
  let mut acc = o
  for k = 0; k < 40; k = k + 1 {
    assert_true(g1_equal(g1_scalar_mul(tb_int(k), g), acc))
    acc = g1_add(acc, g)
  }
}

///|
test "g2: group laws" {
  let rng : Rng = { s: 2002UL }
  let g = g2_generator()
  let o = g2_zero()
  for i = 0; i < 4; i = i + 1 {
    let a = rng.big(40)
    let b = rng.big(40)
    let c = rng.big(40)
    let pa = g2_scalar_mul(a, g)
    let pb = g2_scalar_mul(b, g)
    let pc = g2_scalar_mul(c, g)
    assert_true(g2_equal(g2_add(pa, pb), g2_add(pb, pa)))
    assert_true(
      g2_equal(g2_add(g2_add(pa, pb), pc), g2_add(pa, g2_add(pb, pc))),
    )
    assert_true(g2_equal(g2_add(pa, o), pa))
    assert_true(g2_equal(g2_add(o, pa), pa))
    assert_true(g2_is_zero(g2_add(pa, g2_neg(pa))))
    assert_true(g2_equal(g2_add(pa, pa), g2_double(pa)))
    assert_true(g2_equal(g2_add(pa, pb), g2_scalar_mul(a + b, g)))
    assert_true(g2_equal(g2_scalar_mul(b, pa), g2_scalar_mul(a * b, g)))
    assert_true(g2_equal(g2_scalar_mul(tb_zero - a, g), g2_neg(pa)))
    assert_true(!g2_equal(pa, pb))
    assert_true(!g2_equal(pa, o))
    let (x, y) = g2_to_affine(pa).unwrap()
    assert_true(g2_on_curve(x, y))
    let back = g2_uncompress(g2_compress(pa)).unwrap()
    assert_true(g2_equal(back, pa))
    assert_eq(g2_hex(back), g2_hex(pa))
    assert_true(
      g2_equal(
        g2_multi_scalar_mul([a, b, tb_zero - c], [pb, pc, pa]),
        g2_add(
          g2_add(g2_scalar_mul(a, pb), g2_scalar_mul(b, pc)),
          g2_scalar_mul(tb_zero - c, pa),
        ),
      ),
    )
  }
  assert_true(g2_is_zero(g2_double(o)))
  assert_true(g2_is_zero(g2_add(o, o)))
  assert_true(g2_is_zero(g2_multi_scalar_mul([], [])))
  let mut acc = o
  for k = 0; k < 40; k = k + 1 {
    assert_true(g2_equal(g2_scalar_mul(tb_int(k), g), acc))
    acc = g2_add(acc, g)
  }
}

///|
test "traits: Eq, Show and Debug of G1, G2 and MlResult" {
  let g1 = g1_generator()
  let g2 = g2_generator()
  // Eq is the group equality: it ignores the Jacobian representation.
  let twice = g1_add(g1, g1)
  let twice_affine = g1_uncompress(g1_compress(twice)).unwrap()
  assert_true(!fp_eq(twice.z, twice_affine.z))
  assert_true(twice == twice_affine)
  assert_true(twice != g1)
  assert_true(g1_zero() == g1_add(g1, g1_neg(g1)))
  let q2 = g2_add(g2, g2)
  assert_true(q2 == g2_uncompress(g2_compress(q2)).unwrap())
  assert_true(q2 != g2)
  assert_eq(Show::to_string(g1), "0x" + G1_GEN_HEX)
  assert_eq(Show::to_string(g2), "0x" + G2_GEN_HEX)
  assert_eq(Show::to_string(g1_zero()), "0xc0" + zeros_hex(47))
  assert_eq(@debug.to_string(g1), "G1(\"0x" + G1_GEN_HEX + "\")")
  assert_eq(@debug.to_string(g2), "G2(\"0x" + G2_GEN_HEX + "\")")
  let ml = miller_loop(g1, g2)
  assert_true(ml == miller_loop(g1, g2))
  assert_true(ml != ml_mul(ml, ml))
  // Equal pairings can have unequal Miller loop values.
  let other = miller_loop(twice, g2_scalar_mul(scalar_r_half_plus_one(), g2))
  assert_true(final_verify(ml, other))
  assert_true(ml != other)
  assert_eq(Show::to_string(ml), "<bls12_381_mlresult>")
  assert_eq(@debug.to_string(ml), "MlResult(\"<opaque>\")")
}

///|
/// `(r + 1) / 2`, the inverse of 2 modulo `r`.
fn scalar_r_half_plus_one() -> @bigint.BigInt {
  (scalar_r + tb_one) / tb_int(2)
}

///|
fn g1_err(hex : String) -> String {
  match g1_uncompress(bytes_from_hex(hex)) {
    Ok(_) => "ok"
    Err(e) => e
  }
}

///|
fn g2_err(hex : String) -> String {
  match g2_uncompress(bytes_from_hex(hex)) {
    Ok(_) => "ok"
    Err(e) => e
  }
}

///|
fn zeros_hex(n_bytes : Int) -> String {
  String::make(2 * n_bytes, '0')
}

///|
test "g1: each refusal class of g1_uncompress" {
  let body = G1_GEN_HEX[2:].to_owned()
  // Length.
  assert_eq(g1_err("c0" + zeros_hex(46)), "bls12_381 G1: encoding must have 48 bytes")
  assert_eq(g1_err("c0" + zeros_hex(48)), "bls12_381 G1: encoding must have 48 bytes")
  assert_eq(g1_err(""), "bls12_381 G1: encoding must have 48 bytes")
  assert_eq(g1_err(G1_GEN_HEX + G1_GEN_HEX), "bls12_381 G1: encoding must have 48 bytes")
  // Compression flag clear: 0x17 and, with the infinity flag, 0x40.
  assert_eq(g1_err("17" + body), "bls12_381 G1: compression flag is not set")
  assert_eq(g1_err("40" + zeros_hex(47)), "bls12_381 G1: compression flag is not set")
  assert_eq(g1_err(zeros_hex(48)), "bls12_381 G1: compression flag is not set")
  // Infinity with the sign flag, or with a bit in the body.
  assert_eq(
    g1_err("e0" + zeros_hex(47)),
    "bls12_381 G1: malformed encoding of the point at infinity",
  )
  assert_eq(
    g1_err("c0" + zeros_hex(46) + "01"),
    "bls12_381 G1: malformed encoding of the point at infinity",
  )
  assert_eq(
    g1_err("c1" + zeros_hex(47)),
    "bls12_381 G1: malformed encoding of the point at infinity",
  )
  assert_eq(g1_err("c0" + zeros_hex(47)), "ok")
  // x = p and x = p + 1, with the compression flag.
  let p_hex = FP_HEX_P
  assert_eq(g1_err("9" + p_hex[1:].to_owned()), "bls12_381 G1: x coordinate is not below p")
  assert_eq(
    g1_err("9" + (tb_p + tb_one).to_string(radix=16)[1:].to_owned()),
    "bls12_381 G1: x coordinate is not below p",
  )
  assert_eq(
    g1_err("9f" + String::make(94, 'f')),
    "bls12_381 G1: x coordinate is not below p",
  )
  // x = 3 is not on the curve; x = 5 is on the curve and outside G1.
  assert_eq(
    g1_err("80" + zeros_hex(46) + "03"),
    "bls12_381 G1: x is not the coordinate of a curve point",
  )
  assert_eq(
    g1_err("80" + zeros_hex(46) + "05"),
    "bls12_381 G1: point is not in the subgroup of order r",
  )
  assert_eq(
    g1_err("a0" + zeros_hex(46) + "05"),
    "bls12_381 G1: point is not in the subgroup of order r",
  )
  // The point with x = 5 is on the curve.
  let x5 = fp_from_uint(5U)
  let y5 = fp_sqrt(fp_add(fp_mul(fp_sq(x5), x5), g1_b)).unwrap()
  assert_true(g1_on_curve(x5, y5))
  assert_true(!g1_in_subgroup(g1_from_affine(x5, y5)))
  // Both signs of a valid x decode, to opposite points.
  let a = g1_uncompress(bytes_from_hex("97" + body)).unwrap()
  let b = g1_uncompress(bytes_from_hex("b7" + body)).unwrap()
  assert_true(g1_equal(a, g1_neg(b)))
}

///|
test "g2: each refusal class of g2_uncompress" {
  let body = G2_GEN_HEX[2:].to_owned()
  assert_eq(g2_err("c0" + zeros_hex(94)), "bls12_381 G2: encoding must have 96 bytes")
  assert_eq(g2_err("c0" + zeros_hex(96)), "bls12_381 G2: encoding must have 96 bytes")
  assert_eq(g2_err(G1_GEN_HEX), "bls12_381 G2: encoding must have 96 bytes")
  assert_eq(g2_err("13" + body), "bls12_381 G2: compression flag is not set")
  assert_eq(g2_err("40" + zeros_hex(95)), "bls12_381 G2: compression flag is not set")
  assert_eq(
    g2_err("e0" + zeros_hex(95)),
    "bls12_381 G2: malformed encoding of the point at infinity",
  )
  assert_eq(
    g2_err("c0" + zeros_hex(94) + "01"),
    "bls12_381 G2: malformed encoding of the point at infinity",
  )
  assert_eq(
    g2_err("c0" + zeros_hex(47) + "80" + zeros_hex(47)),
    "bls12_381 G2: malformed encoding of the point at infinity",
  )
  assert_eq(g2_err("c0" + zeros_hex(95)), "ok")
  // c1 = p, then c0 = p.
  let p_hex = FP_HEX_P
  assert_eq(
    g2_err("9" + p_hex[1:].to_owned() + zeros_hex(48)),
    "bls12_381 G2: x coordinate is not below p",
  )
  assert_eq(
    g2_err("80" + zeros_hex(47) + p_hex),
    "bls12_381 G2: x coordinate is not below p",
  )
  // Search small x = k for one point off the curve and one point on the
  // curve that is outside G2.
  let mut seen_off = false
  let mut seen_out = false
  for k = 0; k < 40; k = k + 1 {
    let x : Fp2 = { c0: fp_from_uint(k.reinterpret_as_uint()), c1: fp_zero }
    let hex = "80" + zeros_hex(94) + hex_of(Bytes::from_array([k.to_byte()]))
    match fp2_sqrt(fp2_add(fp2_mul(fp2_sq(x), x), g2_b)) {
      None => {
        assert_eq(g2_err(hex), "bls12_381 G2: x is not the coordinate of a curve point")
        seen_off = true
      }
      Some(y) => {
        assert_true(g2_on_curve(x, y))
        assert_true(!g2_in_subgroup(g2_from_affine(x, y)))
        assert_eq(g2_err(hex), "bls12_381 G2: point is not in the subgroup of order r")
        seen_out = true
      }
    }
  }
  assert_true(seen_off && seen_out)
  let a = g2_uncompress(bytes_from_hex("93" + body)).unwrap()
  let b = g2_uncompress(bytes_from_hex("b3" + body)).unwrap()
  assert_true(g2_equal(a, g2_neg(b)))
}

///|
test "pairing: bilinear, non-degenerate, and final_verify separates" {
  let rng : Rng = { s: 3003UL }
  let g1 = g1_generator()
  let g2 = g2_generator()
  let one : MlResult = { f: fp12_one }
  let base = miller_loop(g1, g2)
  // Non-degenerate: e(G1, G2) != 1, and it has order r.
  assert_true(!final_verify(base, one))
  let e = final_exp(base.f)
  assert_true(!fp12_is_one(e))
  assert_true(fp12_is_one(fp12_pow_big(e, scalar_r)))
  // A point at infinity gives 1.
  assert_true(fp12_is_one(miller_loop(g1_zero(), g2).f))
  assert_true(fp12_is_one(miller_loop(g1, g2_zero()).f))
  assert_true(final_verify(miller_loop(g1_zero(), g2), one))
  for i = 0; i < 3; i = i + 1 {
    let a = rng.big(32)
    let b = rng.big(32)
    let pa = g1_scalar_mul(a, g1)
    let qb = g2_scalar_mul(b, g2)
    let lhs = miller_loop(pa, qb)
    // e([a]P, [b]Q) = e([ab]P, Q) = e(P, [ab]Q) = e([b]P, [a]Q)
    assert_true(final_verify(lhs, miller_loop(g1_scalar_mul(a * b, g1), g2)))
    assert_true(final_verify(lhs, miller_loop(g1, g2_scalar_mul(a * b, g2))))
    assert_true(
      final_verify(lhs, miller_loop(g1_scalar_mul(b, g1), g2_scalar_mul(a, g2))),
    )
    // e([a]P, [b]Q) = e(P, Q)^(ab), with the power taken in Fp12.
    let ab = tb_mod(a * b, scalar_r)
    assert_true(fp12_eq(final_exp(lhs.f), fp12_pow_big(e, ab)))
    // Additive in each argument.
    let pc = g1_scalar_mul(rng.big(32), g1)
    assert_true(
      final_verify(
        miller_loop(g1_add(pa, pc), qb),
        ml_mul(lhs, miller_loop(pc, qb)),
      ),
    )
    let qc = g2_scalar_mul(rng.big(32), g2)
    assert_true(
      final_verify(
        miller_loop(pa, g2_add(qb, qc)),
        ml_mul(lhs, miller_loop(pa, qc)),
      ),
    )
    // e(P, Q) e(-P, Q) = 1
    assert_true(final_verify(ml_mul(lhs, miller_loop(g1_neg(pa), qb)), one))
    assert_true(final_verify(ml_mul(lhs, miller_loop(pa, g2_neg(qb))), one))
    // Unequal pairings are separated.
    assert_true(!final_verify(lhs, miller_loop(g1_add(pa, g1), qb)))
    assert_true(!final_verify(lhs, miller_loop(pa, g2_add(qb, g2))))
    assert_true(!final_verify(lhs, miller_loop(g1_neg(pa), qb)))
    // The Miller loop does not depend on the representation of its inputs.
    let pa2 = g1_uncompress(g1_compress(pa)).unwrap()
    let qb2 = g2_uncompress(g2_compress(qb)).unwrap()
    assert_true(final_verify(lhs, miller_loop(pa2, qb2)))
  }
  assert_true(final_verify(base, base))
  assert_true(!final_verify(base, ml_mul(base, base)))
  assert_true(final_verify(ml_mul(base, base), miller_loop(g1_double(g1), g2)))
}
