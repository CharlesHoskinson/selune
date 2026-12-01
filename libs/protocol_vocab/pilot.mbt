///|
/// Generalized Selune v0.3.0 pilot profiles reusing `verification/moonbit/protocol.mbt`
/// and `verification/moonbit/session.mbt` over frozen `hoskinson/agentic_crypto_types`
/// contracts (`seal.admit`, `seal.reserve`, `sign.bind`, `sign.recover`, `pilot.*`).

///|
#derive(Eq, Debug)
pub(all) struct PilotSigningContext {
  suite : @ct.CryptoSuite
  session : String
  attempt : Int
  signer : String
  coordinator : String
  message : String
  roster : String
  transcript : String
}

///|
#derive(Eq, Debug)
pub(all) struct PilotAuthenticatedPackage {
  context : PilotSigningContext
  sender : String
  recipient : String
  round : Int
  commitment : String
  package_id : String
}

///|
#derive(Eq, Debug)
pub(all) enum PilotPhase {
  Ready
  Reserved
  Committed
  Pending
  Spent
}

///|
#derive(Eq, Debug)
pub(all) enum PilotOperation {
  Reserve
  Publish
  Begin
  Finish
  Restore
}

///|
#derive(Eq, Debug)
pub(all) enum PilotGuard {
  FreshNonce
  DurableReservation
  BoundPackage
  BoundRequest
  StoredRequest
}

///|
pub(all) suberror PilotError {
  ConflictingAlias(String)
  UnknownAlias(String)
  NonceAlreadyReserved(@ct.NonceIdentity)
  MissingReservation
  WrongContext
  WrongPackage
  InvalidPhase
}

///|
priv struct PilotRule {
  from : PilotPhase
  operation : PilotOperation
  to : PilotPhase
  condition : PilotGuard
}

///|
fn pilot_rules() -> Array[PilotRule] {
  [
    { from: Ready, operation: Reserve, to: Reserved, condition: FreshNonce },
    {
      from: Reserved,
      operation: Publish,
      to: Committed,
      condition: DurableReservation,
    },
    { from: Committed, operation: Begin, to: Pending, condition: BoundPackage },
    { from: Pending, operation: Finish, to: Spent, condition: BoundRequest },
    { from: Pending, operation: Restore, to: Pending, condition: StoredRequest },
  ]
}

///|
fn pilot_advance(
  phase : PilotPhase,
  operation : PilotOperation,
  condition : PilotGuard,
) -> PilotPhase raise PilotError {
  for rule in pilot_rules() {
    if rule.from == phase &&
      rule.operation == operation &&
      rule.condition == condition {
      return rule.to
    }
  }
  raise InvalidPhase
}

///|
priv struct PilotJournalEntry {
  context : PilotSigningContext
  commitment : String
  phase : PilotPhase
  accepted : PilotAuthenticatedPackage?
}

///|
/// Durable provider journal surviving volatile signer loss (`sign.bind`, `sign.recover`, `pilot.*`).
pub struct PilotSigningProvider {
  priv aliases : Map[String, @ct.NonceIdentity]
  priv journal : Map[String, PilotJournalEntry]
}

///|
pub struct PilotSigner {
  provider : PilotSigningProvider
  nonce : @ct.NonceIdentity
  context : PilotSigningContext
}

///|
#derive(Eq, Debug)
pub struct PilotSigningRequest {
  nonce : @ct.NonceIdentity
  envelope : PilotAuthenticatedPackage
}

///|
pub fn PilotSigningProvider::new(
  bindings : Array[(String, @ct.NonceIdentity)],
) -> PilotSigningProvider raise PilotError {
  let aliases : Map[String, @ct.NonceIdentity] = Map([])
  for binding in bindings {
    let (name, identity) = binding
    match aliases.get(name) {
      Some(previous) if previous != identity => raise ConflictingAlias(name)
      _ => aliases.set(name, identity)
    }
  }
  { aliases, journal: Map([]) }
}

///|
fn PilotSigningProvider::require_identity(
  self : PilotSigningProvider,
  name : String,
) -> @ct.NonceIdentity raise PilotError {
  match self.aliases.get(name) {
    Some(nonce) => nonce
    None => raise UnknownAlias(name)
  }
}

///|
fn PilotSigningProvider::entry(
  self : PilotSigningProvider,
  nonce : @ct.NonceIdentity,
) -> PilotJournalEntry raise PilotError {
  match self.journal.get(nonce_identity_key(nonce)) {
    Some(entry) => entry
    None => raise MissingReservation
  }
}

///|
pub fn PilotSigningProvider::phase_of(
  self : PilotSigningProvider,
  nonce : @ct.NonceIdentity,
) -> PilotPhase? {
  match self.journal.get(nonce_identity_key(nonce)) {
    Some(e) => Some(e.phase)
    None => None
  }
}

///|
pub fn PilotSigningProvider::reserve(
  self : PilotSigningProvider,
  effect_name : String,
  context : PilotSigningContext,
  commitment : String,
) -> PilotSigner raise PilotError {
  let nonce = self.require_identity(effect_name)
  let k = nonce_identity_key(nonce)
  if self.journal.contains(k) {
    raise NonceAlreadyReserved(nonce)
  }
  let phase = pilot_advance(Ready, Reserve, FreshNonce)
  self.journal.set(k, { context, commitment, phase, accepted: None })
  { provider: self, nonce, context }
}

///|
pub fn PilotSigningProvider::recover(
  self : PilotSigningProvider,
  effect_name : String,
  context : PilotSigningContext,
) -> PilotSigner raise PilotError {
  let nonce = self.require_identity(effect_name)
  let entry = self.entry(nonce)
  if context != entry.context {
    raise WrongContext
  }
  { provider: self, nonce, context }
}

///|
pub fn PilotSigner::publish(self : PilotSigner) -> Unit raise PilotError {
  let entry = self.provider.entry(self.nonce)
  let phase = pilot_advance(entry.phase, Publish, DurableReservation)
  self.provider.journal.set(nonce_identity_key(self.nonce), { ..entry, phase })
}

///|
fn PilotSigner::validate_package(
  self : PilotSigner,
  entry : PilotJournalEntry,
  envelope : PilotAuthenticatedPackage,
) -> Unit raise PilotError {
  if envelope.context != self.context ||
    envelope.sender != self.context.coordinator ||
    envelope.recipient != self.context.signer ||
    envelope.round != 2 ||
    envelope.commitment != entry.commitment {
    raise WrongPackage
  }
}

///|
pub fn PilotSigner::begin(
  self : PilotSigner,
  envelope : PilotAuthenticatedPackage,
) -> PilotSigningRequest raise PilotError {
  let entry = self.provider.entry(self.nonce)
  self.validate_package(entry, envelope)
  let phase = pilot_advance(entry.phase, Begin, BoundPackage)
  self.provider.journal.set(
    nonce_identity_key(self.nonce),
    { ..entry, phase, accepted: Some(envelope) },
  )
  { nonce: self.nonce, envelope }
}

///|
pub fn PilotSigner::restore_request(
  self : PilotSigner,
) -> PilotSigningRequest raise PilotError {
  let entry = self.provider.entry(self.nonce)
  let _ = pilot_advance(entry.phase, Restore, StoredRequest)
  match entry.accepted {
    Some(envelope) => { nonce: self.nonce, envelope }
    None => raise InvalidPhase
  }
}

///|
/// Complete the exact bound request once (`pilot.finish`).
/// A mismatched request fails; the valid request transitions `Pending -> Spent`;
/// a duplicate completion for the same already-spent request performs no effect (`false`).
pub fn PilotSigningProvider::complete(
  self : PilotSigningProvider,
  request : PilotSigningRequest,
) -> Bool raise PilotError {
  let entry = self.entry(request.nonce)
  if entry.accepted != Some(request.envelope) {
    raise WrongPackage
  }
  if entry.phase == Spent {
    return false
  }
  let phase = pilot_advance(entry.phase, Finish, BoundRequest)
  self.journal.set(nonce_identity_key(request.nonce), { ..entry, phase })
  true
}

///|
pub fn PilotSigner::read_share(
  self : PilotSigner,
  envelope : PilotAuthenticatedPackage,
) -> String? raise PilotError {
  let entry = self.provider.entry(self.nonce)
  self.validate_package(entry, envelope)
  if entry.phase == Spent && entry.accepted == Some(envelope) {
    Some(envelope.package_id)
  } else {
    None
  }
}

///|
/// Build the canonical `BoundedSession` for the 5-clause signing pilot (`pilot.*`)
/// matching `openspec/changes/selune-v030/verification/signing/phases.qnt`.
pub fn pilot_signing_session(
  profile_revision? : String = "v0.3.0-pilot-1",
  registry_revision? : String = "reg-v0.3.0-1",
) -> BoundedSession {
  {
    session_id: "pilot-threshold-signing",
    profile_id: "profile.frost_ed25519.pilot",
    profile_revision,
    registry_revision,
    roles: ["provider", "signer", "coordinator"],
    initial_state: "ready",
    terminal_states: ["spent"],
    guards: [
      {
        guard_id: "freshNonce",
        clause_id: "pilot.reserve",
        predicate_expr: "not(nonceReserved) and not(nonceSpent)",
        description: "Physical nonce has never been reserved or spent",
      },
      {
        guard_id: "durableReservation",
        clause_id: "pilot.publish",
        predicate_expr: "journalHasNonce and phase == \"reserved\"",
        description: "Durable nonce reservation exists before commitment disclosure",
      },
      {
        guard_id: "boundPackage",
        clause_id: "pilot.bind",
        predicate_expr: "packageBound and contextValid and phase == \"committed\"",
        description: "Authenticated signing package matches context, route, round, and commitment",
      },
      {
        guard_id: "boundRequest",
        clause_id: "pilot.finish",
        predicate_expr: "requestBound and journalHasAccepted and phase == \"pending\"",
        description: "Completion matches the exact pending request before releasing share",
      },
      {
        guard_id: "storedRequest",
        clause_id: "pilot.recover",
        predicate_expr: "journalHasAccepted and phase == \"pending\"",
        description: "Durable journal retains pending request across volatile signer restart",
      },
    ],
    transitions: [
      {
        clause_id: "pilot.reserve",
        from_state: "ready",
        to_state: "reserved",
        actor_role: "provider",
        recipient_roles: ["signer"],
        event_name: "reserve",
        guard_id: "freshNonce",
        allowed_effects: ["reserve_nonce"],
        requirement_text: "When allocating a nonce for a new attempt, the provider SHALL reject an identity it has already reserved.",
        crosses_boundary: true,
      },
      {
        clause_id: "pilot.publish",
        from_state: "reserved",
        to_state: "committed",
        actor_role: "signer",
        recipient_roles: ["coordinator"],
        event_name: "publish",
        guard_id: "durableReservation",
        allowed_effects: ["emit_commitment"],
        requirement_text: "When publishing a commitment, the signer SHALL have a durable nonce reservation for the attempt.",
        crosses_boundary: true,
      },
      {
        clause_id: "pilot.bind",
        from_state: "committed",
        to_state: "pending",
        actor_role: "coordinator",
        recipient_roles: ["signer"],
        event_name: "begin",
        guard_id: "boundPackage",
        allowed_effects: ["record_pending_request"],
        requirement_text: "When starting signing, the signer SHALL accept only a package bound to its expected context, route, round and commitment.",
        crosses_boundary: true,
      },
      {
        clause_id: "pilot.finish",
        from_state: "pending",
        to_state: "spent",
        actor_role: "provider",
        recipient_roles: ["signer"],
        event_name: "finish",
        guard_id: "boundRequest",
        allowed_effects: ["mark_nonce_spent", "release_share"],
        requirement_text: "When completing signing, the provider SHALL mark the reservation spent for the bound request before releasing a share.",
        crosses_boundary: true,
      },
      {
        clause_id: "pilot.recover",
        from_state: "pending",
        to_state: "pending",
        actor_role: "signer",
        recipient_roles: ["provider"],
        event_name: "restore",
        guard_id: "storedRequest",
        allowed_effects: ["read_journal"],
        requirement_text: "When recovering unresolved signing, the signer SHALL restore the original request and keep its nonce unavailable for any new signing request.",
        crosses_boundary: true,
      },
    ],
    max_steps: 8,
  }
}

///|
/// Build a real checked `ProtocolProfile`, `PrimitiveRegistry`, `CheckedProtocol`,
/// and `ProjectionContext` for `pilot_signing_session()` so emitted EARS and Quint
/// artifacts cryptographically bind the checked term, profile digest, and registry digest (`RB-29`).
pub fn pilot_signing_projection_context(
  profile_revision? : String = "v0.3.0-pilot-1",
  registry_revision? : String = "reg-v0.3.0-1",
) -> (ProtocolProfile, PrimitiveRegistry, CheckedProtocol, ProjectionContext) raise {
  let nonce_port : Port = {
    wire: Nonce,
    suite: @ct.CryptoSuite::FrostEd25519,
    domain: "signing",
    role: "provider",
    context: "ctx-pilot-sign",
    use_policy: OneUse,
    authority_id: Some("pilot-nonce"),
  }
  let comm_port : Port = {
    wire: Commitment,
    suite: @ct.CryptoSuite::FrostEd25519,
    domain: "signing",
    role: "signer",
    context: "ctx-pilot-sign",
    use_policy: Copyable,
    authority_id: None,
  }
  let share_port : Port = {
    wire: Share,
    suite: @ct.CryptoSuite::FrostEd25519,
    domain: "signing",
    role: "provider",
    context: "ctx-pilot-sign",
    use_policy: Copyable,
    authority_id: None,
  }

  let reg = PrimitiveRegistry::new(registry_revision)
  reg.register({
    id: "pilot_reserve_publish",
    clause_id: "pilot.reserve",
    kind: Operation,
    inputs: [nonce_port],
    outputs: [nonce_port, comm_port],
    effect_slots: [ReserveNonce],
  })
  reg.register({
    id: "pilot_bind_finish",
    clause_id: "pilot.finish",
    kind: Consume,
    inputs: [nonce_port, comm_port],
    outputs: [share_port],
    effect_slots: [],
  })
  let profile = ProtocolProfile::new(
    "profile.frost_ed25519.pilot",
    profile_revision,
    ["pilot_reserve_publish", "pilot_bind_finish"],
    [],
    [],
  )
  let term = Seq(
    Step("pilot_reserve_publish", ["pilot_slot"]),
    Step("pilot_bind_finish", []),
  )
  let checked = elaborate("pilot-threshold-signing", term, profile, reg)
  let ctx = ProjectionContext::from_checked(checked, profile, reg)
  (profile, reg, checked, ctx)
}

///|
/// Build a reusable encrypted-artifact `ProtocolProfile` and `PrimitiveRegistry`
/// supporting `seal.admit`, `seal.reserve`, explicit conversions (`ALG-001`),
/// one-use nonce consumption & authorized retirement (`ALG-002`), and parallel admission (`ALG-003`).
pub fn build_seal_profile(
  context_in? : String = "ctx-artifact-v1",
  context_out? : String = "ctx-publish-v1",
) -> (ProtocolProfile, PrimitiveRegistry) raise VocabError {
  let pt_port : Port = {
    wire: Plaintext,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: context_in,
    use_policy: Discardable,
    authority_id: None,
  }
  let key_port : Port = {
    wire: Key,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: context_in,
    use_policy: Discardable,
    authority_id: None,
  }
  let nonce_port : Port = {
    wire: Nonce,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: context_in,
    use_policy: OneUse,
    authority_id: Some("nonce-auth"),
  }
  let ct_writer_port : Port = {
    wire: Ciphertext,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "writer",
    context: context_in,
    use_policy: Copyable,
    authority_id: None,
  }
  let ct_pub_port : Port = {
    wire: Ciphertext,
    suite: @ct.CryptoSuite::Sha256,
    domain: "publish",
    role: "publisher",
    context: context_out,
    use_policy: Copyable,
    authority_id: None,
  }
  let commit_port : Port = {
    wire: Commitment,
    suite: @ct.CryptoSuite::Sha256,
    domain: "publish",
    role: "publisher",
    context: context_out,
    use_policy: Copyable,
    authority_id: None,
  }
  let nonce_transfer_port : Port = {
    wire: Nonce,
    suite: @ct.CryptoSuite::ChaCha20Poly1305,
    domain: "artifact",
    role: "auditor",
    context: context_in,
    use_policy: OneUse,
    authority_id: Some("nonce-auth"),
  }

  let reg = PrimitiveRegistry::new("reg-seal-v0.3.0")
  reg.register({
    id: "seal",
    clause_id: "seal.admit",
    kind: Consume,
    inputs: [pt_port, key_port, nonce_port],
    outputs: [ct_writer_port],
    effect_slots: [ReserveNonce],
  })
  reg.register({
    id: "commit_publish",
    clause_id: "seal.commit",
    kind: Operation,
    inputs: [ct_pub_port],
    outputs: [commit_port],
    effect_slots: [],
  })
  reg.register({
    id: "retire_nonce",
    clause_id: "alg002.retire",
    kind: AuthorizedRetire,
    inputs: [nonce_port],
    outputs: [],
    effect_slots: [],
  })
  reg.register({
    id: "transfer_nonce",
    clause_id: "alg002.transfer",
    kind: Transfer,
    inputs: [nonce_port],
    outputs: [nonce_transfer_port],
    effect_slots: [],
  })
  reg.register({
    id: "read_policy",
    clause_id: "alg003.read",
    kind: Operation,
    inputs: [],
    outputs: [ct_writer_port],
    effect_slots: [ReadState("policy")],
  })

  let profile = ProtocolProfile::new(
    "profile.seal.v030",
    "prof-seal-v0.3.0",
    ["seal", "commit_publish", "retire_nonce", "transfer_nonce", "read_policy"],
    [
      {
        id: "conv_writer_to_publisher",
        clause_id: "alg001.convert",
        from: ct_writer_port,
        to: ct_pub_port,
      },
    ],
    [
      {
        law_id: "law.read_read_commute",
        left_kind: ReadState("policy"),
        right_kind: ReadState("policy"),
        allow_same_resource: true,
      },
    ],
  )
  (profile, reg)
}
