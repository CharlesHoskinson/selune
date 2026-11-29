///|
fn make_test_services(
  init_digests : Map[String, String],
) -> @rt.ValidationServices {
  @rt.ValidationServices::deterministic_mock(
    "rev:0", init_digests, "tc:sha256:test-tc",
  )
}

///|
test "read-set commit check passes on unrelated body change and triggers replay on stale def" {
  let init : Map[String, String] = Map([])
  init["def:auth/fn/verify"] = "if:sha256:v1"
  init["def:ledger/fn/post"] = "if:sha256:p1"
  let svcs = make_test_services(init)
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    svcs,
  )

  // Candidate A edits ledger/post (disjoint from auth/verify)
  let w_a : Map[String, String] = Map([])
  w_a["def:ledger/fn/post"] = "if:sha256:p2"
  assert_true(
    q.propose({
      id: "cand-A",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [
        {
          logical_id: "def:ledger/fn/post",
          seen_digest: "if:sha256:p1",
          seen_version: 0,
        },
      ],
      write_defs: ["def:ledger/fn/post"],
      write_def_ids: [],
      write_digests: w_a,
      touched_seams: ["pkg:ledger"],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:cand-A:v1",
    })
    is Ok(_),
  )

  // Candidate B reads auth/verify (unaffected by A!) and Candidate C reads ledger/post (affected by A!)
  let w_b : Map[String, String] = Map([])
  w_b["def:auth/fn/verify"] = "if:sha256:v2"
  assert_true(
    q.propose({
      id: "cand-B",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [
        {
          logical_id: "def:auth/fn/verify",
          seen_digest: "if:sha256:v1",
          seen_version: 0,
        },
      ],
      write_defs: ["def:auth/fn/verify"],
      write_def_ids: [],
      write_digests: w_b,
      touched_seams: ["pkg:auth"],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:cand-B:v1",
    })
    is Ok(_),
  )

  let w_c : Map[String, String] = Map([])
  w_c["def:ledger/fn/post"] = "if:sha256:p3"
  assert_true(
    q.propose({
      id: "cand-C",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [
        {
          logical_id: "def:ledger/fn/post",
          seen_digest: "if:sha256:p1",
          seen_version: 0,
        },
      ],
      write_defs: ["def:ledger/fn/post"],
      write_def_ids: [],
      write_digests: w_c,
      touched_seams: ["pkg:ledger"],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:cand-C:v1",
    })
    is Ok(_),
  )

  // Land A first
  assert_true(q.validate_candidate("cand-A") is Ok(_))
  assert_true(q.enqueue_candidate("cand-A") is Ok(_))
  assert_eq(q.process_speculative_wave().length(), 1)

  // B is UNAFFECTED by A -> validates and lands without replay!
  assert_true(q.validate_candidate("cand-B") is Ok(_))
  assert_true(q.enqueue_candidate("cand-B") is Ok(_))
  assert_eq(q.process_speculative_wave().length(), 1)

  // C's read set is STALE -> enqueue rejects with ReadSetStale(["def:ledger/fn/post"])!
  assert_true(q.validate_candidate("cand-C") is Ok(_))
  match q.enqueue_candidate("cand-C") {
    Err(ReadSetStale(_, moved)) => assert_eq(moved, ["def:ledger/fn/post"])
    _ => fail("expected ReadSetStale for cand-C")
  }

  // Semantic replay updates C's read set, changes closure, INVALIDATES old evidence -> must revalidate!
  match q.replay_candidate("cand-C") {
    Ok(replayed) => {
      assert_eq(replayed.status, Proposed)
      assert_false(replayed.evidence_valid)
      assert_eq(replayed.generation, 2)
    }
    Err(_) => fail("expected replay of cand-C to succeed")
  }
  assert_true(q.enqueue_candidate("cand-C") is Err(_)) // cannot enqueue before revalidating!
  assert_true(q.validate_candidate("cand-C") is Ok(_))
  assert_true(q.enqueue_candidate("cand-C") is Ok(_))
  assert_eq(q.process_speculative_wave().length(), 1)
  assert_eq(q.accepted_commits.length(), 3)
  assert_eq(q.check_invariants(), [])
}

///|
test "speculative batching A, A+B, A+B+C and automatic bisection on Passes Alone Fails Together" {
  let init : Map[String, String] = Map([])
  init["def:1"] = "if:sha256:def1:v1"
  init["def:2"] = "if:sha256:def2:v1"
  let base_svcs = make_test_services(init)
  // Inject "Passes Alone, Fails Together": A alone passes, B alone passes,
  // C alone passes, but batch A+B (and A+B+C) FAILS whole-program check!
  let wp_compiler : @rt.CompilerService = {
    check_package: base_svcs.compiler.check_package,
    check_whole_program: (_wt, cand_ids, batch_closure) => {
      let has_a = cand_ids.contains("cand:1")
      let has_b = cand_ids.contains("cand:2")
      let status : @rt.EvidenceStatus = if has_a && has_b {
        Failed
      } else {
        Passed
      }
      {
        status,
        subject_candidate: "batch",
        closure_digest: batch_closure,
        toolchain_digest: "tc:sha256:test-tc",
        receipt_digest: "rcpt:wp",
        diagnostics: if status == Failed {
          ["A and B incompatible together"]
        } else {
          []
        },
        duration_ms: 10L,
      }
    },
  }
  let svcs : @rt.ValidationServices = { ..base_svcs, compiler: wp_compiler }
  let q = @agentic_queue.CommitQueue::new_quint_domain(
    svcs,
    toolchain_digest="tc:sha256:test-tc",
  )

  // Propose, validate, enqueue 3 candidates: A=cand:1 (shape 1), B=cand:2 (shape 2), C=cand:3 (shape 2)
  assert_true(q.step_quint(StepPropose(1, 1, false, true)) is Ok(_))
  assert_true(q.step_quint(StepPropose(2, 2, false, true)) is Ok(_))
  assert_true(q.step_quint(StepPropose(3, 2, false, true)) is Ok(_))
  assert_true(q.step_quint(StepValidate(1)) is Ok(_))
  assert_true(q.step_quint(StepValidate(2)) is Ok(_))
  assert_true(q.step_quint(StepValidate(3)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(1)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(2)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(3)) is Ok(_))

  // Evaluate speculative batches A (pass), A+B (fail!), A+B+C (fail!)
  assert_eq(q.eval_spec_batch(1), Ok(SpecPass))
  assert_eq(q.eval_spec_batch(2), Ok(SpecFail))
  assert_eq(q.eval_spec_batch(3), Ok(SpecFail))

  // Bisect failing batch A+B (prefixLen=2): mid=1 -> ejects B to Proposed, keeps A with SpecPass!
  match q.bisect_batch(2) {
    Ok(ejected) => assert_eq(ejected, ["cand:2"])
    Err(_) => fail("expected bisect_batch(2) to succeed")
  }
  assert_eq(q.spec_results.get(1), Some(SpecPass))
  assert_eq(q.queue, ["cand:1", "cand:3"])
  assert_eq(q.candidates["cand:2"].status, Proposed)
  assert_false(q.candidates["cand:2"].evidence_valid)

  // Now A+C passes whole-program check and lands BOTH A and C atomically!
  assert_eq(q.eval_spec_batch(2), Ok(SpecPass))
  match q.publish_batch(2) {
    Ok(recs) => assert_eq(recs.length(), 2)
    Err(_) => fail("expected A+C batch to publish cleanly")
  }
  assert_eq(q.committed_cand_ids, ["cand:1", "cand:3"])
  assert_eq(q.check_invariants(), [])
}

///|
test "evidence strict binding rejects wrong-candidate, timeout, and degrades gracefully when cache unavailable" {
  let init : Map[String, String] = Map([])
  init["def:a"] = "if:sha256:a1"
  let base_svcs = make_test_services(init)
  let cache = @agentic_queue.InMemoryEvidenceCache::new()
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    base_svcs,
    cache=cache.as_adapter(),
  )

  let ob : @rt.ObligationSpec = {
    id: "ob:unit-1",
    kind: UnitTest,
    subject_candidate: "c-wrong",
    closure_digest: "cl:sha256:c1",
    target_pkg: "auth",
  }
  assert_true(
    q.propose({
      id: "c-wrong",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: ["def:a"],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: ["auth"],
      needs_leases: [],
      obligations: [ob],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:c1",
    })
    is Ok(_),
  )

  // Fault 4 (Sec 19A): wrong-candidate evidence MUST be rejected!
  let bad_ev : @rt.EvidenceVerdict = {
    evidence_id: "ev:forged",
    subject_candidate: "other-candidate",
    closure_digest: "cl:sha256:c1",
    obligation_id: "ob:unit-1",
    status: Passed,
    verification_method: "moon-test",
    toolchain_digest: "tc:sha256:test-tc",
    receipt_digest: "rcpt:forged",
    duration_ms: 1L,
    superseded: false,
  }
  match q.validate_candidate("c-wrong", external_verdicts=[bad_ev]) {
    Err(WrongCandidateEvidence("c-wrong", "other-candidate")) => ()
    _ => fail("expected WrongCandidateEvidence rejection")
  }

  // Fault 5 (Sec 19A): test timeout recorded as Timeout, NEVER upgraded to Passed!
  let timeout_tests : @rt.TestService = {
    run_obligation: (_wt, spec) => {
      {
        evidence_id: "ev:timeout:\{spec.subject_candidate}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Timeout,
        verification_method: "moon-test",
        toolchain_digest: "tc:sha256:test-tc",
        receipt_digest: "rcpt:timeout",
        duration_ms: 5000L,
        superseded: false,
      }
    },
  }
  let q_to = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    { ..base_svcs, tests: timeout_tests },
  )
  assert_true(
    q_to.propose({
      id: "c-timeout",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: ["auth"],
      needs_leases: [],
      obligations: [{ ..ob, subject_candidate: "c-timeout" }],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:c-to",
    })
    is Ok(_),
  )
  match q_to.validate_candidate("c-timeout") {
    Err(EvidenceNotAcceptable("ob:unit-1", Timeout)) => ()
    _ => fail("expected Timeout evidence to be rejected")
  }
  // Recorded honestly as Timeout in evidence_ledger!
  assert_eq(
    q_to.evidence_ledger["ev:timeout:c-timeout"].verdict.status,
    Timeout,
  )

  // Sec 22: evidence cache unavailable -> gracefully falls back to fresh sandbox validation!
  cache.set_unavailable(true)
  assert_true(
    q.propose({
      id: "c-fresh",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: ["auth"],
      needs_leases: [],
      obligations: [{ ..ob, subject_candidate: "c-fresh" }],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:c-fresh",
    })
    is Ok(_),
  )
  assert_true(q.validate_candidate("c-fresh") is Ok(_))
  assert_eq(q.metrics.fresh_fallbacks, 1)
  assert_eq(q.check_invariants(), [])
}

///|
test "hotspot leases, expiration, seam-aware scheduler, and cancellation never publishes" {
  let init : Map[String, String] = Map([])
  init["def:1"] = "if:sha256:def1:v1"
  init["def:2"] = "if:sha256:def2:v1"
  let svcs = make_test_services(init)
  let q = @agentic_queue.CommitQueue::new_quint_domain(
    svcs,
    toolchain_digest="tc:sha256:test-tc",
  )

  // Two candidates require hotspot:1
  assert_true(q.step_quint(StepPropose(1, 1, true, true)) is Ok(_))
  assert_true(q.step_quint(StepPropose(2, 2, true, true)) is Ok(_))
  assert_true(q.acquire_lease("cand:1", "hotspot:1", ttl_ms=100L) is Ok(_))
  // cand:2 blocked while lease active!
  assert_true(
    q.acquire_lease("cand:2", "hotspot:1", ttl_ms=100L)
    is Err(LeaseConflict("hotspot:1", "cand:1")),
  )
  // Advance fake clock past lease TTL -> cand:2 can reclaim cleanly!
  (svcs.clock.advance_ms)(150L)
  assert_true(q.acquire_lease("cand:2", "hotspot:1", ttl_ms=100L) is Ok(_))

  // Validate and queue cand:2, pass spec batch, then CANCEL right before publish -> MUST NOT publish!
  assert_true(q.step_quint(StepValidate(2)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(2)) is Ok(_))
  assert_true(q.step_quint(StepEvalSpecBatch(1, true)) is Ok(_))
  assert_true(q.step_quint(StepCancel(2)) is Ok(_))
  assert_true(q.step_quint(StepPublishBatch(1)) is Err(_))
  assert_eq(q.committed_cand_ids, [])
  assert_eq(q.cancelled_cand_ids, ["cand:2"])
  assert_eq(q.check_invariants(), [])

  // Seam-aware scheduler picks disjoint small seams first and isolates large changes!
  let wave = @agentic_queue.select_disjoint_seam_wave(
    [
      {
        task_id: "t-large",
        candidate_id: "c-large",
        dependency_closure: ["auth", "api", "ledger"],
        estimated_build_ms: 50L,
        is_large_change: true,
        hotspots: [],
      },
      {
        task_id: "t-auth",
        candidate_id: "c-auth",
        dependency_closure: ["auth"],
        estimated_build_ms: 20L,
        is_large_change: false,
        hotspots: [],
      },
      {
        task_id: "t-auth-2",
        candidate_id: "c-auth-2",
        dependency_closure: ["auth", "ratelimit"],
        estimated_build_ms: 30L,
        is_large_change: false,
        hotspots: [],
      },
      {
        task_id: "t-ledger",
        candidate_id: "c-ledger",
        dependency_closure: ["ledger"],
        estimated_build_ms: 10L,
        is_large_change: false,
        hotspots: [],
      },
    ],
    4,
  )
  assert_eq(wave.length(), 2)
  assert_eq(wave[0].task_id, "t-ledger") // shortest build time first!
  assert_eq(wave[1].task_id, "t-auth") // disjoint from ledger, overlaps t-auth-2!
}

///|
test "revert as ordinary queued candidate supersedes evidence without deletion and retention GC preserves accepted history" {
  let init : Map[String, String] = Map([])
  init["def:auth/fn/verify"] = "if:sha256:v1"
  let svcs = make_test_services(init)
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    svcs,
  )

  // Land rev:1 changing auth/verify from v1 -> v2
  let w1 : Map[String, String] = Map([])
  w1["def:auth/fn/verify"] = "if:sha256:v2"
  assert_true(
    q.propose({
      id: "cand-1",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [
        {
          logical_id: "def:auth/fn/verify",
          seen_digest: "if:sha256:v1",
          seen_version: 0,
        },
      ],
      write_defs: ["def:auth/fn/verify"],
      write_def_ids: [],
      write_digests: w1,
      touched_seams: ["auth"],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:cand-1",
    })
    is Ok(_),
  )
  assert_true(q.validate_candidate("cand-1") is Ok(_))
  assert_true(q.enqueue_candidate("cand-1") is Ok(_))
  let landed1 = q.process_speculative_wave()
  assert_eq(landed1.length(), 1)
  let rev1 = landed1[0].rev
  assert_eq(q.head_digests.get("def:auth/fn/verify"), Some("if:sha256:v2"))

  // Also create an abandoned candidate that gets cancelled
  assert_true(
    q.propose({
      id: "cand-abandoned",
      quint_id: None,
      base_rev: rev1,
      base_seq: 1,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:abandoned",
    })
    is Ok(_),
  )
  assert_true(q.validate_candidate("cand-abandoned") is Ok(_))
  assert_true(
    q.cancel_candidate("cand-abandoned", UserRequested("abandoned")) is Ok(_),
  )

  // Queue revert of rev:1 as an ORDINARY queued candidate!
  assert_true(q.enqueue_revert("cand-revert-1", rev1) is Ok(_))
  assert_true(q.validate_candidate("cand-revert-1") is Ok(_))
  assert_true(q.enqueue_candidate("cand-revert-1") is Ok(_))
  let landed_rev = q.process_speculative_wave()
  assert_eq(landed_rev.length(), 1)
  // Head restored to v1, monotonic history preserved [0, 1, 2], rev1 evidence marked superseded (NOT deleted!)
  assert_eq(q.head_digests.get("def:auth/fn/verify"), Some("if:sha256:v1"))
  assert_eq(q.history_seqs, [0, 1, 2])
  assert_true(q.accepted_commits[0].superseded)
  assert_eq(q.superseded_rev_seqs, [1])
  assert_eq(q.metrics.reverts_landed, 1)

  // Advance clock past TTL and run Retention GC!
  (svcs.clock.advance_ms)(60000L)
  let gc = q.run_retention_gc({
    abandoned_ttl_ms: 30000L,
    unreferenced_evidence_ttl_ms: 30000L,
  })
  assert_eq(gc.expired_candidates, ["cand-abandoned"])
  assert_eq(q.candidates["cand-abandoned"].status, Expired)
  // Unreferenced abandoned evidence expired, while BOTH accepted rev1 (superseded) & rev2 evidence are preserved!
  assert_true(gc.expired_evidence.length() >= 1)
  assert_eq(gc.preserved_accepted_evidence, 2)
  assert_eq(gc.preserved_superseded_evidence, 1)
  assert_eq(q.check_invariants(), [])
}

///|
test "QueueStateProjection matches spec/commit_queue.qnt 1:1 across all 11 actions" {
  let init : Map[String, String] = Map([])
  init["def:1"] = "if:sha256:def1:v1"
  init["def:2"] = "if:sha256:def2:v1"
  let svcs = make_test_services(init)
  let q = @agentic_queue.CommitQueue::new_quint_domain(
    svcs,
    toolchain_digest="tc:sha256:test-tc",
  )

  let p0 = q.project_state()
  assert_eq(p0.head_rev, 0)
  assert_eq(p0.history, [0])
  assert_eq(p0.prev_history_len, 1)
  assert_eq(p0.head_versions.get(1), Some(1))
  assert_eq(p0.head_versions.get(2), Some(1))
  assert_eq(p0.leases.get(1), Some(0))
  assert_eq(p0.candidates[1].status, Idle)

  // Propose cand 1 (shape 1, hotspot), acquire lease, validate, enqueue, evalSpec, publish!
  assert_true(q.step_quint(StepPropose(1, 1, true, true)) is Ok(_))
  assert_true(q.step_quint(StepAcquireLease(1, 1)) is Ok(_))
  assert_true(q.step_quint(StepValidate(1)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(1)) is Ok(_))
  assert_true(q.step_quint(StepEvalSpecBatch(1, true)) is Ok(_))
  assert_true(q.step_quint(StepPublishBatch(1)) is Ok(_))

  let p1 = q.project_state()
  assert_eq(p1.head_rev, 1)
  assert_eq(p1.history, [0, 1])
  assert_eq(p1.prev_history_len, 1)
  assert_eq(p1.head_versions.get(1), Some(2))
  assert_eq(p1.leases.get(1), Some(0)) // lease released on publish!
  assert_eq(p1.committed_set, [0, 1])
  assert_eq(p1.committed_cand_ids, [1])
  assert_eq(p1.accepted_commits.length(), 1)
  assert_eq(p1.accepted_commits[0].closure_digest, 1001102)

  // Propose revert of rev 1 as cand 2 -> validate -> enqueue -> evalSpec -> publish!
  assert_true(q.step_quint(StepProposeRevert(2, 1, 1)) is Ok(_))
  assert_true(q.step_quint(StepValidate(2)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(2)) is Ok(_))
  assert_true(q.step_quint(StepEvalSpecBatch(1, true)) is Ok(_))
  assert_true(q.step_quint(StepPublishBatch(1)) is Ok(_))

  let p2 = q.project_state()
  assert_eq(p2.head_rev, 2)
  assert_eq(p2.history, [0, 1, 2])
  assert_eq(p2.superseded_revs, [1])
  assert_eq(p2.committed_cand_ids, [1, 2])
  assert_eq(q.check_invariants(), [])
}

///|
test "P0-11 (F01) regression: failed prefix A + passing A+B lands ONE tip rev with honest per-member provenance" {
  let init : Map[String, String] = Map([])
  init["def:1"] = "if:sha256:def1:v1"
  init["def:2"] = "if:sha256:def2:v1"
  let svcs = make_test_services(init)
  let q = @agentic_queue.CommitQueue::new_quint_domain(
    svcs,
    toolchain_digest="tc:sha256:test-tc",
  )

  // Exact F01 repro: propose & enqueue A (shape 1) and B (shape 2)
  assert_true(q.step_quint(StepPropose(1, 1, false, true)) is Ok(_))
  assert_true(q.step_quint(StepPropose(2, 2, false, true)) is Ok(_))
  assert_true(q.step_quint(StepValidate(1)) is Ok(_))
  assert_true(q.step_quint(StepValidate(2)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(1)) is Ok(_))
  assert_true(q.step_quint(StepEnqueue(2)) is Ok(_))

  // Prefix [A] explicitly FAILS whole-program check, while batch [A, B] PASSES!
  assert_true(q.step_quint(StepEvalSpecBatch(1, false)) is Ok(_))
  assert_true(q.step_quint(StepEvalSpecBatch(2, true)) is Ok(_))
  assert_true(q.step_quint(StepPublishBatch(2)) is Ok(_))

  let proj = q.project_state()
  // ONE accepted batch-tip revision (rev 1) — NO synthetic intermediate revision!
  assert_eq(proj.head_rev, 1)
  assert_eq(proj.history, [0, 1])
  assert_eq(proj.committed_set, [0, 1])
  assert_eq(proj.accepted_commits.length(), 2)

  // Member A MUST NOT get a false passing claim!
  assert_eq(proj.accepted_commits[0].cand_id, 1)
  assert_eq(proj.accepted_commits[0].rev, 1)
  assert_eq(proj.accepted_commits[0].prefix_spec_outcome, SpecFail)
  assert_false(proj.accepted_commits[0].whole_program_passed)
  assert_true(proj.accepted_commits[0].batch_tip_passed)

  // Member B (the batch tip) genuinely passed!
  assert_eq(proj.accepted_commits[1].cand_id, 2)
  assert_eq(proj.accepted_commits[1].rev, 1)
  assert_eq(proj.accepted_commits[1].prefix_spec_outcome, SpecPass)
  assert_true(proj.accepted_commits[1].whole_program_passed)
  assert_true(proj.accepted_commits[1].batch_tip_passed)
  assert_eq(q.check_invariants(), [])
}

///|
test "P1-08 (F06/C15) regression: external verdicts enforce complete obligation coverage, proof-vs-test distinction, and goal parsing" {
  let init : Map[String, String] = Map([])
  init["def:k"] = "if:sha256:k1"
  let svcs = make_test_services(init)
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    svcs,
  )
  let ob_unit : @rt.ObligationSpec = {
    id: "ob:unit",
    kind: UnitTest,
    subject_candidate: "c-incomplete",
    closure_digest: "cl:sha256:p1",
    target_pkg: "kernel",
  }
  let ob_proof : @rt.ObligationSpec = {
    id: "ob:proof",
    kind: ProofContract,
    subject_candidate: "c-incomplete",
    closure_digest: "cl:sha256:p1",
    target_pkg: "kernel",
  }

  // 1. Missing required proof obligation MUST fail closed!
  assert_true(
    q.propose({
      id: "c-incomplete",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [ob_unit, ob_proof],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:p1",
    })
    is Ok(_),
  )
  let ev_unit : @rt.EvidenceVerdict = {
    evidence_id: "ev:u1",
    subject_candidate: "c-incomplete",
    closure_digest: "cl:sha256:p1",
    obligation_id: "ob:unit",
    status: Passed,
    verification_method: "moon-test",
    toolchain_digest: "tc:sha256:test-tc",
    receipt_digest: "rcpt:u1",
    duration_ms: 1L,
    superseded: false,
  }
  assert_true(
    q.validate_candidate("c-incomplete", external_verdicts=[ev_unit])
    is Err(EvidenceNotAcceptable("ob:proof", Unknown)),
  )

  // 2. Test Passed verdict CANNOT discharge a ProofContract obligation!
  assert_true(
    q.propose({
      id: "c-fake-proof",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [
        { ..ob_proof, subject_candidate: "c-fake-proof", closure_digest: "cl:sha256:p2" },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:p2",
    })
    is Ok(_),
  )
  assert_true(
    q.validate_candidate("c-fake-proof", external_verdicts=[
      {
        evidence_id: "ev:fake-p",
        subject_candidate: "c-fake-proof",
        closure_digest: "cl:sha256:p2",
        obligation_id: "ob:proof",
        status: Passed,
        verification_method: "moon-test",
        toolchain_digest: "tc:sha256:test-tc",
        receipt_digest: "rcpt:fake",
        duration_ms: 1L,
        superseded: false,
      },
    ])
    is Err(EvidenceNotAcceptable("ob:proof", Passed)),
  )

  // 3. Genuine `Proved` verdict from `moon-prove` discharges ProofContract cleanly!
  assert_true(
    q.propose({
      id: "c-real-proof",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [
        { ..ob_proof, subject_candidate: "c-real-proof", closure_digest: "cl:sha256:p3" },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:p3",
    })
    is Ok(_),
  )
  assert_true(
    q.validate_candidate("c-real-proof", external_verdicts=[
      {
        evidence_id: "ev:real-p",
        subject_candidate: "c-real-proof",
        closure_digest: "cl:sha256:p3",
        obligation_id: "ob:proof",
        status: Proved,
        verification_method: "moon-prove",
        toolchain_digest: "tc:sha256:test-tc",
        receipt_digest: "rcpt:real:goals=4",
        duration_ms: 5L,
        superseded: false,
      },
    ])
    is Ok(_),
  )

  // 4. Prover output parser distinguishes positive goals, zero goals, and missing solver
  assert_eq(
    @agentic_queue.parse_moon_prove_goals(
      "hoskinson/agentic_queue/proofs\n  Succeeded: 4 goals proved\n", "",
    ),
    (4, false),
  )
  assert_eq(
    @agentic_queue.parse_moon_prove_goals("Summary:\n  0 goals proved\n", ""),
    (0, false),
  )
  assert_eq(
    @agentic_queue.parse_moon_prove_goals(
      "", "Error: failed to locate any SMT solver for moon prove",
    ),
    (0, true),
  )
}

///|
test "P1-08 Round-2 regression: proof adapter binds exact named obligation identity and rejects mismatched name even when goal count matches" {
  let stdout_ok =
    #|hoskinson/agentic_queue/proofs
    #|  Succeeded: 4 goals proved
    #|
    #|Summary:
    #|  1 of 1 packages proved
    #|  4 goals proved
  let proof_json_ok =
    #|{"result":"success","summary":{"valid":4,"invalid":0,"timeout":0,"oom":0,"step_limit":0,"unknown":0,"failure":0},"failures":[],"slow_goals":[]}
  let session_xml_ok =
    #|<?xml version="1.0" encoding="UTF-8"?>
    #|<why3session shape_version="6">
    #|<file format="whyml" proved="true">
    #|<theory name="Pkg_9_hoskinson_14_agentic_uqueue_6_proofs" proved="true">
    #| <goal name="bisect_midpoint&#39;vc" expl="VC for bisect_midpoint">
    #| <proof prover="0"><result status="valid" time="0.005" steps="8984"/></proof>
    #| </goal>
    #| <goal name="read_entry_matches&#39;vc" expl="VC for read_entry_matches">
    #| <proof prover="0"><result status="valid" time="0.004" steps="8056"/></proof>
    #| </goal>
    #| <goal name="evidence_binding_ok&#39;vc" expl="VC for evidence_binding_ok">
    #| <proof prover="0"><result status="valid" time="0.004" steps="7967"/></proof>
    #| </goal>
    #| <goal name="next_head_rev&#39;vc" expl="VC for next_head_rev">
    #| <proof prover="0"><result status="valid" time="0.003" steps="1007"/></proof>
    #| </goal>
    #|</theory>
    #|</file>
    #|</why3session>

  // Exact theory encoding check
  assert_eq(
    @agentic_queue.encode_why3_pkg_theory("hoskinson/agentic_queue/proofs"),
    "Pkg_9_hoskinson_14_agentic_uqueue_6_proofs",
  )

  // 1. Exact matching obligation names (plain, ob:-prefixed, pkg-qualified, 'vc) -> Proved!
  for ob_name in [
    "bisect_midpoint",
    "ob:read_entry_matches",
    "hoskinson/agentic_queue/proofs::evidence_binding_ok",
    "proof:next_head_rev'vc",
  ] {
    let spec : @rt.ObligationSpec = {
      id: ob_name,
      kind: ProofContract,
      subject_candidate: "c-p108",
      closure_digest: "cl:sha256:p108",
      target_pkg: "proofs",
    }
    let (st, rcpt) = @agentic_queue.verify_moon_prove_artifacts(
      spec, 0, stdout_ok, "", proof_json_ok, session_xml_ok,
    )
    assert_eq(st, Proved)
    assert_true(rcpt.contains("hoskinson/agentic_queue/proofs::"))
  }

  // 2. CRITICAL P1-08 NEGATIVE CONTROL:
  //    Mismatched obligation name MUST be rejected (`Unknown`, NEVER `Proved`) even when
  //    exit_code == 0 AND the package proved all 4 goals!
  let mismatched_spec : @rt.ObligationSpec = {
    id: "ob:missing_nonexistent_theorem",
    kind: ProofContract,
    subject_candidate: "c-p108",
    closure_digest: "cl:sha256:p108",
    target_pkg: "proofs",
  }
  let (bad_st, bad_rcpt) = @agentic_queue.verify_moon_prove_artifacts(
    mismatched_spec, 0, stdout_ok, "", proof_json_ok, session_xml_ok,
  )
  assert_eq(bad_st, Unknown)
  assert_true(bad_rcpt.contains("goal-not-found:missing_nonexistent_theorem"))

  // 3. Generic package alias ("ob:proved-pkg") is NOT a proved goal name -> REJECTED!
  let generic_spec : @rt.ObligationSpec = {
    id: "ob:proved-pkg",
    kind: ProofContract,
    subject_candidate: "c-p108",
    closure_digest: "cl:sha256:p108",
    target_pkg: "proofs",
  }
  let (gen_st, _) = @agentic_queue.verify_moon_prove_artifacts(
    generic_spec, 0, stdout_ok, "", proof_json_ok, session_xml_ok,
  )
  assert_eq(gen_st, Unknown)

  // 4. Missing why3session.xml MUST NOT fall back to exit_code == 0 + goal count!
  let match_spec : @rt.ObligationSpec = {
    id: "ob:bisect_midpoint",
    kind: ProofContract,
    subject_candidate: "c-p108",
    closure_digest: "cl:sha256:p108",
    target_pkg: "proofs",
  }
  let (no_xml_st, _) = @agentic_queue.verify_moon_prove_artifacts(
    match_spec, 0, stdout_ok, "", proof_json_ok, "",
  )
  assert_eq(no_xml_st, Unknown)

  // 5. Wrong package target MUST be rejected even if another package succeeded with 4 goals!
  let wrong_pkg_spec : @rt.ObligationSpec = {
    id: "ob:bisect_midpoint",
    kind: ProofContract,
    subject_candidate: "c-p108",
    closure_digest: "cl:sha256:p108",
    target_pkg: "other_pkg",
  }
  let (wp_st, _) = @agentic_queue.verify_moon_prove_artifacts(
    wrong_pkg_spec, 0, stdout_ok, "", proof_json_ok, session_xml_ok,
  )
  assert_eq(wp_st, Unknown)

  // 6. Named goal present in XML but NOT valid (timeout/unknown) -> Failed (never Proved)!
  let session_xml_unproved =
    #|<why3session shape_version="6">
    #|<file format="whyml">
    #|<theory name="Pkg_9_hoskinson_14_agentic_uqueue_6_proofs">
    #| <goal name="bisect_midpoint&#39;vc" expl="VC for bisect_midpoint">
    #| <proof prover="0"><result status="timeout" time="1.0" steps="999999"/></proof>
    #| </goal>
    #|</theory>
    #|</file>
    #|</why3session>
  let (unp_st, _) = @agentic_queue.verify_moon_prove_artifacts(
    match_spec, 0, stdout_ok, "", proof_json_ok, session_xml_unproved,
  )
  assert_eq(unp_st, Failed)

  // 7. End-to-end via `run_real_moon_prove` with mocked `ProcessService`:
  //    same 4-goal stdout + artifacts accepts `bisect_midpoint` and rejects `wrong_theorem`!
  let sep = "===SELUNE_PROVE_ARTIFACT_SEP==="
  let mock_procs : @rt.ProcessService = {
    exec: req =>
      if req.program == "moon" {
        Success({ exit_code: 0, stdout: stdout_ok, stderr: "", duration_ms: 4L })
      } else if req.args.length() >= 4 && req.args[2] == "prove-read" {
        Success({
          exit_code: 0,
          stdout: "\{proof_json_ok}\n\{sep}\n\{session_xml_ok}",
          stderr: "",
          duration_ms: 1L,
        })
      } else {
        Success({ exit_code: 0, stdout: "", stderr: "", duration_ms: 1L })
      },
  }
  let cfg = @agentic_queue.GitMoonConfig::new(
    "/sim/repo",
    "/sim/wt",
    "tc:sha256:test-tc",
    moon_bin="moon",
  )
  let ok_v = @agentic_queue.run_real_moon_prove(
    mock_procs, cfg, "/sim/wt/c1", match_spec,
  )
  assert_eq(ok_v.status, Proved)
  assert_true(ok_v.receipt_digest.contains("bisect_midpoint'vc"))

  let bad_v = @agentic_queue.run_real_moon_prove(
    mock_procs, cfg, "/sim/wt/c1", mismatched_spec,
  )
  assert_eq(bad_v.status, Unknown)
  assert_true(bad_v.receipt_digest.contains("goal-not-found:missing_nonexistent_theorem"))
}

///|
test "Gap 7 & 8: batch-first wave validates compatible batch once and bisects failing N=8 batch in O(log N) steps" {
  // Part A: Compatible N=3 (default depth) validates together in exactly 1 whole-program check!
  let init : Map[String, String] = Map([])
  for i in 1..<=8 {
    init["def:mod-\{i}"] = "if:sha256:d\{i}:v1"
  }
  let wp_calls_clean : Ref[Int] = { val: 0 }
  let base_clean = make_test_services(init)
  let clean_compiler : @rt.CompilerService = {
    check_package: base_clean.compiler.check_package,
    check_whole_program: (_wt, cand_ids, batch_closure) => {
      wp_calls_clean.val = wp_calls_clean.val + 1
      {
        status: Passed,
        subject_candidate: "batch:\{cand_ids.length()}",
        closure_digest: batch_closure,
        toolchain_digest: "tc:sha256:test-tc",
        receipt_digest: "rcpt:wp:clean",
        diagnostics: [],
        duration_ms: 5L,
      }
    },
  }
  let q_clean = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    { ..base_clean, compiler: clean_compiler },
  )
  for i in 1..<=3 {
    let cid = "c-\{i}"
    let wd : Map[String, String] = Map([])
    wd["def:mod-\{i}"] = "if:sha256:d\{i}:v2"
    assert_true(
      q_clean.propose({
        id: cid,
        quint_id: None,
        base_rev: "rev:0",
        base_seq: 0,
        read_set: [
          { logical_id: "def:mod-\{i}", seen_digest: "if:sha256:d\{i}:v1", seen_version: 0 },
        ],
        write_defs: ["def:mod-\{i}"],
        write_def_ids: [],
        write_digests: wd,
        touched_seams: ["seam:\{i}"],
        needs_leases: [],
        obligations: [],
        fallback_ratio: 0.0,
        is_large_change: false,
        is_revert: false,
        revert_target_rev: None,
        revert_target_seq: 0,
        alone_valid: true,
        closure_digest: "cl:clean:\{cid}",
      })
      is Ok(_),
    )
    assert_true(q_clean.validate_candidate(cid) is Ok(_))
    assert_true(q_clean.enqueue_candidate(cid) is Ok(_))
  }
  let landed_clean = q_clean.process_speculative_wave()
  assert_eq(landed_clean.length(), 3)
  assert_eq(wp_calls_clean.val, 1) // Validated together ONCE!
  assert_eq(q_clean.check_invariants(), [])

  // Part B: Failing N=8 batch halves 8 -> 4 -> 2 -> 1 in log2(8)+1 = 4 whole-program checks!
  let wp_sizes : Array[Int] = []
  let base_bisect = make_test_services(init)
  let bisect_compiler : @rt.CompilerService = {
    check_package: base_bisect.compiler.check_package,
    check_whole_program: (_wt, cand_ids, batch_closure) => {
      wp_sizes.push(cand_ids.length())
      let fails = cand_ids.contains("b-1") && cand_ids.contains("b-2")
      {
        status: if fails { Failed } else { Passed },
        subject_candidate: "batch:\{cand_ids.length()}",
        closure_digest: batch_closure,
        toolchain_digest: "tc:sha256:test-tc",
        receipt_digest: "rcpt:wp:bisect",
        diagnostics: if fails { ["b-1 conflicts with b-2"] } else { [] },
        duration_ms: 5L,
      }
    },
  }
  let cfg8 : @agentic_queue.QueueConfig = {
    ..@agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    max_speculation_depth: 8,
  }
  let q8 = @agentic_queue.CommitQueue::new(cfg8, {
    ..base_bisect,
    compiler: bisect_compiler,
  })
  for i in 1..<=8 {
    let cid = "b-\{i}"
    let wd : Map[String, String] = Map([])
    wd["def:mod-\{i}"] = "if:sha256:d\{i}:v2"
    assert_true(
      q8.propose({
        id: cid,
        quint_id: None,
        base_rev: "rev:0",
        base_seq: 0,
        read_set: [
          { logical_id: "def:mod-\{i}", seen_digest: "if:sha256:d\{i}:v1", seen_version: 0 },
        ],
        write_defs: ["def:mod-\{i}"],
        write_def_ids: [],
        write_digests: wd,
        touched_seams: ["seam:\{i}"],
        needs_leases: [],
        obligations: [],
        fallback_ratio: 0.0,
        is_large_change: false,
        is_revert: false,
        revert_target_rev: None,
        revert_target_seq: 0,
        alone_valid: true,
        closure_digest: "cl:bisect:\{cid}",
      })
      is Ok(_),
    )
    assert_true(q8.validate_candidate(cid) is Ok(_))
    assert_true(q8.enqueue_candidate(cid) is Ok(_))
  }
  let landed8 = q8.process_speculative_wave()
  assert_eq(landed8.length(), 1)
  assert_eq(landed8[0].cand_id, "b-1")
  assert_eq(wp_sizes, [8, 4, 2, 1]) // Exact halving: log2(8) + 1 = 4 checks!
  assert_eq(q8.metrics.bisections, 3) // Exact log2(8) = 3 bisections!
  assert_eq(q8.check_invariants(), [])
}

///|
test "Gap 33: TxRef wired into LeaseManager and CommitQueue shared head state with nested publish transaction" {
  let init : Map[String, String] = Map([])
  init["def:1"] = "if:sha256:def1:v1"
  let svcs = make_test_services(init)
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    svcs,
  )
  assert_eq(q.head_tx_version(), 0UL)
  assert_eq(q.leases.tx_versions(), (0UL, 0UL))
  let wd : Map[String, String] = Map([])
  wd["def:1"] = "if:sha256:def1:v2"
  assert_true(
    q.propose({
      id: "tx-cand",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [
        { logical_id: "def:1", seen_digest: "if:sha256:def1:v1", seen_version: 1 },
      ],
      write_defs: ["def:1"],
      write_def_ids: [],
      write_digests: wd,
      touched_seams: ["hotspot:1"],
      needs_leases: ["hotspot:1"],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:tx-cand",
    })
    is Ok(_),
  )
  assert_true(q.acquire_lease("tx-cand", "hotspot:1") is Ok(_))
  let (lease_v1, tok_v1) = q.leases.tx_versions()
  assert_eq(lease_v1, 1UL)
  assert_eq(tok_v1, 1UL)
  assert_true(q.validate_candidate("tx-cand") is Ok(_))
  assert_true(q.enqueue_candidate("tx-cand") is Ok(_))
  assert_eq(q.head_tx_version(), 1UL)
  assert_eq(q.head_tx_snapshot().queue_ids, ["tx-cand"])

  // Publish atomically advances head_state_tx AND releases lease in one composed nested STM tx!
  assert_eq(q.process_speculative_wave().length(), 1)
  assert_eq(q.head_tx_version(), 2UL)
  assert_eq(q.head_tx_snapshot().head_rev_seq, 1)
  assert_eq(q.head_tx_snapshot().head_rev_id, "rev:1")
  assert_eq(q.head_tx_snapshot().queue_ids, [])
  let (lease_v2, _) = q.leases.tx_versions()
  assert_eq(lease_v2, 2UL) // lease released via nested STM commit!
  assert_eq(q.leases.holder_of("hotspot:1", (svcs.clock.now_ms)()), None)
  assert_eq(q.check_invariants(), [])
}

///|
test "Gap 34 & G10 & G9: CancelToken supersede/shutdown stops obligations, shields cleanup, and preserves cleanup failures" {
  let init : Map[String, String] = Map([])
  init["def:a"] = "if:sha256:a1"
  let base = make_test_services(init)
  let ob2_ran : Ref[Bool] = { val: false }
  let cleanup_ran : Ref[Bool] = { val: false }
  let fail_cleanup : Ref[Bool] = { val: false }
  let trigger_supersede : Ref[Bool] = { val: false }
  let queue_ref : Ref[@agentic_queue.CommitQueue?] = { val: None }

  let store : @rt.ProjectStore = {
    ..base.store,
    remove_worktree: wt => {
      cleanup_ran.val = true
      if fail_cleanup.val {
        (base.clock.advance_ms)(10000L) // also exceed cleanup_timeout_ms (5000ms)
        Err({ code: "EBUSY", message: "mount busy" })
      } else {
        (base.store.remove_worktree)(wt)
      }
    },
  }
  let tests : @rt.TestService = {
    run_obligation: (_wt, spec) => {
      if spec.id == "ob:1" && trigger_supersede.val {
        match queue_ref.val {
          Some(q) => q.supersede_candidate(spec.subject_candidate, "cand-newer")
          None => ()
        }
      }
      if spec.id == "ob:2" {
        ob2_ran.val = true
      }
      {
        evidence_id: "ev:\{spec.subject_candidate}:\{spec.id}",
        subject_candidate: spec.subject_candidate,
        closure_digest: spec.closure_digest,
        obligation_id: spec.id,
        status: Passed,
        verification_method: "moon-test",
        toolchain_digest: "tc:sha256:test-tc",
        receipt_digest: "rcpt:ok",
        duration_ms: 1L,
        superseded: false,
      }
    },
  }
  let svcs : @rt.ValidationServices = { ..base, store, tests }
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:test-tc"),
    svcs,
  )
  queue_ref.val = Some(q)

  // Case 1 (G10): Primary validation failure + remove_worktree failure -> ValidationFailedWithCleanup
  // preserving primary error, leaked worktree id/path, timeout flag, and queue trace!
  fail_cleanup.val = true
  trigger_supersede.val = false
  assert_true(
    q.propose({
      id: "cand-fail-cleanup",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: false,
      closure_digest: "cl:fail-cleanup",
    })
    is Ok(_),
  )
  match q.validate_candidate("cand-fail-cleanup") {
    Err(ValidationFailedWithCleanup(primary_err, cfs)) => {
      assert_eq(
        primary_err,
        EvidenceNotAcceptable("alone_obligations", @rt.EvidenceStatus::Failed),
      )
      assert_eq(cfs.length(), 1)
      assert_eq(cfs[0].resource, "worktree:cand-fail-cleanup")
      assert_true(cfs[0].message.contains("wt-cand-fail-cleanup-"))
      assert_true(cfs[0].message.contains("mount busy"))
      assert_true(cfs[0].timed_out)
    }
    other =>
      fail(
        "expected ValidationFailedWithCleanup, got \{@debug.to_string(other)}",
      )
  }
  assert_true(cleanup_ran.val)
  assert_eq(q.recorded_cleanup_failures().length(), 1)
  let mut saw_cleanup_trace = false
  for ev in (svcs.trace.events)() {
    if ev.span == "cleanup" &&
      ev.kind == "failed" &&
      ev.detail.contains("wt-cand-fail-cleanup-") {
      saw_cleanup_trace = true
    }
  }
  assert_true(saw_cleanup_trace)

  // Case 2 (Gap 34 + Gap 35 + G9): Supersede cancellation mid-validation short-circuits ob:2,
  // runs shielded cleanup, AND preserves BOTH Superseded reason AND cleanup failure!
  cleanup_ran.val = false
  ob2_ran.val = false
  trigger_supersede.val = true
  fail_cleanup.val = true
  assert_true(
    q.propose({
      id: "cand-superseded",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [
        {
          id: "ob:1",
          kind: UnitTest,
          subject_candidate: "cand-superseded",
          closure_digest: "cl:sup",
          target_pkg: "p",
        },
        {
          id: "ob:2",
          kind: UnitTest,
          subject_candidate: "cand-superseded",
          closure_digest: "cl:sup",
          target_pkg: "p",
        },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sup",
    })
    is Ok(_),
  )
  match q.validate_candidate("cand-superseded") {
    Err(CandidateCancelledWithCleanup(cid, reason, cfs)) => {
      assert_eq(cid, "cand-superseded")
      assert_eq(reason, Superseded("cand-newer"))
      assert_eq(cfs.length(), 1)
      assert_true(cfs[0].message.contains("wt-cand-superseded-"))
    }
    other =>
      fail(
        "expected CandidateCancelledWithCleanup, got \{@debug.to_string(other)}",
      )
  }
  assert_false(ob2_ran.val) // Obligation 2 never started after supersede!
  assert_true(cleanup_ran.val) // Shielded cleanup STILL ran!
  assert_eq(q.candidates["cand-superseded"].status, Cancelled)

  // Case 3 (Gap 34): Queue-wide shutdown propagates via shutdown_token.child()
  fail_cleanup.val = false
  trigger_supersede.val = false
  assert_true(
    q.propose({
      id: "cand-after-shutdown",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:shut",
    })
    is Ok(_),
  )
  q.shutdown("draining-worker")
  assert_eq(
    q.validate_candidate("cand-after-shutdown"),
    Err(CandidateCancelled("cand-after-shutdown")),
  )
  assert_eq(q.candidates["cand-after-shutdown"].status, Cancelled)
}

///|
test "Gap 36: git_adapter maps Interrupted(TimedOut) from ProcessService to EvidenceStatus::Timeout" {
  let timeout_procs : @rt.ProcessService = {
    exec: req => @rt.Outcome::Interrupted(TimedOut(req.timeout_ms)),
  }
  let cfg = @agentic_queue.GitMoonConfig::new(
    "/sim/repo",
    "/sim/wt",
    "tc:sha256:test-tc",
    moon_bin="moon",
    command_timeout_ms=150L,
  )
  match @agentic_queue.run_git(timeout_procs, "/sim/repo", ["status"], 150L) {
    Err(msg) => assert_true(msg.contains("timed out"))
    Ok(_) => fail("expected git timeout error")
  }
  let ck = @agentic_queue.run_real_moon_check(
    timeout_procs, cfg, "/sim/wt/c1", "c1", "cl:1",
  )
  assert_eq(ck.status, Timeout)
  assert_eq(ck.duration_ms, 150L)
  let spec : @rt.ObligationSpec = {
    id: "ob:unit",
    kind: UnitTest,
    subject_candidate: "c1",
    closure_digest: "cl:1",
    target_pkg: "pkg",
  }
  let tv = @agentic_queue.run_real_moon_test(
    timeout_procs, cfg, "/sim/wt/c1", spec,
  )
  assert_eq(tv.status, Timeout)
  assert_eq(tv.duration_ms, 150L)
  let pv = @agentic_queue.run_real_moon_prove(
    timeout_procs, cfg, "/sim/wt/c1", { ..spec, kind: ProofContract },
  )
  assert_eq(pv.status, Timeout)
  assert_eq(pv.duration_ms, 150L)
}

///|
test "Gap M1: validate_candidate with external_verdicts runs inside worktree:<id> bracket and preserves cleanup failures" {
  let wt_created : Array[String] = []
  let wt_removed : Array[String] = []
  let fail_cleanup : Ref[Bool] = { val: false }
  let trace = @rt.TraceService::in_memory()
  let base_svcs = @rt.ValidationServices::deterministic_mock(
    "rev:0",
    Map([]),
    "tc:sha256:m1-tc",
  )
  let svcs : @rt.ValidationServices = {
    ..base_svcs,
    trace,
    store: {
      ..base_svcs.store,
      create_worktree: (cid, base) => {
        wt_created.push(cid)
        Ok({ id: "wt-\{cid}", path: "/tmp/m1/\{cid}", base_rev: base })
      },
      remove_worktree: wt => {
        wt_removed.push(wt.id)
        if fail_cleanup.val {
          Err({ code: "EBUSY", message: "m1 worktree mount busy" })
        } else {
          Ok(())
        }
      },
    },
  }
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:m1-tc"),
    svcs,
  )
  let ob_unit : @rt.ObligationSpec = {
    id: "ob:unit",
    kind: UnitTest,
    subject_candidate: "cand-ext-ok",
    closure_digest: "cl:sha256:ext-ok",
    target_pkg: "workspace",
  }
  assert_true(
    q.propose({
      id: "cand-ext-ok",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [ob_unit],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:ext-ok",
    })
    is Ok(_),
  )
  let ok_verdict : @rt.EvidenceVerdict = {
    evidence_id: "ev:ext-ok",
    subject_candidate: "cand-ext-ok",
    closure_digest: "cl:sha256:ext-ok",
    obligation_id: "ob:unit",
    status: Passed,
    verification_method: "moon-test",
    toolchain_digest: "tc:sha256:m1-tc",
    receipt_digest: "rcpt:ok",
    duration_ms: 1L,
    superseded: false,
  }
  assert_true(
    q.validate_candidate("cand-ext-ok", external_verdicts=[ok_verdict]) is Ok(_),
  )
  assert_eq(wt_created, ["cand-ext-ok"])
  assert_eq(wt_removed, ["wt-cand-ext-ok"])
  let mut saw_bracket_trace = false
  for ev in (trace.events)() {
    if ev.span == "bracket" &&
      ev.kind == "enter" &&
      ev.detail.contains("resource=worktree:cand-ext-ok") {
      saw_bracket_trace = true
    }
  }
  assert_true(saw_bracket_trace)

  // Now inject BOTH failing external verdict AND failing worktree cleanup!
  fail_cleanup.val = true
  assert_true(
    q.propose({
      id: "cand-ext-fail",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [
        {
          ..ob_unit,
          subject_candidate: "cand-ext-fail",
          closure_digest: "cl:sha256:ext-fail",
        },
      ],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:ext-fail",
    })
    is Ok(_),
  )
  let bad_verdict : @rt.EvidenceVerdict = {
    ..ok_verdict,
    evidence_id: "ev:ext-fail",
    subject_candidate: "cand-ext-fail",
    closure_digest: "cl:sha256:ext-fail",
    status: Failed,
  }
  match q.validate_candidate("cand-ext-fail", external_verdicts=[bad_verdict]) {
    Err(ValidationFailedWithCleanup(primary_err, cfs)) => {
      assert_eq(
        primary_err,
        EvidenceNotAcceptable("ob:unit", @rt.EvidenceStatus::Failed),
      )
      assert_eq(cfs.length(), 1)
      assert_eq(cfs[0].resource, "worktree:cand-ext-fail")
      assert_true(cfs[0].message.contains("m1 worktree mount busy"))
    }
    other =>
      fail(
        "expected ValidationFailedWithCleanup for external_verdicts inside bracket, got \{@debug.to_string(other)}",
      )
  }
  assert_eq(q.recorded_cleanup_failures().length(), 1)
}

///|
test "Gap M2: eval_spec_batch preserves primary validation failure FIRST and worktree cleanup failure SECOND" {
  let trace = @rt.TraceService::in_memory()
  let base_svcs = @rt.ValidationServices::deterministic_mock(
    "rev:0",
    Map([]),
    "tc:sha256:m2-tc",
  )
  let fail_batch_cleanup : Ref[Bool] = { val: false }
  let svcs : @rt.ValidationServices = {
    ..base_svcs,
    trace,
    store: {
      ..base_svcs.store,
      create_worktree: (cid, base) =>
        Ok({ id: "wt-\{cid}", path: "/tmp/m2/\{cid}", base_rev: base }),
      remove_worktree: wt =>
        if fail_batch_cleanup.val && wt.id.has_prefix("wt-batch-") {
          Err({ code: "EBUSY", message: "batch worktree rm failed: busy mount" })
        } else {
          Ok(())
        },
    },
    compiler: {
      ..base_svcs.compiler,
      check_whole_program: (_wt, _cids, batch_cl) => {
        status: Failed,
        subject_candidate: "batch",
        closure_digest: batch_cl,
        toolchain_digest: "tc:sha256:m2-tc",
        receipt_digest: "rcpt:bad-batch",
        diagnostics: ["type error in pkg/auth.mbt:42: expected Int got String"],
        duration_ms: 3L,
      },
    },
  }
  let q = @agentic_queue.CommitQueue::new(
    @agentic_queue.QueueConfig::default("tc:sha256:m2-tc"),
    svcs,
  )
  assert_true(
    q.propose({
      id: "cand-m2",
      quint_id: None,
      base_rev: "rev:0",
      base_seq: 0,
      read_set: [],
      write_defs: [],
      write_def_ids: [],
      write_digests: Map([]),
      touched_seams: [],
      needs_leases: [],
      obligations: [],
      fallback_ratio: 0.0,
      is_large_change: false,
      is_revert: false,
      revert_target_rev: None,
      revert_target_seq: 0,
      alone_valid: true,
      closure_digest: "cl:sha256:m2",
    })
    is Ok(_),
  )
  assert_true(q.validate_candidate("cand-m2") is Ok(_))
  assert_true(q.enqueue_candidate("cand-m2") is Ok(_))

  fail_batch_cleanup.val = true
  match q.eval_spec_batch_detailed(1) {
    Ok(report) => {
      assert_eq(report.outcome, SpecFail)
      assert_true(
        report.primary_error
        is Some(
          WholeProgramCheckFailed(
            _,
            "type error in pkg/auth.mbt:42: expected Int got String",
          )
        ),
      )
      assert_eq(report.cleanup_failures.length(), 1)
      assert_eq(report.cleanup_failures[0].resource, "batch-wt:1")
      assert_true(
        report.cleanup_failures[0].message.contains(
          "batch worktree rm failed: busy mount",
        ),
      )
      let summary = report.format_operator_summary()
      let val_idx = match summary.find("type error in pkg/auth.mbt:42") {
        Some(i) => i
        None => fail("summary missing validation failure: \{summary}")
      }
      let cln_idx = match summary.find("batch worktree rm failed: busy mount") {
        Some(i) => i
        None => fail("summary missing cleanup failure: \{summary}")
      }
      // Validation failure MUST appear FIRST, cleanup failure SECOND!
      assert_true(val_idx < cln_idx)
      assert_eq(q.last_batch_eval_report(prefix_len=Some(1)), Some(report))
    }
    Err(e) => fail("unexpected eval error: \{@debug.to_string(e)}")
  }
  assert_eq(q.recorded_cleanup_failures().length(), 1)
}
