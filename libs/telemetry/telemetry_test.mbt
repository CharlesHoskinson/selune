///|
test "W3C traceparent parse, reject invalid, and propagate child spans" {
  let valid = "00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01"
  let parsed = @agentic_telemetry.parse_traceparent(valid)
  match parsed {
    Some(ctx) => {
      assert_eq(ctx.version, "00")
      assert_eq(ctx.trace_id, "4bf92f3577b34da6a3ce929d0e0e4736")
      assert_eq(ctx.span_id, "00f067aa0ba902b7")
      assert_eq(ctx.trace_flags, "01")
      assert_eq(ctx.to_header(), valid)
      let child = ctx.child("validate:cand-1")
      assert_eq(child.trace_id, ctx.trace_id)
      assert_true(child.span_id != ctx.span_id)
      assert_eq(child.span_id.length(), 16)
    }
    None => fail("expected valid traceparent")
  }
  // All-zero trace_id and span_id MUST be rejected per W3C Trace Context spec
  assert_true(
    @agentic_telemetry.parse_traceparent(
      "00-00000000000000000000000000000000-00f067aa0ba902b7-01",
    )
    is None,
  )
  assert_true(
    @agentic_telemetry.parse_traceparent(
      "00-4bf92f3577b34da6a3ce929d0e0e4736-0000000000000000-01",
    )
    is None,
  )
  assert_true(@agentic_telemetry.parse_traceparent("01-abcd-1234-01") is None)
  assert_true(@agentic_telemetry.parse_traceparent("not-a-header") is None)
}

///|
test "OpenTelemetry JSONL trace propagation agent -> tool -> validation -> commit" {
  let root = @agentic_telemetry.root_context("session:worked-example-a")
  let tool_ctx = root.child("agentic.propose")
  let val_ctx = tool_ctx.child("agentic.validate")
  let commit_ctx = val_ctx.child("agentic.commit")

  let rec = @agentic_telemetry.TraceRecorder::new()
  rec.record(
    @agentic_telemetry.make_span(
      tool_ctx,
      Some(root.span_id),
      "agentic.propose",
      "server",
      1000L,
      1045L,
      @agentic_telemetry.Ok,
      [("agent.candidate", "cand:001"), ("agent.command", "propose")],
    ),
  )
  rec.record(
    @agentic_telemetry.make_span(
      val_ctx,
      Some(tool_ctx.span_id),
      "agentic.validate",
      "internal",
      1045L,
      1545L,
      @agentic_telemetry.Ok,
      [("agent.closure_digest", "cl:sha256:abc"), ("cache.hit", "false")],
    ),
  )
  rec.record(
    @agentic_telemetry.make_span(
      commit_ctx,
      Some(val_ctx.span_id),
      "agentic.commit",
      "internal",
      1545L,
      1610L,
      @agentic_telemetry.Ok,
      [("agent.revision", "rev:deadbeef")],
    ),
  )

  let jsonl = rec.export_jsonl()
  assert_true(jsonl.contains("\"schema\":\"moonbit-otel-span/1\""))
  assert_true(jsonl.contains("\"trace_id\":\"\{root.trace_id}\""))
  assert_true(jsonl.contains("\"parent_span_id\":\"\{tool_ctx.span_id}\""))
  assert_true(jsonl.contains("\"duration_ms\":500"))
  assert_true(jsonl.contains("\"agent.revision\":\"rev:deadbeef\""))
}

///|
test "FleetMetricsCollector computes all Sec 18 metrics accurately" {
  // 1800s = 0.5 hours
  let col = @agentic_telemetry.FleetMetricsCollector::new(1800.0)
  // 4 landed, 1 aborted, 1 retried -> 6 submissions total
  col.record_candidate(@agentic_telemetry.Landed, 100L, 10L, 2.0)
  col.record_candidate(@agentic_telemetry.Landed, 200L, 20L, 4.0)
  col.record_candidate(@agentic_telemetry.Landed, 300L, 30L, 3.0)
  col.record_candidate(@agentic_telemetry.Landed, 400L, 40L, 3.0)
  col.record_candidate(@agentic_telemetry.Aborted, 500L, 100L, 0.0)
  col.record_candidate(@agentic_telemetry.Retried, 500L, 200L, 0.0)

  // 8 cache hits, 2 misses -> 0.8 hit rate
  for i = 0; i < 8; i = i + 1 {
    col.record_cache_lookup(true)
  }
  col.record_cache_lookup(false)
  col.record_cache_lookup(false)

  let snap = col.snapshot()
  assert_eq(snap.total_submissions, 6)
  assert_eq(snap.accepted_commits, 4)
  assert_eq(snap.commits_per_hour, 8.0) // 4 commits in 0.5 hr = 8/hr
  assert_eq(snap.total_validation_compute_ms, 2000L)
  assert_eq(snap.wasted_validation_compute_ms, 1000L)
  assert_eq(snap.wasted_compute_ratio, 0.5)
  assert_eq(snap.queue_latency_p50_ms, 30L)
  assert_eq(snap.queue_latency_p95_ms, 200L)
  assert_eq(snap.evidence_cache_hit_rate, 0.8)
  assert_eq(snap.human_review_minutes_per_accepted, 3.0)

  let rendered = snap.to_json()
  assert_true(rendered.contains("\"schema\":\"moonbit-fleet-metrics/1\""))
  assert_true(rendered.contains("\"commits_per_hour\":8"))
  assert_true(rendered.contains("\"queue_latency_p95_ms\":200"))
  assert_true(rendered.contains("\"evidence_cache_hit_rate\":0.8"))
}

///|
test "FleetMetricsCollector handles empty window without division by zero" {
  let empty = @agentic_telemetry.FleetMetricsCollector::new(0.0).snapshot()
  assert_eq(empty.commits_per_hour, 0.0)
  assert_eq(empty.abort_rate, 0.0)
  assert_eq(empty.evidence_cache_hit_rate, 0.0)
  assert_eq(empty.queue_latency_p50_ms, 0L)
  assert_eq(empty.queue_latency_p95_ms, 0L)
}
