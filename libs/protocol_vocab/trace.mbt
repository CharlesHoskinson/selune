///|
/// ALG-008: Rooted trace conformance checker with independent output observation,
/// first-divergent-step reporting, and strict separation between `Accepted`,
/// scoped `Refuted`, and `Unsupported` / `InsufficientEvidence` verdicts.

///|
#derive(Eq, Debug)
pub(all) enum RootKind {
  Genesis(String)
  VerifiedCheckpoint(String, @ct.Digest32)
}

///|
pub fn RootKind::canonical_string(self : RootKind) -> String {
  match self {
    Genesis(label) => "genesis:" + label
    VerifiedCheckpoint(label, parent) =>
      "checkpoint:" + label + ":" + parent.to_hex()
  }
}

///|
#derive(Eq, Debug)
pub(all) struct InitWitness {
  profile_id : String
  model_revision : @ct.Digest32
  root_kind : RootKind
  initial_state : StateView
  witness_digest : @ct.Digest32
}

///|
pub fn compute_init_witness_digest(
  profile_id : String,
  model_revision : @ct.Digest32,
  root_kind : RootKind,
  initial_state : StateView,
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("init-witness")
  enc.field("profile_id", profile_id)
  enc.field("model_rev", model_revision.to_hex())
  enc.field("root_kind", root_kind.canonical_string())
  enc.field("state", initial_state.digest().to_hex())
  enc.digest()
}

///|
pub fn InitWitness::create(
  profile_id : String,
  model_revision : @ct.Digest32,
  root_kind : RootKind,
  initial_state : StateView,
) -> InitWitness {
  let digest = compute_init_witness_digest(
    profile_id,
    model_revision,
    root_kind,
    initial_state,
  )
  {
    profile_id,
    model_revision,
    root_kind,
    initial_state: initial_state.clone(),
    witness_digest: digest,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct TraceStep {
  step_index : Int
  rule_label : String
  input : SemValue
  hint : String
  claimed_output : SemValue
  claimed_next_state_digest : @ct.Digest32?
}

///|
#derive(Eq, Debug)
pub(all) struct ProtocolTrace {
  trace_id : String
  init : InitWitness
  steps : Array[TraceStep]
}

///|
#derive(Eq, Debug)
pub(all) enum StepDecision {
  ValidStep(StateView, SemValue)
  StepRefuted(String)
  StepUndecidable(String)
}

///|
#derive(Eq, Debug)
pub(all) enum RefutationKind {
  MismatchedProfileOrRevision
  InvalidInitRoot
  InvalidStepSequence
  RuleTransitionRefuted
  AlteredOutput
  IndependentObservationFailed
  StateDigestMismatch
}

///|
#derive(Eq, Debug)
pub(all) enum UnsupportedKind {
  UnsupportedRule
  InsufficientEvidence
}

///|
/// Non-upgradable trace conformance verdict (`ALG-008`).
/// Separates sound acceptance, scoped refutation at first divergent step,
/// and unsupported / undecidable conditions.
#derive(Eq, Debug)
pub(all) enum TraceVerdict {
  Accepted(Int, StateView, @ct.Digest32, String)
  Refuted(Int, RefutationKind, String)
  Unsupported(Int, UnsupportedKind, String)
}

///|
/// Pinned trace model specifying authorized roots, the decidable rule fragment,
/// deterministic step checker (hint determines next state and expected output),
/// and an independent output observation predicate.
pub struct TraceModel {
  profile_id : String
  model_revision : @ct.Digest32
  fragment_name : String
  authorized_roots : Array[@ct.Digest32]
  supported_rules : Array[String]
  step_checker : (String, SemValue, String, StateView) -> StepDecision
  output_observer : (String, SemValue, StateView, SemValue) -> Bool
}

///|
pub fn TraceModel::new(
  profile_id : String,
  model_revision : @ct.Digest32,
  fragment_name : String,
  authorized_roots : Array[@ct.Digest32],
  supported_rules : Array[String],
  step_checker : (String, SemValue, String, StateView) -> StepDecision,
  output_observer : (String, SemValue, StateView, SemValue) -> Bool,
) -> TraceModel {
  {
    profile_id,
    model_revision,
    fragment_name,
    authorized_roots: authorized_roots.copy(),
    supported_rules: supported_rules.copy(),
    step_checker,
    output_observer,
  }
}

///|
/// Check a rooted protocol trace against the pinned `TraceModel` (`ALG-008`).
/// Validates the initialization witness, typed transitions, and independent output observations,
/// stopping at the exact first divergent or unsupported step.
pub fn check_trace(
  model : TraceModel,
  trace : ProtocolTrace,
) -> TraceVerdict {
  // 1. Validate profile and model revision binding
  if trace.init.profile_id != model.profile_id ||
    trace.init.model_revision != model.model_revision {
    return Refuted(
      0,
      MismatchedProfileOrRevision,
      "trace init witness profile/revision disagrees with pinned model",
    )
  }

  // 2. Validate initialization witness integrity and root authorization
  let recomputed = compute_init_witness_digest(
    trace.init.profile_id,
    trace.init.model_revision,
    trace.init.root_kind,
    trace.init.initial_state,
  )
  if recomputed != trace.init.witness_digest {
    return Refuted(
      0,
      InvalidInitRoot,
      "initialization witness digest does not match initial state",
    )
  }
  if !model.authorized_roots.contains(trace.init.witness_digest) {
    return Refuted(
      0,
      InvalidInitRoot,
      "initialization witness is not an authorized genesis or verified checkpoint",
    )
  }

  // 3. Validate transitions sequentially, stopping at the exact first divergent step
  let mut cur_state = trace.init.initial_state.clone()
  let trace_enc = CanonicalEncoder::new("accepted-trace")
  trace_enc.field("trace_id", trace.trace_id)
  trace_enc.field("init", trace.init.witness_digest.to_hex())

  for i = 0; i < trace.steps.length(); i = i + 1 {
    let step = trace.steps[i]
    let expected_idx = i + 1
    if step.step_index != expected_idx {
      return Refuted(
        step.step_index,
        InvalidStepSequence,
        "expected step index " +
        expected_idx.to_string() +
        ", got " +
        step.step_index.to_string(),
      )
    }
    if !model.supported_rules.contains(step.rule_label) {
      return Unsupported(
        step.step_index,
        UnsupportedRule,
        "rule '" +
        step.rule_label +
        "' is outside decidable fragment " +
        model.fragment_name,
      )
    }
    match (model.step_checker)(step.rule_label, step.input, step.hint, cur_state.clone()) {
      StepRefuted(reason) =>
        return Refuted(step.step_index, RuleTransitionRefuted, reason)
      StepUndecidable(reason) =>
        return Unsupported(step.step_index, InsufficientEvidence, reason)
      ValidStep(next_state, expected_output) => {
        if step.claimed_output != expected_output {
          return Refuted(
            step.step_index,
            AlteredOutput,
            "claimed output diverges from modeled output at step " +
            step.step_index.to_string(),
          )
        }
        if !(model.output_observer)(
          step.rule_label,
          step.input,
          next_state,
          step.claimed_output,
        ) {
          return Refuted(
            step.step_index,
            IndependentObservationFailed,
            "independent output observer rejected step " +
            step.step_index.to_string(),
          )
        }
        match step.claimed_next_state_digest {
          Some(claimed_d) => {
            let actual_d = next_state.digest()
            if claimed_d != actual_d {
              return Refuted(
                step.step_index,
                StateDigestMismatch,
                "claimed next state digest diverges at step " +
                step.step_index.to_string(),
              )
            }
          }
          None => ()
        }
        trace_enc.int_field("step", step.step_index)
        trace_enc.field("rule", step.rule_label)
        trace_enc.field("out", step.claimed_output.canonical_string())
        trace_enc.field("st", next_state.digest().to_hex())
        cur_state = next_state
      }
    }
  }

  Accepted(
    trace.steps.length(),
    cur_state,
    trace_enc.digest(),
    model.fragment_name,
  )
}

///|
/// Derive a verified checkpoint initialization witness from an accepted prefix trace (`ALG-008`).
pub fn derive_checkpoint_witness(
  model : TraceModel,
  prefix_trace : ProtocolTrace,
  checkpoint_label : String,
) -> InitWitness? {
  match check_trace(model, prefix_trace) {
    Accepted(_, final_state, trace_digest, _) =>
      Some(
        InitWitness::create(
          model.profile_id,
          model.model_revision,
          VerifiedCheckpoint(checkpoint_label, trace_digest),
          final_state,
        ),
      )
    _ => None
  }
}
