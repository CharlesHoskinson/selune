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
/// Dispatch `pipeline-check` or `pipeline-run` CLI subcommand.
fn dispatch_pipeline_cli(
  sub : String,
  args : Array[String],
  tree_resolver : &@coord.RepoTreeResolver,
) -> (Int32, String) {
  let mut repo_root : String? = None
  let mut fixture_name : String? = None
  let mut receipt_json : String? = None
  let mut require_clean = false
  let seen : Map[String, Bool] = Map([])
  let mut i = 2
  while i < args.length() {
    let flag = args[i]
    if seen.contains(flag) {
      return cli_error("duplicate flag: " + flag)
    }
    seen[flag] = true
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
    } else {
      return cli_error("unknown flag for " + sub + ": " + flag)
    }
    i += 2
  }

  let effective_root = repo_root.unwrap_or(".")
  let mut live_tree : String? = None
  let mut dirty_count : Int32? = None
  if repo_root is Some(_) || receipt_json is None {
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

  // Receipt JSON verification mode for `pipeline-check --receipt-json JSON`
  match receipt_json {
    Some(raw_str) => {
      let decoded = match @ev.parse_receipt_v2_json(raw_str) {
        Ok(r) => r
        Err(e) =>
          return (
            1,
            "{\"ok\":false,\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
            @ev.json_string(
              "invalid ReceiptV2 JSON: " + @debug.to_string(e),
            ) +
            "}",
          )
      }
      if !@ev.is_valid_nonzero_tree_sha(decoded.tree()) {
        return (
          1,
          "{\"ok\":false,\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":\"zero or invalid placeholder tree OID rejected\"}",
        )
      }
      let stage_tag = @coord.receipt_ext_string(decoded, "x-pipeline.stage").unwrap_or(
        "",
      )
      let stop_reason = @coord.receipt_ext_string(
        decoded,
        "x-pipeline.applied-stop-reason",
      ).unwrap_or("")
      let holding = @coord.receipt_ext_string_array(
        decoded,
        "x-pipeline.holding-triggers",
      ).unwrap_or([])
      if !holding.is_empty() {
        let exp_triggers : Array[@coord.StopTrigger] = []
        for h in holding {
          match @coord.StopTrigger::from_tag(h) {
            Some(t) => exp_triggers.push(t)
            None => ()
          }
        }
        match
          @coord.verify_stage_stop_receipt_bytes(
            decoded.to_canonical_bytes(),
            exp_triggers,
          ) {
          Ok(_) => ()
          Err(e) =>
            return (
              1,
              "{\"ok\":false,\"command\":\"pipeline-check\",\"result\":\"failed\",\"error\":" +
              @ev.json_string(e) +
              "}",
            )
        }
      }
      return (
        0,
        "{\"ok\":true,\"command\":\"pipeline-check\",\"result\":\"passed\",\"receipt_sha256\":" +
        @ev.json_string(decoded.receipt_sha256()) +
        ",\"kind\":" +
        @ev.json_string(decoded.kind().as_str()) +
        ",\"tree\":" +
        @ev.json_string(decoded.tree()) +
        ",\"stage\":" +
        @ev.json_string(stage_tag) +
        ",\"applied_stop_reason\":" +
        @ev.json_string(stop_reason) +
        "}",
      )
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
