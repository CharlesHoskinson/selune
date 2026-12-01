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
fn wb_cleanup_dir(dir : String) -> Unit {
  let b = ascii_bytes(dir)
  let _ = ffi_wb_cleanup_dir(b, b.length())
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
    profile_id,
    rec.physical_key_id,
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
    profile_id,
    rec.physical_key_id,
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

  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f"),
  ).unwrap()
  let d_p256 = @field.SecretScalarP256::from_be_bytes(
    must_hex("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721"),
  ).unwrap()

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

  // D1-F6: verify journal entry has physical_key_hex in physical_key_hex field and ECDSA_PROVIDER_ID in provider_id
  let expected_p256_phys_hex = canonical_physical_key_hex("phys-p256-01").unwrap()
  let j_entries = signer.journal.entries()
  assert_eq(j_entries.length(), 1)
  assert_eq(j_entries[0].physical_key_hex, expected_p256_phys_hex)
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
  match signer.sign_prehashed(h_k1_alias, "Secp256k1Cip49", dig_crash, alias_cap) {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome) => ()
    _ => abort("Unresolved reservation must fence retry even through alias")
  }
  assert_eq(
    signer.reconcile_unresolved(
      crash_rkey,
      @custody.ReconciliationDecision::ConfirmResolved(dig_crash),
      { operator_id: "   ", fresh_recall_epoch: 1L, reason: "audit" },
    ),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(
    signer.reconcile_unresolved(
      crash_rkey,
      @custody.ReconciliationDecision::ConfirmResolved(dig_crash),
      { operator_id: "ops-1", fresh_recall_epoch: 1L, reason: "  " },
    ),
    Err(@crypto_types.ProtocolErrorCode::InvalidEncoding),
  )
  assert_eq(
    signer.reconcile_unresolved(
      crash_rkey,
      @custody.ReconciliationDecision::ConfirmResolved(dig_crash),
      { operator_id: "ops-1", fresh_recall_epoch: 0L, reason: "audit" },
    ),
    Err(@crypto_types.ProtocolErrorCode::StaleTicket),
  )
  signer.reconcile_unresolved(
    crash_rkey,
    @custody.ReconciliationDecision::ConfirmResolved(dig_crash),
    { operator_id: "ops-custody-lead", fresh_recall_epoch: 1L, reason: "verified-external-receipt" },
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
  match signer.sign_digest_internal(h_k1, "Secp256k1Cip49", d_f1, Rfc6979Retry(16), FlipRPointLimb) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 1 (FlipRPointLimb secp256k1) must be caught")
  }
  match signer.sign_digest_internal(h_p256, "P256FipsCustody", d_f1, FipsFailClosed, FlipRPointLimb) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 1 (FlipRPointLimb P-256) must be caught")
  }

  // Fault 2: FlipSecretDWithStoredQ -> caught by stored-Q self_verify (InvalidProof)
  match signer.sign_digest_internal(h_k1, "Secp256k1Cip49", d_f2, Rfc6979Retry(16), FlipSecretDWithStoredQ) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 2 (FlipSecretDWithStoredQ secp256k1) must be caught")
  }
  match signer.sign_digest_internal(h_p256, "P256FipsCustody", d_f2, FipsFailClosed, FlipSecretDWithStoredQ) {
    Err(@crypto_types.ProtocolErrorCode::InvalidProof) => ()
    _ => abort("Fault 2 (FlipSecretDWithStoredQ P-256) must be caught")
  }

  // Fault 3 (buggy negative control): FlipSecretDBuggyRecomputeQ releases a bad sig that FAILS against true stored Q!
  let bad_k1 = signer.sign_digest_internal(
    h_k1,
    "Secp256k1Cip49",
    d_f3,
    Rfc6979Retry(16),
    FlipSecretDBuggyRecomputeQ,
  ).unwrap()
  match verify_secp256k1_cip49(stored_q_k1.to_sec1_compressed(), d_f3.to_bytes(), bad_k1.p1363_bytes) {
    InvalidSignature(_) => ()
    _ => abort("Buggy recompute-Q sig must NOT verify against authentic stored Q")
  }
  let bad_p256 = signer.sign_digest_internal(
    h_p256,
    "P256FipsCustody",
    d_f3,
    FipsFailClosed,
    FlipSecretDBuggyRecomputeQ,
  ).unwrap()
  assert_false(
    verify_p256_fips_custody(stored_q_p256.to_sec1_compressed(), d_f3.to_bytes(), bad_p256.der_bytes).is_valid(),
  )

  // Fault 4 (Assumption A5 scope control): ForceConstantNonceK releases a valid sig against stored Q!
  let constk_k1 = signer.sign_digest_internal(
    h_k1,
    "Secp256k1Cip49",
    d_f4,
    Rfc6979Retry(16),
    ForceConstantNonceK,
  ).unwrap()
  assert_eq(
    verify_secp256k1_cip49(stored_q_k1.to_sec1_compressed(), d_f4.to_bytes(), constk_k1.p1363_bytes),
    Valid,
  )
  let constk_p256 = signer.sign_digest_internal(
    h_p256,
    "P256FipsCustody",
    d_f4,
    FipsFailClosed,
    ForceConstantNonceK,
  ).unwrap()
  assert_true(
    verify_p256_fips_custody(stored_q_p256.to_sec1_compressed(), d_f4.to_bytes(), constk_p256.der_bytes).is_valid(),
  )
  // Every single ephemeral k_handle across all 10 sign calls was freed!
  assert_eq(mv.derive_k_count, 10)
  assert_eq(mv.free_count, 10)
  assert_eq(mv.slots.length(), 2)
  signer.close()
  wb_cleanup_dir(dir_wb1)
  assert_eq(mv.slots.length(), 0)
}

///|
test "P0-3, R1 & R2 (SOL-02, SOL-03, D1-F7, D1-F11): pre-reservation validation, FIPS policy, pre-derivation retry reservation, vault handle import, error-path wipe+free, and revoke free" {
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("0000000000000000000000000000000000000000000000000000000000000007"),
  ).unwrap()
  let d_k1_rot = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("0000000000000000000000000000000000000000000000000000000000000009"),
  ).unwrap()
  let d_p256 = @field.SecretScalarP256::from_be_bytes(
    must_hex("000000000000000000000000000000000000000000000000000000000000000b"),
  ).unwrap()
  let d_p256_rot = @field.SecretScalarP256::from_be_bytes(
    must_hex("000000000000000000000000000000000000000000000000000000000000000d"),
  ).unwrap()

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
  let vh_k1 = (mv.as_vault().alloc_secret)(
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
  let _ = signer.sign_prehashed(h_k1_e2, "Secp256k1Cip49", dig_unburned_k1, cap_k1).unwrap()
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
  let _ = signer.sign_prehashed(h_p2_e2, "P256FipsCustody", dig_unburned_p2, cap_p2).unwrap()
  assert_eq(signer.journal_entry_count(), j1 + 1)

  // 2b. SOL-03 error-path cleanup: injected read_u64_le4 failure MUST still wipe scratch & free k_handle!
  let dig_read_err = @codec.sha256_digest(ascii_bytes("sol03-read-error-cleanup"))
  let wipes_before_err = mv.wipe_count
  let frees_before_err = mv.free_count
  let live_before_err = mv.slots.length()
  mv.fail_next_read = true
  assert_eq(
    signer.sign_prehashed(h_k1_e2, "Secp256k1Cip49", dig_read_err, cap_k1),
    Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(mv.wipe_count, wipes_before_err + 2)
  assert_eq(mv.free_count, frees_before_err + 1)
  assert_eq(mv.slots.length(), live_before_err)

  // 3. SOL-02 pre-derivation retry_idx reservation
  let dig_retry = @codec.sha256_digest(ascii_bytes("p03-real-retry-idx-secp"))
  let j_before = signer.journal_entry_count()
  let out_retry = signer.sign_digest_internal_with_seam(
    h_k1_e2,
    "Secp256k1Cip49",
    dig_retry,
    Rfc6979Retry(4),
    NoFault,
    ForceZeroRAtRetry(0),
  ).unwrap()
  assert_eq(out_retry.retry_idx, 1)
  let expected_rkey_0 = build_reservation_key(
    @vocab.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    "phys-k1-p03",
    2L,
    dig_retry,
    0,
  ).canonical_string()
  let expected_rkey_1 = build_reservation_key(
    @vocab.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    "phys-k1-p03",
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
    signer.sign_digest_internal_with_seam(
      h_k1_e2,
      "Secp256k1Cip49",
      dig_retry_fence,
      Rfc6979Retry(4),
      NoFault,
      ForceZeroRAtRetry(0),
    ),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )
  // retry=0 ran derive_k (+1), retry=1 was fenced BEFORE calling derive_k!
  assert_eq(mv.derive_k_count, dk_before_fence + 1)

  // Same pre-derivation retry fence on P-256
  let dig_p2_retry = @codec.sha256_digest(ascii_bytes("p03-real-retry-idx-p256"))
  let out_p2_retry = signer.sign_digest_internal_with_seam(
    h_p2_e2,
    "P256Der",
    dig_p2_retry,
    Rfc6979Retry(4),
    NoFault,
    ForceZeroRAtRetry(0),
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
    signer.sign_digest_internal_with_seam(
      h_p2_e2,
      "P256Der",
      dig_p2_fence,
      Rfc6979Retry(4),
      NoFault,
      ForceZeroRAtRetry(0),
    ),
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome),
  )

  // 4. SOL-03: duplicate vault_handle aliasing across distinct physical keys fails closed!
  let k1_phys_hex = canonical_physical_key_hex("phys-k1-p03").unwrap()
  let active_k1_vh = signer.keys.get(k1_phys_hex).unwrap().vault_handle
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
      cap_k1,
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
  signer.close()
  wb_cleanup_dir(dir_wb2)
}

///|
/// SOL-02 & SOL-03: Real POSIX on-disk `FileJournalSink` durable restart-recovery test with
/// `GuardedSecretVault` across BOTH `secp256k1` AND `P-256`.
test "SOL-02 & SOL-03: durable FileJournalSink + GuardedSecretVault restart recovery across secp256k1 and P-256" {
  let seed = ascii_bytes("durable-file-sink-restart-seed-1")
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f"),
  ).unwrap()
  let d_k1_rev = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("0000000000000000000000000000000000000000000000000000000000000017"),
  ).unwrap()
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    must_hex("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721"),
  ).unwrap()
  let d_p2_rev = @field.SecretScalarP256::from_be_bytes(
    must_hex("0000000000000000000000000000000000000000000000000000000000000019"),
  ).unwrap()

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
  s1.close()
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
  // Reload k1-live directly via pre-allocated guarded vault_handle (zero MoonBit-heap SecretScalar!)
  let vh2_k1 = (mv2.as_vault().alloc_secret)(
    d_k1.to_nonzero_for_signing().to_be_bytes(),
  ).unwrap()
  let h2_k1 = s2.reload_recovered_secp256k1_vault_handle(
    "k1-live",
    "phys-dur-k1",
    2L,
    vh2_k1,
    policy=EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  // Attempting to reuse vh2_k1 on p2-live must fail closed with ConflictDetected!
  assert_eq(
    s2.reload_recovered_p256_vault_handle(
      "p2-live",
      "phys-dur-p2",
      2L,
      vh2_k1,
      policy=EcdsaKeyImportPolicy::with_prehashed(),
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
  assert_eq(
    s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig_resolved_k1, cap2_k1),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  assert_eq(
    s2.sign_prehashed(h2_p2, "P256FipsCustody", dig_resolved_p2, cap2_p2),
    Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved),
  )
  let _ = s2.sign_prehashed(h2_k1, "Secp256k1Cip49", dig_fresh_k1, cap2_k1).unwrap()
  let _ = s2.sign_prehashed(h2_p2, "P256FipsCustody", dig_fresh_p2, cap2_p2).unwrap()
  assert_eq(mv2.derive_k_count, 2)
  assert_eq(mv2.free_count, 2)

  s2.close()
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
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f"),
  ).unwrap()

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
  s1.close()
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
    "Secp256k1Cip49",
    "phys-k-live",
    1L,
    dig_fail_pend,
    0,
  ).canonical_string()
  assert_eq(
    s2.reservation_state(rkey_pend),
    Some(Unresolved("journal-pending-flush-failed")),
  )
  s2.close()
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
  s3.close()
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
  let d_k1 = @field.SecretScalarSecp256k1::from_be_bytes(
    must_hex("4b39c58e2f0a17d4c6b8910e5f23a46798c1d2e3f405162738495a6b7c8d9e0f"),
  ).unwrap()
  let d_p2 = @field.SecretScalarP256::from_be_bytes(
    must_hex("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721"),
  ).unwrap()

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

  signer.close()
  wb_cleanup_dir(dir)
  assert_eq(ffi_ecdsa_vault_active_count(), active_before)
}
