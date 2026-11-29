///|
test "format_diagnostic_json escapes quotes, backslashes, newlines, and control chars cleanly" {
  let diag : @analyzer.Diagnostic = {
    rule_id: "E4188/\"async\"",
    severity: "error",
    message: "Expected \"Token\" at C:\\repo\\auth.mbt\nLine 2\tcol 4",
    file_path: "packages/\"auth\"/auth.mbt",
    line: 42U,
    column: 7U,
  }
  let raw = @analyzer.format_diagnostic_json(diag)
  let parsed = @json.parse(raw)
  match parsed {
    Object(map) => {
      assert_eq(map.get("ruleId"), Some(Json::string("E4188/\"async\"")))
      assert_eq(
        map.get("message"),
        Some(Json::string("Expected \"Token\" at C:\\repo\\auth.mbt\nLine 2\tcol 4")),
      )
      assert_eq(map.get("file"), Some(Json::string("packages/\"auth\"/auth.mbt")))
      assert_eq(map.get("line"), Some(Json::number(42.0)))
    }
    _ => fail("expected valid JSON object from format_diagnostic_json")
  }
}

///|
test "evidence acceptance and closure binding checks" {
  assert_true(@analyzer.is_evidence_acceptable(@analyzer.Proved))
  assert_true(@analyzer.is_evidence_acceptable(@analyzer.Passed))
  assert_false(@analyzer.is_evidence_acceptable(@analyzer.Timeout))
  assert_false(@analyzer.is_evidence_acceptable(@analyzer.Unknown))
  let ev : @analyzer.EvidenceSummary = {
    evidence_id: "ev:sha256:abc",
    closure_digest: "cl:sha256:123",
    status: @analyzer.Passed,
    obligation: "moon-test",
  }
  assert_true(@analyzer.verify_evidence_binding(ev, "cl:sha256:123"))
  assert_false(@analyzer.verify_evidence_binding(ev, "cl:sha256:other"))
}
