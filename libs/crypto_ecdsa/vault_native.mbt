// Native-only sealed constructor for `GuardedSecretVault` (`F-02`, `SOL-03`, `CAG-23/24`).
// Backed exclusively by the C11 `mbcrypto` guarded mmap + mlock + MADV_DONTFORK +
// MADV_DONTDUMP + explicit_bzero secret arena and constant-time RFC 6979 DRBG.

///|
extern "c" fn ffi_ecdsa_vault_policy_flags() -> UInt = "moonbit_ecdsa_vault_policy_flags"

///|
#borrow(src, out_status)
extern "c" fn ffi_ecdsa_vault_alloc_strict(
  src : Bytes,
  len : Int,
  out_status : FixedArray[UInt64],
) -> UInt64 = "moonbit_ecdsa_vault_alloc_strict"

///|
extern "c" fn ffi_ecdsa_vault_free(handle : UInt64) -> UInt64 = "moonbit_ecdsa_vault_free"

///|
#borrow(out4)
extern "c" fn ffi_ecdsa_vault_read_u64_le4(
  handle : UInt64,
  out4 : FixedArray[UInt64],
  out4_len : Int,
) -> UInt64 = "moonbit_ecdsa_vault_read_u64_le4"

///|
#borrow(buf)
extern "c" fn ffi_ecdsa_vault_wipe_u64_array(
  buf : FixedArray[UInt64],
  len : Int,
) -> Unit = "moonbit_ecdsa_vault_wipe_u64_array"

///|
#borrow(digest32, order_be32, out_status)
extern "c" fn ffi_ecdsa_vault_rfc6979_derive_k(
  secret_handle : UInt64,
  digest32 : Bytes,
  digest_len : Int,
  order_be32 : Bytes,
  order_len : Int,
  retry_idx : UInt,
  out_status : FixedArray[UInt64],
) -> UInt64 = "moonbit_ecdsa_vault_rfc6979_derive_k"

///|
fn map_native_vault_status(packed : UInt64) -> @crypto_types.ProtocolErrorCode {
  let code = (packed >> 32).to_uint()
  let detail = (packed & 0xFFFF_FFFFUL).to_uint()
  if code == 3U || code == 2U {
    // MBCRYPTO_ERR_STALE_HANDLE | MBCRYPTO_ERR_INVALID_HANDLE
    @crypto_types.ProtocolErrorCode::StaleKeyHandle
  } else if code == 4U {
    // MBCRYPTO_ERR_CAPACITY
    @crypto_types.ProtocolErrorCode::MemoryLimitExceeded
  } else if code == 8U {
    // MBCRYPTO_ERR_OUT_OF_BOUNDS
    @crypto_types.ProtocolErrorCode::SizeLimitExceeded
  } else if code == 5U || code == 1U {
    // MBCRYPTO_ERR_INVALID_LEN | MBCRYPTO_ERR_NULL_ARG
    @crypto_types.ProtocolErrorCode::InvalidEncoding
  } else if code == 6U && (detail == 23U || detail == 24U || detail == 22U) {
    // MBCRYPTO_ERR_INTERNAL + (MLOCK_REQUIRED | POLICY_REQUIRED | FORKED_CHILD)
    @crypto_types.ProtocolErrorCode::ForbiddenCapability
  } else {
    @crypto_types.ProtocolErrorCode::BoundaryMismatch
  }
}

///|
/// Open the sole production native `GuardedSecretVault` (`F-02`, `SOL-03`, `CAG-23/24`).
/// Probes live C11 `mbcrypto` secret-arena policy flags and fails closed with
/// `Err(ForbiddenCapability)` unless ALL mandatory flags (`GUARD_PAGES | DONTFORK |
/// DONTDUMP | MLOCK = 0x1EU`) are active.
pub fn GuardedSecretVault::open_native_strict() -> Result[
  GuardedSecretVault,
  @crypto_types.ProtocolErrorCode,
] {
  let flags = ffi_ecdsa_vault_policy_flags()
  if (flags & VAULT_REQUIRED_POLICY_FLAGS) != VAULT_REQUIRED_POLICY_FLAGS {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  Ok({
    policy_flags: fn() { ffi_ecdsa_vault_policy_flags() },
    alloc_secret: fn(secret : Bytes) {
      let st : FixedArray[UInt64] = FixedArray::make(1, 0UL)
      let h = ffi_ecdsa_vault_alloc_strict(secret, secret.length(), st)
      if st[0] != 0UL || h == 0UL {
        Err(map_native_vault_status(st[0]))
      } else {
        Ok(h)
      }
    },
    free_secret: fn(handle : UInt64) {
      let st = ffi_ecdsa_vault_free(handle)
      if st != 0UL {
        Err(map_native_vault_status(st))
      } else {
        Ok(())
      }
    },
    read_u64_le4: fn(handle : UInt64, out4 : FixedArray[UInt64]) {
      let st = ffi_ecdsa_vault_read_u64_le4(handle, out4, out4.length())
      if st != 0UL {
        Err(map_native_vault_status(st))
      } else {
        Ok(())
      }
    },
    wipe_u64_array: fn(buf : FixedArray[UInt64]) {
      ffi_ecdsa_vault_wipe_u64_array(buf, buf.length())
    },
    derive_k_rfc6979: fn(
      d_handle : UInt64,
      digest32 : Bytes,
      order32 : Bytes,
      retry_idx : UInt,
    ) {
      let st : FixedArray[UInt64] = FixedArray::make(1, 0UL)
      let kh = ffi_ecdsa_vault_rfc6979_derive_k(
        d_handle,
        digest32,
        digest32.length(),
        order32,
        order32.length(),
        retry_idx,
        st,
      )
      if st[0] != 0UL || kh == 0UL {
        Err(map_native_vault_status(st[0]))
      } else {
        Ok(kh)
      }
    },
  })
}
