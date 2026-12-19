///|
test "interface-digest CLI without coherence matches library digest" {
  let sig = "pub fn f(x : Int) -> Int"
  let got = compute_interface_digest_cli(["identity-cli", "interface-digest", sig])
  let expected = @id.compute_interface_digest(sig).to_string()
  assert_eq(got, Ok(expected))
  assert_true(expected.has_prefix("if:sha256:"))
}

///|
test "interface-digest CLI with --coherence supports multiple and repeated flags" {
  let sig = "pub fn f(x : Int) -> Int"
  let plain = compute_interface_digest_cli(["identity-cli", "interface-digest", sig])
  let with_coh_multi = compute_interface_digest_cli([
    "identity-cli", "interface-digest", sig, "--coherence", "impl Show for Token",
    "impl Eq for Token",
  ])
  let with_coh_repeated = compute_interface_digest_cli([
    "identity-cli", "interface-digest", sig, "--coherence", "impl Eq for Token",
    "--coherence", "impl Show for Token",
  ])
  let expected = @id.compute_interface_digest(
    sig,
    trait_coherence_set=["impl Show for Token", "impl Eq for Token"],
  ).to_string()
  assert_eq(with_coh_multi, Ok(expected))
  assert_eq(with_coh_repeated, Ok(expected))
  assert_true(plain != with_coh_multi)
}

///|
test "interface-digest CLI rejects malformed arguments" {
  assert_true(
    compute_interface_digest_cli([
      "identity-cli", "interface-digest", "pub fn f(x : Int) -> Int", "--coherence",
    ])
    is Err(_),
  )
  assert_true(
    compute_interface_digest_cli([
      "identity-cli", "interface-digest", "--coherence", "impl Show for Token",
    ])
    is Err(_),
  )
  assert_true(
    compute_interface_digest_cli([
      "identity-cli", "interface-digest", "pub fn f(x : Int) -> Int", "extra",
    ])
    is Err(_),
  )
}

///|
test "Q03-02: published corpus/ears_digest_vectors.json matches authoritative MoonBit vectors byte-for-byte" {
  let raw = @fs.read_file_to_string("corpus/ears_digest_vectors.json") catch {
    _ => abort("missing libs/identity/corpus/ears_digest_vectors.json")
  }
  assert_eq(raw, @id.published_conformance_vectors_json())
  assert_eq(verify_ears_vectors_file("corpus/ears_digest_vectors.json"), Ok(21))
}

///|
test "Q03-01..Q03-15: real frozen Silverfire requirements.json and sentence-layer/spec.md verify against libs/identity" {
  let req_path = "../../openspec/changes/silverfire-v1-0-0/requirements.json"
  let spec_path = "../../openspec/changes/silverfire-v1-0-0/specs/sentence-layer/spec.md"
  let req_raw = @fs.read_file_to_string(req_path) catch {
    _ => abort("cannot read frozen silverfire requirements.json at " + req_path)
  }
  let spec_raw = @fs.read_file_to_string(spec_path) catch {
    _ => abort("cannot read frozen sentence-layer/spec.md at " + spec_path)
  }
  let parsed = @json.parse(req_raw, reject_duplicate_keys=true) catch {
    err => abort("invalid frozen requirements.json: " + err.to_string())
  }
  let root = match parsed {
    Object(m) => m
    _ => abort("requirements.json root must be object")
  }
  let reqs = match root.get("requirements") {
    Some(Array(xs)) => xs
    _ => abort("requirements.json missing requirements array")
  }
  assert_true(reqs.length() >= 299)

  // Verify EVERY frozen Silverfire requirement uid (UUIDv4) and sha256-ears-utf8-v1 digest
  let q03_records : Array[@id.RequirementRecord] = []
  let parsed_spec_reqs = @id.parse_spec_markdown_requirements(spec_raw)
  let title_by_id : Map[String, String] = Map([])
  for pr in parsed_spec_reqs {
    title_by_id.set(pr.id, pr.title)
  }
  for item in reqs {
    let m = match item {
      Object(obj) => obj
      _ => abort("requirement entry must be object")
    }
    let rid = j_str(m, "id", "")
    let uid_s = j_str(m, "uid", "")
    let stmt = j_str(m, "statement", "")
    let dig_s = j_str(m, "statement_digest", "")
    let spec_ref = j_str(m, "specification", "")
    let uid = @id.RequirementUid::parse(uid_s)
    assert_true(uid is Some(_))
    let computed = @id.compute_ears_statement_digest(stmt)
    assert_eq(computed.to_string(), dig_s)
    if rid.has_prefix("Q03-") {
      let title = match title_by_id.get(rid) {
        Some(t) => t
        None => abort("missing heading in sentence-layer/spec.md for " + rid)
      }
      assert_eq(
        spec_ref,
        "specs/sentence-layer/spec.md#" + @id.compute_requirement_slug(rid, title),
      )
      q03_records.push({
        id: rid,
        title,
        uid: uid.unwrap(),
        statement: stmt,
        statement_digest: computed,
        specification: spec_ref,
        priority: Must,
        runner: { check: ["/bin/false", "NEEDS-RUN: " + rid], timeout: 30, evidence_ceiling: None },
      })
    }
  }
  assert_eq(q03_records.length(), 15)

  // Run full Q03 Spec Gate on REAL frozen Q03-01..Q03-15 + REAL frozen sentence-layer/spec.md
  let bin_bytes = Bytes::from_array([
    b'\x7f', b'E', b'L', b'F', b'\x02', b'\x01', b'\x01', b'\x00',
  ])
  let bin_sha = @id.sha256_bytes_hex(bin_bytes)
  let tree_sha = "e579913cd67beee756e9001ec0dac698e810d732"
  let rc_bytes = @id.encode_validator_receipt_bytes({
    schema: @id.VALIDATOR_RECEIPT_SCHEMA,
    validator_name: "dw",
    validator_binary_sha256: bin_sha,
    tree: tree_sha,
    vetted: true,
    result: "passed",
    fallback_python_requested: false,
  })
  let rc_sha = @id.compute_validator_receipt_sha256(rc_bytes)
  let verified_rc = @id.verify_validator_receipt_bytes(rc_bytes, rc_sha).unwrap()
  let md_files : Map[String, String] = Map([])
  md_files.set("specs/sentence-layer/spec.md", spec_raw)

  let ok_report = @id.evaluate_spec_gate({
    active_tree_sha: tree_sha,
    manifest_records: q03_records,
    markdown_files: md_files,
    openspec_strict: {
      exit_code: 0,
      defect_count: 0,
      checked_requirement_count: 15,
    },
    validator_receipt: Some(
      @id.ValidatorReceiptStatus::from_verified_receipt(verified_rc),
    ),
    validator_receipt_bytes: Some(rc_bytes),
    validator_receipt_sha256: Some(rc_sha),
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
  })
  assert_eq(ok_report.verdict, "passed")
  assert_true(ok_report.passed)
  assert_eq(ok_report.checked_requirements, 15)
  assert_eq(ok_report.findings.length(), 0)

  // With missing validator Receipt (honoring owner-open T-OWN-04), gate MUST fail closed
  let closed_report = @id.evaluate_spec_gate({
    active_tree_sha: tree_sha,
    manifest_records: q03_records,
    markdown_files: md_files,
    openspec_strict: {
      exit_code: 0,
      defect_count: 0,
      checked_requirement_count: 15,
    },
    validator_receipt: None,
    validator_receipt_bytes: None,
    validator_receipt_sha256: None,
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
  })
  assert_eq(closed_report.verdict, "failed")
  assert_false(closed_report.passed)
}
