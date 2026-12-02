// Native-only sealed constructor for `GuardedSecretVault` (`F-02`, `SOL-03`, `CAG-23/24`, `A7`, `D6`, `R1-01`, `A1-02`, `A1-04`, `A1-07`).
// Backed exclusively by the C11 `mbcrypto` curve- & generation-tagged `MBCRYPTO_DOMAIN_ECDSA_VAULT`
// guarded mmap + mlock + MADV_DONTFORK + MADV_DONTDUMP + explicit_bzero secret arena.
// ZERO secret limb read-back (`read_u64_le4`) is declared or bound on the production vault surface:
// key validation, public-key + fingerprint derivation, ECDSA signing, and BIP-340 Schnorr signing
// all execute strictly inside the mlocked C vault workspace.

///|
extern "c" fn ffi_ecdsa_vault_policy_flags() -> UInt = "moonbit_ecdsa_vault_policy_flags"

///|
#borrow(src, out_token, out_generation)
extern "c" fn ffi_ecdsa_vault_handle_alloc_strict(
  curve_id : UInt,
  src : Bytes,
  len : Int,
  out_token : FixedArray[UInt64],
  out_generation : FixedArray[UInt64],
) -> UInt64 = "moonbit_ecdsa_vault_handle_alloc_strict"

///|
#borrow(src, out_token, out_generation)
extern "c" fn ffi_ecdsa_vault_handle_alloc_strict_wipeable(
  curve_id : UInt,
  src : FixedArray[Byte],
  len : Int,
  out_token : FixedArray[UInt64],
  out_generation : FixedArray[UInt64],
) -> UInt64 = "moonbit_ecdsa_vault_handle_alloc_strict_wipeable"

///|
#borrow(buf)
extern "c" fn ffi_ecdsa_vault_wipe_byte_array(
  buf : FixedArray[Byte],
  len : Int,
) -> Unit = "moonbit_ecdsa_vault_wipe_byte_array"

///|
extern "c" fn ffi_ecdsa_vault_handle_free(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
) -> UInt64 = "moonbit_ecdsa_vault_handle_free"

///|
extern "c" fn ffi_ecdsa_vault_handle_is_live(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
) -> Int = "moonbit_ecdsa_vault_handle_is_live"

///|
#borrow(out_pub_comp33, out_fp32)
extern "c" fn ffi_ecdsa_vault_handle_derive_pub_and_fp_ct(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
  out_pub_comp33 : FixedArray[Byte],
  out_pub_len : Int,
  out_fp32 : FixedArray[Byte],
  out_fp_len : Int,
) -> UInt64 = "moonbit_ecdsa_vault_handle_derive_pub_and_fp_ct"

///|
#borrow(digest32, out_r_be32, out_s_be32, out_was_high_s)
extern "c" fn ffi_ecdsa_vault_handle_sign_attempt_rfc6979_ct(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
  digest32 : Bytes,
  digest_len : Int,
  retry_idx : UInt,
  normalize_low_s : Int,
  out_r_be32 : FixedArray[Byte],
  out_r_len : Int,
  out_s_be32 : FixedArray[Byte],
  out_s_len : Int,
  out_was_high_s : FixedArray[Int],
) -> UInt64 = "moonbit_ecdsa_vault_handle_sign_attempt_rfc6979_ct"

///|
#borrow(expected_pub_xonly32, msg, aux32, out_sig64)
extern "c" fn ffi_ecdsa_vault_handle_sign_schnorr_bip340_ct(
  token : UInt64,
  expected_generation : UInt64,
  expected_pub_xonly32 : Bytes,
  expected_pub_len : Int,
  msg : Bytes,
  msg_len : Int,
  aux32 : Bytes,
  aux_len : Int,
  out_sig64 : FixedArray[Byte],
  out_sig_len : Int,
) -> UInt64 = "moonbit_ecdsa_vault_handle_sign_schnorr_bip340_ct"

///|
fn curve_to_c_id(curve : @vocab.EcdsaCurve) -> UInt {
  match curve {
    @vocab.EcdsaCurve::Secp256k1 => 1U
    @vocab.EcdsaCurve::P256 => 2U
  }
}

///|
fn unwrap_slot_parts(handle : VaultSlotHandle) -> (UInt, UInt64, UInt64) {
  match handle {
    Secp256k1Slot(h) => (1U, h.raw_token, h.generation)
    P256Slot(h) => (2U, h.raw_token, h.generation)
  }
}

///|
fn wrap_slot_parts(
  curve : @vocab.EcdsaCurve,
  raw_token : UInt64,
  generation : UInt64,
) -> VaultSlotHandle {
  match curve {
    @vocab.EcdsaCurve::Secp256k1 =>
      Secp256k1Slot({ raw_token, generation })
    @vocab.EcdsaCurve::P256 => P256Slot({ raw_token, generation })
  }
}

///|
fn map_native_vault_status(packed : UInt64) -> @crypto_types.ProtocolErrorCode {
  let code = (packed >> 32).to_uint()
  let detail = (packed & 0xFFFF_FFFFUL).to_uint()
  if code == 3U || code == 2U {
    // MBCRYPTO_ERR_STALE_HANDLE | MBCRYPTO_ERR_INVALID_HANDLE (incl. generation/curve mismatch)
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
/// Open the sole production native `GuardedSecretVault` (`F-02`, `SOL-03`, `CAG-23/24`, `A7`, `D6`, `R1-01`).
/// Probes live C11 `mbcrypto` secret-arena policy flags and fails closed with
/// `Err(ForbiddenCapability)` unless ALL mandatory flags (`GUARD_PAGES | DONTFORK |
/// DONTDUMP | MLOCK = 0x1EU`) are active. All slot handles are curve- & generation-tagged
/// opaque tokens backed by `MBCRYPTO_DOMAIN_ECDSA_VAULT`, with strictly handle-only
/// in-vault pubkey/fingerprint derivation, ECDSA signing, and BIP-340 Schnorr signing.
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
    alloc_secret: fn(curve : @vocab.EcdsaCurve, secret : Bytes) {
      let out_tok : FixedArray[UInt64] = FixedArray::make(1, 0UL)
      let out_gen : FixedArray[UInt64] = FixedArray::make(1, 0UL)
      let st = ffi_ecdsa_vault_handle_alloc_strict(
        curve_to_c_id(curve),
        secret,
        secret.length(),
        out_tok,
        out_gen,
      )
      if st != 0UL || out_tok[0] == 0UL || out_gen[0] == 0UL {
        Err(map_native_vault_status(st))
      } else {
        Ok(wrap_slot_parts(curve, out_tok[0], out_gen[0]))
      }
    },
    alloc_secret_wipeable: fn(
      curve : @vocab.EcdsaCurve,
      secret : FixedArray[Byte],
    ) {
      let out_tok : FixedArray[UInt64] = FixedArray::make(1, 0UL)
      let out_gen : FixedArray[UInt64] = FixedArray::make(1, 0UL)
      let st = ffi_ecdsa_vault_handle_alloc_strict_wipeable(
        curve_to_c_id(curve),
        secret,
        secret.length(),
        out_tok,
        out_gen,
      )
      if st != 0UL || out_tok[0] == 0UL || out_gen[0] == 0UL {
        Err(map_native_vault_status(st))
      } else {
        Ok(wrap_slot_parts(curve, out_tok[0], out_gen[0]))
      }
    },
    wipe_byte_array: fn(buf : FixedArray[Byte]) {
      ffi_ecdsa_vault_wipe_byte_array(buf, buf.length())
    },
    free_secret: fn(handle : VaultSlotHandle) {
      let (cid, tok, gen) = unwrap_slot_parts(handle)
      let st = ffi_ecdsa_vault_handle_free(cid, tok, gen)
      if st != 0UL {
        Err(map_native_vault_status(st))
      } else {
        Ok(())
      }
    },
    is_live: fn(handle : VaultSlotHandle) {
      let (cid, tok, gen) = unwrap_slot_parts(handle)
      ffi_ecdsa_vault_handle_is_live(cid, tok, gen) == 1
    },
    derive_pub_and_fp: fn(
      curve : @vocab.EcdsaCurve,
      handle : VaultSlotHandle,
    ) {
      if handle.curve() != curve {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      let (cid, tok, gen) = unwrap_slot_parts(handle)
      let out_pub : FixedArray[Byte] = FixedArray::make(33, b'\x00')
      let out_fp : FixedArray[Byte] = FixedArray::make(32, b'\x00')
      let st = ffi_ecdsa_vault_handle_derive_pub_and_fp_ct(
        cid,
        tok,
        gen,
        out_pub,
        33,
        out_fp,
        32,
      )
      if st != 0UL {
        Err(map_native_vault_status(st))
      } else {
        Ok((Bytes::from_array(out_pub), Bytes::from_array(out_fp)))
      }
    },
    sign_attempt_rfc6979_ct: Some(fn(
      curve : @vocab.EcdsaCurve,
      d_handle : VaultSlotHandle,
      digest32 : Bytes,
      retry_idx : UInt,
      normalize_low_s : Bool,
    ) {
      if retry_idx > MAX_RFC6979_RETRIES.reinterpret_as_uint() ||
        @proof_kernels.rfc6979_retry_exhausted(
          retry_idx.reinterpret_as_int(),
          MAX_RFC6979_RETRIES,
        ) {
        return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
      }
      if d_handle.curve() != curve {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      let (cid, d_tok, d_gen) = unwrap_slot_parts(d_handle)
      let out_r : FixedArray[Byte] = FixedArray::make(32, b'\x00')
      let out_s : FixedArray[Byte] = FixedArray::make(32, b'\x00')
      let was_high : FixedArray[Int] = FixedArray::make(1, 0)
      let st = ffi_ecdsa_vault_handle_sign_attempt_rfc6979_ct(
        cid,
        d_tok,
        d_gen,
        digest32,
        digest32.length(),
        retry_idx,
        if normalize_low_s { 1 } else { 0 },
        out_r,
        32,
        out_s,
        32,
        was_high,
      )
      if st == 0UL {
        Ok(
          VaultAttemptSigned(
            Bytes::from_array(out_r),
            Bytes::from_array(out_s),
            was_high[0] != 0,
          ),
        )
      } else {
        let code = (st >> 32).to_uint()
        let detail = (st & 0xFFFF_FFFFUL).to_uint()
        if code == 6U && detail == 32U {
          Ok(VaultAttemptRetry)
        } else if code == 6U && detail == 34U {
          Ok(VaultAttemptUnsupported)
        } else {
          Err(map_native_vault_status(st))
        }
      }
    }),
    sign_schnorr_bip340_ct: Some(fn(
      d_handle : VaultSlotHandle,
      expected_pub_xonly32 : Bytes,
      msg : Bytes,
      aux32 : Bytes,
    ) {
      if d_handle.curve() != @vocab.EcdsaCurve::Secp256k1 {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      let (_, d_tok, d_gen) = unwrap_slot_parts(d_handle)
      let out_sig : FixedArray[Byte] = FixedArray::make(64, b'\x00')
      let st = ffi_ecdsa_vault_handle_sign_schnorr_bip340_ct(
        d_tok,
        d_gen,
        expected_pub_xonly32,
        expected_pub_xonly32.length(),
        msg,
        msg.length(),
        aux32,
        aux32.length(),
        out_sig,
        64,
      )
      if st == 0UL {
        let sig_64 = Bytes::from_array(out_sig)
        let r_bytes = slice_bytes_ecdsa(sig_64, 0, 32)
        let s_bytes = slice_bytes_ecdsa(sig_64, 32, 32)
        Ok(VaultSchnorrSigned(sig_64, r_bytes, s_bytes))
      } else {
        let code = (st >> 32).to_uint()
        let detail = (st & 0xFFFF_FFFFUL).to_uint()
        if code == 6U && detail == 20U {
          // MBCRYPTO_ERR_INTERNAL + MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED
          Ok(VaultSchnorrWipeFailed)
        } else if code == 6U && detail == 37U {
          // MBCRYPTO_ERR_INTERNAL + MBCRYPTO_DETAIL_PUBKEY_MISMATCH
          Ok(VaultSchnorrPubkeyMismatch)
        } else if code == 6U && detail == 32U {
          // MBCRYPTO_ERR_INTERNAL + MBCRYPTO_DETAIL_ZERO_SCALAR
          Ok(VaultSchnorrZeroNonce)
        } else {
          Err(map_native_vault_status(st))
        }
      }
    }),
  })
}
