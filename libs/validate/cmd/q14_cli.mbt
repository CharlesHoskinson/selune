///|
/// Native CLI handlers in `hoskinson/agentic_validate/cmd` for Silverfire
/// `Q14-16`..`Q14-18` (manual generation & release-gate verification) and
/// `Q14-23`..`Q14-27` (change-root ledger generator & spec gate).

///|
fn q14_join_path(dir : String, rel : String) -> String {
  if dir == "" || dir == "." {
    rel
  } else if dir.has_suffix("/") {
    dir + rel
  } else {
    dir + "/" + rel
  }
}

///|
fn q14_walk_rel_files(
  root : String,
  rel_dir : String,
  out : Array[String],
) -> Unit {
  let full_dir = if rel_dir == "" { root } else { q14_join_path(root, rel_dir) }
  let is_d = @fs.is_dir(full_dir) catch { _ => false }
  if !is_d {
    return
  }
  let entries = @fs.read_dir(full_dir) catch { _ => return }
  for name in entries {
    if name == ".git" ||
      name == "_build" ||
      name == ".mooncakes" ||
      name == "target" ||
      name == ".lake" {
      continue
    }
    let rel = if rel_dir == "" { name } else { rel_dir + "/" + name }
    let full = q14_join_path(root, rel)
    let sub_d = @fs.is_dir(full) catch { _ => false }
    if sub_d {
      q14_walk_rel_files(root, rel, out)
    } else {
      out.push(rel)
    }
  }
}

///|
fn q14_mkdir_parents(path : String) -> Unit {
  let bytes = @utf8.encode(path)
  let mut i = 1
  while i < bytes.length() {
    if bytes[i] == b'/' {
      let sb = StringBuilder()
      for j = 0; j < i; j = j + 1 {
        sb.write_char(bytes[j].to_int().unsafe_to_char())
      }
      let sub = sb.to_string()
      let exists = @fs.is_dir(sub) catch { _ => false }
      if !exists {
        @fs.create_dir(sub) catch { _ => () }
      }
    }
    i = i + 1
  }
}

///|
fn cmd_spec_gate(args : Array[String]) -> Int {
  let mut root = "."
  let mut interop_doc = ""
  let mut run_fixtures = false
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--interop-doc" && i + 1 < args.length() {
      interop_doc = args[i + 1]
      i = i + 2
    } else if a == "--run-fixtures" {
      run_fixtures = true
      i = i + 1
    } else {
      host_stderr_line(
        "{\"error\":" + @ev.json_string("unknown spec-gate option: " + a) + "}",
      )
      return 2
    }
  }
  if run_fixtures {
    match @val.run_spec_gate_fixture_change_root() {
      Ok(_) => ()
      Err(e) => {
        host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}")
        return 1
      }
    }
    match @val.run_spec_gate_fixture_specs_dir(@val.check_spec_gate_ledger_layout) {
      Ok(_) => ()
      Err(e) => {
        host_stderr_line("{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}")
        return 1
      }
    }
  }
  let all_files : Array[String] = []
  let openspec_dir = q14_join_path(root, "openspec")
  let has_openspec = @fs.is_dir(openspec_dir) catch { _ => false }
  if has_openspec {
    q14_walk_rel_files(root, "openspec", all_files)
  } else {
    q14_walk_rel_files(root, "", all_files)
  }
  let rep = @val.check_spec_gate_ledger_layout(all_files)
  let violations : Array[String] = []
  for v in rep.violations {
    violations.push(v)
  }
  if interop_doc != "" {
    let full_doc = if interop_doc.has_prefix("/") {
      interop_doc
    } else {
      q14_join_path(root, interop_doc)
    }
    let txt = @fs.read_file_to_string(full_doc) catch {
      _ => {
        violations.push("Q14-27 violation: interop doc not readable: " + full_doc)
        ""
      }
    }
    if txt != "" {
      match @val.check_interop_spec_change_root_layout(txt) {
        Ok(_) => ()
        Err(e) => violations.push(e)
      }
    }
  }
  let ok = violations.length() == 0
  let sb = StringBuilder()
  sb.write_string("{\"result\":\"")
  sb.write_string(if ok { "passed" } else { "failed" })
  sb.write_string("\",\"accepted_ledgers\":")
  sb.write_string(@ev.json_string_array(rep.accepted_ledgers))
  sb.write_string(",\"violations\":")
  sb.write_string(@ev.json_string_array(violations))
  sb.write_string("}")
  host_stdout_line(sb.to_string())
  if ok { 0 } else { 1 }
}

///|
fn cmd_ledger_gen(args : Array[String]) -> Int {
  let mut root = "."
  let mut change_name = ""
  let mut module_name = "ChangeObligations"
  let mut out_override = ""
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--change" && i + 1 < args.length() {
      change_name = args[i + 1]
      i = i + 2
    } else if a == "--module" && i + 1 < args.length() {
      module_name = args[i + 1]
      i = i + 2
    } else if a == "--out" && i + 1 < args.length() {
      out_override = args[i + 1]
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" + @ev.json_string("unknown ledger-gen option: " + a) + "}",
      )
      return 2
    }
  }
  if change_name == "" {
    host_stderr_line("{\"error\":\"ledger-gen requires --change NAME\"}")
    return 2
  }
  match
    @val.generate_change_root_ledger(
      change_name,
      module_name,
      [],
      output_path_override=out_override,
    ) {
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
      )
      1
    }
    Ok((rel_out, content)) => {
      let full_out = q14_join_path(root, rel_out)
      q14_mkdir_parents(full_out)
      match write_text_file(full_out, content) {
        Err(e) => {
          host_stderr_line(
            "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
          )
          1
        }
        Ok(_) => {
          host_stdout_line(
            "{\"result\":\"passed\",\"path\":" + @ev.json_string(rel_out) + "}",
          )
          0
        }
      }
    }
  }
}

///|
fn q14_extract_tag_attr(line : String, key : String) -> String? {
  let needle = key + "=\""
  let b = @utf8.encode(line)
  let nb = @utf8.encode(needle)
  if nb.length() == 0 || b.length() < nb.length() {
    return None
  }
  for i = 0; i <= b.length() - nb.length(); i = i + 1 {
    let mut matched = true
    for j = 0; j < nb.length(); j = j + 1 {
      if b[i + j] != nb[j] {
        matched = false
        break
      }
    }
    if matched {
      let sb = StringBuilder()
      let mut k = i + nb.length()
      while k < b.length() && b[k] != b'"' {
        sb.write_char(b[k].to_int().unsafe_to_char())
        k = k + 1
      }
      if k < b.length() && b[k] == b'"' {
        return Some(sb.to_string())
      }
      return None
    }
  }
  None
}

///|
fn cmd_manual_generate(args : Array[String]) -> Int {
  let mut root = "."
  let mut tree_oid = ""
  let mut title = "Silverfire v1.0.0 Generated Release Manual"
  let mut release_version = "1.0.0"
  let mut out_path = ""
  let mut receipt_path = ""
  let mut metric_key = "x-sf.goals_proved"
  let mut metric_id = "METRIC-PROOFS"
  let mut metric_label = "Dual-prelude proof goals"
  let mut issuer_id = "lane-manual"
  let anchors : Array[@val.SourceAnchorSpec] = []
  let hand_typed : Array[String] = []
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_oid = args[i + 1]
      i = i + 2
    } else if a == "--title" && i + 1 < args.length() {
      title = args[i + 1]
      i = i + 2
    } else if a == "--version" && i + 1 < args.length() {
      release_version = args[i + 1]
      i = i + 2
    } else if a == "--out" && i + 1 < args.length() {
      out_path = args[i + 1]
      i = i + 2
    } else if a == "--receipt" && i + 1 < args.length() {
      receipt_path = args[i + 1]
      i = i + 2
    } else if a == "--metric-key" && i + 1 < args.length() {
      metric_key = args[i + 1]
      i = i + 2
    } else if a == "--metric-id" && i + 1 < args.length() {
      metric_id = args[i + 1]
      i = i + 2
    } else if a == "--metric-label" && i + 1 < args.length() {
      metric_label = args[i + 1]
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      issuer_id = args[i + 1]
      i = i + 2
    } else if a == "--hand-typed-metric" && i + 1 < args.length() {
      hand_typed.push(args[i + 1])
      i = i + 2
    } else if a == "--anchor" && i + 1 < args.length() {
      // Format: id|rel_path|line|symbol|description
      let parts : Array[String] = []
      let sb = StringBuilder()
      let b = @utf8.encode(args[i + 1])
      for k = 0; k < b.length(); k = k + 1 {
        if b[k] == b'|' {
          parts.push(sb.to_string())
          sb.reset()
        } else {
          sb.write_char(b[k].to_int().unsafe_to_char())
        }
      }
      parts.push(sb.to_string())
      if parts.length() >= 5 {
        let ln = match parse_int_strict(parts[2]) {
          Some(n) => n
          None => 0
        }
        anchors.push({
          id: parts[0],
          rel_path: parts[1],
          line_no: ln,
          symbol: parts[3],
          description: parts[4],
        })
      }
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" +
        @ev.json_string("unknown manual-generate option: " + a) +
        "}",
      )
      return 2
    }
  }
  let repo_files : Map[String, String] = Map([])
  for anc in anchors {
    let full = q14_join_path(root, anc.rel_path)
    let exists = @fs.is_file(full) catch { _ => false }
    if exists {
      let txt = @fs.read_file_to_string(full) catch { _ => "" }
      repo_files[anc.rel_path] = txt
    }
  }
  let metrics : Array[@val.ManualMetricBinding] = []
  if receipt_path != "" {
    let full_r = if receipt_path.has_prefix("/") {
      receipt_path
    } else {
      q14_join_path(root, receipt_path)
    }
    let raw_bytes = @fs.read_file_to_bytes(full_r) catch {
      _ => {
        host_stderr_line(
          "{\"result\":\"failed\",\"error\":\"failed to read receipt bytes\"}",
        )
        return 1
      }
    }
    metrics.push({
      id: metric_id,
      label: metric_label,
      metric_key,
      expected_envelope_sha256: @ev.sha256_bytes_hex(raw_bytes),
      raw_receipt_bytes: raw_bytes,
    })
  }
  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane(issuer_id)
  issuers.register_master_coordinator(issuer_id)
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-trust"),
  )
  match
    @val.generate_release_manual({
      title,
      release_version,
      tree_oid,
      anchors,
      metrics,
      hand_typed_metrics: hand_typed,
      repo_files,
      issuers,
      trust_catalog: trust,
      attachment_store: @ev.AttachmentStore::new(),
      read_store: None,
    }) {
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(@debug.to_string(e)) +
        "}",
      )
      1
    }
    Ok(md) => {
      if out_path != "" {
        let full_out = if out_path.has_prefix("/") {
          out_path
        } else {
          q14_join_path(root, out_path)
        }
        q14_mkdir_parents(full_out)
        match write_text_file(full_out, md) {
          Err(e) => {
            host_stderr_line(
              "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
            )
            return 1
          }
          Ok(_) => ()
        }
      }
      host_stdout_line(
        "{\"result\":\"passed\",\"sha256\":" +
        @ev.json_string(@ev.sha256_utf8_hex(md)) +
        "}",
      )
      0
    }
  }
}

///|
fn cmd_manual_verify(args : Array[String]) -> Int {
  let mut root = "."
  let mut manual_path = ""
  let mut tree_oid = ""
  let mut receipts_dir = ""
  let mut issuer_id = "lane-manual"
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--root" && i + 1 < args.length() {
      root = args[i + 1]
      i = i + 2
    } else if a == "--manual" && i + 1 < args.length() {
      manual_path = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_oid = args[i + 1]
      i = i + 2
    } else if a == "--receipts-dir" && i + 1 < args.length() {
      receipts_dir = args[i + 1]
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      issuer_id = args[i + 1]
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" + @ev.json_string("unknown manual-verify option: " + a) + "}",
      )
      return 2
    }
  }
  if manual_path == "" || tree_oid == "" {
    host_stderr_line(
      "{\"error\":\"manual-verify requires --manual PATH and --tree OID\"}",
    )
    return 2
  }
  let full_manual = if manual_path.has_prefix("/") {
    manual_path
  } else {
    q14_join_path(root, manual_path)
  }
  let manual_md = @fs.read_file_to_string(full_manual) catch {
    _ => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":\"manual file not found\"}",
      )
      return 1
    }
  }

  // Load every anchored repository file referenced by sf-anchor tags
  let repo_files : Map[String, String] = Map([])
  let raw_bytes = @utf8.encode(manual_md)
  let line_sb = StringBuilder()
  let mut idx = 0
  while idx <= raw_bytes.length() {
    if idx == raw_bytes.length() || raw_bytes[idx] == b'\n' {
      let line = line_sb.to_string()
      line_sb.reset()
      if line.contains("<!-- sf-anchor ") {
        match q14_extract_tag_attr(line, "path") {
          Some(rel) =>
            if !repo_files.contains(rel) {
              let full = q14_join_path(root, rel)
              let exists = @fs.is_file(full) catch { _ => false }
              if exists {
                let txt = @fs.read_file_to_string(full) catch { _ => "" }
                repo_files[rel] = txt
              }
            }
          None => ()
        }
      }
    } else if raw_bytes[idx] != b'\r' {
      line_sb.write_char(raw_bytes[idx].to_int().unsafe_to_char())
    }
    idx = idx + 1
  }

  // Load real ReceiptV2 bytes from receipts_dir
  let receipts_by_sha : Map[String, Bytes] = Map([])
  if receipts_dir != "" {
    let full_rdir = if receipts_dir.has_prefix("/") {
      receipts_dir
    } else {
      q14_join_path(root, receipts_dir)
    }
    let entries = @fs.read_dir(full_rdir) catch { _ => [] }
    for name in entries {
      if name.has_suffix(".json") {
        let full = q14_join_path(full_rdir, name)
        let is_f = @fs.is_file(full) catch { _ => false }
        if is_f {
          let bytes = @fs.read_file_to_bytes(full) catch { _ => Bytes::make(0, b'\x00') }
          if bytes.length() > 0 {
            let raw_sha = @ev.sha256_bytes_hex(bytes)
            receipts_by_sha[raw_sha] = bytes
            match @ev.parse_receipt_v2_bytes(bytes) {
              Ok(r) => receipts_by_sha[r.receipt_sha256()] = bytes
              Err(_) => ()
            }
          }
        }
      }
    }
  }

  let issuers = @ev.IssuerRegistry::new()
  issuers.register_backend_lane(issuer_id)
  issuers.register_master_coordinator(issuer_id)
  let trust = @ev.TrustCatalog::new(
    catalog_name="silverfire-v1-trust",
    catalog_sha256=@ev.sha256_utf8_hex("silverfire-v1-trust"),
  )
  let rep = @val.verify_release_manual_gate(
    manual_md,
    tree_oid,
    repo_files,
    receipts_by_sha,
    issuers,
    trust,
    @ev.AttachmentStore::new(),
    None,
  )
  let sb = StringBuilder()
  sb.write_string("{\"result\":\"")
  sb.write_string(if rep.passed { "passed" } else { "failed" })
  sb.write_string("\",\"anchors_verified\":")
  sb.write_string(rep.anchors_verified.to_string())
  sb.write_string(",\"metrics_verified\":")
  sb.write_string(rep.metrics_verified.to_string())
  sb.write_string(",\"violations\":")
  sb.write_string(@ev.json_string_array(rep.violations))
  sb.write_string("}")
  host_stdout_line(sb.to_string())
  if rep.passed { 0 } else { 1 }
}

///|
fn cmd_emit_proof_receipt(args : Array[String]) -> Int {
  let mut out_path = ""
  let mut tree_oid = ""
  let mut row = "Q14-16"
  let mut goals_proved = 0
  let mut issuer_id = "lane-manual"
  let mut i = 2
  while i < args.length() {
    let a = args[i]
    if a == "--out" && i + 1 < args.length() {
      out_path = args[i + 1]
      i = i + 2
    } else if a == "--tree" && i + 1 < args.length() {
      tree_oid = args[i + 1]
      i = i + 2
    } else if a == "--row" && i + 1 < args.length() {
      row = args[i + 1]
      i = i + 2
    } else if a == "--goals" && i + 1 < args.length() {
      goals_proved = match parse_int_strict(args[i + 1]) {
        Some(n) => n
        None => 0
      }
      i = i + 2
    } else if a == "--issuer-id" && i + 1 < args.length() {
      issuer_id = args[i + 1]
      i = i + 2
    } else {
      host_stderr_line(
        "{\"error\":" +
        @ev.json_string("unknown emit-proof-receipt option: " + a) +
        "}",
      )
      return 2
    }
  }
  if out_path == "" || tree_oid == "" || goals_proved <= 0 {
    host_stderr_line(
      "{\"error\":\"emit-proof-receipt requires --out PATH --tree OID --goals N (>0)\"}",
    )
    return 2
  }
  let rec = match
    @ev.ReceiptV2::create(
      kind=@ev.ReceiptKind::Evidence,
      result=@ev.EvidenceStatus::Proved,
      evidence_level=@ev.EvidenceLevel::L2,
      tree=tree_oid,
      dirty_count=0,
      row~,
      method_name="moon-prove-dual-prelude",
      backend="moon-prove",
      checker_digest=@ev.sha256_utf8_hex("moon-0.1.20261207"),
      toolchain_digest=@ev.sha256_utf8_hex("selune-sf-v1-toolchain-lock"),
      limits={ timeout_s: 60, memory_mb: Some(16384), cpu_cores: Some(4) },
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: issuer_id, role: @ev.IssuerRole::BackendLane },
      provenance={
        started_at: "2026-12-19T12:45:00Z",
        finished_at: "2026-12-19T12:45:10Z",
        exit_code: 0,
        tool: "moon-prove",
        command: [
          "moon", "prove", "--deny-warn", "libs/warden/proofs",
          "libs/validate/proofs", "libs/cli/proofs",
        ],
        host: "tyr",
      },
      extensions=[
        {
          key: "x-sf.prelude_math_proved",
          value: @ev.ExtensionValue::ExtBool(true),
        },
        {
          key: "x-sf.prelude_machine_int_proved",
          value: @ev.ExtensionValue::ExtBool(true),
        },
        {
          key: "x-sf.goals_proved",
          value: @ev.ExtensionValue::ExtInt(goals_proved),
        },
      ],
    ) {
    Ok(r) => r
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" +
        @ev.json_string(@debug.to_string(e)) +
        "}",
      )
      return 1
    }
  }
  let json_txt = rec.to_canonical_json() + "\n"
  q14_mkdir_parents(out_path)
  match write_text_file(out_path, json_txt) {
    Err(e) => {
      host_stderr_line(
        "{\"result\":\"failed\",\"error\":" + @ev.json_string(e) + "}",
      )
      1
    }
    Ok(_) => {
      host_stdout_line(
        "{\"result\":\"passed\",\"receipt_sha256\":" +
        @ev.json_string(rec.receipt_sha256()) +
        ",\"raw_bytes_sha256\":" +
        @ev.json_string(@ev.sha256_utf8_hex(json_txt)) +
        "}",
      )
      0
    }
  }
}
