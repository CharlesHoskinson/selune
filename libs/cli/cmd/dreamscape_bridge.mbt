///|
/// Dreamscape Post-Cell / Post-Wave KG Sync Bridge for `agentic` CLI.
///
/// Mirrors `cells_bridge.mbt`: resolves the native `dreamscape` executable
/// (`SELUNE_DREAMSCAPE_BIN` -> `libs/ramdisk/_build/.../cmd.exe` -> `bin/selune dreamscape`),
/// builds deterministic `dreamscape sync` invocations, executes atomic idempotent
/// post-cell/post-wave KG updates, and optionally hooks `agentic commit` when
/// `--dreamscape-workspace` or `DREAMSCAPE_SYNC_WORKSPACE` is set.

///|
pub fn resolve_dreamscape_workspace(explicit_ws : String?) -> String? {
  match explicit_ws {
    Some(w) if !w.trim().is_empty() => return Some(w.trim().to_owned())
    _ => ()
  }
  match get_env_opt("DREAMSCAPE_SYNC_WORKSPACE") {
    Some(w) if !w.trim().is_empty() => return Some(w.trim().to_owned())
    _ => ()
  }
  None
}

///|
pub fn resolve_dreamscape_cmd() -> Result[Array[String], String] {
  match get_env_opt("SELUNE_DREAMSCAPE_BIN") {
    Some(p) if !p.trim().is_empty() && is_file_follow(p.trim().to_owned()) =>
      return Ok([realpath_or(p.trim().to_owned())])
    _ => ()
  }
  let root = discover_platform_root()
  let rel_bin = path_join(
    root,
    "libs/ramdisk/_build/native/release/build/hoskinson/agentic_ramdisk/cmd/cmd.exe",
  )
  if is_file_follow(rel_bin) {
    return Ok([realpath_or(rel_bin)])
  }
  let selune_bin = path_join(root, "bin/selune")
  if is_file_follow(selune_bin) {
    return Ok([realpath_or(selune_bin), "dreamscape"])
  }
  Err("dreamscape CLI binary not found at \{rel_bin}")
}

///|
pub fn build_dreamscape_sync_argv(
  base_cmd : Array[String],
  workspace : String,
  cell_id : String,
  wave? : String = "default",
  status? : String = "passed",
  artifacts? : Array[String] = [],
  receipts? : Array[String] = [],
  timestamp_ms? : Int64? = None,
  summary? : String? = None,
  state_dir? : String? = None,
  hydrate? : Bool = false,
  mount? : String? = None,
) -> Array[String] {
  let argv : Array[String] = []
  for a in base_cmd {
    argv.push(a)
  }
  match state_dir {
    Some(sd) if !sd.trim().is_empty() => {
      argv.push("--state-dir")
      argv.push(sd.trim().to_owned())
    }
    _ => ()
  }
  argv.push("sync")
  argv.push("--workspace")
  argv.push(workspace)
  argv.push("--cell-id")
  argv.push(cell_id)
  if !wave.is_empty() {
    argv.push("--wave")
    argv.push(wave)
  }
  if !status.is_empty() {
    argv.push("--status")
    argv.push(status)
  }
  for art in artifacts {
    if !art.is_empty() {
      argv.push("--artifact")
      argv.push(art)
    }
  }
  for rec in receipts {
    if !rec.is_empty() {
      argv.push("--receipt")
      argv.push(rec)
    }
  }
  match timestamp_ms {
    Some(ts) => {
      argv.push("--timestamp")
      argv.push(ts.to_string())
    }
    None => ()
  }
  match summary {
    Some(s) if !s.is_empty() => {
      argv.push("--summary")
      argv.push(s)
    }
    _ => ()
  }
  if hydrate {
    argv.push("--hydrate")
  }
  match mount {
    Some(m) if !m.trim().is_empty() => {
      argv.push("--mount")
      argv.push(m.trim().to_owned())
    }
    _ => ()
  }
  argv.push("--json")
  argv
}

///|
pub fn cmd_dreamscape_sync(
  workspace : String,
  cell_id : String,
  wave? : String = "default",
  status? : String = "passed",
  artifacts? : Array[String] = [],
  receipts? : Array[String] = [],
  timestamp_ms? : Int64? = None,
  summary? : String? = None,
  state_dir? : String? = None,
  hydrate? : Bool = false,
  mount? : String? = None,
  timeout_ms? : Int64 = 60000L,
) -> Result[Json, String] {
  if workspace.trim().is_empty() {
    return Err("dreamscape sync requires --workspace ID")
  }
  if cell_id.trim().is_empty() {
    return Err("dreamscape sync requires --cell-id ID")
  }
  let base_cmd = match resolve_dreamscape_cmd() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let effective_state_dir : String? = match state_dir {
    Some(sd) if !sd.trim().is_empty() => Some(sd.trim().to_owned())
    _ =>
      match get_env_opt("DREAMSCAPE_STATE_DIR") {
        Some(sd) if !sd.trim().is_empty() => Some(sd.trim().to_owned())
        _ => None
      }
  }
  let argv = build_dreamscape_sync_argv(
    base_cmd,
    workspace.trim().to_owned(),
    cell_id.trim().to_owned(),
    wave~,
    status~,
    artifacts~,
    receipts~,
    timestamp_ms~,
    summary~,
    state_dir=effective_state_dir,
    hydrate~,
    mount~,
  )
  let res = match exec_cmd(argv, env=moon_env_map(), timeout_ms~) {
    Ok(r) => r
    Err(e) => return Err("dreamscape sync exec failed: \{e}")
  }
  let out_trimmed = res.stdout.trim().to_owned()
  if res.exit_code != 0 {
    return Err(
      "dreamscape sync failed (exit=\{res.exit_code}): stdout=\{out_trimmed} stderr=\{res.stderr.trim().to_owned()}",
    )
  }
  if out_trimmed.is_empty() {
    return Ok(jobj([("ok", jbool(true))]))
  }
  match parse_json_str(out_trimmed) {
    Ok(j) => Ok(j)
    Err(_) => Ok(jobj([("ok", jbool(true)), ("raw", jstr(out_trimmed))]))
  }
}

///|
fn sanitize_dreamscape_id(raw : String) -> String {
  let sb = StringBuilder()
  let mut count = 0
  for c in raw.to_array() {
    if count >= 96 {
      break
    }
    let code = c.to_int()
    let safe = (code >= 48 && code <= 57) ||
      (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122) ||
      c == '_' ||
      c == '-' ||
      c == '.' ||
      c == ':'
    sb.write_char(if safe { c } else { '_' })
    count = count + 1
  }
  let out = sb.to_string()
  if out.is_empty() || out == "." || out == ".." {
    "cell-commit"
  } else {
    out
  }
}

///|
/// Automatic optional post-commit Dreamscape KG refresh hook.
/// Runs only when `--dreamscape-workspace` or `DREAMSCAPE_SYNC_WORKSPACE` is set.
/// Records the Dreamscape sync result under `"dreamscape_sync"` on the commit receipt
/// without failing an already-landed Git commit.
pub fn maybe_sync_dreamscape_after_commit(
  candidate_id : String,
  commit_json : Json,
  explicit_workspace : String?,
  explicit_wave : String?,
  explicit_state_dir : String?,
  hydrate : Bool,
  mount : String?,
) -> Json {
  let ws = match resolve_dreamscape_workspace(explicit_workspace) {
    Some(w) => w
    None => return commit_json
  }
  let raw_cell = match jget_str(commit_json, "cell_id") {
    Some(cid) if !cid.is_empty() => cid
    _ => candidate_id
  }
  let cell_id = sanitize_dreamscape_id(raw_cell)
  let wave = match explicit_wave {
    Some(w) if !w.trim().is_empty() => sanitize_dreamscape_id(w.trim().to_owned())
    _ =>
      match get_env_opt("DREAMSCAPE_SYNC_WAVE") {
        Some(w) if !w.trim().is_empty() =>
          sanitize_dreamscape_id(w.trim().to_owned())
        _ => "commit"
      }
  }
  let receipts : Array[String] = []
  match jget_str(commit_json, "commit_sha") {
    Some(sha) if !sha.is_empty() => receipts.push("git:" + sha)
    _ => ()
  }
  match jget_str(commit_json, "receipt_digest") {
    Some(dig) if !dig.is_empty() => receipts.push(dig)
    _ => ()
  }
  if receipts.is_empty() {
    receipts.push("candidate:" + candidate_id)
  }
  let artifacts : Array[String] = []
  for f in jget_str_arr(commit_json, "touched_files") {
    artifacts.push(f)
  }
  if artifacts.is_empty() {
    for f in jget_str_arr(commit_json, "changed_files") {
      artifacts.push(f)
    }
  }
  let sync_res = match
    cmd_dreamscape_sync(
      ws,
      cell_id,
      wave~,
      status="passed",
      artifacts~,
      receipts~,
      summary=Some("agentic commit " + candidate_id),
      state_dir=explicit_state_dir,
      hydrate~,
      mount~,
    ) {
    Ok(j) => j
    Err(e) =>
      jobj([
        ("ok", jbool(false)),
        ("workspace", jstr(ws)),
        ("cell_id", jstr(cell_id)),
        ("error", jstr(e)),
      ])
  }
  match commit_json {
    Object(m) => {
      let merged : Array[(String, Json)] = []
      for k, v in m {
        merged.push((k, v))
      }
      merged.push(("dreamscape_sync", sync_res))
      jobj(merged)
    }
    _ => commit_json
  }
}
