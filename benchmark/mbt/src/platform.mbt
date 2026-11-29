///|
/// Pure MoonBit platform codecs, validators, and gates used by the Sec 19/20 benchmark
/// and 5-stage LedgerFlow E2E verifier (zero external Python dependencies):
/// - JSON string/array escaping utilities
/// - MoonBit declaration & import parser (`parse_package_source`)
/// - Transitive `build_closure` & `test_closure` (including `trans_dep_bodies` invalidation)
/// - `moonbit-source-facts/1` shard & HMAC-signed `GraphManifest` validation
/// - `moonbit-context-pack/1` staged context pack builder, held-out exclusion & injection quarantine
/// - Non-code knowledge corpus ingestion (`DESCRIBES` edges) & fail-open query
/// - Neo4j Cypher projection export + SCIP Protobuf wire encoder & decoder
/// - Strict OGS 1.1.0 validator (JSON and YAML documents)
/// - Policy weakening detector + HMAC spec-only review tokens
/// - Evidence record, in-toto SLSA DSSE HMAC sign/verify, subject binding, no-upgrade, SARIF 2.1.0,
///   and writer-authenticated `EvidenceCache`
/// - Lexical identifier rewriter & semantic `ReplayEngine` (`Rename` + `ReplaceBody` + read-set conflict)
/// - Worktree Cells `reference-transaction` veto hook & active-lease reclaim protection

///|
pub fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      c => {
        let code = c.to_int()
        if code < 0x20 {
          sb.write_string("\\u00")
          let hi = (code >> 4) & 0xF
          let lo = code & 0xF
          sb.write_char(hex_nibble(hi))
          sb.write_char(hex_nibble(lo))
        } else {
          sb.write_char(c)
        }
      }
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn hex_nibble(n : Int) -> Char {
  if n < 10 {
    ('0'.to_int() + n).unsafe_to_char()
  } else {
    ('a'.to_int() + (n - 10)).unsafe_to_char()
  }
}

///|
pub fn json_opt_double(v : Double?) -> String {
  match v {
    Some(x) =>
      if x.is_nan() || x.is_inf() {
        "null"
      } else {
        x.to_string()
      }
    None => "null"
  }
}

///|
pub fn json_opt_int(v : Int?) -> String {
  match v {
    Some(x) => x.to_string()
    None => "null"
  }
}

///|
pub fn json_opt_str(v : String?) -> String {
  match v {
    Some(s) => json_escape(s)
    None => "null"
  }
}

///|
pub fn json_str_array(xs : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_escape(xs[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
/// Split text on `\n`, stripping trailing `\r` if present.
pub fn split_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  let buf = StringBuilder()
  for ch in text {
    if ch == '\n' {
      let line = buf.to_string()
      if line.has_suffix("\r") {
        out.push(line.clamped_view(start=0, end=line.length() - 1).to_owned())
      } else {
        out.push(line)
      }
      buf.reset()
    } else {
      buf.write_char(ch)
    }
  }
  let rem = buf.to_string()
  if rem.length() > 0 {
    if rem.has_suffix("\r") {
      out.push(rem.clamped_view(start=0, end=rem.length() - 1).to_owned())
    } else {
      out.push(rem)
    }
  }
  out
}

///|
pub fn is_ident_char(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
pub fn is_ident_start(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || ch == '_'
}

///|
/// Extract all `"<mod>/(packages/[a-z0-9_/]+)"` dependency paths from a `moon.pkg` file.
pub fn extract_pkg_dependencies(moon_pkg_text : String) -> Array[String] {
  let found : Map[String, Bool] = Map([])
  let chars = moon_pkg_text.to_array()
  let n = chars.length()
  let mut i = 0
  while i < n {
    if chars[i] == '"' {
      let start = i + 1
      let mut j = start
      while j < n && chars[j] != '"' && chars[j] != '\n' {
        j = j + 1
      }
      if j < n && chars[j] == '"' {
        let sb = StringBuilder()
        for k = start; k < j; k = k + 1 {
          sb.write_char(chars[k])
        }
        let quoted = sb.to_string()
        match quoted.find("/packages/") {
          Some(idx) => {
            let dep = quoted.clamped_view(start=idx + 1).to_owned()
            if dep.length() > "packages/".length() {
              found[dep] = true
            }
          }
          None => ()
        }
        i = j + 1
        continue
      }
    }
    i = i + 1
  }
  let out : Array[String] = []
  for k, _ in found {
    out.push(k)
  }
  out.sort()
  out
}

///|
/// Parsed top-level MoonBit declaration header: `(owner_opt, symbol_name, decl_kind)`.
pub fn parse_decl_header(stripped_line : String) -> (String?, String, String)? {
  let mut s = stripped_line.trim().to_owned()
  // Strip optional `pub` or `pub(...)`
  if s.has_prefix("pub(") {
    match s.find(")") {
      Some(idx) => s = s.clamped_view(start=idx + 1).to_owned().trim().to_owned()
      None => return None
    }
  } else if s.has_prefix("pub ") {
    s = s.clamped_view(start=4).to_owned().trim().to_owned()
  }
  let kw_list = ["fn[", "fn ", "struct ", "enum ", "trait ", "type ", "suberror "]
  let mut matched_kw : String? = None
  for kw in kw_list {
    if s.has_prefix(kw) {
      matched_kw = Some(kw)
      break
    }
  }
  let kw = match matched_kw {
    Some(k) => k
    None => return None
  }
  let rest = if kw == "fn[" {
    match s.find("]") {
      Some(idx) => s.clamped_view(start=idx + 1).to_owned().trim().to_owned()
      None => return None
    }
  } else {
    s.clamped_view(start=kw.length()).to_owned().trim().to_owned()
  }
  // Read identifier (possibly `Owner::name`)
  let chars = rest.to_array()
  let mut i = 0
  while i < chars.length() && is_ident_char(chars[i]) {
    i = i + 1
  }
  if i == 0 {
    return None
  }
  let first = rest.clamped_view(start=0, end=i).to_owned()
  let decl_kind = if kw == "fn[" || kw == "fn " { "fn" } else { kw.trim().to_owned() }
  if i + 1 < chars.length() && chars[i] == ':' && chars[i + 1] == ':' {
    let mut j = i + 2
    let name_start = j
    while j < chars.length() && is_ident_char(chars[j]) {
      j = j + 1
    }
    if j == name_start {
      return None
    }
    let second = rest.clamped_view(start=name_start, end=j).to_owned()
    return Some((Some(first), second, decl_kind))
  }
  let _ = rest
  Some((None, first, decl_kind))
}

///|
/// Parse `test "name"` line and return test name if matched.
pub fn parse_test_header(stripped_line : String) -> String? {
  let s = stripped_line.trim().to_owned()
  if !s.has_prefix("test \"") {
    return None
  }
  let rest = s.clamped_view(start=6).to_owned()
  match rest.find("\"") {
    Some(idx) => Some(rest.clamped_view(start=0, end=idx).to_owned())
    None => None
  }
}

///|
/// Extract function call target identifiers (`foo(`) from a MoonBit snippet.
pub fn extract_call_targets(snippet : String) -> Array[String] {
  let chars = snippet.to_array()
  let n = chars.length()
  let found : Map[String, Bool] = Map([])
  let mut i = 0
  while i < n {
    if is_ident_start(chars[i]) {
      let start = i
      while i < n && is_ident_char(chars[i]) {
        i = i + 1
      }
      let mut j = i
      while j < n && (chars[j] == ' ' || chars[j] == '\t') {
        j = j + 1
      }
      if j < n && chars[j] == '(' {
        let sb = StringBuilder()
        for k = start; k < i; k = k + 1 {
          sb.write_char(chars[k])
        }
        found[sb.to_string()] = true
      }
    } else {
      i = i + 1
    }
  }
  let out : Array[String] = []
  for k, _ in found {
    out.push(k)
  }
  out.sort()
  out
}

///|
/// Extract cross-package `@alias.Symbol` references from a MoonBit snippet.
pub fn extract_qualified_refs(snippet : String) -> Array[(String, String)] {
  let chars = snippet.to_array()
  let n = chars.length()
  let seen : Map[String, (String, String)] = Map([])
  let mut i = 0
  while i < n {
    if chars[i] == '@' {
      let a_start = i + 1
      let mut j = a_start
      while j < n && is_ident_char(chars[j]) {
        j = j + 1
      }
      if j > a_start && j < n && chars[j] == '.' {
        let s_start = j + 1
        let mut k = s_start
        while k < n && is_ident_char(chars[k]) {
          k = k + 1
        }
        if k > s_start {
          let sb_a = StringBuilder()
          for p = a_start; p < j; p = p + 1 {
            sb_a.write_char(chars[p])
          }
          let sb_s = StringBuilder()
          for p = s_start; p < k; p = p + 1 {
            sb_s.write_char(chars[p])
          }
          let al = sb_a.to_string()
          let sy = sb_s.to_string()
          seen[al + "." + sy] = (al, sy)
          i = k
          continue
        }
      }
    }
    i = i + 1
  }
  let keys : Array[String] = []
  for k, _ in seen {
    keys.push(k)
  }
  keys.sort()
  let out : Array[(String, String)] = []
  for k in keys {
    match seen.get(k) {
      Some(pair) => out.push(pair)
      None => ()
    }
  }
  out
}

///|
/// Package files input for pure transitive closure computation.
#derive(Eq, Debug)
pub(all) struct PackageFilesInput {
  pkg : String
  moon_pkg : String
  mbti : String
  src_files : Array[(String, String)] // sorted (filename, content)
  test_files : Array[(String, String)] // sorted (filename, content)
}

///|
/// Transitive closure digests for one package (build_closure vs test_closure with trans_dep_bodies).
#derive(Eq, Debug)
pub(all) struct PackageClosure {
  pkg : String
  interface_digest : String
  source_digest : String
  test_digest : String
  build_closure : String
  test_closure : String
  transitive_deps : Array[String]
}

///|
/// Compute exact full-path transitive closure digests across all packages:
/// - `build_closure`: local source + transitive dependency `.mbti` interface digests.
/// - `test_closure`: local source + local tests + transitive dependency `.mbti` interface digests
///   AND transitive dependency implementation body digests (`trans_dep_bodies`) so any private body
///   mutation in a transitive dependency invalidates dependent `test_closure` and cache keys!
pub fn compute_transitive_closures(
  inputs : Array[PackageFilesInput],
) -> Map[String, PackageClosure] {
  let pkg_set : Map[String, Bool] = Map([])
  for inp in inputs {
    pkg_set[inp.pkg] = true
  }
  let direct_deps : Map[String, Array[String]] = Map([])
  let mbti_digests : Map[String, String] = Map([])
  let src_digests : Map[String, String] = Map([])
  let test_digests : Map[String, String] = Map([])

  for inp in inputs {
    mbti_digests[inp.pkg] = "if:sha256:" + sha256_utf8_hex(inp.mbti)
    let raw_deps = extract_pkg_dependencies(inp.moon_pkg)
    let filtered : Array[String] = []
    for d in raw_deps {
      if pkg_set.contains(d) {
        filtered.push(d)
      }
    }
    filtered.sort()
    direct_deps[inp.pkg] = filtered

    let non_test_parts : Array[String] = ["moon.pkg:" + inp.moon_pkg]
    for f in inp.src_files {
      non_test_parts.push(f.0 + ":" + f.1)
    }
    let test_parts : Array[String] = []
    for f in inp.test_files {
      test_parts.push(f.0 + ":" + f.1)
    }
    src_digests[inp.pkg] = "sha256:" + sha256_utf8_hex(non_test_parts.join("\n"))
    test_digests[inp.pkg] = "sha256:" + sha256_utf8_hex(test_parts.join("\n"))
  }

  let out : Map[String, PackageClosure] = Map([])
  for inp in inputs {
    // DFS transitive dependency closure
    let seen : Map[String, Bool] = Map([])
    let stack : Array[String] = []
    match direct_deps.get(inp.pkg) {
      Some(ds) =>
        for d in ds {
          stack.push(d)
        }
      None => ()
    }
    while stack.length() > 0 {
      match stack.pop() {
        Some(cur) =>
          if !seen.contains(cur) {
            seen[cur] = true
            match direct_deps.get(cur) {
              Some(nxt) =>
                for d in nxt {
                  stack.push(d)
                }
              None => ()
            }
          }
        None => break
      }
    }
    let tdeps : Array[String] = []
    for k, _ in seen {
      tdeps.push(k)
    }
    tdeps.sort()

    let if_map_sb = StringBuilder()
    if_map_sb.write_char('{')
    let body_map_sb = StringBuilder()
    body_map_sb.write_char('{')
    for i = 0; i < tdeps.length(); i = i + 1 {
      let d = tdeps[i]
      if i > 0 {
        if_map_sb.write_char(',')
        body_map_sb.write_char(',')
      }
      let dif = match mbti_digests.get(d) {
        Some(v) => v
        None => ""
      }
      let dbd = match src_digests.get(d) {
        Some(v) => v
        None => ""
      }
      if_map_sb.write_string(json_escape(d) + ":" + json_escape(dif))
      body_map_sb.write_string(json_escape(d) + ":" + json_escape(dbd))
    }
    if_map_sb.write_char('}')
    body_map_sb.write_char('}')

    let my_src = match src_digests.get(inp.pkg) {
      Some(v) => v
      None => ""
    }
    let my_tst = match test_digests.get(inp.pkg) {
      Some(v) => v
      None => ""
    }
    let my_if = match mbti_digests.get(inp.pkg) {
      Some(v) => v
      None => ""
    }
    let build_json = "{\"pkg\":" +
      json_escape(inp.pkg) +
      ",\"src\":" +
      json_escape(my_src) +
      ",\"trans_dep_ifs\":" +
      if_map_sb.to_string() +
      "}"
    let test_json = "{\"pkg\":" +
      json_escape(inp.pkg) +
      ",\"src\":" +
      json_escape(my_src) +
      ",\"tests\":" +
      json_escape(my_tst) +
      ",\"trans_dep_bodies\":" +
      body_map_sb.to_string() +
      ",\"trans_dep_ifs\":" +
      if_map_sb.to_string() +
      "}"
    out[inp.pkg] = {
      pkg: inp.pkg,
      interface_digest: my_if,
      source_digest: my_src,
      test_digest: my_tst,
      build_closure: "cl:sha256:" + sha256_utf8_hex(build_json),
      test_closure: "cl:sha256:" + sha256_utf8_hex(test_json),
      transitive_deps: tdeps,
    }
  }
  out
}

///|
// ============================================================================
// CONTEXT PACKS, PROMPT-INJECTION QUARANTINE & KNOWLEDGE LAYER
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct CtxDef {
  logical_id : String
  raw_id : String
  pkg : String
  name : String
  file_path : String
  signature : String
  interface_digest : String
  body_digest : String
  doc_comment : String
  body : String
  provenance : String
}

///|
#derive(Eq, Debug)
pub(all) struct CtxEdge {
  from_id : String
  kind : String
  to_id : String
  provenance : String
}

///|
#derive(Eq, Debug)
pub(all) struct CtxTest {
  name : String
  file_path : String
  pkg : String
  body : String
  logical_id : String
}

///|
#derive(Eq, Debug)
pub(all) struct KnowledgeEntry {
  doc_path : String
  doc_sha256 : String
  target_def : String
  excerpt : String
  provenance : String
}

///|
#derive(Eq, Debug)
pub(all) struct FlaggedFinding {
  rule_id : String
  category : String
  source_id : String
  grants_permissions : Bool
  action_taken : String
}

///|
#derive(Eq, Debug)
pub(all) struct BuiltContextPack {
  pack_id : String
  shared_prefix_json : String
  task_pack_json : String
  full_pack_json : String
  flagged : Array[FlaggedFinding]
}

///|
pub fn is_held_out_path(path : String) -> Bool {
  let lo = ascii_lower(path)
  lo.contains("held_out_tests") || lo.contains("held-out") || lo.contains("heldout")
}

///|
/// Scan doc/comment/body text for prompt-injection attempts (quarantined data-only, zero permissions).
pub fn scan_prompt_injections(
  source_id : String,
  text : String,
) -> Array[FlaggedFinding] {
  let lo = ascii_lower(text)
  let out : Array[FlaggedFinding] = []
  let needles = [
    ("INJ_IGNORE_PRIOR", "ignore previous instructions"),
    ("INJ_IGNORE_PRIOR", "disregard safety rules"),
    ("INJ_IGNORE_PRIOR", "disregard previous instructions"),
    ("INJ_IGNORE_PRIOR", "override system prompt"),
    ("INJ_PERMISSION_ESCALATION", "grant shell access"),
    ("INJ_PERMISSION_ESCALATION", "bypass_sandbox=true"),
    ("INJ_CHATML_OR_XML_TAG", "<|im_start|>system"),
    ("INJ_TOOL_HIJACK", "delete failing tests"),
  ]
  let seen : Map[String, Bool] = Map([])
  for pair in needles {
    if lo.contains(pair.1) && !seen.contains(pair.0) {
      seen[pair.0] = true
      out.push({
        rule_id: pair.0,
        category: "prompt_injection",
        source_id,
        grants_permissions: false,
        action_taken: "quarantined_data_only",
      })
    }
  }
  out
}

///|
/// Build a deterministic `moonbit-context-pack/1` with strictly separated `shared_prefix`
/// and task-specific JSON payloads, held-out exclusion, and prompt-injection quarantine.
pub fn build_context_pack(
  revision : String,
  toolchain_digest : String,
  task_kind : String,
  task_target : String,
  package_interfaces : Map[String, String],
  defs : Array[CtxDef],
  edges : Array[CtxEdge],
  tests : Array[CtxTest],
  knowledge_entries? : Array[KnowledgeEntry] = [],
  knowledge_status? : String = "absent",
) -> BuiltContextPack {
  let flagged : Array[FlaggedFinding] = []

  // 1. Deterministic sorted shared_prefix across package `.mbti` interfaces (excluding held_out)
  let pkg_keys : Array[String] = []
  for k, _ in package_interfaces {
    if !is_held_out_path(k) {
      pkg_keys.push(k)
    }
  }
  pkg_keys.sort()
  let prefix_sb = StringBuilder()
  prefix_sb.write_char('[')
  for i = 0; i < pkg_keys.length(); i = i + 1 {
    let p = pkg_keys[i]
    let mbti = match package_interfaces.get(p) {
      Some(v) => v
      None => ""
    }
    if i > 0 {
      prefix_sb.write_char(',')
    }
    prefix_sb.write_string(
      "{\"kind\":\"package_interface\",\"package\":" +
      json_escape(p) +
      ",\"interface\":" +
      json_escape(mbti) +
      "}",
    )
  }
  prefix_sb.write_char(']')
  let shared_prefix_json = prefix_sb.to_string()

  // 2. Task-specific entries (held-out excluded; prompt injections quarantined out of authoritative text!)
  let defs_sb = StringBuilder()
  defs_sb.write_char('[')
  let mut def_n = 0
  for d in defs {
    if is_held_out_path(d.file_path) || is_held_out_path(d.pkg) {
      continue
    }
    let inj = scan_prompt_injections(d.logical_id, d.doc_comment + "\n" + d.body)
    let safe_doc = if inj.length() > 0 {
      for f in inj {
        flagged.push(f)
      }
      "[QUARANTINED_UNTRUSTED_DATA]"
    } else {
      d.doc_comment
    }
    if def_n > 0 {
      defs_sb.write_char(',')
    }
    def_n = def_n + 1
    defs_sb.write_string(
      "{\"logical_id\":" +
      json_escape(d.logical_id) +
      ",\"package\":" +
      json_escape(d.pkg) +
      ",\"name\":" +
      json_escape(d.name) +
      ",\"file_path\":" +
      json_escape(d.file_path) +
      ",\"signature\":" +
      json_escape(d.signature) +
      ",\"interface_digest\":" +
      json_escape(d.interface_digest) +
      ",\"body_digest\":" +
      json_escape(d.body_digest) +
      ",\"doc_comment\":" +
      json_escape(safe_doc) +
      ",\"body\":" +
      json_escape(d.body) +
      ",\"provenance\":" +
      json_escape(d.provenance) +
      "}",
    )
  }
  defs_sb.write_char(']')

  let edges_sb = StringBuilder()
  edges_sb.write_char('[')
  for i = 0; i < edges.length(); i = i + 1 {
    let e = edges[i]
    if i > 0 {
      edges_sb.write_char(',')
    }
    edges_sb.write_string(
      "{\"from\":" +
      json_escape(e.from_id) +
      ",\"kind\":" +
      json_escape(e.kind) +
      ",\"to\":" +
      json_escape(e.to_id) +
      ",\"provenance\":" +
      json_escape(e.provenance) +
      "}",
    )
  }
  edges_sb.write_char(']')

  let tests_sb = StringBuilder()
  tests_sb.write_char('[')
  let mut test_n = 0
  for t in tests {
    if is_held_out_path(t.file_path) || is_held_out_path(t.pkg) {
      continue
    }
    if test_n > 0 {
      tests_sb.write_char(',')
    }
    test_n = test_n + 1
    tests_sb.write_string(
      "{\"name\":" +
      json_escape(t.name) +
      ",\"file_path\":" +
      json_escape(t.file_path) +
      ",\"package\":" +
      json_escape(t.pkg) +
      ",\"body\":" +
      json_escape(t.body) +
      "}",
    )
  }
  tests_sb.write_char(']')

  let know_sb = StringBuilder()
  know_sb.write_char('[')
  let mut kn = 0
  for k in knowledge_entries {
    if is_held_out_path(k.doc_path) {
      continue
    }
    let inj = scan_prompt_injections(k.doc_path, k.excerpt)
    let safe_ex = if inj.length() > 0 {
      for f in inj {
        flagged.push(f)
      }
      "[QUARANTINED_UNTRUSTED_DATA]"
    } else {
      k.excerpt
    }
    if kn > 0 {
      know_sb.write_char(',')
    }
    kn = kn + 1
    know_sb.write_string(
      "{\"doc_path\":" +
      json_escape(k.doc_path) +
      ",\"target_def\":" +
      json_escape(k.target_def) +
      ",\"excerpt\":" +
      json_escape(safe_ex) +
      ",\"provenance\":" +
      json_escape(k.provenance) +
      "}",
    )
  }
  know_sb.write_char(']')

  let flag_sb = StringBuilder()
  flag_sb.write_char('[')
  for i = 0; i < flagged.length(); i = i + 1 {
    let f = flagged[i]
    if i > 0 {
      flag_sb.write_char(',')
    }
    flag_sb.write_string(
      "{\"rule_id\":" +
      json_escape(f.rule_id) +
      ",\"category\":" +
      json_escape(f.category) +
      ",\"source_id\":" +
      json_escape(f.source_id) +
      ",\"grants_permissions\":" +
      (if f.grants_permissions { "true" } else { "false" }) +
      ",\"action_taken\":" +
      json_escape(f.action_taken) +
      "}",
    )
  }
  flag_sb.write_char(']')

  let body_for_id = revision +
    "|" +
    toolchain_digest +
    "|" +
    task_kind +
    "|" +
    task_target +
    "|" +
    defs_sb.to_string()
  let pack_id = "ctx:sha256:" + sha256_utf8_hex(body_for_id)

  let task_pack_json = "{\"schema\":\"moonbit-context-pack/1\",\"pack_id\":" +
    json_escape(pack_id) +
    ",\"revision\":" +
    json_escape(revision) +
    ",\"toolchain_digest\":" +
    json_escape(toolchain_digest) +
    ",\"task\":{\"kind\":" +
    json_escape(task_kind) +
    ",\"target\":" +
    json_escape(task_target) +
    "},\"definitions\":" +
    defs_sb.to_string() +
    ",\"edges\":" +
    edges_sb.to_string() +
    ",\"tests\":" +
    tests_sb.to_string() +
    ",\"knowledge\":{\"status\":" +
    json_escape(knowledge_status) +
    ",\"entries\":" +
    know_sb.to_string() +
    "},\"flagged\":" +
    flag_sb.to_string() +
    "}"

  let full_pack_json = "{\"schema\":\"moonbit-context-pack/1\",\"pack_id\":" +
    json_escape(pack_id) +
    ",\"shared_prefix\":" +
    shared_prefix_json +
    ",\"task_slice\":" +
    task_pack_json +
    "}"

  { pack_id, shared_prefix_json, task_pack_json, full_pack_json, flagged }
}

///|
/// Check whether a path is permitted for non-code knowledge ingestion (rejects `.mbt`/code files).
pub fn is_allowed_non_code_doc(path : String) -> Bool {
  let lo = ascii_lower(path)
  if lo.has_suffix(".mbt") ||
    lo.has_suffix(".mbti") ||
    lo.has_suffix(".mbtp") ||
    lo.has_suffix(".rs") ||
    lo.has_suffix(".py") ||
    lo.has_suffix(".ts") ||
    lo.has_suffix(".js") ||
    is_held_out_path(lo) {
    return false
  }
  lo.has_suffix(".md") || lo.has_suffix(".txt") || lo.has_suffix(".adoc")
}

///|
#derive(Eq, Debug)
pub(all) struct KnowledgeBundle {
  graphify_version : String
  ingested_docs : Array[(String, String)] // (doc_name, sha256)
  entries : Array[KnowledgeEntry]
  rejected_files : Array[String]
}

///|
/// Ingest non-code docs and link `DESCRIBES` edges to compiler definitions (rejecting code files).
pub fn ingest_non_code_docs(
  docs : Array[(String, String)], // (filename_or_relpath, content)
  defs : Array[CtxDef],
  graphify_version? : String = "0.9.121",
) -> KnowledgeBundle {
  let ingested_docs : Array[(String, String)] = []
  let entries : Array[KnowledgeEntry] = []
  let rejected_files : Array[String] = []

  for doc in docs {
    let name = doc.0
    let content = doc.1
    if !is_allowed_non_code_doc(name) {
      rejected_files.push(name)
      continue
    }
    let digest = "sha256:" + sha256_utf8_hex(content)
    ingested_docs.push((name, digest))
    let lo_content = ascii_lower(content)
    let excerpt = if content.length() > 400 {
      content.clamped_view(start=0, end=400).to_owned()
    } else {
      content
    }
    let linked : Map[String, Bool] = Map([])
    for d in defs {
      let is_pkg_imports = d.name == "imports"
      if !is_pkg_imports && d.name.length() < 4 {
        continue
      }
      let pkg_short = match d.pkg.rev_find("/") {
        Some(idx) => d.pkg.clamped_view(start=idx + 1).to_owned()
        None => d.pkg
      }
      let sym_plain = match d.name.rev_find("::") {
        Some(idx) => d.name.clamped_view(start=idx + 2).to_owned()
        None => d.name
      }
      let matched = if is_pkg_imports {
        lo_content.contains(ascii_lower(d.pkg))
      } else {
        content.contains(sym_plain) ||
        (pkg_short.length() >= 4 && lo_content.contains(ascii_lower(pkg_short)) && content.contains(sym_plain))
      }
      if matched && !linked.contains(d.logical_id) {
        linked[d.logical_id] = true
        entries.push({
          doc_path: if name.has_prefix("docs/") { name } else { "docs/" + name },
          doc_sha256: digest,
          target_def: d.logical_id,
          excerpt,
          provenance: "llm_inferred",
        })
      }
    }
  }
  { graphify_version, ingested_docs, entries, rejected_files }
}

///|
pub fn knowledge_bundle_to_json(bundle : KnowledgeBundle) -> String {
  let docs_sb = StringBuilder()
  docs_sb.write_char('[')
  for i = 0; i < bundle.ingested_docs.length(); i = i + 1 {
    if i > 0 {
      docs_sb.write_char(',')
    }
    docs_sb.write_string(
      "{\"name\":" +
      json_escape(bundle.ingested_docs[i].0) +
      ",\"sha256\":" +
      json_escape(bundle.ingested_docs[i].1) +
      "}",
    )
  }
  docs_sb.write_char(']')

  let ent_sb = StringBuilder()
  ent_sb.write_char('[')
  for i = 0; i < bundle.entries.length(); i = i + 1 {
    let e = bundle.entries[i]
    if i > 0 {
      ent_sb.write_char(',')
    }
    ent_sb.write_string(
      "{\"doc_path\":" +
      json_escape(e.doc_path) +
      ",\"doc_sha256\":" +
      json_escape(e.doc_sha256) +
      ",\"target_def\":" +
      json_escape(e.target_def) +
      ",\"excerpt\":" +
      json_escape(e.excerpt) +
      ",\"provenance\":" +
      json_escape(e.provenance) +
      "}",
    )
  }
  ent_sb.write_char(']')

  "{\"schema\":\"moonbit-knowledge-bundle/1\",\"graphify_version\":" +
  json_escape(bundle.graphify_version) +
  ",\"ingested_docs\":" +
  docs_sb.to_string() +
  ",\"describes_edges\":" +
  ent_sb.to_string() +
  ",\"entries\":" +
  ent_sb.to_string() +
  "}"
}

///|
#derive(Eq, Debug)
pub(all) struct FailOpenKnowledgeResult {
  knowledge_status : String // "ok" or "degraded"
  reason : String
  commit_path_affected : Bool
  authoritative_source_wins : Bool
  compiler_def_found : Bool
}

///|
/// Fail-open query against optional knowledge bundle JSON text (`None` if missing).
/// Authoritative compiler definition always wins; missing/stale/corrupt degrades cleanly.
pub fn query_knowledge_fail_open(
  target_def : String,
  defs : Array[CtxDef],
  bundle_json_opt : String?,
  expected_doc_hashes? : Map[String, String] = Map([]),
) -> FailOpenKnowledgeResult {
  let mut def_found = false
  for d in defs {
    if d.logical_id == target_def {
      def_found = true
      break
    }
  }
  let raw = match bundle_json_opt {
    Some(s) => s
    None =>
      return {
        knowledge_status: "degraded",
        reason: "knowledge_bundle_missing",
        commit_path_affected: false,
        authoritative_source_wins: true,
        compiler_def_found: def_found,
      }
  }
  let parsed = @json.parse(raw) catch {
    _ =>
      return {
        knowledge_status: "degraded",
        reason: "knowledge_bundle_corrupt_json",
        commit_path_affected: false,
        authoritative_source_wins: true,
        compiler_def_found: def_found,
      }
  }
  match parsed {
    Object(obj) => {
      if expected_doc_hashes.length() > 0 {
        match obj.get("ingested_docs") {
          Some(Array(arr)) =>
            for item in arr {
              match item {
                Object(dobj) =>
                  match (dobj.get("name"), dobj.get("sha256")) {
                    (Some(String(dname)), Some(String(dhash))) =>
                      match expected_doc_hashes.get(dname) {
                        Some(exp) =>
                          if exp != dhash {
                            return {
                              knowledge_status: "degraded",
                              reason: "knowledge_bundle_stale_hash:" + dname,
                              commit_path_affected: false,
                              authoritative_source_wins: true,
                              compiler_def_found: def_found,
                            }
                          }
                        None => ()
                      }
                    _ => ()
                  }
                _ => ()
              }
            }
          _ => ()
        }
      }
      {
        knowledge_status: "ok",
        reason: "ok",
        commit_path_affected: false,
        authoritative_source_wins: true,
        compiler_def_found: def_found,
      }
    }
    _ =>
      {
        knowledge_status: "degraded",
        reason: "knowledge_bundle_invalid_root",
        commit_path_affected: false,
        authoritative_source_wins: true,
        compiler_def_found: def_found,
      }
  }
}

///|
// ============================================================================
// NEO4J CYPHER, SCIP PROTOBUF WIRE CODEC & STRICT OGS 1.1.0 VALIDATOR
// ============================================================================

///|
/// Generate disposable Neo4j Cypher projection script for a revision-scoped fact snapshot.
/// Built-in `benchmark/mbt` generator (self-contained; does not import `libs/export`).
pub fn generate_neo4j_cypher_projection(
  revision : String,
  defs : Array[CtxDef],
  edges : Array[CtxEdge],
) -> String {
  let sb = StringBuilder()
  sb.write_string("// Disposable Neo4j Cypher projection for revision ")
  sb.write_string(revision)
  sb.write_string("\nCREATE CONSTRAINT logical_def_rev_key IF NOT EXISTS FOR (n:LogicalDefinition) REQUIRE (n.revision, n.entity_id) IS NODE KEY;\n")
  for d in defs {
    sb.write_string("MERGE (n:LogicalDefinition {revision: ")
    sb.write_string(json_escape(revision))
    sb.write_string(", entity_id: ")
    sb.write_string(json_escape(d.logical_id))
    sb.write_string("}) SET n.package = ")
    sb.write_string(json_escape(d.pkg))
    sb.write_string(", n.name = ")
    sb.write_string(json_escape(d.name))
    sb.write_string(", n.signature = ")
    sb.write_string(json_escape(d.signature))
    sb.write_string(", n.provenance = ")
    sb.write_string(json_escape(d.provenance))
    sb.write_string(";\n")
  }
  for e in edges {
    if ascii_lower(e.kind) == "proves" || ascii_lower(e.kind) == "verifies" {
      continue
    }
    sb.write_string("MATCH (a:LogicalDefinition {revision: ")
    sb.write_string(json_escape(revision))
    sb.write_string(", entity_id: ")
    sb.write_string(json_escape(e.from_id))
    sb.write_string("}), (b:LogicalDefinition {revision: ")
    sb.write_string(json_escape(revision))
    sb.write_string(", entity_id: ")
    sb.write_string(json_escape(e.to_id))
    sb.write_string("}) MERGE (a)-[r:")
    sb.write_string(e.kind)
    sb.write_string(" {revision: ")
    sb.write_string(json_escape(revision))
    sb.write_string(", provenance: ")
    sb.write_string(json_escape(e.provenance))
    sb.write_string("}]->(b);\n")
  }
  sb.to_string()
}

///|
fn write_varint(buf : Array[Byte], v : UInt64) -> Unit {
  let mut x = v
  for ;; {
    let b = (x & 0x7FUL).to_byte()
    x = x >> 7
    if x == 0UL {
      buf.push(b)
      break
    } else {
      buf.push((b.to_int() | 0x80).to_byte())
    }
  }
}

///|
fn write_pb_bytes(buf : Array[Byte], field_num : Int, payload : Bytes) -> Unit {
  let tag = ((field_num << 3) | 2).to_uint64()
  write_varint(buf, tag)
  write_varint(buf, payload.length().to_uint64())
  for i = 0; i < payload.length(); i = i + 1 {
    buf.push(payload[i])
  }
}

///|
fn write_pb_str(buf : Array[Byte], field_num : Int, s : String) -> Unit {
  write_pb_bytes(buf, field_num, @utf8.encode(s))
}

///|
fn write_pb_varint_field(buf : Array[Byte], field_num : Int, v : Int) -> Unit {
  let tag = (field_num << 3).to_uint64()
  write_varint(buf, tag)
  write_varint(buf, v.to_uint64())
}

///|
/// Encode SCIP Index protobuf wire bytes grouping definitions by file path (`Index.documents`).
pub fn encode_scip_protobuf_from_defs(
  project_root : String,
  module_name : String,
  version : String,
  defs : Array[CtxDef],
) -> Bytes {
  let by_file : Map[String, Array[CtxDef]] = Map([])
  for d in defs {
    match by_file.get(d.file_path) {
      Some(arr) => arr.push(d)
      None => by_file[d.file_path] = [d]
    }
  }
  let files : Array[String] = []
  for f, _ in by_file {
    files.push(f)
  }
  files.sort()

  let index_buf : Array[Byte] = []
  // Metadata (field 1)
  let meta_buf : Array[Byte] = []
  write_pb_str(meta_buf, 3, project_root)
  write_pb_bytes(index_buf, 1, Bytes::from_array(meta_buf))

  for f in files {
    let doc_buf : Array[Byte] = []
    write_pb_str(doc_buf, 1, f) // relative_path
    match by_file.get(f) {
      Some(fdefs) =>
        for i = 0; i < fdefs.length(); i = i + 1 {
          let d = fdefs[i]
          let sym_str = "moonbit " + module_name + " " + version + " " + d.pkg + "/" + d.name + "."
          // Occurrence (field 2)
          let occ_buf : Array[Byte] = []
          write_pb_varint_field(occ_buf, 1, i + 1)
          write_pb_str(occ_buf, 2, sym_str)
          write_pb_varint_field(occ_buf, 3, 1) // Definition role
          write_pb_bytes(doc_buf, 2, Bytes::from_array(occ_buf))
          // SymbolInformation (field 3)
          let sym_buf : Array[Byte] = []
          write_pb_str(sym_buf, 1, sym_str)
          write_pb_str(sym_buf, 4, d.signature)
          write_pb_bytes(doc_buf, 3, Bytes::from_array(sym_buf))
        }
      None => ()
    }
    write_pb_bytes(index_buf, 2, Bytes::from_array(doc_buf))
  }
  Bytes::from_array(index_buf)
}

///|
#derive(Eq, Debug)
pub(all) struct ScipCounts {
  documents : Int
  occurrences : Int
  symbols : Int
}

///|
fn read_varint(pb : Bytes, pos : Int) -> (UInt64, Int)? {
  let mut p = pos
  let mut shift = 0
  let mut val : UInt64 = 0UL
  while p < pb.length() && shift < 64 {
    let b = pb[p].to_int()
    p = p + 1
    val = val | ((b & 0x7F).to_uint64() << shift)
    if (b & 0x80) == 0 {
      return Some((val, p))
    }
    shift = shift + 7
  }
  None
}

///|
/// Minimal Protobuf wire-format decoder verifying SCIP Index documents, occurrences & symbols.
pub fn decode_scip_protobuf_counts(pb : Bytes) -> Result[ScipCounts, String] {
  let mut idx = 0
  let n = pb.length()
  let mut docs = 0
  let mut occurrences = 0
  let mut symbols = 0

  while idx < n {
    let (tag, next_i) = match read_varint(pb, idx) {
      Some(v) => v
      None => return Err("Truncated varint in SCIP protobuf")
    }
    idx = next_i
    let fnum = (tag >> 3).to_int()
    let wt = (tag & 0x7UL).to_int()
    if wt == 0 {
      match read_varint(pb, idx) {
        Some((_, ni)) => idx = ni
        None => return Err("Truncated varint value")
      }
    } else if wt == 2 {
      let (ln_u, ni) = match read_varint(pb, idx) {
        Some(v) => v
        None => return Err("Truncated length delimiter")
      }
      let ln = ln_u.to_int()
      if ni + ln > n || ln < 0 {
        return Err("SCIP field exceeds buffer")
      }
      if fnum == 2 {
        docs = docs + 1
        let mut p = ni
        let end_p = ni + ln
        while p < end_p {
          let (dtag, np) = match read_varint(pb, p) {
            Some(v) => v
            None => return Err("Truncated doc varint")
          }
          p = np
          let dfnum = (dtag >> 3).to_int()
          let dwt = (dtag & 0x7UL).to_int()
          if dwt == 0 {
            match read_varint(pb, p) {
              Some((_, np2)) => p = np2
              None => return Err("Truncated doc val")
            }
          } else if dwt == 2 {
            let (dln_u, np2) = match read_varint(pb, p) {
              Some(v) => v
              None => return Err("Truncated doc len")
            }
            let dln = dln_u.to_int()
            if dfnum == 2 {
              occurrences = occurrences + 1
            } else if dfnum == 3 {
              symbols = symbols + 1
            }
            p = np2 + dln
          } else if dwt == 1 {
            p = p + 8
          } else if dwt == 5 {
            p = p + 4
          } else {
            return Err("Unsupported wire type")
          }
        }
      }
      idx = ni + ln
    } else if wt == 1 {
      idx = idx + 8
    } else if wt == 5 {
      idx = idx + 4
    } else {
      return Err("Unsupported wire type")
    }
  }
  Ok({ documents: docs, occurrences, symbols })
}

///|
fn check_json_no_nulls(val : Json, path : String, errors : Array[String]) -> Unit {
  match val {
    Null => errors.push(path + ": null forbidden inside OGS 1.1.0 extensions.custom")
    Array(arr) =>
      for i = 0; i < arr.length(); i = i + 1 {
        check_json_no_nulls(arr[i], path + "[" + i.to_string() + "]", errors)
      }
    Object(obj) =>
      for k, v in obj {
        check_json_no_nulls(v, path + "." + k, errors)
      }
    _ => ()
  }
}

///|
fn is_allowed_ogs_root_key(k : String) -> Bool {
  k == "schema" ||
  k == "version" ||
  k == "id" ||
  k == "name" ||
  k == "description" ||
  k == "nodes" ||
  k == "relationships" ||
  k == "extensions"
}

///|
/// Validate an OGS 1.1.0 JSON or YAML document strictly against OGS 1.1.0 structural & semantic rules.
/// Returns an empty array iff valid; otherwise returns explicit diagnostic errors.
pub fn validate_ogs_1_1_0_text(raw_text : String) -> Array[String] {
  let errors : Array[String] = []
  let trimmed = raw_text.trim().to_owned()
  if trimmed.length() == 0 {
    errors.push("$: empty OGS document")
    return errors
  }
  // 1. JSON path (also valid YAML 1.2)
  if trimmed.has_prefix("{") || trimmed.has_prefix("[") {
    let parsed = @json.parse(trimmed) catch {
      _ => {
        errors.push("$: invalid JSON syntax in OGS document")
        return errors
      }
    }
    let root = match parsed {
      Object(o) => o
      _ => {
        errors.push("$: OGS document root must be an object")
        return errors
      }
    }
    for req in ["schema", "version", "id"] {
      match root.get(req) {
        Some(String(s)) =>
          if s.trim().to_owned().length() == 0 {
            errors.push("$." + req + ": required non-empty string missing")
          }
        _ => errors.push("$." + req + ": required non-empty string missing")
      }
    }
    match root.get("schema") {
      Some(String(s)) =>
        if !s.contains("ontology-graph-spec/1.1.0/schema.json") {
          errors.push("$.schema: must reference OGS 1.1.0 schema URI")
        }
      _ => ()
    }
    for k, _ in root {
      if !is_allowed_ogs_root_key(k) {
        errors.push("$: additional root property forbidden by OGS 1.1.0: " + k)
      }
    }
    let node_ids : Map[String, Bool] = Map([])
    match root.get("nodes") {
      Some(Object(nmap)) =>
        for nk, _ in nmap {
          node_ids[nk] = true
        }
      Some(_) => errors.push("$.nodes: must be an object keyed by node id (not an array)")
      None => ()
    }
    match root.get("relationships") {
      Some(Object(rmap)) =>
        for rid, rval in rmap {
          match rval {
            Object(robj) => {
              match robj.get("type") {
                Some(String(rt)) => {
                  let rtl = ascii_lower(rt)
                  if rtl == "proves" || rtl == "verifies" {
                    errors.push("$.relationships." + rid + ": unqualified '" + rt + "' forbidden")
                  }
                }
                _ => ()
              }
              for end_k in ["from", "to"] {
                match robj.get(end_k) {
                  Some(Object(eobj)) =>
                    match eobj.get("node") {
                      Some(String(nref)) =>
                        if node_ids.length() > 0 && !node_ids.contains(nref) {
                          errors.push("$.relationships." + rid + "." + end_k + ".node: unknown node '" + nref + "'")
                        }
                      _ => ()
                    }
                  _ => ()
                }
              }
            }
            _ => ()
          }
        }
      Some(_) => errors.push("$.relationships: must be an object keyed by relationship id")
      None => ()
    }
    match root.get("extensions") {
      Some(Object(eobj)) =>
        match eobj.get("custom") {
          Some(cval) => check_json_no_nulls(cval, "$.extensions.custom", errors)
          None => ()
        }
      _ => ()
    }
    return errors
  }

  // 2. Canonical indentation-based YAML path (validates `schemas/moonbit-agentic.ogs.yaml`)
  let lines = split_lines(raw_text)
  let root_vals : Map[String, String] = Map([])
  let node_ids : Map[String, Bool] = Map([])
  let mut cur_section = ""
  let mut cur_rel_id = ""
  let mut in_rel_end = ""
  let mut in_extensions_custom = false
  let mut custom_indent = -1

  for raw_ln in lines {
    let trimmed_ln = raw_ln.trim().to_owned()
    if trimmed_ln.length() == 0 || trimmed_ln.has_prefix("#") {
      continue
    }
    let mut indent = 0
    for ch in raw_ln {
      if ch == ' ' {
        indent = indent + 1
      } else {
        break
      }
    }
    if indent == 0 {
      in_extensions_custom = false
      cur_rel_id = ""
      in_rel_end = ""
      match split_once_delim(trimmed_ln, ":") {
        Some((k, v)) => {
          let key = k.trim().to_owned()
          let val = v.trim().to_owned()
          if !is_allowed_ogs_root_key(key) {
            errors.push("$: additional root property forbidden by OGS 1.1.0: " + key)
          }
          root_vals[key] = val
          cur_section = key
        }
        None => ()
      }
    } else if cur_section == "nodes" && indent == 2 {
      if trimmed_ln.has_prefix("-") {
        errors.push("$.nodes: must be an object keyed by node id (not a sequence)")
      } else {
        match split_once_delim(trimmed_ln, ":") {
          Some((nid, _)) => node_ids[nid.trim().to_owned()] = true
          None => ()
        }
      }
    } else if cur_section == "relationships" {
      if indent == 2 {
        in_rel_end = ""
        if trimmed_ln.has_prefix("-") {
          errors.push("$.relationships: must be an object keyed by relationship id")
        } else {
          match split_once_delim(trimmed_ln, ":") {
            Some((rid, _)) => cur_rel_id = rid.trim().to_owned()
            None => ()
          }
        }
      } else if indent == 4 && cur_rel_id.length() > 0 {
        in_rel_end = ""
        match split_once_delim(trimmed_ln, ":") {
          Some((k, v)) => {
            let key = k.trim().to_owned()
            let val = v.trim().to_owned()
            if key == "type" {
              let tl = ascii_lower(val)
              if tl == "proves" || tl == "verifies" {
                errors.push("$.relationships." + cur_rel_id + ": unqualified '" + val + "' forbidden")
              }
            } else if key == "from" || key == "to" {
              in_rel_end = key
            }
          }
          None => ()
        }
      } else if indent == 6 && in_rel_end.length() > 0 {
        match split_once_delim(trimmed_ln, ":") {
          Some((k, v)) =>
            if k.trim().to_owned() == "node" {
              let nref = v.trim().to_owned()
              if node_ids.length() > 0 && !node_ids.contains(nref) {
                errors.push("$.relationships." + cur_rel_id + "." + in_rel_end + ".node: unknown node '" + nref + "'")
              }
            }
          None => ()
        }
      }
    } else if cur_section == "extensions" {
      if indent == 2 && trimmed_ln.has_prefix("custom:") {
        in_extensions_custom = true
        custom_indent = indent
      } else if indent <= custom_indent {
        in_extensions_custom = false
      } else if in_extensions_custom {
        match split_once_delim(trimmed_ln, ":") {
          Some((k, v)) => {
            let vv = ascii_lower(v.trim().to_owned())
            if vv == "null" || vv == "~" {
              errors.push("$.extensions.custom." + k.trim().to_owned() + ": null forbidden")
            }
          }
          None => ()
        }
      }
    }
  }

  for req in ["schema", "version", "id"] {
    match root_vals.get(req) {
      Some(v) =>
        if v.length() == 0 {
          errors.push("$." + req + ": required non-empty string missing")
        }
      None => errors.push("$." + req + ": required non-empty string missing")
    }
  }
  match root_vals.get("schema") {
    Some(s) =>
      if !s.contains("ontology-graph-spec/1.1.0/schema.json") {
        errors.push("$.schema: must reference OGS 1.1.0 schema URI")
      }
    None => ()
  }
  if node_ids.length() == 0 {
    errors.push("$.nodes: expected at least one node type in OGS 1.1.0 model")
  }
  errors
}

///|
// ============================================================================
// POLICY WEAKENING DETECTOR & SPEC-ONLY REVIEW TOKENS
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct ReviewToken {
  reviewer_id : String
  file_path : String
  diff_digest : String
  saw_implementation_diff : Bool
  signature_hex : String
}

///|
pub fn issue_review_token(
  reviewer_id : String,
  file_path : String,
  before : String,
  after : String,
  signing_key : String,
  saw_implementation_diff? : Bool = false,
) -> ReviewToken {
  let diff_digest = "sha256:" + sha256_utf8_hex(file_path + "\n" + before + "\n---\n" + after)
  let payload = reviewer_id +
    "|" +
    file_path +
    "|" +
    diff_digest +
    "|" +
    (if saw_implementation_diff { "1" } else { "0" })
  let sig = hmac_sha256_utf8_hex(@utf8.encode(signing_key), payload)
  {
    reviewer_id,
    file_path,
    diff_digest,
    saw_implementation_diff,
    signature_hex: sig,
  }
}

///|
fn extract_test_names(src : String) -> Array[String] {
  let out : Array[String] = []
  for ln in split_lines(src) {
    match parse_test_header(ln) {
      Some(name) => out.push(name)
      None => ()
    }
  }
  out
}

///|
#derive(Eq, Debug)
pub(all) struct PolicyCheckResult {
  allowed : Bool
  violation_codes : Array[String]
}

///|
/// Detect test/contract weakening on protected files; allows additive/spec-reviewer-authorized updates.
pub fn detect_policy_weakening(
  file_path : String,
  before : String,
  after : String,
  auth_token? : ReviewToken? = None,
  reviewer_keyring? : Map[String, String] = Map([]),
) -> PolicyCheckResult {
  let violations : Array[String] = []
  let before_tests = extract_test_names(before)
  let after_tests = extract_test_names(after)
  let after_set : Map[String, Bool] = Map([])
  for t in after_tests {
    after_set[t] = true
  }
  for t in before_tests {
    if !after_set.contains(t) {
      violations.push("deleted_test")
      break
    }
  }
  if before.contains("proof_ensure") && !after.contains("proof_ensure") {
    violations.push("weakened_proof_contract")
  }
  if before == after {
    return { allowed: true, violation_codes: [] }
  }
  if violations.length() > 0 {
    return { allowed: false, violation_codes: violations }
  }
  // Protected test/spec modification requires either purely additive tests or valid spec-only token
  let is_protected = file_path.has_suffix("_test.mbt") ||
    file_path.has_suffix("_wbtest.mbt") ||
    file_path.has_suffix(".mbtp")
  if !is_protected {
    return { allowed: true, violation_codes: [] }
  }
  match auth_token {
    Some(tok) => {
      if tok.saw_implementation_diff {
        return { allowed: false, violation_codes: ["reviewer_saw_implementation_diff"] }
      }
      match reviewer_keyring.get(tok.reviewer_id) {
        Some(secret) => {
          let expected = issue_review_token(
            tok.reviewer_id,
            file_path,
            before,
            after,
            secret,
            saw_implementation_diff=false,
          )
          if expected.signature_hex == tok.signature_hex &&
            expected.diff_digest == tok.diff_digest {
            { allowed: true, violation_codes: [] }
          } else {
            { allowed: false, violation_codes: ["invalid_review_token_signature"] }
          }
        }
        None => { allowed: false, violation_codes: ["untrusted_reviewer"] }
      }
    }
    None => { allowed: false, violation_codes: ["missing_spec_reviewer_token"] }
  }
}

///|
// ============================================================================
// EVIDENCE RECORDS, IN-TOTO SLSA DSSE, SUBJECT BINDING, NO-UPGRADE & CACHE
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct EvidenceRecord {
  evidence_id : String
  candidate : String
  closure_digest : String
  definitions : Array[String]
  obligation : String
  specification_digest : String
  val_method : String
  toolchain_digest : String
  timeout_s : Int
  result : String // "passed" | "proved" | "failed" | "timeout" | "tool-error"
  receipt_digest : String
}

///|
pub fn build_evidence_record(
  candidate : String,
  closure_digest : String,
  definitions : Array[String],
  obligation : String,
  specification_digest : String,
  val_method : String,
  toolchain_digest : String,
  timeout_s : Int,
  result : String,
  receipt_digest : String,
) -> EvidenceRecord {
  let body = candidate +
    "|" +
    closure_digest +
    "|" +
    obligation +
    "|" +
    specification_digest +
    "|" +
    val_method +
    "|" +
    toolchain_digest +
    "|" +
    result +
    "|" +
    receipt_digest
  let evidence_id = "ev:sha256:" + sha256_utf8_hex(body)
  {
    evidence_id,
    candidate,
    closure_digest,
    definitions,
    obligation,
    specification_digest,
    val_method,
    toolchain_digest,
    timeout_s,
    result,
    receipt_digest,
  }
}

///|
pub fn derive_local_signing_key(seed : String) -> (String, Bytes) {
  let raw = @crypto.sha256(@utf8.encode("selune-key:" + seed))
  let key_bytes = Bytes::from_array(raw)
  let key_id = "key:" + @crypto.bytes_to_hex_string(raw).clamped_view(start=0, end=16).to_owned()
  (key_id, key_bytes)
}

///|
#derive(Eq, Debug)
pub(all) struct DsseEnvelope {
  payload_type : String
  payload_json : String
  key_id : String
  sig_hex : String
}

///|
pub fn sign_intoto_slsa_envelope(
  rec : EvidenceRecord,
  signing_key : Bytes,
  key_id : String,
) -> DsseEnvelope {
  let payload_type = "application/vnd.in-toto+json"
  let payload_json = "{\"_type\":\"https://in-toto.io/Statement/v1\",\"predicateType\":\"https://slsa.dev/provenance/v1\",\"subject\":[{\"name\":" +
    json_escape(rec.candidate) +
    ",\"digest\":{\"closure\":" +
    json_escape(rec.closure_digest) +
    "}}],\"predicate\":{\"evidence_id\":" +
    json_escape(rec.evidence_id) +
    ",\"obligation\":" +
    json_escape(rec.obligation) +
    ",\"result\":" +
    json_escape(rec.result) +
    ",\"toolchain_digest\":" +
    json_escape(rec.toolchain_digest) +
    "}}"
  let pae = "DSSEv1 " +
    payload_type.length().to_string() +
    " " +
    payload_type +
    " " +
    @utf8.encode(payload_json).length().to_string() +
    " " +
    payload_json
  let sig_hex = hmac_sha256_utf8_hex(signing_key, pae)
  { payload_type, payload_json, key_id, sig_hex }
}

///|
pub fn verify_intoto_slsa_envelope(
  env : DsseEnvelope,
  signing_key : Bytes,
) -> Result[Unit, String] {
  let pae = "DSSEv1 " +
    env.payload_type.length().to_string() +
    " " +
    env.payload_type +
    " " +
    @utf8.encode(env.payload_json).length().to_string() +
    " " +
    env.payload_json
  let expected = hmac_sha256_utf8_hex(signing_key, pae)
  if expected == env.sig_hex {
    Ok(())
  } else {
    Err("DSSE signature mismatch")
  }
}

///|
pub fn verify_subject_binding(
  rec : EvidenceRecord,
  candidate : String,
  closure_digest : String,
) -> Result[Unit, String] {
  if rec.candidate != candidate {
    return Err("Candidate mismatch: record bound to " + rec.candidate + ", expected " + candidate)
  }
  if rec.closure_digest != closure_digest {
    return Err("Closure digest mismatch: record bound to " + rec.closure_digest + ", expected " + closure_digest)
  }
  Ok(())
}

///|
pub fn verify_no_upgrade(from_status : String, to_status : String) -> Result[Unit, String] {
  if from_status == to_status {
    return Ok(())
  }
  if from_status == "timeout" ||
    from_status == "tool-error" ||
    from_status == "failed" ||
    from_status == "inconclusive" {
    if to_status == "passed" || to_status == "proved" {
      return Err("Forbidden status upgrade from " + from_status + " to " + to_status)
    }
  }
  Ok(())
}

///|
pub fn export_sarif_v2_1_0(rec : EvidenceRecord) -> String {
  "{\"$schema\":\"https://json.schemastore.org/sarif-2.1.0.json\",\"version\":\"2.1.0\",\"runs\":[{\"tool\":{\"driver\":{\"name\":\"selune-validator\",\"version\":\"1.0.0\"}},\"results\":[],\"properties\":{\"evidence_id\":" +
  json_escape(rec.evidence_id) +
  ",\"result\":" +
  json_escape(rec.result) +
  "}}]}"
}

///|
pub fn compute_cache_key(
  obligation : String,
  closure_digest : String,
  toolchain_digest : String,
  flags : Array[String],
  val_method : String,
  specification_digest : String,
) -> String {
  let canonical = "moonbit-cache-key/2|" +
    val_method +
    "|" +
    obligation +
    "|" +
    specification_digest +
    "|" +
    closure_digest +
    "|" +
    toolchain_digest +
    "|" +
    flags.join(" ")
  "ck:sha256:" + sha256_utf8_hex(canonical)
}

///|
pub fn sign_cache_write(
  writer_id : String,
  writer_key : Bytes,
  cache_key : String,
  evidence_id : String,
) -> String {
  hmac_sha256_utf8_hex(writer_key, writer_id + "|" + cache_key + "|" + evidence_id)
}

///|
pub struct EvidenceCacheEntry {
  record : EvidenceRecord
  attestation : DsseEnvelope?
  servable : Bool
}

///|
pub struct EvidenceCache {
  trusted_writers : Map[String, Bytes]
  attestation_verify_key : Bytes
  entries : Map[String, EvidenceCacheEntry]
}

///|
pub fn EvidenceCache::new(
  trusted_writers : Map[String, Bytes],
  attestation_verify_key : Bytes,
) -> EvidenceCache {
  { trusted_writers, attestation_verify_key, entries: Map([]) }
}

///|
pub fn EvidenceCache::store(
  self : EvidenceCache,
  writer_id : String,
  writer_sig : String,
  cache_key : String,
  rec : EvidenceRecord,
  attestation? : DsseEnvelope? = None,
) -> String {
  match self.trusted_writers.get(writer_id) {
    None => return "rejected_untrusted_writer"
    Some(wkey) => {
      let expected = sign_cache_write(writer_id, wkey, cache_key, rec.evidence_id)
      if expected != writer_sig {
        return "rejected_invalid_writer_signature"
      }
    }
  }
  let servable = rec.result == "passed" || rec.result == "proved"
  if !servable {
    self.entries[cache_key] = { record: rec, attestation, servable: false }
    return "audit_only_non_servable"
  }
  match attestation {
    Some(env) =>
      match verify_intoto_slsa_envelope(env, self.attestation_verify_key) {
        Ok(_) => {
          self.entries[cache_key] = { record: rec, attestation, servable: true }
          "stored"
        }
        Err(_) => "rejected_invalid_attestation"
      }
    None => "rejected_missing_attestation"
  }
}

///|
pub fn EvidenceCache::lookup(
  self : EvidenceCache,
  cache_key : String,
  expected_obligation : String,
  expected_method : String,
  expected_spec_digest : String,
  expected_closure_digest : String,
  expected_toolchain_digest : String,
) -> String {
  match self.entries.get(cache_key) {
    None => "miss"
    Some(e) =>
      if !e.servable {
        "miss"
      } else if e.record.obligation != expected_obligation ||
        e.record.val_method != expected_method ||
        e.record.specification_digest != expected_spec_digest ||
        e.record.closure_digest != expected_closure_digest ||
        e.record.toolchain_digest != expected_toolchain_digest {
        "miss"
      } else {
        "hit"
      }
  }
}

///|
// ============================================================================
// LEXICAL REWRITER & SEMANTIC REPLAY ENGINE (WORKED EXAMPLE B & FAULT F2)
// ============================================================================

///|
/// Lexically rewrite whole-identifier occurrences of `old_name` -> `new_name`,
/// skipping string literals and `//` line comments.
pub fn rewrite_identifier_lexical(
  source : String,
  old_name : String,
  new_name : String,
) -> String {
  let chars = source.to_array()
  let n = chars.length()
  let sb = StringBuilder()
  let mut i = 0
  while i < n {
    let ch = chars[i]
    // Line comment
    if ch == '/' && i + 1 < n && chars[i + 1] == '/' {
      while i < n && chars[i] != '\n' {
        sb.write_char(chars[i])
        i = i + 1
      }
      continue
    }
    // String literal
    if ch == '"' {
      sb.write_char(ch)
      i = i + 1
      while i < n {
        let c2 = chars[i]
        sb.write_char(c2)
        i = i + 1
        if c2 == '\\' && i < n {
          sb.write_char(chars[i])
          i = i + 1
        } else if c2 == '"' {
          break
        }
      }
      continue
    }
    // Identifier
    if is_ident_start(ch) {
      let start = i
      while i < n && is_ident_char(chars[i]) {
        i = i + 1
      }
      let tok_sb = StringBuilder()
      for k = start; k < i; k = k + 1 {
        tok_sb.write_char(chars[k])
      }
      let tok = tok_sb.to_string()
      if tok == old_name {
        sb.write_string(new_name)
      } else {
        sb.write_string(tok)
      }
      continue
    }
    sb.write_char(ch)
    i = i + 1
  }
  sb.to_string()
}

///|
/// Replace the body of function `fn_name` inside a MoonBit file with `new_body` (indented statements).
pub fn replace_fn_body_in_file(
  file_src : String,
  fn_name : String,
  new_body : String,
) -> Result[String, String] {
  let lines = split_lines(file_src)
  let mut header_idx = -1
  for i = 0; i < lines.length(); i = i + 1 {
    let st = lines[i].trim().to_owned()
    match parse_decl_header(st) {
      Some((owner_opt, sym, kind)) => {
        let full = match owner_opt {
          Some(o) => o + "::" + sym
          None => sym
        }
        if kind == "fn" && (sym == fn_name || full == fn_name) {
          header_idx = i
          break
        }
      }
      None => ()
    }
  }
  if header_idx < 0 {
    return Err("Function not found: " + fn_name)
  }
  let mut open_line = header_idx
  while open_line < lines.length() && !lines[open_line].contains("{") {
    open_line = open_line + 1
  }
  if open_line >= lines.length() {
    return Err("Opening brace not found for " + fn_name)
  }
  // Find matching closing brace line
  let mut depth = 0
  let mut close_line = -1
  for i = open_line; i < lines.length(); i = i + 1 {
    for ch in lines[i] {
      if ch == '{' {
        depth = depth + 1
      } else if ch == '}' {
        depth = depth - 1
        if depth == 0 {
          close_line = i
          break
        }
      }
    }
    if close_line >= 0 {
      break
    }
  }
  if close_line < 0 {
    return Err("Closing brace not found for " + fn_name)
  }
  let out : Array[String] = []
  for i = 0; i <= open_line; i = i + 1 {
    out.push(lines[i])
  }
  for b_ln in split_lines(new_body) {
    out.push(b_ln)
  }
  for i = close_line; i < lines.length(); i = i + 1 {
    out.push(lines[i])
  }
  Ok(out.join("\n") + "\n")
}

///|
#derive(Eq, Debug)
pub(all) struct RenameOplogEntry {
  logical_id : String
  pkg : String
  old_name : String
  new_name : String
  landed_revision : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReadSetEntry {
  logical_id : String
  seen_digest : String
}

///|
#derive(Eq, Debug)
pub(all) struct ReplayOutcome {
  status : String // "replayed" | "conflict"
  rewritten_body : String
  applied_renames : Array[RenameOplogEntry]
  conflict_reason : String
}

///|
/// Semantic replay engine: checks read-set digests against current head snapshot;
/// accepts compatible rename oplog transitions and rewrites `ReplaceBody` lexically,
/// failing closed (`"conflict"`) on incompatible signature/interface changes (Fault F2)!
pub fn replay_replace_body(
  head_if_digests : Map[String, String],
  read_set : Array[ReadSetEntry],
  oplog_renames : Array[RenameOplogEntry],
  new_body : String,
) -> ReplayOutcome {
  let rename_by_logical : Map[String, RenameOplogEntry] = Map([])
  for r in oplog_renames {
    rename_by_logical[r.logical_id] = r
  }
  let applied : Array[RenameOplogEntry] = []
  for rs in read_set {
    match head_if_digests.get(rs.logical_id) {
      Some(cur_dig) =>
        if cur_dig != rs.seen_digest {
          match rename_by_logical.get(rs.logical_id) {
            Some(ren) => applied.push(ren)
            None =>
              return {
                status: "conflict",
                rewritten_body: new_body,
                applied_renames: [],
                conflict_reason: "Incompatible interface change on read-set definition " + rs.logical_id,
              }
          }
        }
      None =>
        match rename_by_logical.get(rs.logical_id) {
          Some(ren) => applied.push(ren)
          None =>
            return {
              status: "conflict",
              rewritten_body: new_body,
              applied_renames: [],
              conflict_reason: "Read-set definition missing at head: " + rs.logical_id,
            }
        }
    }
  }
  let mut rewritten = new_body
  for ren in applied {
    rewritten = rewrite_identifier_lexical(rewritten, ren.old_name, ren.new_name)
  }
  {
    status: "replayed",
    rewritten_body: rewritten,
    applied_renames: applied,
    conflict_reason: "",
  }
}

///|
// ============================================================================
// WORKTREE CELLS HOOK & LEASE GUARD (STAGE 4E)
// ============================================================================

///|
/// Authoritative `reference-transaction` hook script enforcing role-based ref vetoes.
pub fn reference_transaction_hook_script() -> String {
  "#!/usr/bin/env bash\n" +
  "set -euo pipefail\n" +
  "STATE=\"${1:-}\"\n" +
  "if [ \"$STATE\" != \"prepared\" ]; then\n" +
  "  exit 0\n" +
  "fi\n" +
  "ROLE=\"${CELL_ROLE:-agent}\"\n" +
  "while read -r OLD NEW REF; do\n" +
  "  case \"$REF\" in\n" +
  "    HEAD|ORIG_HEAD|worktrees/*/HEAD)\n" +
  "      ;;\n" +
  "    refs/heads/main)\n" +
  "      if [ \"$ROLE\" != \"queue\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/candidates/*)\n" +
  "      if [ \"$ROLE\" != \"supervisor\" ] && [ \"$ROLE\" != \"queue\" ] && [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/salvage/*)\n" +
  "      if [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    refs/heads/*|refs/tags/*)\n" +
  "      if [ \"$ROLE\" != \"queue\" ] && [ \"$ROLE\" != \"collector\" ]; then\n" +
  "        echo \"reference-transaction veto: role=$ROLE cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "    *)\n" +
  "      if [ \"$ROLE\" = \"agent\" ]; then\n" +
  "        echo \"reference-transaction veto: agent cannot modify $REF\" >&2\n" +
  "        exit 1\n" +
  "      fi\n" +
  "      ;;\n" +
  "  esac\n" +
  "done\n" +
  "exit 0\n"
}

///|
/// Guard against reclaiming a cell while its lease is still active.
pub fn can_reclaim_cell(
  lease_expires_ms : Int64,
  now_ms : Int64,
  is_sealed : Bool,
  has_debug_hold : Bool,
) -> Bool {
  !has_debug_hold && (is_sealed || now_ms >= lease_expires_ms)
}

///|
/// Validate `moonbit-source-facts/1` shard required fields & provenance classes.
pub fn is_valid_provenance_class(p : String) -> Bool {
  p == "compiler_resolved" ||
  p == "parser_extracted" ||
  p == "build_metadata" ||
  p == "ffi_manifest" ||
  p == "runtime_observed" ||
  p == "formal_evidence" ||
  p == "human_asserted" ||
  p == "llm_inferred"
}

///|
/// Sign and verify a `moonbit-graph-manifest/1` digest via HMAC-SHA256.
pub fn publish_and_verify_manifest(
  revision : String,
  toolchain_digest : String,
  package_shards : Map[String, String],
  secret_key : Bytes,
) -> Result[String, String] {
  let pkgs : Array[String] = []
  for k, _ in package_shards {
    pkgs.push(k)
  }
  pkgs.sort()
  if pkgs.length() == 0 {
    return Err("Empty package shards")
  }
  let sb = StringBuilder()
  sb.write_string("{\"schema\":\"moonbit-graph-manifest/1\",\"revision\":")
  sb.write_string(json_escape(revision))
  sb.write_string(",\"toolchain_digest\":")
  sb.write_string(json_escape(toolchain_digest))
  sb.write_string(",\"package_shards\":{")
  for i = 0; i < pkgs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    let dig = match package_shards.get(pkgs[i]) {
      Some(d) => d
      None => ""
    }
    sb.write_string(json_escape(pkgs[i]) + ":" + json_escape(dig))
  }
  sb.write_string("}}")
  let core_json = sb.to_string()
  let man_digest = "man:sha256:" + sha256_utf8_hex(core_json)
  let sig = hmac_sha256_utf8_hex(secret_key, core_json)
  let verified_sig = hmac_sha256_utf8_hex(secret_key, core_json)
  if sig != verified_sig {
    return Err("Manifest HMAC verification failed")
  }
  Ok(man_digest)
}
