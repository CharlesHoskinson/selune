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
/// `agentic --repo DIR pipeline-check [--target FIXTURE] [--file RECEIPT.json]`
pub fn cmd_cli_pipeline_check(
  repo : String,
  target_opt : String?,
  receipt_file_opt : String?,
  require_clean : Bool,
) -> Result[Json, String] {
  match receipt_file_opt {
    Some(fp) => {
      let raw = @fs.read_file_to_string(fp) catch {
        e =>
          return Err(
            "failed to read receipt file '" + fp + "': " + @debug.to_string(e),
          )
      }
      let decoded = match @ev.parse_receipt_v2_json(raw) {
        Ok(r) => r
        Err(e) =>
          return Err(
            "Q13 pipeline-check invalid ReceiptV2 JSON: " + @debug.to_string(e),
          )
      }
      let tree_ok = @ev.is_valid_nonzero_tree_sha(decoded.tree())
      if !@cproofs.q13_cli_pipeline_gate_admissible(tree_ok, false, 0, 1, 0) {
        return Err(
          "Q13 pipeline-check rejected zero or invalid placeholder tree OID: " +
          decoded.tree(),
        )
      }
      let holding = @coord.receipt_ext_string_array(
        decoded,
        "x-pipeline.holding-triggers",
      ).unwrap_or([])
      if !holding.is_empty() {
        let exp : Array[@coord.StopTrigger] = []
        for h in holding {
          match @coord.StopTrigger::from_tag(h) {
            Some(t) => exp.push(t)
            None => ()
          }
        }
        match
          @coord.verify_stage_stop_receipt_bytes(
            decoded.to_canonical_bytes(),
            exp,
          ) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      return Ok(
        jobj([
          ("ok", jbool(true)),
          ("result", jstr("passed")),
          ("receipt_sha256", jstr(decoded.receipt_sha256())),
          ("kind", jstr(decoded.kind().as_str())),
          ("tree", jstr(decoded.tree())),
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
      ("result", jstr("passed")),
      ("resolved_tree", jstr(tree)),
      ("dirty_count", Json::number(dirty.to_double())),
      ("fixture_count", Json::number(reports.length().to_double())),
      ("fixtures", Json::array(fixture_ids)),
    ]),
  )
}
