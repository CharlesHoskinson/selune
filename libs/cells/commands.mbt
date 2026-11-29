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
) -> Array[String] {
  let args : Array[String] = [
    "systemd-run", "--user", "--scope",
    "--unit=cell-" + cell_id,
    "-p", "MemoryMax=" + policy.memory_max_mb.to_string() + "M",
    "-p", "MemorySwapMax=" + policy.memory_swap_max_mb.to_string() + "M",
    "-p", "TasksMax=" + policy.tasks_max.to_string(),
    "-p", "CPUQuota=" + policy.cpu_quota_pct.to_string() + "%",
    "--",
    "bwrap",
    "--die-with-parent",
    "--new-session",
  ]
  if policy.unshare_pid {
    args.push("--unshare-pid")
  }
  if policy.unshare_net {
    args.push("--unshare-net")
  }
  args.push("--clearenv")
  args.push("--ro-bind"); args.push("/usr"); args.push("/usr")
  args.push("--ro-bind"); args.push("/lib"); args.push("/lib")
  args.push("--ro-bind"); args.push("/bin"); args.push("/bin")
  args.push("--ro-bind"); args.push("/etc"); args.push("/etc")
  args.push("--proc"); args.push("/proc")
  args.push("--dev"); args.push("/dev")
  args.push("--tmpfs"); args.push("/tmp")

  // Narrow hub mount: ENTIRE hub.git (including objects/ & refs/) is READ-ONLY!
  // Only private worktrees/<cell_id>/ is RW; sibling worktrees are hidden by tmpfs.
  args.push("--ro-bind"); args.push(config.hub_path); args.push(config.hub_path)
  if policy.hide_sibling_cells {
    args.push("--tmpfs"); args.push(config.hub_path + "/worktrees")
  }
  args.push("--bind")
  args.push(config.hub_path + "/worktrees/" + cell_id)
  args.push(config.hub_path + "/worktrees/" + cell_id)

  // Mount ONLY this cell (never the cells volume root!)
  args.push("--bind"); args.push(cell_path); args.push(cell_path)

  match policy.moon_home {
    Some(mh) => {
      args.push("--ro-bind"); args.push(mh); args.push(mh)
      args.push("--setenv"); args.push("MOON_HOME"); args.push(mh)
      args.push("--setenv"); args.push("PATH"); args.push(mh + "/bin:/usr/bin:/bin")
    }
    None => {
      args.push("--setenv"); args.push("PATH"); args.push("/usr/bin:/bin")
    }
  }

  let mut bi = 0
  while bi < policy.extra_ro_binds.length() {
    let b = policy.extra_ro_binds[bi]
    args.push("--ro-bind"); args.push(b); args.push(b)
    bi = bi + 1
  }

  args.push("--setenv"); args.push("HOME"); args.push(cell_path + "/.cell_home")
  args.push("--setenv"); args.push("TMPDIR"); args.push(cell_path + "/.cell_tmp")
  args.push("--setenv"); args.push("GIT_OBJECT_DIRECTORY"); args.push(cell_path + "/.cell_objects")
  args.push("--setenv"); args.push("GIT_ALTERNATE_OBJECT_DIRECTORIES"); args.push(config.hub_path + "/objects")
  args.push("--setenv"); args.push("LC_ALL"); args.push("C")
  args.push("--setenv"); args.push("TZ"); args.push("UTC")
  args.push("--setenv"); args.push("CELL_ID"); args.push(cell_id)
  args.push("--setenv"); args.push("CELL_ROLE"); args.push("agent")
  args.push("--chdir"); args.push(cell_path)

  let mut ci = 0
  while ci < inner_cmd.length() {
    args.push(inner_cmd[ci])
    ci = ci + 1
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
  "    HEAD|ORIG_HEAD|worktrees/*/HEAD)\n" +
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
