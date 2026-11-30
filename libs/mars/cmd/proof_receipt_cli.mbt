///|
/// Pure MoonBit live `moon prove` receipt producer and strict validator CLI
/// (`mars1 prove-receipt`, `mars1 verify-proof-receipt`, and receipt-backed
/// `x-moonprove` checking). Zero Python dependency; project-agnostic.

///|
struct LiveProofReceiptOutput {
  receipt : @receipts.ProofReceipt
  prove_exit_code : Int
  summary_valid : Int
  summary_failed : Int
  known_unbounded_prelude_digest : String
  raw_log : String
}

///|
fn pr_sha256_fixed_hex(buf : FixedArray[Byte]) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(buf))
}

///|
fn pr_sha256_utf8_hex(s : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(s)))
}

///|
fn pr_concat_file_bytes_sha256(paths : Array[String]) -> (Bool, String) {
  let chunks : Array[Bytes] = []
  let mut total = 0
  for p in paths {
    let b = @fs.read_file_to_bytes(p) catch { _ => return (false, "") }
    chunks.push(b)
    total = total + b.length()
  }
  let buf = FixedArray::make(total, b'\x00')
  let mut off = 0
  for c in chunks {
    for i = 0; i < c.length(); i = i + 1 {
      buf[off + i] = c[i]
    }
    off = off + c.length()
  }
  (true, pr_sha256_fixed_hex(buf))
}

///|
fn pr_sort_strings(xs : Array[String]) -> Array[String] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      if out[j] < out[i] {
        let tmp = out[i]
        out[i] = out[j]
        out[j] = tmp
      }
    }
  }
  out
}

///|
fn pr_parse_quoted_assignment(text : String, key : String) -> String {
  for raw_line in split_lines_lf(text) {
    let line = trim_str(raw_line)
    if line.has_prefix(key) {
      let rest = trim_str(line[key.length():].to_owned())
      if rest.has_prefix("=") {
        let rhs = trim_str(rest[1:].to_owned())
        if rhs.has_prefix("\"") && rhs.length() >= 2 {
          let mut end = 1
          while end < rhs.length() && rhs[end].to_int() != 34 {
            end = end + 1
          }
          if end > 1 {
            return rhs[1:end].to_owned()
          }
        }
      }
    }
  }
  ""
}

///|
fn pr_resolve_moon_home() -> String {
  let mh = host_getenv("MOON_HOME")
  if mh.length() > 0 {
    return mh
  }
  let home = host_getenv("HOME")
  if home.length() > 0 {
    return home + "/.moon"
  }
  ""
}

///|
fn pr_normalize_ws(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  let mut in_ws = true
  for ch in s {
    let cp = ch.to_int()
    if cp == 32 || cp == 9 || cp == 10 || cp == 13 {
      if !in_ws {
        sb.write_char(' ')
        in_ws = true
      }
    } else {
      sb.write_char(ch)
      in_ws = false
    }
  }
  let out = sb.to_string()
  if out.has_suffix(" ") && out.length() > 0 {
    out[0:out.length() - 1].to_owned()
  } else {
    out
  }
}

///|
fn pr_is_ident_char(cp : Int) -> Bool {
  (cp >= 97 && cp <= 122) ||
  (cp >= 65 && cp <= 90) ||
  (cp >= 48 && cp <= 57) ||
  cp == 95 ||
  cp == 39
}

///|
fn pr_detect_tool_versions(
  moon_exe : String,
  mod_root : String,
) -> (String, String, String, String) {
  // 1. moonc + core version from `moon version --all`
  let mut toolchain_ver = ""
  let mut core_ver = ""
  let (mv_rc, mv_out, _) = run_capture([moon_exe, "version", "--all"], mod_root, [])
  if mv_rc == 0 {
    for raw_line in split_lines_lf(bytes_to_string_lossy(mv_out)) {
      let line = trim_str(raw_line)
      if line.has_prefix("moonc ") {
        // Strip trailing binary path (e.g. ` /home/.../.moon/bin/moonc`)
        let mut cut = line.length()
        for i = 0; i < line.length(); i = i + 1 {
          if i + 2 < line.length() &&
            line[i].to_int() == 32 &&
            (line[i + 1].to_int() == 47 || line[i + 1].to_int() == 126) {
            cut = i
            break
          }
        }
        toolchain_ver = trim_str(line[0:cut].to_owned())
        // Extract semver token after `moonc v`
        let after = trim_str(toolchain_ver[6:].to_owned())
        let mut tok_end = 0
        while tok_end < after.length() && after[tok_end].to_int() != 32 {
          tok_end = tok_end + 1
        }
        let tok = after[0:tok_end].to_owned()
        core_ver = if tok.has_prefix("v") { tok[1:].to_owned() } else { tok }
      }
    }
  }
  if toolchain_ver == "" {
    toolchain_ver = "moonc unknown"
  }
  if core_ver == "" {
    core_ver = "unknown"
  }

  // 2. why3 driver version: try why3 on PATH, else look for toolchain.lock upward
  let mut why3_ver = ""
  let why3_bin = host_which("why3")
  if why3_bin.length() > 0 {
    let (w_rc, w_out, _) = run_capture([why3_bin, "--version"], mod_root, [])
    if w_rc == 0 {
      let lines = split_lines_lf(bytes_to_string_lossy(w_out))
      if !lines.is_empty() {
        why3_ver = trim_str(lines[0])
      }
    }
  }
  if why3_ver == "" {
    let mut cur = mod_root
    let mut depth = 0
    while depth < 8 && cur.length() > 0 {
      let lock_path = resolve_rel_path(cur, "toolchain.lock")
      let exists = @fs.is_file(lock_path) catch { _ => false }
      if exists {
        let lock_txt = @fs.read_file_to_string(lock_path) catch { _ => "" }
        let v = pr_parse_quoted_assignment(lock_txt, "why3")
        if v.length() > 0 {
          why3_ver = "why3 " + v
          break
        }
      }
      let parent = path_dirname(cur)
      if parent == cur {
        break
      }
      cur = parent
      depth = depth + 1
    }
  }
  if why3_ver == "" {
    why3_ver = "why3 bundled"
  }

  // 3. SMT solvers (z3 & cvc5)
  let solver_parts : Array[String] = []
  let z3_bin = host_which("z3")
  if z3_bin.length() > 0 {
    let (z_rc, z_out, _) = run_capture([z3_bin, "--version"], mod_root, [])
    if z_rc == 0 {
      let first = trim_str(
        match split_lines_lf(bytes_to_string_lossy(z_out)) {
          [l, ..] => l
          [] => ""
        },
      )
      if first.has_prefix("Z3 version ") {
        let rest = first[11:].to_owned()
        let mut end = 0
        while end < rest.length() && rest[end].to_int() != 32 {
          end = end + 1
        }
        solver_parts.push("z3 " + rest[0:end].to_owned())
      } else if first.length() > 0 {
        solver_parts.push(first)
      }
    }
  }
  let cvc5_bin = host_which("cvc5")
  if cvc5_bin.length() > 0 {
    let (c_rc, c_out, _) = run_capture([cvc5_bin, "--version"], mod_root, [])
    if c_rc == 0 {
      let first = trim_str(
        match split_lines_lf(bytes_to_string_lossy(c_out)) {
          [l, ..] => l
          [] => ""
        },
      )
      if first.has_prefix("This is cvc5 version ") {
        let rest = first[21:].to_owned()
        let mut end = 0
        while end < rest.length() && rest[end].to_int() != 32 {
          end = end + 1
        }
        solver_parts.push("cvc5 " + rest[0:end].to_owned())
      } else if first.has_prefix("cvc5 ") {
        let rest = first[5:].to_owned()
        let mut end = 0
        while end < rest.length() && rest[end].to_int() != 32 {
          end = end + 1
        }
        solver_parts.push("cvc5 " + rest[0:end].to_owned())
      } else if first.length() > 0 {
        solver_parts.push(first)
      }
    }
  }
  let solver_ver = if solver_parts.is_empty() {
    "smt-unknown"
  } else {
    join_sep(solver_parts, "; ")
  }
  (toolchain_ver, core_ver, why3_ver, solver_ver)
}

///|
/// Find exact `<filename>:<start>-<end>` source span for `fn <sym>` in a sorted
/// list of `.mbt` `(rel_label, source_text)` pairs.
fn pr_find_mbt_source_span(
  mbt_sources : Array[(String, String)],
  sym : String,
) -> (String, Bool) {
  let needle_paren = "fn " + sym + "("
  let needle_gen = "fn " + sym + "["
  for pair in mbt_sources {
    let fname = pair.0
    let lines = split_lines_lf(pair.1)
    let n = lines.length()
    for i = 0; i < n; i = i + 1 {
      let line = lines[i]
      let trimmed = trim_str(line)
      let is_match = (trimmed.has_prefix("pub " + needle_paren) ||
        trimmed.has_prefix("pub " + needle_gen) ||
        trimmed.has_prefix(needle_paren) ||
        trimmed.has_prefix(needle_gen))
      if is_match {
        // Track braces across optional `where { ... }` and function body `{ ... }`.
        let mut brace_depth = 0
        let mut seen_where = false
        let mut where_closed = false
        let mut body_opened = false
        let mut end_idx = i
        let mut has_axiomatized = false
        for j = i; j < n; j = j + 1 {
          let cur = lines[j]
          if cur.contains("proof_axiomatized") {
            has_axiomatized = true
          }
          if !seen_where && !body_opened && cur.contains("where") {
            seen_where = true
          }
          for ch in cur {
            let cp = ch.to_int()
            if cp == 123 {
              brace_depth = brace_depth + 1
              if !seen_where || where_closed {
                body_opened = true
              }
            } else if cp == 125 {
              brace_depth = brace_depth - 1
              if seen_where && !where_closed && brace_depth == 0 {
                where_closed = true
              } else if body_opened && brace_depth == 0 {
                end_idx = j
                return (
                  fname +
                  ":" +
                  (i + 1).to_string() +
                  "-" +
                  (end_idx + 1).to_string(),
                  has_axiomatized,
                )
              }
            }
          }
          end_idx = j
        }
        return (
          fname + ":" + (i + 1).to_string() + "-" + (end_idx + 1).to_string(),
          has_axiomatized,
        )
      }
    }
  }
  ("", false)
}

///|
/// Extracted WhyML function declaration with its compiler-derived contract digest.
struct ExtractedWhymlDecl {
  symbol : String
  goal_id : String
  mlw_line : Int
  contract_digest : String
}

///|
/// Parse all top-level `let <sym> ...` declarations and top-level `axiom` names
/// from a generated WhyML `.mlw` file.
fn pr_parse_whyml_decls(
  mlw_text : String,
) -> (Array[ExtractedWhymlDecl], Array[String]) {
  let decls : Array[ExtractedWhymlDecl] = []
  let axioms : Array[String] = []
  let lines = split_lines_lf(mlw_text)
  let n = lines.length()
  let mut i = 0
  while i < n {
    let line = lines[i]
    if line.has_prefix("  axiom ") {
      let rest = trim_str(line[8:].to_owned())
      let mut end = 0
      while end < rest.length() && pr_is_ident_char(rest[end].to_int()) {
        end = end + 1
      }
      let ax_name = if end > 0 { rest[0:end].to_owned() } else { "unnamed" }
      axioms.push("whyml_axiom:" + ax_name)
      i = i + 1
      continue
    }
    if line.has_prefix("  let ") {
      let mut rest = trim_str(line[6:].to_owned())
      if rest.has_prefix("rec ") {
        rest = trim_str(rest[4:].to_owned())
      }
      if rest.has_prefix("ghost ") {
        rest = trim_str(rest[6:].to_owned())
      }
      if rest.has_prefix("function ") {
        rest = trim_str(rest[9:].to_owned())
      }
      if rest.has_prefix("constant ") {
        i = i + 1
        continue
      }
      let mut end = 0
      while end < rest.length() && pr_is_ident_char(rest[end].to_int()) {
        end = end + 1
      }
      if end > 0 {
        let sym = rest[0:end].to_owned()
        let start_line = i + 1
        // Collect the full signature + `requires` / `returns` / `ensures` contract
        // block up to the body `  = ` separator line (or next top-level decl).
        let spec_buf = StringBuilder(capacity=256)
        spec_buf.write_string(line)
        spec_buf.write_char('\n')
        let mut j = i + 1
        while j < n {
          let cur = lines[j]
          if cur.has_prefix("  = ") ||
            cur == "  =" ||
            cur.has_prefix("  let ") ||
            cur.has_prefix("  axiom ") ||
            cur == "end" {
            break
          }
          spec_buf.write_string(cur)
          spec_buf.write_char('\n')
          j = j + 1
        }
        let normalized = pr_normalize_ws(spec_buf.to_string())
        let contract_digest = pr_sha256_utf8_hex(
          "whyml-contract-v1:" + normalized,
        )
        decls.push({
          symbol: sym,
          goal_id: sym + "'vc",
          mlw_line: start_line,
          contract_digest,
        })
        i = j
        continue
      }
    }
    i = i + 1
  }
  (decls, axioms)
}

///|
fn pr_map_why3_result_verdict(res_str : String) -> @receipts.ProofGoalVerdict {
  let lower = res_str.to_lower()
  if lower == "valid" || lower == "proved" {
    @receipts.Proved
  } else if lower.contains("timeout") {
    @receipts.Timeout
  } else if lower.contains("invalid") ||
    lower.contains("disproved") ||
    lower.contains("counterexample") {
    @receipts.Disproved
  } else if lower.contains("unsupported") {
    @receipts.Unsupported
  } else if lower.contains("unknown") ||
    lower.contains("steplimit") ||
    lower.contains("step_limit") ||
    lower.contains("oom") ||
    lower.contains("outofmemory") {
    @receipts.Unknown
  } else {
    @receipts.ToolError
  }
}

///|
fn pr_json_int_field(m : Map[String, Json], key : String) -> Int {
  match m.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
}

///|
fn pr_parse_proof_json_report(
  text : String,
) -> (Bool, Int, Int, Map[String, @receipts.ProofGoalVerdict]) {
  let failures : Map[String, @receipts.ProofGoalVerdict] = Map([])
  let parsed = @json.parse(text) catch {
    _ => return (false, 0, 1, failures)
  }
  match parsed {
    Object(root) => {
      let result_str = json_str_field(root, "result")
      let mut valid_cnt = 0
      let mut failed_cnt = 0
      match root.get("summary") {
        Some(Object(sm)) => {
          valid_cnt = pr_json_int_field(sm, "valid")
          failed_cnt = pr_json_int_field(sm, "invalid") +
            pr_json_int_field(sm, "timeout") +
            pr_json_int_field(sm, "oom") +
            pr_json_int_field(sm, "step_limit") +
            pr_json_int_field(sm, "unknown") +
            pr_json_int_field(sm, "failure")
        }
        _ => ()
      }
      match root.get("failures") {
        Some(Array(arr)) =>
          for item in arr {
            match item {
              Object(fm) => {
                let gname = json_str_field(fm, "goal")
                let rstr = json_str_field(fm, "result")
                if gname.length() > 0 {
                  failures[gname] = pr_map_why3_result_verdict(rstr)
                }
              }
              _ => ()
            }
          }
        _ => ()
      }
      let ok = result_str == "success" && failed_cnt == 0 && failures.is_empty()
      (ok, valid_cnt, failed_cnt, failures)
    }
    _ => (false, 0, 1, failures)
  }
}

///|
fn pr_collect_verif_files_rec(
  dir : String,
  mlw_out : Array[String],
  json_out : Array[String],
) -> Unit {
  let entries = @fs.read_dir(dir) catch { _ => return }
  for ent in entries {
    if ent == "." || ent == ".." {
      continue
    }
    let full = resolve_rel_path(dir, ent)
    let is_d = @fs.is_dir(full) catch { _ => false }
    if is_d {
      pr_collect_verif_files_rec(full, mlw_out, json_out)
    } else if ent.has_suffix(".mlw") {
      mlw_out.push(full)
    } else if ent.has_suffix(".proof.json") {
      json_out.push(full)
    }
  }
}

///|
/// Execute live `moon prove` on a MoonBit proof package and produce a real,
/// digest-bound `@receipts.ProofReceipt` parsed from the generated `.mlw` and
/// `.proof.json` artifacts.
fn produce_live_proof_receipt(
  pkg_path : String,
  prelude_arg : String,
  target_dir_override : String?,
) -> Result[LiveProofReceiptOutput, String] {
  if !host_is_native() {
    return Err("error: prove-receipt requires the native mars1 binary")
  }
  let abs_pkg = host_realpath(pkg_path)
  let is_dir = @fs.is_dir(abs_pkg) catch { _ => false }
  let pkg_dir = if is_dir {
    abs_pkg
  } else {
    let is_f = @fs.is_file(abs_pkg) catch { _ => false }
    if is_f {
      path_dirname(abs_pkg)
    } else {
      return Err("error: proof package path does not exist: " + pkg_path)
    }
  }
  let mod_root = match find_enclosing_moon_mod(pkg_dir) {
    Some(r) => r
    None =>
      return Err(
        "error: could not find enclosing moon.mod above: " + pkg_dir,
      )
  }
  let moon_mod_path = resolve_rel_path(mod_root, "moon.mod")
  let moon_pkg_path = resolve_rel_path(pkg_dir, "moon.pkg")
  let moon_mod_txt = @fs.read_file_to_string(moon_mod_path) catch {
    _ => return Err("error: cannot read " + moon_mod_path)
  }
  let mod_name = pr_parse_quoted_assignment(moon_mod_txt, "name")
  if mod_name == "" {
    return Err("error: moon.mod missing name field: " + moon_mod_path)
  }
  let rel_pkg = if pkg_dir == mod_root {
    ""
  } else if pkg_dir.has_prefix(mod_root + "/") {
    pkg_dir[mod_root.length() + 1:].to_owned()
  } else {
    relative_path_simple(pkg_dir, mod_root)
  }
  let package_name = if rel_pkg == "" {
    mod_name
  } else {
    mod_name + "/" + rel_pkg
  }

  // Pin package config digest (moon.mod + moon.pkg)
  let (cfg_ok, package_config_digest) = pr_concat_file_bytes_sha256([
    moon_mod_path, moon_pkg_path,
  ])
  if !cfg_ok {
    return Err(
      "error: failed to hash moon.mod / moon.pkg for package: " + pkg_dir,
    )
  }

  // Collect non-test .mbt source files in sorted order for candidate_digest & spans
  let raw_entries = @fs.read_dir(pkg_dir) catch {
    _ => return Err("error: cannot list package directory: " + pkg_dir)
  }
  let mbt_names_unsorted : Array[String] = []
  for name in raw_entries {
    if name.has_suffix(".mbt") &&
      !name.has_suffix("_wbtest.mbt") &&
      !name.has_suffix("_test.mbt") {
      mbt_names_unsorted.push(name)
    }
  }
  let mbt_names = pr_sort_strings(mbt_names_unsorted)
  let cand_paths : Array[String] = [moon_mod_path, moon_pkg_path]
  let mbt_sources : Array[(String, String)] = []
  for name in mbt_names {
    let full = resolve_rel_path(pkg_dir, name)
    cand_paths.push(full)
    let txt = @fs.read_file_to_string(full) catch { _ => "" }
    let label = if rel_pkg == "" { name } else { rel_pkg + "/" + name }
    mbt_sources.push((label, txt))
  }
  let (cand_ok, candidate_digest) = pr_concat_file_bytes_sha256(cand_paths)
  if !cand_ok {
    return Err("error: failed to compute candidate digest for: " + pkg_dir)
  }

  // Resolve preludes & SHA-256 digests
  let moon_home = pr_resolve_moon_home()
  let default_prelude_dir = resolve_rel_path(moon_home, "lib/prelude_proof")
  let machine_prelude_dir = resolve_rel_path(
    moon_home,
    "lib/prelude_proof_machine_int",
  )
  let (_, default_prelude_sha) = hash_file_on_disk(
    resolve_rel_path(default_prelude_dir, "moonbit_builtin_prelude.mlw"),
  )
  let (_, machine_prelude_sha) = hash_file_on_disk(
    resolve_rel_path(machine_prelude_dir, "moonbit_builtin_prelude.mlw"),
  )

  let (prelude_enum, prelude_dir, prelude_digest) = match prelude_arg {
    "default" | "default-unbounded" =>
      if default_prelude_sha.length() > 0 {
        (
          @receipts.DefaultUnbounded,
          default_prelude_dir,
          default_prelude_sha,
        )
      } else {
        (@receipts.Missing, "", "")
      }
    "machine-int" | "machine_int" =>
      if machine_prelude_sha.length() > 0 {
        (@receipts.MachineInt, machine_prelude_dir, machine_prelude_sha)
      } else {
        (@receipts.Missing, "", "")
      }
    other =>
      return Err(
        "error: unsupported --prelude '" +
        other +
        "' (expected 'default' or 'machine-int')",
      )
  }

  let moon_exe = find_moon_exe()
  if moon_exe == "" {
    return Err("error: moon executable not found on PATH or $HOME/.moon/bin")
  }
  let (toolchain_version, core_library_version, why3_driver_version, solver_version) = pr_detect_tool_versions(
    moon_exe, mod_root,
  )

  // Allocate clean isolated target-dir so preludes never share cached artifacts
  let (work_target_dir, own_tmp) = match target_dir_override {
    Some(d) => (host_realpath(d), false)
    None =>
      match host_mkdtemp("mars-prove-receipt-") {
        Some(d) => (d, true)
        None =>
          return Err("error: failed to create temporary target directory")
      }
  }
  let cmd : Array[String] = [
    moon_exe, "prove", "--deny-warn", "--target-dir", work_target_dir,
  ]
  if rel_pkg.length() > 0 && rel_pkg != "." {
    cmd.push(rel_pkg)
  }
  let extra_env : Array[(String, String)] = if prelude_dir.length() > 0 {
    [("MOON_PROVE_PRELUDE_OVERRIDE", prelude_dir)]
  } else {
    []
  }
  let (prove_rc, out_b, err_s) = run_capture(cmd, mod_root, extra_env)
  let out_s = bytes_to_string_lossy(out_b)
  let raw_log = if err_s.length() > 0 { out_s + "\n" + err_s } else { out_s }

  // Read generated .mlw and .proof.json from `<work_target_dir>/verif` (supports
  // both root packages in `verif/` and nested subpackages in `verif/<package_name>/`).
  let verif_dir = resolve_rel_path(work_target_dir, "verif")
  let pkg_verif_dir = resolve_rel_path(verif_dir, package_name)
  let pkg_verif_exists = @fs.is_dir(pkg_verif_dir) catch { _ => false }
  let mlw_files_unsorted : Array[String] = []
  let proof_json_files_unsorted : Array[String] = []
  if pkg_verif_exists {
    pr_collect_verif_files_rec(
      pkg_verif_dir, mlw_files_unsorted, proof_json_files_unsorted,
    )
  } else {
    pr_collect_verif_files_rec(
      verif_dir, mlw_files_unsorted, proof_json_files_unsorted,
    )
  }
  let mlw_files = pr_sort_strings(mlw_files_unsorted)
  let proof_json_files = pr_sort_strings(proof_json_files_unsorted)

  let whyml_digest = if mlw_files.is_empty() {
    ""
  } else {
    let (ok_w, dig) = pr_concat_file_bytes_sha256(mlw_files)
    if ok_w { dig } else { "" }
  }

  let all_decls : Array[(String, ExtractedWhymlDecl)] = []
  let pkg_axioms : Array[String] = []
  for mf in mlw_files {
    let mlw_txt = @fs.read_file_to_string(mf) catch { _ => "" }
    let (ds, axs) = pr_parse_whyml_decls(mlw_txt)
    for d in ds {
      all_decls.push((mf, d))
    }
    for ax in axs {
      pkg_axioms.push(ax)
    }
  }

  let mut report_ok = false
  let mut summary_valid = 0
  let mut summary_failed = 0
  let failed_goals : Map[String, @receipts.ProofGoalVerdict] = Map([])
  for pf in proof_json_files {
    let ptxt = @fs.read_file_to_string(pf) catch { _ => "" }
    let (ok_p, v_cnt, f_cnt, fails) = pr_parse_proof_json_report(ptxt)
    summary_valid = summary_valid + v_cnt
    summary_failed = summary_failed + f_cnt
    if ok_p {
      report_ok = true
    }
    for k, v in fails {
      failed_goals[k] = v
    }
  }
  if proof_json_files.is_empty() || summary_failed > 0 || prove_rc != 0 {
    report_ok = false
  }

  let goals : Array[@receipts.GoalVerdictRecord] = []
  for item in all_decls {
    let mf = item.0
    let decl = item.1
    let (mbt_span, mbt_axiomatized) = pr_find_mbt_source_span(
      mbt_sources,
      decl.symbol,
    )
    let span = if mbt_span.length() > 0 {
      mbt_span
    } else {
      mf + ":" + decl.mlw_line.to_string()
    }
    let assumptions : Array[String] = []
    for ax in pkg_axioms {
      assumptions.push(ax)
    }
    if mbt_axiomatized {
      assumptions.push("proof_axiomatized")
    }
    let verdict : @receipts.ProofGoalVerdict = match failed_goals.get(decl.goal_id) {
      Some(fv) => fv
      None =>
        if report_ok &&
          prove_rc == 0 &&
          summary_valid >= all_decls.length() &&
          summary_failed == 0 {
          @receipts.Proved
        } else if prove_rc != 0 {
          @receipts.ToolError
        } else {
          @receipts.Unknown
        }
    }
    goals.push({
      symbol: decl.symbol,
      goal_id: decl.goal_id,
      source_span: span,
      contract_digest: decl.contract_digest,
      verdict,
      assumptions,
    })
  }

  if own_tmp {
    host_rm_rf(work_target_dir)
  }

  let receipt : @receipts.ProofReceipt = {
    package_name,
    package_config_digest,
    target: @receipts.Native,
    prelude: prelude_enum,
    prelude_digest,
    toolchain_version,
    core_library_version,
    why3_driver_version,
    solver_version,
    whyml_digest,
    candidate_digest,
    dependencies: [],
    imported_contracts: [],
    goals,
  }
  Ok({
    receipt,
    prove_exit_code: prove_rc,
    summary_valid,
    summary_failed,
    known_unbounded_prelude_digest: default_prelude_sha,
    raw_log,
  })
}

///|
fn pr_rejection_code_str(c : @receipts.ProofRejectionCode) -> String {
  match c {
    @receipts.EmptyGoalInventory => "EmptyGoalInventory"
    @receipts.NonProvedVerdict => "NonProvedVerdict"
    @receipts.UnapprovedAssumption => "UnapprovedAssumption"
    @receipts.PreludePolicyMismatch => "PreludePolicyMismatch"
    @receipts.PreludeDigestMismatch => "PreludeDigestMismatch"
    @receipts.MissingOrStaleWhy3Digest => "MissingOrStaleWhy3Digest"
    @receipts.StaleCandidateDigest => "StaleCandidateDigest"
    @receipts.PackageConfigMismatch => "PackageConfigMismatch"
    @receipts.TargetMismatch => "TargetMismatch"
    @receipts.ToolchainOrSolverMismatch => "ToolchainOrSolverMismatch"
    @receipts.MissingRequiredSymbol => "MissingRequiredSymbol"
    @receipts.MissingExpectedGoalId => "MissingExpectedGoalId"
    @receipts.ContractDigestMismatch => "ContractDigestMismatch"
    @receipts.MissingSourceSpanOrGoalId => "MissingSourceSpanOrGoalId"
    @receipts.DuplicateGoalId => "DuplicateGoalId"
    @receipts.MissingDependencyReceipt => "MissingDependencyReceipt"
    @receipts.MissingDependencyPolicy => "MissingDependencyPolicy"
    @receipts.DependencyReceiptDigestMismatch =>
      "DependencyReceiptDigestMismatch"
    @receipts.DependencyContractNotDischarged =>
      "DependencyContractNotDischarged"
    @receipts.TransitiveDependencyCycleOrUnproved =>
      "TransitiveDependencyCycleOrUnproved"
  }
}

///|
fn pr_parse_target_str(s : String) -> Result[@receipts.TargetArch, String] {
  match s {
    "native" => Ok(@receipts.Native)
    "wasm" => Ok(@receipts.Wasm)
    "wasm-gc" => Ok(@receipts.WasmGc)
    "js" => Ok(@receipts.Js)
    other => Err("invalid target: '" + other + "'")
  }
}

///|
fn pr_parse_prelude_str(s : String) -> Result[@receipts.ProofPrelude, String] {
  match s {
    "default" | "default-unbounded" => Ok(@receipts.DefaultUnbounded)
    "machine-int" | "machine_int" => Ok(@receipts.MachineInt)
    "missing" | "" => Ok(@receipts.Missing)
    other =>
      if other.has_prefix("custom:") {
        Ok(@receipts.Custom(other[7:].to_owned()))
      } else {
        Err("invalid prelude: '" + other + "'")
      }
  }
}

///|
fn pr_parse_verdict_str(
  s : String,
) -> Result[@receipts.ProofGoalVerdict, String] {
  match s {
    "proved" => Ok(@receipts.Proved)
    "timeout" => Ok(@receipts.Timeout)
    "unknown" => Ok(@receipts.Unknown)
    "unsupported" => Ok(@receipts.Unsupported)
    "disproved" => Ok(@receipts.Disproved)
    "tool-error" => Ok(@receipts.ToolError)
    other => Err("invalid goal verdict: '" + other + "'")
  }
}

///|
fn pr_json_str_array_field(m : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match m.get(key) {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) => out.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  out
}

///|
fn pr_json_bool_field(
  m : Map[String, Json],
  key : String,
  default_val : Bool,
) -> Bool {
  match m.get(key) {
    Some(True) => true
    Some(False) => false
    _ => default_val
  }
}

///|
fn pr_receipt_to_json(out : LiveProofReceiptOutput) -> String {
  let r = out.receipt
  let sb = StringBuilder(capacity=2048)
  sb.write_string("{\"schema_version\":2,\"receipt_digest\":")
  write_json_str(sb, r.canonical_digest())
  sb.write_string(",\"package_name\":")
  write_json_str(sb, r.package_name)
  sb.write_string(",\"package_config_digest\":")
  write_json_str(sb, r.package_config_digest)
  sb.write_string(",\"target\":")
  write_json_str(sb, r.target.to_wire_string())
  sb.write_string(",\"prelude\":")
  write_json_str(sb, r.prelude.to_wire_string())
  sb.write_string(",\"prelude_digest\":")
  write_json_str(sb, r.prelude_digest)
  sb.write_string(",\"toolchain_version\":")
  write_json_str(sb, r.toolchain_version)
  sb.write_string(",\"core_library_version\":")
  write_json_str(sb, r.core_library_version)
  sb.write_string(",\"why3_driver_version\":")
  write_json_str(sb, r.why3_driver_version)
  sb.write_string(",\"solver_version\":")
  write_json_str(sb, r.solver_version)
  sb.write_string(",\"whyml_digest\":")
  write_json_str(sb, r.whyml_digest)
  sb.write_string(",\"candidate_digest\":")
  write_json_str(sb, r.candidate_digest)
  sb.write_string(",\"prove_exit_code\":")
  sb.write_string(out.prove_exit_code.to_string())
  sb.write_string(",\"summary\":{\"valid\":")
  sb.write_string(out.summary_valid.to_string())
  sb.write_string(",\"failed\":")
  sb.write_string(out.summary_failed.to_string())
  sb.write_string("},\"dependencies\":")
  write_json_str_array(sb, r.dependencies)
  sb.write_string(",\"imported_contracts\":[")
  for i = 0; i < r.imported_contracts.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let imp = r.imported_contracts[i]
    sb.write_string("{\"package_name\":")
    write_json_str(sb, imp.package_name)
    sb.write_string(",\"symbol\":")
    write_json_str(sb, imp.symbol)
    sb.write_string(",\"contract_digest\":")
    write_json_str(sb, imp.contract_digest)
    sb.write_string(",\"receipt_digest\":")
    write_json_str(sb, imp.receipt_digest)
    sb.write_string(",\"expected_goal_ids\":")
    write_json_str_array(sb, imp.expected_goal_ids)
    sb.write_char('}')
  }
  sb.write_string("],\"goals\":[")
  for i = 0; i < r.goals.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let g = r.goals[i]
    sb.write_string("{\"symbol\":")
    write_json_str(sb, g.symbol)
    sb.write_string(",\"goal_id\":")
    write_json_str(sb, g.goal_id)
    sb.write_string(",\"source_span\":")
    write_json_str(sb, g.source_span)
    sb.write_string(",\"contract_digest\":")
    write_json_str(sb, g.contract_digest)
    sb.write_string(",\"verdict\":")
    write_json_str(sb, g.verdict.to_wire_string())
    sb.write_string(",\"assumptions\":")
    write_json_str_array(sb, g.assumptions)
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn pr_policy_to_json(
  pkg_name : String,
  p : @receipts.ProofGatePolicy,
) -> String {
  let sb = StringBuilder(capacity=1024)
  sb.write_string("{\"schema_version\":2,\"package_name\":")
  write_json_str(sb, pkg_name)
  sb.write_string(",\"required_prelude\":")
  write_json_str(sb, p.required_prelude.to_wire_string())
  sb.write_string(",\"expected_prelude_digest\":")
  write_json_str(sb, p.expected_prelude_digest)
  sb.write_string(",\"known_unbounded_prelude_digest\":")
  write_json_str(sb, p.known_unbounded_prelude_digest)
  sb.write_string(",\"expected_package_config_digest\":")
  write_json_str(sb, p.expected_package_config_digest)
  sb.write_string(",\"expected_candidate_digest\":")
  write_json_str(sb, p.expected_candidate_digest)
  sb.write_string(",\"expected_whyml_digest\":")
  write_json_str(sb, p.expected_whyml_digest)
  sb.write_string(",\"expected_target\":")
  write_json_str(sb, p.expected_target.to_wire_string())
  sb.write_string(",\"expected_toolchain_version\":")
  write_json_str(sb, p.expected_toolchain_version)
  sb.write_string(",\"expected_core_library_version\":")
  write_json_str(sb, p.expected_core_library_version)
  sb.write_string(",\"expected_why3_driver_version\":")
  write_json_str(sb, p.expected_why3_driver_version)
  sb.write_string(",\"expected_solver_version\":")
  write_json_str(sb, p.expected_solver_version)
  sb.write_string(",\"required_symbols\":")
  write_json_str_array(sb, p.required_symbols)
  sb.write_string(",\"expected_goal_ids\":")
  write_json_str_array(sb, p.expected_goal_ids)
  sb.write_string(",\"allow_assumptions\":")
  sb.write_string(if p.allow_assumptions { "true" } else { "false" })
  sb.write_string(",\"require_transitive_closure\":")
  sb.write_string(if p.require_transitive_closure { "true" } else { "false" })
  sb.write_char('}')
  sb.to_string()
}

///|
fn pr_parse_receipt_json(text : String) -> Result[@receipts.ProofReceipt, String] {
  let parsed = @json.parse(text) catch {
    _ => return Err("error: invalid JSON in proof receipt")
  }
  let root = match parsed {
    Object(m) => m
    _ => return Err("error: proof receipt root must be a JSON object")
  }
  let target = match pr_parse_target_str(json_str_field(root, "target")) {
    Ok(t) => t
    Err(e) => return Err("error: receipt " + e)
  }
  let prelude = match pr_parse_prelude_str(json_str_field(root, "prelude")) {
    Ok(p) => p
    Err(e) => return Err("error: receipt " + e)
  }
  let imported_contracts : Array[@receipts.ImportedContractRef] = []
  match root.get("imported_contracts") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(im) =>
            imported_contracts.push({
              package_name: json_str_field(im, "package_name"),
              symbol: json_str_field(im, "symbol"),
              contract_digest: json_str_field(im, "contract_digest"),
              receipt_digest: json_str_field(im, "receipt_digest"),
              expected_goal_ids: pr_json_str_array_field(
                im, "expected_goal_ids",
              ),
            })
          _ => return Err("error: imported_contracts entry must be JSON object")
        }
      }
    _ => ()
  }
  let goals : Array[@receipts.GoalVerdictRecord] = []
  match root.get("goals") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(gm) => {
            let verdict = match
              pr_parse_verdict_str(json_str_field(gm, "verdict")) {
              Ok(v) => v
              Err(e) => return Err("error: receipt " + e)
            }
            goals.push({
              symbol: json_str_field(gm, "symbol"),
              goal_id: json_str_field(gm, "goal_id"),
              source_span: json_str_field(gm, "source_span"),
              contract_digest: json_str_field(gm, "contract_digest"),
              verdict,
              assumptions: pr_json_str_array_field(gm, "assumptions"),
            })
          }
          _ => return Err("error: goals entry must be JSON object")
        }
      }
    _ => ()
  }
  Ok({
    package_name: json_str_field(root, "package_name"),
    package_config_digest: json_str_field(root, "package_config_digest"),
    target,
    prelude,
    prelude_digest: json_str_field(root, "prelude_digest"),
    toolchain_version: json_str_field(root, "toolchain_version"),
    core_library_version: json_str_field(root, "core_library_version"),
    why3_driver_version: json_str_field(root, "why3_driver_version"),
    solver_version: json_str_field(root, "solver_version"),
    whyml_digest: json_str_field(root, "whyml_digest"),
    candidate_digest: json_str_field(root, "candidate_digest"),
    dependencies: pr_json_str_array_field(root, "dependencies"),
    imported_contracts,
    goals,
  })
}

///|
fn pr_parse_policy_json(
  text : String,
) -> Result[(String, @receipts.ProofGatePolicy), String] {
  let parsed = @json.parse(text) catch {
    _ => return Err("error: invalid JSON in proof gate policy")
  }
  let root = match parsed {
    Object(m) => m
    _ => return Err("error: proof gate policy root must be a JSON object")
  }
  let required_prelude = match
    pr_parse_prelude_str(json_str_field(root, "required_prelude")) {
    Ok(p) => p
    Err(e) => return Err("error: policy " + e)
  }
  let expected_target = match
    pr_parse_target_str(json_str_field(root, "expected_target")) {
    Ok(t) => t
    Err(e) => return Err("error: policy " + e)
  }
  let pkg_name = json_str_field(root, "package_name")
  Ok(
    (
      pkg_name,
      {
        required_prelude,
        expected_prelude_digest: json_str_field(
          root, "expected_prelude_digest",
        ),
        known_unbounded_prelude_digest: json_str_field(
          root, "known_unbounded_prelude_digest",
        ),
        expected_package_config_digest: json_str_field(
          root, "expected_package_config_digest",
        ),
        expected_candidate_digest: json_str_field(
          root, "expected_candidate_digest",
        ),
        expected_whyml_digest: json_str_field(root, "expected_whyml_digest"),
        expected_target,
        expected_toolchain_version: json_str_field(
          root, "expected_toolchain_version",
        ),
        expected_core_library_version: json_str_field(
          root, "expected_core_library_version",
        ),
        expected_why3_driver_version: json_str_field(
          root, "expected_why3_driver_version",
        ),
        expected_solver_version: json_str_field(
          root, "expected_solver_version",
        ),
        required_symbols: pr_json_str_array_field(root, "required_symbols"),
        expected_goal_ids: pr_json_str_array_field(root, "expected_goal_ids"),
        allow_assumptions: pr_json_bool_field(root, "allow_assumptions", false),
        require_transitive_closure: pr_json_bool_field(
          root, "require_transitive_closure", true,
        ),
      },
    ),
  )
}

///|
fn pr_validation_result_to_json(res : @receipts.ProofValidationResult) -> String {
  let sb = StringBuilder(capacity=512)
  sb.write_string("{\"ok\":")
  sb.write_string(if res.ok { "true" } else { "false" })
  sb.write_string(",\"receipt_digest\":")
  write_json_str(sb, res.receipt_digest)
  sb.write_string(",\"proved_goal_count\":")
  sb.write_string(res.proved_goal_count.to_string())
  sb.write_string(",\"retained_outcomes\":[")
  for i = 0; i < res.retained_outcomes.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let item = res.retained_outcomes[i]
    sb.write_string("{\"goal_id\":")
    write_json_str(sb, item.0)
    sb.write_string(",\"verdict\":")
    write_json_str(sb, item.1.to_wire_string())
    sb.write_char('}')
  }
  sb.write_string("],\"rejections\":[")
  for i = 0; i < res.rejections.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let rej = res.rejections[i]
    sb.write_string("{\"code\":")
    write_json_str(sb, pr_rejection_code_str(rej.code))
    sb.write_string(",\"subject\":")
    write_json_str(sb, rej.subject)
    sb.write_string(",\"retained_verdict\":")
    match rej.retained_verdict {
      Some(v) => write_json_str(sb, v.to_wire_string())
      None => sb.write_string("null")
    }
    sb.write_string(",\"message\":")
    write_json_str(sb, rej.message)
    sb.write_char('}')
  }
  sb.write_string("]}")
  sb.to_string()
}

///|
fn pr_build_policy_from_output(
  out : LiveProofReceiptOutput,
) -> @receipts.ProofGatePolicy {
  let r = out.receipt
  let syms : Array[String] = []
  let gids : Array[String] = []
  for g in r.goals {
    syms.push(g.symbol)
    gids.push(g.goal_id)
  }
  {
    required_prelude: r.prelude,
    expected_prelude_digest: r.prelude_digest,
    known_unbounded_prelude_digest: out.known_unbounded_prelude_digest,
    expected_package_config_digest: r.package_config_digest,
    expected_candidate_digest: r.candidate_digest,
    expected_whyml_digest: r.whyml_digest,
    expected_target: r.target,
    expected_toolchain_version: r.toolchain_version,
    expected_core_library_version: r.core_library_version,
    expected_why3_driver_version: r.why3_driver_version,
    expected_solver_version: r.solver_version,
    required_symbols: syms,
    expected_goal_ids: gids,
    allow_assumptions: false,
    require_transitive_closure: true,
  }
}

///|
/// Subcommand:
/// `mars1 prove-receipt --package <pkg_dir> [--prelude default|machine-int] [--output <receipt.json>] [--policy-out <policy.json>] [--target-dir <dir>]`
fn exec_prove_receipt(args : Array[String]) -> (Int, String) {
  let mut pkg_path = ""
  let mut prelude_arg = "default"
  let mut output_path = ""
  let mut policy_out_path = ""
  let mut target_dir_opt : String? = None
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--package" {
      if i + 1 >= args.length() {
        return (2, "error: --package requires a directory path")
      }
      pkg_path = args[i + 1]
      i = i + 2
    } else if a == "--prelude" {
      if i + 1 >= args.length() {
        return (2, "error: --prelude requires 'default' or 'machine-int'")
      }
      prelude_arg = args[i + 1]
      i = i + 2
    } else if a == "--output" || a == "-o" {
      if i + 1 >= args.length() {
        return (2, "error: --output requires a file path")
      }
      output_path = args[i + 1]
      i = i + 2
    } else if a == "--policy-out" {
      if i + 1 >= args.length() {
        return (2, "error: --policy-out requires a file path")
      }
      policy_out_path = args[i + 1]
      i = i + 2
    } else if a == "--target-dir" {
      if i + 1 >= args.length() {
        return (2, "error: --target-dir requires a directory path")
      }
      target_dir_opt = Some(args[i + 1])
      i = i + 2
    } else if !a.has_prefix("-") && pkg_path == "" {
      pkg_path = a
      i = i + 1
    } else {
      return (
        2,
        "Usage: mars1 prove-receipt --package <pkg_dir> [--prelude default|machine-int] [--output <receipt.json>] [--policy-out <policy.json>] [--target-dir <dir>]",
      )
    }
  }
  if pkg_path == "" {
    return (
      2,
      "Usage: mars1 prove-receipt --package <pkg_dir> [--prelude default|machine-int] [--output <receipt.json>] [--policy-out <policy.json>] [--target-dir <dir>]",
    )
  }
  let res = match produce_live_proof_receipt(pkg_path, prelude_arg, target_dir_opt) {
    Ok(x) => x
    Err(e) => return (2, e)
  }
  let json_out = pr_receipt_to_json(res)
  if output_path.length() > 0 {
    ignore(host_mkdir_p(path_dirname(output_path)))
    match write_text_checked(output_path, json_out + "\n") {
      Ok(_) => ()
      Err(e) => return (2, "error: " + e)
    }
  }
  if policy_out_path.length() > 0 {
    let pol = pr_build_policy_from_output(res)
    ignore(host_mkdir_p(path_dirname(policy_out_path)))
    match
      write_text_checked(
        policy_out_path,
        pr_policy_to_json(res.receipt.package_name, pol) + "\n",
      ) {
      Ok(_) => ()
      Err(e) => return (2, "error: " + e)
    }
  }
  let mut all_proved = res.prove_exit_code == 0 &&
    res.summary_failed == 0 &&
    !res.receipt.goals.is_empty() &&
    res.receipt.whyml_digest.length() > 0
  if all_proved {
    for g in res.receipt.goals {
      if g.verdict != @receipts.Proved || !g.assumptions.is_empty() {
        all_proved = false
      }
    }
  }
  (if all_proved { 0 } else { 1 }, json_out)
}

///|
/// Subcommand:
/// `mars1 verify-proof-receipt --receipt <receipt.json> --policy <policy.json> [--dep-receipt <file.json>]... [--dep-policy <file.json>]... [--format json]`
fn exec_verify_proof_receipt(args : Array[String]) -> (Int, String) {
  let mut receipt_path = ""
  let mut policy_path = ""
  let dep_receipt_paths : Array[String] = []
  let dep_policy_paths : Array[String] = []
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--receipt" {
      if i + 1 >= args.length() {
        return (2, "error: --receipt requires a file path")
      }
      receipt_path = args[i + 1]
      i = i + 2
    } else if a == "--policy" {
      if i + 1 >= args.length() {
        return (2, "error: --policy requires a file path")
      }
      policy_path = args[i + 1]
      i = i + 2
    } else if a == "--dep-receipt" {
      if i + 1 >= args.length() {
        return (2, "error: --dep-receipt requires a file path")
      }
      dep_receipt_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--dep-policy" {
      if i + 1 >= args.length() {
        return (2, "error: --dep-policy requires a file path")
      }
      dep_policy_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--format" {
      if i + 1 >= args.length() {
        return (2, "error: --format requires json")
      }
      i = i + 2
    } else if a == "--json" {
      i = i + 1
    } else {
      return (
        2,
        "Usage: mars1 verify-proof-receipt --receipt <file.json> --policy <policy.json> [--dep-receipt <file.json>]... [--dep-policy <file.json>]... [--format json]",
      )
    }
  }
  if receipt_path == "" || policy_path == "" {
    return (
      2,
      "Usage: mars1 verify-proof-receipt --receipt <file.json> --policy <policy.json> [--dep-receipt <file.json>]... [--dep-policy <file.json>]... [--format json]",
    )
  }
  let rec_txt = @fs.read_file_to_string(receipt_path) catch {
    _ => return (2, "error: cannot read receipt file: " + receipt_path)
  }
  let pol_txt = @fs.read_file_to_string(policy_path) catch {
    _ => return (2, "error: cannot read policy file: " + policy_path)
  }
  let receipt = match pr_parse_receipt_json(rec_txt) {
    Ok(r) => r
    Err(e) => return (2, e)
  }
  let (_, policy) = match pr_parse_policy_json(pol_txt) {
    Ok(p) => p
    Err(e) => return (2, e)
  }
  let dep_receipts : Array[@receipts.ProofReceipt] = []
  for dp in dep_receipt_paths {
    let txt = @fs.read_file_to_string(dp) catch {
      _ => return (2, "error: cannot read dependency receipt: " + dp)
    }
    match pr_parse_receipt_json(txt) {
      Ok(r) => dep_receipts.push(r)
      Err(e) => return (2, e)
    }
  }
  let dep_policies : Array[(String, @receipts.ProofGatePolicy)] = []
  for dpp in dep_policy_paths {
    let txt = @fs.read_file_to_string(dpp) catch {
      _ => return (2, "error: cannot read dependency policy: " + dpp)
    }
    match pr_parse_policy_json(txt) {
      Ok((pkg, pol)) => dep_policies.push((pkg, pol))
      Err(e) => return (2, e)
    }
  }
  let vres = @receipts.validate_proof_receipt_with_deps(
    receipt, policy, dep_receipts, dep_policies,
  )
  let out_json = pr_validation_result_to_json(vres)
  (if vres.ok { 0 } else { 1 }, out_json)
}
