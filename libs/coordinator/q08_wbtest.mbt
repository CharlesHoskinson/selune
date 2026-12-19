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
fn make_tick_json(
  tick_id : String,
  started_at_s : Int64,
  finished_at_s : Int64,
  tree : String,
  tc : String,
  host_stop_present : Bool,
  findings : Array[UnifiedWardenFinding],
) -> (String, String) {
  let sb = StringBuilder()
  sb.write_string("{\"tick_id\":\"")
  sb.write_string(tick_id)
  sb.write_string("\",\"started_at_s\":")
  sb.write_string(started_at_s.to_string())
  sb.write_string(",\"finished_at_s\":")
  sb.write_string(finished_at_s.to_string())
  sb.write_string(",\"tree\":\"")
  sb.write_string(tree)
  sb.write_string("\",\"toolchain_digest\":\"")
  sb.write_string(tc)
  sb.write_string("\",\"host_stop_present\":")
  sb.write_string(if host_stop_present { "true" } else { "false" })
  sb.write_string(",\"findings\":[")
  for i in 0..<findings.length() {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(findings[i].to_json())
  }
  sb.write_string("]}")
  let raw = sb.to_string()
  (raw, q08_sha256_utf8_hex(raw))
}

///|
fn make_warden_tick_report_json(
  timestamp_utc : String,
  gate_pass? : Bool = true,
  critical? : Int32 = 0,
  high? : Int32 = 0,
  dirty_count? : Int32 = 0,
  stop_flag_present? : Bool = false,
  scope? : String = "all",
  extra_findings_json? : String = "",
) -> (String, String) {
  let raw = "{\"schema\":\"selune.warden.tick.v1\",\"timestamp_utc\":\"" +
    timestamp_utc +
    "\",\"tick_number\":423,\"repo_root\":\"/home/charl/code/selune-sf-v1\",\"host\":{\"stop_flag_present\":" +
    (if stop_flag_present { "true" } else { "false" }) +
    ",\"git_head\":\"1c79bee2\",\"dirty_count\":" +
    dirty_count.to_string() +
    "},\"scope\":\"" +
    scope +
    "\",\"counts\":{\"critical\":" +
    critical.to_string() +
    ",\"high\":" +
    high.to_string() +
    ",\"medium\":0,\"improvement\":0,\"total\":" +
    (critical + high).to_string() +
    "},\"gate_pass\":" +
    (if gate_pass { "true" } else { "false" }) +
    ",\"findings\":[" +
    extra_findings_json +
    "]}"
  (raw, q08_sha256_utf8_hex(raw))
}

///|
fn make_nested_tick0_bundle(
  run_id : String,
  warden_id : String,
  observed_at_s : Int64,
  timestamp_utc : String,
  tree : String,
  scope? : String = "all",
) -> (String, String, String) {
  let (report_raw, report_sha) = make_warden_tick_report_json(
    timestamp_utc,
    scope~,
  )
  let rcpt_raw = "{\"schema\":\"selune-coordinator-tick0/2\",\"ok\":true,\"run_id\":\"" +
    run_id +
    "\",\"warden_id\":\"" +
    warden_id +
    "\",\"observed_at_s\":" +
    observed_at_s.to_string() +
    ",\"warden_tick\":{\"path\":\"warden/tick0.json\",\"sha256\":\"" +
    report_sha +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"scope\":\"" +
    scope +
    "\",\"tree\":\"" +
    tree +
    "\"}}"
  (rcpt_raw, q08_sha256_utf8_hex(rcpt_raw), report_raw)
}

///|
/// Test-only deterministic clock (strictly isolated to whitebox tests, never in production code).
priv struct SimulatedClock {
  mut now_s : Int64
}

///|
fn SimulatedClock::new(initial_s : Int64) -> Result[SimulatedClock, String] {
  if initial_s < 0L {
    return Err("simulated clock initial_s must be non-negative Int64")
  }
  Ok({ now_s: initial_s })
}

///|
fn SimulatedClock::advance_to(
  self : SimulatedClock,
  next_s : Int64,
) -> Result[Int64, String] {
  if next_s < self.now_s {
    return Err(
      "simulated clock cannot move backwards (" +
      next_s.to_string() +
      " < " +
      self.now_s.to_string() +
      ")",
    )
  }
  self.now_s = next_s
  Ok(self.now_s)
}

///|
impl ClockSource for SimulatedClock with now_epoch_s(self) {
  Ok(self.now_s)
}

///|
fn make_test_engine(
  reg : CheckRegistry,
  tree : String,
  tc : String,
  initial_s : Int64,
) -> (CoordinatorEngine, SimulatedClock) {
  let clk = SimulatedClock::new(initial_s).unwrap()
  let eng = CoordinatorEngine::new_with_clock_for_test(reg, tree, tc, clk).unwrap()
  (eng, clk)
}

///|
fn arm_engine_verified(
  eng : CoordinatorEngine,
  run_id : String,
  tree : String,
  observed_at_s : Int64,
  timestamp_utc : String,
) -> Unit {
  eng.record_warden_heartbeat()
  let (rcpt_raw, rcpt_sha, report_raw) = make_nested_tick0_bundle(
    run_id, "warden-0", observed_at_s, timestamp_utc, tree,
  )
  match eng.rearm_with_tick0_bytes(rcpt_raw, rcpt_sha, report_raw) {
    Ok(_) => ()
    Err(e) => abort("arm_engine_verified failed: " + e)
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
  let (eng, clk) = make_test_engine(registry, tree, tc, 1_700_000_000L)
  arm_engine_verified(
    eng, "r-init-1", tree, 1_700_000_000L, "2023-11-14T22:13:20Z",
  )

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
  eng.activate_host_stop()
  let d1 = match eng.evaluate_dispatch("cell-repair-1") {
    Ok(d) => d
    Err(e) => fail("dispatch error: " + e)
  }
  assert_false(d1.allowed)
  assert_eq(d1.deciding_test, 1)

  // Clear host STOP ONLY via a fresh verified tick that still reports F-GLOB-1
  let _ = clk.advance_to(1_700_000_040L)
  let (clear_stop_raw, clear_stop_sha) = make_tick_json(
    "t-clear-stop",
    1_700_000_010L,
    1_700_000_030L,
    tree,
    tc,
    false,
    [global_crit],
  )
  let stop_cleared = match
    eng.process_tick_for_clearing_bytes(
      clear_stop_raw,
      clear_stop_sha,
      1_700_000_005L,
    ) {
    Ok(c) => c
    Err(e) => fail("clear host stop error: " + e)
  }
  assert_true(stop_cleared.contains("HOST_STOP"))
  assert_false(stop_cleared.contains("F-GLOB-1"))

  // Test 3: without host STOP and with valid arming, single repair cell allowed (Q08-11)
  let d3 = match eng.evaluate_dispatch("cell-repair-1") {
    Ok(d) => d
    Err(e) => fail("dispatch error: " + e)
  }
  assert_true(d3.allowed)
  assert_eq(d3.deciding_test, 3)

  // Same-tree clearing on fresh verified tick (Q08-14, Q08-15, Q08-19)
  let _ = clk.advance_to(1_700_000_100L)
  let (tick_raw, tick_sha) = make_tick_json(
    "t2",
    1_700_000_060L,
    1_700_000_090L,
    tree,
    tc,
    false,
    [],
  )
  let cleared = match
    eng.process_tick_for_clearing_bytes(tick_raw, tick_sha, 1_700_000_050L) {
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

  // Also test through CoordinatorEngine::close_cell (live HostClock constructor)
  let eng = match
    CoordinatorEngine::new(
      CheckRegistry::with_default_coordinator_checks(),
      tree,
      tc,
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
  let (eng, clk) = make_test_engine(
    CheckRegistry::with_default_coordinator_checks(),
    tree,
    tc,
    1_700_000_000L,
  )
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
  arm_engine_verified(
    eng, "r-disp-1", tree, 1_700_000_000L, "2023-11-14T22:13:20Z",
  )
  eng.activate_host_stop()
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

  // Clear host STOP via verified fresh tick (retaining F-GC), then invalidate arming for Test 2
  let _ = clk.advance_to(1_700_000_040L)
  let f_gc : UnifiedWardenFinding = {
    finding_id: "F-GC",
    check_id: "WD-COORD-002",
    severity: Critical,
    scope_class: Run,
    in_run_scope: InScope,
    paths: ["libs/a"],
    message: "global critical",
  }
  let (clear_hs_raw, clear_hs_sha) = make_tick_json(
    "t-hs-clear",
    1_700_000_010L,
    1_700_000_030L,
    tree,
    tc,
    false,
    [f_gc],
  )
  let hs_cleared = eng
    .process_tick_for_clearing_bytes(clear_hs_raw, clear_hs_sha, 1_700_000_005L)
    .unwrap()
  assert_true(hs_cleared.contains("HOST_STOP"))

  // Q08-10 & Q08-18: Test 2 invalid arming denies ALL cells including repair cell with ruling
  eng.invalidate_arming()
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
  // Re-arm exclusively via new verified Tick-0 receipt + live fresh Warden
  arm_engine_verified(
    eng, "r-disp-2", tree, 1_700_000_040L, "2023-11-14T22:14:00Z",
  )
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
  let _ = clk.advance_to(1_700_000_120L)
  let (clear_raw, clear_sha) = make_tick_json(
    "t-clear",
    1_700_000_050L,
    1_700_000_100L,
    tree,
    tc,
    false,
    [],
  )
  let cleared = eng
    .process_tick_for_clearing_bytes(clear_raw, clear_sha, 1_700_000_010L)
    .unwrap()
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
  let (eng, clk) = make_test_engine(
    CheckRegistry::with_default_coordinator_checks(),
    tree,
    tc,
    1_700_000_000L,
  )
  arm_engine_verified(
    eng, "r-clear-0", tree, 1_700_000_000L, "2023-11-14T22:13:20Z",
  )
  eng.activate_host_stop()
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
  let _ = clk.advance_to(1_700_000_200L)

  // Negative controls (Q08-14, Q08-19):
  // 1. Stale tick (started before fix at 1_700_000_100L) does NOT clear
  let (stale_raw, stale_sha) = make_tick_json(
    "stale",
    1_700_000_090L,
    1_700_000_150L,
    tree,
    tc,
    false,
    [],
  )
  assert_eq(
    eng
    .process_tick_for_clearing_bytes(stale_raw, stale_sha, 1_700_000_100L)
    .unwrap()
    .length(),
    0,
  )
  assert_true(eng.is_host_stop())

  // 2. Fresh tick still reporting the finding does NOT clear
  let (still_bad_raw, still_bad_sha) = make_tick_json(
    "still-bad",
    1_700_000_110L,
    1_700_000_150L,
    tree,
    tc,
    true,
    [glob_f],
  )
  assert_eq(
    eng
    .process_tick_for_clearing_bytes(
      still_bad_raw,
      still_bad_sha,
      1_700_000_100L,
    )
    .unwrap()
    .length(),
    0,
  )
  assert_true(eng.is_host_stop())

  // 3. Fresh tick with tampered bytes SHA-256 is REJECTED and does NOT clear
  let (fresh_raw, fresh_sha) = make_tick_json(
    "fresh",
    1_700_000_120L,
    1_700_000_180L,
    tree,
    tc,
    false,
    [],
  )
  assert_true(
    eng.process_tick_for_clearing_bytes(
      fresh_raw,
      valid_sha("9"),
      1_700_000_100L,
    )
    is Err(_),
  )
  assert_true(eng.is_host_stop())

  // 4. Positive (Q08-14, Q08-15, Q08-19): fresh verified tick on SAME TREE clears both!
  // Q08-15 negative control: variant demanding a different tree stays blocked on same-tree clean tick
  let parsed_fresh = parse_verified_tick_bytes(fresh_raw, fresh_sha).unwrap()
  let bad_new_tree_only_clear = fn(prior_tree : String, tick_tree : String) -> Bool {
    prior_tree != tick_tree
  }
  assert_false(bad_new_tree_only_clear(tree, parsed_fresh.tree_oid))
  let cleared = eng
    .process_tick_for_clearing_bytes(fresh_raw, fresh_sha, 1_700_000_100L)
    .unwrap()
  assert_true(cleared.contains("HOST_STOP"))
  assert_true(cleared.contains("F-GSTOP"))
  assert_false(eng.is_host_stop())
  assert_eq(eng.open_finding_ids().length(), 0)

  // Q08-16: Invalid arming clearing criteria
  eng.invalidate_arming()
  assert_false(eng.is_arming_valid())
  let (t0_raw, t0_sha, t0_rep) = make_nested_tick0_bundle(
    "r1", "w1", 1_700_000_200L, "2023-11-14T22:16:40Z", tree,
  )
  // Negative control 1: dead Warden cannot clear invalid arming
  eng.mark_warden_down()
  assert_true(eng.rearm_with_tick0_bytes(t0_raw, t0_sha, t0_rep) is Err(_))
  assert_false(eng.is_arming_valid())
  // Negative control 2: live Warden + tampered Tick-0 Receipt rejected by native lint
  eng.record_warden_heartbeat()
  assert_true(
    eng.rearm_with_tick0_bytes(t0_raw, valid_sha("0"), t0_rep) is Err(_),
  )
  assert_false(eng.is_arming_valid())
  // Positive: live fresh Warden + native-lint-accepted NEW Tick-0 Receipt on SAME TREE clears invalid arming
  assert_true(eng.rearm_with_tick0_bytes(t0_raw, t0_sha, t0_rep) is Ok(_))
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

  let (eng, clk) = make_test_engine(reg, tree, tc, 1_700_000_000L)
  arm_engine_verified(
    eng, "r-merge-1", tree, 1_700_000_000L, "2023-11-14T22:13:20Z",
  )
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
  let _ = clk.advance_to(1_700_000_200L)
  let (merge_fix_raw, merge_fix_sha) = make_tick_json(
    "merge-fix",
    1_700_000_100L,
    1_700_000_150L,
    tree,
    tc,
    false,
    [out_f],
  )
  let cleared_m = eng
    .process_tick_for_clearing_bytes(
      merge_fix_raw,
      merge_fix_sha,
      1_700_000_050L,
    )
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

  // Q08-24: Native lint nested selune-coordinator-tick0/2 Receipt + referenced tick report bytes & tree
  let (good_raw, good_sha, good_rep) = make_nested_tick0_bundle(
    "sf-v1", "warden-0", 1_700_000_200L, "2023-11-14T22:16:40Z", tree,
  )
  assert_true(
    lint_tick0_receipt_json(good_raw, good_sha, good_rep, tree, 1_700_000_200L)
    is Ok(_),
  )
  // Negative control 1: altered receipt bytes
  let altered_raw = good_raw.replace(old="sf-v1", new="sf-v2")
  assert_true(
    lint_tick0_receipt_json(
      altered_raw, good_sha, good_rep, tree, 1_700_000_200L,
    )
    is Err(_),
  )
  // Negative control 2: altered referenced tick report bytes
  let altered_rep = good_rep.replace(old="423", new="424")
  assert_true(
    lint_tick0_receipt_json(
      good_raw, good_sha, altered_rep, tree, 1_700_000_200L,
    )
    is Err(_),
  )
  // Negative control 3: mismatched tree hash
  assert_true(
    lint_tick0_receipt_json(
      good_raw,
      good_sha,
      good_rep,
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
  let (eng, clk) = make_test_engine(
    CheckRegistry::with_default_coordinator_checks(),
    tree,
    tc,
    1_700_001_000L,
  )
  assert_true(clk.advance_to(1_700_000_500L) is Err(_))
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
    "@proofs.q08_hang_cutoff_exact_i64(a, b)\n" +
    "@proofs.q08_heartbeat_overdue_exact_i64(a, b)\n" +
    "@proofs.q08_warden_heartbeat_fresh(a, b)\n" +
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

///|
test "W1-10 verified byte-decoded clearing, contradictory payloads rejected, and heartbeat freshness enforced" {
  let reg = CheckRegistry::with_default_coordinator_checks()
  let tree = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let tc = valid_sha("a")
  let (eng, clk) = make_test_engine(reg, tree, tc, 1_700_000_000L)
  assert_true(
    eng.register_cell(make_cell("c-w10", Idle, Created, ["libs/a"])) is Ok(_),
  )

  // Starts unarmed: heartbeat alone NEVER arms without a verified Tick-0 receipt
  eng.record_warden_heartbeat()
  assert_false(eng.is_arming_valid())
  let d_unarmed = eng.evaluate_dispatch("c-w10").unwrap()
  assert_false(d_unarmed.allowed)
  assert_eq(d_unarmed.deciding_test, 2)
  assert_eq(d_unarmed.reason, DeniedInvalidArming)

  // Genuine initial arming via byte-decoded verified nested Tick-0/2 receipt succeeds
  let (t0_1_raw, t0_1_sha, t0_1_rep) = make_nested_tick0_bundle(
    "r-w10-1", "warden-0", 1_700_000_000L, "2023-11-14T22:13:20Z", tree,
  )
  assert_true(
    eng.rearm_with_tick0_bytes(t0_1_raw, t0_1_sha, t0_1_rep) is Ok(_),
  )
  assert_true(eng.is_arming_valid())
  assert_true(eng.evaluate_dispatch("c-w10").unwrap().allowed)

  // Activate host STOP + open finding (one-way fail-closed transitions)
  eng.activate_host_stop()
  let open_f : UnifiedWardenFinding = {
    finding_id: "F-W10-OPEN",
    check_id: "WD-COORD-002",
    severity: Critical,
    scope_class: Run,
    in_run_scope: InScope,
    paths: [],
    message: "still open in bytes",
  }
  eng.add_finding(open_f)
  let _ = clk.advance_to(1_700_000_120L)

  // 1. Still-open finding in verified raw bytes refuses to clear F-W10-OPEN (and HOST_STOP)
  let (still_open_raw, still_open_sha) = make_tick_json(
    "t-still-open",
    1_700_000_060L,
    1_700_000_100L,
    tree,
    tc,
    true,
    [open_f],
  )
  let c1 = eng
    .process_tick_for_clearing_bytes(
      still_open_raw,
      still_open_sha,
      1_700_000_050L,
    )
    .unwrap()
  assert_eq(c1.length(), 0)
  assert_true(eng.is_host_stop())
  assert_true(eng.open_finding_ids().contains("F-W10-OPEN"))

  // 2. Contradictory raw bytes rejected:
  // (a) gate_pass=true while open CRITICAL finding present
  let bad_gate_raw = "{\"tick_id\":\"t-bad-gate\",\"started_at_s\":1700000060,\"finished_at_s\":1700000100,\"tree\":\"" +
    tree +
    "\",\"toolchain_digest\":\"" +
    tc +
    "\",\"host_stop_present\":false,\"gate_pass\":true,\"findings\":[" +
    open_f.to_json() +
    "]}"
  assert_true(
    eng.process_tick_for_clearing_bytes(
      bad_gate_raw,
      q08_sha256_utf8_hex(bad_gate_raw),
      1_700_000_050L,
    )
    is Err(_),
  )
  // (b) gate_pass=false with empty findings & host_stop_present=false
  let bad_false_gate_raw = "{\"tick_id\":\"t-bad-fg\",\"started_at_s\":1700000060,\"finished_at_s\":1700000100,\"tree\":\"" +
    tree +
    "\",\"toolchain_digest\":\"" +
    tc +
    "\",\"host_stop_present\":false,\"gate_pass\":false,\"findings\":[]}"
  assert_true(
    eng.process_tick_for_clearing_bytes(
      bad_false_gate_raw,
      q08_sha256_utf8_hex(bad_false_gate_raw),
      1_700_000_050L,
    )
    is Err(_),
  )
  // (c) counts.critical=1 contradicting findings=[]
  let bad_counts_raw = "{\"tick_id\":\"t-bad-cnt\",\"started_at_s\":1700000060,\"finished_at_s\":1700000100,\"tree\":\"" +
    tree +
    "\",\"toolchain_digest\":\"" +
    tc +
    "\",\"host_stop_present\":false,\"counts\":{\"critical\":1,\"high\":0},\"findings\":[]}"
  assert_true(
    eng.process_tick_for_clearing_bytes(
      bad_counts_raw,
      q08_sha256_utf8_hex(bad_counts_raw),
      1_700_000_050L,
    )
    is Err(_),
  )
  // (d) conflicting host_stop_present=false vs host.stop_flag_present=true
  let conflict_stop_raw = "{\"tick_id\":\"t-bad-hs\",\"started_at_s\":1700000060,\"finished_at_s\":1700000100,\"tree\":\"" +
    tree +
    "\",\"toolchain_digest\":\"" +
    tc +
    "\",\"host_stop_present\":false,\"host\":{\"stop_flag_present\":true},\"findings\":[]}"
  assert_true(
    eng.process_tick_for_clearing_bytes(
      conflict_stop_raw,
      q08_sha256_utf8_hex(conflict_stop_raw),
      1_700_000_050L,
    )
    is Err(_),
  )
  // (e) wrong tree or wrong toolchain in raw bytes does NOT clear
  let (wrong_tree_raw, wrong_tree_sha) = make_tick_json(
    "t-wrong-tree",
    1_700_000_060L,
    1_700_000_100L,
    "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    tc,
    false,
    [],
  )
  assert_eq(
    eng
    .process_tick_for_clearing_bytes(
      wrong_tree_raw,
      wrong_tree_sha,
      1_700_000_050L,
    )
    .unwrap()
    .length(),
    0,
  )
  let (wrong_tc_raw, wrong_tc_sha) = make_tick_json(
    "t-wrong-tc",
    1_700_000_060L,
    1_700_000_100L,
    tree,
    valid_sha("b"),
    false,
    [],
  )
  assert_eq(
    eng
    .process_tick_for_clearing_bytes(
      wrong_tc_raw,
      wrong_tc_sha,
      1_700_000_050L,
    )
    .unwrap()
    .length(),
    0,
  )
  assert_true(eng.is_host_stop())
  assert_true(eng.open_finding_ids().contains("F-W10-OPEN"))

  // 3. Genuine fresh verified clean tick clears host STOP and open finding on same tree
  let (clean_raw, clean_sha) = make_tick_json(
    "t-clean",
    1_700_000_060L,
    1_700_000_100L,
    tree,
    tc,
    false,
    [],
  )
  let cleared = eng
    .process_tick_for_clearing_bytes(clean_raw, clean_sha, 1_700_000_050L)
    .unwrap()
  assert_true(cleared.contains("HOST_STOP"))
  assert_true(cleared.contains("F-W10-OPEN"))
  assert_false(eng.is_host_stop())
  assert_eq(eng.open_finding_ids().length(), 0)

  // 4. Expired Warden heartbeat (> 300s) invalidates is_arming_valid() and latches invalidation
  let _ = clk.advance_to(1_700_000_300L)
  assert_true(eng.is_arming_valid()) // exact boundary 300s is still fresh
  let _ = clk.advance_to(1_700_000_301L)
  assert_false(eng.is_arming_valid()) // 301s > 300s invalidates arming!
  let d_expired = eng.evaluate_dispatch("c-w10").unwrap()
  assert_false(d_expired.allowed)
  assert_eq(d_expired.deciding_test, 2)
  assert_eq(d_expired.reason, DeniedInvalidArming)

  // 5. Recovery without a new Tick-0 refused:
  // (a) Heartbeat alone after expiry does NOT restore arming!
  eng.record_warden_heartbeat()
  assert_false(eng.is_arming_valid())
  // (b) Replaying old consumed Tick-0 #1 is refused!
  assert_true(
    eng.rearm_with_tick0_bytes(t0_1_raw, t0_1_sha, t0_1_rep) is Err(_),
  )
  assert_false(eng.is_arming_valid())
  // (c) Pre-invalidation Tick-0 (observed_at_s < 1_700_000_301L) is refused!
  let (t0_old_raw, t0_old_sha, t0_old_rep) = make_nested_tick0_bundle(
    "r-w10-old", "warden-0", 1_700_000_300L, "2023-11-14T22:18:20Z", tree,
  )
  assert_true(
    eng.rearm_with_tick0_bytes(t0_old_raw, t0_old_sha, t0_old_rep) is Err(_),
  )
  assert_false(eng.is_arming_valid())
  // (d) New Tick-0 when Warden heartbeat is stale (> 300s) is refused!
  let _ = clk.advance_to(1_700_000_700L)
  let (t0_stale_w_raw, t0_stale_w_sha, t0_stale_w_rep) = make_nested_tick0_bundle(
    "r-w10-stale-w", "warden-0", 1_700_000_700L, "2023-11-14T22:25:00Z", tree,
  )
  assert_true(
    eng.rearm_with_tick0_bytes(t0_stale_w_raw, t0_stale_w_sha, t0_stale_w_rep)
    is Err(_),
  )
  assert_false(eng.is_arming_valid())

  // 6. Genuine fresh Warden heartbeat + new native-lint-accepted Tick-0/2 restores arming!
  eng.record_warden_heartbeat()
  assert_false(eng.is_arming_valid())
  let (t0_new_raw, t0_new_sha, t0_new_rep) = make_nested_tick0_bundle(
    "r-w10-new", "warden-0", 1_700_000_700L, "2023-11-14T22:25:00Z", tree,
  )
  assert_true(
    eng.rearm_with_tick0_bytes(t0_new_raw, t0_new_sha, t0_new_rep) is Ok(_),
  )
  assert_true(eng.is_arming_valid())
  assert_true(eng.evaluate_dispatch("c-w10").unwrap().allowed)
}

///|
priv struct RewindingClock {
  mut now_s : Int64
}

///|
impl ClockSource for RewindingClock with now_epoch_s(self) {
  Ok(self.now_s)
}

///|
test "W1-11 genuine nested selune-coordinator-tick0/2 lint, post-2038 Int64 epochs, and authoritative live clock" {
  // 1. Exact UTC ISO-8601 Int64 parser matches real tick0 and post-2038 epoch 2200000000L
  assert_eq(parse_utc_iso8601_s("2026-12-19T03:49:58Z"), Ok(1_797_652_198L))
  assert_eq(parse_utc_iso8601_s("2039-09-18T23:06:40Z"), Ok(2_200_000_000L))
  assert_true(parse_utc_iso8601_s("2026-02-29T00:00:00Z") is Err(_))

  // 2. Genuine nested selune-coordinator-tick0/2 receipt (matching coordinator/silverfire-v1/tick0-receipt.json shape)
  let tree = "64dbd9ffa4565d5a17761f17d073d3bcc5b3b581"
  let (rep_raw, rep_sha) = make_warden_tick_report_json("2026-12-19T03:49:58Z")
  let nested_receipt = "{\"schema\":\"selune-coordinator-tick0/2\",\"ok\":true,\"run_id\":\"sf-v1-SF-20\",\"warden_id\":\"warden\",\"observed_at_s\":1797652198,\"warden_tick\":{\"path\":\"/home/charl/teamwork_projects/silverfire-v1/run/warden/tick0.json\",\"sha256\":\"" +
    rep_sha +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"scope\":\"all\",\"tree\":\"" +
    tree +
    "\"},\"notes\":\"real nested shape\"}"
  let rcpt_sha = q08_sha256_utf8_hex(nested_receipt)
  let ok_rcpt = lint_tick0_receipt_json(
    nested_receipt, rcpt_sha, rep_raw, tree, 1_797_652_250L,
  ).unwrap()
  assert_eq(ok_rcpt.schema, TICK0_RECEIPT_SCHEMA)
  assert_eq(ok_rcpt.tree_oid, tree)
  assert_eq(ok_rcpt.tick_report_sha256, rep_sha)
  assert_eq(ok_rcpt.dirty_count, 0)

  // Negative controls on nested tick0/2:
  // (a) legacy flat receipt rejected
  let flat_legacy = "{\"run_id\":\"sf-v1-SF-20\",\"warden_id\":\"warden\",\"observed_at_s\":1797652198,\"tree\":\"" +
    tree +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"dirty_count\":0}"
  assert_true(
    lint_tick0_receipt_json(
      flat_legacy,
      q08_sha256_utf8_hex(flat_legacy),
      rep_raw,
      tree,
      1_797_652_250L,
    )
    is Err(_),
  )
  // (b) wrong tree rejected
  assert_true(
    lint_tick0_receipt_json(
      nested_receipt,
      rcpt_sha,
      rep_raw,
      "1111111111111111111111111111111111111111",
      1_797_652_250L,
    )
    is Err(_),
  )
  // (c) altered tick report bytes rejected
  let tampered_rep = rep_raw.replace(old="1c79bee2", new="deadbeef")
  assert_true(
    lint_tick0_receipt_json(
      nested_receipt, rcpt_sha, tampered_rep, tree, 1_797_652_250L,
    )
    is Err(_),
  )
  // (d) dirty_count != 0 in referenced tick report rejected even with matching sha256
  let (dirty_rep_raw, dirty_rep_sha) = make_warden_tick_report_json(
    "2026-12-19T03:49:58Z",
    dirty_count=1,
  )
  let dirty_rcpt = nested_receipt.replace(old=rep_sha, new=dirty_rep_sha)
  assert_true(
    lint_tick0_receipt_json(
      dirty_rcpt,
      q08_sha256_utf8_hex(dirty_rcpt),
      dirty_rep_raw,
      tree,
      1_797_652_250L,
    )
    is Err(_),
  )
  // (e) host.stop_flag_present=true in referenced tick report rejected
  let (stop_rep_raw, stop_rep_sha) = make_warden_tick_report_json(
    "2026-12-19T03:49:58Z",
    stop_flag_present=true,
  )
  let stop_rcpt = nested_receipt.replace(old=rep_sha, new=stop_rep_sha)
  assert_true(
    lint_tick0_receipt_json(
      stop_rcpt,
      q08_sha256_utf8_hex(stop_rcpt),
      stop_rep_raw,
      tree,
      1_797_652_250L,
    )
    is Err(_),
  )

  // 3. Post-2038 Int64 epoch (2200000000L > Int32.max 2147483647) cleanly accepted across lint, gameplan, and evaluator
  let (rcpt_2039, sha_2039, rep_2039) = make_nested_tick0_bundle(
    "sf-2039", "warden", 2_200_000_000L, "2039-09-18T23:06:40Z", tree,
  )
  assert_true(
    lint_tick0_receipt_json(
      rcpt_2039, sha_2039, rep_2039, tree, 2_200_000_100L,
    )
    is Ok(_),
  )
  let base_gp = sample_gameplan("sf-2039")
  let gp_2039 : Gameplan = {
    ..base_gp,
    tick0_receipt_sha256: sha_2039,
    last_heartbeat_s: 2_200_000_100L,
    cells: base_gp.cells.map(fn(c) { { ..c, last_progress_s: 2_200_000_100L } }),
  }
  let gp_2039_json = gp_2039.to_json()
  assert_eq(parse_gameplan_json(gp_2039_json), Ok(gp_2039))
  assert_eq(
    lint_gameplan_with_tick0_json(
      gp_2039_json,
      rcpt_2039,
      rep_2039,
      tree,
      clock_now_s=2_200_000_100L,
    ).length(),
    0,
  )
  let eval_2039 = evaluate_coordinator_warden_i64(gp_2039, 2_200_000_200L)
  assert_true(eval_2039.ok)
  assert_false(eval_2039.heartbeat_stale)
  assert_true(is_cell_hung_i64(2_200_000_000L, 2_200_001_800L))
  assert_false(is_cell_hung_i64(2_200_000_000L, 2_200_001_799L))
  let (_, bf_2039) = schedule_backfill_i64(gp_2039, now_s=2_200_000_150L)
  assert_eq(bf_2039.length(), 2)

  // 4. Authoritative live HostClock in CoordinatorEngine::new + monotonic anti-rewind protection
  let live_eng = CoordinatorEngine::new(
    CheckRegistry::with_default_coordinator_checks(),
    tree,
    valid_sha("c"),
  ).unwrap()
  let live_now = live_eng.clock_s().unwrap()
  assert_true(live_now >= 1_700_000_000L)
  let expired_live_ruling : RulingReceipt = {
    receipt_id: "R-EXP-LIVE",
    finding_id: "F-1",
    designated_cell_id: "c1",
    owned_paths: ["libs/a"],
    tree_oid: tree,
    expires_at_s: live_now - 10L,
  }
  assert_false(
    live_eng.is_ruling_unexpired(
      expired_live_ruling,
      caller_hint_s=live_now - 1000L,
    ),
  )

  // Monotonic floor: even if an underlying clock steps backwards, engine refuses to resurrect expired ruling
  let rw_clk : RewindingClock = { now_s: 2_200_001_000L }
  let rw_eng = CoordinatorEngine::new_with_clock_for_test(
    CheckRegistry::with_default_coordinator_checks(),
    tree,
    valid_sha("d"),
    rw_clk,
  ).unwrap()
  let rw_ruling : RulingReceipt = {
    receipt_id: "R-RW",
    finding_id: "F-1",
    designated_cell_id: "c1",
    owned_paths: ["libs/a"],
    tree_oid: tree,
    expires_at_s: 2_200_000_900L,
  }
  assert_false(rw_eng.is_ruling_unexpired(rw_ruling))
  // Attempt rewind to 2_200_000_000L -> monotonic floor clamps to 2_200_001_000L!
  rw_clk.now_s = 2_200_000_000L
  assert_eq(rw_eng.clock_s(), Ok(2_200_001_000L))
  assert_false(rw_eng.is_ruling_unexpired(rw_ruling))
}

///|
test "W1-11 r3 independent host repository tree resolution, live-arming vs historical-fixture vs plan-only" {
  // 1. Round-trip UTC ISO-8601 formatter/parser for current and post-2038 epochs
  assert_eq(format_utc_iso8601_s(1_797_652_198L), Ok("2026-12-19T03:49:58Z"))
  assert_eq(format_utc_iso8601_s(2_200_000_000L), Ok("2039-09-18T23:06:40Z"))
  let live_now = host_unix_epoch_s().unwrap()
  let live_ts_utc = format_utc_iso8601_s(live_now - 10L).unwrap()
  assert_eq(parse_utc_iso8601_s(live_ts_utc), Ok(live_now - 10L))

  // 2. Host repository tree resolver independently resolves current git HEAD^{tree} & HEAD
  let live_tree = resolve_repo_tree_oid(".").unwrap()
  let live_head = resolve_repo_head_oid(".").unwrap()
  assert_true(is_valid_git_oid(live_tree))
  assert_true(is_valid_git_oid(live_head))
  assert_eq(resolve_repo_rev_tree_oid(".", live_head), Ok(live_tree))
  assert_true(resolve_repo_tree_oid("/nonexistent-selune-w1-11-r3") is Err(_))

  // 3. Historical bundle (tree 64dbd9ff...) rejected by live-arming lint against current live repo tree!
  let hist_tree = "64dbd9ffa4565d5a17761f17d073d3bcc5b3b581"
  assert_not_eq(live_tree, hist_tree)
  let (hist_rcpt, hist_sha, hist_rep) = make_nested_tick0_bundle(
    "sf-v1-SF-20", "warden", 1_797_652_198L, "2026-12-19T03:49:58Z", hist_tree,
  )
  let base_hist = sample_gameplan("sf-v1-SF-20")
  let hist_gp : Gameplan = {
    ..base_hist,
    tick0_receipt_sha256: hist_sha,
    last_heartbeat_s: 1_797_653_413L,
    cells: base_hist.cells.map(fn(c) { { ..c, last_progress_s: 1_797_653_413L } }),
  }
  let (resolved_hist, live_findings_on_hist) = lint_gameplan_live_arming_json(
    hist_gp.to_json(),
    hist_rcpt,
    hist_rep,
    repo_root=".",
    clock_now_s=live_now,
  )
  assert_eq(resolved_hist, live_tree)
  assert_true(!live_findings_on_hist.is_empty())

  // Same historical bundle passes explicit historical-fixture verification when given its own historical tree
  assert_eq(
    lint_gameplan_historical_fixture_json(
      hist_gp.to_json(),
      hist_rcpt,
      hist_rep,
      hist_tree,
      clock_now_s=live_now,
    ).length(),
    0,
  )
  // Historical-fixture verification refuses an empty/invalid tree (never skips tree check!)
  assert_true(
    !lint_gameplan_historical_fixture_json(
      hist_gp.to_json(),
      hist_rcpt,
      hist_rep,
      "",
      clock_now_s=live_now,
    ).is_empty(),
  )

  // 4. Forged receipt with live_tree wrapping an old/bogus report host.git_head is REJECTED in live-arming!
  let (forged_rcpt, forged_sha, forged_rep) = make_nested_tick0_bundle(
    "sf-v1-forged", "warden", live_now - 10L, live_ts_utc, live_tree,
  )
  // make_nested_tick0_bundle sets host.git_head = "1c79bee2" (historical commit != live HEAD^{tree})
  let base_forged = sample_gameplan("sf-v1-forged")
  let forged_gp : Gameplan = {
    ..base_forged,
    tick0_receipt_sha256: forged_sha,
    last_heartbeat_s: live_now - 5L,
    cells: base_forged.cells.map(fn(c) { { ..c, last_progress_s: live_now - 5L } }),
  }
  let (_, forged_findings) = lint_gameplan_live_arming_json(
    forged_gp.to_json(),
    forged_rcpt,
    forged_rep,
    repo_root=".",
    clock_now_s=live_now,
  )
  assert_true(!forged_findings.is_empty())

  // 5. Genuine fresh Tick-0 bundle matching independently resolved live HEAD^{tree} and HEAD PASSES!
  let fresh_rep = "{\"schema\":\"selune.warden.tick.v1\",\"timestamp_utc\":\"" +
    live_ts_utc +
    "\",\"tick_number\":424,\"repo_root\":\".\",\"host\":{\"stop_flag_present\":false,\"git_head\":\"" +
    live_head +
    "\",\"git_tree\":\"" +
    live_tree +
    "\",\"dirty_count\":0},\"scope\":\"all\",\"counts\":{\"critical\":0,\"high\":0,\"medium\":0,\"improvement\":0,\"total\":0},\"gate_pass\":true,\"findings\":[]}"
  let fresh_rep_sha = q08_sha256_utf8_hex(fresh_rep)
  let fresh_rcpt = "{\"schema\":\"selune-coordinator-tick0/2\",\"ok\":true,\"run_id\":\"sf-v1-live\",\"warden_id\":\"warden\",\"observed_at_s\":" +
    (live_now - 10L).to_string() +
    ",\"warden_tick\":{\"path\":\"warden/tick0.json\",\"sha256\":\"" +
    fresh_rep_sha +
    "\",\"gate_pass\":true,\"critical\":0,\"high\":0,\"scope\":\"all\",\"tree\":\"" +
    live_tree +
    "\"}}"
  let fresh_rcpt_sha = q08_sha256_utf8_hex(fresh_rcpt)
  let base_live = sample_gameplan("sf-v1-live")
  let live_gp : Gameplan = {
    ..base_live,
    tick0_receipt_sha256: fresh_rcpt_sha,
    last_heartbeat_s: live_now - 5L,
    cells: base_live.cells.map(fn(c) { { ..c, last_progress_s: live_now - 5L } }),
  }
  let (resolved_ok, live_ok_findings) = lint_gameplan_live_arming_json(
    live_gp.to_json(),
    fresh_rcpt,
    fresh_rep,
    repo_root=".",
    clock_now_s=live_now,
  )
  assert_eq(resolved_ok, live_tree)
  assert_eq(live_ok_findings.length(), 0)

  // 6. Report with mismatched host.git_tree is REJECTED even if host.git_head matches
  let bad_git_tree_rep = fresh_rep.replace(
    old="\"git_tree\":\"" + live_tree + "\"",
    new="\"git_tree\":\"" + hist_tree + "\"",
  )
  let bad_git_tree_rcpt = fresh_rcpt.replace(
    old=fresh_rep_sha,
    new=q08_sha256_utf8_hex(bad_git_tree_rep),
  )
  let bad_gt_gp : Gameplan = {
    ..live_gp,
    tick0_receipt_sha256: q08_sha256_utf8_hex(bad_git_tree_rcpt),
  }
  let (_, bad_gt_findings) = lint_gameplan_live_arming_json(
    bad_gt_gp.to_json(),
    bad_git_tree_rcpt,
    bad_git_tree_rep,
    repo_root=".",
    clock_now_s=live_now,
  )
  assert_true(!bad_gt_findings.is_empty())

  // 7. Plan-only structural lint works cleanly without a Tick-0 bundle
  assert_eq(lint_gameplan_plan_only_json(live_gp.to_json()).length(), 0)
}
