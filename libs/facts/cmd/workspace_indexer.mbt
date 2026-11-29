///|
/// Read-only MoonBit workspace fact indexer (working tree AND cold commits via
/// private-index `git read-tree` + `git checkout-index`, never mutating the repo).

///|
let default_toolchain_digest : String = "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"

///|
fn trim_ws(s : String) -> String {
  let chars = s.to_array()
  let mut a = 0
  let mut b = chars.length()
  while a < b &&
        (chars[a] == ' ' || chars[a] == '\t' || chars[a] == '\r' || chars[a] == '\n') {
    a = a + 1
  }
  while b > a &&
        (
          chars[b - 1] == ' ' ||
          chars[b - 1] == '\t' ||
          chars[b - 1] == '\r' ||
          chars[b - 1] == '\n'
        ) {
    b = b - 1
  }
  let sb = StringBuilder()
  for i = a; i < b; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.to_string()
}

///|
fn path_basename(p : String) -> String {
  let trimmed = if p.has_suffix("/") && p.length() > 1 {
    p[:p.length() - 1].to_owned()
  } else {
    p
  }
  let parts : Array[String] = []
  for seg in trimmed.split("/") {
    parts.push(seg.to_owned())
  }
  if parts.length() > 0 { parts[parts.length() - 1] } else { trimmed }
}

///|
fn run_git_capture(
  args : Array[String],
  cwd : String,
  extra_env : Array[(String, String)],
) -> (Int, String, String) {
  let td = match host_mkdtemp("mbt-git-") {
    Some(d) => d
    None => return (-1, "", "mkdtemp failed")
  }
  let out_f = td + "/out"
  let err_f = td + "/err"
  let argv : Array[String] = ["git"]
  for a in args {
    argv.push(a)
  }
  let env_all : Array[(String, String)] = [("GIT_NO_LAZY_FETCH", "1")]
  for pair in extra_env {
    env_all.push(pair)
  }
  let rc = host_run_cmd(argv, cwd, env_all, out_f, err_f)
  let out_s = host_read_file_string(out_f).unwrap_or("")
  let err_s = host_read_file_string(err_f).unwrap_or("")
  host_rm_rf(td)
  (rc, trim_ws(out_s), trim_ws(err_s))
}

///|
fn git_head_revision(repo_dir : String) -> String {
  let (rc, out, _) = run_git_capture(["-C", repo_dir, "rev-parse", "HEAD"], "", [])
  if rc == 0 && out.length() >= 7 {
    "rev:" + out
  } else {
    "rev:0000000000000000000000000000000000000000"
  }
}

///|
struct PkgScanInfo {
  dir : String
  rel_pkg : String
  full_pkg : String
  leaf : String
  mbti_text : String
  src_concat : String
  pkg_source_digest : String
  pkg_if_digest : String
  decls : Array[@facts.MbtiDecl]
  imports : Array[String]
}

///|
fn list_non_test_mbt_files(pkg_dir : String) -> Array[String] {
  let out : Array[String] = []
  for name in host_list_dir(pkg_dir) {
    if name.has_suffix(".mbt") && !name.has_suffix("_test.mbt") {
      let full = pkg_dir + "/" + name
      if host_is_file(full) {
        out.push(name)
      }
    }
  }
  out.sort_by(@facts.lex_compare)
  out
}

///|
struct DefSpanEntry {
  ver_id : String
  file_path : String
  start_line : Int
  end_line : Int
  found_in_source : Bool
}

///|
fn split_source_lines(text : String) -> Array[String] {
  let out : Array[String] = []
  for seg in text.split("\n") {
    let s = seg.to_owned()
    if s.has_suffix("\r") {
      out.push(s[:s.length() - 1].to_owned())
    } else {
      out.push(s)
    }
  }
  out
}

///|
fn is_ident_char_local(ch : Char) -> Bool {
  (ch >= 'a' && ch <= 'z') ||
  (ch >= 'A' && ch <= 'Z') ||
  (ch >= '0' && ch <= '9') ||
  ch == '_'
}

///|
fn line_code_before_comment(line : String) -> String {
  let trimmed = trim_ws(line)
  if trimmed.has_prefix("//") ||
    trimmed.has_prefix("#|") ||
    trimmed.has_prefix("$|") {
    return ""
  }
  let chars = line.to_array()
  let n = chars.length()
  let mut in_str = false
  let mut in_char = false
  let mut esc = false
  let sb = StringBuilder()
  for i = 0; i < n; i = i + 1 {
    let c = chars[i]
    if in_str {
      sb.write_char(c)
      if esc {
        esc = false
      } else if c == '\\' {
        esc = true
      } else if c == '"' {
        in_str = false
      }
    } else if in_char {
      sb.write_char(c)
      if esc {
        esc = false
      } else if c == '\\' {
        esc = true
      } else if c == '\'' {
        in_char = false
      }
    } else if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      break
    } else {
      if c == '"' {
        in_str = true
      } else if c == '\'' {
        in_char = true
      }
      sb.write_char(c)
    }
  }
  sb.to_string()
}

///|
fn line_decl_col_matching(
  line : String,
  target_name : String,
  exact_only : Bool,
) -> Int? {
  let code = line_code_before_comment(line)
  if code.length() == 0 {
    return None
  }
  let kws = ["fn", "struct", "enum", "trait", "type", "suberror", "typealias"]
  let chars = code.to_array()
  let n = chars.length()
  let mut i = 0
  let mut in_str = false
  let mut esc = false
  while i < n {
    if in_str {
      if esc {
        esc = false
      } else if chars[i] == '\\' {
        esc = true
      } else if chars[i] == '"' {
        in_str = false
      }
      i = i + 1
    } else if chars[i] == '"' {
      in_str = true
      i = i + 1
    } else if is_ident_char_local(chars[i]) {
      let start = i
      while i < n && is_ident_char_local(chars[i]) {
        i = i + 1
      }
      let wsb = StringBuilder()
      for k = start; k < i; k = k + 1 {
        wsb.write_char(chars[k])
      }
      let word = wsb.to_string()
      if str_in_list(word, kws) {
        let mut j = i
        while j < n && (chars[j] == ' ' || chars[j] == '\t') {
          j = j + 1
        }
        // Support MoonBit 1.0 generic syntax `fn[T] name(...)`
        if word == "fn" && j < n && chars[j] == '[' {
          let mut bdepth = 0
          while j < n {
            if chars[j] == '[' {
              bdepth = bdepth + 1
            } else if chars[j] == ']' {
              bdepth = bdepth - 1
              if bdepth == 0 {
                j = j + 1
                break
              }
            }
            j = j + 1
          }
          while j < n && (chars[j] == ' ' || chars[j] == '\t') {
            j = j + 1
          }
        }
        if j > i && j < n {
          let id_start = j
          while j < n && (is_ident_char_local(chars[j]) || chars[j] == ':') {
            j = j + 1
          }
          let tsb = StringBuilder()
          for k = id_start; k < j; k = k + 1 {
            tsb.write_char(chars[k])
          }
          let tok = tsb.to_string()
          if tok == target_name {
            return Some(id_start)
          } else if !exact_only && tok.has_suffix("::" + target_name) {
            return Some(j - target_name.length())
          }
        }
      }
    } else {
      i = i + 1
    }
  }
  None
}

///|
fn is_top_level_decl_boundary(line : String) -> Bool {
  let t = trim_ws(line)
  if t == "///|" {
    return true
  }
  if t.has_prefix("//") {
    return false
  }
  t.has_prefix("pub ") ||
  t.has_prefix("pub(") ||
  t.has_prefix("fn ") ||
  t.has_prefix("fn[") ||
  t.has_prefix("async fn ") ||
  t.has_prefix("async fn[") ||
  t.has_prefix("struct ") ||
  t.has_prefix("enum ") ||
  t.has_prefix("trait ") ||
  t.has_prefix("type ") ||
  t.has_prefix("typealias ") ||
  t.has_prefix("suberror ") ||
  t.has_prefix("test ") ||
  t.has_prefix("test{") ||
  t.has_prefix("async test ") ||
  t.has_prefix("async test{")
}

///|
fn scan_line_braces(
  line : String,
  init_depth : Int,
  init_seen : Bool,
) -> (Int, Bool, Int) {
  let trimmed = trim_ws(line)
  if trimmed.has_prefix("//") ||
    trimmed.has_prefix("#|") ||
    trimmed.has_prefix("$|") {
    return (init_depth, init_seen, -1)
  }
  let chars = line.to_array()
  let n = chars.length()
  let mut in_str = false
  let mut in_char = false
  let mut esc = false
  let mut depth = init_depth
  let mut seen = init_seen
  let mut last_zero_close = -1
  for i = 0; i < n; i = i + 1 {
    let c = chars[i]
    if in_str {
      if esc {
        esc = false
      } else if c == '\\' {
        esc = true
      } else if c == '"' {
        in_str = false
      }
    } else if in_char {
      if esc {
        esc = false
      } else if c == '\\' {
        esc = true
      } else if c == '\'' {
        in_char = false
      }
    } else if c == '/' && i + 1 < n && chars[i + 1] == '/' {
      break
    } else if c == '"' {
      in_str = true
    } else if c == '\'' {
      in_char = true
    } else if c == '{' {
      depth = depth + 1
      seen = true
    } else if c == '}' {
      if depth > 0 {
        depth = depth - 1
        if depth == 0 {
          last_zero_close = i + 1
        }
      }
    }
  }
  (depth, seen, last_zero_close)
}

///|
fn compute_decl_end_line(
  lines : Array[String],
  start_line : Int,
  start_end_col : Int,
) -> (Int, Int) {
  let mut depth = 0
  let mut seen_open = false
  let mut end_line = start_line
  let mut end_col = start_end_col
  for li = start_line; li < lines.length(); li = li + 1 {
    if !seen_open && li > start_line && is_top_level_decl_boundary(lines[li]) {
      break
    }
    let (nd, ns, close_col) = scan_line_braces(lines[li], depth, seen_open)
    depth = nd
    seen_open = ns
    if seen_open && depth == 0 {
      end_line = li
      end_col = if close_col >= 0 { close_col } else { lines[li].length() }
      let mut next_body = false
      let mut lj = li + 1
      while lj < lines.length() {
        let nt = trim_ws(lines[lj])
        if nt.length() == 0 || (nt.has_prefix("//") && nt != "///|") {
          lj = lj + 1
        } else {
          if nt.has_prefix("{") {
            next_body = true
          }
          break
        }
      }
      if !next_body {
        break
      }
    }
  }
  (end_line, end_col)
}

///|
fn locate_symbol_span_entry_in_pkg(
  pkg_dir : String,
  rel_pkg : String,
  ver_id : String,
  name : String,
) -> (Json, DefSpanEntry) {
  let parts : Array[String] = []
  for seg in name.split("::") {
    parts.push(seg.to_owned())
  }
  let short_name = if parts.length() > 0 { parts[parts.length() - 1] } else { name }
  let mbt_files = list_non_test_mbt_files(pkg_dir)
  let passes : Array[(String, Bool)] = if name.contains("::") {
    [(name, true), (short_name, false)]
  } else {
    [(short_name, false)]
  }
  for pass in passes {
    let (target, exact_only) = pass
    for fname in mbt_files {
      let content = host_read_file_string(pkg_dir + "/" + fname).unwrap_or("")
      let lines = split_source_lines(content)
      for idx = 0; idx < lines.length(); idx = idx + 1 {
        match line_decl_col_matching(lines[idx], target, exact_only) {
          Some(sc) => {
            let name_ec = sc + target.length()
            let (el, ec) = compute_decl_end_line(lines, idx, name_ec)
            let fp = if rel_pkg == "." { fname } else { rel_pkg + "/" + fname }
            let m : Map[String, Json] = Map([])
            m.set("file_path", Json::string(fp))
            m.set("start_line", Json::number(idx.to_double()))
            m.set("start_col", Json::number(sc.to_double()))
            m.set("end_line", Json::number(el.to_double()))
            m.set("end_col", Json::number(ec.to_double()))
            return (
              Json::object(m),
              {
                ver_id,
                file_path: fp,
                start_line: idx,
                end_line: el,
                found_in_source: true,
              },
            )
          }
          None => ()
        }
      }
    }
  }
  let fallback_name = if mbt_files.length() > 0 {
    mbt_files[0]
  } else {
    "pkg.generated.mbti"
  }
  let fp = if rel_pkg == "." { fallback_name } else { rel_pkg + "/" + fallback_name }
  let m : Map[String, Json] = Map([])
  m.set("file_path", Json::string(fp))
  m.set("start_line", Json::number(0.0))
  m.set("start_col", Json::number(0.0))
  m.set("end_line", Json::number(0.0))
  m.set("end_col", Json::number(short_name.length().to_double()))
  (
    Json::object(m),
    {
      ver_id,
      file_path: fp,
      start_line: 0,
      end_line: 0,
      found_in_source: false,
    },
  )
}

///|
/// Resolve the enclosing `DefinitionVersion` id for a cross-package call site
/// `(call_file, call_line)`. Prefers the innermost matching span if nested, and
/// falls back to `fallback_ver` (`pkg_defvers[0]`) ONLY if no enclosing definition
/// span matches at `(call_file, call_line)`.
fn resolve_enclosing_defver(
  def_spans : Array[DefSpanEntry],
  fallback_ver : String,
  call_file : String,
  call_line : Int,
) -> String {
  let mut best_ver : String? = None
  let mut best_width = 0
  let mut best_start = -1
  for sp in def_spans {
    if sp.found_in_source &&
      sp.file_path == call_file &&
      sp.start_line <= call_line &&
      call_line <= sp.end_line {
      let width = sp.end_line - sp.start_line
      let is_better = match best_ver {
        None => true
        Some(_) =>
          width < best_width ||
          (width == best_width && sp.start_line > best_start)
      }
      if is_better {
        best_ver = Some(sp.ver_id)
        best_width = width
        best_start = sp.start_line
      }
    }
  }
  match best_ver {
    Some(v) => v
    None => fallback_ver
  }
}

///|
fn discover_package_dirs(root_dir : String) -> Array[(String, String)] {
  let out : Array[(String, String)] = []
  let packages_dir = root_dir + "/packages"
  if host_is_dir(packages_dir) {
    for entry in host_list_dir(packages_dir) {
      let cand = packages_dir + "/" + entry
      if host_is_dir(cand) && host_is_file(cand + "/moon.pkg") {
        out.push(("packages/" + entry, cand))
      }
    }
  }
  if out.length() == 0 && host_is_file(root_dir + "/moon.pkg") {
    out.push((".", root_dir))
  }
  out.sort_by(fn(a, b) { @facts.lex_compare(a.0, b.0) })
  out
}

///|
fn index_tree_dir(
  tree_dir : String,
  store_dir : String,
  revision : String,
  toolchain_digest : String,
  hmac_key? : String,
  ddl_override? : String,
) -> Json raise StoreError {
  let mod_text = host_read_file_string(tree_dir + "/moon.mod").unwrap_or("")
  let mod_name = @facts.parse_moon_mod_name(mod_text, path_basename(tree_dir))
  let repo_id = "repo:" + mod_name
  let pkg_dirs = discover_package_dirs(tree_dir)

  let pkg_infos : Array[PkgScanInfo] = []
  let defver_by_leaf_name : Map[String, String] = Map([])

  for pair in pkg_dirs {
    let (rel_pkg, pdir) = pair
    let full_pkg = if rel_pkg == "." { mod_name } else { mod_name + "/" + rel_pkg }
    let leaf = path_basename(pdir)
    let mbti_text = host_read_file_string(pdir + "/pkg.generated.mbti").unwrap_or("")
    let mbt_files = list_non_test_mbt_files(pdir)
    let src_sb = StringBuilder()
    for i = 0; i < mbt_files.length(); i = i + 1 {
      if i > 0 {
        src_sb.write_char('\n')
      }
      let fname = mbt_files[i]
      src_sb.write_string("// ")
      src_sb.write_string(fname)
      src_sb.write_char('\n')
      src_sb.write_string(host_read_file_string(pdir + "/" + fname).unwrap_or(""))
    }
    let src_concat = src_sb.to_string()
    let pkg_source_digest = "sha256:" + @facts.sha256_utf8_hex(src_concat)
    let pkg_if_digest = "if:sha256:" + @facts.sha256_utf8_hex(mbti_text)
    let decls = @facts.parse_mbti_declarations(mbti_text)
    let pkg_txt = host_read_file_string(pdir + "/moon.pkg").unwrap_or("")
    let imports = @facts.parse_moon_pkg_imports(pkg_txt)

    for d in decls {
      let safe_id = d.name.replace(old="::", new=".")
      let if_d = "if:sha256:" + @facts.sha256_utf8_hex(d.signature)
      let body_d = "body:sha256:" + @facts.sha256_utf8_hex(src_concat + "::" + d.name)
      let ver_id = "ver:\{rel_pkg}:\{safe_id}:\{if_d[10:18].to_owned()}:\{body_d[12:20].to_owned()}"
      defver_by_leaf_name.set(leaf + "|" + d.name, ver_id)
    }

    pkg_infos.push({
      dir: pdir,
      rel_pkg,
      full_pkg,
      leaf,
      mbti_text,
      src_concat,
      pkg_source_digest,
      pkg_if_digest,
      decls,
      imports,
    })
  }

  let store = SqliteFactStore::open(store_dir, ddl_override?)
  defer store.close()
  let pkg_shard_digests : Array[(String, String)] = []
  let mut wrote_new_count = 0

  for info in pkg_infos {
      let entities : Array[Json] = []
      let edges : Array[Json] = []

      // Repository entity (package-shard scoped; Snapshot is materialized per-revision at publish time
      // so unchanged package shards remain revision-agnostic and structurally shared across commits)
      let repo_props : Map[String, Json] = Map([])
      repo_props.set("repository_id", Json::string(repo_id))
      repo_props.set("name", Json::string(mod_name))
      repo_props.set("default_branch", Json::string("master"))
      let repo_ent : Map[String, Json] = Map([])
      repo_ent.set("entity_id", Json::string(repo_id))
      repo_ent.set("entity_type", Json::string("Repository"))
      repo_ent.set("revision", Json::string(revision))
      repo_ent.set("provenance", Json::string("build_metadata"))
      repo_ent.set("properties", Json::object(repo_props))
      entities.push(Json::object(repo_ent))

      // BuildArtifact (.mbti)
      let mbti_art_id = "art:sha256:" + @facts.sha256_utf8_hex(info.mbti_text)
      let art_props : Map[String, Json] = Map([])
      art_props.set("artifact_digest", Json::string(mbti_art_id))
      art_props.set("kind", Json::string("mbti"))
      art_props.set("package", Json::string(info.rel_pkg))
      art_props.set("target", Json::string("wasm"))
      art_props.set("toolchain_digest", Json::string(toolchain_digest))
      art_props.set("relative_path", Json::string("\{info.rel_pkg}/pkg.generated.mbti"))
      let art_ent : Map[String, Json] = Map([])
      art_ent.set("entity_id", Json::string(mbti_art_id))
      art_ent.set("entity_type", Json::string("BuildArtifact"))
      art_ent.set("revision", Json::string(revision))
      art_ent.set("provenance", Json::string("build_metadata"))
      art_ent.set("properties", Json::object(art_props))
      entities.push(Json::object(art_ent))

      // Dependency interface digests
      let dep_if_pairs : Array[(String, String)] = []
      let dep_if_map : Map[String, Json] = Map([])
      let imported_leaves : Array[String] = []
      for imp in info.imports {
        for other in pkg_infos {
          if imp == other.full_pkg || imp.has_suffix("/" + other.leaf) {
            if !dep_if_map.contains(other.rel_pkg) {
              dep_if_map.set(other.rel_pkg, Json::string(other.pkg_if_digest))
              dep_if_pairs.push((other.rel_pkg, other.pkg_if_digest))
            }
            if !str_in_list(other.leaf, imported_leaves) {
              imported_leaves.push(other.leaf)
            }
          }
        }
      }
      dep_if_pairs.sort_by(fn(a, b) { @facts.lex_compare(a.0, b.0) })
      let seed_sb = StringBuilder()
      seed_sb.write_string(info.pkg_source_digest)
      for p in dep_if_pairs {
        seed_sb.write_char('|')
        seed_sb.write_string(p.0)
        seed_sb.write_char('=')
        seed_sb.write_string(p.1)
      }
      let pkg_closure_digest = "cl:sha256:" + @facts.sha256_utf8_hex(seed_sb.to_string())

      let pkg_defvers : Array[String] = []
      let pkg_def_spans : Array[DefSpanEntry] = []
      for d in info.decls {
        let safe_id = d.name.replace(old="::", new=".")
        let lid = "def:\{info.rel_pkg}/\{d.kind}/\{safe_id}"
        let if_d = "if:sha256:" + @facts.sha256_utf8_hex(d.signature)
        let body_d = "body:sha256:" + @facts.sha256_utf8_hex(info.src_concat + "::" + d.name)
        let ver_id = defver_by_leaf_name.get(info.leaf + "|" + d.name).unwrap_or(
          "ver:\{info.rel_pkg}:\{safe_id}:\{if_d[10:18].to_owned()}:\{body_d[12:20].to_owned()}",
        )
        pkg_defvers.push(ver_id)
        let (span, def_span) = locate_symbol_span_entry_in_pkg(
          info.dir,
          info.rel_pkg,
          ver_id,
          d.name,
        )
        pkg_def_spans.push(def_span)

        let lprops : Map[String, Json] = Map([])
        lprops.set("logical_id", Json::string(lid))
        lprops.set("package", Json::string(info.rel_pkg))
        lprops.set("kind", Json::string(d.kind))
        lprops.set("name", Json::string(d.name))
        lprops.set("visibility", Json::string(d.visibility))
        lprops.set("span", span)
        let lent : Map[String, Json] = Map([])
        lent.set("entity_id", Json::string(lid))
        lent.set("entity_type", Json::string("LogicalDefinition"))
        lent.set("revision", Json::string(revision))
        lent.set("provenance", Json::string("compiler_resolved"))
        lent.set("properties", Json::object(lprops))
        entities.push(Json::object(lent))

        let vprops : Map[String, Json] = Map([])
        vprops.set("logical_id", Json::string(lid))
        vprops.set("interface_digest", Json::string(if_d))
        vprops.set("body_digest", Json::string(body_d))
        vprops.set("closure_digest", Json::string(pkg_closure_digest))
        vprops.set("package", Json::string(info.rel_pkg))
        vprops.set("signature", Json::string(d.signature))
        vprops.set("span", span)
        vprops.set("target", Json::string("wasm"))
        let vent : Map[String, Json] = Map([])
        vent.set("entity_id", Json::string(ver_id))
        vent.set("entity_type", Json::string("DefinitionVersion"))
        vent.set("revision", Json::string(revision))
        vent.set("provenance", Json::string("compiler_resolved"))
        vent.set("properties", Json::object(vprops))
        entities.push(Json::object(vent))

        let e1 : Map[String, Json] = Map([])
        e1.set("edge_id", Json::string("edge:\{info.rel_pkg}:repo-def:\{safe_id}"))
        e1.set("rel_type", Json::string("CONTAINS"))
        e1.set("revision", Json::string(revision))
        e1.set("from_revision", Json::string(revision))
        e1.set("from_id", Json::string(repo_id))
        e1.set("to_revision", Json::string(revision))
        e1.set("to_id", Json::string(ver_id))
        e1.set("provenance", Json::string("compiler_resolved"))
        edges.push(Json::object(e1))

        let e2 : Map[String, Json] = Map([])
        e2.set("edge_id", Json::string("edge:\{info.rel_pkg}:ver-of:\{safe_id}"))
        e2.set("rel_type", Json::string("VERSION_OF"))
        e2.set("revision", Json::string(revision))
        e2.set("from_revision", Json::string(revision))
        e2.set("from_id", Json::string(ver_id))
        e2.set("to_revision", Json::string(revision))
        e2.set("to_id", Json::string(lid))
        e2.set("provenance", Json::string("compiler_resolved"))
        edges.push(Json::object(e2))

        let e3 : Map[String, Json] = Map([])
        e3.set("edge_id", Json::string("edge:\{info.rel_pkg}:mbti-from:\{safe_id}"))
        e3.set("rel_type", Json::string("DERIVED_FROM"))
        e3.set("revision", Json::string(revision))
        e3.set("from_revision", Json::string(revision))
        e3.set("from_id", Json::string(mbti_art_id))
        e3.set("to_revision", Json::string(revision))
        e3.set("to_id", Json::string(ver_id))
        e3.set("provenance", Json::string("build_metadata"))
        edges.push(Json::object(e3))
      }

      // Cross-package @<leaf>.<fn>( call sites (parser_extracted)
      if pkg_defvers.length() > 0 {
        let fallback_ver = pkg_defvers[0]
        for fname in list_non_test_mbt_files(info.dir) {
          let rel_mbt = if info.rel_pkg == "." { fname } else { info.rel_pkg + "/" + fname }
          let src = host_read_file_string(info.dir + "/" + fname).unwrap_or("")
          for c in @facts.find_cross_pkg_calls_in_source(src) {
            if str_in_list(c.callee_leaf, imported_leaves) {
              match defver_by_leaf_name.get(c.callee_leaf + "|" + c.callee_fn) {
                Some(target_ver) => {
                  let caller_ver = resolve_enclosing_defver(
                    pkg_def_spans,
                    fallback_ver,
                    rel_mbt,
                    c.line,
                  )
                  let cprops : Map[String, Json] = Map([])
                  cprops.set("call_site_file", Json::string(rel_mbt))
                  cprops.set("call_site_line", Json::number(c.line.to_double()))
                  cprops.set("call_site_col", Json::number(c.col.to_double()))
                  let ce : Map[String, Json] = Map([])
                  ce.set(
                    "edge_id",
                    Json::string(
                      "edge:\{info.rel_pkg}:call:\{fname}:\{c.line}:\{c.col}:\{c.callee_leaf}.\{c.callee_fn}",
                    ),
                  )
                  ce.set("rel_type", Json::string("CALLS"))
                  ce.set("revision", Json::string(revision))
                  ce.set("from_revision", Json::string(revision))
                  ce.set("from_id", Json::string(caller_ver))
                  ce.set("to_revision", Json::string(revision))
                  ce.set("to_id", Json::string(target_ver))
                  ce.set("provenance", Json::string("parser_extracted"))
                  ce.set("properties", Json::object(cprops))
                  edges.push(Json::object(ce))
                }
                None => ()
              }
            }
          }
        }
      }

      let sk_map : Map[String, Json] = Map([])
      sk_map.set("package_source_digest", Json::string(info.pkg_source_digest))
      sk_map.set("dependency_interface_digests", Json::object(dep_if_map))
      sk_map.set("toolchain_digest", Json::string(toolchain_digest))
      sk_map.set("schema_version", Json::string(@facts.fact_schema_v1))

      let shard_map : Map[String, Json] = Map([])
      shard_map.set("schema", Json::string(@facts.fact_schema_v1))
      shard_map.set("revision", Json::string(revision))
      shard_map.set("toolchain_digest", Json::string(toolchain_digest))
      shard_map.set("package", Json::string(info.rel_pkg))
      shard_map.set("shard_key", Json::object(sk_map))
      shard_map.set("entities", Json::array(entities))
      shard_map.set("edges", Json::array(edges))

      let (sd, wrote_new) = store.write_shard(Json::object(shard_map))
      pkg_shard_digests.push((info.rel_pkg, sd))
      if wrote_new {
        wrote_new_count = wrote_new_count + 1
      }
    }

    let manifest = store.publish_manifest(
      revision,
      toolchain_digest,
      pkg_shard_digests,
      hmac_key?,
      key_id="workspace-indexer-v1",
    )
    let snap = store.export_revision_snapshot(revision)
    let (ent_cnt, edge_cnt) = match snap {
      Object(sm) => {
        let en = match sm.get("entities") {
          Some(Array(a)) => a.length()
          _ => 0
        }
        let ed = match sm.get("edges") {
          Some(Array(a)) => a.length()
          _ => 0
        }
        (en, ed)
      }
      _ => (0, 0)
    }
    let man_dig = match manifest {
      Object(mm) => json_get_str(mm, "manifest_digest")
      _ => ""
    }
    let summary : Map[String, Json] = Map([])
    summary.set("revision", Json::string(revision))
    summary.set("module", Json::string(mod_name))
    summary.set("packages_indexed", Json::number(pkg_shard_digests.length().to_double()))
    summary.set("shards_written", Json::number(wrote_new_count.to_double()))
    summary.set("manifest_digest", Json::string(man_dig))
    summary.set("entity_count", Json::number(ent_cnt.to_double()))
    summary.set("edge_count", Json::number(edge_cnt.to_double()))
    Json::object(summary)
}

///|
/// Index a MoonBit workspace into `SqliteFactStore`.
/// When `commit` is provided, extracts the commit read-only into a private temp dir using
/// `GIT_INDEX_FILE=<tmp>/index` + `git read-tree` + `git checkout-index -a -f --prefix=...`
/// so the target repo's working tree and `.git/index` are NEVER touched.
fn index_workspace_cmd(
  repo_dir : String,
  store_dir : String,
  toolchain_digest~ : String = default_toolchain_digest,
  commit? : String,
  hmac_key? : String,
  ddl_override? : String,
) -> Json raise StoreError {
  let repo_real = host_realpath(repo_dir)
  match commit {
    None => {
      let revision = git_head_revision(repo_real)
      index_tree_dir(
        repo_real,
        store_dir,
        revision,
        toolchain_digest,
        hmac_key?,
        ddl_override?,
      )
    }
    Some(commit_ref) => {
      let (rc_sha, sha, err_sha) = run_git_capture(
        ["-C", repo_real, "rev-parse", commit_ref + "^{commit}"],
        "",
        [],
      )
      if rc_sha != 0 || sha.length() < 7 {
        raise IoError("Failed to resolve commit '\{commit_ref}': \{err_sha}")
      }
      let (rc_gd, git_dir_raw, err_gd) = run_git_capture(
        ["-C", repo_real, "rev-parse", "--absolute-git-dir"],
        "",
        [],
      )
      if rc_gd != 0 || git_dir_raw.length() == 0 {
        raise IoError("Failed to locate git-dir for \{repo_real}: \{err_gd}")
      }
      let (rc_top, toplevel_raw, _) = run_git_capture(
        ["-C", repo_real, "rev-parse", "--show-toplevel"],
        "",
        [],
      )
      let toplevel = if rc_top == 0 && toplevel_raw.length() > 0 {
        host_realpath(toplevel_raw)
      } else {
        repo_real
      }
      let rel_sub = if repo_real != toplevel && repo_real.has_prefix(toplevel + "/") {
        repo_real[toplevel.length() + 1:].to_owned()
      } else {
        ""
      }

      let td = match host_mkdtemp("mbt-facts-cold-") {
        Some(d) => d
        None => raise IoError("Failed to create temp directory for cold commit checkout")
      }
      defer host_rm_rf(td)
      let idx_file = td + "/private.index"
      let tree_prefix = td + "/tree/"
      if !host_mkdir_p(td + "/tree") {
        raise IoError("Failed to create checkout dir under \{td}")
      }
      let git_env = [("GIT_INDEX_FILE", idx_file)]
      let (rc_rt, _, err_rt) = run_git_capture(
        ["--git-dir=" + git_dir_raw, "read-tree", sha],
        "",
        git_env,
      )
      if rc_rt != 0 {
        raise IoError("git read-tree failed for \{sha}: \{err_rt}")
      }
      let (rc_co, _, err_co) = run_git_capture(
        [
          "--git-dir=" + git_dir_raw,
          "checkout-index",
          "-a",
          "-f",
          "--prefix=" + tree_prefix,
        ],
        "",
        git_env,
      )
      if rc_co != 0 {
        raise IoError("git checkout-index failed for \{sha}: \{err_co}")
      }
      let target_tree = if rel_sub.length() > 0 {
        td + "/tree/" + rel_sub
      } else {
        td + "/tree"
      }
      index_tree_dir(
        target_tree,
        store_dir,
        "rev:" + sha,
        toolchain_digest,
        hmac_key?,
        ddl_override?,
      )
    }
  }
}
