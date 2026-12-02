///|
/// Portable managed-target (`wasm`, `wasm-gc`, `js`) ECDSA verification dispatch.

///|
fn verify_core_secp256k1_fast(
  q : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarSecp256k1,
  s_nz : @field.NonZeroScalarSecp256k1,
) -> EcdsaVerifyOutcome {
  verify_core_secp256k1_portable(q, digest, r_nz, s_nz)
}

///|
fn verify_core_p256_fast(
  q : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r_nz : @field.NonZeroScalarP256,
  s_nz : @field.NonZeroScalarP256,
) -> EcdsaVerifyOutcome {
  verify_core_p256_portable(q, digest, r_nz, s_nz)
}
