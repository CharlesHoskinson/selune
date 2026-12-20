///|
/// Native CLI subcommands for T08:
/// - `frozen-build` (`Q14-12`, `Q14-13`, `W2-10`): verifies the located `moon`
///   executable SHA-256 against `toolchain.lock`, resolves git tree OID directly
///   from the repo (rejecting spoofed `--tree`), runs real `moon build --frozen
///   --deny-warn` on the shipped target(s), verifies lock state & offline output
///   (zero network fetches), and emits a sealed `FrozenBuildReceipt`.
/// - `verify-frozen-builds` (`Q14-12`..`Q14-15`, `W2-10`): verifies real decoded
///   JSON `FrozenBuildReceipt` files against pinned `moon` SHA-256, toolchain &
///   tree, enforcing distinct canonical `(package_dir, package_name)` bindings.
/// - `check-case-coverage` (`Q14-21`, `Q14-22`): computes per-row-case discharge
///   coverage from a MARS ledger, crediting ONLY explicitly named verified cases.
/// - `check-bool-lowering-containment` (`Q14-28`, `Q14-29`): executes a real live
///   Bool-lowering fixture on the pinned `moon prove` binary and verifies exact
///   verdict `tool-error` (`reason_code=moon-prove-bool-lowering`), never `proved`/`passed`.

///|
fn t08_detect_host_arch() -> String {
  let (rc, out_b, _) = run_capture(["uname", "-m"], ".", [])
  if rc != 0 {
    return "linux_x86_64"
  }
  let m = trim_str(@utf8.decode_lossy(out_b))
  if m == "aarch64" || m == "arm64" {
    "linux_aarch64"
  } else {
    "linux_x86_64"
  }
}

///|
fn t08_canonical_rel_dir_from_git(abs_pkg : String, fallback : String) -> String {
  let (rc, out_b, _) = run_capture(
    ["git", "rev-parse", "--show-toplevel"],
    abs_pkg,
    [],
  )
  if rc != 0 {
    return fallback
  }
  let root = host_realpath(trim_str(@utf8.decode_lossy(out_b)))
  if root == "" {
    return fallback
  }
  let prefix = if root.has_suffix("/") { root } else { root + "/" }
  if abs_pkg == root {
    "."
  } else if abs_pkg.has_prefix(prefix) {
    abs_pkg[prefix.length():].to_owned()
  } else {
    fallback
  }
}

///|
fn t08_observe_network_fetches(
  stdout_txt : String,
  stderr_txt : String,
  lock_before : String,
  lock_after : String,
) -> Int {
  let mut count = if lock_before != lock_after { 1 } else { 0 }
  let combined = (stdout_txt + "\n" + stderr_txt).to_lower()
  for raw_line in combined.split("\n") {
    let ln = trim_str(raw_line.to_owned())
    if ln == "" {
      continue
    }
    if ln.contains("downloading ") ||
       ln.contains("fetching ") ||
       ln.contains("http://") ||
       ln.contains("https://") ||
       ln.contains("mooncakes.io") {
      count = count + 1
    }
  }
  count
}

///|
fn t08_hash_lock_state(pkg_dir : String) -> String {
  let sb = StringBuilder(capacity=256)
  for rel in ["moon.mod", "moon.work", "moon.lock", ".mooncakes/.moon-lock"] {
    let p = resolve_rel_path(pkg_dir, rel)
    let (exists, sha) = hash_file_on_disk(p)
    sb.write_string(rel)
    sb.write_char('=')
    if exists {
      sb.write_string(sha)
    } else {
      sb.write_string("ABSENT")
    }
    sb.write_char('\n')
  }
  pr_sha256_utf8_hex(sb.to_string())
}

///|
/// Q05-01 (SF90-06): Compute canonical `ToolchainDigest` via the single shared
/// `hoskinson/agentic_toolchain` Q05 lock-set resolver with repository-relative
/// lock names (independent of absolute scratch directory prefix).
fn t08_compute_toolchain_digest(
  lock_path : String,
  lane_locks? : Array[String] = [],
  target_lane? : String? = None,
  repo_root? : String = "",
) -> Result[String, String] {
  if !(@fs.is_file(lock_path) catch { _ => false }) {
    return Err(
      "error: cannot compute ToolchainDigest from toolchain lock '" +
      lock_path +
      "'",
    )
  }
  let abs_lock = host_realpath(lock_path)
  let abs_lanes : Array[String] = []
  for lp in lane_locks {
    if !(@fs.is_file(lp) catch { _ => false }) {
      return Err("error: lane lockfile not found '" + lp + "'")
    }
    abs_lanes.push(host_realpath(lp))
  }
  let abs_root = if repo_root != "" { host_realpath(repo_root) } else { "" }
  let res = try
    @tc.load_and_compute_lock_set_digest(
      abs_lock,
      abs_lanes,
      target_lane?,
      repo_root=abs_root,
    )
  catch {
    e =>
      return Err(
        "error: Q05 ToolchainDigest resolution failed for '" +
        lock_path +
        "': " +
        @tc.format_lock_model_error(e),
      )
  }
  Ok(res.toolchain_digest)
}

///|
priv struct T08GitBoundLockSet {
  toolchain_digest : String
  core_lock_toml : String
}

///|
fn t08_try_resolve_git_root(dir : String) -> String? {
  let target = if dir == "" { "." } else { dir }
  let (rc, out_b, _) = run_capture(
    ["git", "-C", target, "rev-parse", "--show-toplevel"],
    "",
    [],
  )
  if rc != 0 {
    return None
  }
  let root = host_realpath(trim_str(@utf8.decode_lossy(out_b)))
  if root == "" {
    None
  } else {
    Some(root)
  }
}

///|
fn t08_read_committed_git_blob(
  repo_root : String,
  rel_path : String,
) -> Result[Bytes, String] {
  let clean = trim_str(rel_path)
  if clean == "" ||
    clean.has_prefix("/") ||
    clean == ".." ||
    clean.has_prefix("../") ||
    clean.contains("/../") ||
    clean.has_suffix("/..") {
    return Err("invalid repository-relative lock path '" + rel_path + "'")
  }
  let (ls_rc, ls_out, _) = run_capture(
    ["git", "-C", repo_root, "ls-tree", "HEAD", "--", clean],
    "",
    [],
  )
  let ls_txt = trim_str(@utf8.decode_lossy(ls_out))
  if ls_rc != 0 ||
    ls_txt.contains("\n") ||
    (!ls_txt.has_prefix("100644 blob ") && !ls_txt.has_prefix("100755 blob ")) {
    return Err(
      "HEAD:" +
      clean +
      " is not a committed regular file blob in '" +
      repo_root +
      "'",
    )
  }
  let (blob_rc, blob_bytes, _) = run_capture(
    ["git", "-C", repo_root, "cat-file", "blob", "HEAD:" + clean],
    "",
    [],
  )
  if blob_rc != 0 || blob_bytes.length() == 0 {
    return Err("cannot read git blob HEAD:" + clean + " in '" + repo_root + "'")
  }
  Ok(blob_bytes)
}

///|
/// SF90-07: Bind `toolchain.lock` (and any `--lane-lock` files) unconditionally
/// to committed blobs in the verified Git tree (`HEAD:toolchain.lock` and
/// `HEAD:<rel>`) before deriving `ToolchainDigest` or `moon_binary_sha256`.
/// Fails closed with `<error_tag>[external-lock-mismatch]` if caller-supplied
/// lock bytes differ from `HEAD`, if `HEAD:toolchain.lock` is missing, or if a
/// lane lock lies outside or differs from `HEAD`.
fn t08_load_git_bound_lock_set(
  repo_root : String,
  caller_lock_path : String,
  lane_locks : Array[String],
  error_tag : String,
  target_lane? : String? = None,
) -> Result[T08GitBoundLockSet, String] {
  let abs_root = host_realpath(repo_root)
  if abs_root == "" {
    return Err(
      error_tag +
      "[external-lock-mismatch]: cannot resolve git repository root '" +
      repo_root +
      "'",
    )
  }
  let committed_core_bytes = match
    t08_read_committed_git_blob(abs_root, "toolchain.lock") {
    Ok(b) => b
    Err(e) =>
      return Err(
        error_tag +
        "[external-lock-mismatch]: verified git tree '" +
        abs_root +
        "' lacks committed HEAD:toolchain.lock: " +
        e,
      )
  }
  let committed_core_sha = @ev.sha256_bytes_hex(committed_core_bytes)
  if caller_lock_path != "" {
    let caller_bytes = @fs.read_file_to_bytes(caller_lock_path) catch {
      _ =>
        return Err(
          error_tag +
          "[external-lock-mismatch]: cannot read --toolchain-lock '" +
          caller_lock_path +
          "'",
        )
    }
    let caller_sha = @ev.sha256_bytes_hex(caller_bytes)
    if caller_bytes != committed_core_bytes || caller_sha != committed_core_sha {
      return Err(
        error_tag +
        "[external-lock-mismatch]: --toolchain-lock '" +
        caller_lock_path +
        "' (sha256=" +
        caller_sha +
        ") does not match committed HEAD:toolchain.lock (sha256=" +
        committed_core_sha +
        ") in verified git tree '" +
        abs_root +
        "'",
      )
    }
  } else {
    let wt_lock_path = abs_root + "/toolchain.lock"
    if (@fs.is_file(wt_lock_path) catch { _ => false }) {
      let wt_bytes = @fs.read_file_to_bytes(wt_lock_path) catch {
        _ =>
          return Err(
            error_tag +
            "[external-lock-mismatch]: cannot read working-tree '" +
            wt_lock_path +
            "'",
          )
      }
      let wt_sha = @ev.sha256_bytes_hex(wt_bytes)
      if wt_bytes != committed_core_bytes || wt_sha != committed_core_sha {
        return Err(
          error_tag +
          "[external-lock-mismatch]: working-tree '" +
          wt_lock_path +
          "' (sha256=" +
          wt_sha +
          ") does not match committed HEAD:toolchain.lock (sha256=" +
          committed_core_sha +
          ") in verified git tree '" +
          abs_root +
          "'",
        )
      }
    }
  }
  let core_lock_toml = @utf8.decode(committed_core_bytes) catch {
    _ =>
      return Err(
        error_tag +
        "[external-lock-mismatch]: committed HEAD:toolchain.lock in '" +
        abs_root +
        "' is not valid UTF-8",
      )
  }
  let core_reg = try @tc.parse_core_lock_toml("toolchain.lock", core_lock_toml) catch {
    e =>
      return Err(
        "error: Q05 ToolchainDigest resolution failed for HEAD:toolchain.lock: " +
        @tc.format_lock_model_error(e),
      )
  }
  let root_prefix = if abs_root.has_suffix("/") {
    abs_root
  } else {
    abs_root + "/"
  }
  let parsed_lanes : Array[@tc.LaneLockFile] = []
  for lp in lane_locks {
    let caller_lane_bytes = @fs.read_file_to_bytes(lp) catch {
      _ =>
        return Err(
          error_tag +
          "[external-lock-mismatch]: cannot read --lane-lock '" +
          lp +
          "'",
        )
    }
    let real_lp = host_realpath(lp)
    if !real_lp.has_prefix(root_prefix) {
      return Err(
        error_tag +
        "[external-lock-mismatch]: --lane-lock '" +
        lp +
        "' resolves outside verified git tree '" +
        abs_root +
        "'",
      )
    }
    let rel_lane = real_lp[root_prefix.length():].to_owned()
    let committed_lane_bytes = match
      t08_read_committed_git_blob(abs_root, rel_lane) {
      Ok(b) => b
      Err(e) =>
        return Err(
          error_tag +
          "[external-lock-mismatch]: --lane-lock '" +
          lp +
          "' is not a committed regular file in HEAD of '" +
          abs_root +
          "': " +
          e,
        )
    }
    let caller_lane_sha = @ev.sha256_bytes_hex(caller_lane_bytes)
    let committed_lane_sha = @ev.sha256_bytes_hex(committed_lane_bytes)
    if caller_lane_bytes != committed_lane_bytes ||
      caller_lane_sha != committed_lane_sha {
      return Err(
        error_tag +
        "[external-lock-mismatch]: --lane-lock '" +
        lp +
        "' (sha256=" +
        caller_lane_sha +
        ") does not match committed HEAD:" +
        rel_lane +
        " (sha256=" +
        committed_lane_sha +
        ") in verified git tree '" +
        abs_root +
        "'",
      )
    }
    let lane_toml = @utf8.decode(committed_lane_bytes) catch {
      _ =>
        return Err(
          error_tag +
          "[external-lock-mismatch]: committed HEAD:" +
          rel_lane +
          " is not valid UTF-8",
        )
    }
    let parsed_lane = try @tc.parse_lane_lock_toml(rel_lane, lane_toml) catch {
      e =>
        return Err(
          "error: Q05 ToolchainDigest resolution failed for HEAD:" +
          rel_lane +
          ": " +
          @tc.format_lock_model_error(e),
        )
    }
    parsed_lanes.push(parsed_lane)
  }
  let res = try
    @tc.resolve_lock_set_digest(core_reg, parsed_lanes, target_lane?)
  catch {
    e =>
      return Err(
        "error: Q05 ToolchainDigest resolution failed for verified git tree '" +
        abs_root +
        "': " +
        @tc.format_lock_model_error(e),
      )
  }
  Ok({ toolchain_digest: res.toolchain_digest, core_lock_toml })
}

///|
fn t08_verify_frozen_builds_fail_output(
  json_mode : Bool,
  freeze_gate : Bool,
  tc_digest : String,
  expected_tree : String,
  reason : String,
) -> (Int32, String) {
  let out = if json_mode {
    let sb = StringBuilder(capacity=256)
    sb.write_string("{\"ok\":false,\"verdict\":\"failed\",\"toolchain_digest\":")
    write_json_str(sb, tc_digest)
    sb.write_string(",\"tree_sha\":")
    write_json_str(sb, expected_tree)
    sb.write_string(
      ",\"receipts_decoded\":0,\"accepted_packages\":[],\"missing_packages\":[]",
    )
    if freeze_gate {
      sb.write_string(
        ",\"silverfire_mt_verdict\":\"failed\",\"silverfire_mt_web_verdict\":\"failed\"",
      )
    }
    sb.write_string(",\"reasons\":")
    write_json_str_array(sb, [reason])
    sb.write_char('}')
    sb.to_string()
  } else {
    let lines : Array[String] = [
      "verify-frozen-builds ok=false verdict=failed receipts=0",
    ]
    if freeze_gate {
      lines.push(
        "  freeze-gate: silverfire_mt=failed silverfire_mt_web=failed",
      )
    }
    lines.push("  FAIL: " + reason)
    join_sep(lines, "\n")
  }
  (1, out)
}

///|
fn t08_find_toolchain_lock(start_dir : String) -> String? {
  let mut cur = host_realpath(start_dir)
  for _ in 0..<12 {
    let cand = (if cur == "/" { "" } else { cur }) + "/toolchain.lock"
    if (@fs.is_file(cand) catch { _ => false }) {
      return Some(cand)
    }
    let parent = path_dirname(cur)
    if parent == cur || parent == "" {
      break
    }
    cur = parent
  }
  None
}

///|
fn t08_read_moon_version(moon_exe : String, cwd : String) -> String {
  let (rc, out_b, _) = run_capture([moon_exe, "version"], cwd, [])
  if rc != 0 {
    return "unknown"
  }
  let txt = trim_str(@utf8.decode_lossy(out_b))
  if txt == "" {
    "unknown"
  } else {
    txt
  }
}

///|
/// Execute a real `moon build --frozen --deny-warn` of a shipped MoonBit package
/// using a `toolchain.lock`-pinned `moon` executable and emit a sealed
/// `silverfire-evidence/2` `FrozenBuildReceipt` (`Q14-12`, `Q14-13`, `W2-10`).
fn exec_frozen_build(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 frozen-build --package <pkg_dir> [--toolchain-lock <path>] [--lane-lock <path>]... [--moon <exe>] [--target <native|wasm|wasm-gc|js|llvm>] [--build-path <rel>]... [--tree <oid>] [--target-dir <dir>] [--output <receipt.json>] [--format json|text]"
  let mut pkg_dir = ""
  let mut toolchain_lock = ""
  let lane_locks : Array[String] = []
  let mut moon_override = ""
  let mut target_backend = ""
  let build_paths : Array[String] = []
  let mut tree_sha = ""
  let mut target_dir = ""
  let mut output_path = ""
  let mut json_mode = true
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if (a == "--package" || a == "-p") && i + 1 < args.length() {
      pkg_dir = args[i + 1]
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if a == "--moon" && i + 1 < args.length() {
      moon_override = args[i + 1]
      i = i + 2
    } else if a == "--target" && i + 1 < args.length() {
      target_backend = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--build-path" && i + 1 < args.length() {
      build_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_sha = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--target-dir" && i + 1 < args.length() {
      target_dir = args[i + 1]
      i = i + 2
    } else if (a == "--output" || a == "-o") && i + 1 < args.length() {
      output_path = args[i + 1]
      i = i + 2
    } else if a == "--json" {
      json_mode = true
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      if args[i + 1] == "json" {
        json_mode = true
      } else if args[i + 1] == "text" {
        json_mode = false
      } else {
        return (2, "error: unsupported --format '" + args[i + 1] + "'")
      }
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (0, usage)
    } else {
      return (2, "error: unknown flag '" + a + "' for frozen-build")
    }
  }
  if pkg_dir == "" {
    return (2, usage)
  }
  let abs_pkg = host_realpath(pkg_dir)
  let mod_txt = @fs.read_file_to_string(abs_pkg + "/moon.mod") catch {
    _ => return (2, "error: cannot read moon.mod in '" + pkg_dir + "'")
  }
  let summary = @checker.parse_moon_mod_manifest(pkg_dir, mod_txt)
  let pkg_name = if summary.name != "" { summary.name } else { pkg_dir }
  let canonical_dir = t08_canonical_rel_dir_from_git(abs_pkg, pkg_dir)

  let pkg_git_root = match t08_try_resolve_git_root(abs_pkg) {
    Some(r) => r
    None =>
      return (
        2,
        "error: --package '" + pkg_dir + "' is not inside a git repository",
      )
  }
  let bound_lock = match
    t08_load_git_bound_lock_set(pkg_git_root, toolchain_lock, lane_locks, "T08") {
    Ok(b) => b
    Err(e) => return (1, e)
  }
  let lock_toml = bound_lock.core_lock_toml
  let tc_digest = bound_lock.toolchain_digest
  // W2-10: Verify located moon binary SHA-256 against toolchain.lock BEFORE executing!
  let host_arch = t08_detect_host_arch()
  let pinned_moon_sha = match
    @checker.parse_pinned_moon_binary_sha256(lock_toml, arch=host_arch) {
    Ok(h) => h
    Err(e) => return (1, e)
  }
  let moon_exe = if moon_override != "" {
    moon_override
  } else {
    find_moon_exe()
  }
  if moon_exe == "" {
    return (2, "error: moon executable not found on PATH")
  }
  let resolved_moon_exe = host_realpath(moon_exe)
  let (moon_hash_ok, actual_moon_sha) = hash_file_on_disk(resolved_moon_exe)
  if !moon_hash_ok || actual_moon_sha != pinned_moon_sha {
    return (
      1,
      "W2-10: moon binary SHA-256 mismatch for '" +
      resolved_moon_exe +
      "' (actual='" +
      actual_moon_sha +
      "', pinned='" +
      pinned_moon_sha +
      "'); refusing to execute unpinned moon binary",
    )
  }
  // W2-10: Always resolve git tree OID directly from repo and reject spoofed --tree!
  let actual_tree = match rm_resolve_git_tree_oid(abs_pkg) {
    Ok(t) => t
    Err(e) => return (2, "error: cannot resolve git tree OID: " + e)
  }
  if tree_sha != "" && tree_sha != actual_tree {
    return (
      1,
      "W2-10: explicit --tree '" +
      tree_sha +
      "' does not match actual repository git tree OID '" +
      actual_tree +
      "'",
    )
  }
  let moon_ver = t08_read_moon_version(resolved_moon_exe, abs_pkg)
  let pinned_ver = @checker.parse_pinned_moon_version(lock_toml)
  if pinned_ver != "" &&
     moon_ver != "moon " + pinned_ver &&
     moon_ver != pinned_ver {
    return (
      1,
      "W2-10: moon version mismatch (actual='" +
      moon_ver +
      "', pinned='" +
      pinned_ver +
      "')",
    )
  }
  let lock_before = t08_hash_lock_state(abs_pkg)

  let own_tmp = target_dir == ""
  let eff_target_dir = if own_tmp {
    match host_mkdtemp("mars-frozen-build-") {
      Some(d) => d
      None => return (2, "error: cannot create temp target directory")
    }
  } else {
    target_dir
  }
  // Determine real shipped build target(s) & package paths (NEVER `moon check`!)
  // W2-10: By default build ALL authoritative expected targets for shipped packages.
  // If --build-path or --target narrows the build, execute and record ONLY what was
  // actually built so the release/freeze gate rejects incomplete receipts fail-closed!
  let invocations : Array[(String, Array[String])] = []
  if !build_paths.is_empty() {
    let eff_target = if target_backend != "" {
      target_backend
    } else if pkg_name == @checker.CANONICAL_SILVERFIRE_MT_WEB_MOD {
      "wasm-gc"
    } else {
      "native"
    }
    invocations.push((eff_target, build_paths))
  } else if pkg_name == @checker.CANONICAL_SILVERFIRE_MT_MOD {
    let eff_target = if target_backend != "" { target_backend } else { "native" }
    invocations.push(
      (
        eff_target,
        @checker.expected_frozen_build_targets(pkg_name, canonical_dir),
      ),
    )
  } else if pkg_name == @checker.CANONICAL_SILVERFIRE_MT_WEB_MOD {
    if target_backend == "js" {
      invocations.push(("js", [".", "js_export"]))
    } else if target_backend == "wasm-gc" {
      invocations.push(("wasm-gc", [".", "wasm_export"]))
    } else if target_backend != "" {
      invocations.push((target_backend, ["."]))
    } else {
      invocations.push(("wasm-gc", [".", "wasm_export"]))
      invocations.push(("js", [".", "js_export"]))
    }
  } else if pkg_name == "hoskinson/silverfire_cat" {
    let eff_target = if target_backend != "" { target_backend } else { "js" }
    invocations.push(
      (
        eff_target,
        @checker.expected_frozen_build_targets(pkg_name, canonical_dir),
      ),
    )
  } else {
    let eff_target = if target_backend != "" { target_backend } else { "native" }
    invocations.push(
      (
        eff_target,
        @checker.expected_frozen_build_targets(pkg_name, canonical_dir),
      ),
    )
  }
  let all_argvs : Array[Array[String]] = []
  let actually_built : Array[String] = []
  let mut agg_rc = 0
  let combined_out = StringBuilder()
  let combined_err = StringBuilder()
  for inv in invocations {
    let (tgt, paths) = inv
    let argv : Array[String] = [
      resolved_moon_exe,
      "build",
      "--frozen",
      "--deny-warn",
      "--target",
      tgt,
      "--target-dir",
      eff_target_dir,
    ]
    for bp in paths {
      argv.push(bp)
    }
    all_argvs.push(argv)
    let (rc_one, out_b, err_b) = run_capture(argv, abs_pkg, [])
    combined_out.write_string(@utf8.decode_lossy(out_b))
    combined_err.write_string(err_b)
    if rc_one == 0 {
      for bp in paths {
        if !actually_built.contains(bp) {
          actually_built.push(bp)
        }
      }
    } else if agg_rc == 0 {
      agg_rc = rc_one
    }
  }
  if own_tmp {
    host_rm_rf(eff_target_dir)
  }
  let lock_after = t08_hash_lock_state(abs_pkg)
  let observed_fetches = t08_observe_network_fetches(
    combined_out.to_string(),
    combined_err.to_string(),
    lock_before,
    lock_after,
  )
  let verdict : @checker.EvidenceVerdict = if agg_rc == 0 &&
    lock_before == lock_after &&
    observed_fetches == 0 {
    @checker.Passed
  } else {
    @checker.Failed
  }
  let primary_argv = if all_argvs.length() > 0 { all_argvs[0] } else { [] }
  let extra_argvs : Array[Array[String]] = []
  for idx = 1; idx < all_argvs.length(); idx = idx + 1 {
    extra_argvs.push(all_argvs[idx])
  }
  let rec = @checker.make_frozen_build_receipt(
    pkg_name,
    canonical_dir,
    actual_tree,
    tc_digest,
    moon_ver,
    primary_argv,
    lock_before,
    lock_after,
    observed_fetches,
    agg_rc,
    verdict,
    moon_binary_sha256=actual_moon_sha,
    built_targets=actually_built,
    extra_command_argvs=extra_argvs,
  )
  let rec_json = @checker.encode_frozen_build_receipt_json(rec)
  if output_path != "" {
    @fs.write_string_to_file(output_path, rec_json + "\n") catch {
      _ => return (2, "error: cannot write receipt to '" + output_path + "'")
    }
  }
  let out = if json_mode {
    rec_json
  } else {
    "frozen-build package=" +
    rec.package_name +
    " dir=" +
    rec.package_dir +
    " verdict=" +
    rec.verdict.to_wire_string() +
    " exit_code=" +
    rec.exit_code.to_string() +
    " moon_sha256=" +
    rec.moon_binary_sha256 +
    " toolchain_digest=" +
    rec.toolchain_digest +
    " tree=" +
    rec.tree_sha +
    " receipt_sha256=" +
    rec.receipt_sha256
  }
  (if verdict == @checker.Passed { 0 } else { 1 }, out)
}

///|
/// Release & freeze-gate verifier for `--frozen` build Receipts (`Q14-12`..`Q14-15`, `W2-10`).
fn exec_verify_frozen_builds(args : Array[String]) -> (Int32, String) {
  let mut toolchain_lock = ""
  let lane_locks : Array[String] = []
  let mut expected_tc_digest = ""
  let mut expected_moon_sha = ""
  let mut expected_tree = ""
  let mut repo_root = "."
  let receipt_paths : Array[String] = []
  let required_pkgs : Array[String] = []
  let mut freeze_gate = false
  let mut json_mode = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root = args[i + 1]
      i = i + 2
    } else if a == "--toolchain-digest" && i + 1 < args.length() {
      expected_tc_digest = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--moon-sha256" && i + 1 < args.length() {
      expected_moon_sha = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      expected_tree = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--receipt" && i + 1 < args.length() {
      receipt_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--require-package" && i + 1 < args.length() {
      required_pkgs.push(args[i + 1])
      i = i + 2
    } else if a == "--freeze-gate" {
      freeze_gate = true
      i = i + 1
    } else if a == "--json" {
      json_mode = true
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      if args[i + 1] == "json" {
        json_mode = true
      } else if args[i + 1] == "text" {
        json_mode = false
      } else {
        return (2, "error: unsupported --format '" + args[i + 1] + "'")
      }
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (
        0, "Usage: mars1 verify-frozen-builds [--repo-root <dir>] [--toolchain-lock <path>] [--lane-lock <path>]... [--toolchain-digest <digest> --moon-sha256 <64-hex>] --tree <oid> --receipt <file.json>... [--require-package <name>]... [--freeze-gate] [--format json|text]",
      )
    } else {
      return (2, "error: unknown flag '" + a + "' for verify-frozen-builds")
    }
  }
  if expected_tree == "" {
    return (2, "error: verify-frozen-builds requires --tree <git-tree-oid>")
  }
  let (resolved_root, live_tree, _) = match
    q07_cli_resolve_and_verify_git(repo_root, expected_tree, None, false) {
    Ok(v) => v
    Err(e) =>
      return t08_verify_frozen_builds_fail_output(
        json_mode,
        freeze_gate,
        "",
        expected_tree,
        "T08[git-binding-failed]: " + e,
      )
  }
  let bound_lock = match
    t08_load_git_bound_lock_set(
      resolved_root, toolchain_lock, lane_locks, "T08",
    ) {
    Ok(b) => b
    Err(e) =>
      return t08_verify_frozen_builds_fail_output(
        json_mode, freeze_gate, "", live_tree, e,
      )
  }
  let tc_digest = bound_lock.toolchain_digest
  if expected_tc_digest != "" && expected_tc_digest != tc_digest {
    return t08_verify_frozen_builds_fail_output(
      json_mode,
      freeze_gate,
      tc_digest,
      live_tree,
      "T08[external-lock-mismatch]: --toolchain-digest '" +
      expected_tc_digest +
      "' does not match committed HEAD:toolchain.lock digest '" +
      tc_digest +
      "' in verified git tree '" +
      resolved_root +
      "'",
    )
  }
  let pinned_moon_sha = match
    @checker.parse_pinned_moon_binary_sha256(
      bound_lock.core_lock_toml,
      arch=t08_detect_host_arch(),
    ) {
    Ok(h) => h
    Err(e) =>
      return t08_verify_frozen_builds_fail_output(
        json_mode, freeze_gate, tc_digest, live_tree, e,
      )
  }
  if expected_moon_sha != "" && expected_moon_sha != pinned_moon_sha {
    return t08_verify_frozen_builds_fail_output(
      json_mode,
      freeze_gate,
      tc_digest,
      live_tree,
      "T08[external-lock-mismatch]: --moon-sha256 '" +
      expected_moon_sha +
      "' does not match committed HEAD:toolchain.lock pin '" +
      pinned_moon_sha +
      "' in verified git tree '" +
      resolved_root +
      "'",
    )
  }
  let receipts : Array[@checker.FrozenBuildReceipt] = []
  let decode_errors : Array[String] = []
  for rp in receipt_paths {
    let txt = @fs.read_file_to_string(rp) catch {
      _ => {
        decode_errors.push("cannot read receipt file '" + rp + "'")
        continue
      }
    }
    match @checker.decode_frozen_build_receipt_json(txt) {
      Ok(r) => receipts.push(r)
      Err(e) => decode_errors.push(rp + ": " + e)
    }
  }

  let eff_required = required_pkgs.copy()
  if eff_required.is_empty() && !freeze_gate {
    for r in receipts {
      eff_required.push(r.package_name)
    }
  }
  let reasons : Array[String] = []
  for de in decode_errors {
    reasons.push(de)
  }
  let mut release_ok = true
  let mut accepted_pkgs : Array[String] = []
  let mut missing_pkgs : Array[String] = []
  if !eff_required.is_empty() {
    let rel_res = @checker.evaluate_release_frozen_builds(
      eff_required,
      receipts,
      tc_digest,
      expected_tree,
      expected_moon_binary_sha256=pinned_moon_sha,
    )
    release_ok = rel_res.ok
    accepted_pkgs = rel_res.accepted_packages
    missing_pkgs = rel_res.missing_packages
    for rsn in rel_res.reasons {
      reasons.push(rsn)
    }
  } else if !freeze_gate {
    release_ok = false
    reasons.push("Q14-12: no shipped packages or receipts provided")
  }

  let mut freeze_ok = true
  let mut mt_verdict = "passed"
  let mut mt_web_verdict = "passed"
  if freeze_gate {
    let fg = @checker.evaluate_freeze_gate_mt_prereqs(
      receipts,
      tc_digest,
      expected_tree,
      expected_moon_binary_sha256=pinned_moon_sha,
    )
    freeze_ok = fg.ok
    mt_verdict = fg.silverfire_mt_verdict.to_wire_string()
    mt_web_verdict = fg.silverfire_mt_web_verdict.to_wire_string()
    for rsn in fg.reasons {
      reasons.push(rsn)
    }
  }

  let all_ok = decode_errors.is_empty() && release_ok && freeze_ok
  let verdict_str = if all_ok { "passed" } else { "failed" }
  let out = if json_mode {
    let sb = StringBuilder(capacity=512)
    sb.write_string("{\"ok\":")
    sb.write_string(if all_ok { "true" } else { "false" })
    sb.write_string(",\"verdict\":")
    write_json_str(sb, verdict_str)
    sb.write_string(",\"toolchain_digest\":")
    write_json_str(sb, tc_digest)
    sb.write_string(",\"tree_sha\":")
    write_json_str(sb, expected_tree)
    sb.write_string(",\"receipts_decoded\":")
    sb.write_string(receipts.length().to_string())
    sb.write_string(",\"accepted_packages\":")
    write_json_str_array(sb, accepted_pkgs)
    sb.write_string(",\"missing_packages\":")
    write_json_str_array(sb, missing_pkgs)
    if freeze_gate {
      sb.write_string(",\"silverfire_mt_verdict\":")
      write_json_str(sb, mt_verdict)
      sb.write_string(",\"silverfire_mt_web_verdict\":")
      write_json_str(sb, mt_web_verdict)
    }
    sb.write_string(",\"reasons\":")
    write_json_str_array(sb, reasons)
    sb.write_char('}')
    sb.to_string()
  } else {
    let lines : Array[String] = []
    lines.push(
      "verify-frozen-builds ok=" +
      all_ok.to_string() +
      " verdict=" +
      verdict_str +
      " receipts=" +
      receipts.length().to_string(),
    )
    if freeze_gate {
      lines.push(
        "  freeze-gate: silverfire_mt=" +
        mt_verdict +
        " silverfire_mt_web=" +
        mt_web_verdict,
      )
    }
    for rsn in reasons {
      lines.push("  FAIL: " + rsn)
    }
    join_sep(lines, "\n")
  }
  (if all_ok { 0 } else { 1 }, out)
}

///|
fn t08_store_disk_file_in_read_store(
  rs : @ev.ReadStore,
  raw_arg : String,
  abs_path : String,
  mars_dir : String,
  repo_root : String,
  aliases? : Map[String, (String, String)]? = None,
) -> Result[String, String] {
  let bytes = @fs.read_file_to_bytes(abs_path) catch {
    _ => return Err("W2-11: cannot read trusted input file '" + raw_arg + "'")
  }
  let digest = @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
  let register_alias = fn(k : String) {
    match aliases {
      Some(m) => m[k] = (abs_path, digest)
      None => ()
    }
  }
  ignore(rs.store_bytes(path=abs_path, bytes))
  register_alias(abs_path)
  if raw_arg != "" && raw_arg != abs_path {
    ignore(rs.store_bytes(path=raw_arg, bytes))
    register_alias(raw_arg)
  }
  let dir_pref = if mars_dir.has_suffix("/") { mars_dir } else { mars_dir + "/" }
  if abs_path.has_prefix(dir_pref) {
    let rel_dir = abs_path[dir_pref.length():].to_owned()
    if rel_dir != "" {
      ignore(rs.store_bytes(path=rel_dir, bytes))
      register_alias(rel_dir)
    }
  }
  if repo_root != "" {
    let repo_pref = if repo_root.has_suffix("/") {
      repo_root
    } else {
      repo_root + "/"
    }
    if abs_path.has_prefix(repo_pref) {
      let rel_repo = abs_path[repo_pref.length():].to_owned()
      if rel_repo != "" {
        ignore(rs.store_bytes(path=rel_repo, bytes))
        register_alias(rel_repo)
      }
    }
  }
  Ok(digest)
}

///|
fn t08_load_ev_trust_catalog_json(
  path : String,
) -> Result[(@ev.TrustCatalog, Map[String, Array[String]]), String] {
  let raw = @fs.read_file_to_string(path) catch {
    _ => return Err("W2-11: cannot read --trust-catalog '" + path + "'")
  }
  let file_sha = match sha256_file_hex(path) {
    Ok(h) => h
    Err(e) => return Err("W2-11: cannot hash --trust-catalog '" + path + "': " + e)
  }
  let parsed = @json.parse(raw, reject_duplicate_keys=true) catch {
    _ => return Err("W2-11: invalid JSON in --trust-catalog '" + path + "'")
  }
  guard parsed is Object(m) else {
    return Err("W2-11: --trust-catalog root must be a JSON object")
  }
  let catalog_name = match m.get("catalog_name") {
    Some(String(s)) if trim_str(s) != "" => trim_str(s)
    _ => return Err("W2-11: --trust-catalog missing non-empty 'catalog_name'")
  }
  let catalog_sha256 = match m.get("catalog_sha256") {
    Some(String(s)) if trim_str(s).length() == 64 => trim_str(s)
    None => file_sha
    _ => return Err("W2-11: --trust-catalog invalid 'catalog_sha256'")
  }
  let tc = @ev.TrustCatalog::new(catalog_name~, catalog_sha256~)
  let allowed_by_goal : Map[String, Array[String]] = Map([])
  match m.get("entries") {
    Some(Array(arr)) =>
      for item in arr {
        guard item is Object(em) else {
          return Err("W2-11: --trust-catalog entry must be an object")
        }
        let goal = match em.get("goal") {
          Some(String(s)) if trim_str(s) != "" => trim_str(s)
          _ => return Err("W2-11: --trust-catalog entry missing 'goal'")
        }
        let allowed_axioms : Array[String] = []
        match em.get("allowed_axioms") {
          Some(Array(ax_arr)) =>
            for ax in ax_arr {
              match ax {
                String(s) => allowed_axioms.push(s)
                _ =>
                  return Err("W2-11: --trust-catalog allowed_axioms must be strings")
              }
            }
          None => ()
          _ => return Err("W2-11: --trust-catalog allowed_axioms must be an array")
        }
        let allowed_assumptions : Array[String] = []
        match em.get("allowed_assumptions") {
          Some(Array(as_arr)) =>
            for a in as_arr {
              match a {
                String(s) => allowed_assumptions.push(s)
                _ =>
                  return Err(
                    "W2-11: --trust-catalog allowed_assumptions must be strings",
                  )
              }
            }
          None => ()
          _ =>
            return Err(
              "W2-11: --trust-catalog allowed_assumptions must be an array",
            )
        }
        tc.add_entry(goal~, allowed_axioms~, allowed_assumptions~)
        allowed_by_goal[goal] = allowed_axioms
      }
    None => ()
    _ => return Err("W2-11: --trust-catalog 'entries' must be an array")
  }
  Ok((tc, allowed_by_goal))
}

///|
fn t08_cli_is_lower_hex_64(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_dig = cu >= 0x30 && cu <= 0x39
    let is_af = cu >= 0x61 && cu <= 0x66
    if !is_dig && !is_af {
      return false
    }
  }
  true
}

///|
fn t08_cli_find_elan_bin() -> String {
  let w = host_which("elan")
  if w != "" {
    return w
  }
  match @env.get_env_vars().get("HOME") {
    Some(home) => {
      let cand = home + "/.elan/bin/elan"
      if (@fs.is_file(cand) catch { _ => false }) {
        return cand
      }
    }
    None => ()
  }
  ""
}

///|
fn t08_cli_build_lean_argv(
  lean_bin_override : String,
  lean_args : Array[String],
) -> Result[Array[String], String] {
  let argv : Array[String] = []
  if lean_bin_override != "" {
    if lean_bin_override == "elan" || lean_bin_override.has_suffix("/elan") {
      argv.push(lean_bin_override)
      argv.push("run")
      argv.push("leanprover/lean4:v4.36.0")
      argv.push("lean")
    } else {
      argv.push(lean_bin_override)
    }
  } else {
    let elan = t08_cli_find_elan_bin()
    if elan == "" {
      return Err(
        "W2-11[missing-independent-prover-run]: elan binary not found on host; pass --lean-bin <path>",
      )
    }
    argv.push(elan)
    argv.push("run")
    argv.push("leanprover/lean4:v4.36.0")
    argv.push("lean")
  }
  for a in lean_args {
    argv.push(a)
  }
  Ok(argv)
}

///|
fn t08_cli_lean_module_stem(abs_path : String) -> String {
  let mut last_sep = -1
  for i = 0; i < abs_path.length(); i = i + 1 {
    let cu = abs_path.code_unit_at(i).to_int()
    if cu == 0x2F || cu == 0x5C {
      last_sep = i
    }
  }
  let base = if last_sep >= 0 && last_sep + 1 < abs_path.length() {
    abs_path[last_sep + 1:].to_owned()
  } else {
    abs_path
  }
  if base.to_lower().has_suffix(".lean") && base.length() > 5 {
    base[:base.length() - 5].to_owned()
  } else {
    ""
  }
}

///|
fn t08_cli_is_valid_lean_module_ident(name : String) -> Bool {
  if name == "" {
    return false
  }
  for i = 0; i < name.length(); i = i + 1 {
    let cu = name.code_unit_at(i).to_int()
    let is_alpha = (cu >= 0x41 && cu <= 0x5A) || (cu >= 0x61 && cu <= 0x7A)
    let is_dig = cu >= 0x30 && cu <= 0x39
    if i == 0 {
      if !is_alpha && cu != 0x5F {
        return false
      }
    } else if !is_alpha && !is_dig && cu != 0x5F {
      return false
    }
  }
  true
}

///|
fn t08_cli_is_safe_lean_target(target : String) -> Bool {
  if target == "" || target.has_prefix("-") {
    return false
  }
  for i = 0; i < target.length(); i = i + 1 {
    let cu = target.code_unit_at(i).to_int()
    if cu <= 0x20 || cu == 0x7C || cu == 0x7F {
      return false
    }
  }
  true
}

///|
fn t08_cli_lean_case_audit_driver_src() -> String {
  let src =
    #|import Lean
    #|
    #|open Lean
    #|
    #|def isSafeToken (s : String) : Bool :=
    #|  !s.isEmpty && s.all (fun ch => ch != '\n' && ch != '\r' && ch != '|' && ch.toNat >= 32)
    #|
    #|def stripMData : Expr → Expr
    #|  | .mdata _ b => stripMData b
    #|  | e => e
    #|
    #|def isValidMarsCaseDef (env : Environment) (cName : Name) : Bool :=
    #|  match env.find? cName with
    #|  | some (.defnInfo di) =>
    #|    match stripMData di.type, stripMData di.value with
    #|    | .forallE _ (.const `String []) (.forallE _ (.const `String []) (.forallE _ (.sort .zero) (.sort .zero) _) _) _,
    #|      .lam _ (.const `String []) (.lam _ (.const `String []) (.lam _ (.sort .zero) (.bvar 0) _) _) _ =>
    #|      true
    #|    | _, _ => false
    #|  | _ => false
    #|
    #|partial def collectPositiveMarsCases (env : Environment) (e : Expr) : List (String × String) :=
    #|  match e with
    #|  | .mdata _ body => collectPositiveMarsCases env body
    #|  | .forallE _ _ body _ => collectPositiveMarsCases env body
    #|  | .letE _ _ _ body _ => collectPositiveMarsCases env body
    #|  | _ =>
    #|    let fn := e.getAppFn
    #|    let args := e.getAppArgs
    #|    match fn with
    #|    | .const `And _ =>
    #|      if args.size == 2 then
    #|        collectPositiveMarsCases env args[0]! ++ collectPositiveMarsCases env args[1]!
    #|      else []
    #|    | .const cName _ =>
    #|      match cName with
    #|      | .str _ "MarsCase" =>
    #|        if args.size == 3 && isValidMarsCaseDef env cName then
    #|          match stripMData args[0]!, stripMData args[1]! with
    #|          | .lit (.strVal rowId), .lit (.strVal caseName) =>
    #|            (rowId, caseName) :: collectPositiveMarsCases env args[2]!
    #|          | _, _ => []
    #|        else []
    #|      | _ => []
    #|    | _ => []
    #|
    #|def parseQualifiedName (s : String) : Name :=
    #|  (s.splitOn ".").foldl (fun acc seg => if seg.isEmpty then acc else Name.str acc seg) Name.anonymous
    #|
    #|def main (args : List String) : IO Unit := do
    #|  let modStr :: targets := args
    #|    | throw (IO.userError "usage: MarsCaseAuditDriver <module> <target>...")
    #|  let modName := parseQualifiedName modStr
    #|  initSearchPath (← findSysroot)
    #|  let env ← importModules #[{ module := modName }] {} (loadExts := false) (level := .private)
    #|  let modIdx := env.getModuleIdx? modName
    #|  let ctx : Core.Context := { fileName := "<mars-case-audit>", fileMap := default }
    #|  for targetStr in targets do
    #|    if !isSafeToken targetStr then
    #|      IO.println "MARS_TARGET_INVALID"
    #|    else
    #|      let targetName := parseQualifiedName targetStr
    #|      let originOk := (env.getModuleIdxFor? targetName) == modIdx && modIdx.isSome
    #|      match env.find? targetName with
    #|      | some (.thmInfo ti) =>
    #|        if !originOk then
    #|          IO.println s!"MARS_TARGET_WRONG_MODULE={targetStr}"
    #|        else
    #|          IO.println s!"MARS_TARGET_OK={targetStr}"
    #|          try
    #|            let (axioms, _) ← Core.CoreM.toIO (Lean.collectAxioms targetName) ctx { env }
    #|            for ax in axioms do
    #|              IO.println s!"MARS_AXIOM={targetStr}|{ax}"
    #|          catch _ =>
    #|            IO.println s!"MARS_AXIOM_ERROR={targetStr}"
    #|          let cases := collectPositiveMarsCases env ti.type
    #|          for (r, c) in cases do
    #|            if isSafeToken r && isSafeToken c then
    #|              IO.println s!"MARS_VERIFIED_CASE={targetStr}|{r}|{c}"
    #|      | some _ =>
    #|        IO.println s!"MARS_TARGET_NOT_THM={targetStr}"
    #|      | none =>
    #|        IO.println s!"MARS_TARGET_MISSING={targetStr}"
    #|
  src
}

///|
priv struct T08LiveLeanTargetAudit {
  mut target_ok : Bool
  mut prover_exit_code : Int
  axioms : Array[String]
  mut axiom_error : Bool
  verified_row_cases : Array[(String, String)]
}

///|
fn t08_cli_run_live_lean_case_audit(
  abs_proof_src : String,
  targets : Array[String],
  lean_bin_override : String,
) -> Map[String, T08LiveLeanTargetAudit] {
  let results : Map[String, T08LiveLeanTargetAudit] = Map([])
  let safe_targets : Array[String] = []
  for t in targets {
    if !results.contains(t) {
      results[t] = {
        target_ok: false,
        prover_exit_code: 1,
        axioms: [],
        axiom_error: false,
        verified_row_cases: [],
      }
      if t08_cli_is_safe_lean_target(t) {
        safe_targets.push(t)
      }
    }
  }
  if safe_targets.is_empty() {
    return results
  }
  let mod_stem = t08_cli_lean_module_stem(abs_proof_src)
  if !t08_cli_is_valid_lean_module_ident(mod_stem) {
    return results
  }
  let audit_dir = match host_mkdtemp("mars-t08-lean-audit-") {
    Some(d) => d
    None => return results
  }
  let olean_path = audit_dir + "/" + mod_stem + ".olean"
  let src_root_dir = path_dirname(abs_proof_src)
  let comp_argv = match
    t08_cli_build_lean_argv(lean_bin_override, [
      "-R", src_root_dir, "-o", olean_path, abs_proof_src,
    ]) {
    Ok(a) => a
    Err(_) => {
      host_rm_rf(audit_dir)
      return results
    }
  }
  let (comp_rc, _, _) = run_capture(
    comp_argv,
    audit_dir,
    [("LEAN_PATH", audit_dir)],
  )
  if comp_rc != 0 {
    for t in safe_targets {
      match results.get(t) {
        Some(entry) => entry.prover_exit_code = comp_rc.to_int()
        None => ()
      }
    }
    host_rm_rf(audit_dir)
    return results
  }
  let driver_path = audit_dir + "/MarsCaseAuditDriver.lean"
  let write_ok = try {
    @fs.write_string_to_file(driver_path, t08_cli_lean_case_audit_driver_src())
    true
  } catch {
    _ => false
  }
  if !write_ok {
    host_rm_rf(audit_dir)
    return results
  }
  let run_args : Array[String] = ["--run", driver_path, mod_stem]
  for t in safe_targets {
    run_args.push(t)
  }
  let audit_argv = match t08_cli_build_lean_argv(lean_bin_override, run_args) {
    Ok(a) => a
    Err(_) => {
      host_rm_rf(audit_dir)
      return results
    }
  }
  let (audit_rc, audit_out_b, _) = run_capture(
    audit_argv,
    audit_dir,
    [("LEAN_PATH", audit_dir)],
  )
  host_rm_rf(audit_dir)
  if audit_rc != 0 {
    for t in safe_targets {
      match results.get(t) {
        Some(entry) => entry.prover_exit_code = audit_rc.to_int()
        None => ()
      }
    }
    return results
  }
  let stdout_txt = @utf8.decode_lossy(audit_out_b)
  for raw_line in stdout_txt.split("\n") {
    let line = trim_str(raw_line.to_owned())
    if line.has_prefix("MARS_TARGET_OK=") {
      let t = line[15:].to_owned()
      match results.get(t) {
        Some(entry) => {
          entry.target_ok = true
          entry.prover_exit_code = 0
        }
        None => ()
      }
    } else if line.has_prefix("MARS_AXIOM_ERROR=") {
      let t = line[17:].to_owned()
      match results.get(t) {
        Some(entry) => entry.axiom_error = true
        None => ()
      }
    } else if line.has_prefix("MARS_AXIOM=") {
      let payload = line[11:].to_owned()
      let mut sep = -1
      for i = 0; i < payload.length(); i = i + 1 {
        if payload.code_unit_at(i).to_int() == 0x7C {
          sep = i
          break
        }
      }
      if sep > 0 && sep + 1 < payload.length() {
        let t = payload[:sep].to_owned()
        let ax = payload[sep + 1:].to_owned()
        match results.get(t) {
          Some(entry) =>
            if !entry.axioms.contains(ax) {
              entry.axioms.push(ax)
            }
          None => ()
        }
      }
    } else if line.has_prefix("MARS_VERIFIED_CASE=") {
      let payload = line[19:].to_owned()
      let mut sep1 = -1
      let mut sep2 = -1
      for i = 0; i < payload.length(); i = i + 1 {
        if payload.code_unit_at(i).to_int() == 0x7C {
          if sep1 < 0 {
            sep1 = i
          } else {
            sep2 = i
            break
          }
        }
      }
      if sep1 > 0 && sep2 > sep1 + 1 && sep2 + 1 < payload.length() {
        let t = payload[:sep1].to_owned()
        let r = payload[sep1 + 1:sep2].to_owned()
        let c = payload[sep2 + 1:].to_owned()
        match results.get(t) {
          Some(entry) => entry.verified_row_cases.push((r, c))
          None => ()
        }
      }
    }
  }
  results
}

///|
fn t08_cli_is_live_axioms_clean(
  row_id : String,
  proof_target : String,
  audit : T08LiveLeanTargetAudit,
  allowed_axioms_by_goal : Map[String, Array[String]],
) -> Bool {
  if !audit.target_ok || audit.prover_exit_code != 0 || audit.axiom_error {
    return false
  }
  for ax in audit.axioms {
    if ax == "sorryAx" ||
      ax == "Lean.ofReduceBool" ||
      ax == "Lean.trustCompiler" {
      return false
    }
    let allowed = match allowed_axioms_by_goal.get(proof_target) {
      Some(arr) => arr
      None =>
        match allowed_axioms_by_goal.get(row_id) {
          Some(arr) => arr
          None => []
        }
    }
    if !allowed.contains(ax) {
      return false
    }
  }
  true
}

///|
fn t08_cli_extract_receipt_proof_source_hint(receipt_json : String) -> String {
  match @ev.parse_receipt_v2_json(receipt_json) {
    Ok(rec) => {
      for slot in rec.extensions() {
        if slot.key == "x-case-proof-source" {
          match slot.value {
            @ev.ExtString(s) => return trim_str(s)
            _ => ()
          }
        }
      }
      ""
    }
    Err(_) => ""
  }
}

///|
fn t08_cli_pick_out_of_band_envelope(
  idx : Int,
  ev : @checker.VerifiedCaseProofEvidence,
  trusted_envelopes : Array[String],
) -> String {
  if idx >= 0 &&
    idx < trusted_envelopes.length() &&
    trusted_envelopes[idx] == ev.proof_run_envelope_sha256 {
    return trusted_envelopes[idx]
  }
  for h in trusted_envelopes {
    if h == ev.proof_run_envelope_sha256 {
      return h
    }
  }
  trusted_envelopes[idx % trusted_envelopes.length()]
}

///|
/// Per-row-case discharge coverage CLI command (`Q14-21`, `Q14-22`, `W2-11`).
/// Strictly rejects plain-text `--verified-proof` name assertions on the
/// production coverage gate; requires sealed `--evidence <file.json>` verified
/// directly through independent `libs/evidence` `GateVerifier::ingest_receipt_bytes`
/// (`IssuerRegistry`, `TrustCatalog`, outer envelope SHA-256, `ReadStore`,
/// `AttachmentStore`), bound to real `toolchain.lock` SHA-256, live git
/// `HEAD^{tree}`, exact ledger & proof-source bytes on disk, and non-epoch prover provenance.
fn exec_check_case_coverage(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 check-case-coverage <file.mars> [--tree <git-tree-oid>] [--toolchain-lock <toolchain.lock>] [--issuer <backend-lane-id>]... [--trust-catalog <catalog.json>] [--proof-source <path>]... [--attachment <path>]... [--expected-envelope <64-hex>]... [--trusted-receipt <receipt_v2.json>]... [--lean-bin <path>] [--evidence <verified_case_evidence.json>]... [--format json|text]"
  let mut mars_file = ""
  let mut tree_override = ""
  let mut toolchain_lock_path = ""
  let lane_locks : Array[String] = []
  let mut trust_catalog_path = ""
  let mut lean_bin_override = ""
  let trusted_issuers : Array[String] = []
  let proof_sources : Array[String] = []
  let attachment_paths : Array[String] = []
  let trusted_envelopes : Array[String] = []
  let evidence_paths : Array[String] = []
  let mut json_mode = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--verified-proof" {
      return (
        2,
        "W2-11: plain-text --verified-proof proof name assertion is forbidden on the production coverage gate; supply sealed --evidence <file.json> with out-of-band --expected-envelope / --trusted-receipt verified by independent libs/evidence GateVerifier and live Lean 4.36.0 audit",
      )
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock_path = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if a == "--issuer" && i + 1 < args.length() {
      let id = trim_str(args[i + 1])
      if id == "" {
        return (2, "W2-11: --issuer must be non-empty")
      }
      trusted_issuers.push(id)
      i = i + 2
    } else if a == "--trust-catalog" && i + 1 < args.length() {
      trust_catalog_path = args[i + 1]
      i = i + 2
    } else if a == "--proof-source" && i + 1 < args.length() {
      proof_sources.push(args[i + 1])
      i = i + 2
    } else if a == "--attachment" && i + 1 < args.length() {
      attachment_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--expected-envelope" && i + 1 < args.length() {
      let env_hex = trim_str(args[i + 1])
      if !t08_cli_is_lower_hex_64(env_hex) {
        return (
          2,
          "W2-11[missing-expected-envelope]: --expected-envelope must be a 64-char lowercase hex SHA-256 digest (got '" +
          env_hex +
          "')",
        )
      }
      trusted_envelopes.push(env_hex)
      i = i + 2
    } else if a == "--trusted-receipt" && i + 1 < args.length() {
      let tr_path = host_realpath(args[i + 1])
      match sha256_file_hex(tr_path) {
        Ok(h) => trusted_envelopes.push(h)
        Err(e) =>
          return (
            2,
            "W2-11[missing-expected-envelope]: cannot hash --trusted-receipt '" +
            args[i + 1] +
            "': " +
            e,
          )
      }
      i = i + 2
    } else if a == "--lean-bin" && i + 1 < args.length() {
      lean_bin_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--evidence" && i + 1 < args.length() {
      evidence_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--json" {
      json_mode = true
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      if args[i + 1] == "json" {
        json_mode = true
      } else if args[i + 1] == "text" {
        json_mode = false
      } else {
        return (2, "error: unsupported --format '" + args[i + 1] + "'")
      }
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (0, usage)
    } else if a.has_prefix("-") {
      return (2, "error: unknown flag '" + a + "' for check-case-coverage")
    } else if mars_file == "" {
      mars_file = a
      i = i + 1
    } else {
      return (2, "error: unexpected positional argument '" + a + "'")
    }
  }
  if mars_file == "" {
    return (2, usage)
  }
  // W2-11: Resolve actual current git tree OID, git repo root, real toolchain.lock digest,
  // and actual on-disk ledger + proof source bytes!
  let abs_mars = host_realpath(mars_file)
  let mars_dir = path_dirname(abs_mars)
  let (git_root_rc, git_root_out, _) = run_capture(
    ["git", "-C", mars_dir, "rev-parse", "--show-toplevel"],
    "",
    [],
  )
  let git_repo_root = if git_root_rc == 0 {
    host_realpath(trim_str(@utf8.decode_lossy(git_root_out)))
  } else {
    ""
  }
  let resolved_tree = match rm_resolve_git_tree_oid(mars_dir) {
    Ok(live_tree) => {
      if tree_override != "" && tree_override != live_tree {
        return (
          2,
          "W2-11[tree-oid-mismatch]: --tree '" +
          tree_override +
          "' contradicts live git HEAD^{tree} '" +
          live_tree +
          "'",
        )
      }
      live_tree
    }
    Err(e) =>
      return (
        2,
        "W2-11: cannot resolve live current git HEAD^{tree} for '" +
        mars_file +
        "': " +
        e,
      )
  }
  let resolved_lock_path = if toolchain_lock_path != "" {
    host_realpath(toolchain_lock_path)
  } else {
    match t08_find_toolchain_lock(mars_dir) {
      Some(p) => p
      None =>
        return (
          2,
          "W2-11[toolchain-digest-mismatch]: cannot locate toolchain.lock from '" +
          mars_file +
          "'; pass --toolchain-lock <path>",
        )
    }
  }
  let expected_toolchain_digest = match
    t08_compute_toolchain_digest(resolved_lock_path, lane_locks~) {
    Ok(tc) => tc
    Err(e) => return (2, "W2-11[toolchain-digest-mismatch]: " + e)
  }
  let actual_source_digest = match sha256_file_hex(abs_mars) {
    Ok(h) => h
    Err(e) =>
      return (
        2,
        "W2-11: cannot hash ledger source file '" + mars_file + "': " + e,
      )
  }
  let issuers = @ev.IssuerRegistry::new()
  for id in trusted_issuers {
    issuers.register_backend_lane(id)
  }
  let (trust_catalog, allowed_axioms_by_goal) = if trust_catalog_path != "" {
    match t08_load_ev_trust_catalog_json(trust_catalog_path) {
      Ok(pair) => pair
      Err(e) => return (2, e)
    }
  } else {
    (
      @ev.TrustCatalog::new(
        catalog_name="silverfire-strict-zero-axiom",
        catalog_sha256=pr_sha256_utf8_hex("silverfire-strict-zero-axiom"),
      ),
      Map([]),
    )
  }
  let gate_verifier = @ev.GateVerifier::new(issuers~, trust_catalog~)
  let read_store = @ev.ReadStore::new()
  let proof_source_aliases : Map[String, (String, String)] = Map([])
  match
    t08_store_disk_file_in_read_store(
      read_store, mars_file, abs_mars, mars_dir, git_repo_root,
    ) {
    Ok(_) => ()
    Err(e) => return (2, e)
  }
  for ps in proof_sources {
    let abs_ps = host_realpath(ps)
    if !(@fs.is_file(abs_ps) catch { _ => false }) {
      return (
        2,
        "W2-11[read-store-mismatch]: --proof-source '" +
        ps +
        "' does not exist on disk",
      )
    }
    match
      t08_store_disk_file_in_read_store(
        read_store,
        ps,
        abs_ps,
        mars_dir,
        git_repo_root,
        aliases=Some(proof_source_aliases),
      ) {
      Ok(_) => ()
      Err(e) => return (2, e)
    }
  }
  let attachment_store = @ev.AttachmentStore::new()
  for ap in attachment_paths {
    let abs_ap = host_realpath(ap)
    let raw_att = @fs.read_file_to_bytes(abs_ap) catch {
      _ => return (2, "W2-11: cannot read --attachment '" + ap + "'")
    }
    ignore(
      attachment_store.store_bytes(
        name=ap,
        media_type="application/octet-stream",
        raw_att,
      ),
    )
  }
  let verified_evidence : Array[@checker.VerifiedCaseProofEvidence] = []
  for ep in evidence_paths {
    let raw = @fs.read_file_to_string(ep) catch {
      _ =>
        return (
          2, "W2-11: cannot read verified case evidence file '" + ep + "'",
        )
    }
    match @checker.decode_verified_case_evidence_json(raw) {
      Ok(ev) => verified_evidence.push(ev)
      Err(e) => return (1, ep + ": " + e)
    }
  }
  let doc = match parse_mars_file_res(mars_file) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  // Load any declared `lean-import` files from the MARS document into ReadStore from disk.
  for d in doc.directives {
    if d.kind == "lean-import" && d.target_path != "" {
      let p = resolve_rel_path(mars_dir, d.target_path)
      let abs_p = host_realpath(p)
      if (@fs.is_file(abs_p) catch { _ => false }) {
        ignore(
          t08_store_disk_file_in_read_store(
            read_store,
            d.target_path,
            abs_p,
            mars_dir,
            git_repo_root,
            aliases=Some(proof_source_aliases),
          ),
        )
      }
    }
  }
  let (ctx, _) = build_check_context_full(mars_file, doc, false, None)
  let res = @checker.check_document(doc, ctx)
  // W2-11 fu2: Out-of-band expected envelope digest (--expected-envelope or --trusted-receipt)
  // is MANDATORY whenever --evidence records are supplied. NEVER read expected_envelope_sha256
  // from the submitted ev.json!
  let rep = if !verified_evidence.is_empty() && trusted_envelopes.is_empty() {
    let base_rep = @checker.extract_document_case_coverage(
      res,
      verified_evidence=[],
      expected_tree_sha=resolved_tree,
      expected_source_digest=actual_source_digest,
      expected_toolchain_digest~,
      gate_verifier=Some(gate_verifier),
      read_store=Some(read_store),
      attachment_store=Some(attachment_store),
      independent_prover_runs=[],
    )
    let rej : Array[String] = [
      "W2-11[missing-expected-envelope]: out-of-band --expected-envelope <64-hex> or --trusted-receipt <path> is required when verifying --evidence records",
    ]
    for r in base_rep.rejected_claims {
      rej.push(r)
    }
    { ..base_rep, ok: false, verdict: @checker.Failed, rejected_claims: rej }
  } else {
    // Independently execute Lean 4.36.0 on trusted on-disk .lean proof source files
    // referenced by the submitted evidences, extracting ConstantInfo.thmInfo,
    // Lean.collectAxioms against TrustCatalog, and exact MarsCase kernel Expr bindings!
    let ev_src_hints : Array[String] = []
    let lean_targets_by_file : Map[String, Array[String]] = Map([])
    let lean_files_order : Array[String] = []
    for ev in verified_evidence {
      let src_hint = t08_cli_extract_receipt_proof_source_hint(
        ev.proof_run_receipt_json,
      )
      ev_src_hints.push(src_hint)
      match proof_source_aliases.get(src_hint) {
        Some((abs_ps, _)) =>
          if abs_ps.to_lower().has_suffix(".lean") {
            match lean_targets_by_file.get(abs_ps) {
              Some(arr) =>
                if !arr.contains(ev.proof_target) {
                  arr.push(ev.proof_target)
                }
              None => {
                lean_targets_by_file[abs_ps] = [ev.proof_target]
                lean_files_order.push(abs_ps)
              }
            }
          }
        None => ()
      }
    }
    let lean_audits_by_file : Map[String, Map[String, T08LiveLeanTargetAudit]] = Map(
      [],
    )
    for abs_ps in lean_files_order {
      match lean_targets_by_file.get(abs_ps) {
        Some(tlist) =>
          lean_audits_by_file[abs_ps] = t08_cli_run_live_lean_case_audit(
            abs_ps, tlist, lean_bin_override,
          )
        None => ()
      }
    }
    let independent_prover_runs : Array[@checker.IndependentCaseProverRun] = []
    for idx = 0; idx < verified_evidence.length(); idx = idx + 1 {
      let ev = verified_evidence[idx]
      let expected_env = t08_cli_pick_out_of_band_envelope(
        idx, ev, trusted_envelopes,
      )
      let src_hint = ev_src_hints[idx]
      match proof_source_aliases.get(src_hint) {
        Some((abs_ps, disk_sha)) =>
          match lean_audits_by_file.get(abs_ps) {
            Some(file_audits) =>
              match file_audits.get(ev.proof_target) {
                Some(audit) => {
                  let verified_cases : Array[String] = []
                  for pair in audit.verified_row_cases {
                    if pair.0 == ev.row_id && !verified_cases.contains(pair.1) {
                      verified_cases.push(pair.1)
                    }
                  }
                  let axioms_clean = t08_cli_is_live_axioms_clean(
                    ev.row_id,
                    ev.proof_target,
                    audit,
                    allowed_axioms_by_goal,
                  )
                  let prover_exit_code = if audit.target_ok &&
                    audit.prover_exit_code == 0 {
                    0
                  } else if audit.prover_exit_code != 0 {
                    audit.prover_exit_code
                  } else {
                    1
                  }
                  independent_prover_runs.push({
                    expected_envelope_sha256: expected_env,
                    row_id: ev.row_id,
                    proof_target: ev.proof_target,
                    proof_source_path: src_hint,
                    proof_source_sha256: disk_sha,
                    verified_cases,
                    prover_exit_code,
                    axioms_clean,
                  })
                }
                None =>
                  independent_prover_runs.push({
                    expected_envelope_sha256: expected_env,
                    row_id: ev.row_id,
                    proof_target: ev.proof_target,
                    proof_source_path: src_hint,
                    proof_source_sha256: disk_sha,
                    verified_cases: [],
                    prover_exit_code: 1,
                    axioms_clean: false,
                  })
              }
            None =>
              independent_prover_runs.push({
                expected_envelope_sha256: expected_env,
                row_id: ev.row_id,
                proof_target: ev.proof_target,
                proof_source_path: src_hint,
                proof_source_sha256: disk_sha,
                verified_cases: [],
                prover_exit_code: 1,
                axioms_clean: false,
              })
          }
        None =>
          independent_prover_runs.push({
            expected_envelope_sha256: expected_env,
            row_id: ev.row_id,
            proof_target: ev.proof_target,
            proof_source_path: "",
            proof_source_sha256: "",
            verified_cases: [],
            prover_exit_code: 1,
            axioms_clean: false,
          })
      }
    }
    @checker.extract_document_case_coverage(
      res,
      verified_evidence~,
      expected_tree_sha=resolved_tree,
      expected_source_digest=actual_source_digest,
      expected_toolchain_digest~,
      gate_verifier=Some(gate_verifier),
      read_store=Some(read_store),
      attachment_store=Some(attachment_store),
      independent_prover_runs~,
    )
  }
  let out = if json_mode {
    @checker.encode_case_coverage_report_json(rep)
  } else {
    let lines : Array[String] = []
    lines.push(
      "case-coverage ok=" +
      rep.ok.to_string() +
      " verdict=" +
      rep.verdict.to_wire_string() +
      " rows=" +
      rep.complete_rows.to_string() +
      "/" +
      rep.total_rows.to_string() +
      " cases=" +
      rep.covered_cases.to_string() +
      "/" +
      rep.total_cases.to_string(),
    )
    for uc in rep.uncovered_cases {
      lines.push("  uncovered: " + uc.0 + "::" + uc.1)
    }
    for rc in rep.rejected_claims {
      lines.push("  rejected: " + rc)
    }
    join_sep(lines, "\n")
  }
  (if rep.ok { 0 } else { 1 }, out)
}

///|
/// Executable live containment fixture for the pinned `moon prove` Bool-lowering
/// defect (`Q14-28`, `Q14-29`).
fn exec_check_bool_lowering_containment(args : Array[String]) -> (Int32, String) {
  let mut prelude_arg = "default"
  let mut json_mode = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--prelude" && i + 1 < args.length() {
      prelude_arg = args[i + 1]
      i = i + 2
    } else if a == "--json" {
      json_mode = true
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      if args[i + 1] == "json" {
        json_mode = true
      } else if args[i + 1] == "text" {
        json_mode = false
      } else {
        return (2, "error: unsupported --format '" + args[i + 1] + "'")
      }
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (
        0, "Usage: mars1 check-bool-lowering-containment [--prelude default|machine-int] [--format json|text]",
      )
    } else {
      return (
        2, "error: unknown flag '" + a + "' for check-bool-lowering-containment",
      )
    }
  }
  if prelude_arg != "default" && prelude_arg != "machine-int" {
    return (
      2, "error: --prelude must be 'default' or 'machine-int' (got '" +
      prelude_arg +
      "')",
    )
  }
  let tmp = match host_mkdtemp("mars-bool-containment-") {
    Some(d) => d
    None => return (2, "error: cannot create temp containment directory")
  }
  let pkg_dir = tmp + "/pkg"
  let _ = host_mkdir_p(pkg_dir)
  @fs.write_string_to_file(
    pkg_dir + "/moon.mod",
    "name = \"silverfire/bool_lowering_fixture\"\nversion = \"0.1.0\"\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      return (2, "error: failed to write containment fixture moon.mod")
    }
  }
  @fs.write_string_to_file(
    pkg_dir + "/moon.pkg",
    "options(\n  proof_enabled: true,\n)\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      return (2, "error: failed to write containment fixture moon.pkg")
    }
  }
  @fs.write_string_to_file(
    pkg_dir + "/fixture.mbt",
    "///|\npub fn eq_bool(a : Bool, b : Bool) -> Bool where {\n  proof_ensure: res => res == (a == b),\n} {\n  a == b\n}\n",
  ) catch {
    _ => {
      host_rm_rf(tmp)
      return (2, "error: failed to write containment fixture source")
    }
  }

  let live_res = produce_live_proof_receipt(
    pkg_dir,
    prelude_arg,
    Some(tmp + "/build"),
    [],
  )
  let (raw_diag, live_verdict_str, reason_code, goal_executed) = match live_res {
    Ok(live_out) => {
      let dummy_pol : @receipts.ProofGatePolicy = {
        required_prelude: live_out.receipt.prelude,
        expected_prelude_digest: live_out.receipt.prelude_digest,
        known_unbounded_prelude_digest: "",
        expected_package_config_digest: live_out.receipt.package_config_digest,
        expected_candidate_digest: live_out.receipt.candidate_digest,
        expected_whyml_digest: live_out.receipt.whyml_digest,
        expected_target: @receipts.Native,
        expected_toolchain_version: live_out.receipt.toolchain_version,
        expected_core_library_version: live_out.receipt.core_library_version,
        expected_why3_driver_version: live_out.receipt.why3_driver_version,
        expected_solver_version: live_out.receipt.solver_version,
        required_symbols: ["eq_bool"],
        expected_goal_ids: ["eq_bool'vc"],
        expected_contract_digests: [],
        required_dependencies: [],
        required_imported_contracts: [],
        allow_assumptions: false,
        require_transitive_closure: false,
      }
      let rv = convert_moon_prove_runner_outcome(live_out, dummy_pol, "eq_bool")
      let hmsg = live_out.failure_task_pretty_by_goal
        .get("__harness_error__")
        .unwrap_or("")
      (
        live_out.raw_log + "\n" + hmsg,
        rv.live_status,
        rv.reason_code,
        !rv.outcomes.is_empty(),
      )
    }
    Err(e) => (e, "tool-error", "", false)
  }
  host_rm_rf(tmp)

  let reported_verdict = @checker.parse_evidence_verdict(live_verdict_str)
    .unwrap_or(@checker.Unknown)
  let eval_res = @checker.evaluate_bool_lowering_containment_fixture(
    raw_diag, goal_executed, reported_verdict, reason_code,
  )
  let out = if json_mode {
    let sb = StringBuilder(capacity=384)
    sb.write_string("{\"ok\":")
    sb.write_string(if eval_res.ok { "true" } else { "false" })
    sb.write_string(",\"prelude\":")
    write_json_str(sb, prelude_arg)
    sb.write_string(",\"fixture_verdict\":")
    write_json_str(sb, eval_res.verdict.to_wire_string())
    sb.write_string(",\"runner_verdict\":")
    write_json_str(sb, eval_res.reported_verdict.to_wire_string())
    sb.write_string(",\"defect_detected\":")
    sb.write_string(if eval_res.defect_detected { "true" } else { "false" })
    sb.write_string(",\"goal_executed\":")
    sb.write_string(if eval_res.goal_executed { "true" } else { "false" })
    sb.write_string(",\"reason_code\":")
    write_json_str(sb, eval_res.reason_code)
    sb.write_string(",\"message\":")
    write_json_str(sb, eval_res.message)
    sb.write_char('}')
    sb.to_string()
  } else {
    "bool-lowering-containment ok=" +
    eval_res.ok.to_string() +
    " prelude=" +
    prelude_arg +
    " runner_verdict=" +
    eval_res.reported_verdict.to_wire_string() +
    " reason_code=" +
    eval_res.reason_code +
    " — " +
    eval_res.message
  }
  (if eval_res.ok { 0 } else { 1 }, out)
}
