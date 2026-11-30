///|
/// ALG-006 (Interpreted protocol semantics & rewrite law gating) and
/// ALG-007 (Separated deterministic evaluation, current-view journal admission,
/// and uncertain native provider reconciliation).

///|
#derive(Eq, Debug)
pub(all) enum SemValue {
  VUnit
  VInt(Int64)
  VBool(Bool)
  VStr(String)
  VDigest(@ct.Digest32)
  VPair(SemValue, SemValue)
  VList(Array[SemValue])
}

///|
pub fn SemValue::canonical_string(self : SemValue) -> String {
  let enc = CanonicalEncoder::new("val")
  match self {
    VUnit => enc.field("t", "unit")
    VInt(v) => {
      enc.field("t", "int")
      enc.int64_field("v", v)
    }
    VBool(b) => {
      enc.field("t", "bool")
      enc.bool_field("v", b)
    }
    VStr(s) => {
      enc.field("t", "str")
      enc.field("v", s)
    }
    VDigest(d) => {
      enc.field("t", "digest")
      enc.field("v", d.to_hex())
    }
    VPair(a, b) => {
      enc.field("t", "pair")
      enc.field("a", a.canonical_string())
      enc.field("b", b.canonical_string())
    }
    VList(xs) => {
      enc.field("t", "list")
      enc.list_field("xs", xs.map(fn(x) { x.canonical_string() }))
    }
  }
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) struct StateView {
  version : Int64
  timestamp : Int64
  entries : Map[String, SemValue]
}

///|
pub fn StateView::new(
  version : Int64,
  timestamp : Int64,
  initial_entries? : Array[(String, SemValue)] = [],
) -> StateView {
  let entries : Map[String, SemValue] = Map([])
  for kv in initial_entries {
    entries.set(kv.0, kv.1)
  }
  { version, timestamp, entries }
}

///|
pub fn StateView::clone(self : StateView) -> StateView {
  let copied : Map[String, SemValue] = Map([])
  self.entries.each(fn(k, v) { copied.set(k, v) })
  { version: self.version, timestamp: self.timestamp, entries: copied }
}

///|
pub fn StateView::get(self : StateView, key : String) -> SemValue? {
  self.entries.get(key)
}

///|
pub fn StateView::with_entry(
  self : StateView,
  key : String,
  value : SemValue,
) -> StateView {
  let next = self.clone()
  next.entries.set(key, value)
  next
}

///|
pub fn StateView::advance(
  self : StateView,
  new_timestamp : Int64,
) -> StateView {
  let next = self.clone()
  { version: next.version + 1L, timestamp: new_timestamp, entries: next.entries }
}

///|
pub fn StateView::digest(self : StateView) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("state-view")
  enc.int64_field("version", self.version)
  enc.int64_field("timestamp", self.timestamp)
  let keys : Array[String] = []
  self.entries.each(fn(k, _v) { keys.push(k) })
  for k in sort_strings(keys) {
    match self.entries.get(k) {
      Some(v) => {
        enc.field("k", k)
        enc.field("v", v.canonical_string())
      }
      None => ()
    }
  }
  enc.digest()
}

///|
#derive(Eq, Debug)
pub(all) struct EffectEvent {
  effect_kind : String
  resource_id : String
  detail : String
  sequence_no : Int
}

///|
pub fn EffectEvent::canonical_string(self : EffectEvent) -> String {
  let enc = CanonicalEncoder::new("fx-ev")
  enc.field("kind", self.effect_kind)
  enc.field("res", self.resource_id)
  enc.field("detail", self.detail)
  enc.int_field("seq", self.sequence_no)
  enc.to_string()
}

///|
#derive(Eq, Debug)
pub(all) enum FailureOutcome {
  Succeeded
  Failed(@ct.ProtocolErrorCode, String)
  Aborted(String)
}

///|
#derive(Eq, Debug)
pub(all) struct StepOutcome {
  outputs : Array[SemValue]
  next_state : StateView
  effects : Array[EffectEvent]
  failure : FailureOutcome
}

///|
#derive(Eq, Debug)
pub(all) enum CompositionOp {
  OpUnit
  OpIdentity
  OpStep
  OpConvert
  OpSeq
  OpTensor
  OpSwap
  OpCopy
  OpDrop
  OpBranch
  OpFeedback
}

///|
pub fn CompositionOp::label(self : CompositionOp) -> String {
  match self {
    OpUnit => "Unit"
    OpIdentity => "Identity"
    OpStep => "Step"
    OpConvert => "Convert"
    OpSeq => "Seq"
    OpTensor => "Tensor"
    OpSwap => "Swap"
    OpCopy => "Copy"
    OpDrop => "Drop"
    OpBranch => "Branch"
    OpFeedback => "Feedback"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PrimitiveContract {
  primitive_id : String
  input_arity : Int
  output_arity : Int
  effect_kinds : Array[String]
  deterministic : Bool
  may_fail_with : Array[@ct.ProtocolErrorCode]
}

///|
#derive(Eq, Debug)
pub(all) enum EffectPremise {
  CommutingEffects
  StateDisjoint
  IndependentRandomness
  FeedbackGuarded
  DeterministicPure
}

///|
pub fn EffectPremise::label(self : EffectPremise) -> String {
  match self {
    CommutingEffects => "CommutingEffects"
    StateDisjoint => "StateDisjoint"
    IndependentRandomness => "IndependentRandomness"
    FeedbackGuarded => "FeedbackGuarded"
    DeterministicPure => "DeterministicPure"
  }
}

///|
#derive(Eq, Debug)
pub(all) struct RewriteLaw {
  law_id : String
  description : String
  required_premises : Array[EffectPremise]
  allows_reorder : Bool
  allows_correlation_change : Bool
  allows_feedback_rewrite : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct RewriteProposal {
  proposal_id : String
  law_id : String
  changes_effect_order : Bool
  changes_correlation : Bool
  changes_feedback : Bool
  satisfied_premises : Array[EffectPremise]
}

///|
#derive(Eq, Debug)
pub(all) enum RewriteVerdict {
  RewriteAccepted(String)
  UnsupportedInterpretation(String)
  MissingPremise(String, EffectPremise)
  RewriteRejected(String)
}

///|
#derive(Eq, Debug)
pub(all) struct InterpretationDescriptor {
  interpretation_id : String
  profile_id : String
  supported_ops : Array[CompositionOp]
  contracts : Array[PrimitiveContract]
  rewrite_laws : Array[RewriteLaw]
}

///|
pub fn InterpretationDescriptor::digest(
  self : InterpretationDescriptor,
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("interpretation-desc")
  enc.field("id", self.interpretation_id)
  enc.field("profile", self.profile_id)
  enc.list_field("ops", sort_strings(self.supported_ops.map(fn(o) { o.label() })))
  for c in self.contracts {
    enc.field("prim", c.primitive_id)
    enc.int_field("in", c.input_arity)
    enc.int_field("out", c.output_arity)
    enc.list_field("fx", c.effect_kinds)
    enc.bool_field("det", c.deterministic)
  }
  for law in self.rewrite_laws {
    enc.field("law", law.law_id)
    enc.list_field(
      "prem",
      sort_strings(law.required_premises.map(fn(p) { p.label() })),
    )
    enc.bool_field("reorder", law.allows_reorder)
    enc.bool_field("corr", law.allows_correlation_change)
    enc.bool_field("fb", law.allows_feedback_rewrite)
  }
  enc.digest()
}

///|
pub fn InterpretationDescriptor::find_contract(
  self : InterpretationDescriptor,
  primitive_id : String,
) -> PrimitiveContract? {
  for c in self.contracts {
    if c.primitive_id == primitive_id {
      return Some(c)
    }
  }
  None
}

///|
pub fn InterpretationDescriptor::find_law(
  self : InterpretationDescriptor,
  law_id : String,
) -> RewriteLaw? {
  for l in self.rewrite_laws {
    if l.law_id == law_id {
      return Some(l)
    }
  }
  None
}

///|
/// Executable operational interpretation binding checked syntax to typed step contracts (`ALG-006`).
pub struct ProtocolInterpretation {
  descriptor : InterpretationDescriptor
  step_eval : (String, Array[String], Array[SemValue], StateView) -> StepOutcome
  convert_eval : (String, SemValue, StateView) -> StepOutcome
}

///|
pub fn ProtocolInterpretation::new(
  descriptor : InterpretationDescriptor,
  step_eval : (String, Array[String], Array[SemValue], StateView) -> StepOutcome,
  convert_eval? : (String, SemValue, StateView) -> StepOutcome = fn(
    _cid,
    v,
    st,
  ) {
    { outputs: [v], next_state: st, effects: [], failure: Succeeded }
  },
) -> ProtocolInterpretation {
  { descriptor, step_eval, convert_eval }
}

///|
pub struct InterpretationRegistry {
  interpretations : Map[String, ProtocolInterpretation]
}

///|
pub fn InterpretationRegistry::new() -> InterpretationRegistry {
  { interpretations: Map([]) }
}

///|
pub fn InterpretationRegistry::register(
  self : InterpretationRegistry,
  interp : ProtocolInterpretation,
) -> Unit raise VocabError {
  if interp.descriptor.interpretation_id.length() == 0 ||
    interp.descriptor.supported_ops.is_empty() {
    raise InvalidPath("interpretation must declare an ID and supported operators")
  }
  self.interpretations.set(interp.descriptor.interpretation_id, interp)
}

///|
pub fn InterpretationRegistry::lookup(
  self : InterpretationRegistry,
  interpretation_id : String,
) -> ProtocolInterpretation? {
  self.interpretations.get(interpretation_id)
}

///|
fn failed_outcome(
  state : StateView,
  code : @ct.ProtocolErrorCode,
  msg : String,
) -> StepOutcome {
  { outputs: [], next_state: state, effects: [], failure: Failed(code, msg) }
}

///|
fn slice_values(
  values : Array[SemValue],
  start : Int,
  len : Int,
) -> Array[SemValue] {
  let out : Array[SemValue] = []
  for i = 0; i < len; i = i + 1 {
    out.push(values[start + i])
  }
  out
}

///|
fn term_input_arity(
  term : ProtocolTerm,
  registry : PrimitiveRegistry,
  profile : ProtocolProfile,
) -> Int {
  match term {
    Unit => 0
    Identity(_) | Convert(_) | Copy(_) | Drop(_) => 1
    Swap(_, _) => 2
    Step(pid, _) =>
      match registry.lookup(pid) {
        Some(d) => d.inputs.length()
        None => 0
      }
    Seq(l, _) => term_input_arity(l, registry, profile)
    Tensor(l, r) =>
      term_input_arity(l, registry, profile) +
      term_input_arity(r, registry, profile)
    Branch(_, a, _) => term_input_arity(a, registry, profile)
  }
}

///|
/// Execute a checked protocol term under a registered `ProtocolInterpretation` (`ALG-006`).
pub fn eval_checked_term(
  interp : ProtocolInterpretation,
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
  inputs : Array[SemValue],
  init_state : StateView,
  branch_selector? : (String, StateView) -> Bool = fn(_label, _st) { true },
) -> StepOutcome {
  let ops = interp.descriptor.supported_ops
  match term {
    Unit => {
      if !ops.contains(OpUnit) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Unit",
        )
      }
      { outputs: [], next_state: init_state.clone(), effects: [], failure: Succeeded }
    }
    Identity(_) => {
      if !ops.contains(OpIdentity) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Identity",
        )
      }
      if inputs.length() != 1 {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::BoundaryMismatch,
          "Identity expects 1 input",
        )
      }
      {
        outputs: [inputs[0]],
        next_state: init_state.clone(),
        effects: [],
        failure: Succeeded,
      }
    }
    Step(pid, aliases) => {
      if !ops.contains(OpStep) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Step",
        )
      }
      let contract = match interp.descriptor.find_contract(pid) {
        Some(c) => c
        None =>
          return failed_outcome(
            init_state,
            @ct.ProtocolErrorCode::ForbiddenCapability,
            "unregistered primitive contract: " + pid,
          )
      }
      if inputs.length() != contract.input_arity {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::BoundaryMismatch,
          "input arity mismatch for " + pid,
        )
      }
      let res = (interp.step_eval)(pid, aliases, inputs, init_state.clone())
      match res.failure {
        Succeeded => {
          if res.outputs.length() != contract.output_arity {
            return failed_outcome(
              init_state,
              @ct.ProtocolErrorCode::BoundaryMismatch,
              "output arity mismatch for " + pid,
            )
          }
          for fx in res.effects {
            if !contract.effect_kinds.contains(fx.effect_kind) {
              return failed_outcome(
                init_state,
                @ct.ProtocolErrorCode::ForbiddenCapability,
                "undeclared effect kind: " + fx.effect_kind,
              )
            }
          }
          res
        }
        Failed(code, _) =>
          if !contract.may_fail_with.contains(code) {
            failed_outcome(
              init_state,
              @ct.ProtocolErrorCode::BoundaryMismatch,
              "undeclared failure code for " + pid,
            )
          } else {
            res
          }
        Aborted(_) => res
      }
    }
    Convert(cid) => {
      if !ops.contains(OpConvert) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Convert",
        )
      }
      if inputs.length() != 1 {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::BoundaryMismatch,
          "Convert expects 1 input",
        )
      }
      (interp.convert_eval)(cid, inputs[0], init_state.clone())
    }
    Swap(_, _) => {
      if !ops.contains(OpSwap) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Swap",
        )
      }
      if inputs.length() != 2 {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::BoundaryMismatch,
          "Swap expects 2 inputs",
        )
      }
      {
        outputs: [inputs[1], inputs[0]],
        next_state: init_state.clone(),
        effects: [],
        failure: Succeeded,
      }
    }
    Copy(_) => {
      if !ops.contains(OpCopy) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Copy",
        )
      }
      if inputs.length() != 1 {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::BoundaryMismatch,
          "Copy expects 1 input",
        )
      }
      {
        outputs: [inputs[0], inputs[0]],
        next_state: init_state.clone(),
        effects: [],
        failure: Succeeded,
      }
    }
    Drop(_) => {
      if !ops.contains(OpDrop) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Drop",
        )
      }
      if inputs.length() != 1 {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::BoundaryMismatch,
          "Drop expects 1 input",
        )
      }
      { outputs: [], next_state: init_state.clone(), effects: [], failure: Succeeded }
    }
    Seq(l, r) => {
      if !ops.contains(OpSeq) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Seq",
        )
      }
      let lo = eval_checked_term(
        interp,
        l,
        profile,
        registry,
        inputs,
        init_state,
        branch_selector~,
      )
      match lo.failure {
        Succeeded => {
          let ro = eval_checked_term(
            interp,
            r,
            profile,
            registry,
            lo.outputs,
            lo.next_state,
            branch_selector~,
          )
          {
            outputs: ro.outputs,
            next_state: ro.next_state,
            effects: lo.effects + ro.effects,
            failure: ro.failure,
          }
        }
        _ => lo
      }
    }
    Tensor(l, r) => {
      if !ops.contains(OpTensor) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Tensor",
        )
      }
      let l_arity = term_input_arity(l, registry, profile)
      if inputs.length() < l_arity {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::BoundaryMismatch,
          "Tensor input arity too small",
        )
      }
      let l_in = slice_values(inputs, 0, l_arity)
      let r_in = slice_values(inputs, l_arity, inputs.length() - l_arity)
      let lo = eval_checked_term(
        interp,
        l,
        profile,
        registry,
        l_in,
        init_state,
        branch_selector~,
      )
      match lo.failure {
        Succeeded => {
          let ro = eval_checked_term(
            interp,
            r,
            profile,
            registry,
            r_in,
            lo.next_state,
            branch_selector~,
          )
          match ro.failure {
            Succeeded =>
              {
                outputs: lo.outputs + ro.outputs,
                next_state: ro.next_state,
                effects: lo.effects + ro.effects,
                failure: Succeeded,
              }
            _ => { ..ro, effects: lo.effects + ro.effects }
          }
        }
        _ => lo
      }
    }
    Branch(label, a, b) => {
      if !ops.contains(OpBranch) {
        return failed_outcome(
          init_state,
          @ct.ProtocolErrorCode::ForbiddenCapability,
          "unsupported op: Branch",
        )
      }
      if branch_selector(label, init_state) {
        eval_checked_term(
          interp,
          a,
          profile,
          registry,
          inputs,
          init_state,
          branch_selector~,
        )
      } else {
        eval_checked_term(
          interp,
          b,
          profile,
          registry,
          inputs,
          init_state,
          branch_selector~,
        )
      }
    }
  }
}

///|
#derive(Eq, Debug)
pub(all) enum CorrespondenceVerdict {
  Matched
  FailureMismatch(FailureOutcome, FailureOutcome)
  OutputMismatch(Array[SemValue], Array[SemValue])
  EffectMismatch(Array[String], Array[String])
  StateMismatch(@ct.Digest32, @ct.Digest32)
}

///|
/// Execute the same checked term under a reference evaluator and an implementation,
/// comparing declared outputs, mapped effects, failure outcomes, and resulting states (`ALG-006`).
pub fn compare_interpretations(
  ref_interp : ProtocolInterpretation,
  impl_interp : ProtocolInterpretation,
  term : ProtocolTerm,
  profile : ProtocolProfile,
  registry : PrimitiveRegistry,
  inputs : Array[SemValue],
  init_state : StateView,
  map_effect? : (EffectEvent) -> String = fn(fx) { fx.canonical_string() },
) -> CorrespondenceVerdict {
  let ref_out = eval_checked_term(
    ref_interp,
    term,
    profile,
    registry,
    inputs,
    init_state.clone(),
  )
  let impl_out = eval_checked_term(
    impl_interp,
    term,
    profile,
    registry,
    inputs,
    init_state.clone(),
  )
  if ref_out.failure != impl_out.failure {
    return FailureMismatch(ref_out.failure, impl_out.failure)
  }
  if ref_out.outputs != impl_out.outputs {
    return OutputMismatch(ref_out.outputs, impl_out.outputs)
  }
  let ref_fx = ref_out.effects.map(map_effect)
  let impl_fx = impl_out.effects.map(map_effect)
  if ref_fx != impl_fx {
    return EffectMismatch(ref_fx, impl_fx)
  }
  let ref_d = ref_out.next_state.digest()
  let impl_d = impl_out.next_state.digest()
  if ref_d != impl_d {
    return StateMismatch(ref_d, impl_d)
  }
  Matched
}

///|
/// Gate a rewrite or feedback rule against the interpretation's declared laws and premises (`ALG-006`).
/// Reports `UnsupportedInterpretation` when a required law is unavailable and `MissingPremise` when a premise is absent.
pub fn check_rewrite_law(
  interp : ProtocolInterpretation,
  proposal : RewriteProposal,
) -> RewriteVerdict {
  let needs_law = proposal.changes_effect_order ||
    proposal.changes_correlation ||
    proposal.changes_feedback
  if !needs_law {
    return RewriteAccepted(proposal.law_id)
  }
  let law = match interp.descriptor.find_law(proposal.law_id) {
    Some(l) => l
    None =>
      return UnsupportedInterpretation(
        "rewrite law unavailable in interpretation " +
        interp.descriptor.interpretation_id +
        ": " +
        proposal.law_id,
      )
  }
  if proposal.changes_effect_order && !law.allows_reorder {
    return RewriteRejected(
      "law " + law.law_id + " does not permit reordering admitted effects",
    )
  }
  if proposal.changes_correlation && !law.allows_correlation_change {
    return RewriteRejected(
      "law " + law.law_id + " does not permit changing effect correlation",
    )
  }
  if proposal.changes_feedback && !law.allows_feedback_rewrite {
    return RewriteRejected(
      "law " + law.law_id + " does not permit feedback rewrite",
    )
  }
  for premise in law.required_premises {
    if !proposal.satisfied_premises.contains(premise) {
      return MissingPremise(law.law_id, premise)
    }
  }
  RewriteAccepted(law.law_id)
}

// ============================================================================
// ALG-007: Separated deterministic evaluation, current-view journal admission,
// and uncertain native provider effect reconciliation
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum DeferredCondition {
  ValidUntil(Int64)
  ValidFrom(Int64)
  StateMustEqual(String, SemValue)
  MinVersion(Int64)
}

///|
pub fn DeferredCondition::satisfied_in(
  self : DeferredCondition,
  view : StateView,
) -> Bool {
  match self {
    ValidUntil(deadline) => view.timestamp <= deadline
    ValidFrom(start) => view.timestamp >= start
    StateMustEqual(k, expected) => view.get(k) == Some(expected)
    MinVersion(min_v) => view.version >= min_v
  }
}

///|
#derive(Eq, Debug)
pub(all) enum JournalEntry {
  ReadEntry(String, SemValue?)
  WriteEntry(String, SemValue)
  DeferredCond(DeferredCondition)
  ProviderCall(@ct.RequestIdentity, @ct.NonceIdentity)
}

///|
#derive(Eq, Debug)
pub(all) struct PreparedOperation {
  op_id : String
  profile_id : String
  description_digest : @ct.Digest32
  eval_view_version : Int64
  eval_timestamp : Int64
  provisional_output : SemValue
  publications : Array[(String, SemValue)]
  journal : Array[JournalEntry]
}

///|
pub(all) suberror ProviderJournalError {
  NonceLockedByOtherRequest(String, @ct.NonceIdentity)
  UnknownProviderRequest(String)
  RequestIdentityMismatch(String)
  AlreadyFinalized(String)
}

///|
#derive(Eq, Debug)
pub(all) struct ProviderWorkRecord {
  request : @ct.RequestIdentity
  nonce : @ct.NonceIdentity
  outcome : @ct.ProviderOutcome
  dispatch_count : Int
}

///|
/// Durable native provider request journal keeping dispatched work outside deterministic replay (`ALG-007`).
pub struct ProviderJournal {
  records : Map[String, ProviderWorkRecord]
  nonce_owners : Map[String, String]
}

///|
pub fn ProviderJournal::new() -> ProviderJournal {
  { records: Map([]), nonce_owners: Map([]) }
}

///|
/// Dispatch a native provider request at most once. Re-submitting the same `request_id`
/// never triggers a second provider effect; reusing a locked physical nonce for a different
/// `request_id` is rejected.
pub fn ProviderJournal::dispatch_once(
  self : ProviderJournal,
  request : @ct.RequestIdentity,
  nonce : @ct.NonceIdentity,
) -> ProviderWorkRecord raise ProviderJournalError {
  match self.records.get(request.request_id) {
    Some(existing) => {
      if existing.request != request || existing.nonce != nonce {
        raise RequestIdentityMismatch(request.request_id)
      }
      return existing
    }
    None => ()
  }
  let nk = nonce_identity_key(nonce)
  match self.nonce_owners.get(nk) {
    Some(owner_req) => raise NonceLockedByOtherRequest(owner_req, nonce)
    None => ()
  }
  let rec : ProviderWorkRecord = {
    request,
    nonce,
    outcome: @ct.ProviderOutcome::Pending,
    dispatch_count: 1,
  }
  self.records.set(request.request_id, rec)
  self.nonce_owners.set(nk, request.request_id)
  rec
}

///|
/// Record a lost provider acknowledgment: outcome becomes `Unresolved` while keeping
/// the nonce reservation locked so no new request or journal replay can re-dispatch.
pub fn ProviderJournal::mark_ack_lost(
  self : ProviderJournal,
  request_id : String,
  reason : String,
) -> ProviderWorkRecord raise ProviderJournalError {
  match self.records.get(request_id) {
    Some(rec) => {
      match rec.outcome {
        @ct.ProviderOutcome::Resolved(_) | @ct.ProviderOutcome::Rejected(_) =>
          raise AlreadyFinalized(request_id)
        _ => ()
      }
      let updated = { ..rec, outcome: @ct.ProviderOutcome::Unresolved(reason) }
      self.records.set(request_id, updated)
      updated
    }
    None => raise UnknownProviderRequest(request_id)
  }
}

///|
/// Reconcile an unresolved or pending native provider request against its exact original identity.
/// Does NOT increment `dispatch_count`.
pub fn ProviderJournal::reconcile(
  self : ProviderJournal,
  request : @ct.RequestIdentity,
  final_outcome : @ct.ProviderOutcome,
) -> ProviderWorkRecord raise ProviderJournalError {
  match self.records.get(request.request_id) {
    Some(rec) => {
      if rec.request != request {
        raise RequestIdentityMismatch(request.request_id)
      }
      let updated = { ..rec, outcome: final_outcome }
      self.records.set(request.request_id, updated)
      updated
    }
    None => raise UnknownProviderRequest(request.request_id)
  }
}

///|
pub fn ProviderJournal::lookup(
  self : ProviderJournal,
  request_id : String,
) -> ProviderWorkRecord? {
  self.records.get(request_id)
}

///|
pub fn ProviderJournal::is_nonce_locked(
  self : ProviderJournal,
  nonce : @ct.NonceIdentity,
) -> Bool {
  self.nonce_owners.contains(nonce_identity_key(nonce))
}

///|
#derive(Eq, Debug)
pub(all) enum AdmissionVerdict {
  Admitted(StateView, SemValue, Array[(String, SemValue)], Bool)
  RejectedProfileMismatch(StateView)
  RejectedStaleView(String, StateView)
  RejectedExpiredCondition(DeferredCondition, StateView)
  RejectedProviderUnresolved(String, StateView)
  RejectedProviderFailed(String, @ct.ProtocolErrorCode, StateView)
}

///|
fn has_provider_call(journal : Array[JournalEntry]) -> Bool {
  for entry in journal {
    match entry {
      ProviderCall(_, _) => return true
      _ => ()
    }
  }
  false
}

///|
/// Validate a prepared deterministic operation's profile-bound journal against the
/// authoritative `current_view` (`ALG-007`). Rejected journals leave `current_view` untouched.
/// Journal replay NEVER authorizes a second native provider dispatch.
pub fn admit_prepared(
  current_view : StateView,
  prepared : PreparedOperation,
  expected_profile_id : String,
  expected_desc_digest : @ct.Digest32,
  provider_journal? : ProviderJournal? = None,
) -> AdmissionVerdict {
  if prepared.profile_id != expected_profile_id ||
    prepared.description_digest != expected_desc_digest {
    return RejectedProfileMismatch(current_view.clone())
  }
  // 1. Validate any recorded native provider request without re-dispatching
  for entry in prepared.journal {
    match entry {
      ProviderCall(req, nonce) =>
        match provider_journal {
          Some(pj) =>
            match pj.lookup(req.request_id) {
              Some(rec) =>
                if rec.request != req || rec.nonce != nonce {
                  return RejectedProviderFailed(
                    req.request_id,
                    @ct.ProtocolErrorCode::BoundaryMismatch,
                    current_view.clone(),
                  )
                } else {
                  match rec.outcome {
                    @ct.ProviderOutcome::Resolved(_) => ()
                    @ct.ProviderOutcome::Rejected(code) =>
                      return RejectedProviderFailed(
                        req.request_id,
                        code,
                        current_view.clone(),
                      )
                    @ct.ProviderOutcome::Pending | @ct.ProviderOutcome::Unresolved(_) =>
                      return RejectedProviderUnresolved(
                        req.request_id,
                        current_view.clone(),
                      )
                  }
                }
              None =>
                return RejectedProviderUnresolved(
                  req.request_id,
                  current_view.clone(),
                )
            }
          None =>
            return RejectedProviderUnresolved(
              req.request_id,
              current_view.clone(),
            )
        }
      _ => ()
    }
  }
  // 2. Validate every recorded read against authoritative current_view
  for entry in prepared.journal {
    match entry {
      ReadEntry(k, recorded) =>
        if current_view.get(k) != recorded {
          return RejectedStaleView(k, current_view.clone())
        }
      _ => ()
    }
  }
  // 3. Validate every deferred condition against authoritative current_view
  for entry in prepared.journal {
    match entry {
      DeferredCond(cond) =>
        if !cond.satisfied_in(current_view) {
          return RejectedExpiredCondition(cond, current_view.clone())
        }
      _ => ()
    }
  }
  // 4. Commit writes atomically on a fresh authoritative state view
  let next = current_view.clone()
  for entry in prepared.journal {
    match entry {
      WriteEntry(k, v) => next.entries.set(k, v)
      _ => ()
    }
  }
  let committed : StateView = {
    version: next.version + 1L,
    timestamp: next.timestamp,
    entries: next.entries,
  }
  Admitted(
    committed,
    prepared.provisional_output,
    prepared.publications.copy(),
    false,
  )
}

///|
/// Admit a prepared operation or, when stale/expired AND free of native provider dispatches,
/// re-evaluate in the authoritative view and publish ONLY that fresh validated result (`ALG-007`).
pub fn admit_or_reevaluate(
  current_view : StateView,
  prepared : PreparedOperation,
  expected_profile_id : String,
  expected_desc_digest : @ct.Digest32,
  reevaluate : (StateView) -> PreparedOperation,
  provider_journal? : ProviderJournal? = None,
) -> AdmissionVerdict {
  let first = admit_prepared(
    current_view,
    prepared,
    expected_profile_id,
    expected_desc_digest,
    provider_journal~,
  )
  match first {
    Admitted(_, _, _, _)
    | RejectedProfileMismatch(_)
    | RejectedProviderUnresolved(_, _)
    | RejectedProviderFailed(_, _, _) => first
    RejectedStaleView(_, _) | RejectedExpiredCondition(_, _) => {
      // Native provider dispatches stay outside deterministic replay/re-evaluation
      if has_provider_call(prepared.journal) {
        return first
      }
      let fresh = reevaluate(current_view.clone())
      match
        admit_prepared(
          current_view,
          fresh,
          expected_profile_id,
          expected_desc_digest,
          provider_journal~,
        ) {
        Admitted(st, out, pubs, _) => Admitted(st, out, pubs, true)
        other => other
      }
    }
  }
}

///|
/// Direct serial reference execution outcome computed independently of `PreparedOperation`
/// and `admit_prepared` (`ALG-007`, `RB-29`).
#derive(Eq, Debug)
pub(all) enum SerialReferenceOutcome {
  SerialCommitted(StateView, SemValue, Array[(String, SemValue)])
  SerialRejected(StateView, String)
}

///|
#derive(Eq, Debug)
pub(all) enum SerialReferenceCheck {
  SerialParityOk
  SerialStatePreservedOnReject
  SerialParityDiverged(String)
}

///|
/// Compare an `AdmissionVerdict` against an INDEPENDENT direct serial reference evaluator
/// executing on `authoritative_view` without going through `PreparedOperation` or `admit_prepared`
/// (`ALG-007`, `RB-29`).
pub fn compare_admission_with_serial_reference(
  authoritative_view : StateView,
  verdict : AdmissionVerdict,
  serial_reference : (StateView) -> SerialReferenceOutcome,
) -> SerialReferenceCheck {
  let ref_outcome = serial_reference(authoritative_view.clone())
  match verdict {
    Admitted(adm_state, adm_out, adm_pubs, _) =>
      match ref_outcome {
        SerialCommitted(ref_state, ref_out, ref_pubs) =>
          if adm_state.digest() != ref_state.digest() {
            SerialParityDiverged("admitted state differs from serial reference")
          } else if adm_out != ref_out {
            SerialParityDiverged("admitted output differs from serial reference")
          } else if adm_pubs != ref_pubs {
            SerialParityDiverged(
              "admitted publications differ from serial reference",
            )
          } else {
            SerialParityOk
          }
        SerialRejected(_, reason) =>
          SerialParityDiverged(
            "admission accepted while independent serial reference rejected: " +
            reason,
          )
      }
    RejectedProfileMismatch(st)
    | RejectedStaleView(_, st)
    | RejectedExpiredCondition(_, st)
    | RejectedProviderUnresolved(_, st)
    | RejectedProviderFailed(_, _, st) => {
      if st.digest() != authoritative_view.digest() {
        return SerialParityDiverged("rejected admission mutated protected state")
      }
      match ref_outcome {
        SerialRejected(ref_st, _) =>
          if ref_st.digest() != st.digest() {
            return SerialParityDiverged(
              "rejected state differs from serial reference rejected state",
            )
          }
        SerialCommitted(_, _, _) => ()
      }
      SerialStatePreservedOnReject
    }
  }
}
