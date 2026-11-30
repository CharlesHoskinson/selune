///|
/// K15 Tree/Time-Bound Evidence Safety, Non-Vacuous Checks, Oracle Coverage,
/// Audited Signer Isolation & Atomic Preview Budget Control (`SRC-060`–`SRC-064`)
/// for Dreamscape (`hoskinson/agentic_ramdisk`).


// ============================================================================
// SRC-060: Tree-, Epoch- & Time-Bound Receipts
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum ReceiptVerdict {
  VerdictGreen
  VerdictRed
  VerdictPending
}

///|
#derive(Eq, Debug)
pub(all) struct VerifiedReceiptInput {
  receipt_id : String
  gate_scope : String
  job_id : String
  job_exit_code : Int
  tree_sha : String
  ruling_epoch : Int64
  run_position : Int64
  observed_at_ms : Int64
  verdict : ReceiptVerdict
  runner_observed : Bool
  runner_log_digest : String
  synthesized_dev_stamp : Bool
  evidence_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReceiptGateContext {
  gate_scope : String
  expected_tree_sha : String
  expected_ruling_epoch : Int64
  window_start_ms : Int64
  window_end_ms : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct ReceiptGateState {
  gate_scope : String
  has_current : Bool
  current_position : Int64
  current_verdict : ReceiptVerdict
  current_receipt_id : String
  current_evidence_digest : String
  pending_newer_run : Bool
  conflict_at_current_position : Bool
}

///|
pub fn ReceiptGateState::empty(gate_scope : String) -> ReceiptGateState {
  {
    gate_scope,
    has_current: false,
    current_position: 0L,
    current_verdict: VerdictPending,
    current_receipt_id: "",
    current_evidence_digest: "",
    pending_newer_run: false,
    conflict_at_current_position: false,
  }
}

///|
pub fn mark_pending_newer_run(state : ReceiptGateState) -> ReceiptGateState {
  {
    gate_scope: state.gate_scope,
    has_current: state.has_current,
    current_position: state.current_position,
    current_verdict: state.current_verdict,
    current_receipt_id: state.current_receipt_id,
    current_evidence_digest: state.current_evidence_digest,
    pending_newer_run: true,
    conflict_at_current_position: state.conflict_at_current_position,
  }
}

///|
pub fn evaluate_receipt_gate_passes(state : ReceiptGateState) -> Bool {
  state.has_current &&
  state.current_verdict == VerdictGreen &&
  !state.pending_newer_run &&
  !state.conflict_at_current_position
}

///|
#derive(Eq, Debug)
pub(all) struct ReceiptAdmissionResult {
  admitted : Bool
  gate_passes : Bool
  superseded_previous : Bool
  historical_only : Bool
  block_code : String
  reason : String
  next_state : ReceiptGateState
}

///|
/// SRC-060: Admits a verified receipt bound to exact tree SHA, ruling epoch,
/// trusted time window, job identity, and genuine runner observation.
/// Rejects missing TREE lines, synthesized DEV stamps, and unobserved PASS
/// claims even when `job_exit_code == 0`. Uses `@proofs.latest_receipt_supersedes`
/// so an earlier GREEN can never mask a later RED, blocks on conflicting
/// receipts at the current position, and keeps pending newer runs unpassed.
pub fn admit_verified_receipt(
  ctx : ReceiptGateContext,
  state : ReceiptGateState,
  receipt : VerifiedReceiptInput,
) -> ReceiptAdmissionResult {
  let cur_pass = evaluate_receipt_gate_passes(state)

  if k15g_is_blank(receipt.receipt_id) ||
    k15g_is_blank(receipt.job_id) ||
    k15g_is_blank(receipt.evidence_digest) {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: false,
      block_code: "MISSING_RECEIPT_IDENTITY",
      reason: "receipt_id, job_id, and evidence_digest are required",
      next_state: state,
    }
  }
  if receipt.synthesized_dev_stamp {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: false,
      block_code: "SYNTHESIZED_DEV_STAMP_FORBIDDEN",
      reason: "synthesized DEV stamp rejected even when exit code is 0",
      next_state: state,
    }
  }
  if k15g_is_blank(receipt.tree_sha) {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: false,
      block_code: "MISSING_TREE_LINE",
      reason: "receipt lacks genuine observed TREE line (no TREE, no PASS)",
      next_state: state,
    }
  }
  if !receipt.runner_observed || k15g_is_blank(receipt.runner_log_digest) {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: false,
      block_code: "UNOBSERVED_RUNNER_CLAIM",
      reason: "copied PASS or job exit 0 without genuine runner observation is rejected",
      next_state: state,
    }
  }
  if receipt.gate_scope != ctx.gate_scope || state.gate_scope != ctx.gate_scope {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: false,
      block_code: "GATE_SCOPE_MISMATCH",
      reason: "receipt gate_scope '" +
      receipt.gate_scope +
      "' != context '" +
      ctx.gate_scope +
      "'",
      next_state: state,
    }
  }
  if receipt.run_position < 0L {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: false,
      block_code: "INVALID_RUN_POSITION",
      reason: "run_position must be non-negative",
      next_state: state,
    }
  }
  if receipt.verdict == VerdictGreen && receipt.job_exit_code != 0 {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: false,
      block_code: "NONZERO_EXIT_FOR_GREEN",
      reason: "GREEN verdict rejected with non-zero job exit code",
      next_state: state,
    }
  }

  // Tree, ruling epoch, and trusted time window binding (Scenario 3).
  if receipt.tree_sha != ctx.expected_tree_sha {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: true,
      block_code: "WRONG_TREE_HISTORICAL",
      reason: "receipt tree " +
      receipt.tree_sha +
      " != expected " +
      ctx.expected_tree_sha +
      "; retained only as historical",
      next_state: state,
    }
  }
  if receipt.ruling_epoch != ctx.expected_ruling_epoch {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: true,
      block_code: "WRONG_RULING_EPOCH_HISTORICAL",
      reason: "receipt ruling epoch " +
      receipt.ruling_epoch.to_string() +
      " != expected " +
      ctx.expected_ruling_epoch.to_string(),
      next_state: state,
    }
  }
  if ctx.window_start_ms > ctx.window_end_ms ||
    receipt.observed_at_ms < ctx.window_start_ms ||
    receipt.observed_at_ms > ctx.window_end_ms {
    return {
      admitted: false,
      gate_passes: cur_pass,
      superseded_previous: false,
      historical_only: true,
      block_code: "OUTSIDE_TIME_WINDOW_HISTORICAL",
      reason: "receipt timestamp outside authorized trusted window",
      next_state: state,
    }
  }

  if !state.has_current {
    let next_state : ReceiptGateState = {
      gate_scope: state.gate_scope,
      has_current: true,
      current_position: receipt.run_position,
      current_verdict: receipt.verdict,
      current_receipt_id: receipt.receipt_id,
      current_evidence_digest: receipt.evidence_digest,
      pending_newer_run: receipt.verdict == VerdictPending ||
      state.pending_newer_run,
      conflict_at_current_position: false,
    }
    return {
      admitted: true,
      gate_passes: evaluate_receipt_gate_passes(next_state),
      superseded_previous: false,
      historical_only: false,
      block_code: "",
      reason: "initial verified receipt admitted",
      next_state,
    }
  }

  // Strictly monotonic run-position supersession via formal kernel contract.
  let (supersedes, next_pos) = @proofs.latest_receipt_supersedes(
    state.current_position,
    receipt.run_position,
  )
  if supersedes {
    let next_state : ReceiptGateState = {
      gate_scope: state.gate_scope,
      has_current: true,
      current_position: next_pos,
      current_verdict: receipt.verdict,
      current_receipt_id: receipt.receipt_id,
      current_evidence_digest: receipt.evidence_digest,
      pending_newer_run: receipt.verdict == VerdictPending,
      conflict_at_current_position: false,
    }
    return {
      admitted: true,
      gate_passes: evaluate_receipt_gate_passes(next_state),
      superseded_previous: true,
      historical_only: false,
      block_code: "",
      reason: "newer verified receipt superseded prior position",
      next_state,
    }
  }

  if receipt.run_position == state.current_position {
    let same_receipt = receipt.verdict == state.current_verdict &&
      receipt.receipt_id == state.current_receipt_id &&
      constant_time_eq_str(receipt.evidence_digest, state.current_evidence_digest)
    if same_receipt {
      return {
        admitted: false,
        gate_passes: cur_pass,
        superseded_previous: false,
        historical_only: false,
        block_code: "IDEMPOTENT_REPLAY",
        reason: "identical receipt replay at current position ignored",
        next_state: state,
      }
    }
    // Conflicting receipt at equal position blocks acceptance!
    let conflicted : ReceiptGateState = {
      gate_scope: state.gate_scope,
      has_current: state.has_current,
      current_position: next_pos,
      current_verdict: state.current_verdict,
      current_receipt_id: state.current_receipt_id,
      current_evidence_digest: state.current_evidence_digest,
      pending_newer_run: state.pending_newer_run,
      conflict_at_current_position: true,
    }
    return {
      admitted: false,
      gate_passes: false,
      superseded_previous: false,
      historical_only: false,
      block_code: "CONFLICTING_RECEIPT_AT_CURRENT_POSITION",
      reason: "conflicting receipt at current run position " +
      state.current_position.to_string() +
      " blocks acceptance",
      next_state: conflicted,
    }
  }

  // Proposed position < current position: stale replay cannot regress current verdict!
  {
    admitted: false,
    gate_passes: cur_pass,
    superseded_previous: false,
    historical_only: true,
    block_code: "STALE_RECEIPT_REPLAY",
    reason: "older receipt at position " +
    receipt.run_position.to_string() +
    " cannot supersede current position " +
    next_pos.to_string(),
    next_state: state,
  }
}

// ============================================================================
// SRC-061: Exact Acceptance Check Integrity & Non-Vacuous Check Validator
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum CheckRowStatus {
  CheckRowPass(verified_eligible~ : Bool)
  CheckRowFail(reason~ : String)
  CheckRowUnknown(reason~ : String)
}

///|
#derive(Eq, Debug)
pub(all) struct CheckTableRow {
  row_id : String
  status : CheckRowStatus
}

///|
#derive(Eq, Debug)
pub(all) struct AcceptanceCheckInput {
  check_id : String
  claimed_pass : Bool
  required_refs : Array[String]
  resolved_refs : Array[String]
  required_files : Array[String]
  present_files : Array[String]
  presence_only_check : Bool
  executed_assertion_count : Int
  required_scan_roots : Array[String]
  actual_scanned_roots : Array[String]
  table_rows : Array[CheckTableRow]
  reported_settled_count : Int?
  is_synthetic_golden_fixture : Bool
  requests_live_authorization : Bool
  has_real_world_effect : Bool
  uses_live_credentials : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct CheckAuditReport {
  valid_pass : Bool
  execution_refused : Bool
  missing_refs : Array[String]
  missing_files : Array[String]
  missing_scan_roots : Array[String]
  verified_settled_count : Int
  failed_row_count : Int
  unknown_row_count : Int
  violations : Array[String]
}

///|
/// SRC-061 Scenario 3: Validates synthetic golden fixture profile BEFORE test
/// execution. Refuses any fixture that requests live authorization, carries
/// real-world signing/minting effects, or touches live credentials.
pub fn validate_synthetic_fixture_profile(
  fixture_id : String,
  requests_live_auth : Bool,
  has_real_world_effect : Bool,
  uses_live_credentials : Bool,
) -> Result[Unit, DreamscapeError] {
  if requests_live_auth {
    return Err(
      AuthorizationDenied(
        "synthetic golden fixture '" +
        fixture_id +
        "' refused before execution: requests live authorization",
      ),
    )
  }
  if has_real_world_effect {
    return Err(
      AuthorizationDenied(
        "synthetic golden fixture '" +
        fixture_id +
        "' refused before execution: produces real-world effect",
      ),
    )
  }
  if uses_live_credentials {
    return Err(
      AuthorizationDenied(
        "synthetic golden fixture '" +
        fixture_id +
        "' refused before execution: uses live credentials",
      ),
    )
  }
  Ok(())
}

///|
/// SRC-061: Non-vacuous check validator. Fails closed on missing refs, missing
/// required files, presence-only file checks (zero real assertions), unscanned
/// target folders (e.g. PY2MBT missing scan root), settlement tables counting
/// FAIL/UNKNOWN rows as settled, and synthetic golden fixtures requesting live
/// signing authority or real-world effects.
pub fn audit_check_result(input : AcceptanceCheckInput) -> CheckAuditReport {
  let missing_refs : Array[String] = []
  let missing_files : Array[String] = []
  let missing_scan_roots : Array[String] = []
  let violations : Array[String] = []
  let mut execution_refused = false

  // Isolate synthetic golden clearance fixtures before execution!
  if input.is_synthetic_golden_fixture {
    match
      validate_synthetic_fixture_profile(
        input.check_id,
        input.requests_live_authorization,
        input.has_real_world_effect,
        input.uses_live_credentials,
      ) {
      Ok(_) => ()
      Err(e) => {
        execution_refused = true
        violations.push("SYNTHETIC_FIXTURE_LIVE_AUTHORITY_DENIED: " + e.message())
      }
    }
  }

  for req_ref in input.required_refs {
    if !k15g_array_contains_str(input.resolved_refs, req_ref) {
      missing_refs.push(req_ref)
    }
  }
  if missing_refs.length() > 0 {
    violations.push(
      "MISSING_PINNED_REF: " + missing_refs.length().to_string() + " missing",
    )
  }

  for req_file in input.required_files {
    if !k15g_array_contains_str(input.present_files, req_file) {
      missing_files.push(req_file)
    }
  }
  if missing_files.length() > 0 {
    violations.push(
      "MISSING_REQUIRED_FILE: " + missing_files.length().to_string() + " missing",
    )
  }

  if input.presence_only_check {
    violations.push(
      "PRESENCE_ONLY_CHECK: check verifies only file existence without executing assertions",
    )
  }
  if input.executed_assertion_count <= 0 {
    violations.push(
      "UNEXECUTED_ASSERTION: executed_assertion_count must be > 0",
    )
  }

  let norm_scanned : Array[String] = []
  for root in input.actual_scanned_roots {
    norm_scanned.push(k15g_normalize_path(root))
  }
  for req_root in input.required_scan_roots {
    let nr = k15g_normalize_path(req_root)
    if !k15g_array_contains_str(norm_scanned, nr) {
      missing_scan_roots.push(req_root)
    }
  }
  if missing_scan_roots.length() > 0 {
    violations.push(
      "MISSING_SCAN_ROOT: required target folders were never scanned",
    )
  }

  let mut verified_settled_count = 0
  let mut failed_row_count = 0
  let mut unknown_row_count = 0
  for row in input.table_rows {
    match row.status {
      CheckRowPass(verified_eligible~) =>
        if verified_eligible {
          verified_settled_count = verified_settled_count + 1
        } else {
          unknown_row_count = unknown_row_count + 1
        }
      CheckRowFail(_) => failed_row_count = failed_row_count + 1
      CheckRowUnknown(_) => unknown_row_count = unknown_row_count + 1
    }
  }
  match input.reported_settled_count {
    Some(rep) =>
      if rep != verified_settled_count {
        violations.push(
          "SETTLEMENT_COUNT_MISMATCH: reported=" +
          rep.to_string() +
          " verified_eligible_pass=" +
          verified_settled_count.to_string() +
          " (FAIL/UNKNOWN rows never count as settled)",
        )
      }
    None => ()
  }
  if failed_row_count > 0 {
    violations.push(
      "TABLE_HAS_FAIL_ROWS: " + failed_row_count.to_string() + " row(s) failed",
    )
  }

  if !input.claimed_pass {
    violations.push("CHECK_REPORTED_FAIL")
  }

  let valid_pass = input.claimed_pass &&
    !execution_refused &&
    violations.length() == 0
  {
    valid_pass,
    execution_refused,
    missing_refs: k15g_sort_strings(missing_refs),
    missing_files: k15g_sort_strings(missing_files),
    missing_scan_roots: k15g_sort_strings(missing_scan_roots),
    verified_settled_count,
    failed_row_count,
    unknown_row_count,
    violations,
  }
}

// ============================================================================
// SRC-062: Oracle Cut Coverage (`verify_oracle_pins`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct OraclePinEntry {
  repo_name : String
  pinned_commit : String
  commit_exists_in_repo : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct OracleModuleComparison {
  module_name : String
  compared : Bool
  drifted : Bool
  expected_digest : String
  observed_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct OraclePinVerificationInput {
  cut_tree_sha : String
  ruling_epoch : Int64
  pins : Array[OraclePinEntry]
  expected_modules : Array[String]
  comparisons : Array[OracleModuleComparison]
}

///|
#derive(Eq, Debug)
pub(all) struct OracleCutReport {
  gate_green : Bool
  receipt_ready : Bool
  cut_tree_sha : String
  ruling_epoch : Int64
  expected_module_count : Int
  compared_module_count : Int
  unresolved_pins : Array[String]
  untested_modules : Array[String]
  drifted_modules : Array[String]
  tested_modules : Array[String]
  comparison_digest : String
  reasons : Array[String]
}

///|
/// SRC-062: Verifies every pinned commit in `ORACLE-PINS.json` exists in its
/// immutable repo, requires 100% of expected modules to be compared (rejecting
/// zero or partial comparisons), and rejects any missing or drifted module.
/// Produces a canonical `comparison_digest` when receipt-ready.
pub fn verify_oracle_pins(
  input : OraclePinVerificationInput,
) -> OracleCutReport {
  let unresolved_pins : Array[String] = []
  let untested_modules : Array[String] = []
  let drifted_modules : Array[String] = []
  let tested_modules : Array[String] = []
  let reasons : Array[String] = []

  if k15g_is_blank(input.cut_tree_sha) || input.ruling_epoch < 0L {
    reasons.push("cut_tree_sha and non-negative ruling_epoch are required")
  }
  if input.pins.length() == 0 {
    reasons.push("no oracle pin entries provided")
  }
  if input.expected_modules.length() == 0 {
    reasons.push("expected_modules manifest is empty")
  }

  for pin in input.pins {
    if k15g_is_blank(pin.pinned_commit) || !pin.commit_exists_in_repo {
      let label = pin.repo_name + "@" + pin.pinned_commit
      unresolved_pins.push(label)
      reasons.push("unresolved oracle pin commit missing from repo: " + label)
    }
  }

  let comp_map : Map[String, OracleModuleComparison] = Map([])
  for c in input.comparisons {
    comp_map[c.module_name] = c
  }

  let mut compared_count = 0
  let digest_sb = StringBuilder()
  digest_sb.write_string("oracle-cut:")
  digest_sb.write_string(input.cut_tree_sha)
  digest_sb.write_string(":epoch=")
  digest_sb.write_string(input.ruling_epoch.to_string())

  let sorted_expected = k15g_sort_strings(input.expected_modules)
  for mod_name in sorted_expected {
    match comp_map.get(mod_name) {
      None => {
        untested_modules.push(mod_name)
        reasons.push("oracle module not compared: " + mod_name)
      }
      Some(comp) =>
        if !comp.compared {
          untested_modules.push(mod_name)
          reasons.push("oracle module comparison skipped: " + mod_name)
        } else {
          compared_count = compared_count + 1
          let digest_mismatch = k15g_is_blank(comp.expected_digest) ||
            k15g_is_blank(comp.observed_digest) ||
            !constant_time_eq_str(comp.expected_digest, comp.observed_digest)
          if comp.drifted || digest_mismatch {
            drifted_modules.push(mod_name)
            reasons.push("oracle module drifted: " + mod_name)
          } else {
            tested_modules.push(mod_name)
            digest_sb.write_char('|')
            digest_sb.write_string(mod_name)
            digest_sb.write_char('=')
            digest_sb.write_string(comp.observed_digest)
          }
        }
    }
  }

  if input.expected_modules.length() > 0 && compared_count == 0 {
    reasons.push("zero-module oracle comparison cannot pass")
  } else if compared_count < input.expected_modules.length() {
    reasons.push(
      "partial oracle comparison (" +
      compared_count.to_string() +
      "/" +
      input.expected_modules.length().to_string() +
      ") cannot pass",
    )
  }

  let gate_green = !k15g_is_blank(input.cut_tree_sha) &&
    input.ruling_epoch >= 0L &&
    input.pins.length() > 0 &&
    input.expected_modules.length() > 0 &&
    unresolved_pins.length() == 0 &&
    untested_modules.length() == 0 &&
    drifted_modules.length() == 0 &&
    compared_count == input.expected_modules.length()

  let comparison_digest = if gate_green {
    sha256_hex(digest_sb.to_string())
  } else {
    ""
  }

  {
    gate_green,
    receipt_ready: gate_green,
    cut_tree_sha: input.cut_tree_sha,
    ruling_epoch: input.ruling_epoch,
    expected_module_count: input.expected_modules.length(),
    compared_module_count: compared_count,
    unresolved_pins: k15g_sort_strings(unresolved_pins),
    untested_modules: k15g_sort_strings(untested_modules),
    drifted_modules: k15g_sort_strings(drifted_modules),
    tested_modules: k15g_sort_strings(tested_modules),
    comparison_digest,
    reasons,
  }
}

// ============================================================================
// SRC-063: Preview Signing Authority Isolation (`admit_signing_path`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct RegisteredAuditedSubmitter {
  submitter_id : String
  executable_path : String
  executable_digest : String
  bound_tree_sha : String
  bound_ruling_epoch : Int64
  active_permit_id : String
  audit_record_id : String
  active : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SigningPathRequest {
  caller_id : String
  executable_path : String
  executable_digest : String
  git_ref : String
  tree_sha : String
  ruling_epoch : Int64
  permit_id : String
  claims_authority_via_graph_edge : Bool
  contains_raw_seed_material : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SigningAdmissionDecision {
  admitted : Bool
  signing_material_isolated : Bool
  matched_submitter_id : String
  block_code : String
  reason : String
}

///|
/// SRC-063: Admits ONLY the registered audited submitter bound to its exact
/// executable digest, tree SHA, ruling epoch, and active permit. Denies
/// unaudited k17 scripts, stray `origin/main` signers, graph-edge authority
/// claims, raw seed material in Dreamscape, and stale bindings after code or
/// tree changes.
pub fn admit_signing_path(
  registered : Array[RegisteredAuditedSubmitter],
  req : SigningPathRequest,
) -> SigningAdmissionDecision {
  if req.contains_raw_seed_material {
    return {
      admitted: false,
      signing_material_isolated: false,
      matched_submitter_id: "",
      block_code: "RAW_SEED_MATERIAL_FORBIDDEN",
      reason: "signing material must remain outside Dreamscape",
    }
  }
  if req.claims_authority_via_graph_edge {
    return {
      admitted: false,
      signing_material_isolated: true,
      matched_submitter_id: "",
      block_code: "GRAPH_EDGE_ADVISORY_ONLY",
      reason: "knowledge graph edges are advisory and never grant signing authority",
    }
  }
  if k15g_is_blank(req.caller_id) ||
    k15g_is_blank(req.executable_path) ||
    k15g_is_blank(req.executable_digest) ||
    k15g_is_blank(req.tree_sha) ||
    k15g_is_blank(req.permit_id) {
    return {
      admitted: false,
      signing_material_isolated: true,
      matched_submitter_id: "",
      block_code: "INCOMPLETE_SIGNING_REQUEST",
      reason: "caller_id, executable_path, executable_digest, tree_sha, and permit_id are required",
    }
  }

  let norm_req_path = k15g_normalize_path(req.executable_path)
  let mut matched : RegisteredAuditedSubmitter? = None
  for sub in registered {
    if sub.submitter_id == req.caller_id &&
      k15g_normalize_path(sub.executable_path) == norm_req_path {
      matched = Some(sub)
      break
    }
  }

  match matched {
    None =>
      {
        admitted: false,
        signing_material_isolated: true,
        matched_submitter_id: "",
        block_code: "UNREGISTERED_SIGNING_PATH",
        reason: "unaudited caller '" +
        req.caller_id +
        "' at '" +
        req.executable_path +
        "' (ref=" +
        req.git_ref +
        ") denied before signing effect",
      }
    Some(sub) => {
      if !sub.active || k15g_is_blank(sub.audit_record_id) {
        return {
          admitted: false,
          signing_material_isolated: true,
          matched_submitter_id: sub.submitter_id,
          block_code: "INACTIVE_OR_UNAUDITED_SUBMITTER",
          reason: "submitter " + sub.submitter_id + " is inactive or unaudited",
        }
      }
      if !constant_time_eq_str(sub.executable_digest, req.executable_digest) {
        return {
          admitted: false,
          signing_material_isolated: true,
          matched_submitter_id: sub.submitter_id,
          block_code: "EXECUTABLE_DIGEST_DRIFT",
          reason: "executable digest changed; prior authorization invalid until re-audited",
        }
      }
      if sub.bound_tree_sha != req.tree_sha {
        return {
          admitted: false,
          signing_material_isolated: true,
          matched_submitter_id: sub.submitter_id,
          block_code: "TREE_BINDING_CHANGED",
          reason: "tree SHA changed from " +
          sub.bound_tree_sha +
          " to " +
          req.tree_sha +
          "; prior authorization invalid",
        }
      }
      if sub.bound_ruling_epoch != req.ruling_epoch {
        return {
          admitted: false,
          signing_material_isolated: true,
          matched_submitter_id: sub.submitter_id,
          block_code: "RULING_EPOCH_MISMATCH",
          reason: "ruling epoch mismatch for audited submitter",
        }
      }
      if !constant_time_eq_str(sub.active_permit_id, req.permit_id) {
        return {
          admitted: false,
          signing_material_isolated: true,
          matched_submitter_id: sub.submitter_id,
          block_code: "PERMIT_MISMATCH",
          reason: "permit_id does not match active authorized permit",
        }
      }
      {
        admitted: true,
        signing_material_isolated: true,
        matched_submitter_id: sub.submitter_id,
        block_code: "",
        reason: "audited signing path verified under " + sub.audit_record_id,
      }
    }
  }
}

// ============================================================================
// SRC-064: Atomic Preview Attempts + DUST Spend Reservation
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct TrustedPreviewClearance {
  clearance_id : String
  bound_tree_sha : String
  ruling_epoch : Int64
  attempt_cap : Int64
  spend_cap_dust : Int64
  issuer_digest : String
}

///|
#derive(Eq, Debug)
pub(all) enum ReservationStatus {
  PreviewReservedActive
  PreviewUncertainHeld(String)
  PreviewSettled(actual_dust~ : Int64, receipt_digest~ : String)
  PreviewAuthoritativelyCancelled(proof_digest~ : String)
}

///|
#derive(Eq, Debug)
pub(all) struct PreviewReservation {
  reservation_id : String
  op_id : String
  reserved_dust : Int64
  status : ReservationStatus
}

///|
#derive(Eq, Debug)
pub(all) struct PreviewReservationRequest {
  op_id : String
  requested_dust : Int64
  caller_claimed_attempt_cap : Int64?
  caller_claimed_spend_cap : Int64?
}

///|
#derive(Eq, Debug)
pub(all) struct PreviewAdmissionDecision {
  admitted : Bool
  reservation_id : String
  attempts_used : Int64
  attempt_cap : Int64
  reserved_dust : Int64
  spend_cap_dust : Int64
  block_code : String
  reason : String
}

///|
pub struct PreviewBudgetLedger {
  clearance : TrustedPreviewClearance
  mut attempts_used : Int64
  mut reserved_dust : Int64
  reservations : Map[String, PreviewReservation]
  mut seq : Int64
}

///|
pub fn PreviewBudgetLedger::new(
  clearance : TrustedPreviewClearance,
) -> Result[PreviewBudgetLedger, DreamscapeError] {
  if k15g_is_blank(clearance.clearance_id) ||
    k15g_is_blank(clearance.bound_tree_sha) ||
    k15g_is_blank(clearance.issuer_digest) {
    return Err(
      InvalidInput(
        "clearance_id, bound_tree_sha, and issuer_digest must be non-empty",
      ),
    )
  }
  if clearance.ruling_epoch < 0L ||
    clearance.attempt_cap < 0L ||
    clearance.spend_cap_dust < 0L {
    return Err(
      InvalidInput("ruling_epoch, attempt_cap, and spend_cap_dust must be >= 0"),
    )
  }
  Ok({
    clearance,
    attempts_used: 0L,
    reserved_dust: 0L,
    reservations: Map([]),
    seq: 0L,
  })
}

///|
pub fn PreviewBudgetLedger::has_uncertain_reservations(
  self : PreviewBudgetLedger,
) -> Bool {
  let mut found = false
  self.reservations.each(fn(_k, v) {
    match v.status {
      PreviewUncertainHeld(_) => found = true
      _ => ()
    }
  })
  found
}

///|
pub fn PreviewBudgetLedger::remaining_attempts(
  self : PreviewBudgetLedger,
) -> Int64 {
  if self.clearance.attempt_cap >= self.attempts_used {
    self.clearance.attempt_cap - self.attempts_used
  } else {
    0L
  }
}

///|
pub fn PreviewBudgetLedger::remaining_spend_dust(
  self : PreviewBudgetLedger,
) -> Int64 {
  if self.clearance.spend_cap_dust >= self.reserved_dust {
    self.clearance.spend_cap_dust - self.reserved_dust
  } else {
    0L
  }
}

///|
/// SRC-064: Atomically reserves BOTH attempt count and DUST spend against the
/// trusted clearance via `@proofs.admit_preview_budget`. Rejects caller-inflated
/// attempt or spend allowances, duplicate operation IDs, unresolved uncertain
/// reservations, and any request exceeding either cap.
pub fn PreviewBudgetLedger::reserve(
  self : PreviewBudgetLedger,
  req : PreviewReservationRequest,
) -> PreviewAdmissionDecision {
  if k15g_is_blank(req.op_id) {
    return {
      admitted: false,
      reservation_id: "",
      attempts_used: self.attempts_used,
      attempt_cap: self.clearance.attempt_cap,
      reserved_dust: self.reserved_dust,
      spend_cap_dust: self.clearance.spend_cap_dust,
      block_code: "INVALID_OP_ID",
      reason: "op_id must be non-empty",
    }
  }
  if self.reservations.contains(req.op_id) {
    return {
      admitted: false,
      reservation_id: "",
      attempts_used: self.attempts_used,
      attempt_cap: self.clearance.attempt_cap,
      reserved_dust: self.reserved_dust,
      spend_cap_dust: self.clearance.spend_cap_dust,
      block_code: "DUPLICATE_OP_ID",
      reason: "operation " + req.op_id + " already recorded in preview budget ledger",
    }
  }
  match req.caller_claimed_attempt_cap {
    Some(claimed) =>
      if claimed > self.clearance.attempt_cap {
        return {
          admitted: false,
          reservation_id: "",
          attempts_used: self.attempts_used,
          attempt_cap: self.clearance.attempt_cap,
          reserved_dust: self.reserved_dust,
          spend_cap_dust: self.clearance.spend_cap_dust,
          block_code: "INFLATED_ATTEMPT_ALLOWANCE",
          reason: "request inflated attempt allowance (" +
          claimed.to_string() +
          " > trusted " +
          self.clearance.attempt_cap.to_string() +
          ")",
        }
      }
    None => ()
  }
  match req.caller_claimed_spend_cap {
    Some(claimed) =>
      if claimed > self.clearance.spend_cap_dust {
        return {
          admitted: false,
          reservation_id: "",
          attempts_used: self.attempts_used,
          attempt_cap: self.clearance.attempt_cap,
          reserved_dust: self.reserved_dust,
          spend_cap_dust: self.clearance.spend_cap_dust,
          block_code: "INFLATED_SPEND_ALLOWANCE",
          reason: "request inflated spend cap (" +
          claimed.to_string() +
          " > trusted " +
          self.clearance.spend_cap_dust.to_string() +
          ")",
        }
      }
    None => ()
  }
  if self.has_uncertain_reservations() {
    return {
      admitted: false,
      reservation_id: "",
      attempts_used: self.attempts_used,
      attempt_cap: self.clearance.attempt_cap,
      reserved_dust: self.reserved_dust,
      spend_cap_dust: self.clearance.spend_cap_dust,
      block_code: "UNCERTAIN_RESERVATION_HELD",
      reason: "cannot admit further spend while an uncertain Preview reservation awaits reconciliation",
    }
  }

  // Atomic dual-cap reservation via formal kernel contract.
  let (ok, next_attempts, next_reserved) = @proofs.admit_preview_budget(
    self.attempts_used,
    self.clearance.attempt_cap,
    self.reserved_dust,
    self.clearance.spend_cap_dust,
    req.requested_dust,
  )
  if !ok {
    let code = if req.requested_dust < 0L {
      "INVALID_REQUEST_AMOUNT"
    } else if self.attempts_used >= self.clearance.attempt_cap {
      "ATTEMPT_CAP_EXCEEDED"
    } else {
      "SPEND_CAP_EXCEEDED"
    }
    return {
      admitted: false,
      reservation_id: "",
      attempts_used: self.attempts_used,
      attempt_cap: self.clearance.attempt_cap,
      reserved_dust: self.reserved_dust,
      spend_cap_dust: self.clearance.spend_cap_dust,
      block_code: code,
      reason: "atomic preview budget check refused request",
    }
  }

  self.seq = self.seq + 1L
  let res_id = self.clearance.clearance_id + ":res-" + self.seq.to_string()
  self.attempts_used = next_attempts
  self.reserved_dust = next_reserved
  self.reservations[req.op_id] = {
    reservation_id: res_id,
    op_id: req.op_id,
    reserved_dust: req.requested_dust,
    status: PreviewReservedActive,
  }
  {
    admitted: true,
    reservation_id: res_id,
    attempts_used: self.attempts_used,
    attempt_cap: self.clearance.attempt_cap,
    reserved_dust: self.reserved_dust,
    spend_cap_dust: self.clearance.spend_cap_dust,
    block_code: "",
    reason: "reserved atomically under trusted clearance",
  }
}

///|
/// Marks an active reservation as uncertain after an interrupted tx outcome.
/// Retains BOTH attempt count and reserved DUST spend; uncertainty is NEVER
/// treated as unused clearance.
pub fn PreviewBudgetLedger::mark_uncertain(
  self : PreviewBudgetLedger,
  op_id : String,
  reason : String,
) -> Result[PreviewReservation, DreamscapeError] {
  match self.reservations.get(op_id) {
    None => Err(InvalidInput("unknown preview op_id: " + op_id))
    Some(res) =>
      match res.status {
        PreviewReservedActive => {
          let held : PreviewReservation = {
            reservation_id: res.reservation_id,
            op_id: res.op_id,
            reserved_dust: res.reserved_dust,
            status: PreviewUncertainHeld(reason),
          }
          self.reservations[op_id] = held
          Ok(held)
        }
        PreviewUncertainHeld(_) => Ok(res)
        PreviewSettled(_) | PreviewAuthoritativelyCancelled(_) =>
          Err(
            AuthorityConflict(
              "cannot mark already reconciled op_id uncertain: " + op_id,
            ),
          )
      }
  }
}

///|
/// Reconciles an active or uncertain reservation with an authoritative
/// settlement receipt. Releases only exact verified unused DUST delta while
/// preserving consumed attempt count.
pub fn PreviewBudgetLedger::reconcile_settled(
  self : PreviewBudgetLedger,
  op_id : String,
  actual_spent_dust : Int64,
  receipt_digest : String,
) -> Result[PreviewReservation, DreamscapeError] {
  if actual_spent_dust < 0L || k15g_is_blank(receipt_digest) {
    return Err(
      InvalidInput("non-negative actual_spent_dust and receipt_digest required"),
    )
  }
  match self.reservations.get(op_id) {
    None => Err(InvalidInput("unknown preview op_id: " + op_id))
    Some(res) =>
      match res.status {
        PreviewReservedActive | PreviewUncertainHeld(_) => {
          if actual_spent_dust <= res.reserved_dust {
            let refund = res.reserved_dust - actual_spent_dust
            if self.reserved_dust >= refund {
              self.reserved_dust = self.reserved_dust - refund
            } else {
              self.reserved_dust = 0L
            }
          } else {
            let overrun = actual_spent_dust - res.reserved_dust
            if overrun <= self.clearance.spend_cap_dust - self.reserved_dust {
              self.reserved_dust = self.reserved_dust + overrun
            } else {
              self.reserved_dust = self.clearance.spend_cap_dust
            }
          }
          let settled : PreviewReservation = {
            reservation_id: res.reservation_id,
            op_id: res.op_id,
            reserved_dust: actual_spent_dust,
            status: PreviewSettled(actual_dust=actual_spent_dust, receipt_digest~),
          }
          self.reservations[op_id] = settled
          Ok(settled)
        }
        PreviewSettled(_) | PreviewAuthoritativelyCancelled(_) =>
          Err(AuthorityConflict("op_id already reconciled: " + op_id))
      }
  }
}

///|
/// Reconciles an active or uncertain reservation when authoritative on-chain
/// proof confirms the transaction never landed. Releases reserved DUST while
/// keeping `attempts_used` monotonically accounted.
pub fn PreviewBudgetLedger::reconcile_confirmed_unused(
  self : PreviewBudgetLedger,
  op_id : String,
  authority_proof_digest : String,
) -> Result[PreviewReservation, DreamscapeError] {
  if k15g_is_blank(authority_proof_digest) {
    return Err(
      InvalidInput("authoritative proof_digest required to release reservation"),
    )
  }
  match self.reservations.get(op_id) {
    None => Err(InvalidInput("unknown preview op_id: " + op_id))
    Some(res) =>
      match res.status {
        PreviewReservedActive | PreviewUncertainHeld(_) => {
          if self.reserved_dust >= res.reserved_dust {
            self.reserved_dust = self.reserved_dust - res.reserved_dust
          } else {
            self.reserved_dust = 0L
          }
          let cancelled : PreviewReservation = {
            reservation_id: res.reservation_id,
            op_id: res.op_id,
            reserved_dust: 0L,
            status: PreviewAuthoritativelyCancelled(
              proof_digest=authority_proof_digest,
            ),
          }
          self.reservations[op_id] = cancelled
          Ok(cancelled)
        }
        PreviewSettled(_) | PreviewAuthoritativelyCancelled(_) =>
          Err(AuthorityConflict("op_id already reconciled: " + op_id))
      }
  }
}
