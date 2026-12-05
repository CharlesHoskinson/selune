///|
/// Native-only whitebox custody signing, mandatory durable sink (`SOL-02`), guarded secret
/// vault lifecycle & policy enforcement (`SOL-03`), POSIX `FileJournalSink` restart recovery,
/// failing-sink persistence failure injection, pre-derivation `retry_idx` fencing,
/// `D1-F6` journal argument verification, `D1-F7`/`D1-F11` policy & pre-reservation validation,
/// `D1-F9` `stored_public_key` + operator `reconcile_unresolved`, and `CRYPTO-Q4` fault controls.

///|
#borrow(path)
extern "c" fn ffi_wb_cleanup_dir(path : Bytes, path_len : Int) -> Int = "custody_fs_cleanup_test_dir"

///|
extern "c" fn ffi_ecdsa_vault_active_count() -> UInt = "moonbit_ecdsa_vault_active_count"

///|
extern "c" fn ffi_ecdsa_vault_read_count() -> UInt64 = "moonbit_ecdsa_vault_read_count"

///|
extern "c" fn ffi_ecdsa_vault_wipe_count() -> UInt64 = "moonbit_ecdsa_vault_wipe_count"

///|
#borrow(out4)
extern "c" fn wb_ffi_ecdsa_vault_handle_read_u64_le4(
  curve_id : UInt,
  token : UInt64,
  expected_generation : UInt64,
  out4 : FixedArray[UInt64],
  out4_len : Int,
) -> UInt64 = "moonbit_ecdsa_vault_handle_read_u64_le4"

///|
#borrow(buf)
extern "c" fn wb_ffi_ecdsa_vault_wipe_u64_array(
  buf : FixedArray[UInt64],
  len : Int,
) -> Unit = "moonbit_ecdsa_vault_wipe_u64_array"

///|
#borrow(digest32, out_k_token, out_k_generation)
extern "c" fn wb_ffi_ecdsa_vault_handle_derive_rfc6979_k(
  curve_id : UInt,
  d_token : UInt64,
  d_expected_generation : UInt64,
  digest32 : Bytes,
  digest_len : Int,
  retry_idx : UInt,
  out_k_token : FixedArray[UInt64],
  out_k_generation : FixedArray[UInt64],
) -> UInt64 = "moonbit_ecdsa_vault_handle_derive_rfc6979_k"

///|
fn wb_native_derive_k_rfc6979(
  d_handle : VaultSlotHandle,
  digest32 : Bytes,
  retry_idx : UInt,
) -> Result[VaultSlotHandle, @crypto_types.ProtocolErrorCode] {
  if retry_idx > MAX_RFC6979_RETRIES.reinterpret_as_uint() ||
    @proof_kernels.rfc6979_retry_exhausted(
      retry_idx.reinterpret_as_int(),
      MAX_RFC6979_RETRIES,
    ) {
    return Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
  let (cid, d_tok, d_gen) = unwrap_slot_parts(d_handle)
  let out_k_tok : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let out_k_gen : FixedArray[UInt64] = FixedArray::make(1, 0UL)
  let st = wb_ffi_ecdsa_vault_handle_derive_rfc6979_k(
    cid,
    d_tok,
    d_gen,
    digest32,
    digest32.length(),
    retry_idx,
    out_k_tok,
    out_k_gen,
  )
  if st != 0UL || out_k_tok[0] == 0UL || out_k_gen[0] == 0UL {
    Err(map_native_vault_status(st))
  } else {
    Ok(wrap_slot_parts(d_handle.curve(), out_k_tok[0], out_k_gen[0]))
  }
}

///|
fn wb_native_read_u64_le4(
  handle : VaultSlotHandle,
  out4 : FixedArray[UInt64],
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  let (cid, tok, gen) = unwrap_slot_parts(handle)
  let st = wb_ffi_ecdsa_vault_handle_read_u64_le4(
    cid,
    tok,
    gen,
    out4,
    out4.length(),
  )
  if st != 0UL {
    Err(map_native_vault_status(st))
  } else {
    Ok(())
  }
}

///|
fn wb_native_wipe_u64_array(buf : FixedArray[UInt64]) -> Unit {
  wb_ffi_ecdsa_vault_wipe_u64_array(buf, buf.length())
}

///|
/// Whitebox-only single-use nonce lease test helper (production signing executes
/// entirely inside the mlocked C11 vault workspace without exposing nonce limbs).
priv struct WbGuardedVaultNonceLease {
  mv : MockGuardedVault
  handle : VaultSlotHandle
  reservation_key : String
  mut consumed : Bool
  mut released : Bool
}

///|
fn WbGuardedVaultNonceLease::issue(
  mv : MockGuardedVault,
  handle : VaultSlotHandle,
  reservation_key : String,
) -> WbGuardedVaultNonceLease {
  { mv, handle, reservation_key, consumed: false, released: false }
}

///|
fn WbGuardedVaultNonceLease::read_once_into(
  self : WbGuardedVaultNonceLease,
  expected_reservation_key : String,
  dst : FixedArray[UInt64],
) -> Result[Unit, NonceLeaseError] {
  if self.reservation_key != expected_reservation_key {
    return Err(DerivationFailed(@crypto_types.ProtocolErrorCode::BoundaryMismatch))
  }
  if self.consumed || self.released {
    return Err(NonceAlreadyConsumed)
  }
  self.consumed = true
  match self.mv.wb_read_u64_le4(self.handle, dst) {
    Ok(_) => Ok(())
    Err(e) => Err(DerivationFailed(e))
  }
}

///|
fn WbGuardedVaultNonceLease::release(
  self : WbGuardedVaultNonceLease,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  self.consumed = true
  if self.released {
    return Ok(())
  }
  self.released = true
  self.mv.wb_free_secret(self.handle)
}

///|
fn wb_cleanup_dir(dir : String) -> Unit {
  let b = ascii_bytes(dir)
  let _ = ffi_wb_cleanup_dir(b, b.length())
}

///|
/// Whitebox-only fault-injection enum for `CRYPTO-Q4` `self_verify` negative controls
/// (`Finding #15` — lives strictly in `sign_native_wbtest.mbt`, NEVER compiled into production `sign.mbt`).
priv enum WbEcdsaSignFaultMode {
  NoFault
  FlipRPointLimb
  FlipSecretDWithStoredQ
  FlipSecretDBuggyRecomputeQ
  ForceConstantNonceK
}

///|
priv enum WbRawAttemptSecp256k1 {
  WbSigned(RawSignedSecp256k1, @curve.AffinePointSecp256k1?)
  WbZeroR
  WbZeroS
}

///|
priv enum WbRawAttemptP256 {
  WbSigned(RawSignedP256, @curve.AffinePointP256?)
  WbZeroR
  WbZeroS
}

///|
fn wb_sign_guarded_secp256k1_attempt_with_fault(
  mv : MockGuardedVault,
  vault_handle : VaultSlotHandle,
  reservation_key : String,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  retry_idx : Int,
  fault : WbEcdsaSignFaultMode,
  seam : ZeroInjectionSeam,
) -> Result[WbRawAttemptSecp256k1, @crypto_types.ProtocolErrorCode] {
  let order_be32 = @field.secp256k1_n().to_be_bytes()
  let k_handle = match
    mv.wb_derive_k_rfc6979(
      vault_handle,
      digest.to_bytes(),
      order_be32,
      retry_idx.reinterpret_as_uint(),
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let k_vault_lease = WbGuardedVaultNonceLease::issue(
    mv,
    k_handle,
    reservation_key,
  )
  let k_limbs = FixedArray::make(4, 0UL)
  let d_limbs = FixedArray::make(4, 0UL)
  let z = @field.bits2int_mod_n_secp256k1(digest)

  let attempt_res : Result[WbRawAttemptSecp256k1, @crypto_types.ProtocolErrorCode] = match
    k_vault_lease.read_once_into(reservation_key, k_limbs) {
    Err(NonceAlreadyConsumed) =>
      Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    Err(ZeroSignatureComponent) =>
      Err(@crypto_types.ProtocolErrorCode::InvalidProof)
    Err(DerivationFailed(e)) => Err(e)
    Ok(_) =>
      match mv.wb_read_u64_le4(vault_handle, d_limbs) {
        Err(e) => Err(e)
        Ok(_) => {
          let k_u = match fault {
            ForceConstantNonceK => @core.U256::one()
            _ =>
              @core.U256::from_limbs(
                k_limbs[0],
                k_limbs[1],
                k_limbs[2],
                k_limbs[3],
              )
          }
          let d_u = @core.U256::from_limbs(
            d_limbs[0],
            d_limbs[1],
            d_limbs[2],
            d_limbs[3],
          )
          match
            (
              @field.NonZeroScalarSecp256k1::from_u256_checked(k_u),
              @field.NonZeroScalarSecp256k1::from_u256_checked(d_u),
            ) {
            (Ok(k_nz), Ok(d_nz)) => {
              let k_lease = NonceLeaseSecp256k1::issue(
                @field.SecretScalarSecp256k1::from_nonzero(k_nz),
              )
              let k_sec = match k_lease.consume_once() {
                Ok(v) => v
                Err(_) =>
                  return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
              }
              let (d_sec_eff, buggy_q_opt) : (
                @field.SecretScalarSecp256k1,
                @curve.AffinePointSecp256k1?,
              ) = match fault {
                FlipSecretDWithStoredQ => {
                  let df = d_nz.to_fn().add(@field.FnSecp256k1::one())
                  let df_nz = match df.to_nonzero() {
                    Some(v) => v
                    None =>
                      @field.NonZeroScalarSecp256k1::from_u256_checked(
                        @core.U256::one(),
                      ).unwrap()
                  }
                  (@field.SecretScalarSecp256k1::from_nonzero(df_nz), None)
                }
                FlipSecretDBuggyRecomputeQ => {
                  let df = d_nz.to_fn().add(@field.FnSecp256k1::one())
                  let df_nz = match df.to_nonzero() {
                    Some(v) => v
                    None =>
                      @field.NonZeroScalarSecp256k1::from_u256_checked(
                        @core.U256::one(),
                      ).unwrap()
                  }
                  let df_sec = @field.SecretScalarSecp256k1::from_nonzero(df_nz)
                  let q_buggy = @curve.scalar_mul_base_ct_secp256k1(df_sec).to_affine()
                  (df_sec, q_buggy)
                }
                _ => (@field.SecretScalarSecp256k1::from_nonzero(d_nz), None)
              }
              let big_r = @curve.scalar_mul_base_ct_secp256k1(k_sec)
              let r_fn = match big_r.to_affine() {
                Some(pt) => @field.fp_to_fn_secp256k1(pt.x())
                None => @field.FnSecp256k1::zero()
              }
              let r_effective = match seam {
                ForceZeroRAtRetry(t) =>
                  if t == retry_idx {
                    @field.FnSecp256k1::zero()
                  } else {
                    r_fn
                  }
                _ => r_fn
              }
              match r_effective.to_nonzero() {
                None => Ok(WbZeroR)
                Some(r_nz_base) => {
                  let s_opt : @field.NonZeroScalarSecp256k1? = match seam {
                    ForceZeroSAtRetry(t) =>
                      if t == retry_idx {
                        Option::None
                      } else {
                        @field.SecretScalarSecp256k1::ct_sign_s(
                          k_sec, r_nz_base, d_sec_eff, z,
                        )
                      }
                    _ =>
                      @field.SecretScalarSecp256k1::ct_sign_s(
                        k_sec, r_nz_base, d_sec_eff, z,
                      )
                  }
                  match s_opt {
                    None => Ok(WbZeroS)
                    Some(s_nz) => {
                      let r_final = match fault {
                        FlipRPointLimb => {
                          let bad_r_fn = r_nz_base
                            .to_fn()
                            .add(@field.FnSecp256k1::one())
                          match bad_r_fn.to_nonzero() {
                            Some(v) => v
                            None =>
                              @field.NonZeroScalarSecp256k1::from_u256_checked(
                                @core.U256::one(),
                              ).unwrap()
                          }
                        }
                        _ => r_nz_base
                      }
                      Ok(
                        WbSigned(
                          RawSignedSecp256k1::from_raw_components(
                            r_final, s_nz, low_s_policy, retry_idx,
                          ),
                          buggy_q_opt,
                        ),
                      )
                    }
                  }
                }
              }
            }
            (Err(e), _) => Err(e)
            (_, Err(e)) => Err(e)
          }
        }
      }
  }

  mv.wb_wipe_u64_array(k_limbs)
  mv.wb_wipe_u64_array(d_limbs)
  let free_res = k_vault_lease.release()
  match (attempt_res, free_res) {
    (Ok(v), Ok(_)) => Ok(v)
    (Err(e), _) => Err(e)
    (Ok(_), Err(fe)) => Err(fe)
  }
}

///|
fn wb_sign_guarded_p256_attempt_with_fault(
  mv : MockGuardedVault,
  vault_handle : VaultSlotHandle,
  reservation_key : String,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  retry_idx : Int,
  fault : WbEcdsaSignFaultMode,
  seam : ZeroInjectionSeam,
) -> Result[WbRawAttemptP256, @crypto_types.ProtocolErrorCode] {
  let order_be32 = @field.p256_n().to_be_bytes()
  let k_handle = match
    mv.wb_derive_k_rfc6979(
      vault_handle,
      digest.to_bytes(),
      order_be32,
      retry_idx.reinterpret_as_uint(),
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let k_vault_lease = WbGuardedVaultNonceLease::issue(
    mv,
    k_handle,
    reservation_key,
  )
  let k_limbs = FixedArray::make(4, 0UL)
  let d_limbs = FixedArray::make(4, 0UL)
  let z = @field.bits2int_mod_n_p256(digest)

  let attempt_res : Result[WbRawAttemptP256, @crypto_types.ProtocolErrorCode] = match
    k_vault_lease.read_once_into(reservation_key, k_limbs) {
    Err(NonceAlreadyConsumed) =>
      Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    Err(ZeroSignatureComponent) =>
      Err(@crypto_types.ProtocolErrorCode::InvalidProof)
    Err(DerivationFailed(e)) => Err(e)
    Ok(_) =>
      match mv.wb_read_u64_le4(vault_handle, d_limbs) {
        Err(e) => Err(e)
        Ok(_) => {
          let k_u = match fault {
            ForceConstantNonceK => @core.U256::one()
            _ =>
              @core.U256::from_limbs(
                k_limbs[0],
                k_limbs[1],
                k_limbs[2],
                k_limbs[3],
              )
          }
          let d_u = @core.U256::from_limbs(
            d_limbs[0],
            d_limbs[1],
            d_limbs[2],
            d_limbs[3],
          )
          match
            (
              @field.NonZeroScalarP256::from_u256_checked(k_u),
              @field.NonZeroScalarP256::from_u256_checked(d_u),
            ) {
            (Ok(k_nz), Ok(d_nz)) => {
              let k_lease = NonceLeaseP256::issue(
                @field.SecretScalarP256::from_nonzero(k_nz),
              )
              let k_sec = match k_lease.consume_once() {
                Ok(v) => v
                Err(_) =>
                  return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
              }
              let (d_sec_eff, buggy_q_opt) : (
                @field.SecretScalarP256,
                @curve.AffinePointP256?,
              ) = match fault {
                FlipSecretDWithStoredQ => {
                  let df = d_nz.to_fn().add(@field.FnP256::one())
                  let df_nz = match df.to_nonzero() {
                    Some(v) => v
                    None =>
                      @field.NonZeroScalarP256::from_u256_checked(
                        @core.U256::one(),
                      ).unwrap()
                  }
                  (@field.SecretScalarP256::from_nonzero(df_nz), None)
                }
                FlipSecretDBuggyRecomputeQ => {
                  let df = d_nz.to_fn().add(@field.FnP256::one())
                  let df_nz = match df.to_nonzero() {
                    Some(v) => v
                    None =>
                      @field.NonZeroScalarP256::from_u256_checked(
                        @core.U256::one(),
                      ).unwrap()
                  }
                  let df_sec = @field.SecretScalarP256::from_nonzero(df_nz)
                  let q_buggy = @curve.scalar_mul_base_ct_p256(df_sec).to_affine()
                  (df_sec, q_buggy)
                }
                _ => (@field.SecretScalarP256::from_nonzero(d_nz), None)
              }
              let big_r = @curve.scalar_mul_base_ct_p256(k_sec)
              let r_fn = match big_r.to_affine() {
                Some(pt) => @field.fp_to_fn_p256(pt.x())
                None => @field.FnP256::zero()
              }
              let r_effective = match seam {
                ForceZeroRAtRetry(t) =>
                  if t == retry_idx {
                    @field.FnP256::zero()
                  } else {
                    r_fn
                  }
                _ => r_fn
              }
              match r_effective.to_nonzero() {
                None => Ok(WbZeroR)
                Some(r_nz_base) => {
                  let s_opt : @field.NonZeroScalarP256? = match seam {
                    ForceZeroSAtRetry(t) =>
                      if t == retry_idx {
                        Option::None
                      } else {
                        @field.SecretScalarP256::ct_sign_s(
                          k_sec, r_nz_base, d_sec_eff, z,
                        )
                      }
                    _ =>
                      @field.SecretScalarP256::ct_sign_s(
                        k_sec, r_nz_base, d_sec_eff, z,
                      )
                  }
                  match s_opt {
                    None => Ok(WbZeroS)
                    Some(s_nz) => {
                      let r_final = match fault {
                        FlipRPointLimb => {
                          let bad_r_fn = r_nz_base
                            .to_fn()
                            .add(@field.FnP256::one())
                          match bad_r_fn.to_nonzero() {
                            Some(v) => v
                            None =>
                              @field.NonZeroScalarP256::from_u256_checked(
                                @core.U256::one(),
                              ).unwrap()
                          }
                        }
                        _ => r_nz_base
                      }
                      Ok(
                        WbSigned(
                          RawSignedP256::from_raw_components(
                            r_final, s_nz, low_s_policy, retry_idx,
                          ),
                          buggy_q_opt,
                        ),
                      )
                    }
                  }
                }
              }
            }
            (Err(e), _) => Err(e)
            (_, Err(e)) => Err(e)
          }
        }
      }
  }

  mv.wb_wipe_u64_array(k_limbs)
  mv.wb_wipe_u64_array(d_limbs)
  let free_res = k_vault_lease.release()
  match (attempt_res, free_res) {
    (Ok(v), Ok(_)) => Ok(v)
    (Err(e), _) => Err(e)
    (Ok(_), Err(fe)) => Err(fe)
  }
}

///|
/// Whitebox-only fault/seam driver mirroring `sign_digest_internal` for `CRYPTO-Q4` &
/// pre-derivation retry-fence negative controls without compiling any fault branches into production.
fn wb_sign_digest_with_fault_and_seam(
  signer : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  zero_policy : ZeroComponentPolicy,
  fault : WbEcdsaSignFaultMode,
  seam : ZeroInjectionSeam,
  mv? : MockGuardedVault? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  if !compile_time_signing_allowed() ||
    !target_ecdsa_capability(signer.target).sign_supported {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if signer.sink is None {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let vault = match signer.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (profile_curve, low_s_policy) = match profile_curve_and_low_s(profile_id) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if profile_id == "P256FipsCustody" {
    match zero_policy {
      FipsFailClosed => ()
      Rfc6979Retry(_) =>
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
    }
  }
  let max_retries = match zero_policy {
    FipsFailClosed => 0
    Rfc6979Retry(n) =>
      if n < 0 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      } else if n > MAX_RFC6979_RETRIES {
        MAX_RFC6979_RETRIES
      } else {
        n
      }
  }
  let rec = match signer.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.curve != profile_curve {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let intent_digest = @codec.sha256_digest(digest.to_bytes())
  let verify_digest = clone_digest32(digest)

  for retry_idx = 0; retry_idx <= max_retries; retry_idx = retry_idx + 1 {
    let (req_id, rkey_str, nonce_hex) = match
      signer.reserve_attempt_before_derivation(
        handle, rec, profile_id, digest, intent_digest, retry_idx,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    match rec.stored_public_key {
      Secp256k1(stored_q) => {
        let attempt_res : Result[
          WbRawAttemptSecp256k1,
          @crypto_types.ProtocolErrorCode,
        ] = match mv {
          Some(mock_v) =>
            wb_sign_guarded_secp256k1_attempt_with_fault(
              mock_v, rec.vault_handle, rkey_str, digest, low_s_policy, retry_idx,
              fault, seam,
            )
          None =>
            match seam {
              ForceZeroRAtRetry(t) if t == retry_idx => Ok(WbZeroR)
              ForceZeroSAtRetry(t) if t == retry_idx => Ok(WbZeroS)
              _ =>
                match
                  sign_guarded_secp256k1_attempt(
                    vault, rec.vault_handle, rkey_str, digest, low_s_policy, retry_idx,
                  ) {
                  Ok(Signed(s)) => Ok(WbSigned(s, None))
                  Ok(ZeroR) => Ok(WbZeroR)
                  Ok(ZeroS) => Ok(WbZeroS)
                  Err(e) => Err(e)
                }
            }
        }
        let (signed, buggy_q_opt) = match attempt_res {
          Ok(WbSigned(s, bq)) => (s, bq)
          Ok(WbZeroR | WbZeroS) => {
            match
              signer.finalize_journal_rejected(
                handle.key_id,
                req_id,
                nonce_hex,
                @crypto_types.ProtocolErrorCode::InvalidProof,
                intent_digest,
              ) {
              Ok(_) => ()
              Err(je) => return Err(je)
            }
            match zero_policy {
              FipsFailClosed =>
                return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
              Rfc6979Retry(_) => continue
            }
          }
          Err(e) =>
            match
              signer.finalize_journal_rejected(
                handle.key_id, req_id, nonce_hex, e, intent_digest,
              ) {
              Ok(_) => return Err(e)
              Err(je) => return Err(je)
            }
        }
        let verify_q = match buggy_q_opt {
          Some(q_bad) => q_bad
          None => stored_q
        }
        match
          verify_core_secp256k1(
            verify_q,
            verify_digest,
            signed.r().to_fn(),
            signed.s().to_fn(),
            low_s_policy,
          ) {
          Valid => ()
          Invalid(_) => {
            signer.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
            return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        }
        return signer.finalize_signed_release(
          handle.key_id,
          @vocab.EcdsaCurve::Secp256k1,
          profile_id,
          signed.r().to_be_bytes(),
          signed.s().to_be_bytes(),
          signed.retry_idx_used(),
          signed.was_high_s(),
          signed.low_s_policy(),
          req_id,
          rkey_str,
          nonce_hex,
        )
      }
      P256(stored_q) => {
        let attempt_res : Result[
          WbRawAttemptP256,
          @crypto_types.ProtocolErrorCode,
        ] = match mv {
          Some(mock_v) =>
            wb_sign_guarded_p256_attempt_with_fault(
              mock_v, rec.vault_handle, rkey_str, digest, low_s_policy, retry_idx,
              fault, seam,
            )
          None =>
            match seam {
              ForceZeroRAtRetry(t) if t == retry_idx => Ok(WbZeroR)
              ForceZeroSAtRetry(t) if t == retry_idx => Ok(WbZeroS)
              _ =>
                match
                  sign_guarded_p256_attempt(
                    vault, rec.vault_handle, rkey_str, digest, low_s_policy, retry_idx,
                  ) {
                  Ok(Signed(s)) => Ok(WbSigned(s, None))
                  Ok(ZeroR) => Ok(WbZeroR)
                  Ok(ZeroS) => Ok(WbZeroS)
                  Err(e) => Err(e)
                }
            }
        }
        let (signed, buggy_q_opt) = match attempt_res {
          Ok(WbSigned(s, bq)) => (s, bq)
          Ok(WbZeroR | WbZeroS) => {
            match
              signer.finalize_journal_rejected(
                handle.key_id,
                req_id,
                nonce_hex,
                @crypto_types.ProtocolErrorCode::InvalidProof,
                intent_digest,
              ) {
              Ok(_) => ()
              Err(je) => return Err(je)
            }
            match zero_policy {
              FipsFailClosed =>
                return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
              Rfc6979Retry(_) => continue
            }
          }
          Err(e) =>
            match
              signer.finalize_journal_rejected(
                handle.key_id, req_id, nonce_hex, e, intent_digest,
              ) {
              Ok(_) => return Err(e)
              Err(je) => return Err(je)
            }
        }
        let verify_q = match buggy_q_opt {
          Some(q_bad) => q_bad
          None => stored_q
        }
        match
          verify_core_p256(
            verify_q,
            verify_digest,
            signed.r().to_fn(),
            signed.s().to_fn(),
            low_s_policy,
          ) {
          Valid => ()
          Invalid(_) => {
            signer.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
            return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        }
        return signer.finalize_signed_release(
          handle.key_id,
          @vocab.EcdsaCurve::P256,
          profile_id,
          signed.r().to_be_bytes(),
          signed.s().to_be_bytes(),
          signed.retry_idx_used(),
          signed.was_high_s(),
          signed.low_s_policy(),
          req_id,
          rkey_str,
          nonce_hex,
        )
      }
    }
  }
  Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
}

///|
/// Test-only whitebox simulation helper (`D1-F9`): lives exclusively in native wbtest (NOT in production `sign.mbt`).
fn wb_simulate_crash_before_record(
  signer : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[String, @crypto_types.ProtocolErrorCode] {
  let (expected_curve, _) = match profile_curve_and_low_s(profile_id) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rec = match signer.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.curve != expected_curve {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let rkey = build_reservation_key(
    rec.curve,
    rec.physical_key_hex,
    rec.key_epoch,
    digest,
    retry_idx,
  )
  let rkey_str = rkey.canonical_string()
  let nonce_ident = rkey.to_nonce_identity()
  let nonce_hex = nonce_ident.nonce_hex
  let req_id = "ecdsa-req-" + signer.next_req_seq.to_string()
  signer.next_req_seq = signer.next_req_seq + 1L
  let intent_digest = @codec.sha256_digest(digest.to_bytes())
  let req_ident : @crypto_types.RequestIdentity = {
    request_id: req_id,
    intent_digest,
    key_id: handle.key_id,
    key_epoch: rec.key_epoch,
  }
  try {
    signer.journal.record_pending(
      req_ident,
      @crypto_types.KeyOperation::Sign,
      Some(nonce_ident),
      rec.physical_key_hex,
      rec.key_epoch,
      ECDSA_PROVIDER_ID,
    )
    let _ = signer.journal.mark_unresolved(req_id, "crash-between-sign-and-record")
  } catch {
    e => return Err(e.error_code())
  }
  match signer.flush_sink_required(handle.key_id, req_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  signer.req_id_by_nonce.set(nonce_hex, req_id)
  signer.reservations.set(nonce_hex, Unresolved("crash-between-sign-and-record"))
  Ok(rkey_str)
}

///|
/// Test-only whitebox simulation helper (`SOL-02`, `D1-F2`): writes & flushes uncommitted `Pending` entry on disk.
fn wb_simulate_crash_pending_on_disk(
  signer : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  retry_idx? : Int = 0,
) -> Result[String, @crypto_types.ProtocolErrorCode] {
  let (expected_curve, _) = match profile_curve_and_low_s(profile_id) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let rec = match signer.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.curve != expected_curve {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let rkey = build_reservation_key(
    rec.curve,
    rec.physical_key_hex,
    rec.key_epoch,
    digest,
    retry_idx,
  )
  let rkey_str = rkey.canonical_string()
  let nonce_ident = rkey.to_nonce_identity()
  let nonce_hex = nonce_ident.nonce_hex
  let req_id = "ecdsa-req-" + signer.next_req_seq.to_string()
  signer.next_req_seq = signer.next_req_seq + 1L
  let intent_digest = @codec.sha256_digest(digest.to_bytes())
  let req_ident : @crypto_types.RequestIdentity = {
    request_id: req_id,
    intent_digest,
    key_id: handle.key_id,
    key_epoch: rec.key_epoch,
  }
  try {
    signer.journal.record_pending(
      req_ident,
      @crypto_types.KeyOperation::Sign,
      Some(nonce_ident),
      rec.physical_key_hex,
      rec.key_epoch,
      ECDSA_PROVIDER_ID,
    )
  } catch {
    e => return Err(e.error_code())
  }
  match signer.flush_sink_required(handle.key_id, req_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  signer.req_id_by_nonce.set(nonce_hex, req_id)
  signer.reservations.set(nonce_hex, Pending)
  Ok(rkey_str)
}

///|
fn fresh_durable_signer_with_prehash(
  prefix : String,
  seed : Bytes,
  authority_id : String,
  vault : GuardedSecretVault,
) -> (String, EcdsaCustodySigner, PrehashAuthority) {
  let dir = "/tmp/selune-v030-custody-ecdsa-wb-" + prefix
  wb_cleanup_dir(dir)
  match
    EcdsaCustodySigner::new_durable_with_prehash_authority(
      dir,
      seed,
      authority_id,
      vault~,
    ) {
    Ok((signer, auth)) => (dir, signer, auth)
    Err(_) => abort("unexpected new_durable_with_prehash_authority error")
  }
}

///|
test "native custody signer: curve isolation, guarded vault counters, PrehashAuthority, alias fencing, operator reconciliation, and CRYPTO-Q4 faults" {
  assert_true(compile_time_signing_allowed())
  assert_true(current_target_capability().sign_supported)

  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_p256 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  let mv = MockGuardedVault::new()
  let (dir_wb1, signer, auth) = fresh_durable_signer_with_prehash(
    "t1-curve-iso",
    journal_seed_32(),
    "ops-prehash-auth",
    mv.as_vault(),
  )

  let h_k1 = signer.import_secp256k1_key_with_policy(
    "k1-main",
    "phys-k1-01",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  assert_eq(mv.alloc_count, 1)
  assert_eq(mv.wipe_count, 1)
  // Cross-curve import on same physical_key_id MUST fail with BoundaryMismatch (and allocate 0 vault slots!)
  match signer.import_p256_key("p256-bad", "phys-k1-01", 1L, d_p256) {
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch) => ()
    _ => abort("Same physical_key_id cannot hold two curves")
  }
  assert_eq(mv.alloc_count, 1)
  let h_p256 = signer.import_p256_key_with_policy(
    "p256-main",
    "phys-p256-01",
    1L,
    d_p256,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  assert_eq(mv.alloc_count, 2)
  assert_eq(mv.wipe_count, 2)

  // Cross-curve signing attempt (secp256k1 handle with P256Der profile) -> BoundaryMismatch
  let tr1 = make_test_transcript("selune.ecdsa.cross-curve")
  match signer.sign_transcript(h_k1, "P256Der", tr1) {
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch) => ()
    _ => abort("Cross-curve profile signing must fail with BoundaryMismatch")
  }

  // Valid transcript sign on P-256 FIPS profile + verify guarded vault derive_k, wipe_u64_array, free_secret!
  let tr_p256 = make_test_transcript("selune.ecdsa.fips-tx")
  let signed_p256 = signer.sign_transcript(h_p256, "P256FipsCustody", tr_p256).unwrap()
  assert_eq(signed_p256.curve, @vocab.EcdsaCurve::P256)
  assert_eq(mv.derive_k_count, 1)
  assert_eq(mv.wipe_count, 4) // 2 import wipes + 2 signing scratch wipes (k_limbs, d_limbs)
  assert_eq(mv.free_count, 1) // ephemeral k_handle freed!
  assert_eq(mv.slots.length(), 2) // ONLY the 2 imported key handles remain live
  let tr_dig = tr_p256.digest() catch { _ => abort("digest failed") }
  let stored_q_p256 = match signer.stored_public_key(h_p256).unwrap() {
    P256(q) => q
    _ => abort("expected P256 stored Q")
  }
  assert_true(
    verify_p256_fips_custody(
      stored_q_p256.to_sec1_compressed(),
      tr_dig.to_bytes(),
      signed_p256.der_bytes,
    ).is_valid(),
  )

  // D1-F6 + Finding #2: verify journal entry binds cryptographic key_material_fingerprint
  // (NOT caller label!) in physical_key_hex and ECDSA_PROVIDER_ID in provider_id
  let expected_p256_mat_fp = @codec.bytes_to_hex(
    @field.SecretScalarP256::from_be_bytes(d_p256)
    .unwrap()
    .key_material_fingerprint(),
  )
  let label_only_p256_hex = canonical_physical_key_hex("phys-p256-01").unwrap()
  let j_entries = signer.journal.entries()
  assert_eq(j_entries.length(), 1)
  assert_eq(j_entries[0].physical_key_hex, expected_p256_mat_fp)
  assert_true(j_entries[0].physical_key_hex != label_only_p256_hex)
  assert_eq(j_entries[0].provider_id, "ecdsa-custody-signer")
  assert_true(j_entries[0].physical_key_hex != "ecdsa-custody-signer")

  // Prehashed signing requires matching physically-bound PrehashedSignCap
  let dig_cip49 = must_digest("eab5bb243eebe84ea6a4a2bdbd43d1a2768512d7f139368708e9873af83ada33")
  let wrong_cap = signer.authorize_prehashed_cap(auth, h_p256, "wrong curve cap").unwrap()
  match signer.sign_prehashed(h_k1, "Secp256k1Cip49", dig_cip49, wrong_cap) {
    Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation) => ()
    _ => abort("Mismatched PrehashedSignCap must fail with UnauthorizedOperation")
  }
  let good_cap = signer.authorize_prehashed_cap(auth, h_k1, "cardano-cip49-utxo-spend").unwrap()
  let out_cip49 = signer.sign_prehashed(h_k1, "Secp256k1Cip49", dig_cip49, good_cap).unwrap()
  assert_eq(
    @codec.bytes_to_hex(out_cip49.r_bytes),
    "6e935cfaf3bc504d61a3988bf6ab10724109cc8b7d299df608f926bfe6437b60",
  )
  assert_eq(
    @codec.bytes_to_hex(out_cip49.s_bytes),
    "0380df3d45b3897845a75eadc07366155622cdc8bf9c6c35f563905129f211d0",
  )
  assert_true(out_cip49.was_high_s)
  assert_eq(mv.derive_k_count, 2)
  assert_eq(mv.free_count, 2)
  assert_eq(mv.slots.length(), 2)

  // Replay of same 6-tuple (even via a second alias handle!) -> NonceAlreadyReserved
  let h_k1_alias = signer.register_alias("k1-alias", h_k1).unwrap()
  let alias_cap = signer.authorize_prehashed_cap(auth, h_k1_alias, "alias replay check").unwrap()
  match signer.sign_prehashed(h_k1_alias, "Secp256k1Cip49", dig_cip49, alias_cap) {
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved) => ()
    _ => abort("Alias replay of resolved 6-tuple must be fenced")
  }

  // Crash-unresolved retention across aliases + operator-authorized reconciliation (`FM-Q3`, `D1-F9`)
  let dig_crash = must_digest("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf")
  let crash_rkey = wb_simulate_crash_before_record(
    signer,
    h_k1,
    "Secp256k1Cip49",
    dig_crash,
  ).unwrap()
  match signer.reservation_state(crash_rkey) {
    Some(Unresolved(_)) => ()
    _ => abort("Crash must mark reservation Unresolved")
  }
  let alias_cap_crash = signer.authorize_prehashed_cap(
    auth,
    h_k1_alias,
    "alias crash fence check",
  ).unwrap()
  match signer.sign_prehashed(h_k1_alias, "Secp256k1Cip49", dig_crash, alias_cap_crash) {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => ()
    _ => abort("Unresolved reservation must fence retry even through alias")
  }
  // D2: ReconciliationAuthority is unforgeable and minted ONLY via ReconciliationCredential + HolderTransferRecord!
  assert_eq(
    signer.issue_reconciliation_credential("   "),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  let ops1_cred = signer.issue_reconciliation_credential("ops-1").unwrap()
  let transfer_ep1 = signer.record_holder_transfer(1L).unwrap()
  assert_eq(
    signer.record_holder_transfer(0L),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  let mut blank_reason_rejected = false
  try {
    let _ = ops1_cred.authorize_reconciliation(transfer_ep1, "  ")
  } catch {
    err => blank_reason_rejected = err.error_code() == @crypto_types.InvalidEncoding
  }
  assert_true(blank_reason_rejected)
  let lead_cred = signer.issue_reconciliation_credential("ops-custody-lead").unwrap()
  let lead_auth = try! lead_cred.authorize_reconciliation(
    transfer_ep1,
    "verified-external-receipt",
  )
  signer.reconcile_unresolved(
    crash_rkey,
    @custody.ReconciliationDecision::ConfirmResolved(dig_crash),
    lead_auth,
  ).unwrap()
  match signer.reservation_state(crash_rkey) {
    Some(Resolved(_)) => ()
    _ => abort("Reconciled reservation must become Resolved")
  }
  assert_true(signer.journal_entry_count() >= 3)

  // All 4 CRYPTO-Q4 fault-injection controls on BOTH secp256k1 and P-256
  let stored_q_k1 = match signer.stored_public_key(h_k1).unwrap() {
    Secp256k1(q) => q
    _ => abort("expected Secp256k1 stored Q")
  }
  let d_f1 = must_digest("1111111111111111111111111111111111111111111111111111111111111111")
  let d_f2 = must_digest("2222222222222222222222222222222222222222222222222222222222222222")
  let d_f3 = must_digest("3333333333333333333333333333333333333333333333333333333333333333")
  let d_f4 = must_digest("4444444444444444444444444444444444444444444444444444444444444444")

  // Fault 1: FlipRPointLimb -> caught by stored-Q self_verify (InvalidProof)
  match wb_sign_digest_with_fault_and_seam(signer, h_k1, "Secp256k1Cip49", d_f1, Rfc6979Retry(16), FlipRPointLimb, None, mv=Some(mv)) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 1 (FlipRPointLimb secp256k1) must be caught")
  }
  match wb_sign_digest_with_fault_and_seam(signer, h_p256, "P256FipsCustody", d_f1, FipsFailClosed, FlipRPointLimb, None, mv=Some(mv)) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 1 (FlipRPointLimb P-256) must be caught")
  }

  // Fault 2: FlipSecretDWithStoredQ -> caught by stored-Q self_verify (InvalidProof)
  match wb_sign_digest_with_fault_and_seam(signer, h_k1, "Secp256k1Cip49", d_f2, Rfc6979Retry(16), FlipSecretDWithStoredQ, None, mv=Some(mv)) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 2 (FlipSecretDWithStoredQ secp256k1) must be caught")
  }
  match wb_sign_digest_with_fault_and_seam(signer, h_p256, "P256FipsCustody", d_f2, FipsFailClosed, FlipSecretDWithStoredQ, None, mv=Some(mv)) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 2 (FlipSecretDWithStoredQ P-256) must be caught")
  }

  // Fault 3 (buggy negative control): FlipSecretDBuggyRecomputeQ releases a bad sig that FAILS against true stored Q!
  let bad_k1 = wb_sign_digest_with_fault_and_seam(
    signer,
    h_k1,
    "Secp256k1Cip49",
    d_f3,
    Rfc6979Retry(16),
    FlipSecretDBuggyRecomputeQ,
    None,
    mv=Some(mv),
  ).unwrap()
  match verify_secp256k1_cip49(stored_q_k1.to_sec1_compressed(), d_f3.to_bytes(), bad_k1.p1363_bytes) {
    InvalidSignature(_) => ()
    _ => abort("Buggy recompute-Q sig must NOT verify against authentic stored Q")
  }
  let bad_p256 = wb_sign_digest_with_fault_and_seam(
    signer,
    h_p256,
    "P256FipsCustody",
    d_f3,
    FipsFailClosed,
    FlipSecretDBuggyRecomputeQ,
    None,
    mv=Some(mv),
  ).unwrap()
  assert_false(
    verify_p256_fips_custody(stored_q_p256.to_sec1_compressed(), d_f3.to_bytes(), bad_p256.der_bytes).is_valid(),
  )

  // Fault 4 (Assumption A5 scope control): ForceConstantNonceK releases a valid sig against stored Q (wbtest-only helper!)
  let constk_k1 = wb_sign_digest_with_fault_and_seam(
    signer,
    h_k1,
    "Secp256k1Cip49",
    d_f4,
    Rfc6979Retry(16),
    ForceConstantNonceK,
    None,
    mv=Some(mv),
  ).unwrap()
  assert_eq(
    verify_secp256k1_cip49(stored_q_k1.to_sec1_compressed(), d_f4.to_bytes(), constk_k1.p1363_bytes),
    Valid,
  )
  let constk_p256 = wb_sign_digest_with_fault_and_seam(
    signer,
    h_p256,
    "P256FipsCustody",
    d_f4,
    FipsFailClosed,
    ForceConstantNonceK,
    None,
    mv=Some(mv),
  ).unwrap()
  assert_true(
    verify_p256_fips_custody(stored_q_p256.to_sec1_compressed(), d_f4.to_bytes(), constk_p256.der_bytes).is_valid(),
  )
  // Every single ephemeral k_handle across all 10 sign calls was freed!
  assert_eq(mv.derive_k_count, 10)
  assert_eq(mv.free_count, 10)
  assert_eq(mv.slots.length(), 2)
  assert_eq(signer.close(), Ok(()))
  wb_cleanup_dir(dir_wb1)
  assert_eq(mv.slots.length(), 0)
}

///|
test "P0-3, R1 & R2 (SOL-02, SOL-03, D1-F7, D1-F11): pre-reservation validation, FIPS policy, pre-derivation retry reservation, vault handle import, error-path wipe+free, and revoke free" {
  let d_k1 = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000007",
  )
  let d_k1_rot = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000009",
  )
  let d_p256 = must_hex(
    "000000000000000000000000000000000000000000000000000000000000000b",
  )
  let d_p256_rot = must_hex(
    "000000000000000000000000000000000000000000000000000000000000000d",
  )

  let mv = MockGuardedVault::new()
  let (dir_wb2, signer, auth) = fresh_durable_signer_with_prehash(
    "t2-p03-hardening",
    ascii_bytes("p0-3-hardening-journal-seed-0001"),
    "ops-p03-auth",
    mv.as_vault(),
  )

  // 1. Monotonic key_epoch & alias hijack prevention + vault slot rotation cleanup
  let h_k1_e1 = signer.import_secp256k1_key_with_policy(
    "k1-op",
    "phys-k1-p03",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  assert_eq(
    signer.import_secp256k1_key("k1-op", "phys-k1-p03", 1L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  assert_eq(
    signer.import_secp256k1_key("k1-op", "phys-k1-p03", 0L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    signer.import_secp256k1_key("k1-op", "phys-k1-other", 1L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  let frees_before_rot = mv.free_count
  let h_k1_e2 = signer.import_secp256k1_key_with_policy(
    "k1-op",
    "phys-k1-p03",
    2L,
    d_k1_rot,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  // Old epoch-1 vault handle MUST be freed on epoch rotation
  assert_eq(mv.free_count, frees_before_rot + 1)
  assert_eq(
    signer.import_secp256k1_key("k1-op", "phys-k1-p03", 1L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  let h_p2_e1 = signer.import_p256_key_with_policy(
    "p2-op",
    "phys-p2-p03",
    1L,
    d_p256,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_p2_e2 = signer.import_p256_key_with_policy(
    "p2-op",
    "phys-p2-p03",
    2L,
    d_p256_rot,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  assert_eq(h_k1_e1.key_epoch(), 1L)
  assert_eq(h_p2_e1.key_epoch(), 1L)

  // 1b. Direct import_secp256k1_vault_handle & import_p256_vault_handle (zero MoonBit SecretScalar ever passed!)
  let vh_k1 = mv.as_vault().alloc_secp256k1(
    must_hex("0000000000000000000000000000000000000000000000000000000000000011"),
  ).unwrap()
  let h_vh_k1 = signer.import_secp256k1_vault_handle(
    "vh-k1",
    "phys-vh-k1",
    1L,
    vh_k1,
    EcdsaKeyImportPolicy::standard(),
  ).unwrap()
  let tr_vh = make_test_transcript("selune.ecdsa.direct-vault-handle")
  let _ = signer.sign_transcript(h_vh_k1, "Secp256k1Cip49", tr_vh).unwrap()
  assert_eq(signer.revoke_key(h_vh_k1), Ok(()))

  // 2. D1-F7 & D1-F11: P256FipsCustody strictly binds FipsFailClosed, and invalid retry_limit < 0
  //    is rejected BEFORE step-3 reservation (zero journal entries / digest NOT burned!)
  let cap_k1 = signer.authorize_prehashed_cap(auth, h_k1_e2, "d1-f11-test").unwrap()
  let cap_p2 = signer.authorize_prehashed_cap(auth, h_p2_e2, "d1-f7-test").unwrap()
  let dig_unburned_k1 = @codec.sha256_digest(ascii_bytes("d1-f11-never-burned-k1"))
  let dig_unburned_p2 = @codec.sha256_digest(ascii_bytes("d1-f7-never-burned-p2"))
  let j0 = signer.journal_entry_count()

  assert_eq(
    signer.sign_prehashed(
      h_k1_e2,
      "Secp256k1Cip49",
      dig_unburned_k1,
      cap_k1,
      zero_policy=Some(Rfc6979Retry(-1)),
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(signer.journal_entry_count(), j0)
  let cap_k1_ok = signer.authorize_prehashed_cap(auth, h_k1_e2, "d1-f11-ok").unwrap()
  let _ = signer.sign_prehashed(h_k1_e2, "Secp256k1Cip49", dig_unburned_k1, cap_k1_ok).unwrap()
  assert_eq(signer.journal_entry_count(), j0 + 1)

  let j1 = signer.journal_entry_count()
  assert_eq(
    signer.sign_prehashed(
      h_p2_e2,
      "P256FipsCustody",
      dig_unburned_p2,
      cap_p2,
      zero_policy=Some(Rfc6979Retry(4)),
    ),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_eq(signer.journal_entry_count(), j1)
  let cap_p2_ok = signer.authorize_prehashed_cap(auth, h_p2_e2, "d1-f7-ok").unwrap()
  let _ = signer.sign_prehashed(h_p2_e2, "P256FipsCustody", dig_unburned_p2, cap_p2_ok).unwrap()
  assert_eq(signer.journal_entry_count(), j1 + 1)

  // 2b. SOL-03 error-path cleanup: injected read_u64_le4 failure MUST still wipe scratch & free k_handle!
  let dig_read_err = @codec.sha256_digest(ascii_bytes("sol03-read-error-cleanup"))
  let cap_k1_read_err = signer.authorize_prehashed_cap(auth, h_k1_e2, "sol03-read-err").unwrap()
  let wipes_before_err = mv.wipe_count
  let frees_before_err = mv.free_count
  let live_before_err = mv.slots.length()
  mv.fail_next_read = true
  assert_eq(
    signer.sign_prehashed(h_k1_e2, "Secp256k1Cip49", dig_read_err, cap_k1_read_err),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(mv.wipe_count, wipes_before_err + 2)
  assert_eq(mv.free_count, frees_before_err + 1)
  assert_eq(mv.slots.length(), live_before_err)

  // 3. SOL-02 pre-derivation retry_idx reservation
  let dig_retry = @codec.sha256_digest(ascii_bytes("p03-real-retry-idx-secp"))
  let j_before = signer.journal_entry_count()
  let out_retry = wb_sign_digest_with_fault_and_seam(
    signer,
    h_k1_e2,
    "Secp256k1Cip49",
    dig_retry,
    Rfc6979Retry(4),
    NoFault,
    ForceZeroRAtRetry(0),
    mv=Some(mv),
  ).unwrap()
  assert_eq(out_retry.retry_idx, 1)
  let k1_rot_mat_fp = @codec.bytes_to_hex(
    @field.SecretScalarSecp256k1::from_be_bytes(d_k1_rot)
    .unwrap()
    .key_material_fingerprint(),
  )
  let expected_rkey_0 = build_reservation_key(
    @vocab.EcdsaCurve::Secp256k1,
    k1_rot_mat_fp,
    2L,
    dig_retry,
    0,
  ).canonical_string()
  let expected_rkey_1 = build_reservation_key(
    @vocab.EcdsaCurve::Secp256k1,
    k1_rot_mat_fp,
    2L,
    dig_retry,
    1,
  ).canonical_string()
  assert_eq(out_retry.reservation_key, expected_rkey_1)
  assert_true(signer.reservation_state(expected_rkey_0) is Some(Resolved(_)))
  assert_true(signer.reservation_state(expected_rkey_1) is Some(Resolved(_)))
  assert_eq(signer.journal_entry_count(), j_before + 2)

  // If retry_idx=1 is already Unresolved, retry=1 fails closed BEFORE deriving k_1!
  let dig_retry_fence = @codec.sha256_digest(ascii_bytes("p03-retry-fence-secp"))
  let _ = wb_simulate_crash_before_record(
    signer,
    h_k1_e2,
    "Secp256k1Cip49",
    dig_retry_fence,
    retry_idx=1,
  ).unwrap()
  let dk_before_fence = mv.derive_k_count
  assert_eq(
    wb_sign_digest_with_fault_and_seam(
      signer,
      h_k1_e2,
      "Secp256k1Cip49",
      dig_retry_fence,
      Rfc6979Retry(4),
      NoFault,
      ForceZeroRAtRetry(0),
      mv=Some(mv),
    ),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  // retry=0 ran derive_k (+1), retry=1 was fenced BEFORE calling derive_k!
  assert_eq(mv.derive_k_count, dk_before_fence + 1)

  // Same pre-derivation retry fence on P-256
  let dig_p2_retry = @codec.sha256_digest(ascii_bytes("p03-real-retry-idx-p256"))
  let out_p2_retry = wb_sign_digest_with_fault_and_seam(
    signer,
    h_p2_e2,
    "P256Der",
    dig_p2_retry,
    Rfc6979Retry(4),
    NoFault,
    ForceZeroRAtRetry(0),
    mv=Some(mv),
  ).unwrap()
  assert_eq(out_p2_retry.retry_idx, 1)
  let dig_p2_fence = @codec.sha256_digest(ascii_bytes("p03-retry-fence-p256"))
  let _ = wb_simulate_crash_before_record(
    signer,
    h_p2_e2,
    "P256Der",
    dig_p2_fence,
    retry_idx=1,
  ).unwrap()
  assert_eq(
    wb_sign_digest_with_fault_and_seam(
      signer,
      h_p2_e2,
      "P256Der",
      dig_p2_fence,
      Rfc6979Retry(4),
      NoFault,
      ForceZeroRAtRetry(0),
      mv=Some(mv),
    ),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )

  // 4. SOL-03: duplicate vault_handle aliasing across distinct physical keys fails closed!
  let k1_phys_hex = canonical_physical_key_hex("phys-k1-p03").unwrap()
  let active_k1_vh = match signer.keys.get(k1_phys_hex).unwrap().vault_handle {
    Secp256k1Slot(h) => h
    P256Slot(_) => abort("expected Secp256k1Slot")
  }
  assert_eq(
    signer.import_secp256k1_vault_handle(
      "k1-alias-vh-hijack",
      "phys-k1-vh-hijack",
      1L,
      active_k1_vh,
      EcdsaKeyImportPolicy::standard(),
    ),
    Err(@crypto_types.ProtocolErrorCode::ConflictDetected),
  )

  // 4b. SOL-03: revoke_key calls vault.free_secret(vault_handle) AND deletes record from self.keys!
  assert_true(signer.keys.get(k1_phys_hex) is Some(_))
  let cap_k1_pre_rev = signer.authorize_prehashed_cap(
    auth,
    h_k1_e2,
    "pre-revoke-unconsumed-cap",
  ).unwrap()
  let frees_before_rev1 = mv.free_count
  assert_eq(signer.revoke_key(h_k1_e2), Ok(()))
  assert_eq(mv.free_count, frees_before_rev1 + 1)
  assert_true(signer.keys.get(k1_phys_hex) is None)
  assert_eq(
    signer.stored_public_key(h_k1_e2),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    signer.sign_prehashed(
      h_k1_e2,
      "Secp256k1Cip49",
      @codec.sha256_digest(ascii_bytes("after-revoke")),
      cap_k1_pre_rev,
    ),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    signer.register_alias("k1-alias-revoked", h_k1_e2),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    signer.import_secp256k1_key("k1-op", "phys-k1-p03", 99L, d_k1_rot),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  let frees_before_rev2 = mv.free_count
  assert_eq(signer.revoke_key(h_p2_e2), Ok(()))
  assert_eq(mv.free_count, frees_before_rev2 + 1)
  assert_true(signer.keys.get(canonical_physical_key_hex("phys-p2-p03").unwrap()) is None)
  assert_eq(
    signer.import_p256_key("p2-op", "phys-p2-p03", 99L, d_p256_rot),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(mv.slots.length(), 0)

  // 5. Fail-closed finalize_journal_resolved
  let dig_fc = @codec.sha256_digest(ascii_bytes("p03-fail-closed-journal"))
  let fake_nonce_hex = reservation_nonce_hex("fail-closed-rkey")
  signer.reservations.set(fake_nonce_hex, Pending)
  assert_eq(
    signer.finalize_journal_resolved("k1-op", "ecdsa-req-missing-journal-entry", fake_nonce_hex, dig_fc),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_eq(
    signer.reservation_state("fail-closed-rkey"),
    Some(Unresolved("journal-mark-resolved-failed")),
  )
  assert_eq(signer.close(), Ok(()))
  wb_cleanup_dir(dir_wb2)
}

///|
/// SOL-02 & SOL-03: Real POSIX on-disk `FileJournalSink` durable restart-recovery test with
/// `GuardedSecretVault` across BOTH `secp256k1` AND `P-256`.
test "SOL-02 & SOL-03: durable FileJournalSink + GuardedSecretVault restart recovery across secp256k1 and P-256" {
  let seed = ascii_bytes("durable-file-sink-restart-seed-1")
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_k1_rev = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000017",
  )
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let d_p2_rev = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000019",
  )

  // Weak vault rejected immediately by new_durable before touching disk
  let weak_mv = MockGuardedVault::new(flags=VAULT_REQUIRED_POLICY_FLAGS ^ VAULT_FLAG_MLOCK)
  assert_true(
    EcdsaCustodySigner::new_durable(
      "/tmp/selune-ecdsa-weak-vault-unused",
      seed,
      vault=weak_mv.as_vault(),
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  let mv1 = MockGuardedVault::new()
  let (dir, s1, auth1) = fresh_durable_signer_with_prehash(
    "selune-ecdsa-durable-r2",
    seed,
    "ops-durable-1",
    mv1.as_vault(),
  )

  let _ = s1.import_secp256k1_key("k1-live", "phys-dur-k1", 1L, d_k1).unwrap()
  let h_k1 = s1.import_secp256k1_key_with_policy(
    "k1-live",
    "phys-dur-k1",
    2L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let _ = s1.import_p256_key("p2-live", "phys-dur-p2", 1L, d_p2).unwrap()
  let h_p2 = s1.import_p256_key_with_policy(
    "p2-live",
    "phys-dur-p2",
    2L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_k1_rev = s1.import_secp256k1_key("k1-rev", "phys-dur-k1-rev", 1L, d_k1_rev).unwrap()
  let h_p2_rev = s1.import_p256_key("p2-rev", "phys-dur-p2-rev", 1L, d_p2_rev).unwrap()
  assert_eq(s1.revoke_key(h_k1_rev), Ok(()))
  assert_eq(s1.revoke_key(h_p2_rev), Ok(()))

  let cap1_k1 = s1.authorize_prehashed_cap(auth1, h_k1, "dur-k1").unwrap()
  let cap1_p2 = s1.authorize_prehashed_cap(auth1, h_p2, "dur-p2").unwrap()
  let dig_resolved_k1 = @codec.sha256_digest(ascii_bytes("durable-resolved-k1"))
  let dig_resolved_p2 = @codec.sha256_digest(ascii_bytes("durable-resolved-p2"))
  let dig_pending_k1 = @codec.sha256_digest(ascii_bytes("durable-pending-crash-k1"))
  let dig_pending_p2 = @codec.sha256_digest(ascii_bytes("durable-pending-crash-p2"))
  let dig_fresh_k1 = @codec.sha256_digest(ascii_bytes("durable-post-restart-fresh-k1"))
  let dig_fresh_p2 = @codec.sha256_digest(ascii_bytes("durable-post-restart-fresh-p2"))

  let _ = s1.sign_prehashed(h_k1, "Secp256k1Cip49", dig_resolved_k1, cap1_k1).unwrap()
  let _ = s1.sign_prehashed(h_p2, "P256FipsCustody", dig_resolved_p2, cap1_p2).unwrap()
  let pend_rkey_k1 = wb_simulate_crash_pending_on_disk(s1, h_k1, "Secp256k1Cip49", dig_pending_k1).unwrap()
  let pend_rkey_p2 = wb_simulate_crash_pending_on_disk(s1, h_p2, "P256FipsCustody", dig_pending_p2).unwrap()

  // Close Process 1 (frees live vault slots + releases flock)
  assert_eq(s1.close(), Ok(()))
  assert_eq(mv1.slots.length(), 0)

  // Weak vault rejected on recover_from_journal too
  assert_true(
    EcdsaCustodySigner::recover_from_journal(dir, seed, vault=weak_mv.as_vault())
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // Process 2: recover from durable journal on disk with fresh guarded vault!
  let mv2 = MockGuardedVault::new()
  let (s2, auth2) = EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
    dir,
    seed,
    "ops-durable-2",
    vault=mv2.as_vault(),
  ).unwrap()

  assert_true(s2.reservation_state(pend_rkey_k1) is Some(Unresolved(_)))
  assert_true(s2.reservation_state(pend_rkey_p2) is Some(Unresolved(_)))

  assert_eq(
    s2.import_secp256k1_key("k1-live", "phys-dur-k1", 1L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  assert_eq(
    s2.import_secp256k1_key("k1-live", "phys-dur-k1", 2L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  assert_eq(
    s2.import_p256_key("p2-live", "phys-dur-p2", 2L, d_p2),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  assert_eq(
    s2.reload_recovered_secp256k1_key("k1-rev", "phys-dur-k1-rev", 1L, d_k1_rev),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s2.import_secp256k1_key("k1-rev", "phys-dur-k1-rev", 99L, d_k1_rev),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s2.reload_recovered_p256_key("p2-rev", "phys-dur-p2-rev", 1L, d_p2_rev),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s2.import_p256_key("p2-rev", "phys-dur-p2-rev", 99L, d_p2_rev),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )

  assert_eq(
    s2.reload_recovered_secp256k1_key("k1-live", "phys-dur-k1", 1L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle),
  )
  // Finding #5 negative check: substituting a DIFFERENT secret (`5UL` instead of `d_k1`) on reload MUST FAIL CLOSED!
  let vh2_wrong = mv2.as_vault().alloc_secp256k1(
    @core.U256::from_u64(5UL).to_be_bytes(),
  ).unwrap()
  assert_eq(
    s2.reload_recovered_secp256k1_vault_handle(
      "k1-live",
      "phys-dur-k1",
      2L,
      vh2_wrong,
      policy=EcdsaKeyImportPolicy::with_prehashed(),
    ),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  let _ = mv2.as_vault().free_secp256k1(vh2_wrong)

  // Reload k1-live directly via pre-allocated guarded vault_handle with authentic `d_k1` material!
  let vh2_k1 = mv2.as_vault().alloc_secp256k1(d_k1).unwrap()
  let h2_k1 = s2.reload_recovered_secp256k1_vault_handle(
    "k1-live",
    "phys-dur-k1",
    2L,
    vh2_k1,
    policy=EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  // Attempting to reuse vh2_k1 on another secp256k1 key must fail closed with ConflictDetected
  // (cross-curve reuse on P-256 is now rejected at COMPILE TIME by D6 typed VaultHandle*!).
  assert_eq(
    s2.import_secp256k1_vault_handle(
      "k1-dup-slot",
      "phys-dur-k1-dup",
      1L,
      vh2_k1,
      EcdsaKeyImportPolicy::standard(),
    ),
    Err(@crypto_types.ProtocolErrorCode::ConflictDetected),
  )
  let h2_p2 = s2.reload_recovered_p256_key(
    "p2-live",
    "phys-dur-p2",
    2L,
    d_p2,
    policy=EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap2_k1 = s2.authorize_prehashed_cap(auth2, h2_k1, "dur-k1-post-restart").unwrap()
  let cap2_p2 = s2.authorize_prehashed_cap(auth2, h2_p2, "dur-p2-post-restart").unwrap()

  assert_eq(
    s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig_pending_k1, cap2_k1),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  assert_eq(
    s2.sign_prehashed(h2_p2, "P256FipsCustody", dig_pending_p2, cap2_p2),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  let cap2_k1_res = s2.authorize_prehashed_cap(auth2, h2_k1, "dur-k1-resolved-check").unwrap()
  let cap2_p2_res = s2.authorize_prehashed_cap(auth2, h2_p2, "dur-p2-resolved-check").unwrap()
  assert_eq(
    s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig_resolved_k1, cap2_k1_res),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    s2.sign_prehashed(h2_p2, "P256FipsCustody", dig_resolved_p2, cap2_p2_res),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  let cap2_k1_fresh = s2.authorize_prehashed_cap(auth2, h2_k1, "dur-k1-fresh").unwrap()
  let cap2_p2_fresh = s2.authorize_prehashed_cap(auth2, h2_p2, "dur-p2-fresh").unwrap()
  let _ = s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig_fresh_k1, cap2_k1_fresh).unwrap()
  let _ = s2.sign_prehashed(h2_p2, "P256FipsCustody", dig_fresh_p2, cap2_p2_fresh).unwrap()
  assert_eq(mv2.derive_k_count, 2)
  assert_eq(mv2.free_count, 3) // 1 rejected wrong-secret reload handle + 2 ephemeral k handles

  assert_eq(s2.close(), Ok(()))
  wb_cleanup_dir(dir)
  assert_eq(mv2.slots.length(), 0)
}

///|
/// SOL-02 / D1-F2 / F-01: Real POSIX `FileJournalSink` persistence-failure injection
/// (closed sink -> `sink_failure("file_journal_sink_closed")`) proves fail-closed
/// rollback, zero vault leaks, and pre-release withholding without forging any custom
/// `DurableJournalSink` (trait is sealed in `crypto_custody`).
test "SOL-02 & D1-F2: real POSIX FileJournalSink failure injection fails closed before release" {
  let seed = ascii_bytes("failing-sink-test-seed-000000001")
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )

  // 1. Failing POSIX sink on key import rolls back journal, frees newly allocated vault slot, & does NOT register key
  let dir1 = "/tmp/selune-v030-custody-ecdsa-wb-fail-1"
  wb_cleanup_dir(dir1)
  let mv1 = MockGuardedVault::new()
  let fsink1 = try! @custody.FileJournalSink::open(dir1)
  let s1 = EcdsaCustodySigner::with_journal_sink(
    @crypto_types.TargetArch::Native,
    seed,
    fsink1,
    vault=mv1.as_vault(),
  ).unwrap()
  fsink1.close()
  assert_true(
    s1.import_secp256k1_key("k-fail", "phys-k-fail", 1L, d_k1) is Err(_),
  )
  assert_true(s1.aliases.get("k-fail") is None)
  assert_eq(mv1.slots.length(), 0)
  assert_eq(s1.close(), Ok(()))
  wb_cleanup_dir(dir1)

  // 2. Failing POSIX sink on Pending flush (BEFORE vault.derive_k_rfc6979!) fences reservation Unresolved & fails closed
  let dir2 = "/tmp/selune-v030-custody-ecdsa-wb-fail-2"
  wb_cleanup_dir(dir2)
  let mv2 = MockGuardedVault::new()
  let fsink2 = try! @custody.FileJournalSink::open(dir2)
  let (s2, auth2) = EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed,
    fsink2,
    "ops-fail-sink-2",
    vault=mv2.as_vault(),
  ).unwrap()
  let h2 = s2.import_secp256k1_key_with_policy(
    "k-live",
    "phys-k-live",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap2 = s2.authorize_prehashed_cap(auth2, h2, "fail-sink-check").unwrap()
  let dig_fail_pend = @codec.sha256_digest(ascii_bytes("sink-fail-pending"))
  fsink2.close()
  assert_true(
    s2.sign_prehashed(h2, "Secp256k1Cip49", dig_fail_pend, cap2) is Err(_),
  )
  assert_eq(mv2.derive_k_count, 0)
  let rkey_pend = build_reservation_key(
    @vocab.EcdsaCurve::Secp256k1,
    @codec.bytes_to_hex(
      @field.SecretScalarSecp256k1::from_be_bytes(d_k1)
      .unwrap()
      .key_material_fingerprint(),
    ),
    1L,
    dig_fail_pend,
    0,
  ).canonical_string()
  assert_eq(
    s2.reservation_state(rkey_pend),
    Some(Unresolved("journal-pending-flush-failed")),
  )
  assert_eq(s2.close(), Ok(()))
  wb_cleanup_dir(dir2)
  assert_eq(mv2.slots.length(), 0)

  // 3. Failing POSIX sink on mark_resolved (BEFORE signature release!) WITHHOLDS signature & fences Unresolved
  let dir3 = "/tmp/selune-v030-custody-ecdsa-wb-fail-3"
  wb_cleanup_dir(dir3)
  let mv3 = MockGuardedVault::new()
  let fsink3 = try! @custody.FileJournalSink::open(dir3)
  let (s3, _auth3) = EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
    @crypto_types.TargetArch::Native,
    seed,
    fsink3,
    "ops-fail-sink-3",
    vault=mv3.as_vault(),
  ).unwrap()
  let h3 = s3.import_secp256k1_key_with_policy(
    "k-live",
    "phys-k-live",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let dig_ok = @codec.sha256_digest(ascii_bytes("sink-ok-for-resolve-fail"))
  let rkey_res = wb_simulate_crash_pending_on_disk(s3, h3, "Secp256k1Cip49", dig_ok).unwrap()
  let nonce_hex_res = reservation_nonce_hex(rkey_res)
  let req_id_res = s3.req_id_by_nonce.get(nonce_hex_res).unwrap()
  fsink3.close()
  assert_true(
    s3.finalize_journal_resolved("k-live", req_id_res, nonce_hex_res, dig_ok) is Err(_),
  )
  assert_eq(
    s3.reservation_state(rkey_res),
    Some(Unresolved("journal-resolve-flush-failed")),
  )
  // Witness B3 (10 M13): finalize_signed_release MUST fail closed when finalize_journal_resolved fails!
  assert_true(
    s3.finalize_signed_release(
      "k-live",
      @vocab.EcdsaCurve::Secp256k1,
      "Secp256k1Cip49",
      Bytes::make(32, b'\x01'),
      Bytes::make(32, b'\x01'),
      0,
      false,
      StrictLowS,
      req_id_res,
      rkey_res,
      nonce_hex_res,
    )
      is Err(_),
  )
  assert_eq(s3.close(), Ok(()))
  wb_cleanup_dir(dir3)
  assert_eq(mv3.slots.length(), 0)
}

///|
/// F-01 & F-02 native whitebox proof:
/// - `GuardedSecretVault::open_native_strict()` exercises live C11 `mbcrypto` guarded
///   mmap + mlock + MADV_DONTFORK + MADV_DONTDUMP + explicit_bzero arena + RFC 6979 DRBG
///   (`ffi_ecdsa_vault_active_count`, `read_count`, `wipe_count` all strictly verified, 0 leaks).
/// - `MemoryJournalSink` fails closed with `ForbiddenCapability` on ALL 4 public sink constructors
///   AND inside `flush_sink_required`.
test "F-01 & F-02 native whitebox: real C11 mbcrypto open_native_strict end-to-end counters and MemoryJournalSink rejection" {
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  assert_true(vault.has_strict_policy())
  assert_eq(
    ffi_ecdsa_vault_policy_flags() & VAULT_REQUIRED_POLICY_FLAGS,
    VAULT_REQUIRED_POLICY_FLAGS,
  )

  let seed = ascii_bytes("f01-f02-real-native-vault-seed01")
  let mem = @custody.MemoryJournalSink::new()
  assert_false(mem.is_persistent_storage())
  assert_true(
    EcdsaCustodySigner::with_journal_sink(
      @crypto_types.TargetArch::Native,
      seed,
      mem,
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed,
      mem,
      "wb-mem-auth",
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::recover_from_sink(
      @crypto_types.TargetArch::Native,
      seed,
      mem,
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    EcdsaCustodySigner::recover_from_sink_with_prehash_authority(
      @crypto_types.TargetArch::Native,
      seed,
      mem,
      "wb-mem-auth",
      vault~,
    )
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  let active_before = ffi_ecdsa_vault_active_count()
  let reads_before = ffi_ecdsa_vault_read_count()
  let wipes_before = ffi_ecdsa_vault_wipe_count()

  let (dir, signer, auth) = fresh_durable_signer_with_prehash(
    "f02-live-mbcrypto",
    seed,
    "ops-f02-live",
    vault,
  )
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  let h_k1 = signer.import_secp256k1_key_with_policy(
    "live-k1",
    "phys-live-k1",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_p2 = signer.import_p256_key_with_policy(
    "live-p2",
    "phys-live-p2",
    1L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  assert_eq(ffi_ecdsa_vault_active_count(), active_before + 2U)

  let cap_k1 = signer.authorize_prehashed_cap(auth, h_k1, "f02-k1").unwrap()
  let cap_p2 = signer.authorize_prehashed_cap(auth, h_p2, "f02-p2").unwrap()
  let dig_k1 = @codec.sha256_digest(ascii_bytes("f02-live-k1-msg"))
  let dig_p2 = @codec.sha256_digest(ascii_bytes("f02-live-p2-msg"))
  let sig_k1 = signer.sign_prehashed(h_k1, "Secp256k1Cip49", dig_k1, cap_k1).unwrap()
  let sig_p2 = signer.sign_prehashed(h_p2, "P256FipsCustody", dig_p2, cap_p2).unwrap()
  let pk_k1 = match signer.stored_public_key(h_k1).unwrap() {
    Secp256k1(pt) => pt.to_sec1_compressed()
    _ => abort("expected secp256k1 pubkey")
  }
  let pk_p2 = match signer.stored_public_key(h_p2).unwrap() {
    P256(pt) => pt.to_sec1_compressed()
    _ => abort("expected p256 pubkey")
  }
  assert_true(
    verify_secp256k1_cip49(pk_k1, dig_k1.to_bytes(), sig_k1.p1363_bytes) is Valid,
  )
  assert_true(
    verify_p256_fips_custody(pk_p2, dig_p2.to_bytes(), sig_p2.der_bytes).is_valid(),
  )
  assert_true(ffi_ecdsa_vault_read_count() > reads_before)
  assert_true(ffi_ecdsa_vault_wipe_count() > wipes_before)
  // Ephemeral k handles freed immediately after signing; only the 2 long-lived keys remain
  assert_eq(ffi_ecdsa_vault_active_count(), active_before + 2U)

  assert_eq(signer.close(), Ok(()))
  wb_cleanup_dir(dir)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// Bone 4b + Bone 5b native whitebox gate:
/// - `GuardedVaultNonceLease` binds its 6-tuple reservation key, allows exactly one read,
///   and fails closed with `NonceAlreadyConsumed` on any second read (including through an alias!)
///   or `BoundaryMismatch` on wrong reservation key.
/// - Driving two signer aliases AND a registered key alias through the same reservation across
///   both curves (`secp256k1`, `P-256`) and both authorization modes (`transcript`, `prehashed`)
///   performs exactly ONE `derive_k` and releases at most ONE signature; duplicate alias fails
///   closed with `NonceAlreadyReserved` and ZERO extra derivations.
/// - `P256FipsCustody` preserves `AllowHighS` raw `s` with truthful `was_high_s == true` on a
///   high-S RFC 6979 vector, while `Secp256k1Cip49` enforces `StrictLowS` with truthful `was_high_s`.
test "bone4b_bone5b_vault_nonce_lease_alias_custody_and_high_s_policy_native" {
  let mv = MockGuardedVault::new()
  let vault = mv.as_vault()

  // 1. GuardedVaultNonceLease single-use + alias + reservation-key binding
  let h_tmp = (vault.alloc_secret)(
    @vocab.EcdsaCurve::Secp256k1,
    @core.U256::from_u64(77UL).to_be_bytes(),
  ).unwrap()
  let rkey = "secp256k1|Secp256k1Cip49|phys-lease|1|abcd|0"
  let vlease = WbGuardedVaultNonceLease::issue(mv, h_tmp, rkey)
  let vlease_alias = vlease
  let limbs = FixedArray::make(4, 0UL)
  assert_eq(
    vlease.read_once_into("wrong-reservation-key", limbs),
    Err(DerivationFailed(@crypto_types.ProtocolErrorCode::BoundaryMismatch)),
  )
  assert_eq(vlease.read_once_into(rkey, limbs), Ok(()))
  assert_eq(limbs[0], 77UL)
  // Second read via alias MUST fail closed with NonceAlreadyConsumed
  assert_eq(
    vlease_alias.read_once_into(rkey, limbs),
    Err(NonceAlreadyConsumed),
  )
  assert_eq(vlease.release(), Ok(()))
  assert_eq(vlease_alias.release(), Ok(()))

  // 2. Signer alias + key alias single-derivation & single-release enforcement on BOTH curves & modes
  let seed = must_hex(
    "7172737475767778797a7b7c7d7e7f808182838485868788898a8b8c8d8e8f90",
  )
  let (dir_b5b, signer, auth) = fresh_durable_signer_with_prehash(
    "bone5b-alias",
    seed,
    "bone5b-alias-auth",
    vault,
  )
  let signer_alias = signer

  // Pick a known high-S secp256k1 vector and a known high-S P-256 vector from the frozen tri-oracle suite
  let k1_vecs = frozen_secp256k1_vectors()
  let mut k1_high_vec = k1_vecs[0]
  let mut found_k1_high = false
  for v in k1_vecs {
    if v.was_high_s {
      k1_high_vec = v
      found_k1_high = true
      break
    }
  }
  assert_true(found_k1_high)
  let p2_vecs = frozen_p256_vectors()
  let mut p2_high_vec = p2_vecs[0]
  let mut found_p2_high = false
  for v in p2_vecs {
    if v.was_high_s {
      p2_high_vec = v
      found_p2_high = true
      break
    }
  }
  assert_true(found_p2_high)

  let d_k1 = must_hex(k1_high_vec.priv_hex)
  let d_p2 = must_hex(p2_high_vec.priv_hex)
  let h_k1 = signer
    .import_secp256k1_key_with_policy(
      "k1-primary",
      "phys-b5b-k1",
      1L,
      d_k1,
      EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  let h_k1_alias = signer.register_alias("k1-alias", h_k1).unwrap()
  let h_p2 = signer
    .import_p256_key_with_policy(
      "p2-primary",
      "phys-b5b-p2",
      1L,
      d_p2,
      EcdsaKeyImportPolicy::with_prehashed(),
    )
    .unwrap()
  let h_p2_alias = signer.register_alias("p2-alias", h_p2).unwrap()

  // (a) Prehashed mode on secp256k1 high-S vector under StrictLowS (Cip49Secp256k1)
  let cap_k1 = signer.authorize_prehashed_cap(auth, h_k1, "b5b-k1").unwrap()
  let cap_k1_alias = signer
    .authorize_prehashed_cap(auth, h_k1_alias, "b5b-k1-alias")
    .unwrap()
  let dig_k1 = must_digest(k1_high_vec.sha256_hex)
  let dk0 = mv.derive_k_count
  let out_k1 = signer
    .sign_prehashed_typed(h_k1, Cip49Secp256k1, dig_k1, cap_k1)
    .unwrap()
  assert_eq(mv.derive_k_count, dk0 + 1)
  assert_true(out_k1.was_high_s())
  assert_true(out_k1.is_low_s_enforced())
  assert_eq(@codec.bytes_to_hex(out_k1.s_bytes()), k1_high_vec.s_low_hex)
  // Duplicate attempt through signer_alias + key alias MUST fail closed with ZERO extra derive_k!
  assert_eq(
    signer_alias.sign_prehashed_typed(
      h_k1_alias,
      Cip49Secp256k1,
      dig_k1,
      cap_k1_alias,
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv.derive_k_count, dk0 + 1)

  // (b) Prehashed mode on P-256 high-S vector under AllowHighS (FipsCustodyP256)
  let cap_p2 = signer.authorize_prehashed_cap(auth, h_p2, "b5b-p2").unwrap()
  let cap_p2_alias = signer
    .authorize_prehashed_cap(auth, h_p2_alias, "b5b-p2-alias")
    .unwrap()
  let dig_p2 = must_digest(p2_high_vec.sha256_hex)
  let dk1 = mv.derive_k_count
  let out_p2 = signer
    .sign_prehashed_typed(h_p2, FipsCustodyP256, dig_p2, cap_p2)
    .unwrap()
  assert_eq(mv.derive_k_count, dk1 + 1)
  assert_true(out_p2.was_high_s())
  assert_false(out_p2.is_low_s_enforced())
  assert_eq(out_p2.low_s_policy(), AllowHighS)
  // P256FipsCustody preserves raw RFC 6979 high-S with truthful was_high_s == true
  assert_eq(@codec.bytes_to_hex(out_p2.s_bytes()), p2_high_vec.s_rfc6979_hex)
  assert_eq(
    signer_alias.sign_prehashed_typed(
      h_p2_alias,
      FipsCustodyP256,
      dig_p2,
      cap_p2_alias,
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv.derive_k_count, dk1 + 1)

  // (c) Transcript mode alias dedup on BOTH curves
  let tr_k1 = make_test_transcript("selune.ecdsa.b5b.alias.k1")
  let tr_k1_dup = make_test_transcript("selune.ecdsa.b5b.alias.k1")
  let dk2 = mv.derive_k_count
  let _ = signer
    .sign_transcript_typed(h_k1, BitcoinDerSecp256k1, tr_k1)
    .unwrap()
  assert_eq(mv.derive_k_count, dk2 + 1)
  assert_eq(
    signer_alias.sign_transcript_typed(h_k1_alias, BitcoinDerSecp256k1, tr_k1_dup),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv.derive_k_count, dk2 + 1)

  let tr_p2 = make_test_transcript("selune.ecdsa.b5b.alias.p2")
  let tr_p2_dup = make_test_transcript("selune.ecdsa.b5b.alias.p2")
  let dk3 = mv.derive_k_count
  let _ = signer.sign_transcript_typed(h_p2, DerP256, tr_p2).unwrap()
  assert_eq(mv.derive_k_count, dk3 + 1)
  assert_eq(
    signer_alias.sign_transcript_typed(h_p2_alias, DerP256, tr_p2_dup),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv.derive_k_count, dk3 + 1)

  assert_eq(signer.close(), Ok(()))
  wb_cleanup_dir(dir_b5b)
}

///|
/// Finding #2 regression: revocation is permanently bound to cryptographic key material
/// (`SHA-256("silverfire.key_material_fp.v1" || 32-byte secret)`), NOT caller-chosen labels.
/// Proves cross-label AND cross-curve re-import of revoked material fails closed with `RevokedKey`
/// BOTH before and after durable restart recovery (with zero vault slot leaks), and simultaneous
/// cross-curve / cross-label reuse of active material fails closed.
test "Finding #2 regression: key-material revocation blocks cross-label and cross-curve re-import across restarts" {
  let seed = ascii_bytes("finding2-key-material-rev-seed01")
  let raw_d1_hex = "112233445566778899aabbccddeeff00112233445566778899aabbccddeeff01"
  let raw_d2_hex = "2233445566778899aabbccddeeff00112233445566778899aabbccddeeff0022"
  let raw_d3_hex = "33445566778899aabbccddeeff00112233445566778899aabbccddeeff001133"
  let d1_k1 = must_hex(raw_d1_hex)
  let d1_p2 = must_hex(raw_d1_hex)
  let d2_p2 = must_hex(raw_d2_hex)
  let d2_k1 = must_hex(raw_d2_hex)
  let d3_k1 = must_hex(raw_d3_hex)
  let d3_p2 = must_hex(raw_d3_hex)

  // Same 32-byte secret produces identical key_material_fingerprint across curves
  assert_eq(
    @field.SecretScalarSecp256k1::from_be_bytes(d1_k1)
    .unwrap()
    .key_material_fingerprint(),
    @field.SecretScalarP256::from_be_bytes(d1_p2)
    .unwrap()
    .key_material_fingerprint(),
  )
  assert_eq(
    @field.SecretScalarSecp256k1::from_be_bytes(d2_k1)
    .unwrap()
    .key_material_fingerprint(),
    @field.SecretScalarP256::from_be_bytes(d2_p2)
    .unwrap()
    .key_material_fingerprint(),
  )

  let mv1 = MockGuardedVault::new()
  let (dir, s1, _auth1) = fresh_durable_signer_with_prehash(
    "f2-material-rev",
    seed,
    "ops-f2-1",
    mv1.as_vault(),
  )

  // 1. Import d1 on secp256k1 under label A, d2 on P-256 under label P, and active d3 on secp256k1
  let h_a = s1.import_secp256k1_key("key-a", "phys-label-A", 1L, d1_k1).unwrap()
  let h_p = s1.import_p256_key("key-p", "phys-label-P", 1L, d2_p2).unwrap()
  let _h_live = s1.import_secp256k1_key("key-live", "phys-label-live", 1L, d3_k1).unwrap()

  // Active d3 CANNOT be simultaneously imported on the opposite curve or under a second label!
  // V032-H-017: Rejected imports allocate directly into guarded vault and immediately wipe/free on rejection (0 leaked slots).
  let live_before = mv1.slots.length()
  assert_eq(
    s1.import_p256_key("key-live-p2", "phys-label-live-p2", 1L, d3_p2),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_eq(
    s1.import_secp256k1_key("key-live-dup", "phys-label-live-2", 1L, d3_k1),
    Err(@crypto_types.ProtocolErrorCode::ConflictDetected),
  )
  assert_eq(mv1.slots.length(), live_before)
  assert_eq(mv1.alloc_count - mv1.free_count, live_before)

  // 2. Revoke d1 (secp256k1, label A) and d2 (P-256, label P)
  assert_eq(s1.revoke_key(h_a), Ok(()))
  assert_eq(s1.revoke_key(h_p), Ok(()))

  // 3. Same-session re-import of revoked d1 under NEW label B (secp256k1) -> RevokedKey!
  assert_eq(
    s1.import_secp256k1_key("key-b", "phys-label-B", 1L, d1_k1),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  // 4. Same-session re-import of revoked d1 on OPPOSITE curve (P-256, label C) -> RevokedKey!
  assert_eq(
    s1.import_p256_key("key-c", "phys-label-C", 1L, d1_p2),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  // 5. Direct vault-handle re-import of revoked d1 under NEW label D (secp256k1 & P-256) -> RevokedKey!
  let vh_rev_k1 = mv1.as_vault().alloc_secp256k1(must_hex(raw_d1_hex)).unwrap()
  let vh_rev_p2 = mv1.as_vault().alloc_p256(must_hex(raw_d1_hex)).unwrap()
  assert_eq(
    s1.import_secp256k1_vault_handle(
      "key-d",
      "phys-label-D",
      1L,
      vh_rev_k1,
      EcdsaKeyImportPolicy::standard(),
    ),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s1.import_p256_vault_handle(
      "key-e",
      "phys-label-E",
      1L,
      vh_rev_p2,
      EcdsaKeyImportPolicy::standard(),
    ),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  let _ = mv1.as_vault().free_secp256k1(vh_rev_k1)
  let _ = mv1.as_vault().free_p256(vh_rev_p2)
  // 6. Symmetric P-256 -> secp256k1 cross-curve & cross-label re-import of revoked d2 -> RevokedKey!
  assert_eq(
    s1.import_p256_key("key-p2-new", "phys-label-P2", 1L, d2_p2),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s1.import_secp256k1_key("key-p2-as-k1", "phys-label-P2-k1", 1L, d2_k1),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(s1.close(), Ok(()))
  assert_eq(mv1.slots.length(), 0)

  // 7. After durable restart recovery: revoked d1 and d2 STILL fail closed across ALL labels & curves!
  let mv2 = MockGuardedVault::new()
  let s2 = EcdsaCustodySigner::recover_from_journal(dir, seed, vault=mv2.as_vault()).unwrap()
  assert_eq(
    s2.import_secp256k1_key("post-restart-b", "phys-post-B", 1L, d1_k1),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s2.import_p256_key("post-restart-c", "phys-post-C", 1L, d1_p2),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s2.import_p256_key("post-restart-p", "phys-post-P", 1L, d2_p2),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s2.import_secp256k1_key("post-restart-p-k1", "phys-post-P-k1", 1L, d2_k1),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  // And active d3 STILL cannot be re-imported on P-256 after restart!
  assert_eq(
    s2.import_p256_key("post-restart-d3-p2", "phys-post-d3-p2", 1L, d3_p2),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_eq(mv2.slots.length(), 0)
  assert_eq(s2.close(), Ok(()))
  wb_cleanup_dir(dir)
}

///|
/// Finding #5 regression: durable persistence of `curve`, compressed SEC1 `public_key`,
/// and `allow_prehashed` policy across restart recovery.
/// Proves every reload-tampering attempt fails closed:
/// 1. Curve swap (`secp256k1` -> `P-256` and `P-256` -> `secp256k1`) -> `BoundaryMismatch`
/// 2. Secret / public-key substitution (same curve, different secret) -> `BoundaryMismatch`
/// 3. Prehash policy escalation (`allow_prehashed=false -> true`) -> `ForbiddenCapability`
/// 4. Reserved internal metadata `key_id` spoofing (`__ecdsa_meta_*`) -> `InvalidEncoding`
/// 5. Authentic reload succeeds with exact persisted curve, pubkey, and policy!
test "Finding #5 regression: reload tampering (curve swap, secret substitution, prehash escalation, meta spoof) fails closed" {
  let seed = ascii_bytes("finding5-reload-tamper-seed-0001")
  let d_k1_std_hex = "4142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f61"
  let d_k1_wrong_hex = "4142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f62"
  let d_p2_std_hex = "6162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f81"
  let d_p2_wrong_hex = "6162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f82"

  let d_k1_std = must_hex(d_k1_std_hex)
  let d_k1_as_p2 = must_hex(d_k1_std_hex)
  let d_k1_wrong = must_hex(d_k1_wrong_hex)
  let d_p2_std = must_hex(d_p2_std_hex)
  let d_p2_as_k1 = must_hex(d_p2_std_hex)
  let d_p2_wrong = must_hex(d_p2_wrong_hex)

  let mv1 = MockGuardedVault::new()
  let (dir, s1, _auth1) = fresh_durable_signer_with_prehash(
    "f5-reload-tamper",
    seed,
    "ops-f5-1",
    mv1.as_vault(),
  )

  // Spoofed internal metadata key_id MUST be rejected on import
  assert_eq(
    s1.import_secp256k1_key("__ecdsa_meta_slot_v1:spoof", "phys-spoof", 1L, d_k1_std),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  // Import standard (allow_prehashed = false) keys on BOTH curves
  let h1_k1 = s1.import_secp256k1_key("k1-std", "phys-f5-k1", 1L, d_k1_std).unwrap()
  let h1_p2 = s1.import_p256_key("p2-std", "phys-f5-p2", 1L, d_p2_std).unwrap()
  let orig_q_k1 = s1.stored_public_key(h1_k1).unwrap()
  let orig_q_p2 = s1.stored_public_key(h1_p2).unwrap()
  assert_eq(s1.close(), Ok(()))

  // Restart and attempt every tampering vector
  let mv2 = MockGuardedVault::new()
  let (s2, auth2) = EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
    dir,
    seed,
    "ops-f5-2",
    vault=mv2.as_vault(),
  ).unwrap()

  // (a) Curve swap on reload -> BoundaryMismatch
  assert_eq(
    s2.reload_recovered_p256_key("k1-std", "phys-f5-k1", 1L, d_k1_as_p2),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_eq(
    s2.reload_recovered_secp256k1_key("p2-std", "phys-f5-p2", 1L, d_p2_as_k1),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )

  // (b) Secret / public-key substitution on reload (same curve!) -> BoundaryMismatch
  assert_eq(
    s2.reload_recovered_secp256k1_key("k1-std", "phys-f5-k1", 1L, d_k1_wrong),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_eq(
    s2.reload_recovered_p256_key("p2-std", "phys-f5-p2", 1L, d_p2_wrong),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  let vh_wrong_p2 = mv2.as_vault().alloc_p256(must_hex(d_p2_wrong_hex)).unwrap()
  assert_eq(
    s2.reload_recovered_p256_vault_handle("p2-std", "phys-f5-p2", 1L, vh_wrong_p2),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  let _ = mv2.as_vault().free_p256(vh_wrong_p2)

  // (c) Policy escalation allow_prehashed = false -> true on reload -> ForbiddenCapability
  assert_eq(
    s2.reload_recovered_secp256k1_key(
      "k1-std",
      "phys-f5-k1",
      1L,
      d_k1_std,
      policy=EcdsaKeyImportPolicy::with_prehashed(),
    ),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    s2.reload_recovered_p256_key(
      "p2-std",
      "phys-f5-p2",
      1L,
      d_p2_std,
      policy=EcdsaKeyImportPolicy::with_prehashed(),
    ),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // Zero leaked vault slots from all rejected reload tampering attempts!
  assert_eq(mv2.slots.length(), 0)

  // (d) Authentic reload (matching curve, secret, pubkey, standard policy) succeeds!
  let h2_k1 = s2.reload_recovered_secp256k1_key("k1-std", "phys-f5-k1", 1L, d_k1_std).unwrap()
  let h2_p2 = s2.reload_recovered_p256_key("p2-std", "phys-f5-p2", 1L, d_p2_std).unwrap()
  assert_eq(s2.stored_public_key(h2_k1), Ok(orig_q_k1))
  assert_eq(s2.stored_public_key(h2_p2), Ok(orig_q_p2))
  // And prehash cap minting STILL fails closed after restart because allow_prehashed remained false!
  assert_true(
    s2.authorize_prehashed_cap(auth2, h2_k1, "must-fail-std-after-restart")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_true(
    s2.authorize_prehashed_cap(auth2, h2_p2, "must-fail-std-after-restart")
      is Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  assert_eq(s2.close(), Ok(()))
  assert_eq(mv2.slots.length(), 0)
  wb_cleanup_dir(dir)
}

///|
/// Finding #16 regression: reservation identity binds `(curve, key_material_fp, key_epoch,
/// digest_mod_n, retry_idx)` independent of profile so signing the same digest under `Der`
/// and `Cip49` can NEVER release `(r, s)` and `(r, n-s)` under the same RFC 6979 nonce,
/// both within one session AND across durable restart recovery.
test "Finding #16 regression: profile-independent nonce reservation blocks cross-profile (r,s)/(r,n-s) release" {
  let seed = ascii_bytes("finding16-cross-profile-seed0001")
  let k1_vecs = frozen_secp256k1_vectors()
  let mut high_vec = k1_vecs[0]
  let mut found = false
  for v in k1_vecs {
    if v.was_high_s {
      high_vec = v
      found = true
      break
    }
  }
  assert_true(found)

  let d_k1 = must_hex(high_vec.priv_hex)
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  let mv1 = MockGuardedVault::new()
  let (dir, s1, auth1) = fresh_durable_signer_with_prehash(
    "f16-cross-profile",
    seed,
    "ops-f16-1",
    mv1.as_vault(),
  )
  let h_k1 = s1.import_secp256k1_key_with_policy(
    "f16-k1",
    "phys-f16-k1",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_p2 = s1.import_p256_key_with_policy(
    "f16-p2",
    "phys-f16-p2",
    1L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap1_k1 = s1.authorize_prehashed_cap(auth1, h_k1, "f16-k1").unwrap()
  let cap1_p2 = s1.authorize_prehashed_cap(auth1, h_p2, "f16-p2").unwrap()

  // 1. Sign high-S digest under Secp256k1Der -> releases raw high-S (r, s)
  let dig_high = must_digest(high_vec.sha256_hex)
  let out_der = s1.sign_prehashed(h_k1, "Secp256k1Der", dig_high, cap1_k1).unwrap()
  assert_true(out_der.was_high_s())
  assert_eq(mv1.derive_k_count, 1)

  // 2. Attempting Secp256k1Cip49 or Secp256k1BitcoinDer or Secp256k1P1363 on the SAME digest
  //    MUST fail closed with NonceAlreadyReserved and ZERO extra derive_k!
  assert_eq(
    s1.sign_prehashed(
      h_k1,
      "Secp256k1Cip49",
      dig_high,
      s1.authorize_prehashed_cap(auth1, h_k1, "f16-k1-cip49").unwrap(),
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    s1.sign_prehashed(
      h_k1,
      "Secp256k1BitcoinDer",
      dig_high,
      s1.authorize_prehashed_cap(auth1, h_k1, "f16-k1-bder").unwrap(),
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    s1.sign_prehashed(
      h_k1,
      "Secp256k1P1363",
      dig_high,
      s1.authorize_prehashed_cap(auth1, h_k1, "f16-k1-p1363").unwrap(),
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv1.derive_k_count, 1)

  // 3. Reversed order on a second digest: Secp256k1Cip49 first, then Secp256k1Der -> blocked!
  let dig_rev = @codec.sha256_digest(ascii_bytes("f16-cip49-first-then-der"))
  let _ = s1.sign_prehashed(
    h_k1,
    "Secp256k1Cip49",
    dig_rev,
    s1.authorize_prehashed_cap(auth1, h_k1, "f16-k1-rev1").unwrap(),
  ).unwrap()
  assert_eq(mv1.derive_k_count, 2)
  assert_eq(
    s1.sign_prehashed(
      h_k1,
      "Secp256k1Der",
      dig_rev,
      s1.authorize_prehashed_cap(auth1, h_k1, "f16-k1-rev2").unwrap(),
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv1.derive_k_count, 2)

  // 4. Same cross-profile fence on P-256 (P256Der -> P256FipsCustody / P256P1363 blocked!)
  let dig_p2 = @codec.sha256_digest(ascii_bytes("f16-p256-cross-profile"))
  let _ = s1.sign_prehashed(h_p2, "P256Der", dig_p2, cap1_p2).unwrap()
  assert_eq(mv1.derive_k_count, 3)
  assert_eq(
    s1.sign_prehashed(
      h_p2,
      "P256FipsCustody",
      dig_p2,
      s1.authorize_prehashed_cap(auth1, h_p2, "f16-p2-fips").unwrap(),
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    s1.sign_prehashed(
      h_p2,
      "P256P1363",
      dig_p2,
      s1.authorize_prehashed_cap(auth1, h_p2, "f16-p2-p1363").unwrap(),
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv1.derive_k_count, 3)
  assert_eq(s1.close(), Ok(()))

  // 5. Across durable restart recovery: Secp256k1Cip49 on `dig_high` (signed under Der before restart)
  //    and Secp256k1Der on `dig_rev` (signed under Cip49 before restart) STILL fail closed!
  let mv2 = MockGuardedVault::new()
  let (s2, auth2) = EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
    dir,
    seed,
    "ops-f16-2",
    vault=mv2.as_vault(),
  ).unwrap()
  let h2_k1 = s2.reload_recovered_secp256k1_key(
    "f16-k1",
    "phys-f16-k1",
    1L,
    d_k1,
    policy=EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap2_k1 = s2.authorize_prehashed_cap(auth2, h2_k1, "f16-post-restart").unwrap()
  assert_eq(
    s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig_high, cap2_k1),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    s2.sign_prehashed(
      h2_k1,
      "Secp256k1Der",
      dig_rev,
      s2.authorize_prehashed_cap(auth2, h2_k1, "f16-post-restart-2").unwrap(),
    ),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(mv2.derive_k_count, 0)
  assert_eq(s2.close(), Ok(()))
  wb_cleanup_dir(dir)
}

///|
extern "c" fn wb_custody_fail_next_post_rename_fsync(count : Int) -> Unit = "custody_fs_test_set_fail_post_rename_fsync"

///|
extern "c" fn wb_custody_fail_next_pre_rename_write(count : Int) -> Unit = "custody_fs_test_set_fail_pre_rename_write"

///|
/// 07-05: Ambiguous post-rename directory fsync failure during `revoke_key` MUST fence
/// the live `EcdsaCustodySigner` (never blindly rolling back to accept the revoked key or
/// overwrite disk revocation); recovery establishes the true on-disk revocation.
test "07-05 native: ambiguous post-rename revocation sync error fences signer and prevents disk overwrite" {
  let seed = ascii_bytes("0705-ambiguous-revoke-fence-sd01")
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  let active_before = ffi_ecdsa_vault_active_count()
  let (dir, signer, auth) = fresh_durable_signer_with_prehash(
    "0705-ambig-revoke",
    seed,
    "ops-0705",
    vault,
  )
  let d1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d2 = must_hex(
    "11223344556677889900aabbccddeeff00112233445566778899aabbccddeeff",
  )
  let h1 = signer.import_secp256k1_key_with_policy(
    "k-0705",
    "phys-0705",
    1L,
    d1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap1 = signer.authorize_prehashed_cap(auth, h1, "pre-revoke").unwrap()
  let dig_ok = @codec.sha256_digest(ascii_bytes("0705-pre-revoke-msg"))
  let _ = signer.sign_prehashed(h1, "Secp256k1Cip49", dig_ok, cap1).unwrap()
  assert_false(signer.is_fenced())

  // Inject post-rename dir-fsync failure on `journal.v3` during `revoke_key`.
  wb_custody_fail_next_post_rename_fsync(1)
  assert_eq(
    signer.revoke_key(h1),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  wb_custody_fail_next_post_rename_fsync(0)

  // Signer MUST now be fenced: refuses signing with `h1`, importing `d2`, aliasing, and compacting!
  assert_true(signer.is_fenced())
  assert_true(signer.fenced_reason() is Some(_))
  let dig_post = @codec.sha256_digest(ascii_bytes("0705-post-ambig-msg"))
  assert_eq(
    signer.sign_prehashed(h1, "Secp256k1Cip49", dig_post, cap1),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  assert_eq(
    signer.import_secp256k1_key("k-0705-other", "phys-0705-other", 1L, d2),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  assert_eq(
    signer.register_alias("k-0705-alias", h1),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  assert_eq(
    signer.compact_journal(),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  assert_eq(signer.close(), Ok(()))

  // Fresh recovery MUST see the disk revocation and permanently block `d1`!
  let s_rec = EcdsaCustodySigner::recover_from_journal(dir, seed, vault~).unwrap()
  assert_false(s_rec.is_fenced())
  assert_eq(
    s_rec.reload_recovered_secp256k1_key(
      "k-0705",
      "phys-0705",
      1L,
      d1,
      policy=EcdsaKeyImportPolicy::with_prehashed(),
    ),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(
    s_rec.import_secp256k1_key("k-0705-fresh-label", "phys-0705-fresh", 1L, d1),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_eq(s_rec.close(), Ok(()))
  wb_cleanup_dir(dir)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// 07-06 & 07-09: Transient pre-rename commit failures on BOTH Pending reservation flush AND
/// outcome resolution flush leave the signer unfenced and cleanly reconcilable LIVE without
/// requiring a process restart, recording durable operator attribution that survives restart!
test "07-06 & 07-09 native: live reconciliation of failed pending and resolve commits without restart plus durable attribution" {
  let seed = ascii_bytes("0706-0709-live-reconcile-seed001")
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  let active_before = ffi_ecdsa_vault_active_count()
  let (dir, signer, auth) = fresh_durable_signer_with_prehash(
    "0706-live-reconcile",
    seed,
    "ops-0706",
    vault,
  )
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let h = signer.import_secp256k1_key_with_policy(
    "k-live-0706",
    "phys-live-0706",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap = signer.authorize_prehashed_cap(auth, h, "live-reconcile-test").unwrap()
  let mat_fp = h.physical_key_hex

  // Scenario A: Pre-rename flush failure on initial `record_pending` commit -> live reconciliation succeeds!
  let dig_pend = @codec.sha256_digest(ascii_bytes("0706-failed-pending-commit"))
  let rkey_pend = build_reservation_key(
    @vocab.EcdsaCurve::Secp256k1,
    mat_fp,
    1L,
    dig_pend,
    0,
  ).canonical_string()
  wb_custody_fail_next_pre_rename_write(1)
  assert_eq(
    signer.sign_prehashed(h, "Secp256k1Cip49", dig_pend, cap),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  wb_custody_fail_next_pre_rename_write(0)
  assert_false(signer.is_fenced())
  assert_eq(
    signer.reservation_state(rkey_pend),
    Some(Unresolved("journal-pending-flush-failed")),
  )
  // Live reconciliation succeeds WITHOUT restart!
  let cred_a = signer.issue_reconciliation_credential("ops-live-reconciler-a").unwrap()
  let transfer_1 = signer.record_holder_transfer(1L).unwrap()
  let auth_a = try! cred_a.authorize_reconciliation(
    transfer_1,
    "pending-flush-failed-before-rename",
  )
  signer.reconcile_unresolved(
    rkey_pend,
    @custody.ReconciliationDecision::ConfirmAborted(
      @crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome,
    ),
    auth_a,
  ).unwrap()
  assert_true(signer.reservation_state(rkey_pend) is Some(Resolved(_)))
  let rec_a = signer.lookup_reservation_record(rkey_pend).unwrap()
  assert_eq(
    rec_a.reconciliation,
    Some({
      operator_id: "ops-live-reconciler-a",
      fresh_recall_epoch: 1L,
      reason: "pending-flush-failed-before-rename",
    }),
  )

  // Scenario B: `Pending` reached disk, then pre-rename flush fails on `mark_resolved` -> live reconciliation succeeds!
  let dig_res = @codec.sha256_digest(ascii_bytes("0706-failed-resolve-commit"))
  let rkey_res = wb_simulate_crash_pending_on_disk(
    signer,
    h,
    "Secp256k1Cip49",
    dig_res,
  ).unwrap()
  let nonce_hex_res = reservation_nonce_hex(rkey_res)
  let req_id_res = signer.req_id_by_nonce.get(nonce_hex_res).unwrap()
  wb_custody_fail_next_pre_rename_write(1)
  assert_eq(
    signer.finalize_journal_resolved("k-live-0706", req_id_res, nonce_hex_res, dig_res),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  wb_custody_fail_next_pre_rename_write(0)
  assert_false(signer.is_fenced())
  assert_eq(
    signer.reservation_state(rkey_res),
    Some(Unresolved("journal-resolve-flush-failed")),
  )
  // Live reconciliation succeeds WITHOUT restart!
  let cred_b = signer.issue_reconciliation_credential("ops-live-reconciler-b").unwrap()
  let transfer_2 = signer.record_holder_transfer(2L).unwrap()
  let auth_b = try! cred_b.authorize_reconciliation(
    transfer_2,
    "resolve-flush-recovered-after-io-error",
  )
  signer.reconcile_unresolved(
    rkey_res,
    @custody.ReconciliationDecision::ConfirmResolved(dig_res),
    auth_b,
  ).unwrap()
  assert_eq(signer.reservation_state(rkey_res), Some(Resolved(dig_res)))
  assert_eq(signer.close(), Ok(()))

  // Restart recovery preserves BOTH reconciled records and their operator attribution (`07-09`)!
  let s2 = EcdsaCustodySigner::recover_from_journal(dir, seed, vault~).unwrap()
  let rec_a2 = s2.lookup_reservation_record(rkey_pend).unwrap()
  assert_eq(
    rec_a2.reconciliation,
    Some({
      operator_id: "ops-live-reconciler-a",
      fresh_recall_epoch: 1L,
      reason: "pending-flush-failed-before-rename",
    }),
  )
  let rec_b2 = s2.lookup_reservation_record(rkey_res).unwrap()
  assert_eq(
    rec_b2.reconciliation,
    Some({
      operator_id: "ops-live-reconciler-b",
      fresh_recall_epoch: 2L,
      reason: "resolve-flush-recovered-after-io-error",
    }),
  )
  assert_eq(s2.close(), Ok(()))
  wb_cleanup_dir(dir)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// 07-07: Signer compaction (`compact_journal`) bounds on-disk journal size while preserving
/// revoked keys, key reload bindings, active-epoch duplicate-reservation fences, and
/// `Unresolved` fences across POSIX restart recovery.
test "07-07 native: EcdsaCustodySigner::compact_journal preserves revocations and unresolved fences across restart" {
  let seed = ascii_bytes("0707-signer-compaction-seed-0001")
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  let active_before = ffi_ecdsa_vault_active_count()
  let (dir, signer, auth) = fresh_durable_signer_with_prehash(
    "0707-signer-compact",
    seed,
    "ops-0707",
    vault,
  )
  let d_live = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_rev = must_hex(
    "223344556677889900aabbccddeeff11223344556677889900aabbccddeeff11",
  )
  let h_live = signer.import_secp256k1_key_with_policy(
    "k-compact-live",
    "phys-compact-live",
    1L,
    d_live,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_rev = signer.import_secp256k1_key(
    "k-compact-rev",
    "phys-compact-rev",
    1L,
    d_rev,
  ).unwrap()
  let dig_first = @codec.sha256_digest(ascii_bytes("0707-msg-0"))
  for i = 0; i < 12; i = i + 1 {
    let dig = @codec.sha256_digest(ascii_bytes("0707-msg-" + i.to_string()))
    let cap_i = signer.authorize_prehashed_cap(
      auth,
      h_live,
      "compact-test-" + i.to_string(),
    ).unwrap()
    let _ = signer.sign_prehashed(h_live, "Secp256k1Cip49", dig, cap_i).unwrap()
  }
  signer.revoke_key(h_rev).unwrap()

  // Create one durable Pending/Unresolved fence before compaction.
  let dig_unres = @codec.sha256_digest(ascii_bytes("0707-unresolved-fence"))
  let rkey_unres = wb_simulate_crash_pending_on_disk(
    signer,
    h_live,
    "Secp256k1Cip49",
    dig_unres,
  ).unwrap()

  let summary = signer.compact_journal().unwrap()
  assert_eq(summary.compaction_count, 1)
  assert_eq(summary.pruned_entries, 12)
  assert_eq(summary.retained_entries, 1) // Pending/Unresolved fence retained!
  assert_true(summary.retained_revocations >= 1)
  assert_eq(signer.close(), Ok(()))

  // Restart recovery after compaction: revocation, unresolved fence, key binding, and replay block all hold!
  let (s2, auth2) = EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
    dir,
    seed,
    "ops-0707-post",
    vault~,
  ).unwrap()
  assert_eq(
    s2.reload_recovered_secp256k1_key("k-compact-rev", "phys-compact-rev", 1L, d_rev),
    Err(@crypto_types.ProtocolErrorCode::RevokedKey),
  )
  assert_true(s2.reservation_state(rkey_unres) is Some(Unresolved(_)))
  let h_live2 = s2.reload_recovered_secp256k1_key(
    "k-compact-live",
    "phys-compact-live",
    1L,
    d_live,
    policy=EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_live2 = s2.authorize_prehashed_cap(auth2, h_live2, "post-compact").unwrap()
  // Previously signed active-epoch digest MUST still be rejected as duplicate nonce!
  assert_eq(
    s2.sign_prehashed(h_live2, "Secp256k1Cip49", dig_first, cap_live2),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  // Unresolved fence MUST still reconcile cleanly after compaction + restart!
  let cred_0707 = s2.issue_reconciliation_credential("ops-0707-post-compact").unwrap()
  let transfer_0707 = s2.record_holder_transfer(2L).unwrap()
  let auth_0707 = try! cred_0707.authorize_reconciliation(
    transfer_0707,
    "reconciled-after-compaction-and-restart",
  )
  s2.reconcile_unresolved(
    rkey_unres,
    @custody.ReconciliationDecision::ConfirmAborted(
      @crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome,
    ),
    auth_0707,
  ).unwrap()
  assert_true(s2.reservation_state(rkey_unres) is Some(Resolved(_)))
  assert_eq(s2.close(), Ok(()))
  wb_cleanup_dir(dir)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// Guarded arena scalar signing (#7 / #32): Native `GuardedSecretVault::open_native_strict()`
/// executes the ECDSA signing scalar step `s = k^-1(z + r*d) mod n` strictly inside the C11
/// mlocked guarded arena WITHOUT calling `read_u64_le4` on the private key handle `d_handle`
/// during signing, producing bit-for-bit RFC 6979 A.2.5 and secp256k1 signatures with truthful `was_high_s`.
test "c11 guarded arena scalar signing (#7/#32): zero d exports during native secp256k1 and P-256 signing" {
  let raw_vault = GuardedSecretVault::open_native_strict().unwrap()
  assert_true(raw_vault.has_c11_scalar_signer())

  let active_before = ffi_ecdsa_vault_active_count()
  let mut c_scalar_sign_calls = 0

  let instrumented_vault : GuardedSecretVault = {
    policy_flags: raw_vault.policy_flags,
    alloc_secret: raw_vault.alloc_secret,
    alloc_secret_wipeable: raw_vault.alloc_secret_wipeable,
    wipe_byte_array: raw_vault.wipe_byte_array,
    free_secret: raw_vault.free_secret,
    is_live: raw_vault.is_live,
    derive_pub_and_fp: raw_vault.derive_pub_and_fp,
    sign_attempt_rfc6979_ct: match raw_vault.sign_attempt_rfc6979_ct {
      Some(c_fn) =>
        Some(fn(curve, d_h, dig, ridx, norm_low) {
          c_scalar_sign_calls = c_scalar_sign_calls + 1
          c_fn(curve, d_h, dig, ridx, norm_low)
        })
      None => None
    },
    sign_schnorr_bip340_ct: raw_vault.sign_schnorr_bip340_ct,
  }

  let seed = ascii_bytes("c11-arena-sign-zero-d-export-001")
  let (dir, signer, auth) = fresh_durable_signer_with_prehash(
    "c11-arena-sign",
    seed,
    "ops-c11-sign",
    instrumented_vault,
  )
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let h_p2 = signer.import_p256_key_with_policy(
    "c11-p2-a25",
    "phys-c11-p2-a25",
    1L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_k1 = signer.import_secp256k1_key_with_policy(
    "c11-k1",
    "phys-c11-k1",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_p2 = signer.authorize_prehashed_cap(auth, h_p2, "c11-a25").unwrap()
  let cap_k1 = signer.authorize_prehashed_cap(auth, h_k1, "c11-k1").unwrap()

  // Start signing phase: GuardedSecretVault exposes ZERO `read_u64_le4` callback!
  let dig_sample = @codec.sha256_digest(ascii_bytes("sample"))
  let sig_p2_fips = signer.sign_prehashed(
    h_p2,
    "P256FipsCustody",
    dig_sample,
    cap_p2,
  ).unwrap()
  // Exact RFC 6979 A.2.5 "sample" high-S vector!
  assert_eq(
    @codec.bytes_to_hex(sig_p2_fips.r_bytes),
    "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
  )
  assert_eq(
    @codec.bytes_to_hex(sig_p2_fips.s_bytes),
    "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
  )
  assert_true(sig_p2_fips.was_high_s)

  // RFC 6979 A.2.5 "test" low-S vector under P256Der (fresh single-use PrehashedSignCap per D9)!
  let dig_test = @codec.sha256_digest(ascii_bytes("test"))
  let cap_p2_der = signer.authorize_prehashed_cap(auth, h_p2, "c11-p2-der").unwrap()
  let sig_p2_der = signer.sign_prehashed(h_p2, "P256Der", dig_test, cap_p2_der).unwrap()
  assert_eq(
    @codec.bytes_to_hex(sig_p2_der.r_bytes),
    "f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367",
  )
  assert_eq(
    @codec.bytes_to_hex(sig_p2_der.s_bytes),
    "019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083",
  )
  assert_false(sig_p2_der.was_high_s)

  // secp256k1 low-S signing via C11 guarded arena!
  let dig_k1 = @codec.sha256_digest(ascii_bytes("c11-secp256k1-vector"))
  let sig_k1 = signer.sign_prehashed(h_k1, "Secp256k1Cip49", dig_k1, cap_k1).unwrap()
  let pk_k1 = match signer.stored_public_key(h_k1).unwrap() {
    Secp256k1(pt) => pt.to_sec1_compressed()
    _ => abort("expected secp256k1 pubkey")
  }
  assert_true(
    verify_secp256k1_cip49(pk_k1, dig_k1.to_bytes(), sig_k1.p1363_bytes) is Valid,
  )

  // Key assertions: ALL 3 signatures used C11 arena scalar signing with ZERO `d` egress!
  assert_eq(c_scalar_sign_calls, 3)

  assert_eq(signer.close(), Ok(()))
  wb_cleanup_dir(dir)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// A5 Witness A (`10 M06`): Production C11 RFC 6979 DRBG MUST yield distinct nonces
/// `k_0 != k_1` for `retry_idx = 0` vs `retry_idx = 1` on BOTH `secp256k1` and `P-256`,
/// AND obey the unified inclusive retry boundary (`MAX = 16` allowed, `MAX + 1 = 17` rejected).
test "w10 witness A (10 M06) + A6/B1: native C DRBG retry_idx 0 vs 1 distinct nonces and MAX/MAX+1 boundary" {
  let active_before = ffi_ecdsa_vault_active_count()
  let v = GuardedSecretVault::open_native_strict().unwrap()
  let d_bytes = must_hex(
    "000000000000000000000000000000000000000000000000000000000000002a",
  )
  let dig_bytes = Bytes::make(32, b'\x11')

  // secp256k1 C DRBG
  let h_k1 = v.alloc_secp256k1(d_bytes).unwrap()
  assert_true(v.is_secp256k1_live(h_k1))
  assert_true(h_k1.generation() > 0UL)
  let slot_k1 : VaultSlotHandle = Secp256k1Slot(h_k1)
  let k0_k1 = wb_native_derive_k_rfc6979(slot_k1, dig_bytes, 0U).unwrap()
  let k1_k1 = wb_native_derive_k_rfc6979(slot_k1, dig_bytes, 1U).unwrap()
  let kmax_k1 = wb_native_derive_k_rfc6979(
    slot_k1,
    dig_bytes,
    MAX_RFC6979_RETRIES.reinterpret_as_uint(),
  ).unwrap()
  // Unified A6/B1 boundary: MAX + 1 (17) MUST fail closed with SizeLimitExceeded!
  assert_true(
    wb_native_derive_k_rfc6979(
      slot_k1,
      dig_bytes,
      (MAX_RFC6979_RETRIES + 1).reinterpret_as_uint(),
    )
      is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
  )
  let a : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  let b : FixedArray[UInt64] = FixedArray::make(4, 0UL)
  wb_native_read_u64_le4(k0_k1, a).unwrap()
  wb_native_read_u64_le4(k1_k1, b).unwrap()
  let same_k1 = a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3]
  assert_false(same_k1)
  wb_native_wipe_u64_array(a)
  wb_native_wipe_u64_array(b)
  (v.free_secret)(k0_k1).unwrap()
  (v.free_secret)(k1_k1).unwrap()
  (v.free_secret)(kmax_k1).unwrap()
  v.free_secp256k1(h_k1).unwrap()
  assert_false(v.is_secp256k1_live(h_k1))
  // Double-free on stale generation handle fails closed
  assert_true(v.free_secp256k1(h_k1) is Err(_))

  // P-256 C DRBG
  let h_p2 = v.alloc_p256(d_bytes).unwrap()
  assert_true(v.is_p256_live(h_p2))
  let slot_p2 : VaultSlotHandle = P256Slot(h_p2)
  let k0_p2 = wb_native_derive_k_rfc6979(slot_p2, dig_bytes, 0U).unwrap()
  let k1_p2 = wb_native_derive_k_rfc6979(slot_p2, dig_bytes, 1U).unwrap()
  assert_true(
    wb_native_derive_k_rfc6979(
      slot_p2,
      dig_bytes,
      (MAX_RFC6979_RETRIES + 1).reinterpret_as_uint(),
    )
      is Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded),
  )
  wb_native_read_u64_le4(k0_p2, a).unwrap()
  wb_native_read_u64_le4(k1_p2, b).unwrap()
  let same_p2 = a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3]
  assert_false(same_p2)
  wb_native_wipe_u64_array(a)
  wb_native_wipe_u64_array(b)
  (v.free_secret)(k0_p2).unwrap()
  (v.free_secret)(k1_p2).unwrap()
  v.free_p256(h_p2).unwrap()
  assert_false(v.is_p256_live(h_p2))
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// A5 Witness B (`10 M12`): Production C11 RFC 6979 DRBG MUST reduce digests `>= n`
/// (`0xFF..FF`) modulo `n` (`bits2octets`) identically to portable RFC 6979 reference
/// `derive_k_secp256k1` and `derive_k_p256`!
test "w10 witness B (10 M12): native C DRBG reduces digest >= n mod n identically to portable RFC 6979" {
  let active_before = ffi_ecdsa_vault_active_count()
  let v = GuardedSecretVault::open_native_strict().unwrap()
  let d_bytes = must_hex(
    "000000000000000000000000000000000000000000000000000000000000002a",
  )
  let ff_bytes = Bytes::make(32, b'\xff')
  let dg = @crypto_types.Digest32::from_bytes(ff_bytes).unwrap()
  let limbs : FixedArray[UInt64] = FixedArray::make(4, 0UL)

  // secp256k1: digest 0xFF..FF >= n_secp256k1
  let h_k1 = v.alloc_secp256k1(d_bytes).unwrap()
  let kh_k1 = wb_native_derive_k_rfc6979(Secp256k1Slot(h_k1), ff_bytes, 0U).unwrap()
  wb_native_read_u64_le4(kh_k1, limbs).unwrap()
  let k_vault_k1 = @field.SecretScalarSecp256k1::from_nonzero(
    @field.NonZeroScalarSecp256k1::from_u256_checked(
      @core.U256::from_limbs(limbs[0], limbs[1], limbs[2], limbs[3]),
    ).unwrap(),
  )
  wb_native_wipe_u64_array(limbs)
  let d_ref_k1 = @field.SecretScalarSecp256k1::from_be_bytes(d_bytes).unwrap()
  let k_ref_k1 = derive_k_secp256k1(d_ref_k1, dg).unwrap()
  assert_true(k_vault_k1.ct_eq(k_ref_k1).to_bool())
  (v.free_secret)(kh_k1).unwrap()
  v.free_secp256k1(h_k1).unwrap()

  // P-256: digest 0xFF..FF >= n_p256
  let h_p2 = v.alloc_p256(d_bytes).unwrap()
  let kh_p2 = wb_native_derive_k_rfc6979(P256Slot(h_p2), ff_bytes, 0U).unwrap()
  wb_native_read_u64_le4(kh_p2, limbs).unwrap()
  let k_vault_p2 = @field.SecretScalarP256::from_nonzero(
    @field.NonZeroScalarP256::from_u256_checked(
      @core.U256::from_limbs(limbs[0], limbs[1], limbs[2], limbs[3]),
    ).unwrap(),
  )
  wb_native_wipe_u64_array(limbs)
  let d_ref_p2 = @field.SecretScalarP256::from_be_bytes(d_bytes).unwrap()
  let k_ref_p2 = derive_k_p256(d_ref_p2, dg).unwrap()
  assert_true(k_vault_p2.ct_eq(k_ref_p2).to_bool())
  (v.free_secret)(kh_p2).unwrap()
  v.free_p256(h_p2).unwrap()
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// A4 + D9 + A2 native regression suite:
/// - `A4`: `reservation_state` returns a detached defensive copy (`Digest32` cloned).
/// - `D9`: Single-shot stage witnesses (`ReservedStage -> SignedUnverifiedStage -> VerifiedStage
///   -> RecordedStage -> finalize_recorded_release`) enforce order & reject double-use;
///   `DurableSigner` signs durably while `VolatileVerifierSigner` exposes zero `sign_*`;
///   `PrehashedSignCap` is strictly single-use (second call fails with `ForbiddenCapability`).
test "A4 + D9 native: detached reservation_state copy, single-use PrehashedSignCap, stage witnesses, and DurableSigner split" {
  let active_before = ffi_ecdsa_vault_active_count()
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  let dir = "/tmp/selune-v030-custody-a4-d9-native"
  wb_cleanup_dir(dir)
  let seed = ascii_bytes("a4-d9-native-custody-seed-32byte")
  let (durable, auth) = DurableSigner::new_durable_with_prehash_authority(
    dir,
    seed,
    "d9-prehash-auth",
    vault~,
  ).unwrap()
  let d_k1 = @core.U256::from_u64(99UL).to_be_bytes()
  let h_k1 = durable.import_secp256k1_key_with_policy(
    "d9-k1",
    "phys-d9-k1",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()

  // D9: Single-use PrehashedSignCap — first sign succeeds, reusing SAME cap fails closed with ForbiddenCapability!
  let cap1 = durable.authorize_prehashed_cap(auth, h_k1, "d9-one-use-cap").unwrap()
  assert_false(cap1.is_consumed())
  let dig1 = @codec.sha256_digest(ascii_bytes("d9-prehash-msg-1"))
  let dig2 = @codec.sha256_digest(ascii_bytes("d9-prehash-msg-2"))
  let out1 = durable.sign_prehashed(h_k1, "Secp256k1Cip49", dig1, cap1).unwrap()
  assert_true(cap1.is_consumed())
  assert_eq(
    durable.sign_prehashed(h_k1, "Secp256k1Cip49", dig2, cap1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  // A4: reservation_state returns detached defensive copies
  let signer = durable.as_custody_signer()
  let st_copy1 = signer.reservation_state(out1.reservation_key()).unwrap()
  let st_copy2 = signer.reservation_state(out1.reservation_key()).unwrap()
  match (st_copy1, st_copy2) {
    (Resolved(d1), Resolved(d2)) => {
      assert_eq(d1, d2)
      let mut_buf = FixedArray::make(32, b'\x00')
      let raw1 = d1.to_bytes()
      for i = 0; i < 32; i = i + 1 {
        mut_buf[i] = raw1[i]
      }
      wipe_byte_array(mut_buf)
      // Signer's stored reservation digest remains intact after wiping caller copy!
      assert_eq(
        signer.reservation_state(out1.reservation_key()),
        Some(Resolved(d2)),
      )
    }
    _ => abort("expected Resolved reservation state")
  }

  // D9: Single-shot stage witness progression & double-consume rejection
  let st_res = ReservedStage::mint(
    "d9-k1",
    @vocab.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    "req-stage-1",
    "rkey-stage-1",
    "nonce-stage-1",
  )
  assert_false(st_res.is_consumed())
  let st_signed = st_res.advance_to_signed(
    out1.r_bytes(),
    out1.s_bytes(),
    0,
    out1.was_high_s(),
    StrictLowS,
  ).unwrap()
  assert_true(st_res.is_consumed())
  assert_true(
    st_res.advance_to_signed(
      out1.r_bytes(),
      out1.s_bytes(),
      0,
      out1.was_high_s(),
      StrictLowS,
    )
      is Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  let st_ver = st_signed.advance_to_verified().unwrap()
  assert_true(st_signed.is_consumed())
  assert_true(
    st_signed.advance_to_verified()
      is Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  let st_rec = st_ver.advance_to_recorded(
    out1.p1363_bytes(),
    out1.der_bytes(),
  ).unwrap()
  assert_true(st_ver.is_consumed())
  assert_true(
    st_ver.advance_to_recorded(out1.p1363_bytes(), out1.der_bytes())
      is Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  let released = signer.finalize_recorded_release(st_rec).unwrap()
  assert_eq(released.p1363_bytes(), out1.p1363_bytes())
  assert_true(st_rec.is_consumed())
  assert_eq(
    signer.finalize_recorded_release(st_rec),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )

  // Verify via VolatileVerifierSigner (verify-only handle)
  let verifier = VolatileVerifierSigner::new()
  let pk_k1 = match signer.stored_public_key(h_k1).unwrap() {
    Secp256k1(pt) => pt.to_sec1_compressed()
    _ => abort("expected Secp256k1")
  }
  assert_true(
    verifier.verify_cip49(pk_k1, dig1.to_bytes(), out1.p1363_bytes()).is_valid(),
  )

  assert_eq(durable.close(), Ok(()))
  wb_cleanup_dir(dir)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
fn wb_flip_lsb_32(b : Bytes) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = b[i]
  }
  out[31] = (out[31].to_int() ^ 1).to_byte()
  Bytes::from_array(out)
}

///|
/// R1-H7b (F-02) CRYPTO-Q4 accelerated-route fault injection + R1-H7a bound split fallback:
/// Flips 1 bit in `r` or `s` returned by the real C11/native `sign_attempt_rfc6979_ct` route
/// on BOTH `secp256k1` and `P-256`, proving production `sign.mbt` unconditionally runs
/// independent stored-`Q` `self_verify` BEFORE release, returns `Err(InvalidProof)` with zero
/// faulted signature released, and fences the signer (`is_fenced() == true`).
test "R1-H7b (F-02) CRYPTO-Q4: accelerated sign_attempt_rfc6979_ct bit-flip in r or s caught by stored-Q self_verify and fences signer" {
  let active_before = ffi_ecdsa_vault_active_count()
  let raw_vault = GuardedSecretVault::open_native_strict().unwrap()
  assert_true(raw_vault.sign_attempt_rfc6979_ct is Some(_))

  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let dig_sample = @codec.sha256_digest(ascii_bytes("sample"))
  let dig_test = @codec.sha256_digest(ascii_bytes("test"))
  let tr_post_fence = make_test_transcript("selune.ecdsa.q4-post-fence")

  // 4 fault cases: (curve_is_p256, flip_s_instead_of_r, tag)
  let cases : Array[(Bool, Bool, String)] = [
    (false, false, "accel-k1-flip-r"),
    (false, true, "accel-k1-flip-s"),
    (true, false, "accel-p2-flip-r"),
    (true, true, "accel-p2-flip-s"),
  ]

  for idx = 0; idx < cases.length(); idx = idx + 1 {
    let (is_p256, flip_s, tag) = cases[idx]
    let mut accel_calls = 0
    let mut fault_injected = false
    let fault_vault : GuardedSecretVault = {
      policy_flags: raw_vault.policy_flags,
      alloc_secret: raw_vault.alloc_secret,
      alloc_secret_wipeable: raw_vault.alloc_secret_wipeable,
      wipe_byte_array: raw_vault.wipe_byte_array,
      free_secret: raw_vault.free_secret,
      is_live: raw_vault.is_live,
      derive_pub_and_fp: raw_vault.derive_pub_and_fp,
      sign_attempt_rfc6979_ct: match raw_vault.sign_attempt_rfc6979_ct {
        Some(c_fn) =>
          Some(fn(curve, d_h, dig, ridx, norm_low) {
            accel_calls = accel_calls + 1
            match c_fn(curve, d_h, dig, ridx, norm_low) {
              Ok(VaultAttemptSigned(r_be32, s_be32, was_high)) => {
                fault_injected = true
                if flip_s {
                  Ok(VaultAttemptSigned(r_be32, wb_flip_lsb_32(s_be32), was_high))
                } else {
                  Ok(VaultAttemptSigned(wb_flip_lsb_32(r_be32), s_be32, was_high))
                }
              }
              other => other
            }
          })
        None => None
      },
      sign_schnorr_bip340_ct: raw_vault.sign_schnorr_bip340_ct,
    }

    let seed = @codec.sha256_digest(ascii_bytes("q4-accel-fault-seed-" + tag)).to_bytes()
    let (dir, signer, auth) = fresh_durable_signer_with_prehash(
      tag,
      seed,
      "ops-q4-accel",
      fault_vault,
    )
    let (h, profile_id) = if is_p256 {
      (
        signer.import_p256_key_with_policy(
          "q4-p2-" + tag,
          "phys-q4-p2-" + tag,
          1L,
          d_p2,
          EcdsaKeyImportPolicy::with_prehashed(),
        ).unwrap(),
        "P256FipsCustody",
      )
    } else {
      (
        signer.import_secp256k1_key_with_policy(
          "q4-k1-" + tag,
          "phys-q4-k1-" + tag,
          1L,
          d_k1,
          EcdsaKeyImportPolicy::with_prehashed(),
        ).unwrap(),
        "Secp256k1Cip49",
      )
    }
    assert_false(signer.is_fenced())
    let cap1 = signer.authorize_prehashed_cap(auth, h, "q4-fault-1").unwrap()
    let res = signer.sign_prehashed(h, profile_id, dig_sample, cap1)

    // 1. Accelerated route actually executed and injected the 1-bit fault
    assert_eq(accel_calls, 1)
    assert_true(fault_injected)
    // 2. Stored-Q self_verify caught the fault: Err(InvalidProof), ZERO faulted sig returned!
    assert_eq(res, Err(@crypto_types.ProtocolErrorCode::InvalidProof))
    // 3. Signer MUST be fenced after CRYPTO-Q4 fault!
    assert_true(signer.is_fenced())
    assert_eq(signer.fenced_reason(), Some("self-verify-failed"))
    // 4. Subsequent sign/authorize attempts on the fenced signer MUST fail closed!
    let next_auth = signer.authorize_prehashed_cap(auth, h, "q4-post-fence")
    assert_true(
      next_auth is Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
    )
    let next_tx = signer.sign_transcript(h, profile_id, tr_post_fence)
    assert_eq(
      next_tx,
      Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
    )

    assert_eq(signer.close(), Ok(()))
    wb_cleanup_dir(dir)
  }

  // V032-H-017: Missing sign_attempt_rfc6979_ct (`None`) OR `VaultAttemptUnsupported` MUST
  // fail closed with `Err(ForbiddenCapability)` instead of dropping to MoonBit-heap limbs!
  let no_ws_vault : GuardedSecretVault = {
    policy_flags: raw_vault.policy_flags,
    alloc_secret: raw_vault.alloc_secret,
    alloc_secret_wipeable: raw_vault.alloc_secret_wipeable,
    wipe_byte_array: raw_vault.wipe_byte_array,
    free_secret: raw_vault.free_secret,
    is_live: raw_vault.is_live,
    derive_pub_and_fp: raw_vault.derive_pub_and_fp,
    sign_attempt_rfc6979_ct: None,
    sign_schnorr_bip340_ct: None,
  }
  let seed_fb = ascii_bytes("v032-h017-no-heap-fallback-00001")
  let (dir_fb, signer_fb, auth_fb) = fresh_durable_signer_with_prehash(
    "v032-h017-no-ws",
    seed_fb,
    "ops-h017-no-ws",
    no_ws_vault,
  )
  let h_fb_k1 = signer_fb.import_secp256k1_key_with_policy(
    "fb-k1",
    "phys-fb-k1",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_fb_p2 = signer_fb.import_p256_key_with_policy(
    "fb-p2",
    "phys-fb-p2",
    1L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_fb_k1 = signer_fb.authorize_prehashed_cap(auth_fb, h_fb_k1, "fb-k1").unwrap()
  let cap_fb_p2 = signer_fb.authorize_prehashed_cap(auth_fb, h_fb_p2, "fb-p2").unwrap()
  assert_eq(
    signer_fb.sign_prehashed(h_fb_k1, "Secp256k1Cip49", dig_test, cap_fb_k1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer_fb.sign_prehashed(h_fb_p2, "P256FipsCustody", dig_sample, cap_fb_p2),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  // R1-01: Missing sign_schnorr_bip340_ct (`None`) ALSO fails closed with ForbiddenCapability!
  assert_eq(
    signer_fb.sign_schnorr_bip340(h_fb_k1, ascii_bytes("r1-01-no-schnorr-ws")),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(signer_fb.close(), Ok(()))
  wb_cleanup_dir(dir_fb)

  // V032-H-017: VaultAttemptUnsupported also fails closed on BOTH curves (zero heap fallback)
  let unsup_vault : GuardedSecretVault = {
    policy_flags: raw_vault.policy_flags,
    alloc_secret: raw_vault.alloc_secret,
    alloc_secret_wipeable: raw_vault.alloc_secret_wipeable,
    wipe_byte_array: raw_vault.wipe_byte_array,
    free_secret: raw_vault.free_secret,
    is_live: raw_vault.is_live,
    derive_pub_and_fp: raw_vault.derive_pub_and_fp,
    sign_attempt_rfc6979_ct: Some(fn(_curve, _dh, _dig, _ridx, _norm) {
      Ok(VaultAttemptUnsupported)
    }),
    sign_schnorr_bip340_ct: raw_vault.sign_schnorr_bip340_ct,
  }
  let seed_unsup = ascii_bytes("v032-h017-unsup-fail-closed-0002")
  let (dir_un, signer_un, auth_un) = fresh_durable_signer_with_prehash(
    "v032-h017-unsup",
    seed_unsup,
    "ops-h017-un",
    unsup_vault,
  )
  let h_un_k1 = signer_un.import_secp256k1_key_with_policy(
    "un-k1",
    "phys-un-k1",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_un_p2 = signer_un.import_p256_key_with_policy(
    "un-p2",
    "phys-un-p2",
    1L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_un_k1 = signer_un.authorize_prehashed_cap(auth_un, h_un_k1, "un-k1").unwrap()
  let cap_un_p2 = signer_un.authorize_prehashed_cap(auth_un, h_un_p2, "un-p2").unwrap()
  assert_eq(
    signer_un.sign_prehashed(h_un_k1, "Secp256k1Cip49", dig_test, cap_un_k1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer_un.sign_prehashed(h_un_p2, "P256FipsCustody", dig_sample, cap_un_p2),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(signer_un.close(), Ok(()))
  wb_cleanup_dir(dir_un)

  // Positive control: real native strict vault executes inside mlocked C workspace on both curves
  let seed_ok = ascii_bytes("v032-h017-mlocked-workspace-0003")
  let (dir_ok, signer_ok, auth_ok) = fresh_durable_signer_with_prehash(
    "v032-h017-ok",
    seed_ok,
    "ops-h017-ok",
    raw_vault,
  )
  let h_ok_k1 = signer_ok.import_secp256k1_key_with_policy(
    "ok-k1",
    "phys-ok-k1",
    1L,
    d_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_ok_p2 = signer_ok.import_p256_key_with_policy(
    "ok-p2",
    "phys-ok-p2",
    1L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let cap_ok_k1 = signer_ok.authorize_prehashed_cap(auth_ok, h_ok_k1, "ok-k1").unwrap()
  let cap_ok_p2 = signer_ok.authorize_prehashed_cap(auth_ok, h_ok_p2, "ok-p2").unwrap()
  let out_ok_k1 = signer_ok.sign_prehashed(h_ok_k1, "Secp256k1Cip49", dig_test, cap_ok_k1).unwrap()
  let out_ok_p2 = signer_ok.sign_prehashed(h_ok_p2, "P256FipsCustody", dig_sample, cap_ok_p2).unwrap()
  assert_false(signer_ok.is_fenced())
  assert_eq(
    @codec.bytes_to_hex(out_ok_p2.r_bytes),
    "efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716",
  )
  assert_eq(
    @codec.bytes_to_hex(out_ok_p2.s_bytes),
    "f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8",
  )
  let pk_ok_k1 = match signer_ok.stored_public_key(h_ok_k1).unwrap() {
    Secp256k1(pt) => pt.to_sec1_compressed()
    _ => abort("expected secp256k1 pubkey")
  }
  assert_true(
    verify_secp256k1_cip49(pk_ok_k1, dig_test.to_bytes(), out_ok_k1.p1363_bytes) is Valid,
  )
  assert_eq(signer_ok.close(), Ok(()))
  wb_cleanup_dir(dir_ok)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
fn wb_fresh_dir(tag : String) -> String {
  let dir = "/tmp/selune-v030-custody-v032-" + tag
  wb_cleanup_dir(dir)
  dir
}

///|
/// V032-H-015: Guarded BIP-340 Schnorr custody signing positive vectors, stored-P mismatch,
/// ambiguous commit fencing, nonce wipe fault propagation, aux-rand policy, and raw-route exclusion.
test "V032-H-015: guarded BIP-340 Schnorr custody signing, stored-P mismatch, ambiguous commit, and raw-route exclusion" {
  // 1. Raw-route exclusion & capability metadata check (`V032-H-015`, `A1-08`, `A1-09`)
  let all_caps = schnorr_signing_capabilities()
  assert_eq(all_caps.length(), 4)
  let guarded_caps = guarded_schnorr_custody_capabilities()
  assert_eq(guarded_caps.length(), 1)
  assert_eq(guarded_caps[0].surface_id, SCHNORR_BIP340_CUSTODY_PROFILE_ID)
  assert_eq(guarded_caps[0].surface_class, GuardedCustody)
  assert_true(guarded_caps[0].guarded_vault_required)
  assert_true(guarded_caps[0].durable_reservation_required)
  assert_true(guarded_caps[0].stored_pubkey_self_verify_required)
  assert_true(guarded_caps[0].production_custody_allowed)
  assert_true(
    validate_guarded_schnorr_surface(SCHNORR_BIP340_CUSTODY_PROFILE_ID) is Ok(_),
  )
  assert_eq(
    validate_guarded_schnorr_surface("raw:bip340_xonly_pubkey_from_seckey"),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    validate_guarded_schnorr_surface("raw:sign_schnorr_secp256k1_typed"),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    validate_guarded_schnorr_surface("raw:sign_schnorr_secp256k1_bip340_with_aux"),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )

  // 2. Positive BIP-340 Vector 0 on real native GuardedSecretVault through DurableSigner
  //    d = 3, aux = 0^32, msg = 0^32 -> exact BIP-340 vector 0!
  let active_before = ffi_ecdsa_vault_active_count()
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  let dir = wb_fresh_dir("v032-h015-schnorr-pos")
  let seed = ascii_bytes("v032-h015-schnorr-custody-seed01")
  let durable = DurableSigner::new_durable(dir, seed, vault~).unwrap()

  let d_vec0 = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000003",
  )
  let msg_vec0 = Bytes::make(32, b'\x00')
  let want_sig0 = "e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0"
  let want_pk0 = "f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9"

  let h_k1 = durable.import_secp256k1_key("schnorr-k1", "phys-schnorr-k1", 1L, d_vec0).unwrap()
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let h_p2 = durable.import_p256_key("schnorr-p2", "phys-schnorr-p2", 1L, d_p2).unwrap()

  // P-256 handle rejected fail-closed with BoundaryMismatch
  assert_eq(
    durable.sign_schnorr_bip340(h_p2, msg_vec0),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  // Invalid ExplicitAux32 length rejected BEFORE reserving any nonce
  assert_eq(
    durable.sign_schnorr_bip340(h_k1, msg_vec0, aux_policy=ExplicitAux32(Bytes::make(31, b'\x01'))),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    durable.sign_schnorr_bip340(h_k1, msg_vec0, aux_policy=ExplicitAux32(Bytes::make(33, b'\x01'))),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )

  // DeterministicZero matches exact BIP-340 vector 0!
  let out0 = durable.sign_schnorr_bip340(h_k1, msg_vec0).unwrap()
  assert_eq(out0.profile_id, SCHNORR_BIP340_CUSTODY_PROFILE_ID)
  assert_eq(@codec.bytes_to_hex(out0.pubkey_xonly_32), want_pk0)
  assert_eq(@codec.bytes_to_hex(out0.sig_64), want_sig0)
  assert_eq(verify_schnorr_secp256k1(out0.pubkey_xonly_32, msg_vec0, out0.sig_64), Valid)
  assert_true(durable.reservation_state(out0.reservation_key) is Some(Resolved(_)))
  assert_false(durable.is_fenced())
  // Nonce slot released cleanly: only the 2 long-term keys remain active in native vault
  assert_eq(ffi_ecdsa_vault_active_count(), active_before + 2U)

  // Replaying same (key, msg, aux) MUST fail closed with NonceAlreadyReserved
  assert_eq(
    durable.sign_schnorr_bip340(h_k1, msg_vec0),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )

  // ExplicitAux32 with valid 32-byte auxiliary randomness succeeds & verifies
  let aux_32 = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let out_aux = durable.sign_schnorr_bip340(
    h_k1,
    ascii_bytes("guarded-schnorr-explicit-aux-msg"),
    aux_policy=ExplicitAux32(aux_32),
  ).unwrap()
  assert_eq(
    verify_schnorr_secp256k1(
      out_aux.pubkey_xonly_32,
      ascii_bytes("guarded-schnorr-explicit-aux-msg"),
      out_aux.sig_64,
    ),
    Valid,
  )
  assert_eq(durable.close(), Ok(()))
  wb_cleanup_dir(dir)

  // 3. Stored-P mismatch MUST withhold signature, fence signer, and record durable Unresolved
  let dir_pm = wb_fresh_dir("v032-h015-schnorr-pmismatch")
  let seed_pm = ascii_bytes("v032-h015-schnorr-pmismatch-0002")
  let d_pm = DurableSigner::new_durable(dir_pm, seed_pm, vault~).unwrap()
  let h_pm = d_pm.import_secp256k1_key("schnorr-pm", "phys-schnorr-pm", 1L, d_vec0).unwrap()
  // Corrupt stored_public_key in internal map to simulate stored-P mismatch fault
  let wrong_q = @curve.generator_secp256k1()
  let inner_pm = d_pm.as_custody_signer()
  match inner_pm.keys.get(h_pm.label_hex) {
    Some(rec) => inner_pm.keys.set(h_pm.label_hex, { ..rec, stored_public_key: Secp256k1(wrong_q) })
    None => abort("expected stored key record")
  }
  assert_eq(
    d_pm.sign_schnorr_bip340(h_pm, ascii_bytes("stored-p-mismatch-msg")),
    Err(@crypto_types.ProtocolErrorCode::InvalidProof),
  )
  assert_true(d_pm.is_fenced())
  assert_eq(d_pm.fenced_reason(), Some("self-verify-failed"))
  assert_eq(
    d_pm.sign_schnorr_bip340(h_pm, ascii_bytes("post-fence-msg")),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  assert_eq(d_pm.close(), Ok(()))
  wb_cleanup_dir(dir_pm)

  // 4. Ambiguous commit on Schnorr resolve flush MUST withhold signature & fence signer
  let dir_amb = wb_fresh_dir("v032-h015-schnorr-ambig")
  let seed_amb = ascii_bytes("v032-h015-schnorr-ambig-seed0003")
  let d_amb = DurableSigner::new_durable(dir_amb, seed_amb, vault~).unwrap()
  let h_amb = d_amb.import_secp256k1_key("schnorr-amb", "phys-schnorr-amb", 1L, d_vec0).unwrap()
  // Trigger post-rename fsync failure on pending/resolve commit -> ambiguous commit fences!
  wb_custody_fail_next_post_rename_fsync(1)
  let amb_res = d_amb.sign_schnorr_bip340(h_amb, ascii_bytes("ambig-schnorr-msg"))
  wb_custody_fail_next_post_rename_fsync(0)
  assert_eq(amb_res, Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome))
  assert_true(d_amb.is_fenced())
  assert_eq(
    d_amb.sign_schnorr_bip340(h_amb, ascii_bytes("after-ambig-msg")),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  assert_eq(d_amb.close(), Ok(()))
  wb_cleanup_dir(dir_amb)

  // 5. Schnorr guarded nonce wipe failure MUST fail closed, withhold signature, and fence signer
  let mv = MockGuardedVault::new()
  let dir_wf = wb_fresh_dir("v032-h015-schnorr-wipefail")
  let seed_wf = ascii_bytes("v032-h015-schnorr-wipefail-00004")
  let d_wf = DurableSigner::new_durable(dir_wf, seed_wf, vault=mv.as_vault()).unwrap()
  let h_wf = d_wf.import_secp256k1_key("schnorr-wf", "phys-schnorr-wf", 1L, d_vec0).unwrap()
  mv.fail_next_free = true
  let wf_res = d_wf.sign_schnorr_bip340(h_wf, ascii_bytes("wipe-fault-schnorr-msg"))
  assert_eq(wf_res, Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch))
  assert_true(d_wf.is_fenced())
  assert_eq(d_wf.fenced_reason(), Some("vault-wipe-schnorr-nonce-failed"))
  assert_eq(d_wf.close(), Ok(()))
  wb_cleanup_dir(dir_wf)

  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
/// V032-H-016: Close, rollback, key-rotation, and revoke wipe failures MUST propagate to the
/// owning boundary and fence the signer instead of being swallowed.
test "V032-H-016: EcdsaCustodySigner/DurableSigner close, rollback, rotation, and revoke propagate wipe failures" {
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_k1_b = must_hex(
    "11223344556677889900aabbccddeeff11223344556677889900aabbccddeeff",
  )
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )

  // 1. DurableSigner::close() propagates vault wipe failure and fences signer
  let mv1 = MockGuardedVault::new()
  let dir1 = wb_fresh_dir("v032-h016-close-wipe")
  let s1 = DurableSigner::new_durable(
    dir1,
    ascii_bytes("v032-h016-close-wipe-seed-000001"),
    vault=mv1.as_vault(),
  ).unwrap()
  let _ = s1.import_secp256k1_key("k1", "phys-c1", 1L, d_k1).unwrap()
  let _ = s1.import_p256_key("p2", "phys-c2", 1L, d_p2).unwrap()
  mv1.fail_next_free = true
  assert_eq(s1.close(), Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch))
  assert_true(s1.is_fenced())
  assert_eq(s1.fenced_reason(), Some("vault-wipe-close-failed"))
  // All remaining slots were still freed deterministically despite the first failure
  assert_eq(mv1.slots.length(), 0)
  wb_cleanup_dir(dir1)

  // 2. Rollback wipe failure on rejected duplicate key material propagates and fences
  let mv2 = MockGuardedVault::new()
  let dir2 = wb_fresh_dir("v032-h016-rollback-wipe")
  let s2 = DurableSigner::new_durable(
    dir2,
    ascii_bytes("v032-h016-rollback-wipe-seed-002"),
    vault=mv2.as_vault(),
  ).unwrap()
  let _ = s2.import_secp256k1_key("k1", "phys-r1", 1L, d_k1).unwrap()
  mv2.fail_next_free = true
  // Duplicate d_k1 under a new physical_key_id fails import_secp256k1_vault_handle -> rollback free fails!
  assert_eq(
    s2.import_secp256k1_key("k1-dup", "phys-r2", 1L, d_k1),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_true(s2.is_fenced())
  assert_true(s2.is_fenced_wipe_failure())
  assert_eq(
    s2.fenced_reason(),
    Some("vault-wipe-rollback-failed:orig=ConflictDetected"),
  )
  assert_eq(
    s2.wipe_failure_fence_reason(),
    Some("vault-wipe-rollback-failed:orig=ConflictDetected"),
  )
  assert_eq(s2.close(), Ok(()))
  wb_cleanup_dir(dir2)

  // 3. Key-rotation old-slot wipe failure propagates and fences
  let mv3 = MockGuardedVault::new()
  let dir3 = wb_fresh_dir("v032-h016-rotate-wipe")
  let s3 = DurableSigner::new_durable(
    dir3,
    ascii_bytes("v032-h016-rotate-wipe-seed-00003"),
    vault=mv3.as_vault(),
  ).unwrap()
  let _ = s3.import_secp256k1_key("k-rot", "phys-rot", 1L, d_k1).unwrap()
  mv3.fail_next_free = true
  assert_eq(
    s3.import_secp256k1_key("k-rot", "phys-rot", 2L, d_k1_b),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_true(s3.is_fenced())
  assert_eq(s3.fenced_reason(), Some("vault-wipe-rotation-failed"))
  assert_eq(s3.close(), Ok(()))
  wb_cleanup_dir(dir3)

  // 4. revoke_key wipe failure propagates and fences
  let mv4 = MockGuardedVault::new()
  let dir4 = wb_fresh_dir("v032-h016-revoke-wipe")
  let s4 = DurableSigner::new_durable(
    dir4,
    ascii_bytes("v032-h016-revoke-wipe-seed-00004"),
    vault=mv4.as_vault(),
  ).unwrap()
  let h4 = s4.import_p256_key("p-rev", "phys-rev", 1L, d_p2).unwrap()
  mv4.fail_next_free = true
  assert_eq(s4.revoke_key(h4), Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch))
  assert_true(s4.is_fenced())
  assert_eq(s4.fenced_reason(), Some("vault-wipe-revoke-failed"))
  assert_eq(s4.close(), Ok(()))
  wb_cleanup_dir(dir4)
}

///|
/// V032-H-020: Symmetric P-256 and secp256k1 custody facade parity on `DurableSigner` +
/// stored-Q mismatch withholding, fencing, and durable `Unresolved` persistence on BOTH curves.
test "V032-H-020: DurableSigner P-256 & secp256k1 facade parity and stored-Q mismatch fencing on both curves" {
  let active_before = ffi_ecdsa_vault_active_count()
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  let d_k1 = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let dig_sample = @codec.sha256_digest(ascii_bytes("sample"))
  let dig_test = @codec.sha256_digest(ascii_bytes("test"))

  // 1. Symmetric P-256 & secp256k1 lifecycle strictly through DurableSigner API
  let dir = wb_fresh_dir("v032-h020-parity")
  let seed = ascii_bytes("v032-h020-durable-parity-seed001")
  let (ds1, auth1) = DurableSigner::new_durable_with_prehash_authority(
    dir,
    seed,
    "ops-h020-1",
    vault~,
  ).unwrap()

  let h_p2 = ds1.import_p256_key_with_policy(
    "h020-p2",
    "phys-h020-p2",
    1L,
    d_p2,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let vh_k1 = vault.alloc_secp256k1(d_k1).unwrap()
  let h_k1 = ds1.import_secp256k1_vault_handle(
    "h020-k1",
    "phys-h020-k1",
    1L,
    vh_k1,
    EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()

  assert_true(ds1.stored_public_key(h_p2) is Ok(P256(_)))
  assert_true(ds1.stored_public_key(h_k1) is Ok(Secp256k1(_)))
  assert_false(ds1.is_fenced())
  assert_eq(ds1.fenced_reason(), None)
  let h_p2_alias = ds1.register_alias("h020-p2-alias", h_p2).unwrap()
  let cap_p2 = ds1.authorize_prehashed_cap(auth1, h_p2_alias, "h020-p2-sign").unwrap()
  let cap_k1 = ds1.authorize_prehashed_cap(auth1, h_k1, "h020-k1-sign").unwrap()
  let out_p2 = ds1.sign_prehashed(h_p2_alias, "P256FipsCustody", dig_sample, cap_p2).unwrap()
  let out_k1 = ds1.sign_prehashed(h_k1, "Secp256k1Cip49", dig_test, cap_k1).unwrap()
  assert_true(ds1.reservation_state(out_p2.reservation_key) is Some(Resolved(_)))
  assert_true(ds1.reservation_state(out_k1.reservation_key) is Some(Resolved(_)))
  assert_true(ds1.lookup_reservation_record(out_p2.reservation_key) is Some(_))
  assert_true(ds1.journal_entry_count() >= 2)
  assert_true(ds1.compact_journal() is Ok(_))
  assert_eq(ds1.close(), Ok(()))

  // Recover via DurableSigner::recover_from_journal_with_prehash_authority and reload BOTH curves!
  let (ds2, auth2) = DurableSigner::recover_from_journal_with_prehash_authority(
    dir,
    seed,
    "ops-h020-2",
    vault~,
  ).unwrap()
  let h2_p2 = ds2.reload_recovered_p256_key(
    "h020-p2",
    "phys-h020-p2",
    1L,
    d_p2,
    policy=EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let vh2_k1 = vault.alloc_secp256k1(d_k1).unwrap()
  let h2_k1 = ds2.reload_recovered_secp256k1_vault_handle(
    "h020-k1",
    "phys-h020-k1",
    1L,
    vh2_k1,
    policy=EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let tr_p2 = make_test_transcript("v032-h020-p2-post-recovery")
  let tr_k1 = make_test_transcript("v032-h020-k1-post-recovery")
  assert_true(ds2.sign_transcript(h2_p2, "P256FipsCustody", tr_p2) is Ok(_))
  assert_true(ds2.sign_transcript(h2_k1, "Secp256k1Cip49", tr_k1) is Ok(_))
  // Replay of pre-restart prehashed digest still blocked on both curves
  let cap2_p2 = ds2.authorize_prehashed_cap(auth2, h2_p2, "h020-p2-replay").unwrap()
  assert_eq(
    ds2.sign_prehashed(h2_p2, "P256FipsCustody", dig_sample, cap2_p2),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(ds2.revoke_key(h2_p2), Ok(()))
  assert_eq(ds2.revoke_key(h2_k1), Ok(()))
  assert_eq(ds2.close(), Ok(()))
  wb_cleanup_dir(dir)

  // 2. Stored-Q mismatch on BOTH P-256 and secp256k1 through DurableSigner:
  //    withholds signature, fences signer, and persists Unresolved across restart!
  for is_p256 in [true, false] {
    let tag = if is_p256 { "v032-h020-q-p256" } else { "v032-h020-q-k1" }
    let q_dir = wb_fresh_dir(tag)
    let q_seed = @codec.sha256_digest(ascii_bytes("h020-q-mismatch-" + tag)).to_bytes()
    let (dq, q_auth) = DurableSigner::new_durable_with_prehash_authority(
      q_dir,
      q_seed,
      "ops-h020-q",
      vault~,
    ).unwrap()
    let (hq, prof, mat_fp) = if is_p256 {
      let h = dq.import_p256_key_with_policy(
        "q-p2",
        "phys-q-p2",
        1L,
        d_p2,
        EcdsaKeyImportPolicy::with_prehashed(),
      ).unwrap()
      let inner = dq.as_custody_signer()
      match inner.keys.get(h.label_hex) {
        Some(rec) =>
          inner.keys.set(
            h.label_hex,
            { ..rec, stored_public_key: P256(@curve.generator_p256()) },
          )
        None => abort("expected p256 record")
      }
      (h, "P256FipsCustody", h.physical_key_hex)
    } else {
      let h = dq.import_secp256k1_key_with_policy(
        "q-k1",
        "phys-q-k1",
        1L,
        d_k1,
        EcdsaKeyImportPolicy::with_prehashed(),
      ).unwrap()
      let inner = dq.as_custody_signer()
      match inner.keys.get(h.label_hex) {
        Some(rec) =>
          inner.keys.set(
            h.label_hex,
            { ..rec, stored_public_key: Secp256k1(@curve.generator_secp256k1()) },
          )
        None => abort("expected secp256k1 record")
      }
      (h, "Secp256k1Cip49", h.physical_key_hex)
    }
    let cap_q = dq.authorize_prehashed_cap(q_auth, hq, "stored-q-mismatch").unwrap()
    let curve = if is_p256 { @vocab.EcdsaCurve::P256 } else { @vocab.EcdsaCurve::Secp256k1 }
    let rkey_q = build_reservation_key(curve, mat_fp, 1L, dig_sample, 0).canonical_string()
    assert_eq(
      dq.sign_prehashed(hq, prof, dig_sample, cap_q),
      Err(@crypto_types.ProtocolErrorCode::InvalidProof),
    )
    assert_true(dq.is_fenced())
    assert_eq(dq.fenced_reason(), Some("self-verify-failed"))
    assert_eq(dq.reservation_state(rkey_q), Some(Unresolved("self-verify-failed")))
    assert_eq(dq.close(), Ok(()))

    // Restart recovery MUST still preserve durable Unresolved("self-verify-failed")!
    let dq_rec = DurableSigner::recover_from_journal(q_dir, q_seed, vault~).unwrap()
    assert_eq(dq_rec.reservation_state(rkey_q), Some(Unresolved("self-verify-failed")))
    assert_eq(dq_rec.close(), Ok(()))
    wb_cleanup_dir(q_dir)
  }

  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}

///|
fn wb_bytes_to_fixed(src : Bytes) -> FixedArray[Byte] {
  FixedArray::makei(src.length(), fn(i) { src[i] })
}

///|
fn wb_fixed_is_all_zero(buf : FixedArray[Byte]) -> Bool {
  for i = 0; i < buf.length(); i = i + 1 {
    if buf[i] != b'\x00' {
      return false
    }
  }
  true
}

///|
/// R1-01 + A1-01..A1-09 comprehensive native custody remediation gate.
test "R1-01 + A1-01..A1-09: handle-only Schnorr, rotation atomicity, in-vault fp, wipeable import, and sticky wipe fence" {
  let active_before = ffi_ecdsa_vault_active_count()
  let vault = GuardedSecretVault::open_native_strict().unwrap()
  assert_true(vault.has_strict_policy())
  assert_true(vault.has_c11_scalar_signer())
  assert_true(vault.has_c11_schnorr_signer())

  // BIP-340 Vector 1 (even P.y -> 0x02 compressed prefix; Vector 3 & d=n-1 below exercise odd P.y branchless d negation inside C vault)
  let d_vec1 = must_hex(
    "b7e151628aed2a6abf7158809cf4f3c762e7160f38b4da56a784d9045190cfef",
  )
  let msg_vec1 = must_hex(
    "243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89",
  )
  let aux_vec1 = must_hex(
    "0000000000000000000000000000000000000000000000000000000000000001",
  )
  let want_pk1 = "dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659"
  let want_sig1 = "6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a"

  // BIP-340 Vector 2 (exercises odd R.y -> branchless k negation inside C vault)
  let d_vec2 = must_hex(
    "c90fdaa22168c234c4c6628b80dc1cd129024e088a67cc74020bbea63b14e5c9",
  )
  let msg_vec2 = must_hex(
    "7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c",
  )
  let aux_vec2 = must_hex(
    "c87aa53824b4d7ae2eb035a2b5bbbccc080e76cdc6d1692c4b0b62d798e6d906",
  )
  let want_pk2 = "dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8"
  let want_sig2 = "5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7"

  // 1. R1-01 + A1-04: Wipeable import + handle-only BIP-340 Vector 1 & 2 on real native vault
  let dir1 = wb_fresh_dir("r1-01-a1-04-native")
  let seed1 = ascii_bytes("r1-01-a1-04-native-vault-seed001")
  let ds1 = DurableSigner::new_durable(dir1, seed1, vault~).unwrap()

  let d1_buf = wb_bytes_to_fixed(d_vec1)
  let h1 = ds1.import_secp256k1_key_wipeable("k-vec1", "phys-vec1", 1L, d1_buf).unwrap()
  assert_true(wb_fixed_is_all_zero(d1_buf))

  let d2_buf = wb_bytes_to_fixed(d_vec2)
  let h2 = ds1.import_secp256k1_key_wipeable("k-vec2", "phys-vec2", 1L, d2_buf).unwrap()
  assert_true(wb_fixed_is_all_zero(d2_buf))

  let out1 = ds1.sign_schnorr_bip340(h1, msg_vec1, aux_policy=ExplicitAux32(aux_vec1)).unwrap()
  assert_eq(out1.profile_id(), SCHNORR_BIP340_CUSTODY_PROFILE_ID)
  assert_eq(@codec.bytes_to_hex(out1.pubkey_xonly_32()), want_pk1)
  assert_eq(@codec.bytes_to_hex(out1.sig_64()), want_sig1)
  assert_eq(verify_schnorr_secp256k1(out1.pubkey_xonly_32(), msg_vec1, out1.sig_64()), Valid)
  assert_eq(out1.r_bytes().length(), 32)
  assert_eq(out1.s_bytes().length(), 32)
  assert_true(out1.reservation_key().length() > 0)

  let out2 = ds1.sign_schnorr_bip340(h2, msg_vec2, aux_policy=ExplicitAux32(aux_vec2)).unwrap()
  assert_eq(@codec.bytes_to_hex(out2.pubkey_xonly_32()), want_pk2)
  assert_eq(@codec.bytes_to_hex(out2.sig_64()), want_sig2)
  assert_eq(verify_schnorr_secp256k1(out2.pubkey_xonly_32(), msg_vec2, out2.sig_64()), Valid)

  // R1-01-T: Official BIP-340 Vector 3 (odd P.y -> exercises branchless d negation),
  // Official BIP-340 variable-length KATs 15..18 (0B, 1B, 17B, 100B), and odd-Y key
  // (d = n - 1 -> P = -G, x-only pk = G.x) variable-length signatures (0B, 1B, 12B, 17B, 32B, 200B),
  // ALL cryptographically verified with `verify_schnorr_secp256k1`!
  let d_vec3_buf = wb_bytes_to_fixed(
    must_hex("0b432b2677937381aef05bb02a66ecd012773062cf3fa2549e44f58ed2401710"),
  )
  let h3 = ds1.import_secp256k1_key_wipeable("k-vec3", "phys-vec3", 1L, d_vec3_buf).unwrap()
  assert_true(wb_fixed_is_all_zero(d_vec3_buf))
  let msg_vec3 = Bytes::make(32, b'\xff')
  let aux_vec3 = Bytes::make(32, b'\xff')
  let out3 = ds1.sign_schnorr_bip340(h3, msg_vec3, aux_policy=ExplicitAux32(aux_vec3)).unwrap()
  assert_eq(
    @codec.bytes_to_hex(out3.pubkey_xonly_32()),
    "25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517",
  )
  assert_eq(
    @codec.bytes_to_hex(out3.sig_64()),
    "7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3",
  )
  assert_eq(verify_schnorr_secp256k1(out3.pubkey_xonly_32(), msg_vec3, out3.sig_64()), Valid)

  let d_var_buf = wb_bytes_to_fixed(
    must_hex("0340034003400340034003400340034003400340034003400340034003400340"),
  )
  let h_var = ds1.import_secp256k1_key_wipeable("k-var", "phys-var", 1L, d_var_buf).unwrap()
  assert_true(wb_fixed_is_all_zero(d_var_buf))
  let aux_zero = Bytes::make(32, b'\x00')
  let v15_out = ds1.sign_schnorr_bip340(h_var, b"", aux_policy=ExplicitAux32(aux_zero)).unwrap()
  assert_eq(
    @codec.bytes_to_hex(v15_out.sig_64()),
    "71535db165ecd9fbbc046e5ffaea61186bb6ad436732fccc25291a55895464cf6069ce26bf03466228f19a3a62db8a649f2d560fac652827d1af0574e427ab63",
  )
  assert_eq(verify_schnorr_secp256k1(v15_out.pubkey_xonly_32(), b"", v15_out.sig_64()), Valid)
  let msg_v16 = must_hex("11")
  let v16_out = ds1.sign_schnorr_bip340(h_var, msg_v16, aux_policy=ExplicitAux32(aux_zero)).unwrap()
  assert_eq(
    @codec.bytes_to_hex(v16_out.sig_64()),
    "08a20a0afef64124649232e0693c583ab1b9934ae63b4c3511f3ae1134c6a303ea3173bfea6683bd101fa5aa5dbc1996fe7cacfc5a577d33ec14564cec2bacbf",
  )
  assert_eq(verify_schnorr_secp256k1(v16_out.pubkey_xonly_32(), msg_v16, v16_out.sig_64()), Valid)
  let msg_v17 = must_hex("0102030405060708090a0b0c0d0e0f1011")
  let v17_out = ds1.sign_schnorr_bip340(h_var, msg_v17, aux_policy=ExplicitAux32(aux_zero)).unwrap()
  assert_eq(
    @codec.bytes_to_hex(v17_out.sig_64()),
    "5130f39a4059b43bc7cac09a19ece52b5d8699d1a71e3c52da9afdb6b50ac370c4a482b77bf960f8681540e25b6771ece1e5a37fd80e5a51897c5566a97ea5a5",
  )
  assert_eq(verify_schnorr_secp256k1(v17_out.pubkey_xonly_32(), msg_v17, v17_out.sig_64()), Valid)
  let msg_v18 = Bytes::make(100, b'\x99')
  let v18_out = ds1.sign_schnorr_bip340(h_var, msg_v18, aux_policy=ExplicitAux32(aux_zero)).unwrap()
  assert_eq(
    @codec.bytes_to_hex(v18_out.sig_64()),
    "403b12b0d8555a344175ea7ec746566303321e5dbfa8be6f091635163eca79a8585ed3e3170807e7c03b720fc54c7b23897fcba0e9d0b4a06894cfd249f22367",
  )
  assert_eq(verify_schnorr_secp256k1(v18_out.pubkey_xonly_32(), msg_v18, v18_out.sig_64()), Valid)

  let d_odd_buf = wb_bytes_to_fixed(
    must_hex("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364140"),
  )
  let h_odd = ds1.import_secp256k1_key_wipeable("k-odd", "phys-odd", 1L, d_odd_buf).unwrap()
  assert_true(wb_fixed_is_all_zero(d_odd_buf))
  let msg_200 = Bytes::make(200, b'\x5a')
  let odd_cases : Array[(Bytes, Bytes, String)] = [
    (b"", aux_vec1, "54986e09bbd5ee8730ce6dfd65f6647c2a3b14843dc731c3c76c283c032fed8bd6b6e0d8b0dfb20513cc7ecd02e072309f0f7b261fc97bd7c7953c9c9f8e241e"),
    (msg_v16, aux_vec1, "8b9eeeea587c4ead2b80ca4abc0313405945bf8d805db9c1920e807a1bb38ef459b3589ccc45908defcde213a2fb1c57061c9eb9431e7ac74a2d2f16dafee2ab"),
    (b"hello bip340", aux_vec1, "9c419f3db3a992682fd3eb2152e5843015cc230d808256f39bce334c86bb8aad01176a14de50cf231aaa2d603bff96b5bc8c1c07d2dba42ce121f9109d821a1d"),
    (msg_v17, aux_vec2, "484f043bb7aae050341b84e48fef3579ca71bd87b38d81c66eb977eb5b2f8abafaaea9d1884185e6ccc2cb13d461d3bdebdf65b4c2dc8c437304ab4864a301db"),
    (msg_vec1, aux_vec2, "959a2d72f08f50c4be0fbee0f890d5752d14ff998dc0b7354964d1691b2b73456e200057171144d55c25d6f591855e4c63a97f0965fd14fd56acfca7f4f91d0b"),
    (msg_200, aux_vec2, "ccf0d7d4694ee4c78f2504bb7750db2bc7ddedd753448b62188e0bd9b154f4feb7bea09d664d1bf0a61afc529b2f1d55ac04e0786d5554c38c8c5579fbb94c21"),
  ]
  for c in odd_cases {
    let (m, a, want_hex) = c
    let out = ds1.sign_schnorr_bip340(h_odd, m, aux_policy=ExplicitAux32(a)).unwrap()
    assert_eq(
      @codec.bytes_to_hex(out.pubkey_xonly_32()),
      "79be667ef9dcbbac55a06295ce870b07029bfcdb2dce28d959f2815b16f81798",
    )
    assert_eq(@codec.bytes_to_hex(out.sig_64()), want_hex)
    assert_eq(verify_schnorr_secp256k1(out.pubkey_xonly_32(), m, out.sig_64()), Valid)
    assert_true(
      verify_schnorr_secp256k1(out.pubkey_xonly_32(), b"tampered-msg", out.sig_64())
        is InvalidSignature(_),
    )
  }

  // 2. A1-02 + A1-03 + A1-04: Duplicate material rejected via in-vault fingerprint on BOTH curves,
  //    AND wipeable buffer is unconditionally zeroized on EVERY error path!
  let d1_dup_buf = wb_bytes_to_fixed(d_vec1)
  assert_eq(
    ds1.import_secp256k1_key_wipeable("k-dup", "phys-vec1-other", 1L, d1_dup_buf),
    Err(@crypto_types.ProtocolErrorCode::ConflictDetected),
  )
  assert_true(wb_fixed_is_all_zero(d1_dup_buf))

  // A1-03 error precedence: invalid preconditions (blank key_id / epoch <= 0) -> InvalidEncoding
  let bad_pre_buf = wb_bytes_to_fixed(d_vec1)
  assert_eq(
    ds1.import_secp256k1_key_wipeable("   ", "phys-bad-pre", 1L, bad_pre_buf),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_true(wb_fixed_is_all_zero(bad_pre_buf))

  // A1-03 error precedence: invalid scalar (d = 0, d = n, wrong len) -> InvalidEncoding from vault alloc
  let zero_buf = FixedArray::make(32, b'\x00')
  assert_eq(
    ds1.import_secp256k1_key_wipeable("k-zero", "phys-zero", 1L, zero_buf),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  let n_k1_buf = wb_bytes_to_fixed(@field.secp256k1_n().to_be_bytes())
  assert_eq(
    ds1.import_secp256k1_key_wipeable("k-n", "phys-n", 1L, n_k1_buf),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_true(wb_fixed_is_all_zero(n_k1_buf))

  // P-256 wipeable import + duplicate material rejection + restart reload wipeable
  let d_p2 = must_hex(
    "c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721",
  )
  let p2_buf = wb_bytes_to_fixed(d_p2)
  let _ = ds1.import_p256_key_wipeable("p2-w", "phys-p2-w", 1L, p2_buf).unwrap()
  assert_true(wb_fixed_is_all_zero(p2_buf))

  let p2_dup_buf = wb_bytes_to_fixed(d_p2)
  assert_eq(
    ds1.import_p256_key_wipeable("p2-w-dup", "phys-p2-w-other", 1L, p2_dup_buf),
    Err(@crypto_types.ProtocolErrorCode::ConflictDetected),
  )
  assert_true(wb_fixed_is_all_zero(p2_dup_buf))
  assert_eq(ds1.close(), Ok(()))

  // Reload recovered keys via wipeable FixedArray[Byte] on BOTH curves
  let ds1_rec = DurableSigner::recover_from_journal(dir1, seed1, vault~).unwrap()
  let d1_rel = wb_bytes_to_fixed(d_vec1)
  let _ = ds1_rec.reload_recovered_secp256k1_key_wipeable("k-vec1", "phys-vec1", 1L, d1_rel).unwrap()
  assert_true(wb_fixed_is_all_zero(d1_rel))
  let p2_rel = wb_bytes_to_fixed(d_p2)
  let _ = ds1_rec.reload_recovered_p256_key_wipeable("p2-w", "phys-p2-w", 1L, p2_rel).unwrap()
  assert_true(wb_fixed_is_all_zero(p2_rel))
  assert_eq(ds1_rec.close(), Ok(()))
  wb_cleanup_dir(dir1)

  // 3. A1-01 + A1-05: Rotation old-slot wipe failure leaves persisted_keys / persisted_materials
  //    UNMUTATED, leaves no stale handle in `keys`, and sets dedicated sticky `fenced_wipe_failure`
  //    independently of `fenced_ambiguous_commit` on BOTH secp256k1 and P-256!
  let d_k1_a = must_hex(
    "4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f",
  )
  let d_k1_b = must_hex(
    "11223344556677889900aabbccddeeff11223344556677889900aabbccddeeff",
  )
  let d_p2_b = must_hex(
    "223344556677889900aabbccddeeff0011223344556677889900aabbccddeeff",
  )
  for is_p256 in [false, true] {
    let mv_rot = MockGuardedVault::new()
    let dir_rot = wb_fresh_dir(if is_p256 { "a1-01-rot-p256" } else { "a1-01-rot-k1" })
    let seed_rot = ascii_bytes(if is_p256 { "a1-01-rot-p256-seed-000000000001" } else { "a1-01-rot-k1-seed-00000000000002" })
    let ds_rot = DurableSigner::new_durable(dir_rot, seed_rot, vault=mv_rot.as_vault()).unwrap()
    let h_old = if is_p256 {
      ds_rot.import_p256_key("rot-k", "phys-a101-rot", 1L, d_p2).unwrap()
    } else {
      ds_rot.import_secp256k1_key("rot-k", "phys-a101-rot", 1L, d_k1_a).unwrap()
    }
    let old_fp = h_old.physical_key_hex
    let lbl_hex = h_old.label_hex
    let new_fp = if is_p256 {
      @codec.bytes_to_hex(
        @field.SecretScalarP256::from_be_bytes(d_p2_b).unwrap().key_material_fingerprint(),
      )
    } else {
      @codec.bytes_to_hex(
        @field.SecretScalarSecp256k1::from_be_bytes(d_k1_b).unwrap().key_material_fingerprint(),
      )
    }
    mv_rot.fail_next_free = true
    let rot_res = if is_p256 {
      ds_rot.import_p256_key("rot-k", "phys-a101-rot", 2L, d_p2_b)
    } else {
      ds_rot.import_secp256k1_key("rot-k", "phys-a101-rot", 2L, d_k1_b)
    }
    assert_eq(rot_res, Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch))
    let inner = ds_rot.as_custody_signer()
    // A1-01: persisted_keys stays at epoch 1 / old_fp; new_fp NOT inserted into persisted_materials; keys has no stale handle!
    let pk_meta = inner.persisted_keys.get(lbl_hex).unwrap()
    assert_eq(pk_meta.current_epoch, 1L)
    assert_eq(pk_meta.current_material_fp, Some(old_fp))
    assert_true(inner.persisted_materials.get(new_fp) is None)
    assert_true(inner.keys.get(lbl_hex) is None)
    // A1-05: dedicated wipe-failure fence is completely independent of fenced_ambiguous_commit!
    assert_true(inner.fenced_ambiguous_commit is None)
    assert_true(ds_rot.is_fenced())
    assert_true(ds_rot.is_fenced_wipe_failure())
    assert_eq(ds_rot.wipe_failure_fence_reason(), Some("vault-wipe-rotation-failed"))
    assert_eq(ds_rot.fenced_reason(), Some("vault-wipe-rotation-failed"))
    // Even if fenced_ambiguous_commit is explicitly cleared, wipe-failure fence stays sticky!
    inner.fenced_ambiguous_commit = None
    assert_true(ds_rot.is_fenced())
    assert_true(ds_rot.is_fenced_wipe_failure())
    assert_eq(ds_rot.close(), Ok(()))
    wb_cleanup_dir(dir_rot)
  }

  // 4. A1-06: Rollback wipe failure on wrong-key reload preserves orig=BoundaryMismatch
  let mv_rl = MockGuardedVault::new()
  let dir_rl = wb_fresh_dir("a1-06-reload-rollback")
  let seed_rl = ascii_bytes("a1-06-reload-rollback-seed-00001")
  let ds_rl0 = DurableSigner::new_durable(dir_rl, seed_rl, vault=mv_rl.as_vault()).unwrap()
  let _ = ds_rl0.import_secp256k1_key("k-rl", "phys-rl", 1L, d_k1_a).unwrap()
  assert_eq(ds_rl0.close(), Ok(()))
  let ds_rl1 = DurableSigner::recover_from_journal(dir_rl, seed_rl, vault=mv_rl.as_vault()).unwrap()
  mv_rl.fail_next_free = true
  // Wrong secret key triggers BoundaryMismatch -> rollback free fails -> orig=BoundaryMismatch preserved!
  assert_eq(
    ds_rl1.reload_recovered_secp256k1_key("k-rl", "phys-rl", 1L, d_k1_b),
    Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_true(ds_rl1.is_fenced_wipe_failure())
  assert_eq(
    ds_rl1.fenced_reason(),
    Some("vault-wipe-rollback-failed:orig=BoundaryMismatch"),
  )
  assert_eq(ds_rl1.close(), Ok(()))
  wb_cleanup_dir(dir_rl)

  // 5. A1-08 + A1-09: Verify capability getters and complete inventory of raw secret-bearing APIs
  let caps = schnorr_signing_capabilities()
  let mut saw_guarded = false
  let mut saw_raw_pk = false
  let mut saw_raw_typed = false
  let mut saw_raw_aux = false
  for cap in caps {
    if cap.surface_id() == SCHNORR_BIP340_CUSTODY_PROFILE_ID {
      saw_guarded = true
      assert_eq(cap.surface_class(), GuardedCustody)
      assert_true(cap.guarded_vault_required())
      assert_true(cap.durable_reservation_required())
      assert_true(cap.stored_pubkey_self_verify_required())
      assert_true(cap.production_custody_allowed())
    } else if cap.surface_id() == "raw:bip340_xonly_pubkey_from_seckey" {
      saw_raw_pk = true
      assert_eq(cap.surface_class(), RawNonCustody)
      assert_false(cap.production_custody_allowed())
    } else if cap.surface_id() == "raw:sign_schnorr_secp256k1_typed" {
      saw_raw_typed = true
      assert_eq(cap.surface_class(), RawNonCustody)
      assert_false(cap.production_custody_allowed())
    } else if cap.surface_id() == "raw:sign_schnorr_secp256k1_bip340_with_aux" {
      saw_raw_aux = true
      assert_eq(cap.surface_class(), RawNonCustody)
      assert_false(cap.production_custody_allowed())
    }
  }
  assert_true(saw_guarded && saw_raw_pk && saw_raw_typed && saw_raw_aux)

  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}
