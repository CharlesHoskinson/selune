///|
/// Portable managed-target (`wasm`, `wasm-gc`, `js`) `secp256k1` verification
/// and decompression dispatch (100% pure MoonBit).

///|
fn k1_decompress_y_fast(
  x : @field.FpSecp256k1,
  y_is_odd : Bool,
) -> @field.FpSecp256k1? {
  k1_decompress_y_portable(x, y_is_odd)
}

///|
fn verify_x_matches_r_secp256k1_fast(
  u1 : @field.FnSecp256k1,
  u2 : @field.FnSecp256k1,
  q : AffinePointSecp256k1,
  r : @field.NonZeroScalarSecp256k1,
) -> VerifyXOutcome {
  verify_x_matches_r_secp256k1_portable(u1, u2, q, r)
}

///|
fn verify_schnorr_r_secp256k1_fast(
  s : @field.FnSecp256k1,
  neg_e : @field.FnSecp256k1,
  p : AffinePointSecp256k1,
  r_fp : @field.FpSecp256k1,
) -> VerifyXOutcome {
  verify_schnorr_r_secp256k1_portable(s, neg_e, p, r_fp)
}
