///|
/// Deliberate compile-fail fixture for `--target js` (`WASM-SIGN-001`).
/// Public non-secret types (`SigningProfile`) resolve cleanly, while secret signing
/// entry points (`WasmSignerEngine`, `sign_secp256k1_ecdsa_blinded`, `sign_bip340_blinded`)
/// MUST NOT exist on `--target js`.
pub fn forbidden_js_secret_entry() -> Int {
  let _p = @signer.SigningProfile::Bip340Message32
  let eng = @signer.WasmSignerEngine::new()
  eng.state()
}
