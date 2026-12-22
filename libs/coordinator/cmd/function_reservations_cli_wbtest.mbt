///|
fn cli_v2_plan(host_enforced : Bool) -> @coord.GameplanV2 {
  let base = @coord.sample_gameplan("cli-v2")
  let tasks = base.tasks.map(fn(t) {
    if t.id == "T1-ALPHA" {
      t
    } else {
      { ..t, write_paths: ["orders.mbt"], }
    }
  })
  let declaration = fn(
    task_id : String,
    name : String,
  ) -> @coord.FunctionDeclaration {
    {
      task_id,
      revision: "rev:a",
      complete: true,
      body_only: true,
      reads: [],
      edits: [{ logical_id: "def:shop/fn/" + name + "#1", file: "orders.mbt", }],
    }
  }
  {
    plan: { ..base, tasks, },
    functions: {
      host_enforced,
      revision: "rev:a",
      declarations: [
        declaration("T3-DEFECT-FIX", "format_address"),
        declaration("T2-FORMAL-PROVE", "calculate_tax"),
      ],
      grants: [],
    },
  }
}

///|
test "CLI lints, backfills and audits a /2 plan" {
  let run = fn(args : Array[String]) {
    dispatch_cli_with_providers(
      ["coordinator", ..args],
      FixedCliClock::{ now_s: 1000L, },
      FixedCliTreeResolver::{ head_tree: "", },
    )
  }
  for case in [(true, 2), (false, 1)] {
    let (host_enforced, expected) = case
    let raw = cli_v2_plan(host_enforced).to_json()
    assert_eq(run(["lint", "--plan-only", "--json", raw]).0, 0)
    assert_eq(run(["status", "--json", raw]).0, 0)
    let (rc, out) = run(["backfill", "--json", raw])
    assert_eq(rc, 0)
    guard! @json.parse(out) is Object(root)
    guard! root.get("gameplan") is Some(next)
    guard! root.get("decisions") is Some(Array(decisions))
    assert_eq(decisions.length(), expected)
    let (audit_rc, _) = run(["audit", "--strict", "--json", next.stringify()])
    assert_eq(audit_rc, 0)
    assert_true(next.stringify().contains("selune-coordinator-gameplan/2"))
  }
  // Backfill on a /1 plan keeps its schema and output fields.
  let v1 = @coord.sample_gameplan("cli-v1").to_json()
  let (rc, out) = run(["backfill", "--json", v1])
  assert_eq(rc, 0)
  assert_true(out.contains("selune-coordinator-gameplan/1"))
  assert_false(out.contains("waiting"))
}
