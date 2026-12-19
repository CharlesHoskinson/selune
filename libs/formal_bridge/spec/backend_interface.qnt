// Silverfire v1.0.0 Q04 Auditor / Backend Plugin Interface formal state machine (Quint 0.35.0).
//
// Scope: models uniform Backend receipt keying and 10-word verdict enforcement (Q04-01),
// mandatory manifest max_evidence_level (Q04-02), unconditional core clamping to Q02 caps
// (Q04-03), prove-all uniform orchestration (Q04-04), NEEDS-RUN coordinator reporting without
// emitting NEEDS-RUN in any Receipt (Q04-05), fail-closed Gate rejection of NEEDS-RUN (Q04-06),
// Backend prohibition on gate/run-open receipts (Q04-07), release Gate dirty-tree rejection
// (Q04-08), and unified Quint plugin cap <= L1 (Q04-09).
module backend_interface {
  pure val BACKENDS = Set("lean", "lean_bv_decide", "moon_prove", "quint", "fuzz")
  pure val ROWS = Set("R1", "R2")
  pure val TREES = Set("treeA", "treeB")
  pure val LEVELS = Set(0, 1, 2, 3)
  pure val KINDS = Set("evidence", "gate", "run-open")
  pure val VERDICTS = Set("proved", "passed", "failed", "timeout")

  type ReceiptRec = {
    row: str,
    backend: str,
    tree: str,
    kind: str,
    verdict: str,
    level: int,
    dirty_count: int
  }

  pure def coreCap(b: str): int =
    if (b == "lean") 3
    else if (b == "lean_bv_decide") 2
    else if (b == "moon_prove") 2
    else if (b == "quint") 1
    else 0

  pure def minInt(a: int, b: int): int =
    if (a <= b) a else b

  pure def isPassingVerdict(v: str): bool =
    v == "proved" or v == "passed"

  pure def requiredBackendForRow(r: str): str =
    if (r == "R1") "quint" else "lean_bv_decide"

  var active_tree: str
  var active_dirty: int
  var registered: Set[str]
  var declared_caps: str -> int
  var effective_caps: str -> int
  var receipts: Set[ReceiptRec]
  var report_status: str -> str
  var stage_gate_passed: bool
  var release_gate_passed: bool

  // Reachability witness observation flags
  var saw_clamped_quint: bool
  var saw_rejected_gate_kind: bool
  var saw_needs_run: bool
  var saw_dirty_rejected: bool

  // Monotone safety violation latches (never cleared once triggered)
  var unclamped_cap_accepted: bool
  var backend_emitted_non_evidence: bool
  var needs_run_in_receipt: bool
  var gate_accepted_needs_run: bool
  var release_accepted_dirty: bool

  action init = all {
    active_tree' = "treeA",
    active_dirty' = 0,
    registered' = Set(),
    declared_caps' = BACKENDS.mapBy(_ => 0),
    effective_caps' = BACKENDS.mapBy(_ => 0),
    receipts' = Set(),
    report_status' = ROWS.mapBy(_ => "NEEDS-RUN"),
    stage_gate_passed' = false,
    release_gate_passed' = false,
    saw_clamped_quint' = false,
    saw_rejected_gate_kind' = false,
    saw_needs_run' = false,
    saw_dirty_rejected' = false,
    unclamped_cap_accepted' = false,
    backend_emitted_non_evidence' = false,
    needs_run_in_receipt' = false,
    gate_accepted_needs_run' = false,
    release_accepted_dirty' = false,
  }

  // Q04-02, Q04-03, Q04-09: Register a Backend plugin manifest and unconditionally
  // clamp its declared max_evidence_level to its Q02 core cap.
  action register_plugin = {
    nondet b = BACKENDS.oneOf()
    nondet decl = LEVELS.oneOf()
    val eff = minInt(decl, coreCap(b))
    val next_saw_quint = saw_clamped_quint or (b == "quint" and decl > 1 and eff == 1)
    val next_unclamped = unclamped_cap_accepted or (eff > coreCap(b))
    all {
      active_tree' = active_tree,
      active_dirty' = active_dirty,
      registered' = registered.union(Set(b)),
      declared_caps' = declared_caps.set(b, decl),
      effective_caps' = effective_caps.set(b, eff),
      receipts' = receipts,
      report_status' = report_status,
      stage_gate_passed' = stage_gate_passed,
      release_gate_passed' = release_gate_passed,
      saw_clamped_quint' = next_saw_quint,
      saw_rejected_gate_kind' = saw_rejected_gate_kind,
      saw_needs_run' = saw_needs_run,
      saw_dirty_rejected' = saw_dirty_rejected,
      unclamped_cap_accepted' = next_unclamped,
      backend_emitted_non_evidence' = backend_emitted_non_evidence,
      needs_run_in_receipt' = needs_run_in_receipt,
      gate_accepted_needs_run' = gate_accepted_needs_run,
      release_accepted_dirty' = release_accepted_dirty,
    }
  }

  // Switch active repository tree or dirty count; invalidates prior gate status.
  action switch_tree_or_dirty = {
    nondet t = TREES.oneOf()
    nondet d = Set(0, 1).oneOf()
    all {
      active_tree' = t,
      active_dirty' = d,
      registered' = registered,
      declared_caps' = declared_caps,
      effective_caps' = effective_caps,
      receipts' = receipts,
      report_status' = ROWS.mapBy(_ => "NEEDS-RUN"),
      stage_gate_passed' = false,
      release_gate_passed' = false,
      saw_clamped_quint' = saw_clamped_quint,
      saw_rejected_gate_kind' = saw_rejected_gate_kind,
      saw_needs_run' = saw_needs_run,
      saw_dirty_rejected' = saw_dirty_rejected,
      unclamped_cap_accepted' = unclamped_cap_accepted,
      backend_emitted_non_evidence' = backend_emitted_non_evidence,
      needs_run_in_receipt' = needs_run_in_receipt,
      gate_accepted_needs_run' = gate_accepted_needs_run,
      release_accepted_dirty' = release_accepted_dirty,
    }
  }

  // Q04-01, Q04-03, Q04-07: Uniform Backend invocation for one row on active_tree.
  // Rejects non-evidence receipt kinds (gate / run-open) and levels above effective cap.
  action invoke_backend = {
    nondet r = ROWS.oneOf()
    val b = requiredBackendForRow(r)
    nondet attempted_kind = KINDS.oneOf()
    nondet attempted_verdict = VERDICTS.oneOf()
    nondet attempted_level = LEVELS.oneOf()
    val is_reg = registered.contains(b)
    val eff_cap = effective_caps.get(b)
    val kind_ok = (attempted_kind == "evidence")
    val level_ok = (attempted_level <= eff_cap)
    val accepted = is_reg and kind_ok and level_ok
    val new_rec: ReceiptRec = {
      row: r,
      backend: b,
      tree: active_tree,
      kind: attempted_kind,
      verdict: attempted_verdict,
      level: attempted_level,
      dirty_count: active_dirty
    }
    val next_receipts = if (accepted) receipts.union(Set(new_rec)) else receipts
    val next_saw_rej_kind = saw_rejected_gate_kind or not(kind_ok)
    val next_unclamped = unclamped_cap_accepted or (accepted and attempted_level > coreCap(b))
    val next_non_ev = backend_emitted_non_evidence or (accepted and attempted_kind != "evidence")
    val next_nr_rec = needs_run_in_receipt or (accepted and attempted_verdict == "NEEDS-RUN")
    all {
      is_reg,
      active_tree' = active_tree,
      active_dirty' = active_dirty,
      registered' = registered,
      declared_caps' = declared_caps,
      effective_caps' = effective_caps,
      receipts' = next_receipts,
      report_status' = report_status,
      stage_gate_passed' = stage_gate_passed,
      release_gate_passed' = release_gate_passed,
      saw_clamped_quint' = saw_clamped_quint,
      saw_rejected_gate_kind' = next_saw_rej_kind,
      saw_needs_run' = saw_needs_run,
      saw_dirty_rejected' = saw_dirty_rejected,
      unclamped_cap_accepted' = next_unclamped,
      backend_emitted_non_evidence' = next_non_ev,
      needs_run_in_receipt' = next_nr_rec,
      gate_accepted_needs_run' = gate_accepted_needs_run,
      release_accepted_dirty' = release_accepted_dirty,
    }
  }

  pure def rowHasCurrentReceipt(recs: Set[ReceiptRec], r: str, t: str): bool =
    recs.exists(rec =>
      rec.row == r and
      rec.backend == requiredBackendForRow(r) and
      rec.tree == t and
      rec.kind == "evidence"
    )

  pure def rowHasCurrentPassingReceipt(recs: Set[ReceiptRec], r: str, t: str, require_clean: bool): bool =
    recs.exists(rec =>
      rec.row == r and
      rec.backend == requiredBackendForRow(r) and
      rec.tree == t and
      rec.kind == "evidence" and
      isPassingVerdict(rec.verdict) and
      (not(require_clean) or rec.dirty_count == 0)
    )

  // Q04-04, Q04-05: Build coordinator status report on active_tree.
  // Any row lacking a current-tree evidence receipt gets status "NEEDS-RUN".
  action build_coordinator_report = {
    val next_rep = ROWS.mapBy(r =>
      if (rowHasCurrentPassingReceipt(receipts, r, active_tree, false)) "passed"
      else if (rowHasCurrentReceipt(receipts, r, active_tree)) "failed"
      else "NEEDS-RUN"
    )
    val any_nr = ROWS.exists(r => next_rep.get(r) == "NEEDS-RUN")
    val next_saw_nr = saw_needs_run or any_nr
    all {
      active_tree' = active_tree,
      active_dirty' = active_dirty,
      registered' = registered,
      declared_caps' = declared_caps,
      effective_caps' = effective_caps,
      receipts' = receipts,
      report_status' = next_rep,
      stage_gate_passed' = stage_gate_passed,
      release_gate_passed' = release_gate_passed,
      saw_clamped_quint' = saw_clamped_quint,
      saw_rejected_gate_kind' = saw_rejected_gate_kind,
      saw_needs_run' = next_saw_nr,
      saw_dirty_rejected' = saw_dirty_rejected,
      unclamped_cap_accepted' = unclamped_cap_accepted,
      backend_emitted_non_evidence' = backend_emitted_non_evidence,
      needs_run_in_receipt' = needs_run_in_receipt,
      gate_accepted_needs_run' = gate_accepted_needs_run,
      release_accepted_dirty' = release_accepted_dirty,
    }
  }

  // Q04-06, Q04-08: Evaluate stage Gate and release Gate fail-closed.
  action evaluate_gates = {
    val any_nr = ROWS.exists(r => report_status.get(r) == "NEEDS-RUN")
    val stage_ok = not(any_nr) and ROWS.forall(r =>
      report_status.get(r) == "passed" and
      rowHasCurrentPassingReceipt(receipts, r, active_tree, false)
    )
    val clean_ok = ROWS.forall(r =>
      rowHasCurrentPassingReceipt(receipts, r, active_tree, true)
    )
    val rel_ok = stage_ok and clean_ok
    val next_saw_dirty = saw_dirty_rejected or (stage_ok and not(clean_ok))
    val next_gate_nr = gate_accepted_needs_run or ((stage_ok or rel_ok) and any_nr)
    val next_rel_dirty = release_accepted_dirty or (rel_ok and not(clean_ok))
    all {
      active_tree' = active_tree,
      active_dirty' = active_dirty,
      registered' = registered,
      declared_caps' = declared_caps,
      effective_caps' = effective_caps,
      receipts' = receipts,
      report_status' = report_status,
      stage_gate_passed' = stage_ok,
      release_gate_passed' = rel_ok,
      saw_clamped_quint' = saw_clamped_quint,
      saw_rejected_gate_kind' = saw_rejected_gate_kind,
      saw_needs_run' = saw_needs_run,
      saw_dirty_rejected' = next_saw_dirty,
      unclamped_cap_accepted' = unclamped_cap_accepted,
      backend_emitted_non_evidence' = backend_emitted_non_evidence,
      needs_run_in_receipt' = needs_run_in_receipt,
      gate_accepted_needs_run' = next_gate_nr,
      release_accepted_dirty' = next_rel_dirty,
    }
  }

  action step = any {
    register_plugin,
    switch_tree_or_dirty,
    invoke_backend,
    build_coordinator_report,
    evaluate_gates,
  }

  // ---- Named State Invariants (Q04-01..Q04-09) ----

  val inv_q04_01_uniform_receipt: bool =
    receipts.forall(rec =>
      ROWS.contains(rec.row) and
      BACKENDS.contains(rec.backend) and
      TREES.contains(rec.tree) and
      VERDICTS.contains(rec.verdict) and
      LEVELS.contains(rec.level)
    )

  val inv_q04_03_clamped_cap: bool =
    not(unclamped_cap_accepted) and
    registered.forall(b => effective_caps.get(b) <= coreCap(b)) and
    receipts.forall(rec => rec.level <= coreCap(rec.backend))

  val inv_q04_05_no_needs_run_receipt: bool =
    not(needs_run_in_receipt) and
    receipts.forall(rec => rec.verdict != "NEEDS-RUN")

  val inv_q04_06_gate_rejects_needs_run: bool =
    not(gate_accepted_needs_run) and
    ((stage_gate_passed or release_gate_passed) implies
      ROWS.forall(r => report_status.get(r) != "NEEDS-RUN"))

  val inv_q04_07_backend_evidence_only: bool =
    not(backend_emitted_non_evidence) and
    receipts.forall(rec => rec.kind == "evidence")

  val inv_q04_08_release_rejects_dirty: bool =
    not(release_accepted_dirty) and
    (release_gate_passed implies
      ROWS.forall(r => rowHasCurrentPassingReceipt(receipts, r, active_tree, true)))

  val inv_q04_09_quint_cap_l1: bool =
    registered.contains("quint") implies effective_caps.get("quint") <= 1

  val inv_all: bool =
    inv_q04_01_uniform_receipt and
    inv_q04_03_clamped_cap and
    inv_q04_05_no_needs_run_receipt and
    inv_q04_06_gate_rejects_needs_run and
    inv_q04_07_backend_evidence_only and
    inv_q04_08_release_rejects_dirty and
    inv_q04_09_quint_cap_l1

  // Non-vacuity reachability witness:
  // Quint registered & clamped from L3->L1, non-evidence gate receipt rejected,
  // NEEDS-RUN observed before full execution, and release Gate passed on a clean tree.
  val wit_q04_lifecycle: bool =
    saw_clamped_quint and
    saw_rejected_gate_kind and
    saw_needs_run and
    release_gate_passed

  // Negated witness for `quint run --invariant not_wit_q04_lifecycle` (expected [violation])
  val not_wit_q04_lifecycle: bool = not(wit_q04_lifecycle)
}
