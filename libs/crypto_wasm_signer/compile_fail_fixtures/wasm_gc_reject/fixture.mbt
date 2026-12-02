///|
/// Deliberate compile-fail fixture for `--target wasm-gc` (`WASM-SIGN-001`).
/// Public non-secret types (`SigningProfile`) resolve cleanly, while secret signing
/// entry points (`WasmSignerEngine`, `sign_secp256k1_ecdsa_blinded`, `sign_bip340_blinded`)
/// MUST NOT exist on `--target wasm-gc`.
pub fn forbidden_wasm_gc_secret_entry() -> Int {
  let _p = @signer.SigningProfile::Secp256k1TranscriptP1363
  let eng = @signer.WasmSignerEngine::new()
  eng.state()
}
