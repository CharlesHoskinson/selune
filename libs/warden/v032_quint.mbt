///| V032-H-041: Bounded protocol controls receipt & changed-path coverage verifier
/// (`WD-QUINT-001`, HIGH). Validates `receipts/quint-controls-v032.json` against
/// pinned seeds, 2,000-trace x 20-step safe budgets, explicit witness reachability,
/// <=5-transition defect control refutations, affected-path coverage, and live
/// model SHA-256 parity.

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
      remediation: "Run ./spec/run_quint_controls.sh to regenerate receipts/quint-controls-v032.json with pinned seeds, 2000x20 safe runs, reached witnesses, and <=5-step defect controls.",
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
            fail("Quint control model missing model_id", "models[] entry missing model_id")
            continue
          }
        }
        seen_models[mid] = true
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
          match live_model_hashes.get(file) {
            Some(live_sha) =>
              if live_sha != rec_sha {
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
            None => ()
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
        match wjson_get(m, "witnesses") {
          Some(JArr(wits)) if wits.length() > 0 =>
            for w in wits {
              let wname = match wjson_get_str(w, "name") {
                Some(s) => s
                None => "<unnamed>"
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
        match wjson_get(m, "controls") {
          Some(JArr(ctrls)) if ctrls.length() > 0 =>
            for c in ctrls {
              let cmod = match wjson_get_str(c, "module") {
                Some(s) => s
                None => "<unnamed>"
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
              match wjson_get_int(c, "steps") {
                Some(st) if st >= 1 && st <= 5 => ()
                Some(st) =>
                  fail(
                    "Quint defect control exceeded 5-transition bound",
                    mid +
                    "::" +
                    cmod +
                    ": steps=" +
                    st.to_string() +
                    " (limit <= 5)",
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
              "Quint model lacks <=5-step defect negative controls",
              mid + ": controls array missing or empty",
            )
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

  // Verify affected-path map covers every declared affected path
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
