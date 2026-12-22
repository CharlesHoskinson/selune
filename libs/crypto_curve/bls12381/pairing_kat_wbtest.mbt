// Known answer for the pairing of the two generators.
//
// Source: draft-irtf-cfrg-pairing-friendly-curves-11, Appendix B, "Test
// Vectors of Optimal Ate Pairing", curve BLS12_381. The 12 values `e_0` to
// `e_11` are copied from the text of the draft. The inputs of the vector are
// the generators of G1 and G2.
//
// The draft gives `e(P, Q) = f^((p^12 - 1) / r)`. `final_exp` of this package
// gives the cube of that value (see `pairing.mbt`). The tests compare with the
// cube of the vector.

///|
/// `e_0 .. e_11`. `e_(2 * (3 * i + j) + k)` is the coefficient of
/// `w^i v^j u^k`.
let pairing_kat_e : Array[String] = [
  "11619b45f61edfe3b47a15fac19442526ff489dcda25e59121d9931438907dfd448299a87dde3a649bdba96e84d54558",
  "153ce14a76a53e205ba8f275ef1137c56a566f638b52d34ba3bf3bf22f277d70f76316218c0dfd583a394b8448d2be7f",
  "095668fb4a02fe930ed44767834c915b283b1c6ca98c047bd4c272e9ac3f3ba6ff0b05a93e59c71fba77bce995f04692",
  "16deedaa683124fe7260085184d88f7d036b86f53bb5b7f1fc5e248814782065413e7d958d17960109ea006b2afdeb5f",
  "09c92cf02f3cd3d2f9d34bc44eee0dd50314ed44ca5d30ce6a9ec0539be7a86b121edc61839ccc908c4bdde256cd6048",
  "111061f398efc2a97ff825b04d21089e24fd8b93a47e41e60eae7e9b2a38d54fa4dedced0811c34ce528781ab9e929c7",
  "01ecfcf31c86257ab00b4709c33f1c9c4e007659dd5ffc4a735192167ce197058cfb4c94225e7f1b6c26ad9ba68f63bc",
  "08890726743a1f94a8193a166800b7787744a8ad8e2f9365db76863e894b7a11d83f90d873567e9d645ccf725b32d26f",
  "0e61c752414ca5dfd258e9606bac08daec29b3e2c57062669556954fb227d3f1260eedf25446a086b0844bcd43646c10",
  "0fe63f185f56dd29150fc498bbeea78969e7e783043620db33f75a05a0a2ce5c442beaff9da195ff15164c00ab66bdde",
  "10900338a92ed0b47af211636f7cfdec717b7ee43900eee9b5fc24f0000c5874d4801372db478987691c566a8c474978",
  "1454814f3085f0e6602247671bc408bbce2007201536818c901dbd4d2095dd86c1ec8b888e59611f60a301af7776be3d",
]

///|
fn pairing_kat_value() -> Fp12 {
  let fp2 = fn(t : Int) -> Fp2 {
    {
      c0: fp_from_hex(pairing_kat_e[t]),
      c1: fp_from_hex(pairing_kat_e[t + 1]),
    }
  }
  {
    c0: { c0: fp2(0), c1: fp2(2), c2: fp2(4) },
    c1: { c0: fp2(6), c1: fp2(8), c2: fp2(10) },
  }
}

///|
test "pairing: e(G1, G2) equals the vector of the pairing-friendly-curves draft" {
  let v = pairing_kat_value()
  // The vector is an element of order r.
  assert_true(!fp12_is_one(v))
  assert_true(fp12_is_one(fp12_pow_big(v, scalar_r)))
  let v3 = fp12_mul(fp12_sq(v), v)
  let ml = miller_loop(g1_generator(), g2_generator())
  // Miller loop and final exponentiation together.
  assert_true(fp12_eq(final_exp(ml.f), v3))
  // Miller loop alone: the exponentiation is the square-and-multiply model
  // of the tests, not `final_exp`.
  let mut p12 = tb_one
  for i = 0; i < 12; i = i + 1 {
    p12 = p12 * tb_p
  }
  let e = tb_int(3) * ((p12 - tb_one) / scalar_r)
  assert_true(fp12_eq(fp12_pow_big(ml.f, e), v3))
  // Control: a different input gives a different value, and the value is
  // the one that bilinearity requires.
  let g1x2 = g1_add(g1_generator(), g1_generator())
  let e2 = final_exp(miller_loop(g1x2, g2_generator()).f)
  assert_true(!fp12_eq(e2, v3))
  assert_true(fp12_eq(e2, fp12_sq(v3)))
}
