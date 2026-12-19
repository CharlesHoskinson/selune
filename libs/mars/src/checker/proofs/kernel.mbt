///|
/// Pure `moon prove`-verified Q02 Evidence Levels & Closure kernel
/// (`hoskinson/agentic_mars/src/checker/proofs`).
///
/// Imported and called directly by production `libs/mars/src/checker/lattice.mbt`
/// (zero-drift kernel architecture, WD-SF-007 / WD-SF-008 / WD-SF-009).
/// Zero external imports, zero `proof_axiomatized` assumptions.

///|
/// Strict 9-test ordered closure classifier for formal obligation rows (Q02-02..Q02-05,
/// Q02-12, Q02-14, Q02-23, Erratum E1):
/// 1. written `blocked` -> 0 (`blocked`)
/// 2. written `assumed` -> 1 (`assumed`)
/// 3. no binding in any role -> 2 (`open`)
/// 4. at least one binding, missing required binding role -> 3 (`owed`)
/// 5. all required bindings present, read/source stale -> 4 (`stale-source`)
/// 6. after 1-5 fall through, lacks current-tree receipt -> 5 (`not-audited`)
/// 7. after 1-5 fall through, receipt outside Backend accept set -> 6 (`failed`)
/// 8. unclosed plain USES or undischarged USES ANY -> 3 (`owed`)
/// 9. closed (`7=proved`, `8=refuted`, `9=model-proved`, `10=implementation-proved`)
pub fn classify_formal_closure_code(
  is_written_blocked : Bool,
  is_written_assumed : Bool,
  has_any_binding : Bool,
  missing_required_binding : Bool,
  source_or_read_stale : Bool,
  has_current_receipt : Bool,
  receipt_in_accept_set : Bool,
  dep_unclosed_or_undischarged : Bool,
  closed_target_code : Int,
) -> Int where {
  proof_require: valid_closed_target_code(closed_target_code),
  proof_ensure: res => valid_closure_code(res) &&
    (!is_written_blocked || res == 0) &&
    (!(!is_written_blocked && is_written_assumed) || res == 1) &&
    (!(!is_written_blocked && !is_written_assumed && !has_any_binding) ||
      res == 2) &&
    (!(!is_written_blocked &&
      !is_written_assumed &&
      has_any_binding &&
      missing_required_binding) ||
      res == 3) &&
    (!(!is_written_blocked &&
      !is_written_assumed &&
      has_any_binding &&
      !missing_required_binding &&
      source_or_read_stale) ||
      res == 4) &&
    (!(!is_written_blocked &&
      !is_written_assumed &&
      has_any_binding &&
      !missing_required_binding &&
      !source_or_read_stale &&
      !has_current_receipt) ||
      res == 5) &&
    (!(!is_written_blocked &&
      !is_written_assumed &&
      has_any_binding &&
      !missing_required_binding &&
      !source_or_read_stale &&
      has_current_receipt &&
      !receipt_in_accept_set) ||
      res == 6) &&
    (!(!is_written_blocked &&
      !is_written_assumed &&
      has_any_binding &&
      !missing_required_binding &&
      !source_or_read_stale &&
      has_current_receipt &&
      receipt_in_accept_set &&
      dep_unclosed_or_undischarged) ||
      res == 3) &&
    (!(!is_written_blocked &&
      !is_written_assumed &&
      has_any_binding &&
      !missing_required_binding &&
      !source_or_read_stale &&
      has_current_receipt &&
      receipt_in_accept_set &&
      !dep_unclosed_or_undischarged) ||
      (is_closed_code(res) && res == 7 + closed_target_code)),
} {
  if is_written_blocked {
    0
  } else if is_written_assumed {
    1
  } else if !has_any_binding {
    2
  } else if missing_required_binding {
    3
  } else if source_or_read_stale {
    4
  } else if !has_current_receipt {
    5
  } else if !receipt_in_accept_set {
    6
  } else if dep_unclosed_or_undischarged {
    3
  } else if closed_target_code == 0 {
    7
  } else if closed_target_code == 1 {
    8
  } else if closed_target_code == 2 {
    9
  } else {
    10
  }
}

///|
/// Closure eligibility rank (Q02-17, Q02-18):
/// - Unclosed statuses (`0..6`) => `0` (`L0`)
/// - Closed statuses (`7..10`) => `3` (`L3`)
pub fn closure_eligibility_rank(closure_code : Int) -> Int where {
  proof_require: valid_closure_code(closure_code),
  proof_ensure: res => valid_level(res) &&
    ((is_closed_code(closure_code) && res == 3) ||
      (!is_closed_code(closure_code) && res == 0)),
} {
  if closure_code >= 7 {
    3
  } else {
    0
  }
}

///|
/// Declared Backend cap rank (Q02-29..Q02-41):
/// - Empirical (0) => `0` (`L0`)
/// - Quint / jasmin-ct / jasmin-checksafety (1) => `1` (`L1`)
/// - SMT/BMC (2) => `2` iff plan, recorded, and total backend predicate all affirm exhaustive, else `1`
/// - moon_prove / EasyCrypt (3) => `2` (`L2`)
/// - lean_bv_decide (4) => `2` iff lane audit passes, else `0` (NEVER `3`)
/// - Strict Lean / Veil-through-Lean (5) => `3` iff strict axiom audit passes, else `0`
pub fn backend_cap_rank(
  backend_code : Int,
  plan_exhaustive : Bool,
  recorded_exhaustive : Bool,
  predicate_exhaustive : Bool,
  strict_audit_ok : Bool,
  bv_audit_ok : Bool,
) -> Int where {
  proof_require: valid_backend_code(backend_code),
  proof_ensure: res => valid_level(res) &&
    (!(res == 3) || (backend_code == 5 && strict_audit_ok)) &&
    (!(backend_code == 5) ||
      ((strict_audit_ok && res == 3) || (!strict_audit_ok && res == 0))) &&
    (!(backend_code == 4) ||
      (res <= 2 && ((bv_audit_ok && res == 2) || (!bv_audit_ok && res == 0)))) &&
    (!(backend_code == 3) || res == 2) &&
    (!(backend_code == 2) ||
      (((plan_exhaustive && recorded_exhaustive && predicate_exhaustive) &&
        res == 2) ||
        (!(plan_exhaustive && recorded_exhaustive && predicate_exhaustive) &&
        res == 1))) &&
    (!(backend_code == 1) || res == 1) &&
    (!(backend_code == 0) || res == 0),
} {
  if backend_code == 5 {
    if strict_audit_ok {
      3
    } else {
      0
    }
  } else if backend_code == 4 {
    if bv_audit_ok {
      2
    } else {
      0
    }
  } else if backend_code == 3 {
    2
  } else if backend_code == 2 {
    if plan_exhaustive && recorded_exhaustive && predicate_exhaustive {
      2
    } else {
      1
    }
  } else if backend_code == 1 {
    1
  } else {
    0
  }
}

///|
/// Pure minimum of two valid lattice ranks.
pub fn min_level_rank(a : Int, b : Int) -> Int where {
  proof_require: valid_level(a) && valid_level(b),
  proof_ensure: res => valid_level(res) && is_min2(res, a, b),
} {
  if a <= b {
    a
  } else {
    b
  }
}

///|
/// Neutral USES floor when a row declares zero plain USES and zero USES ANY groups (Q02-08).
pub fn neutral_uses_floor_rank() -> Int where {
  proof_ensure: res => valid_level(res) && res == 3,
} {
  3
}

///|
/// Fold one plain USES or selected USES ANY dependency level into the USES floor (Q02-07).
pub fn combine_uses_floor_rank(acc_floor : Int, dep_level : Int) -> Int where {
  proof_require: valid_level(acc_floor) && valid_level(dep_level),
  proof_ensure: res => valid_level(res) && is_min2(res, acc_floor, dep_level),
} {
  min_level_rank(acc_floor, dep_level)
}

///|
/// Core Q02 EvidenceLevel function (Q02-01, Q02-06, Q02-17, Q02-18, Q02-26, Q02-28):
/// 1. Exclusions (`is_written_assumed || is_written_blocked || non_upgradable`) fire FIRST -> `0` (`L0`).
/// 2. Otherwise `min(closure_eligibility(closure_code), backend_cap, uses_floor)`.
/// Proves:
/// - Exclusions precede any positive level (`L0` guaranteed).
/// - Zero closure eligibility (`closure_code < 7`) cannot be upgraded by any Backend cap or USES floor.
/// - Non-upgradability: result never exceeds `backend_cap` or `uses_floor`.
pub fn compute_evidence_level_rank(
  is_written_assumed : Bool,
  is_written_blocked : Bool,
  non_upgradable : Bool,
  closure_code : Int,
  backend_cap : Int,
  uses_floor : Int,
) -> Int where {
  proof_require: valid_closure_code(closure_code) &&
    valid_level(backend_cap) &&
    valid_level(uses_floor),
  proof_ensure: res => valid_level(res) &&
    (!(is_written_assumed || is_written_blocked || non_upgradable) || res == 0) &&
    (is_closed_code(closure_code) || res == 0) &&
    res <= backend_cap &&
    res <= uses_floor &&
    ((is_written_assumed || is_written_blocked || non_upgradable) ||
      (!is_closed_code(closure_code) && res == 0) ||
      (is_closed_code(closure_code) && is_min3(res, 3, backend_cap, uses_floor))),
} {
  if is_written_assumed || is_written_blocked || non_upgradable {
    0
  } else {
    let elig = closure_eligibility_rank(closure_code)
    let ab = min_level_rank(elig, backend_cap)
    min_level_rank(ab, uses_floor)
  }
}

///|
/// Monotonicity theorem for the Q02 EvidenceLevel lattice (non-upgradability):
/// lowering any component (`closure_eligibility`, `backend_cap`, `uses_floor`)
/// never increases the computed EvidenceLevel.
pub fn evidence_level_monotonic(
  elig1 : Int,
  cap1 : Int,
  floor1 : Int,
  elig2 : Int,
  cap2 : Int,
  floor2 : Int,
) -> Bool where {
  proof_require: valid_level(elig1) &&
    valid_level(cap1) &&
    valid_level(floor1) &&
    valid_level(elig2) &&
    valid_level(cap2) &&
    valid_level(floor2) &&
    elig1 <= elig2 &&
    cap1 <= cap2 &&
    floor1 <= floor2,
  proof_ensure: res => res == true,
} {
  let l1 = min_level_rank(min_level_rank(elig1, cap1), floor1)
  let l2 = min_level_rank(min_level_rank(elig2, cap2), floor2)
  l1 <= l2
}

///|
/// Plain USES edge closure predicate (Q02-13):
/// accepts `proved` (7), `model-proved` (9), `implementation-proved` (10);
/// rejects `refuted` (8) and all unclosed codes (`0..6`).
pub fn plain_uses_edge_closed_kernel(dep_closure_code : Int) -> Bool where {
  proof_require: valid_closure_code(dep_closure_code),
  proof_ensure: res => res == is_positive_closed_code(dep_closure_code) &&
    (!(dep_closure_code == 8) || !res),
} {
  dep_closure_code == 7 || dep_closure_code == 9 || dep_closure_code == 10
}

///|
/// USES ANY member qualification predicate (Q02-09, Q02-52):
/// requires non-refuted closed status AND every external premise in consumer GIVEN.
pub fn uses_any_member_qualifies_kernel(
  member_closure_code : Int,
  all_ext_premises_in_given : Bool,
) -> Bool where {
  proof_require: valid_closure_code(member_closure_code),
  proof_ensure: res => res ==
    (is_positive_closed_code(member_closure_code) && all_ext_premises_in_given) &&
    (!(member_closure_code == 8) || !res) &&
    (all_ext_premises_in_given || !res),
} {
  plain_uses_edge_closed_kernel(member_closure_code) &&
  all_ext_premises_in_given
}

///|
/// Formal release obligation satisfaction predicate (Q02-19..Q02-22, Q02-45..Q02-47):
/// requires closed eligibility (`L3`), matching polarity, current accepted Receipt,
/// and `level_rank >= target_rank` and `level_rank >= pack_floor_rank`.
pub fn obligation_is_satisfied_kernel(
  closure_code : Int,
  require_refute : Bool,
  has_current_accepted_receipt : Bool,
  level_rank : Int,
  target_rank : Int,
  pack_floor_rank : Int,
) -> Bool where {
  proof_require: valid_closure_code(closure_code) &&
    valid_level(level_rank) &&
    valid_level(target_rank) &&
    valid_level(pack_floor_rank),
  proof_ensure: res => (is_closed_code(closure_code) || !res) &&
    (!(!require_refute && closure_code == 8) || !res) &&
    (!(require_refute && closure_code != 8) || !res) &&
    (has_current_accepted_receipt || !res) &&
    (!(level_rank < target_rank || level_rank < pack_floor_rank) || !res),
} {
  let elig = closure_eligibility_rank(closure_code)
  if elig == 0 {
    false
  } else {
    let polarity_ok = if require_refute {
      closure_code == 8
    } else {
      closure_code == 7 || closure_code == 9 || closure_code == 10
    }
    polarity_ok &&
    has_current_accepted_receipt &&
    level_rank >= target_rank &&
    level_rank >= pack_floor_rank
  }
}

///|
/// L0 required observation pass predicate (Q02-24, Q02-25):
/// evaluated outside formal Tests 1-9; passes iff current evidence Receipt carries `passed`.
pub fn required_observation_passes_kernel(
  has_current_receipt : Bool,
  is_passed_word : Bool,
) -> Bool where {
  proof_ensure: res => res == (has_current_receipt && is_passed_word),
} {
  has_current_receipt && is_passed_word
}

///|
/// Domain pack evidence kind admissibility kernel (Q10-02, Q10-03, Q10-04):
/// - Every pack evidence kind MUST map to a registered core Backend (`backend_known`).
/// - A domain pack can NEVER add an L3 evidence kind (`declared_level_rank <= 2`).
/// - A pack evidence kind's level can NEVER exceed its mapped Backend cap.
pub fn pack_evidence_kind_admissible(
  declared_level_rank : Int,
  backend_known : Bool,
  backend_cap_rank : Int,
) -> Bool where {
  proof_require: valid_level(declared_level_rank) &&
    valid_level(backend_cap_rank),
  proof_ensure: res => res ==
    (backend_known &&
    valid_pack_evidence_level(declared_level_rank) &&
    declared_level_rank <= backend_cap_rank) &&
    (!(declared_level_rank == 3) || !res) &&
    (backend_known || !res) &&
    (!(declared_level_rank > backend_cap_rank) || !res),
} {
  backend_known &&
  declared_level_rank <= 2 &&
  declared_level_rank <= backend_cap_rank
}

///|
/// Domain pack Backend cap override admissibility kernel (Q10-04):
/// A pack may keep or lower a core Backend cap, NEVER raise it and NEVER
/// reference an unregistered core Backend.
pub fn pack_backend_cap_override_allowed(
  requested_cap_rank : Int,
  core_cap_rank : Int,
  backend_known : Bool,
) -> Bool where {
  proof_require: valid_level(requested_cap_rank) && valid_level(core_cap_rank),
  proof_ensure: res => res ==
    (backend_known && requested_cap_rank <= core_cap_rank) &&
    (!(requested_cap_rank > core_cap_rank) || !res) &&
    (backend_known || !res),
} {
  backend_known && requested_cap_rank <= core_cap_rank
}

///|
/// Effective Backend cap after applying a validated pack override (Q10-04):
/// strictly bounded above by `core_cap_rank` and equal to `min(requested, core)`.
pub fn pack_effective_backend_cap(
  requested_cap_rank : Int,
  core_cap_rank : Int,
) -> Int where {
  proof_require: valid_level(requested_cap_rank) && valid_level(core_cap_rank),
  proof_ensure: res => valid_level(res) &&
    res <= core_cap_rank &&
    is_min2(res, requested_cap_rank, core_cap_rank),
} {
  min_level_rank(requested_cap_rank, core_cap_rank)
}

///|
/// Domain pack gate floor admissibility kernel (Q10-05):
/// A pack gate's `lattice_floor` MUST NOT exceed its mapped Backend's effective cap,
/// and the Backend MUST be a registered core Backend.
pub fn pack_gate_floor_admissible(
  floor_rank : Int,
  effective_backend_cap_rank : Int,
  backend_known : Bool,
) -> Bool where {
  proof_require: valid_level(floor_rank) &&
    valid_level(effective_backend_cap_rank),
  proof_ensure: res => res ==
    (backend_known && floor_rank <= effective_backend_cap_rank) &&
    (!(floor_rank > effective_backend_cap_rank) || !res) &&
    (backend_known || !res),
} {
  backend_known && floor_rank <= effective_backend_cap_rank
}

///|
/// Extension field (`x-*`) registration admissibility kernel (Q10-08, Q10-09, Q10-10):
/// An `x-*` field is accepted iff defined in the core MARS grammar OR registered
/// by a loaded domain pack WITH both an explicit value type and checking effect.
/// Any unregistered `x-*` field is rejected fail-closed.
pub fn ext_field_admissible(
  in_core_grammar : Bool,
  in_loaded_pack : Bool,
  pack_has_type_and_effect : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (in_core_grammar || (in_loaded_pack && pack_has_type_and_effect)) &&
    (!(!in_core_grammar && !in_loaded_pack) || !res) &&
    (!(!in_core_grammar && in_loaded_pack && !pack_has_type_and_effect) || !res),
} {
  in_core_grammar || (in_loaded_pack && pack_has_type_and_effect)
}

///|
/// Core Silverfire module packaging & import boundary kernel (Q06-01, Q06-02, Q06-06, Q10-07):
/// Admits a core module iff it resides under Selune `libs/`, ships under Apache-2.0,
/// and has zero crypto, cardano, domain-pack, or Selune consumer imports.
pub fn core_module_imports_admissible(
  in_libs_dir : Bool,
  license_is_apache2 : Bool,
  has_crypto_import : Bool,
  has_cardano_import : Bool,
  has_domain_pack_import : Bool,
  has_consumer_import : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (in_libs_dir &&
    license_is_apache2 &&
    !has_crypto_import &&
    !has_cardano_import &&
    !has_domain_pack_import &&
    !has_consumer_import) &&
    (in_libs_dir || !res) &&
    (license_is_apache2 || !res) &&
    (!has_crypto_import || !res) &&
    (!has_cardano_import || !res) &&
    (!has_domain_pack_import || !res) &&
    (!has_consumer_import || !res),
} {
  in_libs_dir &&
  license_is_apache2 &&
  !has_crypto_import &&
  !has_cardano_import &&
  !has_domain_pack_import &&
  !has_consumer_import
}

///|
/// Single authoritative `MarsAudit.lean` repository cardinality kernel (Q06-07):
/// Admits iff the repository contains strictly one `MarsAudit.lean` file.
pub fn single_mars_audit_admissible(mars_audit_count : Int) -> Bool where {
  proof_require: nonneg_count(mars_audit_count),
  proof_ensure: res => res == (mars_audit_count == 1) &&
    (!(mars_audit_count == 0) || !res) &&
    (!(mars_audit_count > 1) || !res),
} {
  mars_audit_count == 1
}

///|
/// Frozen build Receipt admissibility kernel (Q14-12, Q14-13, Q14-14, Q14-15):
/// Admits a package build Receipt iff `--frozen` was enforced, lock state did not
/// mutate, zero network fetches occurred, toolchain digest and tree OID match,
/// process exit code is 0, and verdict is strictly `passed` (code 1).
pub fn frozen_build_receipt_admissible(
  has_frozen_flag : Bool,
  lock_unchanged : Bool,
  zero_network : Bool,
  toolchain_matches : Bool,
  tree_matches : Bool,
  exit_ok : Bool,
  verdict_code : Int,
) -> Bool where {
  proof_require: valid_evidence_verdict_code(verdict_code),
  proof_ensure: res => res ==
    (has_frozen_flag &&
    lock_unchanged &&
    zero_network &&
    toolchain_matches &&
    tree_matches &&
    exit_ok &&
    verdict_code == 1) &&
    (has_frozen_flag || !res) &&
    (lock_unchanged || !res) &&
    (zero_network || !res) &&
    (toolchain_matches || !res) &&
    (tree_matches || !res) &&
    (exit_ok || !res) &&
    (!(verdict_code != 1) || !res),
} {
  has_frozen_flag &&
  lock_unchanged &&
  zero_network &&
  toolchain_matches &&
  tree_matches &&
  exit_ok &&
  verdict_code == 1
}

///|
/// Release gate frozen-build aggregate kernel (Q14-12, Q14-13):
/// Rejects release if zero shipped packages, any package failed/rejected,
/// or any required shipped package lacks an admissible `--frozen` build Receipt.
pub fn release_frozen_builds_admissible(
  shipped_count : Int,
  accepted_count : Int,
  rejected_count : Int,
  missing_count : Int,
) -> Bool where {
  proof_require: nonneg_count(shipped_count) &&
    nonneg_count(accepted_count) &&
    nonneg_count(rejected_count) &&
    nonneg_count(missing_count),
  proof_ensure: res => res ==
    (shipped_count > 0 &&
    accepted_count == shipped_count &&
    rejected_count == 0 &&
    missing_count == 0) &&
    (!(shipped_count == 0) || !res) &&
    (!(rejected_count > 0) || !res) &&
    (!(missing_count > 0) || !res),
} {
  shipped_count > 0 &&
  accepted_count == shipped_count &&
  rejected_count == 0 &&
  missing_count == 0
}

///|
/// Freeze gate multicore package prerequisite kernel (Q14-14, Q14-15):
/// Requires valid passing `--frozen` build Receipts on the pinned MoonBit
/// toolchain and current tree for BOTH `silverfire_mt` AND `silverfire_mt_web`.
pub fn freeze_gate_mt_prereqs_admissible(
  mt_has_receipt : Bool,
  mt_receipt_admissible : Bool,
  mt_web_has_receipt : Bool,
  mt_web_receipt_admissible : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (mt_has_receipt &&
    mt_receipt_admissible &&
    mt_web_has_receipt &&
    mt_web_receipt_admissible) &&
    (mt_has_receipt || !res) &&
    (mt_receipt_admissible || !res) &&
    (mt_web_has_receipt || !res) &&
    (mt_web_receipt_admissible || !res),
} {
  mt_has_receipt &&
  mt_receipt_admissible &&
  mt_web_has_receipt &&
  mt_web_receipt_admissible
}

///|
/// Obligation ledger TrustCatalog import & inline-copy rejection kernel (Q14-19, Q14-20):
/// Admits a ledger iff it imports a versioned TrustCatalog by name and sha256
/// digest matching the resolved catalog bytes, AND defines zero inline TrustCatalog blocks.
pub fn trust_catalog_ledger_admissible(
  has_named_digest_import : Bool,
  resolved_versioned_catalog : Bool,
  digest_matches_imported : Bool,
  inline_trust_block_count : Int,
) -> Bool where {
  proof_require: nonneg_count(inline_trust_block_count),
  proof_ensure: res => res ==
    (has_named_digest_import &&
    resolved_versioned_catalog &&
    digest_matches_imported &&
    inline_trust_block_count == 0) &&
    (has_named_digest_import || !res) &&
    (resolved_versioned_catalog || !res) &&
    (digest_matches_imported || !res) &&
    (!(inline_trust_block_count > 0) || !res),
} {
  has_named_digest_import &&
  resolved_versioned_catalog &&
  digest_matches_imported &&
  inline_trust_block_count == 0
}

///|
/// Named-case-only covering proof credit kernel (Q14-22):
/// Grants credit for a row case ONLY when the case is declared on the row,
/// the proof is verified, the proof explicitly names that exact case,
/// and the case name is neither blank nor a wildcard.
pub fn case_proof_credit_allowed(
  case_declared_on_row : Bool,
  proof_verified : Bool,
  proof_explicitly_names_case : Bool,
  is_wildcard_or_blank : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (case_declared_on_row &&
    proof_verified &&
    proof_explicitly_names_case &&
    !is_wildcard_or_blank) &&
    (case_declared_on_row || !res) &&
    (proof_verified || !res) &&
    (proof_explicitly_names_case || !res) &&
    (!is_wildcard_or_blank || !res),
} {
  case_declared_on_row &&
  proof_verified &&
  proof_explicitly_names_case &&
  !is_wildcard_or_blank
}

///|
/// Per-row-case coverage completeness kernel (Q14-21, Q14-22):
/// Marks a multi-case row complete iff every declared case is covered
/// (`covered_cases == total_cases > 0`) with zero unauthorized credit violations.
pub fn row_case_coverage_complete(
  total_cases : Int,
  covered_cases : Int,
  unauthorized_credits : Int,
) -> Bool where {
  proof_require: nonneg_count(total_cases) &&
    nonneg_count(covered_cases) &&
    nonneg_count(unauthorized_credits) &&
    covered_cases <= total_cases,
  proof_ensure: res => res ==
    (total_cases > 0 &&
    covered_cases == total_cases &&
    unauthorized_credits == 0) &&
    (!(total_cases == 0) || !res) &&
    (!(covered_cases < total_cases) || !res) &&
    (!(unauthorized_credits > 0) || !res),
} {
  total_cases > 0 &&
  covered_cases == total_cases &&
  unauthorized_credits == 0
}

///|
/// `moon prove` Bool-lowering defect verdict classifier kernel (Q14-28):
/// Strictly maps any Bool-lowering type error OR empty prover exit without goals
/// to verdict code 9 (`tool-error`), NEVER `proved` (0), `passed` (1), or `unknown` (6).
pub fn classify_bool_lowering_verdict_code(
  is_bool_lowering_error : Bool,
  empty_exit_without_goals : Bool,
  fallback_verdict_code : Int,
) -> Int where {
  proof_require: valid_evidence_verdict_code(fallback_verdict_code),
  proof_ensure: res => valid_evidence_verdict_code(res) &&
    (!is_bool_lowering_error || res == 9) &&
    (!empty_exit_without_goals || res == 9) &&
    (!(!is_bool_lowering_error && !empty_exit_without_goals) ||
      res == fallback_verdict_code) &&
    (!(is_bool_lowering_error || empty_exit_without_goals) ||
      (!is_positive_verdict_code(res) && res != 6)),
} {
  if is_bool_lowering_error || empty_exit_without_goals {
    9
  } else {
    fallback_verdict_code
  }
}

///|
/// `moon prove` Bool-lowering containment audit kernel (Q14-28, Q14-29):
/// Accepts a containment fixture run on a Bool-lowering defect ONLY when the
/// goal actually executed AND the runner emitted exact verdict `tool-error` (9),
/// rejecting `proved` (0), `passed` (1), `unknown` (6), or silent goal skips.
pub fn bool_lowering_containment_admissible(
  is_bool_lowering_error : Bool,
  goal_executed : Bool,
  reported_verdict_code : Int,
) -> Bool where {
  proof_require: valid_evidence_verdict_code(reported_verdict_code),
  proof_ensure: res => (!is_bool_lowering_error ||
    res == (goal_executed && reported_verdict_code == 9)) &&
    (!(is_bool_lowering_error && !goal_executed) || !res) &&
    (!(is_bool_lowering_error && is_positive_verdict_code(reported_verdict_code)) ||
      !res) &&
    (!(is_bool_lowering_error && reported_verdict_code == 6) || !res),
} {
  if is_bool_lowering_error {
    goal_executed && reported_verdict_code == 9
  } else {
    goal_executed
  }
}

///|
/// MoonBit FFI declaration foreign-contract binding kernel (`Q12-01`):
/// Admits an FFI declaration iff it carries a named foreign contract reference,
/// the contract exists in the declared registry, the bound Jasmin symbol matches,
/// all five contract fields (ABI, representation, alias, memory, result) are
/// non-empty, and the canonical contract digest is valid.
pub fn ffi_boundary_decl_admissible(
  has_named_contract : Bool,
  contract_exists_in_registry : Bool,
  symbol_matches : Bool,
  contract_fields_nonempty : Bool,
  contract_digest_valid : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (has_named_contract &&
    contract_exists_in_registry &&
    symbol_matches &&
    contract_fields_nonempty &&
    contract_digest_valid) &&
    (has_named_contract || !res) &&
    (contract_exists_in_registry || !res) &&
    (symbol_matches || !res) &&
    (contract_fields_nonempty || !res) &&
    (contract_digest_valid || !res),
} {
  has_named_contract &&
  contract_exists_in_registry &&
  symbol_matches &&
  contract_fields_nonempty &&
  contract_digest_valid
}

///|
/// Foreign contract 5-field compatibility kernel (`Q12-03`):
/// Accepts compatibility iff ALL FIVE contract dimensions match the linked
/// symbol: ABI calling convention, representation layout, pointer-alias
/// discipline, memory read/write footprint, and result/postcondition contract.
/// Any single mismatch strictly returns `false`.
pub fn ffi_contract_fields_match(
  abi_matches : Bool,
  representation_matches : Bool,
  alias_matches : Bool,
  memory_matches : Bool,
  result_matches : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (abi_matches &&
    representation_matches &&
    alias_matches &&
    memory_matches &&
    result_matches) &&
    (abi_matches || !res) &&
    (representation_matches || !res) &&
    (alias_matches || !res) &&
    (memory_matches || !res) &&
    (result_matches || !res),
} {
  abi_matches &&
  representation_matches &&
  alias_matches &&
  memory_matches &&
  result_matches
}

///|
/// Same-tree EasyCrypt foreign-contract discharge kernel (`Q12-02`, `Q12-03`):
/// Admits discharge ONLY when:
/// 1. Receipt envelope, `receipt_sha256`, and `contract_digest` are verified,
/// 2. Backend is strictly `Backend::EasyCrypt`,
/// 3. Evidence verdict is strictly `proved` (code 0),
/// 4. Repository tree OID exactly matches the independent gate context,
/// 5. Working tree is strictly clean (`dirty_count == 0`),
/// 6. Pinned `ToolchainDigest` and x86-64 `jasminc 2026.09.1` binary sha256 match,
/// 7. ALL FIVE contract fields (ABI, representation, alias, memory, result) match.
/// Any failure strictly returns `false` so `FFIBoundary` stays provisional.
pub fn foreign_contract_discharge_admissible(
  envelope_and_digest_ok : Bool,
  backend_is_easycrypt : Bool,
  verdict_code : Int,
  same_tree_oid : Bool,
  dirty_count : Int,
  toolchain_and_jasmin_pin_ok : Bool,
  abi_matches : Bool,
  representation_matches : Bool,
  alias_matches : Bool,
  memory_matches : Bool,
  result_matches : Bool,
) -> Bool where {
  proof_require: valid_evidence_verdict_code(verdict_code) &&
    nonneg_count(dirty_count),
  proof_ensure: res => res ==
    (envelope_and_digest_ok &&
    backend_is_easycrypt &&
    verdict_code == 0 &&
    same_tree_oid &&
    dirty_count == 0 &&
    toolchain_and_jasmin_pin_ok &&
    abi_matches &&
    representation_matches &&
    alias_matches &&
    memory_matches &&
    result_matches) &&
    (envelope_and_digest_ok || !res) &&
    (backend_is_easycrypt || !res) &&
    (!(verdict_code != 0) || !res) &&
    (same_tree_oid || !res) &&
    (!(dirty_count > 0) || !res) &&
    (toolchain_and_jasmin_pin_ok || !res) &&
    (abi_matches || !res) &&
    (representation_matches || !res) &&
    (alias_matches || !res) &&
    (memory_matches || !res) &&
    (result_matches || !res),
} {
  let fields_ok = ffi_contract_fields_match(
    abi_matches, representation_matches, alias_matches, memory_matches, result_matches,
  )
  envelope_and_digest_ok &&
  backend_is_easycrypt &&
  verdict_code == 0 &&
  same_tree_oid &&
  dirty_count == 0 &&
  toolchain_and_jasmin_pin_ok &&
  fields_ok
}

///|
/// Foreign contract post-discharge status transition kernel (`Q12-02`, `Q12-03`):
/// Transitions to `1` (`discharged-l2`) iff `discharge_admissible` is true;
/// otherwise strictly retains `0` (`provisional-given`).
pub fn foreign_contract_next_status_code(
  discharge_admissible : Bool,
) -> Int where {
  proof_ensure: res => valid_foreign_status_code(res) &&
    (!discharge_admissible || res == 1) &&
    (discharge_admissible || res == 0),
} {
  if discharge_admissible {
    1
  } else {
    0
  }
}

///|
/// Foreign contract resulting EvidenceLevel rank kernel (`Q12-02`, `Q12-03`):
/// Caps discharged EasyCrypt foreign contracts strictly at `L2` (`2`, never `L3`),
/// and holds undischarged/rejected contracts at provisional `L0` (`0`).
pub fn foreign_contract_discharged_level_rank(
  discharge_admissible : Bool,
) -> Int where {
  proof_ensure: res => valid_level(res) &&
    res <= 2 &&
    (!discharge_admissible || res == 2) &&
    (discharge_admissible || res == 0),
} {
  if discharge_admissible {
    backend_cap_rank(3, false, false, false, false, false)
  } else {
    0
  }
}

///|
/// Foreign-contract discharge identity and Q02 bridge kernel (`Q12-02`, `Q02-36`, `W2-04`):
/// Admits L2 discharge and Q02 row promotion ONLY when:
/// 1. Base discharge succeeded (`base_discharged`),
/// 2. Verified receipt claimed level is strictly `L2` (`claimed_level_rank == 2`;
///    rejects `L0`, `L1`, and `L3` — never awards `L2` on lower-level input),
/// 3. Verified receipt tree OID independently matches the caller's current tree (`same_tree_oid`),
/// 4. Verified receipt source digest independently matches the caller's current source digest (`same_source_digest`),
/// 5. Verified receipt proof declaration / theorem name matches the expected theorem (`same_theorem`),
/// 6. Verified proof file, receipt digest, and toolchain digest are valid (`metadata_present`).
pub fn foreign_contract_identity_admissible(
  base_discharged : Bool,
  claimed_level_rank : Int,
  same_tree_oid : Bool,
  same_source_digest : Bool,
  same_theorem : Bool,
  metadata_present : Bool,
) -> Bool where {
  proof_require: valid_level(claimed_level_rank),
  proof_ensure: res => res ==
    (base_discharged &&
    claimed_level_rank == 2 &&
    same_tree_oid &&
    same_source_digest &&
    same_theorem &&
    metadata_present) &&
    (base_discharged || !res) &&
    (!(claimed_level_rank != 2) || !res) &&
    (same_tree_oid || !res) &&
    (same_source_digest || !res) &&
    (same_theorem || !res) &&
    (metadata_present || !res),
} {
  base_discharged &&
  claimed_level_rank == 2 &&
  same_tree_oid &&
  same_source_digest &&
  same_theorem &&
  metadata_present
}

///|
/// FFI source / MARS binding report admissibility kernel (`Q12-01`, `W2-05`):
/// Rejects zero declarations or zero bindings fail-closed; never passes on empty input.
pub fn ffi_source_report_admissible(
  decl_count : Int,
  bound_count : Int,
  rejected_count : Int,
) -> Bool where {
  proof_require: nonneg_count(decl_count) &&
    nonneg_count(bound_count) &&
    nonneg_count(rejected_count),
  proof_ensure: res => res ==
    (decl_count > 0 && bound_count > 0 && rejected_count == 0) &&
    (!(decl_count == 0) || !res) &&
    (!(bound_count == 0) || !res) &&
    (!(rejected_count > 0) || !res),
} {
  decl_count > 0 && bound_count > 0 && rejected_count == 0
}

///|
/// Linked symbol & artifact binding kernel for foreign-contract discharge (`Q12-01`..`Q12-03`, `W2-05`):
/// Requires BOTH an inspected MoonBit `extern` declaration AND an inspected linked
/// `.jazz`/C artifact matching symbol identity, calling ABI, parameter/representation layout,
/// memory footprint, and return contract. Manifest + receipt alone is never sufficient.
pub fn foreign_linked_symbol_binding_admissible(
  has_linked_decl : Bool,
  has_linked_artifact : Bool,
  symbol_matches : Bool,
  abi_matches : Bool,
  param_layout_matches : Bool,
  memory_matches : Bool,
  return_matches : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (has_linked_decl &&
    has_linked_artifact &&
    symbol_matches &&
    abi_matches &&
    param_layout_matches &&
    memory_matches &&
    return_matches) &&
    (has_linked_decl || !res) &&
    (has_linked_artifact || !res) &&
    (symbol_matches || !res) &&
    (abi_matches || !res) &&
    (param_layout_matches || !res) &&
    (memory_matches || !res) &&
    (return_matches || !res),
} {
  has_linked_decl &&
  has_linked_artifact &&
  symbol_matches &&
  abi_matches &&
  param_layout_matches &&
  memory_matches &&
  return_matches
}

///|
/// Strict frozen-build receipt admissibility kernel (`Q14-12`, `Q14-13`, `W2-10`):
/// Requires ACTUAL `moon build` subcommand (never `check` or `test`), pinned
/// `moon` executable SHA-256, `--frozen`, unchanged lock digests, zero network
/// fetches, matching toolchain digest, matching repo tree OID, exit code 0,
/// verdict `passed` (code 1), and non-conflicting canonical `(dir, module)` identity.
pub fn frozen_build_strict_admissible(
  is_build_subcmd : Bool,
  moon_binary_pinned : Bool,
  identity_consistent : Bool,
  has_frozen_arg : Bool,
  lock_unchanged : Bool,
  zero_network : Bool,
  toolchain_matches : Bool,
  tree_matches : Bool,
  exit_ok : Bool,
  verdict_code : Int,
) -> Bool where {
  proof_require: valid_evidence_verdict_code(verdict_code),
  proof_ensure: res => res ==
    (is_build_subcmd &&
    moon_binary_pinned &&
    identity_consistent &&
    has_frozen_arg &&
    lock_unchanged &&
    zero_network &&
    toolchain_matches &&
    tree_matches &&
    exit_ok &&
    verdict_code == 1) &&
    (is_build_subcmd || !res) &&
    (moon_binary_pinned || !res) &&
    (identity_consistent || !res) &&
    (has_frozen_arg || !res) &&
    (lock_unchanged || !res) &&
    (zero_network || !res) &&
    (toolchain_matches || !res) &&
    (tree_matches || !res) &&
    (exit_ok || !res) &&
    (!(verdict_code != 1) || !res),
} {
  is_build_subcmd &&
  moon_binary_pinned &&
  identity_consistent &&
  has_frozen_arg &&
  lock_unchanged &&
  zero_network &&
  toolchain_matches &&
  tree_matches &&
  exit_ok &&
  verdict_code == 1
}

///|
/// Freeze-gate MT distinct canonical binding kernel (`Q14-14`, `Q14-15`, `W2-10`):
/// Requires TWO distinct receipts canonically bound to `(libs/silverfire_mt,
/// hoskinson/silverfire_mt)` and `(libs/silverfire_mt_web,
/// hoskinson/silverfire_mt_web)` with zero conflicting identities.
pub fn freeze_gate_mt_distinct_admissible(
  mt_canonical_bound : Bool,
  mt_ok : Bool,
  web_canonical_bound : Bool,
  web_ok : Bool,
  distinct_receipts : Bool,
  no_identity_conflict : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (mt_canonical_bound &&
    mt_ok &&
    web_canonical_bound &&
    web_ok &&
    distinct_receipts &&
    no_identity_conflict) &&
    (mt_canonical_bound || !res) &&
    (mt_ok || !res) &&
    (web_canonical_bound || !res) &&
    (web_ok || !res) &&
    (distinct_receipts || !res) &&
    (no_identity_conflict || !res),
} {
  mt_canonical_bound &&
  mt_ok &&
  web_canonical_bound &&
  web_ok &&
  distinct_receipts &&
  no_identity_conflict
}

///|
/// Exact per-case covering proof binding kernel (`Q14-21`, `Q14-22`, `W2-11`):
/// Credits a case on row `R` ONLY when verified evidence is bound to the exact
/// `(row_id, proof_target, explicit_named_case)` tuple with no wildcard and no
/// cross-proof or cross-row name borrowing.
pub fn case_proof_binding_admissible(
  row_matches : Bool,
  proof_target_matches : Bool,
  case_explicitly_named : Bool,
  evidence_verified : Bool,
  not_wildcard : Bool,
) -> Bool where {
  proof_ensure: res => res ==
    (row_matches &&
    proof_target_matches &&
    case_explicitly_named &&
    evidence_verified &&
    not_wildcard) &&
    (row_matches || !res) &&
    (proof_target_matches || !res) &&
    (case_explicitly_named || !res) &&
    (evidence_verified || !res) &&
    (not_wildcard || !res),
} {
  row_matches &&
  proof_target_matches &&
  case_explicitly_named &&
  evidence_verified &&
  not_wildcard
}

///|
/// Default TrustCatalog enforcement policy kernel (`Q14-19`, `Q14-20`, `W2-12`):
/// Silverfire obligation ledgers ALWAYS enforce versioned TrustCatalog import,
/// sha256 digest verification, and inline-copy rejection by default (and cannot
/// be opted out via `--legacy-trust-catalog`). Legacy non-Silverfire ledgers
/// enforce TrustCatalog checks when `explicit_strict` is set and `legacy_opt_out`
/// is false.
pub fn trust_catalog_enforcement_required(
  is_silverfire_ledger : Bool,
  explicit_strict : Bool,
  legacy_opt_out : Bool,
) -> Bool where {
  proof_ensure: res => (!is_silverfire_ledger || res) &&
    res == (is_silverfire_ledger || (explicit_strict && !legacy_opt_out)),
} {
  is_silverfire_ledger || (explicit_strict && !legacy_opt_out)
}
