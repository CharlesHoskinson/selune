///|
/// Executable positive and negative tests for Silverfire v1.0.0 Q03 Sentence Layer
/// & Shared Requirement Identity Library (`Q03-01`..`Q03-15`).

///|
fn make_test_record(
  id : String,
  title : String,
  uid_str : String,
  statement : String,
  spec_path : String,
  priority : RequirementPriority,
  check : Array[String],
  timeout : Int,
  ceiling : String?,
) -> RequirementRecord {
  let uid = RequirementUid::parse(uid_str).unwrap()
  let digest = compute_ears_statement_digest(statement)
  let slug = compute_requirement_slug(id, title)
  {
    id,
    title,
    uid,
    statement,
    statement_digest: digest,
    specification: spec_path + "#" + slug,
    priority,
    runner: { check, timeout, evidence_ceiling: ceiling },
  }
}

///|
fn sample_elf_binary_bytes() -> Bytes {
  Bytes::from_array([
    b'\x7f', b'E', b'L', b'F', b'\x02', b'\x01', b'\x01', b'\x00', b'\x00',
    b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x00', b'\x03',
    b'\x00', b'\x3e', b'\x00', b'\x01', b'\x00', b'\x00', b'\x00',
  ])
}

///|
fn sample_launcher_script_bytes() -> Bytes {
  @utf8.encode("#!/bin/sh\nexec /usr/local/bin/dw-engine \"$@\"\n")
}

///|
fn make_verified_receipt_bundle(
  validator_name : String,
  validator_binary_sha256 : String,
  tree : String,
  vetted : Bool,
  result : String,
  fallback_python_requested : Bool,
) -> (ValidatorReceiptStatus, Bytes, String) {
  let payload : ValidatorReceiptPayload = {
    schema: VALIDATOR_RECEIPT_SCHEMA,
    validator_name,
    validator_binary_sha256,
    tree,
    vetted,
    result,
    fallback_python_requested,
  }
  let bytes = encode_validator_receipt_bytes(payload)
  let sha = compute_validator_receipt_sha256(bytes)
  let status : ValidatorReceiptStatus = {
    validator_name,
    validator_binary_sha256,
    vetted,
    receipt_present: true,
    verdict: result,
    receipt_tree_sha: tree,
    active_tree_sha: tree,
    fallback_python_requested,
  }
  (status, bytes, sha)
}

///|
fn sample_valid_gate_input(
  records : Array[RequirementRecord],
  spec_md : String,
) -> SpecGateInput {
  let bin_bytes = sample_elf_binary_bytes()
  let bin_sha = sha256_bytes_hex(bin_bytes)
  let tree = "e579913cd67beee756e9001ec0dac698e810d732"
  let (vr_status, vr_bytes, vr_sha) = make_verified_receipt_bundle(
    "dw",
    bin_sha,
    tree,
    true,
    "passed",
    false,
  )
  let files : Map[String, String] = Map([])
  files.set("specs/sentence-layer/spec.md", spec_md)
  {
    active_tree_sha: tree,
    manifest_records: records,
    markdown_files: files,
    openspec_strict: {
      exit_code: 0,
      defect_count: 0,
      checked_requirement_count: records.length(),
    },
    validator_receipt: Some(vr_status),
    validator_receipt_bytes: Some(vr_bytes),
    validator_receipt_sha256: Some(vr_sha),
    validator_pin: {
      tool_name: "dw",
      target_path: "/usr/local/bin/dw",
      target_kind: CompiledEngineBinary,
      pinned_sha256: bin_sha,
      observed_engine_sha256: bin_sha,
      observed_is_script: false,
    },
    validator_binary_bytes: Some(bin_bytes),
    enforce_priority_paragraphs: true,
    enforce_500_char_cap: true,
    enforce_strict_markdown_structure: true,
  }
}

///|
test "Q03-01: single authoritative MoonBit identity library uid, slug, UTF-8 digest, and authority gate" {
  // Positive: frozen Q03-01 uid, slug, and sha256-ears-utf8-v1 digest
  let uid = RequirementUid::parse("4e4c0beb-bcfe-4055-af8c-652ec214b5be")
  assert_true(uid is Some(_))
  assert_eq(uid.unwrap().to_string(), "4e4c0beb-bcfe-4055-af8c-652ec214b5be")

  let stmt = "The shared MoonBit identity library shall serve as the sole implementation of requirement uid, slug and sha256-ears-utf8-v1 digest computation."
  let digest = compute_ears_statement_digest(stmt)
  assert_eq(
    digest.to_string(),
    "sha256-ears-utf8-v1:b06f2f3fbb65fa97bcc38c6c75d6392408799947bcee5d7952dc4332158876ef",
  )
  assert_true(EarsStatementDigest::parse(digest.to_string()) == Some(digest))

  let slug = compute_requirement_slug(
    "Q03-01",
    "Single Authoritative Identity Library",
  )
  assert_eq(slug, "requirement-q03-01-single-authoritative-identity-library")

  // Positive: multi-byte UTF-8 digest uses @utf8.encode (NOT UTF-16)
  let non_ascii = "When an input contains ∀x and 🔐, the identity library shall encode UTF-8 rather than UTF-16."
  assert_eq(
    compute_ears_statement_digest(non_ascii).to_string(),
    "sha256-ears-utf8-v1:9d5440e2613af7cfd2e9d10b340ba8b2fdaf7dcbb88888db7c9cfd19c4a636a9",
  )
  // Confirm unicode_char_count treats non-BMP emoji as 1 char vs UTF-16 length 2
  assert_eq(unicode_char_count("🔐"), 1)
  assert_eq("🔐".length(), 2)

  // Positive: DrWatt slug edge cases (punctuation deleted, space runs -> '-', dashes preserved)
  assert_eq(
    compute_drwatt_slug("Requirement: EDGE-01 Selûne_v1.0 & `code`: Foo - Bar--Baz"),
    "requirement-edge-01-selnev10-code-foo---bar--baz",
  )
  assert_eq(compute_drwatt_slug("  : Foo :  "), "foo")

  // Positive: authoritative MoonBit identity library claim accepted
  assert_eq(
    verify_identity_authority({
      tool_name: "mars1",
      implementation_lang: "moonbit",
      authority_package: "hoskinson/agentic_identity",
      conforms_to_vectors: true,
    }),
    Ok(()),
  )

  // Negative: invalid UUIDv4 (uppercase, wrong version v1, wrong variant c, short)
  assert_eq(
    RequirementUid::parse("4E4C0BEB-BCFE-4055-AF8C-652EC214B5BE"),
    None,
  )
  assert_eq(
    RequirementUid::parse("4e4c0beb-bcfe-1055-af8c-652ec214b5be"),
    None,
  )
  assert_eq(
    RequirementUid::parse("4e4c0beb-bcfe-4055-cf8c-652ec214b5be"),
    None,
  )
  assert_eq(RequirementUid::parse("not-a-uuid"), None)

  // Negative: malformed EARS digest strings
  assert_eq(EarsStatementDigest::parse("sha256:b06f2f3f"), None)
  assert_eq(
    EarsStatementDigest::parse(
      "sha256-ears-utf8-v1:B06F2F3FBB65FA97BCC38C6C75D6392408799947BCEE5D7952DC4332158876EF",
    ),
    None,
  )

  // Negative: Python prototype or unauthorized divergent implementation rejected
  assert_true(
    verify_identity_authority({
      tool_name: "ears_lint.py",
      implementation_lang: "python",
      authority_package: "hoskinson/agentic_identity",
      conforms_to_vectors: true,
    })
    is Err(UnauthorizedIdentityImplementation(_)),
  )
  assert_true(
    verify_identity_authority({
      tool_name: "rogue-slugger",
      implementation_lang: "moonbit",
      authority_package: "external/rogue_identity",
      conforms_to_vectors: true,
    })
    is Err(UnauthorizedIdentityImplementation(_)),
  )
  assert_true(
    verify_identity_authority({
      tool_name: "mars1",
      implementation_lang: "moonbit",
      authority_package: "hoskinson/agentic_identity",
      conforms_to_vectors: false,
    })
    is Err(UnauthorizedIdentityImplementation(_)),
  )
}

///|
test "Q03-02: published conformance vectors cover frozen Silverfire Q03-01..Q03-15 and reject missing/malformed vectors" {
  // Positive: all 21 published vectors verify 100% and round-trip through JSON
  let vectors = published_conformance_vectors()
  assert_eq(vectors.length(), 21)
  assert_eq(verify_conformance_vectors(vectors), Ok(21))

  let json_doc = published_conformance_vectors_json()
  let parsed = parse_conformance_vectors_json(json_doc)
  assert_eq(parsed, Ok(vectors))
  assert_true(is_valid_sha256_hex(published_conformance_vectors_sha256()))

  // Negative: empty vector suite rejected
  assert_true(verify_conformance_vectors([]) is Err(_))
  let empty_json = "{\"schema\":\"silverfire-ears-identity-vectors/1\",\"authority\":\"hoskinson/agentic_identity\",\"vectors\":[]}"
  assert_true(
    parse_conformance_vectors_json(empty_json)
    is Err(InvalidConformanceVectors(_)),
  )

  // Negative: vector missing expected_digest hash rejected
  let missing_digest_json =
    #|{"schema":"silverfire-ears-identity-vectors/1","authority":"hoskinson/agentic_identity","vectors":[{"name":"bad","category":"test","id":"T-1","title":"T","heading":"Requirement: T-1 T","uid":"4e4c0beb-bcfe-4055-af8c-652ec214b5be","statement":"The gate shall pass.","expected_slug":"requirement-t-1-t"}]}
  assert_true(
    parse_conformance_vectors_json(missing_digest_json)
    is Err(InvalidConformanceVectors(_)),
  )

  // Negative: tampered expected_digest fails verification
  let tampered : Array[EarsConformanceVector] = [
    {
      ..vectors[0],
      expected_digest: "sha256-ears-utf8-v1:0000000000000000000000000000000000000000000000000000000000000000",
    },
  ]
  assert_true(verify_conformance_vectors(tampered) is Err(_))
}

///|
test "Q03-03: reader conformance gate accepts passing verified reader and rejects failing or unverified reader" {
  let vectors = published_conformance_vectors()
  let vec_sha = published_conformance_vectors_sha256()
  let reader_bin_sha = sha256_bytes_hex(sample_elf_binary_bytes())

  // Build exact passing observations for every published vector
  let good_obs : Array[ReaderVectorObservation] = []
  for v in vectors {
    good_obs.push({
      vector_name: v.name,
      observed_uid: v.uid,
      observed_slug: v.expected_slug,
      observed_digest: v.expected_digest,
    })
  }
  let good_receipt = evaluate_reader_conformance(
    "mars1",
    reader_bin_sha,
    vectors,
    vec_sha,
    good_obs,
  )
  assert_eq(good_receipt.verdict, "passed")
  assert_eq(good_receipt.passed_count, 21)
  assert_eq(good_receipt.total_count, 21)
  assert_eq(
    verify_reader_pin_gate(Some(good_receipt), vec_sha, reader_bin_sha),
    Ok(()),
  )

  // Negative 1: missing receipt rejected
  assert_true(
    verify_reader_pin_gate(None, vec_sha, reader_bin_sha)
    is Err(ReaderConformanceRejected(_)),
  )

  // Negative 2: single divergent digest fails conformance & pin gate
  let bad_obs : Array[ReaderVectorObservation] = []
  for i = 0; i < good_obs.length(); i = i + 1 {
    if i == 0 {
      bad_obs.push({
        ..good_obs[i],
        observed_digest: "sha256-ears-utf8-v1:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      })
    } else {
      bad_obs.push(good_obs[i])
    }
  }
  let bad_receipt = evaluate_reader_conformance(
    "divergent-reader",
    reader_bin_sha,
    vectors,
    vec_sha,
    bad_obs,
  )
  assert_eq(bad_receipt.verdict, "failed")
  assert_eq(bad_receipt.passed_count, 20)
  assert_true(
    verify_reader_pin_gate(Some(bad_receipt), vec_sha, reader_bin_sha)
    is Err(ReaderConformanceRejected(_)),
  )

  // Negative 3: inconclusive verdicts and NEEDS-RUN are never accepted
  for bad_verdict in ["NEEDS-RUN", "timeout", "unknown", "unsupported", "cancelled", "tool-error", "failed"] {
    let r : ReaderConformanceReceipt = { ..good_receipt, verdict: bad_verdict }
    assert_true(
      verify_reader_pin_gate(Some(r), vec_sha, reader_bin_sha)
      is Err(ReaderConformanceRejected(_)),
    )
  }

  // Negative 4: stale vector digest or mismatched binary digest rejected
  let stale_vec_sha = "1111111111111111111111111111111111111111111111111111111111111111"
  assert_true(
    verify_reader_pin_gate(Some(good_receipt), stale_vec_sha, reader_bin_sha)
    is Err(ReaderConformanceRejected(_)),
  )
  assert_true(
    verify_reader_pin_gate(Some(good_receipt), vec_sha, stale_vec_sha)
    is Err(ReaderConformanceRejected(_)),
  )
}

///|
test "Q03-04: exact byte-for-byte identity sentence copy verifier" {
  let stmt = "The spec generator shall copy the manifest identity sentence byte for byte as the first paragraph of every requirement in spec.md."
  let rendered = render_requirement_body("Q03-04", stmt, Must)
  assert_true(rendered is Ok(_))
  let first_para = extract_first_paragraph(rendered.unwrap())
  assert_eq(verify_exact_sentence_copy("Q03-04", stmt, first_para), Ok(()))

  // Negative: uppercase SHALL rewrite rejected
  let upper_shall = "The spec generator SHALL copy the manifest identity sentence byte for byte as the first paragraph of every requirement in spec.md."
  assert_true(
    verify_exact_sentence_copy("Q03-04", stmt, upper_shall)
    is Err(ExactSentenceCopyMismatch(_, _, _)),
  )

  // Negative: wrapped whitespace rejected
  let wrapped = "The spec generator shall copy the manifest identity sentence byte for byte\nas the first paragraph of every requirement in spec.md."
  assert_true(
    verify_exact_sentence_copy("Q03-04", stmt, wrapped)
    is Err(ExactSentenceCopyMismatch(_, _, _)),
  )
}

///|
test "Q03-05 & Q03-06: mandatory and non-mandatory priority paragraph generation and verification" {
  // Q03-05 Positive: MUST emits exact "Priority MUST."
  assert_eq(generate_priority_paragraph(Must), Ok("Priority MUST."))
  assert_eq(
    verify_priority_paragraph("Q03-05", Must, Some("Priority MUST.")),
    Ok(()),
  )

  // Q03-05 Negative: missing or altered mandatory priority paragraph
  assert_true(
    verify_priority_paragraph("Q03-05", Must, None)
    is Err(InvalidPriorityParagraph(_, _, _)),
  )
  assert_true(
    verify_priority_paragraph("Q03-05", Must, Some("Priority MUST"))
    is Err(InvalidPriorityParagraph(_, _, _)),
  )
  assert_true(
    verify_priority_paragraph("Q03-05", Must, Some("Priority must."))
    is Err(InvalidPriorityParagraph(_, _, _)),
  )

  // Q03-06 Positive: non-mandatory P emits exact "Priority P. The check of this requirement MUST run."
  assert_eq(
    generate_priority_paragraph(Should),
    Ok("Priority SHOULD. The check of this requirement MUST run."),
  )
  assert_eq(
    generate_priority_paragraph(May),
    Ok("Priority MAY. The check of this requirement MUST run."),
  )
  assert_eq(
    generate_priority_paragraph(Custom("OPTIONAL")),
    Ok("Priority OPTIONAL. The check of this requirement MUST run."),
  )
  assert_eq(
    verify_priority_paragraph(
      "Q03-06",
      Should,
      Some("Priority SHOULD. The check of this requirement MUST run."),
    ),
    Ok(()),
  )

  // Q03-06 Negative: missing mandatory check clause or invalid custom priority
  assert_true(
    verify_priority_paragraph("Q03-06", Should, Some("Priority SHOULD."))
    is Err(InvalidPriorityParagraph(_, _, _)),
  )
  assert_true(
    generate_priority_paragraph(Custom(""))
    is Err(InvalidPriorityParagraph(_, _, _)),
  )
  assert_true(
    generate_priority_paragraph(Custom("MUST"))
    is Err(InvalidPriorityParagraph(_, _, _)),
  )
  assert_true(
    generate_priority_paragraph(Custom("should"))
    is Err(InvalidPriorityParagraph(_, _, _)),
  )
}

///|
test "Q03-07: trailing priority paragraph excluded from sha256-ears-utf8-v1 digest" {
  let stmt = "The identity library shall exclude the trailing priority paragraph from the sha256-ears-utf8-v1 digest computation."
  let expected = "sha256-ears-utf8-v1:68d8dbe75936ea858af8505b79e4d2dee5d68114f4eda4f00cf3c9819ce45614"
  let body_must = render_requirement_body("Q03-07", stmt, Must).unwrap()
  let body_should = render_requirement_body("Q03-07", stmt, Should).unwrap()
  let body_may = render_requirement_body("Q03-07", stmt, May).unwrap()

  assert_not_eq(body_must, body_should)
  assert_not_eq(body_should, body_may)

  // Positive: changing priority does NOT change identity digest
  let d_must = compute_rendered_requirement_digest(body_must).unwrap()
  let d_should = compute_rendered_requirement_digest(body_should).unwrap()
  let d_may = compute_rendered_requirement_digest(body_may).unwrap()
  assert_eq(d_must.to_string(), expected)
  assert_eq(d_should, d_must)
  assert_eq(d_may, d_must)
  assert_false(field_affects_requirement_digest(PriorityParagraph))

  // Negative: hashing the full rendered text including priority paragraph drifts from expected vector
  let buggy_digest = compute_ears_statement_digest(body_must)
  assert_not_eq(buggy_digest.to_string(), expected)

  // Negative: changing the identity sentence DOES change digest
  let changed_body = render_requirement_body(
    "Q03-07",
    "The identity library shall exclude the trailing priority paragraph from sha256-ears-utf8-v1 digest computation.",
    Must,
  ).unwrap()
  assert_not_eq(
    compute_rendered_requirement_digest(changed_body).unwrap(),
    d_must,
  )
}

///|
test "Q03-08: reject overlong new requirement text (> 500 chars) without waiver" {
  // Exact 500 chars with MUST: prefix (15) + filler + "." (1) + "\n\nPriority MUST." (16) = 500
  let prefix = "The gate shall "
  let filler_468 = String::make(468, 'a')
  let stmt_500 = prefix + filler_468 + "."
  let ok_500 = render_requirement_body("NEW-500", stmt_500, Must)
  assert_true(ok_500 is Ok(_))
  assert_eq(unicode_char_count(ok_500.unwrap()), 500)

  // Exact 501 chars with MUST: rejected even when waiver_requested=true
  let filler_469 = String::make(469, 'a')
  let stmt_501 = prefix + filler_469 + "."
  assert_eq(
    render_requirement_body("NEW-501", stmt_501, Must, waiver_requested=false),
    Err(OverlongNewRequirement("NEW-501", 501, 500)),
  )
  assert_eq(
    render_requirement_body("NEW-501", stmt_501, Must, waiver_requested=true),
    Err(OverlongNewRequirement("NEW-501", 501, 500)),
  )

  // Non-mandatory SHOULD paragraph is longer (56 chars + 2 = 58 chars), so same 484-char statement exceeds 500
  assert_eq(
    render_requirement_body(
      "NEW-SHOULD-OVER",
      stmt_500,
      Should,
      waiver_requested=true,
    ),
    Err(OverlongNewRequirement("NEW-SHOULD-OVER", 542, 500)),
  )
}

///|
test "Q03-09: migrate overlong legacy requirements into compliant rows with alias records" {
  let legacy_stmt = "The legacy validator shall " + String::make(490, 'x') + "."
  let legacy_uid = RequirementUid::parse("fd466662-f2ac-4b24-89e0-da854ca2e5d5").unwrap()
  let legacy_digest = compute_ears_statement_digest(legacy_stmt)
  let legacy : LegacyRequirement = {
    id: "LEG-001",
    uid: legacy_uid,
    statement: legacy_stmt,
    statement_digest: legacy_digest,
    priority: Must,
  }

  let rep1 = make_test_record(
    "LEG-001A",
    "Split Part A",
    "11111111-1111-4111-8111-111111111111",
    "The migrated validator shall enforce part A within 500 characters.",
    "specs/legacy/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L0"),
  )
  let rep2 = make_test_record(
    "LEG-001B",
    "Split Part B",
    "22222222-2222-4222-9222-222222222222",
    "The migrated validator shall enforce part B within 500 characters.",
    "specs/legacy/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L0"),
  )

  // Positive: split into 2 compliant rows with fresh UIDs and preserved legacy digest
  let plan_res = build_legacy_migration_plan(
    legacy,
    [rep1, rep2],
    "Split overlong legacy requirement LEG-001 into LEG-001A and LEG-001B",
  )
  assert_true(plan_res is Ok(_))
  let plan = plan_res.unwrap()
  assert_eq(plan.alias_record.legacy_uid, legacy_uid)
  assert_eq(plan.alias_record.legacy_statement_digest, legacy_digest)
  assert_eq(plan.alias_record.replacement_uids.length(), 2)

  // Negative 1: retiring old uid without recording alias rejected
  let missing_alias_plan : MigrationSplitPlan = {
    ..plan,
    alias_record: { ..plan.alias_record, replacement_uids: [] },
  }
  assert_true(
    validate_legacy_migration(missing_alias_plan)
    is Err(InvalidLegacyMigration(_)),
  )

  // Negative 2: silently mutating legacy digest rejected
  let mutated_digest_plan : MigrationSplitPlan = {
    ..plan,
    alias_record: {
      ..plan.alias_record,
      legacy_statement_digest: rep1.statement_digest,
    },
  }
  assert_true(
    validate_legacy_migration(mutated_digest_plan)
    is Err(InvalidLegacyMigration(_)),
  )

  // Negative 3: replacement row still exceeding 500 chars rejected
  let overlong_rep = make_test_record(
    "LEG-001C",
    "Still Overlong",
    "33333333-3333-4333-a333-333333333333",
    "The migrated validator shall " + String::make(490, 'y') + ".",
    "specs/legacy/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L0"),
  )
  assert_true(
    build_legacy_migration_plan(legacy, [rep1, overlong_rep], "bad split")
    is Err(InvalidLegacyMigration(_)),
  )

  // Negative 4: reusing old uid in replacement rejected
  let reused_uid_rep = make_test_record(
    "LEG-001D",
    "Reused UID",
    legacy_uid.to_string(),
    "The migrated validator shall keep fresh uids.",
    "specs/legacy/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L0"),
  )
  assert_true(
    build_legacy_migration_plan(legacy, [rep1, reused_uid_rep], "reused uid")
    is Err(InvalidLegacyMigration(_)),
  )

  // Negative 5: only 1 replacement (no split) rejected
  assert_true(
    build_legacy_migration_plan(legacy, [rep1], "not split")
    is Err(InvalidLegacyMigration(_)),
  )
}

///|
test "Q03-10: runner fields (check, timeout, evidence_ceiling) excluded from requirement identity" {
  // Positive: schema classification and field exclusion
  assert_eq(classify_requirement_field("statement"), IdentityStatement)
  assert_eq(classify_requirement_field("check"), RunnerCheck)
  assert_eq(classify_requirement_field("timeout"), RunnerTimeout)
  assert_eq(classify_requirement_field("evidence_ceiling"), RunnerEvidenceCeiling)
  assert_true(field_affects_requirement_digest(IdentityStatement))
  assert_false(field_affects_requirement_digest(RunnerCheck))
  assert_false(field_affects_requirement_digest(RunnerTimeout))
  assert_false(field_affects_requirement_digest(RunnerEvidenceCeiling))

  let stmt = "The requirement schema shall classify check and timeout as runner fields outside requirement identity computation."
  let rec_a = make_test_record(
    "Q03-10",
    "Runner Fields Outside Requirement Identity",
    "6217601e-d406-4803-a3ab-23e62ce923cf",
    stmt,
    "specs/sentence-layer/spec.md",
    Must,
    ["/bin/false", "NEEDS-RUN: Q03-10"],
    10,
    Some("L0"),
  )
  let rec_b = make_test_record(
    "Q03-10",
    "Runner Fields Outside Requirement Identity",
    "6217601e-d406-4803-a3ab-23e62ce923cf",
    stmt,
    "specs/sentence-layer/spec.md",
    Should,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L3"),
  )

  let (uid_a, dig_a) = compute_record_identity(rec_a)
  let (uid_b, dig_b) = compute_record_identity(rec_b)
  assert_eq(uid_a, uid_b)
  assert_eq(dig_a, dig_b)
  assert_eq(
    dig_a.to_string(),
    "sha256-ears-utf8-v1:cb82e2c9407429e328786137ab8d6abe7b401954f3346666d98ed619ee34e80f",
  )
  assert_true(records_have_same_identity_digest(rec_a, rec_b))

  // Negative: a broken digest hashing timeout drifts when timeout changes 10 -> 30
  let broken_10 = compute_ears_statement_digest(stmt + "|timeout=10")
  let broken_30 = compute_ears_statement_digest(stmt + "|timeout=30")
  assert_not_eq(broken_10, broken_30)
  assert_not_eq(broken_10, dig_a)

  // Negative: invalid runner fields detected
  assert_false(
    ({ check: [], timeout: 10, evidence_ceiling: None } : RunnerFields).is_valid(),
  )
  assert_false(
    ({ check: ["/bin/true"], timeout: 0, evidence_ceiling: None } : RunnerFields).is_valid(),
  )
  assert_false(
    ({ check: ["/bin/true"], timeout: 10, evidence_ceiling: Some("L9") } : RunnerFields).is_valid(),
  )
}

///|
test "Q03-11..Q03-15: fail-closed Spec Gate positive pass and every negative fault class" {
  let rec1 = make_test_record(
    "Q03-11",
    "Spec Gate Rejects Statement Drift",
    "7d7921e6-90c5-4788-b9f1-a0d59af77925",
    "When the first paragraph of a requirement in spec.md differs from its manifest statement, the spec gate shall fail.",
    "specs/sentence-layer/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L2"),
  )
  let rec2 = make_test_record(
    "Q03-12",
    "Spec Gate Rejects Unresolved Anchor",
    "5d845405-9a53-4a2a-bb8a-3d201b240d22",
    "When any requirement specification anchor fails to resolve to a heading in its target Markdown file, the spec gate shall fail.",
    "specs/sentence-layer/spec.md",
    Should,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L2"),
  )
  let scen = "#### Scenario: Acceptance\n\n- **GIVEN** a valid input\n- **WHEN** checked\n- **THEN** it passes"
  let block1 = render_requirement_block(rec1, scen).unwrap()
  let block2 = render_requirement_block(rec2, scen).unwrap()
  let valid_spec_md = "# Sentence layer\n\n## ADDED Requirements\n\n" +
    block1 +
    "\n\n" +
    block2 +
    "\n"

  // Positive: all Q03-11..Q03-15 conditions satisfied -> spec gate passes
  let base_input = sample_valid_gate_input([rec1, rec2], valid_spec_md)
  let ok_report = evaluate_spec_gate(base_input)
  assert_eq(ok_report.verdict, "passed")
  assert_true(ok_report.passed)
  assert_eq(ok_report.checked_requirements, 2)
  assert_eq(ok_report.findings.length(), 0)

  // Q03-11 Negative: manual word edit in spec.md first paragraph causes drift failure
  let drifted_md = valid_spec_md.replace(
    old="differs from its manifest statement",
    new="differs from the manifest statement",
  )
  let drift_files : Map[String, String] = Map([])
  drift_files.set("specs/sentence-layer/spec.md", drifted_md)
  let drift_report = evaluate_spec_gate({
    ..base_input,
    markdown_files: drift_files,
  })
  assert_eq(drift_report.verdict, "failed")
  assert_false(drift_report.passed)
  assert_true(
    drift_report.findings.iter().any(fn(f) {
      f.code == "Q03-11-STATEMENT-DRIFT" && f.requirement_id == "Q03-11"
    }),
  )

  // Q03-12 Negative: renamed/missing anchor fails
  let bad_anchor_rec : RequirementRecord = {
    ..rec2,
    specification: "specs/sentence-layer/spec.md#requirement-q03-12-renamed-missing-anchor",
  }
  let anchor_report = evaluate_spec_gate({
    ..base_input,
    manifest_records: [rec1, bad_anchor_rec],
  })
  assert_eq(anchor_report.verdict, "failed")
  assert_false(anchor_report.passed)
  assert_true(
    anchor_report.findings.iter().any(fn(f) {
      f.code == "Q03-12-UNRESOLVED-ANCHOR" && f.requirement_id == "Q03-12"
    }),
  )

  // Q03-12 Negative: heading inside fenced code block does NOT count as an anchor
  let fenced_md = "# Sentence layer\n\n## ADDED Requirements\n\n```markdown\n" +
    block1 +
    "\n```\n\n" +
    block2 +
    "\n"
  let fenced_files : Map[String, String] = Map([])
  fenced_files.set("specs/sentence-layer/spec.md", fenced_md)
  let fenced_report = evaluate_spec_gate({
    ..base_input,
    markdown_files: fenced_files,
  })
  assert_eq(fenced_report.verdict, "failed")
  assert_false(fenced_report.passed)
  assert_true(
    fenced_report.findings.iter().any(fn(f) {
      f.code == "Q03-12-UNRESOLVED-ANCHOR" && f.requirement_id == "Q03-11"
    }),
  )

  // Q03-13 Negative: strict OpenSpec non-zero exit fails gate
  let os_fail_report = evaluate_spec_gate({
    ..base_input,
    openspec_strict: {
      exit_code: 1,
      defect_count: 1,
      checked_requirement_count: 2,
    },
  })
  assert_eq(os_fail_report.verdict, "failed")
  assert_false(os_fail_report.passed)
  assert_true(
    os_fail_report.findings.iter().any(fn(f) {
      f.code == "Q03-13-STRICT-OPENSPEC"
    }),
  )

  // Q03-13 Negative: zero checked requirements fails even with exit_code 0
  let os_zero_report = evaluate_spec_gate({
    ..base_input,
    openspec_strict: {
      exit_code: 0,
      defect_count: 0,
      checked_requirement_count: 0,
    },
  })
  assert_eq(os_zero_report.verdict, "failed")
  assert_false(os_zero_report.passed)

  // Q03-14 Negative: missing validator Receipt fails closed (T-OWN-04)
  let missing_val = evaluate_spec_gate({
    ..base_input,
    validator_receipt: None,
  })
  assert_eq(missing_val.verdict, "failed")
  assert_false(missing_val.passed)
  assert_true(
    missing_val.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )

  // Q03-14 Negative: NEEDS-RUN, failed, timeout, unvetted, stale tree, and Python fallback ALL fail closed
  let base_vr = base_input.validator_receipt.unwrap()
  let bin_sha = base_input.validator_pin.pinned_sha256
  let active_tree = base_input.active_tree_sha
  for bad_case in [
    make_verified_receipt_bundle("dw", bin_sha, active_tree, true, "NEEDS-RUN", false),
    make_verified_receipt_bundle("dw", bin_sha, active_tree, true, "failed", false),
    make_verified_receipt_bundle("dw", bin_sha, active_tree, true, "timeout", false),
    make_verified_receipt_bundle("dw", bin_sha, active_tree, false, "passed", false),
    make_verified_receipt_bundle(
      "dw",
      bin_sha,
      "0000000000000000000000000000000000000000",
      true,
      "passed",
      false,
    ),
    make_verified_receipt_bundle("dw", bin_sha, active_tree, true, "passed", true),
  ] {
    let (bad_vr, bad_bytes, bad_sha) = bad_case
    let r = evaluate_spec_gate({
      ..base_input,
      validator_receipt: Some(bad_vr),
      validator_receipt_bytes: Some(bad_bytes),
      validator_receipt_sha256: Some(bad_sha),
    })
    assert_eq(r.verdict, "failed")
    assert_false(r.passed)
    assert_true(
      r.findings.iter().any(fn(f) {
        f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
      }),
    )
  }
  let absent_flag_r = evaluate_spec_gate({
    ..base_input,
    validator_receipt: Some({ ..base_vr, receipt_present: false }),
  })
  assert_eq(absent_flag_r.verdict, "failed")
  assert_false(absent_flag_r.passed)
  assert_true(
    absent_flag_r.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )

  // Q03-15 Negative: wrapper/launcher script pinned instead of compiled engine binary is REJECTED
  let script_bytes = sample_launcher_script_bytes()
  let script_sha = sha256_bytes_hex(script_bytes)
  assert_true(detect_launcher_script_bytes(script_bytes))
  assert_false(detect_launcher_script_bytes(sample_elf_binary_bytes()))
  assert_true(is_compiled_binary_magic(sample_elf_binary_bytes()))
  assert_false(is_compiled_binary_magic(script_bytes))

  let script_pin_report = evaluate_spec_gate({
    ..base_input,
    validator_pin: {
      tool_name: "dw",
      target_path: "/usr/local/bin/dw",
      target_kind: CompiledEngineBinary,
      pinned_sha256: script_sha,
      observed_engine_sha256: script_sha,
      observed_is_script: false,
    },
    validator_binary_bytes: Some(script_bytes),
  })
  assert_eq(script_pin_report.verdict, "failed")
  assert_false(script_pin_report.passed)
  assert_true(
    script_pin_report.findings.iter().any(fn(f) {
      f.code == "Q03-15-VALIDATOR-BINARY-PIN"
    }),
  )

  // Q03-15 Negative: compiled binary with mismatched SHA-256 digest is REJECTED
  let mismatch_pin_report = evaluate_spec_gate({
    ..base_input,
    validator_pin: {
      ..base_input.validator_pin,
      pinned_sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    },
  })
  assert_eq(mismatch_pin_report.verdict, "failed")
  assert_false(mismatch_pin_report.passed)
  assert_true(
    mismatch_pin_report.findings.iter().any(fn(f) {
      f.code == "Q03-15-VALIDATOR-BINARY-PIN"
    }),
  )
}

///|
test "W1-07 (Q03-03): recompute exercised vector corpus digest and reject changed/tampered vectors" {
  let vectors = published_conformance_vectors()
  let published_bytes = published_conformance_vectors_bytes()
  let published_sha = published_conformance_vectors_sha256()
  let reader_bin = sample_elf_binary_bytes()
  let reader_bin_sha = sha256_bytes_hex(reader_bin)

  let good_obs : Array[ReaderVectorObservation] = []
  for v in vectors {
    good_obs.push({
      vector_name: v.name,
      observed_uid: v.uid,
      observed_slug: v.expected_slug,
      observed_digest: v.expected_digest,
    })
  }

  // Positive: evaluating exact canonical published corpus bytes passes and binds exact sha256
  let bytes_receipt = evaluate_reader_conformance_corpus_bytes(
    "mars1",
    reader_bin_sha,
    published_bytes,
    good_obs,
  ).unwrap()
  assert_eq(bytes_receipt.verdict, "passed")
  assert_eq(bytes_receipt.vectors_sha256, published_sha)
  assert_eq(bytes_receipt.passed_count, 21)
  assert_eq(bytes_receipt.total_count, 21)
  assert_eq(bytes_receipt.failures.length(), 0)
  assert_eq(
    verify_reader_pin_gate(
      Some(bytes_receipt),
      published_sha,
      reader_bin_sha,
      expected_reader_name=Some("mars1"),
      published_corpus_bytes=Some(published_bytes),
      reader_binary_bytes=Some(reader_bin),
    ),
    Ok(()),
  )

  // Negative 1: subset vectors with caller-supplied canonical published digest MUST be recomputed & rejected
  let subset_vectors = [vectors[0]]
  let subset_obs = [good_obs[0]]
  let forged_receipt = evaluate_reader_conformance(
    "mars1",
    reader_bin_sha,
    subset_vectors,
    published_sha,
    subset_obs,
  )
  let expected_subset_sha = sha256_utf8_hex(
    encode_conformance_vectors_json(subset_vectors),
  )
  assert_eq(forged_receipt.vectors_sha256, expected_subset_sha)
  assert_not_eq(forged_receipt.vectors_sha256, published_sha)
  assert_eq(forged_receipt.verdict, "failed")
  assert_true(forged_receipt.failures.length() > 0)
  assert_true(
    verify_reader_pin_gate(Some(forged_receipt), published_sha, reader_bin_sha)
    is Err(ReaderConformanceRejected(_)),
  )

  // Negative 2: mutated vector statement + recomputed vector digest still rejected against published corpus
  let mutated_stmt = "The mutated identity library shall diverge from published corpus."
  let mutated_vectors : Array[EarsConformanceVector] = []
  let mutated_obs : Array[ReaderVectorObservation] = []
  for i = 0; i < vectors.length(); i = i + 1 {
    if i == 0 {
      let mut_dig = compute_ears_statement_digest(mutated_stmt).to_string()
      mutated_vectors.push({
        ..vectors[0],
        statement: mutated_stmt,
        expected_digest: mut_dig,
      })
      mutated_obs.push({ ..good_obs[0], observed_digest: mut_dig })
    } else {
      mutated_vectors.push(vectors[i])
      mutated_obs.push(good_obs[i])
    }
  }
  let mutated_sha = sha256_utf8_hex(encode_conformance_vectors_json(mutated_vectors))
  assert_not_eq(mutated_sha, published_sha)
  let mutated_receipt = evaluate_reader_conformance(
    "mars1",
    reader_bin_sha,
    mutated_vectors,
    mutated_sha,
    mutated_obs,
  )
  assert_eq(mutated_receipt.vectors_sha256, mutated_sha)
  assert_eq(mutated_receipt.verdict, "failed")
  // Even if caller supplies mutated_sha as BOTH receipt digest and expected digest, gate MUST reject
  let forged_passing_mutated : ReaderConformanceReceipt = {
    reader_name: "mars1",
    reader_binary_sha256: reader_bin_sha,
    vectors_sha256: mutated_sha,
    verdict: "passed",
    passed_count: 21,
    total_count: 21,
    failures: [],
  }
  assert_true(
    verify_reader_pin_gate(
      Some(forged_passing_mutated),
      mutated_sha,
      reader_bin_sha,
    )
    is Err(ReaderConformanceRejected(_)),
  )

  // Negative 3: raw corpus bytes altered even by whitespace MUST be rejected
  let padded_bytes = @utf8.encode(published_conformance_vectors_json() + "\n")
  let padded_receipt = evaluate_reader_conformance_corpus_bytes(
    "mars1",
    reader_bin_sha,
    padded_bytes,
    good_obs,
  ).unwrap()
  assert_eq(padded_receipt.verdict, "failed")
  assert_not_eq(padded_receipt.vectors_sha256, published_sha)
  assert_true(
    verify_reader_pin_gate(
      Some(bytes_receipt),
      published_sha,
      reader_bin_sha,
      published_corpus_bytes=Some(padded_bytes),
    )
    is Err(ReaderConformanceRejected(_)),
  )

  // Negative 4: mismatched reader name or launcher script reader binary bytes MUST be rejected
  assert_true(
    verify_reader_pin_gate(
      Some(bytes_receipt),
      published_sha,
      reader_bin_sha,
      expected_reader_name=Some("different-reader"),
    )
    is Err(ReaderConformanceRejected(_)),
  )
  let script_bytes = sample_launcher_script_bytes()
  let script_sha = sha256_bytes_hex(script_bytes)
  let script_receipt = evaluate_reader_conformance(
    "mars1",
    script_sha,
    vectors,
    published_sha,
    good_obs,
  )
  assert_true(
    verify_reader_pin_gate(
      Some(script_receipt),
      published_sha,
      script_sha,
      reader_binary_bytes=Some(script_bytes),
    )
    is Err(ReaderConformanceRejected(_)),
  )
}

///|
test "W1-07 (Q03-14/Q03-15): validator receipt bound to exact pinned engine name, verified binary digest, and active tree" {
  let rec = make_test_record(
    "Q03-14",
    "Spec Gate Enforces Pinned Validator Receipt",
    "838d166a-664a-4cf8-8a05-8bd786fc6868",
    "When the pinned validator fails or lacks a passing current Receipt, the spec gate shall fail closed.",
    "specs/sentence-layer/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L0"),
  )
  let scen = "#### Scenario: Acceptance\n\n- **GIVEN** a valid input\n- **WHEN** checked\n- **THEN** it passes"
  let spec_md = "# Sentence layer\n\n## ADDED Requirements\n\n" +
    render_requirement_block(rec, scen).unwrap() +
    "\n"
  let base_input = sample_valid_gate_input([rec], spec_md)
  let base_vr = base_input.validator_receipt.unwrap()
  let bin_sha = base_input.validator_pin.pinned_sha256
  let active_tree = base_input.active_tree_sha

  // Positive: matching pinned validator engine name, exact verified compiled binary SHA-256, and active tree passes
  let ok_report = evaluate_spec_gate(base_input)
  assert_eq(ok_report.verdict, "passed")
  assert_true(ok_report.passed)
  assert_eq(ok_report.findings.length(), 0)

  // Negative 1: current passing verified receipt from a DIFFERENT validator name is REJECTED
  let (wn_status, wn_bytes, wn_sha) = make_verified_receipt_bundle(
    "unpinned-other-validator",
    bin_sha,
    active_tree,
    true,
    "passed",
    false,
  )
  let wrong_name_report = evaluate_spec_gate({
    ..base_input,
    validator_receipt: Some(wn_status),
    validator_receipt_bytes: Some(wn_bytes),
    validator_receipt_sha256: Some(wn_sha),
  })
  assert_eq(wrong_name_report.verdict, "failed")
  assert_false(wrong_name_report.passed)
  assert_true(
    wrong_name_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-IDENTITY-MISMATCH"
    }),
  )

  // Negative 2: current passing verified receipt with DIFFERENT executed engine binary SHA-256 is REJECTED
  let other_elf = Bytes::from_array([
    b'\x7f', b'E', b'L', b'F', b'\x02', b'\x01', b'\x01', b'\x09',
  ])
  let other_sha = sha256_bytes_hex(other_elf)
  let (wd_status, wd_bytes, wd_sha) = make_verified_receipt_bundle(
    "dw",
    other_sha,
    active_tree,
    true,
    "passed",
    false,
  )
  let wrong_digest_report = evaluate_spec_gate({
    ..base_input,
    validator_receipt: Some(wd_status),
    validator_receipt_bytes: Some(wd_bytes),
    validator_receipt_sha256: Some(wd_sha),
  })
  assert_eq(wrong_digest_report.verdict, "failed")
  assert_false(wrong_digest_report.passed)
  assert_true(
    wrong_digest_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-IDENTITY-MISMATCH"
    }),
  )

  // Negative 3: empty/malformed validator_binary_sha256 on receipt is REJECTED
  let (ed_status, ed_bytes, ed_sha) = make_verified_receipt_bundle(
    "dw",
    "",
    active_tree,
    true,
    "passed",
    false,
  )
  let empty_digest_report = evaluate_spec_gate({
    ..base_input,
    validator_receipt: Some(ed_status),
    validator_receipt_bytes: Some(ed_bytes),
    validator_receipt_sha256: Some(ed_sha),
  })
  assert_eq(empty_digest_report.verdict, "failed")
  assert_false(empty_digest_report.passed)
  assert_true(
    empty_digest_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )

  // Negative 4: missing validator engine binary bytes (None or empty) is REJECTED fail-closed
  assert_true(
    verify_validator_binary_pin(base_input.validator_pin, target_bytes=None)
    is Err(ValidatorBinaryPinRejected(_)),
  )
  assert_true(
    verify_validator_binary_pin(
      base_input.validator_pin,
      target_bytes=Some(Bytes::make(0, b'\x00')),
    )
    is Err(ValidatorBinaryPinRejected(_)),
  )
  let missing_bytes_report = evaluate_spec_gate({
    ..base_input,
    validator_binary_bytes: None,
  })
  assert_eq(missing_bytes_report.verdict, "failed")
  assert_false(missing_bytes_report.passed)
  assert_true(
    missing_bytes_report.findings.iter().any(fn(f) {
      f.code == "Q03-15-VALIDATOR-BINARY-PIN"
    }),
  )

  // Negative 5: tampered engine bytes (differing from pin while pin metadata claims match) is REJECTED
  let tampered_bytes_report = evaluate_spec_gate({
    ..base_input,
    validator_binary_bytes: Some(other_elf),
  })
  assert_eq(tampered_bytes_report.verdict, "failed")
  assert_false(tampered_bytes_report.passed)
  assert_true(
    tampered_bytes_report.findings.iter().any(fn(f) {
      f.code == "Q03-15-VALIDATOR-BINARY-PIN"
    }),
  )

  // Negative 6: launcher script bytes even if receipt/pin hash the script is REJECTED
  let script_bytes = sample_launcher_script_bytes()
  let script_sha = sha256_bytes_hex(script_bytes)
  let (sc_status, sc_bytes, sc_sha) = make_verified_receipt_bundle(
    "dw",
    script_sha,
    active_tree,
    true,
    "passed",
    false,
  )
  let script_report = evaluate_spec_gate({
    ..base_input,
    validator_receipt: Some(sc_status),
    validator_receipt_bytes: Some(sc_bytes),
    validator_receipt_sha256: Some(sc_sha),
    validator_pin: {
      ..base_input.validator_pin,
      pinned_sha256: script_sha,
      observed_engine_sha256: script_sha,
    },
    validator_binary_bytes: Some(script_bytes),
  })
  assert_eq(script_report.verdict, "failed")
  assert_false(script_report.passed)
  assert_true(
    script_report.findings.iter().any(fn(f) {
      f.code == "Q03-15-VALIDATOR-BINARY-PIN"
    }),
  )

  // Negative 7: malformed/non-hex tree OID is REJECTED even when all tree fields agree
  let (bt_status, bt_bytes, bt_sha) = make_verified_receipt_bundle(
    "dw",
    bin_sha,
    "not-a-git-oid",
    true,
    "passed",
    false,
  )
  let bad_tree_report = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: "not-a-git-oid",
    validator_receipt: Some(bt_status),
    validator_receipt_bytes: Some(bt_bytes),
    validator_receipt_sha256: Some(bt_sha),
  })
  assert_eq(bad_tree_report.verdict, "failed")
  assert_false(bad_tree_report.passed)
  assert_true(
    bad_tree_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )

  // Negative 8: owner-open T-OWN-04 remains fail-closed when receipt is absent
  let t_own_04_report = evaluate_spec_gate({
    ..base_input,
    validator_receipt: None,
    validator_receipt_bytes: None,
    validator_receipt_sha256: None,
  })
  assert_eq(t_own_04_report.verdict, "failed")
  assert_false(t_own_04_report.passed)
  assert_true(
    t_own_04_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )
  // Also fail closed when status is present without verified receipt bytes
  let status_only_report = evaluate_spec_gate({
    ..base_input,
    validator_receipt: Some(base_vr),
    validator_receipt_bytes: None,
    validator_receipt_sha256: None,
  })
  assert_eq(status_only_report.verdict, "failed")
  assert_false(status_only_report.passed)
  assert_true(
    status_only_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )
}

///|
test "W1-08 (Q03-07/Q03-10): shared digest-input projection is independent of priority, check, timeout, evidence_ceiling and sensitive to statement" {
  let stmt = "The requirement schema shall classify check and timeout as runner fields outside requirement identity computation."
  let base_rec = make_test_record(
    "Q03-10",
    "Runner Fields Outside Requirement Identity",
    "6217601e-d406-4803-a3ab-23e62ce923cf",
    stmt,
    "specs/sentence-layer/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    10,
    Some("L0"),
  )

  // Shared canonical digest-input projection must match exact domain || 0x00 || utf8(statement) bytes
  let base_proj = project_record_digest_input(base_rec)
  let expected_domain = @utf8.encode(EARS_DIGEST_DOMAIN)
  let expected_stmt = @utf8.encode(stmt)
  assert_eq(
    base_proj.length(),
    expected_domain.length() + 1 + expected_stmt.length(),
  )
  for i = 0; i < expected_domain.length(); i = i + 1 {
    assert_eq(base_proj[i], expected_domain[i])
  }
  assert_eq(base_proj[expected_domain.length()], b'\x00')
  for i = 0; i < expected_stmt.length(); i = i + 1 {
    assert_eq(base_proj[expected_domain.length() + 1 + i], expected_stmt[i])
  }
  let (base_uid, base_dig) = compute_record_identity(base_rec)
  assert_eq(base_uid, base_rec.uid)
  assert_eq(
    base_dig.hex(),
    sha256_bytes_hex(Bytes::from_array(base_proj[:])),
  )

  // 1. Differing ONLY in priority (Must -> Should, May, Custom("OPTIONAL"))
  for prio in [Should, May, Custom("OPTIONAL")] {
    let rec_prio : RequirementRecord = { ..base_rec, priority: prio }
    assert_eq(project_record_digest_input(rec_prio), base_proj)
    assert_eq(compute_record_identity(rec_prio), (base_uid, base_dig))
    assert_true(records_have_same_identity_digest(base_rec, rec_prio))
  }

  // 2. Differing ONLY in runner.check
  let rec_check : RequirementRecord = {
    ..base_rec,
    runner: { ..base_rec.runner, check: ["/bin/false", "NEEDS-RUN: Q03-10", "--verbose"] },
  }
  assert_eq(project_record_digest_input(rec_check), base_proj)
  assert_eq(compute_record_identity(rec_check), (base_uid, base_dig))
  assert_true(records_have_same_identity_digest(base_rec, rec_check))

  // 3. Differing ONLY in runner.timeout
  let rec_timeout : RequirementRecord = {
    ..base_rec,
    runner: { ..base_rec.runner, timeout: 120 },
  }
  assert_eq(project_record_digest_input(rec_timeout), base_proj)
  assert_eq(compute_record_identity(rec_timeout), (base_uid, base_dig))
  assert_true(records_have_same_identity_digest(base_rec, rec_timeout))

  // 4. Differing ONLY in runner.evidence_ceiling (Some("L0") -> None, Some("L1"), Some("L2"), Some("L3"))
  for ceil in [None, Some("L1"), Some("L2"), Some("L3")] {
    let rec_ceil : RequirementRecord = {
      ..base_rec,
      runner: { ..base_rec.runner, evidence_ceiling: ceil },
    }
    assert_eq(project_record_digest_input(rec_ceil), base_proj)
    assert_eq(compute_record_identity(rec_ceil), (base_uid, base_dig))
    assert_true(records_have_same_identity_digest(base_rec, rec_ceil))
  }

  // 5. Differing in statement (even 1 character) MUST produce different projected bytes and different digest
  let alt_stmt = "The requirement schema shall classify check and timeout as runner fields outside requirement identity computations."
  let rec_stmt : RequirementRecord = {
    ..base_rec,
    statement: alt_stmt,
    statement_digest: compute_ears_statement_digest(alt_stmt),
  }
  assert_not_eq(project_record_digest_input(rec_stmt), base_proj)
  let (_, alt_dig) = compute_record_identity(rec_stmt)
  assert_not_eq(alt_dig, base_dig)
  assert_false(records_have_same_identity_digest(base_rec, rec_stmt))
}

///|
test "W1-07 r3 (Q03-14/Q03-15): bind verified validator receipt to independent gate-context active tree and decoded receipt data" {
  let rec = make_test_record(
    "Q03-14",
    "Spec Gate Enforces Pinned Validator Receipt",
    "838d166a-664a-4cf8-8a05-8bd786fc6868",
    "When the pinned validator fails or lacks a passing current Receipt, the spec gate shall fail closed.",
    "specs/sentence-layer/spec.md",
    Must,
    ["./bin/selune", "test", "identity"],
    30,
    Some("L0"),
  )
  let scen = "#### Scenario: Acceptance\n\n- **GIVEN** a valid input\n- **WHEN** checked\n- **THEN** it passes"
  let spec_md = "# Sentence layer\n\n## ADDED Requirements\n\n" +
    render_requirement_block(rec, scen).unwrap() +
    "\n"
  let tree_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let tree_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  assert_not_eq(tree_a, tree_b)
  let base_input = sample_valid_gate_input([rec], spec_md)
  let bin_sha = base_input.validator_pin.pinned_sha256

  // Build an unchanged passing verified receipt and status from tree A
  // (both status.receipt_tree_sha and status.active_tree_sha equal tree_a).
  let (tree_a_status, tree_a_bytes, tree_a_sha) = make_verified_receipt_bundle(
    "dw",
    bin_sha,
    tree_a,
    true,
    "passed",
    false,
  )
  assert_eq(tree_a_status.receipt_tree_sha, tree_a)
  assert_eq(tree_a_status.active_tree_sha, tree_a)
  // Sanity: at gate-context tree A, the tree-A verified receipt passes.
  let at_tree_a = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_a,
    validator_receipt: Some(tree_a_status),
    validator_receipt_bytes: Some(tree_a_bytes),
    validator_receipt_sha256: Some(tree_a_sha),
  })
  assert_eq(at_tree_a.verdict, "passed")
  assert_true(at_tree_a.passed)

  // 1. Unchanged passing receipt/status from tree A evaluated at gate-context tree B -> REJECTED!
  let stale_at_tree_b = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some(tree_a_status),
    validator_receipt_bytes: Some(tree_a_bytes),
    validator_receipt_sha256: Some(tree_a_sha),
  })
  assert_eq(stale_at_tree_b.verdict, "failed")
  assert_false(stale_at_tree_b.passed)
  assert_true(
    stale_at_tree_b.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )
  // Even if caller updates status.active_tree_sha to tree_b while keeping tree_a receipt bytes -> REJECTED!
  let spoofed_status_tree_b = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some({ ..tree_a_status, active_tree_sha: tree_b }),
    validator_receipt_bytes: Some(tree_a_bytes),
    validator_receipt_sha256: Some(tree_a_sha),
  })
  assert_eq(spoofed_status_tree_b.verdict, "failed")
  assert_false(spoofed_status_tree_b.passed)
  assert_true(
    spoofed_status_tree_b.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )

  // 2. Valid verified receipt bound to pinned engine bytes and matching gate-context tree B -> ACCEPTED!
  let (tree_b_status, tree_b_bytes, tree_b_sha) = make_verified_receipt_bundle(
    "dw",
    bin_sha,
    tree_b,
    true,
    "passed",
    false,
  )
  let verified_b = verify_validator_receipt_bytes(tree_b_bytes, tree_b_sha).unwrap()
  assert_eq(
    ValidatorReceiptStatus::from_verified_receipt(verified_b),
    tree_b_status,
  )
  let at_tree_b = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some(tree_b_status),
    validator_receipt_bytes: Some(tree_b_bytes),
    validator_receipt_sha256: Some(tree_b_sha),
  })
  assert_eq(at_tree_b.verdict, "passed")
  assert_true(at_tree_b.passed)
  assert_eq(at_tree_b.findings.length(), 0)

  // 3. Tampered receipt bytes / mismatched validator_receipt_sha256 -> REJECTED!
  let tampered_bytes = @utf8.encode(
    encode_validator_receipt_json({
      schema: VALIDATOR_RECEIPT_SCHEMA,
      validator_name: "dw",
      validator_binary_sha256: bin_sha,
      tree: tree_b,
      vetted: true,
      result: "passed",
      fallback_python_requested: false,
    }) +
    " ",
  )
  assert_true(
    verify_validator_receipt_bytes(tampered_bytes, tree_b_sha)
    is Err(ValidatorReceiptRejected(_)),
  )
  // Digest mismatch is rejected BEFORE decoding malformed/invalid-verdict payload
  let bad_payload_bytes = @utf8.encode("{\"result\":\"NOT_A_VERDICT\",")
  match verify_validator_receipt_bytes(bad_payload_bytes, tree_b_sha) {
    Err(ValidatorReceiptRejected(msg)) =>
      assert_true(msg.contains("sha256 mismatch"))
    _ => fail("expected sha256 mismatch before JSON decode")
  }
  // Duplicate keys in receipt JSON are rejected even when digest matches
  let dup_key_bytes = @utf8.encode(
    "{\"schema\":\"" +
    VALIDATOR_RECEIPT_SCHEMA +
    "\",\"validator_name\":\"dw\",\"validator_binary_sha256\":\"" +
    bin_sha +
    "\",\"tree\":\"" +
    tree_b +
    "\",\"vetted\":true,\"result\":\"failed\",\"result\":\"passed\",\"fallback_python_requested\":false}",
  )
  let dup_key_sha = compute_validator_receipt_sha256(dup_key_bytes)
  assert_true(
    verify_validator_receipt_bytes(dup_key_bytes, dup_key_sha)
    is Err(ValidatorReceiptRejected(_)),
  )
  let tampered_receipt_report = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some(tree_b_status),
    validator_receipt_bytes: Some(tampered_bytes),
    validator_receipt_sha256: Some(tree_b_sha),
  })
  assert_eq(tampered_receipt_report.verdict, "failed")
  assert_false(tampered_receipt_report.passed)
  assert_true(
    tampered_receipt_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )
  let wrong_sha_report = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some(tree_b_status),
    validator_receipt_bytes: Some(tree_b_bytes),
    validator_receipt_sha256: Some(
      "1111111111111111111111111111111111111111111111111111111111111111",
    ),
  })
  assert_eq(wrong_sha_report.verdict, "failed")
  assert_false(wrong_sha_report.passed)
  assert_true(
    wrong_sha_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )

  // 4. Contradictory caller ValidatorReceiptStatus vs decoded receipt bytes -> REJECTED!
  // (a) Receipt bytes say result="failed", while caller status falsely claims verdict="passed"
  let (_, fail_bytes, fail_sha) = make_verified_receipt_bundle(
    "dw",
    bin_sha,
    tree_b,
    true,
    "failed",
    false,
  )
  let contradict_verdict = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some(tree_b_status),
    validator_receipt_bytes: Some(fail_bytes),
    validator_receipt_sha256: Some(fail_sha),
  })
  assert_eq(contradict_verdict.verdict, "failed")
  assert_false(contradict_verdict.passed)
  assert_true(
    contradict_verdict.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )
  assert_true(
    contradict_verdict.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-RECEIPT-MISMATCH"
    }),
  )
  // (b) Receipt bytes say validator_name="other-validator", while caller status falsely claims "dw"
  let (_, other_eng_bytes, other_eng_sha) = make_verified_receipt_bundle(
    "other-validator",
    bin_sha,
    tree_b,
    true,
    "passed",
    false,
  )
  let contradict_engine = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some(tree_b_status),
    validator_receipt_bytes: Some(other_eng_bytes),
    validator_receipt_sha256: Some(other_eng_sha),
  })
  assert_eq(contradict_engine.verdict, "failed")
  assert_false(contradict_engine.passed)
  assert_true(
    contradict_engine.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-IDENTITY-MISMATCH"
    }),
  )
  assert_true(
    contradict_engine.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-RECEIPT-MISMATCH"
    }),
  )
  // (c) Receipt bytes say vetted=false, while caller status falsely claims vetted=true
  let (_, unvetted_bytes, unvetted_sha) = make_verified_receipt_bundle(
    "dw",
    bin_sha,
    tree_b,
    false,
    "passed",
    false,
  )
  let contradict_vetted = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: Some(tree_b_status),
    validator_receipt_bytes: Some(unvetted_bytes),
    validator_receipt_sha256: Some(unvetted_sha),
  })
  assert_eq(contradict_vetted.verdict, "failed")
  assert_false(contradict_vetted.passed)
  assert_true(
    contradict_vetted.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )
  assert_true(
    contradict_vetted.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-RECEIPT-MISMATCH"
    }),
  )

  // 5. Absent receipt (T-OWN-04 open) -> REJECTED!
  let absent_report = evaluate_spec_gate({
    ..base_input,
    active_tree_sha: tree_b,
    validator_receipt: None,
    validator_receipt_bytes: None,
    validator_receipt_sha256: None,
  })
  assert_eq(absent_report.verdict, "failed")
  assert_false(absent_report.passed)
  assert_true(
    absent_report.findings.iter().any(fn(f) {
      f.code == "Q03-14-VALIDATOR-FAIL-CLOSED"
    }),
  )
}
