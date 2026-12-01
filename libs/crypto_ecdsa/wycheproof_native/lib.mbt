///|
/// Native-only Wycheproof v1 corpus harness package (`ECDSA-012`).
/// Kept isolated from the root `hoskinson/agentic_crypto_ecdsa` library so the core
/// package stays 100% pure across all 4 targets (`native`, `wasm`, `wasm-gc`, `js`).
pub fn wycheproof_corpus_expected_total() -> Int {
  1938
}
