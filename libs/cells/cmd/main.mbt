///|
/// Pure MoonBit 1.0 RC1 Native CLI Entrypoint for Agent Worktree Cells Controller.
/// Supports ALL subcommands:
///   --root <ROOT> {init-hub, create, create-batch, run, submit, abandon, renew-lease,
///                  land, land-batch, reclaim, reconcile, evict, gc, metrics, list,
///                  verify-gates, test-conformance, test-gc-regressions}

///|
extern "c" fn ffi_exit(code : Int) -> Unit = "exit"

///|
fn usage_text() -> String {
  let u =
    #|Usage: cells_ctl --root <ROOT> <subcommand> [options]
    #|
    #|Subcommands:
    #|  init-hub [--high-water-bytes N] [--max-cells N] [--allow-nonempty] [--author-name <NAME>] [--author-email <EMAIL>]
    #|  create --task <TASK> [--base <REF>] [--golden-build <DIR>] [--lease-ms N]
    #|  create-batch --base <REF> --prefix <PREFIX> --count <N> [--golden-build <DIR>] [--lease-ms N]
    #|  run --cell <ID> [--no-submit] [--renew-interval-ms N] [--lease-ms N] [--timeout-ms N] [--tasks-max N] [--moon-home DIR] [--elan-home DIR] [--ro-bind PATH]... -- <CMD...>
    #|  submit --cell <ID> [--reason <STR>]
    #|  abandon --cell <ID> [--reason <STR>]
    #|  renew-lease --cell <ID> [--ttl-ms N]
    #|  land --cell <ID> [--recreate-on-conflict] [--use-validate-runner] [--allow-mbti-theirs] [--timeout-ms N] [--tasks-max N] [--elan-home DIR] [--ro-bind PATH]... --validator <CMD...>
    #|  land-batch (--cells <ID1,ID2,...> | --cell <ID>...) [--recreate-on-conflict] [--use-validate-runner] [--allow-mbti-theirs] [--timeout-ms N] [--tasks-max N] [--elan-home DIR] [--ro-bind PATH]... --validator <CMD...>
    #|  reclaim --cell <ID> [--dry-run] [--reason <STR>] [--takeover] [--drop-candidate-ref]
    #|  reconcile [--dry-run]
    #|  evict [--dry-run]
    #|  gc [--prune-now]
    #|  metrics
    #|  list [--state <STATE>]
    #|  verify-gates
    #|  test-conformance [--spec <PATH>]
    #|  test-gc-regressions
    #|
    #|Limits (run, land, land-batch):
    #|  --timeout-ms N   positive integer in [1000, 1800000] (default: 120000)
    #|  --tasks-max N    positive integer in [64, 2048] (default: 256)
  u
}

///|
fn print_usage() -> Unit {
  println(usage_text())
}

///|
fn fail_json(e : HostError) -> Int {
  println(json_obj([("error", @cells.json_str(e.tag())), ("message", @cells.json_str(e.message()))]))
  match e {
    UsageError(_) => 2
    _ => 1
  }
}

///|
fn is_known_subcommand(cmd : String) -> Bool {
  match cmd {
    "init-hub"
    | "create"
    | "create-batch"
    | "run"
    | "submit"
    | "abandon"
    | "renew-lease"
    | "land"
    | "land-batch"
    | "reclaim"
    | "reconcile"
    | "evict"
    | "gc"
    | "metrics"
    | "list"
    | "verify-gates"
    | "test-conformance"
    | "test-gc-regressions" => true
    _ => false
  }
}

///|
fn is_value_flag_for_help_scan(tok : String) -> Bool {
  match tok {
    "--root"
    | "--cell"
    | "--cells"
    | "--task"
    | "--base"
    | "--golden-build"
    | "--lease-ms"
    | "--prefix"
    | "--count"
    | "--renew-interval-ms"
    | "--timeout-ms"
    | "--tasks-max"
    | "--moon-home"
    | "--reason"
    | "--ttl-ms"
    | "--high-water-bytes"
    | "--max-cells"
    | "--author-name"
    | "--author-email"
    | "--state"
    | "--spec" => true
    _ => false
  }
}

///|
/// Detect `-h` / `--help` belonging to the subcommand itself (never consuming flags
/// after `--`, after `--validator`, or after the positional command name on `run`).
fn has_help_flag(cmd : String, rest : Array[String]) -> Bool {
  let mut k = 0
  while k < rest.length() {
    let tok = rest[k]
    if tok == "--" {
      return false
    }
    if (cmd == "land" || cmd == "land-batch") && tok == "--validator" {
      return false
    }
    if tok == "-h" || tok == "--help" {
      return true
    }
    if cmd == "run" {
      if tok == "--no-submit" ||
        str_starts_with(tok, "--timeout-ms=") ||
        str_starts_with(tok, "--tasks-max=") ||
        str_starts_with(tok, "--root=") {
        k = k + 1
      } else if is_value_flag_for_help_scan(tok) {
        k = k + 2
      } else {
        // First non-flag token starts the inner command on `run`
        return false
      }
    } else if is_value_flag_for_help_scan(tok) {
      k = k + 2
    } else {
      k = k + 1
    }
  }
  false
}

///|
fn flag_eq_value(tok : String, prefix : String) -> String? {
  if str_starts_with(tok, prefix) {
    Some(str_slice(tok, prefix.length(), tok.length()))
  } else {
    None
  }
}

///|
fn parse_timeout_ms_flag(raw : String) -> Result[Int, HostError] {
  match @cells.parse_timeout_ms(raw) {
    Ok(v) => Ok(v)
    Err(@cells.UsageError(msg)) => Err(UsageError(msg))
    Err(e) => Err(UsageError(cell_err_to_string(e)))
  }
}

///|
fn parse_tasks_max_flag(raw : String) -> Result[Int, HostError] {
  match @cells.parse_tasks_max(raw) {
    Ok(v) => Ok(v)
    Err(@cells.UsageError(msg)) => Err(UsageError(msg))
    Err(e) => Err(UsageError(cell_err_to_string(e)))
  }
}

///|
priv struct RunCliArgs {
  cell : String
  no_submit : Bool
  renew_ms : Int
  lease_ms : Int64?
  timeout_ms : Int
  tasks_max : Int
  moon_home : String?
  elan_home : String?
  ro_binds : Array[String]
  inner : Array[String]
}

///|
fn parse_run_args(filtered : Array[String]) -> Result[RunCliArgs, HostError] {
  let mut cell = ""
  let mut no_submit = false
  let mut renew_ms = 1000
  let mut lease_ms : Int64? = None
  let mut timeout_ms = @cells.DEFAULT_TIMEOUT_MS
  let mut tasks_max = @cells.DEFAULT_TASKS_MAX
  let mut moon_home : String? = None
  let mut elan_home : String? = None
  let ro_binds : Array[String] = []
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
    } else if tok == "--timeout-ms" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--timeout-ms requires a positive integer value in [1000, 1800000]"))
      }
      match parse_timeout_ms_flag(filtered[k + 1]) {
        Ok(v) => { timeout_ms = v; k = k + 2 }
        Err(e) => return Err(e)
      }
    } else if flag_eq_value(tok, "--timeout-ms=") is Some(raw) {
      match parse_timeout_ms_flag(raw) {
        Ok(v) => { timeout_ms = v; k = k + 1 }
        Err(e) => return Err(e)
      }
    } else if tok == "--tasks-max" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--tasks-max requires a positive integer value in [64, 2048]"))
      }
      match parse_tasks_max_flag(filtered[k + 1]) {
        Ok(v) => { tasks_max = v; k = k + 2 }
        Err(e) => return Err(e)
      }
    } else if flag_eq_value(tok, "--tasks-max=") is Some(raw) {
      match parse_tasks_max_flag(raw) {
        Ok(v) => { tasks_max = v; k = k + 1 }
        Err(e) => return Err(e)
      }
    } else if tok == "--moon-home" && k + 1 < filtered.length() {
      moon_home = Some(filtered[k + 1]); k = k + 2
    } else if tok == "--elan-home" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--elan-home requires a directory path"))
      }
      elan_home = Some(filtered[k + 1]); k = k + 2
    } else if flag_eq_value(tok, "--elan-home=") is Some(raw) {
      elan_home = Some(raw); k = k + 1
    } else if tok == "--ro-bind" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--ro-bind requires an absolute host path"))
      }
      ro_binds.push(filtered[k + 1]); k = k + 2
    } else if flag_eq_value(tok, "--ro-bind=") is Some(raw) {
      ro_binds.push(raw); k = k + 1
    } else {
      in_cmd = true
      inner.push(tok)
      k = k + 1
    }
  }
  if cell.length() == 0 || inner.length() == 0 {
    return Err(CellErr("run requires --cell <ID> -- <CMD...>"))
  }
  Ok({ cell, no_submit, renew_ms, lease_ms, timeout_ms, tasks_max, moon_home, elan_home, ro_binds, inner })
}

///|
priv struct LandCliArgs {
  cell : String
  recreate_on_conflict : Bool
  use_validate_runner : Bool
  allow_mbti_theirs : Bool
  timeout_ms : Int
  tasks_max : Int
  elan_home : String?
  ro_binds : Array[String]
  validator : Array[String]
}

///|
fn parse_land_args(filtered : Array[String]) -> Result[LandCliArgs, HostError] {
  let mut cell = ""
  let mut recreate_on_conflict = false
  let mut use_validate_runner = false
  let mut allow_mbti_theirs = false
  let mut timeout_ms = @cells.DEFAULT_TIMEOUT_MS
  let mut tasks_max = @cells.DEFAULT_TASKS_MAX
  let mut elan_home : String? = None
  let ro_binds : Array[String] = []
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
    } else if tok == "--allow-mbti-theirs" && !in_val {
      allow_mbti_theirs = true; k = k + 1
    } else if tok == "--timeout-ms" && !in_val {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--timeout-ms requires a positive integer value in [1000, 1800000]"))
      }
      match parse_timeout_ms_flag(filtered[k + 1]) {
        Ok(v) => { timeout_ms = v; k = k + 2 }
        Err(e) => return Err(e)
      }
    } else if !in_val && flag_eq_value(tok, "--timeout-ms=") is Some(raw) {
      match parse_timeout_ms_flag(raw) {
        Ok(v) => { timeout_ms = v; k = k + 1 }
        Err(e) => return Err(e)
      }
    } else if tok == "--tasks-max" && !in_val {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--tasks-max requires a positive integer value in [64, 2048]"))
      }
      match parse_tasks_max_flag(filtered[k + 1]) {
        Ok(v) => { tasks_max = v; k = k + 2 }
        Err(e) => return Err(e)
      }
    } else if !in_val && flag_eq_value(tok, "--tasks-max=") is Some(raw) {
      match parse_tasks_max_flag(raw) {
        Ok(v) => { tasks_max = v; k = k + 1 }
        Err(e) => return Err(e)
      }
    } else if tok == "--elan-home" && !in_val {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--elan-home requires a directory path"))
      }
      elan_home = Some(filtered[k + 1]); k = k + 2
    } else if !in_val && flag_eq_value(tok, "--elan-home=") is Some(raw) {
      elan_home = Some(raw); k = k + 1
    } else if tok == "--ro-bind" && !in_val {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--ro-bind requires an absolute host path"))
      }
      ro_binds.push(filtered[k + 1]); k = k + 2
    } else if !in_val && flag_eq_value(tok, "--ro-bind=") is Some(raw) {
      ro_binds.push(raw); k = k + 1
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
    return Err(ValidationRequired("land requires --cell <ID> and non-empty --validator <CMD...>"))
  }
  Ok({ cell, recreate_on_conflict, use_validate_runner, allow_mbti_theirs, timeout_ms, tasks_max, elan_home, ro_binds, validator })
}

///|
priv struct LandBatchCliArgs {
  cell_ids : Array[String]
  recreate_on_conflict : Bool
  use_validate_runner : Bool
  allow_mbti_theirs : Bool
  timeout_ms : Int
  tasks_max : Int
  elan_home : String?
  ro_binds : Array[String]
  validator : Array[String]
}

///|
fn parse_land_batch_args(filtered : Array[String]) -> Result[LandBatchCliArgs, HostError] {
  let cell_ids : Array[String] = []
  let mut recreate_on_conflict = false
  let mut use_validate_runner = false
  let mut allow_mbti_theirs = false
  let mut timeout_ms = @cells.DEFAULT_TIMEOUT_MS
  let mut tasks_max = @cells.DEFAULT_TASKS_MAX
  let mut elan_home : String? = None
  let ro_binds : Array[String] = []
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
    } else if !in_val && tok == "--allow-mbti-theirs" {
      allow_mbti_theirs = true; k = k + 1
    } else if !in_val && tok == "--timeout-ms" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--timeout-ms requires a positive integer value in [1000, 1800000]"))
      }
      match parse_timeout_ms_flag(filtered[k + 1]) {
        Ok(v) => { timeout_ms = v; k = k + 2 }
        Err(e) => return Err(e)
      }
    } else if !in_val && flag_eq_value(tok, "--timeout-ms=") is Some(raw) {
      match parse_timeout_ms_flag(raw) {
        Ok(v) => { timeout_ms = v; k = k + 1 }
        Err(e) => return Err(e)
      }
    } else if !in_val && tok == "--tasks-max" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--tasks-max requires a positive integer value in [64, 2048]"))
      }
      match parse_tasks_max_flag(filtered[k + 1]) {
        Ok(v) => { tasks_max = v; k = k + 2 }
        Err(e) => return Err(e)
      }
    } else if !in_val && flag_eq_value(tok, "--tasks-max=") is Some(raw) {
      match parse_tasks_max_flag(raw) {
        Ok(v) => { tasks_max = v; k = k + 1 }
        Err(e) => return Err(e)
      }
    } else if !in_val && tok == "--elan-home" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--elan-home requires a directory path"))
      }
      elan_home = Some(filtered[k + 1]); k = k + 2
    } else if !in_val && flag_eq_value(tok, "--elan-home=") is Some(raw) {
      elan_home = Some(raw); k = k + 1
    } else if !in_val && tok == "--ro-bind" {
      if k + 1 >= filtered.length() {
        return Err(UsageError("--ro-bind requires an absolute host path"))
      }
      ro_binds.push(filtered[k + 1]); k = k + 2
    } else if !in_val && flag_eq_value(tok, "--ro-bind=") is Some(raw) {
      ro_binds.push(raw); k = k + 1
    } else if tok == "--validator" {
      in_val = true; k = k + 1
    } else if in_val {
      validator.push(tok); k = k + 1
    } else {
      k = k + 1
    }
  }
  if cell_ids.length() == 0 || validator.length() == 0 {
    return Err(
      ValidationRequired("land-batch requires --cells <ID1,ID2,...> (or --cell <ID>...) and non-empty --validator <CMD...>")
    )
  }
  Ok({ cell_ids, recreate_on_conflict, use_validate_runner, allow_mbti_theirs, timeout_ms, tasks_max, elan_home, ro_binds, validator })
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

  // Handle `<subcommand> --help` / `-h` cleanly before standalone dispatch or `--root` checks!
  if is_known_subcommand(cmd) && has_help_flag(cmd, rest) {
    print_usage()
    return 0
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
    if rest[j] == "--" || ((cmd == "land" || cmd == "land-batch") && rest[j] == "--validator") {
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
    let mut author_name : String? = None
    let mut author_email : String? = None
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
      } else if filtered[k] == "--author-name" && k + 1 < filtered.length() {
        author_name = Some(filtered[k + 1])
        k = k + 2
      } else if filtered[k] == "--author-email" && k + 1 < filtered.length() {
        author_email = Some(filtered[k + 1])
        k = k + 2
      } else {
        k = k + 1
      }
    }
    match mgr.init_hub(high_water_bytes=high_water, max_cells~, allow_nonempty~, author_name~, author_email~) {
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
    let mut golden : String? = None
    let mut lease_ms : Int64? = None
    let mut k = 0
    while k < filtered.length() {
      if filtered[k] == "--base" && k + 1 < filtered.length() {
        base = Some(filtered[k + 1]); k = k + 2
      } else if filtered[k] == "--prefix" && k + 1 < filtered.length() {
        prefix = filtered[k + 1]; k = k + 2
      } else if filtered[k] == "--count" && k + 1 < filtered.length() {
        count = parse_int_strict(filtered[k + 1]).unwrap_or(0); k = k + 2
      } else if filtered[k] == "--golden-build" && k + 1 < filtered.length() {
        golden = Some(filtered[k + 1]); k = k + 2
      } else if filtered[k] == "--lease-ms" && k + 1 < filtered.length() {
        lease_ms = parse_i64_strict(filtered[k + 1]); k = k + 2
      } else {
        k = k + 1
      }
    }
    let ids : Array[String] = []
    let mut idx = 0
    while idx < count {
      match mgr.create_cell(task=prefix + idx.to_string(), base~, golden_build_dir=golden, lease_ms~) {
        Ok(rec) => ids.push(rec.cell)
        Err(e) => return fail_json(e)
      }
      idx = idx + 1
    }
    println(json_obj([("count", ids.length().to_string()), ("cells", json_str_arr(ids))]))
    0
  } else if cmd == "run" {
    let parsed = match parse_run_args(filtered) {
      Ok(p) => p
      Err(e) => return fail_json(e)
    }
    match mgr.run_supervised_cell(
      parsed.cell,
      parsed.inner,
      renew_interval_ms=parsed.renew_ms,
      lease_ms=parsed.lease_ms,
      timeout_ms=parsed.timeout_ms,
      tasks_max=parsed.tasks_max,
      auto_submit=!parsed.no_submit,
      moon_home=parsed.moon_home,
      elan_home=parsed.elan_home,
      extra_ro_binds=parsed.ro_binds,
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
    let parsed = match parse_land_args(filtered) {
      Ok(p) => p
      Err(e) => return fail_json(e)
    }
    match mgr.land_candidate(
      parsed.cell,
      validator_cmd=parsed.validator,
      recreate_on_conflict=parsed.recreate_on_conflict,
      use_validate_runner=parsed.use_validate_runner,
      allow_mbti_theirs=parsed.allow_mbti_theirs,
      timeout_ms=parsed.timeout_ms,
      tasks_max=parsed.tasks_max,
      elan_home=parsed.elan_home,
      extra_ro_binds=parsed.ro_binds,
    ) {
      Ok(res) => { println(res.to_json()); if res.status == "landed" { 0 } else { 1 } }
      Err(e) => fail_json(e)
    }
  } else if cmd == "land-batch" {
    let parsed = match parse_land_batch_args(filtered) {
      Ok(p) => p
      Err(e) => return fail_json(e)
    }
    match mgr.converge_batch(
      parsed.cell_ids,
      validator_cmd=parsed.validator,
      recreate_on_conflict=parsed.recreate_on_conflict,
      use_validate_runner=parsed.use_validate_runner,
      allow_mbti_theirs=parsed.allow_mbti_theirs,
      timeout_ms=parsed.timeout_ms,
      tasks_max=parsed.tasks_max,
      elan_home=parsed.elan_home,
      extra_ro_binds=parsed.ro_binds,
    ) {
      Ok(res) => {
        println(res.to_json())
        if res.conflicts.length() == 0 && res.validation_failed.length() == 0 && res.landed.length() == parsed.cell_ids.length() {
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
