///|
/// Pure `moon prove`-verified Q11 Contract Model, Propositional Witness,
/// E4/E5 Release Path Linker, Contract Digest Gate, Module Isolation, CI Suite,
/// and SoundnessRecord Release Gate kernels (`hoskinson/agentic_mars/src/checker/proofs`).
///
/// Imported and called directly by production `libs/mars/src/checker/q11_contract_model.mbt`
/// where every return value directly governs the accept/reject/verdict decision
/// (WD-SF-007, WD-SF-008, WD-SF-009).

///|
/// Q11-01..Q11-04: Decide whether a MARS item requires a non-vacuity witness Receipt.
/// - `0` (assumed program-value proposition): REQUIRED (`true`)
/// - `1` (foreign contract): REQUIRED (`true`)
/// - `2` (proof_axiomatized item): REQUIRED (`true`)
/// - `3` (trust-catalog flag row): EXEMPT (`false`) unless `states_program_value_prop`
/// - `4` (hardness/hardware TrustAssumption): EXEMPT (`false`) unless `states_program_value_prop`
/// - Misclassified program-value propositions (`states_program_value_prop == true`)
///   and out-of-range item codes fail closed (`true`).
pub fn q11_witness_required_for_item(
  item_kind_code : Int,
  states_program_value_prop : Bool,
) -> Bool where {
  proof_ensure: res => (!(item_kind_code == 0 ||
      item_kind_code == 1 ||
      item_kind_code == 2) ||
      res) &&
    (!states_program_value_prop || res) &&
    (q11_valid_witness_item_kind(item_kind_code) || res) &&
    (!(q11_item_kind_exempt_from_witness(item_kind_code) &&
      !states_program_value_prop) ||
      !res),
} {
  if states_program_value_prop {
    true
  } else if item_kind_code == 3 || item_kind_code == 4 {
    false
  } else {
    true
  }
}

///|
/// Q11-05: Witness Receipt provenance validation (`prototype-runtime`=0, `formal-inhabitation`=1).
pub fn q11_witness_provenance_valid(provenance_code : Int) -> Bool where {
  proof_ensure: res => res == q11_valid_witness_provenance(provenance_code) &&
    (!(provenance_code < 0 || provenance_code > 1) || !res),
} {
  provenance_code == 0 || provenance_code == 1
}

///|
/// Q11-01..Q11-05: Propositional witness admission kernel.
/// - Rejects out-of-range item kinds fail-closed.
/// - Exempts valid non-program-value flag/hardness/hardware rows when no witness
///   is attached; if a witness IS attached, still enforces receipt & provenance validity.
/// - Requires decoded, passing, valid-provenance, non-zero-tree, matching-target
///   witness Receipt for assumed program-value propositions, foreign contracts,
///   proof_axiomatized items, and misclassified program-value rows.
pub fn q11_witness_item_admissible(
  item_kind_code : Int,
  states_program_value_prop : Bool,
  has_witness : Bool,
  receipt_decoded_ok : Bool,
  verdict_passing : Bool,
  provenance_code : Int,
  tree_valid : Bool,
  subject_matches : Bool,
  has_concrete_value : Bool,
  witness_kind_matches : Bool,
  proposition_satisfied : Bool,
) -> Bool where {
  proof_ensure: res => (q11_valid_witness_item_kind(item_kind_code) || !res) &&
    (!((item_kind_code == 0 ||
      item_kind_code == 1 ||
      item_kind_code == 2 ||
      states_program_value_prop) &&
      !has_witness) ||
      !res) &&
    (!(has_witness && !q11_valid_witness_provenance(provenance_code)) || !res) &&
    (!(has_witness &&
      (!receipt_decoded_ok ||
      !verdict_passing ||
      !tree_valid ||
      !subject_matches ||
      !has_concrete_value ||
      !witness_kind_matches ||
      !proposition_satisfied)) ||
      !res) &&
    (!(q11_item_kind_exempt_from_witness(item_kind_code) &&
      !states_program_value_prop &&
      !has_witness) ||
      res),
} {
  if !(0 <= item_kind_code && item_kind_code <= 4) {
    false
  } else {
    let required = q11_witness_required_for_item(
      item_kind_code, states_program_value_prop,
    )
    if !has_witness {
      !required
    } else {
      receipt_decoded_ok &&
      verdict_passing &&
      q11_witness_provenance_valid(provenance_code) &&
      tree_valid &&
      subject_matches &&
      has_concrete_value &&
      witness_kind_matches &&
      proposition_satisfied
    }
  }
}

///|
/// Q11-01: Effective EvidenceLevel rank of an assumed program-value proposition.
/// A witness Receipt NEVER raises an assumption above `L0` (`rank == 0`).
pub fn q11_assumed_prop_effective_level_rank(
  _witness_accepted : Bool,
) -> Int where {
  proof_ensure: res => valid_level(res) && res == 0,
} {
  0
}

///|
/// Q11-06: Joint witness requirement for `GIVEN` premises of a row.
/// - Rows with zero `GIVEN` premises pass trivially without a joint witness.
/// - Rows with `given_count > 0` require ONE joint witness Receipt covering ALL
///   declared `GIVEN` premises simultaneously (separate per-premise witnesses alone
///   never satisfy `has_joint_witness && joint_covers_all_given`).
pub fn q11_joint_given_witness_admissible(
  given_count : Int,
  has_joint_witness : Bool,
  joint_covers_all_given : Bool,
  receipt_decoded_ok : Bool,
  verdict_passing : Bool,
  provenance_code : Int,
  tree_valid : Bool,
  subject_matches : Bool,
  joint_assignment_consistent : Bool,
) -> Bool where {
  proof_require: nonneg_count(given_count),
  proof_ensure: res => (!(given_count == 0) || res) &&
    (!(given_count > 0 && !has_joint_witness) || !res) &&
    (!(given_count > 0 && !joint_covers_all_given) || !res) &&
    (!(given_count > 0 && !joint_assignment_consistent) || !res) &&
    (!(given_count > 0 && !q11_valid_witness_provenance(provenance_code)) ||
      !res) &&
    res ==
    (given_count == 0 ||
    (has_joint_witness &&
    joint_covers_all_given &&
    receipt_decoded_ok &&
    verdict_passing &&
    (provenance_code == 0 || provenance_code == 1) &&
    tree_valid &&
    subject_matches &&
    joint_assignment_consistent)),
} {
  if given_count == 0 {
    true
  } else {
    has_joint_witness &&
    joint_covers_all_given &&
    receipt_decoded_ok &&
    verdict_passing &&
    q11_witness_provenance_valid(provenance_code) &&
    tree_valid &&
    subject_matches &&
    joint_assignment_consistent
  }
}

///|
/// Q11-09, Q11-10, Q11-11 (E5), Q11-12 (E4), Q11-17, Q11-18 (E5), Q11-25,
/// Q11-26..Q11-28: Total E4/E5 release path linker verdict precedence kernel.
/// Returns 10-word EvidenceVerdict code:
/// - `2` (`failed`) when:
///   (a) invalid input (e.g., refuted GIVEN premise, missing target, cycle), OR
///   (b) contract-digest gate failed (`!contract_digest_ok`, Q11-17/Q11-18), OR
///   (c) open Backend soundness fault blocks release (`!soundness_gate_ok`, Q11-25), OR
///   (d) 0-hop target or active plain USES / GIVEN / selected USES ANY path reaches
///       a failed row (`target_or_active_failed`, Q11-09, Q11-26), OR
///   (e) every member of an undischarged USES ANY group reaches a failed row
///       (`any_undischarged_group_all_failed`, Q11-10).
/// - `6` (`unknown`) when NO failed rule applies AND:
///   (a) a release path reaches an unsatisfied release obligation (Q11-11, E5), OR
///   (b) a GIVEN premise is neither satisfied nor an authorized listed named
///       assumption (Q11-12, E4, Q11-27).
/// - `1` (`passed`) otherwise (including when every GIVEN premise is satisfied or
///   an authorized listed named assumption and all release obligations pass, Q11-28).
pub fn q11_release_verdict_code(
  invalid_input : Bool,
  target_or_active_failed : Bool,
  any_undischarged_group_all_failed : Bool,
  has_unsatisfied_release_obligation : Bool,
  has_unsatisfied_unlisted_given : Bool,
  contract_digest_ok : Bool,
  soundness_gate_ok : Bool,
) -> Int where {
  proof_ensure: res => q11_valid_release_verdict_code(res) &&
    (!(invalid_input ||
      !contract_digest_ok ||
      !soundness_gate_ok ||
      target_or_active_failed ||
      any_undischarged_group_all_failed) ||
      res == 2) &&
    (!(!invalid_input &&
      contract_digest_ok &&
      soundness_gate_ok &&
      !target_or_active_failed &&
      !any_undischarged_group_all_failed &&
      (has_unsatisfied_release_obligation || has_unsatisfied_unlisted_given)) ||
      res == 6) &&
    (!(!invalid_input &&
      contract_digest_ok &&
      soundness_gate_ok &&
      !target_or_active_failed &&
      !any_undischarged_group_all_failed &&
      !has_unsatisfied_release_obligation &&
      !has_unsatisfied_unlisted_given) ||
      res == 1),
} {
  if invalid_input ||
    !contract_digest_ok ||
    !soundness_gate_ok ||
    target_or_active_failed ||
    any_undischarged_group_all_failed {
    2
  } else if has_unsatisfied_release_obligation ||
    has_unsatisfied_unlisted_given {
    6
  } else {
    1
  }
}

///|
/// Q11-15: Weakest EvidenceLevel along a release path (`min(acc_rank, node_rank)`).
pub fn q11_path_weakest_level_rank(
  acc_rank : Int,
  node_rank : Int,
) -> Int where {
  proof_require: valid_level(acc_rank) && valid_level(node_rank),
  proof_ensure: res => valid_level(res) && is_min2(res, acc_rank, node_rank),
} {
  if acc_rank <= node_rank {
    acc_rank
  } else {
    node_rank
  }
}

///|
/// Q11-16: Preserve caller EvidenceLevel across a discharged foreign contract.
/// Never lowers `caller_base_rank` (e.g., an `L3` caller invoking a discharged
/// `L2` foreign contract retains `L3`, while `q11_path_weakest_level_rank`
/// exposes `L2` on the link Receipt path).
pub fn q11_caller_level_across_foreign_contract(
  caller_base_rank : Int,
  foreign_discharged : Bool,
  foreign_level_rank : Int,
) -> Int where {
  proof_require: valid_level(caller_base_rank) &&
    valid_level(foreign_level_rank),
  proof_ensure: res => valid_level(res) &&
    (!foreign_discharged || res == caller_base_rank) &&
    res == caller_base_rank,
} {
  if foreign_discharged {
    caller_base_rank
  } else {
    caller_base_rank
  }
}

///|
/// Q11-17 & Q11-18: Contract-digest proof gate kernel.
/// Requires a non-empty expected contract digest list (`expected_count > 0`),
/// all valid hex digests, zero mismatched digests, and zero missing symbols.
pub fn q11_contract_digest_gate_admissible(
  expected_count : Int,
  all_expected_valid_hex : Bool,
  mismatch_count : Int,
  missing_symbol_count : Int,
  unexpected_contract_count : Int,
) -> Bool where {
  proof_require: nonneg_count(expected_count) &&
    nonneg_count(mismatch_count) &&
    nonneg_count(missing_symbol_count) &&
    nonneg_count(unexpected_contract_count),
  proof_ensure: res => (!(expected_count == 0) || !res) &&
    (all_expected_valid_hex || !res) &&
    (!(mismatch_count > 0) || !res) &&
    (!(missing_symbol_count > 0) || !res) &&
    (!(unexpected_contract_count > 0) || !res) &&
    res ==
    (expected_count > 0 &&
    all_expected_valid_hex &&
    mismatch_count == 0 &&
    missing_symbol_count == 0 &&
    unexpected_contract_count == 0),
} {
  expected_count > 0 &&
  all_expected_valid_hex &&
  mismatch_count == 0 &&
  missing_symbol_count == 0 &&
  unexpected_contract_count == 0
}

///|
/// Q11-23: Statement-module proof-import prohibition kernel.
/// A statement module importing ANY proof module is strictly rejected;
/// a proof module importing statement modules is permitted.
pub fn q11_statement_module_imports_admissible(
  is_statement_module : Bool,
  imported_proof_module_count : Int,
) -> Bool where {
  proof_require: nonneg_count(imported_proof_module_count),
  proof_ensure: res => (!(is_statement_module &&
      imported_proof_module_count > 0) ||
      !res) &&
    (!(!is_statement_module) || res) &&
    res == (!is_statement_module || imported_proof_module_count == 0),
} {
  !is_statement_module || imported_proof_module_count == 0
}

///|
/// Q11-19 & Q11-22: CI planted-fault matrix and `expected.tsv` guard coverage kernel.
/// Fails whenever the matrix is empty, any planted fault lacks a matching guard in
/// `expected.tsv` (`unguarded_count > 0`), or any planted fault escapes undetected
/// (`escaped_fault_count > 0`).
pub fn q11_ci_planted_fault_matrix_admissible(
  fault_count : Int,
  unguarded_count : Int,
  escaped_fault_count : Int,
) -> Bool where {
  proof_require: nonneg_count(fault_count) &&
    nonneg_count(unguarded_count) &&
    nonneg_count(escaped_fault_count),
  proof_ensure: res => (!(fault_count == 0) || !res) &&
    (!(unguarded_count > 0) || !res) &&
    (!(escaped_fault_count > 0) || !res) &&
    res ==
    (fault_count > 0 && unguarded_count == 0 && escaped_fault_count == 0),
} {
  fault_count > 0 && unguarded_count == 0 && escaped_fault_count == 0
}

///|
/// Q11-20: CI forged-and-honest verifier suite kernel.
/// Passes iff at least one honest and one forged fixture ran, every honest
/// fixture was accepted, and every forged fixture was rejected.
pub fn q11_ci_forged_honest_admissible(
  honest_count : Int,
  forged_count : Int,
  honest_rejected_count : Int,
  forged_accepted_count : Int,
) -> Bool where {
  proof_require: nonneg_count(honest_count) &&
    nonneg_count(forged_count) &&
    nonneg_count(honest_rejected_count) &&
    nonneg_count(forged_accepted_count),
  proof_ensure: res => (!(honest_count == 0) || !res) &&
    (!(forged_count == 0) || !res) &&
    (!(honest_rejected_count > 0) || !res) &&
    (!(forged_accepted_count > 0) || !res) &&
    res ==
    (honest_count > 0 &&
    forged_count > 0 &&
    honest_rejected_count == 0 &&
    forged_accepted_count == 0),
} {
  honest_count > 0 &&
  forged_count > 0 &&
  honest_rejected_count == 0 &&
  forged_accepted_count == 0
}

///|
/// Q11-21: CI cached-against-fresh oracle comparator kernel.
/// Passes iff at least one obligation was compared and cached vs fresh verdicts
/// match identically across every obligation (`divergence_count == 0`).
pub fn q11_ci_cached_vs_fresh_admissible(
  obligation_count : Int,
  divergence_count : Int,
) -> Bool where {
  proof_require: nonneg_count(obligation_count) &&
    nonneg_count(divergence_count),
  proof_ensure: res => (!(obligation_count == 0) || !res) &&
    (!(divergence_count > 0) || !res) &&
    res == (obligation_count > 0 && divergence_count == 0),
} {
  obligation_count > 0 && divergence_count == 0
}

///|
/// Q11-25: Release Gate open Backend soundness-fault blocker kernel (MARS side).
pub fn q11_release_soundness_gate_admissible(
  ledger_valid : Bool,
  open_used_backend_fault_count : Int,
) -> Bool where {
  proof_require: nonneg_count(open_used_backend_fault_count),
  proof_ensure: res => (ledger_valid || !res) &&
    (!(open_used_backend_fault_count > 0) || !res) &&
    res == (ledger_valid && open_used_backend_fault_count == 0),
} {
  ledger_valid && open_used_backend_fault_count == 0
}
