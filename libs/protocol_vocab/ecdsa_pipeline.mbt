///|
/// ECDSA custody-confined signing pipeline (`ECDSA-015`..`ECDSA-019`, `FM-Q3`,
/// `CRYPTO-Q3`, `CRYPTO-Q4`), checked sequential composition (`ALG-001`..`ALG-003`),
/// revision-bound EARS & typed executable Quint projections (`ALG-004`..`ALG-005`),
/// and rooted trace conformance (`ALG-008`).

///|
/// Supported ECDSA curves for single-curve custody key binding (`CRYPTO-Q3`).
#derive(Eq, Debug)
pub(all) enum EcdsaCurve {
  Secp256k1
  P256
}

///|
pub fn EcdsaCurve::curve_id(self : EcdsaCurve) -> String {
  match self {
    Secp256k1 => "secp256k1"
    P256 => "p256"
  }
}

///|
pub fn EcdsaCurve::domain_tag(self : EcdsaCurve) -> String {
  "ecdsa." + self.curve_id()
}

///|
pub fn EcdsaCurve::key_use_wire(self : EcdsaCurve) -> WireKind {
  Authority("KeyUse:" + self.curve_id())
}

///|
pub fn EcdsaCurve::key_use_authority_id(self : EcdsaCurve) -> String {
  "key-use:" + self.curve_id()
}

///|
pub fn EcdsaCurve::prehashed_cap_wire(self : EcdsaCurve) -> WireKind {
  Authority("PrehashedSignCap:" + self.curve_id())
}

///|
pub fn EcdsaCurve::prehashed_cap_authority_id(self : EcdsaCurve) -> String {
  "prehashed-cap:" + self.curve_id()
}

///|
/// Canonical ECDSA wire profile identifier matching `libs/crypto_ecdsa/verify.mbt`'s
/// `EcdsaProfile::profile_id` namespace (`B3` / `06 F1`).
pub fn EcdsaCurve::default_profile_id(self : EcdsaCurve) -> String {
  match self {
    Secp256k1 => "Secp256k1Cip49"
    P256 => "P256FipsCustody"
  }
}

///|
/// All canonical `EcdsaProfile` wire identifiers bound to `self` in
/// `libs/crypto_ecdsa/verify.mbt`.
pub fn EcdsaCurve::canonical_profile_ids(self : EcdsaCurve) -> Array[String] {
  match self {
    Secp256k1 =>
      [
        "Secp256k1Cip49", "Secp256k1BitcoinDer", "Secp256k1Der", "Secp256k1P1363",
        "Rfc6979RawTeachingSecp256k1",
      ]
    P256 =>
      [
        "P256FipsCustody", "P256Der", "P256P1363", "Rfc6979RawTeachingP256",
      ]
  }
}

///|
/// Whether `profile_id` is one of `self`'s canonical `EcdsaProfile` wire IDs.
pub fn EcdsaCurve::is_canonical_profile_id(
  self : EcdsaCurve,
  profile_id : String,
) -> Bool {
  self.canonical_profile_ids().contains(profile_id)
}

///|
/// Whether `profile_id` is a canonical production custody-signing profile for `self`
/// (excluding verify-only teaching profiles `Rfc6979RawTeaching*`).
pub fn EcdsaCurve::is_custody_signing_profile_id(
  self : EcdsaCurve,
  profile_id : String,
) -> Bool {
  match self {
    Secp256k1 =>
      match profile_id {
        "Secp256k1Cip49"
        | "Secp256k1BitcoinDer"
        | "Secp256k1Der"
        | "Secp256k1P1363" => true
        _ => false
      }
    P256 =>
      match profile_id {
        "P256FipsCustody" | "P256Der" | "P256P1363" => true
        _ => false
      }
  }
}

///|
/// Resolve a canonical `EcdsaProfile` wire identifier back to its bound `EcdsaCurve`.
pub fn EcdsaCurve::from_profile_id(profile_id : String) -> EcdsaCurve? {
  match profile_id {
    "Secp256k1Cip49"
    | "Secp256k1BitcoinDer"
    | "Secp256k1Der"
    | "Secp256k1P1363"
    | "Rfc6979RawTeachingSecp256k1" => Some(Secp256k1)
    "P256FipsCustody" | "P256Der" | "P256P1363" | "Rfc6979RawTeachingP256" =>
      Some(P256)
    _ => None
  }
}

///|
/// Underlying frozen `@ct.CryptoSuite` hash primitive used by RFC 6979 HMAC-DRBG
/// and transcript domain separation (`ECDSA-018`). Curve separation is strictly
/// bound on `Port.domain`, `Port.wire`, `Port.context`, `Port.authority_id`,
/// and `EcdsaNonceReservationKey.curve`.
pub fn EcdsaCurve::crypto_suite(self : EcdsaCurve) -> @ct.CryptoSuite {
  match self {
    Secp256k1 => @ct.CryptoSuite::Sha256
    P256 => @ct.CryptoSuite::Sha256
  }
}

///|
/// Explicit ECDSA signing admission mode (`ECDSA-018`).
#derive(Eq, Debug)
pub(all) enum EcdsaSigningMode {
  TranscriptBound
  PrehashedCapabilityGated
}

///|
pub fn EcdsaSigningMode::label(self : EcdsaSigningMode) -> String {
  match self {
    TranscriptBound => "transcript"
    PrehashedCapabilityGated => "prehashed"
  }
}

///|
/// Durable one-use ECDSA nonce reservation key (`FM-Q3`, `CRYPTO-Q3`, `ECDSA-016`):
/// `(curve_id, profile_id, physical_key_id, key_epoch, digest_mod_n, retry_idx)`.
/// Two handle aliases resolving to one `physical_key_id` produce identical keys.
#derive(Eq, Debug)
pub(all) struct EcdsaNonceReservationKey {
  curve : EcdsaCurve
  profile_id : String
  physical_key_id : String
  key_epoch : Int64
  digest_mod_n_hex : String
  retry_idx : Int
}

///|
pub fn EcdsaNonceReservationKey::canonical_string(
  self : EcdsaNonceReservationKey,
) -> String {
  let enc = CanonicalEncoder::new("ecdsa-nonce-reservation-key")
  enc.field("curve_id", self.curve.curve_id())
  enc.field("profile_id", self.profile_id)
  enc.field("physical_key_id", self.physical_key_id)
  enc.int64_field("key_epoch", self.key_epoch)
  enc.field("digest_mod_n", canonicalize_hex_lower(self.digest_mod_n_hex))
  enc.int_field("retry_idx", self.retry_idx)
  enc.to_string()
}

///|
/// Project the 6-tuple reservation key onto a collision-free frozen `@ct.NonceIdentity`
/// suitable for `PhysicalResource::NonceRes` and `EffectProvider` alias exclusion (`ALG-003`).
pub fn EcdsaNonceReservationKey::to_nonce_identity(
  self : EcdsaNonceReservationKey,
) -> @ct.NonceIdentity {
  {
    key_id: self.curve.curve_id() +
    ":" +
    self.profile_id +
    ":" +
    self.physical_key_id,
    key_epoch: self.key_epoch,
    nonce_hex: sha256_utf8_hex(self.canonical_string()),
  }
}

///|
pub fn EcdsaNonceReservationKey::to_physical_resource(
  self : EcdsaNonceReservationKey,
) -> PhysicalResource {
  NonceRes(self.to_nonce_identity())
}

///|
pub fn EcdsaNonceReservationKey::next_retry(
  self : EcdsaNonceReservationKey,
) -> EcdsaNonceReservationKey {
  { ..self, retry_idx: self.retry_idx + 1 }
}

///|
/// Full typed boundary port bundle for one single-curve ECDSA custody profile.
#derive(Eq, Debug)
pub(all) struct EcdsaSigningPorts {
  curve : EcdsaCurve
  profile_id : String
  context : String
  key_use : Port
  prehashed_cap : Port
  raw_transcript : Port
  authorized_transcript : Port
  raw_prehashed_digest : Port
  authorized_prehashed_digest : Port
  digest_mod_n : Port
  nonce_reservation : Port
  ephemeral_k : Port
  candidate_sig : Port
  verified_sig : Port
  pending_record : Port
  record_receipt : Port
  released_sig : Port
}

///|
fn resolve_ecdsa_profile_id(curve : EcdsaCurve, profile_id : String) -> String {
  if profile_id == "" {
    curve.default_profile_id()
  } else {
    profile_id
  }
}

///|
/// Construct the exact curve-bound boundary ports for an ECDSA signing pipeline.
/// All signing authority, nonce, ephemeral scalar, and journal-receipt ports are `OneUse`
/// and bound to `curve` + `profile_id` + native custody context (`ECDSA-015`..`ECDSA-019`).
pub fn ecdsa_signing_ports(
  curve : EcdsaCurve,
  profile_id? : String = "",
) -> EcdsaSigningPorts {
  let pid = resolve_ecdsa_profile_id(curve, profile_id)
  let cid = curve.curve_id()
  let domain = curve.domain_tag()
  let suite = curve.crypto_suite()
  let context = "native.custody." + cid + "." + pid
  {
    curve,
    profile_id: pid,
    context,
    key_use: {
      wire: curve.key_use_wire(),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: OneUse,
      authority_id: Some(curve.key_use_authority_id()),
    },
    prehashed_cap: {
      wire: curve.prehashed_cap_wire(),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: OneUse,
      authority_id: Some(curve.prehashed_cap_authority_id()),
    },
    raw_transcript: {
      wire: Transcript,
      suite,
      domain,
      role: "caller",
      context,
      use_policy: Discardable,
      authority_id: None,
    },
    authorized_transcript: {
      wire: Transcript,
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: Discardable,
      authority_id: None,
    },
    raw_prehashed_digest: {
      wire: Opaque("PrehashedDigest32:" + cid),
      suite,
      domain,
      role: "caller",
      context,
      use_policy: Discardable,
      authority_id: None,
    },
    authorized_prehashed_digest: {
      wire: Opaque("PrehashedDigest32:" + cid),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: Discardable,
      authority_id: None,
    },
    digest_mod_n: {
      wire: Opaque("DigestModN:" + cid),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: Discardable,
      authority_id: None,
    },
    nonce_reservation: {
      wire: Nonce,
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: OneUse,
      authority_id: Some("ecdsa-nonce:" + cid),
    },
    ephemeral_k: {
      wire: Opaque("EphemeralK:" + cid),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: OneUse,
      authority_id: Some("ephemeral-k:" + cid),
    },
    candidate_sig: {
      wire: Opaque("CandidateSig:" + cid),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: Discardable,
      authority_id: None,
    },
    verified_sig: {
      wire: Opaque("VerifiedSig:" + cid),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: Discardable,
      authority_id: None,
    },
    pending_record: {
      wire: Authority("PendingRecord:" + cid),
      suite,
      domain,
      role: "custody_native",
      context,
      use_policy: OneUse,
      authority_id: Some("pending-record:" + cid),
    },
    record_receipt: {
      wire: Receipt,
      suite,
      domain,
      role: "journal_native",
      context,
      use_policy: OneUse,
      authority_id: Some("recorded-receipt:" + cid),
    },
    released_sig: {
      wire: Signature,
      suite,
      domain,
      role: "caller",
      context,
      use_policy: Copyable,
      authority_id: None,
    },
  }
}

///|
/// Register the ECDSA signing primitives for `curve` and build the checked `ProtocolProfile`.
/// When `allow_prehashed` is `false` (default), `authorize_prehashed` and `bind_prehashed_digest`
/// are excluded from `profile.allowed_primitives` so prehashed signing fails closed (`ECDSA-018`).
pub fn build_ecdsa_signing_profile(
  curve : EcdsaCurve,
  profile_id? : String = "",
  profile_revision? : String = "ecdsa-prof-v0.3.0-1",
  registry_revision? : String = "ecdsa-reg-v0.3.0-1",
  allow_prehashed? : Bool = false,
) -> (ProtocolProfile, PrimitiveRegistry) raise VocabError {
  let pid = resolve_ecdsa_profile_id(curve, profile_id)
  let p = ecdsa_signing_ports(curve, profile_id=pid)
  let reg = PrimitiveRegistry::new(registry_revision)

  // Step 1 (ordinary): authorize native opaque key handle bound to one curve (`ECDSA-015`)
  reg.register({
    id: "authorize",
    clause_id: "ECDSA-015",
    kind: Operation,
    inputs: [p.key_use, p.raw_transcript],
    outputs: [p.key_use, p.authorized_transcript],
    effect_slots: [],
  })

  // Step 2 (ordinary): hash domain-separated transcript to digest mod n (`ECDSA-018`)
  reg.register({
    id: "bind_transcript",
    clause_id: "ECDSA-018",
    kind: Operation,
    inputs: [p.key_use, p.authorized_transcript],
    outputs: [p.key_use, p.digest_mod_n],
    effect_slots: [],
  })

  // Step 1 (prehashed): capability-gated admission requiring one-use `PrehashedSignCap` (`ECDSA-018`)
  reg.register({
    id: "authorize_prehashed",
    clause_id: "ECDSA-018",
    kind: Operation,
    inputs: [p.key_use, p.prehashed_cap, p.raw_prehashed_digest],
    outputs: [p.key_use, p.prehashed_cap, p.authorized_prehashed_digest],
    effect_slots: [],
  })

  // Step 2 (prehashed): consume one-use `PrehashedSignCap` and bind digest mod n (`ECDSA-018`)
  reg.register({
    id: "bind_prehashed_digest",
    clause_id: "ECDSA-018",
    kind: Consume,
    inputs: [p.key_use, p.prehashed_cap, p.authorized_prehashed_digest],
    outputs: [p.key_use, p.digest_mod_n],
    effect_slots: [],
  })

  // Step 3: durable one-use nonce reservation keyed by 6-tuple (`ECDSA-016`, `FM-Q3`)
  reg.register({
    id: "reserve",
    clause_id: "ECDSA-016",
    kind: Operation,
    inputs: [p.key_use, p.digest_mod_n],
    outputs: [p.key_use, p.digest_mod_n, p.nonce_reservation],
    effect_slots: [ReserveNonce],
  })

  // Step 4: RFC 6979 deterministic nonce derivation consuming nonce reservation (`ECDSA-016`)
  reg.register({
    id: "derive_k",
    clause_id: "ECDSA-016",
    kind: Consume,
    inputs: [p.key_use, p.digest_mod_n, p.nonce_reservation],
    outputs: [p.key_use, p.digest_mod_n, p.ephemeral_k],
    effect_slots: [],
  })

  // Step 5: custody-confined native sign core consuming `KeyUse` and `EphemeralK` (`ECDSA-015`)
  reg.register({
    id: "sign_core",
    clause_id: "ECDSA-015",
    kind: Consume,
    inputs: [p.key_use, p.digest_mod_n, p.ephemeral_k],
    outputs: [p.digest_mod_n, p.candidate_sig, p.pending_record],
    effect_slots: [ProviderAction("native_ecdsa_sign_core")],
  })

  // Step 6: mandatory post-sign self-verification against stored authenticated `Q` (`ECDSA-017`, `CRYPTO-Q4`)
  reg.register({
    id: "self_verify",
    clause_id: "ECDSA-017",
    kind: Operation,
    inputs: [p.digest_mod_n, p.candidate_sig, p.pending_record],
    outputs: [p.verified_sig, p.pending_record],
    effect_slots: [ReadState("stored_authenticated_q")],
  })

  // Step 7: durable completion record before release consuming `PendingRecord` (`ECDSA-016`)
  reg.register({
    id: "record",
    clause_id: "ECDSA-016",
    kind: Consume,
    inputs: [p.verified_sig, p.pending_record],
    outputs: [p.verified_sig, p.record_receipt],
    effect_slots: [WriteState("custody_journal")],
  })

  // Step 8: native-only signature release consuming `RecordReceipt` (`ECDSA-019`)
  reg.register({
    id: "release",
    clause_id: "ECDSA-019",
    kind: Consume,
    inputs: [p.verified_sig, p.record_receipt],
    outputs: [p.released_sig],
    effect_slots: [ProviderAction("native_release_signature")],
  })

  // Explicit authorized retirements for auditability and crash reconciliation (`ALG-002`)
  reg.register({
    id: "retire_key_use",
    clause_id: "ECDSA-015",
    kind: AuthorizedRetire,
    inputs: [p.key_use],
    outputs: [],
    effect_slots: [],
  })
  reg.register({
    id: "retire_pending_record",
    clause_id: "ECDSA-016",
    kind: AuthorizedRetire,
    inputs: [p.pending_record],
    outputs: [],
    effect_slots: [WriteState("custody_journal")],
  })

  let allowed : Array[String] = [
    "authorize", "bind_transcript", "reserve", "derive_k", "sign_core", "self_verify",
    "record", "release", "retire_key_use", "retire_pending_record",
  ]
  if allow_prehashed {
    allowed.push("authorize_prehashed")
    allowed.push("bind_prehashed_digest")
  }
  let profile = ProtocolProfile::new(
    pid,
    profile_revision,
    allowed,
    [],
    [
      {
        law_id: "law.ecdsa_read_stored_q_commute",
        left_kind: ReadState("stored_authenticated_q"),
        right_kind: ReadState("stored_authenticated_q"),
        allow_same_resource: true,
      },
    ],
  )
  (profile, reg)
}

///|
/// Construct the checked 8-step sequential ECDSA transcript-signing pipeline (`ECDSA-016`):
/// `authorize ; bind_transcript ; reserve ; derive_k ; sign_core ; self_verify ; record ; release`.
pub fn ecdsa_signing_protocol_term(
  nonce_alias? : String = "ecdsa_nonce_slot",
  sign_alias? : String = "native_sign_core",
  stored_q_alias? : String = "stored_public_key_q",
  journal_alias? : String = "custody_journal",
  release_alias? : String = "native_release",
) -> ProtocolTerm {
  Seq(
    Step("authorize", []),
    Seq(
      Step("bind_transcript", []),
      Seq(
        Step("reserve", [nonce_alias]),
        Seq(
          Step("derive_k", []),
          Seq(
            Step("sign_core", [sign_alias]),
            Seq(
              Step("self_verify", [stored_q_alias]),
              Seq(
                Step("record", [journal_alias]),
                Step("release", [release_alias]),
              ),
            ),
          ),
        ),
      ),
    ),
  )
}

///|
/// Construct the distinct capability-gated prehashed ECDSA signing pipeline (`ECDSA-018`):
/// `authorize_prehashed ; bind_prehashed_digest ; reserve ; derive_k ; sign_core ; self_verify ; record ; release`.
/// Requires a one-use `PrehashedSignCap` authority port and a profile with `allow_prehashed=true`.
pub fn ecdsa_prehashed_signing_protocol_term(
  nonce_alias? : String = "ecdsa_nonce_slot",
  sign_alias? : String = "native_sign_core",
  stored_q_alias? : String = "stored_public_key_q",
  journal_alias? : String = "custody_journal",
  release_alias? : String = "native_release",
) -> ProtocolTerm {
  Seq(
    Step("authorize_prehashed", []),
    Seq(
      Step("bind_prehashed_digest", []),
      Seq(
        Step("reserve", [nonce_alias]),
        Seq(
          Step("derive_k", []),
          Seq(
            Step("sign_core", [sign_alias]),
            Seq(
              Step("self_verify", [stored_q_alias]),
              Seq(
                Step("record", [journal_alias]),
                Step("release", [release_alias]),
              ),
            ),
          ),
        ),
      ),
    ),
  )
}

///|
/// Build an `EffectProvider` binding the ECDSA pipeline's physical nonce reservation key
/// and native custody slots, optionally attaching a second handle alias pointing to the
/// exact same physical nonce reservation (`FM-Q3`, `ALG-003`).
pub fn build_ecdsa_effect_provider(
  provider_id : String,
  reservation : EcdsaNonceReservationKey,
  nonce_alias? : String = "ecdsa_nonce_slot",
  secondary_alias? : String? = None,
  sign_alias? : String = "native_sign_core",
  stored_q_alias? : String = "stored_public_key_q",
  journal_alias? : String = "custody_journal",
  release_alias? : String = "native_release",
) -> EffectProvider raise VocabError {
  let phys_nonce = reservation.to_physical_resource()
  let bindings : Array[(String, PhysicalResource)] = [
    (nonce_alias, phys_nonce),
    (sign_alias, ProviderSlotRes(provider_id, "native_ecdsa_sign_core")),
    (stored_q_alias, StateKeyRes("stored_authenticated_q:" + reservation.physical_key_id)),
    (journal_alias, StateKeyRes("custody_journal:" + reservation.physical_key_id)),
    (release_alias, ProviderSlotRes(provider_id, "native_release_signature")),
  ]
  match secondary_alias {
    Some(extra) => bindings.push((extra, phys_nonce))
    None => ()
  }
  EffectProvider::new(provider_id, bindings)
}

///|
/// Build the bounded protocol session for ECDSA custody signing preserving exact
/// specification clause IDs `ECDSA-015`..`ECDSA-019` across EARS and typed Quint
/// projections (`ALG-004`, `ALG-005`).
pub fn ecdsa_signing_session(
  curve? : EcdsaCurve = Secp256k1,
  profile_id? : String = "",
  profile_revision? : String = "ecdsa-prof-v0.3.0-1",
  registry_revision? : String = "ecdsa-reg-v0.3.0-1",
  prehashed? : Bool = false,
) -> BoundedSession {
  let pid = resolve_ecdsa_profile_id(curve, profile_id)
  let mode_str = if prehashed { "prehashed" } else { "transcript" }
  let bind_event = if prehashed {
    "bind_prehashed_digest"
  } else {
    "bind_transcript"
  }
  let bind_req_text = if prehashed {
    "When admitting a prehashed 32-byte digest for ECDSA signing, custody SHALL require the typed PrehashedSignCap capability and explicit prehashed mode."
  } else {
    "When binding an ordinary ECDSA signing input, custody SHALL hash a domain-separated transcript via SHA-256 and reject raw prehashed substitution."
  }
  {
    session_id: "ecdsa-custody-" + curve.curve_id() + "-" + mode_str,
    profile_id: pid,
    profile_revision,
    registry_revision,
    roles: ["caller", "custody", "journal"],
    initial_state: "idle",
    terminal_states: ["released"],
    guards: [
      {
        guard_id: "nativeSingleCurveKeyUse",
        clause_id: "ECDSA-015",
        predicate_expr: "contextValid and not(nonceReserved) and not(nonceSpent) and phase == \"idle\"",
        description: "Native custody opaque key handle authorized for its single bound curve",
      },
      {
        guard_id: "explicitModeAndDomainGate",
        clause_id: "ECDSA-018",
        predicate_expr: "contextValid and packageBound and mode == \"" +
        mode_str +
        "\" and phase == \"authorized\"",
        description: "Explicit domain-separated transcript mode or PrehashedSignCap-gated prehashed mode",
      },
      {
        guard_id: "freshSixTupleNonce",
        clause_id: "ECDSA-016.reserve",
        predicate_expr: "not(nonceReserved) and not(nonceSpent) and not(journalHasNonce) and phase == \"transcript_bound\"",
        description: "Durable 6-tuple reservation key (curve, profile, pk, epoch, digest_mod_n, retry_idx) is unused",
      },
      {
        guard_id: "durableReservationForDerive",
        clause_id: "ECDSA-016.derive_k",
        predicate_expr: "nonceReserved and journalHasNonce and not(nonceSpent) and phase == \"reserved\"",
        description: "RFC 6979 nonce derivation executes only against an active durable reservation",
      },
      {
        guard_id: "boundCustodySignCore",
        clause_id: "ECDSA-016.sign_core",
        predicate_expr: "nonceReserved and journalHasNonce and packageBound and contextValid and phase == \"k_derived\"",
        description: "Custody-confined sign_core consumes one-use KeyUse and derived nonce",
      },
      {
        guard_id: "storedQSelfVerifyGate",
        clause_id: "ECDSA-017",
        predicate_expr: "nonceReserved and journalHasNonce and packageBound and requestBound and phase == \"signed\"",
        description: "Mandatory verify_core checks candidate signature against stored authenticated Q and independent digest copy",
      },
      {
        guard_id: "durableRecordBeforeRelease",
        clause_id: "ECDSA-016",
        predicate_expr: "nonceReserved and journalHasNonce and requestBound and not(nonceSpent) and phase == \"self_verified\"",
        description: "Journal durably records verified attempt before any signature bytes are released",
      },
      {
        guard_id: "nativeRecordedReleaseGate",
        clause_id: "ECDSA-019",
        predicate_expr: "contextValid and journalHasAccepted and nonceSpent and phase == \"recorded\"",
        description: "Native-only signature release executes only after durable journal recording",
      },
      {
        guard_id: "crashBeforeRecordBoundary",
        clause_id: "ECDSA-016.crash_unresolved",
        predicate_expr: "nonceReserved and journalHasNonce and not(journalHasAccepted) and not(nonceSpent) and phase == \"signed\"",
        description: "Crash between sign_core and record leaves reservation durably Unresolved",
      },
      {
        guard_id: "unresolvedRetainedAcrossRestart",
        clause_id: "ECDSA-016.recover_unresolved",
        predicate_expr: "nonceReserved and journalHasNonce and not(journalHasAccepted) and phase == \"unresolved\" and stepCount < 12",
        description: "Restart recovery retains unresolved reservation without auto-clearing",
      },
    ],
    transitions: [
      {
        clause_id: "ECDSA-015",
        from_state: "idle",
        to_state: "authorized",
        actor_role: "caller",
        recipient_roles: ["custody", "journal"],
        event_name: "authorize",
        guard_id: "nativeSingleCurveKeyUse",
        allowed_effects: ["authorize_opaque_handle"],
        requirement_text: "When initiating ECDSA signing, production signing SHALL execute only on native through an opaque custody handle bound to a single curve.",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-018",
        from_state: "authorized",
        to_state: "transcript_bound",
        actor_role: "caller",
        recipient_roles: ["custody", "journal"],
        event_name: bind_event,
        guard_id: "explicitModeAndDomainGate",
        allowed_effects: ["bind_digest"],
        requirement_text: bind_req_text,
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-016.reserve",
        from_state: "transcript_bound",
        to_state: "reserved",
        actor_role: "journal",
        recipient_roles: ["custody", "caller"],
        event_name: "reserve",
        guard_id: "freshSixTupleNonce",
        allowed_effects: ["reserve_nonce"],
        requirement_text: "When reserving an ECDSA signing attempt, the journal SHALL persist a one-use reservation keyed by (curve_id, profile_id, physical_key_id, key_epoch, digest_mod_n, retry_idx).",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-016.derive_k",
        from_state: "reserved",
        to_state: "k_derived",
        actor_role: "custody",
        recipient_roles: ["journal", "caller"],
        event_name: "derive_k",
        guard_id: "durableReservationForDerive",
        allowed_effects: ["derive_rfc6979_k"],
        requirement_text: "When deriving the RFC 6979 nonce k, custody SHALL bind derivation to the active durable reservation and digest.",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-016.sign_core",
        from_state: "k_derived",
        to_state: "signed",
        actor_role: "custody",
        recipient_roles: ["journal", "caller"],
        event_name: "sign_core",
        guard_id: "boundCustodySignCore",
        allowed_effects: ["native_ecdsa_sign_core"],
        requirement_text: "When computing the raw ECDSA signature, custody SHALL consume the one-use KeyUse and derived nonce inside the native boundary.",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-017",
        from_state: "signed",
        to_state: "self_verified",
        actor_role: "custody",
        recipient_roles: ["journal", "caller"],
        event_name: "self_verify",
        guard_id: "storedQSelfVerifyGate",
        allowed_effects: ["verify_against_stored_q"],
        requirement_text: "Before releasing any signature from sign_core, the signer SHALL run verify_core against the stored authenticated public key Q and independent digest copy and fail closed on error.",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-016",
        from_state: "self_verified",
        to_state: "recorded",
        actor_role: "journal",
        recipient_roles: ["custody", "caller"],
        event_name: "record",
        guard_id: "durableRecordBeforeRelease",
        allowed_effects: ["write_custody_journal"],
        requirement_text: "When completing a self-verified ECDSA signature, the journal SHALL durably record the attempt before releasing any signature bytes.",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-019",
        from_state: "recorded",
        to_state: "released",
        actor_role: "custody",
        recipient_roles: ["caller", "journal"],
        event_name: "release",
        guard_id: "nativeRecordedReleaseGate",
        allowed_effects: ["native_release_signature"],
        requirement_text: "When releasing an ECDSA signature, signing SHALL execute on native only after durable journal recording while non-native targets remain unsupported.",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-016.crash_unresolved",
        from_state: "signed",
        to_state: "unresolved",
        actor_role: "journal",
        recipient_roles: ["custody", "caller"],
        event_name: "crash_after_sign",
        guard_id: "crashBeforeRecordBoundary",
        allowed_effects: ["mark_unresolved"],
        requirement_text: "If a crash occurs after sign_core dispatch and before durable record, the reservation SHALL transition to Unresolved.",
        crosses_boundary: true,
      },
      {
        clause_id: "ECDSA-016.recover_unresolved",
        from_state: "unresolved",
        to_state: "unresolved",
        actor_role: "journal",
        recipient_roles: ["custody", "caller"],
        event_name: "recover_unresolved",
        guard_id: "unresolvedRetainedAcrossRestart",
        allowed_effects: ["retain_unresolved_journal"],
        requirement_text: "When recovering after restart, custody SHALL retain every Unresolved reservation without auto-clearing it.",
        crosses_boundary: true,
      },
    ],
    max_steps: 12,
  }
}

///|
/// Build a checked `ProtocolProfile`, `PrimitiveRegistry`, `CheckedProtocol`, and
/// `ProjectionContext` for `ecdsa_signing_session(...)` so EARS and Quint artifacts
/// cryptographically bind the checked 8-step ECDSA term, profile digest, and registry digest.
pub fn ecdsa_signing_projection_context(
  curve? : EcdsaCurve = Secp256k1,
  profile_id? : String = "",
  profile_revision? : String = "ecdsa-prof-v0.3.0-1",
  registry_revision? : String = "ecdsa-reg-v0.3.0-1",
  prehashed? : Bool = false,
) -> (ProtocolProfile, PrimitiveRegistry, CheckedProtocol, ProjectionContext) raise {
  let pid = resolve_ecdsa_profile_id(curve, profile_id)
  let (profile, reg) = build_ecdsa_signing_profile(
    curve,
    profile_id=pid,
    profile_revision~,
    registry_revision~,
    allow_prehashed=prehashed,
  )
  let term = if prehashed {
    ecdsa_prehashed_signing_protocol_term()
  } else {
    ecdsa_signing_protocol_term()
  }
  let mode_str = if prehashed { "prehashed" } else { "transcript" }
  let checked = elaborate(
    "ecdsa-custody-" + curve.curve_id() + "-" + mode_str,
    term,
    profile,
    reg,
  )
  validate_terminal_use(checked, [])
  let ctx = ProjectionContext::from_checked(checked, profile, reg)
  (profile, reg, checked, ctx)
}

///|
/// Construct the genesis `StateView` for ALG-008 rooted ECDSA signing trace conformance (`FM-Q3`).
pub fn ecdsa_trace_genesis_state(
  curve : EcdsaCurve,
  profile_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  stored_q_hex : String,
  prehashed_cap_granted? : Bool = false,
) -> StateView {
  StateView::new(0L, 0L, initial_entries=[
    ("phase", VStr("idle")),
    ("curve", VStr(curve.curve_id())),
    ("profile_id", VStr(profile_id)),
    ("physical_key_id", VStr(physical_key_id)),
    ("key_epoch", VInt(key_epoch)),
    ("retry_idx", VInt(0L)),
    ("stored_q", VStr(canonicalize_hex_lower(stored_q_hex))),
    ("prehashed_cap", VBool(prehashed_cap_granted)),
    ("mode", VStr("")),
    ("digest_mod_n", VStr("")),
    ("active_reservation", VStr("")),
    ("candidate_sig", VStr("")),
    ("self_verified", VBool(false)),
    ("released_sig", VStr("")),
    ("unresolved_reservations", VList([])),
    ("recorded_reservations", VList([])),
  ])
}

///|
fn state_str_field(st : StateView, key : String) -> String {
  match st.get(key) {
    Some(VStr(s)) => s
    _ => ""
  }
}

///|
fn state_int_field(st : StateView, key : String) -> Int64 {
  match st.get(key) {
    Some(VInt(v)) => v
    _ => -1L
  }
}

///|
fn state_bool_field(st : StateView, key : String) -> Bool {
  match st.get(key) {
    Some(VBool(b)) => b
    _ => false
  }
}

///|
fn state_str_list(st : StateView, key : String) -> Array[String] {
  let out : Array[String] = []
  match st.get(key) {
    Some(VList(items)) =>
      for item in items {
        match item {
          VStr(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn str_list_to_sem(xs : Array[String]) -> SemValue {
  VList(xs.map(fn(s) { VStr(s) }))
}

///|
fn compute_trace_reservation_key(
  curve : EcdsaCurve,
  st : StateView,
) -> String {
  let key : EcdsaNonceReservationKey = {
    curve,
    profile_id: state_str_field(st, "profile_id"),
    physical_key_id: state_str_field(st, "physical_key_id"),
    key_epoch: state_int_field(st, "key_epoch"),
    digest_mod_n_hex: state_str_field(st, "digest_mod_n"),
    retry_idx: state_int_field(st, "retry_idx").to_int(),
  }
  sha256_utf8_hex(key.canonical_string())
}

///|
fn deterministic_trace_sig(
  curve : EcdsaCurve,
  res_key : String,
  digest_hex : String,
  stored_q : String,
) -> String {
  let enc = CanonicalEncoder::new("ecdsa-trace-sig")
  enc.field("curve", curve.curve_id())
  enc.field("res_key", res_key)
  enc.field("digest", digest_hex)
  enc.field("stored_q", stored_q)
  enc.digest().to_hex()
}

///|
/// Build an `ALG-008` rooted `TraceModel` for ECDSA custody signing supporting:
/// - full 8-step clean signing traces (`authorize ; bind_transcript ; reserve ; derive_k ; sign_core ; self_verify ; record ; release`),
/// - capability-gated prehashed binding (`bind_prehashed`),
/// - crash-unresolved boundary + restart recovery retaining unresolved reservations + monotonic retry (`FM-Q3`),
/// - independent output observation rejecting altered observations at their exact first divergent step.
pub fn ecdsa_signing_trace_model(
  curve : EcdsaCurve,
  profile_id : String,
  model_revision : @ct.Digest32,
  authorized_roots : Array[@ct.Digest32],
) -> TraceModel {
  let expected_curve = curve.curve_id()
  let rules : Array[String] = [
    "authorize", "bind_transcript", "bind_prehashed", "reserve", "derive_k", "sign_core",
    "self_verify", "record", "release", "crash_after_sign", "restart_recover", "advance_retry",
  ]

  let step_checker = fn(
    rule : String,
    input : SemValue,
    hint : String,
    cur : StateView,
  ) -> StepDecision {
    let phase = state_str_field(cur, "phase")
    let cur_curve = state_str_field(cur, "curve")
    if cur_curve != expected_curve {
      return StepRefuted("state curve disagrees with pinned single-curve model")
    }
    let next = cur.with_entry("last_rule", VStr(rule))
    match rule {
      "authorize" => {
        if phase != "idle" && phase != "recovered" {
          return StepRefuted("authorize requires idle or recovered phase")
        }
        match input {
          VStr(req_curve) =>
            if req_curve != expected_curve {
              StepRefuted("cross-curve key authorization denied")
            } else {
              let st2 = next.with_entry("phase", VStr("authorized"))
              ValidStep(st2, VStr("authorized:" + expected_curve))
            }
          _ => StepRefuted("authorize expects curve string input")
        }
      }
      "bind_transcript" => {
        if phase != "authorized" {
          return StepRefuted("bind_transcript requires authorized phase")
        }
        match input {
          VStr(transcript_body) => {
            let digest_hex = sha256_utf8_hex(
              expected_curve + ":transcript:" + transcript_body,
            )
            let st2 = next
              .with_entry("phase", VStr("transcript_bound"))
              .with_entry("mode", VStr("transcript"))
              .with_entry("digest_mod_n", VStr(digest_hex))
            ValidStep(st2, VStr(digest_hex))
          }
          _ => StepRefuted("bind_transcript expects transcript string")
        }
      }
      "bind_prehashed" => {
        if phase != "authorized" {
          return StepRefuted("bind_prehashed requires authorized phase")
        }
        if !state_bool_field(cur, "prehashed_cap") {
          return StepRefuted("prehashed admission requires PrehashedSignCap")
        }
        match input {
          VStr(raw_hex) => {
            let norm = canonicalize_hex_lower(raw_hex)
            if !is_valid_sha256_hex(norm) {
              StepRefuted("prehashed digest must be 64-hex")
            } else {
              let st2 = next
                .with_entry("phase", VStr("transcript_bound"))
                .with_entry("mode", VStr("prehashed"))
                .with_entry("digest_mod_n", VStr(norm))
              ValidStep(st2, VStr(norm))
            }
          }
          _ => StepRefuted("bind_prehashed expects 64-hex digest string")
        }
      }
      "reserve" => {
        if phase != "transcript_bound" {
          return StepRefuted("reserve requires transcript_bound phase")
        }
        let res_key = compute_trace_reservation_key(curve, cur)
        let unresolved = state_str_list(cur, "unresolved_reservations")
        let recorded = state_str_list(cur, "recorded_reservations")
        if unresolved.contains(res_key) {
          return StepRefuted(
            "reservation key is already retained as crash-unresolved",
          )
        }
        if recorded.contains(res_key) {
          return StepRefuted("reservation key was already durably recorded")
        }
        let st2 = next
          .with_entry("phase", VStr("reserved"))
          .with_entry("active_reservation", VStr(res_key))
        ValidStep(st2, VStr(res_key))
      }
      "derive_k" => {
        if phase != "reserved" {
          return StepRefuted("derive_k requires reserved phase")
        }
        let res_key = state_str_field(cur, "active_reservation")
        if res_key == "" {
          return StepRefuted("derive_k requires active durable reservation")
        }
        let k_tag = sha256_utf8_hex(
          "rfc6979:" + res_key + ":" + state_str_field(cur, "digest_mod_n"),
        )
        let st2 = next
          .with_entry("phase", VStr("k_derived"))
          .with_entry("derived_k_tag", VStr(k_tag))
        ValidStep(st2, VStr(k_tag))
      }
      "sign_core" => {
        if phase != "k_derived" {
          return StepRefuted("sign_core requires k_derived phase")
        }
        let res_key = state_str_field(cur, "active_reservation")
        let digest_hex = state_str_field(cur, "digest_mod_n")
        let stored_q = state_str_field(cur, "stored_q")
        if hint == "fault_d" {
          let bad_sig = sha256_utf8_hex("faulted:" + res_key + ":" + digest_hex)
          let st2 = next
            .with_entry("phase", VStr("signed"))
            .with_entry("candidate_sig", VStr(bad_sig))
            .with_entry("self_verified", VBool(false))
          ValidStep(st2, VStr(bad_sig))
        } else {
          let sig = deterministic_trace_sig(curve, res_key, digest_hex, stored_q)
          let st2 = next
            .with_entry("phase", VStr("signed"))
            .with_entry("candidate_sig", VStr(sig))
            .with_entry("self_verified", VBool(false))
          ValidStep(st2, VStr(sig))
        }
      }
      "self_verify" => {
        if phase != "signed" {
          return StepRefuted("self_verify requires signed phase")
        }
        let res_key = state_str_field(cur, "active_reservation")
        let digest_hex = state_str_field(cur, "digest_mod_n")
        let stored_q = state_str_field(cur, "stored_q")
        let cand = state_str_field(cur, "candidate_sig")
        let expected_sig = deterministic_trace_sig(
          curve,
          res_key,
          digest_hex,
          stored_q,
        )
        if cand != expected_sig {
          StepRefuted(
            "self_verify failed closed against stored authenticated Q",
          )
        } else {
          let st2 = next
            .with_entry("phase", VStr("self_verified"))
            .with_entry("self_verified", VBool(true))
          ValidStep(st2, VBool(true))
        }
      }
      "record" => {
        if phase != "self_verified" || !state_bool_field(cur, "self_verified") {
          return StepRefuted("record requires passing self_verify first")
        }
        let res_key = state_str_field(cur, "active_reservation")
        let recorded = state_str_list(cur, "recorded_reservations")
        recorded.push(res_key)
        let st2 = next
          .with_entry("phase", VStr("recorded"))
          .with_entry("recorded_reservations", str_list_to_sem(recorded))
        ValidStep(st2, VStr("recorded:" + res_key))
      }
      "release" => {
        if phase != "recorded" {
          return StepRefuted("release requires durable record before release")
        }
        let res_key = state_str_field(cur, "active_reservation")
        let recorded = state_str_list(cur, "recorded_reservations")
        if !recorded.contains(res_key) {
          return StepRefuted("release denied: active reservation not recorded")
        }
        let sig = state_str_field(cur, "candidate_sig")
        let st2 = next
          .with_entry("phase", VStr("released"))
          .with_entry("released_sig", VStr(sig))
        ValidStep(st2, VStr(sig))
      }
      "crash_after_sign" => {
        if phase != "signed" && phase != "self_verified" {
          return StepRefuted(
            "crash_after_sign applies after sign_core and before record",
          )
        }
        let res_key = state_str_field(cur, "active_reservation")
        let unresolved = state_str_list(cur, "unresolved_reservations")
        if !unresolved.contains(res_key) {
          unresolved.push(res_key)
        }
        let st2 = next
          .with_entry("phase", VStr("unresolved"))
          .with_entry("candidate_sig", VStr(""))
          .with_entry("self_verified", VBool(false))
          .with_entry("unresolved_reservations", str_list_to_sem(unresolved))
        ValidStep(st2, VStr("unresolved:" + res_key))
      }
      "restart_recover" => {
        if phase != "unresolved" {
          return StepRefuted("restart_recover requires unresolved phase")
        }
        let unresolved = state_str_list(cur, "unresolved_reservations")
        if unresolved.is_empty() {
          return StepRefuted(
            "restart_recover invariant violated: unresolved reservation vanished",
          )
        }
        let st2 = next
          .with_entry("phase", VStr("recovered"))
          .with_entry("active_reservation", VStr(""))
          .with_entry("candidate_sig", VStr(""))
          .with_entry("self_verified", VBool(false))
        ValidStep(st2, VInt(unresolved.length().to_int64()))
      }
      "advance_retry" => {
        if phase != "recovered" && phase != "idle" {
          return StepRefuted("advance_retry requires recovered or idle phase")
        }
        let cur_retry = state_int_field(cur, "retry_idx")
        let next_retry = cur_retry + 1L
        let st2 = next
          .with_entry("phase", VStr("idle"))
          .with_entry("retry_idx", VInt(next_retry))
        ValidStep(st2, VInt(next_retry))
      }
      _ => StepUndecidable("unrecognized ECDSA trace rule: " + rule)
    }
  }

  let output_observer = fn(
    rule : String,
    _input : SemValue,
    next_st : StateView,
    output : SemValue,
  ) -> Bool {
    match rule {
      "self_verify" =>
        output == VBool(true) &&
        state_bool_field(next_st, "self_verified") &&
        state_str_field(next_st, "phase") == "self_verified"
      "record" => {
        let res_key = state_str_field(next_st, "active_reservation")
        state_str_field(next_st, "phase") == "recorded" &&
        state_str_list(next_st, "recorded_reservations").contains(res_key) &&
        output == VStr("recorded:" + res_key)
      }
      "release" => {
        let res_key = state_str_field(next_st, "active_reservation")
        let sig = state_str_field(next_st, "released_sig")
        state_str_field(next_st, "phase") == "released" &&
        state_bool_field(next_st, "self_verified") &&
        state_str_list(next_st, "recorded_reservations").contains(res_key) &&
        sig != "" &&
        output == VStr(sig)
      }
      "restart_recover" => {
        let unresolved = state_str_list(next_st, "unresolved_reservations")
        state_str_field(next_st, "phase") == "recovered" &&
        !unresolved.is_empty() &&
        output == VInt(unresolved.length().to_int64())
      }
      _ => true
    }
  }

  TraceModel::new(
    profile_id,
    model_revision,
    "ecdsa-custody-signing-v1",
    authorized_roots,
    rules,
    step_checker,
    output_observer,
  )
}

///|
/// Zero-secret execution step tag emitted by `libs/crypto_ecdsa/sign.mbt`'s
/// test-only trace sink for `B3` / `06 F1` live signer-to-diagram replay.
#derive(Eq, Debug)
pub(all) enum SignStep {
  Authorize
  AuthorizePrehashed
  BindTranscript
  BindPrehashedDigest
  Reserve
  DeriveK
  SignCore
  SelfVerify
  Record
  Release
  CrashAfterSign
  RestartRecover
  AdvanceRetry
}

///|
/// Exact primitive identifier matching `ecdsa_signing_protocol_term` and
/// `ecdsa_prehashed_signing_protocol_term`.
pub fn SignStep::primitive_id(self : SignStep) -> String {
  match self {
    Authorize => "authorize"
    AuthorizePrehashed => "authorize_prehashed"
    BindTranscript => "bind_transcript"
    BindPrehashedDigest => "bind_prehashed_digest"
    Reserve => "reserve"
    DeriveK => "derive_k"
    SignCore => "sign_core"
    SelfVerify => "self_verify"
    Record => "record"
    Release => "release"
    CrashAfterSign => "crash_after_sign"
    RestartRecover => "restart_recover"
    AdvanceRetry => "advance_retry"
  }
}

///|
/// Rule label recognized by `ecdsa_signing_trace_model`.
pub fn SignStep::trace_rule_label(self : SignStep) -> String {
  match self {
    Authorize | AuthorizePrehashed => "authorize"
    BindTranscript => "bind_transcript"
    BindPrehashedDigest => "bind_prehashed"
    Reserve => "reserve"
    DeriveK => "derive_k"
    SignCore => "sign_core"
    SelfVerify => "self_verify"
    Record => "record"
    Release => "release"
    CrashAfterSign => "crash_after_sign"
    RestartRecover => "restart_recover"
    AdvanceRetry => "advance_retry"
  }
}

///|
fn collect_protocol_term_step_ids(
  term : ProtocolTerm,
  out : Array[String],
) -> Unit {
  match term {
    Step(id, _) => out.push(id)
    Convert(id) => out.push(id)
    Seq(left, right) => {
      collect_protocol_term_step_ids(left, out)
      collect_protocol_term_step_ids(right, out)
    }
    Tensor(left, right) => {
      collect_protocol_term_step_ids(left, out)
      collect_protocol_term_step_ids(right, out)
    }
    Branch(label, _, _) => out.push("branch:" + label)
    Unit | Identity(_) | Swap(_, _) | Copy(_) | Drop(_) => ()
  }
}

///|
/// Extract the ordered primitive step identifiers directly from a live `ProtocolTerm`.
pub fn extract_protocol_term_step_ids(term : ProtocolTerm) -> Array[String] {
  let out : Array[String] = []
  collect_protocol_term_step_ids(term, out)
  out
}

///|
fn sign_step_is_recovery_event(step : SignStep) -> Bool {
  match step {
    CrashAfterSign | RestartRecover | AdvanceRetry => true
    _ => false
  }
}

///|
/// Replay an observed sequence of `SignStep` events captured from the real signer
/// against BOTH:
/// 1. The live elaborated `ProtocolTerm` (`ecdsa_signing_protocol_term` /
///    `ecdsa_prehashed_signing_protocol_term`) so model mutations (`06 M4`/`M5`)
///    and code omissions (`06 M1`/`M2`) fail immediately;
/// 2. The rooted `ecdsa_signing_trace_model` transition checker (`ALG-008`).
pub fn replay_ecdsa_sign_steps(
  curve : EcdsaCurve,
  profile_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  stored_q_hex : String,
  digest_or_transcript : String,
  steps : Array[SignStep],
  prehashed? : Bool = false,
  retry_idx? : Int = 0,
  require_released? : Bool = true,
) -> TraceVerdict {
  if !curve.is_custody_signing_profile_id(profile_id) {
    return Refuted(
      0,
      MismatchedProfileOrRevision,
      "profile_id '" +
      profile_id +
      "' is not a canonical custody-signing profile for curve " +
      curve.curve_id(),
    )
  }

  let (profile, reg) = try {
    build_ecdsa_signing_profile(
      curve,
      profile_id~,
      allow_prehashed=prehashed,
    )
  } catch {
    _ =>
      return Refuted(
        0,
        MismatchedProfileOrRevision,
        "failed to build signing profile for " + profile_id,
      )
  }

  let term = if prehashed {
    ecdsa_prehashed_signing_protocol_term()
  } else {
    ecdsa_signing_protocol_term()
  }

  // Elaborate the live ProtocolTerm against the profile & registry so any
  // model mutation (e.g., removing self_verify or swapping record/release) fails closed.
  let checked = try {
    elaborate("ecdsa-replay-" + curve.curve_id(), term, profile, reg)
  } catch {
    _ =>
      return Refuted(
        0,
        InvalidStepSequence,
        "protocol term failed elaboration against signing profile " + profile_id,
      )
  }
  let term_valid = try {
    validate_terminal_use(checked, [])
    true
  } catch {
    _ => false
  }
  if !term_valid {
    return Refuted(
      0,
      InvalidStepSequence,
      "protocol term failed terminal linear-use validation",
    )
  }

  let expected_term_steps = extract_protocol_term_step_ids(term)
  let mut has_recovery = false
  for s in steps {
    if sign_step_is_recovery_event(s) {
      has_recovery = true
    }
  }
  if !has_recovery {
    let observed_ids = steps.map(fn(s) { s.primitive_id() })
    let check_len = if require_released {
      if observed_ids.length() != expected_term_steps.length() {
        return Refuted(
          observed_ids.length(),
          InvalidStepSequence,
          "observed step count (" +
          observed_ids.length().to_string() +
          ") disagrees with live ProtocolTerm step count (" +
          expected_term_steps.length().to_string() +
          ")",
        )
      }
      expected_term_steps.length()
    } else {
      if observed_ids.length() > expected_term_steps.length() {
        return Refuted(
          expected_term_steps.length() + 1,
          InvalidStepSequence,
          "observed step prefix exceeds live ProtocolTerm length",
        )
      }
      observed_ids.length()
    }
    for i = 0; i < check_len; i = i + 1 {
      if observed_ids[i] != expected_term_steps[i] {
        return Refuted(
          i + 1,
          InvalidStepSequence,
          "step " +
          (i + 1).to_string() +
          " observed '" +
          observed_ids[i] +
          "' disagrees with live ProtocolTerm step '" +
          expected_term_steps[i] +
          "'",
        )
      }
    }
  }

  let model_rev = checked.description_digest
  let genesis_base = ecdsa_trace_genesis_state(
    curve,
    profile_id,
    physical_key_id,
    key_epoch,
    stored_q_hex,
    prehashed_cap_granted=prehashed,
  )
  let genesis = if retry_idx > 0 {
    genesis_base.with_entry("retry_idx", VInt(retry_idx.to_int64()))
  } else {
    genesis_base
  }
  let init_witness = InitWitness::create(
    profile_id,
    model_rev,
    Genesis("ecdsa-live-replay"),
    genesis,
  )
  let model = ecdsa_signing_trace_model(
    curve,
    profile_id,
    model_rev,
    [init_witness.witness_digest],
  )

  let trace_steps : Array[TraceStep] = []
  let mut cur_state = genesis.clone()
  for i = 0; i < steps.length(); i = i + 1 {
    let step = steps[i]
    let rule = step.trace_rule_label()
    let input : SemValue = match step {
      Authorize | AuthorizePrehashed => VStr(curve.curve_id())
      BindTranscript | BindPrehashedDigest => VStr(digest_or_transcript)
      _ => VUnit
    }
    match (model.step_checker)(rule, input, "", cur_state) {
      ValidStep(next_st, out) => {
        trace_steps.push({
          step_index: i + 1,
          rule_label: rule,
          input,
          hint: "",
          claimed_output: out,
          claimed_next_state_digest: Some(next_st.digest()),
        })
        cur_state = next_st
      }
      StepRefuted(reason) =>
        return Refuted(i + 1, RuleTransitionRefuted, reason)
      StepUndecidable(reason) =>
        return Unsupported(i + 1, UnsupportedRule, reason)
    }
  }

  let trace : ProtocolTrace = {
    trace_id: "ecdsa-sign-step-replay",
    init: init_witness,
    steps: trace_steps,
  }
  let verdict = check_trace(model, trace)
  match verdict {
    Accepted(n, final_st, digest, frag) =>
      if require_released && state_str_field(final_st, "phase") != "released" {
        Refuted(
          n,
          InvalidStepSequence,
          "signing trace ended in phase '" +
          state_str_field(final_st, "phase") +
          "' instead of 'released'",
        )
      } else {
        Accepted(n, final_st, digest, frag)
      }
    _ => verdict
  }
}

///|
/// Ergonomic Result wrapper over `replay_ecdsa_sign_steps` for `crypto_ecdsa`
/// test-only trace sinks (`B3`).
pub fn validate_ecdsa_sign_steps(
  curve : EcdsaCurve,
  profile_id : String,
  physical_key_id : String,
  key_epoch : Int64,
  stored_q_hex : String,
  digest_or_transcript : String,
  steps : Array[SignStep],
  prehashed? : Bool = false,
  retry_idx? : Int = 0,
  require_released? : Bool = true,
) -> Result[StateView, String] {
  match
    replay_ecdsa_sign_steps(
      curve,
      profile_id,
      physical_key_id,
      key_epoch,
      stored_q_hex,
      digest_or_transcript,
      steps,
      prehashed~,
      retry_idx~,
      require_released~,
    ) {
    Accepted(_, final_st, _, _) => Ok(final_st)
    Refuted(step_idx, _, reason) =>
      Err("Refuted at step " + step_idx.to_string() + ": " + reason)
    Unsupported(step_idx, _, reason) =>
      Err("Unsupported at step " + step_idx.to_string() + ": " + reason)
  }
}
