///|
/// Blackbox acceptance tests exercising `libs/crypto_execution` strictly through
/// its public API (`SCR-024`..`SCR-034`, `SCR-038`, `RB-23`..`RB-26`).

///|
fn default_suites() -> Array[@agentic_crypto_execution.SuiteActivation] {
  [
    { suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L },
    { suite: @ct.CryptoSuite::Sha256, activation_height: 1L },
    { suite: @ct.CryptoSuite::FrostEd25519, activation_height: 100L },
  ]
}

///|
fn keypair(label : String) -> (Bytes, Bytes, String) {
  let seed = @agentic_crypto_execution.derive_ed25519_seed(label)
  let pk = @agentic_crypto_execution.ed25519_public_key_from_seed(seed).unwrap()
  (seed, pk, @agentic_crypto_execution.bytes_to_hex(pk))
}

///|
fn make_ctx(
  profile_id : String,
  parent_root : @ct.Digest32,
  block_height : Int64,
  block_gas_cap : Int64,
  registered_keys : Map[String, Bytes],
) -> @agentic_crypto_execution.PrecheckContext {
  {
    chain_id: "selune-v030-mainnet",
    profile_id,
    verifier_id: "verifier-v030",
    parent_root,
    block_height,
    active_suites: default_suites(),
    registered_keys,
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
/// plus repeated identical transaction payload bytes in distinct slots.
test "SCR-024 SCR-027 SCR-028: out-of-order completions, absent-key create+delete, and repeated tx payloads" {
  let (q_seed, q_pk, _) = keypair("quint-default")
  let q_keys : Map[String, Bytes] = Map([])
  q_keys["qk0"] = q_pk
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L, q_keys)
  let raws = @agentic_crypto_execution.quint_fixture_raw_txs(ctx, q_seed)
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

  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedReused(slot=0, receipt~) =>
      assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 0 reused")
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
    _ => fail("expected slot 1 stale-version fallback")
  }
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=2,
      receipt~,
      reason=StaleVersionMismatch(key="x", expected=0L, actual=1L)
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected slot 2 fallback")
  }
  match coord.advance_cursor() {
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
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedReused(slot=4, receipt~) => {
      assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
      assert_eq(receipt.gas_charged, 3L)
    }
    _ => fail("expected slot 4 independently reusable")
  }
  match coord.advance_cursor() {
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

  // Repeated identical Account transfer payload in distinct slots (`SCR-024`)
  let (alice_seed, alice_pk, alice_pk_hex) = keypair("dup-alice")
  let (_, _, bob_pk_hex) = keypair("dup-bob")
  let acct_keys : Map[String, Bytes] = Map([])
  acct_keys["ak0"] = alice_pk
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "ak0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let acct_ctx = make_ctx(
    "account-v1",
    acct_parent.state_root(),
    10L,
    100L,
    acct_keys,
  )
  let xfer_payload = @agentic_crypto_execution.AccountTx::Transfer(
    from="alice",
    to="bob",
    to_pubkey_hex=bob_pk_hex,
    amount=10L,
    expected_nonce=0L,
    fee=1L,
    step_gas_charges=[2L],
  )
  let t0 = @agentic_crypto_execution.make_account_raw_tx(
    "dup-bytes",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    10L,
    2L,
    xfer_payload,
  )
  let t1 = @agentic_crypto_execution.make_account_raw_tx(
    "dup-bytes",
    1,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    10L,
    2L,
    xfer_payload,
  )
  let repeated_checked = @agentic_crypto_execution.public_precheck_batch(
    [t0, t1],
    acct_ctx,
  ).unwrap()
  let acct_profile = @agentic_crypto_execution.AccountProfile::new()
  let rep_serial = @agentic_crypto_execution.serial_reference_fold(
    acct_profile, acct_ctx, acct_parent, repeated_checked,
  )
  let rep_spec = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(2),
    2L,
    acct_profile,
    acct_ctx,
    test_artifact(),
    acct_parent,
    [t0, t1],
    default_limits(),
  ).unwrap()
  assert_eq(
    @agentic_crypto_execution.compare_observables(
      rep_serial,
      rep_spec.observables,
    ),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )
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
/// enforce one-time ticket consumption, seal cancellation, and idempotent publication.
test "SCR-025: handle copying type-checks while runtime registries enforce authority and consumption" {
  let (q_seed, q_pk, _) = keypair("scr025-quint")
  let keys : Map[String, Bytes] = Map([])
  keys["qk0"] = q_pk
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L, keys)
  let checked = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx, q_seed),
    ctx,
  ).unwrap()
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
  let block_copy = block
  let writer = @agentic_crypto_execution.BlockWriter::new(parent)
  match writer.publish(block) {
    @agentic_crypto_execution.PublishOutcome::Published(c1) =>
      assert_false(c1.is_idempotent_replay())
    _ => fail("expected first publish to succeed")
  }
  match writer.publish(block_copy) {
    @agentic_crypto_execution.PublishOutcome::Published(c2) =>
      assert_true(c2.is_idempotent_replay())
    _ => fail("expected copied sealed block to resolve idempotently")
  }
  assert_eq(writer.apply_count(), 1)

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
/// RB-24 HIGH regression:
/// (a) Swapping `raw.payload` changes canonical bytes & `payload_digest` and
///     invalidates the Ed25519 signature;
/// (b) Forging a tx without the sender's Ed25519 private key is REJECTED at
///     `public_precheck`;
/// (c) Signing with Mallory's own valid key and trying to spend Alice's UTXO or
///     Account is REJECTED with `BadAuthorization` via pubkey ownership binding!
test "RB-24 HIGH: swapping payload invalidates Ed25519 signature and changes digest; forgery without private key rejected" {
  let (alice_seed, alice_pk, alice_pk_hex) = keypair("rb24-alice")
  let (_, _, bob_pk_hex) = keypair("rb24-bob")
  let (mallory_seed, mallory_pk, mallory_pk_hex) = keypair("rb24-mallory")
  let keys : Map[String, Bytes] = Map([])
  keys["alice-k0"] = alice_pk
  keys["mallory-k0"] = mallory_pk

  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 500L,
        nonce: 0L,
        auth_key_id: "alice-k0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let acct_ctx = make_ctx(
    "account-v1",
    acct_parent.state_root(),
    10L,
    100L,
    keys,
  )
  let legit_raw = @agentic_crypto_execution.make_account_raw_tx(
    "tx-legit",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  let legit_checked = @agentic_crypto_execution.public_precheck(
    legit_raw, acct_ctx,
  ).unwrap()

  // (a) Swap payload to send 499 to mallory while keeping signature -> REJECTED!
  let swapped_payload = @agentic_crypto_execution.TxPayload::Account(
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="mallory",
      to_pubkey_hex=mallory_pk_hex,
      amount=499L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  let swapped_raw : @agentic_crypto_execution.RawTx = {
    ..legit_raw,
    payload: swapped_payload,
  }
  assert_true(
    @agentic_crypto_execution.public_precheck(swapped_raw, acct_ctx)
    is Err(@agentic_crypto_execution.PrecheckError::MalformedSignature(_)),
  )
  // Even if legitimately re-signed by Alice, payload_digest MUST differ!
  let resigned_swapped = @agentic_crypto_execution.sign_raw_tx(
    swapped_raw, acct_ctx, alice_seed,
  ).unwrap()
  let swapped_checked = @agentic_crypto_execution.public_precheck(
    resigned_swapped, acct_ctx,
  ).unwrap()
  assert_true(
    swapped_checked.payload_digest() != legit_checked.payload_digest(),
  )

  // Kill m24d: tampering tx_gas_limit invalidates signature!
  assert_true(
    @agentic_crypto_execution.public_precheck(
      { ..legit_raw, tx_gas_limit: legit_raw.tx_gas_limit + 1L },
      acct_ctx,
    )
    is Err(@agentic_crypto_execution.PrecheckError::MalformedSignature(_)),
  )
  // Kill m24e: tampering declared_reads or declared_writes invalidates signature!
  let bad_reads = legit_raw.declared_reads.copy()
  bad_reads.push("acct:mallory")
  assert_true(
    @agentic_crypto_execution.public_precheck(
      { ..legit_raw, declared_reads: bad_reads },
      acct_ctx,
    )
    is Err(@agentic_crypto_execution.PrecheckError::MalformedSignature(_)),
  )
  let bad_writes = legit_raw.declared_writes.copy()
  bad_writes.push("acct:mallory")
  assert_true(
    @agentic_crypto_execution.public_precheck(
      { ..legit_raw, declared_writes: bad_writes },
      acct_ctx,
    )
    is Err(@agentic_crypto_execution.PrecheckError::MalformedSignature(_)),
  )

  // (b) Forging without Alice's private key: Mallory signs with mallory_seed while claiming alice-k0!
  let forged_sig_raw = @agentic_crypto_execution.sign_raw_tx(
    legit_raw, acct_ctx, mallory_seed,
  ).unwrap()
  // sender_pubkey_hex is mallory's pubkey while auth_key_id is alice-k0 -> SignerKeyMismatch!
  assert_eq(
    @agentic_crypto_execution.public_precheck(forged_sig_raw, acct_ctx),
    Err(@agentic_crypto_execution.PrecheckError::SignerKeyMismatch),
  )
  // Even if Mallory sets sender_pubkey_hex = alice_pk_hex with mallory's signature -> MalformedSignature!
  let forged_sig_same_pk : @agentic_crypto_execution.RawTx = {
    ..forged_sig_raw,
    sender_pubkey_hex: alice_pk_hex,
  }
  assert_true(
    @agentic_crypto_execution.public_precheck(forged_sig_same_pk, acct_ctx)
    is Err(@agentic_crypto_execution.PrecheckError::MalformedSignature(_)),
  )
  // Unknown signer key rejected!
  assert_eq(
    @agentic_crypto_execution.public_precheck(
      { ..legit_raw, auth_key_id: "ghost-key" },
      acct_ctx,
    ),
    Err(@agentic_crypto_execution.PrecheckError::UnknownSignerKey("ghost-key")),
  )

  // (c) Mallory signs validly with mallory_seed/mallory-k0, claims sender="alice" to steal Alice's UTXO!
  let utxo_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.utxo_key("u0"),
      @agentic_crypto_execution.encode_utxo_value("alice", alice_pk_hex, 100L),
    ),
  ])
  let utxo_ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 10L, 100L, keys)
  let steal_utxo = @agentic_crypto_execution.make_utxo_raw_tx(
    "steal-u0",
    0,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "mallory-k0",
    mallory_seed,
    20L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "u1",
          owner: "mallory",
          owner_pubkey_hex: mallory_pk_hex,
          amount: 95L,
        },
      ],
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
  let steal_checked = @agentic_crypto_execution.public_precheck(
    steal_utxo, utxo_ctx,
  ).unwrap()
  let u_obs = @agentic_crypto_execution.serial_reference_fold(
    @agentic_crypto_execution.UtxoProfile::new(),
    utxo_ctx,
    utxo_parent,
    [steal_checked],
  )
  assert_eq(
    u_obs.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::BadAuthorization,
  )
  assert_eq(u_obs.state_root, utxo_parent.state_root())
}

///|
/// RB-25 HIGH regression:
/// (a) UTXO input 100 with outputs `[Int64::max_value, Int64::max_value, 97]`
///     and fee `5` -> REJECTED (no Int64 wraparound coin minting);
/// (b) `base_gas = -50` followed by `60` under cap `20` -> REJECTED;
/// (c) Account balance overflow -> REJECTED.
test "RB-25 HIGH: Int64 wraparound minting and negative gas evasion are rejected" {
  let (alice_seed, alice_pk, alice_pk_hex) = keypair("rb25-alice")
  let (_, _, bob_pk_hex) = keypair("rb25-bob")
  let keys : Map[String, Bytes] = Map([])
  keys["alice-k0"] = alice_pk

  // (a) Exact RB-25 UTXO wraparound PoC: input 100, outputs [I64_MAX, I64_MAX, 97], fee 5!
  let utxo_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.utxo_key("u0"),
      @agentic_crypto_execution.encode_utxo_value("alice", alice_pk_hex, 100L),
    ),
  ])
  let utxo_ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 10L, 100L, keys)
  let wrap_tx = @agentic_crypto_execution.make_utxo_raw_tx(
    "rb25-wraparound",
    0,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    20L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "mint1",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: @agentic_crypto_execution.I64_MAX,
        },
        {
          utxo_id: "mint2",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: @agentic_crypto_execution.I64_MAX,
        },
        {
          utxo_id: "mint3",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: 97L,
        },
      ],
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
  let wrap_checked = @agentic_crypto_execution.public_precheck(
    wrap_tx, utxo_ctx,
  ).unwrap()
  let wrap_serial = @agentic_crypto_execution.serial_reference_fold(
    @agentic_crypto_execution.UtxoProfile::new(),
    utxo_ctx,
    utxo_parent,
    [wrap_checked],
  )
  assert_eq(
    wrap_serial.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::InvalidTransaction,
  )
  assert_eq(wrap_serial.state_root, utxo_parent.state_root())

  let wrap_spec = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(2),
    250L,
    @agentic_crypto_execution.UtxoProfile::new(),
    utxo_ctx,
    test_artifact(),
    utxo_parent,
    [wrap_tx],
    default_limits(),
  ).unwrap()
  assert_eq(
    @agentic_crypto_execution.compare_observables(
      wrap_serial,
      wrap_spec.observables,
    ),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )
  assert_eq(wrap_spec.observables.state_root, utxo_parent.state_root())

  // (b) Exact RB-25 negative gas evasion PoC: base_gas = -50 followed by step 60 under cap 20!
  let neg_gas_ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 10L, 20L, keys)
  let neg_gas_tx = @agentic_crypto_execution.make_utxo_raw_tx(
    "rb25-neg-gas",
    0,
    neg_gas_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    20L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "u1",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: 95L,
        },
      ],
      fee: 5L,
      base_gas: -50L,
      step_gas_charges: [60L],
      extra_undeclared_write: None,
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    },
  )
  assert_true(
    @agentic_crypto_execution.public_precheck(neg_gas_tx, neg_gas_ctx)
    is Err(@agentic_crypto_execution.PrecheckError::InvalidGasComponent(_)),
  )

  // (c) Account balance overflow on recipient (`I64_MAX - 5` + `10`) -> REJECTED!
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "alice-k0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
    (
      @agentic_crypto_execution.account_key("bob"),
      @agentic_crypto_execution.encode_account_record({
        balance: @agentic_crypto_execution.I64_MAX - 5L,
        nonce: 0L,
        auth_key_id: "bob-k0",
        owner_pubkey_hex: bob_pk_hex,
      }),
    ),
  ])
  let acct_ctx = make_ctx(
    "account-v1",
    acct_parent.state_root(),
    10L,
    100L,
    keys,
  )
  let ovf_acct = @agentic_crypto_execution.make_account_raw_tx(
    "rb25-acct-ovf",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  let ovf_checked = @agentic_crypto_execution.public_precheck(
    ovf_acct, acct_ctx,
  ).unwrap()
  let ovf_obs = @agentic_crypto_execution.serial_reference_fold(
    @agentic_crypto_execution.AccountProfile::new(),
    acct_ctx,
    acct_parent,
    [ovf_checked],
  )
  assert_eq(
    ovf_obs.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::InvalidTransaction,
  )
  assert_eq(ovf_obs.state_root, acct_parent.state_root())
}

///|
/// SCR-026: Immutable prechecks, wrong chain/profile/verifier/parent/suite,
/// earlier-slot Ed25519 key rotation, suite activation crossing, and serial routing
/// for incomplete state-dependent auth observations.
test "SCR-026: immutable prechecks, Ed25519 key rotation, suite activation crossing, and incomplete auth serial routing" {
  let (old_seed, old_pk, old_pk_hex) = keypair("scr026-alice-old")
  let (new_seed, new_pk, new_pk_hex) = keypair("scr026-alice-new")
  let (_, _, bob_pk_hex) = keypair("scr026-bob")
  let keys : Map[String, Bytes] = Map([])
  keys["k-old"] = old_pk
  keys["k-new"] = new_pk

  let parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 500L,
        nonce: 0L,
        auth_key_id: "k-old",
        owner_pubkey_hex: old_pk_hex,
      }),
    ),
  ])
  let ctx = make_ctx("account-v1", parent.state_root(), 10L, 100L, keys)
  let good_raw = @agentic_crypto_execution.make_account_raw_tx(
    "t0",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "k-old",
    old_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  assert_eq(
    @agentic_crypto_execution.public_precheck(
      { ..good_raw, chain_id: "wrong-chain" },
      ctx,
    ),
    Err(
      @agentic_crypto_execution.PrecheckError::WrongChain(
        expected="selune-v030-mainnet",
        actual="wrong-chain",
      ),
    ),
  )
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

  let r0 = @agentic_crypto_execution.make_account_raw_tx(
    "rot",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "k-old",
    old_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::RotateKey(
      account="alice",
      expected_nonce=0L,
      new_key_id="k-new",
      new_pubkey_hex=new_pk_hex,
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
    old_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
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
    new_seed,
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
    new_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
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
    new_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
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

  for s = 0; s < 5; s = s + 1 {
    let t = coord.dispatch_speculation(s, "peer-0").unwrap()
    let rep = coord.execute_worker(t)
    let out = coord.deliver_reply(rep)
    if s == 4 {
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
  let _ = coord.advance_cursor()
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
  let _ = coord.advance_cursor()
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
  let (sys_seed, sys_pk, _) = keypair("scr027-sys")
  let keys : Map[String, Bytes] = Map([])
  keys["k0"] = sys_pk
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    ("slot:a", b"v0"),
    ("slot:b", b"v0"),
  ])
  let ctx = make_ctx("account-v1", parent.state_root(), 10L, 100L, keys)
  let r0 = @agentic_crypto_execution.make_account_raw_tx(
    "m0",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "k0",
    sys_seed,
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
    sys_seed,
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
    sys_seed,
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
    sys_seed,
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
    sys_seed,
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

  assert_eq(
    coord.dispatch_speculation(3, "peer-0"),
    Err(@agentic_crypto_execution.AdmissionDenial::SerialOnlySlot),
  )
  assert_eq(
    coord.dispatch_speculation(4, "peer-0"),
    Err(@agentic_crypto_execution.AdmissionDenial::SerialOnlySlot),
  )
  for s = 0; s < 3; s = s + 1 {
    let t = coord.dispatch_speculation(s, "peer-0").unwrap()
    let _ = coord.deliver_reply(coord.execute_worker(t))
  }
  let _ = coord.advance_cursor()
  match coord.advance_cursor() {
    @agentic_crypto_execution.AdvanceOutcome::AdvancedInlineFallback(
      slot=1,
      receipt~,
      reason=StaleVersionMismatch(key="slot:b", expected=0L, actual=1L)
    ) => assert_eq(receipt.outcome, @agentic_crypto_execution.ProtocolOutcome::Applied)
    _ => fail("expected blind write slot 1 invalidation on slot:b")
  }
  let _ = coord.advance_cursor()
  assert_eq(
    coord.receipts()[2].outcome,
    @agentic_crypto_execution.ProtocolOutcome::UndeclaredWrite,
  )
  assert_false(coord.staged_store_snapshot().is_present("slot:undeclared"))
  let _ = coord.advance_cursor()
  let _ = coord.advance_cursor()
  let block = coord.seal().unwrap()
  assert_eq(block.state_root(), serial_ref.state_root)
  assert_eq(block.receipt_root(), serial_ref.receipt_root)
}

///|
/// SCR-028 + SCR-030: Saturated pool admission limits, drain-on-cancel, and head
/// progress via coordinator reserve.
test "SCR-028 SCR-030: saturated pool admission limits, drain-on-cancel, and head progress via coordinator reserve" {
  let (q_seed, q_pk, _) = keypair("scr030-quint")
  let keys : Map[String, Bytes] = Map([])
  keys["qk0"] = q_pk
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L, keys)
  let checked = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx, q_seed),
    ctx,
  ).unwrap()
  let profile = @agentic_crypto_execution.QuintFixtureProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx, parent, checked,
  )
  let tx_len = checked[0].payload_bytes().length()

  let tight_limits : @agentic_crypto_execution.SchedulerLimits = {
    max_items: 2,
    max_bytes: tx_len * 3,
    max_snapshots: 2,
    max_work_units: 5L,
    max_per_peer_items: 1,
    max_per_peer_bytes: tx_len * 2,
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

  assert_eq(
    coord.dispatch_speculation(5, "peer-a"),
    Err(@agentic_crypto_execution.AdmissionDenial::ProducerQueueLimit),
  )
  let t1 = coord.dispatch_speculation(1, "peer-a").unwrap()
  assert_eq(
    coord.dispatch_speculation(2, "peer-a"),
    Err(@agentic_crypto_execution.AdmissionDenial::PerPeerItemLimit),
  )
  assert_eq(
    coord.dispatch_speculation(4, "peer-b"),
    Err(@agentic_crypto_execution.AdmissionDenial::WorkUnitLimit),
  )
  let t2 = coord.dispatch_speculation(2, "peer-b").unwrap()
  assert_eq(coord.reserved_items(), 2)
  assert_eq(coord.reserved_work(), 5L)
  assert_eq(
    coord.dispatch_speculation(0, "peer-c"),
    Err(@agentic_crypto_execution.AdmissionDenial::GlobalItemLimit),
  )

  assert_true(coord.cancel_worker(t2))
  assert_eq(coord.draining_count(), 1)
  assert_eq(coord.reserved_items(), 2)
  assert_eq(coord.reserved_work(), 5L)
  assert_eq(
    coord.dispatch_speculation(3, "peer-c"),
    Err(@agentic_crypto_execution.AdmissionDenial::GlobalItemLimit),
  )

  let _ = coord.deliver_reply(coord.execute_worker(t1))
  assert_true(coord.check_budget_invariants())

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
  assert_true(coord.confirm_worker_quiescence(t2))
  assert_eq(coord.draining_count(), 0)
  assert_eq(coord.reserved_items(), 0)

  for _i = 2; _i < 6; _i = _i + 1 {
    let _ = coord.advance_cursor()
    assert_true(coord.check_budget_invariants())
  }
  let block = coord.seal().unwrap()
  assert_eq(block.state_root(), serial_ref.state_root)
  assert_eq(block.receipt_root(), serial_ref.receipt_root)
  assert_eq(block.total_gas(), serial_ref.total_gas)

  // Verify GlobalByteLimit, PerPeerByteLimit, and SnapshotLimit denials
  let byte_limits : @agentic_crypto_execution.SchedulerLimits = {
    max_items: 8,
    max_bytes: tx_len + 10,
    max_snapshots: 8,
    max_work_units: 100L,
    max_per_peer_items: 8,
    max_per_peer_bytes: tx_len + 10,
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
  let _ = c_bytes.dispatch_speculation(0, "p1").unwrap()
  assert_eq(
    c_bytes.dispatch_speculation(1, "p2"),
    Err(@agentic_crypto_execution.AdmissionDenial::GlobalByteLimit),
  )
  let c_pbytes = @agentic_crypto_execution.Coordinator::new(
    32L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    { ..byte_limits, max_bytes: tx_len * 10, max_per_peer_bytes: tx_len + 10 },
  ).unwrap()
  let _ = c_pbytes.dispatch_speculation(0, "p1").unwrap()
  assert_eq(
    c_pbytes.dispatch_speculation(1, "p1"),
    Err(@agentic_crypto_execution.AdmissionDenial::PerPeerByteLimit),
  )
  let c_snap = @agentic_crypto_execution.Coordinator::new(
    33L,
    profile,
    ctx,
    test_artifact(),
    parent,
    checked,
    {
      ..byte_limits,
      max_bytes: tx_len * 10,
      max_per_peer_bytes: tx_len * 10,
      max_snapshots: 1,
    },
  ).unwrap()
  let _ = c_snap.dispatch_speculation(0, "p1").unwrap()
  assert_eq(
    c_snap.dispatch_speculation(1, "p2"),
    Err(@agentic_crypto_execution.AdmissionDenial::SnapshotLimit),
  )
}

///|
/// SCR-029: Exact gas boundary (+/- 1), VM step crossing remaining block allowance
/// while fitting tx budget, durable parent preservation, and wall-clock operational
/// fault separation.
test "SCR-029: exact gas boundary +/- 1, VM step over remaining block allowance, and wall-clock operational separation" {
  let (q_seed, q_pk, _) = keypair("scr029-quint")
  let q_keys : Map[String, Bytes] = Map([])
  q_keys["qk0"] = q_pk
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let profile = @agentic_crypto_execution.QuintFixtureProfile::new()

  let ctx_exact = make_ctx(
    "quint-fixture-v1",
    parent.state_root(),
    10L,
    14L,
    q_keys,
  )
  let raws_exact = @agentic_crypto_execution.quint_fixture_raw_txs(
    ctx_exact, q_seed,
  )
  let checked_exact = @agentic_crypto_execution.public_precheck_batch(
    raws_exact, ctx_exact,
  ).unwrap()
  let ref_exact = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx_exact, parent, checked_exact,
  )
  let res_exact = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(3),
    40L,
    profile,
    ctx_exact,
    test_artifact(),
    parent,
    raws_exact,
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
  assert_true(res_exact.operational_event_count > 0)

  let ctx_over = make_ctx(
    "quint-fixture-v1",
    parent.state_root(),
    10L,
    13L,
    q_keys,
  )
  let raws_over = @agentic_crypto_execution.quint_fixture_raw_txs(
    ctx_over, q_seed,
  )
  let checked_over = @agentic_crypto_execution.public_precheck_batch(
    raws_over, ctx_over,
  ).unwrap()
  let ref_over = @agentic_crypto_execution.serial_reference_fold(
    profile, ctx_over, parent, checked_over,
  )
  let res_over = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(3),
    41L,
    profile,
    ctx_over,
    test_artifact(),
    parent,
    raws_over,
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

  let (alice_seed, alice_pk, alice_pk_hex) = keypair("scr029-alice")
  let (_, _, bob_pk_hex) = keypair("scr029-bob")
  let a_keys : Map[String, Bytes] = Map([])
  a_keys["ak0"] = alice_pk
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 200L,
        nonce: 0L,
        auth_key_id: "ak0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let acct_ctx = make_ctx(
    "account-v1",
    acct_parent.state_root(),
    10L,
    10L,
    a_keys,
  )
  let t0 = @agentic_crypto_execution.make_account_raw_tx(
    "g0",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[5L],
    ),
  )
  let t1 = @agentic_crypto_execution.make_account_raw_tx(
    "g1-crosses-block",
    1,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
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
  let coord = @agentic_crypto_execution.Coordinator::new(
    42L,
    @agentic_crypto_execution.AccountProfile::new(),
    acct_ctx,
    test_artifact(),
    acct_parent,
    checked_vm,
    default_limits(),
  ).unwrap()
  let tk0 = coord.dispatch_speculation(0, "peer-0").unwrap()
  let timeout_reply = @agentic_crypto_execution.WorkerReply::faulted(
    tk0,
    @agentic_crypto_execution.WorkerFault::WallClockTimeout(elapsed_ms=5000L),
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

  let _ = coord.advance_cursor()
  assert_eq(coord.staged_gas(), 7L)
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
/// SCR-031: Stale/replaced slot reply, duplicate reply, cross-coordinator and
/// cross-epoch replies discarded without mutating active replacement reservation.
test "SCR-031: stale/replaced slot reply, duplicate reply, and cross-coordinator/epoch tickets discarded safely" {
  let (q_seed, q_pk, _) = keypair("scr031-quint")
  let keys : Map[String, Bytes] = Map([])
  keys["qk0"] = q_pk
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L, keys)
  let checked = @agentic_crypto_execution.public_precheck_batch(
    @agentic_crypto_execution.quint_fixture_raw_txs(ctx, q_seed),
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

  let old_ticket = coord.dispatch_speculation(0, "peer-a").unwrap()
  let old_reply = coord.execute_worker(old_ticket)
  assert_true(coord.cancel_worker(old_ticket))
  let new_ticket = coord.dispatch_speculation(0, "peer-b").unwrap()
  assert_eq(old_ticket.attempt_id(), 1L)
  assert_eq(new_ticket.attempt_id(), 2L)

  let snap_cursor = coord.cursor()
  let snap_gas = coord.staged_gas()
  let snap_root = coord.staged_store_snapshot().state_root()
  let snap_receipts = coord.receipts()

  assert_eq(
    coord.deliver_reply(old_reply),
    @agentic_crypto_execution.CompletionOutcome::DrainedAndDiscarded(
      ticket_id=old_ticket.ticket_id(),
    ),
  )
  assert_true(coord.is_ticket_live(new_ticket.ticket_id()))
  assert_eq(coord.ready_count(), 0)
  assert_eq(
    coord.deliver_reply(old_reply),
    @agentic_crypto_execution.CompletionOutcome::Discarded(
      reason=@agentic_crypto_execution.DiscardReason::UnknownOrConsumedTicket,
    ),
  )

  // Cross-coordinator ticket discarded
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

  assert_true(coord.is_ticket_live(new_ticket.ticket_id()))
  assert_eq(coord.cursor(), snap_cursor)
  assert_eq(coord.staged_gas(), snap_gas)
  assert_eq(coord.staged_store_snapshot().state_root(), snap_root)
  assert_eq(coord.receipts(), snap_receipts)

  let valid_new_reply = coord.execute_worker(new_ticket)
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
/// Test-only external DurableStorageAdapter verifying RB-26 adapter-boundary
/// fault handling without any public fault flag on BlockWriter!
struct TestAdapterWithBoundaryFault {
  mut store : @agentic_crypto_execution.StateStore
  mut root : @ct.Digest32
  mut receipt_root : @ct.Digest32
  mut block_id : @ct.Digest32?
  mut cursor : Int
  mut seq : Int64
  mut applies : Int
  committed : Map[String, @agentic_crypto_execution.CommittedBlock]
  mut next_res : @agentic_crypto_execution.AdapterCommitResult
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with durable_root(
  self,
) {
  self.root
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with durable_receipt_root(
  self,
) {
  self.receipt_root
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with durable_block_id(
  self,
) {
  self.block_id
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with durable_cursor(
  self,
) {
  self.cursor
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with commit_seq(
  self,
) {
  self.seq
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with apply_count(
  self,
) {
  self.applies
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with pinned_snapshot(
  self,
) {
  self.store.clone()
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with lookup_committed(
  self,
  bid_hex,
) {
  self.committed.get(bid_hex)
}

///|
impl @agentic_crypto_execution.DurableStorageAdapter for TestAdapterWithBoundaryFault with atomic_commit(
  self,
  committed,
  next_store,
) {
  let mode = self.next_res
  self.next_res = @agentic_crypto_execution.AdapterCommitResult::Committed
  match mode {
    @agentic_crypto_execution.AdapterCommitResult::Committed
    | @agentic_crypto_execution.AdapterCommitResult::LostAckAfterCommit => {
      self.seq = committed.commit_seq()
      self.store = next_store.clone()
      self.root = committed.state_root()
      self.receipt_root = committed.receipt_root()
      self.block_id = Some(committed.block_id())
      self.cursor = committed.cursor()
      self.applies = self.applies + 1
      self.committed[committed.block_id().to_hex()] = committed
      mode
    }
    _ => mode
  }
}

///|
/// SCR-033 + SCR-038 + RB-26: UTXO and Account profiles match serial reference
/// across genuinely distinct Serial, ParallelPrecheck(3), and Speculative modes,
/// plus late worker reply and adapter-boundary ambiguous commit recovery.
test "SCR-033 SCR-038 RB-26: UTXO and Account profiles match serial reference across distinct ParallelPrecheck & Speculative modes" {
  let (alice_seed, alice_pk, alice_pk_hex) = keypair("u-alice")
  let (bob_seed, bob_pk, bob_pk_hex) = keypair("u-bob")
  let (carol_seed, carol_pk, carol_pk_hex) = keypair("u-carol")
  let (_, _, dave_pk_hex) = keypair("u-dave")
  let (_, _, erin_pk_hex) = keypair("u-erin")
  let (_, _, mallory_pk_hex) = keypair("u-mallory")
  let keys : Map[String, Bytes] = Map([])
  keys["alice-k0"] = alice_pk
  keys["bob-k0"] = bob_pk
  keys["carol-k0"] = carol_pk

  let utxo_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.utxo_key("u0"),
      @agentic_crypto_execution.encode_utxo_value("alice", alice_pk_hex, 100L),
    ),
    (
      @agentic_crypto_execution.utxo_key("u1"),
      @agentic_crypto_execution.encode_utxo_value("carol", carol_pk_hex, 80L),
    ),
  ])
  let utxo_ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 20L, 100L, keys)
  let u_tx0 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx0-create-u2",
    0,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    10L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "u2",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: 95L,
        },
      ],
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
  let u_tx1 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx1-spend-u2",
    1,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "bob",
    "bob-k0",
    bob_seed,
    10L,
    3L,
    {
      inputs: ["u2"],
      outputs: [
        {
          utxo_id: "u3",
          owner: "dave",
          owner_pubkey_hex: dave_pk_hex,
          amount: 90L,
        },
      ],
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
  let u_tx2 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx2-independent",
    2,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "carol",
    "carol-k0",
    carol_seed,
    10L,
    2L,
    {
      inputs: ["u1"],
      outputs: [
        {
          utxo_id: "u4",
          owner: "erin",
          owner_pubkey_hex: erin_pk_hex,
          amount: 75L,
        },
      ],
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
  let u_tx3 = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-tx3-double-spend",
    3,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    10L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "u5",
          owner: "mallory",
          owner_pubkey_hex: mallory_pk_hex,
          amount: 95L,
        },
      ],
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
  let u_raws = [u_tx0, u_tx1, u_tx2, u_tx3]
  let utxo_checked = @agentic_crypto_execution.public_precheck_batch(
    u_raws, utxo_ctx,
  ).unwrap()
  let utxo_prof = @agentic_crypto_execution.UtxoProfile::new()
  let utxo_serial = @agentic_crypto_execution.serial_reference_fold(
    utxo_prof, utxo_ctx, utxo_parent, utxo_checked,
  )
  assert_eq(
    utxo_serial.receipts[3].outcome,
    @agentic_crypto_execution.ProtocolOutcome::DoubleSpend,
  )

  // Verify ParallelPrecheck(3) is genuinely distinct from Serial (different lane count,
  // distinct verified per-lane digests, and replay enforcement rejecting serial/tampered events!)
  let serial_run = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::Serial,
    100L,
    utxo_prof,
    utxo_ctx,
    test_artifact(),
    utxo_parent,
    u_raws,
    default_limits(),
  ).unwrap()
  let pp_run = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::ParallelPrecheck(3),
    101L,
    utxo_prof,
    utxo_ctx,
    test_artifact(),
    utxo_parent,
    u_raws,
    default_limits(),
  ).unwrap()
  assert_eq(serial_run.precheck_lanes_used, 1)
  assert_eq(serial_run.precheck_lane_digests.length(), 0)
  assert_eq(pp_run.precheck_lanes_used, 3)
  assert_eq(pp_run.precheck_lane_digests.length(), 3)
  assert_eq(pp_run.ed25519_verifications, 4)
  assert_true(serial_run.events != pp_run.events)
  assert_eq(
    @agentic_crypto_execution.compare_observables(
      utxo_serial,
      pp_run.observables,
    ),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )
  // Also verify run_execution_mode(ParallelPrecheck(3)) runs lane-partitioned digest verification
  let pp_checked_run = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::ParallelPrecheck(3),
    102L,
    utxo_prof,
    utxo_ctx,
    test_artifact(),
    utxo_parent,
    utxo_checked,
    default_limits(),
  ).unwrap()
  assert_eq(pp_checked_run.precheck_lane_digests, pp_run.precheck_lane_digests)
  assert_eq(
    @agentic_crypto_execution.compare_observables(
      utxo_serial,
      pp_checked_run.observables,
    ),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )
  // RB-26 Bullet 1 mutation killer: replaying Serial events under ParallelPrecheck(3) MUST FAIL!
  assert_true(
    @agentic_crypto_execution.replay_schedule(
      @agentic_crypto_execution.ExecutionMode::ParallelPrecheck(3),
      103L,
      utxo_prof,
      utxo_ctx,
      test_artifact(),
      utxo_parent,
      utxo_checked,
      default_limits(),
      serial_run.events,
    )
    is Err(@ct.ProtocolErrorCode::BoundaryMismatch),
  )
  // Tampering any lane digest on PrecheckLaneComplete MUST FAIL replay with BoundaryMismatch!
  let tampered_events = pp_run.events.copy()
  tampered_events[0] = @agentic_crypto_execution.ScheduleEvent::PrecheckLaneComplete(
    lane_id=2,
    worker_count=3,
    verified_slots=1,
    lane_digest=@ct.Digest32::zero(),
  )
  assert_true(
    @agentic_crypto_execution.replay_schedule(
      @agentic_crypto_execution.ExecutionMode::ParallelPrecheck(3),
      104L,
      utxo_prof,
      utxo_ctx,
      test_artifact(),
      utxo_parent,
      utxo_checked,
      default_limits(),
      tampered_events,
    )
    is Err(@ct.ProtocolErrorCode::BoundaryMismatch),
  )

  let modes : Array[@agentic_crypto_execution.ExecutionMode] = [
    @agentic_crypto_execution.ExecutionMode::Serial,
    @agentic_crypto_execution.ExecutionMode::ParallelPrecheck(3),
    @agentic_crypto_execution.ExecutionMode::SpeculativeInOrder(2),
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(3),
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(4),
  ]
  for m_idx = 0; m_idx < modes.length(); m_idx = m_idx + 1 {
    let res = @agentic_crypto_execution.run_raw_execution_mode(
      modes[m_idx],
      110L + m_idx.to_int64(),
      utxo_prof,
      utxo_ctx,
      test_artifact(),
      utxo_parent,
      u_raws,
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

  // === Account Profile across all 5 modes ===
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 200L,
        nonce: 0L,
        auth_key_id: "alice-k0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
    (
      @agentic_crypto_execution.account_key("carol"),
      @agentic_crypto_execution.encode_account_record({
        balance: 150L,
        nonce: 0L,
        auth_key_id: "carol-k0",
        owner_pubkey_hex: carol_pk_hex,
      }),
    ),
  ])
  let acct_ctx = make_ctx(
    "account-v1",
    acct_parent.state_root(),
    20L,
    100L,
    keys,
  )
  let a_raws = [
    @agentic_crypto_execution.make_account_raw_tx(
      "a-tx0-fund-bob",
      0,
      acct_ctx,
      @ct.CryptoSuite::Ed25519Pure,
      "alice",
      "alice-k0",
      alice_seed,
      10L,
      2L,
      @agentic_crypto_execution.AccountTx::Transfer(
        from="alice",
        to="bob",
        to_pubkey_hex=bob_pk_hex,
        amount=80L,
        expected_nonce=0L,
        fee=2L,
        step_gas_charges=[2L],
      ),
    ),
    @agentic_crypto_execution.make_account_raw_tx(
      "a-tx1-bob-to-dave",
      1,
      acct_ctx,
      @ct.CryptoSuite::Ed25519Pure,
      "bob",
      "bob-k0",
      bob_seed,
      10L,
      2L,
      @agentic_crypto_execution.AccountTx::Transfer(
        from="bob",
        to="dave",
        to_pubkey_hex=dave_pk_hex,
        amount=30L,
        expected_nonce=0L,
        fee=1L,
        step_gas_charges=[2L],
      ),
    ),
    @agentic_crypto_execution.make_account_raw_tx(
      "a-tx2-independent",
      2,
      acct_ctx,
      @ct.CryptoSuite::Ed25519Pure,
      "carol",
      "carol-k0",
      carol_seed,
      10L,
      2L,
      @agentic_crypto_execution.AccountTx::Transfer(
        from="carol",
        to="erin",
        to_pubkey_hex=erin_pk_hex,
        amount=40L,
        expected_nonce=0L,
        fee=1L,
        step_gas_charges=[2L],
      ),
    ),
    @agentic_crypto_execution.make_account_raw_tx(
      "a-tx3-bad-nonce",
      3,
      acct_ctx,
      @ct.CryptoSuite::Ed25519Pure,
      "alice",
      "alice-k0",
      alice_seed,
      10L,
      2L,
      @agentic_crypto_execution.AccountTx::Transfer(
        from="alice",
        to="erin",
        to_pubkey_hex=erin_pk_hex,
        amount=10L,
        expected_nonce=0L,
        fee=1L,
        step_gas_charges=[2L],
      ),
    ),
  ]
  let acct_checked = @agentic_crypto_execution.public_precheck_batch(
    a_raws, acct_ctx,
  ).unwrap()
  let acct_prof = @agentic_crypto_execution.AccountProfile::new()
  let acct_serial = @agentic_crypto_execution.serial_reference_fold(
    acct_prof, acct_ctx, acct_parent, acct_checked,
  )
  assert_eq(
    acct_serial.receipts[3].outcome,
    @agentic_crypto_execution.ProtocolOutcome::InvalidNonce,
  )
  for m_idx = 0; m_idx < modes.length(); m_idx = m_idx + 1 {
    let res = @agentic_crypto_execution.run_raw_execution_mode(
      modes[m_idx],
      200L + m_idx.to_int64(),
      acct_prof,
      acct_ctx,
      test_artifact(),
      acct_parent,
      a_raws,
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

  // === Late worker reply + adapter-boundary ambiguous commit via DurableStorageAdapter ===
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
  let adapter : TestAdapterWithBoundaryFault = {
    store: utxo_parent.clone(),
    root: utxo_parent.state_root(),
    receipt_root: @agentic_crypto_execution.compute_receipt_root([]),
    block_id: None,
    cursor: 0,
    seq: 0L,
    applies: 0,
    committed: Map([]),
    next_res: @agentic_crypto_execution.AdapterCommitResult::LostAckAfterCommit,
  }
  let writer = @agentic_crypto_execution.BlockWriter::with_adapter(adapter)
  let reader_before = writer.pinned_snapshot()
  assert_eq(
    writer.publish(block),
    @agentic_crypto_execution.PublishOutcome::AmbiguousCommitLostAck(
      block_id=block.block_id(),
    ),
  )
  assert_eq(writer.durable_root(), utxo_serial.state_root)
  assert_eq(writer.apply_count(), 1)
  assert_eq(reader_before.state_root(), utxo_parent.state_root())
  match writer.publish(block) {
    @agentic_crypto_execution.PublishOutcome::Published(committed) =>
      assert_true(committed.is_idempotent_replay())
    _ => fail("expected idempotent resolution of ambiguous commit")
  }
  assert_eq(writer.apply_count(), 1)
}

///|
/// SCR-034 + RB-26: Speculation admission gate evaluates caller-supplied
/// benchmark samples (harness/fixture timing inputs) + real observed
/// evaluation/fallback counts across Independent, Mixed, and HotKey workloads,
/// and enforces overflow/truncation-safe `bps_ratio` bounds.
test "SCR-034 RB-26: speculation gate evaluates caller-supplied benchmark samples + observed eval counts; rejects truncation overflow & missing samples" {
  let prof = @agentic_crypto_execution.AccountProfile::new()
  let keys : Map[String, Bytes] = Map([])
  let seeds : Array[Bytes] = []
  let pk_hexes : Array[String] = []
  let ind_entries : Array[(String, Bytes)] = []
  for i = 0; i < 6; i = i + 1 {
    let name = "u" + i.to_string()
    let (s, pk, pk_h) = keypair("gate-" + name)
    seeds.push(s)
    pk_hexes.push(pk_h)
    keys[name + "-k0"] = pk
    ind_entries.push(
      (
        @agentic_crypto_execution.account_key(name),
        @agentic_crypto_execution.encode_account_record({
          balance: 100L,
          nonce: 0L,
          auth_key_id: name + "-k0",
          owner_pubkey_hex: pk_h,
        }),
      ),
    )
  }
  let (hot_seed, hot_pk, hot_pk_hex) = keypair("gate-hot")
  keys["hot-k0"] = hot_pk
  let (_, _, sink_pk_hex) = keypair("gate-sink")

  let ind_parent = @agentic_crypto_execution.StateStore::from_entries(
    ind_entries,
  )
  let ind_ctx = make_ctx("account-v1", ind_parent.state_root(), 10L, 1000L, keys)
  let ind_txs : Array[@agentic_crypto_execution.RawTx] = []
  for i = 0; i < 6; i = i + 1 {
    let s = "u" + i.to_string()
    ind_txs.push(
      @agentic_crypto_execution.make_account_raw_tx(
        "ind-" + i.to_string(),
        i,
        ind_ctx,
        @ct.CryptoSuite::Ed25519Pure,
        s,
        s + "-k0",
        seeds[i],
        20L,
        4L,
        @agentic_crypto_execution.AccountTx::Transfer(
          from=s,
          to="dst" + i.to_string(),
          to_pubkey_hex=sink_pk_hex,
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

  let hot_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("hot"),
      @agentic_crypto_execution.encode_account_record({
        balance: 1000L,
        nonce: 0L,
        auth_key_id: "hot-k0",
        owner_pubkey_hex: hot_pk_hex,
      }),
    ),
  ])
  let hot_ctx = make_ctx("account-v1", hot_parent.state_root(), 10L, 1000L, keys)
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
        hot_seed,
        20L,
        4L,
        @agentic_crypto_execution.AccountTx::Transfer(
          from="hot",
          to="sink",
          to_pubkey_hex=sink_pk_hex,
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

  // Mixed workload class: 5 independent transfers + 1 colliding transfer on u0
  let mix_parent = @agentic_crypto_execution.StateStore::from_entries(
    ind_entries,
  )
  let mix_ctx = make_ctx("account-v1", mix_parent.state_root(), 10L, 1000L, keys)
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
        seeds[i],
        20L,
        4L,
        @agentic_crypto_execution.AccountTx::Transfer(
          from=s,
          to="m" + i.to_string(),
          to_pubkey_hex=sink_pk_hex,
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
      seeds[0],
      20L,
      4L,
      @agentic_crypto_execution.AccountTx::Transfer(
        from="u0",
        to="m5",
        to_pubkey_hex=sink_pk_hex,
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

  let ind_sample : @agentic_crypto_execution.MeasuredBenchmarkSample = {
    case_name: "independent-6",
    serial_elapsed_ns: 600000L,
    precheck_elapsed_ns: 450000L,
    speculative_elapsed_ns: 280000L,
    serial_p99_ns: 120000L,
    speculative_p99_ns: 125000L,
    peak_rss_bytes: 16384,
  }
  let mix_sample : @agentic_crypto_execution.MeasuredBenchmarkSample = {
    case_name: "mixed-6",
    serial_elapsed_ns: 600000L,
    precheck_elapsed_ns: 450000L,
    speculative_elapsed_ns: 390000L,
    serial_p99_ns: 120000L,
    speculative_p99_ns: 130000L,
    peak_rss_bytes: 18432,
  }
  let hot_sample : @agentic_crypto_execution.MeasuredBenchmarkSample = {
    case_name: "hotkey-6",
    serial_elapsed_ns: 600000L,
    precheck_elapsed_ns: 450000L,
    speculative_elapsed_ns: 950000L,
    serial_p99_ns: 120000L,
    speculative_p99_ns: 230000L,
    peak_rss_bytes: 20480,
  }

  // Direct bps_ratio overflow & 32-bit Int truncation checks (`RB-26` bullet 2)
  assert_eq(@agentic_crypto_execution.bps_ratio(429496730L, 1L), 2147483647)
  assert_eq(
    @agentic_crypto_execution.bps_ratio(@agentic_crypto_execution.I64_MAX, 1L),
    2147483647,
  )
  assert_eq(
    @agentic_crypto_execution.bps_ratio(
      @agentic_crypto_execution.I64_MAX,
      @agentic_crypto_execution.I64_MAX,
    ),
    10000,
  )
  assert_eq(
    @agentic_crypto_execution.bps_ratio(
      @agentic_crypto_execution.I64_MAX - 1L,
      @agentic_crypto_execution.I64_MAX,
    ),
    9999,
  )

  // Gate 1: Independent corpus with caller-supplied fixture timing -> AdmitSpeculative!
  let good_corpus = [ind_case]
  let good_policy : @agentic_crypto_execution.SpeculationPolicy = {
    policy_id: "pol-independent-v2",
    corpus_digest: @agentic_crypto_execution.compute_corpus_digest(good_corpus),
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
      [ind_sample],
      3,
      default_limits(),
    ) {
    @agentic_crypto_execution.SpeculationGateDecision::AdmitSpeculative(rep) => {
      assert_true(rep.aggregate_throughput_vs_serial_bps >= 20000)
      assert_eq(rep.cases[0].actual_eval_calls, 6)
      assert_eq(rep.aggregate_fallback_fraction_bps, 0)
      assert_eq(rep.aggregate_redundant_work_bps, 0)
    }
    _ => fail("expected independent corpus to pass gate")
  }

  // Gate 1b (RB-26 exact counterexample): serial_p99_ns=1L, speculative_p99_ns=429496730L
  // MUST saturate to 2147483647 and be REJECTED with TailLatencyExceeded (NOT wrap to 4000)!
  let trunc_attack_sample : @agentic_crypto_execution.MeasuredBenchmarkSample = {
    ..ind_sample,
    serial_p99_ns: 1L,
    speculative_p99_ns: 429496730L,
  }
  match
    @agentic_crypto_execution.evaluate_speculation_gate(
      good_policy,
      prof,
      test_artifact(),
      good_corpus,
      [trunc_attack_sample],
      3,
      default_limits(),
    ) {
    @agentic_crypto_execution.SpeculationGateDecision::UseOrderedBaseline(
      reasons~,
      report~,
      ..
    ) => {
      assert_eq(report.worst_tail_latency_ratio_bps, 2147483647)
      assert_true(
        reasons.contains(
          @agentic_crypto_execution.GateFailureReason::TailLatencyExceeded(
            actual_bps=2147483647,
            max_bps=11000,
          ),
        ),
      )
    }
    _ => fail("expected 429496730L/1L tail latency counterexample to be rejected")
  }

  // Gate 2: Missing measurement rejected with MissingOrInvalidMeasurement!
  match
    @agentic_crypto_execution.evaluate_speculation_gate(
      good_policy,
      prof,
      test_artifact(),
      good_corpus,
      [],
      3,
      default_limits(),
    ) {
    @agentic_crypto_execution.SpeculationGateDecision::UseOrderedBaseline(
      reasons~,
      ..
    ) =>
      assert_true(
        reasons.contains(
          @agentic_crypto_execution.GateFailureReason::MissingOrInvalidMeasurement(
            case_name="independent-6",
          ),
        ),
      )
    _ => fail("expected missing measurement to fail gate")
  }

  // Gate 3: Full Independent + Mixed + HotKey corpus fails strict thresholds -> UseOrderedBaseline!
  let full_corpus = [ind_case, mix_case, hot_case]
  let strict_policy : @agentic_crypto_execution.SpeculationPolicy = {
    policy_id: "pol-strict-v2",
    corpus_digest: @agentic_crypto_execution.compute_corpus_digest(full_corpus),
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
      [ind_sample, mix_sample, hot_sample],
      3,
      default_limits(),
    ) {
    @agentic_crypto_execution.SpeculationGateDecision::UseOrderedBaseline(
      selected_mode=@agentic_crypto_execution.ExecutionMode::ParallelPrecheck(3),
      reasons~,
      report~
    ) => {
      assert_true(reasons.length() > 0)
      assert_eq(report.cases.length(), 3)
      assert_eq(
        report.cases[1].workload_class,
        @agentic_crypto_execution.WorkloadClass::Mixed,
      )
      assert_true(report.cases[1].schedule_parity_passed)
      let hot_m = report.cases[2]
      assert_true(hot_m.schedule_parity_passed)
      assert_true(hot_m.resource_bounds_passed)
      assert_true(hot_m.actual_eval_calls > 6)
      assert_true(hot_m.fallback_slots > 0)
    }
    _ => fail("expected strict gate with hot-key contention to select UseOrderedBaseline")
  }
}

///|
/// SCR-026: Rejects cross-height CheckedTx smuggling, wrong slot ordinals, and stale parent.
test "SCR-026: Coordinator::new rejects cross-height CheckedTx smuggling, wrong slot order, and stale parent" {
  let (alice_seed, alice_pk, alice_pk_hex) = keypair("smuggle-alice")
  let (_, _, bob_pk_hex) = keypair("smuggle-bob")
  let keys : Map[String, Bytes] = Map([])
  keys["ak0"] = alice_pk
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "ak0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let ctx_h100 = make_ctx("account-v1", parent.state_root(), 100L, 100L, keys)
  let ctx_h10 = make_ctx("account-v1", parent.state_root(), 10L, 100L, keys)
  let raw_frost = @agentic_crypto_execution.make_account_raw_tx(
    "frost-h100",
    0,
    ctx_h100,
    @ct.CryptoSuite::FrostEd25519,
    "alice",
    "ak0",
    alice_seed,
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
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
}

///|
/// SCR-008 + SCR-033: 4-target bit-for-bit canonical state_root & receipt_root parity.
test "SCR-008 SCR-033: 4-target bit-for-bit canonical state_root parity" {
  let (q_seed, q_pk, _) = keypair("golden-quint")
  let keys : Map[String, Bytes] = Map([])
  keys["qk0"] = q_pk
  let parent = @agentic_crypto_execution.quint_fixture_parent_store()
  let ctx = make_ctx("quint-fixture-v1", parent.state_root(), 10L, 20L, keys)
  let raws = @agentic_crypto_execution.quint_fixture_raw_txs(ctx, q_seed)
  let checked = @agentic_crypto_execution.public_precheck_batch(raws, ctx).unwrap()
  let prof = @agentic_crypto_execution.QuintFixtureProfile::new()
  let serial_ref = @agentic_crypto_execution.serial_reference_fold(
    prof, ctx, parent, checked,
  )
  let expected_store = @agentic_crypto_execution.StateStore::from_entries([
    ("w", b"1"),
    ("y", b"2"),
    ("z", b"1"),
  ])
  let pinned_root = "b4755af2aaea677f993ef58a1e22c7f57ee0c7827e64f8221875cb967f97613d"
  assert_eq(serial_ref.state_root, expected_store.state_root())
  assert_eq(serial_ref.state_root.to_hex(), pinned_root)
  let pp = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::ParallelPrecheck(3),
    91L,
    prof,
    ctx,
    test_artifact(),
    parent,
    raws,
    default_limits(),
  ).unwrap()
  let spec = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeWithFaults(3),
    92L,
    prof,
    ctx,
    test_artifact(),
    parent,
    raws,
    default_limits(),
  ).unwrap()
  assert_eq(pp.observables.state_root.to_hex(), pinned_root)
  assert_eq(spec.observables.state_root.to_hex(), pinned_root)
  assert_eq(pp.observables.receipt_root, serial_ref.receipt_root)
  assert_eq(spec.observables.receipt_root, serial_ref.receipt_root)
}

///|
/// RB-24 Round-2 Regression: Reproduces the Round-2 Systems Auditor `probe_alias_test.mbt` verbatim —
/// mutating nested mutable `Array`s inside EITHER `raw.payload` OR the value
/// returned by `checked.payload()` after `public_precheck` MUST NOT alter
/// the executed payload, `state_root`, or gas charged!
test "RB-24 R2: post-precheck mutation of raw.payload or checked.payload() cannot alias executed state" {
  let (alice_seed, alice_pk, alice_pk_hex) = keypair("alias-alice")
  let (_, _, bob_pk_hex) = keypair("alias-bob")
  let (_, _, mallory_pk_hex) = keypair("alias-mallory")
  let keys : Map[String, Bytes] = Map([])
  keys["alice-k0"] = alice_pk

  let utxo_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.utxo_key("u0"),
      @agentic_crypto_execution.encode_utxo_value("alice", alice_pk_hex, 100L),
    ),
  ])
  let ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 10L, 100L, keys)
  let raw = @agentic_crypto_execution.make_utxo_raw_tx(
    "pa-tx",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    20L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "u1",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: 95L,
        },
      ],
      fee: 5L,
      base_gas: 3L,
      step_gas_charges: [1L],
      extra_undeclared_write: None,
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    },
  )
  let checked = @agentic_crypto_execution.public_precheck(raw, ctx).unwrap()
  let prof = @agentic_crypto_execution.UtxoProfile::new()
  let honest_serial = @agentic_crypto_execution.serial_reference_fold(
    prof,
    ctx,
    utxo_parent,
    [checked],
  )
  assert_eq(
    honest_serial.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::Applied,
  )

  // Variant 1: mutate retained `raw.payload` arrays and declared sets AFTER `public_precheck`
  match raw.payload {
    @agentic_crypto_execution.TxPayload::Utxo(u) => {
      u.outputs[0] = {
        utxo_id: "u1",
        owner: "mallory",
        owner_pubkey_hex: mallory_pk_hex,
        amount: 95L,
      }
      u.inputs[0] = "forged-input"
      u.step_gas_charges.push(15L)
    }
    _ => fail("expected Utxo payload")
  }
  raw.declared_reads.push("utxo:rogue")
  raw.declared_writes.push("utxo:rogue")

  let after_raw_mut = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(2),
    701L,
    prof,
    ctx,
    test_artifact(),
    utxo_parent,
    [checked],
    default_limits(),
  ).unwrap()
  assert_eq(after_raw_mut.observables.state_root, honest_serial.state_root)
  assert_eq(after_raw_mut.observables.receipt_root, honest_serial.receipt_root)
  assert_eq(after_raw_mut.observables.total_gas, honest_serial.total_gas)

  // Variant 2: mutate the value returned by `checked.payload()` accessor!
  match checked.payload() {
    @agentic_crypto_execution.TxPayload::Utxo(u) => {
      assert_eq(u.outputs[0].owner, "bob")
      u.outputs[0] = {
        utxo_id: "u1",
        owner: "mallory",
        owner_pubkey_hex: mallory_pk_hex,
        amount: 95L,
      }
      u.step_gas_charges[0] = 10L
    }
    _ => fail("expected Utxo payload")
  }
  match checked.payload() {
    @agentic_crypto_execution.TxPayload::Utxo(u) => {
      assert_eq(u.outputs[0].owner, "bob")
      assert_eq(u.step_gas_charges, [1L])
    }
    _ => fail("expected Utxo payload")
  }
  let after_accessor_mut = @agentic_crypto_execution.run_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(2),
    702L,
    prof,
    ctx,
    test_artifact(),
    utxo_parent,
    [checked],
    default_limits(),
  ).unwrap()
  assert_eq(after_accessor_mut.observables.state_root, honest_serial.state_root)
  assert_eq(after_accessor_mut.observables.total_gas, honest_serial.total_gas)

  // Variant 3: AccountTx::Transfer.step_gas_charges mutation via raw.payload & checked.payload()
  let acct_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "alice-k0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let acct_ctx = make_ctx("account-v1", acct_parent.state_root(), 10L, 100L, keys)
  let raw_acct = @agentic_crypto_execution.make_account_raw_tx(
    "pa-acct",
    0,
    acct_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    20L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=10L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  let checked_acct = @agentic_crypto_execution.public_precheck(
    raw_acct, acct_ctx,
  ).unwrap()
  let honest_acct = @agentic_crypto_execution.serial_reference_fold(
    @agentic_crypto_execution.AccountProfile::new(),
    acct_ctx,
    acct_parent,
    [checked_acct],
  )
  match raw_acct.payload {
    @agentic_crypto_execution.TxPayload::Account(
      @agentic_crypto_execution.AccountTx::Transfer(step_gas_charges~, ..)
    ) => step_gas_charges.push(15L)
    _ => fail("expected Transfer")
  }
  match checked_acct.payload() {
    @agentic_crypto_execution.TxPayload::Account(
      @agentic_crypto_execution.AccountTx::Transfer(step_gas_charges~, ..)
    ) => step_gas_charges[0] = 15L
    _ => fail("expected Transfer")
  }
  let after_acct_mut = @agentic_crypto_execution.serial_reference_fold(
    @agentic_crypto_execution.AccountProfile::new(),
    acct_ctx,
    acct_parent,
    [checked_acct],
  )
  assert_eq(after_acct_mut.total_gas, honest_acct.total_gas)
  assert_eq(after_acct_mut.state_root, honest_acct.state_root)
}

///|
/// Restored external custom `LedgerProfile` (`SCR-027`, `SCR-038`) asserting
/// `IneligibleRangeOrGlobalRead`, `IneligibleUndeclaredRead`, and cursor
/// `attempt.eligibility != Eligible` inline fallback.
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
test "SCR-027 SCR-038: external custom LedgerProfile, IneligibleRangeOrGlobalRead, IneligibleUndeclaredRead, and cursor eligibility fallback" {
  let (ext_seed, ext_pk, _) = keypair("ext-probe")
  let keys : Map[String, Bytes] = Map([])
  keys["ek0"] = ext_pk
  let parent = @agentic_crypto_execution.StateStore::from_entries([
    ("k:0", b"v0"),
    ("k:secret", b"s"),
  ])
  let ctx = make_ctx("external-probe-v1", parent.state_root(), 10L, 100L, keys)
  let make_probe_raw = fn(
    tx_id : String,
    slot : Int,
    tag : Bytes,
    writes : Array[String],
  ) -> @agentic_crypto_execution.RawTx {
    let unsigned : @agentic_crypto_execution.RawTx = {
      tx_id,
      slot,
      chain_id: ctx.chain_id,
      profile_id: ctx.profile_id,
      verifier_id: ctx.verifier_id,
      parent_root: ctx.parent_root,
      suite: @ct.CryptoSuite::Ed25519Pure,
      sender: "ext",
      auth_key_id: "ek0",
      sender_pubkey_hex: "",
      nonce: slot.to_int64(),
      signature_hex: "",
      tx_gas_limit: 10L,
      declared_reads: [],
      declared_writes: writes,
      uses_range_or_global_read: false,
      state_dependent_auth: false,
      auth_dependency_keys: [],
      work_units: 2L,
      payload: @agentic_crypto_execution.TxPayload::Custom(tag),
    }
    @agentic_crypto_execution.sign_raw_tx(unsigned, ctx, ext_seed).unwrap()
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

  let _ = coord.advance_cursor()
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
/// Restored negative test (`SCR-029`, `SCR-027`): per-tx `ProtocolOutcome::OutOfGas`
/// inside an accepted block (zero state writes), Account absent-key create+delete,
/// and UTXO `extra_undeclared_write -> UndeclaredWrite`.
test "SCR-029 SCR-027: per-tx OutOfGas inside accepted block, UTXO extra_undeclared_write, and Account create+delete" {
  let (alice_seed, alice_pk, alice_pk_hex) = keypair("oog-alice")
  let (_, _, bob_pk_hex) = keypair("oog-bob")
  let (sys_seed, sys_pk, _) = keypair("oog-sys")
  let keys : Map[String, Bytes] = Map([])
  keys["ak0"] = alice_pk
  keys["sk0"] = sys_pk

  let parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.account_key("alice"),
      @agentic_crypto_execution.encode_account_record({
        balance: 100L,
        nonce: 0L,
        auth_key_id: "ak0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let ctx = make_ctx("account-v1", parent.state_root(), 10L, 100L, keys)
  // Per-tx OutOfGas: tx_gas_limit = 5, base 2 + steps [2, 3] = 7 > 5 -> OutOfGas, zero writes!
  let oog_tx = @agentic_crypto_execution.make_account_raw_tx(
    "tx-oog",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    5L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=50L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L, 3L],
    ),
  )
  // Follow-up tx with nonce 0 succeeds because oog_tx wrote NOTHING!
  let ok_tx = @agentic_crypto_execution.make_account_raw_tx(
    "tx-ok",
    1,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    10L,
    2L,
    @agentic_crypto_execution.AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=25L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  // Account absent-key create -> delete -> expect_absent
  let c_tx = @agentic_crypto_execution.make_account_raw_tx(
    "abs-create",
    2,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "sys",
    "sk0",
    sys_seed,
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
    sys_seed,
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
    sys_seed,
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
  let raws = [oog_tx, ok_tx, c_tx, d_tx, e_tx]
  let checked = @agentic_crypto_execution.public_precheck_batch(raws, ctx).unwrap()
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

  let spec = @agentic_crypto_execution.run_raw_execution_mode(
    @agentic_crypto_execution.ExecutionMode::SpeculativeReverse(5),
    80L,
    prof,
    ctx,
    test_artifact(),
    parent,
    raws,
    default_limits(),
  ).unwrap()
  assert_eq(
    @agentic_crypto_execution.compare_observables(serial_ref, spec.observables),
    @agentic_crypto_execution.ConformanceVerdict::Matched,
  )

  // Also test UTXO base_gas > tx_gas_limit -> per-tx OutOfGas (`profiles.mbt:187`)
  // AND UTXO extra_undeclared_write -> UndeclaredWrite (`profiles.mbt:609`)!
  let utxo_parent = @agentic_crypto_execution.StateStore::from_entries([
    (
      @agentic_crypto_execution.utxo_key("u0"),
      @agentic_crypto_execution.encode_utxo_value("alice", alice_pk_hex, 50L),
    ),
  ])
  let utxo_ctx = make_ctx("utxo-v1", utxo_parent.state_root(), 10L, 100L, keys)
  let base_oog_u = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-base-oog",
    0,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    2L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "u1",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: 45L,
        },
      ],
      fee: 5L,
      base_gas: 5L,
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
  let undecl_u = @agentic_crypto_execution.make_utxo_raw_tx(
    "u-undecl",
    1,
    utxo_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "ak0",
    alice_seed,
    10L,
    2L,
    {
      inputs: ["u0"],
      outputs: [
        {
          utxo_id: "u1",
          owner: "bob",
          owner_pubkey_hex: bob_pk_hex,
          amount: 45L,
        },
      ],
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
    [base_oog_u, undecl_u],
    utxo_ctx,
  ).unwrap()
  let u_ref = @agentic_crypto_execution.serial_reference_fold(
    @agentic_crypto_execution.UtxoProfile::new(),
    utxo_ctx,
    utxo_parent,
    checked_u,
  )
  assert_true(u_ref.accepted)
  assert_eq(
    u_ref.receipts[0].outcome,
    @agentic_crypto_execution.ProtocolOutcome::OutOfGas,
  )
  assert_eq(u_ref.receipts[0].gas_charged, 2L)
  assert_eq(
    u_ref.receipts[1].outcome,
    @agentic_crypto_execution.ProtocolOutcome::UndeclaredWrite,
  )
  assert_eq(u_ref.state_root, utxo_parent.state_root())
}
