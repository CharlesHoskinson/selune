///|
/// Compile-time target posture for managed targets (`wasm`, `wasm-gc`, `js`) (`D1-F3`, `CAG-21/25`).
/// Production ECDSA signing is unconditionally disabled at compile time regardless of any
/// caller-supplied `TargetArch` enum argument.
fn compile_time_target_arch() -> @crypto_types.TargetArch {
  @crypto_types.TargetArch::Wasm
}

///|
fn compile_time_signing_allowed() -> Bool {
  false
}
