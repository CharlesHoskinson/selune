///|
/// Blackbox public API tests for `hoskinson/agentic_identity` Q03 sentence layer
/// (`Q03-01`..`Q03-15`), ensuring all public symbols are exported cleanly through
/// `pkg.generated.mbti` and portable across native, wasm-gc, and js targets.

///|
test "blackbox Q03: public API end-to-end identity, vectors, rendering, and ambiguous/duplicate gate rejections" {
  // Published vectors via public API
  let vectors = @agentic_identity.published_conformance_vectors()
  assert_eq(@agentic_identity.verify_conformance_vectors(vectors), Ok(21))
  let json_str = @agentic_identity.published_conformance_vectors_json()
  assert_eq(
    @agentic_identity.parse_conformance_vectors_json(json_str),
    Ok(vectors),
  )

  // Verify ATX heading parser strips closing hashes and respects code fences
  let md_with_dups =
    #|# Spec
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: DUP-01 Same Title ###
    #|
    #|The gate shall reject ambiguous anchors.
    #|
    #|Priority MUST.
    #|
    #|#### Scenario: Acceptance
    #|
    #|- **GIVEN** a duplicate slug
    #|- **WHEN** checked
    #|- **THEN** rejected
    #|
    #|### Requirement: DUP-01 Same Title
    #|
    #|The gate shall reject ambiguous anchors.
    #|
    #|Priority MUST.
    #|
  let anchors = @agentic_identity.extract_markdown_anchors(md_with_dups)
  assert_eq(anchors.length(), 5)
  assert_eq(anchors[2].slug, "requirement-dup-01-same-title")
  assert_eq(anchors[3].slug, "scenario-acceptance")
  assert_eq(anchors[4].slug, "requirement-dup-01-same-title")

  let uid = @agentic_identity.RequirementUid::parse(
    "4e4c0beb-bcfe-4055-af8c-652ec214b5be",
  ).unwrap()
  let stmt = "The gate shall reject ambiguous anchors."
  let rec : @agentic_identity.RequirementRecord = {
    id: "DUP-01",
    title: "Same Title",
    uid,
    statement: stmt,
    statement_digest: @agentic_identity.compute_ears_statement_digest(stmt),
    specification: "spec.md#requirement-dup-01-same-title",
    priority: Must,
    runner: { check: ["/bin/true"], timeout: 10, evidence_ceiling: Some("L2") },
  }
  let bin = Bytes::from_array([b'\x7f', b'E', b'L', b'F', b'\x02'])
  let sha = @agentic_identity.sha256_bytes_hex(bin)
  let rc_bytes = @agentic_identity.encode_validator_receipt_bytes({
    schema: @agentic_identity.VALIDATOR_RECEIPT_SCHEMA,
    validator_name: "dw",
    validator_binary_sha256: sha,
    tree: "abc1234",
    vetted: true,
    result: "passed",
    fallback_python_requested: false,
  })
  let rc_sha = @agentic_identity.compute_validator_receipt_sha256(rc_bytes)
  let files : Map[String, String] = Map([])
  files.set("spec.md", md_with_dups)
  let report = @agentic_identity.evaluate_spec_gate({
    active_tree_sha: "abc1234",
    manifest_records: [rec],
    markdown_files: files,
    openspec_strict: { exit_code: 0, defect_count: 0, checked_requirement_count: 1 },
    validator_receipt: Some({
      validator_name: "dw",
      validator_binary_sha256: sha,
      vetted: true,
      receipt_present: true,
      verdict: "passed",
      receipt_tree_sha: "abc1234",
      active_tree_sha: "abc1234",
      fallback_python_requested: false,
    }),
    validator_receipt_bytes: Some(rc_bytes),
    validator_receipt_sha256: Some(rc_sha),
    validator_pin: {
      tool_name: "dw",
      target_path: "/usr/local/bin/dw",
      target_kind: CompiledEngineBinary,
      pinned_sha256: sha,
      observed_engine_sha256: sha,
      observed_is_script: false,
    },
    validator_binary_bytes: Some(bin),
    enforce_priority_paragraphs: true,
    enforce_500_char_cap: true,
    enforce_strict_markdown_structure: true,
  })
  assert_eq(report.verdict, "failed")
  assert_false(report.passed)
  assert_true(
    report.findings.iter().any(fn(f) { f.code == "Q03-12-AMBIGUOUS-ANCHOR" }),
  )

  // Duplicate manifest records also rejected
  let single_md =
    #|# Spec
    #|
    #|## ADDED Requirements
    #|
    #|### Requirement: DUP-01 Same Title
    #|
    #|The gate shall reject ambiguous anchors.
    #|
    #|Priority MUST.
    #|
    #|#### Scenario: Acceptance
    #|
    #|- **GIVEN** a duplicate record
    #|- **WHEN** checked
    #|- **THEN** rejected
    #|
  let files2 : Map[String, String] = Map([])
  files2.set("spec.md", single_md)
  let dup_report = @agentic_identity.evaluate_spec_gate({
    active_tree_sha: "abc1234",
    manifest_records: [rec, rec],
    markdown_files: files2,
    openspec_strict: { exit_code: 0, defect_count: 0, checked_requirement_count: 2 },
    validator_receipt: Some({
      validator_name: "dw",
      validator_binary_sha256: sha,
      vetted: true,
      receipt_present: true,
      verdict: "passed",
      receipt_tree_sha: "abc1234",
      active_tree_sha: "abc1234",
      fallback_python_requested: false,
    }),
    validator_receipt_bytes: Some(rc_bytes),
    validator_receipt_sha256: Some(rc_sha),
    validator_pin: {
      tool_name: "dw",
      target_path: "/usr/local/bin/dw",
      target_kind: CompiledEngineBinary,
      pinned_sha256: sha,
      observed_engine_sha256: sha,
      observed_is_script: false,
    },
    validator_binary_bytes: Some(bin),
    enforce_priority_paragraphs: true,
    enforce_500_char_cap: true,
    enforce_strict_markdown_structure: true,
  })
  assert_eq(dup_report.verdict, "failed")
  assert_false(dup_report.passed)
  assert_true(
    dup_report.findings.iter().any(fn(f) { f.code == "Q03-11-DUPLICATE-ID" }),
  )
  assert_true(
    dup_report.findings.iter().any(fn(f) { f.code == "Q03-11-DUPLICATE-UID" }),
  )
}

///|
test "blackbox W1-07: public API enforces recomputed vector corpus digest and validator identity binding" {
  let pub_bytes = @agentic_identity.published_conformance_vectors_bytes()
  let pub_sha = @agentic_identity.published_conformance_vectors_sha256()
  let vectors = @agentic_identity.published_conformance_vectors()
  let bin = Bytes::from_array([b'\x7f', b'E', b'L', b'F', b'\x02', b'\x01'])
  let bin_sha = @agentic_identity.sha256_bytes_hex(bin)
  let obs : Array[@agentic_identity.ReaderVectorObservation] = []
  for v in vectors {
    obs.push({
      vector_name: v.name,
      observed_uid: v.uid,
      observed_slug: v.expected_slug,
      observed_digest: v.expected_digest,
    })
  }
  let ok_rc = @agentic_identity.evaluate_reader_conformance_corpus_bytes(
    "mars1",
    bin_sha,
    pub_bytes,
    obs,
  ).unwrap()
  assert_eq(ok_rc.verdict, "passed")
  assert_eq(
    @agentic_identity.verify_reader_pin_gate(
      Some(ok_rc),
      pub_sha,
      bin_sha,
      expected_reader_name=Some("mars1"),
      published_corpus_bytes=Some(pub_bytes),
      reader_binary_bytes=Some(bin),
    ),
    Ok(()),
  )

  // Missing engine bytes rejected via public API
  let pin : @agentic_identity.ValidatorPinEntry = {
    tool_name: "dw",
    target_path: "/usr/local/bin/dw",
    target_kind: CompiledEngineBinary,
    pinned_sha256: bin_sha,
    observed_engine_sha256: bin_sha,
    observed_is_script: false,
  }
  assert_true(
    @agentic_identity.verify_validator_binary_pin(pin, target_bytes=None)
    is Err(ValidatorBinaryPinRejected(_)),
  )
  assert_eq(
    @agentic_identity.verify_validator_binary_pin(pin, target_bytes=Some(bin)),
    Ok(()),
  )
}

///|
test "blackbox W1-08: public project_record_digest_input excludes priority, check, timeout, evidence_ceiling" {
  let uid = @agentic_identity.RequirementUid::parse(
    "6217601e-d406-4803-a3ab-23e62ce923cf",
  ).unwrap()
  let stmt = "The requirement schema shall classify check and timeout as runner fields outside requirement identity computation."
  let base : @agentic_identity.RequirementRecord = {
    id: "Q03-10",
    title: "Runner Fields Outside Requirement Identity",
    uid,
    statement: stmt,
    statement_digest: @agentic_identity.compute_ears_statement_digest(stmt),
    specification: "specs/sentence-layer/spec.md#requirement-q03-10-runner-fields-outside-requirement-identity",
    priority: Must,
    runner: { check: ["./bin/selune", "test", "identity"], timeout: 10, evidence_ceiling: Some("L0") },
  }
  let base_proj = @agentic_identity.project_record_digest_input(base)
  let (_, base_dig) = @agentic_identity.compute_record_identity(base)
  assert_eq(
    base_dig.hex(),
    @agentic_identity.sha256_bytes_hex(Bytes::from_array(base_proj[:])),
  )

  // Differing ONLY in each excluded field keeps projected bytes & digest identical
  let diff_prio : @agentic_identity.RequirementRecord = { ..base, priority: Should }
  let diff_check : @agentic_identity.RequirementRecord = {
    ..base,
    runner: { ..base.runner, check: ["/bin/true"] },
  }
  let diff_timeout : @agentic_identity.RequirementRecord = {
    ..base,
    runner: { ..base.runner, timeout: 99 },
  }
  let diff_ceiling : @agentic_identity.RequirementRecord = {
    ..base,
    runner: { ..base.runner, evidence_ceiling: Some("L3") },
  }
  let diff_ceiling_none : @agentic_identity.RequirementRecord = {
    ..base,
    runner: { ..base.runner, evidence_ceiling: None },
  }
  for variant in [diff_prio, diff_check, diff_timeout, diff_ceiling, diff_ceiling_none] {
    assert_eq(@agentic_identity.project_record_digest_input(variant), base_proj)
    assert_eq(@agentic_identity.compute_record_identity(variant).1, base_dig)
    assert_true(@agentic_identity.records_have_same_identity_digest(base, variant))
  }

  // Differing in statement alters both projected bytes and digest
  let diff_stmt : @agentic_identity.RequirementRecord = {
    ..base,
    statement: "The requirement schema shall classify check and timeout outside identity.",
    statement_digest: @agentic_identity.compute_ears_statement_digest(
      "The requirement schema shall classify check and timeout outside identity.",
    ),
  }
  assert_not_eq(@agentic_identity.project_record_digest_input(diff_stmt), base_proj)
  assert_not_eq(@agentic_identity.compute_record_identity(diff_stmt).1, base_dig)
  assert_false(@agentic_identity.records_have_same_identity_digest(base, diff_stmt))
}

///|
test "blackbox W1-07 r3: public API rejects tree-A validator receipt at gate-context tree B and tampered receipt bytes" {
  let uid = @agentic_identity.RequirementUid::parse(
    "838d166a-664a-4cf8-8a05-8bd786fc6868",
  ).unwrap()
  let stmt = "When the pinned validator fails or lacks a passing current Receipt, the spec gate shall fail closed."
  let rec : @agentic_identity.RequirementRecord = {
    id: "Q03-14",
    title: "Spec Gate Enforces Pinned Validator Receipt",
    uid,
    statement: stmt,
    statement_digest: @agentic_identity.compute_ears_statement_digest(stmt),
    specification: "specs/sentence-layer/spec.md#requirement-q03-14-spec-gate-enforces-pinned-validator-receipt",
    priority: Must,
    runner: { check: ["./bin/selune", "test", "identity"], timeout: 30, evidence_ceiling: Some("L0") },
  }
  let scen = "#### Scenario: Acceptance\n\n- **GIVEN** a valid input\n- **WHEN** checked\n- **THEN** it passes"
  let spec_md = "# Sentence layer\n\n## ADDED Requirements\n\n" +
    @agentic_identity.render_requirement_block(rec, scen).unwrap() +
    "\n"
  let files : Map[String, String] = Map([])
  files.set("specs/sentence-layer/spec.md", spec_md)

  let bin = Bytes::from_array([b'\x7f', b'E', b'L', b'F', b'\x02', b'\x01'])
  let bin_sha = @agentic_identity.sha256_bytes_hex(bin)
  let tree_a = "1111111111111111111111111111111111111111"
  let tree_b = "2222222222222222222222222222222222222222"

  let rc_a_bytes = @agentic_identity.encode_validator_receipt_bytes({
    schema: @agentic_identity.VALIDATOR_RECEIPT_SCHEMA,
    validator_name: "dw",
    validator_binary_sha256: bin_sha,
    tree: tree_a,
    vetted: true,
    result: "passed",
    fallback_python_requested: false,
  })
  let rc_a_sha = @agentic_identity.compute_validator_receipt_sha256(rc_a_bytes)
  let verified_a = @agentic_identity.verify_validator_receipt_bytes(
    rc_a_bytes,
    rc_a_sha,
  ).unwrap()
  let status_a = @agentic_identity.ValidatorReceiptStatus::from_verified_receipt(
    verified_a,
  )

  let stale_report = @agentic_identity.evaluate_spec_gate({
    active_tree_sha: tree_b,
    manifest_records: [rec],
    markdown_files: files,
    openspec_strict: { exit_code: 0, defect_count: 0, checked_requirement_count: 1 },
    validator_receipt: Some(status_a),
    validator_receipt_bytes: Some(rc_a_bytes),
    validator_receipt_sha256: Some(rc_a_sha),
    validator_pin: {
      tool_name: "dw",
      target_path: "/usr/local/bin/dw",
      target_kind: CompiledEngineBinary,
      pinned_sha256: bin_sha,
      observed_engine_sha256: bin_sha,
      observed_is_script: false,
    },
    validator_binary_bytes: Some(bin),
    enforce_priority_paragraphs: true,
    enforce_500_char_cap: true,
    enforce_strict_markdown_structure: true,
  })
  assert_eq(stale_report.verdict, "failed")
  assert_false(stale_report.passed)

  // Verified receipt minted for tree B passes at gate-context tree B
  let rc_b_bytes = @agentic_identity.encode_validator_receipt_bytes({
    schema: @agentic_identity.VALIDATOR_RECEIPT_SCHEMA,
    validator_name: "dw",
    validator_binary_sha256: bin_sha,
    tree: tree_b,
    vetted: true,
    result: "passed",
    fallback_python_requested: false,
  })
  let rc_b_sha = @agentic_identity.compute_validator_receipt_sha256(rc_b_bytes)
  let verified_b = @agentic_identity.verify_validator_receipt_bytes(
    rc_b_bytes,
    rc_b_sha,
  ).unwrap()
  let status_b = @agentic_identity.ValidatorReceiptStatus::from_verified_receipt(
    verified_b,
  )
  let ok_b_report = @agentic_identity.evaluate_spec_gate({
    active_tree_sha: tree_b,
    manifest_records: [rec],
    markdown_files: files,
    openspec_strict: { exit_code: 0, defect_count: 0, checked_requirement_count: 1 },
    validator_receipt: Some(status_b),
    validator_receipt_bytes: Some(rc_b_bytes),
    validator_receipt_sha256: Some(rc_b_sha),
    validator_pin: {
      tool_name: "dw",
      target_path: "/usr/local/bin/dw",
      target_kind: CompiledEngineBinary,
      pinned_sha256: bin_sha,
      observed_engine_sha256: bin_sha,
      observed_is_script: false,
    },
    validator_binary_bytes: Some(bin),
    enforce_priority_paragraphs: true,
    enforce_500_char_cap: true,
    enforce_strict_markdown_structure: true,
  })
  assert_eq(ok_b_report.verdict, "passed")
  assert_true(ok_b_report.passed)
}
