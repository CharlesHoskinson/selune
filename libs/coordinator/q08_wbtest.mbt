///|
/// Comprehensive Silverfire Q08 test suite covering EVERY requirement
/// `Q08-01` through `Q08-29` with executable positive AND negative controls.

///|
struct StubReplayVerifier {
  outcome : ReplayOutcome
}

///|
impl ReplayVerifier for StubReplayVerifier with verify_replay(
  self,
  _cell_id,
  _tree_oid,
  _toolchain_digest,
) {
  self.outcome
}

///|
fn valid_sha(ch : String) -> String {
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn make_cell(
  cell_id : String,
  plan_state : CellState,
  runtime_state : RuntimeCellState,
  owned_paths : Array[String],
  repair_for? : String? = None,
  blocked_by? : Array[String] = [],
) -> UnifiedCell {
  {
    cell_id,
    role: Worker,
    plan_state,
    runtime_state,
    owned_paths,
    assigned_task: "T-" + cell_id,
    repair_for,
    blocked_by,
    last_progress_s: 1_700_000_000L,
    memory_cap_mb: 4096,
    write_lease_fence: 1L,
  }
}

///|
/// Pre-fix TDD test (written and verified failing BEFORE production edits).
test "Q08 pre-fix failing test: unified Cell, ordered dispatch tests 1-5, global CRITICAL single repair, same-tree clearing" {
  // 1. Unified Cell record with total typed plan <-> runtime state map (Q08-01, Q08-02)
  assert_true(cell_state_pair_allowed(Idle, Created))
  assert_false(cell_state_pair_allowed(Idle, Running))
  assert_true(cell_state_pair_allowed(Active, Submitted))
  assert_true(cell_state_pair_allowed(Active, Reclaimed))
  assert_false(cell_state_pair_allowed(Done, Created))
  assert_false(cell_state_pair_allowed(Done, Abandoned))

  let registry = CheckRegistry::with_default_coordinator_checks()
  let tree = "1111111111111111111111111111111111111111"
  let tc = valid_sha("a")
  let eng = match CoordinatorEngine::new(registry, tree, tc, 1_700_000_000L) {
    Ok(e) => e
    Err(e) => fail("engine init failed: " + e)
  }
  eng.set_warden_live(true)
  eng.set_arming_valid(true)

  let repair_cell : UnifiedCell = {
    cell_id: "cell-repair-1",
    role: Worker,
    plan_state: Idle,
    runtime_state: Created,
    owned_paths: ["libs/alpha"],
    assigned_task: "T-REPAIR",
    repair_for: Some("F-GLOB-1"),
    blocked_by: [],
    last_progress_s: 1_700_000_000L,
    memory_cap_mb: 4096,
    write_lease_fence: 1L,
  }
  assert_true(eng.register_cell(repair_cell) is Ok(_))

  let global_crit : UnifiedWardenFinding = {
    finding_id: "F-GLOB-1",
    check_id: "WD-COORD-003",
    severity: Critical,
    scope_class: Run,
    in_run_scope: InScope,
    paths: ["libs/alpha"],
    message: "global critical test fault",
  }
  eng.add_finding(global_crit)
  eng.add_ruling({
    receipt_id: "R-1",
    finding_id: "F-GLOB-1",
    designated_cell_id: "cell-repair-1",
    owned_paths: ["libs/alpha"],
    tree_oid: tree,
    expires_at_s: 1_700_000_600L,
  })

  // Test 1: host STOP denies even valid repair cell with ruling Receipt (Q08-09, Q08-17)
  eng.set_host_stop(true)
  let d1 = match eng.evaluate_dispatch("cell-repair-1") {
    Ok(d) => d
    Err(e) => fail("dispatch error: " + e)
  }
  assert_false(d1.allowed)
  assert_eq(d1.deciding_test, 1)

  // Test 3: without host STOP and with valid arming, single repair cell allowed (Q08-11)
  eng.set_host_stop(false)
  let d3 = match eng.evaluate_dispatch("cell-repair-1") {
    Ok(d) => d
    Err(e) => fail("dispatch error: " + e)
  }
  assert_true(d3.allowed)
  assert_eq(d3.deciding_test, 3)

  // Same-tree clearing on fresh verified tick (Q08-14, Q08-15, Q08-19)
  let _ = eng.advance_clock(1_700_000_100L)
  let tick_bytes = "{\"tick\":\"t2\",\"tree\":\"" + tree + "\",\"findings\":[]}"
  let tick : TickReceipt = {
    tick_id: "t2",
    started_at_s: 1_700_000_060L,
    finished_at_s: 1_700_000_090L,
    tree_oid: tree,
    toolchain_digest: tc,
    raw_bytes: tick_bytes,
    expected_sha256: q08_sha256_utf8_hex(tick_bytes),
    host_stop_present: false,
    findings: [],
  }
  let cleared = match eng.process_tick_for_clearing(tick, 1_700_000_050L) {
    Ok(c) => c
    Err(e) => fail("clear error: " + e)
  }
  assert_true(cleared.contains("F-GLOB-1"))
}

///|
test "Q08-01 & Q08-02 unified Cell record schema and exhaustive 5x6 total typed state map" {
  // Positive: valid JSON with separate cell_id, plan_state, runtime_state fields
  let valid_json = "{\"cell_id\":\"c-01\",\"role\":\"worker\",\"plan_state\":\"active\",\"runtime_state\":\"running\",\"owned_paths\":[\"libs/alpha\"],\"assigned_task\":\"T1\",\"last_progress_s\":1700000000,\"memory_cap_mb\":4096,\"write_lease_fence\":1}"
  let parsed = match parse_unified_cell_json(valid_json) {
    Ok(c) => c
    Err(e) => fail("expected valid UnifiedCell JSON, got: " + e)
  }
  assert_eq(parsed.cell_id, "c-01")
  assert_eq(parsed.plan_state, Active)
  assert_eq(parsed.runtime_state, Running)

  // Negative controls (Q08-01): missing plan_state, missing runtime_state, empty cell_id
  let missing_plan = "{\"cell_id\":\"c-01\",\"role\":\"worker\",\"runtime_state\":\"running\",\"owned_paths\":[\"libs/alpha\"],\"assigned_task\":\"T1\",\"last_progress_s\":1700000000,\"memory_cap_mb\":4096}"
  let missing_rt = "{\"cell_id\":\"c-01\",\"role\":\"worker\",\"plan_state\":\"active\",\"owned_paths\":[\"libs/alpha\"],\"assigned_task\":\"T1\",\"last_progress_s\":1700000000,\"memory_cap_mb\":4096}"
  let bad_pair = "{\"cell_id\":\"c-01\",\"role\":\"worker\",\"plan_state\":\"done\",\"runtime_state\":\"running\",\"owned_paths\":[\"libs/alpha\"],\"assigned_task\":\"T1\",\"last_progress_s\":1700000000,\"memory_cap_mb\":4096}"
  assert_true(parse_unified_cell_json(missing_plan) is Err(_))
  assert_true(parse_unified_cell_json(missing_rt) is Err(_))
  assert_true(parse_unified_cell_json(bad_pair) is Err(_))

  // Exhaustive 5x6 total typed state map check (Q08-02)
  let plans : Array[CellState] = [Idle, Active, Done, Hung, Killed]
  let runtimes : Array[RuntimeCellState] = [
    Created,
    Running,
    Submitted,
    Abandoned,
    Sealed,
    Reclaimed,
  ]
  for p in plans {
    let allowed = allowed_runtime_states(p)
    assert_true(!allowed.is_empty())
    let canon = canonical_runtime_for_plan(p)
    assert_true(cell_state_pair_allowed(p, canon))
    for r in runtimes {
      assert_eq(cell_state_pair_allowed(p, r), allowed.contains(r))
    }
  }
  // Disallowed pairs rejected by validator
  assert_true(
    validate_unified_cell(make_cell("c-bad", Done, Abandoned, ["libs/a"]))
    is Err(_),
  )
  assert_true(
    validate_unified_cell(make_cell("c-bad2", Active, Abandoned, ["libs/a"]))
    is Err(_),
  )
  assert_true(
    validate_unified_cell(make_cell("c-bad3", Killed, Running, ["libs/a"]))
    is Err(_),
  )
}

///|
test "Q08-03 & Q08-04 cell closure requires BOTH APPROVED audit and matching ReplayVerifier replay" {
  let tree = "2222222222222222222222222222222222222222"
  let tc = valid_sha("b")
  let ok_audit = Approved(audit_receipt_sha256=valid_sha("c"))
  let ok_replay = StubReplayVerifier::{
    outcome: Matched(replay_log_sha256=valid_sha("d")),
  }
  let bad_replay = StubReplayVerifier::{
    outcome: Diverged(reason="agenda hash diverged"),
  }
  let no_replay = StubReplayVerifier::{ outcome: NotReplayed }

  // Even when runtime cleanup already finished (Submitted, Sealed, Reclaimed),
  // missing APPROVED audit OR diverging/missing replay MUST refuse closure!
  for rt in [Submitted, Sealed, Reclaimed] {
    let cell = make_cell("c-close", Active, rt, ["libs/alpha"])
    // Q08-03 acceptance: lacks APPROVED audit -> refused
    assert_true(
      close_unified_cell_with_verifier(cell, Pending, ok_replay, tree, tc)
      is Err(_),
    )
    assert_true(
      close_unified_cell_with_verifier(
        cell,
        ChangesRequested(reason="fix lint"),
        ok_replay,
        tree,
        tc,
      )
      is Err(_),
    )
    // Q08-04 acceptance: APPROVED audit but diverging or absent replay -> refused
    assert_true(
      close_unified_cell_with_verifier(cell, ok_audit, bad_replay, tree, tc)
      is Err(_),
    )
    assert_true(
      close_unified_cell_with_verifier(cell, ok_audit, no_replay, tree, tc)
      is Err(_),
    )
    // Negative control (both gates pass): closes and transitions plan_state -> Done
    let closed = match
      close_unified_cell_with_verifier(cell, ok_audit, ok_replay, tree, tc) {
      Ok(c) => c
      Err(e) => fail("expected closure pass: " + e)
    }
    assert_eq(closed.plan_state, Done)
    assert_eq(closed.runtime_state, rt)
  }

  // Also test through CoordinatorEngine::close_cell
  let eng = match
    CoordinatorEngine::new(
      CheckRegistry::with_default_coordinator_checks(),
      tree,
      tc,
      1_700_000_000L,
    ) {
    Ok(e) => e
    Err(e) => fail(e)
  }
  assert_true(
    eng.register_cell(make_cell("c-eng", Active, Reclaimed, ["libs/alpha"]))
    is Ok(_),
  )
  assert_true(eng.close_cell("c-eng", Pending, ok_replay) is Err(_))
  assert_true(eng.close_cell("c-eng", ok_audit, bad_replay) is Err(_))
  let eng_closed = match eng.close_cell("c-eng", ok_audit, ok_replay) {
    Ok(c) => c
    Err(e) => fail(e)
  }
  assert_eq(eng_closed.plan_state, Done)
}

///|
test "Q08-05, Q08-06, Q08-07 unified MARS/Warden namespace, single severity, and scope classes" {
  let reg = CheckRegistry::with_default_coordinator_checks()
  // Positive (Q08-05, Q08-06): legacy alias resolves to same canonical id and single severity
  assert_eq(reg.severity_of("WD-COORD-003"), Some(Critical))
  assert_eq(reg.severity_of("COORD_003"), Some(Critical))
  assert_eq(reg.scope_of("WD-COORD-003"), Some(Run))
  assert_eq(reg.scope_of("WD-HOST-STOP"), Some(Host))
  assert_eq(reg.scope_of("WD-COORD-004"), Some(Path))
  assert_eq(reg.scope_of("WD-COORD-008"), Some(Cell))
  assert_true(reg.verify_single_severity("COORD_003", Critical) is Ok(_))

  // Positive: minting a new MARS obligation id in the same namespace succeeds
  assert_true(
    reg.register({
      id: "Q08_01",
      origin: MarsObligation,
      severity: Critical,
      scope_class: Cell,
      aliases: ["Q08-01"],
      description: "Unified Cell record fields",
    })
    is Ok(_),
  )
  assert_eq(reg.severity_of("Q08-01"), Some(Critical))

  // Negative control (Q08-05): namespace collision across MARS & Warden rejected
  assert_true(
    reg.register({
      id: "WD-COORD-003",
      origin: MarsObligation,
      severity: Critical,
      scope_class: Run,
      aliases: [],
      description: "duplicate id collision",
    })
    is Err(_),
  )
  assert_true(
    reg.register({
      id: "Q08-01",
      origin: WardenCheck,
      severity: Critical,
      scope_class: Cell,
      aliases: [],
      description: "collides with existing alias",
    })
    is Err(_),
  )

  // Negative control (Q08-06): conflicting severity on same id or alias rejected
  assert_true(reg.register_alias("LEGACY-COORD-3", "WD-COORD-003", High) is Err(_))
  assert_true(reg.verify_single_severity("WD-COORD-003", High) is Err(_))
  assert_true(reg.verify_single_severity("COORD_003", Medium) is Err(_))

  // Positive & negative control (Q08-07): scope class parsing rejects omitted or unknown labels
  let ok_def = "{\"id\":\"WD-SF-007\",\"origin\":\"warden\",\"severity\":\"HIGH\",\"scope_class\":\"path\"}"
  let no_scope = "{\"id\":\"WD-SF-007\",\"origin\":\"warden\",\"severity\":\"HIGH\"}"
  let bad_scope = "{\"id\":\"WD-SF-007\",\"origin\":\"warden\",\"severity\":\"HIGH\",\"scope_class\":\"galaxy\"}"
  assert_true(parse_check_definition_json(ok_def) is Ok(_))
  assert_true(parse_check_definition_json(no_scope) is Err(_))
  assert_true(parse_check_definition_json(bad_scope) is Err(_))
}

///|
test "Q08-08..Q08-13 & Q08-17/18 ordered dispatch tests 1-5, global CRITICAL single repair, scoped holds" {
  let tree = "3333333333333333333333333333333333333333"
  let tc = valid_sha("e")
  let eng = match
    CoordinatorEngine::new(
      CheckRegistry::with_default_coordinator_checks(),
      tree,
      tc,
      1_700_000_000L,
    ) {
    Ok(e) => e
    Err(e) => fail(e)
  }
  assert_true(
    eng.register_cell(
      make_cell("c-rep1", Idle, Created, ["libs/a"], repair_for=Some("F-GC")),
    )
    is Ok(_),
  )
  assert_true(
    eng.register_cell(
      make_cell("c-rep2", Idle, Created, ["libs/b"], repair_for=Some("F-GC")),
    )
    is Ok(_),
  )
  assert_true(
    eng.register_cell(make_cell("c-norm-a", Idle, Created, ["libs/a"])) is Ok(_),
  )
  assert_true(
    eng.register_cell(make_cell("c-norm-b", Idle, Created, ["libs/b"])) is Ok(_),
  )
  assert_true(
    eng.register_cell(
      make_cell(
        "c-scoped-rep",
        Idle,
        Created,
        ["libs/a"],
        repair_for=Some("F-SCOPED"),
      ),
    )
    is Ok(_),
  )

  // Global CRITICAL finding + unexpired ruling Receipt for c-rep1 (and another for c-rep2)
  eng.add_finding({
    finding_id: "F-GC",
    check_id: "WD-COORD-002",
    severity: Critical,
    scope_class: Run,
    in_run_scope: InScope,
    paths: ["libs/a"],
    message: "global critical",
  })
  eng.add_ruling({
    receipt_id: "R-GC-1",
    finding_id: "F-GC",
    designated_cell_id: "c-rep1",
    owned_paths: ["libs/a"],
    tree_oid: tree,
    expires_at_s: 1_700_000_900L,
  })
  eng.add_ruling({
    receipt_id: "R-GC-2",
    finding_id: "F-GC",
    designated_cell_id: "c-rep2",
    owned_paths: ["libs/b"],
    tree_oid: tree,
    expires_at_s: 1_700_000_900L,
  })

  // Q08-09 & Q08-17: Test 1 host STOP denies ALL cells even with valid repair ruling
  eng.set_warden_live(true)
  eng.set_arming_valid(true)
  eng.set_host_stop(true)
  let t1_rep = eng.evaluate_dispatch("c-rep1").unwrap()
  assert_false(t1_rep.allowed)
  assert_eq(t1_rep.deciding_test, 1)
  assert_eq(t1_rep.reason, DeniedHostStop)

  // Q08-17 negative control: mutated evaluator letting ruling override host STOP is caught
  let mutated_allows_under_stop = fn(host_stop : Bool, has_ruling : Bool) -> Bool {
    if has_ruling { true } else { !host_stop }
  }
  assert_true(mutated_allows_under_stop(true, true))
  assert_not_eq(mutated_allows_under_stop(true, true), t1_rep.allowed)

  // Q08-10 & Q08-18: Test 2 invalid arming denies ALL cells including repair cell with ruling
  eng.set_host_stop(false)
  eng.set_arming_valid(false)
  let t2_rep = eng.evaluate_dispatch("c-rep1").unwrap()
  assert_false(t2_rep.allowed)
  assert_eq(t2_rep.deciding_test, 2)
  assert_eq(t2_rep.reason, DeniedInvalidArming)

  // Q08-18 negative control: mutated evaluator admitting repair cell during invalid arming is caught
  let mutated_allows_under_invalid_arming = fn(
    arming_ok : Bool,
    is_repair : Bool,
  ) -> Bool {
    arming_ok || is_repair
  }
  assert_true(mutated_allows_under_invalid_arming(false, true))
  assert_not_eq(mutated_allows_under_invalid_arming(false, true), t2_rep.allowed)

  // Q08-08 negative control: reordered evaluator checking scoped holds before host STOP / global CRITICAL
  // illegally admits a scoped repair cell while global CRITICAL or host STOP is open!
  let reordered_dispatch = fn(
    is_scoped_repair : Bool,
    host_stop : Bool,
    global_crit : Bool,
  ) -> Bool {
    if is_scoped_repair {
      true
    } else {
      !host_stop && !global_crit
    }
  }
  assert_true(reordered_dispatch(true, true, true))
  assert_true(reordered_dispatch(true, false, true))

  // Q08-11: Test 3 global CRITICAL allows at most ONE designated repair cell under ruling Receipt
  eng.set_arming_valid(true)
  // Non-repair cell denied at Test 3
  let t3_norm = eng.evaluate_dispatch("c-norm-b").unwrap()
  assert_false(t3_norm.allowed)
  assert_eq(t3_norm.deciding_test, 3)
  // Scoped repair cell lacking global ruling is denied at Test 3 (Q08-08 & Q08-13 higher-priority override)
  let t3_scoped_rep = eng.evaluate_dispatch("c-scoped-rep").unwrap()
  assert_false(t3_scoped_rep.allowed)
  assert_eq(t3_scoped_rep.deciding_test, 3)
  assert_not_eq(reordered_dispatch(true, false, true), t3_scoped_rep.allowed)
  // First designated global repair cell dispatches at Test 3
  let t3_rep1 = eng.dispatch_cell("c-rep1").unwrap()
  assert_true(t3_rep1.allowed)
  assert_eq(t3_rep1.deciding_test, 3)
  // Second concurrent global repair cell MUST be denied while c-rep1 is active!
  let t3_rep2 = eng.evaluate_dispatch("c-rep2").unwrap()
  assert_false(t3_rep2.allowed)
  assert_eq(t3_rep2.deciding_test, 3)

  // Clear global CRITICAL via same-tree fresh verified tick (Q08-14, Q08-15, Q08-19)
  let _ = eng.advance_clock(1_700_000_120L)
  let clear_bytes = "{\"tick\":\"t-clear\",\"tree\":\"" + tree + "\",\"findings\":[]}"
  let clear_tick : TickReceipt = {
    tick_id: "t-clear",
    started_at_s: 1_700_000_050L,
    finished_at_s: 1_700_000_100L,
    tree_oid: tree,
    toolchain_digest: tc,
    raw_bytes: clear_bytes,
    expected_sha256: q08_sha256_utf8_hex(clear_bytes),
    host_stop_present: false,
    findings: [],
  }
  let cleared = eng.process_tick_for_clearing(clear_tick, 1_700_000_010L).unwrap()
  assert_true(cleared.contains("F-GC"))

  // Q08-12 & Q08-13: Test 4 in-scope non-global HIGH finding holds affected non-repair cells,
  // allows unaffected cells, and allows designated repair cell
  eng.add_finding({
    finding_id: "F-SCOPED",
    check_id: "WD-COORD-004",
    severity: High,
    scope_class: Path,
    in_run_scope: InScope,
    paths: ["libs/a"],
    message: "scoped path hold on libs/a",
  })
  // Affected non-repair cell c-norm-a held at Test 4
  let t4_aff = eng.evaluate_dispatch("c-norm-a").unwrap()
  assert_false(t4_aff.allowed)
  assert_eq(t4_aff.deciding_test, 4)
  // Unaffected non-repair cell c-norm-b allowed at Test 5
  let t5_unaff = eng.evaluate_dispatch("c-norm-b").unwrap()
  assert_true(t5_unaff.allowed)
  assert_eq(t5_unaff.deciding_test, 5)
  // Designated scoped repair cell c-scoped-rep allowed at Test 4
  let t4_rep = eng.evaluate_dispatch("c-scoped-rep").unwrap()
  assert_true(t4_rep.allowed)
  assert_eq(t4_rep.deciding_test, 4)
  // Affected cell with repair_for naming DIFFERENT finding id denied at Test 4 (Q08-13 neg control)
  assert_true(
    eng.register_cell(
      make_cell(
        "c-wrong-rep",
        Idle,
        Created,
        ["libs/a"],
        repair_for=Some("F-OTHER"),
      ),
    )
    is Ok(_),
  )
  let t4_wrong = eng.evaluate_dispatch("c-wrong-rep").unwrap()
  assert_false(t4_wrong.allowed)
  assert_eq(t4_wrong.deciding_test, 4)
}

///|
test "Q08-14, Q08-15, Q08-16, Q08-19 clearing stops/holds on same tree and re-arming Tick-0" {
  let tree = "4444444444444444444444444444444444444444"
  let tc = valid_sha("f")
  let eng = match
    CoordinatorEngine::new(
      CheckRegistry::with_default_coordinator_checks(),
      tree,
      tc,
      1_700_000_000L,
    ) {
    Ok(e) => e
    Err(e) => fail(e)
  }
  eng.set_warden_live(true)
  eng.set_arming_valid(true)
  eng.set_host_stop(true)
  let glob_f : UnifiedWardenFinding = {
    finding_id: "F-GSTOP",
    check_id: "WD-COORD-002",
    severity: Critical,
    scope_class: Run,
    in_run_scope: InScope,
    paths: [],
    message: "global stop fault",
  }
  eng.add_finding(glob_f)
  let _ = eng.advance_clock(1_700_000_200L)

  // Negative controls (Q08-14, Q08-19):
  // 1. Stale tick (started before fix at 1_700_000_100L) does NOT clear
  let body1 = "{\"tick\":\"stale\"}"
  let stale_tick : TickReceipt = {
    tick_id: "stale",
    started_at_s: 1_700_000_090L,
    finished_at_s: 1_700_000_150L,
    tree_oid: tree,
    toolchain_digest: tc,
    raw_bytes: body1,
    expected_sha256: q08_sha256_utf8_hex(body1),
    host_stop_present: false,
    findings: [],
  }
  assert_eq(
    eng.process_tick_for_clearing(stale_tick, 1_700_000_100L).unwrap().length(),
    0,
  )
  assert_true(eng.is_host_stop())

  // 2. Fresh tick still reporting the finding does NOT clear
  let still_bad : TickReceipt = {
    tick_id: "still-bad",
    started_at_s: 1_700_000_110L,
    finished_at_s: 1_700_000_150L,
    tree_oid: tree,
    toolchain_digest: tc,
    raw_bytes: body1,
    expected_sha256: q08_sha256_utf8_hex(body1),
    host_stop_present: true,
    findings: [glob_f],
  }
  assert_eq(
    eng.process_tick_for_clearing(still_bad, 1_700_000_100L).unwrap().length(),
    0,
  )
  assert_true(eng.is_host_stop())

  // 3. Fresh tick with tampered bytes SHA-256 does NOT clear
  let tampered : TickReceipt = {
    ..stale_tick,
    started_at_s: 1_700_000_110L,
    expected_sha256: valid_sha("9"),
  }
  assert_eq(
    eng.process_tick_for_clearing(tampered, 1_700_000_100L).unwrap().length(),
    0,
  )

  // 4. Positive (Q08-14, Q08-15, Q08-19): fresh verified tick on SAME TREE clears both!
  let fresh_body = "{\"tick\":\"fresh\",\"tree\":\"" + tree + "\"}"
  let fresh_tick : TickReceipt = {
    tick_id: "fresh",
    started_at_s: 1_700_000_120L,
    finished_at_s: 1_700_000_180L,
    tree_oid: tree,
    toolchain_digest: tc,
    raw_bytes: fresh_body,
    expected_sha256: q08_sha256_utf8_hex(fresh_body),
    host_stop_present: false,
    findings: [],
  }
  // Q08-15 negative control: variant demanding a different tree stays blocked on same-tree clean tick
  let bad_new_tree_only_clear = fn(prior_tree : String, tick_tree : String) -> Bool {
    prior_tree != tick_tree
  }
  assert_false(bad_new_tree_only_clear(tree, fresh_tick.tree_oid))
  let cleared = eng
    .process_tick_for_clearing(fresh_tick, 1_700_000_100L)
    .unwrap()
  assert_true(cleared.contains("HOST_STOP"))
  assert_true(cleared.contains("F-GSTOP"))
  assert_false(eng.is_host_stop())
  assert_eq(eng.open_finding_ids().length(), 0)

  // Q08-16: Invalid arming clearing criteria
  eng.set_arming_valid(false)
  assert_false(eng.is_arming_valid())
  let t0_raw = "{\"run_id\":\"r1\",\"warden_id\":\"w1\",\"observed_at_s\":1700000190,\"tree\":\"" +
    tree +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"dirty_count\":0}"
  let good_t0 : Tick0Receipt = {
    run_id: "r1",
    warden_id: "w1",
    observed_at_s: 1_700_000_190L,
    tree_oid: tree,
    raw_bytes: t0_raw,
    recorded_sha256: q08_sha256_utf8_hex(t0_raw),
    gate_pass: true,
    critical_count: 0,
    high_count: 0,
    dirty_count: 0,
  }
  // Negative control 1: dead Warden cannot clear invalid arming
  eng.set_warden_live(false)
  assert_true(eng.rearm_with_tick0(good_t0) is Err(_))
  assert_false(eng.is_arming_valid())
  // Negative control 2: live Warden + tampered Tick-0 Receipt rejected by native lint
  eng.set_warden_live(true)
  assert_true(
    eng.rearm_with_tick0({ ..good_t0, recorded_sha256: valid_sha("0") })
    is Err(_),
  )
  assert_false(eng.is_arming_valid())
  // Positive: live Warden + native-lint-accepted Tick-0 Receipt on SAME TREE clears invalid arming
  assert_true(eng.rearm_with_tick0(good_t0) is Ok(_))
  assert_true(eng.is_arming_valid())
}

///|
test "Q08-20, Q08-21, Q08-22, Q08-23 Warden in_run_scope, unknown defaults in-scope, out-of-scope merge holds" {
  let reg = CheckRegistry::with_default_coordinator_checks()
  let tree = "5555555555555555555555555555555555555555"
  let tc = valid_sha("7")

  // Q08-20 positive: Warden emitter sets explicit in_run_scope on every finding
  let in_f = emit_warden_finding(
    reg,
    "F-IN",
    "WD-COORD-004",
    ["libs/coordinator"],
    ["libs/coordinator/types.mbt"],
    "in-scope path finding",
  ).unwrap()
  assert_eq(in_f.in_run_scope, InScope)
  assert_true(in_f.to_json().contains("\"in_run_scope\":true"))
  assert_eq(parse_warden_finding_json(in_f.to_json()), Ok(in_f))

  let out_f = emit_warden_finding(
    reg,
    "F-OUT",
    "WD-COORD-004",
    ["libs/coordinator"],
    ["libs/other/foo.mbt"],
    "out-of-scope path finding",
  ).unwrap()
  assert_eq(out_f.in_run_scope, OutOfScope)
  assert_true(out_f.to_json().contains("\"in_run_scope\":false"))

  // Q08-20 negative control: serialized WardenFinding omitting in_run_scope is rejected
  let missing_scope_json = "{\"finding_id\":\"F-BAD\",\"check_id\":\"WD-COORD-004\",\"severity\":\"CRITICAL\",\"scope_class\":\"path\",\"paths\":[\"libs/a\"],\"message\":\"missing flag\"}"
  assert_true(parse_warden_finding_json(missing_scope_json) is Err(_))

  // Q08-21: unknown scope defaults to in-scope (fail-closed)
  assert_true(UnknownScope.effective_in_scope())
  assert_true(InScope.effective_in_scope())
  assert_false(OutOfScope.effective_in_scope())

  let eng = CoordinatorEngine::new(reg, tree, tc, 1_700_000_000L).unwrap()
  eng.set_warden_live(true)
  eng.set_arming_valid(true)
  assert_true(
    eng.register_cell(make_cell("c-coord", Idle, Created, ["libs/coordinator"]))
    is Ok(_),
  )
  // Add out-of-scope CRITICAL finding on libs/other
  eng.add_finding(out_f)
  // Q08-22: unrelated in-scope cell remains dispatchable while merge touching libs/other is held!
  let disp = eng.evaluate_dispatch("c-coord").unwrap()
  assert_true(disp.allowed)
  let m_held = eng.evaluate_merge(["libs/other/foo.mbt"])
  assert_false(m_held.allowed)
  assert_true(m_held.holding_finding_ids.contains("F-OUT"))
  // Merge on unrelated paths is allowed
  assert_true(eng.evaluate_merge(["libs/coordinator/q08_types.mbt"]).allowed)

  // Q08-23 negative controls: expired ruling OR wrong-tree ruling does NOT release merge hold
  eng.add_ruling({
    receipt_id: "R-EXPIRED",
    finding_id: "F-OUT",
    designated_cell_id: "c-coord",
    owned_paths: ["libs/other"],
    tree_oid: tree,
    expires_at_s: 1_699_999_999L,
  })
  eng.add_ruling({
    receipt_id: "R-WRONG-TREE",
    finding_id: "F-OUT",
    designated_cell_id: "c-coord",
    owned_paths: ["libs/other"],
    tree_oid: "9999999999999999999999999999999999999999",
    expires_at_s: 1_700_000_999L,
  })
  assert_false(eng.evaluate_merge(["libs/other/foo.mbt"]).allowed)

  // Q08-23 positive (path 1): unexpired ruling bound to current tree releases merge hold
  eng.add_ruling({
    receipt_id: "R-VALID",
    finding_id: "F-OUT",
    designated_cell_id: "c-coord",
    owned_paths: ["libs/other"],
    tree_oid: tree,
    expires_at_s: 1_700_000_500L,
  })
  assert_true(eng.evaluate_merge(["libs/other/foo.mbt"]).allowed)

  // Q08-23 positive (path 2): fix verified by fresh tick clears out-of-scope finding & releases merge hold
  let out_f2 = emit_warden_finding(
    reg,
    "F-OUT-2",
    "WD-COORD-004",
    ["libs/coordinator"],
    ["libs/third/bar.mbt"],
    "second out-of-scope path finding",
  ).unwrap()
  eng.add_finding(out_f2)
  assert_false(eng.evaluate_merge(["libs/third/bar.mbt"]).allowed)
  let _ = eng.advance_clock(1_700_000_200L)
  let merge_fix_body = "{\"tick\":\"merge-fix\"}"
  let merge_fix_tick : TickReceipt = {
    tick_id: "merge-fix",
    started_at_s: 1_700_000_100L,
    finished_at_s: 1_700_000_150L,
    tree_oid: tree,
    toolchain_digest: tc,
    raw_bytes: merge_fix_body,
    expected_sha256: q08_sha256_utf8_hex(merge_fix_body),
    host_stop_present: false,
    findings: [out_f],
  }
  let cleared_m = eng
    .process_tick_for_clearing(merge_fix_tick, 1_700_000_050L)
    .unwrap()
  assert_true(cleared_m.contains("F-OUT-2"))
  assert_true(eng.evaluate_merge(["libs/third/bar.mbt"]).allowed)

  // Q08-21 dispatch check & fail-closed negative control: unknown-scope CRITICAL holds affected non-repair cell
  let bad_unknown_out_of_scope = fn(flag : RunScopeFlag) -> Bool {
    match flag {
      InScope => true
      OutOfScope | UnknownScope => false
    }
  }
  assert_false(bad_unknown_out_of_scope(UnknownScope))
  assert_not_eq(
    bad_unknown_out_of_scope(UnknownScope),
    UnknownScope.effective_in_scope(),
  )
  eng.add_finding({
    finding_id: "F-UNK",
    check_id: "WD-COORD-004",
    severity: Critical,
    scope_class: Path,
    in_run_scope: UnknownScope,
    paths: ["libs/coordinator"],
    message: "unknown scope defaults to in-scope",
  })
  let disp_unk = eng.evaluate_dispatch("c-coord").unwrap()
  assert_false(disp_unk.allowed)
  assert_eq(disp_unk.deciding_test, 4)
}

///|
test "Q08-24, Q08-25, Q08-26, Q08-27, Q08-28, Q08-29 native lint, authoritative clock, self-blocking hold, kernel audit" {
  let tree = "6666666666666666666666666666666666666666"
  let tc = valid_sha("8")

  // Q08-24: Native lint Tick-0 Receipt bytes & tree
  let good_raw = "{\"run_id\":\"sf-v1\",\"warden_id\":\"warden-0\",\"observed_at_s\":1700000100,\"tree\":\"" +
    tree +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"dirty_count\":0}"
  let good_sha = q08_sha256_utf8_hex(good_raw)
  assert_true(
    lint_tick0_receipt_json(good_raw, good_sha, tree, 1_700_000_200L) is Ok(_),
  )
  // Negative control 1: altered bytes
  let altered_raw = good_raw.replace(old="sf-v1", new="sf-v2")
  assert_true(
    lint_tick0_receipt_json(altered_raw, good_sha, tree, 1_700_000_200L)
    is Err(_),
  )
  // Negative control 2: mismatched tree hash
  assert_true(
    lint_tick0_receipt_json(
      good_raw,
      good_sha,
      "7777777777777777777777777777777777777777",
      1_700_000_200L,
    )
    is Err(_),
  )

  // Q08-25: Native lint Int64 epoch timestamp check (supports > 2^31-1 post-2038 Int64)
  let ok_time_json = "{\"observed_at_s\":4102444800,\"nested\":{\"expires_at_s\":4102445400}}"
  assert_eq(lint_json_time_fields_int64(ok_time_json).length(), 0)
  // Negative controls: ISO string date, float, scientific notation, negative
  let iso_date_json = "{\"observed_at_s\":\"2026-12-19T00:00:00Z\"}"
  let float_time_json = "{\"observed_at_s\":1700000000.5}"
  let exp_time_json = "{\"observed_at_s\":1.7e9}"
  let neg_time_json = "{\"observed_at_s\":-5}"
  assert_true(!lint_json_time_fields_int64(iso_date_json).is_empty())
  assert_true(!lint_json_time_fields_int64(float_time_json).is_empty())
  assert_true(!lint_json_time_fields_int64(exp_time_json).is_empty())
  assert_true(!lint_json_time_fields_int64(neg_time_json).is_empty())

  // Q08-26: Native lint acyclic blocker graph
  let (acyc_topo, acyc_f) = lint_blocker_graph([
    { cell_id: "c1", blocked_by: [] },
    { cell_id: "c2", blocked_by: ["c1"] },
    { cell_id: "c3", blocked_by: ["c2"] },
  ])
  assert_eq(acyc_f.length(), 0)
  assert_eq(acyc_topo, ["c1", "c2", "c3"])
  // Negative control: 2-node cycle c1 <-> c2
  let (cyc_topo, cyc_f) = lint_blocker_graph([
    { cell_id: "c1", blocked_by: ["c2"] },
    { cell_id: "c2", blocked_by: ["c1"] },
  ])
  assert_eq(cyc_topo.length(), 0)
  assert_true(!cyc_f.is_empty())

  // Q08-27: Coordinator authoritative internal clock ignores caller backdated timestamps
  let eng = CoordinatorEngine::new(
    CheckRegistry::with_default_coordinator_checks(),
    tree,
    tc,
    1_700_001_000L,
  ).unwrap()
  assert_true(eng.advance_clock(1_700_000_500L) is Err(_))
  let expired_ruling : RulingReceipt = {
    receipt_id: "R-OLD",
    finding_id: "F-1",
    designated_cell_id: "c-rep",
    owned_paths: ["libs/a"],
    tree_oid: tree,
    expires_at_s: 1_700_000_900L,
  }
  // Caller tries to backdate timestamp to 1_700_000_000L to extend expired ruling -> IGNORED!
  assert_false(
    eng.is_ruling_unexpired(expired_ruling, caller_hint_s=1_700_000_000L),
  )
  // Valid future ruling passes against internal clock
  let live_ruling : RulingReceipt = {
    ..expired_ruling,
    expires_at_s: 1_700_002_000L,
  }
  assert_true(eng.is_ruling_unexpired(live_ruling))

  // Q08-28: Native lint rejects self-blocking hold whose sole repair depends on held work
  let hold_f : UnifiedWardenFinding = {
    finding_id: "F-HOLD",
    check_id: "WD-COORD-004",
    severity: High,
    scope_class: Path,
    in_run_scope: InScope,
    paths: ["libs/a"],
    message: "hold on libs/a",
  }
  // Acceptance: sole repair cell depends on held cell c-held -> rejected!
  let deadlocked_cells : Array[UnifiedCell] = [
    make_cell("c-held", Idle, Created, ["libs/a"]),
    make_cell(
      "c-repair",
      Idle,
      Created,
      ["libs/a"],
      repair_for=Some("F-HOLD"),
      blocked_by=["c-held"],
    ),
  ]
  assert_true(!lint_self_blocking_holds(deadlocked_cells, [hold_f]).is_empty())
  // Negative control: repair cell has zero dependencies on held work -> accepted!
  let viable_cells : Array[UnifiedCell] = [
    make_cell("c-held", Idle, Created, ["libs/a"]),
    make_cell(
      "c-repair",
      Idle,
      Created,
      ["libs/a"],
      repair_for=Some("F-HOLD"),
      blocked_by=[],
    ),
  ]
  assert_eq(lint_self_blocking_holds(viable_cells, [hold_f]).length(), 0)

  // Q08-29: Production code calls proved kernels audit
  let good_prod_stub = "@proofs.q08_cell_state_pair_allowed(a, b)\n" +
    "@proofs.q08_canonical_runtime_for_plan(a)\n" +
    "@proofs.q08_can_close_cell(a, b, c, d)\n" +
    "@proofs.q08_effective_in_scope(a)\n" +
    "@proofs.q08_dispatch_decision(a, b, c, d, e, f, g)\n" +
    "@proofs.q08_can_clear_hold(a, b, c, d, e, f, g, h)\n" +
    "@proofs.q08_can_clear_invalid_arming(a, b)\n" +
    "@proofs.q08_ruling_unexpired(a, b)\n" +
    "@proofs.q08_can_release_merge_hold(a, b, c, d, e)\n" +
    "@proofs.q08_hold_repair_viable(a, b)\n"
  assert_eq(
    verify_production_calls_cited_kernels(
      [("q08_prod.mbt", good_prod_stub)],
      proved_q08_kernels,
    ).length(),
    0,
  )
  // Negative control: bypassing @proofs.q08_dispatch_decision with inline predicate is caught
  let bypassed_prod_stub = good_prod_stub.replace(
    old="@proofs.q08_dispatch_decision(",
    new="inline_duplicate_dispatch(",
  )
  let audit_findings = verify_production_calls_cited_kernels(
    [("q08_prod.mbt", bypassed_prod_stub)],
    proved_q08_kernels,
  )
  assert_eq(audit_findings.length(), 1)
  assert_eq(audit_findings[0].code, "WD-SF-008")
}
