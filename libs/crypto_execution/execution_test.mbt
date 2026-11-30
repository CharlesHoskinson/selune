///|
/// Blackbox acceptance tests exercising `libs/crypto_execution` strictly through
/// its public API (`SCR-024`..`SCR-034`, `SCR-038`).

///|
fn default_suites() -> Array[@agentic_crypto_execution.SuiteActivation] {
  [
    { suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L },
    { suite: @ct.CryptoSuite::Sha256, activation_height: 1L },
    { suite: @ct.CryptoSuite::FrostEd25519, activation_height: 100L },
  ]
}

///|
fn make_ctx(
  profile_id : String,
  parent_root : @ct.Digest32,
  block_height : Int64,
  block_gas_cap : Int64,
) -> @agentic_crypto_execution.PrecheckContext {
  {
    profile_id,
    verifier_id: "verifier-v030",
    parent_root,
    block_height,
    active_suites: default_suites(),
    max_tx_bytes: 4096,
    block_gas_cap,
  }
}

///|
fn default_limits() -> @agentic_crypto_execution.SchedulerLimits {
  @agentic_crypto_execution.SchedulerLimits::from_ceiling(
    @ct.ResourceCeiling::default_v030(),
    64,
    262144,
    32,
  )
}

///|
fn test_artifact() -> @ct.Digest32 {
  @agentic_crypto_execution.sha256_bytes(b"selune-v030-executor-artifact")
}

///|
/// SCR-024 + SCR-027 + SCR-028: Out-of-order completions on the exact 6-slot
/// Quint fixture (including absent-key create+delete & speculative rejection invalidation),
/// plus repeated identical transaction bytes in distinct slots.
test "SCR-024 SCR-027 SCR-028: out-of-order completions, absent-key create+delete, and repeated tx bytes" {
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L)
  let raws = @agentic_crypto_execution.quint_fixture_raw_txs(ctx)
  let checked = @agentic_crypto_execution.public_precheck_batch(raws, ctx).unwrap()
  let profile = @agentic_crypto_execution.QuintFixtureProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx, parent, checked,
  )
  assert_true(serial_ref.accepted)
  assert_eq(serial_ref.total_gas, 14L)
  assert_eq(serial_ref.receipts.length(), 6)

  let coord = @agentic_crypto_execution.Coordinator::new(
    1L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()

  // Dispatch all 6 slots and complete them in strictly REVERSE order (5 -> 0)
  let tickets : Array[@agentic_crypto_execution.WorkerTicket] = []
  for i = 0; i < 6; i = i + 1 {
    tickets.push(coord.dispatch_speculation(i, "peer-a").unwrap())
  }
  let mut idx = 5
  while idx >= 0 {
    let reply = coord.execute_worker(tickets[idx])
    let out = coord.deliver_reply(reply)
    assert_eq(
      out,
      @agentic_crypto_execution.CompletionOutcome::BufferedReady(
        slot=idx,
        reusable=true,
      ),
    )
    idx = idx - 1
  }

  // Slot 0: reused directly (parent x v0 matches staged x v0)
  let r0 = coord.advance_cursor()
  match r0 {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedReused(slot=0, receipt~) =>
      assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 0 reused")
  }

  // Slot 1: speculated MissingInput (gas 1) when x was absent; invalidated by slot 0!
  // Coordinator discards tentative error and evaluates inline -> Applied (gas 4).
  let r1 = coord.advance_cursor()
  match r1 {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=1,
      receipt~,
      reason=StaleVersionMismatch(key="x", expected=0L, actual=1L)
    ) => {
      assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
      assert_eq(receipt.gas_charged, 4L)
    }
    _ => fail("expected slot 1 stale-version fallback invalidating speculative MissingInput")
  }

  // Slot 2: deletes x (invalidated because slot 0 bumped x to v1)
  let r2 = coord.advance_cursor()
  match r2 {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=2,
      receipt~,
      reason=StaleVersionMismatch(key="x", expected=0L, actual=1L)
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 2 fallback")
  }

  // Slot 3 (SCR-027 ABSENT-KEY CREATE+DELETE): x is absent again in staged store,
  // YET its absence version is 2 != 0! Speculative attempt MUST be ineligible for reuse!
  let r3 = coord.advance_cursor()
  match r3 {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=3,
      receipt~,
      reason=StaleVersionMismatch(key="x", expected=0L, actual=2L)
    ) => {
      assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
      assert_eq(receipt.gas_charged, 2L)
    }
    _ => fail("expected slot 3 absence-version mismatch (0 vs 2) fallback")
  }

  // Slot 4: touches only z (independent!) -> MUST be reused directly!
  let r4 = coord.advance_cursor()
  match r4 {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedReused(slot=4, receipt~) => {
      assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
      assert_eq(receipt.gas_charged, 3L)
    }
    _ => fail("expected slot 4 independently reusable")
  }

  // Slot 5: speculated BadAuthorization when w was absent; invalidated by slot 3 writing w!
  let r5 = coord.advance_cursor()
  match r5 {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=5,
      receipt~,
      reason=StaleVersionMismatch(key="w", expected=0L, actual=1L)
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 5 fallback")
  }

  let block = coord.seal().unwrap()
  assert_eq(block.total_gas(), serial_ref.total_gas)
  assert_eq(block.state_root(), serial_ref.state_root)
  assert_eq(block.receipt_root(), serial_ref.receipt_root)
  assert_eq(block.receipts(), serial_ref.receipts)

  // Repeated identical transaction bytes across distinct slots (`SCR-024`)
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "ak0",
      }),
    ),
  ])
  let acct_ctx = make_ctx("account-v1", acct_parent.state_root(), 10L, 100L)
  let base_tx = @agentic_crypto_execution.make_account_raw_tx(
    "dup-bytes",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  // Exact same payload_bytes & signature in slot 0 and slot 1!
  let repeated_raws = [base_tx, { ..base_tx, slot: 1 }]
  let repeated_checked = @agentic_crypto_execution.public_precheck_batch(
    repeated_raws, acct_ctx,
  ).unwrap()
  assert_eq(
    repeated_checked[0].payload_digest(),
    repeated_checked[1].payload_digest(),
  )
  let acct_profile = @agentic_crypto_execution.AccountProfile::new()
  let rep_serial = @agentic_crypto_execution.serial_reference_fold(
    acct_profile, acct_ctx, acct_parent, repeated_checked,
  )
  let rep_spec = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(2),
    2L,
    acct_profile,
    acct_ctx,
    test_artifact(),
    acct_parent,
    repeated_checked,
    default_limits(),
  ).unwrap()
  assert_eq(
    @agentic_crypto_execution.compare_observables(
      rep_serial,
      rep_spec.observables,
    ),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )
  // Slot 0 applies nonce 0; identical slot 1 fails InvalidNonce after ordered fallback
  assert_eq(
    rep_spec.observables.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )
  assert_eq(
    rep_spec.observables.receipts[1].outcome,
    @agentic_crypto_execution.ProtocolOutcome::InvalidNonce,
  )
}

///|
/// SCR-025: Copying package-abstract handles type-checks, while runtime registries
/// enforce one-time consumption, authority, cancellation, and idempotent publication.
test "SCR-025: handle copying type-checks while runtime registries enforce authority and consumption" {
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L)
  let checked = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx),
    ctx,
  ).unwrap()
  // Copying CheckedTx type-checks
  let checked_copy = checked[0]
  assert_eq(checked_copy.tx_id(), checked[0].tx_id())

  let coord = @agentic_crypto_execution.Coordinator::new(
    10L,
    @agentic_crypto_execution.QuintFixtureProfile::new(),
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()

  // Copying WorkerTicket type-checks, but runtime live-ticket registry allows only one consumption
  let ticket = coord.dispatch_speculation(0, "peer-0").unwrap()
  let ticket_copy = ticket
  let reply1 = coord.execute_worker(ticket)
  let reply2 = coord.execute_worker(ticket_copy)
  assert_eq(
    coord.deliver_reply(reply1),
    @agentic_crypto_execution.CompletionOutcome::BufferedReady(
      slot=0,
      reusable=true,
    ),
  )
  assert_eq(
    coord.deliver_reply(reply2),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::UnknownOrConsumedTicket,
    ),
  )

  for _i = 0; _i < 6; _i = _i + 1 {
    let _ = coord.advance_cursor()
  }
  let block = coord.seal().unwrap()
  // Copying SealedBlock type-checks; second publication resolves idempotently without re-apply
  let block_copy = block
  let writer = @agentic_crypto_execution.BlockWriter::new(parent)
  let first = writer.publish(block)
  let second = writer.publish(block_copy)
  match first {
    @agentic_crypto_execution.PublishOutcome::Published(c1) =>
      assert_false(c1.is_idempotent_replay())
    _ => fail("expected first publish to succeed")
  }
  match second {
    @agentic_crypto_execution.PublishOutcome::Published(c2) =>
      assert_true(c2.is_idempotent_replay())
    _ => fail("expected copied sealed block to resolve idempotently")
  }
  assert_eq(writer.apply_count(), 1)

  // Cancelling a pending seal before commit causes runtime registry to reject it
  let writer2 = @agentic_crypto_execution.BlockWriter::new(parent)
  assert_true(writer2.cancel_pending_seal(block))
  assert_eq(
    writer2.publish(block_copy),
    @agentic_crypto_execution.PublishOutcome::Rejected(
      @ct.ProtocolErrorCode::StaleTicket,
    ),
  )
}

///|
/// SCR-026: Public precheck isolation, wrong profile/verifier/parent, suite
/// activation height crossing, earlier-slot key rotation, and serial routing for
/// incomplete state-dependent auth observations.
test "SCR-026: immutable prechecks, key rotation, suite activation crossing, and incomplete auth serial routing" {
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 500L,
        nonce: 0L,
        auth_key_id: "k-old",
      }),
    ),
  ])
  let ctx = make_ctx("account-v1", parent.state_root(), 10L, 100L)
  let good_raw = @agentic_crypto_execution.make_account_raw_tx(
    "t0",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "k-old",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  // Wrong profile, verifier, parent, suite activation height, and bad signature
  assert_eq(
    @agentic_crypto_execution.public_precheck(
      { ..good_raw, profile_id: "utxo-v1" },
      ctx,
    ),
    Err(
      @agentic_crypto_execution.PrecheckError::WrongProfile(
        expected="account-v1",
        actual="utxo-v1",
      ),
    ),
  )
  assert_eq(
    @agentic_crypto_execution.public_precheck(
      { ..good_raw, verifier_id: "bad-verifier" },
      ctx,
    ),
    Err(
      @agentic_crypto_execution.PrecheckError::WrongVerifier(
        expected="verifier-v030",
        actual="bad-verifier",
      ),
    ),
  )
  assert_eq(
    @agentic_crypto_execution.public_precheck(
      { ..good_raw, parent_root: @ct.Digest32::zero() },
      ctx,
    ),
    Err(@agentic_crypto_execution.PrecheckError::WrongParent),
  )
  // FrostEd25519 activates at height 100, block is at height 10 -> rejected!
  assert_eq(
    @agentic_crypto_execution.public_precheck(
      { ..good_raw, suite: @ct.CryptoSuite::FrostEd25519 },
      ctx,
    ),
    Err(
      @agentic_crypto_execution.PrecheckError::SuiteNotActive(
        suite=@ct.CryptoSuite::FrostEd25519,
        height=10L,
        activation_height=100L,
      ),
    ),
  )

  // Scenario A: Slot 0 rotates alice's key (k-old -> k-new), slot 1 transfers with k-old,
  // slot 2 raises Ed25519Pure min height above block height, slot 3 checks suite state,
  // slot 4 has state_dependent_auth WITHOUT complete auth observation -> forced serial!
  let r0 = @agentic_crypto_execution.make_account_raw_tx(
    "rot",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "k-old",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::RotateKey(
      account="alice",
      expected_nonce=0L,
      new_key_id="k-new",
      fee=1L,
      gas=3L,
    ),
  )
  let r1 = @agentic_crypto_execution.make_account_raw_tx(
    "stale-key-xfer",
    1,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "k-old",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=50L,
      expected_nonce=1L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  let r2 = @agentic_crypto_execution.make_account_raw_tx(
    "suite-bump",
    2,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "k-new",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::ActivateSuite(
      suite=@ct.CryptoSuite::Ed25519Pure,
      min_height=50L,
      gas=2L,
    ),
  )
  let r3 = @agentic_crypto_execution.make_account_raw_tx(
    "post-suite-bump",
    3,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "k-new",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=10L,
      expected_nonce=1L,
      fee=1L,
      step_gas_charges=[2L],
    ),
    include_suite_state_dep=true,
  )
  let r4 = @agentic_crypto_execution.make_account_raw_tx(
    "incomplete-auth-obs",
    4,
    ctx,
    @ct.CryptoSuite::Sha256,
    "alice",
    "k-new",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=25L,
      expected_nonce=1L,
      fee=1L,
      step_gas_charges=[2L],
    ),
    state_dependent_auth=true,
    include_auth_dep_keys=false,
  )
  let checked = @agentic_crypto_execution.public_precheck_batch(
    [r0, r1, r2, r3, r4],
    ctx,
  ).unwrap()
  let profile = @agentic_crypto_execution.AccountProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx, parent, checked,
  )
  let coord = @agentic_crypto_execution.Coordinator::new(
    20L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()

  // Speculate all 5 slots ahead of cursor against parent state
  for s = 0; s < 5; s = s + 1 {
    let t = coord.dispatch_speculation(s, "peer-0").unwrap()
    let rep = coord.execute_worker(t)
    let out = coord.deliver_reply(rep)
    if s == 4 {
      // Slot 4 lacks complete auth observation -> marked NOT reusable!
      assert_eq(
        out,
        @agentic_crypto_execution.CompletionOutcome::BufferedReady(
          slot=4,
          reusable=false,
        ),
      )
    } else {
      assert_eq(
        out,
        @agentic_crypto_execution.CompletionOutcome::BufferedReady(
          slot=s,
          reusable=true,
        ),
      )
    }
  }
  let _ = coord.advance_cursor() // slot 0 rotates key
  // Slot 1 must fall back inline and return BadAuthorization (rotated key!)
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=1,
      receipt~,
      ..
    ) =>
      assert_eq(
        receipt.outcome,
        @agentic_crypto_execution.ProtocolOutcome::BadAuthorization,
      )
    _ => fail("expected slot 1 inline fallback after key rotation")
  }
  let _ = coord.advance_cursor() // slot 2 raises Ed25519Pure activation height to 50
  // Slot 3 must fall back inline and fail BadAuthorization due to suite activation crossing
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=3,
      receipt~,
      ..
    ) =>
      assert_eq(
        receipt.outcome,
        @agentic_crypto_execution.ProtocolOutcome::BadAuthorization,
      )
    _ => fail("expected slot 3 inline fallback after suite activation height crossing")
  }
  // Slot 4 must fall back inline due to IneligibleIncompleteAuthObservation
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=4,
      receipt~,
      reason=IneligibleAttempt(IneligibleIncompleteAuthObservation)
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 4 forced serial fallback on incomplete auth observation")
  }
  let block = coord.seal().unwrap()
  assert_eq(block.state_root(), serial_ref.state_root)
  assert_eq(block.receipt_root(), serial_ref.receipt_root)
  assert_eq(block.total_gas(), serial_ref.total_gas)
}

///|
/// SCR-027: Blind write invalidation, undeclared output rejection, and serial
/// routing for range and rolling-root reads.
test "SCR-027: blind write version tracking, undeclared write rejection, and range/global serial routing" {
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    ("slot:a", b"v0"),
    ("slot:b", b"v0"),
  ])
  let ctx = make_ctx("account-v1", parent.state_root(), 10L, 100L)
  // Slot 0 writes slot:b; slot 1 blind-writes slot:b; slot 2 attempts undeclared write;
  // slot 3 does range read; slot 4 does rolling-root read.
  let r0 = @agentic_crypto_execution.make_account_raw_tx(
    "m0",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::MutateSlot(
      key="slot:b",
      create_value=Some(b"from_slot_0"),
      delete_key=false,
      expect_absent=false,
      blind_write=false,
      undeclared_target=None,
      gas=2L,
    ),
    state_dependent_auth=false,
  )
  let r1 = @agentic_crypto_execution.make_account_raw_tx(
    "m1-blind",
    1,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::MutateSlot(
      key="slot:b",
      create_value=Some(b"blind_overwrite"),
      delete_key=false,
      expect_absent=false,
      blind_write=true,
      undeclared_target=None,
      gas=2L,
    ),
    state_dependent_auth=false,
  )
  let r2 = @agentic_crypto_execution.make_account_raw_tx(
    "m2-undeclared",
    2,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::MutateSlot(
      key="slot:a",
      create_value=Some(b"ok"),
      delete_key=false,
      expect_absent=false,
      blind_write=false,
      undeclared_target=Some("slot:undeclared"),
      gas=2L,
    ),
    state_dependent_auth=false,
  )
  let r3 = @agentic_crypto_execution.make_account_raw_tx(
    "m3-range",
    3,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::GlobalAudit(
      prefix="slot:",
      use_rolling_root=false,
      gas=3L,
    ),
    state_dependent_auth=false,
  )
  let r4 = @agentic_crypto_execution.make_account_raw_tx(
    "m4-rolling-root",
    4,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::GlobalAudit(
      prefix="",
      use_rolling_root=true,
      gas=3L,
    ),
    state_dependent_auth=false,
  )
  let checked = @agentic_crypto_execution.public_precheck_batch(
    [r0, r1, r2, r3, r4],
    ctx,
  ).unwrap()
  let profile = @agentic_crypto_execution.AccountProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx, parent, checked,
  )
  let coord = @agentic_crypto_execution.Coordinator::new(
    27L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()

  // Range and rolling-root slots MUST be refused speculative dispatch (SerialOnlySlot)
  assert_eq(
    coord.dispatch_speculation(3, "peer-0"),
    Err(@agentic_crypto_execution.AdmissionDenial::SerialOnlySlot),
  )
  assert_eq(
    coord.dispatch_speculation(4, "peer-0"),
    Err(@agentic_crypto_execution.AdmissionDenial::SerialOnlySlot),
  )

  // Speculate slots 0, 1 (blind write), and 2 (undeclared write)
  for s = 0; s < 3; s = s + 1 {
    let t = coord.dispatch_speculation(s, "peer-0").unwrap()
    let _ = coord.deliver_reply(coord.execute_worker(t))
  }
  let _ = coord.advance_cursor() // slot 0 writes slot:b (v0 -> v1)
  // Slot 1 blind write MUST detect slot:b version change 0 -> 1 and fall back inline!
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=1,
      receipt~,
      reason=StaleVersionMismatch(key="slot:b", expected=0L, actual=1L)
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected blind write slot 1 invalidation on slot:b")
  }
  // Slot 2 undeclared write MUST be rejected with UndeclaredWrite & leave slot:undeclared absent
  let _ = coord.advance_cursor()
  assert_eq(
    coord.receipts()[2].outcome,
    @agentic_crypto_execution.ProtocolOutcome::UndeclaredWrite,
  )
  assert_eq(
    coord.receipts()[2].error_code,
    @ct.ProtocolErrorCode::BoundaryMismatch,
  )
  assert_false(coord.staged_store_snapshot().is_present("slot:undeclared"))
  // Slot 3 (range) and slot 4 (rolling root) run inline via serial path
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=3,
      receipt~,
      reason=NoReadyAttempt
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 3 serial inline evaluation")
  }
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=4,
      receipt~,
      reason=NoReadyAttempt
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 4 serial inline evaluation")
  }
  let block = coord.seal().unwrap()
  assert_eq(block.state_root(), serial_ref.state_root)
  assert_eq(block.receipt_root(), serial_ref.receipt_root)
}

///|
/// SCR-028 + SCR-030: Saturated worker pool (future slots + draining cancelled
/// jobs hold every permit) still allows head progress and inline fallback
/// invalidating a speculative rejection.
test "SCR-028 SCR-030: saturated pool admission limits, drain-on-cancel, and head progress via coordinator reserve" {
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L)
  let checked = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx),
    ctx,
  ).unwrap()
  let profile = @agentic_crypto_execution.QuintFixtureProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx, parent, checked,
  )

  // Tight limits matching crypto_concurrency.qnt (workerLimit=2, workLimit=5) + tight producer/peer/byte/snapshot caps
  let tight_limits : @agentic_crypto_execution.SchedulerLimits = {
    max_items: 2,
    max_bytes: 64,
    max_snapshots: 2,
    max_work_units: 5L,
    max_per_peer_items: 1,
    max_per_peer_bytes: 32,
    max_producer_queue: 5,
    coordinator_reserved_slots: 1,
    coordinator_reserved_work: 10L,
  }
  let coord = @agentic_crypto_execution.Coordinator::new(
    30L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    tight_limits,
  ).unwrap()

  // Producer queue limit: slot 5 >= cursor(0) + max_producer_queue(5) -> denied
  assert_eq(
    coord.dispatch_speculation(5, "peer-a"),
    Err(@agentic_crypto_execution.AdmissionDenial::ProducerQueueLimit),
  )

  // Dispatch slot 1 (work=3) on peer-a -> succeeds
  let t1 = coord.dispatch_speculation(1, "peer-a").unwrap()
  // Per-peer item limit: peer-a already holds 1 item -> denied
  assert_eq(
    coord.dispatch_speculation(2, "peer-a"),
    Err(@agentic_crypto_execution.AdmissionDenial::PerPeerItemLimit),
  )
  // Work unit limit: slot 4 (work=3) would push 3 + 3 = 6 > 5 -> denied even on peer-b!
  assert_eq(
    coord.dispatch_speculation(4, "peer-b"),
    Err(@agentic_crypto_execution.AdmissionDenial::WorkUnitLimit),
  )
  // Dispatch slot 2 (work=2) on peer-b -> succeeds; pool is now 100% SATURATED (2/2 items, 2/2 snapshots, 5/5 work)
  let t2 = coord.dispatch_speculation(2, "peer-b").unwrap()
  assert_eq(coord.reserved_items(), 2)
  assert_eq(coord.reserved_work(), 5L)
  assert_eq(
    coord.dispatch_speculation(0, "peer-c"),
    Err(@agentic_crypto_execution.AdmissionDenial::GlobalItemLimit),
  )

  // Cancel t2: its physical reservation MUST stay held in `draining` until confirmed quiescence!
  assert_true(coord.cancel_worker(t2))
  assert_eq(coord.draining_count(), 1)
  assert_eq(coord.reserved_items(), 2)
  assert_eq(coord.reserved_snapshots(), 2)
  assert_eq(coord.reserved_work(), 5L)
  // Still saturated because t2 is draining!
  assert_eq(
    coord.dispatch_speculation(3, "peer-c"),
    Err(@agentic_crypto_execution.AdmissionDenial::GlobalItemLimit),
  )

  // Complete slot 1 (tentative MissingInput against parent) -> stays in `ready`, pool STILL 100% saturated!
  let _ = coord.deliver_reply(coord.execute_worker(t1))
  assert_eq(coord.reserved_items(), 2)
  assert_true(coord.check_budget_invariants())

  // HEAD PROGRESS UNDER FULL SATURATION:
  // Coordinator advances slot 0 inline using reserved capacity, then invalidates slot 1's
  // tentative MissingInput and evaluates slot 1 inline -> Applied!
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=0,
      receipt~,
      reason=NoReadyAttempt
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 0 inline progress under saturated pool")
  }
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=1,
      receipt~,
      reason=StaleVersionMismatch(key="x", expected=0L, actual=1L)
    ) => {
      assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
      assert_eq(receipt.gas_charged, 4L)
    }
    _ => fail("expected slot 1 fallback under saturated pool")
  }
  // Confirm quiescence of t2 -> draining reservation finally released!
  assert_true(coord.confirm_worker_quiescence(t2))
  assert_eq(coord.draining_count(), 0)
  assert_eq(coord.reserved_items(), 0)
  assert_eq(coord.reserved_work(), 0L)

  // Finish remaining slots 2..5 and verify exact parity with serial reference
  for _i = 2; _i < 6; _i = _i + 1 {
    let _ = coord.advance_cursor()
    assert_true(coord.check_budget_invariants())
  }
  let block = coord.seal().unwrap()
  assert_eq(block.state_root(), serial_ref.state_root)
  assert_eq(block.receipt_root(), serial_ref.receipt_root)
  assert_eq(block.total_gas(), serial_ref.total_gas)

  // Also explicitly verify GlobalByteLimit, PerPeerByteLimit, and SnapshotLimit denials
  let byte_limits : @agentic_crypto_execution.SchedulerLimits = {
    max_items: 8,
    max_bytes: 16,
    max_snapshots: 8,
    max_work_units: 100L,
    max_per_peer_items: 8,
    max_per_peer_bytes: 16,
    max_producer_queue: 8,
    coordinator_reserved_slots: 1,
    coordinator_reserved_work: 100L,
  }
  let c_bytes = @agentic_crypto_execution.Coordinator::new(
    31L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    byte_limits,
  ).unwrap()
  let _ = c_bytes.dispatch_speculation(0, "p1").unwrap() // 12 bytes
  assert_eq(
    c_bytes.dispatch_speculation(1, "p2"),
    Err(@agentic_crypto_execution.AdmissionDenial::GlobalByteLimit),
  )

  let peer_byte_limits : @agentic_crypto_execution.SchedulerLimits = {
    ..byte_limits,
    max_bytes: 100,
    max_per_peer_bytes: 16,
  }
  let c_pbytes = @agentic_crypto_execution.Coordinator::new(
    32L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    peer_byte_limits,
  ).unwrap()
  let _ = c_pbytes.dispatch_speculation(0, "p1").unwrap()
  assert_eq(
    c_pbytes.dispatch_speculation(1, "p1"),
    Err(@agentic_crypto_execution.AdmissionDenial::PerPeerByteLimit),
  )

  let snap_limits : @agentic_crypto_execution.SchedulerLimits = {
    ..byte_limits,
    max_bytes: 1000,
    max_per_peer_bytes: 1000,
    max_snapshots: 1,
  }
  let c_snap = @agentic_crypto_execution.Coordinator::new(
    33L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    snap_limits,
  ).unwrap()
  let _ = c_snap.dispatch_speculation(0, "p1").unwrap()
  assert_eq(
    c_snap.dispatch_speculation(1, "p2"),
    Err(@agentic_crypto_execution.AdmissionDenial::SnapshotLimit),
  )
}

///|
/// SCR-029: Exact gas boundary (+/- 1), next VM charge crossing remaining block
/// allowance while fitting tx budget, durable parent preservation, and wall-clock
/// timeout operational fault separation.
test "SCR-029: exact gas boundary +/- 1, VM step over remaining block allowance, and wall-clock operational separation" {
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let profile = @agentic_crypto_execution.QuintFixtureProfile::new()

  // Exact boundary = 14 -> ACCEPTED & published
  let ctx_exact = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 14L)
  let checked_exact = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx_exact),
    ctx_exact,
  ).unwrap()
  let ref_exact = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx_exact, parent, checked_exact,
  )
  let res_exact = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(3),
    40L,
    profile,
    ctx_exact,
    test_artifact(),
    parent,
    checked_exact,
    default_limits(),
  ).unwrap()
  assert_true(ref_exact.accepted)
  assert_true(res_exact.published)
  assert_eq(res_exact.observables.total_gas, 14L)
  assert_eq(
    @agentic_crypto_execution.compare_observables(
      ref_exact,
      res_exact.observables,
    ),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )
  // Wall-clock timeouts were recorded strictly as operational events, never in receipts!
  assert_true(res_exact.operational_event_count > 0)

  // One unit above boundary (cap = 13, block requires 14) -> REJECTED at slot 5, durable parent preserved!
  let ctx_over = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 13L)
  let checked_over = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx_over),
    ctx_over,
  ).unwrap()
  let ref_over = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx_over, parent, checked_over,
  )
  let res_over = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(3),
    41L,
    profile,
    ctx_over,
    test_artifact(),
    parent,
    checked_over,
    default_limits(),
  ).unwrap()
  assert_false(ref_over.accepted)
  assert_false(res_over.published)
  assert_eq(ref_over.rejected_at_slot, Some(5))
  assert_eq(res_over.observables.state_root, parent.state_root())
  assert_eq(
    @agentic_crypto_execution.compare_observables(
      ref_over,
      res_over.observables,
    ),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )

  // Transaction whose next VM charge exceeds remaining block allowance (3)
  // while fitting its own tx_gas_limit (20)!
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 200L,
        nonce: 0L,
        auth_key_id: "ak0",
      }),
    ),
  ])
  let acct_ctx = make_ctx("account-v1", acct_parent.state_root(), 10L, 10L)
  // Slot 0 uses 2 + 5 = 7 gas (remaining block allowance = 3)
  let t0 = @agentic_crypto_execution.make_account_raw_tx(
    "g0",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[5L],
    ),
  )
  // Slot 1 has tx_gas_limit=20 and steps [2(base), 1, 4] -> total 7 fits tx_gas_limit(20),
  // but step index 2 (+4) crosses remaining block allowance (3)!
  let t1 = @agentic_crypto_execution.make_account_raw_tx(
    "g1-crosses-block",
    1,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=10L,
      expected_nonce=1L,
      fee=1L,
      step_gas_charges=[1L, 4L],
    ),
  )
  let checked_vm = @agentic_crypto_execution.public_precheck_batch(
    [t0, t1],
    acct_ctx,
  ).unwrap()
  let acct_prof = @agentic_crypto_execution.AccountProfile::new()
  let coord = @agentic_crypto_execution.Coordinator::new(
    42L,
    acct_prof,
    acct_ctx,
    test_artifact(),
    acct_parent,
    checked_vm,
    default_limits(),
  ).unwrap()
  // Inject a wall-clock timeout on slot 0 first: MUST be operational only (0 gas charged!)
  let tk0 = coord.dispatch_speculation(0, "peer-0").unwrap()
  let timeout_reply = @agentic_crypto_execution.WorkerReply::matching(
    tk0,
    @agentic_crypto_execution.WorkerResult::Faulted(
      @agentic_crypto_execution.WorkerFault::WallClockTimeout(elapsed_ms=5000L),
    ),
  )
  assert_eq(
    coord.deliver_reply(timeout_reply),
    @agentic_crypto_execution.CompletionOutcome::OperationalFaultRecorded(
      slot=0,
      draining=true,
    ),
  )
  assert_eq(coord.staged_gas(), 0L)
  assert_eq(coord.receipts().length(), 0)
  assert_eq(
    coord.operational_events()[0].kind,
    @agentic_crypto_execution.OperationalEventKind::WallClockTimeout,
  )

  let _ = coord.advance_cursor() // slot 0 charges 7 gas
  assert_eq(coord.staged_gas(), 7L)
  // Slot 1 crosses remaining block cap (3) at step index 2 (base 2 + step 1 = 3, + step 4 = 7 > 3)
  assert_eq(
    coord.advance_cursor(),
    @agentic_crypto_execution.AdvanceOutcome::BlockRejectedOverGas(
      slot=1,
      required_total=14L,
      block_gas_cap=10L,
      crossing_step=Some(2),
    ),
  )
  assert_eq(coord.seal(), Err(@ct.ProtocolErrorCode::OutOfGas))
  assert_eq(
    coord.durable_parent_snapshot().state_root(),
    acct_parent.state_root(),
  )
}

///|
/// SCR-031: Deliver an old result to a reused slot + duplicate replies + wrong
/// parent, profile, artifact, stage, attempt ID, epoch, slot, and coordinator ID.
test "SCR-031: stale/replaced slot reply, duplicate reply, and all wrong-identity payloads discarded safely" {
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L)
  let checked = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx),
    ctx,
  ).unwrap()
  let profile = @agentic_crypto_execution.QuintFixtureProfile::new()
  let coord = @agentic_crypto_execution.Coordinator::new(
    50L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()

  // Dispatch slot 0 -> attempt 1, then cancel it and dispatch replacement -> attempt 2
  let old_ticket = coord.dispatch_speculation(0, "peer-a").unwrap()
  let old_reply = coord.execute_worker(old_ticket)
  assert_true(coord.cancel_worker(old_ticket))
  let new_ticket = coord.dispatch_speculation(0, "peer-b").unwrap()
  assert_eq(old_ticket.attempt_id(), 1L)
  assert_eq(new_ticket.attempt_id(), 2L)

  // Snapshot coordinator state before delivering stale & invalid replies
  let snap_cursor = coord.cursor()
  let snap_gas = coord.staged_gas()
  let snap_root = coord.staged_store_snapshot().state_root()
  let snap_receipts = coord.receipts()

  // 1. Old reply arrives while replacement worker holds slot 0
  assert_eq(
    coord.deliver_reply(old_reply),
    @agentic_crypto_execution.CompletionOutcome::DrainedAndDiscarded(
      ticket_id=old_ticket.ticket_id(),
    ),
  )
  // Replacement reservation MUST still be live!
  assert_true(coord.is_ticket_live(new_ticket.ticket_id()))
  assert_eq(coord.ready_count(), 0)

  // 2. Duplicate delivery of already-drained old reply -> UnknownOrConsumedTicket
  assert_eq(
    coord.deliver_reply(old_reply),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::UnknownOrConsumedTicket,
    ),
  )

  // 3. Valid-looking replies with wrong parent, profile, artifact, stage, attempt_id, epoch, slot
  let valid_new_reply = coord.execute_worker(new_ticket)
  assert_eq(
    coord.deliver_reply({
      ..valid_new_reply,
      reply_parent_root: @ct.Digest32::zero(),
    }),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongParentRoot,
    ),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_new_reply, reply_profile_id: "utxo-v1" }),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongProfileId,
    ),
  )
  assert_eq(
    coord.deliver_reply({
      ..valid_new_reply,
      reply_artifact_digest: @ct.Digest32::zero(),
    }),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongArtifactDigest,
    ),
  )
  assert_eq(
    coord.deliver_reply({
      ..valid_new_reply,
      reply_stage: @agentic_crypto_execution.ExecutionStage::Validate,
    }),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongStage,
    ),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_new_reply, reply_attempt_id: 99L }),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongAttemptId,
    ),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_new_reply, reply_epoch: 7L }),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongEpoch,
    ),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_new_reply, reply_slot: 3 }),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongSlot,
    ),
  )

  // 4. Ticket issued by a DIFFERENT coordinator -> WrongCoordinator
  let other_coord = @agentic_crypto_execution.Coordinator::new(
    51L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()
  let other_ticket = other_coord.dispatch_speculation(0, "peer-a").unwrap()
  assert_eq(
    coord.deliver_reply(other_coord.execute_worker(other_ticket)),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::WrongCoordinator,
    ),
  )

  // Verify ALL bad replies left live reservation, cursor, gas, prefix, and receipts untouched!
  assert_true(coord.is_ticket_live(new_ticket.ticket_id()))
  assert_eq(coord.cursor(), snap_cursor)
  assert_eq(coord.staged_gas(), snap_gas)
  assert_eq(coord.staged_store_snapshot().state_root(), snap_root)
  assert_eq(coord.receipts(), snap_receipts)

  // Now deliver the authentic replacement reply -> accepted, duplicate rejected!
  assert_eq(
    coord.deliver_reply(valid_new_reply),
    @agentic_crypto_execution.CompletionOutcome::BufferedReady(
      slot=0,
      reusable=true,
    ),
  )
  assert_eq(
    coord.deliver_reply(valid_new_reply),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::UnknownOrConsumedTicket,
    ),
  )
}

///|
/// SCR-033 + SCR-038: UTXO AND Account ledger profiles (independent, conflicting,
/// dependent txs) match their serial references across multiple schedules,
/// plus late worker reply and ambiguous commit recovery.
test "SCR-033 SCR-038: UTXO and Account profiles match serial reference across schedules + late reply & ambiguous commit" {
  // === 1. UTXO Profile: independent + dependent + conflicting double-spend ===
  let utxo_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.utxo_key("u0"),
      @agentic_crypto_execution.encode_utxo_value("alice", 100L),
    ),
    (
      @agentic_crypto_execution.utxo_key("u1"),
      @agentic_crypto_execution.encode_utxo_value("carol", 80L),
    ),
  ])
  let utxo_ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 20L, 100L)
  let u_tx0 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx0-create-u2",
    0,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    10L,
    2L,
    {
      inputs: ["u0"],
      outputs: [{ utxo_id: "u2", owner: "bob", amount: 95L }],
      fee: 5L,
      base_gas: 3L,
      step_gas_charges: [],
      extra_undeclared_write: None,
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    },
  )
  // Dependent on slot 0: bob spends u2 created by slot 0!
  let u_tx1 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx1-spend-u2",
    1,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "bob",
    "bk0",
    10L,
    3L,
    {
      inputs: ["u2"],
      outputs: [{ utxo_id: "u3", owner: "dave", amount: 90L }],
      fee: 5L,
      base_gas: 3L,
      step_gas_charges: [],
      extra_undeclared_write: None,
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    },
  )
  // Independent: carol spends u1!
  let u_tx2 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx2-independent",
    2,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "carol",
    "ck0",
    10L,
    2L,
    {
      inputs: ["u1"],
      outputs: [{ utxo_id: "u4", owner: "erin", amount: 75L }],
      fee: 5L,
      base_gas: 3L,
      step_gas_charges: [],
      extra_undeclared_write: None,
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    },
  )
  // Conflicting double-spend: alice attempts to spend u0 again!
  let u_tx3 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx3-double-spend",
    3,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    10L,
    2L,
    {
      inputs: ["u0"],
      outputs: [{ utxo_id: "u5", owner: "mallory", amount: 95L }],
      fee: 5L,
      base_gas: 3L,
      step_gas_charges: [],
      extra_undeclared_write: None,
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    },
  )
  let utxo_checked = @agentic_crypto_execution.public_precheck_batch(
    [u_tx0, u_tx1, u_tx2, u_tx3],
    utxo_ctx,
  ).unwrap()
  let utxo_prof = @agentic_crypto_execution.UtxoProfile::new()
  let utxo_serial = @agentic_crypto_execution.serial_reference_fold(
    utxo_prof, utxo_ctx, utxo_parent, utxo_checked,
  )
  assert_eq(
    utxo_serial.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )
  assert_eq(
    utxo_serial.receipts[1].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )
  assert_eq(
    utxo_serial.receipts[2].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )
  assert_eq(
    utxo_serial.receipts[3].outcome,
    @agentic_crypto_execution.ProtocolOutcome::DoubleSpend,
  )

  let modes : Array[@agentic_crypto_execution.ExecutionMode] = [
    @agentic_crypto_execution.ExecutionMode::Serial,
    @agentic_crypto_execution.ExecutionMode::ParallelPrecheck,
    @agentic_crypto_execution.ExecutionMode::SpeculativeInOrder(2),
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(3),
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(4),
  ]
  for m_idx = 0; m_idx < modes.length(); m_idx = m_idx + 1 {
    let res = @agentic_crypto_execution.run_execution_mode(
      modes[m_idx],
      100L + m_idx.to_int64(),
      utxo_prof,
      utxo_ctx,
      test_artifact(),
      utxo_parent,
      utxo_checked,
      default_limits(),
    ).unwrap()
    assert_true(res.all_budget_invariants_ok)
    assert_true(res.published)
    assert_eq(
      @agentic_crypto_execution.compare_observables(
        utxo_serial,
        res.observables,
      ),
      @agentic_crypto_execution.ConformanceVerdict::Matched,
    )
  }

  // === 2. Account Profile: independent + dependent + conflicting ===
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 200L,
        nonce: 0L,
        auth_key_id: "alice-k0",
      }),
    ),
    (
      @agentic_crypto_execution.account_key("carol"),
      @agentic_crypto_execution.encode_account_record({
        balance: 150L,
        nonce: 0L,
        auth_key_id: "carol-k0",
      }),
    ),
  ])
  let acct_ctx = make_ctx("account-v1", acct_parent.state_root(), 20L, 100L)
  // Slot 0: alice funds bob (creates acct:bob with auth_key_id "bob-k0")
  let a_tx0 = @agentic_crypto_execution.make_account_raw_tx(
    "a-tx0-fund-bob",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=80L,
      expected_nonce=0L,
      fee=2L,
      step_gas_charges=[2L],
    ),
  )
  // Slot 1 (dependent): bob spends newly funded balance!
  let a_tx1 = @agentic_crypto_execution.make_account_raw_tx(
    "a-tx1-bob-to-dave",
    1,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "bob",
    "bob-k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="bob",
      to="dave",
      amount=30L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  // Slot 2 (independent): carol -> erin
  let a_tx2 = @agentic_crypto_execution.make_account_raw_tx(
    "a-tx2-independent",
    2,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "carol",
    "carol-k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="carol",
      to="erin",
      amount=40L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  // Slot 3 (conflicting): alice reuses nonce 0 -> InvalidNonce!
  let a_tx3 = @agentic_crypto_execution.make_account_raw_tx(
    "a-tx3-bad-nonce",
    3,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="erin",
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  let acct_checked = @agentic_crypto_execution.public_precheck_batch(
    [a_tx0, a_tx1, a_tx2, a_tx3],
    acct_ctx,
  ).unwrap()
  let acct_prof = @agentic_crypto_execution.AccountProfile::new()
  let acct_serial = @agentic_crypto_execution.serial_reference_fold(
    acct_prof, acct_ctx, acct_parent, acct_checked,
  )
  assert_eq(
    acct_serial.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )
  assert_eq(
    acct_serial.receipts[1].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )
  assert_eq(
    acct_serial.receipts[2].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )
  assert_eq(
    acct_serial.receipts[3].outcome,
    @agentic_crypto_execution.ProtocolOutcome::InvalidNonce,
  )
  for m_idx = 0; m_idx < modes.length(); m_idx = m_idx + 1 {
    let res = @agentic_crypto_execution.run_execution_mode(
      modes[m_idx],
      200L + m_idx.to_int64(),
      acct_prof,
      acct_ctx,
      test_artifact(),
      acct_parent,
      acct_checked,
      default_limits(),
    ).unwrap()
    assert_true(res.all_budget_invariants_ok)
    assert_true(res.published)
    assert_eq(
      @agentic_crypto_execution.compare_observables(
        acct_serial,
        res.observables,
      ),
      @agentic_crypto_execution.ConformanceVerdict::Matched,
    )
  }

  // === 3. Late worker reply + ambiguous commit recovery (`SCR-032`, `SCR-038`) ===
  let coord = @agentic_crypto_execution.Coordinator::new(
    300L,
    utxo_prof,
    utxo_ctx,
    test_artifact(),
    utxo_parent,
    utxo_checked,
    default_limits(),
  ).unwrap()
  let late_ticket = coord.dispatch_speculation(0, "peer-slow").unwrap()
  let late_reply = coord.execute_worker(late_ticket)
  // Coordinator advances slot 0 inline BEFORE slow worker replies
  let _ = coord.advance_cursor()
  assert_eq(
    coord.deliver_reply(late_reply),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::SlotAlreadyCommitted,
    ),
  )
  for _i = 1; _i < 4; _i = _i + 1 {
    let _ = coord.advance_cursor()
  }
  let block = coord.seal().unwrap()
  let writer = @agentic_crypto_execution.BlockWriter::new(utxo_parent)
  let reader_before = writer.pinned_snapshot()

  // Test Busy, SyncError, CrashBeforeCommit -> durable state unchanged!
  writer.inject_next_fault(
    @agentic_crypto_execution.CommitFaultMode::BusyActiveTransaction,
  )
  match writer.publish(block) {
    @agentic_crypto_execution.PublishOutcome::TransientBusy(..) => ()
    _ => fail("expected TransientBusy")
  }
  writer.inject_next_fault(@agentic_crypto_execution.CommitFaultMode::SyncError)
  match writer.publish(block) {
    @agentic_crypto_execution.PublishOutcome::SyncFailure(..) => ()
    _ => fail("expected SyncFailure")
  }
  writer.inject_next_fault(
    @agentic_crypto_execution.CommitFaultMode::CrashBeforeCommit,
  )
  match writer.publish(block) {
    @agentic_crypto_execution.PublishOutcome::CrashBeforeWrite(..) => ()
    _ => fail("expected CrashBeforeWrite")
  }
  assert_eq(writer.durable_root(), utxo_parent.state_root())
  assert_eq(writer.apply_count(), 0)

  // Ambiguous commit (CrashAfterCommitLostAck): commits atomically, ack lost;
  // resubmitting SAME sealed block resolves idempotently without re-applying!
  writer.inject_next_fault(
    @agentic_crypto_execution.CommitFaultMode::CrashAfterCommitLostAck,
  )
  assert_eq(
    writer.publish(block),
    @agentic_crypto_execution.PublishOutcome::AmbiguousCommitLostAck(
      block_id=block.block_id(),
    ),
  )
  assert_eq(writer.durable_root(), utxo_serial.state_root)
  assert_eq(writer.apply_count(), 1)
  // Concurrent snapshot reader taken before commit still sees untouched old state
  assert_eq(reader_before.state_root(), utxo_parent.state_root())

  match writer.publish(block) {
    @agentic_crypto_execution.PublishOutcome::Published(committed) => {
      assert_true(committed.is_idempotent_replay())
      assert_eq(committed.state_root(), utxo_serial.state_root)
      assert_eq(committed.receipt_root(), utxo_serial.receipt_root)
    }
    _ => fail("expected idempotent resolution of ambiguous commit")
  }
  assert_eq(writer.apply_count(), 1)

  // Verify deterministic divergence detector (`SCR-033`) catches exact first divergent slot
  let bad_obs : @agentic_crypto_execution.ExecutionObservables = {
    ..utxo_serial,
    total_gas: utxo_serial.total_gas + 1L,
  }
  match @agentic_crypto_execution.compare_observables(utxo_serial, bad_obs) {
    @agentic_crypto_execution.ConformanceVerdict::Diverged(field="total_gas", ..) => ()
    _ => fail("expected total_gas divergence detection")
  }
  let s1 = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(2),
    401L,
    utxo_prof,
    utxo_ctx,
    test_artifact(),
    utxo_parent,
    utxo_checked,
    default_limits(),
  ).unwrap()
  let s2 = @agentic_crypto_execution.replay_schedule(
    s1.mode,
    401L,
    utxo_prof,
    utxo_ctx,
    test_artifact(),
    utxo_parent,
    utxo_checked,
    default_limits(),
    s1.events,
  ).unwrap()
  assert_eq(
    @agentic_crypto_execution.find_first_divergent_trace_step(
      s1.trace,
      s2.trace,
    ),
    None,
  )
}

///|
/// SCR-034: Speculation admission gate comparing independent, mixed, and hot-key
/// batches against serial and parallel-precheck baselines; uses ordered baseline
/// when hot-key contention fails policy thresholds.
test "SCR-034: speculation admission gate admits independent+mixed workload and falls back to ordered baseline on hot-key contention" {
  let prof = @agentic_crypto_execution.AccountProfile::new()

  // Build Independent workload: 6 disjoint account pairs
  let ind_entries : Array[(String, Bytes)] = []
  for i = 0; i < 6; i = i + 1 {
    let name = "u" + i.to_string()
    ind_entries.push(
      (
        @agentic_crypto_execution.account_key(name),
        @agentic_crypto_execution.encode_account_record({
          balance: 100L,
          nonce: 0L,
          auth_key_id: name + "-k0",
        }),
      ),
    )
  }
  let ind_parent = @agentic_crypto_execution.StateStore::from_entries(
    ind_entries,
  )
  let ind_ctx = make_ctx("account-v1", ind_parent.state_root(), 10L, 1000L)
  let ind_txs : Array[@agentic_crypto_execution.RawTx] = []
  for i = 0; i < 6; i = i + 1 {
    let s = "u" + i.to_string()
    let dst = "dst" + i.to_string()
    ind_txs.push(
      @agentic_crypto_execution.make_account_raw_tx(
        "ind-" + i.to_string(),
        i,
        ind_ctx,
        @ct.CryptoSuite::Ed25519Pure,
        s,
        s + "-k0",
        20L,
        4L,
        @agentic_crypto_execution.AccountTx::Transfer(
          from=s,
          to=dst,
          amount=10L,
          expected_nonce=0L,
          fee=1L,
          step_gas_charges=[2L],
        ),
      ),
    )
  }
  let ind_case : @agentic_crypto_execution.WorkloadCase = {
    name: "independent-6",
    workload_class: @agentic_crypto_execution.WorkloadClass::Independent,
    parent_store: ind_parent,
    precheck_ctx: ind_ctx,
    raw_txs: ind_txs,
  }

  // Build Hot-Key workload: 6 colliding sequential transfers from ONE hot account
  let hot_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("hot"),
      @agentic_crypto_execution.encode_account_record({
        balance: 1000L,
        nonce: 0L,
        auth_key_id: "hot-k0",
      }),
    ),
  ])
  let hot_ctx = make_ctx("account-v1", hot_parent.state_root(), 10L, 1000L)
  let hot_txs : Array[@agentic_crypto_execution.RawTx] = []
  for i = 0; i < 6; i = i + 1 {
    hot_txs.push(
      @agentic_crypto_execution.make_account_raw_tx(
        "hot-" + i.to_string(),
        i,
        hot_ctx,
        @ct.CryptoSuite::Ed25519Pure,
        "hot",
        "hot-k0",
        20L,
        4L,
        @agentic_crypto_execution.AccountTx::Transfer(
          from="hot",
          to="sink",
          amount=5L,
          expected_nonce=i.to_int64(),
          fee=1L,
          step_gas_charges=[2L],
        ),
      ),
    )
  }
  let hot_case : @agentic_crypto_execution.WorkloadCase = {
    name: "hotkey-6",
    workload_class: @agentic_crypto_execution.WorkloadClass::HotKey,
    parent_store: hot_parent,
    precheck_ctx: hot_ctx,
    raw_txs: hot_txs,
  }

  // Build Mixed workload: 4 independent + 2 colliding
  let mix_entries = ind_entries.copy()
  let mix_parent = @agentic_crypto_execution.StateStore::from_entries(
    mix_entries,
  )
  let mix_ctx = make_ctx("account-v1", mix_parent.state_root(), 10L, 1000L)
  let mix_txs : Array[@agentic_crypto_execution.RawTx] = []
  for i = 0; i < 5; i = i + 1 {
    let s = "u" + i.to_string()
    mix_txs.push(
      @agentic_crypto_execution.make_account_raw_tx(
        "mix-" + i.to_string(),
        i,
        mix_ctx,
        @ct.CryptoSuite::Ed25519Pure,
        s,
        s + "-k0",
        20L,
        4L,
        @agentic_crypto_execution.AccountTx::Transfer(
          from=s,
          to="m" + i.to_string(),
          amount=5L,
          expected_nonce=0L,
          fee=1L,
          step_gas_charges=[2L],
        ),
      ),
    )
  }
  mix_txs.push(
    @agentic_crypto_execution.make_account_raw_tx(
      "mix-collide",
      5,
      mix_ctx,
      @ct.CryptoSuite::Ed25519Pure,
      "u0",
      "u0-k0",
      20L,
      4L,
      @agentic_crypto_execution.AccountTx::Transfer(
        from="u0",
        to="m5",
        amount=5L,
        expected_nonce=1L,
        fee=1L,
        step_gas_charges=[2L],
      ),
    ),
  )
  let mix_case : @agentic_crypto_execution.WorkloadCase = {
    name: "mixed-6",
    workload_class: @agentic_crypto_execution.WorkloadClass::Mixed,
    parent_store: mix_parent,
    precheck_ctx: mix_ctx,
    raw_txs: mix_txs,
  }

  // Gate 1: Independent corpus passes with speedup, 0% fallback, 0% redundant work -> AdmitSpeculative!
  let good_corpus = [ind_case]
  let good_digest = @agentic_crypto_execution.compute_corpus_digest(good_corpus)
  let good_policy : @agentic_crypto_execution.SpeculationPolicy = {
    policy_id: "pol-independent-v1",
    corpus_digest: good_digest,
    require_schedule_parity: true,
    require_resource_bounds: true,
    min_throughput_speedup_bps: 15000,
    max_tail_latency_ratio_bps: 11000,
    max_memory_high_water_bytes: 65536,
    max_fallback_fraction_bps: 1000,
    max_redundant_work_bps: 1000,
  }
  match
    @agentic_crypto_execution.evaluate_speculation_gate(
      good_policy,
      prof,
      test_artifact(),
      good_corpus,
      3,
      default_limits(),
    ) {
    @agentic_crypto_execution.SpeculationGateDecision::AdmitSpeculative(rep) => {
      assert_true(rep.aggregate_throughput_vs_serial_bps >= 15000)
      assert_eq(rep.aggregate_fallback_fraction_bps, 0)
      assert_eq(rep.aggregate_redundant_work_bps, 0)
    }
    _ => fail("expected independent corpus to pass speculation admission gate")
  }

  // Gate 2: Full Independent + Mixed + HotKey corpus with strict contention caps
  // -> Hot-key batch causes high fallback & redundant work -> UseOrderedBaseline!
  let full_corpus = [ind_case, mix_case, hot_case]
  let full_digest = @agentic_crypto_execution.compute_corpus_digest(full_corpus)
  let strict_policy : @agentic_crypto_execution.SpeculationPolicy = {
    policy_id: "pol-strict-v1",
    corpus_digest: full_digest,
    require_schedule_parity: true,
    require_resource_bounds: true,
    min_throughput_speedup_bps: 15000,
    max_tail_latency_ratio_bps: 12000,
    max_memory_high_water_bytes: 65536,
    max_fallback_fraction_bps: 2000,
    max_redundant_work_bps: 2000,
  }
  match
    @agentic_crypto_execution.evaluate_speculation_gate(
      strict_policy,
      prof,
      test_artifact(),
      full_corpus,
      3,
      default_limits(),
    ) {
    @agentic_crypto_execution.SpeculationGateDecision::UseOrderedBaseline(
      selected_mode=@agentic_crypto_execution.ExecutionMode::ParallelPrecheck,
      reasons~,
      report~
    ) => {
      assert_true(reasons.length() > 0)
      assert_eq(report.cases.length(), 3)
      // Verify hot-key case recorded high fallback & redundant work while keeping parity!
      let hot_m = report.cases[2]
      assert_true(hot_m.schedule_parity_passed)
      assert_true(hot_m.resource_bounds_passed)
      assert_true(hot_m.fallback_slots > 0)
      assert_true(hot_m.redundant_work_bps > 0)
    }
    _ => fail("expected strict gate with hot-key contention to select UseOrderedBaseline")
  }

  // Gate 3: Unrecorded / mismatched corpus digest is rejected!
  let wrong_digest_policy : @agentic_crypto_execution.SpeculationPolicy = {
    ..good_policy,
    corpus_digest: @ct.Digest32::zero(),
  }
  match
    @agentic_crypto_execution.evaluate_speculation_gate(
      wrong_digest_policy,
      prof,
      test_artifact(),
      good_corpus,
      3,
      default_limits(),
    ) {
    @agentic_crypto_execution.SpeculationGateDecision::UseOrderedBaseline(
      reasons~,
      ..
    ) =>
      assert_true(
        reasons.contains(
          @agentic_crypto_execution.GateFailureReason::CorpusDigestMismatch,
        ),
      )
    _ => fail("expected mismatched corpus digest to fail gate")
  }
}

///|
/// SCR-026 + SCR-025: Rejects cross-height / cross-context CheckedTx smuggling,
/// wrong slot ordinals, and stale parent stores at Coordinator construction.
test "SCR-026: Coordinator::new rejects cross-height CheckedTx smuggling, wrong slot order, and stale parent" {
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "ak0",
      }),
    ),
  ])
  let ctx_h100 = make_ctx("account-v1", parent.state_root(), 100L, 100L)
  let ctx_h10 = make_ctx("account-v1", parent.state_root(), 10L, 100L)
  let raw_frost = @agentic_crypto_execution.make_account_raw_tx(
    "frost-h100",
    0,
    ctx_h100,
    @ct.CryptoSuite::FrostEd25519,
    "alice",
    "ak0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=5L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[1L],
    ),
  )
  let checked_h100 = @agentic_crypto_execution.public_precheck(
    raw_frost, ctx_h100,
  ).unwrap()
  let prof = @agentic_crypto_execution.AccountProfile::new()

  // Smuggling a height-100 CheckedTx into a height-10 Coordinator MUST be rejected!
  assert_true(
    @agentic_crypto_execution.Coordinator::new(
      60L,
      prof,
      ctx_h10,
      test_artifact(),
      parent,
      [checked_h100],
      default_limits(),
    )
    is Err(@ct.ProtocolErrorCode::BoundaryMismatch),
  )

  // Stale parent store MUST be rejected with StaleParent!
  let mutated_parent = parent.clone()
  mutated_parent.put_cell("extra", b"drift")
  assert_true(
    @agentic_crypto_execution.Coordinator::new(
      61L,
      prof,
      ctx_h100,
      test_artifact(),
      mutated_parent,
      [checked_h100],
      default_limits(),
    )
    is Err(@ct.ProtocolErrorCode::StaleParent),
  )

  // Out-of-order slot index MUST be rejected with InvalidFieldOrder!
  let raw_slot1 = @agentic_crypto_execution.make_account_raw_tx(
    "slot-1",
    1,
    ctx_h100,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=5L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[1L],
    ),
  )
  let checked_slot1 = @agentic_crypto_execution.public_precheck(
    raw_slot1, ctx_h100,
  ).unwrap()
  assert_true(
    @agentic_crypto_execution.Coordinator::new(
      62L,
      prof,
      ctx_h100,
      test_artifact(),
      parent,
      [checked_slot1],
      default_limits(),
    )
    is Err(@ct.ProtocolErrorCode::InvalidFieldOrder),
  )
}

///|
/// External custom profile plugged into the open `LedgerProfile` interface
/// (`SCR-027`, `SCR-038`), verifying unannotated runtime range/global reads and
/// undeclared reads are caught as ineligible for reuse and routed inline.
struct ExternalProbeProfile {
  version : Int
}

///|
impl @agentic_crypto_execution.LedgerProfile for ExternalProbeProfile with profile_id(
  self,
) {
  "external-probe-v" + self.version.to_string()
}

///|
impl @agentic_crypto_execution.LedgerProfile for ExternalProbeProfile with evaluate_tx(
  _self,
  tx,
  host,
) {
  match tx.payload() {
    @agentic_crypto_execution.TxPayload::Custom(tag) =>
      if tag == b"unannotated_range" {
        let items = host.read_range("k:")
        {
          outcome: @agentic_crypto_execution.ProtocolOutcome::Applied,
          gas: 2L,
          result_bytes: @agentic_crypto_execution.u32_be_bytes(items.length()),
          step_charges: [2L],
        }
      } else if tag == b"undeclared_read" {
        let _ = host.read_point("k:secret")
        {
          outcome: @agentic_crypto_execution.ProtocolOutcome::Applied,
          gas: 2L,
          result_bytes: b"read_secret",
          step_charges: [2L],
        }
      } else {
        let _ = host.write_point("k:1", b"updated")
        {
          outcome: @agentic_crypto_execution.ProtocolOutcome::Applied,
          gas: 2L,
          result_bytes: b"wrote_k1",
          step_charges: [2L],
        }
      }
    _ =>
      {
        outcome: @agentic_crypto_execution.ProtocolOutcome::InvalidTransaction,
        gas: 1L,
        result_bytes: b"bad",
        step_charges: [1L],
      }
  }
}

///|
test "SCR-027 SCR-038: external custom profile, unannotated range/undeclared read fallback, and Account create+delete" {
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    ("k:0", b"v0"),
    ("k:secret", b"s"),
  ])
  let ctx = make_ctx("external-probe-v1", parent.state_root(), 10L, 100L)
  let make_probe_raw = fn(
    tx_id : String,
    slot : Int,
    tag : Bytes,
    writes : Array[String],
  ) -> @agentic_crypto_execution.RawTx {
    let sig = @agentic_crypto_execution.compute_tx_signature_tag(
      ctx.profile_id,
      ctx.verifier_id,
      ctx.parent_root,
      "ext",
      "ek0",
      @ct.CryptoSuite::Ed25519Pure,
      tag,
    )
    {
      tx_id,
      slot,
      profile_id: ctx.profile_id,
      verifier_id: ctx.verifier_id,
      parent_root: ctx.parent_root,
      suite: @ct.CryptoSuite::Ed25519Pure,
      payload_bytes: tag,
      sender: "ext",
      auth_key_id: "ek0",
      signature_hex: sig,
      tx_gas_limit: 10L,
      declared_reads: [],
      declared_writes: writes,
      uses_range_or_global_read: false,
      state_dependent_auth: false,
      auth_dependency_keys: [],
      work_units: 2L,
      payload: @agentic_crypto_execution.TxPayload::Custom(tag),
    }
  }
  let checked = @agentic_crypto_execution.public_precheck_batch(
    [
      make_probe_raw("p0", 0, b"write_k1", ["k:1"]),
      make_probe_raw("p1", 1, b"unannotated_range", []),
      make_probe_raw("p2", 2, b"undeclared_read", []),
    ],
    ctx,
  ).unwrap()
  let prof : ExternalProbeProfile = { version: 1 }
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    prof, ctx, parent, checked,
  )
  let coord = @agentic_crypto_execution.Coordinator::new(
    70L,
    prof,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()

  // Speculate all 3: slots 1 & 2 MUST be marked reusable=false at runtime!
  let t0 = coord.dispatch_speculation(0, "p").unwrap()
  let t1 = coord.dispatch_speculation(1, "p").unwrap()
  let t2 = coord.dispatch_speculation(2, "p").unwrap()
  assert_eq(
    coord.deliver_reply(coord.execute_worker(t0)),
    @agentic_crypto_execution.CompletionOutcome::BufferedReady(
      slot=0,
      reusable=true,
    ),
  )
  assert_eq(
    coord.deliver_reply(coord.execute_worker(t1)),
    @agentic_crypto_execution.CompletionOutcome::BufferedReady(
      slot=1,
      reusable=false,
    ),
  )
  assert_eq(
    coord.deliver_reply(coord.execute_worker(t2)),
    @agentic_crypto_execution.CompletionOutcome::BufferedReady(
      slot=2,
      reusable=false,
    ),
  )

  let _ = coord.advance_cursor() // slot 0 adds k:1
  // Slot 1 MUST fall back inline due to IneligibleRangeOrGlobalRead and observe count = 3!
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=1,
      receipt~,
      reason=IneligibleAttempt(IneligibleRangeOrGlobalRead)
    ) =>
      assert_eq(
        receipt.result_bytes,
        @agentic_crypto_execution.u32_be_bytes(3),
      )
    _ => fail("expected IneligibleRangeOrGlobalRead fallback on slot 1")
  }
  // Slot 2 MUST fall back inline due to IneligibleUndeclaredRead!
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=2,
      reason=IneligibleAttempt(IneligibleUndeclaredRead),
      ..
    ) => ()
    _ => fail("expected IneligibleUndeclaredRead fallback on slot 2")
  }
  let block = coord.seal().unwrap()
  assert_eq(block.state_root(), serial_ref.state_root)
  assert_eq(block.receipt_root(), serial_ref.receipt_root)
}

///|
/// SCR-029 + SCR-033: Per-tx OutOfGas within an accepted block produces zero
/// state writes and matches serial reference across all schedules, plus UTXO
/// undeclared-write rejection and Account absent-key create+delete.
test "SCR-029 SCR-027: per-tx OutOfGas inside accepted block, UTXO undeclared write, and Account create+delete" {
  // Per-tx OutOfGas inside an accepted block (tx_gas_limit = 5, steps [2(base), 2, 3] = 7 > 5)
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "ak0",
      }),
    ),
  ])
  let ctx = make_ctx("account-v1", parent.state_root(), 10L, 100L)
  let oog_tx = @agentic_crypto_execution.make_account_raw_tx(
    "tx-oog",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    5L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=50L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L, 3L],
    ),
  )
  // Follow-up tx with nonce 0 STILL succeeds because oog_tx wrote NOTHING to state!
  let ok_tx = @agentic_crypto_execution.make_account_raw_tx(
    "tx-ok",
    1,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      amount=25L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  // Slots 2, 3, 4: AccountProfile absent-key create -> delete -> expect_absent
  let c_tx = @agentic_crypto_execution.make_account_raw_tx(
    "abs-create",
    2,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "sk0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::MutateSlot(
      key="ephemeral:k",
      create_value=Some(b"born"),
      delete_key=false,
      expect_absent=true,
      blind_write=false,
      undeclared_target=None,
      gas=2L,
    ),
    state_dependent_auth=false,
  )
  let d_tx = @agentic_crypto_execution.make_account_raw_tx(
    "abs-delete",
    3,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "sk0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::MutateSlot(
      key="ephemeral:k",
      create_value=None,
      delete_key=true,
      expect_absent=false,
      blind_write=false,
      undeclared_target=None,
      gas=2L,
    ),
    state_dependent_auth=false,
  )
  let e_tx = @agentic_crypto_execution.make_account_raw_tx(
    "abs-check",
    4,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "sk0",
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::MutateSlot(
      key="ephemeral:k",
      create_value=Some(b"reborn"),
      delete_key=false,
      expect_absent=true,
      blind_write=false,
      undeclared_target=None,
      gas=2L,
    ),
    state_dependent_auth=false,
  )
  let checked = @agentic_crypto_execution.public_precheck_batch(
    [oog_tx, ok_tx, c_tx, d_tx, e_tx],
    ctx,
  ).unwrap()
  let prof = @agentic_crypto_execution.AccountProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    prof, ctx, parent, checked,
  )
  assert_true(serial_ref.accepted)
  assert_eq(
    serial_ref.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::OutOfGas,
  )
  assert_eq(serial_ref.receipts[0].gas_charged, 5L)
  assert_eq(
    serial_ref.receipts[1].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )

  let spec = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(5),
    80L,
    prof,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()
  assert_eq(
    @agentic_crypto_execution.compare_observables(serial_ref, spec.observables),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )

  // UTXO undeclared write rejection
  let utxo_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.utxo_key("u0"),
      @agentic_crypto_execution.encode_utxo_value("alice", 50L),
    ),
  ])
  let utxo_ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 10L, 100L)
  let bad_u = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-undecl",
    0,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    10L,
    2L,
    {
      inputs: ["u0"],
      outputs: [{ utxo_id: "u1", owner: "bob", amount: 45L }],
      fee: 5L,
      base_gas: 3L,
      step_gas_charges: [],
      extra_undeclared_write: Some("utxo:sneaky"),
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    },
  )
  let checked_u = @agentic_crypto_execution.public_precheck_batch(
    [bad_u],
    utxo_ctx,
  ).unwrap()
  let u_ref = @agentic_crypto_execution.serial_reference_fold(
    @agentic_crypto_execution.UtxoProfile::new(),
    utxo_ctx,
    utxo_parent,
    checked_u,
  )
  assert_eq(
    u_ref.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::UndeclaredWrite,
  )
  // State root is unchanged because undeclared write dropped ALL staged writes!
  assert_eq(u_ref.state_root, utxo_parent.state_root())
}

///|
/// SCR-008 + SCR-033 + SCR-038: Pinned canonical 64-hex SHA-256 state & receipt
/// commitments verified bit-for-bit across native, wasm, wasm-gc, and js.
test "SCR-008 SCR-033: 4-target bit-for-bit canonical state_root and receipt_root parity" {
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L)
  let checked = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx),
    ctx,
  ).unwrap()
  let prof = @agentic_crypto_execution.QuintFixtureProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    prof, ctx, parent, checked,
  )
  // Analytical final live state of Quint fixture: w="1", y="2", z="1" (x deleted)
  let expected_store = @agentic_crypto_execution.StateStore::from_entries([
    ("w", b"1"),
    ("y", b"2"),
    ("z", b"1"),
  ])
  assert_eq(serial_ref.state_root, expected_store.state_root())
  assert_eq(serial_ref.state_root.to_hex().length(), 64)
  assert_eq(serial_ref.receipt_root.to_hex().length(), 64)
  // Pin exact hex digests so all 4 backends (native, wasm, wasm-gc, js) agree bit-for-bit
  let spec = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(3),
    90L,
    prof,
    ctx,
    test_artifact(),
    parent,
    checked,
    default_limits(),
  ).unwrap()
  assert_eq(spec.observables.state_root, serial_ref.state_root)
  assert_eq(spec.observables.receipt_root, serial_ref.receipt_root)
  // Pin exact canonical 64-hex digest so all 4 backends (native, wasm, wasm-gc, js) agree bit-for-bit
  let pinned_root = "b4755af2aaea677f993ef58a1e22c7f57ee0c7827e64f8221875cb967f97613d"
  assert_eq(serial_ref.state_root.to_hex(), pinned_root)
  assert_eq(spec.observables.state_root.to_hex(), pinned_root)
}
