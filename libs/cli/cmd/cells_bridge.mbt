///| Gap V2-1 / O2: First-class `libs/cells` worktree-cell routing for
/// `agentic propose`, `agentic validate`, and `agentic commit` replay/landing.
///
/// When `--cell-hub <dir>`, `SELUNE_CELLS_HUB`, or `<repo>/.agentic/cells-hub`
/// is configured, candidates are materialized inside locked detached `libs/cells`
/// Git worktree cells with private `.cell_objects`, validated inside `libs/cells`'s
/// `bwrap --unshare-all` sandbox, submitted to `refs/candidates/<cell_id>`, and
/// landed + reclaimed cleanly on `agentic commit`.

///|
pub struct CellProvisioned {
  hub_dir : String
  cell_id : String
  cell_path : String
  base_sha : String
}

///|
pub fn resolve_cell_hub(repo : String, explicit_hub : String?) -> String? {
  match explicit_hub {
    Some(h) if !h.trim().is_empty() => return Some(h.trim().to_owned())
    _ => ()
  }
  match get_env_opt("SELUNE_CELLS_HUB") {
    Some(h) if !h.trim().is_empty() => return Some(h.trim().to_owned())
    _ => ()
  }
  let auto_hub = path_join(repo, ".agentic/cells-hub")
  if is_dir_follow(auto_hub) {
    return Some(auto_hub)
  }
  None
}

///|
pub fn resolve_cells_ctl_cmd() -> Result[Array[String], String] {
  let root = discover_platform_root()
  match
    resolve_workspace_cmd_bin(
      "libs/cells controller",
      "libs/cells",
      "hoskinson/agentic_cells",
      "selune-cells-bin-cache",
      root,
      get_env_opt("SELUNE_CELLS_BIN"),
      scratch_tmp_root(),
    ) {
    Ok(bin) => return Ok([bin])
    Err(e) => {
      let explicit_env = match get_env_opt("SELUNE_CELLS_BIN") {
        Some(p) => !p.trim().is_empty()
        None => false
      }
      let selune_bin = path_join(root, "bin/selune")
      if !explicit_env &&
        is_executable_file(selune_bin) &&
        !is_file_follow(path_join(root, "libs/cells/moon.mod")) {
        return Ok([realpath_or(selune_bin), "cells"])
      }
      Err(e)
    }
  }
}

///|
fn run_cells_ctl(
  hub_dir : String,
  sub_args : Array[String],
  timeout_ms? : Int64 = 120000L,
) -> Result[Json, String] {
  let base_cmd = match resolve_cells_ctl_cmd() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  let argv : Array[String] = []
  for a in base_cmd {
    argv.push(a)
  }
  argv.push("--root")
  argv.push(hub_dir)
  for a in sub_args {
    argv.push(a)
  }
  let env = moon_env_map()
  env["CELL_ROLE"] = "supervisor"
  let res = match exec_cmd(argv, env~, timeout_ms~) {
    Ok(r) => r
    Err(e) => return Err("cells_ctl exec failed: \{e}")
  }
  let out_trimmed = res.stdout.trim().to_owned()
  if res.exit_code != 0 {
    return Err(
      "cells_ctl failed (exit=\{res.exit_code}): stdout=\{out_trimmed} stderr=\{res.stderr.trim().to_owned()}",
    )
  }
  if out_trimmed.is_empty() {
    return Ok(jobj([]))
  }
  match parse_json_str(out_trimmed) {
    Ok(j) => Ok(j)
    Err(_) => Ok(jobj([("raw", jstr(out_trimmed))]))
  }
}

///|
pub fn ensure_cells_hub_synced(
  repo : String,
  hub_dir : String,
  base_rev : String,
) -> Result[(String, String), String] {
  ignore(mkdir_p(hub_dir))
  let hub_abs = realpath_or(hub_dir)
  let hub_git = path_join(hub_abs, "hub.git")
  let reg_db = path_join(hub_abs, "registry.db")
  if !is_dir_follow(hub_git) || !is_file_follow(reg_db) {
    match run_cells_ctl(hub_abs, ["init-hub", "--allow-nonempty"]) {
      Ok(_) => ()
      Err(e) => return Err("cells init-hub failed: \{e}")
    }
  }
  let clean_rev = if base_rev.has_prefix("rev:") {
    substr(base_rev, 4, base_rev.length())
  } else {
    base_rev
  }
  let base_sha = match git_run_ok(repo, ["rev-parse", "--verify", "\{clean_rev}^{commit}"]) {
    Ok(s) => s.trim().to_owned()
    Err(e) => return Err("cells base rev resolve failed for \{base_rev}: \{e}")
  }
  // Sync base_sha into hub.git refs/heads/main under `CELL_ROLE=queue`
  // (enforced by `libs/cells`'s operator-owned reference-transaction hook).
  let queue_env = moon_env_map()
  queue_env["CELL_ROLE"] = "queue"
  let cur_main = match
    exec_cmd(
      ["git", "--git-dir=\{hub_git}", "rev-parse", "--verify", "refs/heads/main"],
      env=queue_env,
    ) {
    Ok(r) if r.exit_code == 0 => r.stdout.trim().to_owned()
    _ => ""
  }
  if cur_main != base_sha {
    match
      exec_cmd(
        [
          "git",
          "-C",
          repo,
          "push",
          "--force",
          hub_git,
          "\{base_sha}:refs/heads/main",
        ],
        env=queue_env,
      ) {
      Ok(r) if r.exit_code == 0 => ()
      Ok(r) => return Err("cells hub sync push failed: \{r.stderr.trim().to_owned()}")
      Err(e) => return Err("cells hub sync push exec failed: \{e}")
    }
  }
  Ok((hub_abs, base_sha))
}

///|
pub fn provision_worktree_cell(
  repo : String,
  hub_dir : String,
  task_label : String,
  base_rev : String,
) -> Result[CellProvisioned, String] {
  let (hub_abs, base_sha) = match ensure_cells_hub_synced(repo, hub_dir, base_rev) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let created = match
    run_cells_ctl(hub_abs, [
      "create",
      "--task",
      task_label,
      "--base",
      base_sha,
    ]) {
    Ok(j) => j
    Err(e) => return Err("cells create failed: \{e}")
  }
  let cell_id = jget_str_or(created, "cell", "")
  let cell_path = jget_str_or(created, "path", "")
  if cell_id.is_empty() || cell_path.is_empty() || !is_dir_follow(cell_path) {
    return Err("cells create returned invalid cell record: \{canonical_json(created)}")
  }
  let repo_mc = path_join(repo, ".mooncakes")
  let cell_mc = path_join(cell_path, ".mooncakes")
  if path_exists_any(repo_mc) && !path_exists_any(cell_mc) {
    ignore(mkdir_p(cell_mc))
  }
  Ok({ hub_dir: hub_abs, cell_id, cell_path, base_sha })
}

///|
/// Commit staged candidate edits inside the cell's private `.cell_objects`
/// directory without mutating `hub.git/objects` until `submit`.
pub fn commit_cell_changes(
  hub_dir : String,
  cell_path : String,
  message : String,
) -> Result[String, String] {
  let cell_obj = path_join(cell_path, ".cell_objects")
  let hub_obj = path_join(path_join(hub_dir, "hub.git"), "objects")
  let env = moon_env_map()
  env["GIT_OBJECT_DIRECTORY"] = cell_obj
  env["GIT_ALTERNATE_OBJECT_DIRECTORIES"] = hub_obj
  env["GIT_AUTHOR_NAME"] = "Selune Agent"
  env["GIT_AUTHOR_EMAIL"] = "selune-agent@local"
  env["GIT_COMMITTER_NAME"] = "Selune Agent"
  env["GIT_COMMITTER_EMAIL"] = "selune-agent@local"
  env["GIT_CONFIG_NOSYSTEM"] = "1"
  match exec_cmd(["git", "-C", cell_path, "add", "-A"], env~) {
    Ok(r) if r.exit_code == 0 => ()
    Ok(r) => return Err("cell git add failed: \{r.stderr.trim().to_owned()}")
    Err(e) => return Err("cell git add exec failed: \{e}")
  }
  match
    exec_cmd(
      ["git", "-C", cell_path, "commit", "--allow-empty", "-m", message],
      env~,
    ) {
    Ok(r) if r.exit_code == 0 => ()
    Ok(r) => return Err("cell git commit failed: \{r.stderr.trim().to_owned()}")
    Err(e) => return Err("cell git commit exec failed: \{e}")
  }
  match exec_cmd(["git", "-C", cell_path, "rev-parse", "HEAD"], env~) {
    Ok(r) if r.exit_code == 0 => Ok(r.stdout.trim().to_owned())
    Ok(r) => return Err("cell rev-parse failed: \{r.stderr.trim().to_owned()}")
    Err(e) => return Err("cell rev-parse exec failed: \{e}")
  }
}

///|
/// Execute a validation command inside `libs/cells`'s supervised `bwrap --unshare-all`
/// sandbox (with lease renewal & private `.cell_home`/`.cell_tmp`).
pub fn run_in_cell_sandbox(
  hub_dir : String,
  cell_id : String,
  inner_cmd : Array[String],
  timeout_ms? : Int = 60000,
) -> Result[Json, String] {
  let args : Array[String] = [
    "run",
    "--cell",
    cell_id,
    "--no-submit",
    "--timeout-ms",
    timeout_ms.to_string(),
  ]
  let mh = path_join(home_dir(), ".moon")
  if is_dir_follow(mh) {
    args.push("--moon-home")
    args.push(realpath_or(mh))
  }
  args.push("--")
  for tok in inner_cmd {
    args.push(tok)
  }
  run_cells_ctl(hub_dir, args, timeout_ms=timeout_ms.to_int64() + 15000L)
}

///|
/// Publish a cell's private `.cell_objects` commit to `refs/candidates/<cell_id>`
/// inside the cells hub.
pub fn submit_worktree_cell(
  hub_dir : String,
  cell_id : String,
  reason : String,
) -> Result[String, String] {
  let rec = match
    run_cells_ctl(hub_dir, ["submit", "--cell", cell_id, "--reason", reason]) {
    Ok(j) => j
    Err(e) => return Err("cells submit failed: \{e}")
  }
  Ok(jget_str_or(rec, "candidate_ref", "refs/candidates/" + cell_id))
}

///|
/// Land a submitted cell in `hub.git` and reclaim its locked worktree cleanly.
pub fn land_and_reclaim_cell(
  hub_dir : String,
  cell_id : String,
  reason : String,
) -> Result[(Bool, Bool), String] {
  let land_res = match
    run_cells_ctl(hub_dir, [
      "land",
      "--cell",
      cell_id,
      "--validator",
      "true",
    ]) {
    Ok(j) => j
    Err(e) => return Err("cells land failed: \{e}")
  }
  let landed = jget_str_or(land_res, "status", "") == "landed"
  if !landed {
    return Err("cells land did not land cell \{cell_id}: \{canonical_json(land_res)}")
  }
  let rec_res = match
    run_cells_ctl(hub_dir, ["reclaim", "--cell", cell_id, "--reason", reason]) {
    Ok(j) => j
    Err(e) => return Err("cells reclaim failed after landing \{cell_id}: \{e}")
  }
  let reclaimed = jget_str_or(rec_res, "status", "") == "reclaimed" ||
    jget_str_or(rec_res, "state", "") == "reclaimed" ||
    jget_bool(rec_res, "reclaimed").unwrap_or(true)
  Ok((landed, reclaimed))
}

///|
pub fn abandon_and_reclaim_cell(
  hub_dir : String,
  cell_id : String,
  reason : String,
) -> Unit {
  ignore(run_cells_ctl(hub_dir, ["abandon", "--cell", cell_id, "--reason", reason]))
  ignore(run_cells_ctl(hub_dir, ["reclaim", "--cell", cell_id, "--reason", reason]))
}
