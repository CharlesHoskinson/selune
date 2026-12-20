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
/// `agentic --repo DIR pipeline-check [--target FIXTURE] [--file RECEIPT.json | --receipt-json JSON] [--receipt CHAIN.json ... | --chain-json JSON] [--expected-stage STAGE] [--stop-state-json JSON | --stop-state-file PATH] [--require-clean|--strict-proof-gate]`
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
          match @coord.parse_receipt_chain_json_array(cj) {
            Ok(arr) =>
              for b in arr {
                chain_bytes.push(b)
              }
            Err(e) => return Err(e)
          }
        None => ()
      }
      for cf in chain_files {
        let craw = @fs.read_file_to_string(cf) catch {
          e =>
            return Err(
              "failed to read chain receipt file '" + cf + "': " + @debug.to_string(e),
            )
        }
        match @ev.parse_receipt_v2_json(craw) {
          Ok(r) => chain_bytes.push(r.to_canonical_bytes())
          Err(e) =>
            return Err(
              "Q13 pipeline-check invalid chain receipt '" +
              cf +
              "': " +
              @debug.to_string(e),
            )
        }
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
      let res = match
        @coord.verify_pipeline_check_gate_receipt(
          raw_json=raw,
          live_tree=Some(tree),
          dirty_count=Some(dirty),
          require_clean~,
          expected_stage=exp_stage,
          chain_receipt_bytes=chain_bytes,
          independent_stop_state=ind_stop,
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
