///| V032-H-043 & V032-H-044: Pre-cut benchmark provenance gate and canonical
/// receipt-to-consumer metric & digest lock verifier (`WD-BENCH-001`, HIGH).

///| Format a JSON decimal number string rounded to 2 decimal places (`xx.yy`).
fn format_json_decimal_2dp(num_str : String) -> String? {
  let raw = to_fixed_bytes(trim_ascii(num_str))
  let len = raw.length()
  if len == 0 {
    return None
  }
  let mut i = 0
  let mut neg = false
  if raw[0] == b'-' {
    neg = true
    i = 1
  }
  let mut int_part : Int64 = 0L
  let mut digits = 0
  while i < len && is_ascii_digit(raw[i]) {
    int_part = int_part * 10L + (raw[i].to_int() - 48).to_int64()
    digits = digits + 1
    i = i + 1
  }
  if digits == 0 {
    return None
  }
  let mut frac1 = 0
  let mut frac2 = 0
  let mut frac3 = 0
  if i < len && raw[i] == b'.' {
    i = i + 1
    if i < len && is_ascii_digit(raw[i]) {
      frac1 = raw[i].to_int() - 48
      i = i + 1
    }
    if i < len && is_ascii_digit(raw[i]) {
      frac2 = raw[i].to_int() - 48
      i = i + 1
    }
    if i < len && is_ascii_digit(raw[i]) {
      frac3 = raw[i].to_int() - 48
    }
  }
  let mut scaled = int_part * 100L + (frac1 * 10 + frac2).to_int64()
  if frac3 >= 5 {
    scaled = scaled + 1L
  }
  let whole = scaled / 100L
  let rem = (scaled % 100L).to_int()
  let d1 = rem / 10
  let d2 = rem % 10
  let sign = if neg { "-" } else { "" }
  Some(sign + whole.to_string() + "." + d1.to_string() + d2.to_string())
}

///| Check whether a string is a valid 40-char lowercase git commit SHA-1 (or 64-char SHA-256).
fn is_valid_git_tree_sha(s : String) -> Bool {
  let raw = to_fixed_bytes(s)
  let len = raw.length()
  if len != 40 && len != 64 {
    return false
  }
  for i = 0; i < len; i = i + 1 {
    let b = raw[i]
    let ok = (b >= b'0' && b <= b'9') || (b >= b'a' && b <= b'f')
    if !ok {
      return false
    }
  }
  true
}

///| V032-H-043: Validate mandatory provenance block on a candidate benchmark receipt
/// (`schema_version >= 3`). Rejects dirty execution tree, missing/invalid tree SHA,
/// missing executable input digests, missing loaded library SHA-256 digests,
/// missing compiler/linker flags, missing hardware/toolchain identity, missing
/// blinding posture, or claimed active backend dispatch without observation.
pub fn check_benchmark_receipt_provenance(
  path : String,
  content : String,
) -> Array[Finding] {
  let norm = normalize_rel_path(path)
  let findings : Array[Finding] = []
  let fail = fn(title : String, ev : String) {
    findings.push({
      id: "WD-BENCH-001",
      category: "benchmark-provenance",
      severity: Severity::High,
      title,
      evidence: norm + ": " + ev,
      remediation: "Re-run examples/oracles/ecdsa/bench/run_bench.mjs --rc-cut on a clean tree with full provenance probes enabled.",
    })
  }
  let root = match wjson_parse(content) {
    Ok(v) => v
    Err(e) => {
      fail("Benchmark receipt invalid JSON", e)
      return findings
    }
  }
  let prov = match wjson_get(root, "provenance") {
    Some(p) => p
    None => {
      fail(
        "Benchmark receipt missing mandatory provenance block",
        "missing top-level provenance object",
      )
      return findings
    }
  }
  match wjson_get_str(prov, "tree_sha") {
    Some(sha) if is_valid_git_tree_sha(sha) => ()
    _ => fail("Invalid or missing clean execution tree_sha", "provenance.tree_sha invalid")
  }
  match wjson_get_bool(prov, "git_dirty") {
    Some(false) => ()
    Some(true) =>
      fail(
        "Benchmark receipt recorded from dirty working tree",
        "provenance.git_dirty == true",
      )
    None =>
      fail(
        "Benchmark receipt missing git_dirty cleanliness probe",
        "provenance.git_dirty missing",
      )
  }

  // Executable inputs (must be object with 64-hex SHA-256s)
  match wjson_get(prov, "executable_inputs") {
    Some(JObj(entries)) if entries.length() > 0 =>
      for pair in entries {
        match pair.1 {
          JStr(h) if is_exact_sha256_lower_hex(h) => ()
          _ =>
            fail(
              "Benchmark executable input missing 64-hex SHA-256 digest",
              "provenance.executable_inputs." + pair.0 + " invalid sha256",
            )
        }
      }
    _ =>
      fail(
        "Benchmark receipt missing pinned executable_inputs digests",
        "provenance.executable_inputs missing or empty",
      )
  }

  // Loaded libraries (must be non-empty array with path + 64-hex sha256)
  match wjson_get(prov, "loaded_libraries") {
    Some(JArr(libs)) if libs.length() > 0 =>
      for lib in libs {
        let lname = match wjson_get_str(lib, "name") {
          Some(s) if s != "" => s
          _ => "<unnamed>"
        }
        match wjson_get_str(lib, "path") {
          Some(p) if p != "" => ()
          _ =>
            fail(
              "Loaded library entry missing path",
              "provenance.loaded_libraries[" + lname + "].path missing",
            )
        }
        match wjson_get_str(lib, "sha256") {
          Some(h) if is_exact_sha256_lower_hex(h) => ()
          _ =>
            fail(
              "Loaded library entry missing 64-hex SHA-256 digest",
              "provenance.loaded_libraries[" + lname + "].sha256 invalid",
            )
        }
      }
    _ =>
      fail(
        "Benchmark receipt missing loaded_libraries SHA-256 inventory",
        "provenance.loaded_libraries missing or empty",
      )
  }

  // Compiler & linker flags
  match wjson_get(prov, "compiler_flags") {
    Some(cf) => {
      match wjson_get_str(cf, "cc") {
        Some(s) if trim_ascii(s) != "" => ()
        _ => fail("Missing compiler identity", "provenance.compiler_flags.cc missing")
      }
      match wjson_get_str(cf, "cflags") {
        Some(s) if trim_ascii(s) != "" => ()
        _ => fail("Missing compiler flags", "provenance.compiler_flags.cflags missing")
      }
      match wjson_get_str(cf, "ldflags") {
        Some(s) if trim_ascii(s) != "" => ()
        _ => fail("Missing linker flags", "provenance.compiler_flags.ldflags missing")
      }
    }
    None =>
      fail(
        "Benchmark receipt missing compiler_flags provenance",
        "provenance.compiler_flags missing",
      )
  }

  // Hardware & toolchain identity
  match wjson_get(prov, "hardware") {
    Some(hw) => {
      match wjson_get_str(hw, "arch") {
        Some(s) if trim_ascii(s) != "" => ()
        _ => fail("Missing hardware arch", "provenance.hardware.arch missing")
      }
      match wjson_get_str(hw, "cpu_model") {
        Some(s) if trim_ascii(s) != "" => ()
        _ => fail("Missing hardware cpu_model", "provenance.hardware.cpu_model missing")
      }
    }
    None => fail("Missing hardware provenance", "provenance.hardware missing")
  }
  match wjson_get(prov, "toolchain") {
    Some(JObj(tcs)) if tcs.length() > 0 => ()
    _ => fail("Missing toolchain provenance", "provenance.toolchain missing or empty")
  }

  // Dispatch posture: reject any claimed active backend with observed == false
  // (allow predeclared optional probes with status == unavailable_predeclared_probe + claim_excluded == true)
  match wjson_get(prov, "dispatch") {
    Some(JObj(entries)) if entries.length() > 0 =>
      for pair in entries {
        let key = pair.0
        let val = pair.1
        if key == "optional_probes" {
          match val {
            JArr(probes) =>
              for pr in probes {
                let status = match wjson_get_str(pr, "status") {
                  Some(s) => s
                  None => ""
                }
                if status == "unavailable_predeclared_probe" {
                  match wjson_get_bool(pr, "claim_excluded") {
                    Some(true) => ()
                    _ =>
                      fail(
                        "Unavailable optional probe not excluded from dependent claims",
                        "provenance.dispatch.optional_probes entry missing claim_excluded=true",
                      )
                  }
                }
              }
            _ => ()
          }
          continue
        }
        match val {
          JObj(_) => {
            let obs = wjson_get_bool(val, "observed")
            let claimed_active = match wjson_get_str(val, "claimed_backend") {
              Some(s) if trim_ascii(s) != "" => true
              _ => false
            }
            let status = match wjson_get_str(val, "status") {
              Some(s) => s
              None => ""
            }
            if obs is Some(false) {
              if claimed_active {
                fail(
                  "Benchmark falsely asserts active backend without observation",
                  "provenance.dispatch." +
                  key +
                  " sets observed=false while asserting claimed_backend",
                )
              } else if status != "unavailable_predeclared_probe" ||
                wjson_get_bool(val, "claim_excluded") != Some(true) {
                fail(
                  "Unobserved mandatory backend dispatch probe",
                  "provenance.dispatch." +
                  key +
                  " has observed=false without predeclared claim_excluded=true",
                )
              }
            } else if obs is None {
              fail(
                "Backend dispatch entry missing observed flag",
                "provenance.dispatch." + key + " missing boolean observed",
              )
            }
          }
          _ => ()
        }
      }
    _ => fail("Missing dispatch provenance", "provenance.dispatch missing or empty")
  }

  // Blinding posture
  match wjson_get(prov, "blinding_posture") {
    Some(JObj(bps)) if bps.length() > 0 =>
      for pair in bps {
        match pair.1 {
          JStr(s) if trim_ascii(s) != "" => ()
          _ =>
            fail(
              "Engine blinding posture empty or non-string",
              "provenance.blinding_posture." + pair.0 + " invalid",
            )
        }
      }
    _ =>
      fail(
        "Missing blinding_posture provenance",
        "provenance.blinding_posture missing or empty",
      )
  }
  findings
}

///| V032-H-043: Verify benchmark runner sources retain mandatory provenance hooks.
pub fn check_bench_harness_provenance_hooks(
  run_bench_src : String,
  c_bench_src : String,
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let req_mjs : Array[String] = [
    "tree_sha", "git_dirty", "loaded_libraries", "compiler_flags", "blinding_posture",
    "--rc-cut",
  ]
  for tok in req_mjs {
    if !run_bench_src.contains(tok) {
      findings.push({
        id: "WD-BENCH-001",
        category: "benchmark-provenance",
        severity: Severity::High,
        title: "Benchmark orchestrator omits mandatory V032-H-043 provenance field",
        evidence: "examples/oracles/ecdsa/bench/run_bench.mjs missing '" +
        tok +
        "'",
        remediation: "Restore mandatory provenance emission in examples/oracles/ecdsa/bench/run_bench.mjs.",
      })
    }
  }
  let req_c : Array[String] = [
    "dl_iterate_phdr", "loaded_library_paths", "openssl_dispatch", "blinding_posture",
  ]
  for tok in req_c {
    if !c_bench_src.contains(tok) {
      findings.push({
        id: "WD-BENCH-001",
        category: "benchmark-provenance",
        severity: Severity::High,
        title: "C reference benchmark harness omits mandatory V032-H-043 provenance probe",
        evidence: "examples/oracles/ecdsa/bench/c_bench.c missing '" + tok + "'",
        remediation: "Restore mandatory runtime library, dispatch, and blinding provenance probes in examples/oracles/ecdsa/bench/c_bench.c.",
      })
    }
  }
  findings
}

///| Extract `engines.<eng>.ops.<op>.median_us` formatted to 2 decimal places from a receipt JSON.
fn extract_receipt_op_median_2dp(
  receipt_json : WJson,
  engine : String,
  op : String,
) -> String? {
  let engs = match wjson_get(receipt_json, "engines") {
    Some(v) => v
    None => return None
  }
  let eng_obj = match wjson_get(engs, engine) {
    Some(v) => v
    None => return None
  }
  let ops_obj = match wjson_get(eng_obj, "ops") {
    Some(v) => v
    None => return None
  }
  let op_obj = match wjson_get(ops_obj, op) {
    Some(v) => v
    None => return None
  }
  match wjson_get(op_obj, "median_us") {
    Some(JNum(ns)) => format_json_decimal_2dp(ns)
    _ => None
  }
}

///| V032-H-044 (`WD-BENCH-001`, HIGH): Compare canonical receipt lock against
/// live receipt files on disk AND declared Markdown, site, and `silverfire_cat`
/// consumers (`errors_evidence.mbt`, `presets.mbt`, `README.md`, `site/`, `docs/`).
/// Fails closed on stale medians, stale digests, missing consumers, superseded
/// digests, denominator mismatch, or missing lower-median visibility.
pub fn check_benchmark_metric_lock(
  lock_exists : Bool,
  lock_content : String,
  live_receipt_hashes : Map[String, String],
  live_receipt_contents : Map[String, String],
  consumers : Map[String, String],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail = fn(title : String, ev : String) {
    findings.push({
      id: "WD-BENCH-001",
      category: "benchmark-provenance",
      severity: Severity::High,
      title,
      evidence: ev,
      remediation: "Synchronize canonical receipts, docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json, libs/silverfire_cat/{errors_evidence,presets}.mbt, README.md, site/, and docs/silverfire-manual/.",
    })
  }
  if !lock_exists || trim_ascii(lock_content) == "" {
    fail(
      "Canonical benchmark metric lock missing",
      "docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json missing or empty",
    )
    return findings
  }
  let root = match wjson_parse(lock_content) {
    Ok(v) => v
    Err(e) => {
      fail("Canonical benchmark metric lock invalid JSON", e)
      return findings
    }
  }
  match wjson_get_str(root, "schema_version") {
    Some("selune.rc-metrics-lock.v1") => ()
    _ =>
      fail(
        "Canonical benchmark metric lock schema mismatch",
        "expected schema_version=\"selune.rc-metrics-lock.v1\"",
      )
  }

  // 1. Verify every canonical receipt SHA-256 matches live disk
  let locked_sha_by_path : Map[String, String] = Map([])
  match wjson_get(root, "receipts") {
    Some(JArr(rcpts)) if rcpts.length() > 0 =>
      for r in rcpts {
        let rpath = match wjson_get_str(r, "path") {
          Some(s) if s != "" => normalize_rel_path(s)
          _ => {
            fail("Metric lock receipt entry missing path", "receipts[] entry missing path")
            continue
          }
        }
        let expected = match wjson_get_str(r, "sha256") {
          Some(h) => h
          None => ""
        }
        if !is_exact_sha256_lower_hex(expected) {
          fail(
            "Metric lock receipt has invalid 64-hex SHA-256",
            rpath + ": invalid sha256",
          )
          continue
        }
        locked_sha_by_path[rpath] = expected
        match live_receipt_hashes.get(rpath) {
          None =>
            fail(
              "Canonical locked receipt missing on disk",
              rpath + ": file not found",
            )
          Some(live) =>
            if live != expected {
              fail(
                "Canonical receipt SHA-256 drifted from metric lock",
                rpath +
                ": live=" +
                slice_ascii(live, 0, 12) +
                " != locked=" +
                slice_ascii(expected, 0, 12),
              )
            }
        }
      }
    _ => fail("Metric lock missing receipts array", "receipts[] missing or empty")
  }

  // 2. Verify paired medians in lock match live measured values inside receipts
  let parsed_receipts : Map[String, WJson] = Map([])
  live_receipt_contents.each(fn(rp, txt) {
    let norm_rp = normalize_rel_path(rp)
    match wjson_parse(txt) {
      Ok(j) => {
        parsed_receipts[norm_rp] = j
        // If this receipt is schema_version >= 3, enforce full V032-H-043 provenance!
        match wjson_get_int(j, "schema_version") {
          Some(sv) if sv >= 3 =>
            for pf in check_benchmark_receipt_provenance(norm_rp, txt) {
              findings.push(pf)
            }
          _ => ()
        }
      }
      Err(_) => ()
    }
  })

  match wjson_get(root, "paired_metrics") {
    Some(JArr(metrics)) if metrics.length() > 0 =>
      for m in metrics {
        let mid = match wjson_get_str(m, "metric_id") {
          Some(s) => s
          None => "<unnamed>"
        }
        let rpath = match wjson_get_str(m, "receipt_path") {
          Some(s) => normalize_rel_path(s)
          None => ""
        }
        let op = match wjson_get_str(m, "op") {
          Some(s) => s
          None => ""
        }
        let sf_eng = match wjson_get_str(m, "sf_engine") {
          Some(s) => s
          None => ""
        }
        let ref_eng = match wjson_get_str(m, "ref_engine") {
          Some(s) => s
          None => ""
        }
        let denom = match wjson_get_str(m, "denominator") {
          Some(s) => s
          None => ""
        }
        let locked_sf = match wjson_get_str(m, "sf_median_us") {
          Some(s) => s
          None => ""
        }
        let locked_ref = match wjson_get_str(m, "ref_median_us") {
          Some(s) => s
          None => ""
        }
        let lower_side = match wjson_get_str(m, "lower_side") {
          Some(s) => s
          None => ""
        }
        if trim_ascii(denom) == "" ||
          (lower_side != "silverfire" && lower_side != "reference") {
          fail(
            "Paired metric lock missing denominator or lower_side",
            mid + ": invalid denominator or lower_side",
          )
          continue
        }
        match parsed_receipts.get(rpath) {
          None =>
            fail(
              "Metric lock source receipt missing or unreadable",
              mid + ": missing parsed receipt " + rpath,
            )
          Some(rj) => {
            match extract_receipt_op_median_2dp(rj, sf_eng, op) {
              Some(actual_sf) =>
                if actual_sf != locked_sf {
                  fail(
                    "Locked Silverfire median drifted from measured receipt",
                    mid +
                    " (" +
                    rpath +
                    "): measured=" +
                    actual_sf +
                    " != locked=" +
                    locked_sf,
                  )
                }
              None =>
                fail(
                  "Measured Silverfire median missing in receipt",
                  mid + ": missing " + sf_eng + ".ops." + op + ".median_us",
                )
            }
            match extract_receipt_op_median_2dp(rj, ref_eng, op) {
              Some(actual_ref) =>
                if actual_ref != locked_ref {
                  fail(
                    "Locked reference median drifted from measured receipt",
                    mid +
                    " (" +
                    rpath +
                    "): measured=" +
                    actual_ref +
                    " != locked=" +
                    locked_ref,
                  )
                }
              None =>
                fail(
                  "Measured reference median missing in receipt",
                  mid + ": missing " + ref_eng + ".ops." + op + ".median_us",
                )
            }
          }
        }
      }
    _ =>
      fail(
        "Metric lock missing paired_metrics array",
        "paired_metrics[] missing or empty",
      )
  }

  let superseded : Array[String] = match
    wjson_get_str_array(root, "superseded_digests") {
    Some(xs) => xs
    None => []
  }

  // 3. Verify every declared consumer (Markdown, site HTML, silverfire_cat)
  match wjson_get(root, "consumers") {
    Some(JArr(cons)) if cons.length() > 0 =>
      for c in cons {
        let cpath = match wjson_get_str(c, "path") {
          Some(s) if s != "" => normalize_rel_path(s)
          _ => {
            fail("Metric lock consumer missing path", "consumers[] entry missing path")
            continue
          }
        }
        let body = match consumers.get(cpath) {
          Some(txt) if trim_ascii(txt) != "" => txt
          _ => {
            fail(
              "Declared benchmark/receipt consumer missing on disk",
              cpath + ": file missing or empty",
            )
            continue
          }
        }
        // Check superseded digests do not remain in any consumer
        for bad_d in superseded {
          if body.contains(bad_d) {
            fail(
              "Superseded stale receipt digest remains in consumer",
              cpath + " contains superseded digest " + slice_ascii(bad_d, 0, 12),
            )
          }
        }
        match wjson_get_str_array(c, "required_full_digests") {
          Some(rpaths) =>
            for rp in rpaths {
              let norm_rp = normalize_rel_path(rp)
              match locked_sha_by_path.get(norm_rp) {
                None =>
                  fail(
                    "Consumer references unlocked receipt path",
                    cpath + " -> " + norm_rp,
                  )
                Some(sha) =>
                  if !body.contains(sha) {
                    fail(
                      "Consumer receipt SHA-256 stale or missing against canonical lock",
                      cpath +
                      " missing locked sha256 " +
                      slice_ascii(sha, 0, 12) +
                      " for " +
                      norm_rp,
                    )
                  }
              }
            }
          None => ()
        }
        match wjson_get_str_array(c, "required_substrings") {
          Some(subs) =>
            for sub in subs {
              if !body.contains(sub) {
                fail(
                  "Consumer published metric, denominator, or lower-median emphasis drifted from lock",
                  cpath + " missing locked slot '" + sub + "'",
                )
              }
            }
          None => ()
        }
      }
    _ => fail("Metric lock missing consumers array", "consumers[] missing or empty")
  }
  findings
}
