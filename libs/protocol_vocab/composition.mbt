///|
/// ALG-001 (Checked composition boundaries), ALG-002 (Explicit use policy),
/// and ALG-003 (Resolved effects for parallel work).
/// Generalizes the pilot in `openspec/changes/selune-v030/verification/moonbit/protocol.mbt`
/// onto Selune v0.3.0 frozen contract types (`hoskinson/agentic_crypto_types`).

///|
#derive(Eq, Debug)
pub(all) enum WireKind {
  Plaintext
  Key
  Nonce
  Ciphertext
  Commitment
  Share
  Signature
  Transcript
  Receipt
  Authority(String)
  Opaque(String)
}

///|
pub fn WireKind::label(self : WireKind) -> String {
  match self {
    Plaintext => "Plaintext"
    Key => "Key"
    Nonce => "Nonce"
    Ciphertext => "Ciphertext"
    Commitment => "Commitment"
    Share => "Share"
    Signature => "Signature"
    Transcript => "Transcript"
    Receipt => "Receipt"
    Authority(tag) => "Authority(" + tag + ")"
    Opaque(tag) => "Opaque(" + tag + ")"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum UsePolicy {
  Copyable
  Discardable
  OneUse
}

///|
pub fn UsePolicy::label(self : UsePolicy) -> String {
  match self {
    Copyable => "Copyable"
    Discardable => "Discardable"
    OneUse => "OneUse"
  }
}

///|
/// Typed boundary port carrying wire kind, suite, domain, role, context,
/// explicit use policy, and optional authority identity (`ALG-001`, `ALG-002`).
#derive(Eq, Debug)
pub(all) struct Port {
  wire : WireKind
  suite : @ct.CryptoSuite
  domain : String
  role : String
  context : String
  use_policy : UsePolicy
  authority_id : String?
}

///|
pub fn Port::canonical_string(self : Port) -> String {
  let enc = CanonicalEncoder::new("port")
  enc.field("wire", self.wire.label())
  enc.field("suite", suite_label(self.suite))
  enc.field("domain", self.domain)
  enc.field("role", self.role)
  enc.field("context", self.context)
  enc.field("policy", self.use_policy.label())
  enc.field(
    "auth",
    match self.authority_id {
      Some(a) => "some:" + a
      None => "none"
    },
  )
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) enum EffectKind {
  ReserveNonce
  WriteState(String)
  ReadState(String)
  ProviderAction(String)
}

///|
pub fn EffectKind::label(self : EffectKind) -> String {
  match self {
    ReserveNonce => "ReserveNonce"
    WriteState(ns) => "WriteState(" + ns + ")"
    ReadState(ns) => "ReadState(" + ns + ")"
    ProviderAction(act) => "ProviderAction(" + act + ")"
  }
}

///|
#derive(Eq, Debug)
pub(all) enum PhysicalResource {
  NonceRes(@ct.NonceIdentity)
  StateKeyRes(String)
  ProviderSlotRes(String, String)
}

///|
pub fn PhysicalResource::canonical_string(self : PhysicalResource) -> String {
  let enc = CanonicalEncoder::new("phys-res")
  match self {
    NonceRes(n) => {
      enc.field("kind", "nonce")
      enc.field("id", nonce_identity_key(n))
    }
    StateKeyRes(k) => {
      enc.field("kind", "state")
      enc.field("key", k)
    }
    ProviderSlotRes(provider, slot) => {
      enc.field("kind", "slot")
      enc.field("provider", provider)
      enc.field("slot", slot)
    }
  }
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) struct DeclaredEffect {
  alias_name : String
  kind : EffectKind
}

///|
#derive(Eq, Debug)
pub(all) struct ResolvedEffect {
  alias_name : String
  kind : EffectKind
  resource : PhysicalResource
}

///|
#derive(Eq, Debug)
pub(all) enum PrimitiveKind {
  Operation
  Consume
  Transfer
  AuthorizedRetire
}

///|
pub fn PrimitiveKind::label(self : PrimitiveKind) -> String {
  match self {
    Operation => "Operation"
    Consume => "Consume"
    Transfer => "Transfer"
    AuthorizedRetire => "AuthorizedRetire"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PrimitiveDecl {
  id : String
  clause_id : String
  kind : PrimitiveKind
  inputs : Array[Port]
  outputs : Array[Port]
  effect_slots : Array[EffectKind]
}

///|
/// Explicit profile-permitted conversion between role, suite, domain, or context (`ALG-001`).
#derive(Eq, Debug)
pub(all) struct ConversionDecl {
  id : String
  clause_id : String
  from : Port
  to : Port
}

///|
/// Profile rule authorizing parallel composition of specific effect kinds on a shared resource (`ALG-003`).
#derive(Eq, Debug)
pub(all) struct ParallelEffectRule {
  law_id : String
  left_kind : EffectKind
  right_kind : EffectKind
  allow_same_resource : Bool
}

///|
pub struct PrimitiveRegistry {
  revision : String
  primitives : Map[String, PrimitiveDecl]
}

///|
pub fn PrimitiveRegistry::new(revision : String) -> PrimitiveRegistry {
  { revision, primitives: Map([]) }
}

///|
pub fn PrimitiveRegistry::register(
  self : PrimitiveRegistry,
  decl : PrimitiveDecl,
) -> Unit {
  self.primitives.set(decl.id, decl)
}

///|
pub fn PrimitiveRegistry::lookup(
  self : PrimitiveRegistry,
  id : String,
) -> PrimitiveDecl? {
  self.primitives.get(id)
}

///|
pub fn PrimitiveRegistry::digest(self : PrimitiveRegistry) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("primitive-registry")
  enc.field("revision", self.revision)
  let keys : Array[String] = []
  self.primitives.each(fn(k, _v) { keys.push(k) })
  for k in sort_strings(keys) {
    match self.primitives.get(k) {
      Some(p) => {
        enc.field("key", k)
        enc.field("id", p.id)
        enc.field("clause", p.clause_id)
        enc.field("kind", p.kind.label())
        enc.list_field("in", p.inputs.map(fn(pt) { pt.canonical_string() }))
        enc.list_field("out", p.outputs.map(fn(pt) { pt.canonical_string() }))
        enc.list_field("fx", p.effect_slots.map(fn(ek) { ek.label() }))
      }
      None => ()
    }
  }
  enc.digest()
}

///|
pub struct ProtocolProfile {
  profile_id : String
  revision : String
  allowed_primitives : Array[String]
  conversions : Map[String, ConversionDecl]
  parallel_rules : Array[ParallelEffectRule]
  ceiling : @ct.ResourceCeiling
}

///|
pub fn ProtocolProfile::new(
  profile_id : String,
  revision : String,
  allowed_primitives : Array[String],
  conversions : Array[ConversionDecl],
  parallel_rules : Array[ParallelEffectRule],
  ceiling? : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> ProtocolProfile raise VocabError {
  // RB-28 defect 3: a profile rule may NEVER authorize two parallel ReserveNonce effects on one physical nonce
  for rule in parallel_rules {
    if rule.allow_same_resource &&
      rule.left_kind == ReserveNonce &&
      rule.right_kind == ReserveNonce {
      raise ForbiddenParallelRule(rule.law_id)
    }
  }
  let conv_map : Map[String, ConversionDecl] = Map([])
  for c in conversions {
    conv_map.set(c.id, c)
  }
  {
    profile_id,
    revision,
    allowed_primitives,
    conversions: conv_map,
    parallel_rules,
    ceiling,
  }
}

///|
pub fn ProtocolProfile::allows_primitive(
  self : ProtocolProfile,
  id : String,
) -> Bool {
  self.allowed_primitives.contains(id)
}

///|
pub fn ProtocolProfile::lookup_conversion(
  self : ProtocolProfile,
  id : String,
) -> ConversionDecl? {
  self.conversions.get(id)
}

///|
pub fn ProtocolProfile::authorizes_shared_resource(
  self : ProtocolProfile,
  left : EffectKind,
  right : EffectKind,
) -> String? {
  if left == ReserveNonce && right == ReserveNonce {
    return None
  }
  for rule in self.parallel_rules {
    if rule.allow_same_resource &&
      ((rule.left_kind == left && rule.right_kind == right) ||
        (rule.left_kind == right && rule.right_kind == left)) {
      return Some(rule.law_id)
    }
  }
  None
}

///|
pub fn ProtocolProfile::digest(self : ProtocolProfile) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("protocol-profile")
  enc.field("profile_id", self.profile_id)
  enc.field("revision", self.revision)
  enc.list_field("allowed", sort_strings(self.allowed_primitives))
  let conv_keys : Array[String] = []
  self.conversions.each(fn(k, _v) { conv_keys.push(k) })
  for k in sort_strings(conv_keys) {
    match self.conversions.get(k) {
      Some(c) => {
        enc.field("conv_key", k)
        enc.field("conv_id", c.id)
        enc.field("conv_clause", c.clause_id)
        enc.field("conv_from", c.from.canonical_string())
        enc.field("conv_to", c.to.canonical_string())
      }
      None => ()
    }
  }
  for r in self.parallel_rules {
    enc.field("law", r.law_id)
    enc.field("lk", r.left_kind.label())
    enc.field("rk", r.right_kind.label())
    enc.bool_field("allow_same", r.allow_same_resource)
  }
  enc.int_field("ceil_items", self.ceiling.max_items)
  enc.int_field("ceil_bytes", self.ceiling.max_bytes)
  enc.int_field("ceil_depth", self.ceiling.max_depth)
  enc.int_field("ceil_snaps", self.ceiling.max_snapshots)
  enc.int64_field("ceil_work", self.ceiling.max_work_units)
  enc.int64_field("ceil_gas", self.ceiling.max_gas)
  enc.digest()
}

///|
/// Algebraic protocol term AST supporting `Seq`, `Tensor`, `Swap`, `Copy`, `Drop`,
/// profile-checked `Step` and `Convert`, plus branching terminal paths for `ALG-002`.
#derive(Eq, Debug)
pub(all) enum ProtocolTerm {
  Unit
  Identity(Port)
  Step(String, Array[String])
  Convert(String)
  Seq(ProtocolTerm, ProtocolTerm)
  Tensor(ProtocolTerm, ProtocolTerm)
  Swap(Port, Port)
  Copy(Port)
  Drop(Port)
  Branch(String, ProtocolTerm, ProtocolTerm)
}

///|
#derive(Eq, Debug)
pub(all) enum BoundaryMismatchReason {
  ArityMismatch(Int, Int)
  WireMismatch(Int, WireKind, WireKind)
  RoleMismatch(Int, String, String)
  SuiteMismatch(Int, @ct.CryptoSuite, @ct.CryptoSuite)
  DomainMismatch(Int, String, String)
  ContextMismatch(Int, String, String)
  UsePolicyMismatch(Int, UsePolicy, UsePolicy)
  AuthorityMismatch(Int, String?, String?)
}

///|
pub(all) suberror VocabError {
  UnresolvedPrimitive(String)
  DisallowedPrimitive(String, String)
  UndeclaredConversion(String)
  EffectArityMismatch(String, Int, Int)
  EffectResourceTypeMismatch(String, EffectKind, PhysicalResource)
  ForbiddenParallelRule(String)
  BoundaryMismatch(BoundaryMismatchReason)
  ForbiddenCopy(Port)
  ForbiddenDrop(Port)
  UnconsumedAuthority(String, Port)
  DuplicateOneUseAuthority(String)
  UnresolvedEffect(String)
  ConflictingAlias(String)
  ConflictingEffects(String, String, PhysicalResource)
  NonceAlreadyReserved(@ct.NonceIdentity)
  TooDeep(Int)
  InvalidPath(String)
}

///|
pub fn VocabError::protocol_error_code(
  self : VocabError,
) -> @ct.ProtocolErrorCode {
  match self {
    BoundaryMismatch(_)
    | EffectArityMismatch(_, _, _)
    | EffectResourceTypeMismatch(_, _, _) =>
      @ct.ProtocolErrorCode::BoundaryMismatch
    UnresolvedPrimitive(_)
    | DisallowedPrimitive(_, _)
    | UndeclaredConversion(_)
    | ForbiddenParallelRule(_) => @ct.ProtocolErrorCode::ForbiddenCapability
    ForbiddenCopy(_) | ForbiddenDrop(_) | UnconsumedAuthority(_, _) | DuplicateOneUseAuthority(_) =>
      @ct.ProtocolErrorCode::UnauthorizedOperation
    UnresolvedEffect(_) => @ct.ProtocolErrorCode::UnresolvedProviderOutcome
    ConflictingAlias(_) | ConflictingEffects(_, _, _) =>
      @ct.ProtocolErrorCode::ConflictDetected
    NonceAlreadyReserved(_) => @ct.ProtocolErrorCode::NonceAlreadyReserved
    TooDeep(_) => @ct.ProtocolErrorCode::DepthLimitExceeded
    InvalidPath(_) => @ct.ProtocolErrorCode::InvalidEncoding
  }
}

///|
#derive(Eq, Debug)
pub(all) struct TerminalPath {
  path_id : String
  outputs : Array[Port]
  consumed_authorities : Array[String]
  retired_authorities : Array[String]
  transferred_authorities : Array[String]
  minted_authorities : Array[String]
}

///|
#derive(Eq, Debug)
pub(all) struct CheckedProtocol {
  protocol_id : String
  profile_id : String
  profile_revision : String
  profile_digest : @ct.Digest32
  registry_revision : String
  registry_digest : @ct.Digest32
  inputs : Array[Port]
  outputs : Array[Port]
  declared_effects : Array[DeclaredEffect]
  clause_ids : Array[String]
  terminal_paths : Array[TerminalPath]
  description_digest : @ct.Digest32
}

///|
pub fn CheckedProtocol::arity(self : CheckedProtocol) -> (Int, Int) {
  (self.inputs.length(), self.outputs.length())
}

///|
#derive(Eq, Debug)
pub(all) struct BoundProtocol {
  checked : CheckedProtocol
  resolved_effects : Array[ResolvedEffect]
  authorized_shared_laws : Array[String]
  binding_digest : @ct.Digest32
}

///|
pub fn BoundProtocol::arity(self : BoundProtocol) -> (Int, Int) {
  self.checked.arity()
}

///|
/// Provider-side resource binding and durable physical nonce reservation table (`ALG-003`, `seal.admit`, `seal.reserve`).
pub struct EffectProvider {
  provider_id : String
  aliases : Map[String, PhysicalResource]
  reserved_nonces : Map[String, String]
}

///|
fn canonicalize_resource(res : PhysicalResource) -> PhysicalResource {
  match res {
    NonceRes(n) =>
      NonceRes({ ..n, nonce_hex: canonicalize_hex_lower(n.nonce_hex) })
    other => other
  }
}

///|
pub fn EffectProvider::new(
  provider_id : String,
  bindings : Array[(String, PhysicalResource)],
) -> EffectProvider raise VocabError {
  let aliases : Map[String, PhysicalResource] = Map([])
  for pair in bindings {
    let (alias_name, raw_res) = pair
    let resource = canonicalize_resource(raw_res)
    match aliases.get(alias_name) {
      Some(existing) if existing != resource => raise ConflictingAlias(alias_name)
      _ => aliases.set(alias_name, resource)
    }
  }
  { provider_id, aliases, reserved_nonces: Map([]) }
}

///|
pub fn EffectProvider::bind_alias(
  self : EffectProvider,
  alias_name : String,
  resource : PhysicalResource,
) -> Unit raise VocabError {
  let canon = canonicalize_resource(resource)
  match self.aliases.get(alias_name) {
    Some(existing) if existing != canon => raise ConflictingAlias(alias_name)
    _ => self.aliases.set(alias_name, canon)
  }
}

///|
pub fn EffectProvider::resolve(
  self : EffectProvider,
  alias_name : String,
) -> PhysicalResource? {
  self.aliases.get(alias_name)
}

///|
pub fn EffectProvider::is_nonce_reserved(
  self : EffectProvider,
  nonce : @ct.NonceIdentity,
) -> Bool {
  self.reserved_nonces.contains(nonce_identity_key(nonce))
}

///|
pub fn EffectProvider::reserve_nonce(
  self : EffectProvider,
  nonce : @ct.NonceIdentity,
  request_id : String,
) -> Unit raise VocabError {
  let k = nonce_identity_key(nonce)
  if self.reserved_nonces.contains(k) {
    raise NonceAlreadyReserved(nonce)
  }
  self.reserved_nonces.set(k, request_id)
}

///|
/// Simulate durable provider recovery / key reimport: aliases may be rebound to new handles
/// while the physical nonce history MUST remain intact (`seal.reserve`).
pub fn EffectProvider::restart_with_reimported_aliases(
  self : EffectProvider,
  new_bindings : Array[(String, PhysicalResource)],
) -> EffectProvider raise VocabError {
  let fresh = EffectProvider::new(self.provider_id, new_bindings)
  self.reserved_nonces.each(fn(k, v) { fresh.reserved_nonces.set(k, v) })
  fresh
}

///|
fn check_port_boundary(
  expected : Array[Port],
  actual : Array[Port],
) -> Unit raise VocabError {
  if expected.length() != actual.length() {
    raise BoundaryMismatch(ArityMismatch(expected.length(), actual.length()))
  }
  for i = 0; i < expected.length(); i = i + 1 {
    let l = expected[i]
    let r = actual[i]
    if l.wire != r.wire {
      raise BoundaryMismatch(WireMismatch(i, l.wire, r.wire))
    }
    if l.role != r.role {
      raise BoundaryMismatch(RoleMismatch(i, l.role, r.role))
    }
    if l.suite != r.suite {
      raise BoundaryMismatch(SuiteMismatch(i, l.suite, r.suite))
    }
    if l.domain != r.domain {
      raise BoundaryMismatch(DomainMismatch(i, l.domain, r.domain))
    }
    if l.context != r.context {
      raise BoundaryMismatch(ContextMismatch(i, l.context, r.context))
    }
    if l.use_policy != r.use_policy {
      raise BoundaryMismatch(UsePolicyMismatch(i, l.use_policy, r.use_policy))
    }
    if l.authority_id != r.authority_id {
      raise BoundaryMismatch(AuthorityMismatch(i, l.authority_id, r.authority_id))
    }
  }
}

///|
priv struct ElabState {
  inputs : Array[Port]
  outputs : Array[Port]
  input_authorities : Array[String]
  declared_effects : Array[DeclaredEffect]
  resolved_effects : Array[ResolvedEffect]
  authorized_laws : Array[String]
  clause_ids : Array[String]
  terminal_paths : Array[TerminalPath]
}

///|
fn push_unique_str(dst : Array[String], val : String) -> Unit {
  if val.length() > 0 && !dst.contains(val) {
    dst.push(val)
  }
}

///|
/// Merge two authority multisets, rejecting any duplicate one-use authority identity (`RB-28`).
fn merge_disjoint_authorities(
  left : Array[String],
  right : Array[String],
) -> Array[String] raise VocabError {
  let out = left.copy()
  for a in right {
    if out.contains(a) {
      raise DuplicateOneUseAuthority(a)
    }
    out.push(a)
  }
  out
}

///|
/// Derive a per-instance nonce scope suffix when a step binds a `ReserveNonce` effect so
/// two instances of the same primitive on distinct physical nonces get distinct authority IDs (`RB-28`).
fn step_instance_scope(
  declared : Array[DeclaredEffect],
  resolved : Array[ResolvedEffect],
) -> String? {
  for re in resolved {
    match (re.kind, re.resource) {
      (ReserveNonce, NonceRes(n)) => return Some("phys:" + nonce_identity_key(n))
      _ => ()
    }
  }
  for de in declared {
    if de.kind == ReserveNonce {
      return Some("alias:" + de.alias_name)
    }
  }
  None
}

///|
/// Collect one-use authority identities from `ports` as a strict multiset, optionally
/// scoped by a per-instance nonce binding (`RB-28`). Rejects intra-port duplicates.
fn derive_one_use_auth_ids(
  ports : Array[Port],
  instance_scope : String?,
) -> Array[String] raise VocabError {
  let out : Array[String] = []
  for p in ports {
    if p.use_policy == OneUse {
      let auth_opt : String? = match (p.authority_id, instance_scope) {
        (Some(base), Some(sfx)) => Some(base + "@" + sfx)
        (Some(base), None) => Some(base)
        (None, Some(sfx)) => Some("nonce@" + sfx)
        (None, None) => None
      }
      match auth_opt {
        Some(a) => {
          if out.contains(a) {
            raise DuplicateOneUseAuthority(a)
          }
          out.push(a)
        }
        None => ()
      }
    }
  }
  out
}

///|
fn canonical_term_string(term : ProtocolTerm) -> String {
  let enc = CanonicalEncoder::new("term")
  match term {
    Unit => enc.field("op", "Unit")
    Identity(p) => {
      enc.field("op", "Identity")
      enc.field("p", p.canonical_string())
    }
    Step(id, aliases) => {
      enc.field("op", "Step")
      enc.field("id", id)
      enc.list_field("aliases", aliases)
    }
    Convert(id) => {
      enc.field("op", "Convert")
      enc.field("id", id)
    }
    Seq(l, r) => {
      enc.field("op", "Seq")
      enc.field("l", canonical_term_string(l))
      enc.field("r", canonical_term_string(r))
    }
    Tensor(l, r) => {
      enc.field("op", "Tensor")
      enc.field("l", canonical_term_string(l))
      enc.field("r", canonical_term_string(r))
    }
    Swap(a, b) => {
      enc.field("op", "Swap")
      enc.field("a", a.canonical_string())
      enc.field("b", b.canonical_string())
    }
    Copy(p) => {
      enc.field("op", "Copy")
      enc.field("p", p.canonical_string())
    }
    Drop(p) => {
      enc.field("op", "Drop")
      enc.field("p", p.canonical_string())
    }
    Branch(label, a, b) => {
      enc.field("op", "Branch")
      enc.field("label", label)
      enc.field("a", canonical_term_string(a))
      enc.field("b", canonical_term_string(b))
    }
  }
  enc.to_string()
}

///|
fn elaborate_inner(
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
  provider : EffectProvider?,
  remaining_depth : Int,
) -> ElabState raise VocabError {
  if remaining_depth <= 0 {
    raise TooDeep(profile.ceiling.max_depth)
  }
  match term {
    Unit =>
      {
        inputs: [],
        outputs: [],
        input_authorities: [],
        declared_effects: [],
        resolved_effects: [],
        authorized_laws: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "root",
            outputs: [],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    Identity(p) =>
      {
        inputs: [p],
        outputs: [p],
        input_authorities: derive_one_use_auth_ids([p], None),
        declared_effects: [],
        resolved_effects: [],
        authorized_laws: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "root",
            outputs: [p],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    Step(prim_id, aliases) => {
      let decl = match registry.lookup(prim_id) {
        Some(d) => d
        None => raise UnresolvedPrimitive(prim_id)
      }
      if !profile.allows_primitive(prim_id) {
        raise DisallowedPrimitive(prim_id, profile.profile_id)
      }
      if aliases.length() != decl.effect_slots.length() {
        raise EffectArityMismatch(
          prim_id,
          decl.effect_slots.length(),
          aliases.length(),
        )
      }
      let declared : Array[DeclaredEffect] = []
      let resolved : Array[ResolvedEffect] = []
      for i = 0; i < aliases.length(); i = i + 1 {
        let alias_name = aliases[i]
        let kind = decl.effect_slots[i]
        declared.push({ alias_name, kind })
        match provider {
          Some(prov) =>
            match prov.resolve(alias_name) {
              Some(res) => {
                match (kind, res) {
                  (ReserveNonce, NonceRes(n)) =>
                    if prov.is_nonce_reserved(n) {
                      raise NonceAlreadyReserved(n)
                    }
                  (ReserveNonce, _) =>
                    raise EffectResourceTypeMismatch(alias_name, kind, res)
                  _ => ()
                }
                resolved.push({ alias_name, kind, resource: res })
              }
              None => raise UnresolvedEffect(alias_name)
            }
          None => ()
        }
      }
      let scope = step_instance_scope(declared, resolved)
      let in_auth = derive_one_use_auth_ids(decl.inputs, scope)
      let out_auth = derive_one_use_auth_ids(decl.outputs, scope)
      let consumed : Array[String] = []
      let retired : Array[String] = []
      let transferred : Array[String] = []
      let minted : Array[String] = []
      match decl.kind {
        AuthorizedRetire =>
          for a in in_auth {
            retired.push(a)
          }
        Transfer => {
          for a in out_auth {
            transferred.push(a)
            if !in_auth.contains(a) {
              minted.push(a)
            }
          }
          for a in in_auth {
            if !out_auth.contains(a) {
              consumed.push(a)
            }
          }
        }
        Operation | Consume => {
          for a in in_auth {
            if !out_auth.contains(a) {
              consumed.push(a)
            }
          }
          for a in out_auth {
            if !in_auth.contains(a) {
              minted.push(a)
            }
          }
        }
      }
      let clauses : Array[String] = []
      push_unique_str(clauses, decl.clause_id)
      {
        inputs: decl.inputs.copy(),
        outputs: decl.outputs.copy(),
        input_authorities: in_auth,
        declared_effects: declared,
        resolved_effects: resolved,
        authorized_laws: [],
        clause_ids: clauses,
        terminal_paths: [
          {
            path_id: "step:" + prim_id,
            outputs: decl.outputs.copy(),
            consumed_authorities: consumed,
            retired_authorities: retired,
            transferred_authorities: transferred,
            minted_authorities: minted,
          },
        ],
      }
    }
    Convert(conv_id) => {
      let conv = match profile.lookup_conversion(conv_id) {
        Some(c) => c
        None => raise UndeclaredConversion(conv_id)
      }
      // Conversions strictly preserve use_policy and authority_id (cannot weaken or forge OneUse; RB-28)
      if conv.from.use_policy != conv.to.use_policy {
        raise BoundaryMismatch(
          UsePolicyMismatch(0, conv.from.use_policy, conv.to.use_policy),
        )
      }
      if conv.from.authority_id != conv.to.authority_id {
        raise BoundaryMismatch(
          AuthorityMismatch(0, conv.from.authority_id, conv.to.authority_id),
        )
      }
      let clauses : Array[String] = []
      push_unique_str(clauses, conv.clause_id)
      let in_auth = derive_one_use_auth_ids([conv.from], None)
      let transferred = derive_one_use_auth_ids([conv.to], None)
      {
        inputs: [conv.from],
        outputs: [conv.to],
        input_authorities: in_auth,
        declared_effects: [],
        resolved_effects: [],
        authorized_laws: [],
        clause_ids: clauses,
        terminal_paths: [
          {
            path_id: "convert:" + conv_id,
            outputs: [conv.to],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: transferred,
            minted_authorities: [],
          },
        ],
      }
    }
    Swap(a, b) =>
      {
        inputs: [a, b],
        outputs: [b, a],
        input_authorities: derive_one_use_auth_ids([a, b], None),
        declared_effects: [],
        resolved_effects: [],
        authorized_laws: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "swap",
            outputs: [b, a],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    Copy(p) => {
      if p.use_policy != Copyable {
        raise ForbiddenCopy(p)
      }
      {
        inputs: [p],
        outputs: [p, p],
        input_authorities: [],
        declared_effects: [],
        resolved_effects: [],
        authorized_laws: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "copy",
            outputs: [p, p],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    }
    Drop(p) => {
      if p.use_policy == OneUse {
        raise ForbiddenDrop(p)
      }
      {
        inputs: [p],
        outputs: [],
        input_authorities: [],
        declared_effects: [],
        resolved_effects: [],
        authorized_laws: [],
        clause_ids: [],
        terminal_paths: [
          {
            path_id: "drop",
            outputs: [],
            consumed_authorities: [],
            retired_authorities: [],
            transferred_authorities: [],
            minted_authorities: [],
          },
        ],
      }
    }
    Seq(left, right) => {
      let l = elaborate_inner(
        left,
        profile,
        registry,
        provider,
        remaining_depth - 1,
      )
      let r = elaborate_inner(
        right,
        profile,
        registry,
        provider,
        remaining_depth - 1,
      )
      for lp in l.terminal_paths {
        check_port_boundary(lp.outputs, r.inputs)
      }
      check_port_boundary(l.outputs, r.inputs)
      // Even sequentially, two ReserveNonce effects resolving to the same physical nonce conflict
      if provider is Some(_) {
        for le in l.resolved_effects {
          match (le.kind, le.resource) {
            (ReserveNonce, NonceRes(ln)) =>
              for re in r.resolved_effects {
                match (re.kind, re.resource) {
                  (ReserveNonce, NonceRes(rn)) =>
                    if nonce_identity_key(ln) == nonce_identity_key(rn) {
                      raise ConflictingEffects(
                        le.alias_name,
                        re.alias_name,
                        NonceRes(ln),
                      )
                    }
                  _ => ()
                }
              }
            _ => ()
          }
        }
      }
      let clauses = l.clause_ids.copy()
      for c in r.clause_ids {
        push_unique_str(clauses, c)
      }
      let laws = l.authorized_laws.copy()
      for law in r.authorized_laws {
        push_unique_str(laws, law)
      }
      let paths : Array[TerminalPath] = []
      for lp in l.terminal_paths {
        for rp in r.terminal_paths {
          // Multiset authority check: no authority may be spent/retired or minted twice on one path
          let lp_spent = merge_disjoint_authorities(
            lp.consumed_authorities,
            lp.retired_authorities,
          )
          let rp_spent = merge_disjoint_authorities(
            rp.consumed_authorities,
            rp.retired_authorities,
          )
          let _ = merge_disjoint_authorities(lp_spent, rp_spent)
          let cons = merge_disjoint_authorities(
            lp.consumed_authorities,
            rp.consumed_authorities,
          )
          let ret = merge_disjoint_authorities(
            lp.retired_authorities,
            rp.retired_authorities,
          )
          let minted = merge_disjoint_authorities(
            lp.minted_authorities,
            rp.minted_authorities,
          )
          let xfer = lp.transferred_authorities.copy()
          for a in rp.transferred_authorities {
            push_unique_str(xfer, a)
          }
          paths.push({
            path_id: lp.path_id + ";" + rp.path_id,
            outputs: rp.outputs.copy(),
            consumed_authorities: cons,
            retired_authorities: ret,
            transferred_authorities: xfer,
            minted_authorities: minted,
          })
        }
      }
      {
        inputs: l.inputs,
        outputs: r.outputs,
        input_authorities: l.input_authorities,
        declared_effects: l.declared_effects + r.declared_effects,
        resolved_effects: l.resolved_effects + r.resolved_effects,
        authorized_laws: laws,
        clause_ids: clauses,
        terminal_paths: paths,
      }
    }
    Tensor(left, right) => {
      let l = elaborate_inner(
        left,
        profile,
        registry,
        provider,
        remaining_depth - 1,
      )
      let r = elaborate_inner(
        right,
        profile,
        registry,
        provider,
        remaining_depth - 1,
      )
      // Reject duplicate OneUse authority ID across parallel inputs (using per-instance derived IDs)
      let combined_in_auth = merge_disjoint_authorities(
        l.input_authorities,
        r.input_authorities,
      )
      let laws = l.authorized_laws.copy()
      for law in r.authorized_laws {
        push_unique_str(laws, law)
      }
      match provider {
        Some(_) =>
          // ALG-003: Check resolved physical resources for every parallel pair
          for le in l.resolved_effects {
            for re in r.resolved_effects {
              if le.resource.canonical_string() ==
                re.resource.canonical_string() {
                match profile.authorizes_shared_resource(le.kind, re.kind) {
                  Some(law_id) => push_unique_str(laws, law_id)
                  None =>
                    raise ConflictingEffects(
                      le.alias_name,
                      re.alias_name,
                      le.resource,
                    )
                }
              }
            }
          }
        None =>
          // Symbolic pre-check: reject identical alias names without authorizing rule
          for le in l.declared_effects {
            for re in r.declared_effects {
              if le.alias_name == re.alias_name {
                match profile.authorizes_shared_resource(le.kind, re.kind) {
                  Some(law_id) => push_unique_str(laws, law_id)
                  None =>
                    raise ConflictingEffects(
                      le.alias_name,
                      re.alias_name,
                      StateKeyRes("alias:" + le.alias_name),
                    )
                }
              }
            }
          }
      }
      let clauses = l.clause_ids.copy()
      for c in r.clause_ids {
        push_unique_str(clauses, c)
      }
      let paths : Array[TerminalPath] = []
      for lp in l.terminal_paths {
        for rp in r.terminal_paths {
          // Multiset authority check across parallel composition paths (RB-28)
          let lp_spent = merge_disjoint_authorities(
            lp.consumed_authorities,
            lp.retired_authorities,
          )
          let rp_spent = merge_disjoint_authorities(
            rp.consumed_authorities,
            rp.retired_authorities,
          )
          let _ = merge_disjoint_authorities(lp_spent, rp_spent)
          let cons = merge_disjoint_authorities(
            lp.consumed_authorities,
            rp.consumed_authorities,
          )
          let ret = merge_disjoint_authorities(
            lp.retired_authorities,
            rp.retired_authorities,
          )
          let minted = merge_disjoint_authorities(
            lp.minted_authorities,
            rp.minted_authorities,
          )
          let xfer = merge_disjoint_authorities(
            lp.transferred_authorities,
            rp.transferred_authorities,
          )
          paths.push({
            path_id: lp.path_id + "||" + rp.path_id,
            outputs: lp.outputs + rp.outputs,
            consumed_authorities: cons,
            retired_authorities: ret,
            transferred_authorities: xfer,
            minted_authorities: minted,
          })
        }
      }
      {
        inputs: l.inputs + r.inputs,
        outputs: l.outputs + r.outputs,
        input_authorities: combined_in_auth,
        declared_effects: l.declared_effects + r.declared_effects,
        resolved_effects: l.resolved_effects + r.resolved_effects,
        authorized_laws: laws,
        clause_ids: clauses,
        terminal_paths: paths,
      }
    }
    Branch(label, arm_a, arm_b) => {
      let a = elaborate_inner(
        arm_a,
        profile,
        registry,
        provider,
        remaining_depth - 1,
      )
      let b = elaborate_inner(
        arm_b,
        profile,
        registry,
        provider,
        remaining_depth - 1,
      )
      check_port_boundary(a.inputs, b.inputs)
      let clauses = a.clause_ids.copy()
      for c in b.clause_ids {
        push_unique_str(clauses, c)
      }
      let laws = a.authorized_laws.copy()
      for law in b.authorized_laws {
        push_unique_str(laws, law)
      }
      let paths : Array[TerminalPath] = []
      for ap in a.terminal_paths {
        paths.push({ ..ap, path_id: label + ".left/" + ap.path_id })
      }
      for bp in b.terminal_paths {
        paths.push({ ..bp, path_id: label + ".right/" + bp.path_id })
      }
      {
        inputs: a.inputs,
        outputs: a.outputs,
        input_authorities: a.input_authorities,
        declared_effects: a.declared_effects + b.declared_effects,
        resolved_effects: a.resolved_effects + b.resolved_effects,
        authorized_laws: laws,
        clause_ids: clauses,
        terminal_paths: paths,
      }
    }
  }
}

///|
fn build_checked_protocol(
  protocol_id : String,
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
  st : ElabState,
) -> CheckedProtocol {
  let profile_digest = profile.digest()
  let registry_digest = registry.digest()
  let enc = CanonicalEncoder::new("checked-protocol")
  enc.field("protocol_id", protocol_id)
  enc.field("profile_id", profile.profile_id)
  enc.field("profile_digest", profile_digest.to_hex())
  enc.field("registry_digest", registry_digest.to_hex())
  enc.field("term", canonical_term_string(term))
  {
    protocol_id,
    profile_id: profile.profile_id,
    profile_revision: profile.revision,
    profile_digest,
    registry_revision: registry.revision,
    registry_digest,
    inputs: st.inputs,
    outputs: st.outputs,
    declared_effects: st.declared_effects,
    clause_ids: st.clause_ids,
    terminal_paths: st.terminal_paths,
    description_digest: enc.digest(),
  }
}

///|
/// Elaborate an open or composable protocol term against a pinned profile & registry (`ALG-001`, `ALG-002`).
pub fn elaborate(
  protocol_id : String,
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
) -> CheckedProtocol raise VocabError {
  let st = elaborate_inner(
    term,
    profile,
    registry,
    None,
    profile.ceiling.max_depth,
  )
  build_checked_protocol(protocol_id, term, profile, registry, st)
}

///|
/// Validate `ALG-002` terminal-path port use: every `OneUse` authority on EVERY modeled terminal path
/// must be consumed, explicitly retired by an authorized primitive, or appear in `allowed_transfers`.
pub fn validate_terminal_use(
  checked : CheckedProtocol,
  allowed_transfers : Array[Port],
) -> Unit raise VocabError {
  if checked.terminal_paths.is_empty() {
    raise InvalidPath("checked protocol has no terminal paths")
  }
  for path in checked.terminal_paths {
    for out_port in path.outputs {
      if out_port.use_policy == OneUse && !allowed_transfers.contains(out_port) {
        raise UnconsumedAuthority(path.path_id, out_port)
      }
    }
  }
}

///|
/// Resolve all declared effects against a live `EffectProvider`, verify parallel admissibility (`ALG-003`),
/// validate terminal use policies (`ALG-002`), and atomically reserve all admitted physical nonces (`RB-28`)
/// before returning a `BoundProtocol`.
pub fn EffectProvider::admit_protocol(
  self : EffectProvider,
  protocol_id : String,
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
  allowed_transfers? : Array[Port] = [],
) -> BoundProtocol raise VocabError {
  let st = elaborate_inner(
    term,
    profile,
    registry,
    Some(self),
    profile.ceiling.max_depth,
  )
  let checked = build_checked_protocol(protocol_id, term, profile, registry, st)
  validate_terminal_use(checked, allowed_transfers)

  // Collect all physical nonces to reserve; fail closed if any ReserveNonce slot is non-NonceRes!
  let pending_keys : Array[String] = []
  for re in st.resolved_effects {
    match (re.kind, re.resource) {
      (ReserveNonce, NonceRes(n)) => {
        let k = nonce_identity_key(n)
        if self.reserved_nonces.contains(k) {
          raise NonceAlreadyReserved(n)
        }
        if !pending_keys.contains(k) {
          pending_keys.push(k)
        }
      }
      (ReserveNonce, _) =>
        raise EffectResourceTypeMismatch(re.alias_name, re.kind, re.resource)
      _ => ()
    }
  }
  // Atomic commit: only mutates provider reservation history after ALL checks pass
  for i = 0; i < pending_keys.length(); i = i + 1 {
    self.reserved_nonces.set(pending_keys[i], protocol_id)
  }

  let enc = CanonicalEncoder::new("bound-protocol")
  enc.field("provider_id", self.provider_id)
  enc.field("checked_digest", checked.description_digest.to_hex())
  for re in st.resolved_effects {
    enc.field("alias", re.alias_name)
    enc.field("kind", re.kind.label())
    enc.field("res", re.resource.canonical_string())
  }
  enc.list_field("laws", sort_strings(st.authorized_laws))
  {
    checked,
    resolved_effects: st.resolved_effects,
    authorized_shared_laws: st.authorized_laws,
    binding_digest: enc.digest(),
  }
}
