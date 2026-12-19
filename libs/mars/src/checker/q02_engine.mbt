///|
/// Silverfire v1.0.0 Q02 Evidence Levels & Ordered Closure Engine (`Q02-01`..`Q02-58`).
///
/// Core lattice invariants and 9-test closure ordering are formally proved in
/// `hoskinson/agentic_mars/src/checker/proofs` under BOTH default and `--machine-int`
/// preludes and invoked directly here with zero drift (WD-SF-007, WD-SF-008).

///|
/// Non-upgradable four-tier evidence lattice (`L0`..`L3`).
#derive(Eq, @debug.Debug)
pub(all) enum EvidenceLevel {
  L0
  L1
  L2
  L3
}

///|
pub fn EvidenceLevel::to_rank(self : EvidenceLevel) -> Int {
  match self {
    L0 => 0
    L1 => 1
    L2 => 2
    L3 => 3
  }
}

///|
pub fn EvidenceLevel::from_rank(rank : Int) -> EvidenceLevel {
  if rank >= 3 {
    L3
  } else if rank == 2 {
    L2
  } else if rank == 1 {
    L1
  } else {
    L0
  }
}

///|
pub fn EvidenceLevel::to_wire_string(self : EvidenceLevel) -> String {
  match self {
    L0 => "L0"
    L1 => "L1"
    L2 => "L2"
    L3 => "L3"
  }
}

///|
pub fn parse_evidence_level(s : String) -> EvidenceLevel? {
  match s {
    "L0" => Some(L0)
    "L1" => Some(L1)
    "L2" => Some(L2)
    "L3" => Some(L3)
    _ => None
  }
}

///|
pub fn min_evidence_level(
  a : EvidenceLevel,
  b : EvidenceLevel,
) -> EvidenceLevel {
  EvidenceLevel::from_rank(@proofs.min_level_rank(a.to_rank(), b.to_rank()))
}

///|
/// Strict ten-word evidence vocabulary (`Q01`, `Q02`).
/// `NEEDS-RUN` is a coordinator status for an absent Receipt, never a Receipt word.
#derive(Eq, @debug.Debug)
pub(all) enum EvidenceVerdict {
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
pub fn EvidenceVerdict::to_wire_string(self : EvidenceVerdict) -> String {
  match self {
    Proved => "proved"
    Passed => "passed"
    Failed => "failed"
    Disproved => "disproved"
    Counterexample => "counterexample"
    Timeout => "timeout"
    Unknown => "unknown"
    Unsupported => "unsupported"
    Cancelled => "cancelled"
    ToolError => "tool-error"
  }
}

///|
pub fn parse_evidence_verdict(s : String) -> EvidenceVerdict? {
  match s {
    "proved" => Some(Proved)
    "passed" => Some(Passed)
    "failed" => Some(Failed)
    "disproved" => Some(Disproved)
    "counterexample" => Some(Counterexample)
    "timeout" => Some(Timeout)
    "unknown" => Some(Unknown)
    "unsupported" => Some(Unsupported)
    "cancelled" => Some(Cancelled)
    "tool-error" => Some(ToolError)
    _ => None
  }
}

///|
/// Computed closure statuses for formal obligation rows (`Q02-02`..`Q02-05`, `Q02-17`..`Q02-18`).
#derive(Eq, @debug.Debug)
pub(all) enum ClosureStatus {
  Blocked
  Assumed
  Open
  Owed
  StaleSource
  NotAudited
  Failed
  Proved
  Refuted
  ModelProved
  ImplementationProved
}

///|
pub fn ClosureStatus::to_code(self : ClosureStatus) -> Int {
  match self {
    Blocked => 0
    Assumed => 1
    Open => 2
    Owed => 3
    StaleSource => 4
    NotAudited => 5
    Failed => 6
    Proved => 7
    Refuted => 8
    ModelProved => 9
    ImplementationProved => 10
  }
}

///|
pub fn ClosureStatus::from_code(code : Int) -> ClosureStatus {
  match code {
    0 => Blocked
    1 => Assumed
    2 => Open
    3 => Owed
    4 => StaleSource
    5 => NotAudited
    6 => Failed
    7 => Proved
    8 => Refuted
    9 => ModelProved
    10 => ImplementationProved
    _ => Open
  }
}

///|
pub fn ClosureStatus::to_wire_string(self : ClosureStatus) -> String {
  match self {
    Blocked => "blocked"
    Assumed => "assumed"
    Open => "open"
    Owed => "owed"
    StaleSource => "stale-source"
    NotAudited => "not-audited"
    Failed => "failed"
    Proved => "proved"
    Refuted => "refuted"
    ModelProved => "model-proved"
    ImplementationProved => "implementation-proved"
  }
}

///|
pub fn parse_closure_status(s : String) -> ClosureStatus? {
  match s {
    "blocked" => Some(Blocked)
    "assumed" => Some(Assumed)
    "open" => Some(Open)
    "owed" => Some(Owed)
    "stale-source" => Some(StaleSource)
    "not-audited" => Some(NotAudited)
    "failed" => Some(Failed)
    "proved" => Some(Proved)
    "refuted" => Some(Refuted)
    "model-proved" => Some(ModelProved)
    "implementation-proved" => Some(ImplementationProved)
    _ => None
  }
}

///|
/// Closure eligibility derived strictly from the proved kernel (`Q02-17`, `Q02-18`).
pub fn ClosureStatus::eligibility(self : ClosureStatus) -> EvidenceLevel {
  EvidenceLevel::from_rank(@proofs.closure_eligibility_rank(self.to_code()))
}

///|
/// Declared Backend taxonomy across the Silverfire Q02 evidence lattice (`Q02-29`..`Q02-41`).
#derive(Eq, @debug.Debug)
pub(all) enum BackendKind {
  Lean
  Veil
  LeanBvDecide
  MoonProve
  EasyCrypt
  LlvmCtSmt
  Cbmc
  BinsecRel
  Cryptoline
  Saw
  Quint
  JasminCt
  JasminChecksafety
  UnitTest
  DifferentialTest
  Fuzz
  Dudect
  Asan
  Benchmark
  EmpiricalOther(String)
}

///|
pub fn BackendKind::canonical_name(self : BackendKind) -> String {
  match self {
    Lean => "lean"
    Veil => "veil"
    LeanBvDecide => "lean_bv_decide"
    MoonProve => "moon_prove"
    EasyCrypt => "easycrypt"
    LlvmCtSmt => "llvm_ct_smt"
    Cbmc => "cbmc"
    BinsecRel => "binsec_rel"
    Cryptoline => "cryptoline"
    Saw => "saw"
    Quint => "quint"
    JasminCt => "jasmin-ct"
    JasminChecksafety => "jasmin-checksafety"
    UnitTest => "unit-test"
    DifferentialTest => "differential-test"
    Fuzz => "fuzz"
    Dudect => "dudect"
    Asan => "asan"
    Benchmark => "benchmark"
    EmpiricalOther(name) => name
  }
}

///|
pub fn parse_backend_kind(name : String) -> BackendKind {
  match name {
    "lean" | "lean4" => Lean
    "veil" | "veil-through-lean" => Veil
    "lean_bv_decide" => LeanBvDecide
    "moon_prove" | "moon-prove" => MoonProve
    "easycrypt" | "jasmin2ec" => EasyCrypt
    "llvm_ct_smt" | "llvm-ct-smt" => LlvmCtSmt
    "cbmc" => Cbmc
    "binsec_rel" | "binsec" => BinsecRel
    "cryptoline" => Cryptoline
    "saw" => Saw
    "quint" => Quint
    "jasmin-ct" | "jasmin_ct" => JasminCt
    "jasmin-checksafety" | "jasmin_checksafety" => JasminChecksafety
    "test" | "unit-test" | "native-test" | "conformance" | "oracle-replay" =>
      UnitTest
    "differential" | "differential-test" | "sim-parity" => DifferentialTest
    "fuzz" => Fuzz
    "dudect" | "ct-receipt" => Dudect
    "asan" | "c-asan" | "c11-asan-canary" => Asan
    "benchmark" | "measurement" | "dual-host-scaling" => Benchmark
    other => EmpiricalOther(other)
  }
}

///|
pub fn BackendKind::family_code(self : BackendKind) -> Int {
  match self {
    Lean | Veil => 5
    LeanBvDecide => 4
    MoonProve | EasyCrypt => 3
    LlvmCtSmt | Cbmc | BinsecRel | Cryptoline | Saw => 2
    Quint | JasminCt | JasminChecksafety => 1
    UnitTest
    | DifferentialTest
    | Fuzz
    | Dudect
    | Asan
    | Benchmark
    | EmpiricalOther(_) => 0
  }
}

///|
pub fn BackendKind::is_smt_bmc(self : BackendKind) -> Bool {
  self.family_code() == 2
}

///|
pub fn BackendKind::is_empirical(self : BackendKind) -> Bool {
  self.family_code() == 0
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum SmtMode {
  Bounded
  Exhaustive
  Unspecified
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum ProofPolarity {
  Prove
  Refute
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum RowScopeKind {
  ModelScope
  ImplementationScope
  StatementScope
}

///|
#derive(Eq, @debug.Debug)
pub(all) enum AxiomAuditResult {
  AxiomAuditPassed
  AxiomAuditFailed(String)
}

///|
/// Structured Receipt fields evaluated by per-solver total exhaustive predicates (`Q02-39`).
/// Every field is optional (`None` = missing) and any missing required field fails closed (`false`).
#derive(Eq, @debug.Debug)
pub(all) struct SmtExhaustiveFields {
  cbmc_unwinding_assertions_enabled : Bool?
  cbmc_unwinding_assertions_passed : Bool?
  binsec_depth_cut_paths : Int?
  binsec_time_cut_paths : Int?
  binsec_path_budget_cut_paths : Int?
  llvm_all_queries_unsat : Bool?
  llvm_loop_bound_used : Bool?
  cryptoline_algebraic_goals_proved : Bool?
  cryptoline_range_goals_proved : Bool?
  cryptoline_bounded_option_used : Bool?
  saw_all_goals_proved : Bool?
  saw_bounded_unrolling_used : Bool?
}

///|
pub fn SmtExhaustiveFields::empty() -> SmtExhaustiveFields {
  {
    cbmc_unwinding_assertions_enabled: None,
    cbmc_unwinding_assertions_passed: None,
    binsec_depth_cut_paths: None,
    binsec_time_cut_paths: None,
    binsec_path_budget_cut_paths: None,
    llvm_all_queries_unsat: None,
    llvm_loop_bound_used: None,
    cryptoline_algebraic_goals_proved: None,
    cryptoline_range_goals_proved: None,
    cryptoline_bounded_option_used: None,
    saw_all_goals_proved: None,
    saw_bounded_unrolling_used: None,
  }
}

///|
/// Selected discharging member, evaluated group members, and external premises
/// recorded for one `USES ANY` group (`Q02-09`..`Q02-11`).
#derive(Eq, @debug.Debug)
pub(all) struct UsesAnySelection {
  group_index : Int
  group_members : Array[String]
  selected_member : String
  selected_level : EvidenceLevel
  selected_premises : Array[String]
}

///|
/// Bound evidence Receipt input for Q02 evaluation (`Q02-02`..`Q02-58`).
#derive(Eq, @debug.Debug)
pub(all) struct Q02EvidenceReceipt {
  backend : BackendKind
  result_word : EvidenceVerdict
  claimed_level : EvidenceLevel?
  tree_sha : String
  source_digest : String
  read_changed : Bool
  declaration_name : String
  axioms_audit : Array[String]?
  axioms_audit_raw : String?
  recorded_mode : SmtMode
  smt_fields : SmtExhaustiveFields
  quint_mutants_killed : Bool
  witness_input : String?
  witness_replay_confirmed : Bool
  reason_code : String
  consumer_row : String
  uses_any_bindings : Array[UsesAnySelection]
}

///|
pub fn Q02EvidenceReceipt::default(
  backend : BackendKind,
  result_word : EvidenceVerdict,
  tree_sha : String,
  source_digest : String,
) -> Q02EvidenceReceipt {
  {
    backend,
    result_word,
    claimed_level: None,
    tree_sha,
    source_digest,
    read_changed: false,
    declaration_name: "",
    axioms_audit: None,
    axioms_audit_raw: None,
    recorded_mode: Unspecified,
    smt_fields: SmtExhaustiveFields::empty(),
    quint_mutants_killed: false,
    witness_input: None,
    witness_replay_confirmed: false,
    reason_code: "",
    consumer_row: "",
    uses_any_bindings: [],
  }
}

///|
/// Complete Q02 input record for one formal obligation row or `L0` required observation row.
#derive(Eq, @debug.Debug)
pub(all) struct Q02RowInput {
  id : String
  is_l0_required_observation : Bool
  scope_kind : RowScopeKind
  binding_direction : ProofPolarity
  written_status : String
  assumption_authorized : Bool
  non_upgradable : Bool
  has_any_binding : Bool
  missing_required_binding : Bool
  source_stale : Bool
  declared_backend : BackendKind
  declared_proof_target : String
  plan_mode : SmtMode
  receipt : Q02EvidenceReceipt?
  current_tree_sha : String
  current_source_digest : String
  plain_uses : Array[String]
  uses_any : Array[Array[String]]
  given : Array[String]
  external_premises : Array[String]
  target_level : EvidenceLevel
  pack_floor : EvidenceLevel
  required_polarity : ProofPolarity
}

///|
pub fn Q02RowInput::formal(
  id : String,
  scope_kind : RowScopeKind,
  declared_backend : BackendKind,
) -> Q02RowInput {
  {
    id,
    is_l0_required_observation: false,
    scope_kind,
    binding_direction: Prove,
    written_status: "stubbed",
    assumption_authorized: false,
    non_upgradable: false,
    has_any_binding: true,
    missing_required_binding: false,
    source_stale: false,
    declared_backend,
    declared_proof_target: "",
    plan_mode: Unspecified,
    receipt: None,
    current_tree_sha: "",
    current_source_digest: "",
    plain_uses: [],
    uses_any: [],
    given: [],
    external_premises: [],
    target_level: L0,
    pack_floor: L0,
    required_polarity: Prove,
  }
}

///|
/// Per-row computed closure, EvidenceLevel, USES ANY selections, and satisfaction output.
#derive(Eq, @debug.Debug)
pub(all) struct Q02RowResult {
  id : String
  is_l0_required_observation : Bool
  observation_passed : Bool
  closure : ClosureStatus
  closure_eligibility : EvidenceLevel
  backend_cap : EvidenceLevel
  uses_floor : EvidenceLevel
  evidence_level : EvidenceLevel
  selected_uses_any : Array[UsesAnySelection]
  has_current_accepted_receipt : Bool
  satisfied : Bool
  audit_error : String
}

///|
/// Whole-graph evaluation output (`Q02-01`..`Q02-58`).
#derive(Eq, @debug.Debug)
pub(all) struct Q02GraphResult {
  ok : Bool
  cycle_error : String
  rows : Array[Q02RowResult]
  release_known : Bool
  release_blocked : Bool
  release_block_reasons : Array[String]
}

///|
/// Encode a MoonBit `String` (UTF-16 internally) to canonical UTF-8 bytes (`0..255`).
fn q02_utf8_bytes(s : String) -> Array[Int] {
  let out : Array[Int] = []
  for ch in s {
    let cp = ch.to_int()
    if cp <= 0x7F {
      out.push(cp)
    } else if cp <= 0x7FF {
      out.push(0xC0 | (cp >> 6))
      out.push(0x80 | (cp & 0x3F))
    } else if cp <= 0xFFFF {
      out.push(0xE0 | (cp >> 12))
      out.push(0x80 | ((cp >> 6) & 0x3F))
      out.push(0x80 | (cp & 0x3F))
    } else {
      out.push(0xF0 | (cp >> 18))
      out.push(0x80 | ((cp >> 12) & 0x3F))
      out.push(0x80 | ((cp >> 6) & 0x3F))
      out.push(0x80 | (cp & 0x3F))
    }
  }
  out
}

///|
/// Canonical UTF-8 byte-order lexicographic comparison (`-1`, `0`, `1`).
/// Avoids MoonBit's shortlex (length-first) `String::compare` (`Q02-10`).
pub fn compare_utf8_bytes(a : String, b : String) -> Int {
  let ba = q02_utf8_bytes(a)
  let bb = q02_utf8_bytes(b)
  let n = if ba.length() < bb.length() { ba.length() } else { bb.length() }
  for i = 0; i < n; i = i + 1 {
    if ba[i] < bb[i] {
      return -1
    } else if ba[i] > bb[i] {
      return 1
    }
  }
  if ba.length() < bb.length() {
    -1
  } else if ba.length() > bb.length() {
    1
  } else {
    0
  }
}

///|
fn q02_trim(s : String) -> String {
  let chars = s.to_array()
  let mut lo = 0
  let mut hi = chars.length()
  while lo < hi &&
        (chars[lo] == ' ' ||
        chars[lo] == '\t' ||
        chars[lo] == '\n' ||
        chars[lo] == '\r') {
    lo = lo + 1
  }
  while hi > lo &&
        (chars[hi - 1] == ' ' ||
        chars[hi - 1] == '\t' ||
        chars[hi - 1] == '\n' ||
        chars[hi - 1] == '\r') {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn q02_is_standard_lean_axiom(ax : String) -> Bool {
  ax == "propext" || ax == "Classical.choice" || ax == "Quot.sound"
}

///|
/// Check whether `ax` is a `bv_decide` native axiom strictly scoped to declaration `decl_name`:
/// exact form `<decl_name>._native.bv_decide.ax_<non-empty-suffix>`.
fn q02_is_scoped_bv_decide_axiom(ax : String, decl_name : String) -> Bool {
  if decl_name == "" {
    return false
  }
  let prefix = decl_name + "._native.bv_decide.ax_"
  if !ax.has_prefix(prefix) {
    return false
  }
  let suffix = ax[prefix.length():].to_owned()
  if suffix == "" {
    return false
  }
  for ch in suffix {
    let ok = (ch >= '0' && ch <= '9') ||
      (ch >= 'a' && ch <= 'z') ||
      (ch >= 'A' && ch <= 'Z') ||
      ch == '_'
    if !ok {
      return false
    }
  }
  true
}

///|
/// Parse an `axioms_audit` string (e.g. `"[propext, Quot.sound]"` or
/// `"kernel-only: [propext, D._native.bv_decide.ax_1_5]"`) into individual axiom names.
/// Returns `None` if blank/empty.
fn q02_parse_axioms_audit_str(raw : String) -> Array[String]? {
  let trimmed = q02_trim(raw)
  if trimmed == "" {
    return None
  }
  let chars = trimmed.to_array()
  let mut lb = -1
  let mut rb = -1
  for i = 0; i < chars.length(); i = i + 1 {
    if chars[i] == '[' && lb < 0 {
      lb = i
    } else if chars[i] == ']' && lb >= 0 {
      rb = i
      break
    }
  }
  let inner = if lb >= 0 && rb > lb {
    let sb = StringBuilder()
    for i = lb + 1; i < rb; i = i + 1 {
      sb.write_char(chars[i])
    }
    q02_trim(sb.to_string())
  } else {
    trimmed
  }
  if inner == "" {
    return Some([])
  }
  let out : Array[String] = []
  for part in inner.split(",") {
    let tok = q02_trim(part.to_owned())
    if tok != "" {
      out.push(tok)
    }
  }
  Some(out)
}

///|
/// Strict Lean / Veil-through-Lean axiom audit (`Q02-29`, `Q02-30`, `Q02-54`).
/// Accepts ONLY `propext`, `Classical.choice`, `Quot.sound` (and empty `Some([])` for
/// axiom-free kernel proofs like `rfl`). Rejects `None` (missing audit), `sorryAx`,
/// EVERY native axiom (`_native.*`), `Lean.ofReduceBool`, `Lean.trustCompiler`, and custom axioms.
pub fn audit_strict_lean_axioms(axioms : Array[String]?) -> AxiomAuditResult {
  match axioms {
    None => AxiomAuditFailed("strict Lean axiom audit missing axioms_audit")
    Some(list) => {
      for raw_ax in list {
        let ax = q02_trim(raw_ax)
        if ax == "" {
          continue
        }
        if ax == "sorryAx" {
          return AxiomAuditFailed("strict Lean axiom audit rejected sorryAx")
        }
        if ax == "Lean.ofReduceBool" || ax == "Lean.trustCompiler" {
          return AxiomAuditFailed(
            "strict Lean axiom audit rejected compiler axiom '" + ax + "'",
          )
        }
        if ax.contains("_native.") || ax.contains("._native") {
          return AxiomAuditFailed(
            "strict Lean axiom audit rejected native axiom '" + ax + "'",
          )
        }
        if !q02_is_standard_lean_axiom(ax) {
          return AxiomAuditFailed(
            "strict Lean axiom audit rejected non-standard axiom '" + ax + "'",
          )
        }
      }
      AxiomAuditPassed
    }
  }
}

///|
/// Mandatory `lean_bv_decide` lane axiom audit (`Q02-31`..`Q02-35`, `Q02-53`).
/// Runs unconditionally at EVERY claimed level.
/// - Rejects missing (`None`), empty raw string (`""`), or empty array (`[]`) (`Q02-35`).
/// - Rejects `sorryAx`, `_native.native_decide`, `Lean.ofReduceBool`, `Lean.trustCompiler` (`Q02-34`).
/// - Accepts ONLY `propext`, `Classical.choice`, `Quot.sound`, and
///   `<decl_name>._native.bv_decide.ax_*` scoped to the audited declaration (`Q02-33`).
pub fn audit_lean_bv_decide_axioms(
  axioms : Array[String]?,
  raw : String?,
  decl_name : String,
) -> AxiomAuditResult {
  let resolved : Array[String] = match axioms {
    Some(arr) => arr
    None =>
      match raw {
        Some(s) =>
          match q02_parse_axioms_audit_str(s) {
            Some(arr) => arr
            None =>
              return AxiomAuditFailed(
                "lean_bv_decide lane audit rejected empty axioms_audit string",
              )
          }
        None =>
          return AxiomAuditFailed(
            "lean_bv_decide lane audit rejected missing axioms_audit field",
          )
      }
  }
  match raw {
    Some(s) =>
      if q02_trim(s) == "" {
        return AxiomAuditFailed(
          "lean_bv_decide lane audit rejected empty axioms_audit string",
        )
      }
    None => ()
  }
  let mut non_empty_count = 0
  for raw_ax in resolved {
    let ax = q02_trim(raw_ax)
    if ax == "" {
      continue
    }
    non_empty_count = non_empty_count + 1
    if ax == "sorryAx" {
      return AxiomAuditFailed("lean_bv_decide lane audit rejected sorryAx")
    }
    if ax.contains("_native.native_decide") || ax.contains("native_decide") {
      return AxiomAuditFailed(
        "lean_bv_decide lane audit rejected native_decide axiom '" + ax + "'",
      )
    }
    if ax == "Lean.ofReduceBool" || ax == "Lean.trustCompiler" {
      return AxiomAuditFailed(
        "lean_bv_decide lane audit rejected forbidden axiom '" + ax + "'",
      )
    }
    if !q02_is_standard_lean_axiom(ax) &&
      !q02_is_scoped_bv_decide_axiom(ax, decl_name) {
      return AxiomAuditFailed(
        "lean_bv_decide lane audit rejected axiom '" +
        ax +
        "' outside allow-list for declaration '" +
        decl_name +
        "'",
      )
    }
  }
  if non_empty_count == 0 {
    return AxiomAuditFailed(
      "lean_bv_decide lane audit rejected empty axioms_audit array",
    )
  }
  AxiomAuditPassed
}

///|
/// Convenience wrapper auditing a string `axioms_audit` field for `lean_bv_decide` (`Q02-32`..`Q02-35`).
pub fn audit_lean_bv_decide_axioms_str(
  audit_str : String,
  decl_name : String,
) -> AxiomAuditResult {
  audit_lean_bv_decide_axioms(None, Some(audit_str), decl_name)
}

///|
/// Per-solver total exhaustive predicate for the 5 SMT/BMC backends (`Q02-37`..`Q02-39`, `Q02-50`).
/// Total function: fails closed (`false`) on ANY missing (`None`) field or unrecognized backend.
pub fn eval_smt_exhaustive_predicate(
  backend : BackendKind,
  fields : SmtExhaustiveFields,
) -> Bool {
  match backend {
    Cbmc =>
      fields.cbmc_unwinding_assertions_enabled == Some(true) &&
      fields.cbmc_unwinding_assertions_passed == Some(true)
    BinsecRel =>
      fields.binsec_depth_cut_paths == Some(0) &&
      fields.binsec_time_cut_paths == Some(0) &&
      fields.binsec_path_budget_cut_paths == Some(0)
    LlvmCtSmt =>
      fields.llvm_all_queries_unsat == Some(true) &&
      fields.llvm_loop_bound_used == Some(false)
    Cryptoline =>
      fields.cryptoline_algebraic_goals_proved == Some(true) &&
      fields.cryptoline_range_goals_proved == Some(true) &&
      fields.cryptoline_bounded_option_used == Some(false)
    Saw =>
      fields.saw_all_goals_proved == Some(true) &&
      fields.saw_bounded_unrolling_used == Some(false)
    _ => false
  }
}

///|
fn q02_parse_bool_opt(m : Map[String, String], key : String) -> Bool? {
  match m.get(key) {
    Some("true") => Some(true)
    Some("false") => Some(false)
    _ => None
  }
}

///|
fn q02_parse_nonneg_int_opt(m : Map[String, String], key : String) -> Int? {
  match m.get(key) {
    Some(s) => {
      let t = q02_trim(s)
      if t == "" {
        return None
      }
      let mut acc = 0
      for ch in t {
        if ch < '0' || ch > '9' {
          return None
        }
        acc = acc * 10 + (ch.to_int() - 48)
      }
      Some(acc)
    }
    None => None
  }
}

///|
/// Map-based total exhaustive predicate adapter over raw Receipt field maps (`Q02-39`).
/// Returns `false` if any predicate field is absent or malformed.
pub fn eval_smt_exhaustive_predicate_map(
  backend : BackendKind,
  raw_fields : Map[String, String],
) -> Bool {
  let fields : SmtExhaustiveFields = {
    cbmc_unwinding_assertions_enabled: q02_parse_bool_opt(
      raw_fields, "unwinding_assertions_enabled",
    ),
    cbmc_unwinding_assertions_passed: q02_parse_bool_opt(
      raw_fields, "unwinding_assertions_passed",
    ),
    binsec_depth_cut_paths: q02_parse_nonneg_int_opt(
      raw_fields, "depth_cut_paths",
    ),
    binsec_time_cut_paths: q02_parse_nonneg_int_opt(
      raw_fields, "time_cut_paths",
    ),
    binsec_path_budget_cut_paths: q02_parse_nonneg_int_opt(
      raw_fields, "path_budget_cut_paths",
    ),
    llvm_all_queries_unsat: q02_parse_bool_opt(raw_fields, "all_queries_unsat"),
    llvm_loop_bound_used: q02_parse_bool_opt(raw_fields, "loop_bound_used"),
    cryptoline_algebraic_goals_proved: q02_parse_bool_opt(
      raw_fields, "algebraic_goals_proved",
    ),
    cryptoline_range_goals_proved: q02_parse_bool_opt(
      raw_fields, "range_goals_proved",
    ),
    cryptoline_bounded_option_used: q02_parse_bool_opt(
      raw_fields, "bounded_option_used",
    ),
    saw_all_goals_proved: q02_parse_bool_opt(raw_fields, "all_goals_proved"),
    saw_bounded_unrolling_used: q02_parse_bool_opt(
      raw_fields, "bounded_unrolling_used",
    ),
  }
  eval_smt_exhaustive_predicate(backend, fields)
}

///|
/// Receipt currency check bound to current repository tree and current source digest (`Q02-27`).
pub fn receipt_is_current(
  rec : Q02EvidenceReceipt,
  current_tree_sha : String,
  current_source_digest : String,
) -> Bool {
  current_tree_sha != "" &&
  current_source_digest != "" &&
  rec.tree_sha == current_tree_sha &&
  rec.source_digest == current_source_digest
}

///|
/// Evaluate whether `rec` satisfies the declared `Backend` accept set and mandatory audit rules
/// (`Q02-04`, `Q02-23`, `Q02-29`..`Q02-41`, `Q02-48`, `Q02-53`..`Q02-55`).
pub fn check_backend_accepts_receipt(
  declared : BackendKind,
  direction : ProofPolarity,
  rec : Q02EvidenceReceipt,
  declared_proof_target? : String = "",
) -> (Bool, String) {
  if rec.backend != declared {
    return (
      false,
      "receipt backend '" +
      rec.backend.canonical_name() +
      "' does not match declared backend '" +
      declared.canonical_name() +
      "'",
    )
  }
  if declared_proof_target != "" {
    if rec.declaration_name == "" {
      return (
        false,
        "receipt is missing required declaration_name for declared proof target '" +
        declared_proof_target +
        "'",
      )
    }
    if rec.declaration_name != declared_proof_target {
      return (
        false,
        "receipt declaration_name '" +
        rec.declaration_name +
        "' does not match declared proof target '" +
        declared_proof_target +
        "'",
      )
    }
  }
  match declared {
    Lean | Veil => {
      let word_ok = match direction {
        Prove => rec.result_word == Proved
        Refute => rec.result_word == Disproved
      }
      if !word_ok {
        return (
          false,
          "result word '" +
          rec.result_word.to_wire_string() +
          "' is outside strict Lean/Veil accept set",
        )
      }
      match audit_strict_lean_axioms(rec.axioms_audit) {
        AxiomAuditPassed => (true, "")
        AxiomAuditFailed(msg) => (false, msg)
      }
    }
    LeanBvDecide => {
      // Q02-32: ALWAYS run lean_bv_decide lane audit at EVERY claimed level.
      match
        audit_lean_bv_decide_axioms(
          rec.axioms_audit,
          rec.axioms_audit_raw,
          rec.declaration_name,
        ) {
        AxiomAuditFailed(msg) => return (false, msg)
        AxiomAuditPassed => ()
      }
      // Q02-31: Reject any L3 claim from the lean_bv_decide lane.
      if rec.claimed_level == Some(L3) {
        return (
          false,
          "lean_bv_decide lane is capped at L2 and rejects L3 claims",
        )
      }
      let word_ok = match direction {
        Prove => rec.result_word == Proved
        Refute => rec.result_word == Disproved
      }
      if !word_ok {
        return (
          false,
          "result word '" +
          rec.result_word.to_wire_string() +
          "' is outside lean_bv_decide accept set",
        )
      }
      (true, "")
    }
    MoonProve => {
      if rec.result_word == Counterexample {
        let has_witness = match rec.witness_input {
          Some(w) => q02_trim(w) != ""
          None => false
        }
        if !has_witness || !rec.witness_replay_confirmed {
          return (
            false,
            "moon_prove counterexample rejected without replay-confirmed concrete witness",
          )
        }
      }
      if rec.result_word != Proved {
        return (
          false,
          "result word '" +
          rec.result_word.to_wire_string() +
          "' is outside moon_prove accept set (requires proved)",
        )
      }
      (true, "")
    }
    EasyCrypt =>
      if rec.result_word == Proved {
        (true, "")
      } else {
        (
          false,
          "result word '" +
          rec.result_word.to_wire_string() +
          "' is outside EasyCrypt accept set (requires proved)",
        )
      }
    LlvmCtSmt | Cbmc | BinsecRel | Cryptoline | Saw =>
      if rec.result_word == Proved {
        (true, "")
      } else {
        (
          false,
          "result word '" +
          rec.result_word.to_wire_string() +
          "' is outside SMT/BMC accept set (requires proved)",
        )
      }
    Quint =>
      if rec.result_word == Passed && rec.quint_mutants_killed {
        (true, "")
      } else if rec.result_word != Passed {
        (
          false,
          "result word '" +
          rec.result_word.to_wire_string() +
          "' is outside Quint accept set (requires passed)",
        )
      } else {
        (false, "Quint model-scope row requires killed mutant matrix")
      }
    JasminCt | JasminChecksafety =>
      if rec.result_word == Passed {
        (true, "")
      } else {
        (
          false,
          "result word '" +
          rec.result_word.to_wire_string() +
          "' is outside Jasmin check accept set (requires passed)",
        )
      }
    UnitTest
    | DifferentialTest
    | Fuzz
    | Dudect
    | Asan
    | Benchmark
    | EmpiricalOther(_) =>
      // Q02-23: Empirical Backend accept set for formal obligation closure is empty.
      (
        false,
        "empirical backend '" +
        declared.canonical_name() +
        "' has cap L0 and empty accept set for formal obligation closure",
      )
  }
}

///|
/// Compute declared Backend cap using the proved kernel (`Q02-29`..`Q02-41`).
pub fn compute_backend_cap(
  declared : BackendKind,
  plan_mode : SmtMode,
  rec : Q02EvidenceReceipt?,
) -> EvidenceLevel {
  let bcode = declared.family_code()
  let plan_exh = plan_mode == Exhaustive
  let rec_exh = match rec {
    Some(r) => r.recorded_mode == Exhaustive
    None => false
  }
  let pred_exh = match rec {
    Some(r) => eval_smt_exhaustive_predicate(declared, r.smt_fields)
    None => false
  }
  let strict_ok = match rec {
    Some(r) =>
      match audit_strict_lean_axioms(r.axioms_audit) {
        AxiomAuditPassed => true
        AxiomAuditFailed(_) => false
      }
    None => false
  }
  let bv_ok = match rec {
    Some(r) =>
      r.claimed_level != Some(L3) &&
      (match
        audit_lean_bv_decide_axioms(
          r.axioms_audit,
          r.axioms_audit_raw,
          r.declaration_name,
        ) {
        AxiomAuditPassed => true
        AxiomAuditFailed(_) => false
      })
    None => false
  }
  EvidenceLevel::from_rank(
    @proofs.backend_cap_rank(
      bcode, plan_exh, rec_exh, pred_exh, strict_ok, bv_ok,
    ),
  )
}

///|
/// SEPARATE deterministic formal closure classifier (`Q02-01`..`Q02-05`, `Q02-12`..`Q02-14`,
/// `Q02-23`, Erratum E1). Delegates directly to the dual-prelude proved kernel
/// `@proofs.classify_formal_closure_code`.
///
/// Returns `(closure_status, has_current_accepted_receipt, audit_error)`.
pub fn compute_closure(
  row : Q02RowInput,
  dep_unclosed_or_undischarged : Bool,
) -> (ClosureStatus, Bool, String) {
  let is_blocked = row.written_status == "blocked"
  let is_assumed = row.written_status == "assumed"
  let read_stale = row.source_stale ||
    (match row.receipt {
      Some(r) => r.read_changed
      None => false
    })
  let (has_current_rec, accepted, err_msg) = match row.receipt {
    Some(r) =>
      if r.backend == row.declared_backend &&
        receipt_is_current(r, row.current_tree_sha, row.current_source_digest) {
        let (ok, msg) = check_backend_accepts_receipt(
          row.declared_backend,
          row.binding_direction,
          r,
          declared_proof_target=row.declared_proof_target,
        )
        (true, ok, msg)
      } else {
        (false, false, "")
      }
    None => (false, false, "")
  }
  let target_code = match row.scope_kind {
    StatementScope =>
      match row.binding_direction {
        Prove => 0
        Refute => 1
      }
    ModelScope => 2
    ImplementationScope => 3
  }
  let code = @proofs.classify_formal_closure_code(
    is_blocked,
    is_assumed,
    row.has_any_binding,
    row.missing_required_binding,
    read_stale,
    has_current_rec,
    accepted,
    dep_unclosed_or_undischarged,
    target_code,
  )
  let closure = ClosureStatus::from_code(code)
  let current_accepted = has_current_rec && accepted && !read_stale
  let final_err = if is_assumed && !row.assumption_authorized {
    "written status assumed requires TrustCatalog admits authorization"
  } else {
    err_msg
  }
  (closure, current_accepted, final_err)
}

///|
/// SEPARATE EvidenceLevel function (`Q02-01`, `Q02-06`, `Q02-15`, `Q02-17`, `Q02-18`,
/// `Q02-26`, `Q02-28`). Delegates directly to the dual-prelude proved kernel
/// `@proofs.compute_evidence_level_rank`.
pub fn compute_evidence_level(
  written_status : String,
  non_upgradable : Bool,
  closure : ClosureStatus,
  backend_cap : EvidenceLevel,
  uses_floor : EvidenceLevel,
) -> EvidenceLevel {
  let is_written_assumed = written_status == "assumed"
  let is_written_blocked = written_status == "blocked"
  let rank = @proofs.compute_evidence_level_rank(
    is_written_assumed,
    is_written_blocked,
    non_upgradable,
    closure.to_code(),
    backend_cap.to_rank(),
    uses_floor.to_rank(),
  )
  EvidenceLevel::from_rank(rank)
}

///|
/// Select the highest-level qualifying non-refuted closed member of a `USES ANY` group
/// whose external premises all reside in `consumer_given`, breaking ties by smallest
/// qualified identifier in UTF-8 byte order (`Q02-09`, `Q02-10`, `Q02-52`).
pub fn select_uses_any_member(
  group_index : Int,
  members : Array[String],
  consumer_given : Array[String],
  member_closures : Map[String, ClosureStatus],
  member_levels : Map[String, EvidenceLevel],
  member_ext_premises : Map[String, Array[String]],
) -> UsesAnySelection? {
  let given_set : Map[String, Bool] = Map([])
  for g in consumer_given {
    given_set[g] = true
  }
  let mut best_id = ""
  let mut best_lvl = L0
  let mut best_premises : Array[String] = []
  let mut found = false
  for m in members {
    let mc = match member_closures.get(m) {
      Some(c) => c
      None => continue
    }
    let ext = member_ext_premises.get(m).unwrap_or([])
    let mut all_in_given = true
    for p in ext {
      if !given_set.contains(p) {
        all_in_given = false
        break
      }
    }
    if !@proofs.uses_any_member_qualifies_kernel(mc.to_code(), all_in_given) {
      continue
    }
    let mlvl = member_levels.get(m).unwrap_or(L0)
    if !found ||
      mlvl.to_rank() > best_lvl.to_rank() ||
      (mlvl.to_rank() == best_lvl.to_rank() &&
      compare_utf8_bytes(m, best_id) < 0) {
      found = true
      best_id = m
      best_lvl = mlvl
      best_premises = ext
    }
  }
  if found {
    Some({
      group_index,
      group_members: members.copy(),
      selected_member: best_id,
      selected_level: best_lvl,
      selected_premises: best_premises.copy(),
    })
  } else {
    None
  }
}

///|
/// Compute the `USES` floor from plain `USES` dependencies and the selected member
/// of each `USES ANY` group (`Q02-07`, `Q02-08`). Neutral identity without dependencies is `L3`.
pub fn compute_uses_floor(
  plain_uses : Array[String],
  selected_groups : Array[UsesAnySelection],
  member_levels : Map[String, EvidenceLevel],
) -> EvidenceLevel {
  let mut floor_rank = @proofs.neutral_uses_floor_rank()
  for u in plain_uses {
    let dlvl = member_levels.get(u).unwrap_or(L0)
    floor_rank = @proofs.combine_uses_floor_rank(floor_rank, dlvl.to_rank())
  }
  for sel in selected_groups {
    floor_rank = @proofs.combine_uses_floor_rank(
      floor_rank,
      sel.selected_level.to_rank(),
    )
  }
  EvidenceLevel::from_rank(floor_rank)
}

///|
/// Attach evaluated `USES ANY` selections to a consumer evidence Receipt (`Q02-11`).
pub fn attach_uses_any_selections_to_receipt(
  rec : Q02EvidenceReceipt,
  selections : Array[UsesAnySelection],
) -> Q02EvidenceReceipt {
  { ..rec, uses_any_bindings: selections.copy() }
}

///|
fn q02_smt_mode_to_wire(m : SmtMode) -> String {
  match m {
    Bounded => "bounded"
    Exhaustive => "exhaustive"
    Unspecified => "unspecified"
  }
}

///|
fn q02_parse_smt_mode(s : String) -> Result[SmtMode, String] {
  match s {
    "bounded" => Ok(Bounded)
    "exhaustive" => Ok(Exhaustive)
    "unspecified" | "" => Ok(Unspecified)
    other => Err("invalid SmtMode '" + other + "'")
  }
}

///|
fn q02_json_str_array(arr : Array[String]) -> Json {
  let out : Array[Json] = []
  for s in arr {
    out.push(Json::string(s))
  }
  Json::array(out)
}

///|
fn q02_json_decode_str_array(
  v : Json?,
  field_name : String,
) -> Result[Array[String], String] {
  match v {
    Some(Array(xs)) => {
      let out : Array[String] = []
      for item in xs {
        match item {
          String(s) => out.push(s)
          _ => return Err("expected string element in '" + field_name + "'")
        }
      }
      Ok(out)
    }
    None => Ok([])
    Some(_) => Err("expected array for '" + field_name + "'")
  }
}

///|
fn q02_json_opt_bool(v : Json?) -> Bool? {
  match v {
    Some(True) => Some(true)
    Some(False) => Some(false)
    _ => None
  }
}

///|
fn q02_json_opt_int(v : Json?) -> Int? {
  match v {
    Some(Number(n, ..)) => Some(n.to_int())
    _ => None
  }
}

///|
fn q02_json_opt_string(v : Json?) -> String? {
  match v {
    Some(String(s)) => Some(s)
    _ => None
  }
}

///|
fn q02_json_put_opt_bool(
  obj : Map[String, Json],
  key : String,
  v : Bool?,
) -> Unit {
  match v {
    Some(b) => obj[key] = Json::boolean(b)
    None => ()
  }
}

///|
fn q02_json_put_opt_int(
  obj : Map[String, Json],
  key : String,
  v : Int?,
) -> Unit {
  match v {
    Some(n) => obj[key] = Json::number(n.to_double())
    None => ()
  }
}

///|
/// Encode one `UsesAnySelection` to canonical JSON (`Q02-11`).
pub fn encode_uses_any_selection_json(sel : UsesAnySelection) -> Json {
  let obj : Map[String, Json] = Map([])
  obj["group_index"] = Json::number(sel.group_index.to_double())
  obj["group_members"] = q02_json_str_array(sel.group_members)
  obj["selected_member"] = Json::string(sel.selected_member)
  obj["selected_level"] = Json::string(sel.selected_level.to_wire_string())
  obj["selected_premises"] = q02_json_str_array(sel.selected_premises)
  Json::object(obj)
}

///|
/// Decode one `UsesAnySelection` from JSON (`Q02-11`).
pub fn decode_uses_any_selection_json(
  v : Json,
) -> Result[UsesAnySelection, String] {
  match v {
    Object(m) => {
      let group_index = match m.get("group_index") {
        Some(Number(n, ..)) => {
          let gi = n.to_int()
          if gi < 0 || gi.to_double() != n {
            return Err("uses_any_bindings group_index must be a non-negative integer")
          }
          gi
        }
        _ => return Err("uses_any_bindings entry missing numeric group_index")
      }
      let group_members = match
        q02_json_decode_str_array(m.get("group_members"), "group_members") {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
      let selected_member = match m.get("selected_member") {
        Some(String(s)) => s
        None => return Err("uses_any_bindings entry missing selected_member")
        Some(_) => return Err("uses_any_bindings selected_member must be string")
      }
      let selected_level = match m.get("selected_level") {
        Some(String(ls)) =>
          match parse_evidence_level(ls) {
            Some(lvl) => lvl
            None => return Err("invalid selected_level '" + ls + "'")
          }
        None => L0
        Some(_) => return Err("uses_any_bindings selected_level must be string")
      }
      let selected_premises = match
        q02_json_decode_str_array(
          m.get("selected_premises"),
          "selected_premises",
        ) {
        Ok(xs) => xs
        Err(e) => return Err(e)
      }
      Ok({
        group_index,
        group_members,
        selected_member,
        selected_level,
        selected_premises,
      })
    }
    _ => Err("uses_any_bindings entry must be a JSON object")
  }
}

///|
/// Encode a `USES ANY` bindings array to a JSON string (`Q02-11`).
pub fn encode_uses_any_bindings_json(
  selections : Array[UsesAnySelection],
) -> String {
  let arr : Array[Json] = []
  for sel in selections {
    arr.push(encode_uses_any_selection_json(sel))
  }
  Json::array(arr).stringify()
}

///|
/// Decode a `USES ANY` bindings JSON array string (`Q02-11`).
pub fn decode_uses_any_bindings_json(
  raw : String,
) -> Result[Array[UsesAnySelection], String] {
  let parsed = @json.parse(raw) catch {
    e => return Err("invalid uses_any_bindings JSON: " + e.to_string())
  }
  match parsed {
    Array(xs) => {
      let out : Array[UsesAnySelection] = []
      for item in xs {
        match decode_uses_any_selection_json(item) {
          Ok(sel) => out.push(sel)
          Err(e) => return Err(e)
        }
      }
      Ok(out)
    }
    _ => Err("uses_any_bindings JSON root must be an array")
  }
}

///|
/// Encode a complete `Q02EvidenceReceipt` (including persisted `uses_any_bindings`)
/// to JSON for storage and round-trip gate verification (`Q02-11`).
pub fn encode_q02_evidence_receipt_json(rec : Q02EvidenceReceipt) -> String {
  let obj : Map[String, Json] = Map([])
  obj["backend"] = Json::string(rec.backend.canonical_name())
  obj["result_word"] = Json::string(rec.result_word.to_wire_string())
  match rec.claimed_level {
    Some(lvl) => obj["claimed_level"] = Json::string(lvl.to_wire_string())
    None => ()
  }
  obj["tree_sha"] = Json::string(rec.tree_sha)
  obj["source_digest"] = Json::string(rec.source_digest)
  obj["read_changed"] = Json::boolean(rec.read_changed)
  obj["declaration_name"] = Json::string(rec.declaration_name)
  match rec.axioms_audit {
    Some(axs) => obj["axioms_audit"] = q02_json_str_array(axs)
    None => ()
  }
  match rec.axioms_audit_raw {
    Some(raw) => obj["axioms_audit_raw"] = Json::string(raw)
    None => ()
  }
  obj["recorded_mode"] = Json::string(q02_smt_mode_to_wire(rec.recorded_mode))
  let smt : Map[String, Json] = Map([])
  q02_json_put_opt_bool(
    smt,
    "cbmc_unwinding_assertions_enabled",
    rec.smt_fields.cbmc_unwinding_assertions_enabled,
  )
  q02_json_put_opt_bool(
    smt,
    "cbmc_unwinding_assertions_passed",
    rec.smt_fields.cbmc_unwinding_assertions_passed,
  )
  q02_json_put_opt_int(
    smt,
    "binsec_depth_cut_paths",
    rec.smt_fields.binsec_depth_cut_paths,
  )
  q02_json_put_opt_int(
    smt,
    "binsec_time_cut_paths",
    rec.smt_fields.binsec_time_cut_paths,
  )
  q02_json_put_opt_int(
    smt,
    "binsec_path_budget_cut_paths",
    rec.smt_fields.binsec_path_budget_cut_paths,
  )
  q02_json_put_opt_bool(
    smt,
    "llvm_all_queries_unsat",
    rec.smt_fields.llvm_all_queries_unsat,
  )
  q02_json_put_opt_bool(
    smt,
    "llvm_loop_bound_used",
    rec.smt_fields.llvm_loop_bound_used,
  )
  q02_json_put_opt_bool(
    smt,
    "cryptoline_algebraic_goals_proved",
    rec.smt_fields.cryptoline_algebraic_goals_proved,
  )
  q02_json_put_opt_bool(
    smt,
    "cryptoline_range_goals_proved",
    rec.smt_fields.cryptoline_range_goals_proved,
  )
  q02_json_put_opt_bool(
    smt,
    "cryptoline_bounded_option_used",
    rec.smt_fields.cryptoline_bounded_option_used,
  )
  q02_json_put_opt_bool(
    smt,
    "saw_all_goals_proved",
    rec.smt_fields.saw_all_goals_proved,
  )
  q02_json_put_opt_bool(
    smt,
    "saw_bounded_unrolling_used",
    rec.smt_fields.saw_bounded_unrolling_used,
  )
  obj["smt_fields"] = Json::object(smt)
  obj["quint_mutants_killed"] = Json::boolean(rec.quint_mutants_killed)
  match rec.witness_input {
    Some(w) => obj["witness_input"] = Json::string(w)
    None => ()
  }
  obj["witness_replay_confirmed"] = Json::boolean(rec.witness_replay_confirmed)
  obj["reason_code"] = Json::string(rec.reason_code)
  if rec.consumer_row != "" {
    obj["consumer_row"] = Json::string(rec.consumer_row)
  }
  let ua : Array[Json] = []
  for sel in rec.uses_any_bindings {
    ua.push(encode_uses_any_selection_json(sel))
  }
  obj["uses_any_bindings"] = Json::array(ua)
  Json::object(obj).stringify()
}

///|
/// Decode a `Q02EvidenceReceipt` (including persisted `uses_any_bindings`)
/// from JSON (`Q02-11`).
pub fn decode_q02_evidence_receipt_json(
  raw : String,
) -> Result[Q02EvidenceReceipt, String] {
  let parsed = @json.parse(raw, reject_duplicate_keys=true) catch {
    e => return Err("invalid Q02EvidenceReceipt JSON: " + e.to_string())
  }
  match parsed {
    Object(m) => {
      let backend = match m.get("backend") {
        Some(String(bs)) if bs != "" => parse_backend_kind(bs)
        _ => return Err("Q02EvidenceReceipt missing backend")
      }
      let result_word = match m.get("result_word") {
        Some(String(ws)) =>
          match parse_evidence_verdict(ws) {
            Some(v) => v
            None => return Err("invalid result_word '" + ws + "'")
          }
        _ => return Err("Q02EvidenceReceipt missing result_word")
      }
      let claimed_level = match m.get("claimed_level") {
        Some(String(ls)) =>
          match parse_evidence_level(ls) {
            Some(lvl) => Some(lvl)
            None => return Err("invalid claimed_level '" + ls + "'")
          }
        Some(Null) | None => None
        Some(_) => return Err("claimed_level must be string")
      }
      let tree_sha = match m.get("tree_sha") {
        Some(String(s)) => s
        _ => return Err("Q02EvidenceReceipt missing tree_sha")
      }
      let source_digest = match m.get("source_digest") {
        Some(String(s)) => s
        _ => return Err("Q02EvidenceReceipt missing source_digest")
      }
      let read_changed = match m.get("read_changed") {
        Some(True) => true
        Some(False) | None => false
        Some(_) => return Err("read_changed must be boolean")
      }
      let declaration_name = q02_json_opt_string(m.get("declaration_name")).unwrap_or(
        "",
      )
      let axioms_audit : Array[String]? = match m.get("axioms_audit") {
        Some(Array(_)) =>
          match q02_json_decode_str_array(m.get("axioms_audit"), "axioms_audit") {
            Ok(xs) => Some(xs)
            Err(e) => return Err(e)
          }
        Some(Null) | None => None
        Some(_) => return Err("axioms_audit must be string array")
      }
      let axioms_audit_raw = q02_json_opt_string(m.get("axioms_audit_raw"))
      let recorded_mode = match m.get("recorded_mode") {
        Some(String(ms)) =>
          match q02_parse_smt_mode(ms) {
            Ok(md) => md
            Err(e) => return Err(e)
          }
        None => Unspecified
        Some(_) => return Err("recorded_mode must be string")
      }
      let smt_fields : SmtExhaustiveFields = match m.get("smt_fields") {
        Some(Object(sm)) =>
          {
            cbmc_unwinding_assertions_enabled: q02_json_opt_bool(
              sm.get("cbmc_unwinding_assertions_enabled"),
            ),
            cbmc_unwinding_assertions_passed: q02_json_opt_bool(
              sm.get("cbmc_unwinding_assertions_passed"),
            ),
            binsec_depth_cut_paths: q02_json_opt_int(
              sm.get("binsec_depth_cut_paths"),
            ),
            binsec_time_cut_paths: q02_json_opt_int(
              sm.get("binsec_time_cut_paths"),
            ),
            binsec_path_budget_cut_paths: q02_json_opt_int(
              sm.get("binsec_path_budget_cut_paths"),
            ),
            llvm_all_queries_unsat: q02_json_opt_bool(
              sm.get("llvm_all_queries_unsat"),
            ),
            llvm_loop_bound_used: q02_json_opt_bool(
              sm.get("llvm_loop_bound_used"),
            ),
            cryptoline_algebraic_goals_proved: q02_json_opt_bool(
              sm.get("cryptoline_algebraic_goals_proved"),
            ),
            cryptoline_range_goals_proved: q02_json_opt_bool(
              sm.get("cryptoline_range_goals_proved"),
            ),
            cryptoline_bounded_option_used: q02_json_opt_bool(
              sm.get("cryptoline_bounded_option_used"),
            ),
            saw_all_goals_proved: q02_json_opt_bool(
              sm.get("saw_all_goals_proved"),
            ),
            saw_bounded_unrolling_used: q02_json_opt_bool(
              sm.get("saw_bounded_unrolling_used"),
            ),
          }
        None | Some(Null) => SmtExhaustiveFields::empty()
        Some(_) => return Err("smt_fields must be object")
      }
      let quint_mutants_killed = match m.get("quint_mutants_killed") {
        Some(True) => true
        Some(False) | None => false
        Some(_) => return Err("quint_mutants_killed must be boolean")
      }
      let witness_input = q02_json_opt_string(m.get("witness_input"))
      let witness_replay_confirmed = match m.get("witness_replay_confirmed") {
        Some(True) => true
        Some(False) | None => false
        Some(_) => return Err("witness_replay_confirmed must be boolean")
      }
      let reason_code = q02_json_opt_string(m.get("reason_code")).unwrap_or("")
      let consumer_row = q02_json_opt_string(m.get("consumer_row")).unwrap_or(
        "",
      )
      let uses_any_bindings : Array[UsesAnySelection] = match
        m.get("uses_any_bindings") {
        Some(Array(xs)) => {
          let out : Array[UsesAnySelection] = []
          for item in xs {
            match decode_uses_any_selection_json(item) {
              Ok(sel) => out.push(sel)
              Err(e) => return Err(e)
            }
          }
          out
        }
        None | Some(Null) => []
        Some(_) => return Err("uses_any_bindings must be array")
      }
      Ok({
        backend,
        result_word,
        claimed_level,
        tree_sha,
        source_digest,
        read_changed,
        declaration_name,
        axioms_audit,
        axioms_audit_raw,
        recorded_mode,
        smt_fields,
        quint_mutants_killed,
        witness_input,
        witness_replay_confirmed,
        reason_code,
        consumer_row,
        uses_any_bindings,
      })
    }
    _ => Err("Q02EvidenceReceipt JSON root must be an object")
  }
}

///|
/// Issue a consumer evidence Receipt with freshly computed `USES ANY` group
/// selections (groups, selected members, levels, and external premises) persisted
/// onto the receipt (`Q02-11`).
///
/// Requires a verified, current, backend-accepted `base_receipt` for the actual
/// consumer row and verified closed dependencies; NEVER fabricates `Proved`,
/// axiom audits, or `quint_mutants_killed`, and preserves `base_receipt`'s
/// original verdict, tree, source digest, audit fields, and prior group bindings.
pub fn issue_consumer_uses_any_receipt(
  rows : Array[Q02RowInput],
  consumer_id : String,
  base_receipt : Q02EvidenceReceipt,
) -> Result[Q02EvidenceReceipt, String] {
  match detect_q02_dependency_cycle(rows) {
    Some(cyc) =>
      return Err(
        "cannot issue consumer Receipt for '" +
        consumer_id +
        "': dependency cycle detected (" +
        cyc +
        ")",
      )
    None => ()
  }
  let mut target_row : Q02RowInput? = None
  for r in rows {
    if r.id == consumer_id {
      target_row = Some(r)
      break
    }
  }
  let consumer = match target_row {
    Some(r) => r
    None => return Err("unknown consumer row '" + consumer_id + "'")
  }
  if consumer.is_l0_required_observation {
    return Err(
      "cannot issue formal consumer Receipt for L0 observation row '" +
      consumer_id +
      "'",
    )
  }
  if base_receipt.consumer_row == "" {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': base receipt is missing required non-empty consumer_row",
    )
  }
  if base_receipt.consumer_row != consumer_id {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': base receipt is bound to consumer_row '" +
      base_receipt.consumer_row +
      "'",
    )
  }
  if consumer.written_status == "open" ||
    consumer.written_status == "blocked" ||
    consumer.written_status == "assumed" {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': non-provable written status '" +
      consumer.written_status +
      "'",
    )
  }
  if !consumer.has_any_binding || consumer.missing_required_binding {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': formal row has no complete proof binding",
    )
  }
  if consumer.declared_proof_target == "" {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': formal consumer row is missing required declared_proof_target",
    )
  }
  if consumer.source_stale || base_receipt.read_changed {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': consumer source or base receipt is stale",
    )
  }
  if base_receipt.backend != consumer.declared_backend {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': base receipt backend '" +
      base_receipt.backend.canonical_name() +
      "' does not match declared backend '" +
      consumer.declared_backend.canonical_name() +
      "'",
    )
  }
  if !receipt_is_current(
      base_receipt,
      consumer.current_tree_sha,
      consumer.current_source_digest,
    ) {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': base receipt is not current for tree/source digest",
    )
  }
  let (backend_ok, backend_msg) = check_backend_accepts_receipt(
    consumer.declared_backend,
    consumer.binding_direction,
    base_receipt,
    declared_proof_target=consumer.declared_proof_target,
  )
  if !backend_ok {
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': consumer backend receipt rejected (" +
      backend_msg +
      ")",
    )
  }

  // W1-03 fu2 (Q02-11): Every backing dependency receipt in `rows` MUST be bound
  // to its own non-empty `consumer_row == r.id` and its own non-empty
  // `declaration_name == r.declared_proof_target`, preventing unbound or cross-row
  // receipt reuse across dependency rows (e.g. Alpha / Beta).
  for r in rows {
    if r.id == consumer_id {
      continue
    }
    match r.receipt {
      Some(dep_rec) => {
        if dep_rec.consumer_row == "" {
          return Err(
            "cannot issue consumer Receipt for '" +
            consumer_id +
            "': dependency row '" +
            r.id +
            "' receipt is missing required non-empty consumer_row",
          )
        }
        if dep_rec.consumer_row != r.id {
          return Err(
            "cannot issue consumer Receipt for '" +
            consumer_id +
            "': dependency row '" +
            r.id +
            "' receipt is bound to consumer_row '" +
            dep_rec.consumer_row +
            "'",
          )
        }
        if r.declared_proof_target == "" {
          return Err(
            "cannot issue consumer Receipt for '" +
            consumer_id +
            "': dependency row '" +
            r.id +
            "' is missing required declared_proof_target",
          )
        }
        if dep_rec.declaration_name == "" {
          return Err(
            "cannot issue consumer Receipt for '" +
            consumer_id +
            "': dependency row '" +
            r.id +
            "' receipt is missing required declaration_name for declared proof target '" +
            r.declared_proof_target +
            "'",
          )
        }
        if dep_rec.declaration_name != r.declared_proof_target {
          return Err(
            "cannot issue consumer Receipt for '" +
            consumer_id +
            "': dependency row '" +
            r.id +
            "' receipt declaration_name '" +
            dep_rec.declaration_name +
            "' does not match declared proof target '" +
            r.declared_proof_target +
            "'",
          )
        }
      }
      None => ()
    }
  }

  let g = evaluate_q02_graph(rows, [])
  let closures : Map[String, ClosureStatus] = Map([])
  let levels : Map[String, EvidenceLevel] = Map([])
  let ext_premises : Map[String, Array[String]] = Map([])
  for r in rows {
    let ep = if !r.external_premises.is_empty() {
      r.external_premises
    } else {
      r.given
    }
    ext_premises[r.id] = ep
  }
  for rr in g.rows {
    closures[rr.id] = rr.closure
    levels[rr.id] = rr.evidence_level
  }
  for u in consumer.plain_uses {
    match closures.get(u) {
      Some(dc) =>
        if !@proofs.plain_uses_edge_closed_kernel(dc.to_code()) {
          return Err(
            "cannot issue consumer Receipt for '" +
            consumer_id +
            "': plain USES dependency '" +
            u +
            "' is not closed (" +
            dc.to_wire_string() +
            ")",
          )
        }
      None =>
        return Err(
          "cannot issue consumer Receipt for '" +
          consumer_id +
          "': plain USES dependency '" +
          u +
          "' is missing",
        )
    }
  }
  let selected : Array[UsesAnySelection] = []
  for gi = 0; gi < consumer.uses_any.length(); gi = gi + 1 {
    let grp = consumer.uses_any[gi]
    match
      select_uses_any_member(
        gi,
        grp,
        consumer.given,
        closures,
        levels,
        ext_premises,
      ) {
      Some(sel) => selected.push(sel)
      None =>
        return Err(
          "cannot issue consumer Receipt for '" +
          consumer_id +
          "': USES ANY group " +
          gi.to_string() +
          " has no qualifying member",
        )
    }
  }
  let (raw_closure, raw_cur_acc, raw_audit_err) = compute_closure(
    { ..consumer, receipt: Some(base_receipt) },
    false,
  )
  if !raw_cur_acc || @proofs.closure_eligibility_rank(raw_closure.to_code()) != 3 {
    let detail = if raw_audit_err != "" { ": " + raw_audit_err } else { "" }
    return Err(
      "cannot issue consumer Receipt for '" +
      consumer_id +
      "': consumer did not reach verified closed backend status (" +
      raw_closure.to_wire_string() +
      detail +
      ")",
    )
  }
  if selected.is_empty() {
    Ok(base_receipt)
  } else {
    Ok(attach_uses_any_selections_to_receipt(base_receipt, selected))
  }
}

///|
/// Validate that a consumer Receipt binds every `USES ANY` group, its selected
/// member, level, and premises, and never records an omitted, changed, refuted,
/// unclosed, or wrong-premise selection (`Q02-11`).
pub fn validate_consumer_uses_any_receipt(
  expected : Array[UsesAnySelection],
  recorded : Array[UsesAnySelection],
  member_closures : Map[String, ClosureStatus],
) -> Result[Unit, String] {
  if recorded.length() != expected.length() {
    return Err(
      "consumer Receipt USES ANY bindings count mismatch (expected=" +
      expected.length().to_string() +
      " recorded=" +
      recorded.length().to_string() +
      ")",
    )
  }
  for i = 0; i < expected.length(); i = i + 1 {
    let exp = expected[i]
    let rec = recorded[i]
    if rec.group_index != exp.group_index {
      return Err(
        "consumer Receipt USES ANY group index mismatch (expected=" +
        exp.group_index.to_string() +
        " recorded=" +
        rec.group_index.to_string() +
        ")",
      )
    }
    if !exp.group_members.is_empty() && rec.group_members != exp.group_members {
      return Err(
        "consumer Receipt USES ANY group members mismatch for group " +
        i.to_string(),
      )
    }
    if rec.selected_member == "" {
      return Err(
        "consumer Receipt omits selected USES ANY member for group " +
        i.to_string(),
      )
    }
    match member_closures.get(rec.selected_member) {
      Some(Refuted) =>
        return Err(
          "consumer Receipt records refuted USES ANY member '" +
          rec.selected_member +
          "'",
        )
      Some(c) =>
        if !@proofs.plain_uses_edge_closed_kernel(c.to_code()) {
          return Err(
            "consumer Receipt records unclosed USES ANY member '" +
            rec.selected_member +
            "'",
          )
        }
      None =>
        return Err(
          "consumer Receipt records unknown USES ANY member '" +
          rec.selected_member +
          "'",
        )
    }
    if rec.selected_member != exp.selected_member {
      return Err(
        "consumer Receipt selected member '" +
        rec.selected_member +
        "' disagrees with deterministic selection '" +
        exp.selected_member +
        "'",
      )
    }
    if rec.selected_level != exp.selected_level {
      return Err(
        "consumer Receipt selected level '" +
        rec.selected_level.to_wire_string() +
        "' disagrees with fresh level '" +
        exp.selected_level.to_wire_string() +
        "' for USES ANY member '" +
        rec.selected_member +
        "'",
      )
    }
    if rec.selected_premises != exp.selected_premises {
      return Err(
        "consumer Receipt premises mismatch for USES ANY member '" +
        rec.selected_member +
        "'",
      )
    }
  }
  Ok(())
}

///|
/// Cycle detection across the union of `USES`, `USES ANY`, and `GIVEN` edges (`Q02-16`).
pub fn detect_q02_dependency_cycle(rows : Array[Q02RowInput]) -> String? {
  let row_map : Map[String, Q02RowInput] = Map([])
  for r in rows {
    row_map[r.id] = r
  }
  let color : Map[String, Int] = Map([]) // 0=unvisited, 1=visiting, 2=done
  let mut found_cycle : String? = None
  fn dfs(id : String) -> Unit {
    if found_cycle is Some(_) {
      return
    }
    let st = color.get(id).unwrap_or(0)
    if st == 2 {
      return
    }
    color[id] = 1
    match row_map.get(id) {
      Some(r) => {
        let edges : Array[String] = []
        for u in r.plain_uses {
          edges.push(u)
        }
        for grp in r.uses_any {
          for m in grp {
            edges.push(m)
          }
        }
        for g in r.given {
          edges.push(g)
        }
        for dep in edges {
          if dep == id {
            found_cycle = Some(
              "dependency cycle detected: self-loop on '" + id + "'",
            )
            return
          }
          let dst = color.get(dep).unwrap_or(0)
          if dst == 1 {
            found_cycle = Some(
              "dependency cycle detected involving '" + id + "' -> '" + dep + "'",
            )
            return
          } else if dst == 0 && row_map.contains(dep) {
            dfs(dep)
          }
        }
      }
      None => ()
    }
    color[id] = 2
  }
  for r in rows {
    if color.get(r.id).unwrap_or(0) == 0 {
      dfs(r.id)
    }
    if found_cycle is Some(_) {
      break
    }
  }
  found_cycle
}

///|
/// Evaluate an entire Q02 obligation/observation graph end-to-end (`Q02-01`..`Q02-58`).
pub fn evaluate_q02_graph(
  rows : Array[Q02RowInput],
  release_targets : Array[String],
) -> Q02GraphResult {
  match detect_q02_dependency_cycle(rows) {
    Some(err) =>
      return {
        ok: false,
        cycle_error: err,
        rows: [],
        release_known: false,
        release_blocked: true,
        release_block_reasons: [err],
      }
    None => ()
  }
  let row_map : Map[String, Q02RowInput] = Map([])
  for r in rows {
    row_map[r.id] = r
  }
  // Topological order so dependencies are evaluated before dependents.
  let visited : Map[String, Bool] = Map([])
  let topo : Array[String] = []
  fn visit(id : String) -> Unit {
    if visited.contains(id) {
      return
    }
    visited[id] = true
    match row_map.get(id) {
      Some(r) => {
        for u in r.plain_uses {
          if row_map.contains(u) {
            visit(u)
          }
        }
        for grp in r.uses_any {
          for m in grp {
            if row_map.contains(m) {
              visit(m)
            }
          }
        }
      }
      None => ()
    }
    topo.push(id)
  }
  for r in rows {
    visit(r.id)
  }

  let closures : Map[String, ClosureStatus] = Map([])
  let levels : Map[String, EvidenceLevel] = Map([])
  let ext_premises : Map[String, Array[String]] = Map([])
  for r in rows {
    let ep = if !r.external_premises.is_empty() {
      r.external_premises
    } else {
      r.given
    }
    ext_premises[r.id] = ep
  }

  let results_by_id : Map[String, Q02RowResult] = Map([])
  for id in topo {
    let r = row_map[id]
    if r.is_l0_required_observation {
      // Q02-02, Q02-04, Q02-24, Q02-25: L0 required observations bypass formal Tests 1-9.
      let (has_cur, is_passed) = match r.receipt {
        Some(rec) =>
          (
            receipt_is_current(rec, r.current_tree_sha, r.current_source_digest),
            rec.result_word == Passed,
          )
        None => (false, false)
      }
      let obs_ok = @proofs.required_observation_passes_kernel(
        has_cur, is_passed,
      )
      let res : Q02RowResult = {
        id: r.id,
        is_l0_required_observation: true,
        observation_passed: obs_ok,
        closure: Open,
        closure_eligibility: L0,
        backend_cap: L0,
        uses_floor: L3,
        evidence_level: L0,
        selected_uses_any: [],
        has_current_accepted_receipt: obs_ok,
        satisfied: obs_ok,
        audit_error: if obs_ok {
          ""
        } else {
          "required L0 observation '" +
          r.id +
          "' lacks a current passed evidence Receipt"
        },
      }
      closures[r.id] = Open
      levels[r.id] = L0
      results_by_id[r.id] = res
      continue
    }

    // Check plain USES closure (Q02-12, Q02-13) and USES ANY discharge (Q02-09..Q02-12, Q02-52).
    // NOTE (Q02-14): GIVEN premises, named assumptions, and foreign contracts NEVER demote closure.
    let mut dep_unclosed = false
    for u in r.plain_uses {
      match closures.get(u) {
        Some(dc) =>
          if !@proofs.plain_uses_edge_closed_kernel(dc.to_code()) {
            dep_unclosed = true
          }
        None => dep_unclosed = true
      }
    }
    let selected : Array[UsesAnySelection] = []
    for gi = 0; gi < r.uses_any.length(); gi = gi + 1 {
      let grp = r.uses_any[gi]
      match
        select_uses_any_member(
          gi,
          grp,
          r.given,
          closures,
          levels,
          ext_premises,
        ) {
        Some(sel) => selected.push(sel)
        None => dep_unclosed = true
      }
    }

    // 1. Separate closure function first (Q02-01..Q02-05, Erratum E1)
    let (raw_closure, raw_cur_acc, raw_audit_err) = compute_closure(
      r, dep_unclosed,
    )
    // Q02-11: Validate decoded consumer Receipt USES ANY bindings against fresh
    // selection BEFORE granting proof credit!
    let mut closure = raw_closure
    let mut has_cur_acc = raw_cur_acc
    let mut audit_err = raw_audit_err
    match r.receipt {
      Some(rec) => {
        let is_cur_rec = rec.backend == r.declared_backend &&
          receipt_is_current(rec, r.current_tree_sha, r.current_source_digest)
        let wrong_consumer_row = rec.consumer_row != "" &&
          rec.consumer_row != r.id
        if is_cur_rec &&
          (
            (!r.uses_any.is_empty() && !dep_unclosed) ||
            (r.uses_any.is_empty() &&
              (!rec.uses_any_bindings.is_empty() || wrong_consumer_row))
          ) {
          let bind_res : Result[Unit, String] = if !r.uses_any.is_empty() &&
            rec.consumer_row == "" {
            Err(
              "consumer Receipt USES ANY binding for '" +
              r.id +
              "' is missing required non-empty consumer_row",
            )
          } else if wrong_consumer_row {
            Err(
              "consumer Receipt USES ANY binding is bound to consumer_row '" +
              rec.consumer_row +
              "', not '" +
              r.id +
              "'",
            )
          } else {
            validate_consumer_uses_any_receipt(
              selected,
              rec.uses_any_bindings,
              closures,
            )
          }
          match bind_res {
            Ok(_) => ()
            Err(bind_err) =>
              if @proofs.closure_eligibility_rank(raw_closure.to_code()) == 3 ||
                raw_cur_acc {
                closure = ClosureStatus::from_code(
                  @proofs.classify_formal_closure_code(
                    false, false, true, false, false, true, false, false, 0,
                  ),
                )
                has_cur_acc = false
                audit_err = bind_err
              }
          }
        } else if is_cur_rec &&
          !r.uses_any.is_empty() &&
          dep_unclosed &&
          (!rec.uses_any_bindings.is_empty() || wrong_consumer_row) &&
          raw_closure == Owed {
          let bind_res : Result[Unit, String] = if rec.consumer_row == "" {
            Err(
              "consumer Receipt USES ANY binding for '" +
              r.id +
              "' is missing required non-empty consumer_row",
            )
          } else if wrong_consumer_row {
            Err(
              "consumer Receipt USES ANY binding is bound to consumer_row '" +
              rec.consumer_row +
              "', not '" +
              r.id +
              "'",
            )
          } else {
            validate_consumer_uses_any_receipt(
              selected,
              rec.uses_any_bindings,
              closures,
            )
          }
          match bind_res {
            Ok(_) => ()
            Err(bind_err) => {
              closure = ClosureStatus::from_code(
                @proofs.classify_formal_closure_code(
                  false, false, true, false, false, true, false, false, 0,
                ),
              )
              has_cur_acc = false
              audit_err = bind_err
            }
          }
        }
      }
      None => ()
    }
    let elig = closure.eligibility()

    // 2. Separate Backend cap & USES floor (Q02-06..Q02-08, Q02-15, Q02-29..Q02-41)
    let bcap = compute_backend_cap(r.declared_backend, r.plan_mode, r.receipt)
    let ufloor = compute_uses_floor(r.plain_uses, selected, levels)

    // 3. Separate EvidenceLevel function (Q02-01, Q02-06, Q02-17..Q02-18, Q02-26, Q02-28)
    let ev_lvl = compute_evidence_level(
      r.written_status,
      r.non_upgradable,
      closure,
      bcap,
      ufloor,
    )

    // 4. Release obligation satisfaction (Q02-19..Q02-22, Q02-45..Q02-47)
    let req_refute = r.required_polarity == Refute
    let sat = @proofs.obligation_is_satisfied_kernel(
      closure.to_code(),
      req_refute,
      has_cur_acc,
      ev_lvl.to_rank(),
      r.target_level.to_rank(),
      r.pack_floor.to_rank(),
    )

    closures[r.id] = closure
    levels[r.id] = ev_lvl
    results_by_id[r.id] = {
      id: r.id,
      is_l0_required_observation: false,
      observation_passed: false,
      closure,
      closure_eligibility: elig,
      backend_cap: bcap,
      uses_floor: ufloor,
      evidence_level: ev_lvl,
      selected_uses_any: selected,
      has_current_accepted_receipt: has_cur_acc,
      satisfied: sat,
      audit_error: audit_err,
    }
  }

  // Preserve caller's row order in output.
  let out_rows : Array[Q02RowResult] = []
  for r in rows {
    out_rows.push(results_by_id[r.id])
  }

  // Compute release gate status over active paths ONLY (plain USES + selected USES ANY member,
  // NEVER unselected owed USES ANY members: Q02-51) plus all required L0 observations (Q02-25).
  let block_reasons : Array[String] = []
  let active_seen : Map[String, Bool] = Map([])
  let mut release_known = true
  fn walk_active(id : String) -> Unit {
    if active_seen.contains(id) {
      return
    }
    active_seen[id] = true
    match results_by_id.get(id) {
      Some(rr) => {
        if rr.is_l0_required_observation {
          if !rr.observation_passed {
            block_reasons.push(rr.audit_error)
          }
          return
        }
        if !rr.satisfied {
          release_known = false
          let detail_suffix = if rr.audit_error != "" {
            ": " + rr.audit_error
          } else {
            ""
          }
          block_reasons.push(
            "unsatisfied formal obligation '" +
            rr.id +
            "' (closure=" +
            rr.closure.to_wire_string() +
            ", level=" +
            rr.evidence_level.to_wire_string() +
            ")" +
            detail_suffix,
          )
        }
        match row_map.get(id) {
          Some(inp) => {
            for u in inp.plain_uses {
              walk_active(u)
            }
            for sel in rr.selected_uses_any {
              walk_active(sel.selected_member)
            }
          }
          None => ()
        }
      }
      None => {
        release_known = false
        block_reasons.push("missing release target '" + id + "'")
      }
    }
  }
  let targets = if release_targets.is_empty() {
    let all_ids : Array[String] = []
    for r in rows {
      all_ids.push(r.id)
    }
    all_ids
  } else {
    release_targets
  }
  for t in targets {
    walk_active(t)
  }
  // Always enforce every L0 required observation in the graph (Q02-25) and reject any
  // computed `refuted` statement used as a `GIVEN` premise (`design.md`, Q02).
  let mut graph_ok = true
  for r in rows {
    for g in r.given {
      if closures.get(g) == Some(Refuted) {
        graph_ok = false
        release_known = false
        block_reasons.push(
          "computed refuted statement '" +
          g +
          "' cannot serve as a GIVEN premise of '" +
          r.id +
          "'",
        )
      }
    }
  }
  for rr in out_rows {
    if rr.is_l0_required_observation && !rr.observation_passed {
      let msg = rr.audit_error
      let mut already = false
      for prev in block_reasons {
        if prev == msg {
          already = true
          break
        }
      }
      if !already {
        block_reasons.push(msg)
      }
    }
  }

  {
    ok: graph_ok,
    cycle_error: "",
    rows: out_rows,
    release_known,
    release_blocked: !block_reasons.is_empty(),
    release_block_reasons: block_reasons,
  }
}

///|
/// Authoritative single core lattice table entry (`Q02-42`, `Q02-43`).
#derive(Eq, @debug.Debug)
pub(all) struct LatticeTableEntry {
  backend_id : String
  display_name : String
  accept_words : String
  audit_condition : String
  level_cap : String
  cag_rank : Int
  notes : String
}

///|
/// Single authoritative core evidence lattice table in code (`Q02-42`, `Q02-43`).
/// Both the skill lattice tables and the CAG rank table are generated directly from this table.
pub fn core_lattice_table() -> Array[LatticeTableEntry] {
  [
    {
      backend_id: "lean",
      display_name: "Lean, Veil-through-Lean",
      accept_words: "proved (PROVE) / disproved (REFUTE)",
      audit_condition: "strict axiom audit: only propext, Classical.choice, Quot.sound (zero sorryAx, zero _native.*, zero Lean.ofReduceBool, zero Lean.trustCompiler)",
      level_cap: "L3",
      cag_rank: 3,
      notes: "Exclusive L3 tier; model and implementation scope",
    },
    {
      backend_id: "lean_bv_decide",
      display_name: "lean_bv_decide",
      accept_words: "proved (PROVE) / disproved (REFUTE)",
      audit_condition: "mandatory non-empty axioms_audit at every level: only propext, Classical.choice, Quot.sound, D._native.bv_decide.ax_* (rejects L3 claims, sorryAx, native_decide, Lean.ofReduceBool, Lean.trustCompiler)",
      level_cap: "L2",
      cag_rank: 2,
      notes: "Capped at L2; rejects L3 claims",
    },
    {
      backend_id: "moon_prove",
      display_name: "moon prove",
      accept_words: "proved",
      audit_condition: "dual-prelude Why3/SMT discharge; counterexample requires replay-confirmed witness; witnessless in_bounds timeout maps to timeout + reason_code=machine-int-in-bounds",
      level_cap: "L2",
      cag_rank: 2,
      notes: "Capped at L2",
    },
    {
      backend_id: "easycrypt",
      display_name: "EasyCrypt",
      accept_words: "proved",
      audit_condition: "pinned EasyCrypt / jasmin2ec discharge",
      level_cap: "L2",
      cag_rank: 2,
      notes: "Capped at L2",
    },
    {
      backend_id: "smt_bmc_exhaustive",
      display_name: "llvm_ct_smt, cbmc, binsec_rel, cryptoline, saw (exhaustive)",
      accept_words: "proved",
      audit_condition: "plan_mode=exhaustive AND recorded_mode=exhaustive AND total backend exhaustive predicate=true",
      level_cap: "L2",
      cag_rank: 2,
      notes: "Capped at L2 only when all three exhaustive signals affirm",
    },
    {
      backend_id: "smt_bmc_bounded",
      display_name: "llvm_ct_smt, cbmc, binsec_rel, cryptoline, saw (bounded)",
      accept_words: "proved",
      audit_condition: "plan_mode!=exhaustive OR recorded_mode!=exhaustive OR exhaustive predicate=false/missing",
      level_cap: "L1",
      cag_rank: 1,
      notes: "Fail-closed L1 cap when bounded or predicate field missing",
    },
    {
      backend_id: "quint_jasmin",
      display_name: "Quint, jasmin-ct, jasmin-checksafety",
      accept_words: "passed",
      audit_condition: "Quint model check with killed mutant matrix; jasmin-ct / jasmin-checksafety pass",
      level_cap: "L1",
      cag_rank: 1,
      notes: "Capped at L1",
    },
    {
      backend_id: "empirical",
      display_name: "Empirical Backends (unit tests, differential, fuzz, dudect, ASan, benchmarks)",
      accept_words: "none for formal closure (passed satisfies L0 required observations only)",
      audit_condition: "current-tree evidence Receipt carrying passed for L0 required observations; empty formal accept set",
      level_cap: "L0",
      cag_rank: 0,
      notes: "Capped at L0; never closes formal obligation rows",
    },
  ]
}

///|
/// Generate canonical Markdown skill lattice table from `core_lattice_table()` (`Q02-42`).
pub fn generate_skill_lattice_table_markdown() -> String {
  let sb = StringBuilder()
  sb.write_string("<!-- GENERATED FROM core_lattice_table() — DO NOT EDIT -->\n")
  sb.write_string(
    "| Backend | Accepted Result Words | Audit Condition | Level Cap |\n",
  )
  sb.write_string("|---|---|---|---|\n")
  for e in core_lattice_table() {
    sb.write_string("| ")
    sb.write_string(e.display_name)
    sb.write_string(" | ")
    sb.write_string(e.accept_words)
    sb.write_string(" | ")
    sb.write_string(e.audit_condition)
    sb.write_string(" | `")
    sb.write_string(e.level_cap)
    sb.write_string("` |\n")
  }
  sb.to_string()
}

///|
/// Generate canonical Markdown CAG rank table from `core_lattice_table()` (`Q02-42`).
pub fn generate_cag_rank_table_markdown() -> String {
  let sb = StringBuilder()
  sb.write_string("<!-- GENERATED FROM core_lattice_table() — DO NOT EDIT -->\n")
  sb.write_string("| Backend ID | Rank | Level Cap | Notes |\n")
  sb.write_string("|---|---|---|---|\n")
  for e in core_lattice_table() {
    sb.write_string("| `")
    sb.write_string(e.backend_id)
    sb.write_string("` | ")
    sb.write_string(e.cag_rank.to_string())
    sb.write_string(" | `")
    sb.write_string(e.level_cap)
    sb.write_string("` | ")
    sb.write_string(e.notes)
    sb.write_string(" |\n")
  }
  sb.to_string()
}

///|
fn q02_json_escape(s : String) -> String {
  let sb = StringBuilder()
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
/// Generate canonical JSON export of the single core lattice table (`Q02-42`).
pub fn generate_lattice_tables_json() -> String {
  let sb = StringBuilder()
  sb.write_string("{\"schema\":\"silverfire-lattice-table/1\",\"entries\":[")
  let entries = core_lattice_table()
  for i = 0; i < entries.length(); i = i + 1 {
    let e = entries[i]
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string("{\"backend_id\":\"")
    sb.write_string(q02_json_escape(e.backend_id))
    sb.write_string("\",\"display_name\":\"")
    sb.write_string(q02_json_escape(e.display_name))
    sb.write_string("\",\"accept_words\":\"")
    sb.write_string(q02_json_escape(e.accept_words))
    sb.write_string("\",\"audit_condition\":\"")
    sb.write_string(q02_json_escape(e.audit_condition))
    sb.write_string("\",\"level_cap\":\"")
    sb.write_string(q02_json_escape(e.level_cap))
    sb.write_string("\",\"cag_rank\":")
    sb.write_string(e.cag_rank.to_string())
    sb.write_string(",\"notes\":\"")
    sb.write_string(q02_json_escape(e.notes))
    sb.write_string("\"}")
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
/// CI drift-gate report comparing committed tables against freshly generated tables (`Q02-43`).
#derive(Eq, @debug.Debug)
pub(all) struct LatticeDriftReport {
  ok : Bool
  skill_table_drifted : Bool
  cag_table_drifted : Bool
  messages : Array[String]
}

///|
/// Byte-for-byte CI drift check for skill lattice table and CAG rank table (`Q02-43`).
pub fn check_lattice_table_drift(
  committed_skill_table : String,
  committed_cag_table : String,
) -> LatticeDriftReport {
  let expected_skill = generate_skill_lattice_table_markdown()
  let expected_cag = generate_cag_rank_table_markdown()
  let skill_drifted = committed_skill_table != expected_skill
  let cag_drifted = committed_cag_table != expected_cag
  let msgs : Array[String] = []
  if skill_drifted {
    msgs.push(
      "lattice drift detected: committed skill lattice table differs from generated core_lattice_table() output",
    )
  }
  if cag_drifted {
    msgs.push(
      "lattice drift detected: committed CAG rank table differs from generated core_lattice_table() output",
    )
  }
  {
    ok: !skill_drifted && !cag_drifted,
    skill_table_drifted: skill_drifted,
    cag_table_drifted: cag_drifted,
    messages: msgs,
  }
}

///|
/// Structured outcome emitted by the `moon prove` runner (`Q02-55`, `Q02-56`).
#derive(Eq, @debug.Debug)
pub(all) struct MoonProveGoalOutcome {
  goal_id : String
  verdict : EvidenceVerdict
  reason_code : String
  witness_input : String?
  witness_replay_confirmed : Bool
}

///|
/// Classify a `moon prove` goal outcome strictly under `Q02-55` and `Q02-56`:
/// - `counterexample` is emitted EXCLUSIVELY when a non-empty concrete `witness_input`
///   is confirmed by replay execution (`replay_reproduced_violation == true`) (`Q02-55`).
/// - An `in_bounds` goal timing out without a concrete witness ALWAYS emits `timeout`
///   with `reason_code = "machine-int-in-bounds"`, NEVER `counterexample` or `disproved` (`Q02-56`).
pub fn classify_moon_prove_goal_output(
  goal_id : String,
  raw_status : String,
  task_pretty : String,
  witness_input : String?,
  replay_reproduced_violation : Bool,
) -> MoonProveGoalOutcome {
  let lower_st = raw_status.to_lower()
  let has_witness = match witness_input {
    Some(w) => q02_trim(w) != ""
    None => false
  }
  let is_in_bounds = task_pretty.contains("in_bounds") ||
    goal_id.contains("in_bounds")
  // Q14-28: Bool-lowering type errors on the pinned `moon prove` binary MUST
  // strictly map to `tool-error` (NEVER `proved`, `passed`, `unknown`, or `failed`),
  // governed directly by `@proofs.classify_bool_lowering_verdict_code`.
  let is_bool_lowering = is_moon_prove_bool_lowering_error(task_pretty) ||
    is_moon_prove_bool_lowering_error(raw_status)
  if is_bool_lowering {
    let vcode = @proofs.classify_bool_lowering_verdict_code(true, false, 2)
    return {
      goal_id,
      verdict: evidence_verdict_from_code(vcode),
      reason_code: MOON_PROVE_BOOL_LOWERING_REASON,
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  if lower_st == "valid" || lower_st == "proved" {
    return {
      goal_id,
      verdict: Proved,
      reason_code: "",
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  if lower_st.contains("timeout") {
    return {
      goal_id,
      verdict: Timeout,
      reason_code: if is_in_bounds && !has_witness {
        "machine-int-in-bounds"
      } else {
        ""
      },
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  if lower_st.contains("counterexample") ||
    lower_st.contains("invalid") ||
    lower_st.contains("disproved") ||
    lower_st.contains("falsified") {
    if has_witness && replay_reproduced_violation {
      return {
        goal_id,
        verdict: Counterexample,
        reason_code: "",
        witness_input,
        witness_replay_confirmed: true,
      }
    }
    return {
      goal_id,
      verdict: Failed,
      reason_code: "unconfirmed-counterexample",
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  if lower_st.contains("unsupported") {
    return {
      goal_id,
      verdict: Unsupported,
      reason_code: "",
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  if lower_st.contains("cancelled") || lower_st.contains("canceled") {
    return {
      goal_id,
      verdict: Cancelled,
      reason_code: "",
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  if lower_st.contains("unknown") {
    return {
      goal_id,
      verdict: Unknown,
      reason_code: "",
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  if lower_st.contains("failed") {
    return {
      goal_id,
      verdict: Failed,
      reason_code: "",
      witness_input: None,
      witness_replay_confirmed: false,
    }
  }
  {
    goal_id,
    verdict: ToolError,
    reason_code: "",
    witness_input: None,
    witness_replay_confirmed: false,
  }
}

///|
/// Gate conformance validator for `moon prove` runner outcomes (`Q02-55`, `Q02-56`, `Q14-28`).
pub fn validate_moon_prove_runner_outcome(
  outcome : MoonProveGoalOutcome,
  task_pretty : String,
) -> Result[Unit, String] {
  let has_witness = match outcome.witness_input {
    Some(w) => q02_trim(w) != ""
    None => false
  }
  let is_in_bounds = task_pretty.contains("in_bounds") ||
    outcome.goal_id.contains("in_bounds")
  let is_bool_lowering = is_moon_prove_bool_lowering_error(task_pretty)
  let bool_ok = @proofs.bool_lowering_containment_admissible(
    is_bool_lowering,
    true,
    evidence_verdict_to_code(outcome.verdict),
  )
  if !bool_ok {
    return Err(
      "Q14-28 violation: Bool-lowering defect goal '" +
      outcome.goal_id +
      "' emitted illegal verdict '" +
      outcome.verdict.to_wire_string() +
      "' (must be 'tool-error')",
    )
  }
  if is_bool_lowering && outcome.reason_code != MOON_PROVE_BOOL_LOWERING_REASON {
    return Err(
      "Q14-28 violation: Bool-lowering defect goal '" +
      outcome.goal_id +
      "' missing reason_code=" +
      MOON_PROVE_BOOL_LOWERING_REASON,
    )
  }
  if outcome.verdict == Counterexample {
    if !has_witness || !outcome.witness_replay_confirmed {
      return Err(
        "Q02-55 violation: moon-prove counterexample '" +
        outcome.goal_id +
        "' lacks replay-confirmed concrete witness",
      )
    }
  }
  if is_in_bounds && !has_witness {
    if outcome.verdict == Counterexample || outcome.verdict == Disproved {
      return Err(
        "Q02-56 violation: witnessless in_bounds goal '" +
        outcome.goal_id +
        "' fabricated disproof (" +
        outcome.verdict.to_wire_string() +
        ")",
      )
    }
    if outcome.verdict == Timeout &&
      outcome.reason_code != "machine-int-in-bounds" {
      return Err(
        "Q02-56 violation: witnessless in_bounds timeout '" +
        outcome.goal_id +
        "' missing reason_code=machine-int-in-bounds",
      )
    }
  }
  Ok(())
}
