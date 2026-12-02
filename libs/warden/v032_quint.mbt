///| V032-H-041: Bounded protocol controls receipt & changed-path coverage verifier
/// (`WD-QUINT-001`, HIGH). Validates `receipts/quint-controls-v032.json` against
/// pinned seeds, 2,000-trace x 20-step safe budgets, exact declared action
/// witness sets (including scaled ancestor-window + compaction witness), exact
/// declared defect-control sets (including all 8 multicore mutants `MTM1..MTM8`
/// with exact Quint invariant-violation matching and explicit per-control step
/// bounds), live git-diff-derived affected-path coverage, and fail-closed live
/// model SHA-256 parity (`R1-22`, `B-07`).

///| Exact required action witness set per bounded protocol model (`R1-22`, `B-07`).
fn required_quint_witnesses_for(model_id : String) -> Array[String] {
  if model_id == "CustodyWalAnchor" {
    [
      "WitCommitPair", "WitTruncateOk", "WitTruncateFailFenced",
      "WitAnchorWriteFailFenced", "WitRollbackRejected",
      "WitCleanReopenAfterCrash", "WitWindowCrossedAndCompacted",
    ]
  } else if model_id == "VaultSplitFfiProtocol" {
    [
      "WitHonestRelease", "WitBlockedForgeDigest", "WitBlockedForgeR",
      "WitBlockedReplayK", "WitBlockedWrongD", "WitAllFourAttacksBlocked",
    ]
  } else if model_id == "silverfire_multicore" {
    [
      "witnessParallelCanonicalCommit", "witnessTimeoutQuiescenceAndStaleDrop",
      "witnessWorkerCrashFailClosed", "witnessWarmPoolMultiBatch",
      "witnessLyingWorkerCaught", "witnessReapRetryRecovered",
    ]
  } else {
    []
  }
}

///| Exact required defect negative control set per model with `(module, max_steps_allowed, require_det_test)`.
/// Short controls enforce `<= 5` transitions; 3-slot `commitBatch` mutants `MTM5` and `MTM7`
/// enforce `<= 10` transitions (mathematical minimum depth = 8) plus deterministic `quint test`.
fn required_quint_controls_for(
  model_id : String,
) -> Array[(String, Int, Bool)] {
  if model_id == "CustodyWalAnchor" {
    [
      ("CustodyWalAnchorBuggyLag", 5, true),
      ("CustodyWalAnchorBuggyTruncate", 5, true),
    ]
  } else if model_id == "VaultSplitFfiProtocol" {
    [("VaultSplitFfiBuggyUnbound", 5, true)]
  } else if model_id == "silverfire_multicore" {
    [
      ("MTM1", 5, false),
      ("MTM2", 5, false),
      ("MTM3", 5, false),
      ("MTM4", 5, false),
      ("MTM5", 10, true),
      ("MTM6", 5, false),
      ("MTM7", 10, true),
      ("MTM8", 5, false),
    ]
  } else {
    []
  }
}

///|
pub fn check_quint_controls_receipt(
  receipt_exists : Bool,
  receipt_content : String,
  live_model_hashes : Map[String, String],
  affected_paths : Array[String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail = fn(title : String, ev : String) {
    findings.push({
      id: "WD-QUINT-001",
      category: "quint-controls",
      severity: Severity::High,
      title,
      evidence: ev,
      remediation: "Run ./spec/run_quint_controls.sh to regenerate receipts/quint-controls-v032.json with pinned seeds, 2000x20 safe runs, exact declared witnesses (including compaction), all declared defect controls (MTM1..MTM8), and live affected-path coverage.",
    })
  }

  if !receipt_exists || trim_ascii(receipt_content) == "" {
    fail(
      "Bounded protocol controls receipt missing",
      "receipts/quint-controls-v032.json missing or empty",
    )
    return findings
  }
  let root = match wjson_parse(receipt_content) {
    Ok(v) => v
    Err(e) => {
      fail(
        "Bounded protocol controls receipt invalid JSON",
        "receipts/quint-controls-v032.json: " + e,
      )
      return findings
    }
  }

  match wjson_get_str(root, "schema_version") {
    Some("selune.quint-controls.v1") => ()
    _ =>
      fail(
        "Bounded protocol controls receipt schema_version mismatch",
        "expected schema_version=\"selune.quint-controls.v1\"",
      )
  }
  match wjson_get_str(root, "evidence_ceiling") {
    Some("L1") => ()
    _ =>
      fail(
        "Bounded protocol controls receipt violates L1 ceiling label",
        "expected evidence_ceiling=\"L1\" with explicit sampling limits",
      )
  }
  match wjson_get_str(root, "quint_version") {
    Some(v) if trim_ascii(v) != "" => ()
    _ =>
      fail(
        "Bounded protocol controls receipt missing pinned quint_version",
        "receipts/quint-controls-v032.json: missing non-empty quint_version",
      )
  }
  match wjson_get_str(root, "git_head") {
    Some(h) if is_valid_git_tree_sha(h) => ()
    _ =>
      fail(
        "Bounded protocol controls receipt missing valid git_head",
        "receipts/quint-controls-v032.json: invalid or missing git_head",
      )
  }
  match wjson_get_str(root, "git_tree_sha") {
    Some(h) if is_valid_git_tree_sha(h) => ()
    _ =>
      fail(
        "Bounded protocol controls receipt missing valid git_tree_sha",
        "receipts/quint-controls-v032.json: invalid or missing git_tree_sha",
      )
  }
  match wjson_get_bool(root, "all_passed") {
    Some(true) => ()
    _ =>
      fail(
        "Bounded protocol controls receipt did not pass",
        "receipts/quint-controls-v032.json: all_passed != true",
      )
  }

  let required_models : Array[String] = [
    "CustodyWalAnchor", "VaultSplitFfiProtocol", "silverfire_multicore",
  ]
  let seen_models : Map[String, Bool] = Map([])
  match wjson_get(root, "models") {
    Some(JArr(models)) =>
      for m in models {
        let mid = match wjson_get_str(m, "model_id") {
          Some(s) if s != "" => s
          _ => {
            fail(
              "Quint control model missing model_id",
              "models[] entry missing model_id",
            )
            continue
          }
        }
        match seen_models.get(mid) {
          Some(true) => {
            fail(
              "Duplicate model_id in Quint controls receipt",
              "models[] contains duplicate model_id '" + mid + "'",
            )
            continue
          }
          _ => seen_models[mid] = true
        }
        let file = match wjson_get_str(m, "file") {
          Some(s) if s != "" => normalize_rel_path(s)
          _ => {
            fail("Quint control model missing file path", mid + ": missing file")
            ""
          }
        }
        let rec_sha = match wjson_get_str(m, "sha256") {
          Some(s) => s
          None => ""
        }
        if !is_exact_sha256_lower_hex(rec_sha) {
          fail(
            "Quint control model lacks 64-hex SHA-256 pin",
            mid + " (" + file + "): invalid sha256",
          )
        } else {
          // R1-22: Fail closed on missing or invalid live model hash lookups!
          match live_model_hashes.get(file) {
            Some(live_sha) =>
              if !is_exact_sha256_lower_hex(live_sha) || live_sha != rec_sha {
                fail(
                  "Quint control receipt stale against model on disk",
                  mid +
                  " (" +
                  file +
                  "): receipt=" +
                  slice_ascii(rec_sha, 0, 12) +
                  " != live=" +
                  slice_ascii(live_sha, 0, 12),
                )
              }
            None =>
              fail(
                "Live Quint model hash missing or model absent on disk",
                mid +
                " (" +
                file +
                "): live_model_hashes missing entry for model file",
              )
          }
        }
        match wjson_get_str(m, "seed") {
          Some(sd) if trim_ascii(sd) != "" => ()
          _ =>
            fail(
              "Quint control model lacks pinned seed",
              mid + ": missing non-empty seed",
            )
        }
        match wjson_get_int(m, "max_samples") {
          Some(ms) if ms >= 2000 => ()
          _ =>
            fail(
              "Quint control safe simulation below 2,000-trace floor",
              mid + ": max_samples must be >= 2000",
            )
        }
        match wjson_get_int(m, "max_steps") {
          Some(st) if st >= 20 => ()
          _ =>
            fail(
              "Quint control safe simulation below 20-step floor",
              mid + ": max_steps must be >= 20",
            )
        }
        match wjson_get_str(m, "safe_status") {
          Some("passed") => ()
          _ =>
            fail(
              "Quint safe model simulation failed or inconclusive",
              mid + ": safe_status != \"passed\"",
            )
        }

        // Exact declared witness set verification (`R1-22`, `B-07`)
        let req_wits = required_quint_witnesses_for(mid)
        let seen_wits : Map[String, Bool] = Map([])
        match wjson_get(m, "witnesses") {
          Some(JArr(wits)) if wits.length() > 0 =>
            for w in wits {
              let wname = match wjson_get_str(w, "name") {
                Some(s) if s != "" => s
                _ => {
                  fail(
                    "Quint action witness missing name",
                    mid + ": unnamed witness entry",
                  )
                  continue
                }
              }
              match seen_wits.get(wname) {
                Some(true) =>
                  fail(
                    "Duplicate Quint action witness in receipt",
                    mid + "::" + wname + ": duplicate entry",
                  )
                _ => seen_wits[wname] = true
              }
              match wjson_get_int(w, "observed_traces") {
                Some(obs) if obs >= 1 => ()
                _ =>
                  fail(
                    "Quint action witness not reached",
                    mid + "::" + wname + ": observed_traces < 1",
                  )
              }
            }
          _ =>
            fail(
              "Quint model lacks declared action witnesses",
              mid + ": witnesses array missing or empty",
            )
        }
        for rw in req_wits {
          match seen_wits.get(rw) {
            Some(true) => ()
            _ =>
              fail(
                "Required Quint action witness omitted from receipt",
                mid + ": missing required witness '" + rw + "'",
              )
          }
        }

        // Exact declared defect negative control set verification (`R1-22`)
        let req_ctrls = required_quint_controls_for(mid)
        let ctrl_limit_map : Map[String, (Int, Bool)] = Map([])
        for rc in req_ctrls {
          ctrl_limit_map[rc.0] = (rc.1, rc.2)
        }
        let seen_ctrls : Map[String, Bool] = Map([])
        match wjson_get(m, "controls") {
          Some(JArr(ctrls)) if ctrls.length() > 0 =>
            for c in ctrls {
              let cmod = match wjson_get_str(c, "module") {
                Some(s) if s != "" => s
                _ => {
                  fail(
                    "Quint defect control missing module name",
                    mid + ": unnamed control entry",
                  )
                  continue
                }
              }
              match seen_ctrls.get(cmod) {
                Some(true) =>
                  fail(
                    "Duplicate Quint defect control in receipt",
                    mid + "::" + cmod + ": duplicate entry",
                  )
                _ => seen_ctrls[cmod] = true
              }
              match wjson_get_str(c, "seed") {
                Some(sd) if trim_ascii(sd) != "" => ()
                _ =>
                  fail(
                    "Quint defect control lacks pinned seed",
                    mid + "::" + cmod + ": missing seed",
                  )
              }
              match wjson_get_bool(c, "refuted") {
                Some(true) => ()
                _ =>
                  fail(
                    "Quint defect negative control inconclusive or unrefuted",
                    mid + "::" + cmod + ": refuted != true",
                  )
              }
              match wjson_get_bool(c, "violation_matched") {
                Some(true) => ()
                _ =>
                  fail(
                    "Quint defect control lacks exact invariant-violation output verification",
                    mid + "::" + cmod + ": violation_matched != true",
                  )
              }
              let (max_allowed, req_det) = match ctrl_limit_map.get(cmod) {
                Some(lim) => lim
                None => (5, false)
              }
              if max_allowed > 5 {
                match wjson_get_str(c, "scope") {
                  Some(sc) if trim_ascii(sc) != "" => ()
                  _ =>
                    fail(
                      "Extended-depth Quint defect control lacks explicit proved scope label",
                      mid + "::" + cmod + ": missing non-empty scope",
                    )
                }
              }
              if req_det {
                match wjson_get_int(c, "deterministic_tests_passed") {
                  Some(dp) if dp >= 1 => ()
                  _ =>
                    fail(
                      "Quint defect control missing passing deterministic test witness",
                      mid +
                      "::" +
                      cmod +
                      ": deterministic_tests_passed must be >= 1",
                    )
                }
              }
              match wjson_get_int(c, "steps") {
                Some(st) if st >= 1 && st <= max_allowed => ()
                Some(st) =>
                  fail(
                    "Quint defect control exceeded transition bound",
                    mid +
                    "::" +
                    cmod +
                    ": steps=" +
                    st.to_string() +
                    " (limit <= " +
                    max_allowed.to_string() +
                    ")",
                  )
                None =>
                  fail(
                    "Quint defect control missing step count",
                    mid + "::" + cmod + ": missing steps",
                  )
              }
            }
          _ =>
            fail(
              "Quint model lacks declared defect negative controls",
              mid + ": controls array missing or empty",
            )
        }
        for rc in req_ctrls {
          match seen_ctrls.get(rc.0) {
            Some(true) => ()
            _ =>
              fail(
                "Required Quint defect negative control omitted from receipt",
                mid + ": missing required defect control '" + rc.0 + "'",
              )
          }
        }
      }
    _ =>
      fail(
        "Bounded protocol controls receipt missing models array",
        "receipts/quint-controls-v032.json: missing models[]",
      )
  }

  for req_m in required_models {
    match seen_models.get(req_m) {
      Some(true) => ()
      _ =>
        fail(
          "Required bounded protocol model omitted from Quint receipt",
          "missing required model '" + req_m + "'",
        )
    }
  }

  // Verify affected-path map covers every dynamically derived affected path (fail closed if empty!)
  if affected_paths.length() == 0 {
    fail(
      "Quint changed-path coverage check received empty affected_paths",
      "affected_paths[] must be non-empty (derived from git diff or live governed sources)",
    )
  }
  let path_rules : Array[(String, String)] = []
  match wjson_get(root, "changed_path_map") {
    Some(JArr(entries)) =>
      for ent in entries {
        let mid = match wjson_get_str(ent, "model_id") {
          Some(s) => s
          None => ""
        }
        match wjson_get_str_array(ent, "paths") {
          Some(ps) =>
            for p in ps {
              path_rules.push((normalize_rel_path(p), mid))
            }
          None => ()
        }
      }
    _ =>
      fail(
        "Bounded protocol controls receipt missing changed_path_map",
        "receipts/quint-controls-v032.json: missing changed_path_map[]",
      )
  }

  for ap in affected_paths {
    let norm_ap = normalize_rel_path(ap)
    let mut matched_model = ""
    for pr in path_rules {
      if norm_ap == pr.0 || norm_ap.has_prefix(pr.0) {
        matched_model = pr.1
        break
      }
    }
    if matched_model == "" {
      fail(
        "Affected stateful/custody/worker path lacks mapped Quint model",
        norm_ap + ": no matching entry in changed_path_map",
      )
    } else {
      match seen_models.get(matched_model) {
        Some(true) => ()
        _ =>
          fail(
            "Affected path maps to unexecuted Quint model",
            norm_ap + " -> " + matched_model + " (not present in models[])",
          )
      }
    }
  }

  findings
}
