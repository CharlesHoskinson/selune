///| Gap V2-2 / O3: Pure MoonBit 1.0 RC1 runner for `selune-language-adapter/1`
/// check and test commands inside hermetic `bwrap --unshare-all` (with strict
/// timeout and direct fallback when `bwrap` is unavailable), mapping outcomes
/// onto the exact 10 canonical evidence verdicts and emitting structured
/// `moonbit-evidence/1` JSON.

///|
struct AdapterProcResult {
  supported : Bool
  exit_code : Int
  timed_out : Bool
  missing_tool : Bool
  cancelled : Bool
  stdout : String
  stderr : String
  duration_ms : Int64
}

///|
struct AdapterCheckStep {
  obligation : String
  command : Array[String]
  status : String
  exit_code : Int
  timed_out : Bool
  duration_ms : Int64
  sandbox_policy : String
  output_digest : String
  stdout : String
  stderr : String
}

///|
struct AdapterRunReport {
  adapter_id : String
  language : String
  manifest_path : String
  manifest_digest : String
  repo : String
  sandbox_policy : String
  overall_status : String
  checks : Array[AdapterCheckStep]
}

///|
fn adapter_sha256_hex(s : String) -> String {
  let bytes = @utf8.encode(s)
  let digest = @crypto.sha256(bytes)
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for b in digest {
    let v = b.to_int()
    let hi = (v >> 4) & 0x0f
    let lo = v & 0x0f
    sb.write_char(Int::unsafe_to_char(hex[hi].to_int()))
    sb.write_char(Int::unsafe_to_char(hex[lo].to_int()))
  }
  sb.to_string()
}

///|
fn split_parent_and_base(path : String) -> (String, String) {
  let n = path.length()
  let mut idx = -1
  for i = n - 1; i >= 0; i = i - 1 {
    if path[i] == 47 {
      idx = i
      break
    }
  }
  if idx < 0 {
    (".", path)
  } else if idx == 0 {
    ("/", path[1:].to_owned())
  } else {
    (path[:idx].to_owned(), path[idx + 1:].to_owned())
  }
}

///|
fn build_bwrap_argv(
  bwrap_bin : String,
  repo_abs : String,
  cmd : Array[String],
  resolved_bin : String,
  use_tmp_overlay? : Bool = true,
) -> Array[String] {
  let (bin_dir, bin_base) = split_parent_and_base(resolved_bin)
  let argv : Array[String] = [
    bwrap_bin,
    "--unshare-all",
    "--unshare-net",
    "--die-with-parent",
    "--new-session",
    "--ro-bind",
    "/usr",
    "/usr",
    "--symlink",
    "usr/bin",
    "/bin",
    "--symlink",
    "usr/sbin",
    "/sbin",
    "--symlink",
    "usr/lib",
    "/lib",
    "--ro-bind-try",
    "/lib64",
    "/lib64",
    "--dir",
    "/etc",
    "--ro-bind-try",
    "/etc/ld.so.cache",
    "/etc/ld.so.cache",
    "--proc",
    "/proc",
    "--dev",
    "/dev",
    "--size",
    "536870912",
    "--tmpfs",
    "/tmp",
    "--dir",
    "/opt",
    "--dir",
    "/work",
  ]
  let mut exec_prog = cmd[0]
  let mut path_val = "/usr/bin:/bin"
  // Bind non-/usr tool binary directory read-only into /opt/toolbin so tools like
  // ~/.moon/bin/moon or ~/.cargo/bin/cargo execute hermetically inside bwrap.
  if !bin_dir.has_prefix("/usr") && bin_dir != "/bin" && bin_dir != "/sbin" {
    argv.push("--ro-bind")
    argv.push(bin_dir)
    argv.push("/opt/toolbin")
    path_val = "/opt/toolbin:" + path_val
    exec_prog = "/opt/toolbin/" + bin_base
  } else {
    exec_prog = resolved_bin
  }
  // If HOME/.moon exists, bind it read-only to /opt/moon for MoonBit adapters.
  match @env.get_env_vars().get("HOME") {
    Some(home) if !home.is_empty() => {
      let moon_home = join_path(home, ".moon")
      let has_moon = @fs.is_dir(moon_home) catch { _ => false }
      if has_moon {
        let mh_real = host_realpath(moon_home).unwrap_or(moon_home)
        argv.push("--ro-bind")
        argv.push(mh_real)
        argv.push("/opt/moon")
        path_val = "/opt/moon/bin:" + path_val
        if bin_base == "moon" {
          exec_prog = "/opt/moon/bin/moon"
        }
      }
    }
    _ => ()
  }
  // Mount repository read-only (with ephemeral tmp-overlay when supported) so checks never mutate host repo.
  if use_tmp_overlay {
    argv.push("--overlay-src")
    argv.push(repo_abs)
    argv.push("--tmp-overlay")
    argv.push("/work/src")
  } else {
    argv.push("--ro-bind")
    argv.push(repo_abs)
    argv.push("/work/src")
  }
  argv.push("--chdir")
  argv.push("/work/src")
  argv.push("--clearenv")
  argv.push("--setenv")
  argv.push("PATH")
  argv.push(path_val)
  argv.push("--setenv")
  argv.push("MOON_HOME")
  argv.push("/opt/moon")
  argv.push("--setenv")
  argv.push("HOME")
  argv.push("/tmp")
  argv.push("--setenv")
  argv.push("TMPDIR")
  argv.push("/tmp")
  argv.push("--setenv")
  argv.push("LC_ALL")
  argv.push("C")
  argv.push("--setenv")
  argv.push("TZ")
  argv.push("UTC")
  argv.push("--")
  argv.push(exec_prog)
  for i = 1; i < cmd.length(); i = i + 1 {
    argv.push(cmd[i])
  }
  argv
}

///|
fn execute_single_adapter_cmd(
  obligation : String,
  cmd : Array[String],
  repo_abs : String,
  timeout_ms : Int64,
  use_bwrap : Bool,
) -> AdapterCheckStep {
  if cmd.is_empty() {
    return {
      obligation,
      command: cmd,
      status: @src.map_command_outcome_to_verdict(0, false, false, false, true),
      exit_code: -1,
      timed_out: false,
      duration_ms: 0L,
      sandbox_policy: "none",
      output_digest: "sha256:" + adapter_sha256_hex(""),
      stdout: "",
      stderr: "adapter command not configured",
    }
  }
  if !host_is_native() {
    return {
      obligation,
      command: cmd,
      status: "unsupported",
      exit_code: -1,
      timed_out: false,
      duration_ms: 0L,
      sandbox_policy: "non_native_unsupported",
      output_digest: "sha256:" + adapter_sha256_hex(""),
      stdout: "",
      stderr: "native target required to execute adapter commands",
    }
  }

  let resolved_opt = host_which(cmd[0])
  match resolved_opt {
    None =>
      return {
        obligation,
        command: cmd,
        status: @src.map_command_outcome_to_verdict(127, false, true, false, false),
        exit_code: 127,
        timed_out: false,
        duration_ms: 1L,
        sandbox_policy: "preflight_missing_tool",
        output_digest: "sha256:" + adapter_sha256_hex("missing_tool:" + cmd[0]),
        stdout: "",
        stderr: "tool not found on PATH: " + cmd[0],
      }
    Some(resolved_raw) => {
      let resolved_bin = host_realpath(resolved_raw).unwrap_or(resolved_raw)
      let mut sandbox_policy = "direct_fallback"
      let mut proc_res : AdapterProcResult = {
        supported: true,
        exit_code: -1,
        timed_out: false,
        missing_tool: false,
        cancelled: false,
        stdout: "",
        stderr: "",
        duration_ms: 0L,
      }
      let mut ran = false
      if use_bwrap {
        match host_which("bwrap") {
          Some(bwrap_bin) => {
            let bwrap_argv = build_bwrap_argv(
              bwrap_bin,
              repo_abs,
              cmd,
              resolved_bin,
              use_tmp_overlay=true,
            )
            let br = host_exec_cmd(bwrap_argv, repo_abs, timeout_ms)
            // If bwrap itself failed (e.g. tmp-overlay unsupported on nested overlayfs),
            // retry hermetic bwrap with read-only bind before falling back to direct execution.
            if !br.timed_out &&
              br.exit_code != 0 &&
              br.stderr.contains("bwrap:") {
              let bwrap_ro_argv = build_bwrap_argv(
                bwrap_bin,
                repo_abs,
                cmd,
                resolved_bin,
                use_tmp_overlay=false,
              )
              let br_ro = host_exec_cmd(bwrap_ro_argv, repo_abs, timeout_ms)
              if !br_ro.timed_out &&
                br_ro.exit_code != 0 &&
                br_ro.stderr.contains("bwrap:") {
                ran = false
              } else {
                sandbox_policy = "bwrap-unshare-all-net:ro-bind:clearenv:C:UTC"
                proc_res = br_ro
                ran = true
              }
            } else {
              sandbox_policy = "bwrap-unshare-all-net:tmp-overlay:clearenv:C:UTC"
              proc_res = br
              ran = true
            }
          }
          None => ()
        }
      }
      if !ran {
        sandbox_policy = "direct_fallback"
        proc_res = host_exec_cmd(cmd, repo_abs, timeout_ms)
      }
      let verdict = if !proc_res.supported {
        "unsupported"
      } else {
        @src.map_command_outcome_to_verdict(
          proc_res.exit_code,
          proc_res.timed_out,
          proc_res.missing_tool,
          proc_res.cancelled,
          false,
        )
      }
      let combined = proc_res.stdout + "\n---\n" + proc_res.stderr
      {
        obligation,
        command: cmd,
        status: verdict,
        exit_code: proc_res.exit_code,
        timed_out: proc_res.timed_out,
        duration_ms: proc_res.duration_ms,
        sandbox_policy,
        output_digest: "sha256:" + adapter_sha256_hex(combined),
        stdout: proc_res.stdout,
        stderr: proc_res.stderr,
      }
    }
  }
}

///|
fn run_adapter_checks_internal(
  manifest_path : String,
  repo_dir : String,
  timeout_s : Int,
  use_bwrap : Bool,
) -> Result[AdapterRunReport, String] {
  let raw = @fs.read_file_to_string(manifest_path) catch {
    _ => return Err("cannot read adapter manifest: " + manifest_path)
  }
  let (rep, parsed_opt) = @src.validate_adapter_json(manifest_path, raw)
  if !rep.ok {
    let sb = StringBuilder()
    sb.write_string("invalid adapter manifest: ")
    sb.write_string(manifest_path)
    for e in rep.errors {
      sb.write_string(" [")
      sb.write_string(e.code)
      sb.write_string("] ")
      sb.write_string(e.field)
      sb.write_string(": ")
      sb.write_string(e.message)
    }
    return Err(sb.to_string())
  }
  let lang_adapter = match parsed_opt {
    Some(@src.ParsedAdapter::Lang(la)) => la
    Some(@src.ParsedAdapter::Lib(_)) =>
      return Err(
        "adapter run-checks requires a selune-language-adapter/1 manifest (got library adapter)",
      )
    Some(@src.ParsedAdapter::Agent(_)) =>
      return Err(
        "adapter run-checks requires a selune-language-adapter/1 manifest (got agent adapter)",
      )
    None => return Err("failed to parse adapter manifest: " + manifest_path)
  }
  let is_d = @fs.is_dir(repo_dir) catch { _ => false }
  if !is_d {
    return Err("repo directory not found: " + repo_dir)
  }
  let repo_abs = host_realpath(repo_dir).unwrap_or(repo_dir)
  let eff_timeout_ms : Int64 = if timeout_s < 1 {
    60000L
  } else {
    timeout_s.to_int64() * 1000L
  }

  let check_step = execute_single_adapter_cmd(
    "adapter_check",
    lang_adapter.check_cmd,
    repo_abs,
    eff_timeout_ms,
    use_bwrap,
  )
  let test_step = execute_single_adapter_cmd(
    "adapter_test",
    lang_adapter.test_cmd,
    repo_abs,
    eff_timeout_ms,
    use_bwrap,
  )
  let checks = [check_step, test_step]
  let overall_status = @src.aggregate_adapter_verdict([
    check_step.status,
    test_step.status,
  ])
  let sandbox_policy = if check_step.sandbox_policy == test_step.sandbox_policy {
    check_step.sandbox_policy
  } else if check_step.sandbox_policy.has_prefix("bwrap-") {
    check_step.sandbox_policy
  } else {
    test_step.sandbox_policy
  }
  Ok({
    adapter_id: lang_adapter.adapter_id,
    language: lang_adapter.language,
    manifest_path,
    manifest_digest: lang_adapter.raw_sha256,
    repo: repo_abs,
    sandbox_policy,
    overall_status,
    checks,
  })
}

///|
fn json_escape_local(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == 34 {
      buf.write_string("\\\"")
    } else if ch == 92 {
      buf.write_string("\\\\")
    } else if ch == 10 {
      buf.write_string("\\n")
    } else if ch == 13 {
      buf.write_string("\\r")
    } else if ch == 9 {
      buf.write_string("\\t")
    } else if ch < 32 {
      buf.write_string("\\u00")
      let hex = "0123456789abcdef"
      let hi = (ch.to_int() >> 4) & 0x0f
      let lo = ch.to_int() & 0x0f
      buf.write_char(Int::unsafe_to_char(hex[hi].to_int()))
      buf.write_char(Int::unsafe_to_char(hex[lo].to_int()))
    } else {
      buf.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
fn str_arr_to_json_local(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_escape_local(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn adapter_run_report_to_json(rep : AdapterRunReport) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"schema\":\"moonbit-evidence/1\"")
  sb.write_string(",\"kind\":\"adapter_validation\"")
  sb.write_string(",\"adapter_id\":")
  sb.write_string(json_escape_local(rep.adapter_id))
  sb.write_string(",\"language\":")
  sb.write_string(json_escape_local(rep.language))
  sb.write_string(",\"manifest_path\":")
  sb.write_string(json_escape_local(rep.manifest_path))
  sb.write_string(",\"manifest_digest\":")
  sb.write_string(json_escape_local(rep.manifest_digest))
  sb.write_string(",\"repo\":")
  sb.write_string(json_escape_local(rep.repo))
  sb.write_string(",\"sandbox_policy\":")
  sb.write_string(json_escape_local(rep.sandbox_policy))
  sb.write_string(",\"result\":")
  sb.write_string(json_escape_local(rep.overall_status))
  sb.write_string(",\"ok\":")
  sb.write_string(if rep.overall_status == "passed" { "true" } else { "false" })
  sb.write_string(",\"checks\":[")
  for i = 0; i < rep.checks.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let c = rep.checks[i]
    let ev_id = "ev:sha256:" +
      adapter_sha256_hex(
        rep.adapter_id +
        "|" +
        rep.manifest_digest +
        "|" +
        c.obligation +
        "|" +
        c.status +
        "|" +
        c.output_digest,
      )
    sb.write_string("{\"evidence_id\":")
    sb.write_string(json_escape_local(ev_id))
    sb.write_string(",\"obligation\":")
    sb.write_string(json_escape_local(c.obligation))
    sb.write_string(",\"method\":")
    sb.write_string(json_escape_local("adapter:" + rep.language))
    sb.write_string(",\"command\":")
    sb.write_string(str_arr_to_json_local(c.command))
    sb.write_string(",\"result\":")
    sb.write_string(json_escape_local(c.status))
    sb.write_string(",\"exit_code\":")
    sb.write_string(c.exit_code.to_string())
    sb.write_string(",\"timed_out\":")
    sb.write_string(if c.timed_out { "true" } else { "false" })
    sb.write_string(",\"duration_ms\":")
    sb.write_string(c.duration_ms.to_string())
    sb.write_string(",\"sandbox_policy\":")
    sb.write_string(json_escape_local(c.sandbox_policy))
    sb.write_string(",\"receipt_digest\":")
    sb.write_string(json_escape_local(c.output_digest))
    sb.write_string(",\"stdout\":")
    sb.write_string(json_escape_local(c.stdout))
    sb.write_string(",\"stderr\":")
    sb.write_string(json_escape_local(c.stderr))
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn parse_int_simple(s : String) -> Int? {
  if s.is_empty() {
    return None
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i].to_int()
    if ch < 48 || ch > 57 {
      return None
    }
    acc = acc * 10 + (ch - 48)
  }
  Some(acc)
}

///|
fn cmd_run_checks(args : Array[String], json_mode : Bool) -> Int {
  let mut manifest_path : String? = None
  let mut repo_dir : String = "."
  let mut timeout_s = 60
  let mut use_bwrap = true
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--repo" && i + 1 < args.length() {
      repo_dir = args[i + 1]
      i = i + 2
    } else if a == "--timeout-s" && i + 1 < args.length() {
      match parse_int_simple(args[i + 1]) {
        Some(v) => timeout_s = v
        None => {
          println("error: invalid --timeout-s: " + args[i + 1])
          return 2
        }
      }
      i = i + 2
    } else if a == "--no-bwrap" {
      use_bwrap = false
      i = i + 1
    } else if a == "--json" {
      i = i + 1
    } else if !a.has_prefix("--") && manifest_path is None {
      manifest_path = Some(a)
      i = i + 1
    } else {
      println("error: unknown or unexpected argument: " + a)
      return 2
    }
  }
  let mp = match manifest_path {
    Some(p) => p
    None => {
      println("error: run-checks requires <manifest.json> --repo <dir>")
      return 2
    }
  }
  match run_adapter_checks_internal(mp, repo_dir, timeout_s, use_bwrap) {
    Ok(rep) => {
      if json_mode {
        println(adapter_run_report_to_json(rep))
      } else {
        println(
          "ADAPTER [" +
          rep.adapter_id +
          "] result=" +
          rep.overall_status +
          " sandbox=" +
          rep.sandbox_policy,
        )
        for c in rep.checks {
          println(
            "  - " +
            c.obligation +
            ": " +
            c.status +
            " (exit=" +
            c.exit_code.to_string() +
            ", " +
            c.duration_ms.to_string() +
            "ms)",
          )
        }
      }
      if rep.overall_status == "passed" { 0 } else { 1 }
    }
    Err(e) => {
      if json_mode {
        println(
          "{\"schema\":\"moonbit-evidence/1\",\"ok\":false,\"result\":\"tool-error\",\"error\":" +
          json_escape_local(e) +
          "}",
        )
      } else {
        println("error: " + e)
      }
      2
    }
  }
}
