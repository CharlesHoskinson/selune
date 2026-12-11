///| V032-H-041: Bounded protocol controls receipt & changed-path coverage verifier
/// (`WD-QUINT-001`, HIGH). Validates `receipts/quint-controls-v032.json` against
/// pinned seeds, 2,000-trace x 20-step safe budgets, exact declared action
/// witness sets (including scaled ancestor-window + compaction witness), exact
/// declared defect-control sets (ALL 11 controls including `MTM1..MTM8` strictly
/// within `<= 5` transitions with exact Quint invariant-violation matching and
/// deterministic test witnesses), frozen `base..head` diff coverage, exact
/// `git_head`/`git_tree_sha` repo verification, and fail-closed live runner &
/// model/mutant SHA-256 parity (`R1-22`, `B-07`).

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
/// V032-H-041 (`R1-22`): ALL 11 defect controls enforce `<= 5` transitions plus deterministic `quint test`.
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
      ("MTM1", 5, true),
      ("MTM2", 5, true),
      ("MTM3", 5, true),
      ("MTM4", 5, true),
      ("MTM5", 5, true),
      ("MTM6", 5, true),
      ("MTM7", 5, true),
      ("MTM8", 5, true),
    ]
  } else {
    []
  }
}

///| Live git repository verification proof for a receipt's declared ancestor commit
/// (`R1-22`, `R1-24`). Solves the Git Merkle self-hash paradox cleanly without
/// relaxing code/model/runner integrity.
pub(all) struct ReceiptCommitBinding {
  commit_sha : String
  resolved_tree_sha : String
  is_ancestor_of_head : Bool
  changed_paths_to_head : Array[String]
  diff_probe_ok : Bool
}

///| Strict non-code release-evidence path allowlist (`R1-22`, `R1-24`).
/// A follow-up receipt/metadata commit (`receipt.git_head..HEAD`) may touch ONLY:
/// - `receipts/*`
/// - `docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json`
/// - `openspec/changes/*/receipts/*`
/// - `openspec/changes/*/obligations.mars`
/// - `graphify-out/*`
/// - `docs/architecture/*`
/// - `docs/warden/WARDEN-LOG.md`
/// - `llm-wiki/*`
/// ANY change to `libs/*`, `spec/*`, `models/*`, `bindings/*`, `bin/*`, `examples/*`,
/// `ffi/*`, `proofs/*`, or any other path returns `false` and invalidates the receipt!
pub fn is_release_evidence_only_path(path : String) -> Bool {
  let norm = normalize_rel_path(path)
  if norm == "" || norm.has_prefix("/") || norm.contains("..") {
    return false
  }
  if (norm.has_prefix("receipts/") && norm.length() > "receipts/".length()) ||
    norm == "docs/crypto-assurance/primitive-manifests/rc-metrics-lock-v032.json" ||
    (norm.has_prefix("graphify-out/") && norm.length() > "graphify-out/".length()) ||
    (norm.has_prefix("docs/architecture/") && norm.length() > "docs/architecture/".length()) ||
    norm == "docs/warden/WARDEN-LOG.md" ||
    (norm.has_prefix("llm-wiki/") && norm.length() > "llm-wiki/".length()) {
    return true
  }
  let prefix = "openspec/changes/"
  if norm.has_prefix(prefix) {
    let raw = to_fixed_bytes(norm)
    let plen = prefix.length()
    let len = raw.length()
    let mut slash_pos = -1
    for i = plen; i < len; i = i + 1 {
      if raw[i] == b'/' {
        slash_pos = i
        break
      }
    }
    if slash_pos > plen {
      let rest = slice_ascii(norm, slash_pos, len)
      if rest == "/obligations.mars" {
        return true
      }
      if rest.has_prefix("/receipts/") && rest.length() > "/receipts/".length() {
        return true
      }
    }
  }
  false
}

///| Filter a list of git diff paths down to those OUTSIDE the strict release-evidence allowlist.
pub fn filter_non_evidence_paths(
  changed_paths : Array[String],
) -> Array[String] {
  let out : Array[String] = []
  for p in changed_paths {
    let norm = normalize_rel_path(p)
    if norm != "" && !is_release_evidence_only_path(norm) {
      out.push(norm)
    }
  }
  out
}

///| Extract `code_freeze_commit` or `git_head` from a raw Quint controls receipt JSON string (empty on error).
pub fn extract_quint_receipt_git_head(receipt_content : String) -> String {
  match wjson_parse(receipt_content) {
    Ok(root) =>
      match wjson_get_str(root, "code_freeze_commit") {
        Some(h) if is_valid_git_tree_sha(h) => h
        _ =>
          match wjson_get_str(root, "git_head") {
            Some(h) if is_valid_git_tree_sha(h) => h
            _ => ""
          }
      }
    Err(_) => ""
  }
}

///| Bound V032-H-041 Quint controls receipt verifier (`R1-22`).
/// Verifies frozen `base_sha`, live `git_head`/`git_tree_sha` commit/tree binding,
/// exact runner SHA-256, clean-range (`include_dirty=false`) enforcement, live
/// model + deterministic mutant file SHA-256s, exact 11/11 `<= 5`-transition
/// controls, and frozen affected-path coverage.
pub fn check_quint_controls_receipt_bound(
  receipt_exists : Bool,
  receipt_content : String,
  live_model_hashes : Map[String, String],
  affected_paths : Array[String],
  expected_base_sha : String,
  expected_head_sha : String,
  expected_tree_sha : String,
  live_runner_sha256 : String,
  receipt_head_tree_sha : String,
  receipt_head_is_ancestor : Bool,
  governed_paths_changed_since_receipt : Array[String],
  require_exact_head : Bool,
  allow_dirty : Bool,
) -> Array[Finding] {
  check_quint_controls_receipt_bound_range(
    receipt_exists, receipt_content, live_model_hashes, affected_paths, expected_base_sha,
    expected_head_sha, expected_tree_sha, live_runner_sha256, receipt_head_tree_sha, receipt_head_is_ancestor,
    governed_paths_changed_since_receipt, require_exact_head, allow_dirty, QuintDiffState::Collected,
  )
}

///| How the Warden collected the Quint governed base..head diff.
/// `Collected`: the diff succeeded and touched governed paths (or the caller
/// passed explicit paths). `ProvenEmpty`: both refs resolved to commit SHAs and
/// the diff succeeded with no governed path. `Unknown`: git failed; callers
/// keep the fail-closed disk fallback and the verifier adds a HIGH.
#derive(Eq, Debug)
pub(all) enum QuintDiffState {
  Collected
  ProvenEmpty
  Unknown
}

///| Governed-path classifier shared with `spec/run_quint_controls.sh`
/// (`is_protocol_governed_path`). Mirrors its bash `case` globs exactly, where
/// `*` also matches `/`: `libs/*custody*/*`, `libs/*ffi*/*`, `ffi/*`,
/// `libs/*_mt/*`, `libs/*_mt_web/*` and the three model files.
pub fn is_quint_protocol_governed_path(p : String) -> Bool {
  if p == "spec/CustodyWalAnchor.qnt" ||
    p == "spec/VaultSplitFfiProtocol.qnt" ||
    p == "models/quint/silverfire_multicore.qnt" {
    return true
  }
  if p.has_prefix("ffi/") && p.length() > "ffi/".length() {
    return true
  }
  if !p.has_prefix("libs/") {
    return false
  }
  let rest = p.unsafe_substring(start=5, end=p.length())
  // `*X*/*`: some occurrence of X followed (anywhere later) by a '/'.
  let glob_word_then_slash = fn(word : String) -> Bool {
    match rest.find(word) {
      Some(i) => {
        let after = rest.unsafe_substring(start=i + word.length(), end=rest.length())
        after.contains("/")
      }
      None => false
    }
  }
  glob_word_then_slash("custody") ||
  glob_word_then_slash("ffi") ||
  rest.contains("_mt/") ||
  rest.contains("_mt_web/")
}

///| Split NUL-delimited `git diff -z --name-only` output into paths. Names
/// are taken verbatim (no C-style quoting), so quoted characters classify
/// correctly. Empty segments are skipped.
pub fn split_nul_paths(raw : Bytes) -> Array[String] {
  let out : Array[String] = []
  let mut start = 0
  for i = 0; i <= raw.length(); i = i + 1 {
    if i == raw.length() || raw[i] == b'\x00' {
      if i > start {
        out.push(@utf8.decode_lossy(raw[start:i]))
      }
      start = i + 1
    }
  }
  out
}

///| Range-aware V032-H-041 verifier. `affected_diff_proven_empty` is true only
/// when both refs resolved and the base..head (plus optional dirty) git diff
/// succeeded and touched no governed path (`QuintDiffState::ProvenEmpty`).
/// Then an empty `affected_paths` and an empty `checked_affected_paths[]` are
/// accepted (no per-path coverage requirement) and an IMPROVEMENT note records
/// the base/head SHAs. When the diff is unknown (`QuintDiffState::Unknown`),
/// callers keep the fail-closed disk fallback and this verifier always adds a
/// HIGH, so a receipt that happens to cover the fallback cannot pass.
pub fn check_quint_controls_receipt_bound_range(
  receipt_exists : Bool,
  receipt_content : String,
  live_model_hashes : Map[String, String],
  affected_paths : Array[String],
  expected_base_sha : String,
  expected_head_sha : String,
  expected_tree_sha : String,
  live_runner_sha256 : String,
  receipt_head_tree_sha : String,
  receipt_head_is_ancestor : Bool,
  governed_paths_changed_since_receipt : Array[String],
  require_exact_head : Bool,
  allow_dirty : Bool,
  diff_state : QuintDiffState,
) -> Array[Finding] {
  let findings : Array[Finding] = []
  let fail = fn(title : String, ev : String) {
    findings.push({
      id: "WD-QUINT-001",
      category: "quint-controls",
      severity: Severity::High,
      title,
      evidence: ev,
      remediation: "Run ./spec/run_quint_controls.sh --base <base> --head <head> to regenerate receipts/quint-controls-v032.json with frozen commit/tree/runner/model pins, 2000x20 safe runs, exact declared witnesses, and all 11/11 defect controls refuted within <= 5 transitions.",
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

  let rec_freeze_commit = match wjson_get_str(root, "code_freeze_commit") {
    Some(h) =>
      if is_valid_git_tree_sha(h) {
        h
      } else {
        fail(
          "Bounded protocol controls receipt has invalid code_freeze_commit",
          "receipts/quint-controls-v032.json: invalid code_freeze_commit",
        )
        ""
      }
    None => ""
  }
  let rec_git_head = match wjson_get_str(root, "git_head") {
    Some(h) if is_valid_git_tree_sha(h) => h
    Some(_) => {
      fail(
        "Bounded protocol controls receipt has invalid git_head",
        "receipts/quint-controls-v032.json: invalid git_head",
      )
      ""
    }
    None => ""
  }
  if rec_freeze_commit != "" &&
    rec_git_head != "" &&
    rec_freeze_commit != rec_git_head {
    fail(
      "Bounded protocol controls receipt code_freeze_commit disagrees with git_head",
      "receipts/quint-controls-v032.json: code_freeze_commit=" +
      slice_ascii(rec_freeze_commit, 0, 12) +
      " != git_head=" +
      slice_ascii(rec_git_head, 0, 12),
    )
  }
  let rec_head = if rec_freeze_commit != "" {
    rec_freeze_commit
  } else if rec_git_head != "" {
    rec_git_head
  } else {
    fail(
      "Bounded protocol controls receipt missing valid git_head",
      "receipts/quint-controls-v032.json: invalid or missing git_head",
    )
    ""
  }
  let rec_tree = match wjson_get_str(root, "git_tree_sha") {
    Some(h) if is_valid_git_tree_sha(h) => h
    _ => {
      fail(
        "Bounded protocol controls receipt missing valid git_tree_sha",
        "receipts/quint-controls-v032.json: invalid or missing git_tree_sha",
      )
      ""
    }
  }

  // R1-22: Frozen base_sha binding when live base SHA is supplied
  if expected_base_sha != "" {
    if !is_valid_git_tree_sha(expected_base_sha) {
      fail(
        "Frozen Quint base commit SHA invalid",
        "expected_base_sha=\"" + expected_base_sha + "\" is not a valid git SHA",
      )
    } else {
      match wjson_get_str(root, "base_sha") {
        Some(bs) if is_valid_git_tree_sha(bs) && bs == expected_base_sha => ()
        Some(bs) =>
          fail(
            "Quint controls receipt base_sha does not match frozen audited base",
            "receipt base_sha=" +
            slice_ascii(bs, 0, 12) +
            " != expected=" +
            slice_ascii(expected_base_sha, 0, 12),
          )
        None =>
          fail(
            "Quint controls receipt missing pinned base_sha",
            "receipts/quint-controls-v032.json: missing base_sha for frozen base=" +
            slice_ascii(expected_base_sha, 0, 12),
          )
      }
    }
  }

  // R1-22: Clean frozen range enforcement (reject dirty worktree mixing unless opted in)
  match wjson_get_bool(root, "include_dirty") {
    Some(true) =>
      if !allow_dirty {
        fail(
          "Quint controls receipt mixed uncommitted worktree noise",
          "receipts/quint-controls-v032.json: include_dirty=true rejected without --include-dirty",
        )
      }
    Some(false) => ()
    None =>
      if live_runner_sha256 != "" {
        fail(
          "Quint controls receipt missing include_dirty flag",
          "receipts/quint-controls-v032.json: missing explicit boolean include_dirty",
        )
      }
  }

  // R1-22: Exact runner script SHA-256 binding
  if live_runner_sha256 != "" {
    match wjson_get_str(root, "runner_path") {
      Some("spec/run_quint_controls.sh") => ()
      _ =>
        fail(
          "Quint controls receipt missing canonical runner_path",
          "expected runner_path=\"spec/run_quint_controls.sh\"",
        )
    }
    match wjson_get_str(root, "runner_sha256") {
      Some(rsha) if is_exact_sha256_lower_hex(rsha) =>
        if !is_exact_sha256_lower_hex(live_runner_sha256) ||
          rsha != live_runner_sha256 {
          fail(
            "Quint controls receipt runner_sha256 drifted from spec/run_quint_controls.sh",
            "receipt=" +
            slice_ascii(rsha, 0, 12) +
            " != live=" +
            slice_ascii(live_runner_sha256, 0, 12),
          )
        }
      _ =>
        fail(
          "Quint controls receipt missing valid 64-hex runner_sha256",
          "receipts/quint-controls-v032.json: missing or malformed runner_sha256",
        )
    }
  }

  // R1-22: Verify receipt.git_head & receipt.git_tree_sha against the actual repo commit/tree
  if expected_head_sha != "" || expected_tree_sha != "" || require_exact_head {
    if !is_valid_git_tree_sha(expected_head_sha) ||
      !is_valid_git_tree_sha(expected_tree_sha) {
      fail(
        "Unable to resolve live repo HEAD commit/tree for Quint receipt verification",
        "expected_head_sha=\"" +
        expected_head_sha +
        "\", expected_tree_sha=\"" +
        expected_tree_sha +
        "\"",
      )
    } else if rec_head != "" && rec_tree != "" {
      let exact_match = rec_head == expected_head_sha &&
        rec_tree == expected_tree_sha
      if !exact_match {
        if require_exact_head {
          fail(
            "Quint controls receipt git_head/git_tree_sha does not match audited HEAD/tree",
            "receipt head=" +
            slice_ascii(rec_head, 0, 12) +
            " tree=" +
            slice_ascii(rec_tree, 0, 12) +
            " != expected head=" +
            slice_ascii(expected_head_sha, 0, 12) +
            " tree=" +
            slice_ascii(expected_tree_sha, 0, 12),
          )
        } else if rec_head == expected_head_sha &&
          rec_tree != expected_tree_sha {
          fail(
            "Quint controls receipt git_head/git_tree_sha pair does not match repo git object",
            "receipt head=" +
            slice_ascii(rec_head, 0, 12) +
            " declared tree=" +
            slice_ascii(rec_tree, 0, 12) +
            " != repo tree=" +
            slice_ascii(expected_tree_sha, 0, 12),
          )
        } else {
          // Merkle-safe candidate receipt binding (`R1-22`):
          // Allow ONLY a verified ancestor commit such that:
          // (a) receipt.git_head is an ancestor of HEAD (`git merge-base --is-ancestor`),
          // (b) receipt.git_tree_sha == `git rev-parse <receipt.git_head>^{tree}`, AND
          // (c) `git diff --name-only <receipt.git_head>..HEAD` touches ZERO non-evidence
          //     files (strict allowlist `is_release_evidence_only_path`).
          let non_evidence_changed = filter_non_evidence_paths(
            governed_paths_changed_since_receipt,
          )
          if !is_valid_git_tree_sha(receipt_head_tree_sha) ||
            receipt_head_tree_sha != rec_tree {
            fail(
              "Quint controls receipt git_head/git_tree_sha pair does not match repo git object",
              "receipt head=" +
              slice_ascii(rec_head, 0, 12) +
              " declared tree=" +
              slice_ascii(rec_tree, 0, 12) +
              " != repo tree=" +
              receipt_head_tree_sha,
            )
          } else if !receipt_head_is_ancestor {
            fail(
              "Quint controls receipt git_head is not an ancestor of audited HEAD",
              "receipt head=" +
              slice_ascii(rec_head, 0, 12) +
              " is not an ancestor of " +
              slice_ascii(expected_head_sha, 0, 12),
            )
          } else if non_evidence_changed.length() > 0 {
            fail(
              "Quint controls receipt stale: non-evidence paths changed since receipt.git_head",
              "receipt head=" +
              slice_ascii(rec_head, 0, 12) +
              " -> HEAD=" +
              slice_ascii(expected_head_sha, 0, 12) +
              " changed " +
              non_evidence_changed.length().to_string() +
              " non-evidence path(s) (first: " +
              non_evidence_changed[0] +
              ")",
            )
          }
        }
      }
    }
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
                None => (5, true)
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
              if live_runner_sha256 != "" {
                let dfile = match wjson_get_str(c, "deterministic_file") {
                  Some(s) if trim_ascii(s) != "" => normalize_rel_path(s)
                  _ => {
                    fail(
                      "Quint defect control missing deterministic_file path",
                      mid + "::" + cmod + ": missing deterministic_file",
                    )
                    ""
                  }
                }
                let dsha = match wjson_get_str(c, "deterministic_file_sha256") {
                  Some(s) => s
                  None => ""
                }
                if !is_exact_sha256_lower_hex(dsha) {
                  fail(
                    "Quint defect control lacks 64-hex deterministic_file_sha256 pin",
                    mid + "::" + cmod + " (" + dfile + "): invalid deterministic_file_sha256",
                  )
                } else if dfile != "" {
                  match live_model_hashes.get(dfile) {
                    Some(live_dsha) =>
                      if !is_exact_sha256_lower_hex(live_dsha) ||
                        live_dsha != dsha {
                        fail(
                          "Quint defect control deterministic_file_sha256 drifted from disk",
                          mid +
                          "::" +
                          cmod +
                          " (" +
                          dfile +
                          "): receipt=" +
                          slice_ascii(dsha, 0, 12) +
                          " != live=" +
                          slice_ascii(live_dsha, 0, 12),
                        )
                      }
                    None =>
                      fail(
                        "Live hash missing for Quint defect control deterministic_file",
                        mid +
                        "::" +
                        cmod +
                        " (" +
                        dfile +
                        "): missing live hash entry",
                      )
                  }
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
  if diff_state == QuintDiffState::Unknown {
    fail(
      "Quint governed diff could not be collected",
      "git diff " +
      (if expected_base_sha == "" { "<unresolved base>" } else { expected_base_sha }) +
      ".." +
      (if expected_head_sha == "" { "<unresolved head>" } else { expected_head_sha }) +
      " failed, a ref did not resolve, or the output was truncated; coverage was checked against the fail-closed fallback of every governed path on disk",
    )
  }
  let proven_empty = diff_state == QuintDiffState::ProvenEmpty &&
    affected_paths.length() == 0 &&
    expected_base_sha != "" &&
    expected_head_sha != ""
  if proven_empty {
    findings.push({
      id: "WD-QUINT-001",
      category: "quint-controls",
      severity: Severity::Improvement,
      title: "Quint governed diff proven empty; no per-path coverage required",
      evidence: "git diff " +
      expected_base_sha +
      ".." +
      expected_head_sha +
      (if allow_dirty { " (+dirty worktree)" } else { "" }) +
      " succeeded and touched no protocol-governed path",
      remediation: "None required; rerun with the frozen --base/--head when governed paths change.",
    })
  } else if affected_paths.length() == 0 {
    fail(
      "Quint changed-path coverage check received empty affected_paths",
      "affected_paths[] must be non-empty (derived from frozen base..head git diff or live governed sources)",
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

  let checked_paths_map : Map[String, String] = Map([])
  let enforce_checked_paths = expected_base_sha != "" || live_runner_sha256 != ""
  if enforce_checked_paths {
    match wjson_get(root, "checked_affected_paths") {
      Some(JArr(entries)) if entries.length() == 0 && proven_empty => ()
      Some(JArr(entries)) if entries.length() > 0 =>
        for ent in entries {
          let cp = match wjson_get_str(ent, "path") {
            Some(s) if trim_ascii(s) != "" => normalize_rel_path(s)
            _ => ""
          }
          let cm = match wjson_get_str(ent, "model_id") {
            Some(s) if trim_ascii(s) != "" => s
            _ => ""
          }
          if cp != "" && cm != "" {
            checked_paths_map[cp] = cm
          }
        }
      _ =>
        fail(
          "Bounded protocol controls receipt missing checked_affected_paths",
          "receipts/quint-controls-v032.json: missing or empty checked_affected_paths[]",
        )
    }
  }

  let omitted_checked : Array[String] = []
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
      if enforce_checked_paths {
        match checked_paths_map.get(norm_ap) {
          Some(recorded_mid) if recorded_mid == matched_model => ()
          Some(recorded_mid) =>
            fail(
              "Quint receipt checked_affected_paths mapped path to wrong model",
              norm_ap + ": recorded=" + recorded_mid + " != expected=" + matched_model,
            )
          None => omitted_checked.push(norm_ap)
        }
      }
    }
  }
  if omitted_checked.length() > 0 {
    let listed = StringBuilder()
    for i, p in omitted_checked {
      if i > 0 {
        listed.write_string(", ")
      }
      listed.write_string(p)
    }
    fail(
      "Frozen range affected paths omitted from Quint receipt checked_affected_paths",
      omitted_checked.length().to_string() +
      " path(s) missing from receipts/quint-controls-v032.json checked_affected_paths[]: " +
      listed.to_string(),
    )
  }

  findings
}

///| Backwards-compatible V032-H-041 Quint controls receipt verifier.
/// Enforces all 11/11 `<= 5`-transition defect controls, witness sets, live
/// model hashes, and affected-path mapping.
pub fn check_quint_controls_receipt(
  receipt_exists : Bool,
  receipt_content : String,
  live_model_hashes : Map[String, String],
  affected_paths : Array[String],
) -> Array[Finding] {
  check_quint_controls_receipt_bound(
    receipt_exists,
    receipt_content,
    live_model_hashes,
    affected_paths,
    "",
    "",
    "",
    "",
    "",
    false,
    [],
    false,
    false,
  )
}
