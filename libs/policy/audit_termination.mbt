///|
/// Bounded Risk-Tiered Audit Termination & External Tie-Breaker Arbitration Engine.
/// Pure, total, deterministic across native, wasm, wasm-gc, and js.

///|
#derive(Eq, Debug)
pub(all) enum AuditTier {
  T0
  T1
  T2
  T3
}

///|
#derive(Eq, Debug)
pub(all) struct PolicyCaps {
  t0 : Int
  t1 : Int
  t2 : Int
  t3 : Int
}

///|
#derive(Eq, Debug)
pub(all) enum AuditEvidence {
  Proved
  Passed
  Failed
  Disproved
  Counterexample
  Timeout
  Unknown
  Unsupported
  Cancelled
  ToolError
}

///|
#derive(Eq, Debug)
pub(all) enum Severity {
  Critical
  High
  Medium
  Low
}

///|
#derive(Eq, Debug)
pub(all) enum FindingClass {
  Discovery
  FixVerification
  FixRegression
  LateWithReproducer
}

///|
#derive(Eq, Debug)
pub(all) enum FindingStatus {
  Open
  Closed
  Deferred
  Disputed
}

///|
#derive(Eq, Debug)
pub(all) struct GateReceipt {
  gate : String
  tree : String
  evidence : AuditEvidence
  receipt_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct AuditFinding {
  id : String
  root_digest : String
  round_opened : Int
  severity : Severity
  finding_class : FindingClass
  path : String
  in_fix_hunk : Bool
  references_r1_id : String
  reproducer : GateReceipt?
  status : FindingStatus
}

///|
#derive(Eq, Debug)
pub(all) struct AuditRoundRecord {
  round : Int
  auditor_families : Array[String]
  tree : String
  diff_digest : String
  findings : Array[AuditFinding]
  gates : Array[GateReceipt]
  violations : Array[PolicyViolation]
}

///|
#derive(Eq, Debug)
pub(all) struct ArbitrationPacket {
  tier : AuditTier
  tree : String
  diff_digest : String
  disputed : Array[AuditFinding]
  gates : Array[GateReceipt]
  violations : Array[PolicyViolation]
  author_brief_digest : String
  auditor_brief_digest : String
  author_families : Array[String]
  auditor_families : Array[String]
  arbiter_family : String
}

///|
#derive(Eq, Debug)
pub(all) enum TieBreakerVerdict {
  Dismiss
  DeferToLedger
  UpholdFixRequired
  UpholdEscalate
  InsufficientEvidenceEscalate
  HardBlockEscalate
}

///|
#derive(Eq, Debug)
pub(all) enum AuditTerminationDecision {
  Continue(Int)
  Accepted(Array[String])
  ArbitrationRequired
  FixThenGateRecheck(Array[String])
  EscalatedToOwner(String)
}

///|
#derive(Eq, Debug)
pub(all) struct AuditState {
  tier : AuditTier
  caps : PolicyCaps
  rounds_used : Int
  rounds_left : Int
  arbitration_used : Bool
  recheck_used : Bool
  scope_digest : String
  seen_roots : Array[String]
  open_r1_ids : Array[String]
  open_ids : Array[String]
  closed_ids : Array[String]
  deferred_ids : Array[String]
  pending_fix_ids : Array[String]
  required_gates : Array[String]
  auditor_families : Array[String]
  terminal : Bool
  last_decision : AuditTerminationDecision
}

///|
fn normalize_family_id(raw : String) -> String {
  let buf = StringBuilder()
  let mut started = false
  let mut pending_spaces = 0
  for ch in raw {
    let is_ws = ch == ' ' || ch == '\t' || ch == '\n' || ch == '\r'
    if is_ws {
      if started {
        pending_spaces += 1
      }
    } else {
      if pending_spaces > 0 {
        for _ in 0..<pending_spaces {
          buf.write_char(' ')
        }
        pending_spaces = 0
      }
      started = true
      let code = ch.to_int()
      if code >= 65 && code <= 90 {
        buf.write_char((code + 32).unsafe_to_char())
      } else {
        buf.write_char(ch)
      }
    }
  }
  buf.to_string()
}

///|
fn copy_strings(xs : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    out.push(x)
  }
  out
}

///|
fn push_unique(xs : Array[String], val : String) -> Unit {
  if val != "" && !contains_str(xs, val) {
    xs.push(val)
  }
}

///|
fn remove_str(xs : Array[String], target : String) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    if x != target {
      out.push(x)
    }
  }
  out
}

///|
fn family_in_list(family : String, list : Array[String]) -> Bool {
  let target = normalize_family_id(family)
  if target == "" {
    return false
  }
  for item in list {
    if normalize_family_id(item) == target {
      return true
    }
  }
  false
}

///|
fn is_prose_doc_path(path : String) -> Bool {
  let norm = normalize_path(path)
  if norm == "" {
    return false
  }
  let base = basename(norm)
  let base_lower = normalize_family_id(base)
  let norm_lower = normalize_family_id(norm)
  if norm_lower.has_suffix(".md") ||
    norm_lower.has_suffix(".txt") ||
    norm_lower.has_suffix(".rst") ||
    norm_lower.has_suffix(".adoc") {
    return true
  }
  base_lower == "readme" ||
  base_lower == "changelog" ||
  base_lower == "license" ||
  base_lower == "notice"
}

///|
fn violation_kind_tag(kind : ViolationKind) -> String {
  match kind {
    HeldOutProtected => "HeldOutProtected"
    DeletedTest => "DeletedTest"
    SkippedTest => "SkippedTest"
    BroadenedSnapshot => "BroadenedSnapshot"
    AddedProofAxiomatized => "AddedProofAxiomatized"
    ProofDisabled => "ProofDisabled"
    WeakenedContract => "WeakenedContract"
    OperatorOverloadCheat => "OperatorOverloadCheat"
    WeakenedQuickcheck => "WeakenedQuickcheck"
    ProtectedManifestModified => "ProtectedManifestModified"
    TestInventoryViolation => "TestInventoryViolation"
    UnauthorizedProtectedPath => "UnauthorizedProtectedPath"
    InvalidReviewAuthorization => "InvalidReviewAuthorization"
    WeakeningNotApproved => "WeakeningNotApproved"
  }
}

///|
fn tier_tag(tier : AuditTier) -> String {
  match tier {
    T0 => "T0"
    T1 => "T1"
    T2 => "T2"
    T3 => "T3"
  }
}

///|
fn evidence_tag(e : AuditEvidence) -> String {
  match e {
    Proved => "Proved"
    Passed => "Passed"
    Failed => "Failed"
    Disproved => "Disproved"
    Counterexample => "Counterexample"
    Timeout => "Timeout"
    Unknown => "Unknown"
    Unsupported => "Unsupported"
    Cancelled => "Cancelled"
    ToolError => "ToolError"
  }
}

///|
/// Default reconciled round caps: T0=1, T1=2, T2=3, T3=3.
pub fn default_policy_caps() -> PolicyCaps {
  { t0: 1, t1: 2, t2: 3, t3: 3 }
}

///|
/// Configurable dissent preset pinning T3=4 when explicitly selected at episode open.
pub fn dissent_t3_four_policy_caps() -> PolicyCaps {
  { t0: 1, t1: 2, t2: 3, t3: 4 }
}

///|
/// Sanitize caps so every tier has cap >= 1 and caps are monotone across T0 <= T1 <= T2 <= T3.
pub fn sanitize_policy_caps(caps : PolicyCaps) -> PolicyCaps {
  let c0 = if caps.t0 < 1 { 1 } else { caps.t0 }
  let c1 = if caps.t1 < c0 { c0 } else { caps.t1 }
  let c2 = if caps.t2 < c1 { c1 } else { caps.t2 }
  let c3 = if caps.t3 < c2 { c2 } else { caps.t3 }
  { t0: c0, t1: c1, t2: c2, t3: c3 }
}

///|
pub fn tier_rank(tier : AuditTier) -> Int {
  match tier {
    T0 => 0
    T1 => 1
    T2 => 2
    T3 => 3
  }
}

///|
/// Monotone tier join: tiers may only latch UP, never decrease.
pub fn max_tier(a : AuditTier, b : AuditTier) -> AuditTier {
  if tier_rank(a) >= tier_rank(b) {
    a
  } else {
    b
  }
}

///|
pub fn round_cap_with(tier : AuditTier, caps : PolicyCaps) -> Int {
  let clean = sanitize_policy_caps(caps)
  match tier {
    T0 => clean.t0
    T1 => clean.t1
    T2 => clean.t2
    T3 => clean.t3
  }
}

///|
/// Default round cap lookup (1, 2, 3, 3).
pub fn round_cap(tier : AuditTier) -> Int {
  round_cap_with(tier, default_policy_caps())
}

///|
/// Deterministic Risk x Complexity tier classifier.
/// Fail-closed: unknown, negative, or missing inputs always classify as T3.
pub fn classify_tier(
  files : Array[ProtectedClassification],
  diff_lines : Int,
  files_changed : Int,
  dependents : Int,
  sensitive_scope : Bool,
  obligation_changed : Bool,
  unknown_input : Bool,
  public_interface_changed? : Bool = false,
) -> AuditTier {
  if unknown_input ||
    diff_lines < 0 ||
    files_changed < 0 ||
    dependents < 0 ||
    (files_changed > 0 && files.length() == 0) {
    return T3
  }

  let effective_files_changed = if files.length() > files_changed {
    files.length()
  } else {
    files_changed
  }

  let complexity_tier : AuditTier = if effective_files_changed <= 3 &&
    diff_lines <= 80 &&
    dependents <= 1 {
    T0
  } else if effective_files_changed <= 12 &&
    diff_lines <= 400 &&
    dependents <= 2 {
    T1
  } else if effective_files_changed <= 30 &&
    diff_lines <= 1200 &&
    dependents <= 5 {
    T2
  } else {
    T3
  }

  let mut risk_tier : AuditTier = T0
  if sensitive_scope || obligation_changed {
    risk_tier = T3
  }
  if public_interface_changed {
    risk_tier = max_tier(risk_tier, T2)
  }

  for f in files {
    let norm = normalize_path(f.path)
    if norm == "" {
      return T3
    }
    let norm_lower = normalize_family_id(norm)
    if f.never_in_context_pack {
      risk_tier = T3
    } else {
      match f.trust_class {
        HeldOutTest => risk_tier = T3
        ProofPredicateMbtp => risk_tier = T3
        QuintSpec | SnapshotGolden | PackageManifest | MoonBitTest =>
          risk_tier = max_tier(risk_tier, T2)
        Implementation =>
          if norm_lower.has_suffix(".mars") || norm_lower.has_suffix(".lean") {
            risk_tier = T3
          } else if f.requires_spec_review {
            risk_tier = T3
          } else if f.is_protected {
            risk_tier = max_tier(risk_tier, T2)
          } else if !is_prose_doc_path(norm) {
            risk_tier = max_tier(risk_tier, T1)
          }
      }
    }
  }

  max_tier(risk_tier, complexity_tier)
}

///|
/// Strictly green evidence values (`Proved` or `Passed` only).
pub fn is_green(e : AuditEvidence) -> Bool {
  match e {
    Proved | Passed => true
    Failed
    | Disproved
    | Counterexample
    | Timeout
    | Unknown
    | Unsupported
    | Cancelled
    | ToolError => false
  }
}

///|
/// Hard machine failure evidence values (`Failed`, `Disproved`, `Counterexample`).
pub fn is_hard_fail(e : AuditEvidence) -> Bool {
  match e {
    Failed | Disproved | Counterexample => true
    Proved
    | Passed
    | Timeout
    | Unknown
    | Unsupported
    | Cancelled
    | ToolError => false
  }
}

///|
pub fn is_blocking_severity(s : Severity) -> Bool {
  match s {
    Critical | High => true
    Medium | Low => false
  }
}

///|
/// A machine reproducer is verified only when bound to a non-empty gate/tree/digest
/// and carrying a decisive machine outcome (passing exploit PoC or failing/disproved/counterexample witness).
pub fn is_verified_reproducer(r : GateReceipt) -> Bool {
  r.gate != "" &&
  r.tree != "" &&
  r.receipt_digest != "" &&
  (is_green(r.evidence) || is_hard_fail(r.evidence))
}

///|
/// Canonical root digest for root-replication invariance:
/// `sha256("audit-root-v1\n" + path + "\n" + symbol + "\n" + defect_class + "\n" + mechanism)`.
pub fn compute_finding_root_digest(
  path : String,
  symbol : String,
  defect_class : String,
  mechanism : String,
) -> String {
  sha256_utf8_hex(
    "audit-root-v1\n" +
    normalize_path(path) +
    "\n" +
    symbol +
    "\n" +
    defect_class +
    "\n" +
    mechanism,
  )
}

///|
/// Canonical blinded arbitration packet digest excluding family identities.
pub fn compute_arbitration_packet_digest(p : ArbitrationPacket) -> String {
  let buf = StringBuilder()
  buf.write_string("audit-arb-packet-v1\n")
  buf.write_string(tier_tag(p.tier))
  buf.write_char('\n')
  buf.write_string(p.tree)
  buf.write_char('\n')
  buf.write_string(p.diff_digest)
  buf.write_char('\n')
  buf.write_string(p.author_brief_digest)
  buf.write_char('\n')
  buf.write_string(p.auditor_brief_digest)
  buf.write_char('\n')
  for f in p.disputed {
    buf.write_string("F:")
    buf.write_string(f.id)
    buf.write_char(':')
    buf.write_string(f.root_digest)
    buf.write_char('\n')
  }
  for g in p.gates {
    buf.write_string("G:")
    buf.write_string(g.gate)
    buf.write_char(':')
    buf.write_string(g.tree)
    buf.write_char(':')
    buf.write_string(evidence_tag(g.evidence))
    buf.write_char(':')
    buf.write_string(g.receipt_digest)
    buf.write_char('\n')
  }
  sha256_utf8_hex(buf.to_string())
}

///|
fn hard_block_core(
  tree : String,
  gates : Array[GateReceipt],
  violations : Array[PolicyViolation],
  findings : Array[AuditFinding],
  required_gates : Array[String],
) -> String? {
  // 1. Any failed/disproved/counterexample required gate
  for g in gates {
    if is_hard_fail(g.evidence) {
      return Some("hard_fail_gate:" + g.gate)
    }
  }
  // 2. Any non-green required gate (Timeout, Unknown, Unsupported, Cancelled, ToolError)
  for g in gates {
    if !is_green(g.evidence) {
      return Some("non_green_gate:" + g.gate)
    }
  }
  // 2b. Unbound or stale gate receipt
  for g in gates {
    if g.gate == "" || g.tree == "" || g.receipt_digest == "" {
      return Some("unbound_gate_receipt:" + g.gate)
    }
    if tree != "" && g.tree != tree {
      return Some("stale_gate_tree:" + g.gate)
    }
  }
  // 2c. Missing pinned required gate
  for req in required_gates {
    let mut found = false
    for g in gates {
      if g.gate == req {
        found = true
      }
    }
    if !found {
      return Some("missing_required_gate:" + req)
    }
  }
  // 3. Any PolicyViolation on diff
  if violations.length() > 0 {
    let first = violations[0]
    return Some(
      "policy_violation:" + violation_kind_tag(first.kind) + ":" + first.detail,
    )
  }
  // 4. Critical open/disputed finding with a verified machine reproducer receipt
  for f in findings {
    let active = match f.status {
      Open | Disputed => true
      Closed | Deferred => false
    }
    if active && f.severity == Critical {
      match f.reproducer {
        Some(rep) =>
          if is_verified_reproducer(rep) {
            return Some("critical_reproducer:" + f.id)
          }
        None => ()
      }
    }
  }
  None
}

///|
/// Non-waivable hard block detector evaluated BEFORE any arbiter verdict.
pub fn hard_block(record : AuditRoundRecord) -> String? {
  hard_block_core(
    record.tree,
    record.gates,
    record.violations,
    record.findings,
    [],
  )
}

///|
/// Three-class Round >= 2 admissibility and root replication invariance filter.
/// - Any finding whose `root_digest` already appears in `seen_roots` is rejected as a replication.
/// - Round 1 admits `Discovery` findings (Medium/Low route to deferred ledger and never block).
/// - Round >= 2 admits ONLY Critical/High findings in:
///   1) `FixVerification` (referencing an open R1 ID),
///   2) `FixRegression` (with `in_fix_hunk == true`), or
///   3) `LateWithReproducer` (with a verified machine `reproducer` receipt).
pub fn admissible(
  f : AuditFinding,
  round : Int,
  seen_roots : Array[String],
  open_r1_ids? : Array[String]? = None,
) -> Bool {
  if round < 1 || f.id == "" || f.root_digest == "" {
    return false
  }
  if contains_str(seen_roots, f.root_digest) {
    return false
  }
  if round == 1 {
    match f.finding_class {
      Discovery => true
      FixVerification | FixRegression | LateWithReproducer => false
    }
  } else {
    if !is_blocking_severity(f.severity) {
      return false
    }
    match f.finding_class {
      Discovery => false
      FixVerification => {
        if f.references_r1_id == "" {
          return false
        }
        match open_r1_ids {
          Some(ids) => contains_str(ids, f.references_r1_id)
          None => true
        }
      }
      FixRegression => f.in_fix_hunk
      LateWithReproducer =>
        match f.reproducer {
          Some(rep) => is_verified_reproducer(rep)
          None => false
        }
    }
  }
}

///|
/// Disjoint-family arbiter independence predicate:
/// `arbiter_family != ""` AND `arbiter_family not in author_families union auditor_families`,
/// with non-empty provenance lists (fail-closed when family provenance is omitted).
pub fn arbiter_independent(packet : ArbitrationPacket) -> Bool {
  let arb = normalize_family_id(packet.arbiter_family)
  if arb == "" ||
    packet.author_families.length() == 0 ||
    packet.auditor_families.length() == 0 {
    return false
  }
  for af in packet.author_families {
    let norm = normalize_family_id(af)
    if norm == "" || norm == arb {
      return false
    }
  }
  for rf in packet.auditor_families {
    let norm = normalize_family_id(rf)
    if norm == "" || norm == arb {
      return false
    }
  }
  true
}

///|
/// Open a new bounded audit episode with pinned tier, caps, scope digest, and required gates.
pub fn open_audit_episode(
  tier : AuditTier,
  scope_digest : String,
  caps? : PolicyCaps = default_policy_caps(),
  required_gates? : Array[String] = [],
) -> AuditState {
  let clean_caps = sanitize_policy_caps(caps)
  let cap = round_cap_with(tier, clean_caps)
  {
    tier,
    caps: clean_caps,
    rounds_used: 0,
    rounds_left: cap,
    arbitration_used: false,
    recheck_used: false,
    scope_digest,
    seen_roots: [],
    open_r1_ids: [],
    open_ids: [],
    closed_ids: [],
    deferred_ids: [],
    pending_fix_ids: [],
    required_gates: copy_strings(required_gates),
    auditor_families: [],
    terminal: false,
    last_decision: Continue(cap),
  }
}

///|
/// Provable Lyapunov termination measure.
/// Strictly decreases on every non-terminal transition (including upward tier latches),
/// and equals 0 on every terminal state.
pub fn measure(s : AuditState) -> Int {
  if s.terminal {
    0
  } else {
    let max_cap = round_cap_with(T3, s.caps)
    let cap_remaining = if max_cap > s.rounds_used {
      max_cap - s.rounds_used
    } else {
      0
    }
    let eff_rounds = if s.rounds_left > cap_remaining {
      s.rounds_left
    } else {
      cap_remaining
    }
    3 * eff_rounds +
    (if !s.arbitration_used { 2 } else { 0 }) +
    (if !s.recheck_used { 1 } else { 0 })
  }
}

///|
/// Fixed-tier local Lyapunov measure matching `3*rounds_left + 2*(!arbitration_used) + 1*(!recheck_used)`.
pub fn tier_local_measure(s : AuditState) -> Int {
  if s.terminal {
    0
  } else {
    let rl = if s.rounds_left > 0 { s.rounds_left } else { 0 }
    3 * rl +
    (if !s.arbitration_used { 2 } else { 0 }) +
    (if !s.recheck_used { 1 } else { 0 })
  }
}

///|
fn seal_terminal_escalation(
  s : AuditState,
  reason : String,
  mark_arbitration_used? : Bool = false,
  mark_recheck_used? : Bool = false,
) -> (AuditState, AuditTerminationDecision) {
  let decision = EscalatedToOwner(reason)
  let next : AuditState = {
    ..s,
    rounds_left: 0,
    arbitration_used: s.arbitration_used || mark_arbitration_used,
    recheck_used: s.recheck_used || mark_recheck_used,
    terminal: true,
    last_decision: decision,
  }
  (next, decision)
}

///|
/// Execute one bounded audit round.
/// - Terminal states are absorbing (idempotent replay).
/// - Rejects any round past cap (`rounds_left <= 0`) or out-of-order round number.
/// - Optional `new_tier` may only latch UP (never decreases; `rounds_used` never resets).
/// - Enforces Round >= 2 three-class admissibility, root replication invariance, and non-waivable hard blocks.
pub fn step_round(
  state : AuditState,
  record : AuditRoundRecord,
  new_tier? : AuditTier? = None,
) -> (AuditState, AuditTerminationDecision) {
  if state.terminal {
    return (state, state.last_decision)
  }
  if state.rounds_left <= 0 || state.arbitration_used {
    return seal_terminal_escalation(state, "round_after_cap")
  }
  let expected_round = state.rounds_used + 1
  if record.round != expected_round {
    return seal_terminal_escalation(state, "unexpected_round_number")
  }

  let effective_tier = match new_tier {
    Some(t) => max_tier(state.tier, t)
    None => state.tier
  }
  let effective_cap = round_cap_with(effective_tier, state.caps)
  if state.rounds_used >= effective_cap {
    return seal_terminal_escalation(state, "round_after_cap")
  }

  let new_rounds_used = state.rounds_used + 1
  let new_rounds_left = if effective_cap > new_rounds_used {
    effective_cap - new_rounds_used
  } else {
    0
  }

  let new_auditor_families = copy_strings(state.auditor_families)
  for fam in record.auditor_families {
    let norm = normalize_family_id(fam)
    if norm != "" {
      push_unique(new_auditor_families, norm)
    }
  }

  let new_seen_roots = copy_strings(state.seen_roots)
  let mut new_open_ids = copy_strings(state.open_ids)
  let mut new_closed_ids = copy_strings(state.closed_ids)
  let new_deferred_ids = copy_strings(state.deferred_ids)
  let new_open_r1_ids = copy_strings(state.open_r1_ids)

  let hb = hard_block_core(
    record.tree,
    record.gates,
    record.violations,
    record.findings,
    state.required_gates,
  )
  let gates_ready_for_t3_close = record.gates.length() > 0 && hb is None

  // Pass 1: process explicit Closed transitions on previously open items (Round >= 2).
  if record.round >= 2 {
    for f in record.findings {
      if f.status == Closed &&
        contains_str(new_open_ids, f.id) &&
        !contains_str(new_closed_ids, f.id) {
        if effective_tier != T3 || gates_ready_for_t3_close {
          new_open_ids = remove_str(new_open_ids, f.id)
          push_unique(new_closed_ids, f.id)
        }
      }
    }
  }

  // Pass 2: admit or reject non-Closed findings using the 3-class rule and root replication invariance.
  let mut admitted_new_blocking = 0
  for f in record.findings {
    if f.status == Closed {
      continue
    }
    if contains_str(new_seen_roots, f.root_digest) {
      // Root replication: strictly ignored; cannot reopen Closed findings or add weight.
      continue
    }
    if admissible(
      f,
      record.round,
      new_seen_roots,
      open_r1_ids=Some(state.open_r1_ids),
    ) {
      push_unique(new_seen_roots, f.root_digest)
      if is_blocking_severity(f.severity) {
        if !contains_str(new_closed_ids, f.id) {
          push_unique(new_open_ids, f.id)
          if record.round == 1 {
            push_unique(new_open_r1_ids, f.id)
          }
          admitted_new_blocking += 1
        } else if f.finding_class == LateWithReproducer {
          // A new contradicting machine reproducer (new root_digest) may reopen a closed finding.
          new_closed_ids = remove_str(new_closed_ids, f.id)
          push_unique(new_open_ids, f.id)
          admitted_new_blocking += 1
        }
      } else {
        // Medium/Low findings never block; route to deferred ledger.
        push_unique(new_deferred_ids, f.id)
      }
    } else {
      // Non-replicated inadmissible findings (e.g., prose-only late discovery, Medium/Low at R>=2)
      // go to the deferred ledger and never block.
      if f.id != "" && !contains_str(new_open_ids, f.id) {
        push_unique(new_deferred_ids, f.id)
      }
    }
  }

  // Retain only still-open R1 IDs for subsequent rounds' FixVerification references.
  let filtered_open_r1 : Array[String] = []
  for id in new_open_r1_ids {
    if contains_str(new_open_ids, id) {
      filtered_open_r1.push(id)
    }
  }

  let can_accept = hb is None &&
    record.gates.length() > 0 &&
    new_open_ids.length() == 0 &&
    admitted_new_blocking == 0

  let (decision, is_terminal) : (AuditTerminationDecision, Bool) = if can_accept {
    (Accepted(copy_strings(new_deferred_ids)), true)
  } else if new_rounds_left > 0 {
    (Continue(new_rounds_left), false)
  } else {
    // Reached cap (`new_rounds_left == 0`).
    match hb {
      Some(reason) => (EscalatedToOwner("hard_block:" + reason), true)
      None =>
        if record.gates.length() == 0 {
          (EscalatedToOwner("missing_gate_receipts"), true)
        } else {
          (ArbitrationRequired, false)
        }
    }
  }

  let next : AuditState = {
    ..state,
    tier: effective_tier,
    rounds_used: new_rounds_used,
    rounds_left: if is_terminal { 0 } else { new_rounds_left },
    seen_roots: new_seen_roots,
    open_r1_ids: filtered_open_r1,
    open_ids: new_open_ids,
    closed_ids: new_closed_ids,
    deferred_ids: new_deferred_ids,
    auditor_families: new_auditor_families,
    terminal: is_terminal,
    last_decision: decision,
  }
  (next, decision)
}

///|
fn lookup_verdict(
  verdicts : Array[(String, TieBreakerVerdict)],
  id : String,
) -> TieBreakerVerdict {
  let mut found : TieBreakerVerdict? = None
  for pair in verdicts {
    if pair.0 == id {
      match found {
        None => found = Some(pair.1)
        Some(prev) =>
          if prev != pair.1 {
            // Conflicting duplicate verdicts for the same disputed ID fail closed.
            return UpholdEscalate
          }
      }
    }
  }
  match found {
    Some(v) => v
    // Missing verdict for any disputed ID counts as UpholdEscalate.
    None => UpholdEscalate
  }
}

///|
/// One-shot blinded disjoint-family external tie-breaker arbitration at cap.
/// - Terminal states are absorbing.
/// - Requires `rounds_left == 0 && !arbitration_used`.
/// - Enforces non-waivable hard blocks BEFORE any arbiter verdict (overriding `Dismiss`).
/// - Enforces strict disjointness: `arbiter_family not in author_families union auditor_families`.
/// - Missing verdict for any disputed/open ID counts as `UpholdEscalate`.
pub fn step_arbitrate(
  state : AuditState,
  packet : ArbitrationPacket,
  verdicts : Array[(String, TieBreakerVerdict)],
) -> (AuditState, AuditTerminationDecision) {
  if state.terminal {
    return (state, state.last_decision)
  }
  if state.arbitration_used {
    return seal_terminal_escalation(
      state,
      "arbitration_already_used",
      mark_arbitration_used=true,
    )
  }
  if state.rounds_left > 0 {
    return seal_terminal_escalation(
      state,
      "arbitration_before_cap",
      mark_arbitration_used=true,
    )
  }

  // Non-waivable hard blocks dominate BEFORE any arbiter verdict is consulted.
  match
    hard_block_core(
      packet.tree,
      packet.gates,
      packet.violations,
      packet.disputed,
      state.required_gates,
    ) {
    Some(reason) =>
      return seal_terminal_escalation(
        state,
        "hard_block:" + reason,
        mark_arbitration_used=true,
      )
    None => ()
  }

  // Strict disjoint-family independence against both packet and cumulative episode auditor families.
  if !arbiter_independent(packet) ||
    family_in_list(packet.arbiter_family, state.auditor_families) {
    return seal_terminal_escalation(
      state,
      "no_disjoint_arbiter_family",
      mark_arbitration_used=true,
    )
  }

  if packet.gates.length() == 0 {
    return seal_terminal_escalation(
      state,
      "missing_gate_receipts",
      mark_arbitration_used=true,
    )
  }

  if packet.tree == "" ||
    packet.diff_digest == "" ||
    packet.author_brief_digest == "" ||
    packet.auditor_brief_digest == "" {
    return seal_terminal_escalation(
      state,
      "incomplete_arbitration_packet",
      mark_arbitration_used=true,
    )
  }

  // Collect every disputed blocking finding ID (union of packet.disputed and state.open_ids).
  let required_ids : Array[String] = []
  for f in packet.disputed {
    if is_blocking_severity(f.severity) {
      push_unique(required_ids, f.id)
    }
  }
  for id in state.open_ids {
    push_unique(required_ids, id)
  }

  let new_deferred_ids = copy_strings(state.deferred_ids)
  let fix_ids : Array[String] = []
  let mut escalation_reason : String? = None

  for id in required_ids {
    let v = lookup_verdict(verdicts, id)
    match v {
      HardBlockEscalate =>
        if escalation_reason is None {
          escalation_reason = Some("arbiter_hard_block:" + id)
        }
      InsufficientEvidenceEscalate =>
        if escalation_reason is None {
          escalation_reason = Some("insufficient_evidence:" + id)
        }
      UpholdEscalate =>
        if escalation_reason is None {
          escalation_reason = Some("upheld_escalate:" + id)
        }
      UpholdFixRequired => push_unique(fix_ids, id)
      DeferToLedger => push_unique(new_deferred_ids, id)
      Dismiss => ()
    }
  }

  match escalation_reason {
    Some(reason) =>
      seal_terminal_escalation(
        { ..state, deferred_ids: new_deferred_ids },
        reason,
        mark_arbitration_used=true,
      )
    None =>
      if fix_ids.length() > 0 {
        let decision = FixThenGateRecheck(copy_strings(fix_ids))
        let next : AuditState = {
          ..state,
          rounds_left: 0,
          arbitration_used: true,
          open_ids: copy_strings(fix_ids),
          pending_fix_ids: fix_ids,
          deferred_ids: new_deferred_ids,
          terminal: false,
          last_decision: decision,
        }
        (next, decision)
      } else {
        let decision = Accepted(copy_strings(new_deferred_ids))
        let next : AuditState = {
          ..state,
          rounds_left: 0,
          arbitration_used: true,
          open_ids: [],
          pending_fix_ids: [],
          deferred_ids: new_deferred_ids,
          terminal: true,
          last_decision: decision,
        }
        (next, decision)
      }
  }
}

///|
/// Single post-arbitration gate-receipt recheck (ZERO auditor prose).
/// Allowed at most once when `pending_fix_ids` is non-empty.
/// All gates green on a single non-empty tree + zero policy violations -> Accepted;
/// anything else -> EscalatedToOwner. Always transitions to a terminal state.
pub fn step_recheck(
  state : AuditState,
  gates : Array[GateReceipt],
  violations : Array[PolicyViolation],
) -> (AuditState, AuditTerminationDecision) {
  if state.terminal {
    return (state, state.last_decision)
  }
  if state.recheck_used {
    return seal_terminal_escalation(
      state,
      "recheck_already_used",
      mark_recheck_used=true,
    )
  }
  if !state.arbitration_used || state.pending_fix_ids.length() == 0 {
    return seal_terminal_escalation(
      state,
      "no_pending_fix_recheck",
      mark_recheck_used=true,
    )
  }
  if gates.length() == 0 {
    return seal_terminal_escalation(
      state,
      "missing_recheck_gate_receipts",
      mark_recheck_used=true,
    )
  }
  let candidate_tree = gates[0].tree
  if candidate_tree == "" {
    return seal_terminal_escalation(
      state,
      "unbound_recheck_tree",
      mark_recheck_used=true,
    )
  }
  match
    hard_block_core(candidate_tree, gates, violations, [], state.required_gates) {
    Some(reason) =>
      seal_terminal_escalation(
        state,
        "recheck_hard_block:" + reason,
        mark_recheck_used=true,
      )
    None => {
      let decision = Accepted(copy_strings(state.deferred_ids))
      let next : AuditState = {
        ..state,
        rounds_left: 0,
        recheck_used: true,
        open_ids: [],
        pending_fix_ids: [],
        terminal: true,
        last_decision: decision,
      }
      (next, decision)
    }
  }
}

///|
/// Monotonic deadline expiration.
/// Never grants another round: either seals an overdue review round at cap for arbitration
/// (only when `can_arbitrate_at_cap=true` and `!arbitration_used && rounds_left > 0`)
/// or terminates immediately as `EscalatedToOwner("expired")`.
pub fn step_expire(
  state : AuditState,
  can_arbitrate_at_cap? : Bool = false,
) -> (AuditState, AuditTerminationDecision) {
  if state.terminal {
    return (state, state.last_decision)
  }
  if can_arbitrate_at_cap && !state.arbitration_used && state.rounds_left > 0 {
    let cap = round_cap_with(state.tier, state.caps)
    if cap > state.rounds_used {
      let next : AuditState = {
        ..state,
        rounds_used: cap,
        rounds_left: 0,
        last_decision: ArbitrationRequired,
      }
      (next, ArbitrationRequired)
    } else {
      seal_terminal_escalation(state, "expired")
    }
  } else {
    seal_terminal_escalation(state, "expired")
  }
}
