///|
/// Compile-time target posture for `native` builds (`D1-F3`, `CAG-21/25`).
/// Native builds allow custody-confined ECDSA signing.
fn compile_time_target_arch() -> @crypto_types.TargetArch {
  @crypto_types.TargetArch::Native
}

///|
fn compile_time_signing_allowed() -> Bool {
  true
}
