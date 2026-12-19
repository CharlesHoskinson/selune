///| Pure MoonBit 1.0 RC1 CLI for Selune Language & Library Adapter validation and discovery.
///
/// Subcommands:
///   adapter validate <file> [--json]
///   adapter validate-dir <dir> [--json]
///   adapter list <plugins-dir> [--json]
///   adapter resolve-ext <plugins-dir> <.ext> [--json]

///|
fn join_path(dir : String, name : String) -> String {
  if dir.length() == 0 || dir == "." {
    name
  } else if dir.has_suffix("/") {
    dir + name
  } else {
    dir + "/" + name
  }
}

///|
fn is_adapter_json_filename(name : String) -> Bool {
  name.has_suffix(".adapter.json")
}

///|
fn is_agent_adapter_json_filename(name : String) -> Bool {
  name == "adapter.json"
}

///|
fn has_flag(args : Array[String], flag : String) -> Bool {
  for i = 0; i < args.length(); i = i + 1 {
    if args[i] == flag {
      return true
    }
  }
  false
}

///|
fn positional_args(args : Array[String], start_idx : Int) -> Array[String] {
  let out : Array[String] = []
  for i = start_idx; i < args.length(); i = i + 1 {
    if !args[i].has_prefix("--") {
      out.push(args[i])
    }
  }
  out
}

///|
/// Collect all `*.adapter.json` and agent `adapter.json` manifests inside `dir`
/// (including `language-adapters/`, `library-adapters/`, and `<agent>/adapter.json`
/// subdirectories), returned in deterministic lexicographical order.
fn collect_adapter_files(dir : String) -> Result[Array[String], String] {
  let is_d = @fs.is_dir(dir) catch {
    _ => return Err("error: directory not found or unreadable: " + dir)
  }
  if !is_d {
    return Err("error: not a directory: " + dir)
  }

  let files : Array[String] = []
  let entries = @fs.read_dir(dir) catch {
    _ => return Err("error: failed to read directory: " + dir)
  }
  for i = 0; i < entries.length(); i = i + 1 {
    let name = entries[i]
    let full = join_path(dir, name)
    if is_adapter_json_filename(name) || is_agent_adapter_json_filename(name) {
      files.push(full)
    } else if name == "language-adapters" || name == "library-adapters" {
      let sub_is_dir = @fs.is_dir(full) catch { _ => false }
      if sub_is_dir {
        let sub_entries = @fs.read_dir(full) catch { _ => [] }
        for j = 0; j < sub_entries.length(); j = j + 1 {
          if is_adapter_json_filename(sub_entries[j]) {
            files.push(join_path(full, sub_entries[j]))
          }
        }
      }
    } else {
      let sub_is_dir = @fs.is_dir(full) catch { _ => false }
      if sub_is_dir {
        let agent_manifest = join_path(full, "adapter.json")
        let is_f = @fs.is_file(agent_manifest) catch { _ => false }
        if is_f {
          files.push(agent_manifest)
        }
      }
    }
  }
  files.sort_by(fn(a, b) { @src.lexical_compare_str(a, b) })
  Ok(files)
}

///|
fn format_report_human(rep : @src.ValidationReport) -> String {
  let buf = StringBuilder()
  if rep.ok {
    buf.write_string("PASS [")
    buf.write_string(rep.kind)
    buf.write_string("] ")
    buf.write_string(rep.adapter_id)
    buf.write_string(" (")
    buf.write_string(rep.path)
    buf.write_string(", ")
    buf.write_string(rep.digest)
    buf.write_string(")")
  } else {
    buf.write_string("FAIL [")
    buf.write_string(rep.kind)
    buf.write_string("] ")
    buf.write_string(rep.path)
    for i = 0; i < rep.errors.length(); i = i + 1 {
      let e = rep.errors[i]
      buf.write_string("\n  - [")
      buf.write_string(e.code)
      buf.write_string("] ")
      buf.write_string(e.field)
      buf.write_string(": ")
      buf.write_string(e.message)
    }
  }
  buf.to_string()
}

///|
fn cmd_validate(file_path : String, json_mode : Bool) -> Int {
  let raw = @fs.read_file_to_string(file_path) catch {
    _ => {
      println("error: cannot read file '" + file_path + "'")
      return 2
    }
  }
  let (rep, _) = @src.validate_adapter_json(file_path, raw)
  if json_mode {
    println(@src.report_to_json(rep))
  } else {
    println(format_report_human(rep))
  }
  if rep.ok { 0 } else { 1 }
}

///|
fn load_registry_from_dir(
  dir : String,
) -> Result[(@src.AdapterRegistry, Array[@src.ValidationReport], Int), String] {
  let files = match collect_adapter_files(dir) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  let reg = @src.AdapterRegistry::new()
  let reports : Array[@src.ValidationReport] = []
  let mut failures = 0
  for i = 0; i < files.length(); i = i + 1 {
    let f = files[i]
    let raw = @fs.read_file_to_string(f) catch {
      _ => {
        failures = failures + 1
        reports.push({
          ok: false,
          path: f,
          kind: "unknown",
          adapter_id: "",
          digest: "",
          errors: [
            {
              code: "IO_ERROR",
              field: "$",
              message: "cannot read file '" + f + "'",
            },
          ],
        })
        continue
      }
    }
    let (rep, opt) = @src.validate_adapter_json(f, raw)
    if !rep.ok {
      failures = failures + 1
      reports.push(rep)
    } else {
      match opt {
        Some(parsed) =>
          match reg.register_parsed(parsed) {
            Ok(_) => reports.push(rep)
            Err(dup_msg) => {
              failures = failures + 1
              reports.push({
                ok: false,
                path: rep.path,
                kind: rep.kind,
                adapter_id: rep.adapter_id,
                digest: rep.digest,
                errors: [
                  {
                    code: "DUPLICATE_ADAPTER_ID",
                    field: "adapter_id",
                    message: dup_msg,
                  },
                ],
              })
            }
          }
        None => {
          failures = failures + 1
          reports.push(rep)
        }
      }
    }
  }
  Ok((reg, reports, failures))
}

///|
fn cmd_validate_dir(dir : String, json_mode : Bool) -> Int {
  let (_, reports, failures) = match load_registry_from_dir(dir) {
    Ok(res) => res
    Err(msg) => {
      println(msg)
      return 2
    }
  }
  if reports.is_empty() {
    println(
      "error: no *.adapter.json or */adapter.json manifests found in '" +
      dir +
      "'",
    )
    return 1
  }
  let passed = reports.length() - failures
  if json_mode {
    let buf = StringBuilder()
    buf.write_string("{\"ok\":")
    buf.write_string(if failures == 0 { "true" } else { "false" })
    buf.write_string(",\"dir\":\"")
    buf.write_string(@src.escape_json(dir))
    buf.write_string("\",\"total\":")
    buf.write_string(reports.length().to_string())
    buf.write_string(",\"passed\":")
    buf.write_string(passed.to_string())
    buf.write_string(",\"failed\":")
    buf.write_string(failures.to_string())
    buf.write_string(",\"reports\":[")
    for i = 0; i < reports.length(); i = i + 1 {
      if i > 0 {
        buf.write_char(',')
      }
      buf.write_string(@src.report_to_json(reports[i]))
    }
    buf.write_string("]}")
    println(buf.to_string())
  } else {
    for i = 0; i < reports.length(); i = i + 1 {
      println(format_report_human(reports[i]))
    }
    println(
      "Summary (" +
      dir +
      "): total=" +
      reports.length().to_string() +
      ", passed=" +
      passed.to_string() +
      ", failed=" +
      failures.to_string(),
    )
  }
  if failures == 0 { 0 } else { 1 }
}

///|
fn cmd_list(plugins_dir : String, json_mode : Bool) -> Int {
  let (reg, _, failures) = match load_registry_from_dir(plugins_dir) {
    Ok(res) => res
    Err(msg) => {
      println(msg)
      return 2
    }
  }
  if failures > 0 {
    println(
      "error: " +
      failures.to_string() +
      " invalid adapter(s) in '" +
      plugins_dir +
      "'; run validate-dir for details",
    )
    return 1
  }
  if json_mode {
    println(reg.list_summary_json())
  } else {
    let langs = reg.languages.copy()
    langs.sort_by(fn(a, b) {
      @src.lexical_compare_str(a.adapter_id, b.adapter_id)
    })
    let libs = reg.libraries.copy()
    libs.sort_by(fn(a, b) {
      @src.lexical_compare_str(a.adapter_id, b.adapter_id)
    })
    println("Language Adapters (" + langs.length().to_string() + "):")
    for i = 0; i < langs.length(); i = i + 1 {
      let a = langs[i]
      println(
        "  - " +
        a.adapter_id +
        " | lang=" +
        a.language +
        " | tier=" +
        a.trust_tier.as_str() +
        " | exts=" +
        a.extensions.join(",") +
        " | lsp=" +
        a.lsp_command,
      )
    }
    println("Library Adapters (" + libs.length().to_string() + "):")
    for i = 0; i < libs.length(); i = i + 1 {
      let b = libs[i]
      println(
        "  - " +
        b.adapter_id +
        " | lib=" +
        b.library +
        "@" +
        b.library_version_pin +
        " | kind=" +
        b.source_kind +
        " | gate=false | filter=true",
      )
    }
    let ags = reg.agents.copy()
    ags.sort_by(fn(a, b) {
      @src.lexical_compare_str(a.adapter_id, b.adapter_id)
    })
    println("Agent Adapters (" + ags.length().to_string() + "):")
    for i = 0; i < ags.length(); i = i + 1 {
      let g = ags[i]
      println(
        "  - " +
        g.adapter_id +
        " | cli=" +
        g.cli +
        " | vendor=" +
        g.vendor +
        " | mcp=" +
        g.mcp_server_name +
        " (" +
        g.mcp_mode +
        ")",
      )
    }
  }
  0
}

///|
fn cmd_resolve_ext(
  plugins_dir : String,
  ext_raw : String,
  json_mode : Bool,
) -> Int {
  let (reg, _, failures) = match load_registry_from_dir(plugins_dir) {
    Ok(res) => res
    Err(msg) => {
      println(msg)
      return 2
    }
  }
  if failures > 0 {
    println(
      "error: " +
      failures.to_string() +
      " invalid adapter(s) in '" +
      plugins_dir +
      "'",
    )
    return 1
  }
  let ext = @src.normalize_extension(ext_raw)
  let matches = reg.resolve_extension(ext)
  if json_mode {
    let buf = StringBuilder()
    buf.write_string("{\"extension\":\"")
    buf.write_string(@src.escape_json(ext))
    buf.write_string("\",\"matched\":")
    buf.write_string(if matches.is_empty() { "false" } else { "true" })
    buf.write_string(",\"adapters\":[")
    for i = 0; i < matches.length(); i = i + 1 {
      if i > 0 {
        buf.write_char(',')
      }
      buf.write_string(@src.language_adapter_to_json(matches[i]))
    }
    buf.write_string("]}")
    println(buf.to_string())
  } else if matches.is_empty() {
    println("No language adapter registered for extension '" + ext + "'")
  } else {
    for i = 0; i < matches.length(); i = i + 1 {
      let a = matches[i]
      println(
        ext +
        " -> " +
        a.adapter_id +
        " (" +
        a.language +
        ", " +
        a.trust_tier.as_str() +
        ", lsp=" +
        a.lsp_command +
        ", id=" +
        a.identity_mapping.logical_def_id_scheme +
        ")",
      )
    }
  }
  if matches.is_empty() { 1 } else { 0 }
}

///|
fn cmd_check_json(file_path : String) -> Int {
  let raw = @fs.read_file_to_string(file_path) catch {
    _ => {
      println("error: cannot read file '" + file_path + "'")
      return 2
    }
  }
  let _ = @json.parse(raw) catch {
    err => {
      println("FAIL [json] " + file_path + ": " + err.to_string())
      return 1
    }
  }
  println("PASS [json] " + file_path)
  0
}

///|
fn print_usage() -> Unit {
  println("selune-adapter — Native MoonBit 1.0 RC1 Language & Library Adapter Validator")
  println("Usage:")
  println("  adapter validate <file> [--json]")
  println("  adapter validate-dir <dir> [--json]")
  println("  adapter list <plugins-dir> [--json]")
  println("  adapter resolve-ext <plugins-dir> <.ext> [--json]")
  println("  adapter run-checks <manifest.json> --repo <dir> [--timeout-s N] [--no-bwrap] [--json]")
  println("  adapter check-json <file>")
  println("  adapter check-dbos-boundary <repo-root> [--json]")
}

///|
fn cmd_check_dbos_boundary(repo_root : String, json_mode : Bool) -> Int {
  let adapter_mod_path = join_path(
    repo_root,
    @src.CANONICAL_DBOS_ADAPTER_REL_PATH + "/moon.mod",
  )
  let adapter_mod = @fs.read_file_to_string(adapter_mod_path) catch { _ => "" }
  let core_paths : Array[String] = [
    "libs/evidence/moon.mod",
    "libs/evidence/moon.pkg",
    "libs/coordinator/moon.mod",
    "libs/coordinator/moon.pkg",
    "libs/runtime/moon.mod",
    "libs/runtime/moon.pkg",
    "libs/runtime/replay_verifier.mbt",
    "libs/mars/moon.mod",
  ]
  let core_files : Array[(String, String)] = []
  for rel in core_paths {
    let full = join_path(repo_root, rel)
    let exists = @fs.is_file(full) catch { _ => false }
    if exists {
      let txt = @fs.read_file_to_string(full) catch { _ => "" }
      core_files.push((rel, txt))
    }
  }
  let rep = @src.verify_dbos_packaging_boundary(
    @src.CANONICAL_DBOS_ADAPTER_REL_PATH,
    adapter_mod,
    core_files,
  )
  if json_mode {
    let sb = StringBuilder()
    sb.write_string("{\"ok\":")
    sb.write_string(if rep.ok { "true" } else { "false" })
    sb.write_string(",\"result\":\"")
    sb.write_string(if rep.ok { "passed" } else { "failed" })
    sb.write_string("\",\"adapter_path\":\"")
    sb.write_string(@src.escape_json(rep.adapter_path))
    sb.write_string("\",\"violations\":[")
    for i = 0; i < rep.violations.length(); i = i + 1 {
      if i > 0 {
        sb.write_char(',')
      }
      sb.write_char('"')
      sb.write_string(@src.escape_json(rep.violations[i]))
      sb.write_char('"')
    }
    sb.write_string("]}")
    println(sb.to_string())
  } else if rep.ok {
    println("DBOS BOUNDARY passed: " + rep.adapter_path)
  } else {
    println("DBOS BOUNDARY failed:")
    for v in rep.violations {
      println("  - " + v)
    }
  }
  if rep.ok { 0 } else { 1 }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    print_usage()
    @env.exit(2)
  }
  let json_mode = has_flag(args, "--json")
  let pos = positional_args(args, 2)
  let code = match args[1] {
    "validate" =>
      if pos.length() < 1 {
        println("error: validate requires <file>")
        2
      } else {
        cmd_validate(pos[0], json_mode)
      }
    "validate-dir" =>
      if pos.length() < 1 {
        println("error: validate-dir requires <dir>")
        2
      } else {
        cmd_validate_dir(pos[0], json_mode)
      }
    "list" =>
      if pos.length() < 1 {
        println("error: list requires <plugins-dir>")
        2
      } else {
        cmd_list(pos[0], json_mode)
      }
    "resolve-ext" =>
      if pos.length() < 2 {
        println("error: resolve-ext requires <plugins-dir> <.ext>")
        2
      } else {
        cmd_resolve_ext(pos[0], pos[1], json_mode)
      }
    "run-checks" => cmd_run_checks(args, json_mode)
    "check-json" =>
      if pos.length() < 1 {
        println("error: check-json requires <file>")
        2
      } else {
        cmd_check_json(pos[0])
      }
    "check-dbos-boundary" =>
      if pos.length() < 1 {
        println("error: check-dbos-boundary requires <repo-root>")
        2
      } else {
        cmd_check_dbos_boundary(pos[0], json_mode)
      }
    "-h" | "--help" | "help" => {
      print_usage()
      0
    }
    other => {
      println("error: unknown subcommand '" + other + "'")
      print_usage()
      2
    }
  }
  if code != 0 {
    @env.exit(code)
  }
}
