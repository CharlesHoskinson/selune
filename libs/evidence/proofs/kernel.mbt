///|
/// Pure `moon prove`-verified Q01 Receipt Envelope & Gate Verification kernel
/// (`hoskinson/agentic_evidence/proofs`).
///
/// Imported and called directly by production `libs/evidence` (`q01_types.mbt`,
/// `q01_gate.mbt`) with zero drift (WD-SF-007, WD-SF-008, WD-SF-009).
/// Zero external imports, zero `proof_axiomatized` assumptions.

///|
/// Q01-10: Closed 10-word EvidenceVerdict passing partition.
/// Only `0` (`proved`) and `1` (`passed`) are passing.
/// Failing (`2..4`), inconclusive (`5..9`: `timeout`, `unknown`, `unsupported`,
/// `cancelled`, `tool-error`), and out-of-range codes (e.g. `NEEDS-RUN`) are NEVER passing.
pub fn q01_verdict_is_passing(verdict_code : Int) -> Bool where {
  proof_ensure: res => (!valid_verdict_code(verdict_code) ||
      res == is_passing_verdict(verdict_code)) &&
    (valid_verdict_code(verdict_code) || !res) &&
    (!is_inconclusive_verdict(verdict_code) || !res) &&
    (!is_failing_verdict(verdict_code) || !res),
} {
  verdict_code == 0 || verdict_code == 1
}

///|
/// Q01-10 / Q01-15: Cache-servable verdict filter.
/// Inconclusive words (`5..9`) and invalid codes are NEVER cache-servable.
pub fn q01_verdict_is_cache_servable(verdict_code : Int) -> Bool where {
  proof_ensure: res => (!is_inconclusive_verdict(verdict_code) || !res) &&
    (valid_verdict_code(verdict_code) || !res) &&
    res == is_deterministic_verdict(verdict_code),
} {
  0 <= verdict_code && verdict_code <= 4
}

///|
/// Q01-10: Strict no-upgrade transition rule over the 10-word verdict set.
/// Rejects invalid codes, rejects any promotion to `Proved` (0) or `Passed` (1)
/// from a distinct code, and rejects any rank increase.
pub fn q01_verdict_no_upgrade(from_code : Int, to_code : Int) -> Bool where {
  proof_ensure: res => (valid_verdict_code(from_code) || !res) &&
    (valid_verdict_code(to_code) || !res) &&
    (!(valid_verdict_code(from_code) && from_code == to_code) || res) &&
    (!(from_code != to_code && is_passing_verdict(to_code)) || !res) &&
    (!(is_inconclusive_verdict(from_code) && is_passing_verdict(to_code)) ||
      !res) &&
    (!(from_code == 1 && to_code == 0) || !res) &&
    (!(valid_verdict_code(from_code) &&
      valid_verdict_code(to_code) &&
      !verdict_rank_ge(from_code, to_code)) ||
      !res),
} {
  if !(0 <= from_code && from_code <= 9 && 0 <= to_code && to_code <= 9) {
    false
  } else if from_code == to_code {
    true
  } else if to_code == 0 || to_code == 1 {
    false
  } else {
    let from_rank = if from_code == 0 {
      100
    } else if from_code == 1 {
      80
    } else if from_code >= 5 {
      40
    } else if from_code == 2 {
      20
    } else {
      10
    }
    let to_rank = if to_code >= 5 {
      40
    } else if to_code == 2 {
      20
    } else {
      10
    }
    to_rank <= from_rank
  }
}

///|
/// Q01-06 / Q01-07: Issuer role separation per ReceiptKind.
/// - `evidence` (`0`) requires a registered `backend-lane` (`0`) issuer.
/// - `gate` (`1`) and `run-open` (`2`) require a registered `master-coordinator` (`1`) issuer.
/// Unregistered, unknown kind, or cross-role issuers are strictly rejected.
pub fn q01_issuer_authorized_for_kind(
  kind_code : Int,
  issuer_role_code : Int,
  issuer_registered : Bool,
) -> Bool where {
  proof_ensure: res => (!issuer_registered ||
      valid_kind_code(kind_code) ||
      !res) &&
    (issuer_registered || !res) &&
    (valid_kind_code(kind_code) || !res) &&
    (valid_issuer_role_code(issuer_role_code) || !res) &&
    (!((kind_code == 1 || kind_code == 2) && issuer_role_code != 1) || !res) &&
    (!(kind_code == 0 && issuer_role_code != 0) || !res) &&
    res ==
    (issuer_registered &&
    ((kind_code == 0 && issuer_role_code == 0) ||
    ((kind_code == 1 || kind_code == 2) && issuer_role_code == 1))),
} {
  if !issuer_registered {
    false
  } else if kind_code == 0 {
    issuer_role_code == 0
  } else if kind_code == 1 || kind_code == 2 {
    issuer_role_code == 1
  } else {
    false
  }
}

///|
/// Q01-07 / Q01-08 / Q01-11 / Q01-12 / Q01-13: Stage Gate verdict acceptance guard.
/// - An `evidence` receipt (`kind_code == 0`) is NEVER accepted as a stage gate verdict.
/// - A `run-open` receipt (`kind_code == 2`) is NEVER accepted as a stage gate verdict.
/// - Only a `gate` receipt (`kind_code == 1`) from `master-coordinator` (`1`)
///   passing issuer, digest, TrustCatalog, and structured audit approval verification is accepted.
pub fn q01_stage_gate_accepts_receipt(
  kind_code : Int,
  issuer_role_code : Int,
  issuer_verified : Bool,
  digests_verified : Bool,
  trust_verified : Bool,
  approval_verified : Bool,
) -> Bool where {
  proof_ensure: res => (!(kind_code == 0) || !res) &&
    (!(kind_code == 2) || !res) &&
    (!(issuer_role_code != 1) || !res) &&
    (!(!issuer_verified ||
      !digests_verified ||
      !trust_verified ||
      !approval_verified) ||
      !res) &&
    res ==
    (kind_code == 1 &&
    issuer_role_code == 1 &&
    issuer_verified &&
    digests_verified &&
    trust_verified &&
    approval_verified),
} {
  kind_code == 1 &&
  issuer_role_code == 1 &&
  issuer_verified &&
  digests_verified &&
  trust_verified &&
  approval_verified
}

///|
/// Q01-08 / Q01-13: Coordinator replay verification precondition for issuing a `gate` receipt.
/// Refuses issuance unless issuer is master coordinator, tree is clean (`dirty_count == 0`),
/// ReplayVerifier matched tree, ToolchainDigest, result word, evidence level, and replay log
/// digest, audit is APPROVED, at least one evidence receipt is bound, and parent link is valid.
pub fn q01_gate_issuance_replay_ok(
  issuer_is_coordinator : Bool,
  dirty_count : Int,
  same_tree : Bool,
  same_toolchain : Bool,
  same_verdict : Bool,
  same_level : Bool,
  replay_log_verified : Bool,
  audit_approved : Bool,
  evidence_count : Int,
  parent_valid : Bool,
) -> Bool where {
  proof_ensure: res => (issuer_is_coordinator || !res) &&
    (!(dirty_count != 0) || !res) &&
    (same_tree || !res) &&
    (same_toolchain || !res) &&
    (same_verdict || !res) &&
    (same_level || !res) &&
    (replay_log_verified || !res) &&
    (audit_approved || !res) &&
    (!(evidence_count <= 0) || !res) &&
    (parent_valid || !res) &&
    res ==
    (issuer_is_coordinator &&
    dirty_count == 0 &&
    same_tree &&
    same_toolchain &&
    same_verdict &&
    same_level &&
    replay_log_verified &&
    audit_approved &&
    evidence_count >= 1 &&
    parent_valid),
} {
  issuer_is_coordinator &&
  dirty_count == 0 &&
  same_tree &&
  same_toolchain &&
  same_verdict &&
  same_level &&
  replay_log_verified &&
  audit_approved &&
  evidence_count >= 1 &&
  parent_valid
}

///|
/// Q01-14: Single-parent gate receipt chain validity guard.
/// - `run-open` (`2`) is the sole parentless root (`parent_count == 0`).
/// - Every `gate` (`1`) MUST have `parent_count == 1`, an existing non-cyclic parent
///   whose kind is `gate` (`1`) or `run-open` (`2`) — NEVER `evidence` (`0`),
///   NEVER 0 parents, and NEVER >= 2 parents.
/// - `evidence` (`0`) and unknown kinds cannot form gate chain links.
pub fn q01_single_parent_link_valid(
  kind_code : Int,
  parent_count : Int,
  parent_kind_code : Int,
  parent_exists : Bool,
  is_cycle : Bool,
) -> Bool where {
  proof_ensure: res => (!(kind_code == 0) || !res) &&
    (valid_kind_code(kind_code) || !res) &&
    (!(kind_code == 2 && parent_count != 0) || !res) &&
    (!(kind_code == 1 && parent_count != 1) || !res) &&
    (!(kind_code == 1 && parent_kind_code == 0) || !res) &&
    (!(kind_code == 1 && !parent_exists) || !res) &&
    (!(kind_code == 1 && is_cycle) || !res) &&
    res ==
    ((kind_code == 2 && parent_count == 0) ||
    (kind_code == 1 &&
    parent_count == 1 &&
    parent_exists &&
    !is_cycle &&
    (parent_kind_code == 1 || parent_kind_code == 2))),
} {
  if kind_code == 2 {
    parent_count == 0
  } else if kind_code == 1 {
    parent_count == 1 &&
    parent_exists &&
    !is_cycle &&
    (parent_kind_code == 1 || parent_kind_code == 2)
  } else {
    false
  }
}

///|
/// Q01-15 / Q01-16: Read-set cache hit admissibility guard (fail-closed).
/// Invalidates (returns `false`) whenever:
/// - ANY recorded read changed SHA-256 (`!all_reads_unchanged`, Q01-15)
/// - ANY required input is omitted from the read set (`!all_required_covered`, Q01-16)
/// - Read set has fewer entries than required inputs (`recorded_read_count < required_input_count`, Q01-16)
/// - ANY read entry lacks a valid SHA-256 hash (`!all_reads_hashed`, Q01-16)
/// - Receipt verdict is inconclusive (`5..9`) or invalid.
pub fn q01_cache_hit_allowed(
  verdict_code : Int,
  required_input_count : Int,
  recorded_read_count : Int,
  all_required_covered : Bool,
  all_reads_hashed : Bool,
  all_reads_unchanged : Bool,
) -> Bool where {
  proof_ensure: res => (is_deterministic_verdict(verdict_code) || !res) &&
    (!is_inconclusive_verdict(verdict_code) || !res) &&
    (!(required_input_count < 0) || !res) &&
    (!(recorded_read_count < required_input_count) || !res) &&
    (all_required_covered || !res) &&
    (all_reads_hashed || !res) &&
    (all_reads_unchanged || !res) &&
    res ==
    (is_deterministic_verdict(verdict_code) &&
    required_input_count >= 0 &&
    recorded_read_count >= required_input_count &&
    all_required_covered &&
    all_reads_hashed &&
    all_reads_unchanged),
} {
  0 <= verdict_code &&
  verdict_code <= 4 &&
  required_input_count >= 0 &&
  recorded_read_count >= required_input_count &&
  all_required_covered &&
  all_reads_hashed &&
  all_reads_unchanged
}

///|
/// Q01-02 / Q01-07 / Q01-08: Pre-payload gate verification barrier.
/// Payload decoding (`result`, `evidence_level`) is permitted ONLY after
/// issuer verification, outer raw-envelope SHA-256, canonical self-digest SHA-256,
/// all declared attachments (and gate replay log), and all declared reads are
/// verified against trusted bytes. When `declared_read_count > 0`, read data MUST
/// be available (`reads_available == true`) and every read digest MUST verify
/// (`reads_verified == true`) — fail-closed, never skipped.
pub fn q01_pre_payload_checks_ok(
  issuer_verified : Bool,
  envelope_digest_verified : Bool,
  self_digest_verified : Bool,
  attachments_verified : Bool,
  declared_read_count : Int,
  reads_available : Bool,
  reads_verified : Bool,
) -> Bool where {
  proof_ensure: res => (issuer_verified || !res) &&
    (envelope_digest_verified || !res) &&
    (self_digest_verified || !res) &&
    (attachments_verified || !res) &&
    (!(declared_read_count < 0) || !res) &&
    (!(declared_read_count > 0 && !reads_available) || !res) &&
    (!(declared_read_count > 0 && !reads_verified) || !res) &&
    res ==
    (issuer_verified &&
    envelope_digest_verified &&
    self_digest_verified &&
    attachments_verified &&
    declared_read_count >= 0 &&
    (declared_read_count == 0 || (reads_available && reads_verified))),
} {
  issuer_verified &&
  envelope_digest_verified &&
  self_digest_verified &&
  attachments_verified &&
  declared_read_count >= 0 &&
  (declared_read_count == 0 || (reads_available && reads_verified))
}

///|
/// Q01-13: Structured audit approval binding guard (W1-06).
/// Refuses approval unless:
/// - the approval record is resolved from trusted bytes (`approval_resolved`)
/// - its canonical SHA-256 digest matches the bound digest (`approval_digest_verified`)
/// - its exact typed decision is `Approved` (`decision_code == 1`; never `ChangesRequested`,
///   `Rejected`, or unparsed/substring text)
/// - its `subject` matches the gate subject (`subject_matches`)
/// - its `tree_oid` matches the gate tree (`tree_matches`)
/// - its audit round is positive (`round >= 1`).
pub fn q01_audit_approval_binding_ok(
  approval_resolved : Bool,
  approval_digest_verified : Bool,
  decision_code : Int,
  subject_matches : Bool,
  tree_matches : Bool,
  round : Int,
) -> Bool where {
  proof_ensure: res => (approval_resolved || !res) &&
    (approval_digest_verified || !res) &&
    (valid_audit_decision_code(decision_code) || !res) &&
    (is_approved_decision_code(decision_code) || !res) &&
    (subject_matches || !res) &&
    (tree_matches || !res) &&
    (!(round <= 0) || !res) &&
    res ==
    (approval_resolved &&
    approval_digest_verified &&
    decision_code == 1 &&
    subject_matches &&
    tree_matches &&
    round >= 1),
} {
  approval_resolved &&
  approval_digest_verified &&
  decision_code == 1 &&
  subject_matches &&
  tree_matches &&
  round >= 1
}

///|
/// Q11-24: Closed 4-kind SoundnessRecord kind code check (`F`=0, `S`=1, `N`=2, `Q`=3).
/// Any other code is strictly rejected.
pub fn q11_soundness_kind_valid(kind_code : Int) -> Bool where {
  proof_ensure: res => res == valid_soundness_kind_code(kind_code) &&
    (!(kind_code < 0 || kind_code > 3) || !res),
} {
  0 <= kind_code && kind_code <= 3
}

///|
/// Q11-24: Single SoundnessRecord entry admission guard.
/// Requires valid kind (`F`/`S`/`N`/`Q`), valid status (`open`/`resolved`),
/// non-empty identity/backend/reviewer-family/summary, valid non-zero tree OID,
/// intact chain linkage (`seq` & `prev_entry_sha256`), resolution target integrity,
/// and exact self-digest verification.
pub fn q11_soundness_entry_admissible(
  kind_code : Int,
  status_code : Int,
  has_entry_id : Bool,
  has_backend : Bool,
  has_reviewer_family : Bool,
  has_summary : Bool,
  tree_oid_valid : Bool,
  seq_matches : Bool,
  prev_hash_matches : Bool,
  resolution_valid : Bool,
  self_digest_ok : Bool,
) -> Bool where {
  proof_ensure: res => (valid_soundness_kind_code(kind_code) || !res) &&
    (valid_soundness_status_code(status_code) || !res) &&
    (has_entry_id || !res) &&
    (has_backend || !res) &&
    (has_reviewer_family || !res) &&
    (has_summary || !res) &&
    (tree_oid_valid || !res) &&
    (seq_matches || !res) &&
    (prev_hash_matches || !res) &&
    (resolution_valid || !res) &&
    (self_digest_ok || !res) &&
    res ==
    (0 <= kind_code &&
    kind_code <= 3 &&
    (status_code == 0 || status_code == 1) &&
    has_entry_id &&
    has_backend &&
    has_reviewer_family &&
    has_summary &&
    tree_oid_valid &&
    seq_matches &&
    prev_hash_matches &&
    resolution_valid &&
    self_digest_ok),
} {
  0 <= kind_code &&
  kind_code <= 3 &&
  (status_code == 0 || status_code == 1) &&
  has_entry_id &&
  has_backend &&
  has_reviewer_family &&
  has_summary &&
  tree_oid_valid &&
  seq_matches &&
  prev_hash_matches &&
  resolution_valid &&
  self_digest_ok
}

///|
/// Q11-24: Append-only history invariant for `SoundnessRecord`.
/// Rejects negative lengths, any truncation (`next_len < prior_len`), any mutation
/// or deletion of historical entries (`!prefix_all_match`), or any broken chain.
pub fn q11_soundness_history_append_only(
  prior_len : Int,
  next_len : Int,
  prior_chain_valid : Bool,
  next_chain_valid : Bool,
  prefix_all_match : Bool,
) -> Bool where {
  proof_ensure: res => (!(prior_len < 0) || !res) &&
    (!(next_len < 0) || !res) &&
    (!(next_len < prior_len) || !res) &&
    (prior_chain_valid || !res) &&
    (next_chain_valid || !res) &&
    (prefix_all_match || !res) &&
    res ==
    (prior_len >= 0 &&
    next_len >= prior_len &&
    prior_chain_valid &&
    next_chain_valid &&
    prefix_all_match),
} {
  prior_len >= 0 &&
  next_len >= prior_len &&
  prior_chain_valid &&
  next_chain_valid &&
  prefix_all_match
}

///|
/// Q11-25: Release Gate Backend soundness-fault blocker.
/// Release is allowed iff the SoundnessRecord ledger is valid AND zero Backends
/// used by the release target have an open soundness fault (`open_used_backend_fault_count == 0`).
/// Open faults on UNUSED Backends do not contribute to `open_used_backend_fault_count`.
pub fn q11_soundness_release_gate_allowed(
  ledger_valid : Bool,
  open_used_backend_fault_count : Int,
) -> Bool where {
  proof_ensure: res => (ledger_valid || !res) &&
    (!(open_used_backend_fault_count < 0) || !res) &&
    (!(open_used_backend_fault_count > 0) || !res) &&
    res == (ledger_valid && open_used_backend_fault_count == 0),
} {
  ledger_valid && open_used_backend_fault_count == 0
}

///|
/// Q11-24/25 (W3-05): Mandatory anchored SoundnessRecord release gate kernel.
/// Release is allowed ONLY when BOTH an independent repository prior checkpoint
/// (`has_prior`) AND a current SoundnessRecord ledger (`has_current`) are
/// present, append-only prefix continuity passes (`history_append_only_ok`),
/// and zero used Backends carry an open soundness fault.
pub fn q11_soundness_anchored_gate_allowed(
  has_prior : Bool,
  has_current : Bool,
  history_append_only_ok : Bool,
  open_used_backend_fault_count : Int,
) -> Bool where {
  proof_ensure: res => (has_prior || !res) &&
    (has_current || !res) &&
    (history_append_only_ok || !res) &&
    (!(open_used_backend_fault_count < 0) || !res) &&
    (!(open_used_backend_fault_count > 0) || !res) &&
    res ==
    (has_prior &&
    has_current &&
    history_append_only_ok &&
    open_used_backend_fault_count == 0),
} {
  has_prior &&
  has_current &&
  history_append_only_ok &&
  open_used_backend_fault_count == 0
}
