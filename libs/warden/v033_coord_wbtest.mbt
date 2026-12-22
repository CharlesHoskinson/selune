///| Helper constructing a clean, armed, saturated `@coord.Gameplan` for `WD-COORD-*` tests.
fn make_clean_coord_plan() -> @coord.Gameplan {
  let tick0_sha = sha256_utf8_hex("warden-tick0-clean-receipt")
  {
    schema: @coord.GAMEPLAN_SCHEMA,
    run_id: "coord-test-run",
    warden_armed_tick0: true,
    tick0_receipt_sha256: tick0_sha,
    frozen_paths: ["held_out_tests"],
    last_heartbeat_s: 1000,
    coordinator_direct_edits: 0,
    installed_formal_tools: ["moon_prove"],
    host_budget: {
      free_ram_mb: 65536,
      per_cell_cap_mb: 4096,
      disk_avail_gb: 250,
      disk_stop_flag: false,
    },
    cells: [
      {
        id: "coord-0",
        role: @coord.CellRole::Coordinator,
        state: @coord.CellState::Active,
        write_paths: [],
        assigned_task: "",
        last_progress_s: 1000,
        memory_cap_mb: 2048,
      },
      {
        id: "warden-0",
        role: @coord.CellRole::Warden,
        state: @coord.CellState::Active,
        write_paths: [],
        assigned_task: "",
        last_progress_s: 1000,
        memory_cap_mb: 2048,
      },
      {
        id: "w-1",
        role: @coord.CellRole::Worker,
        state: @coord.CellState::Active,
        write_paths: ["libs/alpha"],
        assigned_task: "T1-IMPL",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
      {
        id: "w-2",
        role: @coord.CellRole::Worker,
        state: @coord.CellState::Active,
        write_paths: ["libs/beta"],
        assigned_task: "T2-FORMAL",
        last_progress_s: 1000,
        memory_cap_mb: 4096,
      },
    ],
    tasks: [
      {
        id: "T1-IMPL",
        title: "Implement alpha module",
        wave: 1,
        priority: @coord.TaskPriority::Q2Critical,
        status: @coord.TaskStatus::Running,
        depends_on: [],
        write_paths: ["libs/alpha"],
        assigned_cell: "w-1",
        observed_tier: @coord.EvidenceTier::L0Empirical,
        claimed_tier: @coord.EvidenceTier::L0Empirical,
        observed_verdict: @coord.EvidenceVerdict::Unknown,
        claimed_verdict: @coord.EvidenceVerdict::Unknown,
        has_positive_control: false,
        required_tools: [],
      },
      {
        id: "T2-FORMAL",
        title: "Prove alpha kernels with moon_prove",
        wave: 1,
        priority: @coord.TaskPriority::Q3FormalQa,
        status: @coord.TaskStatus::Running,
        depends_on: [],
        write_paths: ["libs/beta"],
        assigned_cell: "w-2",
        observed_tier: @coord.EvidenceTier::L2DeductiveBinary,
        claimed_tier: @coord.EvidenceTier::L2DeductiveBinary,
        observed_verdict: @coord.EvidenceVerdict::Proved,
        claimed_verdict: @coord.EvidenceVerdict::Proved,
        has_positive_control: true,
        required_tools: ["moon_prove"],
      },
    ],
  }
}

///|
fn snap_from_coord_plan(
  plan : @coord.Gameplan,
  now_s : Int64,
) -> CoordinatorWatchSnapshot {
  {
    enabled: true,
    plan_path: COORD_DEFAULT_JSON_PATH,
    plan_exists: true,
    plan_content: plan.to_json(),
    md_exists: true,
    md_content: "# Coordinator Gameplan",
    now_s,
  }
}

///|
test "WD-COORD positive controls: disabled run and valid armed gameplan pass with 0 findings" {
  // 1. Disabled coordinator watch produces zero false positives on normal repo ticks
  let disabled : CoordinatorWatchSnapshot = {
    enabled: false,
    plan_path: COORD_DEFAULT_JSON_PATH,
    plan_exists: false,
    plan_content: "",
    md_exists: false,
    md_content: "",
    now_s: 1100L,
  }
  assert_eq(check_coordinator_gameplan(disabled).length(), 0)

  // 2. Clean armed plan passes with 0 findings
  let clean = make_clean_coord_plan()
  let snap = snap_from_coord_plan(clean, 1100L)
  let v2 = @coord.GameplanV2::from_v1(clean)
  assert_eq(check_coordinator_gameplan({ ..snap, plan_content: v2.to_json() }).length(), 0)
  let res = check_coordinator_gameplan(snap)
  assert_eq(res.length(), 0)
}

///|
test "WD-COORD negative controls: missing/malformed plan and WD-COORD-001..008 + RAM/DISK findings" {
  let clean = make_clean_coord_plan()

  // 0. Enabled run with missing or malformed gameplan.json -> HIGH WD-COORD-003
  let f_missing = check_coordinator_gameplan({
    enabled: true,
    plan_path: COORD_DEFAULT_JSON_PATH,
    plan_exists: false,
    plan_content: "",
    md_exists: true,
    md_content: "# Orphan MD",
    now_s: 1100L,
  })
  assert_eq(f_missing.length(), 1)
  assert_eq(f_missing[0].id, "WD-COORD-003")
  assert_eq(f_missing[0].category, "coordinator")
  assert_eq(f_missing[0].severity, Severity::High)

  let f_bad_json = check_coordinator_gameplan({
    enabled: true,
    plan_path: COORD_DEFAULT_JSON_PATH,
    plan_exists: true,
    plan_content: "{invalid",
    md_exists: false,
    md_content: "",
    now_s: 1100L,
  })
  assert_eq(f_bad_json.length(), 1)
  assert_eq(f_bad_json[0].id, "WD-COORD-003")

  // 1. WD-COORD-001: >2 idle workers with unblocked queued task
  let cells_idle = clean.cells.copy()
  cells_idle.push({
    id: "w-3",
    role: @coord.CellRole::Worker,
    state: @coord.CellState::Idle,
    write_paths: ["libs/gamma"],
    assigned_task: "",
    last_progress_s: 1000,
    memory_cap_mb: 4096,
  })
  cells_idle.push({
    id: "w-4",
    role: @coord.CellRole::Worker,
    state: @coord.CellState::Idle,
    write_paths: ["libs/delta"],
    assigned_task: "",
    last_progress_s: 1000,
    memory_cap_mb: 4096,
  })
  cells_idle.push({
    id: "w-5",
    role: @coord.CellRole::Worker,
    state: @coord.CellState::Idle,
    write_paths: ["libs/eps"],
    assigned_task: "",
    last_progress_s: 1000,
    memory_cap_mb: 4096,
  })
  let tasks_backlog = clean.tasks.copy()
  tasks_backlog.push({
    id: "T3-QUEUED",
    title: "Unblocked queued task",
    wave: 1,
    priority: @coord.TaskPriority::Q1Defect,
    status: @coord.TaskStatus::Queued,
    depends_on: [],
    write_paths: ["libs/gamma"],
    assigned_cell: "",
    observed_tier: @coord.EvidenceTier::L0Empirical,
    claimed_tier: @coord.EvidenceTier::L0Empirical,
    observed_verdict: @coord.EvidenceVerdict::Unknown,
    claimed_verdict: @coord.EvidenceVerdict::Unknown,
    has_positive_control: false,
    required_tools: [],
  })
  let f_idle = check_coordinator_gameplan(
    snap_from_coord_plan({ ..clean, cells: cells_idle, tasks: tasks_backlog }, 1100L),
  )
  assert_true(f_idle.iter().any(fn(f) { f.id == "WD-COORD-001" }))

  // 2. WD-COORD-002: solo-implementor drift
  let f_solo = check_coordinator_gameplan(
    snap_from_coord_plan({ ..clean, coordinator_direct_edits: 3 }, 1100L),
  )
  assert_true(f_solo.iter().any(fn(f) { f.id == "WD-COORD-002" }))

  // 3. WD-COORD-003: Tick-0 Warden unarmed
  let f_unarmed = check_coordinator_gameplan(
    snap_from_coord_plan(
      { ..clean, warden_armed_tick0: false, tick0_receipt_sha256: "" },
      1100L,
    ),
  )
  assert_true(
    f_unarmed.iter().any(fn(f) {
      f.id == "WD-COORD-003" && f.severity == Severity::Critical
    }),
  )

  // 4. WD-COORD-004: nested write-path overlap (`libs/alpha` vs `libs/alpha/sub`)
  let cells_overlap = clean.cells.copy()
  cells_overlap[3] = { ..cells_overlap[3], write_paths: ["libs/alpha/sub"] }
  let tasks_overlap = clean.tasks.copy()
  tasks_overlap[1] = { ..tasks_overlap[1], write_paths: ["libs/alpha/sub"] }
  let f_overlap = check_coordinator_gameplan(
    snap_from_coord_plan(
      { ..clean, cells: cells_overlap, tasks: tasks_overlap },
      1100L,
    ),
  )
  assert_true(f_overlap.iter().any(fn(f) { f.id == "WD-COORD-004" }))

  // 5. WD-COORD-005: DAG cycle
  let tasks_cycle = clean.tasks.copy()
  tasks_cycle[0] = { ..tasks_cycle[0], depends_on: ["T2-FORMAL"] }
  tasks_cycle[1] = { ..tasks_cycle[1], depends_on: ["T1-IMPL"] }
  let f_cycle = check_coordinator_gameplan(
    snap_from_coord_plan({ ..clean, tasks: tasks_cycle }, 1100L),
  )
  assert_true(f_cycle.iter().any(fn(f) { f.id == "WD-COORD-005" }))

  // 6. WD-COORD-006: installed formal tool unscheduled
  let f_formal = check_coordinator_gameplan(
    snap_from_coord_plan(
      { ..clean, installed_formal_tools: ["moon_prove", "lean4"] },
      1100L,
    ),
  )
  assert_true(f_formal.iter().any(fn(f) { f.id == "WD-COORD-006" }))

  // 7. WD-COORD-007: illegal L0 -> L3 evidence upgrade
  let tasks_upgrade = clean.tasks.copy()
  tasks_upgrade[0] = {
    ..tasks_upgrade[0],
    observed_tier: @coord.EvidenceTier::L0Empirical,
    claimed_tier: @coord.EvidenceTier::L3KernelProof,
    observed_verdict: @coord.EvidenceVerdict::Passed,
    claimed_verdict: @coord.EvidenceVerdict::Proved,
  }
  let f_upgrade = check_coordinator_gameplan(
    snap_from_coord_plan({ ..clean, tasks: tasks_upgrade }, 1100L),
  )
  assert_true(f_upgrade.iter().any(fn(f) { f.id == "WD-COORD-007" }))

  // 8. WD-COORD-008: stale heartbeat + hung worker (>= 1800s)
  let f_hung = check_coordinator_gameplan(snap_from_coord_plan(clean, 3000L))
  assert_true(f_hung.iter().any(fn(f) { f.id == "WD-COORD-008" }))

  // 9. WD-COORD-RAM & WD-COORD-DISK: host budget violation
  let f_host = check_coordinator_gameplan(
    snap_from_coord_plan(
      {
        ..clean,
        host_budget: {
          free_ram_mb: 1024,
          per_cell_cap_mb: 4096,
          disk_avail_gb: 20,
          disk_stop_flag: true,
        },
      },
      1100L,
    ),
  )
  assert_true(f_host.iter().any(fn(f) { f.id == "WD-COORD-RAM" }))
  assert_true(f_host.iter().any(fn(f) { f.id == "WD-COORD-DISK" }))
}
