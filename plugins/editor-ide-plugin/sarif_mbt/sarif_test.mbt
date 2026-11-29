///| Cross-target (native, wasm, js) tests for `hoskinson/agentic_sarif`.

///|
test "Sec 8 10-value status vocabulary maps strictly without upgrading non-pass" {
  assert_eq(@agentic_sarif.status_to_sarif_level("proved"), "note")
  assert_eq(@agentic_sarif.status_to_sarif_level("passed"), "note")
  assert_eq(@agentic_sarif.status_to_sarif_level("failed"), "error")
  assert_eq(@agentic_sarif.status_to_sarif_level("disproved"), "error")
  assert_eq(@agentic_sarif.status_to_sarif_level("counterexample"), "error")
  assert_eq(@agentic_sarif.status_to_sarif_level("tool-error"), "error")
  assert_eq(@agentic_sarif.status_to_sarif_level("timeout"), "warning")
  assert_eq(@agentic_sarif.status_to_sarif_level("unknown"), "warning")
  assert_eq(@agentic_sarif.status_to_sarif_level("unsupported"), "warning")
  assert_eq(@agentic_sarif.status_to_sarif_level("cancelled"), "warning")
  assert_eq(@agentic_sarif.status_to_sarif_level("unexpected"), "warning")
}

///|
test "empty input emits valid SARIF 2.1.0 skeleton" {
  let out = match @agentic_sarif.convert_evidence_text_to_sarif("") {
    Ok(s) => s
    Err(e) => abort(e)
  }
  let parsed = @json.parse(out)
  guard parsed is Object(root) else { abort("expected object") }
  assert_eq(root.get("version"), Some(Json::string("2.1.0")))
  assert_eq(
    root.get("$schema"),
    Some(Json::string(@agentic_sarif.SARIF_SCHEMA)),
  )
  guard root.get("runs") is Some(Array(runs)) else { abort("missing runs") }
  assert_eq(runs.length(), 1)
}

///|
test "evidence records and compiler diagnostics convert cleanly to SARIF 2.1.0" {
  let sample =
    #|{
    #|  "records": [
    #|    {
    #|      "evidence_id": "ev:1",
    #|      "result": "proved",
    #|      "method": "moon_prove",
    #|      "toolchain_digest": "tc:sha256:abc",
    #|      "claim": { "obligation": "auth.fresh" },
    #|      "subject": { "file": "packages/auth/auth.mbt", "closure_digest": "cl:123" },
    #|      "line": 12,
    #|      "column": 3
    #|    },
    #|    {
    #|      "evidence_id": "ev:2",
    #|      "result": "timeout",
    #|      "method": "smt",
    #|      "claim": { "obligation": "ledger.invariant" },
    #|      "subject": { "closure_digest": "cl:456" },
    #|      "line": 0,
    #|      "column": -5
    #|    },
    #|    {
    #|      "evidence_id": "ev:3",
    #|      "result": "failed",
    #|      "claim": { "obligation": "unit_tests" }
    #|    }
    #|  ],
    #|  "diagnostics": [
    #|    {
    #|      "code": "E4015",
    #|      "severity": "ERROR",
    #|      "file": "lib.mbt",
    #|      "line": 7,
    #|      "column": 2,
    #|      "message": "type mismatch"
    #|    }
    #|  ]
    #|}
  let rendered = match @agentic_sarif.convert_evidence_text_to_sarif(sample) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  let parsed = @json.parse(rendered)
  guard parsed is Object(root) else { abort("expected object") }
  guard root.get("runs") is Some(Array(runs)) && runs.length() == 1 else {
    abort("expected 1 run")
  }
  guard runs[0] is Object(run0) else { abort("expected run object") }
  guard run0.get("results") is Some(Array(results)) else {
    abort("missing results")
  }
  assert_eq(results.length(), 4)

  // Check proved -> note, timeout -> warning, failed -> error, diag -> error
  guard results[0] is Object(r0) else { abort("r0") }
  assert_eq(r0.get("level"), Some(Json::string("note")))
  assert_eq(r0.get("ruleId"), Some(Json::string("agentic/auth.fresh")))

  guard results[1] is Object(r1) else { abort("r1") }
  assert_eq(r1.get("level"), Some(Json::string("warning")))
  assert_eq(r1.get("ruleId"), Some(Json::string("agentic/ledger.invariant")))

  guard results[2] is Object(r2) else { abort("r2") }
  assert_eq(r2.get("level"), Some(Json::string("error")))
  assert_eq(r2.get("ruleId"), Some(Json::string("agentic/unit_tests")))

  guard results[3] is Object(r3) else { abort("r3") }
  assert_eq(r3.get("level"), Some(Json::string("error")))
  assert_eq(r3.get("ruleId"), Some(Json::string("E4015")))

  // Verify rules are sorted alphabetically
  guard run0.get("tool") is Some(Object(tool)) &&
    tool.get("driver") is Some(Object(driver)) &&
    driver.get("rules") is Some(Array(rules)) else {
    abort("missing driver.rules")
  }
  assert_eq(rules.length(), 4)
  guard rules[0] is Object(rule0) else { abort("rule0") }
  assert_eq(rule0.get("id"), Some(Json::string("E4015")))
}

///|
test "array-form evidence payload is accepted directly" {
  let payload = "[{\"result\":\"counterexample\",\"claim\":{\"obligation\":\"c1\"},\"evidence_id\":\"e1\"}]"
  let rendered = match @agentic_sarif.convert_evidence_text_to_sarif(payload) {
    Ok(s) => s
    Err(e) => abort(e)
  }
  assert_true(rendered.contains("\"level\": \"error\""))
  assert_true(rendered.contains("\"ruleId\": \"agentic/c1\""))
  assert_true(rendered.contains("[counterexample] obligation=c1 evidence=e1"))
}
