///|
/// Native CLI subcommands for T08:
/// - `frozen-build` (`Q14-12`, `Q14-13`): runs real `moon check --frozen --deny-warn`
///   on a package, computes pinned `ToolchainDigest`, git tree OID, lock hashes
///   before/after, and emits a sealed `silverfire-evidence/2` `FrozenBuildReceipt`.
/// - `verify-frozen-builds` (`Q14-12`..`Q14-15`): verifies real decoded JSON
///   `FrozenBuildReceipt` files against pinned toolchain & tree, enforcing both
///   release package completeness (`Q14-12`/`Q14-13`) and `--freeze-gate`
///   multicore prerequisites (`silverfire_mt` & `silverfire_mt_web`, `Q14-14`/`Q14-15`).
/// - `check-case-coverage` (`Q14-21`, `Q14-22`): computes per-row-case discharge
///   coverage from a MARS ledger, crediting ONLY explicitly named verified cases.
/// - `check-bool-lowering-containment` (`Q14-28`, `Q14-29`): executes a real live
///   Bool-lowering fixture on the pinned `moon prove` binary and verifies exact
///   verdict `tool-error` (`reason_code=moon-prove-bool-lowering`), never `proved`/`passed`.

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
/// Execute a real `--frozen --deny-warn` build of a shipped MoonBit package and
/// emit a sealed `silverfire-evidence/2` `FrozenBuildReceipt` (`Q14-12`, `Q14-13`).
fn exec_frozen_build(args : Array[String]) -> (Int32, String) {
  let mut pkg_dir = ""
  let mut toolchain_lock = ""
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
      return (
        0, "Usage: mars1 frozen-build --package <pkg_dir> [--toolchain-lock <path>] [--tree <oid>] [--target-dir <dir>] [--output <receipt.json>] [--format json|text]",
      )
    } else {
      return (2, "error: unknown flag '" + a + "' for frozen-build")
    }
  }
  if pkg_dir == "" {
    return (
      2, "Usage: mars1 frozen-build --package <pkg_dir> [--toolchain-lock <path>] [--tree <oid>] [--target-dir <dir>] [--output <receipt.json>] [--format json|text]",
    )
  }
  let abs_pkg = host_realpath(pkg_dir)
  let mod_txt = @fs.read_file_to_string(abs_pkg + "/moon.mod") catch {
    _ => return (2, "error: cannot read moon.mod in '" + pkg_dir + "'")
  }
  let summary = @checker.parse_moon_mod_manifest(pkg_dir, mod_txt)
  let pkg_name = if summary.name != "" { summary.name } else { pkg_dir }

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
  let tc_digest = match t08_compute_toolchain_digest(lock_path) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let resolved_tree = if tree_sha != "" {
    tree_sha
  } else {
    match rm_resolve_git_tree_oid(abs_pkg) {
      Ok(t) => t
      Err(e) => return (2, "error: cannot resolve git tree OID: " + e)
    }
  }
  let moon_exe = find_moon_exe()
  if moon_exe == "" {
    return (2, "error: moon executable not found on PATH")
  }
  let moon_ver = t08_read_moon_version(moon_exe, abs_pkg)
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
  let argv : Array[String] = [
    moon_exe, "check", "--frozen", "--deny-warn", "--target-dir", eff_target_dir,
  ]
  let (rc, _, _) = run_capture(argv, abs_pkg, [])
  if own_tmp {
    host_rm_rf(eff_target_dir)
  }
  let lock_after = t08_hash_lock_state(abs_pkg)
  let verdict : @checker.EvidenceVerdict = if rc == 0 &&
    lock_before == lock_after {
    @checker.Passed
  } else {
    @checker.Failed
  }
  let rec = @checker.make_frozen_build_receipt(
    pkg_name,
    pkg_dir,
    resolved_tree,
    tc_digest,
    moon_ver,
    argv,
    lock_before,
    lock_after,
    0,
    rc,
    verdict,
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
    " verdict=" +
    rec.verdict.to_wire_string() +
    " exit_code=" +
    rec.exit_code.to_string() +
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
/// Release & freeze-gate verifier for `--frozen` build Receipts (`Q14-12`..`Q14-15`).
fn exec_verify_frozen_builds(args : Array[String]) -> (Int32, String) {
  let mut toolchain_lock = ""
  let mut expected_tc_digest = ""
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
        0, "Usage: mars1 verify-frozen-builds (--toolchain-lock <path> | --toolchain-digest <digest>) --tree <oid> --receipt <file.json>... [--require-package <name>]... [--freeze-gate] [--format json|text]",
      )
    } else {
      return (2, "error: unknown flag '" + a + "' for verify-frozen-builds")
    }
  }
  let tc_digest = if expected_tc_digest != "" {
    expected_tc_digest
  } else if toolchain_lock != "" {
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
      eff_required, receipts, tc_digest, expected_tree,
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
      receipts, tc_digest, expected_tree,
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
/// Per-row-case discharge coverage CLI command (`Q14-21`, `Q14-22`).
fn exec_check_case_coverage(args : Array[String]) -> (Int32, String) {
  let mut mars_file = ""
  let verified_proofs : Array[String] = []
  let mut json_mode = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--verified-proof" && i + 1 < args.length() {
      verified_proofs.push(args[i + 1])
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
        0, "Usage: mars1 check-case-coverage <file.mars> [--verified-proof <id>]... [--format json|text]",
      )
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
    return (
      2, "Usage: mars1 check-case-coverage <file.mars> [--verified-proof <id>]... [--format json|text]",
    )
  }
  let doc = match parse_mars_file_res(mars_file) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let (ctx, _) = build_check_context_full(mars_file, doc, false, None)
  let res = @checker.check_document(doc, ctx)
  let rep = @checker.extract_document_case_coverage(
    res,
    verified_proof_ids=verified_proofs,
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
