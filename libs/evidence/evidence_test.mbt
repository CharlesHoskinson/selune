///|
fn repeat_byte(b : Byte, n : Int) -> Bytes {
  let arr : FixedArray[Byte] = FixedArray::make(n, b)
  @agentic_evidence.fixed_to_bytes(arr)
}

///|
test "sha256 utf8 standard vectors" {
  assert_eq(
    @agentic_evidence.sha256_utf8_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    @agentic_evidence.sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
test "rfc 4231 hmac-sha256 vectors including 131-byte long keys" {
  // Case 1: key = 0x0b * 20, data = "Hi There"
  assert_eq(
    @agentic_evidence.hmac_sha256_hex(
      repeat_byte(b'\x0b', 20),
      @utf8.encode("Hi There"),
    ),
    "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7",
  )
  // Case 2: key = "Jefe", data = "what do ya want for nothing?"
  assert_eq(
    @agentic_evidence.hmac_sha256_hex(
      @utf8.encode("Jefe"),
      @utf8.encode("what do ya want for nothing?"),
    ),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
  // Case 6 (long key > 64 bytes!): key = 0xaa * 131
  assert_eq(
    @agentic_evidence.hmac_sha256_hex(
      repeat_byte(b'\xaa', 131),
      @utf8.encode("Test Using Larger Than Block-Size Key - Hash Key First"),
    ),
    "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54",
  )
  // Case 7 (long key > 64 bytes + long data): key = 0xaa * 131
  assert_eq(
    @agentic_evidence.hmac_sha256_hex(
      repeat_byte(b'\xaa', 131),
      @utf8.encode(
        "This is a test using a larger than block-size key and a larger than block-size data. The key needs to be hashed before being used by the HMAC algorithm.",
      ),
    ),
    "9b09ffa71b942fcb27635fbcd5b0e944bfdc63644f0713938a7f51535c3a35e2",
  )
}

///|
test "base64 encode and decode roundtrip" {
  for s in [
    "", "f", "fo", "foo", "foob", "fooba", "foobar", "moonbit-evidence/1",
  ] {
    let b = @utf8.encode(s)
    let enc = @agentic_evidence.base64_encode(b)
    let dec = @agentic_evidence.base64_decode(enc)
    assert_eq(dec, Ok(b))
  }
  assert_eq(@agentic_evidence.base64_encode(@utf8.encode("foobar")), "Zm9vYmFy")
}

///|
test "all 10 evidence statuses roundtrip and reject unknown" {
  let statuses = @agentic_evidence.all_statuses()
  assert_eq(statuses.length(), 10)
  for st in statuses {
    let parsed = @agentic_evidence.EvidenceStatus::parse(st.as_str())
    assert_eq(parsed, Ok(st))
  }
  assert_eq(
    @agentic_evidence.EvidenceStatus::parse("almost-passed"),
    Err(@agentic_evidence.InvalidStatus("almost-passed")),
  )
  // Non-servable cache statuses
  assert_eq(@agentic_evidence.Timeout.is_cache_servable(), false)
  assert_eq(@agentic_evidence.ToolError.is_cache_servable(), false)
  assert_eq(@agentic_evidence.Cancelled.is_cache_servable(), false)
  assert_eq(@agentic_evidence.Unknown.is_cache_servable(), false)
  assert_eq(@agentic_evidence.Unsupported.is_cache_servable(), false)
  // Servable deterministic verdicts
  assert_eq(@agentic_evidence.Proved.is_cache_servable(), true)
  assert_eq(@agentic_evidence.Passed.is_cache_servable(), true)
  assert_eq(@agentic_evidence.Failed.is_cache_servable(), true)
  assert_eq(@agentic_evidence.Disproved.is_cache_servable(), true)
  assert_eq(@agentic_evidence.Counterexample.is_cache_servable(), true)
}

///|
test "no-upgrade invariant rejects every status strengthening" {
  let forbidden : Array[
    (@agentic_evidence.EvidenceStatus, @agentic_evidence.EvidenceStatus),
  ] = [
    (@agentic_evidence.Timeout, @agentic_evidence.Passed),
    (@agentic_evidence.Timeout, @agentic_evidence.Proved),
    (@agentic_evidence.Passed, @agentic_evidence.Proved),
    (@agentic_evidence.Failed, @agentic_evidence.Passed),
    (@agentic_evidence.Failed, @agentic_evidence.Proved),
    (@agentic_evidence.Failed, @agentic_evidence.Unknown),
    (@agentic_evidence.Disproved, @agentic_evidence.Failed),
    (@agentic_evidence.Disproved, @agentic_evidence.Passed),
    (@agentic_evidence.Disproved, @agentic_evidence.Proved),
    (@agentic_evidence.Counterexample, @agentic_evidence.Failed),
    (@agentic_evidence.Counterexample, @agentic_evidence.Passed),
    (@agentic_evidence.Counterexample, @agentic_evidence.Proved),
    (@agentic_evidence.Unknown, @agentic_evidence.Passed),
    (@agentic_evidence.Unknown, @agentic_evidence.Proved),
    (@agentic_evidence.Unsupported, @agentic_evidence.Passed),
    (@agentic_evidence.Unsupported, @agentic_evidence.Proved),
    (@agentic_evidence.Cancelled, @agentic_evidence.Passed),
    (@agentic_evidence.Cancelled, @agentic_evidence.Proved),
    (@agentic_evidence.ToolError, @agentic_evidence.Passed),
    (@agentic_evidence.ToolError, @agentic_evidence.Proved),
  ]
  for pair in forbidden {
    let (from, to) = pair
    assert_eq(
      @agentic_evidence.verify_no_upgrade(from, to),
      Err(@agentic_evidence.StatusUpgradeForbidden(from~, to~)),
    )
  }
  // Identity is always allowed
  for st in @agentic_evidence.all_statuses() {
    assert_eq(@agentic_evidence.verify_no_upgrade(st, st), Ok(()))
  }
}

///|
test "policy requirement never accepts weak or non-verdict status" {
  assert_eq(
    @agentic_evidence.RequireProved.is_satisfied_by(@agentic_evidence.Proved),
    true,
  )
  assert_eq(
    @agentic_evidence.RequireProved.is_satisfied_by(@agentic_evidence.Passed),
    false,
  )
  assert_eq(
    @agentic_evidence.RequireProved.is_satisfied_by(@agentic_evidence.Timeout),
    false,
  )
  assert_eq(
    @agentic_evidence.RequirePassedOrProved.is_satisfied_by(
      @agentic_evidence.Proved,
    ),
    true,
  )
  assert_eq(
    @agentic_evidence.RequirePassedOrProved.is_satisfied_by(
      @agentic_evidence.Passed,
    ),
    true,
  )
  for bad in [
    @agentic_evidence.Failed,
    @agentic_evidence.Disproved,
    @agentic_evidence.Counterexample,
    @agentic_evidence.Timeout,
    @agentic_evidence.Unknown,
    @agentic_evidence.Unsupported,
    @agentic_evidence.Cancelled,
    @agentic_evidence.ToolError,
  ] {
    assert_eq(
      @agentic_evidence.RequirePassedOrProved.is_satisfied_by(bad),
      false,
    )
    assert_eq(@agentic_evidence.RequirePassed.is_satisfied_by(bad), false)
    assert_eq(@agentic_evidence.RequireProved.is_satisfied_by(bad), false)
  }
}

///|
test "evidence record immutability, no-upgrade API, scoping, and rollback supersede" {
  let rec = @agentic_evidence.EvidenceRecord::create(
    subject=@agentic_evidence.EvidenceSubject::new("cand:abc", "cl:sha256:111", [
      "def:auth/fn/verify",
      "def:auth/fn/parse",
    ]),
    claim=@agentic_evidence.EvidenceClaim::new("tests:auth", "spec:sha256:222"),
    method_name="moon-test",
    toolchain_digest="tc:sha256:333",
    limits=@agentic_evidence.EvidenceLimits::new(30),
    assumptions=[],
    result=@agentic_evidence.Timeout,
    receipt_digest="rcpt:sha256:444",
  )
  assert_eq(rec.verify_integrity(), Ok(()))
  // Definitions sorted deterministically
  assert_eq(rec.subject().definitions(), [
    "def:auth/fn/parse",
    "def:auth/fn/verify",
  ])
  // Attempting to upgrade Timeout -> Passed fails at API level!
  assert_eq(
    rec.derive_with_status(@agentic_evidence.Passed, "try-upgrade"),
    Err(
      @agentic_evidence.StatusUpgradeForbidden(
        from=@agentic_evidence.Timeout,
        to=@agentic_evidence.Passed,
      ),
    ),
  )
  // Policy rejects Timeout
  assert_eq(
    @agentic_evidence.evaluate_policy(
      rec,
      @agentic_evidence.RequirePassedOrProved,
      "cand:abc",
      "cl:sha256:111",
    ),
    Ok(false),
  )
  // Wrong candidate or closure is rejected
  assert_eq(
    @agentic_evidence.evaluate_policy(
      rec,
      @agentic_evidence.RequirePassedOrProved,
      "cand:other",
      "cl:sha256:111",
    ),
    Err(
      @agentic_evidence.SubjectCandidateMismatch(
        expected="cand:other",
        actual="cand:abc",
      ),
    ),
  )
  assert_eq(
    @agentic_evidence.evaluate_policy(
      rec,
      @agentic_evidence.RequirePassedOrProved,
      "cand:abc",
      "cl:sha256:999",
    ),
    Err(
      @agentic_evidence.SubjectClosureMismatch(
        expected="cl:sha256:999",
        actual="cl:sha256:111",
      ),
    ),
  )

  // Rollback via supersede never deletes original record
  let ledger = @agentic_evidence.EvidenceLedger::new()
  assert_eq(ledger.append(rec), Ok(()))
  assert_eq(ledger.total_count(), 1)
  assert_eq(ledger.is_superseded(rec.evidence_id()), false)
  assert_eq(ledger.active_for_subject("cand:abc", "cl:sha256:111").length(), 1)

  let sres = ledger.supersede(
    rec.evidence_id(),
    superseded_by="rev:revert-001",
    reason="rolled back failing release",
  )
  assert_true(sres is Ok(_))
  assert_eq(ledger.total_count(), 1) // Never deleted!
  assert_eq(ledger.get(rec.evidence_id()), Some(rec))
  assert_eq(ledger.is_superseded(rec.evidence_id()), true)
  assert_eq(ledger.active_for_subject("cand:abc", "cl:sha256:111").length(), 0)
  assert_eq(ledger.all_for_candidate("cand:abc").length(), 1)
}

///|
test "dsse in-toto slsa attestation sign, verify, and tamper detection" {
  let rec = @agentic_evidence.EvidenceRecord::create(
    subject=@agentic_evidence.EvidenceSubject::new("cand:1", "cl:sha256:aaa", [
      "def:auth/fn/verify",
    ]),
    claim=@agentic_evidence.EvidenceClaim::new("tests:auth", "spec:sha256:111"),
    method_name="moon-test",
    toolchain_digest="tc:sha256:222",
    limits=@agentic_evidence.EvidenceLimits::new(30),
    assumptions=[],
    result=@agentic_evidence.Passed,
    receipt_digest="rcpt:sha256:333",
  )
  let (keyid, key) = @agentic_evidence.derive_local_signing_key("test-seed-m3")
  let env = @agentic_evidence.sign_intoto_slsa(rec, key, keyid, ["--frozen"])
  let verified = @agentic_evidence.verify_intoto_slsa(env, key)
  assert_true(verified is Ok(_))

  // Wrong key fails
  let (_, wrong_key) = @agentic_evidence.derive_local_signing_key("other-seed")
  assert_true(@agentic_evidence.verify_intoto_slsa(env, wrong_key) is Err(_))

  // Tampered payload fails
  let tampered : @agentic_evidence.DsseEnvelope = {
    payload_type: env.payload_type,
    payload: @agentic_evidence.base64_encode(
      @utf8.encode("{\"tampered\":true}"),
    ),
    signatures: env.signatures,
  }
  assert_true(@agentic_evidence.verify_intoto_slsa(tampered, key) is Err(_))
}

///|
test "sarif v2.1.0 exporter emits valid structure for pass, fail, and timeout" {
  let rec_fail = @agentic_evidence.EvidenceRecord::create(
    subject=@agentic_evidence.EvidenceSubject::new("cand:2", "cl:sha256:bbb", [
      "def:ledger/fn/post",
    ]),
    claim=@agentic_evidence.EvidenceClaim::new("check:ledger", "spec:sha256:000"),
    method_name="moon-check",
    toolchain_digest="tc:sha256:222",
    limits=@agentic_evidence.EvidenceLimits::new(60),
    assumptions=[],
    result=@agentic_evidence.Failed,
    receipt_digest="rcpt:sha256:555",
  )
  let sarif = @agentic_evidence.export_sarif_v2_1_0(rec_fail, [
    @agentic_evidence.Diagnostic::new(
      rule_id="E4001",
      level=@agentic_evidence.Error,
      message="type mismatch",
      file_uri="packages/ledger/ledger.mbt",
      start_line=42,
      start_column=7,
      end_line=Some(42),
      end_column=Some(21),
    ),
  ])
  assert_true(sarif.contains("\"version\":\"2.1.0\""))
  assert_true(sarif.contains("\"executionSuccessful\":false"))
  assert_true(sarif.contains("\"ruleId\":\"E4001\""))
  assert_true(sarif.contains("packages/ledger/ledger.mbt"))

  let rec_to = @agentic_evidence.EvidenceRecord::create(
    subject=@agentic_evidence.EvidenceSubject::new("cand:3", "cl:sha256:ccc", []),
    claim=@agentic_evidence.EvidenceClaim::new("tests:slow", "spec:sha256:000"),
    method_name="moon-test",
    toolchain_digest="tc:sha256:222",
    limits=@agentic_evidence.EvidenceLimits::new(5),
    assumptions=[],
    result=@agentic_evidence.Timeout,
    receipt_digest="rcpt:sha256:666",
  )
  let sarif_to = @agentic_evidence.export_sarif_v2_1_0(rec_to, [])
  assert_true(sarif_to.contains("moonbit.evidence.timeout"))
  assert_true(sarif_to.contains("\"executionSuccessful\":false"))
}

///|
test "byte-for-byte parity with Python sandbox_runner on EvidenceId, keyid, and DSSE PAE signature" {
  let a64 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let b64 = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let c64 = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let rec = @agentic_evidence.EvidenceRecord::create(
    subject=@agentic_evidence.EvidenceSubject::new("cand:parity-01", "cl:sha256:" + a64, [
      "def:packages/auth/fn/verify",
      "def:packages/auth/fn/parse",
    ]),
    claim=@agentic_evidence.EvidenceClaim::new("tests:auth", "spec:sha256:" + b64),
    method_name="moon-test",
    toolchain_digest="tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb",
    limits=@agentic_evidence.EvidenceLimits::new(30),
    assumptions=["sandbox:bwrap-unshare-net"],
    result=@agentic_evidence.Passed,
    receipt_digest="sha256:" + c64,
  )
  assert_eq(
    rec.evidence_id(),
    "ev:sha256:2b7e4b60bce6813b1e5f0cfed99c1b6ac3ec1b441b5243f988cc28197b1a5ea7",
  )
  let (keyid, key) = @agentic_evidence.derive_local_signing_key("parity-seed-v1")
  assert_eq(keyid, "hmac-sha256:local:b1ad7a64e79c26f4")
  let env = @agentic_evidence.sign_intoto_slsa(rec, key, keyid, ["--frozen"])
  assert_eq(
    env.signatures[0].sig,
    "ZNT3Ku7tnDBPRyZdH2idBYxY36efA6wETKGClx+cqbY=",
  )
  assert_true(@agentic_evidence.verify_intoto_slsa(env, key) is Ok(_))
}
