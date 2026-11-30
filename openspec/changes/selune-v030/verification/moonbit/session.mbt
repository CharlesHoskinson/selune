///|
/// Both fields are canonical identities supplied by the trusted fixture provider.
#derive(Eq, Hash)
pub(all) struct NonceIdentity {
  key : String
  nonce : String
}

///|
#derive(Eq)
pub(all) struct SigningContext {
  suite : String
  session : String
  attempt : Int
  signer : String
  coordinator : String
  message : String
  roster : String
  transcript : String
}

///|
/// The fixture starts after transport authentication and package decoding.
#derive(Eq)
pub(all) struct AuthenticatedPackage {
  context : SigningContext
  sender : String
  recipient : String
  round : Int
  commitment : String
  package_id : String
}

///|
#derive(Eq)
enum Phase {
  Ready
  Reserved
  Committed
  Pending
  Spent
}

///|
#derive(Eq)
enum Operation {
  Reserve
  Publish
  Begin
  Finish
  Restore
}

///|
#derive(Eq)
enum Guard {
  FreshNonce
  DurableReservation
  BoundPackage
  BoundRequest
  StoredRequest
}

///|
priv struct Rule {
  clause_id : String
  from : Phase
  operation : Operation
  to : Phase
  condition : Guard
  requirement : String
}

///|
fn rules() -> Array[Rule] {
  [
    {
      clause_id: "pilot.reserve",
      from: Ready,
      operation: Reserve,
      to: Reserved,
      condition: FreshNonce,
      requirement: "When allocating a nonce for a new attempt, the provider shall reject an identity it has already reserved.",
    },
    {
      clause_id: "pilot.publish",
      from: Reserved,
      operation: Publish,
      to: Committed,
      condition: DurableReservation,
      requirement: "When publishing a commitment, the signer shall have a durable nonce reservation for the attempt.",
    },
    {
      clause_id: "pilot.bind",
      from: Committed,
      operation: Begin,
      to: Pending,
      condition: BoundPackage,
      requirement: "When starting signing, the signer shall accept only a package bound to its expected context, route, round and commitment.",
    },
    {
      clause_id: "pilot.finish",
      from: Pending,
      operation: Finish,
      to: Spent,
      condition: BoundRequest,
      requirement: "When completing signing, the provider shall mark the reservation spent for the bound request before releasing a share.",
    },
    {
      clause_id: "pilot.recover",
      from: Pending,
      operation: Restore,
      to: Pending,
      condition: StoredRequest,
      requirement: "When recovering unresolved signing, the signer shall restore the original request and keep its nonce unavailable for any new signing request.",
    },
  ]
}

///|
pub(all) suberror PilotError {
  ConflictingAlias
  UnknownAlias
  NonceAlreadyReserved
  MissingReservation
  WrongContext
  WrongPackage
  InvalidPhase
}

///|
fn advance(phase : Phase, operation : Operation, condition : Guard) -> Phase raise PilotError {
  for rule in rules() {
    if rule.from == phase && rule.operation == operation && rule.condition == condition {
      return rule.to
    }
  }
  raise InvalidPhase
}

///|
priv struct Entry {
  context : SigningContext
  commitment : String
  phase : Phase
  accepted : AuthenticatedPackage?
}

///|
/// The journal models durable provider state that survives signer reconstruction.
/// Calls are serialized in this fixture.
struct Provider {
  aliases : Map[String, NonceIdentity]
  journal : Map[NonceIdentity, Entry]
}

///|
struct Signer {
  provider : Provider
  nonce : NonceIdentity
  context : SigningContext
}

///|
struct SigningRequest {
  nonce : NonceIdentity
  envelope : AuthenticatedPackage
}

///|
pub fn Provider::new(
  bindings : Array[(String, NonceIdentity)],
) -> Provider raise PilotError {
  let aliases = Map([])
  for binding in bindings {
    let (name, identity) = binding
    match aliases.get(name) {
      Some(previous) if previous != identity => raise ConflictingAlias
      _ => aliases.set(name, identity)
    }
  }
  { aliases, journal: Map([]) }
}

///|
fn Provider::resolve(self : Provider, name : String) -> NonceIdentity? {
  self.aliases.get(name)
}

///|
fn Provider::require_identity(
  self : Provider,
  name : String,
) -> NonceIdentity raise PilotError {
  match self.resolve(name) {
    Some(nonce) => nonce
    None => raise UnknownAlias
  }
}

///|
fn Provider::entry(
  self : Provider,
  nonce : NonceIdentity,
) -> Entry raise PilotError {
  match self.journal.get(nonce) {
    Some(entry) => entry
    None => raise MissingReservation
  }
}

///|
pub fn Provider::reserve(
  self : Provider,
  effect_name : String,
  context : SigningContext,
  commitment : String,
) -> Signer raise PilotError {
  let nonce = self.require_identity(effect_name)
  if self.journal.contains(nonce) {
    raise NonceAlreadyReserved
  }
  let phase = advance(Ready, Reserve, FreshNonce)
  self.journal.set(nonce, { context, commitment, phase, accepted: None })
  { provider: self, nonce, context }
}

///|
pub fn Provider::recover(
  self : Provider,
  effect_name : String,
  context : SigningContext,
) -> Signer raise PilotError {
  let nonce = self.require_identity(effect_name)
  let entry = self.entry(nonce)
  if context != entry.context {
    raise WrongContext
  }
  { provider: self, nonce, context }
}

///|
pub fn Signer::publish(self : Signer) -> Unit raise PilotError {
  let entry = self.provider.entry(self.nonce)
  let phase = advance(entry.phase, Publish, DurableReservation)
  self.provider.journal.set(self.nonce, { ..entry, phase })
}

///|
fn Signer::validate_package(
  self : Signer,
  entry : Entry,
  envelope : AuthenticatedPackage,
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
pub fn Signer::begin(
  self : Signer,
  envelope : AuthenticatedPackage,
) -> SigningRequest raise PilotError {
  let entry = self.provider.entry(self.nonce)
  self.validate_package(entry, envelope)
  let phase = advance(entry.phase, Begin, BoundPackage)
  self.provider.journal.set(self.nonce, { ..entry, phase, accepted: Some(envelope) })
  { nonce: self.nonce, envelope }
}

///|
/// Reconstruct the original request from the journal after loss of volatile state.
pub fn Signer::restore_request(self : Signer) -> SigningRequest raise PilotError {
  let entry = self.provider.entry(self.nonce)
  let _ = advance(entry.phase, Restore, StoredRequest)
  match entry.accepted {
    Some(envelope) => { nonce: self.nonce, envelope }
    _ => raise InvalidPhase
  }
}

///|
/// Reconcile the original request once. Read the recorded share after a lost reply.
pub fn Provider::complete(
  self : Provider,
  request : SigningRequest,
) -> Unit raise PilotError {
  let entry = self.entry(request.nonce)
  if entry.accepted != Some(request.envelope) {
    raise WrongPackage
  }
  let phase = advance(entry.phase, Finish, BoundRequest)
  self.journal.set(request.nonce, { ..entry, phase })
}

///|
/// The fixture returns an opaque share identifier. Recovery can read it again.
pub fn Signer::read_share(
  self : Signer,
  envelope : AuthenticatedPackage,
) -> String? raise PilotError {
  let entry = self.provider.entry(self.nonce)
  self.validate_package(entry, envelope)
  if entry.phase == Spent && entry.accepted == Some(envelope) {
    Some(envelope.package_id)
  } else {
    None
  }
}
