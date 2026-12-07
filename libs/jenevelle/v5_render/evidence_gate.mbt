///|
/// `SWB5-127` Evidence-tier and receipt attachment gate (`N10-B`, Wave 2).
/// Directly calls proved kernel `@v5_proofs.can_attach_evidence` (`WD-SF-008`)
/// without duplicating scope, verdict, or tier non-upgrade guard logic inline.

///|
#derive(Eq, Debug)
pub(all) enum EvidenceScope {
  Model
  Implementation
  Empirical
}

///|
/// Exact scope integer encoding pinned by `v5_proofs::can_attach_evidence`:
/// `1 = model`, `2 = implementation`, `3 = empirical`.
pub fn EvidenceScope::code(self : EvidenceScope) -> Int {
  match self {
    Model => 1
    Implementation => 2
    Empirical => 3
  }
}

///|
pub fn EvidenceScope::label(self : EvidenceScope) -> String {
  match self {
    Model => "model"
    Implementation => "implementation"
    Empirical => "empirical"
  }
}

///|
pub fn EvidenceScope::parse(raw : String) -> EvidenceScope? {
  match raw {
    "model" => Some(Model)
    "implementation" => Some(Implementation)
    "empirical" => Some(Empirical)
    _ => None
  }
}

///|
/// Exact 10-value verdict integer encoding pinned by `v5_proofs::can_attach_evidence`:
/// `0 = proved`, `1 = passed`, `2 = failed`, `3 = disproved`, `4 = counterexample`,
/// `5 = timeout`, `6 = unknown`, `7 = unsupported`, `8 = cancelled`, `9 = tool-error`.
pub fn EvidenceVerdict::code(self : EvidenceVerdict) -> Int {
  match self {
    Proved => 0
    Passed => 1
    Failed => 2
    Disproved => 3
    Counterexample => 4
    Timeout => 5
    Unknown => 6
    Unsupported => 7
    Cancelled => 8
    ToolError => 9
  }
}

///|
#derive(Eq, Debug)
pub(all) struct ReceiptAttachmentRequest {
  requirement_id : String
  candidate_tree : String
  receipt_tree : String
  expected_scope : EvidenceScope
  receipt_scope : EvidenceScope
  observed_verdict : EvidenceVerdict
  claimed_verdict : EvidenceVerdict
  observed_tier : EvidenceTier
  claimed_tier : EvidenceTier
  receipt_path : String
  receipt_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) struct AdmittedEvidenceRecord {
  requirement_id : String
  candidate_tree : String
  scope : EvidenceScope
  verdict : EvidenceVerdict
  tier : EvidenceTier
  receipt_path : String
  receipt_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) enum EvidenceGateError {
  EmptyRequirementId
  EmptyReceiptPath
  InvalidReceiptSha256(String)
  KernelAttachmentRefused(requirement_id~ : String, reason~ : String)
}

///|
fn classify_attachment_refusal(req : ReceiptAttachmentRequest) -> String {
  if !is_valid_git_tree_hex(req.candidate_tree) ||
    !is_valid_git_tree_hex(req.receipt_tree) ||
    req.candidate_tree != req.receipt_tree {
    return "tree_mismatch_or_invalid"
  }
  if req.expected_scope != req.receipt_scope {
    return "scope_mismatch"
  }
  if req.observed_verdict != req.claimed_verdict {
    return "verdict_inflation_or_mismatch"
  }
  if req.claimed_tier.rank() > req.observed_tier.rank() {
    return "evidence_tier_upgrade_forbidden"
  }
  if req.claimed_verdict == Proved && req.observed_tier.rank() < 2 {
    return "proved_below_l2_forbidden"
  }
  "kernel_can_attach_evidence_refused"
}

///|
/// Production `SWB5-127` evidence-attachment admission gate delegating all tree,
/// scope, verdict, and non-upgrade tier checks directly to
/// `@v5_proofs.can_attach_evidence` (`WD-SF-008`).
pub fn admit_evidence_receipt(
  req : ReceiptAttachmentRequest,
) -> Result[AdmittedEvidenceRecord, EvidenceGateError] {
  if req.requirement_id.length() == 0 {
    return Err(EmptyRequirementId)
  }
  if req.receipt_path.length() == 0 {
    return Err(EmptyReceiptPath)
  }
  if !is_valid_sha256_hex(req.receipt_sha256) {
    return Err(InvalidReceiptSha256(req.receipt_sha256))
  }
  let candidate_tree_id = if is_valid_git_tree_hex(req.candidate_tree) {
    1
  } else {
    0
  }
  let receipt_tree_id = if is_valid_git_tree_hex(req.receipt_tree) &&
    req.receipt_tree == req.candidate_tree {
    1
  } else {
    2
  }
  let ok = @v5_proofs.can_attach_evidence(
    candidate_tree_id,
    receipt_tree_id,
    req.expected_scope.code(),
    req.receipt_scope.code(),
    req.observed_verdict.code(),
    req.claimed_verdict.code(),
    req.observed_tier.rank(),
    req.claimed_tier.rank(),
  )
  if !ok {
    return Err(
      KernelAttachmentRefused(
        requirement_id=req.requirement_id,
        reason=classify_attachment_refusal(req),
      ),
    )
  }
  Ok({
    requirement_id: req.requirement_id,
    candidate_tree: req.candidate_tree,
    scope: req.receipt_scope,
    verdict: req.claimed_verdict,
    tier: req.claimed_tier,
    receipt_path: req.receipt_path,
    receipt_sha256: req.receipt_sha256,
  })
}

///|
/// Assembles a candidate tree's complete evidence ledger across L0 empirical,
/// L1 bounded, L2 dual-prelude, L3 kernel, and honest `Unknown` open rows.
/// Any receipt referencing another tree or attempting verdict/scope/tier
/// inflation fails the entire batch.
pub fn assemble_release_evidence(
  candidate_tree : String,
  requests : Array[ReceiptAttachmentRequest],
) -> Result[Array[AdmittedEvidenceRecord], EvidenceGateError] {
  let out : Array[AdmittedEvidenceRecord] = []
  for i = 0; i < requests.length(); i = i + 1 {
    let req = requests[i]
    let bound : ReceiptAttachmentRequest = { ..req, candidate_tree, }
    match admit_evidence_receipt(bound) {
      Err(e) => return Err(e)
      Ok(rec) => out.push(rec)
    }
  }
  Ok(out)
}
