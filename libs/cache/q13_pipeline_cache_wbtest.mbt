///|
test "Q13-42 & Q13-25 cache invalidation on contract digest change and A/A config freshness" {
  let writers = TrustedWriterRegistry::new()
  let secret = @utf8.encode("0123456789abcdef0123456789abcdef")
  writers.register_checked("w1", secret).unwrap()
  let cache = EvidenceCache::new(writers~, sample_rate_bps=100, seed=42L).unwrap()
  let mapping : Map[String, Array[String]] = Map([
    ("C1", ["OBL-1", "OBL-2"]),
    ("C2", ["OBL-3"]),
  ])
  let sealed_d = [("C1", "sha256:aaa"), ("C2", "sha256:bbb")]
  // Positive control: unchanged digests keep cache unquarantined
  let rep_ok = invalidate_pipeline_cache_on_contract_digest_change(
    cache, sealed_d, sealed_d, mapping,
  )
  assert_false(rep_ok.digest_changed)
  assert_false(rep_ok.return_to_stage2)
  assert_false(cache.is_quarantined("OBL-1"))

  // Negative/trigger control: mutated C1 digest quarantines OBL-1 and OBL-2, leaves OBL-3 intact
  let mutated_d = [("C1", "sha256:zzz"), ("C2", "sha256:bbb")]
  let rep_bad = invalidate_pipeline_cache_on_contract_digest_change(
    cache, sealed_d, mutated_d, mapping,
  )
  assert_true(rep_bad.digest_changed)
  assert_true(rep_bad.return_to_stage2)
  assert_eq(rep_bad.changed_contracts, ["C1"])
  assert_true(cache.is_quarantined("OBL-1"))
  assert_true(cache.is_quarantined("OBL-2"))
  assert_false(cache.is_quarantined("OBL-3"))

  // Q13-25 A/A noise floor freshness binding
  let sb = StringBuilder()
  for _ in 0..<64 {
    sb.write_char('a')
  }
  let hex64 = sb.to_string()
  let cfg_dig = "sha256:" + hex64
  let aa_rcpt = @ev.ReceiptV2::create(
    kind=@ev.Evidence,
    result=@ev.Passed,
    evidence_level=@ev.L0,
    tree="1111111111111111111111111111111111111111",
    dirty_count=0,
    row="Q13-25",
    method_name="benchmark-aa-noise-floor",
    backend="abba-benchmark-runner",
    checker_digest="sha256:" + hex64,
    toolchain_digest="tc:sha256:" + hex64,
    limits={ timeout_s: 60, memory_mb: None, cpu_cores: None },
    reads=[],
    attachments=[],
    per_goal_axioms=[],
    named_assumptions=[],
    issuer={ id: "bench", role: @ev.BackendLane },
    provenance={
      started_at: "2026-12-19T13:00:00Z",
      finished_at: "2026-12-19T13:00:01Z",
      exit_code: 0,
      tool: "bench",
      command: ["bench"],
      host: "tyr",
    },
    extensions=[
      { key: "x-bench.run-kind", value: @ev.ExtString("aa-noise-floor") },
      { key: "x-bench.config-digest", value: @ev.ExtString(cfg_dig) },
      { key: "x-bench.nf-ppm", value: @ev.ExtInt(20000) },
    ],
  ).unwrap()
  assert_eq(
    validate_benchmark_aa_cache_freshness(aa_rcpt.to_canonical_bytes(), cfg_dig),
    Ok(20000),
  )
  // Stale config digest rejected
  assert_true(
    validate_benchmark_aa_cache_freshness(
      aa_rcpt.to_canonical_bytes(),
      "sha256:stale",
    )
    is Err(_),
  )
  // Empty bytes (hardcoded nf) rejected
  assert_true(
    validate_benchmark_aa_cache_freshness(Bytes::make(0, b'\x00'), cfg_dig)
    is Err(_),
  )
}
