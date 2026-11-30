///|
/// Whitebox tests for Linked Git Worktrees, Staged Non-Git Workspaces,
/// Conflict-Checked Managed Atomic Flush, Publication Barrier Recovery,
/// Verified Checkpoint Retention, Scoped Cache Purge, and Teardown Safety
/// (`SRC-005`–`SRC-009`).

///|
fn wt_test_mktemp(tag : String) -> String {
  let dir = "/tmp/selune_wt_test_" +
    tag +
    "_" +
    getpid().to_string() +
    "_" +
    clock_monotonic_ns().to_string()
  mkdir_p(dir, mode=0o755).unwrap()
  dir
}

///|
fn wt_test_write(path : String, content : String) -> Unit {
  write_file_atomic(path, content, mode=0o644).unwrap()
}

///|
fn wt_read_file_bytes(path : String) -> Result[Bytes, DreamscapeError] {
  let sz = file_size(path)
  if sz < 0L {
    return Err(StorageError("cannot stat file size: " + path))
  }
  if sz > wt_max_staged_file_bytes {
    return Err(CapacityExceeded("file exceeds 64 MiB staging cap: " + path))
  }
  let pb = str_to_utf8(path)
  let cap = sz.to_int()
  let buf : FixedArray[Byte] = FixedArray::make(cap, b'\x00')
  let n = ffi_ds_read_file_exact(pb, pb.length(), buf, cap)
  if n != cap {
    return Err(StorageError("failed to read complete file bytes: " + path))
  }
  Ok(Bytes::makei(n, fn(i) { buf[i] }))
}

///|
fn wt_write_file_bytes_sync(
  path : String,
  data : Bytes,
  mode? : Int = 0o644,
) -> Result[Unit, DreamscapeError] {
  write_file_bytes_sync(path, data, mode~)
}

///|
fn wt_test_run_ok(argv : Array[String], cwd? : String = "") -> String {
  let r = run_argv(argv, cwd~).unwrap()
  if r.returncode != 0 {
    abort(
      "command failed (" +
      r.returncode.to_string() +
      "): " +
      argv[0] +
      " stderr=" +
      r.stderr +
      " stdout=" +
      r.stdout,
    )
  }
  r.stdout
}

///|
fn wt_test_init_git_repo(repo_dir : String) -> Unit {
  mkdir_p(repo_dir, mode=0o755).unwrap()
  ignore(wt_test_run_ok(["git", "-C", repo_dir, "init", "-b", "main"]))
  ignore(
    wt_test_run_ok([
      "git", "-C", repo_dir, "config", "user.name", "Charles Hoskinson",
    ]),
  )
  ignore(
    wt_test_run_ok([
      "git", "-C", repo_dir, "config", "user.email",
      "charles.hoskinson@gmail.com",
    ]),
  )
  ignore(
    wt_test_run_ok(["git", "-C", repo_dir, "config", "commit.gpgsign", "false"]),
  )
  wt_test_write(path_join(repo_dir, "README.md"), "initial durable commit\n")
  ignore(wt_test_run_ok(["git", "-C", repo_dir, "add", "-A"]))
  ignore(
    wt_test_run_ok([
      "git", "-C", repo_dir, "-c", "core.fsync=all", "commit", "-m",
      "initial commit",
    ]),
  )
}

///|
fn wt_test_contains_str(arr : Array[String], needle : String) -> Bool {
  for x in arr {
    if x == needle {
      return true
    }
  }
  false
}

///|
test "src005_argv_builders_and_porcelain_parsers" {
  let add_argv = argv_worktree_add(
    "/ssd/repo",
    "/mnt/ai-scratch/wt-1",
    "feat-1",
    create_branch=true,
    start_point="main",
  )
  assert_true(wt_test_contains_str(add_argv, "core.fsync=all"))
  assert_true(wt_test_contains_str(add_argv, "core.fsyncMethod=fsync"))
  assert_true(wt_test_contains_str(add_argv, "worktree"))
  assert_true(wt_test_contains_str(add_argv, "-b"))
  assert_true(wt_test_contains_str(add_argv, "feat-1"))

  let commit_argv = argv_worktree_commit(
    "/mnt/ai-scratch/wt-1",
    "sync durable worktree commit",
    author_name="Charles Hoskinson",
    author_email="charles.hoskinson@gmail.com",
  )
  assert_true(wt_test_contains_str(commit_argv, "core.fsync=all"))
  assert_true(wt_test_contains_str(commit_argv, "core.fsyncMethod=fsync"))
  assert_true(wt_test_contains_str(commit_argv, "commit"))
  assert_true(
    wt_test_contains_str(commit_argv, "user.name=Charles Hoskinson"),
  )

  let porcelain =
    "worktree /ssd/repo\n" +
    "HEAD 1111111111111111111111111111111111111111\n" +
    "branch refs/heads/main\n" +
    "\n" +
    "worktree /mnt/ai-scratch/wt-detached\n" +
    "HEAD 2222222222222222222222222222222222222222\n" +
    "detached\n" +
    "locked active build\n" +
    "\n" +
    "worktree /mnt/ai-scratch/wt-gone\n" +
    "HEAD 3333333333333333333333333333333333333333\n" +
    "branch refs/heads/old\n" +
    "prunable gitdir file points to non-existent location\n"
  let parsed = parse_worktree_list_porcelain(porcelain)
  assert_eq(parsed.length(), 3)
  assert_eq(parsed[0].path, "/ssd/repo")
  assert_eq(parsed[0].branch, "main")
  assert_false(parsed[0].is_locked)
  assert_eq(parsed[1].path, "/mnt/ai-scratch/wt-detached")
  assert_true(parsed[1].is_detached)
  assert_true(parsed[1].is_locked)
  assert_eq(parsed[1].lock_reason, "active build")
  assert_true(parsed[2].is_prunable)
  assert_eq(parsed[2].branch, "old")

  let clean_st = parse_worktree_status_porcelain("/wt", "", true, "/ssd/repo/.git")
  assert_eq(clean_st.cleanliness, Clean)
  let dirty_st = parse_worktree_status_porcelain(
    "/wt",
    " M src/a.mbt\n?? untracked.txt\n",
    true,
    "/ssd/repo/.git",
  )
  assert_eq(dirty_st.cleanliness, Dirty)
  assert_eq(dirty_st.changed_files, ["src/a.mbt"])
  assert_eq(dirty_st.untracked_files, ["untracked.txt"])
}

///|
test "src005_linked_worktree_commit_survives_scratch_loss" {
  let root = wt_test_mktemp("git_persist")
  defer ignore(wt_remove_tree_safe(root, root))

  let ssd_repo = path_join(root, "ssd_repo")
  let scratch_wt = path_join(root, "scratch_ram/wt_feat")
  mkdir_p(path_join(root, "scratch_ram"), mode=0o755).unwrap()
  wt_test_init_git_repo(ssd_repo)

  // Add linked worktree on branch `feat-persist`.
  let entry = worktree_add(
    ssd_repo,
    scratch_wt,
    "feat-persist",
    create_branch=true,
  ).unwrap()
  assert_eq(entry.branch, "feat-persist")
  // Linked worktree MUST use a `.git` pointer file (objects/refs stay on SSD).
  assert_true(is_file(path_join(scratch_wt, ".git")))
  assert_false(is_dir(path_join(scratch_wt, ".git")))

  let st0 = worktree_status(scratch_wt).unwrap()
  assert_eq(st0.cleanliness, Clean)
  assert_true(st0.is_linked)
  assert_true(wt_is_equal_or_subpath(ssd_repo, st0.common_git_dir))

  // Write a reviewed change in scratch and verify dirty detection.
  wt_test_write(
    path_join(scratch_wt, "durable_note.txt"),
    "must survive volatile ramdisk loss\n",
  )
  let st1 = worktree_status(scratch_wt).unwrap()
  assert_eq(st1.cleanliness, Dirty)
  assert_eq(st1.untracked_files, ["durable_note.txt"])

  // Commit with core.fsync=all.
  let commit_sha = worktree_commit(
    scratch_wt,
    "commit reviewed scratch work",
    stage_all=true,
  ).unwrap()
  assert_eq(commit_sha.length(), 40)
  let st2 = worktree_status(scratch_wt).unwrap()
  assert_eq(st2.cleanliness, Clean)

  // Simulate total loss of the RAM scratch directory!
  wt_remove_tree_safe(root, path_join(root, "scratch_ram")).unwrap()
  assert_false(path_exists(scratch_wt))

  // Verify the commit object, tree content, and branch ref survive on SSD!
  let obj_type = wt_trim(
    wt_test_run_ok(["git", "-C", ssd_repo, "cat-file", "-t", commit_sha]),
  )
  assert_eq(obj_type, "commit")
  let ref_sha = wt_trim(
    wt_test_run_ok(["git", "-C", ssd_repo, "rev-parse", "refs/heads/feat-persist"]),
  )
  assert_eq(ref_sha, commit_sha)
  let recovered_body = wt_test_run_ok([
    "git", "-C", ssd_repo, "show", commit_sha + ":durable_note.txt",
  ])
  assert_eq(recovered_body, "must survive volatile ramdisk loss\n")

  // Prune stale worktree registration cleanly.
  ignore(worktree_prune(ssd_repo).unwrap())
  let after_list = worktree_list(ssd_repo).unwrap()
  assert_eq(after_list.length(), 1)
}

///|
test "src005_retire_worktrees_protects_dirty_busy_and_unmerged" {
  let root = wt_test_mktemp("git_retire")
  defer ignore(wt_remove_tree_safe(root, root))

  let ssd_repo = path_join(root, "ssd_repo")
  wt_test_init_git_repo(ssd_repo)

  let wt_clean = path_join(root, "wt_clean_merged")
  let wt_dirty = path_join(root, "wt_dirty")
  let wt_busy = path_join(root, "wt_busy")
  let wt_unmerged = path_join(root, "wt_unmerged")
  let wt_gone = path_join(root, "wt_gone")

  ignore(worktree_add(ssd_repo, wt_clean, "br-clean", create_branch=true).unwrap())
  ignore(worktree_add(ssd_repo, wt_dirty, "br-dirty", create_branch=true).unwrap())
  ignore(worktree_add(ssd_repo, wt_busy, "br-busy", create_branch=true).unwrap())
  ignore(
    worktree_add(ssd_repo, wt_unmerged, "br-unmerged", create_branch=true).unwrap(),
  )
  ignore(worktree_add(ssd_repo, wt_gone, "br-gone", create_branch=true).unwrap())

  // Make wt_dirty dirty (1 modified tracked + 1 untracked file).
  wt_test_write(path_join(wt_dirty, "README.md"), "uncommitted edit!\n")
  wt_test_write(path_join(wt_dirty, "wip.txt"), "do not destroy me\n")

  // Make wt_unmerged clean but unmerged ahead of main.
  wt_test_write(path_join(wt_unmerged, "feature.txt"), "unmerged feature\n")
  ignore(worktree_commit(wt_unmerged, "unmerged commit", stage_all=true).unwrap())

  // Simulate wt_gone directory vanished (prunable).
  wt_remove_tree_safe(root, wt_gone).unwrap()

  // Direct non-force remove on dirty worktree MUST fail safely!
  match worktree_remove(ssd_repo, wt_dirty, force=false) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError on dirty remove, got Ok")
    Err(e) => abort("expected WorkspaceScopeError on dirty remove, got Err(" + e.code() + "): " + e.message())
  }
  assert_eq(
    read_file_text(path_join(wt_dirty, "wip.txt")).unwrap(),
    "do not destroy me\n",
  )

  // Retire worktrees with wt_busy held by PID 4242.
  let report = retire_worktrees(
    ssd_repo,
    base_ref="main",
    busy_worktree_pids=[(wt_busy, 4242)],
    require_merged=true,
  ).unwrap()

  assert_eq(report.retired.length(), 1)
  assert_eq(wt_resolve_realpath(report.retired[0]), wt_clean)
  assert_false(path_exists(wt_clean))

  assert_eq(report.pruned.length(), 1)
  assert_eq(report.ineligible.length(), 3)

  // Verify dirty, busy, and unmerged worktrees all survived untouched!
  assert_true(is_dir(wt_dirty))
  assert_eq(
    read_file_text(path_join(wt_dirty, "wip.txt")).unwrap(),
    "do not destroy me\n",
  )
  assert_true(is_dir(wt_busy))
  assert_true(is_dir(wt_unmerged))

  let mut saw_dirty = false
  let mut saw_busy = false
  let mut saw_unmerged = false
  for item in report.ineligible {
    match item.reason {
      DirtyWorktree(n) => {
        assert_eq(n, 2)
        saw_dirty = true
      }
      BusyWorktree(pids) => {
        assert_eq(pids, [4242])
        saw_busy = true
      }
      UnmergedBranch(br) => {
        assert_eq(br, "br-unmerged")
        saw_unmerged = true
      }
      _ => ()
    }
  }
  assert_true(saw_dirty)
  assert_true(saw_busy)
  assert_true(saw_unmerged)
}

///|
test "src006_scan_rejects_git_symlinks_escaping_and_nested_mount" {
  let root = wt_test_mktemp("scan_guards")
  defer ignore(wt_remove_tree_safe(root, root))

  // 1. Valid directory with nested subdir, binary bytes, and empty file.
  let valid_dir = path_join(root, "valid_src")
  mkdir_p(path_join(valid_dir, "nested"), mode=0o755).unwrap()
  let bin_bytes = Bytes::from_array([
    b'\x00', b'\x01', b'\xff', b'\xfe', b'\x42',
  ])
  wt_write_file_bytes_sync(path_join(valid_dir, "nested/bin.dat"), bin_bytes).unwrap()
  wt_write_file_bytes_sync(
    path_join(valid_dir, "empty.txt"),
    Bytes::make(0, b'\x00'),
  ).unwrap()
  wt_test_write(path_join(valid_dir, "alpha.txt"), "hello world\n")

  let manifest = scan_directory_manifest(valid_dir).unwrap()
  assert_eq(manifest.entries.length(), 3)
  assert_eq(manifest.entries[0].rel_path, "alpha.txt")
  assert_eq(manifest.entries[1].rel_path, "empty.txt")
  assert_eq(manifest.entries[1].size_bytes, 0L)
  assert_eq(manifest.directories.length(), 1)
  assert_eq(manifest.directories[0].kind, "dir")
  assert_eq(manifest.entries[2].rel_path, "nested/bin.dat")
  assert_eq(manifest.entries[2].size_bytes, 5L)
  assert_eq(manifest.entries[2].sha256, bytes_to_hex(sha256_bytes(bin_bytes)))

  // 2. Reject top-level .git and nested .git; stage_directory must fail without creating staged_dir or reg_file!
  let git_src = path_join(root, "git_src")
  mkdir_p(path_join(git_src, ".git"), mode=0o755).unwrap()
  wt_test_write(path_join(git_src, "file.txt"), "keep untouched\n")
  let bad_staged = path_join(root, "should_not_exist_staged")
  let bad_reg = path_join(root, "should_not_exist.reg")
  match stage_directory(git_src, bad_staged, bad_reg) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError for .git dir, got Ok")
    Err(e) => abort("expected WorkspaceScopeError for .git dir, got Err(" + e.code() + "): " + e.message())
  }
  assert_false(path_exists(bad_staged))
  assert_false(path_exists(bad_reg))
  assert_eq(read_file_text(path_join(git_src, "file.txt")).unwrap(), "keep untouched\n")

  let nested_git = path_join(root, "nested_git_src")
  mkdir_p(path_join(nested_git, "sub/.git"), mode=0o755).unwrap()
  match scan_directory_manifest(nested_git) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError for nested .git, got Ok")
    Err(e) => abort("expected WorkspaceScopeError for nested .git, got Err(" + e.code() + "): " + e.message())
  }

  // 3. Reject symlinks inside directory tree without following them.
  let sym_src = path_join(root, "sym_src")
  mkdir_p(sym_src, mode=0o755).unwrap()
  wt_test_write(path_join(sym_src, "real.txt"), "real\n")
  ignore(
    wt_test_run_ok([
      "ln", "-s", "/etc/passwd", path_join(sym_src, "escape_link"),
    ]),
  )
  match stage_directory(sym_src, bad_staged, bad_reg) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError for symlink, got Ok")
    Err(e) => abort("expected WorkspaceScopeError for symlink, got Err(" + e.code() + "): " + e.message())
  }
  assert_false(path_exists(bad_staged))

  // 4. Reject escaping `..` paths.
  assert_false(is_safe_relative_path("../escape"))
  assert_false(is_safe_relative_path("a/../b"))
  match scan_directory_manifest(valid_dir + "/../valid_src") {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError for escaping '..' root, got Ok")
    Err(e) => abort("expected WorkspaceScopeError for escaping '..' root, got Err(" + e.code() + "): " + e.message())
  }

  // 5. Reject nested mount boundary (dev_id change on subdirectory).
  let nested_sub = path_join(valid_dir, "nested")
  match
    scan_directory_manifest_with_dev_probe(valid_dir, fn(p) {
      if wt_is_equal_or_subpath(nested_sub, p) {
        Ok(999999L)
      } else {
        Ok(100L)
      }
    }) {
    Err(WorkspaceScopeError(msg)) =>
      assert_true(wt_starts_with(msg, "nested mount boundary detected"))
    Ok(_) => abort("expected WorkspaceScopeError for nested mount dev_id change, got Ok")
    Err(e) => abort("expected WorkspaceScopeError for nested mount dev_id change, got Err(" + e.code() + "): " + e.message())
  }
}

///|
test "src006_stage_and_readonly_diff_preview" {
  let root = wt_test_mktemp("stage_diff")
  defer ignore(wt_remove_tree_safe(root, root))

  let origin = path_join(root, "origin")
  let staged = path_join(root, "staged")
  let reg_file = path_join(root, "workspace.reg")

  mkdir_p(path_join(origin, "sub"), mode=0o755).unwrap()
  wt_test_write(path_join(origin, "unchanged.txt"), "same\n")
  wt_test_write(path_join(origin, "staged_mod.txt"), "v1\n")
  wt_test_write(path_join(origin, "staged_del.txt"), "delete me\n")
  wt_test_write(path_join(origin, "origin_mod.txt"), "orig v1\n")
  wt_test_write(path_join(origin, "both_mod.txt"), "both v1\n")
  wt_test_write(path_join(origin, "origin_del.txt"), "orig del\n")

  let reg = stage_directory(origin, staged, reg_file).unwrap()
  assert_eq(reg.baseline.entries.length(), 6)
  assert_eq(reg.baseline.directories.length(), 1)

  // Verify registration round-trip persistence.
  let loaded = load_staged_registration(reg_file).unwrap()
  assert_eq(loaded.origin_dir, reg.origin_dir)
  assert_eq(loaded.staged_dir, reg.staged_dir)
  assert_eq(loaded.baseline.manifest_digest, reg.baseline.manifest_digest)

  // Apply edits on staged and external disk changes on origin.
  wt_test_write(path_join(staged, "sub/staged_add.txt"), "added in ram\n")
  wt_test_write(path_join(staged, "staged_mod.txt"), "v2\n") // same length (3 bytes)!
  remove_file(path_join(staged, "staged_del.txt")).unwrap()
  wt_test_write(path_join(staged, "both_mod.txt"), "both staged v2\n")

  wt_test_write(path_join(origin, "origin_add.txt"), "added on ssd\n")
  wt_test_write(path_join(origin, "origin_mod.txt"), "orig v2\n")
  wt_test_write(path_join(origin, "both_mod.txt"), "both origin v2\n")
  remove_file(path_join(origin, "origin_del.txt")).unwrap()

  // Snapshot origin before diff to prove ZERO writes to origin.
  let origin_before = scan_directory_manifest(origin).unwrap()
  let diff = diff_staged_workspace(origin, staged, reg.baseline).unwrap()
  let origin_after = scan_directory_manifest(origin).unwrap()
  assert_eq(origin_before, origin_after)

  assert_eq(diff.added, ["sub/staged_add.txt"])
  assert_eq(diff.modified, ["staged_mod.txt"])
  assert_eq(diff.deleted, ["staged_del.txt"])
  assert_eq(diff.conflicts.length(), 4)
  assert_eq(diff.conflicts[0].rel_path, "both_mod.txt")
  assert_eq(diff.conflicts[0].kind, BothModified)
  assert_eq(diff.conflicts[1].rel_path, "origin_add.txt")
  assert_eq(diff.conflicts[1].kind, OriginAdded)
  assert_eq(diff.conflicts[2].rel_path, "origin_del.txt")
  assert_eq(diff.conflicts[2].kind, OriginDeleted)
  assert_eq(diff.conflicts[3].rel_path, "origin_mod.txt")
  assert_eq(diff.conflicts[3].kind, OriginModified)
}

///|
test "src007_managed_flush_conflicts_writer_locks_and_deletion_auth" {
  let root = wt_test_mktemp("managed_flush")
  defer ignore(wt_remove_tree_safe(root, root))

  let seed = path_join(root, "seed")
  let managed = path_join(root, "managed_origin")
  let staged = path_join(root, "staged_ws")
  let reg_file = path_join(root, "ws.reg")

  mkdir_p(seed, mode=0o755).unwrap()
  wt_test_write(path_join(seed, "a.txt"), "alpha v1\n")
  wt_test_write(path_join(seed, "b.txt"), "beta v1\n")

  // Unmanaged origin cannot use atomic managed flush.
  match flush_staged_managed(seed, seed, scan_directory_manifest(seed).unwrap()) {
    Err(UnsupportedOperation(_)) => ()
    Ok(_) => abort("expected UnsupportedOperation for unmanaged origin, got Ok")
    Err(e) => abort("expected UnsupportedOperation for unmanaged origin, got Err(" + e.code() + "): " + e.message())
  }

  // Initialize managed origin (`gen-1`) and stage it.
  let init_rep = init_managed_origin(managed, seed).unwrap()
  assert_eq(init_rep.committed_generation, "gen-1")
  assert_eq(init_rep.committed_gen_number, 1L)

  let reg = stage_managed_origin(managed, staged, reg_file).unwrap()

  // Writer exclusion check (SSD lock and scratch lock).
  let ssd_lock = path_join(managed, ".writer.lock")
  let ssd_fd = flock_acquire(ssd_lock).unwrap()
  match flush_staged_managed(managed, staged, reg.baseline) {
    Err(AuthorityConflict(_)) => ()
    Ok(_) => abort("expected AuthorityConflict on held SSD lock, got Ok")
    Err(e) => abort("expected AuthorityConflict on held SSD lock, got Err(" + e.code() + "): " + e.message())
  }
  flock_release(ssd_fd).unwrap()
  assert_true(is_file(ssd_lock))

  let scratch_lock = reg.staged_dir + ".writer.lock"
  let scratch_fd = flock_acquire(scratch_lock).unwrap()
  match flush_staged_managed(managed, staged, reg.baseline) {
    Err(AuthorityConflict(_)) => ()
    Ok(_) => abort("expected AuthorityConflict on held scratch lock, got Ok")
    Err(e) => abort("expected AuthorityConflict on held scratch lock, got Err(" + e.code() + "): " + e.message())
  }
  match
    checkpoint_staged_workspace(
      "locked",
      staged,
      path_join(root, "checkpoints"),
    ) {
    Err(AuthorityConflict(_)) => ()
    _ => abort("checkpoint must honor the flush writer lock")
  }
  flock_release(scratch_fd).unwrap()
  assert_true(is_file(scratch_lock))

  // Normal clean flush (add + modify, no deletions, no conflicts) -> gen-2.
  wt_test_write(path_join(staged, "a.txt"), "alpha v2\n")
  wt_test_write(path_join(staged, "c.txt"), "gamma v1\n")
  let flush2 = flush_staged_managed(managed, staged, reg.baseline).unwrap()
  assert_eq(flush2.previous_generation, "gen-1")
  assert_eq(flush2.new_generation, "gen-2")
  assert_eq(flush2.status, Committed)
  assert_eq(
    read_file_text(path_join(flush2.new_generation_dir, "a.txt")).unwrap(),
    "alpha v2\n",
  )
  // Previous complete generation gen-1 MUST still be retained!
  let rec2 = recover_managed_origin(managed).unwrap()
  assert_eq(rec2.committed_generation, "gen-2")
  assert_eq(rec2.prior_complete_generations.length(), 1)
  assert_eq(rec2.prior_complete_generations[0].name, "gen-1")

  // Simulate disk conflict: try flushing with stale gen-1 baseline while origin is now at gen-2!
  wt_test_write(path_join(staged, "a.txt"), "alpha v3_staged\n")
  match flush_staged_managed(managed, staged, reg.baseline) {
    Err(StaleGeneration(_)) => ()
    Ok(_) => abort("expected StaleGeneration on disk conflict, got Ok")
    Err(e) => abort("expected StaleGeneration on disk conflict, got Err(" + e.code() + "): " + e.message())
  }
  // Verify prior durable gen-2 and staged edits are BOTH preserved!
  assert_eq(
    recover_managed_origin(managed).unwrap().committed_generation,
    "gen-2",
  )
  assert_eq(
    read_file_text(path_join(staged, "a.txt")).unwrap(),
    "alpha v3_staged\n",
  )

  // Deletion scope: delete `b.txt` against current gen-2 baseline.
  remove_file(path_join(staged, "b.txt")).unwrap()
  // 1) Without owner authorization -> OwnerActionRequired.
  match flush_staged_managed(managed, staged, flush2.new_manifest) {
    Err(OwnerActionRequired(_)) => ()
    Ok(_) => abort("expected OwnerActionRequired for deletion, got Ok")
    Err(e) => abort("expected OwnerActionRequired for deletion, got Err(" + e.code() + "): " + e.message())
  }
  // 2) With mismatched/wrong digest -> AuthorizationDenied.
  match
    flush_staged_managed(
      managed,
      staged,
      flush2.new_manifest,
      owner_delete_manifest_digest="0000000000000000000000000000000000000000000000000000000000000000",
    ) {
    Err(AuthorizationDenied(_)) => ()
    Ok(_) => abort("expected AuthorizationDenied for mismatched digest, got Ok")
    Err(e) => abort("expected AuthorizationDenied for mismatched digest, got Err(" + e.code() + "): " + e.message())
  }
  // 3) Review diff and authorize exact reviewed plan digest -> succeeds, publishes gen-3!
  let reviewed = diff_managed_staged_workspace(
    managed,
    staged,
    flush2.new_manifest,
  ).unwrap()
  assert_eq(reviewed.deleted, ["b.txt"])
  let flush3 = flush_staged_managed(
    managed,
    staged,
    flush2.new_manifest,
    owner_delete_manifest_digest=reviewed.plan_digest,
  ).unwrap()
  assert_eq(flush3.new_generation, "gen-3")
  assert_eq(flush3.previous_generation, "gen-2")
  assert_false(path_exists(path_join(flush3.new_generation_dir, "b.txt")))
  // Prior complete generation gen-2 still retains `b.txt` for recovery!
  assert_true(is_file(path_join(managed, "generations/gen-2/b.txt")))
}

///|
test "src007_publication_barriers_and_crash_recovery" {
  let root = wt_test_mktemp("flush_barriers")
  defer ignore(wt_remove_tree_safe(root, root))

  let seed = path_join(root, "seed")
  let managed = path_join(root, "managed_origin")
  let staged = path_join(root, "staged_ws")
  let reg_file = path_join(root, "ws.reg")

  mkdir_p(seed, mode=0o755).unwrap()
  wt_test_write(path_join(seed, "f1.txt"), "one\n")
  wt_test_write(path_join(seed, "f2.txt"), "two\n")
  wt_test_write(path_join(seed, "f3.txt"), "three\n")
  wt_test_write(path_join(seed, "f4.txt"), "four\n")

  ignore(init_managed_origin(managed, seed).unwrap())
  let reg = stage_managed_origin(managed, staged, reg_file).unwrap()
  wt_test_write(path_join(staged, "f1.txt"), "one-updated\n")

  // Barrier 1: Crash during tree copy -> gen-2 is partial/incomplete, gen-1 remains committed!
  match
    flush_staged_managed_at_barrier(
      managed,
      staged,
      reg.baseline,
      CrashDuringTreeCopy,
    ) {
    Err(StorageError(_)) => ()
    Ok(_) => abort("expected simulated crash error at Barrier 1, got Ok")
    Err(e) => abort("expected simulated crash error at Barrier 1, got Err(" + e.code() + "): " + e.message())
  }
  let r1 = recover_managed_origin(managed).unwrap()
  assert_eq(r1.committed_generation, "gen-1")
  assert_eq(r1.incomplete_generations.length(), 1)
  assert_eq(r1.incomplete_generations[0].name, "gen-2")
  assert_eq(r1.incomplete_generations[0].health, IncompletePartial)
  assert_eq(r1.proposed_complete_generations.length(), 0)

  // Barrier 2: Crash after complete tree copy, before completion marker -> gen-3 is incomplete!
  match
    flush_staged_managed_at_barrier(
      managed,
      staged,
      reg.baseline,
      CrashAfterTreeBeforeMark,
    ) {
    Err(StorageError(_)) => ()
    Ok(_) => abort("expected simulated crash error at Barrier 2, got Ok")
    Err(e) => abort("expected simulated crash error at Barrier 2, got Err(" + e.code() + "): " + e.message())
  }
  let r2 = recover_managed_origin(managed).unwrap()
  assert_eq(r2.committed_generation, "gen-1")
  assert_eq(r2.incomplete_generations.length(), 2)
  assert_eq(r2.incomplete_generations[1].name, "gen-3")
  assert_eq(r2.proposed_complete_generations.length(), 0)

  // Barrier 3: Crash after completion marker, before current.gen pointer swap ->
  // gen-4 is CompleteProposed while gen-1 remains CommittedCurrent!
  match
    flush_staged_managed_at_barrier(
      managed,
      staged,
      reg.baseline,
      CrashAfterMarkBeforeSwap,
    ) {
    Err(StorageError(_)) => ()
    Ok(_) => abort("expected simulated crash error at Barrier 3, got Ok")
    Err(e) => abort("expected simulated crash error at Barrier 3, got Err(" + e.code() + "): " + e.message())
  }
  let r3 = recover_managed_origin(managed).unwrap()
  assert_eq(r3.committed_generation, "gen-1")
  assert_eq(r3.proposed_complete_generations.length(), 1)
  assert_eq(r3.proposed_complete_generations[0].name, "gen-4")
  assert_eq(r3.proposed_complete_generations[0].health, CompleteProposed)
  assert_eq(r3.incomplete_generations.length(), 2)

  // Barrier 4: Crash after atomic pointer swap, before parent dir fsync ->
  // classified as UncertainPostSwitch, resolved cleanly against durable state as gen-5!
  let res4 = flush_staged_managed_at_barrier(
    managed,
    staged,
    reg.baseline,
    CrashAfterSwapBeforeDirSync,
  ).unwrap()
  assert_eq(res4.new_generation, "gen-5")
  match res4.status {
    UncertainPostSwitch(_) => ()
    Committed => abort("expected UncertainPostSwitch at Barrier 4")
  }
  let r4 = recover_managed_origin(managed).unwrap()
  assert_eq(r4.committed_generation, "gen-5")
  assert_eq(r4.prior_complete_generations.length(), 2) // gen-1 and gen-4
  assert_eq(r4.incomplete_generations.length(), 2) // gen-2 and gen-3

  // Verify recovery NEVER treats a partial/unmarked generation as committed even if current.gen is tampered!
  write_file_atomic(
    path_join(managed, "current.gen"),
    "SELUNE_CURRENT_GEN_V1\ngeneration=gen-2\nmanifest_digest=" +
    r4.committed_digest +
    "\n",
    mode=0o644,
  ).unwrap()
  match recover_managed_origin(managed) {
    Err(CorruptStorage(_)) => ()
    Ok(_) => abort("expected CorruptStorage when current.gen points to partial gen-2, got Ok")
    Err(e) => abort("expected CorruptStorage when current.gen points to partial gen-2, got Err(" + e.code() + "): " + e.message())
  }
}

///|
test "src008_checkpoints_four_complete_plus_interrupted_retention_and_restore" {
  let root = wt_test_mktemp("checkpoints")
  defer ignore(wt_remove_tree_safe(root, root))

  let staged = path_join(root, "staged")
  let ckpt_root = path_join(root, "checkpoints")
  let restore_dir = path_join(root, "restored")
  mkdir_p(staged, mode=0o755).unwrap()

  let ws_id = "ws-alpha"
  // Create 4 verified complete checkpoints (using keep_count=10 temporarily so all 4 exist together).
  wt_test_write(path_join(staged, "doc.txt"), "gen-1\n")
  let c1 = checkpoint_staged_workspace(ws_id, staged, ckpt_root, keep_count=10).unwrap()
  assert_eq(c1.created.checkpoint_id, "ckpt-000001")

  wt_test_write(path_join(staged, "doc.txt"), "gen-2\n")
  let c2 = checkpoint_staged_workspace(ws_id, staged, ckpt_root, keep_count=10).unwrap()
  assert_eq(c2.created.checkpoint_id, "ckpt-000002")

  wt_test_write(path_join(staged, "doc.txt"), "gen-3\n")
  let c3 = checkpoint_staged_workspace(ws_id, staged, ckpt_root, keep_count=10).unwrap()
  assert_eq(c3.created.checkpoint_id, "ckpt-000003")

  wt_test_write(path_join(staged, "doc.txt"), "gen-4\n")
  let c4 = checkpoint_staged_workspace(ws_id, staged, ckpt_root, keep_count=10).unwrap()
  assert_eq(c4.created.checkpoint_id, "ckpt-000004")

  // Simulate 1 interrupted checkpoint during graceful shutdown (tree partially written, NO .complete.sha256!).
  let interrupted_tree = path_join(ckpt_root, ws_id + "/ckpt-000005/tree")
  mkdir_p(interrupted_tree, mode=0o755).unwrap()
  wt_test_write(path_join(interrupted_tree, "doc.txt"), "partial-interrupted\n")

  // Run default retention (keep_count=3) on 4 complete + 1 interrupted checkpoints!
  let ret = prune_checkpoints(ws_id, ckpt_root, keep_count=3).unwrap()
  assert_eq(ret.retired, ["ckpt-000001"])
  assert_eq(ret.retained.length(), 3)
  assert_eq(ret.retained[0].checkpoint_id, "ckpt-000002")
  assert_eq(ret.retained[1].checkpoint_id, "ckpt-000003")
  assert_eq(ret.retained[2].checkpoint_id, "ckpt-000004")
  assert_eq(ret.ignored_incomplete, ["ckpt-000005"])
  // Interrupted copy MUST NOT have retired ckpt-000002!
  assert_false(path_exists(c1.created.checkpoint_dir))
  assert_true(is_dir(c2.created.checkpoint_dir))
  assert_true(is_dir(c3.created.checkpoint_dir))
  assert_true(is_dir(c4.created.checkpoint_dir))

  // Simulate additional unsaved edits after ckpt-000004, then RAM mount loss & restore!
  wt_test_write(path_join(staged, "doc.txt"), "gen-5-unsaved-after-ckpt\n")
  wt_test_write(path_join(staged, "extra_unsaved.txt"), "lost in crash\n")
  let post_manifest = scan_directory_manifest(staged).unwrap()

  let restored = restore_latest_checkpoint(
    ws_id,
    ckpt_root,
    restore_dir,
    post_checkpoint_manifest=post_manifest,
  ).unwrap()
  // Restore MUST select ckpt-000004 (latest verified complete), ignoring interrupted ckpt-000005!
  assert_eq(restored.restored_checkpoint.checkpoint_id, "ckpt-000004")
  assert_eq(restored.ignored_incomplete, ["ckpt-000005"])
  assert_eq(
    read_file_text(path_join(restore_dir, "doc.txt")).unwrap(),
    "gen-4\n",
  )
  assert_eq(
    restored.unsaved_changes_after_checkpoint,
    ["modified:doc.txt", "added:extra_unsaved.txt"],
  )

  // Next checkpoint after interrupted ckpt-000005 advances to ckpt-000006 without colliding,
  // and default keep_count=3 retains [ckpt-000003, ckpt-000004, ckpt-000006]!
  let c6 = checkpoint_staged_workspace(ws_id, staged, ckpt_root).unwrap()
  assert_eq(c6.created.checkpoint_id, "ckpt-000006")
  assert_eq(c6.retention.retained.length(), 3)
  assert_eq(c6.retention.retained[0].checkpoint_id, "ckpt-000003")
  assert_eq(c6.retention.retained[1].checkpoint_id, "ckpt-000004")
  assert_eq(c6.retention.retained[2].checkpoint_id, "ckpt-000006")
  assert_eq(c6.retention.ignored_incomplete, ["ckpt-000005"])
}

///|
test "src009_scoped_cache_purge_and_busy_teardown_safety" {
  let root = path_join("/dev/shm", "selune_purge_" + os_random_hex(16).unwrap())
  mkdir_p(root, mode=0o700).unwrap()
  defer ignore(wt_remove_tree_safe(root, root))

  let uv_cache = path_join(root, "caches/uv")
  let pytest_cache = path_join(root, "caches/pytest")
  let active_wt = path_join(root, "worktrees/wt-active")
  let ctx_dir = path_join(root, "context")

  mkdir_p(uv_cache, mode=0o755).unwrap()
  mkdir_p(pytest_cache, mode=0o755).unwrap()
  mkdir_p(active_wt, mode=0o755).unwrap()
  mkdir_p(ctx_dir, mode=0o755).unwrap()

  wt_test_write(path_join(uv_cache, "wheel.bin"), "rebuildable cache\n")
  wt_test_write(path_join(pytest_cache, "nodeids"), "rebuildable\n")
  wt_test_write(path_join(active_wt, "sentinel.txt"), "active worktree data\n")
  wt_test_write(path_join(ctx_dir, "projection.db"), "active context data\n")
  ignore(
    wt_test_run_ok([
      "ln", "-s", active_wt, path_join(root, "caches/bad_symlink"),
    ]),
  )

  let unregistered = plan_scoped_cache_purge(root, ["caches/uv"], [], ctx_dir).unwrap()
  match execute_scoped_cache_purge(unregistered, unregistered.plan_digest) {
    Err(MountInvalid(_)) => ()
    _ => abort("purge must require the registered tmpfs device ID")
  }
  assert_true(path_exists(uv_cache))
  let wrong_device = stat_mount(root).unwrap().dev_id + 1L
  match
    plan_scoped_cache_purge(
      root,
      ["caches/uv"],
      [],
      ctx_dir,
      expected_dev_id=wrong_device,
    ) {
    Err(MountInvalid(_)) => ()
    _ => abort("purge must reject a different device")
  }
  assert_true(path_exists(uv_cache))

  let expected_dev_id = stat_mount(root).unwrap().dev_id
  let plan = plan_scoped_cache_purge(
    root,
    [
      "caches/uv",
      "caches/pytest",
      "worktrees/wt-active",
      "worktrees",
      "context",
      "../escape",
      "caches/bad_symlink",
      "caches/nonexistent",
    ],
    [active_wt],
    ctx_dir,
    expected_dev_id~,
  ).unwrap()

  assert_eq(plan.eligible_paths, [pytest_cache, uv_cache])
  assert_eq(plan.skipped.length(), 6)

  // Wrong confirmation digest must NOT delete anything.
  match execute_scoped_cache_purge(plan, "wrong-digest") {
    Err(AuthorizationDenied(_)) => ()
    Ok(_) => abort("expected AuthorizationDenied, got Ok")
    Err(e) => abort("expected AuthorizationDenied, got Err(" + e.code() + "): " + e.message())
  }
  assert_true(path_exists(uv_cache))

  // Confirmed digest deletes ONLY eligible caches; active worktrees & context remain intact!
  let removed = execute_scoped_cache_purge(plan, plan.plan_digest).unwrap()
  assert_eq(removed, [pytest_cache, uv_cache])
  assert_false(path_exists(uv_cache))
  assert_false(path_exists(pytest_cache))
  assert_eq(
    read_file_text(path_join(active_wt, "sentinel.txt")).unwrap(),
    "active worktree data\n",
  )
  assert_eq(
    read_file_text(path_join(ctx_dir, "projection.db")).unwrap(),
    "active context data\n",
  )

  // Teardown safety checks (NEVER lazy unmount!).
  let clean_rep = check_teardown_safety([], [], false)
  assert_eq(clean_rep.verdict, Allowed)
  assert_true(clean_rep.is_safe_to_unmount)
  assert_false(clean_rep.allow_lazy_unmount)
  assert_eq(clean_rep.unmount_argv, ["umount", "--", "/mnt/ai-scratch"])

  let dirty_blocked = check_teardown_safety(["/mnt/ai-scratch/ws-1"], [], false)
  assert_eq(dirty_blocked.verdict, BlockedBusyOrDirty)
  assert_false(dirty_blocked.is_safe_to_unmount)
  assert_false(dirty_blocked.allow_lazy_unmount)
  assert_eq(dirty_blocked.unmount_argv, [])
  match require_teardown_safe(["/mnt/ai-scratch/ws-1"], [], false) {
    Err(OwnerActionRequired(_)) => ()
    Ok(_) => abort("expected OwnerActionRequired for dirty teardown, got Ok")
    Err(e) => abort("expected OwnerActionRequired for dirty teardown, got Err(" + e.code() + "): " + e.message())
  }

  let dirty_accepted = check_teardown_safety(["/mnt/ai-scratch/ws-1"], [], true)
  assert_eq(dirty_accepted.verdict, AllowedWithOwnerAcceptedLoss)
  assert_true(dirty_accepted.is_safe_to_unmount)
  assert_false(dirty_accepted.allow_lazy_unmount)
  assert_eq(dirty_accepted.unmount_argv, ["umount", "--", "/mnt/ai-scratch"])

  // Active PIDs ALWAYS block teardown even when owner_accepted_loss=true (no lazy unmount!).
  let busy_blocked = check_teardown_safety([], [1234, 5678], true)
  assert_eq(busy_blocked.verdict, BlockedBusyOrDirty)
  assert_false(busy_blocked.is_safe_to_unmount)
  assert_false(busy_blocked.allow_lazy_unmount)
  assert_eq(busy_blocked.unmount_argv, [])
  match require_teardown_safe([], [1234], true) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError for busy PID teardown, got Ok")
    Err(e) => abort("expected WorkspaceScopeError for busy PID teardown, got Err(" + e.code() + "): " + e.message())
  }

  // Lazy unmount flags are strictly forbidden.
  match assert_no_lazy_unmount(["umount", "-l", "/mnt/ai-scratch"]) {
    Err(UnsupportedOperation(_)) => ()
    Ok(_) => abort("expected UnsupportedOperation for -l, got Ok")
    Err(e) => abort("expected UnsupportedOperation for -l, got Err(" + e.code() + "): " + e.message())
  }
  match assert_no_lazy_unmount(["umount", "--lazy", "/mnt/ai-scratch"]) {
    Err(UnsupportedOperation(_)) => ()
    Ok(_) => abort("expected UnsupportedOperation for --lazy, got Ok")
    Err(e) => abort("expected UnsupportedOperation for --lazy, got Err(" + e.code() + "): " + e.message())
  }
  match assert_no_lazy_unmount(["umount", "-fl", "/mnt/ai-scratch"]) {
    Err(UnsupportedOperation(_)) => ()
    Ok(_) => abort("expected UnsupportedOperation for -fl, got Ok")
    Err(e) => abort("expected UnsupportedOperation for -fl, got Err(" + e.code() + "): " + e.message())
  }
  assert_no_lazy_unmount(["umount", "--", "/mnt/ai-scratch"]).unwrap()
}

///|
test "src005_standalone_repo_guard_and_locked_worktree_protection" {
  let root = wt_test_mktemp("git_locked")
  defer ignore(wt_remove_tree_safe(root, root))

  let ssd_repo = path_join(root, "ssd_repo")
  wt_test_init_git_repo(ssd_repo)

  // Standalone repo (`.git` is a directory, not linked file) MUST be rejected by worktree_commit and worktree_remove.
  wt_test_write(path_join(ssd_repo, "README.md"), "direct edit\n")
  match worktree_commit(ssd_repo, "should fail on standalone repo", stage_all=true) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError on standalone worktree_commit, got Ok")
    Err(e) => abort("expected WorkspaceScopeError, got Err(" + e.code() + "): " + e.message())
  }
  match worktree_remove(ssd_repo, ssd_repo, force=true) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError on main repo remove, got Ok")
    Err(e) => abort("expected WorkspaceScopeError, got Err(" + e.code() + "): " + e.message())
  }

  // Create a clean merged linked worktree and lock it via `git worktree lock`.
  let wt_locked = path_join(root, "wt_locked")
  ignore(worktree_add(ssd_repo, wt_locked, "br-locked", create_branch=true).unwrap())
  ignore(
    wt_test_run_ok([
      "git", "-C", ssd_repo, "worktree", "lock", "--reason", "pinned by owner",
      wt_locked,
    ]),
  )

  let rep = retire_worktrees(ssd_repo, base_ref="main", require_merged=true).unwrap()
  assert_eq(rep.retired.length(), 0)
  assert_eq(rep.ineligible.length(), 1)
  match rep.ineligible[0].reason {
    LockedWorktree(reason) => assert_eq(reason, "pinned by owner")
    _ => abort("expected LockedWorktree reason")
  }
  assert_true(is_dir(wt_locked))
}

///|
test "src006_same_mtime_detection_fifo_symlink_root_and_tampered_reg" {
  let root = wt_test_mktemp("same_mtime")
  defer ignore(wt_remove_tree_safe(root, root))

  let origin = path_join(root, "origin")
  let staged = path_join(root, "staged")
  let reg_file = path_join(root, "ws.reg")
  mkdir_p(origin, mode=0o755).unwrap()
  wt_test_write(path_join(origin, "data.txt"), "AAAA")
  ignore(wt_test_run_ok(["touch", "-d", "@1700000000", path_join(origin, "data.txt")]))

  let reg = stage_directory(origin, staged, reg_file).unwrap()

  // Overwrite staged file with SAME byte length (4 bytes) and IDENTICAL mtime_ns!
  wt_test_write(path_join(staged, "data.txt"), "BBBB")
  ignore(wt_test_run_ok(["touch", "-d", "@1700000000", path_join(staged, "data.txt")]))
  assert_eq(
    file_mtime_ns(path_join(origin, "data.txt")),
    file_mtime_ns(path_join(staged, "data.txt")),
  )
  assert_eq(
    file_size(path_join(origin, "data.txt")),
    file_size(path_join(staged, "data.txt")),
  )

  // Content SHA-256 manifest MUST STILL detect the modification despite identical size & mtime!
  let diff = diff_staged_workspace(origin, staged, reg.baseline).unwrap()
  assert_eq(diff.modified, ["data.txt"])
  assert_eq(diff.conflicts.length(), 0)

  // Tampering with registration file MUST be detected on load!
  let raw_reg = read_file_text(reg_file).unwrap()
  write_file_atomic(reg_file, raw_reg + "ENTRY 4 0 " + sha256_hex("x") + " injected.txt\n").unwrap()
  match load_staged_registration(reg_file) {
    Err(CorruptStorage(_)) => ()
    Ok(_) => abort("expected CorruptStorage for tampered registration, got Ok")
    Err(e) => abort("expected CorruptStorage, got Err(" + e.code() + "): " + e.message())
  }

  // Symlink as root_dir MUST be rejected.
  let sym_root = path_join(root, "sym_root")
  ignore(wt_test_run_ok(["ln", "-s", origin, sym_root]))
  match scan_directory_manifest(sym_root) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError for symlink root, got Ok")
    Err(e) => abort("expected WorkspaceScopeError, got Err(" + e.code() + "): " + e.message())
  }

  // FIFO special file inside directory MUST be rejected.
  let fifo_dir = path_join(root, "fifo_dir")
  mkdir_p(fifo_dir, mode=0o755).unwrap()
  ignore(wt_test_run_ok(["mkfifo", path_join(fifo_dir, "pipe.fifo")]))
  match scan_directory_manifest(fifo_dir) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("expected WorkspaceScopeError for FIFO special file, got Ok")
    Err(e) => abort("expected WorkspaceScopeError, got Err(" + e.code() + "): " + e.message())
  }
}

///|
test "src007_owner_authorized_conflict_override_and_stale_digest_rejection" {
  let root = wt_test_mktemp("conflict_override")
  defer ignore(wt_remove_tree_safe(root, root))

  let seed = path_join(root, "seed")
  let managed = path_join(root, "managed")
  let staged_a = path_join(root, "staged_a")
  let staged_b = path_join(root, "staged_b")
  mkdir_p(seed, mode=0o755).unwrap()
  wt_test_write(path_join(seed, "cfg.txt"), "v1\n")

  ignore(init_managed_origin(managed, seed).unwrap())
  let reg_a = stage_managed_origin(managed, staged_a, path_join(root, "a.reg")).unwrap()
  let reg_b = stage_managed_origin(managed, staged_b, path_join(root, "b.reg")).unwrap()

  // Writer A publishes gen-2 cleanly.
  wt_test_write(path_join(staged_a, "cfg.txt"), "v2_from_a\n")
  let flush_a = flush_staged_managed(managed, staged_a, reg_a.baseline).unwrap()
  assert_eq(flush_a.new_generation, "gen-2")

  // Writer B edits its stale gen-1 workspace -> conflict!
  wt_test_write(path_join(staged_b, "cfg.txt"), "v2_from_b\n")
  let review_b = diff_managed_staged_workspace(managed, staged_b, reg_b.baseline).unwrap()
  assert_eq(review_b.conflicts.length(), 1)
  assert_eq(review_b.conflicts[0].kind, BothModified)

  // Now Writer A publishes gen-3 BEFORE Writer B applies its earlier authorization!
  wt_test_write(path_join(staged_a, "cfg.txt"), "v3_from_a\n")
  let flush_a3 = flush_staged_managed(managed, staged_a, flush_a.new_manifest).unwrap()
  assert_eq(flush_a3.new_generation, "gen-3")

  // Reusing Writer B's earlier review digest MUST be rejected because origin changed again!
  match
    flush_staged_managed(
      managed,
      staged_b,
      reg_b.baseline,
      owner_delete_manifest_digest=review_b.plan_digest,
    ) {
    Err(AuthorizationDenied(_)) => ()
    Ok(_) => abort("expected AuthorizationDenied when reusing stale conflict digest, got Ok")
    Err(e) => abort("expected AuthorizationDenied, got Err(" + e.code() + "): " + e.message())
  }

  // Freshly reviewed digest against gen-3 succeeds and retains gen-3 as prior generation!
  let review_b2 = diff_managed_staged_workspace(managed, staged_b, reg_b.baseline).unwrap()
  let flush_b = flush_staged_managed(
    managed,
    staged_b,
    reg_b.baseline,
    owner_delete_manifest_digest=review_b2.plan_digest,
  ).unwrap()
  assert_eq(flush_b.new_generation, "gen-4")
  assert_eq(flush_b.previous_generation, "gen-3")
  assert_eq(
    read_file_text(path_join(flush_b.new_generation_dir, "cfg.txt")).unwrap(),
    "v2_from_b\n",
  )
  assert_eq(
    read_file_text(path_join(managed, "generations/gen-3/cfg.txt")).unwrap(),
    "v3_from_a\n",
  )
}

///|
test "src008_tampered_checkpoint_ignored_and_unsafe_workspace_id_rejected" {
  let root = wt_test_mktemp("ckpt_tamper")
  defer ignore(wt_remove_tree_safe(root, root))

  let staged = path_join(root, "staged")
  let ckpt_root = path_join(root, "ckpts")
  let restore_dir = path_join(root, "restored")
  mkdir_p(staged, mode=0o755).unwrap()
  wt_test_write(path_join(staged, "state.txt"), "clean-1\n")

  // Unsafe workspace IDs must be rejected immediately.
  match checkpoint_staged_workspace("../escape", staged, ckpt_root) {
    Err(InvalidInput(_)) => ()
    Ok(_) => abort("expected InvalidInput for ../escape, got Ok")
    Err(e) => abort("expected InvalidInput, got Err(" + e.code() + "): " + e.message())
  }
  match checkpoint_staged_workspace("bad/id", staged, ckpt_root) {
    Err(InvalidInput(_)) => ()
    Ok(_) => abort("expected InvalidInput for bad/id, got Ok")
    Err(e) => abort("expected InvalidInput, got Err(" + e.code() + "): " + e.message())
  }

  let ws = "ws-tamper"
  let c1 = checkpoint_staged_workspace(ws, staged, ckpt_root, keep_count=3).unwrap()
  wt_test_write(path_join(staged, "state.txt"), "clean-2\n")
  let c2 = checkpoint_staged_workspace(ws, staged, ckpt_root, keep_count=3).unwrap()
  wt_test_write(path_join(staged, "state.txt"), "clean-3\n")
  let c3 = checkpoint_staged_workspace(ws, staged, ckpt_root, keep_count=3).unwrap()
  wt_test_write(path_join(staged, "state.txt"), "clean-4\n")
  let c4 = checkpoint_staged_workspace(ws, staged, ckpt_root, keep_count=10).unwrap()

  // Tamper with c4's tree file AFTER its .complete.sha256 marker was written!
  wt_test_write(path_join(c4.created.tree_dir, "state.txt"), "corrupted-bytes\n")

  // Retention MUST treat tampered ckpt-000004 as incomplete/corrupt and keep all 3 good checkpoints [1, 2, 3]!
  let ret = prune_checkpoints(ws, ckpt_root, keep_count=3).unwrap()
  assert_eq(ret.retired.length(), 0)
  assert_eq(ret.retained.length(), 3)
  assert_eq(ret.retained[0].checkpoint_id, c1.created.checkpoint_id)
  assert_eq(ret.retained[1].checkpoint_id, c2.created.checkpoint_id)
  assert_eq(ret.retained[2].checkpoint_id, c3.created.checkpoint_id)
  assert_eq(ret.ignored_incomplete, [c4.created.checkpoint_id])

  // Restore MUST skip tampered ckpt-000004 and restore verified ckpt-000003!
  let restored = restore_latest_checkpoint(ws, ckpt_root, restore_dir).unwrap()
  assert_eq(restored.restored_checkpoint.checkpoint_id, "ckpt-000003")
  assert_eq(
    read_file_text(path_join(restore_dir, "state.txt")).unwrap(),
    "clean-3\n",
  )
}

///|
test "h1 flock is held across processes and released without removing the inode" {
  let root = wt_test_mktemp("flock")
  defer ignore(wt_remove_tree_safe(root, root))
  let lock = path_join(root, ".writer.lock")
  let fd = flock_acquire(lock).unwrap()
  let interleaved = run_argv(["flock", "-n", lock, "/bin/true"]).unwrap()
  flock_release(fd).unwrap()
  assert_eq(interleaved.returncode, 1)
  assert_true(is_file(lock))
  assert_eq(run_argv(["flock", "-n", lock, "/bin/true"]).unwrap().returncode, 0)
  flock_release(flock_acquire(lock).unwrap()).unwrap()
}

///|
test "h1 stage flush and checkpoint retain modes and empty directories" {
  let root = wt_test_mktemp("mode")
  defer ignore(wt_remove_tree_safe(root, root))
  let seed = path_join(root, "seed")
  let origin = path_join(root, "origin")
  let stage = path_join(root, "stage")
  let reg_path = path_join(root, "stage.reg")
  mkdir_p(path_join(seed, "nested/empty"), mode=0o750).unwrap()
  chmod(path_join(seed, "nested/empty"), 0o710).unwrap()
  write_file_atomic(path_join(seed, "nested/run"), "fixture", mode=0o755).unwrap()

  ignore(init_managed_origin(origin, seed).unwrap())
  let reg = stage_managed_origin(origin, stage, reg_path).unwrap()
  assert_eq(file_mode(path_join(stage, "nested/run")).unwrap(), 0o755)
  assert_eq(file_mode(path_join(stage, "nested/empty")).unwrap(), 0o710)
  assert_eq(list_dir(path_join(stage, "nested/empty")).unwrap(), [])

  chmod(path_join(stage, "nested/run"), 0o600).unwrap()
  chmod(path_join(stage, "nested/empty"), 0o700).unwrap()
  let flush = flush_staged_managed(origin, stage, reg.baseline).unwrap()
  assert_eq(flush.status, Committed)
  assert_eq(flush.diff.modified, ["nested/empty", "nested/run"])
  assert_eq(
    wt_load_raw_registration(reg_path).unwrap().origin_dir,
    flush.new_generation_dir,
  )
  assert_eq(
    file_mode(path_join(flush.new_generation_dir, "nested/run")).unwrap(),
    0o600,
  )
  assert_eq(
    file_mode(path_join(flush.new_generation_dir, "nested/empty")).unwrap(),
    0o700,
  )
  assert_eq(
    list_dir(path_join(flush.new_generation_dir, "nested/empty")).unwrap(),
    [],
  )

  let checkpoints = path_join(root, "state/deep/checkpoints")
  let saved = checkpoint_staged_workspace("fixture", stage, checkpoints).unwrap()
  assert_eq(
    file_mode(path_join(saved.created.tree_dir, "nested/run")).unwrap(),
    0o600,
  )
  assert_eq(
    file_mode(path_join(saved.created.tree_dir, "nested/empty")).unwrap(),
    0o700,
  )
  assert_eq(
    list_dir(path_join(saved.created.tree_dir, "nested/empty")).unwrap(),
    [],
  )
  let restored = path_join(root, "restored")
  ignore(restore_latest_checkpoint("fixture", checkpoints, restored).unwrap())
  assert_eq(file_mode(path_join(restored, "nested/run")).unwrap(), 0o600)
  assert_eq(file_mode(path_join(restored, "nested/empty")).unwrap(), 0o700)
  assert_eq(list_dir(path_join(restored, "nested/empty")).unwrap(), [])
}

///|
test "h1 flush keeps three generations and removes old markers" {
  let root = wt_test_mktemp("retention")
  defer ignore(wt_remove_tree_safe(root, root))
  let seed = path_join(root, "seed")
  let managed = path_join(root, "managed")
  let staged = path_join(root, "staged")
  let reg_file = path_join(root, "stage.reg")
  wt_test_write(path_join(seed, "file"), "gen-1")
  ignore(init_managed_origin(managed, seed).unwrap())
  ignore(stage_managed_origin(managed, staged, reg_file).unwrap())
  for n = 2; n <= 6; n = n + 1 {
    wt_test_write(path_join(staged, "file"), "gen-" + n.to_string())
    let reg = load_staged_registration(reg_file).unwrap()
    assert_eq(
      flush_staged_managed(managed, staged, reg.baseline).unwrap().status,
      Committed,
    )
  }
  let state = recover_managed_origin(managed).unwrap()
  assert_eq(state.committed_generation, "gen-6")
  assert_eq(state.prior_complete_generations.map(fn(gen) { gen.name }), [
    "gen-4", "gen-5",
  ])
  assert_eq(list_dir(path_join(managed, "generations")).unwrap(), [
    "gen-4", "gen-5", "gen-6", "gen-4.complete.sha256", "gen-5.complete.sha256",
    "gen-6.complete.sha256",
  ])
}

///|
test "h1 baseline update failure is uncertain and recovers from the committed marker" {
  let root = wt_test_mktemp("baseline_sync")
  defer ignore(wt_remove_tree_safe(root, root))
  let seed = path_join(root, "seed")
  let managed = path_join(root, "managed")
  let staged = path_join(root, "staged")
  let reg_file = path_join(root, "stage.reg")
  let saved_reg = path_join(root, "saved.reg")
  wt_test_write(path_join(seed, "file"), "old")
  ignore(init_managed_origin(managed, seed).unwrap())
  let reg = stage_managed_origin(managed, staged, reg_file).unwrap()
  wt_test_write(path_join(staged, "file"), "new")
  atomic_rename(reg_file, saved_reg).unwrap()
  mkdir_p(reg_file).unwrap()
  let result = flush_staged_managed(managed, staged, reg.baseline).unwrap()
  match result.status {
    UncertainPostSwitch(message) =>
      assert_true(
        wt_starts_with(
          message, "current.gen switched but staged baseline publication failed",
        ),
      )
    Committed =>
      abort("expected explicit uncertainty after baseline publication failure")
  }
  assert_eq(
    recover_managed_origin(managed).unwrap().committed_generation,
    "gen-2",
  )
  remove_file(reg_file).unwrap()
  atomic_rename(saved_reg, reg_file).unwrap()
  assert_eq(
    wt_load_raw_registration(reg_file).unwrap().baseline.manifest_digest,
    reg.baseline.manifest_digest,
  )
  assert_eq(
    load_staged_registration(reg_file).unwrap().baseline.manifest_digest,
    result.new_manifest.manifest_digest,
  )
}

///|
test "h1 strict native file IO rejects a symlink and an incomplete read" {
  let root = wt_test_mktemp("nofollow")
  defer ignore(wt_remove_tree_safe(root, root))
  let name = path_join(root, "entry")
  let peer = path_join(root, "peer")
  wt_test_write(name, "original")
  wt_test_write(peer, "test peer")
  match read_file_text(name, max_bytes=3) {
    Err(StorageError(_)) => ()
    _ => abort("read must report the output cap")
  }
  assert_eq(read_file_text(name, max_bytes=8).unwrap(), "original")
  remove_file(name).unwrap()
  ignore(wt_test_run_ok(["ln", "-s", "--", peer, name]))
  match wt_read_file_bytes(name) {
    Err(StorageError(_)) => ()
    _ => abort("native read followed a symlink in the final component")
  }
  match wt_write_file_bytes_sync(name, str_to_utf8("fixture")) {
    Err(StorageError(_)) => ()
    _ => abort("native write followed a symlink in the final component")
  }
  assert_eq(read_file_text(peer).unwrap(), "test peer")
}

///|
test "h1 directory listing preserves embedded newlines and reports native overflow" {
  let root = wt_test_mktemp("dir_listing")
  defer ignore(wt_remove_tree_safe(root, root))
  wt_test_write(path_join(root, "part\nname"), "fixture")
  wt_test_write(path_join(root, "other"), "fixture")
  assert_eq(list_dir(root).unwrap(), ["other", "part\nname"])
  let path = str_to_utf8(root)
  let tiny : FixedArray[Byte] = FixedArray::make(1, b'\x00')
  assert_eq(ffi_ds_list_dir(path, path.length(), tiny, tiny.length()), -2)
}

///|
test "h1 subprocess drains both streams and bounds time output and inputs" {
  let child = run_argv(
    [
      "/bin/sh", "-c", "if read -r line; then exit 1; fi; head -c 131072 /dev/zero | tr '\\000' E >&2; head -c 131072 /dev/zero | tr '\\000' O",
    ],
    timeout_ms=5000,
  ).unwrap()
  assert_eq(child.returncode, 0)
  assert_eq(child.stdout.length(), 131072)
  assert_eq(child.stderr.length(), 131072)
  assert_true(wt_starts_with(child.stdout, "O"))
  assert_true(wt_starts_with(child.stderr, "E"))
  match run_argv(["/bin/sleep", "5"], timeout_ms=30) {
    Err(HostCommandError(message)) =>
      assert_true(wt_starts_with(message, "process timed out"))
    _ => abort("expected explicit child timeout")
  }
  match run_argv(["head", "-c", "262145", "/dev/zero"], timeout_ms=5000) {
    Err(HostCommandError(message)) =>
      assert_true(wt_starts_with(message, "process output exceeds limit"))
    _ => abort("expected explicit child output limit")
  }
  match run_argv(["/bin/true", "before\u0000after"]) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected embedded NUL rejection")
  }
  let overlong_path = "a".repeat(4096)
  match run_argv(["/bin/true"], cwd=overlong_path) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected working directory length rejection")
  }
  match run_argv([overlong_path]) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected executable path length rejection")
  }
  match run_argv(Array::make(256, "/bin/true")) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected argument count rejection")
  }
}

///|
test "h1 OS random hex is lowercase and full length" {
  let first = os_random_hex(32).unwrap()
  let second = os_random_hex(32).unwrap()
  assert_eq(first.length(), 64)
  assert_eq(second.length(), 64)
  assert_true(first != second)
  for c in first.to_array() {
    assert_true((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f'))
  }
  assert_eq(os_random_hex(0).unwrap(), "")
  match os_random_hex(-1) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected negative size rejection")
  }
}

///|
test "h1 SQLite registry denies stale database and statement handles" {
  let first = sql_open(":memory:").unwrap()
  let stale = first.prepare("SELECT 1").unwrap()
  stale.finalize()
  let live = first.prepare("SELECT 2").unwrap()
  assert_true(stale.handle != live.handle)
  stale.finalize()
  assert_eq(live.step(), SQLITE_ROW)
  assert_eq(live.col_int64(0), 2L)
  first.close()
  let second = sql_open(":memory:").unwrap()
  defer second.close()
  assert_true(first.handle != second.handle)
  first.close()
  let stmt = second.prepare("SELECT 3").unwrap()
  defer stmt.finalize()
  live.finalize()
  assert_eq(stmt.step(), SQLITE_ROW)
  assert_eq(stmt.col_int64(0), 3L)
}

///|
test "h1 branch and base values beginning with dash are rejected before Git" {
  let root = wt_test_mktemp("git_options")
  defer ignore(wt_remove_tree_safe(root, root))
  let target = path_join(root, "worktree")
  match worktree_add(root, target, "-branch", create_branch=true) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected leading dash branch rejection")
  }
  match
    worktree_add(
      root,
      target,
      "branch",
      create_branch=true,
      start_point="-base",
    ) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected leading dash base rejection")
  }
  match retire_worktrees(root, base_ref="-base") {
    Err(InvalidInput(_)) => ()
    _ => abort("expected leading dash retirement base rejection")
  }
  assert_false(path_exists(target))
}

///|
test "h1 reads a legacy marker and upgrades its registered baseline on flush" {
  let root = wt_test_mktemp("legacy")
  defer ignore(wt_remove_tree_safe(root, root))
  let seed = path_join(root, "seed")
  let managed = path_join(root, "managed")
  let staged = path_join(root, "staged")
  let reg_file = path_join(root, "stage.reg")
  wt_test_write(path_join(seed, "file"), "old")
  mkdir_p(path_join(seed, "empty")).unwrap()
  ignore(init_managed_origin(managed, seed).unwrap())
  let reg = stage_managed_origin(managed, staged, reg_file).unwrap()
  let entry = reg.baseline.entries[0]
  let digest = sha256_hex(
    "SELUNE_MANIFEST_V1\nfile\u00003\u0000" + entry.sha256 + "\n",
  )
  save_staged_registration(reg_file, {
    ..reg,
    baseline: { ..reg.baseline, directories: [], manifest_digest: digest, },
  }).unwrap()
  let gens = path_join(managed, "generations")
  wt_test_write(
    wt_gen_marker_path(gens, "gen-1"),
    "SELUNE_GEN_COMPLETE_V1\ngeneration_name=gen-1\ngeneration_number=1\nmanifest_digest=" +
    digest +
    "\nentry_count=1\n",
  )
  wt_test_write(
    path_join(managed, "current.gen"),
    "SELUNE_CURRENT_GEN_V1\ngeneration=gen-1\nmanifest_digest=" + digest + "\n",
  )

  let legacy = load_staged_registration(reg_file).unwrap()
  assert_eq(legacy.baseline.entries[0].mode, -1)
  assert_eq(recover_managed_origin(managed).unwrap().committed_digest, digest)
  wt_test_write(path_join(staged, "file"), "new")
  let flush = flush_staged_managed(managed, staged, legacy.baseline).unwrap()
  assert_eq(flush.status, Committed)
  assert_eq(flush.diff.modified, ["file"])
  assert_eq(flush.new_manifest.directories.length(), 1)
  assert_eq(
    load_staged_registration(reg_file).unwrap().baseline.entries[0].mode,
    0o644,
  )
}

///|
test "r2_a_sol_m1_native_realpath_and_trusted_git" {
  let root = wt_test_mktemp("r2a_m1")
  defer ignore(wt_remove_tree_safe(root, root))

  let real_dir = path_join(root, "real_dir")
  let sym_dir = path_join(root, "sym_dir")
  let real_file = path_join(real_dir, "target.txt")
  let dangling = path_join(root, "dangling_link")
  mkdir_p(real_dir, mode=0o755).unwrap()
  wt_test_write(real_file, "ok")
  ignore(wt_test_run_ok(["ln", "-s", "--", real_dir, sym_dir]))
  ignore(
    wt_test_run_ok(["ln", "-s", "--", path_join(root, "no_such_target"), dangling]),
  )

  let canon_real_dir = canonicalize_path(real_dir).unwrap()
  assert_eq(canonicalize_path(sym_dir).unwrap(), canon_real_dir)
  assert_eq(
    canonicalize_path(path_join(sym_dir, "target.txt")).unwrap(),
    path_join(canon_real_dir, "target.txt"),
  )
  match canonicalize_path("") {
    Err(InvalidInput(_)) => ()
    _ => abort("expected InvalidInput for empty canonicalize_path")
  }
  match canonicalize_path("/tmp/bad\u0000path") {
    Err(InvalidInput(_)) => ()
    _ => abort("expected InvalidInput for NUL canonicalize_path")
  }
  match canonicalize_path(path_join(root, "missing")) {
    Err(StorageError(_)) => ()
    _ => abort("expected StorageError for nonexistent canonicalize_path")
  }

  // canonicalize_existing_or_parent_path resolves existing paths AND non-existent
  // leaf under symlinked parent while rejecting dangling links, bad leaves, and
  // non-directory parents.
  assert_eq(
    canonicalize_existing_or_parent_path(path_join(sym_dir, "target.txt")).unwrap(),
    path_join(canon_real_dir, "target.txt"),
  )
  assert_eq(
    canonicalize_existing_or_parent_path(path_join(sym_dir, "future.sqlite")).unwrap(),
    path_join(canon_real_dir, "future.sqlite"),
  )
  match canonicalize_existing_or_parent_path(dangling) {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("expected WorkspaceScopeError for dangling symlink")
  }
  match canonicalize_existing_or_parent_path(path_join(root, "missing_parent/leaf")) {
    Err(StorageError(_)) => ()
    _ => abort("expected StorageError for nonexistent parent")
  }
  match canonicalize_existing_or_parent_path(path_join(real_file, "child")) {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("expected WorkspaceScopeError for regular-file parent")
  }
  match canonicalize_existing_or_parent_path(path_join(root, "missing_dir/..")) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected InvalidInput for '..' leaf")
  }
  match canonicalize_existing_or_parent_path(path_join(root, "missing_dir/.")) {
    Err(InvalidInput(_)) => ()
    _ => abort("expected InvalidInput for '.' leaf")
  }

  // Protected git resolution uses fixed trusted absolute paths, never bare "git".
  let git_bin = resolve_trusted_git().unwrap()
  assert_true(
    git_bin == "/usr/bin/git" ||
    git_bin == "/bin/git" ||
    git_bin == "/usr/local/bin/git",
  )
  assert_true(is_executable_file(git_bin))
  assert_false(is_executable_file(real_dir))
  assert_false(is_executable_file(real_file))

  let add_argv = argv_worktree_add("/ssd/repo", "/mnt/ai-scratch/wt", "feat")
  assert_eq(add_argv[0], git_bin)
  assert_true(add_argv[0] != "git")
  assert_eq(argv_worktree_list("/ssd/repo")[0], git_bin)
  assert_eq(argv_worktree_status("/mnt/ai-scratch/wt")[0], git_bin)
  assert_eq(argv_worktree_common_dir("/mnt/ai-scratch/wt")[0], git_bin)

  match run_argv_absolute(["git", "--version"]) {
    Err(InvalidInput(_)) => ()
    _ => abort("run_argv_absolute must reject bare executable names")
  }
  match run_argv_absolute(["/usr/../usr/bin/git", "--version"]) {
    Err(InvalidInput(_)) => ()
    _ => abort("run_argv_absolute must reject '..' in executable path")
  }
  match resolve_trusted_executable(["git", "/nonexistent/dreamscape/bin"]) {
    Err(HostCommandError(_)) => ()
    _ => abort("resolve_trusted_executable must ignore relative entries")
  }
}

///|
test "r2_a_sol_new_med_stat_uid_mode_and_verify_mount_noswap" {
  let root = wt_test_mktemp("r2a_mount")
  defer ignore(wt_remove_tree_safe(root, root))

  let private_dir = path_join(root, "owner_only")
  mkdir_p(private_dir, mode=0o700).unwrap()
  chmod(private_dir, 0o700).unwrap()
  let (uid, mode, dev_id) = stat_path_owner_mode(private_dir).unwrap()
  assert_eq(uid, geteuid())
  assert_eq(mode, 0o700)
  assert_eq(dev_id, stat_mount(private_dir).unwrap().dev_id)

  let open_dir = path_join(root, "group_readable")
  mkdir_p(open_dir, mode=0o755).unwrap()
  chmod(open_dir, 0o755).unwrap()
  let (_, mode2, _) = stat_path_owner_mode(open_dir).unwrap()
  assert_eq(mode2, 0o755)

  match stat_path_owner_mode(path_join(root, "missing")) {
    Err(StorageError(_)) => ()
    _ => abort("expected StorageError for missing stat_path_owner_mode")
  }

  // Unit-test /proc/self/mountinfo parser against subtle traps:
  // prefix boundary, exact token match, nested longest match, overmounts, octal escapes.
  let synthetic_mountinfo =
    "37 2 0:34 /@ / rw,relatime shared:1 - btrfs /dev/root rw,compress=zstd:3\n" +
    "100 37 0:50 / /mnt/ai rw,nosuid,nodev shared:2 - tmpfs tmpfs rw,noswap,size=1024k\n" +
    "101 37 0:51 / /mnt/ai-scratch rw,nosuid,nodev,noswap shared:3 - tmpfs tmpfs rw,size=1024k,noswap2,xnoswap\n" +
    "102 37 0:52 / /mnt/good rw,nosuid,nodev shared:4 - tmpfs tmpfs rw,size=1024k,mode=700,noswap\n" +
    "103 102 0:53 / /mnt/good/sub rw,nosuid,nodev shared:5 - tmpfs tmpfs rw,size=1024k\n" +
    "104 37 0:54 / /mnt/overmount rw,nosuid shared:6 - tmpfs tmpfs rw,noswap\n" +
    "105 104 0:55 / /mnt/overmount rw,nosuid shared:7 - tmpfs tmpfs rw,size=1024k\n" +
    "106 37 0:56 / /mnt/space\\040mount rw,nosuid shared:8 - tmpfs tmpfs rw,mode=700,noswap\n"

  // Root lacks noswap
  assert_false(parse_mountinfo_noswap(synthetic_mountinfo, "/").unwrap())
  // /mnt/ai has exact noswap in super-options
  assert_true(parse_mountinfo_noswap(synthetic_mountinfo, "/mnt/ai").unwrap())
  // /mnt/ai-scratch must NOT match /mnt/ai prefix, and must NOT match mount-opt noswap or noswap2/xnoswap
  assert_false(
    parse_mountinfo_noswap(synthetic_mountinfo, "/mnt/ai-scratch").unwrap(),
  )
  // Longest matching mount point wins for nested mounts
  assert_true(
    parse_mountinfo_noswap(synthetic_mountinfo, "/mnt/good/file").unwrap(),
  )
  assert_false(
    parse_mountinfo_noswap(synthetic_mountinfo, "/mnt/good/sub/file").unwrap(),
  )
  // Later overmount on same mount point wins
  assert_false(
    parse_mountinfo_noswap(synthetic_mountinfo, "/mnt/overmount").unwrap(),
  )
  // Octal-escaped space matches canonical path with space
  assert_true(
    parse_mountinfo_noswap(synthetic_mountinfo, "/mnt/space mount/dir").unwrap(),
  )

  // Live host /proc/self/mountinfo verification
  assert_false(verify_mount_noswap("/").unwrap())
  assert_false(verify_mount_noswap("/tmp").unwrap())
  if is_dir("/mnt/ai-scratch") {
    let _ = verify_mount_noswap("/mnt/ai-scratch").unwrap()
  }
  match verify_mount_noswap(path_join(root, "nonexistent_mount")) {
    Err(MountInvalid(_)) => ()
    _ => abort("expected MountInvalid for nonexistent mount path")
  }
}

///|
test "r2_a_sol_m7_sqlite_progress_handler_deadline" {
  let db = sql_open(":memory:").unwrap()
  defer db.close()

  // Set an already-expired monotonic deadline and run a large single-step CTE;
  // sqlite3_progress_handler must interrupt inside sqlite3_step with SQLITE_INTERRUPT.
  let t0 = clock_monotonic_ms()
  db.set_deadline_ms(1L)
  let heavy = db
    .prepare(
      "WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 50000000) SELECT SUM(x) FROM cnt;",
    )
    .unwrap()
  let rc = heavy.step()
  heavy.finalize()
  let elapsed = clock_monotonic_ms() - t0
  assert_eq(rc, SQLITE_INTERRUPT)
  assert_true(elapsed < 2000L)

  // Also test a short live monotonic budget (5 ms) on an unbounded scan.
  let t1 = clock_monotonic_ms()
  db.set_deadline_ms(t1 + 5L)
  let heavy2 = db
    .prepare(
      "WITH RECURSIVE cnt(x) AS (SELECT 1 UNION ALL SELECT x + 1 FROM cnt WHERE x < 50000000) SELECT SUM(x) FROM cnt;",
    )
    .unwrap()
  let rc2 = heavy2.step()
  heavy2.finalize()
  assert_eq(rc2, SQLITE_INTERRUPT)
  assert_true(clock_monotonic_ms() - t1 < 2000L)

  // Clearing the deadline restores normal execution.
  db.clear_deadline()
  let ok_stmt = db.prepare("SELECT 42").unwrap()
  assert_eq(ok_stmt.step(), SQLITE_ROW)
  assert_eq(ok_stmt.col_int64(0), 42L)
  ok_stmt.finalize()

  // Setting deadline <= 0 also clears the handler cleanly.
  db.set_deadline_ms(0L)
  let ok_stmt2 = db.prepare("SELECT 99").unwrap()
  assert_eq(ok_stmt2.step(), SQLITE_ROW)
  assert_eq(ok_stmt2.col_int64(0), 99L)
  ok_stmt2.finalize()
}

///|
test "r2_a_sol_h6_h7_root_mode_preservation_and_nested_dir_fsync" {
  let root = wt_test_mktemp("r2a_h6_h7")
  let dev = stat_mount(root).unwrap().dev_id
  defer ignore(wt_remove_tree_safe(root, root, writable_dirs_on_dev=dev))

  let seed = path_join(root, "seed")
  let managed = path_join(root, "managed")
  let staged = path_join(root, "staged")
  let reg_file = path_join(root, "stage.reg")
  let ckpt_root = path_join(root, "checkpoints")
  let restored = path_join(root, "restored")

  mkdir_p(path_join(seed, "nested/locked"), mode=0o755).unwrap()
  write_file_atomic(
    path_join(seed, "nested/locked/secret.txt"),
    "private payload",
    mode=0o640,
  ).unwrap()
  chmod(path_join(seed, "nested/locked"), 0o550).unwrap()
  chmod(path_join(seed, "nested"), 0o750).unwrap()
  chmod(seed, 0o700).unwrap()

  // H7: scan records root_mode and includes it in canonical manifest digest.
  let m700 = scan_directory_manifest(seed).unwrap()
  assert_eq(m700.root_mode, 0o700)
  chmod(seed, 0o750).unwrap()
  let m750 = scan_directory_manifest(seed).unwrap()
  assert_eq(m750.root_mode, 0o750)
  assert_true(m700.manifest_digest != m750.manifest_digest)
  chmod(seed, 0o700).unwrap()

  // H6 + H7: init_managed_origin and stage_managed_origin preserve root_mode and nested modes.
  let init_rep = init_managed_origin(managed, seed).unwrap()
  assert_eq(file_mode(init_rep.committed_dir).unwrap(), 0o700)
  assert_eq(
    file_mode(path_join(init_rep.committed_dir, "nested")).unwrap(),
    0o750,
  )
  assert_eq(
    file_mode(path_join(init_rep.committed_dir, "nested/locked")).unwrap(),
    0o550,
  )
  assert_eq(
    file_mode(path_join(init_rep.committed_dir, "nested/locked/secret.txt")).unwrap(),
    0o640,
  )

  let reg = stage_managed_origin(managed, staged, reg_file).unwrap()
  assert_eq(reg.baseline.root_mode, 0o700)
  assert_eq(file_mode(staged).unwrap(), 0o700)
  assert_eq(file_mode(path_join(staged, "nested")).unwrap(), 0o750)
  assert_eq(file_mode(path_join(staged, "nested/locked")).unwrap(), 0o550)
  assert_eq(load_staged_registration(reg_file).unwrap().baseline.root_mode, 0o700)

  // Changing ONLY root_mode on staged workspace is detected by diff and persisted on flush.
  chmod(staged, 0o750).unwrap()
  let diff = diff_managed_staged_workspace(managed, staged, reg.baseline).unwrap()
  assert_eq(diff.modified, ["."])
  assert_eq(diff.conflicts.length(), 0)

  let flushed = flush_staged_managed(managed, staged, reg.baseline).unwrap()
  assert_eq(flushed.status, Committed)
  assert_eq(flushed.new_manifest.root_mode, 0o750)
  assert_eq(file_mode(flushed.new_generation_dir).unwrap(), 0o750)
  assert_eq(
    file_mode(path_join(flushed.new_generation_dir, "nested")).unwrap(),
    0o750,
  )
  assert_eq(
    file_mode(path_join(flushed.new_generation_dir, "nested/locked")).unwrap(),
    0o550,
  )

  // Checkpoint + restore also preserve root_mode and nested modes.
  let ckpt = checkpoint_staged_workspace("ws-modes", staged, ckpt_root).unwrap()
  assert_eq(file_mode(ckpt.created.tree_dir).unwrap(), 0o750)
  let rep = restore_latest_checkpoint("ws-modes", ckpt_root, restored).unwrap()
  assert_eq(rep.restored_manifest.root_mode, 0o750)
  assert_eq(file_mode(restored).unwrap(), 0o750)
  assert_eq(file_mode(path_join(restored, "nested/locked")).unwrap(), 0o550)
}

///|
test "r2_a_fable_n5_openat_parent_symlink_confinement" {
  let root = wt_test_mktemp("r2a_n5")
  defer ignore(wt_remove_tree_safe(root, root))

  let base = path_join(root, "base")
  let outside = path_join(root, "outside")
  mkdir_p(path_join(base, "sub/inner"), mode=0o755).unwrap()
  mkdir_p(outside, mode=0o755).unwrap()
  let outside_secret = path_join(outside, "secret.txt")
  wt_test_write(outside_secret, "OUTSIDE_SECRET")

  // Valid confined writes/reads/stats/list/chmod inside base succeed (including 0-byte file).
  write_file_confined(base, "sub/inner/hello.txt", str_to_utf8("confined-ok"), mode=0o640).unwrap()
  write_file_confined(base, "sub/empty.txt", Bytes::make(0, b'\x00'), mode=0o600).unwrap()
  assert_eq(
    @utf8.decode_lossy(read_file_confined(base, "sub/inner/hello.txt").unwrap()[:]),
    "confined-ok",
  )
  assert_eq(read_file_confined(base, "sub/empty.txt").unwrap().length(), 0)
  assert_eq(file_mode(path_join(base, "sub/inner/hello.txt")).unwrap(), 0o640)
  match read_file_confined(base, "sub/inner/hello.txt", max_bytes=4) {
    Err(CapacityExceeded(_)) => ()
    _ => abort("expected CapacityExceeded when exceeding max_bytes")
  }
  mkdir_confined(base, "sub/newdir", mode=0o750).unwrap()
  chmod_fsync_confined(base, "sub/newdir", 0o700).unwrap()
  assert_eq(file_mode(path_join(base, "sub/newdir")).unwrap(), 0o700)
  assert_eq(list_dir_confined(base, rel_dir="sub/inner").unwrap(), ["hello.txt"])

  // Plant intermediate parent directory symlinks pointing to outside dir on the SAME device.
  let escape_link = path_join(base, "escape")
  let nested_escape = path_join(base, "sub/jump")
  let leaf_link = path_join(base, "sub/leaf_link.txt")
  ignore(wt_test_run_ok(["ln", "-s", "--", outside, escape_link]))
  ignore(wt_test_run_ok(["ln", "-s", "--", outside, nested_escape]))
  ignore(wt_test_run_ok(["ln", "-s", "--", outside_secret, leaf_link]))

  // Every confined op MUST reject intermediate parent symlink escapes and final-leaf symlinks!
  match read_file_confined(base, "escape/secret.txt") {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("confined read followed intermediate parent symlink")
  }
  match read_file_confined(base, "sub/jump/secret.txt") {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("confined read followed nested parent symlink")
  }
  match read_file_confined(base, "sub/leaf_link.txt") {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("confined read followed leaf symlink")
  }
  match write_file_confined(base, "escape/pwned.txt", str_to_utf8("bad")) {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("confined write followed intermediate parent symlink")
  }
  match write_file_confined(base, "sub/jump/pwned.txt", str_to_utf8("bad")) {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("confined write followed nested parent symlink")
  }
  match write_file_confined(base, "sub/leaf_link.txt", str_to_utf8("bad")) {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("confined write followed leaf symlink")
  }
  assert_false(path_exists(path_join(outside, "pwned.txt")))
  assert_eq(read_file_text(outside_secret).unwrap(), "OUTSIDE_SECRET")

  match stat_confined(base, "escape/secret.txt") {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("stat_confined followed parent symlink")
  }
  match list_dir_confined(base, rel_dir="escape") {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("list_dir_confined followed parent symlink")
  }
  match mkdir_confined(base, "escape/created") {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("mkdir_confined followed parent symlink")
  }
  match chmod_fsync_confined(base, "escape/secret.txt", 0o600) {
    Err(WorkspaceScopeError(_)) => ()
    _ => abort("chmod_fsync_confined followed parent symlink")
  }

  // Simulate post-scan TOCTOU swap in staged_workspace wt_copy_tree_synced:
  // scan clean src tree, then swap src/dir to a symlink to outside before copy!
  let src = path_join(root, "toctou_src")
  let dst = path_join(root, "toctou_dst")
  mkdir_p(path_join(src, "dir"), mode=0o755).unwrap()
  wt_test_write(path_join(src, "dir/secret.txt"), "OUTSIDE_SECRET")
  let manifest = scan_directory_manifest(src).unwrap()
  wt_remove_tree_safe(src, path_join(src, "dir")).unwrap()
  ignore(wt_test_run_ok(["ln", "-s", "--", outside, path_join(src, "dir")]))
  match wt_copy_tree_synced(src, dst, manifest) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("wt_copy_tree_synced escaped via swapped parent symlink")
    Err(e) =>
      abort(
        "expected WorkspaceScopeError on swapped parent symlink, got " +
        e.code() +
        ": " +
        e.message(),
      )
  }

  // Also test destination parent symlink swap during wt_copy_tree_synced!
  let src2 = path_join(root, "toctou_src2")
  let dst2 = path_join(root, "toctou_dst2")
  mkdir_p(path_join(src2, "dir"), mode=0o755).unwrap()
  wt_test_write(path_join(src2, "dir/payload.txt"), "data")
  let manifest2 = scan_directory_manifest(src2).unwrap()
  mkdir_p(dst2, mode=0o755).unwrap()
  ignore(wt_test_run_ok(["ln", "-s", "--", outside, path_join(dst2, "dir")]))
  match wt_copy_tree_synced(src2, dst2, manifest2) {
    Err(WorkspaceScopeError(_)) => ()
    Ok(_) => abort("wt_copy_tree_synced wrote through swapped dst parent symlink")
    Err(e) =>
      abort(
        "expected WorkspaceScopeError on swapped dst parent symlink, got " +
        e.code() +
        ": " +
        e.message(),
      )
  }
  assert_false(path_exists(path_join(outside, "payload.txt")))
}
