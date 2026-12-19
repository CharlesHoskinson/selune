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
fn q01_make_evidence_receipt(
  store : AttachmentStore,
  row? : String = "Q01-01",
  result? : EvidenceVerdict = Proved,
  level? : EvidenceLevel = L2,
  dirty_count? : Int = 0,
  reads? : Array[ReadEntry] = [
    { path: "libs/evidence/q01_types.mbt", sha256: q01_test_sha("1") },
    { path: "libs/evidence/q01_gate.mbt", sha256: q01_test_sha("2") },
  ],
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
  // Negative control 1: missing toolchain_digest
  let json = rec.to_canonical_json()
  let no_tc = json.replace(
    old=",\"toolchain_digest\":\"tc:sha256:" + q01_test_sha("e") + "\"",
    new="",
  )
  assert_eq(
    parse_receipt_v2_json(no_tc),
    Err(MissingRequiredField("toolchain_digest")),
  )
  // Negative control 2: missing dirty_count
  let no_dirty = json.replace(old=",\"dirty_count\":0", new="")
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
  let reads_seg = ",\"reads\":[{\"path\":\"libs/evidence/q01_gate.mbt\",\"sha256\":\"" +
    q01_test_sha("2") +
    "\"},{\"path\":\"libs/evidence/q01_types.mbt\",\"sha256\":\"" +
    q01_test_sha("1") +
    "\"}]"
  let no_reads = json.replace(old=reads_seg, new="")
  assert_true(no_reads != json)
  assert_eq(parse_receipt_v2_json(no_reads), Err(MissingRequiredField("reads")))
  // Negative control 2: legacy boolean allow_assumptions flag rejected
  let with_allow_flag = json.replace(
    old="\"backend\":",
    new="\"allow_assumptions\":true,\"backend\":",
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
  let bad_ext = plain
    .to_canonical_json()
    .replace(
      old="\"extensions\":{}",
      new="\"extensions\":{\"x-blob\":{\"raw\":123}}",
    )
  assert_true(parse_receipt_v2_json(bad_ext) is Err(UntypedExtensionSlot(..)))
  // Negative control 2: non-x- extension key rejected
  let bad_key = plain
    .to_canonical_json()
    .replace(
      old="\"extensions\":{}",
      new="\"extensions\":{\"custom\":{\"type\":\"string\",\"value\":\"v\"}}",
    )
  assert_true(parse_receipt_v2_json(bad_key) is Err(UntypedExtensionSlot(..)))
  // Negative control 3: malformed reference_subject rejected
  let bad_ref = plain
    .to_canonical_json()
    .replace(
      old="\"result\":",
      new="\"reference_subject\":\"not-an-object\",\"result\":",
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
  let v_ev = match
    gate_verifier.ingest_receipt_bytes(
      ev.to_canonical_bytes(),
      attachment_store=store,
    ) {
    Ok(v) => v
    Err(e) => abort("ingest ev failed: " + @debug.to_string(e))
  }
  let v_root = match
    gate_verifier.ingest_receipt_bytes(
      run_open.to_canonical_bytes(),
      attachment_store=store,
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
  let gate_rec = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approved_ref="APPROVED wave1 round=1 tree=" + q01_test_tree(),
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
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  // Positive control: registered backend-lane issuer accepted
  assert_true(
    gate.ingest_receipt_bytes(ev.to_canonical_bytes(), attachment_store=store)
    is Ok(_),
  )
  // Negative control 1: forged issuer WITH invalid payload result word —
  // Gate MUST fail with UnauthorizedIssuer BEFORE reading `result`!
  let forged_with_bad_payload = ev
    .to_canonical_json()
    .replace(old="\"id\":\"lane-engine-1\"", new="\"id\":\"forged-lane-999\"")
    .replace(old="\"result\":\"proved\"", new="\"result\":\"BOGUS_UNREAD\"")
  match
    gate.ingest_receipt_bytes(
      @utf8.encode(forged_with_bad_payload),
      attachment_store=store,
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
  let lane_as_gate = ev
    .to_canonical_json()
    .replace(old="\"kind\":\"evidence\"", new="\"kind\":\"gate\"")
    .replace(old="\"result\":\"proved\"", new="\"result\":\"BOGUS_UNREAD\"")
  assert_true(
    gate.ingest_receipt_bytes(
      @utf8.encode(lane_as_gate),
      attachment_store=store,
    )
    is Err(UnauthorizedIssuer(role="backend-lane", kind="gate", ..)),
  )
  // Negative control 3: backend-lane attempting to issue `run-open` rejected
  let lane_as_root = ev
    .to_canonical_json()
    .replace(old="\"kind\":\"evidence\"", new="\"kind\":\"run-open\"")
  assert_true(
    gate.ingest_receipt_bytes(
      @utf8.encode(lane_as_root),
      attachment_store=store,
    )
    is Err(UnauthorizedIssuer(role="backend-lane", kind="run-open", ..)),
  )
}

///|
/// Q01-08: Gate verifies envelope, self, attachment, and read digests prior to reading payload.
test "Q01-08: Gate verifies envelope, self, read, and attachment digests before trusting payload" {
  let store = AttachmentStore::new()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store)
  let raw = ev.to_canonical_bytes()
  let raw_sha = fixed_bytes_to_hex(sha256_bytes(raw))
  // Positive control: matching envelope sha256, self sha256, attachment sha256, and live reads
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      expected_envelope_sha256=Some(raw_sha),
      live_reads=Some(ev.reads()),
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
      expected_envelope_sha256=Some(raw_sha),
    )
    is Err(EnvelopeDigestMismatch(..)),
  )
  // Negative control 2: payload tampered with stale receipt_sha256 rejected
  let flipped_verdict = @utf8.encode(
    ev
    .to_canonical_json()
    .replace(old="\"result\":\"proved\"", new="\"result\":\"passed\""),
  )
  assert_true(
    gate.ingest_receipt_bytes(flipped_verdict, attachment_store=store)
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
    gate.ingest_receipt_bytes(raw, attachment_store=bad_store)
    is Err(AttachmentDigestMismatch(..)),
  )
  // Negative control 4: live read digest mismatch rejected during Gate ingestion
  assert_true(
    gate.ingest_receipt_bytes(
      raw,
      attachment_store=store,
      live_reads=Some([
        { path: "libs/evidence/q01_types.mbt", sha256: q01_test_sha("9") },
        { path: "libs/evidence/q01_gate.mbt", sha256: q01_test_sha("2") },
      ]),
    )
    is Err(ReadDigestMismatch(path="libs/evidence/q01_types.mbt", ..)),
  )
}

///|
/// Q01-09: Gate reads `result` and `evidence_level` solely from verified Receipt bytes.
test "Q01-09: verified Receipt bytes are sole source of truth and unverified prose is rejected" {
  let store = AttachmentStore::new()
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let ev = q01_make_evidence_receipt(store, result=Proved, level=L2)
  let verified = match
    gate.ingest_receipt_bytes(ev.to_canonical_bytes(), attachment_store=store) {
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
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let all = all_evidence_verdicts()
  assert_eq(all.length(), 10)
  // Every one of the 10 words is accepted in a Receipt envelope
  for v in all {
    let rec = q01_make_evidence_receipt(store, result=v)
    let ingested = gate.ingest_receipt_bytes(
      rec.to_canonical_bytes(),
      attachment_store=store,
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
  // Negative controls: NEEDS-RUN, skipped, ok rejected by Gate
  let base_json = q01_make_evidence_receipt(store).to_canonical_json()
  for bad_word in ["NEEDS-RUN", "skipped", "ok", "PROVED", "tool_error"] {
    let mutated = base_json.replace(
      old="\"result\":\"proved\"",
      new="\"result\":" + json_string(bad_word),
    )
    assert_eq(
      gate.ingest_receipt_bytes(@utf8.encode(mutated), attachment_store=store),
      Err(InvalidVerdictWord(bad_word)),
    )
  }
}

///|
/// Q01-11: TrustCatalog per-goal axiom and named assumption enforcement.
test "Q01-11: TrustCatalog accepts cataloged axioms/assumptions and rejects undeclared ones" {
  let store = AttachmentStore::new()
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
  assert_true(
    gate.ingest_receipt_bytes(
      ok_rec.to_canonical_bytes(),
      attachment_store=store,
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
  assert_eq(
    gate.ingest_receipt_bytes(
      bad_ax.to_canonical_bytes(),
      attachment_store=store,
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
  assert_eq(
    gate.ingest_receipt_bytes(
      bad_assump.to_canonical_bytes(),
      attachment_store=store,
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
  assert_eq(
    gate.ingest_receipt_bytes(
      unknown_goal.to_canonical_bytes(),
      attachment_store=store,
    ),
    Err(UndeclaredAxiom(goal="Q99-99", axiom="propext")),
  )
}

///|
/// Q01-12: Stage Gate accepts coordinator `gate` receipt and rejects `evidence` / `run-open`.
test "Q01-12: stage Gate accepts gate Receipt and rejects evidence Receipt presented as verdict" {
  let store = AttachmentStore::new()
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
  let v_ev = match
    gate.ingest_receipt_bytes(ev.to_canonical_bytes(), attachment_store=store) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let v_root = match
    gate.ingest_receipt_bytes(root.to_canonical_bytes(), attachment_store=store) {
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
  let g_rec = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approved_ref="APPROVED wave1 round=1 tree=" + q01_test_tree(),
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
  let v_gate = match
    gate.ingest_receipt_bytes(
      g_rec.to_canonical_bytes(),
      attachment_store=store,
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
  let v_ev1 = match
    gate.ingest_receipt_bytes(ev1.to_canonical_bytes(), attachment_store=store) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let v_ev2 = match
    gate.ingest_receipt_bytes(ev2.to_canonical_bytes(), attachment_store=store) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let v_root = match
    gate.ingest_receipt_bytes(root.to_canonical_bytes(), attachment_store=store) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  // Positive control: matching replay binds sorted evidence digests + replay log + APPROVED + parent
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
      audit_approved_ref="APPROVED wave1 round=1",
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
      audit_approved_ref="APPROVED wave1 round=1",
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
      audit_approved_ref="APPROVED wave1 round=1",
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
      audit_approved_ref="APPROVED wave1 round=1",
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
      audit_approved_ref="APPROVED wave1 round=1",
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
      audit_approved_ref="APPROVED wave1 round=1",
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
  let v_dirty = match
    gate.ingest_receipt_bytes(
      dirty_ev.to_canonical_bytes(),
      attachment_store=store,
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
      audit_approved_ref="APPROVED wave1 round=1",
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
  let v_ev = match
    gate.ingest_receipt_bytes(ev.to_canonical_bytes(), attachment_store=store) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let v_root = match
    gate.ingest_receipt_bytes(root.to_canonical_bytes(), attachment_store=store) {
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
  let g1 = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_root,
      audit_approved_ref="APPROVED stage1",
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
  let v_g1 = match
    gate.ingest_receipt_bytes(g1.to_canonical_bytes(), attachment_store=store) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let g2 = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_ev],
      parent_receipt=v_g1,
      audit_approved_ref="APPROVED stage2",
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
        audit_approved_ref: "APPROVED",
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
        audit_approved_ref: "APPROVED",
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
        audit_approved_ref: "APPROVED",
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
  let reg = q01_test_registry()
  let gate = GateVerifier::new(issuers=reg, trust_catalog=q01_test_catalog())
  let reads : Array[ReadEntry] = [
    { path: "libs/evidence/q01_types.mbt", sha256: q01_test_sha("1") },
    { path: "libs/evidence/q01_gate.mbt", sha256: q01_test_sha("2") },
  ]
  let required = ["libs/evidence/q01_types.mbt", "libs/evidence/q01_gate.mbt"]
  let ev = q01_make_evidence_receipt(store, reads~)
  let v_ev = match
    gate.ingest_receipt_bytes(ev.to_canonical_bytes(), attachment_store=store) {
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
    { path: "libs/evidence/q01_types.mbt", sha256: q01_test_sha("1") },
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
    { path: "libs/evidence/q01_types.mbt", sha256: q01_test_sha("1") },
    { path: "libs/evidence/q01_gate.mbt", sha256: q01_test_sha("2") },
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
  let v_empty = match
    gate.ingest_receipt_bytes(
      empty_reads_ev.to_canonical_bytes(),
      attachment_store=store,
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
  let v_timeout = match
    gate.ingest_receipt_bytes(
      timeout_ev.to_canonical_bytes(),
      attachment_store=store,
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
        { path: "libs/evidence/q01_gate.mbt", sha256: q01_test_sha("2") },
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
  let v_root = match
    gate.ingest_receipt_bytes(root.to_canonical_bytes(), attachment_store=store) {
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
  let v_p2 = match
    gate.ingest_receipt_bytes(
      ev_proved_l2.to_canonical_bytes(),
      attachment_store=store,
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let v_p1 = match
    gate.ingest_receipt_bytes(
      ev_passed_l1.to_canonical_bytes(),
      attachment_store=store,
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let v_fail = match
    gate.ingest_receipt_bytes(
      ev_failed.to_canonical_bytes(),
      attachment_store=store,
    ) {
    Ok(v) => v
    Err(e) => abort(@debug.to_string(e))
  }
  let v_to = match
    gate.ingest_receipt_bytes(
      ev_timeout.to_canonical_bytes(),
      attachment_store=store,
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
  // Combining Proved/L2 + Passed/L1 MUST NOT upgrade to Proved or L2 -> yields Passed/L1!
  let combined_gate = match
    issue_gate_receipt(
      verifier=ok_replay,
      issuer={ id: "master-coord-w8", role: MasterCoordinator },
      registry=reg,
      evidence_receipts=[v_p2, v_p1],
      parent_receipt=v_root,
      audit_approved_ref="APPROVED wave1",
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
      audit_approved_ref="APPROVED wave1",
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
      audit_approved_ref="APPROVED wave1",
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
  assert_true(
    gate.ingest_receipt_bytes(
      combined_gate.to_canonical_bytes(),
      attachment_store=empty_store,
    )
    is Err(AttachmentMissing(_)),
  )
}
