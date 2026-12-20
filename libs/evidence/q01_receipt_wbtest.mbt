///|
/// Comprehensive positive and negative executable tests for Silverfire v1.0.0
/// Receipt Envelope & Verification Core (`Q01-01` through `Q01-16`).

///|
fn q01_test_tree() -> String {
  "3450094c0123456789abcdef0123456789abcdef"
}

///|
fn q01_test_sha(ch : String) -> String {
  ch.repeat(64)
}

///|
fn q01_test_limits() -> ReceiptLimits {
  { timeout_s: 60, memory_mb: Some(2048), cpu_cores: Some(4) }
}

///|
fn q01_test_provenance() -> ReceiptProvenance {
  {
    started_at: "2026-12-19T05:00:00Z",
    finished_at: "2026-12-19T05:00:03Z",
    exit_code: 0,
    tool: "moon-prove",
    command: ["moon", "prove", "--frozen", "libs/evidence/proofs"],
    host: "tyr",
  }
}

///|
fn q01_test_registry() -> IssuerRegistry {
  let reg = IssuerRegistry::new()
  reg.register_backend_lane("lane-engine-1")
  reg.register_master_coordinator("master-coord-w8")
  reg
}

///|
fn q01_test_catalog() -> TrustCatalog {
  let cat = TrustCatalog::new(
    catalog_name="LeanRuntime-v4.35.0",
    catalog_sha256=q01_test_sha("c"),
  )
  cat.add_entry(
    goal="Q01-01",
    allowed_axioms=["propext", "Classical.choice", "Quot.sound"],
    allowed_assumptions=["A2-SHA256-CR"],
  )
  cat.add_entry(
    goal="Q01-11",
    allowed_axioms=["propext", "Classical.choice", "Quot.sound"],
    allowed_assumptions=["A1-ECDLP", "A2-SHA256-CR"],
  )
  cat
}

///|
fn q01_test_read_store() -> ReadStore {
  let rs = ReadStore::new()
  ignore(
    rs.store_utf8(
      path="libs/evidence/q01_types.mbt",
      "pub const SCHEMA_EVIDENCE_V2 = \"silverfire-evidence/2\"\n",
    ),
  )
  ignore(
    rs.store_utf8(
      path="libs/evidence/q01_gate.mbt",
      "pub struct GateVerifier {}\n",
    ),
  )
  rs
}

///|
fn q01_default_reads() -> Array[ReadEntry] {
  q01_test_read_store().to_read_entries()
}

///|
/// Recompute and substitute `receipt_sha256` on a mutated receipt JSON so schema/payload
/// negative controls exercise a self-digest-consistent envelope.
fn q01_rehash_receipt_json(mutated_json : String) -> String {
  let (root, header) = match parse_structural_receipt_json(mutated_json) {
    Ok(v) => v
    Err(e) =>
      abort("q01_rehash_receipt_json parse failed: " + @debug.to_string(e))
  }
  let body = canonicalize_receipt_body_from_root(root)
  let new_sha = sha256_utf8_hex(body)
  mutated_json.replace(
    old="\"receipt_sha256\":" + json_string(header.claimed_receipt_sha256),
    new="\"receipt_sha256\":" + json_string(new_sha),
  )
}

///|
fn q01_make_evidence_receipt(
  store : AttachmentStore,
  row? : String = "Q01-01",
  result? : EvidenceVerdict = Proved,
  level? : EvidenceLevel = L2,
  dirty_count? : Int = 0,
  reads? : Array[ReadEntry] = q01_default_reads(),
  per_goal_axioms? : Array[GoalAxioms] = [
    { goal: "Q01-01", axioms: ["propext", "Quot.sound"] },
  ],
  named_assumptions? : Array[String] = ["A2-SHA256-CR"],
  reference_subject? : ReferenceSubject? = None,
  extensions? : Array[ExtensionSlot] = [],
) -> ReceiptV2 {
  let stdout_ref = store.store_utf8(
    name="stdout.log",
    media_type="text/plain",
    "Succeeded: 8 goals proved\n",
  )
  let stderr_ref = store.store_utf8(
    name="stderr.log",
    media_type="text/plain",
    "",
  )
  match
    ReceiptV2::create(
      kind=Evidence,
      result~,
      evidence_level=level,
      tree=q01_test_tree(),
      dirty_count~,
      row~,
      method_name="moon-prove",
      backend="moon prove",
      checker_digest="sha256:" + q01_test_sha("d"),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      limits=q01_test_limits(),
      reads~,
      attachments=[stdout_ref, stderr_ref],
      per_goal_axioms~,
      named_assumptions~,
      issuer={ id: "lane-engine-1", role: BackendLane },
      provenance=q01_test_provenance(),
      reference_subject~,
      extensions~,
    ) {
    Ok(r) => r
    Err(e) => abort("failed to construct test receipt: " + @debug.to_string(e))
  }
}

///|
fn q01_store_test_approval(
  store : AttachmentStore,
  subject? : String = "Q01-01",
  tree_oid? : String = q01_test_tree(),
  decision? : AuditDecision = Approved,
  approval_id? : String = "SF-30-w1-r2-Q01-01",
  round? : Int = 1,
) -> (AuditApprovalRecord, String) {
  let rec : AuditApprovalRecord = {
    approval_id,
    subject,
    tree_oid,
    decision,
    auditor_id: "sf-astra-audit",
    round,
    report_sha256: q01_test_sha("b"),
  }
  let att = match store.store_audit_approval(rec) {
    Ok(a) => a
    Err(e) =>
      abort("failed to store test audit approval: " + @debug.to_string(e))
  }
  (rec, att.sha256)
}

///|
struct MockReplayVerifier {
  override_tree : String?
  override_toolchain : String?
  override_result : EvidenceVerdict?
  override_level : EvidenceLevel?
  corrupt_log_digest : Bool
}

///|
impl ReplayVerifier for MockReplayVerifier with replay(self, req) {
  let log_bytes = @utf8.encode(
    "replay ok for " + req.evidence_receipt_sha256 + " on " + req.tree,
  )
  let log_sha = if self.corrupt_log_digest {
    q01_test_sha("0")
  } else {
    fixed_bytes_to_hex(sha256_bytes(log_bytes))
  }
  Ok({
    tree: match self.override_tree {
      Some(t) => t
      None => req.tree
    },
    toolchain_digest: match self.override_toolchain {
      Some(tc) => tc
      None => req.toolchain_digest
    },
    result: match self.override_result {
      Some(r) => r
      None => req.expected_result
    },
    evidence_level: match self.override_level {
      Some(l) => l
      None => req.expected_level
    },
    replay_log_bytes: log_bytes,
    replay_log_sha256: log_sha,
  })
}

///|
/// Q01-01: Positive and negative tests for `silverfire-evidence/2` versioned schema.
test "Q01-01: emit/parse silverfire-evidence/2 and reject legacy/missing schema" {
  let store = AttachmentStore::new()
  let rec = q01_make_evidence_receipt(store)
  assert_eq(rec.schema(), SCHEMA_EVIDENCE_V2)
  assert_eq(rec.schema(), "silverfire-evidence/2")
  let bytes = rec.to_canonical_bytes()
  let parsed = parse_receipt_v2_bytes(bytes)
  assert_eq(parsed, Ok(rec))
  // Negative control 1: legacy moonbit-evidence/1 schema rejected
  let json = rec.to_canonical_json()
  let legacy = json.replace(
    old="\"schema\":\"silverfire-evidence/2\"",
    new="\"schema\":\"moonbit-evidence/1\"",
  )
  assert_eq(
    parse_receipt_v2_json(legacy),
    Err(InvalidReceiptSchema("moonbit-evidence/1")),
  )
  // Negative control 2: missing schema field rejected
  let no_schema = json.replace(
    old=",\"schema\":\"silverfire-evidence/2\"",
    new="",
  )
  assert_eq(
    parse_receipt_v2_json(no_schema),
    Err(InvalidReceiptSchema("<missing>")),
  )
}

///|
/// Q01-02: Content-addressed SHA-256 tool output attachments and tamper rejection.
test "Q01-02: content-addressed sha256 attachments verify intact and reject tampering" {
  let store = AttachmentStore::new()
  let log_text = "stdout: proved 8/8 goals\n"
  let att = store.store_utf8(
    name="stdout.log",
    media_type="text/plain",
    log_text,
  )
  assert_eq(att.sha256, sha256_utf8_hex(log_text))
  assert_eq(att.byte_length, @utf8.encode(log_text).length())
  assert_eq(store.verify_ref(att), Ok(@utf8.encode(log_text)))
  // Negative control 1: tampered same-length attachment bytes rejected by sha256 check
  let tampered = @utf8.encode("stdout: proved 9/8 goals\n")
  store.put_unverified_raw(att.sha256, tampered)
  match store.verify_ref(att) {
    Err(AttachmentDigestMismatch(name~, expected~, actual~)) => {
      assert_eq(name, "stdout.log")
      assert_eq(expected, att.sha256)
      assert_true(actual != expected)
    }
    other =>
      abort("expected AttachmentDigestMismatch, got " + @debug.to_string(other))
  }
  // Negative control 2: tampered different-length attachment bytes rejected
  store.put_unverified_raw(att.sha256, @utf8.encode("short"))
  assert_true(store.verify_ref(att) is Err(AttachmentLengthMismatch(..)))
  // Negative control 3: missing attachment rejected
  let missing_att : AttachmentRef = {
    name: "missing.log",
    media_type: "text/plain",
    sha256: q01_test_sha("f"),
    byte_length: 10,
  }
  assert_true(store.verify_ref(missing_att) is Err(AttachmentMissing(_)))
}

///|
/// Q01-03: All 10 core execution metadata fields present and missing-field rejection.
test "Q01-03: ten core execution metadata fields validate and missing fields fail" {
  let store = AttachmentStore::new()
  let rec = q01_make_evidence_receipt(store)
  assert_eq(rec.result(), Proved)
  assert_eq(rec.evidence_level(), L2)
  assert_eq(rec.tree(), q01_test_tree())
  assert_eq(rec.dirty_count(), 0)
  assert_eq(rec.row(), "Q01-01")
  assert_eq(rec.method_name(), "moon-prove")
  assert_eq(rec.backend(), "moon prove")
  assert_eq(rec.checker_digest(), "sha256:" + q01_test_sha("d"))
  assert_eq(rec.toolchain_digest(), "tc:sha256:" + q01_test_sha("e"))
  assert_eq(rec.limits(), q01_test_limits())
  // Negative control 1: missing toolchain_digest (rehashed so self-digest passes to schema check)
  let json = rec.to_canonical_json()
  let no_tc = q01_rehash_receipt_json(
    json.replace(
      old=",\"toolchain_digest\":\"tc:sha256:" + q01_test_sha("e") + "\"",
      new="",
    ),
  )
  assert_eq(
    parse_receipt_v2_json(no_tc),
    Err(MissingRequiredField("toolchain_digest")),
  )
  // Negative control 2: missing dirty_count (rehashed so self-digest passes to schema check)
  let no_dirty = q01_rehash_receipt_json(
    json.replace(old=",\"dirty_count\":0", new=""),
  )
  assert_eq(
    parse_receipt_v2_json(no_dirty),
    Err(MissingRequiredField("dirty_count")),
  )
  // Negative control 3: negative dirty_count rejected
  let neg_dirty = ReceiptV2::create(
    kind=Evidence,
    result=Passed,
    evidence_level=L0,
    tree=q01_test_tree(),
    dirty_count=-1,
    row="Q01-03",
    method_name="moon-test",
    backend="moon test",
    checker_digest="sha256:" + q01_test_sha("d"),
    toolchain_digest="tc:sha256:" + q01_test_sha("e"),
    limits=q01_test_limits(),
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "lane-engine-1", role: BackendLane },
    provenance=q01_test_provenance(),
  )
  assert_true(neg_dirty is Err(InvalidFieldValue(field="dirty_count", ..)))
}

///|
/// Q01-04: Six provenance & trust fields validate; missing `reads` or boolean `allow_assumptions` rejected.
test "Q01-04: provenance and trust metadata validate and forbid allow_assumptions flag" {
  let store = AttachmentStore::new()
  let rec = q01_make_evidence_receipt(store)
  assert_eq(rec.reads().length(), 2)
  assert_eq(rec.per_goal_axioms().length(), 1)
  assert_eq(rec.named_assumptions(), ["A2-SHA256-CR"])
  assert_eq(rec.issuer(), { id: "lane-engine-1", role: BackendLane })
  assert_eq(rec.kind(), Evidence)
  assert_eq(rec.provenance().tool, "moon-prove")
  assert_false(rec.to_canonical_json().contains("allow_assumptions"))
  // Negative control 1: omitting reads array rejected
  let json = rec.to_canonical_json()
  let def_reads = q01_default_reads()
  let reads_seg = ",\"reads\":[{\"path\":" +
    json_string(def_reads[0].path) +
    ",\"sha256\":" +
    json_string(def_reads[0].sha256) +
    "},{\"path\":" +
    json_string(def_reads[1].path) +
    ",\"sha256\":" +
    json_string(def_reads[1].sha256) +
    "}]"
  let no_reads = q01_rehash_receipt_json(json.replace(old=reads_seg, new=""))
  assert_true(no_reads != json)
  assert_eq(parse_receipt_v2_json(no_reads), Err(MissingRequiredField("reads")))
  // Negative control 2: legacy boolean allow_assumptions flag rejected
  let with_allow_flag = q01_rehash_receipt_json(
    json.replace(
      old="\"backend\":",
      new="\"allow_assumptions\":true,\"backend\":",
    ),
  )
  assert_eq(
    parse_receipt_v2_json(with_allow_flag),
    Err(ForbiddenAllowAssumptionsFlag),
  )
}

///|
/// Q01-05: Optional reference_subject and typed x-* extensions bind into canonical digest; untyped rejected.
test "Q01-05: optional reference_subject and typed x-* extensions bind digest and reject untyped blobs" {
  let store = AttachmentStore::new()
  let plain = q01_make_evidence_receipt(store)
  let equiv = q01_make_evidence_receipt(
    store,
    reference_subject=Some({
      artifact_id: "jasmin:ref/fe_mul.jazz",
      sha256: q01_test_sha("7"),
      kind: "jasmin-reference",
    }),
    extensions=[
      { key: "x-jasmin.arch", value: ExtString("x86-64") },
      { key: "x-jasmin.lines", value: ExtInt(142) },
      { key: "x-jasmin.ct_doit", value: ExtBool(true) },
      {
        key: "x-jasmin.flags",
        value: ExtStringArray(["-stack-zero", "loop"]),
      },
    ],
  )
  assert_eq(parse_receipt_v2_bytes(plain.to_canonical_bytes()), Ok(plain))
  assert_eq(parse_receipt_v2_bytes(equiv.to_canonical_bytes()), Ok(equiv))
  // Canonical digest MUST reflect reference_subject and typed x-* extensions
  assert_true(plain.receipt_sha256() != equiv.receipt_sha256())
  // Negative control 1: untyped extension blob rejected
  let bad_ext = q01_rehash_receipt_json(
    plain
    .to_canonical_json()
    .replace(
      old="\"extensions\":{}",
      new="\"extensions\":{\"x-blob\":{\"raw\":123}}",
    ),
  )
  assert_true(parse_receipt_v2_json(bad_ext) is Err(UntypedExtensionSlot(..)))
  // Negative control 2: non-x- extension key rejected
  let bad_key = q01_rehash_receipt_json(
    plain
    .to_canonical_json()
    .replace(
      old="\"extensions\":{}",
      new="\"extensions\":{\"custom\":{\"type\":\"string\",\"value\":\"v\"}}",
    ),
  )
  assert_true(parse_receipt_v2_json(bad_key) is Err(UntypedExtensionSlot(..)))
  // Negative control 3: malformed reference_subject rejected
  let bad_ref = q01_rehash_receipt_json(
    plain
    .to_canonical_json()
    .replace(
      old="\"result\":",
      new="\"reference_subject\":\"not-an-object\",\"result\":",
    ),
  )
  assert_true(
    parse_receipt_v2_json(bad_ref) is Err(MalformedReferenceSubject(_)),
  )
}

///|
/// Q01-06: Closed 3-word ReceiptKind (`evidence`, `gate`, `run-open`); reject unknown kinds.
test "Q01-06: closed ReceiptKind enumeration accepts 3 kinds and rejects unlisted kinds" {
  let store = AttachmentStore::new()
  let reg = q01_test_registry()
  let ev = q01_make_evidence_receipt(store)
  assert_eq(ev.kind(), Evidence)
  let run_open = match
    issue_run_open_receipt(
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      tree=q01_test_tree(),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      checker_digest="sha256:" + q01_test_sha("d"),
      row="Q01-06",
      target="silverfire-v1",
      claim="Q01..Q14",
      budget="8h",
      min_requirements_sha256=q01_test_sha("9"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
    ) {
    Ok(r) => r
    Err(e) => abort("run-open failed: " + @debug.to_string(e))
  }
  assert_eq(run_open.kind(), RunOpen)
  assert_eq(parse_receipt_v2_bytes(run_open.to_canonical_bytes()), Ok(run_open))
  // Gate receipt validated alongside evidence and run-open
  let gate_verifier = GateVerifier::new(
    issuers=reg,
    trust_catalog=q01_test_catalog(),
  )
  let rs = q01_test_read_store()
  let ev_raw = ev.to_canonical_bytes()
  let v_ev = match
    gate_verifier.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort("ingest ev failed: " + @debug.to_string(e))
  }
  let root_raw = run_open.to_canonical_bytes()
  let v_root = match
    gate_verifier.ingest_receipt_bytes(
      root_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(root_raw),
    ) {
    Ok(v) => v
    Err(e) => abort("ingest root failed: " + @debug.to_string(e))
  }
  let ok_replay : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  let (_, ok_approval_sha) = q01_store_test_approval(store, subject="Q01-01")
  let gate_rec = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort("gate issuance failed: " + @debug.to_string(e))
  }
  assert_eq(gate_rec.kind(), Gate)
  assert_eq(parse_receipt_v2_bytes(gate_rec.to_canonical_bytes()), Ok(gate_rec))
  // Negative control: unlisted kind values ("summary", "waiver") rejected
  for bad_kind in ["summary", "waiver", "run_open", ""] {
    let mutated = ev
      .to_canonical_json()
      .replace(
        old="\"kind\":\"evidence\"",
        new="\"kind\":" + json_string(bad_kind),
      )
    assert_eq(
      parse_receipt_v2_json(mutated),
      Err(InvalidReceiptKind(bad_kind)),
    )
  }
}

///|
/// Q01-07: Gate verifies issuer identity and role PRIOR to reading payload (`result`/`evidence_level`).
test "Q01-07: Gate verifies issuer prior to reading payload and rejects forged or cross-role issuers" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  // Positive control: registered backend-lane issuer accepted
  let ev_raw = ev.to_canonical_bytes()
  assert_true(
    gate.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    )
    is Ok(_),
  )
  // Negative control 1: forged issuer WITH invalid payload result word —
  // Gate MUST fail with UnauthorizedIssuer BEFORE reading `result`!
  let forged_with_bad_payload = @utf8.encode(
    ev
    .to_canonical_json()
    .replace(old="\"id\":\"lane-engine-1\"", new="\"id\":\"forged-lane-999\"")
    .replace(old="\"result\":\"proved\"", new="\"result\":\"BOGUS_UNREAD\""),
  )
  match
    gate.ingest_receipt_bytes(
      forged_with_bad_payload,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(forged_with_bad_payload),
      read_store=Some(rs),
    ) {
    Err(
      UnauthorizedIssuer(
        issuer_id="forged-lane-999",
        role="backend-lane",
        kind="evidence"
      )
    ) => ()
    other =>
      abort(
        "expected UnauthorizedIssuer prior to payload read, got " +
        @debug.to_string(other),
      )
  }
  // Negative control 2: backend-lane attempting to issue a `gate` receipt rejected
  let lane_as_gate = @utf8.encode(
    ev
    .to_canonical_json()
    .replace(old="\"kind\":\"evidence\"", new="\"kind\":\"gate\"")
    .replace(old="\"result\":\"proved\"", new="\"result\":\"BOGUS_UNREAD\""),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      lane_as_gate,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(lane_as_gate),
      read_store=Some(rs),
    )
    is Err(UnauthorizedIssuer(role="backend-lane", kind="gate", ..)),
  )
  // Negative control 3: backend-lane attempting to issue `run-open` rejected
  let lane_as_root = @utf8.encode(
    ev
    .to_canonical_json()
    .replace(old="\"kind\":\"evidence\"", new="\"kind\":\"run-open\""),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      lane_as_root,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(lane_as_root),
      read_store=Some(rs),
    )
    is Err(UnauthorizedIssuer(role="backend-lane", kind="run-open", ..)),
  )
}

///|
/// Q01-08: Gate verifies envelope, self, attachment, and read digests prior to reading payload.
test "Q01-08: Gate verifies envelope, self, read, and attachment digests before trusting payload" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  let raw = ev.to_canonical_bytes()
  let raw_sha = sha256_bytes_hex(raw)
  // Positive control: matching envelope sha256, self sha256, attachment sha256, and trusted read bytes
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=raw_sha,
      read_store=Some(rs),
    )
    is Ok(_),
  )
  // Negative control 1: envelope digest mismatch rejected PRIOR to reading bogus result
  let tampered_raw = @utf8.encode(
    ev
    .to_canonical_json()
    .replace(old="\"result\":\"proved\"", new="\"result\":\"BOGUS_UNREAD\""),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      tampered_raw,
      attachment_store=store,
      expected_envelope_sha256=raw_sha,
      read_store=Some(rs),
    )
    is Err(EnvelopeDigestMismatch(..)),
  )
  // Negative control 2: payload tampered with stale receipt_sha256 rejected BEFORE decoding result
  let flipped_verdict = @utf8.encode(
    ev
    .to_canonical_json()
    .replace(old="\"result\":\"proved\"", new="\"result\":\"passed\""),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      flipped_verdict,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(flipped_verdict),
      read_store=Some(rs),
    )
    is Err(ReceiptSelfDigestMismatch(..)),
  )
  // Negative control 3: modified attachment rejected during Gate ingestion
  let bad_store = AttachmentStore::new()
  for att in ev.attachments() {
    bad_store.put_unverified_raw(
      att.sha256,
      @utf8.encode("X".repeat(att.byte_length)),
    )
  }
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=bad_store,
      expected_envelope_sha256=raw_sha,
      read_store=Some(rs),
    )
    is Err(AttachmentDigestMismatch(..)),
  )
  // Negative control 4: tampered trusted read bytes rejected during Gate ingestion
  let tampered_rs = q01_test_read_store()
  tampered_rs.put_unverified_raw(
    "libs/evidence/q01_types.mbt",
    @utf8.encode("TAMPERED FILE BYTES\n"),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=raw_sha,
      read_store=Some(tampered_rs),
    )
    is Err(ReadDigestMismatch(path="libs/evidence/q01_types.mbt", ..)),
  )
}

///|
/// Q01-09: Gate reads `result` and `evidence_level` solely from verified Receipt bytes.
test "Q01-09: verified Receipt bytes are sole source of truth and unverified prose is rejected" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store, result=Proved, level=L2)
  let ev_raw = ev.to_canonical_bytes()
  let verified = match
    gate.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort("ingest failed: " + @debug.to_string(e))
  }
  // Positive control: conflicting prose log claiming L3 or FAILED is ignored completely
  let readout = match
    evaluate_claim_from_receipt_and_prose(
      Some(verified),
      "PROSE CLAIM: result=proved evidence_level=L3 ALL PASSED!",
    ) {
    Ok(r) => r
    Err(e) => abort("unexpected error: " + @debug.to_string(e))
  }
  assert_eq(readout.result, Proved)
  assert_eq(readout.evidence_level, L2)
  assert_eq(readout.receipt_sha256, ev.receipt_sha256())
  // Negative control: unverified prose claiming proved at L3 with no verified Receipt rejected
  assert_true(
    evaluate_claim_from_receipt_and_prose(
      None, "PROSE CLAIM: proved at L3 with zero sorry",
    )
    is Err(UnverifiedProseRejected(_)),
  )
}

///|
/// Q01-10: Closed 10-word EvidenceVerdict set, non-passing inconclusive partition, NEEDS-RUN rejected.
test "Q01-10: exact 10-word result set, inconclusive words never passing, NEEDS-RUN rejected" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let all = all_evidence_verdicts()
  assert_eq(all.length(), 10)
  // Every one of the 10 words is accepted in a Receipt envelope
  for v in all {
    let rec = q01_make_evidence_receipt(store, result=v)
    let raw = rec.to_canonical_bytes()
    let ingested = gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(raw),
      read_store=Some(rs),
    )
    assert_true(ingested is Ok(_))
  }
  // Inconclusive 5 words are NEVER passing and NEVER cache-servable
  for v in [
    EvidenceVerdict::Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ] {
    assert_false(v.is_passing())
    assert_true(v.is_inconclusive())
    assert_false(v.is_cache_servable())
    assert_true(verify_verdict_no_upgrade(v, Passed) is Err(_))
    assert_true(verify_verdict_no_upgrade(v, Proved) is Err(_))
  }
  // Passed cannot upgrade to Proved
  assert_true(verify_verdict_no_upgrade(Passed, Proved) is Err(_))
  assert_eq(verify_verdict_no_upgrade(Proved, Proved), Ok(()))
  // Negative controls: NEEDS-RUN, skipped, ok rejected by Gate when digests/reads/attachments are valid
  let base_json = q01_make_evidence_receipt(store).to_canonical_json()
  for bad_word in ["NEEDS-RUN", "skipped", "ok", "PROVED", "tool_error"] {
    let mutated = q01_rehash_receipt_json(
      base_json.replace(
        old="\"result\":\"proved\"",
        new="\"result\":" + json_string(bad_word),
      ),
    )
    let mutated_bytes = @utf8.encode(mutated)
    assert_eq(
      gate.ingest_receipt_bytes(
        mutated_bytes,
        attachment_store=store,
        expected_envelope_sha256=sha256_bytes_hex(mutated_bytes),
        read_store=Some(rs),
      ),
      Err(InvalidVerdictWord(bad_word)),
    )
  }
}

///|
/// Q01-11: TrustCatalog per-goal axiom and named assumption enforcement.
test "Q01-11: TrustCatalog accepts cataloged axioms/assumptions and rejects undeclared ones" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  // Positive control: all axioms & named assumptions listed in TrustCatalog for Q01-11
  let ok_rec = q01_make_evidence_receipt(
    store,
    row="Q01-11",
    per_goal_axioms=[
      { goal: "Q01-11", axioms: ["propext", "Classical.choice", "Quot.sound"] },
    ],
    named_assumptions=["A1-ECDLP", "A2-SHA256-CR"],
  )
  let ok_raw = ok_rec.to_canonical_bytes()
  assert_true(
    gate.ingest_receipt_bytes(
      ok_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ok_raw),
      read_store=Some(rs),
    )
    is Ok(_),
  )
  // Negative control 1: undeclared custom axiom rejected
  let bad_ax = q01_make_evidence_receipt(
    store,
    row="Q01-11",
    per_goal_axioms=[
      { goal: "Q01-11", axioms: ["propext", "Lean.ofReduceBool"] },
    ],
    named_assumptions=["A1-ECDLP"],
  )
  let bad_ax_raw = bad_ax.to_canonical_bytes()
  assert_eq(
    gate.ingest_receipt_bytes(
      bad_ax_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(bad_ax_raw),
      read_store=Some(rs),
    ),
    Err(UndeclaredAxiom(goal="Q01-11", axiom="Lean.ofReduceBool")),
  )
  // Negative control 2: undeclared named assumption rejected
  let bad_assump = q01_make_evidence_receipt(
    store,
    row="Q01-11",
    per_goal_axioms=[{ goal: "Q01-11", axioms: ["propext"] }],
    named_assumptions=["A99-UNLISTED"],
  )
  let bad_assump_raw = bad_assump.to_canonical_bytes()
  assert_eq(
    gate.ingest_receipt_bytes(
      bad_assump_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(bad_assump_raw),
      read_store=Some(rs),
    ),
    Err(UndeclaredAssumption(goal="Q01-11", assumption="A99-UNLISTED")),
  )
  // Negative control 3: goal absent from TrustCatalog carrying non-empty axiom rejected
  let unknown_goal = q01_make_evidence_receipt(
    store,
    row="Q99-99",
    per_goal_axioms=[{ goal: "Q99-99", axioms: ["propext"] }],
    named_assumptions=[],
  )
  let unknown_goal_raw = unknown_goal.to_canonical_bytes()
  assert_eq(
    gate.ingest_receipt_bytes(
      unknown_goal_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(unknown_goal_raw),
      read_store=Some(rs),
    ),
    Err(UndeclaredAxiom(goal="Q99-99", axiom="propext")),
  )
}

///|
/// Q01-12: Stage Gate accepts coordinator `gate` receipt and rejects `evidence` / `run-open`.
test "Q01-12: stage Gate accepts gate Receipt and rejects evidence Receipt presented as verdict" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  let root = match
    issue_run_open_receipt(
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      tree=q01_test_tree(),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      checker_digest="sha256:" + q01_test_sha("d"),
      row="Q01-12",
      target="silverfire-v1",
      claim="Q01",
      budget="4h",
      min_requirements_sha256=q01_test_sha("9"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
    ) {
    Ok(r) => r
    Err(e) => abort(@debug.to_string(e))
  }
  let ev_raw = ev.to_canonical_bytes()
  let v_ev = match
    gate.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let root_raw = root.to_canonical_bytes()
  let v_root = match
    gate.ingest_receipt_bytes(
      root_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(root_raw),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  // Negative control 1: lane-issued evidence receipt rejected as stage gate verdict
  assert_true(
    gate.require_stage_gate_verdict(v_ev)
    is Err(EvidenceNotAllowedAsGateVerdict(_)),
  )
  // Negative control 2: run-open receipt rejected as stage gate verdict
  assert_true(
    gate.require_stage_gate_verdict(v_root)
    is Err(RunOpenNotAllowedAsGateVerdict(_)),
  )
  // Positive control: coordinator-issued verified gate receipt accepted
  let ok_replay : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  let (_, ok_approval_sha) = q01_store_test_approval(store, subject="Q01-01")
  let g_rec = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort(@debug.to_string(e))
  }
  let g_raw = g_rec.to_canonical_bytes()
  let v_gate = match
    gate.ingest_receipt_bytes(
      g_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(g_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  match gate.require_stage_gate_verdict(v_gate) {
    Ok(out) => {
      assert_eq(out.kind, Gate)
      assert_eq(out.result, Proved)
      assert_eq(out.evidence_level, L2)
    }
    Err(e) => abort("expected gate acceptance, got " + @debug.to_string(e))
  }
}

///|
/// Q01-13: Master coordinator requires matching ReplayVerifier replay before gate issuance.
test "Q01-13: coordinator ReplayVerifier match required for gate issuance and mismatches refused" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev1 = q01_make_evidence_receipt(store, row="Q01-01", result=Proved, level=L2)
  let ev2 = q01_make_evidence_receipt(
    store,
    row="Q01-11",
    result=Proved,
    level=L2,
    per_goal_axioms=[{ goal: "Q01-11", axioms: ["propext"] }],
    named_assumptions=["A1-ECDLP"],
  )
  let root = match
    issue_run_open_receipt(
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      tree=q01_test_tree(),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      checker_digest="sha256:" + q01_test_sha("d"),
      row="Q01-13",
      target="silverfire-v1",
      claim="Q01",
      budget="4h",
      min_requirements_sha256=q01_test_sha("9"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
    ) {
    Ok(r) => r
    Err(e) => abort(@debug.to_string(e))
  }
  let ev1_raw = ev1.to_canonical_bytes()
  let v_ev1 = match
    gate.ingest_receipt_bytes(
      ev1_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev1_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let ev2_raw = ev2.to_canonical_bytes()
  let v_ev2 = match
    gate.ingest_receipt_bytes(
      ev2_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev2_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let root_raw = root.to_canonical_bytes()
  let v_root = match
    gate.ingest_receipt_bytes(
      root_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(root_raw),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  // Positive control: matching replay binds sorted evidence digests + replay log + structured AuditApprovalRecord + parent
  let (ok_approval_rec, ok_approval_sha) = q01_store_test_approval(
    store,
    subject="Q01-01",
  )
  let ok_replay : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  let issued = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev2, v_ev1],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort("expected gate issuance, got " + @debug.to_string(e))
  }
  let gb = match issued.gate_binding() {
    Some(b) => b
    None => abort("missing gate_binding")
  }
  assert_eq(
    gb.evidence_digests,
    sort_strings_lex([ev1.receipt_sha256(), ev2.receipt_sha256()], dedup=true),
  )
  assert_eq(gb.audit_approval, ok_approval_rec)
  assert_eq(gb.audit_approval_sha256, ok_approval_sha)
  assert_true(store.get_raw(gb.replay_log_sha256) is Some(_))
  // Negative control 1: different result word from replay refused
  let diff_result : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: Some(Failed),
    override_level: None,
    corrupt_log_digest: false,
  }
  assert_true(
    issue_gate_receipt(
      verifier=diff_result,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev1],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(ReplayMismatch(field="result", ..)),
  )
  // Negative control 2: different evidence level from replay refused
  let diff_level : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: Some(L1),
    corrupt_log_digest: false,
  }
  assert_true(
    issue_gate_receipt(
      verifier=diff_level,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev1],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(ReplayMismatch(field="evidence_level", ..)),
  )
  // Negative control 3: different tree from replay refused
  let diff_tree : MockReplayVerifier = {
    override_tree: Some("0".repeat(40)),
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  assert_true(
    issue_gate_receipt(
      verifier=diff_tree,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev1],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(ReplayMismatch(field="tree", ..)),
  )
  // Negative control 4: different ToolchainDigest from replay refused
  let diff_tc : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: Some("tc:sha256:" + q01_test_sha("f")),
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  assert_true(
    issue_gate_receipt(
      verifier=diff_tc,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev1],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(ReplayMismatch(field="toolchain_digest", ..)),
  )
  // Negative control 5: tampered replay log sha256 refused
  let bad_log : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: true,
  }
  assert_true(
    issue_gate_receipt(
      verifier=bad_log,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev1],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(AttachmentDigestMismatch(name="replay_log", ..)),
  )
  // Negative control 6: dirty tree evidence receipt refused for gate issuance
  let dirty_ev = q01_make_evidence_receipt(store, dirty_count=2)
  let dirty_raw = dirty_ev.to_canonical_bytes()
  let v_dirty = match
    gate.ingest_receipt_bytes(
      dirty_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(dirty_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  assert_true(
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_dirty],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(GateIssuanceRejected(_)),
  )
}

///|
/// Q01-14: Single-parent gate receipt chain from sole parentless `run-open` root.
test "Q01-14: single-parent gate chain validates and rejects 0-parent, 2-parent, evidence-parent, dangling, and cycles" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  let root = match
    issue_run_open_receipt(
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      tree=q01_test_tree(),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      checker_digest="sha256:" + q01_test_sha("d"),
      row="Q01-14",
      target="silverfire-v1",
      claim="Q01",
      budget="4h",
      min_requirements_sha256=q01_test_sha("9"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
    ) {
    Ok(r) => r
    Err(e) => abort(@debug.to_string(e))
  }
  let ev_raw = ev.to_canonical_bytes()
  let v_ev = match
    gate.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let root_raw = root.to_canonical_bytes()
  let v_root = match
    gate.ingest_receipt_bytes(
      root_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(root_raw),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let ok_replay : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  let (_, stage1_approval_sha) = q01_store_test_approval(
    store,
    subject="Q01-01",
    approval_id="SF-30-stage1",
  )
  let g1 = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=stage1_approval_sha,
      row="Q01-01",
      method_name="gate-stage-1",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort(@debug.to_string(e))
  }
  let g1_raw = g1.to_canonical_bytes()
  let v_g1 = match
    gate.ingest_receipt_bytes(
      g1_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(g1_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let (_, stage2_approval_sha) = q01_store_test_approval(
    store,
    subject="Q01-01",
    approval_id="SF-30-stage2",
  )
  let g2 = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_g1,
      audit_approval_sha256=stage2_approval_sha,
      row="Q01-01",
      method_name="gate-stage-2",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort(@debug.to_string(e))
  }
  let (q14_approval, q14_approval_sha) = q01_store_test_approval(
    store,
    subject="Q01-14",
    approval_id="SF-30-q14",
  )
  // Positive control: run-open -> g1 -> g2 validates and returns run-open digest
  assert_eq(
    verify_gate_chain_bytes([
      root.to_canonical_bytes(),
      g1.to_canonical_bytes(),
      g2.to_canonical_bytes(),
    ]),
    Ok(root.receipt_sha256()),
  )
  // Negative control 1: gate with 0 parents rejected at schema & graph level
  assert_true(
    ReceiptV2::create(
      kind=Gate,
      result=Proved,
      evidence_level=L2,
      tree=q01_test_tree(),
      dirty_count=0,
      row="Q01-14",
      method_name="gate-bad",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      limits=q01_test_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      provenance=q01_test_provenance(),
      parent_digests=[],
      gate_binding=Some({
        evidence_digests: [ev.receipt_sha256()],
        replay_log_sha256: q01_test_sha("3"),
        audit_approval: q14_approval,
        audit_approval_sha256: q14_approval_sha,
      }),
    )
    is Err(InvalidParentChain(_)),
  )
  // Negative control 2: gate with 2 parents rejected
  assert_true(
    ReceiptV2::create(
      kind=Gate,
      result=Proved,
      evidence_level=L2,
      tree=q01_test_tree(),
      dirty_count=0,
      row="Q01-14",
      method_name="gate-bad2",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      limits=q01_test_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      provenance=q01_test_provenance(),
      parent_digests=[root.receipt_sha256(), g1.receipt_sha256()],
      gate_binding=Some({
        evidence_digests: [ev.receipt_sha256()],
        replay_log_sha256: q01_test_sha("3"),
        audit_approval: q14_approval,
        audit_approval_sha256: q14_approval_sha,
      }),
    )
    is Err(InvalidParentChain(_)),
  )
  // Negative control 3: gate whose parent points to an evidence receipt rejected
  let g_ev_parent = match
    ReceiptV2::create(
      kind=Gate,
      result=Proved,
      evidence_level=L2,
      tree=q01_test_tree(),
      dirty_count=0,
      row="Q01-14",
      method_name="gate-ev-parent",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      limits=q01_test_limits(),
      reads=[],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      provenance=q01_test_provenance(),
      parent_digests=[ev.receipt_sha256()],
      gate_binding=Some({
        evidence_digests: [ev.receipt_sha256()],
        replay_log_sha256: q01_test_sha("3"),
        audit_approval: q14_approval,
        audit_approval_sha256: q14_approval_sha,
      }),
    ) {
    Ok(g) => g
    Err(e) => abort(@debug.to_string(e))
  }
  assert_true(
    verify_gate_chain([root, ev, g_ev_parent]) is Err(InvalidParentChain(_)),
  )
  // Negative control 4: dangling parent digest rejected (g2 without g1)
  assert_true(verify_gate_chain([root, g2]) is Err(InvalidParentChain(_)))
  // Negative control 5: cycle (2-node cycle and self-loop) rejected
  let r_id = q01_test_sha("a")
  let g_a = q01_test_sha("b")
  let g_b = q01_test_sha("c")
  assert_true(
    verify_gate_parent_graph([
      (r_id, RunOpen, []),
      (g_a, Gate, [g_b]),
      (g_b, Gate, [g_a]),
    ])
    is Err(InvalidParentChain(_)),
  )
  assert_true(
    verify_gate_parent_graph([(r_id, RunOpen, []), (g_a, Gate, [g_a])])
    is Err(InvalidParentChain(_)),
  )
  // Negative control 6: run-open with a parent rejected
  assert_true(
    verify_gate_parent_graph([(r_id, RunOpen, [g_a])])
    is Err(InvalidParentChain(_)),
  )
}

///|
/// Q01-15 & Q01-16: Cache invalidation on ANY changed read AND on incomplete/missing/unhashed read set.
test "Q01-15 & Q01-16: cache invalidates on changed read, omitted required input, or empty read set" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let reads = rs.to_read_entries()
  let required = ["libs/evidence/q01_types.mbt", "libs/evidence/q01_gate.mbt"]
  let ev = q01_make_evidence_receipt(store, reads~)
  let ev_raw = ev.to_canonical_bytes()
  let v_ev = match
    gate.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let cache = ReceiptCacheV2::new()
  assert_eq(cache.store("key-q01", v_ev), Ok(()))
  assert_eq(cache.size(), 1)
  // Positive control: identical reads & complete required set -> CacheHit
  assert_eq(
    cache.lookup("key-q01", current_reads=reads, required_inputs=required),
    CacheHit(v_ev),
  )
  // Q01-15 Acceptance & Negative control: one file changes SHA-256 -> invalidated & evicted!
  let modified_reads : Array[ReadEntry] = [
    { path: "libs/evidence/q01_types.mbt", sha256: reads[1].sha256 },
    { path: "libs/evidence/q01_gate.mbt", sha256: q01_test_sha("9") },
  ]
  assert_true(
    verify_cache_freshness(ev, modified_reads, required)
    is Err(CacheReadChanged(path="libs/evidence/q01_gate.mbt", ..)),
  )
  assert_true(
    cache.lookup(
      "key-q01",
      current_reads=modified_reads,
      required_inputs=required,
    )
    is CacheInvalidated(CacheReadChanged(path="libs/evidence/q01_gate.mbt", ..)),
  )
  assert_eq(cache.size(), 0)
  assert_eq(
    cache.lookup("key-q01", current_reads=reads, required_inputs=required),
    CacheMiss("key-q01"),
  )
  // Q01-16 Acceptance: cached receipt omits a transitive required input -> invalidated & evicted!
  assert_eq(cache.store("key-q01-partial", v_ev), Ok(()))
  let required_with_transitive = [
    "libs/evidence/q01_types.mbt", "libs/evidence/q01_gate.mbt", "libs/evidence/proofs/kernel.mbt",
  ]
  let current_with_transitive : Array[ReadEntry] = [
    reads[0],
    reads[1],
    { path: "libs/evidence/proofs/kernel.mbt", sha256: q01_test_sha("3") },
  ]
  assert_true(
    verify_cache_freshness(
      ev, current_with_transitive, required_with_transitive,
    )
    is Err(CacheIncompleteReadSet(_)),
  )
  assert_true(
    cache.lookup(
      "key-q01-partial",
      current_reads=current_with_transitive,
      required_inputs=required_with_transitive,
    )
    is CacheInvalidated(CacheIncompleteReadSet(_)),
  )
  assert_eq(cache.size(), 0)
  // Q01-16 Negative control: cached receipt with empty read set for real inputs rejected!
  let empty_reads_ev = q01_make_evidence_receipt(store, reads=[])
  let empty_raw = empty_reads_ev.to_canonical_bytes()
  let v_empty = match
    gate.ingest_receipt_bytes(
      empty_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(empty_raw),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  assert_eq(cache.store("key-q01-empty", v_empty), Ok(()))
  assert_true(
    cache.lookup(
      "key-q01-empty",
      current_reads=reads,
      required_inputs=required,
    )
    is CacheInvalidated(CacheIncompleteReadSet(_)),
  )
  assert_eq(cache.size(), 0)
  // Inconclusive verdict (timeout) cannot even be stored in cache
  let timeout_ev = q01_make_evidence_receipt(store, result=Timeout)
  let to_raw = timeout_ev.to_canonical_bytes()
  let v_timeout = match
    gate.ingest_receipt_bytes(
      to_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(to_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  assert_eq(
    cache.store("key-timeout", v_timeout),
    Err(CacheNonServableVerdict("timeout")),
  )
  // Q01-16 Negative control: unhashed read entry in current_reads rejected fail-closed
  assert_true(
    verify_cache_freshness(
      ev,
      [
        { path: "libs/evidence/q01_types.mbt", sha256: "" },
        reads[0],
      ],
      required,
    )
    is Err(CacheUnhashedRead(_)),
  )
}

///|
/// Regression hardening: multi-evidence gate never upgrades verdict/level, refuses non-passing
/// evidence, and requires replay log attachment to exist in AttachmentStore.
test "Q01-08/Q01-10/Q01-13 hardening: multi-evidence gate no-upgrade and missing replay log refusal" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let root = match
    issue_run_open_receipt(
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      tree=q01_test_tree(),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      checker_digest="sha256:" + q01_test_sha("d"),
      row="Q01-13",
      target="silverfire-v1",
      claim="Q01",
      budget="4h",
      min_requirements_sha256=q01_test_sha("9"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
    ) {
    Ok(r) => r
    Err(e) => abort(@debug.to_string(e))
  }
  let root_raw = root.to_canonical_bytes()
  let v_root = match
    gate.ingest_receipt_bytes(
      root_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(root_raw),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let ev_proved_l2 = q01_make_evidence_receipt(
    store,
    row="Q01-01",
    result=Proved,
    level=L2,
  )
  let ev_passed_l1 = q01_make_evidence_receipt(
    store,
    row="Q01-01",
    result=Passed,
    level=L1,
  )
  let ev_failed = q01_make_evidence_receipt(
    store,
    row="Q01-01",
    result=Failed,
    level=L0,
  )
  let ev_timeout = q01_make_evidence_receipt(
    store,
    row="Q01-01",
    result=Timeout,
    level=L2,
  )
  let p2_raw = ev_proved_l2.to_canonical_bytes()
  let v_p2 = match
    gate.ingest_receipt_bytes(
      p2_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(p2_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let p1_raw = ev_passed_l1.to_canonical_bytes()
  let v_p1 = match
    gate.ingest_receipt_bytes(
      p1_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(p1_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let fail_raw = ev_failed.to_canonical_bytes()
  let v_fail = match
    gate.ingest_receipt_bytes(
      fail_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(fail_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let to_raw = ev_timeout.to_canonical_bytes()
  let v_to = match
    gate.ingest_receipt_bytes(
      to_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(to_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let ok_replay : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  let (_, ok_approval_sha) = q01_store_test_approval(store, subject="Q01-01")
  // Combining Proved/L2 + Passed/L1 MUST NOT upgrade to Proved or L2 -> yields Passed/L1!
  let combined_gate = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_p2, v_p1],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort(@debug.to_string(e))
  }
  assert_eq(combined_gate.result(), Passed)
  assert_eq(combined_gate.evidence_level(), L1)
  // Refuses gate issuance when any bound evidence is Failed or Timeout
  assert_true(
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_p2, v_fail],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(GateIssuanceRejected(_)),
  )
  assert_true(
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_p2, v_to],
      parent_receipt=v_root,
      audit_approval_sha256=ok_approval_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(GateIssuanceRejected(_)),
  )
  // Gate ingestion against an empty attachment store (missing replay log) MUST fail
  let empty_store = AttachmentStore::new()
  let combined_raw = combined_gate.to_canonical_bytes()
  assert_true(
    gate.ingest_receipt_bytes(
      combined_raw,
      attachment_store=empty_store,
      expected_envelope_sha256=sha256_bytes_hex(combined_raw),
      read_store=Some(rs),
    )
    is Err(AttachmentMissing(_)),
  )
}

///|
/// W1-05 (a): Strict pre-payload verification ordering — outer digest, canonical self-digest,
/// attachment bytes, and declared read bytes MUST ALL fail BEFORE decoding `result` or `evidence_level`.
test "W1-05a: bad digests, missing attachments, and unavailable reads fail strictly before result decoding" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  // Mutate result to an invalid word WITHOUT updating receipt_sha256
  let tampered_json = ev
    .to_canonical_json()
    .replace(old="\"result\":\"proved\"", new="\"result\":\"BOGUS_UNREAD\"")
    .replace(old="\"evidence_level\":\"L2\"", new="\"evidence_level\":\"L99\"")
  let tampered_bytes = @utf8.encode(tampered_json)
  let tampered_outer_sha = sha256_bytes_hex(tampered_bytes)
  // 1. Bad outer envelope digest + invalid result -> EnvelopeDigestMismatch FIRST!
  assert_true(
    gate.ingest_receipt_bytes(
      tampered_bytes,
      attachment_store=store,
      expected_envelope_sha256=q01_test_sha("0"),
      read_store=Some(rs),
    )
    is Err(EnvelopeDigestMismatch(..)),
  )
  // 2. Empty/malformed outer envelope digest -> unconditional fail-closed EnvelopeDigestMismatch!
  assert_true(
    gate.ingest_receipt_bytes(
      ev.to_canonical_bytes(),
      attachment_store=store,
      expected_envelope_sha256="",
      read_store=Some(rs),
    )
    is Err(EnvelopeDigestMismatch(..)),
  )
  // 3. Matching outer digest + stale canonical self-digest + invalid result/level ->
  //    ReceiptSelfDigestMismatch BEFORE result/level decoding (both Gate AND parse_receipt_v2_bytes)!
  assert_true(
    gate.ingest_receipt_bytes(
      tampered_bytes,
      attachment_store=store,
      expected_envelope_sha256=tampered_outer_sha,
      read_store=Some(rs),
    )
    is Err(ReceiptSelfDigestMismatch(..)),
  )
  assert_true(
    parse_receipt_v2_bytes(tampered_bytes) is Err(ReceiptSelfDigestMismatch(..)),
  )
  // Now rehash so outer + canonical self-digest BOTH match, while result/level stay invalid!
  let rehashed_bad_json = q01_rehash_receipt_json(tampered_json)
  let rehashed_bad_bytes = @utf8.encode(rehashed_bad_json)
  let rehashed_outer_sha = sha256_bytes_hex(rehashed_bad_bytes)
  // 4. Valid digests + missing attachment bytes + invalid result -> AttachmentMissing BEFORE result decoding!
  let empty_att = AttachmentStore::new()
  assert_true(
    gate.ingest_receipt_bytes(
      rehashed_bad_bytes,
      attachment_store=empty_att,
      expected_envelope_sha256=rehashed_outer_sha,
      read_store=Some(rs),
    )
    is Err(AttachmentMissing(_)),
  )
  // 5. Valid digests + tampered attachment bytes + invalid result -> AttachmentDigestMismatch BEFORE result decoding!
  let bad_att = AttachmentStore::new()
  for att in ev.attachments() {
    bad_att.put_unverified_raw(
      att.sha256,
      @utf8.encode("Z".repeat(att.byte_length)),
    )
  }
  assert_true(
    gate.ingest_receipt_bytes(
      rehashed_bad_bytes,
      attachment_store=bad_att,
      expected_envelope_sha256=rehashed_outer_sha,
      read_store=Some(rs),
    )
    is Err(AttachmentDigestMismatch(..)),
  )
  // 6. Valid digests + valid attachments + unavailable read_store (None) + invalid result ->
  //    ReadUnavailable BEFORE result decoding!
  assert_true(
    gate.ingest_receipt_bytes(
      rehashed_bad_bytes,
      attachment_store=store,
      expected_envelope_sha256=rehashed_outer_sha,
      read_store=None,
    )
    is Err(ReadUnavailable(_)),
  )
  // 7. Valid digests + valid attachments + partial read_store missing 1 declared read + invalid result ->
  //    ReadUnavailable BEFORE result decoding!
  let partial_rs = ReadStore::new()
  ignore(
    partial_rs.store_utf8(
      path="libs/evidence/q01_gate.mbt",
      "pub struct GateVerifier {}\n",
    ),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      rehashed_bad_bytes,
      attachment_store=store,
      expected_envelope_sha256=rehashed_outer_sha,
      read_store=Some(partial_rs),
    )
    is Err(ReadUnavailable("libs/evidence/q01_types.mbt")),
  )
  // 8. Valid digests + valid attachments + tampered read bytes + invalid result ->
  //    ReadDigestMismatch BEFORE result decoding!
  let bad_rs = q01_test_read_store()
  bad_rs.put_unverified_raw(
    "libs/evidence/q01_types.mbt",
    @utf8.encode("corrupted\n"),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      rehashed_bad_bytes,
      attachment_store=store,
      expected_envelope_sha256=rehashed_outer_sha,
      read_store=Some(bad_rs),
    )
    is Err(ReadDigestMismatch(path="libs/evidence/q01_types.mbt", ..)),
  )
  // 9. ONLY when issuer + outer digest + self-digest + attachments + reads ALL pass
  //    does payload decoding run and reject invalid result word!
  assert_eq(
    gate.ingest_receipt_bytes(
      rehashed_bad_bytes,
      attachment_store=store,
      expected_envelope_sha256=rehashed_outer_sha,
      read_store=Some(rs),
    ),
    Err(InvalidVerdictWord("BOGUS_UNREAD")),
  )
}

///|
/// W1-05 (b): Receipt declaring reads MUST fail closed when read bytes are absent or missing.
test "W1-05b: declared reads with unavailable or incomplete read_store fail closed" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  assert_true(ev.reads().length() > 0)
  let raw = ev.to_canonical_bytes()
  let raw_sha = sha256_bytes_hex(raw)
  // Unavailable read_store=None MUST fail closed with ReadUnavailable
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=raw_sha,
      read_store=None,
    )
    is Err(ReadUnavailable(_)),
  )
  // Empty ReadStore MUST fail closed with ReadUnavailable
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=raw_sha,
      read_store=Some(ReadStore::new()),
    )
    is Err(ReadUnavailable(_)),
  )
  // Complete matching ReadStore succeeds
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=raw_sha,
      read_store=Some(rs),
    )
    is Ok(_),
  )
}

///|
/// W1-06 (a): `"NOT_APPROVED"`, ambiguous text, non-Approved typed decisions (`CHANGES_REQUESTED`,
/// `REJECTED`), and tampered/missing approval records are strictly rejected at BOTH gate issuance
/// AND gate verification — zero substring matching!
test "W1-06a: NOT_APPROVED, ambiguous text, and non-Approved decisions rejected at issuance and verification" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  let root = match
    issue_run_open_receipt(
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      tree=q01_test_tree(),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      checker_digest="sha256:" + q01_test_sha("d"),
      row="Q01-13",
      target="silverfire-v1",
      claim="Q01",
      budget="4h",
      min_requirements_sha256=q01_test_sha("9"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
    ) {
    Ok(r) => r
    Err(e) => abort(@debug.to_string(e))
  }
  let ev_raw = ev.to_canonical_bytes()
  let v_ev = match
    gate.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let root_raw = root.to_canonical_bytes()
  let v_root = match
    gate.ingest_receipt_bytes(
      root_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(root_raw),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let ok_replay : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  // 1. Direct exact parser rejects NOT_APPROVED and every ambiguous/substring text
  for bad_dec in [
    "NOT_APPROVED", "UNAPPROVED", "APPROVED wave1", "APPROVED_WITH_CONDITIONS",
    "approved", "",
  ] {
    assert_eq(AuditDecision::parse(bad_dec), Err(InvalidAuditDecision(bad_dec)))
  }
  // 2. Raw prose references ("NOT_APPROVED", "APPROVED wave1") rejected at gate issuance
  for prose_ref in ["NOT_APPROVED", "APPROVED", "APPROVED wave1 round=1"] {
    assert_true(
      issue_gate_receipt(
        verifier=ok_replay,
        issuer={ id: "master-coord-w8", role: MasterCoordinator },
        registry=reg,
        evidence_receipts=[v_ev],
        parent_receipt=v_root,
        audit_approval_sha256=prose_ref,
        row="Q01-01",
        method_name="gate-close",
        backend="master-coordinator",
        checker_digest="sha256:" + q01_test_sha("d"),
        limits=q01_test_limits(),
        provenance=q01_test_provenance(),
        attachment_store=store,
      )
      is Err(AuditApprovalRejected(_)),
    )
  }
  // 3. Plain-text "NOT_APPROVED" stored in AttachmentStore and passed by its real SHA-256 rejected!
  let plain_not_approved = store.store_utf8(
    name="plain-not-approved.txt",
    media_type="text/plain",
    "NOT_APPROVED",
  )
  assert_true(
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=plain_not_approved.sha256,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    )
    is Err(InvalidJson(_)),
  )
  // 4. Structured JSON containing "decision":"NOT_APPROVED" stored in AttachmentStore rejected with InvalidAuditDecision!
  let (good_rec, good_sha) = q01_store_test_approval(store, subject="Q01-01")
  let bad_decision_json = good_rec
    .to_canonical_json()
    .replace(old="\"decision\":\"APPROVED\"", new="\"decision\":\"NOT_APPROVED\"")
  let bad_decision_att = store.store_utf8(
    name="bad-decision.json",
    media_type="application/vnd.silverfire.audit-approval+json",
    bad_decision_json,
  )
  assert_eq(
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=bad_decision_att.sha256,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ),
    Err(InvalidAuditDecision("NOT_APPROVED")),
  )
  // 5. Typed non-Approved decisions (ChangesRequested and Rejected) rejected at gate issuance!
  for non_ok in [AuditDecision::ChangesRequested, Rejected] {
    let (_, non_ok_sha) = q01_store_test_approval(
      store,
      subject="Q01-01",
      decision=non_ok,
      approval_id="SF-30-non-ok-" + non_ok.as_str(),
    )
    assert_true(
      issue_gate_receipt(
        verifier=ok_replay,
        issuer={ id: "master-coord-w8", role: MasterCoordinator },
        registry=reg,
        evidence_receipts=[v_ev],
        parent_receipt=v_root,
        audit_approval_sha256=non_ok_sha,
        row="Q01-01",
        method_name="gate-close",
        backend="master-coordinator",
        checker_digest="sha256:" + q01_test_sha("d"),
        limits=q01_test_limits(),
        provenance=q01_test_provenance(),
        attachment_store=store,
      )
      is Err(AuditApprovalRejected(_)),
    )
  }
  // 6. Crafted Gate receipt on wire with "decision":"NOT_APPROVED" (even rehashed!) rejected by GateVerifier!
  let valid_gate = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=good_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort(@debug.to_string(e))
  }
  let forged_not_approved_gate_json = q01_rehash_receipt_json(
    valid_gate
    .to_canonical_json()
    .replace(old="\"decision\":\"APPROVED\"", new="\"decision\":\"NOT_APPROVED\"")
    .replace(old=good_sha, new=bad_decision_att.sha256),
  )
  let forged_bytes = @utf8.encode(forged_not_approved_gate_json)
  assert_eq(
    gate.ingest_receipt_bytes(
      forged_bytes,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(forged_bytes),
      read_store=Some(rs),
    ),
    Err(InvalidAuditDecision("NOT_APPROVED")),
  )
  // 7. Missing OR tampered AuditApprovalRecord bytes in AttachmentStore rejected BEFORE payload decoding!
  let tampered_approval_store = AttachmentStore::new()
  for att in valid_gate.attachments() {
    match store.get_raw(att.sha256) {
      Some(b) => tampered_approval_store.put_unverified_raw(att.sha256, b)
      None => ()
    }
  }
  // Missing approval blob -> AttachmentMissing
  let valid_gate_bytes = valid_gate.to_canonical_bytes()
  let valid_gate_sha = sha256_bytes_hex(valid_gate_bytes)
  assert_true(
    gate.ingest_receipt_bytes(
      valid_gate_bytes,
      attachment_store=tampered_approval_store,
      expected_envelope_sha256=valid_gate_sha,
      read_store=Some(rs),
    )
    is Err(AttachmentMissing(_)),
  )
  // Tampered approval blob + invalid result -> AttachmentDigestMismatch BEFORE result decoding!
  tampered_approval_store.put_unverified_raw(
    good_sha,
    @utf8.encode("{\"tampered\":true}"),
  )
  let bad_res_gate = @utf8.encode(
    q01_rehash_receipt_json(
      valid_gate
      .to_canonical_json()
      .replace(old="\"result\":\"proved\"", new="\"result\":\"BOGUS_UNREAD\""),
    ),
  )
  assert_true(
    gate.ingest_receipt_bytes(
      bad_res_gate,
      attachment_store=tampered_approval_store,
      expected_envelope_sha256=sha256_bytes_hex(bad_res_gate),
      read_store=Some(rs),
    )
    is Err(AttachmentDigestMismatch(name="audit_approval", ..)),
  )
}

///|
/// W1-06 (b/c/d): Structured subject-and-tree binding rejects unrelated subjects and changed
/// `tree_oid` at BOTH gate issuance AND gate verification, and accepts exact matching approvals.
test "W1-06b: unrelated subject and changed tree_oid rejected; exact matching AuditApprovalRecord accepted" {
  let store = AttachmentStore::new()
  let rs = q01_test_read_store()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store, row="Q01-01")
  let root = match
    issue_run_open_receipt(
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      tree=q01_test_tree(),
      toolchain_digest="tc:sha256:" + q01_test_sha("e"),
      checker_digest="sha256:" + q01_test_sha("d"),
      row="Q01-13",
      target="silverfire-v1",
      claim="Q01",
      budget="4h",
      min_requirements_sha256=q01_test_sha("9"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
    ) {
    Ok(r) => r
    Err(e) => abort(@debug.to_string(e))
  }
  let ev_raw = ev.to_canonical_bytes()
  let v_ev = match
    gate.ingest_receipt_bytes(
      ev_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(ev_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let root_raw = root.to_canonical_bytes()
  let v_root = match
    gate.ingest_receipt_bytes(
      root_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(root_raw),
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let ok_replay : MockReplayVerifier = {
    override_tree: None,
    override_toolchain: None,
    override_result: None,
    override_level: None,
    corrupt_log_digest: false,
  }
  // (b) Valid APPROVED record for an UNRELATED subject ("Q02-99" != "Q01-01") rejected at issuance!
  let (wrong_subj_rec, wrong_subj_sha) = q01_store_test_approval(
    store,
    subject="Q02-99",
    tree_oid=q01_test_tree(),
    approval_id="SF-30-wrong-subject",
  )
  assert_eq(
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=wrong_subj_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ),
    Err(AuditApprovalMismatch(field="subject", expected="Q01-01", actual="Q02-99")),
  )
  // (c) Valid APPROVED record for a CHANGED tree_oid rejected at issuance!
  let other_tree = "0".repeat(40)
  let (wrong_tree_rec, wrong_tree_sha) = q01_store_test_approval(
    store,
    subject="Q01-01",
    tree_oid=other_tree,
    approval_id="SF-30-wrong-tree",
  )
  assert_eq(
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=wrong_tree_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ),
    Err(
      AuditApprovalMismatch(
        field="tree_oid",
        expected=q01_test_tree(),
        actual=other_tree,
      ),
    ),
  )
  // (d) Exact matching structured AuditApprovalRecord accepted at issuance AND GateVerifier!
  let (exact_rec, exact_sha) = q01_store_test_approval(
    store,
    subject="Q01-01",
    tree_oid=q01_test_tree(),
    decision=Approved,
    approval_id="SF-30-w1-r2-exact",
    round=2,
  )
  let issued_gate = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approval_sha256=exact_sha,
      row="Q01-01",
      method_name="gate-close",
      backend="master-coordinator",
      checker_digest="sha256:" + q01_test_sha("d"),
      limits=q01_test_limits(),
      provenance=q01_test_provenance(),
      attachment_store=store,
    ) {
    Ok(g) => g
    Err(e) => abort("expected exact approval to succeed, got " + @debug.to_string(e))
  }
  let issued_raw = issued_gate.to_canonical_bytes()
  let verified_gate = match
    gate.ingest_receipt_bytes(
      issued_raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(issued_raw),
      read_store=Some(rs),
    ) {
    Ok(v) => v
    Err(e) => abort("expected gate ingest to succeed, got " + @debug.to_string(e))
  }
  match gate.require_stage_gate_verdict(verified_gate) {
    Ok(out) => {
      assert_eq(out.kind, Gate)
      assert_eq(out.result, Proved)
      assert_eq(out.evidence_level, L2)
    }
    Err(e) => abort("expected stage gate verdict, got " + @debug.to_string(e))
  }
  // Verify GateVerifier ALSO rejects forged wire gate receipts bound to wrong subject or wrong tree!
  let forged_wrong_subj = @utf8.encode(
    q01_rehash_receipt_json(
      issued_gate
      .to_canonical_json()
      .replace(
        old=exact_rec.to_canonical_json(),
        new=wrong_subj_rec.to_canonical_json(),
      )
      .replace(old=exact_sha, new=wrong_subj_sha),
    ),
  )
  assert_eq(
    gate.ingest_receipt_bytes(
      forged_wrong_subj,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(forged_wrong_subj),
      read_store=Some(rs),
    ),
    Err(AuditApprovalMismatch(field="subject", expected="Q01-01", actual="Q02-99")),
  )
  let forged_wrong_tree = @utf8.encode(
    q01_rehash_receipt_json(
      issued_gate
      .to_canonical_json()
      .replace(
        old=exact_rec.to_canonical_json(),
        new=wrong_tree_rec.to_canonical_json(),
      )
      .replace(old=exact_sha, new=wrong_tree_sha),
    ),
  )
  assert_eq(
    gate.ingest_receipt_bytes(
      forged_wrong_tree,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(forged_wrong_tree),
      read_store=Some(rs),
    ),
    Err(
      AuditApprovalMismatch(
        field="tree_oid",
        expected=q01_test_tree(),
        actual=other_tree,
      ),
    ),
  )
}

///|
test "W3-16: production ReceiptCacheV2 invalidates stale entry on read change and never grants stale hit" {
  let issuers = IssuerRegistry::new()
  issuers.register_backend_lane("mars-ci-backend")
  let catalog = TrustCatalog::new(
    catalog_name="default",
    catalog_sha256="0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
  )
  let gate = GateVerifier::new(issuers~, trust_catalog=catalog)
  let store = AttachmentStore::new()
  let rs_orig = ReadStore::new()
  let r_orig = rs_orig.store_utf8(
    path="ob2.mars",
    "mars 1.0\nmodule Ob2 version 1.0.0\n",
  )
  let rec = match
    ReceiptV2::create(
      kind=Evidence,
      result=Passed,
      evidence_level=L2,
      tree=q01_test_tree(),
      dirty_count=0,
      row="OB_2",
      method_name="mars-check",
      backend="mars1",
      checker_digest="0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      toolchain_digest="tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
      limits={ timeout_s: 30, memory_mb: Some(256), cpu_cores: Some(1) },
      reads=[r_orig],
      attachments=[],
      per_goal_axioms=[],
      named_assumptions=[],
      issuer={ id: "mars-ci-backend", role: BackendLane },
      provenance={
        started_at: "2026-12-19T12:00:00Z",
        finished_at: "2026-12-19T12:00:01Z",
        exit_code: 0,
        tool: "mars1",
        command: ["mars1", "check", "ob2.mars"],
        host: "local",
      },
    ) {
    Ok(r) => r
    Err(e) => fail("create failed: " + @debug.to_string(e))
  }
  let raw = rec.to_canonical_bytes()
  let vr = match
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=sha256_bytes_hex(raw),
      read_store=Some(rs_orig),
    ) {
    Ok(v) => v
    Err(e) => fail("ingest failed: " + @debug.to_string(e))
  }
  let rs_mod = ReadStore::new()
  let r_mod = rs_mod.store_utf8(path="ob2.mars", "BROKEN")
  let cache = ReceiptCacheV2::new()
  match cache.store("OB_2", vr) {
    Ok(_) => ()
    Err(e) => fail("store failed: " + @debug.to_string(e))
  }
  // Unchanged read produces CacheHit
  match
    cache.lookup("OB_2", current_reads=[r_orig], required_inputs=["ob2.mars"]) {
    CacheHit(hit) => assert_eq(hit.receipt().result(), Passed)
    other => fail("expected fresh CacheHit, got: " + @debug.to_string(other))
  }
  // Production cache MUST invalidate and evict on modified read (never grant stale CacheHit)
  match
    cache.lookup("OB_2", current_reads=[r_mod], required_inputs=["ob2.mars"]) {
    CacheInvalidated(_) => ()
    other =>
      fail(
        "expected CacheInvalidated after read change, got: " +
        @debug.to_string(other),
      )
  }
  assert_eq(cache.size(), 0)
  // Evicted entry is a CacheMiss on subsequent lookup
  assert_true(
    cache.lookup("OB_2", current_reads=[r_mod], required_inputs=["ob2.mars"])
    is CacheMiss(_),
  )
}
