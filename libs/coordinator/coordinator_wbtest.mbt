///|
test "JSON codec round-trips canonical gameplan and rejects malformed schemas" {
  let gp = sample_gameplan("test-run-01")
  let encoded = gp.to_json()
  let decoded = match parse_gameplan_json(encoded) {
    Ok(g) => g
    Err(e) => fail("unexpected parse error: " + e)
  }
  assert_eq(decoded, gp)
  assert_eq(decoded.to_json(), encoded)
  // Negative controls: unsupported schema and unknown verdict
  assert_true(parse_gameplan_json("{\"schema\":\"bad/0\"}") is Err(_))
  assert_true(parse_gameplan_json("not-json") is Err(_))
  assert_true(EvidenceVerdict::from_tag("maybe") is None)
  assert_eq(EvidenceVerdict::from_tag("tool-error"), Some(ToolError))
}

///|
test "POSIX path normalization & prefix disjointness catch traversal and nesting" {
  assert_eq(normalize_posix_path("a//b/./c/"), Ok("a/b/c"))
  assert_eq(normalize_posix_path("/a/b/"), Ok("/a/b"))
  assert_true(normalize_posix_path("") is Err(_))
  assert_true(normalize_posix_path("../secret") is Err(_))
  assert_true(normalize_posix_path("a/b/../c") is Err(_))
  assert_true(normalize_posix_path("a\\b") is Err(_))
  assert_true(normalized_paths_overlap("a/b", "a/b/c"))
  assert_true(normalized_paths_overlap("a/b/c", "a/b"))
  assert_true(normalized_paths_overlap("a/b", "a/b"))
  assert_true(!normalized_paths_overlap("a/bar", "a/baz"))
  assert_true(!normalized_paths_overlap("libs/alpha", "libs/alpha_proofs"))
}

///|
test "Kahn DAG checker produces deterministic topo order and catches cycles & dangling deps" {
  let gp = sample_gameplan("dag-ok")
  let (topo, findings) = check_task_dag(gp)
  assert_eq(findings.length(), 0)
  assert_eq(topo.length(), 3)

  // Negative control 1: 2-node cycle A -> B -> A
  let t0 = gp.tasks[0]
  let t1 = gp.tasks[1]
  let cyc_gp : Gameplan = {
    ..gp,
    tasks: [
      { ..t0, id: "A", depends_on: ["B"], },
      { ..t1, id: "B", depends_on: ["A"], },
    ],
  }
  let (cyc_topo, cyc_f) = check_task_dag(cyc_gp)
  assert_eq(cyc_topo.length(), 0)
  assert_true(cyc_f.length() >= 1)
  assert_eq(cyc_f[0].code, "WD-COORD-005")

  // Negative control 2: dangling dependency
  let dang_gp : Gameplan = {
    ..gp,
    tasks: [{ ..t0, id: "A", depends_on: ["NON_EXISTENT"], }],
  }
  let (_, dang_f) = check_task_dag(dang_gp)
  assert_true(dang_f.length() >= 1)
  assert_eq(dang_f[0].code, "WD-COORD-005")
}

///|
test "Priority backfill scheduler preempts with Q1Defect and saturates idle workers <= 2" {
  let gp = sample_gameplan("backfill-01")
  let (next_gp, decisions) = schedule_backfill(gp)
  assert_eq(decisions.length(), 2)
  // Q1Defect (T3-DEFECT-FIX) MUST preempt Q3FormalQa (T2-FORMAL-PROVE)
  assert_eq(decisions[0].task_id, "T3-DEFECT-FIX")
  assert_eq(decisions[0].priority, Q1Defect)
  assert_eq(decisions[0].cell_id, "impl-02")
  assert_eq(decisions[1].task_id, "T2-FORMAL-PROVE")
  assert_eq(decisions[1].cell_id, "impl-03")
  let rep = evaluate_coordinator_warden(next_gp, 1060)
  assert_true(rep.ok)
  assert_eq(rep.idle_workers, 0)
  assert_eq(rep.active_workers, 3)

  // Negative control: Warden not armed on Tick 0 blocks all backfill dispatches
  let no_warden : Gameplan = { ..gp, warden_armed_tick0: false, }
  let (_, blocked_decisions) = schedule_backfill(no_warden)
  assert_eq(blocked_decisions.length(), 0)
}

///|
test "Hang cutoff (1800s), 5-min heartbeat (300s), and overflow-safe RAM budget" {
  assert_true(!is_cell_hung(1000, 2799))
  assert_true(is_cell_hung(1000, 2800))
  let gp = sample_gameplan("timing-01")
  assert_true(!heartbeat_is_stale(gp, 1300))
  assert_true(heartbeat_is_stale(gp, 1301))
  assert_eq(detect_hung_cells(gp, 2799).length(), 0)
  assert_true(detect_hung_cells(gp, 2800).length() >= 1)

  // Overflow-safe RAM check: 12 cells * 4096 MiB = 49152 MiB <= 75% of 65536 MiB (49152)
  assert_true(ram_budget_safe(12, 4096, 65536))
  assert_true(!ram_budget_safe(13, 4096, 65536))
  // Large values that would overflow 32-bit signed multiplication (1000000 * 4096 * 4)
  assert_true(ram_budget_safe(1000, 1000000, 2000000000))
}

///|
test "Warden WD-COORD-001..007 triggers catch every documented drift mode" {
  let base = sample_gameplan("warden-suite")
  let (clean_gp, _) = schedule_backfill(base)
  let clean_rep = evaluate_coordinator_warden(clean_gp, 1100)
  assert_true(clean_rep.ok)
  assert_eq(clean_rep.critical_count, 0)
  assert_eq(clean_rep.high_count, 0)

  // WD-COORD-001: 3 idle workers (> 2) with unblocked backlog
  let idle3_gp : Gameplan = {
    ..base,
    cells: [
      base.cells[0],
      base.cells[1],
      base.cells[2],
      base.cells[3],
      base.cells[4],
      {
        id: "impl-04",
        role: Worker,
        state: Idle,
        write_paths: [],
        assigned_task: "",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
    ],
  }
  let r1 = evaluate_coordinator_warden(idle3_gp, 1100)
  assert_true(!r1.ok)
  assert_true(r1.findings.iter().any(fn(f) { f.code == "WD-COORD-001" }))

  // WD-COORD-002: solo-implementor collapse
  let solo_gp : Gameplan = { ..base, coordinator_direct_edits: 3, }
  let r2 = evaluate_coordinator_warden(solo_gp, 1100)
  assert_true(!r2.ok)
  assert_true(r2.findings.iter().any(fn(f) { f.code == "WD-COORD-002" }))

  // WD-COORD-003: Warden not armed on Tick 0
  let no_w_gp : Gameplan = { ..clean_gp, warden_armed_tick0: false, }
  let r3 = evaluate_coordinator_warden(no_w_gp, 1100)
  assert_true(!r3.ok)
  assert_true(r3.findings.iter().any(fn(f) { f.code == "WD-COORD-003" }))

  // WD-COORD-004: nested path overlap (libs/alpha vs libs/alpha/sub)
  let ov_cells = clean_gp.cells.copy()
  ov_cells[3] = { ..ov_cells[3], write_paths: ["libs/alpha/sub"], }
  let r4 = evaluate_coordinator_warden({ ..clean_gp, cells: ov_cells, }, 1100)
  assert_true(!r4.ok)
  assert_true(r4.findings.iter().any(fn(f) { f.code == "WD-COORD-004" }))

  // WD-COORD-006: installed formal tools with 0 formal QA tasks scheduled
  let no_formal_tasks = [clean_gp.tasks[0], clean_gp.tasks[2]]
  let r6 = evaluate_coordinator_warden(
    { ..clean_gp, tasks: no_formal_tasks, },
    1100,
  )
  assert_true(!r6.ok)
  assert_true(r6.findings.iter().any(fn(f) { f.code == "WD-COORD-006" }))

  // WD-COORD-007: illegal L0 -> L3 evidence upgrade and L0 claiming Proved
  let bad_tasks = clean_gp.tasks.copy()
  bad_tasks[0] = {
    ..bad_tasks[0],
    observed_tier: L0Empirical,
    claimed_tier: L3KernelProof,
    observed_verdict: Passed,
    claimed_verdict: Proved,
  }
  let r7 = evaluate_coordinator_warden({ ..clean_gp, tasks: bad_tasks, }, 1100)
  assert_true(!r7.ok)
  assert_true(r7.findings.iter().any(fn(f) { f.code == "WD-COORD-007" }))
}

///|
test "JSON rejects duplicate keys and rounded numerals and escapes Unicode and controls" {
  let plan = sample_gameplan("quote\"slash\\雪\n")
  assert_eq(parse_gameplan_json(plan.to_json()), Ok(plan))
  let encoded = plan.to_json()
  assert_true(
    parse_gameplan_json(
      encoded.replace(
        old="\"last_heartbeat_s\":1000",
        new="\"last_heartbeat_s\":1000,\"last_heartbeat_s\":0",
      ),
    )
    is Err(_),
  )
  assert_true(
    parse_gameplan_json(
      encoded.replace(old="1000", new="1000.00000000000000000001"),
    )
    is Err(_),
  )
  // Int64 epoch fields accept post-2038 timestamps (> 2^31-1) and reject Int64 overflow (Q08-25)
  assert_true(
    parse_gameplan_json(encoded.replace(old="1000", new="2147483648")) is Ok(_),
  )
  assert_true(
    parse_gameplan_json(
      encoded.replace(old="1000", new="9223372036854775808"),
    )
    is Err(_),
  )
  // Int32 non-time fields still reject Int32 overflow
  assert_true(
    parse_gameplan_json(
      encoded.replace(old="\"free_ram_mb\":65536", new="\"free_ram_mb\":2147483648"),
    )
    is Err(_),
  )
}

///|
test "Ownership refuses absolute and case aliases, frozen queued writes, and ambiguous cells" {
  assert_true(normalize_posix_path("/") is Err(_))
  assert_true(normalize_posix_path("a/nested./") is Err(_))
  assert_true(normalized_paths_overlap("Src/Name", "src/name/next"))
  let base = sample_gameplan("ownership-controls")
  let frozen = { ..base, frozen_paths: ["LIBS/BETA"], }
  assert_true(!check_disjoint_ownership(frozen).is_empty())
  assert_true(schedule_backfill(frozen).1.is_empty())
  let cells = base.cells.copy()
  cells[2] = { ..cells[2], write_paths: ["/libs/alpha"], }
  assert_true(!check_disjoint_ownership({ ..base, cells, }).is_empty())
  cells[2] = { ..base.cells[2], id: base.cells[3].id, }
  assert_true(!check_disjoint_ownership({ ..base, cells, }).is_empty())
}

///|
test "Scheduler preserves idle grants and refuses running tasks outside their grant" {
  let base = sample_gameplan("grant-controls")
  let cells = base.cells.copy()
  cells[3] = { ..cells[3], write_paths: ["libs/alpha_proofs"], }
  cells[4] = { ..cells[4], write_paths: ["libs/beta"], }
  let (next, decisions) = schedule_backfill({ ..base, cells, }, now_s=1060)
  assert_eq(decisions.length(), 2)
  assert_eq(decisions[0].cell_id, "impl-03")
  assert_eq(next.cells[4].last_progress_s, 1060)
  let tasks = next.tasks.copy()
  tasks[2] = { ..tasks[2], write_paths: ["libs/gamma"], }
  let conflict = { ..next, tasks, }
  assert_true(!check_disjoint_ownership(conflict).is_empty())
  assert_true(schedule_backfill(conflict).1.is_empty())
}

///|
test "DAG rejects duplicate edges, wave inversion, and dishonest completion" {
  let base = sample_gameplan("dependency-controls")
  let tasks = base.tasks.copy()
  tasks[2] = { ..tasks[2], depends_on: [tasks[1].id, tasks[1].id], }
  assert_true(check_task_dag({ ..base, tasks, }).1.length() >= 2)
  tasks[2] = { ..base.tasks[2], depends_on: [tasks[0].id], }
  tasks[0] = { ..tasks[0], status: Done, claimed_verdict: Unknown, }
  assert_true(!lint_gameplan({ ..base, tasks, }).is_empty())
  assert_eq(count_unblocked_queued({ ..base, tasks, }), 1)
  assert_false(
    evidence_verdict_allows_claim(L1BoundedFormal, Timeout, Counterexample),
  )
}

///|
test "Dispatch refuses individual oversized caps, future clocks, and Warden without evidence" {
  let base = sample_gameplan("runtime-controls")
  assert_false(ram_budget_safe(2147483647, 2147483647, 2147483647))
  assert_false(is_cell_hung(-2147483647, 2147483647))
  assert_true(schedule_backfill(base, now_s=999).1.is_empty())
  let cells = base.cells.copy()
  cells[3] = { ..cells[3], memory_cap_mb: 4097, }
  assert_false(evaluate_coordinator_warden({ ..base, cells, }, 1060).ram_safe)
  assert_true(schedule_backfill({ ..base, cells, }, now_s=1060).1.is_empty())
  assert_true(
    schedule_backfill({ ..base, tick0_receipt_sha256: "", }, now_s=1060).1.is_empty(),
  )
  cells[2] = { ..base.cells[2], last_progress_s: 500, }
  cells[3] = base.cells[3]
  cells[1] = { ..base.cells[1], last_progress_s: 2000, }
  let hang = evaluate_coordinator_warden(
    { ..base, cells, last_heartbeat_s: 2300, },
    2300,
  )
  assert_true(hang.findings.iter().any(fn(f) { f.code == "WD-COORD-008" }))
}
