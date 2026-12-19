///|
/// Silverfire v1.0.0 Core Packaging, Decoupling, and Repository Layout Verifiers
/// (`Q06-01`..`Q06-07`, `Q10-07`, `OWNER-2026-12-19`).
///
/// Every core admission predicate delegates directly to the dual-prelude
/// `moon prove` kernel (`hoskinson/agentic_mars/src/checker/proofs`), and every
/// kernel return value governs the accept/reject verdict (WD-SF-007, WD-SF-008).

///|
/// Canonical Silverfire core module names under Selune `libs/` (`OWNER-2026-12-19`).
pub fn default_silverfire_core_module_names() -> Array[String] {
  [
    "hoskinson/agentic_mars",
    "hoskinson/agentic_evidence",
    "hoskinson/agentic_identity",
    "hoskinson/agentic_toolchain",
    "hoskinson/formal_bridge",
    "hoskinson/selune_coordinator",
    "hoskinson/agentic_cells",
  ]
}

///|
/// Canonical Silverfire core module directories under Selune `libs/`.
pub fn default_silverfire_core_dirs() -> Array[String] {
  [
    "libs/mars",
    "libs/evidence",
    "libs/identity",
    "libs/toolchain",
    "libs/formal_bridge",
    "libs/coordinator",
    "libs/cells",
  ]
}

///|
/// Parsed summary of a MoonBit `moon.mod` DSL manifest.
#derive(Eq, @debug.Debug)
pub(all) struct MoonModManifestSummary {
  rel_dir : String
  name : String
  version : String
  license : String
  imports : Array[String]
  raw_imports : Array[String]
}

///|
/// Strip `//` line comments outside string literals from a MoonBit manifest line.
fn pkg_strip_line_comment(line : String) -> String {
  let sb = StringBuilder()
  let mut in_str = false
  let mut esc = false
  let n = line.length()
  let mut i = 0
  while i < n {
    let cu = line.code_unit_at(i).to_int()
    if in_str {
      sb.write_char(Int::unsafe_to_char(cu))
      if esc {
        esc = false
      } else if cu == 0x5C {
        esc = true
      } else if cu == 0x22 {
        in_str = false
      }
      i = i + 1
    } else if cu == 0x22 {
      in_str = true
      sb.write_char('"')
      i = i + 1
    } else if cu == 0x2F && i + 1 < n && line.code_unit_at(i + 1).to_int() == 0x2F {
      break
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
      i = i + 1
    }
  }
  sb.to_string()
}

///|
/// Extract all double-quoted string literals from a single cleaned manifest line.
fn pkg_extract_quoted_strings(line : String) -> Array[String] {
  let out : Array[String] = []
  let n = line.length()
  let mut i = 0
  while i < n {
    if line.code_unit_at(i).to_int() == 0x22 {
      let sb = StringBuilder()
      i = i + 1
      let mut esc = false
      while i < n {
        let cu = line.code_unit_at(i).to_int()
        if esc {
          sb.write_char(Int::unsafe_to_char(cu))
          esc = false
          i = i + 1
        } else if cu == 0x5C {
          esc = true
          i = i + 1
        } else if cu == 0x22 {
          i = i + 1
          break
        } else {
          sb.write_char(Int::unsafe_to_char(cu))
          i = i + 1
        }
      }
      out.push(sb.to_string())
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn pkg_strip_version_suffix(raw_imp : String) -> String {
  for i = 0; i < raw_imp.length(); i = i + 1 {
    if raw_imp.code_unit_at(i).to_int() == 0x40 {
      return raw_imp[0:i].to_owned()
    }
  }
  raw_imp
}

///|
fn pkg_split_lines(src : String) -> Array[String] {
  let out : Array[String] = []
  let sb = StringBuilder()
  for i = 0; i < src.length(); i = i + 1 {
    let cu = src.code_unit_at(i).to_int()
    if cu == 0x0A {
      out.push(sb.to_string())
      sb.reset()
    } else if cu != 0x0D {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  out.push(sb.to_string())
  out
}

///|
/// Parse a MoonBit `moon.mod` DSL manifest into name, version, license, and imports.
pub fn parse_moon_mod_manifest(
  rel_dir : String,
  content : String,
) -> MoonModManifestSummary {
  let mut name = ""
  let mut version = ""
  let mut license = ""
  let imports : Array[String] = []
  let raw_imports : Array[String] = []
  let mut in_import_block = false
  for raw_line in pkg_split_lines(content) {
    let line = pkg_strip_line_comment(raw_line).trim().to_owned()
    if line == "" {
      continue
    }
    if in_import_block {
      let qs = pkg_extract_quoted_strings(line)
      for q in qs {
        raw_imports.push(q)
        imports.push(pkg_strip_version_suffix(q))
      }
      if line.contains("}") {
        in_import_block = false
      }
      continue
    }
    if line.has_prefix("name") && line.contains("=") {
      let qs = pkg_extract_quoted_strings(line)
      if !qs.is_empty() {
        name = qs[0]
      }
    } else if line.has_prefix("version") && line.contains("=") {
      let qs = pkg_extract_quoted_strings(line)
      if !qs.is_empty() {
        version = qs[0]
      }
    } else if line.has_prefix("license") && line.contains("=") {
      let qs = pkg_extract_quoted_strings(line)
      if !qs.is_empty() {
        license = qs[0]
      }
    } else if line.has_prefix("import") && line.contains("{") {
      let qs = pkg_extract_quoted_strings(line)
      for q in qs {
        raw_imports.push(q)
        imports.push(pkg_strip_version_suffix(q))
      }
      if !line.contains("}") {
        in_import_block = true
      }
    }
  }
  { rel_dir, name, version, license, imports, raw_imports }
}

///|
/// Parse all imported package paths from a MoonBit `moon.pkg` DSL manifest
/// (including `for "test"` and `for "wbtest"` import blocks).
pub fn parse_moon_pkg_imports(content : String) -> Array[String] {
  let imports : Array[String] = []
  let mut in_import_block = false
  for raw_line in pkg_split_lines(content) {
    let line = pkg_strip_line_comment(raw_line).trim().to_owned()
    if line == "" {
      continue
    }
    if in_import_block {
      if line.contains("}") {
        // Only capture strings before `}` so trailing `for "test"` is excluded.
        let mut prefix = line
        for i = 0; i < line.length(); i = i + 1 {
          if line.code_unit_at(i).to_int() == 0x7D {
            prefix = line[0:i].to_owned()
            break
          }
        }
        for q in pkg_extract_quoted_strings(prefix) {
          imports.push(pkg_strip_version_suffix(q))
        }
        in_import_block = false
      } else {
        for q in pkg_extract_quoted_strings(line) {
          imports.push(pkg_strip_version_suffix(q))
        }
      }
      continue
    }
    if line.has_prefix("import") && line.contains("{") {
      let mut inside = line
      if line.contains("}") {
        for i = 0; i < line.length(); i = i + 1 {
          if line.code_unit_at(i).to_int() == 0x7D {
            inside = line[0:i].to_owned()
            break
          }
        }
        for q in pkg_extract_quoted_strings(inside) {
          imports.push(pkg_strip_version_suffix(q))
        }
      } else {
        for q in pkg_extract_quoted_strings(inside) {
          imports.push(pkg_strip_version_suffix(q))
        }
        in_import_block = true
      }
    }
  }
  imports
}

///|
/// Parse all member paths from a MoonBit `moon.work` workspace manifest.
pub fn parse_moon_work_members(content : String) -> Array[String] {
  let members : Array[String] = []
  let mut in_members = false
  for raw_line in pkg_split_lines(content) {
    let line = pkg_strip_line_comment(raw_line).trim().to_owned()
    if line == "" {
      continue
    }
    if in_members {
      for q in pkg_extract_quoted_strings(line) {
        members.push(q)
      }
      if line.contains("]") {
        in_members = false
      }
      continue
    }
    if line.has_prefix("members") && line.contains("[") {
      for q in pkg_extract_quoted_strings(line) {
        members.push(q)
      }
      if !line.contains("]") {
        in_members = true
      }
    }
  }
  members
}

///|
/// Boundary classification for a dependency import scanned from a core manifest.
#derive(Eq, @debug.Debug)
pub(all) enum ImportBoundaryClass {
  CoreAllowed
  ForbiddenCrypto
  ForbiddenCardano
  ForbiddenDomainPack
  ForbiddenConsumer
}

///|
fn pkg_matches_module_or_subpkg(imp : String, mod_name : String) -> Bool {
  imp == mod_name || imp.has_prefix(mod_name + "/")
}

///|
fn pkg_is_stdlib_import(imp : String) -> Bool {
  imp.has_prefix("moonbitlang/")
}

///|
fn pkg_looks_like_crypto_dep(imp : String) -> Bool {
  if pkg_is_stdlib_import(imp) {
    return false
  }
  imp.contains("crypto")
}

///|
fn pkg_looks_like_cardano_dep(imp : String) -> Bool {
  if pkg_is_stdlib_import(imp) {
    return false
  }
  imp.contains("cardano")
}

///|
fn pkg_looks_like_protocol_vocab_dep(imp : String) -> Bool {
  if pkg_is_stdlib_import(imp) {
    return false
  }
  imp.contains("protocol_vocab")
}

///|
/// Resolve a relative member path (e.g. from `moon.work`) against a repo-relative
/// base directory (e.g. `"libs/mars"` + `"../../vendor/moonbitlang_x"` ->
/// `"vendor/moonbitlang_x"`).
pub fn pkg_resolve_rel_dir(base_rel_dir : String, rel_target : String) -> String {
  let parts : Array[String] = []
  let seed = if rel_target.has_prefix("/") { "" } else { base_rel_dir }
  if seed != "" && seed != "." {
    for seg in seed.split("/") {
      let s = seg.to_owned()
      if s == "" || s == "." {
        continue
      } else if s == ".." {
        if !parts.is_empty() {
          ignore(parts.pop())
        }
      } else {
        parts.push(s)
      }
    }
  }
  for seg in rel_target.split("/") {
    let s = seg.to_owned()
    if s == "" || s == "." {
      continue
    } else if s == ".." {
      if !parts.is_empty() {
        ignore(parts.pop())
      }
    } else {
      parts.push(s)
    }
  }
  parts.join("/")
}

///|
fn pkg_looks_like_domain_pack_dep(
  imp : String,
  known_domain_packs : Array[String],
) -> Bool {
  if pkg_is_stdlib_import(imp) {
    return false
  }
  for dp in known_domain_packs {
    if pkg_matches_module_or_subpkg(imp, dp) {
      return true
    }
  }
  imp.contains("domain_pack") ||
  imp.contains("domain-pack") ||
  imp.contains("silverfire_ct") ||
  imp.contains("silverfire_mt") ||
  imp.contains("silverfire_cat")
}

///|
/// Classify an import declaration against the Silverfire core import boundary
/// (`Q06-02`, `Q06-06`). Official `moonbitlang/*` stdlib/x packages and
/// core-to-core imports are allowed; crypto, cardano, domain packs, and Selune
/// consumer packages outside the core are forbidden.
pub fn classify_core_import(
  imp : String,
  known_core : Array[String],
  known_domain_packs : Array[String],
) -> ImportBoundaryClass {
  if pkg_is_stdlib_import(imp) {
    return CoreAllowed
  }
  for c in known_core {
    if pkg_matches_module_or_subpkg(imp, c) {
      return CoreAllowed
    }
  }
  if pkg_looks_like_crypto_dep(imp) {
    return ForbiddenCrypto
  }
  if pkg_looks_like_cardano_dep(imp) {
    return ForbiddenCardano
  }
  if pkg_looks_like_domain_pack_dep(imp, known_domain_packs) {
    return ForbiddenDomainPack
  }
  ForbiddenConsumer
}

///|
/// Input bundle for auditing a Silverfire core module under `libs/`
/// (`Q06-01`, `Q06-02`, `Q06-06`).
#derive(Eq, @debug.Debug)
pub(all) struct CoreModulePackageInput {
  rel_dir : String
  moon_mod_content : String
  moon_pkg_contents : Array[String]
  repo_license_text : String
}

///|
/// Audit verdict for one Silverfire core module (`Q06-01`, `Q06-02`, `Q06-06`).
#derive(Eq, @debug.Debug)
pub(all) struct CorePackageAuditResult {
  rel_dir : String
  module_name : String
  version : String
  license : String
  in_libs_dir : Bool
  license_is_apache2 : Bool
  crypto_imports : Array[String]
  cardano_imports : Array[String]
  domain_pack_imports : Array[String]
  consumer_imports : Array[String]
  ok : Bool
  errors : Array[String]
}

///|
fn pkg_is_under_libs_dir(rel_dir : String) -> Bool {
  let mut norm = rel_dir.trim().to_owned()
  while norm.has_prefix("./") {
    norm = norm[2:].to_owned()
  }
  if !norm.has_prefix("libs/") || norm.length() <= 5 {
    return false
  }
  if norm.contains("..") || norm.has_prefix("/") {
    return false
  }
  true
}

///|
fn pkg_repo_license_is_apache2(repo_license_text : String) -> Bool {
  repo_license_text.contains("Apache License") &&
  repo_license_text.contains("Version 2.0")
}

///|
/// Audit one Silverfire core module for `Q06-01` (under Selune `libs/` + Apache-2.0),
/// `Q06-02` (zero crypto, cardano, or Selune consumer imports), and `Q06-06`
/// (zero domain-pack imports). Decision governed by `@proofs.core_module_imports_admissible`.
pub fn audit_core_module_packaging(
  input : CoreModulePackageInput,
  known_core? : Array[String] = default_silverfire_core_module_names(),
  known_domain_packs? : Array[String] = [],
) -> CorePackageAuditResult {
  let summary = parse_moon_mod_manifest(input.rel_dir, input.moon_mod_content)
  let in_libs_dir = pkg_is_under_libs_dir(input.rel_dir)
  let license_is_apache2 = summary.license == "Apache-2.0" &&
    pkg_repo_license_is_apache2(input.repo_license_text)
  let all_imports : Array[String] = []
  for imp in summary.imports {
    all_imports.push(imp)
  }
  for pkg_txt in input.moon_pkg_contents {
    for imp in parse_moon_pkg_imports(pkg_txt) {
      all_imports.push(imp)
    }
  }
  // Register the module's own name as core-allowed for internal subpackage imports.
  let effective_core = known_core.copy()
  if summary.name != "" && !effective_core.contains(summary.name) {
    effective_core.push(summary.name)
  }
  let crypto_imports : Array[String] = []
  let cardano_imports : Array[String] = []
  let domain_pack_imports : Array[String] = []
  let consumer_imports : Array[String] = []
  for imp in all_imports {
    match classify_core_import(imp, effective_core, known_domain_packs) {
      CoreAllowed => ()
      ForbiddenCrypto =>
        if !crypto_imports.contains(imp) {
          crypto_imports.push(imp)
        }
      ForbiddenCardano =>
        if !cardano_imports.contains(imp) {
          cardano_imports.push(imp)
        }
      ForbiddenDomainPack =>
        if !domain_pack_imports.contains(imp) {
          domain_pack_imports.push(imp)
        }
      ForbiddenConsumer =>
        if !consumer_imports.contains(imp) {
          consumer_imports.push(imp)
        }
    }
  }
  let has_crypto = !crypto_imports.is_empty()
  let has_cardano = !cardano_imports.is_empty()
  let has_domain_pack = !domain_pack_imports.is_empty()
  let has_consumer = !consumer_imports.is_empty()
  let ok = @proofs.core_module_imports_admissible(
    in_libs_dir, license_is_apache2, has_crypto, has_cardano, has_domain_pack, has_consumer,
  )
  let errors : Array[String] = []
  if !in_libs_dir {
    errors.push(
      "Q06-01: core module '" +
      input.rel_dir +
      "' is outside Selune libs/ layout",
    )
  }
  if !license_is_apache2 {
    errors.push(
      "Q06-01: core module '" +
      input.rel_dir +
      "' license '" +
      summary.license +
      "' or repository LICENSE does not match Apache-2.0",
    )
  }
  if has_crypto {
    errors.push(
      "Q06-02: core module '" +
      input.rel_dir +
      "' imports forbidden crypto package(s): " +
      crypto_imports.join(", "),
    )
  }
  if has_cardano {
    errors.push(
      "Q06-02: core module '" +
      input.rel_dir +
      "' imports forbidden cardano package(s): " +
      cardano_imports.join(", "),
    )
  }
  if has_domain_pack {
    errors.push(
      "Q06-06: core module '" +
      input.rel_dir +
      "' depends on forbidden domain pack(s): " +
      domain_pack_imports.join(", "),
    )
  }
  if has_consumer {
    errors.push(
      "Q06-02: core module '" +
      input.rel_dir +
      "' imports forbidden Selune consumer package(s): " +
      consumer_imports.join(", "),
    )
  }
  {
    rel_dir: input.rel_dir,
    module_name: summary.name,
    version: summary.version,
    license: summary.license,
    in_libs_dir,
    license_is_apache2,
    crypto_imports,
    cardano_imports,
    domain_pack_imports,
    consumer_imports,
    ok,
    errors,
  }
}

///|
/// Transitive dependency graph check for `Q06-06`: verifies NO Silverfire core
/// module directly or transitively depends on any domain pack.
#derive(Eq, @debug.Debug)
pub(all) struct CoreTransitivePackReport {
  ok : Bool
  violation_paths : Array[String]
}

///|
pub fn audit_core_transitive_pack_independence(
  core_roots : Array[String],
  dep_graph : Map[String, Array[String]],
  known_domain_packs : Array[String],
) -> CoreTransitivePackReport {
  let violation_paths : Array[String] = []
  for root in core_roots {
    let visited : Map[String, Bool] = Map([])
    let queue : Array[(String, String)] = [(root, root)]
    visited[root] = true
    let mut head = 0
    while head < queue.length() {
      let (cur, trace) = queue[head]
      head = head + 1
      let deps = dep_graph.get(cur).unwrap_or([])
      for dep in deps {
        let next_trace = trace + " -> " + dep
        if pkg_looks_like_domain_pack_dep(dep, known_domain_packs) {
          violation_paths.push(
            "Q06-06: transitive core dependency on domain pack: " + next_trace,
          )
        } else if !visited.contains(dep) {
          visited[dep] = true
          queue.push((dep, next_trace))
        }
      }
    }
  }
  let has_pack_dep = !violation_paths.is_empty()
  let ok = @proofs.core_module_imports_admissible(
    true, true, false, false, has_pack_dep, false,
  )
  { ok, violation_paths }
}

///|
/// Full transitive dependency boundary report for Silverfire core modules
/// (`Q06-02` + `Q06-06`), rejecting transitive crypto, cardano, domain-pack,
/// and non-core Selune consumer imports.
#derive(Eq, @debug.Debug)
pub(all) struct CoreTransitiveBoundaryReport {
  ok : Bool
  has_crypto : Bool
  has_cardano : Bool
  has_domain_pack : Bool
  has_consumer : Bool
  violations : Array[String]
}

///|
/// Traverse the actual `libs/` module dependency graph from all Silverfire core
/// roots (`Q06-02`, `Q06-06`). Governed directly by `@proofs.core_module_imports_admissible`.
pub fn audit_core_transitive_imports(
  core_roots : Array[String],
  dep_graph : Map[String, Array[String]],
  known_core? : Array[String] = default_silverfire_core_module_names(),
  known_domain_packs? : Array[String] = [],
) -> CoreTransitiveBoundaryReport {
  let effective_core = known_core.copy()
  for root in core_roots {
    if root != "" && !effective_core.contains(root) {
      effective_core.push(root)
    }
  }
  let violations : Array[String] = []
  let mut has_crypto = false
  let mut has_cardano = false
  let mut has_domain_pack = false
  let mut has_consumer = false
  for root in core_roots {
    let visited : Map[String, Bool] = Map([])
    let queue : Array[(String, String)] = [(root, root)]
    visited[root] = true
    let mut head = 0
    while head < queue.length() {
      let (cur, trace) = queue[head]
      head = head + 1
      let deps = dep_graph.get(cur).unwrap_or([])
      for dep in deps {
        if dep == "" || dep == cur || pkg_is_stdlib_import(dep) {
          continue
        }
        let next_trace = trace + " -> " + dep
        match classify_core_import(dep, effective_core, known_domain_packs) {
          CoreAllowed => ()
          ForbiddenCrypto => {
            has_crypto = true
            let msg = "Q06-02: transitive core dependency on crypto: " +
              next_trace
            if !violations.contains(msg) {
              violations.push(msg)
            }
          }
          ForbiddenCardano => {
            has_cardano = true
            let msg = "Q06-02: transitive core dependency on cardano: " +
              next_trace
            if !violations.contains(msg) {
              violations.push(msg)
            }
          }
          ForbiddenDomainPack => {
            has_domain_pack = true
            let msg = "Q06-06: transitive core dependency on domain pack: " +
              next_trace
            if !violations.contains(msg) {
              violations.push(msg)
            }
          }
          ForbiddenConsumer => {
            has_consumer = true
            let msg = "Q06-02: transitive core dependency on non-core consumer: " +
              next_trace
            if !violations.contains(msg) {
              violations.push(msg)
            }
          }
        }
        if !visited.contains(dep) {
          visited[dep] = true
          queue.push((dep, next_trace))
        }
      }
    }
  }
  let ok = @proofs.core_module_imports_admissible(
    true, true, has_crypto, has_cardano, has_domain_pack, has_consumer,
  )
  { ok, has_crypto, has_cardano, has_domain_pack, has_consumer, violations }
}

///|
/// Input bundle for `Q10-07` core verification engine import boundary check
/// (`silverfire_ct`, `silverfire_cat`, `silverfire_mt`).
#derive(Eq, @debug.Debug)
pub(all) struct CoreEngineManifestInput {
  engine_name : String
  rel_dir : String
  moon_mod_content : String
  moon_pkg_contents : Array[String]
  moon_work_content : String
}

///|
/// Result of `Q10-07` engine import-boundary check.
#derive(Eq, @debug.Debug)
pub(all) struct CoreEngineBoundaryReport {
  ok : Bool
  checked_engines : Array[String]
  violations : Array[String]
}

///|
/// Audit verification engine manifests (`silverfire_ct`, `silverfire_cat`,
/// `silverfire_mt`) for `Q10-07`: ZERO crypto, cardano, or protocol_vocab imports
/// in `moon.mod`, `moon.pkg`, or `moon.work`. Governed by `@proofs.core_module_imports_admissible`.
pub fn audit_core_engines_no_domain_imports(
  engines : Array[CoreEngineManifestInput],
) -> CoreEngineBoundaryReport {
  let checked_engines : Array[String] = []
  let violations : Array[String] = []
  let mut any_crypto = false
  let mut any_cardano = false
  let mut any_protocol_vocab = false
  let mut all_in_libs = true
  let mut all_apache2 = true
  for eng in engines {
    checked_engines.push(eng.engine_name)
    if !pkg_is_under_libs_dir(eng.rel_dir) {
      all_in_libs = false
      violations.push(
        "Q10-07: engine '" + eng.engine_name + "' outside libs/: " + eng.rel_dir,
      )
    }
    let summary = parse_moon_mod_manifest(eng.rel_dir, eng.moon_mod_content)
    if summary.license != "Apache-2.0" {
      all_apache2 = false
      violations.push(
        "Q10-07: engine '" +
        eng.engine_name +
        "' license is '" +
        summary.license +
        "' (expected Apache-2.0)",
      )
    }
    let refs : Array[String] = []
    for imp in summary.imports {
      refs.push(imp)
    }
    for pkg_txt in eng.moon_pkg_contents {
      for imp in parse_moon_pkg_imports(pkg_txt) {
        refs.push(imp)
      }
    }
    for mem in parse_moon_work_members(eng.moon_work_content) {
      refs.push(mem)
    }
    for r in refs {
      if pkg_looks_like_crypto_dep(r) {
        any_crypto = true
        let msg = "Q10-07: engine '" +
          eng.engine_name +
          "' imports forbidden crypto package/member '" +
          r +
          "'"
        if !violations.contains(msg) {
          violations.push(msg)
        }
      }
      if pkg_looks_like_cardano_dep(r) {
        any_cardano = true
        let msg = "Q10-07: engine '" +
          eng.engine_name +
          "' imports forbidden cardano package/member '" +
          r +
          "'"
        if !violations.contains(msg) {
          violations.push(msg)
        }
      }
      if pkg_looks_like_protocol_vocab_dep(r) {
        any_protocol_vocab = true
        let msg = "Q10-07: engine '" +
          eng.engine_name +
          "' imports forbidden protocol_vocab package/member '" +
          r +
          "'"
        if !violations.contains(msg) {
          violations.push(msg)
        }
      }
    }
  }
  let ok = !engines.is_empty() &&
    @proofs.core_module_imports_admissible(
      all_in_libs, all_apache2, any_crypto, any_cardano, false, any_protocol_vocab,
    )
  { ok, checked_engines, violations }
}

///|
/// Transitive dependency closure audit for verification engines (`silverfire_ct`,
/// `silverfire_cat`, `silverfire_mt`, `Q10-07`): rejects ANY transitive dependency
/// on crypto, cardano, or protocol_vocab packages across `dep_graph`.
pub fn audit_core_engines_transitive_deps(
  engine_roots : Array[String],
  dep_graph : Map[String, Array[String]],
) -> CoreEngineBoundaryReport {
  let checked_engines = engine_roots.copy()
  let violations : Array[String] = []
  let mut any_crypto = false
  let mut any_cardano = false
  let mut any_protocol_vocab = false
  for root in engine_roots {
    let visited : Map[String, Bool] = Map([])
    let queue : Array[(String, String)] = [(root, root)]
    visited[root] = true
    let mut head = 0
    while head < queue.length() {
      let (cur, trace) = queue[head]
      head = head + 1
      let deps = dep_graph.get(cur).unwrap_or([])
      for dep in deps {
        if dep == "" || dep == cur || pkg_is_stdlib_import(dep) {
          continue
        }
        let next_trace = trace + " -> " + dep
        if pkg_looks_like_crypto_dep(dep) {
          any_crypto = true
          let msg = "Q10-07: transitive engine dependency on crypto: " +
            next_trace
          if !violations.contains(msg) {
            violations.push(msg)
          }
        }
        if pkg_looks_like_cardano_dep(dep) {
          any_cardano = true
          let msg = "Q10-07: transitive engine dependency on cardano: " +
            next_trace
          if !violations.contains(msg) {
            violations.push(msg)
          }
        }
        if pkg_looks_like_protocol_vocab_dep(dep) {
          any_protocol_vocab = true
          let msg = "Q10-07: transitive engine dependency on protocol_vocab: " +
            next_trace
          if !violations.contains(msg) {
            violations.push(msg)
          }
        }
        if !visited.contains(dep) {
          visited[dep] = true
          queue.push((dep, next_trace))
        }
      }
    }
  }
  let ok = !engine_roots.is_empty() &&
    @proofs.core_module_imports_admissible(
      true, true, any_crypto, any_cardano, false, any_protocol_vocab,
    )
  { ok, checked_engines, violations }
}

///|
/// Frozen core build execution descriptor (`Q06-03`).
#derive(Eq, @debug.Debug)
pub(all) struct FrozenCoreBuildDescriptor {
  module_dir : String
  command_argv : Array[String]
  lock_sha256_before : String
  lock_sha256_after : String
  network_fetches : Int
  exit_code : Int
}

///|
/// Validate a `--frozen` core module build descriptor (`Q06-03`):
/// requires Selune `libs/` module path, `moon ... --frozen`, zero lock file
/// mutations (matching 64-hex digests), zero network fetches, and exit code 0.
pub fn validate_frozen_core_build_descriptor(
  desc : FrozenCoreBuildDescriptor,
) -> Result[Unit, String] {
  if !pkg_is_under_libs_dir(desc.module_dir) {
    return Err(
      "Q06-03: module_dir '" + desc.module_dir + "' is not under Selune libs/",
    )
  }
  if desc.command_argv.is_empty() ||
    !(desc.command_argv[0] == "moon" || desc.command_argv[0].has_suffix("/moon")) {
    return Err("Q06-03: build runner command must invoke moon")
  }
  let mut has_frozen = false
  let mut has_build_subcmd = false
  for arg in desc.command_argv {
    if arg == "--frozen" {
      has_frozen = true
    } else if arg == "build" || arg == "check" || arg == "test" {
      has_build_subcmd = true
    }
  }
  if !has_build_subcmd {
    return Err("Q06-03: build runner command missing build/check/test subcommand")
  }
  if !has_frozen {
    return Err(
      "Q06-03: core module build for '" +
      desc.module_dir +
      "' omitted mandatory --frozen flag",
    )
  }
  if !dp_is_lower_hex_64(desc.lock_sha256_before) ||
    !dp_is_lower_hex_64(desc.lock_sha256_after) {
    return Err("Q06-03: lock_sha256_before/after must be valid 64-hex SHA-256")
  }
  if desc.lock_sha256_before != desc.lock_sha256_after {
    return Err(
      "Q06-03: frozen build mutated lock file (" +
      desc.lock_sha256_before +
      " -> " +
      desc.lock_sha256_after +
      ")",
    )
  }
  if desc.network_fetches != 0 {
    return Err(
      "Q06-03: frozen build performed " +
      desc.network_fetches.to_string() +
      " network fetch(es)",
    )
  }
  if desc.exit_code != 0 {
    return Err(
      "Q06-03: frozen build exited with non-zero status " +
      desc.exit_code.to_string(),
    )
  }
  Ok(())
}

///|
/// Single consumer dependency pin for a Silverfire module under `libs/` (`Q06-04`).
#derive(Eq, @debug.Debug)
pub(all) struct ConsumerModulePin {
  module_path : String
  module_name : String
  exact_version : String
  digest_sha256 : String
}

///|
/// Selune consumer manifest pinning all consumed Silverfire modules (`Q06-04`).
#derive(Eq, @debug.Debug)
pub(all) struct ConsumerPinManifest {
  consumer_name : String
  covered_consumers : Array[String]
  pins : Array[ConsumerModulePin]
}

///|
/// Observed authoritative version + digest for a Silverfire module under `libs/`.
#derive(Eq, @debug.Debug)
pub(all) struct ResolvedCoreModulePin {
  module_path : String
  module_name : String
  actual_version : String
  actual_digest_sha256 : String
}

///|
fn pkg_is_exact_semver(v : String) -> Bool {
  if v.length() == 0 {
    return false
  }
  // Reject floating ranges (^, ~, *, >=, <=, >, <, spaces, x/X)
  for i = 0; i < v.length(); i = i + 1 {
    let cu = v.code_unit_at(i).to_int()
    let is_digit = cu >= 0x30 && cu <= 0x39
    if !is_digit && cu != 0x2E {
      return false
    }
  }
  let parts : Array[String] = []
  for p in v.split(".") {
    parts.push(p.to_owned())
  }
  if parts.length() != 3 {
    return false
  }
  for p in parts {
    if p.length() == 0 {
      return false
    }
    if p.length() > 1 && p.code_unit_at(0).to_int() == 0x30 {
      return false
    }
  }
  true
}

///|
/// Validate Selune consumer manifest pins (`Q06-04`, `W2-13`): every referenced
/// Silverfire module under `libs/` MUST declare an exact semver version and
/// 64-hex SHA-256 digest matching the resolved module on disk. When
/// `used_silverfire_modules` is non-empty, EVERY imported/used Silverfire
/// module MUST be pinned (missing any used module fails closed with
/// `Q06-04[missing-consumer-pin]`).
pub fn validate_consumer_module_pins(
  manifest : ConsumerPinManifest,
  resolved : Map[String, ResolvedCoreModulePin],
  used_silverfire_modules? : Array[String] = [],
) -> Result[Unit, String] {
  if dp_is_blank(manifest.consumer_name) {
    return Err("Q06-04: consumer_name must be non-empty")
  }
  if manifest.pins.is_empty() {
    return Err(
      "Q06-04[missing-consumer-pin]: consumer '" +
      manifest.consumer_name +
      "' declares zero pinned Silverfire modules",
    )
  }
  let seen_names : Map[String, Bool] = Map([])
  let seen_paths : Map[String, Bool] = Map([])
  for pin in manifest.pins {
    if !pkg_is_under_libs_dir(pin.module_path) {
      return Err(
        "Q06-04: pinned module '" +
        pin.module_name +
        "' path '" +
        pin.module_path +
        "' is not under libs/",
      )
    }
    if seen_names.contains(pin.module_name) || seen_paths.contains(pin.module_path) {
      return Err(
        "Q06-04[duplicate-consumer-pin]: consumer '" +
        manifest.consumer_name +
        "' declares duplicate pin for '" +
        pin.module_name +
        "' (" +
        pin.module_path +
        ")",
      )
    }
    if !pkg_is_exact_semver(pin.exact_version) {
      return Err(
        "Q06-04: unpinned or floating version '" +
        pin.exact_version +
        "' for '" +
        pin.module_name +
        "' (exact MAJOR.MINOR.PATCH required)",
      )
    }
    if !dp_is_lower_hex_64(pin.digest_sha256) {
      return Err(
        "Q06-04: missing or invalid 64-hex digest for '" +
        pin.module_name +
        "'",
      )
    }
    match resolved.get(pin.module_path) {
      None =>
        return Err(
          "Q06-04: pinned Silverfire module path '" +
          pin.module_path +
          "' not found in resolved libs/ inventory",
        )
      Some(actual) => {
        if actual.module_name != pin.module_name {
          return Err(
            "Q06-04: module_name mismatch at '" +
            pin.module_path +
            "': pin='" +
            pin.module_name +
            "', actual='" +
            actual.module_name +
            "'",
          )
        }
        if actual.actual_version != pin.exact_version {
          return Err(
            "Q06-04: version mismatch for '" +
            pin.module_name +
            "': pin='" +
            pin.exact_version +
            "', actual='" +
            actual.actual_version +
            "'",
          )
        }
        if actual.actual_digest_sha256 != pin.digest_sha256 {
          return Err(
            "Q06-04: digest mismatch for '" +
            pin.module_name +
            "': pin='" +
            pin.digest_sha256 +
            "', actual='" +
            actual.actual_digest_sha256 +
            "'",
          )
        }
        seen_names[pin.module_name] = true
        seen_paths[pin.module_path] = true
      }
    }
  }
  for used in used_silverfire_modules {
    if used == "" {
      continue
    }
    if !seen_names.contains(used) && !seen_paths.contains(used) {
      return Err(
        "Q06-04[missing-consumer-pin]: consumer '" +
        manifest.consumer_name +
        "' imports Silverfire core module '" +
        used +
        "' without an exact version + SHA-256 pin",
      )
    }
  }
  Ok(())
}

///|
/// Discover every non-core consumer module in `dep_graph` that directly imports
/// one or more Silverfire core modules (`Q06-04`, `W2-13`).
/// Returns deterministically sorted `(consumer_module_name, used_core_modules)` pairs.
pub fn discover_consumer_used_silverfire_modules(
  dep_graph : Map[String, Array[String]],
  core_modules? : Array[String] = default_silverfire_core_module_names(),
) -> Array[(String, Array[String])] {
  let out : Array[(String, Array[String])] = []
  let keys : Array[String] = []
  for k, _ in dep_graph {
    keys.push(k)
  }
  keys.sort_by(pkg_lex_compare)
  for mod_name in keys {
    if mod_name == "" || pkg_is_stdlib_import(mod_name) {
      continue
    }
    let mut is_core = false
    for c in core_modules {
      if pkg_matches_module_or_subpkg(mod_name, c) {
        is_core = true
        break
      }
    }
    if is_core {
      continue
    }
    let deps = dep_graph.get(mod_name).unwrap_or([])
    let used : Array[String] = []
    for dep in deps {
      if dep == "" || pkg_is_stdlib_import(dep) {
        continue
      }
      for c in core_modules {
        if pkg_matches_module_or_subpkg(dep, c) {
          if !used.contains(c) {
            used.push(c)
          }
          break
        }
      }
    }
    if !used.is_empty() {
      used.sort_by(pkg_lex_compare)
      out.push((mod_name, used))
    }
  }
  out
}

///|
/// Aggregate the deterministically sorted, deduplicated union of all Silverfire
/// core modules used across discovered consumer modules (`Q06-04`, `W2-13`).
pub fn aggregate_used_silverfire_modules(
  consumer_usages : Array[(String, Array[String])],
) -> Array[String] {
  let union : Array[String] = []
  for entry in consumer_usages {
    for m in entry.1 {
      if m != "" && !union.contains(m) {
        union.push(m)
      }
    }
  }
  union.sort_by(pkg_lex_compare)
  union
}

///|
/// Enforce fail-closed per-consumer pin completeness across all supplied Selune
/// consumer pin manifests (`Q06-04`, `W2-13`):
/// 1. Empty manifest list is ALWAYS rejected (`Q06-04[missing-consumer-manifest]`).
/// 2. Every manifest explicitly names the discovered consumer(s) it covers via
///    `covered_consumers` (defaulting to `[consumer_name]`). Any manifest naming a
///    consumer NOT present among discovered repo consumers is rejected fail-closed
///    (`Q06-04[unrecognized-consumer-manifest]`)!
/// 3. For EVERY consumer `C` named by a manifest, THAT manifest's OWN pins MUST
///    cover ALL of `used_modules(C)` (NEVER borrowing pins from another manifest).
/// 4. For EVERY discovered consumer `C` in `consumer_usages`, at least one manifest
///    MUST explicitly name and cover `C` (`Q06-04[uncovered-consumer]`) — even if
///    another manifest happens to pin overlapping Silverfire core modules!
pub fn validate_consumer_pin_manifests_complete(
  manifests : Array[ConsumerPinManifest],
  resolved : Map[String, ResolvedCoreModulePin],
  consumer_usages : Array[(String, Array[String])],
) -> Result[Unit, String] {
  let all_used = aggregate_used_silverfire_modules(consumer_usages)
  if manifests.is_empty() {
    let summary = if all_used.is_empty() {
      "none-discovered"
    } else {
      all_used.join(", ")
    }
    return Err(
      "Q06-04[missing-consumer-manifest]: no Selune consumer pin manifests supplied (discovered_used_silverfire_modules=[" +
      summary +
      "])",
    )
  }
  if consumer_usages.is_empty() {
    for manifest in manifests {
      match
        validate_consumer_module_pins(
          manifest,
          resolved,
          used_silverfire_modules=[],
        ) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
    return Ok(())
  }
  let usage_by_consumer : Map[String, Array[String]] = Map([])
  for entry in consumer_usages {
    usage_by_consumer[entry.0] = entry.1
  }
  let covered_consumers_map : Map[String, Bool] = Map([])
  let covered_core_mods : Map[String, Bool] = Map([])
  for manifest in manifests {
    if dp_is_blank(manifest.consumer_name) {
      return Err("Q06-04: consumer_name must be non-empty")
    }
    let targets : Array[String] = if manifest.covered_consumers.is_empty() {
      [manifest.consumer_name]
    } else {
      manifest.covered_consumers
    }
    for target_c in targets {
      let tc = target_c.trim().to_owned()
      if dp_is_blank(tc) {
        return Err(
          "Q06-04[unrecognized-consumer-manifest]: manifest '" +
          manifest.consumer_name +
          "' contains blank entry in covered_consumers",
        )
      }
      let per_consumer_used = match usage_by_consumer.get(tc) {
        Some(u) => u
        None =>
          return Err(
            "Q06-04[unrecognized-consumer-manifest]: manifest '" +
            manifest.consumer_name +
            "' names unrecognized consumer '" +
            tc +
            "' (not in discovered repo consumers)",
          )
      }
      match
        validate_consumer_module_pins(
          manifest,
          resolved,
          used_silverfire_modules=per_consumer_used,
        ) {
        Ok(_) => {
          covered_consumers_map[tc] = true
          for pin in manifest.pins {
            covered_core_mods[pin.module_name] = true
          }
        }
        Err(e) =>
          return Err(
            if manifest.consumer_name == tc {
              e
            } else {
              e + " (while covering consumer '" + tc + "')"
            },
          )
      }
    }
  }
  for entry in consumer_usages {
    let consumer = entry.0
    if !covered_consumers_map.contains(consumer) {
      return Err(
        "Q06-04[uncovered-consumer]: discovered consumer '" +
        consumer +
        "' (uses [" +
        entry.1.join(", ") +
        "]) is not explicitly covered by any supplied consumer manifest",
      )
    }
  }
  for used_mod in all_used {
    if !covered_core_mods.contains(used_mod) {
      return Err(
        "Q06-04[missing-consumer-pin]: discovered consumer usage of Silverfire core module '" +
        used_mod +
        "' is not pinned by any supplied consumer manifest",
      )
    }
  }
  Ok(())
}

///|
fn pkg_lex_compare(a : String, b : String) -> Int {
  let na = a.length()
  let nb = b.length()
  let n = if na < nb { na } else { nb }
  for i = 0; i < n; i = i + 1 {
    let ca = a.code_unit_at(i).to_int()
    let cb = b.code_unit_at(i).to_int()
    if ca < cb {
      return -1
    }
    if ca > cb {
      return 1
    }
  }
  if na < nb {
    -1
  } else if na > nb {
    1
  } else {
    0
  }
}

///|
/// Compute a canonical 64-hex SHA-256 module digest from `(rel_path, file_sha256)`
/// pairs (`Q06-04`), independent of filesystem directory iteration order.
pub fn compute_module_pin_digest(entries : Array[(String, String)]) -> String {
  let sorted = entries.copy()
  sorted.sort_by(fn(a, b) {
    let c = pkg_lex_compare(a.0, b.0)
    if c != 0 {
      c
    } else {
      pkg_lex_compare(a.1, b.1)
    }
  })
  let sb = StringBuilder(capacity=256)
  for pair in sorted {
    sb.write_string(pair.0)
    sb.write_char(':')
    sb.write_string(pair.1)
    sb.write_char('\n')
  }
  t08_sha256_utf8_hex(sb.to_string())
}

///|
/// Parse a Selune consumer pin manifest JSON document (`Q06-04`) for
/// `mars1 check-packaging --consumer-manifest <path>`.
pub fn parse_consumer_pin_manifest_json(
  raw_json : String,
) -> Result[ConsumerPinManifest, String] {
  let parsed = @json.parse(raw_json, reject_duplicate_keys=true) catch {
    e => return Err("Q06-04: invalid consumer pin manifest JSON: " + e.to_string())
  }
  let root = match parsed {
    Object(m) => m
    _ => return Err("Q06-04: consumer pin manifest root must be a JSON object")
  }
  let consumer_name = match dp_opt_string(root, "consumer_name", "Q06-04") {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let covered_consumers : Array[String] = match root.get("covered_consumers") {
    Some(Array(arr)) => {
      if arr.is_empty() {
        return Err(
          "Q06-04: field 'covered_consumers' must be a non-empty JSON array of consumer names",
        )
      }
      let out : Array[String] = []
      for item in arr {
        match item {
          String(s) => {
            let trimmed = s.trim().to_owned()
            if dp_is_blank(trimmed) {
              return Err(
                "Q06-04: field 'covered_consumers' must contain non-empty strings",
              )
            }
            if !out.contains(trimmed) {
              out.push(trimmed)
            }
          }
          _ =>
            return Err("Q06-04: field 'covered_consumers' entries must be strings")
        }
      }
      out
    }
    Some(_) =>
      return Err("Q06-04: field 'covered_consumers' must be a JSON array")
    None =>
      if dp_is_blank(consumer_name) {
        []
      } else {
        [consumer_name]
      }
  }
  let raw_pins = match root.get("pins") {
    Some(Array(arr)) => arr
    Some(_) => return Err("Q06-04: field 'pins' must be a JSON array")
    None => return Err("Q06-04: missing required field 'pins'")
  }
  let pins : Array[ConsumerModulePin] = []
  for i = 0; i < raw_pins.length(); i = i + 1 {
    let ctx = "Q06-04 pins[" + i.to_string() + "]"
    let obj = match raw_pins[i] {
      Object(m) => m
      _ => return Err(ctx + ": pin entry must be a JSON object")
    }
    let module_path = match dp_req_string(obj, "module_path", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let module_name = match dp_req_string(obj, "module_name", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let exact_version = match dp_opt_string(obj, "exact_version", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let digest_sha256 = match dp_opt_string(obj, "digest_sha256", ctx) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    pins.push({ module_path, module_name, exact_version, digest_sha256 })
  }
  Ok({ consumer_name, covered_consumers, pins })
}

///|
/// One installed CLI binary entry inside a staged release prefix (`Q06-05`).
#derive(Eq, @debug.Debug)
pub(all) struct StagedCliBinaryEntry {
  binary_name : String
  installed_path : String
  exists : Bool
  is_regular_file : Bool
  is_executable : Bool
  is_symlink : Bool
  symlink_target : String
  expected_sha256 : String
  actual_sha256 : String
}

///|
/// Staged prefix CLI installation record (`Q06-05`).
#derive(Eq, @debug.Debug)
pub(all) struct StagedPrefixInstallRecord {
  prefix_dir : String
  entries : Array[StagedCliBinaryEntry]
}

///|
fn pkg_is_build_dir_path(p : String) -> Bool {
  p.contains("/_build/") ||
  p.has_prefix("_build/") ||
  p.has_suffix("/_build") ||
  p.contains("/target/") ||
  p.has_prefix("target/") ||
  p.has_suffix("/target")
}

///|
/// Validate staged prefix CLI installation (`Q06-05`):
/// every installed CLI binary MUST be a regular executable file inside the
/// configured staged prefix (NEVER a symlink into a mutable build directory)
/// with matching SHA-256 digest.
pub fn validate_staged_prefix_install(
  rec : StagedPrefixInstallRecord,
) -> Result[Unit, String] {
  if dp_is_blank(rec.prefix_dir) {
    return Err("Q06-05: staged prefix_dir must be non-empty")
  }
  if pkg_is_build_dir_path(rec.prefix_dir) {
    return Err(
      "Q06-05: staged prefix_dir '" +
      rec.prefix_dir +
      "' must not reside inside a mutable build directory",
    )
  }
  if rec.entries.is_empty() {
    return Err("Q06-05: staged prefix install contains zero CLI binaries")
  }
  let pref_norm = if rec.prefix_dir.has_suffix("/") {
    rec.prefix_dir
  } else {
    rec.prefix_dir + "/"
  }
  for e in rec.entries {
    if dp_is_blank(e.binary_name) {
      return Err("Q06-05: CLI binary entry missing binary_name")
    }
    if !e.installed_path.has_prefix(pref_norm) || e.installed_path.contains("..") {
      return Err(
        "Q06-05: installed binary '" +
        e.installed_path +
        "' escapes staged prefix '" +
        rec.prefix_dir +
        "'",
      )
    }
    if e.is_symlink || e.symlink_target != "" {
      return Err(
        "Q06-05: installed CLI binary '" +
        e.installed_path +
        "' is a symlink (target='" +
        e.symlink_target +
        "'); staged regular executable file required",
      )
    }
    if !e.exists || !e.is_regular_file || !e.is_executable {
      return Err(
        "Q06-05: installed CLI binary '" +
        e.installed_path +
        "' must exist as an executable regular file",
      )
    }
    if !dp_is_lower_hex_64(e.expected_sha256) ||
      !dp_is_lower_hex_64(e.actual_sha256) ||
      e.expected_sha256 != e.actual_sha256 {
      return Err(
        "Q06-05: installed CLI binary '" +
        e.installed_path +
        "' SHA-256 mismatch (expected='" +
        e.expected_sha256 +
        "', actual='" +
        e.actual_sha256 +
        "')",
      )
    }
  }
  Ok(())
}

///|
/// Audit result for `Q06-07` single authoritative `MarsAudit.lean` repository check.
#derive(Eq, @debug.Debug)
pub(all) struct SingleMarsAuditReport {
  ok : Bool
  count : Int
  paths : Array[String]
  all_identical : Bool
  message : String
}

///|
/// Verify strictly one authoritative `MarsAudit.lean` exists in the Selune
/// repository (`Q06-07`), governed directly by `@proofs.single_mars_audit_admissible`.
/// Each entry in `found_files` is `(rel_path, content_sha256)`.
pub fn audit_single_mars_audit_lean(
  found_files : Array[(String, String)],
) -> SingleMarsAuditReport {
  let count = found_files.length()
  let paths : Array[String] = []
  let mut all_identical = true
  let mut first_sha = ""
  for i = 0; i < count; i = i + 1 {
    paths.push(found_files[i].0)
    if i == 0 {
      first_sha = found_files[i].1
    } else if found_files[i].1 != first_sha {
      all_identical = false
    }
  }
  let ok = @proofs.single_mars_audit_admissible(count)
  let message = if ok {
    "Q06-07: single authoritative MarsAudit.lean verified at " + paths[0]
  } else if count == 0 {
    "Q06-07: no MarsAudit.lean found in Selune repository"
  } else {
    let parity = if all_identical { "byte-identical" } else { "DIVERGED" }
    "Q06-07: duplicate MarsAudit.lean files detected (" +
    count.to_string() +
    ", " +
    parity +
    "): " +
    paths.join(", ")
  }
  { ok, count, paths, all_identical, message }
}
