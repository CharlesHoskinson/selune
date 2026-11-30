///|
/// Consensus package & transitive dependency graph capability validator (`SCR-007`).
/// Rejects undeclared ambient runtime capabilities (time, entropy, I/O, threading,
/// reflection, dynamic loading, unrestricted FFI) across direct imports, transitive
/// dependencies, manifests, FFI stubs, and attached compiled Wasm artifacts (including
/// forbidden instructions in unreachable code).

///|
fn ascii_lower(s : String) -> String {
  let sb = StringBuilder(capacity=s.length())
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu >= 65 && cu <= 90 {
      sb.write_char(Int::unsafe_to_char(cu + 32))
    } else {
      sb.write_char(Int::unsafe_to_char(cu))
    }
  }
  sb.to_string()
}

///|
fn str_contains(haystack : String, needle : String) -> Bool {
  let hlen = haystack.length()
  let nlen = needle.length()
  if nlen == 0 {
    return true
  }
  if nlen > hlen {
    return false
  }
  for i = 0; i <= hlen - nlen; i = i + 1 {
    let mut matched = true
    for j = 0; j < nlen; j = j + 1 {
      if haystack.code_unit_at(i + j) != needle.code_unit_at(j) {
        matched = false
        break
      }
    }
    if matched {
      return true
    }
  }
  false
}

///|
fn str_starts_with(s : String, prefix : String) -> Bool {
  let slen = s.length()
  let plen = prefix.length()
  if plen > slen {
    return false
  }
  for i = 0; i < plen; i = i + 1 {
    if s.code_unit_at(i) != prefix.code_unit_at(i) {
      return false
    }
  }
  true
}

///|
fn has_any_token(text : String, tokens : Array[String]) -> Bool {
  for tok in tokens {
    if str_contains(text, tok) {
      return true
    }
  }
  false
}

///|
/// Classifies a `(module_name, symbol)` pair against forbidden ambient runtime capabilities (`SCR-007`).
/// Returns `None` for the allowlisted deterministic `selune_v1` host ABI and pure packages.
pub fn classify_ambient_capability(
  module_name : String,
  symbol : String,
) -> CapabilityKind? {
  if module_name == HOST_ABI_MODULE_V1 {
    match HostAbiFn::lookup(module_name, symbol) {
      Some(_) => return None
      None => ()
    }
  }
  let m = ascii_lower(module_name)
  let s = ascii_lower(symbol)
  let combined = m + "::" + s

  // 1. Time
  if has_any_token(combined, [
      "clock_time", "clock_res", "wasi:clocks", "wall_clock", "monotonic_clock",
      "async/time", "x/time", "sys/time", "std/time", "time::", "::now",
      "::sleep", "::timer", "::instant", "poll_oneoff", "gettimeofday",
      "clock_gettime",
    ]) ||
    m == "time" ||
    s == "now" ||
    s == "sleep" ||
    s == "clock" {
    return Some(CapabilityKind::Time)
  }

  // 2. Entropy
  if has_any_token(combined, [
      "random_get", "wasi:random", "getrandom", "urandom", "csprng", "entropy",
      "math/random", "x/random", "core/random", "crypto/random", "::random",
      "::rand", "::rng", "os_rng",
    ]) ||
    m == "random" ||
    m == "entropy" ||
    s == "random" ||
    s == "rand" {
    return Some(CapabilityKind::Entropy)
  }

  // 3. Threading
  if has_any_token(combined, [
      "wasi:threads", "wasi_threads", "pthread", "thread_spawn", "spawn_thread",
      "async/signal", "shared_memory", "mutex", "condvar", "atomic", "::thread",
      "std/thread", "x/thread", "core/thread",
    ]) ||
    m == "threads" ||
    m == "threading" ||
    s == "spawn_thread" {
    return Some(CapabilityKind::Threading)
  }

  // 4. Reflection
  if has_any_token(combined, [
      "reflect", "reflection", "rtti", "introspect", "stack_trace",
      "runtime_type_info", "mirror", "inspect_frames",
    ]) {
    return Some(CapabilityKind::Reflection)
  }

  // 5. Dynamic loading
  if has_any_token(combined, [
      "dlopen", "dlsym", "dlclose", "load_library", "dynamic_load", "dynload",
      "webassembly.instantiate", "instantiate_module", "wasm_eval", "::eval",
      "plugin_load", "jit_compile",
    ]) ||
    s == "eval" {
    return Some(CapabilityKind::DynamicLoad)
  }

  // 6. Unrestricted FFI
  if has_any_token(combined, [
      "native-stub", "native_stub", "extern \"c\"", "extern \"js\"", "cc-link-flags",
      "c_ffi", "js_ffi", "raw_ffi", "unsafe_ffi", "syscall", "libc", "posix",
      "win32", "crypto_ffi", "ffi::", "::ffi_",
    ]) ||
    m == "ffi" ||
    m == "c" ||
    m == "js" {
    return Some(CapabilityKind::UnrestrictedFfi)
  }

  // 7. I/O (filesystem, network, stdio, process, env)
  if has_any_token(combined, [
      "wasi_snapshot_preview", "wasi:io", "wasi:filesystem", "wasi:sockets",
      "wasi:cli", "wasi:http", "async/fs", "async/http", "async/socket",
      "async/tls", "async/process", "async/stdio", "async/pipe", "x/fs",
      "x/sys", "x/http", "core/env", "fd_read", "fd_write", "fd_close",
      "path_open", "sock_recv", "sock_send", "sock_accept", "environ_get",
      "args_get", "proc_exit", "stdio", "stdout", "stderr", "stdin", "socket",
      "filesystem", "file_open", "http_get", "process_spawn",
    ]) ||
    m == "fs" ||
    m == "io" ||
    m == "net" ||
    m == "http" ||
    m == "sys" ||
    m == "env" ||
    m == "process" {
    return Some(CapabilityKind::Io)
  }

  None
}

///|
fn extract_quoted_strings(text : String) -> Array[String] {
  let out : Array[String] = []
  let len = text.length()
  let mut i = 0
  while i < len {
    if text.code_unit_at(i).to_int() == 34 {
      // '"'
      let start = i + 1
      i = i + 1
      let sb = StringBuilder(capacity=32)
      while i < len && text.code_unit_at(i).to_int() != 34 {
        let ch = text.code_unit_at(i).to_int()
        if ch == 92 && i + 1 < len {
          // backslash escape
          sb.write_char(Int::unsafe_to_char(text.code_unit_at(i + 1).to_int()))
          i = i + 2
        } else {
          sb.write_char(Int::unsafe_to_char(ch))
          i = i + 1
        }
      }
      if i > start || i < len {
        out.push(sb.to_string())
      }
      i = i + 1
    } else {
      i = i + 1
    }
  }
  out
}

///|
fn strip_version_suffix(spec : String) -> String {
  for i = 0; i < spec.length(); i = i + 1 {
    if spec.code_unit_at(i).to_int() == 64 {
      // '@'
      let sb = StringBuilder(capacity=i)
      for j = 0; j < i; j = j + 1 {
        sb.write_char(Int::unsafe_to_char(spec.code_unit_at(j).to_int()))
      }
      return sb.to_string()
    }
  }
  spec
}

///|
fn extract_import_block_strings(text : String) -> Array[String] {
  let out : Array[String] = []
  let len = text.length()
  let mut i = 0
  while i < len {
    if i + 6 <= len &&
      text.code_unit_at(i).to_int() == 105 &&
      text.code_unit_at(i + 1).to_int() == 109 &&
      text.code_unit_at(i + 2).to_int() == 112 &&
      text.code_unit_at(i + 3).to_int() == 111 &&
      text.code_unit_at(i + 4).to_int() == 114 &&
      text.code_unit_at(i + 5).to_int() == 116 {
      // Find opening '{'
      let mut j = i + 6
      while j < len && text.code_unit_at(j).to_int() != 123 {
        j = j + 1
      }
      if j < len {
        let mut depth = 1
        let start = j + 1
        j = j + 1
        while j < len && depth > 0 {
          let c = text.code_unit_at(j).to_int()
          if c == 123 {
            depth = depth + 1
          } else if c == 125 {
            depth = depth - 1
          }
          j = j + 1
        }
        let sb = StringBuilder(capacity=j - start)
        for k = start; k < j - 1; k = k + 1 {
          sb.write_char(Int::unsafe_to_char(text.code_unit_at(k).to_int()))
        }
        let quoted = extract_quoted_strings(sb.to_string())
        for q in quoted {
          out.push(q)
        }
        i = j
        continue
      }
    }
    i = i + 1
  }
  out
}

///|
/// Scans raw MoonBit 1.0 RC1 `moon.mod`, `moon.pkg`, and optional source snippets into
/// a `PackageManifest` for `SCR-007` manifest & artifact scanning.
pub fn scan_moonbit_manifest(
  package_id : String,
  version : String,
  moon_mod_text : String,
  moon_pkg_text : String,
  source_text : String,
  wasm_artifact : Bytes?,
) -> PackageManifest {
  let dependencies : Array[String] = []
  let imports : Array[DeclaredImport] = []
  let native_stubs : Array[String] = []
  let js_externs : Array[String] = []
  let declared_capabilities : Array[CapabilityKind] = []

  // Parse module-level dependencies from moon.mod import { ... }
  for raw_dep in extract_import_block_strings(moon_mod_text) {
    let dep = strip_version_suffix(raw_dep)
    if dep.length() > 0 {
      dependencies.push(dep)
    }
  }

  // Parse package-level imports from moon.pkg import { ... }
  for raw_imp in extract_import_block_strings(moon_pkg_text) {
    let imp_mod = strip_version_suffix(raw_imp)
    if imp_mod.length() > 0 {
      imports.push({
        mechanism: ImportMechanism::DirectPackageImport,
        module_name: imp_mod,
        symbol: "*",
      })
    }
  }

  // Detect native-stub / C-link / FFI options in moon.pkg
  let lower_pkg = ascii_lower(moon_pkg_text)
  if str_contains(lower_pkg, "native-stub") ||
    str_contains(lower_pkg, "cc-link-flags") ||
    str_contains(lower_pkg, "foreign_library") {
    native_stubs.push("moon.pkg:native-stub-or-link")
  }

  // Scan source text for unrestricted C / JS / Wasm extern FFI declarations
  let lower_src = ascii_lower(source_text)
  if str_contains(lower_src, "extern \"c\"") {
    native_stubs.push("source:extern \"C\"")
  }
  if str_contains(lower_src, "extern \"js\"") {
    js_externs.push("source:extern \"js\"")
  }
  if str_contains(lower_src, "extern \"wasm\"") {
    imports.push({
      mechanism: ImportMechanism::ManifestDeclaration,
      module_name: "ffi",
      symbol: "extern_wasm",
    })
  }
  if str_contains(lower_src, "#cfg(target") {
    imports.push({
      mechanism: ImportMechanism::ManifestDeclaration,
      module_name: "ffi",
      symbol: "target_specific_cfg",
    })
  }

  {
    package_id,
    version,
    dependencies,
    imports,
    native_stubs,
    js_externs,
    declared_capabilities,
    wasm_artifact,
  }
}

///|
fn sort_strings_lex(xs : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    out.push(x)
  }
  // Deterministic insertion sort using canonical lex_compare_string
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && lex_compare_string(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn compare_violation(a : CapabilityViolation, b : CapabilityViolation) -> Int {
  let c1 = lex_compare_string(a.package_id, b.package_id)
  if c1 != 0 {
    return c1
  }
  let c2 = a.capability.tag() - b.capability.tag()
  if c2 != 0 {
    return c2
  }
  let c3 = a.mechanism.tag() - b.mechanism.tag()
  if c3 != 0 {
    return c3
  }
  lex_compare_string(a.subject, b.subject)
}

///|
fn sort_violations(vs : Array[CapabilityViolation]) -> Array[CapabilityViolation] {
  let out : Array[CapabilityViolation] = []
  for v in vs {
    out.push(v)
  }
  for i = 1; i < out.length(); i = i + 1 {
    let key = out[i]
    let mut j = i - 1
    while j >= 0 && compare_violation(out[j], key) > 0 {
      out[j + 1] = out[j]
      j = j - 1
    }
    out[j + 1] = key
  }
  out
}

///|
fn find_manifest(
  manifests : Array[PackageManifest],
  pkg_id : String,
) -> PackageManifest? {
  for m in manifests {
    if m.package_id == pkg_id {
      return Some(m)
    }
  }
  None
}

///|
fn is_allowlisted_stdlib_package(
  mod_name : String,
  policy : ConsensusCapabilityPolicy,
) -> Bool {
  for prefix in policy.allowed_package_prefixes {
    if mod_name == prefix {
      return true
    }
    if prefix.length() > 0 &&
      prefix.code_unit_at(prefix.length() - 1).to_int() == 47 {
      // trailing '/'
      if str_starts_with(mod_name, prefix) {
        return true
      }
    } else if str_starts_with(mod_name, prefix + "/") {
      return true
    }
  }
  false
}

///|
fn array_contains_string(xs : Array[String], target : String) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn clone_path_with(path : Array[String], next : String) -> Array[String] {
  let out : Array[String] = []
  for p in path {
    out.push(p)
  }
  out.push(next)
  out
}

///|
/// Validates a consensus package and its ENTIRE transitive dependency graph (`SCR-007`),
/// traversing BOTH `moon.mod` dependencies AND `moon.pkg` package imports (including
/// same-module sibling packages). Rejects every undeclared runtime capability (direct or
/// transitive), native/JS FFI stub, unvisited/missing non-allowlisted import, and
/// non-compliant attached Wasm artifact.
pub fn validate_package_graph(
  root_package_id : String,
  manifests : Array[PackageManifest],
  policy : ConsensusCapabilityPolicy,
) -> Result[PackageGateReceipt, GateRejection] {
  // Reject duplicate manifest definitions
  for i = 0; i < manifests.length(); i = i + 1 {
    for j = i + 1; j < manifests.length(); j = j + 1 {
      if manifests[i].package_id == manifests[j].package_id {
        return Err({
          error_code: @ct.ProtocolErrorCode::InvalidEncoding,
          violations: [],
          detail: "duplicate package manifest id: " + manifests[i].package_id,
        })
      }
    }
  }

  match find_manifest(manifests, root_package_id) {
    None =>
      return Err({
        error_code: @ct.ProtocolErrorCode::InvalidEncoding,
        violations: [
          {
            package_id: root_package_id,
            dependency_path: [root_package_id],
            capability: CapabilityKind::UnknownImport,
            mechanism: ImportMechanism::ManifestDeclaration,
            subject: root_package_id,
            detail: "root package manifest not found",
          },
        ],
        detail: "root package manifest not found: " + root_package_id,
      })
    Some(_) => ()
  }

  let seen_nodes : Array[String] = []
  let visited_manifests : Array[String] = []
  let required_import_edges : Array[
    (String, Array[String], String, ImportMechanism, String),
  ] = []
  let violations : Array[CapabilityViolation] = []
  let wasm_digests : Array[@ct.Digest32] = []
  let mut primary_wasm_err : @ct.ProtocolErrorCode? = None

  // Iterative DFS stack: (pkg_id, path_from_root)
  let stack : Array[(String, Array[String])] = [
    (root_package_id, [root_package_id]),
  ]

  while stack.length() > 0 {
    let (pkg_id, path) = stack.pop().unwrap()
    if array_contains_string(seen_nodes, pkg_id) {
      continue
    }
    seen_nodes.push(pkg_id)

    let pkg = match find_manifest(manifests, pkg_id) {
      Some(m) => m
      None => {
        // Missing dependency: check if name itself implies forbidden capability
        let cap = match classify_ambient_capability(pkg_id, "*") {
          Some(c) => c
          None => CapabilityKind::UnknownImport
        }
        violations.push({
          package_id: pkg_id,
          dependency_path: path,
          capability: cap,
          mechanism: if path.length() > 1 {
            ImportMechanism::TransitiveDependency
          } else {
            ImportMechanism::DirectPackageImport
          },
          subject: pkg_id,
          detail: "unresolved dependency package in consensus graph: " + pkg_id,
        })
        continue
      }
    }
    visited_manifests.push(pkg_id)

    // 1. Explicit declared ambient capabilities
    for cap in pkg.declared_capabilities {
      violations.push({
        package_id: pkg_id,
        dependency_path: path,
        capability: cap,
        mechanism: if path.length() > 1 {
          ImportMechanism::TransitiveDependency
        } else {
          ImportMechanism::ManifestDeclaration
        },
        subject: pkg_id,
        detail: "package declares forbidden ambient runtime capability",
      })
    }

    // 2. Native FFI stubs
    for stub in pkg.native_stubs {
      violations.push({
        package_id: pkg_id,
        dependency_path: path,
        capability: CapabilityKind::UnrestrictedFfi,
        mechanism: ImportMechanism::NativeFfiStub,
        subject: stub,
        detail: "native FFI stub forbidden in consensus package graph",
      })
    }

    // 3. JS inline FFI externs
    for js_ext in pkg.js_externs {
      violations.push({
        package_id: pkg_id,
        dependency_path: path,
        capability: CapabilityKind::UnrestrictedFfi,
        mechanism: ImportMechanism::JsInlineFfi,
        subject: js_ext,
        detail: "JS inline FFI extern forbidden in consensus package graph",
      })
    }

    // Collect all outgoing graph edges (both `moon.pkg` imports AND `moon.mod` dependencies)
    let outgoing_edges : Array[String] = []

    // 4. All declared imports (traverse same-module sibling and cross-module imports as graph edges!)
    for imp in pkg.imports {
      let eff_mech = if path.length() > 1 &&
        imp.mechanism == ImportMechanism::DirectPackageImport {
        ImportMechanism::TransitiveDependency
      } else {
        imp.mechanism
      }
      let subj = imp.module_name + "::" + imp.symbol
      match classify_ambient_capability(imp.module_name, imp.symbol) {
        Some(cap) =>
          violations.push({
            package_id: pkg_id,
            dependency_path: path,
            capability: cap,
            mechanism: eff_mech,
            subject: subj,
            detail: "forbidden ambient runtime capability reached via import",
          })
        None =>
          if imp.module_name == HOST_ABI_MODULE_V1 {
            if !policy.allow_host_abi_imports {
              violations.push({
                package_id: pkg_id,
                dependency_path: path,
                capability: CapabilityKind::UnknownImport,
                mechanism: ImportMechanism::WasmHostImport,
                subject: subj,
                detail: "host ABI imports disabled by policy",
              })
            } else {
              match HostAbiFn::lookup(imp.module_name, imp.symbol) {
                Some(_) => ()
                None =>
                  violations.push({
                    package_id: pkg_id,
                    dependency_path: path,
                    capability: CapabilityKind::UnknownImport,
                    mechanism: ImportMechanism::WasmHostImport,
                    subject: subj,
                    detail: "unknown symbol in selune_v1 host ABI",
                  })
              }
            }
          } else {
            match find_manifest(manifests, imp.module_name) {
              Some(_) => {
                // Always traverse provided manifest (including same-module sibling packages!)
                if !array_contains_string(outgoing_edges, imp.module_name) {
                  outgoing_edges.push(imp.module_name)
                }
                required_import_edges.push(
                  (
                    pkg_id,
                    clone_path_with(path, imp.module_name),
                    imp.module_name,
                    eff_mech,
                    subj,
                  ),
                )
              }
              None =>
                if !is_allowlisted_stdlib_package(imp.module_name, policy) {
                  violations.push({
                    package_id: pkg_id,
                    dependency_path: clone_path_with(path, imp.module_name),
                    capability: CapabilityKind::UnknownImport,
                    mechanism: eff_mech,
                    subject: subj,
                    detail: "imported package manifest not found and outside consensus allowlist: " +
                    imp.module_name,
                  })
                }
            }
          }
      }
    }

    // 5. Gate attached compiled Wasm artifact (including unreachable code & Wasm imports!)
    match pkg.wasm_artifact {
      None => ()
      Some(wasm_bytes) =>
        match validate_wasm_module(wasm_bytes, policy.vm_policy) {
          Ok(validated) => wasm_digests.push(validated.module_digest())
          Err(rej) => {
            if primary_wasm_err is None {
              primary_wasm_err = Some(rej.error_code)
            }
            let cap = match rej.capability {
              Some(c) => c
              None => CapabilityKind::UnknownFeature
            }
            let mech = if str_contains(rej.detail, "unreachable") ||
              str_contains(rej.detail, "opcode") ||
              str_contains(rej.detail, "instruction") {
              ImportMechanism::UnreachableCodeInstruction
            } else if str_contains(rej.detail, "import") {
              ImportMechanism::WasmHostImport
            } else {
              ImportMechanism::ManifestDeclaration
            }
            violations.push({
              package_id: pkg_id,
              dependency_path: path,
              capability: cap,
              mechanism: mech,
              subject: pkg_id + ".wasm@" + rej.offset.to_string(),
              detail: rej.detail,
            })
          }
        }
    }

    // 6. Combine `moon.mod` dependencies with `moon.pkg` import edges and enqueue in deterministic lex order
    for dep_id in pkg.dependencies {
      match classify_ambient_capability(dep_id, "*") {
        Some(cap) =>
          violations.push({
            package_id: pkg_id,
            dependency_path: clone_path_with(path, dep_id),
            capability: cap,
            mechanism: ImportMechanism::TransitiveDependency,
            subject: dep_id,
            detail: "forbidden ambient dependency in transitive graph",
          })
        None =>
          match find_manifest(manifests, dep_id) {
            Some(_) =>
              if !array_contains_string(outgoing_edges, dep_id) {
                outgoing_edges.push(dep_id)
              }
            None =>
              if !is_allowlisted_stdlib_package(dep_id, policy) &&
                !array_contains_string(outgoing_edges, dep_id) {
                outgoing_edges.push(dep_id)
              }
          }
      }
    }

    let sorted_edges = sort_strings_lex(outgoing_edges)
    let mut i = sorted_edges.length() - 1
    while i >= 0 {
      let next_id = sorted_edges[i]
      if !array_contains_string(seen_nodes, next_id) {
        stack.push((next_id, clone_path_with(path, next_id)))
      }
      i = i - 1
    }
  }

  // Enforce strict closure invariant: every manifest-backed imported package MUST have been visited
  for edge in required_import_edges {
    let (src_pkg, edge_path, target_pkg, eff_mech, subj) = edge
    if !array_contains_string(visited_manifests, target_pkg) {
      violations.push({
        package_id: src_pkg,
        dependency_path: edge_path,
        capability: CapabilityKind::UnknownImport,
        mechanism: eff_mech,
        subject: subj,
        detail: "imported package manifest was not visited in transitive closure: " +
        target_pkg,
      })
    }
  }

  if !violations.is_empty() {
    let sorted_v = sort_violations(violations)
    let err_code = match primary_wasm_err {
      Some(c) =>
        if c == @ct.ProtocolErrorCode::ForbiddenCapability {
          c
        } else {
          // If any direct capability violation exists alongside a wasm error, prefer ForbiddenCapability
          let mut has_cap_viol = false
          for v in sorted_v {
            if v.capability != CapabilityKind::UnknownFeature ||
              c == @ct.ProtocolErrorCode::ForbiddenCapability {
              has_cap_viol = true
            }
          }
          if has_cap_viol {
            @ct.ProtocolErrorCode::ForbiddenCapability
          } else {
            c
          }
        }
      None => @ct.ProtocolErrorCode::ForbiddenCapability
    }
    return Err({
      error_code: err_code,
      violations: sorted_v,
      detail: "consensus package capability gate rejected " +
      sorted_v.length().to_string() +
      " violation(s)",
    })
  }

  Ok({
    root_package_id,
    checked_packages: sort_strings_lex(visited_manifests),
    checked_wasm_digests: wasm_digests,
    policy_version: CRYPTO_VM_VERSION,
  })
}
