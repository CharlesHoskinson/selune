// Unified KeyProvider wrapping SoftwareVault and representative PKCS#11-style
// HSM adapters behind identical opaque KeyHandle and capability boundaries.
// Covers SCR-001, SCR-022, and SCR-035.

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
/// policy/capability separation, rotation/revocation, durable post-dispatch journaling,
/// and isolated secret-provider capacity scheduling (`SCR-001`, `SCR-022`, `SCR-035`).
pub struct KeyProvider {
  priv provider_id : String
  priv signer_instance_id : String
  priv backend : ProviderBackendKind
  priv mut session_state : ProviderSessionState
  priv mut fault_mode : ProviderFaultMode
  priv mut next_generation : Int64
  priv slots : Array[KeySlot]
  priv journal : CustodyJournal
  priv audit_events : Array[AuditEvent]
}

///|
fn validate_pkcs11_profile(profile : Pkcs11Profile) -> Unit raise CustodyError {
  if profile.token_label.length() == 0 || profile.slot_id < 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_pkcs11_profile",
    )
  }
  if profile.cka_extractable || !profile.cka_sensitive {
    raise CustodyRejected(
      code=@crypto_types.ExportForbidden,
      key_id="",
      request_id="",
      reason="pkcs11_profile_must_enforce_sensitive_non_extractable",
    )
  }
}

///|
/// Creates an in-process software custody provider adapter.
pub fn KeyProvider::new_software(
  provider_id : String,
  signer_instance_id : String,
) -> KeyProvider raise CustodyError {
  if provider_id.length() == 0 || signer_instance_id.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="empty_provider_or_signer_id",
    )
  }
  {
    provider_id,
    signer_instance_id,
    backend: SoftwareVault,
    session_state: Online,
    fault_mode: NoFault,
    next_generation: 1L,
    slots: [],
    journal: CustodyJournal::new(),
    audit_events: [],
  }
}

///|
/// Creates a representative PKCS#11-style HSM token provider adapter.
/// Starts in `LoggedOut` state until `pkcs11_login` opens an authenticated token session.
pub fn KeyProvider::new_pkcs11(
  provider_id : String,
  signer_instance_id : String,
  profile : Pkcs11Profile,
) -> KeyProvider raise CustodyError {
  if provider_id.length() == 0 || signer_instance_id.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="empty_provider_or_signer_id",
    )
  }
  validate_pkcs11_profile(profile)
  {
    provider_id,
    signer_instance_id,
    backend: Pkcs11Token(profile),
    session_state: LoggedOut,
    fault_mode: NoFault,
    next_generation: 1L,
    slots: [],
    journal: CustodyJournal::new(),
    audit_events: [],
  }
}

///|
/// Restores a provider after process/device restart from a durable journal snapshot.
/// Preserves every `Unresolved` post-dispatch outcome, nonce reservation, key epoch,
/// and revocation status across restart (`SCR-022`, `SCR-035`).
pub fn KeyProvider::restore_from_journal(
  provider_id : String,
  signer_instance_id : String,
  backend : ProviderBackendKind,
  serialized_journal : String,
) -> KeyProvider raise CustodyError {
  if provider_id.length() == 0 || signer_instance_id.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="empty_provider_or_signer_id",
    )
  }
  let initial_session : ProviderSessionState = match backend {
    SoftwareVault => Online
    Pkcs11Token(profile) => {
      validate_pkcs11_profile(profile)
      LoggedOut
    }
  }
  let journal = CustodyJournal::deserialize(serialized_journal)
  let _ = journal.promote_pending_to_unresolved()
  {
    provider_id,
    signer_instance_id,
    backend,
    session_state: initial_session,
    fault_mode: NoFault,
    next_generation: 1L,
    slots: [],
    journal,
    audit_events: [],
  }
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
pub fn KeyProvider::session_state(self : KeyProvider) -> ProviderSessionState {
  self.session_state
}

///|
pub fn KeyProvider::journal_seq(self : KeyProvider) -> Int64 {
  self.journal.seq()
}

///|
pub fn KeyProvider::unresolved_count(self : KeyProvider) -> Int {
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
pub fn KeyProvider::export_journal_snapshot(self : KeyProvider) -> String {
  self.journal.serialize()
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
pub fn KeyProvider::set_session_state(
  self : KeyProvider,
  state : ProviderSessionState,
) -> Unit {
  self.session_state = state
}

///|
pub fn KeyProvider::set_fault_mode(
  self : KeyProvider,
  mode : ProviderFaultMode,
) -> Unit {
  self.fault_mode = mode
}

///|
/// Opens an authenticated PKCS#11 token session without logging any PIN material.
pub fn KeyProvider::pkcs11_login(
  self : KeyProvider,
  pin_verified : Bool,
) -> Unit raise CustodyError {
  match self.backend {
    SoftwareVault => {
      self.session_state = Online
      return
    }
    Pkcs11Token(_) => ()
  }
  if !pin_verified {
    self.record_audit(
      "pkcs11_login_denied",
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
      reason="pkcs11_login_failed",
    )
  }
  self.session_state = Online
  self.record_audit(
    "pkcs11_login",
    "",
    0L,
    "",
    @crypto_types.Ok,
    "session_online",
  )
}

///|
pub fn KeyProvider::pkcs11_logout(self : KeyProvider) -> Unit {
  self.session_state = LoggedOut
  self.record_audit(
    "pkcs11_logout",
    "",
    0L,
    "",
    @crypto_types.Ok,
    "session_logged_out",
  )
}

///|
/// Documents the explicit provider and attestation trust posture (`SCR-022`).
pub fn KeyProvider::trust_profile(self : KeyProvider) -> ProviderTrustProfile {
  match self.backend {
    SoftwareVault =>
      {
        provider_id: self.provider_id,
        backend: SoftwareVault,
        secret_residency: "process_private_slot_table_non_exportable",
        attestation_trust_root: "host_process_software_boundary",
        non_exportable_enforced: true,
        durable_journal_required: true,
        zeroization_claim: "best_effort_slot_overwrite_on_rotate_revoke_close",
        timing_side_channel_claim: "NOT_CLAIMED (portable software model; native CT gate required per SCR-002)",
      }
    Pkcs11Token(p) =>
      {
        provider_id: self.provider_id,
        backend: Pkcs11Token(p),
        secret_residency: "pkcs11_token_cka_sensitive_non_extractable:" +
        p.token_label,
        attestation_trust_root: "pkcs11_slot_" +
        p.slot_id.to_string() +
        "_" +
        p.mechanism.label(),
        non_exportable_enforced: p.cka_sensitive && !p.cka_extractable,
        durable_journal_required: true,
        zeroization_claim: "token_object_destroyed_and_slot_overwritten_on_revoke_rotate",
        timing_side_channel_claim: "DELEGATED_TO_PKCS11_HARDWARE_TOKEN (requires hardware-specific SCR-002 receipt)",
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
  match self.fault_mode {
    PreDispatchUnavailable(reason) => {
      self.record_audit(
        "provider_unavailable",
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
    _ => ()
  }
  match self.session_state {
    Online => ()
    LoggedOut => {
      self.record_audit(
        "session_logged_out",
        key_id,
        0L,
        request_id,
        @crypto_types.ForbiddenCapability,
        "pkcs11_session_logged_out",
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
    SoftwareVault => ()
    Pkcs11Token(profile) =>
      if !profile.mechanism.matches_suite(pol.suite) {
        raise CustodyRejected(
          code=@crypto_types.ForbiddenCapability,
          key_id=pol.key_id,
          request_id="",
          reason="pkcs11_mechanism_suite_mismatch",
        )
      }
  }
  // Enforce persisted revocation and epoch monotonicity across restart.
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
) -> KeyHandle {
  let physical_key_hex = physical_key_fingerprint(secret).to_hex()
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
  self.journal.upsert_key_meta(
    custody_policy.policy.key_id,
    physical_key_hex,
    custody_policy.policy.key_epoch,
    false,
  )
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
/// Raw secret material is derived internally and never exposed to callers (`SCR-001`).
pub fn KeyProvider::create_key(
  self : KeyProvider,
  custody_policy : KeyCustodyPolicy,
  entropy_seed : Bytes,
) -> KeyHandle raise CustodyError {
  self.ensure_online(custody_policy.policy.key_id, "")
  self.validate_custody_policy_for_install(custody_policy)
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
    @utf8.encode("selune:custody:keygen:v1:"),
    @utf8.encode(self.provider_id),
    b"\x00",
    @utf8.encode(custody_policy.policy.key_id),
    b"\x00",
    @utf8.encode(custody_policy.policy.key_epoch.to_string()),
    b"\x00",
    entropy_seed,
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
  self.validate_custody_policy_for_install(envelope.custody_policy)
  for s in self.slots {
    if s.live &&
      s.custody_policy.policy.key_id == envelope.custody_policy.policy.key_id {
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
) -> Int raise CustodyError {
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
/// and returns a fresh opaque `KeyHandle`. Any subsequent use of `old_handle` fails
/// with `StaleKeyHandle` (`SCR-022`).
pub fn KeyProvider::rotate_key(
  self : KeyProvider,
  old_handle : KeyHandle,
  rotation_seed : Bytes,
) -> KeyHandle raise CustodyError {
  self.ensure_online(old_handle.key_id, "")
  let idx = self.resolve_slot_index(old_handle, "")
  let old_slot = self.slots[idx]
  let new_epoch = old_slot.custody_policy.policy.key_epoch + 1L
  let new_policy : KeyCustodyPolicy = {
    ..old_slot.custody_policy,
    policy: { ..old_slot.custody_policy.policy, key_epoch: new_epoch },
    key_version: old_slot.custody_policy.key_version + 1,
  }
  // Derive rotated key material before zeroizing old slot
  let derived_input = concat_chunks([
    @utf8.encode("selune:custody:rotate:v1:"),
    @utf8.encode(self.provider_id),
    b"\x00",
    @utf8.encode(new_policy.policy.key_id),
    b"\x00",
    @utf8.encode(new_epoch.to_string()),
    b"\x00",
    @utf8.encode(old_slot.physical_key_hex),
    b"\x00",
    rotation_seed,
  ])
  let new_secret = sha256_bytes(derived_input)

  // Retire and best-effort zeroize the old slot
  zeroize_fixed(old_slot.secret)
  old_slot.live = false
  old_slot.generation = old_slot.generation + 1L

  self.install_slot(new_policy, new_secret, "rotate_key")
}

///|
/// Permanently revokes a key, zeroizes its secret bytes, and records revocation
/// in the durable journal so it persists across restart (`SCR-022`).
pub fn KeyProvider::revoke_key(
  self : KeyProvider,
  handle : KeyHandle,
) -> Unit raise CustodyError {
  let idx = self.resolve_slot_index(handle, "")
  let slot = self.slots[idx]
  zeroize_fixed(slot.secret)
  slot.live = false
  slot.custody_policy = {
    ..slot.custody_policy,
    policy: { ..slot.custody_policy.policy, revoked: true },
  }
  slot.generation = slot.generation + 1L
  self.journal.upsert_key_meta(
    slot.custody_policy.policy.key_id,
    slot.physical_key_hex,
    slot.custody_policy.policy.key_epoch,
    true,
  )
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
        Pkcs11Token(p) =>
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
        SoftwareVault =>
          raise CustodyRejected(
            code=@crypto_types.ForbiddenCapability,
            key_id~,
            request_id~,
            reason="hsm_signing_requires_pkcs11_backend",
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
  nonce : @crypto_types.NonceIdentity?,
) -> (Bytes, @crypto_types.Digest32, String) {
  let mech_tag = match backend {
    SoftwareVault => "SOFTWARE_VAULT_HMAC_PRF_V1"
    Pkcs11Token(p) => "PKCS11_" + p.mechanism.label()
  }
  let nonce_bytes = match nonce {
    Some(n) => @utf8.encode(n.nonce_hex)
    None => b""
  }
  let domain_msg = concat_chunks([
    @utf8.encode("selune:custody:op:v1:"),
    @utf8.encode(mech_tag),
    b"\x00",
    @utf8.encode(op_to_wire(op)),
    b"\x00",
    @utf8.encode(slot.custody_policy.policy.key_id),
    b"\x00",
    @utf8.encode(slot.custody_policy.policy.key_epoch.to_string()),
    b"\x00",
    nonce_bytes,
    b"\x00",
    payload,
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
/// - `KeyPolicy` allowed operations, epoch freshness, revocation, and distinct capabilities (`SCR-022`)
/// - Durable post-dispatch `RequestIdentity` journal & refusal of automatic redispatch on `Unresolved` (`SCR-022`, `SCR-035`)
/// - Physical key + epoch nonce reservation uniqueness across restart & reimport (`SCR-035`, `SCR-036`)
/// - Exclusive threshold signing share authority blocking restored clones with distinct request IDs (`SCR-035`)
/// - Isolated secret-provider capacity pool separate from saturated public worker queues (`SCR-035`)
pub fn KeyProvider::execute_operation(
  self : KeyProvider,
  handle : KeyHandle,
  request : @crypto_types.RequestIdentity,
  op : @crypto_types.KeyOperation,
  payload : Bytes,
  capability : CustodyCapability,
  nonce? : @crypto_types.NonceIdentity? = None,
  holder_epoch? : Int64 = 1L,
  share_registry? : ExclusiveShareRegistry? = None,
  scheduler? : IsolatedCapacityScheduler? = None,
) -> OperationResult raise CustodyError {
  // 1. Check durable journal FIRST so automatic redispatch of any Unresolved
  //    request is rejected deterministically even across restart or key rotation!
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

  // 3. Enforce SCR-035 one-use operation serialization under unresolved outcomes,
  //    physical nonce uniqueness, and exclusive threshold share authority.
  if is_one_use_operation(op) {
    if self.journal.has_unresolved_for_key_epoch(handle.key_id, handle.key_epoch) {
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
  match nonce {
    Some(n) => {
      if n.key_id != handle.key_id || n.key_epoch != handle.key_epoch {
        raise CustodyRejected(
          code=@crypto_types.BoundaryMismatch,
          key_id=handle.key_id,
          request_id=request.request_id,
          reason="nonce_identity_mismatch",
        )
      }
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

  // 4. Reserve capacity in the isolated secret-provider pool (disjoint from public queue).
  match scheduler {
    Some(sched) => sched.reserve_secret_slot(request.request_id)
    None => ()
  }

  // 5. Durable pre-dispatch journal write + nonce reservation.
  let journal_res : Result[Unit, CustodyError] = try {
    self.journal.record_pending(
      request,
      op,
      nonce,
      slot.physical_key_hex,
      holder_epoch,
      self.provider_id,
    )
    Ok(())
  } catch {
    err => Err(err)
  }
  match journal_res {
    Err(err) => {
      match scheduler {
        Some(sched) => sched.release_secret_slot()
        None => ()
      }
      raise err
    }
    Ok(_) => ()
  }

  // 6. Dispatch to provider backend (with deterministic post-dispatch fault handling).
  match self.fault_mode {
    PostDispatchTimeout(reason) => {
      let _ = self.journal.mark_unresolved(
        request.request_id,
        "timeout_after_dispatch:" + reason,
      )
      match scheduler {
        Some(sched) => sched.hold_unresolved_secret_slot(request.request_id)
        None => ()
      }
      self.record_audit(
        "post_dispatch_unresolved",
        handle.key_id,
        handle.key_epoch,
        request.request_id,
        @crypto_types.UnresolvedProviderOutcome,
        "timeout_after_dispatch:" + reason,
      )
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id=handle.key_id,
        request_id=request.request_id,
        reason="post_dispatch_timeout:" + reason,
      )
    }
    PostDispatchSessionLost(reason) => {
      self.session_state = SessionFailed(reason)
      let _ = self.journal.mark_unresolved(
        request.request_id,
        "session_lost_after_dispatch:" + reason,
      )
      match scheduler {
        Some(sched) => sched.hold_unresolved_secret_slot(request.request_id)
        None => ()
      }
      self.record_audit(
        "post_dispatch_session_lost",
        handle.key_id,
        handle.key_epoch,
        request.request_id,
        @crypto_types.UnresolvedProviderOutcome,
        "session_lost_after_dispatch:" + reason,
      )
      raise CustodyRejected(
        code=@crypto_types.UnresolvedProviderOutcome,
        key_id=handle.key_id,
        request_id=request.request_id,
        reason="post_dispatch_session_lost:" + reason,
      )
    }
    _ => ()
  }

  let (out_payload, out_digest, mech_tag) = compute_provider_output(
    self.backend,
    slot,
    op,
    payload,
    nonce,
  )
  let _ = self.journal.mark_resolved(request.request_id, out_digest)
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
  let (expected_payload, expected_digest, _) = compute_provider_output(
    self.backend,
    slot,
    original_op,
    payload,
    nonce,
  )
  expected_digest == candidate.output_digest &&
  ct_equal_bytes_internal(expected_payload, candidate.payload)
}

///|
/// Explicitly reconciles an `Unresolved` journal entry and releases its held
/// secret-provider capacity reservation while keeping spent nonces persisted.
pub fn KeyProvider::reconcile_unresolved(
  self : KeyProvider,
  request_id : String,
  decision : ReconciliationDecision,
  authority : ReconciliationAuthority,
  scheduler? : IsolatedCapacityScheduler? = None,
) -> JournalRecord raise CustodyError {
  let updated = self.journal.reconcile_unresolved(
    request_id, decision, authority,
  )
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
