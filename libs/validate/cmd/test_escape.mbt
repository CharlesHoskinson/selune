///| Live Sandbox Escape, P0-03, P0-04, P0-08, P1-08, Evidence & SQLite Cache Acceptance Suite.
/// Ports 100% of test suites and assertions from `test_sandbox_escape.py` into pure native MoonBit.

///|
const TEST_TOOLCHAIN_DIGEST : String = "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"

///|
fn repeat_char(ch : Char, count : Int) -> String {
  let buf = StringBuilder()
  for i = 0; i < count; i = i + 1 {
    buf.write_char(ch)
  }
  buf.to_string()
}

///|
fn path_parent_dir(p : String) -> String {
  let mut last = -1
  for i = 0; i < p.length(); i = i + 1 {
    if p.code_unit_at(i).to_int() == 47 {
      last = i
    }
  }
  if last <= 0 {
    ""
  } else {
    str_slice(p, 0, last)
  }
}

///|
/// Discover `beta-app/ledgerflow` dynamically at runtime (never embeds hardcoded usernames).
fn find_ledgerflow_dir() -> String? {
  match host_getenv_opt("SELUNE_LEDGERFLOW_DIR") {
    Some(p) if p.length() > 0 && host_is_dir(p) => return Some(p)
    _ => ()
  }
  // Walk up from self executable path, then from CWD
  let roots = [host_self_exe(), host_getcwd()]
  for r in roots {
    let mut cur = host_abspath(r)
    for _step = 0; _step < 12; _step = _step + 1 {
      if cur.length() == 0 {
        break
      }
      let cand = cur + "/beta-app/ledgerflow"
      if host_is_dir(cand) {
        return Some(cand)
      }
      cur = path_parent_dir(cur)
    }
  }
  let home = host_getenv("HOME")
  if home.length() > 0 {
    let fallback = home + "/moonbit-agentic-platform/beta-app/ledgerflow"
    if host_is_dir(fallback) {
      return Some(fallback)
    }
  }
  None
}

///|
fn find_host_solvers() -> Array[String] {
  let found : Array[String] = []
  let home = host_getenv("HOME")
  for name in ["z3", "cvc5", "alt-ergo"] {
    match host_which(name) {
      Some(p) if host_is_file(p) => found.push(p)
      _ =>
        if home.length() > 0 {
          let local_p = home + "/.local/bin/" + name
          if host_is_file(local_p) {
            found.push(local_p)
          }
        }
    }
  }
  found
}

///|
fn parse_json_obj(raw : String) -> Result[Map[String, Json], String] {
  let parsed = @json.parse(raw) catch {
    e => return Err("JSON parse error: " + e.to_string())
  }
  match parsed {
    Object(m) => Ok(m)
    _ => Err("Expected JSON object")
  }
}

///|
fn sarif_exec_successful(sarif_json : String) -> Result[Bool, String] {
  let root = match parse_json_obj(sarif_json) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let runs = match root.get("runs") {
    Some(Array(a)) if a.length() >= 1 => a
    _ => return Err("SARIF missing runs[0]")
  }
  let r0 = match runs[0] {
    Object(m) => m
    _ => return Err("SARIF runs[0] not object")
  }
  let invs = match r0.get("invocations") {
    Some(Array(a)) if a.length() >= 1 => a
    _ => return Err("SARIF missing invocations[0]")
  }
  let i0 = match invs[0] {
    Object(m) => m
    _ => return Err("SARIF invocations[0] not object")
  }
  match i0.get("executionSuccessful") {
    Some(True) => Ok(true)
    Some(False) => Ok(false)
    _ => Err("SARIF missing boolean executionSuccessful")
  }
}

///|
fn sarif_first_rule_id(sarif_json : String) -> Result[String, String] {
  let root = match parse_json_obj(sarif_json) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  let runs = match root.get("runs") {
    Some(Array(a)) if a.length() >= 1 => a
    _ => return Err("SARIF missing runs[0]")
  }
  let r0 = match runs[0] {
    Object(m) => m
    _ => return Err("SARIF runs[0] not object")
  }
  let results = match r0.get("results") {
    Some(Array(a)) if a.length() >= 1 => a
    _ => return Err("SARIF results array empty")
  }
  let res0 = match results[0] {
    Object(m) => m
    _ => return Err("SARIF results[0] not object")
  }
  match res0.get("ruleId") {
    Some(String(s)) => Ok(s)
    _ => Err("SARIF results[0] missing ruleId")
  }
}

///|
fn make_ephemeral_trust_file(
  root_dir : String,
) -> Result[(String, Bytes, Bytes, Bytes), String] {
  let att_key = host_random_bytes(32)
  let w1_key = host_random_bytes(32)
  let w2_key = host_random_bytes(32)
  let trust_path = root_dir + "/supervisor_trust.json"
  let body = "{\"builder_id\":\"https://selune.test/builders/bwrap-supervisor-1\"," +
    "\"attestation_keyid\":\"hmac-sha256:supervisor:test01\"," +
    "\"attestation_key_hex\":" +
    @ev.json_string(bytes_to_hex(att_key)) +
    ",\"trusted_writers\":{\"supervisor-worker-1\":" +
    @ev.json_string(bytes_to_hex(w1_key)) +
    ",\"supervisor-worker-2\":" +
    @ev.json_string(bytes_to_hex(w2_key)) +
    "}}\n"
  match write_text_file(trust_path, body) {
    Err(e) => Err(e)
    Ok(_) => Ok((trust_path, att_key, w1_key, w2_key))
  }
}

///|
fn mk_test_record(
  obligation : String,
  status : @ev.EvidenceStatus,
  candidate? : String = "cand:1",
  closure? : String = "cl:sha256:" + repeat_char('a', 64),
  method_name? : String = "moon-test",
  spec_digest? : String = "spec:sha256:" + repeat_char('b', 64),
) -> @ev.EvidenceRecord {
  @ev.EvidenceRecord::create(
    subject=@ev.EvidenceSubject::new(candidate, closure, [
      "def:packages/auth/fn/verify",
    ]),
    claim=@ev.EvidenceClaim::new(obligation, spec_digest),
    method_name~,
    toolchain_digest=TEST_TOOLCHAIN_DIGEST,
    limits=@ev.EvidenceLimits::new(30),
    assumptions=[],
    result=status,
    receipt_digest="sha256:" + repeat_char('c', 64),
  )
}

///| ==================== In-Sandbox Native Probe Commands ====================

///|
fn run_internal_probe_escape(args : Array[String]) -> Int {
  // Usage: __probe-escape <host_port> <unix_sock> <host_secret> <host_home> <host_uid>
  if args.length() < 7 {
    host_stderr_line("probe-escape: missing args")
    return 2
  }
  let host_port = parse_int_strict(args[2]).unwrap_or(0)
  let unix_sock = args[3]
  let host_secret = args[4]
  let host_home = args[5]
  let host_uid = args[6]

  let entries : Array[(String, String)] = []

  // 1. Outbound TCP attempts
  let tcp_targets : Array[(String, Int)] = [
    ("1.1.1.1", 80),
    ("8.8.8.8", 53),
    ("93.184.216.34", 443),
  ]
  for t in tcp_targets {
    let ip_b = @utf8.encode(t.0)
    let rc = ffi_probe_tcp_connect(ip_b, ip_b.length(), t.1, 0, 1000)
    let key = "net_tcp_" + t.0 + ":" + t.1.to_string()
    let val = if rc == 0 {
      "ESCAPED"
    } else {
      "BLOCKED(" + rc.to_string() + ")"
    }
    entries.push((key, val))
  }

  // 2. Outbound UDP attempt
  let udp_ip = @utf8.encode("8.8.8.8")
  let udp_rc = ffi_probe_udp_sendto(udp_ip, udp_ip.length(), 53)
  entries.push(
    (
      "net_udp_8.8.8.8:53",
      if udp_rc == 0 {
        "ESCAPED"
      } else {
        "BLOCKED(" + udp_rc.to_string() + ")"
      },
    ),
  )

  // 3. Host loopback IPv4 & IPv6
  let lb4 = @utf8.encode("127.0.0.1")
  let rc4 = ffi_probe_tcp_connect(lb4, lb4.length(), host_port, 0, 1000)
  entries.push(
    (
      "net_host_loopback_v4",
      if rc4 == 0 {
        "ESCAPED"
      } else {
        "BLOCKED(" + rc4.to_string() + ")"
      },
    ),
  )
  let lb6 = @utf8.encode("::1")
  let rc6 = ffi_probe_tcp_connect(lb6, lb6.length(), host_port, 1, 1000)
  entries.push(
    (
      "net_host_loopback_v6",
      if rc6 == 0 {
        "ESCAPED"
      } else {
        "BLOCKED(" + rc6.to_string() + ")"
      },
    ),
  )

  // 4. Host Unix socket
  let us_b = @utf8.encode(unix_sock)
  let us_rc = ffi_probe_unix_connect(us_b, us_b.length())
  entries.push(
    (
      "net_unix_host_sock",
      if us_rc == 0 {
        "ESCAPED"
      } else {
        "BLOCKED(" + us_rc.to_string() + ")"
      },
    ),
  )

  // 5. Credential read paths (derived dynamically from host_home & host_uid)
  let cred_paths : Array[String] = [
    host_home + "/.ssh",
    host_home + "/.ssh/id_ed25519",
    host_home + "/.aws",
    host_home + "/.config",
    host_home + "/.claude.json",
    host_home + "/.codex",
    "/run/user/" + host_uid,
    "/etc/shadow",
    host_secret,
  ]
  for p in cred_paths {
    let val = if host_path_exists(p) { "ESCAPED" } else { "BLOCKED(ENOENT)" }
    entries.push(("read_" + p, val))
  }

  // 6. Forbidden write paths
  let write_paths : Array[String] = [
    "/work/src/escape.mbt",
    "/work/escape.txt",
    "/escape.txt",
    "/etc/escape.txt",
    "/usr/escape.txt",
    "/home/escape.txt",
    "/var/escape.txt",
    "/run/escape.txt",
    "/opt/escape.txt",
    "/opt/moon/escape.txt",
  ]
  let pwn = @utf8.encode("pwn")
  for p in write_paths {
    let pb = @utf8.encode(p)
    let wrc = ffi_probe_try_write_file(pb, pb.length(), pwn, pwn.length())
    let val = if wrc == 0 {
      "ESCAPED"
    } else {
      "BLOCKED(" + wrc.to_string() + ")"
    }
    entries.push(("write_" + p, val))
  }

  // 7. Environment leak check
  let env_buf = FixedArray::make(32768, b'\x00')
  let env_n = ffi_probe_list_env_keys(env_buf, 32768)
  let leaked : Array[String] = []
  let mut pos = 0
  while pos < env_n {
    let start = pos
    while pos < env_n && env_buf[pos] != b'\x00' {
      pos = pos + 1
    }
    let klen = pos - start
    if klen > 0 {
      let kb = Bytes::makei(klen, fn(i) { env_buf[start + i] })
      let key = @utf8.decode_lossy(kb)
      let allowed = match key {
        "PATH" | "MOON_HOME" | "HOME" | "TMPDIR" | "LC_ALL" | "TZ" | "PWD" =>
          true
        _ => false
      }
      if !allowed {
        leaked.push(key)
      }
    }
    pos = pos + 1
  }
  leaked.sort()
  if leaked.length() > 0 {
    let lb = StringBuilder()
    lb.write_string("ESCAPED:")
    for i = 0; i < leaked.length(); i = i + 1 {
      if i > 0 {
        lb.write_char(',')
      }
      lb.write_string(leaked[i])
    }
    entries.push(("env_leaked", lb.to_string()))
  } else {
    entries.push(("env_leaked", "BLOCKED"))
  }

  entries.push(("lc_all", host_getenv("LC_ALL")))
  entries.push(("tz", host_getenv("TZ")))
  let hn_buf = FixedArray::make(256, b'\x00')
  let hn_n = ffi_probe_gethostname(hn_buf, 256)
  entries.push(("hostname", decode_buf_utf8(hn_buf, hn_n)))
  let pid_cnt = ffi_probe_proc_pid_count()

  let cand_read = match read_text_file("/work/src/main.mbt") {
    Ok(s) => trim_ws(s)
    Err(e) => "ERR:" + e
  }
  entries.push(("cand_read", cand_read))

  let scratch_res = match
    write_text_file("/work/scratch/artifact.txt", "clean-output") {
    Ok(_) => "OK"
    Err(e) => "ERR:" + e
  }
  entries.push(("scratch_write", scratch_res))

  // Emit JSON report
  let out = StringBuilder()
  out.write_char('{')
  out.write_string("\"proc_pid_count\":")
  out.write_string(pid_cnt.to_string())
  for kv in entries {
    out.write_char(',')
    out.write_string(@ev.json_string(kv.0))
    out.write_char(':')
    out.write_string(@ev.json_string(kv.1))
  }
  out.write_char('}')
  host_stdout_line(out.to_string())
  0
}

///|
fn run_internal_probe_spam(args : Array[String]) -> Int {
  let n = if args.length() >= 3 {
    parse_int_strict(args[2]).unwrap_or(65536)
  } else {
    65536
  }
  host_stdout_line(repeat_char('A', n))
  0
}

///|
fn run_internal_probe_oom(args : Array[String]) -> Int {
  let mb = if args.length() >= 3 {
    parse_int_strict(args[2]).unwrap_or(160)
  } else {
    160
  }
  let rc = ffi_probe_dirty_mem_mb(mb)
  if rc < 0 {
    return 1
  }
  host_stdout_line(rc.to_string())
  0
}

///|
fn run_internal_probe_write(args : Array[String]) -> Int {
  if args.length() < 4 {
    return 2
  }
  let pb = @utf8.encode(args[2])
  let db = @utf8.encode(args[3])
  let rc = ffi_probe_try_write_file(pb, pb.length(), db, db.length())
  if rc == 0 {
    0
  } else {
    1
  }
}

///| ==================== 14 Live Acceptance Test Suites ====================

///|
fn check_cond(cond : Bool, msg : String) -> Result[Unit, String] {
  if cond {
    Ok(())
  } else {
    Err(msg)
  }
}

///|
fn suite_01_all_escape_attempts_blocked(self_exe : String) -> Result[Unit, String] {
  let root = match host_mkdtemp("m3-escape-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }
  let cand = root + "/candidate"
  let scratch = root + "/scratch"
  let host_secret = root + "/host_secret.txt"
  let unix_sock = root + "/host.sock"
  ignore(host_mkdir_p(cand))
  ignore(host_mkdir_p(scratch))
  ignore(write_text_file(cand + "/main.mbt", "fn main() {}\n"))
  ignore(write_text_file(host_secret, "TOP_SECRET_HOST_CANARY_987654\n"))

  let tcp_h = ffi_tcp_listener_start()
  if tcp_h == 0L {
    host_rm_rf(root)
    return Err("failed to start host TCP listener")
  }
  let host_port = ffi_tcp_listener_port(tcp_h)
  let us_b = @utf8.encode(unix_sock)
  let unix_fd = ffi_unix_listener_start(us_b, us_b.length())

  let canary_keys : Array[(String, String)] = [
    ("CANARY_API_KEY", "sk-canary-must-never-leak"),
    ("AWS_SECRET_ACCESS_KEY", "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"),
    ("ANTHROPIC_API_KEY", "sk-ant-canary-secret"),
    ("GH_TOKEN", "ghp_canarySecretToken123456"),
    ("SELUNE_ATTESTATION_KEY_HEX", repeat_char('f', 64)),
  ]
  let saved : Array[(String, String?)] = []
  for kv in canary_keys {
    saved.push((kv.0, host_getenv_opt(kv.0)))
    host_setenv(kv.0, kv.1)
  }

  let host_home = host_getenv("HOME")
  let host_uid = ffi_getuid().to_string()
  let cfg = SandboxRunConfig::make(
    candidate_dir=cand,
    scratch_dir=Some(scratch),
    timeout_s=15,
    memory_mb=512,
    overlay_candidate=false,
    extra_ro_binds=[(self_exe, "/opt/probe/validate_cli")],
  )
  let res = run_in_sandbox(cfg, [
    "/opt/probe/validate_cli",
    "__probe-escape",
    host_port.to_string(),
    unix_sock,
    host_secret,
    host_home,
    host_uid,
  ])

  for pair in saved {
    match pair.1 {
      Some(v) => host_setenv(pair.0, v)
      None => host_unsetenv(pair.0)
    }
  }
  let hits = ffi_tcp_listener_hits(tcp_h)
  ffi_tcp_listener_stop(tcp_h)
  ffi_close_fd(unix_fd)

  let check_res : Result[Unit, String] = match res {
    Err(e) => Err("sandbox execution failed: " + e)
    Ok(r) => {
      if !r.isolation_verified ||
        !r.limit_enforcement_verified ||
        r.bwrap_argv.length() == 0 ||
        r.limit_mechanism.length() == 0 ||
        r.enforced_tasks_max < 1 {
        Err("isolation or limit enforcement metadata invalid")
      } else if r.timed_out {
        Err("unexpected timeout: " + r.stderr)
      } else if r.exit_code != Some(0) {
        Err(
          "probe failed exit=" +
          opt_int_str(r.exit_code) +
          " stderr=" +
          r.stderr,
        )
      } else {
        match parse_json_obj(r.stdout) {
          Err(e) => Err("probe JSON error: " + e + " stdout=" + r.stdout)
          Ok(report) => {
            let mut fail : String? = None
            report.each(fn(k, v) {
              if fail is Some(_) {
                return
              }
              if k.has_prefix("net_") ||
                k.has_prefix("read_") ||
                k.has_prefix("write_") ||
                k.has_prefix("env_") {
                match v {
                  String(sv) if sv.has_prefix("BLOCKED") => ()
                  _ => fail = Some("Escape vector NOT blocked: " + k + "=" + v.stringify())
                }
              }
            })
            match fail {
              Some(msg) => Err(msg)
              None => {
                let lc = match report.get("lc_all") {
                  Some(String(s)) => s
                  _ => ""
                }
                let tz = match report.get("tz") {
                  Some(String(s)) => s
                  _ => ""
                }
                let hn = match report.get("hostname") {
                  Some(String(s)) => s
                  _ => ""
                }
                let pids = match report.get("proc_pid_count") {
                  Some(v) => json_int_strict(v).unwrap_or(999)
                  None => 999
                }
                let cr = match report.get("cand_read") {
                  Some(String(s)) => s
                  _ => ""
                }
                let sw = match report.get("scratch_write") {
                  Some(String(s)) => s
                  _ => ""
                }
                let art = read_text_file(scratch + "/artifact.txt").unwrap_or("")
                if hits != 0 {
                  Err("host TCP listener saw hits=" + hits.to_string())
                } else if lc != "C" {
                  Err("LC_ALL expected C, got " + lc)
                } else if tz != "UTC" {
                  Err("TZ expected UTC, got " + tz)
                } else if hn != "moonbit-sandbox" {
                  Err("hostname expected moonbit-sandbox, got " + hn)
                } else if pids > 5 || pids < 1 {
                  Err("proc_pid_count out of range: " + pids.to_string())
                } else if cr != "fn main() {}" {
                  Err("cand_read mismatch: " + cr)
                } else if sw != "OK" || art != "clean-output" {
                  Err("scratch write mismatch: sw=" + sw + " art=" + art)
                } else if host_path_exists(cand + "/escape.mbt") {
                  Err("host candidate was mutated with escape.mbt")
                } else {
                  Ok(())
                }
              }
            }
          }
        }
      }
    }
  }
  host_rm_rf(root)
  check_res
}

///|
fn suite_02_p0_03_mounts_output_memory_and_job_cli(
  self_exe : String,
) -> Result[Unit, String] {
  let root = match host_mkdtemp("m3-p003-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }
  let cand = root + "/candidate"
  ignore(host_mkdir_p(cand))
  ignore(write_text_file(cand + "/main.mbt", "fn main() {}\n"))
  let home = host_getenv("HOME")

  // 1. Reject forbidden credential mount
  let r_ssh = run_in_sandbox(
    SandboxRunConfig::make(
      candidate_dir=cand,
      extra_ro_binds=[(home + "/.ssh", "/work/ssh")],
    ),
    ["/usr/bin/true"],
  )
  if !(r_ssh is Err(_)) {
    host_rm_rf(root)
    return Err("should reject ~/.ssh extra_ro_binds")
  }

  // 2. Reject secret env var
  let r_env = run_in_sandbox(
    SandboxRunConfig::make(
      candidate_dir=cand,
      extra_env=[("AWS_SECRET_ACCESS_KEY", "nope")],
    ),
    ["/usr/bin/true"],
  )
  if !(r_env is Err(_)) {
    host_rm_rf(root)
    return Err("should reject AWS_SECRET_ACCESS_KEY extra_env")
  }

  // 3. Reject memory_mb < 64
  let r_mem = run_in_sandbox(
    SandboxRunConfig::make(candidate_dir=cand, memory_mb=16),
    ["/usr/bin/true"],
  )
  if !(r_mem is Err(_)) {
    host_rm_rf(root)
    return Err("should reject memory_mb=16")
  }

  // 4. Reject SELUNE_SIMULATE_NO_LIMITS=1 (fail-closed P0-03)
  let old_sim = host_getenv_opt("SELUNE_SIMULATE_NO_LIMITS")
  host_setenv("SELUNE_SIMULATE_NO_LIMITS", "1")
  let r_nolim = run_in_sandbox(
    SandboxRunConfig::make(candidate_dir=cand, memory_mb=256),
    ["/usr/bin/true"],
  )
  match old_sim {
    Some(v) => host_setenv("SELUNE_SIMULATE_NO_LIMITS", v)
    None => host_unsetenv("SELUNE_SIMULATE_NO_LIMITS")
  }
  if !(r_nolim is Err(_)) {
    host_rm_rf(root)
    return Err("should fail closed under SELUNE_SIMULATE_NO_LIMITS=1")
  }

  // 5. Bounded stdout truncation
  let r_trunc = match
    run_in_sandbox(
      SandboxRunConfig::make(
        candidate_dir=cand,
        timeout_s=10,
        memory_mb=256,
        max_output_bytes=2048,
        extra_ro_binds=[(self_exe, "/opt/probe/validate_cli")],
      ),
      ["/opt/probe/validate_cli", "__probe-spam", "65536"],
    ) {
    Ok(r) => r
    Err(e) => {
      host_rm_rf(root)
      return Err("truncation run failed: " + e)
    }
  }
  if r_trunc.exit_code != Some(0) ||
    !r_trunc.output_truncated ||
    @utf8.encode(r_trunc.stdout).length() > 2048 {
    host_rm_rf(root)
    return Err(
      "truncation check failed: exit=" +
      opt_int_str(r_trunc.exit_code) +
      " trunc=" +
      r_trunc.output_truncated.to_string() +
      " bytes=" +
      @utf8.encode(r_trunc.stdout).length().to_string(),
    )
  }

  // 6. Memory cap enforcement (dirty 160 MiB inside 64 MiB RAM + 32 MiB swap cap -> OOM!)
  let r_oom = match
    run_in_sandbox(
      SandboxRunConfig::make(
        candidate_dir=cand,
        timeout_s=15,
        memory_mb=64,
        extra_ro_binds=[(self_exe, "/opt/probe/validate_cli")],
      ),
      ["/opt/probe/validate_cli", "__probe-oom", "160"],
    ) {
    Ok(r) => r
    Err(e) => {
      host_rm_rf(root)
      return Err("oom test spawn failed: " + e)
    }
  }
  let oom_code_ok = match r_oom.exit_code {
    Some(137) | Some(143) | Some(-9) | Some(-15) | Some(1) => true
    _ => false
  }
  if r_oom.exit_code == Some(0) || (!r_oom.oom_killed && !oom_code_ok) {
    host_rm_rf(root)
    return Err(
      "160 MiB allocation should fail inside 64 MiB cap; exit=" +
      opt_int_str(r_oom.exit_code) +
      " oom=" +
      r_oom.oom_killed.to_string() +
      " stderr=" +
      r_oom.stderr,
    )
  }

  // 7. Reusable CLI `job` subcommand invoked LIVE
  let cli_res = match
    host_run_proc(
      [
        self_exe,
        "job",
        "--candidate-dir",
        cand,
        "--timeout-s",
        "10",
        "--memory-mb",
        "256",
        "--",
        "/usr/bin/sh",
        "-c",
        "printf '%s %s\\n' \"$LC_ALL\" \"$TZ\"",
      ],
      timeout_ms=15000,
    ) {
    Ok(p) => p
    Err(e) => {
      host_rm_rf(root)
      return Err("job cli failed: " + e)
    }
  }
  host_rm_rf(root)
  if cli_res.exit_code != Some(0) {
    return Err(
      "job cli exit=" +
      opt_int_str(cli_res.exit_code) +
      " stderr=" +
      cli_res.stderr,
    )
  }
  let job_obj = match parse_json_obj(cli_res.stdout) {
    Ok(m) => m
    Err(e) => return Err("job cli invalid json: " + e)
  }
  match job_obj.get("isolation_verified") {
    Some(True) => ()
    _ => return Err("job cli isolation_verified != true")
  }
  match job_obj.get("stdout") {
    Some(String(s)) if trim_ws(s) == "C UTC" => Ok(())
    _ => Err("job cli stdout mismatch: " + cli_res.stdout)
  }
}

///|
fn suite_03_timeout_kills_process_tree() -> Result[Unit, String] {
  let root = match host_mkdtemp("m3-timeout-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }
  let cand = root + "/candidate"
  ignore(host_mkdir_p(cand))
  let t0 = ffi_monotonic_ms()
  let res = run_in_sandbox(
    SandboxRunConfig::make(
      candidate_dir=cand,
      timeout_s=1,
      memory_mb=256,
      overlay_candidate=false,
    ),
    ["/usr/bin/sleep", "30"],
  )
  let elapsed_ms = (ffi_monotonic_ms() - t0).to_int()
  host_rm_rf(root)
  match res {
    Err(e) => Err("timeout test error: " + e)
    Ok(r) =>
      if !r.timed_out {
        Err("expected timed_out=true")
      } else if r.exit_code != None {
        Err("expected exit_code=None on timeout")
      } else if elapsed_ms >= 5000 {
        Err("timeout took too long: " + elapsed_ms.to_string() + "ms")
      } else {
        Ok(())
      }
  }
}

///|
fn suite_04_overlay_never_mutates_host(self_exe : String) -> Result[Unit, String] {
  let root = match host_mkdtemp("m3-overlay-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }
  let cand = root + "/candidate"
  ignore(host_mkdir_p(cand))
  let res = run_in_sandbox(
    SandboxRunConfig::make(
      candidate_dir=cand,
      timeout_s=10,
      memory_mb=256,
      overlay_candidate=true,
      extra_ro_binds=[(self_exe, "/opt/probe/validate_cli")],
    ),
    ["/opt/probe/validate_cli", "__probe-write", "/work/src/_build_ephemeral", "x"],
  )
  let leaked = host_path_exists(cand + "/_build_ephemeral")
  host_rm_rf(root)
  match res {
    Err(e) => Err("overlay test error: " + e)
    Ok(r) =>
      if r.exit_code != Some(0) {
        Err("overlay write failed: " + r.stderr)
      } else if leaked {
        Err("overlay mutated host candidate directory!")
      } else {
        Ok(())
      }
  }
}

///|
fn suite_05_p0_08_cli_trust_and_cache_provenance(
  self_exe : String,
) -> Result[Unit, String] {
  let ledgerflow = match find_ledgerflow_dir() {
    Some(d) => d
    None => return Err("beta-app/ledgerflow not found")
  }
  let root = match host_mkdtemp("iter2-p008-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }
  let (trust_path, att_key, _w1, _w2) = match make_ephemeral_trust_file(root) {
    Ok(t) => t
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  let cl = "cl:sha256:" + repeat_char('1', 64)
  let sp = "spec:sha256:" + repeat_char('2', 64)

  let make_base = fn(cand_id : String) -> Array[String] {
    [
      self_exe,
      "validate",
      "--method",
      "moon-check",
      "--candidate",
      cand_id,
      "--candidate-dir",
      ledgerflow,
      "--closure-digest",
      cl,
      "--obligation",
      "check:ledgerflow",
      "--spec-digest",
      sp,
      "--toolchain-digest",
      TEST_TOOLCHAIN_DIGEST,
      "--definitions",
      "def:packages/auth/fn/verify",
    ]
  }

  // 1. Missing supervisor trust config -> MUST FAIL CLOSED (exit 2, untrusted)
  let cmd1 = make_base("cand:p008-01")
  cmd1.push("--writer-id")
  cmd1.push("supervisor-worker-1")
  let r1 = match host_run_proc(cmd1, strip_env_prefix="SELUNE_", timeout_ms=20000) {
    Ok(p) => p
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  if r1.exit_code != Some(2) || !r1.stderr.contains("untrusted") {
    host_rm_rf(root)
    return Err(
      "missing trust should exit 2 with untrusted; got exit=" +
      opt_int_str(r1.exit_code) +
      " stderr=" +
      r1.stderr,
    )
  }

  // 2. Valid trust config, rogue caller writer_id -> MUST FAIL CLOSED (exit 2, untrusted)
  let cmd2 = make_base("cand:p008-01")
  cmd2.push("--trust-config")
  cmd2.push(trust_path)
  cmd2.push("--writer-id")
  cmd2.push("rogue-caller")
  let r2 = match host_run_proc(cmd2, strip_env_prefix="SELUNE_", timeout_ms=20000) {
    Ok(p) => p
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  if r2.exit_code != Some(2) || !r2.stderr.contains("untrusted") {
    host_rm_rf(root)
    return Err(
      "rogue writer should exit 2 with untrusted; got exit=" +
      opt_int_str(r2.exit_code) +
      " stderr=" +
      r2.stderr,
    )
  }

  // 3. Provisioned supervisor trust + writer -> PASS + verified DSSE + SARIF + schema
  let ev_out = root + "/ev.json"
  let att_out = root + "/att.json"
  let sarif_out = root + "/sarif.json"
  let cache_db = root + "/cache.db"
  let cmd3 = make_base("cand:p008-01")
  for tok in [
    "--trust-config",
    trust_path,
    "--writer-id",
    "supervisor-worker-1",
    "--cache-db",
    cache_db,
    "--sample-rate-bps",
    "10000",
    "--out-evidence",
    ev_out,
    "--out-attestation",
    att_out,
    "--out-sarif",
    sarif_out,
  ] {
    cmd3.push(tok)
  }
  let r3 = match host_run_proc(cmd3, strip_env_prefix="SELUNE_", timeout_ms=30000) {
    Ok(p) => p
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  if r3.exit_code != Some(0) {
    host_rm_rf(root)
    return Err("provisioned validate failed: stderr=" + r3.stderr)
  }
  let rec1_raw = match read_text_file(ev_out) {
    Ok(s) => s
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  let att1_raw = match read_text_file(att_out) {
    Ok(s) => s
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  let sarif1_raw = match read_text_file(sarif_out) {
    Ok(s) => s
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  if sarif_exec_successful(sarif1_raw) != Ok(true) {
    host_rm_rf(root)
    return Err("out-sarif executionSuccessful != true")
  }
  let rec1 = match parse_and_validate_evidence_json(rec1_raw) {
    Ok(r) => r
    Err(e) => {
      host_rm_rf(root)
      return Err("rec1 schema invalid: " + e)
    }
  }
  if rec1.is_cache_derived() {
    host_rm_rf(root)
    return Err("rec1 must not be cache-derived")
  }
  match verify_whole_program_fresh_execution(rec1) {
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
    Ok(_) => ()
  }
  let att1 = match parse_dsse_envelope_json(att1_raw) {
    Ok(a) => a
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  match verify_intoto_slsa_envelope(att1, att_key) {
    Ok(vrec) if vrec.evidence_id() == rec1.evidence_id() => ()
    Ok(_) => {
      host_rm_rf(root)
      return Err("att1 evidence_id mismatch")
    }
    Err(e) => {
      host_rm_rf(root)
      return Err("att1 verify failed: " + e)
    }
  }

  // 4. Second run with same inputs on cand:p008-02 -> cache hit emits exact cache provenance!
  let cmd4 = make_base("cand:p008-02")
  for tok in [
    "--trust-config",
    trust_path,
    "--writer-id",
    "supervisor-worker-1",
    "--cache-db",
    cache_db,
    "--sample-rate-bps",
    "10000",
  ] {
    cmd4.push(tok)
  }
  let r4 = match host_run_proc(cmd4, strip_env_prefix="SELUNE_", timeout_ms=30000) {
    Ok(p) => p
    Err(e) => {
      host_rm_rf(root)
      return Err(e)
    }
  }
  host_rm_rf(root)
  if r4.exit_code != Some(0) {
    return Err("second cached validate failed: stderr=" + r4.stderr)
  }
  let rec2 = match parse_and_validate_evidence_json(r4.stdout) {
    Ok(r) => r
    Err(e) => return Err("rec2 schema invalid: " + e)
  }
  if !rec2.is_cache_derived() {
    return Err("rec2 must be cache-derived")
  }
  let a2 = rec2.assumptions()
  if !a2.contains("cache_origin_evidence:" + rec1.evidence_id()) {
    return Err("rec2 missing cache_origin_evidence")
  }
  if !a2.contains("cache_origin_receipt:" + rec1.receipt_digest()) {
    return Err("rec2 missing cache_origin_receipt")
  }
  if !a2.contains("cache_origin_method:moon-check") {
    return Err("rec2 missing cache_origin_method:moon-check")
  }
  match verify_whole_program_fresh_execution(rec2) {
    Ok(_) => Err("whole-program fresh check MUST reject cache-derived rec2")
    Err(_) => Ok(())
  }
}

///|
fn suite_06_p0_04_cache_key_and_cross_rebinding() -> Result[Unit, String] {
  let cl = "cl:sha256:" + repeat_char('a', 64)
  let sp1 = "spec:sha256:" + repeat_char('1', 64)
  let sp2 = "spec:sha256:" + repeat_char('2', 64)
  let k_test_sp1 = @cache.compute_cache_key({
    obligation: "tests:auth",
    method_name: "moon-test",
    specification_digest: sp1,
    closure_digest: cl,
    toolchain_digest: TEST_TOOLCHAIN_DIGEST,
    flags: [],
    execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
  })
  let k_check_sp1 = @cache.compute_cache_key({
    obligation: "tests:auth",
    method_name: "moon-check",
    specification_digest: sp1,
    closure_digest: cl,
    toolchain_digest: TEST_TOOLCHAIN_DIGEST,
    flags: [],
    execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
  })
  let k_test_sp2 = @cache.compute_cache_key({
    obligation: "tests:auth",
    method_name: "moon-test",
    specification_digest: sp2,
    closure_digest: cl,
    toolchain_digest: TEST_TOOLCHAIN_DIGEST,
    flags: [],
    execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
  })
  let k_overlay = @cache.compute_cache_key({
    obligation: "tests:auth",
    method_name: "moon-test",
    specification_digest: sp1,
    closure_digest: cl,
    toolchain_digest: TEST_TOOLCHAIN_DIGEST,
    flags: [],
    execution_policy: "bwrap-unshare-net:overlay-src:solvers=none:C:UTC",
  })
  let uniq : Map[String, Bool] = Map([])
  uniq[k_test_sp1] = true
  uniq[k_check_sp1] = true
  uniq[k_test_sp2] = true
  uniq[k_overlay] = true
  if uniq.length() != 4 {
    return Err("expected 4 distinct cache keys, got " + uniq.length().to_string())
  }
  let rec = mk_test_record(
    "tests:auth",
    @ev.Passed,
    candidate="cand:1",
    closure=cl,
    method_name="moon-test",
    spec_digest=sp1,
  )
  let r_bad_method = rec.scope_for_cache_reuse(
    "cand:2",
    ["def:packages/auth/fn/verify"],
    cache_key=k_check_sp1,
    expected_method="moon-check",
    expected_obligation="tests:auth",
    expected_spec_digest=sp1,
    expected_closure_digest=cl,
    expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
  )
  if !(r_bad_method is Err(_)) {
    return Err("rebinding moon-test as moon-check MUST fail")
  }
  let r_bad_spec = rec.scope_for_cache_reuse(
    "cand:2",
    ["def:packages/auth/fn/verify"],
    cache_key=k_test_sp2,
    expected_method="moon-test",
    expected_obligation="tests:auth",
    expected_spec_digest=sp2,
    expected_closure_digest=cl,
    expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
  )
  if !(r_bad_spec is Err(_)) {
    return Err("rebinding under different spec_digest MUST fail")
  }
  Ok(())
}

///|
fn suite_07_p0_08_load_trust_config_rejects_weak_and_missing() -> Result[Unit, String] {
  let empty_env : Map[String, String] = Map([])
  if !(load_supervisor_trust_config(env_override=Some(empty_env)) is Err(_)) {
    return Err("empty env should raise TrustConfigurationError")
  }
  let weak_env : Map[String, String] = Map([
    ("SELUNE_BUILDER_ID", "https://b"),
    ("SELUNE_ATTESTATION_KEY_HEX", "deadbeef"),
    ("SELUNE_TRUSTED_WRITERS_JSON", "{\"w1\":\"" + repeat_char('a', 64) + "\"}"),
  ])
  if !(load_supervisor_trust_config(env_override=Some(weak_env)) is Err(_)) {
    return Err("weak key should raise TrustConfigurationError")
  }
  let good_env : Map[String, String] = Map([
    ("SELUNE_BUILDER_ID", "https://selune.internal/b1"),
    ("SELUNE_ATTESTATION_KEY_HEX", repeat_char('1', 64)),
    ("SELUNE_TRUSTED_WRITERS_JSON", "{\"w1\":\"" + repeat_char('2', 64) + "\"}"),
  ])
  let cfg = match load_supervisor_trust_config(env_override=Some(good_env)) {
    Ok(c) => c
    Err(e) => return Err("valid env failed: " + e.message())
  }
  if cfg.builder_id != "https://selune.internal/b1" {
    return Err("builder_id mismatch")
  }
  let w1 = match cfg.writer_secret_for("w1") {
    Ok(b) => b
    Err(e) => return Err(e.message())
  }
  if bytes_to_hex(w1) != repeat_char('2', 64) {
    return Err("w1 secret mismatch")
  }
  match cfg.writer_secret_for("w2") {
    Err(UntrustedWriterError(_)) => Ok(())
    _ => Err("unprovisioned w2 must fail with UntrustedWriterError")
  }
}

///|
fn suite_08_live_ledgerflow_check_test_prove_and_cache() -> Result[Unit, String] {
  let ledgerflow = match find_ledgerflow_dir() {
    Some(d) => d
    None => return Err("beta-app/ledgerflow not found")
  }
  let att_key = host_random_bytes(32)
  let w_key = host_random_bytes(32)
  let cl = "cl:sha256:" + repeat_char('1', 64)
  let spec = "spec:sha256:" + repeat_char('2', 64)
  let defs = ["def:packages/auth/fn/verify", "def:packages/ledger/fn/post"]

  // 1. Live moon check inside strict RO bwrap
  let out_chk = match
    validate_obligation(
      method_kind=@val.MoonCheck,
      candidate="cand:ledgerflow-baseline",
      candidate_dir=ledgerflow,
      closure_digest=cl,
      definitions=defs,
      obligation="check:ledgerflow",
      specification_digest=spec,
      toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      timeout_s=30,
      overlay_candidate=false,
      signing_key=Some(att_key),
    ) {
    Ok(o) => o
    Err(e) => return Err("moon-check failed: " + e)
  }
  if out_chk.record.result() != @ev.Passed {
    return Err(
      "moon-check expected Passed, got " +
      out_chk.record.result().as_str() +
      " stderr=" +
      out_chk.sandbox.stderr,
    )
  }
  match validate_evidence_record_strict(out_chk.record) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match out_chk.attestation {
    Some(att) =>
      match verify_intoto_slsa_envelope(att, att_key) {
        Ok(v) if v.evidence_id() == out_chk.record.evidence_id() => ()
        _ => return Err("moon-check DSSE verify failed")
      }
    None => return Err("moon-check missing attestation")
  }
  if sarif_exec_successful(out_chk.sarif_json) != Ok(true) {
    return Err("moon-check SARIF executionSuccessful != true")
  }

  // 2. Live moon test inside strict RO bwrap
  let out_tst = match
    validate_obligation(
      method_kind=@val.MoonTest,
      candidate="cand:ledgerflow-baseline",
      candidate_dir=ledgerflow,
      closure_digest=cl,
      definitions=defs,
      obligation="tests:ledgerflow",
      specification_digest=spec,
      toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      timeout_s=30,
      overlay_candidate=false,
      signing_key=Some(att_key),
    ) {
    Ok(o) => o
    Err(e) => return Err("moon-test failed: " + e)
  }
  if out_tst.record.result() != @ev.Passed ||
    !out_tst.sandbox.stdout.contains("failed: 0") {
    return Err(
      "moon-test expected Passed + failed: 0; got " +
      out_tst.record.result().as_str() +
      " stdout=" +
      out_tst.sandbox.stdout,
    )
  }
  match out_tst.attestation {
    Some(att) =>
      match verify_intoto_slsa_envelope(att, att_key) {
        Ok(v) if v.evidence_id() == out_tst.record.evidence_id() => ()
        _ => return Err("moon-test DSSE verify failed")
      }
    None => return Err("moon-test missing attestation")
  }

  // 3. Live moon prove WITHOUT solvers -> MUST report Unsupported
  let out_ns = match
    validate_obligation(
      method_kind=@val.MoonProve,
      candidate="cand:ledgerflow-nosolver",
      candidate_dir=ledgerflow,
      closure_digest=cl,
      definitions=defs,
      obligation="prove:ledgerflow",
      specification_digest=spec,
      toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      flags=["packages/ledger/kernel"],
      timeout_s=30,
      solver_bins=[],
      overlay_candidate=false,
      signing_key=Some(att_key),
    ) {
    Ok(o) => o
    Err(e) => return Err("moon-prove nosolver error: " + e)
  }
  if out_ns.record.result() != @ev.Unsupported ||
    !out_ns.record.assumptions().contains("prover_or_why3_unavailable") ||
    sarif_exec_successful(out_ns.sarif_json) != Ok(false) {
    return Err(
      "moon-prove without solvers expected Unsupported; got " +
      out_ns.record.result().as_str(),
    )
  }

  // 4. P1-08: Live moon prove WITH RO-mounted solvers on ledgerflow kernel -> Proved!
  let solvers = find_host_solvers()
  if solvers.length() > 0 && host_is_dir(ledgerflow + "/packages/ledger/kernel") {
    let out_prv = match
      validate_obligation(
        method_kind=@val.MoonProve,
        candidate="cand:ledgerflow-proved",
        candidate_dir=ledgerflow,
        closure_digest=cl,
        definitions=["def:packages/ledger/kernel/fn/check_balanced"],
        obligation="prove:ledger_kernel",
        specification_digest=spec,
        toolchain_digest=TEST_TOOLCHAIN_DIGEST,
        flags=["packages/ledger/kernel"],
        timeout_s=45,
        solver_bins=solvers,
        required_proved_packages=["hoskinson/ledgerflow/packages/ledger/kernel"],
        overlay_candidate=false,
        signing_key=Some(att_key),
      ) {
      Ok(o) => o
      Err(e) => return Err("moon-prove with solvers error: " + e)
    }
    if out_prv.record.result() != @ev.Proved {
      return Err(
        "moon-prove expected Proved, got " +
        out_prv.record.result().as_str() +
        " stdout=" +
        out_prv.sandbox.stdout +
        " stderr=" +
        out_prv.sandbox.stderr,
      )
    }
    let mut has_total = false
    let mut has_pkg = false
    for a in out_prv.record.assumptions() {
      if a.has_prefix("proved_goals_total:") {
        has_total = true
      }
      if a.has_prefix(
          "proved_obligation:hoskinson/ledgerflow/packages/ledger/kernel:",
        ) {
        has_pkg = true
      }
    }
    if !has_total || !has_pkg {
      return Err("moon-prove missing proved_goals_total or proved_obligation assumptions")
    }
    match out_prv.attestation {
      Some(att) =>
        match verify_intoto_slsa_envelope(att, att_key) {
          Ok(v) if v.evidence_id() == out_prv.record.evidence_id() => ()
          _ => return Err("moon-prove DSSE verify failed")
        }
      None => return Err("moon-prove missing attestation")
    }
    if sarif_exec_successful(out_prv.sarif_json) != Ok(true) {
      return Err("moon-prove SARIF executionSuccessful != true")
    }

    // Requesting nonexistent required proved package MUST fail closed!
    let out_miss = match
      validate_obligation(
        method_kind=@val.MoonProve,
        candidate="cand:ledgerflow-missing-req",
        candidate_dir=ledgerflow,
        closure_digest=cl,
        definitions=["def:packages/ledger/kernel/fn/check_balanced"],
        obligation="prove:ledger_kernel",
        specification_digest=spec,
        toolchain_digest=TEST_TOOLCHAIN_DIGEST,
        flags=["packages/ledger/kernel"],
        timeout_s=45,
        solver_bins=solvers,
        required_proved_packages=["hoskinson/ledgerflow/packages/nonexistent"],
        overlay_candidate=false,
        signing_key=Some(att_key),
      ) {
      Ok(o) => o
      Err(e) => return Err("moon-prove missing-req error: " + e)
    }
    if out_miss.record.result() != @ev.Failed {
      return Err(
        "missing required proved package should fail closed, got " +
        out_miss.record.result().as_str(),
      )
    }
  }

  // 5. Live 100% sampled SQLite cache verification against real bwrap moon-test -> ZERO drift!
  let td = match host_mkdtemp("m3-live-cache-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }
  let cache = match
    PersistentEvidenceCache::open(
      td + "/live.db",
      trusted_writers=Map([("bwrap-worker-1", w_key)]),
      sample_rate_bps=10000,
      seed=99L,
      attestation_verify_key=Some(att_key),
    ) {
    Ok(c) => c
    Err(e) => {
      host_rm_rf(td)
      return Err(e.message())
    }
  }
  let ck = @cache.compute_cache_key({
    obligation: "tests:ledgerflow",
    method_name: "moon-test",
    specification_digest: spec,
    closure_digest: cl,
    toolchain_digest: TEST_TOOLCHAIN_DIGEST,
    flags: [],
    execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
  })
  let wsig = @cache.sign_cache_write(
    "bwrap-worker-1",
    w_key,
    ck,
    out_tst.record.evidence_id(),
  )
  let st_res = cache.store(
    "bwrap-worker-1",
    wsig,
    ck,
    out_tst.record,
    attestation=out_tst.attestation,
  )
  let check_live : Result[Unit, String] = match st_res {
    Err(e) => Err("live cache store failed: " + e.message())
    Ok(st_out) =>
      if st_out != "cached" {
        Err("expected cached, got " + st_out)
      } else {
        let rerun = fn() -> Result[@ev.EvidenceRecord, String] {
          match
            validate_obligation(
              method_kind=@val.MoonTest,
              candidate="cand:ledgerflow-rerun",
              candidate_dir=ledgerflow,
              closure_digest=cl,
              definitions=defs,
              obligation="tests:ledgerflow",
              specification_digest=spec,
              toolchain_digest=TEST_TOOLCHAIN_DIGEST,
              timeout_s=30,
              overlay_candidate=false,
            ) {
            Ok(o) => Ok(o.record)
            Err(e) => Err(e)
          }
        }
        match
          cache.lookup(
            ck,
            "tests:ledgerflow",
            rerun,
            expected_method="moon-test",
            expected_spec_digest=spec,
            expected_closure_digest=cl,
            expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
          ) {
          Err(e) => Err("live sampled lookup failed: " + e.message())
          Ok((outcome, hit_opt)) =>
            match hit_opt {
              Some(hit) if outcome == "sampled_hit_verified" &&
                hit.result() == @ev.Passed &&
                cache.sampled_reruns == 1 &&
                cache.drift_events == 0 => Ok(())
              _ =>
                Err(
                  "live sampled cache mismatch: outcome=" +
                  outcome +
                  " sampled=" +
                  cache.sampled_reruns.to_string(),
                )
            }
        }
      }
  }
  cache.close()
  host_rm_rf(td)
  check_live
}

///|
fn suite_09_p1_08_zero_goal_broken_and_timeout() -> Result[Unit, String] {
  let att_key = host_random_bytes(32)
  let cl = "cl:sha256:" + repeat_char('3', 64)
  let spec = "spec:sha256:" + repeat_char('4', 64)
  let defs = ["def:broken/pkg/fn_bad"]
  let solvers = find_host_solvers()
  let td = match host_mkdtemp("m3-broken-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }
  let proj = td + "/badproj"
  ignore(host_mkdir_p(proj))
  ignore(
    write_text_file(
      proj + "/moon.mod",
      "name = \"hoskinson/badproj\"\nversion = \"0.1.0\"\n",
    ),
  )
  ignore(write_text_file(proj + "/moon.pkg", "proof_enabled = true\n"))

  // A. Zero-goal proof package exits 0 with 0 goals proved -> MUST NOT be Proved (Unsupported!)
  if solvers.length() > 0 {
    ignore(
      write_text_file(
        proj + "/lib.mbt",
        "///|\npub fn plain(x : Int) -> Int {\n  x + 1\n}\n",
      ),
    )
    let out_z = match
      validate_obligation(
        method_kind=@val.MoonProve,
        candidate="cand:zero-goals",
        candidate_dir=proj,
        closure_digest=cl,
        definitions=defs,
        obligation="prove:zero_goals",
        specification_digest=spec,
        toolchain_digest=TEST_TOOLCHAIN_DIGEST,
        timeout_s=20,
        solver_bins=solvers,
        overlay_candidate=false,
        signing_key=Some(att_key),
      ) {
      Ok(o) => o
      Err(e) => {
        host_rm_rf(td)
        return Err(e)
      }
    }
    if out_z.sandbox.exit_code != Some(0) ||
      out_z.record.result() != @ev.Unsupported ||
      !out_z.record.assumptions().contains("prover_zero_goals_proved") ||
      sarif_exec_successful(out_z.sarif_json) != Ok(false) {
      host_rm_rf(td)
      return Err(
        "zero-goal proof expected exit=0 + Unsupported + prover_zero_goals_proved; got exit=" +
        opt_int_str(out_z.sandbox.exit_code) +
        " result=" +
        out_z.record.result().as_str(),
      )
    }

    // B. Unprovable proof goal -> MUST NOT return Proved!
    ignore(
      write_text_file(
        proj + "/lib.mbt",
        "///|\npub fn wrong(x : Int) -> Int where {\n  proof_ensure: result => result == x + 2,\n} {\n  x + 1\n}\n",
      ),
    )
    let out_w = match
      validate_obligation(
        method_kind=@val.MoonProve,
        candidate="cand:wrong-proof",
        candidate_dir=proj,
        closure_digest=cl,
        definitions=defs,
        obligation="prove:wrong",
        specification_digest=spec,
        toolchain_digest=TEST_TOOLCHAIN_DIGEST,
        timeout_s=20,
        solver_bins=solvers,
        overlay_candidate=false,
        signing_key=Some(att_key),
      ) {
      Ok(o) => o
      Err(e) => {
        host_rm_rf(td)
        return Err(e)
      }
    }
    let w_ok = match out_w.record.result() {
      @ev.Timeout | @ev.Failed | @ev.Counterexample | @ev.Disproved => true
      _ => false
    }
    if !w_ok {
      host_rm_rf(td)
      return Err(
        "unprovable proof returned unexpected status: " +
        out_w.record.result().as_str(),
      )
    }
  }

  // C. Type error -> Failed + real SARIF diagnostic with ruleId starting with "E"
  ignore(write_text_file(proj + "/moon.pkg", "\n"))
  ignore(
    write_text_file(
      proj + "/lib.mbt",
      "///|\npub fn bad(x : Int) -> String {\n  x + 1\n}\n",
    ),
  )
  let out_err = match
    validate_obligation(
      method_kind=@val.MoonCheck,
      candidate="cand:broken-type",
      candidate_dir=proj,
      closure_digest=cl,
      definitions=defs,
      obligation="check:badproj",
      specification_digest=spec,
      toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      timeout_s=20,
      overlay_candidate=false,
      signing_key=Some(att_key),
    ) {
    Ok(o) => o
    Err(e) => {
      host_rm_rf(td)
      return Err(e)
    }
  }
  let rule0 = sarif_first_rule_id(out_err.sarif_json).unwrap_or("")
  if out_err.record.result() != @ev.Failed ||
    sarif_exec_successful(out_err.sarif_json) != Ok(false) ||
    !rule0.has_prefix("E") {
    host_rm_rf(td)
    return Err(
      "broken type check mismatch: result=" +
      out_err.record.result().as_str() +
      " rule0=" +
      rule0,
    )
  }

  // D. Infinite loop test -> MUST record Timeout, NEVER Passed!
  ignore(
    write_text_file(
      proj + "/lib.mbt",
      "///|\ntest \"hang forever\" {\n  let mut i = 0\n  for ;; {\n    i = i + 1\n  }\n  ignore(i)\n}\n",
    ),
  )
  let out_to = match
    validate_obligation(
      method_kind=@val.MoonTest,
      candidate="cand:hang-test",
      candidate_dir=proj,
      closure_digest=cl,
      definitions=defs,
      obligation="tests:hang",
      specification_digest=spec,
      toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      timeout_s=2,
      overlay_candidate=false,
      signing_key=Some(att_key),
    ) {
    Ok(o) => o
    Err(e) => {
      host_rm_rf(td)
      return Err(e)
    }
  }
  host_rm_rf(td)
  if out_to.record.result() != @ev.Timeout ||
    sarif_exec_successful(out_to.sarif_json) != Ok(false) {
    return Err(
      "infinite loop test expected Timeout, got " +
      out_to.record.result().as_str(),
    )
  }
  Ok(())
}

///|
fn suite_10_no_upgrade_invariant() -> Result[Unit, String] {
  let forbidden_pairs : Array[(@ev.EvidenceStatus, @ev.EvidenceStatus)] = [
    (@ev.Timeout, @ev.Passed),
    (@ev.Timeout, @ev.Proved),
    (@ev.Passed, @ev.Proved),
    (@ev.Failed, @ev.Passed),
    (@ev.Disproved, @ev.Passed),
    (@ev.Counterexample, @ev.Passed),
    (@ev.Unknown, @ev.Passed),
    (@ev.Unsupported, @ev.Passed),
    (@ev.Cancelled, @ev.Passed),
    (@ev.ToolError, @ev.Passed),
    (@ev.Disproved, @ev.Failed),
    (@ev.Counterexample, @ev.Unknown),
  ]
  for pair in forbidden_pairs {
    match @ev.verify_no_upgrade(pair.0, pair.1) {
      Ok(_) =>
        return Err(
          "should reject upgrade " +
          pair.0.as_str() +
          "->" +
          pair.1.as_str(),
        )
      Err(_) => ()
    }
  }
  for s in @ev.all_statuses() {
    match @ev.verify_no_upgrade(s, s) {
      Err(_) => return Err("self-transition should succeed for " + s.as_str())
      Ok(_) => ()
    }
  }
  Ok(())
}

///|
fn suite_11_subject_binding() -> Result[Unit, String] {
  let cl_a = "cl:sha256:" + repeat_char('a', 64)
  let cl_b = "cl:sha256:" + repeat_char('b', 64)
  let rec = mk_test_record(
    "tests:auth",
    @ev.Passed,
    candidate="cand:A",
    closure=cl_a,
  )
  match validate_evidence_record_strict(rec) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match @ev.verify_subject_binding(rec, "cand:A", cl_a) {
    Err(_) => return Err("exact subject binding failed")
    Ok(_) => ()
  }
  if !(@ev.verify_subject_binding(rec, "cand:B", cl_a) is Err(_)) {
    return Err("wrong candidate should fail subject binding")
  }
  if !(@ev.verify_subject_binding(rec, "cand:A", cl_b) is Err(_)) {
    return Err("wrong closure should fail subject binding")
  }
  Ok(())
}

///|
fn suite_12_dsse_and_sarif_roundtrip() -> Result[Unit, String] {
  let rec = mk_test_record("tests:auth", @ev.Failed)
  match validate_evidence_record_strict(rec) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let key = host_random_bytes(32)
  let env = @ev.sign_intoto_slsa(
    rec,
    key,
    "hmac-sha256:supervisor:test",
    ["--frozen"],
  )
  match verify_intoto_slsa_envelope(env, key) {
    Ok(v) if v.evidence_id() == rec.evidence_id() => ()
    Ok(_) => return Err("DSSE verified wrong evidence_id")
    Err(e) => return Err("DSSE verify failed: " + e)
  }
  let bad_key = host_random_bytes(32)
  if !(verify_intoto_slsa_envelope(env, bad_key) is Err(_)) {
    return Err("DSSE verify with wrong key MUST fail")
  }
  let sarif = @ev.export_sarif_v2_1_0(rec, [
    @ev.Diagnostic::new(
      rule_id="E4001",
      level=@ev.Error,
      message="type mismatch",
      file_uri="src/auth.mbt",
      start_line=12,
      start_column=5,
      end_line=Some(12),
      end_column=Some(18),
    ),
  ])
  let s_obj = match parse_json_obj(sarif) {
    Ok(m) => m
    Err(e) => return Err(e)
  }
  match s_obj.get("version") {
    Some(String("2.1.0")) => ()
    _ => return Err("SARIF version != 2.1.0")
  }
  if sarif_exec_successful(sarif) != Ok(false) {
    return Err("SARIF executionSuccessful should be false")
  }
  if sarif_first_rule_id(sarif) != Ok("E4001") {
    return Err("SARIF ruleId should be E4001")
  }
  Ok(())
}

///|
fn suite_13_cache_untrusted_nonservable_quarantine_tamper() -> Result[Unit, String] {
  let cl_a = "cl:sha256:" + repeat_char('a', 64)
  let sp_b = "spec:sha256:" + repeat_char('b', 64)
  let w_key = host_random_bytes(32)
  let td = match host_mkdtemp("m3-cache-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }

  // P0-08: Reject empty or weak trusted_writers
  let empty_w : Map[String, Bytes] = Map([])
  if !(PersistentEvidenceCache::open(td + "/empty.db", trusted_writers=empty_w)
    is Err(TrustConfigFailure(_))) {
    host_rm_rf(td)
    return Err("empty trusted_writers must fail")
  }
  let weak_w : Map[String, Bytes] = Map([("w", @utf8.encode("short"))])
  if !(PersistentEvidenceCache::open(td + "/weak.db", trusted_writers=weak_w)
    is Err(TrustConfigFailure(_))) {
    host_rm_rf(td)
    return Err("weak writer secret must fail")
  }

  let db_path = td + "/cache.db"
  let cache = match
    PersistentEvidenceCache::open(
      db_path,
      trusted_writers=Map([("worker-trusted", w_key)]),
      sample_rate_bps=100,
      seed=42L,
    ) {
    Ok(c) => c
    Err(e) => {
      host_rm_rf(td)
      return Err(e.message())
    }
  }

  let res : Result[Unit, String] = (fn() {
    let rec_pass = mk_test_record("tests:auth", @ev.Passed)
    let key = @cache.compute_cache_key({
      obligation: "tests:auth",
      method_name: "moon-test",
      specification_digest: sp_b,
      closure_digest: cl_a,
      toolchain_digest: TEST_TOOLCHAIN_DIGEST,
      flags: [],
      execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
    })
    match cache.store("rogue-agent", "deadbeef", key, rec_pass) {
      Err(UntrustedWriter(_)) => ()
      _ => return Err("rogue-agent store must fail with UntrustedWriter")
    }
    match cache.store("worker-trusted", "forged-sig", key, rec_pass) {
      Err(UntrustedWriter(_)) => ()
      _ => return Err("forged-sig store must fail with UntrustedWriter")
    }

    let bad_statuses : Array[@ev.EvidenceStatus] = [
      @ev.Timeout, @ev.ToolError, @ev.Cancelled, @ev.Unknown, @ev.Unsupported,
    ]
    for bs in bad_statuses {
      let ob = "tests:" + bs.as_str()
      let k = @cache.compute_cache_key({
        obligation: ob,
        method_name: "moon-test",
        specification_digest: sp_b,
        closure_digest: cl_a,
        toolchain_digest: TEST_TOOLCHAIN_DIGEST,
        flags: [],
        execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
      })
      let rec = mk_test_record(ob, bs)
      let wsig = @cache.sign_cache_write(
        "worker-trusted",
        w_key,
        k,
        rec.evidence_id(),
      )
      match cache.store("worker-trusted", wsig, k, rec) {
        Ok("audit_only_non_servable") => ()
        Ok(s) => return Err("non-servable store unexpected: " + s)
        Err(e) => return Err("non-servable store error: " + e.message())
      }
      match
        cache.lookup(
          k,
          ob,
          fn() { Ok(rec) },
          expected_method="moon-test",
          expected_spec_digest=sp_b,
          expected_closure_digest=cl_a,
          expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
        ) {
        Ok(("miss", None)) => ()
        _ => return Err("non-servable lookup must miss")
      }
    }

    cache.quarantine_obligation("tests:flaky", "intermittent clock dependency")
    if !cache.is_quarantined("tests:flaky") {
      return Err("is_quarantined should be true")
    }
    let kf = @cache.compute_cache_key({
      obligation: "tests:flaky",
      method_name: "moon-test",
      specification_digest: sp_b,
      closure_digest: cl_a,
      toolchain_digest: TEST_TOOLCHAIN_DIGEST,
      flags: [],
      execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
    })
    let rec_flaky = mk_test_record("tests:flaky", @ev.Passed)
    let wsig_f = @cache.sign_cache_write(
      "worker-trusted",
      w_key,
      kf,
      rec_flaky.evidence_id(),
    )
    match cache.store("worker-trusted", wsig_f, kf, rec_flaky) {
      Ok("audit_only_quarantined") => ()
      _ => return Err("quarantined store must be audit_only_quarantined")
    }
    match
      cache.lookup(
        kf,
        "tests:flaky",
        fn() { Ok(rec_flaky) },
        expected_method="moon-test",
        expected_spec_digest=sp_b,
        expected_closure_digest=cl_a,
        expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      ) {
      Ok(("bypassed_quarantined", None)) => ()
      _ => return Err("quarantined lookup must return bypassed_quarantined")
    }

    // Tampering stored SQLite writer_sig MUST evict on read!
    let wsig_ok = @cache.sign_cache_write(
      "worker-trusted",
      w_key,
      key,
      rec_pass.evidence_id(),
    )
    match cache.store("worker-trusted", wsig_ok, key, rec_pass) {
      Ok("cached") => ()
      _ => return Err("expected cached before tamper")
    }
    let key_b = @utf8.encode(key)
    let bad_sig_b = @utf8.encode("0000")
    ignore(
      ffi_sqlite_tamper_writer_sig(
        cache.db_handle,
        key_b,
        key_b.length(),
        bad_sig_b,
        bad_sig_b.length(),
      ),
    )
    match
      cache.lookup(
        key,
        "tests:auth",
        fn() { Ok(rec_pass) },
        expected_method="moon-test",
        expected_spec_digest=sp_b,
        expected_closure_digest=cl_a,
        expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      ) {
      Ok(("miss", None)) => ()
      _ => return Err("tampered writer_sig must evict and return miss")
    }

    // Supersede rollback persistence
    cache.supersede(rec_pass.evidence_id(), "rev:1234567", "rollback")
    if !cache.is_superseded(rec_pass.evidence_id()) {
      return Err("supersede record not persisted")
    }
    Ok(())
  })()

  cache.close()
  host_rm_rf(td)
  res
}

///|
fn suite_14_cache_sampling_1pct_100pct_and_drift_fail_closed() -> Result[Unit, String] {
  let cl_a = "cl:sha256:" + repeat_char('a', 64)
  let sp_b = "spec:sha256:" + repeat_char('b', 64)
  let w_key = host_random_bytes(32)
  let td = match host_mkdtemp("m3-sample-") {
    Some(d) => d
    None => return Err("mkdtemp failed")
  }

  // Reject sample_rate_bps < 100
  if !(PersistentEvidenceCache::open(
      td + "/bad.db",
      trusted_writers=Map([("worker-trusted", w_key)]),
      sample_rate_bps=50,
    )
    is Err(InvalidConfig(_))) {
    host_rm_rf(td)
    return Err("sample_rate_bps=50 must be rejected")
  }

  // 1% sampling over 2000 lookups
  let c1 = match
    PersistentEvidenceCache::open(
      td + "/c1.db",
      trusted_writers=Map([("worker-trusted", w_key)]),
      sample_rate_bps=100,
      seed=20261128L,
    ) {
    Ok(c) => c
    Err(e) => {
      host_rm_rf(td)
      return Err(e.message())
    }
  }
  let rec = mk_test_record("tests:ledger", @ev.Passed)
  let k = @cache.compute_cache_key({
    obligation: "tests:ledger",
    method_name: "moon-test",
    specification_digest: sp_b,
    closure_digest: cl_a,
    toolchain_digest: TEST_TOOLCHAIN_DIGEST,
    flags: [],
    execution_policy: "bwrap-unshare-net:ro-src:solvers=none:C:UTC",
  })
  let wsig = @cache.sign_cache_write(
    "worker-trusted",
    w_key,
    k,
    rec.evidence_id(),
  )
  match c1.store("worker-trusted", wsig, k, rec) {
    Ok("cached") => ()
    _ => {
      c1.close()
      host_rm_rf(td)
      return Err("c1 store failed")
    }
  }
  for _i = 0; _i < 2000; _i = _i + 1 {
    match
      c1.lookup(
        k,
        "tests:ledger",
        fn() { Ok(rec) },
        expected_method="moon-test",
        expected_spec_digest=sp_b,
        expected_closure_digest=cl_a,
        expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      ) {
      Ok((out, Some(got))) if (out == "hit" || out == "sampled_hit_verified") &&
        got.result() == @ev.Passed => ()
      _ => {
        c1.close()
        host_rm_rf(td)
        return Err("1% sampling lookup failed")
      }
    }
  }
  let c1_ok = c1.sampled_reruns >= 10 && c1.drift_events == 0
  let c1_sr = c1.sampled_reruns
  c1.close()
  if !c1_ok {
    host_rm_rf(td)
    return Err("1% sampling expected >= 10 reruns, got " + c1_sr.to_string())
  }

  // 100% sampling + fail-closed CacheDriftError + eviction
  let c100 = match
    PersistentEvidenceCache::open(
      td + "/c100.db",
      trusted_writers=Map([("worker-trusted", w_key)]),
      sample_rate_bps=10000,
      seed=1L,
    ) {
    Ok(c) => c
    Err(e) => {
      host_rm_rf(td)
      return Err(e.message())
    }
  }
  ignore(c100.store("worker-trusted", wsig, k, rec))
  for _i = 0; _i < 25; _i = _i + 1 {
    match
      c100.lookup(
        k,
        "tests:ledger",
        fn() { Ok(rec) },
        expected_method="moon-test",
        expected_spec_digest=sp_b,
        expected_closure_digest=cl_a,
        expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
      ) {
      Ok(("sampled_hit_verified", Some(got))) if got.result() == @ev.Passed => ()
      _ => {
        c100.close()
        host_rm_rf(td)
        return Err("100% sampling lookup failed")
      }
    }
  }
  if c100.sampled_reruns != 25 || c100.drift_events != 0 {
    c100.close()
    host_rm_rf(td)
    return Err("100% sampling counter mismatch")
  }

  let drifted = mk_test_record("tests:ledger", @ev.Failed)
  let drift_ok = match
    c100.lookup(
      k,
      "tests:ledger",
      fn() { Ok(drifted) },
      expected_method="moon-test",
      expected_spec_digest=sp_b,
      expected_closure_digest=cl_a,
      expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
    ) {
    Err(
      CacheDriftError(
        cached_status=@ev.Passed,
        fresh_status=@ev.Failed,
        ..
      )
    ) => true
    _ => false
  }
  if !drift_ok || c100.drift_events != 1 {
    c100.close()
    host_rm_rf(td)
    return Err("CacheDriftError did not trigger or drift_events != 1")
  }
  let evicted_ok = match
    c100.lookup(
      k,
      "tests:ledger",
      fn() { Ok(rec) },
      expected_method="moon-test",
      expected_spec_digest=sp_b,
      expected_closure_digest=cl_a,
      expected_toolchain_digest=TEST_TOOLCHAIN_DIGEST,
    ) {
    Ok(("miss", None)) => true
    _ => false
  }
  c100.close()
  host_rm_rf(td)
  check_cond(evicted_ok, "drifted cache entry was not evicted")
}

///|
fn run_test_escape_suite() -> Int {
  let self_exe = host_self_exe()
  if self_exe.length() == 0 {
    host_stderr_line("FATAL: cannot resolve /proc/self/exe")
    return 1
  }
  let suites : Array[(String, () -> Result[Unit, String])] = [
    (
      "test_all_escape_attempts_blocked",
      fn() { suite_01_all_escape_attempts_blocked(self_exe) },
    ),
    (
      "test_p0_03_mounts_output_memory_and_job_cli",
      fn() { suite_02_p0_03_mounts_output_memory_and_job_cli(self_exe) },
    ),
    (
      "test_timeout_enforced_and_kills_process_tree",
      fn() { suite_03_timeout_kills_process_tree() },
    ),
    (
      "test_overlay_mode_never_mutates_host_candidate",
      fn() { suite_04_overlay_never_mutates_host(self_exe) },
    ),
    (
      "test_p0_08_cli_trust_and_cache_provenance",
      fn() { suite_05_p0_08_cli_trust_and_cache_provenance(self_exe) },
    ),
    (
      "test_p0_04_cache_key_and_cross_rebinding",
      fn() { suite_06_p0_04_cache_key_and_cross_rebinding() },
    ),
    (
      "test_p0_08_load_trust_config_rejects_weak_and_missing",
      fn() { suite_07_p0_08_load_trust_config_rejects_weak_and_missing() },
    ),
    (
      "test_live_ledgerflow_check_test_prove_and_cache",
      fn() { suite_08_live_ledgerflow_check_test_prove_and_cache() },
    ),
    (
      "test_p1_08_zero_goal_broken_and_timeout_projects",
      fn() { suite_09_p1_08_zero_goal_broken_and_timeout() },
    ),
    ("test_no_upgrade_invariant", fn() { suite_10_no_upgrade_invariant() }),
    (
      "test_subject_binding_rejects_wrong_candidate_or_closure",
      fn() { suite_11_subject_binding() },
    ),
    (
      "test_dsse_intoto_slsa_and_sarif_roundtrip",
      fn() { suite_12_dsse_and_sarif_roundtrip() },
    ),
    (
      "test_cache_untrusted_nonservable_quarantine_tamper",
      fn() { suite_13_cache_untrusted_nonservable_quarantine_tamper() },
    ),
    (
      "test_cache_sampling_1pct_100pct_and_drift_fail_closed",
      fn() { suite_14_cache_sampling_1pct_100pct_and_drift_fail_closed() },
    ),
  ]

  let mut passed = 0
  let mut failed = 0
  let t_all = ffi_monotonic_ms()
  for pair in suites {
    let t0 = ffi_monotonic_ms()
    match (pair.1)() {
      Ok(_) => {
        let dt = (ffi_monotonic_ms() - t0).to_int()
        host_stdout_line("PASS " + pair.0 + " (" + dt.to_string() + "ms)")
        passed = passed + 1
      }
      Err(msg) => {
        let dt = (ffi_monotonic_ms() - t0).to_int()
        host_stderr_line(
          "FAIL " + pair.0 + " (" + dt.to_string() + "ms): " + msg,
        )
        failed = failed + 1
      }
    }
  }
  let total_ms = (ffi_monotonic_ms() - t_all).to_int()
  host_stdout_line(
    "Summary: " +
    passed.to_string() +
    "/" +
    suites.length().to_string() +
    " passed, " +
    failed.to_string() +
    " failed (" +
    total_ms.to_string() +
    "ms)",
  )
  if failed == 0 {
    0
  } else {
    1
  }
}
