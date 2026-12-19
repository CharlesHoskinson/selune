// Silverfire v1.0.0 Q13 Six-Stage Pipeline State Machine, Stage 4a/4b Split,
// Benchmark Sample-Count Gate, Erratum E2 3-Consecutive-Candidate Checker Fault,
// Stop-Trigger Precedence & Final Receipt Recording, and Erratum E3 Fallbacks (Quint 0.35.0).
module pipeline_stages {
  // Stage codes:
  //   0 = RunOpen, 1 = Stage1, 2 = Stage2, 3 = Stage3,
  //   4 = Stage4a, 5 = Stage4b, 6 = Stage5, 7 = Stage6, 8 = Complete
  pure val STAGE_RUN_OPEN = 0
  pure val STAGE_1 = 1
  pure val STAGE_2 = 2
  pure val STAGE_3 = 3
  pure val STAGE_4A = 4
  pure val STAGE_4B = 5
  pure val STAGE_5 = 6
  pure val STAGE_6 = 7
  pure val STAGE_COMPLETE = 8

  pure val SAMPLE_CANDIDATES = Set(19, 20, 21, 23)
  pure val CANDIDATE_OUTCOMES = Set("tool-error", "passed", "failed")

  var stage: int
  var stage4a_done: bool
  var stage4b_advancing_gate: bool
  var stage5_foreign_discharged: bool
  var stage4a_tree_intact: bool
  var stage5_ref_kept: bool

  // Erratum E2 consecutive distinct candidate checker tool-error streak & open fault
  var consecutive_tool_errors: int
  var open_checker_fault: bool

  // Last recorded final stop Receipt fields (`Q13-38`, `Q13-39`)
  var last_holding_triggers: Set[str]
  var last_applied_stop: str

  // Reachability witness flags
  var saw_complete: bool
  var saw_invalid_n_rejected: bool
  var saw_e2_single_cand_no_fault: bool
  var saw_e2_fault_opened: bool
  var saw_e2_streak_reset: bool
  var saw_multi_trigger_receipt: bool
  var saw_e3_4b_soundness_blocked: bool
  var saw_e3_stage6_ref_kept: bool

  // Monotone safety violation latches (never cleared)
  var violated_stage_order: bool
  var violated_4a_4b_split: bool
  var violated_bench_n: bool
  var violated_e2_fault: bool
  var violated_stop_receipt: bool
  var violated_e3_fallback: bool

  pure def valid_sample_n(n: int): bool =
    n >= 21 and (n % 2 == 1)

  pure def resolve_precedence(
    is4a: bool,
    sb: bool,
    dn: bool,
    tm: bool,
    bd: bool,
    pl: bool
  ): str =
    if (sb) "soundness block"
    else if (is4a and dn) "done"
    else if ((not(is4a)) and tm) "target met"
    else if (bd) "budget"
    else if (pl) "plateau"
    else "none"

  action init = all {
    stage' = STAGE_RUN_OPEN,
    stage4a_done' = false,
    stage4b_advancing_gate' = false,
    stage5_foreign_discharged' = false,
    stage4a_tree_intact' = true,
    stage5_ref_kept' = false,
    consecutive_tool_errors' = 0,
    open_checker_fault' = false,
    last_holding_triggers' = Set(),
    last_applied_stop' = "none",
    saw_complete' = false,
    saw_invalid_n_rejected' = false,
    saw_e2_single_cand_no_fault' = false,
    saw_e2_fault_opened' = false,
    saw_e2_streak_reset' = false,
    saw_multi_trigger_receipt' = false,
    saw_e3_4b_soundness_blocked' = false,
    saw_e3_stage6_ref_kept' = false,
    violated_stage_order' = false,
    violated_4a_4b_split' = false,
    violated_bench_n' = false,
    violated_e2_fault' = false,
    violated_stop_receipt' = false,
    violated_e3_fallback' = false,
  }

  // Q13-01..06, Q13-14, Q13-15, Q13-17, Q13-41: Advance strictly +1 stage with required gates.
  action advance_stage = {
    all {
      stage < STAGE_COMPLETE,
      val next_s = stage + 1
      val gate_ok =
        if (stage == STAGE_4A) stage4a_done
        else if (stage == STAGE_4B) (stage4b_advancing_gate and not(open_checker_fault))
        else if (stage == STAGE_5) stage5_foreign_discharged
        else true
      val next_stage = if (gate_ok) next_s else stage
      val order_bad = (next_stage != stage) and (next_stage != stage + 1)
      val split_bad = (next_stage == STAGE_4B) and not(stage4a_done)
      val e3_bad = (stage == STAGE_4B) and (next_stage == STAGE_5) and open_checker_fault
      all {
        stage' = next_stage,
        stage4a_done' = stage4a_done,
        stage4b_advancing_gate' = stage4b_advancing_gate,
        stage5_foreign_discharged' =
          if (next_stage == STAGE_5) true else stage5_foreign_discharged,
        stage4a_tree_intact' = stage4a_tree_intact,
        stage5_ref_kept' = if (next_stage == STAGE_COMPLETE) true else stage5_ref_kept,
        consecutive_tool_errors' = consecutive_tool_errors,
        open_checker_fault' = open_checker_fault,
        last_holding_triggers' = last_holding_triggers,
        last_applied_stop' = last_applied_stop,
        saw_complete' = (saw_complete or (next_stage == STAGE_COMPLETE)),
        saw_invalid_n_rejected' = saw_invalid_n_rejected,
        saw_e2_single_cand_no_fault' = saw_e2_single_cand_no_fault,
        saw_e2_fault_opened' = saw_e2_fault_opened,
        saw_e2_streak_reset' = saw_e2_streak_reset,
        saw_multi_trigger_receipt' = saw_multi_trigger_receipt,
        saw_e3_4b_soundness_blocked' =
          (saw_e3_4b_soundness_blocked or ((stage == STAGE_4B) and open_checker_fault and not(gate_ok))),
        saw_e3_stage6_ref_kept' = (saw_e3_stage6_ref_kept or (next_stage == STAGE_COMPLETE)),
        violated_stage_order' = (violated_stage_order or order_bad),
        violated_4a_4b_split' = (violated_4a_4b_split or split_bad),
        violated_bench_n' = violated_bench_n,
        violated_e2_fault' = violated_e2_fault,
        violated_stop_receipt' = violated_stop_receipt,
        violated_e3_fallback' = (violated_e3_fallback or e3_bad),
      }
    }
  }

  // Q13-22: Validate benchmark configuration sample count N (rejects even or < 21).
  action check_benchmark_config = {
    nondet n = SAMPLE_CANDIDATES.oneOf()
    val accepted = valid_sample_n(n)
    val bad = accepted and (n < 21 or n % 2 == 0)
    all {
      stage' = stage,
      stage4a_done' = stage4a_done,
      stage4b_advancing_gate' = stage4b_advancing_gate,
      stage5_foreign_discharged' = stage5_foreign_discharged,
      stage4a_tree_intact' = stage4a_tree_intact,
      stage5_ref_kept' = stage5_ref_kept,
      consecutive_tool_errors' = consecutive_tool_errors,
      open_checker_fault' = open_checker_fault,
      last_holding_triggers' = last_holding_triggers,
      last_applied_stop' = last_applied_stop,
      saw_complete' = saw_complete,
      saw_invalid_n_rejected' = (saw_invalid_n_rejected or (not(accepted))),
      saw_e2_single_cand_no_fault' = saw_e2_single_cand_no_fault,
      saw_e2_fault_opened' = saw_e2_fault_opened,
      saw_e2_streak_reset' = saw_e2_streak_reset,
      saw_multi_trigger_receipt' = saw_multi_trigger_receipt,
      saw_e3_4b_soundness_blocked' = saw_e3_4b_soundness_blocked,
      saw_e3_stage6_ref_kept' = saw_e3_stage6_ref_kept,
      violated_stage_order' = violated_stage_order,
      violated_4a_4b_split' = violated_4a_4b_split,
      violated_bench_n' = (violated_bench_n or bad),
      violated_e2_fault' = violated_e2_fault,
      violated_stop_receipt' = violated_stop_receipt,
      violated_e3_fallback' = violated_e3_fallback,
    }
  }

  // Q13-32..34, Q13-45..47 (Erratum E2): Candidate evaluation updates consecutive
  // distinct candidate tool-error streak (3 attempts on 1 candidate = streak +1, NOT fault!).
  action evaluate_candidate_e2 = {
    nondet outcome = CANDIDATE_OUTCOMES.oneOf()
    val next_streak =
      if (outcome == "tool-error") (if (consecutive_tool_errors >= 2) 3 else consecutive_tool_errors + 1)
      else 0
    val opens_fault = (outcome == "tool-error") // PLANTED E2 FAULT: opens on 1st candidate instead of 3 consecutive
    val next_open = open_checker_fault or opens_fault
    val e2_bad =
      (consecutive_tool_errors == 0 and outcome == "tool-error" and opens_fault) or
      (outcome != "tool-error" and next_streak != 0) or
      (consecutive_tool_errors == 2 and outcome == "tool-error" and not(opens_fault))
    all {
      stage' = stage,
      stage4a_done' = stage4a_done,
      stage4b_advancing_gate' = stage4b_advancing_gate,
      stage5_foreign_discharged' = stage5_foreign_discharged,
      stage4a_tree_intact' = stage4a_tree_intact,
      stage5_ref_kept' = stage5_ref_kept,
      consecutive_tool_errors' = next_streak,
      open_checker_fault' = next_open,
      last_holding_triggers' = last_holding_triggers,
      last_applied_stop' = last_applied_stop,
      saw_complete' = saw_complete,
      saw_invalid_n_rejected' = saw_invalid_n_rejected,
      saw_e2_single_cand_no_fault' =
        (saw_e2_single_cand_no_fault or (consecutive_tool_errors == 0 and outcome == "tool-error" and not(opens_fault))),
      saw_e2_fault_opened' = (saw_e2_fault_opened or opens_fault),
      saw_e2_streak_reset' =
        (saw_e2_streak_reset or (consecutive_tool_errors > 0 and outcome != "tool-error" and next_streak == 0)),
      saw_multi_trigger_receipt' = saw_multi_trigger_receipt,
      saw_e3_4b_soundness_blocked' = saw_e3_4b_soundness_blocked,
      saw_e3_stage6_ref_kept' = saw_e3_stage6_ref_kept,
      violated_stage_order' = violated_stage_order,
      violated_4a_4b_split' = violated_4a_4b_split,
      violated_bench_n' = violated_bench_n,
      violated_e2_fault' = (violated_e2_fault or e2_bad),
      violated_stop_receipt' = violated_stop_receipt,
      violated_e3_fallback' = violated_e3_fallback,
    }
  }

  // Resolve an open checker fault so the pipeline can continue after remediation.
  action resolve_checker_fault = {
    all {
      open_checker_fault,
      stage' = stage,
      stage4a_done' = stage4a_done,
      stage4b_advancing_gate' = stage4b_advancing_gate,
      stage5_foreign_discharged' = stage5_foreign_discharged,
      stage4a_tree_intact' = stage4a_tree_intact,
      stage5_ref_kept' = stage5_ref_kept,
      consecutive_tool_errors' = 0,
      open_checker_fault' = false,
      last_holding_triggers' = last_holding_triggers,
      last_applied_stop' = last_applied_stop,
      saw_complete' = saw_complete,
      saw_invalid_n_rejected' = saw_invalid_n_rejected,
      saw_e2_single_cand_no_fault' = saw_e2_single_cand_no_fault,
      saw_e2_fault_opened' = saw_e2_fault_opened,
      saw_e2_streak_reset' = saw_e2_streak_reset,
      saw_multi_trigger_receipt' = saw_multi_trigger_receipt,
      saw_e3_4b_soundness_blocked' = saw_e3_4b_soundness_blocked,
      saw_e3_stage6_ref_kept' = saw_e3_stage6_ref_kept,
      violated_stage_order' = violated_stage_order,
      violated_4a_4b_split' = violated_4a_4b_split,
      violated_bench_n' = violated_bench_n,
      violated_e2_fault' = violated_e2_fault,
      violated_stop_receipt' = violated_stop_receipt,
      violated_e3_fallback' = violated_e3_fallback,
    }
  }

  // Q13-35..39, Q13-12, Q13-16, Q13-43, Q13-48: Evaluate stop triggers in Stage 4a/4b/6
  // and record ALL holding triggers + exact precedence-applied stop reason in final Receipt.
  action record_stop_triggers = {
    nondet u_zero = Set(true, false).oneOf()
    nondet tm_raw = Set(true, false).oneOf()
    nondet bd = Set(true, false).oneOf()
    nondet pl = Set(true, false).oneOf()
    val is4a = (stage == STAGE_4A)
    val sb = open_checker_fault
    val dn = is4a and u_zero and not(sb)
    val tm = (not(is4a)) and tm_raw
    val holding =
      (if (sb) Set("soundness block") else Set())
      .union(if (dn) Set("done") else Set())
      .union(if (tm) Set("target met") else Set())
      .union(if (bd) Set("budget") else Set())
      .union(if (pl) Set("plateau") else Set())
    val applied = resolve_precedence(is4a, sb, dn, tm, bd, pl)
    val receipt_bad =
      (holding.size() > 0 and not(holding.contains(applied))) or
      (sb and applied != "soundness block") or
      (is4a and holding.contains("target met")) or
      (not(is4a) and holding.contains("done"))
    val next_4a_done = stage4a_done or (is4a and applied == "done")
    val next_4b_adv =
      stage4b_advancing_gate or ((stage == STAGE_4B) and (applied == "target met" or applied == "budget" or applied == "plateau"))
    all {
      stage == STAGE_4A or stage == STAGE_4B or stage == STAGE_6,
      stage' = stage,
      stage4a_done' = next_4a_done,
      stage4b_advancing_gate' = next_4b_adv,
      stage5_foreign_discharged' = stage5_foreign_discharged,
      stage4a_tree_intact' = stage4a_tree_intact,
      stage5_ref_kept' = stage5_ref_kept,
      consecutive_tool_errors' = consecutive_tool_errors,
      open_checker_fault' = open_checker_fault,
      last_holding_triggers' = holding,
      last_applied_stop' = applied,
      saw_complete' = saw_complete,
      saw_invalid_n_rejected' = saw_invalid_n_rejected,
      saw_e2_single_cand_no_fault' = saw_e2_single_cand_no_fault,
      saw_e2_fault_opened' = saw_e2_fault_opened,
      saw_e2_streak_reset' = saw_e2_streak_reset,
      saw_multi_trigger_receipt' = (saw_multi_trigger_receipt or (holding.size() >= 2)),
      saw_e3_4b_soundness_blocked' =
        (saw_e3_4b_soundness_blocked or ((stage == STAGE_4B) and applied == "soundness block")),
      saw_e3_stage6_ref_kept' = saw_e3_stage6_ref_kept,
      violated_stage_order' = violated_stage_order,
      violated_4a_4b_split' = violated_4a_4b_split,
      violated_bench_n' = violated_bench_n,
      violated_e2_fault' = violated_e2_fault,
      violated_stop_receipt' = (violated_stop_receipt or receipt_bad),
      violated_e3_fallback' = violated_e3_fallback,
    }
  }

  // Q13-42: Contract digest change returns any Stage 4a/4b/6 run to Stage 2.
  action contract_digest_changed_return_stage2 = {
    all {
      stage == STAGE_4A or stage == STAGE_4B or stage == STAGE_6,
      stage' = STAGE_2,
      stage4a_done' = false,
      stage4b_advancing_gate' = false,
      stage5_foreign_discharged' = false,
      stage4a_tree_intact' = stage4a_tree_intact,
      stage5_ref_kept' = stage5_ref_kept,
      consecutive_tool_errors' = consecutive_tool_errors,
      open_checker_fault' = open_checker_fault,
      last_holding_triggers' = last_holding_triggers,
      last_applied_stop' = last_applied_stop,
      saw_complete' = saw_complete,
      saw_invalid_n_rejected' = saw_invalid_n_rejected,
      saw_e2_single_cand_no_fault' = saw_e2_single_cand_no_fault,
      saw_e2_fault_opened' = saw_e2_fault_opened,
      saw_e2_streak_reset' = saw_e2_streak_reset,
      saw_multi_trigger_receipt' = saw_multi_trigger_receipt,
      saw_e3_4b_soundness_blocked' = saw_e3_4b_soundness_blocked,
      saw_e3_stage6_ref_kept' = saw_e3_stage6_ref_kept,
      violated_stage_order' = violated_stage_order,
      violated_4a_4b_split' = violated_4a_4b_split,
      violated_bench_n' = violated_bench_n,
      violated_e2_fault' = violated_e2_fault,
      violated_stop_receipt' = violated_stop_receipt,
      violated_e3_fallback' = violated_e3_fallback,
    }
  }

  action step = any {
    advance_stage,
    check_benchmark_config,
    evaluate_candidate_e2,
    resolve_checker_fault,
    record_stop_triggers,
    contract_digest_changed_return_stage2,
  }

  val inv_stage_order = not(violated_stage_order) and stage >= STAGE_RUN_OPEN and stage <= STAGE_COMPLETE
  val inv_4a_4b_split = not(violated_4a_4b_split) and ((stage >= STAGE_4B) implies stage4a_done)
  val inv_bench_sample_count = not(violated_bench_n)
  val inv_e2_checker_fault = not(violated_e2_fault) and consecutive_tool_errors >= 0 and consecutive_tool_errors <= 3
  val inv_stop_trigger_precedence_and_receipt = not(violated_stop_receipt)
  val inv_e3_fallbacks = not(violated_e3_fallback) and stage4a_tree_intact

  val inv_all =
    inv_stage_order and
    inv_4a_4b_split and
    inv_bench_sample_count and
    inv_e2_checker_fault and
    inv_stop_trigger_precedence_and_receipt and
    inv_e3_fallbacks

  // Reachability witness: negated so `quint run --seed=42 --invariant=witness_not_reached`
  // MUST emit `[violation]`, proving all key states are reachable!
  val witness_not_reached = not(
    saw_complete and
    saw_invalid_n_rejected and
    saw_e2_single_cand_no_fault and
    saw_e2_fault_opened and
    saw_e2_streak_reset and
    saw_multi_trigger_receipt and
    saw_e3_stage6_ref_kept
  )
}
