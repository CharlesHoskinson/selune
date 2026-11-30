///|
/// ALG-009: Claim-scoped observations separated from durable commit state,
/// preserving accepted, rejected, and unresolved attempts under a strict
/// disclosure policy, plus exact joint-history vs marginal comparison to
/// detect correlation-only differences.

///|
#derive(Eq, Debug)
pub(all) enum AttemptOutcomeKind {
  AcceptedAttempt
  RejectedAttempt(@ct.ProtocolErrorCode)
  UnresolvedAttempt(String)
}

///|
#derive(Eq, Debug)
pub(all) struct DisclosurePolicy {
  policy_id : String
  claim_id : String
  observer_role : String
  allowed_fields : Array[String]
  forbidden_fields : Array[String]
  retain_rejected : Bool
  retain_unresolved : Bool
}

///|
pub fn DisclosurePolicy::permits_field(
  self : DisclosurePolicy,
  field_name : String,
) -> Bool {
  self.allowed_fields.contains(field_name) &&
  !self.forbidden_fields.contains(field_name)
}

///|
pub fn DisclosurePolicy::digest(self : DisclosurePolicy) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new("disclosure-policy")
  enc.field("policy_id", self.policy_id)
  enc.field("claim_id", self.claim_id)
  enc.field("role", self.observer_role)
  enc.list_field("allowed", sort_strings(self.allowed_fields))
  enc.list_field("forbidden", sort_strings(self.forbidden_fields))
  enc.bool_field("retain_rej", self.retain_rejected)
  enc.bool_field("retain_unres", self.retain_unresolved)
  enc.digest()
}

///|
#derive(Eq, Debug)
pub(all) struct ScopedObservation {
  attempt_id : String
  step_index : Int
  operation : String
  outcome : AttemptOutcomeKind
  observer_role : String
  disclosed_fields : Array[(String, String)]
  state_committed : Bool
}

///|
pub fn ScopedObservation::get_field(
  self : ScopedObservation,
  key : String,
) -> String? {
  for kv in self.disclosed_fields {
    if kv.0 == key {
      return Some(kv.1)
    }
  }
  None
}

///|
pub fn ScopedObservation::canonical_label(self : ScopedObservation) -> String {
  let enc = CanonicalEncoder::new("obs")
  enc.field("op", self.operation)
  enc.field(
    "outcome",
    match self.outcome {
      AcceptedAttempt => "accepted"
      RejectedAttempt(code) => "rejected:" + code.code().to_string()
      UnresolvedAttempt(r) => "unresolved:" + r
    },
  )
  for kv in self.disclosed_fields {
    enc.field("f:" + kv.0, kv.1)
  }
  enc.to_string()
}

///|
fn filter_disclosed_fields(
  policy : DisclosurePolicy,
  raw_fields : Array[(String, String)],
) -> Array[(String, String)] {
  let map : Map[String, String] = Map([])
  for kv in raw_fields {
    if policy.permits_field(kv.0) {
      map.set(kv.0, kv.1)
    }
  }
  let keys : Array[String] = []
  map.each(fn(k, _v) { keys.push(k) })
  let out : Array[(String, String)] = []
  for k in sort_strings(keys) {
    match map.get(k) {
      Some(v) => out.push((k, v))
      None => ()
    }
  }
  out
}

///|
/// Claim-scoped observation recorder kept independent of durable committed state (`ALG-009`).
pub struct ObservationRecorder {
  policy : DisclosurePolicy
  records : Array[ScopedObservation]
}

///|
pub fn ObservationRecorder::new(
  policy : DisclosurePolicy,
) -> ObservationRecorder {
  { policy, records: [] }
}

///|
pub fn ObservationRecorder::record(
  self : ObservationRecorder,
  attempt_id : String,
  operation : String,
  outcome : AttemptOutcomeKind,
  raw_fields : Array[(String, String)],
  state_committed : Bool,
) -> ScopedObservation? {
  let should_retain = match outcome {
    AcceptedAttempt => true
    RejectedAttempt(_) => self.policy.retain_rejected
    UnresolvedAttempt(_) => self.policy.retain_unresolved
  }
  if !should_retain {
    return None
  }
  let disclosed = filter_disclosed_fields(self.policy, raw_fields)
  let obs : ScopedObservation = {
    attempt_id,
    step_index: self.records.length() + 1,
    operation,
    outcome,
    observer_role: self.policy.observer_role,
    disclosed_fields: disclosed,
    state_committed,
  }
  self.records.push(obs)
  Some(obs)
}

///|
pub fn ObservationRecorder::history_labels(
  self : ObservationRecorder,
) -> Array[String] {
  self.records.map(fn(o) { o.canonical_label() })
}

///|
/// Audit that restricted observer records never expose private inputs or unapproved fields (`ALG-009`).
pub fn verify_disclosure_boundary(
  observations : Array[ScopedObservation],
  policy : DisclosurePolicy,
) -> Bool {
  for obs in observations {
    if obs.observer_role != policy.observer_role {
      return false
    }
    for kv in obs.disclosed_fields {
      if !policy.permits_field(kv.0) {
        return false
      }
    }
  }
  true
}

///|
#derive(Eq, Debug)
pub(all) enum ObservedAttemptAction {
  CommitAttempt(StateView, Array[(String, String)])
  RejectAttempt(@ct.ProtocolErrorCode, Array[(String, String)])
  UnresolvedAttemptAction(String, Array[(String, String)])
}

///|
/// Runtime pairing protected committed state with an independent claim-scoped observer (`ALG-009`).
/// Rejected and unresolved attempts preserve their permitted query observations while leaving
/// committed state untouched.
pub struct ObservedRuntime {
  mut committed_state : StateView
  recorder : ObservationRecorder
}

///|
pub fn ObservedRuntime::new(
  initial_state : StateView,
  policy : DisclosurePolicy,
) -> ObservedRuntime {
  {
    committed_state: initial_state.clone(),
    recorder: ObservationRecorder::new(policy),
  }
}

///|
pub fn ObservedRuntime::state(self : ObservedRuntime) -> StateView {
  self.committed_state.clone()
}

///|
pub fn ObservedRuntime::observations(
  self : ObservedRuntime,
) -> Array[ScopedObservation] {
  self.recorder.records.copy()
}

///|
pub fn ObservedRuntime::run_attempt(
  self : ObservedRuntime,
  attempt_id : String,
  operation : String,
  input_fields : Array[(String, String)],
  execute : (StateView) -> ObservedAttemptAction,
) -> ScopedObservation? {
  let action = execute(self.committed_state.clone())
  match action {
    CommitAttempt(next_state, emitted_fields) => {
      self.committed_state = next_state.clone()
      self.recorder.record(
        attempt_id,
        operation,
        AcceptedAttempt,
        input_fields + emitted_fields,
        true,
      )
    }
    RejectAttempt(code, query_fields) =>
      // Protected committed state stays untouched while permitted query observations are retained
      self.recorder.record(
        attempt_id,
        operation,
        RejectedAttempt(code),
        input_fields + query_fields,
        false,
      )
    UnresolvedAttemptAction(reason, query_fields) =>
      self.recorder.record(
        attempt_id,
        operation,
        UnresolvedAttempt(reason),
        input_fields + query_fields,
        false,
      )
  }
}

// ============================================================================
// Joint-history distribution comparison & correlation-only difference detector
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct WeightedHistory {
  trajectory : Array[String]
  weight : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct HistoryDistribution {
  label : String
  histories : Array[WeightedHistory]
}

///|
#derive(Eq, Debug)
pub(all) enum HistoryComparisonVerdict {
  JointlyEquivalent
  CorrelationOnlyDifference(Array[String], Int64, Int64, Int64, Int64)
  MarginalDifference(Int, String, Int64, Int64, Int64, Int64)
  InvalidDistribution(String)
}

///|
const MAX_I64 : Int64 = 9223372036854775807L

///|
fn gcd_i64(a : Int64, b : Int64) -> Int64 {
  let mut x = a
  let mut y = b
  while y != 0L {
    let r = x % y
    x = y
    y = r
  }
  if x == 0L { 1L } else { x }
}

///|
/// Exact overflow-free rational equality for `0 <= wa <= total_a` and `0 <= wb <= total_b`
/// with `total_a > 0` and `total_b > 0`. Reducing each fraction to lowest terms avoids any
/// `wa * total_b` Int64 multiplication overflow.
fn fractions_equal(
  wa : Int64,
  total_a : Int64,
  wb : Int64,
  total_b : Int64,
) -> Bool {
  if wa == 0L || wb == 0L {
    return wa == wb
  }
  let ga = gcd_i64(wa, total_a)
  let gb = gcd_i64(wb, total_b)
  wa / ga == wb / gb && total_a / ga == total_b / gb
}

///|
fn validate_distribution(
  dist : HistoryDistribution,
) -> (Int64, Int, String?) {
  if dist.histories.is_empty() {
    return (0L, 0, Some("empty history distribution: " + dist.label))
  }
  let horizon = dist.histories[0].trajectory.length()
  let mut total = 0L
  for h in dist.histories {
    if h.weight <= 0L {
      return (0L, 0, Some("non-positive history weight in " + dist.label))
    }
    if h.trajectory.length() != horizon {
      return (0L, 0, Some("inconsistent trajectory horizon in " + dist.label))
    }
    if h.weight > MAX_I64 - total {
      return (0L, 0, Some("history weight sum overflow in " + dist.label))
    }
    total = total + h.weight
  }
  (total, horizon, None)
}

///|
fn trajectory_key(traj : Array[String]) -> String {
  let enc = CanonicalEncoder::new("traj")
  enc.list_field("steps", traj)
  enc.to_string()
}

///|
/// Check whether two finite history distributions agree on EVERY per-step marginal distribution
/// in isolation. Note: marginal equality alone NEVER grants a history-equivalence verdict (`ALG-009`).
pub fn marginals_equal(
  dist_a : HistoryDistribution,
  dist_b : HistoryDistribution,
) -> Bool {
  let (total_a, horizon_a, err_a) = validate_distribution(dist_a)
  let (total_b, horizon_b, err_b) = validate_distribution(dist_b)
  if err_a is Some(_) || err_b is Some(_) || horizon_a != horizon_b {
    return false
  }
  for step = 0; step < horizon_a; step = step + 1 {
    let counts_a : Map[String, Int64] = Map([])
    let counts_b : Map[String, Int64] = Map([])
    let labels : Array[String] = []
    for h in dist_a.histories {
      let lbl = h.trajectory[step]
      let prev = match counts_a.get(lbl) {
        Some(v) => v
        None => 0L
      }
      counts_a.set(lbl, prev + h.weight)
      if !labels.contains(lbl) {
        labels.push(lbl)
      }
    }
    for h in dist_b.histories {
      let lbl = h.trajectory[step]
      let prev = match counts_b.get(lbl) {
        Some(v) => v
        None => 0L
      }
      counts_b.set(lbl, prev + h.weight)
      if !labels.contains(lbl) {
        labels.push(lbl)
      }
    }
    for lbl in sort_strings(labels) {
      let wa = match counts_a.get(lbl) {
        Some(v) => v
        None => 0L
      }
      let wb = match counts_b.get(lbl) {
        Some(v) => v
        None => 0L
      }
      if !fractions_equal(wa, total_a, wb, total_b) {
        return false
      }
    }
  }
  true
}

///|
/// Compare two finite multi-step observation history distributions (`ALG-009`).
/// Distinguishes `JointlyEquivalent`, `MarginalDifference`, and `CorrelationOnlyDifference`
/// (identical per-step marginals in isolation, yet distinct joint trajectory distributions).
pub fn compare_history_distributions(
  dist_a : HistoryDistribution,
  dist_b : HistoryDistribution,
) -> HistoryComparisonVerdict {
  let (total_a, horizon_a, err_a) = validate_distribution(dist_a)
  match err_a {
    Some(e) => return InvalidDistribution(e)
    None => ()
  }
  let (total_b, horizon_b, err_b) = validate_distribution(dist_b)
  match err_b {
    Some(e) => return InvalidDistribution(e)
    None => ()
  }
  if horizon_a != horizon_b {
    return InvalidDistribution(
      "mismatched trajectory horizons: " +
      horizon_a.to_string() +
      " vs " +
      horizon_b.to_string(),
    )
  }

  // 1. Check per-step marginals first
  for step = 0; step < horizon_a; step = step + 1 {
    let counts_a : Map[String, Int64] = Map([])
    let counts_b : Map[String, Int64] = Map([])
    let labels : Array[String] = []
    for h in dist_a.histories {
      let lbl = h.trajectory[step]
      let prev = match counts_a.get(lbl) {
        Some(v) => v
        None => 0L
      }
      counts_a.set(lbl, prev + h.weight)
      if !labels.contains(lbl) {
        labels.push(lbl)
      }
    }
    for h in dist_b.histories {
      let lbl = h.trajectory[step]
      let prev = match counts_b.get(lbl) {
        Some(v) => v
        None => 0L
      }
      counts_b.set(lbl, prev + h.weight)
      if !labels.contains(lbl) {
        labels.push(lbl)
      }
    }
    for lbl in sort_strings(labels) {
      let wa = match counts_a.get(lbl) {
        Some(v) => v
        None => 0L
      }
      let wb = match counts_b.get(lbl) {
        Some(v) => v
        None => 0L
      }
      if !fractions_equal(wa, total_a, wb, total_b) {
        return MarginalDifference(step, lbl, wa, total_a, wb, total_b)
      }
    }
  }

  // 2. Marginals are equal; now compare full joint trajectory distributions!
  let joint_a : Map[String, Int64] = Map([])
  let joint_b : Map[String, Int64] = Map([])
  let traj_by_key : Map[String, Array[String]] = Map([])
  let keys : Array[String] = []

  for h in dist_a.histories {
    let k = trajectory_key(h.trajectory)
    let prev = match joint_a.get(k) {
      Some(v) => v
      None => 0L
    }
    joint_a.set(k, prev + h.weight)
    if !keys.contains(k) {
      keys.push(k)
      traj_by_key.set(k, h.trajectory)
    }
  }
  for h in dist_b.histories {
    let k = trajectory_key(h.trajectory)
    let prev = match joint_b.get(k) {
      Some(v) => v
      None => 0L
    }
    joint_b.set(k, prev + h.weight)
    if !keys.contains(k) {
      keys.push(k)
      traj_by_key.set(k, h.trajectory)
    }
  }

  for k in sort_strings(keys) {
    let wa = match joint_a.get(k) {
      Some(v) => v
      None => 0L
    }
    let wb = match joint_b.get(k) {
      Some(v) => v
      None => 0L
    }
    if !fractions_equal(wa, total_a, wb, total_b) {
      let traj = match traj_by_key.get(k) {
        Some(t) => t
        None => []
      }
      return CorrelationOnlyDifference(traj, wa, total_a, wb, total_b)
    }
  }

  JointlyEquivalent
}
