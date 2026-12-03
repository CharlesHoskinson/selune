// Unified KeyProvider wrapping SoftwareSimulated and SimulatedTokenBackend
// adapters behind identical opaque KeyHandle, mandatory DurableJournalSink
// with read-back anchor verification, keyed hash-chained lineage snapshots,
// canonical intent-digest binding, and capability boundaries.
// Covers SCR-001, SCR-015, SCR-022, SCR-035, RB-17, and RB-18.

///|
priv struct KeySlot {
  mut generation : Int64
  mut live : Bool
  mut custody_policy : KeyCustodyPolicy
  physical_key_hex : String
  secret : FixedArray[Byte]
}

///|
/// Unified key custody provider enforcing opaque handles, non-exportable custody,
/// canonical intent binding, mandatory fail-closed durable journal persistence with
/// read-back anchor verification, keyed hash-chained snapshots, policy/capability
/// separation, rotation/revocation, and isolated secret-provider capacity scheduling
/// (`SCR-001`, `SCR-015`, `SCR-022`, `SCR-035`).
pub struct KeyProvider {
  priv provider_id : String
  priv signer_instance_id : String
  priv backend : ProviderBackendKind
  priv mut session_state : ProviderSessionState
  priv mut next_generation : Int64
  priv slots : Array[KeySlot]
  priv journal : CustodyJournal
  priv sink : &DurableJournalSink?
  priv audit_events : Array[AuditEvent]
  priv mut fenced_ambiguous_reason : String?
}

///|
fn validate_simulated_token_profile(
  profile : SimulatedTokenProfile,
) -> Unit raise CustodyError {
  if profile.token_label.length() == 0 || profile.slot_id < 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_simulated_token_profile",
    )
  }
  if profile.cka_extractable || !profile.cka_sensitive {
    raise CustodyRejected(
      code=@crypto_types.ExportForbidden,
      key_id="",
      request_id="",
      reason="token_profile_must_enforce_sensitive_non_extractable",
    )
  }
}

///|
fn validate_32byte_nonzero_seed(
  seed : Bytes,
  key_id : String,
) -> Unit raise CustodyError {
  if seed.length() != 32 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id~,
      request_id="",
      reason="entropy_seed_must_be_32_bytes",
    )
  }
  let mut acc = 0
  for i = 0; i < 32; i = i + 1 {
    acc = acc | seed[i].to_int()
  }
  if acc == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id~,
      request_id="",
      reason="entropy_seed_must_be_nonzero",
    )
  }
}

///|
fn backend_auth_label(backend : ProviderBackendKind) -> String {
  match backend {
    SoftwareSimulated => "SoftwareSimulated"
    SimulatedTokenBackend(p) =>
      "SimulatedTokenBackend:" +
      p.slot_id.to_string() +
      ":" +
      p.token_label +
      ":" +
      p.mechanism.label()
  }
}

///|
/// Derives the keyed 32-byte HMAC-SHA256 journal authentication key from a 32-byte
/// non-zero secret seed (`RB-17`). NEVER uses a public constant or unkeyed SHA-256.
fn derive_journal_auth_key_from_seed(
  provider_id : String,
  signer_instance_id : String,
  backend : ProviderBackendKind,
  seed : Bytes,
) -> FixedArray[Byte] raise CustodyError {
  validate_32byte_nonzero_seed(seed, "")
  let key_material = bytes_to_fixed(seed)
  let ctx = concat_chunks([
    @utf8.encode("selune:custody:journal-auth-key:v3:"),
    length_prefixed(@utf8.encode(provider_id)),
    length_prefixed(@utf8.encode(signer_instance_id)),
    length_prefixed(@utf8.encode(backend_auth_label(backend))),
  ])
  let derived = hmac_sha256_internal(key_material, ctx)
  zeroize_fixed(key_material)
  derived
}

///|
/// Derives a journal MAC key for a NEW provider: uses caller's 32-byte secret `auth_seed`
/// if provided, otherwise generates a fresh 32-byte OS CSPRNG key (`getrandom(32)` on native;
/// fails closed with `missing_journal_auth_seed` on non-native targets) (`RB-17`).
fn derive_journal_auth_key_for_new(
  provider_id : String,
  signer_instance_id : String,
  backend : ProviderBackendKind,
  auth_seed : Bytes?,
) -> FixedArray[Byte] raise CustodyError {
  let effective_seed = match auth_seed {
    Some(seed) => seed
    None => platform_csprng_32()
  }
  derive_journal_auth_key_from_seed(
    provider_id, signer_instance_id, backend, effective_seed,
  )
}

///|
/// Derives a journal MAC key for snapshot import: ALWAYS requires an explicit 32-byte
/// non-zero `auth_seed` and fails closed with `missing_journal_auth_seed` when `None` (`RB-17`).
fn derive_journal_auth_key_for_import(
  provider_id : String,
  signer_instance_id : String,
  backend : ProviderBackendKind,
  auth_seed : Bytes?,
) -> FixedArray[Byte] raise CustodyError {
  match auth_seed {
    Some(seed) =>
      derive_journal_auth_key_from_seed(
        provider_id, signer_instance_id, backend, seed,
      )
    None =>
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id="",
        request_id="",
        reason="missing_journal_auth_seed",
      )
  }
}

///|
/// Provider-side guard refusing fresh initialization on an already-initialized or
/// corrupted sink (`RB-17` Probe D + fail-closed `read_anchor`).
fn ensure_sink_uninitialized(
  sink : &DurableJournalSink,
) -> Unit raise CustodyError {
  match sink.read_anchor() {
    Err(err) => raise err
    Ok(Some(_)) =>
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="sink_already_initialized_use_import_journal_snapshot",
      )
    Ok(None) =>
      if sink.high_water_sequence() > 0UL || sink.latest_snapshot() is Some(_) {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="sink_already_initialized_use_import_journal_snapshot",
        )
      }
  }
}

///|
/// Creates an in-process software-simulated custody provider backed by a mandatory
/// uninitialized `DurableJournalSink` (`RB-17`, `RB-18`).
/// When `auth_seed` is `None`, generates an ephemeral 32-byte OS CSPRNG MAC key on native
/// (and fails closed with `missing_journal_auth_seed` on non-native targets).
pub fn KeyProvider::new_software(
  provider_id : String,
  signer_instance_id : String,
  sink : &DurableJournalSink,
  auth_seed~ : Bytes? = None,
) -> KeyProvider raise CustodyError {
  if provider_id.length() == 0 ||
    signer_instance_id.length() == 0 ||
    contains_wire_delimiter(provider_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_provider_or_signer_id",
    )
  }
  ensure_sink_uninitialized(sink)
  let auth_key = derive_journal_auth_key_for_new(
    provider_id,
    signer_instance_id,
    SoftwareSimulated,
    auth_seed,
  )
  let lineage = generate_lineage_id(provider_id, signer_instance_id, auth_seed)
  let journal = CustodyJournal::new_authenticated(lineage, auth_key)
  zeroize_fixed(auth_key)
  {
    provider_id,
    signer_instance_id,
    backend: SoftwareSimulated,
    session_state: Online,
    next_generation: 1L,
    slots: [],
    journal,
    sink: Some(sink),
    audit_events: [],
    fenced_ambiguous_reason: None,
  }
}

///|
/// Creates an in-process software-simulated token provider modeling PKCS#11 session
/// login and `CKA_SENSITIVE`/`!CKA_EXTRACTABLE` policies (`RB-18`).
/// Explicitly software-simulated (`is_hardware_backed == false`); starts in `LoggedOut`
/// state until `token_login` authenticates the session.
pub fn KeyProvider::new_simulated_token(
  provider_id : String,
  signer_instance_id : String,
  profile : SimulatedTokenProfile,
  sink : &DurableJournalSink,
  auth_seed~ : Bytes? = None,
) -> KeyProvider raise CustodyError {
  if provider_id.length() == 0 ||
    signer_instance_id.length() == 0 ||
    contains_wire_delimiter(provider_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_provider_or_signer_id",
    )
  }
  validate_simulated_token_profile(profile)
  ensure_sink_uninitialized(sink)
  let backend = SimulatedTokenBackend(profile)
  let auth_key = derive_journal_auth_key_for_new(
    provider_id, signer_instance_id, backend, auth_seed,
  )
  let lineage = generate_lineage_id(provider_id, signer_instance_id, auth_seed)
  let journal = CustodyJournal::new_authenticated(lineage, auth_key)
  zeroize_fixed(auth_key)
  {
    provider_id,
    signer_instance_id,
    backend,
    session_state: LoggedOut,
    next_generation: 1L,
    slots: [],
    journal,
    sink: Some(sink),
    audit_events: [],
    fenced_ambiguous_reason: None,
  }
}

///|
/// Restores a provider after process/device restart from a V3 keyed hash-chained
/// journal snapshot (`RB-17`, `SCR-022`, `SCR-035`).
///
/// Enforces:
/// - Mandatory 32-byte non-zero secret `auth_seed` (fails closed with `missing_journal_auth_seed` when `None`).
/// - Constant-time keyed `HMAC-SHA256` authentication under the derived key (rejects hand edits & Probe CF).
/// - Magic header, version, exact counts, END marker, and zero duplicate records.
/// - Rollback & fork resistance against `sink.read_anchor()` (fails closed on sink I/O/parse error).
/// - Read-back anchor verification after persisting recovered/promoted state to `sink`.
pub fn KeyProvider::import_journal_snapshot(
  provider_id : String,
  signer_instance_id : String,
  backend : ProviderBackendKind,
  snapshot_bytes : Bytes,
  sink : &DurableJournalSink,
  auth_seed~ : Bytes? = None,
) -> KeyProvider raise CustodyError {
  if provider_id.length() == 0 ||
    signer_instance_id.length() == 0 ||
    contains_wire_delimiter(provider_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_provider_or_signer_id",
    )
  }
  let initial_session : ProviderSessionState = match backend {
    SoftwareSimulated => Online
    SimulatedTokenBackend(profile) => {
      validate_simulated_token_profile(profile)
      LoggedOut
    }
  }
  let auth_key = derive_journal_auth_key_for_import(
    provider_id, signer_instance_id, backend, auth_seed,
  )
  let sink_anchor = match sink.read_anchor() {
    Ok(a) => a
    Err(err) => {
      zeroize_fixed(auth_key)
      raise err
    }
  }
  let sink_hw = sink.high_water_sequence()
  if sink_anchor is None && sink_hw > 0UL {
    zeroize_fixed(auth_key)
    raise CustodyRejected(
      code=@crypto_types.UnresolvedProviderOutcome,
      key_id="",
      request_id="",
      reason="sink_anchor_missing_with_nonzero_high_water",
    )
  }
  let journal_res : Result[(CustodyJournal, AuthenticatedCompactionProof), CustodyError] = Ok(
    CustodyJournal::import_framed_bytes_authenticated_with_proof(
      snapshot_bytes,
      auth_key,
      expected_anchor=sink_anchor,
      min_high_water_seq=sink_hw,
    ),
  ) catch {
    err => Err(err)
  }
  zeroize_fixed(auth_key)
  let (journal, compaction_proof) = match journal_res {
    Ok(pair) => pair
    Err(err) => raise err
  }
  let prov : KeyProvider = {
    provider_id,
    signer_instance_id,
    backend,
    session_state: initial_session,
    next_generation: 1L,
    slots: [],
    journal,
    sink: Some(sink),
    audit_events: [],
    fenced_ambiguous_reason: None,
  }
  let promoted = prov.journal.promote_pending_to_unresolved()
  if promoted > 0 {
    prov.flush_journal_fail_closed("", "")
  } else {
    let need_anchor_sync = match sink_anchor {
      None => true
      Some(a) =>
        prov.journal.sequence_u64() > a.high_water_seq ||
        (sink.is_persistent_storage() &&
          (!prov.journal.wal_records.is_empty() ||
            prov.journal.has_superseded_wal_binding))
    }
    if need_anchor_sync {
      let snap_digest = sha256_digest32(snapshot_bytes)
      let seq = prov.journal.sequence_u64()
      match
        with_authenticated_compaction_proof(compaction_proof, fn() {
          sink.persist_snapshot(snapshot_bytes, seq)
        }) {
        Ok(_) => ()
        Err(err) => raise err
      }
      let expected : DurableAnchor = {
        lineage_id: prov.journal.lineage_id(),
        high_water_seq: seq,
        last_snapshot_digest: snap_digest,
      }
      match sink.read_anchor() {
        Ok(Some(actual)) if actual == expected => ()
        Ok(_) =>
          raise CustodyRejected(
            code=@crypto_types.UnresolvedProviderOutcome,
            key_id="",
            request_id="",
            reason="sink_readback_anchor_mismatch",
          )
        Err(err) => raise err
      }
    }
  }
  prov
}

///|
pub fn KeyProvider::provider_id(self : KeyProvider) -> String {
  self.provider_id
}

///|
pub fn KeyProvider::signer_instance_id(self : KeyProvider) -> String {
  self.signer_instance_id
}

///|
pub fn KeyProvider::journal_lineage_id(self : KeyProvider) -> String {
  self.journal.lineage_id()
}

///|
pub fn KeyProvider::current_anchor(
  self : KeyProvider,
) -> DurableAnchor? raise CustodyError {
  match self.sink {
    Some(s) =>
      match s.read_anchor() {
        Ok(a) => a
        Err(err) => raise err
      }
    None => None
  }
}

///|
pub fn KeyProvider::session_state(self : KeyProvider) -> ProviderSessionState {
  self.session_state
}

///|
pub fn KeyProvider::journal_seq(self : KeyProvider) -> Int64 {
  self.journal.seq()
}

///|
pub fn KeyProvider::journal_sequence_u64(self : KeyProvider) -> UInt64 {
  self.journal.sequence_u64()
}

///|
pub fn KeyProvider::unresolved_count(self : KeyProvider) -> Int32 {
  self.journal.unresolved_count()
}

///|
pub fn KeyProvider::lookup_journal_request(
  self : KeyProvider,
  request_id : String,
) -> JournalRecord? {
  self.journal.lookup_request(request_id)
}

///|
/// Exports a V3 keyed hash-chained UTF-8 byte snapshot of the durable journal (`RB-17`).
pub fn KeyProvider::export_journal_snapshot(self : KeyProvider) -> Bytes {
  self.journal.export_framed_bytes()
}

///|
/// Exports the V3 keyed hash-chained journal snapshot as text for inspection/redaction audits.
pub fn KeyProvider::export_journal_snapshot_text(self : KeyProvider) -> String {
  self.journal.export_framed_text()
}

///|
/// Synchronizes any persisted `Unresolved` post-dispatch entries in this provider's
/// journal into `scheduler` after a restart so secret-provider capacity stays reserved.
pub fn KeyProvider::sync_unresolved_reservations(
  self : KeyProvider,
  scheduler : IsolatedCapacityScheduler,
) -> Unit {
  scheduler.sync_unresolved_from_journal(self.journal)
}

///|
pub fn KeyProvider::audit_log(self : KeyProvider) -> Array[AuditEvent] {
  self.audit_events.copy()
}

///|
/// Persists the next keyed hash-chained WAL delta or checkpoint snapshot through
/// `CustodyJournal::flush_to_sink` (qualified O(1) WAL path + automatic compaction +
/// immediate read-back anchor verification, `RB-17`, `V032-H-029`).
fn KeyProvider::flush_journal_fail_closed(
  self : KeyProvider,
  key_id : String,
  request_id : String,
) -> Unit raise CustodyError {
  match self.fenced_ambiguous_reason {
    Some(reason) =>
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id~,
        request_id~,
        reason="provider_fenced_after_ambiguous_commit:" + reason,
      )
    None => ()
  }
  match self.sink {
    None =>
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id~,
        request_id~,
        reason="missing_durable_journal_sink",
      )
    Some(s) => {
      let flush_res : Result[Unit, CustodyError] = try {
        self.journal.flush_to_sink(s, key_id~, request_id~)
        Ok(())
      } catch {
        err => Err(err)
      }
      match flush_res {
        Ok(_) => ()
        Err(err) => {
          if is_ambiguous_journal_sink_error(err) ||
            self.journal.is_ambiguous_io_fenced() {
            self.fenced_ambiguous_reason = Some(err.safe_summary())
          }
          raise err
        }
      }
    }
  }
}

///|
/// Opens an authenticated simulated-token session without logging any PIN material.
pub fn KeyProvider::token_login(
  self : KeyProvider,
  pin_verified : Bool,
) -> Unit raise CustodyError {
  match self.backend {
    SoftwareSimulated => {
      self.session_state = Online
      return
    }
    SimulatedTokenBackend(_) => ()
  }
  if !pin_verified {
    self.record_audit(
      "token_login_denied",
      "",
      0L,
      "",
      @crypto_types.ForbiddenCapability,
      "pin_not_verified",
    )
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="simulated_token_login_failed",
    )
  }
  self.session_state = Online
  self.record_audit(
    "token_login",
    "",
    0L,
    "",
    @crypto_types.Ok,
    "simulated_token_session_online",
  )
}

///|
pub fn KeyProvider::token_logout(self : KeyProvider) -> Unit {
  self.session_state = LoggedOut
  self.record_audit(
    "token_logout",
    "",
    0L,
    "",
    @crypto_types.Ok,
    "simulated_token_session_logged_out",
  )
}

///|
/// Documents the explicit provider and attestation trust posture (`SCR-022`, `RB-18`).
/// Explicitly declares `is_hardware_backed: false` for both software-simulated backends.
pub fn KeyProvider::trust_profile(self : KeyProvider) -> ProviderTrustProfile {
  match self.backend {
    SoftwareSimulated =>
      {
        provider_id: self.provider_id,
        backend: SoftwareSimulated,
        is_hardware_backed: false,
        secret_residency: "in_process_software_simulated_slot_table_non_exportable",
        attestation_trust_root: "host_process_software_simulation_no_hardware_hsm",
        non_exportable_enforced: true,
        durable_journal_required: true,
        zeroization_claim: "best_effort_slot_overwrite_on_rotate_revoke_close",
        timing_side_channel_claim: "NOT_CLAIMED (in-process software simulation; native CT gate required per SCR-002)",
      }
    SimulatedTokenBackend(p) =>
      {
        provider_id: self.provider_id,
        backend: SimulatedTokenBackend(p),
        is_hardware_backed: false,
        secret_residency: "in_process_software_simulated_token_slot_table:" +
        p.token_label,
        attestation_trust_root: "software_simulated_token_model_no_hardware_hsm:slot_" +
        p.slot_id.to_string() +
        "_" +
        p.mechanism.label(),
        non_exportable_enforced: p.cka_sensitive && !p.cka_extractable,
        durable_journal_required: true,
        zeroization_claim: "best_effort_slot_overwrite_on_rotate_revoke_close",
        timing_side_channel_claim: "NOT_CLAIMED (in-process software token simulation; real hardware PKCS#11 token + SCR-002 receipt required for production HSM claims)",
      }
  }
}

///|
fn KeyProvider::record_audit(
  self : KeyProvider,
  action : String,
  key_id : String,
  key_epoch : Int64,
  request_id : String,
  outcome_code : @crypto_types.ProtocolErrorCode,
  detail : String,
) -> Unit {
  self.audit_events.push({
    seq: self.audit_events.length() + 1,
    provider_id: self.provider_id,
    action,
    key_id,
    key_epoch,
    request_id,
    outcome_code,
    detail,
  })
}

///|
fn KeyProvider::ensure_online(
  self : KeyProvider,
  key_id : String,
  request_id : String,
) -> Unit raise CustodyError {
  match self.session_state {
    Online => ()
    LoggedOut => {
      self.record_audit(
        "session_logged_out",
        key_id,
        0L,
        request_id,
        @crypto_types.ForbiddenCapability,
        "simulated_token_session_logged_out",
      )
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id~,
        request_id~,
        reason="provider_session_logged_out",
      )
    }
    Unavailable(reason) => {
      self.record_audit(
        "session_unavailable",
        key_id,
        0L,
        request_id,
        @crypto_types.ForbiddenCapability,
        reason,
      )
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id~,
        request_id~,
        reason="provider_unavailable:" + reason,
      )
    }
    SessionFailed(reason) => {
      self.record_audit(
        "session_failed",
        key_id,
        0L,
        request_id,
        @crypto_types.UnresolvedProviderOutcome,
        reason,
      )
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id~,
        request_id~,
        reason="provider_session_failed:" + reason,
      )
    }
  }
}

///|
fn KeyProvider::validate_custody_policy_for_install(
  self : KeyProvider,
  custody_policy : KeyCustodyPolicy,
  physical_key_hex~ : String? = None,
) -> Unit raise CustodyError {
  let pol = custody_policy.policy
  if pol.key_id.length() == 0 || contains_wire_delimiter(pol.key_id) {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id=pol.key_id,
      request_id="",
      reason="invalid_key_id",
    )
  }
  if pol.key_epoch <= 0L || custody_policy.key_version <= 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id=pol.key_id,
      request_id="",
      reason="non_positive_epoch_or_version",
    )
  }
  if pol.exportable {
    self.record_audit(
      "exportable_policy_rejected",
      pol.key_id,
      pol.key_epoch,
      "",
      @crypto_types.ExportForbidden,
      "exportable_keys_forbidden_in_custody",
    )
    raise CustodyRejected(
      code=@crypto_types.ExportForbidden,
      key_id=pol.key_id,
      request_id="",
      reason="exportable_policy_forbidden",
    )
  }
  if pol.revoked {
    raise CustodyRejected(
      code=@crypto_types.RevokedKey,
      key_id=pol.key_id,
      request_id="",
      reason="cannot_install_revoked_key",
    )
  }
  match self.backend {
    SoftwareSimulated => ()
    SimulatedTokenBackend(profile) =>
      if !profile.mechanism.matches_suite(pol.suite) {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id=pol.key_id,
          request_id="",
          reason="simulated_token_mechanism_suite_mismatch",
        )
      }
  }
  // Enforce persisted revocation (bound to BOTH key_id AND key-material
  // cryptographic fingerprint) and epoch monotonicity across restart.
  match physical_key_hex {
    Some(phys_hex) =>
      if self.journal.is_physical_key_revoked(phys_hex) {
        self.record_audit(
          "revoked_key_material_rejected",
          pol.key_id,
          pol.key_epoch,
          "",
          @crypto_types.RevokedKey,
          "key_material_revoked_in_durable_journal",
        )
        raise CustodyRejected(
          code=@crypto_types.RevokedKey,
          key_id=pol.key_id,
          request_id="",
          reason="key_material_revoked_in_durable_journal",
        )
      }
    None => ()
  }
  match self.journal.lookup_key_meta(pol.key_id) {
    Some(meta) => {
      if meta.revoked {
        raise CustodyRejected(
          code=@crypto_types.RevokedKey,
          key_id=pol.key_id,
          request_id="",
          reason="key_revoked_in_durable_journal",
        )
      }
      if pol.key_epoch < meta.current_epoch {
        raise CustodyRejected(
          code=@crypto_types.StaleKeyHandle,
          key_id=pol.key_id,
          request_id="",
          reason="key_epoch_older_than_durable_journal",
        )
      }
    }
    None => ()
  }
}

///|
fn KeyProvider::install_slot(
  self : KeyProvider,
  custody_policy : KeyCustodyPolicy,
  secret : FixedArray[Byte],
  action_label : String,
) -> KeyHandle raise CustodyError {
  let physical_key_hex = physical_key_fingerprint(secret).to_hex()
  if self.journal.is_physical_key_revoked(physical_key_hex) {
    zeroize_fixed(secret)
    self.record_audit(
      "revoked_key_material_rejected",
      custody_policy.policy.key_id,
      custody_policy.policy.key_epoch,
      "",
      @crypto_types.RevokedKey,
      "key_material_revoked_in_durable_journal",
    )
    raise CustodyRejected(
      code=@crypto_types.RevokedKey,
      key_id=custody_policy.policy.key_id,
      request_id="",
      reason="key_material_revoked_in_durable_journal",
    )
  }
  let saved_journal = self.journal.capture_rollback_token()
  self.journal.upsert_key_meta(
    custody_policy.policy.key_id,
    physical_key_hex,
    custody_policy.policy.key_epoch,
    false,
  )
  let persist_res : Result[Unit, CustodyError] = try {
    self.flush_journal_fail_closed(custody_policy.policy.key_id, "")
    Ok(())
  } catch {
    err => Err(err)
  }
  match persist_res {
    Err(err) => {
      if !is_ambiguous_journal_sink_error(err) &&
        !self.journal.is_ambiguous_io_fenced() {
        self.journal.restore_rollback_token(saved_journal)
      }
      zeroize_fixed(secret)
      raise err
    }
    Ok(_) => ()
  }
  let slot_id = self.slots.length()
  let generation = self.next_generation
  self.next_generation = self.next_generation + 1L
  self.slots.push({
    generation,
    live: true,
    custody_policy,
    physical_key_hex,
    secret,
  })
  self.record_audit(
    action_label,
    custody_policy.policy.key_id,
    custody_policy.policy.key_epoch,
    "",
    @crypto_types.Ok,
    "handle_issued",
  )
  {
    provider_id: self.provider_id,
    slot_id,
    generation,
    key_id: custody_policy.policy.key_id,
    key_epoch: custody_policy.policy.key_epoch,
  }
}

///|
/// Creates a fresh custody key inside the provider and returns an opaque `KeyHandle`.
/// Requires a non-all-zero 32-byte `entropy_seed` (`RB-18`) and persists metadata
/// fail-closed to the durable sink (`RB-17`). Raw secret material never leaves custody (`SCR-001`).
pub fn KeyProvider::create_key(
  self : KeyProvider,
  custody_policy : KeyCustodyPolicy,
  entropy_seed : Bytes,
) -> KeyHandle raise CustodyError {
  self.ensure_online(custody_policy.policy.key_id, "")
  self.validate_custody_policy_for_install(custody_policy)
  validate_32byte_nonzero_seed(entropy_seed, custody_policy.policy.key_id)
  for s in self.slots {
    if s.live && s.custody_policy.policy.key_id == custody_policy.policy.key_id {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id=custody_policy.policy.key_id,
        request_id="",
        reason="key_id_already_active_use_rotate",
      )
    }
  }
  let material_input = concat_chunks([
    @utf8.encode("selune:custody:keygen:v2:"),
    length_prefixed(@utf8.encode(self.provider_id)),
    length_prefixed(@utf8.encode(custody_policy.policy.key_id)),
    encode_i64_be(custody_policy.policy.key_epoch),
    length_prefixed(entropy_seed),
  ])
  let secret = sha256_bytes(material_input)
  self.install_slot(custody_policy, secret, "create_key")
}

///|
/// Distinct provider-owned path for importing key material (`SCR-001`).
/// Consumes and zeroizes the write-only `KeyImportEnvelope` after installing into the slot.
pub fn KeyProvider::import_key_material(
  self : KeyProvider,
  authority : ProviderImportAuthority,
  envelope : KeyImportEnvelope,
) -> KeyHandle raise CustodyError {
  if authority.provider_id != self.provider_id {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id=envelope.custody_policy.policy.key_id,
      request_id="",
      reason="import_authority_provider_mismatch",
    )
  }
  self.ensure_online(envelope.custody_policy.policy.key_id, "")
  let mut nonzero = 0
  for i = 0; i < envelope.raw_material.length(); i = i + 1 {
    nonzero = nonzero | envelope.raw_material[i].to_int()
  }
  if nonzero == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id=envelope.custody_policy.policy.key_id,
      request_id="",
      reason="all_zero_key_material_rejected",
    )
  }
  let candidate_phys = physical_key_fingerprint(envelope.raw_material).to_hex()
  let validate_res : Result[Unit, CustodyError] = try {
    self.validate_custody_policy_for_install(
      envelope.custody_policy,
      physical_key_hex=Some(candidate_phys),
    )
    Ok(())
  } catch {
    err => Err(err)
  }
  match validate_res {
    Err(err) => {
      zeroize_fixed(envelope.raw_material)
      raise err
    }
    Ok(_) => ()
  }
  for s in self.slots {
    if s.live &&
      s.custody_policy.policy.key_id == envelope.custody_policy.policy.key_id {
      zeroize_fixed(envelope.raw_material)
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id=envelope.custody_policy.policy.key_id,
        request_id="",
        reason="key_id_already_active_use_rotate",
      )
    }
  }
  let copied : FixedArray[Byte] = FixedArray::make(
    envelope.raw_material.length(),
    b'\x00',
  )
  for i = 0; i < envelope.raw_material.length(); i = i + 1 {
    copied[i] = envelope.raw_material[i]
  }
  // Best-effort zeroize the transient import envelope once absorbed into the provider slot.
  zeroize_fixed(envelope.raw_material)
  self.install_slot(envelope.custody_policy, copied, "import_key_material")
}

///|
fn KeyProvider::resolve_slot_index(
  self : KeyProvider,
  handle : KeyHandle,
  request_id : String,
) -> Int32 raise CustodyError {
  if handle.provider_id != self.provider_id {
    self.record_audit(
      "handle_provider_mismatch",
      handle.key_id,
      handle.key_epoch,
      request_id,
      @crypto_types.ForbiddenCapability,
      "cross_provider_handle_rejected",
    )
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id=handle.key_id,
      request_id~,
      reason="handle_belongs_to_different_provider",
    )
  }
  if handle.slot_id < 0 || handle.slot_id >= self.slots.length() {
    raise CustodyRejected(
      code=@crypto_types.StaleKeyHandle,
      key_id=handle.key_id,
      request_id~,
      reason="handle_slot_out_of_range",
    )
  }
  let slot = self.slots[handle.slot_id]
  if slot.custody_policy.policy.revoked {
    self.record_audit(
      "revoked_key_rejected",
      handle.key_id,
      handle.key_epoch,
      request_id,
      @crypto_types.RevokedKey,
      "key_revoked",
    )
    raise CustodyRejected(
      code=@crypto_types.RevokedKey,
      key_id=handle.key_id,
      request_id~,
      reason="key_has_been_revoked",
    )
  }
  if !slot.live ||
    slot.generation != handle.generation ||
    slot.custody_policy.policy.key_epoch != handle.key_epoch {
    self.record_audit(
      "stale_handle_rejected",
      handle.key_id,
      handle.key_epoch,
      request_id,
      @crypto_types.StaleKeyHandle,
      "handle_retired_or_rotated",
    )
    raise CustodyRejected(
      code=@crypto_types.StaleKeyHandle,
      key_id=handle.key_id,
      request_id~,
      reason="handle_is_stale_or_closed",
    )
  }
  if self.journal.is_physical_key_revoked(slot.physical_key_hex) {
    self.record_audit(
      "revoked_key_material_rejected",
      handle.key_id,
      handle.key_epoch,
      request_id,
      @crypto_types.RevokedKey,
      "key_material_revoked_in_journal",
    )
    raise CustodyRejected(
      code=@crypto_types.RevokedKey,
      key_id=handle.key_id,
      request_id~,
      reason="key_material_revoked_in_journal",
    )
  }
  match self.journal.lookup_key_meta(handle.key_id) {
    Some(meta) => {
      if meta.revoked {
        raise CustodyRejected(
          code=@crypto_types.RevokedKey,
          key_id=handle.key_id,
          request_id~,
          reason="key_revoked_in_journal",
        )
      }
      if handle.key_epoch < meta.current_epoch {
        raise CustodyRejected(
          code=@crypto_types.StaleKeyHandle,
          key_id=handle.key_id,
          request_id~,
          reason="handle_epoch_superseded",
        )
      }
    }
    None => ()
  }
  handle.slot_id
}

///|
/// Explicitly denies raw secret key export for every custody handle (`SCR-001`, `SCR-022`).
pub fn KeyProvider::request_export(
  self : KeyProvider,
  handle : KeyHandle,
) -> Bytes raise CustodyError {
  self.record_audit(
    "export_denied",
    handle.key_id,
    handle.key_epoch,
    "",
    @crypto_types.ExportForbidden,
    "non_exportable_custody_policy",
  )
  raise CustodyRejected(
    code=@crypto_types.ExportForbidden,
    key_id=handle.key_id,
    request_id="",
    reason="raw_key_export_forbidden",
  )
}

///|
/// Rotates an active key to `key_epoch + 1`, retires and zeroizes the old slot,
/// requires a non-all-zero 32-byte `rotation_seed` (`RB-18`), and persists fail-closed
/// to the durable sink (`RB-17`). Any subsequent use of `old_handle` fails with `StaleKeyHandle`.
pub fn KeyProvider::rotate_key(
  self : KeyProvider,
  old_handle : KeyHandle,
  rotation_seed : Bytes,
) -> KeyHandle raise CustodyError {
  self.ensure_online(old_handle.key_id, "")
  let idx = self.resolve_slot_index(old_handle, "")
  validate_32byte_nonzero_seed(rotation_seed, old_handle.key_id)
  let old_slot = self.slots[idx]
  let new_epoch = old_slot.custody_policy.policy.key_epoch + 1L
  let new_policy : KeyCustodyPolicy = {
    ..old_slot.custody_policy,
    policy: { ..old_slot.custody_policy.policy, key_epoch: new_epoch, },
    key_version: old_slot.custody_policy.key_version + 1,
  }
  let derived_input = concat_chunks([
    @utf8.encode("selune:custody:rotate:v2:"),
    length_prefixed(@utf8.encode(self.provider_id)),
    length_prefixed(@utf8.encode(new_policy.policy.key_id)),
    encode_i64_be(new_epoch),
    length_prefixed(@utf8.encode(old_slot.physical_key_hex)),
    length_prefixed(rotation_seed),
  ])
  let new_secret = sha256_bytes(derived_input)

  // Install new slot & persist fail-closed BEFORE retiring old slot
  let new_handle = self.install_slot(new_policy, new_secret, "rotate_key")

  // Retire and best-effort zeroize the old slot
  zeroize_fixed(old_slot.secret)
  old_slot.live = false
  old_slot.generation = old_slot.generation + 1L
  new_handle
}

///|
/// Permanently revokes a key and its underlying key-material fingerprint, persists
/// revocation fail-closed to the durable sink, and zeroizes all matching slot secret
/// bytes (`SCR-022`, `RB-17`).
pub fn KeyProvider::revoke_key(
  self : KeyProvider,
  handle : KeyHandle,
) -> Unit raise CustodyError {
  let idx = self.resolve_slot_index(handle, "")
  let slot = self.slots[idx]
  let revoked_phys = slot.physical_key_hex
  let saved_journal = self.journal.capture_rollback_token()
  for prior in self.slots {
    if prior.custody_policy.policy.key_id == handle.key_id &&
      prior.physical_key_hex != revoked_phys {
      self.journal.record_revoked_physical_key_internal(prior.physical_key_hex)
    }
    if prior.physical_key_hex == revoked_phys &&
      prior.custody_policy.policy.key_id != handle.key_id {
      self.journal.upsert_key_meta(
        prior.custody_policy.policy.key_id,
        revoked_phys,
        prior.custody_policy.policy.key_epoch,
        true,
      )
    }
  }
  self.journal.upsert_key_meta(
    slot.custody_policy.policy.key_id,
    revoked_phys,
    slot.custody_policy.policy.key_epoch,
    true,
  )
  let persist_res : Result[Unit, CustodyError] = try {
    self.flush_journal_fail_closed(handle.key_id, "")
    Ok(())
  } catch {
    err => Err(err)
  }
  match persist_res {
    Err(err) => {
      if !is_ambiguous_journal_sink_error(err) &&
        !self.journal.is_ambiguous_io_fenced() {
        self.journal.restore_rollback_token(saved_journal)
      }
      raise err
    }
    Ok(_) => ()
  }
  for s in self.slots {
    if s.physical_key_hex == revoked_phys ||
      s.custody_policy.policy.key_id == handle.key_id {
      zeroize_fixed(s.secret)
      s.live = false
      s.custody_policy = {
        ..s.custody_policy,
        policy: { ..s.custody_policy.policy, revoked: true, },
      }
      s.generation = s.generation + 1L
    }
  }
  self.record_audit(
    "revoke_key",
    handle.key_id,
    handle.key_epoch,
    "",
    @crypto_types.Ok,
    "key_revoked_and_zeroized",
  )
}

///|
/// Closes an opaque handle and zeroizes its backing slot (`SCR-001`).
pub fn KeyProvider::close_handle(
  self : KeyProvider,
  handle : KeyHandle,
) -> Unit raise CustodyError {
  let idx = self.resolve_slot_index(handle, "")
  let slot = self.slots[idx]
  zeroize_fixed(slot.secret)
  slot.live = false
  slot.generation = slot.generation + 1L
  self.record_audit(
    "close_handle",
    handle.key_id,
    handle.key_epoch,
    "",
    @crypto_types.Ok,
    "handle_closed_and_zeroized",
  )
}

///|
/// Returns the non-secret physical key fingerprint (SHA-256 commitment) for a handle.
/// Used to register exclusive share authority without exposing secret bytes.
pub fn KeyProvider::physical_key_id(
  self : KeyProvider,
  handle : KeyHandle,
) -> String raise CustodyError {
  let idx = self.resolve_slot_index(handle, "")
  self.slots[idx].physical_key_hex
}

///|
fn is_one_use_operation(op : @crypto_types.KeyOperation) -> Bool {
  match op {
    @crypto_types.Sign
    | @crypto_types.Seal
    | @crypto_types.ThresholdCommit
    | @crypto_types.ThresholdSign => true
    _ => false
  }
}

///|
fn KeyProvider::validate_capability(
  self : KeyProvider,
  required : RequiredCapabilityKind,
  provided : CustodyCapability,
  key_id : String,
  request_id : String,
) -> Unit raise CustodyError {
  match (required, provided) {
    (AnyAuthorized, SoftwareKeyUse) => ()
    (AnyAuthorized, Fido2Authorization(f)) =>
      if !f.user_presence || !f.user_verification {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id~,
          request_id~,
          reason="fido2_user_presence_or_verification_missing",
        )
      }
    (AnyAuthorized, HsmSigning(h)) =>
      if !h.authenticated {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id~,
          request_id~,
          reason="hsm_capability_unauthenticated",
        )
      }
    (AnyAuthorized, EnclaveAttested(e)) =>
      if !e.verified {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id~,
          request_id~,
          reason="enclave_attestation_unverified",
        )
      }
    (RequireFido2UserAuth, Fido2Authorization(f)) =>
      if !f.user_presence || !f.user_verification || f.rp_id.length() == 0 {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id~,
          request_id~,
          reason="fido2_authorization_invalid",
        )
      }
    (RequireHsmSigning, HsmSigning(h)) => {
      if !h.authenticated {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id~,
          request_id~,
          reason="hsm_signing_not_authenticated",
        )
      }
      match self.backend {
        SimulatedTokenBackend(p) =>
          if h.slot_id != p.slot_id ||
            h.token_label != p.token_label ||
            h.mechanism != p.mechanism {
            raise CustodyRejected(
              code=@crypto_types.ForbiddenCapability,
              key_id~,
              request_id~,
              reason="hsm_capability_token_mismatch",
            )
          }
        SoftwareSimulated =>
          raise CustodyRejected(
            code=@crypto_types.ForbiddenCapability,
            key_id~,
            request_id~,
            reason="hsm_signing_requires_simulated_token_backend",
          )
      }
    }
    (RequireEnclaveAttestation, EnclaveAttested(e)) =>
      if !e.verified || e.quote_version <= 0 {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id~,
          request_id~,
          reason="enclave_attestation_not_verified",
        )
      }
    _ => {
      self.record_audit(
        "capability_rejected",
        key_id,
        0L,
        request_id,
        @crypto_types.ForbiddenCapability,
        "capability_kind_mismatch",
      )
      raise CustodyRejected(
        code=@crypto_types.ForbiddenCapability,
        key_id~,
        request_id~,
        reason="distinct_capability_mismatch",
      )
    }
  }
}

///|
fn compute_provider_output(
  backend : ProviderBackendKind,
  slot : KeySlot,
  op : @crypto_types.KeyOperation,
  payload : Bytes,
  canon_nonce : @crypto_types.NonceIdentity?,
) -> (Bytes, @crypto_types.Digest32, String) {
  let mech_tag = match backend {
    SoftwareSimulated => "SOFTWARE_SIMULATED_HMAC_PRF_V1"
    SimulatedTokenBackend(p) => "SIMULATED_TOKEN_" + p.mechanism.label()
  }
  let nonce_bytes = match canon_nonce {
    Some(n) => @utf8.encode(n.nonce_hex)
    None => b""
  }
  let domain_msg = concat_chunks([
    @utf8.encode("selune:custody:op:v2:"),
    length_prefixed(@utf8.encode(mech_tag)),
    length_prefixed(@utf8.encode(op_to_wire(op))),
    length_prefixed(@utf8.encode(slot.custody_policy.policy.key_id)),
    encode_i64_be(slot.custody_policy.policy.key_epoch),
    length_prefixed(nonce_bytes),
    length_prefixed(payload),
  ])
  let tag_fixed = hmac_sha256_internal(slot.secret, domain_msg)
  let tag_bytes = Bytes::from_array(tag_fixed)
  let digest = @crypto_types.Digest32::from_fixed(tag_fixed).unwrap()
  zeroize_fixed(tag_fixed)
  (tag_bytes, digest, mech_tag)
}

///|
/// Executes an authorized cryptographic operation under `handle` bound to `request`.
///
/// Enforces:
/// - Opaque handle & same-provider binding (`SCR-001`)
/// - Canonical `intent_digest` recomputation over `(op, key_id, key_epoch, canonical_nonce, payload)`
///   rejecting any mismatch with `IntentDigestMismatch` (`RB-18`, `SCR-022`)
/// - `KeyPolicy` allowed operations, epoch freshness, revocation, and distinct capabilities (`SCR-022`)
/// - Mandatory fail-closed `DurableJournalSink::persist_snapshot` + `read_anchor()` read-back
///   immediately after `record_pending` (BEFORE secret operation execution) AND after outcome recording (`RB-17`)
/// - Canonical lowercase physical nonce reservation uniqueness across restart & reimport (`RB-17`, `SCR-035`)
/// - Exclusive threshold signing share authority blocking restored clones with distinct request IDs (`SCR-035`)
/// - Isolated secret-provider capacity pool separate from saturated public worker queues (`SCR-035`)
pub fn KeyProvider::execute_operation(
  self : KeyProvider,
  handle : KeyHandle,
  request : @crypto_types.RequestIdentity,
  op : @crypto_types.KeyOperation,
  payload : Bytes,
  capability : CustodyCapability,
  nonce~ : @crypto_types.NonceIdentity? = None,
  holder_epoch~ : Int64 = 1L,
  share_registry~ : ExclusiveShareRegistry? = None,
  scheduler~ : IsolatedCapacityScheduler? = None,
) -> OperationResult raise CustodyError {
  // 1. Check durable journal FIRST so automatic redispatch of any Unresolved
  //    request is rejected deterministically even across restart or key rotation.
  match self.journal.lookup_request(request.request_id) {
    Some(existing) => {
      if existing.identity.intent_digest != request.intent_digest ||
        existing.identity.key_id != request.key_id ||
        existing.identity.key_epoch != request.key_epoch {
        self.record_audit(
          "request_conflict",
          request.key_id,
          request.key_epoch,
          request.request_id,
          @crypto_types.ConflictDetected,
          "request_id_reused_with_different_intent_or_epoch",
        )
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id=request.key_id,
          request_id=request.request_id,
          reason="request_id_bound_to_different_intent_or_epoch",
        )
      }
      match existing.outcome {
        @crypto_types.Unresolved(_) => {
          self.record_audit(
            "redispatch_refused",
            request.key_id,
            request.key_epoch,
            request.request_id,
            @crypto_types.UnresolvedProviderOutcome,
            "automatic_redispatch_refused",
          )
          raise CustodyRejected(
            code=@crypto_types.UnresolvedProviderOutcome,
            key_id=request.key_id,
            request_id=request.request_id,
            reason="automatic_redispatch_refused_for_unresolved_outcome",
          )
        }
        @crypto_types.Pending =>
          raise CustodyRejected(
            code=@crypto_types.UnresolvedProviderOutcome,
            key_id=request.key_id,
            request_id=request.request_id,
            reason="request_still_pending",
          )
        @crypto_types.Resolved(_) =>
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id=request.key_id,
            request_id=request.request_id,
            reason="request_already_resolved",
          )
        @crypto_types.Rejected(err_code) =>
          raise CustodyRejected(
            code=err_code,
            key_id=request.key_id,
            request_id=request.request_id,
            reason="request_previously_rejected",
          )
      }
    }
    None => ()
  }

  // 2. Validate provider handle, key identity/epoch binding, policy, capability, and session.
  let idx = self.resolve_slot_index(handle, request.request_id)
  let slot = self.slots[idx]
  if request.key_id != handle.key_id {
    raise CustodyRejected(
      code=@crypto_types.BoundaryMismatch,
      key_id=handle.key_id,
      request_id=request.request_id,
      reason="request_key_id_mismatch",
    )
  }
  if request.key_epoch != handle.key_epoch {
    raise CustodyRejected(
      code=@crypto_types.StaleKeyHandle,
      key_id=handle.key_id,
      request_id=request.request_id,
      reason="request_key_epoch_mismatch",
    )
  }
  if !slot.custody_policy.policy.allows(op) {
    self.record_audit(
      "unauthorized_op",
      handle.key_id,
      handle.key_epoch,
      request.request_id,
      @crypto_types.UnauthorizedOperation,
      op_to_wire(op),
    )
    raise CustodyRejected(
      code=@crypto_types.UnauthorizedOperation,
      key_id=handle.key_id,
      request_id=request.request_id,
      reason="operation_not_allowed_by_key_policy",
    )
  }
  self.validate_capability(
    slot.custody_policy.required_capability,
    capability,
    handle.key_id,
    request.request_id,
  )
  self.ensure_online(handle.key_id, request.request_id)

  // 3. Validate & canonicalize nonce hex (RB-17), then verify canonical intent_digest
  //    over (op, key_id, key_epoch, canonical_nonce, payload) (RB-18).
  let canon_nonce : @crypto_types.NonceIdentity? = match nonce {
    Some(n) => {
      if n.key_id != handle.key_id || n.key_epoch != handle.key_epoch {
        raise CustodyRejected(
          code=@crypto_types.BoundaryMismatch,
          key_id=handle.key_id,
          request_id=request.request_id,
          reason="nonce_identity_mismatch",
        )
      }
      let canon_hex = canonicalize_nonce_hex(n.nonce_hex)
      Some({ ..n, nonce_hex: canon_hex, })
    }
    None => None
  }
  let expected_intent = compute_operation_intent_digest(
    op,
    handle.key_id,
    handle.key_epoch,
    canon_nonce,
    payload,
  )
  if request.intent_digest != expected_intent {
    self.record_audit(
      "intent_digest_mismatch",
      handle.key_id,
      handle.key_epoch,
      request.request_id,
      @crypto_types.BoundaryMismatch,
      "payload_or_params_do_not_match_authorized_intent",
    )
    raise IntentDigestMismatch(
      key_id=handle.key_id,
      request_id=request.request_id,
      expected=expected_intent,
      provided=request.intent_digest,
    )
  }

  // 4. Enforce SCR-035 one-use operation serialization under unresolved outcomes,
  //    canonical physical nonce uniqueness, and exclusive threshold share authority.
  if is_one_use_operation(op) {
    if self.journal.has_unresolved_for_key_epoch(
        handle.key_id,
        handle.key_epoch,
      ) {
      self.record_audit(
        "one_use_blocked_by_unresolved",
        handle.key_id,
        handle.key_epoch,
        request.request_id,
        @crypto_types.UnresolvedProviderOutcome,
        "resolve_existing_intent_first",
      )
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id=handle.key_id,
        request_id=request.request_id,
        reason="unresolved_intent_blocks_new_one_use_operation",
      )
    }
  }
  match canon_nonce {
    Some(n) =>
      if self.journal.is_nonce_reserved(slot.physical_key_hex, n) {
        self.record_audit(
          "nonce_reuse_rejected",
          handle.key_id,
          handle.key_epoch,
          request.request_id,
          @crypto_types.NonceAlreadyReserved,
          "physical_nonce_already_reserved",
        )
        raise CustodyRejected(
          code=@crypto_types.NonceAlreadyReserved,
          key_id=handle.key_id,
          request_id=request.request_id,
          reason="nonce_already_reserved",
        )
      }
    None => ()
  }
  if slot.custody_policy.exclusive_share_epoch ||
    op == @crypto_types.ThresholdCommit ||
    op == @crypto_types.ThresholdSign {
    match share_registry {
      Some(reg) =>
        reg.verify_exclusive_share(
          slot.physical_key_hex,
          handle.key_epoch,
          self.signer_instance_id,
          self.journal.seq(),
          handle.key_id,
          request.request_id,
        )
      None =>
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id=handle.key_id,
          request_id=request.request_id,
          reason="exclusive_share_registry_required",
        )
    }
  }

  // 5. Reserve capacity in the isolated secret-provider pool (disjoint from public queue).
  match scheduler {
    Some(sched) => sched.reserve_secret_slot(request.request_id)
    None => ()
  }

  // 6. RB-17 FAIL-CLOSED pre-dispatch durable journal write + mandatory sink persist
  //    + read-back anchor check BEFORE executing any secret operation.
  let saved_pre_pending = self.journal.capture_rollback_token()
  let pre_dispatch_res : Result[Unit, CustodyError] = try {
    self.journal.record_pending(
      request,
      op,
      canon_nonce,
      slot.physical_key_hex,
      holder_epoch,
      self.provider_id,
    )
    self.flush_journal_fail_closed(handle.key_id, request.request_id)
    Ok(())
  } catch {
    err => Err(err)
  }
  match pre_dispatch_res {
    Err(err) => {
      let ambiguous = is_ambiguous_journal_sink_error(err) ||
        self.journal.is_ambiguous_io_fenced()
      if ambiguous {
        self.fenced_ambiguous_reason = Some(err.safe_summary())
        match scheduler {
          Some(sched) => sched.hold_unresolved_secret_slot(request.request_id)
          None => ()
        }
      } else {
        self.journal.restore_rollback_token(saved_pre_pending)
        match scheduler {
          Some(sched) => sched.release_secret_slot()
          None => ()
        }
      }
      self.record_audit(
        "pre_dispatch_persist_failed",
        handle.key_id,
        handle.key_epoch,
        request.request_id,
        err.error_code(),
        if ambiguous {
          "durable_sink_ambiguous_pre_dispatch_fenced"
        } else {
          "durable_sink_refused_pre_dispatch_commit"
        },
      )
      raise err
    }
    Ok(_) => ()
  }

  // 7. Execute secret operation, record Resolved outcome, and invoke mandatory
  //    DurableJournalSink + read-back anchor verification BEFORE emitting any output (RB-17).
  let (out_payload, out_digest, mech_tag) = compute_provider_output(
    self.backend,
    slot,
    op,
    payload,
    canon_nonce,
  )
  let _ = self.journal.mark_resolved(request.request_id, out_digest)
  let post_outcome_res : Result[Unit, CustodyError] = try {
    self.flush_journal_fail_closed(handle.key_id, request.request_id)
    Ok(())
  } catch {
    err => Err(err)
  }
  match post_outcome_res {
    Err(err) => {
      // Fail-closed: secret op already executed so keep nonce reserved and entry Unresolved;
      // emit ZERO cryptographic output.
      if !is_ambiguous_journal_sink_error(err) &&
        !self.journal.is_ambiguous_io_fenced() {
        let _ = self.journal.mark_unresolved(
          request.request_id,
          "post_outcome_persist_failed",
        )
      } else {
        self.fenced_ambiguous_reason = Some(err.safe_summary())
      }
      match scheduler {
        Some(sched) => sched.hold_unresolved_secret_slot(request.request_id)
        None => ()
      }
      self.record_audit(
        "post_outcome_persist_failed",
        handle.key_id,
        handle.key_epoch,
        request.request_id,
        @crypto_types.UnresolvedProviderOutcome,
        "durable_sink_refused_outcome_commit",
      )
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id=handle.key_id,
        request_id=request.request_id,
        reason="post_outcome_journal_persist_failed",
      )
    }
    Ok(_) => ()
  }
  match scheduler {
    Some(sched) => sched.release_secret_slot()
    None => ()
  }
  self.record_audit(
    "op_resolved",
    handle.key_id,
    handle.key_epoch,
    request.request_id,
    @crypto_types.Ok,
    op_to_wire(op) + ":" + mech_tag,
  )
  {
    output_digest: out_digest,
    payload: out_payload,
    key_epoch: handle.key_epoch,
    provider_id: self.provider_id,
    mechanism_tag: mech_tag,
  }
}

///|
/// Verifies an output produced under `handle` (e.g., Verify for Sign, Open for Seal)
/// inside the provider without ever exposing secret key bytes (`SCR-001`).
pub fn KeyProvider::verify_operation_output(
  self : KeyProvider,
  handle : KeyHandle,
  verify_op : @crypto_types.KeyOperation,
  original_op : @crypto_types.KeyOperation,
  payload : Bytes,
  nonce : @crypto_types.NonceIdentity?,
  candidate : OperationResult,
) -> Bool raise CustodyError {
  self.ensure_online(handle.key_id, "")
  let idx = self.resolve_slot_index(handle, "")
  let slot = self.slots[idx]
  if !slot.custody_policy.policy.allows(verify_op) {
    raise CustodyRejected(
      code=@crypto_types.UnauthorizedOperation,
      key_id=handle.key_id,
      request_id="",
      reason="verify_operation_not_allowed",
    )
  }
  let canon_nonce : @crypto_types.NonceIdentity? = match nonce {
    Some(n) => {
      let canon_hex = canonicalize_nonce_hex(n.nonce_hex)
      Some({ ..n, nonce_hex: canon_hex, })
    }
    None => None
  }
  let (expected_payload, expected_digest, _) = compute_provider_output(
    self.backend,
    slot,
    original_op,
    payload,
    canon_nonce,
  )
  expected_digest == candidate.output_digest &&
  ct_equal_bytes_internal(expected_payload, candidate.payload)
}

///|
/// Issue a lineage- and MAC-authenticated operator credential for reconciling
/// `Unresolved` entries on this provider (`D2`).
pub fn KeyProvider::issue_reconciliation_credential(
  self : KeyProvider,
  operator_id : String,
) -> ReconciliationCredential raise CustodyError {
  self.journal.issue_reconciliation_credential(operator_id)
}

///|
/// Record a monotonic holder-transfer epoch and mint an authenticated
/// `HolderTransferRecord` bound to this provider's journal (`D2`).
pub fn KeyProvider::record_holder_transfer(
  self : KeyProvider,
  transfer_epoch : Int64,
) -> HolderTransferRecord raise CustodyError {
  self.journal.record_holder_transfer(transfer_epoch)
}

///|
/// Explicitly reconciles an `Unresolved` journal entry, persists the reconciliation
/// fail-closed to the durable sink with read-back anchor verification, and releases
/// its held secret-provider capacity reservation while keeping spent nonces persisted.
pub fn KeyProvider::reconcile_unresolved(
  self : KeyProvider,
  request_id : String,
  decision : ReconciliationDecision,
  authority : ReconciliationAuthority,
  scheduler~ : IsolatedCapacityScheduler? = None,
) -> JournalRecord raise CustodyError {
  let saved = self.journal.capture_rollback_token()
  let updated = self.journal.reconcile_unresolved(
    request_id, decision, authority,
  )
  let persist_res : Result[Unit, CustodyError] = try {
    self.flush_journal_fail_closed(updated.identity.key_id, request_id)
    Ok(())
  } catch {
    err => Err(err)
  }
  match persist_res {
    Err(err) => {
      if !is_ambiguous_journal_sink_error(err) &&
        !self.journal.is_ambiguous_io_fenced() {
        self.journal.restore_rollback_token(saved)
      }
      raise err
    }
    Ok(_) => ()
  }
  match scheduler {
    Some(sched) => sched.release_unresolved_secret_slot(request_id)
    None => ()
  }
  self.record_audit(
    "reconcile_unresolved",
    updated.identity.key_id,
    updated.identity.key_epoch,
    request_id,
    @crypto_types.Ok,
    "reconciled_by:" + authority.operator_id,
  )
  updated
}
