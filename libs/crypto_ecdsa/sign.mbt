///|
/// Custody-confined native ECDSA signing with compile-time target gating,
/// mandatory durable journal sink (`SOL-02`, `CAG-13/14`), strict guarded secret vault
/// (`SOL-03`, `CAG-23/24` — `GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK`, zero at-rest
/// `SecretScalar` on the MoonBit heap, handle-only in-vault pubkey/fp derivation,
/// ECDSA RFC 6979 signing, and BIP-340 Schnorr signing with unconditional `free_secret`), single-curve handle binding, opt-in
/// `PrehashAuthority` + physically-bound `PrehashedSignCap`, pre-derivation 6-tuple
/// nonce reservation per retry index, crash-unresolved retention, and stored-`Q`
/// mandatory `self_verify`.

///|
const ECDSA_PROVIDER_ID : String = "ecdsa-custody-signer"

///|
/// Reserved internal `CustodyJournal` key-meta prefixes for durable ECDSA key-material
/// revocation (`Finding #2`), curve/pubkey/prehash reload binding (`Finding #5`), and
/// alias-to-slot recovery. Caller-supplied `key_id` values with this prefix are rejected.
const ECDSA_META_PREFIX : String = "__ecdsa_meta_"

///|
const ECDSA_META_SLOT_PREFIX : String = "__ecdsa_meta_slot_v1:"

///|
const ECDSA_META_MAT_PREFIX : String = "__ecdsa_meta_mat_v1:"

///|
const ECDSA_META_BIND_PREFIX : String = "__ecdsa_meta_bind_v1:"

///|
const ECDSA_META_ALIAS_PREFIX : String = "__ecdsa_meta_alias_v1:"

///|
/// Profile-independent scope token for ECDSA nonce reservation keys (`Finding #16`),
/// preventing a single RFC 6979 nonce from releasing `(r, s)` and `(r, n-s)` across
/// different verification/encoding profiles (`Der` vs `Cip49`).
const ECDSA_NONCE_PROFILE_SCOPE : String = "ecdsa-nonce-any-profile-v2"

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
/// Opaque, curve- and generation-tagged guarded vault handle for a `secp256k1`
/// secret scalar (`D6`, `A7`). Backed on native by `MBCRYPTO_DOMAIN_ECDSA_VAULT`
/// with C-level curve (`1`) and monotonic generation-epoch enforcement.
/// Deliberately omits `Debug`, `Show`, `Eq`, and raw token getters so external
/// packages cannot pass raw `UInt64` handles or swap handles across curves.
/// Never constructed on managed targets (`js`, `wasm`, `wasm-gc`), which fail closed.
#warnings("-struct_never_constructed")
pub struct VaultHandleSecp256k1 {
  priv raw_token : UInt64
  priv generation : UInt64
}

///|
pub fn VaultHandleSecp256k1::generation(self : VaultHandleSecp256k1) -> UInt64 {
  self.generation
}

///|
/// Opaque, curve- and generation-tagged guarded vault handle for a NIST `P-256`
/// secret scalar (`D6`, `A7`). Backed on native by `MBCRYPTO_DOMAIN_ECDSA_VAULT`
/// with C-level curve (`2`) and monotonic generation-epoch enforcement.
/// Deliberately omits `Debug`, `Show`, `Eq`, and raw token getters.
/// Never constructed on managed targets (`js`, `wasm`, `wasm-gc`), which fail closed.
#warnings("-struct_never_constructed")
pub struct VaultHandleP256 {
  priv raw_token : UInt64
  priv generation : UInt64
}

///|
pub fn VaultHandleP256::generation(self : VaultHandleP256) -> UInt64 {
  self.generation
}

///|
/// Package-private curve- & generation-tagged slot handle unifying `VaultHandleSecp256k1`
/// and `VaultHandleP256` inside `StoredKeyRecord` and `GuardedSecretVault` (`D6`).
priv enum VaultSlotHandle {
  Secp256k1Slot(VaultHandleSecp256k1)
  P256Slot(VaultHandleP256)
}

///|
#warnings("-unused_value")
fn VaultSlotHandle::curve(self : VaultSlotHandle) -> @vocab.EcdsaCurve {
  match self {
    Secp256k1Slot(_) => @vocab.EcdsaCurve::Secp256k1
    P256Slot(_) => @vocab.EcdsaCurve::P256
  }
}

///|
fn VaultSlotHandle::same_slot(
  self : VaultSlotHandle,
  other : VaultSlotHandle,
) -> Bool {
  match (self, other) {
    (Secp256k1Slot(a), Secp256k1Slot(b)) =>
      a.raw_token == b.raw_token && a.generation == b.generation
    (P256Slot(a), P256Slot(b)) =>
      a.raw_token == b.raw_token && a.generation == b.generation
    _ => false
  }
}

///|
/// Package-private outcome of handle-only guarded vault CT BIP-340 Schnorr signing (`R1-01`, `R1-01-E`).
/// On `native`, ZERO `#warnings("-unused_constructor")` suppression is applied so the MoonBit compiler
/// mechanically proves every variant is constructed (in `vault_native.mbt`) and matched (in `sign.mbt`).
#cfg(target="native")
priv enum VaultSchnorrOutcome {
  VaultSchnorrSigned(Bytes, Bytes, Bytes)
  VaultSchnorrPubkeyMismatch
  VaultSchnorrZeroNonce
  VaultSchnorrWipeFailed
}

///|
/// Managed-target (`wasm`, `wasm-gc`, `js`) fail-closed counterpart of `VaultSchnorrOutcome`:
/// `vault_native.mbt` is excluded on managed targets (where `open_native_strict()` unconditionally
/// returns `Err(ForbiddenCapability)`), so managed library builds have no native producer.
#cfg(not(target="native"))
#warnings("-unused_constructor")
priv enum VaultSchnorrOutcome {
  VaultSchnorrSigned(Bytes, Bytes, Bytes)
  VaultSchnorrPubkeyMismatch
  VaultSchnorrZeroNonce
  VaultSchnorrWipeFailed
}

///|
/// Package-private outcome of full single-call guarded vault CT ECDSA signing attempt
/// (SF-01 `retry_idx + 5` RFC 6979 DRBG + `[k]G` + `r` + `s` strictly inside mlocked C vault).
#warnings("-unused_constructor")
priv enum VaultSignAttemptOutcome {
  VaultAttemptSigned(Bytes, Bytes, Bool)
  VaultAttemptRetry
  VaultAttemptUnsupported
}

///|
/// Sealed 4-target adapter to the native guarded secret arena (`F-02`, `SOL-03`, `CAG-23/24`, `D6`, `R1-01`, `A1-02`, `A1-04`, `A1-07`).
/// All fields are strictly `priv` and handle-only: ZERO `read_u64_le4` secret-limb read-back
/// exists on `GuardedSecretVault`. Key validation, public-key + key-material fingerprint
/// derivation, RFC 6979 ECDSA signing, and BIP-340 Schnorr signing all execute strictly inside
/// the mlocked C11 guarded workspace, and all handles are opaque curve- and generation-tagged
/// `VaultHandleSecp256k1` / `VaultHandleP256`.
/// The sole public constructor is `GuardedSecretVault::open_native_strict()`, which on `native`
/// verifies live C11 `mbcrypto` policy flags (`GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK = 0x1EU`),
/// while on managed targets (`wasm`, `wasm-gc`, `js`) it unconditionally fails closed.
#warnings("-struct_never_constructed")
pub struct GuardedSecretVault {
  priv policy_flags : () -> UInt
  priv alloc_secret : (@vocab.EcdsaCurve, Bytes) -> Result[
    VaultSlotHandle,
    @crypto_types.ProtocolErrorCode,
  ]
  priv alloc_secret_wipeable : (@vocab.EcdsaCurve, FixedArray[Byte]) -> Result[
    VaultSlotHandle,
    @crypto_types.ProtocolErrorCode,
  ]
  priv wipe_byte_array : (FixedArray[Byte]) -> Unit
  priv free_secret : (VaultSlotHandle) -> Result[
    Unit,
    @crypto_types.ProtocolErrorCode,
  ]
  priv is_live : (VaultSlotHandle) -> Bool
  priv derive_pub_and_fp : (@vocab.EcdsaCurve, VaultSlotHandle) -> Result[
    (Bytes, Bytes),
    @crypto_types.ProtocolErrorCode,
  ]
  priv sign_attempt_rfc6979_ct : ((
    @vocab.EcdsaCurve,
    VaultSlotHandle,
    Bytes,
    UInt,
    Bool,
  ) -> Result[VaultSignAttemptOutcome, @crypto_types.ProtocolErrorCode])?
  priv sign_schnorr_bip340_ct : ((
    VaultSlotHandle,
    Bytes,
    Bytes,
    Bytes,
  ) -> Result[VaultSchnorrOutcome, @crypto_types.ProtocolErrorCode])?
}

///|
/// Allocate an opaque, curve- and generation-tagged `VaultHandleSecp256k1` inside the
/// guarded secret arena (`D6`, `A7`).
/// Security note (`A1-04`): `secret_bytes : Bytes` is an immutable MoonBit GC-heap byte
/// buffer that CANNOT be wiped after import; callers that hold raw secret bytes in a
/// mutable buffer SHOULD use `alloc_secp256k1_wipeable(FixedArray[Byte])` instead so the
/// source buffer is unconditionally overwritten via C `explicit_bzero`.
pub fn GuardedSecretVault::alloc_secp256k1(
  self : GuardedSecretVault,
  secret_bytes : Bytes,
) -> Result[VaultHandleSecp256k1, @crypto_types.ProtocolErrorCode] {
  match (self.alloc_secret)(@vocab.EcdsaCurve::Secp256k1, secret_bytes) {
    Ok(Secp256k1Slot(h)) => Ok(h)
    Ok(P256Slot(_)) => Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
    Err(e) => Err(e)
  }
}

///|
/// Allocate an opaque `VaultHandleSecp256k1` from a mutable `FixedArray[Byte]` AND
/// unconditionally zeroize `secret_bytes` via C `explicit_bzero` on BOTH success and
/// failure (`A1-04`), eliminating immutable GC-heap `Bytes` ingress residuals.
pub fn GuardedSecretVault::alloc_secp256k1_wipeable(
  self : GuardedSecretVault,
  secret_bytes : FixedArray[Byte],
) -> Result[VaultHandleSecp256k1, @crypto_types.ProtocolErrorCode] {
  match
    (self.alloc_secret_wipeable)(@vocab.EcdsaCurve::Secp256k1, secret_bytes) {
    Ok(Secp256k1Slot(h)) => Ok(h)
    Ok(P256Slot(_)) => Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
    Err(e) => Err(e)
  }
}

///|
/// Allocate an opaque, curve- and generation-tagged `VaultHandleP256` inside the
/// guarded secret arena (`D6`, `A7`).
/// Security note (`A1-04`): `secret_bytes : Bytes` is an immutable MoonBit GC-heap byte
/// buffer that CANNOT be wiped after import; callers that hold raw secret bytes in a
/// mutable buffer SHOULD use `alloc_p256_wipeable(FixedArray[Byte])` instead so the
/// source buffer is unconditionally overwritten via C `explicit_bzero`.
pub fn GuardedSecretVault::alloc_p256(
  self : GuardedSecretVault,
  secret_bytes : Bytes,
) -> Result[VaultHandleP256, @crypto_types.ProtocolErrorCode] {
  match (self.alloc_secret)(@vocab.EcdsaCurve::P256, secret_bytes) {
    Ok(P256Slot(h)) => Ok(h)
    Ok(Secp256k1Slot(_)) =>
      Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
    Err(e) => Err(e)
  }
}

///|
/// Allocate an opaque `VaultHandleP256` from a mutable `FixedArray[Byte]` AND
/// unconditionally zeroize `secret_bytes` via C `explicit_bzero` on BOTH success and
/// failure (`A1-04`), eliminating immutable GC-heap `Bytes` ingress residuals.
pub fn GuardedSecretVault::alloc_p256_wipeable(
  self : GuardedSecretVault,
  secret_bytes : FixedArray[Byte],
) -> Result[VaultHandleP256, @crypto_types.ProtocolErrorCode] {
  match (self.alloc_secret_wipeable)(@vocab.EcdsaCurve::P256, secret_bytes) {
    Ok(P256Slot(h)) => Ok(h)
    Ok(Secp256k1Slot(_)) =>
      Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
    Err(e) => Err(e)
  }
}

///|
/// Wipe and free an opaque `VaultHandleSecp256k1` (`D6`, `A7`).
pub fn GuardedSecretVault::free_secp256k1(
  self : GuardedSecretVault,
  handle : VaultHandleSecp256k1,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  (self.free_secret)(Secp256k1Slot(handle))
}

///|
/// Wipe and free an opaque `VaultHandleP256` (`D6`, `A7`).
pub fn GuardedSecretVault::free_p256(
  self : GuardedSecretVault,
  handle : VaultHandleP256,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  (self.free_secret)(P256Slot(handle))
}

///|
/// Check whether an opaque `VaultHandleSecp256k1` is still live at its exact generation (`D6`).
pub fn GuardedSecretVault::is_secp256k1_live(
  self : GuardedSecretVault,
  handle : VaultHandleSecp256k1,
) -> Bool {
  (self.is_live)(Secp256k1Slot(handle))
}

///|
/// Check whether an opaque `VaultHandleP256` is still live at its exact generation (`D6`).
pub fn GuardedSecretVault::is_p256_live(
  self : GuardedSecretVault,
  handle : VaultHandleP256,
) -> Bool {
  (self.is_live)(P256Slot(handle))
}

///|
/// Verify that the live vault reports ALL mandatory strict protection flags
/// (`GUARD_PAGES | DONTFORK | DONTDUMP | MLOCK = 0x1EU`).
pub fn GuardedSecretVault::has_strict_policy(self : GuardedSecretVault) -> Bool {
  ((self.policy_flags)() & VAULT_REQUIRED_POLICY_FLAGS) ==
  VAULT_REQUIRED_POLICY_FLAGS
}

///|
/// Returns `true` when this vault executes the full RFC 6979 + scalar signing attempt
/// strictly inside the C11 mlocked guarded arena without exporting `d` or `k` onto the MoonBit heap.
pub fn GuardedSecretVault::has_c11_scalar_signer(
  self : GuardedSecretVault,
) -> Bool {
  self.sign_attempt_rfc6979_ct is Some(_)
}

///|
/// Returns `true` when this vault executes handle-only BIP-340 Schnorr signing strictly
/// inside the C11 mlocked guarded arena without exporting `d` or `k` onto the MoonBit heap (`R1-01`).
pub fn GuardedSecretVault::has_c11_schnorr_signer(
  self : GuardedSecretVault,
) -> Bool {
  self.sign_schnorr_bip340_ct is Some(_)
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
fn starts_with_ascii(s : String, prefix : String) -> Bool {
  if s.length() < prefix.length() {
    return false
  }
  for i = 0; i < prefix.length(); i = i + 1 {
    if s.code_unit_at(i) != prefix.code_unit_at(i) {
      return false
    }
  }
  true
}

///|
fn split_colon_fields(s : String) -> Array[String] {
  let out : Array[String] = []
  let mut start = 0
  for i = 0; i < s.length(); i = i + 1 {
    if s.code_unit_at(i).to_int() == 0x3A {
      out.push(s[start:i].to_owned())
      start = i + 1
    }
  }
  out.push(s[start:].to_owned())
  out
}

///|
fn parse_positive_int64_ascii(s : String) -> Int64? {
  if s.length() == 0 || s.length() > 19 {
    return None
  }
  let mut acc = 0L
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu < 0x30 || cu > 0x39 {
      return None
    }
    let digit = (cu - 0x30).to_int64()
    if acc > (9223372036854775807L - digit) / 10L {
      return None
    }
    acc = acc * 10L + digit
  }
  if acc <= 0L {
    None
  } else {
    Some(acc)
  }
}

///|
fn parse_curve_id(s : String) -> @vocab.EcdsaCurve? {
  if s == "secp256k1" {
    Some(@vocab.EcdsaCurve::Secp256k1)
  } else if s == "p256" {
    Some(@vocab.EcdsaCurve::P256)
  } else {
    None
  }
}

///|
fn try_lower_compressed_sec1_hex_66(s : String) -> String? {
  if s.length() != 66 {
    return None
  }
  let sb = StringBuilder(capacity=66)
  for i = 0; i < 66; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if (cu >= 0x30 && cu <= 0x39) || (cu >= 0x61 && cu <= 0x66) {
      sb.write_char(cu.unsafe_to_char())
    } else if cu >= 0x41 && cu <= 0x46 {
      sb.write_char((cu + 32).unsafe_to_char())
    } else {
      return None
    }
  }
  let lowered = sb.to_string()
  if starts_with_ascii(lowered, "02") || starts_with_ascii(lowered, "03") {
    Some(lowered)
  } else {
    None
  }
}

///|
/// Parse a durable `__ecdsa_meta_bind_v1:<label_hex>:<epoch>:<curve>:<0|1>:<pub_comp_hex>`
/// journal record key.
fn parse_bind_meta_key_id(
  key_id : String,
) -> (String, Int64, @vocab.EcdsaCurve, Bool, String)? {
  if !starts_with_ascii(key_id, ECDSA_META_BIND_PREFIX) {
    return None
  }
  let rest = key_id[ECDSA_META_BIND_PREFIX.length():].to_owned()
  let parts = split_colon_fields(rest)
  if parts.length() != 5 {
    return None
  }
  let label_hex = match try_lower_hex_64(parts[0]) {
    Some(h) => h
    None => return None
  }
  let ep = match parse_positive_int64_ascii(parts[1]) {
    Some(v) => v
    None => return None
  }
  let curve = match parse_curve_id(parts[2]) {
    Some(c) => c
    None => return None
  }
  let allow_prehashed = if parts[3] == "1" {
    true
  } else if parts[3] == "0" {
    false
  } else {
    return None
  }
  let pub_comp_hex = match try_lower_compressed_sec1_hex_66(parts[4]) {
    Some(h) => h
    None => return None
  }
  Some((label_hex, ep, curve, allow_prehashed, pub_comp_hex))
}

///|
fn is_valid_user_key_id(key_id : String) -> Bool {
  has_non_whitespace(key_id) &&
  !contains_wire_sep(key_id) &&
  !starts_with_ascii(key_id, ECDSA_META_PREFIX)
}

///|
/// Map a caller-supplied `physical_key_id` label into a canonical 64-hex slot identifier.
/// NOTE (`Finding #2`): Revocation and nonce custody bind to the cryptographic
/// key-material fingerprint `SHA-256("silverfire.key_material_fp.v1" || d_be32)` derived via
/// `SecretScalar*::key_material_fingerprint()`, NEVER solely to this caller-chosen label.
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
/// Explicit physically-bound one-use capability token required to sign a raw prehashed 32-byte digest
/// (`CR-02`, `CR-07`, `D1-F1`, `MED-01`, `D9`).
/// Minted EXCLUSIVELY by `EcdsaCustodySigner::authorize_prehashed_cap` with a valid
/// `PrehashAuthority` and an opt-in `allow_prehashed = true` key record.
/// Enforces single-use consumption via `priv consumed : Ref[Bool]` matching `OneUse` in
/// `protocol_vocab/ecdsa_pipeline.mbt`; reusing a spent capability fails closed with `ForbiddenCapability`.
#derive(Debug)
pub struct PrehashedSignCap {
  priv curve : @vocab.EcdsaCurve
  priv key_id : String
  priv key_epoch : Int64
  priv reason : String
  priv bound_physical_key_id : String
  priv bound_physical_key_hex : String
  priv signer_lineage_id : String
  priv consumed : Ref[Bool]
}

///|
pub fn PrehashedSignCap::is_consumed(self : PrehashedSignCap) -> Bool {
  self.consumed.val
}

///|
/// Single-shot stage witness: durable pre-derivation reservation committed (`D9`).
/// Private constructor + one-shot `consumed : Ref[Bool]` prevent skipping or replaying stages.
pub struct ReservedStage {
  priv key_id : String
  priv curve : @vocab.EcdsaCurve
  priv profile_id : String
  priv req_id : String
  priv rkey_str : String
  priv nonce_hex : String
  priv consumed : Ref[Bool]
}

///|
pub fn ReservedStage::is_consumed(self : ReservedStage) -> Bool {
  self.consumed.val
}

///|
fn ReservedStage::mint(
  key_id : String,
  curve : @vocab.EcdsaCurve,
  profile_id : String,
  req_id : String,
  rkey_str : String,
  nonce_hex : String,
) -> ReservedStage {
  {
    key_id,
    curve,
    profile_id,
    req_id,
    rkey_str,
    nonce_hex,
    consumed: { val: false },
  }
}

///|
/// Single-shot stage witness: candidate `(r, s)` signed in guarded arena, not yet self-verified (`D9`).
pub struct SignedUnverifiedStage {
  priv key_id : String
  priv curve : @vocab.EcdsaCurve
  priv profile_id : String
  priv r_bytes : Bytes
  priv s_bytes : Bytes
  priv retry_idx_used : Int
  priv was_high_s : Bool
  priv low_s_policy : LowSPolicy
  priv req_id : String
  priv rkey_str : String
  priv nonce_hex : String
  priv consumed : Ref[Bool]
}

///|
pub fn SignedUnverifiedStage::is_consumed(self : SignedUnverifiedStage) -> Bool {
  self.consumed.val
}

///|
fn ReservedStage::advance_to_signed(
  self : ReservedStage,
  r_bytes : Bytes,
  s_bytes : Bytes,
  retry_idx_used : Int,
  was_high_s : Bool,
  low_s_policy : LowSPolicy,
) -> Result[SignedUnverifiedStage, @crypto_types.ProtocolErrorCode] {
  if self.consumed.val {
    return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }
  self.consumed.val = true
  Ok({
    key_id: self.key_id,
    curve: self.curve,
    profile_id: self.profile_id,
    r_bytes,
    s_bytes,
    retry_idx_used,
    was_high_s,
    low_s_policy,
    req_id: self.req_id,
    rkey_str: self.rkey_str,
    nonce_hex: self.nonce_hex,
    consumed: { val: false },
  })
}

///|
/// Single-shot stage witness: candidate `(r, s)` passed mandatory stored-`Q` self-verification (`D9`).
pub struct VerifiedStage {
  priv key_id : String
  priv curve : @vocab.EcdsaCurve
  priv profile_id : String
  priv r_bytes : Bytes
  priv s_bytes : Bytes
  priv retry_idx_used : Int
  priv was_high_s : Bool
  priv low_s_policy : LowSPolicy
  priv req_id : String
  priv rkey_str : String
  priv nonce_hex : String
  priv consumed : Ref[Bool]
}

///|
pub fn VerifiedStage::is_consumed(self : VerifiedStage) -> Bool {
  self.consumed.val
}

///|
fn SignedUnverifiedStage::advance_to_verified(
  self : SignedUnverifiedStage,
) -> Result[VerifiedStage, @crypto_types.ProtocolErrorCode] {
  if self.consumed.val {
    return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }
  self.consumed.val = true
  Ok({
    key_id: self.key_id,
    curve: self.curve,
    profile_id: self.profile_id,
    r_bytes: self.r_bytes,
    s_bytes: self.s_bytes,
    retry_idx_used: self.retry_idx_used,
    was_high_s: self.was_high_s,
    low_s_policy: self.low_s_policy,
    req_id: self.req_id,
    rkey_str: self.rkey_str,
    nonce_hex: self.nonce_hex,
    consumed: { val: false },
  })
}

///|
/// Single-shot stage witness: durable `Resolved` journal entry committed before release (`D9`).
pub struct RecordedStage {
  priv curve : @vocab.EcdsaCurve
  priv profile_id : String
  priv r_bytes : Bytes
  priv s_bytes : Bytes
  priv p1363_bytes : Bytes
  priv der_bytes : Bytes
  priv retry_idx_used : Int
  priv was_high_s : Bool
  priv low_s_policy : LowSPolicy
  priv rkey_str : String
  priv consumed : Ref[Bool]
}

///|
pub fn RecordedStage::is_consumed(self : RecordedStage) -> Bool {
  self.consumed.val
}

///|
fn VerifiedStage::advance_to_recorded(
  self : VerifiedStage,
  p1363_bytes : Bytes,
  der_bytes : Bytes,
) -> Result[RecordedStage, @crypto_types.ProtocolErrorCode] {
  if self.consumed.val {
    return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }
  self.consumed.val = true
  Ok({
    curve: self.curve,
    profile_id: self.profile_id,
    r_bytes: self.r_bytes,
    s_bytes: self.s_bytes,
    p1363_bytes,
    der_bytes,
    retry_idx_used: self.retry_idx_used,
    was_high_s: self.was_high_s,
    low_s_policy: self.low_s_policy,
    rkey_str: self.rkey_str,
    consumed: { val: false },
  })
}

///|
/// Opaque single-curve ECDSA key handle (`ECDSA-015`, `CRYPTO-Q3`).
/// Never exposes private key bytes.
#derive(Eq, Debug)
pub struct EcdsaKeyHandle {
  priv key_id : String
  priv physical_key_id : String
  priv label_hex : String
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
/// Durable reservation state for the profile-independent key-material reservation tuple
/// `(curve, key_material_fp, epoch, digest_mod_n, retry_idx)`.
#derive(Eq, Debug)
pub(all) enum EcdsaReservationState {
  Pending
  Resolved(@crypto_types.Digest32)
  Unresolved(String)
}

///|
/// Sealed read-only signed artifact released ONLY after mandatory stored-`Q` `self_verify`
/// and durable journal resolution succeed (`ECDSA-017`, `SOL-02`, `Bone 4b`).
/// External packages can read fields (preserving downstream wire/source compatibility) or
/// call named accessors, and get compile error `4036` on direct construction or update —
/// making a forged high-S signature with `was_high_s: false` impossible to construct.
#derive(Eq, Debug)
pub struct EcdsaSignedOutput {
  curve : @vocab.EcdsaCurve
  profile_id : String
  r_bytes : Bytes
  s_bytes : Bytes
  p1363_bytes : Bytes
  der_bytes : Bytes
  retry_idx : Int
  was_high_s : Bool
  reservation_key : String
  priv low_s_policy : LowSPolicy
}

///|
pub fn EcdsaSignedOutput::curve(self : EcdsaSignedOutput) -> @vocab.EcdsaCurve {
  self.curve
}

///|
pub fn EcdsaSignedOutput::profile_id(self : EcdsaSignedOutput) -> String {
  self.profile_id
}

///|
pub fn EcdsaSignedOutput::r_bytes(self : EcdsaSignedOutput) -> Bytes {
  self.r_bytes
}

///|
pub fn EcdsaSignedOutput::s_bytes(self : EcdsaSignedOutput) -> Bytes {
  self.s_bytes
}

///|
pub fn EcdsaSignedOutput::p1363_bytes(self : EcdsaSignedOutput) -> Bytes {
  self.p1363_bytes
}

///|
pub fn EcdsaSignedOutput::der_bytes(self : EcdsaSignedOutput) -> Bytes {
  self.der_bytes
}

///|
pub fn EcdsaSignedOutput::retry_idx(self : EcdsaSignedOutput) -> Int {
  self.retry_idx
}

///|
pub fn EcdsaSignedOutput::was_high_s(self : EcdsaSignedOutput) -> Bool {
  self.was_high_s
}

///|
pub fn EcdsaSignedOutput::low_s_policy(self : EcdsaSignedOutput) -> LowSPolicy {
  self.low_s_policy
}

///|
pub fn EcdsaSignedOutput::is_low_s_enforced(self : EcdsaSignedOutput) -> Bool {
  self.low_s_policy.requires_low_s()
}

///|
pub fn EcdsaSignedOutput::reservation_key(self : EcdsaSignedOutput) -> String {
  self.reservation_key
}

///|
/// Deterministic symbolic tag for `@crypto_types.ProtocolErrorCode` used to preserve
/// originating error diagnostics inside wipe-failure fence reasons (`A1-06`).
fn protocol_error_tag(err : @crypto_types.ProtocolErrorCode) -> String {
  match err {
    @crypto_types.ProtocolErrorCode::Ok => "Ok"
    @crypto_types.ProtocolErrorCode::InvalidEncoding => "InvalidEncoding"
    @crypto_types.ProtocolErrorCode::TrailingBytes => "TrailingBytes"
    @crypto_types.ProtocolErrorCode::NonMinimalLength => "NonMinimalLength"
    @crypto_types.ProtocolErrorCode::InvalidFieldOrder => "InvalidFieldOrder"
    @crypto_types.ProtocolErrorCode::DepthLimitExceeded => "DepthLimitExceeded"
    @crypto_types.ProtocolErrorCode::SizeLimitExceeded => "SizeLimitExceeded"
    @crypto_types.ProtocolErrorCode::UnauthorizedOperation =>
      "UnauthorizedOperation"
    @crypto_types.ProtocolErrorCode::ExportForbidden => "ExportForbidden"
    @crypto_types.ProtocolErrorCode::StaleKeyHandle => "StaleKeyHandle"
    @crypto_types.ProtocolErrorCode::RevokedKey => "RevokedKey"
    @crypto_types.ProtocolErrorCode::NonceAlreadyReserved =>
      "NonceAlreadyReserved"
    @crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome =>
      "UnresolvedProviderOutcome"
    @crypto_types.ProtocolErrorCode::OutOfGas => "OutOfGas"
    @crypto_types.ProtocolErrorCode::MemoryLimitExceeded =>
      "MemoryLimitExceeded"
    @crypto_types.ProtocolErrorCode::StackLimitExceeded => "StackLimitExceeded"
    @crypto_types.ProtocolErrorCode::HostCallLimitExceeded =>
      "HostCallLimitExceeded"
    @crypto_types.ProtocolErrorCode::OutputLimitExceeded =>
      "OutputLimitExceeded"
    @crypto_types.ProtocolErrorCode::ForbiddenCapability =>
      "ForbiddenCapability"
    @crypto_types.ProtocolErrorCode::StaleParent => "StaleParent"
    @crypto_types.ProtocolErrorCode::StaleTicket => "StaleTicket"
    @crypto_types.ProtocolErrorCode::InvalidProof => "InvalidProof"
    @crypto_types.ProtocolErrorCode::BoundaryMismatch => "BoundaryMismatch"
    @crypto_types.ProtocolErrorCode::ConflictDetected => "ConflictDetected"
  }
}

///|
priv struct PersistedKeyMetaState {
  curve : @vocab.EcdsaCurve?
  current_epoch : Int64
  revoked : Bool
  current_material_fp : String?
  current_public_key_hex : String?
  current_allow_prehashed : Bool?
}

///|
/// Durable per-key-material tracking keyed by the cryptographic key-material fingerprint
/// `SHA-256("silverfire.key_material_fp.v1" || 32-byte secret)` (`Finding #2`).
/// Survives relabelling, cross-curve attempts, and process restarts.
priv struct PersistedMaterialState {
  curve : @vocab.EcdsaCurve?
  owner_label_hex : String?
  revoked : Bool
}

///|
/// At-rest key record in `EcdsaCustodySigner` (`SOL-03`, `D6`): stores ONLY the opaque
/// curve- & generation-tagged `VaultSlotHandle` pointing into the guarded native arena +
/// authenticated public key `Q` + key-material fingerprint + metadata. ZERO `SecretScalar*`
/// resides on the MoonBit heap at rest!
priv struct StoredKeyRecord {
  physical_key_id : String
  label_hex : String
  physical_key_hex : String
  key_epoch : Int64
  curve : @vocab.EcdsaCurve
  vault_handle : VaultSlotHandle
  stored_public_key : EcdsaStoredPublicKey
  allow_prehashed : Bool
}

///|
/// Preserves the request identity of an unambiguous pre-commit reservation flush failure
/// so live operator reconciliation succeeds once storage recovers without requiring restart (`07-06`).
priv struct FailedPendingCommitRecord {
  req_ident : @crypto_types.RequestIdentity
  nonce_ident : @crypto_types.NonceIdentity
  physical_key_hex : String
  key_epoch : Int64
  reason : String
}

///|
/// Default automatic cap on terminal (`Resolved`) in-memory reservation cache entries.
/// Active (`Pending` / `Unresolved`) fences are never pruned, and durable nonce
/// deduplication remains enforced by `CustodyJournal::is_nonce_reserved`.
const DEFAULT_MAX_RETAINED_SETTLED_RESERVATIONS : Int = 4096

///|
/// Custody-confined ECDSA signer enforcing compile-time native-only signing, mandatory
/// durable `CustodyJournal` sink (`SOL-02`), strict `GuardedSecretVault` (`SOL-03`),
/// single-curve binding, cryptographic key-material revocation (`Finding #2`),
/// durable curve/pubkey/prehash reload verification (`Finding #5`), opt-in
/// `PrehashAuthority`, profile-independent pre-derivation nonce reservation per retry
/// index (`Finding #16`), crash-unresolved retention, ambiguous-commit fencing (`07-05`),
/// live reconciliation of failed commits (`07-06`), stored-`Q` `self_verify`,
/// bounded terminal reservation cache pruning,
/// and guarded-vault free + wipe on revocation and close.
pub struct EcdsaCustodySigner {
  priv target : @crypto_types.TargetArch
  priv journal : @custody.CustodyJournal
  priv sink : (&@custody.DurableJournalSink)?
  priv file_sink : @custody.FileJournalSink?
  priv vault : GuardedSecretVault?
  priv persisted_keys : Map[String, PersistedKeyMetaState]
  priv persisted_materials : Map[String, PersistedMaterialState]
  priv keys : Map[String, StoredKeyRecord]
  priv aliases : Map[String, String]
  priv reservations : Map[String, EcdsaReservationState]
  priv reservation_aliases : Map[String, String]
  priv req_id_by_nonce : Map[String, String]
  priv settled_seq_by_nonce : Map[String, UInt64]
  priv mut settled_order : Array[String]
  priv mut max_retained_settled_reservations : Int?
  priv failed_pending_requests : Map[String, FailedPendingCommitRecord]
  priv mut fenced_ambiguous_commit : String?
  priv mut fenced_wipe_failure : Bool
  priv mut fenced_wipe_failure_reason : String?
  priv mut last_flush_error : @custody.CustodyError?
  priv mut next_req_seq : Int64
  priv mut trace_sink : ((@vocab.SignStep) -> Unit)?
}

///|
/// Package-private test-only trace sink hook (`B3`): emits real-time `@vocab.SignStep`
/// events during signing for model-based replay through `@vocab.replay_ecdsa_sign_steps` /
/// `@vocab.ecdsa_signing_trace_model`. Zero cost when `None`.
#warnings("-unused_value")
fn EcdsaCustodySigner::set_test_trace_sink(
  self : EcdsaCustodySigner,
  sink : ((@vocab.SignStep) -> Unit)?,
) -> Unit {
  self.trace_sink = sink
}

///|
fn EcdsaCustodySigner::emit_trace_step(
  self : EcdsaCustodySigner,
  step : @vocab.SignStep,
) -> Unit {
  match self.trace_sink {
    Some(cb) => cb(step)
    None => ()
  }
}

///|
/// Dedicated, sticky vault wipe-failure fence (`A1-05`): completely separate from
/// `fenced_ambiguous_commit` and NEVER cleared by journal recovery or reconciliation.
fn EcdsaCustodySigner::record_wipe_failure_fence(
  self : EcdsaCustodySigner,
  reason : String,
) -> Unit {
  self.fenced_wipe_failure = true
  if self.fenced_wipe_failure_reason is None {
    self.fenced_wipe_failure_reason = Some(reason)
  }
}

///|
/// Unconditionally zeroize a caller-supplied mutable secret byte buffer (`A1-04`),
/// routing through `vault.wipe_byte_array` (C `explicit_bzero`) whenever a vault is bound.
fn EcdsaCustodySigner::wipe_caller_secret_bytes(
  self : EcdsaCustodySigner,
  buf : FixedArray[Byte],
) -> Unit {
  match self.vault {
    Some(v) => (v.wipe_byte_array)(buf)
    None => schnorr_wipe_bytes(buf)
  }
}

///|
/// Returns `true` iff this signer has been permanently fenced due to a vault wipe failure (`A1-05`).
pub fn EcdsaCustodySigner::is_fenced_wipe_failure(
  self : EcdsaCustodySigner,
) -> Bool {
  self.fenced_wipe_failure
}

///|
/// Returns the first vault wipe-failure fence reason recorded on this signer (`A1-05`).
pub fn EcdsaCustodySigner::wipe_failure_fence_reason(
  self : EcdsaCustodySigner,
) -> String? {
  self.fenced_wipe_failure_reason
}

///|
pub fn EcdsaCustodySigner::is_fenced(self : EcdsaCustodySigner) -> Bool {
  if self.fenced_wipe_failure || self.fenced_ambiguous_commit is Some(_) {
    return true
  }
  match self.file_sink {
    Some(fs) => fs.is_fenced()
    None => false
  }
}

///|
pub fn EcdsaCustodySigner::fenced_reason(self : EcdsaCustodySigner) -> String? {
  match self.fenced_ambiguous_commit {
    Some(r) => Some(r)
    None =>
      match self.fenced_wipe_failure_reason {
        Some(r) => Some(r)
        None =>
          match self.file_sink {
            Some(fs) => fs.fenced_reason()
            None => None
          }
      }
  }
}

///|
fn EcdsaCustodySigner::check_not_fenced(
  self : EcdsaCustodySigner,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  if self.is_fenced() {
    Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome)
  } else {
    Ok(())
  }
}

///|
fn custody_error_is_definite_pre_commit(err : @custody.CustodyError) -> Bool {
  match err {
    @custody.CustodyRejected(reason~, ..) =>
      reason == "file_journal_sink_closed" ||
      starts_with_ascii(reason, "atomic_write_pre_rename_failed:") ||
      reason == "file_journal_sink_forked_child_rejected" ||
      reason == "file_journal_sink_lock_or_dir_inode_mismatch" ||
      reason == "file_sink_sequence_rollback_rejected" ||
      reason == "file_sink_revocation_count_rollback_rejected" ||
      reason == "file_sink_same_sequence_digest_divergence" ||
      reason == "file_sink_same_sequence_bytes_divergence" ||
      reason == "file_sink_fork_missing_anchor_ancestor" ||
      reason == "file_sink_fork_missing_journal_ancestor" ||
      reason == "file_sink_fork_missing_parent_anchor" ||
      reason == "sink_sequence_rollback_rejected" ||
      reason == "sink_revocation_count_rollback_rejected" ||
      reason == "sink_same_sequence_bytes_divergence" ||
      reason == "sink_fork_missing_anchor_ancestor"
    @custody.IntentDigestMismatch(..) => true
  }
}

///|
fn custody_error_is_explicitly_ambiguous(err : @custody.CustodyError) -> Bool {
  match err {
    @custody.CustodyRejected(reason~, ..) =>
      reason.contains("ambiguous_") ||
      reason.contains("file_sink_fenced_ambiguous_commit") ||
      reason == "sink_readback_anchor_mismatch"
    @custody.IntentDigestMismatch(..) => false
  }
}

///|
/// Classifies a failed durable flush (`07-05`):
/// - On an ambiguous post-rename sync failure, fenced sink, readback mismatch, or any
///   unverifiable/diverged disk anchor, IMMEDIATELY fences the signer (`fenced_ambiguous_commit`)
///   and refuses to silently roll back memory and allow later writes to overwrite disk state.
/// - Only restores `saved` when the failure is proven pre-commit and disk still matches `saved`.
/// Returns `true` iff the signer is now fenced due to an ambiguous commit.
fn EcdsaCustodySigner::handle_flush_failure(
  self : EcdsaCustodySigner,
  saved : @custody.CustodyJournal,
  operation : String,
) -> Bool {
  let err_opt = self.last_flush_error
  self.last_flush_error = None
  let mut ambiguous = false
  match self.file_sink {
    Some(fs) if fs.is_fenced() => ambiguous = true
    _ => ()
  }
  match err_opt {
    Some(err) =>
      if custody_error_is_explicitly_ambiguous(err) {
        ambiguous = true
      } else if !custody_error_is_definite_pre_commit(err) {
        // Unknown sink error: verify disk anchor still matches `saved` before allowing rollback.
        match self.sink {
          Some(s) =>
            match s.read_anchor() {
              Ok(Some(disk_anchor)) =>
                if disk_anchor.high_water_seq != saved.sequence_u64() {
                  ambiguous = true
                } else if saved.sequence_u64() > 0UL {
                  let saved_digest = @codec.sha256_digest(
                    saved.export_framed_bytes(),
                  )
                  if disk_anchor.last_snapshot_digest != saved_digest {
                    ambiguous = true
                  }
                }
              Ok(None) =>
                if saved.sequence_u64() > 0UL {
                  ambiguous = true
                }
              Err(probe_err) =>
                if !custody_error_is_definite_pre_commit(probe_err) {
                  ambiguous = true
                }
            }
          None => ()
        }
      }
    None => ()
  }
  if ambiguous {
    let detail = match err_opt {
      Some(err) => err.safe_summary()
      None => "sink_fenced"
    }
    self.fenced_ambiguous_commit = Some(operation + ":" + detail)
    true
  } else {
    self.journal.restore_snapshot(saved)
    false
  }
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
  self.last_flush_error = None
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
        e => {
          self.last_flush_error = Some(e)
          Err(e.error_code())
        }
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
  self.last_flush_error = None
  match self.sink {
    None => Ok(())
    Some(s) =>
      try {
        self.journal.flush_to_sink(s, key_id~, request_id~)
        Ok(())
      } catch {
        e => {
          self.last_flush_error = Some(e)
          Err(e.error_code())
        }
      }
  }
}

///|
/// Deterministically compacts settled journal history into an authenticated `CHECKPOINT`
/// and flushes it fail-closed to the durable sink (`07-07`), preserving all `REVKEY`
/// revocations, key metadata bindings, unresolved/pending fences, and lineage continuity.
/// After the durable checkpoint flush succeeds, also prunes durably settled in-memory
/// reservation cache entries (preserving active/unresolved fences and durable nonce deduplication).
pub fn EcdsaCustodySigner::compact_journal(
  self : EcdsaCustodySigner,
) -> Result[@custody.CompactionSummary, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let saved = self.journal.clone_snapshot()
  let summary = self.journal.compact()
  match self.flush_sink_if_present("", "") {
    Ok(_) => {
      let _ = self.prune_settled_reservations(max_retained=0)
      Ok(summary)
    }
    Err(e) => {
      let _ = self.handle_flush_failure(saved, "compact_journal")
      Err(e)
    }
  }
}

///|
fn EcdsaCustodySigner::durable_high_water_seq(
  self : EcdsaCustodySigner,
) -> UInt64? {
  match self.sink {
    Some(s) =>
      if s.is_persistent_storage() {
        Some(s.high_water_sequence())
      } else {
        None
      }
    None => None
  }
}

///|
/// Return the number of currently retained in-memory reservation entries
/// (both active `Pending`/`Unresolved` fences and cached terminal `Resolved` entries).
pub fn EcdsaCustodySigner::retained_reservation_count(
  self : EcdsaCustodySigner,
) -> Int {
  self.reservations.length()
}

///|
/// Configure the automatic retention cap for terminal (`Resolved`) in-memory reservation
/// cache entries (`Some(limit)` with `limit >= 0`, or `None` to disable automatic eviction).
/// Active (`Pending` / `Unresolved`) entries are never evicted, and durable nonce deduplication
/// continues to be enforced by `CustodyJournal::is_nonce_reserved`.
pub fn EcdsaCustodySigner::set_max_retained_settled_reservations(
  self : EcdsaCustodySigner,
  max_retained : Int?,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match max_retained {
    Some(cap) => {
      if cap < 0 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
      self.max_retained_settled_reservations = Some(cap)
      if self.settled_order.length() > cap {
        let _ = self.prune_settled_reservations(max_retained=cap)
      }
      Ok(())
    }
    None => {
      self.max_retained_settled_reservations = None
      Ok(())
    }
  }
}

///|
/// Safely prune oldest terminal (`Resolved`) in-memory reservation cache entries whose
/// settlement sequence is durably persisted at or below the durable sink high-water mark,
/// retaining at most `max_retained` most-recently-settled entries (FIFO eviction).
///
/// Safety guarantees:
/// - Fails closed if the signer is fenced (`UnresolvedProviderOutcome`) or `max_retained < 0`.
/// - Never prunes `Pending`, `Unresolved(_)`, or `failed_pending_requests` entries.
/// - Never prunes entries whose settlement sequence exceeds the durable sink high-water mark
///   (or when no persistent durable sink is attached).
/// - Never removes nonces from `CustodyJournal`; replay protection for pruned active-epoch
///   nonces continues via `CustodyJournal::is_nonce_reserved` before nonce derivation.
/// - Keeps `reservations`, `req_id_by_nonce`, `reservation_aliases`, and `settled_seq_by_nonce`
///   strictly synchronized and bounded.
pub fn EcdsaCustodySigner::prune_settled_reservations(
  self : EcdsaCustodySigner,
  max_retained? : Int = 0,
) -> Result[Int, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if max_retained < 0 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let durable_hwm = match self.durable_high_water_seq() {
    Some(hwm) => hwm
    None => return Ok(0)
  }
  self.prune_settled_reservations_at_hwm(durable_hwm, max_retained)
}

///|
fn EcdsaCustodySigner::prune_settled_reservations_at_hwm(
  self : EcdsaCustodySigner,
  durable_hwm : UInt64,
  max_retained : Int,
) -> Result[Int, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if max_retained < 0 {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let eligible : Array[String] = []
  let kept_ineligible : Array[String] = []
  for nonce_hex in self.settled_order {
    match self.reservations.get(nonce_hex) {
      Some(Resolved(_)) =>
        if self.failed_pending_requests.get(nonce_hex) is Some(_) {
          kept_ineligible.push(nonce_hex)
        } else {
          match self.settled_seq_by_nonce.get(nonce_hex) {
            Some(seq) =>
              if seq <= durable_hwm {
                eligible.push(nonce_hex)
              } else {
                kept_ineligible.push(nonce_hex)
              }
            None => ()
          }
        }
      _ => ()
    }
  }
  let drop_count = if eligible.length() > max_retained {
    eligible.length() - max_retained
  } else {
    0
  }
  let pruned_set : Map[String, Bool] = Map([])
  for i = 0; i < drop_count; i = i + 1 {
    let nonce_hex = eligible[i]
    pruned_set.set(nonce_hex, true)
    self.reservations.remove(nonce_hex)
    self.req_id_by_nonce.remove(nonce_hex)
    self.settled_seq_by_nonce.remove(nonce_hex)
  }
  let next_order : Array[String] = Array(
    capacity=eligible.length() - drop_count + kept_ineligible.length(),
  )
  for i = drop_count; i < eligible.length(); i = i + 1 {
    next_order.push(eligible[i])
  }
  for nonce_hex in kept_ineligible {
    next_order.push(nonce_hex)
  }
  self.settled_order = next_order
  if drop_count > 0 {
    let stale_aliases : Array[String] = []
    self.reservation_aliases.each(fn(alias_hex, target_hex) {
      if pruned_set.get(target_hex) is Some(true) ||
        self.reservations.get(target_hex) is None {
        stale_aliases.push(alias_hex)
      }
    })
    for alias_hex in stale_aliases {
      self.reservation_aliases.remove(alias_hex)
    }
  }
  Ok(drop_count)
}

///|
fn EcdsaCustodySigner::record_settled_nonce_at_hwm(
  self : EcdsaCustodySigner,
  nonce_hex : String,
  settled_seq : UInt64,
  durable_hwm : UInt64?,
) -> Unit {
  let already_tracked = self.settled_seq_by_nonce.get(nonce_hex) is Some(_)
  self.settled_seq_by_nonce.set(nonce_hex, settled_seq)
  if !already_tracked {
    self.settled_order.push(nonce_hex)
  }
  match (self.max_retained_settled_reservations, durable_hwm) {
    (Some(cap), Some(hwm)) =>
      if self.settled_order.length() > cap {
        let _ = self.prune_settled_reservations_at_hwm(hwm, cap)
      }
    _ => ()
  }
}

///|
fn EcdsaCustodySigner::record_settled_nonce(
  self : EcdsaCustodySigner,
  nonce_hex : String,
  settled_seq : UInt64,
) -> Unit {
  self.record_settled_nonce_at_hwm(
    nonce_hex,
    settled_seq,
    self.durable_high_water_seq(),
  )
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
priv struct RecoveredBindMeta {
  curve : @vocab.EcdsaCurve
  allow_prehashed : Bool
  pub_comp_hex : String
  material_fp : String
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
  let persisted_materials : Map[String, PersistedMaterialState] = Map([])
  let aliases : Map[String, String] = Map([])
  let bindings_by_label_epoch : Map[String, RecoveredBindMeta] = Map([])
  let all_metas = journal.key_metas()

  // Pass 1: parse structured internal metadata records (slot, material, alias, epoch binding).
  for meta in all_metas {
    if starts_with_ascii(meta.key_id, ECDSA_META_SLOT_PREFIX) {
      let label_raw = meta.key_id[ECDSA_META_SLOT_PREFIX.length():].to_owned()
      match try_lower_hex_64(label_raw) {
        Some(label_hex) =>
          match persisted_keys.get(label_hex) {
            Some(prev) => {
              let use_new_fp = meta.current_epoch >= prev.current_epoch
              let ep = if meta.current_epoch > prev.current_epoch {
                meta.current_epoch
              } else {
                prev.current_epoch
              }
              persisted_keys.set(label_hex, {
                curve: prev.curve,
                current_epoch: ep,
                revoked: prev.revoked || meta.revoked,
                current_material_fp: if use_new_fp {
                  Some(meta.physical_key_hex)
                } else {
                  prev.current_material_fp
                },
                current_public_key_hex: prev.current_public_key_hex,
                current_allow_prehashed: prev.current_allow_prehashed,
              })
            }
            None =>
              persisted_keys.set(label_hex, {
                curve: None,
                current_epoch: meta.current_epoch,
                revoked: meta.revoked,
                current_material_fp: Some(meta.physical_key_hex),
                current_public_key_hex: None,
                current_allow_prehashed: None,
              })
          }
        None => ()
      }
    } else if starts_with_ascii(meta.key_id, ECDSA_META_MAT_PREFIX) {
      let mat_raw = meta.key_id[ECDSA_META_MAT_PREFIX.length():].to_owned()
      match try_lower_hex_64(mat_raw) {
        Some(mat_fp) =>
          match persisted_materials.get(mat_fp) {
            Some(prev) =>
              persisted_materials.set(mat_fp, {
                curve: prev.curve,
                owner_label_hex: match prev.owner_label_hex {
                  Some(l) => Some(l)
                  None => Some(meta.physical_key_hex)
                },
                revoked: prev.revoked || meta.revoked,
              })
            None =>
              persisted_materials.set(mat_fp, {
                curve: None,
                owner_label_hex: Some(meta.physical_key_hex),
                revoked: meta.revoked,
              })
          }
        None => ()
      }
    } else if starts_with_ascii(meta.key_id, ECDSA_META_ALIAS_PREFIX) {
      let user_key_id = meta.key_id[ECDSA_META_ALIAS_PREFIX.length():].to_owned()
      aliases.set(user_key_id, meta.physical_key_hex)
    } else if starts_with_ascii(meta.key_id, ECDSA_META_BIND_PREFIX) {
      match parse_bind_meta_key_id(meta.key_id) {
        Some((label_hex, bind_ep, bind_curve, bind_allow_prehashed, pub_comp_hex)) => {
          let bind_key = label_hex + ":" + bind_ep.to_string()
          bindings_by_label_epoch.set(bind_key, {
            curve: bind_curve,
            allow_prehashed: bind_allow_prehashed,
            pub_comp_hex,
            material_fp: meta.physical_key_hex,
          })
          match persisted_materials.get(meta.physical_key_hex) {
            Some(prev) =>
              persisted_materials.set(meta.physical_key_hex, {
                curve: Some(bind_curve),
                owner_label_hex: Some(label_hex),
                revoked: prev.revoked || meta.revoked,
              })
            None =>
              persisted_materials.set(meta.physical_key_hex, {
                curve: Some(bind_curve),
                owner_label_hex: Some(label_hex),
                revoked: meta.revoked,
              })
          }
        }
        None => ()
      }
    }
  }

  // Pass 2: process user `key_id` records and reconcile latest-epoch bindings & revocations.
  for meta in all_metas {
    if starts_with_ascii(meta.key_id, ECDSA_META_PREFIX) {
      continue
    }
    let mat_fp = meta.physical_key_hex
    match persisted_materials.get(mat_fp) {
      Some(prev) =>
        persisted_materials.set(mat_fp, {
          curve: prev.curve,
          owner_label_hex: prev.owner_label_hex,
          revoked: prev.revoked || meta.revoked,
        })
      None =>
        persisted_materials.set(mat_fp, {
          curve: None,
          owner_label_hex: None,
          revoked: meta.revoked,
        })
    }
    let slot_key = match aliases.get(meta.key_id) {
      Some(lh) => lh
      None => {
        aliases.set(meta.key_id, mat_fp)
        mat_fp
      }
    }
    match persisted_keys.get(slot_key) {
      Some(prev) => {
        let ep = if meta.current_epoch > prev.current_epoch {
          meta.current_epoch
        } else {
          prev.current_epoch
        }
        persisted_keys.set(slot_key, {
          curve: prev.curve,
          current_epoch: ep,
          revoked: prev.revoked || meta.revoked,
          current_material_fp: prev.current_material_fp,
          current_public_key_hex: prev.current_public_key_hex,
          current_allow_prehashed: prev.current_allow_prehashed,
        })
      }
      None =>
        persisted_keys.set(slot_key, {
          curve: None,
          current_epoch: meta.current_epoch,
          revoked: meta.revoked,
          current_material_fp: Some(mat_fp),
          current_public_key_hex: None,
          current_allow_prehashed: None,
        })
    }
  }

  // Attach exact latest-epoch binding (curve, pubkey, allow_prehashed, material_fp) to each slot
  // and propagate revocation bidirectionally between slots and materials.
  let slot_keys_snapshot : Array[String] = []
  for entry in persisted_keys {
    slot_keys_snapshot.push(entry.0)
  }
  for label_hex in slot_keys_snapshot {
    match persisted_keys.get(label_hex) {
      Some(slot) => {
        let bind_key = label_hex + ":" + slot.current_epoch.to_string()
        match bindings_by_label_epoch.get(bind_key) {
          Some(b) => {
            let mat_revoked = match persisted_materials.get(b.material_fp) {
              Some(m) => m.revoked
              None => false
            }
            let merged_revoked = slot.revoked || mat_revoked
            persisted_keys.set(label_hex, {
              curve: Some(b.curve),
              current_epoch: slot.current_epoch,
              revoked: merged_revoked,
              current_material_fp: Some(b.material_fp),
              current_public_key_hex: Some(b.pub_comp_hex),
              current_allow_prehashed: Some(b.allow_prehashed),
            })
            if merged_revoked {
              match persisted_materials.get(b.material_fp) {
                Some(m) =>
                  persisted_materials.set(b.material_fp, { ..m, revoked: true })
                None =>
                  persisted_materials.set(b.material_fp, {
                    curve: Some(b.curve),
                    owner_label_hex: Some(label_hex),
                    revoked: true,
                  })
              }
            }
          }
          None => ()
        }
      }
      None => ()
    }
  }

  let mat_keys_snapshot : Array[String] = []
  for entry in persisted_materials {
    mat_keys_snapshot.push(entry.0)
  }
  for mat_fp in mat_keys_snapshot {
    match persisted_materials.get(mat_fp) {
      Some(m) =>
        match m.owner_label_hex {
          Some(lh) =>
            match persisted_keys.get(lh) {
              Some(slot) if slot.revoked && !m.revoked =>
                persisted_materials.set(mat_fp, { ..m, revoked: true })
              _ => ()
            }
          None => ()
        }
      None => ()
    }
  }
  // Also absorb first-class `REVKEY` records from `CustodyJournal` (`Finding #2`).
  for rev_fp in journal.revoked_physical_keys() {
    match persisted_materials.get(rev_fp) {
      Some(prev) =>
        persisted_materials.set(rev_fp, { ..prev, revoked: true })
      None =>
        persisted_materials.set(rev_fp, {
          curve: None,
          owner_label_hex: None,
          revoked: true,
        })
    }
  }

  let reservations : Map[String, EcdsaReservationState] = Map([])
  let req_id_by_nonce : Map[String, String] = Map([])
  let settled_seq_by_nonce : Map[String, UInt64] = Map([])
  let settled_order : Array[String] = []
  let recovered_seq = journal.sequence_u64()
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
          @crypto_types.Resolved(dig) => {
            reservations.set(n.nonce_hex, Resolved(dig))
            if settled_seq_by_nonce.get(n.nonce_hex) is None {
              settled_order.push(n.nonce_hex)
            }
            settled_seq_by_nonce.set(n.nonce_hex, recovered_seq)
          }
          @crypto_types.Rejected(_) => {
            reservations.set(n.nonce_hex, Resolved(entry.identity.intent_digest))
            if settled_seq_by_nonce.get(n.nonce_hex) is None {
              settled_order.push(n.nonce_hex)
            }
            settled_seq_by_nonce.set(n.nonce_hex, recovered_seq)
          }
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
        if settled_seq_by_nonce.get(nr.nonce_hex) is None {
          settled_order.push(nr.nonce_hex)
        }
        settled_seq_by_nonce.set(nr.nonce_hex, recovered_seq)
      }
      Some(_) => ()
    }
  }

  let next_seq = entries.length().to_int64() +
    journal.sequence_u64().reinterpret_as_int64() +
    1L
  let signer : EcdsaCustodySigner = {
    target,
    journal,
    sink,
    file_sink,
    vault,
    persisted_keys,
    persisted_materials,
    keys: Map([]),
    aliases,
    reservations,
    reservation_aliases: Map([]),
    req_id_by_nonce,
    settled_seq_by_nonce,
    settled_order,
    max_retained_settled_reservations: Some(
      DEFAULT_MAX_RETAINED_SETTLED_RESERVATIONS,
    ),
    failed_pending_requests: Map([]),
    fenced_ambiguous_commit: None,
    fenced_wipe_failure: false,
    fenced_wipe_failure_reason: None,
    last_flush_error: None,
    next_req_seq: next_seq,
    trace_sink: None,
  }
  if signer.settled_order.length() > DEFAULT_MAX_RETAINED_SETTLED_RESERVATIONS {
    let _ = signer.prune_settled_reservations(
      max_retained=DEFAULT_MAX_RETAINED_SETTLED_RESERVATIONS,
    )
  }
  signer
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
    persisted_materials: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    reservation_aliases: Map([]),
    req_id_by_nonce: Map([]),
    settled_seq_by_nonce: Map([]),
    settled_order: [],
    max_retained_settled_reservations: Some(
      DEFAULT_MAX_RETAINED_SETTLED_RESERVATIONS,
    ),
    failed_pending_requests: Map([]),
    fenced_ambiguous_commit: None,
    fenced_wipe_failure: false,
    fenced_wipe_failure_reason: None,
    last_flush_error: None,
    next_req_seq: 1L,
    trace_sink: None,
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
    persisted_materials: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    reservation_aliases: Map([]),
    req_id_by_nonce: Map([]),
    settled_seq_by_nonce: Map([]),
    settled_order: [],
    max_retained_settled_reservations: Some(
      DEFAULT_MAX_RETAINED_SETTLED_RESERVATIONS,
    ),
    failed_pending_requests: Map([]),
    fenced_ambiguous_commit: None,
    fenced_wipe_failure: false,
    fenced_wipe_failure_reason: None,
    last_flush_error: None,
    next_req_seq: 1L,
    trace_sink: None,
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
    persisted_materials: Map([]),
    keys: Map([]),
    aliases: Map([]),
    reservations: Map([]),
    reservation_aliases: Map([]),
    req_id_by_nonce: Map([]),
    settled_seq_by_nonce: Map([]),
    settled_order: [],
    max_retained_settled_reservations: Some(
      DEFAULT_MAX_RETAINED_SETTLED_RESERVATIONS,
    ),
    failed_pending_requests: Map([]),
    fenced_ambiguous_commit: None,
    fenced_wipe_failure: false,
    fenced_wipe_failure_reason: None,
    last_flush_error: None,
    next_req_seq: 1L,
    trace_sink: None,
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
/// POSIX `FileJournalSink` directory lock cleanly (`SOL-03`, `V032-H-016`).
/// Never swallows vault wipe/free errors: frees every remaining slot, closes the sink,
/// fences the signer on wipe failure, and returns `Err(first_error)` to the caller.
pub fn EcdsaCustodySigner::close(
  self : EcdsaCustodySigner,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  let mut first_err : @crypto_types.ProtocolErrorCode? = None
  match self.vault {
    Some(vault) =>
      self.keys.each(fn(_k, rec) {
        match (vault.free_secret)(rec.vault_handle) {
          Ok(_) => ()
          Err(e) => if first_err is None { first_err = Some(e) }
        }
      })
    None => ()
  }
  self.keys.clear()
  match self.file_sink {
    Some(fs) => fs.close()
    None => ()
  }
  match first_err {
    Some(e) => {
      self.record_wipe_failure_fence("vault-wipe-close-failed")
      Err(e)
    }
    None => Ok(())
  }
}

///|
/// Compute authenticated `Q = [d]G` and public-key-only domain-separated fingerprint
/// `SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)` for `secp256k1`
/// strictly inside the mlocked C11 guarded vault workspace (`A1-02`, `SOL-03`, `Finding #2`) —
/// ZERO hash of private scalar `d` and ZERO `read_u64_le4` secret limb egress onto the MoonBit heap.
fn derive_pub_and_material_fp_secp256k1_from_vault(
  vault : GuardedSecretVault,
  vault_handle : VaultSlotHandle,
) -> Result[(@curve.AffinePointSecp256k1, String), @crypto_types.ProtocolErrorCode] {
  match (vault.derive_pub_and_fp)(@vocab.EcdsaCurve::Secp256k1, vault_handle) {
    Ok((pub_comp33, fp32)) => {
      if pub_comp33.length() != 33 || fp32.length() != 32 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
      }
      match @curve.AffinePointSecp256k1::from_sec1_bytes(pub_comp33) {
        Ok(pt) => Ok((pt, @codec.bytes_to_hex(fp32)))
        Err(e) => Err(e)
      }
    }
    Err(e) => Err(e)
  }
}

///|
/// Compute authenticated `Q = [d]G` and public-key-only domain-separated fingerprint
/// `SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)` for `P-256`
/// strictly inside the mlocked C11 guarded vault workspace (`A1-02`, `SOL-03`, `Finding #2`, `D6`, `D11`) —
/// ZERO hash of private scalar `d` and ZERO `read_u64_le4` secret limb egress onto the MoonBit heap.
fn derive_pub_and_material_fp_p256_from_vault(
  vault : GuardedSecretVault,
  vault_handle : VaultSlotHandle,
) -> Result[(@curve.AffinePointP256, String), @crypto_types.ProtocolErrorCode] {
  match (vault.derive_pub_and_fp)(@vocab.EcdsaCurve::P256, vault_handle) {
    Ok((pub_comp33, fp32)) => {
      if pub_comp33.length() != 33 || fp32.length() != 32 {
        return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
      }
      match @curve.AffinePointP256::from_sec1_bytes(pub_comp33) {
        Ok(pt) => Ok((pt, @codec.bytes_to_hex(fp32)))
        Err(e) => Err(e)
      }
    }
    Err(e) => Err(e)
  }
}

///|
/// Check cryptographic key-material revocation, cross-curve isolation, and cross-label
/// exclusivity (`Finding #2`): revoking `d` under label A permanently rejects re-importing
/// `d` under label B or on the opposite curve.
fn EcdsaCustodySigner::validate_material_for_import(
  self : EcdsaCustodySigner,
  material_fp : String,
  label_hex : String,
  curve : @vocab.EcdsaCurve,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  if self.journal.is_physical_key_revoked(material_fp) {
    return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
  }
  match self.persisted_materials.get(material_fp) {
    Some(mat) => {
      if mat.revoked {
        return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
      }
      match mat.curve {
        Some(c) if c != curve =>
          return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
        _ => ()
      }
      match mat.owner_label_hex {
        Some(owner_lh) if owner_lh != label_hex =>
          return Err(@crypto_types.ProtocolErrorCode::ConflictDetected)
        _ => ()
      }
    }
    None => ()
  }
  Ok(())
}

///|
fn EcdsaCustodySigner::validate_import_preconditions(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  curve : @vocab.EcdsaCurve,
) -> Result[String, @crypto_types.ProtocolErrorCode] {
  if !is_valid_user_key_id(key_id) || key_epoch <= 0L {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let label_hex = match canonical_physical_key_hex(physical_key_id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match self.aliases.get(key_id) {
    Some(prev_label_hex) =>
      if prev_label_hex != label_hex {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
    None => ()
  }
  match self.persisted_keys.get(label_hex) {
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
  Ok(label_hex)
}

///|
/// Reject binding the same guarded `vault_handle` to two distinct physical keys (prevents
/// cross-key use-after-free / double-free when one key is rotated or revoked).
fn EcdsaCustodySigner::check_vault_handle_not_aliased(
  self : EcdsaCustodySigner,
  label_hex : String,
  vault_handle : VaultSlotHandle,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  for entry in self.keys {
    if entry.0 != label_hex && entry.1.vault_handle.same_slot(vault_handle) {
      return Err(@crypto_types.ProtocolErrorCode::ConflictDetected)
    }
  }
  Ok(())
}

///|
fn EcdsaCustodySigner::record_import_metadata_in_journal(
  self : EcdsaCustodySigner,
  key_id : String,
  label_hex : String,
  material_fp : String,
  key_epoch : Int64,
  curve : @vocab.EcdsaCurve,
  pub_comp_hex : String,
  allow_prehashed : Bool,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  let prehash_flag = if allow_prehashed { "1" } else { "0" }
  let bind_key_id = ECDSA_META_BIND_PREFIX +
    label_hex +
    ":" +
    key_epoch.to_string() +
    ":" +
    curve.curve_id() +
    ":" +
    prehash_flag +
    ":" +
    pub_comp_hex
  self.journal.upsert_key_meta(key_id, material_fp, key_epoch, false)
  self.journal.upsert_key_meta(
    ECDSA_META_ALIAS_PREFIX + key_id,
    label_hex,
    key_epoch,
    false,
  )
  self.journal.upsert_key_meta(
    ECDSA_META_SLOT_PREFIX + label_hex,
    material_fp,
    key_epoch,
    false,
  )
  self.journal.upsert_key_meta(
    ECDSA_META_MAT_PREFIX + material_fp,
    label_hex,
    key_epoch,
    false,
  )
  self.journal.upsert_key_meta(bind_key_id, material_fp, key_epoch, false)
  Ok(())
}

///|
/// Register a `secp256k1` key already allocated in the guarded native vault (`SOL-03`).
/// Validates strict vault policy flags, derives stored `Q` and cryptographic key-material
/// fingerprint (`Finding #2`, `A1-02`) strictly inside the mlocked C vault workspace
/// (`vault.derive_pub_and_fp`, zero secret egress onto the MoonBit heap),
/// persists durable curve/pubkey/prehash binding (`Finding #5`), and stores ONLY
/// `vault_handle` + `Q`.
pub fn EcdsaCustodySigner::import_secp256k1_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleSecp256k1,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let slot_handle : VaultSlotHandle = Secp256k1Slot(vault_handle)
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let label_hex = match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match self.check_vault_handle_not_aliased(label_hex, slot_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (q, material_fp) = match
    derive_pub_and_material_fp_secp256k1_from_vault(vault, slot_handle) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match
    self.validate_material_for_import(
      material_fp,
      label_hex,
      @vocab.EcdsaCurve::Secp256k1,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let pub_comp_hex = @codec.bytes_to_hex(q.to_sec1_compressed())
  let saved = self.journal.clone_snapshot()
  match
    self.record_import_metadata_in_journal(
      key_id,
      label_hex,
      material_fp,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
      pub_comp_hex,
      policy.allow_prehashed,
    ) {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      return Err(e)
    }
  }
  match self.flush_sink_if_present(key_id, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.handle_flush_failure(saved, "import_secp256k1")
      return Err(e)
    }
  }
  let mut old_wipe_err : @crypto_types.ProtocolErrorCode? = None
  match self.keys.get(label_hex) {
    Some(old_rec) =>
      if !old_rec.vault_handle.same_slot(slot_handle) {
        match (vault.free_secret)(old_rec.vault_handle) {
          Ok(_) => ()
          Err(e) => old_wipe_err = Some(e)
        }
      }
    None => ()
  }
  match old_wipe_err {
    Some(we) => {
      // A1-01: Check old-slot wipe failure BEFORE mutating `persisted_keys` or
      // `persisted_materials`. Remove the failed/quarantined previous slot and do NOT
      // take ownership of `slot_handle` so the caller's rollback free leaves no stale handle.
      self.keys.remove(label_hex)
      self.record_wipe_failure_fence("vault-wipe-rotation-failed")
      return Err(we)
    }
    None => ()
  }
  self.persisted_keys.set(label_hex, {
    curve: Some(@vocab.EcdsaCurve::Secp256k1),
    current_epoch: key_epoch,
    revoked: false,
    current_material_fp: Some(material_fp),
    current_public_key_hex: Some(pub_comp_hex),
    current_allow_prehashed: Some(policy.allow_prehashed),
  })
  self.persisted_materials.set(material_fp, {
    curve: Some(@vocab.EcdsaCurve::Secp256k1),
    owner_label_hex: Some(label_hex),
    revoked: false,
  })
  self.keys.set(label_hex, {
    physical_key_id,
    label_hex,
    physical_key_hex: material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
    vault_handle: slot_handle,
    stored_public_key: Secp256k1(q),
    allow_prehashed: policy.allow_prehashed,
  })
  self.aliases.set(key_id, label_hex)
  Ok({
    key_id,
    physical_key_id,
    label_hex,
    physical_key_hex: material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
  })
}

///|
/// Import a `secp256k1` secret key (32-byte big-endian scalar) with explicit custody policy into the guarded vault (`CR-07`, `CAG-15`, `SOL-02`, `SOL-03`, `V032-H-017`, `A1-04`, `A1-06`).
/// Allocates directly into the guarded vault (which validates `1 <= d < n` inside the mlocked C workspace)
/// without constructing a redundant heap `SecretScalarSecp256k1` before `vault.alloc_secp256k1`.
/// Security note (`A1-04`): `secret_bytes : Bytes` is an immutable MoonBit GC-heap byte buffer
/// that CANNOT be zeroized after import; callers with a mutable secret buffer SHOULD use
/// `import_secp256k1_key_wipeable_with_policy(FixedArray[Byte])` so the ingress buffer is
/// unconditionally overwritten via C `explicit_bzero` on both success and failure.
pub fn EcdsaCustodySigner::import_secp256k1_key_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Check slot preconditions BEFORE allocating a guarded vault slot (`A1-03`)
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
  let vault_handle = match vault.alloc_secp256k1(secret_bytes) {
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
    Err(e) =>
      match vault.free_secp256k1(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
/// Import a `secp256k1` secret key from a wipeable `FixedArray[Byte]` with explicit custody
/// policy (`A1-04`, `A1-06`). Unconditionally overwrites `secret_bytes` via C `explicit_bzero`
/// on EVERY success and failure return path.
pub fn EcdsaCustodySigner::import_secp256k1_key_wipeable_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
    ) {
    Ok(_) => ()
    Err(e) => {
      (vault.wipe_byte_array)(secret_bytes)
      return Err(e)
    }
  }
  // `alloc_secp256k1_wipeable` unconditionally wipes `secret_bytes` in C on both Ok and Err.
  let vault_handle = match vault.alloc_secp256k1_wipeable(secret_bytes) {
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
    Err(e) =>
      match vault.free_secp256k1(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
/// Import a `secp256k1` secret key (32-byte big-endian scalar) under the standard transcript-only policy (`allow_prehashed = false`).
/// Security note (`A1-04`): `secret_bytes : Bytes` is immutable on the MoonBit GC heap; prefer
/// `import_secp256k1_key_wipeable(FixedArray[Byte])` when zeroizing ingress secret bytes.
pub fn EcdsaCustodySigner::import_secp256k1_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.import_secp256k1_key_with_policy(
    key_id,
    physical_key_id,
    key_epoch,
    secret_bytes,
    EcdsaKeyImportPolicy::standard(),
  )
}

///|
/// Import a `secp256k1` secret key from a wipeable `FixedArray[Byte]` under the standard
/// transcript-only policy (`A1-04`), wiping `secret_bytes` unconditionally on both Ok and Err.
pub fn EcdsaCustodySigner::import_secp256k1_key_wipeable(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.import_secp256k1_key_wipeable_with_policy(
    key_id,
    physical_key_id,
    key_epoch,
    secret_bytes,
    EcdsaKeyImportPolicy::standard(),
  )
}

///|
/// Register a `P-256` key already allocated in the guarded native vault (`SOL-03`, `D6`).
pub fn EcdsaCustodySigner::import_p256_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleP256,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let slot_handle : VaultSlotHandle = P256Slot(vault_handle)
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let label_hex = match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
    ) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  match self.check_vault_handle_not_aliased(label_hex, slot_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (q, material_fp) = match
    derive_pub_and_material_fp_p256_from_vault(vault, slot_handle) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match
    self.validate_material_for_import(
      material_fp,
      label_hex,
      @vocab.EcdsaCurve::P256,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let pub_comp_hex = @codec.bytes_to_hex(q.to_sec1_compressed())
  let saved = self.journal.clone_snapshot()
  match
    self.record_import_metadata_in_journal(
      key_id,
      label_hex,
      material_fp,
      key_epoch,
      @vocab.EcdsaCurve::P256,
      pub_comp_hex,
      policy.allow_prehashed,
    ) {
    Ok(_) => ()
    Err(e) => {
      self.journal.restore_snapshot(saved)
      return Err(e)
    }
  }
  match self.flush_sink_if_present(key_id, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.handle_flush_failure(saved, "import_p256")
      return Err(e)
    }
  }
  let mut old_wipe_err : @crypto_types.ProtocolErrorCode? = None
  match self.keys.get(label_hex) {
    Some(old_rec) =>
      if !old_rec.vault_handle.same_slot(slot_handle) {
        match (vault.free_secret)(old_rec.vault_handle) {
          Ok(_) => ()
          Err(e) => old_wipe_err = Some(e)
        }
      }
    None => ()
  }
  match old_wipe_err {
    Some(we) => {
      // A1-01: Check old-slot wipe failure BEFORE mutating `persisted_keys` or
      // `persisted_materials`. Remove the failed/quarantined previous slot and do NOT
      // take ownership of `slot_handle` so the caller's rollback free leaves no stale handle.
      self.keys.remove(label_hex)
      self.record_wipe_failure_fence("vault-wipe-rotation-failed")
      return Err(we)
    }
    None => ()
  }
  self.persisted_keys.set(label_hex, {
    curve: Some(@vocab.EcdsaCurve::P256),
    current_epoch: key_epoch,
    revoked: false,
    current_material_fp: Some(material_fp),
    current_public_key_hex: Some(pub_comp_hex),
    current_allow_prehashed: Some(policy.allow_prehashed),
  })
  self.persisted_materials.set(material_fp, {
    curve: Some(@vocab.EcdsaCurve::P256),
    owner_label_hex: Some(label_hex),
    revoked: false,
  })
  self.keys.set(label_hex, {
    physical_key_id,
    label_hex,
    physical_key_hex: material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
    vault_handle: slot_handle,
    stored_public_key: P256(q),
    allow_prehashed: policy.allow_prehashed,
  })
  self.aliases.set(key_id, label_hex)
  Ok({
    key_id,
    physical_key_id,
    label_hex,
    physical_key_hex: material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
  })
}

///|
/// Import a `P-256` secret key (32-byte big-endian scalar) with explicit custody policy into the guarded vault (`CR-07`, `CAG-15`, `SOL-02`, `SOL-03`, `V032-H-017`, `A1-04`, `A1-06`).
/// Allocates directly into the guarded vault (which validates `1 <= d < n` inside the mlocked C workspace)
/// without constructing a redundant heap `SecretScalarP256` before `vault.alloc_p256`.
/// Security note (`A1-04`): `secret_bytes : Bytes` is an immutable MoonBit GC-heap byte buffer
/// that CANNOT be zeroized after import; callers with a mutable secret buffer SHOULD use
/// `import_p256_key_wipeable_with_policy(FixedArray[Byte])` so the ingress buffer is
/// unconditionally overwritten via C `explicit_bzero` on both success and failure.
pub fn EcdsaCustodySigner::import_p256_key_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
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
  let vault_handle = match vault.alloc_p256(secret_bytes) {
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
    Err(e) =>
      match vault.free_p256(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
/// Import a `P-256` secret key from a wipeable `FixedArray[Byte]` with explicit custody
/// policy (`A1-04`, `A1-06`). Unconditionally overwrites `secret_bytes` via C `explicit_bzero`
/// on EVERY success and failure return path.
pub fn EcdsaCustodySigner::import_p256_key_wipeable_with_policy(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  match
    self.validate_import_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
    ) {
    Ok(_) => ()
    Err(e) => {
      (vault.wipe_byte_array)(secret_bytes)
      return Err(e)
    }
  }
  let vault_handle = match vault.alloc_p256_wipeable(secret_bytes) {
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
    Err(e) =>
      match vault.free_p256(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
/// Import a `P-256` secret key (32-byte big-endian scalar) under the standard transcript-only policy (`allow_prehashed = false`).
/// Security note (`A1-04`): `secret_bytes : Bytes` is immutable on the MoonBit GC heap; prefer
/// `import_p256_key_wipeable(FixedArray[Byte])` when zeroizing ingress secret bytes.
pub fn EcdsaCustodySigner::import_p256_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.import_p256_key_with_policy(
    key_id,
    physical_key_id,
    key_epoch,
    secret_bytes,
    EcdsaKeyImportPolicy::standard(),
  )
}

///|
/// Import a `P-256` secret key from a wipeable `FixedArray[Byte]` under the standard
/// transcript-only policy (`A1-04`), wiping `secret_bytes` unconditionally on both Ok and Err.
pub fn EcdsaCustodySigner::import_p256_key_wipeable(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.import_p256_key_wipeable_with_policy(
    key_id,
    physical_key_id,
    key_epoch,
    secret_bytes,
    EcdsaKeyImportPolicy::standard(),
  )
}

///|
priv struct ValidatedReloadTarget {
  label_hex : String
  expected_material_fp : String
  expected_public_key_hex : String
  effective_allow_prehashed : Bool
}

///|
/// Validate reload preconditions against durably persisted curve, public-key,
/// key-material fingerprint, and `allow_prehashed` policy (`Finding #5`).
/// Fails closed if any persisted binding field is missing, if curve is swapped,
/// or if reload attempts to escalate `allow_prehashed = false -> true`.
fn EcdsaCustodySigner::validate_reload_preconditions(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  curve : @vocab.EcdsaCurve,
  policy : EcdsaKeyImportPolicy,
) -> Result[ValidatedReloadTarget, @crypto_types.ProtocolErrorCode] {
  if !is_valid_user_key_id(key_id) || key_epoch <= 0L {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let label_hex = match canonical_physical_key_hex(physical_key_id) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let meta = match self.persisted_keys.get(label_hex) {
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
    Some(c) if c == curve => ()
    _ => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let expected_material_fp = match meta.current_material_fp {
    Some(fp) => fp
    None => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let expected_public_key_hex = match meta.current_public_key_hex {
    Some(pk) => pk
    None => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let persisted_allow_prehashed = match meta.current_allow_prehashed {
    Some(flag) => flag
    None => return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if !persisted_allow_prehashed && policy.allow_prehashed {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if self.journal.is_physical_key_revoked(expected_material_fp) {
    return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
  }
  match self.persisted_materials.get(expected_material_fp) {
    Some(m) if m.revoked =>
      return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
    _ => ()
  }
  match self.aliases.get(key_id) {
    Some(mapped_lh) if mapped_lh == label_hex => ()
    _ => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  if self.keys.get(label_hex) is Some(_) {
    return Err(@crypto_types.ProtocolErrorCode::ConflictDetected)
  }
  Ok({
    label_hex,
    expected_material_fp,
    expected_public_key_hex,
    effective_allow_prehashed: persisted_allow_prehashed &&
    policy.allow_prehashed,
  })
}

///|
/// Re-attach a pre-allocated guarded `secp256k1` `vault_handle` for a key recovered after restart
/// without materializing `SecretScalarSecp256k1` on the MoonBit heap (`SOL-02`, `SOL-03`, `Finding #5`).
/// Strictly verifies curve, compressed SEC1 public key, key-material fingerprint, and prehash policy.
pub fn EcdsaCustodySigner::reload_recovered_secp256k1_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleSecp256k1,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let slot_handle : VaultSlotHandle = Secp256k1Slot(vault_handle)
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target = match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
      policy,
    ) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match self.check_vault_handle_not_aliased(target.label_hex, slot_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (q, actual_material_fp) = match
    derive_pub_and_material_fp_secp256k1_from_vault(vault, slot_handle) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if self.journal.is_physical_key_revoked(actual_material_fp) {
    return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
  }
  match self.persisted_materials.get(actual_material_fp) {
    Some(m) if m.revoked =>
      return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
    _ => ()
  }
  let actual_pub_hex = @codec.bytes_to_hex(q.to_sec1_compressed())
  if actual_material_fp != target.expected_material_fp ||
    actual_pub_hex != target.expected_public_key_hex {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  self.keys.set(target.label_hex, {
    physical_key_id,
    label_hex: target.label_hex,
    physical_key_hex: actual_material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
    vault_handle: slot_handle,
    stored_public_key: Secp256k1(q),
    allow_prehashed: target.effective_allow_prehashed,
  })
  Ok({
    key_id,
    physical_key_id,
    label_hex: target.label_hex,
    physical_key_hex: actual_material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::Secp256k1,
  })
}

///|
/// Re-attach `secp256k1` secret material (32-byte big-endian scalar) into the guarded vault for a key recovered after restart (`SOL-02`, `SOL-03`, `Finding #5`, `V032-H-017`, `A1-04`, `A1-06`).
/// Allocates directly into the guarded vault without constructing a redundant heap `SecretScalarSecp256k1` before `vault.alloc_secp256k1`.
/// Security note (`A1-04`): `secret_bytes : Bytes` is immutable on the MoonBit GC heap; prefer
/// `reload_recovered_secp256k1_key_wipeable(FixedArray[Byte])` when zeroizing ingress secret bytes.
pub fn EcdsaCustodySigner::reload_recovered_secp256k1_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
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
      policy,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault_handle = match vault.alloc_secp256k1(secret_bytes) {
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
    Err(e) =>
      match vault.free_secp256k1(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
/// Re-attach `secp256k1` secret material from a wipeable `FixedArray[Byte]` after restart (`A1-04`, `A1-06`).
/// Unconditionally overwrites `secret_bytes` via C `explicit_bzero` on EVERY success and failure path.
pub fn EcdsaCustodySigner::reload_recovered_secp256k1_key_wipeable(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::Secp256k1,
      policy,
    ) {
    Ok(_) => ()
    Err(e) => {
      (vault.wipe_byte_array)(secret_bytes)
      return Err(e)
    }
  }
  let vault_handle = match vault.alloc_secp256k1_wipeable(secret_bytes) {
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
    Err(e) =>
      match vault.free_secp256k1(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
/// Re-attach a pre-allocated guarded `P-256` `vault_handle` for a key recovered after restart
/// without materializing `SecretScalarP256` on the MoonBit heap (`SOL-02`, `SOL-03`, `Finding #5`, `D6`).
/// Strictly verifies curve, compressed SEC1 public key, key-material fingerprint, and prehash policy.
pub fn EcdsaCustodySigner::reload_recovered_p256_vault_handle(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleP256,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  let slot_handle : VaultSlotHandle = P256Slot(vault_handle)
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let target = match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
      policy,
    ) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match self.check_vault_handle_not_aliased(target.label_hex, slot_handle) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (q, actual_material_fp) = match
    derive_pub_and_material_fp_p256_from_vault(vault, slot_handle) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if self.journal.is_physical_key_revoked(actual_material_fp) {
    return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
  }
  match self.persisted_materials.get(actual_material_fp) {
    Some(m) if m.revoked =>
      return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
    _ => ()
  }
  let actual_pub_hex = @codec.bytes_to_hex(q.to_sec1_compressed())
  if actual_material_fp != target.expected_material_fp ||
    actual_pub_hex != target.expected_public_key_hex {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  self.keys.set(target.label_hex, {
    physical_key_id,
    label_hex: target.label_hex,
    physical_key_hex: actual_material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
    vault_handle: slot_handle,
    stored_public_key: P256(q),
    allow_prehashed: target.effective_allow_prehashed,
  })
  Ok({
    key_id,
    physical_key_id,
    label_hex: target.label_hex,
    physical_key_hex: actual_material_fp,
    key_epoch,
    curve: @vocab.EcdsaCurve::P256,
  })
}

///|
/// Re-attach `P-256` secret material (32-byte big-endian scalar) into the guarded vault for a key recovered after restart (`SOL-02`, `SOL-03`, `Finding #5`, `V032-H-017`, `A1-04`, `A1-06`).
/// Allocates directly into the guarded vault without constructing a redundant heap `SecretScalarP256` before `vault.alloc_p256`.
/// Security note (`A1-04`): `secret_bytes : Bytes` is immutable on the MoonBit GC heap; prefer
/// `reload_recovered_p256_key_wipeable(FixedArray[Byte])` when zeroizing ingress secret bytes.
pub fn EcdsaCustodySigner::reload_recovered_p256_key(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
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
      policy,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let vault_handle = match vault.alloc_p256(secret_bytes) {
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
    Err(e) =>
      match vault.free_p256(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
/// Re-attach `P-256` secret material from a wipeable `FixedArray[Byte]` after restart (`A1-04`, `A1-06`).
/// Unconditionally overwrites `secret_bytes` via C `explicit_bzero` on EVERY success and failure path.
pub fn EcdsaCustodySigner::reload_recovered_p256_key_wipeable(
  self : EcdsaCustodySigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => {
      self.wipe_caller_secret_bytes(secret_bytes)
      return Err(e)
    }
  }
  match
    self.validate_reload_preconditions(
      key_id,
      physical_key_id,
      key_epoch,
      @vocab.EcdsaCurve::P256,
      policy,
    ) {
    Ok(_) => ()
    Err(e) => {
      (vault.wipe_byte_array)(secret_bytes)
      return Err(e)
    }
  }
  let vault_handle = match vault.alloc_p256_wipeable(secret_bytes) {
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
    Err(e) =>
      match vault.free_p256(vault_handle) {
        Ok(_) => Err(e)
        Err(wipe_err) => {
          self.record_wipe_failure_fence(
            "vault-wipe-rollback-failed:orig=" + protocol_error_tag(e),
          )
          Err(wipe_err)
        }
      }
  }
}

///|
fn EcdsaCustodySigner::resolve_active_key(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
) -> Result[StoredKeyRecord, @crypto_types.ProtocolErrorCode] {
  let mapped_label_hex = match self.aliases.get(handle.key_id) {
    Some(h) => h
    None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  if mapped_label_hex != handle.label_hex {
    return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  match self.persisted_keys.get(mapped_label_hex) {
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
  if self.journal.is_physical_key_revoked(handle.physical_key_hex) {
    return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
  }
  match self.persisted_materials.get(handle.physical_key_hex) {
    Some(mat) if mat.revoked =>
      return Err(@crypto_types.ProtocolErrorCode::RevokedKey)
    _ => ()
  }
  let rec = match self.keys.get(mapped_label_hex) {
    Some(r) => r
    None => return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  if rec.physical_key_id != handle.physical_key_id ||
    rec.physical_key_hex != handle.physical_key_hex ||
    rec.key_epoch != handle.key_epoch {
    return Err(@crypto_types.ProtocolErrorCode::StaleKeyHandle)
  }
  if rec.curve != handle.curve {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  Ok(rec)
}

///|
/// Permanently revoke the physical key AND cryptographic key material bound to `handle`,
/// durably commit the revocation across slot, key-material fingerprint, and first-class
/// `CustodyJournal` `REVKEY` records (`Finding #2`), call `vault.free_secret(rec.vault_handle)`
/// to `explicit_bzero` and release the guarded slot, AND erase the key record from signer memory
/// (`CAG-15`, `SOL-03`).
pub fn EcdsaCustodySigner::revoke_key(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let owned_mats : Array[String] = [rec.physical_key_hex]
  for entry in self.persisted_materials {
    if entry.0 != rec.physical_key_hex &&
      entry.1.owner_label_hex == Some(rec.label_hex) {
      owned_mats.push(entry.0)
    }
  }
  let saved = self.journal.clone_snapshot()
  self.journal.upsert_key_meta(
    handle.key_id,
    rec.physical_key_hex,
    rec.key_epoch,
    true,
  )
  self.journal.upsert_key_meta(
    ECDSA_META_SLOT_PREFIX + rec.label_hex,
    rec.physical_key_hex,
    rec.key_epoch,
    true,
  )
  for mat_fp in owned_mats {
    self.journal.upsert_key_meta(
      ECDSA_META_MAT_PREFIX + mat_fp,
      rec.label_hex,
      rec.key_epoch,
      true,
    )
    try {
      self.journal.revoke_physical_key(mat_fp)
    } catch {
      e => {
        self.journal.restore_snapshot(saved)
        return Err(e.error_code())
      }
    }
  }
  let flush_err : @crypto_types.ProtocolErrorCode? = match
    self.flush_sink_if_present(handle.key_id, "") {
    Ok(_) => None
    Err(e) => {
      let became_fenced = self.handle_flush_failure(saved, "revoke_key")
      if !became_fenced {
        return Err(e)
      }
      Some(e)
    }
  }
  match self.persisted_keys.get(rec.label_hex) {
    Some(prev) => self.persisted_keys.set(rec.label_hex, { ..prev, revoked: true })
    None =>
      self.persisted_keys.set(rec.label_hex, {
        curve: Some(rec.curve),
        current_epoch: rec.key_epoch,
        revoked: true,
        current_material_fp: Some(rec.physical_key_hex),
        current_public_key_hex: None,
        current_allow_prehashed: Some(rec.allow_prehashed),
      })
  }
  for mat_fp in owned_mats {
    match self.persisted_materials.get(mat_fp) {
      Some(prev) =>
        self.persisted_materials.set(mat_fp, { ..prev, revoked: true })
      None =>
        self.persisted_materials.set(mat_fp, {
          curve: Some(rec.curve),
          owner_label_hex: Some(rec.label_hex),
          revoked: true,
        })
    }
  }
  // A2: Unload EVERY live label holding any revoked key material (not only `rec.label_hex`).
  let labels_to_unload : Array[(String, VaultSlotHandle)] = []
  for entry in self.keys {
    let other_label = entry.0
    let other_rec = entry.1
    if other_label == rec.label_hex ||
      owned_mats.contains(other_rec.physical_key_hex) {
      labels_to_unload.push((other_label, other_rec.vault_handle))
    }
  }
  let mut free_res : Result[Unit, @crypto_types.ProtocolErrorCode] = Ok(())
  for item in labels_to_unload {
    let (lbl, vh) = item
    self.keys.remove(lbl)
    match self.persisted_keys.get(lbl) {
      Some(prev) => self.persisted_keys.set(lbl, { ..prev, revoked: true })
      None => ()
    }
    match self.vault {
      Some(vault) =>
        match (vault.free_secret)(vh) {
          Ok(_) => ()
          Err(e) => if free_res is Ok(_) { free_res = Err(e) }
        }
      None => ()
    }
  }
  match free_res {
    Err(_) => self.record_wipe_failure_fence("vault-wipe-revoke-failed")
    Ok(_) => ()
  }
  match flush_err {
    Some(e) => Err(e)
    None => free_res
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
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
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
    consumed: { val: false },
  })
}

///|
/// Register a second handle alias pointing to the SAME underlying physical key (`FM-Q3`).
pub fn EcdsaCustodySigner::register_alias(
  self : EcdsaCustodySigner,
  alias_key_id : String,
  existing : EcdsaKeyHandle,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !is_valid_user_key_id(alias_key_id) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let rec = match self.resolve_active_key(existing) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  match self.aliases.get(alias_key_id) {
    Some(prev_label_hex) =>
      if prev_label_hex != rec.label_hex {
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
  self.journal.upsert_key_meta(
    ECDSA_META_ALIAS_PREFIX + alias_key_id,
    rec.label_hex,
    rec.key_epoch,
    false,
  )
  match self.flush_sink_if_present(alias_key_id, "") {
    Ok(_) => ()
    Err(e) => {
      let _ = self.handle_flush_failure(saved, "register_alias")
      return Err(e)
    }
  }
  self.aliases.set(alias_key_id, rec.label_hex)
  Ok({
    key_id: alias_key_id,
    physical_key_id: rec.physical_key_id,
    label_hex: rec.label_hex,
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
fn EcdsaCustodySigner::resolve_canonical_nonce_hex(
  self : EcdsaCustodySigner,
  reservation_key : String,
) -> String? {
  let raw_hex = reservation_nonce_hex(reservation_key)
  if raw_hex.length() != 64 {
    return None
  }
  if self.reservations.get(raw_hex) is Some(_) {
    return Some(raw_hex)
  }
  match self.reservation_aliases.get(raw_hex) {
    Some(canon_hex) => Some(canon_hex)
    None => Some(raw_hex)
  }
}

///|
/// Return a detached defensive copy of the reservation state (`A4`):
/// any `Resolved(Digest32)` carries a freshly cloned `Digest32` so mutating or
/// wiping caller buffers can never alias signer state.
pub fn EcdsaCustodySigner::reservation_state(
  self : EcdsaCustodySigner,
  reservation_key : String,
) -> EcdsaReservationState? {
  match self.resolve_canonical_nonce_hex(reservation_key) {
    Some(nonce_hex) =>
      match self.reservations.get(nonce_hex) {
        Some(Pending) => Some(Pending)
        Some(Resolved(dig)) => Some(Resolved(clone_digest32(dig)))
        Some(Unresolved(reason)) => Some(Unresolved(reason))
        None => None
      }
    None => None
  }
}

///|
/// Return the durable `JournalRecord` (including any persisted `ReconciliationAttribution`)
/// associated with `reservation_key` (`07-09`), if present in the live journal.
pub fn EcdsaCustodySigner::lookup_reservation_record(
  self : EcdsaCustodySigner,
  reservation_key : String,
) -> @custody.JournalRecord? {
  match self.resolve_canonical_nonce_hex(reservation_key) {
    Some(nonce_hex) =>
      match self.req_id_by_nonce.get(nonce_hex) {
        Some(req_id) => self.journal.lookup_request(req_id)
        None => None
      }
    None => None
  }
}

///|
fn profile_curve_and_low_s(
  profile_id : String,
) -> Result[(@vocab.EcdsaCurve, LowSPolicy), @crypto_types.ProtocolErrorCode] {
  match EcdsaProfile::parse(profile_id) {
    Ok(profile) =>
      if profile.is_custody_signing_profile() {
        Ok((profile.curve(), profile.low_s_policy()))
      } else {
        Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
      }
    Err(_) => Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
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
/// Build the profile-independent, key-material-bound nonce reservation key (`Finding #16`):
/// binds `(curve, key_material_fp, key_epoch, digest_mod_n, retry_idx)` independent of
/// `profile_id` so the same RFC 6979 nonce can NEVER release `(r, s)` under `Der` and
/// `(r, n-s)` under `Cip49`.
fn build_reservation_key(
  curve : @vocab.EcdsaCurve,
  physical_key_hex : String,
  key_epoch : Int64,
  digest : @crypto_types.Digest32,
  retry_idx : Int,
) -> @vocab.EcdsaNonceReservationKey {
  let digest_mod_n_hex = match curve {
    @vocab.EcdsaCurve::Secp256k1 =>
      @field.bits2int_mod_n_secp256k1(digest).to_hex_be()
    @vocab.EcdsaCurve::P256 => @field.bits2int_mod_n_p256(digest).to_hex_be()
  }
  {
    curve,
    profile_id: ECDSA_NONCE_PROFILE_SCOPE,
    physical_key_id: physical_key_hex,
    key_epoch,
    digest_mod_n_hex,
    retry_idx,
  }
}

///|
/// Compatibility view helper computing the legacy 6-tuple reservation key for in-memory
/// read-only lookup aliasing (`reservation_state` / `reconcile_unresolved`).
/// NEVER used for journal uniqueness or nonce reservation identity!
fn build_legacy_profile_reservation_key(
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
/// Issue an authenticated operator `ReconciliationCredential` bound to this signer's
/// custody journal lineage (`D2`).
pub fn EcdsaCustodySigner::issue_reconciliation_credential(
  self : EcdsaCustodySigner,
  operator_id : String,
) -> Result[@custody.ReconciliationCredential, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  try {
    Ok(self.journal.issue_reconciliation_credential(operator_id))
  } catch {
    e => Err(e.error_code())
  }
}

///|
/// Record a monotonic holder-transfer epoch and mint an authenticated `HolderTransferRecord`
/// bound to this signer's custody journal (`D2`).
pub fn EcdsaCustodySigner::record_holder_transfer(
  self : EcdsaCustodySigner,
  transfer_epoch : Int64,
) -> Result[@custody.HolderTransferRecord, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  try {
    Ok(self.journal.record_holder_transfer(transfer_epoch))
  } catch {
    e => Err(e.error_code())
  }
}

///|
/// Explicitly reconcile an `Unresolved` reservation under operator authority (`FM-Q3`, `D1-F9`, `CR-04`, `07-06`, `07-09`, `D2`).
/// Validates operator identity, reason, cryptographic credential/transfer binding, and recall epoch,
/// promotes any live failed-commit reservation cleanly in the journal so live reconciliation succeeds
/// without restart (`07-06`), records durable operator attribution (`07-09`), and flushes the mandatory
/// durable sink fail-closed (`SOL-02`).
pub fn EcdsaCustodySigner::reconcile_unresolved(
  self : EcdsaCustodySigner,
  reservation_key : String,
  decision : @custody.ReconciliationDecision,
  authority : @custody.ReconciliationAuthority,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !has_non_whitespace(authority.operator_id()) {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if !has_non_whitespace(authority.reason()) {
    return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  if authority.fresh_recall_epoch() <= 0L {
    return Err(@crypto_types.ProtocolErrorCode::StaleTicket)
  }
  let nonce_hex = match self.resolve_canonical_nonce_hex(reservation_key) {
    Some(h) => h
    None => return Err(@crypto_types.ProtocolErrorCode::InvalidEncoding)
  }
  let unresolved_reason = match self.reservations.get(nonce_hex) {
    Some(Unresolved(r)) => r
    _ => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let req_id = match self.req_id_by_nonce.get(nonce_hex) {
    Some(r) => r
    None => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let saved = self.journal.clone_snapshot()
  let updated = try {
    match self.journal.lookup_request(req_id) {
      Some(existing) =>
        match existing.outcome {
          @crypto_types.Unresolved(_) =>
            self.journal.reconcile_unresolved(req_id, decision, authority)
          @crypto_types.Pending => {
            let _ = self.journal.mark_unresolved(req_id, unresolved_reason)
            self.journal.reconcile_unresolved(req_id, decision, authority)
          }
          _ => {
            self.journal.restore_snapshot(saved)
            return Err(@crypto_types.ProtocolErrorCode::ConflictDetected)
          }
        }
      None =>
        match self.failed_pending_requests.get(nonce_hex) {
          Some(spec) => {
            self.journal.record_pending(
              spec.req_ident,
              @crypto_types.KeyOperation::Sign,
              Some(spec.nonce_ident),
              spec.physical_key_hex,
              spec.key_epoch,
              ECDSA_PROVIDER_ID,
            )
            let _ = self.journal.mark_unresolved(req_id, spec.reason)
            self.journal.reconcile_unresolved(req_id, decision, authority)
          }
          None => {
            self.journal.restore_snapshot(saved)
            return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
          }
        }
    }
  } catch {
    e => {
      self.journal.restore_snapshot(saved)
      return Err(e.error_code())
    }
  }
  match self.flush_sink_required(updated.identity.key_id, req_id) {
    Ok(_) => ()
    Err(e) => {
      let _ = self.handle_flush_failure(saved, "reconcile_unresolved")
      return Err(e)
    }
  }
  self.failed_pending_requests.remove(nonce_hex)
  match decision {
    ConfirmResolved(dig) => self.reservations.set(nonce_hex, Resolved(dig))
    ConfirmAborted(_) =>
      self.reservations.set(nonce_hex, Resolved(updated.identity.intent_digest))
  }
  self.record_settled_nonce(nonce_hex, self.journal.sequence_u64())
  Ok(())
}

///|
/// Reserve a single profile-independent `(curve, key_material_fp, epoch, digest_mod_n, retry_idx)`
/// slot in memory AND in the durable `CustodyJournal` + mandatory sink STRICTLY BEFORE deriving `k`
/// (`SOL-02`, `D1-F6`, `Finding #16`).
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
    rec.physical_key_hex,
    rec.key_epoch,
    digest,
    retry_idx,
  )
  let rkey_str = rkey.canonical_string()
  let nonce_ident = rkey.to_nonce_identity()
  let nonce_hex = nonce_ident.nonce_hex
  let legacy_nonce_hex = build_legacy_profile_reservation_key(
    rec.curve,
    profile_id,
    rec.physical_key_id,
    rec.key_epoch,
    digest,
    retry_idx,
  ).to_nonce_identity().nonce_hex
  match self.reservations.get(nonce_hex) {
    Some(Unresolved(_)) =>
      return Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome)
    Some(Pending) =>
      return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    Some(Resolved(_)) =>
      return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    None => ()
  }
  // Authoritative durable nonce deduplication: catches replays of terminal settled
  // entries pruned from the bounded in-memory cache without mutating maps or sequence.
  let reserved_durably = try {
    self.journal.is_nonce_reserved(rec.physical_key_hex, nonce_ident)
  } catch {
    e => return Err(e.error_code())
  }
  if reserved_durably {
    return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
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
    // D1-F6 + Finding #2: physical_key_hex is the cryptographic key-material fingerprint (5th arg);
    // provider_id ("ecdsa-custody-signer") is the 7th arg.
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
      let became_fenced = self.handle_flush_failure(saved, "reserve_pending")
      self.reservation_aliases.set(legacy_nonce_hex, nonce_hex)
      self.req_id_by_nonce.set(nonce_hex, req_id)
      if !became_fenced {
        self.failed_pending_requests.set(nonce_hex, {
          req_ident,
          nonce_ident,
          physical_key_hex: rec.physical_key_hex,
          key_epoch: rec.key_epoch,
          reason: "journal-pending-flush-failed",
        })
      }
      self.reservations.set(nonce_hex, Unresolved("journal-pending-flush-failed"))
      return Err(e)
    }
  }
  self.reservation_aliases.set(legacy_nonce_hex, nonce_hex)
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
      self.req_id_by_nonce.set(nonce_hex, req_id)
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
      let _ = self.handle_flush_failure(saved, "finalize_resolved")
      self.req_id_by_nonce.set(nonce_hex, req_id)
      self.reservations.set(
        nonce_hex,
        Unresolved("journal-resolve-flush-failed"),
      )
      return Err(e)
    }
  }
  self.reservations.set(nonce_hex, Resolved(out_digest))
  self.record_settled_nonce(nonce_hex, self.journal.sequence_u64())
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
      self.req_id_by_nonce.set(nonce_hex, req_id)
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
      let _ = self.handle_flush_failure(saved, "finalize_rejected")
      self.req_id_by_nonce.set(nonce_hex, req_id)
      self.reservations.set(
        nonce_hex,
        Unresolved("journal-reject-flush-failed"),
      )
      return Err(e)
    }
  }
  self.reservations.set(nonce_hex, Resolved(intent_digest))
  self.record_settled_nonce(nonce_hex, self.journal.sequence_u64())
  Ok(())
}

///|
/// Fence a reservation as `Unresolved` with a durable flush attempt and ambiguous-commit handling.
fn EcdsaCustodySigner::fence_unresolved_with_reason(
  self : EcdsaCustodySigner,
  key_id : String,
  req_id : String,
  nonce_hex : String,
  reason : String,
) -> Unit {
  let saved = self.journal.clone_snapshot()
  try {
    let _ = self.journal.mark_unresolved(req_id, reason)
  } catch {
    _ => ()
  }
  match self.flush_sink_required(key_id, req_id) {
    Ok(_) => ()
    Err(_) => {
      let _ = self.handle_flush_failure(saved, reason)
    }
  }
  self.req_id_by_nonce.set(nonce_hex, req_id)
  self.reservations.set(nonce_hex, Unresolved(reason))
}

///|
/// Fence reservation as `Unresolved` on mandatory `self_verify` failure.
fn EcdsaCustodySigner::fence_self_verify_failure(
  self : EcdsaCustodySigner,
  key_id : String,
  req_id : String,
  nonce_hex : String,
) -> Unit {
  let saved = self.journal.clone_snapshot()
  try {
    let _ = self.journal.mark_unresolved(req_id, "self-verify-failed")
  } catch {
    _ => ()
  }
  match self.flush_sink_required(key_id, req_id) {
    Ok(_) => ()
    Err(_) => {
      let _ = self.handle_flush_failure(saved, "self-verify-failed")
    }
  }
  self.req_id_by_nonce.set(nonce_hex, req_id)
  self.reservations.set(nonce_hex, Unresolved("self-verify-failed"))
  if self.fenced_ambiguous_commit is None {
    self.fenced_ambiguous_commit = Some("self-verify-failed")
  }
}

///|
/// Release a durably recorded signature from a single-shot `RecordedStage` witness (`D9`).
/// Accepts ONLY a `RecordedStage` (rejects unverified or unrecorded stages at compile time)
/// and consumes it once (`NonceAlreadyReserved` on any second release attempt).
pub fn EcdsaCustodySigner::finalize_recorded_release(
  self : EcdsaCustodySigner,
  recorded : RecordedStage,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if recorded.consumed.val {
    return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }
  recorded.consumed.val = true
  self.emit_trace_step(@vocab.SignStep::Release)
  Ok({
    curve: recorded.curve,
    profile_id: recorded.profile_id,
    r_bytes: recorded.r_bytes,
    s_bytes: recorded.s_bytes,
    p1363_bytes: recorded.p1363_bytes,
    der_bytes: recorded.der_bytes,
    retry_idx: recorded.retry_idx_used,
    was_high_s: recorded.was_high_s,
    reservation_key: recorded.rkey_str,
    low_s_policy: recorded.low_s_policy,
  })
}

///|
/// Encode P1363/DER outputs, enforce single-shot stage progression (`VerifiedStage` ->
/// durable `Resolved` journal commit -> `RecordedStage` -> single-shot release, `D9`),
/// and commit fail-closed journal resolution + sink flush before releasing signature.
fn EcdsaCustodySigner::finalize_signed_release(
  self : EcdsaCustodySigner,
  key_id : String,
  curve : @vocab.EcdsaCurve,
  profile_id : String,
  r_bytes : Bytes,
  s_bytes : Bytes,
  retry_idx_used : Int,
  was_high_s : Bool,
  low_s_policy : LowSPolicy,
  req_id : String,
  rkey_str : String,
  nonce_hex : String,
  verified_stage? : VerifiedStage? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  // Defense-in-depth Bone 4b invariant guard before encoding/release:
  // reject any strict high-S output or raw high-S output with `was_high_s == false`.
  let s_is_low = match curve {
    @vocab.EcdsaCurve::Secp256k1 =>
      match @field.FnSecp256k1::from_be_bytes(s_bytes) {
        Ok(sf) =>
          match sf.to_nonzero() {
            Some(snz) => @field.is_low_s_secp256k1(snz)
            None => false
          }
        Err(_) => false
      }
    @vocab.EcdsaCurve::P256 =>
      match @field.FnP256::from_be_bytes(s_bytes) {
        Ok(sf) =>
          match sf.to_nonzero() {
            Some(snz) => @field.is_low_s_p256(snz)
            None => false
          }
        Err(_) => false
      }
  }
  match low_s_policy {
    StrictLowS =>
      if !s_is_low {
        self.fence_self_verify_failure(key_id, req_id, nonce_hex)
        return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
      }
    AllowHighS =>
      if !s_is_low && !was_high_s {
        self.fence_self_verify_failure(key_id, req_id, nonce_hex)
        return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
      }
  }
  let raw_sig : @codec.RawEcdsaSignature = { r: r_bytes, s: s_bytes }
  let p1363_bytes = try {
    @codec.encode_ecdsa_p1363(raw_sig)
  } catch {
    e => {
      self.fence_unresolved_with_reason(key_id, req_id, nonce_hex, "encode-failed")
      return Err(e.code())
    }
  }
  let der_bytes = try {
    @codec.encode_ecdsa_der(raw_sig)
  } catch {
    e => {
      self.fence_unresolved_with_reason(key_id, req_id, nonce_hex, "encode-failed")
      return Err(e.code())
    }
  }
  let out_digest = @codec.sha256_digest(p1363_bytes)
  match self.finalize_journal_resolved(key_id, req_id, nonce_hex, out_digest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  self.emit_trace_step(@vocab.SignStep::Record)
  let stage_verified : VerifiedStage = match verified_stage {
    Some(v) => {
      if v.key_id != key_id || v.req_id != req_id || v.nonce_hex != nonce_hex {
        return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
      }
      v
    }
    None =>
      {
        key_id,
        curve,
        profile_id,
        r_bytes: raw_sig.r,
        s_bytes: raw_sig.s,
        retry_idx_used,
        was_high_s,
        low_s_policy,
        req_id,
        rkey_str,
        nonce_hex,
        consumed: { val: false },
      }
  }
  let recorded = match stage_verified.advance_to_recorded(p1363_bytes, der_bytes) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if recorded.consumed.val {
    return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }
  recorded.consumed.val = true
  self.emit_trace_step(@vocab.SignStep::Release)
  Ok({
    curve: recorded.curve,
    profile_id: recorded.profile_id,
    r_bytes: recorded.r_bytes,
    s_bytes: recorded.s_bytes,
    p1363_bytes: recorded.p1363_bytes,
    der_bytes: recorded.der_bytes,
    retry_idx: recorded.retry_idx_used,
    was_high_s: recorded.was_high_s,
    reservation_key: recorded.rkey_str,
    low_s_policy: recorded.low_s_policy,
  })
}

///|
/// Execute a single production `secp256k1` signing attempt strictly inside the
/// mlocked C11 `GuardedSecretVault` workspace (`SOL-03`, `V032-H-017`):
/// - Routes exclusively through `vault.sign_attempt_rfc6979_ct` (which runs RFC 6979 DRBG
///   + `[k]G` + `r` + `s` inside mlocked `sf_sign_workspace_t` via accelerated SFJ or
///   guarded C11 CT RCB + SafeGCD62 fallback — ZERO MoonBit-heap `k_limbs` / `d_limbs`).
/// - Missing `sign_attempt_rfc6979_ct` or `VaultAttemptUnsupported` FAILS CLOSED with
///   `Err(ForbiddenCapability)` instead of dropping to managed heap limbs.
fn sign_guarded_secp256k1_attempt(
  vault : GuardedSecretVault,
  vault_handle : VaultSlotHandle,
  _reservation_key : String,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  retry_idx : Int,
  on_step? : ((@vocab.SignStep) -> Unit)? = None,
) -> Result[RawAttemptSecp256k1, @crypto_types.ProtocolErrorCode] {
  let c_sign_attempt = match vault.sign_attempt_rfc6979_ct {
    Some(f) => f
    None => return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  match
    c_sign_attempt(
      @vocab.EcdsaCurve::Secp256k1,
      vault_handle,
      digest.to_bytes(),
      retry_idx.reinterpret_as_uint(),
      false,
    ) {
    Ok(VaultAttemptSigned(r_be32, s_be32, c_was_high)) => {
      match on_step {
        Some(cb) => cb(@vocab.SignStep::DeriveK)
        None => ()
      }
      match (@core.U256::from_be_bytes(r_be32), @core.U256::from_be_bytes(s_be32)) {
        (Ok(r_u), Ok(s_u)) => {
          if @core.ct_is_zero_u256(r_u).to_bool() {
            return Ok(ZeroR)
          }
          match
            (
              @field.NonZeroScalarSecp256k1::from_u256_checked(r_u),
              @field.NonZeroScalarSecp256k1::from_u256_checked(s_u),
            ) {
            (Ok(r_nz), Ok(s_nz)) => {
              let signed = RawSignedSecp256k1::from_raw_components(
                r_nz, s_nz, low_s_policy, retry_idx,
              )
              if signed.was_high_s() != c_was_high {
                return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
              }
              match on_step {
                Some(cb) => cb(@vocab.SignStep::SignCore)
                None => ()
              }
              Ok(Signed(signed))
            }
            (Err(e), _) => Err(e)
            (_, Err(e)) => Err(e)
          }
        }
        (Err(e), _) => Err(e)
        (_, Err(e)) => Err(e)
      }
    }
    Ok(VaultAttemptRetry) => {
      match on_step {
        Some(cb) => cb(@vocab.SignStep::DeriveK)
        None => ()
      }
      Ok(ZeroS)
    }
    Ok(VaultAttemptUnsupported) =>
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
    Err(e) => Err(e)
  }
}

///|
/// Execute a single production `P-256` signing attempt strictly inside the
/// mlocked C11 `GuardedSecretVault` workspace (`SOL-03`, `V032-H-017`):
/// - Routes exclusively through `vault.sign_attempt_rfc6979_ct` (accelerated SFJ or
///   guarded C11 CT RCB + SafeGCD62 fallback — ZERO MoonBit-heap `k_limbs` / `d_limbs`).
/// - Missing `sign_attempt_rfc6979_ct` or `VaultAttemptUnsupported` FAILS CLOSED with
///   `Err(ForbiddenCapability)` instead of dropping to managed heap limbs.
fn sign_guarded_p256_attempt(
  vault : GuardedSecretVault,
  vault_handle : VaultSlotHandle,
  _reservation_key : String,
  digest : @crypto_types.Digest32,
  low_s_policy : LowSPolicy,
  retry_idx : Int,
  on_step? : ((@vocab.SignStep) -> Unit)? = None,
) -> Result[RawAttemptP256, @crypto_types.ProtocolErrorCode] {
  let c_sign_attempt = match vault.sign_attempt_rfc6979_ct {
    Some(f) => f
    None => return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  match
    c_sign_attempt(
      @vocab.EcdsaCurve::P256,
      vault_handle,
      digest.to_bytes(),
      retry_idx.reinterpret_as_uint(),
      false,
    ) {
    Ok(VaultAttemptSigned(r_be32, s_be32, c_was_high)) => {
      match on_step {
        Some(cb) => cb(@vocab.SignStep::DeriveK)
        None => ()
      }
      match (@core.U256::from_be_bytes(r_be32), @core.U256::from_be_bytes(s_be32)) {
        (Ok(r_u), Ok(s_u)) => {
          if @core.ct_is_zero_u256(r_u).to_bool() {
            return Ok(ZeroR)
          }
          match
            (
              @field.NonZeroScalarP256::from_u256_checked(r_u),
              @field.NonZeroScalarP256::from_u256_checked(s_u),
            ) {
            (Ok(r_nz), Ok(s_nz)) => {
              let signed = RawSignedP256::from_raw_components(
                r_nz, s_nz, low_s_policy, retry_idx,
              )
              if signed.was_high_s() != c_was_high {
                return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
              }
              match on_step {
                Some(cb) => cb(@vocab.SignStep::SignCore)
                None => ()
              }
              Ok(Signed(signed))
            }
            (Err(e), _) => Err(e)
            (_, Err(e)) => Err(e)
          }
        }
        (Err(e), _) => Err(e)
        (_, Err(e)) => Err(e)
      }
    }
    Ok(VaultAttemptRetry) => {
      match on_step {
        Some(cb) => cb(@vocab.SignStep::DeriveK)
        None => ()
      }
      Ok(ZeroS)
    }
    Ok(VaultAttemptUnsupported) =>
      Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
    Err(e) => Err(e)
  }
}

///|
/// Internal production core signing with compile-time target gating, mandatory durable sink
/// (`SOL-02`), strict guarded secret vault (`SOL-03`), pre-reservation policy validation,
/// per-retry pre-derivation durable reservation, and mandatory stored-`Q` `self_verify`.
/// Zero fault-injection or test-seam branches are compiled into production signing (`Finding #15`).
fn EcdsaCustodySigner::sign_digest_internal_with_seam(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  zero_policy : ZeroComponentPolicy,
  is_prehashed? : Bool = false,
  prehashed_cap? : PrehashedSignCap? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  // 0. Ambiguous-commit fence gate (`07-05`): never sign or mutate while fenced.
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  // 1. Compile-time + runtime target posture gate: signing allowed on Native ONLY (`D1-F3`, `ECDSA-015`)
  if !compile_time_signing_allowed() ||
    !target_ecdsa_capability(self.target).sign_supported {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }

  // 2. Mandatory durable sink gate (`SOL-02`, `CAG-13/14`): volatile `sink: None` ALWAYS fails closed!
  if self.sink is None {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }

  // 3. Mandatory strict guarded secret vault + mlocked workspace gate (`SOL-03`, `V032-H-017`)
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if vault.sign_attempt_rfc6979_ct is None {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }

  // 4. Validate profile, handle, curve, and zero-component policy STRICTLY BEFORE reserving any nonce (`D1-F7`, `D1-F11`, `A6`, `B1`)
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
      } else {
        @proof_kernels.rfc6979_clamp_max_retries(n, MAX_RFC6979_RETRIES)
      }
  }
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.curve != profile_curve {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }

  if is_prehashed {
    self.emit_trace_step(@vocab.SignStep::AuthorizePrehashed)
    self.emit_trace_step(@vocab.SignStep::BindPrehashedDigest)
  } else {
    self.emit_trace_step(@vocab.SignStep::Authorize)
    self.emit_trace_step(@vocab.SignStep::BindTranscript)
  }

  let intent_digest = @codec.sha256_digest(digest.to_bytes())
  let verify_digest = clone_digest32(digest)

  // 5. Per-retry pre-derivation reservation loop (`SOL-02`, `SOL-03`, `A6`, `B1`, `D9`):
  //    Unified proved inclusive retry fence (`0 <= retry_idx <= max_retries`).
  //    Each retry_idx is checked, journaled `Pending`, and flushed to durable sink BEFORE
  //    calling `vault.derive_k_rfc6979`, threading single-shot `ReservedStage -> SignedUnverifiedStage
  //    -> VerifiedStage -> RecordedStage -> EcdsaSignedOutput`!
  let mut retry_idx = 0
  while @proof_kernels.rfc6979_retry_allowed(retry_idx, max_retries) {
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
    match prehashed_cap {
      Some(cap) => cap.consumed.val = true
      None => ()
    }
    self.emit_trace_step(@vocab.SignStep::Reserve)
    let reserved_stage = ReservedStage::mint(
      handle.key_id,
      rec.curve,
      profile_id,
      req_id,
      rkey_str,
      nonce_hex,
    )

    match rec.stored_public_key {
      Secp256k1(stored_q) => {
        let signed = match
          sign_guarded_secp256k1_attempt(
            vault,
            rec.vault_handle,
            rkey_str,
            digest,
            low_s_policy,
            retry_idx,
            on_step=self.trace_sink,
          ) {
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
              Rfc6979Retry(_) => {
                self.emit_trace_step(@vocab.SignStep::AdvanceRetry)
                retry_idx = retry_idx + 1
                continue
              }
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
        let signed_stage = match
          reserved_stage.advance_to_signed(
            signed.r().to_be_bytes(),
            signed.s().to_be_bytes(),
            signed.retry_idx_used(),
            signed.was_high_s(),
            signed.low_s_policy(),
          ) {
          Ok(st) => st
          Err(e) => return Err(e)
        }

        match
          verify_core_secp256k1(
            stored_q,
            verify_digest,
            signed.r().to_fn(),
            signed.s().to_fn(),
            low_s_policy,
          ) {
          Valid => ()
          Invalid(_) => {
            self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
            return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        }
        self.emit_trace_step(@vocab.SignStep::SelfVerify)
        let verified_stage = match signed_stage.advance_to_verified() {
          Ok(st) => st
          Err(e) => return Err(e)
        }

        return self.finalize_signed_release(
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
          verified_stage=Some(verified_stage),
        )
      }
      P256(stored_q) => {
        let signed = match
          sign_guarded_p256_attempt(
            vault,
            rec.vault_handle,
            rkey_str,
            digest,
            low_s_policy,
            retry_idx,
            on_step=self.trace_sink,
          ) {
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
              Rfc6979Retry(_) => {
                self.emit_trace_step(@vocab.SignStep::AdvanceRetry)
                retry_idx = retry_idx + 1
                continue
              }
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
        let signed_stage = match
          reserved_stage.advance_to_signed(
            signed.r().to_be_bytes(),
            signed.s().to_be_bytes(),
            signed.retry_idx_used(),
            signed.was_high_s(),
            signed.low_s_policy(),
          ) {
          Ok(st) => st
          Err(e) => return Err(e)
        }

        match
          verify_core_p256(
            stored_q,
            verify_digest,
            signed.r().to_fn(),
            signed.s().to_fn(),
            low_s_policy,
          ) {
          Valid => ()
          Invalid(_) => {
            self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
            return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
          }
        }
        self.emit_trace_step(@vocab.SignStep::SelfVerify)
        let verified_stage = match signed_stage.advance_to_verified() {
          Ok(st) => st
          Err(e) => return Err(e)
        }

        return self.finalize_signed_release(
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
          verified_stage=Some(verified_stage),
        )
      }
    }
  }
  if @proof_kernels.rfc6979_retry_exhausted(retry_idx, max_retries) {
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  } else {
    Err(@crypto_types.ProtocolErrorCode::SizeLimitExceeded)
  }
}

///|
/// Internal production core signing with reservation and mandatory stored-`Q` `self_verify`.
fn EcdsaCustodySigner::sign_digest_internal(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  zero_policy : ZeroComponentPolicy,
  is_prehashed? : Bool = false,
  prehashed_cap? : PrehashedSignCap? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.sign_digest_internal_with_seam(
    handle,
    profile_id,
    digest,
    zero_policy,
    is_prehashed~,
    prehashed_cap~,
  )
}

///|
/// Typed transcript signing entrypoint accepting `EcdsaProfile` directly (`Bone 3`).
pub fn EcdsaCustodySigner::sign_transcript_typed(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile : EcdsaProfile,
  transcript : @codec.Transcript,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.sign_transcript(handle, profile.profile_id(), transcript, zero_policy~)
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
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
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
  self.sign_digest_internal(handle, profile_id, digest, zp)
}

///|
/// Typed prehashed signing entrypoint accepting `EcdsaProfile` directly (`Bone 3`).
pub fn EcdsaCustodySigner::sign_prehashed_typed(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  profile : EcdsaProfile,
  digest : @crypto_types.Digest32,
  cap : PrehashedSignCap,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.sign_prehashed(handle, profile.profile_id(), digest, cap, zero_policy~)
}

///|
/// Sign a raw prehashed 32-byte digest — strictly gated by an explicit custody-minted,
/// physically-bound one-use `PrehashedSignCap` (`CR-02`, `CR-07`, `D1-F1`, `MED-01`, `D9`),
/// mandatory durable sink (`SOL-02`), and strict `GuardedSecretVault` (`SOL-03`).
/// Consumes `cap` once; reusing the same capability fails closed with `ForbiddenCapability`.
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
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if cap.consumed.val {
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
  self.sign_digest_internal(
    handle,
    profile_id,
    digest,
    zp,
    is_prehashed=true,
    prehashed_cap=Some(cap),
  )
}

///|
/// Verify-only volatile handle exposing ZERO `sign_*` methods at compile time (`D9`).
/// Attempting to invoke `sign_transcript` or `sign_prehashed` on a `VolatileVerifierSigner`
/// is a compile-time error rather than a runtime `ForbiddenCapability`.
pub struct VolatileVerifierSigner {
  priv target : @crypto_types.TargetArch
}

///|
pub fn VolatileVerifierSigner::new(
  target? : @crypto_types.TargetArch = compile_time_target_arch(),
) -> VolatileVerifierSigner {
  { target, }
}

///|
pub fn VolatileVerifierSigner::target(
  self : VolatileVerifierSigner,
) -> @crypto_types.TargetArch {
  self.target
}

///|
pub fn VolatileVerifierSigner::capability(
  self : VolatileVerifierSigner,
) -> EcdsaTargetCapability {
  {
    target: self.target,
    verify_supported: true,
    sign_supported: false,
    native_zeroization_status: target_ecdsa_capability(self.target).native_zeroization_status,
  }
}

///|
pub fn VolatileVerifierSigner::verify_core_secp256k1(
  _self : VolatileVerifierSigner,
  pubkey : @curve.AffinePointSecp256k1,
  digest : @crypto_types.Digest32,
  r : @field.FnSecp256k1,
  s : @field.FnSecp256k1,
  low_s_policy : LowSPolicy,
) -> EcdsaVerifyOutcome {
  verify_core_secp256k1(pubkey, digest, r, s, low_s_policy)
}

///|
pub fn VolatileVerifierSigner::verify_core_p256(
  _self : VolatileVerifierSigner,
  pubkey : @curve.AffinePointP256,
  digest : @crypto_types.Digest32,
  r : @field.FnP256,
  s : @field.FnP256,
  low_s_policy : LowSPolicy,
) -> EcdsaVerifyOutcome {
  verify_core_p256(pubkey, digest, r, s, low_s_policy)
}

///|
pub fn VolatileVerifierSigner::verify_profile(
  _self : VolatileVerifierSigner,
  profile_id : String,
  pubkey_bytes : Bytes,
  digest_32 : Bytes,
  sig_bytes : Bytes,
) -> ProfileVerifyResult {
  verify_profile(profile_id, pubkey_bytes, digest_32, sig_bytes)
}

///|
pub fn VolatileVerifierSigner::verify_cip49(
  _self : VolatileVerifierSigner,
  pubkey_33 : Bytes,
  digest_32 : Bytes,
  sig_64 : Bytes,
) -> Cip49TypedOutcome {
  verify_secp256k1_cip49_typed(pubkey_33, digest_32, sig_64)
}

///|
pub fn VolatileVerifierSigner::verify_schnorr(
  _self : VolatileVerifierSigner,
  pubkey_32 : Bytes,
  msg : Bytes,
  sig_64 : Bytes,
) -> SchnorrVerifyOutcome {
  verify_schnorr_secp256k1(pubkey_32, msg, sig_64)
}

///|
pub fn VolatileVerifierSigner::ecrecover_ethereum(
  _self : VolatileVerifierSigner,
  digest_32 : Bytes,
  r_32 : Bytes,
  s_32 : Bytes,
  v : Int,
  low_s_policy : LowSPolicy,
) -> Result[@curve.AffinePointSecp256k1, @crypto_types.ProtocolErrorCode] {
  ecrecover_ethereum(digest_32, r_32, s_32, v, low_s_policy)
}

///|
/// Reserve a durable one-use BIP-340 Schnorr signing attempt slot in `CustodyJournal` +
/// mandatory durable sink STRICTLY BEFORE nonce derivation (`V032-H-015`).
fn EcdsaCustodySigner::reserve_schnorr_before_derivation(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  rec : StoredKeyRecord,
  msg : Bytes,
  aux_rand_32 : Bytes,
  intent_digest : @crypto_types.Digest32,
) -> Result[(String, String, String), @crypto_types.ProtocolErrorCode] {
  let msg_hash_hex = @codec.bytes_to_hex(@codec.sha256_digest(msg).to_bytes())
  let aux_hash_hex = @codec.bytes_to_hex(
    @codec.sha256_digest(aux_rand_32).to_bytes(),
  )
  let rkey_str = "selune.schnorr.bip340.nonce.v1|" +
    rec.physical_key_hex +
    "|" +
    rec.key_epoch.to_string() +
    "|" +
    msg_hash_hex +
    "|" +
    aux_hash_hex
  let nonce_hex = reservation_nonce_hex(rkey_str)
  let nonce_ident : @crypto_types.NonceIdentity = {
    key_id: rec.physical_key_hex,
    key_epoch: rec.key_epoch,
    nonce_hex,
  }
  match self.reservations.get(nonce_hex) {
    Some(Unresolved(_)) =>
      return Err(@crypto_types.ProtocolErrorCode::UnresolvedProviderOutcome)
    Some(Pending) =>
      return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    Some(Resolved(_)) =>
      return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
    None => ()
  }
  let reserved_durably = try {
    self.journal.is_nonce_reserved(rec.physical_key_hex, nonce_ident)
  } catch {
    e => return Err(e.error_code())
  }
  if reserved_durably {
    return Err(@crypto_types.ProtocolErrorCode::NonceAlreadyReserved)
  }

  let req_id = "schnorr-req-" + self.next_req_seq.to_string()
  self.next_req_seq = self.next_req_seq + 1L
  let req_ident : @crypto_types.RequestIdentity = {
    request_id: req_id,
    intent_digest,
    key_id: handle.key_id,
    key_epoch: rec.key_epoch,
  }
  let saved = self.journal.clone_snapshot()
  try {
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
      let became_fenced = self.handle_flush_failure(
        saved, "schnorr_reserve_pending",
      )
      self.req_id_by_nonce.set(nonce_hex, req_id)
      if !became_fenced {
        self.failed_pending_requests.set(nonce_hex, {
          req_ident,
          nonce_ident,
          physical_key_hex: rec.physical_key_hex,
          key_epoch: rec.key_epoch,
          reason: "journal-pending-flush-failed",
        })
      }
      self.reservations.set(
        nonce_hex,
        Unresolved("journal-pending-flush-failed"),
      )
      return Err(e)
    }
  }
  self.req_id_by_nonce.set(nonce_hex, req_id)
  self.reservations.set(nonce_hex, Pending)
  Ok((req_id, rkey_str, nonce_hex))
}

///|
/// Qualified guarded BIP-340 Schnorr custody signing entry point (`V032-H-015`).
/// Enforces:
/// - compile-time + runtime native-only posture,
/// - mandatory durable sink and unfenced signer state,
/// - strict `GuardedSecretVault` policy flags (`0x1EU`), mlocked key slot + mlocked nonce slot,
/// - explicit `SchnorrAuxRandPolicy` validation BEFORE reserving any nonce,
/// - durable one-use reservation committed BEFORE nonce derivation,
/// - mandatory stored-`P` BIP-340 self-verification BEFORE release (fencing on mismatch),
/// - durable `Resolved` journal flush BEFORE releasing `SchnorrSignedOutput` (fencing on ambiguous commit),
/// - fail-closed wipe propagation on nonce-slot release failure.
pub fn EcdsaCustodySigner::sign_schnorr_bip340(
  self : EcdsaCustodySigner,
  handle : EcdsaKeyHandle,
  msg : Bytes,
  aux_policy? : SchnorrAuxRandPolicy = DeterministicZero,
) -> Result[SchnorrSignedOutput, @crypto_types.ProtocolErrorCode] {
  match self.check_not_fenced() {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !compile_time_signing_allowed() ||
    !target_ecdsa_capability(self.target).sign_supported {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  if self.sink is None {
    return Err(@crypto_types.ProtocolErrorCode::ForbiddenCapability)
  }
  let vault = match self.require_strict_vault() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let aux_rand_32 = match schnorr_resolve_aux_rand_policy(aux_policy) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let rec = match self.resolve_active_key(handle) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if rec.curve != @vocab.EcdsaCurve::Secp256k1 {
    return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }
  let stored_q = match rec.stored_public_key {
    Secp256k1(q) => q
    P256(_) => return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
  }

  let intent_digest = @codec.sha256_digest(
    bip340_tagged_hash(k_bip340_tag_challenge, [aux_rand_32, msg]),
  )
  let (req_id, rkey_str, nonce_hex) = match
    self.reserve_schnorr_before_derivation(
      handle, rec, msg, aux_rand_32, intent_digest,
    ) {
    Ok(v) => v
    Err(e) => return Err(e)
  }

  let stored_p_xonly = stored_q.to_xonly_bytes()
  let attempt_res = schnorr_compute_guarded_attempt(
    vault,
    rec.vault_handle,
    stored_p_xonly,
    msg,
    aux_rand_32,
  )
  let (sig_64, r_bytes, s_bytes) = match attempt_res {
    Ok(VaultSchnorrSigned(sig_64, r_bytes, s_bytes)) => (sig_64, r_bytes, s_bytes)
    Ok(VaultSchnorrWipeFailed) => {
      self.fence_unresolved_with_reason(
        handle.key_id,
        req_id,
        nonce_hex,
        "vault-wipe-schnorr-nonce-failed",
      )
      self.record_wipe_failure_fence("vault-wipe-schnorr-nonce-failed")
      return Err(@crypto_types.ProtocolErrorCode::BoundaryMismatch)
    }
    Ok(VaultSchnorrPubkeyMismatch) => {
      self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
      return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
    }
    Ok(VaultSchnorrZeroNonce) =>
      match
        self.finalize_journal_rejected(
          handle.key_id,
          req_id,
          nonce_hex,
          @crypto_types.ProtocolErrorCode::InvalidProof,
          intent_digest,
        ) {
        Ok(_) => return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
        Err(je) => return Err(je)
      }
    Err(e) =>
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

  // Mandatory stored-P BIP-340 self-verification BEFORE release (`V032-H-015`).
  match verify_schnorr_secp256k1(stored_p_xonly, msg, sig_64) {
    Valid => ()
    InvalidSignature(_) | MalformedInputError(_) => {
      self.fence_self_verify_failure(handle.key_id, req_id, nonce_hex)
      return Err(@crypto_types.ProtocolErrorCode::InvalidProof)
    }
  }

  let out_digest = @codec.sha256_digest(sig_64)
  match
    self.finalize_journal_resolved(handle.key_id, req_id, nonce_hex, out_digest) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }

  Ok(
    SchnorrSignedOutput::new(
      SCHNORR_BIP340_CUSTODY_PROFILE_ID,
      stored_p_xonly,
      sig_64,
      r_bytes,
      s_bytes,
      rkey_str,
    ),
  )
}

///|
/// Durable-only ECDSA & BIP-340 Schnorr custody signer handle (`D9`, `V032-H-015`, `V032-H-020`):
/// constructible EXCLUSIVELY with a persistent `DurableJournalSink` / POSIX `FileJournalSink` +
/// strict `GuardedSecretVault`. Exposes symmetric `P-256` and `secp256k1` custody operations.
pub struct DurableSigner {
  priv inner : EcdsaCustodySigner
}

///|
pub fn DurableSigner::new_durable(
  sink_path : String,
  journal_seed : Bytes,
  vault~ : GuardedSecretVault,
) -> Result[DurableSigner, @crypto_types.ProtocolErrorCode] {
  match EcdsaCustodySigner::new_durable(sink_path, journal_seed, vault~) {
    Ok(inner) => Ok({ inner, })
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::new_durable_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(DurableSigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  match
    EcdsaCustodySigner::new_durable_with_prehash_authority(
      sink_path,
      journal_seed,
      authority_id,
      vault~,
    ) {
    Ok((inner, auth)) => Ok(({ inner, }, auth))
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::recover_from_journal(
  sink_path : String,
  journal_seed : Bytes,
  vault~ : GuardedSecretVault,
) -> Result[DurableSigner, @crypto_types.ProtocolErrorCode] {
  match EcdsaCustodySigner::recover_from_journal(sink_path, journal_seed, vault~) {
    Ok(inner) => Ok({ inner, })
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::recover_from_journal_with_prehash_authority(
  sink_path : String,
  journal_seed : Bytes,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(DurableSigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  match
    EcdsaCustodySigner::recover_from_journal_with_prehash_authority(
      sink_path,
      journal_seed,
      authority_id,
      vault~,
    ) {
    Ok((inner, auth)) => Ok(({ inner, }, auth))
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::with_journal_sink(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  vault~ : GuardedSecretVault,
) -> Result[DurableSigner, @crypto_types.ProtocolErrorCode] {
  match EcdsaCustodySigner::with_journal_sink(target, journal_seed, sink, vault~) {
    Ok(inner) => Ok({ inner, })
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::with_journal_sink_and_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(DurableSigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  match
    EcdsaCustodySigner::with_journal_sink_and_prehash_authority(
      target,
      journal_seed,
      sink,
      authority_id,
      vault~,
    ) {
    Ok((inner, auth)) => Ok(({ inner, }, auth))
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::recover_from_sink(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  vault~ : GuardedSecretVault,
) -> Result[DurableSigner, @crypto_types.ProtocolErrorCode] {
  match EcdsaCustodySigner::recover_from_sink(target, journal_seed, sink, vault~) {
    Ok(inner) => Ok({ inner, })
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::recover_from_sink_with_prehash_authority(
  target : @crypto_types.TargetArch,
  journal_seed : Bytes,
  sink : &@custody.DurableJournalSink,
  authority_id : String,
  vault~ : GuardedSecretVault,
) -> Result[(DurableSigner, PrehashAuthority), @crypto_types.ProtocolErrorCode] {
  match
    EcdsaCustodySigner::recover_from_sink_with_prehash_authority(
      target,
      journal_seed,
      sink,
      authority_id,
      vault~,
    ) {
    Ok((inner, auth)) => Ok(({ inner, }, auth))
    Err(e) => Err(e)
  }
}

///|
pub fn DurableSigner::as_custody_signer(
  self : DurableSigner,
) -> EcdsaCustodySigner {
  self.inner
}

///|
pub fn DurableSigner::import_secp256k1_key(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_secp256k1_key(key_id, physical_key_id, key_epoch, secret_bytes)
}

///|
pub fn DurableSigner::import_secp256k1_key_wipeable(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_secp256k1_key_wipeable(
    key_id, physical_key_id, key_epoch, secret_bytes,
  )
}

///|
pub fn DurableSigner::import_secp256k1_key_with_policy(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_secp256k1_key_with_policy(
    key_id, physical_key_id, key_epoch, secret_bytes, policy,
  )
}

///|
pub fn DurableSigner::import_secp256k1_key_wipeable_with_policy(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_secp256k1_key_wipeable_with_policy(
    key_id, physical_key_id, key_epoch, secret_bytes, policy,
  )
}

///|
pub fn DurableSigner::import_secp256k1_vault_handle(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleSecp256k1,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_secp256k1_vault_handle(
    key_id, physical_key_id, key_epoch, vault_handle, policy,
  )
}

///|
pub fn DurableSigner::import_p256_key(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_p256_key(key_id, physical_key_id, key_epoch, secret_bytes)
}

///|
pub fn DurableSigner::import_p256_key_wipeable(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_p256_key_wipeable(
    key_id, physical_key_id, key_epoch, secret_bytes,
  )
}

///|
pub fn DurableSigner::import_p256_key_with_policy(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_p256_key_with_policy(
    key_id, physical_key_id, key_epoch, secret_bytes, policy,
  )
}

///|
pub fn DurableSigner::import_p256_key_wipeable_with_policy(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_p256_key_wipeable_with_policy(
    key_id, physical_key_id, key_epoch, secret_bytes, policy,
  )
}

///|
pub fn DurableSigner::import_p256_vault_handle(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleP256,
  policy : EcdsaKeyImportPolicy,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.import_p256_vault_handle(
    key_id, physical_key_id, key_epoch, vault_handle, policy,
  )
}

///|
pub fn DurableSigner::reload_recovered_secp256k1_key(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.reload_recovered_secp256k1_key(
    key_id, physical_key_id, key_epoch, secret_bytes, policy~,
  )
}

///|
pub fn DurableSigner::reload_recovered_secp256k1_key_wipeable(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.reload_recovered_secp256k1_key_wipeable(
    key_id, physical_key_id, key_epoch, secret_bytes, policy~,
  )
}

///|
pub fn DurableSigner::reload_recovered_secp256k1_vault_handle(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleSecp256k1,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.reload_recovered_secp256k1_vault_handle(
    key_id, physical_key_id, key_epoch, vault_handle, policy~,
  )
}

///|
pub fn DurableSigner::reload_recovered_p256_key(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : Bytes,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.reload_recovered_p256_key(
    key_id, physical_key_id, key_epoch, secret_bytes, policy~,
  )
}

///|
pub fn DurableSigner::reload_recovered_p256_key_wipeable(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  secret_bytes : FixedArray[Byte],
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.reload_recovered_p256_key_wipeable(
    key_id, physical_key_id, key_epoch, secret_bytes, policy~,
  )
}

///|
pub fn DurableSigner::reload_recovered_p256_vault_handle(
  self : DurableSigner,
  key_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  vault_handle : VaultHandleP256,
  policy? : EcdsaKeyImportPolicy = EcdsaKeyImportPolicy::standard(),
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.reload_recovered_p256_vault_handle(
    key_id, physical_key_id, key_epoch, vault_handle, policy~,
  )
}

///|
pub fn DurableSigner::stored_public_key(
  self : DurableSigner,
  handle : EcdsaKeyHandle,
) -> Result[EcdsaStoredPublicKey, @crypto_types.ProtocolErrorCode] {
  self.inner.stored_public_key(handle)
}

///|
pub fn DurableSigner::register_alias(
  self : DurableSigner,
  alias_key_id : String,
  existing : EcdsaKeyHandle,
) -> Result[EcdsaKeyHandle, @crypto_types.ProtocolErrorCode] {
  self.inner.register_alias(alias_key_id, existing)
}

///|
pub fn DurableSigner::is_fenced(self : DurableSigner) -> Bool {
  self.inner.is_fenced()
}

///|
pub fn DurableSigner::is_fenced_wipe_failure(self : DurableSigner) -> Bool {
  self.inner.is_fenced_wipe_failure()
}

///|
pub fn DurableSigner::wipe_failure_fence_reason(
  self : DurableSigner,
) -> String? {
  self.inner.wipe_failure_fence_reason()
}

///|
pub fn DurableSigner::fenced_reason(self : DurableSigner) -> String? {
  self.inner.fenced_reason()
}

///|
pub fn DurableSigner::reservation_state(
  self : DurableSigner,
  reservation_key : String,
) -> EcdsaReservationState? {
  self.inner.reservation_state(reservation_key)
}

///|
pub fn DurableSigner::lookup_reservation_record(
  self : DurableSigner,
  reservation_key : String,
) -> @custody.JournalRecord? {
  self.inner.lookup_reservation_record(reservation_key)
}

///|
pub fn DurableSigner::journal_entry_count(self : DurableSigner) -> Int {
  self.inner.journal_entry_count()
}

///|
pub fn DurableSigner::compact_journal(
  self : DurableSigner,
) -> Result[@custody.CompactionSummary, @crypto_types.ProtocolErrorCode] {
  self.inner.compact_journal()
}

///|
pub fn DurableSigner::issue_reconciliation_credential(
  self : DurableSigner,
  operator_id : String,
) -> Result[@custody.ReconciliationCredential, @crypto_types.ProtocolErrorCode] {
  self.inner.issue_reconciliation_credential(operator_id)
}

///|
pub fn DurableSigner::record_holder_transfer(
  self : DurableSigner,
  transfer_epoch : Int64,
) -> Result[@custody.HolderTransferRecord, @crypto_types.ProtocolErrorCode] {
  self.inner.record_holder_transfer(transfer_epoch)
}

///|
pub fn DurableSigner::reconcile_unresolved(
  self : DurableSigner,
  reservation_key : String,
  decision : @custody.ReconciliationDecision,
  authority : @custody.ReconciliationAuthority,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  self.inner.reconcile_unresolved(reservation_key, decision, authority)
}

///|
pub fn DurableSigner::authorize_prehashed_cap(
  self : DurableSigner,
  authority : PrehashAuthority,
  handle : EcdsaKeyHandle,
  reason : String,
) -> Result[PrehashedSignCap, @crypto_types.ProtocolErrorCode] {
  self.inner.authorize_prehashed_cap(authority, handle, reason)
}

///|
pub fn DurableSigner::sign_transcript(
  self : DurableSigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  transcript : @codec.Transcript,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.inner.sign_transcript(handle, profile_id, transcript, zero_policy~)
}

///|
pub fn DurableSigner::sign_transcript_typed(
  self : DurableSigner,
  handle : EcdsaKeyHandle,
  profile : EcdsaProfile,
  transcript : @codec.Transcript,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.inner.sign_transcript_typed(handle, profile, transcript, zero_policy~)
}

///|
pub fn DurableSigner::sign_prehashed(
  self : DurableSigner,
  handle : EcdsaKeyHandle,
  profile_id : String,
  digest : @crypto_types.Digest32,
  cap : PrehashedSignCap,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.inner.sign_prehashed(handle, profile_id, digest, cap, zero_policy~)
}

///|
pub fn DurableSigner::sign_prehashed_typed(
  self : DurableSigner,
  handle : EcdsaKeyHandle,
  profile : EcdsaProfile,
  digest : @crypto_types.Digest32,
  cap : PrehashedSignCap,
  zero_policy? : ZeroComponentPolicy? = None,
) -> Result[EcdsaSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.inner.sign_prehashed_typed(handle, profile, digest, cap, zero_policy~)
}

///|
pub fn DurableSigner::sign_schnorr_bip340(
  self : DurableSigner,
  handle : EcdsaKeyHandle,
  msg : Bytes,
  aux_policy? : SchnorrAuxRandPolicy = DeterministicZero,
) -> Result[SchnorrSignedOutput, @crypto_types.ProtocolErrorCode] {
  self.inner.sign_schnorr_bip340(handle, msg, aux_policy~)
}

///|
pub fn DurableSigner::revoke_key(
  self : DurableSigner,
  handle : EcdsaKeyHandle,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  self.inner.revoke_key(handle)
}

///|
pub fn DurableSigner::close(
  self : DurableSigner,
) -> Result[Unit, @crypto_types.ProtocolErrorCode] {
  self.inner.close()
}
