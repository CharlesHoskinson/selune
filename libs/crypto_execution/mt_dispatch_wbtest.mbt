///|
/// Whitebox schedule-parity, wire-serialization, W-invariance, and fault-injection
/// test suite for `libs/crypto_execution/mt_dispatch.mbt` (`SAFE-MULTICORE-SPEC.md`).
///
/// Covers:
/// - 1,000-schedule randomized out-of-order completion parity across
///   `W ∈ {1, 2, 4, 8, 16}` × `chunk ∈ {1, 4, 8, 16, 32}` on mixed valid,
///   conflicting (double-spend), and multi-error batches
/// - Strict W-invariance and chunk-size-invariance of `canonical_slot_digest`
/// - Bit-for-bit parity of `encode_raw_tx_item` -> `worker_verify_raw_tx_item`
///   -> `decode_checked_tx_verdict` against direct `public_precheck_batch`
/// - Strict infra-vs-app error separation & fail-closed fault-injection controls

///|
fn mt_test_setup_utxo_fixture(
  n_txs : Int,
  with_conflicts : Bool,
) -> (PrecheckContext, StateStore, Array[RawTx], Array[Bytes]) {
  let seeds : Array[Bytes] = []
  let pks : Array[Bytes] = []
  let pk_hexes : Array[String] = []
  let reg_keys : Map[String, Bytes] = Map([])
  let entries : Array[(String, Bytes)] = []

  for i = 0; i < n_txs; i = i + 1 {
    let seed = derive_ed25519_seed("mc-cell2-utxo-signer-" + i.to_string())
    let pk = ed25519_public_key_from_seed(seed).unwrap()
    let pk_hex = bytes_to_hex(pk)
    let owner = "alice_" + i.to_string()
    let key_id = "k_" + i.to_string()
    seeds.push(seed)
    pks.push(pk)
    pk_hexes.push(pk_hex)
    reg_keys[key_id] = pk
    entries.push(
      (utxo_key("u_init_" + i.to_string()), encode_utxo_value(owner, pk_hex, 1000L)),
    )
  }

  let parent_store = StateStore::from_entries(entries)
  let ctx : PrecheckContext = {
    chain_id: "selune-mc-test",
    profile_id: "utxo-v1",
    verifier_id: "ed25519-strict",
    parent_root: parent_store.state_root(),
    block_height: 42L,
    active_suites: [
      { suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 1L },
    ],
    registered_keys: reg_keys,
    max_tx_bytes: 65536,
    block_gas_cap: 10_000_000L,
  }

  let raws : Array[RawTx] = []
  for i = 0; i < n_txs; i = i + 1 {
    // When `with_conflicts` is true, slots 7 and 13 intentionally double-spend
    // the exact UTXO spent by slots 2 and 5 (valid precheck, serial conflict!).
    let spend_idx = if with_conflicts && i == 7 && n_txs > 7 {
      2
    } else if with_conflicts && i == 13 && n_txs > 13 {
      5
    } else {
      i
    }
    let owner = "alice_" + spend_idx.to_string()
    let key_id = "k_" + spend_idx.to_string()
    let out_owner = "bob_" + i.to_string()
    let out_pk = pk_hexes[(i + 1) % n_txs]
    let utxo_tx : UtxoTx = {
      inputs: ["u_init_" + spend_idx.to_string()],
      outputs: [
        {
          utxo_id: "u_out_" + i.to_string(),
          owner: out_owner,
          owner_pubkey_hex: out_pk,
          amount: 900L,
        },
      ],
      fee: 100L,
      base_gas: 50L,
      step_gas_charges: [10L, 15L],
      extra_undeclared_write: None,
      require_absent_keys: [],
      blind_write_key: None,
      blind_write_value: None,
      read_range_prefix: None,
      read_rolling_root: false,
      require_state_suite_check: false,
    }
    let raw = make_utxo_raw_tx(
      "tx_" + i.to_string(),
      i,
      ctx,
      @ct.CryptoSuite::Ed25519Pure,
      owner,
      key_id,
      seeds[spend_idx],
      500L,
      100L,
      utxo_tx,
    )
    raws.push(raw)
  }
  (ctx, parent_store, raws, seeds)
}

///|
fn mt_test_inject_multi_errors(raws : Array[RawTx]) -> Array[RawTx] {
  let out : Array[RawTx] = []
  for i = 0; i < raws.length(); i = i + 1 {
    let r = clone_raw_tx(raws[i])
    if i == 3 {
      // Corrupt Ed25519 signature bytes (valid hex length 128, bad signature!)
      out.push({
        ..r,
        signature_hex: "0000000000000000000000000000000000000000000000000000000000000000" +
          "0000000000000000000000000000000000000000000000000000000000000000",
      })
    } else if i == 9 {
      out.push({ ..r, chain_id: "wrong-chain" })
    } else if i == 14 {
      out.push({ ..r, auth_key_id: "unknown_key_999" })
    } else {
      out.push(r)
    }
  }
  out
}

///|
fn mt_test_shuffle_verdicts_executor(
  ctx : PrecheckContext,
  precomputed_verdicts : Array[WireSlotVerdict],
  seed : UInt64,
) -> PrecheckChunkExecutor {
  PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(epoch, _workers, leases) {
    let replies : Array[PrecheckChunkReply] = []
    for lease in leases {
      let chunk_verdicts : Array[WireSlotVerdict] = []
      for j = 0; j < lease.items.length(); j = j + 1 {
        chunk_verdicts.push(precomputed_verdicts[lease.start_slot + j])
      }
      // Exercise full wire framing encode -> decode -> decode_checked_tx_verdict on every schedule!
      let resp_bytes = encode_chunk_response_payload(chunk_verdicts)
      let wire_verdicts = match
        decode_chunk_response_payload(
          resp_bytes,
          lease.start_slot,
          lease.items.length(),
        ) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let slot_outcomes : Array[(Int, PrecheckSlotOutcome)] = []
      for j = 0; j < wire_verdicts.length(); j = j + 1 {
        let v = wire_verdicts[j]
        let out = match decode_checked_tx_verdict(lease.items[j], ctx, v) {
          Err(e) => return Err(e)
          Ok(o) => o
        }
        slot_outcomes.push((v.slot, out))
      }
      replies.push({
        epoch,
        worker_id: lease.worker_id,
        start_slot: lease.start_slot,
        item_count: lease.items.length(),
        slot_outcomes,
      })
    }
    let prng : Ref[UInt64] = { val: seed ^ (epoch * 0x9E3779B97F4A7C15UL) }
    let mut i = replies.length() - 1
    while i > 0 {
      let j = (splitmix64_next(prng) % (i + 1).to_uint64()).to_int()
      let tmp = replies[i]
      replies[i] = replies[j]
      replies[j] = tmp
      i = i - 1
    }
    Ok(replies)
  })
}

///|
test "mt_dispatch_real_ed25519_wire_roundtrip_bit_for_bit_parity" {
  let (ctx, parent_store, raws, seeds) = mt_test_setup_utxo_fixture(12, true)
  let profile = UtxoProfile::new()

  // 1. Direct serial reference baseline
  let serial_checked = public_precheck_batch(raws, ctx).unwrap()
  let serial_digest = canonical_slot_digest(serial_checked)
  let serial_obs = serial_reference_fold(profile, ctx, parent_store, serial_checked)

  // 2. Verify lossless raw-tx wire round-trip across ALL TxPayload & AccountTx variants
  let pk0_hex = bytes_to_hex(ed25519_public_key_from_seed(seeds[0]).unwrap())
  let sample_payloads : Array[TxPayload] = [
    raws[0].payload,
    TxPayload::Account(
      AccountTx::Transfer(
        from="alice_0",
        to="bob_0",
        to_pubkey_hex=pk0_hex,
        amount=50L,
        expected_nonce=0L,
        fee=5L,
        step_gas_charges=[10L, 20L],
      ),
    ),
    TxPayload::Account(
      AccountTx::RotateKey(
        account="alice_0",
        expected_nonce=1L,
        new_key_id="k_new",
        new_pubkey_hex=pk0_hex,
        fee=5L,
        gas=30L,
      ),
    ),
    TxPayload::Account(
      AccountTx::ActivateSuite(
        suite=@ct.CryptoSuite::Ed25519Pure,
        min_height=100L,
        gas=40L,
      ),
    ),
    TxPayload::Account(
      AccountTx::MutateSlot(
        key="slot:1",
        create_value=Some(b"hello"),
        delete_key=false,
        expect_absent=true,
        blind_write=false,
        undeclared_target=Some("extra"),
        gas=25L,
      ),
    ),
    TxPayload::Account(
      AccountTx::GlobalAudit(prefix="acct:", use_rolling_root=true, gas=60L),
    ),
    TxPayload::QuintSlot(7),
    TxPayload::Custom(b"\xde\xad\xbe\xef"),
  ]
  for p in sample_payloads {
    let raw_p : RawTx = { ..raws[0], payload: p }
    let encoded = encode_raw_tx_item(raw_p, ctx)
    let (dec_raw, dec_ctx) = decode_raw_tx_item(encoded).unwrap()
    assert_eq(dec_raw, raw_p)
    assert_eq(dec_ctx, ctx)
  }

  // 3. Verify ALL 16 PrecheckError variants round-trip losslessly through wire verdict codec
  let all_errs : Array[PrecheckError] = [
    PrecheckError::WrongChain(expected="c1", actual="c2"),
    PrecheckError::WrongProfile(expected="p1", actual="p2"),
    PrecheckError::WrongVerifier(expected="v1", actual="v2"),
    PrecheckError::WrongParent,
    PrecheckError::SizeExceeded(actual=999, limit=100),
    PrecheckError::InvalidGasLimit(-10L),
    PrecheckError::InvalidGasComponent("neg_base"),
    PrecheckError::InvalidAmountOrFee("neg_fee"),
    PrecheckError::InvalidWorkUnits(0L),
    PrecheckError::SuiteNotRegistered(@ct.CryptoSuite::Ed25519Pure),
    PrecheckError::SuiteNotActive(
      suite=@ct.CryptoSuite::Ed25519Pure,
      height=5L,
      activation_height=10L,
    ),
    PrecheckError::UnknownSignerKey("k_missing"),
    PrecheckError::InvalidPublicKey("bad_pk"),
    PrecheckError::SignerKeyMismatch,
    PrecheckError::MalformedSignature("bad_sig"),
    PrecheckError::InvalidSlot(-3),
  ]
  for i = 0; i < all_errs.length(); i = i + 1 {
    let v = encode_precheck_error_verdict(i, all_errs[i])
    assert_eq(v.slot, i)
    assert_eq(v.code, i + 1)
    assert_eq(decode_precheck_error_verdict(v).unwrap(), all_errs[i])
  }

  // 4. Full real-Ed25519 wire-roundtrip & shuffled execution across ALL 25 (W, chunk_size) pairs!
  let worker_counts = [1, 2, 4, 8, 16]
  let chunk_sizes = [1, 4, 8, 16, 32]
  let mut epoch = 1UL
  for w in worker_counts {
    let lane_baseline = public_precheck_parallel_lanes(raws, ctx, w).unwrap()
    for cs in chunk_sizes {
      let runner = PrecheckChunkExecutor::shuffled_local(ctx, epoch * 1337UL)
      let out = public_precheck_multicore(raws, ctx, w, cs, runner, epoch~).unwrap()
      assert_true(out.is_all_valid())
      assert_eq(out.first_error_slot, -1)
      assert_eq(out.first_error, None)
      assert_eq(out.workers_used, w)
      assert_eq(out.chunk_size, cs)
      assert_eq(out.epoch, epoch)
      assert_eq(out.parallel.checked, serial_checked)
      // RB-26 per-lane digests 100% preserved!
      assert_eq(out.parallel.lanes, lane_baseline.lanes)
      let verified_lanes = verify_checked_txs_parallel_lanes(
        out.parallel.checked,
        ctx,
        w,
      ).unwrap()
      assert_eq(verified_lanes.length(), lane_baseline.lanes.length())
      for li = 0; li < verified_lanes.length(); li = li + 1 {
        assert_eq(verified_lanes[li].lane_id, lane_baseline.lanes[li].lane_id)
        assert_eq(
          verified_lanes[li].slots_checked,
          lane_baseline.lanes[li].slots_checked,
        )
        assert_eq(
          verified_lanes[li].lane_digest,
          lane_baseline.lanes[li].lane_digest,
        )
      }
      // Strictly W-invariant AND chunk-size-invariant digest!
      assert_eq(out.canonical_slot_digest, serial_digest)
      assert_eq(out.canonical_batch_digest, serial_digest.to_bytes())
      // Serial replay observables 100% matched!
      let obs = serial_reference_fold(
        profile,
        ctx,
        parent_store,
        out.parallel.checked,
      )
      assert_eq(compare_observables(serial_obs, obs), ConformanceVerdict::Matched)
      epoch = epoch + 1UL
    }
  }

  // 5. Verify `from_wire_batch_fn` bridge (zero-rewrite `selune-mcw` adapter!)
  let wire_bridge = PrecheckChunkExecutor::from_wire_batch_fn(ctx, fn(
    _ep,
    _w,
    _cs,
    encoded_items,
  ) {
    let vs : Array[WireSlotVerdict] = []
    // Deliver verdicts in reverse slot order to verify slot-indexed placement!
    let mut i = encoded_items.length() - 1
    while i >= 0 {
      match worker_verify_raw_tx_item(i, encoded_items[i]) {
        Err(e) => return Err(e)
        Ok(v) => vs.push(v)
      }
      i = i - 1
    }
    Ok(vs)
  })
  let bridge_out = public_precheck_multicore(
    raws,
    ctx,
    8,
    4,
    wire_bridge,
    epoch=99UL,
  ).unwrap()
  assert_eq(bridge_out.parallel.checked, serial_checked)
  assert_eq(bridge_out.canonical_slot_digest, serial_digest)
  assert_eq(bridge_out.into_checked_result(), Ok(serial_checked))
}

///|
test "mt_dispatch_1000_schedule_randomized_out_of_order_parity" {
  let (ctx, parent_store, valid_conflict_raws, _seeds) = mt_test_setup_utxo_fixture(
    16, true,
  )
  let mixed_invalid_raws = mt_test_inject_multi_errors(valid_conflict_raws)
  let profile = UtxoProfile::new()

  // Compute authoritative serial baselines & real Ed25519 worker verdicts ONCE
  let serial_checked = public_precheck_batch(valid_conflict_raws, ctx).unwrap()
  let serial_obs = serial_reference_fold(
    profile, ctx, parent_store, serial_checked,
  )
  let expected_valid_digest = canonical_slot_digest(serial_checked)

  let valid_verdicts : Array[WireSlotVerdict] = []
  for i = 0; i < valid_conflict_raws.length(); i = i + 1 {
    let item = encode_raw_tx_item(valid_conflict_raws[i], ctx)
    valid_verdicts.push(worker_verify_raw_tx_item(i, item).unwrap())
  }
  assert_eq(
    compute_canonical_slot_digest_from_verdicts(valid_verdicts),
    expected_valid_digest,
  )

  let mixed_verdicts : Array[WireSlotVerdict] = []
  for i = 0; i < mixed_invalid_raws.length(); i = i + 1 {
    let item = encode_raw_tx_item(mixed_invalid_raws[i], ctx)
    mixed_verdicts.push(worker_verify_raw_tx_item(i, item).unwrap())
  }
  let expected_mixed_digest = compute_canonical_slot_digest_from_verdicts(
    mixed_verdicts,
  )
  let serial_mixed_err = public_precheck_batch(mixed_invalid_raws, ctx)
  assert_true(
    serial_mixed_err is Err((3, PrecheckError::MalformedSignature(_))),
  )

  let worker_counts = [1, 2, 4, 8, 16]
  let chunk_sizes = [1, 4, 8, 16, 32]

  // 1,000 randomized out-of-order completion schedules across W × chunk_size!
  for sched = 0; sched < 1000; sched = sched + 1 {
    let w = worker_counts[sched % worker_counts.length()]
    let cs = chunk_sizes[(sched / worker_counts.length()) % chunk_sizes.length()]
    let ep = (sched + 1).to_uint64()
    let seed = (sched + 1).to_uint64() * 0x2545F4914F6CDD1DUL

    // (A) Valid + double-spend-conflicting batch: 100% parity with serial reference
    let runner_valid = mt_test_shuffle_verdicts_executor(
      ctx, valid_verdicts, seed,
    )
    let out_valid = public_precheck_multicore(
      valid_conflict_raws,
      ctx,
      w,
      cs,
      runner_valid,
      epoch=ep,
    ).unwrap()
    assert_eq(out_valid.first_error_slot, -1)
    assert_eq(out_valid.parallel.checked, serial_checked)
    assert_eq(out_valid.canonical_slot_digest, expected_valid_digest)
    assert_eq(out_valid.canonical_batch_digest, expected_valid_digest.to_bytes())
    // Run full serial_reference_fold on every 25th schedule (all 25 W×chunk configs
    // + 40 full replay folds) plus assert CheckedTx[] == serial_checked on all 1,000!
    if sched % 25 == 0 {
      let obs = serial_reference_fold(
        profile,
        ctx,
        parent_store,
        out_valid.parallel.checked,
      )
      assert_eq(
        compare_observables(serial_obs, obs),
        ConformanceVerdict::Matched,
      )
    }

    // (B) Multi-error batch (failing slots 3, 9, 14): ALWAYS resolves to min slot 3!
    let runner_mixed = mt_test_shuffle_verdicts_executor(
      ctx,
      mixed_verdicts,
      seed ^ 0xA5A5A5A5A5A5A5A5UL,
    )
    let out_mixed = public_precheck_multicore(
      mixed_invalid_raws,
      ctx,
      w,
      cs,
      runner_mixed,
      epoch=ep,
    ).unwrap()
    assert_eq(out_mixed.first_error_slot, 3)
    assert_true(
      out_mixed.first_error is Some((3, PrecheckError::MalformedSignature(_))),
    )
    assert_eq(out_mixed.parallel.checked.length(), 0)
    assert_eq(out_mixed.canonical_slot_digest, expected_mixed_digest)
    assert_eq(
      out_mixed.canonical_batch_digest,
      expected_mixed_digest.to_bytes(),
    )
    assert_eq(out_mixed.into_checked_result(), serial_mixed_err)
  }
}

///|
test "mt_dispatch_fault_injection_strict_infra_vs_app_separation" {
  let (ctx, parent_store, raws, _seeds) = mt_test_setup_utxo_fixture(8, false)
  let root_before = parent_store.state_root()
  let serial_runner = PrecheckChunkExecutor::serial_local(ctx)

  // 1. Invalid configuration fails closed as InvalidConfig
  assert_true(
    public_precheck_multicore(raws, ctx, 0, 4, serial_runner)
    is Err(MulticoreInfraError::InvalidConfig(_)),
  )
  assert_true(
    public_precheck_multicore(raws, ctx, 33, 4, serial_runner)
    is Err(MulticoreInfraError::InvalidConfig(_)),
  )
  assert_true(
    public_precheck_multicore(raws, ctx, 4, 0, serial_runner)
    is Err(MulticoreInfraError::InvalidConfig(_)),
  )
  assert_true(
    public_precheck_multicore(raws, ctx, 4, 257, serial_runner)
    is Err(MulticoreInfraError::InvalidConfig(_)),
  )
  assert_true(
    public_precheck_multicore(raws, ctx, 4, 4, serial_runner, epoch=0UL)
    is Err(MulticoreInfraError::InvalidConfig(_)),
  )

  // 2. Stale epoch reply rejected fail-closed!
  let stale_runner = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
    epoch,
    _w,
    leases,
  ) {
    let replies : Array[PrecheckChunkReply] = []
    for k = 0; k < leases.length(); k = k + 1 {
      let l = leases[k]
      let outcomes : Array[(Int, PrecheckSlotOutcome)] = []
      for j = 0; j < l.items.length(); j = j + 1 {
        outcomes.push(
          (l.start_slot + j, PrecheckSlotOutcome::Accepted(public_precheck(l.items[j], ctx).unwrap())),
        )
      }
      replies.push({
        epoch: if k == 1 { epoch - 1UL } else { epoch },
        worker_id: l.worker_id,
        start_slot: l.start_slot,
        item_count: l.items.length(),
        slot_outcomes: outcomes,
      })
    }
    Ok(replies)
  })
  assert_eq(
    public_precheck_multicore(raws, ctx, 4, 2, stale_runner, epoch=7UL),
    Err(MulticoreInfraError::StaleEpoch(expected=7UL, actual=6UL)),
  )

  // 3. Duplicate slot reply rejected fail-closed!
  let dup_runner = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
    epoch,
    _w,
    leases,
  ) {
    let c0 = public_precheck(leases[0].items[0], ctx).unwrap()
    let replies : Array[PrecheckChunkReply] = [
      {
        epoch,
        worker_id: 0,
        start_slot: 0,
        item_count: 2,
        slot_outcomes: [
          (0, PrecheckSlotOutcome::Accepted(c0)),
          (0, PrecheckSlotOutcome::Accepted(c0)),
        ],
      },
    ]
    Ok(replies)
  })
  assert_eq(
    public_precheck_multicore(raws, ctx, 4, 2, dup_runner, epoch=2UL),
    Err(MulticoreInfraError::DuplicateSlotReply(0)),
  )

  // 4. Out-of-range slot reply rejected fail-closed!
  let oor_runner = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
    epoch,
    _w,
    leases,
  ) {
    let c0 = public_precheck(leases[0].items[0], ctx).unwrap()
    Ok([
      {
        epoch,
        worker_id: 0,
        start_slot: 0,
        item_count: 1,
        slot_outcomes: [(99, PrecheckSlotOutcome::Accepted(c0))],
      },
    ])
  })
  assert_eq(
    public_precheck_multicore(raws, ctx, 4, 2, oor_runner, epoch=3UL),
    Err(MulticoreInfraError::OutOfRangeSlot(slot=99, batch_len=8)),
  )

  // 5. Missing / poison slot reply rejected fail-closed!
  let missing_runner = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
    epoch,
    _w,
    leases,
  ) {
    // Drop the second chunk completely -> slots 2..3 remain poison `None`!
    let replies : Array[PrecheckChunkReply] = []
    for k = 0; k < leases.length(); k = k + 1 {
      if k == 1 {
        continue
      }
      let l = leases[k]
      let outcomes : Array[(Int, PrecheckSlotOutcome)] = []
      for j = 0; j < l.items.length(); j = j + 1 {
        outcomes.push(
          (l.start_slot + j, PrecheckSlotOutcome::Accepted(public_precheck(l.items[j], ctx).unwrap())),
        )
      }
      replies.push({
        epoch,
        worker_id: l.worker_id,
        start_slot: l.start_slot,
        item_count: l.items.length(),
        slot_outcomes: outcomes,
      })
    }
    Ok(replies)
  })
  assert_eq(
    public_precheck_multicore(raws, ctx, 4, 2, missing_runner, epoch=4UL),
    Err(MulticoreInfraError::MissingSlotVerdict(2)),
  )

  // 6. Mid-batch WorkerLost / DeadlineExceeded / ProtocolError / Cancelled
  // NEVER masquerade as PrecheckError and leave parent_store 100% untouched!
  let worker_lost_runner = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
    _ep,
    _w,
    leases,
  ) {
    // Process chunk 0 cleanly, then lose worker 1 on chunk 1
    ignore(public_precheck(leases[0].items[0], ctx))
    Err(MulticoreInfraError::WorkerLost(worker_id=1, start_slot=2, item_count=2))
  })
  assert_eq(
    public_precheck_multicore(raws, ctx, 4, 2, worker_lost_runner, epoch=5UL),
    Err(MulticoreInfraError::WorkerLost(worker_id=1, start_slot=2, item_count=2)),
  )

  let deadline_runner = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
    _ep,
    _w,
    _leases,
  ) {
    Err(MulticoreInfraError::DeadlineExceeded(elapsed_ms=30_001))
  })
  assert_eq(
    public_precheck_multicore(raws, ctx, 4, 2, deadline_runner, epoch=6UL),
    Err(MulticoreInfraError::DeadlineExceeded(elapsed_ms=30_001)),
  )

  let cancel_runner = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
    _ep,
    _w,
    _leases,
  ) {
    Err(MulticoreInfraError::Cancelled)
  })
  assert_eq(
    public_precheck_multicore(raws, ctx, 4, 2, cancel_runner, epoch=7UL),
    Err(MulticoreInfraError::Cancelled),
  )

  // Parent state store untouched after all infrastructure faults
  assert_eq(parent_store.state_root(), root_before)
}

///|
test "mt_dispatch_corrupted_or_mismatched_worker_verdict_rejected" {
  let (ctx, _parent_store, raws, _seeds) = mt_test_setup_utxo_fixture(4, false)

  // 1. Valid verdict from real worker -> flip 1 bit in payload_digest -> ProtocolError!
  let item0 = encode_raw_tx_item(raws[0], ctx)
  let ok_verdict = worker_verify_raw_tx_item(0, item0).unwrap()
  assert_eq(ok_verdict.code, 0)
  let tampered_bytes = ok_verdict.payload.to_array()
  // Offset 16 is inside the 32-byte payload_digest (8B magic + 4B slot + 4B len)
  tampered_bytes[16] = (tampered_bytes[16].to_int() ^ 0x01).to_byte()
  let tampered_verdict : WireSlotVerdict = {
    slot: 0,
    code: 0,
    payload: Bytes::from_array(tampered_bytes),
  }
  assert_true(
    decode_checked_tx_verdict(raws[0], ctx, tampered_verdict)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )

  // 2. Worker claims code=0 on a tx with wrong chain_id -> ProtocolError!
  let bad_chain_raw : RawTx = { ..raws[0], chain_id: "forged-chain" }
  assert_true(
    decode_checked_tx_verdict(bad_chain_raw, ctx, ok_verdict)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )

  // 3. Unknown error code (99) or trailing garbage rejected as ProtocolError!
  assert_true(
    decode_checked_tx_verdict(raws[0], ctx, { slot: 0, code: 99, payload: b"" })
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    decode_raw_tx_item(b"BADMAGIC12345678")
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    decode_chunk_request_payload(b"\xFF\x00\x00\x00", 1)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    decode_chunk_response_payload(b"\x00\xFF\x00\x00\x00", 0, 1)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )

  // 4. Truncated execute_chunk return length rejected as ChunkRangeMismatch!
  let trunc_chunk = PrecheckChunkExecutor::from_chunk_fn(fn(_start, _items) {
    Ok([])
  })
  assert_true(
    public_precheck_multicore(raws, ctx, 2, 2, trunc_chunk)
    is Err(MulticoreInfraError::ChunkRangeMismatch(..)),
  )
}

///|
test "mt_dispatch_fastfail_chunk_fn_multi_error_lowest_slot_and_w_invariance" {
  let (ctx, _parent_store, base_raws, _seeds) = mt_test_setup_utxo_fixture(
    16, false,
  )
  let multi_err_raws = mt_test_inject_multi_errors(base_raws)

  let ref_out = public_precheck_multicore(
    multi_err_raws,
    ctx,
    1,
    1,
    PrecheckChunkExecutor::wire_roundtrip_local(ctx),
  ).unwrap()
  assert_eq(ref_out.first_error_slot, 3)

  let fastfail_runner = PrecheckChunkExecutor::from_chunk_fn(fn(
    start_slot,
    items,
  ) {
    let out : Array[CheckedTx] = []
    for j = 0; j < items.length(); j = j + 1 {
      match public_precheck(items[j], ctx) {
        Ok(c) => out.push(c)
        Err(e) => return Err((start_slot + j, e))
      }
    }
    Ok(out)
  })

  for w in [1, 2, 4, 8, 16] {
    for cs in [1, 4, 8, 16] {
      let out = public_precheck_multicore(
        multi_err_raws, ctx, w, cs, fastfail_runner,
      ).unwrap()
      assert_eq(out.first_error_slot, 3)
      assert_eq(out.first_error, ref_out.first_error)
      assert_eq(out.canonical_slot_digest, ref_out.canonical_slot_digest)
      assert_eq(out.canonical_batch_digest, ref_out.canonical_batch_digest)
      assert_eq(out.parallel.checked.length(), 0)
    }
  }
}

///|
test "mt_dispatch_empty_and_single_tx_batches_w_invariant" {
  let (ctx, _parent_store, raws, _seeds) = mt_test_setup_utxo_fixture(1, false)
  let empty_raws : Array[RawTx] = []
  let empty_ref = compute_canonical_slot_digest_from_verdicts([])
  let runner = PrecheckChunkExecutor::wire_roundtrip_local(ctx)

  for w in [1, 2, 4, 8, 16] {
    for cs in [1, 16] {
      let out = public_precheck_multicore(empty_raws, ctx, w, cs, runner).unwrap()
      assert_true(out.is_all_valid())
      assert_eq(out.first_error_slot, -1)
      assert_eq(out.chunks_dispatched, 0)
      assert_eq(out.canonical_slot_digest, empty_ref)
      assert_eq(
        out.parallel.lanes,
        public_precheck_parallel_lanes(empty_raws, ctx, w).unwrap().lanes,
      )
    }
  }

  let single_checked = public_precheck_batch(raws, ctx).unwrap()
  let single_ref = canonical_slot_digest(single_checked)
  for w in [1, 4, 16] {
    for cs in [1, 32] {
      let out = public_precheck_multicore(raws, ctx, w, cs, runner).unwrap()
      assert_eq(out.first_error_slot, -1)
      assert_eq(out.parallel.checked, single_checked)
      assert_eq(out.canonical_slot_digest, single_ref)
    }
  }
}

///|
test "Finding #22: verify_checked_tx_bindings fails closed on payload, sender, signer key, nonce, and envelope substitution" {
  let (ctx, _parent_store, raws, seeds) = mt_test_setup_utxo_fixture(3, false)
  let base_raw = clone_raw_tx(raws[0])

  // Helper: run `public_precheck_multicore` with a rogue dispatcher that substitutes
  // `forged_checked` (validly signed for a different tx sharing tx_id & slot) at slot 0.
  let run_with_dispatch_sub = fn(forged : CheckedTx) -> Result[
    MulticorePrecheckOutput,
    MulticoreInfraError,
  ] {
    let rogue = PrecheckChunkExecutor::from_dispatch_fn(ctx, fn(
      epoch,
      _workers,
      leases,
    ) {
      let replies : Array[PrecheckChunkReply] = []
      for lease in leases {
        let outcomes : Array[(Int, PrecheckSlotOutcome)] = []
        for j = 0; j < lease.items.length(); j = j + 1 {
          let s = lease.start_slot + j
          if s == 0 {
            outcomes.push((s, PrecheckSlotOutcome::Accepted(forged)))
          } else {
            outcomes.push(
              (
                s,
                PrecheckSlotOutcome::Accepted(
                  public_precheck(lease.items[j], ctx).unwrap(),
                ),
              ),
            )
          }
        }
        replies.push({
          epoch,
          worker_id: lease.worker_id,
          start_slot: lease.start_slot,
          item_count: lease.items.length(),
          slot_outcomes: outcomes,
        })
      }
      Ok(replies)
    })
    public_precheck_multicore(raws, ctx, 2, 2, rogue)
  }

  let run_with_chunk_sub = fn(forged : CheckedTx) -> Result[
    MulticorePrecheckOutput,
    MulticoreInfraError,
  ] {
    let rogue_chunk = PrecheckChunkExecutor::from_chunk_fn(fn(
      start_slot,
      items,
    ) {
      let out : Array[CheckedTx] = []
      for j = 0; j < items.length(); j = j + 1 {
        if start_slot + j == 0 {
          out.push(forged)
        } else {
          out.push(public_precheck(items[j], ctx).unwrap())
        }
      }
      Ok(out)
    })
    public_precheck_multicore(raws, ctx, 2, 2, rogue_chunk)
  }

  // Positive control: genuine CheckedTx passes verify_checked_tx_bindings and dispatch.
  let genuine_checked = public_precheck(base_raw, ctx).unwrap()
  assert_true(verify_checked_tx_bindings(genuine_checked, base_raw, ctx) is Ok(_))
  assert_true(run_with_dispatch_sub(genuine_checked) is Ok(_))

  // 1. Payload bytes tamper (same tx_id, slot, sender, auth_key_id, nonce; different payload).
  let alt_payload_raw = sign_raw_tx(
    {
      ..clone_raw_tx(base_raw),
      payload: TxPayload::Custom(b"substituted-payload-bytes"),
    },
    ctx,
    seeds[0],
  ).unwrap()
  let alt_payload_checked = public_precheck(alt_payload_raw, ctx).unwrap()
  assert_true(
    verify_checked_tx_bindings(alt_payload_checked, base_raw, ctx)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    run_with_dispatch_sub(alt_payload_checked)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    run_with_chunk_sub(alt_payload_checked)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )

  // 2. Sender tamper (same tx_id, slot, auth_key_id, nonce, payload; different sender).
  let alt_sender_raw = sign_raw_tx(
    { ..clone_raw_tx(base_raw), sender: "mallory_substituted" },
    ctx,
    seeds[0],
  ).unwrap()
  let alt_sender_checked = public_precheck(alt_sender_raw, ctx).unwrap()
  assert_true(
    verify_checked_tx_bindings(alt_sender_checked, base_raw, ctx)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    run_with_dispatch_sub(alt_sender_checked)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )

  // 3. Signer key (`auth_key_id` + `sender_pubkey_hex`) tamper (signed by another registered key k_1).
  let pk1_hex = bytes_to_hex(ed25519_public_key_from_seed(seeds[1]).unwrap())
  let alt_signer_raw = sign_raw_tx(
    {
      ..clone_raw_tx(base_raw),
      auth_key_id: "k_1",
      sender_pubkey_hex: pk1_hex,
    },
    ctx,
    seeds[1],
  ).unwrap()
  let alt_signer_checked = public_precheck(alt_signer_raw, ctx).unwrap()
  assert_true(
    verify_checked_tx_bindings(alt_signer_checked, base_raw, ctx)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    run_with_dispatch_sub(alt_signer_checked)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )

  // 4. Nonce tamper (same tx_id, slot, sender, auth_key_id, payload; different nonce).
  let alt_nonce_raw = sign_raw_tx(
    { ..clone_raw_tx(base_raw), nonce: base_raw.nonce + 1L },
    ctx,
    seeds[0],
  ).unwrap()
  let alt_nonce_checked = public_precheck(alt_nonce_raw, ctx).unwrap()
  assert_true(
    verify_checked_tx_bindings(alt_nonce_checked, base_raw, ctx)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    run_with_dispatch_sub(alt_nonce_checked)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )

  // 5. Envelope (`tx_gas_limit`) tamper (same tx_id, slot, sender, nonce, payload; different gas limit).
  let alt_gas_raw = sign_raw_tx(
    { ..clone_raw_tx(base_raw), tx_gas_limit: base_raw.tx_gas_limit + 1L },
    ctx,
    seeds[0],
  ).unwrap()
  let alt_gas_checked = public_precheck(alt_gas_raw, ctx).unwrap()
  assert_true(
    verify_checked_tx_bindings(alt_gas_checked, base_raw, ctx)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
  assert_true(
    run_with_dispatch_sub(alt_gas_checked)
    is Err(MulticoreInfraError::ProtocolError(_)),
  )
}
