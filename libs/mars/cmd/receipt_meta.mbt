///|
/// Structured JSON receipt & proof-policy metadata loader for `mars1 check --fresh`
/// (`B5` code_pin <-> receipt digest binding and `C7` witness/drop control ID resolution).

///|
fn rm_strip_sha256_prefix(s : String) -> String {
  if s.has_prefix("sha256:") {
    s[7:].to_owned()
  } else {
    s
  }
}

///|
fn rm_find_repo_root_for_rel(start_dir : String, sample_rel : String) -> String {
  if sample_rel == "" {
    return ""
  }
  let mut cur = host_realpath(start_dir)
  let mut depth = 0
  while depth < 12 && cur.length() > 0 {
    let cand = resolve_rel_path(cur, sample_rel)
    let ok = @fs.is_file(cand) catch { _ => false }
    if ok {
      return cur
    }
    let parent = path_dirname(cur)
    if parent == cur {
      break
    }
    cur = parent
    depth = depth + 1
  }
  ""
}

///|
fn rm_compute_canonical_source_digest(
  receipt_abs_path : String,
  canonical_files : Array[String],
) -> String {
  if canonical_files.is_empty() {
    return ""
  }
  let root = rm_find_repo_root_for_rel(
    path_dirname(receipt_abs_path),
    canonical_files[0],
  )
  if root == "" {
    return ""
  }
  let manifest = StringBuilder(capacity=4096)
  for rel in canonical_files {
    let full = resolve_rel_path(root, rel)
    let (exists, hex) = hash_file_on_disk(full)
    if !exists || hex == "" {
      return ""
    }
    manifest.write_string(hex)
    manifest.write_string("  ")
    manifest.write_string(rel)
    manifest.write_char('\n')
  }
  @crypto.bytes_to_hex_string(@crypto.sha256(@utf8.encode(manifest.to_string())))
}

///|
fn rm_extract_file_hash_map_or_array(
  val : Json,
  out : Array[(String, String)],
) -> Unit {
  match val {
    Object(m) =>
      for k, v in m {
        match v {
          String(s) => out.push((k, rm_strip_sha256_prefix(s)))
          _ => ()
        }
      }
    Array(arr) =>
      for item in arr {
        match item {
          Object(im) => {
            let p = {
              let p1 = json_str_field(im, "path")
              if p1 != "" {
                p1
              } else {
                json_str_field(im, "file")
              }
            }
            let h = {
              let h1 = json_str_field(im, "sha256")
              if h1 != "" {
                h1
              } else {
                json_str_field(im, "digest")
              }
            }
            if p != "" && h != "" {
              out.push((p, rm_strip_sha256_prefix(h)))
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
}

///|
/// Parse a cited JSON receipt or proof policy file on disk into `@checker.ReceiptEvidenceInfo`.
fn record_receipt_evidence_info(
  base_dir : String,
  prefix : String,
  raw_path : String,
  check_fresh : Bool,
  seen : Map[String, Bool],
  out : Array[@checker.ReceiptEvidenceInfo],
) -> Unit {
  if raw_path == "" {
    return
  }
  let key = prefix + raw_path
  if seen.contains(key) {
    return
  }
  seen[key] = true
  let resolved = resolve_rel_path(base_dir, raw_path)
  let raw = @fs.read_file_to_string(resolved) catch {
    _ => {
      out.push({
        path: key,
        exists: false,
        source_digest: "",
        computed_source_digest: "",
        canonical_source_files: [],
        candidate_digest: "",
        computed_candidate_digest: "",
        candidate_files: [],
        production_sources: [],
        positive_ids: [],
        negative_ids: [],
        consumer_row: "",
        uses_any_bindings: [],
        uses_any_bindings_errors: [],
      })
      return
    }
  }
  let parsed = @json.parse(raw) catch {
    _ => {
      // Non-JSON text receipt (e.g. plain TREE log): still record exists=true with empty JSON fields
      out.push({
        path: key,
        exists: true,
        source_digest: "",
        computed_source_digest: "",
        canonical_source_files: [],
        candidate_digest: "",
        computed_candidate_digest: "",
        candidate_files: [],
        production_sources: [],
        positive_ids: [],
        negative_ids: [],
        consumer_row: "",
        uses_any_bindings: [],
        uses_any_bindings_errors: [],
      })
      return
    }
  }
  let root = match parsed {
    Object(m) => m
    _ => {
      out.push({
        path: key,
        exists: true,
        source_digest: "",
        computed_source_digest: "",
        canonical_source_files: [],
        candidate_digest: "",
        computed_candidate_digest: "",
        candidate_files: [],
        production_sources: [],
        positive_ids: [],
        negative_ids: [],
        consumer_row: "",
        uses_any_bindings: [],
        uses_any_bindings_errors: [],
      })
      return
    }
  }

  let mut source_digest = rm_strip_sha256_prefix(
    json_str_field(root, "source_digest"),
  )
  let canonical_source_files : Array[String] = []
  match root.get("canonical_source_files") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) if s != "" => canonical_source_files.push(s)
          _ => ()
        }
      }
    _ => ()
  }
  match root.get("digest_provenance") {
    Some(Object(dp)) => {
      if source_digest == "" {
        source_digest = rm_strip_sha256_prefix(
          json_str_field(dp, "source_digest"),
        )
      }
      if canonical_source_files.is_empty() {
        match dp.get("canonical_source_files") {
          Some(Array(arr)) =>
            for item in arr {
              match item {
                String(s) if s != "" => canonical_source_files.push(s)
                _ => ()
              }
            }
          _ => ()
        }
      }
    }
    _ => ()
  }
  if source_digest == "" {
    match root.get("tuple") {
      Some(Object(tp)) =>
        source_digest = rm_strip_sha256_prefix(
          json_str_field(tp, "source_digest"),
        )
      _ => ()
    }
  }

  let computed_source_digest = if check_fresh &&
    !canonical_source_files.is_empty() {
    rm_compute_canonical_source_digest(resolved, canonical_source_files)
  } else {
    ""
  }

  let candidate_digest = rm_strip_sha256_prefix(
    json_str_field(root, "candidate_digest"),
  )
  let pkg_name = json_str_field(root, "package_name")
  let mut computed_candidate_digest = ""
  let candidate_files : Array[String] = []
  if check_fresh && candidate_digest != "" && pkg_name != "" {
    match pr_auto_discover_package_dir(resolved, pkg_name) {
      Some(pkg_dir) =>
        match pr_load_pkg_contract_surface(pkg_dir) {
          Ok((_, _, live_cand)) => {
            computed_candidate_digest = live_cand
            let entries = @fs.read_dir(pkg_dir) catch { _ => [] }
            for ent in entries {
              if ent.has_suffix(".mbt") &&
                !ent.has_suffix("_wbtest.mbt") &&
                !ent.has_suffix("_test.mbt") {
                candidate_files.push(resolve_rel_path(pkg_dir, ent))
              }
            }
          }
          Err(_) => ()
        }
      None => ()
    }
  }

  let production_sources : Array[(String, String)] = []
  for fk in ["production_sources", "files", "qnt_files", "source_digests", "input_digests"] {
    match root.get(fk) {
      Some(v) => rm_extract_file_hash_map_or_array(v, production_sources)
      None => ()
    }
  }
  let top_tp = json_str_field(root, "target_path")
  let top_ts = rm_strip_sha256_prefix(json_str_field(root, "target_sha256"))
  if top_tp != "" && top_ts != "" {
    production_sources.push((top_tp, top_ts))
  }
  let top_sp = json_str_field(root, "source_path")
  let top_ss = rm_strip_sha256_prefix(json_str_field(root, "source_sha256"))
  if top_sp != "" && top_ss != "" {
    production_sources.push((top_sp, top_ss))
  }

  let positive_ids : Array[(String, String)] = []
  let negative_ids : Array[(String, String)] = []

  // Formal bridge receipt bundle: positive_proofs[] and negative_controls[]
  match root.get("positive_proofs") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(im) =>
            match im.get("receipt") {
              Some(Object(rm)) => {
                let oid = json_str_field(rm, "obligation_id")
                let st = json_str_field(rm, "status")
                if oid != "" {
                  positive_ids.push((oid, st))
                }
                let tp = json_str_field(rm, "target_path")
                let ts = rm_strip_sha256_prefix(json_str_field(rm, "target_sha256"))
                if tp != "" && ts != "" {
                  production_sources.push((tp, ts))
                }
              }
              _ => {
                let oid = json_str_field(im, "obligation_id")
                let st = json_str_field(im, "status")
                if oid != "" {
                  positive_ids.push((oid, st))
                }
              }
            }
          _ => ()
        }
      }
    _ => ()
  }
  match root.get("negative_controls") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(im) =>
            match im.get("receipt") {
              Some(Object(rm)) => {
                let oid = json_str_field(rm, "obligation_id")
                let st = json_str_field(rm, "status")
                if oid != "" {
                  negative_ids.push((oid, st))
                }
              }
              _ => {
                let oid = json_str_field(im, "obligation_id")
                let st = json_str_field(im, "status")
                if oid != "" {
                  negative_ids.push((oid, st))
                }
              }
            }
          _ => ()
        }
      }
    _ => ()
  }
  // ProofReceipt JSON goals[]
  match root.get("goals") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          Object(gm) => {
            let gid = json_str_field(gm, "goal_id")
            let sym = json_str_field(gm, "symbol")
            let verd = json_str_field(gm, "verdict")
            if gid != "" {
              positive_ids.push((gid, verd))
            }
            if sym != "" && sym != gid {
              positive_ids.push((sym, verd))
            }
          }
          _ => ()
        }
      }
    _ => ()
  }
  // ProofGatePolicy expected_goal_ids / required_symbols
  match root.get("expected_goal_ids") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) if s != "" => positive_ids.push((s, "proved"))
          _ => ()
        }
      }
    _ => ()
  }
  match root.get("required_symbols") {
    Some(Array(arr)) =>
      for item in arr {
        match item {
          String(s) if s != "" => positive_ids.push((s, "proved"))
          _ => ()
        }
      }
    _ => ()
  }
  // Single-obligation receipt at top-level
  let top_oid = json_str_field(root, "obligation_id")
  let top_st = json_str_field(root, "status")
  if top_oid != "" {
    if top_st == "refuted" || top_st == "counterexample" || top_st == "disproved" {
      negative_ids.push((top_oid, top_st))
    } else {
      positive_ids.push((top_oid, top_st))
    }
  }

  let consumer_row = json_str_field(root, "consumer_row")
  let uses_any_bindings : Array[@checker.UsesAnySelection] = []
  let uses_any_bindings_errors : Array[String] = []
  match root.get("uses_any_bindings") {
    Some(Array(arr)) =>
      for idx = 0; idx < arr.length(); idx = idx + 1 {
        match @checker.decode_uses_any_selection_json(arr[idx]) {
          Ok(sel) => uses_any_bindings.push(sel)
          Err(e) =>
            uses_any_bindings_errors.push(
              "uses_any_bindings[" + idx.to_string() + "]: " + e,
            )
        }
      }
    Some(Null) | None => ()
    Some(_) =>
      uses_any_bindings_errors.push("uses_any_bindings must be a JSON array")
  }

  out.push({
    path: key,
    exists: true,
    source_digest,
    computed_source_digest,
    canonical_source_files,
    candidate_digest,
    computed_candidate_digest,
    candidate_files,
    production_sources,
    positive_ids,
    negative_ids,
    consumer_row,
    uses_any_bindings,
    uses_any_bindings_errors,
  })
}

///|
/// Build `Array[@checker.Q02RowInput]` from a checked MARS document and issue a
/// persisted JSON consumer evidence receipt (`Q02-11`) via
/// `@checker.issue_consumer_uses_any_receipt` and
/// `@checker.encode_q02_evidence_receipt_json`, validating round-trip decoding
/// before writing to disk.
fn write_consumer_evidence_receipt(
  doc : @syntax.MarsDocument,
  res : @checker.CheckResult,
  row_id : String,
  output_path : String,
  tree_sha : String,
  audited_rows : Array[String],
) -> Result[String, String] {
  let audited_set : Map[String, Bool] = Map([])
  for aid in audited_rows {
    audited_set[aid] = true
  }
  let eff_tree = if tree_sha != "" { tree_sha } else { "tree-current" }
  let eff_src_dig = if doc.source_sha256 != "" {
    doc.source_sha256
  } else {
    "source-current"
  }
  let q02_rows : Array[@checker.Q02RowInput] = []
  let mut target_backend : @checker.BackendKind? = None
  for r in res.rows {
    if r.kind != "requirement" && r.kind != "statement" {
      continue
    }
    let scope_kind : @checker.RowScopeKind = if r.kind == "statement" {
      @checker.StatementScope
    } else if r.scope == "model" {
      @checker.ModelScope
    } else {
      @checker.ImplementationScope
    }
    let backend = @checker.parse_backend_kind(
      if r.proof_kind != "" { r.proof_kind } else { "lean" },
    )
    if r.id == row_id {
      target_backend = Some(backend)
    }
    let any_member_set : Map[String, Bool] = Map([])
    for grp in r.uses_any {
      for m in grp {
        any_member_set[m] = true
      }
    }
    let plain_uses : Array[String] = []
    for u in r.uses {
      if !any_member_set.contains(u) {
        plain_uses.push(u)
      }
    }
    let is_refute = r.kind == "statement" &&
      (r.proof_direction == "REFUTE" || r.closure == "refuted")
    let dir : @checker.ProofPolarity = if is_refute {
      @checker.Refute
    } else {
      @checker.Prove
    }
    let is_closed = r.closure == "model-proved" ||
      r.closure == "implementation-proved" ||
      r.closure == "proved" ||
      r.closure == "refuted"
    let has_receipt = (is_closed || audited_set.contains(r.id)) &&
      r.proof_kind != ""
    let rec_opt : @checker.Q02EvidenceReceipt? = if has_receipt {
      let word : @checker.EvidenceVerdict = if is_refute {
        @checker.Disproved
      } else if backend == @checker.Quint {
        @checker.Passed
      } else {
        @checker.Proved
      }
      let base = @checker.Q02EvidenceReceipt::default(
        backend, word, eff_tree, eff_src_dig,
      )
      Some(
        if backend == @checker.Lean || backend == @checker.Veil {
          {
            ..base,
            axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
          }
        } else if backend == @checker.LeanBvDecide {
          {
            ..base,
            declaration_name: r.proof_target,
            axioms_audit: Some([
              "propext",
              "Classical.choice",
              "Quot.sound",
              "Lean.ofReduceBool",
              "Lean.trustCompiler",
            ]),
          }
        } else if backend == @checker.Quint {
          { ..base, quint_mutants_killed: true }
        } else {
          base
        },
      )
    } else {
      None
    }
    q02_rows.push({
      ..@checker.Q02RowInput::formal(r.id, scope_kind, backend),
      binding_direction: dir,
      written_status: r.status,
      has_any_binding: r.proof_kind != "" || r.status == "signature",
      missing_required_binding: r.closure == "owed" && r.uses.is_empty() && r.uses_any.is_empty(),
      source_stale: r.stale_source,
      receipt: rec_opt,
      current_tree_sha: eff_tree,
      current_source_digest: eff_src_dig,
      plain_uses,
      uses_any: r.uses_any,
      given: r.given,
      external_premises: r.given,
      required_polarity: dir,
    })
  }
  let cons_backend = match target_backend {
    Some(b) => b
    None => return Err("unknown formal row '" + row_id + "' in module '" + doc.name + "'")
  }
  let base_cons_raw = @checker.Q02EvidenceReceipt::default(
    cons_backend,
    @checker.Proved,
    eff_tree,
    eff_src_dig,
  )
  let base_cons : @checker.Q02EvidenceReceipt = if cons_backend == @checker.Lean ||
    cons_backend == @checker.Veil {
    {
      ..base_cons_raw,
      axioms_audit: Some(["propext", "Classical.choice", "Quot.sound"]),
    }
  } else {
    base_cons_raw
  }
  let issued = match
    @checker.issue_consumer_uses_any_receipt(q02_rows, row_id, base_cons) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let encoded = @checker.encode_q02_evidence_receipt_json(issued)
  match @checker.decode_q02_evidence_receipt_json(encoded) {
    Ok(decoded) =>
      if decoded.uses_any_bindings != issued.uses_any_bindings ||
        decoded.consumer_row != row_id {
        return Err("consumer receipt JSON round-trip integrity mismatch")
      }
    Err(e) => return Err("consumer receipt JSON round-trip failed: " + e)
  }
  if output_path != "" {
    match write_text_checked(output_path, encoded + "\n") {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(encoded)
}
