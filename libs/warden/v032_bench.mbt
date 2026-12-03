///| V032-H-043 & V032-H-044: Pre-cut benchmark provenance gate and canonical
/// receipt-to-consumer metric & digest lock verifier (`WD-BENCH-001`, HIGH).
/// Strictly separates historical `v0.3.1` baseline metric locks from `v0.3.2`
/// candidate release evidence (`R1-24`), requiring `schema_version >= 3` and
/// complete mandatory provenance on EVERY candidate benchmark receipt.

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

///| Check whether a string is a valid 40-char lowercase git commit/tree SHA-1 (or 64-char SHA-256).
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

///| Extract declared commit SHA (`code_freeze_commit` or `git_head`) from a JSON object.
/// Returns `(sha, invalid_or_conflict)`.
fn extract_commit_sha_from_json(obj : WJson) -> (String, Bool) {
  let mut invalid = false
  let cfc = match wjson_get_str(obj, "code_freeze_commit") {
    Some(s) =>
      if is_valid_git_tree_sha(s) {
        s
      } else {
        invalid = true
        ""
      }
    None => ""
  }
  let gh = match wjson_get_str(obj, "git_head") {
    Some(s) =>
      if is_valid_git_tree_sha(s) {
        s
      } else {
        invalid = true
        ""
      }
    None => ""
  }
  if cfc != "" && gh != "" && cfc != gh {
    return ("", true)
  }
  let chosen = if cfc != "" { cfc } else { gh }
  (chosen, invalid)
}

///| Extract declared `code_freeze_commit` / `git_head` from a benchmark receipt JSON
/// (checking both `provenance.*` and top-level fields, rejecting any disagreement).
fn extract_bench_receipt_commit(root : WJson, prov : WJson) -> (String, Bool) {
  let (p_sha, p_bad) = extract_commit_sha_from_json(prov)
  let (r_sha, r_bad) = extract_commit_sha_from_json(root)
  if p_bad || r_bad {
    return ("", true)
  }
  if p_sha != "" && r_sha != "" && p_sha != r_sha {
    return ("", true)
  }
  (if p_sha != "" { p_sha } else { r_sha }, false)
}

///| Extract all unique candidate commit SHAs declared in `rc-metrics-lock-v032.json`
/// (`candidate_release_lock.candidate_receipts[]`) and live schema >= 3 benchmark receipts
/// so the native warden CLI can probe `git rev-parse <c>^{tree}`, `git merge-base --is-ancestor`,
/// and `git diff --no-renames --name-only <c>..HEAD` (`R1-24`).
pub fn extract_benchmark_lock_candidate_commits(
  lock_content : String,
  live_receipt_contents : Map[String, String],
) -> Array[String] {
  let out : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  let add = fn(sha : String) {
    if is_valid_git_tree_sha(sha) {
      match seen.get(sha) {
        Some(true) => ()
        _ => {
          seen[sha] = true
          out.push(sha)
        }
      }
    }
  }
  match wjson_parse(lock_content) {
    Ok(root) =>
      match wjson_get(root, "candidate_release_lock") {
        Some(crl) =>
          match wjson_get(crl, "candidate_receipts") {
            Some(JArr(rcpts)) =>
              for cr in rcpts {
                let (csha, _) = extract_commit_sha_from_json(cr)
                add(csha)
              }
            _ => ()
          }
        None => ()
      }
    Err(_) => ()
  }
  live_receipt_contents.each(fn(_rp, txt) {
    match wjson_parse(txt) {
      Ok(j) =>
        match wjson_get(j, "provenance") {
          Some(prov) => {
            let (csha, _) = extract_bench_receipt_commit(j, prov)
            add(csha)
          }
          None => {
            let (csha, _) = extract_commit_sha_from_json(j)
            add(csha)
          }
        }
      Err(_) => ()
    }
  })
  out
}

///| Merkle-safe commit/tree verification for candidate benchmark receipts (`R1-24`).
/// Accepts EITHER exact live `HEAD^{tree}` match OR a verified ancestor commit such that:
/// (a) `rec_commit` is an ancestor of `HEAD` (`git merge-base --is-ancestor`),
/// (b) `rec_tree == git rev-parse <rec_commit>^{tree}`, AND
/// (c) `git diff --name-only <rec_commit>..HEAD` touches ZERO non-evidence files
///     (strict allowlist `is_release_evidence_only_path`).
fn verify_bench_merkle_tree_binding(
  rec_commit : String,
  rec_tree : String,
  expected_head_sha : String,
  expected_tree_sha : String,
  ancestor_bindings : Map[String, ReceiptCommitBinding],
  fail : (String, String) -> Unit,
  subject : String,
) -> Unit {
  if expected_tree_sha == "" {
    return
  }
  if !is_valid_git_tree_sha(expected_tree_sha) {
    fail(
      "Unable to verify candidate tree_sha against invalid live HEAD^{tree}",
      subject + ": expected_tree_sha=\"" + expected_tree_sha + "\" is invalid",
    )
    return
  }
  let exact_tree = rec_tree == expected_tree_sha
  let exact_head_ok = rec_commit == "" ||
    expected_head_sha == "" ||
    rec_commit == expected_head_sha
  if exact_tree && exact_head_ok {
    return
  }
  if rec_commit == "" {
    fail(
      "Candidate benchmark receipt tree_sha does not match live HEAD^{tree}",
      subject +
      ": tree_sha=" +
      slice_ascii(rec_tree, 0, 12) +
      " != live HEAD^{tree}=" +
      slice_ascii(expected_tree_sha, 0, 12),
    )
    return
  }
  if expected_head_sha != "" && rec_commit == expected_head_sha && !exact_tree {
    fail(
      "Candidate benchmark receipt git_head/git_tree_sha pair does not match repo git object",
      subject +
      ": commit=" +
      slice_ascii(rec_commit, 0, 12) +
      " declared tree=" +
      slice_ascii(rec_tree, 0, 12) +
      " != live HEAD^{tree}=" +
      slice_ascii(expected_tree_sha, 0, 12),
    )
    return
  }
  match ancestor_bindings.get(rec_commit) {
    None =>
      fail(
        "Candidate benchmark receipt ancestor commit could not be verified against live git repo",
        subject +
        ": missing git ancestor/tree proof for commit=" +
        slice_ascii(rec_commit, 0, 12),
      )
    Some(binding) => {
      if !is_valid_git_tree_sha(binding.resolved_tree_sha) ||
        binding.resolved_tree_sha != rec_tree {
        fail(
          "Candidate benchmark receipt git_head/git_tree_sha pair does not match repo git object",
          subject +
          ": commit=" +
          slice_ascii(rec_commit, 0, 12) +
          " declared tree=" +
          slice_ascii(rec_tree, 0, 12) +
          " != repo tree=" +
          binding.resolved_tree_sha,
        )
      } else if !binding.is_ancestor_of_head {
        fail(
          "Candidate benchmark receipt git_head is not an ancestor of audited HEAD",
          subject +
          ": commit=" +
          slice_ascii(rec_commit, 0, 12) +
          " is not an ancestor of HEAD=" +
          slice_ascii(expected_head_sha, 0, 12),
        )
      } else if !binding.diff_probe_ok {
        fail(
          "Unable to verify changed paths between candidate benchmark receipt commit and HEAD",
          subject +
          ": git diff probe failed or truncated for " +
          slice_ascii(rec_commit, 0, 12) +
          "..HEAD",
        )
      } else {
        let non_evidence = filter_non_evidence_paths(
          binding.changed_paths_to_head,
        )
        if non_evidence.length() > 0 {
          fail(
            "Candidate benchmark receipt stale: non-evidence paths changed since receipt.git_head",
            subject +
            ": commit=" +
            slice_ascii(rec_commit, 0, 12) +
            " -> HEAD changed " +
            non_evidence.length().to_string() +
            " non-evidence path(s) (first: " +
            non_evidence[0] +
            ")",
          )
        }
      }
    }
  }
}

///| V032-H-043 (`R1-24`): Validate mandatory `schema_version >= 3` and full
/// provenance block on a candidate benchmark receipt with Merkle-safe ancestor
/// commit/tree verification (`(a) is-ancestor`, `(b) rev-parse <commit>^{tree}`,
/// `(c) evidence-only diff allowlist`).
pub fn check_benchmark_receipt_provenance_merkle(
  path : String,
  content : String,
  expected_head_sha : String,
  expected_tree_sha : String,
  ancestor_bindings : Map[String, ReceiptCommitBinding],
  lock_commit_hint : String,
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
      remediation: "Re-run examples/oracles/ecdsa/bench/run_bench.mjs --rc-cut on a clean frozen code commit (with schema_version >= 3 and full provenance probes) and commit ONLY allowlisted release-evidence files afterwards.",
    })
  }
  if trim_ascii(content) == "" {
    fail("Candidate benchmark receipt empty", "empty file content")
    return findings
  }
  let root = match wjson_parse(content) {
    Ok(v) => v
    Err(e) => {
      fail("Benchmark receipt invalid JSON", e)
      return findings
    }
  }
  // R1-24: Strictly require schema_version >= 3 on every candidate benchmark receipt
  match wjson_get_int(root, "schema_version") {
    Some(sv) if sv >= 3 => ()
    Some(sv) =>
      fail(
        "Candidate benchmark receipt below mandatory schema_version >= 3 floor",
        "schema_version=" + sv.to_string() + " (required >= 3)",
      )
    None =>
      fail(
        "Candidate benchmark receipt missing integer schema_version >= 3",
        "missing or non-integer top-level schema_version",
      )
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
  let (parsed_commit, commit_conflict) = extract_bench_receipt_commit(root, prov)
  if commit_conflict {
    fail(
      "Benchmark receipt has invalid or conflicting code_freeze_commit/git_head",
      "provenance/root code_freeze_commit and git_head must be valid and identical",
    )
  }
  let rec_commit = if parsed_commit != "" {
    if lock_commit_hint != "" && parsed_commit != lock_commit_hint {
      fail(
        "Candidate benchmark receipt commit disagrees with candidate_release_lock entry",
        "receipt commit=" +
        slice_ascii(parsed_commit, 0, 12) +
        " != lock commit=" +
        slice_ascii(lock_commit_hint, 0, 12),
      )
    }
    parsed_commit
  } else if is_valid_git_tree_sha(lock_commit_hint) {
    lock_commit_hint
  } else {
    ""
  }
  let prov_tree_opt = wjson_get_str(prov, "tree_sha")
  let explicit_gtree_prov = wjson_get_str(prov, "git_tree_sha")
  let explicit_gtree_root = wjson_get_str(root, "git_tree_sha")
  let explicit_gtree = match (explicit_gtree_prov, explicit_gtree_root) {
    (Some(a), Some(b)) =>
      if !is_valid_git_tree_sha(a) || !is_valid_git_tree_sha(b) || a != b {
        fail(
          "Benchmark receipt has invalid or conflicting git_tree_sha",
          "provenance.git_tree_sha and root git_tree_sha must be valid and identical",
        )
        ""
      } else {
        a
      }
    (Some(a), None) =>
      if is_valid_git_tree_sha(a) {
        a
      } else {
        fail(
          "Invalid or missing clean execution git_tree_sha",
          "provenance.git_tree_sha invalid",
        )
        ""
      }
    (None, Some(b)) =>
      if is_valid_git_tree_sha(b) {
        b
      } else {
        fail(
          "Invalid or missing clean execution git_tree_sha",
          "git_tree_sha invalid",
        )
        ""
      }
    (None, None) => ""
  }
  match prov_tree_opt {
    Some(sha) if is_valid_git_tree_sha(sha) => {
      let effective_tree = if explicit_gtree != "" {
        if sha != explicit_gtree && (rec_commit == "" || sha != rec_commit) {
          fail(
            "Benchmark receipt provenance.tree_sha disagrees with git_tree_sha",
            "provenance.tree_sha=" +
            slice_ascii(sha, 0, 12) +
            " != git_tree_sha=" +
            slice_ascii(explicit_gtree, 0, 12),
          )
        }
        explicit_gtree
      } else {
        sha
      }
      verify_bench_merkle_tree_binding(
        rec_commit,
        effective_tree,
        expected_head_sha,
        expected_tree_sha,
        ancestor_bindings,
        fail,
        "provenance.tree_sha",
      )
    }
    _ =>
      fail(
        "Invalid or missing clean execution tree_sha",
        "provenance.tree_sha invalid",
      )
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

  // Loaded libraries (must be non-empty array with name, path, and 64-hex sha256)
  match wjson_get(prov, "loaded_libraries") {
    Some(JArr(libs)) if libs.length() > 0 =>
      for lib in libs {
        let lname = match wjson_get_str(lib, "name") {
          Some(s) if trim_ascii(s) != "" => s
          _ => {
            fail(
              "Loaded library entry missing name",
              "provenance.loaded_libraries[] entry missing name",
            )
            "<unnamed>"
          }
        }
        match wjson_get_str(lib, "path") {
          Some(p) if trim_ascii(p) != "" => ()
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
        _ =>
          fail(
            "Missing compiler identity",
            "provenance.compiler_flags.cc missing",
          )
      }
      match wjson_get_str(cf, "cflags") {
        Some(s) if trim_ascii(s) != "" => ()
        _ =>
          fail(
            "Missing compiler flags",
            "provenance.compiler_flags.cflags missing",
          )
      }
      match wjson_get_str(cf, "ldflags") {
        Some(s) if trim_ascii(s) != "" => ()
        _ =>
          fail(
            "Missing linker flags",
            "provenance.compiler_flags.ldflags missing",
          )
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
        _ =>
          fail(
            "Missing hardware cpu_model",
            "provenance.hardware.cpu_model missing",
          )
      }
    }
    None => fail("Missing hardware provenance", "provenance.hardware missing")
  }
  match wjson_get(prov, "toolchain") {
    Some(JObj(tcs)) if tcs.length() > 0 =>
      for pair in tcs {
        match pair.1 {
          JStr(s) if trim_ascii(s) != "" => ()
          _ =>
            fail(
              "Toolchain provenance field empty or non-string",
              "provenance.toolchain." + pair.0 + " invalid",
            )
        }
      }
    _ =>
      fail(
        "Missing toolchain provenance",
        "provenance.toolchain missing or empty",
      )
  }

  // Dispatch posture: reject any claimed active backend with observed == false
  // (allow predeclared optional probes with status == unavailable_predeclared_probe + claim_excluded == true)
  match wjson_get(prov, "dispatch") {
    Some(JObj(entries)) if entries.length() > 0 => {
      let mut observed_backend_count = 0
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
            if obs is Some(true) {
              observed_backend_count = observed_backend_count + 1
            } else if obs is Some(false) {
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
      if observed_backend_count == 0 {
        fail(
          "Dispatch provenance lacks any observed backend",
          "provenance.dispatch must contain at least one observed=true backend entry",
        )
      }
    }
    _ =>
      fail("Missing dispatch provenance", "provenance.dispatch missing or empty")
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

///| Backwards-compatible wrapper for V032-H-043 benchmark receipt provenance check
/// bound directly to live `HEAD^{tree}`.
pub fn check_benchmark_receipt_provenance_bound(
  path : String,
  content : String,
  expected_tree_sha : String,
) -> Array[Finding] {
  check_benchmark_receipt_provenance_merkle(
    path,
    content,
    "",
    expected_tree_sha,
    Map([]),
    "",
  )
}

///| Backwards-compatible wrapper for V032-H-043 benchmark receipt provenance check.
pub fn check_benchmark_receipt_provenance(
  path : String,
  content : String,
) -> Array[Finding] {
  check_benchmark_receipt_provenance_bound(path, content, "")
}

///| V032-H-043 & V032-H-044 (`WD-BENCH-001`, HIGH, `R1-24`):
/// Enforces separated `historical_baseline_lock` (v0.3.1 published baseline
/// consumer parity ONLY, `admits_candidate_release == false`) and
/// `candidate_release_lock` (v0.3.2 candidate release receipts requiring
/// `schema_version >= 3`, full V032-H-043 provenance, and Merkle-safe
/// commit/tree binding against live `HEAD` via `(a) is-ancestor`,
/// `(b) rev-parse <commit>^{tree}`, and `(c) strict evidence-only diff allowlist`).
/// Under `release_cut_strict == true` (`--strict` or `--release-cut`), empty or
/// pending `candidate_receipts[]` FAIL HIGH closed.
pub fn check_benchmark_metric_lock_merkle(
  lock_exists : Bool,
  lock_content : String,
  live_receipt_hashes : Map[String, String],
  live_receipt_contents : Map[String, String],
  consumers : Map[String, String],
  release_cut_strict : Bool,
  expected_head_sha : String,
  expected_tree_sha : String,
  ancestor_bindings : Map[String, ReceiptCommitBinding],
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail = fn(title : String, ev : String) {
    findings.push({
      id: "WD-BENCH-001",
      category: "benchmark-provenance",
      severity: Severity::High,
      title,
      evidence: ev,
      remediation: "Separate historical v0.3.1 baseline locks from v0.3.2 schema >= 3 candidate receipts in docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json and synchronize every consumer.",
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
    Some("selune.rc-metrics-lock.v2") => ()
    _ =>
      fail(
        "Canonical benchmark metric lock schema mismatch",
        "expected schema_version=\"selune.rc-metrics-lock.v2\" separating historical_baseline_lock from candidate_release_lock",
      )
  }

  let locked_sha_by_path : Map[String, String] = Map([])
  let historical_paths : Map[String, Bool] = Map([])

  // 1a. Verify separated `historical_baseline_lock` (v0.3.1 baseline parity ONLY)
  match wjson_get(root, "historical_baseline_lock") {
    Some(hbl) => {
      match wjson_get_str(hbl, "release") {
        Some(rel) if trim_ascii(rel) != "" => ()
        _ =>
          fail(
            "Historical baseline lock missing release label",
            "historical_baseline_lock.release missing or empty",
          )
      }
      match wjson_get_bool(hbl, "admits_candidate_release") {
        Some(false) => ()
        _ =>
          fail(
            "Historical baseline lock must explicitly set admits_candidate_release=false",
            "historical_baseline_lock.admits_candidate_release must be false so v0.3.1 schema-2 receipts never admit v0.3.2 candidates",
          )
      }
      match wjson_get(hbl, "receipts") {
        Some(JArr(rcpts)) if rcpts.length() > 0 =>
          for r in rcpts {
            let rpath = match wjson_get_str(r, "path") {
              Some(s) if s != "" => normalize_rel_path(s)
              _ => {
                fail(
                  "Historical lock receipt entry missing path",
                  "historical_baseline_lock.receipts[] entry missing path",
                )
                continue
              }
            }
            let expected = match wjson_get_str(r, "sha256") {
              Some(h) => h
              None => ""
            }
            if !is_exact_sha256_lower_hex(expected) {
              fail(
                "Historical lock receipt has invalid 64-hex SHA-256",
                rpath + ": invalid sha256",
              )
              continue
            }
            locked_sha_by_path[rpath] = expected
            historical_paths[rpath] = true
            match live_receipt_hashes.get(rpath) {
              None =>
                fail(
                  "Historical locked receipt missing on disk",
                  rpath + ": file not found",
                )
              Some(live) =>
                if live != expected {
                  fail(
                    "Historical locked receipt SHA-256 drifted from metric lock",
                    rpath +
                    ": live=" +
                    slice_ascii(live, 0, 12) +
                    " != locked=" +
                    slice_ascii(expected, 0, 12),
                  )
                }
            }
          }
        _ =>
          fail(
            "Historical baseline lock missing receipts array",
            "historical_baseline_lock.receipts[] missing or empty",
          )
      }
    }
    None =>
      fail(
        "Metric lock missing separated historical_baseline_lock section",
        "expected top-level historical_baseline_lock object",
      )
  }

  // 1b. Verify separated `candidate_release_lock` (R1-24: strict schema >= 3 provenance)
  let candidate_paths : Map[String, Bool] = Map([])
  match wjson_get(root, "candidate_release_lock") {
    Some(crl) => {
      match wjson_get_str(crl, "release") {
        Some(rel) if trim_ascii(rel) != "" => ()
        _ =>
          fail(
            "Candidate release lock missing release label",
            "candidate_release_lock.release missing or empty",
          )
      }
      match wjson_get_int(crl, "required_min_schema_version") {
        Some(msv) if msv >= 3 => ()
        _ =>
          fail(
            "Candidate release lock relaxes required_min_schema_version below 3",
            "candidate_release_lock.required_min_schema_version must be >= 3",
          )
      }
      let adm_state = match wjson_get_str(crl, "candidate_admission_state") {
        Some("admitted") => "admitted"
        Some("open_pending_rc_cut") => "open_pending_rc_cut"
        Some("pending") => "pending"
        Some(other) => {
          fail(
            "Invalid candidate_admission_state in candidate_release_lock",
            "candidate_admission_state=\"" +
            other +
            "\" (expected \"admitted\" or \"open_pending_rc_cut\")",
          )
          other
        }
        None => {
          fail(
            "Missing candidate_admission_state in candidate_release_lock",
            "candidate_release_lock.candidate_admission_state missing",
          )
          ""
        }
      }
      if release_cut_strict {
        if adm_state != "admitted" {
          fail(
            "Release-cut admission rejects non-admitted/pending candidate benchmark lock",
            "candidate_release_lock.candidate_admission_state=\"" +
            adm_state +
            "\" (must be \"admitted\" under --strict / --release-cut)",
          )
        }
        if !is_valid_git_tree_sha(expected_tree_sha) {
          fail(
            "Release-cut admission missing live HEAD^{tree} identity",
            "expected_tree_sha=\"" +
            expected_tree_sha +
            "\" must be a valid git tree SHA under --strict / --release-cut",
          )
        }
      }
      let required_cand_ids : Array[String] = match
        wjson_get_str_array(crl, "required_candidate_ids") {
        Some(ids) => ids
        None => []
      }
      let seen_cand_ids : Map[String, Bool] = Map([])
      match wjson_get(crl, "candidate_receipts") {
        Some(JArr(cand_rcpts)) => {
          if (adm_state == "admitted" || release_cut_strict) &&
            cand_rcpts.length() == 0 {
            fail(
              "Candidate benchmark lock lacks required schema >= 3 candidate receipts",
              "candidate_release_lock.candidate_receipts[] is empty (admission_state=\"" +
              adm_state +
              "\", release_cut_strict=" +
              release_cut_strict.to_string() +
              ")",
            )
          }
          for cr in cand_rcpts {
            match wjson_get_str(cr, "id") {
              Some(cid) if trim_ascii(cid) != "" =>
                match seen_cand_ids.get(cid) {
                  Some(true) =>
                    fail(
                      "Duplicate candidate receipt id in candidate_release_lock",
                      "candidate_receipts[] contains duplicate id '" + cid + "'",
                    )
                  _ => seen_cand_ids[cid] = true
                }
              _ => ()
            }
            let cpath = match wjson_get_str(cr, "path") {
              Some(s) if s != "" => normalize_rel_path(s)
              _ => {
                fail(
                  "Candidate receipt entry missing path",
                  "candidate_release_lock.candidate_receipts[] entry missing path",
                )
                continue
              }
            }
            match historical_paths.get(cpath) {
              Some(true) =>
                fail(
                  "Historical baseline receipt illegally listed as candidate release evidence",
                  cpath + " appears in both historical_baseline_lock and candidate_release_lock",
                )
              _ => ()
            }
            let csha = match wjson_get_str(cr, "sha256") {
              Some(h) => h
              None => ""
            }
            if !is_exact_sha256_lower_hex(csha) {
              fail(
                "Candidate receipt entry lacks valid 64-hex SHA-256",
                cpath + ": invalid sha256",
              )
              continue
            }
            let (entry_commit, entry_commit_bad) = extract_commit_sha_from_json(cr)
            if entry_commit_bad {
              fail(
                "Candidate receipt lock entry has invalid or conflicting code_freeze_commit/git_head",
                cpath + ": invalid or conflicting code_freeze_commit/git_head",
              )
            }
            let entry_tree_opt = match wjson_get_str(cr, "git_tree_sha") {
              Some(t) => Some(t)
              None => wjson_get_str(cr, "tree_sha")
            }
            match (wjson_get_str(cr, "git_tree_sha"), wjson_get_str(cr, "tree_sha")) {
              (Some(gt), Some(ts)) if gt != ts =>
                fail(
                  "Candidate receipt lock entry git_tree_sha disagrees with tree_sha",
                  cpath + ": git_tree_sha != tree_sha",
                )
              _ => ()
            }
            match entry_tree_opt {
              Some(entry_tree) =>
                if !is_valid_git_tree_sha(entry_tree) {
                  fail(
                    "Candidate receipt lock entry has invalid tree_sha",
                    cpath + ": invalid tree_sha=\"" + entry_tree + "\"",
                  )
                } else {
                  // Resolve commit hint from either lock entry or receipt itself for Merkle-safe binding
                  let effective_entry_commit = if entry_commit != "" {
                    entry_commit
                  } else {
                    match live_receipt_contents.get(cpath) {
                      Some(ctxt) =>
                        match wjson_parse(ctxt) {
                          Ok(rj) =>
                            match wjson_get(rj, "provenance") {
                              Some(rprov) => extract_bench_receipt_commit(rj, rprov).0
                              None => extract_commit_sha_from_json(rj).0
                            }
                          Err(_) => ""
                        }
                      None => ""
                    }
                  }
                  verify_bench_merkle_tree_binding(
                    effective_entry_commit,
                    entry_tree,
                    expected_head_sha,
                    expected_tree_sha,
                    ancestor_bindings,
                    fail,
                    cpath + " lock entry",
                  )
                }
              None => ()
            }
            locked_sha_by_path[cpath] = csha
            candidate_paths[cpath] = true
            match live_receipt_hashes.get(cpath) {
              None =>
                fail(
                  "Declared candidate benchmark receipt missing on disk",
                  cpath + ": file not found",
                )
              Some(live) =>
                if live != csha {
                  fail(
                    "Candidate benchmark receipt SHA-256 drifted from lock",
                    cpath +
                    ": live=" +
                    slice_ascii(live, 0, 12) +
                    " != locked=" +
                    slice_ascii(csha, 0, 12),
                  )
                }
            }
            // R1-24: Unconditionally require present, well-formed, schema >= 3 provenance
            // AND verify Merkle-safe commit/tree binding against live HEAD!
            match live_receipt_contents.get(cpath) {
              None =>
                fail(
                  "Candidate benchmark receipt content unavailable for schema >= 3 provenance verification",
                  cpath + ": missing live receipt content",
                )
              Some(ctxt) =>
                for pf in check_benchmark_receipt_provenance_merkle(
                  cpath,
                  ctxt,
                  expected_head_sha,
                  expected_tree_sha,
                  ancestor_bindings,
                  entry_commit,
                ) {
                  findings.push(pf)
                }
            }
          }
          if adm_state == "admitted" || release_cut_strict {
            for req_cid in required_cand_ids {
              match seen_cand_ids.get(req_cid) {
                Some(true) => ()
                _ =>
                  fail(
                    "Required candidate benchmark receipt id omitted from candidate_release_lock",
                    "candidate_release_lock.candidate_receipts[] missing required id '" +
                    req_cid +
                    "'",
                  )
              }
            }
          }
        }
        _ =>
          fail(
            "Candidate release lock missing candidate_receipts array",
            "candidate_release_lock.candidate_receipts must be an array",
          )
      }
    }
    None =>
      fail(
        "Metric lock missing separated candidate_release_lock section",
        "expected top-level candidate_release_lock object",
      )
  }

  // 2. Parse locked receipts for paired-metric parity checks (fail closed on malformed JSON!)
  let parsed_receipts : Map[String, WJson] = Map([])
  live_receipt_contents.each(fn(rp, txt) {
    let norm_rp = normalize_rel_path(rp)
    match wjson_parse(txt) {
      Ok(j) => {
        parsed_receipts[norm_rp] = j
        // If a benchmark receipt (containing `engines`) outside candidate_receipts
        // declares schema_version >= 3, verify its full provenance too.
        match candidate_paths.get(norm_rp) {
          Some(true) => ()
          _ =>
            match (wjson_get_int(j, "schema_version"), wjson_get(j, "engines")) {
              (Some(sv), Some(_)) if sv >= 3 =>
                for pf in check_benchmark_receipt_provenance_merkle(
                  norm_rp,
                  txt,
                  expected_head_sha,
                  expected_tree_sha,
                  ancestor_bindings,
                  "",
                ) {
                  findings.push(pf)
                }
              _ => ()
            }
        }
      }
      Err(e) =>
        match candidate_paths.get(norm_rp) {
          // Candidate invalid JSON was already reported by check_benchmark_receipt_provenance
          Some(true) => ()
          _ =>
            fail(
              "Locked benchmark receipt invalid JSON",
              norm_rp + ": " + e,
            )
        }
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
        // R1-24: Keep historical v0.3.1 receipts strictly scoped to historical claims
        match historical_paths.get(rpath) {
          Some(true) =>
            match wjson_get_str(m, "release_scope") {
              Some("historical_v031_baseline") => ()
              Some(bad_scope) =>
                fail(
                  "Historical baseline receipt used outside historical_v031_baseline scope",
                  mid +
                  " (" +
                  rpath +
                  "): release_scope=\"" +
                  bad_scope +
                  "\" (must be \"historical_v031_baseline\")",
                )
              None =>
                if release_cut_strict {
                  fail(
                    "Historical paired metric missing explicit historical_v031_baseline release_scope",
                    mid + " (" + rpath + "): missing release_scope",
                  )
                }
            }
          _ => ()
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
            fail(
              "Metric lock consumer missing path",
              "consumers[] entry missing path",
            )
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
              cpath +
              " contains superseded digest " +
              slice_ascii(bad_d, 0, 12),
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

///| Backwards-compatible wrapper for V032-H-043 & V032-H-044 benchmark metric lock check
/// bound directly to live `HEAD^{tree}`.
pub fn check_benchmark_metric_lock_bound(
  lock_exists : Bool,
  lock_content : String,
  live_receipt_hashes : Map[String, String],
  live_receipt_contents : Map[String, String],
  consumers : Map[String, String],
  release_cut_strict : Bool,
  expected_tree_sha : String,
) -> Array[Finding] {
  check_benchmark_metric_lock_merkle(
    lock_exists,
    lock_content,
    live_receipt_hashes,
    live_receipt_contents,
    consumers,
    release_cut_strict,
    "",
    expected_tree_sha,
    Map([]),
  )
}

///| Backwards-compatible wrapper for V032-H-043 & V032-H-044 benchmark metric lock check.
pub fn check_benchmark_metric_lock(
  lock_exists : Bool,
  lock_content : String,
  live_receipt_hashes : Map[String, String],
  live_receipt_contents : Map[String, String],
  consumers : Map[String, String],
) -> Array[Finding] {
  check_benchmark_metric_lock_bound(
    lock_exists,
    lock_content,
    live_receipt_hashes,
    live_receipt_contents,
    consumers,
    false,
    "",
  )
}
