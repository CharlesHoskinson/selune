///|
/// Whitebox unit & security regression tests covering:
/// - FIPS 180-4 SHA-256 & RFC 8032 Ed25519 vectors (`SCR-008`, `RB-24`)
/// - StateStore absence versions & SnapshotHost write guards (`SCR-027`)
/// - RB-23 CRITICAL worker-effect forgery reproduction (empty observed_versions,
///   gas=0, undeclared write minting 1,000,000 to mallory -> fenced, root_equals_serial=true)
/// - RB-25 checked Int64 arithmetic & direct negative base_gas defense-in-depth
/// - SCR-031 internal reply-envelope header tampering fencing
/// - RB-26 package-private BlockWriter adapter-boundary fault recovery

///|
test "sha256_bytes and RFC 8032 Ed25519 match canonical vectors across all targets" {
  assert_eq(
    sha256_bytes(b"").to_hex(),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_bytes(b"abc").to_hex(),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_bytes(b"abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq").to_hex(),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  // RFC 8032 Section 7.1 Test Vector 1 (empty message)
  let seed1 = hex_to_bytes_strict(
    "9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
  ).unwrap()
  let pk1 = ed25519_public_key_from_seed(seed1).unwrap()
  assert_eq(
    bytes_to_hex(pk1),
    "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a",
  )
  let sig1 = ed25519_sign(seed1, b"").unwrap()
  assert_eq(
    bytes_to_hex(sig1),
    "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b",
  )
  assert_true(ed25519_verify_strict(pk1, b"", sig1) is Ok(_))
  // Tampered message rejected
  assert_true(ed25519_verify_strict(pk1, b"x", sig1) is Err(_))
  // RFC 8032 Section 7.1 Test Vector 2 (1-byte message 0x72)
  let seed2 = hex_to_bytes_strict(
    "4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
  ).unwrap()
  let pk2 = ed25519_public_key_from_seed(seed2).unwrap()
  assert_eq(
    bytes_to_hex(pk2),
    "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c",
  )
  let sig2 = ed25519_sign(seed2, b"\x72").unwrap()
  assert_eq(
    bytes_to_hex(sig2),
    "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00",
  )
  assert_true(ed25519_verify_strict(pk2, b"\x72", sig2) is Ok(_))
  // RFC 8032 Section 7.1 Test Vector 3 (2-byte message 0xaf82)
  let seed3 = hex_to_bytes_strict(
    "c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7",
  ).unwrap()
  let pk3 = ed25519_public_key_from_seed(seed3).unwrap()
  assert_eq(
    bytes_to_hex(pk3),
    "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025",
  )
  let sig3 = ed25519_sign(seed3, b"\xaf\x82").unwrap()
  assert_eq(
    bytes_to_hex(sig3),
    "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a",
  )
  assert_true(ed25519_verify_strict(pk3, b"\xaf\x82", sig3) is Ok(_))
  // Small-order identity public key (y=1, x=0 -> 01 00 ... 00) rejected!
  let small_order = hex_to_bytes_strict(
    "0100000000000000000000000000000000000000000000000000000000000000",
  ).unwrap()
  assert_true(ed25519_validate_public_key(small_order) is Err(_))

  // Kill m24f: malleable signature (R, S + L) satisfies [S+L]B == R + [k]A on-curve
  // yet MUST be rejected as non-canonical S >= L!
  let malleable_sig = FixedArray::make(64, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    malleable_sig[i] = sig1[i]
  }
  let mut carry = 0
  for i = 0; i < 32; i = i + 1 {
    let sum = sig1[32 + i].to_int() + ed25519_l_bytes[i] + carry
    malleable_sig[32 + i] = (sum & 0xFF).to_byte()
    carry = sum >> 8
  }
  assert_eq(carry, 0)
  assert_eq(
    ed25519_verify_strict(pk1, b"", Bytes::from_array(malleable_sig)),
    Err("non-canonical Ed25519 signature scalar S >= L"),
  )
  // Also reject exact S == L
  let eq_l_sig = FixedArray::make(64, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    eq_l_sig[i] = sig1[i]
    eq_l_sig[32 + i] = ed25519_l_bytes[i].to_byte()
  }
  assert_eq(
    ed25519_verify_strict(pk1, b"", Bytes::from_array(eq_l_sig)),
    Err("non-canonical Ed25519 signature scalar S >= L"),
  )

  // Kill m24g: forged signature with small-order R = identity and S = (k * a) mod L
  // satisfies cofactorless equation [S]B == R + [k]A yet MUST be rejected as small-order R!
  let a1 = clamp_scalar(sha512_bytes(seed1))
  let k_small_r = scalar_reduce64(
    sha512_bytes(ed_concat_bytes([small_order, pk1, b""])),
  )
  let acc = FixedArray::make(64, 0L)
  for i = 0; i < 32; i = i + 1 {
    let ki = k_small_r[i].to_int64()
    for j = 0; j < 32; j = j + 1 {
      acc[i + j] = acc[i + j] + ki * a1[j].to_int64()
    }
  }
  let s_small_r = mod_l(acc)
  let small_r_sig = ed_concat_bytes([small_order, s_small_r])
  assert_eq(
    ed25519_verify_strict(pk1, b"", small_r_sig),
    Err("small-order Ed25519 signature point R rejected"),
  )
}

///|
test "StateStore tracks monotonic absence versions and SnapshotHost rejects undeclared writes" {
  let s = StateStore::empty()
  assert_false(s.is_present("x"))
  assert_eq(s.version_of("x"), 0L)
  s.put_cell("x", b"1")
  assert_eq(s.version_of("x"), 1L)
  s.delete_cell("x")
  assert_false(s.is_present("x"))
  assert_eq(s.version_of("x"), 2L)

  let base = StateStore::from_entries([("a", b"1"), ("b", b"2")])
  let host = SnapshotHost::new(base, ["a"], ["blind_k"])
  assert_true(host.write_point("blind_k", b"new_val"))
  let vers = host.snapshot_versions()
  assert_true(vers.contains(("a", 0L)))
  assert_true(vers.contains(("blind_k", 0L)))
  assert_false(host.write_point("rogue", b"bad"))
  assert_true(host.had_undeclared_write())
  assert_eq(host.finalize_writes().length(), 0)
  assert_true(host.write_ops() >= 2)
}

///|
/// RB-23 CRITICAL whitebox regression:
/// Reproduces exact forged worker replies with (a) `observed_versions: []`,
/// `gas: 0`, and undeclared write minting 1,000,000 to `mallory`;
/// (b) valid observed_versions + undeclared write to `mallory`;
/// (c) valid observed_versions & writes + forged `gas: 0`.
/// Confirms ALL THREE are rejected/fenced at the cursor, fall back inline, and
/// satisfy `block.state_root() == serial_ref.state_root` (`root_equals_serial == true`)!
test "RB-23 CRITICAL: forged worker replies (empty versions, undeclared coin mint, gas=0) are fenced and match serial root" {
  let alice_seed = derive_ed25519_seed("rb23-alice")
  let bob_seed = derive_ed25519_seed("rb23-bob")
  let mallory_seed = derive_ed25519_seed("rb23-mallory")
  let alice_pk = ed25519_public_key_from_seed(alice_seed).unwrap()
  let bob_pk = ed25519_public_key_from_seed(bob_seed).unwrap()
  let mallory_pk = ed25519_public_key_from_seed(mallory_seed).unwrap()
  let alice_pk_hex = bytes_to_hex(alice_pk)
  let bob_pk_hex = bytes_to_hex(bob_pk)
  let mallory_pk_hex = bytes_to_hex(mallory_pk)

  let parent = StateStore::from_entries([
    (
      account_key("alice"),
      encode_account_record({
        balance: 500L,
        nonce: 0L,
        auth_key_id: "alice-k0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let keys : Map[String, Bytes] = Map([])
  keys["alice-k0"] = alice_pk
  let ctx : PrecheckContext = {
    chain_id: "selune-test-1",
    profile_id: "account-v1",
    verifier_id: "verifier-v030",
    parent_root: parent.state_root(),
    block_height: 10L,
    active_suites: [{ suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L }],
    registered_keys: keys,
    max_tx_bytes: 4096,
    block_gas_cap: 100L,
  }
  let raw = make_account_raw_tx(
    "legit-xfer",
    0,
    ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    20L,
    2L,
    AccountTx::Transfer(
      from="alice",
      to="bob",
      to_pubkey_hex=bob_pk_hex,
      amount=50L,
      expected_nonce=0L,
      fee=1L,
      step_gas_charges=[2L],
    ),
  )
  let checked = public_precheck(raw, ctx).unwrap()
  let prof = AccountProfile::new()
  let serial_ref = serial_reference_fold(prof, ctx, parent, [checked])
  let limits = SchedulerLimits::from_ceiling(
    @ct.ResourceCeiling::default_v030(),
    16,
    65536,
    16,
  )
  let art = sha256_bytes(b"rb23-artifact")

  // Attack 1: Exact RB-23 PoC — `observed_versions: []`, `gas: 0L`, mints 1,000,000 to mallory!
  let c1 = Coordinator::new(1L, prof, ctx, art, parent, [checked], limits).unwrap()
  let t1 = c1.dispatch_speculation(0, "evil-worker").unwrap()
  let mint_mallory_write : StateWrite = {
    key: account_key("mallory"),
    op: WriteOp::Put(
      encode_account_record({
        balance: 1000000L,
        nonce: 0L,
        auth_key_id: "mallory-k0",
        owner_pubkey_hex: mallory_pk_hex,
      }),
    ),
  }
  let evil_attempt1 : SpeculativeAttempt = {
    slot: 0,
    effect: {
      outcome: ProtocolOutcome::Applied,
      error_code: @ct.ProtocolErrorCode::Ok,
      gas: 0L,
      result_bytes: b"forged",
      step_charges: [],
      writes: [mint_mallory_write],
    },
    observed_versions: [],
    eligibility: ReuseEligibility::Eligible,
    work_executed: 1L,
    state_reads: 0,
    state_writes: 1,
  }
  let _ = c1.deliver_reply(WorkerReply::internal_completed(t1, evil_attempt1))
  match c1.advance_cursor() {
    AdvanceOutcome::AdvancedInlineFallback(
      slot=0,
      reason=MissingDeclaredDependency(..),
      ..
    ) => ()
    _ => fail("expected RB-23 attack 1 to fail with MissingDeclaredDependency")
  }
  let b1 = c1.seal().unwrap()
  assert_eq(b1.state_root(), serial_ref.state_root)
  assert_eq(b1.total_gas(), serial_ref.total_gas)
  assert_false(b1.final_store_snapshot().is_present(account_key("mallory")))

  // Attack 2: Full declared observed_versions + valid gas, STILL attempts undeclared write to mallory!
  let c2 = Coordinator::new(2L, prof, ctx, art, parent, [checked], limits).unwrap()
  let t2 = c2.dispatch_speculation(0, "evil-worker").unwrap()
  let evil_attempt2 : SpeculativeAttempt = {
    slot: 0,
    effect: {
      outcome: ProtocolOutcome::Applied,
      error_code: @ct.ProtocolErrorCode::Ok,
      gas: 4L,
      result_bytes: b"forged_undeclared",
      step_charges: [2L, 2L],
      writes: [mint_mallory_write],
    },
    observed_versions: [(account_key("alice"), 0L), (account_key("bob"), 0L)],
    eligibility: ReuseEligibility::Eligible,
    work_executed: 2L,
    state_reads: 2,
    state_writes: 1,
  }
  let _ = c2.deliver_reply(WorkerReply::internal_completed(t2, evil_attempt2))
  match c2.advance_cursor() {
    AdvanceOutcome::AdvancedInlineFallback(
      slot=0,
      reason=UndeclaredAttemptWrite(key~),
      ..
    ) => assert_eq(key, account_key("mallory"))
    _ => fail("expected RB-23 attack 2 to fail with UndeclaredAttemptWrite")
  }
  let b2 = c2.seal().unwrap()
  assert_eq(b2.state_root(), serial_ref.state_root)
  assert_false(b2.final_store_snapshot().is_present(account_key("mallory")))

  // Attack 3: Valid observed_versions & declared writes, but forged `gas: 0L` (below min base gas 2L)!
  let c3 = Coordinator::new(3L, prof, ctx, art, parent, [checked], limits).unwrap()
  let t3 = c3.dispatch_speculation(0, "evil-worker").unwrap()
  let evil_attempt3 : SpeculativeAttempt = {
    slot: 0,
    effect: {
      outcome: ProtocolOutcome::Applied,
      error_code: @ct.ProtocolErrorCode::Ok,
      gas: 0L,
      result_bytes: b"forged_zero_gas",
      step_charges: [0L],
      writes: [],
    },
    observed_versions: [(account_key("alice"), 0L), (account_key("bob"), 0L)],
    eligibility: ReuseEligibility::Eligible,
    work_executed: 2L,
    state_reads: 2,
    state_writes: 0,
  }
  let _ = c3.deliver_reply(WorkerReply::internal_completed(t3, evil_attempt3))
  match c3.advance_cursor() {
    AdvanceOutcome::AdvancedInlineFallback(
      slot=0,
      reason=InvalidAttemptGas(detail="below_min_base_gas"),
      ..
    ) => ()
    _ => fail("expected RB-23 attack 3 to fail with InvalidAttemptGas")
  }
  let b3 = c3.seal().unwrap()
  assert_eq(b3.state_root(), serial_ref.state_root)
  assert_eq(b3.total_gas(), serial_ref.total_gas)
}

///|
/// RB-25 whitebox defense-in-depth: checked Int64 arithmetic and direct negative
/// `base_gas = -50` followed by `step = 60` under cap `20` rejected inside `meter_steps`
/// and `evaluate_tx` even if `public_precheck` were bypassed.
test "RB-25 whitebox: checked_add_i64/sub_i64 and negative base_gas=-50 rejected inside meter_steps & evaluate_tx" {
  assert_eq(checked_add_i64(I64_MAX, 1L), None)
  assert_eq(checked_add_i64(I64_MIN, -1L), None)
  assert_eq(checked_sub_i64(I64_MIN, 1L), None)
  assert_eq(checked_sub_i64(I64_MAX, -1L), None)
  assert_eq(checked_add_nonneg_i64(-1L, 5L), None)
  assert_eq(checked_add_nonneg_i64(I64_MAX, 1L), None)
  assert_eq(checked_add_nonneg_i64(100L, 50L), Some(150L))

  // Direct meter_steps check on RB-25 exact numbers: base_gas = -50, step = 60, cap = 20
  match meter_steps(-50L, [60L], 20L) {
    MeterStatus::MeterInvalidGas("negative_base_gas") => ()
    _ => fail("expected meter_steps to reject negative_base_gas")
  }
  match meter_steps(10L, [-5L], 20L) {
    MeterStatus::MeterInvalidGas("negative_step_gas") => ()
    _ => fail("expected meter_steps to reject negative_step_gas")
  }
  match meter_steps(I64_MAX, [1L], I64_MAX) {
    MeterStatus::MeterInvalidGas("gas_sum_overflow") => ()
    _ => fail("expected meter_steps to reject gas_sum_overflow")
  }

  // Directly construct internal CheckedTx with base_gas = -50, step = 60 to verify evaluate_tx defense-in-depth
  let alice_seed = derive_ed25519_seed("rb25-wb-alice")
  let alice_pk = ed25519_public_key_from_seed(alice_seed).unwrap()
  let alice_pk_hex = bytes_to_hex(alice_pk)
  let parent = StateStore::from_entries([
    (utxo_key("u0"), encode_utxo_value("alice", alice_pk_hex, 100L)),
  ])
  let evil_utxo : UtxoTx = {
    inputs: ["u0"],
    outputs: [
      {
        utxo_id: "u1",
        owner: "alice",
        owner_pubkey_hex: alice_pk_hex,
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
  }
  let bypass_tx : CheckedTx = {
    tx_id: "rb25-neg-gas",
    slot: 0,
    chain_id: "selune-test-1",
    profile_id: "utxo-v1",
    verifier_id: "v",
    parent_root: parent.state_root(),
    block_height: 10L,
    suite: @ct.CryptoSuite::Ed25519Pure,
    payload_bytes: b"wb",
    payload_digest: sha256_bytes(b"wb"),
    sender: "alice",
    auth_key_id: "alice-k0",
    sender_pubkey: alice_pk,
    sender_pubkey_hex: alice_pk_hex,
    nonce: 0L,
    tx_gas_limit: 20L,
    declared_reads: [utxo_key("u0"), utxo_key("u1")],
    declared_writes: [utxo_key("u0"), utxo_key("u1")],
    uses_range_or_global_read: false,
    state_dependent_auth: false,
    auth_dependency_keys: [],
    work_units: 1L,
    payload: TxPayload::Utxo(evil_utxo),
  }
  let (eff, _, _, _, _) = evaluate_checked_tx(
    UtxoProfile::new(),
    bypass_tx,
    parent,
  )
  assert_eq(eff.outcome(), ProtocolOutcome::InvalidTransaction)
  assert_eq(eff.writes().length(), 0)
  assert_true(eff.gas() >= 1L)

  // Kill m25d: checked block gas total near I64_MAX in Coordinator::advance_cursor
  let keys : Map[String, Bytes] = Map([])
  keys["alice-k0"] = alice_pk
  let huge_ctx : PrecheckContext = {
    chain_id: "selune-test-1",
    profile_id: "account-v1",
    verifier_id: "v",
    parent_root: parent.state_root(),
    block_height: 10L,
    active_suites: [{ suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L }],
    registered_keys: keys,
    max_tx_bytes: 4096,
    block_gas_cap: I64_MAX,
  }
  let g0 = make_account_raw_tx(
    "huge-0",
    0,
    huge_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    I64_MAX,
    1L,
    AccountTx::MutateSlot(
      key="slot:h0",
      create_value=Some(b"1"),
      delete_key=false,
      expect_absent=false,
      blind_write=false,
      undeclared_target=None,
      gas=I64_MAX - 1L,
    ),
    state_dependent_auth=false,
  )
  let g1 = make_account_raw_tx(
    "huge-1",
    1,
    huge_ctx,
    @ct.CryptoSuite::Ed25519Pure,
    "alice",
    "alice-k0",
    alice_seed,
    I64_MAX,
    1L,
    AccountTx::MutateSlot(
      key="slot:h1",
      create_value=Some(b"2"),
      delete_key=false,
      expect_absent=false,
      blind_write=false,
      undeclared_target=None,
      gas=5L,
    ),
    state_dependent_auth=false,
  )
  let checked_huge = public_precheck_batch([g0, g1], huge_ctx).unwrap()
  let limits = SchedulerLimits::from_ceiling(
    @ct.ResourceCeiling::default_v030(),
    16,
    65536,
    16,
  )
  let hc = Coordinator::new(
    259L,
    AccountProfile::new(),
    huge_ctx,
    sha256_bytes(b"m25d"),
    parent,
    checked_huge,
    limits,
  ).unwrap()
  assert_true(hc.advance_cursor() is AdvanceOutcome::AdvancedInlineFallback(..))
  assert_eq(hc.staged_gas(), I64_MAX - 1L)
  // Adding 5L to I64_MAX - 1L MUST NOT wrap negative; MUST reject with BlockRejectedOverGas!
  assert_true(hc.advance_cursor() is AdvanceOutcome::BlockRejectedOverGas(slot=1, ..))
}

///|
/// SCR-031 whitebox verification of every tampered reply-envelope header field
/// (parent_root, profile_id, artifact_digest, stage, attempt_id, epoch, slot)
/// plus RB-26 package-private BlockWriter fault-mode recovery.
test "SCR-031 RB-26 whitebox: tampered reply envelope headers discarded & private BlockWriter fault recovery" {
  let q_seed = derive_ed25519_seed("wb-quint")
  let q_pk = ed25519_public_key_from_seed(q_seed).unwrap()
  let keys : Map[String, Bytes] = Map([])
  keys["qk0"] = q_pk
  let parent = quint_fixture_parent_store()
  let ctx : PrecheckContext = {
    chain_id: "selune-test-1",
    profile_id: "quint-fixture-v1",
    verifier_id: "verifier-v030",
    parent_root: parent.state_root(),
    block_height: 10L,
    active_suites: [{ suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L }],
    registered_keys: keys,
    max_tx_bytes: 4096,
    block_gas_cap: 20L,
  }
  let checked = public_precheck_batch(quint_fixture_raw_txs(ctx, q_seed), ctx).unwrap()
  let prof = QuintFixtureProfile::new()
  let limits = SchedulerLimits::from_ceiling(
    @ct.ResourceCeiling::default_v030(),
    16,
    65536,
    16,
  )
  let art = sha256_bytes(b"wb-art")
  let coord = Coordinator::new(50L, prof, ctx, art, parent, checked, limits).unwrap()
  let t = coord.dispatch_speculation(0, "p").unwrap()
  let valid_reply = coord.execute_worker(t)

  assert_eq(
    coord.deliver_reply({ ..valid_reply, reply_parent_root: @ct.Digest32::zero() }),
    CompletionOutcome::Discarded(reason=DiscardReason::WrongParentRoot),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_reply, reply_profile_id: "utxo-v1" }),
    CompletionOutcome::Discarded(reason=DiscardReason::WrongProfileId),
  )
  assert_eq(
    coord.deliver_reply({
      ..valid_reply,
      reply_artifact_digest: @ct.Digest32::zero(),
    }),
    CompletionOutcome::Discarded(reason=DiscardReason::WrongArtifactDigest),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_reply, reply_stage: ExecutionStage::Validate }),
    CompletionOutcome::Discarded(reason=DiscardReason::WrongStage),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_reply, reply_attempt_id: 99L }),
    CompletionOutcome::Discarded(reason=DiscardReason::WrongAttemptId),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_reply, reply_epoch: 7L }),
    CompletionOutcome::Discarded(reason=DiscardReason::WrongEpoch),
  )
  assert_eq(
    coord.deliver_reply({ ..valid_reply, reply_slot: 3 }),
    CompletionOutcome::Discarded(reason=DiscardReason::WrongSlot),
  )
  assert_true(coord.is_ticket_live(t.ticket_id()))

  // Deliver authentic reply, advance, seal, and exercise test-only DurableStorageAdapter faults
  assert_eq(
    coord.deliver_reply(valid_reply),
    CompletionOutcome::BufferedReady(slot=0, reusable=true),
  )
  for _i = 0; _i < 6; _i = _i + 1 {
    let _ = coord.advance_cursor()
  }
  let block = coord.seal().unwrap()
  let wb_adapter = WbFaultingAdapter::new(parent)
  let writer = BlockWriter::with_adapter(wb_adapter)
  let reader_before = writer.pinned_snapshot()
  wb_adapter.next_res = AdapterCommitResult::TransientBusy("active_tx_busy")
  assert_true(writer.publish(block) is PublishOutcome::TransientBusy(..))
  wb_adapter.next_res = AdapterCommitResult::SyncFailure("fsync_failed")
  assert_true(writer.publish(block) is PublishOutcome::SyncFailure(..))
  wb_adapter.next_res = AdapterCommitResult::CrashBeforeWrite("killed_before_wal")
  assert_true(writer.publish(block) is PublishOutcome::CrashBeforeWrite(..))
  assert_eq(writer.apply_count(), 0)
  wb_adapter.next_res = AdapterCommitResult::LostAckAfterCommit
  assert_eq(
    writer.publish(block),
    PublishOutcome::AmbiguousCommitLostAck(block_id=block.block_id()),
  )
  assert_eq(writer.apply_count(), 1)
  assert_eq(reader_before.state_root(), parent.state_root())
  match writer.publish(block) {
    PublishOutcome::Published(c) => assert_true(c.is_idempotent_replay())
    _ => fail("expected idempotent replay after lost ack")
  }
  assert_eq(writer.apply_count(), 1)
}

///|
priv struct WbFaultingAdapter {
  inner : InMemoryStorageAdapter
  mut next_res : AdapterCommitResult
}

///|
fn WbFaultingAdapter::new(genesis : StateStore) -> WbFaultingAdapter {
  {
    inner: InMemoryStorageAdapter::new(genesis),
    next_res: AdapterCommitResult::Committed,
  }
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with durable_root(self) {
  DurableStorageAdapter::durable_root(self.inner)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with durable_receipt_root(self) {
  DurableStorageAdapter::durable_receipt_root(self.inner)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with durable_block_id(self) {
  DurableStorageAdapter::durable_block_id(self.inner)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with durable_cursor(self) {
  DurableStorageAdapter::durable_cursor(self.inner)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with commit_seq(self) {
  DurableStorageAdapter::commit_seq(self.inner)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with apply_count(self) {
  DurableStorageAdapter::apply_count(self.inner)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with pinned_snapshot(self) {
  DurableStorageAdapter::pinned_snapshot(self.inner)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with lookup_committed(
  self,
  bid_hex,
) {
  DurableStorageAdapter::lookup_committed(self.inner, bid_hex)
}

///|
impl DurableStorageAdapter for WbFaultingAdapter with atomic_commit(
  self,
  committed,
  next_store,
) {
  let mode = self.next_res
  self.next_res = AdapterCommitResult::Committed
  match mode {
    AdapterCommitResult::Committed =>
      DurableStorageAdapter::atomic_commit(self.inner, committed, next_store)
    AdapterCommitResult::LostAckAfterCommit => {
      let _ = DurableStorageAdapter::atomic_commit(
        self.inner,
        committed,
        next_store,
      )
      AdapterCommitResult::LostAckAfterCommit
    }
    _ => mode
  }
}

///|
fn make_saturation_test_coordinator(
  tx_count : Int,
) -> Coordinator[AccountProfile] {
  let alice_seed = derive_ed25519_seed("sat-guard-alice")
  let bob_seed = derive_ed25519_seed("sat-guard-bob")
  let alice_pk = ed25519_public_key_from_seed(alice_seed).unwrap()
  let bob_pk = ed25519_public_key_from_seed(bob_seed).unwrap()
  let alice_pk_hex = bytes_to_hex(alice_pk)
  let bob_pk_hex = bytes_to_hex(bob_pk)
  let parent = StateStore::from_entries([
    (
      account_key("alice"),
      encode_account_record({
        balance: 5000L,
        nonce: 0L,
        auth_key_id: "alice-k0",
        owner_pubkey_hex: alice_pk_hex,
      }),
    ),
  ])
  let keys : Map[String, Bytes] = Map([])
  keys["alice-k0"] = alice_pk
  let ctx : PrecheckContext = {
    chain_id: "selune-sat-test-1",
    profile_id: "account-v1",
    verifier_id: "verifier-v030",
    parent_root: parent.state_root(),
    block_height: 10L,
    active_suites: [{ suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L }],
    registered_keys: keys,
    max_tx_bytes: 4096,
    block_gas_cap: 1000L,
  }
  let checked : Array[CheckedTx] = []
  for slot = 0; slot < tx_count; slot = slot + 1 {
    let raw = make_account_raw_tx(
      "sat-tx-" + slot.to_string(),
      slot,
      ctx,
      @ct.CryptoSuite::Ed25519Pure,
      "alice",
      "alice-k0",
      alice_seed,
      20L,
      2L,
      AccountTx::Transfer(
        from="alice",
        to="bob",
        to_pubkey_hex=bob_pk_hex,
        amount=10L,
        expected_nonce=slot.to_int64(),
        fee=1L,
        step_gas_charges=[2L],
      ),
    )
    checked.push(public_precheck(raw, ctx).unwrap())
  }
  let limits = SchedulerLimits::from_ceiling(
    @ct.ResourceCeiling::default_v030(),
    16,
    65536,
    16,
  )
  let art = sha256_bytes(b"sat-guard-artifact")
  Coordinator::new(
    42L,
    AccountProfile::new(),
    ctx,
    art,
    parent,
    checked,
    limits,
  ).unwrap()
}

///|
test "SCR-025/027: advance_monotonic_counter_checked mirrors proved advance_ticket_fence across Int64 boundaries" {
  let i64_max : Int64 = 9223372036854775807L
  let i64_min : Int64 = -9223372036854775807L - 1L
  assert_eq(advance_monotonic_counter_checked(0L), (true, 1L))
  assert_eq(advance_monotonic_counter_checked(1L), (true, 2L))
  assert_eq(advance_monotonic_counter_checked(i64_max - 1L), (true, i64_max))
  assert_eq(advance_monotonic_counter_checked(i64_max), (false, i64_max))
  assert_eq(advance_monotonic_counter_checked(-1L), (false, -1L))
  assert_eq(advance_monotonic_counter_checked(i64_min), (false, i64_min))
}

///|
test "SCR-025/027: Coordinator dispatch_speculation fails closed on Int64.max_value counter saturation without wrapping" {
  let i64_max : Int64 = 9223372036854775807L

  // 1. next_ticket_id == Int64.max_value - 1 succeeds once, then saturates fail-closed
  let c_step = make_saturation_test_coordinator(2)
  c_step.next_ticket_id = i64_max - 1L
  let t0 = c_step.dispatch_speculation(0, "peer-a").unwrap()
  assert_eq(t0.ticket_id(), i64_max - 1L)
  assert_eq(c_step.next_ticket_id, i64_max)
  assert_eq(c_step.next_snapshot_id, 2L)
  assert_eq(
    c_step.dispatch_speculation(1, "peer-a"),
    Err(AdmissionDenial::CounterSaturated),
  )
  assert_eq(c_step.next_ticket_id, i64_max)
  assert_eq(c_step.next_snapshot_id, 2L)
  assert_eq(c_step.slot_attempt_seq.get(1), None)
  assert_true(c_step.check_budget_invariants())

  // 2. Direct next_ticket_id == Int64.max_value fails closed without wrapping or partial mutation
  let c_tid = make_saturation_test_coordinator(1)
  c_tid.next_ticket_id = i64_max
  assert_eq(
    c_tid.dispatch_speculation(0, "peer-a"),
    Err(AdmissionDenial::CounterSaturated),
  )
  assert_eq(c_tid.next_ticket_id, i64_max)
  assert_eq(c_tid.next_snapshot_id, 1L)
  assert_eq(c_tid.slot_attempt_seq.get(0), None)
  assert_eq(c_tid.running.length(), 0)
  assert_true(c_tid.check_budget_invariants())

  // 3. Direct next_snapshot_id == Int64.max_value fails closed atomically (next_ticket_id untouched)
  let c_snap = make_saturation_test_coordinator(1)
  c_snap.next_snapshot_id = i64_max
  assert_eq(
    c_snap.dispatch_speculation(0, "peer-a"),
    Err(AdmissionDenial::CounterSaturated),
  )
  assert_eq(c_snap.next_ticket_id, 1L)
  assert_eq(c_snap.next_snapshot_id, i64_max)
  assert_eq(c_snap.slot_attempt_seq.get(0), None)
  assert_eq(c_snap.running.length(), 0)
  assert_true(c_snap.check_budget_invariants())

  // 4. Direct slot_attempt_seq[slot] == Int64.max_value fails closed atomically
  let c_att = make_saturation_test_coordinator(1)
  c_att.slot_attempt_seq[0] = i64_max
  assert_eq(
    c_att.dispatch_speculation(0, "peer-a"),
    Err(AdmissionDenial::CounterSaturated),
  )
  assert_eq(c_att.next_ticket_id, 1L)
  assert_eq(c_att.next_snapshot_id, 1L)
  assert_eq(c_att.slot_attempt_seq.get(0), Some(i64_max))
  assert_eq(c_att.running.length(), 0)
  assert_true(c_att.check_budget_invariants())
}

///|
test "SCR-025/027: Coordinator crash_restart fails closed on Int64.max_value epoch saturation without wrapping" {
  let i64_max : Int64 = 9223372036854775807L
  let coord = make_saturation_test_coordinator(1)
  coord.epoch = i64_max
  let inflight = coord.dispatch_speculation(0, "peer-a").unwrap()
  assert_eq(inflight.epoch(), i64_max)
  let late_reply = coord.execute_worker(inflight)

  // Crash/restart at epoch == Int64.max_value must NOT wrap epoch to Int64.min_value;
  // it must fence/halt the coordinator and drain active workers.
  coord.crash_restart()
  assert_eq(coord.epoch(), i64_max)
  assert_true(coord.epoch() > 0L)
  assert_eq(
    coord.phase(),
    CoordinatorPhase::Rejected(@ct.ProtocolErrorCode::StaleTicket),
  )
  assert_eq(coord.running.length(), 0)
  assert_eq(coord.draining.length(), 1)
  assert_eq(
    coord.dispatch_speculation(0, "peer-a"),
    Err(AdmissionDenial::NotApplying),
  )
  assert_eq(coord.advance_cursor(), AdvanceOutcome::BlockNotApplying)
  assert_eq(coord.seal(), Err(@ct.ProtocolErrorCode::StaleTicket))

  // A repeated crash_restart must remain halted and never resurrect or wrap epoch
  coord.crash_restart()
  assert_eq(coord.epoch(), i64_max)
  assert_eq(
    coord.phase(),
    CoordinatorPhase::Rejected(@ct.ProtocolErrorCode::StaleTicket),
  )

  // Late reply from the pre-crash ticket is drained and discarded cleanly
  assert_eq(
    coord.deliver_reply(late_reply),
    CompletionOutcome::DrainedAndDiscarded(ticket_id=inflight.ticket_id()),
  )
  assert_eq(coord.draining.length(), 0)
  assert_true(coord.check_budget_invariants())
}

///|
test "SCR-025: Coordinator seal and operational event seq saturate without wrapping at Int64.max_value" {
  let i64_max : Int64 = 9223372036854775807L
  let coord = make_saturation_test_coordinator(1)
  coord.next_seal_id = i64_max
  coord.next_event_seq = i64_max
  match coord.advance_cursor() {
    AdvanceOutcome::AdvancedInlineFallback(slot=0, ..) => ()
    _ => fail("expected inline advance for slot 0")
  }
  assert_eq(coord.seal(), Err(@ct.ProtocolErrorCode::StaleTicket))
  assert_eq(coord.next_seal_id, i64_max)
  assert_eq(
    coord.phase(),
    CoordinatorPhase::Rejected(@ct.ProtocolErrorCode::StaleTicket),
  )
  coord.record_op_event(
    0,
    0L,
    OperationalEventKind::StaleReplyDiscarded,
    "sat_check",
  )
  assert_eq(coord.next_event_seq, i64_max)
}
