// Managed-target (`wasm`, `wasm-gc`, `js`) fail-closed stub for `GuardedSecretVault` (`F-02`, `SOL-03`).
// Managed runtimes lack guarded mmap + mlock + MADV_DONTFORK + MADV_DONTDUMP + explicit_bzero
// secret arenas and therefore unconditionally refuse to open a `GuardedSecretVault`.

///|
/// Unconditionally fails closed with `Err(ForbiddenCapability)` on managed targets (`wasm`, `wasm-gc`, `js`).
pub fn GuardedSecretVault::open_native_strict() -> Result[
  GuardedSecretVault,
  @crypto_types.ProtocolErrorCode,
] {
  Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
}
