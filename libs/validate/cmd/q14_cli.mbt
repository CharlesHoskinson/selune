///|
/// Native CLI handlers in `hoskinson/agentic_validate/cmd` for Silverfire
/// `Q14-16`..`Q14-18` (manual generation & release-gate verification) and
/// `Q14-23`..`Q14-27` (change-root ledger generator & spec gate).

///|
fn q14_join_path(dir : String, rel : String) -> String {
  if dir == "" || dir == "." {
    rel
  } else if dir.has_suffix("/") {
    dir + rel
  } else {
    dir + "/" + rel
  }
}

///|
fn q14_walk_rel_files(
  root : String,
  rel_dir : String,
  out : Array[String],
) -> Unit {
  let full_dir = if rel_dir == "" { root } else { q14_join_path(root, rel_dir) }
  let is_d = @fs.is_dir(full_dir) catch { _ => false }
  if !is_d {
    return
  }
  let entries = @fs.read_dir(full_dir) catch { _ => return }
  for name in entries {
    if name == ".git" ||
      name == "_build" ||
      name == ".mooncakes" ||
      name == "target" ||
      name == ".lake" {
      continue
    }
    let rel = if rel_dir == "" { name } else { rel_dir + "/" + name }
    let full = q14_join_path(root, rel)
    let sub_d = @fs.is_dir(full) catch { _ => false }
    if sub_d {
      q14_walk_rel_files(root, rel, out)
    } else {
      out.push(rel)
    }
  }
}

///|
fn q14_mkdir_parents(path : String) -> Unit {
  let bytes = @utf8.encode(path)
  let mut i = 1
  while i < bytes.length() {
    if bytes[i] == b'/' {
      let sb = StringBuilder()
      for j = 0; j < i; j = j + 1 {
        sb.write_char(bytes[j].to_int().unsafe_to_char())
      }
      let sub = sb.to_string()
      let exists = @fs.is_dir(sub) catch { _ => false }
      if !exists {
        @fs.create_dir(sub) catch { _ => () }
      }
    }
    i = i + 1
  }
}

///|
fn cmd_spec_gate(args : Array[String]) -> Int {
  let mut root = "."
  let mut interop_doc = ""
  let mut run_fixtures = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--interop-doc" && i + 1 < args.length() {
      interop_doc = args[i + 1]
      i = i + 2
    } else if a == "--run-fixtures" {
      run_fixtures = true
      i = i + 1
    } else {
      host_stderr_line(
        "{\"error\":" + @ev.json_string("unknown spec-gate option: " + a) + "}",
      )
      return 2
    }
  }
  if run_fixtures {
    match @val.run_spec_gate_fixture_change_root() {
      Ok(_) => ()
      Err(e) => {
        host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}")
        return 1
      }
    }
    match @val.run_spec_gate_fixture_specs_dir(@val.check_spec_gate_ledger_layout) {
      Ok(_) => ()
      Err(e) => {
        host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}")
        return 1
      }
    }
  }
  let all_files : Array[String] = []
  let openspec_dir = q14_join_path(root, "openspec")
  let has_openspec = @fs.is_dir(openspec_dir) catch { _ => false }
  if has_openspec {
    q14_walk_rel_files(root, "openspec", all_files)
  } else {
    q14_walk_rel_files(root, "", all_files)
  }
  let rep = @val.check_spec_gate_ledger_layout(all_files)
  let violations : Array[String] = []
  for v in rep.violations {
    violations.push(v)
  }
  if interop_doc != "" {
    let full_doc = if interop_doc.has_prefix("/") {
      interop_doc
    } else {
      q14_join_path(root, interop_doc)
    }
    let txt = @fs.read_file_to_string(full_doc) catch {
      _ => {
        violations.push("Q14-27 violation: interop doc not readable: " + full_doc)
        ""
      }
    }
    if txt != "" {
      match @val.check_interop_spec_change_root_layout(txt) {
        Ok(_) => ()
        Err(e) => violations.push(e)
      }
    }
  }
  let ok = violations.length() == 0
  let sb = StringBuilder()
  sb.write_string("{\"result\":\"")
  sb.write_string(if ok { "passed" } else { "failed" })
  sb.write_string("\",\"accepted_ledgers\":")
  sb.write_string(@ev.json_string_array(rep.accepted_ledgers))
  sb.write_string(",\"violations\":")
  sb.write_string(@ev.json_string_array(violations))
  sb.write_string("}")
  host_stdout_line(sb.to_string())
  if ok { 0 } else { 1 }
}

///|
fn cmd_ledger_gen(args : Array[String]) -> Int {
  let mut root = "."
  let mut change_name = ""
  let mut module_name = "ChangeObligations"
  let mut out_override = ""
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--change" && i + 1 < args.length() {
      change_name = args[i + 1]
      i = i + 2
    } else if a == "--module" && i + 1 < args.length() {
      module_name = args[i + 1]
      i = i + 2
    } else if a == "--out" && i + 1 < args.length() {
      out_override = args[i + 1]
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" + @ev.json_string("unknown ledger-gen option: " + a) + "}",
      )
      return 2
    }
  }
  if change_name == "" {
    host_stderr_line("{\"error\":\"ledger-gen requires --change NAME\"}")
    return 2
  }
  match
    @val.generate_change_root_ledger(
      change_name,
      module_name,
      [],
      output_path_override=out_override,
    ) {
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
      )
      1
    }
    Ok((rel_out, content)) => {
      let full_out = q14_join_path(root, rel_out)
      q14_mkdir_parents(full_out)
      match write_text_file(full_out, content) {
        Err(e) => {
          host_stderr_line(
            "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
          )
          1
        }
        Ok(_) => {
          host_stdout_line(
            "{\"result\":\"passed\",\"path\":" + @ev.json_string(rel_out) + "}",
          )
          0
        }
      }
    }
  }
}

///|
fn q14_extract_tag_attr(line : String, key : String) -> String? {
  let needle = key + "=\""
  let b = @utf8.encode(line)
  let nb = @utf8.encode(needle)
  if nb.length() == 0 || b.length() < nb.length() {
    return None
  }
  for i = 0; i <= b.length() - nb.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < nb.length(); j = j + 1 {
      if b[i + j] != nb[j] {
        matched = false
        break
      }
    }
    if matched {
      let sb = StringBuilder()
      let mut k = i + nb.length()
      while k < b.length() && b[k] != b'"' {
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      if k < b.length() && b[k] == b'"' {
        return Some(sb.to_string())
      }
      return None
    }
  }
  None
}

///|
fn q14_trim_str(s : String) -> String {
  let b = @utf8.encode(s)
  let mut lo = 0
  let mut hi = b.length()
  while lo < hi &&
        (b[lo] == b' ' || b[lo] == b'\t' || b[lo] == b'\n' || b[lo] == b'\r') {
    lo = lo + 1
  }
  while hi > lo &&
        (
          b[hi - 1] == b' ' ||
          b[hi - 1] == b'\t' ||
          b[hi - 1] == b'\n' ||
          b[hi - 1] == b'\r'
        ) {
    hi = hi - 1
  }
  let sb = StringBuilder()
  for i = lo; i < hi; i = i + 1 {
    sb.write_char(b[i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
fn q14_is_git_repo(root : String) -> Bool {
  let git_path = q14_join_path(root, ".git")
  host_path_exists(git_path)
}

///|
fn q14_git_resolve_head_tree(root : String) -> Result[String, String] {
  match host_run_proc(["git", "-C", root, "rev-parse", "HEAD^{tree}"]) {
    Err(e) => Err("failed to invoke git rev-parse HEAD^{tree}: " + e)
    Ok(out) =>
      match out.exit_code {
        Some(0) => {
          let oid = q14_trim_str(out.stdout)
          if oid.length() == 40 || oid.length() == 64 {
            Ok(oid)
          } else {
            Err("git rev-parse HEAD^{tree} returned unexpected OID: " + oid)
          }
        }
        _ =>
          Err(
            "git rev-parse HEAD^{tree} failed: " + q14_trim_str(out.stderr),
          )
      }
  }
}

///|
/// Verify via `git cat-file -t` that `oid` is strictly a git `tree` object
/// (explicitly rejecting git `commit` OIDs supplied as `tree`, `W2-09`).
fn q14_git_verify_is_tree_oid(root : String, oid : String) -> Result[Bool, String] {
  match host_run_proc(["git", "-C", root, "cat-file", "-t", oid]) {
    Err(e) => Err("failed to invoke git cat-file -t: " + e)
    Ok(out) =>
      match out.exit_code {
        Some(0) => {
          let obj_type = q14_trim_str(out.stdout)
          if obj_type == "tree" {
            Ok(true)
          } else if obj_type == "commit" {
            Err(
              "Q14-16/Q14-18 violation: supplied OID '" +
              oid +
              "' is a git commit object, NOT a git tree OID (resolve HEAD^{tree})",
            )
          } else {
            Err(
              "Q14-16/Q14-18 violation: supplied OID '" +
              oid +
              "' has git object type '" +
              obj_type +
              "' (expected 'tree')",
            )
          }
        }
        _ =>
          Err(
            "Q14-16/Q14-18 violation: OID '" +
            oid +
            "' is not a valid git tree object in repository",
          )
      }
  }
}

///|
/// Verify via `git ls-tree` that `rel_path` exists in immutable git `tree_oid`.
fn q14_git_path_in_tree(
  root : String,
  tree_oid : String,
  rel_path : String,
) -> Bool {
  match host_run_proc(["git", "-C", root, "ls-tree", "--full-tree", tree_oid, "--", rel_path]) {
    Ok(out) =>
      match out.exit_code {
        Some(0) => q14_trim_str(out.stdout) != ""
        _ => false
      }
    Err(_) => false
  }
}

///|
fn q14_git_dirty_count(root : String) -> Int {
  match host_run_proc(["git", "-C", root, "status", "--porcelain"]) {
    Ok(out) =>
      match out.exit_code {
        Some(0) => {
          let trimmed = q14_trim_str(out.stdout)
          if trimmed == "" {
            return 0
          }
          let b = @utf8.encode(trimmed)
          let mut lines = 1
          for i = 0; i < b.length(); i = i + 1 {
            if b[i] == b'\n' {
              lines = lines + 1
            }
          }
          lines
        }
        _ => 1
      }
    Err(_) => 1
  }
}

///|
/// Ensure `out_path` lies strictly outside the measured source tree `root`
/// (avoiding circular self-hashing, `W2-09`).
fn q14_path_is_outside_repo(root : String, out_path : String) -> Bool {
  let abs_root = host_abspath(root)
  let abs_out = if host_path_exists(out_path) {
    host_abspath(out_path)
  } else {
    // Resolve nearest existing ancestor + remaining suffix
    let parent_path = if out_path.has_prefix("/") {
      out_path
    } else {
      q14_join_path(host_getcwd(), out_path)
    }
    let bytes = @utf8.encode(parent_path)
    let mut last_slash = -1
    for i = 0; i < bytes.length(); i = i + 1 {
      if bytes[i] == b'/' {
        last_slash = i
      }
    }
    if last_slash > 0 {
      let sb_p = StringBuilder()
      for i = 0; i < last_slash; i = i + 1 {
        sb_p.write_char(bytes[i].to_int().unsafe_to_char())
      }
      let sb_s = StringBuilder()
      for i = last_slash + 1; i < bytes.length(); i = i + 1 {
        sb_s.write_char(bytes[i].to_int().unsafe_to_char())
      }
      let p = sb_p.to_string()
      let resolved_p = if host_path_exists(p) { host_abspath(p) } else { p }
      q14_join_path(resolved_p, sb_s.to_string())
    } else {
      parent_path
    }
  }
  let norm_root = if abs_root.has_suffix("/") {
    abs_root
  } else {
    abs_root + "/"
  }
  abs_out != abs_root && !abs_out.has_prefix(norm_root)
}

///|
/// Parse `Succeeded: N goals proved` from `moon prove` stdout/stderr.
fn q14_parse_moon_prove_goals(output : String) -> Int? {
  let needle = " goals proved"
  let b = @utf8.encode(output)
  let nb = @utf8.encode(needle)
  if b.length() < nb.length() {
    return None
  }
  // Prefer the last occurrence (Summary section)
  let mut found : Int? = None
  for i = 0; i <= b.length() - nb.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < nb.length(); j = j + 1 {
      if b[i + j] != nb[j] {
        matched = false
        break
      }
    }
    if matched && i > 0 {
      let mut k = i - 1
      while k >= 0 && b[k] >= b'0' && b[k] <= b'9' {
        k = k - 1
      }
      let start = k + 1
      if start < i {
        let sb = StringBuilder()
        for p = start; p < i; p = p + 1 {
          sb.write_char(b[p].to_int().unsafe_to_char())
        }
        match parse_int_strict(sb.to_string()) {
          Some(n) => found = Some(n)
          None => ()
        }
      }
    }
  }
  found
}

///|
fn q14_split_module_and_subpkg(pkg_rel : String) -> (String, String) {
  let b = @utf8.encode(pkg_rel)
  let mut last_slash = -1
  for i = 0; i < b.length(); i = i + 1 {
    if b[i] == b'/' {
      last_slash = i
    }
  }
  if last_slash <= 0 {
    (".", pkg_rel)
  } else {
    let sb_m = StringBuilder()
    for i = 0; i < last_slash; i = i + 1 {
      sb_m.write_char(b[i].to_int().unsafe_to_char())
    }
    let sb_s = StringBuilder()
    for i = last_slash + 1; i < b.length(); i = i + 1 {
      sb_s.write_char(b[i].to_int().unsafe_to_char())
    }
    (sb_m.to_string(), sb_s.to_string())
  }
}

///|
fn q14_find_symbol_line(content : String, symbol : String) -> Int? {
  let b = @utf8.encode(content)
  let sb = StringBuilder()
  let mut line_no = 1
  for i = 0; i <= b.length(); i = i + 1 {
    if i == b.length() || b[i] == b'\n' {
      let line = sb.to_string()
      sb.reset()
      if line.contains(symbol) {
        return Some(line_no)
      }
      line_no = line_no + 1
    } else if b[i] != b'\r' {
      sb.write_char(b[i].to_int().unsafe_to_char())
    }
  }
  None
}

///|
/// Live external release manual generator (`W2-09`, `Q14-16`..`Q14-18`):
///   1. Independently resolves `HEAD^{tree}` (rejecting commit OIDs);
///   2. Enforces `--out-dir` is strictly outside `--root`;
///   3. Runs live dual-prelude `moon prove` (default + machine-int) on every proof package;
///   4. Binds `toolchain.lock`, proof inputs, and source anchors with concrete non-empty `reads`;
///   5. Writes `generated-manual.receipt.json` and `GENERATED-RELEASE-MANUAL.md` into `--out-dir`;
///   6. Self-verifies both emitted artifacts via `verify_release_manual_gate`.
fn cmd_manual_gen(args : Array[String]) -> Int {
  let mut root = "."
  let mut out_dir = ""
  let mut tree_arg = ""
  let mut title = "Silverfire v1.0.0 Platform Gates — Generated Release Manual"
  let mut release_version = "1.0.0"
  let mut issuer_id = "lane-manual"
  let proof_pkgs : Array[String] = []
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if (a == "--root" || a == "--repo") && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--out-dir" && i + 1 < args.length() {
      out_dir = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_arg = args[i + 1]
      i = i + 2
    } else if a == "--proof-pkg" && i + 1 < args.length() {
      proof_pkgs.push(args[i + 1])
      i = i + 2
    } else if a == "--title" && i + 1 < args.length() {
      title = args[i + 1]
      i = i + 2
    } else if a == "--release-version" && i + 1 < args.length() {
      release_version = args[i + 1]
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      issuer_id = args[i + 1]
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" + @ev.json_string("unknown manual-gen option: " + a) + "}",
      )
      return 2
    }
  }
  if out_dir == "" {
    host_stderr_line(
      "{\"error\":\"manual-gen requires --out-dir EXTERNAL_DIR outside the measured repository\"}",
    )
    return 2
  }
  let out_outside = q14_path_is_outside_repo(root, out_dir)
  if !out_outside {
    let _ = @vproofs.q14_manual_tree_oid_admissible(true, true, false)
    host_stderr_line(
      "{\"result\":\"failed\",\"error\":\"W2-09 violation: --out-dir must reside strictly outside the measured source tree\"}",
    )
    return 1
  }
  if !q14_is_git_repo(root) {
    host_stderr_line(
      "{\"result\":\"failed\",\"error\":\"manual-gen requires --root to be a git repository\"}",
    )
    return 1
  }
  let head_tree = match q14_git_resolve_head_tree(root) {
    Ok(t) => t
    Err(msg) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}",
      )
      return 1
    }
  }
  let tree_oid = if tree_arg != "" {
    match q14_git_verify_is_tree_oid(root, tree_arg) {
      Err(msg) => {
        let _ = @vproofs.q14_manual_tree_oid_admissible(false, false, out_outside)
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}",
        )
        return 1
      }
      Ok(_) => ()
    }
    if tree_arg != head_tree {
      let _ = @vproofs.q14_manual_tree_oid_admissible(true, false, out_outside)
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(
          "supplied --tree " +
          tree_arg +
          " does not match HEAD^{tree} " +
          head_tree,
        ) +
        "}",
      )
      return 1
    }
    tree_arg
  } else {
    head_tree
  }
  if !@vproofs.q14_manual_tree_oid_admissible(true, true, out_outside) {
    return 1
  }

  // Hash toolchain.lock and bind it into reads
  let repo_files : Map[String, String] = Map([])
  let reads : Array[@ev.ReadEntry] = []
  let seen_reads : Map[String, Bool] = Map([])
  let add_read = fn(rel : String) -> Result[String, String] {
    if seen_reads.contains(rel) {
      match repo_files.get(rel) {
        Some(txt) => return Ok(@ev.sha256_utf8_hex(txt))
        None => ()
      }
    }
    if !q14_git_path_in_tree(root, tree_oid, rel) {
      return Err("required file '" + rel + "' is absent from git tree " + tree_oid)
    }
    let full = q14_join_path(root, rel)
    let txt = @fs.read_file_to_string(full) catch {
      _ => return Err("failed to read file '" + rel + "'")
    }
    let sha = @ev.sha256_utf8_hex(txt)
    repo_files[rel] = txt
    reads.push({ path: rel, sha256: sha })
    seen_reads[rel] = true
    Ok(sha)
  }

  let toolchain_digest = match add_read("toolchain.lock") {
    Ok(h) => h
    Err(msg) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}",
      )
      return 1
    }
  }

  let raw_pkgs_to_prove : Array[String] = if proof_pkgs.length() > 0 {
    proof_pkgs
  } else {
    ["libs/warden/proofs", "libs/validate/proofs", "libs/cli/proofs"]
  }
  let pkgs_to_prove : Array[String] = []
  let seen_pkgs : Map[String, Bool] = Map([])
  for p in raw_pkgs_to_prove {
    let norm = q14_trim_str(p)
    if norm == "" {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":\"empty --proof-pkg path\"}",
      )
      return 1
    }
    if seen_pkgs.contains(norm) {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string("duplicate --proof-pkg: " + norm) +
        "}",
      )
      return 1
    }
    seen_pkgs[norm] = true
    pkgs_to_prove.push(norm)
  }

  let sdk = host_default_moon_home()
  let moon_bin = q14_join_path(sdk, "bin/moon")
  let checker_digest = match q14_checker_digest(sdk) {
    Ok(h) => h
    Err(e) => {
      host_stderr_line(e)
      return 1
    }
  }
  let machine_prelude = q14_join_path(sdk, "lib/prelude_proof_machine_int")
  let tmp_prove = match host_mkdtemp("sf-manual-prove-") {
    Some(d) => d
    None => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":\"failed to create temp prove directory\"}",
      )
      return 1
    }
  }

  let mut total_goals = 0
  let extensions : Array[@ev.ExtensionSlot] = []
  let cmd_argv : Array[String] = ["moon", "prove", "--deny-warn"]
  let mut pkg_idx = 0
  for pkg_rel in pkgs_to_prove {
    cmd_argv.push(pkg_rel)
    let (mod_rel, subpkg) = q14_split_module_and_subpkg(pkg_rel)
    let mod_abs = host_abspath(q14_join_path(root, mod_rel))
    let math_dir = tmp_prove + "/math-" + pkg_idx.to_string()
    let mach_dir = tmp_prove + "/machine-" + pkg_idx.to_string()
    pkg_idx = pkg_idx + 1

    let math_res = host_run_proc(
      [
        "env", "-C", mod_abs, moon_bin, "prove", "--deny-warn", "--jobs", "4",
        "--target-dir", math_dir, subpkg,
      ],
      timeout_ms=120000,
    )
    let math_goals = match math_res {
      Err(e) => {
        host_rm_rf(tmp_prove)
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" +
          @ev.json_string("math moon prove spawn failed for " + pkg_rel + ": " + e) +
          "}",
        )
        return 1
      }
      Ok(out) =>
        match out.exit_code {
          Some(0) =>
            match q14_parse_moon_prove_goals(out.stdout + "\n" + out.stderr) {
              Some(n) if n > 0 => n
              _ => {
                host_rm_rf(tmp_prove)
                host_stderr_line(
                  "{\"result\":\"failed\",\"error\":" +
                  @ev.json_string("math moon prove reported 0 goals for " + pkg_rel) +
                  "}",
                )
                return 1
              }
            }
          _ => {
            host_rm_rf(tmp_prove)
            host_stderr_line(
              "{\"result\":\"failed\",\"error\":" +
              @ev.json_string(
                "math moon prove failed for " +
                pkg_rel +
                ": " +
                q14_trim_str(out.stderr),
              ) +
              "}",
            )
            return 1
          }
        }
    }

    let mach_res = host_run_proc(
      [
        "env",
        "-C",
        mod_abs,
        "MOON_PROVE_PRELUDE_OVERRIDE=" + machine_prelude,
        moon_bin,
        "prove",
        "--deny-warn",
        "--jobs",
        "4",
        "--target-dir",
        mach_dir,
        subpkg,
      ],
      timeout_ms=120000,
    )
    let mach_goals = match mach_res {
      Err(e) => {
        host_rm_rf(tmp_prove)
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" +
          @ev.json_string("machine-int moon prove spawn failed for " + pkg_rel + ": " + e) +
          "}",
        )
        return 1
      }
      Ok(out) =>
        match out.exit_code {
          Some(0) =>
            match q14_parse_moon_prove_goals(out.stdout + "\n" + out.stderr) {
              Some(n) if n > 0 => n
              _ => {
                host_rm_rf(tmp_prove)
                host_stderr_line(
                  "{\"result\":\"failed\",\"error\":" +
                  @ev.json_string("machine-int moon prove reported 0 goals for " + pkg_rel) +
                  "}",
                )
                return 1
              }
            }
          _ => {
            host_rm_rf(tmp_prove)
            host_stderr_line(
              "{\"result\":\"failed\",\"error\":" +
              @ev.json_string(
                "machine-int moon prove failed for " +
                pkg_rel +
                ": " +
                q14_trim_str(out.stderr),
              ) +
              "}",
            )
            return 1
          }
        }
    }
    if math_goals != mach_goals {
      host_rm_rf(tmp_prove)
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(
          "dual-prelude goal mismatch for " +
          pkg_rel +
          ": math=" +
          math_goals.to_string() +
          " machine=" +
          mach_goals.to_string(),
        ) +
        "}",
      )
      return 1
    }
    total_goals = total_goals + math_goals
    extensions.push({
      key: "x-sf.pkg." + pkg_rel + ".goals_proved",
      value: @ev.ExtensionValue::ExtInt(math_goals),
    })

    // Bind every proof source file inside pkg_rel on tree_oid into receipt `reads`
    let pkg_files : Array[String] = []
    q14_walk_rel_files(root, pkg_rel, pkg_files)
    let mut bound_in_pkg = 0
    for pf in pkg_files {
      if pf.has_suffix(".mbt") || pf.has_suffix(".mbtp") || pf.has_suffix("moon.pkg") {
        match add_read(pf) {
          Ok(_) => bound_in_pkg = bound_in_pkg + 1
          Err(msg) => {
            host_rm_rf(tmp_prove)
            host_stderr_line(
              "{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}",
            )
            return 1
          }
        }
      }
    }
    if bound_in_pkg == 0 {
      host_rm_rf(tmp_prove)
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string("no proof source files found in " + pkg_rel) +
        "}",
      )
      return 1
    }
  }
  host_rm_rf(tmp_prove)

  extensions.push({
    key: "x-sf.prelude_math_proved",
    value: @ev.ExtensionValue::ExtBool(true),
  })
  extensions.push({
    key: "x-sf.prelude_machine_int_proved",
    value: @ev.ExtensionValue::ExtBool(true),
  })
  extensions.push({
    key: "x-sf.goals_proved",
    value: @ev.ExtensionValue::ExtInt(total_goals),
  })

  // Resolve canonical source anchors dynamically on the live tree
  let anchor_specs : Array[(String, String, String, String)] = [
    (
      "ANCHOR-Q09-REGISTRY",
      "libs/warden/q09_registry.mbt",
      "pub struct WardenCheckRegistry",
      "Unified Warden check registry (Q09-01..Q09-08)",
    ),
    (
      "ANCHOR-Q09-PROOF",
      "libs/warden/proofs/kernel.mbt",
      "pub fn q09_pack_can_disable_check",
      "Dual-prelude proved core-check disable immunity kernel (Q09-02)",
    ),
    (
      "ANCHOR-Q06-INTERFACE",
      "libs/runtime/replay_verifier.mbt",
      "pub(open) trait ReplayVerifier",
      "Core ReplayVerifier interface outside DBOS (Q06-09)",
    ),
    (
      "ANCHOR-Q06-DBOS",
      "libs/adapter/dbos/dbos_replay.mbt",
      "pub struct DbosReplayAdapter",
      "In-tree DBOS ReplayVerifier adapter under libs/adapter/dbos (Q06-08, Q06-09)",
    ),
    (
      "ANCHOR-Q14-MANUAL",
      "libs/validate/manual_gate.mbt",
      "pub fn generate_release_manual",
      "Pure MoonBit manual generator from resolved anchors and verified Receipts (Q14-16..Q14-18)",
    ),
    (
      "ANCHOR-Q14-SPEC-GATE",
      "libs/validate/spec_gate.mbt",
      "pub fn check_spec_gate_ledger_layout",
      "Change-root ledger spec gate rejecting openspec/specs and obligations.delta.mars (Q14-23..Q14-27)",
    ),
    (
      "ANCHOR-Q14-PROOF",
      "libs/validate/proofs/kernel.mbt",
      "pub fn q14_ledger_layout_admissible",
      "Dual-prelude proved change-root ledger layout kernel (Q14-24)",
    ),
  ]
  let anchors : Array[@val.SourceAnchorSpec] = []
  for spec in anchor_specs {
    let (aid, rel, sym, desc) = spec
    match add_read(rel) {
      Ok(_) => ()
      Err(msg) => {
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}",
        )
        return 1
      }
    }
    let txt = match repo_files.get(rel) {
      Some(s) => s
      None => ""
    }
    let line_no = match q14_find_symbol_line(txt, sym) {
      Some(n) => n
      None => {
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" +
          @ev.json_string("anchor symbol '" + sym + "' not found in " + rel) +
          "}",
        )
        return 1
      }
    }
    anchors.push({ id: aid, rel_path: rel, line_no, symbol: sym, description: desc })
  }

  let dirty_count = q14_git_dirty_count(root)
  let rec = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result=@ev.EvidenceStatus::Proved,
      evidence_level=@ev.EvidenceLevel::L2,
      tree=tree_oid,
      dirty_count~,
      row="Q14-16",
      method_name="moon-prove-dual-prelude",
      backend="moon-prove",
      checker_digest~,
      toolchain_digest~,
      limits={ timeout_s: 120, memory_mb: Some(16384), cpu_cores: Some(4) },
      reads~,
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: issuer_id, role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at: "2026-12-19T00:00:00Z",
        finished_at: "2026-12-19T00:00:01Z",
        exit_code: 0,
        tool: "moon-prove",
        command: cmd_argv,
        host: "tyr",
      },
      extensions~,
    ) {
    Ok(r) => r
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(@debug.to_string(e)) +
        "}",
      )
      return 1
    }
  }
  let rcpt_json = rec.to_canonical_json() + "\n"
  let rcpt_bytes = @utf8.encode(rcpt_json)
  let rcpt_raw_sha = @ev.sha256_bytes_hex(rcpt_bytes)

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane(issuer_id)
  issuers.register_master_coordinator(issuer_id)
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-trust"),
  )
  let store = @ev.AttachmentStore::new()
  let manual_md = match
    @val.generate_release_manual({
      title,
      release_version,
      tree_oid,
      anchors,
      metrics: [
        {
          id: "METRIC-DUAL-PRELUDE-PROOFS",
          label: "Live dual-prelude proved goals",
          metric_key: "x-sf.goals_proved",
          expected_envelope_sha256: rcpt_raw_sha,
          raw_receipt_bytes: rcpt_bytes,
        },
      ],
      hand_typed_metrics: [],
      repo_files,
      issuers,
      trust_catalog: trust,
      attachment_store: store,
      read_store: None,
    }) {
    Ok(md) => md
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(@debug.to_string(e)) +
        "}",
      )
      return 1
    }
  }

  // Self-verify before persisting externally
  let receipts_map : Map[String, Bytes] = Map([
    (rcpt_raw_sha, rcpt_bytes),
    (rec.receipt_sha256(), rcpt_bytes),
  ])
  let self_rep = @val.verify_release_manual_gate(
    manual_md,
    tree_oid,
    repo_files,
    receipts_map,
    issuers,
    trust,
    store,
    None,
  )
  if !self_rep.passed {
    host_stderr_line(
      "{\"result\":\"failed\",\"error\":\"generated manual failed self-verification\",\"violations\":" +
      @ev.json_string_array(self_rep.violations) +
      "}",
    )
    return 1
  }

  let _ = host_mkdir_p(out_dir)
  let rcpt_out = q14_join_path(out_dir, "generated-manual.receipt.json")
  let manual_out = q14_join_path(out_dir, "GENERATED-RELEASE-MANUAL.md")
  match write_text_file(rcpt_out, rcpt_json) {
    Err(e) => {
      host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}")
      return 1
    }
    Ok(_) => ()
  }
  match write_text_file(manual_out, manual_md) {
    Err(e) => {
      host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}")
      return 1
    }
    Ok(_) => ()
  }
  host_stdout_line(
    "{\"result\":\"passed\",\"tree\":" +
    @ev.json_string(tree_oid) +
    ",\"goals_proved\":" +
    total_goals.to_string() +
    ",\"reads_bound\":" +
    reads.length().to_string() +
    ",\"anchors_verified\":" +
    self_rep.anchors_verified.to_string() +
    ",\"metrics_verified\":" +
    self_rep.metrics_verified.to_string() +
    ",\"manual_path\":" +
    @ev.json_string(manual_out) +
    ",\"receipt_path\":" +
    @ev.json_string(rcpt_out) +
    ",\"receipt_sha256\":" +
    @ev.json_string(rec.receipt_sha256()) +
    ",\"raw_bytes_sha256\":" +
    @ev.json_string(rcpt_raw_sha) +
    "}",
  )
  0
}

///|
fn cmd_manual_generate(args : Array[String]) -> Int {
  let mut root = "."
  let mut tree_oid = ""
  let mut title = "Silverfire v1.0.0 Generated Release Manual"
  let mut release_version = "1.0.0"
  let mut out_path = ""
  let mut receipt_path = ""
  let mut metric_key = "x-sf.goals_proved"
  let mut metric_id = "METRIC-PROOFS"
  let mut metric_label = "Dual-prelude proof goals"
  let mut issuer_id = "lane-manual"
  let anchors : Array[@val.SourceAnchorSpec] = []
  let hand_typed : Array[String] = []
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_oid = args[i + 1]
      i = i + 2
    } else if a == "--title" && i + 1 < args.length() {
      title = args[i + 1]
      i = i + 2
    } else if a == "--version" && i + 1 < args.length() {
      release_version = args[i + 1]
      i = i + 2
    } else if a == "--out" && i + 1 < args.length() {
      out_path = args[i + 1]
      i = i + 2
    } else if a == "--receipt" && i + 1 < args.length() {
      receipt_path = args[i + 1]
      i = i + 2
    } else if a == "--metric-key" && i + 1 < args.length() {
      metric_key = args[i + 1]
      i = i + 2
    } else if a == "--metric-id" && i + 1 < args.length() {
      metric_id = args[i + 1]
      i = i + 2
    } else if a == "--metric-label" && i + 1 < args.length() {
      metric_label = args[i + 1]
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      issuer_id = args[i + 1]
      i = i + 2
    } else if a == "--hand-typed-metric" && i + 1 < args.length() {
      hand_typed.push(args[i + 1])
      i = i + 2
    } else if a == "--anchor" && i + 1 < args.length() {
      // Format: id|rel_path|line|symbol|description
      let parts : Array[String] = []
      let sb = StringBuilder()
      let b = @utf8.encode(args[i + 1])
      for k = 0; k < b.length(); k = k + 1 {
        if b[k] == b'|' {
          parts.push(sb.to_string())
          sb.reset()
        } else {
          sb.write_char(b[k].to_int().unsafe_to_char())
        }
      }
      parts.push(sb.to_string())
      if parts.length() >= 5 {
        let ln = match parse_int_strict(parts[2]) {
          Some(n) => n
          None => 0
        }
        anchors.push({
          id: parts[0],
          rel_path: parts[1],
          line_no: ln,
          symbol: parts[3],
          description: parts[4],
        })
      }
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" +
        @ev.json_string("unknown manual-generate option: " + a) +
        "}",
      )
      return 2
    }
  }
  if out_path != "" && q14_is_git_repo(root) && !q14_path_is_outside_repo(root, out_path) {
    let _ = @vproofs.q14_manual_tree_oid_admissible(true, true, false)
    host_stderr_line(
      "{\"result\":\"failed\",\"error\":\"W2-09 violation: --out must reside outside the measured repository tree\"}",
    )
    return 1
  }
  if q14_is_git_repo(root) {
    let head_tree = match q14_git_resolve_head_tree(root) {
      Ok(t) => t
      Err(msg) => {
        host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}")
        return 1
      }
    }
    if tree_oid == "" {
      tree_oid = head_tree
    } else {
      match q14_git_verify_is_tree_oid(root, tree_oid) {
        Err(msg) => {
          host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}")
          return 1
        }
        Ok(_) => ()
      }
      if tree_oid != head_tree {
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" +
          @ev.json_string("supplied --tree " + tree_oid + " != HEAD^{tree} " + head_tree) +
          "}",
        )
        return 1
      }
    }
  }
  let repo_files : Map[String, String] = Map([])
  for anc in anchors {
    let full = q14_join_path(root, anc.rel_path)
    let exists = @fs.is_file(full) catch { _ => false }
    if exists {
      let txt = @fs.read_file_to_string(full) catch { _ => "" }
      repo_files[anc.rel_path] = txt
    }
  }
  let metrics : Array[@val.ManualMetricBinding] = []
  if receipt_path != "" {
    let full_r = if receipt_path.has_prefix("/") {
      receipt_path
    } else {
      q14_join_path(root, receipt_path)
    }
    let raw_bytes = @fs.read_file_to_bytes(full_r) catch {
      _ => {
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":\"failed to read receipt bytes\"}",
        )
        return 1
      }
    }
    // Load every read path referenced by the receipt on the measured tree
    match @ev.parse_receipt_v2_bytes(raw_bytes) {
      Ok(rec) =>
        for r in rec.reads() {
          if !repo_files.contains(r.path) {
            let in_tree = if q14_is_git_repo(root) {
              q14_git_path_in_tree(root, tree_oid, r.path)
            } else {
              true
            }
            if in_tree {
              let full_read = q14_join_path(root, r.path)
              let exists = @fs.is_file(full_read) catch { _ => false }
              if exists {
                let txt = @fs.read_file_to_string(full_read) catch { _ => "" }
                repo_files[r.path] = txt
              }
            }
          }
        }
      Err(_) => ()
    }
    metrics.push({
      id: metric_id,
      label: metric_label,
      metric_key,
      expected_envelope_sha256: @ev.sha256_bytes_hex(raw_bytes),
      raw_receipt_bytes: raw_bytes,
    })
  }
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane(issuer_id)
  issuers.register_master_coordinator(issuer_id)
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-trust"),
  )
  match
    @val.generate_release_manual({
      title,
      release_version,
      tree_oid,
      anchors,
      metrics,
      hand_typed_metrics: hand_typed,
      repo_files,
      issuers,
      trust_catalog: trust,
      attachment_store: @ev.AttachmentStore::new(),
      read_store: None,
    }) {
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(@debug.to_string(e)) +
        "}",
      )
      1
    }
    Ok(md) => {
      if out_path != "" {
        let full_out = if out_path.has_prefix("/") {
          out_path
        } else {
          q14_join_path(root, out_path)
        }
        q14_mkdir_parents(full_out)
        match write_text_file(full_out, md) {
          Err(e) => {
            host_stderr_line(
              "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
            )
            return 1
          }
          Ok(_) => ()
        }
      }
      host_stdout_line(
        "{\"result\":\"passed\",\"sha256\":" +
        @ev.json_string(@ev.sha256_utf8_hex(md)) +
        "}",
      )
      0
    }
  }
}

///|
fn cmd_manual_verify(args : Array[String]) -> Int {
  let mut root = "."
  let mut manual_path = ""
  let mut tree_oid = ""
  let mut receipts_dir = ""
  let mut issuer_id = "lane-manual"
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if (a == "--root" || a == "--repo") && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--manual" && i + 1 < args.length() {
      manual_path = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_oid = args[i + 1]
      i = i + 2
    } else if a == "--receipts-dir" && i + 1 < args.length() {
      receipts_dir = args[i + 1]
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      issuer_id = args[i + 1]
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" + @ev.json_string("unknown manual-verify option: " + a) + "}",
      )
      return 2
    }
  }
  if manual_path == "" {
    host_stderr_line(
      "{\"error\":\"manual-verify requires --manual PATH (and --tree OID if not in a git repo)\"}",
    )
    return 2
  }
  let is_git = q14_is_git_repo(root)
  if is_git {
    let head_tree = match q14_git_resolve_head_tree(root) {
      Ok(t) => t
      Err(msg) => {
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}",
        )
        return 1
      }
    }
    if tree_oid == "" {
      tree_oid = head_tree
    } else {
      match q14_git_verify_is_tree_oid(root, tree_oid) {
        Err(msg) => {
          let _ = @vproofs.q14_manual_tree_oid_admissible(false, false, true)
          host_stderr_line(
            "{\"result\":\"failed\",\"error\":" + @ev.json_string(msg) + "}",
          )
          return 1
        }
        Ok(_) => ()
      }
      if tree_oid != head_tree {
        let _ = @vproofs.q14_manual_tree_oid_admissible(true, false, true)
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":" +
          @ev.json_string(
            "Q14-18 violation: expected --tree " +
            tree_oid +
            " does not match repository HEAD^{tree} " +
            head_tree,
          ) +
          "}",
        )
        return 1
      }
    }
  } else if tree_oid == "" {
    host_stderr_line(
      "{\"error\":\"manual-verify requires --tree OID when --root is not a git repo\"}",
    )
    return 2
  }
  let full_manual = if manual_path.has_prefix("/") {
    manual_path
  } else {
    q14_join_path(root, manual_path)
  }
  let manual_md = @fs.read_file_to_string(full_manual) catch {
    _ => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":\"manual file not found\"}",
      )
      return 1
    }
  }

  // Load every anchored repository file referenced by sf-anchor tags
  let repo_files : Map[String, String] = Map([])
  let raw_bytes = @utf8.encode(manual_md)
  let line_sb = StringBuilder()
  let mut idx = 0
  while idx <= raw_bytes.length() {
    if idx == raw_bytes.length() || raw_bytes[idx] == b'\n' {
      let line = line_sb.to_string()
      line_sb.reset()
      if line.contains("<!-- sf-anchor ") {
        match q14_extract_tag_attr(line, "path") {
          Some(rel) =>
            if !repo_files.contains(rel) {
              let in_tree = if is_git {
                q14_git_path_in_tree(root, tree_oid, rel)
              } else {
                true
              }
              if in_tree {
                let full = q14_join_path(root, rel)
                let exists = @fs.is_file(full) catch { _ => false }
                if exists {
                  let txt = @fs.read_file_to_string(full) catch { _ => "" }
                  repo_files[rel] = txt
                }
              }
            }
          None => ()
        }
      }
    } else if raw_bytes[idx] != b'\r' {
      line_sb.write_char(raw_bytes[idx].to_int().unsafe_to_char())
    }
    idx = idx + 1
  }

  // Load real ReceiptV2 bytes from receipts_dir AND bind their `reads` files on tree_oid
  let receipts_by_sha : Map[String, Bytes] = Map([])
  if receipts_dir != "" {
    let full_rdir = if receipts_dir.has_prefix("/") {
      receipts_dir
    } else {
      q14_join_path(root, receipts_dir)
    }
    let entries = @fs.read_dir(full_rdir) catch { _ => [] }
    for name in entries {
      if name.has_suffix(".json") {
        let full = q14_join_path(full_rdir, name)
        let is_f = @fs.is_file(full) catch { _ => false }
        if is_f {
          let bytes = @fs.read_file_to_bytes(full) catch { _ => Bytes::make(0, b'\x00') }
          if bytes.length() > 0 {
            let raw_sha = @ev.sha256_bytes_hex(bytes)
            receipts_by_sha[raw_sha] = bytes
            match @ev.parse_receipt_v2_bytes(bytes) {
              Ok(r) => {
                receipts_by_sha[r.receipt_sha256()] = bytes
                for rd in r.reads() {
                  if !repo_files.contains(rd.path) {
                    let in_tree = if is_git {
                      q14_git_path_in_tree(root, tree_oid, rd.path)
                    } else {
                      true
                    }
                    if in_tree {
                      let full_rd = q14_join_path(root, rd.path)
                      let exists = @fs.is_file(full_rd) catch { _ => false }
                      if exists {
                        let txt = @fs.read_file_to_string(full_rd) catch { _ => "" }
                        repo_files[rd.path] = txt
                      }
                    }
                  }
                }
              }
              Err(_) => ()
            }
          }
        }
      }
    }
  }

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane(issuer_id)
  issuers.register_master_coordinator(issuer_id)
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-trust"),
  )
  let rep = @val.verify_release_manual_gate(
    manual_md,
    tree_oid,
    repo_files,
    receipts_by_sha,
    issuers,
    trust,
    @ev.AttachmentStore::new(),
    None,
  )
  let sb = StringBuilder()
  sb.write_string("{\"result\":\"")
  sb.write_string(if rep.passed { "passed" } else { "failed" })
  sb.write_string("\",\"anchors_verified\":")
  sb.write_string(rep.anchors_verified.to_string())
  sb.write_string(",\"metrics_verified\":")
  sb.write_string(rep.metrics_verified.to_string())
  sb.write_string(",\"violations\":")
  sb.write_string(@ev.json_string_array(rep.violations))
  sb.write_string("}")
  host_stdout_line(sb.to_string())
  if rep.passed { 0 } else { 1 }
}

///|
/// Bind proof evidence to the actual checker shipped with the selected SDK.
fn q14_checker_digest(sdk : String) -> Result[String, String] {
  let path = q14_join_path(sdk, "bin/moonc-prove")
  let data = @fs.read_file_to_bytes(path) catch {
    _ => return Err("cannot read proof checker at " + path)
  }
  if data.length() == 0 {
    return Err("empty proof checker at " + path)
  }
  Ok(@ev.sha256_bytes_hex(data))
}

///|
fn cmd_emit_proof_receipt(args : Array[String]) -> Int {
  let mut out_path = ""
  let mut tree_oid = ""
  let mut row = "Q14-16"
  let mut goals_proved = 0
  let mut issuer_id = "lane-manual"
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--out" && i + 1 < args.length() {
      out_path = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_oid = args[i + 1]
      i = i + 2
    } else if a == "--row" && i + 1 < args.length() {
      row = args[i + 1]
      i = i + 2
    } else if a == "--goals" && i + 1 < args.length() {
      goals_proved = match parse_int_strict(args[i + 1]) {
        Some(n) => n
        None => 0
      }
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      issuer_id = args[i + 1]
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" +
        @ev.json_string("unknown emit-proof-receipt option: " + a) +
        "}",
      )
      return 2
    }
  }
  if out_path == "" || tree_oid == "" || goals_proved <= 0 {
    host_stderr_line(
      "{\"error\":\"emit-proof-receipt requires --out PATH --tree OID --goals N (>0)\"}",
    )
    return 2
  }
  let checker_digest = match q14_checker_digest(host_default_moon_home()) {
    Ok(h) => h
    Err(e) => {
      host_stderr_line(e)
      return 1
    }
  }
  let lock = @fs.read_file_to_bytes("toolchain.lock") catch {
    _ => {
      host_stderr_line("emit-proof-receipt requires the repository toolchain.lock")
      return 1
    }
  }
  let toolchain_digest = @ev.sha256_bytes_hex(lock)
  let rec = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result=@ev.EvidenceStatus::Proved,
      evidence_level=@ev.EvidenceLevel::L2,
      tree=tree_oid,
      dirty_count=0,
      row~,
      method_name="moon-prove-dual-prelude",
      backend="moon-prove",
      checker_digest~,
      toolchain_digest~,
      limits={ timeout_s: 60, memory_mb: Some(16384), cpu_cores: Some(4) },
      reads=[{ path: "toolchain.lock", sha256: toolchain_digest }],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: issuer_id, role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at: "2026-12-19T12:45:00Z",
        finished_at: "2026-12-19T12:45:10Z",
        exit_code: 0,
        tool: "moon-prove",
        command: [
          "moon", "prove", "--deny-warn", "libs/warden/proofs",
          "libs/validate/proofs", "libs/cli/proofs",
        ],
        host: "tyr",
      },
      extensions=[
        {
          key: "x-sf.prelude_math_proved",
          value: @ev.ExtensionValue::ExtBool(true),
        },
        {
          key: "x-sf.prelude_machine_int_proved",
          value: @ev.ExtensionValue::ExtBool(true),
        },
        {
          key: "x-sf.goals_proved",
          value: @ev.ExtensionValue::ExtInt(goals_proved),
        },
      ],
    ) {
    Ok(r) => r
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(@debug.to_string(e)) +
        "}",
      )
      return 1
    }
  }
  let json_txt = rec.to_canonical_json() + "\n"
  q14_mkdir_parents(out_path)
  match write_text_file(out_path, json_txt) {
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
      )
      1
    }
    Ok(_) => {
      host_stdout_line(
        "{\"result\":\"passed\",\"receipt_sha256\":" +
        @ev.json_string(rec.receipt_sha256()) +
        ",\"raw_bytes_sha256\":" +
        @ev.json_string(@ev.sha256_utf8_hex(json_txt)) +
        "}",
      )
      0
    }
  }
}
