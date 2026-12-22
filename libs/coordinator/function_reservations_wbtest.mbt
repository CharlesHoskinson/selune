///|
let fmt : FunctionRef = {
  logical_id: "def:shop/fn/format_address#1",
  file: "orders.mbt",
}

///|
let tax : FunctionRef = {
  logical_id: "def:shop/fn/calculate_tax#2",
  file: "orders.mbt",
}

///|
let shared : FunctionRef = {
  logical_id: "def:shop/method/Order::total#3",
  file: "orders.mbt",
}

///|
fn declaring(
  task_id : String,
  edits : Array[FunctionRef],
  reads~ : Array[FunctionRef] = [],
) -> FunctionDeclaration {
  { task_id, revision: "rev:a", complete: true, body_only: true, reads, edits, }
}

///|
/// The issue's example: T3 edits format_address, T2 edits calculate_tax.
fn reservation_plan(
  t2_path~ : String = "orders.mbt",
  t3~ : FunctionDeclaration = declaring("T3-DEFECT-FIX", [fmt]),
  t2~ : FunctionDeclaration = declaring("T2-FORMAL-PROVE", [tax]),
) -> GameplanV2 {
  let base = sample_gameplan("reservations")
  let tasks = base.tasks.map(fn(t) {
    match t.id {
      "T3-DEFECT-FIX" => { ..t, write_paths: ["orders.mbt"], }
      "T2-FORMAL-PROVE" => { ..t, write_paths: [t2_path], }
      _ => t
    }
  })
  {
    plan: { ..base, tasks, },
    functions: {
      host_enforced: true,
      revision: "rev:a",
      declarations: [t3, t2],
      grants: [],
    },
  }
}

///|
fn assigned(result : BackfillV2) -> Array[String] {
  result.decisions.map(fn(d) { d.task_id })
}

///|
fn with_cell(
  gp : GameplanV2,
  id : String,
  change : (CellRecord) -> CellRecord,
) -> GameplanV2 {
  let cells = gp.plan.cells.map(fn(c) { if c.id == id { change(c) } else { c } })
  { ..gp, plan: { ..gp.plan, cells, }, }
}

///|
fn with_task(
  gp : GameplanV2,
  id : String,
  change : (TaskRecord) -> TaskRecord,
) -> GameplanV2 {
  let tasks = gp.plan.tasks.map(fn(t) { if t.id == id { change(t) } else { t } })
  { ..gp, plan: { ..gp.plan, tasks, }, }
}

///|
/// The host closes T3 and, if asked, removes its reservation.
fn finish_t3(gp : GameplanV2, release~ : Bool) -> GameplanV2 {
  let gp = with_task(gp, "T3-DEFECT-FIX", fn(t) {
    {
      ..t,
      status: Done,
      assigned_cell: "",
      observed_verdict: Passed,
      claimed_verdict: Passed,
      has_positive_control: true,
    }
  })
  let gp = with_cell(gp, "impl-02", fn(c) {
    { ..c, state: Idle, assigned_task: "", }
  })
  if release {
    let grants = gp.functions.grants.filter(fn(g) { g.cell_id != "impl-02" })
    { ..gp, functions: { ..gp.functions, grants, }, }
  } else {
    gp
  }
}

///|
test "independent edits in one file go to two workers, with a shared read" {
  let gp = reservation_plan(
    t3=declaring("T3-DEFECT-FIX", [fmt], reads=[shared]),
    t2=declaring("T2-FORMAL-PROVE", [tax], reads=[shared]),
  )
  let result = schedule_backfill_v2(gp, now_s=1000L)
  assert_eq(assigned(result), ["T3-DEFECT-FIX", "T2-FORMAL-PROVE"])
  assert_true(result.waiting.is_empty())
  let grants = result.next.functions.grants
  assert_eq(grants.map(fn(g) { g.cell_id }), ["impl-02", "impl-03"])
  assert_eq(grants.map(fn(g) { g.edits }), [[fmt], [tax]])
  // No worker receives the file itself.
  assert_true(result.next.plan.cells[3].write_paths.is_empty())
  assert_true(result.next.plan.cells[4].write_paths.is_empty())
  let audit = evaluate_gameplan_v2(result.next, 1000L)
  assert_true(audit.ok)
  assert_eq(audit.idle_workers, 0)
  assert_true(
    schedule_backfill_v2(result.next, now_s=1000L).decisions.is_empty(),
  )
}

///|
test "a function conflict names the function and stays until release" {
  for
    t3 in [
      declaring("T3-DEFECT-FIX", [fmt], reads=[tax]),
      declaring("T3-DEFECT-FIX", [fmt, tax]),
    ] {
    let first = schedule_backfill_v2(reservation_plan(t3~), now_s=1000L)
    assert_eq(assigned(first), ["T3-DEFECT-FIX"])
    assert_eq(first.waiting.length(), 1)
    assert_eq(first.waiting[0].task_id, "T2-FORMAL-PROVE")
    assert_eq(first.waiting[0].function, tax)
    assert_eq(first.waiting[0].holder_task, "T3-DEFECT-FIX")
    let mut current = first.next
    for _ in 0..<3 {
      let again = schedule_backfill_v2(current, now_s=1000L)
      assert_true(again.decisions.is_empty())
      assert_eq(again.waiting, first.waiting)
      current = again.next
    }
    // The worker is idle, but its reservation still counts.
    let held = schedule_backfill_v2(
      finish_t3(current, release=false),
      now_s=1000L,
    )
    assert_true(held.decisions.is_empty())
    assert_eq(held.waiting.length(), 1)
    let released = schedule_backfill_v2(
      finish_t3(current, release=true),
      now_s=1000L,
    )
    assert_eq(assigned(released), ["T2-FORMAL-PROVE"])
  }
}

///|
test "the audit rejects conflicting grants and names the function" {
  let good = schedule_backfill_v2(reservation_plan(), now_s=1000L).next
  assert_true(evaluate_gameplan_v2(good, 1000L).ok)
  for extra in [([tax], []), ([], [tax])] {
    let (reads, edits) = extra
    let all_edits = [fmt, ..edits]
    let declarations = good.functions.declarations.map(fn(d) {
      if d.task_id == "T3-DEFECT-FIX" {
        { ..d, reads, edits: all_edits, }
      } else {
        d
      }
    })
    let grants = good.functions.grants.map(fn(g) {
      if g.task_id == "T3-DEFECT-FIX" {
        { ..g, reads, edits: all_edits, }
      } else {
        g
      }
    })
    let bad = {
      ..good,
      functions: { ..good.functions, declarations, grants, },
    }
    let audit = evaluate_gameplan_v2(bad, 1000L)
    assert_false(audit.ok)
    assert_eq(audit.critical_count, 1)
    assert_eq(audit.findings[0].code, "WD-COORD-004")
    assert_true(audit.findings[0].message.contains(tax.logical_id))
  }
}

///|
test "a declared read in another file delays the edit's reader" {
  let moved = { ..tax, file: "tax.mbt", }
  let reading = reservation_plan(
    t2_path="tax.mbt",
    t2=declaring("T2-FORMAL-PROVE", [moved], reads=[fmt]),
  )
  let result = schedule_backfill_v2(reading, now_s=1000L)
  assert_eq(assigned(result), ["T3-DEFECT-FIX"])
  assert_eq(result.waiting.map(fn(w) { w.function }), [fmt])
  assert_eq(result.waiting[0].requested, "read")
  let free = reservation_plan(
    t2_path="tax.mbt",
    t2=declaring("T2-FORMAL-PROVE", [moved]),
  )
  assert_eq(schedule_backfill_v2(free, now_s=1000L).decisions.length(), 2)
}

///|
test "without host support or usable declarations the path rules apply" {
  let moved = { ..tax, file: "tax.mbt", }
  for case in [("orders.mbt", tax, 1), ("tax.mbt", moved, 2)] {
    let (t2_path, edit, expected) = case
    let gp = reservation_plan(t2_path~, t2=declaring("T2-FORMAL-PROVE", [edit]))
    let functions = gp.functions
    let t3 = functions.declarations[0]
    let t2 = functions.declarations[1]
    let variants : Array[FunctionReservations] = [
      { ..functions, host_enforced: false, },
      { ..functions, revision: "", },
      { ..functions, declarations: [t2], },
      { ..functions, declarations: [t3], },
      { ..functions, declarations: [], },
      { ..functions, declarations: [t3, t2, t2], },
      { ..functions, declarations: [t3, { ..t2, complete: false, }], },
      { ..functions, declarations: [t3, { ..t2, body_only: false, }], },
      { ..functions, declarations: [t3, { ..t2, revision: "rev:old", }], },
      { ..functions, declarations: [t3, { ..t2, edits: [], }], },
      {
        ..functions,
        declarations: [
          t3,
          { ..t2, edits: [{ ..edit, logical_id: "calculate_tax", }], },
        ],
      },
      {
        ..functions,
        declarations: [t3, { ..t2, edits: [{ ..edit, file: "else.mbt", }], }],
      },
    ]
    for variant in variants {
      let plan = { ..gp, functions: variant, }
      let result = schedule_backfill_v2(plan, now_s=1000L)
      assert_eq(result.decisions.length(), expected)
      assert_eq(result.decisions[0].task_id, "T3-DEFECT-FIX")
      assert_true(evaluate_gameplan_v2(result.next, 1000L).ok)
    }
    // Same result as the /1 scheduler when the host has no support.
    let (v1, decisions) = schedule_backfill_i64(gp.plan, now_s=1000L)
    let off = schedule_backfill_v2(
      { ..gp, functions: variants[0], },
      now_s=1000L,
    )
    assert_eq(off.next.plan, v1)
    assert_eq(off.decisions, decisions)
    assert_eq(off.path_fallbacks.length(), 2)
  }
}

///|
test "one function in two files is ambiguous for every task that names it" {
  let elsewhere = { ..tax, file: "tax.mbt", }
  let gp = reservation_plan(
    t3=declaring("T3-DEFECT-FIX", [fmt], reads=[elsewhere]),
  )
  let result = schedule_backfill_v2(gp, now_s=1000L)
  assert_eq(result.path_fallbacks.length(), 2)
  assert_eq(result.decisions.length(), 1)
}

///|
test "a path grant over the file blocks reservations unless its holder is idle" {
  for grant in ["orders.mbt", "ORDERS.mbt"] {
    let busy = with_cell(reservation_plan(), "impl-01", fn(c) {
      { ..c, write_paths: ["libs/alpha", grant], }
    })
    let blocked = schedule_backfill_v2(busy, now_s=1000L)
    assert_true(blocked.decisions.is_empty())
    assert_eq(blocked.waiting.length(), 2)
    assert_true(blocked.waiting.iter().all(fn(w) { w.held == "path" }))
  }
  let idle = with_cell(reservation_plan(), "impl-03", fn(c) {
    { ..c, write_paths: ["orders.mbt"], }
  })
  let result = schedule_backfill_v2(idle, now_s=1000L)
  assert_eq(assigned(result), ["T3-DEFECT-FIX"])
  assert_eq(result.decisions[0].cell_id, "impl-03")
  assert_eq(result.waiting.map(fn(w) { w.task_id }), ["T2-FORMAL-PROVE"])
  assert_true(evaluate_gameplan_v2(result.next, 1000L).ok)
}

///|
test "a path task waits for a reservation in its file" {
  let gp = reservation_plan()
  let only_t3 = {
    ..gp,
    functions: { ..gp.functions, declarations: [gp.functions.declarations[0]], },
  }
  let result = schedule_backfill_v2(only_t3, now_s=1000L)
  assert_eq(assigned(result), ["T3-DEFECT-FIX"])
  assert_eq(result.waiting[0].requested, "path")
  assert_eq(result.waiting[0].function, fmt)
}

///|
test "dependencies and frozen paths still apply" {
  let dependent = with_task(reservation_plan(), "T2-FORMAL-PROVE", fn(t) {
    { ..t, depends_on: ["T3-DEFECT-FIX"], }
  })
  assert_eq(assigned(schedule_backfill_v2(dependent, now_s=1000L)), [
    "T3-DEFECT-FIX",
  ])
  let gp = reservation_plan()
  let frozen = { ..gp, plan: { ..gp.plan, frozen_paths: ["orders.mbt"], }, }
  assert_true(schedule_backfill_v2(frozen, now_s=1000L).decisions.is_empty())
  // A freeze that arrives after the grant is an audit failure.
  let running = schedule_backfill_v2(gp, now_s=1000L).next
  let late = {
    ..running,
    plan: { ..running.plan, frozen_paths: ["orders.mbt"], },
  }
  assert_false(evaluate_gameplan_v2(late, 1000L).ok)
}

///|
test "the audit rejects grants that the plan does not support" {
  let good = schedule_backfill_v2(reservation_plan(), now_s=1000L).next
  let functions = good.functions
  let g = functions.grants[0]
  let rest = functions.grants[1]
  let bad : Array[FunctionReservations] = [
    { ..functions, host_enforced: false, },
    { ..functions, declarations: [], },
    { ..functions, grants: [], },
    { ..functions, grants: [g, g, rest], },
    { ..functions, grants: [{ ..g, cell_id: "nobody", }, rest], },
    { ..functions, grants: [{ ..g, cell_id: "warden", }, rest], },
    { ..functions, grants: [{ ..g, task_id: "T9", }, rest], },
    { ..functions, grants: [{ ..g, edits: [], }, rest], },
    { ..functions, grants: [{ ..g, reads: [shared], }, rest], },
    {
      ..functions,
      grants: [{ ..g, edits: [{ ..fmt, file: "else.mbt", }], }, rest],
    },
  ]
  for variant in bad {
    let gp = { ..good, functions: variant, }
    assert_false(evaluate_gameplan_v2(gp, 1000L).ok)
    assert_true(schedule_backfill_v2(gp, now_s=1000L).decisions.is_empty())
  }
  // A path grant over a reserved function is a conflict too.
  let covered = with_cell(good, "impl-01", fn(c) {
    { ..c, write_paths: ["libs/alpha", "orders.mbt"], }
  })
  assert_false(evaluate_gameplan_v2(covered, 1000L).ok)
}

///|
test "function IDs must be full logical IDs" {
  for
    id in [
      "def:shop/fn/tax#1", "def:libs/shop/method/T::f#12", "def:shop/fn/a#0",
    ] {
    assert_true(valid_function_id(id))
  }
  for
    id in [
      "", "tax", "def:shop/fn/tax", "def:shop/fn/tax#", "def:shop/fn/tax#1x", "def:shop/struct/T#1",
      "def:fn/tax#1", "def:/fn/tax#1", "def:shop/fn/#1", "def:shop/fn/a#1#2", "def:shop/fn/a b#1",
    ] {
    assert_false(valid_function_id(id))
  }
  assert_true(
    function_file_key({ ..tax, file: "pkg.generated.mbti", }) is Err(_),
  )
  assert_true(function_file_key({ ..tax, file: "../orders.mbt", }) is Err(_))
}

///|
test "the /2 codec is strict and keeps /1 plans unchanged" {
  let gp = schedule_backfill_v2(reservation_plan(), now_s=1000L).next
  let text = gp.to_json()
  assert_eq(parse_gameplan_v2_json(text), Ok(gp))
  assert_true(parse_any_gameplan_json(text) is Ok(V2(_)))
  // A /1 reader refuses /2, and a /2 reader refuses /1.
  assert_true(parse_gameplan_json(text) is Err(_))
  let v1 = gp.plan.to_json()
  assert_true(parse_gameplan_v2_json(v1) is Err(_))
  assert_true(parse_any_gameplan_json(v1) is Ok(V1(_)))
  assert_eq(GameplanV2::from_v1(gp.plan).plan, gp.plan)
  // A host that states nothing has no support.
  let silent = text.replace(old="\"host_enforced\":true,", new="")
  assert_true(
    parse_gameplan_v2_json(silent)
    is Ok({ functions: { host_enforced: false, .. }, .. }),
  )
  for
    change in [
      ("\"host_enforced\":true", "\"host_enforced\":\"yes\""),
      ("\"host_enforced\":true", "\"host_enforces\":true"),
      ("\"complete\":true", "\"complete\":1"),
      ("\"body_only\":true", "\"extra\":true"),
      ("gameplan/2", "gameplan/3"),
    ] {
    let changed = text.replace(old=change.0, new=change.1)
    assert_not_eq(changed, text)
    assert_true(parse_any_gameplan_json(changed) is Err(_))
  }
}

///|
/// Total and maximum wait, in ticks, for the same arrivals, durations and
/// workers. Task i arrives at tick i / 2 and runs for 3 ticks.
fn simulate_waits(host_enforced : Bool) -> (Int32, Int32) {
  let base = reservation_plan()
  let count = 6
  let template = base.plan.tasks[2]
  let done : Array[Bool] = Array::make(count, false)
  let mut gp : GameplanV2 = {
    plan: {
      ..base.plan,
      installed_formal_tools: [],
      tasks: [base.plan.tasks[0]],
    },
    functions: { ..base.functions, host_enforced, declarations: [], },
  }
  let started : Array[Int32] = Array::make(count, -1)
  for tick in 0..<60 {
    for i in 0..<count {
      let id = "W" + i.to_string()
      if i / 2 == tick {
        gp.plan.tasks.push({ ..template, id, })
        gp.functions.declarations.push(
          declaring(id, [
            { ..fmt, logical_id: "def:shop/fn/f#" + i.to_string(), },
          ]),
        )
      }
      if started[i] >= 0 && !done[i] && tick - started[i] == 3 {
        done[i] = true
        let cell = gp.plan.tasks
          .iter()
          .find_first(fn(t) { t.id == id })
          .unwrap().assigned_cell
        gp = with_task(gp, id, fn(t) {
          {
            ..t,
            status: Done,
            assigned_cell: "",
            observed_verdict: Passed,
            claimed_verdict: Passed,
            has_positive_control: true,
          }
        })
        gp = with_cell(gp, cell, fn(c) {
          { ..c, state: Idle, assigned_task: "", write_paths: [], }
        })
        let grants = gp.functions.grants.filter(fn(g) { g.cell_id != cell })
        gp = { ..gp, functions: { ..gp.functions, grants, }, }
      }
    }
    let result = schedule_backfill_v2(gp, now_s=1000L)
    for d in result.decisions {
      for i in 0..<count {
        if d.task_id == "W" + i.to_string() {
          started[i] = tick
        }
      }
    }
    gp = result.next
  }
  let mut total = 0
  let mut longest = 0
  for i in 0..<count {
    guard started[i] >= 0 else { abort("task never started") }
    let wait = started[i] - i / 2
    total += wait
    if wait > longest {
      longest = wait
    }
  }
  (total, longest)
}

///|
test "function reservations shorten the wait for the same work" {
  // Six tasks, two free workers, one file.
  assert_eq(simulate_waits(false), (39, 13))
  assert_eq(simulate_waits(true), (12, 4))
}
