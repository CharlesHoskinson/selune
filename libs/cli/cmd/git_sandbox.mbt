///|
/// Toolchain lock, Git atomic tree operations (P0-01/P0-02/P0-06), hermetic bwrap
/// sandbox execution with mandatory memory/process limits (P0-03), and W3C telemetry (Sec 18).

///|
pub let sandbox_policy_id : String = "bwrap-unshare-all-net:ro-src:clearenv:C:UTC"

///|
pub let default_memory_mb : Int = 4096

///|
pub let default_tasks_max : Int = 512

///|
pub let max_captured_output_bytes : Int = 2097152

///|
pub let disclosure_policy_version : String = "selune-disclosure/1"

///|
pub let mandatory_obligations : Array[String] = [
  "integrity_gate",
  "whole_program_check",
  "unit_tests",
]

///|
pub fn is_valid_evidence_status(st : String) -> Bool {
  st == "proved" ||
  st == "passed" ||
  st == "failed" ||
  st == "disproved" ||
  st == "counterexample" ||
  st == "timeout" ||
  st == "unknown" ||
  st == "unsupported" ||
  st == "cancelled" ||
  st == "tool-error"
}

///|
pub fn is_acceptable_evidence_status(st : String) -> Bool {
  st == "proved" || st == "passed"
}

///|
/// Discover Selûne platform root from argv[0] or cwd without ever hardcoding user home paths.
pub fn discover_platform_root() -> String {
  match get_env_opt("SELUNE_PLATFORM_ROOT") {
    Some(r) =>
      if !r.is_empty() && is_dir_follow(r) {
        return realpath_or(r)
      }
    None => ()
  }
  let argv = @env.args()
  if !argv.is_empty() {
    let exe = realpath_or(argv[0])
    let mut cur = path_parent(exe)
    for _i = 0; _i < 10; _i = _i + 1 {
      if is_file_follow(path_join(cur, "toolchain.lock")) &&
        is_dir_follow(path_join(cur, "schemas")) {
        return cur
      }
      let next = path_parent(cur)
      if next == cur {
        break
      }
      cur = next
    }
  }
  match @env.current_dir() {
    Some(cwd) => {
      let mut cur = realpath_or(cwd)
      for _i = 0; _i < 8; _i = _i + 1 {
        if is_file_follow(path_join(cur, "toolchain.lock")) &&
          is_dir_follow(path_join(cur, "schemas")) {
          return cur
        }
        let next = path_parent(cur)
        if next == cur {
          break
        }
        cur = next
      }
      cwd
    }
    None => "."
  }
}

///|
/// Toolchain root for a `moon` binary path: `/x/bin/moon` maps to `/x`.
/// Returns an empty string when the path has no `/bin/moon` suffix.
fn moon_home_from_moon_bin(moon_bin : String) -> String {
  let suffix = "/bin/moon"
  if moon_bin.length() > suffix.length() && moon_bin.has_suffix(suffix) {
    substr(moon_bin, 0, moon_bin.length() - suffix.length())
  } else {
    ""
  }
}

///|
/// Resolve the host MoonBit toolchain root that the sandbox binds to
/// `/opt/moon`. Resolution mirrors the wrapper: an explicit `MOON_HOME`
/// wins, then the `moon` binary found on `PATH` (canonicalized, so a
/// `~/.local/bin/moon` symlink resolves to its real toolchain root), then
/// the conventional `$HOME/.moon`. Only the toolchain root itself is ever
/// bound, never `$HOME` or `~/.local` as a whole. Returns `None` when no
/// toolchain root contains `bin/moon`.
pub fn resolved_moon_home() -> String? {
  match get_env_opt("MOON_HOME") {
    Some(env_home) =>
      if !env_home.is_empty() && is_file_follow(env_home + "/bin/moon") {
        return Some(realpath_or(env_home))
      }
    None => ()
  }
  match which_bin("moon") {
    Some(moon_bin) => {
      let root = moon_home_from_moon_bin(realpath_or(moon_bin))
      if !root.is_empty() && is_file_follow(root + "/bin/moon") {
        return Some(root)
      }
    }
    None => ()
  }
  let fallback = path_join(home_dir(), ".moon")
  if is_file_follow(fallback + "/bin/moon") {
    Some(realpath_or(fallback))
  } else {
    None
  }
}

///|
pub fn moon_env_map() -> Map[String, String] {
  let env : Map[String, String] = Map([])
  let moon_bin = match resolved_moon_home() {
    Some(home) => path_join(home, "bin")
    None => path_join(home_dir(), ".moon/bin")
  }
  let cur_path = get_env_or("PATH", "/usr/bin:/bin")
  let has_moon = array_contains_str(split_char(cur_path, ':'), moon_bin)
  env["PATH"] = if has_moon {
    cur_path
  } else if cur_path.is_empty() {
    moon_bin
  } else {
    moon_bin + ":" + cur_path
  }
  env["LC_ALL"] = "C"
  env["TZ"] = "UTC"
  env["GIT_NO_LAZY_FETCH"] = "1"
  env
}

///|
pub fn git_run(
  repo : String,
  args : Array[String],
  extra_env? : Map[String, String] = Map([]),
  stdin_bytes? : Bytes = Bytes::make(0, b'\x00'),
) -> Result[ExecResult, String] {
  let argv : Array[String] = ["git", "-C", repo]
  for a in args {
    argv.push(a)
  }
  let env = moon_env_map()
  extra_env.each((k, v) => env[k] = v)
  exec_cmd(argv, env~, stdin_bytes~, timeout_ms=120000L)
}

///|
pub fn git_run_ok(
  repo : String,
  args : Array[String],
  extra_env? : Map[String, String] = Map([]),
  stdin_bytes? : Bytes = Bytes::make(0, b'\x00'),
) -> Result[String, String] {
  match git_run(repo, args, extra_env~, stdin_bytes~) {
    Ok(res) =>
      if res.exit_code == 0 {
        Ok(res.stdout)
      } else {
        let msg = if !res.stderr.trim().is_empty() {
          res.stderr.trim().to_owned()
        } else {
          res.stdout.trim().to_owned()
        }
        let cmd_str = join_strings(args, " ")
        Err("git \{cmd_str} failed (rc=\{res.exit_code}): \{msg}")
      }
    Err(e) => Err(e)
  }
}

///|
pub fn resolve_git_dir(repo : String) -> String? {
  let dot_git = path_join(repo, ".git")
  if !path_exists_any(dot_git) {
    return None
  }
  match git_run(repo, ["rev-parse", "--git-dir"]) {
    Ok(res) =>
      if res.exit_code == 0 {
        let g = res.stdout.trim().to_owned()
        if g.is_empty() {
          None
        } else if g.has_prefix("/") {
          Some(g)
        } else {
          Some(realpath_or(path_join(repo, g)))
        }
      } else {
        None
      }
    Err(_) => None
  }
}

///|
pub fn has_git_repo(repo : String) -> Bool {
  resolve_git_dir(repo) is Some(_)
}

///|
pub fn ensure_agentic_dir(repo : String) -> String {
  let adir = path_join(repo, ".agentic")
  let subs = [
    "fact_store",
    "fact_store/shards",
    "fact_store/manifests",
    "packs",
    "worktrees",
    "handles",
    "journal",
    "telemetry",
  ]
  for sub in subs {
    ignore(mkdir_p(path_join(adir, sub)))
  }
  match resolve_git_dir(repo) {
    Some(gdir) => {
      let info_dir = path_join(gdir, "info")
      if is_dir_follow(info_dir) {
        let exclude = path_join(info_dir, "exclude")
        let existing = match read_file_str(exclude) {
          Ok(s) => s
          Err(_) => ""
        }
        let lines = split_lines(existing)
        if !array_contains_str(lines, ".agentic/") {
          let prefix = if !existing.is_empty() && !existing.has_suffix("\n") {
            "\n"
          } else {
            ""
          }
          ignore(append_file_str(exclude, prefix + ".agentic/\n"))
        }
      }
    }
    None => ()
  }
  adir
}

///|
pub fn find_toolchain_lock(repo : String) -> Result[String, String] {
  let local_lock = path_join(repo, "toolchain.lock")
  if is_file_follow(local_lock) {
    return Ok(local_lock)
  }
  let root_lock = path_join(discover_platform_root(), "toolchain.lock")
  if is_file_follow(root_lock) {
    return Ok(root_lock)
  }
  Err("toolchain.lock not found in \{repo} or platform root")
}

///|
pub fn get_toolchain_info(repo : String) -> Result[Json, String] {
  let lock_path = match find_toolchain_lock(repo) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let raw = match read_file_bytes(lock_path) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let text = @utf8.decode_lossy(raw[:])
  // Gap 77: unify ToolchainDigest with libs/toolchain & libs/identity (CRLF -> LF normalized)
  let digest = @tc.canonical_toolchain_digest(text)
  let versions : Map[String, Json] = Map([])
  let mut section = ""
  for raw_line in split_lines(text) {
    let s = raw_line.trim().to_owned()
    if s.is_empty() || s.has_prefix("#") {
      continue
    }
    if s.has_prefix("[") && s.has_suffix("]") {
      section = substr(s, 1, s.length() - 1).trim().to_owned()
    } else {
      let eq = str_find(s, "=")
      if eq > 0 {
        let k = substr(s, 0, eq).trim().to_owned()
        let mut v = substr(s, eq + 1, s.length()).trim().to_owned()
        if v.length() >= 2 && v.has_prefix("\"") && v.has_suffix("\"") {
          v = substr(v, 1, v.length() - 1)
        }
        let full_k = if section.is_empty() { k } else { "\{section}.\{k}" }
        versions[full_k] = jstr(v)
      }
    }
  }
  Ok(
    jobj([
      ("schema", jstr("moonbit-toolchain-lock/1")),
      ("lock_path", jstr(lock_path)),
      ("toolchain_digest", jstr(digest)),
      ("versions", Json::object(versions)),
    ]),
  )
}

///|
pub fn get_toolchain_digest(repo : String) -> Result[String, String] {
  match get_toolchain_info(repo) {
    Ok(info) => Ok(jget_str_or(info, "toolchain_digest", ""))
    Err(e) => Err(e)
  }
}

///|
pub fn get_head_revision(repo : String) -> String {
  if has_git_repo(repo) {
    match git_run(repo, ["rev-parse", "HEAD"]) {
      Ok(res) =>
        if res.exit_code == 0 {
          let sha = res.stdout.trim().to_owned()
          if !sha.is_empty() {
            return "rev:" + sha
          }
        }
      Err(_) => ()
    }
  }
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(repo, [".git", ".agentic", "_build", ".mooncakes"], entries)
  let buf = StringBuilder()
  for item in entries {
    let (abs_p, rel, kind) = item
    if kind == 1 {
      buf.write_string(rel)
      buf.write_char('\u0000')
      match read_file_bytes(abs_p) {
        Ok(b) => buf.write_string(sha256_bytes_hex(b))
        Err(_) => ()
      }
      buf.write_char('\u0000')
    }
  }
  "rev:" + substr(sha256_str_hex(buf.to_string()), 0, 40)
}

///|
pub fn normalize_rev(repo : String, rev : String?) -> String {
  match rev {
    None => get_head_revision(repo)
    Some(r) => {
      if r.is_empty() || r == "HEAD" {
        return get_head_revision(repo)
      }
      let raw = if r.has_prefix("rev:") { substr(r, 4, r.length()) } else { r }
      if has_git_repo(repo) {
        match git_run(repo, ["rev-parse", "--verify", "\{raw}^{commit}"]) {
          Ok(res) =>
            if res.exit_code == 0 {
              let sha = res.stdout.trim().to_owned()
              if !sha.is_empty() {
                return "rev:" + sha
              }
            }
          Err(_) => ()
        }
      }
      if r.has_prefix("rev:") { r } else { "rev:" + r }
    }
  }
}

///|
/// Extract COMPLETE immutable Git commit or tree object into `dst` using a private
/// `GIT_INDEX_FILE` + `git read-tree` + `git checkout-index -a -f` (NEVER `git archive`!).
/// Preserves symlinks (120000), export-ignore files, and executable modes (100755).
pub fn extract_git_tree_to_dir(
  repo : String,
  tree_or_commit : String,
  dst : String,
) -> Result[Unit, String] {
  if path_exists_any(dst) {
    ignore(rmtree(dst))
  }
  if !mkdir_p(dst) {
    return Err("failed to create extraction dir: \{dst}")
  }
  let clean_ref = if tree_or_commit.has_prefix("rev:") {
    substr(tree_or_commit, 4, tree_or_commit.length())
  } else {
    tree_or_commit
  }
  match resolve_git_dir(repo) {
    Some(git_dir) => {
      match git_run(repo, ["cat-file", "-e", "\{clean_ref}^{tree}"]) {
        Ok(chk) =>
          if chk.exit_code != 0 {
            return Err("Requested Git commit/tree not found: \{tree_or_commit}")
          }
        Err(e) => return Err(e)
      }
      let idx_path = path_join(
        path_parent(dst),
        ".selune-ext-\{get_pid()}-\{now_ns()}.idx",
      )
      ignore(unlink_path(idx_path))
      let env = moon_env_map()
      // Gap 45: explicitly isolate Git index and work-tree env so extracting a parent snapshot
      // never leaks into or reads from a parent working tree or outer Git repository.
      env["GIT_INDEX_FILE"] = idx_path
      env["GIT_DIR"] = git_dir
      env["GIT_CONFIG_NOSYSTEM"] = "1"
      let rt_res = exec_cmd(
        ["git", "--git-dir=\{git_dir}", "read-tree", "\{clean_ref}^{tree}"],
        env~,
      )
      match rt_res {
        Ok(r) =>
          if r.exit_code != 0 {
            ignore(unlink_path(idx_path))
            return Err("git read-tree failed: \{r.stderr}")
          }
        Err(e) => {
          ignore(unlink_path(idx_path))
          return Err(e)
        }
      }
      let dst_abs = strip_trailing_slashes(realpath_or(dst)) + "/"
      let co_res = exec_cmd(
        [
          "git",
          "--git-dir=\{git_dir}",
          "checkout-index",
          "-a",
          "-f",
          "--prefix=\{dst_abs}",
        ],
        env~,
      )
      ignore(unlink_path(idx_path))
      match co_res {
        Ok(r) =>
          if r.exit_code != 0 {
            return Err("git checkout-index failed: \{r.stderr}")
          }
        Err(e) => return Err(e)
      }
      let repo_mc = path_join(repo, ".mooncakes")
      let dst_mc = path_join(dst, ".mooncakes")
      if path_exists_any(repo_mc) && !path_exists_any(dst_mc) {
        ignore(mkdir_p(dst_mc))
      }
      Ok(())
    }
    None =>
      copy_tree_filtered(repo, dst, [".git", ".agentic", "_build"])
  }
}

///|
/// Return Map[rel_path, (mode, oid)] for every entry in `<ref>^{tree}`.
pub fn list_git_tree_entries(
  repo : String,
  ref_str : String,
) -> Result[Map[String, (String, String)], String] {
  let clean_ref = if ref_str.has_prefix("rev:") {
    substr(ref_str, 4, ref_str.length())
  } else {
    ref_str
  }
  let out = match git_run_ok(repo, ["ls-tree", "-r", "\{clean_ref}^{tree}"]) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let map : Map[String, (String, String)] = Map([])
  for ln in split_lines(out) {
    if ln.is_empty() {
      continue
    }
    let tab = str_find(ln, "\t")
    if tab <= 0 {
      continue
    }
    let meta = substr(ln, 0, tab)
    let mut rel = substr(ln, tab + 1, ln.length())
    if rel.length() >= 2 && rel.has_prefix("\"") && rel.has_suffix("\"") {
      rel = substr(rel, 1, rel.length() - 1)
    }
    let parts = split_char(meta, ' ')
    if parts.length() >= 3 {
      map[rel] = (parts[0], parts[2])
    }
  }
  Ok(map)
}

///|
fn git_hash_bytes(
  git_dir : String,
  data : Bytes,
  env : Map[String, String],
) -> Result[String, String] {
  match
    exec_cmd(
      ["git", "--git-dir=\{git_dir}", "hash-object", "-w", "--stdin"],
      env~,
      stdin_bytes=data,
    ) {
    Ok(r) =>
      if r.exit_code == 0 {
        Ok(r.stdout.trim().to_owned())
      } else {
        Err("git hash-object --stdin failed: \{r.stderr}")
      }
    Err(e) => Err(e)
  }
}

///|
fn git_hash_file(
  git_dir : String,
  path : String,
  env : Map[String, String],
) -> Result[String, String] {
  match
    exec_cmd(
      ["git", "--git-dir=\{git_dir}", "hash-object", "-w", "--", path],
      env~,
    ) {
    Ok(r) =>
      if r.exit_code == 0 {
        Ok(r.stdout.trim().to_owned())
      } else {
        Err("git hash-object failed for \{path}: \{r.stderr}")
      }
    Err(e) => Err(e)
  }
}

///|
pub fn collect_changed_mbti_paths(
  repo : String,
  base_ref : String,
  wt : String,
) -> Array[String] {
  let base_entries : Map[String, (String, String)] = match resolve_git_dir(repo) {
    Some(_) =>
      match list_git_tree_entries(repo, base_ref) {
        Ok(m) => m
        Err(_) => Map([])
      }
    None => Map([])
  }
  let git_dir_opt = resolve_git_dir(repo)
  let env = moon_env_map()
  let entries : Array[(String, String, Int)] = []
  walk_tree_no_follow(wt, [".git", ".agentic", "_build", ".mooncakes"], entries)
  let changed : Array[String] = []
  for item in entries {
    let (abs_p, rel, kind) = item
    if kind != 1 || !rel.has_suffix(".mbti") {
      continue
    }
    match git_dir_opt {
      Some(git_dir) =>
        match git_hash_file(git_dir, abs_p, env) {
          Ok(oid) =>
            match base_entries.get(rel) {
              Some((_, boid)) => if boid != oid { changed.push(rel) }
              None => changed.push(rel)
            }
          Err(_) => ()
        }
      None => changed.push(rel)
    }
  }
  dedup_sorted(changed)
}

///|
/// Compute exact 40-hex Git tree SHA using a private `GIT_INDEX_FILE` (P0-01).
/// Preserves regular files (100644/100755), symlinks (120000), gitlinks (160000),
/// and export-ignore files verbatim without ever touching shared `.git/index`.
pub fn materialize_git_tree(
  repo : String,
  wt : String,
  base_ref? : String? = None,
  changed_paths? : Array[String]? = None,
) -> Result[String?, String] {
  let git_dir = match resolve_git_dir(repo) {
    Some(g) => g
    None => return Ok(None)
  }
  let clean_base : String? = match base_ref {
    Some(r) =>
      if r.is_empty() {
        None
      } else if r.has_prefix("rev:") {
        Some(substr(r, 4, r.length()))
      } else {
        Some(r)
      }
    None => None
  }
  let base_entries : Map[String, (String, String)] = match clean_base {
    Some(cb) =>
      match list_git_tree_entries(repo, cb) {
        Ok(m) => m
        Err(e) => return Err(e)
      }
    None => Map([])
  }
  let idx_path = path_join(
    path_parent(wt),
    ".selune-idx-\{get_pid()}-\{now_ns()}.idx",
  )
  ignore(unlink_path(idx_path))
  let env = moon_env_map()
  env["GIT_INDEX_FILE"] = idx_path

  fn stage_path(rel : String) -> Result[Unit, String] {
    let full = path_join(wt, rel)
    let kind = lstat_kind(full)
    if kind == 3 {
      match readlink_path(full) {
        Some(target) =>
          match git_hash_bytes(git_dir, @utf8.encode(target), env) {
            Ok(oid) =>
              match
                exec_cmd(
                  [
                    "git",
                    "--git-dir=\{git_dir}",
                    "update-index",
                    "--add",
                    "--cacheinfo",
                    "120000,\{oid},\{rel}",
                  ],
                  env~,
                ) {
                Ok(r) =>
                  if r.exit_code == 0 {
                    Ok(())
                  } else {
                    Err("update-index symlink failed: \{r.stderr}")
                  }
                Err(e) => Err(e)
              }
            Err(e) => Err(e)
          }
        None => Err("readlink failed: \{full}")
      }
    } else if kind == 1 {
      match git_hash_file(git_dir, full, env) {
        Ok(oid) => {
          let mode = match base_entries.get(rel) {
            Some((bm, _)) =>
              if bm == "100644" || bm == "100755" {
                bm
              } else if is_exec_file(full) {
                "100755"
              } else {
                "100644"
              }
            None => if is_exec_file(full) { "100755" } else { "100644" }
          }
          match
            exec_cmd(
              [
                "git",
                "--git-dir=\{git_dir}",
                "update-index",
                "--add",
                "--cacheinfo",
                "\{mode},\{oid},\{rel}",
              ],
              env~,
            ) {
            Ok(r) =>
              if r.exit_code == 0 {
                Ok(())
              } else {
                Err("update-index file failed: \{r.stderr}")
              }
            Err(e) => Err(e)
          }
        }
        Err(e) => Err(e)
      }
    } else {
      ignore(
        exec_cmd(
          [
            "git",
            "--git-dir=\{git_dir}",
            "update-index",
            "--force-remove",
            "--",
            rel,
          ],
          env~,
        ),
      )
      Ok(())
    }
  }

  let setup_res : Result[Unit, String] = match (clean_base, changed_paths) {
    (Some(cb), Some(cpaths)) => {
      let rt_res = exec_cmd(
        ["git", "--git-dir=\{git_dir}", "read-tree", "\{cb}^{tree}"],
        env~,
      )
      match rt_res {
        Ok(r) =>
          if r.exit_code != 0 {
            Err("git read-tree failed: \{r.stderr}")
          } else {
            let mut err_opt : String? = None
            for rel in dedup_sorted(cpaths) {
              if has_any_path_part(rel, [
                ".git",
                ".agentic",
                "_build",
                ".cell_home",
                ".cell_tmp",
                ".cell_objects",
              ]) {
                continue
              }
              if has_any_path_part(rel, [".mooncakes"]) &&
                base_entries.get(rel) is None {
                continue
              }
              match stage_path(rel) {
                Ok(_) => ()
                Err(e) => {
                  err_opt = Some(e)
                  break
                }
              }
            }
            match err_opt {
              Some(e) => Err(e)
              None => Ok(())
            }
          }
        Err(e) => Err(e)
      }
    }
    _ => {
      let mut tracked_mc = false
      base_entries.each((k, _v) => {
        if k == ".mooncakes" || k.has_prefix(".mooncakes/") {
          tracked_mc = true
        }
      })
      let skip_dirs = if tracked_mc {
        [".git", ".agentic", "_build", ".cell_home", ".cell_tmp", ".cell_objects"]
      } else {
        [
          ".git",
          ".agentic",
          "_build",
          ".mooncakes",
          ".cell_home",
          ".cell_tmp",
          ".cell_objects",
        ]
      }
      let entries : Array[(String, String, Int)] = []
      walk_tree_no_follow(wt, skip_dirs, entries)
      let mut err_opt : String? = None
      for item in entries {
        let (_abs, rel, kind) = item
        if kind == 1 || kind == 3 {
          match stage_path(rel) {
            Ok(_) => ()
            Err(e) => {
              err_opt = Some(e)
              break
            }
          }
        }
      }
      match err_opt {
        Some(e) => Err(e)
        None => {
          // Preserve gitlinks (160000) from base_entries
          let gl_keys : Array[String] = []
          base_entries.each((k, v) => if v.0 == "160000" { gl_keys.push(k) })
          sort_strings_lex(gl_keys)
          for rel in gl_keys {
            match base_entries.get(rel) {
              Some((_, boid)) =>
                match
                  exec_cmd(
                    [
                      "git",
                      "--git-dir=\{git_dir}",
                      "update-index",
                      "--add",
                      "--cacheinfo",
                      "160000,\{boid},\{rel}",
                    ],
                    env~,
                  ) {
                  Ok(r) =>
                    if r.exit_code != 0 {
                      err_opt = Some("update-index gitlink failed: \{r.stderr}")
                      break
                    }
                  Err(e) => {
                    err_opt = Some(e)
                    break
                  }
                }
              None => ()
            }
          }
          match err_opt {
            Some(e) => Err(e)
            None => Ok(())
          }
        }
      }
    }
  }

  match setup_res {
    Err(e) => {
      ignore(unlink_path(idx_path))
      return Err(e)
    }
    Ok(_) => ()
  }
  let wt_res = exec_cmd(["git", "--git-dir=\{git_dir}", "write-tree"], env~)
  ignore(unlink_path(idx_path))
  match wt_res {
    Ok(r) =>
      if r.exit_code == 0 {
        Ok(Some(r.stdout.trim().to_owned()))
      } else {
        Err("git write-tree failed: \{r.stderr}")
      }
    Err(e) => Err(e)
  }
}

///|
/// Sandbox execution result carrying verified worker-derived limits (P0-03).
pub struct SandboxRun {
  status : String
  rc : Int
  output : String
  meta : Json
  verified : Bool
  memory_mb : Int
  timeout_s : Int
}

///|
fn systemd_user_bus_available() -> Bool {
  if which_bin("systemd-run") is None {
    return false
  }
  match get_env_opt("DBUS_SESSION_BUS_ADDRESS") {
    Some(v) => if !v.is_empty() { return true }
    None => ()
  }
  match get_env_opt("XDG_RUNTIME_DIR") {
    Some(xdg) => !xdg.is_empty() && path_exists_any(path_join(xdg, "bus"))
    None => false
  }
}

///|
fn fail_sandbox_meta(
  req_mem_mb : Int,
  req_tasks : Int,
  timeout_eff : Int,
  max_out : Int,
  mechanism : String,
  reason : String,
) -> SandboxRun {
  let meta = jobj([
    ("memory_mb", jint(req_mem_mb)),
    ("tasks_max", jint(req_tasks)),
    ("timeout_s", jint(timeout_eff)),
    ("max_output_bytes", jint(max_out)),
    ("output_truncated", jbool(false)),
    ("mechanism", jstr(mechanism)),
    ("verified", jbool(false)),
    ("error", jstr(reason)),
  ])
  {
    status: "tool-error",
    rc: -1,
    output: reason,
    meta,
    verified: false,
    memory_mb: req_mem_mb,
    timeout_s: timeout_eff,
  }
}

///|
/// Execute `moon <moon_args>` inside hermetic `bwrap --unshare-all --unshare-net --clearenv`
/// with MANDATORY process/memory limit enforcement and bounded output capture (P0-03).
pub fn run_moon_in_bwrap_checked(
  work_dir : String,
  moon_args : Array[String],
  repo? : String? = None,
  timeout_s? : Int = 120,
  writable_src? : Bool = false,
  memory_mb? : Int = default_memory_mb,
  tasks_max? : Int = default_tasks_max,
  max_output_bytes? : Int = max_captured_output_bytes,
  chdir_sub? : String? = None,
) -> SandboxRun {
  let timeout_eff = if timeout_s < 1 { 1 } else { timeout_s }
  let req_mem_mb = if memory_mb < 64 { 64 } else { memory_mb }
  let req_tasks = if tasks_max < 16 { 16 } else { tasks_max }
  let max_out = if max_output_bytes < 4096 { 4096 } else { max_output_bytes }

  if get_env_or("AGENTIC_DISABLE_LIMIT_ENFORCEMENT", "") == "1" {
    return fail_sandbox_meta(
      req_mem_mb,
      req_tasks,
      timeout_eff,
      max_out,
      "none",
      "mandatory process/memory limit enforcement disabled (fail-closed per P0-03)",
    )
  }
  let forced_mech = ascii_lower(
    get_env_or("AGENTIC_LIMIT_MECHANISM", "").trim().to_owned(),
  )
  if forced_mech == "none" {
    return fail_sandbox_meta(
      req_mem_mb,
      req_tasks,
      timeout_eff,
      max_out,
      "none",
      "limit enforcement mechanism explicitly unavailable (fail-closed per P0-03)",
    )
  }
  let bwrap_bin = match which_bin("bwrap") {
    Some(b) => b
    None =>
      return fail_sandbox_meta(
        req_mem_mb,
        req_tasks,
        timeout_eff,
        max_out,
        "none",
        "bwrap binary not found on PATH (fail-closed per P0-03)",
      )
  }
  let moon_home = match resolved_moon_home() {
    Some(home) => home
    None => path_join(home_dir(), ".moon")
  }
  if !is_dir_follow(moon_home) {
    return fail_sandbox_meta(
      req_mem_mb,
      req_tasks,
      timeout_eff,
      max_out,
      "none",
      "MoonBit home not found: \{moon_home}",
    )
  }

  let src_abs = realpath_or(work_dir)
  let mooncakes_mount = path_join(work_dir, ".mooncakes")
  let mut mooncakes_real : String? = None
  match repo {
    Some(r) => {
      let rmc = path_join(r, ".mooncakes")
      if path_exists_any(rmc) {
        let resolved = realpath_or(rmc)
        if is_dir_follow(resolved) {
          mooncakes_real = Some(resolved)
        }
      }
    }
    None => ()
  }
  if mooncakes_real is None && path_exists_any(mooncakes_mount) {
    let resolved = realpath_or(mooncakes_mount)
    if is_dir_follow(resolved) {
      mooncakes_real = Some(resolved)
    }
  }
  let repo_is_same_as_work = match repo {
    Some(r) => realpath_or(r) == src_abs
    None => false
  }
  match mooncakes_real {
    Some(_) =>
      if !repo_is_same_as_work {
        if is_symlink(mooncakes_mount) {
          ignore(unlink_path(mooncakes_mount))
          ignore(mkdir_p(mooncakes_mount))
        } else if !path_exists_any(mooncakes_mount) {
          ignore(mkdir_p(mooncakes_mount))
        }
      }
    None => ()
  }

  let etc_dir = match mkdtemp(scratch_tmp_root(), "selune-bwrap-etc-") {
    Ok(d) => d
    Err(e) =>
      return fail_sandbox_meta(
        req_mem_mb,
        req_tasks,
        timeout_eff,
        max_out,
        "none",
        e,
      )
  }
  let uid = get_uid()
  let gid = get_gid()
  ignore(
    write_file_str_atomic(
      path_join(etc_dir, "passwd"),
      "root:x:0:0:root:/root:/bin/sh\nsandbox:x:\{uid}:\{gid}:sandbox:/tmp:/bin/sh\n",
    ),
  )
  ignore(
    write_file_str_atomic(
      path_join(etc_dir, "group"),
      "root:x:0:\nsandbox:x:\{gid}:\n",
    ),
  )

  let bwrap_argv : Array[String] = [
    bwrap_bin,
    "--unshare-all",
    "--unshare-net",
    "--die-with-parent",
    "--new-session",
    "--hostname",
    "selune-sandbox",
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
    "--ro-bind",
    "/etc/ld.so.cache",
    "/etc/ld.so.cache",
    "--ro-bind",
    path_join(etc_dir, "passwd"),
    "/etc/passwd",
    "--ro-bind",
    path_join(etc_dir, "group"),
    "/etc/group",
    "--proc",
    "/proc",
    "--dev",
    "/dev",
    "--size",
    "536870912",
    "--tmpfs",
    "/tmp",
    "--perms",
    "0555",
    "--tmpfs",
    "/home",
    "--perms",
    "0555",
    "--tmpfs",
    "/var",
    "--perms",
    "0555",
    "--tmpfs",
    "/run",
    "--dir",
    "/opt",
    "--dir",
    "/opt/solvers",
    "--dir",
    "/work",
    "--ro-bind",
    realpath_or(moon_home),
    "/opt/moon",
  ]
  // Gap 28: bind host-installed SMT solver binaries read-only into /opt/solvers so
  // `moon prove` can invoke z3/cvc5/alt-ergo inside the hermetic bwrap sandbox
  // without exposing $HOME or any user directory!
  let solver_names = ["z3", "cvc5", "alt-ergo"]
  for sname in solver_names {
    let candidate_local = path_join(path_join(home_dir(), ".local/bin"), sname)
    let solver_src : String? = if is_file_follow(candidate_local) {
      Some(realpath_or(candidate_local))
    } else {
      match which_bin(sname) {
        Some(p) =>
          if !p.has_prefix("/usr/bin/") && !p.has_prefix("/bin/") {
            Some(realpath_or(p))
          } else {
            None
          }
        None => None
      }
    }
    match solver_src {
      Some(sp) =>
        if is_file_follow(sp) {
          bwrap_argv.push("--ro-bind")
          bwrap_argv.push(sp)
          bwrap_argv.push("/opt/solvers/\{sname}")
        }
      None => ()
    }
  }

  if writable_src {
    bwrap_argv.push("--bind")
    bwrap_argv.push(src_abs)
    bwrap_argv.push("/work/src")
  } else if mooncakes_real is None {
    // Ephemeral tmp-overlay over read-only source: host worktree is NEVER mutated,
    // while `moon` can unpack cached offline deps from /opt/moon into ephemeral .mooncakes!
    bwrap_argv.push("--overlay-src")
    bwrap_argv.push(src_abs)
    bwrap_argv.push("--tmp-overlay")
    bwrap_argv.push("/work/src")
  } else {
    bwrap_argv.push("--ro-bind")
    bwrap_argv.push(src_abs)
    bwrap_argv.push("/work/src")
  }
  match mooncakes_real {
    Some(mc_dir) => {
      bwrap_argv.push("--overlay-src")
      bwrap_argv.push(mc_dir)
      bwrap_argv.push("--tmp-overlay")
      bwrap_argv.push("/work/src/.mooncakes")
    }
    None => ()
  }
  bwrap_argv.push("--size")
  bwrap_argv.push("1073741824")
  bwrap_argv.push("--tmpfs")
  bwrap_argv.push("/work/build")
  bwrap_argv.push("--remount-ro")
  bwrap_argv.push("/")
  let chdir_target = match chdir_sub {
    Some(sub) =>
      if sub.is_empty() || sub == "." {
        "/work/src"
      } else {
        "/work/src/" + sub
      }
    None => "/work/src"
  }
  bwrap_argv.push("--chdir")
  bwrap_argv.push(chdir_target)
  let env_tail = [
    "--clearenv",
    "--setenv",
    "PATH",
    "/opt/moon/bin:/opt/solvers:/usr/bin:/bin",
    "--setenv",
    "MOON_HOME",
    "/opt/moon",
    "--setenv",
    "HOME",
    "/tmp",
    "--setenv",
    "TMPDIR",
    "/tmp",
    "--setenv",
    "LC_ALL",
    "C",
    "--setenv",
    "TZ",
    "UTC",
    "--",
    "/opt/moon/bin/moon",
  ]
  for t in env_tail {
    bwrap_argv.push(t)
  }
  for a in moon_args {
    bwrap_argv.push(a)
  }

  let mut mechanism = ""
  let mut enforced_mem_mb = req_mem_mb
  let mut enforced_tasks = req_tasks
  let mut enforced_swap_mb = {
    let q = req_mem_mb / 4
    let m1 = if q < 64 { 64 } else { q }
    if m1 > 512 { 512 } else { m1 }
  }
  let mut rlimit_as : Int64 = 0L
  let mut rlimit_np : Int64 = 0L
  let spawn_argv : Array[String] = []

  if forced_mech != "prlimit" && systemd_user_bus_available() {
    mechanism = "systemd-cgroup-v2"
    let prefix = [
      "systemd-run",
      "--user",
      "--scope",
      "--quiet",
      "-p",
      "MemoryMax=\{enforced_mem_mb}M",
      "-p",
      "MemorySwapMax=\{enforced_swap_mb}M",
      "-p",
      "TasksMax=\{enforced_tasks}",
      "--",
    ]
    for p in prefix {
      spawn_argv.push(p)
    }
    for a in bwrap_argv {
      spawn_argv.push(a)
    }
  } else {
    let (hard_as, hard_np) = match get_hard_rlimits() {
      Ok(pair) => pair
      Err(e) => {
        ignore(rmtree(etc_dir))
        return fail_sandbox_meta(
          req_mem_mb,
          req_tasks,
          timeout_eff,
          max_out,
          "rlimit",
          e,
        )
      }
    }
    let req_bytes = req_mem_mb.to_int64() * 1024L * 1024L
    let eff_bytes = if hard_as < 0L || req_bytes < hard_as {
      req_bytes
    } else {
      hard_as
    }
    let eff_np = if hard_np < 0L || req_tasks.to_int64() < hard_np {
      req_tasks.to_int64()
    } else {
      hard_np
    }
    if eff_bytes < 64L * 1024L * 1024L || eff_np < 16L {
      ignore(rmtree(etc_dir))
      return fail_sandbox_meta(
        req_mem_mb,
        req_tasks,
        timeout_eff,
        max_out,
        "rlimit",
        "kernel hard rlimits insufficient (as=\{eff_bytes}, nproc=\{eff_np})",
      )
    }
    enforced_mem_mb = {
      let m = (eff_bytes / (1024L * 1024L)).to_int()
      if m < 1 { 1 } else { m }
    }
    enforced_tasks = eff_np.to_int()
    enforced_swap_mb = 0
    match which_bin("prlimit") {
      Some(pr_bin) => {
        mechanism = "prlimit-rlimit"
        spawn_argv.push(pr_bin)
        spawn_argv.push("--as=\{eff_bytes}:\{eff_bytes}")
        spawn_argv.push("--nproc=\{enforced_tasks}:\{enforced_tasks}")
        spawn_argv.push("--")
        for a in bwrap_argv {
          spawn_argv.push(a)
        }
      }
      None => {
        mechanism = "posix-setrlimit"
        rlimit_as = eff_bytes
        rlimit_np = enforced_tasks.to_int64()
        for a in bwrap_argv {
          spawn_argv.push(a)
        }
      }
    }
  }

  let exec_res = exec_cmd(
    spawn_argv,
    timeout_ms=timeout_eff.to_int64() * 1000L,
    rlimit_as_bytes=rlimit_as,
    rlimit_nproc=rlimit_np,
    max_output_bytes=max_out,
  )
  ignore(rmtree(etc_dir))

  let er = match exec_res {
    Ok(r) => r
    Err(e) =>
      return fail_sandbox_meta(
        req_mem_mb,
        req_tasks,
        timeout_eff,
        max_out,
        mechanism,
        "sandbox limit setup/spawn failed: \{e}",
      )
  }

  let combined = (er.stdout + "\n" + er.stderr).trim().to_owned()
  let truncated = er.stdout_truncated || er.stderr_truncated
  let mut verified = true
  let mut err_detail : String? = None
  let lower_err = ascii_lower(er.stderr)
  let limit_setup_failed = er.exit_code != 0 &&
    ((mechanism == "systemd-cgroup-v2" &&
    (lower_err.contains("failed to connect to bus") ||
    lower_err.contains("failed to start transient scope"))) ||
    (mechanism == "prlimit-rlimit" &&
    lower_err.contains("prlimit:") &&
    lower_err.contains("failed to set")) ||
    (mechanism == "posix-setrlimit" && er.exit_code == 125))

  if limit_setup_failed {
    verified = false
    err_detail = Some(substr(er.stderr, 0, 400))
  }

  let meta_entries : Array[(String, Json)] = [
    ("memory_mb", jint(enforced_mem_mb)),
    ("memory_swap_mb", jint(enforced_swap_mb)),
    ("tasks_max", jint(enforced_tasks)),
    ("timeout_s", jint(timeout_eff)),
    ("max_output_bytes", jint(max_out)),
    ("output_truncated", jbool(truncated)),
    ("mechanism", jstr(mechanism)),
    ("verified", jbool(verified)),
  ]
  match err_detail {
    Some(ed) => meta_entries.push(("error", jstr(ed)))
    None => ()
  }
  let meta = jobj(meta_entries)

  if er.timed_out {
    return {
      status: "timeout",
      rc: 124,
      output: "sandboxed moon command timed out after \{timeout_eff}s\n\{combined}".trim().to_owned(),
      meta,
      verified,
      memory_mb: enforced_mem_mb,
      timeout_s: timeout_eff,
    }
  }
  if limit_setup_failed {
    return {
      status: "tool-error",
      rc: er.exit_code,
      output: "limit enforcement setup failed (\{mechanism}): \{combined}",
      meta,
      verified: false,
      memory_mb: enforced_mem_mb,
      timeout_s: timeout_eff,
    }
  }
  if er.exit_code == 0 {
    {
      status: "passed",
      rc: 0,
      output: combined,
      meta,
      verified: true,
      memory_mb: enforced_mem_mb,
      timeout_s: timeout_eff,
    }
  } else {
    {
      status: "failed",
      rc: er.exit_code,
      output: combined,
      meta,
      verified: true,
      memory_mb: enforced_mem_mb,
      timeout_s: timeout_eff,
    }
  }
}

///|
/// W3C Traceparent Telemetry & Sec 18 Fleet Economics Metrics
pub fn start_trace_ctx(
  command : String,
  incoming_header : String?,
) -> (@tel.TraceContext, String?) {
  let raw_hdr = match incoming_header {
    Some(h) => if !h.trim().is_empty() { h } else { get_env_or("TRACEPARENT", "") }
    None => get_env_or("TRACEPARENT", "")
  }
  let seed = "\{command}:\{now_ns()}:\{get_pid()}"
  match @tel.parse_traceparent(raw_hdr) {
    Some(parent) => (parent.child(seed), Some(parent.span_id))
    None => (@tel.root_context(seed), None)
  }
}

///|
pub fn emit_span(
  repo : String,
  ctx : @tel.TraceContext,
  parent_span_id : String?,
  name : String,
  start_ms : Int64,
  end_ms : Int64,
  ok : Bool,
  attributes : Map[String, String],
  error_message? : String? = None,
) -> Unit {
  let adir = ensure_agentic_dir(repo)
  let attr_map : Map[String, Json] = Map([])
  attributes.each((k, v) => attr_map[k] = jstr(v))
  let dur = if end_ms > start_ms { end_ms - start_ms } else { 0L }
  let entries : Array[(String, Json)] = [
    ("schema", jstr("moonbit-otel-span/1")),
    ("trace_id", jstr(ctx.trace_id)),
    ("span_id", jstr(ctx.span_id)),
    (
      "parent_span_id",
      match parent_span_id {
        Some(p) => jstr(p)
        None => jnull()
      },
    ),
    ("trace_flags", jstr(ctx.trace_flags)),
    ("name", jstr("agentic." + name)),
    ("kind", jstr("server")),
    ("start_time_ms", jint64(start_ms)),
    ("end_time_ms", jint64(end_ms)),
    ("duration_ms", jint64(dur)),
    ("status", jstr(if ok { "ok" } else { "error" })),
    ("attributes", Json::object(attr_map)),
  ]
  match error_message {
    Some(em) => entries.push(("error_message", jstr(em)))
    None => ()
  }
  let line = canonical_json(jobj(entries)) + "\n"
  ignore(append_file_str(path_join(adir, "telemetry/traces.jsonl"), line))
}

///|
pub fn emit_metric_event(repo : String, entries : Array[(String, Json)]) -> Unit {
  let adir = ensure_agentic_dir(repo)
  let m : Map[String, Json] = Map([])
  for p in entries {
    m[p.0] = p.1
  }
  if m.get("ts_ms") is None {
    m["ts_ms"] = jint64(now_ms())
  }
  let line = canonical_json(Json::object(m)) + "\n"
  ignore(append_file_str(path_join(adir, "telemetry/metrics.jsonl"), line))
}

///|
fn percentile_int(sorted_vals : Array[Int], p : Int) -> Int {
  if sorted_vals.is_empty() {
    return 0
  }
  let raw = (p * sorted_vals.length() + 99) / 100 - 1
  let idx = if raw < 0 {
    0
  } else if raw >= sorted_vals.length() {
    sorted_vals.length() - 1
  } else {
    raw
  }
  sorted_vals[idx]
}

///|
pub fn compute_fleet_metrics(repo : String) -> Json {
  compute_fleet_metrics_mode(repo, false)
}

///|
fn compute_fleet_metrics_mode(repo : String, read_only : Bool) -> Json {
  let adir = if read_only {
    path_join(repo, ".agentic")
  } else {
    ensure_agentic_dir(repo)
  }
  let mfile = path_join(adir, "telemetry/metrics.jsonl")
  let events : Array[Json] = []
  match read_file_str(mfile) {
    Ok(text) =>
      for ln in split_lines(text) {
        let s = ln.trim().to_owned()
        if !s.is_empty() {
          match parse_json_str(s) {
            Ok(j) => events.push(j)
            Err(_) => ()
          }
        }
      }
    Err(_) => ()
  }

  let mut min_ts : Int64 = 0L
  let mut max_ts : Int64 = 0L
  let mut ts_count = 0
  let mut total_sub = 0
  let mut accepted = 0
  let mut aborted = 0
  let mut retried = 0
  let mut reverted = 0
  let mut total_val_ms = 0
  let mut wasted_val_ms = 0
  let mut cache_hits = 0
  let mut cache_misses = 0
  let latencies : Array[Int] = []
  let mut review_mins = 0.0

  for e in events {
    match jget_int64(e, "ts_ms") {
      Some(ts) =>
        if ts > 0L {
          if ts_count == 0 || ts < min_ts {
            min_ts = ts
          }
          if ts_count == 0 || ts > max_ts {
            max_ts = ts
          }
          ts_count = ts_count + 1
        }
      None => ()
    }
    let kind = jget_str_or(e, "event", "")
    if kind == "cache" {
      cache_hits = cache_hits + jget_int(e, "hits").unwrap_or(0)
      cache_misses = cache_misses + jget_int(e, "misses").unwrap_or(0)
    } else if kind == "candidate_outcome" {
      total_sub = total_sub + 1
      let v_ms = jget_int(e, "validation_compute_ms").unwrap_or(0)
      let q_ms = jget_int(e, "queue_latency_ms").unwrap_or(0)
      let r_min = match jget(e, "review_minutes") {
        Some(Number(d, ..)) => d
        _ => 0.0
      }
      total_val_ms = total_val_ms + v_ms
      latencies.push(q_ms)
      review_mins = review_mins + r_min
      let outcome = jget_str_or(e, "outcome", "")
      if outcome == "landed" {
        accepted = accepted + 1
      } else if outcome == "aborted" {
        aborted = aborted + 1
        wasted_val_ms = wasted_val_ms + v_ms
      } else if outcome == "retried" {
        retried = retried + 1
        wasted_val_ms = wasted_val_ms + v_ms
      } else if outcome == "reverted" {
        reverted = reverted + 1
        wasted_val_ms = wasted_val_ms + v_ms
      }
    }
  }
  latencies.sort()
  let window_s = if ts_count >= 2 {
    let diff = (max_ts - min_ts).to_double() / 1000.0
    if diff < 1.0 { 1.0 } else { diff }
  } else {
    3600.0
  }
  let total_cache = cache_hits + cache_misses
  let traces_file = path_join(adir, "telemetry/traces.jsonl")
  let mut trace_count = 0
  match read_file_str(traces_file) {
    Ok(text) =>
      for ln in split_lines(text) {
        if !ln.trim().is_empty() {
          trace_count = trace_count + 1
        }
      }
    Err(_) => ()
  }
  jobj([
    ("schema", jstr("moonbit-fleet-metrics/1")),
    ("window_seconds", round_decimals(window_s, 3)),
    ("total_submissions", jint(total_sub)),
    ("accepted_commits", jint(accepted)),
    ("aborted_candidates", jint(aborted)),
    ("retried_candidates", jint(retried)),
    ("reverted_commits", jint(reverted)),
    (
      "commits_per_hour",
      round_decimals(accepted.to_double() * 3600.0 / window_s, 3),
    ),
    (
      "abort_rate",
      round_decimals(
        if total_sub > 0 { aborted.to_double() / total_sub.to_double() } else { 0.0 },
        4,
      ),
    ),
    (
      "retry_rate",
      round_decimals(
        if total_sub > 0 { retried.to_double() / total_sub.to_double() } else { 0.0 },
        4,
      ),
    ),
    ("total_validation_compute_ms", jint(total_val_ms)),
    ("wasted_validation_compute_ms", jint(wasted_val_ms)),
    (
      "wasted_compute_ratio",
      round_decimals(
        if total_val_ms > 0 {
          wasted_val_ms.to_double() / total_val_ms.to_double()
        } else {
          0.0
        },
        4,
      ),
    ),
    ("queue_latency_p50_ms", jint(percentile_int(latencies, 50))),
    ("queue_latency_p95_ms", jint(percentile_int(latencies, 95))),
    ("cache_hits", jint(cache_hits)),
    ("cache_misses", jint(cache_misses)),
    (
      "evidence_cache_hit_rate",
      round_decimals(
        if total_cache > 0 {
          cache_hits.to_double() / total_cache.to_double()
        } else {
          0.0
        },
        4,
      ),
    ),
    ("total_review_minutes", round_decimals(review_mins, 3)),
    (
      "human_review_minutes_per_accepted",
      round_decimals(
        if accepted > 0 { review_mins / accepted.to_double() } else { 0.0 },
        3,
      ),
    ),
    ("recorded_otel_spans", jint(trace_count)),
  ])
}
