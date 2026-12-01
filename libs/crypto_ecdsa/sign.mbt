///|
/// Custody-confined native ECDSA signing with compile-time target gating,
/// single-curve handle binding, opt-in `PrehashAuthority` + physically-bound
/// `PrehashedSignCap`, durable restart-recoverable `CustodyJournal` + `FileJournalSink`,
/// pre-derivation 6-tuple nonce reservation per retry index, crash-unresolved retention,
/// stored-`Q` mandatory `self_verify`, and secret deletion on revocation
/// (`ECDSA-015`, `ECDSA-016`, `ECDSA-017`, `CR-02`, `CR-07`, `SOL-02`, `SOL-03`,
/// `D1-F1..D1-F3`, `D1-F6..D1-F9`, `D1-F11`).

///|
const ECDSA_PROVIDER_ID : String = "ecdsa-custody-signer"

///|
/// Explicit target capability posture (`ECDSA-015`, `CRYPTO-Q2`).
#derive(Eq, Debug)
pub(all) struct EcdsaTargetCapability {
  target : @crypto_types.TargetArch
  verify_supported : Bool
  sign_supported : Bool
  native_zeroization_status : String
}

///|
/// Honest target capability matrix: verification supported on all 4 targets;
/// production signing supported on `Native` ONLY; pure-MoonBit managed-heap zeroization
/// honestly reported as `"unsupported"` (`CRYPTO-Q2`, `SOL-03`).
pub fn target_ecdsa_capability(
  target : @crypto_types.TargetArch,
) -> EcdsaTargetCapability {
  match target {
    @crypto_types.TargetArch::Native =>
      {
        target,
        verify_supported: true,
        sign_supported: true,
        native_zeroization_status: "unsupported",
      }
    _ =>
      {
        target,
        verify_supported: true,
        sign_supported: false,
        native_zeroization_status: "unsupported",
      }
  }
}

///|
/// Compile-time target capability of the currently compiled binary (`D1-F3`, `CAG-21/25`).
/// On `wasm`, `wasm-gc`, and `js`, `sign_supported` is unconditionally `false`.
pub fn current_target_capability() -> EcdsaTargetCapability {
  target_ecdsa_capability(compile_time_target_arch())
}

///|
fn has_non_whitespace(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s.code_unit_at(i).to_int()
    if ch != 0x20 && ch != 0x09 && ch != 0x0A && ch != 0x0D {
      return true
    }
  }
  false
}

///|
fn contains_wire_sep(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s.code_unit_at(i).to_int()
    if ch == 0x7C || ch == 0x0A || ch == 0x0D {
      return true
    }
  }
  false
}

///|
fn try_lower_hex_64(s : String) -> String? {
  if s.length() != 64 {
    return None
  }
  let sb = StringBuilder(capacity=64)
  for i = 0; i < 64; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if (cu >= 0x30 && cu <= 0x39) || (cu >= 0x61 && cu <= 0x66) {
      sb.write_char(cu.unsafe_to_char())
    } else if cu >= 0x41 && cu <= 0x46 {
      sb.write_char((cu + 32).unsafe_to_char())
    } else {
      return None
    }
  }
  Some(sb.to_string())
}

///|
/// Map a caller-supplied `physical_key_id` into a canonical 64-hex physical key fingerprint
/// compatible with `CustodyJournal` V3 framing (`D1-F6`, `SOL-02`).
/// Already-64-hex identifiers are lowercased verbatim; arbitrary labels are domain-separated via SHA-256.
fn canonical_physical_key_hex(
  physical_key_id : String,
) -> Result[String, @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(physical_key_id) || contains_wire_sep(physical_key_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  match try_lower_hex_64(physical_key_id) {
    Some(h) => Ok(h)
    None =>
      try {
        Ok(@codec.sha256_utf8_hex("selune.ecdsa.phys_key.v1|" + physical_key_id))
      } catch {
        e => Err(e.code())
      }
  }
}

///|
/// Canonical 64-hex reservation map key matching `EcdsaNonceReservationKey::to_nonce_identity().nonce_hex`.
fn reservation_nonce_hex(reservation_key : String) -> String {
  match try_lower_hex_64(reservation_key) {
    Some(h) => h
    None =>
      try {
        @codec.sha256_utf8_hex(reservation_key)
      } catch {
        _ => ""
      }
  }
}

///|
/// Explicit per-key custody policy controlling opt-in prehashed signing (`CR-07`).
/// Standard key imports default `allow_prehashed = false` so ordinary keys can ONLY sign transcripts.
#derive(Eq, Debug)
pub(all) struct EcdsaKeyImportPolicy {
  allow_prehashed : Bool
}

///|
/// Standard transcript-only signing policy (`allow_prehashed = false`).
pub fn EcdsaKeyImportPolicy::standard() -> EcdsaKeyImportPolicy {
  { allow_prehashed: false }
}

///|
/// Explicit opt-in policy permitting custody-authorized prehashed signing (`CR-07`).
pub fn EcdsaKeyImportPolicy::with_prehashed() -> EcdsaKeyImportPolicy {
  { allow_prehashed: true }
}

///|
/// Distinct custody authority token required to mint a `PrehashedSignCap` (`CR-07`).
/// Cannot be constructed externally; minted ONLY by opt-in signer initialization.
#derive(Debug)
pub struct PrehashAuthority {
  priv authority_id : String
  priv signer_lineage_id : String
}

///|
pub fn PrehashAuthority::authority_id(self : PrehashAuthority) -> String {
  self.authority_id
}

///|
/// Explicit physically-bound capability token required to sign a raw prehashed 32-byte digest
/// (`CR-02`, `CR-07`, `D1-F1`, `MED-01`).
/// Minted EXCLUSIVELY by `EcdsaCustodySigner::authorize_prehashed_cap` with a valid
/// `PrehashAuthority` and an opt-in `allow_prehashed = true` key record.
#derive(Debug)
pub struct PrehashedSignCap {
  priv curve : @vocab.EcdsaCurve
  priv key_id : String
  priv key_epoch : Int64
  priv reason : String
  priv bound_physical_key_id : String
  priv bound_physical_key_hex : String
  priv signer_lineage_id : String
}

///|
/// Opaque single-curve ECDSA key handle (`ECDSA-015`, `CRYPTO-Q3`).
/// Never exposes private key bytes.
#derive(Eq, Debug)
pub struct EcdsaKeyHandle {
  priv key_id : String
  priv physical_key_id : String
  priv physical_key_hex : String
  priv key_epoch : Int64
  priv curve : @vocab.EcdsaCurve
}

///|
pub fn EcdsaKeyHandle::key_id(self : EcdsaKeyHandle) -> String {
  self.key_id
}

///|
pub fn EcdsaKeyHandle::key_epoch(self : EcdsaKeyHandle) -> Int64 {
  self.key_epoch
}

///|
pub fn EcdsaKeyHandle::curve(self : EcdsaKeyHandle) -> @vocab.EcdsaCurve {
  self.curve
}

///|
/// Authenticated public key `Q` stored at key import and NEVER recomputed from `d` (`CRYPTO-Q4`).
#derive(Eq, Debug)
pub(all) enum EcdsaStoredPublicKey {
  Secp256k1(@curve.AffinePointSecp256k1)
  P256(@curve.AffinePointP256)
}

///|
/// Durable reservation state for the 6-tuple `(curve, profile, physical_key_id, epoch, digest_mod_n, retry_idx)`.
#derive(Eq, Debug)
pub(all) enum EcdsaReservationState {
  Pending
  Resolved(@crypto_types.Digest32)
  Unresolved(String)
}

///|
/// Package-private fault-injection mode for `CRYPTO-Q4` `self_verify` whitebox controls (`D1-F9`).
/// Not part of the public production API.
#warnings("-unused_constructor")
priv enum EcdsaSignFaultMode {
  NoFault
  FlipRPointLimb
  FlipSecretDWithStoredQ
  FlipSecretDBuggyRecomputeQ
  ForceConstantNonceK
}

///|
/// Signed artifact released ONLY after mandatory stored-`Q` `self_verify` and durable
/// journal resolution succeed (`ECDSA-017`, `SOL-02`).
#derive(Eq, Debug)
pub(all) struct EcdsaSignedOutput {
  curve : @vocab.EcdsaCurve
  profile_id : String
  r_bytes : Bytes
  s_bytes : Bytes
  p1363_bytes : Bytes
  der_bytes : Bytes
  retry_idx : Int
  was_high_s : Bool
  reservation_key : String
}

///|
priv enum StoredSecretKey {
  Secp256k1(@field.SecretScalarSecp256k1, @curve.AffinePointSecp256k1)
  P256(@field.SecretScalarP256, @curve.AffinePointP256)
}

///|
priv struct PersistedKeyMetaState {
  curve : @vocab.EcdsaCurve?
  current_epoch : Int64
  revoked : Bool
}

///|
priv struct StoredKeyRecord {
  physical_key_id : String
  physical_key_hex : String
  key_epoch : Int64
  curve : @vocab.EcdsaCurve
  secret : StoredSecretKey
  allow_prehashed : Bool
}

///|
/// Custody-confined ECDSA signer enforcing compile-time native-only signing, single-curve binding,
/// opt-in `PrehashAuthority`, durable `CustodyJournal` + `FileJournalSink` persistence & restart
/// recovery, pre-derivation 6-tuple nonce reservation per retry index, crash-unresolved retention,
/// stored-`Q` `self_verify`, and secret deletion on revocation.
pub struct EcdsaCustodySigner {
  priv target : @crypto_types.TargetArch
  priv journal : @custody.CustodyJournal
  priv sink : (&@custody.DurableJournalSink)?
  priv file_sink : @custody.FileJournalSink?
  priv persisted_keys : Map[String, PersistedKeyMetaState]
  priv keys : Map[String, StoredKeyRecord]
  priv aliases : Map[String, String]
  priv reservations : Map[String, EcdsaReservationState]
  priv req_id_by_nonce : Map[String, String]
  priv mut next_req_seq : Int64
}

///|
fn EcdsaCustodySigner::flush_sink_if_present(
  self : EcdsaCustodySigner,
  key_id : String,
  request_id : String,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  match self.sink {
    None => Ok(())
    Some(s) =>
      try {
        self.journal.flush_to_sink(s, key_id~, request_id~)
        Ok(())
      } catch {
        e => Err(e.error_code())
      }
  }
}

///|
fn EcdsaCustodySigner::from_recovered_journal(
  target : @crypto_types.TargetArch,
  journal : @custody.CustodyJournal,
  sink : (&@custody.DurableJournalSink)?,
  file_sink : @custody.FileJournalSink?,
) -> EcdsaCustodySigner {
  let persisted_keys : Map[String, PersistedKeyMetaState] = Map([])
  let aliases : Map[String, String] = Map([])
  for meta in journal.key_metas() {
    aliases.set(meta.key_id, meta.physical_key_hex)
    match persisted_keys.get(meta.physical_key_hex) {
      Some(prev) => {
        let ep = if meta.current_epoch > prev.current_epoch {
          meta.current_epoch
        } else {
          prev.current_epoch
        }
        persisted_keys.set(meta.physical_key_hex, {
          curve: prev.curve,
          current_epoch: ep,
          revoked: prev.revoked || meta.revoked,
        })
      }
      None =>
        persisted_keys.set(meta.physical_key_hex, {
          curve: None,
          current_epoch: meta.current_epoch,
          revoked: meta.revoked,
        })
    }
  }

  let reservations : Map[String, EcdsaReservationState] = Map([])
  let req_id_by_nonce : Map[String, String] = Map([])
  let entries = journal.entries()
  for entry in entries {
    match entry.nonce {
      Some(n) => {
        req_id_by_nonce.set(n.nonce_hex, entry.identity.request_id)
        match entry.outcome {
          @crypto_types.Pending =>
            reservations.set(n.nonce_hex, Unresolved("recovered-pending-promoted"))
          @crypto_types.Unresolved(reason) =>
            reservations.set(n.nonce_hex, Unresolved(reason))
          @crypto_types.Resolved(dig) => reservations.set(n.nonce_hex, Resolved(dig))
          @crypto_types.Rejected(_) =>
            reservations.set(n.nonce_hex, Resolved(entry.identity.intent_digest))
        }
      }
      None => ()
    }
  }
  for nr in journal.reserved_nonces() {
    match reservations.get(nr.nonce_hex) {
      None => {
        req_id_by_nonce.set(nr.nonce_hex, nr.request_id)
        let zero_dig = @crypto_types.Digest32::from_bytes(
          Bytes::make(32, b'\x00'),
        ).unwrap()
        reservations.set(nr.nonce_hex, Resolved(zero_dig))
      }
      Some(_) => ()
    }
  }

  let next_seq = entries.length().to_int64() + journal.sequence_u64().reinterpret_as_int64() + 1L
  {
    target,
    journal,
    sink,
    file_sink,
    persisted_keys,
    keys: Map([]),
    aliases,
    reservations,
    req_id_by_nonce,
    next_req_seq: next_seq,
  }
}

///|
/// Create an in-memory custody signer (prehashed signing disabled by default).
pub fn EcdsaCustodySigner::new(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  let journal = try {
    @custody.CustodyJournal::new_with_seed(journal_seed)
  } catch {
    e => return Err(e.error_code())
  }
  Ok({
    target,
    journal,
    sink: None,
    file_sink: None,
    persisted_keys: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    req_id_by_nonce: Map([]),
    next_req_seq: 1L,
  })
}

///|
/// Create an in-memory custody signer with an explicit opt-in `PrehashAuthority` (`CR-07`).
pub fn EcdsaCustodySigner::new_with_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  authority_id : String,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match EcdsaCustodySigner::new(target, journal_seed) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let auth : PrehashAuthority = {
    authority_id,
    signer_lineage_id: signer.journal.lineage_id(),
  }
  Ok((signer, auth))
}

///|
/// Create a fresh signer backed by an arbitrary `@custody.DurableJournalSink` (`SOL-02`).
pub fn EcdsaCustodySigner::with_journal_sink(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  let journal = try {
    @custody.CustodyJournal::new_with_seed(journal_seed)
  } catch {
    e => return Err(e.error_code())
  }
  try {
    journal.flush_to_sink(sink)
  } catch {
    e => return Err(e.error_code())
  }
  Ok({
    target,
    journal,
    sink: Some(sink),
    file_sink: None,
    persisted_keys: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    req_id_by_nonce: Map([]),
    next_req_seq: 1L,
  })
}

///|
/// Create a fresh sink-backed signer with an explicit opt-in `PrehashAuthority` (`SOL-02`, `CR-07`).
pub fn EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  authority_id : String,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match EcdsaCustodySigner::with_journal_sink(target, journal_seed, sink) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let auth : PrehashAuthority = {
    authority_id,
    signer_lineage_id: signer.journal.lineage_id(),
  }
  Ok((signer, auth))
}

///|
/// Recover a signer from an existing `@custody.DurableJournalSink`, authenticating the journal,
/// promoting uncommitted `Pending` entries to `Unresolved`, and rebuilding reservations/epochs/revocations.
pub fn EcdsaCustodySigner::recover_from_sink(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  let journal = try {
    @custody.CustodyJournal::restore_from_sink(sink, journal_seed)
  } catch {
    e => return Err(e.error_code())
  }
  Ok(EcdsaCustodySigner::from_recovered_journal(target, journal, Some(sink), None))
}

///|
/// Recover a sink-backed signer with an explicit opt-in `PrehashAuthority` (`SOL-02`, `CR-07`).
pub fn EcdsaCustodySigner::recover_from_sink_with_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  authority_id : String,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match EcdsaCustodySigner::recover_from_sink(target, journal_seed, sink) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let auth : PrehashAuthority = {
    authority_id,
    signer_lineage_id: signer.journal.lineage_id(),
  }
  Ok((signer, auth))
}

///|
/// Create a durable native custody signer backed by POSIX `@custody.FileJournalSink` at `sink_path` (`SOL-02`, `D1-F2`).
/// Fails closed on managed targets or when `sink_path` already contains an active journal (use `recover_from_journal`).
pub fn EcdsaCustodySigner::new_durable(
  sink_path : String,
  journal_seed : Bytes,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  if !compile_time_signing_allowed() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let fsink = try {
    @custody.FileJournalSink::open(sink_path)
  } catch {
    e => return Err(e.error_code())
  }
  if fsink.latest_snapshot() is Some(_) {
    fsink.close()
    return Err(@crypto_types.ProtocolErrorCode::ConflictDetected)
  }
  let journal = try {
    @custody.CustodyJournal::new_with_seed(journal_seed)
  } catch {
    e => {
      fsink.close()
      return Err(e.error_code())
    }
  }
  let sink_obj : &@custody.DurableJournalSink = fsink
  try {
    journal.flush_to_sink(sink_obj)
  } catch {
    e => {
      fsink.close()
      return Err(e.error_code())
    }
  }
  Ok({
    target: @crypto_types.TargetArch::Native,
    journal,
    sink: Some(sink_obj),
    file_sink: Some(fsink),
    persisted_keys: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    req_id_by_nonce: Map([]),
    next_req_seq: 1L,
  })
}

///|
/// Create a durable native custody signer with an explicit opt-in `PrehashAuthority` (`SOL-02`, `CR-07`).
pub fn EcdsaCustodySigner::new_durable_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match EcdsaCustodySigner::new_durable(sink_path, journal_seed) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let auth : PrehashAuthority = {
    authority_id,
    signer_lineage_id: signer.journal.lineage_id(),
  }
  Ok((signer, auth))
}

///|
/// Recover a durable native custody signer from `sink_path` after process restart (`SOL-02`, `D1-F2`).
/// Authenticates the V3 keyed hash-chained journal, promotes any uncommitted `Pending` entry to
/// `Unresolved` (flushing the promoted state back to disk), and restores all persisted key epochs,
/// revocations, aliases, and nonce reservations.
pub fn EcdsaCustodySigner::recover_from_journal(
  sink_path : String,
  journal_seed : Bytes,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  if !compile_time_signing_allowed() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let fsink = try {
    @custody.FileJournalSink::open(sink_path)
  } catch {
    e => return Err(e.error_code())
  }
  let sink_obj : &@custody.DurableJournalSink = fsink
  let journal = try {
    @custody.CustodyJournal::restore_from_sink(sink_obj, journal_seed)
  } catch {
    e => {
      fsink.close()
      return Err(e.error_code())
    }
  }
  Ok(
    EcdsaCustodySigner::from_recovered_journal(
      @crypto_types.TargetArch::Native,
      journal,
      Some(sink_obj),
      Some(fsink),
    ),
  )
}

///|
/// Recover a durable native custody signer with an explicit opt-in `PrehashAuthority` (`SOL-02`, `CR-07`).
pub fn EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match EcdsaCustodySigner::recover_from_journal(sink_path, journal_seed) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let auth : PrehashAuthority = {
    authority_id,
    signer_lineage_id: signer.journal.lineage_id(),
  }
  Ok((signer, auth))
}

///|
/// Release any open POSIX `FileJournalSink` directory lock cleanly.
pub fn EcdsaCustodySigner::close(self : EcdsaCustodySigner) -> Unit {
  match self.file_sink {
    Some(fs) => fs.close()
    None => ()
  }
}

///|
fn EcdsaCustodySigner::validate_import_preconditions(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  curve : @vocab.EcdsaCurve,
) -> Result[String, @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(key_id) ||
    contains_wire_sep(key_id) ||
    key_epoch <= 0L {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let phys_hex = match canonical_physical_key_hex(physical_key_id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match self.aliases.get(key_id) {
    Some(prev_phys_hex) =>
      if prev_phys_hex != phys_hex {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
    None => ()
  }
  match self.persisted_keys.get(phys_hex) {
    Some(existing) => {
      match existing.curve {
        Some(c) if c != curve =>
          return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
        _ => ()
      }
      if existing.revoked {
        return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
      }
      if key_epoch <= existing.current_epoch {
        return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
    }
    None => ()
  }
  Ok(phys_hex)
}

///|
/// Import a `secp256k1` secret key with explicit custody policy (`CR-07`, `CAG-15`, `SOL-02`).
pub fn EcdsaCustodySigner::import_secp256k1_key_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarSecp256k1,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let phys_hex = match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let q = match @curve.scalar_mul_base_ct_secp256k1(secret).to_affine() {
    Some(pt) => pt
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let saved = self.journal.clone_snapshot()
  self.journal.upsert_key_meta(key_id, phys_hex, key_epoch, false)
  match self.flush_sink_if_present(key_id, "") {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      return Err(e)
    }
  }
  self.persisted_keys.set(phys_hex, {
    curve: Some(@vocab.EcdsaCurve::Secp256k1),
    current_epoch: key_epoch,
    revoked: false,
  })
  self.keys.set(phys_hex, {
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
    secret: Secp256k1(secret, q),
    allow_prehashed: policy.allow_prehashed,
  })
  self.aliases.set(key_id, phys_hex)
  Ok({
    key_id,
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
  })
}

///|
/// Import a `secp256k1` secret key under the standard transcript-only policy (`allow_prehashed = false`).
pub fn EcdsaCustodySigner::import_secp256k1_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarSecp256k1,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.import_secp256k1_key_with_policy(
    key_id,
    physical_key_id,
    key_epoch,
    secret,
    EcdsaKeyImportPolicy::standard(),
  )
}

///|
/// Import a `P-256` secret key with explicit custody policy (`CR-07`, `CAG-15`, `SOL-02`).
pub fn EcdsaCustodySigner::import_p256_key_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarP256,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let phys_hex = match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let q = match @curve.scalar_mul_base_ct_p256(secret).to_affine() {
    Some(pt) => pt
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  let saved = self.journal.clone_snapshot()
  self.journal.upsert_key_meta(key_id, phys_hex, key_epoch, false)
  match self.flush_sink_if_present(key_id, "") {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      return Err(e)
    }
  }
  self.persisted_keys.set(phys_hex, {
    curve: Some(@vocab.EcdsaCurve::P256),
    current_epoch: key_epoch,
    revoked: false,
  })
  self.keys.set(phys_hex, {
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
    secret: P256(secret, q),
    allow_prehashed: policy.allow_prehashed,
  })
  self.aliases.set(key_id, phys_hex)
  Ok({
    key_id,
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
  })
}

///|
/// Import a `P-256` secret key under the standard transcript-only policy (`allow_prehashed = false`).
pub fn EcdsaCustodySigner::import_p256_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarP256,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.import_p256_key_with_policy(
    key_id,
    physical_key_id,
    key_epoch,
    secret,
    EcdsaKeyImportPolicy::standard(),
  )
}

///|
fn EcdsaCustodySigner::validate_reload_preconditions(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  curve : @vocab.EcdsaCurve,
) -> Result[String, @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(key_id) ||
    contains_wire_sep(key_id) ||
    key_epoch <= 0L {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let phys_hex = match canonical_physical_key_hex(physical_key_id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let meta = match self.persisted_keys.get(phys_hex) {
    Some(m) => m
    None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  if meta.revoked {
    return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
  }
  if key_epoch != meta.current_epoch {
    return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  match meta.curve {
    Some(c) if c != curve =>
      return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
    _ => ()
  }
  match self.aliases.get(key_id) {
    Some(mapped_hex) if mapped_hex == phys_hex => ()
    _ => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  if self.keys.get(phys_hex) is Some(_) {
    return Err(@crypto_types.ProtocolErrorCode::ConflictDetected)
  }
  Ok(phys_hex)
}

///|
/// Re-attach `secp256k1` secret material to a key record recovered from durable journal after restart (`SOL-02`).
/// Strictly enforces exact persisted `current_epoch`, non-revoked status, and alias match.
pub fn EcdsaCustodySigner::reload_recovered_secp256k1_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarSecp256k1,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let phys_hex = match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let q = match @curve.scalar_mul_base_ct_secp256k1(secret).to_affine() {
    Some(pt) => pt
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  self.persisted_keys.set(phys_hex, {
    curve: Some(@vocab.EcdsaCurve::Secp256k1),
    current_epoch: key_epoch,
    revoked: false,
  })
  self.keys.set(phys_hex, {
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
    secret: Secp256k1(secret, q),
    allow_prehashed: policy.allow_prehashed,
  })
  Ok({
    key_id,
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
  })
}

///|
/// Re-attach `P-256` secret material to a key record recovered from durable journal after restart (`SOL-02`).
/// Strictly enforces exact persisted `current_epoch`, non-revoked status, and alias match.
pub fn EcdsaCustodySigner::reload_recovered_p256_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarP256,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let phys_hex = match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let q = match @curve.scalar_mul_base_ct_p256(secret).to_affine() {
    Some(pt) => pt
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
  }
  self.persisted_keys.set(phys_hex, {
    curve: Some(@vocab.EcdsaCurve::P256),
    current_epoch: key_epoch,
    revoked: false,
  })
  self.keys.set(phys_hex, {
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
    secret: P256(secret, q),
    allow_prehashed: policy.allow_prehashed,
  })
  Ok({
    key_id,
    physical_key_id,
    physical_key_hex: phys_hex,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
  })
}

///|
fn EcdsaCustodySigner::resolve_active_key(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
) -> Result[StoredKeyRecord, @crypto_types.ProtocolErrorCode] {
  let mapped_hex = match self.aliases.get(handle.key_id) {
    Some(h) => h
    None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  if mapped_hex != handle.physical_key_hex {
    return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  match self.persisted_keys.get(mapped_hex) {
    Some(meta) => {
      if meta.revoked {
        return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
      }
      if meta.current_epoch != handle.key_epoch {
        return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
      }
    }
    None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  let rec = match self.keys.get(mapped_hex) {
    Some(r) => r
    None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  if rec.physical_key_id != handle.physical_key_id ||
    rec.key_epoch != handle.key_epoch {
    return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  if rec.curve != handle.curve {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  Ok(rec)
}

///|
/// Permanently revoke the physical key bound to `handle`, durably commit the revocation,
/// AND delete the secret-bearing key record from signer memory (`CAG-15`, `SOL-03`).
pub fn EcdsaCustodySigner::revoke_key(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let saved = self.journal.clone_snapshot()
  self.journal.upsert_key_meta(
    handle.key_id,
    rec.physical_key_hex,
    rec.key_epoch,
    true,
  )
  match self.flush_sink_if_present(handle.key_id, "") {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      return Err(e)
    }
  }
  self.persisted_keys.set(rec.physical_key_hex, {
    curve: Some(rec.curve),
    current_epoch: rec.key_epoch,
    revoked: true,
  })
  // Delete the secret-bearing record from memory so revoked secrets are never retained (`SOL-03`)
  self.keys.remove(rec.physical_key_hex)
  Ok(())
}

///|
/// Mint a physically-bound `PrehashedSignCap` (`CR-02`, `CR-07`, `D1-F1`, `MED-01`).
/// Requires BOTH an explicit `PrehashAuthority` bound to this signer lineage AND an active
/// non-revoked key imported with `allow_prehashed = true` (fails closed with `ForbiddenCapability`
/// for standard transcript-only keys!).
pub fn EcdsaCustodySigner::authorize_prehashed_cap(
  self : EcdsaCustodySigner,
  authority : PrehashAuthority,
  handle : EcdsaKeyHandle,
  reason : String,
) -> Result[PrehashedSignCap, @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(reason) || !has_non_whitespace(authority.authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if authority.signer_lineage_id != self.journal.lineage_id() {
    return Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation)
  }
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if !rec.allow_prehashed {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  Ok({
    curve: handle.curve,
    key_id: handle.key_id,
    key_epoch: handle.key_epoch,
    reason,
    bound_physical_key_id: rec.physical_key_id,
    bound_physical_key_hex: rec.physical_key_hex,
    signer_lineage_id: self.journal.lineage_id(),
  })
}

///|
/// Register a second handle alias pointing to the SAME underlying physical key (`FM-Q3`).
pub fn EcdsaCustodySigner::register_alias(
  self : EcdsaCustodySigner,
  alias_key_id : String,
  existing : EcdsaKeyHandle,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(alias_key_id) || contains_wire_sep(alias_key_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let rec = match self.resolve_active_key(existing) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match self.aliases.get(alias_key_id) {
    Some(prev_phys_hex) =>
      if prev_phys_hex != rec.physical_key_hex {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
    None => ()
  }
  let saved = self.journal.clone_snapshot()
  self.journal.upsert_key_meta(
    alias_key_id,
    rec.physical_key_hex,
    rec.key_epoch,
    false,
  )
  match self.flush_sink_if_present(alias_key_id, "") {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      return Err(e)
    }
  }
  self.aliases.set(alias_key_id, rec.physical_key_hex)
  Ok({
    key_id: alias_key_id,
    physical_key_id: rec.physical_key_id,
    physical_key_hex: rec.physical_key_hex,
    key_epoch: rec.key_epoch,
    curve: rec.curve,
  })
}

///|
/// Return the stored authenticated public key bound at import.
/// Enforces full alias, epoch, revocation, and curve validation (`D1-F9`).
pub fn EcdsaCustodySigner::stored_public_key(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
) -> Result[EcdsaStoredPublicKey, @crypto_types.ProtocolErrorCode] {
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match rec.secret {
    Secp256k1(_, q) => Ok(Secp256k1(q))
    P256(_, q) => Ok(P256(q))
  }
}

///|
pub fn EcdsaCustodySigner::journal_entry_count(self : EcdsaCustodySigner) -> Int {
  self.journal.entry_count()
}

///|
pub fn EcdsaCustodySigner::reservation_state(
  self : EcdsaCustodySigner,
  reservation_key : String,
) -> EcdsaReservationState? {
  let nonce_hex = reservation_nonce_hex(reservation_key)
  if nonce_hex.length() != 64 {
    return None
  }
  self.reservations.get(nonce_hex)
}

///|
fn profile_curve_and_low_s(
  profile_id : String,
) -> Result[(@vocab.EcdsaCurve, Bool), @crypto_types.ProtocolErrorCode] {
  match profile_id {
    "Secp256k1Cip49" => Ok((@vocab.EcdsaCurve::Secp256k1, true))
    "Secp256k1BitcoinDer" => Ok((@vocab.EcdsaCurve::Secp256k1, true))
    "Secp256k1Der" => Ok((@vocab.EcdsaCurve::Secp256k1, false))
    "Secp256k1P1363" => Ok((@vocab.EcdsaCurve::Secp256k1, false))
    "P256Der" => Ok((@vocab.EcdsaCurve::P256, false))
    "P256P1363" => Ok((@vocab.EcdsaCurve::P256, false))
    "P256FipsCustody" => Ok((@vocab.EcdsaCurve::P256, false))
    _ => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
}

///|
fn default_zero_policy_for_profile(profile_id : String) -> ZeroComponentPolicy {
  if profile_id == "P256FipsCustody" {
    FipsFailClosed
  } else {
    Rfc6979Retry(MAX_RFC6979_RETRIES)
  }
}

///|
fn clone_digest32(d : @crypto_types.Digest32) -> @crypto_types.Digest32 {
  let raw = d.to_bytes()
  let copy = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    copy[i] = raw[i]
  }
  let res = @crypto_types.Digest32::from_fixed(copy).unwrap()
  wipe_byte_array(copy)
  res
}

///|
fn build_reservation_key(
  curve : @vocab.EcdsaCurve,
  profile_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  digest : @crypto_types.Digest32,
  retry_idx : Int,
) -> @vocab.EcdsaNonceReservationKey {
  let digest_mod_n_hex = match curve {
    @vocab.EcdsaCurve::Secp256k1 =>
      @field.bits2int_mod_n_secp256k1(digest).to_hex_be()
    @vocab.EcdsaCurve::P256 => @field.bits2int_mod_n_p256(digest).to_hex_be()
  }
  { curve, profile_id, physical_key_id, key_epoch, digest_mod_n_hex, retry_idx }
}

///|
/// Explicitly reconcile an `Unresolved` reservation under operator authority (`FM-Q3`, `D1-F9`, `CR-04`).
/// Validates operator identity, reason, and recall epoch, reconciles the underlying `CustodyJournal`,
/// and flushes the durable sink fail-closed.
pub fn EcdsaCustodySigner::reconcile_unresolved(
  self : EcdsaCustodySigner,
  reservation_key : String,
  decision : @custody.ReconciliationDecision,
  authority : @custody.ReconciliationAuthority,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority.operator_id) {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if !has_non_whitespace(authority.reason) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if authority.fresh_recall_epoch <= 0L {
    return Err(@crypto_types.ProtocolErrorCode::StaleTicket)
  }
  let nonce_hex = reservation_nonce_hex(reservation_key)
  if nonce_hex.length() != 64 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  match self.reservations.get(nonce_hex) {
    Some(Unresolved(_)) => ()
    _ => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let req_id = match self.req_id_by_nonce.get(nonce_hex) {
    Some(r) => r
    None => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let saved = self.journal.clone_snapshot()
  let updated = try {
    self.journal.reconcile_unresolved(req_id, decision, authority)
  } catch {
    e => return Err(e.error_code())
  }
  match self.flush_sink_if_present(updated.identity.key_id, req_id) {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      return Err(e)
    }
  }
  match decision {
    ConfirmResolved(dig) => self.reservations.set(nonce_hex, Resolved(dig))
    ConfirmAborted(_) =>
      self.reservations.set(nonce_hex, Resolved(updated.identity.intent_digest))
  }
  Ok(())
}

///|
/// Reserve a single `(curve, profile, physical_key_id, epoch, digest_mod_n, retry_idx)` slot
/// in memory AND in the durable `CustodyJournal` + sink STRICTLY BEFORE deriving `k` (`SOL-02`, `D1-F6`).
fn EcdsaCustodySigner::reserve_attempt_before_derivation(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  rec : StoredKeyRecord,
  profile_id : String,
  digest : @crypto_types.Digest32,
  intent_digest : @crypto_types.Digest32,
  retry_idx : Int,
) -> Result[(String, String, String), @crypto_types.ProtocolErrorCode] {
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
  match self.reservations.get(nonce_hex) {
    Some(Unresolved(_)) =>
      return Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome)
    Some(Pending) =>
      return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    Some(Resolved(_)) =>
      return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    None => ()
  }

  let req_id = "ecdsa-req-" + self.next_req_seq.to_string()
  self.next_req_seq = self.next_req_seq + 1L
  let req_ident : @crypto_types.RequestIdentity = {
    request_id: req_id,
    intent_digest,
    key_id: handle.key_id,
    key_epoch: rec.key_epoch,
  }
  let saved = self.journal.clone_snapshot()
  try {
    // D1-F6: physical_key_hex is the 5th arg; provider_id ("ecdsa-custody-signer") is the 7th arg!
    self.journal.record_pending(
      req_ident,
      @crypto_types.KeyOperation::Sign,
      Some(nonce_ident),
      rec.physical_key_hex,
      rec.key_epoch,
      ECDSA_PROVIDER_ID,
    )
  } catch {
    e => {
      self.journal.restore_snapshot(saved)
      return Err(e.error_code())
    }
  }
  match self.flush_sink_if_present(handle.key_id, req_id) {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      self.reservations.set(nonce_hex, Unresolved("journal-pending-flush-failed"))
      return Err(e)
    }
  }
  self.req_id_by_nonce.set(nonce_hex, req_id)
  self.reservations.set(nonce_hex, Pending)
  Ok((req_id, rkey_str, nonce_hex))
}

///|
/// Fail-closed journal resolution + durable sink flush BEFORE releasing signature (`CAG-13`, `SOL-02`).
fn EcdsaCustodySigner::finalize_journal_resolved(
  self : EcdsaCustodySigner,
  key_id : String,
  req_id : String,
  nonce_hex : String,
  out_digest : @crypto_types.Digest32,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  let saved = self.journal.clone_snapshot()
  try {
    let _ = self.journal.mark_resolved(req_id, out_digest)
  } catch {
    e => {
      self.reservations.set(
        nonce_hex,
        Unresolved("journal-mark-resolved-failed"),
      )
      return Err(e.error_code())
    }
  }
  match self.flush_sink_if_present(key_id, req_id) {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      self.reservations.set(
        nonce_hex,
        Unresolved("journal-resolve-flush-failed"),
      )
      return Err(e)
    }
  }
  self.reservations.set(nonce_hex, Resolved(out_digest))
  Ok(())
}

///|
/// Fail-closed journal rejection + durable sink flush on zero-component / aborted attempt.
fn EcdsaCustodySigner::finalize_journal_rejected(
  self : EcdsaCustodySigner,
  key_id : String,
  req_id : String,
  nonce_hex : String,
  code : @crypto_types.ProtocolErrorCode,
  intent_digest : @crypto_types.Digest32,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  let saved = self.journal.clone_snapshot()
  try {
    let _ = self.journal.mark_rejected(req_id, code, false)
  } catch {
    je => {
      self.reservations.set(
        nonce_hex,
        Unresolved("journal-mark-rejected-failed"),
      )
      return Err(je.error_code())
    }
  }
  match self.flush_sink_if_present(key_id, req_id) {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      self.reservations.set(
        nonce_hex,
        Unresolved("journal-reject-flush-failed"),
      )
      return Err(e)
    }
  }
  self.reservations.set(nonce_hex, Resolved(intent_digest))
  Ok(())
}

///|
/// Fence reservation as `Unresolved` on mandatory `self_verify` failure.
fn EcdsaCustodySigner::fence_self_verify_failure(
  self : EcdsaCustodySigner,
  key_id : String,
  req_id : String,
  nonce_hex : String,
) -> Unit {
  try {
    let _ = self.journal.mark_unresolved(req_id, "self-verify-failed")
  } catch {
    _ => ()
  }
  let _ = self.flush_sink_if_present(key_id, req_id)
  self.reservations.set(nonce_hex, Unresolved("self-verify-failed"))
}

///|
/// Encode P1363/DER outputs and commit fail-closed journal resolution + sink flush before releasing signature.
fn EcdsaCustodySigner::finalize_signed_release(
  self : EcdsaCustodySigner,
  key_id : String,
  curve : @vocab.EcdsaCurve,
  profile_id : String,
  r_bytes : Bytes,
  s_bytes : Bytes,
  retry_idx_used : Int,
  was_high_s : Bool,
  req_id : String,
  rkey_str : String,
  nonce_hex : String,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  let raw_sig : @codec.RawEcdsaSignature = { r: r_bytes, s: s_bytes }
  let p1363_bytes = try {
    @codec.encode_ecdsa_p1363(raw_sig)
  } catch {
    e => {
      self.reservations.set(nonce_hex, Unresolved("encode-failed"))
      return Err(e.code())
    }
  }
  let der_bytes = try {
    @codec.encode_ecdsa_der(raw_sig)
  } catch {
    e => {
      self.reservations.set(nonce_hex, Unresolved("encode-failed"))
      return Err(e.code())
    }
  }
  let out_digest = @codec.sha256_digest(p1363_bytes)
  match self.finalize_journal_resolved(key_id, req_id, nonce_hex, out_digest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  Ok({
    curve,
    profile_id,
    r_bytes: raw_sig.r,
    s_bytes: raw_sig.s,
    p1363_bytes,
    der_bytes,
    retry_idx: retry_idx_used,
    was_high_s,
    reservation_key: rkey_str,
  })
}

///|
/// Internal core signing with compile-time target gating, pre-reservation policy validation,
/// per-retry pre-derivation durable reservation, stored-`Q` `self_verify`, and fault-injection hooks.
fn EcdsaCustodySigner::sign_digest_internal_with_seam(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  zero_policy : ZeroComponentPolicy,
  fault : EcdsaSignFaultMode,
  seam : ZeroInjectionSeam,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  // 1. Compile-time + runtime target posture gate: signing allowed on Native ONLY (`D1-F3`, `ECDSA-015`)
  if !compile_time_signing_allowed() ||
    !target_ecdsa_capability(self.target).sign_supported {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }

  // 2. Validate profile, handle, curve, and zero-component policy STRICTLY BEFORE reserving any nonce (`D1-F7`, `D1-F11`)
  let (profile_curve, normalize_low_s) = match profile_curve_and_low_s(profile_id) {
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
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.curve != profile_curve {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }

  let intent_digest = @codec.sha256_digest(digest.to_bytes())
  let verify_digest = clone_digest32(digest)

  // 3. Per-retry pre-derivation reservation loop (`SOL-02`):
  //    Each retry_idx is checked, journaled `Pending`, and flushed to durable sink BEFORE RFC 6979 runs!
  for retry_idx = 0; retry_idx <= max_retries; retry_idx = retry_idx + 1 {
    let (req_id, rkey_str, nonce_hex) = match
      self.reserve_attempt_before_derivation(
        handle,
        rec,
        profile_id,
        digest,
        intent_digest,
        retry_idx,
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }

    match rec.secret {
      Secp256k1(d_sec, stored_q) => {
        let attempt_res : Result[RawAttemptSecp256k1, @crypto_types.ProtocolErrorCode] = match
          fault {
          NoFault =>
            sign_raw_secp256k1_attempt(
              d_sec,
              digest,
              normalize_low_s,
              retry_idx,
              seam,
            )
          FlipRPointLimb =>
            match
              sign_raw_secp256k1_attempt(
                d_sec,
                digest,
                normalize_low_s,
                retry_idx,
                seam,
              ) {
              Ok(Signed(base)) => {
                let bad_r_fn = base.r.to_fn().add(@field.FnSecp256k1::one())
                let bad_r = match bad_r_fn.to_nonzero() {
                  Some(v) => v
                  None =>
                    @field.NonZeroScalarSecp256k1::from_u256_checked(
                      @core.U256::one(),
                    ).unwrap()
                }
                Ok(Signed({ ..base, r: bad_r }))
              }
              other => other
            }
          FlipSecretDWithStoredQ | FlipSecretDBuggyRecomputeQ => {
            let d_fault_fn = d_sec.to_nonzero_for_signing().to_fn().add(
              @field.FnSecp256k1::one(),
            )
            let d_fault_nz = match d_fault_fn.to_nonzero() {
              Some(v) => v
              None =>
                @field.NonZeroScalarSecp256k1::from_u256_checked(
                  @core.U256::one(),
                ).unwrap()
            }
            let d_fault = @field.SecretScalarSecp256k1::from_nonzero(d_fault_nz)
            sign_raw_secp256k1_attempt(
              d_fault,
              digest,
              normalize_low_s,
              retry_idx,
              seam,
            )
          }
          ForceConstantNonceK => {
            let k1 = @field.SecretScalarSecp256k1::from_be_bytes(
              @core.U256::one().to_be_bytes(),
            ).unwrap()
            let pt = @curve.scalar_mul_base_ct_secp256k1(k1).to_affine().unwrap()
            let r_nz = @field.fp_to_fn_secp256k1(pt.x()).to_nonzero().unwrap()
            let z = @field.bits2int_mod_n_secp256k1(digest)
            let d_fn = d_sec.to_nonzero_for_signing().to_fn()
            let s_nz = z.add(r_nz.to_fn().mul(d_fn)).to_nonzero().unwrap()
            let (s_low, was_high) = @field.normalize_low_s_secp256k1(s_nz)
            let s_final = if normalize_low_s { s_low } else { s_nz }
            Ok(
              Signed({
                r: r_nz,
                s: s_final,
                retry_idx_used: retry_idx,
                was_high_s: was_high,
              }),
            )
          }
        }

        let signed = match attempt_res {
          Ok(Signed(s)) => s
          Ok(ZeroR | ZeroS) => {
            match
              self.finalize_journal_rejected(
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
          Err(e) => {
            match
              self.finalize_journal_rejected(
                handle.key_id,
                req_id,
                nonce_hex,
                e,
                intent_digest,
              ) {
              Ok(_) => return Err(e)
              Err(je) => return Err(je)
            }
          }
        }

        let verify_q = match fault {
          FlipSecretDBuggyRecomputeQ => {
            let d_fault_fn = d_sec.to_nonzero_for_signing().to_fn().add(
              @field.FnSecp256k1::one(),
            )
            let d_fault_nz = match d_fault_fn.to_nonzero() {
              Some(v) => v
              None =>
                @field.NonZeroScalarSecp256k1::from_u256_checked(
                  @core.U256::one(),
                ).unwrap()
            }
            @curve.scalar_mul_base_ct_secp256k1(
              @field.SecretScalarSecp256k1::from_nonzero(d_fault_nz),
            ).to_affine().unwrap()
          }
          _ => stored_q
        }

        match
          verify_core_secp256k1(
            verify_q,
            verify_digest,
            signed.r.to_fn(),
            signed.s.to_fn(),
            normalize_low_s,
          ) {
          Valid => ()
          Invalid(_) => {
            self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
            return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        }

        return self.finalize_signed_release(
          handle.key_id,
          @vocab.EcdsaCurve::Secp256k1,
          profile_id,
          signed.r.to_be_bytes(),
          signed.s.to_be_bytes(),
          signed.retry_idx_used,
          signed.was_high_s,
          req_id,
          rkey_str,
          nonce_hex,
        )
      }
      P256(d_sec, stored_q) => {
        let attempt_res : Result[RawAttemptP256, @crypto_types.ProtocolErrorCode] = match
          fault {
          NoFault =>
            sign_raw_p256_attempt(
              d_sec,
              digest,
              normalize_low_s,
              retry_idx,
              seam,
            )
          FlipRPointLimb =>
            match
              sign_raw_p256_attempt(
                d_sec,
                digest,
                normalize_low_s,
                retry_idx,
                seam,
              ) {
              Ok(Signed(base)) => {
                let bad_r_fn = base.r.to_fn().add(@field.FnP256::one())
                let bad_r = match bad_r_fn.to_nonzero() {
                  Some(v) => v
                  None =>
                    @field.NonZeroScalarP256::from_u256_checked(
                      @core.U256::one(),
                    ).unwrap()
                }
                Ok(Signed({ ..base, r: bad_r }))
              }
              other => other
            }
          FlipSecretDWithStoredQ | FlipSecretDBuggyRecomputeQ => {
            let d_fault_fn = d_sec.to_nonzero_for_signing().to_fn().add(
              @field.FnP256::one(),
            )
            let d_fault_nz = match d_fault_fn.to_nonzero() {
              Some(v) => v
              None =>
                @field.NonZeroScalarP256::from_u256_checked(
                  @core.U256::one(),
                ).unwrap()
            }
            let d_fault = @field.SecretScalarP256::from_nonzero(d_fault_nz)
            sign_raw_p256_attempt(
              d_fault,
              digest,
              normalize_low_s,
              retry_idx,
              seam,
            )
          }
          ForceConstantNonceK => {
            let k1 = @field.SecretScalarP256::from_be_bytes(
              @core.U256::one().to_be_bytes(),
            ).unwrap()
            let pt = @curve.scalar_mul_base_ct_p256(k1).to_affine().unwrap()
            let r_nz = @field.fp_to_fn_p256(pt.x()).to_nonzero().unwrap()
            let z = @field.bits2int_mod_n_p256(digest)
            let d_fn = d_sec.to_nonzero_for_signing().to_fn()
            let s_nz = z.add(r_nz.to_fn().mul(d_fn)).to_nonzero().unwrap()
            let (s_low, was_high) = @field.normalize_low_s_p256(s_nz)
            let s_final = if normalize_low_s { s_low } else { s_nz }
            Ok(
              Signed({
                r: r_nz,
                s: s_final,
                retry_idx_used: retry_idx,
                was_high_s: was_high,
              }),
            )
          }
        }

        let signed = match attempt_res {
          Ok(Signed(s)) => s
          Ok(ZeroR | ZeroS) => {
            match
              self.finalize_journal_rejected(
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
          Err(e) => {
            match
              self.finalize_journal_rejected(
                handle.key_id,
                req_id,
                nonce_hex,
                e,
                intent_digest,
              ) {
              Ok(_) => return Err(e)
              Err(je) => return Err(je)
            }
          }
        }

        let verify_q = match fault {
          FlipSecretDBuggyRecomputeQ => {
            let d_fault_fn = d_sec.to_nonzero_for_signing().to_fn().add(
              @field.FnP256::one(),
            )
            let d_fault_nz = match d_fault_fn.to_nonzero() {
              Some(v) => v
              None =>
                @field.NonZeroScalarP256::from_u256_checked(
                  @core.U256::one(),
                ).unwrap()
            }
            @curve.scalar_mul_base_ct_p256(
              @field.SecretScalarP256::from_nonzero(d_fault_nz),
            ).to_affine().unwrap()
          }
          _ => stored_q
        }

        match
          verify_core_p256(
            verify_q,
            verify_digest,
            signed.r.to_fn(),
            signed.s.to_fn(),
            normalize_low_s,
          ) {
          Valid => ()
          Invalid(_) => {
            self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
            return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        }

        return self.finalize_signed_release(
          handle.key_id,
          @vocab.EcdsaCurve::P256,
          profile_id,
          signed.r.to_be_bytes(),
          signed.s.to_be_bytes(),
          signed.retry_idx_used,
          signed.was_high_s,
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
/// Internal core signing with reservation, stored-`Q` `self_verify`, and fault-injection hook.
fn EcdsaCustodySigner::sign_digest_internal(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  zero_policy : ZeroComponentPolicy,
  fault : EcdsaSignFaultMode,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.sign_digest_internal_with_seam(
    handle,
    profile_id,
    digest,
    zero_policy,
    fault,
    None,
  )
}

///|
/// Sign a domain-separated `@codec.Transcript` (ordinary safe signing path).
/// When `zero_policy` is omitted, defaults to `FipsFailClosed` on `"P256FipsCustody"`
/// and `Rfc6979Retry(MAX_RFC6979_RETRIES)` on all other profiles (`D1-F7`).
pub fn EcdsaCustodySigner::sign_transcript(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  transcript : @codec.Transcript,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  let digest = try {
    transcript.digest()
  } catch {
    e => return Err(e.code())
  }
  let zp = match zero_policy {
    Some(p) => p
    None => default_zero_policy_for_profile(profile_id)
  }
  self.sign_digest_internal(handle, profile_id, digest, zp, NoFault)
}

///|
/// Sign a raw prehashed 32-byte digest — strictly gated by an explicit custody-minted,
/// physically-bound `PrehashedSignCap` (`CR-02`, `CR-07`, `D1-F1`, `MED-01`).
pub fn EcdsaCustodySigner::sign_prehashed(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  cap : PrehashedSignCap,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(cap.bound_physical_key_id) ||
    cap.bound_physical_key_hex.length() != 64 ||
    !has_non_whitespace(cap.signer_lineage_id) ||
    !has_non_whitespace(cap.reason) {
    return Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation)
  }
  if cap.signer_lineage_id != self.journal.lineage_id() ||
    cap.curve != handle.curve ||
    cap.key_id != handle.key_id ||
    cap.key_epoch != handle.key_epoch ||
    cap.bound_physical_key_id != handle.physical_key_id ||
    cap.bound_physical_key_hex != handle.physical_key_hex {
    return Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation)
  }
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.physical_key_hex != cap.bound_physical_key_hex ||
    rec.physical_key_id != cap.bound_physical_key_id {
    return Err(@crypto_types.ProtocolErrorCode::UnauthorizedOperation)
  }
  if !rec.allow_prehashed {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let zp = match zero_policy {
    Some(p) => p
    None => default_zero_policy_for_profile(profile_id)
  }
  self.sign_digest_internal(handle, profile_id, digest, zp, NoFault)
}
