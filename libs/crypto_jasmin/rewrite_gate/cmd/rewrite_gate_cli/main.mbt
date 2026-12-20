///|
/// Native CLI binary (`rewrite_gate_cli`) for Silverfire v1.0.0 Stage 5/6
/// Jasmin Rewrite Gate (`Q12-04`..`Q12-20`).

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder(capacity=s.length() + 4)
  sb.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let ch = s[i]
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else {
      sb.write_char(Int::unsafe_to_char(ch.to_int()))
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
fn json_str_array(items : Array[String]) -> String {
  let sb = StringBuilder()
  sb.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(json_escape(items[i]))
  }
  sb.write_char(']')
  sb.to_string()
}

///|
fn find_flag(args : Array[String], flag : String) -> String {
  for i = 0; i + 1 < args.length(); i = i + 1 {
    if args[i] == flag {
      return args[i + 1]
    }
  }
  ""
}

///|
fn print_usage() -> Unit {
  println(
    "Usage: rewrite_gate_cli <subcommand> [options]\n" +
    "Local checker-cell, digest-pin, pack, SLH, assembly-diff, feedback, and candidate verifier.\n" +
    "Note: Does NOT execute jasminc/jasmin-ct/jasmin2ec/easycrypt (NEEDS-RUN when unavailable).\n" +
    "Subcommands:\n" +
    "  check-ro --dir <checker_cell_dir>\n" +
    "  check-ref --jazz <path> --jazz-sha256 <hex> --ec <path> --ec-sha256 <hex>\n" +
    "  check-lane --arch <arch> --jasminc-version <ver> --jasminc-bin <path> --pinned-sha256 <hex>\n" +
    "  check-pack --pack <crypto_domain_pack.json>\n" +
    "  check-slh --ref-jazz <path> --cand-jazz <path>\n" +
    "  diff-instr --ref-jazz <path> --cand-jazz <path> --ref-asm <path> --cand-asm <path>\n" +
    "  check-feedback --json <path>\n" +
    "  check-candidate --policy <policy.json> --bundle <bundle.json> --reads-dir <dir> --attachments-dir <dir>",
  )
}

///|
fn cli_dirname(path : String) -> String {
  let mut last_sep = -1
  for i = 0; i < path.length(); i = i + 1 {
    if path[i] == '/' || path[i] == '\\' {
      last_sep = i
    }
  }
  if last_sep < 0 {
    "."
  } else if last_sep == 0 {
    "/"
  } else {
    path[0:last_sep].to_owned()
  }
}

///|
fn cli_json_str(obj : Map[String, Json], key : String) -> String {
  match obj.get(key) {
    Some(String(s)) => s
    _ => ""
  }
}

///|
fn cli_json_str_array(obj : Map[String, Json], key : String) -> Array[String] {
  let out : Array[String] = []
  match obj.get(key) {
    Some(Array(items)) =>
      for item in items {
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
fn cli_json_obj(obj : Map[String, Json], key : String) -> Map[String, Json]? {
  match obj.get(key) {
    Some(Object(m)) => Some(m)
    _ => None
  }
}

///|
fn load_reads_dir_rec(
  root_dir : String,
  rel_prefix : String,
  rs : @ev.ReadStore,
) -> Result[Unit, String] {
  let cur_dir = if rel_prefix == "" {
    root_dir
  } else {
    root_dir + "/" + rel_prefix
  }
  let entries = @fs.read_dir(cur_dir) catch {
    _ => return Err("cannot read --reads-dir '" + cur_dir + "'")
  }
  for name in entries {
    let full = cur_dir + "/" + name
    let rel = if rel_prefix == "" { name } else { rel_prefix + "/" + name }
    if (@fs.is_dir(full) catch { _ => false }) {
      match load_reads_dir_rec(root_dir, rel, rs) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if (@fs.is_file(full) catch { _ => false }) {
      let bytes = @fs.read_file_to_bytes(full) catch {
        _ => return Err("cannot read file '" + full + "'")
      }
      rs.put_unverified_raw(rel, bytes)
    }
  }
  Ok(())
}

///|
fn load_attachments_dir_rec(
  cur_dir : String,
  att : @ev.AttachmentStore,
) -> Result[Unit, String] {
  let entries = @fs.read_dir(cur_dir) catch {
    _ => return Err("cannot read --attachments-dir '" + cur_dir + "'")
  }
  for name in entries {
    let full = cur_dir + "/" + name
    if (@fs.is_dir(full) catch { _ => false }) {
      match load_attachments_dir_rec(full, att) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if (@fs.is_file(full) catch { _ => false }) {
      let raw = @fs.read_file_to_bytes(full) catch {
        _ => return Err("cannot read attachment '" + full + "'")
      }
      let sha = @ev.sha256_bytes_hex(raw)
      att.put_unverified_raw(sha, raw)
      if @ev.is_raw_sha256_hex(name) && name != sha {
        att.put_unverified_raw(name, raw)
      }
    }
  }
  Ok(())
}

///|
fn resolve_receipt_bytes(
  raw_path : String,
  bundle_dir : String,
  reads_dir : String,
) -> Result[Bytes?, String] {
  let p = raw_path.trim().to_owned()
  if p == "" {
    return Ok(None)
  }
  let candidates : Array[String] = if p.has_prefix("/") {
    [p]
  } else {
    [bundle_dir + "/" + p, reads_dir + "/" + p, p]
  }
  for cand in candidates {
    if (@fs.is_file(cand) catch { _ => false }) {
      let bs = @fs.read_file_to_bytes(cand) catch {
        _ => return Err("cannot read receipt file '" + cand + "'")
      }
      return Ok(Some(bs))
    }
  }
  Err("receipt file not found: '" + p + "'")
}

///|
fn read_store_utf8(rs : @ev.ReadStore, path : String) -> String {
  if path == "" {
    return ""
  }
  match rs.get_raw(path) {
    Some(b) => @utf8.decode(b) catch { _ => "" }
    None => ""
  }
}

///|
fn policy_reject_json(diag_code : String, msg : String) -> (Int, String) {
  (
    1,
    "{\"ok\":false,\"accepted\":false,\"status\":\"REJECTED\",\"verdict\":\"failed\",\"awarded_level\":\"L0\",\"evidence_level\":\"L0\",\"diagnostics\":[" +
    json_escape(diag_code + ": " + msg) +
    "]}",
  )
}

///|
fn run_check_candidate(
  policy_path : String,
  bundle_path : String,
  reads_dir : String,
  attachments_dir : String,
) -> (Int, String) {
  let clean_policy = policy_path.trim().to_owned()
  if clean_policy == "" {
    return policy_reject_json(
      "Q12-04[missing-checker-policy]",
      "check-candidate requires independent checker-owned --policy <policy.json> supplying trusted_issuers, trust_catalog, and config",
    )
  }
  if bundle_path == "" {
    return (2, "{\"ok\":false,\"error\":\"missing --bundle\"}")
  }
  if reads_dir == "" {
    return (2, "{\"ok\":false,\"error\":\"missing --reads-dir\"}")
  }
  if attachments_dir == "" {
    return (2, "{\"ok\":false,\"error\":\"missing --attachments-dir\"}")
  }
  if clean_policy == bundle_path.trim().to_owned() {
    return policy_reject_json(
      "Q12-04[missing-checker-policy]",
      "--policy must be an independent checker-owned policy file, not the untrusted --bundle file",
    )
  }
  let policy_text = @fs.read_file_to_string(clean_policy) catch {
    _ =>
      return policy_reject_json(
        "Q12-04[missing-checker-policy]",
        "cannot read checker-owned --policy '" + clean_policy + "'",
      )
  }
  let policy_parsed = @json.parse(policy_text) catch {
    _ =>
      return policy_reject_json(
        "Q12-04[missing-checker-policy]",
        "invalid JSON in --policy '" + clean_policy + "'",
      )
  }
  let policy_root = match policy_parsed {
    Object(m) => m
    _ =>
      return policy_reject_json(
        "Q12-04[missing-checker-policy]",
        "--policy root must be a JSON object",
      )
  }
  let policy_schema = cli_json_str(policy_root, "schema")
  if policy_schema != "silverfire-jasmin-rewrite-policy/1" {
    return policy_reject_json(
      "Q12-04[missing-checker-policy]",
      "unsupported policy schema '" +
      policy_schema +
      "' (expected silverfire-jasmin-rewrite-policy/1)",
    )
  }

  let bundle_text = @fs.read_file_to_string(bundle_path) catch {
    _ =>
      return (
        2,
        "{\"ok\":false,\"error\":" +
        json_escape("cannot read bundle '" + bundle_path + "'") +
        "}",
      )
  }
  let parsed = @json.parse(bundle_text) catch {
    _ => return (2, "{\"ok\":false,\"error\":\"invalid JSON in --bundle\"}")
  }
  let root = match parsed {
    Object(m) => m
    _ =>
      return (2, "{\"ok\":false,\"error\":\"bundle root must be a JSON object\"}")
  }
  let schema = cli_json_str(root, "schema")
  if schema != "silverfire-jasmin-rewrite-bundle/1" {
    return (
      2,
      "{\"ok\":false,\"error\":" +
      json_escape(
        "unsupported bundle schema '" +
        schema +
        "' (expected silverfire-jasmin-rewrite-bundle/1)",
      ) +
      "}",
    )
  }
  let rs = @ev.ReadStore::new()
  match load_reads_dir_rec(reads_dir, "", rs) {
    Ok(_) => ()
    Err(msg) =>
      return (2, "{\"ok\":false,\"error\":" + json_escape(msg) + "}")
  }
  let att = @ev.AttachmentStore::new()
  match load_attachments_dir_rec(attachments_dir, att) {
    Ok(_) => ()
    Err(msg) =>
      return (2, "{\"ok\":false,\"error\":" + json_escape(msg) + "}")
  }

  // Authority boundary (W4-05): read trusted_issuers, trust_catalog, and config
  // (including expected_envelopes) EXCLUSIVELY from checker-owned --policy,
  // completely ignoring any self-supplied copies inside --bundle.
  let issuers = @ev.IssuerRegistry::new()
  let mut issuer_count = 0
  match policy_root.get("trusted_issuers") {
    Some(Object(ti)) => {
      for id in cli_json_str_array(ti, "backend_lanes") {
        if id != "" {
          issuers.register_backend_lane(id)
          issuer_count = issuer_count + 1
        }
      }
      for id in cli_json_str_array(ti, "master_coordinators") {
        if id != "" {
          issuers.register_master_coordinator(id)
          issuer_count = issuer_count + 1
        }
      }
    }
    Some(Array(items)) =>
      for item in items {
        match item {
          String(spec) =>
            if spec.has_prefix("backend:") {
              let id = spec[8:].to_owned()
              if id != "" {
                issuers.register_backend_lane(id)
                issuer_count = issuer_count + 1
              }
            } else if spec.has_prefix("coordinator:") {
              let id = spec[12:].to_owned()
              if id != "" {
                issuers.register_master_coordinator(id)
                issuer_count = issuer_count + 1
              }
            } else if spec != "" {
              issuers.register_backend_lane(spec)
              issuer_count = issuer_count + 1
            }
          _ => ()
        }
      }
    _ => ()
  }
  if issuer_count == 0 {
    return policy_reject_json(
      "Q12-04[missing-checker-policy]",
      "--policy must declare at least one trusted issuer in trusted_issuers",
    )
  }
  let tc_obj = match cli_json_obj(policy_root, "trust_catalog") {
    Some(m) => m
    None =>
      return policy_reject_json(
        "Q12-04[missing-checker-policy]",
        "missing trust_catalog object in --policy",
      )
  }
  let catalog_name = cli_json_str(tc_obj, "catalog_name")
  if catalog_name == "" {
    return policy_reject_json(
      "Q12-04[missing-checker-policy]",
      "missing catalog_name in --policy trust_catalog",
    )
  }
  let catalog_sha = {
    let h = cli_json_str(tc_obj, "catalog_sha256")
    if h == "" {
      @ev.sha256_utf8_hex(catalog_name)
    } else {
      h
    }
  }
  let verifier = @ev.GateVerifier::new(
    issuers~,
    trust_catalog=@ev.TrustCatalog::new(
      catalog_name~,
      catalog_sha256=catalog_sha,
    ),
  )

  let cfg_obj = match cli_json_obj(policy_root, "config") {
    Some(m) => m
    None =>
      return policy_reject_json(
        "Q12-04[missing-checker-policy]",
        "missing config object in --policy",
      )
  }
  let cand_obj = match cli_json_obj(root, "candidate") {
    Some(m) => m
    None =>
      return (
        2,
        "{\"ok\":false,\"error\":\"missing candidate object in bundle\"}",
      )
  }
  let env_obj = match cli_json_obj(cfg_obj, "expected_envelopes") {
    Some(m) => m
    None =>
      match cli_json_obj(policy_root, "expected_envelopes") {
        Some(m) => m
        None => Map([])
      }
  }
  let rcpt_obj = match cli_json_obj(cand_obj, "receipts") {
    Some(m) => m
    None => Map([])
  }

  let ref_jazz_path = cli_json_str(cfg_obj, "frozen_reference_jazz_path")
  let ref_ec_path = cli_json_str(cfg_obj, "frozen_reference_ec_path")
  let ref_bin_path = cli_json_str(cfg_obj, "frozen_reference_binary_path")
  let ref_asm_path = cli_json_str(cfg_obj, "frozen_reference_asm_path")
  let jasminc_bin_path = cli_json_str(cfg_obj, "pinned_jasminc_binary_path")
  let jasmin2ec_bin_path = cli_json_str(cfg_obj, "pinned_jasmin2ec_binary_path")
  let easycrypt_bin_path = cli_json_str(cfg_obj, "pinned_easycrypt_binary_path")

  let cfg : @rg.AuthoritativeReferenceConfig = {
    target_arch: cli_json_str(cfg_obj, "target_arch"),
    jasminc_version: cli_json_str(cfg_obj, "jasminc_version"),
    pinned_jasminc_sha256: cli_json_str(cfg_obj, "pinned_jasminc_sha256"),
    pinned_jasminc_binary_path: jasminc_bin_path,
    pinned_jasminc_binary_bytes: rs.get_raw(jasminc_bin_path),
    pinned_jasmin2ec_sha256: cli_json_str(cfg_obj, "pinned_jasmin2ec_sha256"),
    pinned_jasmin2ec_binary_path: jasmin2ec_bin_path,
    pinned_jasmin2ec_binary_bytes: rs.get_raw(jasmin2ec_bin_path),
    pinned_easycrypt_sha256: cli_json_str(cfg_obj, "pinned_easycrypt_sha256"),
    pinned_easycrypt_binary_path: easycrypt_bin_path,
    pinned_easycrypt_binary_bytes: rs.get_raw(easycrypt_bin_path),
    expected_tree_oid: cli_json_str(cfg_obj, "expected_tree_oid"),
    expected_toolchain_digest: cli_json_str(
      cfg_obj,
      "expected_toolchain_digest",
    ),
    frozen_reference_jazz_path: ref_jazz_path,
    frozen_reference_jazz_sha256: cli_json_str(
      cfg_obj,
      "frozen_reference_jazz_sha256",
    ),
    frozen_reference_ec_path: ref_ec_path,
    frozen_reference_ec_sha256: cli_json_str(
      cfg_obj,
      "frozen_reference_ec_sha256",
    ),
    frozen_reference_ec_bytes: rs.get_raw(ref_ec_path),
    frozen_reference_binary_path: ref_bin_path,
    frozen_reference_binary_sha256: cli_json_str(
      cfg_obj,
      "frozen_reference_binary_sha256",
    ),
    frozen_reference_binary_bytes: rs.get_raw(ref_bin_path),
    expected_equiv_goal_name: cli_json_str(cfg_obj, "expected_equiv_goal_name"),
    expected_equiv_theorem_sha256: cli_json_str(
      cfg_obj,
      "expected_equiv_theorem_sha256",
    ),
    frozen_reference_jazz_source: read_store_utf8(rs, ref_jazz_path),
    frozen_reference_asm_source: read_store_utf8(rs, ref_asm_path),
    reference_stack_zero_mode: cli_json_str(
      cfg_obj,
      "reference_stack_zero_mode",
    ),
    reference_compile_flags: cli_json_str_array(
      cfg_obj,
      "reference_compile_flags",
    ),
    build_env_id: cli_json_str(cfg_obj, "build_env_id"),
    expected_envelopes: {
      jasmin2ec_extract: cli_json_str(env_obj, "jasmin2ec_extract"),
      easycrypt_equiv: cli_json_str(env_obj, "easycrypt_equiv"),
      jasmin_ct_doit: cli_json_str(env_obj, "jasmin_ct_doit"),
      jasmin_ct_sct: cli_json_str(env_obj, "jasmin_ct_sct"),
      jasmin_checksafety: cli_json_str(env_obj, "jasmin_checksafety"),
      build_1: cli_json_str(env_obj, "build_1"),
      build_2: cli_json_str(env_obj, "build_2"),
      binary_erasure: cli_json_str(env_obj, "binary_erasure"),
      hw_diff_test: cli_json_str(env_obj, "hw_diff_test"),
    },
  }

  let bundle_dir = cli_dirname(bundle_path)
  let load_slot = fn(key : String) -> Result[Bytes?, String] {
    resolve_receipt_bytes(cli_json_str(rcpt_obj, key), bundle_dir, reads_dir)
  }
  let build_receipt_1 = match load_slot("build_1_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let build_receipt_2 = match load_slot("build_2_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let jasmin2ec_extract_receipt = match load_slot("jasmin2ec_extract_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let easycrypt_equiv_receipt = match load_slot("easycrypt_equiv_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let jasmin_ct_doit_receipt = match load_slot("jasmin_ct_doit_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let jasmin_ct_sct_receipt = match load_slot("jasmin_ct_sct_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let jasmin_checksafety_receipt = match load_slot("jasmin_checksafety_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let binary_erasure_receipt = match load_slot("binary_erasure_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }
  let hw_diff_test_receipt = match load_slot("hw_diff_test_path") {
    Ok(v) => v
    Err(e) => return (1, "{\"ok\":false,\"error\":" + json_escape(e) + "}")
  }

  let cand_jazz_path = cli_json_str(cand_obj, "candidate_jazz_path")
  let cand_asm_path = cli_json_str(cand_obj, "candidate_asm_path")
  let cand : @rg.CandidateSubmission = {
    candidate_id: cli_json_str(cand_obj, "candidate_id"),
    candidate_jazz_source: read_store_utf8(rs, cand_jazz_path),
    candidate_asm_source: read_store_utf8(rs, cand_asm_path),
    candidate_artifact_sha256: cli_json_str(
      cand_obj,
      "candidate_artifact_sha256",
    ),
    candidate_stack_zero_mode: cli_json_str(
      cand_obj,
      "candidate_stack_zero_mode",
    ),
    candidate_compile_flags: cli_json_str_array(
      cand_obj,
      "candidate_compile_flags",
    ),
    build_env_id_1: cli_json_str(cand_obj, "build_env_id_1"),
    build_artifact_sha256_1: cli_json_str(cand_obj, "build_artifact_sha256_1"),
    build_env_id_2: cli_json_str(cand_obj, "build_env_id_2"),
    build_artifact_sha256_2: cli_json_str(cand_obj, "build_artifact_sha256_2"),
    build_receipt_1,
    build_receipt_2,
    jasmin2ec_extract_receipt,
    easycrypt_equiv_receipt,
    jasmin_ct_doit_receipt,
    jasmin_ct_sct_receipt,
    jasmin_checksafety_receipt,
    binary_erasure_receipt,
    hw_diff_test_receipt,
  }

  let res = @rg.evaluate_rewrite_gate(
    cfg,
    cand,
    verifier,
    att,
    read_store=Some(rs),
  )
  let out = "{\"ok\":" +
    res.accepted.to_string() +
    ",\"accepted\":" +
    res.accepted.to_string() +
    ",\"status\":" +
    json_escape(res.status.as_str()) +
    ",\"verdict\":" +
    json_escape(res.verdict.as_str()) +
    ",\"awarded_level\":" +
    json_escape(res.evidence_level.as_str()) +
    ",\"evidence_level\":" +
    json_escape(res.evidence_level.as_str()) +
    ",\"candidate_source_sha256\":" +
    json_escape(res.candidate_source_sha256) +
    ",\"candidate_artifact_sha256\":" +
    json_escape(res.candidate_artifact_sha256) +
    ",\"missing_observations\":" +
    json_str_array(res.missing_observations) +
    ",\"new_instructions\":" +
    json_str_array(res.new_instructions) +
    ",\"missing_slh_operators\":" +
    json_str_array(res.missing_slh_operators) +
    ",\"diagnostics\":" +
    json_str_array(res.diagnostics) +
    "}"
  (if res.accepted { 0 } else { 1 }, out)
}

///|
pub fn run_cli(args : Array[String]) -> (Int, String) {
  if args.length() < 2 || args[1] == "--help" || args[1] == "-h" {
    return (
      0,
      "rewrite_gate_cli: check-ro | check-ref | check-lane | check-pack | check-slh | diff-instr | check-feedback | check-candidate",
    )
  }
  let sub = args[1]
  match sub {
    "check-ro" => {
      let dir = find_flag(args, "--dir")
      if dir == "" {
        return (2, "{\"ok\":false,\"error\":\"missing --dir\"}")
      }
      let res = @rg.verify_checker_cell_readonly(dir)
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"dir_write_bits\":" +
        res.dir_write_bits.to_string() +
        ",\"file_write_bits\":" +
        res.file_write_bits.to_string() +
        ",\"write_probe_denied\":" +
        res.write_probe_denied.to_string() +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-ref" => {
      let jazz = find_flag(args, "--jazz")
      let jazz_sha = find_flag(args, "--jazz-sha256")
      let ec = find_flag(args, "--ec")
      let ec_sha = find_flag(args, "--ec-sha256")
      let res = @rg.verify_frozen_reference_digests_on_disk(
        jazz, jazz_sha, ec, ec_sha,
      )
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"actual_jazz_sha256\":" +
        json_escape(res.actual_jazz_sha256) +
        ",\"actual_ec_sha256\":" +
        json_escape(res.actual_ec_sha256) +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-lane" => {
      let arch = find_flag(args, "--arch")
      let ver = find_flag(args, "--jasminc-version")
      let bin_path = find_flag(args, "--jasminc-bin")
      let pin = find_flag(args, "--pinned-sha256")
      let res = @rg.verify_rewrite_lane_config_on_disk(arch, ver, bin_path, pin)
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"target_arch\":" +
        json_escape(res.target_arch) +
        ",\"jasminc_version\":" +
        json_escape(res.jasminc_version) +
        ",\"actual_jasminc_sha256\":" +
        json_escape(res.actual_jasminc_sha256) +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-pack" => {
      let pack = find_flag(args, "--pack")
      if pack == "" {
        return (2, "{\"ok\":false,\"error\":\"missing --pack\"}")
      }
      let res = @rg.validate_crypto_pack_aarch64_cap_file(pack)
      let out = "{\"ok\":" +
        res.ok.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"pack_name\":" +
        json_escape(res.pack_name) +
        ",\"entries_inspected\":" +
        res.entries_inspected.to_string() +
        ",\"aarch64_entries_checked\":" +
        res.aarch64_entries_checked.to_string() +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.ok { 0 } else { 1 }, out)
    }
    "check-slh" => {
      let ref_p = find_flag(args, "--ref-jazz")
      let cand_p = find_flag(args, "--cand-jazz")
      let ref_src = @fs.read_file_to_string(ref_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read ref-jazz\"}")
      }
      let cand_src = @fs.read_file_to_string(cand_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read cand-jazz\"}")
      }
      let (missing, shortfalls) = @rg.diff_slh_operators(ref_src, cand_src)
      let ok = missing.length() == 0 && shortfalls.length() == 0
      let diags : Array[String] = []
      if !ok {
        diags.push("Q12-08[missing-slh-operator]")
      }
      let out = "{\"ok\":" +
        ok.to_string() +
        ",\"missing\":" +
        json_str_array(missing) +
        ",\"shortfalls\":" +
        json_str_array(shortfalls) +
        ",\"diagnostics\":" +
        json_str_array(diags) +
        "}"
      (if ok { 0 } else { 1 }, out)
    }
    "diff-instr" => {
      let ref_p = find_flag(args, "--ref-jazz")
      let cand_p = find_flag(args, "--cand-jazz")
      let ref_asm_p = find_flag(args, "--ref-asm")
      let cand_asm_p = find_flag(args, "--cand-asm")
      if cand_asm_p == "" {
        return (
          1,
          "{\"ok\":false,\"diagnostics\":[\"Q12-14[missing-candidate-asm]: --cand-asm is mandatory for instruction diff\"]}",
        )
      }
      if ref_asm_p == "" {
        return (
          1,
          "{\"ok\":false,\"diagnostics\":[\"Q12-14[missing-reference-asm]: --ref-asm is mandatory for instruction diff\"]}",
        )
      }
      let ref_src = if ref_p != "" {
        @fs.read_file_to_string(ref_p) catch {
          _ => return (1, "{\"ok\":false,\"error\":\"cannot read ref-jazz\"}")
        }
      } else {
        ""
      }
      let cand_src = if cand_p != "" {
        @fs.read_file_to_string(cand_p) catch {
          _ => return (1, "{\"ok\":false,\"error\":\"cannot read cand-jazz\"}")
        }
      } else {
        ""
      }
      let ref_asm = @fs.read_file_to_string(ref_asm_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read ref-asm\"}")
      }
      let cand_asm = @fs.read_file_to_string(cand_asm_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read cand-asm\"}")
      }
      if cand_asm.trim() == "" || @rg.extract_asm_mnemonics(cand_asm).length() == 0 {
        return (
          1,
          "{\"ok\":false,\"diagnostics\":[\"Q12-14[missing-candidate-asm]: candidate .s assembly is empty or contains no instructions\"]}",
        )
      }
      let added = @rg.compute_new_instructions(
        ref_src, ref_asm, cand_src, cand_asm,
      )
      let out = "{\"ok\":true,\"new_instructions\":" +
        json_str_array(added) +
        "}"
      (0, out)
    }
    "check-feedback" => {
      let json_p = find_flag(args, "--json")
      let text = @fs.read_file_to_string(json_p) catch {
        _ => return (1, "{\"ok\":false,\"error\":\"cannot read feedback json\"}")
      }
      let expected_env = find_flag(args, "--expected-envelope")
      let tree = find_flag(args, "--tree")
      let toolchain = find_flag(args, "--toolchain")
      let issuer = find_flag(args, "--issuer")
      let ref_art = find_flag(args, "--ref-artifact")
      let ref_key = find_flag(args, "--ref-read-path")
      let cand_art = find_flag(args, "--cand-artifact")
      let cand_key = find_flag(args, "--cand-read-path")
      let res = @rg.validate_feedback_json_with_artifacts_on_disk(
        text, expected_env, tree, toolchain, issuer, ref_art, ref_key, cand_art,
        cand_key,
      )
      let out = "{\"ok\":" +
        res.valid.to_string() +
        ",\"verdict\":" +
        json_escape(res.verdict.as_str()) +
        ",\"diagnostics\":" +
        json_str_array(res.diagnostics) +
        "}"
      (if res.valid { 0 } else { 1 }, out)
    }
    "check-candidate" => {
      let policy = find_flag(args, "--policy")
      let bundle = find_flag(args, "--bundle")
      let reads_dir = find_flag(args, "--reads-dir")
      let att_dir = find_flag(args, "--attachments-dir")
      run_check_candidate(policy, bundle, reads_dir, att_dir)
    }
    _ => (2, "{\"ok\":false,\"error\":\"unknown subcommand: " + sub + "\"}")
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 || args[1] == "--help" || args[1] == "-h" {
    print_usage()
    return
  }
  let (code, output) = run_cli(args)
  println(output)
  if code != 0 {
    @env.exit(code)
  }
}
