// Native strict `GuardedSecretVault` bridge (`SOL-03`) wiring `hoskinson/agentic_crypto_ecdsa`
// to the guarded `mmap` + `mlock` + `MADV_DONTFORK` + `MADV_DONTDUMP` + `explicit_bzero`
// C11 secret arena and native RFC 6979 DRBG in `hoskinson/agentic_crypto_ffi`.

///|
fn map_crypto_error(err : @ffi.CryptoError) -> @crypto_types.ProtocolErrorCode {
  match err {
    @ffi.StatusError(code~, detail~) =>
      if code == @ffi.MBCRYPTO_ERR_STALE_HANDLE ||
        code == @ffi.MBCRYPTO_ERR_INVALID_HANDLE {
        @crypto_types.ProtocolErrorCode::StaleKeyHandle
      } else if code == @ffi.MBCRYPTO_ERR_CAPACITY {
        @crypto_types.ProtocolErrorCode::MemoryLimitExceeded
      } else if code == @ffi.MBCRYPTO_ERR_OUT_OF_BOUNDS {
        @crypto_types.ProtocolErrorCode::SizeLimitExceeded
      } else if code == @ffi.MBCRYPTO_ERR_INVALID_LEN ||
        code == @ffi.MBCRYPTO_ERR_NULL_ARG {
        @crypto_types.ProtocolErrorCode::InvalidEncoding
      } else if code == @ffi.MBCRYPTO_ERR_INTERNAL &&
        (detail == @ffi.MBCRYPTO_DETAIL_MLOCK_REQUIRED ||
        detail == @ffi.MBCRYPTO_DETAIL_POLICY_REQUIRED ||
        detail == @ffi.MBCRYPTO_DETAIL_FORKED_CHILD) {
        @crypto_types.ProtocolErrorCode::ForbiddenCapability
      } else {
        @crypto_types.ProtocolErrorCode::BoundaryMismatch
      }
  }
}

///|
/// Construct the production native `GuardedSecretVault` backed by `mbcrypto`'s
/// guarded `mmap` secret arena (`PROT_NONE` guard pages, `MADV_DONTFORK`,
/// `MADV_DONTDUMP`, `mlock`, `explicit_bzero` + volatile readback) and C11
/// constant-time zero-division RFC 6979 HMAC-SHA-256 DRBG.
pub fn new_strict_guarded_vault() -> @ecdsa.GuardedSecretVault {
  {
    policy_flags: fn() { @ffi.secret_arena_policy_flags() },
    alloc_secret: fn(secret : Bytes) {
      try {
        Ok(@ffi.secret_alloc_strict(secret))
      } catch {
        err => Err(map_crypto_error(err))
      }
    },
    free_secret: fn(handle : UInt64) {
      try {
        @ffi.secret_free(handle)
        Ok(())
      } catch {
        err => Err(map_crypto_error(err))
      }
    },
    read_u64_le4: fn(handle : UInt64, out4 : FixedArray[UInt64]) {
      try {
        @ffi.secret_read_u64_le4(handle, out4)
        Ok(())
      } catch {
        err => Err(map_crypto_error(err))
      }
    },
    wipe_u64_array: fn(buf : FixedArray[UInt64]) { @ffi.wipe_u64_array(buf) },
    derive_k_rfc6979: fn(
      d_handle : UInt64,
      digest32 : Bytes,
      order32 : Bytes,
      retry_idx : UInt,
    ) {
      try {
        Ok(
          @ffi.rfc6979_sha256_derive_k_guarded(
            d_handle,
            digest32,
            order32,
            retry_idx,
            alloc_flags=@ffi.MBCRYPTO_ALLOC_STRICT_GUARDED,
          ),
        )
      } catch {
        err => Err(map_crypto_error(err))
      }
    },
  }
}

///|
/// Open a fresh durable native `EcdsaCustodySigner` backed by a POSIX
/// `FileJournalSink` at `sink_path` and the strict `mbcrypto` guarded secret vault.
pub fn new_durable_signer(
  sink_path : String,
  journal_seed : Bytes,
) -> Result[@ecdsa.EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  @ecdsa.EcdsaCustodySigner::new_durable(
    sink_path,
    journal_seed,
    vault=new_strict_guarded_vault(),
  )
}

///|
/// Open a fresh durable native `EcdsaCustodySigner` with an explicit opt-in
/// `PrehashAuthority`, backed by `FileJournalSink` and the strict `mbcrypto` vault.
pub fn new_durable_signer_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
) -> Result[
  (@ecdsa.EcdsaCustodySigner, @ecdsa.PrehashAuthority),
  @crypto_types.ProtocolErrorCode,
] {
  @ecdsa.EcdsaCustodySigner::new_durable_with_prehash_authority(
    sink_path,
    journal_seed,
    authority_id,
    vault=new_strict_guarded_vault(),
  )
}

///|
/// Recover a durable native `EcdsaCustodySigner` from an existing POSIX
/// `FileJournalSink` at `sink_path`, bound to the strict `mbcrypto` vault.
pub fn recover_durable_signer(
  sink_path : String,
  journal_seed : Bytes,
) -> Result[@ecdsa.EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  @ecdsa.EcdsaCustodySigner::recover_from_journal(
    sink_path,
    journal_seed,
    vault=new_strict_guarded_vault(),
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
  @ecdsa.EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
    sink_path,
    journal_seed,
    authority_id,
    vault=new_strict_guarded_vault(),
  )
}
