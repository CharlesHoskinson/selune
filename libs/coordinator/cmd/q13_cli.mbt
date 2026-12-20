///|
/// Native CLI handlers for `coordinator pipeline-check` and `coordinator pipeline-run`
/// (`Q13-01`..`Q13-48`, Errata E2 & E3).
/// Resolves live `HEAD^{tree}` and `git status --porcelain` dirty count on `--repo-root`,
/// verifies decoded `@ev.ReceiptV2` bytes (rejecting 40/64-zero placeholder tree OIDs),
/// and exercises the proved Q13 six-stage pipeline controller end-to-end.

///|
fn q13_run_named_fixture(
  name : String,
  tree_opt : String?,
) -> Result[Array[@coord.PipelineFixtureReport], String] {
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
    _ =>
      Err(
        "unknown Q13 fixture '" +
        name +
        "' (expected all|q13-09|q13-29|q13-30|q13-31|q13-40|q13-44|q13-46|q13-47|q13-48)",
      )
  }
}

///|
fn q13_render_fixtures_json(
  cmd : String,
  repo_root : String,
  live_tree : String?,
  dirty_count : Int32?,
  reports : Array[@coord.PipelineFixtureReport],
) -> (Int32, String) {
  let mut all_ok = !reports.is_empty()
  for r in reports {
    if !r.passed {
      all_ok = false
    }
  }
  let sb = StringBuilder()
  sb.write_string("{\"ok\":")
  sb.write_string(if all_ok { "true" } else { "false" })
  sb.write_string(",\"execution_mode\":\"simulated-fixture\"")
  sb.write_string(",\"command\":")
  sb.write_string(@ev.json_string(cmd))
  sb.write_string(",\"repo_root\":")
  sb.write_string(@ev.json_string(repo_root))
  match live_tree {
    Some(t) => {
      sb.write_string(",\"resolved_tree\":")
      sb.write_string(@ev.json_string(t))
    }
    None => ()
  }
  match dirty_count {
    Some(d) => {
      sb.write_string(",\"dirty_count\":")
      sb.write_string(d.to_string())
    }
    None => ()
  }
  sb.write_string(",\"result\":")
  sb.write_string(@ev.json_string(if all_ok { "passed" } else { "failed" }))
  sb.write_string(",\"fixtures\":[")
  for i in 0..<reports.length() {
    if i > 0 {
      sb.write_char(',')
    }
    sb.write_string(reports[i].to_json())
  }
  sb.write_string("]}")
  (if all_ok { 0 } else { 1 }, sb.to_string())
}

///|
fn q13_cli_is_safe_rel_path(p : String) -> Bool {
  let t = p.trim().to_owned()
  !t.is_empty() &&
  !t.has_prefix("/") &&
  !t.has_prefix("\\") &&
  !t.contains("..") &&
  !t.contains("\u0000")
}

///|
fn q13_cli_register_issuer_spec(
  spec : String,
  reg : @ev.IssuerRegistry,
) -> Result[Unit, String] {
  match spec.split_once(":") {
    None =>
      Err(
        "Q01-07/SF90-04 invalid --trusted-issuer '" +
        spec +
        "' (expected coordinator:<id> or backend:<id>)",
      )
    Some((role_v, id_v)) => {
      let role = role_v.trim().to_owned().to_lower()
      let id = id_v.trim().to_owned()
      if id.is_empty() {
        return Err("Q01-07/SF90-04 empty issuer id in --trusted-issuer")
      }
      if role == "coordinator" ||
        role == "master-coordinator" ||
        role == "master_coordinator" {
        reg.register_master_coordinator(id)
        Ok(())
      } else if role == "backend" ||
        role == "backend-lane" ||
        role == "backend_lane" {
        reg.register_backend_lane(id)
        Ok(())
      } else {
        Err(
          "Q01-07/SF90-04 unknown role '" +
          role +
          "' in --trusted-issuer (expected coordinator or backend)",
        )
      }
    }
  }
}

///|
fn q13_cli_load_issuer_registry_file(
  path : String,
  reg : @ev.IssuerRegistry,
) -> Result[Int, String] {
  let raw = @fs.read_file_to_string(path) catch {
    e =>
      return Err(
        "Q01-07/SF90-04 cannot read --issuer-registry '" +
        path +
        "': " +
        @debug.to_string(e),
      )
  }
  let parsed = @json.parse(raw) catch {
    e =>
      return Err(
        "Q01-07/SF90-04 invalid JSON in --issuer-registry '" +
        path +
        "': " +
        @debug.to_string(e),
      )
  }
  let mut count = 0
  match parsed {
    Array(items) =>
      for item in items {
        match item {
          String(spec) => {
            match q13_cli_register_issuer_spec(spec, reg) {
              Ok(_) => count += 1
              Err(e) => return Err(e)
            }
          }
          _ =>
            return Err(
              "Q01-07/SF90-04 --issuer-registry array elements must be strings",
            )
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
              _ =>
                return Err(
                  "Q01-07/SF90-04 invalid entry in master_coordinators",
                )
            }
          }
        Some(_) =>
          return Err("Q01-07/SF90-04 master_coordinators must be an array")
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
                match q13_cli_register_issuer_spec(spec, reg) {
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
    _ =>
      return Err(
        "Q01-07/SF90-04 --issuer-registry must be a JSON object or array",
      )
  }
  Ok(count)
}

///|
fn q13_cli_parse_envelope_pins_arg(
  spec : String,
) -> Result[Array[String], String] {
  let trimmed = spec.trim().to_owned()
  if trimmed.is_empty() {
    return Err("Q01-08/SF90-04 empty envelope pins specification")
  }
  let is_file = @fs.is_file(trimmed) catch { _ => false }
  if is_file {
    let raw = @fs.read_file_to_string(trimmed) catch {
      e =>
        return Err(
          "Q01-08/SF90-04 cannot read envelope pins file '" +
          trimmed +
          "': " +
          @debug.to_string(e),
        )
    }
    let body = raw.trim().to_owned()
    if body.has_prefix("[") {
      let parsed = @json.parse(body) catch {
        e =>
          return Err(
            "Q01-08/SF90-04 invalid JSON in envelope pins file: " +
            @debug.to_string(e),
          )
      }
      match parsed {
        Array(xs) => {
          let out : Array[String] = []
          for x in xs {
            match x {
              String(s) => out.push(s.trim().to_owned())
              _ =>
                return Err(
                  "Q01-08/SF90-04 envelope pins JSON array must contain strings",
                )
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
      // Support both bare `<64-hex>` lines and TSV `<id>\t<64-hex>` lines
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
fn q13_cli_store_attachment_file(
  full : String,
  base_name : String,
  att : @ev.AttachmentStore,
) -> Result[Unit, String] {
  let raw = @fs.read_file_to_bytes(full) catch {
    e =>
      return Err(
        "Q01-08/SF90-04 cannot read artifact file '" +
        full +
        "': " +
        @debug.to_string(e),
      )
  }
  let actual_sha = @ev.sha256_bytes_hex(raw)
  // If file is stored under its content-addressed 64-hex filename, preserve that key
  // so modified bytes on disk trigger `AttachmentDigestMismatch` in Q01!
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
fn q13_cli_load_attachments_dir(
  dir : String,
  att : @ev.AttachmentStore,
) -> Result[Unit, String] {
  let entries = @fs.read_dir(dir) catch {
    e =>
      return Err(
        "Q01-08/SF90-04 cannot read artifact store dir '" +
        dir +
        "': " +
        @debug.to_string(e),
      )
  }
  for name in entries {
    let full = dir + "/" + name
    if (@fs.is_dir(full) catch { _ => false }) {
      match q13_cli_load_attachments_dir(full, att) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    } else if (@fs.is_file(full) catch { _ => false }) {
      match q13_cli_store_attachment_file(full, name, att) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
    }
  }
  Ok(())
}

///|
fn q13_cli_populate_reads_from_receipt_bytes(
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
                  Some(String(p)) =>
                    if q13_cli_is_safe_rel_path(p) {
                      match rs.get_raw(p) {
                        Some(_) => ()
                        None =>
                          for root in roots {
                            if !root.is_empty() {
                              let full = root + "/" + p
                              if (@fs.is_file(full) catch { _ => false }) {
                                let bs = @fs.read_file_to_bytes(full) catch {
                                  _ => b""
                                }
                                rs.put_unverified_raw(p, bs)
                                break
                              }
                            }
                          }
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
/// Dispatch `pipeline-check` or `pipeline-run` CLI subcommand.
fn dispatch_pipeline_cli(
  sub : String,
  args : Array[String],
  tree_resolver : &@coord.RepoTreeResolver,
) -> (Int32, String) {
  let mut repo_root : String? = None
  let mut fixture_name : String? = None
  let mut receipt_json : String? = None
  let mut receipt_file : String? = None
  let mut chain_json : String? = None
  let chain_files : Array[String] = []
  let mut expected_stage_str : String? = None
  let mut stop_state_json : String? = None
  let trusted_issuers : Array[String] = []
  let mut issuer_registry_file : String? = None
  let mut expected_envelope : String? = None
  let expected_chain_envelopes : Array[String] = []
  let mut envelope_pins_arg : String? = None
  let attachment_dirs : Array[String] = []
  let attachment_files : Array[String] = []
  let mut reads_dir : String? = None
  let mut stage2_receipt_file : String? = None
  let mut stage2_receipt_json : String? = None
  let mut stage2_nodes_file : String? = None
  let mut stage2_nodes_json : String? = None
  let mut stage2_target : String? = None
  let mut stage2_level : String? = None
  let mut stage2_toolchain : String? = None
  let mut toolchain_lock : String? = None
  let lane_locks : Array[String] = []
  let mut stage2_assumptions : String? = None
  let mut stage2_method : String? = None
  let mut stage2_backend : String? = None
  let mut stage2_tool : String? = None
  let mut require_clean = false
  let seen : Map[String, Bool] = Map([])
  let mut i = 2
  while i < args.length() {
    let flag = args[i]
    let repeatable = flag == "--lane-lock" ||
      flag == "--chain-file" ||
      flag == "--trusted-issuer" ||
      flag == "--expected-chain-envelope" ||
      flag == "--attachments-dir" ||
      flag == "--artifact-store" ||
      flag == "--attachment"
    if !repeatable {
      if seen.contains(flag) {
        return cli_error("duplicate flag: " + flag)
      }
      seen[flag] = true
    }
    if flag == "--require-clean" {
      require_clean = true
      i += 1
      continue
    }
    if i + 1 >= args.length() {
      return cli_error("missing value or unknown flag: " + flag)
    }
    let value = args[i + 1]
    if flag == "--repo-root" {
      if value.trim().is_empty() || value.has_prefix("--") {
        return cli_error("--repo-root requires a non-empty directory path")
      }
      repo_root = Some(value)
    } else if flag == "--fixture" {
      fixture_name = Some(value)
    } else if flag == "--receipt-json" && sub == "pipeline-check" {
      receipt_json = Some(value)
    } else if flag == "--receipt-file" && sub == "pipeline-check" {
      receipt_file = Some(value)
    } else if flag == "--chain-json" && sub == "pipeline-check" {
      chain_json = Some(value)
    } else if flag == "--chain-file" && sub == "pipeline-check" {
      chain_files.push(value)
    } else if flag == "--expected-stage" && sub == "pipeline-check" {
      expected_stage_str = Some(value)
    } else if flag == "--stop-state-json" && sub == "pipeline-check" {
      stop_state_json = Some(value)
    } else if flag == "--trusted-issuer" && sub == "pipeline-check" {
      trusted_issuers.push(value)
    } else if flag == "--issuer-registry" && sub == "pipeline-check" {
      issuer_registry_file = Some(value)
    } else if flag == "--expected-envelope" && sub == "pipeline-check" {
      expected_envelope = Some(value)
    } else if flag == "--expected-chain-envelope" && sub == "pipeline-check" {
      expected_chain_envelopes.push(value)
    } else if (flag == "--expected-chain-envelopes" || flag == "--envelope-pins") &&
      sub == "pipeline-check" {
      envelope_pins_arg = Some(value)
    } else if (flag == "--attachments-dir" || flag == "--artifact-store") &&
      sub == "pipeline-check" {
      attachment_dirs.push(value)
    } else if flag == "--attachment" && sub == "pipeline-check" {
      attachment_files.push(value)
    } else if flag == "--reads-dir" && sub == "pipeline-check" {
      reads_dir = Some(value)
    } else if flag == "--stage2-link-receipt-file" && sub == "pipeline-check" {
      stage2_receipt_file = Some(value)
    } else if flag == "--stage2-link-receipt-json" && sub == "pipeline-check" {
      stage2_receipt_json = Some(value)
    } else if flag == "--stage2-nodes-file" && sub == "pipeline-check" {
      stage2_nodes_file = Some(value)
    } else if flag == "--stage2-nodes-json" && sub == "pipeline-check" {
      stage2_nodes_json = Some(value)
    } else if flag == "--stage2-target" && sub == "pipeline-check" {
      stage2_target = Some(value)
    } else if flag == "--stage2-level" && sub == "pipeline-check" {
      stage2_level = Some(value)
    } else if flag == "--stage2-toolchain" && sub == "pipeline-check" {
      stage2_toolchain = Some(value)
    } else if flag == "--toolchain-lock" && sub == "pipeline-check" {
      toolchain_lock = Some(value)
    } else if flag == "--lane-lock" && sub == "pipeline-check" {
      lane_locks.push(value)
    } else if flag == "--stage2-assumptions" && sub == "pipeline-check" {
      stage2_assumptions = Some(value)
    } else if flag == "--stage2-method" && sub == "pipeline-check" {
      stage2_method = Some(value)
    } else if flag == "--stage2-backend" && sub == "pipeline-check" {
      stage2_backend = Some(value)
    } else if flag == "--stage2-tool" && sub == "pipeline-check" {
      stage2_tool = Some(value)
    } else {
      return cli_error("unknown flag for " + sub + ": " + flag)
    }
    i += 2
  }

  let has_stage2_mode = stage2_receipt_file is Some(_) ||
    stage2_receipt_json is Some(_)
  let effective_root = repo_root.unwrap_or(".")
  let mut live_tree : String? = None
  let mut dirty_count : Int32? = None
  let has_receipt_mode = receipt_json is Some(_) || receipt_file is Some(_)
  if repo_root is Some(_) || !has_receipt_mode || has_stage2_mode {
    match tree_resolver.resolve_head_tree(effective_root) {
      Ok(oid) => {
        if !@ev.is_valid_nonzero_tree_sha(oid) {
          return cli_error(
            "resolved HEAD^{tree} rejected as zero/invalid OID: " + oid,
          )
        }
        live_tree = Some(oid)
      }
      Err(e) =>
        if repo_root is Some(_) {
          return cli_error("failed to resolve live HEAD^{tree}: " + e)
        }
    }
    match @coord.resolve_repo_dirty_count(effective_root) {
      Ok(d) => dirty_count = Some(d)
      Err(e) =>
        if repo_root is Some(_) && require_clean {
          return cli_error("failed to check git status --porcelain: " + e)
        }
    }
  }
  if require_clean {
    match dirty_count {
      Some(0) => ()
      Some(d) =>
        return (
          1,
          "{\"ok\":false,\"command\":" +
          @ev.json_string(sub) +
          ",\"result\":\"failed\",\"dirty_count\":" +
          d.to_string() +
          ",\"error\":\"Q13-05 clean repository tree required (dirty_count > 0)\"}",
        )
      None =>
        return cli_error(
          "Q13-05 --require-clean requires live git status --porcelain check",
        )
    }
  }

  // Strict Stage 2 MARS release link receipt verification mode (`W3-03`):
  // `pipeline-check (--stage2-link-receipt-file PATH | --stage2-link-receipt-json JSON)`
  let resolved_lock_tc : String? = match toolchain_lock {
    Some(lp) => {
      let res = try
        @tc.load_and_compute_lock_set_digest(
          lp,
          lane_locks,
          repo_root=effective_root,
        )
      catch {
        e =>
          return cli_error(
            "Q05 ToolchainDigest resolution failed: " +
            @tc.format_lock_model_error(e),
          )
      }
      Some(res.toolchain_digest)
    }
    None =>
      if !lane_locks.is_empty() {
        return cli_error("--lane-lock requires --toolchain-lock")
      } else {
        None
      }
  }
  if has_stage2_mode {
    if receipt_json is Some(_) {
      return cli_error(
        "cannot combine --receipt-json with --stage2-link-receipt-file/--stage2-link-receipt-json",
      )
    }
    let raw_s2_receipt = match (stage2_receipt_file, stage2_receipt_json) {
      (Some(_), Some(_)) =>
        return cli_error(
          "specify at most one of --stage2-link-receipt-file or --stage2-link-receipt-json",
        )
      (Some(fp), None) =>
        match @coord.read_host_file_string(fp) {
          Ok(s) => s
          Err(e) =>
            return (
              1,
              "{\"ok\":false,\"execution_mode\":\"stage2-link-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
              @ev.json_string("failed to read --stage2-link-receipt-file: " + e) +
              "}",
            )
        }
      (None, Some(raw)) => raw
      (None, None) => ""
    }
    let raw_s2_nodes = match (stage2_nodes_file, stage2_nodes_json) {
      (Some(_), Some(_)) =>
        return cli_error(
          "specify at most one of --stage2-nodes-file or --stage2-nodes-json",
        )
      (Some(fp), None) =>
        match @coord.read_host_file_string(fp) {
          Ok(s) => s
          Err(e) =>
            return (
              1,
              "{\"ok\":false,\"execution_mode\":\"stage2-link-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
              @ev.json_string("failed to read --stage2-nodes-file: " + e) +
              "}",
            )
        }
      (None, Some(raw)) => raw
      (None, None) =>
        return cli_error(
          "Stage 2 link verification requires --stage2-nodes-json or --stage2-nodes-file",
        )
    }
    let target = match stage2_target {
      Some(t) => t
      None =>
        return cli_error("Stage 2 link verification requires --stage2-target")
    }
    let level = match stage2_level {
      Some(l) => l
      None =>
        return cli_error("Stage 2 link verification requires --stage2-level")
    }
    let tc = match (stage2_toolchain, resolved_lock_tc) {
      (Some(v), _) => v
      (None, Some(v)) => v
      (None, None) =>
        return cli_error(
          "Stage 2 link verification requires --stage2-toolchain or --toolchain-lock",
        )
    }
    match
      @coord.verify_stage2_link_cli(
        raw_receipt_json=raw_s2_receipt,
        nodes_json=raw_s2_nodes,
        release_target=target,
        expected_level_str=level,
        toolchain_digest=tc,
        assumptions_csv=stage2_assumptions.unwrap_or(""),
        live_tree~,
        dirty_count~,
        require_clean~,
        expected_method_name=stage2_method.unwrap_or("release-path-link"),
        expected_backend=stage2_backend.unwrap_or("mars-release-linker"),
        expected_tool=stage2_tool.unwrap_or("mars1"),
      ) {
      Ok(res) =>
        return (
          0,
          "{\"ok\":true,\"execution_mode\":\"stage2-link-verification\",\"command\":\"pipeline-check\",\"result\":\"passed\",\"receipt_sha256\":" +
          @ev.json_string(res.receipt_sha256) +
          ",\"release_target\":" +
          @ev.json_string(res.release_target) +
          ",\"tree\":" +
          @ev.json_string(res.tree) +
          ",\"evidence_level\":" +
          @ev.json_string(res.evidence_level) +
          ",\"stage2_graph_sha256\":" +
          @ev.json_string(res.stage2_graph_sha256) +
          ",\"excluded_assumptions\":" +
          @ev.json_string_array(res.excluded_assumptions) +
          ",\"row_count\":" +
          res.row_count.to_string() +
          "}",
        )
      Err(e) =>
        return (
          1,
          "{\"ok\":false,\"execution_mode\":\"stage2-link-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
          @ev.json_string(e) +
          "}",
        )
    }
  }

  // Strict ReceiptV2 gate verification mode (`W3-10`, `SF90-03`, `SF90-04`):
  // `pipeline-check (--receipt-json JSON | --receipt-file PATH) ...`
  let resolved_receipt_raw : String? = match (receipt_file, receipt_json) {
    (Some(_), Some(_)) =>
      return cli_error(
        "specify at most one of --receipt-file or --receipt-json",
      )
    (Some(fp), None) =>
      match @coord.read_host_file_string(fp) {
        Ok(s) => Some(s)
        Err(e) =>
          return (
            1,
            "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
            @ev.json_string("failed to read --receipt-file: " + e) +
            "}",
          )
      }
    (None, Some(s)) => Some(s)
    (None, None) => None
  }
  match resolved_receipt_raw {
    Some(raw_str) => {
      let exp_stage : @coord.PipelineStage? = match expected_stage_str {
        None => None
        Some(tag) =>
          match @coord.PipelineStage::from_tag(tag) {
            Some(s) if s.code() >= @coord.Stage1.code() &&
              s.code() <= @coord.Stage6.code() => Some(s)
            _ =>
              return (
                1,
                "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                @ev.json_string("invalid --expected-stage: '" + tag + "'") +
                "}",
              )
          }
      }
      let chain_bytes : Array[Bytes] = []
      match chain_json {
        Some(cj) =>
          match @coord.parse_receipt_chain_json_array_raw(cj) {
            Ok(arr) =>
              for b in arr {
                chain_bytes.push(b)
              }
            Err(e) =>
              return (
                1,
                "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                @ev.json_string(e) +
                "}",
              )
          }
        None => ()
      }
      for cf in chain_files {
        let bs = @fs.read_file_to_bytes(cf) catch {
          e =>
            return (
              1,
              "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
              @ev.json_string(
                "failed to read --chain-file '" +
                cf +
                "': " +
                @debug.to_string(e),
              ) +
              "}",
            )
        }
        chain_bytes.push(bs)
      }
      let ind_stop : @coord.IndependentStopState? = match stop_state_json {
        None => None
        Some(sj) =>
          match @coord.parse_independent_stop_state_json(sj) {
            Ok(st) => Some(st)
            Err(e) =>
              return (
                1,
                "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                @ev.json_string(e) +
                "}",
              )
          }
      }
      // Build trusted GateVerifier from --trusted-issuer / --issuer-registry (fail closed if absent!)
      let gv_opt : @ev.GateVerifier? = if trusted_issuers.is_empty() &&
        issuer_registry_file is None {
        None
      } else {
        let reg = @ev.IssuerRegistry::new()
        let mut reg_count = 0
        for spec in trusted_issuers {
          match q13_cli_register_issuer_spec(spec, reg) {
            Ok(_) => reg_count += 1
            Err(e) =>
              return (
                1,
                "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                @ev.json_string(e) +
                "}",
              )
          }
        }
        match issuer_registry_file {
          Some(fp) =>
            match q13_cli_load_issuer_registry_file(fp, reg) {
              Ok(c) => reg_count += c
              Err(e) =>
                return (
                  1,
                  "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                  @ev.json_string(e) +
                  "}",
                )
            }
          None => ()
        }
        if reg_count == 0 {
          None
        } else {
          let trust_cat = @ev.TrustCatalog::new(
            catalog_name="silverfire-coordinator-pipeline-check",
            catalog_sha256=@ev.sha256_utf8_hex(
              "silverfire-coordinator-pipeline-check",
            ),
          )
          Some(@ev.GateVerifier::new(issuers=reg, trust_catalog=trust_cat))
        }
      }
      // Build verified AttachmentStore from --attachments-dir / --artifact-store / --attachment (fail closed if absent!)
      let att_opt : @ev.AttachmentStore? = if attachment_dirs.is_empty() &&
        attachment_files.is_empty() {
        None
      } else {
        let att = @ev.AttachmentStore::new()
        for dir in attachment_dirs {
          match q13_cli_load_attachments_dir(dir, att) {
            Ok(_) => ()
            Err(e) =>
              return (
                1,
                "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                @ev.json_string(e) +
                "}",
              )
          }
        }
        for af in attachment_files {
          let base = match af.rev_find("/") {
            Some(pos) => af[pos + 1:].to_owned()
            None => af
          }
          match q13_cli_store_attachment_file(af, base, att) {
            Ok(_) => ()
            Err(e) =>
              return (
                1,
                "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                @ev.json_string(e) +
                "}",
              )
          }
        }
        Some(att)
      }
      // Build independent external chain envelope pins list (fail closed if absent!)
      let all_chain_envs : Array[String] = []
      match envelope_pins_arg {
        Some(spec) =>
          match q13_cli_parse_envelope_pins_arg(spec) {
            Ok(pins) =>
              for p in pins {
                all_chain_envs.push(p)
              }
            Err(e) =>
              return (
                1,
                "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
                @ev.json_string(e) +
                "}",
              )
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
      // Build ReadStore from --reads-dir / --repo-root for declared `reads` verification
      let read_roots : Array[String] = []
      match reads_dir {
        Some(d) => read_roots.push(d)
        None => ()
      }
      match repo_root {
        Some(d) => read_roots.push(d)
        None => ()
      }
      let read_store_opt : @ev.ReadStore? = if read_roots.is_empty() {
        None
      } else {
        let rs = @ev.ReadStore::new()
        q13_cli_populate_reads_from_receipt_bytes(
          @utf8.encode(raw_str),
          read_roots,
          rs,
        )
        for cb in chain_bytes {
          q13_cli_populate_reads_from_receipt_bytes(cb, read_roots, rs)
        }
        Some(rs)
      }
      match
        @coord.verify_pipeline_check_gate_receipt(
          raw_json=raw_str,
          live_tree~,
          dirty_count~,
          require_clean~,
          expected_stage=exp_stage,
          chain_receipt_bytes=chain_bytes,
          independent_stop_state=ind_stop,
          expected_toolchain_digest=resolved_lock_tc,
          gate_verifier=gv_opt,
          attachment_store=att_opt,
          read_store=read_store_opt,
          expected_receipt_envelope_sha256=expected_envelope,
          expected_chain_envelopes=chain_envs_opt,
        ) {
        Ok(res) =>
          return (
            0,
            "{\"ok\":true,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"passed\",\"receipt_sha256\":" +
            @ev.json_string(res.receipt_sha256) +
            ",\"kind\":" +
            @ev.json_string(res.kind) +
            ",\"tree\":" +
            @ev.json_string(res.tree) +
            ",\"stage\":" +
            @ev.json_string(res.stage) +
            ",\"advancing\":" +
            (if res.advancing { "true" } else { "false" }) +
            ",\"applied_stop_reason\":" +
            @ev.json_string(res.applied_stop_reason) +
            ",\"holding_triggers\":" +
            @ev.json_string_array(res.holding_triggers) +
            ",\"chain_digests\":" +
            @ev.json_string_array(res.chain_digests) +
            "}",
          )
        Err(e) =>
          return (
            1,
            "{\"ok\":false,\"execution_mode\":\"receipt-verification\",\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
            @ev.json_string(e) +
            "}",
          )
      }
    }
    None => ()
  }

  let fname = fixture_name.unwrap_or("all")
  let reports = match q13_run_named_fixture(fname, live_tree) {
    Ok(rs) => rs
    Err(e) => return cli_error(e)
  }
  q13_render_fixtures_json(sub, effective_root, live_tree, dirty_count, reports)
}
