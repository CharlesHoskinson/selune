///|
/// Custody-confined native ECDSA signing with compile-time target gating,
/// mandatory durable journal sink (`SOL-02`, `CAG-13/14`), strict guarded secret vault
/// (`SOL-03`, `CAG-23/24` — `GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK`, zero at-rest
/// `SecretScalar` on the MoonBit heap, in-C RFC 6979 nonce derivation, unconditional
/// `wipe_u64_array` + `free_secret`), single-curve handle binding, opt-in
/// `PrehashAuthority` + physically-bound `PrehashedSignCap`, pre-derivation 6-tuple
/// nonce reservation per retry index, crash-unresolved retention, and stored-`Q`
/// mandatory `self_verify`.

///|
const ECDSA_PROVIDER_ID : String = "ecdsa-custody-signer"

///|
/// Guarded native secret-arena policy flags (`SOL-03`, `CAG-23/24`), bit-aligned with
/// `libs/crypto_ffi` (`MBCRYPTO_ARENA_FLAG_*`).
pub const VAULT_FLAG_GUARD_PAGES : UInt = 0x02U

///|
pub const VAULT_FLAG_DONTFORK : UInt = 0x04U

///|
pub const VAULT_FLAG_DONTDUMP : UInt = 0x08U

///|
pub const VAULT_FLAG_MLOCK : UInt = 0x10U

///|
/// Mandatory strict guarded-vault policy mask: `GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK = 0x1EU`.
pub const VAULT_REQUIRED_POLICY_FLAGS : UInt = 0x1EU

///|
/// Sealed 4-target adapter to the native guarded secret arena (`F-02`, `SOL-03`, `CAG-23/24`).
/// All fields are strictly `priv` so external callers CANNOT forge `policy_flags`,
/// `wipe_u64_array`, or `derive_k_rfc6979` callbacks. The sole public constructor is
/// `GuardedSecretVault::open_native_strict()`, which on `native` verifies live C11
/// `mbcrypto` policy flags (`GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK = 0x1EU`) and
/// on managed targets (`wasm`, `wasm-gc`, `js`) unconditionally fails closed.
#warnings("-struct_never_constructed")
pub struct GuardedSecretVault {
  priv policy_flags : () -> UInt
  priv alloc_secret : (Bytes) -> Result[UInt64, @crypto_types.ProtocolErrorCode]
  priv free_secret : (UInt64) -> Result[Unit, @crypto_types.ProtocolErrorCode]
  priv read_u64_le4 : (UInt64, FixedArray[UInt64]) -> Result[
    Unit,
    @crypto_types.ProtocolErrorCode,
  ]
  priv wipe_u64_array : (FixedArray[UInt64]) -> Unit
  priv derive_k_rfc6979 : (UInt64, Bytes, Bytes, UInt) -> Result[
    UInt64,
    @crypto_types.ProtocolErrorCode,
  ]
}

///|
/// Verify that the live vault reports ALL mandatory strict protection flags
/// (`GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK = 0x1EU`).
pub fn GuardedSecretVault::has_strict_policy(self : GuardedSecretVault) -> Bool {
  ((self.policy_flags)() & VAULT_REQUIRED_POLICY_FLAGS) ==
  VAULT_REQUIRED_POLICY_FLAGS
}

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
/// production signing supported on `Native` ONLY (with mandatory durable sink + strict `GuardedSecretVault`);
/// pure-MoonBit managed-heap zeroization honestly reported as `"unsupported"`.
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
priv struct PersistedKeyMetaState {
  curve : @vocab.EcdsaCurve?
  current_epoch : Int64
  revoked : Bool
}

///|
/// At-rest key record in `EcdsaCustodySigner` (`SOL-03`): stores ONLY the opaque
/// `vault_handle : UInt64` pointing into the guarded native arena + authenticated
/// public key `Q` + metadata. ZERO `SecretScalar*` resides on the MoonBit heap at rest!
priv struct StoredKeyRecord {
  physical_key_id : String
  physical_key_hex : String
  key_epoch : Int64
  curve : @vocab.EcdsaCurve
  vault_handle : UInt64
  stored_public_key : EcdsaStoredPublicKey
  allow_prehashed : Bool
}

///|
/// Custody-confined ECDSA signer enforcing compile-time native-only signing, mandatory
/// durable `CustodyJournal` sink (`SOL-02`), strict `GuardedSecretVault` (`SOL-03`),
/// single-curve binding, opt-in `PrehashAuthority`, pre-derivation 6-tuple nonce
/// reservation per retry index, crash-unresolved retention, stored-`Q` `self_verify`,
/// and guarded-vault free + wipe on revocation and close.
pub struct EcdsaCustodySigner {
  priv target : @crypto_types.TargetArch
  priv journal : @custody.CustodyJournal
  priv sink : (&@custody.DurableJournalSink)?
  priv file_sink : @custody.FileJournalSink?
  priv vault : GuardedSecretVault?
  priv persisted_keys : Map[String, PersistedKeyMetaState]
  priv keys : Map[String, StoredKeyRecord]
  priv aliases : Map[String, String]
  priv reservations : Map[String, EcdsaReservationState]
  priv req_id_by_nonce : Map[String, String]
  priv mut next_req_seq : Int64
}

///|
/// Mandatory fail-closed durable sink flush (`F-01`, `SOL-02`): rejects `sink is None`
/// OR any non-persistent sink (`!s.is_persistent_storage()`) with `ForbiddenCapability`
/// so a volatile or in-memory signer can NEVER persist or release a signature.
fn EcdsaCustodySigner::flush_sink_required(
  self : EcdsaCustodySigner,
  key_id : String,
  request_id : String,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  match self.sink {
    None => Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
    Some(s) => {
      if !s.is_persistent_storage() {
        return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
      }
      try {
        self.journal.flush_to_sink(s, key_id~, request_id~)
        Ok(())
      } catch {
        e => Err(e.error_code())
      }
    }
  }
}

///|
/// Optional sink flush used only for metadata transitions (`import`/`alias`/`revoke`)
/// so negative-control volatile signers (`sink: None`) can construct handles and prove
/// that every `sign_transcript` / `sign_prehashed` call fails closed (`SOL-02`).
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
fn EcdsaCustodySigner::require_strict_vault(
  self : EcdsaCustodySigner,
) -> Result[GuardedSecretVault, @crypto_types.ProtocolErrorCode] {
  match self.vault {
    Some(v) =>
      if v.has_strict_policy() {
        Ok(v)
      } else {
        Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
      }
    None => Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
}

///|
fn EcdsaCustodySigner::from_recovered_journal(
  target : @crypto_types.TargetArch,
  journal : @custody.CustodyJournal,
  sink : (&@custody.DurableJournalSink)?,
  file_sink : @custody.FileJournalSink?,
  vault : GuardedSecretVault?,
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

  let next_seq = entries.length().to_int64() +
    journal.sequence_u64().reinterpret_as_int64() +
    1L
  {
    target,
    journal,
    sink,
    file_sink,
    vault,
    persisted_keys,
    keys: Map([]),
    aliases,
    reservations,
    req_id_by_nonce,
    next_req_seq: next_seq,
  }
}

///|
/// Non-signing volatile (`sink: None`) constructor retained ONLY for read-only / negative-control
/// testing (`SOL-02`). Every `sign_transcript` and `sign_prehashed` call on a signer created via
/// `new` FAILS CLOSED with `Err(ForbiddenCapability)`.
pub fn EcdsaCustodySigner::new(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  vault? : GuardedSecretVault? = None,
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
    vault,
    persisted_keys: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    req_id_by_nonce: Map([]),
    next_req_seq: 1L,
  })
}

///|
/// Non-signing volatile (`sink: None`) constructor with `PrehashAuthority` for negative-control
/// testing (`SOL-02`). Every `sign_transcript` and `sign_prehashed` call FAILS CLOSED with
/// `Err(ForbiddenCapability)`.
pub fn EcdsaCustodySigner::new_with_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  authority_id : String,
  vault? : GuardedSecretVault? = None,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match EcdsaCustodySigner::new(target, journal_seed, vault~) {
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
/// Create a fresh signer backed by a persistent `@custody.DurableJournalSink` AND strict
/// `GuardedSecretVault` (`F-01`, `F-02`, `SOL-02`, `SOL-03`). Rejects non-persistent
/// sinks (including `MemoryJournalSink`) and weak vault policy flags immediately.
pub fn EcdsaCustodySigner::with_journal_sink(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  vault~ : GuardedSecretVault,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  if !sink.is_persistent_storage() || !vault.has_strict_policy() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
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
    vault: Some(vault),
    persisted_keys: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    req_id_by_nonce: Map([]),
    next_req_seq: 1L,
  })
}

///|
/// Create a fresh persistent sink-backed + guarded-vault signer with an explicit opt-in
/// `PrehashAuthority` (`F-01`, `F-02`, `SOL-02`, `SOL-03`, `CR-07`).
pub fn EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !sink.is_persistent_storage() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match
    EcdsaCustodySigner::with_journal_sink(target, journal_seed, sink, vault~) {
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
/// Recover a signer from an existing persistent `@custody.DurableJournalSink` with a strict
/// `GuardedSecretVault` (`F-01`, `F-02`, `SOL-02`, `SOL-03`). Rejects non-persistent sinks
/// (including `MemoryJournalSink`) immediately with `ForbiddenCapability`.
pub fn EcdsaCustodySigner::recover_from_sink(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  vault~ : GuardedSecretVault,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  if !sink.is_persistent_storage() || !vault.has_strict_policy() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let journal = try {
    @custody.CustodyJournal::restore_from_sink(sink, journal_seed)
  } catch {
    e => return Err(e.error_code())
  }
  Ok(
    EcdsaCustodySigner::from_recovered_journal(
      target,
      journal,
      Some(sink),
      None,
      Some(vault),
    ),
  )
}

///|
/// Recover a persistent sink-backed + guarded-vault signer with an explicit opt-in
/// `PrehashAuthority` (`F-01`, `F-02`, `SOL-02`, `SOL-03`, `CR-07`).
pub fn EcdsaCustodySigner::recover_from_sink_with_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !sink.is_persistent_storage() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match
    EcdsaCustodySigner::recover_from_sink(target, journal_seed, sink, vault~) {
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
/// Production signing constructor: durable native custody signer backed by POSIX
/// `@custody.FileJournalSink` at `sink_path` AND a strict `GuardedSecretVault` (`SOL-02`, `SOL-03`).
/// Fails closed on managed targets, weak vault policy flags, or pre-existing journal directory.
pub fn EcdsaCustodySigner::new_durable(
  sink_path : String,
  journal_seed : Bytes,
  vault~ : GuardedSecretVault,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  if !compile_time_signing_allowed() || !vault.has_strict_policy() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let fsink = try {
    @custody.FileJournalSink::open(sink_path)
  } catch {
    e => return Err(e.error_code())
  }
  if !fsink.is_persistent_storage() {
    fsink.close()
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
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
    vault: Some(vault),
    persisted_keys: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    req_id_by_nonce: Map([]),
    next_req_seq: 1L,
  })
}

///|
/// Production signing constructor with explicit opt-in `PrehashAuthority` (`SOL-02`, `SOL-03`, `CR-07`).
pub fn EcdsaCustodySigner::new_durable_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match
    EcdsaCustodySigner::new_durable(sink_path, journal_seed, vault~) {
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
/// Production recovery constructor: recover durable native custody signer from `sink_path`
/// after process restart with a strict `GuardedSecretVault` (`SOL-02`, `SOL-03`).
pub fn EcdsaCustodySigner::recover_from_journal(
  sink_path : String,
  journal_seed : Bytes,
  vault~ : GuardedSecretVault,
) -> Result[EcdsaCustodySigner, @crypto_types.ProtocolErrorCode] {
  if !compile_time_signing_allowed() || !vault.has_strict_policy() {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let fsink = try {
    @custody.FileJournalSink::open(sink_path)
  } catch {
    e => return Err(e.error_code())
  }
  if !fsink.is_persistent_storage() {
    fsink.close()
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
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
      Some(vault),
    ),
  )
}

///|
/// Production recovery constructor with explicit opt-in `PrehashAuthority` (`SOL-02`, `SOL-03`, `CR-07`).
pub fn EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(EcdsaCustodySigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  if !has_non_whitespace(authority_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let signer = match
    EcdsaCustodySigner::recover_from_journal(sink_path, journal_seed, vault~) {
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
/// Free all live secret handles in the guarded vault, clear key table, and release any open
/// POSIX `FileJournalSink` directory lock cleanly (`SOL-03`).
pub fn EcdsaCustodySigner::close(self : EcdsaCustodySigner) -> Unit {
  match self.vault {
    Some(vault) =>
      self.keys.each(fn(_k, rec) {
        let _ = (vault.free_secret)(rec.vault_handle)
      })
    None => ()
  }
  self.keys.clear()
  match self.file_sink {
    Some(fs) => fs.close()
    None => ()
  }
}

///|
/// Compute authenticated `Q = [d]G` for `secp256k1` by reading `d` from `vault_handle` into
/// a transient 4-element `FixedArray[UInt64]` and UNCONDITIONALLY wiping it via `vault.wipe_u64_array` (`SOL-03`).
fn derive_stored_pub_secp256k1_from_vault(
  vault : GuardedSecretVault,
  vault_handle : UInt64,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  let d_limbs = FixedArray::make(4, 0UL)
  let res : Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] = match
    (vault.read_u64_le4)(vault_handle, d_limbs) {
    Ok(_) => {
      let d_u = @core.U256::from_limbs(
        d_limbs[0],
        d_limbs[1],
        d_limbs[2],
        d_limbs[3],
      )
      match @field.NonZeroScalarSecp256k1::from_u256_checked(d_u) {
        Ok(d_nz) =>
          match
            @curve.scalar_mul_base_ct_secp256k1(
              @field.SecretScalarSecp256k1::from_nonzero(d_nz),
            ).to_affine() {
            Some(pt) => Ok(pt)
            None => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        Err(e) => Err(e)
      }
    }
    Err(e) => Err(e)
  }
  (vault.wipe_u64_array)(d_limbs)
  res
}

///|
/// Compute authenticated `Q = [d]G` for `P-256` by reading `d` from `vault_handle` into
/// a transient 4-element `FixedArray[UInt64]` and UNCONDITIONALLY wiping it via `vault.wipe_u64_array` (`SOL-03`).
fn derive_stored_pub_p256_from_vault(
  vault : GuardedSecretVault,
  vault_handle : UInt64,
) -> Result[@curve.AffinePointP256, @crypto_types.ProtocolErrorCode] {
  let d_limbs = FixedArray::make(4, 0UL)
  let res : Result[@curve.AffinePointP256, @crypto_types.ProtocolErrorCode] = match
    (vault.read_u64_le4)(vault_handle, d_limbs) {
    Ok(_) => {
      let d_u = @core.U256::from_limbs(
        d_limbs[0],
        d_limbs[1],
        d_limbs[2],
        d_limbs[3],
      )
      match @field.NonZeroScalarP256::from_u256_checked(d_u) {
        Ok(d_nz) =>
          match
            @curve.scalar_mul_base_ct_p256(
              @field.SecretScalarP256::from_nonzero(d_nz),
            ).to_affine() {
            Some(pt) => Ok(pt)
            None => Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        Err(e) => Err(e)
      }
    }
    Err(e) => Err(e)
  }
  (vault.wipe_u64_array)(d_limbs)
  res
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
/// Reject binding the same guarded `vault_handle` to two distinct physical keys (prevents
/// cross-key use-after-free / double-free when one key is rotated or revoked).
fn EcdsaCustodySigner::check_vault_handle_not_aliased(
  self : EcdsaCustodySigner,
  phys_hex : String,
  vault_handle : UInt64,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  for entry in self.keys {
    if entry.0 != phys_hex && entry.1.vault_handle == vault_handle {
      return Err(@crypto_types.ProtocolErrorCode::ConflictDetected)
    }
  }
  Ok(())
}

///|
/// Register a `secp256k1` key already allocated in the guarded native vault (`SOL-03`).
/// Validates strict vault policy flags, derives stored `Q` via guarded `read_u64_le4` +
/// unconditional `wipe_u64_array`, persists metadata, and stores ONLY `vault_handle` + `Q`.
pub fn EcdsaCustodySigner::import_secp256k1_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : UInt64,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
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
  match self.check_vault_handle_not_aliased(phys_hex, vault_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let q = match derive_stored_pub_secp256k1_from_vault(vault, vault_handle) {
    Ok(pt) => pt
    Err(e) => return Err(e)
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
  match self.keys.get(phys_hex) {
    Some(old_rec) =>
      if old_rec.vault_handle != vault_handle {
        let _ = (vault.free_secret)(old_rec.vault_handle)
      }
    None => ()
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
    vault_handle,
    stored_public_key: Secp256k1(q),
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
/// Import a `secp256k1` secret key with explicit custody policy into the guarded vault (`CR-07`, `CAG-15`, `SOL-02`, `SOL-03`).
/// Stores ONLY the guarded `vault_handle` + authenticated `Q` (ZERO at-rest `SecretScalar` on MoonBit heap).
pub fn EcdsaCustodySigner::import_secp256k1_key_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarSecp256k1,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Check preconditions BEFORE allocating a guarded vault slot
  match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault_handle = match
    (vault.alloc_secret)(secret.to_nonzero_for_signing().to_be_bytes()) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match
    self.import_secp256k1_vault_handle(
      key_id,
      physical_key_id,
      key_epoch,
      vault_handle,
      policy,
    ) {
    Ok(handle) => Ok(handle)
    Err(e) => {
      let _ = (vault.free_secret)(vault_handle)
      Err(e)
    }
  }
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
/// Register a `P-256` key already allocated in the guarded native vault (`SOL-03`).
pub fn EcdsaCustodySigner::import_p256_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : UInt64,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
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
  match self.check_vault_handle_not_aliased(phys_hex, vault_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let q = match derive_stored_pub_p256_from_vault(vault, vault_handle) {
    Ok(pt) => pt
    Err(e) => return Err(e)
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
  match self.keys.get(phys_hex) {
    Some(old_rec) =>
      if old_rec.vault_handle != vault_handle {
        let _ = (vault.free_secret)(old_rec.vault_handle)
      }
    None => ()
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
    vault_handle,
    stored_public_key: P256(q),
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
/// Import a `P-256` secret key with explicit custody policy into the guarded vault (`CR-07`, `CAG-15`, `SOL-02`, `SOL-03`).
/// Stores ONLY the guarded `vault_handle` + authenticated `Q` (ZERO at-rest `SecretScalar` on MoonBit heap).
pub fn EcdsaCustodySigner::import_p256_key_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarP256,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault_handle = match
    (vault.alloc_secret)(secret.to_nonzero_for_signing().to_be_bytes()) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match
    self.import_p256_vault_handle(
      key_id,
      physical_key_id,
      key_epoch,
      vault_handle,
      policy,
    ) {
    Ok(handle) => Ok(handle)
    Err(e) => {
      let _ = (vault.free_secret)(vault_handle)
      Err(e)
    }
  }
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
/// Re-attach a pre-allocated guarded `secp256k1` `vault_handle` for a key recovered after restart
/// without materializing `SecretScalarSecp256k1` on the MoonBit heap (`SOL-02`, `SOL-03`).
pub fn EcdsaCustodySigner::reload_recovered_secp256k1_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : UInt64,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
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
  match self.check_vault_handle_not_aliased(phys_hex, vault_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let q = match derive_stored_pub_secp256k1_from_vault(vault, vault_handle) {
    Ok(pt) => pt
    Err(e) => return Err(e)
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
    vault_handle,
    stored_public_key: Secp256k1(q),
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
/// Re-attach `secp256k1` secret material into the guarded vault for a key recovered after restart (`SOL-02`, `SOL-03`).
pub fn EcdsaCustodySigner::reload_recovered_secp256k1_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarSecp256k1,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault_handle = match
    (vault.alloc_secret)(secret.to_nonzero_for_signing().to_be_bytes()) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match
    self.reload_recovered_secp256k1_vault_handle(
      key_id,
      physical_key_id,
      key_epoch,
      vault_handle,
      policy~,
    ) {
    Ok(handle) => Ok(handle)
    Err(e) => {
      let _ = (vault.free_secret)(vault_handle)
      Err(e)
    }
  }
}

///|
/// Re-attach a pre-allocated guarded `P-256` `vault_handle` for a key recovered after restart
/// without materializing `SecretScalarP256` on the MoonBit heap (`SOL-02`, `SOL-03`).
pub fn EcdsaCustodySigner::reload_recovered_p256_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : UInt64,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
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
  match self.check_vault_handle_not_aliased(phys_hex, vault_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let q = match derive_stored_pub_p256_from_vault(vault, vault_handle) {
    Ok(pt) => pt
    Err(e) => return Err(e)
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
    vault_handle,
    stored_public_key: P256(q),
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
/// Re-attach `P-256` secret material into the guarded vault for a key recovered after restart (`SOL-02`, `SOL-03`).
pub fn EcdsaCustodySigner::reload_recovered_p256_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret : @field.SecretScalarP256,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault_handle = match
    (vault.alloc_secret)(secret.to_nonzero_for_signing().to_be_bytes()) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match
    self.reload_recovered_p256_vault_handle(
      key_id,
      physical_key_id,
      key_epoch,
      vault_handle,
      policy~,
    ) {
    Ok(handle) => Ok(handle)
    Err(e) => {
      let _ = (vault.free_secret)(vault_handle)
      Err(e)
    }
  }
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
/// call `vault.free_secret(rec.vault_handle)` to `explicit_bzero` and release the guarded slot,
/// AND erase the key record from signer memory (`CAG-15`, `SOL-03`).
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
  self.keys.remove(rec.physical_key_hex)
  match self.vault {
    Some(vault) => (vault.free_secret)(rec.vault_handle)
    None => Ok(())
  }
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
  Ok(rec.stored_public_key)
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
/// and flushes the mandatory durable sink fail-closed (`SOL-02`).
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
  match self.flush_sink_required(updated.identity.key_id, req_id) {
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
/// in memory AND in the durable `CustodyJournal` + mandatory sink STRICTLY BEFORE deriving `k`
/// (`SOL-02`, `D1-F6`).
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
  match self.flush_sink_required(handle.key_id, req_id) {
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
/// Fail-closed journal resolution + mandatory durable sink flush BEFORE releasing signature (`CAG-13`, `SOL-02`).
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
  match self.flush_sink_required(key_id, req_id) {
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
/// Fail-closed journal rejection + mandatory durable sink flush on zero-component / aborted attempt.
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
  match self.flush_sink_required(key_id, req_id) {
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
  let _ = self.flush_sink_required(key_id, req_id)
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
/// Execute a single `secp256k1` signing attempt strictly through `GuardedSecretVault` (`SOL-03`):
/// - Derives `k_handle` inside guarded C memory via `vault.derive_k_rfc6979` (ZERO managed `Bytes` of `d`/`K`/`V`/`k`)
/// - Reads `k_limbs` and `d_limbs` via `vault.read_u64_le4` into transient 4-element `FixedArray[UInt64]`
/// - UNCONDITIONALLY calls `vault.wipe_u64_array(k_limbs)`, `vault.wipe_u64_array(d_limbs)`,
///   AND `vault.free_secret(k_handle)` on EVERY exit path (success, zero-component, or error)!
fn sign_guarded_secp256k1_attempt(
  vault : GuardedSecretVault,
  vault_handle : UInt64,
  digest : @crypto_types.Digest32,
  normalize_low_s : Bool,
  retry_idx : Int,
  fault : EcdsaSignFaultMode,
  seam : ZeroInjectionSeam,
) -> Result[RawAttemptSecp256k1, @crypto_types.ProtocolErrorCode] {
  let order_be32 = @field.secp256k1_n().to_be_bytes()
  let k_handle = match
    (vault.derive_k_rfc6979)(
      vault_handle,
      digest.to_bytes(),
      order_be32,
      retry_idx.reinterpret_as_uint(),
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let k_limbs = FixedArray::make(4, 0UL)
  let d_limbs = FixedArray::make(4, 0UL)
  let z = @field.bits2int_mod_n_secp256k1(digest)

  let attempt_res : Result[RawAttemptSecp256k1, @crypto_types.ProtocolErrorCode] = match
    (vault.read_u64_le4)(k_handle, k_limbs) {
    Err(e) => Err(e)
    Ok(_) =>
      match (vault.read_u64_le4)(vault_handle, d_limbs) {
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
              let k_sec = @field.SecretScalarSecp256k1::from_nonzero(k_nz)
              let (d_fn_eff, buggy_q_opt) : (
                @field.FnSecp256k1,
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
                  (df_nz.to_fn(), None)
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
                  let q_buggy = @curve.scalar_mul_base_ct_secp256k1(
                    @field.SecretScalarSecp256k1::from_nonzero(df_nz),
                  ).to_affine()
                  (df_nz.to_fn(), q_buggy)
                }
                _ => (d_nz.to_fn(), None)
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
                None => Ok(ZeroR)
                Some(r_nz_base) => {
                  let k_inv = k_nz.inv().to_fn()
                  let s_fn = k_inv.mul(z.add(r_nz_base.to_fn().mul(d_fn_eff)))
                  let s_effective = match seam {
                    ForceZeroSAtRetry(t) =>
                      if t == retry_idx {
                        @field.FnSecp256k1::zero()
                      } else {
                        s_fn
                      }
                    _ => s_fn
                  }
                  match s_effective.to_nonzero() {
                    None => Ok(ZeroS)
                    Some(s_nz) => {
                      let (s_low, was_high) = @field.normalize_low_s_secp256k1(s_nz)
                      let s_final = if normalize_low_s { s_low } else { s_nz }
                      let r_final = match fault {
                        FlipRPointLimb => {
                          let bad_r_fn = r_nz_base.to_fn().add(@field.FnSecp256k1::one())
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
                        Signed(
                          {
                            r: r_final,
                            s: s_final,
                            retry_idx_used: retry_idx,
                            was_high_s: was_high,
                          },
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

  // Unconditional cleanup on EVERY exit path (`SOL-03`, `CAG-23/24`)
  (vault.wipe_u64_array)(k_limbs)
  (vault.wipe_u64_array)(d_limbs)
  let free_res = (vault.free_secret)(k_handle)
  match (attempt_res, free_res) {
    (Ok(v), Ok(_)) => Ok(v)
    (Err(e), _) => Err(e)
    (Ok(_), Err(fe)) => Err(fe)
  }
}

///|
/// Execute a single `P-256` signing attempt strictly through `GuardedSecretVault` (`SOL-03`):
/// - Derives `k_handle` inside guarded C memory via `vault.derive_k_rfc6979` (ZERO managed `Bytes` of `d`/`K`/`V`/`k`)
/// - Reads `k_limbs` and `d_limbs` via `vault.read_u64_le4` into transient 4-element `FixedArray[UInt64]`
/// - UNCONDITIONALLY calls `vault.wipe_u64_array(k_limbs)`, `vault.wipe_u64_array(d_limbs)`,
///   AND `vault.free_secret(k_handle)` on EVERY exit path (success, zero-component, or error)!
fn sign_guarded_p256_attempt(
  vault : GuardedSecretVault,
  vault_handle : UInt64,
  digest : @crypto_types.Digest32,
  normalize_low_s : Bool,
  retry_idx : Int,
  fault : EcdsaSignFaultMode,
  seam : ZeroInjectionSeam,
) -> Result[RawAttemptP256, @crypto_types.ProtocolErrorCode] {
  let order_be32 = @field.p256_n().to_be_bytes()
  let k_handle = match
    (vault.derive_k_rfc6979)(
      vault_handle,
      digest.to_bytes(),
      order_be32,
      retry_idx.reinterpret_as_uint(),
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let k_limbs = FixedArray::make(4, 0UL)
  let d_limbs = FixedArray::make(4, 0UL)
  let z = @field.bits2int_mod_n_p256(digest)

  let attempt_res : Result[RawAttemptP256, @crypto_types.ProtocolErrorCode] = match
    (vault.read_u64_le4)(k_handle, k_limbs) {
    Err(e) => Err(e)
    Ok(_) =>
      match (vault.read_u64_le4)(vault_handle, d_limbs) {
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
              let k_sec = @field.SecretScalarP256::from_nonzero(k_nz)
              let (d_fn_eff, buggy_q_opt) : (
                @field.FnP256,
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
                  (df_nz.to_fn(), None)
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
                  let q_buggy = @curve.scalar_mul_base_ct_p256(
                    @field.SecretScalarP256::from_nonzero(df_nz),
                  ).to_affine()
                  (df_nz.to_fn(), q_buggy)
                }
                _ => (d_nz.to_fn(), None)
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
                None => Ok(ZeroR)
                Some(r_nz_base) => {
                  let k_inv = k_nz.inv().to_fn()
                  let s_fn = k_inv.mul(z.add(r_nz_base.to_fn().mul(d_fn_eff)))
                  let s_effective = match seam {
                    ForceZeroSAtRetry(t) =>
                      if t == retry_idx {
                        @field.FnP256::zero()
                      } else {
                        s_fn
                      }
                    _ => s_fn
                  }
                  match s_effective.to_nonzero() {
                    None => Ok(ZeroS)
                    Some(s_nz) => {
                      let (s_low, was_high) = @field.normalize_low_s_p256(s_nz)
                      let s_final = if normalize_low_s { s_low } else { s_nz }
                      let r_final = match fault {
                        FlipRPointLimb => {
                          let bad_r_fn = r_nz_base.to_fn().add(@field.FnP256::one())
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
                        Signed(
                          {
                            r: r_final,
                            s: s_final,
                            retry_idx_used: retry_idx,
                            was_high_s: was_high,
                          },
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

  // Unconditional cleanup on EVERY exit path (`SOL-03`, `CAG-23/24`)
  (vault.wipe_u64_array)(k_limbs)
  (vault.wipe_u64_array)(d_limbs)
  let free_res = (vault.free_secret)(k_handle)
  match (attempt_res, free_res) {
    (Ok(v), Ok(_)) => Ok(v)
    (Err(e), _) => Err(e)
    (Ok(_), Err(fe)) => Err(fe)
  }
}

///|
/// Internal core signing with compile-time target gating, mandatory durable sink (`SOL-02`),
/// strict guarded secret vault (`SOL-03`), pre-reservation policy validation, per-retry
/// pre-derivation durable reservation, stored-`Q` `self_verify`, and fault-injection hooks.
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

  // 2. Mandatory durable sink gate (`SOL-02`, `CAG-13/14`): volatile `sink: None` ALWAYS fails closed!
  if self.sink is None {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }

  // 3. Mandatory strict guarded secret vault gate (`SOL-03`, `CAG-23/24`)
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  // 4. Validate profile, handle, curve, and zero-component policy STRICTLY BEFORE reserving any nonce (`D1-F7`, `D1-F11`)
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

  // 5. Per-retry pre-derivation reservation loop (`SOL-02`, `SOL-03`):
  //    Each retry_idx is checked, journaled `Pending`, and flushed to durable sink BEFORE
  //    calling `vault.derive_k_rfc6979`!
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

    match rec.stored_public_key {
      Secp256k1(stored_q) => {
        let (signed, buggy_q_opt) = match
          sign_guarded_secp256k1_attempt(
            vault,
            rec.vault_handle,
            digest,
            normalize_low_s,
            retry_idx,
            fault,
            seam,
          ) {
          Ok(Signed(s, bq)) => (s, bq)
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

        let verify_q = match buggy_q_opt {
          Some(q_bad) => q_bad
          None => stored_q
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
      P256(stored_q) => {
        let (signed, buggy_q_opt) = match
          sign_guarded_p256_attempt(
            vault,
            rec.vault_handle,
            digest,
            normalize_low_s,
            retry_idx,
            fault,
            seam,
          ) {
          Ok(Signed(s, bq)) => (s, bq)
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

        let verify_q = match buggy_q_opt {
          Some(q_bad) => q_bad
          None => stored_q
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
/// Fails closed if target is non-native (`D1-F3`), durable sink is absent (`SOL-02`),
/// or guarded secret vault lacks strict policy flags (`SOL-03`).
/// When `zero_policy` is omitted, defaults to `FipsFailClosed` on `"P256FipsCustody"`
/// and `Rfc6979Retry(MAX_RFC6979_RETRIES)` on all other profiles (`D1-F7`).
pub fn EcdsaCustodySigner::sign_transcript(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  transcript : @codec.Transcript,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  if self.sink is None {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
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
/// physically-bound `PrehashedSignCap` (`CR-02`, `CR-07`, `D1-F1`, `MED-01`),
/// mandatory durable sink (`SOL-02`), and strict `GuardedSecretVault` (`SOL-03`).
pub fn EcdsaCustodySigner::sign_prehashed(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  cap : PrehashedSignCap,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  if self.sink is None {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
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
