// Agent Worktree Cells — Command & Sandbox Spec Builders
// Produces exact argv arrays for git, cp --reflink=auto, bwrap, systemd-run,
// and the hub's operator-owned reference-transaction hook.

///|
/// Build `git worktree add` argv for detached, locked cell creation with repo filters & hooks disabled (Sec 4, p.5).
pub fn build_worktree_add_args(
  hub_path : String,
  cell_id : String,
  cell_path : String,
  base_commit : String,
) -> Array[String] {
  [
    "git",
    "-c", "core.hooksPath=/dev/null",
    "-c", "core.fsmonitor=false",
    "-c", "core.symlinks=false",
    "-c", "filter.lfs.clean=",
    "-c", "filter.lfs.smudge=",
    "-c", "filter.lfs.process=",
    "-C", hub_path,
    "worktree", "add",
    "--detach",
    "--lock",
    "--reason", "cell=" + cell_id,
    cell_path,
    base_commit,
  ]
}

///|
/// Build `cp --reflink=auto` argv to copy-on-write seed `_build/` from a golden worktree (Sec 4, p.5).
pub fn build_cow_seed_args(
  golden_build_dir : String,
  cell_build_dir : String,
) -> Array[String] {
  ["cp", "--reflink=auto", "-a", golden_build_dir, cell_build_dir]
}

///|
/// Build `git update-ref` CAS argv for supervisor candidate ref publication (empty old_oid = create only if absent).
pub fn build_publish_candidate_args(
  hub_path : String,
  cell_id : String,
  commit_oid : String,
) -> Array[String] {
  [
    "git", "-C", hub_path,
    "update-ref",
    "refs/candidates/" + cell_id,
    commit_oid,
    "",
  ]
}

///|
/// Build `git merge-tree --write-tree` argv for checkout-free object-store three-way merge (Sec 8, p.10).
pub fn build_merge_tree_args(
  hub_path : String,
  head_oid : String,
  candidate_ref : String,
) -> Array[String] {
  [
    "git", "-C", hub_path,
    "merge-tree", "--write-tree",
    head_oid,
    candidate_ref,
  ]
}

///|
/// Build `git update-ref` CAS argv for main branch landing (Sec 8, p.10).
pub fn build_cas_land_args(
  hub_path : String,
  new_commit : String,
  expected_head : String,
) -> Array[String] {
  [
    "git", "-C", hub_path,
    "update-ref",
    "refs/heads/main",
    new_commit,
    expected_head,
  ]
}

///|
/// Sanitize a string for systemd unit naming (ASCII alphanumeric or `-`, `_`, `.`).
fn sanitize_unit_part(s : String) -> String {
  let buf = StringBuilder()
  let mut i = 0
  while i < s.length() {
    let ch = s[i].to_int()
    let ok = (ch >= 48 && ch <= 57) ||
      (ch >= 65 && ch <= 90) ||
      (ch >= 97 && ch <= 122) ||
      ch == 45 ||
      ch == 95 ||
      ch == 46
    if ok {
      buf.write_char(ch.unsafe_to_char())
    } else {
      buf.write_char('-')
    }
    i = i + 1
  }
  buf.to_string()
}

///|
/// Canonical per-registry systemd scope unit name for a cell (P1-02 multi-registry isolation).
pub fn cell_cgroup_unit(
  cell_id : String,
  unit_namespace? : String = "",
) -> String {
  let safe = sanitize_unit_part(cell_id)
  if unit_namespace.length() > 0 {
    let safe_ns = sanitize_unit_part(unit_namespace)
    "cell-" + safe_ns + "-" + safe + ".scope"
  } else {
    "cell-" + safe + ".scope"
  }
}

///|
/// Build `systemd-run --user --scope` + `bwrap` narrow hub mount command (Sec 5 p.6, P0-09 / C04).
/// Mounts:
///   - hub.git 100% read-only (protects objects/, refs/, packed-refs, config, hooks, gc.pid.lock!)
///   - empty tmpfs over hub.git/worktrees (hides sibling cells' metadata)
///   - hub.git/worktrees/<cell_id> read-write (private detached HEAD + index + reflog only)
///   - cell_path read-write (only this cell + private .cell_objects; sibling cells never mounted)
///   - GIT_OBJECT_DIRECTORY=<cell_path>/.cell_objects + RO GIT_ALTERNATE_OBJECT_DIRECTORIES=<hub>/objects
///   - private HOME and TMPDIR inside cell
pub fn build_sandbox_exec_args(
  config : HubConfig,
  policy : SandboxPolicy,
  cell_id : String,
  cell_path : String,
  inner_cmd : Array[String],
  unit_namespace? : String = "",
  use_userns? : Bool = false,
  worker_uid? : Int = 65534,
  worker_gid? : Int = 65534,
  use_cgroup? : Bool = true,
) -> Array[String] {
  let bwrap_args : Array[String] = [
    "bwrap",
    "--die-with-parent",
    "--new-session",
  ]
  if policy.unshare_pid {
    bwrap_args.push("--unshare-pid")
  }
  if policy.unshare_net {
    bwrap_args.push("--unshare-net")
  }
  if use_userns {
    bwrap_args.push("--unshare-user")
    bwrap_args.push("--uid"); bwrap_args.push(worker_uid.to_string())
    bwrap_args.push("--gid"); bwrap_args.push(worker_gid.to_string())
  }
  bwrap_args.push("--clearenv")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/usr"); bwrap_args.push("/usr")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/lib"); bwrap_args.push("/lib")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/bin"); bwrap_args.push("/bin")
  bwrap_args.push("--ro-bind"); bwrap_args.push("/etc"); bwrap_args.push("/etc")
  bwrap_args.push("--proc"); bwrap_args.push("/proc")
  bwrap_args.push("--dev"); bwrap_args.push("/dev")
  bwrap_args.push("--tmpfs"); bwrap_args.push("/tmp")

  // Narrow hub mount: ENTIRE hub.git (including objects/ & refs/) is READ-ONLY!
  // Only private worktrees/<cell_id>/ is RW; sibling worktrees are hidden by tmpfs.
  bwrap_args.push("--ro-bind"); bwrap_args.push(config.hub_path); bwrap_args.push(config.hub_path)
  if policy.hide_sibling_cells {
    bwrap_args.push("--tmpfs"); bwrap_args.push(config.hub_path + "/worktrees")
  }
  bwrap_args.push("--bind")
  bwrap_args.push(config.hub_path + "/worktrees/" + cell_id)
  bwrap_args.push(config.hub_path + "/worktrees/" + cell_id)

  // Mount ONLY this cell (never the cells volume root!)
  bwrap_args.push("--bind"); bwrap_args.push(cell_path); bwrap_args.push(cell_path)

  match policy.moon_home {
    Some(mh) => {
      bwrap_args.push("--ro-bind"); bwrap_args.push(mh); bwrap_args.push(mh)
      bwrap_args.push("--setenv"); bwrap_args.push("MOON_HOME"); bwrap_args.push(mh)
      bwrap_args.push("--setenv"); bwrap_args.push("PATH"); bwrap_args.push(mh + "/bin:/usr/bin:/bin")
    }
    None => {
      bwrap_args.push("--setenv"); bwrap_args.push("PATH"); bwrap_args.push("/usr/bin:/bin")
    }
  }

  let mut bi = 0
  while bi < policy.extra_ro_binds.length() {
    let b = policy.extra_ro_binds[bi]
    bwrap_args.push("--ro-bind"); bwrap_args.push(b); bwrap_args.push(b)
    bi = bi + 1
  }

  bwrap_args.push("--setenv"); bwrap_args.push("HOME"); bwrap_args.push(cell_path + "/.cell_home")
  bwrap_args.push("--setenv"); bwrap_args.push("TMPDIR"); bwrap_args.push(cell_path + "/.cell_tmp")
  bwrap_args.push("--setenv"); bwrap_args.push("GIT_OBJECT_DIRECTORY"); bwrap_args.push(cell_path + "/.cell_objects")
  bwrap_args.push("--setenv"); bwrap_args.push("GIT_ALTERNATE_OBJECT_DIRECTORIES"); bwrap_args.push(config.hub_path + "/objects")
  bwrap_args.push("--setenv"); bwrap_args.push("LC_ALL"); bwrap_args.push("C")
  bwrap_args.push("--setenv"); bwrap_args.push("TZ"); bwrap_args.push("UTC")
  bwrap_args.push("--setenv"); bwrap_args.push("GIT_NO_LAZY_FETCH"); bwrap_args.push("1")
  bwrap_args.push("--setenv"); bwrap_args.push("CELL_ID"); bwrap_args.push(cell_id)
  bwrap_args.push("--setenv"); bwrap_args.push("CELL_ROLE"); bwrap_args.push("agent")
  bwrap_args.push("--chdir"); bwrap_args.push(cell_path)

  let mut ci = 0
  while ci < inner_cmd.length() {
    bwrap_args.push(inner_cmd[ci])
    ci = ci + 1
  }
  if !use_cgroup {
    return bwrap_args
  }
  let unit = cell_cgroup_unit(cell_id, unit_namespace~)
  let args : Array[String] = [
    "systemd-run", "--user", "--scope",
    "--unit=" + unit,
    "-p", "MemoryMax=" + policy.memory_max_mb.to_string() + "M",
    "-p", "MemorySwapMax=" + policy.memory_swap_max_mb.to_string() + "M",
    "-p", "TasksMax=" + policy.tasks_max.to_string(),
    "-p", "CPUQuota=" + policy.cpu_quota_pct.to_string() + "%",
    "--",
  ]
  let mut ai = 0
  while ai < bwrap_args.length() {
    args.push(bwrap_args[ai])
    ai = ai + 1
  }
  args
}

///|
/// Generate the operator-owned `hooks/reference-transaction` defense-in-depth hook script (Sec 5, p.6).
pub fn reference_transaction_hook_script() -> String {
  "#!/usr/bin/env bash\n" +
  "set -euo pipefail\n" +
  "STATE=\"${1:-}\"\n" +
  "if [ \"$STATE\" != \"prepared\" ]; then\n" +
  "  exit 0\n" +
  "fi\n" +
  "ROLE=\"${CELL_ROLE:-agent}\"\n" +
  "while read -r OLD NEW REF; do\n" +
  "  case \"$REF\" in\n" +
  "    HEAD|ORIG_HEAD|AUTO_MERGE|worktrees/*/HEAD|worktrees/*/ORIG_HEAD|worktrees/*/AUTO_MERGE)\n" +
  "      ;;\n" +
  "    refs/heads/main)\n" +
  "      if [ \"$ROLE\" != \"queue\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/candidates/*)\n" +
  "      if [ \"$ROLE\" != \"supervisor\" ] && [ \"$ROLE\" != \"queue\" ] && [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/salvage/*)\n" +
  "      if [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/heads/*|refs/tags/*)\n" +
  "      if [ \"$ROLE\" != \"queue\" ] && [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    *)\n" +
  "      if [ \"$ROLE\" = \"agent\" ]; then\n" +
  "        echo \"reference-transaction veto: agent cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "  esac\n" +
  "done\n" +
  "exit 0\n"
}
