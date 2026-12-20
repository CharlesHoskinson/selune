///|
/// Native `agentic` CLI subcommands (`pipeline-check` and `pipeline-run`) for
/// Silverfire `Q13-01`..`Q13-48`, backed directly by `hoskinson/selune_coordinator`,
/// `hoskinson/agentic_evidence`, and dual-prelude proved kernel
/// `@cproofs.q13_cli_pipeline_gate_admissible`.

///|
fn cli_q13_select_fixtures(
  target_opt : String?,
  tree_opt : String?,
) -> Result[Array[@coord.PipelineFixtureReport], String] {
  let name = target_opt.unwrap_or("all")
  match name {
    "all" => Ok(@coord.run_all_q13_pipeline_fixtures(tree_oid=tree_opt))
    "q13-09" => Ok([@coord.run_fixture_q13_09_assumed_given_premise(tree_oid=tree_opt)])
    "q13-29" => Ok([@coord.run_fixture_q13_29_selector_accepts_valid_gain()])
    "q13-30" => Ok([@coord.run_fixture_q13_30_selector_rejects_tie()])
    "q13-31" => Ok([@coord.run_fixture_q13_31_selector_rejects_p95()])
    "q13-40" => Ok([@coord.run_fixture_q13_40_done_with_retry_exhausted(tree_oid=tree_opt)])
    "q13-44" => Ok([@coord.run_fixture_q13_44_six_stages_foreign_and_uses(tree_oid=tree_opt)])
    "q13-46" => Ok([@coord.run_fixture_q13_46_three_attempts_one_candidate(tree_oid=tree_opt)])
    "q13-47" => Ok([@coord.run_fixture_q13_47_three_consecutive_candidates(tree_oid=tree_opt)])
    "q13-48" => Ok([@coord.run_fixture_q13_48_stage4b_soundness_block(tree_oid=tree_opt)])
    _ => Err("unknown Q13 pipeline fixture target: " + name)
  }
}

///|
fn cli_q13_register_issuer_spec(
  spec : String,
  reg : @ev.IssuerRegistry,
) -> Result[Unit, String] {
  let trimmed = spec.trim().to_owned()
  match trimmed.split_once(":") {
    Some((role_raw, id_raw)) => {
      let role = role_raw.trim().to_owned()
      let id = id_raw.trim().to_owned()
      if id.is_empty() {
        return Err("Q01-07/SF90-04 empty issuer id in --trusted-issuer '" + spec + "'")
      }
      if role == "coordinator" || role == "master-coordinator" {
        reg.register_master_coordinator(id)
        Ok(())
      } else if role == "backend" || role == "backend-lane" {
        reg.register_backend_lane(id)
        Ok(())
      } else {
        Err("Q01-07/SF90-04 unsupported issuer role '" + role + "' in --trusted-issuer '" + spec + "'")
      }
    }
    None =>
      Err("Q01-07/SF90-04 --trusted-issuer expects <role>:<id>, got '" + spec + "'")
  }
}

///|
fn cli_q13_load_issuer_registry_file(
  fp : String,
  reg : @ev.IssuerRegistry,
) -> Result[Int, String] {
  let raw = @fs.read_file_to_string(fp) catch {
    e => return Err("Q01-07/SF90-04 cannot read --issuer-registry '" + fp + "': " + @debug.to_string(e))
  }
  let parsed = @json.parse(raw) catch {
    e => return Err("Q01-07/SF90-04 invalid JSON in --issuer-registry '" + fp + "': " + @debug.to_string(e))
  }
  let mut count = 0
  match parsed {
    Array(xs) =>
      for x in xs {
        match x {
          String(spec) =>
            match cli_q13_register_issuer_spec(spec, reg) {
              Ok(_) => count += 1
              Err(e) => return Err(e)
            }
          _ => return Err("Q01-07/SF90-04 invalid entry in --issuer-registry array")
        }
      }
    Object(m) => {
      match m.get("master_coordinators") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              String(id) if !id.trim().is_empty() => {
                reg.register_master_coordinator(id.trim().to_owned())
                count += 1
              }
              _ => return Err("Q01-07/SF90-04 invalid entry in master_coordinators")
            }
          }
        Some(_) => return Err("Q01-07/SF90-04 master_coordinators must be an array")
        None => ()
      }
      match m.get("backend_lanes") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              String(id) if !id.trim().is_empty() => {
                reg.register_backend_lane(id.trim().to_owned())
                count += 1
              }
              _ => return Err("Q01-07/SF90-04 invalid entry in backend_lanes")
            }
          }
        Some(_) => return Err("Q01-07/SF90-04 backend_lanes must be an array")
        None => ()
      }
      match m.get("issuers") {
        Some(Array(xs)) =>
          for x in xs {
            match x {
              String(spec) =>
                match cli_q13_register_issuer_spec(spec, reg) {
                  Ok(_) => count += 1
                  Err(e) => return Err(e)
                }
              _ => return Err("Q01-07/SF90-04 invalid entry in issuers")
            }
          }
        Some(_) => return Err("Q01-07/SF90-04 issuers must be an array")
        None => ()
      }
    }
    _ => return Err("Q01-07/SF90-04 --issuer-registry must be a JSON object or array")
  }
  Ok(count)
}

///|
fn cli_q13_parse_envelope_pins_arg(spec : String) -> Result[Array[String], String] {
  let trimmed = spec.trim().to_owned()
  if trimmed.is_empty() {
    return Err("Q01-08/SF90-04 empty envelope pins specification")
  }
  let is_file = @fs.is_file(trimmed) catch { _ => false }
  if is_file {
    let raw = @fs.read_file_to_string(trimmed) catch {
      e => return Err("Q01-08/SF90-04 cannot read envelope pins file '" + trimmed + "': " + @debug.to_string(e))
    }
    let body = raw.trim().to_owned()
    if body.has_prefix("[") {
      let parsed = @json.parse(body) catch {
        e => return Err("Q01-08/SF90-04 invalid JSON in envelope pins file: " + @debug.to_string(e))
      }
      match parsed {
        Array(xs) => {
          let out : Array[String] = []
          for x in xs {
            match x {
              String(s) => out.push(s.trim().to_owned())
              _ => return Err("Q01-08/SF90-04 envelope pins JSON array must contain strings")
            }
          }
          return Ok(out)
        }
        _ => return Err("Q01-08/SF90-04 invalid envelope pins JSON")
      }
    }
    let out : Array[String] = []
    for line_v in body.split("\n") {
      let line = line_v.trim().to_owned()
      if line.is_empty() || line.has_prefix("#") {
        continue
      }
      match line.split_once("\t") {
        Some((_, rhs)) => out.push(rhs.trim().to_owned())
        None => out.push(line)
      }
    }
    return Ok(out)
  }
  let out : Array[String] = []
  for part_v in trimmed.split(",") {
    let p = part_v.trim().to_owned()
    if !p.is_empty() {
      out.push(p)
    }
  }
  if out.is_empty() {
    return Err("Q01-08/SF90-04 no envelope pins parsed from '" + trimmed + "'")
  }
  Ok(out)
}

///|
fn cli_q13_store_attachment_file(
  full : String,
  base_name : String,
  att : @ev.AttachmentStore,
) -> Result[Unit, String] {
  let raw = @fs.read_file_to_bytes(full) catch {
    e => return Err("Q01-08/SF90-04 cannot read artifact file '" + full + "': " + @debug.to_string(e))
  }
  let actual_sha = @ev.sha256_bytes_hex(raw)
  let stem = match base_name.split_once(".") {
    Some((lhs, _)) => lhs.to_owned()
    None => base_name
  }
  if @ev.is_raw_sha256_hex(base_name) {
    att.put_unverified_raw(base_name, raw)
  } else if @ev.is_raw_sha256_hex(stem) {
    att.put_unverified_raw(stem, raw)
  } else {
    att.put_unverified_raw(actual_sha, raw)
  }
  Ok(())
}

///|
fn cli_q13_load_attachments_dir(
  dir : String,
  att : @ev.AttachmentStore,
) -> Result[Unit, String] {
  let entries = @fs.read_dir(dir) catch {
    e => return Err("Q01-08/SF90-04 cannot read artifact store dir '" + dir + "': " + @debug.to_string(e))
  }
  for name in entries {
    let full = dir + "/" + name
    if (@fs.is_dir(full) catch { _ => false }) {
      match cli_q13_load_attachments_dir(full, att) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if (@fs.is_file(full) catch { _ => false }) {
      match cli_q13_store_attachment_file(full, name, att) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  Ok(())
}

///|
fn cli_q13_populate_reads_from_receipt_bytes(
  raw : Bytes,
  roots : Array[String],
  rs : @ev.ReadStore,
) -> Unit {
  if raw.length() == 0 {
    return
  }
  let txt = @utf8.decode_lossy(raw)
  let parsed = @json.parse(txt) catch { _ => return }
  match parsed {
    Object(obj) =>
      match obj.get("reads") {
        Some(Array(items)) =>
          for item in items {
            match item {
              Object(ro) =>
                match ro.get("path") {
                  Some(String(rel)) if !rel.is_empty() && !rel.has_prefix("/") && !rel.contains("..") =>
                    for root in roots {
                      let full = root + "/" + rel
                      if (@fs.is_file(full) catch { _ => false }) {
                        let bs = @fs.read_file_to_bytes(full) catch { _ => continue }
                        rs.put_unverified_raw(rel, bs)
                        break
                      }
                    }
                  _ => ()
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
/// `agentic --repo DIR pipeline-check [--target FIXTURE] [--file RECEIPT.json | --receipt-json JSON] [--receipt CHAIN.json ... | --chain-json JSON] [--expected-stage STAGE] [--stop-state-json JSON | --stop-state-file PATH] [--trusted-issuer ROLE:ID ...] [--expected-envelope HEX] [--expected-chain-envelope HEX ...] [--attachments-dir DIR ...] [--reads-dir DIR] [--require-clean|--strict-proof-gate]`
pub fn cmd_cli_pipeline_check(
  repo : String,
  target_opt : String?,
  receipt_file_opt : String?,
  require_clean : Bool,
  receipt_json_opt? : String? = None,
  chain_files? : Array[String] = [],
  chain_json_opt? : String? = None,
  expected_stage_opt? : String? = None,
  stop_state_json_opt? : String? = None,
  stop_state_file_opt? : String? = None,
  stage2_link_receipt_file_opt? : String? = None,
  stage2_link_receipt_json_opt? : String? = None,
  stage2_nodes_file_opt? : String? = None,
  stage2_nodes_json_opt? : String? = None,
  stage2_target_opt? : String? = None,
  stage2_level_opt? : String? = None,
  stage2_toolchain_opt? : String? = None,
  stage2_assumptions_opt? : String? = None,
  stage2_method_opt? : String? = None,
  stage2_backend_opt? : String? = None,
  stage2_tool_opt? : String? = None,
  trusted_issuers? : Array[String] = [],
  issuer_registry_file_opt? : String? = None,
  expected_envelope_opt? : String? = None,
  expected_chain_envelopes? : Array[String] = [],
  envelope_pins_arg_opt? : String? = None,
  attachment_dirs? : Array[String] = [],
  attachment_files? : Array[String] = [],
  reads_dir_opt? : String? = None,
) -> Result[Json, String] {
  let has_stage2_mode = stage2_link_receipt_file_opt is Some(_) ||
    stage2_link_receipt_json_opt is Some(_)
  if has_stage2_mode {
    if receipt_file_opt is Some(_) || receipt_json_opt is Some(_) {
      return Err(
        "Q13 pipeline-check cannot combine gate receipt flags with --stage2-link-receipt-file/--stage2-link-receipt-json",
      )
    }
    let raw_s2_receipt = match
      (stage2_link_receipt_file_opt, stage2_link_receipt_json_opt) {
      (Some(_), Some(_)) =>
        return Err(
          "Q13 pipeline-check specify at most one of --stage2-link-receipt-file or --stage2-link-receipt-json",
        )
      (Some(fp), None) =>
        @fs.read_file_to_string(fp) catch {
          e =>
            return Err(
              "failed to read --stage2-link-receipt-file '" +
              fp +
              "': " +
              @debug.to_string(e),
            )
        }
      (None, Some(raw)) => raw
      (None, None) => ""
    }
    let raw_s2_nodes = match (stage2_nodes_file_opt, stage2_nodes_json_opt) {
      (Some(_), Some(_)) =>
        return Err(
          "Q13 pipeline-check specify at most one of --stage2-nodes-file or --stage2-nodes-json",
        )
      (Some(fp), None) =>
        @fs.read_file_to_string(fp) catch {
          e =>
            return Err(
              "failed to read --stage2-nodes-file '" +
              fp +
              "': " +
              @debug.to_string(e),
            )
        }
      (None, Some(raw)) => raw
      (None, None) =>
        return Err(
          "Q13 pipeline-check Stage 2 link verification requires --stage2-nodes-json or --stage2-nodes-file",
        )
    }
    let target = match stage2_target_opt {
      Some(t) => t
      None =>
        return Err(
          "Q13 pipeline-check Stage 2 link verification requires --stage2-target",
        )
    }
    let level = match stage2_level_opt {
      Some(l) => l
      None =>
        return Err(
          "Q13 pipeline-check Stage 2 link verification requires --stage2-level",
        )
    }
    let tc = match stage2_toolchain_opt {
      Some(v) => v
      None =>
        return Err(
          "Q13 pipeline-check Stage 2 link verification requires --stage2-toolchain",
        )
    }
    let tree = match @coord.resolve_repo_tree_oid(repo) {
      Ok(t) => t
      Err(e) =>
        return Err("Q13 pipeline-check failed to resolve HEAD^{tree}: " + e)
    }
    let dirty = match @coord.resolve_repo_dirty_count(repo) {
      Ok(d) => d
      Err(e) =>
        if require_clean {
          return Err(
            "Q13 pipeline-check failed to check git status --porcelain: " + e,
          )
        } else {
          0
        }
    }
    let tree_ok = @ev.is_valid_nonzero_tree_sha(tree)
    if !@cproofs.q13_cli_pipeline_gate_admissible(
        tree_ok, require_clean, dirty, 1, 0,
      ) {
      return Err(
        "Q13 pipeline-check Stage 2 gate failed (tree_ok=" +
        tree_ok.to_string() +
        ", require_clean=" +
        require_clean.to_string() +
        ", dirty=" +
        dirty.to_string() +
        ")",
      )
    }
    let res = match
      @coord.verify_stage2_link_cli(
        raw_receipt_json=raw_s2_receipt,
        nodes_json=raw_s2_nodes,
        release_target=target,
        expected_level_str=level,
        toolchain_digest=tc,
        assumptions_csv=stage2_assumptions_opt.unwrap_or(""),
        live_tree=Some(tree),
        dirty_count=Some(dirty),
        require_clean~,
        expected_method_name=stage2_method_opt.unwrap_or("release-path-link"),
        expected_backend=stage2_backend_opt.unwrap_or("mars-release-linker"),
        expected_tool=stage2_tool_opt.unwrap_or("mars1"),
      ) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    return Ok(
      jobj([
        ("ok", jbool(true)),
        ("execution_mode", jstr("stage2-link-verification")),
        ("result", jstr("passed")),
        ("receipt_sha256", jstr(res.receipt_sha256)),
        ("release_target", jstr(res.release_target)),
        ("tree", jstr(res.tree)),
        ("evidence_level", jstr(res.evidence_level)),
        ("stage2_graph_sha256", jstr(res.stage2_graph_sha256)),
        (
          "excluded_assumptions",
          Json::array(res.excluded_assumptions.map(jstr)),
        ),
        ("row_count", Json::number(res.row_count.to_double())),
      ]),
    )
  }
  let raw_receipt_opt : String? = match (receipt_file_opt, receipt_json_opt) {
    (Some(fp), _) => {
      let raw = @fs.read_file_to_string(fp) catch {
        e =>
          return Err(
            "failed to read receipt file '" + fp + "': " + @debug.to_string(e),
          )
      }
      Some(raw)
    }
    (None, Some(raw)) => Some(raw)
    (None, None) => None
  }
  match raw_receipt_opt {
    Some(raw) => {
      let tree = match @coord.resolve_repo_tree_oid(repo) {
        Ok(t) => t
        Err(e) =>
          return Err("Q13 pipeline-check failed to resolve HEAD^{tree}: " + e)
      }
      let dirty = match @coord.resolve_repo_dirty_count(repo) {
        Ok(d) => d
        Err(e) =>
          if require_clean {
            return Err(
              "Q13 pipeline-check failed to check git status --porcelain: " + e,
            )
          } else {
            0
          }
      }
      let tree_ok = @ev.is_valid_nonzero_tree_sha(tree)
      if !@cproofs.q13_cli_pipeline_gate_admissible(
          tree_ok, require_clean, dirty, 1, 0,
        ) {
        return Err(
          "Q13 pipeline-check gate failed (tree_ok=" +
          tree_ok.to_string() +
          ", require_clean=" +
          require_clean.to_string() +
          ", dirty=" +
          dirty.to_string() +
          ")",
        )
      }
      let exp_stage : @coord.PipelineStage? = match expected_stage_opt {
        None => None
        Some(tag) =>
          match @coord.PipelineStage::from_tag(tag) {
            Some(s) if s.code() >= @coord.Stage1.code() &&
              s.code() <= @coord.Stage6.code() => Some(s)
            _ => return Err("Q13 pipeline-check invalid --expected-stage: '" + tag + "'")
          }
      }
      let chain_bytes : Array[Bytes] = []
      match chain_json_opt {
        Some(cj) =>
          match @coord.parse_receipt_chain_json_array_raw(cj) {
            Ok(arr) =>
              for b in arr {
                chain_bytes.push(b)
              }
            Err(e) => return Err(e)
          }
        None => ()
      }
      for cf in chain_files {
        let bs = @fs.read_file_to_bytes(cf) catch {
          e =>
            return Err(
              "failed to read chain receipt file '" + cf + "': " + @debug.to_string(e),
            )
        }
        chain_bytes.push(bs)
      }
      let stop_state_raw_opt : String? = match (stop_state_file_opt, stop_state_json_opt) {
        (Some(sf), _) => {
          let sraw = @fs.read_file_to_string(sf) catch {
            e =>
              return Err(
                "failed to read stop-state file '" + sf + "': " + @debug.to_string(e),
              )
          }
          Some(sraw)
        }
        (None, Some(sraw)) => Some(sraw)
        (None, None) => None
      }
      let ind_stop : @coord.IndependentStopState? = match stop_state_raw_opt {
        None => None
        Some(sraw) =>
          match @coord.parse_independent_stop_state_json(sraw) {
            Ok(st) => Some(st)
            Err(e) => return Err(e)
          }
      }
      // SF90-04: Build trusted GateVerifier, verified AttachmentStore, ReadStore, and external envelope pins
      let gv_opt : @ev.GateVerifier? = if trusted_issuers.is_empty() &&
        issuer_registry_file_opt is None {
        None
      } else {
        let reg = @ev.IssuerRegistry::new()
        let mut reg_count = 0
        for spec in trusted_issuers {
          match cli_q13_register_issuer_spec(spec, reg) {
            Ok(_) => reg_count += 1
            Err(e) => return Err(e)
          }
        }
        match issuer_registry_file_opt {
          Some(fp) =>
            match cli_q13_load_issuer_registry_file(fp, reg) {
              Ok(c) => reg_count += c
              Err(e) => return Err(e)
            }
          None => ()
        }
        if reg_count == 0 {
          None
        } else {
          let trust_cat = @ev.TrustCatalog::new(
            catalog_name="silverfire-agentic-pipeline-check",
            catalog_sha256=@ev.sha256_utf8_hex(
              "silverfire-agentic-pipeline-check",
            ),
          )
          Some(@ev.GateVerifier::new(issuers=reg, trust_catalog=trust_cat))
        }
      }
      let att_opt : @ev.AttachmentStore? = if attachment_dirs.is_empty() &&
        attachment_files.is_empty() {
        None
      } else {
        let att = @ev.AttachmentStore::new()
        for dir in attachment_dirs {
          match cli_q13_load_attachments_dir(dir, att) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
        for af in attachment_files {
          let base = match af.rev_find("/") {
            Some(pos) => af[pos + 1:].to_owned()
            None => af
          }
          match cli_q13_store_attachment_file(af, base, att) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
        Some(att)
      }
      let all_chain_envs : Array[String] = []
      match envelope_pins_arg_opt {
        Some(spec) =>
          match cli_q13_parse_envelope_pins_arg(spec) {
            Ok(pins) =>
              for p in pins {
                all_chain_envs.push(p)
              }
            Err(e) => return Err(e)
          }
        None => ()
      }
      for p in expected_chain_envelopes {
        all_chain_envs.push(p.trim().to_owned())
      }
      let chain_envs_opt : Array[String]? = if all_chain_envs.is_empty() {
        None
      } else {
        Some(all_chain_envs)
      }
      let read_roots : Array[String] = []
      match reads_dir_opt {
        Some(d) => read_roots.push(d)
        None => ()
      }
      read_roots.push(repo)
      let rs = @ev.ReadStore::new()
      cli_q13_populate_reads_from_receipt_bytes(
        @utf8.encode(raw),
        read_roots,
        rs,
      )
      for cb in chain_bytes {
        cli_q13_populate_reads_from_receipt_bytes(cb, read_roots, rs)
      }
      let res = match
        @coord.verify_pipeline_check_gate_receipt(
          raw_json=raw,
          live_tree=Some(tree),
          dirty_count=Some(dirty),
          require_clean~,
          expected_stage=exp_stage,
          chain_receipt_bytes=chain_bytes,
          independent_stop_state=ind_stop,
          gate_verifier=gv_opt,
          attachment_store=att_opt,
          read_store=Some(rs),
          expected_receipt_envelope_sha256=expected_envelope_opt,
          expected_chain_envelopes=chain_envs_opt,
        ) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      return Ok(
        jobj([
          ("ok", jbool(true)),
          ("execution_mode", jstr("receipt-verification")),
          ("result", jstr("passed")),
          ("receipt_sha256", jstr(res.receipt_sha256)),
          ("kind", jstr(res.kind)),
          ("tree", jstr(res.tree)),
          ("stage", jstr(res.stage)),
          ("advancing", jbool(res.advancing)),
          ("applied_stop_reason", jstr(res.applied_stop_reason)),
          ("holding_triggers", Json::array(res.holding_triggers.map(jstr))),
          ("chain_digests", Json::array(res.chain_digests.map(jstr))),
        ]),
      )
    }
    None => ()
  }
  cmd_cli_pipeline_run(repo, target_opt, require_clean)
}

///|
/// `agentic --repo DIR pipeline-run [--target all|q13-09|...|q13-48] [--strict-proof-gate]`
pub fn cmd_cli_pipeline_run(
  repo : String,
  target_opt : String?,
  require_clean : Bool,
) -> Result[Json, String] {
  let tree = match @coord.resolve_repo_tree_oid(repo) {
    Ok(t) => t
    Err(e) => return Err("Q13 pipeline-run failed to resolve HEAD^{tree}: " + e)
  }
  let dirty = match @coord.resolve_repo_dirty_count(repo) {
    Ok(d) => d
    Err(e) =>
      if require_clean {
        return Err("Q13 pipeline-run failed to check git status --porcelain: " + e)
      } else {
        0
      }
  }
  let tree_ok = @ev.is_valid_nonzero_tree_sha(tree)
  let reports = match cli_q13_select_fixtures(target_opt, Some(tree)) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let mut failed = 0
  let fixture_ids : Array[Json] = []
  for rep in reports {
    if !rep.passed {
      failed += 1
    }
    fixture_ids.push(jstr(rep.fixture_id))
  }
  let gate_ok = @cproofs.q13_cli_pipeline_gate_admissible(
    tree_ok,
    require_clean,
    dirty,
    reports.length(),
    failed,
  )
  if !gate_ok {
    return Err(
      "Q13 pipeline gate failed (tree_ok=" +
      tree_ok.to_string() +
      ", dirty=" +
      dirty.to_string() +
      ", failed=" +
      failed.to_string() +
      ")",
    )
  }
  Ok(
    jobj([
      ("ok", jbool(true)),
      ("execution_mode", jstr("simulated-fixture")),
      ("result", jstr("passed")),
      ("resolved_tree", jstr(tree)),
      ("dirty_count", Json::number(dirty.to_double())),
      ("fixture_count", Json::number(reports.length().to_double())),
      ("fixtures", Json::array(fixture_ids)),
    ]),
  )
}
