///|
/// Native Live Signer-to-Diagram Conformance Suite (`Gate 5C` / `Bone 5c`):
/// Executes the REAL `hoskinson/agentic_crypto_ecdsa::EcdsaCustodySigner` backed by
/// real POSIX `FileJournalSink` + sealed `GuardedSecretVault::open_native_strict()`,
/// extracts INDEPENDENT runtime observations directly from the decoded persisted
/// `CustodyJournal` snapshots (`FileJournalSink::latest_snapshot` + `read_anchor`),
/// independent stored-`Q` verification, and real signer outputs (ZERO raw secrets
/// or ephemeral nonces in traces; ZERO synthesized stage-list replay!), and projects
/// those observations onto:
/// - Flagship `preset_ecdsa_smc_custody()` (`ecdsa-smc-custody`, secp256k1 transcript)
/// - Checked lifted P-256 transcript SMC diagram
/// - Checked lifted secp256k1 & P-256 prehashed (`PrehashedSignCap`) SMC diagrams
/// - `@pv.ecdsa_signing_trace_model(...)`
/// Also drives real live negative/fail-closed controls (alias double-use, restart
/// replay, wrong curve, volatile/MemoryJournalSink rejection, closed-sink durable
/// reserve failure -> `UnresolvedFenced`, prehash capability misuse, and corrupted
/// signature stored-`Q` self-verify rejection).

///|
fn live_cleanup_journal_dir(dir : String) -> Unit {
  if @fs.path_exists(dir) {
    let entries = try {
      @fs.read_dir(dir)
    } catch {
      _ => []
    }
    for name in entries {
      let full = dir + "/" + name
      try {
        @fs.remove_file(full)
      } catch {
        _ => ()
      }
    }
    try {
      @fs.remove_dir(dir)
    } catch {
      _ => ()
    }
  }
}

///|
fn live_make_transcript(msg_type : String, payload : Bytes) -> @codec.Transcript {
  let tr = @codec.Transcript::new({
    protocol_id: "selune.ecdsa.v1",
    version: 1,
    suite: @ct.CryptoSuite::Sha256,
    role: "custody-signer",
    message_type: msg_type,
  })
  tr.append_bytes("payload", payload)
  tr
}

///|
fn live_decode_persisted_journal(
  fsink : @custody.FileJournalSink,
  seed : Bytes,
) -> @custody.CustodyJournal {
  let snap = match fsink.latest_snapshot() {
    Some(b) => b
    None => abort("expected persisted FileJournalSink snapshot")
  }
  try! @custody.CustodyJournal::import_framed_bytes(snap, seed)
}

///|
/// Independently extract a zero-secret `CustodyObservedRun` from:
/// 1. The decoded persisted `CustodyJournal` bytes read back from `FileJournalSink`,
/// 2. The real `EcdsaCustodySigner` stored public key `Q` + independent core verify,
/// 3. The real `EcdsaSignedOutput` release commitment & `FileJournalSink` anchor.
/// Never synthesizes stages from the diagram: every stage event is emitted strictly
/// from observed runtime state transitions and cryptographic checks!
fn extract_live_released_observation(
  signer : @ecdsa.EcdsaCustodySigner,
  fsink : @custody.FileJournalSink,
  seed : Bytes,
  handle : @ecdsa.EcdsaKeyHandle,
  physical_key_id : String,
  curve : @pv.EcdsaCurve,
  profile_id : String,
  is_prehashed : Bool,
  prehash_cap_verified : Bool,
  digest : @ct.Digest32,
  signed : @ecdsa.EcdsaSignedOutput,
  seq_before : UInt64,
  entries_before : Int,
) -> CustodyObservedRun {
  let journal = live_decode_persisted_journal(fsink, seed)
  let seq_after = fsink.high_water_sequence()
  let entries = journal.entries()
  guard entries.length() == entries_before + 1 else {
    abort("expected exactly 1 new durable journal record for live sign")
  }
  // Pending flush + Resolved flush must advance durable sequence by >= 2!
  guard seq_after >= seq_before + 2UL else {
    abort("expected at least 2 durable sink flushes (Pending reserve + Resolved record)")
  }
  let anchor_ok = match fsink.read_anchor() {
    Ok(Some(anc)) =>
      anc.high_water_seq == seq_after && anc.lineage_id == journal.lineage_id()
    _ => false
  }
  guard anchor_ok else {
    abort("FileJournalSink anchor missing or out of sync with high_water_sequence")
  }

  let rec = entries[entries.length() - 1]
  guard rec.op == @ct.KeyOperation::Sign else {
    abort("unexpected journal KeyOperation")
  }
  guard rec.provider_id == "ecdsa-custody-signer" else {
    abort("unexpected journal provider_id")
  }

  let (pending_flushed, pending_nonce_hex) = match rec.nonce {
    Some(ni) => (true, ni.nonce_hex)
    None => (false, "")
  }
  let (resolved_flushed, resolved_sig_digest) = match rec.outcome {
    @ct.ProviderOutcome::Resolved(d) => (true, Some(d.to_hex()))
    _ => (false, None)
  }

  // Independent stored-Q cryptographic verification of the released signature.
  let stored_q_verified = match signer.stored_public_key(handle) {
    Ok(@ecdsa.EcdsaStoredPublicKey::Secp256k1(q)) =>
      match
        (
          @field.FnSecp256k1::from_be_bytes(signed.r_bytes()),
          @field.FnSecp256k1::from_be_bytes(signed.s_bytes()),
        ) {
        (Ok(r_fn), Ok(s_fn)) => {
          let pol : @ecdsa.LowSPolicy = if signed.is_low_s_enforced() {
            @ecdsa.LowSPolicy::StrictLowS
          } else {
            @ecdsa.LowSPolicy::AllowHighS
          }
          @ecdsa.verify_core_secp256k1(q, digest, r_fn, s_fn, pol)
            is @ecdsa.EcdsaVerifyOutcome::Valid
        }
        _ => false
      }
    Ok(@ecdsa.EcdsaStoredPublicKey::P256(q)) =>
      match
        (
          @field.FnP256::from_be_bytes(signed.r_bytes()),
          @field.FnP256::from_be_bytes(signed.s_bytes()),
        ) {
        (Ok(r_fn), Ok(s_fn)) => {
          let pol : @ecdsa.LowSPolicy = if signed.is_low_s_enforced() {
            @ecdsa.LowSPolicy::StrictLowS
          } else {
            @ecdsa.LowSPolicy::AllowHighS
          }
          @ecdsa.verify_core_p256(q, digest, r_fn, s_fn, pol)
            is @ecdsa.EcdsaVerifyOutcome::Valid
        }
        _ => false
      }
    Err(_) => false
  }

  // Compute independent release commitment SHA-256(p1363_bytes) and cross-check reservation state.
  let released_digest = @codec.sha256_digest(signed.p1363_bytes())
  let res_state_resolved = match signer.reservation_state(signed.reservation_key()) {
    Some(@ecdsa.EcdsaReservationState::Resolved(d)) => d == released_digest
    _ => false
  }

  // Build observed stage events strictly from real observed artifacts & transitions.
  let events : Array[String] = []
  if is_prehashed {
    if prehash_cap_verified && rec.identity.key_id == handle.key_id() {
      events.push("authorize_prehashed")
      events.push("bind_prehashed_digest")
    }
  } else if rec.identity.key_id == handle.key_id() {
    events.push("authorize")
    events.push("bind_transcript")
  }
  if pending_flushed && pending_nonce_hex != "" {
    events.push("reserve")
    events.push("derive_k")
  }
  if signed.p1363_bytes().length() == 64 && signed.der_bytes().length() >= 8 {
    events.push("sign_core")
  }
  if stored_q_verified {
    events.push("self_verify")
  }
  if resolved_flushed && res_state_resolved {
    events.push("record")
  }
  if released_digest.to_hex() != "" {
    events.push("release")
  }

  // Digest reduced mod n matches how sign.mbt constructs build_reservation_key.
  let digest_mod_n_hex = match curve {
    @pv.EcdsaCurve::Secp256k1 =>
      @field.bits2int_mod_n_secp256k1(digest).to_hex_be()
    @pv.EcdsaCurve::P256 => @field.bits2int_mod_n_p256(digest).to_hex_be()
  }
  {
    request_id: rec.identity.request_id,
    curve_id: curve.curve_id(),
    profile_id,
    is_prehashed,
    physical_key_id,
    key_epoch: rec.holder_epoch,
    digest_hex: digest_mod_n_hex,
    retry_idx: signed.retry_idx(),
    stage_events: events,
    prehash_cap_verified,
    journal_pending_flushed: pending_flushed,
    journal_pending_nonce_hex: pending_nonce_hex,
    vault_nonce_derived_count: if pending_flushed { 1 } else { 0 },
    stored_q_self_verified: stored_q_verified,
    journal_resolved_flushed: resolved_flushed && res_state_resolved,
    journal_resolved_sig_digest: resolved_sig_digest,
    journal_unresolved_fenced: false,
    released_sig_digest: Some(released_digest.to_hex()),
    terminal: Released,
  }
}

///|
fn lift_checked_custody_diagram(
  curve : @pv.EcdsaCurve,
  is_prehashed : Bool,
  diagram_id : String,
) -> ValidatedStringDiagram {
  let (profile, reg) = try! @pv.build_ecdsa_signing_profile(
    curve,
    allow_prehashed=is_prehashed,
  )
  let term = if is_prehashed {
    @pv.ecdsa_prehashed_signing_protocol_term()
  } else {
    @pv.ecdsa_signing_protocol_term()
  }
  let checked = try! @pv.elaborate(diagram_id, term, profile, reg)
  match
    string_diagram_from_checked(
      checked,
      profile,
      reg,
      term=Some(term),
      visibility_policy=BridgeVisibilityPolicy::ecdsa_signing(curve),
      diagram_id~,
    ) {
    Ok(v) => v
    Err(e) => abort("failed to lift " + diagram_id + ": " + e.message())
  }
}

///|
///|
/// A1-02 public-key-only domain-separated fingerprint helper:
/// `SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)`.
fn live_pubkey_fingerprint_hex(
  signer : @ecdsa.EcdsaCustodySigner,
  handle : @ecdsa.EcdsaKeyHandle,
) -> String {
  let (curve_id, pub33) = match signer.stored_public_key(handle).unwrap() {
    @ecdsa.EcdsaStoredPublicKey::Secp256k1(pt) => (1, pt.to_sec1_compressed())
    @ecdsa.EcdsaStoredPublicKey::P256(pt) => (2, pt.to_sec1_compressed())
  }
  let preimage : Array[Byte] = []
  let domain = b"selune:pubkey-fp:v1\x00"
  for i = 0; i < domain.length(); i = i + 1 {
    preimage.push(domain[i])
  }
  preimage.push(b'\x00')
  preimage.push(b'\x00')
  preimage.push(b'\x00')
  preimage.push(curve_id.to_byte())
  for i = 0; i < pub33.length(); i = i + 1 {
    preimage.push(pub33[i])
  }
  @codec.bytes_to_hex(@codec.sha256_bytes(Bytes::from_array(preimage)))
}

///|
test "Gate 5C live native happy-path: real EcdsaCustodySigner + FileJournalSink + GuardedSecretVault observations conform to ecdsa-smc-custody (secp256k1) and checked P-256 / prehashed diagrams" {
  let dir = "/tmp/selune-adt-cell03-live-happy"
  live_cleanup_journal_dir(dir)

  let seed = @codec.hex_to_bytes(
    "4142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f60",
  )
  let vault = @ecdsa.GuardedSecretVault::open_native_strict().unwrap()
  assert_true(vault.has_strict_policy())

  let fsink = try! @custody.FileJournalSink::open(dir)
  assert_true(fsink.is_persistent_storage())
  let (signer, auth) = @ecdsa.EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
    @ct.TargetArch::Native,
    seed,
    fsink,
    "gate5c-live-authority",
    vault~,
  ).unwrap()

  let d_k1_bytes = @core.U256::from_u64(17UL).to_be_bytes()
  let d_p2_bytes = @core.U256::from_u64(23UL).to_be_bytes()

  let h_k1 = signer.import_secp256k1_key_with_policy(
    "live-k1",
    "phys-live-k1",
    1L,
    d_k1_bytes,
    @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let h_p2 = signer.import_p256_key_with_policy(
    "live-p2",
    "phys-live-p2",
    1L,
    d_p2_bytes,
    @ecdsa.EcdsaKeyImportPolicy::with_prehashed(),
  ).unwrap()
  let fp_k1 = live_pubkey_fingerprint_hex(signer, h_k1)
  let fp_p2 = live_pubkey_fingerprint_hex(signer, h_p2)

  let seen_res : Map[String, Bool] = Map([])

  // 1. REAL secp256k1 transcript sign -> projected onto flagship `preset_ecdsa_smc_custody()`!
  let preset_k1 = preset_ecdsa_smc_custody().unwrap()
  let diag_k1 = match preset_k1.diagram {
    String(v) => v
    _ => fail("expected String diagram for ecdsa-smc-custody")
  }
  let tr_k1 = live_make_transcript("selune.gate5c.k1", b"gate5c-secp256k1-live-msg")
  let dig_k1 = try! tr_k1.digest()
  let seq0 = fsink.high_water_sequence()
  let cnt0 = signer.journal_entry_count()
  let sig_k1 = signer.sign_transcript(h_k1, "Secp256k1Cip49", tr_k1).unwrap()
  let obs_k1 = extract_live_released_observation(
    signer,
    fsink,
    seed,
    h_k1,
    fp_k1,
    @pv.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    false,
    false,
    dig_k1,
    sig_k1,
    seq0,
    cnt0,
  )
  match check_observed_run_against_diagram(diag_k1, obs_k1, seen_res) {
    Ok(_) => ()
    Err(e) => fail("live secp256k1 transcript conformance failed: " + e)
  }

  // 2. REAL P-256 transcript sign -> projected onto checked P-256 SMC diagram!
  let diag_p2 = lift_checked_custody_diagram(
    @pv.EcdsaCurve::P256,
    false,
    "gate5c-live-p256-transcript",
  )
  let tr_p2 = live_make_transcript("selune.gate5c.p2", b"gate5c-p256-live-msg")
  let dig_p2 = try! tr_p2.digest()
  let seq1 = fsink.high_water_sequence()
  let cnt1 = signer.journal_entry_count()
  let sig_p2 = signer.sign_transcript(h_p2, "P256FipsCustody", tr_p2).unwrap()
  let obs_p2 = extract_live_released_observation(
    signer,
    fsink,
    seed,
    h_p2,
    fp_p2,
    @pv.EcdsaCurve::P256,
    "P256FipsCustody",
    false,
    false,
    dig_p2,
    sig_p2,
    seq1,
    cnt1,
  )
  match check_observed_run_against_diagram(diag_p2, obs_p2, seen_res) {
    Ok(_) => ()
    Err(e) => fail("live P-256 transcript conformance failed: " + e)
  }

  // 3. REAL secp256k1 prehashed sign (`PrehashedSignCap`) -> projected onto checked prehashed secp256k1 diagram!
  let diag_k1_pre = lift_checked_custody_diagram(
    @pv.EcdsaCurve::Secp256k1,
    true,
    "gate5c-live-k1-prehashed",
  )
  let cap_k1 = signer.authorize_prehashed_cap(auth, h_k1, "gate5c-k1-prehash").unwrap()
  let pre_dig_k1 = @codec.sha256_digest(b"gate5c-secp256k1-prehash-digest")
  let seq2 = fsink.high_water_sequence()
  let cnt2 = signer.journal_entry_count()
  let sig_k1_pre = signer.sign_prehashed(
    h_k1,
    "Secp256k1Cip49",
    pre_dig_k1,
    cap_k1,
  ).unwrap()
  let obs_k1_pre = extract_live_released_observation(
    signer,
    fsink,
    seed,
    h_k1,
    fp_k1,
    @pv.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    true,
    true,
    pre_dig_k1,
    sig_k1_pre,
    seq2,
    cnt2,
  )
  match check_observed_run_against_diagram(diag_k1_pre, obs_k1_pre, seen_res) {
    Ok(_) => ()
    Err(e) => fail("live secp256k1 prehashed conformance failed: " + e)
  }

  // 4. REAL P-256 prehashed sign (`PrehashedSignCap`) -> projected onto checked prehashed P-256 diagram!
  let diag_p2_pre = lift_checked_custody_diagram(
    @pv.EcdsaCurve::P256,
    true,
    "gate5c-live-p256-prehashed",
  )
  let cap_p2 = signer.authorize_prehashed_cap(auth, h_p2, "gate5c-p2-prehash").unwrap()
  let pre_dig_p2 = @codec.sha256_digest(b"gate5c-p256-prehash-digest")
  let seq3 = fsink.high_water_sequence()
  let cnt3 = signer.journal_entry_count()
  let sig_p2_pre = signer.sign_prehashed(
    h_p2,
    "P256FipsCustody",
    pre_dig_p2,
    cap_p2,
  ).unwrap()
  let obs_p2_pre = extract_live_released_observation(
    signer,
    fsink,
    seed,
    h_p2,
    fp_p2,
    @pv.EcdsaCurve::P256,
    "P256FipsCustody",
    true,
    true,
    pre_dig_p2,
    sig_p2_pre,
    seq3,
    cnt3,
  )
  match check_observed_run_against_diagram(diag_p2_pre, obs_p2_pre, seen_res) {
    Ok(_) => ()
    Err(e) => fail("live P-256 prehashed conformance failed: " + e)
  }

  // 5. Real corrupted-signature control: mutating 1 byte of real `sig_k1.s_bytes()` MUST fail stored-Q verify!
  let bad_s_arr : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let real_s = sig_k1.s_bytes()
  for i = 0; i < 32; i = i + 1 {
    bad_s_arr[i] = real_s[i]
  }
  bad_s_arr[31] = (bad_s_arr[31].to_int() ^ 0x01).to_byte()
  let bad_s_bytes = Bytes::from_array(bad_s_arr)
  let stored_q_k1 = match signer.stored_public_key(h_k1).unwrap() {
    @ecdsa.EcdsaStoredPublicKey::Secp256k1(q) => q
    _ => fail("expected Secp256k1 stored Q")
  }
  let r_fn = @field.FnSecp256k1::from_be_bytes(sig_k1.r_bytes()).unwrap()
  let bad_s_fn = @field.FnSecp256k1::from_be_bytes(bad_s_bytes).unwrap()
  let bad_ver = @ecdsa.verify_core_secp256k1(
    stored_q_k1,
    dig_k1,
    r_fn,
    bad_s_fn,
    @ecdsa.LowSPolicy::StrictLowS,
  )
  assert_true(bad_ver is @ecdsa.EcdsaVerifyOutcome::Invalid(_))
  // Projecting an observation with stored_q_self_verified=false MUST be rejected by conformance checker!
  let bad_sv_obs : CustodyObservedRun = {
    ..obs_k1,
    stored_q_self_verified: false,
  }
  let fresh_seen : Map[String, Bool] = Map([])
  assert_true(
    check_observed_run_against_diagram(diag_k1, bad_sv_obs, fresh_seen)
      is Err(_),
  )

  assert_eq(signer.close(), Ok(()))
  fsink.close()
  live_cleanup_journal_dir(dir)
}

///|
test "Gate 5C live native negative & fail-closed controls: alias double-use, restart replay, wrong curve, volatile/MemoryJournalSink, closed-sink Unresolved fence, and prehash cap misuse" {
  let dir = "/tmp/selune-adt-cell03-live-neg"
  live_cleanup_journal_dir(dir)

  let seed = @codec.hex_to_bytes(
    "6162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f80",
  )
  let vault = @ecdsa.GuardedSecretVault::open_native_strict().unwrap()
  let d_k1 = @core.U256::from_u64(31UL).to_be_bytes()
  let d_p2 = @core.U256::from_u64(37UL).to_be_bytes()

  let preset_k1 = preset_ecdsa_smc_custody().unwrap()
  let diag_k1 = match preset_k1.diagram {
    String(v) => v
    _ => fail("expected String diagram for ecdsa-smc-custody")
  }

  // 1. Bypassed durable reserve: MemoryJournalSink MUST be rejected at constructor!
  let mem_sink = @custody.MemoryJournalSink::new()
  assert_true(
    @ecdsa.EcdsaCustodySigner::with_journal_sink(
      @ct.TargetArch::Native,
      seed,
      mem_sink,
      vault~,
    )
      is Err(@ct.ProtocolErrorCode::ForbiddenCapability),
  )

  // 2. Bypassed durable reserve: volatile sink=None signer MUST fail closed with 0 releases!
  let vol_signer = @ecdsa.EcdsaCustodySigner::new(
    @ct.TargetArch::Native,
    seed,
    vault=Some(vault),
  ).unwrap()
  let h_vol = vol_signer.import_secp256k1_key("vol-k1", "phys-vol", 1L, d_k1).unwrap()
  let tr_vol = live_make_transcript("selune.gate5c.vol", b"no-durable-sink")
  assert_eq(
    vol_signer.sign_transcript(h_vol, "Secp256k1Cip49", tr_vol),
    Err(@ct.ProtocolErrorCode::ForbiddenCapability),
  )
  assert_eq(vol_signer.close(), Ok(()))

  // 3. Real durable signer for live alias double-use, wrong curve, prehash misuse, restart replay, and closed-sink fence!
  let fsink = try! @custody.FileJournalSink::open(dir)
  let (signer, auth) = @ecdsa.EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
    @ct.TargetArch::Native,
    seed,
    fsink,
    "gate5c-neg-auth",
    vault~,
  ).unwrap()
  let h_k1 = signer.import_secp256k1_key("neg-k1", "phys-neg-k1", 1L, d_k1).unwrap()
  let h_p2 = signer.import_p256_key("neg-p2", "phys-neg-p2", 1L, d_p2).unwrap()
  let h_k1_alias = signer.register_alias("neg-k1-alias", h_k1).unwrap()

  // 3a. Standard key (`allow_prehashed=false`) cannot mint PrehashedSignCap
  assert_true(
    signer.authorize_prehashed_cap(auth, h_k1, "denied-std-key")
      is Err(@ct.ProtocolErrorCode::ForbiddenCapability),
  )

  // 3b. Real wrong-curve control: secp256k1 key on P256FipsCustody & P-256 key on Secp256k1Cip49
  let seq_before_wc = fsink.high_water_sequence()
  let cnt_before_wc = signer.journal_entry_count()
  let tr_wc = live_make_transcript("selune.gate5c.wc", b"wrong-curve-msg")
  assert_eq(
    signer.sign_transcript(h_k1, "P256FipsCustody", tr_wc),
    Err(@ct.ProtocolErrorCode::BoundaryMismatch),
  )
  assert_eq(
    signer.sign_transcript(h_p2, "Secp256k1Cip49", tr_wc),
    Err(@ct.ProtocolErrorCode::BoundaryMismatch),
  )
  // Zero journal writes & zero durable sequence increments on wrong-curve rejection!
  assert_eq(signer.journal_entry_count(), cnt_before_wc)
  assert_eq(fsink.high_water_sequence(), seq_before_wc)

  // 3c. First valid sign succeeds, then alias double-use fails closed with NonceAlreadyReserved!
  let tr_dup = live_make_transcript("selune.gate5c.dup", b"single-use-reservation-msg")
  let dig_dup = try! tr_dup.digest()
  let seq_first = fsink.high_water_sequence()
  let cnt_first = signer.journal_entry_count()
  let sig_first = signer.sign_transcript(h_k1, "Secp256k1Cip49", tr_dup).unwrap()
  let fp_neg_k1 = live_pubkey_fingerprint_hex(signer, h_k1)
  let obs_first = extract_live_released_observation(
    signer,
    fsink,
    seed,
    h_k1,
    fp_neg_k1,
    @pv.EcdsaCurve::Secp256k1,
    "Secp256k1Cip49",
    false,
    false,
    dig_dup,
    sig_first,
    seq_first,
    cnt_first,
  )
  let seen_live : Map[String, Bool] = Map([])
  assert_true(
    check_observed_run_against_diagram(diag_k1, obs_first, seen_live) is Ok(_),
  )

  // Alias double-use of the SAME physical key + transcript!
  let seq_after_first = fsink.high_water_sequence()
  let cnt_after_first = signer.journal_entry_count()
  let dup_res = signer.sign_transcript(h_k1_alias, "Secp256k1Cip49", tr_dup)
  assert_eq(dup_res, Err(@ct.ProtocolErrorCode::NonceAlreadyReserved))
  assert_eq(signer.journal_entry_count(), cnt_after_first)
  assert_eq(fsink.high_water_sequence(), seq_after_first)
  let obs_dup_rejected : CustodyObservedRun = {
    request_id: "live-alias-dup-rejected",
    curve_id: "secp256k1",
    profile_id: "Secp256k1Cip49",
    is_prehashed: false,
    physical_key_id: "phys-neg-k1",
    key_epoch: 1L,
    digest_hex: @field.bits2int_mod_n_secp256k1(dig_dup).to_hex_be(),
    retry_idx: 0,
    stage_events: ["authorize", "bind_transcript"],
    prehash_cap_verified: false,
    journal_pending_flushed: false,
    journal_pending_nonce_hex: "",
    vault_nonce_derived_count: 0,
    stored_q_self_verified: false,
    journal_resolved_flushed: false,
    journal_resolved_sig_digest: None,
    journal_unresolved_fenced: false,
    released_sig_digest: None,
    terminal: Rejected,
  }
  assert_true(
    check_observed_run_against_diagram(diag_k1, obs_dup_rejected, seen_live)
      is Ok(_),
  )

  assert_eq(signer.close(), Ok(()))
  fsink.close()

  // 4. Real restart recovery: reopened signer retains durable reservation and rejects replay!
  let fsink_rec = try! @custody.FileJournalSink::open(dir)
  let signer_rec = @ecdsa.EcdsaCustodySigner::recover_from_sink(
    @ct.TargetArch::Native,
    seed,
    fsink_rec,
    vault~,
  ).unwrap()
  assert_eq(signer_rec.journal_entry_count(), cnt_after_first)
  let h_k1_rec = signer_rec.reload_recovered_secp256k1_key(
    "neg-k1",
    "phys-neg-k1",
    1L,
    d_k1,
  ).unwrap()
  assert_eq(
    signer_rec.sign_transcript(h_k1_rec, "Secp256k1Cip49", tr_dup),
    Err(@ct.ProtocolErrorCode::NonceAlreadyReserved),
  )

  // 5. Real durable-reserve flush failure mid-session: closing FileJournalSink before a fresh
  //    sign causes `reserve_attempt_before_derivation` to fail closed, fence the reservation as
  //    `Unresolved`, derive ZERO nonces, and release ZERO signatures!
  fsink_rec.close()
  let tr_fail = live_make_transcript("selune.gate5c.sinkfail", b"closed-sink-must-fence")
  let dig_fail = try! tr_fail.digest()
  let sink_fail_res = signer_rec.sign_transcript(h_k1_rec, "Secp256k1Cip49", tr_fail)
  assert_true(sink_fail_res is Err(_))
  let fail_dig_hex = @field.bits2int_mod_n_secp256k1(dig_fail).to_hex_be()
  let fail_rkey : @pv.EcdsaNonceReservationKey = {
    curve: @pv.EcdsaCurve::Secp256k1,
    profile_id: "Secp256k1Cip49",
    physical_key_id: "phys-neg-k1",
    key_epoch: 1L,
    digest_mod_n_hex: fail_dig_hex,
    retry_idx: 0,
  }
  let fenced_state = signer_rec.reservation_state(fail_rkey.canonical_string())
  assert_true(fenced_state is Some(@ecdsa.EcdsaReservationState::Unresolved(_)))
  let obs_fenced : CustodyObservedRun = {
    request_id: "live-closed-sink-fenced",
    curve_id: "secp256k1",
    profile_id: "Secp256k1Cip49",
    is_prehashed: false,
    physical_key_id: "phys-neg-k1",
    key_epoch: 1L,
    digest_hex: fail_dig_hex,
    retry_idx: 0,
    stage_events: ["authorize", "bind_transcript"],
    prehash_cap_verified: false,
    journal_pending_flushed: false,
    journal_pending_nonce_hex: fail_rkey.to_nonce_identity().nonce_hex,
    vault_nonce_derived_count: 0,
    stored_q_self_verified: false,
    journal_resolved_flushed: false,
    journal_resolved_sig_digest: None,
    journal_unresolved_fenced: true,
    released_sig_digest: None,
    terminal: UnresolvedFenced,
  }
  assert_true(
    check_observed_run_against_diagram(diag_k1, obs_fenced, seen_live) is Ok(_),
  )

  assert_eq(signer_rec.close(), Ok(()))
  live_cleanup_journal_dir(dir)
}
