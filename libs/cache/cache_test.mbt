///|
let tc_pinned : String = "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"

///|
let cl_a : String = "cl:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"

///|
let cl_b : String = "cl:sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"

///|
let spec_a : String = "spec:sha256:1111111111111111111111111111111111111111111111111111111111111111"

///|
let spec_b : String = "spec:sha256:2222222222222222222222222222222222222222222222222222222222222222"

///|
let rcpt_c : String = "sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"

///|
let default_exec_policy : String = "bwrap-unshare-net:ro-src:solvers=none:C:UTC"

///|
fn mk_secret(seed : String) -> Bytes {
  let (_, key) = @ev.derive_local_signing_key(seed)
  key
}

///|
fn mk_record(
  obligation : String,
  status : @ev.EvidenceStatus,
  candidate? : String = "cand:1",
  closure? : String = cl_a,
  method_name? : String = "moon-test",
  spec_digest? : String = spec_a,
) -> @ev.EvidenceRecord {
  @ev.EvidenceRecord::create(
    subject=@ev.EvidenceSubject::new(candidate, closure, [
      "def:packages/auth/fn/verify",
    ]),
    claim=@ev.EvidenceClaim::new(obligation, spec_digest),
    method_name~,
    toolchain_digest=tc_pinned,
    limits=@ev.EvidenceLimits::new(30),
    assumptions=[],
    result=status,
    receipt_digest=rcpt_c,
  )
}

///|
fn mk_key_input(
  obligation : String,
  method_name? : String = "moon-test",
  spec_digest? : String = spec_a,
  closure? : String = cl_a,
  toolchain? : String = tc_pinned,
  flags? : Array[String] = [],
  policy? : String = default_exec_policy,
) -> @agentic_cache.CacheKeyInput {
  {
    obligation,
    method_name,
    specification_digest: spec_digest,
    closure_digest: closure,
    toolchain_digest: toolchain,
    flags,
    execution_policy: policy,
  }
}

///|
test "P0-04: cache key binds method, specification_digest, execution_policy, closure, toolchain, and flags" {
  let k1 = @agentic_cache.compute_cache_key(
    mk_key_input("tests:auth", flags=["--frozen", "--target", "wasm"]),
  )
  let k2 = @agentic_cache.compute_cache_key(
    mk_key_input("tests:auth", flags=["--frozen", "--target", "wasm"]),
  )
  let k_diff_method = @agentic_cache.compute_cache_key(
    mk_key_input(
      "tests:auth",
      method_name="moon-check",
      flags=["--frozen", "--target", "wasm"],
    ),
  )
  let k_diff_spec = @agentic_cache.compute_cache_key(
    mk_key_input(
      "tests:auth",
      spec_digest=spec_b,
      flags=["--frozen", "--target", "wasm"],
    ),
  )
  let k_diff_policy = @agentic_cache.compute_cache_key(
    mk_key_input(
      "tests:auth",
      policy="bwrap-unshare-net:overlay-src:solvers=none:C:UTC",
      flags=["--frozen", "--target", "wasm"],
    ),
  )
  let k_diff_closure = @agentic_cache.compute_cache_key(
    mk_key_input(
      "tests:auth",
      closure=cl_b,
      flags=["--frozen", "--target", "wasm"],
    ),
  )
  let k_diff_flags = @agentic_cache.compute_cache_key(
    mk_key_input("tests:auth", flags=["--frozen", "--target", "native"]),
  )
  assert_eq(k1, k2)
  assert_true(k1.has_prefix("sha256:"))
  assert_not_eq(k1, k_diff_method)
  assert_not_eq(k1, k_diff_spec)
  assert_not_eq(k1, k_diff_policy)
  assert_not_eq(k1, k_diff_closure)
  assert_not_eq(k1, k_diff_flags)
}

///|
test "P0-08: rejects empty trusted writers, weak writer keys, and sample rate below 1 percent" {
  let empty_reg = @agentic_cache.TrustedWriterRegistry::new()
  assert_true(
    @agentic_cache.EvidenceCache::new(writers=empty_reg, sample_rate_bps=100)
    is Err(@agentic_cache.EmptyTrustedWriters),
  )
  // Weak (< 32 byte) writer key rejected
  assert_true(
    empty_reg.register_checked("w1", @utf8.encode("too-short"))
    is Err(@agentic_cache.WeakWriterKey(writer_id="w1", length=9)),
  )
  let reg = @agentic_cache.TrustedWriterRegistry::new()
  assert_eq(reg.register_checked("w1", mk_secret("writer-1")), Ok(()))
  assert_true(
    @agentic_cache.EvidenceCache::new(writers=reg, sample_rate_bps=99)
    is Err(@agentic_cache.InvalidSampleRateBps(99)),
  )
  assert_true(
    @agentic_cache.EvidenceCache::new(writers=reg, sample_rate_bps=10001)
    is Err(@agentic_cache.InvalidSampleRateBps(10001)),
  )
  assert_true(
    @agentic_cache.EvidenceCache::new(writers=reg, sample_rate_bps=100) is Ok(_),
  )
}

///|
test "trusted writer enforcement rejects untrusted, forged, and revoked writers" {
  let reg = @agentic_cache.TrustedWriterRegistry::new()
  let secret = mk_secret("trusted-worker-secret-01")
  assert_eq(reg.register_checked("sandbox-worker-1", secret), Ok(()))
  let cache = match @agentic_cache.EvidenceCache::new(writers=reg) {
    Ok(c) => c
    Err(_) => abort("unexpected cache init error")
  }
  let rec = mk_record("tests:auth", @ev.Passed)
  let ki = mk_key_input("tests:auth")
  let key = @agentic_cache.compute_cache_key(ki)

  assert_eq(
    cache.store(
      writer_id="rogue-agent",
      writer_sig="deadbeef",
      cache_key=key,
      record=rec,
    ),
    Err(@agentic_cache.UntrustedWriter("rogue-agent")),
  )
  assert_eq(
    cache.store(
      writer_id="sandbox-worker-1",
      writer_sig="0000000000000000",
      cache_key=key,
      record=rec,
    ),
    Err(@agentic_cache.InvalidWriterSignature("sandbox-worker-1")),
  )
  assert_eq(cache.cached_count(), 0)

  let sig = @agentic_cache.sign_cache_write(
    "sandbox-worker-1",
    secret,
    key,
    rec.evidence_id(),
  )
  assert_eq(
    cache.store(
      writer_id="sandbox-worker-1",
      writer_sig=sig,
      cache_key=key,
      record=rec,
    ),
    Ok(@agentic_cache.Cached(key)),
  )
  assert_eq(cache.cached_count(), 1)

  // Revoking writer evicts entry on read
  reg.revoke("sandbox-worker-1")
  assert_eq(
    cache.lookup(key_input=ki, rerun_fresh=fn() { rec }),
    Ok(@agentic_cache.Miss),
  )
  assert_eq(cache.cached_count(), 0)
}

///|
test "refuses to serve timeout, tool-error, cancelled, unknown, unsupported, or flaky-quarantined entries" {
  let reg = @agentic_cache.TrustedWriterRegistry::new()
  let secret = mk_secret("worker-secret-02")
  assert_eq(reg.register_checked("worker-1", secret), Ok(()))
  let cache = match @agentic_cache.EvidenceCache::new(writers=reg) {
    Ok(c) => c
    Err(_) => abort("unexpected error")
  }

  for bad in [
    @ev.Timeout,
    @ev.ToolError,
    @ev.Cancelled,
    @ev.Unknown,
    @ev.Unsupported,
  ] {
    let ob = "tests:" + bad.as_str()
    let rec = mk_record(ob, bad)
    let ki = mk_key_input(ob)
    let key = @agentic_cache.compute_cache_key(ki)
    let sig = @agentic_cache.sign_cache_write(
      "worker-1",
      secret,
      key,
      rec.evidence_id(),
    )
    assert_eq(
      cache.store(writer_id="worker-1", writer_sig=sig, cache_key=key, record=rec),
      Ok(@agentic_cache.RecordedAuditOnlyNonServable(cache_key=key, status=bad)),
    )
    assert_eq(
      cache.lookup(key_input=ki, rerun_fresh=fn() { rec }),
      Ok(@agentic_cache.Miss),
    )
  }
  assert_eq(cache.cached_count(), 0)
  assert_eq(cache.audit_log().length(), 5)

  let rec_ok = mk_record("tests:flaky", @ev.Passed)
  let ki_flaky = mk_key_input("tests:flaky")
  let key_flaky = @agentic_cache.compute_cache_key(ki_flaky)
  let sig_flaky = @agentic_cache.sign_cache_write(
    "worker-1",
    secret,
    key_flaky,
    rec_ok.evidence_id(),
  )
  assert_true(
    cache.store(
      writer_id="worker-1",
      writer_sig=sig_flaky,
      cache_key=key_flaky,
      record=rec_ok,
    )
    is Ok(@agentic_cache.Cached(_)),
  )
  cache.quarantine("tests:flaky", "non-deterministic timer")
  assert_eq(cache.is_quarantined("tests:flaky"), true)
  assert_eq(cache.cached_count(), 0)
  assert_eq(
    cache.lookup(key_input=ki_flaky, rerun_fresh=fn() { rec_ok }),
    Ok(@agentic_cache.BypassedQuarantined("tests:flaky")),
  )
}

///|
test "mandatory >=1% seeded sampling and 100% test mode with fail-closed CacheDriftError" {
  let reg = @agentic_cache.TrustedWriterRegistry::new()
  let secret = mk_secret("worker-secret-03")
  assert_eq(reg.register_checked("worker-1", secret), Ok(()))

  let c1 = match
    @agentic_cache.EvidenceCache::new(
      writers=reg,
      sample_rate_bps=100,
      seed=20261128L,
    ) {
    Ok(c) => c
    Err(_) => abort("unexpected")
  }
  let rec = mk_record("tests:ledger", @ev.Passed)
  let ki = mk_key_input("tests:ledger")
  let key = @agentic_cache.compute_cache_key(ki)
  let sig = @agentic_cache.sign_cache_write(
    "worker-1",
    secret,
    key,
    rec.evidence_id(),
  )
  assert_true(
    c1.store(writer_id="worker-1", writer_sig=sig, cache_key=key, record=rec)
    is Ok(@agentic_cache.Cached(_)),
  )
  for _i = 0; _i < 1000; _i = _i + 1 {
    assert_true(c1.lookup(key_input=ki, rerun_fresh=fn() { rec }) is Ok(_))
  }
  assert_eq(c1.hits(), 1000)
  assert_true(c1.sampled_reruns() >= 1)
  assert_eq(c1.drift_count(), 0)

  let c100 = match
    @agentic_cache.EvidenceCache::new(
      writers=reg,
      sample_rate_bps=@agentic_cache.FULL_SAMPLE_RATE_BPS,
      seed=1L,
    ) {
    Ok(c) => c
    Err(_) => abort("unexpected")
  }
  assert_true(
    c100.store(writer_id="worker-1", writer_sig=sig, cache_key=key, record=rec)
    is Ok(@agentic_cache.Cached(_)),
  )
  for _i = 0; _i < 20; _i = _i + 1 {
    assert_eq(
      c100.lookup(key_input=ki, rerun_fresh=fn() { rec }),
      Ok(@agentic_cache.SampledHitVerified(cached=rec, fresh=rec)),
    )
  }
  let drifted = mk_record("tests:ledger", @ev.Failed)
  assert_eq(
    c100.lookup(key_input=ki, rerun_fresh=fn() { drifted }),
    Err(
      @agentic_cache.CacheDriftError(
        cache_key=key,
        obligation="tests:ledger",
        cached_status=@ev.Passed,
        fresh_status=@ev.Failed,
      ),
    ),
  )
  assert_eq(c100.drift_count(), 1)
  assert_eq(c100.cached_count(), 0)
}

///|
test "P0-04: cache reuse emits exact provenance, never rebinds across method/spec, and falls back when unavailable" {
  let reg = @agentic_cache.TrustedWriterRegistry::new()
  let secret = mk_secret("worker-secret-04")
  assert_eq(reg.register_checked("worker-1", secret), Ok(()))
  let cache = match
    @agentic_cache.EvidenceCache::new(
      writers=reg,
      sample_rate_bps=10000,
      seed=7L,
    ) {
    Ok(c) => c
    Err(_) => abort("unexpected")
  }
  let ki = mk_key_input("tests:auth", flags=["--frozen"])
  let rec_a = mk_record("tests:auth", @ev.Passed, candidate="cand:A")
  let r1 = cache.lookup_or_run(
    writer_id="worker-1",
    writer_secret=secret,
    key_input=ki,
    candidate="cand:A",
    definitions=["def:packages/auth/fn/verify"],
    run_fresh=fn() { rec_a },
  )
  assert_true(r1 is Ok((@agentic_cache.Miss, _)))

  // Second run for cand:B gets a cache hit with explicit cache-provenance assumptions!
  let rec_b_fresh = mk_record("tests:auth", @ev.Passed, candidate="cand:B")
  let r2 = cache.lookup_or_run(
    writer_id="worker-1",
    writer_secret=secret,
    key_input=ki,
    candidate="cand:B",
    definitions=["def:packages/auth/fn/verify"],
    run_fresh=fn() { rec_b_fresh },
  )
  match r2 {
    Ok((@agentic_cache.SampledHitVerified(..), scoped)) => {
      assert_eq(scoped.subject().candidate(), "cand:B")
      assert_eq(scoped.is_cache_derived(), true)
      assert_eq(scoped.validate_schema_v1(), Ok(()))
      assert_eq(@ev.verify_subject_binding(scoped, "cand:B", cl_a), Ok(()))
      assert_true(@ev.verify_subject_binding(scoped, "cand:A", cl_a) is Err(_))
    }
    _ => abort("expected SampledHitVerified")
  }

  // Querying same obligation with different method (moon-check) or spec_digest (spec_b) MUST MISS!
  let ki_check = mk_key_input(
    "tests:auth",
    method_name="moon-check",
    flags=["--frozen"],
  )
  assert_eq(
    cache.lookup(key_input=ki_check, rerun_fresh=fn() { rec_a }),
    Ok(@agentic_cache.Miss),
  )
  let ki_spec_b = mk_key_input(
    "tests:auth",
    spec_digest=spec_b,
    flags=["--frozen"],
  )
  assert_eq(
    cache.lookup(key_input=ki_spec_b, rerun_fresh=fn() { rec_a }),
    Ok(@agentic_cache.Miss),
  )

  // Sec 22: Cache unavailable -> falls back cleanly to fresh run
  cache.set_unavailable(true)
  let r3 = cache.lookup_or_run(
    writer_id="worker-1",
    writer_secret=secret,
    key_input=ki,
    candidate="cand:C",
    definitions=["def:packages/auth/fn/verify"],
    run_fresh=fn() { mk_record("tests:auth", @ev.Passed, candidate="cand:C") },
  )
  assert_true(r3 is Ok((@agentic_cache.FreshDueToCacheUnavailable(_), _)))
}

///|
test "byte-for-byte parity with Python sandbox_runner on moonbit-cache-key/2, cache provenance derivation, and 1% sampling" {
  let b64 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let ki = mk_key_input(
    "tests:auth",
    method_name="moon-test",
    spec_digest="spec:sha256:" + b64,
    closure=cl_a,
    toolchain=tc_pinned,
    flags=["--frozen"],
    policy=default_exec_policy,
  )
  let ck = @agentic_cache.compute_cache_key(ki)
  assert_eq(
    ck,
    "sha256:0799cdc0a19e93eaf35f2fd87eb7ccf5b565d6dbaaa666dab4e8dcd72cc9686b",
  )
  let rec = @ev.EvidenceRecord::create(
    subject=@ev.EvidenceSubject::new("cand:parity-01", cl_a, [
      "def:packages/auth/fn/verify",
      "def:packages/auth/fn/parse",
    ]),
    claim=@ev.EvidenceClaim::new("tests:auth", "spec:sha256:" + b64),
    method_name="moon-test",
    toolchain_digest=tc_pinned,
    limits=@ev.EvidenceLimits::new(30),
    assumptions=["sandbox:bwrap-unshare-net"],
    result=@ev.Passed,
    receipt_digest=rcpt_c,
  )
  let derived = match
    rec.scope_for_cache_reuse(
      "cand:parity-02",
      ["def:packages/auth/fn/verify"],
      cache_key=ck,
      expected_method="moon-test",
      expected_obligation="tests:auth",
      expected_spec_digest="spec:sha256:" + b64,
      expected_closure_digest=cl_a,
      expected_toolchain_digest=tc_pinned,
      sampled_verified=true,
    ) {
    Ok(r) => r
    Err(_) => abort("expected valid cache provenance derivation")
  }
  assert_eq(
    derived.evidence_id(),
    "ev:sha256:f783a5c54876381c96ba8a8cb8cdbf0d0f0d50472bd9dc21c5d12352015822be",
  )
  assert_eq(
    derived.receipt_digest(),
    "sha256:86338f953cb5f452f723538f686159f969d0e44464d737930ab39db16d5e9dcb",
  )
  assert_eq(derived.is_cache_derived(), true)
  assert_eq(derived.validate_schema_v1(), Ok(()))

  // Method/spec mismatch during cache reuse MUST fail closed!
  assert_true(
    rec.scope_for_cache_reuse(
      "cand:parity-02",
      ["def:packages/auth/fn/verify"],
      cache_key=ck,
      expected_method="moon-check",
      expected_obligation="tests:auth",
      expected_spec_digest="spec:sha256:" + b64,
      expected_closure_digest=cl_a,
      expected_toolchain_digest=tc_pinned,
    )
    is Err(@ev.CacheReuseMismatch(field="method", ..)),
  )

  let sampled : Array[Int] = []
  for i = 1; i <= 500; i = i + 1 {
    if @agentic_cache.should_sample_hit(20261128L, i, ck, 100) {
      sampled.push(i)
    }
  }
  assert_eq(sampled, [17, 201, 215, 294, 312, 389, 456])
}
