///|
/// Portable managed-target (`wasm`, `wasm-gc`, `js`) NIST `P-256` verification
/// and decompression dispatch (100% pure MoonBit).

///|
fn p256_decompress_y_fast(
  x : @field.FpP256,
  y_is_odd : Bool,
) -> @field.FpP256? {
  p256_decompress_y_portable(x, y_is_odd)
}

///|
fn verify_x_matches_r_p256_fast(
  u1 : @field.FnP256,
  u2 : @field.FnP256,
  q : AffinePointP256,
  r : @field.NonZeroScalarP256,
) -> VerifyXOutcome {
  verify_x_matches_r_p256_portable(u1, u2, q, r)
}
