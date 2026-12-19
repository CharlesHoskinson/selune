///|
/// Pure algebraic protocol-graph descriptors for the ECDSA custody signing
/// presets inside `hoskinson/silverfire_cat` (`Q10-07`).
/// Contains ZERO cryptographic arithmetic or `agentic_crypto_*` imports —
/// purely typed substructural port schemas, protocol terms, and step-order
/// finite-state validation for atlas diagrams and protocol-bridge testing.

///|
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
pub fn EcdsaCurve::default_profile_id(self : EcdsaCurve) -> String {
  match self {
    Secp256k1 => "Secp256k1Cip49"
    P256 => "P256FipsCustody"
  }
}

///|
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
pub fn EcdsaCurve::protocol_suite(self : EcdsaCurve) -> ProtocolSuite {
  match self {
    Secp256k1 => ProtocolSuite::Sha256
    P256 => ProtocolSuite::Sha256
  }
}

///|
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
pub fn EcdsaNonceReservationKey::to_nonce_identity(
  self : EcdsaNonceReservationKey,
) -> NonceIdentity {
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
pub fn ecdsa_signing_ports(
  curve : EcdsaCurve,
  profile_id? : String = "",
) -> EcdsaSigningPorts {
  let pid = resolve_ecdsa_profile_id(curve, profile_id)
  let cid = curve.curve_id()
  let domain = curve.domain_tag()
  let suite = curve.protocol_suite()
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

  reg.register({
    id: "authorize",
    clause_id: "ECDSA-015",
    kind: Operation,
    inputs: [p.key_use, p.raw_transcript],
    outputs: [p.key_use, p.authorized_transcript],
    effect_slots: [],
  })
  reg.register({
    id: "bind_transcript",
    clause_id: "ECDSA-018",
    kind: Operation,
    inputs: [p.key_use, p.authorized_transcript],
    outputs: [p.key_use, p.digest_mod_n],
    effect_slots: [],
  })
  reg.register({
    id: "authorize_prehashed",
    clause_id: "ECDSA-018",
    kind: Operation,
    inputs: [p.key_use, p.prehashed_cap, p.raw_prehashed_digest],
    outputs: [p.key_use, p.prehashed_cap, p.authorized_prehashed_digest],
    effect_slots: [],
  })
  reg.register({
    id: "bind_prehashed_digest",
    clause_id: "ECDSA-018",
    kind: Consume,
    inputs: [p.key_use, p.prehashed_cap, p.authorized_prehashed_digest],
    outputs: [p.key_use, p.digest_mod_n],
    effect_slots: [],
  })
  reg.register({
    id: "reserve",
    clause_id: "ECDSA-016",
    kind: Operation,
    inputs: [p.key_use, p.digest_mod_n],
    outputs: [p.key_use, p.digest_mod_n, p.nonce_reservation],
    effect_slots: [ReserveNonce],
  })
  reg.register({
    id: "derive_k",
    clause_id: "ECDSA-016",
    kind: Consume,
    inputs: [p.key_use, p.digest_mod_n, p.nonce_reservation],
    outputs: [p.key_use, p.digest_mod_n, p.ephemeral_k],
    effect_slots: [],
  })
  reg.register({
    id: "sign_core",
    clause_id: "ECDSA-015",
    kind: Consume,
    inputs: [p.key_use, p.digest_mod_n, p.ephemeral_k],
    outputs: [p.digest_mod_n, p.candidate_sig, p.pending_record],
    effect_slots: [ProviderAction("native_ecdsa_sign_core")],
  })
  reg.register({
    id: "self_verify",
    clause_id: "ECDSA-017",
    kind: Operation,
    inputs: [p.digest_mod_n, p.candidate_sig, p.pending_record],
    outputs: [p.verified_sig, p.pending_record],
    effect_slots: [ReadState("stored_authenticated_q")],
  })
  reg.register({
    id: "record",
    clause_id: "ECDSA-016",
    kind: Consume,
    inputs: [p.verified_sig, p.pending_record],
    outputs: [p.verified_sig, p.record_receipt],
    effect_slots: [WriteState("custody_journal")],
  })
  reg.register({
    id: "release",
    clause_id: "ECDSA-019",
    kind: Consume,
    inputs: [p.verified_sig, p.record_receipt],
    outputs: [p.released_sig],
    effect_slots: [ProviderAction("native_release_signature")],
  })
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
#derive(Eq, Debug)
pub(all) enum SemValue {
  VUnit
  VStr(String)
  VInt(Int64)
  VBool(Bool)
}

///|
pub struct StateView {
  entries : Map[String, SemValue]
}

///|
pub fn StateView::get(self : StateView, key : String) -> SemValue? {
  self.entries.get(key)
}

///|
fn collect_term_step_ids(term : ProtocolTerm, out : Array[String]) -> Unit {
  match term {
    Step(id, _) => out.push(id)
    Convert(id) => out.push(id)
    Seq(l, r) | Tensor(l, r) => {
      collect_term_step_ids(l, out)
      collect_term_step_ids(r, out)
    }
    Branch(lbl, _, _) => out.push("branch:" + lbl)
    Unit | Identity(_) | Swap(_, _) | Copy(_) | Drop(_) => ()
  }
}

///|
/// Pure algebraic finite-state validator checking an observed `SignStep` sequence
/// against the elaborated `ProtocolTerm` and curve/profile invariants.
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
  if !curve.is_custody_signing_profile_id(profile_id) {
    return Err(
      "profile_id '" +
      profile_id +
      "' is not a canonical custody-signing profile for curve " +
      curve.curve_id(),
    )
  }
  if physical_key_id == "" ||
    key_epoch <= 0L ||
    stored_q_hex == "" ||
    digest_or_transcript == "" ||
    retry_idx < 0 {
    return Err("invalid custody trace parameters")
  }
  let (profile, reg) = try {
    build_ecdsa_signing_profile(
      curve,
      profile_id~,
      allow_prehashed=prehashed,
    )
  } catch {
    _ => return Err("failed to build signing profile for " + profile_id)
  }
  let term = if prehashed {
    ecdsa_prehashed_signing_protocol_term()
  } else {
    ecdsa_signing_protocol_term()
  }
  let checked = try {
    elaborate("ecdsa-replay-" + curve.curve_id(), term, profile, reg)
  } catch {
    _ => return Err("protocol term failed elaboration for " + profile_id)
  }
  let terminal_ok = try {
    validate_terminal_use(checked, [])
    true
  } catch {
    _ => false
  }
  if !terminal_ok {
    return Err("protocol term failed terminal linear-use validation")
  }
  let expected_steps : Array[String] = []
  collect_term_step_ids(term, expected_steps)
  let observed = steps.map(fn(s) { s.primitive_id() })
  if require_released && observed.length() != expected_steps.length() {
    return Err(
      "observed step count (" +
      observed.length().to_string() +
      ") disagrees with ProtocolTerm step count (" +
      expected_steps.length().to_string() +
      ")",
    )
  }
  if observed.length() > expected_steps.length() {
    return Err("observed step prefix exceeds ProtocolTerm length")
  }
  for i = 0; i < observed.length(); i = i + 1 {
    if observed[i] != expected_steps[i] {
      return Err(
        "step " +
        (i + 1).to_string() +
        " observed '" +
        observed[i] +
        "' disagrees with expected '" +
        expected_steps[i] +
        "'",
      )
    }
  }
  let phase = if observed.is_empty() {
    "idle"
  } else {
    match observed[observed.length() - 1] {
      "authorize" | "authorize_prehashed" => "authorized"
      "bind_transcript" | "bind_prehashed_digest" => "transcript_bound"
      "reserve" => "reserved"
      "derive_k" => "derived"
      "sign_core" => "signed"
      "self_verify" => "verified"
      "record" => "recorded"
      "release" => "released"
      other => other
    }
  }
  if require_released && phase != "released" {
    return Err("signing trace ended in phase '" + phase + "' instead of 'released'")
  }
  let m : Map[String, SemValue] = Map([])
  m.set("phase", VStr(phase))
  m.set("curve_id", VStr(curve.curve_id()))
  m.set("profile_id", VStr(profile_id))
  m.set("physical_key_id", VStr(physical_key_id))
  m.set("key_epoch", VInt(key_epoch))
  m.set("retry_idx", VInt(retry_idx.to_int64()))
  Ok({ entries: m })
}
