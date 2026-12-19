///|
/// Unit tests for Q01-06 / Q01-10 closed EvidenceVerdict, ReceiptKind, and EvidenceLevel
/// synced in `hoskinson/agentic_protocol_vocab`.

///|
test "Q01-10 protocol_vocab: exact 10-word EvidenceVerdict roundtrip and non-passing partition" {
  let all = all_evidence_verdicts()
  assert_eq(all.length(), 10)
  let expected_words = [
    "proved", "passed", "failed", "disproved", "counterexample", "timeout", "unknown",
    "unsupported", "cancelled", "tool-error",
  ]
  for i = 0; i < 10; i = i + 1 {
    let v = all[i]
    assert_eq(v.code(), i)
    assert_eq(v.as_str(), expected_words[i])
    assert_eq(v.to_wire_string(), expected_words[i])
    assert_eq(EvidenceVerdict::parse(expected_words[i]), Ok(v))
    assert_eq(parse_evidence_verdict(expected_words[i]), Some(v))
  }
  // Passing vs non-passing partition
  assert_true(EvidenceVerdict::Proved.is_passing())
  assert_true(EvidenceVerdict::Passed.is_passing())
  let non_passing : Array[EvidenceVerdict] = [
    Failed,
    Disproved,
    Counterexample,
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
  for v in non_passing {
    assert_false(v.is_passing())
  }
  // Five inconclusive words are NEVER passing and NEVER cache-servable
  let inconclusive : Array[EvidenceVerdict] = [
    Timeout,
    Unknown,
    Unsupported,
    Cancelled,
    ToolError,
  ]
  for v in inconclusive {
    assert_true(v.is_inconclusive())
    assert_false(v.is_passing())
    assert_false(v.is_cache_servable())
  }
  // Reject non-evidence words including NEEDS-RUN, skipped, ok, uppercase
  let rejected = [
    "NEEDS-RUN", "needs-run", "skipped", "ok", "pass", "fail", "error", "PROVED",
    "tool_error", "",
  ]
  for bad in rejected {
    assert_true(EvidenceVerdict::parse(bad) is Err(_))
    assert_eq(parse_evidence_verdict(bad), None)
  }
}

///|
test "Q01-06 protocol_vocab: closed 3-word ReceiptKind and EvidenceLevel roundtrip" {
  let kinds = all_receipt_kinds()
  assert_eq(kinds.length(), 3)
  assert_eq(ReceiptKind::parse("evidence"), Ok(Evidence))
  assert_eq(ReceiptKind::parse("gate"), Ok(Gate))
  assert_eq(ReceiptKind::parse("run-open"), Ok(RunOpen))
  assert_eq(ReceiptKind::Evidence.code(), 0)
  assert_eq(ReceiptKind::Gate.code(), 1)
  assert_eq(ReceiptKind::RunOpen.code(), 2)
  for bad in ["summary", "waiver", "run_open", "GATE", ""] {
    assert_true(ReceiptKind::parse(bad) is Err(_))
  }
  assert_eq(EvidenceLevel::parse("L0"), Ok(L0))
  assert_eq(EvidenceLevel::parse("L1"), Ok(L1))
  assert_eq(EvidenceLevel::parse("L2"), Ok(L2))
  assert_eq(EvidenceLevel::parse("L3"), Ok(L3))
  assert_eq(EvidenceLevel::L3.to_rank(), 3)
  assert_true(EvidenceLevel::parse("L4") is Err(_))
  assert_eq(SILVERFIRE_EVIDENCE_SCHEMA_V2, "silverfire-evidence/2")
}
