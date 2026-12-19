///|
fn hex_lower(b : Bytes) -> String {
  let sb = StringBuilder(capacity=2 * b.length())
  for i = 0; i < b.length(); i = i + 1 {
    let v = b[i].to_int()
    let hi = v >> 4
    let lo = v & 15
    sb.write_char(Int::unsafe_to_char(if hi < 10 { 48 + hi } else { 87 + hi }))
    sb.write_char(Int::unsafe_to_char(if lo < 10 { 48 + lo } else { 87 + lo }))
  }
  sb.to_string()
}

///|
/// Equality of points, as `g1_equal`. It does not depend on the
/// representation.
pub impl Eq for G1 with equal(a, b) {
  g1_equal(a, b)
}

///|
/// `0x` and the lowercase hexadecimal compressed encoding (96 digits). This is
/// the form of a `bls12_381_G1_element` constant in textual Plutus Core.
pub impl Show for G1 with output(self, logger) {
  logger.write_string("0x" + hex_lower(g1_compress(self)))
}

///|
pub impl @debug.Debug for G1 with to_repr(self) {
  @debug.Repr::ctor("G1", [
    (None, @debug.Repr::string("0x" + hex_lower(g1_compress(self)))),
  ])
}

///|
/// Equality of points, as `g2_equal`. It does not depend on the
/// representation.
pub impl Eq for G2 with equal(a, b) {
  g2_equal(a, b)
}

///|
/// `0x` and the lowercase hexadecimal compressed encoding (192 digits). This
/// is the form of a `bls12_381_G2_element` constant in textual Plutus Core.
pub impl Show for G2 with output(self, logger) {
  logger.write_string("0x" + hex_lower(g2_compress(self)))
}

///|
pub impl @debug.Debug for G2 with to_repr(self) {
  @debug.Repr::ctor("G2", [
    (None, @debug.Repr::string("0x" + hex_lower(g2_compress(self)))),
  ])
}

///|
/// Equality of the `Fp12` values. This is finer than `final_verify`: two
/// values that `final_verify` accepts can be unequal here. The relation also
/// differs from the equality of another implementation's Miller loop output,
/// because a Miller loop value is defined only up to a factor that the final
/// exponentiation removes. Use `final_verify` to compare pairings.
pub impl Eq for MlResult with equal(a, b) {
  fp12_eq(a.f, b.f)
}

///|
/// The value has no textual form in Plutus Core. The output is a fixed
/// placeholder.
pub impl Show for MlResult with output(_self, logger) {
  logger.write_string("<bls12_381_mlresult>")
}

///|
pub impl @debug.Debug for MlResult with to_repr(_self) {
  @debug.Repr::ctor("MlResult", [(None, @debug.Repr::string("<opaque>"))])
}
