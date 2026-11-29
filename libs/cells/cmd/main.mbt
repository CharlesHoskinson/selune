///|
/// Pure MoonBit 1.0 RC1 Native CLI Entrypoint for Agent Worktree Cells Controller.
/// Supports ALL subcommands:
///   --root <ROOT> {init-hub, create, create-batch, run, submit, abandon, renew-lease,
///                  land, land-batch, reclaim, reconcile, evict, gc, metrics, list,
///                  verify-gates, test-conformance, test-gc-regressions}

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "exit"

///|
fn print_usage() -> Unit {
  let u =
    #|Usage: cells_ctl --root <ROOT> <subcommand> [options]
    #|
    #|Subcommands:
    #|  init-hub [--high-water-bytes N] [--max-cells N] [--allow-nonempty]
    #|  create --task <TASK> [--base <REF>] [--golden-build <DIR>] [--lease-ms N]
    #|  create-batch --base <REF> --prefix <PREFIX> --count <N>
    #|  run --cell <ID> [--no-submit] [--renew-interval-ms N] [--lease-ms N] [--timeout-ms N] [--moon-home DIR] -- <CMD...>
    #|  submit --cell <ID> [--reason <STR>]
    #|  abandon --cell <ID> [--reason <STR>]
    #|  renew-lease --cell <ID> [--ttl-ms N]
    #|  land --cell <ID> [--recreate-on-conflict] [--use-validate-runner] --validator <CMD...>
    #|  land-batch (--cells <ID1,ID2,...> | --cell <ID>...) [--recreate-on-conflict] [--use-validate-runner] --validator <CMD...>
    #|  reclaim --cell <ID> [--dry-run] [--reason <STR>] [--takeover] [--drop-candidate-ref]
    #|  reconcile [--dry-run]
    #|  evict [--dry-run]
    #|  gc [--prune-now]
    #|  metrics
    #|  list [--state <STATE>]
    #|  verify-gates
    #|  test-conformance [--spec <PATH>]
    #|  test-gc-regressions
  println(u)
}

///|
fn fail_json(e : HostError) -> Int {
  println(json_obj([("error", @cells.json_str(e.tag())), ("message", @cells.json_str(e.message()))]))
  1
}

///|
fn run_cli(args : Array[String]) -> Int {
  // Skip argv[0]
  let mut i = if args.length() > 0 { 1 } else { 0 }
  let mut root_dir : String? = None
  let mut subcmd : String? = None
  let rest : Array[String] = []

  while i < args.length() {
    let tok = args[i]
    if subcmd is None {
      if tok == "--root" && i + 1 < args.length() {
        root_dir = Some(args[i + 1])
        i = i + 2
        continue
      }
      if tok == "-h" || tok == "--help" {
        print_usage()
        return 0
      }
      subcmd = Some(tok)
      i = i + 1
    } else {
      rest.push(tok)
      i = i + 1
    }
  }

  let cmd = match subcmd {
    Some(c) => c
    None => {
      print_usage()
      return 2
    }
  }

  // Standalone test/verification subcommands do not require --root
  if cmd == "verify-gates" {
    return run_verify_gates_cli(include_opus_regressions=true)
  }
  if cmd == "test-gc-regressions" {
    match verify_opus_01b_gc_regressions() {
      Ok(j) => {
        println("[PASS] opus_01b_gc_regressions")
        println(j)
        return 0
      }
      Err(e) => {
        println("[FAIL] opus_01b_gc_regressions: " + e.tag() + ": " + e.message())
        return 1
      }
    }
  }
  if cmd == "test-conformance" {
    let mut spec_path : String? = None
    let mut k = 0
    while k < rest.length() {
      if rest[k] == "--spec" && k + 1 < rest.length() {
        spec_path = Some(rest[k + 1])
        k = k + 2
      } else {
        k = k + 1
      }
    }
    return run_test_conformance_cli(spec_path)
  }

  // Allow --root to appear after subcommand too for ergonomic CLI use
  let filtered : Array[String] = []
  let mut j = 0
  let mut after_dd = false
  while j < rest.length() {
    if rest[j] == "--" {
      after_dd = true
      filtered.push(rest[j])
      j = j + 1
    } else if !after_dd && rest[j] == "--root" && j + 1 < rest.length() {
      root_dir = Some(rest[j + 1])
      j = j + 2
    } else {
      filtered.push(rest[j])
      j = j + 1
    }
  }

  let root = match root_dir {
    Some(r) if r.length() > 0 => r
    _ => {
      println(json_obj([("error", @cells.json_str("UsageError")), ("message", @cells.json_str("--root <ROOT> is required for " + cmd))]))
      return 2
    }
  }
  let mgr = WorktreeCellsManager::new(root)

  if cmd == "init-hub" {
    let mut high_water = 10_737_418_240L
    let mut max_cells = 2000
    let mut allow_nonempty = false
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--high-water-bytes" && k + 1 < filtered.length() {
        high_water = parse_i64_strict(filtered[k + 1]).unwrap_or(high_water)
        k = k + 2
      } else if filtered[k] == "--max-cells" && k + 1 < filtered.length() {
        max_cells = parse_int_strict(filtered[k + 1]).unwrap_or(max_cells)
        k = k + 2
      } else if filtered[k] == "--allow-nonempty" {
        allow_nonempty = true
        k = k + 1
      } else {
        k = k + 1
      }
    }
    match mgr.init_hub(high_water_bytes=high_water, max_cells~, allow_nonempty~) {
      Ok(info) => { println(info.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "create" {
    let mut task = ""
    let mut base : String? = None
    let mut golden : String? = None
    let mut lease_ms : Int64? = None
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--task" && k + 1 < filtered.length() {
        task = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--base" && k + 1 < filtered.length() {
        base = Some(filtered[k + 1]); k = k + 2
      } else if filtered[k] == "--golden-build" && k + 1 < filtered.length() {
        golden = Some(filtered[k + 1]); k = k + 2
      } else if filtered[k] == "--lease-ms" && k + 1 < filtered.length() {
        lease_ms = parse_i64_strict(filtered[k + 1]); k = k + 2
      } else {
        k = k + 1
      }
    }
    if task.length() == 0 {
      return fail_json(CellErr("create requires --task <TASK>"))
    }
    match mgr.create_cell(task~, base~, golden_build_dir=golden, lease_ms~) {
      Ok(rec) => { println(rec.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "create-batch" {
    let mut base : String? = None
    let mut prefix = "task-"
    let mut count = 0
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--base" && k + 1 < filtered.length() {
        base = Some(filtered[k + 1]); k = k + 2
      } else if filtered[k] == "--prefix" && k + 1 < filtered.length() {
        prefix = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--count" && k + 1 < filtered.length() {
        count = parse_int_strict(filtered[k + 1]).unwrap_or(0); k = k + 2
      } else {
        k = k + 1
      }
    }
    let ids : Array[String] = []
    let mut idx = 0
    while idx < count {
      match mgr.create_cell(task=prefix + idx.to_string(), base~) {
        Ok(rec) => ids.push(rec.cell)
        Err(e) => return fail_json(e)
      }
      idx = idx + 1
    }
    println(json_obj([("count", ids.length().to_string()), ("cells", json_str_arr(ids))]))
    0
  } else if cmd == "run" {
    let mut cell = ""
    let mut no_submit = false
    let mut renew_ms = 1000
    let mut lease_ms : Int64? = None
    let mut timeout_ms = 120_000
    let mut moon_home : String? = None
    let inner : Array[String] = []
    let mut in_cmd = false
    let mut k = 0
    while k < filtered.length() {
      let tok = filtered[k]
      if in_cmd {
        inner.push(tok); k = k + 1
      } else if tok == "--" {
        in_cmd = true; k = k + 1
      } else if tok == "--cell" && k + 1 < filtered.length() {
        cell = filtered[k + 1]; k = k + 2
      } else if tok == "--no-submit" {
        no_submit = true; k = k + 1
      } else if tok == "--renew-interval-ms" && k + 1 < filtered.length() {
        renew_ms = parse_int_strict(filtered[k + 1]).unwrap_or(1000); k = k + 2
      } else if tok == "--lease-ms" && k + 1 < filtered.length() {
        lease_ms = parse_i64_strict(filtered[k + 1]); k = k + 2
      } else if tok == "--timeout-ms" && k + 1 < filtered.length() {
        timeout_ms = parse_int_strict(filtered[k + 1]).unwrap_or(120_000); k = k + 2
      } else if tok == "--moon-home" && k + 1 < filtered.length() {
        moon_home = Some(filtered[k + 1]); k = k + 2
      } else {
        in_cmd = true
        inner.push(tok)
        k = k + 1
      }
    }
    if cell.length() == 0 || inner.length() == 0 {
      return fail_json(CellErr("run requires --cell <ID> -- <CMD...>"))
    }
    match mgr.run_supervised_cell(
      cell, inner, renew_interval_ms=renew_ms, lease_ms~, timeout_ms~,
      auto_submit=!no_submit, moon_home~,
    ) {
      Ok(res) => { println(res.to_json()); if res.returncode == 0 { 0 } else { 1 } }
      Err(e) => fail_json(e)
    }
  } else if cmd == "submit" {
    let mut cell = ""
    let mut reason = "cli_submit"
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--cell" && k + 1 < filtered.length() {
        cell = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--reason" && k + 1 < filtered.length() {
        reason = filtered[k + 1]; k = k + 2
      } else {
        k = k + 1
      }
    }
    if cell.length() == 0 {
      return fail_json(CellErr("submit requires --cell <ID>"))
    }
    match mgr.supervisor_publish(cell, reason~) {
      Ok(rec) => { println(rec.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "abandon" {
    let mut cell = ""
    let mut reason = "cli_abandon"
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--cell" && k + 1 < filtered.length() {
        cell = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--reason" && k + 1 < filtered.length() {
        reason = filtered[k + 1]; k = k + 2
      } else {
        k = k + 1
      }
    }
    if cell.length() == 0 {
      return fail_json(CellErr("abandon requires --cell <ID>"))
    }
    match mgr.abandon_cell(cell, reason~) {
      Ok(rec) => { println(rec.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "renew-lease" {
    let mut cell = ""
    let mut ttl_ms : Int64? = None
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--cell" && k + 1 < filtered.length() {
        cell = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--ttl-ms" && k + 1 < filtered.length() {
        ttl_ms = parse_i64_strict(filtered[k + 1]); k = k + 2
      } else {
        k = k + 1
      }
    }
    if cell.length() == 0 {
      return fail_json(CellErr("renew-lease requires --cell <ID>"))
    }
    match mgr.renew_cell_lease(cell, ttl_ms~) {
      Ok(rec) => { println(rec.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "land" {
    let mut cell = ""
    let mut recreate_on_conflict = false
    let mut use_validate_runner = false
    let validator : Array[String] = []
    let mut in_val = false
    let mut k = 0
    while k < filtered.length() {
      let tok = filtered[k]
      if tok == "--cell" && !in_val && k + 1 < filtered.length() {
        cell = filtered[k + 1]; k = k + 2
      } else if tok == "--recreate-on-conflict" && !in_val {
        recreate_on_conflict = true; k = k + 1
      } else if tok == "--use-validate-runner" && !in_val {
        use_validate_runner = true; k = k + 1
      } else if tok == "--validator" {
        in_val = true; k = k + 1
      } else if in_val {
        if tok == "--cell" && cell.length() == 0 && k + 1 < filtered.length() {
          cell = filtered[k + 1]; in_val = false; k = k + 2
        } else {
          validator.push(tok); k = k + 1
        }
      } else {
        k = k + 1
      }
    }
    if cell.length() == 0 || validator.length() == 0 {
      return fail_json(ValidationRequired("land requires --cell <ID> and non-empty --validator <CMD...>"))
    }
    match mgr.land_candidate(
      cell,
      validator_cmd=validator,
      recreate_on_conflict~,
      use_validate_runner~,
    ) {
      Ok(res) => { println(res.to_json()); if res.status == "landed" { 0 } else { 1 } }
      Err(e) => fail_json(e)
    }
  } else if cmd == "land-batch" {
    let cell_ids : Array[String] = []
    let mut recreate_on_conflict = false
    let mut use_validate_runner = false
    let validator : Array[String] = []
    let mut in_val = false
    let mut k = 0
    while k < filtered.length() {
      let tok = filtered[k]
      if !in_val && tok == "--cells" && k + 1 < filtered.length() {
        let csv = filtered[k + 1]
        let mut start = 0
        let mut p = 0
        while p <= csv.length() {
          if p == csv.length() || csv[p].to_int() == 44 {
            let item = str_trim(str_slice(csv, start, p))
            if item.length() > 0 { cell_ids.push(item) }
            start = p + 1
          }
          p = p + 1
        }
        k = k + 2
      } else if !in_val && tok == "--cell" && k + 1 < filtered.length() {
        let item = str_trim(filtered[k + 1])
        if item.length() > 0 { cell_ids.push(item) }
        k = k + 2
      } else if !in_val && tok == "--recreate-on-conflict" {
        recreate_on_conflict = true; k = k + 1
      } else if !in_val && tok == "--use-validate-runner" {
        use_validate_runner = true; k = k + 1
      } else if tok == "--validator" {
        in_val = true; k = k + 1
      } else if in_val {
        validator.push(tok); k = k + 1
      } else {
        k = k + 1
      }
    }
    if cell_ids.length() == 0 || validator.length() == 0 {
      return fail_json(
        ValidationRequired("land-batch requires --cells <ID1,ID2,...> (or --cell <ID>...) and non-empty --validator <CMD...>")
      )
    }
    match mgr.converge_batch(
      cell_ids,
      validator_cmd=validator,
      recreate_on_conflict~,
      use_validate_runner~,
    ) {
      Ok(res) => {
        println(res.to_json())
        if res.conflicts.length() == 0 && res.validation_failed.length() == 0 && res.landed.length() == cell_ids.length() {
          0
        } else {
          1
        }
      }
      Err(e) => fail_json(e)
    }
  } else if cmd == "reclaim" {
    let mut cell = ""
    let mut dry_run = false
    let mut reason = "cli_reclaim"
    let mut takeover = false
    let mut drop_cand = false
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--cell" && k + 1 < filtered.length() {
        cell = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--dry-run" {
        dry_run = true; k = k + 1
      } else if filtered[k] == "--reason" && k + 1 < filtered.length() {
        reason = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--takeover" {
        takeover = true; k = k + 1
      } else if filtered[k] == "--drop-candidate-ref" {
        drop_cand = true; k = k + 1
      } else {
        k = k + 1
      }
    }
    if cell.length() == 0 {
      return fail_json(CellErr("reclaim requires --cell <ID>"))
    }
    match mgr.reclaim_cell(cell, reason~, dry_run~, drop_candidate_ref=drop_cand, takeover~) {
      Ok(res) => { println(res.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "reconcile" {
    let mut dry_run = false
    for tok in filtered {
      if tok == "--dry-run" { dry_run = true }
    }
    match mgr.reconcile(dry_run~) {
      Ok(rep) => { println(rep.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "evict" {
    let mut dry_run = false
    for tok in filtered {
      if tok == "--dry-run" { dry_run = true }
    }
    match mgr.evict_under_pressure(dry_run~) {
      Ok(rep) => { println(rep.to_json()); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "gc" {
    let mut prune_now = false
    for tok in filtered {
      if tok == "--prune-now" { prune_now = true }
    }
    match mgr.run_hub_gc(prune_now~) {
      Ok(ms) => { println(json_obj([("elapsed_ms", ms.to_string()), ("prune_now", json_bool(prune_now))])); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "metrics" {
    match mgr.collect_metrics_json() {
      Ok(j) => { println(j); 0 }
      Err(e) => fail_json(e)
    }
  } else if cmd == "list" {
    let mut state_filter : String? = None
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--state" && k + 1 < filtered.length() {
        state_filter = Some(filtered[k + 1]); k = k + 2
      } else {
        k = k + 1
      }
    }
    match mgr.db.list_cells(state=state_filter) {
      Ok(rows) => {
        let items : Array[String] = []
        for r in rows { items.push(r.to_json()) }
        println(json_raw_arr(items))
        0
      }
      Err(e) => fail_json(e)
    }
  } else {
    println(json_obj([("error", @cells.json_str("UnknownCommand")), ("message", @cells.json_str("unknown subcommand: " + cmd))]))
    2
  }
}

///|
fn main {
  let code = run_cli(@env.args())
  if code != 0 {
    ffi_exit(code)
  }
}
