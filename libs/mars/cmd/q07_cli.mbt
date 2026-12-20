///|
/// Native CLI subcommands for T11 (`Q07-01`..`Q07-09`):
/// - `check-contract-ir`: validates `silverfire-contract-ir/1` ContractRowIR JSON
///   (rejecting WhyML `whyml-contract-row-forbidden`, 40/64-zero placeholder tree OIDs,
///   missing identity/semantic fields, tampered digests, BodyDigest caller citations,
///   and dropped translation checks), parses real MoonBit/Jasmin source files through
///   `Q07LanguageAdapterRegistry`, verifies v1.0.0 release adapters (`Q07-03`), and
///   audits pure-MoonBit control-plane directories (`Q07-01`).
/// - `project-contract-goal`: projects a validated `ContractRowIR` (from `--row` or
///   live parsed `--source`) into a backend-specific `ProjectedProverGoal` (`lean4`,
///   `moon_prove`, `easycrypt`, `quint`, `veil`, `mars`, `cbmc`), verifies its attached
///   per-definition `DefinitionTranslationCheck` fail-closed, and emits canonical JSON.
///
/// Enforces Wave-2-r3 live git workspace binding (`mars_resolve_live_git_workspace`):
/// resolves live `git rev-parse HEAD^{tree}` and `git status --porcelain` and rejects
/// zero-placeholder tree OIDs or contradictory `--tree` / `--dirty-count` overrides.

///|
/// Canonicalize a source path relative to `repo_root` when the resolved real
/// path lies inside `repo_root`, so in-repo files (e.g.
/// `../crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz`) bind to their exact
/// repository-relative path (`libs/crypto_jasmin/jazz/x86_64/secp256k1_fp.jazz`)
/// while files outside the repository keep their distinct path and cannot spoof
/// manifest `jasmin_source` entries (`W3-07`).
fn q07_cli_canonical_source_path(
  repo_root : String,
  source_path : String,
) -> String {
  let real_root = host_realpath(repo_root)
  let real_src = host_realpath(source_path)
  if real_root != "" && real_src != "" {
    let prefix = if real_root.has_suffix("/") {
      real_root
    } else {
      real_root + "/"
    }
    if real_src.has_prefix(prefix) {
      return real_src[prefix.length():real_src.length()].to_owned()
    }
  }
  source_path
}

///|
fn q07_cli_join_path(dir : String, child : String) -> String {
  if dir == "" || dir == "." {
    child
  } else if dir.has_suffix("/") {
    dir + child
  } else {
    dir + "/" + child
  }
}

///|
fn q07_cli_collect_files_rec(
  abs_root : String,
  rel_dir : String,
  out : Array[(String, String)],
) -> Unit {
  let abs_dir = q07_cli_join_path(abs_root, rel_dir)
  let entries = @fs.read_dir(abs_dir) catch { _ => return }
  let sorted : Array[String] = []
  for name in entries {
    sorted.push(name)
  }
  sorted.sort()
  for name in sorted {
    if name == "_build" ||
      name == ".mooncakes" ||
      name == ".git" ||
      name == ".lake" ||
      name == "target" {
      continue
    }
    let rel_path = q07_cli_join_path(rel_dir, name)
    let abs_path = q07_cli_join_path(abs_root, rel_path)
    let is_d = @fs.is_dir(abs_path) catch { _ => false }
    if is_d {
      q07_cli_collect_files_rec(abs_root, rel_path, out)
    } else {
      let content = if name == "moon.mod" || name == "moon.pkg" {
        @fs.read_file_to_string(abs_path) catch {
          _ => ""
        }
      } else {
        ""
      }
      out.push((rel_path, content))
    }
  }
}

///|
fn q07_cli_resolve_and_verify_git(
  path_hint : String,
  tree_override : String,
  dirty_override : Int?,
  require_clean : Bool,
) -> Result[(String, String, Int), String] {
  if tree_override != "" && !mars_is_valid_nonzero_tree_oid(tree_override) {
    return Err(
      "invalid-tree-oid: --tree '" +
      tree_override +
      "' is malformed or an all-zero placeholder OID",
    )
  }
  let (repo_root, live_tree, live_dirty, _) = match
    mars_resolve_live_git_workspace(path_hint) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tree_override != "" && tree_override != live_tree {
    return Err(
      "tree-oid-mismatch: --tree '" +
      tree_override +
      "' contradicts live git HEAD^{tree} '" +
      live_tree +
      "'",
    )
  }
  match dirty_override {
    Some(d) =>
      if d != live_dirty {
        return Err(
          "dirty-count-mismatch: --dirty-count " +
          d.to_string() +
          " contradicts live git status --porcelain count " +
          live_dirty.to_string(),
        )
      }
    None => ()
  }
  if require_clean && live_dirty > 0 {
    return Err(
      "dirty-tree-forbidden: live git workspace has " +
      live_dirty.to_string() +
      " dirty path(s)",
    )
  }
  Ok((repo_root, live_tree, live_dirty))
}

///|
fn q07_cli_json_str_arr(items : Array[String]) -> String {
  let sb = StringBuilder(capacity=128)
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(t10_json_escape(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
/// W3-08: Resolve a source path strictly inside the active git repository
/// (`realpath(live_root) + "/"`), verify it is tracked in BOTH the git index
/// (`git ls-files --error-unmatch`) AND the committed HEAD tree
/// (`git cat-file -e HEAD:<rel>`), and read its bytes directly from the active
/// git tree (`git cat-file blob HEAD:<rel>`).
/// Blocks `/proc/self/fd/*`, `/dev/fd/*`, `/tmp/*`, escaping symlinks
/// (`Q07[source-outside-repo]`), and untracked files (`Q07[source-untracked-in-tree]`).
fn q07_cli_resolve_tracked_repo_source(
  live_root : String,
  source_path : String,
) -> Result[(String, String), String] {
  let raw_src = trim_str(source_path)
  if raw_src == "" ||
    raw_src.has_prefix("/proc/") ||
    raw_src.has_prefix("/dev/fd/") ||
    raw_src == "/dev/stdin" {
    return Err(
      "Q07[source-outside-repo]: source '" +
      source_path +
      "' is a pseudo-fd or empty path outside active repository '" +
      live_root +
      "'",
    )
  }
  let real_root = host_realpath(live_root)
  let real_src = host_realpath(raw_src)
  if real_root == "" || real_src == "" {
    return Err(
      "Q07[source-outside-repo]: source '" +
      source_path +
      "' cannot be resolved inside active repository '" +
      live_root +
      "'",
    )
  }
  let prefix = if real_root.has_suffix("/") {
    real_root
  } else {
    real_root + "/"
  }
  if !real_src.has_prefix(prefix) {
    return Err(
      "Q07[source-outside-repo]: source '" +
      source_path +
      "' (resolved '" +
      real_src +
      "') is outside active repository '" +
      real_root +
      "'",
    )
  }
  let rel_path = real_src[prefix.length():real_src.length()].to_owned()
  if rel_path == "" ||
    rel_path.has_prefix("/") ||
    rel_path.contains("..") ||
    rel_path == ".git" ||
    rel_path.has_prefix(".git/") {
    return Err(
      "Q07[source-outside-repo]: invalid repository-relative source path '" +
      rel_path +
      "'",
    )
  }
  let (rc_ls, _, _) = run_capture(
    ["git", "-C", real_root, "ls-files", "--error-unmatch", "--", rel_path],
    "",
    [],
  )
  if rc_ls != 0 {
    return Err(
      "Q07[source-untracked-in-tree]: source '" +
      rel_path +
      "' is not tracked in git index of '" +
      real_root +
      "'",
    )
  }
  let (rc_cat, _, _) = run_capture(
    ["git", "-C", real_root, "cat-file", "-e", "HEAD:" + rel_path],
    "",
    [],
  )
  if rc_cat != 0 {
    return Err(
      "Q07[source-untracked-in-tree]: source '" +
      rel_path +
      "' is not present in HEAD tree of '" +
      real_root +
      "'",
    )
  }
  let (rc_blob, blob_bytes, blob_err) = run_capture(
    ["git", "-C", real_root, "cat-file", "blob", "HEAD:" + rel_path],
    "",
    [],
  )
  if rc_blob != 0 {
    return Err(
      "Q07[source-untracked-in-tree]: failed reading HEAD:" +
      rel_path +
      ": " +
      trim_str(blob_err),
    )
  }
  Ok((rel_path, bytes_to_string_lossy(blob_bytes)))
}

///|
fn q07_cli_resolve_git_for_source(
  repo_root_arg : String,
  source_path : String,
  tree_override : String,
  dirty_override : Int?,
  require_clean : Bool,
) -> Result[(String, String, Int), String] {
  if repo_root_arg != "" {
    return q07_cli_resolve_and_verify_git(
      repo_root_arg, tree_override, dirty_override, require_clean,
    )
  }
  match
    q07_cli_resolve_and_verify_git(
      source_path, tree_override, dirty_override, require_clean,
    ) {
    Ok(v) => Ok(v)
    Err(_) =>
      q07_cli_resolve_and_verify_git(
        ".", tree_override, dirty_override, require_clean,
      )
  }
}

///|
fn q07_cli_error_json(
  cmd : String,
  code : String,
  detail : String,
) -> String {
  "{\"command\":" +
  t10_json_escape(cmd) +
  ",\"ok\":false,\"release_eligible\":false,\"verdict\":\"failed\",\"error_code\":" +
  t10_json_escape(code) +
  ",\"reasons\":[" +
  t10_json_escape(detail) +
  "]}"
}

///|
fn q07_cli_parse_body_digest_pair(raw : String) -> (String, String)? {
  let mut eq_idx = -1
  for i = 0; i < raw.length(); i = i + 1 {
    if raw.code_unit_at(i).to_int() == 0x3D {
      eq_idx = i
      break
    }
  }
  if eq_idx <= 0 || eq_idx + 1 >= raw.length() {
    return None
  }
  let k = trim_str(raw[0:eq_idx].to_owned())
  let v = trim_str(raw[eq_idx + 1:raw.length()].to_owned())
  if k == "" || v == "" {
    None
  } else {
    Some((k, v))
  }
}

///|
/// W3-08: Verify a `Q07ContractRowIR` against its live declaration in the active
/// repository (`--source` if supplied, otherwise `<live_root>/<row.module_path>`).
/// Fails closed with `Q07[missing-live-declaration]` if the file is missing,
/// outside the repository, empty, or does not contain the symbol, and with
/// `Q07[source-declaration-mismatch]` if digests or signature contradict the live source.
fn q07_cli_verify_row_against_live_source(
  live_root : String,
  live_tree : String,
  row : @checker.Q07ContractRowIR,
  explicit_source_path : String,
  explicit_lang : String,
  explicit_ffi_path : String,
) -> Result[Unit, String] {
  let (canon_src, src_text) = if explicit_source_path != "" {
    match q07_cli_resolve_tracked_repo_source(live_root, explicit_source_path) {
      Err(e) => return Err(e)
      Ok((rel_path, head_text)) => {
        let row_mp = trim_str(row.module_path)
        if row_mp == "" || rel_path != row_mp {
          return Err(
            "Q07[source-declaration-mismatch]: --source '" +
            rel_path +
            "' does not match row module_path '" +
            row.module_path +
            "'",
          )
        }
        (rel_path, head_text)
      }
    }
  } else {
    let mp = trim_str(row.module_path)
    if mp == "" || mp.has_prefix("/") || mp.contains("..") {
      return Err(
        "Q07[missing-live-declaration]: row '" +
        row.id +
        "' has missing or non-repository module_path '" +
        row.module_path +
        "'",
      )
    }
    let joined = q07_cli_join_path(live_root, mp)
    let exists = @fs.is_file(joined) catch { _ => false }
    if !exists {
      return Err(
        "Q07[missing-live-declaration]: live source '" +
        joined +
        "' not found in active repository for row '" +
        row.id +
        "'",
      )
    }
    match q07_cli_resolve_tracked_repo_source(live_root, joined) {
      Err(e) => return Err(e)
      Ok((rel_path, head_text)) => (rel_path, head_text)
    }
  }
  if trim_str(src_text) == "" {
    return Err(
      "Q07[missing-live-declaration]: live source '" +
      canon_src +
      "' is empty for row '" +
      row.id +
      "'",
    )
  }
  let lang = if explicit_lang != "" { explicit_lang } else { row.target }
  let ffi_json = if explicit_ffi_path != "" {
    @fs.read_file_to_string(explicit_ffi_path) catch {
      _ =>
        return Err(
          "Q07[missing-live-declaration]: cannot read --ffi-contracts '" +
          explicit_ffi_path +
          "'",
        )
    }
  } else if lang == "jasmin" {
    let default_ffi = q07_cli_join_path(
      live_root, "libs/crypto_jasmin/ffi_contracts.json",
    )
    let has_ffi = @fs.is_file(default_ffi) catch { _ => false }
    if has_ffi {
      @fs.read_file_to_string(default_ffi) catch { _ => "" }
    } else {
      ""
    }
  } else {
    ""
  }
  let reg = match
    @checker.q07_default_release_language_adapter_registry(
      ffi_contracts_json=ffi_json,
    ) {
    Ok(r) => r
    Err(e) => return Err("source-adapter-error: " + e.to_string())
  }
  let parsed_rows = match
    reg.parse_contract_rows(lang, canon_src, src_text, live_tree) {
    Ok(rs) => rs
    Err(e) => return Err("source-parse-error: " + e.to_string())
  }
  let mut found_match : @checker.Q07ContractRowIR? = None
  for pr in parsed_rows {
    if pr.id == row.id && pr.symbol == row.symbol {
      found_match = Some(pr)
      break
    }
  }
  if found_match is None {
    for pr in parsed_rows {
      if pr.id == row.id || pr.symbol == row.symbol {
        found_match = Some(pr)
        break
      }
    }
  }
  match found_match {
    None =>
      Err(
        "Q07[missing-live-declaration]: row '" +
        row.id +
        "' symbol '" +
        row.symbol +
        "' not found in live source '" +
        canon_src +
        "'",
      )
    Some(pr) =>
      if pr.id != row.id ||
        pr.symbol != row.symbol ||
        pr.module_path != row.module_path ||
        pr.interface_digest != row.interface_digest ||
        pr.contract_digest != row.contract_digest ||
        pr.source_digest != row.source_digest ||
        pr.signature != row.signature {
        Err(
          "Q07[source-declaration-mismatch]: row '" +
          row.id +
          "' contradicts independently parsed live declaration from '" +
          canon_src +
          "'",
        )
      } else {
        Ok(())
      }
  }
}

///|
fn exec_check_contract_ir(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 check-contract-ir (--row <row.json> [--callee <callee.json>]... [--body-digest <id=64hex>]... [--projected <goal.json>] [--require-translation-check] [--offline-structural-only] | --source <file.mbt|.jazz> --language <moonbit|jasmin> [--ffi-contracts <json>] [--emit-out <path>] | --check-release-adapters [--ffi-contracts <json>] | --check-control-plane --repo-root <dir> --module <rel_dir>...) [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]"
  let mut row_path = ""
  let callee_paths : Array[String] = []
  let body_digest_pairs : Array[String] = []
  let mut projected_path = ""
  let mut require_translation_check = false
  let mut offline_structural_only = false
  let mut source_path = ""
  let mut language = ""
  let mut ffi_contracts_path = ""
  let mut emit_out_path = ""
  let mut check_release_adapters = false
  let mut check_control_plane = false
  let mut repo_root_arg = ""
  let cp_modules : Array[String] = []
  let mut tree_override = ""
  let mut dirty_override : Int? = None
  let mut require_clean = false
  let mut json_mode = true

  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--row" && i + 1 < args.length() {
      row_path = args[i + 1]
      i = i + 2
    } else if a == "--callee" && i + 1 < args.length() {
      callee_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--body-digest" && i + 1 < args.length() {
      body_digest_pairs.push(args[i + 1])
      i = i + 2
    } else if a == "--projected" && i + 1 < args.length() {
      projected_path = args[i + 1]
      i = i + 2
    } else if a == "--require-translation-check" {
      require_translation_check = true
      i = i + 1
    } else if a == "--offline-structural-only" {
      offline_structural_only = true
      i = i + 1
    } else if a == "--source" && i + 1 < args.length() {
      source_path = args[i + 1]
      i = i + 2
    } else if a == "--language" && i + 1 < args.length() {
      language = args[i + 1]
      i = i + 2
    } else if a == "--ffi-contracts" && i + 1 < args.length() {
      ffi_contracts_path = args[i + 1]
      i = i + 2
    } else if (a == "--emit-out" || a == "--output" || a == "-o") &&
      i + 1 < args.length() {
      emit_out_path = args[i + 1]
      i = i + 2
    } else if a == "--check-release-adapters" {
      check_release_adapters = true
      i = i + 1
    } else if a == "--check-control-plane" {
      check_control_plane = true
      i = i + 1
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root_arg = args[i + 1]
      i = i + 2
    } else if a == "--module" && i + 1 < args.length() {
      cp_modules.push(args[i + 1])
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--dirty-count" && i + 1 < args.length() {
      match t10_parse_nonneg_int(args[i + 1]) {
        Some(n) => dirty_override = Some(n)
        None => return (2, "error: --dirty-count must be a non-negative integer")
      }
      i = i + 2
    } else if a == "--require-clean" {
      require_clean = true
      i = i + 1
    } else if a == "--offline-structural-only" {
      offline_structural_only = true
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
        return (2, "error: --format must be 'json' or 'text'")
      }
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (0, usage)
    } else {
      return (2, "error: unknown or incomplete flag '" + a + "' for check-contract-ir")
    }
  }

  // Always reject 40/64-zero placeholder or malformed --tree immediately
  if tree_override != "" && !mars_is_valid_nonzero_tree_oid(tree_override) {
    let msg = "invalid-tree-oid: --tree '" +
      tree_override +
      "' is malformed or an all-zero placeholder OID"
    return (
      2,
      if json_mode {
        q07_cli_error_json("check-contract-ir", "invalid-tree-oid", msg)
      } else {
        "verdict: failed\n" + msg
      },
    )
  }

  // Mode 1: Q07-01 Pure MoonBit control-plane scan
  if check_control_plane {
    if repo_root_arg == "" || cp_modules.is_empty() {
      return (
        2,
        "error: --check-control-plane requires --repo-root <dir> and at least one --module <rel_dir>",
      )
    }
    let (live_root, live_tree, live_dirty) = match
      q07_cli_resolve_and_verify_git(
        repo_root_arg, tree_override, dirty_override, require_clean,
      ) {
      Ok(v) => v
      Err(e) =>
        return (
          2,
          if json_mode {
            q07_cli_error_json("check-contract-ir", "git-workspace-error", e)
          } else {
            "verdict: failed\n" + e
          },
        )
    }
    let abs_root = host_realpath(repo_root_arg)
    let _ = live_root
    let collected : Array[(String, String)] = []
    for m in cp_modules {
      q07_cli_collect_files_rec(abs_root, m, collected)
    }
    let rep = @checker.q07_check_control_plane_moonbit_only(collected, cp_modules)
    let ok = rep.verdict == @checker.Passed
    let out = if json_mode {
      "{\"command\":\"check-contract-ir\",\"mode\":\"control-plane\",\"ok\":" +
      (if ok { "true" } else { "false" }) +
      ",\"verdict\":" +
      t10_json_escape(rep.verdict.to_wire_string()) +
      ",\"tree_oid\":" +
      t10_json_escape(live_tree) +
      ",\"dirty_count\":" +
      live_dirty.to_string() +
      ",\"checked_modules\":" +
      q07_cli_json_str_arr(rep.checked_modules) +
      ",\"violations\":" +
      q07_cli_json_str_arr(rep.violations) +
      "}"
    } else {
      "mode: control-plane\nverdict: " +
      rep.verdict.to_wire_string() +
      "\ntree_oid: " +
      live_tree +
      "\nviolations: " +
      rep.violations.length().to_string()
    }
    return (if ok { 0 } else { 1 }, out)
  }

  // Load optional ffi_contracts.json
  let ffi_json = if ffi_contracts_path != "" {
    @fs.read_file_to_string(ffi_contracts_path) catch {
      _ =>
        return (
          2,
          if json_mode {
            q07_cli_error_json(
              "check-contract-ir",
              "io-error",
              "cannot read --ffi-contracts '" + ffi_contracts_path + "'",
            )
          } else {
            "error: cannot read --ffi-contracts '" + ffi_contracts_path + "'"
          },
        )
    }
  } else {
    ""
  }

  // Mode 2: Q07-03 Release adapter verification
  if check_release_adapters {
    let reg = match
      @checker.q07_default_release_language_adapter_registry(
        ffi_contracts_json=ffi_json,
      ) {
      Ok(r) => r
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("check-contract-ir", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
    let rel = @checker.q07_verify_release_adapters(reg)
    let ok = rel.verdict == @checker.Passed
    let out = if json_mode {
      "{\"command\":\"check-contract-ir\",\"mode\":\"release-adapters\",\"ok\":" +
      (if ok { "true" } else { "false" }) +
      ",\"verdict\":" +
      t10_json_escape(rel.verdict.to_wire_string()) +
      ",\"has_moonbit\":" +
      (if rel.has_moonbit { "true" } else { "false" }) +
      ",\"moonbit_self_check_ok\":" +
      (if rel.moonbit_self_check_ok { "true" } else { "false" }) +
      ",\"has_jasmin\":" +
      (if rel.has_jasmin { "true" } else { "false" }) +
      ",\"jasmin_self_check_ok\":" +
      (if rel.jasmin_self_check_ok { "true" } else { "false" }) +
      ",\"reasons\":" +
      q07_cli_json_str_arr(rel.reasons) +
      "}"
    } else {
      "mode: release-adapters\nverdict: " + rel.verdict.to_wire_string()
    }
    return (if ok { 0 } else { 1 }, out)
  }

  // Mode 3: Parse real source file through LanguageAdapterRegistry (Q07-02/03/04/05/09, W3-08)
  if source_path != "" && row_path == "" {
    if language == "" {
      return (2, "error: --source requires --language <moonbit|jasmin>")
    }
    let (live_root, live_tree, live_dirty, canon_source_path, src_text) = if !offline_structural_only {
      let (lr, lt, ld) = match
        q07_cli_resolve_git_for_source(
          repo_root_arg, source_path, tree_override, dirty_override, require_clean,
        ) {
        Ok(v) => v
        Err(e) =>
          return (
            2,
            if json_mode {
              q07_cli_error_json("check-contract-ir", "git-workspace-error", e)
            } else {
              "verdict: failed\n" + e
            },
          )
      }
      let (rel_path, head_text) = match
        q07_cli_resolve_tracked_repo_source(lr, source_path) {
        Ok(v) => v
        Err(e) => {
          let err_code = if e.contains("source-outside-repo") {
            "source-outside-repo"
          } else {
            "source-untracked-in-tree"
          }
          return (
            1,
            if json_mode {
              q07_cli_error_json("check-contract-ir", err_code, e)
            } else {
              "verdict: failed\n" + e
            },
          )
        }
      }
      (lr, lt, ld, rel_path, head_text)
    } else {
      let (lr, lt, ld) = match
        q07_cli_resolve_git_for_source(
          repo_root_arg, source_path, tree_override, dirty_override, false,
        ) {
        Ok(v) => v
        Err(e) =>
          if tree_override != "" && mars_is_valid_nonzero_tree_oid(tree_override) {
            ("", tree_override, dirty_override.unwrap_or(0))
          } else {
            return (
              2,
              if json_mode {
                q07_cli_error_json("check-contract-ir", "git-workspace-error", e)
              } else {
                "verdict: failed\n" + e
              },
            )
          }
      }
      let canon_p = if lr != "" {
        q07_cli_canonical_source_path(lr, source_path)
      } else {
        source_path
      }
      let raw_s = @fs.read_file_to_string(source_path) catch {
        _ =>
          return (
            2,
            if json_mode {
              q07_cli_error_json(
                "check-contract-ir",
                "io-error",
                "cannot read --source '" + source_path + "'",
              )
            } else {
              "error: cannot read --source '" + source_path + "'"
            },
          )
      }
      (lr, lt, ld, canon_p, raw_s)
    }
    ignore(live_root)
    let reg = match
      @checker.q07_default_release_language_adapter_registry(
        ffi_contracts_json=ffi_json,
      ) {
      Ok(r) => r
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("check-contract-ir", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
    let rows = match
      reg.parse_contract_rows(language, canon_source_path, src_text, live_tree) {
      Ok(rs) => rs
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("check-contract-ir", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
    if rows.is_empty() {
      let msg = "adapter '" +
        language +
        "' extracted zero contract rows from '" +
        source_path +
        "'"
      return (
        1,
        if json_mode {
          q07_cli_error_json("check-contract-ir", "no-contract-rows", msg)
        } else {
          "verdict: failed\n" + msg
        },
      )
    }
    if emit_out_path != "" {
      let emit_body = if rows.length() == 1 {
        rows[0].to_canonical_json()
      } else {
        let sb = StringBuilder(capacity=1024)
        sb.write_char('[')
        for idx = 0; idx < rows.length(); idx = idx + 1 {
          if idx > 0 {
            sb.write_char(',')
          }
          sb.write_string(rows[idx].to_canonical_json())
        }
        sb.write_char(']')
        sb.to_string()
      }
      @fs.write_string_to_file(emit_out_path, emit_body) catch {
        _ => return (2, "error: cannot write --emit-out '" + emit_out_path + "'")
      }
    }
    let mode_name = if offline_structural_only {
      "offline-structural-only"
    } else {
      "source"
    }
    let rel_elig = !offline_structural_only
    let out = if json_mode {
      let sb = StringBuilder(capacity=1024)
      sb.write_string("{\"command\":\"check-contract-ir\",\"mode\":")
      sb.write_string(t10_json_escape(mode_name))
      sb.write_string(",\"ok\":true,\"release_eligible\":")
      sb.write_string(if rel_elig { "true" } else { "false" })
      sb.write_string(",\"verdict\":\"passed\",\"language\":")
      sb.write_string(t10_json_escape(language))
      sb.write_string(",\"tree_oid\":")
      sb.write_string(t10_json_escape(live_tree))
      sb.write_string(",\"dirty_count\":")
      sb.write_string(live_dirty.to_string())
      sb.write_string(",\"row_count\":")
      sb.write_string(rows.length().to_string())
      sb.write_string(",\"rows\":[")
      for idx = 0; idx < rows.length(); idx = idx + 1 {
        if idx > 0 {
          sb.write_char(',')
        }
        sb.write_string(rows[idx].to_canonical_json())
      }
      sb.write_string("]}")
      sb.to_string()
    } else {
      "mode: " +
      mode_name +
      "\nrelease_eligible: " +
      (if rel_elig { "true" } else { "false" }) +
      "\nverdict: passed\nlanguage: " +
      language +
      "\ntree_oid: " +
      live_tree +
      "\nrow_count: " +
      rows.length().to_string()
    }
    return (0, out)
  }

  // Mode 4: Validate ContractRowIR JSON (+ default live git tree & live declaration binding,
  // or explicit non-release-eligible --offline-structural-only mode; W3-08)
  if row_path == "" {
    return (2, usage)
  }
  let resolved_git : (String, String, Int)? = if !offline_structural_only {
    let hint_dir = if repo_root_arg != "" { repo_root_arg } else { "." }
    match
      q07_cli_resolve_and_verify_git(
        hint_dir, tree_override, dirty_override, require_clean,
      ) {
      Ok(v) => Some(v)
      Err(e) =>
        return (
          2,
          if json_mode {
            q07_cli_error_json("check-contract-ir", "git-workspace-error", e)
          } else {
            "verdict: failed\n" + e
          },
        )
    }
  } else {
    None
  }
  let raw_row = @fs.read_file_to_string(row_path) catch {
    _ =>
      return (
        2,
        if json_mode {
          q07_cli_error_json(
            "check-contract-ir",
            "io-error",
            "cannot read --row '" + row_path + "'",
          )
        } else {
          "error: cannot read --row '" + row_path + "'"
        },
      )
  }
  let row = if require_translation_check {
    match @checker.q07_validate_prover_intake_payload(raw_row) {
      Ok(r) => r
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("check-contract-ir", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
  } else {
    match @checker.q07_parse_contract_row_ir_json(raw_row) {
      Ok(r) => r
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("check-contract-ir", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
  }

  let reasons : Array[String] = []
  let mut all_ok = true
  // W3-08: In default live mode, strictly bind row.tree_oid to resolved live git
  // HEAD^{tree} AND compare row against the live repository declaration!
  match resolved_git {
    Some((live_root, live_tree, _)) => {
      if row.tree_oid != live_tree {
        all_ok = false
        reasons.push(
          "Q07[tree-oid-mismatch]: row '" +
          row.id +
          "' tree_oid '" +
          row.tree_oid +
          "' does not match resolved git HEAD^{tree} '" +
          live_tree +
          "'",
        )
      }
      match
        q07_cli_verify_row_against_live_source(
          live_root, live_tree, row, source_path, language, ffi_contracts_path,
        ) {
        Ok(_) => ()
        Err(msg) => {
          all_ok = false
          reasons.push(msg)
        }
      }
    }
    None => ()
  }
  let mut translation_checked = false
  if projected_path != "" {
    let raw_proj = @fs.read_file_to_string(projected_path) catch {
      _ =>
        return (
          2,
          if json_mode {
            q07_cli_error_json(
              "check-contract-ir",
              "io-error",
              "cannot read --projected '" + projected_path + "'",
            )
          } else {
            "error: cannot read --projected '" + projected_path + "'"
          },
        )
    }
    let goal = match @checker.q07_parse_projected_prover_goal_json(raw_proj) {
      Ok(g) => g
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("check-contract-ir", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
    let tr = @checker.q07_verify_definition_translation(row, goal)
    translation_checked = true
    match resolved_git {
      Some((_, live_tree, _)) =>
        if goal.tree_oid != live_tree {
          all_ok = false
          reasons.push(
            "Q07[tree-oid-mismatch]: projected goal tree_oid '" +
            goal.tree_oid +
            "' does not match resolved git HEAD^{tree} '" +
            live_tree +
            "'",
          )
        }
      None => ()
    }
    if tr.verdict != @checker.Passed {
      all_ok = false
      for r in tr.reasons {
        reasons.push(r)
      }
    }
  }

  let mut binding_checked = false
  let mut bound_count = 0
  if !callee_paths.is_empty() ||
    !row.dependencies.is_empty() ||
    !row.uses.is_empty() ||
    !row.uses_any.is_empty() {
    let callees : Array[@checker.Q07ContractRowIR] = []
    for cp in callee_paths {
      let craw = @fs.read_file_to_string(cp) catch {
        _ =>
          return (
            2,
            if json_mode {
              q07_cli_error_json(
                "check-contract-ir",
                "io-error",
                "cannot read --callee '" + cp + "'",
              )
            } else {
              "error: cannot read --callee '" + cp + "'"
            },
          )
      }
      match @checker.q07_parse_contract_row_ir_json(craw) {
        Ok(c) => {
          match resolved_git {
            Some((live_root, live_tree, _)) => {
              if c.tree_oid != live_tree {
                all_ok = false
                reasons.push(
                  "Q07[tree-oid-mismatch]: callee '" +
                  c.id +
                  "' tree_oid '" +
                  c.tree_oid +
                  "' does not match resolved git HEAD^{tree} '" +
                  live_tree +
                  "'",
                )
              }
              match
                q07_cli_verify_row_against_live_source(
                  live_root, live_tree, c, "", "", ffi_contracts_path,
                ) {
                Ok(_) => ()
                Err(msg) => {
                  all_ok = false
                  reasons.push(msg)
                }
              }
            }
            None => ()
          }
          callees.push(c)
        }
        Err(e) =>
          return (
            1,
            if json_mode {
              q07_cli_error_json("check-contract-ir", e.code(), e.to_string())
            } else {
              "verdict: failed\n" + e.to_string()
            },
          )
      }
    }
    let known_bodies : Map[String, String] = Map([])
    for pair_str in body_digest_pairs {
      match q07_cli_parse_body_digest_pair(pair_str) {
        Some((k, v)) => known_bodies[k] = v
        None =>
          return (
            2,
            "error: --body-digest must have form '<callee_row_id>=<64-hex-sha256>'",
          )
      }
    }
    let bres = @checker.q07_bind_caller_to_interface_digest(
      row,
      callees,
      known_body_digests=known_bodies,
    )
    binding_checked = true
    bound_count = bres.bound_count
    if bres.verdict != @checker.Passed {
      all_ok = false
      for r in bres.reasons {
        reasons.push(r)
      }
    }
  }

  let verdict = if all_ok { "passed" } else { "failed" }
  let mode_str = if offline_structural_only {
    "offline-structural-only"
  } else {
    "row"
  }
  let release_eligible = !offline_structural_only && all_ok
  let out = if json_mode {
    "{\"command\":\"check-contract-ir\",\"mode\":" +
    t10_json_escape(mode_str) +
    ",\"release_eligible\":" +
    (if release_eligible { "true" } else { "false" }) +
    ",\"ok\":" +
    (if all_ok { "true" } else { "false" }) +
    ",\"verdict\":" +
    t10_json_escape(verdict) +
    ",\"row_id\":" +
    t10_json_escape(row.id) +
    ",\"target\":" +
    t10_json_escape(row.target) +
    ",\"interface_digest\":" +
    t10_json_escape(row.interface_digest) +
    ",\"contract_digest\":" +
    t10_json_escape(row.contract_digest) +
    ",\"tree_oid\":" +
    t10_json_escape(row.tree_oid) +
    ",\"translation_checked\":" +
    (if translation_checked { "true" } else { "false" }) +
    ",\"binding_checked\":" +
    (if binding_checked { "true" } else { "false" }) +
    ",\"bound_count\":" +
    bound_count.to_string() +
    ",\"reasons\":" +
    q07_cli_json_str_arr(reasons) +
    "}"
  } else {
    "mode: " +
    mode_str +
    "\nrelease_eligible: " +
    (if release_eligible { "true" } else { "false" }) +
    "\nverdict: " +
    verdict +
    "\nrow_id: " +
    row.id +
    "\ncontract_digest: " +
    row.contract_digest
  }
  (if all_ok { 0 } else { 1 }, out)
}

///|
fn exec_project_contract_goal(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 project-contract-goal (--row <row.json> [--offline-structural-only] | --source <file.mbt|.jazz> --language <moonbit|jasmin> [--symbol <name>] [--ffi-contracts <json>]) --backend <lean4|moon_prove|easycrypt|quint|veil|mars|cbmc> [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--output <goal.json>] [--format json|text]"
  let mut row_path = ""
  let mut source_path = ""
  let mut language = ""
  let mut symbol_filter = ""
  let mut ffi_contracts_path = ""
  let mut backend_arg = ""
  let mut repo_root_arg = ""
  let mut tree_override = ""
  let mut dirty_override : Int? = None
  let mut require_clean = false
  let mut offline_structural_only = false
  let mut output_path = ""
  let mut json_mode = true

  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--row" && i + 1 < args.length() {
      row_path = args[i + 1]
      i = i + 2
    } else if a == "--source" && i + 1 < args.length() {
      source_path = args[i + 1]
      i = i + 2
    } else if a == "--language" && i + 1 < args.length() {
      language = args[i + 1]
      i = i + 2
    } else if a == "--symbol" && i + 1 < args.length() {
      symbol_filter = args[i + 1]
      i = i + 2
    } else if a == "--ffi-contracts" && i + 1 < args.length() {
      ffi_contracts_path = args[i + 1]
      i = i + 2
    } else if a == "--backend" && i + 1 < args.length() {
      backend_arg = args[i + 1]
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root_arg = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--dirty-count" && i + 1 < args.length() {
      match t10_parse_nonneg_int(args[i + 1]) {
        Some(n) => dirty_override = Some(n)
        None => return (2, "error: --dirty-count must be a non-negative integer")
      }
      i = i + 2
    } else if a == "--require-clean" {
      require_clean = true
      i = i + 1
    } else if a == "--offline-structural-only" {
      offline_structural_only = true
      i = i + 1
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
        return (2, "error: --format must be 'json' or 'text'")
      }
      i = i + 2
    } else if a == "--help" || a == "-h" {
      return (0, usage)
    } else {
      return (
        2,
        "error: unknown or incomplete flag '" + a + "' for project-contract-goal",
      )
    }
  }

  if backend_arg == "" || (row_path == "" && source_path == "") {
    return (2, usage)
  }
  if tree_override != "" && !mars_is_valid_nonzero_tree_oid(tree_override) {
    let msg = "invalid-tree-oid: --tree '" +
      tree_override +
      "' is malformed or an all-zero placeholder OID"
    return (
      2,
      if json_mode {
        q07_cli_error_json("project-contract-goal", "invalid-tree-oid", msg)
      } else {
        "verdict: failed\n" + msg
      },
    )
  }

  let backend = match @checker.q07_parse_prover_backend_kind(backend_arg) {
    Ok(b) => b
    Err(e) =>
      return (
        1,
        if json_mode {
          q07_cli_error_json("project-contract-goal", e.code(), e.to_string())
        } else {
          "verdict: failed\n" + e.to_string()
        },
      )
  }

  let row : @checker.Q07ContractRowIR = if row_path != "" {
    let resolved_row_git : (String, String)? = if !offline_structural_only {
      let hint_dir = if repo_root_arg != "" { repo_root_arg } else { "." }
      match
        q07_cli_resolve_and_verify_git(
          hint_dir, tree_override, dirty_override, require_clean,
        ) {
        Ok((live_root, live_tree, _)) => Some((live_root, live_tree))
        Err(e) =>
          return (
            2,
            if json_mode {
              q07_cli_error_json(
                "project-contract-goal", "git-workspace-error", e,
              )
            } else {
              "verdict: failed\n" + e
            },
          )
      }
    } else {
      None
    }
    let raw_row = @fs.read_file_to_string(row_path) catch {
      _ =>
        return (
          2,
          if json_mode {
            q07_cli_error_json(
              "project-contract-goal",
              "io-error",
              "cannot read --row '" + row_path + "'",
            )
          } else {
            "error: cannot read --row '" + row_path + "'"
          },
        )
    }
    match @checker.q07_parse_contract_row_ir_json(raw_row) {
      Ok(r) => {
        match resolved_row_git {
          Some((live_root, live_tree)) => {
            if r.tree_oid != live_tree {
              let msg = "Q07[tree-oid-mismatch]: row '" +
                r.id +
                "' tree_oid '" +
                r.tree_oid +
                "' does not match resolved git HEAD^{tree} '" +
                live_tree +
                "'"
              return (
                1,
                if json_mode {
                  q07_cli_error_json(
                    "project-contract-goal", "tree-oid-mismatch", msg,
                  )
                } else {
                  "verdict: failed\n" + msg
                },
              )
            }
            match
              q07_cli_verify_row_against_live_source(
                live_root, live_tree, r, source_path, language, ffi_contracts_path,
              ) {
              Ok(_) => ()
              Err(msg) =>
                return (
                  1,
                  if json_mode {
                    let err_code = if msg.contains("source-outside-repo") {
                      "source-outside-repo"
                    } else if msg.contains("source-untracked-in-tree") {
                      "source-untracked-in-tree"
                    } else if msg.contains("missing-live-declaration") {
                      "missing-live-declaration"
                    } else {
                      "source-declaration-mismatch"
                    }
                    q07_cli_error_json("project-contract-goal", err_code, msg)
                  } else {
                    "verdict: failed\n" + msg
                  },
                )
            }
          }
          None => ()
        }
        r
      }
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("project-contract-goal", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
  } else {
    if language == "" {
      return (2, "error: --source requires --language <moonbit|jasmin>")
    }
    let (live_root, live_tree, canon_source_path, src_text) = if !offline_structural_only {
      let (lr, lt, _) = match
        q07_cli_resolve_git_for_source(
          repo_root_arg, source_path, tree_override, dirty_override, require_clean,
        ) {
        Ok(v) => v
        Err(e) =>
          return (
            2,
            if json_mode {
              q07_cli_error_json("project-contract-goal", "git-workspace-error", e)
            } else {
              "verdict: failed\n" + e
            },
          )
      }
      let (rel_path, head_text) = match
        q07_cli_resolve_tracked_repo_source(lr, source_path) {
        Ok(v) => v
        Err(e) => {
          let err_code = if e.contains("source-outside-repo") {
            "source-outside-repo"
          } else {
            "source-untracked-in-tree"
          }
          return (
            1,
            if json_mode {
              q07_cli_error_json("project-contract-goal", err_code, e)
            } else {
              "verdict: failed\n" + e
            },
          )
        }
      }
      (lr, lt, rel_path, head_text)
    } else {
      let (lr, lt) = match
        q07_cli_resolve_git_for_source(
          repo_root_arg, source_path, tree_override, dirty_override, false,
        ) {
        Ok((r, t, _)) => (r, t)
        Err(e) =>
          if tree_override != "" && mars_is_valid_nonzero_tree_oid(tree_override) {
            ("", tree_override)
          } else {
            return (
              2,
              if json_mode {
                q07_cli_error_json(
                  "project-contract-goal", "git-workspace-error", e,
                )
              } else {
                "verdict: failed\n" + e
              },
            )
          }
      }
      let canon_p = if lr != "" {
        q07_cli_canonical_source_path(lr, source_path)
      } else {
        source_path
      }
      let raw_s = @fs.read_file_to_string(source_path) catch {
        _ =>
          return (
            2,
            if json_mode {
              q07_cli_error_json(
                "project-contract-goal",
                "io-error",
                "cannot read --source '" + source_path + "'",
              )
            } else {
              "error: cannot read --source '" + source_path + "'"
            },
          )
      }
      (lr, lt, canon_p, raw_s)
    }
    ignore(live_root)
    let ffi_json = if ffi_contracts_path != "" {
      @fs.read_file_to_string(ffi_contracts_path) catch {
        _ =>
          return (
            2,
            if json_mode {
              q07_cli_error_json(
                "project-contract-goal",
                "io-error",
                "cannot read --ffi-contracts '" + ffi_contracts_path + "'",
              )
            } else {
              "error: cannot read --ffi-contracts '" + ffi_contracts_path + "'"
            },
          )
      }
    } else {
      ""
    }
    let reg = match
      @checker.q07_default_release_language_adapter_registry(
        ffi_contracts_json=ffi_json,
      ) {
      Ok(r) => r
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("project-contract-goal", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
    let rows = match
      reg.parse_contract_rows(language, canon_source_path, src_text, live_tree) {
      Ok(rs) => rs
      Err(e) =>
        return (
          1,
          if json_mode {
            q07_cli_error_json("project-contract-goal", e.code(), e.to_string())
          } else {
            "verdict: failed\n" + e.to_string()
          },
        )
    }
    if symbol_filter != "" {
      let mut found : @checker.Q07ContractRowIR? = None
      for r in rows {
        if r.symbol == symbol_filter {
          found = Some(r)
          break
        }
      }
      match found {
        Some(r) => r
        None => {
          let msg = "symbol '" +
            symbol_filter +
            "' not found in '" +
            source_path +
            "'"
          return (
            1,
            if json_mode {
              q07_cli_error_json("project-contract-goal", "symbol-not-found", msg)
            } else {
              "verdict: failed\n" + msg
            },
          )
        }
      }
    } else if rows.is_empty() {
      let msg = "no contract rows extracted from '" + source_path + "'"
      return (
        1,
        if json_mode {
          q07_cli_error_json("project-contract-goal", "no-contract-rows", msg)
        } else {
          "verdict: failed\n" + msg
        },
      )
    } else {
      rows[0]
    }
  }

  let goal = match
    @checker.q07_project_contract_row_to_prover_goal(row, backend) {
    Ok(g) => g
    Err(e) =>
      return (
        1,
        if json_mode {
          q07_cli_error_json("project-contract-goal", e.code(), e.to_string())
        } else {
          "verdict: failed\n" + e.to_string()
        },
      )
  }

  // Always verify per-definition translation check before returning (Q07-07)
  let tr = @checker.q07_verify_definition_translation(row, goal)
  if tr.verdict != @checker.Passed {
    let msg = "per-definition translation check failed for row '" + row.id + "'"
    return (
      1,
      if json_mode {
        q07_cli_error_json(
          "project-contract-goal", "translation-check-failed", msg,
        )
      } else {
        "verdict: failed\n" + msg
      },
    )
  }

  let canon_goal = goal.to_canonical_json()
  if output_path != "" {
    @fs.write_string_to_file(output_path, canon_goal) catch {
      _ => return (2, "error: cannot write --output '" + output_path + "'")
    }
  }
  if json_mode {
    if offline_structural_only {
      (
        0,
        "{\"mode\":\"offline-structural-only\",\"release_eligible\":false,\"goal\":" +
        canon_goal +
        "}",
      )
    } else {
      (0, canon_goal)
    }
  } else {
    (
      0,
      (if offline_structural_only {
        "mode: offline-structural-only\nrelease_eligible: false\n"
      } else {
        ""
      }) +
      "verdict: passed\nbackend: " +
      backend.as_str() +
      "\nrow_id: " +
      goal.row_id +
      "\ncontract_digest: " +
      goal.contract_digest +
      "\n---\n" +
      goal.native_goal_syntax,
    )
  }
}
