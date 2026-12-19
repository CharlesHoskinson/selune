///|
/// Silverfire v1.0.0 Q04 Auditor / Backend Plugin Interface Gate wired directly
/// to the Q02 Evidence Lattice (`q02_engine.mbt`) and its dual-prelude
/// `moon prove` kernel (`hoskinson/agentic_mars/src/checker/proofs`).
///
/// Covers `Q04-01`..`Q04-09` without weakening any T01 Q02 lattice invariant.

///|
pub const Q04_NEEDS_RUN_STATUS : String = "NEEDS-RUN"

///|
pub const Q04_EVIDENCE_SCHEMA_V2 : String = "silverfire-evidence/2"

///|
/// Receipt issuer kind for Q04 Backend enforcement (`Q04-07`).
#derive(Eq, @debug.Debug)
pub(all) enum Q04ReceiptKind {
  Evidence
  Gate
  RunOpen
}

///|
pub fn Q04ReceiptKind::as_str(self : Q04ReceiptKind) -> String {
  match self {
    Evidence => "evidence"
    Gate => "gate"
    RunOpen => "run-open"
  }
}

///|
pub fn parse_q04_receipt_kind(s : String) -> Q04ReceiptKind? {
  match s {
    "evidence" => Some(Evidence)
    "gate" => Some(Gate)
    "run-open" => Some(RunOpen)
    _ => None
  }
}

///|
/// Plugin manifest descriptor (`Q04-02`).
#derive(Eq, @debug.Debug)
pub(all) struct Q04PluginManifest {
  tool_id : String
  backend : BackendKind
  declared_max_level : EvidenceLevel?
  supports_exhaustive : Bool
  supported_modes : Array[String]
}

///|
/// Validated and Q02-clamped Backend plugin registration (`Q04-02`, `Q04-03`).
#derive(Eq, @debug.Debug)
pub(all) struct Q04ClampedPlugin {
  tool_id : String
  backend : BackendKind
  declared_max : EvidenceLevel
  core_cap : EvidenceLevel
  effective_max : EvidenceLevel
  was_clamped : Bool
}

///|
fn q04_is_blank(s : String) -> Bool {
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu != 0x20 && cu != 0x09 && cu != 0x0A && cu != 0x0D {
      return false
    }
  }
  true
}

///|
fn q04_is_valid_row_key(row : String) -> Bool {
  if q04_is_blank(row) {
    return false
  }
  for i = 0; i < row.length(); i = i + 1 {
    let cu = row.code_unit_at(i).to_int()
    if cu == 0x2C || cu == 0x3B || cu == 0x0A || cu == 0x0D || cu == 0x20 {
      return false
    }
  }
  true
}

///|
fn q04_is_valid_tree_sha(tree : String) -> Bool {
  let n = tree.length()
  if n != 40 && n != 64 {
    return false
  }
  let mut all_zero = true
  for i = 0; i < n; i = i + 1 {
    let cu = tree.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_lower_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_lower_hex {
      return false
    }
    if cu != 0x30 {
      all_zero = false
    }
  }
  !all_zero
}

///|
/// Clamp a plugin's declared `max_evidence_level` directly against the Q02
/// `compute_backend_cap` function (`Q04-03`). Never weakens Q02 caps.
pub fn clamp_plugin_max_to_q02_cap(
  declared_max : EvidenceLevel,
  backend : BackendKind,
  plan_mode : SmtMode,
  receipt : Q02EvidenceReceipt?,
) -> EvidenceLevel {
  let core_cap = compute_backend_cap(backend, plan_mode, receipt)
  min_evidence_level(declared_max, core_cap)
}

///|
/// Validate a Q04 plugin manifest (`Q04-02`) and unconditionally clamp its
/// `max_evidence_level` to the core Q02 cap of its declared `BackendKind`
/// (`Q04-03`) via `@proofs.backend_cap_rank` and `@proofs.min_level_rank`.
pub fn validate_and_clamp_q04_plugin(
  manifest : Q04PluginManifest,
) -> Result[Q04ClampedPlugin, String] {
  if q04_is_blank(manifest.tool_id) {
    return Err("Q04-02: plugin manifest tool_id must be non-empty")
  }
  if manifest.supported_modes.length() == 0 {
    return Err("Q04-02: plugin manifest supported_modes must not be empty")
  }
  let declared_max = match manifest.declared_max_level {
    Some(lvl) => lvl
    None =>
      return Err(
        "Q04-02: plugin manifest missing required max_evidence_level for " +
        manifest.tool_id,
      )
  }
  let fam = manifest.backend.family_code()
  let exh = manifest.supports_exhaustive
  let core_rank = @proofs.backend_cap_rank(fam, exh, exh, exh, true, true)
  let eff_rank = @proofs.min_level_rank(declared_max.to_rank(), core_rank)
  let core_cap = EvidenceLevel::from_rank(core_rank)
  let effective_max = EvidenceLevel::from_rank(eff_rank)
  Ok({
    tool_id: manifest.tool_id,
    backend: manifest.backend,
    declared_max,
    core_cap,
    effective_max,
    was_clamped: eff_rank < declared_max.to_rank(),
  })
}

///|
/// Negative-control verifier (`Q04-03`): fails if a registry entry claims an
/// `effective_max` above its Q02 core cap or above `min(declared_max, core_cap)`.
pub fn verify_q04_clamped_plugin(
  clamped : Q04ClampedPlugin,
) -> Result[Unit, String] {
  let expected_rank = @proofs.min_level_rank(
    clamped.declared_max.to_rank(),
    clamped.core_cap.to_rank(),
  )
  let fam = clamped.backend.family_code()
  let max_possible_core = @proofs.backend_cap_rank(
    fam, true, true, true, true, true,
  )
  if clamped.effective_max.to_rank() > max_possible_core {
    return Err(
      "Q04-03: plugin " +
      clamped.tool_id +
      " effective_max " +
      clamped.effective_max.to_wire_string() +
      " exceeds Q02 core cap rank " +
      max_possible_core.to_string(),
    )
  }
  if clamped.effective_max.to_rank() > expected_rank {
    return Err(
      "Q04-03: plugin " +
      clamped.tool_id +
      " effective_max " +
      clamped.effective_max.to_wire_string() +
      " was not clamped to " +
      EvidenceLevel::from_rank(expected_rank).to_wire_string(),
    )
  }
  Ok(())
}

///|
/// Receipt view audited by the MARS Q04 Gate (`Q04-01`, `Q04-03`, `Q04-05`, `Q04-07`, `Q04-08`, `W2-01`).
#derive(Eq, @debug.Debug)
pub(all) struct Q04BackendReceiptCheck {
  schema : String
  kind : Q04ReceiptKind
  issuer_is_backend_lane : Bool
  row : String
  tool_id : String
  receipt_id : String
  backend : BackendKind
  tree_sha : String
  dirty_count : Int
  dirty_paths : Array[String]
  request_dirty_count : Int
  request_dirty_paths : Array[String]
  result_word_raw : String
  claimed_level : EvidenceLevel
  plan_mode : SmtMode
  recorded_mode : SmtMode
  smt_fields : SmtExhaustiveFields
  strict_axiom_audit_passed : Bool
  audited_goals : Array[String]
  axioms_audit : Array[String]?
  declaration_name : String
}

///|
/// Construct a fail-closed `Q04BackendReceiptCheck` with explicit per-run evidence
/// fields (`tool_id`, `receipt_id`, `plan_mode`, `recorded_mode`, `smt_fields`,
/// `strict_axiom_audit_passed`, `audited_goals`, `axioms_audit`, `request_dirty_*`).
pub fn Q04BackendReceiptCheck::new(
  schema? : String = Q04_EVIDENCE_SCHEMA_V2,
  kind? : Q04ReceiptKind = Q04ReceiptKind::Evidence,
  issuer_is_backend_lane? : Bool = true,
  row~ : String,
  tool_id? : String = "",
  receipt_id? : String = "",
  backend~ : BackendKind,
  tree_sha~ : String,
  dirty_count? : Int = 0,
  dirty_paths? : Array[String] = [],
  request_dirty_count? : Int = -1,
  request_dirty_paths? : Array[String] = [],
  result_word_raw~ : String,
  claimed_level~ : EvidenceLevel,
  plan_mode? : SmtMode = SmtMode::Bounded,
  recorded_mode? : SmtMode = SmtMode::Unspecified,
  smt_fields? : SmtExhaustiveFields = SmtExhaustiveFields::empty(),
  strict_axiom_audit_passed? : Bool = false,
  audited_goals? : Array[String] = [],
  axioms_audit? : Array[String]? = None,
  declaration_name? : String = "",
) -> Q04BackendReceiptCheck {
  let eff_req_dirty_c = if request_dirty_count < 0 {
    dirty_count
  } else {
    request_dirty_count
  }
  let eff_req_dirty_p = if request_dirty_count < 0 &&
    request_dirty_paths.length() == 0 {
    dirty_paths
  } else {
    request_dirty_paths
  }
  {
    schema,
    kind,
    issuer_is_backend_lane,
    row,
    tool_id,
    receipt_id,
    backend,
    tree_sha,
    dirty_count,
    dirty_paths,
    request_dirty_count: eff_req_dirty_c,
    request_dirty_paths: eff_req_dirty_p,
    result_word_raw,
    claimed_level,
    plan_mode,
    recorded_mode,
    smt_fields,
    strict_axiom_audit_passed,
    audited_goals,
    axioms_audit,
    declaration_name,
  }
}

///|
fn q04_audited_goals_nonempty(goals : Array[String]) -> Bool {
  if goals.length() == 0 {
    return false
  }
  for g in goals {
    if q04_is_blank(g) {
      return false
    }
  }
  true
}

///|
/// Recompute the effective per-run evidence cap from ALL runtime inputs (`W2-01` /
/// `Q04-02` / `Q04-03` / `Q02-29` / `Q02-37`..`Q02-39`) via the dual-prelude proved
/// kernel `@proofs.backend_cap_rank` and `@proofs.min_level_rank`.
/// Never substitutes a plugin's registration ceiling for the actual run's cap.
pub fn compute_q04_effective_run_cap(
  plugin : Q04ClampedPlugin,
  rec : Q04BackendReceiptCheck,
) -> EvidenceLevel {
  let fam = plugin.backend.family_code()
  let plan_exh = rec.plan_mode == SmtMode::Exhaustive
  let rec_exh = rec.recorded_mode == SmtMode::Exhaustive
  let pred_exh = eval_smt_exhaustive_predicate(plugin.backend, rec.smt_fields)
  let goals_ok = q04_audited_goals_nonempty(rec.audited_goals)
  let strict_ok = rec.strict_axiom_audit_passed &&
    goals_ok &&
    (match audit_strict_lean_axioms(rec.axioms_audit) {
      AxiomAuditPassed => true
      AxiomAuditFailed(_) => false
    })
  let bv_decl = if !q04_is_blank(rec.declaration_name) {
    rec.declaration_name
  } else if rec.audited_goals.length() > 0 {
    rec.audited_goals[0]
  } else {
    ""
  }
  let bv_ok = goals_ok &&
    (match audit_lean_bv_decide_axioms(rec.axioms_audit, None, bv_decl) {
      AxiomAuditPassed => true
      AxiomAuditFailed(_) => false
    })
  let run_core_rank = @proofs.backend_cap_rank(
    fam, plan_exh, rec_exh, pred_exh, strict_ok, bv_ok,
  )
  let min1 = @proofs.min_level_rank(run_core_rank, plugin.core_cap.to_rank())
  let min2 = @proofs.min_level_rank(min1, plugin.declared_max.to_rank())
  let eff_rank = @proofs.min_level_rank(min2, plugin.effective_max.to_rank())
  EvidenceLevel::from_rank(eff_rank)
}

///|
/// Validate one Backend Receipt against Q04-01, Q04-03, Q04-05, Q04-07, and W2-01 per-run cap.
pub fn validate_q04_backend_receipt(
  rec : Q04BackendReceiptCheck,
  expected_row : String,
  expected_tree : String,
  plugin : Q04ClampedPlugin,
) -> Result[EvidenceVerdict, String] {
  if rec.schema != Q04_EVIDENCE_SCHEMA_V2 {
    return Err(
      "Q04-01: receipt schema must be silverfire-evidence/2 (got " +
      rec.schema +
      ")",
    )
  }
  if rec.result_word_raw == Q04_NEEDS_RUN_STATUS {
    return Err(
      "Q04-05: NEEDS-RUN is a coordinator report status and is forbidden as a Receipt result word",
    )
  }
  let verdict = match parse_evidence_verdict(rec.result_word_raw) {
    Some(v) => v
    None =>
      return Err(
        "Q04-01: result word is outside the 10-word EvidenceVerdict vocabulary: " +
        rec.result_word_raw,
      )
  }
  match rec.kind {
    Evidence => ()
    Gate =>
      return Err("Q04-07: Backend interface strictly prohibits gate Receipts")
    RunOpen =>
      return Err("Q04-07: Backend interface strictly prohibits run-open Receipts")
  }
  if !rec.issuer_is_backend_lane {
    return Err(
      "Q04-07: Backend interface requires issuer role backend-lane (not master-coordinator)",
    )
  }
  if !q04_is_valid_row_key(rec.row) || rec.row != expected_row {
    return Err(
      "Q04-01: receipt row mismatch (expected " +
      expected_row +
      ", got " +
      rec.row +
      ")",
    )
  }
  if !q04_is_valid_tree_sha(rec.tree_sha) || rec.tree_sha != expected_tree {
    return Err(
      "Q04-01: receipt tree mismatch (expected " +
      expected_tree +
      ", got " +
      rec.tree_sha +
      ")",
    )
  }
  if q04_is_blank(rec.tool_id) || rec.tool_id != plugin.tool_id {
    return Err(
      "Q04-01/W2-02: receipt tool_id mismatch (expected exact " +
      plugin.tool_id +
      ", got " +
      rec.tool_id +
      ")",
    )
  }
  if rec.backend != plugin.backend {
    return Err(
      "Q04-01: receipt backend mismatch (expected " +
      plugin.backend.canonical_name() +
      ", got " +
      rec.backend.canonical_name() +
      ")",
    )
  }
  let run_cap = compute_q04_effective_run_cap(plugin, rec)
  if rec.claimed_level.to_rank() > run_cap.to_rank() {
    return Err(
      "Q04-03: receipt evidence_level " +
      rec.claimed_level.to_wire_string() +
      " exceeds per-run effective cap " +
      run_cap.to_wire_string(),
    )
  }
  if rec.dirty_count < 0 || rec.request_dirty_count < 0 {
    return Err("Q04-08: dirty_count must be >= 0")
  }
  let rec_is_dirty = rec.dirty_count != 0 || rec.dirty_paths.length() > 0
  let req_is_dirty = rec.request_dirty_count != 0 ||
    rec.request_dirty_paths.length() > 0
  if req_is_dirty != rec_is_dirty ||
    rec.request_dirty_count != rec.dirty_count ||
    rec.request_dirty_paths != rec.dirty_paths {
    return Err(
      "Q04-08/W2-02: request dirty-tree state does not match receipt metadata",
    )
  }
  Ok(verdict)
}

///|
/// Per-row coordinator status entry for MARS Q04 Gate evaluation (`Q04-05`, `Q04-06`).
#derive(Eq, @debug.Debug)
pub(all) enum Q04CoordinatorRowReport {
  HasReceipt(Q04BackendReceiptCheck)
  NeedsRun(String)
}

///|
/// Fail-closed MARS Q04 Gate verdict (`Q04-04`..`Q04-08`).
#derive(Eq, @debug.Debug)
pub(all) struct Q04GateVerdict {
  gate_passes : Bool
  is_release_gate : Bool
  required_total : Int
  passed_count : Int
  needs_run_rows : Array[String]
  dirty_rejected_rows : Array[String]
  kind_rejected_rows : Array[String]
  cap_rejected_rows : Array[String]
  failed_rows : Array[String]
  reasons : Array[String]
}

///|
fn q04_verdict_is_passing(v : EvidenceVerdict) -> Bool {
  match v {
    Proved | Passed => true
    _ => false
  }
}

///|
/// Evaluate a stage or release Gate over a coordinator report (`Q04-04`..`Q04-08`):
/// - Every required `(row, tool_id)` must be present on `active_tree`
/// - Any `NeedsRun` entry (or missing row) sets `gate_passes = false` (`Q04-06`)
/// - Any `Gate` / `RunOpen` receipt or coordinator-role issuer fails closed (`Q04-07`)
/// - Any `claimed_level > effective_max` fails closed (`Q04-03`)
/// - When `is_release_gate == true`, any `dirty_count > 0 || dirty_paths.length() > 0`
///   fails closed (`Q04-08`)
pub fn evaluate_q04_gate(
  active_tree : String,
  required_rows : Array[(String, String)],
  entries : Array[(String, String, Q04CoordinatorRowReport)],
  plugins : Map[String, Q04ClampedPlugin],
  is_release_gate : Bool,
) -> Q04GateVerdict {
  let needs_run_rows : Array[String] = []
  let dirty_rejected_rows : Array[String] = []
  let kind_rejected_rows : Array[String] = []
  let cap_rejected_rows : Array[String] = []
  let failed_rows : Array[String] = []
  let reasons : Array[String] = []
  let mut passed_count = 0

  if !q04_is_valid_tree_sha(active_tree) {
    reasons.push("Q04-04: invalid active tree SHA: " + active_tree)
    return {
      gate_passes: false,
      is_release_gate,
      required_total: required_rows.length(),
      passed_count: 0,
      needs_run_rows,
      dirty_rejected_rows,
      kind_rejected_rows,
      cap_rejected_rows,
      failed_rows,
      reasons,
    }
  }

  let seen_req_keys : Map[String, Bool] = Map([])
  let consumed_receipt_keys : Map[String, String] = Map([])
  for req in required_rows {
    let (row, tool_id) = req
    let req_key = row + "\u0000" + tool_id
    if seen_req_keys.contains(req_key) {
      failed_rows.push(row)
      reasons.push(
        "W2-02: duplicate required check (" + row + ", " + tool_id + ")",
      )
      continue
    }
    seen_req_keys[req_key] = true
    let matched_entries : Array[Q04CoordinatorRowReport] = []
    for e in entries {
      let (er, et, rep) = e
      if er == row && et == tool_id {
        matched_entries.push(rep)
      }
    }
    if matched_entries.length() > 1 {
      failed_rows.push(row)
      reasons.push(
        "W2-02: ambiguous duplicate entries for (" + row + ", " + tool_id + ")",
      )
      continue
    }
    let found_entry : Q04CoordinatorRowReport? = if matched_entries.length() == 1 {
      Some(matched_entries[0])
    } else {
      None
    }
    match found_entry {
      None => {
        needs_run_rows.push(row)
        reasons.push(
          "Q04-05/Q04-06: required check (" +
          row +
          ", " +
          tool_id +
          ") absent from report => NEEDS-RUN",
        )
      }
      Some(NeedsRun(why)) => {
        needs_run_rows.push(row)
        reasons.push(
          "Q04-06: row " + row + " (" + tool_id + ") is NEEDS-RUN: " + why,
        )
      }
      Some(HasReceipt(rec)) => {
        let plugin = match plugins.get(tool_id) {
          Some(p) => p
          None => {
            failed_rows.push(row)
            reasons.push(
              "Q04-02: unregistered backend plugin " + tool_id + " for row " + row,
            )
            continue
          }
        }
        match verify_q04_clamped_plugin(plugin) {
          Ok(_) => ()
          Err(msg) => {
            cap_rejected_rows.push(row)
            reasons.push(msg)
            continue
          }
        }
        let rec_unique_key = if !q04_is_blank(rec.receipt_id) {
          "id:" + rec.receipt_id
        } else {
          "anon:" +
          rec.row +
          "|" +
          rec.tool_id +
          "|" +
          rec.backend.canonical_name() +
          "|" +
          rec.tree_sha +
          "|" +
          rec.result_word_raw +
          "|" +
          rec.claimed_level.to_wire_string()
        }
        match consumed_receipt_keys.get(rec_unique_key) {
          Some(prev_owner) => {
            failed_rows.push(row)
            reasons.push(
              "W2-02: receipt " +
              rec_unique_key +
              " already consumed by " +
              prev_owner,
            )
            continue
          }
          None => consumed_receipt_keys[rec_unique_key] = row + ":" + tool_id
        }
        let mut rejected = false
        match rec.kind {
          Evidence =>
            if !rec.issuer_is_backend_lane {
              kind_rejected_rows.push(row)
              reasons.push(
                "Q04-07: row " + row + " receipt not issued by backend-lane",
              )
              rejected = true
            }
          Gate | RunOpen => {
            kind_rejected_rows.push(row)
            reasons.push(
              "Q04-07: row " +
              row +
              " emitted prohibited receipt kind=" +
              rec.kind.as_str(),
            )
            rejected = true
          }
        }
        let run_cap = compute_q04_effective_run_cap(plugin, rec)
        if rec.claimed_level.to_rank() > run_cap.to_rank() {
          cap_rejected_rows.push(row)
          reasons.push(
            "Q04-03: row " +
            row +
            " claimed level " +
            rec.claimed_level.to_wire_string() +
            " exceeds per-run effective cap " +
            run_cap.to_wire_string(),
          )
          rejected = true
        }
        let is_dirty = rec.dirty_count != 0 ||
          rec.dirty_paths.length() > 0 ||
          rec.request_dirty_count != 0 ||
          rec.request_dirty_paths.length() > 0
        if is_release_gate && is_dirty {
          dirty_rejected_rows.push(row)
          reasons.push(
            "Q04-08: release Gate rejected dirty receipt/request on row " +
            row +
            " (dirty_count=" +
            rec.dirty_count.to_string() +
            ", req_dirty_count=" +
            rec.request_dirty_count.to_string() +
            ")",
          )
          rejected = true
        }
        if rejected {
          continue
        }
        match validate_q04_backend_receipt(rec, row, active_tree, plugin) {
          Err(msg) => {
            failed_rows.push(row)
            reasons.push(msg)
          }
          Ok(verdict) =>
            if q04_verdict_is_passing(verdict) {
              passed_count = passed_count + 1
            } else {
              failed_rows.push(row)
              reasons.push(
                "Q04-06: row " +
                row +
                " verdict " +
                verdict.to_wire_string() +
                " is not a passing verdict",
              )
            }
        }
      }
    }
  }

  let gate_passes = required_rows.length() > 0 &&
    needs_run_rows.length() == 0 &&
    dirty_rejected_rows.length() == 0 &&
    kind_rejected_rows.length() == 0 &&
    cap_rejected_rows.length() == 0 &&
    failed_rows.length() == 0 &&
    passed_count == required_rows.length()
  if required_rows.length() == 0 {
    reasons.push("Q04-06: zero required checks cannot pass a Gate")
  }
  {
    gate_passes,
    is_release_gate,
    required_total: required_rows.length(),
    passed_count,
    needs_run_rows,
    dirty_rejected_rows,
    kind_rejected_rows,
    cap_rejected_rows,
    failed_rows,
    reasons,
  }
}

///|
/// Unified Quint plugin configuration specification audited in MARS (`Q04-09`).
#derive(Eq, @debug.Debug)
pub(all) struct Q04QuintConfigSpec {
  model_path : String
  main_module : String
  invariants : Array[String]
  reachability_witnesses : Array[String]
  mutant_paths : Array[String]
  seed : Int
  max_samples : Int
  max_steps : Int
  strict_mutants : Bool
}

///|
/// Validate a unified Quint plugin configuration (`Q04-09`) and return its
/// Q02-clamped effective `EvidenceLevel` (guaranteed `<= L1`).
pub fn validate_q04_quint_config(
  cfg : Q04QuintConfigSpec,
  declared_max : EvidenceLevel,
) -> Result[EvidenceLevel, String] {
  if q04_is_blank(cfg.model_path) || q04_is_blank(cfg.main_module) {
    return Err("Q04-09: Quint model_path and main_module must be non-empty")
  }
  if cfg.invariants.length() == 0 {
    return Err("Q04-09: Quint invariants list must not be empty")
  }
  if cfg.seed < 0 || cfg.max_samples <= 0 || cfg.max_steps <= 0 {
    return Err("Q04-09: Quint seed must be >= 0 and max_samples/max_steps > 0")
  }
  if cfg.strict_mutants && cfg.mutant_paths.length() == 0 {
    return Err(
      "Q04-09: strict_mutants enabled requires at least one single-fault mutant path",
    )
  }
  let eff = clamp_plugin_max_to_q02_cap(declared_max, Quint, Unspecified, None)
  Ok(eff)
}

///|
/// Observed outcome of one Quint execution step audited in MARS (`W2-03` / `Q04-09`).
#derive(Eq, @debug.Debug)
pub(all) struct Q04QuintStepRecord {
  target_name : String
  exit_code : Int
  stdout : String
  stderr : String
  timed_out : Bool
}

///|
fn q04_quint_has_tool_error(combined : String) -> Bool {
  combined.contains("error: [QNT") ||
  combined.contains("Argument error") ||
  combined.contains("Syntax error") ||
  combined.contains("Type error") ||
  combined.contains("does not exist") ||
  combined.contains("Unknown argument") ||
  combined.contains("Parse error") ||
  combined.contains("not found (given with")
}

///|
fn q04_quint_has_violation(combined : String) -> Bool {
  combined.contains("[violation]") || combined.contains("Invariant violated")
}

///|
fn q04_find_unique_quint_step(
  steps : Array[Q04QuintStepRecord],
  name : String,
) -> Result[Q04QuintStepRecord, String] {
  let mut found : Q04QuintStepRecord? = None
  for s in steps {
    if s.target_name == name {
      match found {
        Some(_) => return Err("W2-03: duplicate Quint step for " + name)
        None => found = Some(s)
      }
    }
  }
  match found {
    Some(s) => Ok(s)
    None => Err("W2-03: missing required Quint step for " + name)
  }
}

///|
/// Audit complete Quint phase & named-item coverage + diagnostic text (`W2-03` / `Q04-09`).
/// Binds `typecheck`, EVERY configured invariant, EVERY configured witness, and
/// EVERY configured mutant to its actual step exit code and diagnostic output.
/// Rejects partial execution, omitted phases, and unrelated non-zero tool/parse errors.
pub fn verify_q04_quint_execution(
  cfg : Q04QuintConfigSpec,
  typecheck_step : Q04QuintStepRecord?,
  invariant_steps : Array[Q04QuintStepRecord],
  witness_steps : Array[Q04QuintStepRecord],
  mutant_steps : Array[Q04QuintStepRecord],
) -> Result[EvidenceVerdict, String] {
  match validate_q04_quint_config(cfg, EvidenceLevel::L1) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match typecheck_step {
    None => return Err("W2-03: required typecheck phase was omitted")
    Some(tc) => {
      if tc.timed_out {
        return Ok(EvidenceVerdict::Timeout)
      }
      let comb = tc.stdout + "\n" + tc.stderr
      if tc.target_name != cfg.model_path ||
        tc.exit_code != 0 ||
        q04_quint_has_tool_error(comb) ||
        comb.contains("error:") {
        return Ok(EvidenceVerdict::ToolError)
      }
    }
  }
  for inv in cfg.invariants {
    let st = match q04_find_unique_quint_step(invariant_steps, inv) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if st.timed_out {
      return Ok(EvidenceVerdict::Timeout)
    }
    let comb = st.stdout + "\n" + st.stderr
    if st.exit_code == 0 {
      if !comb.contains("[ok]") ||
        q04_quint_has_violation(comb) ||
        q04_quint_has_tool_error(comb) {
        return Ok(EvidenceVerdict::ToolError)
      }
    } else if q04_quint_has_violation(comb) && !q04_quint_has_tool_error(comb) {
      return Ok(EvidenceVerdict::Counterexample)
    } else {
      return Ok(EvidenceVerdict::ToolError)
    }
  }
  for wit in cfg.reachability_witnesses {
    let st = match q04_find_unique_quint_step(witness_steps, wit) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if st.timed_out {
      return Ok(EvidenceVerdict::Timeout)
    }
    let comb = st.stdout + "\n" + st.stderr
    if st.exit_code != 0 {
      if !q04_quint_has_violation(comb) || q04_quint_has_tool_error(comb) {
        return Ok(EvidenceVerdict::ToolError)
      }
    } else if comb.contains("[ok]") && !q04_quint_has_tool_error(comb) {
      return Ok(EvidenceVerdict::Failed)
    } else {
      return Ok(EvidenceVerdict::ToolError)
    }
  }
  for mp in cfg.mutant_paths {
    let st = match q04_find_unique_quint_step(mutant_steps, mp) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if st.timed_out {
      return Ok(EvidenceVerdict::Timeout)
    }
    let comb = st.stdout + "\n" + st.stderr
    if st.exit_code != 0 {
      if !q04_quint_has_violation(comb) || q04_quint_has_tool_error(comb) {
        return Ok(EvidenceVerdict::ToolError)
      }
    } else if comb.contains("[ok]") && !q04_quint_has_tool_error(comb) {
      if cfg.strict_mutants {
        return Ok(EvidenceVerdict::Failed)
      }
    } else {
      return Ok(EvidenceVerdict::ToolError)
    }
  }
  Ok(EvidenceVerdict::Passed)
}
