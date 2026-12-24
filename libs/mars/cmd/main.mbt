///| Native MoonBit 1.0 RC3 `mars1` executable CLI (`hoskinson/agentic_mars/cmd`).
/// Project-agnostic MARS 1.0 compiler, semantic checker, live Quint/Veil/Lean 4.36.0
/// auditor, coverage & gate evaluator, JSON/Lean emitter, and OpenSpec delta engine.
///
/// Subcommands:
///   mars1 check <file> [--fresh] [--exercise] [--adapter NAME=PATH] [--trace-dir ROW=DIR] [--gates DIR] [--format json | --json]
///   mars1 audit <file> [--fresh] [--gates DIR] [--format json | --json]
///   mars1 coverage <file> [--fresh] [--audit] [--gates DIR] [--format json | --json]
///   mars1 status <file> [--fresh] [--audit] [--gates DIR] [--format json | --json]
///   mars1 emit-graph <file> [--fresh] [--audit] [--gates DIR] [-o <out>]
///   mars1 emit-lean <file> [--fresh] [-o <out>]
///   mars1 diff <base> <revised> [--fresh] [-o <out>]
///   mars1 apply <base> <delta> [--fresh] [-o <out>]

///|
/// Return directory portion of a POSIX path (or `"."` if bare filename).
fn path_dirname(p : String) -> String {
  let mut last_slash = -1
  for i = 0; i < p.length(); i = i + 1 {
    if p[i].to_int() == 47 {
      last_slash = i
    }
  }
  if last_slash < 0 {
    "."
  } else if last_slash == 0 {
    "/"
  } else {
    p[0:last_slash].to_owned()
  }
}

///|
/// Resolve `rel` relative to `base_dir`, preserving absolute paths.
fn resolve_rel_path(base_dir : String, rel : String) -> String {
  if rel.length() == 0 {
    return base_dir
  }
  if rel.has_prefix("/") {
    return rel
  }
  if base_dir == "." || base_dir.length() == 0 {
    rel
  } else if base_dir.has_suffix("/") {
    base_dir + rel
  } else {
    base_dir + "/" + rel
  }
}

///|
/// Compute exact raw-byte lowercase hex SHA-256 of a file, or `(false, "")` if unreadable.
fn hash_file_on_disk(full_path : String) -> (Bool, String) {
  let bytes = @fs.read_file_to_bytes(full_path) catch {
    _ => return (false, "")
  }
  (true, @crypto.bytes_to_hex_string(@crypto.sha256(bytes)))
}

///|
/// Compute canonical DrWatt EARS statement digest:
/// `sha256("drwatt:requirement-statement:v1\0" || utf8(statement))`
/// prefixed with `"sha256-ears-utf8-v1:"`.
fn compute_drwatt_statement_digest(statement : String) -> String {
  let prefix = @utf8.encode("drwatt:requirement-statement:v1")
  let stmt_bytes = @utf8.encode(statement)
  let total = prefix.length() + 1 + stmt_bytes.length()
  let buf = FixedArray::make(total, b'\x00')
  for i = 0; i < prefix.length(); i = i + 1 {
    buf[i] = prefix[i]
  }
  buf[prefix.length()] = b'\x00'
  let off = prefix.length() + 1
  for i = 0; i < stmt_bytes.length(); i = i + 1 {
    buf[off + i] = stmt_bytes[i]
  }
  "sha256-ears-utf8-v1:" + @crypto.bytes_to_hex_string(@crypto.sha256(buf))
}

///|
/// Parse a `.mars` file from disk preserving exact raw-bytes `source_sha256` (M3).
fn parse_mars_file_res(path : String) -> Result[@syntax.MarsDocument, String] {
  let raw_bytes = @fs.read_file_to_bytes(path) catch {
    _ => return Err("error: cannot read file '" + path + "'")
  }
  let raw_sha = @crypto.bytes_to_hex_string(@crypto.sha256(raw_bytes))
  let src = @fs.read_file_to_string(path) catch {
    _ => return Err("error: cannot read UTF-8 file '" + path + "'")
  }
  let doc = @syntax.parse_mars(path, src)
  Ok({ ..doc, source_sha256: raw_sha, })
}

///|
fn resolve_self_exe_path() -> String? {
  if !host_is_native() {
    return None
  }
  let argv = @env.args()
  if argv.is_empty() {
    return None
  }
  let a0 = argv[0]
  let cand = if a0.contains("/") { host_realpath(a0) } else { host_which(a0) }
  if cand.length() > 0 {
    let ok = @fs.is_file(cand) catch { _ => false }
    if ok {
      return Some(cand)
    }
  }
  None
}

///|
fn json_str_field(m : Map[String, Json], key : String) -> String {
  match m.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn is_hex64_str(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for ch in s {
    let cp = ch.to_int()
    if !((cp >= 48 && cp <= 57) || (cp >= 97 && cp <= 102)) {
      return false
    }
  }
  true
}

///|
fn is_valid_mars_id_str(s : String) -> Bool {
  if s.length() == 0 {
    return false
  }
  let c0 = s[0].to_int()
  if !((c0 >= 65 && c0 <= 90) || (c0 >= 97 && c0 <= 122)) {
    return false
  }
  for i = 1; i < s.length(); i = i + 1 {
    let cp = s[i].to_int()
    if !((cp >= 65 && cp <= 90) ||
      (cp >= 97 && cp <= 122) ||
      (cp >= 48 && cp <= 57) ||
      cp == 95 ||
      cp == 46 ||
      cp == 45) {
      return false
    }
  }
  true
}

///|
fn is_valid_ears_digest_str(s : String) -> Bool {
  let pref = "sha256-ears-utf8-v1:"
  s.length() == pref.length() + 64 &&
  s.has_prefix(pref) &&
  is_hex64_str(s[pref.length():].to_owned())
}

///|
fn make_cli_error(
  file : String,
  line : Int32,
  col : Int32,
  code : String,
  message : String,
  block_id : String,
  hint : String,
) -> @syntax.Diagnostic {
  {
    severity: "error",
    code,
    message,
    span: { file, line, col, },
    block_id,
    hint,
  }
}

///|
/// Extract `(id, uid, live_digest, manifest_digest)` records from a DrWatt manifest
/// + optional pinned `identities.json` overlay, validating both strictly (M8).
fn load_drwatt_manifest(
  manifest_path : String,
  declared_path : String,
  identities_path : String,
  identities_sha : String,
  module_prefix : String,
  span : @syntax.Span,
  out : Array[@checker.DrWattEntry],
  extra_diags : Array[@syntax.Diagnostic],
) -> Unit {
  let raw = @fs.read_file_to_string(manifest_path) catch {
    _ => {
      extra_diags.push(
        make_cli_error(
          span.file,
          span.line,
          span.col,
          "source",
          "Cannot read DrWatt manifest '" + declared_path + "'",
          "",
          "Ensure the declared `source drwatt` JSON file exists.",
        ),
      )
      return
    }
  }
  let parsed = @json.parse(raw) catch {
    _ => {
      extra_diags.push(
        make_cli_error(
          span.file,
          span.line,
          span.col,
          "source",
          "Malformed DrWatt JSON manifest '" + declared_path + "'",
          "",
          "Fix the JSON syntax in the DrWatt manifest.",
        ),
      )
      return
    }
  }
  let reqs = match parsed {
    Object(root) => {
      match root.get("version") {
        Some(Number(v, ..)) if v == 1.0 => ()
        _ => {
          extra_diags.push(
            make_cli_error(
              span.file,
              span.line,
              span.col,
              "source",
              "Unsupported DrWatt manifest version",
              "",
              "DrWatt manifest version must be integer 1.",
            ),
          )
          return
        }
      }
      match root.get("requirements") {
        Some(Array(xs)) => xs
        _ => {
          extra_diags.push(
            make_cli_error(
              span.file,
              span.line,
              span.col,
              "source",
              "DrWatt requirements must be an array",
              "",
              "Provide a JSON array under `requirements`.",
            ),
          )
          return
        }
      }
    }
    _ => {
      extra_diags.push(
        make_cli_error(
          span.file,
          span.line,
          span.col,
          "source",
          "DrWatt manifest must be a JSON object",
          "",
          "Fix the DrWatt manifest structure.",
        ),
      )
      return
    }
  }

  // Optional pinned companion identities.json overlay
  let has_overlay = identities_path.length() > 0
  let id_to_uid : Map[String, String] = Map([])
  let id_to_comp_digest : Map[String, String] = Map([])
  if has_overlay {
    let (iexists, isha) = hash_file_on_disk(identities_path)
    if !iexists || (identities_sha.length() > 0 && isha != identities_sha) {
      extra_diags.push(
        make_cli_error(
          span.file,
          span.line,
          span.col,
          "source",
          "Stale identity overlay hash",
          "",
          "Update the pinned sha256 on `identities`.",
        ),
      )
      return
    }
    let comp_raw = @fs.read_file_to_string(identities_path) catch { _ => "" }
    let comp_json = @json.parse(comp_raw) catch {
      _ => {
        extra_diags.push(
          make_cli_error(
            span.file,
            span.line,
            span.col,
            "source",
            "Malformed identity overlay JSON",
            "",
            "Fix JSON syntax in identities overlay.",
          ),
        )
        return
      }
    }
    match comp_json {
      Object(croot) => {
        let ver_ok = match croot.get("version") {
          Some(Number(v, ..)) => v == 1.0
          _ => false
        }
        if croot.length() != 2 || !ver_ok {
          extra_diags.push(
            make_cli_error(
              span.file,
              span.line,
              span.col,
              "source",
              "Unsupported identities version",
              "",
              "Identity overlay must contain exact keys {version: 1, requirements: [...]}.",
            ),
          )
          return
        }
        match croot.get("requirements") {
          Some(Array(cxs)) =>
            for item in cxs {
              match item {
                Object(cm) => {
                  let cid = json_str_field(cm, "id")
                  let cuid = json_str_field(cm, "uid")
                  let cdig = json_str_field(cm, "statement_digest")
                  if cm.length() != 3 ||
                    cid.length() == 0 ||
                    cuid.length() == 0 ||
                    cdig.length() == 0 ||
                    id_to_uid.contains(cid) {
                    extra_diags.push(
                      make_cli_error(
                        span.file,
                        span.line,
                        span.col,
                        "source",
                        "Malformed or duplicate identity overlay record",
                        "",
                        "Each overlay item needs exact keys {id, uid, statement_digest}.",
                      ),
                    )
                    return
                  }
                  id_to_uid[cid] = cuid
                  id_to_comp_digest[cid] = cdig
                }
                _ => {
                  extra_diags.push(
                    make_cli_error(
                      span.file,
                      span.line,
                      span.col,
                      "source",
                      "Malformed identity overlay record",
                      "",
                      "Each overlay entry must be a JSON object.",
                    ),
                  )
                  return
                }
              }
            }
          _ => {
            extra_diags.push(
              make_cli_error(
                span.file,
                span.line,
                span.col,
                "source",
                "Unsupported identities version",
                "",
                "Overlay requirements must be an array.",
              ),
            )
            return
          }
        }
      }
      _ => {
        extra_diags.push(
          make_cli_error(
            span.file,
            span.line,
            span.col,
            "source",
            "Malformed identity overlay JSON",
            "",
            "Overlay must be a JSON object.",
          ),
        )
        return
      }
    }
  }

  let seen_ids : Map[String, Bool] = Map([])
  let seen_uids : Map[String, Bool] = Map([])
  for item in reqs {
    match item {
      Object(rm) => {
        let rid = json_str_field(rm, "id")
        let native_uid = json_str_field(rm, "uid")
        let stmt = json_str_field(rm, "statement")
        let native_digest = json_str_field(rm, "statement_digest")
        if has_overlay {
          match id_to_uid.get(rid) {
            None => {
              extra_diags.push(
                make_cli_error(
                  span.file,
                  span.line,
                  span.col,
                  "source",
                  "Identity overlay must name every source label exactly once",
                  "",
                  "Ensure every manifest id appears in the identities overlay.",
                ),
              )
              return
            }
            Some(ov_uid) => {
              let ov_dig = id_to_comp_digest.get(rid).unwrap_or("")
              if (native_uid.length() > 0 && native_uid != ov_uid) ||
                (native_digest.length() > 0 && native_digest != ov_dig) {
                extra_diags.push(
                  make_cli_error(
                    span.file,
                    span.line,
                    span.col,
                    "source",
                    "Identity overlay disagrees with native identity",
                    "",
                    "Align overlay uid/statement_digest with native fields.",
                  ),
                )
                return
              }
            }
          }
        }
        let uid = if has_overlay {
          id_to_uid.get(rid).unwrap_or(native_uid)
        } else {
          native_uid
        }
        let manifest_digest = if has_overlay {
          id_to_comp_digest.get(rid).unwrap_or(native_digest)
        } else {
          native_digest
        }
        if rid.length() == 0 || !is_valid_mars_id_str(rid) || stmt.length() == 0 {
          extra_diags.push(
            make_cli_error(
              span.file,
              span.line,
              span.col,
              "source",
              "DrWatt requires nonempty id and string statement",
              "",
              "Check requirement id and statement fields.",
            ),
          )
          return
        }
        if seen_ids.contains(rid) || seen_uids.contains(uid) {
          extra_diags.push(
            make_cli_error(
              span.file,
              span.line,
              span.col,
              "source",
              "Duplicate source identity " + rid,
              "",
              "Give each source requirement a unique id and uid.",
            ),
          )
          return
        }
        seen_ids[rid] = true
        seen_uids[uid] = true
        if manifest_digest.length() > 0 &&
          !is_valid_ears_digest_str(manifest_digest) {
          extra_diags.push(
            make_cli_error(
              span.file,
              span.line,
              span.col,
              "source",
              "Malformed statement_digest for " + rid,
              "",
              "Use sha256-ears-utf8-v1:<64 lowercase hex>.",
            ),
          )
          return
        }
        let live_digest = compute_drwatt_statement_digest(stmt)
        out.push({
          id: rid,
          uid,
          statement_digest: live_digest,
          manifest_digest,
          source_path: declared_path,
          module_prefix,
        })
      }
      _ => ()
    }
  }
  if has_overlay && seen_ids.length() != id_to_uid.length() {
    extra_diags.push(
      make_cli_error(
        span.file,
        span.line,
        span.col,
        "source",
        "Identity overlay must name every source label exactly once",
        "",
        "Remove extra labels from the identities overlay.",
      ),
    )
  }
}

///|
/// Extract `(module_name, decl_name)` pairs from a Quint IR JSON file.
fn load_quint_ir_symbols(
  ir_path : String,
  out : Array[(String, String)],
) -> Unit {
  let raw = @fs.read_file_to_string(ir_path) catch { _ => return }
  let parsed = @json.parse(raw) catch { _ => return }
  match parsed {
    Object(root) =>
      match root.get("modules") {
        Some(Array(mods)) =>
          for m in mods {
            match m {
              Object(mm) => {
                let mname = json_str_field(mm, "name")
                match mm.get("declarations") {
                  Some(Array(decls)) =>
                    for d in decls {
                      match d {
                        Object(dm) => {
                          let dname = json_str_field(dm, "name")
                          if mname.length() > 0 && dname.length() > 0 {
                            out.push((mname, dname))
                          }
                        }
                        _ => ()
                      }
                    }
                  _ => ()
                }
              }
              _ => ()
            }
          }
        _ => ()
      }
    _ => ()
  }
}

///|
/// Record an external artifact file digest once per distinct prefixed path key.
fn record_file_digest_prefixed(
  base_dir : String,
  prefix : String,
  raw_path : String,
  seen : Map[String, Bool],
  out : Array[@checker.ExternalFileDigest],
) -> Unit {
  if raw_path.length() == 0 {
    return
  }
  let key = prefix + raw_path
  match seen.get(key) {
    Some(true) => return
    _ => ()
  }
  seen[key] = true
  let resolved = resolve_rel_path(base_dir, raw_path)
  let (exists, sha) = hash_file_on_disk(resolved)
  out.push({ path: key, actual_sha256: sha, exists, })
}

///|
/// Read receipt file and extract all `TREE <oid>` lines (M6).
fn record_receipt_trees(
  base_dir : String,
  prefix : String,
  raw_path : String,
  seen : Map[String, Bool],
  out : Array[@checker.ReceiptTreeInfo],
) -> Unit {
  if raw_path.length() == 0 {
    return
  }
  let key = prefix + raw_path
  if seen.contains(key) {
    return
  }
  seen[key] = true
  let resolved = resolve_rel_path(base_dir, raw_path)
  let text = @fs.read_file_to_string(resolved) catch {
    _ => {
      out.push({ path: key, exists: false, tree_lines: [], })
      return
    }
  }
  let tree_lines : Array[String] = []
  for line in split_lines_lf(text) {
    if line.has_prefix("TREE ") {
      tree_lines.push(line)
    }
  }
  out.push({ path: key, exists: true, tree_lines, })
}

///|
/// Read a `source markdown` file into `markdown_files` for M7 label verification.
fn record_markdown_file(
  base_dir : String,
  prefix : String,
  raw_path : String,
  seen : Map[String, Bool],
  out : Array[@checker.MarkdownSourceFile],
) -> Unit {
  if raw_path.length() == 0 {
    return
  }
  let key = prefix + raw_path
  if seen.contains(key) {
    return
  }
  seen[key] = true
  let resolved = resolve_rel_path(base_dir, raw_path)
  let text = @fs.read_file_to_string(resolved) catch {
    _ => {
      out.push({ path: key, exists: false, content: "", })
      return
    }
  }
  out.push({ path: key, exists: true, content: text, })
}

///|
/// Read a `code_pin` / `x-code-pin.file` source file into `code_pin_files` for symbol verification.
fn record_code_pin_file(
  base_dir : String,
  prefix : String,
  raw_path : String,
  seen : Map[String, Bool],
  out : Array[@checker.CodePinFile],
) -> Unit {
  if raw_path.length() == 0 {
    return
  }
  let key = prefix + raw_path
  if seen.contains(key) {
    return
  }
  seen[key] = true
  let resolved = resolve_rel_path(base_dir, raw_path)
  let text = @fs.read_file_to_string(resolved) catch {
    _ => {
      out.push({ path: key, exists: false, content: "", })
      return
    }
  }
  out.push({ path: key, exists: true, content: text, })
}

///|
/// Load and strictly validate review gate sidecars from `--gates DIR` or `<mars_dir>/gates` (M4).
fn load_gate_sidecars(
  gates_dir : String,
  out : Array[@checker.GateRecord],
  extra_diags : Array[@syntax.Diagnostic],
) -> Unit {
  let is_d = @fs.is_dir(gates_dir) catch { _ => false }
  if !is_d {
    return
  }
  let entries = @fs.read_dir(gates_dir) catch { _ => return }
  let files : Array[String] = []
  for ent in entries {
    if ent.has_suffix(".json") {
      files.push(ent)
    }
  }
  files.sort()
  for fname in files {
    let fpath = resolve_rel_path(gates_dir, fname)
    let raw = @fs.read_file_to_string(fpath) catch {
      _ => {
        extra_diags.push(
          make_cli_error(
            fpath, 1, 1, "gate", "Cannot read gate sidecar file", "", "Ensure gate sidecar JSON file is readable UTF-8.",
          ),
        )
        continue
      }
    }
    let parsed = @json.parse(raw) catch {
      _ => {
        extra_diags.push(
          make_cli_error(
            fpath, 1, 1, "gate", "Malformed review record JSON", "", "Ensure gate sidecar conforms to mars-gate-sidecar.v1.schema.json.",
          ),
        )
        continue
      }
    }
    let schema_errs = @emit.validate_gate_sidecar_json(parsed)
    match parsed {
      Object(m) if schema_errs.is_empty() =>
        out.push({
          schema_version: 1,
          module_name: json_str_field(m, "module"),
          row: json_str_field(m, "row"),
          row_hash: json_str_field(m, "row_hash"),
          module_sha256: json_str_field(m, "module_sha256"),
          seat: json_str_field(m, "seat"),
          family: json_str_field(m, "family"),
          verdict: json_str_field(m, "verdict"),
          freshness: "STALE",
        })
      _ => {
        let detail = if schema_errs.is_empty() {
          "Malformed review record"
        } else {
          "Malformed review record: " + schema_errs[0]
        }
        extra_diags.push(
          make_cli_error(
            fpath, 1, 1, "gate", detail, "", "Gate sidecar must conform to mars-gate-sidecar.v1.schema.json.",
          ),
        )
      }
    }
  }
}

///|
/// Scan one module's directives, blocks, and recursive pinned `import`s (M2, M6, M7, M8).
fn collect_module_artifacts(
  mars_file : String,
  doc : @syntax.MarsDocument,
  prefix : String,
  chain_realpaths : Array[String],
  mod_dirs : Map[String, String],
  imported_modules : Array[@checker.ImportedModule],
  file_digests : Array[@checker.ExternalFileDigest],
  seen_paths : Map[String, Bool],
  drwatt_entries : Array[@checker.DrWattEntry],
  quint_symbols : Array[(String, String)],
  receipt_trees : Array[@checker.ReceiptTreeInfo],
  seen_receipts : Map[String, Bool],
  markdown_files : Array[@checker.MarkdownSourceFile],
  seen_markdown : Map[String, Bool],
  code_pin_files : Array[@checker.CodePinFile],
  seen_code_pins : Map[String, Bool],
  receipt_infos : Array[@checker.ReceiptEvidenceInfo],
  seen_receipt_infos : Map[String, Bool],
  lean_import_files : Array[@checker.CodePinFile],
  seen_lean_imports : Map[String, Bool],
  check_fresh : Bool,
  extra_diags : Array[@syntax.Diagnostic],
) -> Unit {
  let base_dir = path_dirname(mars_file)
  mod_dirs[prefix] = base_dir

  for dir in doc.directives {
    if dir.target_path.length() > 0 {
      record_file_digest_prefixed(
        base_dir,
        prefix,
        dir.target_path,
        seen_paths,
        file_digests,
      )
    }
    if dir.identities_path.length() > 0 {
      record_file_digest_prefixed(
        base_dir,
        prefix,
        dir.identities_path,
        seen_paths,
        file_digests,
      )
    }
    if dir.kind == "import" {
      let child_path = resolve_rel_path(base_dir, dir.target_path)
      let child_real = host_realpath(child_path)
      let mut is_cycle = false
      for p in chain_realpaths {
        if p == child_real {
          is_cycle = true
          break
        }
      }
      if is_cycle {
        extra_diags.push(
          make_cli_error(
            mars_file,
            dir.span.line,
            dir.span.col,
            "import-cycle",
            "Cyclic MARS import at '" + dir.target_path + "'",
            "",
            "Break the import cycle between MARS modules.",
          ),
        )
        continue
      }
      let (cexists, csha) = hash_file_on_disk(child_path)
      let imp_digest_key = prefix + dir.target_path
      if !seen_paths.contains(imp_digest_key) {
        seen_paths[imp_digest_key] = true
        file_digests.push({
          path: imp_digest_key,
          actual_sha256: csha,
          exists: cexists,
        })
      }
      if !cexists {
        extra_diags.push(
          make_cli_error(
            mars_file,
            dir.span.line,
            dir.span.col,
            "stale-import",
            "Imported module not found: '" + dir.target_path + "'",
            "",
            "Ensure the imported MARS file exists relative to this module.",
          ),
        )
        continue
      }
      if csha != dir.sha256 {
        extra_diags.push(
          make_cli_error(
            mars_file,
            dir.span.line,
            dir.span.col,
            "stale-import",
            "Stale file hash for imported module '" + dir.target_path + "'",
            "",
            "Review changes in the imported module and update its pinned sha256.",
          ),
        )
        continue
      }
      let child_src = @fs.read_file_to_string(child_path) catch {
        _ => {
          extra_diags.push(
            make_cli_error(
              mars_file,
              dir.span.line,
              dir.span.col,
              "stale-import",
              "Cannot read imported UTF-8 module '" + dir.target_path + "'",
              "",
              "Check file permissions and UTF-8 encoding.",
            ),
          )
          continue
        }
      }
      let child_parsed = @syntax.parse_mars(child_path, child_src)
      let child_doc : @syntax.MarsDocument = {
        ..child_parsed,
        source_sha256: csha,
      }
      let next_alias = prefix + dir.alias_name
      let next_prefix = next_alias + "."
      let next_chain = chain_realpaths.copy()
      next_chain.push(child_real)
      // Load recursively before appending (matches checker.py order)
      collect_module_artifacts(
        child_path, child_doc, next_prefix, next_chain, mod_dirs, imported_modules,
        file_digests, seen_paths, drwatt_entries, quint_symbols, receipt_trees, seen_receipts,
        markdown_files, seen_markdown, code_pin_files, seen_code_pins, receipt_infos,
        seen_receipt_infos, lean_import_files, seen_lean_imports, check_fresh, extra_diags,
      )
      imported_modules.push({
        alias_name: next_alias,
        prefix: next_prefix,
        module_name: child_doc.name,
        declared_path: dir.target_path,
        sha256: dir.sha256,
        doc: child_doc,
      })
    } else if dir.kind == "source-drwatt" ||
      dir.kind == "source drwatt" ||
      dir.kind == "drwatt" ||
      (dir.kind == "source" && dir.target_path.has_suffix(".json")) {
      if dir.target_path.length() > 0 {
        let mpath = resolve_rel_path(base_dir, dir.target_path)
        let ipath = if dir.identities_path.length() > 0 {
          resolve_rel_path(base_dir, dir.identities_path)
        } else {
          ""
        }
        load_drwatt_manifest(
          mpath,
          dir.target_path,
          ipath,
          dir.identities_sha256,
          prefix,
          dir.span,
          drwatt_entries,
          extra_diags,
        )
      }
    } else if dir.kind == "source-markdown" ||
      dir.kind == "source markdown" ||
      dir.kind == "markdown" {
      if dir.target_path.length() > 0 {
        record_markdown_file(
          base_dir,
          prefix,
          dir.target_path,
          seen_markdown,
          markdown_files,
        )
      }
    } else if dir.kind == "lean-import" {
      if dir.target_path.length() > 0 {
        record_code_pin_file(
          base_dir,
          prefix,
          dir.target_path,
          seen_lean_imports,
          lean_import_files,
        )
      }
    }
  }

  for blk in doc.blocks {
    for xpair in @checker.extract_x_sha256_pairs(blk) {
      if xpair.1.length() > 0 {
        record_file_digest_prefixed(
          base_dir,
          prefix,
          xpair.1,
          seen_paths,
          file_digests,
        )
      }
    }
    if blk.kind == "evidence" {
      for rp in @checker.extract_evidence_receipt_paths(blk) {
        record_receipt_evidence_info(
          base_dir, prefix, rp, check_fresh, seen_receipt_infos, receipt_infos,
        )
      }
    }
    for f in blk.fields {
      if f.key == "file" || f.key == "ir" || f.key == "proofs" || f.key == "itf" {
        if f.raw_args.length() > 0 {
          let p = f.raw_args[0]
          record_file_digest_prefixed(
            base_dir, prefix, p, seen_paths, file_digests,
          )
          if f.key == "ir" {
            load_quint_ir_symbols(resolve_rel_path(base_dir, p), quint_symbols)
          }
        }
      } else if f.key == "mutant" {
        if f.raw_args.length() >= 2 {
          record_file_digest_prefixed(
            base_dir,
            prefix,
            f.raw_args[1],
            seen_paths,
            file_digests,
          )
        }
      } else if f.key == "extract" {
        if f.raw_args.length() >= 2 {
          let p = match f.raw_args[1].split_once(":") {
            Some((b, _)) => b.to_owned()
            None => f.raw_args[1]
          }
          record_file_digest_prefixed(
            base_dir, prefix, p, seen_paths, file_digests,
          )
        }
      } else if f.key == "receipt" {
        if f.raw_args.length() > 0 {
          let rp = f.raw_args[0]
          record_file_digest_prefixed(
            base_dir, prefix, rp, seen_paths, file_digests,
          )
          record_receipt_trees(
            base_dir, prefix, rp, seen_receipts, receipt_trees,
          )
          record_receipt_evidence_info(
            base_dir, prefix, rp, check_fresh, seen_receipt_infos, receipt_infos,
          )
        }
      } else if f.key == "x-consumer.receipt" ||
        f.key == "x-consumer.base-receipt" {
        if f.raw_args.length() > 0 {
          let rp = f.raw_args[0]
          record_file_digest_prefixed(
            base_dir, prefix, rp, seen_paths, file_digests,
          )
          record_receipt_evidence_info(
            base_dir, prefix, rp, check_fresh, seen_receipt_infos, receipt_infos,
          )
        }
      } else if f.key == "code_pin" || f.key == "x-code-pin.file" {
        if f.raw_args.length() > 0 {
          let cp = f.raw_args[0]
          record_file_digest_prefixed(
            base_dir, prefix, cp, seen_paths, file_digests,
          )
          record_code_pin_file(
            base_dir, prefix, cp, seen_code_pins, code_pin_files,
          )
        }
      } else if f.key == "proof" {
        if f.raw_args.length() >= 6 &&
          @checker.is_impl_proof_lane(f.raw_args[0]) &&
          f.raw_args[2] == "artifact" &&
          f.raw_args[4] == "sha256" {
          record_file_digest_prefixed(
            base_dir,
            prefix,
            f.raw_args[3],
            seen_paths,
            file_digests,
          )
          record_receipt_evidence_info(
            base_dir,
            prefix,
            f.raw_args[3],
            check_fresh,
            seen_receipt_infos,
            receipt_infos,
          )
        }
      } else if f.key == "BY" {
        // BY CHECKER <t> SOUND <t> ON "<path>" SHA256 "<hex>"
        if f.raw_args.length() >= 8 && f.raw_args[0] == "CHECKER" {
          record_file_digest_prefixed(
            base_dir,
            prefix,
            f.raw_args[5],
            seen_paths,
            file_digests,
          )
        }
      }
    }
  }
}

///|
/// Inspect parsed `MarsDocument` and build complete `CheckContext` + `mod_dirs`.
fn build_check_context_full(
  mars_file : String,
  doc : @syntax.MarsDocument,
  check_fresh : Bool,
  gates_dir_opt : String?,
) -> (@checker.CheckContext, Map[String, String]) {
  let mod_dirs : Map[String, String] = Map([])
  let imported_modules : Array[@checker.ImportedModule] = []
  let file_digests : Array[@checker.ExternalFileDigest] = []
  let seen_paths : Map[String, Bool] = Map([])
  let drwatt_entries : Array[@checker.DrWattEntry] = []
  let quint_symbols : Array[(String, String)] = []
  let receipt_trees : Array[@checker.ReceiptTreeInfo] = []
  let seen_receipts : Map[String, Bool] = Map([])
  let markdown_files : Array[@checker.MarkdownSourceFile] = []
  let seen_markdown : Map[String, Bool] = Map([])
  let code_pin_files : Array[@checker.CodePinFile] = []
  let seen_code_pins : Map[String, Bool] = Map([])
  let receipt_infos : Array[@checker.ReceiptEvidenceInfo] = []
  let seen_receipt_infos : Map[String, Bool] = Map([])
  let lean_import_files : Array[@checker.CodePinFile] = []
  let seen_lean_imports : Map[String, Bool] = Map([])
  let gates : Array[@checker.GateRecord] = []
  let extra_diagnostics : Array[@syntax.Diagnostic] = []

  let root_real = host_realpath(mars_file)
  collect_module_artifacts(
    mars_file,
    doc,
    "",
    [root_real],
    mod_dirs,
    imported_modules,
    file_digests,
    seen_paths,
    drwatt_entries,
    quint_symbols,
    receipt_trees,
    seen_receipts,
    markdown_files,
    seen_markdown,
    code_pin_files,
    seen_code_pins,
    receipt_infos,
    seen_receipt_infos,
    lean_import_files,
    seen_lean_imports,
    check_fresh,
    extra_diagnostics,
  )

  let gates_dir = match gates_dir_opt {
    Some(d) => d
    None => resolve_rel_path(path_dirname(mars_file), "gates")
  }
  load_gate_sidecars(gates_dir, gates, extra_diagnostics)

  let ctx : @checker.CheckContext = {
    file_digests,
    drwatt_entries,
    quint_symbols,
    check_fresh,
    imported_modules,
    receipt_trees,
    markdown_files,
    code_pin_files,
    audited_rows: [],
    failed_rows: [],
    gates,
    extra_diagnostics,
    receipt_infos,
    lean_import_files,
    strict_lattice: false,
    strict_trust_catalog: false,
    consumer_uses_any_receipts: [],
    loaded_packs: [],
  }
  (ctx, mod_dirs)
}

///|
/// Run live Quint compiler verification on every Quint block in the resolved graph (M5).
/// When `check_mutants` is true (`--fresh`), also runs fast `quint typecheck` on every
/// declared mutant `.qnt` file so broken mutant specs fail immediately without waiting
/// for `--exercise`.
fn verify_all_quint_blocks(
  mars_file : String,
  mod_dirs : Map[String, String],
  res : @checker.CheckResult,
  check_mutants : Bool,
) -> Array[@syntax.Diagnostic] {
  let errs : Array[@syntax.Diagnostic] = []
  for rb in res.resolved_blocks {
    if rb.block.kind != "quint" {
      continue
    }
    let mdir = mod_dirs.get(rb.prefix).unwrap_or(path_dirname(mars_file))
    match verify_quint_live(mdir, rb.block, None) {
      Ok(_) => ()
      Err(msg) =>
        errs.push(
          make_cli_error(
            rb.block.span.file,
            rb.block.span.line,
            rb.block.span.col,
            "quint",
            msg,
            rb.qualified_id,
            "Recompile the Quint model with the pinned version and update the IR pin if intended.",
          ),
        )
    }
    if check_mutants {
      for m_err in verify_quint_mutants_typecheck(mdir, rb.block) {
        errs.push(
          make_cli_error(
            rb.block.span.file,
            rb.block.span.line,
            rb.block.span.col,
            "quint",
            m_err,
            rb.qualified_id,
            "Fix the Quint syntax/type error in the declared mutant spec and refresh its SHA-256 pin.",
          ),
        )
      }
    }
  }
  errs
}

///|
/// Write RFC 8259 escaped JSON string to `buf`.
fn write_json_str(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('"')
  for ch in s {
    let cp = ch.to_int()
    match cp {
      0x22 => buf.write_string("\\\"")
      0x5c => buf.write_string("\\\\")
      0x08 => buf.write_string("\\b")
      0x0c => buf.write_string("\\f")
      0x0a => buf.write_string("\\n")
      0x0d => buf.write_string("\\r")
      0x09 => buf.write_string("\\t")
      _ =>
        if cp < 0x20 {
          buf.write_string("\\u00")
          let hi = (cp >> 4) & 0x0f
          let lo = cp & 0x0f
          buf.write_char(
            if hi < 10 {
              (48 + hi).unsafe_to_char()
            } else {
              (87 + hi).unsafe_to_char()
            },
          )
          buf.write_char(
            if lo < 10 {
              (48 + lo).unsafe_to_char()
            } else {
              (87 + lo).unsafe_to_char()
            },
          )
        } else {
          buf.write_char(ch)
        }
    }
  }
  buf.write_char('"')
}

///|
/// Write a backtick-quoted MARS term literal escaping `\` and `` ` `` (M9).
fn write_mars_term(buf : StringBuilder, s : String) -> Unit {
  buf.write_char('`')
  for ch in s {
    if ch == '\\' {
      buf.write_string("\\\\")
    } else if ch == '`' {
      buf.write_string("\\`")
    } else {
      buf.write_char(ch)
    }
  }
  buf.write_char('`')
}

///|
/// Write JSON array of strings to `buf`.
fn write_json_str_array(buf : StringBuilder, xs : Array[String]) -> Unit {
  buf.write_char('[')
  for i = 0; i < xs.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    write_json_str(buf, xs[i])
  }
  buf.write_char(']')
}

///|
/// Format diagnostics in human-readable compiler format (`file:line:col: severity[code]: msg`).
fn format_diagnostics_human(diags : Array[@syntax.Diagnostic]) -> String {
  let sb = StringBuilder()
  let mut first = true
  for d in diags {
    if !first {
      sb.write_char('\n')
    }
    first = false
    let blk = if d.block_id.length() > 0 { " (" + d.block_id + ")" } else { "" }
    sb.write_string(
      d.span.file +
      ":" +
      d.span.line.to_string() +
      ":" +
      d.span.col.to_string() +
      ": " +
      d.severity +
      "[" +
      d.code +
      "]" +
      blk +
      ": " +
      d.message,
    )
    if d.hint.length() > 0 {
      sb.write_string("\n  hint: " + d.hint)
    }
  }
  sb.to_string()
}

///|
/// Write output to `-o <path>` or return it directly.
fn emit_output_res(content : String, out_path : String?) -> (Int32, String) {
  match out_path {
    Some(p) => {
      @fs.write_string_to_file(p, content + "\n") catch {
        _ => return (2, "error: cannot write output file '" + p + "'")
      }
      (0, "")
    }
    None => (0, content)
  }
}

///|
/// Render a `MarsDocument` back to valid canonical MARS 1.0 text (M9).
/// Preserves JSON strings, backtick terms, directive `from` keywords, and omits internal tags.
fn render_mars_document(doc : @syntax.MarsDocument) -> String {
  let buf = StringBuilder()
  let lang_ver = if doc.lang_version.length() > 0 {
    doc.lang_version
  } else {
    "1.0"
  }
  buf.write_string("mars ")
  buf.write_string(lang_ver)
  buf.write_string("\nmodule ")
  buf.write_string(doc.name)
  buf.write_string(" version ")
  buf.write_string(if doc.version.length() > 0 { doc.version } else { "1.0.0" })
  buf.write_char('\n')
  for dir in doc.directives {
    if dir.kind == "source-drwatt" ||
      dir.kind == "source drwatt" ||
      dir.kind == "drwatt" {
      buf.write_string("source drwatt ")
      write_json_str(buf, dir.target_path)
      if dir.identities_path.length() > 0 {
        buf.write_string(" identities ")
        write_json_str(buf, dir.identities_path)
        if dir.identities_sha256.length() > 0 {
          buf.write_string(" sha256 ")
          write_json_str(buf, dir.identities_sha256)
        }
      }
      buf.write_char('\n')
    } else if dir.kind == "source-markdown" ||
      dir.kind == "source markdown" ||
      dir.kind == "markdown" {
      buf.write_string("source markdown ")
      write_json_str(buf, dir.target_path)
      if dir.selectors.length() > 0 {
        buf.write_string(" ids ")
        for i = 0; i < dir.selectors.length(); i = i + 1 {
          if i > 0 {
            buf.write_string(", ")
          }
          buf.write_string(dir.selectors[i])
        }
      }
      buf.write_char('\n')
    } else if dir.kind == "lean-import" {
      buf.write_string("lean-import ")
      buf.write_string(dir.alias_name)
      buf.write_string(" from ")
      write_json_str(buf, dir.target_path)
      if dir.sha256.length() > 0 {
        buf.write_string(" sha256 ")
        write_json_str(buf, dir.sha256)
      }
      buf.write_char('\n')
    } else if dir.kind == "import" {
      buf.write_string("import ")
      buf.write_string(dir.alias_name)
      buf.write_string(" from ")
      write_json_str(buf, dir.target_path)
      if dir.sha256.length() > 0 {
        buf.write_string(" sha256 ")
        write_json_str(buf, dir.sha256)
      }
      buf.write_char('\n')
    } else if dir.kind == "ruling" {
      buf.write_string("ruling ")
      buf.write_string(dir.alias_name)
      buf.write_string(" from ")
      write_json_str(buf, dir.target_path)
      if dir.sha256.length() > 0 {
        buf.write_string(" sha256 ")
        write_json_str(buf, dir.sha256)
      }
      buf.write_char('\n')
    }
  }
  for blk in doc.blocks {
    buf.write_char('\n')
    buf.write_string(blk.kind)
    buf.write_char(' ')
    buf.write_string(blk.id)
    if blk.title.length() > 0 {
      buf.write_char(' ')
      write_json_str(buf, blk.title)
    }
    buf.write_string(":\n")
    for f in blk.fields {
      buf.write_string("  ")
      buf.write_string(f.key)
      let ntoks = f.raw_tokens.length()
      if ntoks > 0 && f.token_kinds.length() == ntoks {
        let mut ti = 0
        while ti < ntoks {
          let tok = f.raw_tokens[ti]
          let kind = f.token_kinds[ti]
          if kind == "punct" &&
            tok == ":" &&
            ti + 1 < ntoks &&
            f.token_kinds[ti + 1] == "punct" &&
            f.raw_tokens[ti + 1] == "=" {
            buf.write_string(" :=")
            ti = ti + 2
            continue
          }
          if kind == "punct" && tok == "," {
            buf.write_char(',')
          } else {
            buf.write_char(' ')
            if kind == "string" {
              write_json_str(buf, tok)
            } else if kind == "term" {
              write_mars_term(buf, tok)
            } else {
              buf.write_string(tok)
            }
          }
          ti = ti + 1
        }
      } else {
        for a in @syntax.field_canonical_tokens(f) {
          buf.write_char(' ')
          buf.write_string(a)
        }
      }
      buf.write_char('\n')
    }
    buf.write_string("end\n")
  }
  buf.to_string()
}

///|
fn has_error_diag(diags : Array[@syntax.Diagnostic]) -> Bool {
  for d in diags {
    if d.severity == "error" {
      return true
    }
  }
  false
}

///|
priv struct ParsedCli {
  pos : Array[String]
  fresh : Bool
  json_mode : Bool
  audit : Bool
  exercise : Bool
  moonprove : Bool
  strict_lattice : Bool
  strict_trust_catalog : Bool
  legacy_trust_catalog : Bool
  strict_mutants : Bool
  complete : Bool
  frozen : String?
  proof_modules : Array[String]
  to_version : String
  gates : String?
  output : String?
  adapters : Array[String]
  trace_dirs : Map[String, String]
  pack_paths : Array[String]
}

///|
/// Strict CLI argument parser that rejects unsupported switches with exit 2 (M1).
fn parse_cli_args_res(
  cmd : String,
  args : Array[String],
  allow_audit : Bool,
  allow_exercise : Bool,
  allow_output : Bool,
  allow_gates : Bool,
) -> Result[ParsedCli, String] {
  let pos : Array[String] = []
  let mut fresh = false
  let mut json_mode = false
  let mut audit = false
  let mut exercise = false
  let mut moonprove = false
  let mut strict_lattice = false
  let mut strict_trust_catalog = false
  let mut legacy_trust_catalog = false
  let mut strict_mutants = false
  let mut complete = false
  let mut frozen : String? = None
  let proof_modules : Array[String] = []
  let mut to_version = ""
  let mut gates : String? = None
  let mut output : String? = None
  let adapters : Array[String] = []
  let trace_dirs : Map[String, String] = Map([])
  let pack_paths : Array[String] = []
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--fresh" {
      fresh = true
      i = i + 1
    } else if a == "--strict-lattice" {
      strict_lattice = true
      i = i + 1
    } else if a == "--strict-trust-catalog" {
      strict_trust_catalog = true
      i = i + 1
    } else if a == "--legacy-trust-catalog" {
      legacy_trust_catalog = true
      i = i + 1
    } else if a == "--strict-mutants" && allow_exercise {
      strict_mutants = true
      i = i + 1
    } else if a == "--json" {
      json_mode = true
      i = i + 1
    } else if a == "--format" {
      if i + 1 >= args.length() {
        return Err("error: --format requires 'json' or 'text'")
      }
      let fmt = args[i + 1]
      if fmt == "json" {
        json_mode = true
      } else if fmt == "text" {
        json_mode = false
      } else {
        return Err("error: unsupported --format value '" + fmt + "'")
      }
      i = i + 2
    } else if a == "--audit" && allow_audit {
      audit = true
      i = i + 1
    } else if a == "--exercise" && allow_exercise {
      exercise = true
      i = i + 1
    } else if a == "--moonprove" && allow_exercise {
      moonprove = true
      i = i + 1
    } else if a == "--complete" {
      complete = true
      i = i + 1
    } else if a == "--frozen" {
      if i + 1 >= args.length() {
        return Err("error: --frozen requires a freeze record path")
      }
      frozen = Some(args[i + 1])
      i = i + 2
    } else if a == "--proof-module" {
      if i + 1 >= args.length() {
        return Err("error: --proof-module requires a module name")
      }
      proof_modules.push(args[i + 1])
      i = i + 2
    } else if a == "--to" {
      if i + 1 >= args.length() {
        return Err("error: --to requires a version such as 1.1")
      }
      to_version = args[i + 1]
      i = i + 2
    } else if a == "--trace-dir" && allow_exercise {
      guard i + 1 < args.length() &&
        args[i + 1].split_once("=") is Some((row, path)) &&
        !row.is_empty() &&
        !path.is_empty() &&
        !trace_dirs.contains(row.to_owned()) else {
        return Err("error: --trace-dir requires a unique ROW=DIR")
      }
      trace_dirs[row.to_owned()] = path.to_owned()
      i += 2
    } else if a == "--adapter" && allow_exercise {
      if i + 1 >= args.length() {
        return Err("error: --adapter requires NAME=PATH")
      }
      adapters.push(args[i + 1])
      i = i + 2
    } else if a == "--gates" && allow_gates {
      if i + 1 >= args.length() {
        return Err("error: --gates requires a directory path")
      }
      gates = Some(args[i + 1])
      i = i + 2
    } else if a == "--pack" {
      if i + 1 >= args.length() {
        return Err("error: --pack requires a silverfire-domain-pack/1 JSON file path")
      }
      pack_paths.push(args[i + 1])
      i = i + 2
    } else if (a == "-o" || a == "--output") && allow_output {
      if i + 1 >= args.length() {
        return Err("error: " + a + " requires a file path")
      }
      output = Some(args[i + 1])
      i = i + 2
    } else if a.has_prefix("-") {
      return Err(
        "error: unsupported option '" + a + "' for subcommand '" + cmd + "'",
      )
    } else {
      pos.push(a)
      i = i + 1
    }
  }
  if !trace_dirs.is_empty() && !exercise {
    return Err("error: --trace-dir requires --exercise")
  }
  if strict_trust_catalog && legacy_trust_catalog {
    return Err(
      "error: --strict-trust-catalog and --legacy-trust-catalog cannot be combined",
    )
  }
  Ok({
    pos,
    fresh,
    json_mode,
    audit,
    exercise,
    moonprove,
    strict_lattice,
    strict_trust_catalog,
    legacy_trust_catalog,
    strict_mutants,
    complete,
    frozen,
    proof_modules,
    to_version,
    gates,
    output,
    adapters,
    trace_dirs,
    pack_paths,
  })
}

///|
/// Shared verification pipeline: parse -> check -> optional live Quint -> optional moon prove -> optional Lean/Veil audit.
/// Per `docs/MARS.md`, `check [--fresh]` runs the native `libs/mars` compiler (+ `moon prove`
/// when `x-moonprove` rows exist) without requiring Lean 4.36.0 or Quint; live Quint checks
/// run under `--exercise` or `audit`/`--audit`, and Lean/Veil elaboration + audit runs strictly
/// under `audit` / `--audit` (fail-closed).
fn load_domain_packs_from_paths(
  pack_paths : Array[String],
) -> Result[Array[@checker.DomainPackRecord], String] {
  let out : Array[@checker.DomainPackRecord] = []
  let mut reg = @checker.DomainPackRegistry::empty()
  for p in pack_paths {
    let raw = @fs.read_file_to_string(p) catch {
      _ => return Err("error: cannot read domain pack file: " + p)
    }
    let pack = match @checker.parse_and_validate_domain_pack_json(raw) {
      Ok(pk) => pk
      Err(e) => return Err("error: invalid domain pack '" + p + "': " + e)
    }
    match reg.load_pack(pack) {
      Ok(next_reg) => {
        reg = next_reg
        out.push(pack)
      }
      Err(e) => return Err("error: failed loading domain pack '" + p + "': " + e)
    }
  }
  Ok(out)
}

///|
fn execute_checked_pipeline_res(
  file : String,
  fresh : Bool,
  run_quint : Bool,
  full_audit : Bool,
  ordinary_audit : Bool,
  gates : String?,
  allow_stale_continue : Bool,
  strict_lattice~ : Bool = false,
  strict_trust_catalog~ : Bool = false,
  legacy_trust_catalog~ : Bool = false,
  campaigns~ : Map[String, Json] = Map([]),
  pack_paths~ : Array[String] = [],
) -> Result[
  (@checker.CheckResult, Map[String, String], Array[@syntax.Diagnostic], String),
  String,
] {
  let loaded_packs = match load_domain_packs_from_paths(pack_paths) {
    Ok(pks) => pks
    Err(e) => return Err(e)
  }
  let doc = match parse_mars_file_res(file) {
    Ok(d) => d
    Err(e) => return Err(e)
  }
  let is_sf_ledger = @checker.is_silverfire_obligation_ledger(
    doc,
    file_path=file,
  )
  if legacy_trust_catalog && is_sf_ledger {
    return Err(
      "error[MARS-E091]: --legacy-trust-catalog is forbidden on Silverfire obligation ledger '" +
      file +
      "'",
    )
  }
  let effective_strict_trust_catalog = @checker.trust_catalog_enforcement_required(
    is_sf_ledger, strict_trust_catalog, legacy_trust_catalog,
  )
  let (base_ctx, mod_dirs) = build_check_context_full(file, doc, fresh, gates)
  let ctx : @checker.CheckContext = {
    ..base_ctx,
    strict_lattice,
    strict_trust_catalog: effective_strict_trust_catalog,
    loaded_packs,
  }
  let mut res = @checker.check_document(doc, ctx)

  let all_diags = res.diagnostics.copy()
  // Separate stale-source diagnostics from hard structural errors when allow_stale_continue is set
  let mut hard_err = false
  for d in res.diagnostics {
    if d.severity == "error" && (!allow_stale_continue || d.code != "MARS-E053") {
      hard_err = true
    }
  }
  if hard_err {
    return Ok((res, mod_dirs, all_diags, ""))
  }

  let dialects = Map([("", doc.lang_version)])
  for m in res.imported_modules {
    dialects[m.prefix] = m.doc.lang_version
  }
  for rb in res.resolved_blocks {
    let b = rb.block
    if b.kind != "evidence" {
      continue
    }
    let kind = block_one_scalar(b, "kind")
    let strict_transfer = dialects.get(rb.prefix) == Some("1.1")
    if strict_transfer &&
      kind != "conformance" &&
      !block_field_toks(b, "conforms").is_empty() {
      return Err(
        rb.qualified_id +
        ": conforms requires kind conformance in a 1.1 evidence row",
      )
    }
    let campaign = kind == "x-diffo.campaign"
    if campaign && !strict_transfer {
      hard_err = true
      all_diags.push(
        make_cli_error(
          b.span.file,
          b.span.line,
          b.span.col,
          "verification",
          "Diffo campaign evidence requires mars 1.1 in its declaring module",
          rb.qualified_id,
          "Use a 1.1 module for this campaign.",
        ),
      )
      continue
    }
    let conformance = strict_transfer && kind == "conformance"
    if !campaign && !conformance {
      continue
    }
    if campaign && block_one_scalar(b, "label") != "derived" {
      return Err("Diffo campaign summaries require MARS 1.1 and label derived")
    }
    if conformance && block_field_toks(b, "conforms").length() != 1 {
      return Err(
        "MARS 1.1 conformance requires a conforms model, trace directory and adapter",
      )
    }
    let base = mod_dirs.get(rb.prefix).unwrap_or(path_dirname(file))
    let (artifact, path) = match differential_artifact(base, b) {
      Ok(v) => v
      Err(e) => return Err(rb.qualified_id + ": " + e)
    }
    if campaign {
      match diffo_campaign(artifact) {
        Err(e) => return Err(rb.qualified_id + ": " + e)
        Ok(report) => {
          campaigns[rb.qualified_id] = report
          if report is Object(fields) &&
            !block_field_toks(b, "backs").is_empty() &&
            json_str_field(fields, "status") != "passed" {
            hard_err = true
            all_diags.push(
              make_cli_error(
                b.span.file,
                b.span.line,
                b.span.col,
                "verification",
                "An inconclusive or discrepant campaign cannot back a positive requirement",
                rb.qualified_id,
                "Retain the counterexample as separate evidence and investigate its replay.",
              ),
            )
          }
        }
      }
    } else if check_pair_inventory(artifact, path_dirname(path)) is Err(e) {
      return Err(rb.qualified_id + ": " + e)
    }
  }
  if hard_err {
    return Ok(
      ({ ..res, diagnostics: all_diags, ok: false, }, mod_dirs, all_diags, ""),
    )
  }
  // M5: Verify all Quint blocks live via `quint compile` (version, IR hash, predicates, conjunctions)
  // and fast `quint typecheck` on every declared mutant `.qnt` file under `--exercise` or `audit`/`--audit`.
  if run_quint {
    let q_diags = verify_all_quint_blocks(file, mod_dirs, res, true)
    if !q_diags.is_empty() {
      for d in q_diags {
        all_diags.push(d)
      }
      return Ok(
        ({ ..res, diagnostics: all_diags, ok: false, }, mod_dirs, all_diags, ""),
      )
    }
  }

  // Gap 27: Verify `x-moonprove` rows live via `moon prove` on `--fresh` and `audit`
  if fresh || full_audit {
    let (_, mp_diags) = verify_all_moonprove_blocks(file, mod_dirs, res)
    if !mp_diags.is_empty() {
      for d in mp_diags {
        all_diags.push(d)
      }
      return Ok(
        ({ ..res, diagnostics: all_diags, ok: false, }, mod_dirs, all_diags, ""),
      )
    }
  }

  // M1 / QG5: Execute Lean 4.36.0 elaboration & audit strictly under `audit` / `--audit`
  if !full_audit && !ordinary_audit {
    return Ok((res, mod_dirs, res.diagnostics, ""))
  }
  match
    run_lean_and_veil_audit(file, mod_dirs, res, full_audit, ordinary_audit) {
    Err(msg) => {
      // A Lean audit failure that names a bound row (MARS <row>: ...) is a
      // failed row, not a generic tool error: recheck with failed_rows so
      // the checker emits MARS-E086 and closure `failed` for that row.
      let failed_ids : Array[String] = []
      let mut clean_msg = msg
      if msg.has_prefix("MARS-FAILED-ROWS:") {
        match msg.split_once("\n") {
          Some((head, rest)) => {
            clean_msg = rest.to_owned()
            for id in head[17:].split(",") {
              let t = id.trim().to_owned()
              if t.length() > 0 {
                failed_ids.push(t)
              }
            }
          }
          None => ()
        }
      }
      if !failed_ids.is_empty() {
        let failed_ctx : @checker.CheckContext = {
          ..ctx,
          failed_rows: failed_ids,
        }
        let res2 = @checker.check_document(doc, failed_ctx)
        // Statements get MARS-E086 from the checker; any other failed
        // bound row still needs an error diagnostic naming it, so the
        // audit exits nonzero instead of reporting the row as passed.
        let diags2 = res2.diagnostics.copy()
        for fid in failed_ids {
          let mut covered = false
          for d in diags2 {
            if d.code == "MARS-E086" && d.block_id == fid {
              covered = true
            }
          }
          if !covered {
            diags2.push(
              make_cli_error(
                file, 1, 1, "verification", clean_msg, fid, "Inspect the failing Lean/Veil proof or generated obligation.",
              ),
            )
          }
        }
        Ok(
          (
            { ..res2, diagnostics: diags2, ok: false, },
            mod_dirs,
            diags2,
            clean_msg,
          ),
        )
      } else {
        let d = make_cli_error(
          file, 1, 1, "verification", msg, "", "Inspect the failing Lean/Veil proof or generated obligation.",
        )
        all_diags.push(d)
        Ok(
          ({ ..res, diagnostics: all_diags, ok: false, }, mod_dirs, all_diags, ""),
        )
      }
    }
    Ok((audited_ids, audit_log)) => {
      if full_audit && !audited_ids.is_empty() {
        let audited_ctx : @checker.CheckContext = {
          ..ctx,
          audited_rows: audited_ids,
        }
        res = @checker.check_document(doc, audited_ctx)
      }
      Ok((res, mod_dirs, res.diagnostics, audit_log))
    }
  }
}

///|
fn sha256_hex_str(s : String) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(s)))
}

///|
fn declared_toolchains(res : @checker.CheckResult) -> Array[String] {
  let out : Array[String] = []
  for d in res.doc.directives {
    if d.kind == "toolchain" {
      out.push(d.target_path)
    }
  }
  for im in res.imported_modules {
    for d in im.doc.directives {
      if d.kind == "toolchain" {
        out.push(d.target_path)
      }
    }
  }
  out
}

///|
fn audit_buckets(
  res : @checker.CheckResult,
) -> (Array[String], Array[String], Array[String], Bool) {
  let owed : Array[String] = []
  let failed : Array[String] = []
  for r in res.rows {
    if r.closure == "failed" {
      failed.push(r.id)
    } else if r.closure == "owed" ||
      r.closure == "open" ||
      r.closure == "blocked" ||
      r.closure == "stale-source" ||
      r.closure == "not-audited" {
      if r.kind == "requirement" || r.kind == "statement" {
        owed.push(r.id)
      }
    }
  }
  // Sanity roles that are owed (no binding) keep their row owed at role level.
  for rb in res.resolved_blocks {
    for f in rb.block.fields {
      if f.key == "sanity" && f.raw_args.length() >= 2 {
        let role = rb.qualified_id + "/sanity/" + f.raw_args[0]
        if f.raw_args.length() < 4 &&
          !owed.contains(rb.qualified_id) &&
          !failed.contains(rb.qualified_id) {
          owed.push(role)
        }
      }
    }
  }
  let release_ready = res.ok &&
    @checker.release_blocker_count(res) == 0 &&
    res.stale_sources.is_empty()
  (res.audited_rows, owed, failed, release_ready)
}

///|
fn build_freeze_record(
  res : @checker.CheckResult,
  proof_modules : Array[String],
) -> String {
  let rows : Array[String] = []
  for rb in res.resolved_blocks {
    let k = rb.block.kind
    if k == "requirement" ||
      k == "statement" ||
      k == "assumption" ||
      k == "trust" ||
      k == "policy" ||
      k == "constants" ||
      k == "quint" {
      let h = if rb.block.row_hash != "" {
        rb.block.row_hash
      } else {
        @syntax.canonical_row_hash(rb.block)
      }
      rows.push(rb.qualified_id + "\u{1}" + h)
    }
  }
  rows.sort()
  let dirs : Array[String] = []
  let carriers : Array[String] = []
  for pm in proof_modules {
    carriers.push(pm)
  }
  let all_docs : Array[@syntax.MarsDocument] = [res.doc]
  for im in res.imported_modules {
    all_docs.push(im.doc)
  }
  for mdoc in all_docs {
    for d in mdoc.directives {
      if d.kind == "lean-import" ||
        d.kind == "source-drwatt" ||
        d.kind == "source-markdown" ||
        d.kind == "ruling" {
        dirs.push(
          d.kind +
          "\u{1}" +
          d.alias_name +
          "\u{1}" +
          d.target_path +
          "\u{1}" +
          d.sha256,
        )
      } else if d.kind == "import" {
        dirs.push("import\u{1}" + d.alias_name + "\u{1}" + d.target_path)
      } else if d.kind == "toolchain" {
        dirs.push("toolchain\u{1}lean\u{1}" + d.target_path)
      }
    }
    for blk in mdoc.blocks {
      if blk.kind == "quint" {
        for f in blk.fields {
          if f.key == "proofs" && !f.raw_args.is_empty() {
            carriers.push(blk.id + ":" + f.raw_args[0])
          }
        }
      }
    }
  }
  dirs.sort()
  carriers.sort()
  let (lean_src, _, _) = @emit.emit_lean_bundle(res, false)
  let expected = sha256_hex_str(lean_src)
  let tc = declared_toolchains(res)
  let tc_json = if tc.is_empty() { "null" } else { "\"" + tc[0] + "\"" }
  let sb = StringBuilder()
  sb.write_string("{\"schema\":\"mars-freeze/1\",\"language_version\":")
  write_json_str(sb, res.doc.lang_version)
  sb.write_string(",\"module\":")
  write_json_str(sb, res.doc.name)
  sb.write_string(",\"module_version\":")
  write_json_str(sb, res.doc.version)
  sb.write_string(",\"declared_toolchain\":")
  sb.write_string(tc_json)
  sb.write_string(",\"frozen_rows\":[")
  for i = 0; i < rows.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string("{\"id\":")
    write_json_str(
      sb,
      match rows[i].split_once("\u{1}") {
        Some((a, _)) => a.to_owned()
        None => rows[i]
      },
    )
    sb.write_string(",\"hash\":")
    write_json_str(
      sb,
      match rows[i].split_once("\u{1}") {
        Some((_, b)) => b.to_owned()
        None => ""
      },
    )
    sb.write_char('}')
  }
  sb.write_string("],\"frozen_directives\":[")
  for i = 0; i < dirs.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    write_json_str(sb, dirs[i])
  }
  sb.write_string("],\"proof_carriers\":")
  write_json_str_array(sb, carriers)
  sb.write_string(",\"expected_sha256\":")
  write_json_str(sb, expected)
  let body = sb.to_string()
  body + ",\"obligation_sha256\":\"" + sha256_hex_str(body) + "\"}"
}

///|
fn exec_freeze(args : Array[String]) -> (Int32, String) {
  let cli = match parse_cli_args_res("freeze", args, false, false, true, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 || cli.output is None {
    return (
      2, "Usage: mars1 freeze <file> [--proof-module NAME]... -o <out.freeze.json>",
    )
  }
  let file = cli.pos[0]
  let out_path = cli.output.unwrap()
  let (res, _, diags, _) = match
    execute_checked_pipeline_res(
      file,
      true,
      true,
      false,
      false,
      cli.gates,
      false,
      strict_trust_catalog=cli.strict_trust_catalog,
      legacy_trust_catalog=cli.legacy_trust_catalog,
    ) {
    Ok(x) => x
    Err(e) => return (2, e)
  }
  if !res.ok || has_error_diag(diags) {
    return (
      1,
      "freeze refused: check --fresh has errors\n" +
      format_diagnostics_human(diags),
    )
  }
  // When the graph carries proof bindings, the freeze also requires a clean
  // full audit. Owed-only graphs freeze on the fresh check: every unbound
  // row is then a typed OWED item in the record.
  let mut has_binding = false
  for rb in res.resolved_blocks {
    for f in rb.block.fields {
      if f.key == "proof" {
        has_binding = true
      }
    }
  }
  if has_binding {
    let (ares, _, adiags, _) = match
      execute_checked_pipeline_res(
        file,
        true,
        true,
        true,
        true,
        cli.gates,
        false,
        strict_trust_catalog=cli.strict_trust_catalog,
        legacy_trust_catalog=cli.legacy_trust_catalog,
      ) {
      Ok(x) => x
      Err(e) => return (2, e)
    }
    if !ares.ok || has_error_diag(adiags) {
      return (
        1,
        "freeze refused: audit has errors\n" + format_diagnostics_human(adiags),
      )
    }
  }
  let record = build_freeze_record(res, cli.proof_modules)
  @fs.write_string_to_file(out_path, record + "\n") catch {
    _ => return (2, "cannot write freeze record to " + out_path)
  }
  (0, "freeze written " + out_path + " module=" + res.doc.name)
}

///|
fn check_frozen(
  _file : String,
  frozen_path : String,
  res : @checker.CheckResult,
) -> (Bool, String) {
  let text = @fs.read_file_to_string(frozen_path) catch {
    _ => return (false, "cannot read freeze record " + frozen_path)
  }
  let stored = @json.parse(text) catch {
    _ => return (false, "freeze record is not valid JSON")
  }
  let stored_rows : Map[String, String] = Map([])
  let mut stored_obligation = ""
  if stored is Object(fields) {
    match fields.get("obligation_sha256") {
      Some(String(s)) => stored_obligation = s
      _ => ()
    }
    match fields.get("frozen_rows") {
      Some(Array(items)) =>
        for it in items {
          if it is Object(rf) {
            let id = match rf.get("id") {
              Some(String(s)) => s
              _ => ""
            }
            let h = match rf.get("hash") {
              Some(String(s)) => s
              _ => ""
            }
            if id != "" {
              stored_rows[id] = h
            }
          }
        }
      _ => ()
    }
  }
  if stored_obligation == "" {
    return (false, "freeze record has no obligation_sha256")
  }
  let current = build_freeze_record(res, [])
  // Compare row by row so the error names changed, added, or removed rows.
  let cur_rows : Map[String, String] = Map([])
  for rb in res.resolved_blocks {
    let k = rb.block.kind
    if k == "requirement" ||
      k == "statement" ||
      k == "assumption" ||
      k == "trust" ||
      k == "policy" ||
      k == "constants" ||
      k == "quint" {
      let h = if rb.block.row_hash != "" {
        rb.block.row_hash
      } else {
        @syntax.canonical_row_hash(rb.block)
      }
      cur_rows[rb.qualified_id] = h
    }
  }
  let changed : Array[String] = []
  for (id, h) in cur_rows {
    match stored_rows.get(id) {
      Some(sh) => if sh != h { changed.push("changed row " + id) }
      None => changed.push("added row " + id)
    }
  }
  for (id, _) in stored_rows {
    if !cur_rows.contains(id) {
      changed.push("removed row " + id)
    }
  }
  if !changed.is_empty() {
    return (false, "frozen obligation mismatch: " + join_sep(changed, "; "))
  }
  // Full-record comparison (directives, carriers, expected bytes) via digest.
  // Proof carriers named at freeze time are inputs; recompute without them
  // only for the row comparison above and compare obligation digest when the
  // stored record was built with no carriers.
  let cur_obligation = @json.parse(current) catch { _ => Json::array([]) }
  let mut cur_digest = ""
  if cur_obligation is Object(cf) {
    match cf.get("obligation_sha256") {
      Some(String(s)) => cur_digest = s
      _ => ()
    }
  }
  if cur_digest != "" && cur_digest != stored_obligation {
    return (
      false, "frozen obligation mismatch: record digest differs (directive, carrier, or expected Lean bytes changed)",
    )
  }
  (true, "")
}

///|
fn exec_migrate(args : Array[String]) -> (Int32, String) {
  let cli = match
    parse_cli_args_res("migrate", args, false, false, false, false) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.to_version != "1.1" || cli.pos.is_empty() {
    return (2, "Usage: mars1 migrate --to 1.1 <file>...")
  }
  let lines_out : Array[String] = []
  let mut exit_code = 0
  for file in cli.pos {
    let mut read_failed = false
    let text = @fs.read_file_to_string(file) catch {
      _ => {
        read_failed = true
        ""
      }
    }
    if read_failed {
      lines_out.push(file + ": cannot read")
      exit_code = 1
      continue
    }
    let mut in_statement = false
    let mut pending : String? = None
    let mut stmt_buf : Array[String] = []
    let mut stmt_has_proof = false
    let out_lines : Array[String] = []
    let mut n_status = 0
    let mut n_mp = 0
    let mut bad = ""
    for raw_view in text.split("\n") {
      let raw = raw_view.to_owned()
      let trimmed = raw.trim().to_owned()
      if trimmed.has_prefix("statement ") {
        in_statement = true
        pending = None
        stmt_has_proof = false
        stmt_buf = [raw]
        continue
      }
      if in_statement && trimmed == "end" {
        match pending {
          Some(dir) =>
            if !stmt_has_proof {
              bad = "statement with written proved/refuted has no proof binding; cannot migrate mechanically"
            } else {
              // Rewrite the buffered statement block.
              for bl in stmt_buf {
                let bt = bl.trim().to_owned()
                if bt == "status proved" || bt == "status refuted" {
                  out_lines.push("  status open")
                  n_status = n_status + 1
                } else if bt.has_prefix("proof lean ") {
                  out_lines.push(
                    "  proof " + dir + " lean " + bt[11:].to_owned(),
                  )
                } else {
                  out_lines.push(bl)
                }
              }
            }
          None =>
            for bl in stmt_buf {
              out_lines.push(bl)
            }
        }
        out_lines.push(raw)
        in_statement = false
        pending = None
        continue
      }
      if in_statement {
        stmt_buf.push(raw)
        let bt = trimmed
        if bt == "status proved" {
          pending = Some("PROVE")
        } else if bt == "status refuted" {
          pending = Some("REFUTE")
        } else if bt.has_prefix("proof lean ") ||
          bt.has_prefix("proof PROVE lean ") ||
          bt.has_prefix("proof REFUTE lean ") {
          stmt_has_proof = true
        }
        continue
      }
      if trimmed.has_prefix("x-moonprove.status ") {
        n_mp = n_mp + 1
        continue
      }
      if raw == "mars 1.0" {
        out_lines.push("mars 1.1")
        continue
      }
      out_lines.push(raw)
    }
    if bad != "" {
      lines_out.push(file + ": " + bad)
      exit_code = 1
      continue
    }
    let joined = join_sep(out_lines, "\n")
    let mut write_failed = false
    @fs.write_string_to_file(file, joined) catch {
      _ => write_failed = true
    }
    if write_failed {
      lines_out.push(file + ": cannot write")
      exit_code = 1
    } else {
      lines_out.push(
        file +
        ": statements=" +
        n_status.to_string() +
        " moonprove_status_removed=" +
        n_mp.to_string(),
      )
    }
  }
  (exit_code, join_sep(lines_out, "\n"))
}

///|
fn exec_check(args : Array[String]) -> (Int32, String) {
  let cli = match parse_cli_args_res("check", args, false, true, false, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 {
    return (
      2, "Usage: mars1 check <file> [--fresh] [--exercise] [--moonprove] [--adapter NAME=PATH] [--trace-dir ROW=DIR] [--gates DIR] [--format json]",
    )
  }
  let file = cli.pos[0]
  let campaigns : Map[String, Json] = Map([])
  let (res, mod_dirs, diags, _) = match
    execute_checked_pipeline_res(
      file,
      cli.fresh,
      cli.exercise,
      false,
      false,
      cli.gates,
      false,
      strict_lattice=cli.strict_lattice,
      strict_trust_catalog=cli.strict_trust_catalog,
      legacy_trust_catalog=cli.legacy_trust_catalog,
      campaigns~,
      pack_paths=cli.pack_paths,
    ) {
    Ok(x) => x
    Err(e) => return (2, e)
  }
  let mut final_diags = diags
  let mut ok = res.ok && !has_error_diag(final_diags)
  if ok {
    match cli.frozen {
      Some(fp) => {
        let (fok, fmsg) = check_frozen(file, fp, res)
        if !fok {
          return (1, "error[MARS-E084]: " + fmsg)
        }
      }
      None => ()
    }
  }
  if ok && cli.fresh {
    // Declared toolchain vs the lean-toolchain file of a Lake root, when found.
    let tcs = declared_toolchains(res)
    if !tcs.is_empty() {
      let base = path_dirname(file)
      let tc_file = base + "/lean-toolchain"
      let is_f = @fs.is_file(tc_file) catch { _ => false }
      if is_f {
        let content = @fs.read_file_to_string(tc_file) catch { _ => "" }
        if content.trim().to_owned() != tcs[0] {
          return (
            1,
            "error[MARS-E071]: lean-toolchain file '" +
            content.trim().to_owned() +
            "' does not equal declared toolchain '" +
            tcs[0] +
            "'",
          )
        }
      }
    }
  }
  if ok && cli.moonprove && !cli.fresh {
    let (_, mp_diags) = verify_all_moonprove_blocks(file, mod_dirs, res)
    if !mp_diags.is_empty() {
      let merged = final_diags.copy()
      for d in mp_diags {
        merged.push(d)
      }
      final_diags = merged
      ok = false
    }
  }
  if !ok {
    let out = if cli.json_mode || cli.exercise {
      @emit.emit_diagnostics_json(final_diags, campaigns~)
    } else {
      format_diagnostics_human(final_diags)
    }
    return (1, out)
  }
  let campaign_fields = if campaigns.is_empty() {
    ""
  } else {
    ",\"diffo\":" + Json::object(campaigns).stringify()
  }
  if cli.exercise {
    match
      run_unified_quint_exercise_checked(
        mod_dirs,
        res,
        cli.adapters,
        trace_dirs=cli.trace_dirs,
        strict_mutants=cli.strict_mutants,
      ) {
      Ok(ex_frag) =>
        (
          0,
          "{\"ok\":true,\"diagnostics\":[]," + ex_frag + campaign_fields + "}",
        )
      Err(msg) => {
        let d = [
          make_cli_error(
            file, 1, 1, "verification", msg, "", "Ensure Quint/Veil and all mutant/ITF artifacts are available and match expectations.",
          ),
        ]
        let out = if cli.json_mode || cli.exercise {
          @emit.emit_diagnostics_json(d)
        } else {
          format_diagnostics_human(d)
        }
        (1, out)
      }
    }
  } else if cli.json_mode {
    (0, @emit.emit_diagnostics_json(diags, campaigns~))
  } else {
    let h = format_diagnostics_human(diags)
    let summary = "OK module=" +
      res.doc.name +
      " rows=" +
      res.rows.length().to_string() +
      " diagnostics=" +
      diags.length().to_string() +
      " stale_sources=" +
      res.stale_sources.length().to_string()
    if h.length() > 0 {
      (0, h + "\n" + summary)
    } else {
      (0, summary)
    }
  }
}

///|
fn exec_audit(args : Array[String]) -> (Int32, String) {
  let cli = match parse_cli_args_res("audit", args, false, false, false, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 {
    return (
      2, "Usage: mars1 audit <file> [--fresh] [--gates DIR] [--format json]",
    )
  }
  let file = cli.pos[0]
  let (res, _mod_dirs, diags, audit_log) = match
    execute_checked_pipeline_res(
      file,
      true,
      true,
      true,
      true,
      cli.gates,
      false,
      strict_trust_catalog=cli.strict_trust_catalog,
      legacy_trust_catalog=cli.legacy_trust_catalog,
      pack_paths=cli.pack_paths,
    ) {
    Ok(x) => x
    Err(e) => return (2, e)
  }
  let ok = res.ok && !has_error_diag(diags)
  if !ok {
    // A binding that failed the audit (MARS-E086) is returned as a failed
    // row in the documented audit result, never as a generic diagnostic
    // and never as owed.
    let mut has_e086 = false
    for d in diags {
      if d.code == "MARS-E086" {
        has_e086 = true
      }
    }
    if has_e086 {
      let (audited_f, owed_f, failed_f, _) = audit_buckets(res)
      let counts_f = "audited=" +
        audited_f.length().to_string() +
        " owed=" +
        owed_f.length().to_string() +
        " failed=" +
        failed_f.length().to_string()
      if cli.json_mode {
        let sb = StringBuilder()
        sb.write_string("{\"ok\":false,\"module\":")
        write_json_str(sb, res.doc.name)
        sb.write_string(",\"audited\":")
        write_json_str_array(sb, audited_f)
        sb.write_string(",\"owed\":")
        write_json_str_array(sb, owed_f)
        sb.write_string(",\"failed\":")
        write_json_str_array(sb, failed_f)
        sb.write_string(",\"release_ready\":false,\"log\":")
        write_json_str(
          sb,
          format_diagnostics_human(diags) + "\n" + audit_log,
        )
        sb.write_char('}')
        return (1, sb.to_string())
      }
      return (1, format_diagnostics_human(diags) + "\n" + counts_f)
    }
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(diags)
    } else {
      format_diagnostics_human(diags)
    }
    return (1, out)
  }
  // Declared toolchain vs the running Lean (pinned leanprover/lean4:v4.36.0).
  let tcs = declared_toolchains(res)
  if !tcs.is_empty() && tcs[0] != "leanprover/lean4:v4.36.0" {
    return (
      1,
      "error[MARS-E071]: declared toolchain '" +
      tcs[0] +
      "' does not match running Lean 'leanprover/lean4:v4.36.0'; result tool-error, no receipt",
    )
  }
  // Optional import closure: loaded transitive imports must be listed.
  let closure_err = import_closure_violation(res, audit_log)
  if closure_err != "" {
    return (1, closure_err)
  }
  let (audited, owed, failed, release_ready) = audit_buckets(res)
  let counts_line = "audited=" +
    audited.length().to_string() +
    " owed=" +
    owed.length().to_string() +
    " failed=" +
    failed.length().to_string()
  if !failed.is_empty() {
    if cli.json_mode {
      let sb = StringBuilder()
      sb.write_string("{\"ok\":false,\"module\":")
      write_json_str(sb, res.doc.name)
      sb.write_string(",\"audited\":")
      write_json_str_array(sb, audited)
      sb.write_string(",\"owed\":")
      write_json_str_array(sb, owed)
      sb.write_string(",\"failed\":")
      write_json_str_array(sb, failed)
      sb.write_string(",\"release_ready\":false,\"log\":")
      write_json_str(sb, audit_log)
      sb.write_char('}')
      return (1, sb.to_string())
    }
    let body = if audit_log.length() > 0 { audit_log + "\n" } else { "" }
    return (1, body + counts_line)
  }
  if cli.complete {
    let mut complete_ok = owed.is_empty() && failed.is_empty() && release_ready
    for r in res.rows {
      if r.kind == "requirement" &&
        (r.status == "open" || r.status == "signature" || r.status == "blocked") {
        complete_ok = false
      }
    }
    if cli.json_mode {
      let sb = StringBuilder()
      sb.write_string("{\"ok\":")
      sb.write_string(if complete_ok { "true" } else { "false" })
      sb.write_string(",\"module\":")
      write_json_str(sb, res.doc.name)
      sb.write_string(",\"audited\":")
      write_json_str_array(sb, audited)
      sb.write_string(",\"owed\":")
      write_json_str_array(sb, owed)
      sb.write_string(",\"failed\":")
      write_json_str_array(sb, failed)
      sb.write_string(",\"release_ready\":")
      sb.write_string(if release_ready { "true" } else { "false" })
      sb.write_string(",\"log\":")
      write_json_str(sb, audit_log)
      sb.write_char('}')
      return (if complete_ok { 0 } else { 1 }, sb.to_string())
    }
    let body = if audit_log.length() > 0 { audit_log + "\n" } else { "" }
    return (if complete_ok { 0 } else { 1 }, body + counts_line)
  }
  if cli.json_mode {
    let sb = StringBuilder()
    sb.write_string("{\"ok\":true,\"module\":")
    write_json_str(sb, res.doc.name)
    sb.write_string(",\"audited\":")
    write_json_str_array(sb, audited)
    sb.write_string(",\"owed\":")
    write_json_str_array(sb, owed)
    sb.write_string(",\"failed\":")
    write_json_str_array(sb, failed)
    sb.write_string(",\"release_ready\":")
    sb.write_string(if release_ready { "true" } else { "false" })
    sb.write_string(",\"log\":")
    write_json_str(sb, audit_log)
    sb.write_char('}')
    (0, sb.to_string())
  } else if audit_log.length() > 0 {
    (0, audit_log + "\n" + counts_line)
  } else {
    (0, "OK " + res.doc.name + "\n" + counts_line)
  }
}

///|
fn import_closure_violation(
  res : @checker.CheckResult,
  audit_log : String,
) -> String {
  // Collect DEPEND ONLY ON lists (intersection across clauses).
  let mut listed : Array[String]? = None
  for rb in res.resolved_blocks {
    if rb.block.kind != "policy" {
      continue
    }
    for f in rb.block.fields {
      if f.key == "THE" &&
        f.raw_args.length() >= 5 &&
        f.raw_args[2] == "DEPEND" &&
        f.raw_args[3] == "ONLY" {
        let names : Array[String] = []
        for i = 5; i < f.raw_args.length(); i = i + 1 {
          if f.raw_args[i] != "form:policy" {
            names.push(f.raw_args[i])
          }
        }
        match listed {
          None => listed = Some(names)
          Some(prev) => {
            let inter : Array[String] = []
            for n in prev {
              if names.contains(n) {
                inter.push(n)
              }
            }
            listed = Some(inter)
          }
        }
      }
    }
  }
  let allowed = match listed {
    None => return ""
    Some(xs) => xs
  }
  // The closure is the set of modules Lean actually loaded, reported by
  // MarsAudit as an IMPORT-CLOSURE line from the loaded environment
  // header. Source text is never scanned for imports here, so a comment
  // that mentions an import does not enter the closure, and a real
  // dependency that Lean loads does, referenced or not.
  let loaded : Array[String] = []
  let mut found_closure = false
  for line_view in audit_log.split("\n") {
    let line = line_view.trim().to_owned()
    if line.has_prefix("IMPORT-CLOSURE ") {
      found_closure = true
      for tok in line[15:].split(" ") {
        let m = tok.trim().to_owned()
        if m.length() > 0 && !loaded.contains(m) {
          loaded.push(m)
        }
      }
    }
  }
  if !found_closure {
    return "error[MARS-E082]: import closure was not computed by the Lean audit (no IMPORT-CLOSURE line); result tool-error, no closure credit"
  }
  for m in loaded {
    // The audit driver and the generated obligation module are not
    // dependencies of the audited declarations; Init.* and Lean.* are
    // the pinned Lean distribution itself.
    if m == "MarsAudit" || m == "MarsGenerated" {
      continue
    }
    if m == "Init" || m.has_prefix("Init.") || m == "Lean" ||
      m.has_prefix("Lean.") || m == "Std" || m.has_prefix("Std.") {
      continue
    }
    if !allowed.contains(m) {
      return "error[MARS-E082]: import closure of the audited declarations loads module '" +
        m +
        "' which is not listed in the DEPEND ONLY ON clause; the row is failed"
    }
  }
  ""
}

///|
fn exec_coverage(args : Array[String]) -> (Int32, String) {
  let cli = match
    parse_cli_args_res("coverage", args, true, false, false, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 {
    return (
      2, "Usage: mars1 coverage <file> [--fresh] [--audit] [--gates DIR] [--json]",
    )
  }
  let file = cli.pos[0]
  let (res, _, diags, _) = match
    execute_checked_pipeline_res(
      file,
      true,
      cli.audit,
      cli.audit,
      cli.audit,
      cli.gates,
      true,
      strict_trust_catalog=cli.strict_trust_catalog,
      legacy_trust_catalog=cli.legacy_trust_catalog,
      pack_paths=cli.pack_paths,
    ) {
    Ok(x) => x
    Err(e) => return (2, e)
  }
  // M7: Total sources counts BOTH DrWatt AND resolved Markdown sources across root + imports!
  let total_sources = res.resolved_sources.length()
  let covered_count = if total_sources >= res.uncovered_sources.length() {
    total_sources - res.uncovered_sources.length()
  } else {
    0
  }
  let cov_ok = res.uncovered_sources.length() == 0 &&
    res.stale_sources.length() == 0 &&
    !has_error_diag(diags)
  let out = if cli.json_mode {
    // If there is a hard (non-stale-source) error, emit diagnostic JSON cleanly.
    let mut hard_err = false
    for d in diags {
      if d.severity == "error" && d.code != "MARS-E053" {
        hard_err = true
      }
    }
    if hard_err {
      return (1, @emit.emit_diagnostics_json(diags))
    }
    let buf = StringBuilder()
    buf.write_string("{\"ok\":")
    buf.write_string(if cov_ok { "true" } else { "false" })
    buf.write_string(",\"module\":")
    write_json_str(buf, res.doc.name)
    buf.write_string(",\"total_sources\":")
    buf.write_string(total_sources.to_string())
    buf.write_string(",\"covered_sources\":")
    buf.write_string(covered_count.to_string())
    buf.write_string(",\"uncovered_sources\":")
    write_json_str_array(buf, res.uncovered_sources)
    buf.write_string(",\"stale_sources\":")
    write_json_str_array(buf, res.stale_sources)
    buf.write_string(",\"sources\":[")
    for si = 0; si < res.resolved_sources.length(); si = si + 1 {
      if si > 0 {
        buf.write_char(',')
      }
      let s = res.resolved_sources[si]
      let cov_rows : Array[String] = []
      let spref = if s.module_prefix == "" { "" } else { s.module_prefix + "." }
      for r in res.rows {
        if r.prefix == spref {
          for cid in r.covers {
            if cid == s.uid {
              cov_rows.push(r.id)
            }
          }
        }
      }
      buf.write_string("{\"id\":")
      write_json_str(buf, s.label)
      buf.write_string(",\"uid\":")
      write_json_str(buf, s.uid)
      buf.write_string(",\"module\":")
      write_json_str(buf, s.module_name)
      buf.write_string(",\"digest\":")
      match s.digest {
        Some(dg) => write_json_str(buf, dg)
        None => buf.write_string("null")
      }
      buf.write_string(",\"rows\":")
      write_json_str_array(buf, cov_rows)
      buf.write_char('}')
    }
    buf.write_string("]}")
    buf.to_string()
  } else {
    let lines : Array[String] = []
    if has_error_diag(diags) {
      lines.push(format_diagnostics_human(diags))
    }
    lines.push(
      "coverage module=" +
      res.doc.name +
      " covered=" +
      covered_count.to_string() +
      "/" +
      total_sources.to_string() +
      " uncovered=" +
      res.uncovered_sources.length().to_string() +
      " stale=" +
      res.stale_sources.length().to_string(),
    )
    for u in res.uncovered_sources {
      lines.push("  uncovered: " + u)
    }
    for s in res.stale_sources {
      lines.push("  stale: " + s)
    }
    join_sep(lines, "\n")
  }
  (if cov_ok { 0 } else { 1 }, out)
}

///|
fn exec_status(args : Array[String]) -> (Int32, String) {
  let cli = match parse_cli_args_res("status", args, true, false, false, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 {
    return (
      2, "Usage: mars1 status <file> [--fresh] [--audit] [--gates DIR] [--json]",
    )
  }
  let campaigns : Map[String, Json] = Map([])
  let file = cli.pos[0]
  let (res, _, diags, _) = match
    execute_checked_pipeline_res(
      file,
      true,
      cli.audit,
      cli.audit,
      cli.audit,
      cli.gates,
      true,
      strict_trust_catalog=cli.strict_trust_catalog,
      legacy_trust_catalog=cli.legacy_trust_catalog,
      campaigns~,
      pack_paths=cli.pack_paths,
    ) {
    Ok(x) => x
    Err(e) => return (2, e)
  }
  let mut hard_err = false
  for d in diags {
    if d.severity == "error" && d.code != "MARS-E053" {
      hard_err = true
    }
  }
  if hard_err {
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(diags, campaigns~)
    } else {
      format_diagnostics_human(diags)
    }
    return (1, out)
  }
  let out = if cli.json_mode {
    @emit.emit_status_json(res, campaigns~)
  } else {
    let lines : Array[String] = []
    lines.push(
      "status module=" +
      res.doc.name +
      " ok=" +
      res.ok.to_string() +
      " rows=" +
      res.rows.length().to_string() +
      " gates=" +
      res.gates.length().to_string(),
    )
    for r in res.rows {
      lines.push(
        "  " +
        r.id +
        " [" +
        r.kind +
        "] priority=" +
        r.priority +
        " scope=" +
        r.scope +
        " status=" +
        r.status +
        " closure=" +
        r.closure,
      )
    }
    for id, campaign in campaigns {
      if campaign is Object(report) {
        lines.push("  " + id + " Diffo " + json_str_field(report, "status"))
      }
    }
    join_sep(lines, "\n")
  }
  let code = if !res.ok || res.stale_sources.length() > 0 { 1 } else { 0 }
  (code, out)
}

///|
fn exec_emit_graph(args : Array[String]) -> (Int32, String) {
  let cli = match
    parse_cli_args_res("emit-graph", args, true, false, true, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 {
    return (
      2, "Usage: mars1 emit-graph <file> [--fresh] [--audit] [--gates DIR] [-o <out>]",
    )
  }
  let file = cli.pos[0]
  let (res, _, diags, _) = match
    execute_checked_pipeline_res(
      file,
      true,
      cli.audit,
      cli.audit,
      cli.audit,
      cli.gates,
      true,
      strict_trust_catalog=cli.strict_trust_catalog,
      legacy_trust_catalog=cli.legacy_trust_catalog,
      pack_paths=cli.pack_paths,
    ) {
    Ok(x) => x
    Err(e) => return (2, e)
  }
  let mut hard_err = false
  for d in diags {
    if d.severity == "error" && d.code != "MARS-E053" {
      hard_err = true
    }
  }
  if hard_err {
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(diags)
    } else {
      format_diagnostics_human(diags)
    }
    return (1, out)
  }
  let (wcode, wout) = emit_output_res(@emit.emit_graph_json(res), cli.output)
  if wcode != 0 {
    return (wcode, wout)
  }
  let code = if !res.ok || res.stale_sources.length() > 0 { 1 } else { 0 }
  (code, wout)
}

///|
fn exec_emit_lean(args : Array[String]) -> (Int32, String) {
  let cli = match
    parse_cli_args_res("emit-lean", args, false, false, true, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 {
    return (2, "Usage: mars1 emit-lean <file> [--fresh] [-o <out>]")
  }
  let file = cli.pos[0]
  let doc = match parse_mars_file_res(file) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let is_sf_ledger = @checker.is_silverfire_obligation_ledger(
    doc,
    file_path=file,
  )
  if cli.legacy_trust_catalog && is_sf_ledger {
    return (
      2,
      "error[MARS-E091]: --legacy-trust-catalog is forbidden on Silverfire obligation ledger '" +
      file +
      "'",
    )
  }
  let (base_ctx, _) = build_check_context_full(file, doc, cli.fresh, cli.gates)
  let ctx : @checker.CheckContext = {
    ..base_ctx,
    strict_trust_catalog: @checker.trust_catalog_enforcement_required(
      is_sf_ledger, cli.strict_trust_catalog, cli.legacy_trust_catalog,
    ),
  }
  let res = @checker.check_document(doc, ctx)
  if !res.ok {
    return (1, format_diagnostics_human(res.diagnostics))
  }
  emit_output_res(@emit.emit_lean_scaffold(res), cli.output)
}

///|
fn exec_diff(args : Array[String]) -> (Int32, String) {
  let cli = match parse_cli_args_res("diff", args, false, false, true, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 2 {
    return (2, "Usage: mars1 diff <base> <revised> [--fresh] [-o <out>]")
  }
  let base_doc = match parse_mars_file_res(cli.pos[0]) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let rev_doc = match parse_mars_file_res(cli.pos[1]) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let lines = @checker.diff_documents(base_doc, rev_doc)
  if lines.length() == 0 {
    emit_output_res("no differences", cli.output)
  } else {
    emit_output_res(join_sep(lines, "\n"), cli.output)
  }
}

///|
fn exec_apply(args : Array[String]) -> (Int32, String) {
  let cli = match parse_cli_args_res("apply", args, false, false, true, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 2 {
    return (2, "Usage: mars1 apply <base> <delta> [--fresh] [-o <out>]")
  }
  let base_path = cli.pos[0]
  let delta_path = cli.pos[1]
  let base_doc = match parse_mars_file_res(base_path) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let delta_doc = match parse_mars_file_res(delta_path) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  if has_error_diag(base_doc.diagnostics) {
    return (1, format_diagnostics_human(base_doc.diagnostics))
  }
  if has_error_diag(delta_doc.diagnostics) {
    return (1, format_diagnostics_human(delta_doc.diagnostics))
  }
  // M10: Hash base rulings & artifacts on disk with `check_fresh: true` BEFORE authorizing any THE change!
  let (base_ctx, _) = build_check_context_full(
    base_path,
    base_doc,
    true,
    cli.gates,
  )
  let (candidate, delta_diags) = @checker.apply_delta_with_context(
    base_doc, delta_doc, base_ctx,
  )
  if has_error_diag(delta_diags) {
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(delta_diags)
    } else {
      format_diagnostics_human(delta_diags)
    }
    return (1, out)
  }

  // M9: Serialize candidate with exact lexical tokens, then RE-PARSE and RE-CHECK before printing!
  let rendered = render_mars_document(candidate)
  let reparsed_raw = @syntax.parse_mars(base_path, rendered)
  let reparsed : @syntax.MarsDocument = {
    ..reparsed_raw,
    source_sha256: @crypto.bytes_to_hex_string(
      @crypto.sha256(@utf8.encode(rendered)),
    ),
  }
  if has_error_diag(reparsed.diagnostics) {
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(reparsed.diagnostics)
    } else {
      format_diagnostics_human(reparsed.diagnostics)
    }
    return (1, out)
  }
  // Verify exact block-ID & canonical row-hash parity between candidate and reparsed document
  if reparsed.blocks.length() != candidate.blocks.length() {
    return (
      1, "error: serialized delta candidate failed block count round-trip check",
    )
  }
  for i = 0; i < candidate.blocks.length(); i = i + 1 {
    if reparsed.blocks[i].id != candidate.blocks[i].id ||
      reparsed.blocks[i].row_hash != candidate.blocks[i].row_hash {
      return (
        1,
        "error: serialized delta candidate row hash mismatch on '" +
        candidate.blocks[i].id +
        "'",
      )
    }
  }
  let (cand_ctx, _) = build_check_context_full(
    base_path,
    reparsed,
    true,
    cli.gates,
  )
  let cand_res = @checker.check_document(reparsed, cand_ctx)
  if !cand_res.ok {
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(cand_res.diagnostics)
    } else {
      format_diagnostics_human(cand_res.diagnostics)
    }
    return (1, out)
  }
  emit_output_res(rendered, cli.output)
}

///|
fn exec_prove(args : Array[String]) -> (Int32, String) {
  let cli = match parse_cli_args_res("prove", args, false, false, false, true) {
    Ok(c) => c
    Err(e) => return (2, e)
  }
  if cli.pos.length() != 1 {
    return (
      2, "Usage: mars1 prove <file> [--fresh] [--gates DIR] [--format json]",
    )
  }
  let file = cli.pos[0]
  let doc = match parse_mars_file_res(file) {
    Ok(d) => d
    Err(e) => return (2, e)
  }
  let is_sf_ledger = @checker.is_silverfire_obligation_ledger(
    doc,
    file_path=file,
  )
  if cli.legacy_trust_catalog && is_sf_ledger {
    return (
      2,
      "error[MARS-E091]: --legacy-trust-catalog is forbidden on Silverfire obligation ledger '" +
      file +
      "'",
    )
  }
  let (base_ctx, mod_dirs) = build_check_context_full(file, doc, true, cli.gates)
  let ctx : @checker.CheckContext = {
    ..base_ctx,
    strict_trust_catalog: @checker.trust_catalog_enforcement_required(
      is_sf_ledger, cli.strict_trust_catalog, cli.legacy_trust_catalog,
    ),
  }
  let res = @checker.check_document(doc, ctx)
  let all_diags = res.diagnostics.copy()
  if has_error_diag(all_diags) {
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(all_diags)
    } else {
      format_diagnostics_human(all_diags)
    }
    return (1, out)
  }
  let (reports, mp_diags) = verify_all_moonprove_blocks(file, mod_dirs, res)
  if !mp_diags.is_empty() {
    for d in mp_diags {
      all_diags.push(d)
    }
    let out = if cli.json_mode {
      @emit.emit_diagnostics_json(all_diags)
    } else {
      format_diagnostics_human(all_diags)
    }
    return (1, out)
  }
  if cli.json_mode {
    let sb = StringBuilder()
    sb.write_string("{\"ok\":true,\"module\":")
    write_json_str(sb, res.doc.name)
    sb.write_string(",\"targets\":[")
    for i = 0; i < reports.length(); i = i + 1 {
      let r = reports[i]
      if i > 0 {
        sb.write_char(',')
      }
      sb.write_string("{\"row\":")
      write_json_str(sb, r.row_id)
      sb.write_string(",\"target\":")
      write_json_str(sb, r.target)
      sb.write_string(",\"package\":")
      write_json_str(sb, r.pkg_rel)
      sb.write_string(",\"declared\":")
      write_json_str(sb, r.declared_status)
      sb.write_string(",\"live\":")
      write_json_str(sb, r.live_status)
      sb.write_string(",\"reason_code\":")
      write_json_str(sb, r.reason_code)
      match r.witness_input {
        Some(w) => {
          sb.write_string(",\"witness_input\":")
          write_json_str(sb, w)
        }
        None => sb.write_string(",\"witness_input\":null")
      }
      sb.write_string(",\"witness_replay_confirmed\":")
      sb.write_string(if r.witness_replay_confirmed { "true" } else { "false" })
      sb.write_string(",\"goals_proved\":")
      sb.write_string(r.goals_proved.to_string())
      sb.write_string(",\"outcomes\":[")
      for oi = 0; oi < r.outcomes.length(); oi = oi + 1 {
        let o = r.outcomes[oi]
        if oi > 0 {
          sb.write_char(',')
        }
        sb.write_string("{\"goal_id\":")
        write_json_str(sb, o.goal_id)
        sb.write_string(",\"verdict\":")
        write_json_str(sb, o.verdict.to_wire_string())
        sb.write_string(",\"reason_code\":")
        write_json_str(sb, o.reason_code)
        sb.write_string(",\"witness_replay_confirmed\":")
        sb.write_string(
          if o.witness_replay_confirmed { "true" } else { "false" },
        )
        sb.write_char('}')
      }
      sb.write_string("]}")
    }
    sb.write_string("]}")
    (0, sb.to_string())
  } else {
    let lines : Array[String] = []
    for r in reports {
      let rc_part = if r.reason_code != "" {
        " reason_code=" + r.reason_code
      } else {
        ""
      }
      lines.push(
        "PROVED " +
        r.row_id +
        " target=" +
        r.target +
        " declared=" +
        r.declared_status +
        " live=" +
        r.live_status +
        rc_part +
        " goals=" +
        r.goals_proved.to_string(),
      )
    }
    lines.push(
      "OK moonprove module=" +
      res.doc.name +
      " targets=" +
      reports.length().to_string(),
    )
    (0, join_sep(lines, "\n"))
  }
}

///|
/// Execute a MARS CLI subcommand in-process without exiting the host process.
fn exec_mars_inproc(args : Array[String]) -> (Int32, String) {
  mars_ledger_dir_ref.val = ""
  for i in 2..<args.length() {
    if args[i].has_suffix(".mars") {
      mars_ledger_dir_ref.val = path_dirname(args[i])
      break
    }
  }
  if args.length() < 2 {
    return (2, "error: missing subcommand")
  }
  match args[1] {
    "diffo" => {
      if args.length() != 3 {
        return (2, "Usage: mars diffo SUMMARY.json")
      }
      let text = @fs.read_file_to_string(args[2]) catch {
        _ => return (2, "cannot read summary")
      }
      let j = @json.parse(
        text,
        reject_duplicate_keys=true,
        preserve_number_repr=true,
      ) catch {
        _ => return (2, "invalid JSON")
      }
      guard j is Object(s) else {
        return (2, "expected a Diffo summary object")
      }
      match diffo_campaign(s) {
        Ok(v) => (0, v.stringify())
        Err(e) => (2, e)
      }
    }
    "check" => exec_check(args)
    "audit" => exec_audit(args)
    "freeze" => exec_freeze(args)
    "migrate" => exec_migrate(args)
    "prove" => exec_prove(args)
    "prove-all" => exec_prove_all(args)
    "derive-proof-policy" => exec_derive_proof_policy(args)
    "prove-receipt" => exec_prove_receipt(args)
    "verify-proof-receipt" => exec_verify_proof_receipt(args)
    "emit-consumer-receipt" => exec_emit_consumer_receipt(args)
    "coverage" => exec_coverage(args)
    "status" => exec_status(args)
    "emit-graph" => exec_emit_graph(args)
    "emit-lean" => exec_emit_lean(args)
    "emit-lattice-tables" => exec_emit_lattice_tables(args)
    "check-lattice-drift" => exec_check_lattice_drift(args)
    "validate-pack" => exec_validate_pack(args)
    "check-packaging" => exec_check_packaging(args)
    "frozen-build" => exec_frozen_build(args)
    "verify-frozen-builds" => exec_verify_frozen_builds(args)
    "check-case-coverage" => exec_check_case_coverage(args)
    "check-bool-lowering-containment" =>
      exec_check_bool_lowering_containment(args)
    "inspect-ffi-manifest" | "check-ffi-manifest" =>
      exec_inspect_ffi_manifest(args)
    "check-ffi-contracts" => exec_check_ffi_contracts(args)
    "discharge-foreign-contract" | "discharge-ffi" | "check-ffi-discharge" =>
      exec_discharge_foreign_contract(args)
    "check-contract-ir" => exec_check_contract_ir(args)
    "project-contract-goal" => exec_project_contract_goal(args)
    "link-release" => exec_link_release(args)
    "check-soundness-record" => exec_check_soundness_record(args)
    "run-ci-fault-suite" => exec_run_ci_fault_suite(args)
    "check-v1-freeze" => exec_check_v1_freeze(args)
    "check-v1-scope" => exec_check_v1_scope(args)
    "qa-suite" => exec_qa_suite(args)
    "diff" => exec_diff(args)
    "apply" => exec_apply(args)
    other => (2, "error: unknown subcommand '" + other + "'")
  }
}

///|
fn exec_emit_consumer_receipt(args : Array[String]) -> (Int, String) {
  let mut mars_file = ""
  let mut row_id = ""
  let mut output_path = ""
  let mut tree_sha = ""
  let mut source_digest = ""
  let mut base_receipt_path = ""
  let mut check_fresh = false
  let dep_receipt_paths : Map[String, String] = Map([])
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--row" && i + 1 < args.length() {
      row_id = args[i + 1]
      i = i + 2
    } else if (a == "--output" || a == "-o") && i + 1 < args.length() {
      output_path = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_sha = trim_str(args[i + 1])
      if tree_sha == "" {
        return (2, "error: --tree requires a non-empty tree OID")
      }
      i = i + 2
    } else if a == "--source-digest" && i + 1 < args.length() {
      source_digest = trim_str(args[i + 1])
      if source_digest == "" {
        return (2, "error: --source-digest requires a non-empty source digest")
      }
      i = i + 2
    } else if a == "--base-receipt" && i + 1 < args.length() {
      base_receipt_path = args[i + 1]
      i = i + 2
    } else if a == "--dep-receipt" && i + 1 < args.length() {
      let spec = args[i + 1]
      match spec.split_once("=") {
        Some((dep_id_v, dep_path_v)) => {
          let dep_id = dep_id_v.trim().to_owned()
          let dep_path = dep_path_v.trim().to_owned()
          if dep_id == "" || dep_path == "" {
            return (
              2,
              "error: --dep-receipt requires ROW_ID=PATH (got '" + spec + "')",
            )
          }
          dep_receipt_paths[dep_id] = dep_path
        }
        None =>
          return (
            2,
            "error: --dep-receipt requires ROW_ID=PATH (got '" + spec + "')",
          )
      }
      i = i + 2
    } else if a == "--audited" {
      return (
        2,
        "error: --audited cannot synthesize proof receipts from row names; provide verified backend receipts via --base-receipt / --dep-receipt or pinned row/evidence receipts",
      )
    } else if a == "--fresh" {
      check_fresh = true
      i = i + 1
    } else if a.has_prefix("-") {
      return (2, "error: unknown flag '" + a + "' for emit-consumer-receipt")
    } else if mars_file == "" {
      mars_file = a
      i = i + 1
    } else {
      return (2, "error: unexpected positional argument '" + a + "'")
    }
  }
  if mars_file == "" || row_id == "" {
    return (
      2,
      "Usage: mars1 emit-consumer-receipt <file.mars> --row <ROW_ID> [--base-receipt <path>] [--dep-receipt <ROW_ID>=<path>]... [--output <path>] [--tree <sha>] [--source-digest <hex>] [--fresh]",
    )
  }
  let doc = match parse_mars_file_res(mars_file) {
    Ok(d) => d
    Err(e) => return (1, e)
  }
  let (base_ctx, mod_dirs) = build_check_context_full(
    mars_file, doc, check_fresh, None,
  )
  let res = @checker.check_document(doc, base_ctx)
  match
    write_consumer_evidence_receipt(
      mars_file, doc, res, mod_dirs, row_id, output_path, tree_sha, source_digest,
      base_receipt_path, dep_receipt_paths,
    ) {
    Ok(json_str) => (0, json_str)
    Err(e) => (1, "error: " + e)
  }
}

///|
fn exec_emit_lattice_tables(args : Array[String]) -> (Int, String) {
  let mut kind = "json"
  let mut i = 2
  while i < args.length() {
    if args[i] == "--kind" && i + 1 < args.length() {
      kind = args[i + 1]
      i = i + 2
    } else {
      return (2, "error: unknown flag '" + args[i] + "' for emit-lattice-tables")
    }
  }
  match kind {
    "skill" => (0, @checker.generate_skill_lattice_table_markdown())
    "cag" => (0, @checker.generate_cag_rank_table_markdown())
    "json" => (0, @checker.generate_lattice_tables_json())
    other =>
      (
        2,
        "error: unsupported --kind '" +
        other +
        "' (expected skill, cag, or json)",
      )
  }
}

///|
fn exec_check_lattice_drift(args : Array[String]) -> (Int, String) {
  let mut skill_path = ""
  let mut cag_path = ""
  let mut i = 2
  while i < args.length() {
    if args[i] == "--skill" && i + 1 < args.length() {
      skill_path = args[i + 1]
      i = i + 2
    } else if args[i] == "--cag" && i + 1 < args.length() {
      cag_path = args[i + 1]
      i = i + 2
    } else {
      return (2, "error: unknown flag '" + args[i] + "' for check-lattice-drift")
    }
  }
  if skill_path == "" || cag_path == "" {
    return (
      2,
      "usage: mars1 check-lattice-drift --skill <skill_table.md> --cag <cag_rank.md>",
    )
  }
  let skill_txt = @fs.read_file_to_string(skill_path) catch {
    _ => return (1, "error: cannot read skill lattice table: " + skill_path)
  }
  let cag_txt = @fs.read_file_to_string(cag_path) catch {
    _ => return (1, "error: cannot read CAG rank table: " + cag_path)
  }
  let report = @checker.check_lattice_table_drift(skill_txt, cag_txt)
  if report.ok {
    (0, "ok: skill lattice table and CAG rank table match core_lattice_table()")
  } else {
    let sb = StringBuilder()
    for m in report.messages {
      sb.write_string(m)
      sb.write_char('\n')
    }
    (1, sb.to_string())
  }
}

///|
fn exec_validate_pack(args : Array[String]) -> (Int32, String) {
  let mut pack_path = ""
  let mut json_mode = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--json" {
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
    } else if a.has_prefix("-") {
      return (2, "error: unknown flag '" + a + "' for validate-pack")
    } else if pack_path == "" {
      pack_path = a
      i = i + 1
    } else {
      return (2, "error: unexpected positional argument '" + a + "'")
    }
  }
  if pack_path == "" {
    return (2, "Usage: mars1 validate-pack <pack.json> [--format json]")
  }
  let raw = @fs.read_file_to_string(pack_path) catch {
    _ => return (1, "error: cannot read domain pack file: " + pack_path)
  }
  match @checker.parse_and_validate_domain_pack_json(raw) {
    Ok(pk) =>
      if json_mode {
        let sb = StringBuilder()
        sb.write_string("{\"ok\":true,\"schema\":")
        write_json_str(sb, pk.schema)
        sb.write_string(",\"pack_name\":")
        write_json_str(sb, pk.pack_name)
        sb.write_string(",\"version\":")
        write_json_str(sb, pk.version)
        sb.write_string(",\"license\":")
        write_json_str(sb, pk.license)
        sb.write_string(",\"gates_count\":")
        sb.write_string(pk.gates.length().to_string())
        sb.write_string(",\"evidence_kinds_count\":")
        sb.write_string(pk.evidence_kinds.length().to_string())
        sb.write_string(",\"trust_assumption_rules_count\":")
        sb.write_string(pk.trust_assumption_rules.length().to_string())
        sb.write_string(",\"warden_checks_count\":")
        sb.write_string(pk.warden_checks.length().to_string())
        sb.write_string(",\"negative_controls_count\":")
        sb.write_string(pk.negative_controls.length().to_string())
        sb.write_string(",\"ext_fields\":[")
        for idx = 0; idx < pk.ext_fields.length(); idx = idx + 1 {
          if idx > 0 {
            sb.write_char(',')
          }
          write_json_str(sb, pk.ext_fields[idx].name)
        }
        sb.write_string("]}")
        (0, sb.to_string())
      } else {
        (
          0,
          "ok: valid " +
          pk.schema +
          " pack=" +
          pk.pack_name +
          "@" +
          pk.version +
          " gates=" +
          pk.gates.length().to_string() +
          " evidence_kinds=" +
          pk.evidence_kinds.length().to_string() +
          " ext_fields=" +
          pk.ext_fields.length().to_string() +
          " trust_rules=" +
          pk.trust_assumption_rules.length().to_string(),
        )
      }
    Err(e) =>
      if json_mode {
        let sb = StringBuilder()
        sb.write_string("{\"ok\":false,\"error\":")
        write_json_str(sb, e)
        sb.write_char('}')
        (1, sb.to_string())
      } else {
        (1, "error: " + e)
      }
  }
}

///|
const CMD_MAX_DISCOVERY_DEPTH : Int = 64

///|
fn collect_moon_pkg_files_rec(
  dir : String,
  out : Array[String],
  depth : Int,
) -> Unit {
  if depth > CMD_MAX_DISCOVERY_DEPTH {
    return
  }
  let entries = @fs.read_dir(dir) catch { _ => return }
  for name in entries {
    if name == "_build" ||
      name == ".mooncakes" ||
      name == ".git" ||
      name == ".lake" ||
      name == "node_modules" {
      continue
    }
    let full = dir + "/" + name
    if name == "moon.pkg" {
      let content = @fs.read_file_to_string(full) catch { _ => "" }
      if content != "" {
        out.push(content)
      }
    } else {
      let is_d = @fs.is_dir(full) catch { _ => false }
      if is_d {
        collect_moon_pkg_files_rec(full, out, depth + 1)
      }
    }
  }
}

///|
fn find_mars_audit_lean_rec(
  base_dir : String,
  rel_prefix : String,
  out : Array[(String, String)],
  depth : Int,
) -> Unit {
  if depth > CMD_MAX_DISCOVERY_DEPTH {
    return
  }
  let cur_dir = if rel_prefix == "" { base_dir } else { base_dir + "/" + rel_prefix }
  let entries = @fs.read_dir(cur_dir) catch { _ => return }
  for name in entries {
    if name == "_build" ||
      name == ".mooncakes" ||
      name == ".git" ||
      name == ".lake" ||
      name == "target" ||
      name == "node_modules" {
      continue
    }
    let rel = if rel_prefix == "" { name } else { rel_prefix + "/" + name }
    let full = base_dir + "/" + rel
    if name == "MarsAudit.lean" {
      let bytes = @fs.read_file_to_bytes(full) catch { _ => b"" }
      out.push((rel, sha256_bytes_hex(bytes)))
    } else {
      let is_d = @fs.is_dir(full) catch { _ => false }
      if is_d {
        find_mars_audit_lean_rec(base_dir, rel, out, depth + 1)
      }
    }
  }
}

///|
fn collect_moon_pkg_files_in_module_checked(
  dir : String,
  is_root : Bool,
  out : Array[String],
  errors : Array[String],
  depth : Int,
  max_depth? : Int = CMD_MAX_DISCOVERY_DEPTH,
) -> Unit {
  if depth > max_depth {
    errors.push(
      "Q14-11[incomplete-package-discovery]: package discovery depth exceeded safety cap (" +
      max_depth.to_string() +
      ") at '" +
      dir +
      "'",
    )
    return
  }
  if !is_root && (@fs.is_file(dir + "/moon.mod") catch { _ => false }) {
    return
  }
  let entries = @fs.read_dir(dir) catch {
    e => {
      errors.push(
        "Q14-11[incomplete-package-discovery]: failed to read directory '" +
        dir +
        "': " +
        @debug.to_string(e),
      )
      return
    }
  }
  for name in entries {
    if name == "_build" ||
      name == ".mooncakes" ||
      name == ".git" ||
      name == ".lake" ||
      name == "target" ||
      name == "node_modules" {
      continue
    }
    let full = dir + "/" + name
    if name == "moon.pkg" {
      let content = @fs.read_file_to_string(full) catch {
        e => {
          errors.push(
            "Q14-11[incomplete-package-discovery]: failed to read '" +
            full +
            "': " +
            @debug.to_string(e),
          )
          continue
        }
      }
      if content != "" {
        out.push(content)
      }
    } else {
      let is_d = @fs.is_dir(full) catch {
        e => {
          errors.push(
            "Q14-11[incomplete-package-discovery]: failed to stat '" +
            full +
            "': " +
            @debug.to_string(e),
          )
          false
        }
      }
      if is_d {
        collect_moon_pkg_files_in_module_checked(
          full,
          false,
          out,
          errors,
          depth + 1,
          max_depth~,
        )
      }
    }
  }
}

///|
fn collect_moon_pkg_files_in_module_rec(
  dir : String,
  is_root : Bool,
  out : Array[String],
  depth : Int,
) -> Unit {
  let ignored_errors : Array[String] = []
  collect_moon_pkg_files_in_module_checked(
    dir,
    is_root,
    out,
    ignored_errors,
    depth,
  )
}

///|
fn collect_module_pin_files_rec(
  base_dir : String,
  rel_prefix : String,
  out : Array[(String, String)],
  depth : Int,
) -> Unit {
  if depth > CMD_MAX_DISCOVERY_DEPTH {
    return
  }
  let cur_dir = if rel_prefix == "" {
    base_dir
  } else {
    base_dir + "/" + rel_prefix
  }
  if rel_prefix != "" && (@fs.is_file(cur_dir + "/moon.mod") catch { _ => false }) {
    return
  }
  let entries = @fs.read_dir(cur_dir) catch { _ => return }
  for name in entries {
    if name == "_build" ||
      name == ".mooncakes" ||
      name == ".git" ||
      name == ".lake" ||
      name == "target" ||
      name == "node_modules" {
      continue
    }
    let rel = if rel_prefix == "" { name } else { rel_prefix + "/" + name }
    let full = base_dir + "/" + rel
    if (@fs.is_dir(full) catch { _ => false }) {
      collect_module_pin_files_rec(base_dir, rel, out, depth + 1)
    } else if name == "moon.mod" ||
      name == "moon.pkg" ||
      name == "moon.work" ||
      name.has_suffix(".mbt") ||
      name.has_suffix(".mbti") ||
      name.has_suffix(".mbtp") {
      let (ok, sha) = hash_file_on_disk(full)
      if ok {
        out.push((rel, sha))
      }
    }
  }
}

///|
fn compute_dir_module_pin_digest(mod_dir : String) -> String {
  let entries : Array[(String, String)] = []
  collect_module_pin_files_rec(mod_dir, "", entries, 0)
  @checker.compute_module_pin_digest(entries)
}

///|
fn discover_libs_modules_rec(
  repo_root : String,
  rel_dir : String,
  out : Array[(String, @checker.MoonModManifestSummary, Array[String], Array[String], Bool)],
  depth : Int,
) -> Unit {
  if depth > CMD_MAX_DISCOVERY_DEPTH {
    return
  }
  let abs_dir = repo_root + "/" + rel_dir
  let entries = @fs.read_dir(abs_dir) catch { _ => return }
  let mod_path = abs_dir + "/moon.mod"
  if (@fs.is_file(mod_path) catch { _ => false }) {
    let mod_txt = @fs.read_file_to_string(mod_path) catch { _ => "" }
    let summary = @checker.parse_moon_mod_manifest(rel_dir, mod_txt)
    let pkg_txts : Array[String] = []
    collect_moon_pkg_files_in_module_rec(abs_dir, true, pkg_txts, 0)
    let pkg_imports : Array[String] = []
    for pt in pkg_txts {
      for imp in @checker.parse_moon_pkg_imports(pt) {
        if !pkg_imports.contains(imp) {
          pkg_imports.push(imp)
        }
      }
    }
    let work_txt = @fs.read_file_to_string(abs_dir + "/moon.work") catch {
      _ => ""
    }
    let work_members = @checker.parse_moon_work_members(work_txt)
    let mut has_pack_json = false
    for name in entries {
      if name == "domain-pack.json" || name.has_suffix("-domain-pack.json") {
        has_pack_json = true
      }
    }
    out.push((rel_dir, summary, pkg_imports, work_members, has_pack_json))
  }
  for name in entries {
    if name == "_build" ||
      name == ".mooncakes" ||
      name == ".git" ||
      name == ".lake" ||
      name == "target" ||
      name == "node_modules" {
      continue
    }
    let child_rel = rel_dir + "/" + name
    let child_abs = repo_root + "/" + child_rel
    if (@fs.is_dir(child_abs) catch { _ => false }) {
      discover_libs_modules_rec(repo_root, child_rel, out, depth + 1)
    }
  }
}

///|
fn build_libs_dep_graph_and_pins(
  repo_root : String,
) -> (
  Map[String, Array[String]],
  Map[String, @checker.ResolvedCoreModulePin],
  Array[String],
  Int,
) {
  let discovered : Array[
    (String, @checker.MoonModManifestSummary, Array[String], Array[String], Bool),
  ] = []
  discover_libs_modules_rec(repo_root, "libs", discovered, 0)
  let dir_to_mod : Map[String, String] = Map([])
  let all_mod_names : Array[String] = []
  let resolved_pins : Map[String, @checker.ResolvedCoreModulePin] = Map([])
  let discovered_domain_packs : Array[String] = []
  for item in discovered {
    let (rel_dir, summary, _, _, has_pack_json) = item
    if summary.name != "" {
      dir_to_mod[rel_dir] = summary.name
      if !all_mod_names.contains(summary.name) {
        all_mod_names.push(summary.name)
      }
      if has_pack_json && !discovered_domain_packs.contains(summary.name) {
        discovered_domain_packs.push(summary.name)
      }
    }
    resolved_pins[rel_dir] = {
      module_path: rel_dir,
      module_name: summary.name,
      actual_version: summary.version,
      actual_digest_sha256: compute_dir_module_pin_digest(
        repo_root + "/" + rel_dir,
      ),
    }
  }
  fn resolve_dep_name(raw : String) -> String {
    if raw == "" {
      return ""
    }
    if raw.has_prefix("moonbitlang/") {
      return raw
    }
    for m in all_mod_names {
      if raw == m || raw.has_prefix(m + "/") {
        return m
      }
    }
    raw
  }
  let dep_graph : Map[String, Array[String]] = Map([])
  for item in discovered {
    let (rel_dir, summary, pkg_imports, work_members, _) = item
    let mod_key = if summary.name != "" { summary.name } else { rel_dir }
    let edges : Array[String] = dep_graph.get(mod_key).unwrap_or([])
    for imp in summary.imports {
      let target = resolve_dep_name(imp)
      if target != "" && target != mod_key && !edges.contains(target) {
        edges.push(target)
      }
    }
    for imp in pkg_imports {
      let target = resolve_dep_name(imp)
      if target != "" && target != mod_key && !edges.contains(target) {
        edges.push(target)
      }
    }
    for mem in work_members {
      if mem == "" || mem == "." {
        continue
      }
      let resolved_dir = @checker.pkg_resolve_rel_dir(rel_dir, mem)
      let target = match dir_to_mod.get(resolved_dir) {
        Some(m) => m
        None => {
          let ext_mod = repo_root + "/" + resolved_dir + "/moon.mod"
          if (@fs.is_file(ext_mod) catch { _ => false }) {
            let txt = @fs.read_file_to_string(ext_mod) catch { _ => "" }
            let sum = @checker.parse_moon_mod_manifest(resolved_dir, txt)
            if sum.name != "" { sum.name } else { resolved_dir }
          } else {
            resolved_dir
          }
        }
      }
      if target != "" && target != mod_key && !edges.contains(target) {
        edges.push(target)
      }
    }
    dep_graph[mod_key] = edges
  }
  (dep_graph, resolved_pins, discovered_domain_packs, discovered.length())
}

///|
fn inspect_staged_cli_entry(
  binary_name : String,
  full_path : String,
  expected_digests : Map[String, String],
) -> @checker.StagedCliBinaryEntry {
  let (link_rc, _, _) = run_capture(["test", "-L", full_path], ".", [])
  let is_symlink = link_rc == 0
  let symlink_target = if is_symlink {
    let (rl_rc, rl_out, _) = run_capture(["readlink", full_path], ".", [])
    let raw = if rl_rc == 0 {
      trim_str(@utf8.decode_lossy(rl_out))
    } else {
      ""
    }
    if raw == "" { "<symlink>" } else { raw }
  } else {
    ""
  }
  let (ex_rc, _, _) = run_capture(["test", "-e", full_path], ".", [])
  let exists = ex_rc == 0
  let is_regular_file = !is_symlink &&
    run_capture(["test", "-f", full_path], ".", []).0 == 0
  let is_executable = !is_symlink &&
    run_capture(["test", "-x", full_path], ".", []).0 == 0
  let actual_sha256 = if exists && is_regular_file {
    let (ok, sha) = hash_file_on_disk(full_path)
    if ok { sha } else { "" }
  } else {
    ""
  }
  let expected_sha256 = match expected_digests.get(binary_name) {
    Some(d) => d
    None => actual_sha256
  }
  {
    binary_name,
    installed_path: full_path,
    exists,
    is_regular_file,
    is_executable,
    is_symlink,
    symlink_target,
    expected_sha256,
    actual_sha256,
  }
}

///|
fn collect_staged_prefix_entries(
  prefix_dir : String,
  expected_digests : Map[String, String],
) -> Array[@checker.StagedCliBinaryEntry] {
  let out : Array[@checker.StagedCliBinaryEntry] = []
  let entries = @fs.read_dir(prefix_dir) catch { _ => return out }
  for name in entries {
    if name == "." || name == ".." {
      continue
    }
    let full = prefix_dir + "/" + name
    let (link_rc, _, _) = run_capture(["test", "-L", full], ".", [])
    if link_rc == 0 {
      out.push(inspect_staged_cli_entry(name, full, expected_digests))
    } else if (@fs.is_dir(full) catch { _ => false }) {
      if name == "bin" {
        let bin_entries = @fs.read_dir(full) catch { _ => [] }
        for bname in bin_entries {
          if bname == "." || bname == ".." {
            continue
          }
          let bfull = full + "/" + bname
          let (blink_rc, _, _) = run_capture(["test", "-L", bfull], ".", [])
          if blink_rc == 0 || !(@fs.is_dir(bfull) catch { _ => false }) {
            out.push(inspect_staged_cli_entry(bname, bfull, expected_digests))
          }
        }
      }
    } else {
      out.push(inspect_staged_cli_entry(name, full, expected_digests))
    }
  }
  out
}

///|
fn exec_check_packaging(args : Array[String]) -> (Int32, String) {
  let mut repo_root = "."
  let mut json_mode = false
  let mut check_engines = false
  let mut verify_frozen_builds = true
  let mut moon_override = ""
  let mut target_dir_override = ""
  let consumer_manifests : Array[String] = []
  let mut staged_prefix = ""
  let staged_digests : Map[String, String] = Map([])
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--repo" && i + 1 < args.length() {
      repo_root = args[i + 1]
      i = i + 2
    } else if a == "--engines" {
      check_engines = true
      i = i + 1
    } else if a == "--verify-frozen-builds" || a == "--verify-builds" {
      verify_frozen_builds = true
      i = i + 1
    } else if a == "--no-verify-frozen-builds" || a == "--static-only" {
      verify_frozen_builds = false
      i = i + 1
    } else if a == "--target-dir" && i + 1 < args.length() {
      target_dir_override = args[i + 1]
      i = i + 2
    } else if a == "--moon" && i + 1 < args.length() {
      moon_override = args[i + 1]
      i = i + 2
    } else if a == "--consumer-manifest" && i + 1 < args.length() {
      consumer_manifests.push(args[i + 1])
      i = i + 2
    } else if a == "--staged-prefix" && i + 1 < args.length() {
      staged_prefix = args[i + 1]
      i = i + 2
    } else if a == "--staged-digest" && i + 1 < args.length() {
      let spec = args[i + 1]
      let mut eq_idx = -1
      for k = 0; k < spec.length(); k = k + 1 {
        if spec.code_unit_at(k).to_int() == 0x3D {
          eq_idx = k
          break
        }
      }
      if eq_idx <= 0 || eq_idx + 1 >= spec.length() {
        return (
          2,
          "error: --staged-digest expects <binary_name>=<64-hex>, got '" +
          spec +
          "'",
        )
      }
      staged_digests[spec[0:eq_idx].to_owned()] = spec[eq_idx + 1:].to_owned()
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
    } else {
      return (2, "error: unknown flag '" + a + "' for check-packaging")
    }
  }
  let license_txt = @fs.read_file_to_string(repo_root + "/LICENSE") catch {
    _ => ""
  }
  let core_dirs = @checker.default_silverfire_core_dirs()
  let core_allowlist = @checker.default_silverfire_core_module_names()
  let (dep_graph, resolved_pins, discovered_domain_packs, scanned_mod_count) = build_libs_dep_graph_and_pins(
    repo_root,
  )
  let core_results : Array[@checker.CorePackageAuditResult] = []
  let core_roots : Array[String] = []
  let all_errors : Array[String] = []
  let mut all_ok = true

  // 1. Direct core libs/ placement + Apache-2.0 license + import hygiene (Q06-01, Q06-02, Q06-06)
  for rel_dir in core_dirs {
    let mod_dir = repo_root + "/" + rel_dir
    let mod_txt = @fs.read_file_to_string(mod_dir + "/moon.mod") catch {
      _ => ""
    }
    let pkg_txts : Array[String] = []
    collect_moon_pkg_files_rec(mod_dir, pkg_txts, 0)
    let r = @checker.audit_core_module_packaging(
      {
        rel_dir,
        moon_mod_content: mod_txt,
        moon_pkg_contents: pkg_txts,
        repo_license_text: license_txt,
      },
      known_core=core_allowlist,
      known_domain_packs=discovered_domain_packs,
    )
    core_results.push(r)
    if r.module_name != "" && !core_roots.contains(r.module_name) {
      core_roots.push(r.module_name)
    }
    if !r.ok {
      all_ok = false
      for e in r.errors {
        if !all_errors.contains(e) {
          all_errors.push(e)
        }
      }
    }
  }

  // 2. Transitive dependency graph traversal across all actual libs/ manifests (Q06-02, Q06-06)
  let eff_core_roots = if core_roots.is_empty() {
    core_allowlist
  } else {
    core_roots
  }
  let trans_pack_rep = @checker.audit_core_transitive_pack_independence(
    eff_core_roots, dep_graph, discovered_domain_packs,
  )
  let trans_imp_rep = @checker.audit_core_transitive_imports(
    eff_core_roots,
    dep_graph,
    known_core=core_allowlist,
    known_domain_packs=discovered_domain_packs,
  )
  let transitive_core_ok = trans_pack_rep.ok && trans_imp_rep.ok
  if !transitive_core_ok {
    all_ok = false
    for v in trans_pack_rep.violation_paths {
      if !all_errors.contains(v) {
        all_errors.push(v)
      }
    }
    for v in trans_imp_rep.violations {
      if !all_errors.contains(v) {
        all_errors.push(v)
      }
    }
  }

  // 3. Single authoritative MarsAudit.lean repository check (Q06-07)
  let mars_audit_found : Array[(String, String)] = []
  find_mars_audit_lean_rec(repo_root, "", mars_audit_found, 0)
  let mars_audit_rep = @checker.audit_single_mars_audit_lean(mars_audit_found)
  if !mars_audit_rep.ok {
    all_ok = false
    if !all_errors.contains(mars_audit_rep.message) {
      all_errors.push(mars_audit_rep.message)
    }
  }

  // 4. Verification engines direct + transitive boundary check (--engines, Q10-07)
  let mut engines_ok = true
  if check_engines {
    let eng_inputs : Array[@checker.CoreEngineManifestInput] = []
    let eng_roots : Array[String] = []
    for ename in ["silverfire_ct", "silverfire_cat", "silverfire_mt"] {
      let rel = "libs/" + ename
      let ed = repo_root + "/" + rel
      let mod_txt = @fs.read_file_to_string(ed + "/moon.mod") catch { _ => "" }
      let work_txt = @fs.read_file_to_string(ed + "/moon.work") catch { _ => "" }
      let pkg_txts : Array[String] = []
      collect_moon_pkg_files_rec(ed, pkg_txts, 0)
      let sum = @checker.parse_moon_mod_manifest(rel, mod_txt)
      eng_roots.push(if sum.name != "" { sum.name } else { "hoskinson/" + ename })
      eng_inputs.push({
        engine_name: ename,
        rel_dir: rel,
        moon_mod_content: mod_txt,
        moon_pkg_contents: pkg_txts,
        moon_work_content: work_txt,
      })
    }
    let eng_rep = @checker.audit_core_engines_no_domain_imports(eng_inputs)
    let eng_trans_rep = @checker.audit_core_engines_transitive_deps(
      eng_roots, dep_graph,
    )
    if !eng_rep.ok || !eng_trans_rep.ok {
      engines_ok = false
      all_ok = false
      for v in eng_rep.violations {
        if !all_errors.contains(v) {
          all_errors.push(v)
        }
      }
      for v in eng_trans_rep.violations {
        if !all_errors.contains(v) {
          all_errors.push(v)
        }
      }
    }
  }

  // 5. Real --frozen core module builds (default ON, opt-out via --static-only / --no-verify-frozen-builds, Q06-03, W2-13)
  let mut frozen_builds_checked = 0
  let mut frozen_builds_ok = true
  if verify_frozen_builds {
    let moon_exe = if moon_override != "" {
      moon_override
    } else {
      host_which("moon")
    }
    if moon_exe == "" {
      frozen_builds_ok = false
      all_ok = false
      all_errors.push(
        "Q06-03: unable to locate moon executable for --verify-frozen-builds",
      )
    } else {
      for rel_dir in core_dirs {
        frozen_builds_checked = frozen_builds_checked + 1
        let mod_dir = repo_root + "/" + rel_dir
        let lock_before = t08_hash_lock_state(mod_dir)
        let mut cleanup_tmp_target = false
        let build_target = if target_dir_override != "" {
          let safe_parts : Array[String] = []
          for part in rel_dir.split("/") {
            safe_parts.push(part.to_owned())
          }
          let d = target_dir_override + "/" + safe_parts.join("_")
          ignore(host_mkdir_p(d))
          d
        } else {
          match host_mkdtemp("mars-pkg-frozen-") {
            Some(d) => {
              cleanup_tmp_target = true
              d
            }
            None => {
              frozen_builds_ok = false
              all_ok = false
              all_errors.push(
                "Q06-03: failed to create temp target directory for '" +
                rel_dir +
                "'",
              )
              continue
            }
          }
        }
        let argv = [
          moon_exe, "build", "--frozen", "--deny-warn", "--target-dir",
          build_target,
        ]
        let (rc, out_b, err_b) = run_capture(argv, mod_dir, [])
        if cleanup_tmp_target {
          host_rm_rf(build_target)
        }
        let lock_after = t08_hash_lock_state(mod_dir)
        let fetches = t08_observe_network_fetches(
          @utf8.decode_lossy(out_b),
          err_b,
          lock_before,
          lock_after,
        )
        let desc : @checker.FrozenCoreBuildDescriptor = {
          module_dir: rel_dir,
          command_argv: argv,
          lock_sha256_before: lock_before,
          lock_sha256_after: lock_after,
          network_fetches: fetches,
          exit_code: rc,
        }
        match @checker.validate_frozen_core_build_descriptor(desc) {
          Ok(_) => ()
          Err(msg) => {
            frozen_builds_ok = false
            all_ok = false
            all_errors.push(msg + " [" + rel_dir + "]")
          }
        }
      }
    }
  }

  // 6. Real Selune consumer manifest exact version + digest + completeness pin check (Q06-04, W2-13)
  let consumer_usages = @checker.discover_consumer_used_silverfire_modules(
    dep_graph,
    core_modules=core_allowlist,
  )
  let discovered_used_core = @checker.aggregate_used_silverfire_modules(
    consumer_usages,
  )
  if consumer_manifests.is_empty() {
    let default_m1 = repo_root + "/silverfire-consumer-pins.json"
    let default_m2 = repo_root + "/consumer-pins.json"
    if (@fs.is_file(default_m1) catch { _ => false }) {
      consumer_manifests.push(default_m1)
    } else if (@fs.is_file(default_m2) catch { _ => false }) {
      consumer_manifests.push(default_m2)
    }
  }
  let mut consumer_manifests_checked = 0
  let mut consumer_manifests_ok = true
  let parsed_manifests : Array[@checker.ConsumerPinManifest] = []
  for mpath in consumer_manifests {
    consumer_manifests_checked = consumer_manifests_checked + 1
    let raw = @fs.read_file_to_string(mpath) catch {
      _ => {
        consumer_manifests_ok = false
        all_ok = false
        all_errors.push(
          "Q06-04: cannot read consumer pin manifest '" + mpath + "'",
        )
        continue
      }
    }
    match @checker.parse_consumer_pin_manifest_json(raw) {
      Err(e) => {
        consumer_manifests_ok = false
        all_ok = false
        all_errors.push(e)
      }
      Ok(manifest) => parsed_manifests.push(manifest)
    }
  }
  if consumer_manifests.is_empty() || !parsed_manifests.is_empty() {
    match
      @checker.validate_consumer_pin_manifests_complete(
        parsed_manifests, resolved_pins, consumer_usages,
      ) {
      Ok(_) => ()
      Err(e) => {
        consumer_manifests_ok = false
        all_ok = false
        all_errors.push(e)
      }
    }
  }

  // 7. Real staged prefix CLI installation check (--staged-prefix, Q06-05)
  let staged_prefix_checked = staged_prefix != ""
  let mut staged_prefix_ok = true
  if staged_prefix_checked {
    let (pref_link_rc, _, _) = run_capture(["test", "-L", staged_prefix], ".", [])
    let real_sp = host_realpath(staged_prefix)
    if !(@fs.is_dir(staged_prefix) catch { _ => false }) {
      staged_prefix_ok = false
      all_ok = false
      all_errors.push(
        "Q06-05: staged prefix directory '" +
        staged_prefix +
        "' does not exist",
      )
    } else if pref_link_rc == 0 {
      staged_prefix_ok = false
      all_ok = false
      all_errors.push(
        "Q06-05: staged prefix '" +
        staged_prefix +
        "' is a symlink (resolved='" +
        real_sp +
        "'); staged regular directory required",
      )
    } else if real_sp.contains("/_build/") ||
      real_sp.has_suffix("/_build") ||
      real_sp.contains("/target/") ||
      real_sp.has_suffix("/target") {
      staged_prefix_ok = false
      all_ok = false
      all_errors.push(
        "Q06-05: staged prefix '" +
        staged_prefix +
        "' resolves into mutable build directory '" +
        real_sp +
        "'",
      )
    } else {
      let entries = collect_staged_prefix_entries(staged_prefix, staged_digests)
      let rec : @checker.StagedPrefixInstallRecord = {
        prefix_dir: staged_prefix,
        entries,
      }
      match @checker.validate_staged_prefix_install(rec) {
        Ok(_) => ()
        Err(e) => {
          staged_prefix_ok = false
          all_ok = false
          all_errors.push(e)
        }
      }
    }
  }

  let out = if json_mode {
    let sb = StringBuilder()
    sb.write_string("{\"ok\":")
    sb.write_string(if all_ok { "true" } else { "false" })
    sb.write_string(",\"core_modules_checked\":")
    sb.write_string(core_results.length().to_string())
    sb.write_string(",\"transitive_modules_scanned\":")
    sb.write_string(scanned_mod_count.to_string())
    sb.write_string(",\"transitive_core_ok\":")
    sb.write_string(if transitive_core_ok { "true" } else { "false" })
    sb.write_string(",\"mars_audit_count\":")
    sb.write_string(mars_audit_rep.count.to_string())
    sb.write_string(",\"mars_audit_all_identical\":")
    sb.write_string(if mars_audit_rep.all_identical { "true" } else { "false" })
    sb.write_string(",\"mars_audit_paths\":")
    write_json_str_array(sb, mars_audit_rep.paths)
    sb.write_string(",\"engines_checked\":")
    sb.write_string(if check_engines { "true" } else { "false" })
    sb.write_string(",\"engines_ok\":")
    sb.write_string(if engines_ok { "true" } else { "false" })
    sb.write_string(",\"frozen_builds_checked\":")
    sb.write_string(frozen_builds_checked.to_string())
    sb.write_string(",\"frozen_builds_ok\":")
    sb.write_string(if frozen_builds_ok { "true" } else { "false" })
    sb.write_string(",\"consumer_manifests_checked\":")
    sb.write_string(consumer_manifests_checked.to_string())
    sb.write_string(",\"consumer_manifests_ok\":")
    sb.write_string(if consumer_manifests_ok { "true" } else { "false" })
    let discovered_consumer_names : Array[String] = []
    for cu in consumer_usages {
      discovered_consumer_names.push(cu.0)
    }
    sb.write_string(",\"discovered_consumers\":")
    write_json_str_array(sb, discovered_consumer_names)
    sb.write_string(",\"discovered_used_silverfire_modules\":")
    write_json_str_array(sb, discovered_used_core)
    sb.write_string(",\"staged_prefix_checked\":")
    sb.write_string(if staged_prefix_checked { "true" } else { "false" })
    sb.write_string(",\"staged_prefix_ok\":")
    sb.write_string(if staged_prefix_ok { "true" } else { "false" })
    sb.write_string(",\"errors\":")
    write_json_str_array(sb, all_errors)
    sb.write_char('}')
    sb.to_string()
  } else {
    let lines : Array[String] = []
    lines.push(
      "check-packaging ok=" +
      all_ok.to_string() +
      " core_modules=" +
      core_results.length().to_string() +
      " transitive_modules=" +
      scanned_mod_count.to_string() +
      " mars_audit_count=" +
      mars_audit_rep.count.to_string() +
      " engines_checked=" +
      check_engines.to_string() +
      " frozen_builds=" +
      frozen_builds_checked.to_string() +
      " consumer_manifests=" +
      consumer_manifests_checked.to_string() +
      " staged_prefix=" +
      staged_prefix_checked.to_string(),
    )
    for e in all_errors {
      lines.push("  FAIL: " + e)
    }
    join_sep(lines, "\n")
  }
  (if all_ok { 0 } else { 1 }, out)
}

///|
/// Locate the native `selune_formal` binary (`QuintBackendPlugin` + `run_prove_all`
/// production entry point) cleanly via `--formal-bin`, `SELUNE_FORMAL_BIN`, or
/// walking up to the repository root (`W2-03`).
fn find_selune_formal_bin(explicit_bin : String, hint_path : String) -> String? {
  if explicit_bin.length() > 0 {
    let ok = @fs.is_file(explicit_bin) catch { _ => false }
    if ok {
      return Some(host_realpath(explicit_bin))
    }
    return None
  }
  let env_bin = host_getenv("SELUNE_FORMAL_BIN")
  if env_bin.length() > 0 {
    let ok = @fs.is_file(env_bin) catch { _ => false }
    if ok {
      return Some(host_realpath(env_bin))
    }
  }
  let seeds : Array[String] = []
  let argv = @env.args()
  if argv.length() > 0 {
    seeds.push(path_dirname(host_realpath(argv[0])))
  }
  seeds.push(host_realpath("."))
  if hint_path.length() > 0 {
    seeds.push(path_dirname(host_realpath(hint_path)))
  }
  let suffixes = [
    "/libs/formal_bridge/_build/native/release/build/cmd/selune_formal/selune_formal.exe",
    "/libs/formal_bridge/_build/native/debug/build/cmd/selune_formal/selune_formal.exe",
  ]
  for seed in seeds {
    let mut cur = seed
    for _ in 0..<10 {
      let base = if cur == "/" { "" } else { cur }
      for suf in suffixes {
        let cand = base + suf
        if (@fs.is_file(cand) catch { _ => false }) {
          return Some(host_realpath(cand))
        }
      }
      let parent = path_dirname(cur)
      if parent == cur {
        break
      }
      cur = parent
    }
  }
  None
}

///|
fn parse_nonneg_int_mars(s : String) -> Result[Int, String] {
  if s.length() == 0 {
    return Err("expected non-negative integer")
  }
  let mut acc = 0
  for ch in s {
    if ch < '0' || ch > '9' {
      return Err("invalid non-negative integer: " + s)
    }
    acc = acc * 10 + (ch.to_int() - 48)
  }
  Ok(acc)
}

///|
/// Unified Quint exercise wrapper for `mars1 check --exercise` (`W2-03` / `Q04-09`).
/// Validates every declared Quint block against `validate_q04_quint_config`,
/// executes `run_quint_exercise`, and audits complete block/invariant/mutant
/// coverage in the returned matrix so partial execution can NEVER report success.
fn run_unified_quint_exercise_checked(
  mod_dirs : Map[String, String],
  res : @checker.CheckResult,
  adapter_opts : Array[String],
  trace_dirs~ : Map[String, String] = Map([]),
  strict_mutants~ : Bool = false,
) -> Result[String, String] {
  let expected_blocks : Array[(String, Array[String], Array[String])] = []
  for rb in res.resolved_blocks {
    if rb.block.kind != "quint" {
      continue
    }
    let blk = rb.block
    let checks = block_names_for(blk, "checks")
    let model_file = match block_artifact_pin(blk, "file") {
      Some((p, _)) => p
      None => ""
    }
    let main_mod = block_one_scalar(blk, "module")
    let witness = block_one_scalar(blk, "witness")
    let wit_arr : Array[String] = if witness.length() > 0 { [witness] } else { [] }
    let mut_labels : Array[String] = []
    let mut_paths : Array[String] = []
    for mtoks in block_field_toks(blk, "mutant") {
      match parse_mutant_decl(mtoks) {
        Ok((mlabel, mpath, _, _, _)) => {
          mut_labels.push(mlabel)
          mut_paths.push(mpath)
        }
        Err(_) => ()
      }
    }
    if model_file.length() > 0 && main_mod.length() > 0 && checks.length() > 0 {
      let cfg : @checker.Q04QuintConfigSpec = {
        model_path: model_file,
        main_module: main_mod,
        invariants: checks,
        reachability_witnesses: wit_arr,
        mutant_paths: mut_paths,
        seed: 42,
        max_samples: 1000,
        max_steps: 20,
        strict_mutants: strict_mutants && mut_paths.length() > 0,
      }
      match @checker.validate_q04_quint_config(cfg, @checker.EvidenceLevel::L1) {
        Ok(_) => ()
        Err(e) => return Err("W2-03 unified Quint config invalid for " + rb.qualified_id + ": " + e)
      }
    }
    expected_blocks.push((rb.qualified_id, checks, mut_labels))
  }
  let frag = match
    run_quint_exercise(
      mod_dirs,
      res,
      adapter_opts,
      trace_dirs~,
      strict_mutants~,
    ) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  // Audit complete phase/item coverage of every declared Quint block, invariant, and mutant
  let parsed = @json.parse("{" + frag + "}", reject_duplicate_keys=true) catch {
    _ => return Err("W2-03: malformed exercise output JSON")
  }
  guard parsed is Object(root_m) else {
    return Err("W2-03: exercise output root must be a JSON object")
  }
  guard root_m.get("exercise") is Some(Object(ex_m)) else {
    return Err("W2-03: missing exercise object in output")
  }
  for blk_spec in expected_blocks {
    let (qid, checks, mut_labels) = blk_spec
    guard ex_m.get(qid) is Some(Object(bm)) else {
      return Err("W2-03: omitted Quint block " + qid + " from exercise output")
    }
    guard bm.get("matrix") is Some(Array(mat)) else {
      return Err("W2-03: missing matrix for Quint block " + qid)
    }
    for cname in checks {
      let mut orig_seen = false
      for entry in mat {
        if entry is Object(em) &&
          em.get("mutant") is Some(Null) &&
          em.get("invariant") is Some(String(inv)) &&
          inv == cname {
          orig_seen = true
          break
        }
      }
      if !orig_seen {
        return Err(
          "W2-03: partial Quint execution omitted invariant " +
          cname +
          " for block " +
          qid,
        )
      }
      for mlabel in mut_labels {
        let mut mut_seen = false
        for entry in mat {
          if entry is Object(em) &&
            em.get("mutant") is Some(String(ml)) &&
            ml == mlabel &&
            em.get("invariant") is Some(String(inv)) &&
            inv == cname {
            mut_seen = true
            break
          }
        }
        if !mut_seen {
          return Err(
            "W2-03: partial Quint execution omitted mutant " +
            mlabel +
            " invariant " +
            cname +
            " for block " +
            qid,
          )
        }
      }
    }
  }
  Ok(frag)
}

///|
fn mars_is_valid_nonzero_tree_oid(s : String) -> Bool {
  let n = s.length()
  if n != 40 && n != 64 {
    return false
  }
  let mut all_zero = true
  for i = 0; i < n; i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    let is_lower_hex = cu >= 0x61 && cu <= 0x66
    if !is_digit && !is_lower_hex {
      return false
    }
    if cu != 0x30 {
      all_zero = false
    }
  }
  !all_zero
}

///|
fn mars_strip_flag_prefix(arg : String, prefix : String) -> String? {
  if !arg.has_prefix(prefix) {
    return None
  }
  let sb = StringBuilder(capacity=arg.length() - prefix.length())
  for i = prefix.length(); i < arg.length(); i = i + 1 {
    sb.write_char(Int::unsafe_to_char(arg.code_unit_at(i).to_int()))
  }
  Some(sb.to_string())
}

///|
fn mars_parse_dirty_paths_csv(val : String) -> Array[String] {
  let trimmed = trim_str(val)
  if trimmed.length() == 0 || trimmed == "0" || trimmed == "none" {
    return []
  }
  let out : Array[String] = []
  let sb = StringBuilder()
  for i = 0; i < trimmed.length(); i = i + 1 {
    let cu = trimmed.code_unit_at(i).to_int()
    if cu == 0x2C {
      let item = trim_str(sb.to_string())
      sb.reset()
      if item.length() > 0 {
        out.push(item)
      }
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  let last = trim_str(sb.to_string())
  if last.length() > 0 {
    out.push(last)
  }
  out
}

///|
fn mars_sort_dedup_strings(items : Array[String]) -> Array[String] {
  let copy : Array[String] = []
  for x in items {
    copy.push(x)
  }
  copy.sort()
  let out : Array[String] = []
  for x in copy {
    if out.length() == 0 || out[out.length() - 1] != x {
      out.push(x)
    }
  }
  out
}

///|
fn mars_parse_porcelain_dirty_paths(stdout : String) -> Array[String] {
  let raw : Array[String] = []
  let line_sb = StringBuilder()
  let flush = fn() {
    let s = line_sb.to_string()
    line_sb.reset()
    let mut len = s.length()
    while len > 0 && s.code_unit_at(len - 1).to_int() == 0x0D {
      len = len - 1
    }
    if len == 0 {
      return
    }
    let path_sb = StringBuilder()
    let start = if len >= 4 { 3 } else { 0 }
    for i = start; i < len; i = i + 1 {
      path_sb.write_char(Int::unsafe_to_char(s.code_unit_at(i).to_int()))
    }
    let p = trim_str(path_sb.to_string())
    if p.length() > 0 {
      raw.push(p)
    }
  }
  for i = 0; i < stdout.length(); i = i + 1 {
    let cu = stdout.code_unit_at(i).to_int()
    if cu == 0x0A {
      flush()
    } else {
      line_sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  flush()
  mars_sort_dedup_strings(raw)
}

///|
fn mars_resolve_canonical_git_root(
  path : String,
  label : String,
) -> Result[String, String] {
  let trimmed = trim_str(path)
  if trimmed.length() == 0 {
    return Err("input-outside-git-repo: " + label + " path must be non-empty")
  }
  let rp = host_realpath(trimmed)
  let is_dir = @fs.is_dir(rp) catch { _ => false }
  let is_file = @fs.is_file(rp) catch { _ => false }
  if !is_dir && !is_file {
    return Err(
      "input-outside-git-repo: " + label + " '" + path + "' does not exist on disk",
    )
  }
  let dir = if is_dir { rp } else { path_dirname(rp) }
  let (rc, out_b, err_s) = run_capture(
    ["git", "-C", dir, "rev-parse", "--show-toplevel"],
    "",
    [],
  )
  if rc != 0 {
    return Err(
      "input-outside-git-repo: " +
      label +
      " '" +
      path +
      "' is outside any git repository: " +
      trim_str(err_s),
    )
  }
  let raw_root = trim_str(bytes_to_string_lossy(out_b))
  if raw_root.length() == 0 {
    return Err(
      "input-outside-git-repo: " +
      label +
      " '" +
      path +
      "' resolved empty git root",
    )
  }
  Ok(host_realpath(raw_root))
}

///|
/// Independently resolve canonical git top-level checkout root of `--model`,
/// EVERY `--mutant`, and optional `--repo` (`W2-17`), rejecting outside-git
/// inputs (`input-outside-git-repo`) and cross-repo overrides
/// (`unrelated-repo-root` / `cross-repo-input-rejected`) fail-closed.
fn mars_resolve_and_validate_prove_all_git_workspace(
  model_path : String,
  mutants : Array[String],
  repo_hint : String,
) -> Result[(String, String, Int, Array[String]), String] {
  let model_root = match mars_resolve_canonical_git_root(model_path, "--model") {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  for mp in mutants {
    let mut_root = match mars_resolve_canonical_git_root(mp, "--mutant") {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if mut_root != model_root {
      return Err(
        "cross-repo-input-rejected: --mutant '" +
        mp +
        "' resolves to git root '" +
        mut_root +
        "' != --model git root '" +
        model_root +
        "'",
      )
    }
  }
  let trimmed_repo = trim_str(repo_hint)
  if trimmed_repo.length() > 0 {
    let explicit_repo_root = match
      mars_resolve_canonical_git_root(trimmed_repo, "--repo") {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if explicit_repo_root != model_root {
      return Err(
        "unrelated-repo-root (cross-repo-input-rejected): --repo '" +
        trimmed_repo +
        "' resolves to git root '" +
        explicit_repo_root +
        "' != --model git root '" +
        model_root +
        "'",
      )
    }
  }
  mars_resolve_live_git_workspace(model_root)
}

///|
/// Resolve live git repository root, `HEAD^{tree}`, and `git status --porcelain`
/// directly from the target workspace (`W2-17`). Fails closed outside a git repo.
fn mars_resolve_live_git_workspace(
  path_hint : String,
) -> Result[(String, String, Int, Array[String]), String] {
  let cand_dirs : Array[String] = []
  let trimmed = trim_str(path_hint)
  if trimmed.length() == 0 {
    cand_dirs.push(".")
  } else {
    let rp = host_realpath(trimmed)
    let is_dir = @fs.is_dir(rp) catch { _ => false }
    if is_dir {
      cand_dirs.push(rp)
    } else {
      let parent = path_dirname(rp)
      if parent.length() > 0 {
        cand_dirs.push(parent)
      }
      cand_dirs.push(rp)
    }
  }
  let mut repo_root = ""
  let mut last_err = ""
  for dir in cand_dirs {
    let (rc, out_b, err_s) = run_capture(
      ["git", "-C", dir, "rev-parse", "--show-toplevel"],
      "",
      [],
    )
    if rc == 0 {
      let r = trim_str(bytes_to_string_lossy(out_b))
      if r.length() > 0 {
        repo_root = r
        break
      }
    } else {
      last_err = trim_str(err_s)
    }
  }
  if repo_root.length() == 0 {
    return Err(
      "cannot resolve live git repository for '" +
      path_hint +
      "': " +
      last_err,
    )
  }
  let (trc, tout_b, terr_s) = run_capture(
    ["git", "-C", repo_root, "rev-parse", "--verify", "--quiet", "HEAD^{tree}"],
    "",
    [],
  )
  if trc != 0 {
    return Err(
      "cannot resolve live git HEAD^{tree} in '" +
      repo_root +
      "': " +
      trim_str(terr_s),
    )
  }
  let tree_oid = trim_str(bytes_to_string_lossy(tout_b))
  if !mars_is_valid_nonzero_tree_oid(tree_oid) {
    return Err(
      "git rev-parse HEAD^{tree} returned invalid or placeholder tree OID '" +
      tree_oid +
      "'",
    )
  }
  let (src, sout_b, serr_s) = run_capture(
    ["git", "-C", repo_root, "status", "--porcelain"],
    "",
    [],
  )
  if src != 0 {
    return Err(
      "git status --porcelain failed in '" +
      repo_root +
      "': " +
      trim_str(serr_s),
    )
  }
  let dirty_paths = mars_parse_porcelain_dirty_paths(bytes_to_string_lossy(sout_b))
  Ok((repo_root, tree_oid, dirty_paths.length(), dirty_paths))
}

///|
/// Production `mars1 prove-all` subcommand (`W2-03` / `W2-17` / `Q04-04` / `Q04-09`).
/// Validates the unified seeded `Q04QuintConfigSpec`, resolves live git `HEAD^{tree}`
/// and `git status --porcelain` (rejecting placeholder trees and contradictory overrides),
/// executes the unified `QuintBackendPlugin::new` + `run_prove_all` native bridge
/// (`selune_formal prove-all`), and independently verifies the returned
/// `silverfire-coordinator-report/1` and `silverfire-evidence/2` receipt via
/// `@checker.evaluate_q04_gate`.
fn exec_prove_all(args : Array[String]) -> (Int32, String) {
  let mut model_path = ""
  let mut repo_hint = ""
  let mut main_module = ""
  let invariants : Array[String] = []
  let witnesses : Array[String] = []
  let mutants : Array[String] = []
  let mut seed_opt : Int? = None
  let mut max_samples = 1000
  let mut max_steps = 20
  let mut strict_mutants = true
  let mut quint_bin = "quint"
  let mut formal_bin = ""
  let mut tool_id = "quint-unified"
  let mut row = "Q04-09"
  let mut tree_override : String? = None
  let mut dirty_count_override : Int? = None
  let mut dirty_paths_override : Array[String]? = None
  let mut is_release_gate = true
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--model" && i + 1 < args.length() {
      model_path = args[i + 1]
      i = i + 2
    } else if a == "--repo" && i + 1 < args.length() {
      repo_hint = args[i + 1]
      i = i + 2
    } else if a == "--main" && i + 1 < args.length() {
      main_module = args[i + 1]
      i = i + 2
    } else if a == "--invariant" && i + 1 < args.length() {
      invariants.push(args[i + 1])
      i = i + 2
    } else if a == "--witness" && i + 1 < args.length() {
      witnesses.push(args[i + 1])
      i = i + 2
    } else if a == "--mutant" && i + 1 < args.length() {
      mutants.push(args[i + 1])
      i = i + 2
    } else if a == "--seed" && i + 1 < args.length() {
      match parse_nonneg_int_mars(args[i + 1]) {
        Ok(v) => seed_opt = Some(v)
        Err(e) => return (2, "error: --seed " + e)
      }
      i = i + 2
    } else if a == "--max-samples" && i + 1 < args.length() {
      match parse_nonneg_int_mars(args[i + 1]) {
        Ok(v) => max_samples = v
        Err(e) => return (2, "error: --max-samples " + e)
      }
      i = i + 2
    } else if a == "--max-steps" && i + 1 < args.length() {
      match parse_nonneg_int_mars(args[i + 1]) {
        Ok(v) => max_steps = v
        Err(e) => return (2, "error: --max-steps " + e)
      }
      i = i + 2
    } else if a == "--strict-mutants" {
      strict_mutants = true
      i = i + 1
    } else if a == "--no-strict-mutants" {
      strict_mutants = false
      i = i + 1
    } else if a == "--quint-bin" && i + 1 < args.length() {
      quint_bin = args[i + 1]
      i = i + 2
    } else if a == "--formal-bin" && i + 1 < args.length() {
      formal_bin = args[i + 1]
      i = i + 2
    } else if a == "--tool-id" && i + 1 < args.length() {
      tool_id = args[i + 1]
      i = i + 2
    } else if a == "--row" && i + 1 < args.length() {
      row = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_override = Some(args[i + 1])
      i = i + 2
    } else if mars_strip_flag_prefix(a, "--tree=") is Some(v) {
      tree_override = Some(v)
      i = i + 1
    } else if (a == "--dirty-count" || a == "--dirty") && i + 1 < args.length() {
      match parse_nonneg_int_mars(args[i + 1]) {
        Ok(v) => dirty_count_override = Some(v)
        Err(e) => return (2, "error: " + a + " " + e)
      }
      i = i + 2
    } else if mars_strip_flag_prefix(a, "--dirty-count=") is Some(v) {
      match parse_nonneg_int_mars(v) {
        Ok(n) => dirty_count_override = Some(n)
        Err(e) => return (2, "error: --dirty-count " + e)
      }
      i = i + 1
    } else if mars_strip_flag_prefix(a, "--dirty=") is Some(v) {
      match parse_nonneg_int_mars(v) {
        Ok(n) => dirty_count_override = Some(n)
        Err(e) => return (2, "error: --dirty " + e)
      }
      i = i + 1
    } else if a == "--dirty-path" && i + 1 < args.length() {
      let arr = match dirty_paths_override {
        Some(xs) => xs
        None => []
      }
      arr.push(args[i + 1])
      dirty_paths_override = Some(arr)
      i = i + 2
    } else if a == "--dirty-paths" && i + 1 < args.length() {
      let arr = match dirty_paths_override {
        Some(xs) => xs
        None => []
      }
      for p in mars_parse_dirty_paths_csv(args[i + 1]) {
        arr.push(p)
      }
      dirty_paths_override = Some(arr)
      i = i + 2
    } else if mars_strip_flag_prefix(a, "--dirty-paths=") is Some(v) {
      let arr = match dirty_paths_override {
        Some(xs) => xs
        None => []
      }
      for p in mars_parse_dirty_paths_csv(v) {
        arr.push(p)
      }
      dirty_paths_override = Some(arr)
      i = i + 1
    } else if a == "--release-gate" {
      is_release_gate = true
      i = i + 1
    } else if a == "--stage-gate" {
      is_release_gate = false
      i = i + 1
    } else if a == "--format" && i + 1 < args.length() {
      i = i + 2
    } else if a == "--json" {
      i = i + 1
    } else {
      return (2, "error: unsupported option '" + a + "' for subcommand 'prove-all'")
    }
  }
  let seed = match seed_opt {
    Some(s) => s
    None =>
      return (
        2,
        "error: W2-03 prove-all requires explicit deterministic --seed <N>",
      )
  }
  match tree_override {
    Some(t) =>
      if !mars_is_valid_nonzero_tree_oid(t) {
        return (
          2,
          "error: invalid or all-zero placeholder --tree OID '" +
          t +
          "' (W2-17)",
        )
      }
    None => ()
  }
  let cfg : @checker.Q04QuintConfigSpec = {
    model_path,
    main_module,
    invariants,
    reachability_witnesses: witnesses,
    mutant_paths: mutants,
    seed,
    max_samples,
    max_steps,
    strict_mutants,
  }
  match @checker.validate_q04_quint_config(cfg, @checker.EvidenceLevel::L1) {
    Ok(_) => ()
    Err(e) => return (2, "error: " + e)
  }
  // W2-17: Independently resolve canonical git root of --model, EVERY --mutant,
  // and optional --repo (rejecting cross-repo / outside-git inputs fail-closed)
  // BEFORE resolving live git HEAD^{tree} and git status --porcelain!
  let (repo_root, live_tree, live_dirty_count, live_dirty_paths) = match
    mars_resolve_and_validate_prove_all_git_workspace(
      model_path, mutants, repo_hint,
    ) {
    Ok(v) => v
    Err(e) => return (2, "error: W2-17 live git resolution failed: " + e)
  }
  match tree_override {
    Some(t) =>
      if t != live_tree {
        return (
          2,
          "error: tree-override-contradiction: --tree '" +
          t +
          "' contradicts live git HEAD^{tree} '" +
          live_tree +
          "' (W2-17)",
        )
      }
    None => ()
  }
  match dirty_count_override {
    Some(dc) =>
      if dc != live_dirty_count {
        return (
          2,
          "error: dirty-override-contradiction: --dirty/--dirty-count " +
          dc.to_string() +
          " contradicts live git dirty count " +
          live_dirty_count.to_string() +
          " (W2-17)",
        )
      }
    None => ()
  }
  match dirty_paths_override {
    Some(dp) => {
      let canon_ov = mars_sort_dedup_strings(dp)
      if canon_ov != live_dirty_paths {
        return (
          2,
          "error: dirty-override-contradiction: --dirty-path(s) contradict live git status --porcelain (W2-17)",
        )
      }
    }
    None => ()
  }
  let tree = live_tree
  let dirty_count = live_dirty_count
  let dirty_paths = live_dirty_paths
  let sf_bin = match find_selune_formal_bin(formal_bin, model_path) {
    Some(p) => p
    None =>
      return (
        1,
        "error: selune_formal binary not found (build libs/formal_bridge cmd/selune_formal or pass --formal-bin)",
      )
  }
  let argv : Array[String] = [
    sf_bin,
    "prove-all",
    "--repo",
    repo_root,
    "--model",
    model_path,
    "--main",
    main_module,
    "--seed",
    seed.to_string(),
    "--max-samples",
    max_samples.to_string(),
    "--max-steps",
    max_steps.to_string(),
    "--quint-bin",
    quint_bin,
    "--tool-id",
    tool_id,
    "--row",
    row,
    "--tree",
    tree,
    "--dirty-count",
    dirty_count.to_string(),
  ]
  for inv in invariants {
    argv.push("--invariant")
    argv.push(inv)
  }
  for wit in witnesses {
    argv.push("--witness")
    argv.push(wit)
  }
  for mp in mutants {
    argv.push("--mutant")
    argv.push(mp)
  }
  for dp in dirty_paths {
    argv.push("--dirty-path")
    argv.push(dp)
  }
  argv.push(if strict_mutants { "--strict-mutants" } else { "--no-strict-mutants" })
  argv.push(if is_release_gate { "--release-gate" } else { "--stage-gate" })
  let (rc, out_b, err_s) = run_capture(argv, "", [])
  let stdout_str = bytes_to_string_lossy(out_b).trim().to_owned()
  if stdout_str.length() == 0 {
    return (1, "error: selune_formal prove-all produced empty output: " + err_s)
  }
  // Independently verify the returned silverfire-coordinator-report/1 via MARS Q04 Gate
  let parsed = @json.parse(stdout_str, reject_duplicate_keys=true) catch {
    _ =>
      return (
        1,
        "error: selune_formal prove-all emitted non-JSON output: " + stdout_str,
      )
  }
  guard parsed is Object(rep_m) else {
    return (1, "error: prove-all output root must be a JSON object")
  }
  guard rep_m.get("schema") is Some(String(sch)) &&
    sch == "silverfire-coordinator-report/1" else {
    return (1, "error: unexpected prove-all report schema")
  }
  guard rep_m.get("entries") is Some(Array(ents)) && ents.length() == 1 else {
    return (1, "error: prove-all report missing single bound entry")
  }
  guard ents[0] is Object(ent_m) else {
    return (1, "error: prove-all entry must be a JSON object")
  }
  guard ent_m.get("receipt") is Some(Object(rec_m)) else {
    return (1, stdout_str)
  }
  let rec_schema = match rec_m.get("schema") {
    Some(String(s)) => s
    _ => ""
  }
  let rec_kind = match rec_m.get("kind") {
    Some(String(s)) =>
      @checker.parse_q04_receipt_kind(s).unwrap_or(@checker.Q04ReceiptKind::Gate)
    _ => @checker.Q04ReceiptKind::Gate
  }
  let rec_res = match rec_m.get("result") {
    Some(String(s)) => s
    _ => "unknown"
  }
  let rec_lvl = match rec_m.get("evidence_level") {
    Some(String("L0")) => @checker.EvidenceLevel::L0
    Some(String("L1")) => @checker.EvidenceLevel::L1
    Some(String("L2")) => @checker.EvidenceLevel::L2
    Some(String("L3")) => @checker.EvidenceLevel::L3
    _ => @checker.EvidenceLevel::L3
  }
  let rec_row = match rec_m.get("row") {
    Some(String(s)) => s
    _ => ""
  }
  let rec_backend = match rec_m.get("backend") {
    Some(String(s)) => s
    _ => ""
  }
  let rec_tree = match rec_m.get("tree") {
    Some(String(s)) => s
    _ => ""
  }
  let rec_sha = match rec_m.get("receipt_sha256") {
    Some(String(s)) => s
    _ => ""
  }
  let rec_dirty = match rec_m.get("dirty_count") {
    Some(Number(n, ..)) => n.to_int()
    _ => 0
  }
  let rec_dirty_paths : Array[String] = []
  match rec_m.get("dirty_paths") {
    Some(Array(arr)) =>
      for item in arr {
        if item is String(p) {
          rec_dirty_paths.push(p)
        }
      }
    _ => ()
  }
  let issuer_ok = match rec_m.get("issuer") {
    Some(Object(im)) => im.get("role") is Some(String("backend-lane"))
    _ => false
  }
  let plugin_clamped = match
    @checker.validate_and_clamp_q04_plugin({
      tool_id,
      backend: @checker.BackendKind::Quint,
      declared_max_level: Some(@checker.EvidenceLevel::L1),
      supports_exhaustive: false,
      supported_modes: ["simulation", "witness-reachability", "mutant-refutation"],
    }) {
    Ok(p) => p
    Err(e) => return (1, "error: " + e)
  }
  let rec_check = @checker.Q04BackendReceiptCheck::new(
    schema=rec_schema,
    kind=rec_kind,
    issuer_is_backend_lane=issuer_ok,
    row=rec_row,
    tool_id=rec_backend,
    receipt_id=rec_sha,
    backend=@checker.BackendKind::Quint,
    tree_sha=rec_tree,
    dirty_count=rec_dirty,
    dirty_paths=rec_dirty_paths,
    request_dirty_count=dirty_count,
    request_dirty_paths=dirty_paths,
    result_word_raw=rec_res,
    claimed_level=rec_lvl,
  )
  let gate_verdict = @checker.evaluate_q04_gate(
    tree,
    [(row, tool_id)],
    [(row, tool_id, @checker.Q04CoordinatorRowReport::HasReceipt(rec_check))],
    Map([(tool_id, plugin_clamped)]),
    is_release_gate,
  )
  if rc == 0 && gate_verdict.gate_passes {
    (0, stdout_str)
  } else {
    (1, stdout_str)
  }
}

///|
fn print_usage() -> Unit {
  println("mars1 — Native MoonBit MARS 1.0/1.1 CLI")
  println("Usage:")
  println(
    "  mars1 check <file> [--fresh] [--exercise] [--moonprove] [--strict-lattice] [--strict-trust-catalog] [--pack <pack.json>]... [--frozen <record>] [--adapter NAME=PATH] [--trace-dir ROW=DIR] [--gates DIR] [--format json]",
  )
  println(
    "  mars1 audit <file> [--fresh] [--complete] [--gates DIR] [--format json]",
  )
  println("  mars1 freeze <file> [--proof-module NAME]... -o <out.freeze.json>")
  println("  mars1 migrate --to 1.1 <file>...")
  println("  mars1 prove <file> [--fresh] [--gates DIR] [--format json]")
  println(
    "  mars1 prove-all --model <path> --main <mod> --invariant <inv>... [--witness <wit>...] [--mutant <path>...] --seed <N> [--max-samples <N>] [--max-steps <N>] [--row <id>] [--tree <sha>] [--quint-bin <bin>] [--formal-bin <bin>] [--strict-mutants|--no-strict-mutants] [--dirty-count <N>] [--stage-gate|--release-gate]",
  )
  println(
    "  mars1 derive-proof-policy --package <pkg_dir> [--prelude default|machine-int] [--output <policy.json>]",
  )
  println(
    "  mars1 prove-receipt --package <pkg_dir> [--prelude default|machine-int] [--output <receipt.json>] [--policy-out <policy.json>] [--dep-receipt <dep.json>]... [--target-dir <dir>]",
  )
  println(
    "  mars1 verify-proof-receipt --receipt <file.json> --policy <policy.json> [--package <pkg_dir>] [--dep-receipt <file.json>]... [--dep-policy <file.json>]... [--format json]",
  )
  println(
    "  mars1 emit-consumer-receipt <file.mars> --row <ROW_ID> [--base-receipt <path>] [--dep-receipt <ROW_ID>=<path>]... [--output <path>] [--tree <sha>] [--source-digest <hex>] [--fresh]",
  )
  println("  mars1 coverage <file> [--fresh] [--audit] [--gates DIR] [--json]")
  println("  mars1 status <file> [--fresh] [--audit] [--gates DIR] [--json]")
  println(
    "  mars1 emit-graph <file> [--fresh] [--audit] [--gates DIR] [-o <out>]",
  )
  println("  mars1 emit-lean <file> [--fresh] [-o <out>]")
  println(
    "  mars1 emit-lattice-tables [--kind skill|cag|json]",
  )
  println(
    "  mars1 check-lattice-drift --skill <skill.md> --cag <cag.md>",
  )
  println(
    "  mars1 validate-pack <pack.json> [--format json]",
  )
  println(
    "  mars1 check-packaging [--repo <dir>] [--engines] [--verify-builds|--verify-frozen-builds|--static-only|--no-verify-frozen-builds] [--target-dir <dir>] [--moon <exe>] [--consumer-manifest <path>]... [--staged-prefix <dir>] [--staged-digest <name>=<64-hex>]... [--format json]",
  )
  println(
    "  mars1 frozen-build --package <pkg_dir> [--toolchain-lock <path>] [--tree <oid>] [--target-dir <dir>] [--output <receipt.json>] [--format json|text]",
  )
  println(
    "  mars1 verify-frozen-builds (--toolchain-lock <path> | --toolchain-digest <digest>) --tree <oid> --receipt <file.json>... [--require-package <name>]... [--freeze-gate] [--format json|text]",
  )
  println(
    "  mars1 check-case-coverage <file.mars> [--evidence <verified_case_evidence.json>]... [--format json|text]",
  )
  println(
    "  mars1 check-bool-lowering-containment [--prelude default|machine-int] [--format json|text]",
  )
  println(
    "  mars1 inspect-ffi-manifest --manifest <ffi_contracts.json> [--repo-root <dir>] [--format json|text]",
  )
  println(
    "  mars1 check-ffi-contracts --manifest <ffi_contracts.json> (--source <file.mbt>... | --mars <file.mars>) [--repo-root <dir>] [--format json|text]",
  )
  println(
    "  mars1 discharge-foreign-contract --manifest <ffi_contracts.json> --contract <name> --source <file.mbt> (--artifact <file.jazz|.c> | --repo-root <dir>) --receipt <easycrypt_receipt.json> --expected-theorem <name> (--toolchain-lock <path> | --toolchain-digest <digest>) --tree <oid> --jasminc-sha256 <64-hex> [--source-digest <64-hex>] [--jasminc-version <ver>] [--target-arch <arch>] [--dirty-count <n>] [--format json|text]",
  )
  println(
    "  mars1 check-contract-ir (--row <row.json> [--callee <callee.json>]... [--body-digest <id=64hex>]... [--projected <goal.json>] [--require-translation-check] | --source <file.mbt|.jazz> --language <moonbit|jasmin> [--ffi-contracts <json>] [--emit-out <path>] | --check-release-adapters [--ffi-contracts <json>] | --check-control-plane --repo-root <dir> --module <rel_dir>...) [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]",
  )
  println(
    "  mars1 project-contract-goal (--row <row.json> | --source <file.mbt|.jazz> --language <moonbit|jasmin> [--symbol <name>] [--ffi-contracts <json>]) --backend <lean4|moon_prove|easycrypt|quint|veil|mars|cbmc> [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--output <goal.json>] [--format json|text]",
  )
  println(
    "  mars1 link-release (--input <graph.json> | --fixture <q11-26|q11-27|q11-28-pass|q11-28-mixed|q11-28-unlisted>) [--soundness-record <ledger.json>] [--verify-receipt <link_receipt.json>] [--output <link_receipt.json>] [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]",
  )
  println(
    "  mars1 check-soundness-record --ledger <ledger.json> [--prior <prior.json>] [--used-backend <name>]... [--receipt-out <receipt.json>] [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]",
  )
  println(
    "  mars1 run-ci-fault-suite [--suite all|planted-faults|forged-honest|cached-vs-fresh|module-isolation] [--expected-tsv <path>] [--modules <modules.json>] [--inject-unguarded <fault_id>] [--inject-poisoned-cache] [--repo-root <dir>] [--tree <oid>] [--dirty-count <n>] [--require-clean] [--format json|text]",
  )
  println(
    "  mars1 check-v1-freeze --min-req-set <file> --expected-min-set-sha256 <64-hex> --run-open <receipt.json> --expected-run-open-envelope <64-hex> --plan <file> --trusted-issuer <coordinator:id|backend:id>... [--trusted-receipt <req_id>=<path>=<64-hex>]... [--receipt-dir <dir> --expected-envelopes <trusted.tsv>] [--disabled-path <path_id>=<req_id>]... [--toolchain-lock <path>] [--repo-root <dir>] [--format json|text]",
  )
  println(
    "  mars1 check-v1-scope (--check-core-closure [--repo-root <dir>] [--core-dir <rel>]... | --clean-install --target <dir>... [--repo-root <dir>] | --check-crypto-pack-stages --pack <json> --run-open <file> --expected-run-open-envelope <64-hex> --stage-receipt <stage>=<file>=<64-hex>... --trusted-issuer <role:id>... | --check-noncrypto-stages --package <dir> ... | --check-stage5-ec --package <dir> --kernel-name <name> [--ec-spec <rel>]) [--format json|text]",
  )
  println(
    "  mars1 qa-suite [--manifest <json>] --trusted-receipt <path|tool:pos|neg=path[=64-hex]>... --trusted-issuer <role:id|id>... [--expected-envelope <64-hex|tool:pos|neg=64-hex>]... [--repo-root <dir>] [--run-ci-oracle] [--format json|text]",
  )
  println("  mars1 diff <base> <revised> [--fresh] [-o <out>]")
  println("  mars1 apply <base> <delta> [--fresh] [-o <out>]")
  println(
    "  mars1 self-test [--root <repo>] [--fixtures <json>] [--with-checklist]",
  )
  println(
    "  mars1 verify-checklist [checklist.toml] [--report <path>] [--drwatt <exe>]",
  )
  println(
    "  mars1 diffo SUMMARY.json    Import a Diffo campaign as derived evidence",
  )
  println("  mars1 verify-ears-vectors <corpus.json>    Check this Linux reader before pinning")
  println("  mars1 --version")
}

///|
fn print_version() -> Unit {
  println(
    "mars1 1.1.0 (native MoonBit MARS 1.0/1.1 CLI; impl-proof lanes: lean_bv_decide, llvm_ct_smt, cbmc, binsec_rel, cryptoline, saw)",
  )
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(2)
  }
  match args[1] {
    "check"
    | "audit"
    | "freeze"
    | "migrate"
    | "prove"
    | "prove-all"
    | "derive-proof-policy"
    | "diffo"
    | "prove-receipt"
    | "verify-proof-receipt"
    | "emit-consumer-receipt"
    | "coverage"
    | "status"
    | "emit-graph"
    | "emit-lean"
    | "emit-lattice-tables"
    | "check-lattice-drift"
    | "validate-pack"
    | "check-packaging"
    | "frozen-build"
    | "verify-frozen-builds"
    | "check-case-coverage"
    | "check-bool-lowering-containment"
    | "inspect-ffi-manifest"
    | "check-ffi-manifest"
    | "check-ffi-contracts"
    | "discharge-foreign-contract"
    | "discharge-ffi"
    | "check-ffi-discharge"
    | "check-contract-ir"
    | "project-contract-goal"
    | "link-release"
    | "check-soundness-record"
    | "run-ci-fault-suite"
    | "check-v1-freeze"
    | "check-v1-scope"
    | "qa-suite"
    | "diff"
    | "apply" => {
      let (code, out) = exec_mars_inproc(args)
      if out.length() > 0 {
        println(out)
      }
      if code != 0 {
        @env.exit(code)
      }
    }
    "verify-ears-vectors" => {
      guard args.length() == 3 else {
        print_usage()
        @env.exit(2)
      }
      match verify_ears_reader(args[2]) {
        Ok(receipt) => println(receipt.stringify())
        Err(e) => {
          println("error: " + e)
          @env.exit(1)
        }
      }
    }
    "self-test" => cmd_self_test(args)
    "verify-checklist" => cmd_verify_checklist(args)
    "--version" | "-V" | "version" => print_version()
    "--help" | "-h" | "help" => print_usage()
    other => {
      println("error: unknown subcommand '" + other + "'")
      print_usage()
      @env.exit(2)
    }
  }
}
