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
  let files : Map[String, String] = Map([])
  files.set("spec.md", md_with_dups)
  let report = @agentic_identity.evaluate_spec_gate({
    manifest_records: [rec],
    markdown_files: files,
    openspec_strict: { exit_code: 0, defect_count: 0, checked_requirement_count: 1 },
    validator_receipt: Some({
      validator_name: "dw",
      vetted: true,
      receipt_present: true,
      verdict: "passed",
      receipt_tree_sha: "abc1234",
      active_tree_sha: "abc1234",
      fallback_python_requested: false,
    }),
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
    manifest_records: [rec, rec],
    markdown_files: files2,
    openspec_strict: { exit_code: 0, defect_count: 0, checked_requirement_count: 2 },
    validator_receipt: Some({
      validator_name: "dw",
      vetted: true,
      receipt_present: true,
      verdict: "passed",
      receipt_tree_sha: "abc1234",
      active_tree_sha: "abc1234",
      fallback_python_requested: false,
    }),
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
