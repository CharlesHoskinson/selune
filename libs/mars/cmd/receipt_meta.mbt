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
        q02_receipt: None,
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
        q02_receipt: None,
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
        q02_receipt: None,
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

  let q02_receipt : @checker.Q02EvidenceReceipt? = match
    @checker.decode_q02_evidence_receipt_json(raw) {
    Ok(q) => Some(q)
    Err(_) => None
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
    q02_receipt,
  })
}

///|
fn rm_unquote(s : String) -> String {
  let t = s.trim().to_owned()
  if t.length() >= 2 &&
    ((t.has_prefix("\"") && t.has_suffix("\"")) ||
      (t.has_prefix("`") && t.has_suffix("`"))) {
    t[1:t.length() - 1].to_owned()
  } else {
    t
  }
}

///|
fn rm_extract_ids(raw_args : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for a in raw_args {
    for part in a.split(",") {
      let id = rm_unquote(part.to_owned())
      if id != "" && id != "," {
        out.push(id)
      }
    }
  }
  out
}

///|
fn rm_load_q02_receipt_from_disk(
  path : String,
) -> Result[@checker.Q02EvidenceReceipt, String] {
  let raw = @fs.read_file_to_string(path) catch {
    _ => return Err("cannot read backend receipt file '" + path + "'")
  }
  match @checker.decode_q02_evidence_receipt_json(raw) {
    Ok(rec) => Ok(rec)
    Err(e) =>
      Err("invalid Q02EvidenceReceipt JSON in '" + path + "': " + e)
  }
}

///|
/// Build `Array[@checker.Q02RowInput]` from a checked MARS document and verified
/// on-disk backend receipts, then issue a persisted JSON consumer evidence
/// receipt (`Q02-11`) via `@checker.issue_consumer_uses_any_receipt` and
/// `@checker.encode_q02_evidence_receipt_json`, validating round-trip decoding
/// before writing to disk.
///
/// Soundness invariant (W1-03): NEVER fabricate `Proved`, backend kinds,
/// `tree_sha`, `source_digest`, `axioms_audit`, or `quint_mutants_killed`.
/// Require `res.ok == true` and real verified backend receipts for the consumer
/// and its discharging dependencies.
fn write_consumer_evidence_receipt(
  mars_file : String,
  doc : @syntax.MarsDocument,
  res : @checker.CheckResult,
  mod_dirs : Map[String, String],
  row_id : String,
  output_path : String,
  tree_sha : String,
  source_digest : String,
  base_receipt_path : String,
  dep_receipt_paths : Map[String, String],
) -> Result[String, String] {
  if !res.ok {
    let mut first_err = "document has check errors"
    for d in res.diagnostics {
      if d.severity == "error" {
        first_err = d.code + ": " + d.message
        break
      }
    }
    return Err("cannot emit consumer receipt: MARS check failed (" + first_err + ")")
  }

  let root_dir = path_dirname(mars_file)
  let block_base_receipt : Map[String, String] = Map([])
  let block_cons_receipt : Map[String, String] = Map([])
  let block_proof_receipt : Map[String, String] = Map([])
  // Per backed row ID: array of (backing_row_count, resolved_receipt_path)
  let backed_ev_receipts : Map[String, Array[(Int, String)]] = Map([])

  for rb in res.resolved_blocks {
    let blk = rb.block
    let qid = rb.qualified_id
    let bdir = mod_dirs.get(rb.prefix).unwrap_or(root_dir)
    if blk.kind == "evidence" {
      let backed_ids : Array[String] = []
      for f in blk.fields {
        if f.key == "backs" {
          for bid in rm_extract_ids(f.raw_args) {
            backed_ids.push(rb.prefix + bid)
          }
        }
      }
      let ev_paths = @checker.extract_evidence_receipt_paths(blk)
      for bid in backed_ids {
        let arr = match backed_ev_receipts.get(bid) {
          Some(xs) => xs
          None => {
            let xs : Array[(Int, String)] = []
            backed_ev_receipts[bid] = xs
            xs
          }
        }
        for ep in ev_paths {
          arr.push((backed_ids.length(), resolve_rel_path(bdir, ep)))
        }
      }
      continue
    }
    for f in blk.fields {
      if f.key == "x-consumer.base-receipt" && !f.raw_args.is_empty() {
        let rp = rm_unquote(f.raw_args[0])
        if rp != "" {
          block_base_receipt[qid] = resolve_rel_path(bdir, rp)
        }
      } else if f.key == "x-consumer.receipt" && !f.raw_args.is_empty() {
        let rp = rm_unquote(f.raw_args[0])
        if rp != "" {
          block_cons_receipt[qid] = resolve_rel_path(bdir, rp)
        }
      } else if f.key == "proof" &&
        f.raw_args.length() >= 6 &&
        @checker.is_impl_proof_lane(rm_unquote(f.raw_args[0])) &&
        rm_unquote(f.raw_args[2]) == "artifact" &&
        rm_unquote(f.raw_args[4]) == "sha256" {
        let rp = rm_unquote(f.raw_args[3])
        if rp != "" {
          block_proof_receipt[qid] = resolve_rel_path(bdir, rp)
        }
      }
    }
  }

  let mut target_row_opt : @checker.RowStatus? = None
  for r in res.rows {
    if r.id == row_id && (r.kind == "requirement" || r.kind == "statement") {
      target_row_opt = Some(r)
      break
    }
  }
  let target_row = match target_row_opt {
    Some(r) => r
    None =>
      return Err(
        "unknown formal row '" + row_id + "' in module '" + doc.name + "'",
      )
  }
  if target_row.proof_kind == "" {
    return Err(
      "consumer row '" +
      row_id +
      "' has no declared proof backend (refusing to synthesize backend)",
    )
  }

  // Locate and decode the REAL consumer backend receipt from disk.
  let cons_rec_path = if base_receipt_path != "" {
    base_receipt_path
  } else {
    match block_base_receipt.get(row_id) {
      Some(p) => p
      None =>
        match block_proof_receipt.get(row_id) {
          Some(p) => p
          None =>
            match block_cons_receipt.get(row_id) {
              Some(p) => p
              None => ""
            }
        }
    }
  }
  if cons_rec_path == "" {
    return Err(
      "consumer row '" +
      row_id +
      "' has no verified backend receipt (provide --base-receipt <path> or pin proof ... receipt / x-consumer.base-receipt)",
    )
  }
  let base_cons = match rm_load_q02_receipt_from_disk(cons_rec_path) {
    Ok(rec) => rec
    Err(e) => return Err(e)
  }

  let eff_tree = if tree_sha != "" { tree_sha } else { base_cons.tree_sha }
  if eff_tree == "" {
    return Err(
      "consumer base receipt '" +
      cons_rec_path +
      "' is missing non-empty tree_sha (and --tree was not provided)",
    )
  }
  let eff_src_dig = if source_digest != "" {
    source_digest
  } else {
    base_cons.source_digest
  }
  if eff_src_dig == "" {
    return Err(
      "consumer base receipt '" +
      cons_rec_path +
      "' is missing non-empty source_digest (and --source-digest was not provided)",
    )
  }

  let q02_rows : Array[@checker.Q02RowInput] = []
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
    let has_proof = r.proof_kind != ""
    let backend : @checker.BackendKind = if has_proof {
      @checker.parse_backend_kind(r.proof_kind)
    } else {
      @checker.EmpiricalOther("none")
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

    let mut rec_opt : @checker.Q02EvidenceReceipt? = None
    let mut row_src_dig = eff_src_dig
    if r.id == row_id {
      rec_opt = Some(base_cons)
      row_src_dig = eff_src_dig
    } else if has_proof {
      match dep_receipt_paths.get(r.id) {
        Some(dp) =>
          match rm_load_q02_receipt_from_disk(dp) {
            Ok(dep_rec) => {
              rec_opt = Some(dep_rec)
              row_src_dig = if source_digest != "" {
                source_digest
              } else {
                dep_rec.source_digest
              }
            }
            Err(e) =>
              return Err(
                "invalid --dep-receipt for '" + r.id + "': " + e,
              )
          }
        None => {
          let row_own_path = match block_cons_receipt.get(r.id) {
            Some(p) => p
            None =>
              match block_base_receipt.get(r.id) {
                Some(p) => p
                None => block_proof_receipt.get(r.id).unwrap_or("")
              }
          }
          if row_own_path != "" {
            match rm_load_q02_receipt_from_disk(row_own_path) {
              Ok(dep_rec) => {
                rec_opt = Some(dep_rec)
                row_src_dig = if source_digest != "" {
                  source_digest
                } else {
                  dep_rec.source_digest
                }
              }
              Err(_) => ()
            }
          }
          if rec_opt is None {
            match backed_ev_receipts.get(r.id) {
              Some(cands) =>
                for cand in cands {
                  let backed_cnt = cand.0
                  let ep = cand.1
                  match rm_load_q02_receipt_from_disk(ep) {
                    Ok(dep_rec) =>
                      if dep_rec.backend == backend &&
                        (
                          dep_rec.consumer_row == r.id ||
                          (backed_cnt == 1 && dep_rec.consumer_row == "")
                        ) {
                        rec_opt = Some(dep_rec)
                        row_src_dig = if source_digest != "" {
                          source_digest
                        } else {
                          dep_rec.source_digest
                        }
                        break
                      }
                    Err(_) => ()
                  }
                }
              None => ()
            }
          }
        }
      }
    }

    q02_rows.push({
      ..@checker.Q02RowInput::formal(r.id, scope_kind, backend),
      binding_direction: dir,
      written_status: r.status,
      assumption_authorized: r.status == "assumed",
      has_any_binding: has_proof || r.status == "signature",
      missing_required_binding: !has_proof || r.status == "signature",
      source_stale: r.stale_source,
      receipt: rec_opt,
      current_tree_sha: eff_tree,
      current_source_digest: row_src_dig,
      plain_uses,
      uses_any: r.uses_any,
      given: r.given,
      external_premises: r.given,
      required_polarity: dir,
    })
  }

  let issued = match
    @checker.issue_consumer_uses_any_receipt(q02_rows, row_id, base_cons) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let encoded = @checker.encode_q02_evidence_receipt_json(issued)
  match @checker.decode_q02_evidence_receipt_json(encoded) {
    Ok(decoded) =>
      if decoded != issued || decoded.consumer_row != row_id {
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
