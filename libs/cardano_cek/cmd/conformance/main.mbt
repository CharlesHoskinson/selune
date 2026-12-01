///| Pure MoonBit entry point for running external Plutus UPLC conformance
/// suites and optional `.flat` benchmarks when present locally.
///
/// Resolution order for `.uplc` conformance root:
///   1. `--tests <dir>` (or first positional argument)
///   2. `PLUTUS_CONFORMANCE_DIR` environment variable
///   3. `conformance/tests` or `libs/cardano_cek/conformance/tests`
///
/// Resolution order for optional `.flat` benchmark directory:
///   1. `--flat <dir>`
///   2. `PLUTUS_FLAT_DIR` environment variable
///   3. `conformance/flat` or `libs/cardano_cek/conformance/flat`

///|
fn format_cek_err(e : @cek.CekError) -> String {
  match e {
    EvaluationFailure(m) => "EvaluationFailure(" + m + ")"
    OutOfBudget(b) =>
      "OutOfBudget(" + b.cpu.to_string() + "/" + b.mem.to_string() + ")"
    OpenTermEvaluated(i) => "OpenTermEvaluated(" + i.to_string() + ")"
    NonFunctionalApplication => "NonFunctionalApplication"
    NonPolymorphicInstantiation => "NonPolymorphicInstantiation"
    NonConstrScrutinized => "NonConstrScrutinized"
    MissingCaseBranch(u) => "MissingCaseBranch(" + u.to_string() + ")"
    UnexpectedBuiltinTermArgument => "UnexpectedBuiltinTermArgument"
    BuiltinTermArgumentExpected => "BuiltinTermArgumentExpected"
    BuiltinError(m) => "BuiltinError(" + m + ")"
    UnsupportedBuiltin(b) => "UnsupportedBuiltin(" + b + ")"
    DecodeError(m) => "DecodeError(" + m + ")"
    ParseError(m) => "ParseError(" + m + ")"
  }
}

///|
fn is_dir_safe(path : String) -> Bool {
  @fs.is_dir(path) catch {
    _ => false
  }
}

///|
fn resolve_default_dir(candidates : Array[String]) -> String? {
  for p in candidates {
    if is_dir_safe(p) {
      return Some(p)
    }
  }
  None
}

///|
fn collect_files(
  dir : String,
  ext : String,
  include_bls : Bool,
  out : Array[String],
  skipped_bls : Array[String],
) -> Unit {
  let raw = @fs.read_dir(dir) catch { _ => return }
  let entries : Array[String] = []
  for x in raw {
    entries.push(x)
  }
  entries.sort()
  for name in entries {
    let full = if dir.has_suffix("/") { dir + name } else { dir + "/" + name }
    let is_d = is_dir_safe(full)
    if is_d {
      collect_files(full, ext, include_bls, out, skipped_bls)
    } else if full.has_suffix(ext) {
      if !include_bls && full.contains("bls12") {
        skipped_bls.push(full)
      } else {
        out.push(full)
      }
    }
  }
}

///|
fn print_usage() -> Unit {
  println("Usage: moon run cmd/conformance -- [options] [<tests-dir>]")
  println("")
  println("Options:")
  println("  --tests <dir>     Path to Plutus UPLC conformance tests directory")
  println("  --flat <dir>      Optional path to .flat benchmark directory")
  println("  --include-bls     Include bls12_* tests (skipped by default)")
  println("  --strict-budget   Fail closed if any .budget.expected file is missing/empty")
  println("  --require         Exit non-zero if no conformance tests directory is found")
  println("  -h, --help        Show this help")
  println("")
  println("Environment:")
  println("  PLUTUS_CONFORMANCE_DIR   Default conformance tests directory")
  println("  PLUTUS_FLAT_DIR          Default optional .flat benchmark directory")
}

///|
fn run_uplc_suite(
  root : String,
  include_bls : Bool,
  strict_budget : Bool,
) -> (Int, Int, Int, Int, Int, Int, Array[String]) {
  let uplc_files : Array[String] = []
  let skipped_bls : Array[String] = []
  collect_files(root, ".uplc", include_bls, uplc_files, skipped_bls)
  let mut passed = 0
  let mut failed = 0
  let mut budget_mismatches = 0
  let mut missing_budgets = 0
  let failures : Array[String] = []
  if uplc_files.length() == 0 {
    failed = 1
    failures.push(root + ": corpus directory contains 0 .uplc test cases (fail-closed)")
    return (0, 0, failed, skipped_bls.length(), 0, 0, failures)
  }
  for path in uplc_files {
    let src = @fs.read_file_to_string(path) catch {
      _ => {
        failed = failed + 1
        failures.push(path + ": failed to read .uplc")
        continue
      }
    }
    let exp = @fs.read_file_to_string(path + ".expected") catch {
      _ => {
        failed = failed + 1
        failures.push(path + ": failed to read .expected")
        continue
      }
    }
    let exp_budget_opt : String? = try {
      Some(@fs.read_file_to_string(path + ".budget.expected"))
    } catch {
      _ => None
    }
    let exp_trim = exp.trim().to_owned()
    let rel = path.strip_prefix(root + "/").unwrap_or(path[:]).to_owned()
    let expect_parse_err = exp_trim.has_prefix("parse error")
    let expect_eval_fail = exp_trim.has_prefix("evaluation failure")
    match @cek.parse_uplc_program(src) {
      Err(e) =>
        if expect_parse_err {
          passed = passed + 1
        } else if expect_eval_fail && e.has_prefix("free variable:") {
          passed = passed + 1
        } else {
          failed = failed + 1
          failures.push(rel + ": PARSE ERR (" + e + ")")
        }
      Ok(prog) =>
        if expect_parse_err {
          failed = failed + 1
          failures.push(rel + ": expected parse error, got Ok")
        } else {
          match
            @cek.eval_program(
              prog,
              budget=@cek.ExBudget::unlimited(),
              restricting=false,
            ) {
            Err(e) =>
              if expect_eval_fail {
                passed = passed + 1
              } else {
                failed = failed + 1
                failures.push(rel + ": EVAL ERR (" + format_cek_err(e) + ")")
              }
            Ok(res) =>
              if expect_eval_fail {
                failed = failed + 1
                failures.push(
                  rel +
                  ": expected eval failure, got " +
                  @cek.pretty_term(res.term),
                )
              } else {
                match @cek.parse_uplc_program(exp) {
                  Err(pe) => {
                    failed = failed + 1
                    failures.push(rel + ": failed parse expected (" + pe + ")")
                  }
                  Ok(exp_prog) => {
                    let got = @cek.pretty_term(res.term)
                    let want = @cek.pretty_term(exp_prog.term)
                    if got != want {
                      failed = failed + 1
                      failures.push(
                        rel + ": TERM MISMATCH got=" + got + " want=" + want,
                      )
                    } else {
                      let b_got = "({cpu: " +
                        res.budget_spent.cpu.to_string() +
                        "\n| mem: " +
                        res.budget_spent.mem.to_string() +
                        "})"
                      let b_want = match exp_budget_opt {
                        Some(raw) => raw.trim().to_owned()
                        None => ""
                      }
                      if b_want.length() == 0 {
                        if strict_budget {
                          failed = failed + 1
                          missing_budgets = missing_budgets + 1
                          failures.push(
                            rel +
                            ": MISSING BUDGET EXPECTATION FILE (.budget.expected required under --strict-budget)",
                          )
                        } else {
                          passed = passed + 1
                        }
                      } else if b_got != b_want {
                        failed = failed + 1
                        budget_mismatches = budget_mismatches + 1
                        failures.push(
                          rel +
                          ": BUDGET MISMATCH got=" +
                          res.budget_spent.cpu.to_string() +
                          "/" +
                          res.budget_spent.mem.to_string() +
                          " want=" +
                          b_want,
                        )
                      } else {
                        passed = passed + 1
                      }
                    }
                  }
                }
              }
          }
        }
    }
  }
  (
    uplc_files.length(),
    passed,
    failed,
    skipped_bls.length(),
    budget_mismatches,
    missing_budgets,
    failures,
  )
}

///|
fn run_flat_bench(flat_dir : String) -> (Int, Int, Int) {
  let flat_files : Array[String] = []
  let dummy : Array[String] = []
  collect_files(flat_dir, ".flat", true, flat_files, dummy)
  let mut flat_ok = 0
  let mut flat_fail = 0
  for fp in flat_files {
    let raw = @fs.read_file_to_bytes(fp) catch {
      _ => {
        flat_fail = flat_fail + 1
        println("FLAT READ FAIL " + fp)
        continue
      }
    }
    match @cek.decode_flat_program(raw) {
      Err(e) => {
        flat_fail = flat_fail + 1
        println("FLAT DECODE FAIL " + fp + ": " + e)
      }
      Ok(prog) => {
        let mut rt_ok = true
        match @cek.encode_flat_program(prog) {
          Err(e) => {
            rt_ok = false
            println("FLAT ENCODE FAIL " + fp + ": " + e)
          }
          Ok(rt) =>
            match @cek.decode_flat_program(rt) {
              Ok(rt_prog) =>
                if rt_prog != prog {
                  rt_ok = false
                  println("FLAT ROUNDTRIP MISMATCH " + fp)
                }
              Err(e) => {
                rt_ok = false
                println("FLAT REDECODE FAIL " + fp + ": " + e)
              }
            }
        }
        if !rt_ok {
          flat_fail = flat_fail + 1
          continue
        }
        match @cek.eval_program(prog) {
          Ok(_) => flat_ok = flat_ok + 1
          Err(e) => {
            flat_fail = flat_fail + 1
            println("FLAT EVAL FAIL " + fp + ": " + format_cek_err(e))
          }
        }
      }
    }
  }
  (flat_files.length(), flat_ok, flat_fail)
}

///|
fn main {
  let args = @env.args()
  let mut tests_arg : String? = None
  let mut flat_arg : String? = None
  let mut include_bls = false
  let mut strict_budget = false
  let mut require_dir = false
  let mut i = 1
  while i < args.length() {
    let a = args[i]
    match a {
      "-h" | "--help" => {
        print_usage()
        return
      }
      "--include-bls" => include_bls = true
      "--strict-budget" => strict_budget = true
      "--require" => require_dir = true
      "--tests" => {
        if i + 1 >= args.length() {
          println("error: --tests requires <dir>")
          @env.exit(2)
        }
        tests_arg = Some(args[i + 1])
        i = i + 1
      }
      "--flat" => {
        if i + 1 >= args.length() {
          println("error: --flat requires <dir>")
          @env.exit(2)
        }
        flat_arg = Some(args[i + 1])
        i = i + 1
      }
      _ =>
        if a.has_prefix("--") {
          println("error: unknown flag: " + a)
          print_usage()
          @env.exit(2)
        } else if tests_arg is None {
          tests_arg = Some(a)
        } else {
          println("error: unexpected argument: " + a)
          print_usage()
          @env.exit(2)
        }
    }
    i = i + 1
  }

  let env_vars = @env.get_env_vars()
  let tests_dir : String? = match tests_arg {
    Some(p) => Some(p)
    None =>
      match env_vars.get("PLUTUS_CONFORMANCE_DIR") {
        Some(p) if p.length() > 0 => Some(p)
        _ =>
          resolve_default_dir([
            "conformance/tests",
            "libs/cardano_cek/conformance/tests",
          ])
      }
  }
  let flat_dir : String? = match flat_arg {
    Some(p) => Some(p)
    None =>
      match env_vars.get("PLUTUS_FLAT_DIR") {
        Some(p) if p.length() > 0 => Some(p)
        _ =>
          resolve_default_dir([
            "conformance/flat",
            "libs/cardano_cek/conformance/flat",
          ])
      }
  }

  let mut any_failed = false
  let mut ran_anything = false

  match tests_dir {
    None => {
      println(
        "Plutus conformance tests not present (checked --tests, $PLUTUS_CONFORMANCE_DIR, conformance/tests, libs/cardano_cek/conformance/tests).",
      )
      if require_dir {
        @env.exit(2)
      }
    }
    Some(dir) =>
      if !is_dir_safe(dir) {
        println("Conformance tests directory not found: " + dir)
        if require_dir || tests_arg is Some(_) {
          @env.exit(2)
        }
      } else {
        ran_anything = true
        let (total, passed, failed, skipped, budget_mismatches, missing_budgets, failures) = run_uplc_suite(
          dir, include_bls, strict_budget,
        )
        println(
          "Conformance summary: dir=" +
          dir +
          " total=" +
          total.to_string() +
          " passed=" +
          passed.to_string() +
          " failed=" +
          failed.to_string() +
          " skipped_bls=" +
          skipped.to_string() +
          " (budget_mismatches=" +
          budget_mismatches.to_string() +
          ", missing_budgets=" +
          missing_budgets.to_string() +
          ")",
        )
        let max_show = if failures.length() > 100 { 100 } else { failures.length() }
        for idx = 0; idx < max_show; idx = idx + 1 {
          println("FAIL: " + failures[idx])
        }
        if failures.length() > max_show {
          println(
            "... and " +
            (failures.length() - max_show).to_string() +
            " more failures",
          )
        }
        if total == 0 || failed > 0 {
          any_failed = true
        }
      }
  }

  match flat_dir {
    Some(dir) if is_dir_safe(dir) => {
      ran_anything = true
      let (total, ok, fail) = run_flat_bench(dir)
      println(
        "FLAT bench summary: dir=" +
        dir +
        " total=" +
        total.to_string() +
        " ok=" +
        ok.to_string() +
        " fail=" +
        fail.to_string(),
      )
      if total == 0 {
        println("FAIL: FLAT corpus directory contains 0 .flat files (fail-closed)")
        any_failed = true
      }
      if fail > 0 {
        any_failed = true
      }
    }
    Some(dir) => {
      println("FLAT bench directory not found: " + dir)
      if require_dir || flat_arg is Some(_) {
        @env.exit(2)
      }
    }
    None => ()
  }

  if !ran_anything && !require_dir {
    println(
      "Skipping external Plutus conformance run cleanly (no external suites found).",
    )
  }
  if any_failed {
    @env.exit(1)
  }
}
