///|
/// Pure MoonBit MCP 2026-07-28 JSON-RPC 2.0 dispatcher, tool execution bridge
/// (`agentic` CLI + trusted `wiki-tool` incl. `agentic_wiki_sim_show`),
/// and atomic `.agentic/` task cancellation (`atomic_agentic_state_v1`).

///|
struct HttpMeta {
  protocol_version : String
  mcp_method : String?
  mcp_name : String?
  traceparent : String?
  principal : AuthPrincipal
}

///|
enum RpcOutcome {
  NoResponse
  Response(Int, Json)
}

///|
struct AgenticRunResult {
  ok : Bool
  data : Json
}

///|
fn jsonrpc_ok(id : Json, result : Json) -> Json {
  j_obj([("jsonrpc", j_str("2.0")), ("id", id), ("result", result)])
}

///|
fn jsonrpc_err(id : Json, code : Int, message : String) -> Json {
  j_obj([
    ("jsonrpc", j_str("2.0")),
    ("id", id),
    ("error", j_obj([("code", j_int(code)), ("message", j_str(message))])),
  ])
}

///|
fn run_agentic(
  agentic_bin : String,
  cli_args : Array[String],
  traceparent : String?,
  timeout_ms : Int64,
) -> AgenticRunResult {
  let argv : Array[String] = [agentic_bin]
  for a in cli_args {
    argv.push(a)
  }
  let env : Array[String] = []
  match traceparent {
    Some(tp) => if tp.length() > 0 { env.push("TRACEPARENT=" + tp) }
    None => ()
  }
  match srv_exec(
    argv,
    env=env,
    clear_env=false,
    timeout_ms=timeout_ms,
    stdout_cap=16 * 1024 * 1024,
    stderr_cap=1024 * 1024,
  ) {
    Err(spawn_err) => { ok: false, data: j_obj([("error", j_str(spawn_err))]) }
    Ok(res) => {
      let raw = trim_ascii(res.stdout)
      let parsed : Json? = if raw.length() > 0 {
        let p : Json? = try {
          Some(@json.parse(raw))
        } catch {
          _ => Some(j_obj([("raw_output", j_str(raw))]))
        }
        p
      } else {
        None
      }
      if res.timed_out || res.exit_code != 0 {
        let err_data = match parsed {
          Some(d) => d
          None => {
            let msg = trim_ascii(res.stderr)
            let shown = if res.timed_out {
              "agentic timed out"
            } else if msg.length() > 0 {
              msg
            } else {
              "agentic failed"
            }
            j_obj([("error", j_str(shown))])
          }
        }
        { ok: false, data: err_data }
      } else {
        { ok: true, data: match parsed { Some(d) => d; None => j_obj([]) } }
      }
    }
  }
}

///|
fn exec_trusted_wiki_tool(
  wiki_tool_bin : String,
  cli_args : Array[String],
  repo : String,
  timeout_ms : Int64,
) -> (Bool, String, String) {
  let argv : Array[String] = [wiki_tool_bin]
  for a in cli_args {
    argv.push(a)
  }
  let envs = @env.get_env_vars()
  let path_env = match envs.get("PATH") {
    Some(v) => if v.length() > 0 { v } else { "/usr/local/bin:/usr/bin:/bin" }
    None => "/usr/local/bin:/usr/bin:/bin"
  }
  let home_env = match envs.get("HOME") {
    Some(v) => v
    None => ""
  }
  let clean_env = [
    "PATH=" + path_env,
    "HOME=" + home_env,
    "LC_ALL=C",
    "TZ=UTC",
  ]
  match srv_exec(
    argv,
    cwd=repo,
    env=clean_env,
    clear_env=true,
    timeout_ms=timeout_ms,
    stdout_cap=4 * 1024 * 1024,
    stderr_cap=512 * 1024,
  ) {
    Err(e) => (false, "", e)
    Ok(r) => (!r.timed_out && r.exit_code == 0, r.stdout, r.stderr)
  }
}

///|
struct WikiIndexEntry {
  title : String
  rel_path : String
  summary : String
  section : String
}

///|
fn strip_trailing_paren_count(s : String) -> String {
  let t = trim_ascii(s)
  if !t.has_suffix(")") {
    return t
  }
  let mut lp = t.length() - 2
  let mut digits = 0
  while lp >= 0 {
    let c = t[lp].to_int()
    if c >= 48 && c <= 57 {
      digits = digits + 1
      lp = lp - 1
    } else {
      break
    }
  }
  if digits > 0 && lp >= 0 && t[lp].to_int() == 40 {
    trim_ascii(str_slice(t, 0, lp))
  } else {
    t
  }
}

///|
fn parse_wiki_index_markdown(index_text : String) -> Array[WikiIndexEntry] {
  let entries : Array[WikiIndexEntry] = []
  let mut section = "overview"
  for raw_line in split_char(index_text, 10) {
    let line = trim_ascii(raw_line)
    if line.has_prefix("## ") {
      let heading = to_lower_ascii(trim_ascii(str_slice(line, 3, line.length())))
      section = strip_trailing_paren_count(heading)
      continue
    }
    if line.has_prefix("- [") {
      let mut mid = -1
      for i = 3; i + 1 < line.length(); i = i + 1 {
        if line[i].to_int() == 93 && line[i + 1].to_int() == 40 {
          mid = i
          break
        }
      }
      if mid > 3 {
        let close = str_index_of_char(line, 41, from=mid + 2)
        if close > mid + 2 {
          let title = trim_ascii(str_slice(line, 3, mid))
          let rel_path = trim_ascii(str_slice(line, mid + 2, close))
          let rest = str_slice(line, close + 1, line.length())
          if rest.length() == 0 {
            entries.push({ title, rel_path, summary: "", section })
          } else if rest.has_prefix(":") {
            let summary = trim_ascii(str_slice(rest, 1, rest.length()))
            entries.push({ title, rel_path, summary, section })
          }
        }
      }
    }
  }
  entries
}

///|
fn parse_json_opt(raw : String) -> Json? {
  let t = trim_ascii(raw)
  if t.length() == 0 {
    return None
  }
  try {
    Some(@json.parse(t))
  } catch {
    _ => None
  }
}

///|
fn handle_wiki_index_tool(
  opts : ServerOpts,
  repo : String,
  wiki_root : String,
) -> Json {
  let unavailable = j_obj([
    ("status", j_str("unavailable")),
    ("provenance", j_str("llm_wiki_compiled")),
    ("engine", j_str("wiki-tool")),
    ("commit_path_affected", j_bool(false)),
    ("source_wins", j_bool(true)),
    ("repo", j_str(repo)),
    ("page_count", j_int(0)),
    ("sections", j_obj([])),
    ("entries", j_arr([])),
    (
      "sim",
      j_obj([
        ("present", j_bool(false)),
        ("entries", j_int(0)),
        ("open_warnings", j_arr([])),
      ]),
    ),
  ])
  let (in_repo, _) = is_within_root(wiki_root, [repo])
  if !srv_path_exists(wiki_root) || !in_repo || !srv_path_exists(opts.wiki_tool_bin) {
    return unavailable
  }
  let (idx_ok, idx_out, _) = exec_trusted_wiki_tool(
    opts.wiki_tool_bin,
    ["index", "--root", wiki_root],
    repo,
    opts.exec_timeout_ms,
  )
  if !idx_ok || trim_ascii(idx_out).length() == 0 {
    return unavailable
  }
  let (_, status_out, _) = exec_trusted_wiki_tool(
    opts.wiki_tool_bin,
    ["status", "--root", wiki_root, "--json"],
    repo,
    opts.exec_timeout_ms,
  )
  let (_, sim_out, _) = exec_trusted_wiki_tool(
    opts.wiki_tool_bin,
    ["sim", "status", "--root", wiki_root, "--json"],
    repo,
    opts.exec_timeout_ms,
  )
  let parsed_entries = parse_wiki_index_markdown(idx_out)
  let sec_counts : Map[String, Int] = Map([])
  let entries_json : Array[Json] = []
  for e in parsed_entries {
    let prev = match sec_counts.get(e.section) { Some(c) => c; None => 0 }
    sec_counts[e.section] = prev + 1
    entries_json.push(
      j_obj([
        ("title", j_str(e.title)),
        ("rel_path", j_str(e.rel_path)),
        ("summary", j_str(e.summary)),
        ("section", j_str(e.section)),
      ]),
    )
  }
  let sec_json_map : Map[String, Json] = Map([])
  for pair in sec_counts {
    let (k, v) = pair
    sec_json_map[k] = j_int(v)
  }
  let status_obj = parse_json_opt(status_out)
  let sim_obj = parse_json_opt(sim_out)
  let sim_entries = match sim_obj {
    Some(so) =>
      match j_get_int(so, "entries") {
        Some(n) => n
        None =>
          match status_obj {
            Some(sto) => match j_get_int(sto, "sim_entries") { Some(n2) => n2; None => 0 }
            None => 0
          }
      }
    None =>
      match status_obj {
        Some(sto) => match j_get_int(sto, "sim_entries") { Some(n2) => n2; None => 0 }
        None => 0
      }
  }
  let sim_path = path_join(wiki_root, "SIM.md")
  let (sim_in_root, _) = is_within_root(sim_path, [wiki_root])
  let sim_present = sim_entries > 0 || (sim_in_root && srv_path_exists(sim_path))
  let open_warnings : Array[Json] = []
  match sim_obj {
    Some(so) =>
      match j_get(so, "lint") {
        Some(lint_obj) =>
          match j_get_arr(lint_obj, "warnings") {
            Some(ws) => {
              let lim = if ws.length() < 12 { ws.length() } else { 12 }
              for i = 0; i < lim; i = i + 1 {
                open_warnings.push(ws[i])
              }
            }
            None => ()
          }
        None => ()
      }
    None => ()
  }
  let log_entries = match status_obj {
    Some(sto) => match j_get_int(sto, "log_entries") { Some(n) => n; None => 0 }
    None => 0
  }
  let lint_status = match status_obj {
    Some(sto) => match j_get_str(sto, "status") { Some(s) => s; None => "unknown" }
    None => "unknown"
  }
  let sim_open = match sim_obj {
    Some(so) => match j_get_int(so, "open") { Some(n) => n; None => 0 }
    None => 0
  }
  let sim_regressed = match sim_obj {
    Some(so) => match j_get_int(so, "regressed") { Some(n) => n; None => 0 }
    None => 0
  }
  let sim_fixed = match sim_obj {
    Some(so) => match j_get_int(so, "fixed") { Some(n) => n; None => 0 }
    None => 0
  }
  j_obj([
    ("status", j_str("ok")),
    ("provenance", j_str("llm_wiki_compiled")),
    ("engine", j_str("wiki-tool")),
    ("commit_path_affected", j_bool(false)),
    ("source_wins", j_bool(true)),
    ("repo", j_str(repo)),
    ("page_count", j_int(parsed_entries.length())),
    ("log_entries", j_int(log_entries)),
    ("lint_status", j_str(lint_status)),
    ("sections", Json::object(sec_json_map)),
    ("entries", j_arr(entries_json)),
    (
      "sim",
      j_obj([
        ("present", j_bool(sim_present)),
        ("entries", j_int(sim_entries)),
        ("open", j_int(sim_open)),
        ("regressed", j_int(sim_regressed)),
        ("fixed", j_int(sim_fixed)),
        ("open_warnings", j_arr(open_warnings)),
      ]),
    ),
  ])
}

///|
fn handle_wiki_lint_tool(
  opts : ServerOpts,
  repo : String,
  wiki_root : String,
) -> Json {
  let (in_repo, _) = is_within_root(wiki_root, [repo])
  if !srv_path_exists(wiki_root) || !in_repo {
    return j_obj([
      ("status", j_str("unavailable")),
      ("ok", j_bool(false)),
      ("read_only", j_bool(true)),
      ("provenance", j_str("llm_wiki_compiled")),
      ("engine", j_str("wiki-tool")),
      ("commit_path_affected", j_bool(false)),
      ("source_wins", j_bool(true)),
      ("reason", j_str("llm-wiki directory not present")),
    ])
  }
  if !srv_path_exists(opts.wiki_tool_bin) {
    return j_obj([
      ("status", j_str("unavailable")),
      ("ok", j_bool(false)),
      ("read_only", j_bool(true)),
      ("provenance", j_str("llm_wiki_compiled")),
      ("engine", j_str("wiki-tool")),
      ("commit_path_affected", j_bool(false)),
      ("source_wins", j_bool(true)),
      ("reason", j_str("trusted server wiki-tool binary not present")),
    ])
  }
  let (ok, stdout, stderr) = exec_trusted_wiki_tool(
    opts.wiki_tool_bin,
    ["lint", "--root", wiki_root, "--json"],
    repo,
    opts.exec_timeout_ms,
  )
  let report = match parse_json_opt(stdout) {
    Some(Object(_) as o) => o
    _ => {
      let msg = if trim_ascii(stderr).length() > 0 {
        trim_ascii(stderr)
      } else if trim_ascii(stdout).length() > 0 {
        trim_ascii(stdout)
      } else {
        "wiki-tool lint failed"
      }
      return j_obj([
        ("status", j_str("error")),
        ("ok", j_bool(false)),
        ("read_only", j_bool(true)),
        ("provenance", j_str("llm_wiki_compiled")),
        ("engine", j_str("wiki-tool")),
        ("commit_path_affected", j_bool(false)),
        ("source_wins", j_bool(true)),
        ("error", j_str(msg)),
      ])
    }
  }
  let mut failure_count = 0
  let failing_categories : Array[Json] = []
  let mut orphan_count = 0
  match report {
    Object(rm) =>
      for pair in rm {
        let (k, v) = pair
        if k == "orphans" {
          match v {
            Array(a) => orphan_count = a.length()
            _ => ()
          }
          continue
        }
        match v {
          Array(a) =>
            if a.length() > 0 {
              failure_count = failure_count + a.length()
              failing_categories.push(j_str(k))
            }
          _ => ()
        }
      }
    _ => ()
  }
  let passed = failure_count == 0 && ok
  j_obj([
    ("status", j_str(if passed { "pass" } else { "fail" })),
    ("ok", j_bool(passed)),
    ("read_only", j_bool(true)),
    ("provenance", j_str("llm_wiki_compiled")),
    ("engine", j_str("wiki-tool")),
    ("commit_path_affected", j_bool(false)),
    ("source_wins", j_bool(true)),
    ("failure_count", j_int(failure_count)),
    ("failing_categories", j_arr(failing_categories)),
    ("orphan_count", j_int(orphan_count)),
    ("report", report),
  ])
}

///|
fn clamp_int(v : Int, lo : Int, hi : Int) -> Int {
  if v < lo { lo } else if v > hi { hi } else { v }
}

///|
fn handle_wiki_query_tool(
  opts : ServerOpts,
  repo : String,
  wiki_root : String,
  args : Json,
) -> Json {
  let query = trim_ascii(match j_get_str(args, "query") { Some(s) => s; None => "" })
  let max_hits = clamp_int(
    match j_get_int(args, "max_hits") { Some(n) => n; None => 8 },
    1,
    20,
  )
  let token_budget = clamp_int(
    match j_get_int(args, "max_tokens") { Some(n) => n; None => 2500 },
    256,
    12000,
  )
  let section_filter : String? = match j_get_str(args, "section") {
    Some(s) => {
      let t = to_lower_ascii(trim_ascii(s))
      if t.length() > 0 { Some(t) } else { None }
    }
    None => None
  }
  let unavailable = j_obj([
    ("status", j_str("unavailable")),
    ("provenance", j_str("llm_wiki_compiled")),
    ("engine", j_str("wiki-tool")),
    ("commit_path_affected", j_bool(false)),
    ("source_wins", j_bool(true)),
    ("query", j_str(query)),
    ("total_hits", j_int(0)),
    ("returned_hits", j_int(0)),
    ("estimated_tokens", j_int(32)),
    ("token_budget", j_int(token_budget)),
    ("hits", j_arr([])),
    ("sim_matches", j_arr([])),
  ])
  let (in_repo, _) = is_within_root(wiki_root, [repo])
  if !srv_path_exists(wiki_root) || !in_repo || !srv_path_exists(opts.wiki_tool_bin) {
    return unavailable
  }
  let fetch_hits = match section_filter {
    Some(_) => if max_hits * 4 > 40 { max_hits * 4 } else { 40 }
    None => max_hits
  }
  let safe_query_arg = if query.has_prefix("-") { " " + query } else { query }
  let (_, stdout, _) = exec_trusted_wiki_tool(
    opts.wiki_tool_bin,
    [
      "query",
      "--root",
      wiki_root,
      "--max-hits",
      fetch_hits.to_string(),
      "--json",
      safe_query_arg,
    ],
    repo,
    opts.exec_timeout_ms,
  )
  let parsed = match parse_json_opt(stdout) {
    Some(Object(_) as o) => o
    _ => return unavailable
  }
  if j_get_str(parsed, "status") == Some("unavailable") {
    return unavailable
  }
  let raw_hits = match j_get_arr(parsed, "hits") { Some(a) => a; None => [] }
  let filtered_hits : Array[Json] = []
  for h in raw_hits {
    match section_filter {
      None => filtered_hits.push(h)
      Some(sf) => {
        let hs = to_lower_ascii(
          match j_get_str(h, "section") { Some(s) => s; None => "" },
        )
        if hs == sf {
          filtered_hits.push(h)
        }
      }
    }
  }
  let sim_matches : Array[Json] = []
  match j_get_arr(parsed, "sim_matches") {
    Some(sm) => {
      let lim = if sm.length() < 6 { sm.length() } else { 6 }
      for i = 0; i < lim; i = i + 1 {
        sim_matches.push(sm[i])
      }
    }
    None => ()
  }
  let bounded_hits : Array[Json] = []
  let base_chars = j_obj([
    ("query", j_str(query)),
    ("sim_matches", j_arr(sim_matches)),
  ]).stringify().length()
  let mut used_chars = base_chars + 160
  let take_lim = if filtered_hits.length() < max_hits {
    filtered_hits.length()
  } else {
    max_hits
  }
  for i = 0; i < take_lim; i = i + 1 {
    let hit = filtered_hits[i]
    let cost = hit.stringify().length()
    let est = (used_chars + cost + 3) / 4
    if est > token_budget && bounded_hits.length() > 0 {
      break
    }
    used_chars = used_chars + cost
    bounded_hits.push(hit)
  }
  let out_status = match j_get_str(parsed, "status") { Some(s) => s; None => "ok" }
  let out_prov = match j_get_str(parsed, "provenance") {
    Some(s) => s
    None => "llm_wiki_compiled"
  }
  let out_src_wins = match j_get_bool(parsed, "source_wins") {
    Some(b) => b
    None => true
  }
  let out_query = match j_get_str(parsed, "query") { Some(s) => s; None => query }
  j_obj([
    ("status", j_str(out_status)),
    ("provenance", j_str(out_prov)),
    ("engine", j_str("wiki-tool")),
    ("commit_path_affected", j_bool(false)),
    ("source_wins", j_bool(out_src_wins)),
    ("repo", j_str(repo)),
    ("query", j_str(out_query)),
    ("total_hits", j_int(filtered_hits.length())),
    ("returned_hits", j_int(bounded_hits.length())),
    ("estimated_tokens", j_int((used_chars + 3) / 4)),
    ("token_budget", j_int(token_budget)),
    ("hits", j_arr(bounded_hits)),
    ("sim_matches", j_arr(sim_matches)),
  ])
}

///|
/// Read-only full-record SIM memory reader delegating to
/// `llm-wiki/tools/wiki-tool sim show --all --json` (or by `id`) for Part 3 Gap S17.
fn handle_wiki_sim_show_tool(
  opts : ServerOpts,
  repo : String,
  wiki_root : String,
  args : Json,
) -> Json {
  let unavailable = j_obj([
    ("status", j_str("unavailable")),
    ("provenance", j_str("sim_memory")),
    ("engine", j_str("wiki-tool")),
    ("read_only", j_bool(true)),
    ("commit_path_affected", j_bool(false)),
    ("source_wins", j_bool(true)),
    ("truncated", j_bool(false)),
    ("repo", j_str(repo)),
    ("entries_count", j_int(0)),
    ("entries", j_arr([])),
  ])
  let (in_repo, _) = is_within_root(wiki_root, [repo])
  if !srv_path_exists(wiki_root) || !in_repo || !srv_path_exists(opts.wiki_tool_bin) {
    return unavailable
  }
  match j_get_str(args, "id") {
    Some(raw_id) => {
      let id = trim_ascii(raw_id)
      if id.length() == 0 || id.has_prefix("-") {
        return j_obj([
          ("status", j_str("not_found")),
          ("provenance", j_str("sim_memory")),
          ("engine", j_str("wiki-tool")),
          ("read_only", j_bool(true)),
          ("commit_path_affected", j_bool(false)),
          ("source_wins", j_bool(true)),
          ("truncated", j_bool(false)),
          ("repo", j_str(repo)),
          ("entries_count", j_int(0)),
          ("entries", j_arr([])),
          ("error", j_str("Invalid SIM entry id")),
        ])
      }
      let (ok, stdout, stderr) = exec_trusted_wiki_tool(
        opts.wiki_tool_bin,
        ["sim", "show", id, "--root", wiki_root, "--json"],
        repo,
        opts.exec_timeout_ms,
      )
      if !ok {
        return j_obj([
          ("status", j_str("not_found")),
          ("provenance", j_str("sim_memory")),
          ("engine", j_str("wiki-tool")),
          ("read_only", j_bool(true)),
          ("commit_path_affected", j_bool(false)),
          ("source_wins", j_bool(true)),
          ("truncated", j_bool(false)),
          ("repo", j_str(repo)),
          ("entries_count", j_int(0)),
          ("entries", j_arr([])),
          ("error", j_str(trim_ascii(stderr))),
        ])
      }
      match parse_json_opt(stdout) {
        Some(Object(_) as entry_obj) =>
          j_obj([
            ("status", j_str("ok")),
            ("provenance", j_str("sim_memory")),
            ("engine", j_str("wiki-tool")),
            ("read_only", j_bool(true)),
            ("commit_path_affected", j_bool(false)),
            ("source_wins", j_bool(true)),
            ("truncated", j_bool(false)),
            ("repo", j_str(repo)),
            ("entries_count", j_int(1)),
            ("entry", entry_obj),
            ("entries", j_arr([entry_obj])),
          ])
        _ => unavailable
      }
    }
    None => {
      let (ok, stdout, _) = exec_trusted_wiki_tool(
        opts.wiki_tool_bin,
        ["sim", "show", "--root", wiki_root, "--all", "--json"],
        repo,
        opts.exec_timeout_ms,
      )
      if !ok {
        return unavailable
      }
      match parse_json_opt(stdout) {
        Some(Array(entries)) =>
          j_obj([
            ("status", j_str("ok")),
            ("provenance", j_str("sim_memory")),
            ("engine", j_str("wiki-tool")),
            ("read_only", j_bool(true)),
            ("commit_path_affected", j_bool(false)),
            ("source_wins", j_bool(true)),
            ("truncated", j_bool(false)),
            ("repo", j_str(repo)),
            ("entries_count", j_int(entries.length())),
            ("entries", j_arr(entries)),
          ])
        _ => unavailable
      }
    }
  }
}

///|
fn execute_tool_call(
  opts : ServerOpts,
  tool_name : String,
  raw_args : Json?,
  traceparent : String?,
  principal : AuthPrincipal?,
) -> Result[Json, RpcError] {
  match @mcp.find_tool(tool_name) {
    None =>
      return Err({
        http_status: 400,
        code: @mcp.MCP_ERR_INVALID_PARAMS,
        message: "Unknown tool: \{tool_name}",
      })
    Some(_) => ()
  }
  let args = match raw_args {
    None => j_obj([])
    Some(Object(_) as o) => o
    Some(_) =>
      return Err({
        http_status: 400,
        code: @mcp.MCP_ERR_INVALID_PARAMS,
        message: "Invalid arguments for \{tool_name}: expected JSON object",
      })
  }
  // Full recursive JSON Schema validation BEFORE RBAC authorization and dispatch (P1-09)
  match input_schema_for_tool(tool_name) {
    Some(schema) =>
      match validate_against_schema(args, schema, "arguments") {
        Some(schema_err) =>
          return Err({
            http_status: 400,
            code: @mcp.MCP_ERR_INVALID_PARAMS,
            message: "\{schema_err} (\{tool_name})",
          })
        None => ()
      }
    None => ()
  }
  // Strictly authorize repository root + per-principal RBAC BEFORE dispatch (P0-13)
  let authz = match authorize_principal_operation(
    principal,
    opts,
    j_get_str(args, "repo"),
    "tools/call",
    Some(tool_name),
    args,
  ) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  let repo = authz.repo
  let principal_allowed_roots = if authz.grant_root == "*" {
    opts.allow_repos
  } else {
    [authz.grant_root]
  }
  for path_key in ["plan_path", "knowledge_dir", "out", "out_pb"] {
    match j_get_str(args, path_key) {
      Some(pv) =>
        if pv.length() > 0 {
          let candidate = if pv.has_prefix("/") { pv } else { path_join(repo, pv) }
          let pchk = match authorize_path_arg(path_key, Some(candidate), opts.allow_repos) {
            Ok(Some(r)) => r
            Ok(None) => candidate
            Err(e) => return Err(e)
          }
          match authorize_path_arg(path_key, Some(pchk), principal_allowed_roots) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
      None => ()
    }
  }
  let role_str = @mcp.role_to_string(authz.role)

  // Strictly read-only, repo-confined llm-wiki/ & SIM tools
  if tool_name == "agentic_wiki_index" ||
    tool_name == "agentic_wiki_lint" ||
    tool_name == "agentic_wiki_query" ||
    tool_name == "agentic_wiki_sim_show" {
    let wiki_root = match resolve_confined_wiki_root(repo, opts, j_get_str(args, "wiki_dir")) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    let data = if tool_name == "agentic_wiki_index" {
      handle_wiki_index_tool(opts, repo, wiki_root)
    } else if tool_name == "agentic_wiki_lint" {
      handle_wiki_lint_tool(opts, repo, wiki_root)
    } else if tool_name == "agentic_wiki_query" {
      handle_wiki_query_tool(opts, repo, wiki_root, args)
    } else {
      handle_wiki_sim_show_tool(opts, repo, wiki_root, args)
    }
    let tp_json = match traceparent { Some(s) => j_str(s); None => j_null() }
    return Ok(
      j_obj([
        (
          "content",
          j_arr([j_obj([("type", j_str("text")), ("text", j_str(data.stringify(indent=2)))])]),
        ),
        ("structuredContent", data),
        ("isError", j_bool(false)),
        (
          "_meta",
          j_obj([
            ("instanceId", j_str(opts.instance_id)),
            ("stateless", j_bool(true)),
            ("traceparent", tp_json),
            ("principal", j_str(authz.principal.mcp.id)),
            ("role", j_str(role_str)),
          ]),
        ),
      ]),
    )
  }

  let cli_args : Array[String] = ["--repo", repo]
  if authz.role == @mcp.ReadOnly {
    cli_args.push("--read-only")
  }
  match traceparent {
    Some(tp) =>
      if tp.length() > 0 {
        cli_args.push("--traceparent")
        cli_args.push(tp)
      }
    None => ()
  }
  let mut temp_scratch : TempScratch? = None

  match tool_name {
    "agentic_lock" => cli_args.push("lock")
    "agentic_publish" => {
      cli_args.push("publish")
      match j_get_str(args, "revision") {
        Some(v) => { cli_args.push("--revision"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "knowledge_dir") {
        Some(v) => { cli_args.push("--knowledge-dir"); cli_args.push(v) }
        None => ()
      }
      if j_get_bool(args, "knowledge_stale") == Some(true) {
        cli_args.push("--knowledge-stale")
      }
    }
    "agentic_find" => {
      cli_args.push("find")
      match j_get_str(args, "revision") {
        Some(v) => { cli_args.push("--revision"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "name") {
        Some(v) => { cli_args.push("--name"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "type") {
        Some(v) => { cli_args.push("--type"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "package") {
        Some(v) => { cli_args.push("--package"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "kind") {
        Some(v) => { cli_args.push("--kind"); cli_args.push(v) }
        None => ()
      }
    }
    "agentic_deps" | "agentic_dependents" | "agentic_impact" => {
      let sub = str_slice(tool_name, 8, tool_name.length())
      cli_args.push(sub)
      cli_args.push("--def")
      cli_args.push(match j_get_str(args, "def") { Some(v) => v; None => "" })
      match j_get_str(args, "revision") {
        Some(v) => { cli_args.push("--revision"); cli_args.push(v) }
        None => ()
      }
      match j_get_int(args, "depth") {
        Some(v) => { cli_args.push("--depth"); cli_args.push(v.to_string()) }
        None => ()
      }
    }
    "agentic_evidence" => {
      cli_args.push("evidence")
      cli_args.push("--subject")
      cli_args.push(match j_get_str(args, "subject") { Some(v) => v; None => "" })
    }
    "agentic_context_build" => {
      cli_args.push("context")
      cli_args.push("build")
      cli_args.push("--task")
      cli_args.push(match j_get_str(args, "task") { Some(v) => v; None => "" })
      match j_get_str(args, "revision") {
        Some(v) => { cli_args.push("--revision"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "target") {
        Some(v) => { cli_args.push("--target"); cli_args.push(v) }
        None => ()
      }
      match j_get_int(args, "max_depth") {
        Some(v) => { cli_args.push("--max-depth"); cli_args.push(v.to_string()) }
        None => ()
      }
      match j_get_int(args, "max_entities") {
        Some(v) => { cli_args.push("--max-entities"); cli_args.push(v.to_string()) }
        None => ()
      }
      match j_get_int(args, "token_budget") {
        Some(v) => { cli_args.push("--token-budget"); cli_args.push(v.to_string()) }
        None => ()
      }
      if j_get_bool(args, "include_knowledge") == Some(true) {
        cli_args.push("--include-knowledge")
      }
      match j_get_str(args, "knowledge_dir") {
        Some(v) => { cli_args.push("--knowledge-dir"); cli_args.push(v) }
        None => ()
      }
      if j_get_bool(args, "knowledge_stale") == Some(true) {
        cli_args.push("--knowledge-stale")
      }
    }
    "agentic_context_expand" => {
      cli_args.push("context")
      cli_args.push("expand")
      cli_args.push("--pack")
      cli_args.push(match j_get_str(args, "pack") { Some(v) => v; None => "" })
      cli_args.push("--handles")
      match j_get_arr(args, "handles") {
        Some(hs) =>
          for h in hs {
            match h {
              String(s) => cli_args.push(s)
              other => cli_args.push(other.stringify())
            }
          }
        None => ()
      }
    }
    "agentic_propose" => {
      let mut plan_path = j_get_str(args, "plan_path")
      if plan_path is None {
        match j_get(args, "plan") {
          Some(Object(_) as plan_obj) =>
            match allocate_writable_temp_file(opts, repo, "mcp-plan") {
              Err(msg) =>
                return Err({
                  http_status: 500,
                  code: -32603,
                  message: "Tool execution boundary error: \{msg}",
                })
              Ok(sc) => {
                if !srv_write_file_mode(sc.file, plan_obj.stringify(indent=2), mode=0o600) {
                  srv_rmtree(sc.dir)
                  return Err({
                    http_status: 500,
                    code: -32603,
                    message: "Tool execution boundary error: failed to write inline plan file",
                  })
                }
                temp_scratch = Some(sc)
                plan_path = Some(sc.file)
              }
            }
          _ => ()
        }
      }
      match plan_path {
        None =>
          return Err({
            http_status: 400,
            code: @mcp.MCP_ERR_INVALID_PARAMS,
            message: "agentic_propose requires plan or plan_path",
          })
        Some(pp) => {
          cli_args.push("propose")
          cli_args.push("--plan")
          cli_args.push(pp)
          match j_get_str(args, "base") {
            Some(v) => { cli_args.push("--base"); cli_args.push(v) }
            None => ()
          }
        }
      }
    }
    "agentic_validate" => {
      cli_args.push("validate")
      cli_args.push("--candidate")
      cli_args.push(match j_get_str(args, "candidate") { Some(v) => v; None => "" })
      match j_get_int(args, "timeout_s") {
        Some(v) => { cli_args.push("--timeout-s"); cli_args.push(v.to_string()) }
        None => ()
      }
      if j_get_bool(args, "inject_timeout") == Some(true) {
        cli_args.push("--inject-timeout")
      }
      if j_get_bool(args, "no_cache") == Some(true) {
        cli_args.push("--no-cache")
      }
    }
    "agentic_status" => {
      cli_args.push("status")
      cli_args.push("--handle")
      cli_args.push(match j_get_str(args, "handle") { Some(v) => v; None => "" })
    }
    "agentic_commit" => {
      cli_args.push("commit")
      cli_args.push("--candidate")
      cli_args.push(match j_get_str(args, "candidate") { Some(v) => v; None => "" })
      match j_get_arr(args, "evidence") {
        Some(evs) =>
          if evs.length() > 0 {
            cli_args.push("--evidence")
            for ev in evs {
              match ev {
                String(s) => cli_args.push(s)
                other => cli_args.push(other.stringify())
              }
            }
          }
        None => ()
      }
    }
    "agentic_revert" => {
      cli_args.push("revert")
      cli_args.push("--revision")
      cli_args.push(match j_get_str(args, "revision") { Some(v) => v; None => "" })
    }
    "agentic_export_ogs" => {
      cli_args.push("export-ogs")
      match j_get_str(args, "revision") {
        Some(v) => { cli_args.push("--revision"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "out") {
        Some(v) => { cli_args.push("--out"); cli_args.push(v) }
        None => ()
      }
    }
    "agentic_export_scip" => {
      cli_args.push("export-scip")
      match j_get_str(args, "revision") {
        Some(v) => { cli_args.push("--revision"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "out") {
        Some(v) => { cli_args.push("--out"); cli_args.push(v) }
        None => ()
      }
      match j_get_str(args, "out_pb") {
        Some(v) => { cli_args.push("--out-pb"); cli_args.push(v) }
        None => ()
      }
    }
    "agentic_metrics" => cli_args.push("metrics")
    _ => {
      match temp_scratch { Some(sc) => srv_rmtree(sc.dir); None => () }
      return Err({
        http_status: 400,
        code: @mcp.MCP_ERR_INVALID_PARAMS,
        message: "Unhandled tool: \{tool_name}",
      })
    }
  }

  let res = run_agentic(opts.agentic_bin, cli_args, traceparent, opts.exec_timeout_ms)
  match temp_scratch {
    Some(sc) => srv_rmtree(sc.dir)
    None => ()
  }
  let effective_tp : Json = match j_get_str(res.data, "traceparent") {
    Some(s) => j_str(s)
    None => match traceparent { Some(tp) => j_str(tp); None => j_null() }
  }
  let entries : Array[(String, Json)] = [
    (
      "content",
      j_arr([j_obj([("type", j_str("text")), ("text", j_str(res.data.stringify(indent=2)))])]),
    ),
    ("structuredContent", res.data),
    ("isError", j_bool(!res.ok)),
    (
      "_meta",
      j_obj([
        ("instanceId", j_str(opts.instance_id)),
        ("stateless", j_bool(true)),
        ("traceparent", effective_tp),
        ("principal", j_str(authz.principal.mcp.id)),
        ("role", j_str(role_str)),
      ]),
    ),
  ]
  if tool_name == "agentic_validate" {
    match j_get_str(res.data, "handle") {
      Some(h) => {
        let st = match j_get_str(res.data, "state") { Some(s) => s; None => "completed" }
        entries.push(
          (
            "task",
            j_obj([
              ("taskId", j_str(h)),
              ("status", j_str(st)),
              ("pollMethod", j_str("tasks/get")),
            ]),
          ),
        )
      }
      None => ()
    }
  }
  Ok(j_obj(entries))
}

///|
fn build_discover_result(opts : ServerOpts, requested_version : String?) -> Json {
  let negotiated = match requested_version {
    Some(v) =>
      if @mcp.is_supported_protocol_version(v) { v } else { @mcp.MCP_PROTOCOL_VERSION }
    None => @mcp.MCP_PROTOCOL_VERSION
  }
  j_obj([
    ("protocolVersion", j_str(negotiated)),
    ("stateless", j_bool(true)),
    (
      "serverInfo",
      j_obj([
        ("name", j_str("moonbit-agentic-platform")),
        ("version", j_str("1.0.0")),
        ("instanceId", j_str(opts.instance_id)),
      ]),
    ),
    (
      "capabilities",
      j_obj([
        (
          "tools",
          j_obj([
            ("listChanged", j_bool(false)),
            (
              "cache",
              j_obj([
                ("ttlMs", j_int(@mcp.MCP_TOOLS_LIST_TTL_MS)),
                ("cacheScope", j_str(@mcp.MCP_TOOLS_CACHE_SCOPE)),
              ]),
            ),
          ]),
        ),
      ]),
    ),
    (
      "extensions",
      j_obj([
        (
          @mcp.MCP_TASKS_EXTENSION,
          j_obj([
            ("supported", j_bool(true)),
            ("methods", j_arr([j_str("tasks/get"), j_str("tasks/update")])),
          ]),
        ),
      ]),
    ),
  ])
}

///|
fn sanitize_handle_key(raw : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < raw.length(); i = i + 1 {
    let c = raw[i].to_int()
    let ok = (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      (c >= 48 && c <= 57) ||
      c == 95 ||
      c == 46 ||
      c == 58 ||
      c == 45
    if ok {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn replace_colon_with_underscore(s : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c == 58 {
      buf.write_char('_')
    } else {
      buf.write_char(c.unsafe_to_char())
    }
  }
  buf.to_string()
}

///|
fn handle_json_rpc_single(
  opts : ServerOpts,
  msg : Json,
  http_meta : HttpMeta?,
  _pid : Int,
) -> RpcOutcome {
  let id = match j_get(msg, "id") {
    Some(v) => v
    None => j_null()
  }
  let method_name = match (j_get_str(msg, "jsonrpc"), j_get_str(msg, "method")) {
    (Some("2.0"), Some(m)) => m
    _ =>
      return Response(
        400,
        jsonrpc_err(id, -32600, "Invalid JSON-RPC 2.0 request"),
      )
  }
  let params = match j_get(msg, "params") {
    None => j_obj([])
    Some(Object(_) as o) => o
    Some(_) =>
      return Response(
        400,
        jsonrpc_err(
          id,
          @mcp.MCP_ERR_INVALID_PARAMS,
          "JSON-RPC params must be an object",
        ),
      )
  }
  let meta_tp : String? = match j_get(params, "_meta") {
    Some(Object(_) as m) => j_get_str(m, "traceparent")
    _ => None
  }
  let traceparent : String? = match http_meta {
    Some(hm) =>
      match hm.traceparent {
        Some(tp) => if tp.length() > 0 { Some(tp) } else { meta_tp }
        None => meta_tp
      }
    None => meta_tp
  }
  let principal : AuthPrincipal = match http_meta {
    Some(hm) => hm.principal
    None => opts.default_principal
  }

  // Strict MCP 2026-07-28 HTTP routing header enforcement via `@mcp.validate_http_headers`
  match http_meta {
    Some(hm) => {
      let body_tool_name = if method_name == "tools/call" {
        j_get_str(params, "name")
      } else {
        None
      }
      let hdrs : @mcp.McpHttpHeaders = {
        protocol_version: hm.protocol_version,
        mcp_method: match hm.mcp_method { Some(s) => s; None => "" },
        mcp_name: hm.mcp_name,
        traceparent: hm.traceparent,
      }
      match @mcp.validate_http_headers(hdrs, method_name, body_tool_name) {
        Ok(_) => ()
        Err(reason) =>
          return Response(
            400,
            jsonrpc_err(id, @mcp.MCP_ERR_HEADER_VALIDATION, reason),
          )
      }
    }
    None => ()
  }

  if method_name.has_prefix("notifications/") {
    return NoResponse
  }

  if method_name == "server/discover" || method_name == "initialize" {
    return Response(
      200,
      jsonrpc_ok(id, build_discover_result(opts, j_get_str(params, "protocolVersion"))),
    )
  }

  if method_name == "ping" {
    return Response(
      200,
      jsonrpc_ok(
        id,
        j_obj([
          ("stateless", j_bool(true)),
          ("instanceId", j_str(opts.instance_id)),
        ]),
      ),
    )
  }

  if method_name == "tools/list" {
    return Response(
      200,
      jsonrpc_ok(
        id,
        j_obj([
          ("tools", build_tools_list_json()),
          ("ttlMs", j_int(@mcp.MCP_TOOLS_LIST_TTL_MS)),
          ("cacheScope", j_str(@mcp.MCP_TOOLS_CACHE_SCOPE)),
        ]),
      ),
    )
  }

  if method_name == "tools/call" {
    let tool_name = match j_get_str(params, "name") {
      Some(s) =>
        if s.length() > 0 {
          s
        } else {
          return Response(
            400,
            jsonrpc_err(
              id,
              @mcp.MCP_ERR_INVALID_PARAMS,
              "tools/call requires non-empty string params.name",
            ),
          )
        }
      None =>
        return Response(
          400,
          jsonrpc_err(
            id,
            @mcp.MCP_ERR_INVALID_PARAMS,
            "tools/call requires non-empty string params.name",
          ),
        )
    }
    match execute_tool_call(
      opts,
      tool_name,
      j_get(params, "arguments"),
      traceparent,
      Some(principal),
    ) {
      Ok(res) => return Response(200, jsonrpc_ok(id, res))
      Err(e) => return Response(e.http_status, jsonrpc_err(id, e.code, e.message))
    }
  }

  // MCP 2026-07-28 Tasks Extension (`io.modelcontextprotocol/tasks`)
  if method_name == "tasks/get" {
    match validate_against_schema(params, task_get_schema(), "params") {
      Some(err) =>
        return Response(400, jsonrpc_err(id, @mcp.MCP_ERR_INVALID_PARAMS, err))
      None => ()
    }
    let task_id = match j_get_str(params, "taskId") {
      Some(s) => s
      None =>
        match j_get_str(params, "handle") {
          Some(s) => s
          None =>
            return Response(
              400,
              jsonrpc_err(
                id,
                @mcp.MCP_ERR_INVALID_PARAMS,
                "tasks/get requires params.taskId or params.handle",
              ),
            )
        }
    }
    let authz = match authorize_principal_operation(
      Some(principal),
      opts,
      j_get_str(params, "repo"),
      "tasks/get",
      None,
      params,
    ) {
      Ok(a) => a
      Err(e) => return Response(e.http_status, jsonrpc_err(id, e.code, e.message))
    }
    let cli_args : Array[String] = ["--repo", authz.repo]
    if authz.role == @mcp.ReadOnly {
      cli_args.push("--read-only")
    }
    match traceparent {
      Some(tp) =>
        if tp.length() > 0 {
          cli_args.push("--traceparent")
          cli_args.push(tp)
        }
      None => ()
    }
    cli_args.push("status")
    cli_args.push("--handle")
    cli_args.push(task_id)
    let res = run_agentic(opts.agentic_bin, cli_args, traceparent, opts.exec_timeout_ms)
    if !res.ok {
      let msg = match j_get_str(res.data, "error") {
        Some(s) => s
        None => "Task handle not found"
      }
      return Response(200, jsonrpc_err(id, -32004, msg))
    }
    let role_str = @mcp.role_to_string(authz.role)
    let out_entries : Array[(String, Json)] = [
      ("taskId", match j_get(res.data, "handle") { Some(v) => v; None => j_null() }),
      ("status", match j_get(res.data, "state") { Some(v) => v; None => j_null() }),
      ("candidate_id", match j_get(res.data, "candidate_id") { Some(v) => v; None => j_null() }),
      ("closure_digest", match j_get(res.data, "closure_digest") { Some(v) => v; None => j_null() }),
      ("integrity_gate", match j_get(res.data, "integrity_gate") { Some(v) => v; None => j_null() }),
      ("evidence", match j_get(res.data, "evidence") { Some(v) => v; None => j_null() }),
      (
        "_meta",
        j_obj([
          ("instanceId", j_str(opts.instance_id)),
          ("stateless", j_bool(true)),
          ("principal", j_str(authz.principal.mcp.id)),
          ("role", j_str(role_str)),
        ]),
      ),
    ]
    return Response(200, jsonrpc_ok(id, j_obj(out_entries)))
  }

  if method_name == "tasks/update" {
    match validate_against_schema(params, task_update_schema(), "params") {
      Some(err) =>
        return Response(400, jsonrpc_err(id, @mcp.MCP_ERR_INVALID_PARAMS, err))
      None => ()
    }
    let task_id_opt = match j_get_str(params, "taskId") {
      Some(s) => Some(s)
      None => j_get_str(params, "handle")
    }
    let action_opt = match j_get_str(params, "action") {
      Some(s) => Some(s)
      None =>
        match j_get_str(params, "status") {
          Some(s) => Some(s)
          None => j_get_str(params, "state")
        }
    }
    let task_id = match (task_id_opt, action_opt) {
      (Some(tid), Some("cancel")) | (Some(tid), Some("cancelled")) => tid
      _ =>
        return Response(
          400,
          jsonrpc_err(
            id,
            @mcp.MCP_ERR_INVALID_PARAMS,
            "tasks/update requires taskId and action='cancel' (or state='cancelled')",
          ),
        )
    }
    let authz = match authorize_principal_operation(
      Some(principal),
      opts,
      j_get_str(params, "repo"),
      "tasks/update",
      None,
      params,
    ) {
      Ok(a) => a
      Err(e) => return Response(e.http_status, jsonrpc_err(id, e.code, e.message))
    }
    let repo = authz.repo
    let handles_dir = path_join(repo, ".agentic/handles")
    let safe_task = sanitize_handle_key(task_id)
    if safe_task.length() == 0 || safe_task.contains("..") {
      return Response(
        400,
        jsonrpc_err(id, @mcp.MCP_ERR_INVALID_PARAMS, "Invalid taskId: \{task_id}"),
      )
    }
    let h_file = path_join(
      handles_dir,
      replace_colon_with_underscore(safe_task) + ".json",
    )
    let (h_ok, _h_resolved) = is_within_root(h_file, [handles_dir])
    if !h_ok {
      return Response(
        403,
        jsonrpc_err(
          id,
          @mcp.MCP_ERR_HEADER_VALIDATION,
          "Task handle path outside .agentic/handles",
        ),
      )
    }
    // Gap 73: Delegate cancellation directly through `agentic cancel` (SQLite candidate_overlays)!
    let cancel_args : Array[String] = [
      "--repo", repo, "cancel", "--handle", task_id,
    ]
    match j_get_str(params, "reason") {
      Some(r) if r.length() > 0 => {
        cancel_args.push("--reason")
        cancel_args.push(r)
      }
      _ => {
        cancel_args.push("--reason")
        cancel_args.push("mcp_tasks_update_cancel")
      }
    }
    let cancel_res = run_agentic(
      opts.agentic_bin,
      cancel_args,
      traceparent,
      opts.exec_timeout_ms,
    )
    if !cancel_res.ok {
      let err_msg = match j_get_str(cancel_res.data, "error") {
        Some(s) if s.length() > 0 => s
        _ => "agentic cancel failed for task \{task_id}"
      }
      let err_code = if err_msg.contains("not found") ||
        err_msg.contains("Not found") {
        -32004
      } else {
        -32005
      }
      return Response(200, jsonrpc_err(id, err_code, err_msg))
    }
    let cand_id_json = match j_get_str(cancel_res.data, "candidate_id") {
      Some(cid) => j_str(cid)
      None => j_null()
    }
    let handle_val = match j_get_str(cancel_res.data, "handle") {
      Some(h) if h.length() > 0 => j_str(h)
      _ => j_str(task_id)
    }
    let cancel_transport = match j_get_str(cancel_res.data, "cancelTransport") {
      Some(ct) if ct.length() > 0 => ct
      _ => "agentic_cli_sqlite_v1"
    }
    let role_str = @mcp.role_to_string(authz.role)
    return Response(
      200,
      jsonrpc_ok(
        id,
        j_obj([
          ("taskId", handle_val),
          ("status", j_str("cancelled")),
          ("candidate_id", cand_id_json),
          (
            "_meta",
            j_obj([
              ("instanceId", j_str(opts.instance_id)),
              ("stateless", j_bool(true)),
              ("principal", j_str(authz.principal.mcp.id)),
              ("role", j_str(role_str)),
              ("cancelTransport", j_str(cancel_transport)),
            ]),
          ),
        ]),
      ),
    )
  }

  Response(400, jsonrpc_err(id, -32601, "Method not found: \{method_name}"))
}

///|
/// Handle a single JSON-RPC 2.0 object or a JSON-RPC 2.0 batch array.
fn handle_json_rpc(
  opts : ServerOpts,
  msg : Json,
  http_meta : HttpMeta?,
  pid : Int,
) -> RpcOutcome {
  match msg {
    Array(items) => {
      if items.length() == 0 {
        return Response(
          400,
          jsonrpc_err(j_null(), -32600, "Invalid Request: empty batch"),
        )
      }
      let responses : Array[Json] = []
      let mut status = 200
      for item in items {
        match handle_json_rpc_single(opts, item, http_meta, pid) {
          NoResponse => ()
          Response(st, body) => {
            if st != 200 && status == 200 {
              status = st
            }
            responses.push(body)
          }
        }
      }
      if responses.length() == 0 {
        NoResponse
      } else {
        Response(status, j_arr(responses))
      }
    }
    _ => handle_json_rpc_single(opts, msg, http_meta, pid)
  }
}
