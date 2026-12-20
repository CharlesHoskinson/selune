///|
/// Silverfire v1.0.0 Scope Freeze Gate, Disabled-Path Refusal, Core Zero-Crypto
/// Closure Check, Clean-Install Build Gate, Crypto Pack 6-Stage Wireup, and
/// Non-Crypto Example Stages 1-4 + Stage 5 EasyCrypt Spec Gates
/// (`Q14-01`..`Q14-08`, `Q14-10`, `Q14-11`).
///
/// Design invariants (Wave 1-2 audit lessons):
/// - Expected digests (`expected_min_set_sha256`, `expected_envelope_sha256`,
///   `expected_tree_oid`, `expected_toolchain_digest`) are ALWAYS out-of-band
///   parameters and NEVER derived from the submitted file or receipt under check.
/// - Every `ReceiptV2` is ingested strictly through `libs/evidence`
///   `GateVerifier::ingest_receipt_bytes`.
/// - Zero fallback borrowing of evidence across requirement IDs or stale trees.
/// - Every gate decision is governed by the dual-prelude `moon prove` kernel in
///   `hoskinson/agentic_mars/src/checker/proofs` (ZERO ignored `@proofs.*` calls).

///|
pub const V1_CANONICAL_MIN_REQ_SET_COUNT : Int = 121

///|
pub const V1_CANONICAL_MIN_REQ_SET_SHA256 : String = "fbe51f99bec9f18df5ed910da30bd297090e8d738323c8ab89d327fe5d93c894"

///|
/// Canonical 10 shipped Silverfire v1.0.0 core module directories under `libs/`
/// (`Q06-01`, `Q10-07`, `Q14-11`; `spec/SILVERFIRE.mars:3327` records that
/// `libs/silverfire_mt_web` remains outside core in v1.0.0).
pub fn default_v1_shipped_core_dirs() -> Array[String] {
  [
    "libs/mars",
    "libs/evidence",
    "libs/identity",
    "libs/toolchain",
    "libs/formal_bridge",
    "libs/coordinator",
    "libs/cells",
    "libs/silverfire_mt",
    "libs/silverfire_ct",
    "libs/silverfire_cat",
  ]
}

///|
/// Canonical 7 stage checkpoints for the 6-stage crypto pipeline (`Q14-07`).
pub fn v1_crypto_six_stage_ids() -> Array[String] {
  [
    "stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b", "stage-5", "stage-6",
  ]
}

///|
/// Canonical 5 stage checkpoints for the non-crypto example stages 1..4 (`Q14-08`).
pub fn v1_noncrypto_stage1to4_ids() -> Array[String] {
  ["stage-1", "stage-2", "stage-3", "stage-4a", "stage-4b"]
}

///|
fn q14_normalize_sha256(raw : String) -> String {
  @ev.extract_sha256_hex(raw.trim().to_owned()).to_lower()
}

///|
fn q14_ext_string(r : @ev.ReceiptV2, key : String) -> String? {
  for ext in r.extensions() {
    if ext.key == key {
      match ext.value {
        @ev.ExtString(s) => return Some(s)
        @ev.ExtBool(b) => return Some(if b { "true" } else { "false" })
        @ev.ExtInt(n) => return Some(n.to_string())
        @ev.ExtStringArray(xs) => return Some(xs.join(","))
      }
    }
  }
  None
}

///|
fn q14_is_generic_dummy_token(raw : String) -> Bool {
  let low = raw.trim().to_owned().to_lower()
  low == "" ||
  low == "test" ||
  low == "dummy" ||
  low == "mock" ||
  low == "smoke" ||
  low == "stub" ||
  low == "fake" ||
  low == "placeholder" ||
  low == "noop" ||
  low == "unknown" ||
  low == "generic" ||
  low == "synthetic"
}

///|
fn q14_reads_valid_nonempty(reads : Array[@ev.ReadEntry]) -> Bool {
  if reads.is_empty() {
    return false
  }
  for rd in reads {
    if rd.path.trim().to_owned() == "" {
      return false
    }
    let sha = q14_normalize_sha256(rd.sha256)
    if !@ev.is_raw_sha256_hex(sha) {
      return false
    }
  }
  true
}

///|
fn q14_reads_contain_path(reads : Array[@ev.ReadEntry], target : String) -> Bool {
  for rd in reads {
    let p = rd.path.trim().to_owned()
    let sha = q14_normalize_sha256(rd.sha256)
    if (p == target || p.has_suffix("/" + target)) && @ev.is_raw_sha256_hex(sha) {
      return true
    }
  }
  false
}

///|
fn q14_receipt_marks_path_disabled(r : @ev.ReceiptV2) -> (Bool, Bool, Bool) {
  let mut dis = false
  let mut stub = false
  let mut omitted = false
  match q14_ext_string(r, "x-release.disabled") {
    Some(s) => if s.to_lower() == "true" { dis = true }
    None => ()
  }
  match q14_ext_string(r, "x-release.stubbed") {
    Some(s) => if s.to_lower() == "true" { stub = true }
    None => ()
  }
  match q14_ext_string(r, "x-release.active") {
    Some(s) => if s.to_lower() == "false" { omitted = true }
    None => ()
  }
  match q14_ext_string(r, "x-release.path_state") {
    Some(s) => {
      let low = s.trim().to_owned().to_lower()
      if low == "disabled" {
        dis = true
      } else if low == "stubbed" {
        stub = true
      } else if low == "omitted" || low == "inactive" {
        omitted = true
      } else if low != "" && low != "enabled" && low != "active" {
        dis = true
      }
    }
    None => ()
  }
  match q14_ext_string(r, "x-v1.path-state") {
    Some(s) => {
      let low = s.trim().to_owned().to_lower()
      if low == "disabled" {
        dis = true
      } else if low == "stubbed" {
        stub = true
      } else if low == "omitted" || low == "inactive" {
        omitted = true
      } else if low != "" && low != "enabled" && low != "active" {
        dis = true
      }
    }
    None => ()
  }
  (dis, stub, omitted)
}

///|
fn q14_push_unique(dst : Array[String], item : String) -> Unit {
  if !dst.contains(item) {
    dst.push(item)
  }
}

///|
/// Parse one on-disk minimum requirement set file (`spec/minimum-requirement-set.txt`)
/// and return `(sorted_unique_ids, raw_file_sha256_hex)`.
/// Fails closed on empty file, duplicate IDs, or whitespace-containing tokens.
pub fn parse_v1_min_requirement_set_bytes(
  raw : Bytes,
) -> Result[(Array[String], String), String] {
  if raw.length() == 0 {
    return Err("Q14-01[missing-min-req-file]: minimum requirement set file is empty")
  }
  let file_sha = @ev.sha256_bytes_hex(raw)
  let txt = @utf8.decode_lossy(raw)
  let ids : Array[String] = []
  let seen : Map[String, Bool] = Map([])
  for raw_line in txt.split("\n") {
    let line = raw_line.trim().to_owned()
    if line == "" || line.has_prefix("#") {
      continue
    }
    if line.contains(" ") || line.contains("\t") {
      return Err(
        "Q14-01[missing-min-req-file]: malformed requirement identifier '" +
        line +
        "'",
      )
    }
    if seen.contains(line) {
      return Err(
        "Q14-01[missing-min-req-file]: duplicate requirement identifier '" +
        line +
        "'",
      )
    }
    seen[line] = true
    ids.push(line)
  }
  if ids.is_empty() {
    return Err(
      "Q14-01[missing-min-req-file]: minimum requirement set contains zero identifiers",
    )
  }
  Ok((ids, file_sha))
}

///|
/// Result of verifying the on-disk minimum requirement set against a
/// `GateVerifier`-verified run-open `ReceiptV2` AND an out-of-band
/// council-approved SHA-256 digest (`Q14-01`, `Q14-02`).
#derive(Eq, @debug.Debug)
pub(all) struct V1MinReqSetCheckResult {
  ok : Bool
  verdict : EvidenceVerdict
  req_ids : Array[String]
  file_sha256 : String
  run_open_sha256 : String
  run_open_receipt_sha256 : String
  expected_sha256 : String
  reasons : Array[String]
}

///|
/// Verify `Q14-01` and `Q14-02`:
/// - Reads and parses the single on-disk minimum requirement set file (`min_set_bytes`).
/// - Verifies the run-open `ReceiptV2` strictly via `GateVerifier::ingest_receipt_bytes`
///   using out-of-band `expected_run_open_envelope_sha256`.
/// - Confirms `run_open_binding.min_requirements_sha256` matches the file SHA-256.
/// - Compares BOTH the file SHA-256 AND the run-open receipt's `min_requirements_sha256`
///   against the out-of-band council-approved `expected_min_set_sha256`.
/// - Governed by `@proofs.q14_min_set_digest_admissible`.
pub fn verify_v1_min_requirement_set(
  min_set_bytes : Bytes?,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  expected_min_set_sha256 : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
  expected_tree_oid? : String = "",
  expected_toolchain_digest? : String = "",
  committed_git_min_set_bytes? : Bytes? = None,
  require_committed_git_object? : Bool = false,
) -> V1MinReqSetCheckResult {
  let reasons : Array[String] = []
  let mut file_present = false
  let mut file_digest_valid = false
  let mut req_ids : Array[String] = []
  let mut file_sha = ""
  match min_set_bytes {
    None =>
      reasons.push(
        "Q14-01[missing-min-req-file]: minimum requirement set file is missing",
      )
    Some(raw) =>
      match parse_v1_min_requirement_set_bytes(raw) {
        Ok((ids, sha)) => {
          file_present = true
          req_ids = ids
          file_sha = sha
          file_digest_valid = @ev.is_raw_sha256_hex(sha)
          if ids.length() != V1_CANONICAL_MIN_REQ_SET_COUNT {
            reasons.push(
              "Q14-01[min-req-set-count-mismatch]: minimum requirement set contains " +
              ids.length().to_string() +
              " identifiers; frozen v1.0.0 canonical anchor requires exactly " +
              V1_CANONICAL_MIN_REQ_SET_COUNT.to_string(),
            )
          }
        }
        Err(e) => reasons.push(e)
      }
  }

  let mut run_open_verified = false
  let mut run_open_digest_valid = false
  let mut run_open_sha = ""
  let mut run_open_receipt_sha = ""
  let norm_ro_env = q14_normalize_sha256(expected_run_open_envelope_sha256)
  match run_open_receipt_bytes {
    None =>
      reasons.push(
        "Q14-01[run-open-receipt-unverified]: run-open receipt bytes missing",
      )
    Some(ro_raw) =>
      if !@ev.is_raw_sha256_hex(norm_ro_env) {
        reasons.push(
          "Q14-01[run-open-receipt-unverified]: out-of-band expected_run_open_envelope_sha256 is missing or malformed",
        )
      } else {
        match
          gate_verifier.ingest_receipt_bytes(
            ro_raw,
            attachment_store~,
            expected_envelope_sha256=norm_ro_env,
            read_store~,
          ) {
          Err(e) =>
            reasons.push(
              "Q14-01[run-open-receipt-unverified]: GateVerifier rejected run-open receipt: " +
              @debug.to_string(e),
            )
          Ok(vr) => {
            let r = vr.receipt()
            if r.kind() != @ev.RunOpen {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: expected receipt kind 'run-open', got '" +
                r.kind().as_str() +
                "'",
              )
            } else if r.result() != @ev.Passed ||
              r.provenance().exit_code != 0 {
              reasons.push(
                "Q14-04[failed-run-open]: run-open receipt must have result=='passed' and exit_code==0, got result='" +
                r.result().as_str() +
                "' exit_code=" +
                r.provenance().exit_code.to_string(),
              )
            } else if r.dirty_count() != 0 {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: run-open receipt has non-zero dirty_count",
              )
            } else if expected_tree_oid != "" && r.tree() != expected_tree_oid {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: run-open receipt tree '" +
                r.tree() +
                "' does not match expected tree '" +
                expected_tree_oid +
                "'",
              )
            } else if expected_toolchain_digest != "" &&
              r.toolchain_digest() != expected_toolchain_digest {
              reasons.push(
                "Q14-01[run-open-receipt-unverified]: run-open receipt toolchain_digest '" +
                r.toolchain_digest() +
                "' does not match expected '" +
                expected_toolchain_digest +
                "'",
              )
            } else {
              run_open_verified = true
              run_open_receipt_sha = r.receipt_sha256()
              match r.run_open_binding() {
                None =>
                  reasons.push(
                    "Q14-01[missing-run-open-min-req-digest]: run-open receipt omits run_open_binding",
                  )
                Some(rob) => {
                  let norm = q14_normalize_sha256(rob.min_requirements_sha256)
                  if !@ev.is_raw_sha256_hex(norm) {
                    reasons.push(
                      "Q14-01[missing-run-open-min-req-digest]: run_open_binding.min_requirements_sha256 is empty or invalid",
                    )
                  } else {
                    run_open_sha = norm
                    run_open_digest_valid = true
                  }
                }
              }
            }
          }
        }
      }
  }

  let file_matches_run_open = file_digest_valid &&
    run_open_digest_valid &&
    file_sha == run_open_sha
  if file_digest_valid && run_open_digest_valid && !file_matches_run_open {
    reasons.push(
      "Q14-01[min-set-run-open-mismatch]: on-disk file sha256 '" +
      file_sha +
      "' differs from run-open receipt min_requirements_sha256 '" +
      run_open_sha +
      "'",
    )
  }

  let norm_expected = q14_normalize_sha256(expected_min_set_sha256)
  let expected_digest_valid = @ev.is_raw_sha256_hex(norm_expected)
  if !expected_digest_valid {
    reasons.push(
      "Q14-02[unapproved-min-set-digest]: out-of-band council-approved --expected-min-set-sha256 is missing or malformed",
    )
  }
  let file_matches_expected = file_digest_valid &&
    expected_digest_valid &&
    file_sha == norm_expected
  let run_open_matches_expected = run_open_digest_valid &&
    expected_digest_valid &&
    run_open_sha == norm_expected
  if expected_digest_valid && file_digest_valid && !file_matches_expected {
    reasons.push(
      "Q14-02[unapproved-min-set-digest]: on-disk minimum requirement set sha256 '" +
      file_sha +
      "' does not match council-approved digest '" +
      norm_expected +
      "'",
    )
  }
  if expected_digest_valid && run_open_digest_valid && !run_open_matches_expected {
    reasons.push(
      "Q14-02[unapproved-min-set-digest]: run-open min_requirements_sha256 '" +
      run_open_sha +
      "' does not match council-approved digest '" +
      norm_expected +
      "'",
    )
  }

  let file_matches_canonical = file_digest_valid &&
    file_sha == V1_CANONICAL_MIN_REQ_SET_SHA256
  let run_open_matches_canonical = run_open_digest_valid &&
    run_open_sha == V1_CANONICAL_MIN_REQ_SET_SHA256
  let expected_matches_canonical = expected_digest_valid &&
    norm_expected == V1_CANONICAL_MIN_REQ_SET_SHA256
  if !expected_matches_canonical {
    reasons.push(
      "Q14-02[unapproved-min-req-set-anchor]: expected minimum requirement set sha256 '" +
      norm_expected +
      "' does not match frozen v1.0.0 canonical anchor '" +
      V1_CANONICAL_MIN_REQ_SET_SHA256 +
      "' (joint substitution forbidden)",
    )
  }
  if file_digest_valid && !file_matches_canonical {
    reasons.push(
      "Q14-02[unapproved-min-req-set-anchor]: on-disk minimum requirement set sha256 '" +
      file_sha +
      "' does not match frozen v1.0.0 canonical anchor '" +
      V1_CANONICAL_MIN_REQ_SET_SHA256 +
      "'",
    )
  }
  if run_open_digest_valid && !run_open_matches_canonical {
    reasons.push(
      "Q14-02[unapproved-min-req-set-anchor]: run-open min_requirements_sha256 '" +
      run_open_sha +
      "' does not match frozen v1.0.0 canonical anchor '" +
      V1_CANONICAL_MIN_REQ_SET_SHA256 +
      "'",
    )
  }

  let mut git_object_matches_file = !require_committed_git_object
  match committed_git_min_set_bytes {
    None =>
      if require_committed_git_object {
        git_object_matches_file = false
        reasons.push(
          "Q14-02[unapproved-min-req-set-anchor]: committed git object HEAD:spec/minimum-requirement-set.txt is missing or unreadable in repo root",
        )
      }
    Some(git_raw) =>
      if git_raw.length() == 0 {
        git_object_matches_file = false
        reasons.push(
          "Q14-02[unapproved-min-req-set-anchor]: committed git object HEAD:spec/minimum-requirement-set.txt is empty",
        )
      } else {
        let git_sha = @ev.sha256_bytes_hex(git_raw)
        if git_sha != V1_CANONICAL_MIN_REQ_SET_SHA256 {
          git_object_matches_file = false
          reasons.push(
            "Q14-02[unapproved-min-req-set-anchor]: committed git object HEAD:spec/minimum-requirement-set.txt sha256 '" +
            git_sha +
            "' does not match frozen v1.0.0 canonical anchor '" +
            V1_CANONICAL_MIN_REQ_SET_SHA256 +
            "'",
          )
        } else if file_digest_valid && git_sha != file_sha {
          git_object_matches_file = false
          reasons.push(
            "Q14-02[unapproved-min-req-set-anchor]: submitted --min-req-set sha256 '" +
            file_sha +
            "' does not match committed git object HEAD:spec/minimum-requirement-set.txt sha256 '" +
            git_sha +
            "'",
          )
        } else {
          git_object_matches_file = file_digest_valid
        }
      }
  }

  let admissible = @proofs.q14_min_set_digest_admissible(
    file_present,
    file_digest_valid,
    req_ids.length(),
    run_open_verified,
    run_open_digest_valid,
    file_matches_run_open,
    expected_digest_valid,
    file_matches_expected,
    run_open_matches_expected,
    file_matches_canonical,
    run_open_matches_canonical,
    expected_matches_canonical,
    git_object_matches_file,
  )
  let ok = admissible && reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    req_ids,
    file_sha256: file_sha,
    run_open_sha256: run_open_sha,
    run_open_receipt_sha256: run_open_receipt_sha,
    expected_sha256: norm_expected,
    reasons,
  }
}

///|
/// Result of checking release plan completeness against the minimum requirement set (`Q14-03`).
#derive(Eq, @debug.Debug)
pub(all) struct V1PlanCompletenessResult {
  ok : Bool
  verdict : EvidenceVerdict
  min_set_count : Int
  plan_count : Int
  missing_ids : Array[String]
  extra_ids : Array[String]
  reasons : Array[String]
}

///|
/// Verify `Q14-03`: reject any release plan omitting even 1 identifier from
/// `min_req_ids` (`Q14-03[plan-missing-req-id]`); accept exact set or superset.
/// Governed by `@proofs.q14_plan_completeness_admissible`.
pub fn check_v1_release_plan_completeness(
  min_req_ids : Array[String],
  plan_req_ids : Array[String],
) -> V1PlanCompletenessResult {
  let reasons : Array[String] = []
  let min_map : Map[String, Bool] = Map([])
  for id in min_req_ids {
    let t = id.trim().to_owned()
    if t != "" {
      if min_map.contains(t) {
        reasons.push(
          "Q14-03[duplicate-plan-req-id]: duplicate minimum requirement ID '" +
          t +
          "'",
        )
      }
      min_map[t] = true
    }
  }
  let plan_map : Map[String, Bool] = Map([])
  for id in plan_req_ids {
    let t = id.trim().to_owned()
    if t != "" {
      if plan_map.contains(t) {
        reasons.push(
          "Q14-03[duplicate-plan-req-id]: release plan contains duplicate requirement ID '" +
          t +
          "'",
        )
      }
      plan_map[t] = true
    }
  }
  let missing_raw : Array[String] = []
  for id in min_req_ids {
    let t = id.trim().to_owned()
    if t != "" && !plan_map.contains(t) {
      q14_push_unique(missing_raw, t)
    }
  }
  let extra_raw : Array[String] = []
  for id in plan_req_ids {
    let t = id.trim().to_owned()
    if t != "" && !min_map.contains(t) {
      q14_push_unique(extra_raw, t)
    }
  }
  let missing_ids = @ev.sort_strings_lex(missing_raw, dedup=true)
  let extra_ids = @ev.sort_strings_lex(extra_raw, dedup=true)
  if min_req_ids.is_empty() {
    reasons.push(
      "Q14-03[plan-missing-req-id]: minimum requirement set is empty",
    )
  } else if min_req_ids.length() != V1_CANONICAL_MIN_REQ_SET_COUNT {
    reasons.push(
      "Q14-01[min-req-set-count-mismatch]: release plan completeness requires canonical " +
      V1_CANONICAL_MIN_REQ_SET_COUNT.to_string() +
      " minimum requirement IDs, got " +
      min_req_ids.length().to_string(),
    )
  }
  if !missing_ids.is_empty() {
    reasons.push(
      "Q14-03[plan-missing-req-id]: release plan omits " +
      missing_ids.length().to_string() +
      " minimum requirement ID(s): " +
      missing_ids.join(", "),
    )
  }
  let ok = @proofs.q14_plan_completeness_admissible(
      min_req_ids.length(),
      missing_ids.length(),
    ) &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    min_set_count: min_req_ids.length(),
    plan_count: plan_map.length(),
    missing_ids,
    extra_ids,
    reasons,
  }
}

///|
/// One submitted check receipt for a minimum requirement ID (`Q14-04`, `Q14-05`).
#derive(Eq, @debug.Debug)
pub(all) struct V1RequirementReceiptSubmission {
  expected_req_id : String
  receipt_bytes : Bytes
  expected_envelope_sha256 : String
  path_id : String
  disabled : Bool
  stubbed : Bool
  omitted_from_active : Bool
}

///|
/// One release verification/build path record for standalone `Q14-05` tallying.
#derive(Eq, @debug.Debug)
pub(all) struct V1ReleasePathRecord {
  path_id : String
  obligations : Array[String]
  disabled : Bool
  stubbed : Bool
  omitted_from_active : Bool
  receipt_bytes : Bytes?
  expected_envelope_sha256 : String
}

///|
/// Result of `Q14-05` release path credit tallying.
#derive(Eq, @debug.Debug)
pub(all) struct V1PathCreditResult {
  ok : Bool
  verdict : EvidenceVerdict
  credited_obligations : Array[String]
  unsatisfied_obligations : Array[String]
  rejected_disabled_paths : Array[String]
  reasons : Array[String]
}

///|
/// Evaluate `Q14-05`: award ZERO discharge credit to any path flagged
/// `disabled`, `stubbed`, or `omitted_from_active` (either in path config or
/// receipt extensions), while crediting enabled verified paths on the current
/// clean tree normally. Governed by `@proofs.q14_path_credit_admissible`.
pub fn evaluate_v1_release_path_credits(
  paths : Array[V1ReleasePathRecord],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
) -> V1PathCreditResult {
  let reasons : Array[String] = []
  let credited_raw : Array[String] = []
  let unsatisfied_raw : Array[String] = []
  let rejected_disabled_paths : Array[String] = []
  let tree_valid = t08_is_valid_tree_oid(expected_tree_oid)
  let tc_valid = t08_is_valid_toolchain_digest(expected_toolchain_digest)
  if !tree_valid {
    reasons.push(
      "Q14-05[invalid-tree-oid]: out-of-band expected_tree_oid is malformed",
    )
  }
  if live_dirty_count != 0 {
    reasons.push(
      "Q14-05[dirty-tree]: release path credit requires dirty_count == 0, got " +
      live_dirty_count.to_string(),
    )
  }
  if !tc_valid {
    reasons.push(
      "Q14-05[invalid-toolchain-digest]: out-of-band expected_toolchain_digest is malformed",
    )
  }
  if paths.is_empty() {
    reasons.push("Q14-05[empty-paths]: zero release paths supplied")
  }
  let seen_path_ids : Map[String, Bool] = Map([])
  let blocked_obligations : Map[String, Bool] = Map([])
  for p in paths {
    if p.path_id.trim().to_owned() == "" {
      reasons.push("Q14-05[duplicate-path-id]: release path has empty path_id")
    } else if seen_path_ids.contains(p.path_id) {
      reasons.push(
        "Q14-05[duplicate-path-id]: duplicate release path_id '" +
        p.path_id +
        "'",
      )
    } else {
      seen_path_ids[p.path_id] = true
    }
    let mut receipt_verified = false
    let mut verdict_passing = false
    let mut on_current_clean_tree = false
    let mut receipt_row = ""
    let mut ext_dis = false
    let mut ext_stub = false
    let mut ext_omit = false
    match p.receipt_bytes {
      None => ()
      Some(raw) => {
        let env_sha = q14_normalize_sha256(p.expected_envelope_sha256)
        if @ev.is_raw_sha256_hex(env_sha) {
          match
            gate_verifier.ingest_receipt_bytes(
              raw,
              attachment_store~,
              expected_envelope_sha256=env_sha,
              read_store~,
            ) {
            Ok(vr) => {
              let r = vr.receipt()
              receipt_row = r.row()
              let (ed, es, eo) = q14_receipt_marks_path_disabled(r)
              ext_dis = ed
              ext_stub = es
              ext_omit = eo
              let reads_ok = q14_reads_valid_nonempty(r.reads())
              let tool_ok = !q14_is_generic_dummy_token(r.backend()) &&
                !q14_is_generic_dummy_token(r.method_name()) &&
                !q14_is_generic_dummy_token(r.provenance().tool) &&
                r.provenance().command.length() > 0 &&
                r.provenance().exit_code == 0
              if !reads_ok || !tool_ok {
                reasons.push(
                  "Q14-04[unbound-obligation-receipt]: path '" +
                  p.path_id +
                  "' receipt lacks non-empty hashed reads or bound non-generic backend/method/tool",
                )
              } else if r.kind() != @ev.RunOpen {
                receipt_verified = true
                verdict_passing = r.result() == @ev.Passed ||
                  r.result() == @ev.Proved
                on_current_clean_tree = tree_valid &&
                  tc_valid &&
                  live_dirty_count == 0 &&
                  r.tree() == expected_tree_oid &&
                  r.dirty_count() == 0 &&
                  r.toolchain_digest() == expected_toolchain_digest
              }
            }
            Err(e) =>
              reasons.push(
                "Q14-05[unverified-path-receipt]: path '" +
                p.path_id +
                "' receipt rejected by GateVerifier: " +
                @debug.to_string(e),
              )
          }
        }
      }
    }
    let eff_dis = p.disabled || ext_dis
    let eff_stub = p.stubbed || ext_stub
    let eff_omit = p.omitted_from_active || ext_omit
    let credited = @proofs.q14_path_credit_admissible(
      eff_dis, eff_stub, eff_omit, receipt_verified, verdict_passing, on_current_clean_tree,
    )
    if credited {
      for ob in p.obligations {
        if receipt_row == ob {
          q14_push_unique(credited_raw, ob)
        } else {
          q14_push_unique(unsatisfied_raw, ob)
          reasons.push(
            "Q14-05[path-receipt-row-mismatch]: path '" +
            p.path_id +
            "' receipt row '" +
            receipt_row +
            "' does not match claimed obligation '" +
            ob +
            "'",
          )
        }
      }
    } else {
      if eff_dis || eff_stub || eff_omit {
        q14_push_unique(rejected_disabled_paths, p.path_id)
        reasons.push(
          "Q14-05[disabled-path-credit-refused]: path '" +
          p.path_id +
          "' is disabled/stubbed/omitted and receives zero discharge credit (Q14-05[disabled-path-no-credit])",
        )
      } else {
        reasons.push(
          "Q14-05[unverified-path-receipt]: path '" +
          p.path_id +
          "' lacks a verified passing receipt on the current clean tree",
        )
      }
      for ob in p.obligations {
        q14_push_unique(unsatisfied_raw, ob)
        if eff_dis || eff_stub || eff_omit {
          blocked_obligations[ob] = true
        }
      }
    }
  }
  let filtered_credited : Array[String] = []
  for ob in credited_raw {
    if !blocked_obligations.contains(ob) {
      filtered_credited.push(ob)
    }
  }
  let credited_obligations = @ev.sort_strings_lex(filtered_credited, dedup=true)
  let unsatisfied_obligations = @ev.sort_strings_lex(unsatisfied_raw, dedup=true)
  let ok = !paths.is_empty() &&
    rejected_disabled_paths.is_empty() &&
    unsatisfied_obligations.is_empty() &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    credited_obligations,
    unsatisfied_obligations,
    rejected_disabled_paths,
    reasons,
  }
}

///|
/// End-to-end v1.0.0 Freeze Gate result (`Q14-01`..`Q14-05`).
#derive(Eq, @debug.Debug)
pub(all) struct V1FreezeGateResult {
  ok : Bool
  verdict : EvidenceVerdict
  min_set_check : V1MinReqSetCheckResult
  plan_check : V1PlanCompletenessResult
  verified_passed_ids : Array[String]
  missing_or_failed_ids : Array[String]
  disabled_path_ids : Array[String]
  reasons : Array[String]
}

///|
/// Full Silverfire v1.0.0 Freeze Gate (`Q14-01`..`Q14-05`):
/// 1. `Q14-01` + `Q14-02`: Verify minimum requirement set file + `GateVerifier`-verified
///    run-open receipt against out-of-band council-approved digest.
/// 2. `Q14-03`: Verify release plan includes every ID in the minimum set.
/// 3. `Q14-04` + `Q14-05`: Verify every ID in the minimum set has an active (non-disabled,
///    non-stubbed, non-omitted) `GateVerifier`-verified `passed`/`proved` `ReceiptV2` on
///    the exact out-of-band `expected_tree_oid` with `dirty_count == 0` and real
///    `expected_toolchain_digest`.
/// Governed by `@proofs.q14_min_set_digest_admissible`,
/// `@proofs.q14_plan_completeness_admissible`, `@proofs.q14_path_credit_admissible`,
/// and `@proofs.q14_receipts_on_tree_admissible`.
pub fn evaluate_v1_freeze_gate(
  min_set_bytes : Bytes?,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  expected_min_set_sha256 : String,
  plan_req_ids : Array[String],
  receipt_submissions : Array[V1RequirementReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
  committed_git_min_set_bytes? : Bytes? = None,
  require_committed_git_object? : Bool = false,
  disabled_req_paths? : Map[String, String] = Map([]),
  stubbed_req_paths? : Map[String, String] = Map([]),
  omitted_req_paths? : Map[String, String] = Map([]),
) -> V1FreezeGateResult {
  let reasons : Array[String] = []
  let min_set_check = verify_v1_min_requirement_set(
    min_set_bytes,
    run_open_receipt_bytes,
    expected_run_open_envelope_sha256,
    expected_min_set_sha256,
    gate_verifier,
    attachment_store,
    read_store~,
    expected_tree_oid~,
    expected_toolchain_digest~,
    committed_git_min_set_bytes~,
    require_committed_git_object~,
  )
  for r in min_set_check.reasons {
    q14_push_unique(reasons, r)
  }

  let plan_check = check_v1_release_plan_completeness(
    min_set_check.req_ids,
    plan_req_ids,
  )
  for r in plan_check.reasons {
    q14_push_unique(reasons, r)
  }

  let tree_valid = t08_is_valid_tree_oid(expected_tree_oid)
  let tc_valid = t08_is_valid_toolchain_digest(expected_toolchain_digest)
  if !tree_valid {
    reasons.push(
      "Q14-04[missing-passed-receipt]: out-of-band expected_tree_oid is malformed",
    )
  }
  if live_dirty_count != 0 {
    reasons.push(
      "Q14-04[missing-passed-receipt]: live git workspace has dirty_count=" +
      live_dirty_count.to_string() +
      " (freeze requires 0)",
    )
  }
  if !tc_valid {
    reasons.push(
      "Q14-04[missing-passed-receipt]: out-of-band expected_toolchain_digest is malformed",
    )
  }

  let passed_map : Map[String, Bool] = Map([])
  let seen_sub_rows : Map[String, Bool] = Map([])
  let disabled_path_ids : Array[String] = []
  let norm_ro_env = q14_normalize_sha256(expected_run_open_envelope_sha256)
  let ro_self_sha = min_set_check.run_open_receipt_sha256

  // Validate authoritative disabled/stubbed/omitted mappings fail-closed (W4-02 / Q14-05).
  let auth_disabled_maps : Array[(String, Map[String, String])] = [
    ("disabled", disabled_req_paths),
    ("stubbed", stubbed_req_paths),
    ("omitted", omitted_req_paths),
  ]
  for entry in auth_disabled_maps {
    let (kind_lbl, mp) = entry
    for kv in mp {
      let (rid, pid) = kv
      if rid.trim().to_owned() == "" || pid.trim().to_owned() == "" {
        reasons.push(
          "Q14-05[malformed-path-mapping]: authoritative " +
          kind_lbl +
          " mapping has empty path_id or req_id",
        )
      }
    }
  }

  let mut saw_q14_14_err = false
  let mut saw_q14_15_err = false

  for sub in receipt_submissions {
    let env_sha = q14_normalize_sha256(sub.expected_envelope_sha256)
    let mut receipt_verified = false
    let mut verdict_passing = false
    let mut on_current_clean_tree = false
    let mut row_id = sub.expected_req_id
    let mut ext_dis = false
    let mut ext_stub = false
    let mut ext_omit = false
    let mut auth_dis = sub.disabled ||
      disabled_req_paths.contains(sub.expected_req_id)
    let mut auth_stub = sub.stubbed ||
      stubbed_req_paths.contains(sub.expected_req_id)
    let mut auth_omit = sub.omitted_from_active ||
      omitted_req_paths.contains(sub.expected_req_id)
    let mut auth_path_label = sub.path_id
    if @ev.is_raw_sha256_hex(env_sha) {
      match
        gate_verifier.ingest_receipt_bytes(
          sub.receipt_bytes,
          attachment_store~,
          expected_envelope_sha256=env_sha,
          read_store~,
        ) {
        Ok(vr) => {
          let r = vr.receipt()
          let (ed, es, eo) = q14_receipt_marks_path_disabled(r)
          ext_dis = ed
          ext_stub = es
          ext_omit = eo
          let row_matches = sub.expected_req_id != "" &&
            r.row() == sub.expected_req_id
          row_id = r.row()
          if disabled_req_paths.contains(row_id) {
            auth_dis = true
            let pid = disabled_req_paths.get(row_id).unwrap_or("")
            if pid != "" {
              auth_path_label = pid
            }
          }
          if stubbed_req_paths.contains(row_id) {
            auth_stub = true
            let pid = stubbed_req_paths.get(row_id).unwrap_or("")
            if pid != "" {
              auth_path_label = pid
            }
          }
          if omitted_req_paths.contains(row_id) {
            auth_omit = true
            let pid = omitted_req_paths.get(row_id).unwrap_or("")
            if pid != "" {
              auth_path_label = pid
            }
          }
          if !row_matches {
            reasons.push(
              "Q14-04[missing-passed-receipt]: receipt row '" +
              r.row() +
              "' does not match claimed requirement '" +
              sub.expected_req_id +
              "' (no cross-row borrowing)",
            )
          } else if r.kind() == @ev.RunOpen {
            reasons.push(
              "Q14-04[unbound-obligation-receipt]: run-open receipt cannot discharge obligation '" +
              row_id +
              "'",
            )
          } else {
            // W4-02: Enforce non-empty hashed reads, non-generic backend/method/tool,
            // run-open linkage, and subject/check metadata binding.
            let mut binding_ok = true
            if !q14_reads_valid_nonempty(r.reads()) {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' has empty or unhashed reads",
              )
            }
            if q14_is_generic_dummy_token(r.backend()) ||
              q14_is_generic_dummy_token(r.method_name()) ||
              q14_is_generic_dummy_token(r.provenance().tool) ||
              r.provenance().command.is_empty() {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' uses generic/dummy backend='" +
                r.backend() +
                "' method='" +
                r.method_name() +
                "' tool='" +
                r.provenance().tool +
                "'",
              )
            }
            let ro_ext = q14_ext_string(r, "x-v1.run-open-envelope")
              .unwrap_or("")
              .trim()
              .to_owned()
            let ro_ext_norm = if ro_ext != "" {
              q14_normalize_sha256(ro_ext)
            } else {
              ""
            }
            let ro_ext_matches = ro_ext_norm != "" && ro_ext_norm == norm_ro_env
            let parent_matches = r
              .parent_digests()
              .iter()
              .any(fn(d) {
                let nd = q14_normalize_sha256(d)
                nd == norm_ro_env || (ro_self_sha != "" && nd == ro_self_sha)
              })
            if ro_self_sha == "" ||
              (ro_ext != "" && !ro_ext_matches) ||
              (!ro_ext_matches && !parent_matches) {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' is not linked to the verified run-open receipt via x-v1.run-open-envelope or parent_digests",
              )
            }
            let check_subj = q14_ext_string(r, "x-v1.check-subject")
              .unwrap_or("")
              .trim()
              .to_owned()
            let check_cmd = q14_ext_string(r, "x-v1.check-command")
              .unwrap_or("")
              .trim()
              .to_owned()
            let cmd0 = if !r.provenance().command.is_empty() {
              r.provenance().command[0].trim().to_owned()
            } else {
              ""
            }
            let cmd_matches = check_cmd != "" &&
              (
                check_cmd.contains(r.provenance().tool) ||
                (cmd0 != "" && check_cmd.contains(cmd0))
              )
            if check_subj == "" ||
              q14_is_generic_dummy_token(check_subj) ||
              !cmd_matches {
              binding_ok = false
              reasons.push(
                "Q14-04[unbound-obligation-receipt]: receipt for '" +
                row_id +
                "' lacks bound x-v1.check-subject / x-v1.check-command metadata",
              )
            }
            // W4-02: Explicit frozen-build verification for Q14-14 and Q14-15
            if row_id == "Q14-14" {
              let pkg_ok = q14_ext_string(r, "x-build.package") ==
                Some("libs/silverfire_mt")
              let frz_ok = q14_ext_string(r, "x-build.frozen") == Some("true")
              let mod_ok = q14_reads_contain_path(
                r.reads(),
                "libs/silverfire_mt/moon.mod",
              )
              if r.method_name() != "frozen-build" ||
                !pkg_ok ||
                !frz_ok ||
                !mod_ok ||
                r.result() != @ev.Passed ||
                r.provenance().exit_code != 0 {
                binding_ok = false
                saw_q14_14_err = true
                reasons.push(
                  "Q14-14[missing-silverfire-mt-frozen-receipt]: Q14-14 requires verified frozen-build receipt for libs/silverfire_mt with x-build.frozen=true, libs/silverfire_mt/moon.mod in reads, result=='passed', and exit_code==0",
                )
              }
            } else if row_id == "Q14-15" {
              let pkg_ok = q14_ext_string(r, "x-build.package") ==
                Some("libs/silverfire_mt_web")
              let frz_ok = q14_ext_string(r, "x-build.frozen") == Some("true")
              let mod_ok = q14_reads_contain_path(
                r.reads(),
                "libs/silverfire_mt_web/moon.mod",
              )
              if r.method_name() != "frozen-build" ||
                !pkg_ok ||
                !frz_ok ||
                !mod_ok ||
                r.result() != @ev.Passed ||
                r.provenance().exit_code != 0 {
                binding_ok = false
                saw_q14_15_err = true
                reasons.push(
                  "Q14-15[missing-silverfire-mt-web-frozen-receipt]: Q14-15 requires verified frozen-build receipt for libs/silverfire_mt_web with x-build.frozen=true, libs/silverfire_mt_web/moon.mod in reads, result=='passed', and exit_code==0",
                )
              }
            }
            if binding_ok {
              receipt_verified = true
              verdict_passing = (
                  r.result() == @ev.Passed || r.result() == @ev.Proved
                ) &&
                r.provenance().exit_code == 0
              on_current_clean_tree = tree_valid &&
                tc_valid &&
                live_dirty_count == 0 &&
                r.tree() == expected_tree_oid &&
                r.dirty_count() == 0 &&
                r.toolchain_digest() == expected_toolchain_digest
            }
          }
        }
        Err(e) =>
          reasons.push(
            "Q14-04[missing-passed-receipt]: GateVerifier rejected receipt for '" +
            sub.expected_req_id +
            "': " +
            @debug.to_string(e),
          )
      }
    } else {
      reasons.push(
        "Q14-04[missing-passed-receipt]: missing or malformed out-of-band envelope digest for '" +
        sub.expected_req_id +
        "'",
      )
    }

    let eff_dis = auth_dis || ext_dis
    let eff_stub = auth_stub || ext_stub
    let eff_omit = auth_omit || ext_omit
    let credit = @proofs.q14_path_credit_admissible(
      eff_dis, eff_stub, eff_omit, receipt_verified, verdict_passing, on_current_clean_tree,
    )
    if eff_dis || eff_stub || eff_omit {
      let label = if auth_path_label != "" { auth_path_label } else { row_id }
      q14_push_unique(disabled_path_ids, label)
      reasons.push(
        "Q14-05[disabled-path-credit-refused]: disabled/stubbed/omitted path '" +
        label +
        "' for requirement '" +
        row_id +
        "' awarded zero discharge credit (Q14-05[disabled-path-no-credit])",
      )
    }
    if row_id != "" {
      if seen_sub_rows.contains(row_id) {
        reasons.push(
          "Q14-04[duplicate-req-receipt]: duplicate receipt submission for requirement '" +
          row_id +
          "'",
        )
        passed_map.remove(row_id)
      } else {
        seen_sub_rows[row_id] = true
        if credit {
          passed_map[row_id] = true
        }
      }
    }
  }

  // Ensure any authoritative disabled/stubbed/omitted requirement ID is stripped from credit
  // even if not matched by a submission.
  for entry in auth_disabled_maps {
    let (_, mp) = entry
    for kv in mp {
      let (rid, pid) = kv
      let r_clean = rid.trim().to_owned()
      let p_clean = pid.trim().to_owned()
      if r_clean != "" && p_clean != "" {
        passed_map.remove(r_clean)
        q14_push_unique(disabled_path_ids, p_clean)
        if !seen_sub_rows.contains(r_clean) {
          reasons.push(
            "Q14-05[disabled-path-credit-refused]: authoritative disabled/stubbed/omitted path '" +
            p_clean +
            "' blocks credit for requirement '" +
            r_clean +
            "' (Q14-05[disabled-path-no-credit])",
          )
        }
      }
    }
  }

  if min_set_check.req_ids.contains("Q14-14") &&
    !passed_map.contains("Q14-14") &&
    !saw_q14_14_err {
    reasons.push(
      "Q14-14[missing-silverfire-mt-frozen-receipt]: missing verified libs/silverfire_mt --frozen build receipt",
    )
  }
  if min_set_check.req_ids.contains("Q14-15") &&
    !passed_map.contains("Q14-15") &&
    !saw_q14_15_err {
    reasons.push(
      "Q14-15[missing-silverfire-mt-web-frozen-receipt]: missing verified libs/silverfire_mt_web --frozen build receipt",
    )
  }

  let verified_raw : Array[String] = []
  let missing_raw : Array[String] = []
  for id in min_set_check.req_ids {
    if passed_map.contains(id) {
      verified_raw.push(id)
    } else {
      missing_raw.push(id)
    }
  }
  let verified_passed_ids = @ev.sort_strings_lex(verified_raw, dedup=true)
  let missing_or_failed_ids = @ev.sort_strings_lex(missing_raw, dedup=true)
  if !missing_or_failed_ids.is_empty() {
    reasons.push(
      "Q14-04[missing-passed-receipt]: " +
      missing_or_failed_ids.length().to_string() +
      " minimum requirement ID(s) lack a verified passed/proved receipt on current clean tree '" +
      expected_tree_oid +
      "': " +
      missing_or_failed_ids.join(", "),
    )
  }

  let receipts_ok = @proofs.q14_receipts_on_tree_admissible(
    min_set_check.req_ids.length(),
    verified_passed_ids.length(),
    missing_or_failed_ids.length(),
    live_dirty_count,
    tree_valid,
    tc_valid,
  )
  let ok = min_set_check.ok &&
    plan_check.ok &&
    receipts_ok &&
    disabled_path_ids.is_empty() &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    min_set_check,
    plan_check,
    verified_passed_ids,
    missing_or_failed_ids,
    disabled_path_ids,
    reasons,
  }
}

///|
/// One workspace module node for transitive dependency-closure inspection
/// (`Q14-11`, `Q14-08`, `Q14-10`).
#derive(Eq, @debug.Debug)
pub(all) struct V1ModuleGraphNode {
  rel_dir : String
  module_name : String
  moon_mod_content : String
  moon_work_content : String
  moon_pkg_contents : Array[String]
}

///|
/// Result of the `Q14-11` core zero-crypto transitive dependency closure check.
#derive(Eq, @debug.Debug)
pub(all) struct V1CoreClosureResult {
  ok : Bool
  verdict : EvidenceVerdict
  checked_core_modules : Array[String]
  crypto_edges : Array[String]
  cardano_edges : Array[String]
  reasons : Array[String]
}

///|
/// Parse either `moon.mod` DSL or `moon.mod.json` manifest content and return
/// `(module_name, dep_names_and_paths, parse_ok)`.
fn q14_parse_mod_or_json_manifest(
  rel_dir : String,
  content : String,
) -> (String, Array[String], Bool) {
  let trimmed = content.trim().to_owned()
  if trimmed == "" {
    return ("", [], false)
  }
  if trimmed.has_prefix("{") {
    let parsed = @json.parse(trimmed) catch {
      _ => return ("", [], false)
    }
    match parsed {
      Object(obj) => {
        let name = match obj.get("name") {
          Some(String(s)) => s.trim().to_owned()
          _ => ""
        }
        if name == "" {
          return ("", [], false)
        }
        let deps : Array[String] = []
        match obj.get("deps") {
          Some(Object(dep_map)) =>
            for kv in dep_map {
              let (dep_name, dep_val) = kv
              let clean_dep = dep_name.trim().to_owned()
              if clean_dep != "" {
                q14_push_unique(deps, clean_dep)
              }
              match dep_val {
                Object(dv) =>
                  match dv.get("path") {
                    Some(String(rel_p)) => {
                      let resolved = pkg_resolve_rel_dir(
                        rel_dir,
                        rel_p.trim().to_owned(),
                      )
                      if resolved != "" && resolved != rel_dir {
                        q14_push_unique(deps, resolved)
                      }
                    }
                    _ => ()
                  }
                _ => ()
              }
            }
          _ => ()
        }
        (name, deps, true)
      }
      _ => ("", [], false)
    }
  } else {
    let sum = parse_moon_mod_manifest(rel_dir, content)
    let name = sum.name.trim().to_owned()
    if name == "" {
      return ("", [], false)
    }
    (name, sum.imports, true)
  }
}

///|
/// Explicit non-crypto allowlist of compiler-bundled / vendored MoonBit standard
/// packages (`W4-03`). Arbitrary `hoskinson/*` or unknown local path dependencies
/// are NEVER allowlisted and must resolve cleanly in the workspace graph.
fn q14_is_allowed_stdlib_dep(dep : String) -> Bool {
  dep == "moonbitlang/core" ||
  dep.has_prefix("moonbitlang/core/") ||
  dep == "moonbitlang/x" ||
  dep.has_prefix("moonbitlang/x/") ||
  dep == "moonbitlang/async" ||
  dep.has_prefix("moonbitlang/async/")
}

///|
fn q14_extract_node_edges(
  node : V1ModuleGraphNode,
  dir_to_mod : Map[String, String],
) -> Array[String] {
  let edges : Array[String] = []
  let (_, mod_deps, _) = q14_parse_mod_or_json_manifest(
    node.rel_dir,
    node.moon_mod_content,
  )
  for imp in mod_deps {
    if imp != "" {
      match dir_to_mod.get(imp) {
        Some(mname) => q14_push_unique(edges, mname)
        None => q14_push_unique(edges, imp)
      }
    }
  }
  for pkg_txt in node.moon_pkg_contents {
    for imp in parse_moon_pkg_imports(pkg_txt) {
      if imp != "" {
        q14_push_unique(edges, imp)
      }
    }
  }
  for mem in parse_moon_work_members(node.moon_work_content) {
    if mem == "" || mem == "." {
      continue
    }
    let resolved_dir = pkg_resolve_rel_dir(node.rel_dir, mem)
    if resolved_dir != "" && resolved_dir != node.rel_dir {
      match dir_to_mod.get(resolved_dir) {
        Some(mname) => q14_push_unique(edges, mname)
        None => q14_push_unique(edges, resolved_dir)
      }
    }
  }
  edges
}

///|
fn q14_normalize_import_to_module(
  imp : String,
  known_mods : Array[String],
) -> String {
  for m in known_mods {
    if pkg_matches_module_or_subpkg(imp, m) {
      return m
    }
  }
  imp
}

///|
/// Walk the full transitive MoonBit dependency graph (`moon.mod` / `moon.mod.json`
/// + `moon.work` + `moon.pkg` imports) of ALL 10 mandatory core roots plus any
/// additional roots in `core_root_dirs` (`Q14-11`, `W4-03`).
/// - Fails closed (`Q14-11[missing-required-core-root]`) if ANY of the 10
///   mandatory core roots (`default_v1_shipped_core_dirs()`) is omitted.
/// - Fails closed (`Q14-11[unreadable-core-module]`) if ANY core root or reached
///   module is missing or has an empty/invalid manifest.
/// - Fails closed (`Q14-11[unresolved-core-dependency]`) if ANY non-stdlib
///   transitive dependency is missing from the workspace graph or maps
///   ambiguously to multiple directories (NEVER treats missing deps as leaves!).
/// - Rejects any direct or transitive edge to any `crypto*` or `cardano*`
///   package with `Q14-11[core-crypto-edge]`.
/// Governed by `@proofs.q14_core_closure_admissible`.
pub fn check_v1_core_zero_crypto_closure(
  core_root_dirs : Array[String],
  workspace_nodes : Array[V1ModuleGraphNode],
) -> V1CoreClosureResult {
  let reasons : Array[String] = []
  let checked_core_modules : Array[String] = []
  let crypto_edges : Array[String] = []
  let cardano_edges : Array[String] = []
  let mut unresolved_count = 0

  // W4-03: Unconditionally verify ALL 10 mandatory shipped core roots are present.
  let required_roots = default_v1_shipped_core_dirs()
  for req_root in required_roots {
    if !core_root_dirs.contains(req_root) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[missing-required-core-root]: required shipped core root '" +
        req_root +
        "' omitted from core closure check",
      )
    }
  }

  let dir_to_mod : Map[String, String] = Map([])
  let mod_to_dirs : Map[String, Array[String]] = Map([])
  let known_mod_set : Map[String, Bool] = Map([])
  let invalid_dirs : Map[String, Bool] = Map([])
  let invalid_mods : Map[String, Bool] = Map([])
  let known_mods : Array[String] = []

  for n in workspace_nodes {
    let (parsed_name, _, manifest_ok) = q14_parse_mod_or_json_manifest(
      n.rel_dir,
      n.moon_mod_content,
    )
    let mname = if parsed_name != "" {
      parsed_name
    } else if n.module_name.trim().to_owned() != "" {
      n.module_name.trim().to_owned()
    } else {
      ""
    }
    if dir_to_mod.contains(n.rel_dir) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[duplicate-module-node]: duplicate workspace module directory '" +
        n.rel_dir +
        "'",
      )
      continue
    }
    if !manifest_ok || mname == "" {
      invalid_dirs[n.rel_dir] = true
      if mname != "" {
        dir_to_mod[n.rel_dir] = mname
        invalid_mods[mname] = true
      }
      continue
    }
    dir_to_mod[n.rel_dir] = mname
    known_mod_set[mname] = true
    q14_push_unique(known_mods, mname)
    let existing = mod_to_dirs.get(mname).unwrap_or([])
    existing.push(n.rel_dir)
    mod_to_dirs[mname] = existing
  }

  let ambiguous_mods : Map[String, Bool] = Map([])
  for kv in mod_to_dirs {
    let (mname, dirs) = kv
    if dirs.length() > 1 {
      ambiguous_mods[mname] = true
    }
  }

  let adj : Map[String, Array[String]] = Map([])
  for n in workspace_nodes {
    if invalid_dirs.contains(n.rel_dir) {
      continue
    }
    let mname = dir_to_mod.get(n.rel_dir).unwrap_or(n.rel_dir)
    if ambiguous_mods.contains(mname) {
      continue
    }
    let raw_edges = q14_extract_node_edges(n, dir_to_mod)
    let mapped : Array[String] = []
    for e in raw_edges {
      let target = q14_normalize_import_to_module(e, known_mods)
      if target != mname && target != "" {
        q14_push_unique(mapped, target)
      }
    }
    adj[mname] = mapped
  }

  let seen_roots : Map[String, Bool] = Map([])
  for root_dir in core_root_dirs {
    if seen_roots.contains(root_dir) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[duplicate-module-node]: duplicate core root directory '" +
        root_dir +
        "'",
      )
      continue
    }
    seen_roots[root_dir] = true
    if invalid_dirs.contains(root_dir) {
      unresolved_count = unresolved_count + 1
      reasons.push(
        "Q14-11[unreadable-core-module]: core module directory '" +
        root_dir +
        "' has unreadable or invalid moon.mod/moon.mod.json manifest",
      )
      continue
    }
    match dir_to_mod.get(root_dir) {
      None => {
        unresolved_count = unresolved_count + 1
        reasons.push(
          "Q14-11[unreadable-core-module]: core module directory '" +
          root_dir +
          "' is missing from workspace manifest scan",
        )
      }
      Some(root_mod) => {
        if ambiguous_mods.contains(root_mod) {
          unresolved_count = unresolved_count + 1
          let dirs = mod_to_dirs.get(root_mod).unwrap_or([])
          reasons.push(
            "Q14-11[unresolved-core-dependency]: ambiguous core module name '" +
            root_mod +
            "' maps to multiple directories: " +
            dirs.join(", "),
          )
          continue
        }
        q14_push_unique(checked_core_modules, root_mod)
        let visited : Map[String, Bool] = Map([])
        let queue : Array[(String, String)] = [(root_mod, root_mod)]
        visited[root_mod] = true
        let mut head = 0
        while head < queue.length() {
          let (cur, path) = queue[head]
          head = head + 1
          let deps = adj.get(cur).unwrap_or([])
          for dep in deps {
            let edge_path = path + " -> " + dep
            if pkg_looks_like_crypto_dep(dep) {
              q14_push_unique(crypto_edges, edge_path)
              q14_push_unique(
                reasons,
                "Q14-11[core-crypto-edge]: forbidden crypto edge: " + edge_path,
              )
            }
            if pkg_looks_like_cardano_dep(dep) {
              q14_push_unique(cardano_edges, edge_path)
              q14_push_unique(
                reasons,
                "Q14-11[core-crypto-edge]: forbidden cardano edge: " + edge_path,
              )
            }
            if q14_is_allowed_stdlib_dep(dep) {
              if known_mod_set.contains(dep) && !visited.contains(dep) {
                visited[dep] = true
                queue.push((dep, edge_path))
              }
              continue
            }
            if ambiguous_mods.contains(dep) {
              unresolved_count = unresolved_count + 1
              let dirs = mod_to_dirs.get(dep).unwrap_or([])
              q14_push_unique(
                reasons,
                "Q14-11[unresolved-core-dependency]: ambiguous dependency '" +
                dep +
                "' on path " +
                edge_path +
                " (directories: " +
                dirs.join(", ") +
                ")",
              )
              continue
            }
            if invalid_mods.contains(dep) || invalid_dirs.contains(dep) {
              unresolved_count = unresolved_count + 1
              q14_push_unique(
                reasons,
                "Q14-11[unreadable-core-module]: unreadable or invalid manifest for dependency '" +
                dep +
                "' on path " +
                edge_path,
              )
              continue
            }
            if !known_mod_set.contains(dep) {
              unresolved_count = unresolved_count + 1
              q14_push_unique(
                reasons,
                "Q14-11[unresolved-core-dependency]: unresolved or missing dependency '" +
                dep +
                "' on path " +
                edge_path,
              )
              continue
            }
            if !visited.contains(dep) {
              visited[dep] = true
              queue.push((dep, edge_path))
            }
          }
        }
      }
    }
  }

  let ok = @proofs.q14_core_closure_admissible(
      checked_core_modules.length(),
      crypto_edges.length(),
      cardano_edges.length(),
      unresolved_count,
    ) &&
    checked_core_modules.length() == core_root_dirs.length() &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    checked_core_modules,
    crypto_edges,
    cardano_edges,
    reasons,
  }
}

///|
/// Outcome of executing one cacheless clean-install `moon build --frozen --deny-warn` (`Q14-06`).
#derive(Eq, @debug.Debug)
pub(all) struct V1CleanInstallTargetOutcome {
  target_dir : String
  copied_clean : Bool
  no_local_cache_copied : Bool
  frozen_build_ok : Bool
  network_fetch_count : Int
  detail : String
}

///|
/// Aggregated clean-install build gate result (`Q14-06`).
#derive(Eq, @debug.Debug)
pub(all) struct V1CleanInstallGateResult {
  ok : Bool
  verdict : EvidenceVerdict
  targets_checked : Int
  failed_targets : Array[String]
  reasons : Array[String]
}

///|
/// Evaluate clean-install build outcomes (`Q14-06`), rejecting any target that
/// fails cacheless `moon build --frozen --deny-warn` or relies on local caches
/// with `Q14-06[clean-install-build-failed]`. Governed by `@proofs.q14_clean_install_admissible`.
pub fn evaluate_v1_clean_install_gate(
  outcomes : Array[V1CleanInstallTargetOutcome],
) -> V1CleanInstallGateResult {
  let reasons : Array[String] = []
  let failed_targets : Array[String] = []
  if outcomes.is_empty() {
    reasons.push(
      "Q14-06[clean-install-build-failed]: zero targets supplied for clean-install verification",
    )
  }
  for o in outcomes {
    let admissible = @proofs.q14_clean_install_admissible(
      o.copied_clean,
      o.no_local_cache_copied,
      o.frozen_build_ok,
      o.network_fetch_count,
    )
    if !admissible {
      q14_push_unique(failed_targets, o.target_dir)
      reasons.push(
        "Q14-06[clean-install-build-failed]: target '" +
        o.target_dir +
        "' failed clean-install frozen build: " +
        o.detail,
      )
    }
  }
  let ok = !outcomes.is_empty() && failed_targets.is_empty() && reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    targets_checked: outcomes.length(),
    failed_targets,
    reasons,
  }
}

///|
/// One submitted stage gate receipt (`Q14-07`, `Q14-08`).
#derive(Eq, @debug.Debug)
pub(all) struct V1StageReceiptSubmission {
  stage_id : String
  receipt_bytes : Bytes
  expected_envelope_sha256 : String
}

///|
/// Result of verifying the crypto domain-pack 6-stage wireup and chained gate receipts (`Q14-07`).
#derive(Eq, @debug.Debug)
pub(all) struct V1CryptoPackStagesResult {
  ok : Bool
  verdict : EvidenceVerdict
  pack_name : String
  declared_stages : Array[String]
  verified_stages : Array[String]
  missing_stages : Array[String]
  reasons : Array[String]
}

///|
fn q14_parse_pack_pipeline_stages(
  pack_json : String,
) -> Result[Array[(String, String)], String] {
  let j = @json.parse(pack_json, reject_duplicate_keys=true) catch {
    e => return Err("Q14-07[incomplete-stage-chain]: invalid JSON: " + e.to_string())
  }
  let root = match j {
    Object(m) => m
    _ =>
      return Err(
        "Q14-07[incomplete-stage-chain]: domain pack root must be JSON object",
      )
  }
  let arr = match root.get("pipeline_stages") {
    Some(Array(xs)) => xs
    _ =>
      return Err(
        "Q14-07[incomplete-stage-chain]: domain pack omits 'pipeline_stages' 6-stage wireup",
      )
  }
  let out : Array[(String, String)] = []
  let seen_stage_ids : Map[String, Bool] = Map([])
  for item in arr {
    let obj = match item {
      Object(m) => m
      _ =>
        return Err(
          "Q14-07[incomplete-stage-chain]: pipeline_stages entry must be object",
        )
    }
    let stage_id = match obj.get("stage_id") {
      Some(String(s)) => s.trim().to_owned()
      _ =>
        return Err(
          "Q14-07[incomplete-stage-chain]: pipeline_stages entry missing stage_id",
        )
    }
    if stage_id == "" || seen_stage_ids.contains(stage_id) {
      return Err(
        "Q14-07[duplicate-stage-id]: empty or duplicate pipeline_stages stage_id '" +
        stage_id +
        "'",
      )
    }
    seen_stage_ids[stage_id] = true
    let parent_stage = match obj.get("parent_stage") {
      Some(String(s)) => s.trim().to_owned()
      _ => ""
    }
    match obj.get("backend") {
      Some(String(bname)) =>
        match parse_registered_core_backend(bname.trim().to_owned()) {
          None =>
            return Err(
              "Q14-07[incomplete-stage-chain]: stage '" +
              stage_id +
              "' references unregistered core backend '" +
              bname +
              "'",
            )
          Some(bk) =>
            match obj.get("lattice_floor") {
              Some(String(fstr)) =>
                match parse_evidence_level(fstr.trim().to_owned()) {
                  None =>
                    return Err(
                      "Q14-07[incomplete-stage-chain]: stage '" +
                      stage_id +
                      "' has invalid lattice_floor '" +
                      fstr +
                      "'",
                    )
                  Some(fl) => {
                    let cap = core_backend_cap_level(bk, exhaustive=true)
                    if fl == L3 || fl.to_rank() > cap.to_rank() {
                      return Err(
                        "Q14-07[incomplete-stage-chain]: stage '" +
                        stage_id +
                        "' lattice_floor '" +
                        fstr +
                        "' exceeds backend cap or claims forbidden L3",
                      )
                    }
                  }
                }
              _ => ()
            }
        }
      _ => ()
    }
    let req = match obj.get("required") {
      Some(False) => false
      _ => true
    }
    if req {
      out.push((stage_id, parent_stage))
    }
  }
  Ok(out)
}

///|
fn q14_verify_stage_receipt_chain(
  required_stages : Array[String],
  diag_prefix : String,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  stage_receipts : Array[V1StageReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store : @ev.ReadStore?,
) -> (Array[String], Array[String], Bool, Array[String]) {
  let reasons : Array[String] = []
  let verified_stages : Array[String] = []
  let chain_receipts : Array[@ev.ReceiptV2] = []
  let stage_to_receipt : Map[String, @ev.ReceiptV2] = Map([])

  let tree_valid = t08_is_valid_tree_oid(expected_tree_oid)
  let tc_valid = t08_is_valid_toolchain_digest(expected_toolchain_digest)
  if !tree_valid || live_dirty_count != 0 || !tc_valid {
    reasons.push(
      diag_prefix +
      ": stage receipt verification requires valid tree, dirty_count == 0, and valid toolchain digest",
    )
  }

  let mut run_open_digest = ""
  match run_open_receipt_bytes {
    None =>
      reasons.push(diag_prefix + ": run-open root receipt is missing")
    Some(ro_raw) => {
      let env_sha = q14_normalize_sha256(expected_run_open_envelope_sha256)
      if !@ev.is_raw_sha256_hex(env_sha) {
        reasons.push(
          diag_prefix +
          ": out-of-band expected_run_open_envelope_sha256 is missing or invalid",
        )
      } else {
        match
          gate_verifier.ingest_receipt_bytes(
            ro_raw,
            attachment_store~,
            expected_envelope_sha256=env_sha,
            read_store~,
          ) {
          Err(e) =>
            reasons.push(
              diag_prefix +
              ": GateVerifier rejected run-open receipt: " +
              @debug.to_string(e),
            )
          Ok(vr) => {
            let r = vr.receipt()
            if r.kind() != @ev.RunOpen ||
              r.tree() != expected_tree_oid ||
              r.dirty_count() != 0 ||
              r.toolchain_digest() != expected_toolchain_digest {
              reasons.push(
                diag_prefix +
                ": run-open receipt kind/tree/dirty/toolchain binding failed",
              )
            } else {
              run_open_digest = r.receipt_sha256()
              chain_receipts.push(r)
            }
          }
        }
      }
    }
  }

  for sub in stage_receipts {
    let env_sha = q14_normalize_sha256(sub.expected_envelope_sha256)
    if !@ev.is_raw_sha256_hex(env_sha) {
      reasons.push(
        diag_prefix +
        ": missing out-of-band envelope digest for stage '" +
        sub.stage_id +
        "'",
      )
      continue
    }
    match
      gate_verifier.ingest_receipt_bytes(
        sub.receipt_bytes,
        attachment_store~,
        expected_envelope_sha256=env_sha,
        read_store~,
      ) {
      Err(e) =>
        reasons.push(
          diag_prefix +
          ": GateVerifier rejected stage '" +
          sub.stage_id +
          "' receipt: " +
          @debug.to_string(e),
        )
      Ok(vr) => {
        let r = vr.receipt()
        let ext_stage = q14_ext_string(r, "x-pipeline.stage").unwrap_or("")
        let stage_matches = ext_stage == sub.stage_id && ext_stage != ""
        let passed = r.result() == @ev.Passed || r.result() == @ev.Proved
        let bound = r.kind() == @ev.Gate &&
          r.tree() == expected_tree_oid &&
          r.dirty_count() == 0 &&
          r.toolchain_digest() == expected_toolchain_digest
        if !stage_matches {
          reasons.push(
            diag_prefix +
            ": receipt x-pipeline.stage '" +
            ext_stage +
            "' does not match stage '" +
            sub.stage_id +
            "'",
          )
        } else if !passed || !bound {
          reasons.push(
            diag_prefix +
            ": stage '" +
            sub.stage_id +
            "' gate receipt is not a passing Gate on the current clean tree",
          )
        } else if stage_to_receipt.contains(sub.stage_id) {
          reasons.push(
            diag_prefix +
            ": duplicate stage gate receipt submitted for '" +
            sub.stage_id +
            "'",
          )
        } else {
          stage_to_receipt[sub.stage_id] = r
          chain_receipts.push(r)
        }
      }
    }
  }

  // Verify linear parent-digest chain: run-open -> stage[0] -> stage[1] -> ...
  let missing_stages : Array[String] = []
  let mut expected_parent = run_open_digest
  let mut linear_ok = run_open_digest != ""
  for st in required_stages {
    match stage_to_receipt.get(st) {
      None => {
        missing_stages.push(st)
        linear_ok = false
        reasons.push(diag_prefix + ": missing verified gate receipt for '" + st + "'")
      }
      Some(r) => {
        if expected_parent == "" || !r.parent_digests().contains(expected_parent) {
          linear_ok = false
          reasons.push(
            diag_prefix +
            ": stage '" +
            st +
            "' parent_digests does not chain from predecessor '" +
            expected_parent +
            "'",
          )
        } else {
          verified_stages.push(st)
        }
        expected_parent = r.receipt_sha256()
      }
    }
  }

  let mut graph_ok = false
  if !chain_receipts.is_empty() && run_open_digest != "" {
    match @ev.verify_gate_chain(chain_receipts) {
      Ok(_) => graph_ok = true
      Err(e) =>
        reasons.push(
          diag_prefix +
          ": libs/evidence verify_gate_chain failed: " +
          @debug.to_string(e),
        )
    }
  }
  (verified_stages, missing_stages, linear_ok && graph_ok, reasons)
}

///|
/// Verify `Q14-07`: crypto domain pack declares all 6 pipeline stages (`stage-1`,
/// `stage-2`, `stage-3`, `stage-4a`, `stage-4b`, `stage-5`, `stage-6`) AND all 7
/// checkpoints carry verified chained `Gate` `ReceiptV2`s rooted at `run-open`.
/// Rejects omitted stages (such as `stage-4b` or `stage-6`) with
/// `Q14-07[incomplete-stage-chain]`. Governed by `@proofs.q14_crypto_pack_six_stages_admissible`.
pub fn check_v1_crypto_pack_six_stages(
  pack_json : String,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  stage_receipts : Array[V1StageReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
) -> V1CryptoPackStagesResult {
  let reasons : Array[String] = []
  let mut pack_name = ""
  let mut pack_valid = false
  match parse_and_validate_domain_pack_json(pack_json) {
    Ok(rec) => {
      pack_name = rec.pack_name
      pack_valid = true
    }
    Err(e) =>
      reasons.push("Q14-07[incomplete-stage-chain]: invalid domain pack: " + e)
  }

  let declared_stages : Array[String] = []
  let declared_parents : Map[String, String] = Map([])
  match q14_parse_pack_pipeline_stages(pack_json) {
    Ok(entries) =>
      for pair in entries {
        let (sid, parent) = pair
        q14_push_unique(declared_stages, sid)
        declared_parents[sid] = parent
      }
    Err(e) => reasons.push(e)
  }

  let expected_parent_map : Array[(String, String)] = [
    ("stage-1", "run-open"),
    ("stage-2", "stage-1"),
    ("stage-3", "stage-2"),
    ("stage-4a", "stage-3"),
    ("stage-4b", "stage-4a"),
    ("stage-5", "stage-4b"),
    ("stage-6", "stage-5"),
  ]
  for pair in expected_parent_map {
    let (sid, exp_p) = pair
    if !declared_stages.contains(sid) {
      reasons.push(
        "Q14-07[incomplete-stage-chain]: crypto pack omits pipeline stage '" +
        sid +
        "'",
      )
    } else if declared_parents.get(sid).unwrap_or("") != exp_p {
      reasons.push(
        "Q14-07[incomplete-stage-chain]: crypto pack stage '" +
        sid +
        "' parent_stage must be '" +
        exp_p +
        "'",
      )
    }
  }

  let (verified_stages, missing_stages, chain_ok, chain_reasons) = q14_verify_stage_receipt_chain(
    v1_crypto_six_stage_ids(),
    "Q14-07[incomplete-stage-chain]",
    run_open_receipt_bytes,
    expected_run_open_envelope_sha256,
    stage_receipts,
    expected_tree_oid,
    live_dirty_count,
    expected_toolchain_digest,
    gate_verifier,
    attachment_store,
    read_store,
  )
  for r in chain_reasons {
    q14_push_unique(reasons, r)
  }

  let ok = @proofs.q14_crypto_pack_six_stages_admissible(
      pack_valid,
      declared_stages.contains("stage-1"),
      declared_stages.contains("stage-2"),
      declared_stages.contains("stage-3"),
      declared_stages.contains("stage-4a"),
      declared_stages.contains("stage-4b"),
      declared_stages.contains("stage-5"),
      declared_stages.contains("stage-6"),
      verified_stages.contains("stage-1"),
      verified_stages.contains("stage-2"),
      verified_stages.contains("stage-3"),
      verified_stages.contains("stage-4a"),
      verified_stages.contains("stage-4b"),
      verified_stages.contains("stage-5"),
      verified_stages.contains("stage-6"),
      chain_ok,
    ) &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    pack_name,
    declared_stages,
    verified_stages,
    missing_stages,
    reasons,
  }
}

///|
fn q14_scan_noncrypto_forbidden_imports(
  node : V1ModuleGraphNode,
) -> Array[String] {
  let bad : Array[String] = []
  let mod_sum = parse_moon_mod_manifest(node.rel_dir, node.moon_mod_content)
  for imp in mod_sum.imports {
    let low = imp.to_lower()
    if low.contains("crypto") || low.contains("cardano") {
      q14_push_unique(bad, imp)
    }
  }
  for pkg_txt in node.moon_pkg_contents {
    for imp in parse_moon_pkg_imports(pkg_txt) {
      let low = imp.to_lower()
      if low.contains("crypto") || low.contains("cardano") {
        q14_push_unique(bad, imp)
      }
    }
  }
  for mem in parse_moon_work_members(node.moon_work_content) {
    let low = mem.to_lower()
    if low.contains("crypto") || low.contains("cardano") {
      q14_push_unique(bad, mem)
    }
  }
  bad
}

///|
/// Result of verifying the non-crypto example stages 1..4 and zero-crypto rule (`Q14-08`).
#derive(Eq, @debug.Debug)
pub(all) struct V1NonCryptoStages1To4Result {
  ok : Bool
  verdict : EvidenceVerdict
  package_dir : String
  forbidden_imports : Array[String]
  verified_stages : Array[String]
  missing_stages : Array[String]
  reasons : Array[String]
}

///|
/// Verify `Q14-08`: non-crypto example target has ZERO crypto/cardano imports
/// (`Q14-08[noncrypto-imports-crypto]`) and valid chained gate receipts across
/// `stage-1`, `stage-2`, `stage-3`, `stage-4a`, `stage-4b`.
/// Governed by `@proofs.q14_noncrypto_stages1to4_admissible`.
pub fn check_v1_noncrypto_stages_1_to_4(
  example_node : V1ModuleGraphNode,
  run_open_receipt_bytes : Bytes?,
  expected_run_open_envelope_sha256 : String,
  stage_receipts : Array[V1StageReceiptSubmission],
  expected_tree_oid : String,
  live_dirty_count : Int,
  expected_toolchain_digest : String,
  gate_verifier : @ev.GateVerifier,
  attachment_store : @ev.AttachmentStore,
  read_store? : @ev.ReadStore? = None,
) -> V1NonCryptoStages1To4Result {
  let reasons : Array[String] = []
  let forbidden_imports = q14_scan_noncrypto_forbidden_imports(example_node)
  for bad in forbidden_imports {
    reasons.push(
      "Q14-08[noncrypto-imports-crypto]: non-crypto example '" +
      example_node.rel_dir +
      "' imports forbidden package '" +
      bad +
      "'",
    )
  }

  let (verified_stages, missing_stages, chain_ok, chain_reasons) = q14_verify_stage_receipt_chain(
    v1_noncrypto_stage1to4_ids(),
    "Q14-08[incomplete-noncrypto-stages]",
    run_open_receipt_bytes,
    expected_run_open_envelope_sha256,
    stage_receipts,
    expected_tree_oid,
    live_dirty_count,
    expected_toolchain_digest,
    gate_verifier,
    attachment_store,
    read_store,
  )
  for r in chain_reasons {
    q14_push_unique(reasons, r)
  }

  let zero_crypto = forbidden_imports.is_empty()
  let ok = @proofs.q14_noncrypto_stages1to4_admissible(
      zero_crypto,
      verified_stages.contains("stage-1"),
      verified_stages.contains("stage-2"),
      verified_stages.contains("stage-3"),
      verified_stages.contains("stage-4a"),
      verified_stages.contains("stage-4b"),
      chain_ok,
    ) &&
    reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    package_dir: example_node.rel_dir,
    forbidden_imports,
    verified_stages,
    missing_stages,
    reasons,
  }
}

///|
/// Result of inspecting the non-crypto Stage 5 kernel package for an EasyCrypt
/// functional specification (`Q14-10`).
#derive(Eq, @debug.Debug)
pub(all) struct V1Stage5EasyCryptSpecResult {
  ok : Bool
  verdict : EvidenceVerdict
  package_dir : String
  kernel_name : String
  ec_spec_path : String
  stage5_gate_allowed : Bool
  reasons : Array[String]
}

///|
fn q14_ec_has_functional_contract(ec_src : String) -> Bool {
  ec_src.contains("op ") &&
  (ec_src.contains("hoare") ||
  ec_src.contains("phoare") ||
  ec_src.contains("equiv") ||
  ec_src.contains("lemma ") ||
  ec_src.contains("module "))
}

///|
/// Verify `Q14-10`: inspect the non-crypto Stage 5 kernel package for a non-empty
/// EasyCrypt functional specification (`.ec`) bound to `kernel_name`, blocking
/// Stage 5 gate receipt issuance (`Q14-10[missing-easycrypt-spec]`) if absent,
/// empty, or unbound.
/// Governed directly by `@proofs.non_crypto_stage5_easycrypt_spec_ok`.
pub fn check_v1_noncrypto_stage5_easycrypt_spec(
  package_dir : String,
  kernel_name : String,
  kernel_source_present : Bool,
  ec_spec_path : String,
  ec_spec_content : String?,
  example_node : V1ModuleGraphNode,
) -> V1Stage5EasyCryptSpecResult {
  let reasons : Array[String] = []
  let forbidden = q14_scan_noncrypto_forbidden_imports(example_node)
  let zero_crypto = forbidden.is_empty()
  for bad in forbidden {
    reasons.push(
      "Q14-10[noncrypto-imports-crypto]: Stage 5 non-crypto package imports forbidden package '" +
      bad +
      "'",
    )
  }
  if !kernel_source_present {
    reasons.push(
      "Q14-10[missing-easycrypt-spec]: Stage 5 kernel source for '" +
      kernel_name +
      "' is missing",
    )
  }
  let mut ec_present = false
  let mut ec_nonempty = false
  let mut binds_kernel = false
  let mut has_contract = false
  match ec_spec_content {
    None =>
      reasons.push(
        "Q14-10[missing-easycrypt-spec]: missing EasyCrypt functional specification '" +
        ec_spec_path +
        "' — Stage 5 gate receipt blocked",
      )
    Some(src) => {
      ec_present = ec_spec_path.has_suffix(".ec")
      let trimmed = src.trim().to_owned()
      ec_nonempty = trimmed.length() > 0
      binds_kernel = kernel_name.trim().to_owned() != "" &&
        src.contains(kernel_name.trim().to_owned())
      has_contract = q14_ec_has_functional_contract(src)
      if !ec_present {
        reasons.push(
          "Q14-10[missing-easycrypt-spec]: specification path '" +
          ec_spec_path +
          "' is not an EasyCrypt .ec file",
        )
      }
      if !ec_nonempty {
        reasons.push(
          "Q14-10[missing-easycrypt-spec]: EasyCrypt functional specification '" +
          ec_spec_path +
          "' is empty — Stage 5 gate receipt blocked",
        )
      } else {
        if !binds_kernel {
          reasons.push(
            "Q14-10[missing-easycrypt-spec]: EasyCrypt spec '" +
            ec_spec_path +
            "' does not bind kernel '" +
            kernel_name +
            "'",
          )
        }
        if !has_contract {
          reasons.push(
            "Q14-10[missing-easycrypt-spec]: EasyCrypt spec '" +
            ec_spec_path +
            "' lacks functional op/hoare/module specification",
          )
        }
      }
    }
  }

  let stage5_gate_allowed = @proofs.non_crypto_stage5_easycrypt_spec_ok(
    kernel_source_present, ec_present, ec_nonempty, binds_kernel, has_contract, zero_crypto,
  )
  let ok = stage5_gate_allowed && reasons.is_empty()
  {
    ok,
    verdict: if ok { Passed } else { Failed },
    package_dir,
    kernel_name,
    ec_spec_path,
    stage5_gate_allowed,
    reasons,
  }
}
