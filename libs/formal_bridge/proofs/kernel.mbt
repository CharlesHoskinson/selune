///|
/// Pure `moon prove`-verified Q04 Auditor / Backend Plugin Interface kernel
/// (`hoskinson/formal_bridge/proofs`).
///
/// Imported and called directly by production `libs/formal_bridge/` modules
/// (`backend_interface.mbt`, `prove_all.mbt`, `quint_plugin.mbt`) for
/// zero-drift assurance (WD-SF-007, WD-SF-008, WD-SF-009).
/// Zero external imports, zero `proof_axiomatized` assumptions.

///|
/// Core Q02 Backend EvidenceLevel cap rank (Q04-03):
/// - Empirical (0) => `0` (`L0`)
/// - Quint / jasmin-ct / jasmin-checksafety (1) => `1` (`L1`)
/// - SMT/BMC (2) => `2` iff exhaustive supported/affirmed, else `1`
/// - moon_prove / EasyCrypt (3) => `2` (`L2`)
/// - lean_bv_decide (4) => `2` iff lane audit passes, else `0` (NEVER `3`)
/// - Strict Lean / Veil (5) => `3` iff strict axiom audit passes, else `0`
pub fn core_backend_cap_rank(
  family_code : Int,
  supports_exhaustive : Bool,
  strict_audit_ok : Bool,
  bv_audit_ok : Bool,
) -> Int where {
  proof_require: valid_backend_family(family_code),
  proof_ensure: res => valid_level(res) &&
    (!(res == 3) || (family_code == 5 && strict_audit_ok)) &&
    (!(family_code == 5) ||
      ((strict_audit_ok && res == 3) || (!strict_audit_ok && res == 0))) &&
    (!(family_code == 4) ||
      (res <= 2 && ((bv_audit_ok && res == 2) || (!bv_audit_ok && res == 0)))) &&
    (!(family_code == 3) || res == 2) &&
    (!(family_code == 2) ||
      ((supports_exhaustive && res == 2) || (!supports_exhaustive && res == 1))) &&
    (!(family_code == 1) || res == 1) &&
    (!(family_code == 0) || res == 0),
} {
  if family_code == 5 {
    if strict_audit_ok {
      3
    } else {
      0
    }
  } else if family_code == 4 {
    if bv_audit_ok {
      2
    } else {
      0
    }
  } else if family_code == 3 {
    2
  } else if family_code == 2 {
    if supports_exhaustive {
      2
    } else {
      1
    }
  } else if family_code == 1 {
    1
  } else {
    0
  }
}

///|
/// Unconditional core clamping of a plugin's declared `max_evidence_level`
/// against the core Q02 Backend cap (Q04-03):
/// `effective_max = min(declared_max, core_cap)`.
pub fn clamp_plugin_max_rank(
  declared_max : Int,
  core_cap : Int,
) -> Int where {
  proof_require: valid_level(declared_max) && valid_level(core_cap),
  proof_ensure: res => valid_level(res) &&
    is_min2(res, declared_max, core_cap) &&
    res <= declared_max &&
    res <= core_cap,
} {
  if declared_max <= core_cap {
    declared_max
  } else {
    core_cap
  }
}

///|
/// Monotonicity of Q04-03 plugin cap clamping:
/// lowering `declared_max` or `core_cap` never raises the clamped effective cap.
pub fn clamp_plugin_max_monotonic(
  declared1 : Int,
  cap1 : Int,
  declared2 : Int,
  cap2 : Int,
) -> Bool where {
  proof_require: valid_level(declared1) &&
    valid_level(cap1) &&
    valid_level(declared2) &&
    valid_level(cap2) &&
    declared1 <= declared2 &&
    cap1 <= cap2,
  proof_ensure: res => res == true,
} {
  let r1 = clamp_plugin_max_rank(declared1, cap1)
  let r2 = clamp_plugin_max_rank(declared2, cap2)
  r1 <= r2
}

///|
/// Effective plugin registration ceiling (static upper bound only — NEVER
/// substitutes for a per-run cap on live or imported receipts; see
/// `effective_run_cap_rank` for per-run enforcement under W2-01 / Q04-02 / Q04-03).
pub fn effective_plugin_registration_cap(
  family_code : Int,
  declared_max : Int,
  supports_exhaustive : Bool,
) -> Int where {
  proof_require: valid_backend_family(family_code) && valid_level(declared_max),
  proof_ensure: res => valid_level(res) &&
    res <= declared_max &&
    (!(family_code == 0) || res == 0) &&
    (!(family_code == 1) || res <= 1) &&
    (!(family_code == 2) || res <= 2) &&
    (!(family_code == 3) || res <= 2) &&
    (!(family_code == 4) || res <= 2) &&
    (!(res == 3) || family_code == 5),
} {
  let core_cap = core_backend_cap_rank(
    family_code,
    supports_exhaustive,
    true,
    true,
  )
  clamp_plugin_max_rank(declared_max, core_cap)
}

///|
/// Per-run core Q02 Backend EvidenceLevel cap rank (W2-01 / Q04-02 / Q04-03 / Q02-29..39):
/// Recomputed on EVERY live and imported run from actual runtime inputs — NEVER
/// from a static registration capability bit or hardcoded `true` audit flags.
/// - Empirical (0) => `0` (`L0`)
/// - Quint / jasmin-ct / jasmin-checksafety (1) => `1` (`L1`)
/// - SMT/BMC (2) => `2` iff `plan_mode == 3 && recorded_mode == 3 && has_exhaustive_fields`, else `1`
/// - moon_prove / EasyCrypt (3) => `2` (`L2`)
/// - lean_bv_decide (4) => `2` iff `bv_audit_passed && audited_goals_nonempty`, else `0` (NEVER `3`)
/// - Strict Lean / Veil (5) => `3` iff `strict_audit_passed && audited_goals_nonempty`, else `0`
pub fn core_run_backend_cap_rank(
  family_code : Int,
  plan_mode : Int,
  recorded_mode : Int,
  has_exhaustive_fields : Bool,
  strict_audit_passed : Bool,
  audited_goals_nonempty : Bool,
  bv_audit_passed : Bool,
) -> Int where {
  proof_require: valid_backend_family(family_code) &&
    valid_run_mode(plan_mode) &&
    valid_run_mode(recorded_mode),
  proof_ensure: res => valid_level(res) &&
    (!(res == 3) ||
      (family_code == 5 && strict_audit_passed && audited_goals_nonempty)) &&
    (!(family_code == 5) ||
      ((strict_audit_passed && audited_goals_nonempty && res == 3) ||
        (!(strict_audit_passed && audited_goals_nonempty) && res == 0))) &&
    (!(family_code == 4) ||
      (res <= 2 &&
        ((bv_audit_passed && audited_goals_nonempty && res == 2) ||
          (!(bv_audit_passed && audited_goals_nonempty) && res == 0)))) &&
    (!(family_code == 3) || res == 2) &&
    (!(family_code == 2) ||
      ((is_exhaustive_mode(plan_mode) &&
        is_exhaustive_mode(recorded_mode) &&
        has_exhaustive_fields &&
        res == 2) ||
        (!(is_exhaustive_mode(plan_mode) &&
          is_exhaustive_mode(recorded_mode) &&
          has_exhaustive_fields) &&
          res == 1))) &&
    (!(family_code == 1) || res == 1) &&
    (!(family_code == 0) || res == 0),
} {
  if family_code == 5 {
    if strict_audit_passed && audited_goals_nonempty {
      3
    } else {
      0
    }
  } else if family_code == 4 {
    if bv_audit_passed && audited_goals_nonempty {
      2
    } else {
      0
    }
  } else if family_code == 3 {
    2
  } else if family_code == 2 {
    if plan_mode == 3 && recorded_mode == 3 && has_exhaustive_fields {
      2
    } else {
      1
    }
  } else if family_code == 1 {
    1
  } else {
    0
  }
}

///|
/// Exact 3-way minimum over valid lattice ranks (W2-01 / Q04-03):
/// `res = min(a, b, c)` with exact membership (`res == a || res == b || res == c`).
pub fn clamp_run_cap_min3(
  a : Int,
  b : Int,
  c : Int,
) -> Int where {
  proof_require: valid_level(a) && valid_level(b) && valid_level(c),
  proof_ensure: res => valid_level(res) && is_min3(res, a, b, c),
} {
  let ab = clamp_plugin_max_rank(a, b)
  clamp_plugin_max_rank(ab, c)
}

///|
/// Per-run effective evidence cap kernel (W2-01 / Q04-02 / Q04-03):
/// Takes the strict minimum of `plugin_max`, `core_cap`, and the per-run
/// backend cap computed from `(plan_mode, recorded_mode, has_exhaustive_fields,
/// strict_audit_passed, audited_goals_nonempty, bv_audit_passed)`.
pub fn effective_run_cap_rank(
  family_code : Int,
  plan_mode : Int,
  recorded_mode : Int,
  has_exhaustive_fields : Bool,
  strict_audit_passed : Bool,
  audited_goals_nonempty : Bool,
  bv_audit_passed : Bool,
  plugin_max : Int,
  core_cap : Int,
) -> Int where {
  proof_require: valid_backend_family(family_code) &&
    valid_run_mode(plan_mode) &&
    valid_run_mode(recorded_mode) &&
    valid_level(plugin_max) &&
    valid_level(core_cap),
  proof_ensure: res => valid_level(res) &&
    res <= plugin_max &&
    res <= core_cap &&
    (!(family_code == 0) || res == 0) &&
    (!(family_code == 1) || res <= 1) &&
    (!(family_code == 2) ||
      (res <= 2 &&
        ((is_exhaustive_mode(plan_mode) &&
          is_exhaustive_mode(recorded_mode) &&
          has_exhaustive_fields) ||
          res <= 1))) &&
    (!(family_code == 3) || res <= 2) &&
    (!(family_code == 4) ||
      (res <= 2 && ((bv_audit_passed && audited_goals_nonempty) || res == 0))) &&
    (!(family_code == 5) ||
      ((strict_audit_passed && audited_goals_nonempty) || res == 0)) &&
    (!(res == 3) ||
      (family_code == 5 &&
        strict_audit_passed &&
        audited_goals_nonempty &&
        plugin_max == 3 &&
        core_cap == 3)),
} {
  let run_backend_cap = core_run_backend_cap_rank(
    family_code, plan_mode, recorded_mode, has_exhaustive_fields, strict_audit_passed,
    audited_goals_nonempty, bv_audit_passed,
  )
  clamp_run_cap_min3(plugin_max, core_cap, run_backend_cap)
}

///|
/// Dedicated Q04-09 theorem: unified Quint plugin effective cap is ALWAYS <= L1.
pub fn quint_plugin_effective_cap(declared_max : Int) -> Int where {
  proof_require: valid_level(declared_max),
  proof_ensure: res => valid_level(res) && res <= 1 && res <= declared_max,
} {
  effective_plugin_registration_cap(1, declared_max, false)
}

///|
/// Dedicated Q04-07 theorem: the Backend interface permits ONLY `evidence` (0)
/// receipts issued by a `backend-lane` (0). `gate` (1), `run-open` (2), and
/// `master-coordinator` (1) receipts are strictly rejected.
pub fn backend_receipt_kind_allowed(
  receipt_kind_code : Int,
  issuer_role_code : Int,
) -> Bool where {
  proof_require: valid_receipt_kind(receipt_kind_code) &&
    valid_issuer_role(issuer_role_code),
  proof_ensure: res => res ==
    (receipt_kind_code == 0 && issuer_role_code == 0) &&
    (!(receipt_kind_code == 1) || !res) &&
    (!(receipt_kind_code == 2) || !res) &&
    (!(issuer_role_code == 1) || !res),
} {
  receipt_kind_code == 0 && issuer_role_code == 0
}

///|
/// Runtime cap enforcement (Q04-03): a Backend receipt's evidence level must
/// not exceed the clamped plugin effective cap.
pub fn receipt_level_within_cap(
  claimed_level : Int,
  effective_cap : Int,
) -> Bool where {
  proof_require: valid_level(claimed_level) && valid_level(effective_cap),
  proof_ensure: res => res == (claimed_level <= effective_cap) &&
    (!(claimed_level > effective_cap) || !res),
} {
  claimed_level <= effective_cap
}

///|
/// Dedicated Q04-08 theorem: release Gate tree cleanliness predicate.
/// Accepts ONLY `dirty_count == 0` AND `dirty_path_count == 0`.
/// Any positive `dirty_count`, negative `dirty_count`, or non-empty dirty paths
/// is strictly rejected.
pub fn release_gate_clean_tree_kernel(
  dirty_count : Int,
  dirty_path_count : Int,
) -> Bool where {
  proof_ensure: res => res == (dirty_count == 0 && dirty_path_count == 0) &&
    (!(dirty_count > 0) || !res) &&
    (!(dirty_count < 0) || !res) &&
    (!(dirty_path_count > 0) || !res),
} {
  dirty_count == 0 && dirty_path_count == 0
}

///|
/// Dedicated W2-02 / Q04-08 theorem: release Gate requires BOTH the planned
/// request tree state AND the recorded receipt tree state to be clean (`0`).
/// A dirty request paired with clean receipt metadata is ALWAYS rejected.
pub fn release_gate_request_and_receipt_clean_kernel(
  req_dirty_count : Int,
  req_dirty_path_count : Int,
  rec_dirty_count : Int,
  rec_dirty_path_count : Int,
) -> Bool where {
  proof_ensure: res => res ==
    (req_dirty_count == 0 &&
      req_dirty_path_count == 0 &&
      rec_dirty_count == 0 &&
      rec_dirty_path_count == 0) &&
    (!(req_dirty_count > 0 || req_dirty_count < 0 || req_dirty_path_count > 0) ||
      !res) &&
    (!(rec_dirty_count > 0 || rec_dirty_count < 0 || rec_dirty_path_count > 0) ||
      !res),
} {
  release_gate_clean_tree_kernel(req_dirty_count, req_dirty_path_count) &&
  release_gate_clean_tree_kernel(rec_dirty_count, rec_dirty_path_count)
}

///|
/// Single-check Gate evaluation kernel (Q04-03, Q04-05, Q04-06, Q04-07, Q04-08):
/// Enforces fail-closed rejection on:
/// - `NEEDS-RUN` status (`is_needs_run == true`)
/// - Missing receipt (`!has_receipt`)
/// - Prohibited receipt kind or issuer role (`!backend_receipt_kind_allowed`)
/// - Non-passing / inconclusive verdict (`!is_passing_verdict(verdict_code)`)
/// - Active tree mismatch (`!tree_matches`)
/// - Evidence level exceeding clamped effective cap (`!level_within_cap`)
/// - Negative dirty count (`dirty_count < 0`)
/// - Dirty tree at release Gate (`is_release_gate && !release_gate_clean_tree_kernel(...)`)
pub fn gate_check_passes_kernel(
  has_receipt : Bool,
  is_needs_run : Bool,
  receipt_kind_code : Int,
  issuer_role_code : Int,
  verdict_code : Int,
  tree_matches : Bool,
  level_within_cap : Bool,
  is_release_gate : Bool,
  dirty_count : Int,
  dirty_path_count : Int,
) -> Bool where {
  proof_require: valid_receipt_kind(receipt_kind_code) &&
    valid_issuer_role(issuer_role_code) &&
    valid_verdict_code(verdict_code) &&
    dirty_path_count >= 0,
  proof_ensure: res => (!is_needs_run || !res) &&
    (has_receipt || !res) &&
    (receipt_kind_code == 0 || !res) &&
    (issuer_role_code == 0 || !res) &&
    (is_passing_verdict(verdict_code) || !res) &&
    (tree_matches || !res) &&
    (level_within_cap || !res) &&
    (!(dirty_count < 0) || !res) &&
    (!(is_release_gate && (dirty_count > 0 || dirty_path_count > 0)) || !res),
} {
  if is_needs_run || !has_receipt {
    false
  } else if !backend_receipt_kind_allowed(receipt_kind_code, issuer_role_code) {
    false
  } else if !(verdict_code == 0 || verdict_code == 1) {
    false
  } else if !tree_matches || !level_within_cap {
    false
  } else if dirty_count < 0 {
    false
  } else if is_release_gate &&
    !release_gate_clean_tree_kernel(dirty_count, dirty_path_count) {
    false
  } else {
    true
  }
}

///|
/// Aggregate stage/release Gate decision kernel (Q04-06, Q04-07, Q04-08):
/// Fails closed if there are zero required checks, any `NEEDS-RUN` entry,
/// any failed check, any dirty-tree rejection, any prohibited receipt kind,
/// any cap escalation rejection, or fewer passed checks than required.
pub fn stage_gate_aggregate_passes_kernel(
  required_count : Int,
  passed_count : Int,
  needs_run_count : Int,
  failed_count : Int,
  dirty_rejected_count : Int,
  kind_rejected_count : Int,
  cap_rejected_count : Int,
) -> Bool where {
  proof_require: required_count >= 0 &&
    passed_count >= 0 &&
    needs_run_count >= 0 &&
    failed_count >= 0 &&
    dirty_rejected_count >= 0 &&
    kind_rejected_count >= 0 &&
    cap_rejected_count >= 0,
  proof_ensure: res => (!(required_count == 0) || !res) &&
    (!(needs_run_count > 0) || !res) &&
    (!(failed_count > 0) || !res) &&
    (!(dirty_rejected_count > 0) || !res) &&
    (!(kind_rejected_count > 0) || !res) &&
    (!(cap_rejected_count > 0) || !res) &&
    (!(passed_count < required_count) || !res),
} {
  required_count > 0 &&
  needs_run_count == 0 &&
  failed_count == 0 &&
  dirty_rejected_count == 0 &&
  kind_rejected_count == 0 &&
  cap_rejected_count == 0 &&
  passed_count >= required_count
}
