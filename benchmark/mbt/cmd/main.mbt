///|
/// Pure-MoonBit 1.0 RC1 native CLI entrypoint for Selune Benchmark & Beta E2E Verifier.
///
/// Subcommands:
///   self-test
///   run-bench    [--write-reports] [--out-dir DIR] [--out FILE] [--report FILE] [--app DIR] [--workspace DIR]
///                [--scratch DIR] [--repeats N] [--seeds N] [--boot N] [--keep-scratch]
///   live-landing [--app DIR] [--workspace DIR] [--scratch DIR] [--out FILE] [--keep-scratch]
///   e2e          [--app DIR] [--workspace DIR] [--scratch DIR] [--out FILE] [--keep-scratch]
///                [--inject-failure [STAGE]]

///|
fn print_usage() -> Unit {
  println("Selune Pure-MoonBit 1.0 RC1 Benchmark & E2E CLI")
  println("Usage:")
  println("  selune-bench self-test")
  println("  selune-bench run-bench [--write-reports] [--out-dir DIR] [--out JSON] [--report MD] [--app DIR] [--workspace DIR] [--scratch DIR] [--repeats N] [--boot N] [--keep-scratch]")
  println("  selune-bench live-landing [--app DIR] [--workspace DIR] [--scratch DIR] [--out JSON] [--keep-scratch]")
  println("  selune-bench e2e [--app DIR] [--workspace DIR] [--scratch DIR] [--out JSON] [--keep-scratch] [--inject-failure [STAGE]]")
}

///|
/// Locate repo root (workspace containing `beta-app/ledgerflow` and `toolchain.lock`) from CWD.
fn detect_workspace_root() -> String {
  let cwd = host_getcwd()
  if host_is_file(path_join(cwd, "toolchain.lock")) && host_is_dir(path_join(cwd, "beta-app/ledgerflow")) {
    return cwd
  }
  let p1 = path_parent(cwd)
  if host_is_file(path_join(p1, "toolchain.lock")) && host_is_dir(path_join(p1, "beta-app/ledgerflow")) {
    return p1
  }
  let p2 = path_parent(p1)
  if host_is_file(path_join(p2, "toolchain.lock")) && host_is_dir(path_join(p2, "beta-app/ledgerflow")) {
    return p2
  }
  cwd
}

///|
fn default_scratch_parent(sub : String) -> String {
  let base = match host_getenv("TMPDIR") {
    Some(t) => if t.length() > 0 { t } else { "/tmp" }
    None => "/tmp"
  }
  path_join(base, sub)
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(1)
  }
  let cmd = args[1]
  if cmd == "--help" || cmd == "-h" || cmd == "help" {
    print_usage()
    return
  }
  if cmd == "self-test" {
    let rc = run_self_test_cli()
    if rc != 0 {
      @env.exit(rc)
    }
    return
  }

  let ws_default = detect_workspace_root()
  if cmd == "run-bench" {
    let mut app_dir = path_join(ws_default, "beta-app/ledgerflow")
    let mut ws_dir = ws_default
    let mut scratch_dir = default_scratch_parent("selune-bench-scratch")
    let mut out_dir_opt : String? = None
    let mut out_json_opt : String? = None
    let mut out_md_opt : String? = None
    let mut n_repeats = 5
    let mut n_boot = 2000
    let mut keep_scratch = false
    let mut write_reports = false

    let mut i = 2
    while i < args.length() {
      let a = args[i]
      if a == "--app" && i + 1 < args.length() {
        app_dir = args[i + 1]
        i = i + 2
      } else if a == "--workspace" && i + 1 < args.length() {
        ws_dir = args[i + 1]
        i = i + 2
      } else if a == "--scratch" && i + 1 < args.length() {
        scratch_dir = args[i + 1]
        i = i + 2
      } else if a == "--out-dir" && i + 1 < args.length() {
        out_dir_opt = Some(args[i + 1])
        i = i + 2
      } else if a == "--out" && i + 1 < args.length() {
        out_json_opt = Some(args[i + 1])
        i = i + 2
      } else if a == "--report" && i + 1 < args.length() {
        out_md_opt = Some(args[i + 1])
        i = i + 2
      } else if a == "--write-reports" {
        write_reports = true
        i = i + 1
      } else if (a == "--repeats" || a == "--seeds") && i + 1 < args.length() {
        let v = parse_int_digits(args[i + 1])
        if v > 0 { n_repeats = v }
        i = i + 2
      } else if a == "--boot" && i + 1 < args.length() {
        let v = parse_int_digits(args[i + 1])
        if v > 0 { n_boot = v }
        i = i + 2
      } else if a == "--keep-scratch" {
        keep_scratch = true
        i = i + 1
      } else if a == "--help" || a == "-h" {
        print_usage()
        return
      } else {
        println("ERROR: unknown flag for run-bench: " + a)
        @env.exit(2)
      }
    }

    let default_out_dir = if write_reports {
      path_join(ws_dir, "reports")
    } else {
      default_scratch_parent("selune-bench-out")
    }
    let (out_json, out_md) = match out_dir_opt {
      Some(od) =>
        (
          match out_json_opt { Some(p) => p; None => path_join(od, "benchmark-results.json") },
          match out_md_opt { Some(p) => p; None => path_join(od, "BENCHMARK-REPORT.md") },
        )
      None =>
        (
          match out_json_opt { Some(p) => p; None => path_join(default_out_dir, "benchmark-results.json") },
          match out_md_opt { Some(p) => p; None => path_join(default_out_dir, "BENCHMARK-REPORT.md") },
        )
    }

    let rc = run_benchmark_cli(
      app_dir,
      ws_dir,
      scratch_dir,
      out_json,
      out_md,
      n_repeats,
      n_boot,
      20261128,
      keep_scratch,
    )
    if rc != 0 {
      @env.exit(rc)
    }
    return
  }

  if cmd == "live-landing" {
    let mut app_dir = path_join(ws_default, "beta-app/ledgerflow")
    let mut ws_dir = ws_default
    let mut scratch_dir = default_scratch_parent("selune-live-landing-scratch")
    let mut out_json_opt : String? = None
    let mut keep_scratch = false

    let mut i = 2
    while i < args.length() {
      let a = args[i]
      if a == "--app" && i + 1 < args.length() {
        app_dir = args[i + 1]
        i = i + 2
      } else if a == "--workspace" && i + 1 < args.length() {
        ws_dir = args[i + 1]
        i = i + 2
      } else if a == "--scratch" && i + 1 < args.length() {
        scratch_dir = args[i + 1]
        i = i + 2
      } else if a == "--out" && i + 1 < args.length() {
        out_json_opt = Some(args[i + 1])
        i = i + 2
      } else if a == "--keep-scratch" {
        keep_scratch = true
        i = i + 1
      } else if a == "--help" || a == "-h" {
        print_usage()
        return
      } else {
        println("ERROR: unknown flag for live-landing: " + a)
        @env.exit(2)
      }
    }

    let rc = run_live_landing_cli(app_dir, ws_dir, scratch_dir, out_json_opt, keep_scratch)
    if rc != 0 {
      @env.exit(rc)
    }
    return
  }

  if cmd == "e2e" {
    let mut app_dir = path_join(ws_default, "beta-app/ledgerflow")
    let mut ws_dir = ws_default
    let mut scratch_dir = default_scratch_parent("selune-e2e-scratch")
    let mut out_json = default_scratch_parent("selune-e2e-results.json")
    let mut out_set = false
    let mut keep_scratch = false
    let mut inject_failure : String? = None

    let mut i = 2
    while i < args.length() {
      let a = args[i]
      if a == "--app" && i + 1 < args.length() {
        app_dir = args[i + 1]
        i = i + 2
      } else if a == "--workspace" && i + 1 < args.length() {
        ws_dir = args[i + 1]
        i = i + 2
      } else if a == "--scratch" && i + 1 < args.length() {
        scratch_dir = args[i + 1]
        i = i + 2
      } else if a == "--out" && i + 1 < args.length() {
        out_json = args[i + 1]
        out_set = true
        i = i + 2
      } else if a == "--keep-scratch" {
        keep_scratch = true
        i = i + 1
      } else if a == "--inject-failure" {
        if i + 1 < args.length() && !args[i + 1].has_prefix("-") {
          inject_failure = Some(args[i + 1])
          i = i + 2
        } else {
          inject_failure = Some("injected")
          i = i + 1
        }
      } else if a.has_prefix("--inject-failure=") {
        inject_failure = Some(a.clamped_view(start="--inject-failure=".length()).to_owned())
        i = i + 1
      } else if a == "--help" || a == "-h" {
        print_usage()
        return
      } else {
        println("ERROR: unknown flag for e2e: " + a)
        @env.exit(2)
      }
    }
    let _ = out_set
    let rc = run_e2e_cli(app_dir, ws_dir, scratch_dir, out_json, keep_scratch, inject_failure)
    if rc != 0 {
      @env.exit(rc)
    }
    return
  }

  println("ERROR: unknown subcommand: " + cmd)
  print_usage()
  @env.exit(2)
}
