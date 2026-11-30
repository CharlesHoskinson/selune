// Core custody types, opaque handles, capability boundaries, and honest trust profiles.
// Enforces SCR-001 (opaque key handles), SCR-022 (key-provider isolation &
// distinct FIDO2/HSM/enclave capabilities), and SCR-035 (secret-provider isolation).

///|
/// Opaque key handle (`SCR-001`).
///
/// Security invariants:
/// - Holds ZERO raw secret bytes; secrets remain exclusively inside `KeyProvider`.
/// - All fields are private (`priv`).
/// - Intentionally omits `Eq`, `Compare`, `Show`, `Debug`, `ToJson`, `Hash`,
///   and `Clone` so callers cannot format, serialize, clone, or directly compare
///   handles across trust boundaries.
pub struct KeyHandle {
  priv provider_id : String
  priv slot_id : Int
  priv generation : Int64
  priv key_id : String
  priv key_epoch : Int64
}

///|
pub fn KeyHandle::key_id(self : KeyHandle) -> String {
  self.key_id
}

///|
pub fn KeyHandle::key_epoch(self : KeyHandle) -> Int64 {
  self.key_epoch
}

///|
pub fn KeyHandle::provider_id(self : KeyHandle) -> String {
  self.provider_id
}

///|
/// Always returns a static redacted placeholder; never leaks slot, generation,
/// or secret key bytes.
pub fn KeyHandle::redacted_label(self : KeyHandle) -> String {
  let _ = self.slot_id
  "[opaque-key-handle]"
}

///|
/// Structured error returned across custody boundaries (`SCR-001`, `SCR-022`).
/// Never carries a `KeyHandle` or raw secret bytes.
#derive(Eq, Debug)
pub suberror CustodyError {
  CustodyRejected(
    code~ : @crypto_types.ProtocolErrorCode,
    key_id~ : String,
    request_id~ : String,
    reason~ : String,
  )
  IntentDigestMismatch(
    key_id~ : String,
    request_id~ : String,
    expected~ : @crypto_types.Digest32,
    provided~ : @crypto_types.Digest32,
  )
}

///|
pub fn CustodyError::error_code(
  self : CustodyError,
) -> @crypto_types.ProtocolErrorCode {
  match self {
    CustodyRejected(code~, ..) => code
    IntentDigestMismatch(..) => @crypto_types.BoundaryMismatch
  }
}

///|
/// Constructs a fail-closed persistence error for external `DurableJournalSink` implementations.
pub fn CustodyError::sink_failure(reason : String) -> CustodyError {
  CustodyRejected(
    code=@crypto_types.UnresolvedProviderOutcome,
    key_id="",
    request_id="",
    reason~,
  )
}

///|
/// Constructs a monotonic high-water rollback error for external `DurableJournalSink` implementations.
pub fn CustodyError::rollback_rejected(reason : String) -> CustodyError {
  CustodyRejected(
    code=@crypto_types.StaleTicket,
    key_id="",
    request_id="",
    reason~,
  )
}

///|
pub fn CustodyError::safe_summary(self : CustodyError) -> String {
  match self {
    CustodyRejected(code~, key_id~, request_id~, reason~) =>
      "CustodyRejected(code=" +
      code.code().to_string() +
      ", key_id=" +
      key_id +
      ", request_id=" +
      request_id +
      ", reason=" +
      reason +
      ")"
    IntentDigestMismatch(key_id~, request_id~, expected~, provided~) =>
      "IntentDigestMismatch(key_id=" +
      key_id +
      ", request_id=" +
      request_id +
      ", expected=" +
      expected.to_hex() +
      ", provided=" +
      provided.to_hex() +
      ")"
  }
}

///|
/// Declared purpose for a custody-managed key (`SCR-022`).
#derive(Eq, Debug)
pub(all) enum KeyPurpose {
  NodeIdentitySign
  ArtifactSeal
  KeyWrap
  ThresholdShare
  SessionAuth
  DerivationRoot
}

///|
/// Recovery policy governing unresolved post-dispatch provider outcomes (`SCR-022`, `SCR-035`).
#derive(Eq, Debug)
pub(all) enum RecoveryPolicy {
  RefuseAutomaticRedispatch
  RequireOperatorReconciliation
  RequireFreshRecallAfterFencing
}

///|
/// Software-simulated token mechanism profiles modeling PKCS#11 v3.0 mechanism IDs (`RB-18`).
/// Explicitly software-simulated in-process (NOT a physical hardware HSM driver).
#derive(Eq, Debug)
pub(all) enum SimulatedTokenMechanism {
  SimCkmEddsa
  SimCkmSha256Hmac
  SimCkmChacha20Poly1305
  SimCkmAesKeyWrapPad
}

///|
pub fn SimulatedTokenMechanism::mechanism_id(
  self : SimulatedTokenMechanism,
) -> UInt {
  match self {
    SimCkmEddsa => 0x00001057U
    SimCkmSha256Hmac => 0x00000251U
    SimCkmChacha20Poly1305 => 0x00004021U
    SimCkmAesKeyWrapPad => 0x0000210AU
  }
}

///|
pub fn SimulatedTokenMechanism::label(
  self : SimulatedTokenMechanism,
) -> String {
  match self {
    SimCkmEddsa => "SIM_CKM_EDDSA"
    SimCkmSha256Hmac => "SIM_CKM_SHA256_HMAC"
    SimCkmChacha20Poly1305 => "SIM_CKM_CHACHA20_POLY1305"
    SimCkmAesKeyWrapPad => "SIM_CKM_AES_KEY_WRAP_PAD"
  }
}

///|
pub fn SimulatedTokenMechanism::matches_suite(
  self : SimulatedTokenMechanism,
  suite : @crypto_types.CryptoSuite,
) -> Bool {
  match (self, suite) {
    (SimCkmEddsa, Ed25519Pure) => true
    (SimCkmEddsa, FrostEd25519) => true
    (SimCkmSha256Hmac, Sha256) => true
    (SimCkmChacha20Poly1305, ChaCha20Poly1305) => true
    (SimCkmAesKeyWrapPad, X25519Wrap) => true
    _ => false
  }
}

///|
/// Software-simulated token configuration modeling CKA_SENSITIVE and !CKA_EXTRACTABLE.
/// Explicitly non-hardware (`is_hardware_backed = false`).
#derive(Eq, Debug)
pub(all) struct SimulatedTokenProfile {
  slot_id : Int
  token_label : String
  mechanism : SimulatedTokenMechanism
  cka_sensitive : Bool
  cka_extractable : Bool
  cka_token : Bool
}

///|
pub fn SimulatedTokenProfile::default_eddsa_sim(
  slot_id : Int,
  token_label : String,
) -> SimulatedTokenProfile {
  {
    slot_id,
    token_label,
    mechanism: SimCkmEddsa,
    cka_sensitive: true,
    cka_extractable: false,
    cka_token: true,
  }
}

///|
/// Explicitly distinguishes in-process software custody from software-simulated token
/// state machines; neither claims physical hardware HSM backing (`RB-18`).
#derive(Eq, Debug)
pub(all) enum ProviderBackendKind {
  SoftwareSimulated
  SimulatedTokenBackend(SimulatedTokenProfile)
}

///|
#derive(Eq, Debug)
pub(all) enum ProviderSessionState {
  Online
  LoggedOut
  Unavailable(String)
  SessionFailed(String)
}

///|
/// Distinct FIDO2 user authorization capability (`SCR-022`).
/// Cannot be substituted for HSM signing or enclave attestation.
#derive(Eq, Debug)
pub(all) struct Fido2UserAuth {
  rp_id : String
  credential_id : String
  user_presence : Bool
  user_verification : Bool
  auth_counter : Int64
  challenge_digest : @crypto_types.Digest32
}

///|
/// Distinct HSM / simulated-token signing session capability (`SCR-022`).
#derive(Eq, Debug)
pub(all) struct HsmSigningCapability {
  token_label : String
  slot_id : Int
  mechanism : SimulatedTokenMechanism
  session_epoch : Int64
  authenticated : Bool
}

///|
/// Distinct enclave attestation capability (`SCR-022`).
#derive(Eq, Debug)
pub(all) struct EnclaveAttestation {
  enclave_measurement : @crypto_types.Digest32
  signer_measurement : @crypto_types.Digest32
  nonce_digest : @crypto_types.Digest32
  quote_version : Int
  verified : Bool
}

///|
/// Unified capability envelope preserving strict separation between software use,
/// FIDO2 user authorization, HSM signing, and enclave attestation (`SCR-022`).
#derive(Eq, Debug)
pub(all) enum CustodyCapability {
  SoftwareKeyUse
  Fido2Authorization(Fido2UserAuth)
  HsmSigning(HsmSigningCapability)
  EnclaveAttested(EnclaveAttestation)
}

///|
#derive(Eq, Debug)
pub(all) enum RequiredCapabilityKind {
  AnyAuthorized
  RequireFido2UserAuth
  RequireHsmSigning
  RequireEnclaveAttestation
}

///|
/// Explicit documented provider and attestation trust boundary (`SCR-022`, `RB-18`).
#derive(Eq, Debug)
pub(all) struct ProviderTrustProfile {
  provider_id : String
  backend : ProviderBackendKind
  is_hardware_backed : Bool
  secret_residency : String
  attestation_trust_root : String
  non_exportable_enforced : Bool
  durable_journal_required : Bool
  zeroization_claim : String
  timing_side_channel_claim : String
}

///|
/// Full custody policy combining frozen `@crypto_types.KeyPolicy` with purpose,
/// version, authorization capability requirement, recovery policy, and exclusive share rules.
#derive(Eq, Debug)
pub(all) struct KeyCustodyPolicy {
  policy : @crypto_types.KeyPolicy
  purpose : KeyPurpose
  key_version : Int
  required_capability : RequiredCapabilityKind
  recovery_policy : RecoveryPolicy
  exclusive_share_epoch : Bool
}

///|
/// Distinct provider-owned authority required to import external key material (`SCR-001`).
/// Separates key import from normal operational key handles.
pub struct ProviderImportAuthority {
  priv provider_id : String
  priv authority_label : String
}

///|
pub fn ProviderImportAuthority::issue(
  provider_id : String,
  authority_label : String,
) -> ProviderImportAuthority raise CustodyError {
  if provider_id.length() == 0 || authority_label.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="empty_import_authority",
    )
  }
  { provider_id, authority_label }
}

///|
pub fn ProviderImportAuthority::provider_id(
  self : ProviderImportAuthority,
) -> String {
  self.provider_id
}

///|
pub fn ProviderImportAuthority::authority_label(
  self : ProviderImportAuthority,
) -> String {
  self.authority_label
}

///|
/// Write-only envelope for provider-owned key material import (`SCR-001`).
/// Intentionally omits `Debug`, `Show`, `ToJson`, and public field access so
/// key material cannot be read back or logged after construction.
pub struct KeyImportEnvelope {
  priv custody_policy : KeyCustodyPolicy
  priv raw_material : FixedArray[Byte]
}

///|
pub fn KeyImportEnvelope::seal_for_import(
  custody_policy : KeyCustodyPolicy,
  raw_key_bytes : Bytes,
) -> KeyImportEnvelope raise CustodyError {
  if raw_key_bytes.length() < 16 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id=custody_policy.policy.key_id,
      request_id="",
      reason="key_material_too_short",
    )
  }
  let mut nonzero = 0
  for i = 0; i < raw_key_bytes.length(); i = i + 1 {
    nonzero = nonzero | raw_key_bytes[i].to_int()
  }
  if nonzero == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id=custody_policy.policy.key_id,
      request_id="",
      reason="all_zero_key_material_rejected",
    )
  }
  if custody_policy.policy.exportable {
    raise CustodyRejected(
      code=@crypto_types.ExportForbidden,
      key_id=custody_policy.policy.key_id,
      request_id="",
      reason="custody_policy_must_be_non_exportable",
    )
  }
  { custody_policy, raw_material: bytes_to_fixed(raw_key_bytes) }
}

///|
/// Redacted non-secret audit record emitted by custody operations (`SCR-001`, `SCR-022`).
#derive(Eq, Debug)
pub(all) struct AuditEvent {
  seq : Int
  provider_id : String
  action : String
  key_id : String
  key_epoch : Int64
  request_id : String
  outcome_code : @crypto_types.ProtocolErrorCode
  detail : String
}

///|
/// Non-secret cryptographic output returned from a custody operation.
#derive(Eq, Debug)
pub(all) struct OperationResult {
  output_digest : @crypto_types.Digest32
  payload : Bytes
  key_epoch : Int64
  provider_id : String
  mechanism_tag : String
}
