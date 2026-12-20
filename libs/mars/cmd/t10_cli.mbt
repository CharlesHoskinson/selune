///|
/// Native CLI subcommands for T10 (`Q12-01`, `Q12-02`, `Q12-03`):
/// - `check-ffi-contracts` (`Q12-01`): validates an `FFIBoundaryManifest` JSON
///   file (`silverfire-ffi-contracts/1`) and optionally binds MoonBit `extern`
///   FFI declarations (`--source <file.mbt>`) and/or MARS rows (`--mars <file.mars>`)
///   against declared named foreign contracts.
/// - `discharge-foreign-contract` (`Q12-02`, `Q12-03`): verifies a real decoded
///   `silverfire-evidence/2` EasyCrypt discharge `Receipt` JSON file against an
///   independent gate context (same-tree OID, clean tree, exact `Backend::EasyCrypt`,
///   exact `proved` verdict, pinned `ToolchainDigest`, x86-64 `jasminc 2026.09.1`
///   binary sha256, and exact 5-field ABI/representation/alias/memory/result match).

///|
fn t10_json_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for ch in s {
    match ch {
      '"' => sb.write_string("\\\"")
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      '\t' => sb.write_string("\\t")
      _ => sb.write_char(ch)
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn t10_parse_nonneg_int(raw : String) -> Int? {
  let t = trim_str(raw)
  if t == "" {
    return None
  }
  let mut acc = 0
  for i = 0; i < t.length(); i = i + 1 {
    let cu = t.code_unit_at(i).to_int()
    if cu < 0x30 || cu > 0x39 {
      return None
    }
    acc = acc * 10 + (cu - 0x30)
  }
  Some(acc)
}

///|
fn t10_format_ffi_source_text(
  manifest : @checker.FFIBoundaryManifest,
  report : @checker.FFISourceCheckReport,
) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("manifest: ")
  sb.write_string(manifest.manifest_name)
  sb.write_string(" (boundaries=")
  sb.write_string(manifest.boundaries.length().to_string())
  sb.write_string(", target_arch=")
  sb.write_string(manifest.target_arch)
  sb.write_string(", jasminc=")
  sb.write_string(manifest.required_jasminc_version)
  sb.write_string(")\n")
  sb.write_string("verdict: ")
  sb.write_string(report.verdict.to_wire_string())
  sb.write_string(" (decls=")
  sb.write_string(report.decl_count.to_string())
  sb.write_string(", bound=")
  sb.write_string(report.bound_count.to_string())
  sb.write_string(", rejected=")
  sb.write_string(report.rejected_count.to_string())
  sb.write_string(")\n")
  for r in report.reasons {
    sb.write_string("  - ")
    sb.write_string(r)
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
fn t10_format_discharge_text(res : @checker.ForeignDischargeResult) -> String {
  let sb = StringBuilder(capacity=256)
  sb.write_string("contract: ")
  sb.write_string(res.boundary.contract_name)
  sb.write_string(" (symbol=")
  sb.write_string(res.boundary.symbol_name)
  sb.write_string(")\n")
  sb.write_string("verdict: ")
  sb.write_string(res.verdict.to_wire_string())
  sb.write_string("\nstatus: ")
  sb.write_string(res.status.to_wire_string())
  sb.write_string("\ndischarged: ")
  sb.write_string(if res.ok && res.status == @checker.DischargedL2 { "true" } else { "false" })
  sb.write_string("\nlevel: ")
  sb.write_string(res.evidence_level.to_wire_string())
  sb.write_string("\nevidence_level: ")
  sb.write_string(res.evidence_level.to_wire_string())
  sb.write_string(" (target=")
  sb.write_string(res.target_level.to_wire_string())
  sb.write_string(", release_obligation=")
  sb.write_string(if res.is_release_obligation { "true" } else { "false" })
  sb.write_string(")\n")
  if !res.rejection_codes.is_empty() {
    sb.write_string("rejection_codes: ")
    for i = 0; i < res.rejection_codes.length(); i = i + 1 {
      if i > 0 {
        sb.write_string(", ")
      }
      sb.write_string(res.rejection_codes[i].to_wire_string())
    }
    sb.write_char('\n')
  }
  if res.verified_proof_declaration != "" {
    sb.write_string("verified_tree_sha: ")
    sb.write_string(res.verified_tree_sha)
    sb.write_string("\nverified_source_digest: ")
    sb.write_string(res.verified_source_digest)
    sb.write_string("\nverified_proof_declaration: ")
    sb.write_string(res.verified_proof_declaration)
    sb.write_string(" (")
    sb.write_string(res.verified_proof_file)
    sb.write_string(")\n")
  }
  for r in res.reasons {
    sb.write_string("  - ")
    sb.write_string(r)
    sb.write_char('\n')
  }
  sb.to_string()
}

///|
/// Static manifest inspection subcommand (`inspect-ffi-manifest` / `check-ffi-manifest`),
/// strictly separated from foreign discharge (`W2-05`). Validates manifest JSON,
/// provisional-given status, canonical digests, and optionally verifies real
/// exported `.jazz`/C symbol signatures under `--repo-root <dir>`.
/// Always reports `mode="manifest-inspection"`, `discharged=false`, `evidence_level="L0"`.
fn exec_inspect_ffi_manifest(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 inspect-ffi-manifest --manifest <ffi_contracts.json> [--repo-root <dir>] [--format json|text]"
  let mut manifest_path = ""
  let mut repo_root = ""
  let mut json_mode = true
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--manifest" && i + 1 < args.length() {
      manifest_path = args[i + 1]
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root = args[i + 1]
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
    } else if a == "--help" || a == "-h" {
      return (0, usage)
    } else {
      return (2, "error: unknown flag '" + a + "' for inspect-ffi-manifest")
    }
  }
  if manifest_path == "" {
    return (2, usage)
  }
  let manifest_raw = @fs.read_file_to_string(manifest_path) catch {
    _ =>
      return (
        2, "Q12-01: cannot read FFI contracts manifest '" + manifest_path + "'",
      )
  }
  let manifest = match @checker.decode_ffi_boundary_manifest_json(manifest_raw) {
    Ok(m) => m
    Err(e) =>
      if json_mode {
        return (
          1,
          "{\"mode\":\"manifest-inspection\",\"ok\":false,\"verdict\":\"failed\",\"discharged\":false,\"evidence_level\":\"L0\",\"reasons\":[" +
          t10_json_escape(e) +
          "]}",
        )
      } else {
        return (1, e)
      }
  }
  let reasons : Array[String] = []
  let mut artifacts_checked = 0
  if repo_root != "" {
    for b in manifest.boundaries {
      let art_path = if repo_root.has_suffix("/") {
        repo_root + b.jasmin_source
      } else {
        repo_root + "/" + b.jasmin_source
      }
      let art_txt = @fs.read_file_to_string(art_path) catch {
        _ => {
          reasons.push(
            "W2-05: missing linked artifact '" +
            art_path +
            "' for boundary '" +
            b.contract_name +
            "'",
          )
          continue
        }
      }
      match @checker.parse_linked_artifact_symbol(art_path, art_txt, b.symbol_name) {
        Err(e) => reasons.push(e)
        Ok(sym) => {
          artifacts_checked = artifacts_checked + 1
          let (s_ok, a_ok, l_ok, m_ok, r_ok, _, a_reasons) = @checker.verify_linked_artifact_contract(
            sym, b,
          )
          if !(s_ok && a_ok && l_ok && m_ok && r_ok) {
            for msg in a_reasons {
              reasons.push(msg)
            }
          }
        }
      }
    }
  }
  let ok = manifest.boundaries.length() > 0 && reasons.is_empty()
  if json_mode {
    let sb = StringBuilder(capacity=256)
    sb.write_string("{\"mode\":\"manifest-inspection\",\"schema\":")
    sb.write_string(t10_json_escape(manifest.schema))
    sb.write_string(",\"manifest_name\":")
    sb.write_string(t10_json_escape(manifest.manifest_name))
    sb.write_string(",\"boundary_count\":")
    sb.write_string(manifest.boundaries.length().to_string())
    sb.write_string(",\"artifacts_checked\":")
    sb.write_string(artifacts_checked.to_string())
    sb.write_string(",\"ok\":")
    sb.write_string(if ok { "true" } else { "false" })
    sb.write_string(",\"verdict\":")
    sb.write_string(t10_json_escape(if ok { "passed" } else { "failed" }))
    sb.write_string(",\"discharged\":false,\"evidence_level\":\"L0\",\"reasons\":[")
    for idx = 0; idx < reasons.length(); idx = idx + 1 {
      if idx > 0 {
        sb.write_char(',')
      }
      sb.write_string(t10_json_escape(reasons[idx]))
    }
    sb.write_string("]}")
    (if ok { 0 } else { 1 }, sb.to_string())
  } else {
    let sb = StringBuilder(capacity=256)
    sb.write_string("mode: manifest-inspection (not discharge; evidence_level=L0)\n")
    sb.write_string("manifest: ")
    sb.write_string(manifest.manifest_name)
    sb.write_string(" (boundaries=")
    sb.write_string(manifest.boundaries.length().to_string())
    sb.write_string(", artifacts_checked=")
    sb.write_string(artifacts_checked.to_string())
    sb.write_string(")\nverdict: ")
    sb.write_string(if ok { "passed\n" } else { "failed\n" })
    for r in reasons {
      sb.write_string("  - ")
      sb.write_string(r)
      sb.write_char('\n')
    }
    (if ok { 0 } else { 1 }, sb.to_string())
  }
}

///|
fn exec_check_ffi_contracts(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 check-ffi-contracts --manifest <ffi_contracts.json> (--source <file.mbt>... | --mars <file.mars>) [--repo-root <dir>] [--format json|text]"
  let mut manifest_path = ""
  let source_paths : Array[String] = []
  let mut mars_path = ""
  let mut repo_root = ""
  let mut json_mode = true
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--manifest" && i + 1 < args.length() {
      manifest_path = args[i + 1]
      i = i + 2
    } else if a == "--source" && i + 1 < args.length() {
      source_paths.push(args[i + 1])
      i = i + 2
    } else if a == "--mars" && i + 1 < args.length() {
      mars_path = args[i + 1]
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root = args[i + 1]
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
    } else if a == "--help" || a == "-h" {
      return (0, usage)
    } else {
      return (2, "error: unknown flag '" + a + "' for check-ffi-contracts")
    }
  }
  if manifest_path == "" {
    return (2, usage)
  }
  let manifest_raw = @fs.read_file_to_string(manifest_path) catch {
    _ =>
      return (
        2, "Q12-01: cannot read FFI contracts manifest '" + manifest_path + "'",
      )
  }
  let manifest = match @checker.decode_ffi_boundary_manifest_json(manifest_raw) {
    Ok(m) => m
    Err(e) =>
      if json_mode {
        return (
          1,
          "{\"ok\":false,\"verdict\":\"failed\",\"reasons\":[" +
          t10_json_escape(e) +
          "]}",
        )
      } else {
        return (1, e)
      }
  }
  let all_results : Array[@checker.FFIBindingCheckResult] = []
  let all_reasons : Array[String] = []
  let mut total_decls = 0
  let mut total_bound = 0
  let mut total_rejected = 0

  for sp in source_paths {
    let src_txt = @fs.read_file_to_string(sp) catch {
      _ =>
        return (2, "Q12-01: cannot read MoonBit source file '" + sp + "'")
    }
    let rep = @checker.check_moonbit_ffi_source(sp, src_txt, manifest)
    total_decls = total_decls + rep.decl_count
    total_bound = total_bound + rep.bound_count
    total_rejected = total_rejected + rep.rejected_count
    for r in rep.results {
      all_results.push(r)
      if r.ok && repo_root != "" {
        match r.bound_boundary {
          Some(b) => {
            let art_path = if repo_root.has_suffix("/") {
              repo_root + b.jasmin_source
            } else {
              repo_root + "/" + b.jasmin_source
            }
            let art_txt = @fs.read_file_to_string(art_path) catch {
              _ => {
                total_rejected = total_rejected + 1
                all_reasons.push(
                  "W2-05: cannot read linked artifact '" + art_path + "'",
                )
                continue
              }
            }
            match
              @checker.parse_linked_artifact_symbol(
                art_path, art_txt, b.symbol_name,
              ) {
              Err(e) => {
                total_rejected = total_rejected + 1
                all_reasons.push(e)
              }
              Ok(sym) => {
                let (s_ok, a_ok, l_ok, m_ok, r_ok, _, a_reasons) = @checker.verify_linked_artifact_contract(
                  sym, b,
                )
                if !(s_ok && a_ok && l_ok && m_ok && r_ok) {
                  total_rejected = total_rejected + 1
                  for msg in a_reasons {
                    all_reasons.push(msg)
                  }
                }
              }
            }
          }
          None => ()
        }
      }
    }
    for msg in rep.reasons {
      all_reasons.push(msg)
    }
  }

  if mars_path != "" {
    let mars_txt = @fs.read_file_to_string(mars_path) catch {
      _ => return (2, "Q12-01: cannot read MARS file '" + mars_path + "'")
    }
    let doc = @syntax.parse_mars(mars_path, mars_txt)
    let cres = @checker.check_document(doc, @checker.CheckContext::empty())
    let mrep = @checker.check_mars_ffi_contract_rows(cres, manifest)
    total_decls = total_decls + mrep.decl_count
    total_bound = total_bound + mrep.bound_count
    total_rejected = total_rejected + mrep.rejected_count
    for r in mrep.results {
      all_results.push(r)
    }
    for msg in mrep.reasons {
      all_reasons.push(msg)
    }
  }

  if total_decls == 0 || total_bound == 0 {
    all_reasons.push(
      "W2-05: check-ffi-contracts requires at least one bound MoonBit --source or --mars FFI declaration (got decls=" +
      total_decls.to_string() +
      ", bound=" +
      total_bound.to_string() +
      "); use inspect-ffi-manifest for static manifest inspection",
    )
  }
  let ok = total_decls > 0 && total_bound > 0 && total_rejected == 0
  let agg : @checker.FFISourceCheckReport = {
    ok,
    verdict: if ok { @checker.Passed } else { @checker.Failed },
    decl_count: total_decls,
    bound_count: total_bound,
    rejected_count: total_rejected,
    results: all_results,
    reasons: all_reasons,
  }
  let out = if json_mode {
    @checker.encode_ffi_source_check_report_json(manifest, agg)
  } else {
    t10_format_ffi_source_text(manifest, agg)
  }
  (if ok { 0 } else { 1 }, out)
}

///|
fn exec_discharge_foreign_contract(args : Array[String]) -> (Int32, String) {
  let usage = "Usage: mars1 discharge-foreign-contract --manifest <ffi_contracts.json> --contract <name> --source <file.mbt> (--artifact <file.jazz|.c> | --repo-root <dir>) [--proof-file <file.ec>] --receipt <easycrypt_receipt.json> --expected-theorem <name> (--toolchain-lock <path> | --toolchain-digest <digest>) --tree <oid> --jasminc-sha256 <64-hex> [--source-digest <64-hex>] [--jasminc-version <ver>] [--target-arch <arch>] [--dirty-count <n>] [--format json|text]"
  let mut manifest_path = ""
  let mut contract_name = ""
  let mut source_path = ""
  let mut artifact_path = ""
  let mut proof_file_override = ""
  let mut repo_root = ""
  let mut receipt_path = ""
  let mut expected_theorem = ""
  let mut source_digest = ""
  let mut toolchain_lock = ""
  let lane_locks : Array[String] = []
  let mut toolchain_digest = ""
  let mut tree_sha = ""
  let mut jasminc_sha256 = ""
  let mut jasminc_version = @checker.JASMIN_LANE_PINNED_VERSION
  let mut target_arch = @checker.JASMIN_LANE_TARGET_ARCH_X86_64
  let mut dirty_count = 0
  let mut json_mode = true
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--manifest" && i + 1 < args.length() {
      manifest_path = args[i + 1]
      i = i + 2
    } else if a == "--contract" && i + 1 < args.length() {
      contract_name = args[i + 1]
      i = i + 2
    } else if a == "--source" && i + 1 < args.length() {
      source_path = args[i + 1]
      i = i + 2
    } else if a == "--artifact" && i + 1 < args.length() {
      artifact_path = args[i + 1]
      i = i + 2
    } else if a == "--proof-file" && i + 1 < args.length() {
      proof_file_override = args[i + 1]
      i = i + 2
    } else if a == "--repo-root" && i + 1 < args.length() {
      repo_root = args[i + 1]
      i = i + 2
    } else if a == "--receipt" && i + 1 < args.length() {
      receipt_path = args[i + 1]
      i = i + 2
    } else if a == "--expected-theorem" && i + 1 < args.length() {
      expected_theorem = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--source-digest" && i + 1 < args.length() {
      source_digest = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--toolchain-lock" && i + 1 < args.length() {
      toolchain_lock = args[i + 1]
      i = i + 2
    } else if a == "--lane-lock" && i + 1 < args.length() {
      lane_locks.push(args[i + 1])
      i = i + 2
    } else if a == "--toolchain-digest" && i + 1 < args.length() {
      toolchain_digest = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_sha = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--jasminc-sha256" && i + 1 < args.length() {
      jasminc_sha256 = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--jasminc-version" && i + 1 < args.length() {
      jasminc_version = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--target-arch" && i + 1 < args.length() {
      target_arch = trim_str(args[i + 1])
      i = i + 2
    } else if a == "--dirty-count" && i + 1 < args.length() {
      match t10_parse_nonneg_int(args[i + 1]) {
        Some(n) => dirty_count = n
        None =>
          return (
            2, "Q12-02: --dirty-count must be a non-negative integer",
          )
      }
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
    } else if a == "--help" || a == "-h" {
      return (0, usage)
    } else {
      return (
        2, "error: unknown flag '" + a + "' for discharge-foreign-contract",
      )
    }
  }
  if manifest_path == "" || contract_name == "" || receipt_path == "" {
    return (2, usage)
  }
  let manifest_raw = @fs.read_file_to_string(manifest_path) catch {
    _ =>
      return (
        2, "Q12-01: cannot read FFI contracts manifest '" + manifest_path + "'",
      )
  }
  let manifest = match @checker.decode_ffi_boundary_manifest_json(manifest_raw) {
    Ok(m) => m
    Err(e) => return (1, e)
  }
  let boundary = match manifest.find_contract(contract_name) {
    Some(b) => b
    None =>
      return (
        1,
        "Q12-01: foreign contract '" +
        contract_name +
        "' not found in manifest '" +
        manifest_path +
        "'",
      )
  }
  let receipt_raw = @fs.read_file_to_string(receipt_path) catch {
    _ =>
      return (
        2, "Q12-02: cannot read EasyCrypt discharge receipt '" + receipt_path + "'",
      )
  }
  let resolved_tc = if toolchain_digest != "" {
    toolchain_digest
  } else if toolchain_lock != "" {
    match t08_compute_toolchain_digest(toolchain_lock, lane_locks~) {
      Ok(d) => d
      Err(e) => return (2, e)
    }
  } else {
    return (
      2,
      "Q12-02: require --toolchain-lock <path> or --toolchain-digest <digest>",
    )
  }
  let resolved_tree = if tree_sha != "" {
    tree_sha
  } else {
    match rm_resolve_git_tree_oid(path_dirname(host_realpath(manifest_path))) {
      Ok(t) => t
      Err(e) => return (2, "Q12-02: cannot resolve git tree OID: " + e)
    }
  }
  // W2-05: NEVER fall back source_digest to boundary.contract_digest!
  // Always hash the ACTUAL declaration bytes, ACTUAL linked artifact bytes,
  // and ACTUAL EasyCrypt proof input file bytes on the selected tree!
  let mut actual_decl_sha = ""
  let mut linked_symbol : @checker.LinkedSymbolEvidence? = None
  let resolved_art_path = if artifact_path != "" {
    artifact_path
  } else if repo_root != "" {
    if repo_root.has_suffix("/") {
      repo_root + boundary.jasmin_source
    } else {
      repo_root + "/" + boundary.jasmin_source
    }
  } else {
    ""
  }
  if source_path != "" {
    match sha256_file_hex(source_path) {
      Ok(h) => actual_decl_sha = h
      Err(_) => ()
    }
  }
  let resolved_source_digest = if source_digest != "" {
    source_digest
  } else {
    actual_decl_sha
  }
  if source_path != "" && resolved_art_path != "" {
    let src_txt = @fs.read_file_to_string(source_path) catch {
      _ => ""
    }
    let art_txt = @fs.read_file_to_string(resolved_art_path) catch {
      _ => ""
    }
    let art_raw_sha = match sha256_file_hex(resolved_art_path) {
      Ok(h) => h
      Err(_) => ""
    }
    if src_txt != "" && art_txt != "" && actual_decl_sha != "" && art_raw_sha != "" {
      let decls = @checker.parse_moonbit_ffi_declarations(source_path, src_txt)
      let mut found_decl : @checker.MoonBitFfiDecl? = None
      for d in decls {
        let matches_contract = match d.foreign_contract_name {
          Some(cn) => cn.trim().to_owned() == boundary.contract_name
          None => false
        }
        if matches_contract || d.symbol_name == boundary.symbol_name {
          found_decl = Some({ ..d, source_sha256: actual_decl_sha })
          break
        }
      }
      match
        (
          found_decl,
          @checker.parse_linked_artifact_symbol(
            resolved_art_path,
            art_txt,
            boundary.symbol_name,
          ),
        ) {
        (Some(d), Ok(a)) =>
          linked_symbol = Some({
            moonbit_decl: d,
            artifact: { ..a, artifact_sha256: art_raw_sha },
          })
        _ => ()
      }
    }
  }
  // Resolve & hash actual EasyCrypt proof input file bytes on the selected tree
  let resolved_proof_path = if proof_file_override != "" {
    proof_file_override
  } else if repo_root != "" {
    match @checker.decode_easycrypt_discharge_receipt_json(receipt_raw) {
      Ok(dec_rec) =>
        if dec_rec.easycrypt_proof_file != "" {
          if repo_root.has_suffix("/") {
            repo_root + dec_rec.easycrypt_proof_file
          } else {
            repo_root + "/" + dec_rec.easycrypt_proof_file
          }
        } else {
          ""
        }
      Err(_) => ""
    }
  } else {
    ""
  }
  let actual_proof_sha = if resolved_proof_path != "" {
    match sha256_file_hex(resolved_proof_path) {
      Ok(h) => h
      Err(_) => ""
    }
  } else {
    ""
  }
  let gate_ctx : @checker.ForeignDischargeGateContext = {
    expected_tree_sha: resolved_tree,
    expected_toolchain_digest: resolved_tc,
    expected_target_arch: target_arch,
    expected_jasminc_version: jasminc_version,
    expected_jasminc_binary_sha256: jasminc_sha256,
    gate_dirty_count: dirty_count,
    expected_easycrypt_theorem: expected_theorem,
    expected_source_digest: resolved_source_digest,
    expected_proof_digest: actual_proof_sha,
    linked_symbol,
  }
  let res = @checker.discharge_foreign_contract_from_json(
    boundary, receipt_raw, gate_ctx,
  )
  let out = if json_mode {
    @checker.encode_foreign_discharge_result_json(res)
  } else {
    t10_format_discharge_text(res)
  }
  (if res.ok { 0 } else { 1 }, out)
}
