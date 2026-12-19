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
fn t08_compute_toolchain_digest(lock_path : String) -> Result[String, String] {
  let (ok, sha) = hash_file_on_disk(lock_path)
  if !ok || sha.length() != 64 {
    return Err(
      "error: cannot compute ToolchainDigest from toolchain lock '" +
      lock_path +
      "'",
    )
  }
  Ok("tc:sha256:" + sha)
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
  let usage = "Usage: mars1 frozen-build --package <pkg_dir> [--toolchain-lock <path>] [--moon <exe>] [--target <native|wasm|wasm-gc|js|llvm>] [--build-path <rel>]... [--tree <oid>] [--target-dir <dir>] [--output <receipt.json>] [--format json|text]"
  let mut pkg_dir = ""
  let mut toolchain_lock = ""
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

  let lock_path = if toolchain_lock != "" {
    toolchain_lock
  } else {
    match t08_find_toolchain_lock(abs_pkg) {
      Some(p) => p
      None =>
        return (
          2, "error: toolchain.lock not found; pass --toolchain-lock <path>",
        )
    }
  }
  let lock_toml = @fs.read_file_to_string(lock_path) catch {
    _ => return (2, "error: cannot read toolchain.lock '" + lock_path + "'")
  }
  let tc_digest = match t08_compute_toolchain_digest(lock_path) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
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
  let mut expected_tc_digest = ""
  let mut expected_moon_sha = ""
  let mut expected_tree = ""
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
        0, "Usage: mars1 verify-frozen-builds (--toolchain-lock <path> | --toolchain-digest <digest> --moon-sha256 <64-hex>) --tree <oid> --receipt <file.json>... [--require-package <name>]... [--freeze-gate] [--format json|text]",
      )
    } else {
      return (2, "error: unknown flag '" + a + "' for verify-frozen-builds")
    }
  }
  let mut pinned_moon_sha = expected_moon_sha
  let tc_digest = if expected_tc_digest != "" {
    expected_tc_digest
  } else if toolchain_lock != "" {
    let lock_toml = @fs.read_file_to_string(toolchain_lock) catch {
      _ =>
        return (
          2, "error: cannot read toolchain.lock '" + toolchain_lock + "'",
        )
    }
    if pinned_moon_sha == "" {
      match
        @checker.parse_pinned_moon_binary_sha256(
          lock_toml,
          arch=t08_detect_host_arch(),
        ) {
        Ok(h) => pinned_moon_sha = h
        Err(e) => return (1, e)
      }
    }
    match t08_compute_toolchain_digest(toolchain_lock) {
      Ok(d) => d
      Err(e) => return (2, e)
    }
  } else {
    return (
      2, "error: verify-frozen-builds requires --toolchain-lock or --toolchain-digest",
    )
  }
  if expected_tree == "" {
    return (2, "error: verify-frozen-builds requires --tree <git-tree-oid>")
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
) -> Result[Unit, String] {
  let bytes = @fs.read_file_to_bytes(abs_path) catch {
    _ => return Err("W2-11: cannot read trusted input file '" + raw_arg + "'")
  }
  ignore(rs.store_bytes(path=abs_path, bytes))
  if raw_arg != "" && raw_arg != abs_path {
    ignore(rs.store_bytes(path=raw_arg, bytes))
  }
  let dir_pref = if mars_dir.has_suffix("/") { mars_dir } else { mars_dir + "/" }
  if abs_path.has_prefix(dir_pref) {
    let rel_dir = abs_path[dir_pref.length():].to_owned()
    if rel_dir != "" {
      ignore(rs.store_bytes(path=rel_dir, bytes))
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
      }
    }
  }
  Ok(())
}

///|
fn t08_load_ev_trust_catalog_json(
  path : String,
) -> Result[@ev.TrustCatalog, String] {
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
      }
    None => ()
    _ => return Err("W2-11: --trust-catalog 'entries' must be an array")
  }
  Ok(tc)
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
  let usage = "Usage: mars1 check-case-coverage <file.mars> [--tree <git-tree-oid>] [--toolchain-lock <toolchain.lock>] [--issuer <backend-lane-id>]... [--trust-catalog <catalog.json>] [--proof-source <path>]... [--attachment <path>]... [--evidence <verified_case_evidence.json>]... [--format json|text]"
  let mut mars_file = ""
  let mut tree_override = ""
  let mut toolchain_lock_path = ""
  let mut trust_catalog_path = ""
  let trusted_issuers : Array[String] = []
  let proof_sources : Array[String] = []
  let attachment_paths : Array[String] = []
  let evidence_paths : Array[String] = []
  let mut json_mode = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--verified-proof" {
      return (
        2,
        "W2-11: plain-text --verified-proof proof name assertion is forbidden on the production coverage gate; supply sealed --evidence <file.json> verified by independent libs/evidence GateVerifier (IssuerRegistry, TrustCatalog, toolchain.lock, ReadStore, and live prover provenance)",
      )
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock_path = args[i + 1]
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
    t08_compute_toolchain_digest(resolved_lock_path) {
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
  let trust_catalog = if trust_catalog_path != "" {
    match t08_load_ev_trust_catalog_json(trust_catalog_path) {
      Ok(tc) => tc
      Err(e) => return (2, e)
    }
  } else {
    @ev.TrustCatalog::new(
      catalog_name="silverfire-strict-zero-axiom",
      catalog_sha256=pr_sha256_utf8_hex("silverfire-strict-zero-axiom"),
    )
  }
  let gate_verifier = @ev.GateVerifier::new(issuers~, trust_catalog~)
  let read_store = @ev.ReadStore::new()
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
        read_store, ps, abs_ps, mars_dir, git_repo_root,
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
            read_store, d.target_path, abs_p, mars_dir, git_repo_root,
          ),
        )
      }
    }
  }
  let (ctx, _) = build_check_context_full(mars_file, doc, false, None)
  let res = @checker.check_document(doc, ctx)
  let rep = @checker.extract_document_case_coverage(
    res,
    verified_evidence~,
    expected_tree_sha=resolved_tree,
    expected_source_digest=actual_source_digest,
    expected_toolchain_digest~,
    gate_verifier=Some(gate_verifier),
    read_store=Some(read_store),
    attachment_store=Some(attachment_store),
  )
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
