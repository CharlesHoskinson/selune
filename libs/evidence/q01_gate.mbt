///|
/// Silverfire v1.0.0 Q01 Gate verification, TrustCatalog enforcement,
/// ReplayVerifier gate issuance, single-parent gate chain verification,
/// and read-set cache invalidation (`Q01-07`..`Q01-16`).
///
/// Directly invokes the dual-prelude `moon prove` kernel (`@proofs`) on every
/// core safety decision (WD-SF-007, WD-SF-008).

///|
/// Registry of authorized issuers separated by `IssuerRole` (Q01-07).
pub struct IssuerRegistry {
  priv backend_lanes : Map[String, Bool]
  priv master_coordinators : Map[String, Bool]
}

///|
pub fn IssuerRegistry::new() -> IssuerRegistry {
  { backend_lanes: Map([]), master_coordinators: Map([]) }
}

///|
pub fn IssuerRegistry::register_backend_lane(
  self : IssuerRegistry,
  issuer_id : String,
) -> Unit {
  if issuer_id.length() > 0 {
    self.backend_lanes[issuer_id] = true
  }
}

///|
pub fn IssuerRegistry::register_master_coordinator(
  self : IssuerRegistry,
  issuer_id : String,
) -> Unit {
  if issuer_id.length() > 0 {
    self.master_coordinators[issuer_id] = true
  }
}

///|
/// Verify that `issuer` is registered under its claimed role and authorized for `kind`,
/// delegating role separation to `@proofs.q01_issuer_authorized_for_kind` (Q01-07).
pub fn IssuerRegistry::verify_issuer_for_kind(
  self : IssuerRegistry,
  issuer : ReceiptIssuer,
  kind : ReceiptKind,
) -> Result[Unit, ReceiptError] {
  let registered = match issuer.role {
    BackendLane => self.backend_lanes.contains(issuer.id)
    MasterCoordinator => self.master_coordinators.contains(issuer.id)
  }
  if @proofs.q01_issuer_authorized_for_kind(
      kind.code(),
      issuer.role.code(),
      registered,
    ) {
    Ok(())
  } else {
    Err(
      UnauthorizedIssuer(
        issuer_id=issuer.id,
        role=issuer.role.as_str(),
        kind=kind.as_str(),
      ),
    )
  }
}

///|
/// Per-goal authorized axioms and named assumptions in a versioned TrustCatalog (Q01-11).
#derive(Eq, Debug)
pub(all) struct TrustCatalogEntry {
  goal : String
  allowed_axioms : Array[String]
  allowed_assumptions : Array[String]
}

///|
/// Versioned TrustCatalog governing allowed per-goal axioms and named assumptions (Q01-11).
pub struct TrustCatalog {
  priv catalog_name : String
  priv catalog_sha256 : String
  priv entries : Map[String, TrustCatalogEntry]
}

///|
pub fn TrustCatalog::new(
  catalog_name~ : String,
  catalog_sha256~ : String,
) -> TrustCatalog {
  { catalog_name, catalog_sha256, entries: Map([]) }
}

///|
pub fn TrustCatalog::catalog_name(self : TrustCatalog) -> String {
  self.catalog_name
}

///|
pub fn TrustCatalog::catalog_sha256(self : TrustCatalog) -> String {
  self.catalog_sha256
}

///|
pub fn TrustCatalog::add_entry(
  self : TrustCatalog,
  goal~ : String,
  allowed_axioms~ : Array[String],
  allowed_assumptions~ : Array[String],
) -> Unit {
  self.entries[goal] = {
    goal,
    allowed_axioms: sort_strings_lex(allowed_axioms, dedup=true),
    allowed_assumptions: sort_strings_lex(allowed_assumptions, dedup=true),
  }
}

///|
fn array_contains_string(arr : Array[String], needle : String) -> Bool {
  for item in arr {
    if item == needle {
      return true
    }
  }
  false
}

///|
/// Verify that every per-goal axiom and every named assumption on `receipt` is explicitly
/// listed in the TrustCatalog entry for that goal (Q01-11).
pub fn TrustCatalog::verify_receipt_trust(
  self : TrustCatalog,
  receipt : ReceiptV2,
) -> Result[Unit, ReceiptError] {
  for ga in receipt.per_goal_axioms() {
    if ga.axioms.length() == 0 {
      continue
    }
    match self.entries.get(ga.goal) {
      None => return Err(UndeclaredAxiom(goal=ga.goal, axiom=ga.axioms[0]))
      Some(entry) =>
        for ax in ga.axioms {
          if !array_contains_string(entry.allowed_axioms, ax) {
            return Err(UndeclaredAxiom(goal=ga.goal, axiom=ax))
          }
        }
    }
  }
  let assumptions = receipt.named_assumptions()
  if assumptions.length() > 0 {
    let goal = receipt.row()
    match self.entries.get(goal) {
      None => return Err(UndeclaredAssumption(goal~, assumption=assumptions[0]))
      Some(entry) =>
        for a in assumptions {
          if !array_contains_string(entry.allowed_assumptions, a) {
            return Err(UndeclaredAssumption(goal~, assumption=a))
          }
        }
    }
  }
  Ok(())
}

///|
/// Opaque proof-carrying witness that raw Receipt bytes passed issuer verification (Q01-07),
/// envelope/self/attachment/read digest verification (Q01-08), strict v2 schema & 10-word
/// verdict validation (Q01-01..Q01-06, Q01-10), and TrustCatalog enforcement (Q01-11).
/// Only `GateVerifier::ingest_receipt_bytes` can construct this value (Q01-09).
#derive(Eq, Debug)
pub struct VerifiedReceipt {
  priv receipt : ReceiptV2
  priv raw_bytes_sha256 : String
}

///|
pub fn VerifiedReceipt::receipt(self : VerifiedReceipt) -> ReceiptV2 {
  self.receipt
}

///|
pub fn VerifiedReceipt::raw_bytes_sha256(self : VerifiedReceipt) -> String {
  self.raw_bytes_sha256
}

///|
/// Outcome extracted exclusively from verified Receipt bytes (Q01-09).
#derive(Eq, Debug)
pub(all) struct GateVerdictReadout {
  result : EvidenceVerdict
  evidence_level : EvidenceLevel
  kind : ReceiptKind
  receipt_sha256 : String
  raw_bytes_sha256 : String
}

///|
/// Extract `result` and `evidence_level` solely from verified Receipt bytes (Q01-09).
pub fn read_verified_outcome(verified : VerifiedReceipt) -> GateVerdictReadout {
  {
    result: verified.receipt.result(),
    evidence_level: verified.receipt.evidence_level(),
    kind: verified.receipt.kind(),
    receipt_sha256: verified.receipt.receipt_sha256(),
    raw_bytes_sha256: verified.raw_bytes_sha256,
  }
}

///|
/// Q01-09 Gate claim evaluator: reads `result` and `evidence_level` exclusively from
/// verified Receipt bytes, completely ignoring any unstructured prose log.
/// If no verified Receipt backs the claim, refuses the prose claim unconditionally.
pub fn evaluate_claim_from_receipt_and_prose(
  verified : VerifiedReceipt?,
  prose_log : String,
) -> Result[GateVerdictReadout, ReceiptError] {
  // Deliberately never parse `prose_log`; only acknowledge its byte length in the error detail.
  match verified {
    Some(v) => Ok(read_verified_outcome(v))
    None =>
      Err(
        UnverifiedProseRejected(
          "refused unverified prose claim (" +
          prose_log.length().to_string() +
          " chars) with no matching verified Receipt bytes",
        ),
      )
  }
}

///|
/// Silverfire v1.0.0 Gate Verifier enforcing Q01-07, Q01-08, Q01-09, Q01-10, Q01-11, Q01-12.
pub struct GateVerifier {
  priv issuers : IssuerRegistry
  priv trust_catalog : TrustCatalog
}

///|
pub fn GateVerifier::new(
  issuers~ : IssuerRegistry,
  trust_catalog~ : TrustCatalog,
) -> GateVerifier {
  { issuers, trust_catalog }
}

///|
/// Ingest raw Receipt bytes through the strict Q01 fail-closed gate sequence:
/// 1. Q01-07: Extract outer authentication header and verify authorized issuer PRIOR to reading payload.
/// 2. Q01-08: Unconditionally verify outer raw-bytes SHA-256 against `expected_envelope_sha256` PRIOR to payload.
/// 3. Q01-08: Verify canonical `receipt_sha256` self-digest directly over the raw structural JSON body
///    STRICTLY BEFORE decoding payload fields (`result`, `evidence_level`, etc.).
/// 4. Q01-02, Q01-08: Verify EVERY declared attachment (and Gate replay log) against trusted bytes in
///    `attachment_store` STRICTLY BEFORE decoding payload fields.
/// 5. Q01-08: Verify EVERY declared `reads` entry against trusted bytes in `read_store` STRICTLY BEFORE
///    decoding payload fields — failing closed with `ReadUnavailable` whenever read bytes are absent or missing.
/// 6. Proved pre-payload barrier via `@proofs.q01_pre_payload_checks_ok`.
/// 7. Q01-01..Q01-06, Q01-10: Decode and validate payload fields (`result`, `evidence_level`, etc.).
/// 8. Q01-11: Verify all per-goal axioms and named assumptions against `TrustCatalog`.
pub fn GateVerifier::ingest_receipt_bytes(
  self : GateVerifier,
  raw_bytes : Bytes,
  attachment_store~ : AttachmentStore,
  expected_envelope_sha256~ : String,
  read_store? : ReadStore? = None,
) -> Result[VerifiedReceipt, ReceiptError] {
  let actual_raw_sha = sha256_bytes_hex(raw_bytes)
  let expected_outer_hex = extract_sha256_hex(expected_envelope_sha256)
  let outer_fmt_ok = is_raw_sha256_hex(expected_envelope_sha256) ||
    (expected_envelope_sha256.has_prefix("sha256:") &&
    is_raw_sha256_hex(expected_outer_hex))
  let outer_digest_ok = outer_fmt_ok &&
    constant_time_eq_bytes(
      @utf8.encode(expected_outer_hex),
      @utf8.encode(actual_raw_sha),
    )
  // Step 1 (Q01-07): Extract outer auth header and verify issuer BEFORE reading payload.
  let (root, header) = match parse_structural_receipt_bytes(raw_bytes) {
    Ok(v) => v
    Err(e) =>
      if !outer_digest_ok {
        return Err(
          EnvelopeDigestMismatch(
            expected=expected_outer_hex,
            actual=actual_raw_sha,
          ),
        )
      } else {
        return Err(e)
      }
  }
  match self.issuers.verify_issuer_for_kind(header.issuer, header.kind) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Step 2 (Q01-08): Unconditionally verify outer raw-bytes SHA-256 BEFORE reading payload.
  if !outer_digest_ok {
    return Err(
      EnvelopeDigestMismatch(expected=expected_outer_hex, actual=actual_raw_sha),
    )
  }
  // Step 3 (Q01-08): Verify canonical self-digest directly over raw structural JSON
  // strictly BEFORE decoding `result`, `evidence_level`, or other payload fields.
  match verify_structural_self_digest(root, header.claimed_receipt_sha256) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Step 4 (Q01-02, Q01-08): Verify ALL declared content-addressed attachments and
  // Gate replay log against trusted bytes in `attachment_store` BEFORE payload decoding.
  let declared_attachments = match extract_structural_attachments(root) {
    Ok(a) => a
    Err(e) => return Err(e)
  }
  for att in declared_attachments {
    match attachment_store.verify_ref(att) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  if header.kind == Gate {
    let raw_replay_ref = match extract_structural_gate_replay_sha(root) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let declared_replay_sha = extract_sha256_hex(raw_replay_ref)
    let replay_fmt_ok = is_raw_sha256_hex(raw_replay_ref) ||
      (raw_replay_ref.has_prefix("sha256:") &&
      is_raw_sha256_hex(declared_replay_sha))
    if !replay_fmt_ok {
      return Err(
        InvalidFieldValue(
          field="gate_binding.replay_log_sha256",
          detail="invalid replay_log_sha256",
        ),
      )
    }
    match attachment_store.get_raw(declared_replay_sha) {
      Some(replay_bytes) => {
        let actual_replay_sha = sha256_bytes_hex(replay_bytes)
        if !constant_time_eq_bytes(
            @utf8.encode(declared_replay_sha),
            @utf8.encode(actual_replay_sha),
          ) {
          return Err(
            AttachmentDigestMismatch(
              name="replay_log",
              expected=declared_replay_sha,
              actual=actual_replay_sha,
            ),
          )
        }
      }
      None =>
        return Err(AttachmentMissing("replay_log:" + declared_replay_sha))
    }
    // Q01-08 / Q01-13: Verify bound AuditApprovalRecord attachment bytes BEFORE payload decoding!
    let raw_approval_ref = match extract_structural_gate_approval_sha(root) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    let declared_approval_sha = extract_sha256_hex(raw_approval_ref)
    let approval_fmt_ok = is_raw_sha256_hex(raw_approval_ref) ||
      (raw_approval_ref.has_prefix("sha256:") &&
      is_raw_sha256_hex(declared_approval_sha))
    if !approval_fmt_ok {
      return Err(
        AuditApprovalRejected(
          "gate_binding.audit_approval_sha256 must be a valid SHA-256 digest: " +
          raw_approval_ref,
        ),
      )
    }
    match attachment_store.get_raw(declared_approval_sha) {
      Some(approval_bytes) => {
        let actual_approval_sha = sha256_bytes_hex(approval_bytes)
        if !constant_time_eq_bytes(
            @utf8.encode(declared_approval_sha),
            @utf8.encode(actual_approval_sha),
          ) {
          return Err(
            AttachmentDigestMismatch(
              name="audit_approval",
              expected=declared_approval_sha,
              actual=actual_approval_sha,
            ),
          )
        }
      }
      None =>
        return Err(AttachmentMissing("audit_approval:" + declared_approval_sha))
    }
  }
  // Step 5 (Q01-08): Verify ALL declared `reads` against trusted bytes in `read_store`
  // strictly BEFORE payload decoding — fail closed whenever read bytes are unavailable!
  let declared_reads = match extract_structural_reads(root) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let reads_available = !(read_store is None)
  if declared_reads.length() > 0 {
    match read_store {
      None => return Err(ReadUnavailable(declared_reads[0].path))
      Some(rs) =>
        for r in declared_reads {
          match rs.verify_entry(r) {
            Ok(_) => ()
            Err(e) => return Err(e)
          }
        }
    }
  }
  // Step 6: Proved pre-payload barrier via dual-prelude `@proofs` kernel.
  if !@proofs.q01_pre_payload_checks_ok(
      true,
      true,
      true,
      true,
      declared_reads.length(),
      reads_available,
      true,
    ) {
    return Err(ReadUnavailable("pre-payload verification guard failed"))
  }
  // Step 7 (Q01-01..Q01-06, Q01-10): ONLY NOW decode & validate payload fields.
  let receipt = match decode_receipt_v2_from_verified_root(root, header) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  // Step 8 (Q01-11): Verify per-goal axioms and named assumptions against TrustCatalog.
  match self.trust_catalog.verify_receipt_trust(receipt) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Step 9 (Q01-13): For Gate receipts, resolve and verify the structured AuditApprovalRecord
  // from trusted bytes and bind its exact decision, subject, tree_oid, and SHA-256 digest.
  if receipt.kind() == Gate {
    let gb = match receipt.gate_binding() {
      Some(b) => b
      None => return Err(MissingRequiredField("gate_binding"))
    }
    let resolved = match
      resolve_and_verify_audit_approval(
        attachment_store~,
        audit_approval_sha256=gb.audit_approval_sha256,
        expected_subject=receipt.row(),
        expected_tree_oid=receipt.tree(),
      ) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if resolved != gb.audit_approval {
      return Err(
        AuditApprovalMismatch(
          field="audit_approval",
          expected=resolved.to_canonical_json(),
          actual=gb.audit_approval.to_canonical_json(),
        ),
      )
    }
  }
  Ok({ receipt, raw_bytes_sha256: actual_raw_sha })
}

///|
/// Q01-13: Resolve a content-addressed `AuditApprovalRecord` by SHA-256 digest from
/// `attachment_store`, verify its byte digest, parse strictly without substring matching,
/// and verify exact `AuditDecision::Approved`, exact `subject`, exact `tree_oid`, and
/// positive round via `@proofs.q01_audit_approval_binding_ok`.
pub fn resolve_and_verify_audit_approval(
  attachment_store~ : AttachmentStore,
  audit_approval_sha256~ : String,
  expected_subject~ : String,
  expected_tree_oid~ : String,
) -> Result[AuditApprovalRecord, ReceiptError] {
  let expected_hex = extract_sha256_hex(audit_approval_sha256)
  let fmt_ok = is_raw_sha256_hex(audit_approval_sha256) ||
    (audit_approval_sha256.has_prefix("sha256:") &&
    is_raw_sha256_hex(expected_hex))
  if !fmt_ok {
    return Err(
      AuditApprovalRejected(
        "audit_approval_sha256 must be a valid SHA-256 reference to a structured AuditApprovalRecord: " +
        audit_approval_sha256,
      ),
    )
  }
  let raw_bytes = match attachment_store.get_raw(expected_hex) {
    Some(b) => b
    None => return Err(AttachmentMissing("audit_approval:" + expected_hex))
  }
  let actual_sha = sha256_bytes_hex(raw_bytes)
  if !constant_time_eq_bytes(
      @utf8.encode(expected_hex),
      @utf8.encode(actual_sha),
    ) {
    return Err(
      AttachmentDigestMismatch(
        name="audit_approval",
        expected=expected_hex,
        actual=actual_sha,
      ),
    )
  }
  let record = match parse_audit_approval_bytes(raw_bytes) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let canonical_sha = record.digest_sha256()
  let digest_ok = constant_time_eq_bytes(
    @utf8.encode(canonical_sha),
    @utf8.encode(expected_hex),
  )
  if !digest_ok {
    return Err(
      AuditApprovalMismatch(
        field="audit_approval_sha256",
        expected=canonical_sha,
        actual=expected_hex,
      ),
    )
  }
  if record.decision != Approved {
    return Err(
      AuditApprovalRejected(
        "audit approval decision must be exact APPROVED, got " +
        record.decision.as_str(),
      ),
    )
  }
  let subject_ok = record.subject == expected_subject
  if !subject_ok {
    return Err(
      AuditApprovalMismatch(
        field="subject",
        expected=expected_subject,
        actual=record.subject,
      ),
    )
  }
  let tree_ok = record.tree_oid == expected_tree_oid
  if !tree_ok {
    return Err(
      AuditApprovalMismatch(
        field="tree_oid",
        expected=expected_tree_oid,
        actual=record.tree_oid,
      ),
    )
  }
  if !@proofs.q01_audit_approval_binding_ok(
      true,
      digest_ok,
      record.decision.code(),
      subject_ok,
      tree_ok,
      record.round,
    ) {
    return Err(
      AuditApprovalRejected("structured audit approval proof guard failed"),
    )
  }
  Ok(record)
}

///|
/// Q01-12 / Q01-13: Stage Gate verdict check — rejects any `evidence` (or `run-open`) receipt
/// presented in place of a coordinator-issued `gate` verdict receipt, and re-verifies issuer,
/// digest, TrustCatalog, and structured audit approval binding.
/// Backed directly by `@proofs.q01_stage_gate_accepts_receipt` and `@proofs.q01_audit_approval_binding_ok`.
pub fn GateVerifier::require_stage_gate_verdict(
  self : GateVerifier,
  verified : VerifiedReceipt,
) -> Result[GateVerdictReadout, ReceiptError] {
  let rec = verified.receipt
  let issuer_ok = match
    self.issuers.verify_issuer_for_kind(rec.issuer(), rec.kind()) {
    Ok(_) => true
    Err(_) => false
  }
  let digest_ok = match rec.verify_self_digest() {
    Ok(_) => true
    Err(_) => false
  }
  let trust_ok = match self.trust_catalog.verify_receipt_trust(rec) {
    Ok(_) => true
    Err(_) => false
  }
  let approval_ok = match rec.gate_binding() {
    None => false
    Some(gb) => {
      let valid_rec = gb.audit_approval.validate() is Ok(_)
      let expected_sha = gb.audit_approval.digest_sha256()
      let declared_sha = extract_sha256_hex(gb.audit_approval_sha256)
      let digest_match = is_raw_sha256_hex(declared_sha) &&
        constant_time_eq_bytes(
          @utf8.encode(expected_sha),
          @utf8.encode(declared_sha),
        )
      @proofs.q01_audit_approval_binding_ok(
        valid_rec,
        digest_match,
        gb.audit_approval.decision.code(),
        gb.audit_approval.subject == rec.row(),
        gb.audit_approval.tree_oid == rec.tree(),
        gb.audit_approval.round,
      )
    }
  }
  if @proofs.q01_stage_gate_accepts_receipt(
      rec.kind().code(),
      rec.issuer().role.code(),
      issuer_ok,
      digest_ok,
      trust_ok,
      approval_ok,
    ) {
    Ok(read_verified_outcome(verified))
  } else {
    match rec.kind() {
      Evidence =>
        Err(
          EvidenceNotAllowedAsGateVerdict(
            "lane-issued evidence receipt " +
            rec.receipt_sha256() +
            " cannot serve as a stage gate verdict",
          ),
        )
      RunOpen =>
        Err(
          RunOpenNotAllowedAsGateVerdict(
            "run-open receipt " +
            rec.receipt_sha256() +
            " is a run root, not a stage gate verdict",
          ),
        )
      Gate =>
        if !approval_ok {
          Err(
            AuditApprovalRejected(
              "gate receipt " +
              rec.receipt_sha256() +
              " lacks valid subject-and-tree AuditApprovalRecord binding",
            ),
          )
        } else {
          Err(
            UnauthorizedIssuer(
              issuer_id=rec.issuer().id,
              role=rec.issuer().role.as_str(),
              kind=rec.kind().as_str(),
            ),
          )
        }
    }
  }
}

///|
/// Replay request passed to a `ReplayVerifier` implementation (Q01-13, Q06-09).
#derive(Eq, Debug)
pub(all) struct ReplayRequest {
  tree : String
  toolchain_digest : String
  row : String
  method_name : String
  backend : String
  evidence_receipt_sha256 : String
  expected_result : EvidenceVerdict
  expected_level : EvidenceLevel
}

///|
/// Deterministic replay outcome returned by a `ReplayVerifier` (Q01-13, Q06-09).
#derive(Eq, Debug)
pub(all) struct ReplayOutcome {
  tree : String
  toolchain_digest : String
  result : EvidenceVerdict
  evidence_level : EvidenceLevel
  replay_log_bytes : Bytes
  replay_log_sha256 : String
}

///|
/// Core `ReplayVerifier` interface decoupled from DBOS (Q01-13, Q06-09).
pub(open) trait ReplayVerifier {
  replay(Self, ReplayRequest) -> Result[ReplayOutcome, ReceiptError]
}

///|
/// Issue the sole parentless `run-open` root Receipt (Q01-06, Q01-07, Q01-14).
pub fn issue_run_open_receipt(
  issuer~ : ReceiptIssuer,
  registry~ : IssuerRegistry,
  tree~ : String,
  toolchain_digest~ : String,
  checker_digest~ : String,
  row~ : String,
  target~ : String,
  claim~ : String,
  budget~ : String,
  min_requirements_sha256~ : String,
  limits~ : ReceiptLimits,
  provenance~ : ReceiptProvenance,
  reads? : Array[ReadEntry] = [],
  attachments? : Array[AttachmentRef] = [],
  extensions? : Array[ExtensionSlot] = [],
) -> Result[ReceiptV2, ReceiptError] {
  match registry.verify_issuer_for_kind(issuer, RunOpen) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  ReceiptV2::create(
    kind=RunOpen,
    result=Passed,
    evidence_level=L0,
    tree~,
    dirty_count=0,
    row~,
    method_name="run-open",
    backend="master-coordinator",
    checker_digest~,
    toolchain_digest~,
    limits~,
    reads~,
    attachments~,
    per_goal_axioms=[],
    named_assumptions=[],
    issuer~,
    provenance~,
    reference_subject=None,
    extensions~,
    parent_digests=[],
    gate_binding=None,
    run_open_binding=Some({ target, claim, budget, min_requirements_sha256 }),
  )
}

///|
/// Q01-04, SF90-02: Authoritative Q01 gate evidence aggregator shared by BOTH
/// `issue_gate_receipt` and downstream stage-gate verifiers (e.g. MARS Q14).
/// Rejects empty evidence lists, any non-`Evidence` receipt, any non-passing
/// status (`Failed`, `Timeout`, `Unknown`, `Unsupported`, `Cancelled`), any
/// nonzero `exit_code`, any dirty tree (`dirty_count != 0`), or any cross-tree
/// / cross-toolchain disagreement across contributors.
/// Returns `(aggregated_verdict, min_evidence_level)` where `Proved` holds iff
/// EVERY contributor is `Proved` (otherwise `Passed`), and `min_evidence_level`
/// is the minimum lattice rank across all contributors.
pub fn aggregate_gate_evidence(
  evidence_receipts : Array[VerifiedReceipt],
) -> Result[(EvidenceVerdict, EvidenceLevel), ReceiptError] {
  if evidence_receipts.is_empty() {
    return Err(
      GateIssuanceRejected(
        "gate receipt must bind at least one verified evidence receipt",
      ),
    )
  }
  let first = evidence_receipts[0].receipt
  let gate_tree = first.tree()
  let gate_tc = first.toolchain_digest()
  let mut gate_result : EvidenceVerdict = Proved
  let mut gate_level : EvidenceLevel = first.evidence_level()
  for idx = 0; idx < evidence_receipts.length(); idx = idx + 1 {
    let ev = evidence_receipts[idx].receipt
    if ev.kind() != Evidence {
      return Err(
        GateIssuanceRejected(
          "gate can only bind evidence receipts, got " + ev.kind().as_str(),
        ),
      )
    }
    if !ev.result().is_passing() {
      return Err(
        GateIssuanceRejected(
          "cannot issue gate receipt from non-passing evidence verdict: " +
          ev.result().as_str(),
        ),
      )
    }
    if ev.provenance().exit_code != 0 {
      return Err(
        GateIssuanceRejected(
          "cannot issue gate receipt from non-zero evidence exit_code=" +
          ev.provenance().exit_code.to_string(),
        ),
      )
    }
    if ev.result() == Passed {
      gate_result = Passed
    }
    if ev.evidence_level().to_rank() < gate_level.to_rank() {
      gate_level = ev.evidence_level()
    }
    if ev.dirty_count() != 0 {
      return Err(
        GateIssuanceRejected(
          "cannot issue gate for dirty tree (dirty_count=" +
          ev.dirty_count().to_string() +
          ")",
        ),
      )
    }
    if ev.tree() != gate_tree {
      return Err(
        ReplayMismatch(field="tree", expected=gate_tree, actual=ev.tree()),
      )
    }
    if ev.toolchain_digest() != gate_tc {
      return Err(
        ReplayMismatch(
          field="toolchain_digest",
          expected=gate_tc,
          actual=ev.toolchain_digest(),
        ),
      )
    }
  }
  Ok((gate_result, gate_level))
}

///|
/// Q01-04, SF90-02: Recompute the authoritative `(verdict, min_level)` across
/// ALL bound verified evidence receipts via `aggregate_gate_evidence` and verify
/// that `gate_receipt` neither overstates its `evidence_level` nor overstates
/// its `result` (e.g., claiming `proved` when any contributor is `passed`), and
/// agrees on `tree` and `toolchain_digest`.
pub fn check_gate_claims_against_evidence(
  gate_receipt : ReceiptV2,
  evidence_receipts : Array[VerifiedReceipt],
) -> Result[(EvidenceVerdict, EvidenceLevel), ReceiptError] {
  if gate_receipt.kind() != Gate {
    return Err(
      GateIssuanceRejected(
        "expected Gate receipt for evidence aggregation check, got " +
        gate_receipt.kind().as_str(),
      ),
    )
  }
  if !gate_receipt.result().is_passing() ||
    gate_receipt.provenance().exit_code != 0 {
    return Err(
      GateIssuanceRejected(
        "gate receipt itself has non-passing result='" +
        gate_receipt.result().as_str() +
        "' or exit_code=" +
        gate_receipt.provenance().exit_code.to_string(),
      ),
    )
  }
  let (agg_result, agg_level) = match
    aggregate_gate_evidence(evidence_receipts) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let first = evidence_receipts[0].receipt
  if gate_receipt.tree() != first.tree() {
    return Err(
      ReplayMismatch(
        field="tree",
        expected=first.tree(),
        actual=gate_receipt.tree(),
      ),
    )
  }
  if gate_receipt.toolchain_digest() != first.toolchain_digest() {
    return Err(
      ReplayMismatch(
        field="toolchain_digest",
        expected=first.toolchain_digest(),
        actual=gate_receipt.toolchain_digest(),
      ),
    )
  }
  if gate_receipt.evidence_level().to_rank() > agg_level.to_rank() {
    return Err(
      GateIssuanceRejected(
        "gate receipt overstates evidence_level='" +
        gate_receipt.evidence_level().as_str() +
        "' above aggregated minimum contributor level='" +
        agg_level.as_str() +
        "'",
      ),
    )
  }
  if gate_receipt.result() == Proved && agg_result != Proved {
    return Err(
      GateIssuanceRejected(
        "gate receipt overstates result='proved' above aggregated contributor verdict='" +
        agg_result.as_str() +
        "'",
      ),
    )
  }
  Ok((agg_result, agg_level))
}

///|
/// Q01-13 / Q01-08 / Q01-14: Master coordinator gate issuance requiring a matching
/// `ReplayVerifier` replay on the identical tree and `ToolchainDigest` for every bound
/// evidence Receipt, verified replay log digest, a resolved structured `AuditApprovalRecord`
/// bound by SHA-256 to this exact subject (`row`) and `tree_oid` with exact `AuditDecision::Approved`,
/// clean tree, sorted evidence digests, and a single valid parent (`gate` or `run-open`).
pub fn[V : ReplayVerifier] issue_gate_receipt(
  verifier~ : V,
  issuer~ : ReceiptIssuer,
  registry~ : IssuerRegistry,
  evidence_receipts~ : Array[VerifiedReceipt],
  parent_receipt~ : VerifiedReceipt,
  audit_approval_sha256~ : String,
  row~ : String,
  method_name~ : String,
  backend~ : String,
  checker_digest~ : String,
  limits~ : ReceiptLimits,
  provenance~ : ReceiptProvenance,
  attachment_store~ : AttachmentStore,
  per_goal_axioms? : Array[GoalAxioms] = [],
  named_assumptions? : Array[String] = [],
  reference_subject? : ReferenceSubject? = None,
  extensions? : Array[ExtensionSlot] = [],
) -> Result[ReceiptV2, ReceiptError] {
  match registry.verify_issuer_for_kind(issuer, Gate) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if evidence_receipts.length() == 0 {
    return Err(
      GateIssuanceRejected("gate receipt requires at least one evidence receipt"),
    )
  }
  let parent_kind = parent_receipt.receipt.kind()
  let parent_valid = parent_kind == Gate || parent_kind == RunOpen
  if !parent_valid {
    return Err(
      InvalidParentChain(
        "gate parent must be gate or run-open, got " + parent_kind.as_str(),
      ),
    )
  }
  let first = evidence_receipts[0].receipt
  let gate_tree = first.tree()
  let gate_tc = first.toolchain_digest()
  let resolved_approval = match
    resolve_and_verify_audit_approval(
      attachment_store~,
      audit_approval_sha256~,
      expected_subject=row,
      expected_tree_oid=gate_tree,
    ) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let resolved_approval_sha = resolved_approval.digest_sha256()
  let audit_approved = @proofs.q01_audit_approval_binding_ok(
    true,
    true,
    resolved_approval.decision.code(),
    resolved_approval.subject == row,
    resolved_approval.tree_oid == gate_tree,
    resolved_approval.round,
  )
  if !audit_approved {
    return Err(
      AuditApprovalRejected("structured audit approval binding guard failed"),
    )
  }
  let (gate_result, gate_level) = match
    aggregate_gate_evidence(evidence_receipts) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ev_digests : Array[String] = []
  let combined_reads : Array[ReadEntry] = []
  let merged_axioms : Array[GoalAxioms] = []
  for ga in per_goal_axioms {
    merged_axioms.push(ga)
  }
  let merged_assumptions : Array[String] = []
  for a in named_assumptions {
    merged_assumptions.push(a)
  }
  let replay_attachments : Array[AttachmentRef] = []
  let replay_log_manifest = StringBuilder()
  let mut single_replay_sha = ""
  for idx = 0; idx < evidence_receipts.length(); idx = idx + 1 {
    let ev = evidence_receipts[idx].receipt
    for ga in ev.per_goal_axioms() {
      merged_axioms.push(ga)
    }
    for a in ev.named_assumptions() {
      merged_assumptions.push(a)
    }
    let req : ReplayRequest = {
      tree: ev.tree(),
      toolchain_digest: ev.toolchain_digest(),
      row: ev.row(),
      method_name: ev.method_name(),
      backend: ev.backend(),
      evidence_receipt_sha256: ev.receipt_sha256(),
      expected_result: ev.result(),
      expected_level: ev.evidence_level(),
    }
    let outcome = match verifier.replay(req) {
      Ok(o) => o
      Err(e) => return Err(e)
    }
    let actual_log_sha = fixed_bytes_to_hex(
      sha256_bytes(outcome.replay_log_bytes),
    )
    let declared_log_sha = extract_sha256_hex(outcome.replay_log_sha256)
    let log_ok = constant_time_eq_bytes(
      @utf8.encode(actual_log_sha),
      @utf8.encode(declared_log_sha),
    )
    let same_tree = outcome.tree == ev.tree()
    let same_tc = outcome.toolchain_digest == ev.toolchain_digest()
    let same_verdict = outcome.result == ev.result()
    let same_level = outcome.evidence_level == ev.evidence_level()
    if !@proofs.q01_gate_issuance_replay_ok(
        true,
        ev.dirty_count(),
        same_tree,
        same_tc,
        same_verdict,
        same_level,
        log_ok,
        audit_approved,
        evidence_receipts.length(),
        parent_valid,
      ) {
      if !same_tree {
        return Err(
          ReplayMismatch(field="tree", expected=ev.tree(), actual=outcome.tree),
        )
      }
      if !same_tc {
        return Err(
          ReplayMismatch(
            field="toolchain_digest",
            expected=ev.toolchain_digest(),
            actual=outcome.toolchain_digest,
          ),
        )
      }
      if !same_verdict {
        return Err(
          ReplayMismatch(
            field="result",
            expected=ev.result().as_str(),
            actual=outcome.result.as_str(),
          ),
        )
      }
      if !same_level {
        return Err(
          ReplayMismatch(
            field="evidence_level",
            expected=ev.evidence_level().as_str(),
            actual=outcome.evidence_level.as_str(),
          ),
        )
      }
      if !log_ok {
        return Err(
          AttachmentDigestMismatch(
            name="replay_log",
            expected=declared_log_sha,
            actual=actual_log_sha,
          ),
        )
      }
      return Err(GateIssuanceRejected("replay verification guard failed"))
    }
    let att_ref = attachment_store.store_bytes(
      name="replay-log-" + idx.to_string(),
      media_type="text/plain",
      outcome.replay_log_bytes,
    )
    replay_attachments.push(att_ref)
    single_replay_sha = att_ref.sha256
    replay_log_manifest.write_string(ev.receipt_sha256())
    replay_log_manifest.write_char(':')
    replay_log_manifest.write_string(att_ref.sha256)
    replay_log_manifest.write_char('\n')
    ev_digests.push(ev.receipt_sha256())
    for r in ev.reads() {
      combined_reads.push(r)
    }
  }
  let replay_log_sha256 = if evidence_receipts.length() == 1 {
    single_replay_sha
  } else {
    let manifest_att = attachment_store.store_utf8(
      name="replay-log-manifest",
      media_type="text/plain",
      replay_log_manifest.to_string(),
    )
    replay_attachments.push(manifest_att)
    manifest_att.sha256
  }
  let sorted_ev_digests = sort_strings_lex(ev_digests, dedup=true)
  ReceiptV2::create(
    kind=Gate,
    result=gate_result,
    evidence_level=gate_level,
    tree=gate_tree,
    dirty_count=0,
    row~,
    method_name~,
    backend~,
    checker_digest~,
    toolchain_digest=gate_tc,
    limits~,
    reads=combined_reads,
    attachments=replay_attachments,
    per_goal_axioms=merged_axioms,
    named_assumptions=merged_assumptions,
    issuer~,
    provenance~,
    reference_subject~,
    extensions~,
    parent_digests=[parent_receipt.receipt.receipt_sha256()],
    gate_binding=Some({
      evidence_digests: sorted_ev_digests,
      replay_log_sha256,
      audit_approval: resolved_approval,
      audit_approval_sha256: resolved_approval_sha,
    }),
    run_open_binding=None,
  )
}

///|
/// Q01-14: Pure parent-graph verifier enforcing:
/// - Exactly ONE parentless `run-open` root (`parent_digests.length() == 0`)
/// - Every `gate` has EXACTLY ONE existing parent of kind `gate` or `run-open`
/// - Zero cycles (self-loops or multi-node cycles) and zero dangling or `evidence` parents
/// Backed directly by `@proofs.q01_single_parent_link_valid`.
pub fn verify_gate_parent_graph(
  nodes : Array[(String, ReceiptKind, Array[String])],
) -> Result[String, ReceiptError] {
  if nodes.length() == 0 {
    return Err(InvalidParentChain("empty gate receipt chain"))
  }
  let kind_by_digest : Map[String, ReceiptKind] = Map([])
  let parents_by_digest : Map[String, Array[String]] = Map([])
  let mut root_count = 0
  let mut root_sha = ""
  for node in nodes {
    let (sha, kind, parents) = node
    if kind_by_digest.contains(sha) {
      return Err(InvalidParentChain("duplicate receipt digest in chain: " + sha))
    }
    kind_by_digest[sha] = kind
    parents_by_digest[sha] = parents
    if kind == RunOpen {
      let pcount = parents.length()
      if !@proofs.q01_single_parent_link_valid(2, pcount, -1, false, false) {
        return Err(
          InvalidParentChain("run-open root must have zero parent digests"),
        )
      }
      root_count = root_count + 1
      root_sha = sha
    }
  }
  if root_count != 1 {
    return Err(
      InvalidParentChain(
        "gate chain requires exactly 1 run-open root, found " +
        root_count.to_string(),
      ),
    )
  }
  for node in nodes {
    let (sha, kind, parents) = node
    if kind != Gate {
      continue
    }
    let pcount = parents.length()
    if pcount != 1 {
      ignore(@proofs.q01_single_parent_link_valid(1, pcount, -1, false, false))
      return Err(
        InvalidParentChain(
          "gate receipt " +
          sha +
          " must have exactly 1 parent, got " +
          pcount.to_string(),
        ),
      )
    }
    let immediate_parent = parents[0]
    let (parent_exists, parent_kind_code) = match
      kind_by_digest.get(immediate_parent) {
      None => (false, -1)
      Some(pk) => (true, pk.code())
    }
    let visited : Map[String, Bool] = Map([])
    visited[sha] = true
    let mut cur = immediate_parent
    let mut is_cycle = false
    let mut reached_root = false
    let mut steps = 0
    let max_steps = nodes.length() + 1
    while steps < max_steps {
      steps = steps + 1
      if visited.contains(cur) {
        is_cycle = true
        break
      }
      visited[cur] = true
      match kind_by_digest.get(cur) {
        None => break
        Some(nk) =>
          match nk {
            RunOpen => {
              reached_root = cur == root_sha
              break
            }
            Gate =>
              match parents_by_digest.get(cur) {
                Some(np) =>
                  if np.length() == 1 {
                    cur = np[0]
                  } else {
                    break
                  }
                None => break
              }
            Evidence => break
          }
      }
    }
    if !@proofs.q01_single_parent_link_valid(
        1, pcount, parent_kind_code, parent_exists, is_cycle,
      ) {
      if !parent_exists {
        return Err(
          InvalidParentChain(
            "dangling parent digest " +
            immediate_parent +
            " referenced by gate " +
            sha,
          ),
        )
      }
      if parent_kind_code == 0 {
        return Err(
          InvalidParentChain(
            "gate " + sha + " parent digest points to an evidence receipt",
          ),
        )
      }
      if is_cycle {
        return Err(
          InvalidParentChain("cycle detected in gate parent chain at " + sha),
        )
      }
      return Err(InvalidParentChain("invalid parent link on gate " + sha))
    }
    if !reached_root {
      return Err(
        InvalidParentChain(
          "gate " + sha + " does not trace to unique run-open root",
        ),
      )
    }
  }
  Ok(root_sha)
}

///|
/// Q01-14: Verify a single-parent gate receipt chain (self-digests + parent graph).
/// Returns the unique `run-open` root SHA-256 on success.
pub fn verify_gate_chain(
  receipts : Array[ReceiptV2],
) -> Result[String, ReceiptError] {
  let nodes : Array[(String, ReceiptKind, Array[String])] = []
  for r in receipts {
    match r.verify_self_digest() {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
    nodes.push((r.receipt_sha256(), r.kind(), r.parent_digests()))
  }
  verify_gate_parent_graph(nodes)
}

///|
/// Parse raw receipt bytes and validate the single-parent gate chain end-to-end (Q01-14).
pub fn verify_gate_chain_bytes(
  raw_receipts : Array[Bytes],
) -> Result[String, ReceiptError] {
  let parsed : Array[ReceiptV2] = []
  for raw in raw_receipts {
    match parse_receipt_v2_bytes(raw) {
      Ok(r) => parsed.push(r)
      Err(e) => return Err(e)
    }
  }
  verify_gate_chain(parsed)
}

///|
/// Q01-15 & Q01-16: Verify whether a cached Receipt is fresh and complete against
/// the current filesystem read digests and the required input set.
/// Fail-closed via `@proofs.q01_cache_hit_allowed`:
/// - Rejects non-servable verdicts (`timeout`, `unknown`, `unsupported`, `cancelled`, `tool-error`)
/// - Rejects any unhashed/malformed read entry (`Q01-16`)
/// - Rejects any omitted required input or empty/truncated read set (`Q01-16`)
/// - Rejects any recorded read whose SHA-256 changed or disappeared (`Q01-15`)
pub fn verify_cache_freshness(
  cached : ReceiptV2,
  current_reads : Array[ReadEntry],
  required_inputs : Array[String],
) -> Result[Unit, ReceiptError] {
  let verdict_code = cached.result().code()
  if !@proofs.q01_verdict_is_cache_servable(verdict_code) {
    return Err(CacheNonServableVerdict(cached.result().as_str()))
  }
  let recorded = cached.reads()
  let recorded_map : Map[String, String] = Map([])
  let mut all_reads_hashed = true
  let mut bad_read_path = ""
  for r in recorded {
    let h = extract_sha256_hex(r.sha256)
    if r.path.length() == 0 || !is_raw_sha256_hex(h) {
      all_reads_hashed = false
      bad_read_path = r.path
    } else {
      recorded_map[r.path] = h
    }
  }
  let current_map : Map[String, String] = Map([])
  for c in current_reads {
    let h = extract_sha256_hex(c.sha256)
    if c.path.length() == 0 || !is_raw_sha256_hex(h) {
      all_reads_hashed = false
      bad_read_path = c.path
    } else {
      current_map[c.path] = h
    }
  }
  // Q01-16: check every required input is present in BOTH recorded reads AND current reads.
  let mut all_required_covered = true
  let mut missing_required = ""
  for req_path in required_inputs {
    if !recorded_map.contains(req_path) {
      all_required_covered = false
      missing_required = req_path
      break
    }
    if !current_map.contains(req_path) {
      all_required_covered = false
      missing_required = req_path + " (missing from current reads)"
      break
    }
  }
  // Q01-15: check every recorded read matches current digest byte-for-byte.
  let mut all_reads_unchanged = true
  let mut changed_path = ""
  let mut expected_hash = ""
  let mut actual_hash = ""
  for r in recorded {
    let rec_h = extract_sha256_hex(r.sha256)
    match current_map.get(r.path) {
      None => {
        all_reads_unchanged = false
        changed_path = r.path
        expected_hash = rec_h
        actual_hash = "<missing>"
        break
      }
      Some(cur_h) =>
        if !constant_time_eq_bytes(@utf8.encode(rec_h), @utf8.encode(cur_h)) {
          all_reads_unchanged = false
          changed_path = r.path
          expected_hash = rec_h
          actual_hash = cur_h
          break
        }
    }
  }
  let allowed = @proofs.q01_cache_hit_allowed(
    verdict_code,
    required_inputs.length(),
    recorded.length(),
    all_required_covered,
    all_reads_hashed,
    all_reads_unchanged,
  )
  if allowed {
    Ok(())
  } else if !all_reads_hashed {
    Err(
      CacheUnhashedRead(
        "cached receipt has unhashed or malformed read entry: " + bad_read_path,
      ),
    )
  } else if !all_required_covered ||
    recorded.length() < required_inputs.length() {
    Err(
      CacheIncompleteReadSet(
        "cached receipt read set omits required input: " + missing_required,
      ),
    )
  } else if !all_reads_unchanged {
    Err(
      CacheReadChanged(
        path=changed_path,
        expected=expected_hash,
        actual=actual_hash,
      ),
    )
  } else {
    Err(CacheIncompleteReadSet("cache freshness proof guard rejected reuse"))
  }
}

///|
/// Outcome of looking up a cached `silverfire-evidence/2` Receipt (Q01-15, Q01-16).
#derive(Eq, Debug)
pub(all) enum CacheLookupResult {
  CacheHit(VerifiedReceipt)
  CacheMiss(String)
  CacheInvalidated(ReceiptError)
}

///|
/// Fail-closed read-set aware Receipt cache for `silverfire-evidence/2` (Q01-15, Q01-16).
pub struct ReceiptCacheV2 {
  priv entries : Map[String, VerifiedReceipt]
}

///|
pub fn ReceiptCacheV2::new() -> ReceiptCacheV2 {
  { entries: Map([]) }
}

///|
pub fn ReceiptCacheV2::size(self : ReceiptCacheV2) -> Int {
  self.entries.length()
}

///|
/// Store a verified `Evidence` Receipt if its verdict is deterministic and cache-servable.
pub fn ReceiptCacheV2::store(
  self : ReceiptCacheV2,
  cache_key : String,
  verified : VerifiedReceipt,
) -> Result[Unit, ReceiptError] {
  if verified.receipt.kind() != Evidence {
    return Err(
      InvalidFieldValue(
        field="kind",
        detail="receipt cache stores evidence receipts only",
      ),
    )
  }
  if !verified.receipt.result().is_cache_servable() {
    return Err(CacheNonServableVerdict(verified.receipt.result().as_str()))
  }
  self.entries[cache_key] = verified
  Ok(())
}

///|
/// Look up a cached Receipt, invalidating and evicting the entry immediately if ANY read
/// changed (Q01-15) or if the read set is incomplete / unhashed (Q01-16).
pub fn ReceiptCacheV2::lookup(
  self : ReceiptCacheV2,
  cache_key : String,
  current_reads~ : Array[ReadEntry],
  required_inputs~ : Array[String],
) -> CacheLookupResult {
  let cached = match self.entries.get(cache_key) {
    None => return CacheMiss(cache_key)
    Some(v) => v
  }
  match verify_cache_freshness(cached.receipt, current_reads, required_inputs) {
    Ok(_) => CacheHit(cached)
    Err(reason) => {
      self.entries.remove(cache_key)
      CacheInvalidated(reason)
    }
  }
}
