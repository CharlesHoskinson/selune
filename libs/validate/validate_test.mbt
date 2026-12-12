///|
test "hardened bwrap argv construction, solver RO mount, and security audit" {
  let spec = @agentic_validate.SandboxSpec::default(
    candidate_dir="/tmp/cand-01",
    moon_home="/home/sandbox/.moon",
    timeout_s=30,
    memory_mb=2048,
    solver_bins=["/home/sandbox/.local/bin/z3"],
  )
  let argv = match
    @agentic_validate.build_bwrap_argv(spec, @agentic_validate.MoonProve, []) {
    Ok(a) => a
    Err(_) => abort("expected valid bwrap argv")
  }
  assert_eq(@agentic_validate.verify_bwrap_argv_hermetic(argv), Ok(()))
  // P1-08: moon prove must NOT pass --output-json (which suppresses goal count summary)
  assert_eq(argv.contains("--output-json"), false)
  assert_eq(argv.contains("/opt/solvers/z3"), true)

  // Reject memory limit below 64 MiB
  let tiny_mem : @agentic_validate.SandboxSpec = { ..spec, memory_mb: 16 }
  assert_eq(
    @agentic_validate.build_bwrap_argv(tiny_mem, @agentic_validate.MoonCheck, []),
    Err(@agentic_validate.InvalidMemoryLimit(16)),
  )

  // Reject unsafe credential mount
  let unsafe_spec : @agentic_validate.SandboxSpec = {
    ..spec,
    extra_ro_binds: [("/home/sandbox/.ssh", "/work/ssh")],
  }
  assert_eq(
    @agentic_validate.build_bwrap_argv(
      unsafe_spec,
      @agentic_validate.MoonCheck,
      [],
    ),
    Err(@agentic_validate.UnsafeMountPath("/home/sandbox/.ssh")),
  )

  // Reject forbidden secret env var
  let leak_spec : @agentic_validate.SandboxSpec = {
    ..spec,
    extra_env: [("AWS_SECRET_ACCESS_KEY", "nope")],
  }
  assert_eq(
    @agentic_validate.build_bwrap_argv(
      leak_spec,
      @agentic_validate.MoonCheck,
      [],
    ),
    Err(@agentic_validate.ForbiddenEnvVar("AWS_SECRET_ACCESS_KEY")),
  )

  // Auditor rejects argv missing --unshare-net
  assert_eq(
    @agentic_validate.verify_bwrap_argv_hermetic(["bwrap", "--clearenv"]),
    Err(@agentic_validate.MissingSandboxFlag("--unshare-net")),
  )
}

///|
test "sandbox moon argv fails closed when moon_home is missing (R7)" {
  // Old behaviour emitted an Ok argv whose `/opt/moon/bin/moon` could never
  // exec because no host toolchain was bound at `/opt/moon`; the sandbox
  // must refuse to build that argv instead.
  let no_home = @agentic_validate.SandboxSpec::default(
    candidate_dir="/tmp/cand-01",
    moon_home="",
    timeout_s=30,
    memory_mb=2048,
  )
  assert_eq(
    @agentic_validate.build_bwrap_argv(
      no_home,
      @agentic_validate.MoonCheck,
      [],
    ),
    Err(@agentic_validate.MissingSandboxFlag("moon_home")),
  )
}

///|
test "P1-08: moon prove requires nonempty named proved obligations (exit 0 alone is NOT proved)" {
  // 1. Missing SMT solver -> Unsupported
  let raw_prove_no_solver : @agentic_validate.RawExecutionResult = {
    exit_code: Some(1),
    stdout: "",
    stderr: "Error: failed to locate any SMT solver for `moon prove`: searched for `alt-ergo`, `cvc5`, `z3` in PATH.",
    timed_out: false,
    cancelled: false,
    duration_ms: 15,
  }
  let (st_unsup, _) = @agentic_validate.classify_execution(
    @agentic_validate.MoonProve,
    raw_prove_no_solver,
  )
  assert_eq(st_unsup, @ev.Unsupported)

  // 2. Exit 0 with EMPTY stdout -> MUST NOT be Proved (returns Unknown!)
  let raw_empty_zero : @agentic_validate.RawExecutionResult = {
    exit_code: Some(0),
    stdout: "",
    stderr: "",
    timed_out: false,
    cancelled: false,
    duration_ms: 10,
  }
  let (st_empty, notes_empty) = @agentic_validate.classify_execution(
    @agentic_validate.MoonProve,
    raw_empty_zero,
  )
  assert_eq(st_empty, @ev.Unknown)
  assert_eq(notes_empty, ["prover_unparseable_goal_summary"])

  // 3. Exit 0 with `0 goals proved` (vacuous package) -> MUST NOT be Proved (returns Unsupported!)
  let raw_zero_goals : @agentic_validate.RawExecutionResult = {
    exit_code: Some(0),
    stdout: "hoskinson/p0\n  Succeeded: 0 goals proved\n\nSummary:\n  1 of 1 packages proved\n  0 goals proved\n",
    stderr: "",
    timed_out: false,
    cancelled: false,
    duration_ms: 25,
  }
  let (st_zero, notes_zero) = @agentic_validate.classify_execution(
    @agentic_validate.MoonProve,
    raw_zero_goals,
  )
  assert_eq(st_zero, @ev.Unsupported)
  assert_eq(notes_zero, ["prover_zero_goals_proved"])

  // 4. Exit 0 with real named obligations (`3 goals proved`) -> Proved + named obligations recorded!
  let raw_proved : @agentic_validate.RawExecutionResult = {
    exit_code: Some(0),
    stdout: "hoskinson/ledgerflow/packages/ledger/kernel\n  Succeeded: 3 goals proved\n\nSummary:\n  1 of 1 packages proved\n  3 goals proved\n",
    stderr: "",
    timed_out: false,
    cancelled: false,
    duration_ms: 210,
  }
  let (st_ok, notes_ok) = @agentic_validate.classify_execution(
    @agentic_validate.MoonProve,
    raw_proved,
  )
  assert_eq(st_ok, @ev.Proved)
  assert_eq(notes_ok, [
    "proved_goals_total:3",
    "proved_obligation:hoskinson/ledgerflow/packages/ledger/kernel:3",
  ])

  // 5. Real failing/timeout moon prove output -> Timeout
  let raw_prove_timeout : @agentic_validate.RawExecutionResult = {
    exit_code: Some(1),
    stdout: "hoskinson/pf\n  Failed: 0 goals proved, 1 timeout\n  Failed goals: 1\n\nSummary:\n  0 of 1 packages proved\n  0 goals proved, 1 timeout\n",
    stderr: "",
    timed_out: false,
    cancelled: false,
    duration_ms: 500,
  }
  let (st_pto, _) = @agentic_validate.classify_execution(
    @agentic_validate.MoonProve,
    raw_prove_timeout,
  )
  assert_eq(st_pto, @ev.Timeout)

  // 6. Counterexample -> Counterexample
  let raw_ce : @agentic_validate.RawExecutionResult = {
    exit_code: Some(1),
    stdout: "Counterexample found for goal post_balanced",
    stderr: "",
    timed_out: false,
    cancelled: false,
    duration_ms: 120,
  }
  let (st_ce, _) = @agentic_validate.classify_execution(
    @agentic_validate.MoonProve,
    raw_ce,
  )
  assert_eq(st_ce, @ev.Counterexample)
}

///|
test "parse moon 1.0 RC1 NDJSON check diagnostics and test failures" {
  let ndjson = "{\"$message_type\":\"diagnostic\",\"level\":\"error\",\"error_code\":4014,\"path\":\"packages/auth/auth.mbt\",\"loc\":\"18:5-18:22\",\"message\":\"Expr Type Mismatch\"}\n{\"package\":\"hoskinson/ledgerflow/auth\",\"filename\":\"auth_test.mbt\",\"index\":\"0\",\"test_name\":\"verify rejects expired\",\"message\":\"assertion failed\"}\n"
  let diags = @agentic_validate.parse_moon_diagnostics(
    ndjson,
    @agentic_validate.MoonCheck,
  )
  assert_eq(diags.length(), 2)
  assert_eq(diags[0].rule_id, "E4014")
  assert_eq(diags[0].file_uri, "packages/auth/auth.mbt")
  assert_eq(diags[0].start_line, 18)
  assert_eq(diags[0].start_column, 5)
  assert_eq(diags[0].end_line, Some(18))
  assert_eq(diags[0].end_column, Some(22))
  assert_eq(diags[1].rule_id, "moon-test.failure")
  assert_true(diags[1].message.contains("verify rejects expired"))
}

///|
test "ValidationWorker end-to-end: P0-04 cache provenance, P0-08 supervisor key, 100% sampled drift fail-closed, timeout never cached" {
  let writers = @cache.TrustedWriterRegistry::new()
  let (_, w_secret) = @ev.derive_local_signing_key("worker-secret-m3-iter2")
  assert_eq(writers.register_checked("bwrap-worker-1", w_secret), Ok(()))
  let cache = match
    @cache.EvidenceCache::new(
      writers~,
      sample_rate_bps=@cache.FULL_SAMPLE_RATE_BPS,
      seed=123L,
    ) {
    Ok(c) => c
    Err(_) => abort("cache init failed")
  }
  let ledger = @ev.EvidenceLedger::new()
  let (keyid, att_key) = @ev.derive_local_signing_key("m3-worker-test-iter2")
  let worker = @agentic_validate.ValidationWorker::new(
    worker_id="bwrap-worker-1",
    writer_secret=w_secret,
    attestation_keyid=keyid,
    attestation_key=att_key,
    moon_home="/home/sandbox/.moon",
    cache~,
    ledger~,
  )

  let req_a : @agentic_validate.ValidationRequest = {
    candidate: "cand:A",
    candidate_dir: "/tmp/work-a",
    closure_digest: "cl:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    definitions: ["def:packages/auth/fn/verify"],
    obligation: "tests:auth",
    specification_digest: "spec:sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    method_kind: @agentic_validate.MoonTest,
    toolchain_digest: "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb",
    flags: [],
    timeout_s: 30,
    memory_mb: Some(2048),
    mount_mode: @agentic_validate.StrictReadOnly,
    solver_bins: [],
  }

  let ok_exec = fn(_argv : Array[String], _t : Int) -> @agentic_validate.RawExecutionResult {
    {
      exit_code: Some(0),
      stdout: "Total tests: 14, passed: 14, failed: 0.",
      stderr: "",
      timed_out: false,
      cancelled: false,
      duration_ms: 420,
    }
  }

  let b1 = match worker.validate(req_a, ok_exec) {
    Ok(b) => b
    Err(_) => abort("expected Ok bundle")
  }
  assert_eq(b1.record.result(), @ev.Passed)
  assert_eq(b1.record.is_cache_derived(), false)
  assert_true(b1.cache_outcome is @cache.Miss)
  assert_true(@ev.verify_intoto_slsa(b1.attestation, att_key) is Ok(_))

  // Second validation on cand:B with same closure: 100% sampled rerun verifies zero drift & emits cache provenance!
  let req_b : @agentic_validate.ValidationRequest = { ..req_a, candidate: "cand:B" }
  let b2 = match worker.validate(req_b, ok_exec) {
    Ok(b) => b
    Err(_) => abort("expected Ok bundle on cand:B")
  }
  assert_true(b2.cache_outcome is @cache.SampledHitVerified(..))
  assert_eq(b2.record.subject().candidate(), "cand:B")
  assert_eq(b2.record.is_cache_derived(), true)
  assert_eq(b2.record.validate_schema_v1(), Ok(()))
  assert_eq(cache.sampled_reruns(), 1)
  assert_eq(cache.drift_count(), 0)

  // Third validation with drifted fresh result -> MUST fail closed with CacheDriftError!
  let fail_exec = fn(_argv : Array[String], _t : Int) -> @agentic_validate.RawExecutionResult {
    {
      exit_code: Some(1),
      stdout: "Total tests: 14, passed: 13, failed: 1.",
      stderr: "",
      timed_out: false,
      cancelled: false,
      duration_ms: 430,
    }
  }
  let b3 = worker.validate(req_b, fail_exec)
  assert_true(
    b3
    is Err(
      @agentic_validate.CacheFailure(
        @cache.CacheDriftError(
          cached_status=@ev.Passed,
          fresh_status=@ev.Failed,
          ..
        )
      )
    ),
  )

  // Timeout is recorded as Timeout (never Passed) and NEVER served as cached verdict!
  let req_to : @agentic_validate.ValidationRequest = {
    ..req_a,
    obligation: "tests:slow",
  }
  let to_exec = fn(_argv : Array[String], _t : Int) -> @agentic_validate.RawExecutionResult {
    {
      exit_code: None,
      stdout: "",
      stderr: "",
      timed_out: true,
      cancelled: false,
      duration_ms: 30000,
    }
  }
  let b_to = match worker.validate(req_to, to_exec) {
    Ok(b) => b
    Err(_) => abort("expected timeout record")
  }
  assert_eq(b_to.record.result(), @ev.Timeout)
  assert_eq(cache.cached_count(), 0)
}
