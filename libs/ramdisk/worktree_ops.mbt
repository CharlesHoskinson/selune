///|
/// Linked Git Worktree Lifecycle, Scoped Cache Purge Planning, and Teardown Safety
/// (`SRC-005`, `SRC-009`).

// ============================================================================
// Private String & Path Helpers (`wt_` prefix)
// ============================================================================

///|
fn wt_trim(s : String) -> String {
  let chars = s.to_array()
  let mut start = 0
  let mut end = chars.length()
  while start < end &&
        (
          chars[start] == ' ' ||
          chars[start] == '\t' ||
          chars[start] == '\n' ||
          chars[start] == '\r'
        ) {
    start = start + 1
  }
  while end > start &&
        (
          chars[end - 1] == ' ' ||
          chars[end - 1] == '\t' ||
          chars[end - 1] == '\n' ||
          chars[end - 1] == '\r'
        ) {
    end = end - 1
  }
  if start == 0 && end == chars.length() {
    return s
  }
  let sb = StringBuilder()
  for i = start; i < end; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn wt_strip_prefix(s : String, prefix : String) -> String? {
  let sc = s.to_array()
  let pc = prefix.to_array()
  if sc.length() < pc.length() {
    return None
  }
  for i = 0; i < pc.length(); i = i + 1 {
    if sc[i] != pc[i] {
      return None
    }
  }
  let sb = StringBuilder()
  for i = pc.length(); i < sc.length(); i = i + 1 {
    sb.write_char(sc[i])
  }
  Some(sb.to_string())
}

///|
fn wt_starts_with(s : String, prefix : String) -> Bool {
  match wt_strip_prefix(s, prefix) {
    Some(_) => true
    None => false
  }
}

///|
fn wt_lexical_compare(a : String, b : String) -> Int {
  let ac = a.to_array()
  let bc = b.to_array()
  let min_len = if ac.length() < bc.length() { ac.length() } else { bc.length() }
  for i = 0; i < min_len; i = i + 1 {
    if ac[i] != bc[i] {
      return if ac[i] < bc[i] { -1 } else { 1 }
    }
  }
  if ac.length() < bc.length() {
    -1
  } else if ac.length() > bc.length() {
    1
  } else {
    0
  }
}

///|
fn wt_has_nul(s : String) -> Bool {
  for c in s.to_array() {
    if c == '\u0000' {
      return true
    }
  }
  false
}

///|
fn wt_normalize_abs_path(path : String) -> Result[String, DreamscapeError] {
  if path.length() == 0 || wt_has_nul(path) {
    return Err(InvalidInput("invalid empty or NUL path"))
  }
  let chars = path.to_array()
  if chars[0] != '/' {
    return Err(InvalidInput("path must be absolute: " + path))
  }
  let stack : Array[String] = []
  for part in path.split("/") {
    let seg = part.to_owned()
    if seg.length() == 0 || seg == "." {
      continue
    }
    if seg == ".." {
      if stack.length() > 0 {
        ignore(stack.pop())
      }
      continue
    }
    stack.push(seg)
  }
  if stack.length() == 0 {
    return Ok("/")
  }
  let sb = StringBuilder()
  for seg in stack {
    sb.write_char('/')
    sb.write_string(seg)
  }
  Ok(sb.to_string())
}

///|
fn wt_is_equal_or_subpath(parent : String, candidate : String) -> Bool {
  if parent == candidate {
    return true
  }
  if parent == "/" {
    return wt_starts_with(candidate, "/")
  }
  wt_starts_with(candidate, parent + "/")
}

///|
fn wt_is_strict_subpath(parent : String, candidate : String) -> Bool {
  if parent == candidate {
    return false
  }
  wt_is_equal_or_subpath(parent, candidate)
}

///|
fn wt_paths_overlap(a : String, b : String) -> Bool {
  wt_is_equal_or_subpath(a, b) || wt_is_equal_or_subpath(b, a)
}

///|
fn wt_has_symlink_component(root : String, rel : String) -> Bool {
  let mut cur = root
  for part in rel.split("/") {
    let seg = part.to_owned()
    if seg.length() == 0 {
      continue
    }
    cur = path_join(cur, seg)
    if is_symlink(cur) {
      return true
    }
  }
  false
}

///|
fn wt_remove_tree_safe(
  root_guard : String,
  target : String,
  writable_dirs_on_dev~ : Int64 = 0L,
) -> Result[Unit, DreamscapeError] {
  let norm_guard = match wt_normalize_abs_path(root_guard) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let norm_target = match wt_normalize_abs_path(target) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if norm_guard == "/" || norm_target == "/" {
    return Err(WorkspaceScopeError("refusing to remove root filesystem path"))
  }
  if !(wt_is_equal_or_subpath(norm_guard, norm_target)) {
    return Err(
      WorkspaceScopeError(
        "target escapes removal guard: " + norm_target + " outside " + norm_guard,
      ),
    )
  }
  let kind = path_kind(norm_target)
  if kind == 0 {
    return Ok(())
  }
  if kind == 1 || kind == 3 || kind == 4 {
    return remove_file(norm_target)
  }
  if writable_dirs_on_dev > 0L {
    match stat_mount(norm_target) {
      Ok(st) if st.dev_id == writable_dirs_on_dev => ()
      _ =>
        return Err(
          WorkspaceScopeError("directory crosses removal mount: " + norm_target),
        )
    }
    let mode = match file_mode(norm_target) {
      Ok(m) => m
      Err(e) => return Err(e)
    }
    if (mode & 0o700) != 0o700 {
      match chmod(norm_target, mode | 0o700) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  let children = match list_dir(norm_target) {
    Ok(xs) => xs
    Err(e) => return Err(e)
  }
  for name in children {
    match
      wt_remove_tree_safe(
        norm_guard,
        path_join(norm_target, name),
        writable_dirs_on_dev~,
      ) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  remove_file(norm_target)
}

///|
fn wt_git_bin() -> String {
  match resolve_trusted_git() {
    Ok(path) => path
    Err(_) => "/usr/bin/git"
  }
}

///|
fn wt_run_git(argv : Array[String]) -> Result[ProcResult, DreamscapeError] {
  if argv.length() == 0 {
    return Err(InvalidInput("empty git argv"))
  }
  let git_bin = match resolve_trusted_git() {
    Ok(path) => path
    Err(e) => return Err(e)
  }
  let resolved = argv.copy()
  resolved[0] = git_bin
  run_argv_absolute(resolved)
}

///|
fn wt_resolve_common_git_dir(path : String) -> Result[String, DreamscapeError] {
  let res = match wt_run_git(argv_worktree_common_dir(path)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if res.returncode != 0 {
    return Err(
      HostCommandError(
        "git rev-parse --git-common-dir failed for " +
        path +
        ": " +
        wt_trim(res.stderr),
      ),
    )
  }
  let raw = wt_trim(res.stdout)
  if raw.length() == 0 {
    return Err(HostCommandError("empty git-common-dir for " + path))
  }
  wt_normalize_abs_path(raw)
}

///|
fn wt_resolve_realpath(path : String) -> String {
  match canonicalize_path(path) {
    Ok(resolved) => resolved
    Err(_) => path
  }
}

///|
fn wt_verify_linked_git_worktree(
  worktree_path : String,
) -> Result[String, DreamscapeError] {
  if !(is_dir(worktree_path)) {
    return Err(
      WorkspaceScopeError("worktree directory does not exist: " + worktree_path),
    )
  }
  let dot_git = path_join(worktree_path, ".git")
  if is_dir(dot_git) {
    return Err(
      WorkspaceScopeError(
        "path is a standalone Git repository, not a linked worktree: " +
        worktree_path,
      ),
    )
  }
  if !(is_file(dot_git)) {
    return Err(
      WorkspaceScopeError(
        "missing linked worktree .git pointer file: " + dot_git,
      ),
    )
  }
  let common_dir = match wt_resolve_common_git_dir(worktree_path) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let norm_wt = wt_resolve_realpath(worktree_path)
  if wt_is_equal_or_subpath(norm_wt, common_dir) {
    return Err(
      WorkspaceScopeError(
        "linked worktree common git dir must live on durable SSD outside scratch worktree: " +
        common_dir,
      ),
    )
  }
  Ok(common_dir)
}

// ============================================================================
// Linked Git Worktree Domain Types (`SRC-005`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct WorktreeEntry {
  path : String
  head_oid : String
  branch : String
  is_bare : Bool
  is_detached : Bool
  is_locked : Bool
  is_prunable : Bool
  lock_reason : String
  prunable_reason : String
}

///|
#derive(Eq, Debug)
pub(all) enum WorktreeCleanliness {
  Clean
  Dirty
}

///|
#derive(Eq, Debug)
pub(all) struct WorktreeStatus {
  worktree_path : String
  cleanliness : WorktreeCleanliness
  changed_files : Array[String]
  untracked_files : Array[String]
  is_linked : Bool
  common_git_dir : String
}

///|
#derive(Eq, Debug)
pub(all) enum WorktreeIneligibleReason {
  DirtyWorktree(Int)
  BusyWorktree(Array[Int])
  LockedWorktree(String)
  UnmergedBranch(String)
  MissingRepoBinding
}

///|
#derive(Eq, Debug)
pub(all) struct WorktreeIneligibleEntry {
  path : String
  reason : WorktreeIneligibleReason
}

///|
#derive(Eq, Debug)
pub(all) struct WorktreeRetireReport {
  retired : Array[String]
  pruned : Array[String]
  ineligible : Array[WorktreeIneligibleEntry]
}

// ============================================================================
// Pure Argv Builders (`SRC-005`) — Zero Shell Interpolation
// ============================================================================

///|
pub fn argv_worktree_add(
  repo_dir : String,
  worktree_path : String,
  branch : String,
  create_branch? : Bool = false,
  start_point? : String = "",
) -> Array[String] {
  let argv : Array[String] = [
    wt_git_bin(), "-C", repo_dir, "-c", "core.fsync=all", "-c", "core.fsyncMethod=fsync",
    "worktree", "add",
  ]
  if create_branch && branch.length() > 0 {
    argv.push("-b")
    argv.push(branch)
    argv.push("--")
    argv.push(worktree_path)
    if start_point.length() > 0 {
      argv.push(start_point)
    }
  } else if branch.length() > 0 {
    argv.push("--")
    argv.push(worktree_path)
    argv.push(branch)
  } else {
    argv.push("--detach")
    argv.push("--")
    argv.push(worktree_path)
    if start_point.length() > 0 {
      argv.push(start_point)
    }
  }
  argv
}

///|
pub fn argv_worktree_stage_all(worktree_path : String) -> Array[String] {
  [wt_git_bin(), "-C", worktree_path, "add", "-A", "--"]
}

///|
pub fn argv_worktree_commit(
  worktree_path : String,
  message : String,
  author_name? : String = "",
  author_email? : String = "",
) -> Array[String] {
  let argv : Array[String] = [
    wt_git_bin(), "-C", worktree_path, "-c", "core.fsync=all", "-c", "core.fsyncMethod=fsync",
  ]
  if author_name.length() > 0 {
    argv.push("-c")
    argv.push("user.name=" + author_name)
  }
  if author_email.length() > 0 {
    argv.push("-c")
    argv.push("user.email=" + author_email)
  }
  argv.push("commit")
  argv.push("-m")
  argv.push(message)
  argv
}

///|
pub fn argv_worktree_list(repo_dir : String) -> Array[String] {
  [wt_git_bin(), "-C", repo_dir, "worktree", "list", "--porcelain"]
}

///|
pub fn argv_worktree_status(worktree_path : String) -> Array[String] {
  [wt_git_bin(), "-C", worktree_path, "status", "--porcelain=v1", "--untracked-files=all"]
}

///|
pub fn argv_worktree_remove(
  repo_dir : String,
  worktree_path : String,
  force? : Bool = false,
) -> Array[String] {
  let argv : Array[String] = [
    wt_git_bin(), "-C", repo_dir, "-c", "core.fsync=all", "-c", "core.fsyncMethod=fsync",
    "worktree", "remove",
  ]
  if force {
    argv.push("--force")
  }
  argv.push("--")
  argv.push(worktree_path)
  argv
}

///|
pub fn argv_worktree_prune(
  repo_dir : String,
  dry_run? : Bool = false,
) -> Array[String] {
  let argv : Array[String] = [
    wt_git_bin(), "-C", repo_dir, "-c", "core.fsync=all", "-c", "core.fsyncMethod=fsync",
    "worktree", "prune", "-v",
  ]
  if dry_run {
    argv.push("--dry-run")
  }
  argv
}

///|
pub fn argv_worktree_is_merged(
  repo_dir : String,
  commit_or_branch : String,
  base_ref : String,
) -> Array[String] {
  [
    wt_git_bin(), "-C", repo_dir, "merge-base", "--is-ancestor", "--", commit_or_branch,
    base_ref,
  ]
}

///|
pub fn argv_worktree_rev_parse_head(worktree_path : String) -> Array[String] {
  [
    wt_git_bin(), "-C", worktree_path, "rev-parse", "--verify", "--end-of-options", "HEAD",
  ]
}

///|
pub fn argv_worktree_common_dir(worktree_path : String) -> Array[String] {
  [wt_git_bin(), "-C", worktree_path, "rev-parse", "--path-format=absolute", "--git-common-dir"]
}

// ============================================================================
// Pure Porcelain Parsers
// ============================================================================

///|
pub fn parse_worktree_list_porcelain(stdout : String) -> Array[WorktreeEntry] {
  let entries : Array[WorktreeEntry] = []
  let mut cur_path = ""
  let mut cur_head = ""
  let mut cur_branch = ""
  let mut cur_bare = false
  let mut cur_detached = false
  let mut cur_locked = false
  let mut cur_prunable = false
  let mut cur_lock_reason = ""
  let mut cur_prunable_reason = ""

  fn flush_cur() -> Unit {
    if cur_path.length() > 0 {
      entries.push({
        path: cur_path,
        head_oid: cur_head,
        branch: cur_branch,
        is_bare: cur_bare,
        is_detached: cur_detached,
        is_locked: cur_locked,
        is_prunable: cur_prunable,
        lock_reason: cur_lock_reason,
        prunable_reason: cur_prunable_reason,
      })
      cur_path = ""
      cur_head = ""
      cur_branch = ""
      cur_bare = false
      cur_detached = false
      cur_locked = false
      cur_prunable = false
      cur_lock_reason = ""
      cur_prunable_reason = ""
    }
  }

  for raw_line in stdout.split("\n") {
    let line = wt_trim(raw_line.to_owned())
    if line.length() == 0 {
      flush_cur()
      continue
    }
    match wt_strip_prefix(line, "worktree ") {
      Some(p) => {
        flush_cur()
        cur_path = p
        continue
      }
      None => ()
    }
    match wt_strip_prefix(line, "HEAD ") {
      Some(h) => {
        cur_head = h
        continue
      }
      None => ()
    }
    match wt_strip_prefix(line, "branch ") {
      Some(b) => {
        cur_branch = match wt_strip_prefix(b, "refs/heads/") {
          Some(short_b) => short_b
          None => b
        }
        continue
      }
      None => ()
    }
    if line == "bare" {
      cur_bare = true
      continue
    }
    if line == "detached" {
      cur_detached = true
      continue
    }
    if line == "locked" {
      cur_locked = true
      continue
    }
    match wt_strip_prefix(line, "locked ") {
      Some(reason) => {
        cur_locked = true
        cur_lock_reason = reason
        continue
      }
      None => ()
    }
    if line == "prunable" {
      cur_prunable = true
      continue
    }
    match wt_strip_prefix(line, "prunable ") {
      Some(reason) => {
        cur_prunable = true
        cur_prunable_reason = reason
        continue
      }
      None => ()
    }
  }
  flush_cur()
  entries
}

///|
pub fn parse_worktree_status_porcelain(
  worktree_path : String,
  stdout : String,
  is_linked : Bool,
  common_git_dir : String,
) -> WorktreeStatus {
  let changed : Array[String] = []
  let untracked : Array[String] = []
  for raw_line in stdout.split("\n") {
    let line = raw_line.to_owned()
    // Strip trailing CR only; preserve leading status columns!
    let chars = line.to_array()
    let mut end = chars.length()
    while end > 0 && chars[end - 1] == '\r' {
      end = end - 1
    }
    if end < 3 {
      continue
    }
    let sb = StringBuilder()
    for i = 3; i < end; i = i + 1 {
      sb.write_char(chars[i])
    }
    let rel = sb.to_string()
    if chars[0] == '?' && chars[1] == '?' {
      untracked.push(rel)
    } else {
      changed.push(rel)
    }
  }
  let cleanliness = if changed.length() == 0 && untracked.length() == 0 {
    Clean
  } else {
    Dirty
  }
  {
    worktree_path,
    cleanliness,
    changed_files: changed,
    untracked_files: untracked,
    is_linked,
    common_git_dir,
  }
}

// ============================================================================
// Native Host Wrappers for Linked Worktrees (`SRC-005`)
// ============================================================================

///|
pub fn worktree_add(
  repo_dir : String,
  worktree_path : String,
  branch : String,
  create_branch? : Bool = false,
  start_point? : String = "",
) -> Result[WorktreeEntry, DreamscapeError] {
  if repo_dir.length() == 0 || worktree_path.length() == 0 {
    return Err(InvalidInput("repo_dir and worktree_path must be non-empty"))
  }
  if wt_has_nul(repo_dir) ||
    wt_has_nul(worktree_path) ||
    wt_has_nul(branch) ||
    wt_has_nul(start_point) {
    return Err(InvalidInput("NUL byte in worktree_add arguments"))
  }
  if wt_starts_with(branch, "-") || wt_starts_with(start_point, "-") {
    return Err(InvalidInput("worktree branch and base cannot start with '-'"))
  }
  if !(is_dir(repo_dir)) {
    return Err(WorkspaceScopeError("durable repository does not exist: " + repo_dir))
  }
  if path_exists(worktree_path) {
    return Err(
      WorkspaceScopeError("worktree target path already exists: " + worktree_path),
    )
  }
  let repo_common = match wt_resolve_common_git_dir(repo_dir) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let res = match
    wt_run_git(
      argv_worktree_add(
        repo_dir,
        worktree_path,
        branch,
        create_branch~,
        start_point~,
      ),
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if res.returncode != 0 {
    return Err(
      HostCommandError(
        "git worktree add failed (" +
        res.returncode.to_string() +
        "): " +
        wt_trim(res.stderr),
      ),
    )
  }
  let wt_common = match wt_verify_linked_git_worktree(worktree_path) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  if wt_resolve_realpath(wt_common) != wt_resolve_realpath(repo_common) {
    return Err(
      WorkspaceScopeError(
        "linked worktree common git dir mismatch: expected " +
        repo_common +
        ", got " +
        wt_common,
      ),
    )
  }
  ignore(fsync_path(repo_common))
  let canon_wt = wt_resolve_realpath(worktree_path)
  let entries = match worktree_list(repo_dir) {
    Ok(es) => es
    Err(e) => return Err(e)
  }
  for e in entries {
    if wt_resolve_realpath(e.path) == canon_wt {
      return Ok(e)
    }
  }
  let head_oid = match wt_run_git(argv_worktree_rev_parse_head(worktree_path)) {
    Ok(r) => if r.returncode == 0 { wt_trim(r.stdout) } else { "" }
    Err(_) => ""
  }
  Ok({
    path: canon_wt,
    head_oid,
    branch,
    is_bare: false,
    is_detached: branch.length() == 0,
    is_locked: false,
    is_prunable: false,
    lock_reason: "",
    prunable_reason: "",
  })
}

///|
pub fn worktree_commit(
  worktree_path : String,
  message : String,
  stage_all? : Bool = false,
  author_name? : String = "",
  author_email? : String = "",
) -> Result[String, DreamscapeError] {
  if worktree_path.length() == 0 || wt_trim(message).length() == 0 {
    return Err(InvalidInput("worktree_path and commit message must be non-empty"))
  }
  let common_dir = match wt_verify_linked_git_worktree(worktree_path) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  if stage_all {
    let add_res = match wt_run_git(argv_worktree_stage_all(worktree_path)) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if add_res.returncode != 0 {
      return Err(
        HostCommandError(
          "git add -A failed (" +
          add_res.returncode.to_string() +
          "): " +
          wt_trim(add_res.stderr),
        ),
      )
    }
  }
  let commit_res = match
    wt_run_git(
      argv_worktree_commit(
        worktree_path,
        message,
        author_name~,
        author_email~,
      ),
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if commit_res.returncode != 0 {
    return Err(
      HostCommandError(
        "git commit failed (" +
        commit_res.returncode.to_string() +
        "): " +
        wt_trim(commit_res.stderr) +
        " " +
        wt_trim(commit_res.stdout),
      ),
    )
  }
  // Extra directory fsync on durable SSD common repo after Git's core.fsync=all commit.
  ignore(fsync_path(common_dir))
  let head_res = match wt_run_git(argv_worktree_rev_parse_head(worktree_path)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if head_res.returncode != 0 {
    return Err(
      HostCommandError(
        "git rev-parse HEAD failed after commit: " + wt_trim(head_res.stderr),
      ),
    )
  }
  Ok(wt_trim(head_res.stdout))
}

///|
pub fn worktree_list(
  repo_dir : String,
) -> Result[Array[WorktreeEntry], DreamscapeError] {
  if repo_dir.length() == 0 || !(is_dir(repo_dir)) {
    return Err(WorkspaceScopeError("repository directory not found: " + repo_dir))
  }
  let res = match wt_run_git(argv_worktree_list(repo_dir)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if res.returncode != 0 {
    return Err(
      HostCommandError(
        "git worktree list failed (" +
        res.returncode.to_string() +
        "): " +
        wt_trim(res.stderr),
      ),
    )
  }
  Ok(parse_worktree_list_porcelain(res.stdout))
}

///|
pub fn worktree_status(
  worktree_path : String,
) -> Result[WorktreeStatus, DreamscapeError] {
  if worktree_path.length() == 0 || !(is_dir(worktree_path)) {
    return Err(
      WorkspaceScopeError("worktree directory not found: " + worktree_path),
    )
  }
  let res = match wt_run_git(argv_worktree_status(worktree_path)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if res.returncode != 0 {
    return Err(
      HostCommandError(
        "git status failed (" +
        res.returncode.to_string() +
        "): " +
        wt_trim(res.stderr),
      ),
    )
  }
  let is_linked = is_file(path_join(worktree_path, ".git"))
  let common_dir = match wt_resolve_common_git_dir(worktree_path) {
    Ok(d) => d
    Err(_) => ""
  }
  Ok(
    parse_worktree_status_porcelain(
      worktree_path,
      res.stdout,
      is_linked,
      common_dir,
    ),
  )
}

///|
pub fn worktree_remove(
  repo_dir : String,
  worktree_path : String,
  force? : Bool = false,
) -> Result[Unit, DreamscapeError] {
  if repo_dir.length() == 0 || worktree_path.length() == 0 {
    return Err(InvalidInput("repo_dir and worktree_path must be non-empty"))
  }
  if is_dir(path_join(worktree_path, ".git")) {
    return Err(
      WorkspaceScopeError(
        "refusing to remove main durable repository worktree: " + worktree_path,
      ),
    )
  }
  if !(force) && is_dir(worktree_path) {
    let st = match worktree_status(worktree_path) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if st.cleanliness == Dirty {
      return Err(
        WorkspaceScopeError(
          "refusing to remove dirty worktree without destroying uncommitted changes: " +
          worktree_path,
        ),
      )
    }
  }
  let res = match wt_run_git(argv_worktree_remove(repo_dir, worktree_path, force~)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if res.returncode != 0 {
    return Err(
      HostCommandError(
        "git worktree remove failed (" +
        res.returncode.to_string() +
        "): " +
        wt_trim(res.stderr),
      ),
    )
  }
  Ok(())
}

///|
pub fn worktree_prune(
  repo_dir : String,
  dry_run? : Bool = false,
) -> Result[String, DreamscapeError] {
  if repo_dir.length() == 0 || !(is_dir(repo_dir)) {
    return Err(WorkspaceScopeError("repository directory not found: " + repo_dir))
  }
  let res = match wt_run_git(argv_worktree_prune(repo_dir, dry_run~)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if res.returncode != 0 {
    return Err(
      HostCommandError(
        "git worktree prune failed (" +
        res.returncode.to_string() +
        "): " +
        wt_trim(res.stderr),
      ),
    )
  }
  let out = wt_trim(res.stdout)
  let err = wt_trim(res.stderr)
  if out.length() > 0 && err.length() > 0 {
    Ok(out + "\n" + err)
  } else if out.length() > 0 {
    Ok(out)
  } else {
    Ok(err)
  }
}

///|
pub fn retire_worktrees(
  repo_dir : String,
  base_ref? : String = "HEAD",
  busy_worktree_pids? : Array[(String, Int)] = [],
  require_merged? : Bool = true,
) -> Result[WorktreeRetireReport, DreamscapeError] {
  if wt_starts_with(base_ref, "-") || wt_has_nul(base_ref) {
    return Err(InvalidInput("invalid worktree retirement base reference"))
  }
  let entries = match worktree_list(repo_dir) {
    Ok(es) => es
    Err(e) => return Err(e)
  }
  let canon_repo = wt_resolve_realpath(repo_dir)
  let retired : Array[String] = []
  let pruned : Array[String] = []
  let ineligible : Array[WorktreeIneligibleEntry] = []
  let mut needs_prune = false

  for entry in entries {
    if entry.is_bare {
      continue
    }
    let canon_entry = if path_exists(entry.path) {
      wt_resolve_realpath(entry.path)
    } else {
      match wt_normalize_abs_path(entry.path) {
        Ok(p) => p
        Err(_) => entry.path
      }
    }
    // Skip the durable main repository worktree itself.
    if canon_entry == canon_repo || is_dir(path_join(entry.path, ".git")) {
      continue
    }
    if entry.is_locked {
      ineligible.push({
        path: entry.path,
        reason: LockedWorktree(entry.lock_reason),
      })
      continue
    }
    // Collect any active PIDs holding this worktree.
    let pids : Array[Int] = []
    for pair in busy_worktree_pids {
      let busy_path = if path_exists(pair.0) {
        wt_resolve_realpath(pair.0)
      } else {
        match wt_normalize_abs_path(pair.0) {
          Ok(p) => p
          Err(_) => pair.0
        }
      }
      if wt_is_equal_or_subpath(canon_entry, busy_path) {
        pids.push(pair.1)
      }
    }
    if pids.length() > 0 {
      ineligible.push({ path: entry.path, reason: BusyWorktree(pids) })
      continue
    }
    // Missing directory / prunable registration (unlocked, not busy).
    if entry.is_prunable || !(path_exists(entry.path)) {
      needs_prune = true
      pruned.push(entry.path)
      continue
    }
    // Verify clean status without touching uncommitted files.
    let st = match worktree_status(entry.path) {
      Ok(s) => s
      Err(_) => {
        ineligible.push({ path: entry.path, reason: MissingRepoBinding })
        continue
      }
    }
    if !(st.is_linked) {
      ineligible.push({ path: entry.path, reason: MissingRepoBinding })
      continue
    }
    if st.cleanliness == Dirty {
      let dirty_count = st.changed_files.length() + st.untracked_files.length()
      ineligible.push({
        path: entry.path,
        reason: DirtyWorktree(dirty_count),
      })
      continue
    }
    // Check merged status into base_ref if required.
    if require_merged && entry.head_oid.length() > 0 {
      let merge_res = match
        wt_run_git(argv_worktree_is_merged(repo_dir, entry.head_oid, base_ref)) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      if merge_res.returncode != 0 {
        let label = if entry.branch.length() > 0 {
          entry.branch
        } else {
          entry.head_oid
        }
        ineligible.push({ path: entry.path, reason: UnmergedBranch(label) })
        continue
      }
    }
    match worktree_remove(repo_dir, entry.path, force=false) {
      Ok(_) => retired.push(entry.path)
      Err(_) =>
        ineligible.push({ path: entry.path, reason: MissingRepoBinding })
    }
  }

  if needs_prune {
    match worktree_prune(repo_dir, dry_run=false) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok({ retired, pruned, ineligible })
}

// ============================================================================
// Scoped Cache Purge Planning & Execution (`SRC-009`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct CachePurgeSkipped {
  path : String
  reason : String
}

///|
#derive(Eq, Debug)
pub(all) struct ScopedCachePurgePlan {
  scratch_root : String
  expected_dev_id : Int64
  eligible_paths : Array[String]
  protected_paths : Array[String]
  skipped : Array[CachePurgeSkipped]
  plan_digest : String
}

///|
fn wt_compute_cache_purge_digest(
  scratch_root : String,
  expected_dev_id : Int64,
  protected_paths : Array[String],
  eligible_paths : Array[String],
) -> String {
  let sb = StringBuilder()
  sb.write_string("SELUNE_CACHE_PURGE_V2\nroot=")
  sb.write_string(scratch_root)
  sb.write_char('\n')
  sb.write_string("dev_id=")
  sb.write_string(expected_dev_id.to_string())
  sb.write_char('\n')
  for path in protected_paths {
    sb.write_string("protected=")
    sb.write_string(path)
    sb.write_char('\n')
  }
  for p in eligible_paths {
    sb.write_string("purge=")
    sb.write_string(p)
    sb.write_char('\n')
  }
  sha256_hex(sb.to_string())
}

///|
pub fn plan_scoped_cache_purge(
  root : String,
  cache_subdirs : Array[String],
  active_worktree_paths : Array[String],
  context_dir : String,
  expected_dev_id~ : Int64 = 0L,
) -> Result[ScopedCachePurgePlan, DreamscapeError] {
  let norm_root = match wt_normalize_abs_path(root) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if norm_root == "/" {
    return Err(WorkspaceScopeError("scratch root cannot be filesystem root /"))
  }
  if expected_dev_id > 0L {
    match verify_live_mount_identity(norm_root, expected_dev_id) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }

  let norm_worktrees : Array[String] = []
  let protected_paths : Array[String] = []
  for wt in active_worktree_paths {
    if wt.length() == 0 {
      continue
    }
    match wt_normalize_abs_path(wt) {
      Ok(p) => {
        norm_worktrees.push(p)
        protected_paths.push(p)
      }
      Err(e) => return Err(e)
    }
  }
  let norm_ctx_opt : String? = if context_dir.length() > 0 {
    match wt_normalize_abs_path(context_dir) {
      Ok(p) => {
        protected_paths.push(p)
        Some(p)
      }
      Err(e) => return Err(e)
    }
  } else {
    None
  }
  protected_paths.sort_by(wt_lexical_compare)

  let eligible_set : Map[String, Bool] = Map([])
  let eligible_paths : Array[String] = []
  let skipped : Array[CachePurgeSkipped] = []

  for raw_sub in cache_subdirs {
    if !(is_safe_relative_path(raw_sub)) {
      skipped.push({ path: raw_sub, reason: "unsafe_relative_path" })
      continue
    }
    let cand = match wt_normalize_abs_path(path_join(norm_root, raw_sub)) {
      Ok(p) => p
      Err(_) => {
        skipped.push({ path: raw_sub, reason: "invalid_candidate_path" })
        continue
      }
    }
    if !(wt_is_strict_subpath(norm_root, cand)) {
      skipped.push({ path: cand, reason: "outside_scratch_root" })
      continue
    }
    if wt_has_symlink_component(norm_root, raw_sub) {
      skipped.push({ path: cand, reason: "symlink_rejected" })
      continue
    }
    // Check overlap with active worktrees in either direction.
    let mut hits_wt = false
    for wt in norm_worktrees {
      if wt_paths_overlap(cand, wt) {
        hits_wt = true
        break
      }
    }
    if hits_wt {
      skipped.push({ path: cand, reason: "overlaps_active_worktree" })
      continue
    }
    // Check overlap with context projection directory in either direction.
    match norm_ctx_opt {
      Some(ctx) =>
        if wt_paths_overlap(cand, ctx) {
          skipped.push({ path: cand, reason: "overlaps_context_dir" })
          continue
        }
      None => ()
    }
    if !(path_exists(cand)) {
      skipped.push({ path: cand, reason: "not_found" })
      continue
    }
    if expected_dev_id > 0L {
      match stat_mount(cand) {
        Ok(st) if st.is_tmpfs && st.dev_id == expected_dev_id => ()
        _ => {
          skipped.push({ path: cand, reason: "unverified_mount_identity", })
          continue
        }
      }
    }
    if !(eligible_set.contains(cand)) {
      eligible_set[cand] = true
      eligible_paths.push(cand)
    }
  }

  eligible_paths.sort_by(wt_lexical_compare)
  let plan_digest = wt_compute_cache_purge_digest(
    norm_root, expected_dev_id, protected_paths, eligible_paths,
  )
  Ok({
    scratch_root: norm_root,
    expected_dev_id,
    eligible_paths,
    protected_paths,
    skipped,
    plan_digest,
  })
}

///|
pub fn execute_scoped_cache_purge(
  plan : ScopedCachePurgePlan,
  confirmed_digest : String,
) -> Result[Array[String], DreamscapeError] {
  let digest = wt_compute_cache_purge_digest(
    plan.scratch_root,
    plan.expected_dev_id,
    plan.protected_paths,
    plan.eligible_paths,
  )
  if !constant_time_eq_str(digest, confirmed_digest) ||
    !constant_time_eq_str(plan.plan_digest, digest) {
    return Err(
      AuthorizationDenied(
        "cache purge confirmation digest does not match reviewed plan",
      ),
    )
  }
  if plan.expected_dev_id <= 0L {
    return Err(
      MountInvalid("cache purge requires a registered tmpfs device ID"),
    )
  }
  let root = match wt_normalize_abs_path(plan.scratch_root) {
    Ok(p) if p == plan.scratch_root && p != "/" => p
    _ => return Err(WorkspaceScopeError("invalid cache purge root"))
  }
  match verify_live_mount_identity(root, plan.expected_dev_id) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let relative_paths : Array[String] = []
  for target in plan.eligible_paths {
    let relative = match wt_strip_prefix(target, root + "/") {
      Some(rel) if is_safe_relative_path(rel) => rel
      _ =>
        return Err(
          WorkspaceScopeError(
            "cache purge path escapes registered root: " + target,
          ),
        )
    }
    let normalized = match wt_normalize_abs_path(target) {
      Ok(p) => p
      Err(e) => return Err(e)
    }
    if normalized != target || wt_has_symlink_component(root, relative) {
      return Err(WorkspaceScopeError("unsafe cache purge target: " + target))
    }
    for protected_path in plan.protected_paths {
      if wt_paths_overlap(target, protected_path) {
        return Err(
          WorkspaceScopeError(
            "cache purge target overlaps protected path: " + target,
          ),
        )
      }
    }
    relative_paths.push(relative)
  }
  let root_bytes = str_to_utf8(root)
  let removed : Array[String] = []
  for i, relative in relative_paths {
    let rel_bytes = str_to_utf8(relative)
    if ffi_ds_purge_tree(
        root_bytes,
        root_bytes.length(),
        rel_bytes,
        rel_bytes.length(),
        plan.expected_dev_id,
      ) !=
      0 {
      return Err(
        WorkspaceScopeError(
          "cache purge could not verify or remove path: " +
          plan.eligible_paths[i],
        ),
      )
    }
    removed.push(plan.eligible_paths[i])
  }
  Ok(removed)
}

// ============================================================================
// Teardown Safety Guard (`SRC-009`) — Never Lazy Unmount
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) enum TeardownVerdict {
  Allowed
  AllowedWithOwnerAcceptedLoss
  BlockedBusyOrDirty
}

///|
#derive(Eq, Debug)
pub(all) struct TeardownSafetyReport {
  verdict : TeardownVerdict
  is_safe_to_unmount : Bool
  dirty_workspaces : Array[String]
  active_pids : Array[Int]
  owner_accepted_loss : Bool
  allow_lazy_unmount : Bool
  required_actions : Array[String]
  unmount_argv : Array[String]
}

///|
pub fn assert_no_lazy_unmount(
  argv : Array[String],
) -> Result[Unit, DreamscapeError] {
  for arg in argv {
    if arg == "-l" || arg == "--lazy" {
      return Err(
        UnsupportedOperation(
          "lazy unmount (-l / --lazy) is strictly forbidden for scratch teardown",
        ),
      )
    }
    let chars = arg.to_array()
    if chars.length() >= 2 && chars[0] == '-' && chars[1] != '-' {
      for i = 1; i < chars.length(); i = i + 1 {
        if chars[i] == 'l' {
          return Err(
            UnsupportedOperation(
              "combined short flag containing lazy unmount (-l) is strictly forbidden: " +
              arg,
            ),
          )
        }
      }
    }
  }
  Ok(())
}

///|
pub fn check_teardown_safety(
  dirty_workspaces : Array[String],
  active_pids : Array[Int],
  owner_accepted_loss : Bool,
  mount_point? : String = "/mnt/ai-scratch",
) -> TeardownSafetyReport {
  let actions : Array[String] = []
  let has_dirty = dirty_workspaces.length() > 0
  let has_busy = active_pids.length() > 0

  if has_busy {
    actions.push("quiesce_active_processes")
  }
  if has_dirty && !(owner_accepted_loss) {
    actions.push("checkpoint_or_flush_dirty_workspaces")
    actions.push("or_obtain_explicit_owner_loss_acceptance")
  }

  // Active processes holding the mount ALWAYS block teardown until quiesced:
  // lazy unmount (-l) is never permitted!
  if has_busy {
    return {
      verdict: BlockedBusyOrDirty,
      is_safe_to_unmount: false,
      dirty_workspaces,
      active_pids,
      owner_accepted_loss,
      allow_lazy_unmount: false,
      required_actions: actions,
      unmount_argv: [],
    }
  }
  if has_dirty && !(owner_accepted_loss) {
    return {
      verdict: BlockedBusyOrDirty,
      is_safe_to_unmount: false,
      dirty_workspaces,
      active_pids,
      owner_accepted_loss,
      allow_lazy_unmount: false,
      required_actions: actions,
      unmount_argv: [],
    }
  }
  let verdict = if has_dirty {
    AllowedWithOwnerAcceptedLoss
  } else {
    Allowed
  }
  {
    verdict,
    is_safe_to_unmount: true,
    dirty_workspaces,
    active_pids,
    owner_accepted_loss,
    allow_lazy_unmount: false,
    required_actions: [],
    unmount_argv: ["umount", "--", mount_point],
  }
}

///|
pub fn require_teardown_safe(
  dirty_workspaces : Array[String],
  active_pids : Array[Int],
  owner_accepted_loss : Bool,
  mount_point? : String = "/mnt/ai-scratch",
) -> Result[TeardownSafetyReport, DreamscapeError] {
  let report = check_teardown_safety(
    dirty_workspaces,
    active_pids,
    owner_accepted_loss,
    mount_point~,
  )
  if !(report.is_safe_to_unmount) {
    if active_pids.length() > 0 {
      return Err(
        WorkspaceScopeError(
          "teardown blocked: " +
          active_pids.length().to_string() +
          " active process(es) still hold scratch mount (quiesce required; lazy unmount forbidden)",
        ),
      )
    }
    return Err(
      OwnerActionRequired(
        "teardown blocked: " +
        dirty_workspaces.length().to_string() +
        " dirty workspace(s) have unsaved changes (checkpoint/flush or explicit owner loss acceptance required)",
      ),
    )
  }
  match assert_no_lazy_unmount(report.unmount_argv) {
    Ok(_) => Ok(report)
    Err(e) => Err(e)
  }
}
