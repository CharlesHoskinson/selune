// Native strict `GuardedSecretVault` bridge (`F-02`, `SOL-03`) delegating exclusively
// to the sealed `@ecdsa.GuardedSecretVault::open_native_strict()` constructor backed by
// C11 `mbcrypto` guarded `mmap` + `mlock` + `MADV_DONTFORK` + `MADV_DONTDUMP` +
// `explicit_bzero` and constant-time RFC 6979 DRBG.

///|
/// Open the sole sealed production native `GuardedSecretVault`.
/// Fails closed with `Err(ForbiddenCapability)` unless live C11 `mbcrypto` policy
/// flags satisfy `GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK (0x1EU)`.
pub fn new_strict_guarded_vault() -> Result[
  @ecdsa.GuardedSecretVault,
  @crypto_types.ProtocolErrorCode,
] {
  @ecdsa.GuardedSecretVault::open_native_strict()
}

///|
/// Open a fresh durable native `EcdsaCustodySigner` backed by a POSIX
/// `FileJournalSink` at `sink_path` and the sealed strict `mbcrypto` guarded secret vault.
pub fn new_durable_signer(
  sink_path : String,
  journal_seed : Bytes,
) -> Result[@ecdsa.EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  let vault = match new_strict_guarded_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  @ecdsa.EcdsaCustodySigner::new_durable(sink_path, journal_seed, vault~)
}

///|
/// Open a fresh durable native `EcdsaCustodySigner` with an explicit opt-in
/// `PrehashAuthority`, backed by `FileJournalSink` and the sealed strict `mbcrypto` vault.
pub fn new_durable_signer_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
) -> Result[
  (@ecdsa.EcdsaCustodySigner, @ecdsa.PrehashAuthority),
  @crypto_types.ProtocolErrorCode,
] {
  let vault = match new_strict_guarded_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  @ecdsa.EcdsaCustodySigner::new_durable_with_prehash_authority(
    sink_path,
    journal_seed,
    authority_id,
    vault~,
  )
}

///|
/// Recover a durable native `EcdsaCustodySigner` from an existing POSIX
/// `FileJournalSink` at `sink_path`, bound to the sealed strict `mbcrypto` vault.
pub fn recover_durable_signer(
  sink_path : String,
  journal_seed : Bytes,
) -> Result[@ecdsa.EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  let vault = match new_strict_guarded_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  @ecdsa.EcdsaCustodySigner::recover_from_journal(
    sink_path,
    journal_seed,
    vault~,
  )
}

///|
/// Recover a durable native `EcdsaCustodySigner` with an explicit opt-in
/// `PrehashAuthority` from an existing POSIX `FileJournalSink` at `sink_path`.
pub fn recover_durable_signer_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
) -> Result[
  (@ecdsa.EcdsaCustodySigner, @ecdsa.PrehashAuthority),
  @crypto_types.ProtocolErrorCode,
] {
  let vault = match new_strict_guarded_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  @ecdsa.EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
    sink_path,
    journal_seed,
    authority_id,
    vault~,
  )
}
