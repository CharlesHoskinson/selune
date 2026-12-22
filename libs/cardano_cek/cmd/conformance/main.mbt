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
  let raw = @fs.read_dir(dir) catch {
    _ => {
      println("Cannot enumerate corpus directory " + dir)
      @env.exit(2)
    }
  }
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
  println(
    "  --strict-budget   Fail closed if any .budget.expected file is missing/empty",
  )
  println(
    "  --require         Exit non-zero if no conformance tests directory is found",
  )
  println("  --all-failures    Print every failure (default: the first 100)")
  println(
    "  --with-flat       Also run each <case>.flat against <case>.flat.expected",
  )
  println("  -h, --help        Show this help")
  println("")
  println("Environment:")
  println("  PLUTUS_CONFORMANCE_DIR   Default conformance tests directory")
  println(
    "  PLUTUS_FLAT_DIR          Default optional .flat benchmark directory",
  )
}

///|
/// What a corpus case expects, read from `<case>.uplc.expected` or
/// `<case>.flat.expected`.
priv enum Expected {
  ExpectParseError
  ExpectEvalFailure
  ExpectProgram(@cek.Program)
  ExpectUnreadable(String)
}

///|
/// Counters of one suite run. `failures` holds one line per failed case.
priv struct SuiteStats {
  mut total : Int32
  mut passed : Int32
  mut failed : Int32
  mut budget_mismatches : Int32
  mut missing_budgets : Int32
  failures : Array[String]
}

///|
fn SuiteStats::new() -> SuiteStats {
  {
    total: 0,
    passed: 0,
    failed: 0,
    budget_mismatches: 0,
    missing_budgets: 0,
    failures: [],
  }
}

///|
fn SuiteStats::fail(self : SuiteStats, line : String) -> Unit {
  self.failed = self.failed + 1
  self.failures.push(line)
}

///|
/// Upstream writes "parse error" (older corpus) or "parse/decode error".
fn expected_from_text(exp : String) -> Expected {
  let t = exp.trim().to_owned()
  if t == "parse error" || t == "parse/decode error" {
    ExpectParseError
  } else if t == "evaluation failure" {
    ExpectEvalFailure
  } else {
    match @cek.parse_upstream_test_program(exp) {
      Ok(p) => ExpectProgram(p)
      Err(e) => ExpectUnreadable(e)
    }
  }
}

///|
/// A `.flat.expected` file holds the same failure text as a `.uplc.expected`
/// file, or the FLAT encoding of the result program.
fn expected_from_flat(raw : Bytes) -> Expected {
  let n = raw.length()
  let mut ascii = n > 0 && n <= 32
  let sb = StringBuilder()
  for i = 0; i < n && i < 32; i = i + 1 {
    let b = raw[i].to_int()
    if b == 10 || (b >= 32 && b < 127) {
      sb.write_char(b.unsafe_to_char())
    } else {
      ascii = false
      break
    }
  }
  if ascii {
    let t = sb.to_string().trim().to_owned()
    if t == "parse error" || t == "parse/decode error" {
      return ExpectParseError
    }
    if t == "evaluation failure" {
      return ExpectEvalFailure
    }
  }
  match @cek.decode_upstream_test_program(raw) {
    Ok(p) => ExpectProgram(p)
    Err(e) => ExpectUnreadable(e)
  }
}

///|
/// Judge one case. `parsed` is the result of the parser or the decoder.
/// `free_var_is_eval_failure`: the textual parser refuses a free variable, and
/// upstream reports the same program as an evaluation failure.
fn judge_case(
  stats : SuiteStats,
  rel : String,
  parsed : Result[@cek.Program, String],
  expected : Expected,
  budget_file : String,
  strict_budget : Bool,
) -> Unit {
  stats.total = stats.total + 1
  let prog = match (parsed, expected) {
    (_, ExpectUnreadable(e)) => {
      stats.fail(rel + ": cannot read the expectation (" + e + ")")
      return
    }
    (Err(_), ExpectParseError) => {
      stats.passed = stats.passed + 1
      return
    }
    (Err(e), ExpectEvalFailure) if e.has_prefix("free variable:") => {
      stats.passed = stats.passed + 1
      return
    }
    (Err(e), _) => {
      stats.fail(rel + ": PARSE ERR (" + e + ")")
      return
    }
    (Ok(_), ExpectParseError) => {
      stats.fail(rel + ": expected parse error, got Ok")
      return
    }
    (Ok(p), _) => p
  }
  let outcome = @cek.eval_upstream_test_program(prog)
  match (outcome, expected) {
    // A builtin that this machine does not implement is never a pass.
    (Err(UnsupportedBuiltin(name)), _) =>
      stats.fail(rel + ": UNSUPPORTED BUILTIN (" + name + ")")
    (Err(DecodeError(e)), ExpectEvalFailure)
    | (Err(ParseError(e)), ExpectEvalFailure) =>
      stats.fail(rel + ": admission error instead of evaluation failure (" + e + ")")
    (Err(_), ExpectEvalFailure) => stats.passed = stats.passed + 1
    (Err(e), _) => stats.fail(rel + ": EVAL ERR (" + format_cek_err(e) + ")")
    (Ok(res), ExpectProgram(exp_prog)) => {
      let got = @cek.pretty_term(res.term)
      let want = @cek.pretty_term(exp_prog.term)
      if got != want {
        stats.fail(rel + ": TERM MISMATCH got=" + got + " want=" + want)
        return
      }
      let b_got = "({cpu: " +
        res.budget_spent.cpu.to_string() +
        "\n| mem: " +
        res.budget_spent.mem.to_string() +
        "})"
      let b_want = @fs.read_file_to_string(budget_file).trim().to_owned() catch {
          _ => ""
        }
      if b_want.length() == 0 {
        if strict_budget {
          stats.missing_budgets = stats.missing_budgets + 1
          stats.fail(
            rel +
            ": MISSING BUDGET EXPECTATION FILE (.budget.expected required under --strict-budget)",
          )
        } else {
          stats.passed = stats.passed + 1
        }
      } else if b_got != b_want {
        stats.budget_mismatches = stats.budget_mismatches + 1
        stats.fail(
          rel +
          ": BUDGET MISMATCH got=" +
          res.budget_spent.cpu.to_string() +
          "/" +
          res.budget_spent.mem.to_string() +
          " want=" +
          b_want,
        )
      } else {
        stats.passed = stats.passed + 1
      }
    }
    (Ok(res), _) =>
      stats.fail(
        rel + ": expected eval failure, got " + @cek.pretty_term(res.term),
      )
  }
}

///|
/// Run every `<case>.uplc` under `root`. With `with_flat`, also run every
/// `<case>.flat` against `<case>.flat.expected`, and check that the decoded
/// program equals the parsed `<case>.uplc` when both exist.
/// Returns `(uplc stats, flat stats, skipped BLS files)`.
fn run_uplc_suite(
  root : String,
  include_bls : Bool,
  strict_budget : Bool,
  with_flat : Bool,
) -> (SuiteStats, SuiteStats, Int32) {
  let uplc_files : Array[String] = []
  let skipped_bls : Array[String] = []
  collect_files(root, ".uplc", include_bls, uplc_files, skipped_bls)
  let stats = SuiteStats::new()
  let flat_stats = SuiteStats::new()
  if uplc_files.length() == 0 {
    stats.fail(
      root + ": corpus directory contains 0 .uplc test cases (fail-closed)",
    )
    return (stats, flat_stats, skipped_bls.length())
  }
  let mut absent_pairs = 0
  for path in uplc_files {
    let rel = path.strip_prefix(root + "/").unwrap_or(path[:]).to_owned()
    // Upstream names the files `<case>.budget.expected` and `<case>.flat`,
    // next to `<case>.uplc`.
    let stem = path.strip_suffix(".uplc").unwrap_or(path[:]).to_owned()
    let budget_file = stem + ".budget.expected"
    let src = @fs.read_file_to_string(path) catch {
      _ => {
        stats.total = stats.total + 1
        stats.fail(rel + ": failed to read .uplc")
        continue
      }
    }
    let exp = @fs.read_file_to_string(path + ".expected") catch {
      _ => {
        stats.total = stats.total + 1
        stats.fail(rel + ": failed to read .expected")
        continue
      }
    }
    let parsed = @cek.parse_upstream_test_program(src)
    judge_case(
      stats,
      rel,
      parsed,
      expected_from_text(exp),
      budget_file,
      strict_budget,
    )
    if !with_flat {
      continue
    }
    let flat_rel = rel.strip_suffix(".uplc").unwrap_or(rel[:]).to_owned() +
      ".flat"
    if !@fs.path_exists(stem + ".flat") &&
      !@fs.path_exists(stem + ".flat.expected") {
      absent_pairs = absent_pairs + 1
      continue
    }
    let raw = @fs.read_file_to_bytes(stem + ".flat") catch {
      _ => {
        flat_stats.total = flat_stats.total + 1
        flat_stats.fail(flat_rel + ": failed to read .flat")
        continue
      }
    }
    let raw_exp = @fs.read_file_to_bytes(stem + ".flat.expected") catch {
      _ => {
        flat_stats.total = flat_stats.total + 1
        flat_stats.fail(flat_rel + ": failed to read .flat.expected")
        continue
      }
    }
    let decoded = @cek.decode_upstream_test_program(raw)
    match (parsed, decoded) {
      (Ok(p), Ok(d)) =>
        if p != d {
          flat_stats.total = flat_stats.total + 1
          flat_stats.fail(
            flat_rel + ": decoded program differs from the parsed .uplc",
          )
          continue
        }
      _ => ()
    }
    judge_case(
      flat_stats,
      flat_rel,
      decoded,
      expected_from_flat(raw_exp),
      budget_file,
      strict_budget,
    )
  }
  if with_flat {
    println("Text cases without a FLAT pair: " + absent_pairs.to_string())
  }
  (stats, flat_stats, skipped_bls.length())
}

///|
fn run_flat_bench(flat_dir : String) -> (Int32, Int32, Int32) {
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
fn print_suite(
  title : String,
  dir : String,
  stats : SuiteStats,
  skipped : Int32,
  all_failures : Bool,
) -> Unit {
  println(
    title +
    ": dir=" +
    dir +
    " total=" +
    stats.total.to_string() +
    " passed=" +
    stats.passed.to_string() +
    " failed=" +
    stats.failed.to_string() +
    " skipped_bls=" +
    skipped.to_string() +
    " (budget_mismatches=" +
    stats.budget_mismatches.to_string() +
    ", missing_budgets=" +
    stats.missing_budgets.to_string() +
    ")",
  )
  let max_show = if stats.failures.length() > 100 && !all_failures {
    100
  } else {
    stats.failures.length()
  }
  for idx = 0; idx < max_show; idx = idx + 1 {
    println("FAIL: " + stats.failures[idx])
  }
  if stats.failures.length() > max_show {
    println(
      "... and " +
      (stats.failures.length() - max_show).to_string() +
      " more failures",
    )
  }
}

///|
fn main {
  let args = @env.args()
  let mut tests_arg : String? = None
  let mut flat_arg : String? = None
  let mut include_bls = false
  let mut strict_budget = false
  let mut require_dir = false
  let mut all_failures = false
  let mut with_flat = false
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
      "--all-failures" => all_failures = true
      "--with-flat" => with_flat = true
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
            "conformance/tests", "libs/cardano_cek/conformance/tests",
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
            "conformance/flat", "libs/cardano_cek/conformance/flat",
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
        let (stats, flat_stats, skipped) = run_uplc_suite(
          dir, include_bls, strict_budget, with_flat,
        )
        print_suite("Conformance summary", dir, stats, skipped, all_failures)
        if stats.total == 0 || stats.failed > 0 {
          any_failed = true
        }
        if with_flat {
          print_suite(
            "Conformance FLAT summary", dir, flat_stats, skipped, all_failures,
          )
          if flat_stats.total == 0 || flat_stats.failed > 0 {
            any_failed = true
          }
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
        println(
          "FAIL: FLAT corpus directory contains 0 .flat files (fail-closed)",
        )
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
