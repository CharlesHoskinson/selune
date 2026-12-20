// Single-fault mutant 1 (Q14-02 unapproved minimum requirement set digest):
// Fault: `attempt_bind_min_set` trusts `file_digest == run_open_digest` WITHOUT
// comparing against out-of-band `COUNCIL_APPROVED_DIGEST`.
// Expected outcome: VIOLATES `inv_q14_02_no_unapproved_digest` and `inv_all` (`[violation]`).
module mutant_q14_02_unapproved_digest {
  pure val COUNCIL_APPROVED_DIGEST: str = "sha256-121-approved"
  pure val CURRENT_TREE: str = "tree-live-clean"
  pure val MIN_REQ_IDS: Set[str] = Set("Q01-01", "Q14-12", "Q14-30")
  pure val EXTRA_REQ_IDS: Set[str] = Set("PROJ-1", "PROJ-2")

  type CreditedReceipt = {
    req_id: str,
    tree: str,
    dirty_count: int,
    verdict: str,
    path_state: str,
    verified: bool
  }

  var bound_min_set_digest: str
  var min_set_bound: bool
  var accepted_plan: Set[str]
  var plan_accepted: bool
  var credited_receipts: Set[CreditedReceipt]
  var credited_ids: Set[str]
  var freeze_granted: bool
  var violated_q14_01: bool
  var violated_q14_02: bool
  var violated_q14_03: bool
  var violated_q14_04: bool
  var violated_q14_05: bool

  action init = all {
    bound_min_set_digest' = "",
    min_set_bound' = false,
    accepted_plan' = Set(),
    plan_accepted' = false,
    credited_receipts' = Set(),
    credited_ids' = Set(),
    freeze_granted' = false,
    violated_q14_01' = false,
    violated_q14_02' = false,
    violated_q14_03' = false,
    violated_q14_04' = false,
    violated_q14_05' = false,
  }

  // FAULT: omits `file_digest == COUNCIL_APPROVED_DIGEST` check!
  action attempt_bind_min_set = {
    nondet scenario = Set(
      "approved",
      "rogue_edited_matching_run_open",
      "file_run_open_mismatch",
      "missing_file",
      "unverified_run_open"
    ).oneOf()

    val file_present = scenario != "missing_file"
    val file_digest =
      if (scenario == "missing_file") ""
      else if (scenario == "rogue_edited_matching_run_open" or scenario == "file_run_open_mismatch") "sha256-edited"
      else COUNCIL_APPROVED_DIGEST
    val run_open_verified = scenario != "unverified_run_open"
    val run_open_digest =
      if (scenario == "rogue_edited_matching_run_open") "sha256-edited"
      else COUNCIL_APPROVED_DIGEST

    val q01_ok = file_present and file_digest != "" and run_open_verified and
                 run_open_digest != "" and file_digest == run_open_digest
    val bind_ok = q01_ok
    val next_v02 = violated_q14_02 or
      (bind_ok and (file_digest != COUNCIL_APPROVED_DIGEST or run_open_digest != COUNCIL_APPROVED_DIGEST))

    all {
      bound_min_set_digest' = if (bind_ok) file_digest else bound_min_set_digest,
      min_set_bound' = if (bind_ok) true else min_set_bound,
      accepted_plan' = accepted_plan,
      plan_accepted' = plan_accepted,
      credited_receipts' = credited_receipts,
      credited_ids' = credited_ids,
      freeze_granted' = freeze_granted,
      violated_q14_01' = violated_q14_01,
      violated_q14_02' = next_v02,
      violated_q14_03' = violated_q14_03,
      violated_q14_04' = violated_q14_04,
      violated_q14_05' = violated_q14_05,
    }
  }

  action attempt_validate_plan = {
    nondet plan_choice = Set("exact", "superset", "omit_one").oneOf()
    val candidate_plan =
      if (plan_choice == "exact") MIN_REQ_IDS
      else if (plan_choice == "superset") MIN_REQ_IDS.union(EXTRA_REQ_IDS)
      else MIN_REQ_IDS.exclude(Set("Q14-30"))
    val complete = MIN_REQ_IDS.forall(id => candidate_plan.contains(id))
    all {
      bound_min_set_digest' = bound_min_set_digest,
      min_set_bound' = min_set_bound,
      accepted_plan' = if (complete) candidate_plan else accepted_plan,
      plan_accepted' = if (complete) true else plan_accepted,
      credited_receipts' = credited_receipts,
      credited_ids' = credited_ids,
      freeze_granted' = freeze_granted,
      violated_q14_01' = violated_q14_01,
      violated_q14_02' = violated_q14_02,
      violated_q14_03' = violated_q14_03,
      violated_q14_04' = violated_q14_04,
      violated_q14_05' = violated_q14_05,
    }
  }

  action attempt_credit_receipt = {
    nondet req_id = MIN_REQ_IDS.oneOf()
    nondet scenario = Set(
      "valid_passed", "valid_proved", "stale_tree", "dirty_tree",
      "failed_verdict", "disabled_path", "stubbed_path", "omitted_path", "unverified"
    ).oneOf()
    val tree = if (scenario == "stale_tree") "tree-stale" else CURRENT_TREE
    val dirty_count = if (scenario == "dirty_tree") 1 else 0
    val verdict =
      if (scenario == "valid_proved") "proved"
      else if (scenario == "failed_verdict") "failed"
      else "passed"
    val path_state =
      if (scenario == "disabled_path") "disabled"
      else if (scenario == "stubbed_path") "stubbed"
      else if (scenario == "omitted_path") "omitted"
      else "enabled"
    val verified = scenario != "unverified"
    val fresh_passing = verified and
      (verdict == "passed" or verdict == "proved") and
      tree == CURRENT_TREE and
      dirty_count == 0
    val award_credit = fresh_passing and path_state == "enabled"
    val rec: CreditedReceipt = {
      req_id: req_id, tree: tree, dirty_count: dirty_count,
      verdict: verdict, path_state: path_state, verified: verified
    }
    all {
      bound_min_set_digest' = bound_min_set_digest,
      min_set_bound' = min_set_bound,
      accepted_plan' = accepted_plan,
      plan_accepted' = plan_accepted,
      credited_receipts' = if (award_credit) credited_receipts.union(Set(rec)) else credited_receipts,
      credited_ids' = if (award_credit) credited_ids.union(Set(req_id)) else credited_ids,
      freeze_granted' = freeze_granted,
      violated_q14_01' = violated_q14_01,
      violated_q14_02' = violated_q14_02,
      violated_q14_03' = violated_q14_03,
      violated_q14_04' = violated_q14_04,
      violated_q14_05' = violated_q14_05,
    }
  }

  action attempt_freeze = {
    val can_freeze = min_set_bound and plan_accepted and
      MIN_REQ_IDS.forall(id => credited_ids.contains(id))
    all {
      bound_min_set_digest' = bound_min_set_digest,
      min_set_bound' = min_set_bound,
      accepted_plan' = accepted_plan,
      plan_accepted' = plan_accepted,
      credited_receipts' = credited_receipts,
      credited_ids' = credited_ids,
      freeze_granted' = if (can_freeze) true else freeze_granted,
      violated_q14_01' = violated_q14_01,
      violated_q14_02' = violated_q14_02,
      violated_q14_03' = violated_q14_03,
      violated_q14_04' = violated_q14_04,
      violated_q14_05' = violated_q14_05,
    }
  }

  action step = any {
    attempt_bind_min_set,
    attempt_validate_plan,
    attempt_credit_receipt,
    attempt_freeze,
  }

  val inv_q14_01_read_binding: bool =
    not(violated_q14_01) and (min_set_bound implies bound_min_set_digest != "")
  val inv_q14_02_no_unapproved_digest: bool =
    not(violated_q14_02) and (min_set_bound implies bound_min_set_digest == COUNCIL_APPROVED_DIGEST)
  val inv_q14_03_no_omitted_id: bool =
    not(violated_q14_03) and (plan_accepted implies MIN_REQ_IDS.forall(id => accepted_plan.contains(id)))
  val inv_q14_04_no_missing_or_stale_receipt: bool =
    not(violated_q14_04) and
    credited_receipts.forall(r =>
      r.verified and (r.verdict == "passed" or r.verdict == "proved") and
      r.tree == CURRENT_TREE and r.dirty_count == 0
    ) and
    (freeze_granted implies (min_set_bound and plan_accepted and MIN_REQ_IDS.forall(id => credited_ids.contains(id))))
  val inv_q14_05_no_disabled_path_credit: bool =
    not(violated_q14_05) and credited_receipts.forall(r => r.path_state == "enabled")

  val inv_all: bool =
    inv_q14_01_read_binding and
    inv_q14_02_no_unapproved_digest and
    inv_q14_03_no_omitted_id and
    inv_q14_04_no_missing_or_stale_receipt and
    inv_q14_05_no_disabled_path_credit
}
