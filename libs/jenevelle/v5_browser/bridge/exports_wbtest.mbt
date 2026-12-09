///|
fn repeat_hex_64(ch : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < 64; i = i + 1 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
test "V5-R1-H02 / V5-R1-H05 / V5-R2-C01 bridge exports enforce honest observation, requirement-level byte binding, and ledger completeness" {
  let tree = "8bda7b48474d1308ce8537cbcf314fa6b670d291"
  let sha_a = repeat_hex_64("a")
  let sha_b = repeat_hex_64("b")
  let sha_c = repeat_hex_64("c")

  // Pure planning MUST report unobserved hardware_evidence_class = "unknown"
  let pure_webgl2 = v5_assemble_candidate_json(
    "webgl2",
    tree,
    sha_c,
    sha_a,
    sha_b,
    1,
  )
  assert_true(pure_webgl2.contains("\"ok\":true"))
  assert_true(pure_webgl2.contains("\"hardware_evidence_class\":\"unknown\""))

  // Explicit observed WebGL2 context + verified live pixels classifies as webgl2_fallback
  let obs_webgl2 = v5_classify_runtime_observation_json(
    "webgl2",
    tree,
    sha_c,
    sha_a,
    sha_b,
    1,
    "exec-1",
    true,
    true,
    "ANGLE (SwiftShader)",
    false,
    -1,
    "",
    "",
    false,
    false,
  )
  assert_true(obs_webgl2.contains("\"ok\":true"))
  assert_true(
    obs_webgl2.contains("\"hardware_evidence_class\":\"webgl2_fallback\""),
  )

  // Unverified live pixels MUST remain "unknown"
  let unverified_webgl2 = v5_classify_runtime_observation_json(
    "webgl2",
    tree,
    sha_c,
    sha_a,
    sha_b,
    1,
    "exec-2",
    true,
    false,
    "ANGLE (SwiftShader)",
    false,
    -1,
    "",
    "",
    false,
    false,
  )
  assert_true(
    unverified_webgl2.contains("\"hardware_evidence_class\":\"unknown\""),
  )

  // Byte-verified single receipt admission: positive control
  let ok_admit = v5_admit_evidence_json(
    "SWB5-127",
    "SWB5-127",
    tree,
    tree,
    "implementation",
    "implementation",
    "passed",
    "passed",
    "L0",
    "L0",
    "pre-cut-bughunt-probes.json",
    "pre-cut-bughunt-probes.json",
    sha_a,
    sha_a,
  )
  assert_true(ok_admit.contains("\"ok\":true"))

  // Negative controls: substituted requirement row, separate scopes, path mismatch, digest mismatch
  let bad_req_sub = v5_admit_evidence_json(
    "SWB5-127",
    "SWB5-001",
    tree,
    tree,
    "implementation",
    "implementation",
    "passed",
    "passed",
    "L0",
    "L0",
    "pre-cut-bughunt-probes.json",
    "pre-cut-bughunt-probes.json",
    sha_a,
    sha_a,
  )
  assert_true(bad_req_sub.contains("\"reason\":\"requirement_id_mismatch\""))

  let bad_scope = v5_admit_evidence_json(
    "SWB5-127",
    "SWB5-127",
    tree,
    tree,
    "implementation",
    "model",
    "passed",
    "passed",
    "L0",
    "L0",
    "pre-cut-bughunt-probes.json",
    "pre-cut-bughunt-probes.json",
    sha_a,
    sha_a,
  )
  assert_true(bad_scope.contains("\"reason\":\"scope_mismatch\""))

  let bad_path = v5_admit_evidence_json(
    "SWB5-127",
    "SWB5-127",
    tree,
    tree,
    "implementation",
    "implementation",
    "passed",
    "passed",
    "L0",
    "L0",
    "pre-cut-bughunt-probes.json",
    "other.json",
    sha_a,
    sha_a,
  )
  assert_true(bad_path.contains("\"reason\":\"receipt_path_mismatch\""))

  let bad_digest = v5_admit_evidence_json(
    "SWB5-127",
    "SWB5-127",
    tree,
    tree,
    "implementation",
    "implementation",
    "passed",
    "passed",
    "L0",
    "L0",
    "pre-cut-bughunt-probes.json",
    "pre-cut-bughunt-probes.json",
    sha_a,
    sha_c,
  )
  assert_true(bad_digest.contains("\"reason\":\"receipt_digest_mismatch\""))

  // Batch assembler positive + completeness / uniqueness / unexpected negative controls
  let item_127 = "{\"requirement_id\":\"SWB5-127\",\"observed_requirement_id\":\"SWB5-127\",\"receipt_tree\":\"" +
    tree +
    "\",\"expected_scope\":\"implementation\",\"observed_scope\":\"implementation\",\"observed_verdict\":\"passed\",\"claimed_verdict\":\"passed\",\"observed_tier\":\"L0\",\"claimed_tier\":\"L0\",\"expected_receipt_path\":\"pre-cut-bughunt-probes.json\",\"receipt_path\":\"pre-cut-bughunt-probes.json\",\"declared_receipt_sha256\":\"" +
    sha_a +
    "\",\"rehashed_receipt_sha256\":\"" +
    sha_a +
    "\"}"
  let assembled_ok = v5_assemble_release_evidence_json(
    tree,
    "[\"SWB5-127\"]",
    "[" + item_127 + "]",
  )
  assert_true(assembled_ok.contains("\"ok\":true"))
  assert_true(assembled_ok.contains("\"admitted_count\":1"))

  let assembled_dup = v5_assemble_release_evidence_json(
    tree,
    "[\"SWB5-127\"]",
    "[" + item_127 + "," + item_127 + "]",
  )
  assert_true(assembled_dup.contains("\"reason\":\"duplicate_requirement_id\""))

  let assembled_missing = v5_assemble_release_evidence_json(
    tree,
    "[\"SWB5-126\",\"SWB5-127\"]",
    "[" + item_127 + "]",
  )
  assert_true(
    assembled_missing.contains("\"reason\":\"missing_ledger_requirement\""),
  )

  let assembled_unexpected = v5_assemble_release_evidence_json(
    tree,
    "[\"SWB5-126\"]",
    "[" + item_127 + "]",
  )
  assert_true(
    assembled_unexpected.contains("\"reason\":\"unexpected_requirement_id\""),
  )
}
