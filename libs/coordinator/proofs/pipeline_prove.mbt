///|
/// Formally verified pure-integer Silverfire Q13 six-stage pipeline controller kernels
/// for `hoskinson/selune_coordinator` (`proofs/pipeline_prove.mbt`).
///
/// Discharged via `moon prove --deny-warn` under BOTH:
///   1. Default mathematical-Int prelude, AND
///   2. 32-bit signed machine-Int prelude (`prelude_proof_machine_int`).
///
/// Zero external imports, zero `proof_axiomatized` assumptions.
/// Directly imported and called by production code in `libs/coordinator/q13_pipeline.mbt`
/// so every kernel return value directly governs production control flow (WD-SF-007, WD-SF-008).
///
/// Stage encoding (`0..8`):
///   0 = RunOpen
///   1 = Stage1 (Prototype, L0)
///   2 = Stage2 (Specify, L1/L3 models)
///   3 = Stage3 (Implement in cells)
///   4 = Stage4a (Hill-climb correctness, no speed comparison)
///   5 = Stage4b (Hill-climb performance, ABBA)
///   6 = Stage5 (Lower to verified Jasmin, L2)
///   7 = Stage6 (Rewrite in Jasmin, L2 equiv + L0 speed)
///   8 = Complete
///
/// Stop-trigger encoding (`0..5`):
///   0 = None
///   1 = SoundnessBlock (precedence 1, highest)
///   2 = Done           (precedence 2, Stage 4a only)
///   3 = TargetMet      (precedence 3, Stage 4b & Stage 6 only)
///   4 = Budget         (precedence 4)
///   5 = Plateau        (precedence 5, lowest)

///|
/// Q13-01: Six-stage execution order strictly advances by exactly +1 step
/// (`0->1->2->3->4->5->6->7->8`) with no skipped or reordered stages.
pub fn q13_stage_order_valid(
  current_stage : Int32,
  next_stage : Int32,
) -> Bool where {
  proof_require: 0 <= current_stage &&
  current_stage <= 8 &&
  0 <= next_stage &&
  next_stage <= 8,
  proof_ensure: res => {
    (if current_stage == 8 { !res } else { true }) &&
    (if next_stage != current_stage + 1 { !res } else { true }) &&
    res == (current_stage < 8 && next_stage == current_stage + 1)
  },
} {
  current_stage < 8 && next_stage == current_stage + 1
}

///|
/// Q13-02, Q13-03, Q13-04, Q13-05, Q13-06: Stage gate Receipt issuance requires
/// master coordinator role, matching replay (same tree + ToolchainDigest),
/// APPROVED audit line, valid parent receipt link, and complete evidence binding.
pub fn q13_gate_receipt_issuable(
  is_master_coordinator : Bool,
  replay_matched : Bool,
  audit_approved : Bool,
  has_valid_parent : Bool,
  all_evidence_bound : Bool,
) -> Bool where {
  proof_ensure: res => {
    (if !is_master_coordinator { !res } else { true }) &&
    (if !replay_matched { !res } else { true }) &&
    (if !audit_approved { !res } else { true }) &&
    (if !has_valid_parent { !res } else { true }) &&
    (if !all_evidence_bound { !res } else { true }) &&
    res ==
    (
      is_master_coordinator &&
      replay_matched &&
      audit_approved &&
      has_valid_parent &&
      all_evidence_bound
    )
  },
} {
  is_master_coordinator &&
  replay_matched &&
  audit_approved &&
  has_valid_parent &&
  all_evidence_bound
}

///|
/// Q13-01, Q13-02, Q13-14, Q13-15, Q13-16, Q13-17, Q13-41 (W3-09):
/// Combined stage advancement predicate enforcing fixed stage order, master
/// coordinator gate Receipt, `gate_advancing == true` at ALL stages 1..6
/// (codes 1..7, NEVER ignored at stages 1..3!), Stage 4a `done` gate before
/// Stage 4b, advancing Stage 4b gate Receipt before Stage 5, and full Stage 5
/// foreign contract discharge before Stage 6.
pub fn q13_stage_advance_allowed(
  current_stage : Int32,
  next_stage : Int32,
  has_master_gate_receipt : Bool,
  gate_advancing : Bool,
  stage4a_stop_done : Bool,
  stage4b_advancing_gate : Bool,
  stage5_all_foreign_discharged : Bool,
) -> Bool where {
  proof_require: 0 <= current_stage &&
  current_stage <= 8 &&
  0 <= next_stage &&
  next_stage <= 8,
  proof_ensure: res => {
    (if current_stage >= 8 || next_stage != current_stage + 1 {
      !res
    } else {
      true
    }) &&
    (if !has_master_gate_receipt { !res } else { true }) &&
    (if current_stage >= 1 && current_stage <= 7 && !gate_advancing {
      !res
    } else {
      true
    }) &&
    (if current_stage == 4 && !stage4a_stop_done { !res } else { true }) &&
    (if current_stage == 5 && !stage4b_advancing_gate { !res } else { true }) &&
    (if current_stage == 6 && !stage5_all_foreign_discharged {
      !res
    } else {
      true
    })
  },
} {
  if current_stage >= 8 || next_stage != current_stage + 1 {
    false
  } else if !has_master_gate_receipt {
    false
  } else if current_stage >= 1 && current_stage <= 7 && !gate_advancing {
    false
  } else if current_stage == 4 {
    stage4a_stop_done
  } else if current_stage == 5 {
    stage4b_advancing_gate
  } else if current_stage == 6 {
    stage5_all_foreign_discharged
  } else {
    true
  }
}

///|
/// Q13-07: Stage 2 attainable target computation for a release obligation node.
/// Uses `L3` (`3`) as the attainable USES floor when a row has no USES edges;
/// otherwise returns `min(backend_cap, uses_floor)` in `0..3` (`L0..L3`).
pub fn q13_stage2_attainable_target(
  backend_cap : Int32,
  uses_floor : Int32,
  has_uses_edges : Bool,
) -> Int32 where {
  proof_require: 0 <= backend_cap &&
  backend_cap <= 3 &&
  0 <= uses_floor &&
  uses_floor <= 3,
  proof_ensure: res => {
    0 <= res &&
    res <= 3 &&
    res <= backend_cap &&
    (if has_uses_edges { res <= uses_floor } else { res == backend_cap }) &&
    (if has_uses_edges && backend_cap <= uses_floor {
      res == backend_cap
    } else {
      true
    }) &&
    (if has_uses_edges && uses_floor < backend_cap {
      res == uses_floor
    } else {
      true
    })
  },
} {
  let eff_floor = if has_uses_edges { uses_floor } else { 3 }
  if backend_cap <= eff_floor {
    backend_cap
  } else {
    eff_floor
  }
}

///|
/// Q13-10, Q13-11: Stage 2 obligation feasibility gate.
/// Fails whenever `attainable_target == 0` (`L0`) OR `pack_floor > attainable_target`.
pub fn q13_stage2_gate_admissible(
  attainable_target : Int32,
  pack_floor : Int32,
) -> Bool where {
  proof_require: 0 <= attainable_target &&
  attainable_target <= 3 &&
  0 <= pack_floor &&
  pack_floor <= 3,
  proof_ensure: res => {
    (if attainable_target == 0 { !res } else { true }) &&
    (if pack_floor > attainable_target { !res } else { true }) &&
    res == (attainable_target >= 1 && pack_floor <= attainable_target)
  },
} {
  attainable_target >= 1 && pack_floor <= attainable_target
}

///|
/// Q13-08, Q13-09, Q13-12: Stage 4a `done` eligibility.
/// Holds iff non-provisional unsatisfied release obligation count `u == 0`
/// AND no checker fault is open in `SoundnessRecord`.
pub fn q13_stage4a_done_eligible(
  unsatisfied_u : Int32,
  open_checker_fault : Bool,
) -> Bool where {
  proof_require: 0 <= unsatisfied_u && unsatisfied_u <= 1000000,
  proof_ensure: res => {
    (if unsatisfied_u > 0 { !res } else { true }) &&
    (if open_checker_fault { !res } else { true }) &&
    res == (unsatisfied_u == 0 && !open_checker_fault)
  },
} {
  unsatisfied_u == 0 && !open_checker_fault
}

///|
/// Q13-13: Stage 4a correctness hill-climbing acceptance (zero speed comparison).
/// Accepts iff candidate is monotonically admissible, strictly reduces `u`,
/// and ignores speed completely.
pub fn q13_stage4a_candidate_accepts(
  incumbent_u : Int32,
  candidate_u : Int32,
  monotonic_admissible : Bool,
) -> Bool where {
  proof_require: 0 <= incumbent_u &&
  incumbent_u <= 1000000 &&
  0 <= candidate_u &&
  candidate_u <= 1000000,
  proof_ensure: res => {
    (if !monotonic_admissible { !res } else { true }) &&
    (if candidate_u >= incumbent_u { !res } else { true }) &&
    res == (monotonic_admissible && candidate_u < incumbent_u)
  },
} {
  monotonic_admissible && candidate_u < incumbent_u
}

///|
/// Q13-17 (`stage5DischargesForeignContracts`): Stage 5 exit gate requires
/// every foreign contract to have an EasyCrypt `proved` discharge, a safe x86-64
/// reference, Q12 observations, and a linked-artifact manifest.
pub fn q13_stage5_discharges_foreign_contracts(
  total_foreign : Int32,
  discharged_proved_foreign : Int32,
  safe_x86_ref : Bool,
  has_q12_obs : Bool,
  has_linked_manifest : Bool,
) -> Bool where {
  proof_require: 0 <= total_foreign &&
  total_foreign <= 1000000 &&
  0 <= discharged_proved_foreign &&
  discharged_proved_foreign <= total_foreign,
  proof_ensure: res => {
    (if discharged_proved_foreign < total_foreign { !res } else { true }) &&
    (if !safe_x86_ref || !has_q12_obs || !has_linked_manifest {
      !res
    } else {
      true
    }) &&
    res ==
    (
      discharged_proved_foreign == total_foreign &&
      safe_x86_ref &&
      has_q12_obs &&
      has_linked_manifest
    )
  },
} {
  discharged_proved_foreign == total_foreign &&
  safe_x86_ref &&
  has_q12_obs &&
  has_linked_manifest
}

///|
/// Q13-18, Q13-19, Q13-20, Q13-42: Hill-climb candidate admissibility across
/// stages 4a, 4b, and 6. Rejects verdict regression, evidence level regression,
/// added axioms, failed security gates, or any contract-digest change.
pub fn q13_candidate_monotonic_admissible(
  verdict_regressed : Bool,
  level_regressed : Bool,
  added_axiom : Bool,
  security_gate_failed : Bool,
  contract_digest_changed : Bool,
) -> Bool where {
  proof_ensure: res => {
    (if verdict_regressed { !res } else { true }) &&
    (if level_regressed { !res } else { true }) &&
    (if added_axiom { !res } else { true }) &&
    (if security_gate_failed { !res } else { true }) &&
    (if contract_digest_changed { !res } else { true }) &&
    res ==
    (
      !verdict_regressed &&
      !level_regressed &&
      !added_axiom &&
      !security_gate_failed &&
      !contract_digest_changed
    )
  },
} {
  !verdict_regressed &&
  !level_regressed &&
  !added_axiom &&
  !security_gate_failed &&
  !contract_digest_changed
}

///|
/// Q13-22: Benchmark configuration sample count and per-run duration validator.
/// Rejects even `sample_n`, `sample_n < 21`, or `min_run_ms < 10`.
pub fn q13_benchmark_sample_count_valid(
  sample_n : Int32,
  min_run_ms : Int32,
) -> Bool where {
  proof_require: 0 <= sample_n &&
  sample_n <= 1000000 &&
  0 <= min_run_ms &&
  min_run_ms <= 1000000,
  proof_ensure: res => {
    (if sample_n < 21 { !res } else { true }) &&
    (if sample_n % 2 == 0 { !res } else { true }) &&
    (if min_run_ms < 10 { !res } else { true }) &&
    res == (sample_n >= 21 && sample_n % 2 == 1 && min_run_ms >= 10)
  },
} {
  sample_n >= 21 && sample_n % 2 == 1 && min_run_ms >= 10
}

///|
/// Q13-27, Q13-29, Q13-30, Q13-31: Exact fixed-point ABBA selector acceptance
/// inequality (`SCALE = 1_000_000` ppm).
/// Accepts iff `g > 2 * nf` (strictly greater, rejecting boundary tie `g == 2 * nf`)
/// AND `p95(candidate) <= p95(baseline) * (1 + nf)`.
pub fn q13_abba_selector_accepts(
  gain_ppm : Int64,
  nf_ppm : Int64,
  baseline_p95_ns : Int64,
  candidate_p95_ns : Int64,
) -> Bool where {
  proof_require: 0L <= nf_ppm &&
  nf_ppm <= 1000000L &&
  -1000000000L <= gain_ppm &&
  gain_ppm <= 1000000000L &&
  0L <= baseline_p95_ns &&
  baseline_p95_ns <= 1000000000000L &&
  0L <= candidate_p95_ns &&
  candidate_p95_ns <= 1000000000000L,
  proof_ensure: res => {
    (if gain_ppm <= 2L * nf_ppm { !res } else { true }) &&
    (if candidate_p95_ns * 1000000L > baseline_p95_ns * (1000000L + nf_ppm) {
      !res
    } else {
      true
    }) &&
    res ==
    (
      gain_ppm > 2L * nf_ppm &&
      candidate_p95_ns * 1000000L <= baseline_p95_ns * (1000000L + nf_ppm)
    )
  },
} {
  gain_ppm > 2L * nf_ppm &&
  candidate_p95_ns * 1000000L <= baseline_p95_ns * (1000000L + nf_ppm)
}

///|
/// Q13-32, Q13-33: Per-candidate retry cap on `tool-error` / `timeout`.
/// `attempt_index` in `1..3` (1 = initial, 2 = retry 1, 3 = retry 2).
/// Return codes:
///   0 = NonRetryable (0 retries, handle definitive verdict)
///   1 = RetrySameInputs (retry allowed, attempt < 3)
///   2 = RejectRetryExhausted (3rd failed attempt -> reject candidate)
pub fn q13_retry_decision(
  attempt_index : Int32,
  is_retryable_outcome : Bool,
) -> Int32 where {
  proof_require: 1 <= attempt_index && attempt_index <= 3,
  proof_ensure: res => {
    0 <= res &&
    res <= 2 &&
    (if !is_retryable_outcome { res == 0 } else { true }) &&
    (if is_retryable_outcome && attempt_index < 3 { res == 1 } else { true }) &&
    (if is_retryable_outcome && attempt_index == 3 { res == 2 } else { true })
  },
} {
  if !is_retryable_outcome {
    0
  } else if attempt_index < 3 {
    1
  } else {
    2
  }
}

///|
/// Q13-34, Q13-45, Q13-46, Q13-47 (Erratum E2): Consecutive distinct candidate
/// trusted-checker `tool-error` streak update.
/// - Any candidate completing with a result other than `tool-error` resets streak to `0`.
/// - Starting from streak `0`, 1 exhausted candidate advances streak to `1` (< 3, no fault).
/// - Reaching `3` consecutive distinct candidates saturates at `3`.
pub fn q13_next_checker_tool_error_streak(
  prev_streak : Int32,
  finished_with_tool_error : Bool,
) -> Int32 where {
  proof_require: 0 <= prev_streak && prev_streak <= 3,
  proof_ensure: res => {
    0 <= res &&
    res <= 3 &&
    (if !finished_with_tool_error { res == 0 } else { true }) &&
    (if finished_with_tool_error && prev_streak == 0 { res == 1 } else { true }) &&
    (if finished_with_tool_error && prev_streak == 1 { res == 2 } else { true }) &&
    (if finished_with_tool_error && prev_streak >= 2 { res == 3 } else { true })
  },
} {
  if !finished_with_tool_error {
    0
  } else if prev_streak >= 2 {
    3
  } else {
    prev_streak + 1
  }
}

///|
/// Q13-34, Q13-46, Q13-47 (Erratum E2): Opens a checker soundness fault in
/// `SoundnessRecord` ONLY when the consecutive distinct candidate `tool-error`
/// streak reaches `3`.
pub fn q13_checker_fault_should_open(
  consecutive_tool_error_candidates : Int32,
) -> Bool where {
  proof_require: 0 <= consecutive_tool_error_candidates &&
  consecutive_tool_error_candidates <= 1000000,
  proof_ensure: res => {
    (if consecutive_tool_error_candidates < 3 { !res } else { true }) &&
    (if consecutive_tool_error_candidates >= 3 { res } else { true }) &&
    res == (consecutive_tool_error_candidates >= 3)
  },
} {
  consecutive_tool_error_candidates >= 3
}

///|
/// Q13-35, Q13-36: Plateau holding predicate requiring at least `k_rounds`
/// completed search rounds (`default K = 3`) with stagnant metric across `k_rounds`.
pub fn q13_plateau_holds(
  completed_rounds : Int32,
  k_rounds : Int32,
  stagnant_rounds : Int32,
) -> Bool where {
  proof_require: 0 <= completed_rounds &&
  completed_rounds <= 1000000 &&
  1 <= k_rounds &&
  k_rounds <= 1000 &&
  0 <= stagnant_rounds &&
  stagnant_rounds <= 1000000,
  proof_ensure: res => {
    (if completed_rounds < k_rounds { !res } else { true }) &&
    (if stagnant_rounds < k_rounds { !res } else { true }) &&
    res == (completed_rounds >= k_rounds && stagnant_rounds >= k_rounds)
  },
} {
  completed_rounds >= k_rounds && stagnant_rounds >= k_rounds
}

///|
/// Q13-35, Q13-36, Q13-37, Q13-40: Exact stage-scoped stop trigger precedence.
/// Precedence order:
///   1 = SoundnessBlock > 2 = Done (4a only) > 3 = TargetMet (4b/6 only) > 4 = Budget > 5 = Plateau > 0 = None.
/// Stage 4a ignores `target_met_holds`; Stage 4b/6 ignore `done_holds`.
pub fn q13_resolve_stop_trigger_code(
  is_stage4a : Bool,
  soundness_block : Bool,
  done_holds : Bool,
  target_met_holds : Bool,
  budget_holds : Bool,
  plateau_holds : Bool,
) -> Int32 where {
  proof_ensure: res => {
    0 <= res &&
    res <= 5 &&
    (if soundness_block { res == 1 } else { true }) &&
    (if is_stage4a { res != 3 } else { res != 2 }) &&
    (if !soundness_block && is_stage4a && done_holds { res == 2 } else { true }) &&
    (if !soundness_block && !is_stage4a && target_met_holds {
      res == 3
    } else {
      true
    }) &&
    (if !soundness_block &&
      !(is_stage4a && done_holds) &&
      !(!is_stage4a && target_met_holds) &&
      budget_holds {
      res == 4
    } else {
      true
    }) &&
    (if !soundness_block &&
      !(is_stage4a && done_holds) &&
      !(!is_stage4a && target_met_holds) &&
      !budget_holds &&
      plateau_holds {
      res == 5
    } else {
      true
    })
  },
} {
  if soundness_block {
    1
  } else if is_stage4a && done_holds {
    2
  } else if !is_stage4a && target_met_holds {
    3
  } else if budget_holds {
    4
  } else if plateau_holds {
    5
  } else {
    0
  }
}

///|
/// Q13-41: Stage 4a exit routing. Only `stop_code == 2` (`Done`) advances to Stage 4b (`5`).
/// Any non-done stop blocks Stage 4b and routes to Stage 2 (`2`) if a contract edit is
/// needed or Stage 3 (`3`) otherwise.
pub fn q13_non_done_4a_return_stage(
  stop_code : Int32,
  needs_contract_edit : Bool,
) -> Int32 where {
  proof_require: 0 <= stop_code && stop_code <= 5,
  proof_ensure: res => {
    (if stop_code == 2 { res == 5 } else { res != 5 }) &&
    (if stop_code != 2 && needs_contract_edit { res == 2 } else { true }) &&
    (if stop_code != 2 && !needs_contract_edit { res == 3 } else { true })
  },
} {
  if stop_code == 2 {
    5
  } else if needs_contract_edit {
    2
  } else {
    3
  }
}

///|
/// Q13-42: Contract-digest invariance router. Any contract digest change returns
/// the run to Stage 2 (`2`); unchanged digests keep `current_stage`.
pub fn q13_contract_digest_route(
  current_stage : Int32,
  contract_digest_changed : Bool,
) -> Int32 where {
  proof_require: 1 <= current_stage && current_stage <= 7,
  proof_ensure: res => {
    1 <= res &&
    res <= 7 &&
    (if contract_digest_changed { res == 2 } else { res == current_stage })
  },
} {
  if contract_digest_changed {
    2
  } else {
    current_stage
  }
}

///|
/// Q13-16, Q13-48 (Erratum E3): Stage 4b fallback decision.
/// Return codes:
///   0 = BlockStage5Keep4a (soundness block or missing advancing gate Receipt)
///   1 = AdvanceStage4aToStage5 (0 accepted candidates + advancing gate Receipt)
///   2 = AdvanceAcceptedIncumbentToStage5 (>= 1 accepted candidates + advancing gate Receipt)
pub fn q13_stage4b_fallback_decision(
  accepted_count : Int32,
  stop_code : Int32,
  has_advancing_gate : Bool,
) -> Int32 where {
  proof_require: 0 <= accepted_count &&
  accepted_count <= 1000000 &&
  0 <= stop_code &&
  stop_code <= 5,
  proof_ensure: res => {
    0 <= res &&
    res <= 2 &&
    (if stop_code == 1 || !has_advancing_gate { res == 0 } else { true }) &&
    (if stop_code != 1 && has_advancing_gate && accepted_count == 0 {
      res == 1
    } else {
      true
    }) &&
    (if stop_code != 1 && has_advancing_gate && accepted_count > 0 {
      res == 2
    } else {
      true
    })
  },
} {
  if stop_code == 1 || !has_advancing_gate {
    0
  } else if accepted_count == 0 {
    1
  } else {
    2
  }
}

///|
/// Q13-43: Stage 6 fallback decision (explicitly bound to `stage_code == 7` so
/// Stage 4b (`5`) can never invoke Stage 6 reference fallback).
/// Return codes:
///   0 = NotApplicableToNonStage6
///   1 = KeepStage5Reference (Stage 6 stopped with 0 accepted candidates)
///   2 = UseAcceptedStage6Rewrite (Stage 6 stopped with >= 1 accepted candidates)
///   3 = ContinueStage6Search (Stage 6 still running)
pub fn q13_stage6_fallback_decision(
  stage_code : Int32,
  accepted_count : Int32,
  stopped : Bool,
) -> Int32 where {
  proof_require: 1 <= stage_code &&
  stage_code <= 7 &&
  0 <= accepted_count &&
  accepted_count <= 1000000,
  proof_ensure: res => {
    0 <= res &&
    res <= 3 &&
    (if stage_code != 7 { res == 0 } else { true }) &&
    (if stage_code == 7 && !stopped { res == 3 } else { true }) &&
    (if stage_code == 7 && stopped && accepted_count == 0 {
      res == 1
    } else {
      true
    }) &&
    (if stage_code == 7 && stopped && accepted_count > 0 {
      res == 2
    } else {
      true
    })
  },
} {
  if stage_code != 7 {
    0
  } else if !stopped {
    3
  } else if accepted_count == 0 {
    1
  } else {
    2
  }
}

///|
/// Q13-02, Q13-05 (SF90-03): Proved outcome admissibility guard for run-open
/// and stage gate receipts.
/// - Run-open MUST have `result == passed` and `exit_code == 0`.
/// - Stage gates MUST have `result in {passed, proved}` and `exit_code == 0`.
pub fn q13_receipt_outcome_admissible(
  is_run_open : Bool,
  is_passed : Bool,
  is_proved : Bool,
  exit_code : Int32,
) -> Bool where {
  proof_ensure: res => {
    (if exit_code != 0 { !res } else { true }) &&
    (if is_run_open && !is_passed { !res } else { true }) &&
    (if !is_run_open && !is_passed && !is_proved { !res } else { true }) &&
    res ==
    (
      exit_code == 0 &&
      (if is_run_open { is_passed } else { is_passed || is_proved })
    )
  },
} {
  if exit_code != 0 {
    false
  } else if is_run_open {
    is_passed
  } else {
    is_passed || is_proved
  }
}
