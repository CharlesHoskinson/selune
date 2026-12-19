///|
/// Pure MoonBit live `moon prove` receipt producer, independent verifier-owned
/// policy deriver, and strict validator CLI (`mars1 derive-proof-policy`,
/// `mars1 prove-receipt`, `mars1 verify-proof-receipt`, and receipt-backed
/// `x-moonprove` checking). Zero Python dependency; project-agnostic.

///|
struct LiveProofReceiptOutput {
  receipt : @receipts.ProofReceipt
  prove_exit_code : Int
  raw_log : String
  solver_path : String
  solver_sha256 : String
  leaf_goal_count : Int
  failure_task_pretty_by_goal : Map[String, String]
}

///|
struct DerivedPolicyOutput {
  package_name : String
  policy : @receipts.ProofGatePolicy
}

///|
struct ExtractedWhymlDecl {
  symbol : String
  mlw_line : Int
  contract_digest : String
}

///|
struct Why3LeafGoal {
  goal_id : String
  verdict : @receipts.ProofGoalVerdict
}

///|
struct Why3SessionParsed {
  leaves : Array[Why3LeafGoal]
  session_mlw_rel_path : String
  skipped_obsolete_proofs : Int
}

///|
struct Why3GoalFrame {
  goal_id : String
  mut has_transf : Bool
  statuses : Array[String]
}

///|
struct MoonPkgImport {
  package_path : String
  alias_name : String
}

///|
struct EmitPlanEntry {
  pkg_name : String
  whyml_path : String
  dep_proofs : Array[(String, String)]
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
/// Canonical UTF-8 byte-lexicographic string comparison matching `LC_ALL=C sort`.
/// MoonBit's built-in `String::op_lt` orders shorter strings first (shortlex), which
/// diverges from external `sha256sum` / `LC_ALL=C sort` pipelines (`B6.3` / `C4`).
fn pr_compare_lex(a : String, b : String) -> Int {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  let min_len = if ba.length() < bb.length() { ba.length() } else { bb.length() }
  for i = 0; i < min_len; i = i + 1 {
    let ca = ba[i].to_int()
    let cb = bb[i].to_int()
    if ca != cb {
      return if ca < cb { -1 } else { 1 }
    }
  }
  if ba.length() < bb.length() {
    -1
  } else if ba.length() > bb.length() {
    1
  } else {
    0
  }
}

///|
/// Sort strings in canonical UTF-8 byte-lexicographic (`LC_ALL=C sort`) order.
fn pr_sort_strings(xs : Array[String]) -> Array[String] {
  let out = xs.copy()
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      if pr_compare_lex(out[j], out[i]) < 0 {
        let tmp = out[i]
        out[i] = out[j]
        out[j] = tmp
      }
    }
  }
  out
}

///|
fn pr_dedup_sorted_strings(xs : Array[String]) -> Array[String] {
  let sorted = pr_sort_strings(xs)
  let out : Array[String] = []
  for s in sorted {
    if out.is_empty() || out[out.length() - 1] != s {
      out.push(s)
    }
  }
  out
}

///|
fn pr_replace_all(haystack : String, needle : String, repl : String) -> String {
  if needle.length() == 0 || !haystack.contains(needle) {
    return haystack
  }
  let sb = StringBuilder(capacity=haystack.length() + repl.length())
  let hlen = haystack.length()
  let nlen = needle.length()
  let mut i = 0
  while i < hlen {
    if i + nlen <= hlen && haystack[i:i + nlen].to_owned() == needle {
      sb.write_string(repl)
      i = i + nlen
    } else {
      sb.write_string(haystack[i:i + 1].to_owned())
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn pr_xml_unescape(s : String) -> String {
  let mut out = pr_replace_all(s, "&#39;", "'")
  out = pr_replace_all(out, "&apos;", "'")
  out = pr_replace_all(out, "&quot;", "\"")
  out = pr_replace_all(out, "&lt;", "<")
  out = pr_replace_all(out, "&gt;", ">")
  out = pr_replace_all(out, "&amp;", "&")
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
fn pr_is_mbt_ident_char(cp : Int) -> Bool {
  (cp >= 97 && cp <= 122) ||
  (cp >= 65 && cp <= 90) ||
  (cp >= 48 && cp <= 57) ||
  cp == 95
}

///|
fn pr_path_basename(p : String) -> String {
  let mut last_slash = -1
  for i = 0; i < p.length(); i = i + 1 {
    if p[i].to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash < 0 {
    p
  } else {
    p[last_slash + 1:].to_owned()
  }
}

///|
fn pr_default_pkg_alias(pkg_path : String) -> String {
  let base = pr_path_basename(pkg_path)
  match base.split_once("@") {
    Some((name, _)) => name.to_owned()
    None => base
  }
}

///|
fn pr_strip_version_suffix(pkg_path : String) -> String {
  match pkg_path.split_once("@") {
    Some((name, _)) => name.to_owned()
    None => pkg_path
  }
}

///|
fn pr_is_external_stdlib_pkg(pkg_path : String) -> Bool {
  pkg_path.has_prefix("moonbitlang/")
}

///|
/// Extract the first prover executable path from a Why3 configuration file
/// (supports both MoonBit's `[partial_prover]` `path = "<exe>"` and standard
/// Why3 `[prover]` `command = "<exe> ..."`), preferring `z3` when multiple provers are declared.
fn pr_extract_solver_from_why3_conf(cfg_path : String) -> String {
  if cfg_path == "" {
    return ""
  }
  let txt = @fs.read_file_to_string(cfg_path) catch { _ => return "" }
  let mut first_cmd = ""
  let mut z3_cmd = ""
  for raw_line in split_lines_lf(txt) {
    let line = trim_str(raw_line)
    let val = if line.has_prefix("path") && line.contains("=") {
      pr_parse_quoted_assignment(line, "path")
    } else if line.has_prefix("command") && line.contains("=") {
      pr_parse_quoted_assignment(line, "command")
    } else {
      ""
    }
    if val != "" {
      let mut end = 0
      while end < val.length() && val.code_unit_at(end).to_int() != 32 {
        end = end + 1
      }
      let bin_tok = val[0:end].to_owned()
      if bin_tok != "" {
        if first_cmd == "" {
          first_cmd = bin_tok
        }
        if z3_cmd == "" &&
          (bin_tok == "z3" || bin_tok.has_suffix("/z3") || bin_tok.contains("z3")) {
          z3_cmd = bin_tok
        }
      }
    }
  }
  let chosen = if z3_cmd != "" { z3_cmd } else { first_cmd }
  if chosen == "" {
    return ""
  }
  if chosen.contains("/") {
    let is_f = @fs.is_file(chosen) catch { _ => false }
    if is_f {
      host_realpath(chosen)
    } else {
      chosen
    }
  } else {
    let resolved = host_which(chosen)
    if resolved != "" {
      host_realpath(resolved)
    } else {
      chosen
    }
  }
}

///|
fn pr_detect_tool_versions(
  moon_exe : String,
  mod_root : String,
  why3_config_opt : String?,
) -> (String, String, String, String, String, String) {
  let mut toolchain_ver = ""
  let mut core_ver = ""
  let (mv_rc, mv_out, _) = run_capture([moon_exe, "version", "--all"], mod_root, [])
  if mv_rc == 0 {
    for raw_line in split_lines_lf(bytes_to_string_lossy(mv_out)) {
      let line = trim_str(raw_line)
      if line.has_prefix("moonc ") {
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

  let solver_parts : Array[String] = []
  let mut primary_solver_path = ""
  match why3_config_opt {
    Some(cfg_p) => {
      let cfg_bin = pr_extract_solver_from_why3_conf(cfg_p)
      if cfg_bin != "" {
        primary_solver_path = cfg_bin
      }
    }
    None => ()
  }
  let z3_bin = if primary_solver_path != "" &&
    (primary_solver_path.has_suffix("/z3") || primary_solver_path == "z3") {
    primary_solver_path
  } else {
    host_which("z3")
  }
  if z3_bin.length() > 0 {
    if primary_solver_path == "" {
      primary_solver_path = host_realpath(z3_bin)
    }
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
    if primary_solver_path == "" {
      primary_solver_path = host_realpath(cvc5_bin)
    }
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
  let solver_sha256 = if primary_solver_path != "" {
    let (sexists, shex) = hash_file_on_disk(primary_solver_path)
    if sexists { shex } else { "" }
  } else {
    ""
  }
  (
    toolchain_ver,
    core_ver,
    why3_ver,
    solver_ver,
    primary_solver_path,
    solver_sha256,
  )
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
      let is_match = trimmed.has_prefix("pub " + needle_paren) ||
        trimmed.has_prefix("pub " + needle_gen) ||
        trimmed.has_prefix(needle_paren) ||
        trimmed.has_prefix(needle_gen)
      if is_match {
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
/// Parse all top-level `let <sym> ...`, `lemma <sym>`, `goal <sym>` declarations
/// and top-level `axiom` names from a generated WhyML `.mlw` file.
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
        let spec_buf = StringBuilder(capacity=256)
        spec_buf.write_string(line)
        spec_buf.write_char('\n')
        let mut j = i + 1
        while j < n {
          let cur = lines[j]
          if cur.has_prefix("  = ") ||
            cur == "  =" ||
            cur.has_prefix("  let ") ||
            cur.has_prefix("  lemma ") ||
            cur.has_prefix("  goal ") ||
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
          mlw_line: start_line,
          contract_digest,
        })
        i = j
        continue
      }
    }
    if line.has_prefix("  lemma ") || line.has_prefix("  goal ") {
      let prefix_len = if line.has_prefix("  lemma ") { 8 } else { 7 }
      let rest = trim_str(line[prefix_len:].to_owned())
      let mut end = 0
      while end < rest.length() && pr_is_ident_char(rest[end].to_int()) {
        end = end + 1
      }
      if end > 0 {
        let sym = rest[0:end].to_owned()
        let start_line = i + 1
        let spec_buf = StringBuilder(capacity=256)
        spec_buf.write_string(line)
        spec_buf.write_char('\n')
        let mut j = i + 1
        while j < n {
          let cur = lines[j]
          if cur.has_prefix("  let ") ||
            cur.has_prefix("  lemma ") ||
            cur.has_prefix("  goal ") ||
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
    lower.contains("outofmemory") ||
    lower.contains("highfailure") {
    @receipts.Unknown
  } else {
    @receipts.ToolError
  }
}

///|
fn pr_verdict_severity(v : @receipts.ProofGoalVerdict) -> Int {
  match v {
    @receipts.Disproved => 5
    @receipts.Timeout => 4
    @receipts.Unsupported => 3
    @receipts.Unknown => 2
    @receipts.ToolError => 1
    @receipts.Proved => 0
  }
}

///|
fn pr_xml_extract_attr(tag : String, attr_name : String) -> String {
  let needle = attr_name + "=\""
  let tlen = tag.length()
  let nlen = needle.length()
  let mut i = 0
  while i + nlen <= tlen {
    if tag[i:i + nlen].to_owned() == needle {
      // Ensure attribute boundary (preceded by space/tab/newline)
      if i == 0 ||
        tag[i - 1].to_int() == 32 ||
        tag[i - 1].to_int() == 9 ||
        tag[i - 1].to_int() == 10 {
        let start = i + nlen
        let mut j = start
        while j < tlen && tag[j].to_int() != 34 {
          j = j + 1
        }
        return pr_xml_unescape(tag[start:j].to_owned())
      }
    }
    i = i + 1
  }
  ""
}

///|
/// Extract owning MoonBit symbol from a Why3 goal/subgoal ID:
/// `"supersede_chain_path_strict'vc.0.6"` -> `"supersede_chain_path_strict"`,
/// `"admit_memory_growth'vc"` -> `"admit_memory_growth"`.
fn pr_symbol_from_why3_goal_id(goal_id : String) -> String {
  match goal_id.split_once("'vc") {
    Some((sym, _)) => sym.to_owned()
    None =>
      match goal_id.split_once(".") {
        Some((sym, _)) => sym.to_owned()
        None => goal_id
      }
  }
}

///|
/// Parse Why3's authoritative `why3session.xml` strictly:
/// - Rejects truncated/malformed XML (unclosed tags, missing `<why3session>` /
///   `</why3session>`, unclosed `<goal>` or `<proof>` stack at EOF).
/// - Rejects stale multi-`<file>` sessions (`file_count != 1`).
/// - Skips EVERY `<proof ... obsolete="true" ...>...</proof>` block so an
///   obsolete proof can NEVER be recorded as `Proved`.
/// - Records the `<path name="..."/>` sequence for cryptographic `.mlw` binding.
/// - Emits ONE positive `Why3LeafGoal` per leaf `<goal>` (without `<transf>`).
fn pr_parse_why3_session_xml(xml : String) -> Result[Why3SessionParsed, String] {
  let leaves : Array[Why3LeafGoal] = []
  let stack : Array[Why3GoalFrame] = []
  let path_parts : Array[String] = []
  let mut saw_open_session = false
  let mut saw_close_session = false
  let mut file_count = 0
  let mut in_file = false
  let mut in_obsolete_proof = false
  let mut in_proof = false
  let mut skipped_obsolete_proofs = 0
  let xlen = xml.length()
  let mut i = 0
  while i < xlen {
    if xml[i].to_int() != 60 {
      i = i + 1
      continue
    }
    let mut j = i + 1
    while j < xlen && xml[j].to_int() != 62 {
      j = j + 1
    }
    if j >= xlen {
      return Err("truncated XML tag in why3session.xml")
    }
    let tag = xml[i + 1:j].to_owned()
    let t = trim_str(tag)
    let is_self_closing = t.has_suffix("/")
    if t.has_prefix("?") || t.has_prefix("!") {
      i = j + 1
      continue
    }
    if t.has_prefix("why3session") {
      saw_open_session = true
    } else if t == "/why3session" {
      saw_close_session = true
    } else if t.has_prefix("file ") || t == "file" {
      file_count = file_count + 1
      if file_count > 1 {
        return Err("why3session.xml contains multiple <file> sections (stale session)")
      }
      in_file = !is_self_closing
    } else if t == "/file" {
      in_file = false
    } else if t.has_prefix("path ") && in_file {
      let pname = pr_xml_extract_attr(t, "name")
      if pname.length() > 0 {
        path_parts.push(pname)
      }
    } else if t.has_prefix("goal ") {
      let gname = pr_xml_extract_attr(t, "name")
      let frame : Why3GoalFrame = {
        goal_id: gname,
        has_transf: false,
        statuses: [],
      }
      if is_self_closing {
        if gname.length() > 0 {
          leaves.push({ goal_id: gname, verdict: @receipts.Unknown })
        }
      } else {
        stack.push(frame)
      }
    } else if t.has_prefix("transf ") || t == "transf" {
      if !stack.is_empty() {
        stack[stack.length() - 1].has_transf = true
      }
    } else if t.has_prefix("proof ") || t == "proof" {
      let is_obs = pr_xml_extract_attr(t, "obsolete").to_lower() == "true"
      if is_obs {
        skipped_obsolete_proofs = skipped_obsolete_proofs + 1
      }
      if !is_self_closing {
        in_proof = true
        in_obsolete_proof = is_obs
      }
    } else if t == "/proof" {
      in_proof = false
      in_obsolete_proof = false
    } else if t.has_prefix("result ") {
      if !in_obsolete_proof {
        let st = pr_xml_extract_attr(t, "status")
        if !stack.is_empty() && st.length() > 0 {
          let top = stack[stack.length() - 1]
          top.statuses.push(st)
        }
      }
    } else if t == "/goal" {
      if stack.is_empty() {
        return Err("malformed why3session.xml: unexpected </goal>")
      }
      let top = stack.pop().unwrap()
      if !top.has_transf && top.goal_id.length() > 0 {
        let mut has_valid = false
        let mut worst : @receipts.ProofGoalVerdict? = None
        for st in top.statuses {
          let v = pr_map_why3_result_verdict(st)
          if v == @receipts.Proved {
            has_valid = true
          } else {
            match worst {
              None => worst = Some(v)
              Some(prev) =>
                if pr_verdict_severity(v) > pr_verdict_severity(prev) {
                  worst = Some(v)
                }
            }
          }
        }
        let verdict = if has_valid {
          @receipts.Proved
        } else {
          match worst {
            Some(v) => v
            None => @receipts.Unknown
          }
        }
        leaves.push({ goal_id: top.goal_id, verdict })
      }
    }
    i = j + 1
  }
  if !saw_open_session || !saw_close_session {
    return Err("truncated or malformed why3session.xml: missing <why3session> bounds")
  }
  if !stack.is_empty() || in_proof || in_file {
    return Err("truncated why3session.xml: unclosed elements at EOF")
  }
  if file_count != 1 {
    return Err("why3session.xml must contain exactly one <file> section")
  }
  let session_mlw_rel_path = join_sep(path_parts, "/")
  Ok({ leaves, session_mlw_rel_path, skipped_obsolete_proofs })
}

///|
/// Cryptographically bind a parsed `why3session.xml` to the freshly emitted
/// `.mlw` file digest by resolving its `<path>` elements relative to `xml_path`.
fn pr_verify_session_whyml_binding(
  xml_path : String,
  parsed : Why3SessionParsed,
  expected_whyml_digest : String,
) -> Bool {
  if expected_whyml_digest.length() == 0 ||
    parsed.session_mlw_rel_path.length() == 0 {
    return false
  }
  let resolved = host_realpath(
    resolve_rel_path(path_dirname(xml_path), parsed.session_mlw_rel_path),
  )
  let (ok, sha) = hash_file_on_disk(resolved)
  ok && sha == expected_whyml_digest
}

///|
fn pr_json_int_field(m : Map[String, Json], key : String) -> Int {
  match m.get(key) {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
}

///|
fn pr_append_task_pretty(
  m : Map[String, String],
  key : String,
  task_pretty : String,
) -> Unit {
  if key.length() == 0 || task_pretty.length() == 0 {
    return
  }
  match m.get(key) {
    Some(prev) =>
      if !prev.contains(task_pretty) {
        m[key] = prev + "\n" + task_pretty
      }
    None => m[key] = task_pretty
  }
}

///|
fn pr_parse_proof_json_report(
  text : String,
) -> (Bool, Int, Int, Map[String, @receipts.ProofGoalVerdict], Map[String, String]) {
  let failures : Map[String, @receipts.ProofGoalVerdict] = Map([])
  let failure_tasks : Map[String, String] = Map([])
  let parsed = @json.parse(text) catch {
    _ => return (false, 0, 1, failures, failure_tasks)
  }
  match parsed {
    Object(root) => {
      let result_str = json_str_field(root, "result")
      let mut valid_cnt = 0
      let mut failed_cnt = 0
      if result_str == "harness_error" {
        failed_cnt = 1
        let hmsg = json_str_field(root, "message")
        if hmsg.length() > 0 {
          pr_append_task_pretty(failure_tasks, "__harness_error__", hmsg)
        }
      }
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
                let fname = json_str_field(fm, "full_name")
                let rstr = json_str_field(fm, "result")
                let tp = json_str_field(fm, "task_pretty")
                if gname.length() > 0 {
                  failures[gname] = pr_map_why3_result_verdict(rstr)
                  pr_append_task_pretty(failure_tasks, gname, tp)
                }
                if fname.length() > 0 && fname != gname {
                  pr_append_task_pretty(failure_tasks, fname, tp)
                }
              }
              _ => ()
            }
          }
        _ => ()
      }
      let ok = result_str == "success" && failed_cnt == 0 && failures.is_empty()
      (ok, valid_cnt, failed_cnt, failures, failure_tasks)
    }
    _ => (false, 0, 1, failures, failure_tasks)
  }
}

///|
fn pr_collect_verif_artifacts_rec(
  dir : String,
  mlw_out : Array[String],
  json_out : Array[String],
  session_xml_out : Array[String],
) -> Unit {
  let entries = @fs.read_dir(dir) catch { _ => return }
  for ent in entries {
    if ent == "." || ent == ".." {
      continue
    }
    let full = resolve_rel_path(dir, ent)
    let is_d = @fs.is_dir(full) catch { _ => false }
    if is_d {
      pr_collect_verif_artifacts_rec(full, mlw_out, json_out, session_xml_out)
    } else if ent.has_suffix(".mlw") {
      mlw_out.push(full)
    } else if ent.has_suffix(".proof.json") {
      json_out.push(full)
    } else if ent == "why3session.xml" {
      session_xml_out.push(full)
    }
  }
}

///|
/// Parse production `import { ... }` entries from a `moon.pkg` file (supports
/// both MoonBit 1.0 RC1 DSL `import { "pkg" @alias, }` — skipping `for "test"`
/// and `for "wbtest"` blocks — and JSON `"import": [...]`).
fn pr_parse_moon_pkg_imports(pkg_text : String) -> Array[MoonPkgImport] {
  let out : Array[MoonPkgImport] = []
  let trimmed_all = trim_str(pkg_text)
  if trimmed_all.has_prefix("{") {
    let parsed = @json.parse(trimmed_all) catch { _ => return out }
    match parsed {
      Object(root) =>
        match root.get("import") {
          Some(Array(arr)) =>
            for item in arr {
              match item {
                String(s) => {
                  let clean = pr_strip_version_suffix(s)
                  if clean.length() > 0 {
                    out.push({
                      package_path: clean,
                      alias_name: pr_default_pkg_alias(clean),
                    })
                  }
                }
                Object(im) => {
                  let p = pr_strip_version_suffix(json_str_field(im, "path"))
                  let a = json_str_field(im, "alias")
                  if p.length() > 0 {
                    out.push({
                      package_path: p,
                      alias_name: if a.length() > 0 {
                        a
                      } else {
                        pr_default_pkg_alias(p)
                      },
                    })
                  }
                }
                _ => ()
              }
            }
          _ => ()
        }
      _ => ()
    }
    return out
  }

  let lines = split_lines_lf(pkg_text)
  let n = lines.length()
  let mut i = 0
  while i < n {
    let line = trim_str(lines[i])
    if line.has_prefix("import") && line.contains("{") {
      // Collect the entire `import { ... }` block and check whether the closing
      // `}` line has `for "test"` or `for "wbtest"`.
      let block_entries : Array[MoonPkgImport] = []
      let mut is_test_only = line.contains("for \"test\"") ||
        line.contains("for \"wbtest\"")
      let mut j = i + 1
      while j < n {
        let cur = trim_str(lines[j])
        if cur.has_prefix("}") {
          if cur.contains("for \"test\"") || cur.contains("for \"wbtest\"") {
            is_test_only = true
          }
          break
        }
        // Parse `"pkg/path"` optionally followed by `@alias`
        if cur.has_prefix("\"") {
          let mut qend = 1
          while qend < cur.length() && cur[qend].to_int() != 34 {
            qend = qend + 1
          }
          if qend > 1 && qend < cur.length() {
            let pkg_path = pr_strip_version_suffix(cur[1:qend].to_owned())
            let after = trim_str(cur[qend + 1:].to_owned())
            let mut alias_name = pr_default_pkg_alias(pkg_path)
            if after.has_prefix("@") {
              let mut aend = 1
              while aend < after.length() &&
                pr_is_mbt_ident_char(after[aend].to_int()) {
                aend = aend + 1
              }
              if aend > 1 {
                alias_name = after[1:aend].to_owned()
              }
            }
            if pkg_path.length() > 0 {
              block_entries.push({ package_path: pkg_path, alias_name })
            }
          }
        }
        j = j + 1
      }
      if !is_test_only {
        for e in block_entries {
          out.push(e)
        }
      }
      i = j + 1
      continue
    }
    i = i + 1
  }
  out
}

///|
/// Parse `members = [ "...", ... ]` from a `moon.work` file if present.
fn pr_parse_moon_work_members(mod_root : String) -> Array[String] {
  let out : Array[String] = []
  let work_path = resolve_rel_path(mod_root, "moon.work")
  let exists = @fs.is_file(work_path) catch { _ => false }
  if !exists {
    return out
  }
  let txt = @fs.read_file_to_string(work_path) catch { _ => return out }
  let tlen = txt.length()
  let mut i = 0
  let mut in_members = false
  while i < tlen {
    if !in_members {
      if i + 7 <= tlen && txt[i:i + 7].to_owned() == "members" {
        in_members = true
        i = i + 7
        continue
      }
      i = i + 1
      continue
    }
    let ch = txt[i].to_int()
    if ch == 93 {
      break
    }
    if ch == 34 {
      let mut j = i + 1
      while j < tlen && txt[j].to_int() != 34 {
        j = j + 1
      }
      if j > i + 1 && j < tlen {
        out.push(txt[i + 1:j].to_owned())
      }
      i = j + 1
      continue
    }
    i = i + 1
  }
  out
}

///|
/// Resolve a local imported package path (same-module subpackage or `moon.work`
/// sibling module) to its directory on disk, returning `None` for external deps.
fn pr_resolve_local_dep_dir(
  mod_root : String,
  mod_name : String,
  imp_pkg : String,
) -> String? {
  if pr_is_external_stdlib_pkg(imp_pkg) {
    return None
  }
  // 1. Same module (root or subpackage)
  if imp_pkg == mod_name {
    return Some(mod_root)
  }
  if imp_pkg.has_prefix(mod_name + "/") {
    let sub = imp_pkg[mod_name.length() + 1:].to_owned()
    let cand = resolve_rel_path(mod_root, sub)
    let ok = @fs.is_dir(cand) catch { _ => false }
    if ok {
      return Some(host_realpath(cand))
    }
  }
  // 2. Sibling module declared in moon.work
  let members = pr_parse_moon_work_members(mod_root)
  for m in members {
    let mdir = host_realpath(resolve_rel_path(mod_root, m))
    let mmod = resolve_rel_path(mdir, "moon.mod")
    let has_mod = @fs.is_file(mmod) catch { _ => false }
    if !has_mod {
      continue
    }
    let mtxt = @fs.read_file_to_string(mmod) catch { _ => "" }
    let mname = pr_parse_quoted_assignment(mtxt, "name")
    if mname == imp_pkg {
      return Some(mdir)
    }
    if mname.length() > 0 && imp_pkg.has_prefix(mname + "/") {
      let sub = imp_pkg[mname.length() + 1:].to_owned()
      let cand = resolve_rel_path(mdir, sub)
      let ok = @fs.is_dir(cand) catch { _ => false }
      if ok {
        return Some(host_realpath(cand))
      }
    }
  }
  None
}

///|
/// Split a `moon prove --dry-run` command line into argv tokens respecting
/// single and double quotes, substituting `$MOON_HOME` with `moon_home`.
fn pr_split_shell_argv(line : String, moon_home : String) -> Array[String] {
  let toks : Array[String] = []
  let sb = StringBuilder(capacity=64)
  let mut in_tok = false
  let mut quote = 0
  let n = line.length()
  for i = 0; i < n; i = i + 1 {
    let cp = line[i].to_int()
    if quote != 0 {
      if cp == quote {
        quote = 0
      } else {
        sb.write_string(line[i:i + 1].to_owned())
      }
    } else if cp == 39 || cp == 34 {
      quote = cp
      in_tok = true
    } else if cp == 32 || cp == 9 || cp == 10 || cp == 13 {
      if in_tok {
        toks.push(pr_replace_all(sb.to_string(), "$MOON_HOME", moon_home))
        sb.reset()
        in_tok = false
      }
    } else {
      sb.write_string(line[i:i + 1].to_owned())
      in_tok = true
    }
  }
  if in_tok {
    toks.push(pr_replace_all(sb.to_string(), "$MOON_HOME", moon_home))
  }
  toks
}

///|
/// Run `moon prove --dry-run` to obtain the compiler's exact `-emit-only` plan
/// (with zero SMT proving!) and parse each `moonc-prove ... -emit-only` entry.
fn pr_query_emit_plan(
  moon_exe : String,
  moon_home : String,
  mod_root : String,
  rel_pkg : String,
  target_dir : String,
) -> Result[Array[EmitPlanEntry], String] {
  let cmd : Array[String] = [
    moon_exe, "prove", "--dry-run", "--target-dir", target_dir,
  ]
  if rel_pkg.length() > 0 && rel_pkg != "." {
    cmd.push(rel_pkg)
  }
  let (rc, out_b, err_s) = run_capture(cmd, mod_root, [])
  let combined = bytes_to_string_lossy(out_b) + "\n" + err_s
  if rc != 0 {
    return Err(
      "error: moon prove --dry-run failed (rc=" +
      rc.to_string() +
      "): " +
      trim_str(combined),
    )
  }
  let entries : Array[EmitPlanEntry] = []
  for raw_line in split_lines_lf(combined) {
    let line = trim_str(raw_line)
    if !line.has_prefix("moonc-prove ") || !line.contains("-emit-only") {
      continue
    }
    let raw_toks = pr_split_shell_argv(line, moon_home)
    if raw_toks.is_empty() {
      continue
    }
    let mut pkg_name = ""
    let mut whyml_path = ""
    let dep_proofs : Array[(String, String)] = []
    let mut i = 1
    while i < raw_toks.length() {
      let tok = raw_toks[i]
      if tok == "-pkg" && i + 1 < raw_toks.length() {
        pkg_name = raw_toks[i + 1]
      } else if tok == "-whyml-output-path" && i + 1 < raw_toks.length() {
        whyml_path = raw_toks[i + 1]
      } else if tok == "-dep-proof" && i + 1 < raw_toks.length() {
        match raw_toks[i + 1].split_once(":") {
          Some((dp, stem)) => dep_proofs.push((dp.to_owned(), stem.to_owned()))
          None => ()
        }
      }
      i = i + 1
    }
    entries.push({ pkg_name, whyml_path, dep_proofs })
  }
  Ok(entries)
}

///|
/// Scan a WhyML file for all symbols called through an imported WhyML module
/// alias (e.g. `use pkg_5_probe_..._dep.Pkg_..._dep as Alias` -> `Alias.<sym>`).
fn pr_find_whyml_imported_symbols(
  caller_mlw : String,
  dep_mlw_stem : String,
) -> Array[String] {
  let aliases : Array[String] = []
  let use_prefix = "use " + dep_mlw_stem + "."
  for raw_line in split_lines_lf(caller_mlw) {
    let line = trim_str(raw_line)
    if line.has_prefix(use_prefix) {
      match line.split_once(" as ") {
        Some((_, al)) => {
          let a = trim_str(al.to_owned())
          if a.length() > 0 {
            aliases.push(a)
          }
        }
        None => ()
      }
    }
  }
  let syms : Array[String] = []
  let clen = caller_mlw.length()
  for al in aliases {
    let needle = al + "."
    let nlen = needle.length()
    let mut i = 0
    while i + nlen <= clen {
      if caller_mlw[i:i + nlen].to_owned() == needle {
        let start = i + nlen
        let mut j = start
        while j < clen && pr_is_ident_char(caller_mlw[j].to_int()) {
          j = j + 1
        }
        if j > start {
          let sym = caller_mlw[start:j].to_owned()
          if sym.length() > 0 {
            syms.push(sym)
          }
        }
        i = j
      } else {
        i = i + 1
      }
    }
  }
  pr_dedup_sorted_strings(syms)
}

///|
/// Scan `.mbt` source files for `@<alias>.<sym>` references.
fn pr_find_mbt_alias_symbols(
  mbt_sources : Array[(String, String)],
  alias_name : String,
) -> Array[String] {
  let syms : Array[String] = []
  let needle = "@" + alias_name + "."
  let nlen = needle.length()
  for pair in mbt_sources {
    let txt = pair.1
    let tlen = txt.length()
    let mut i = 0
    while i + nlen <= tlen {
      if txt[i:i + nlen].to_owned() == needle {
        let start = i + nlen
        let mut j = start
        while j < tlen && pr_is_mbt_ident_char(txt[j].to_int()) {
          j = j + 1
        }
        if j > start {
          let sym = txt[start:j].to_owned()
          if sym.length() > 0 {
            syms.push(sym)
          }
        }
        i = j
      } else {
        i = i + 1
      }
    }
  }
  pr_dedup_sorted_strings(syms)
}

///|
/// Fallback contract digest for a local imported package without an emitted `.mlw`
/// (hashes the exported signature in `pkg.generated.mbti` or `pub fn` in `.mbt`).
fn pr_hash_local_dep_contract_surface(dep_dir : String, sym : String) -> String {
  let mbti_path = resolve_rel_path(dep_dir, "pkg.generated.mbti")
  let has_mbti = @fs.is_file(mbti_path) catch { _ => false }
  if has_mbti {
    let mbti_txt = @fs.read_file_to_string(mbti_path) catch { _ => "" }
    if sym == "*" {
      return pr_sha256_utf8_hex(
        "mbti-surface-v1:" + pr_normalize_ws(mbti_txt),
      )
    }
    let needle1 = "pub fn " + sym + "("
    let needle2 = "pub fn " + sym + "["
    for raw_line in split_lines_lf(mbti_txt) {
      let line = trim_str(raw_line)
      if line.has_prefix(needle1) || line.has_prefix(needle2) {
        return pr_sha256_utf8_hex(
          "mbti-contract-v1:" + pr_normalize_ws(line),
        )
      }
    }
  }
  let entries = @fs.read_dir(dep_dir) catch { _ => [] }
  let mbt_names : Array[String] = []
  for ent in entries {
    if ent.has_suffix(".mbt") &&
      !ent.has_suffix("_wbtest.mbt") &&
      !ent.has_suffix("_test.mbt") {
      mbt_names.push(ent)
    }
  }
  let sorted = pr_sort_strings(mbt_names)
  let all_sb = StringBuilder(capacity=512)
  for name in sorted {
    let txt = @fs.read_file_to_string(resolve_rel_path(dep_dir, name)) catch {
      _ => ""
    }
    if sym == "*" {
      all_sb.write_string(name)
      all_sb.write_char(':')
      all_sb.write_string(pr_normalize_ws(txt))
      all_sb.write_char('\n')
    } else {
      let lines = split_lines_lf(txt)
      for i = 0; i < lines.length(); i = i + 1 {
        let t = trim_str(lines[i])
        if t.has_prefix("pub fn " + sym + "(") ||
          t.has_prefix("pub fn " + sym + "[") {
          let sig_sb = StringBuilder(capacity=256)
          let mut j = i
          while j < lines.length() {
            sig_sb.write_string(lines[j])
            sig_sb.write_char('\n')
            if lines[j].contains("{") && !lines[j].contains("where") {
              break
            }
            j = j + 1
          }
          return pr_sha256_utf8_hex(
            "mbt-contract-v1:" + pr_normalize_ws(sig_sb.to_string()),
          )
        }
      }
    }
  }
  pr_sha256_utf8_hex("mbt-surface-v1:" + all_sb.to_string())
}

///|
/// Enumerate the EXACT Why3 split-leaf goal IDs for a local proof package under
/// `prelude_arg` in a fresh isolated temp directory (ignoring solver verdicts).
/// Returns a map from owning MoonBit symbol -> ordered leaf goal IDs.
fn pr_enumerate_pkg_leaf_goals(
  dep_dir : String,
  prelude_arg : String,
) -> Map[String, Array[String]] {
  let by_sym : Map[String, Array[String]] = Map([])
  let moon_pkg_p = resolve_rel_path(dep_dir, "moon.pkg")
  let pkg_txt = @fs.read_file_to_string(moon_pkg_p) catch { _ => return by_sym }
  if !pkg_txt.contains("proof_enabled") {
    return by_sym
  }
  let info = match pr_resolve_proof_package(dep_dir, prelude_arg) {
    Ok(x) => x
    Err(_) => return by_sym
  }
  let tmp_dir = match host_mkdtemp("mars-dep-leaves-") {
    Some(d) => d
    None => return by_sym
  }
  let mut expected_mlw = ""
  match
    pr_query_emit_plan(
      info.moon_exe,
      info.moon_home,
      info.mod_root,
      info.rel_pkg,
      tmp_dir,
    ) {
    Ok(plan) =>
      for entry in plan {
        if entry.pkg_name == info.package_name {
          expected_mlw = entry.whyml_path
        }
      }
    Err(_) => ()
  }
  let cmd : Array[String] = [
    info.moon_exe, "prove", "--deny-warn", "--target-dir", tmp_dir,
  ]
  if info.rel_pkg.length() > 0 && info.rel_pkg != "." {
    cmd.push(info.rel_pkg)
  }
  let extra_env : Array[(String, String)] = if info.prelude_dir.length() > 0 {
    [("MOON_PROVE_PRELUDE_OVERRIDE", info.prelude_dir)]
  } else {
    []
  }
  // Ignore solver exit status and verdicts; extract ONLY deterministic task leaf IDs.
  ignore(run_capture(cmd, info.mod_root, extra_env))
  let verif_root = resolve_rel_path(tmp_dir, "verif")
  let target_vdir = if expected_mlw.length() > 0 {
    path_dirname(expected_mlw)
  } else {
    verif_root
  }
  let mlws : Array[String] = []
  let jsons : Array[String] = []
  let xmls : Array[String] = []
  pr_collect_verif_artifacts_rec(target_vdir, mlws, jsons, xmls)
  let target_mlw_files : Array[String] = if expected_mlw.length() > 0 {
    let ok = @fs.is_file(expected_mlw) catch { _ => false }
    if ok { [expected_mlw] } else { pr_sort_strings(mlws) }
  } else {
    pr_sort_strings(mlws)
  }
  let (_, whyml_dig) = if target_mlw_files.is_empty() {
    (false, "")
  } else {
    pr_concat_file_bytes_sha256(target_mlw_files)
  }
  let sorted_xmls = pr_sort_strings(xmls)
  if sorted_xmls.length() == 1 {
    let xf = sorted_xmls[0]
    let xtxt = @fs.read_file_to_string(xf) catch { _ => "" }
    match pr_parse_why3_session_xml(xtxt) {
      Ok(parsed) =>
        if pr_verify_session_whyml_binding(xf, parsed, whyml_dig) {
          for lg in parsed.leaves {
            let sym = pr_symbol_from_why3_goal_id(lg.goal_id)
            match by_sym.get(sym) {
              Some(arr) => arr.push(lg.goal_id)
              None => by_sym[sym] = [lg.goal_id]
            }
          }
        }
      Err(_) => ()
    }
  }
  host_rm_rf(tmp_dir)
  by_sym
}

///|
/// Extract real `dependencies` and `imported_contracts` for a package from:
/// - its `moon.pkg` imports (resolved via `mod_root`/`moon.work`),
/// - compiler `-dep-proof <dep_pkg>:<dep_mlw_stem>` mappings & emitted dependency `.mlw`s,
/// - WhyML `use` references in the caller's `.mlw`, and `@alias.sym` calls in `.mbt`,
/// - exact split-leaf goal IDs enumerated per imported proof dependency symbol.
fn pr_extract_deps_and_imports(
  mod_root : String,
  mod_name : String,
  moon_pkg_txt : String,
  mbt_sources : Array[(String, String)],
  caller_mlw_txt : String,
  dep_proof_pairs : Array[(String, String)],
  verif_mlw_by_stem : Map[String, String],
  dep_receipt_digests : Map[String, String],
  prelude_arg : String,
) -> (Array[String], Array[@receipts.ImportedContractRef]) {
  let pkg_imports = pr_parse_moon_pkg_imports(moon_pkg_txt)
  let dep_names_raw : Array[String] = []
  let alias_by_pkg : Map[String, String] = Map([])
  let dir_by_pkg : Map[String, String] = Map([])

  for imp in pkg_imports {
    match pr_resolve_local_dep_dir(mod_root, mod_name, imp.package_path) {
      Some(dep_dir) => {
        dep_names_raw.push(imp.package_path)
        alias_by_pkg[imp.package_path] = imp.alias_name
        dir_by_pkg[imp.package_path] = dep_dir
      }
      None => ()
    }
  }
  let stem_by_pkg : Map[String, String] = Map([])
  for pair in dep_proof_pairs {
    let dp = pair.0
    let stem = pair.1
    if !pr_is_external_stdlib_pkg(dp) {
      dep_names_raw.push(dp)
      stem_by_pkg[dp] = stem
      match dir_by_pkg.get(dp) {
        None =>
          match pr_resolve_local_dep_dir(mod_root, mod_name, dp) {
            Some(d) => dir_by_pkg[dp] = d
            None => ()
          }
        Some(_) => ()
      }
    }
  }

  let dependencies = pr_dedup_sorted_strings(dep_names_raw)
  let imported_contracts : Array[@receipts.ImportedContractRef] = []

  for dep_pkg in dependencies {
    let alias_name = alias_by_pkg.get(dep_pkg).unwrap_or(pr_default_pkg_alias(dep_pkg))
    let receipt_digest = dep_receipt_digests.get(dep_pkg).unwrap_or("")
    let dep_decls_by_sym : Map[String, ExtractedWhymlDecl] = Map([])
    let syms_raw : Array[String] = []

    match stem_by_pkg.get(dep_pkg) {
      Some(stem) => {
        for s in pr_find_whyml_imported_symbols(caller_mlw_txt, stem) {
          syms_raw.push(s)
        }
        match verif_mlw_by_stem.get(stem) {
          Some(dep_mlw_path) => {
            let dtxt = @fs.read_file_to_string(dep_mlw_path) catch { _ => "" }
            let (decls, _) = pr_parse_whyml_decls(dtxt)
            for d in decls {
              dep_decls_by_sym[d.symbol] = d
            }
          }
          None => ()
        }
      }
      None => ()
    }
    for s in pr_find_mbt_alias_symbols(mbt_sources, alias_name) {
      syms_raw.push(s)
    }
    let syms = pr_dedup_sorted_strings(syms_raw)
    let dep_leaf_map : Map[String, Array[String]] = match dir_by_pkg.get(dep_pkg) {
      Some(dep_dir) => pr_enumerate_pkg_leaf_goals(dep_dir, prelude_arg)
      None => Map([])
    }
    if syms.is_empty() {
      match dir_by_pkg.get(dep_pkg) {
        Some(dep_dir) => {
          let surf_dig = pr_hash_local_dep_contract_surface(dep_dir, "*")
          imported_contracts.push({
            package_name: dep_pkg,
            symbol: "*",
            contract_digest: surf_dig,
            receipt_digest,
            expected_goal_ids: [dep_pkg + "::surface"],
          })
        }
        None => ()
      }
    } else {
      for sym in syms {
        let exact_leaves : Array[String] = match dep_leaf_map.get(sym) {
          Some(ls) => if !ls.is_empty() { ls } else { [sym + "'vc"] }
          None => [sym + "'vc"]
        }
        match dep_decls_by_sym.get(sym) {
          Some(decl) =>
            imported_contracts.push({
              package_name: dep_pkg,
              symbol: sym,
              contract_digest: decl.contract_digest,
              receipt_digest,
              expected_goal_ids: exact_leaves,
            })
          None =>
            match dir_by_pkg.get(dep_pkg) {
              Some(dep_dir) => {
                let cd = pr_hash_local_dep_contract_surface(dep_dir, sym)
                imported_contracts.push({
                  package_name: dep_pkg,
                  symbol: sym,
                  contract_digest: cd,
                  receipt_digest,
                  expected_goal_ids: exact_leaves,
                })
              }
              None => ()
            }
        }
      }
    }
  }
  (dependencies, imported_contracts)
}

///|
/// Shared package metadata resolver for both `derive-proof-policy` and `prove-receipt`.
struct ResolvedProofPackage {
  mod_root : String
  mod_name : String
  rel_pkg : String
  package_name : String
  moon_pkg_txt : String
  package_config_digest : String
  candidate_digest : String
  mbt_sources : Array[(String, String)]
  prelude_enum : @receipts.ProofPrelude
  prelude_dir : String
  prelude_digest : String
  default_prelude_sha : String
  moon_exe : String
  moon_home : String
  toolchain_version : String
  core_library_version : String
  why3_driver_version : String
  solver_version : String
  solver_path : String
  solver_sha256 : String
}

///|
fn pr_resolve_proof_package(
  pkg_path : String,
  prelude_arg : String,
  why3_config_opt? : String? = None,
) -> Result[ResolvedProofPackage, String] {
  if !host_is_native() {
    return Err("error: proof receipt tooling requires the native mars1 binary")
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
  let moon_pkg_txt = @fs.read_file_to_string(moon_pkg_path) catch {
    _ => return Err("error: cannot read " + moon_pkg_path)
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

  let (cfg_ok, package_config_digest) = pr_concat_file_bytes_sha256([
    moon_mod_path, moon_pkg_path,
  ])
  if !cfg_ok {
    return Err(
      "error: failed to hash moon.mod / moon.pkg for package: " + pkg_dir,
    )
  }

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
        (@receipts.DefaultUnbounded, default_prelude_dir, default_prelude_sha)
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
  let (
    toolchain_version,
    core_library_version,
    why3_driver_version,
    solver_version,
    solver_path,
    solver_sha256,
  ) = pr_detect_tool_versions(moon_exe, mod_root, why3_config_opt)

  Ok({
    mod_root,
    mod_name,
    rel_pkg,
    package_name,
    moon_pkg_txt,
    package_config_digest,
    candidate_digest,
    mbt_sources,
    prelude_enum,
    prelude_dir,
    prelude_digest,
    default_prelude_sha,
    moon_exe,
    moon_home,
    toolchain_version,
    core_library_version,
    why3_driver_version,
    solver_version,
    solver_path,
    solver_sha256,
  })
}

///|
/// Refuse any pre-existing file or non-empty directory as `--target-dir` so
/// stale Why3 sessions (`obsolete="true"` or prior `<file>` blocks) can never
/// poison a fresh proof run.
fn pr_prepare_fresh_target_dir(
  target_dir_override : String?,
) -> Result[(String, Bool), String] {
  match target_dir_override {
    None =>
      match host_mkdtemp("mars-prove-receipt-") {
        Some(d) => Ok((d, true))
        None => Err("error: failed to create temporary target directory")
      }
    Some(d) => {
      let is_f = @fs.is_file(d) catch { _ => false }
      if is_f {
        return Err(
          "TargetDirNotEmpty: --target-dir points to an existing file: " + d,
        )
      }
      let is_d = @fs.is_dir(d) catch { _ => false }
      if is_d {
        let entries = @fs.read_dir(d) catch {
          _ =>
            return Err(
              "TargetDirNotEmpty: cannot inspect --target-dir: " + d,
            )
        }
        for ent in entries {
          if ent != "." && ent != ".." {
            return Err(
              "TargetDirNotEmpty: --target-dir '" +
              d +
              "' is non-empty; provide a fresh or empty directory",
            )
          }
        }
        return Ok((host_realpath(d), false))
      }
      if !host_mkdir_p(d) {
        return Err("error: cannot create --target-dir: " + d)
      }
      Ok((host_realpath(d), false))
    }
  }
}

///|
/// Independently derive the verifier-owned `@receipts.ProofGatePolicy` directly
/// from the source package, `moon.mod`/`moon.pkg`/`moon.work`, prelude digest,
/// compiler-emitted WhyML, and Why3's deterministic split-leaf task inventory
/// in a fresh isolated temp directory — ignoring solver verdicts and NEVER
/// reading or trusting any output `ProofReceipt`!
fn derive_independent_proof_policy(
  pkg_path : String,
  prelude_arg : String,
  why3_config_opt? : String? = None,
) -> Result[DerivedPolicyOutput, String] {
  match why3_config_opt {
    Some(cfg_p) => {
      let ok = @fs.is_file(cfg_p) catch { _ => false }
      if !ok {
        return Err("error: --why3-config file does not exist: " + cfg_p)
      }
    }
    None => ()
  }
  let info = match
    pr_resolve_proof_package(pkg_path, prelude_arg, why3_config_opt~) {
    Ok(x) => x
    Err(e) => return Err(e)
  }
  let tmp_dir = match host_mkdtemp("mars-derive-policy-") {
    Some(d) => d
    None => return Err("error: failed to create temporary policy emit dir")
  }
  let mut expected_target_mlw_path = ""
  let target_dep_proofs : Array[(String, String)] = []
  match
    pr_query_emit_plan(
      info.moon_exe,
      info.moon_home,
      info.mod_root,
      info.rel_pkg,
      tmp_dir,
    ) {
    Ok(plan) =>
      for entry in plan {
        if entry.pkg_name == info.package_name {
          expected_target_mlw_path = entry.whyml_path
          for pair in entry.dep_proofs {
            target_dep_proofs.push(pair)
          }
        }
      }
    Err(e) => {
      host_rm_rf(tmp_dir)
      return Err(e)
    }
  }

  // Run WhyML emission + deterministic Why3 split-task enumeration in fresh
  // isolated `tmp_dir`, ignoring exit code & solver verdicts (extracting ONLY
  // exact leaf task IDs and compiler-emitted contract digests).
  let cmd : Array[String] = [
    info.moon_exe, "prove", "--deny-warn", "--target-dir", tmp_dir,
  ]
  match why3_config_opt {
    Some(cfg_p) => {
      cmd.push("--why3-config")
      cmd.push(host_realpath(cfg_p))
    }
    None => ()
  }
  if info.rel_pkg.length() > 0 && info.rel_pkg != "." {
    cmd.push(info.rel_pkg)
  }
  let extra_env : Array[(String, String)] = if info.prelude_dir.length() > 0 {
    [("MOON_PROVE_PRELUDE_OVERRIDE", info.prelude_dir)]
  } else {
    []
  }
  let (_, derive_out_b, derive_err) = run_capture(cmd, info.mod_root, extra_env)
  let derive_log = @utf8.decode_lossy(derive_out_b) + "\n" + derive_err

  let verif_root = resolve_rel_path(tmp_dir, "verif")
  let all_mlw_unsorted : Array[String] = []
  let all_json_unsorted : Array[String] = []
  let all_xml_unsorted : Array[String] = []
  pr_collect_verif_artifacts_rec(
    verif_root, all_mlw_unsorted, all_json_unsorted, all_xml_unsorted,
  )
  let verif_mlw_by_stem : Map[String, String] = Map([])
  for mf in all_mlw_unsorted {
    let base = pr_path_basename(mf)
    let stem = if base.has_suffix(".mlw") {
      base[0:base.length() - 4].to_owned()
    } else {
      base
    }
    verif_mlw_by_stem[stem] = mf
  }

  let target_verif_dir = if expected_target_mlw_path.length() > 0 {
    path_dirname(expected_target_mlw_path)
  } else {
    let cand_vdir = resolve_rel_path(verif_root, info.package_name)
    let exists_pv = @fs.is_dir(cand_vdir) catch { _ => false }
    if exists_pv {
      cand_vdir
    } else if info.rel_pkg.length() > 0 {
      let cand_rel = resolve_rel_path(verif_root, info.rel_pkg)
      let exists_rel = @fs.is_dir(cand_rel) catch { _ => false }
      if exists_rel { cand_rel } else { verif_root }
    } else {
      verif_root
    }
  }

  let mlw_files_unsorted : Array[String] = []
  let json_files_unsorted : Array[String] = []
  let xml_files_unsorted : Array[String] = []
  pr_collect_verif_artifacts_rec(
    target_verif_dir, mlw_files_unsorted, json_files_unsorted, xml_files_unsorted,
  )
  let mlw_files = pr_sort_strings(mlw_files_unsorted)
  let session_xml_files = pr_sort_strings(xml_files_unsorted)

  let target_mlw_files : Array[String] = if expected_target_mlw_path.length() > 0 {
    let ok = @fs.is_file(expected_target_mlw_path) catch { _ => false }
    if ok { [expected_target_mlw_path] } else { mlw_files }
  } else {
    mlw_files
  }

  let (whyml_ok, expected_whyml_digest) = if target_mlw_files.is_empty() {
    (false, "")
  } else {
    pr_concat_file_bytes_sha256(target_mlw_files)
  }
  if !whyml_ok {
    host_rm_rf(tmp_dir)
    return Err(
      "error: derive-proof-policy could not emit WhyML for package: " +
      info.package_name,
    )
  }

  let caller_mlw_buf = StringBuilder(capacity=2048)
  let required_symbols : Array[String] = []
  let expected_contract_digests : Array[@receipts.ExpectedContractDigest] = []
  for mf in target_mlw_files {
    let txt = @fs.read_file_to_string(mf) catch { _ => "" }
    caller_mlw_buf.write_string(txt)
    caller_mlw_buf.write_char('\n')
    let (decls, _) = pr_parse_whyml_decls(txt)
    for d in decls {
      required_symbols.push(d.symbol)
      expected_contract_digests.push({
        symbol: d.symbol,
        contract_digest: d.contract_digest,
      })
    }
  }
  let caller_mlw_txt = caller_mlw_buf.to_string()

  // Extract the COMPLETE exact Why3 split-leaf goal ID inventory from the
  // session bound to `expected_whyml_digest` (ignoring solver verdicts!).
  if session_xml_files.length() != 1 {
    let diag_buf = StringBuilder()
    diag_buf.write_string(derive_log)
    for jf in json_files_unsorted {
      let jtxt = @fs.read_file_to_string(jf) catch { _ => "" }
      if jtxt.length() > 0 {
        diag_buf.write_char('\n')
        diag_buf.write_string(jtxt)
      }
    }
    let diag_all = diag_buf.to_string()
    host_rm_rf(tmp_dir)
    if @checker.is_moon_prove_bool_lowering_error(diag_all) {
      return Err(
        "tool-error[" +
        @checker.MOON_PROVE_BOOL_LOWERING_REASON +
        "]: pinned moon prove hit Bool-lowering type error (no why3session.xml emitted): " +
        trim_str(diag_all),
      )
    }
    return Err(
      "error: derive-proof-policy expected exactly 1 why3session.xml, found " +
      session_xml_files.length().to_string(),
    )
  }
  let xf = session_xml_files[0]
  let xtxt = @fs.read_file_to_string(xf) catch { _ => "" }
  let parsed_sess = match pr_parse_why3_session_xml(xtxt) {
    Ok(p) => p
    Err(e) => {
      host_rm_rf(tmp_dir)
      return Err("error: derive-proof-policy session parse failed: " + e)
    }
  }
  if !pr_verify_session_whyml_binding(xf, parsed_sess, expected_whyml_digest) ||
    parsed_sess.skipped_obsolete_proofs > 0 {
    host_rm_rf(tmp_dir)
    return Err(
      "error: derive-proof-policy Why3 session contains obsolete proofs or does not match emitted WhyML digest",
    )
  }
  let expected_goal_ids : Array[String] = []
  for lg in parsed_sess.leaves {
    expected_goal_ids.push(lg.goal_id)
  }
  if expected_goal_ids.is_empty() {
    host_rm_rf(tmp_dir)
    return Err(
      "error: derive-proof-policy enumerated zero Why3 leaf goals for package: " +
      info.package_name,
    )
  }

  let empty_dep_digests : Map[String, String] = Map([])
  let (required_dependencies, raw_imports) = pr_extract_deps_and_imports(
    info.mod_root,
    info.mod_name,
    info.moon_pkg_txt,
    info.mbt_sources,
    caller_mlw_txt,
    target_dep_proofs,
    verif_mlw_by_stem,
    empty_dep_digests,
    prelude_arg,
  )
  let required_imported_contracts : Array[@receipts.ExpectedImportedContract] = []
  for imp in raw_imports {
    required_imported_contracts.push({
      package_name: imp.package_name,
      symbol: imp.symbol,
      contract_digest: imp.contract_digest,
      expected_goal_ids: imp.expected_goal_ids,
    })
  }

  host_rm_rf(tmp_dir)

  Ok({
    package_name: info.package_name,
    policy: {
      required_prelude: info.prelude_enum,
      expected_prelude_digest: info.prelude_digest,
      known_unbounded_prelude_digest: info.default_prelude_sha,
      expected_package_config_digest: info.package_config_digest,
      expected_candidate_digest: info.candidate_digest,
      expected_whyml_digest,
      expected_target: @receipts.Native,
      expected_toolchain_version: info.toolchain_version,
      expected_core_library_version: info.core_library_version,
      expected_why3_driver_version: info.why3_driver_version,
      expected_solver_version: info.solver_version,
      required_symbols,
      expected_goal_ids,
      expected_contract_digests,
      required_dependencies,
      required_imported_contracts,
      allow_assumptions: false,
      require_transitive_closure: true,
    },
  })
}

///|
/// Execute live `moon prove` on a MoonBit proof package and produce a real,
/// positive, prover-derived `@receipts.ProofReceipt` parsed from Why3's
/// `why3session.xml`, `.proof.json`, and generated `.mlw` artifacts, with real
/// `dependencies` and `imported_contracts` extracted from `moon.pkg` + `.mlw`.
fn produce_live_proof_receipt(
  pkg_path : String,
  prelude_arg : String,
  target_dir_override : String?,
  dep_receipt_paths : Array[String],
  why3_config_opt? : String? = None,
) -> Result[LiveProofReceiptOutput, String] {
  match why3_config_opt {
    Some(cfg_p) => {
      let ok = @fs.is_file(cfg_p) catch { _ => false }
      if !ok {
        return Err("error: --why3-config file does not exist: " + cfg_p)
      }
    }
    None => ()
  }
  let info = match
    pr_resolve_proof_package(pkg_path, prelude_arg, why3_config_opt~) {
    Ok(x) => x
    Err(e) => return Err(e)
  }

  // Optional pre-bound dependency receipt digests (`--dep-receipt <file.json>`)
  let dep_receipt_digests : Map[String, String] = Map([])
  for dp in dep_receipt_paths {
    let txt = @fs.read_file_to_string(dp) catch {
      _ => return Err("error: cannot read --dep-receipt file: " + dp)
    }
    match pr_parse_receipt_json(txt) {
      Ok(r) => dep_receipt_digests[r.package_name] = r.canonical_digest()
      Err(e) => return Err(e)
    }
  }

  // Allocate clean isolated target-dir (strictly refuses non-empty --target-dir!)
  let (work_target_dir, own_tmp) = match
    pr_prepare_fresh_target_dir(target_dir_override) {
    Ok(x) => x
    Err(e) => return Err(e)
  }

  // Query compiler's `-dep-proof` metadata via `--dry-run` before running prove
  let dep_proof_pairs : Array[(String, String)] = []
  let mut expected_target_mlw_path = ""
  match
    pr_query_emit_plan(
      info.moon_exe,
      info.moon_home,
      info.mod_root,
      info.rel_pkg,
      work_target_dir,
    ) {
    Ok(plan) =>
      for entry in plan {
        if entry.pkg_name == info.package_name {
          expected_target_mlw_path = entry.whyml_path
          for pair in entry.dep_proofs {
            dep_proof_pairs.push(pair)
          }
        }
      }
    Err(_) => ()
  }

  let cmd : Array[String] = [
    info.moon_exe, "prove", "--deny-warn", "--target-dir", work_target_dir,
  ]
  match why3_config_opt {
    Some(cfg_p) => {
      cmd.push("--why3-config")
      cmd.push(host_realpath(cfg_p))
    }
    None => ()
  }
  if info.rel_pkg.length() > 0 && info.rel_pkg != "." {
    cmd.push(info.rel_pkg)
  }
  let extra_env : Array[(String, String)] = if info.prelude_dir.length() > 0 {
    [("MOON_PROVE_PRELUDE_OVERRIDE", info.prelude_dir)]
  } else {
    []
  }
  let (prove_rc, out_b, err_s) = run_capture(cmd, info.mod_root, extra_env)
  let out_s = bytes_to_string_lossy(out_b)
  let raw_log = if err_s.length() > 0 { out_s + "\n" + err_s } else { out_s }

  // Collect ALL verif artifacts under `<work_target_dir>/verif` to map dep stems
  let verif_root = resolve_rel_path(work_target_dir, "verif")
  let all_mlw_unsorted : Array[String] = []
  let all_json_unsorted : Array[String] = []
  let all_xml_unsorted : Array[String] = []
  pr_collect_verif_artifacts_rec(
    verif_root, all_mlw_unsorted, all_json_unsorted, all_xml_unsorted,
  )
  let verif_mlw_by_stem : Map[String, String] = Map([])
  for mf in all_mlw_unsorted {
    let base = pr_path_basename(mf)
    let stem = if base.has_suffix(".mlw") {
      base[0:base.length() - 4].to_owned()
    } else {
      base
    }
    verif_mlw_by_stem[stem] = mf
  }

  // Isolate the target package's own verif directory
  let target_verif_dir = if expected_target_mlw_path.length() > 0 {
    path_dirname(expected_target_mlw_path)
  } else {
    let cand_vdir = resolve_rel_path(verif_root, info.package_name)
    let exists_pv = @fs.is_dir(cand_vdir) catch { _ => false }
    if exists_pv {
      cand_vdir
    } else if info.rel_pkg.length() > 0 {
      let cand_rel = resolve_rel_path(verif_root, info.rel_pkg)
      let exists_rel = @fs.is_dir(cand_rel) catch { _ => false }
      if exists_rel { cand_rel } else { verif_root }
    } else {
      verif_root
    }
  }

  let mlw_files_unsorted : Array[String] = []
  let proof_json_files_unsorted : Array[String] = []
  let session_xml_files_unsorted : Array[String] = []
  pr_collect_verif_artifacts_rec(
    target_verif_dir, mlw_files_unsorted, proof_json_files_unsorted, session_xml_files_unsorted,
  )
  let mlw_files = pr_sort_strings(mlw_files_unsorted)
  let proof_json_files = pr_sort_strings(proof_json_files_unsorted)
  let session_xml_files = pr_sort_strings(session_xml_files_unsorted)

  let target_mlw_files : Array[String] = if expected_target_mlw_path.length() > 0 {
    let ok = @fs.is_file(expected_target_mlw_path) catch { _ => false }
    if ok { [expected_target_mlw_path] } else { mlw_files }
  } else {
    mlw_files
  }

  let whyml_digest = if target_mlw_files.is_empty() {
    ""
  } else {
    let (ok_w, dig) = pr_concat_file_bytes_sha256(target_mlw_files)
    if ok_w { dig } else { "" }
  }

  // Parse compiler-emitted WhyML declarations for contract_digests, axioms, and caller text
  let decl_by_sym : Map[String, (String, ExtractedWhymlDecl)] = Map([])
  let pkg_axioms : Array[String] = []
  let caller_mlw_buf = StringBuilder(capacity=2048)
  let mut target_mlw_basename = ""
  for mf in target_mlw_files {
    target_mlw_basename = pr_path_basename(mf)
    let mlw_txt = @fs.read_file_to_string(mf) catch { _ => "" }
    caller_mlw_buf.write_string(mlw_txt)
    caller_mlw_buf.write_char('\n')
    let (ds, axs) = pr_parse_whyml_decls(mlw_txt)
    for d in ds {
      decl_by_sym[d.symbol] = (mf, d)
    }
    for ax in axs {
      pkg_axioms.push(ax)
    }
  }
  let caller_mlw_txt = caller_mlw_buf.to_string()

  // Parse prover aggregate summary & failure `task_pretty` details from `.proof.json`
  let mut summary_valid = 0
  let mut summary_failed = 0
  let failure_task_pretty_by_goal : Map[String, String] = Map([])
  for pf in proof_json_files {
    let ptxt = @fs.read_file_to_string(pf) catch { _ => "" }
    let (_, v_cnt, f_cnt, _, ftasks) = pr_parse_proof_json_report(ptxt)
    summary_valid = summary_valid + v_cnt
    summary_failed = summary_failed + f_cnt
    ftasks.each(fn(k, tp) {
      pr_append_task_pretty(failure_task_pretty_by_goal, k, tp)
    })
  }
  if proof_json_files.is_empty() && prove_rc != 0 {
    summary_failed = 1
  }

  // Extract POSITIVE per-goal & per-split-subgoal verdicts strictly from Why3's
  // authoritative `why3session.xml`: requires exactly one well-formed session
  // bound cryptographically to `whyml_digest` and ignores obsolete proofs.
  let leaf_goals : Array[Why3LeafGoal] = []
  if session_xml_files.length() == 1 {
    let xf = session_xml_files[0]
    let xtxt = @fs.read_file_to_string(xf) catch { _ => "" }
    match pr_parse_why3_session_xml(xtxt) {
      Ok(parsed) =>
        if pr_verify_session_whyml_binding(xf, parsed, whyml_digest) &&
          parsed.skipped_obsolete_proofs == 0 {
          for lg in parsed.leaves {
            leaf_goals.push(lg)
          }
        }
      Err(_) => ()
    }
  }

  let goals : Array[@receipts.GoalVerdictRecord] = []
  for lg in leaf_goals {
    let sym = pr_symbol_from_why3_goal_id(lg.goal_id)
    let (mbt_span, mbt_axiomatized) = pr_find_mbt_source_span(
      info.mbt_sources,
      sym,
    )
    let (contract_digest, fallback_span) = match decl_by_sym.get(sym) {
      Some((mf, decl)) =>
        (decl.contract_digest, pr_path_basename(mf) + ":" + decl.mlw_line.to_string())
      None => ("", target_mlw_basename + ":1")
    }
    let span = if mbt_span.length() > 0 { mbt_span } else { fallback_span }
    let assumptions : Array[String] = []
    for ax in pkg_axioms {
      assumptions.push(ax)
    }
    if mbt_axiomatized {
      assumptions.push("proof_axiomatized")
    }
    // Never upgrade a leaf verdict even if outer command exited 0
    let final_verdict = lg.verdict
    goals.push({
      symbol: sym,
      goal_id: lg.goal_id,
      source_span: span,
      contract_digest,
      verdict: final_verdict,
      assumptions,
    })
  }

  // Extract REAL `dependencies` and `imported_contracts` from manifests + `.mlw`
  let (dependencies, imported_contracts) = pr_extract_deps_and_imports(
    info.mod_root,
    info.mod_name,
    info.moon_pkg_txt,
    info.mbt_sources,
    caller_mlw_txt,
    dep_proof_pairs,
    verif_mlw_by_stem,
    dep_receipt_digests,
    prelude_arg,
  )

  if own_tmp {
    host_rm_rf(work_target_dir)
  }

  let receipt : @receipts.ProofReceipt = {
    package_name: info.package_name,
    package_config_digest: info.package_config_digest,
    target: @receipts.Native,
    prelude: info.prelude_enum,
    prelude_digest: info.prelude_digest,
    toolchain_version: info.toolchain_version,
    core_library_version: info.core_library_version,
    why3_driver_version: info.why3_driver_version,
    solver_version: info.solver_version,
    whyml_digest,
    candidate_digest: info.candidate_digest,
    summary: { valid: summary_valid, failed: summary_failed },
    dependencies,
    imported_contracts,
    goals,
    parent_leaf_sets: @receipts.derive_parent_leaf_sets(goals),
  }
  Ok({
    receipt,
    prove_exit_code: prove_rc,
    raw_log,
    solver_path: info.solver_path,
    solver_sha256: info.solver_sha256,
    leaf_goal_count: goals.length(),
    failure_task_pretty_by_goal,
  })
}

///|
fn pr_rejection_code_str(c : @receipts.ProofRejectionCode) -> String {
  match c {
    @receipts.EmptyGoalInventory => "EmptyGoalInventory"
    @receipts.GoalSummaryCountMismatch => "GoalSummaryCountMismatch"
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
    @receipts.MissingContractedSymbol => "MissingContractedSymbol"
    @receipts.MissingExpectedGoalId => "MissingExpectedGoalId"
    @receipts.UnexpectedGoalInReceipt => "UnexpectedGoalInReceipt"
    @receipts.ContractDigestMismatch => "ContractDigestMismatch"
    @receipts.MissingRequiredDependency => "MissingRequiredDependency"
    @receipts.ImportedContractMismatch => "ImportedContractMismatch"
    @receipts.MissingSourceSpanOrGoalId => "MissingSourceSpanOrGoalId"
    @receipts.DuplicateGoalId => "DuplicateGoalId"
    @receipts.IncompleteLeafSet => "IncompleteLeafSet"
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
  sb.write_string("{\"schema_version\":4,\"receipt_digest\":")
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
  sb.write_string(",\"solver_path\":")
  write_json_str(sb, out.solver_path)
  sb.write_string(",\"solver_sha256\":")
  write_json_str(sb, out.solver_sha256)
  sb.write_string(",\"leaf_goal_count\":")
  sb.write_string(out.leaf_goal_count.to_string())
  sb.write_string(",\"candidate_digest_order\":\"byte-lexicographic\"")
  sb.write_string(",\"whyml_digest\":")
  write_json_str(sb, r.whyml_digest)
  sb.write_string(",\"candidate_digest\":")
  write_json_str(sb, r.candidate_digest)
  sb.write_string(",\"prove_exit_code\":")
  sb.write_string(out.prove_exit_code.to_string())
  sb.write_string(",\"summary\":{\"valid\":")
  sb.write_string(r.summary.valid.to_string())
  sb.write_string(",\"failed\":")
  sb.write_string(r.summary.failed.to_string())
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
  sb.write_string("],\"parent_leaf_sets\":[")
  for i = 0; i < r.parent_leaf_sets.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let pls = r.parent_leaf_sets[i]
    sb.write_string("{\"parent_goal_id\":")
    write_json_str(sb, pls.parent_goal_id)
    sb.write_string(",\"leaf_count\":")
    sb.write_string(pls.leaf_count.to_string())
    sb.write_string(",\"leaf_ids\":")
    write_json_str_array(sb, pls.leaf_ids)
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
  sb.write_string("{\"schema_version\":3,\"derived_independently\":true,\"package_name\":")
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
  sb.write_string(",\"expected_contract_digests\":[")
  for i = 0; i < p.expected_contract_digests.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let ec = p.expected_contract_digests[i]
    sb.write_string("{\"symbol\":")
    write_json_str(sb, ec.symbol)
    sb.write_string(",\"contract_digest\":")
    write_json_str(sb, ec.contract_digest)
    sb.write_char('}')
  }
  sb.write_string("],\"required_dependencies\":")
  write_json_str_array(sb, p.required_dependencies)
  sb.write_string(",\"required_imported_contracts\":[")
  for i = 0; i < p.required_imported_contracts.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let ic = p.required_imported_contracts[i]
    sb.write_string("{\"package_name\":")
    write_json_str(sb, ic.package_name)
    sb.write_string(",\"symbol\":")
    write_json_str(sb, ic.symbol)
    sb.write_string(",\"contract_digest\":")
    write_json_str(sb, ic.contract_digest)
    sb.write_string(",\"expected_goal_ids\":")
    write_json_str_array(sb, ic.expected_goal_ids)
    sb.write_char('}')
  }
  sb.write_string("],\"allow_assumptions\":")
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
  let parent_leaf_sets : Array[@receipts.ParentLeafSet] = []
  match root.get("parent_leaf_sets") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(pm) =>
            parent_leaf_sets.push({
              parent_goal_id: json_str_field(pm, "parent_goal_id"),
              leaf_count: pr_json_int_field(pm, "leaf_count"),
              leaf_ids: pr_json_str_array_field(pm, "leaf_ids"),
            })
          _ =>
            return Err("error: parent_leaf_sets entry must be JSON object")
        }
      }
    _ => ()
  }
  let summary : @receipts.ProofSummary = match root.get("summary") {
    Some(Object(sm)) =>
      {
        valid: pr_json_int_field(sm, "valid"),
        failed: pr_json_int_field(sm, "failed"),
      }
    _ => { valid: -1, failed: -1 }
  }
  let receipt : @receipts.ProofReceipt = {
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
    summary,
    dependencies: pr_json_str_array_field(root, "dependencies"),
    imported_contracts,
    goals,
    parent_leaf_sets,
  }
  // Counts and the stored digest are recomputed, never trusted.
  match root.get("leaf_goal_count") {
    Some(Number(n, ..)) =>
      if n.to_int() != goals.length() {
        return Err(
          "error: receipt leaf_goal_count does not match recomputed goal count",
        )
      }
    _ => ()
  }
  let stored_digest = json_str_field(root, "receipt_digest")
  if stored_digest.length() > 0 &&
    stored_digest != receipt.canonical_digest() {
    return Err(
      "error: receipt_digest does not match recomputed canonical digest",
    )
  }
  Ok(receipt)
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
  let expected_contract_digests : Array[@receipts.ExpectedContractDigest] = []
  match root.get("expected_contract_digests") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(cm) =>
            expected_contract_digests.push({
              symbol: json_str_field(cm, "symbol"),
              contract_digest: json_str_field(cm, "contract_digest"),
            })
          _ => ()
        }
      }
    _ => ()
  }
  let required_imported_contracts : Array[@receipts.ExpectedImportedContract] = []
  match root.get("required_imported_contracts") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(im) =>
            required_imported_contracts.push({
              package_name: json_str_field(im, "package_name"),
              symbol: json_str_field(im, "symbol"),
              contract_digest: json_str_field(im, "contract_digest"),
              expected_goal_ids: pr_json_str_array_field(
                im, "expected_goal_ids",
              ),
            })
          _ => ()
        }
      }
    _ => ()
  }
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
        expected_contract_digests,
        required_dependencies: pr_json_str_array_field(
          root, "required_dependencies",
        ),
        required_imported_contracts,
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
/// Subcommand:
/// `mars1 derive-proof-policy --package <pkg_dir> [--prelude default|machine-int] [--output <policy.json>]`
fn exec_derive_proof_policy(args : Array[String]) -> (Int, String) {
  let mut pkg_path = ""
  let mut prelude_arg = "default"
  let mut output_path = ""
  let mut why3_config_opt : String? = None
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
    } else if a == "--why3-config" {
      if i + 1 >= args.length() {
        return (2, "error: --why3-config requires a file path")
      }
      why3_config_opt = Some(args[i + 1])
      i = i + 2
    } else if a == "--output" || a == "-o" {
      if i + 1 >= args.length() {
        return (2, "error: --output requires a file path")
      }
      output_path = args[i + 1]
      i = i + 2
    } else if !a.has_prefix("-") && pkg_path == "" {
      pkg_path = a
      i = i + 1
    } else {
      return (
        2,
        "Usage: mars1 derive-proof-policy --package <pkg_dir> [--prelude default|machine-int] [--why3-config <path>] [--output <policy.json>]",
      )
    }
  }
  if pkg_path == "" {
    return (
      2,
      "Usage: mars1 derive-proof-policy --package <pkg_dir> [--prelude default|machine-int] [--why3-config <path>] [--output <policy.json>]",
    )
  }
  let derived = match
    derive_independent_proof_policy(pkg_path, prelude_arg, why3_config_opt~) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let json_out = pr_policy_to_json(derived.package_name, derived.policy)
  if output_path.length() > 0 {
    ignore(host_mkdir_p(path_dirname(output_path)))
    match write_text_checked(output_path, json_out + "\n") {
      Ok(_) => ()
      Err(e) => return (2, "error: " + e)
    }
  }
  (0, json_out)
}

///|
/// Subcommand:
/// `mars1 prove-receipt --package <pkg_dir> [--prelude default|machine-int] [--output <receipt.json>] [--policy-out <policy.json>] [--dep-receipt <dep.json>]... [--target-dir <dir>]`
fn exec_prove_receipt(args : Array[String]) -> (Int, String) {
  let mut pkg_path = ""
  let mut prelude_arg = "default"
  let mut output_path = ""
  let mut policy_out_path = ""
  let mut target_dir_opt : String? = None
  let mut why3_config_opt : String? = None
  let dep_receipt_paths : Array[String] = []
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
    } else if a == "--why3-config" {
      if i + 1 >= args.length() {
        return (2, "error: --why3-config requires a file path")
      }
      why3_config_opt = Some(args[i + 1])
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
    } else if a == "--dep-receipt" {
      if i + 1 >= args.length() {
        return (2, "error: --dep-receipt requires a file path")
      }
      dep_receipt_paths.push(args[i + 1])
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
        "Usage: mars1 prove-receipt --package <pkg_dir> [--prelude default|machine-int] [--why3-config <path>] [--output <receipt.json>] [--policy-out <policy.json>] [--dep-receipt <dep.json>]... [--target-dir <dir>]",
      )
    }
  }
  if pkg_path == "" {
    return (
      2,
      "Usage: mars1 prove-receipt --package <pkg_dir> [--prelude default|machine-int] [--why3-config <path>] [--output <receipt.json>] [--policy-out <policy.json>] [--dep-receipt <dep.json>]... [--target-dir <dir>]",
    )
  }
  let res = match
    produce_live_proof_receipt(
      pkg_path,
      prelude_arg,
      target_dir_opt,
      dep_receipt_paths,
      why3_config_opt~,
    ) {
    Ok(x) => x
    Err(e) =>
      if e.has_prefix("TargetDirNotEmpty:") {
        return (1, e)
      } else {
        return (2, e)
      }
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
    // Derive the verifier policy independently from source + WhyML emission
    // (NEVER copy expected goals or digests from the prover output receipt!).
    let derived = match
      derive_independent_proof_policy(pkg_path, prelude_arg, why3_config_opt~) {
      Ok(d) => d
      Err(e) => return (2, e)
    }
    ignore(host_mkdir_p(path_dirname(policy_out_path)))
    match
      write_text_checked(
        policy_out_path,
        pr_policy_to_json(derived.package_name, derived.policy) + "\n",
      ) {
      Ok(_) => ()
      Err(e) => return (2, "error: " + e)
    }
  }
  let r = res.receipt
  let mut all_proved = res.prove_exit_code == 0 &&
    r.summary.failed == 0 &&
    !r.goals.is_empty() &&
    r.goals.length() == r.summary.valid &&
    r.whyml_digest.length() > 0
  if all_proved {
    for g in r.goals {
      if g.verdict != @receipts.Proved || !g.assumptions.is_empty() {
        all_proved = false
      }
    }
  }
  (if all_proved { 0 } else { 1 }, json_out)
}

///|
/// Strip any `//` line comment from a MoonBit source line (respecting double-quoted strings).
fn pr_strip_line_comment(line : String) -> String {
  let sb = StringBuilder()
  let chars = line.to_array()
  let n = chars.length()
  let mut in_str = false
  let mut escaped = false
  let mut i = 0
  while i < n {
    let ch = chars[i]
    if in_str {
      sb.write_char(ch)
      if escaped {
        escaped = false
      } else if ch == '\\' {
        escaped = true
      } else if ch == '"' {
        in_str = false
      }
      i = i + 1
    } else {
      if ch == '"' {
        in_str = true
        sb.write_char(ch)
        i = i + 1
      } else if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
        break
      } else {
        sb.write_char(ch)
        i = i + 1
      }
    }
  }
  sb.to_string()
}

///|
/// Extract function symbol name from a trimmed MoonBit declaration line starting with
/// `pub fn ` or `fn ` (stops at `(`, `[`, or whitespace).
fn pr_parse_fn_decl_name(trimmed : String) -> String {
  let rest = if trimmed.has_prefix("pub fn ") {
    trim_str(trimmed[7:].to_owned())
  } else if trimmed.has_prefix("fn ") {
    trim_str(trimmed[3:].to_owned())
  } else {
    return ""
  }
  let sb = StringBuilder()
  for ch in rest {
    let cp = ch.to_int()
    if pr_is_mbt_ident_char(cp) || cp == 58 {
      sb.write_char(ch)
    } else {
      break
    }
  }
  sb.to_string()
}

///|
/// Scan all non-test `.mbt` source pairs `(label, text)` in a MoonBit package and return
/// the sorted deduplicated list of function symbols carrying a `where { ... }` block with
/// `proof_require` or `proof_ensure` contracts (`CR-06` / `D4-10`).
fn pr_extract_contracted_symbols(
  mbt_sources : Array[(String, String)],
) -> Array[String] {
  let found : Array[String] = []
  for pair in mbt_sources {
    let lines = split_lines_lf(pair.1)
    let n = lines.length()
    for i = 0; i < n; i = i + 1 {
      let code_line = trim_str(pr_strip_line_comment(lines[i]))
      let sym = pr_parse_fn_decl_name(code_line)
      if sym == "" {
        continue
      }
      // Scan forward from the `fn` header through any `where { ... }` clause
      // until the `where` block closes or the function body `{` begins.
      let mut seen_where = false
      let mut where_opened = false
      let mut where_brace_depth = 0
      let mut has_contract = false
      let mut paren_depth = 0
      for j = i; j < n; j = j + 1 {
        let cur = pr_strip_line_comment(lines[j])
        if seen_where &&
          (cur.contains("proof_require") || cur.contains("proof_ensure")) {
          has_contract = true
        }
        let mut stop = false
        let chars = cur.to_array()
        let m = chars.length()
        for k = 0; k < m; k = k + 1 {
          let ch = chars[k]
          if !seen_where {
            if ch == '(' {
              paren_depth = paren_depth + 1
            } else if ch == ')' && paren_depth > 0 {
              paren_depth = paren_depth - 1
            } else if ch == '{' && paren_depth == 0 {
              // Check if `where` precedes `{` on this line
              let prefix = cur[0:k].to_owned()
              if prefix.contains("where") {
                seen_where = true
                where_opened = true
                where_brace_depth = 1
              } else {
                // Reached function body with no `where` clause
                stop = true
                break
              }
            }
          } else if !where_opened {
            if ch == '{' {
              where_opened = true
              where_brace_depth = 1
            }
          } else {
            if ch == '{' {
              where_brace_depth = where_brace_depth + 1
            } else if ch == '}' {
              where_brace_depth = where_brace_depth - 1
              if where_brace_depth == 0 {
                stop = true
                break
              }
            }
          }
        }
        if !seen_where && !stop && paren_depth == 0 && cur.contains("where") {
          seen_where = true
        }
        if seen_where &&
          (cur.contains("proof_require") || cur.contains("proof_ensure")) {
          has_contract = true
        }
        if stop {
          break
        }
      }
      if has_contract {
        found.push(sym)
      }
    }
  }
  pr_dedup_sorted_strings(found)
}

///|
/// Load a target MoonBit package's `(package_name, contracted_symbols, live_candidate_digest)`
/// directly from disk without invoking `moon prove` (`CR-06` / `D4-10`).
fn pr_load_pkg_contract_surface(
  pkg_path : String,
) -> Result[(String, Array[String], String), String] {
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
  let moon_pkg_txt = @fs.read_file_to_string(moon_pkg_path) catch {
    _ => return Err("error: cannot read " + moon_pkg_path)
  }
  ignore(moon_pkg_txt)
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
  let contracted = pr_extract_contracted_symbols(mbt_sources)
  Ok((package_name, contracted, candidate_digest))
}

///|
/// Try matching `target_pkg_name` against a candidate MoonBit module root (checking both
/// the root package and `<root>/<subpath>` when `target_pkg_name` has a sub-package suffix).
fn pr_match_pkg_in_mod_root(
  mod_dir : String,
  target_pkg_name : String,
) -> String? {
  let mod_path = resolve_rel_path(mod_dir, "moon.mod")
  if !(@fs.is_file(mod_path) catch { _ => false }) {
    return None
  }
  let mod_txt = @fs.read_file_to_string(mod_path) catch { _ => return None }
  let mod_name = pr_parse_quoted_assignment(mod_txt, "name")
  if mod_name == "" {
    return None
  }
  if mod_name == target_pkg_name {
    let pkg_file = resolve_rel_path(mod_dir, "moon.pkg")
    if (@fs.is_file(pkg_file) catch { _ => false }) {
      return Some(host_realpath(mod_dir))
    }
  } else if target_pkg_name.has_prefix(mod_name + "/") {
    let sub = target_pkg_name[mod_name.length() + 1:].to_owned()
    let sub_dir = resolve_rel_path(mod_dir, sub)
    let pkg_file = resolve_rel_path(sub_dir, "moon.pkg")
    if (@fs.is_file(pkg_file) catch { _ => false }) {
      return Some(host_realpath(sub_dir))
    }
  }
  None
}

///|
/// Auto-discover the live local MoonBit package directory matching `target_pkg_name`
/// by walking up from `receipt_path` (and CWD) to find an enclosing workspace (`moon.work`
/// or `proofs/` + `libs/`). Returns `None` for external or synthetic temp-dir packages.
fn pr_auto_discover_package_dir(
  receipt_path : String,
  target_pkg_name : String,
) -> String? {
  if target_pkg_name == "" {
    return None
  }
  let start_dirs : Array[String] = [path_dirname(host_realpath(receipt_path))]
  let cwd_real = host_realpath(".")
  if cwd_real != "" && cwd_real != start_dirs[0] {
    start_dirs.push(cwd_real)
  }
  for start in start_dirs {
    let mut cur = start
    for _ in 0..<8 {
      let has_work = @fs.is_file(resolve_rel_path(cur, "moon.work")) catch {
        _ => false
      }
      let has_proofs = @fs.is_dir(resolve_rel_path(cur, "proofs")) catch {
        _ => false
      }
      let has_libs = @fs.is_dir(resolve_rel_path(cur, "libs")) catch {
        _ => false
      }
      if has_work || (has_proofs && has_libs) {
        if has_work {
          let members = pr_parse_moon_work_members(cur)
          for m in members {
            let mdir = resolve_rel_path(cur, m)
            match pr_match_pkg_in_mod_root(mdir, target_pkg_name) {
              Some(p) => return Some(p)
              None => ()
            }
          }
        }
        let scan_roots : Array[String] = [
          resolve_rel_path(cur, "proofs"),
          resolve_rel_path(cur, "libs"),
        ]
        for sr in scan_roots {
          if (@fs.is_dir(sr) catch { _ => false }) {
            let entries = @fs.read_dir(sr) catch { _ => [] }
            for ent in entries {
              let cdir = resolve_rel_path(sr, ent)
              if (@fs.is_dir(cdir) catch { _ => false }) {
                match pr_match_pkg_in_mod_root(cdir, target_pkg_name) {
                  Some(p) => return Some(p)
                  None => ()
                }
              }
            }
          }
        }
        break
      }
      let parent = path_dirname(cur)
      if parent == cur || parent == "" {
        break
      }
      cur = parent
    }
  }
  None
}

///|
/// Subcommand:
/// `mars1 verify-proof-receipt --receipt <receipt.json> --policy <policy.json> [--package <pkg_dir>] [--dep-receipt <file.json>]... [--dep-policy <file.json>]... [--format json]`
fn exec_verify_proof_receipt(args : Array[String]) -> (Int, String) {
  let mut receipt_path = ""
  let mut policy_path = ""
  let mut package_path = ""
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
    } else if a == "--package" {
      if i + 1 >= args.length() {
        return (2, "error: --package requires a directory path")
      }
      package_path = args[i + 1]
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
        "Usage: mars1 verify-proof-receipt --receipt <file.json> --policy <policy.json> [--package <pkg_dir>] [--dep-receipt <file.json>]... [--dep-policy <file.json>]... [--format json]",
      )
    }
  }
  if receipt_path == "" || policy_path == "" {
    return (
      2,
      "Usage: mars1 verify-proof-receipt --receipt <file.json> --policy <policy.json> [--package <pkg_dir>] [--dep-receipt <file.json>]... [--dep-policy <file.json>]... [--format json]",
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
  let mut vres = @receipts.validate_proof_receipt_with_deps(
    receipt, policy, dep_receipts, dep_policies,
  )
  // CR-06 / D4-10: Fail-closed contracted-symbol completeness check against the live
  // MoonBit package (explicit `--package <pkg_dir>` or workspace auto-discovery).
  if package_path != "" {
    let (_, contracted_syms, live_cand_digest) = match
      pr_load_pkg_contract_surface(package_path) {
      Ok(s) => s
      Err(e) => return (2, e)
    }
    vres = @receipts.validate_proof_receipt_contract_completeness(
      receipt, vres, contracted_syms, live_cand_digest,
    )
  } else {
    match pr_auto_discover_package_dir(receipt_path, receipt.package_name) {
      Some(auto_pkg) =>
        match pr_load_pkg_contract_surface(auto_pkg) {
          Ok((_, contracted_syms, live_cand_digest)) =>
            vres = @receipts.validate_proof_receipt_contract_completeness(
              receipt, vres, contracted_syms, live_cand_digest,
            )
          Err(_) => ()
        }
      None => ()
    }
  }
  let out_json = pr_validation_result_to_json(vres)
  (if vres.ok { 0 } else { 1 }, out_json)
}
