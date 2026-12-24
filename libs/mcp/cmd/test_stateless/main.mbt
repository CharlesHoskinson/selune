///|
/// Stateless MCP 2026-07-28 Security & Multi-Replica Integration Test Suite
/// Pure MoonBit 1.0 RC1 native executable replacing `libs/mcp/test_mcp_stateless.py`.
///
/// Proves:
/// 1. Stdio JSON-RPC round-trip (`server/discover`, `tools/list` 20 sorted tools + wiki + `cacheScope: "global"`, `tools/call` `agentic_lock`).
/// 2. Non-loopback bind (`0.0.0.0`) without auth refused (exit 2) & invalid RBAC role (`superadmin`) refused (exit 2).
/// 3. Two-replica stateless HTTP (`replica-A` with RO `--scratch-dir` fallback + `replica-B`):
///    - Zero sessions (`Mcp-Session-Id` absent), `X-Stateless-Instance`, `Cache-Control: max-age=...`, identical sorted `tools/list`.
///    - Full security boundary: Origin 403/-32020 (allowed 200), Bearer 401, Accept 406, headers 400/-32020, oversized >65536 B -> 413, repo & wiki traversal 403/-32020.
///    - Cross-replica flow: publish (A) -> find (B, traceparent propagated) -> context_build (A & B idempotent) -> inline propose (A RO scratch fallback & B same candidate_id) -> validate (A, hnd:val:) -> tasks/get (B, evidence schema valid) -> tasks/update cancel (A) -> commit rejected `candidate_cancelled` (B, Invariant 5).
///    - Pure MoonBit Draft 2020-12 validation on graph manifest, context pack (`estimated_tokens <= token_budget`), and evidence records.
///    - `agentic_wiki_{index,lint,query}`: fail-open on missing wiki, path traversal 403/-32020, live index + bounded query + read-only lint on confined fixture.
/// 4. P0-13 per-principal RBAC (`ci-reader` `read_only` vs `release-publisher` `publisher` on same repo + `other-repo-publisher` cross-repo isolation + `/healthz` no token leak).
/// 5. P1-09 strict recursive JSON Schema argument validation rejecting 28 malformed requests with HTTP 400 + JSON-RPC -32602.

///|
const TRACEPARENT : String = "00-99887766554433221100aabbccddeeff-1122334455667788-01"

///|
const TEST_TOKEN : String = "selune-test-bearer-token-2026-07-28"

///|
suberror TestFail {
  TestFail(String)
}

///|
struct SuiteCounters {
  mut groups_passed : Int
  mut checks_passed : Int
}

///|
fn check(
  counters : SuiteCounters,
  cond : Bool,
  msg : String,
) -> Unit raise TestFail {
  if !cond {
    raise TestFail(msg)
  }
  counters.checks_passed = counters.checks_passed + 1
}

///|
fn[T] unwrap_res(res : Result[T, String]) -> T raise TestFail {
  match res {
    Ok(v) => v
    Err(e) => raise TestFail(e)
  }
}

///|
fn parse_json_or_fail(raw : String, ctx : String) -> Json raise TestFail {
  @json.parse(raw) catch {
    err => raise TestFail("\{ctx}: invalid JSON (\{err}): \{raw}")
  }
}

///|
fn j_obj(entries : Array[(String, Json)]) -> Json {
  let m : Map[String, Json] = Map([])
  for pair in entries {
    let (k, v) = pair
    m[k] = v
  }
  Json::object(m)
}

///|
fn j_arr(items : Array[Json]) -> Json {
  Json::array(items)
}

///|
fn j_str(s : String) -> Json {
  Json::string(s)
}

///|
fn j_int(n : Int) -> Json {
  Json::number(n.to_double())
}

///|
fn j_num(d : Double) -> Json {
  Json::number(d)
}

///|
fn j_bool(b : Bool) -> Json {
  Json::boolean(b)
}

///|
fn j_null() -> Json {
  Json::null()
}

///|
fn j_get(v : Json, key : String) -> Json? {
  match v {
    Object(m) => m.get(key)
    _ => None
  }
}

///|
fn j_req_obj(v : Json, key : String, ctx : String) -> Json raise TestFail {
  match j_get(v, key) {
    Some(Object(_) as o) => o
    _ => raise TestFail("\{ctx}: expected object at key '\{key}' in \{v.stringify()}")
  }
}

///|
fn j_req_str(v : Json, key : String, ctx : String) -> String raise TestFail {
  match j_get(v, key) {
    Some(String(s)) => s
    _ => raise TestFail("\{ctx}: expected string at key '\{key}' in \{v.stringify()}")
  }
}

///|
fn j_req_bool(v : Json, key : String, ctx : String) -> Bool raise TestFail {
  match j_get(v, key) {
    Some(True) => true
    Some(False) => false
    _ => raise TestFail("\{ctx}: expected bool at key '\{key}' in \{v.stringify()}")
  }
}

///|
fn j_req_int(v : Json, key : String, ctx : String) -> Int raise TestFail {
  match j_get(v, key) {
    Some(Number(d, ..)) => {
      let i = d.to_int()
      if i.to_double() == d {
        i
      } else {
        raise TestFail("\{ctx}: expected integer at key '\{key}', got \{d}")
      }
    }
    _ => raise TestFail("\{ctx}: expected integer at key '\{key}' in \{v.stringify()}")
  }
}

///|
fn j_req_arr(v : Json, key : String, ctx : String) -> Array[Json] raise TestFail {
  match j_get(v, key) {
    Some(Array(a)) => a
    _ => raise TestFail("\{ctx}: expected array at key '\{key}' in \{v.stringify()}")
  }
}

///|
fn j_err_code(v : Json, ctx : String) -> Int raise TestFail {
  let err_obj = j_req_obj(v, "error", ctx)
  j_req_int(err_obj, "code", ctx)
}

///|
fn lex_lt_str(a : String, b : String) -> Bool {
  let n = if a.length() < b.length() { a.length() } else { b.length() }
  for i = 0; i < n; i = i + 1 {
    let ca = a[i].to_int()
    let cb = b[i].to_int()
    if ca != cb {
      return ca < cb
    }
  }
  a.length() < b.length()
}

///|
fn is_sorted_strings(items : Array[String]) -> Bool {
  for i = 1; i < items.length(); i = i + 1 {
    if lex_lt_str(items[i], items[i - 1]) {
      return false
    }
  }
  true
}

///|
fn str_array_contains(items : Array[String], needle : String) -> Bool {
  for item in items {
    if item == needle {
      return true
    }
  }
  false
}

///|
fn path_parent(p : String) -> String? {
  let mut end = p.length()
  while end > 1 && p[end - 1].to_int() == 47 {
    end = end - 1
  }
  let mut last_slash = -1
  for i = 0; i < end; i = i + 1 {
    if p[i].to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash < 0 {
    None
  } else if last_slash == 0 {
    if end == 1 {
      None
    } else {
      Some("/")
    }
  } else {
    let buf = StringBuilder()
    for i = 0; i < last_slash; i = i + 1 {
      buf.write_char(p[i].to_int().unsafe_to_char())
    }
    Some(buf.to_string())
  }
}

///|
fn is_platform_root(dir : String) -> Bool {
  path_exists(dir + "/libs/mcp/moon.mod") &&
  path_exists(dir + "/beta-app/ledgerflow")
}

///|
fn walk_up_for_platform_root(start : String) -> String? {
  let mut cur = start
  for _i = 0; _i < 16; _i = _i + 1 {
    if is_platform_root(cur) {
      return Some(cur)
    }
    match path_parent(cur) {
      Some(p) =>
        if p == cur {
          return None
        } else {
          cur = p
        }
      None => return None
    }
  }
  None
}

///|
fn locate_platform_root() -> String raise TestFail {
  match @env.get_env_vars().get("SELUNE_PLATFORM_ROOT") {
    Some(r) =>
      if is_platform_root(r) {
        return unwrap_res(realpath_of(r))
      }
    None => ()
  }
  match self_exe_path() {
    Some(exe) =>
      match walk_up_for_platform_root(exe) {
        Some(r) => return unwrap_res(realpath_of(r))
        None => ()
      }
    None => ()
  }
  let args = @env.args()
  if args.length() > 0 {
    match realpath_of(args[0]) {
      Ok(rp) =>
        match walk_up_for_platform_root(rp) {
          Some(r) => return unwrap_res(realpath_of(r))
          None => ()
        }
      Err(_) => ()
    }
  }
  let cwd = unwrap_res(getcwd_path())
  match walk_up_for_platform_root(cwd) {
    Some(r) => return unwrap_res(realpath_of(r))
    None => ()
  }
  raise TestFail(
    "Unable to locate platform root containing libs/mcp/moon.mod and beta-app/ledgerflow",
  )
}

///|
fn locate_mcp_server_bin(platform_root : String) -> String raise TestFail {
  match @env.get_env_vars().get("MCP_SERVER_BIN") {
    Some(p) => if path_exists(p) { return unwrap_res(realpath_of(p)) }
    None => ()
  }
  let candidates = [
    platform_root +
    "/libs/mcp/_build/native/release/build/hoskinson/agentic_mcp/cmd/server/server.exe",
    platform_root + "/libs/mcp/_build/native/release/build/cmd/server/server.exe",
    platform_root +
    "/libs/mcp/_build/native/debug/build/hoskinson/agentic_mcp/cmd/server/server.exe",
    platform_root + "/libs/mcp/_build/native/debug/build/cmd/server/server.exe",
  ]
  for cand in candidates {
    if path_exists(cand) {
      return unwrap_res(realpath_of(cand))
    }
  }
  let build_res = unwrap_res(
    exec_stdio(
      ["moon", "build", "--target", "native", "--release", "--deny-warn", "cmd/server"],
      cwd=platform_root + "/libs/mcp",
      timeout_ms=120000L,
    ),
  )
  if build_res.timed_out || build_res.exit_code != 0 {
    raise TestFail(
      "Failed to build native MoonBit MCP server: \{build_res.stderr}",
    )
  }
  for cand in candidates {
    if path_exists(cand) {
      return unwrap_res(realpath_of(cand))
    }
  }
  raise TestFail("Native MoonBit MCP server binary not found after build")
}

///|
fn bound_diag_text(s : String, max_chars : Int) -> String {
  let trimmed = trim_ascii(s)
  if trimmed.length() <= max_chars || max_chars <= 0 {
    return trimmed
  }
  let buf = StringBuilder()
  let start = trimmed.length() - max_chars
  buf.write_string("...[truncated]...")
  for i = start; i < trimmed.length(); i = i + 1 {
    buf.write_char(trimmed[i].to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
fn trim_trailing_slash(p : String) -> String {
  let mut end = p.length()
  while end > 1 && p[end - 1].to_int() == 47 {
    end = end - 1
  }
  if end == p.length() {
    p
  } else {
    let buf = StringBuilder()
    for i = 0; i < end; i = i + 1 {
      buf.write_char(p[i].to_int().unsafe_to_char())
    }
    buf.to_string()
  }
}

///|
fn ensure_helper_binary(
  label : String,
  mod_dir : String,
  candidates : Array[String],
) -> (String, Int64) raise TestFail {
  let t0 = monotonic_ms()
  for cand in candidates {
    if path_exists(cand) {
      return ("cached", monotonic_ms() - t0)
    }
  }
  let build_res = unwrap_res(
    exec_stdio(
      ["moon", "build", "--target", "native", "--release"],
      cwd=mod_dir,
      timeout_ms=180000L,
    ),
  )
  let elapsed = monotonic_ms() - t0
  if build_res.timed_out || build_res.exit_code != 0 {
    let err_tail = bound_diag_text(build_res.stderr, 2048)
    raise TestFail(
      "Failed to pre-build \{label} helper binary in \{mod_dir} (rc=\{build_res.exit_code}, timeout=\{build_res.timed_out}, elapsed=\{elapsed}ms): \{err_tail}",
    )
  }
  for cand in candidates {
    if path_exists(cand) {
      return ("built", elapsed)
    }
  }
  raise TestFail(
    "Helper binary \{label} not found after moon build in \{mod_dir} (elapsed=\{elapsed}ms)",
  )
}

///|
fn ensure_mcp_helper_binaries(platform_root : String) -> Unit raise TestFail {
  let (agentic_state, agentic_ms) = ensure_helper_binary(
    "agentic",
    platform_root + "/libs/cli",
    [
      platform_root +
      "/libs/cli/_build/native/release/build/hoskinson/agentic_cli/cmd/cmd.exe",
      platform_root + "/libs/cli/_build/native/release/build/cmd/cmd.exe",
    ],
  )
  let (wiki_state, wiki_ms) = ensure_helper_binary(
    "wiki-tool",
    platform_root + "/llm-wiki/tools/mbt",
    [
      platform_root + "/llm-wiki/tools/mbt/_build/native/release/build/cmd/cmd.exe",
      platform_root +
      "/llm-wiki/tools/mbt/_build/native/release/build/hoskinson/selune_wiki/cmd/cmd.exe",
    ],
  )
  println(
    "[PHASE] MCP helper binaries ready (agentic=\{agentic_state}:\{agentic_ms}ms, wiki-tool=\{wiki_state}:\{wiki_ms}ms)",
  )
}

///|
fn create_unique_run_dir() -> String raise TestFail {
  let base_dir = match @env.get_env_vars().get("TMPDIR") {
    Some(td) if td.length() > 0 && is_dir_writable(td) => trim_trailing_slash(td)
    _ => if is_dir_writable("/mnt/ai-scratch") { "/mnt/ai-scratch" } else { "/tmp" }
  }
  let tmpl = base_dir + "/mbt-mcp-stateless-XXXXXX"
  let created = unwrap_res(mkdtemp(tmpl))
  unwrap_res(realpath_of(created))
}

///|
fn write_text_file(path : String, content : String) -> Unit raise TestFail {
  @fs.write_string_to_file(path, content) catch {
    _ => raise TestFail("Failed to write '\{path}'")
  }
}

///|
fn read_text_file_lossy(path : String) -> String {
  @fs.read_file_to_string(path) catch {
    _ => ""
  }
}

///|
fn run_git(repo : String, args : Array[String]) -> Unit raise TestFail {
  let argv : Array[String] = ["git", "-C", repo]
  for a in args {
    argv.push(a)
  }
  let res = unwrap_res(
    exec_stdio(argv, env=["GIT_NO_LAZY_FETCH=1"], timeout_ms=30000L),
  )
  if res.timed_out || res.exit_code != 0 {
    raise TestFail(
      "git failed (rc=\{res.exit_code}, timeout=\{res.timed_out}): \{res.stderr}",
    )
  }
}

///|
/// Publish Ledgerflow as a standalone module. Its parent workspace is outside
/// the fixture. Stage the pinned dependency in Moon's frozen package cache so
/// the test inventory covers the application, as it does for external clients.
fn copy_ledgerflow(platform_root : String, dst : String) -> Unit raise TestFail {
  let ignore = [".git", ".agentic", "_build", ".mooncakes", "moon.work"]
  unwrap_res(copytree(platform_root + "/beta-app/ledgerflow", dst, ignore))
  unwrap_res(mkdir_p(dst + "/.mooncakes/moonbitlang"))
  unwrap_res(
    copytree(
      platform_root + "/vendor/moonbitlang_x",
      dst + "/.mooncakes/moonbitlang/x",
      ignore,
    ),
  )
}

///|
fn setup_repo(platform_root : String, run_dir : String) -> String raise TestFail {
  let scratch_repo = run_dir + "/mcp_e2e_ledgerflow"
  if path_exists(scratch_repo) {
    unwrap_res(rmtree(scratch_repo))
  }
  copy_ledgerflow(platform_root, scratch_repo)
  run_git(scratch_repo, ["init", "-b", "master"])
  run_git(scratch_repo, ["add", "."])
  run_git(scratch_repo, [
    "-c", "user.name=Selune Test", "-c",
    "user.email=selune-test@example.invalid", "commit", "-m", "mcp test baseline",
  ])
  unwrap_res(realpath_of(scratch_repo))
}

///|
fn alloc_distinct_ports() -> (Int, Int) raise TestFail {
  let p1 = unwrap_res(free_port())
  for _i = 0; _i < 10; _i = _i + 1 {
    let p2 = unwrap_res(free_port())
    if p2 != p1 {
      return (p1, p2)
    }
  }
  raise TestFail("Unable to allocate two distinct ephemeral ports")
}

///|
fn wait_ready(port : Int, pid : Int, log_path : String) -> Unit raise TestFail {
  for _i = 0; _i < 80; _i = _i + 1 {
    if !is_alive_bg(pid) {
      let log = read_text_file_lossy(log_path)
      raise TestFail(
        "MCP HTTP replica on port \{port} (pid=\{pid}) exited early. Log:\n\{log}",
      )
    }
    match http_request(port, "GET", "/healthz", [], Bytes::from_array([]), timeout_ms=1000L) {
      Ok(resp) =>
        if resp.status == 200 {
          return
        }
      Err(_) => ()
    }
    sleep_ms(100L)
  }
  let log = read_text_file_lossy(log_path)
  raise TestFail(
    "MCP HTTP replica on port \{port} did not become ready. Log:\n\{log}",
  )
}

///|
fn http_rpc(
  port : Int,
  rpc_method : String,
  params? : Json? = None,
  req_id? : Int = 1,
  proto_hdr? : String? = Some(@mcp.MCP_PROTOCOL_VERSION),
  mcp_method_hdr? : String? = Some("__AUTO__"),
  mcp_name_hdr? : String? = Some("__AUTO__"),
  origin_hdr? : String? = None,
  auth_token? : String? = Some(TEST_TOKEN),
  accept_hdr? : String? = Some("application/json"),
  extra_headers? : Array[(String, String)] = [],
  raw_bytes? : Bytes? = None,
) -> (Int, Map[String, String], Json) raise TestFail {
  let body_bytes = match raw_bytes {
    Some(b) => b
    None => {
      let entries : Array[(String, Json)] = [
        ("jsonrpc", j_str("2.0")),
        ("id", j_int(req_id)),
        ("method", j_str(rpc_method)),
      ]
      match params {
        Some(p) => entries.push(("params", p))
        None => ()
      }
      @utf8.encode(j_obj(entries).stringify())
    }
  }
  let headers : Array[(String, String)] = [
    ("Content-Type", "application/json"),
    ("traceparent", TRACEPARENT),
  ]
  match proto_hdr {
    Some(v) => headers.push(("MCP-Protocol-Version", v))
    None => ()
  }
  match mcp_method_hdr {
    Some("__AUTO__") => headers.push(("Mcp-Method", rpc_method))
    Some(v) => headers.push(("Mcp-Method", v))
    None => ()
  }
  match mcp_name_hdr {
    Some("__AUTO__") =>
      if rpc_method == "tools/call" {
        match params {
          Some(p) =>
            match j_get(p, "name") {
              Some(String(tname)) => headers.push(("Mcp-Name", tname))
              _ => ()
            }
          None => ()
        }
      }
    Some(v) => headers.push(("Mcp-Name", v))
    None => ()
  }
  match origin_hdr {
    Some(v) => headers.push(("Origin", v))
    None => ()
  }
  match auth_token {
    Some(tok) => headers.push(("Authorization", "Bearer " + tok))
    None => ()
  }
  match accept_hdr {
    Some(v) => headers.push(("Accept", v))
    None => ()
  }
  for eh in extra_headers {
    headers.push(eh)
  }
  let resp = unwrap_res(
    http_request(port, "POST", "/mcp", headers, body_bytes, timeout_ms=45000L),
  )
  let parsed = parse_json_or_fail(
    resp.raw_body,
    "http_rpc(\{rpc_method} -> HTTP \{resp.status})",
  )
  (resp.status, resp.headers, parsed)
}

///|
fn split_non_empty_lines(s : String) -> Array[String] {
  let out : Array[String] = []
  let n = s.length()
  let mut start = 0
  while start < n {
    let mut end = start
    while end < n && s[end].to_int() != 10 {
      end = end + 1
    }
    let buf = StringBuilder()
    for i = start; i < end; i = i + 1 {
      let c = s[i].to_int()
      if c != 13 {
        buf.write_char(c.unsafe_to_char())
      }
    }
    let line = trim_ascii(buf.to_string())
    if line.length() > 0 {
      out.push(line)
    }
    start = if end < n { end + 1 } else { n }
  }
  out
}

///|
fn test_stdio(
  counters : SuiteCounters,
  mcp_bin : String,
  repo : String,
) -> Unit raise TestFail {
  let req1 = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(1)),
    ("method", j_str("server/discover")),
  ])
  let req2 = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(2)),
    ("method", j_str("tools/list")),
  ])
  let req3 = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(3)),
    ("method", j_str("tools/call")),
    (
      "params",
      j_obj([
        ("name", j_str("agentic_lock")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
  ])
  // Gap L7: Default unconfigured stdio MCP allows read-only tools (`agentic_find`, `agentic_wiki_sim_show`)
  // and DENIES mutating tools (`agentic_propose`, `agentic_commit`) with -32020!
  let req4 = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(4)),
    ("method", j_str("tools/call")),
    (
      "params",
      j_obj([
        ("name", j_str("agentic_find")),
        ("arguments", j_obj([("repo", j_str(repo)), ("name", j_str("normalize"))])),
      ]),
    ),
  ])
  let req5 = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(5)),
    ("method", j_str("tools/call")),
    (
      "params",
      j_obj([
        ("name", j_str("agentic_wiki_sim_show")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
  ])
  let req6 = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(6)),
    ("method", j_str("tools/call")),
    (
      "params",
      j_obj([
        ("name", j_str("agentic_propose")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            (
              "plan",
              j_obj([
                (
                  "operations",
                  j_arr([
                    j_obj([
                      ("op", j_str("Rename")),
                      ("symbol", j_str("packages/auth.normalize_subject")),
                      ("new_name", j_str("should_be_denied")),
                    ]),
                  ]),
                ),
                ("read_set", j_arr([])),
              ]),
            ),
          ]),
        ),
      ]),
    ),
  ])
  let req7 = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(7)),
    ("method", j_str("tools/call")),
    (
      "params",
      j_obj([
        ("name", j_str("agentic_commit")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("candidate", j_str("cand:sha256:0000000000000000")),
          ]),
        ),
      ]),
    ),
  ])
  let req_labels = [
    "1:server/discover",
    "2:tools/list",
    "3:agentic_lock",
    "4:agentic_find",
    "5:agentic_wiki_sim_show",
    "6:agentic_propose(deny)",
    "7:agentic_commit(deny)",
  ]
  let stdin_payload = req1.stringify() +
    "\n" +
    req2.stringify() +
    "\n" +
    req3.stringify() +
    "\n" +
    req4.stringify() +
    "\n" +
    req5.stringify() +
    "\n" +
    req6.stringify() +
    "\n" +
    req7.stringify() +
    "\n"
  let res = unwrap_res(
    exec_stdio(
      [
        mcp_bin, "--transport", "stdio", "--repo", repo, "--allow-repo",
        repo,
      ],
      stdin_text=stdin_payload,
      timeout_ms=60000L,
    ),
  )
  let raw_lines = split_non_empty_lines(res.stdout)
  let progress_buf = StringBuilder()
  for i = 0; i < req_labels.length(); i = i + 1 {
    if i > 0 {
      progress_buf.write_string(", ")
    }
    progress_buf.write_string(req_labels[i])
    if i < raw_lines.length() {
      let t_str = if i < res.frame_times_ms.length() && res.frame_times_ms[i] >= 0L {
        "\{res.frame_times_ms[i]}ms"
      } else {
        "ok"
      }
      progress_buf.write_string("=" + t_str)
    } else {
      progress_buf.write_string("=PENDING")
    }
  }
  let progress_summary = progress_buf.to_string()
  let last_completed = if raw_lines.length() == 0 {
    "none"
  } else if raw_lines.length() <= req_labels.length() {
    req_labels[raw_lines.length() - 1]
  } else {
    "frame[\{raw_lines.length()}]"
  }
  let stalled_on = if raw_lines.length() < req_labels.length() {
    req_labels[raw_lines.length()]
  } else {
    "transport_shutdown_eof"
  }
  check(
    counters,
    !res.timed_out && res.exit_code == 0,
    "stdio process failed (rc=\{res.exit_code}, timeout=\{res.timed_out}, elapsed=\{res.elapsed_ms}ms, completed=\{raw_lines.length()}/\{req_labels.length()}, last_completed=\{last_completed}, stalled_on=\{stalled_on}, progress=[\{progress_summary}]): stderr=\{bound_diag_text(res.stderr, 2048)} | stdout_tail=\{bound_diag_text(res.stdout, 1024)}",
  )
  check(
    counters,
    raw_lines.length() == 7,
    "Expected 7 stdio JSON-RPC response lines, got \{raw_lines.length()} (elapsed=\{res.elapsed_ms}ms, progress=[\{progress_summary}]): \{bound_diag_text(res.stdout, 1024)}",
  )
  let l0 = parse_json_or_fail(raw_lines[0], "stdio[0]")
  let l1 = parse_json_or_fail(raw_lines[1], "stdio[1]")
  let l2 = parse_json_or_fail(raw_lines[2], "stdio[2]")
  let l3 = parse_json_or_fail(raw_lines[3], "stdio[3]")
  let l4 = parse_json_or_fail(raw_lines[4], "stdio[4]")
  let l5 = parse_json_or_fail(raw_lines[5], "stdio[5]")
  let l6 = parse_json_or_fail(raw_lines[6], "stdio[6]")

  let r0 = j_req_obj(l0, "result", "stdio[0]")
  check(
    counters,
    j_req_str(r0, "protocolVersion", "stdio[0]") == @mcp.MCP_PROTOCOL_VERSION,
    "stdio protocolVersion mismatch",
  )
  check(
    counters,
    j_req_bool(r0, "stateless", "stdio[0]") == true,
    "stdio stateless must be true",
  )

  let r1 = j_req_obj(l1, "result", "stdio[1]")
  let tools = j_req_arr(r1, "tools", "stdio[1]")
  let tool_names : Array[String] = []
  for t in tools {
    tool_names.push(j_req_str(t, "name", "stdio[1].tools[]"))
  }
  check(
    counters,
    tool_names.length() == 21,
    "Expected 21 tools, got \{tool_names.length()}",
  )
  check(
    counters,
    is_sorted_strings(tool_names),
    "SEP-2549 tools/list must be lexicographically sorted",
  )
  for wt in [
    "agentic_wiki_index", "agentic_wiki_lint", "agentic_wiki_query",
    "agentic_wiki_sim_show",
  ] {
    check(
      counters,
      str_array_contains(tool_names, wt),
      "Missing wiki tool \{wt}",
    )
  }
  check(
    counters,
    j_req_str(r1, "cacheScope", "stdio[1]") == "global",
    "Expected cacheScope == 'global'",
  )

  let r2 = j_req_obj(l2, "result", "stdio[2]")
  check(
    counters,
    j_req_bool(r2, "isError", "stdio[2]") == false,
    "Expected agentic_lock isError == false",
  )
  let sc2 = j_req_obj(r2, "structuredContent", "stdio[2]")
  let tc_dig = j_req_str(sc2, "toolchain_digest", "stdio[2]")
  check(
    counters,
    tc_dig.has_prefix("tc:sha256:"),
    "Expected toolchain_digest starting with tc:sha256:, got \{tc_dig}",
  )
  let r3 = j_req_obj(l3, "result", "stdio[3]")
  let sc3 = j_req_obj(r3, "structuredContent", "stdio[3]")
  check(
    counters,
    j_req_bool(r3, "isError", "stdio[3]") == true &&
    j_req_str(sc3, "error", "stdio[3]") == "fact_store_unindexed_read_only" &&
    j_req_str(j_req_obj(r3, "_meta", "stdio[3]"), "role", "stdio[3]") == "read_only" &&
    !path_exists(repo + "/.agentic"),
    "P1 #4: Expected default read_only stdio agentic_find on unindexed repo to return fact_store_unindexed_read_only with zero .agentic mutation: \{l3.stringify()}",
  )
  let r4 = j_req_obj(l4, "result", "stdio[4]")
  check(
    counters,
    j_req_bool(r4, "isError", "stdio[4]") == false &&
    j_req_str(j_req_obj(r4, "_meta", "stdio[4]"), "role", "stdio[4]") == "read_only",
    "Expected default stdio agentic_wiki_sim_show to succeed under read_only role: \{l4.stringify()}",
  )
  check(
    counters,
    j_err_code(l5, "stdio[5]-deny-propose") == -32020,
    "Gap L7: Expected default stdio agentic_propose denied with -32020, got \{l5.stringify()}",
  )
  check(
    counters,
    j_err_code(l6, "stdio[6]-deny-commit") == -32020,
    "Gap L7: Expected default stdio agentic_commit denied with -32020, got \{l6.stringify()}",
  )
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] MCP stdio stateless round-trip + Gap L7/P1 #4 read_only no-mutation enforcement (7/7 requests, elapsed=\{res.elapsed_ms}ms: \{progress_summary})",
  )
}

///|
fn test_read_only_no_landing_recovery_or_mutation(
  counters : SuiteCounters,
  platform_root : String,
  mcp_bin : String,
  run_dir : String,
) -> Unit raise TestFail {
  let ro_repo_raw = run_dir + "/mcp_p1_4_ro_guard"
  copy_ledgerflow(platform_root, ro_repo_raw)
  run_git(ro_repo_raw, ["init", "-b", "master"])
  run_git(ro_repo_raw, ["add", "."])
  run_git(ro_repo_raw, [
    "-c", "user.name=Selune Test", "-c",
    "user.email=selune-test@example.invalid", "commit", "-m", "p1-4 baseline",
  ])
  let ro_repo = unwrap_res(realpath_of(ro_repo_raw))
  let head_res = unwrap_res(
    exec_stdio(
      ["git", "-C", ro_repo, "rev-parse", "HEAD"],
      env=["GIT_NO_LAZY_FETCH=1"],
      timeout_ms=10000L,
    ),
  )
  let head_sha = trim_ascii(head_res.stdout)

  // Stage an unrecovered landing journal (`was_clean: true`, `phase: ref_updated`) + dirty tracked file
  unwrap_res(mkdir_p(ro_repo + "/.agentic/journal", mode=0o755))
  let jpath = ro_repo + "/.agentic/journal/land_ro_guard.json"
  let jdoc = j_obj([
    ("schema", j_str("moonbit-landing-journal/1")),
    ("landing_id", j_str("land:sha256:fedcba9876543210")),
    ("candidate_id", j_str("cand:mcp-ro-guard")),
    ("kind", j_str("commit")),
    ("branch_ref", j_str("refs/heads/master")),
    ("expected_parent_sha", j_str(head_sha)),
    ("previous_head", j_str("rev:" + head_sha)),
    ("intended_tree", j_str("")),
    ("intended_commit_sha", j_str(head_sha)),
    ("intended_revision", j_str("rev:" + head_sha)),
    ("closure_digest", j_str("cl:sha256:0000000000000000000000000000000000000000000000000000000000000000")),
    ("worktree", j_str(ro_repo)),
    ("evidence_ids", j_arr([])),
    ("operations", j_arr([])),
    ("was_clean", j_bool(true)),
    ("working_tree_synced", j_bool(false)),
    ("phase", j_str("ref_updated")),
  ])
  write_text_file(jpath, jdoc.stringify(indent=2))

  let dirty_path = ro_repo + "/packages/auth/auth.mbt"
  let orig_content = read_text_file_lossy(dirty_path)
  write_text_file(dirty_path, orig_content + "\n// MCP_RO_DIRTY_MARKER\n")

  let req_find = j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", j_int(1)),
    ("method", j_str("tools/call")),
    (
      "params",
      j_obj([
        ("name", j_str("agentic_find")),
        ("arguments", j_obj([("repo", j_str(ro_repo)), ("name", j_str("verify"))])),
      ]),
    ),
  ])
  let proc = unwrap_res(
    exec_stdio(
      [mcp_bin, "--transport", "stdio", "--repo", ro_repo, "--allow-repo", ro_repo],
      stdin_text=req_find.stringify() + "\n",
      timeout_ms=60000L,
    ),
  )
  check(
    counters,
    !proc.timed_out && proc.exit_code == 0,
    "P1 #4 stdio process failed (rc=\{proc.exit_code}, timeout=\{proc.timed_out}, elapsed=\{proc.elapsed_ms}ms): \{bound_diag_text(proc.stderr, 2048)}",
  )
  let lines = split_non_empty_lines(proc.stdout)
  check(counters, lines.length() == 1, "Expected 1 stdio response line")
  let resp = parse_json_or_fail(lines[0], "p1-4-ro-find")
  let r_obj = j_req_obj(resp, "result", "p1-4-ro-find")
  let sc = j_req_obj(r_obj, "structuredContent", "p1-4-ro-find")
  check(
    counters,
    j_req_bool(r_obj, "isError", "p1-4-ro-find") == true &&
    j_req_str(sc, "error", "p1-4-ro-find") == "fact_store_unindexed_read_only" &&
    j_req_str(j_req_obj(r_obj, "_meta", "p1-4-ro-find"), "role", "p1-4-ro-find") ==
    "read_only",
    "Expected read_only agentic_find to fail closed with fact_store_unindexed_read_only, got \{resp.stringify()}",
  )
  // Verify ZERO landing recovery and ZERO worktree/SQLite mutation!
  check(
    counters,
    read_text_file_lossy(dirty_path).contains("MCP_RO_DIRTY_MARKER"),
    "P1 #4 violation: read_only agentic_find reset dirty worktree via landing recovery!",
  )
  check(
    counters,
    read_text_file_lossy(jpath).contains("\"ref_updated\""),
    "P1 #4 violation: read_only agentic_find mutated pending landing journal!",
  )
  check(
    counters,
    !path_exists(ro_repo + "/.agentic/fact_store/index.sqlite") &&
    !path_exists(ro_repo + "/.agentic/telemetry/traces.jsonl"),
    "P1 #4 violation: read_only agentic_find created SQLite or telemetry files on cache miss!",
  )
  let _ = rmtree(ro_repo)
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] P1 #4: MCP read_only agentic_find never runs landing recovery and never mutates .agentic/ or Git worktree on cache miss",
  )
}

///|
fn test_non_loopback_requires_auth(
  counters : SuiteCounters,
  mcp_bin : String,
  repo : String,
) -> Unit raise TestFail {
  let clean_env = ["!MCP_AUTH_TOKEN", "!MCP_AUTH_POLICY"]
  let proc = unwrap_res(
    exec_stdio(
      [
        mcp_bin, "--transport", "http", "--host", "0.0.0.0", "--port",
        "0", "--repo", repo,
      ],
      env=clean_env,
      timeout_ms=10000L,
    ),
  )
  check(
    counters,
    !proc.timed_out && proc.exit_code == 2,
    "Expected exit 2 for unauthenticated 0.0.0.0 bind, got \{proc.exit_code}",
  )

  let bad_policy = j_obj([
    (
      "principals",
      j_arr([
        j_obj([
          ("id", j_str("bad")),
          ("token", j_str("t1")),
          ("role", j_str("superadmin")),
          ("repos", j_str("*")),
        ]),
      ]),
    ),
  ]).stringify()

  let proc_bad = unwrap_res(
    exec_stdio(
      [
        mcp_bin, "--transport", "http", "--host", "127.0.0.1", "--port",
        "0", "--repo", repo, "--auth-policy", bad_policy,
      ],
      env=clean_env,
      timeout_ms=10000L,
    ),
  )
  check(
    counters,
    !proc_bad.timed_out && proc_bad.exit_code == 2,
    "Expected exit 2 for invalid RBAC role in policy, got \{proc_bad.exit_code}",
  )
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] Non-loopback bind without auth & invalid RBAC policy refused cleanly (exit 2)",
  )
}

///|
fn make_oversized_payload() -> Bytes {
  let total = 70002
  let arr : Array[Byte] = Array::make(total, b' ')
  arr[0] = b'{'
  arr[total - 1] = b'}'
  Bytes::from_array(arr)
}

///|
fn run_http_multi_replica_body(
  counters : SuiteCounters,
  platform_root : String,
  port_a : Int,
  port_b : Int,
  pid_a : Int,
  pid_b : Int,
  log_a : String,
  log_b : String,
  repo : String,
) -> Unit raise TestFail {
  wait_ready(port_a, pid_a, log_a)
  wait_ready(port_b, pid_b, log_b)

  // 1. Security boundary checks
  let (st_org, _, err_org) = http_rpc(
    port_a,
    "server/discover",
    origin_hdr=Some("https://evil.example"),
  )
  check(
    counters,
    st_org == 403 && j_err_code(err_org, "origin-403") == -32020,
    "Expected 403/-32020 for disallowed Origin, got \{st_org}: \{err_org.stringify()}",
  )

  let (st_org_null, _, err_org_null) = http_rpc(
    port_a,
    "server/discover",
    origin_hdr=Some("null"),
  )
  check(
    counters,
    st_org_null == 403 && j_err_code(err_org_null, "origin-null-403") == -32020,
    "Expected 403/-32020 for Origin: null, got \{st_org_null}: \{err_org_null.stringify()}",
  )

  let (st_sfs, _, err_sfs) = http_rpc(
    port_a,
    "server/discover",
    extra_headers=[("Sec-Fetch-Site", "cross-site")],
  )
  check(
    counters,
    st_sfs == 403 && j_err_code(err_sfs, "sec-fetch-site-403") == -32020,
    "Expected 403/-32020 for cross-site Sec-Fetch-Site missing Origin, got \{st_sfs}: \{err_sfs.stringify()}",
  )

  let (st_ref, _, err_ref) = http_rpc(
    port_a,
    "server/discover",
    extra_headers=[("Referer", "https://evil.example/page")],
  )
  check(
    counters,
    st_ref == 403 && j_err_code(err_ref, "referer-403") == -32020,
    "Expected 403/-32020 for disallowed Referer missing Origin, got \{st_ref}: \{err_ref.stringify()}",
  )

  let (st_org_ok, _, _) = http_rpc(
    port_a,
    "server/discover",
    origin_hdr=Some("http://127.0.0.1:3000"),
  )
  check(
    counters,
    st_org_ok == 200,
    "Expected 200 for loopback Origin, got \{st_org_ok}",
  )

  let (st_unauth, _, _) = http_rpc(port_a, "server/discover", auth_token=None)
  check(counters, st_unauth == 401, "Expected 401 for missing auth token, got \{st_unauth}")

  let (st_badtok, _, _) = http_rpc(
    port_a,
    "server/discover",
    auth_token=Some("wrong-token"),
  )
  check(counters, st_badtok == 401, "Expected 401 for wrong auth token, got \{st_badtok}")

  let (st_acc, _, _) = http_rpc(
    port_a,
    "server/discover",
    accept_hdr=Some("text/html"),
  )
  check(counters, st_acc == 406, "Expected 406 for Accept: text/html, got \{st_acc}")

  let (st_nover, _, err_nover) = http_rpc(
    port_a,
    "server/discover",
    proto_hdr=None,
  )
  check(
    counters,
    st_nover == 400 && j_err_code(err_nover, "no-ver") == -32020,
    "Expected 400/-32020 for missing MCP-Protocol-Version, got \{st_nover}",
  )

  let (st_nometh, _, err_nometh) = http_rpc(
    port_a,
    "tools/list",
    mcp_method_hdr=None,
  )
  check(
    counters,
    st_nometh == 400 && j_err_code(err_nometh, "no-method") == -32020,
    "Expected 400/-32020 for missing Mcp-Method, got \{st_nometh}",
  )

  let (st_badmeth, _, err_badmeth) = http_rpc(
    port_a,
    "tools/list",
    mcp_method_hdr=Some("tools/call"),
  )
  check(
    counters,
    st_badmeth == 400 && j_err_code(err_badmeth, "bad-method") == -32020,
    "Expected 400/-32020 for mismatched Mcp-Method, got \{st_badmeth}",
  )

  let find_params = j_obj([
    ("name", j_str("agentic_find")),
    ("arguments", j_obj([("name", j_str("verify"))])),
  ])
  let (st_noname, _, err_noname) = http_rpc(
    port_a,
    "tools/call",
    params=Some(find_params),
    mcp_name_hdr=None,
  )
  check(
    counters,
    st_noname == 400 && j_err_code(err_noname, "no-name") == -32020,
    "Expected 400/-32020 for missing Mcp-Name, got \{st_noname}",
  )

  let (st_badname, _, err_badname) = http_rpc(
    port_a,
    "tools/call",
    params=Some(find_params),
    mcp_name_hdr=Some("agentic_commit"),
  )
  check(
    counters,
    st_badname == 400 && j_err_code(err_badname, "bad-name") == -32020,
    "Expected 400/-32020 for mismatched Mcp-Name, got \{st_badname}",
  )

  let (st_big, _, _) = http_rpc(
    port_a,
    "server/discover",
    raw_bytes=Some(make_oversized_payload()),
  )
  check(counters, st_big == 413, "Expected 413 for oversized body, got \{st_big}")

  let (st_repo_deny, _, err_repo_deny) = http_rpc(
    port_a,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_lock")),
        ("arguments", j_obj([("repo", j_str("/etc"))])),
      ]),
    ),
  )
  check(
    counters,
    st_repo_deny == 403 && j_err_code(err_repo_deny, "repo-deny") == -32020,
    "Expected 403/-32020 for /etc repo traversal, got \{st_repo_deny}",
  )
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] MCP HTTP security boundary enforced (Origin 403, Auth 401, Accept 406, Headers 400/-32020, Body 413, Repo 403)",
  )

  // 2. Zero-handshake discover + cacheable deterministic tools/list across replicas
  let (st_disc, hdrs_disc, disc) = http_rpc(port_b, "server/discover")
  let disc_res = j_req_obj(disc, "result", "discover-b")
  check(
    counters,
    st_disc == 200 && j_req_bool(disc_res, "stateless", "discover-b") == true,
    "Expected 200 + stateless=true on replica-B discover",
  )
  check(
    counters,
    hdrs_disc.get("x-stateless-instance") == Some("replica-B"),
    "Expected X-Stateless-Instance == replica-B",
  )
  check(
    counters,
    hdrs_disc.get("mcp-session-id") is None,
    "Mcp-Session-Id header must be absent",
  )

  let (st_la, hdrs_la, list_a) = http_rpc(port_a, "tools/list")
  let (st_lb, _, list_b) = http_rpc(port_b, "tools/list")
  check(
    counters,
    st_la == 200 && st_lb == 200,
    "Expected 200 for tools/list on A & B",
  )
  let tools_a_json = j_get(j_req_obj(list_a, "result", "list-a"), "tools")
  let tools_b_json = j_get(j_req_obj(list_b, "result", "list-b"), "tools")
  check(
    counters,
    tools_a_json == tools_b_json,
    "tools/list must be identical across replicas A and B",
  )
  let tools_a_arr = j_req_arr(j_req_obj(list_a, "result", "list-a"), "tools", "list-a")
  let names_a : Array[String] = []
  for t in tools_a_arr {
    names_a.push(j_req_str(t, "name", "list-a.tools[]"))
  }
  check(
    counters,
    names_a.length() == 21 && is_sorted_strings(names_a),
    "HTTP tools/list must contain 21 lexicographically sorted tools",
  )
  let cc_a = match hdrs_la.get("cache-control") {
    Some(v) => v
    None => ""
  }
  check(
    counters,
    cc_a.contains("max-age="),
    "Expected Cache-Control containing max-age=, got '\{cc_a}'",
  )
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] MCP HTTP zero-handshake discover & cacheable deterministic tools/list identical across replicas",
  )

  // 3. Publish on A -> Find on B -> Context Build idempotent across A & B (Draft 2020-12 validated!)
  let (st_pub, _, pub_resp) = http_rpc(
    port_a,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_publish")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
  )
  let pub_res = j_req_obj(pub_resp, "result", "publish-a")
  check(
    counters,
    st_pub == 200 && !j_req_bool(pub_res, "isError", "publish-a"),
    "agentic_publish on A failed: \{pub_resp.stringify()}",
  )
  let manifest = j_req_obj(pub_res, "structuredContent", "publish-a")
  unwrap_res(validate_graph_manifest_schema(manifest))
  counters.checks_passed = counters.checks_passed + 1
  let base_rev = j_req_str(manifest, "revision", "manifest")

  let (st_fnd, _, fnd_resp) = http_rpc(
    port_b,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_find")),
        ("arguments", j_obj([("repo", j_str(repo)), ("name", j_str("auth.verify"))])),
      ]),
    ),
  )
  let fnd_res = j_req_obj(fnd_resp, "result", "find-b")
  let fnd_sc = j_req_obj(fnd_res, "structuredContent", "find-b")
  let fnd_meta = j_req_obj(fnd_res, "_meta", "find-b")
  check(
    counters,
    st_fnd == 200 && j_req_int(fnd_sc, "count", "find-b") >= 1,
    "Expected find count >= 1 on replica-B: \{fnd_resp.stringify()}",
  )
  check(
    counters,
    j_req_str(fnd_meta, "instanceId", "find-b") == "replica-B",
    "Expected find _meta.instanceId == replica-B",
  )
  let fnd_tp = match j_get(fnd_meta, "traceparent") {
    Some(String(s)) => s
    _ => ""
  }
  check(
    counters,
    fnd_tp.contains("99887766554433221100aabbccddeeff"),
    "Expected traceparent propagation on replica-B, got '\{fnd_tp}'",
  )

  let ctx_params = j_obj([
    ("name", j_str("agentic_context_build")),
    (
      "arguments",
      j_obj([
        ("repo", j_str(repo)),
        ("task", j_str("Inspect auth.verify")),
        ("revision", j_str(base_rev)),
        ("token_budget", j_int(12000)),
      ]),
    ),
  ])
  let (st_ca, _, pack_a) = http_rpc(port_a, "tools/call", params=Some(ctx_params))
  let (st_cb, _, pack_b) = http_rpc(port_b, "tools/call", params=Some(ctx_params))
  let pack_a_res = j_req_obj(pack_a, "result", "ctx-a")
  let pack_b_res = j_req_obj(pack_b, "result", "ctx-b")
  check(
    counters,
    st_ca == 200 &&
    !j_req_bool(pack_a_res, "isError", "ctx-a") &&
    st_cb == 200 &&
    !j_req_bool(pack_b_res, "isError", "ctx-b"),
    "agentic_context_build failed across A/B",
  )
  let pack_obj_a = j_req_obj(pack_a_res, "structuredContent", "ctx-a")
  let pack_obj_b = j_req_obj(pack_b_res, "structuredContent", "ctx-b")
  check(
    counters,
    j_req_str(pack_obj_a, "pack_id", "ctx-a") ==
    j_req_str(pack_obj_b, "pack_id", "ctx-b"),
    "context_build pack_id must be idempotent across A and B",
  )
  unwrap_res(validate_context_pack_schema(pack_obj_a))
  counters.checks_passed = counters.checks_passed + 1
  let limits_obj = j_req_obj(pack_obj_a, "limits", "ctx-a.limits")
  let est_tok = j_req_int(limits_obj, "estimated_tokens", "ctx-a.limits")
  let bud_tok = j_req_int(limits_obj, "token_budget", "ctx-a.limits")
  check(
    counters,
    est_tok <= bud_tok,
    "estimated_tokens (\{est_tok}) exceeded token_budget (\{bud_tok})",
  )
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] Cross-replica publish/find/context_build idempotent + Draft 2020-12 schema-valid + budget bounded",
  )

  // 4. Inline proposal on replica-A (read-only --scratch-dir fallback!) & B -> validate on A -> tasks/get on B
  let plan = j_obj([
    ("base", j_str(base_rev)),
    (
      "operations",
      j_arr([
        j_obj([
          ("op", j_str("Rename")),
          ("symbol", j_str("def:packages/auth/fn/normalize_subject")),
          ("new_name", j_str("canonicalize_subject")),
        ]),
      ]),
    ),
    ("read_set", j_arr([])),
  ])
  let prop_params = j_obj([
    ("name", j_str("agentic_propose")),
    (
      "arguments",
      j_obj([
        ("repo", j_str(repo)),
        ("base", j_str(base_rev)),
        ("plan", plan),
      ]),
    ),
  ])
  let (st_pa, _, prop_a) = http_rpc(port_a, "tools/call", params=Some(prop_params))
  let prop_a_res = j_req_obj(prop_a, "result", "prop-a")
  check(
    counters,
    st_pa == 200 && !j_req_bool(prop_a_res, "isError", "prop-a"),
    "agentic_propose on A (RO scratch fallback) failed: \{prop_a.stringify()}",
  )
  let (st_pb, _, prop_b) = http_rpc(port_b, "tools/call", params=Some(prop_params))
  let prop_b_res = j_req_obj(prop_b, "result", "prop-b")
  check(
    counters,
    st_pb == 200 && !j_req_bool(prop_b_res, "isError", "prop-b"),
    "agentic_propose on B failed: \{prop_b.stringify()}",
  )
  let cand_id = j_req_str(
    j_req_obj(prop_a_res, "structuredContent", "prop-a"),
    "candidate_id",
    "prop-a",
  )
  let cand_id_b = j_req_str(
    j_req_obj(prop_b_res, "structuredContent", "prop-b"),
    "candidate_id",
    "prop-b",
  )
  check(
    counters,
    cand_id == cand_id_b,
    "candidate_id mismatch across replicas A (\{cand_id}) and B (\{cand_id_b})",
  )

  let (st_va, _, val_a) = http_rpc(
    port_a,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_validate")),
        ("arguments", j_obj([("repo", j_str(repo)), ("candidate", j_str(cand_id))])),
      ]),
    ),
  )
  let val_a_res = j_req_obj(val_a, "result", "val-a")
  check(
    counters,
    st_va == 200 && !j_req_bool(val_a_res, "isError", "val-a"),
    "agentic_validate on A failed: \{val_a.stringify()}",
  )
  let task_id = j_req_str(
    j_req_obj(val_a_res, "task", "val-a"),
    "taskId",
    "val-a.task",
  )
  check(
    counters,
    task_id.has_prefix("hnd:val:"),
    "Expected taskId starting with hnd:val:, got \{task_id}",
  )

  // Poll tasks/get on DIFFERENT replica (replica-B) and validate every evidence record
  let (st_tg, _, tg_b) = http_rpc(
    port_b,
    "tasks/get",
    params=Some(j_obj([("taskId", j_str(task_id)), ("repo", j_str(repo))])),
  )
  let tg_res = j_req_obj(tg_b, "result", "tasks/get-b")
  check(
    counters,
    st_tg == 200 &&
    j_req_str(tg_res, "taskId", "tasks/get-b") == task_id &&
    j_req_str(tg_res, "status", "tasks/get-b") == "completed" &&
    j_req_str(j_req_obj(tg_res, "_meta", "tasks/get-b"), "instanceId", "tasks/get-b") ==
    "replica-B",
    "tasks/get on replica-B mismatch: \{tg_b.stringify()}",
  )
  let ev_arr = j_req_arr(tg_res, "evidence", "tasks/get-b")
  check(
    counters,
    ev_arr.length() >= 3,
    "Expected >= 3 evidence records, got \{ev_arr.length()}",
  )
  for ev in ev_arr {
    unwrap_res(validate_evidence_schema(ev))
    counters.checks_passed = counters.checks_passed + 1
  }
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] Read-only scratch fallback + cross-replica MCP Tasks (validate on A -> tasks/get on B) + Draft 2020-12 evidence valid",
  )

  // 5. Cancel via tasks/update on A -> delegates to `agentic cancel` (SQLite) -> commit on B rejected (Invariant 5, Gap 73)
  let (st_cu, _, cu) = http_rpc(
    port_a,
    "tasks/update",
    params=Some(
      j_obj([
        ("taskId", j_str(task_id)),
        ("action", j_str("cancel")),
        ("repo", j_str(repo)),
      ]),
    ),
  )
  let cu_res = j_req_obj(cu, "result", "tasks/update-a")
  let cu_meta = j_req_obj(cu_res, "_meta", "tasks/update-a")
  check(
    counters,
    st_cu == 200 &&
    j_req_str(cu_res, "status", "tasks/update-a") == "cancelled" &&
    j_req_str(cu_meta, "cancelTransport", "tasks/update-a") == "agentic_cli_sqlite_v1",
    "Expected cancelled status + agentic_cli_sqlite_v1 on tasks/update, got \{cu.stringify()}",
  )
  check(
    counters,
    path_exists(repo + "/.agentic/fact_store/index.sqlite") &&
    !path_exists(repo + "/.agentic/candidates"),
    "Expected SQLite primary store index.sqlite and zero legacy .agentic/candidates dir",
  )

  let (_, _, com_b) = http_rpc(
    port_b,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_commit")),
        ("arguments", j_obj([("repo", j_str(repo)), ("candidate", j_str(cand_id))])),
      ]),
    ),
  )
  let com_sc = j_req_obj(
    j_req_obj(com_b, "result", "commit-b"),
    "structuredContent",
    "commit-b",
  )
  check(
    counters,
    j_req_str(com_sc, "status", "commit-b") == "rejected" &&
    j_req_str(com_sc, "reason", "commit-b") == "candidate_cancelled",
    "Expected commit rejected/candidate_cancelled on B (Invariant 5), got \{com_b.stringify()}",
  )
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] Cross-replica tasks/update cancel blocks commit on replica-B (Invariant 5)",
  )

  // 6. Read-only llm-wiki MCP tools: fail-open, path-traversal 403/-32020, live fixture index/query/lint
  let (st_wmiss, _, wmiss) = http_rpc(
    port_a,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_wiki_index")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
  )
  let wmiss_res = j_req_obj(wmiss, "result", "wiki-miss")
  let wmiss_sc = j_req_obj(wmiss_res, "structuredContent", "wiki-miss")
  check(
    counters,
    st_wmiss == 200 &&
    !j_req_bool(wmiss_res, "isError", "wiki-miss") &&
    j_req_str(wmiss_sc, "status", "wiki-miss") == "unavailable" &&
    !j_req_bool(wmiss_sc, "commit_path_affected", "wiki-miss"),
    "Expected fail-open unavailable on missing wiki: \{wmiss.stringify()}",
  )

  let (st_wtrav, _, wtrav) = http_rpc(
    port_a,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_wiki_query")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("query", j_str("MARS")),
            ("wiki_dir", j_str("../../etc")),
          ]),
        ),
      ]),
    ),
  )
  check(
    counters,
    st_wtrav == 403 && j_err_code(wtrav, "wiki-trav") == -32020,
    "Expected 403/-32020 for wiki_dir path traversal, got \{st_wtrav}",
  )

  // agentic_wiki_sim_show: fail-open on missing wiki & path-traversal 403/-32020 (S17)
  let (st_smiss, _, smiss) = http_rpc(
    port_a,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_wiki_sim_show")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
  )
  let smiss_sc = j_req_obj(
    j_req_obj(smiss, "result", "sim-show-miss"),
    "structuredContent",
    "sim-show-miss",
  )
  check(
    counters,
    st_smiss == 200 &&
    j_req_str(smiss_sc, "status", "sim-show-miss") == "unavailable" &&
    j_req_bool(smiss_sc, "truncated", "sim-show-miss") == false &&
    !j_req_bool(smiss_sc, "commit_path_affected", "sim-show-miss"),
    "Expected fail-open unavailable on missing SIM wiki: \{smiss.stringify()}",
  )

  let (st_strav, _, strav) = http_rpc(
    port_a,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_wiki_sim_show")),
        ("arguments", j_obj([("repo", j_str(repo)), ("wiki_dir", j_str("../../etc"))])),
      ]),
    ),
  )
  check(
    counters,
    st_strav == 403 && j_err_code(strav, "sim-show-trav") == -32020,
    "Expected 403/-32020 for agentic_wiki_sim_show path traversal, got \{st_strav}",
  )

  // Populate minimal valid confined llm-wiki/ fixture inside scratch repo (zero Python;
  // server executes ONLY its own trusted pure-MoonBit wiki-tool binary, never repo scripts!).
  let wdir = repo + "/llm-wiki"
  let wiki_res : Result[Unit, TestFail] = try {
    unwrap_res(mkdir_p(wdir + "/wiki/entities"))
    unwrap_res(mkdir_p(wdir + "/raw"))
    unwrap_res(mkdir_p(wdir + "/sim/observations"))
    write_text_file(
      wdir + "/raw/SOURCES.tsv",
      "path\ttype\tdate\tnote\n",
    )
    write_text_file(
      wdir + "/wiki/overview.md",
      "---\ntitle: Wiki Overview\ntype: overview\ntags: [overview]\nsources: []\nlast_updated: 2026-11-28\n---\n\n## Overview\n\nThis repository knowledge base indexes compiled architecture notes for the stateless MCP server test suite. Agents navigate index-first and link to [[MarsObligationCompiler]] and [[log]] while keeping source files authoritative.\n",
    )
    write_text_file(
      wdir + "/wiki/log.md",
      "# Wiki Log\n\n## [2026-11-28 12:00] ingest | Seed fixture\n\n- Added [[MarsObligationCompiler]].\n",
    )
    write_text_file(
      wdir + "/wiki/index.md",
      "# Wiki Index\n\n## Overview\n\n- [Overview](overview.md): Fixture overview.\n- [Log](log.md): Fixture log.\n\n## Entities (1)\n\n- [MARS Obligation Compiler](entities/MarsObligationCompiler.md): Deterministic obligation compiler for Lean and Quint.\n",
    )
    write_text_file(
      wdir + "/wiki/entities/MarsObligationCompiler.md",
      "---\ntitle: MARS Obligation Compiler\ntype: entity\ntags: [mars, lean]\nsources: []\nlast_updated: 2026-11-28\n---\n\n## Summary\n\nMARS compiles formal obligations and deterministic proof ledgers for Lean 4 and Quint without requiring Python on the host. It emits canonical JSON graphs, checks cryptographic source pins, and links back to [[overview]].\n",
    )
    write_text_file(
      wdir + "/sim/observations/2026-11-28.txt",
      "drift_count=0\n",
    )
    write_text_file(
      wdir + "/sim/observations/2026-11-29.txt",
      "drift_count=0\n",
    )
    write_text_file(
      wdir + "/sim/stale-metric-drift.md",
      "---\nid: stale-metric-drift\nroot_cause: Documentation counts drifted from measured runtime totals\nopened: 2026-11-28\naliases:\n---\n# stale-metric-drift\n\nEnsure counts match measured test outputs without truncation.\n\n## A1 | date=2026-11-28 | audit=r1 | lane=mcp | model=test | state=deployed | recorded=2026-11-28T12:00 | deployed_at=2026-11-28T12:00\n- edit: Wired pure-MoonBit MCP server\n- why: Eliminate Node gateway drift\n- predict: drift_count == 0\n- observed: 2026-11-28T12:05 | met | drift_count=0 | verified | src llm-wiki/sim/observations/2026-11-28.txt\n- recheck: 2026-11-29T12:10 | met | drift_count=0 | window 2026-11-28T12:05..2026-11-29T12:10 | streak=2 | src llm-wiki/sim/observations/2026-11-29.txt\n- window: 24h\n- evidence: commit:HEAD:moon.mod\n",
    )
    let sim_idx_res = unwrap_res(
      exec_stdio(
        [platform_root + "/llm-wiki/tools/wiki-tool", "sim", "index", "--root", wdir],
        cwd=repo,
        timeout_ms=15000L,
      ),
    )
    check(
      counters,
      !sim_idx_res.timed_out && sim_idx_res.exit_code == 0,
      "wiki-tool sim index failed on fixture: \{sim_idx_res.stderr}",
    )

    let (st_wi, _, wi) = http_rpc(
      port_a,
      "tools/call",
      params=Some(
        j_obj([
          ("name", j_str("agentic_wiki_index")),
          ("arguments", j_obj([("repo", j_str(repo))])),
        ]),
      ),
    )
    let wi_sc = j_req_obj(
      j_req_obj(wi, "result", "wiki-index"),
      "structuredContent",
      "wiki-index",
    )
    check(
      counters,
      st_wi == 200 &&
      j_req_str(wi_sc, "status", "wiki-index") == "ok" &&
      j_req_str(wi_sc, "engine", "wiki-index") == "wiki-tool" &&
      j_req_int(wi_sc, "page_count", "wiki-index") >= 1 &&
      j_req_bool(j_req_obj(wi_sc, "sim", "wiki-index"), "present", "wiki-index.sim"),
      "Unexpected agentic_wiki_index response: \{wi.stringify()}",
    )

    let (st_wq, _, wq) = http_rpc(
      port_b,
      "tools/call",
      params=Some(
        j_obj([
          ("name", j_str("agentic_wiki_query")),
          (
            "arguments",
            j_obj([
              ("repo", j_str(repo)),
              ("query", j_str("MARS obligation")),
              ("max_tokens", j_int(1000)),
            ]),
          ),
        ]),
      ),
    )
    let wqd = j_req_obj(
      j_req_obj(wq, "result", "wiki-query"),
      "structuredContent",
      "wiki-query",
    )
    check(
      counters,
      st_wq == 200 &&
      j_req_str(wqd, "status", "wiki-query") == "ok" &&
      j_req_str(wqd, "engine", "wiki-query") == "wiki-tool" &&
      j_req_int(wqd, "returned_hits", "wiki-query") >= 1,
      "Unexpected agentic_wiki_query response: \{wq.stringify()}",
    )
    let hits = j_req_arr(wqd, "hits", "wiki-query")
    check(counters, hits.length() >= 1, "Expected >= 1 wiki query hit")
    let wlinks = j_req_arr(hits[0], "wikilinks", "wiki-query.hits[0]")
    check(
      counters,
      wlinks.length() == 1 && wlinks[0] == j_str("overview"),
      "Expected wikilinks == ['overview']",
    )
    let wq_est = j_req_int(wqd, "estimated_tokens", "wiki-query")
    let wq_bud = j_req_int(wqd, "token_budget", "wiki-query")
    check(
      counters,
      wq_est <= wq_bud && !j_req_bool(wqd, "commit_path_affected", "wiki-query"),
      "wiki query token budget or commit_path_affected violated",
    )

    let (st_wl, _, wl) = http_rpc(
      port_a,
      "tools/call",
      params=Some(
        j_obj([
          ("name", j_str("agentic_wiki_lint")),
          ("arguments", j_obj([("repo", j_str(repo))])),
        ]),
      ),
    )
    let wld = j_req_obj(
      j_req_obj(wl, "result", "wiki-lint"),
      "structuredContent",
      "wiki-lint",
    )
    check(
      counters,
      st_wl == 200 &&
      j_req_bool(wld, "ok", "wiki-lint") &&
      j_req_str(wld, "engine", "wiki-lint") == "wiki-tool" &&
      j_req_bool(wld, "read_only", "wiki-lint") &&
      j_req_int(wld, "failure_count", "wiki-lint") == 0,
      "Unexpected agentic_wiki_lint response: \{wl.stringify()}",
    )

    // S17: Full untruncated SIM record read via agentic_wiki_sim_show (--all --json)
    let (st_ss, _, ss) = http_rpc(
      port_b,
      "tools/call",
      params=Some(
        j_obj([
          ("name", j_str("agentic_wiki_sim_show")),
          ("arguments", j_obj([("repo", j_str(repo))])),
        ]),
      ),
    )
    let ssd = j_req_obj(
      j_req_obj(ss, "result", "wiki-sim-show"),
      "structuredContent",
      "wiki-sim-show",
    )
    let ss_entries = j_req_arr(ssd, "entries", "wiki-sim-show")
    check(
      counters,
      st_ss == 200 &&
      j_req_str(ssd, "status", "wiki-sim-show") == "ok" &&
      j_req_str(ssd, "engine", "wiki-sim-show") == "wiki-tool" &&
      j_req_bool(ssd, "truncated", "wiki-sim-show") == false &&
      j_req_int(ssd, "entries_count", "wiki-sim-show") == 1 &&
      ss_entries.length() == 1 &&
      j_req_str(ss_entries[0], "id", "wiki-sim-show[0]") == "stale-metric-drift" &&
      j_req_bool(ss_entries[0], "truncated", "wiki-sim-show[0]") == false &&
      j_req_str(ss_entries[0], "raw_markdown", "wiki-sim-show[0]").contains("Wired pure-MoonBit MCP server"),
      "Unexpected agentic_wiki_sim_show response: \{ss.stringify()}",
    )
    Ok(())
  } catch {
    e => Err(e)
  }
  // Always clean up temp wiki fixture immediately!
  let _ = rmtree(wdir)
  match wiki_res {
    Ok(_) => ()
    Err(e) => raise e
  }
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] Stateless MCP agentic_wiki_{index,lint,query,sim_show} (fail-open, path-traversal 403/-32020, bounded query, full SIM show, read-only lint)",
  )
}

///|
fn test_http_multi_replica(
  counters : SuiteCounters,
  platform_root : String,
  mcp_bin : String,
  repo : String,
  run_dir : String,
) -> Unit raise TestFail {
  let (port_a, port_b) = alloc_distinct_ports()
  let ro_scratch = run_dir + "/mcp_ro_scratch"
  if path_exists(ro_scratch) {
    let _ = chmod_path(ro_scratch, 0o700)
    unwrap_res(rmtree(ro_scratch))
  }
  unwrap_res(mkdir_p(ro_scratch, mode=0o700))
  unwrap_res(chmod_path(ro_scratch, 0o500))

  let log_a = run_dir + "/replica-A.log"
  let log_b = run_dir + "/replica-B.log"
  let pid_a = unwrap_res(
    spawn_bg(
      [
        mcp_bin, "--transport", "http", "--host", "127.0.0.1", "--port",
        port_a.to_string(), "--repo", repo, "--allow-repo", repo,
        "--principal-role", "publisher",
        "--auth-token", TEST_TOKEN, "--scratch-dir", ro_scratch,
        "--max-body-bytes", "65536", "--instance-id", "replica-A",
      ],
      log_path=log_a,
    ),
  )
  let pid_b_res = spawn_bg(
    [
      mcp_bin, "--transport", "http", "--host", "127.0.0.1", "--port",
      port_b.to_string(), "--repo", repo, "--allow-repo", repo,
      "--principal-role", "publisher", "--auth-token",
      TEST_TOKEN, "--max-body-bytes", "65536", "--instance-id", "replica-B",
    ],
    log_path=log_b,
  )
  let pid_b = match pid_b_res {
    Ok(p) => p
    Err(e) => {
      stop_bg(pid_a)
      let _ = chmod_path(ro_scratch, 0o700)
      let _ = rmtree(ro_scratch)
      raise TestFail(e)
    }
  }

  let body_res : Result[Unit, TestFail] = try {
    run_http_multi_replica_body(
      counters, platform_root, port_a, port_b, pid_a, pid_b, log_a, log_b, repo,
    )
    Ok(())
  } catch {
    e => Err(e)
  }

  stop_bg(pid_a)
  stop_bg(pid_b)
  if path_exists(ro_scratch) {
    let _ = chmod_path(ro_scratch, 0o700)
    let _ = rmtree(ro_scratch)
  }
  match body_res {
    Ok(_) => ()
    Err(e) => raise e
  }
}

///|
fn run_rbac_and_schema_body(
  counters : SuiteCounters,
  port : Int,
  pid : Int,
  log_path : String,
  repo : String,
  other_repo : String,
  reader_tok : String,
  publisher_tok : String,
  other_tok : String,
) -> Unit raise TestFail {
  wait_ready(port, pid, log_path)

  // Verify /healthz reports RBAC active without leaking tokens
  let hz_resp = unwrap_res(
    http_request(port, "GET", "/healthz", [], Bytes::from_array([]), timeout_ms=5000L),
  )
  check(counters, hz_resp.status == 200, "Expected /healthz HTTP 200")
  let hz = parse_json_or_fail(hz_resp.raw_body, "rbac-/healthz")
  check(
    counters,
    j_req_bool(hz, "authRequired", "healthz") &&
    j_req_bool(hz, "rbacEnabled", "healthz") &&
    j_req_int(hz, "principalCount", "healthz") == 3,
    "Unexpected /healthz RBAC fields: \{hz_resp.raw_body}",
  )
  check(
    counters,
    !hz_resp.raw_body.contains(reader_tok) &&
    !hz_resp.raw_body.contains(publisher_tok) &&
    !hz_resp.raw_body.contains(other_tok),
    "/healthz leaked bearer token!",
  )

  // 1. Missing/unknown bearer token -> HTTP 401
  let (st_no, _, _) = http_rpc(port, "tools/list", auth_token=None)
  check(counters, st_no == 401, "Expected 401 without token")
  let (st_bad, _, _) = http_rpc(
    port,
    "tools/list",
    auth_token=Some("not-a-valid-principal-token"),
  )
  check(counters, st_bad == 401, "Expected 401 with unknown token")

  // 2. Publisher publishes, proposes, validates on `repo`
  let (st_pub, _, pub_resp) = http_rpc(
    port,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_publish")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
    auth_token=Some(publisher_tok),
  )
  let pub_res = j_req_obj(pub_resp, "result", "rbac-pub")
  let pub_meta = j_req_obj(pub_res, "_meta", "rbac-pub")
  check(
    counters,
    st_pub == 200 &&
    !j_req_bool(pub_res, "isError", "rbac-pub") &&
    j_req_str(pub_meta, "principal", "rbac-pub") == "release-publisher" &&
    j_req_str(pub_meta, "role", "rbac-pub") == "publisher",
    "RBAC publisher publish failed: \{pub_resp.stringify()}",
  )
  let base_rev = j_req_str(
    j_req_obj(pub_res, "structuredContent", "rbac-pub"),
    "revision",
    "rbac-pub",
  )

  let plan = j_obj([
    ("base", j_str(base_rev)),
    (
      "operations",
      j_arr([
        j_obj([
          ("op", j_str("Rename")),
          ("symbol", j_str("def:packages/auth/fn/normalize_subject")),
          ("new_name", j_str("canonicalize_subject_rbac")),
        ]),
      ]),
    ),
    ("read_set", j_arr([])),
  ])
  let (st_pr, _, pr) = http_rpc(
    port,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_propose")),
        (
          "arguments",
          j_obj([("repo", j_str(repo)), ("base", j_str(base_rev)), ("plan", plan)]),
        ),
      ]),
    ),
    auth_token=Some(publisher_tok),
  )
  let pr_res = j_req_obj(pr, "result", "rbac-propose")
  check(
    counters,
    st_pr == 200 && !j_req_bool(pr_res, "isError", "rbac-propose"),
    "RBAC publisher propose failed: \{pr.stringify()}",
  )
  let cand_id = j_req_str(
    j_req_obj(pr_res, "structuredContent", "rbac-propose"),
    "candidate_id",
    "rbac-propose",
  )

  let (st_val, _, val_resp) = http_rpc(
    port,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_validate")),
        ("arguments", j_obj([("repo", j_str(repo)), ("candidate", j_str(cand_id))])),
      ]),
    ),
    auth_token=Some(publisher_tok),
  )
  let val_res = j_req_obj(val_resp, "result", "rbac-val")
  check(
    counters,
    st_val == 200 && !j_req_bool(val_res, "isError", "rbac-val"),
    "RBAC publisher validate failed: \{val_resp.stringify()}",
  )
  let task_id = j_req_str(
    j_req_obj(val_res, "task", "rbac-val"),
    "taskId",
    "rbac-val.task",
  )

  // 3. SAME REPO: ci-reader (read_only) SUCCEEDS on all 6 read tools + stdout export_ogs + tasks/get
  let read_calls : Array[(String, Json)] = [
    (
      "agentic_lock",
      j_obj([
        ("name", j_str("agentic_lock")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
    (
      "agentic_find",
      j_obj([
        ("name", j_str("agentic_find")),
        ("arguments", j_obj([("repo", j_str(repo)), ("name", j_str("auth.verify"))])),
      ]),
    ),
    (
      "agentic_context_build",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_str("Inspect auth")),
            ("revision", j_str(base_rev)),
            ("token_budget", j_int(4096)),
          ]),
        ),
      ]),
    ),
    (
      "agentic_wiki_index",
      j_obj([
        ("name", j_str("agentic_wiki_index")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
    (
      "agentic_wiki_sim_show",
      j_obj([
        ("name", j_str("agentic_wiki_sim_show")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
    (
      "agentic_evidence",
      j_obj([
        ("name", j_str("agentic_evidence")),
        ("arguments", j_obj([("repo", j_str(repo)), ("subject", j_str("all"))])),
      ]),
    ),
    (
      "agentic_export_scip",
      j_obj([
        ("name", j_str("agentic_export_scip")),
        ("arguments", j_obj([("repo", j_str(repo)), ("revision", j_str(base_rev))])),
      ]),
    ),
  ]
  for pair in read_calls {
    let (label, call_params) = pair
    let (st_r, _, res_r) = http_rpc(
      port,
      "tools/call",
      params=Some(call_params),
      auth_token=Some(reader_tok),
    )
    let r_obj = j_req_obj(res_r, "result", "read-\{label}")
    let r_meta = j_req_obj(r_obj, "_meta", "read-\{label}")
    check(
      counters,
      st_r == 200 &&
      !j_req_bool(r_obj, "isError", "read-\{label}") &&
      j_req_str(r_meta, "principal", "read-\{label}") == "ci-reader" &&
      j_req_str(r_meta, "role", "read-\{label}") == "read_only",
      "Expected ci-reader allowed for \{label}, got HTTP \{st_r}: \{res_r.stringify()}",
    )
  }

  // Stdout agentic_export_ogs allowed for read_only
  let (st_ogs_ro, _, res_ogs_ro) = http_rpc(
    port,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_export_ogs")),
        ("arguments", j_obj([("repo", j_str(repo)), ("revision", j_str(base_rev))])),
      ]),
    ),
    auth_token=Some(reader_tok),
  )
  let ogs_res = j_req_obj(res_ogs_ro, "result", "ogs-ro")
  check(
    counters,
    st_ogs_ro == 200 &&
    j_req_str(j_req_obj(ogs_res, "_meta", "ogs-ro"), "role", "ogs-ro") ==
    "read_only",
    "Expected stdout agentic_export_ogs allowed for read_only",
  )

  let (st_tg, _, tg) = http_rpc(
    port,
    "tasks/get",
    params=Some(j_obj([("taskId", j_str(task_id)), ("repo", j_str(repo))])),
    auth_token=Some(reader_tok),
  )
  let tg_res = j_req_obj(tg, "result", "rbac-tasks/get")
  check(
    counters,
    st_tg == 200 &&
    j_req_str(tg_res, "taskId", "rbac-tasks/get") == task_id &&
    j_req_str(j_req_obj(tg_res, "_meta", "rbac-tasks/get"), "principal", "rbac-tasks/get") ==
    "ci-reader",
    "Expected tasks/get allowed for ci-reader",
  )

  // 4. SAME REPO: ci-reader (read_only) DENIED (403/-32020) on all 7 mutating tools & tasks/update
  let mut_calls : Array[(String, Json)] = [
    (
      "agentic_commit",
      j_obj([
        ("name", j_str("agentic_commit")),
        ("arguments", j_obj([("repo", j_str(repo)), ("candidate", j_str(cand_id))])),
      ]),
    ),
    (
      "agentic_propose",
      j_obj([
        ("name", j_str("agentic_propose")),
        (
          "arguments",
          j_obj([("repo", j_str(repo)), ("base", j_str(base_rev)), ("plan", plan)]),
        ),
      ]),
    ),
    (
      "agentic_publish",
      j_obj([
        ("name", j_str("agentic_publish")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
    (
      "agentic_revert",
      j_obj([
        ("name", j_str("agentic_revert")),
        ("arguments", j_obj([("repo", j_str(repo)), ("revision", j_str(base_rev))])),
      ]),
    ),
    (
      "agentic_validate",
      j_obj([
        ("name", j_str("agentic_validate")),
        ("arguments", j_obj([("repo", j_str(repo)), ("candidate", j_str(cand_id))])),
      ]),
    ),
    (
      "agentic_export_ogs(out)",
      j_obj([
        ("name", j_str("agentic_export_ogs")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("revision", j_str(base_rev)),
            ("out", j_str(repo + "/out.ogs.json")),
          ]),
        ),
      ]),
    ),
    (
      "agentic_export_scip(out_pb)",
      j_obj([
        ("name", j_str("agentic_export_scip")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("revision", j_str(base_rev)),
            ("out_pb", j_str(repo + "/out.scip")),
          ]),
        ),
      ]),
    ),
  ]
  for pair in mut_calls {
    let (label, call_params) = pair
    let (st_d, _, err_d) = http_rpc(
      port,
      "tools/call",
      params=Some(call_params),
      auth_token=Some(reader_tok),
    )
    check(
      counters,
      st_d == 403 && j_err_code(err_d, "deny-\{label}") == -32020,
      "Expected 403/-32020 for read_only \{label}, got HTTP \{st_d}: \{err_d.stringify()}",
    )
  }

  let (st_tu_deny, _, err_tu_deny) = http_rpc(
    port,
    "tasks/update",
    params=Some(
      j_obj([
        ("taskId", j_str(task_id)),
        ("action", j_str("cancel")),
        ("repo", j_str(repo)),
      ]),
    ),
    auth_token=Some(reader_tok),
  )
  check(
    counters,
    st_tu_deny == 403 && j_err_code(err_tu_deny, "deny-tasks/update") == -32020,
    "Expected 403/-32020 for read_only tasks/update",
  )

  // 5. Cross-repo isolation
  let (st_cross, _, err_cross) = http_rpc(
    port,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_find")),
        ("arguments", j_obj([("repo", j_str(repo)), ("name", j_str("auth.verify"))])),
      ]),
    ),
    auth_token=Some(other_tok),
  )
  check(
    counters,
    st_cross == 403 && j_err_code(err_cross, "cross-repo-read") == -32020,
    "Expected 403/-32020 for other-repo-publisher reading repo",
  )

  let (st_other_mut, _, err_other_mut) = http_rpc(
    port,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_publish")),
        ("arguments", j_obj([("repo", j_str(other_repo))])),
      ]),
    ),
    auth_token=Some(publisher_tok),
  )
  check(
    counters,
    st_other_mut == 403 && j_err_code(err_other_mut, "cross-repo-mut") == -32020,
    "Expected 403/-32020 for release-publisher publishing read_only other_repo",
  )

  // 6. SAME REPO: release-publisher SUCCEEDS on tasks/update cancel
  let (st_tu_ok, _, tu_ok) = http_rpc(
    port,
    "tasks/update",
    params=Some(
      j_obj([
        ("taskId", j_str(task_id)),
        ("action", j_str("cancel")),
        ("repo", j_str(repo)),
      ]),
    ),
    auth_token=Some(publisher_tok),
  )
  let tu_res = j_req_obj(tu_ok, "result", "pub-tasks/update")
  check(
    counters,
    st_tu_ok == 200 &&
    j_req_str(tu_res, "status", "pub-tasks/update") == "cancelled" &&
    j_req_str(j_req_obj(tu_res, "_meta", "pub-tasks/update"), "principal", "pub-tasks/update") ==
    "release-publisher",
    "Expected publisher tasks/update cancel to succeed",
  )
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] P0-13 per-principal RBAC enforced (read_only vs publisher on same repo + cross-repo isolation)",
  )

  // 7. P1-09 strict recursive JSON Schema argument validation (28 malformed requests -> HTTP 400 + -32602)
  let bad_tool_calls : Array[(String, Json)] = [
    // Non-object arguments container
    (
      "args-string",
      j_obj([("name", j_str("agentic_lock")), ("arguments", j_str("not-an-object"))]),
    ),
    (
      "args-array",
      j_obj([
        ("name", j_str("agentic_lock")),
        ("arguments", j_arr([j_str("not"), j_str("an"), j_str("object")])),
      ]),
    ),
    // Bad repo type / minLength
    (
      "repo-int",
      j_obj([
        ("name", j_str("agentic_lock")),
        ("arguments", j_obj([("repo", j_int(12345))])),
      ]),
    ),
    (
      "repo-empty",
      j_obj([
        ("name", j_str("agentic_lock")),
        ("arguments", j_obj([("repo", j_str(""))])),
      ]),
    ),
    // Integer type & bounds checks (string, float, boolean, <=0, negative, >max)
    (
      "int-as-string",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_str("Inspect")),
            ("token_budget", j_str("12000")),
          ]),
        ),
      ]),
    ),
    (
      "int-as-float",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_str("Inspect")),
            ("token_budget", j_num(12.5)),
          ]),
        ),
      ]),
    ),
    (
      "int-as-bool",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_str("Inspect")),
            ("token_budget", j_bool(true)),
          ]),
        ),
      ]),
    ),
    (
      "int-min-zero",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_str("Inspect")),
            ("token_budget", j_int(0)),
          ]),
        ),
      ]),
    ),
    (
      "int-negative",
      j_obj([
        ("name", j_str("agentic_deps")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("def", j_str("def:x")),
            ("depth", j_int(-1)),
          ]),
        ),
      ]),
    ),
    (
      "int-above-max",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_str("Inspect")),
            ("max_depth", j_int(65)),
          ]),
        ),
      ]),
    ),
    // String type & minLength checks
    (
      "str-as-int",
      j_obj([
        ("name", j_str("agentic_find")),
        ("arguments", j_obj([("repo", j_str(repo)), ("name", j_int(999))])),
      ]),
    ),
    (
      "str-as-array",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_arr([j_str("not"), j_str("str")])),
          ]),
        ),
      ]),
    ),
    (
      "str-empty-minlen",
      j_obj([
        ("name", j_str("agentic_validate")),
        ("arguments", j_obj([("repo", j_str(repo)), ("candidate", j_str(""))])),
      ]),
    ),
    // Boolean type checks
    (
      "bool-as-str",
      j_obj([
        ("name", j_str("agentic_validate")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("candidate", j_str(cand_id)),
            ("no_cache", j_str("true")),
          ]),
        ),
      ]),
    ),
    (
      "bool-as-int",
      j_obj([
        ("name", j_str("agentic_context_build")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("task", j_str("Inspect")),
            ("include_knowledge", j_int(1)),
          ]),
        ),
      ]),
    ),
    // Array & nested array-item checks
    (
      "arr-as-str",
      j_obj([
        ("name", j_str("agentic_context_expand")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("pack", j_str("p1")),
            ("handles", j_str("not-array")),
          ]),
        ),
      ]),
    ),
    (
      "arr-minitems-empty",
      j_obj([
        ("name", j_str("agentic_context_expand")),
        (
          "arguments",
          j_obj([("repo", j_str(repo)), ("pack", j_str("p1")), ("handles", j_arr([]))]),
        ),
      ]),
    ),
    (
      "arr-item-int",
      j_obj([
        ("name", j_str("agentic_context_expand")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("pack", j_str("p1")),
            ("handles", j_arr([j_int(123)])),
          ]),
        ),
      ]),
    ),
    (
      "arr-item-empty-str",
      j_obj([
        ("name", j_str("agentic_context_expand")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("pack", j_str("p1")),
            ("handles", j_arr([j_str("")])),
          ]),
        ),
      ]),
    ),
    (
      "arr-evidence-int-item",
      j_obj([
        ("name", j_str("agentic_commit")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("candidate", j_str(cand_id)),
            ("evidence", j_arr([j_str("ok"), j_int(42)])),
          ]),
        ),
      ]),
    ),
    (
      "arr-evidence-empty-item",
      j_obj([
        ("name", j_str("agentic_commit")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("candidate", j_str(cand_id)),
            ("evidence", j_arr([j_str("ok"), j_str("")])),
          ]),
        ),
      ]),
    ),
    // Object type checks
    (
      "obj-as-str",
      j_obj([
        ("name", j_str("agentic_propose")),
        ("arguments", j_obj([("repo", j_str(repo)), ("plan", j_str("not-an-object"))])),
      ]),
    ),
    (
      "obj-as-arr",
      j_obj([
        ("name", j_str("agentic_propose")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("plan", j_arr([j_str("not-an-object")])),
          ]),
        ),
      ]),
    ),
    (
      "obj-as-null",
      j_obj([
        ("name", j_str("agentic_propose")),
        ("arguments", j_obj([("repo", j_str(repo)), ("plan", j_null())])),
      ]),
    ),
    // Strict recursive EditPlan (`plan`) schema checks (Gap 72)
    (
      "plan-missing-ops",
      j_obj([
        ("name", j_str("agentic_propose")),
        ("arguments", j_obj([("repo", j_str(repo)), ("plan", j_obj([]))])),
      ]),
    ),
    (
      "plan-empty-ops",
      j_obj([
        ("name", j_str("agentic_propose")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            ("plan", j_obj([("operations", j_arr([]))])),
          ]),
        ),
      ]),
    ),
    (
      "plan-invalid-op-enum",
      j_obj([
        ("name", j_str("agentic_propose")),
        (
          "arguments",
          j_obj([
            ("repo", j_str(repo)),
            (
              "plan",
              j_obj([("operations", j_arr([j_obj([("op", j_str("BogusOp"))])]))]),
            ),
          ]),
        ),
      ]),
    ),
    // additionalProperties: false & missing required property
    (
      "additional-prop",
      j_obj([
        ("name", j_str("agentic_lock")),
        (
          "arguments",
          j_obj([("repo", j_str(repo)), ("unexpected_extra_arg", j_bool(true))]),
        ),
      ]),
    ),
    (
      "missing-required",
      j_obj([
        ("name", j_str("agentic_commit")),
        ("arguments", j_obj([("repo", j_str(repo))])),
      ]),
    ),
  ]

  for pair in bad_tool_calls {
    let (label, bad_call) = pair
    let (st_b, _, err_b) = http_rpc(
      port,
      "tools/call",
      params=Some(bad_call),
      auth_token=Some(publisher_tok),
    )
    check(
      counters,
      st_b == 400 && j_err_code(err_b, "p1-09-\{label}") == -32602,
      "P1-09 \{label}: expected 400/-32602, got HTTP \{st_b}: \{err_b.stringify()}",
    )
  }

  // Verify JSON Schema validation runs BEFORE RBAC authorization (read_only principal sending
  // malformed mutating tool arguments gets 400/-32602, NOT 403)
  let (st_pre_rbac, _, err_pre_rbac) = http_rpc(
    port,
    "tools/call",
    params=Some(
      j_obj([
        ("name", j_str("agentic_propose")),
        ("arguments", j_obj([("repo", j_str(repo)), ("plan", j_obj([]))])),
      ]),
    ),
    auth_token=Some(reader_tok),
  )
  check(
    counters,
    st_pre_rbac == 400 && j_err_code(err_pre_rbac, "p1-09-before-rbac") == -32602,
    "P1-09 schema-before-RBAC: expected 400/-32602, got HTTP \{st_pre_rbac}: \{err_pre_rbac.stringify()}",
  )

  let (st_btg, _, err_btg) = http_rpc(
    port,
    "tasks/get",
    params=Some(j_obj([("taskId", j_int(12345)), ("repo", j_str(repo))])),
    auth_token=Some(publisher_tok),
  )
  check(
    counters,
    st_btg == 400 && j_err_code(err_btg, "p1-09-tasks-get") == -32602,
    "P1-09 tasks/get bad taskId: expected 400/-32602, got \{st_btg}",
  )

  let (st_btu, _, err_btu) = http_rpc(
    port,
    "tasks/update",
    params=Some(
      j_obj([
        ("taskId", j_str(task_id)),
        ("action", j_str("invalid_action")),
        ("repo", j_str(repo)),
      ]),
    ),
    auth_token=Some(publisher_tok),
  )
  check(
    counters,
    st_btu == 400 && j_err_code(err_btu, "p1-09-tasks-update") == -32602,
    "P1-09 tasks/update bad action: expected 400/-32602, got \{st_btu}",
  )

  let total_bad = bad_tool_calls.length() + 3
  counters.groups_passed = counters.groups_passed + 1
  println(
    "[PASS] P1-09 strict JSON Schema argument validation rejected all \{total_bad} malformed requests (400/-32602)",
  )
}

///|
fn test_rbac_and_schema_validation(
  counters : SuiteCounters,
  mcp_bin : String,
  repo : String,
  run_dir : String,
) -> Unit raise TestFail {
  let reader_tok = "selune-reader-token-r2d"
  let publisher_tok = "selune-publisher-token-r2d"
  let other_tok = "selune-other-repo-token-r2d"

  let other_repo = run_dir + "/mcp_other_allowed_repo"
  unwrap_res(mkdir_p(other_repo, mode=0o755))
  let other_repo_real = unwrap_res(realpath_of(other_repo))

  let policy_path = run_dir + "/mcp_rbac_policy.json"
  let policy_doc = j_obj([
    (
      "principals",
      j_arr([
        j_obj([
          ("id", j_str("ci-reader")),
          ("token", j_str(reader_tok)),
          ("repos", j_obj([(repo, j_str("read_only"))])),
        ]),
        j_obj([
          ("id", j_str("release-publisher")),
          ("token", j_str(publisher_tok)),
          (
            "repos",
            j_obj([
              (repo, j_str("publisher")),
              (other_repo_real, j_str("read_only")),
            ]),
          ),
        ]),
        j_obj([
          ("id", j_str("other-repo-publisher")),
          ("token", j_str(other_tok)),
          ("repos", j_obj([(other_repo_real, j_str("publisher"))])),
        ]),
      ]),
    ),
  ])
  write_text_file(policy_path, policy_doc.stringify(indent=2))

  let port = unwrap_res(free_port())
  let log_path = run_dir + "/replica-RBAC.log"
  let pid = unwrap_res(
    spawn_bg(
      [
        mcp_bin, "--transport", "http", "--host", "127.0.0.1", "--port",
        port.to_string(), "--repo", repo, "--allow-repo", repo, "--allow-repo",
        other_repo_real, "--auth-policy", policy_path, "--instance-id",
        "replica-RBAC",
      ],
      log_path=log_path,
    ),
  )

  let body_res : Result[Unit, TestFail] = try {
    run_rbac_and_schema_body(
      counters, port, pid, log_path, repo, other_repo_real, reader_tok,
      publisher_tok, other_tok,
    )
    Ok(())
  } catch {
    e => Err(e)
  }

  stop_bg(pid)
  unlink_path(policy_path)
  let _ = rmtree(other_repo_real)
  match body_res {
    Ok(_) => ()
    Err(e) => raise e
  }
}

///|
fn run_all(
  counters : SuiteCounters,
  platform_root : String,
  run_dir : String,
) -> Unit raise TestFail {
  let mcp_bin = locate_mcp_server_bin(platform_root)
  ensure_mcp_helper_binaries(platform_root)
  let repo = setup_repo(platform_root, run_dir)
  test_stdio(counters, mcp_bin, repo)
  test_read_only_no_landing_recovery_or_mutation(counters, platform_root, mcp_bin, run_dir)
  test_non_loopback_requires_auth(counters, mcp_bin, repo)
  test_http_multi_replica(counters, platform_root, mcp_bin, repo, run_dir)
  test_rbac_and_schema_validation(counters, mcp_bin, repo, run_dir)
}

///|
fn main {
  let counters : SuiteCounters = { groups_passed: 0, checks_passed: 0 }
  let platform_root = try {
    locate_platform_root()
  } catch {
    TestFail(msg) => {
      println("[FAIL] " + msg)
      @env.exit(1)
      ""
    }
  }
  let run_dir = try {
    create_unique_run_dir()
  } catch {
    TestFail(msg) => {
      println("[FAIL] " + msg)
      @env.exit(1)
      ""
    }
  }
  let res : Result[Unit, TestFail] = try {
    run_all(counters, platform_root, run_dir)
    Ok(())
  } catch {
    e => Err(e)
  }
  // Unconditionally clean up entire temp run directory (including any RO subdirs & symlinks safely)
  let _ = chmod_path(run_dir + "/mcp_ro_scratch", 0o700)
  let _ = rmtree(run_dir)
  match res {
    Ok(_) =>
      println(
        "\nALL HARDENED STATELESS MCP 2026-07-28 INTEGRATION TESTS PASSED! (\{counters.groups_passed} groups, \{counters.checks_passed} assertions)",
      )
    Err(TestFail(msg)) => {
      println("\n[FAIL] " + msg)
      @env.exit(1)
    }
  }
}
