///|
/// `SWB5-127` Evidence-tier and receipt attachment gate (`N10-B` / `R1-C01`).
/// Directly calls proved kernel `@v5_proofs.can_attach_evidence` (`WD-SF-008`)
/// without duplicating scope, verdict, or tier non-upgrade guard logic inline.
/// Enforces separate `expected_scope` (derived from the requirement ledger) vs
/// `receipt_scope`, plus exact `receipt_path` and byte-rehashed `receipt_sha256`
/// binding before granting credit (`V5-R1-C01`).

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
pub(all) struct VerifiedReceiptAttachment {
  request : ReceiptAttachmentRequest
  observed_requirement_id : String
  expected_receipt_path : String
  rehashed_receipt_sha256 : String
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
  RequirementIdMismatch(expected~ : String, actual~ : String)
  DuplicateRequirementId(String)
  MissingLedgerRequirement(String)
  UnexpectedRequirementId(String)
  ReceiptPathMismatch(expected~ : String, actual~ : String)
  ReceiptDigestMismatch(expected~ : String, actual~ : String)
  KernelAttachmentRefused(requirement_id~ : String, reason~ : String)
}

///|
fn path_has_traversal(p : String) -> Bool {
  if p.length() == 0 {
    return true
  }
  for i = 0; i + 1 < p.length(); i = i + 1 {
    if p.code_unit_at(i).to_int() == 0x2e &&
      p.code_unit_at(i + 1).to_int() == 0x2e {
      return true
    }
  }
  false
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
/// Authoritative `SWB5-127` evidence-attachment admission gate delegating all
/// tree, scope, verdict, and non-upgrade tier checks directly to
/// `@v5_proofs.can_attach_evidence` (`WD-SF-008`, single evaluation per badge).
pub fn admit_evidence_receipt(
  req : ReceiptAttachmentRequest,
) -> Result[AdmittedEvidenceRecord, EvidenceGateError] {
  if req.requirement_id.length() == 0 {
    return Err(EmptyRequirementId)
  }
  if req.receipt_path.length() == 0 || path_has_traversal(req.receipt_path) {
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
/// Byte-bound, requirement-level `SWB5-127` / `V5-R2-C01` admission gate:
/// requires exact requirement ID agreement between ledger and parsed receipt
/// row, exact canonical receipt path agreement, and independently rehashed
/// receipt-file SHA-256 agreement BEFORE admitting via
/// `@v5_proofs.can_attach_evidence`.
pub fn admit_verified_evidence_receipt(
  item : VerifiedReceiptAttachment,
) -> Result[AdmittedEvidenceRecord, EvidenceGateError] {
  if item.request.requirement_id.length() == 0 ||
    item.observed_requirement_id.length() == 0 {
    return Err(EmptyRequirementId)
  }
  if item.observed_requirement_id != item.request.requirement_id {
    return Err(
      RequirementIdMismatch(
        expected=item.request.requirement_id,
        actual=item.observed_requirement_id,
      ),
    )
  }
  if item.expected_receipt_path.length() == 0 ||
    path_has_traversal(item.expected_receipt_path) {
    return Err(EmptyReceiptPath)
  }
  if item.request.receipt_path != item.expected_receipt_path {
    return Err(
      ReceiptPathMismatch(
        expected=item.expected_receipt_path,
        actual=item.request.receipt_path,
      ),
    )
  }
  if !is_valid_sha256_hex(item.rehashed_receipt_sha256) {
    return Err(InvalidReceiptSha256(item.rehashed_receipt_sha256))
  }
  if !is_valid_sha256_hex(item.request.receipt_sha256) {
    return Err(InvalidReceiptSha256(item.request.receipt_sha256))
  }
  if item.request.receipt_sha256 != item.rehashed_receipt_sha256 {
    return Err(
      ReceiptDigestMismatch(
        expected=item.request.receipt_sha256,
        actual=item.rehashed_receipt_sha256,
      ),
    )
  }
  admit_evidence_receipt(item.request)
}

///|
/// Assembles a candidate tree's evidence ledger from attachment requests.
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

///|
/// Assembles a candidate tree's complete, unique, requirement-level,
/// byte-verified release evidence ledger (`V5-R1-C01` / `V5-R2-C01`):
/// enforces zero duplicate requirement IDs, zero missing ledger requirements,
/// zero unexpected requirement IDs, exact per-row requirement ID match,
/// canonical receipt path match, independently rehashed SHA-256 match,
/// candidate tree match, ledger-derived expected scope vs parsed observed
/// scope, exact 10-value verdict, and non-upgraded L0-L3 tier.
pub fn assemble_verified_release_evidence(
  candidate_tree : String,
  required_requirement_ids : Array[String],
  items : Array[VerifiedReceiptAttachment],
) -> Result[Array[AdmittedEvidenceRecord], EvidenceGateError] {
  if required_requirement_ids.length() == 0 || items.length() == 0 {
    return Err(EmptyRequirementId)
  }
  let required_set : Map[String, Bool] = Map([])
  for i = 0; i < required_requirement_ids.length(); i = i + 1 {
    let rid = required_requirement_ids[i]
    if rid.length() == 0 {
      return Err(EmptyRequirementId)
    }
    if required_set.contains(rid) {
      return Err(DuplicateRequirementId(rid))
    }
    required_set.set(rid, true)
  }
  let seen : Map[String, Bool] = Map([])
  let out : Array[AdmittedEvidenceRecord] = []
  for i = 0; i < items.length(); i = i + 1 {
    let item = items[i]
    let rid = item.request.requirement_id
    if rid.length() == 0 {
      return Err(EmptyRequirementId)
    }
    if !required_set.contains(rid) {
      return Err(UnexpectedRequirementId(rid))
    }
    if seen.contains(rid) {
      return Err(DuplicateRequirementId(rid))
    }
    seen.set(rid, true)
    let bound : VerifiedReceiptAttachment = {
      ..item,
      request: { ..item.request, candidate_tree, },
    }
    match admit_verified_evidence_receipt(bound) {
      Err(e) => return Err(e)
      Ok(rec) => out.push(rec)
    }
  }
  for i = 0; i < required_requirement_ids.length(); i = i + 1 {
    let rid = required_requirement_ids[i]
    if !seen.contains(rid) {
      return Err(MissingLedgerRequirement(rid))
    }
  }
  if out.length() != required_requirement_ids.length() {
    return Err(MissingLedgerRequirement("admitted_count_mismatch"))
  }
  Ok(out)
}
