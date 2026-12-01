///|
/// Whitebox tests for `conway_multicore.mbt` (MC Cell 4 of 5) and review accuracy fixes:
/// - Bit-identical 4-epoch SMT `final_root` & W-invariant `precheck_digest` across
///   `W in {1, 2, 4, 8, 16}` x `chunk in {1, 4, 8, 16, 32}` + randomized out-of-order chunks
/// - Conflict-heavy chained UTxOs & deterministic double-spend rejection slot parity
/// - Multi-error Phase 1 `first_error_slot` precedence & CIP-49 error-vs-false split
/// - Fail-closed worker fault injection (zero partial SMT root mutation)
/// - 4,000-tx independent & conflict-heavy Conway fixture generator
/// - Review accuracy fixes (InvalidScenario error, HighSRejected detail text, rule order)
///   and direct runtime linkage to formally proved `@ck.*` kernels.

///|
test "MC-01 4-epoch SMT final_root and precheck_digest parity across W=1..16, chunk=1..32, out-of-order" {
  let serial_rep = run_canonical_multi_epoch_trace()
  let expected_root = "4e774b04be41c5bc3e736a5d80648c8476e715af1858b2bddbc6e63bf2fce5a6"
  assert_eq(serial_rep.final_root, expected_root)

  let workers_list = [1, 2, 4, 8, 16]
  let chunks_list = [1, 4, 8, 16, 32]
  let mut ref_digests : Array[@ct.Digest32]? = None

  for wi = 0; wi < workers_list.length(); wi = wi + 1 {
    let w = workers_list[wi]
    for ci = 0; ci < chunks_list.length(); ci = ci + 1 {
      let cs = chunks_list[ci]
      let runner = in_process_chunk_runner(w, cs)
      let (mc_rep, digs) = run_canonical_multi_epoch_trace_multicore(w, cs, runner).unwrap()
      assert_eq(mc_rep, serial_rep)
      assert_eq(mc_rep.final_root, expected_root)
      match ref_digests {
        None => ref_digests = Some(digs)
        Some(expected_digs) => assert_eq(digs, expected_digs)
      }
      // Out-of-order randomized chunk completion MUST yield bit-identical roots & digests
      let ooo_seed = (w * 1009 + cs * 37 + 17).to_uint64()
      let ooo_runner = out_of_order_chunk_runner(w, cs, ooo_seed)
      let (ooo_rep, ooo_digs) = run_canonical_multi_epoch_trace_multicore(w, cs, ooo_runner).unwrap()
      assert_eq(ooo_rep, serial_rep)
      assert_eq(ooo_rep.final_root, expected_root)
      match ref_digests {
        Some(expected_digs) => assert_eq(ooo_digs, expected_digs)
        None => ()
      }
    }
  }
}

///|
test "MC-02 conflict-heavy block parity (chained UTxOs + double-spend rejection) across W=1..16" {
  let verifier = real_cip49_verifier()
  // 1. Valid 48-tx conflict-heavy chained UTxO block with real Ed25519 + CIP-49 script hooks
  let fix_ok = make_conway_block_fixture(
    48,
    50,
    1337UL,
    inject_double_spend=false,
    sign_ed25519=true,
    cip49_every=12,
  )
  assert_true(fix_ok.expected_valid)
  assert_true(fix_ok.conflict_count > 10)
  let serial_out = apply_bbody(fix_ok.cas, fix_ok.ledger_state, fix_ok.block, verifier).unwrap()

  let mut ref_precheck : @ct.Digest32? = None
  for w in [1, 2, 4, 8, 16] {
    for cs in [1, 4, 8, 16] {
      let runner = out_of_order_chunk_runner(w, cs, (w * 919 + cs * 13).to_uint64())
      let mc_out = apply_bbody_multicore(
        fix_ok.cas,
        fix_ok.ledger_state,
        fix_ok.block,
        verifier,
        w,
        cs,
        runner,
      ).unwrap()
      assert_eq(mc_out.bbody.state_root, serial_out.state_root)
      assert_eq(mc_out.bbody.events, serial_out.events)
      assert_eq(mc_out.bbody.limits, serial_out.limits)
      assert_eq(mc_out.precheck.first_error_slot, -1)
      match ref_precheck {
        None => ref_precheck = Some(mc_out.precheck.precheck_digest)
        Some(d) => assert_eq(mc_out.precheck.precheck_digest, d)
      }
    }
  }

  // 2. Conflict-heavy double-spend block MUST reject at exact first_conflict_slot across all W/chunks
  let fix_dup = make_conway_block_fixture(
    32,
    40,
    2026UL,
    inject_double_spend=true,
    sign_ed25519=false,
  )
  assert_false(fix_dup.expected_valid)
  assert_true(fix_dup.first_conflict_slot > 0)
  let serial_err = apply_bbody(fix_dup.cas, fix_dup.ledger_state, fix_dup.block, verifier)
  let pre_root = ledger_state_root(1L, fix_dup.cas, fix_dup.ledger_state)

  for w in [1, 2, 4, 8, 16] {
    let runner = out_of_order_chunk_runner(w, 4, (w * 733 + 5).to_uint64())
    let mc_res = apply_bbody_multicore(
      fix_dup.cas,
      fix_dup.ledger_state,
      fix_dup.block,
      verifier,
      w,
      4,
      runner,
    )
    match (serial_err, mc_res) {
      (Err(se), Err(BbodyFailed(me))) => {
        assert_eq(me, se)
        match me {
          LedgersFailure(tx_index~, failure=ConwayUtxowFailure(UtxoFailure(BadInputsUTxO(_)))) =>
            assert_eq(tx_index, fix_dup.first_conflict_slot)
          _ => abort("expected BadInputsUTxO at first_conflict_slot")
        }
      }
      _ => abort("expected identical BbodyFailed error on double-spend block")
    }
  }
  // Parent ledger state root completely unchanged
  assert_eq(ledger_state_root(1L, fix_dup.cas, fix_dup.ledger_state), pre_root)
}

///|
test "MC-03 Phase 1 multi-error first_error_slot precedence and CIP-49 error-vs-false split" {
  let pp = PParams::default_conway()
  let (pub_c, pub_u, dig_b, sig_low, sig_high) = sample_cip49_vector()
  let alice = mk_addr("alice")

  // Build 4 txs:
  // slot 0: valid CIP-49 high-S inverted (not(verify(high_s)) == true -> PRECHECK_STATUS_OK!)
  // slot 1: malformed 65B uncompressed pubkey EVEN with invert=true -> PRECHECK_STATUS_CIP49_ABORT_MALFORMED!
  // slot 2: tampered Ed25519 signature -> PRECHECK_STATUS_INVALID_ED25519!
  // slot 3: valid CIP-49 low-S -> PRECHECK_STATUS_OK!
  let sc_inv_ok : ScriptRef = {
    script_hash: "sc0",
    kind: PlutusV3,
    size_bytes: 64,
    program: Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=sig_high, invert=true),
  }
  let sc_malformed : ScriptRef = {
    script_hash: "sc1",
    kind: PlutusV3,
    size_bytes: 64,
    program: Cip49VerifyEcdsa(pubkey=pub_u, digest=dig_b, sig=sig_low, invert=true),
  }
  let sc_valid : ScriptRef = {
    script_hash: "sc3",
    kind: PlutusV3,
    size_bytes: 64,
    program: Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=sig_low, invert=false),
  }
  let mk_sc_tx = fn(ix : Int, sc : ScriptRef) -> ConwayTx {
    let w : TxWitnessSet = {
      vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
      scripts: [sc],
      datums: [],
      redeemers: [{ purpose: "spend:0", script_hash: sc.script_hash, ex_units: { mem: 100L, steps: 100L } }],
    }
    {
      body: {
        ..TxBody::empty(),
        inputs: [{ tx_id: "g", tx_ix: ix }],
        collateral_inputs: [{ tx_id: "g", tx_ix: 9 }],
        outputs: [{ addr: alice, value: Value::ada(9_000_000L), datum: NoDatum, ref_script: None }],
        fee: 1_000_000L,
        script_integrity_hash: compute_script_integrity_hash(w),
      },
      witnesses: w,
      is_phase2_valid: true,
      aux_data: None,
    }
  }
  let tx0 = mk_sc_tx(0, sc_inv_ok)
  let tx1 = mk_sc_tx(1, sc_malformed)
  let tx2_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "g", tx_ix: 2 }],
    outputs: [{ addr: alice, value: Value::ada(9_000_000L), datum: NoDatum, ref_script: None }],
    fee: 1_000_000L,
  }
  let good_ed = mk_signed_vkey_wit(tx2_body, "alice", "mc03-ed")
  let tx2 : ConwayTx = {
    body: tx2_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [{ ..good_ed, ed25519_sig: Some(Bytes::make(64, b'\x07')) }],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let tx3 = mk_sc_tx(3, sc_valid)
  let blk = make_conway_block(10L, 1L, { major: 10, minor: 0 }, [tx0, tx1, tx2, tx3])
  let sc_addr = fn(sh : String) -> Addr {
    { network: Testnet, payment_cred: ScriptHash(sh), stake_cred: None }
  }
  let us : UTxOState = {
    utxos: [
      {
        tx_in: { tx_id: "g", tx_ix: 0 },
        tx_out: { addr: sc_addr("sc0"), value: Value::ada(10_000_000L), datum: InlineDatum(b"\x01"), ref_script: None },
      },
      {
        tx_in: { tx_id: "g", tx_ix: 1 },
        tx_out: { addr: sc_addr("sc1"), value: Value::ada(10_000_000L), datum: InlineDatum(b"\x01"), ref_script: None },
      },
      {
        tx_in: { tx_id: "g", tx_ix: 2 },
        tx_out: { addr: alice, value: Value::ada(10_000_000L), datum: NoDatum, ref_script: None },
      },
      {
        tx_in: { tx_id: "g", tx_ix: 3 },
        tx_out: { addr: sc_addr("sc3"), value: Value::ada(10_000_000L), datum: InlineDatum(b"\x01"), ref_script: None },
      },
    ],
    deposited: 0L,
    fees: 0L,
    gov_state: mk_empty_gov_state(pp),
    donation: 0L,
  }
  let items = encode_conway_precheck_items(blk, us, pp)

  let mut ref_digest : @ct.Digest32? = None
  for w in [1, 2, 4, 8, 16] {
    for cs in [1, 2, 4] {
      let runner = out_of_order_chunk_runner(w, cs, (w * 313 + cs * 19).to_uint64())
      let raw = (runner.run_chunks)(cs, items).unwrap()
      let receipt = merge_conway_precheck_verdicts(w, cs, items, raw).unwrap()
      assert_eq(receipt.first_error_slot, 1)
      assert_eq(receipt.verdicts[0].status, PRECHECK_STATUS_OK)
      assert_eq(receipt.verdicts[1].status, PRECHECK_STATUS_CIP49_ABORT_MALFORMED)
      assert_eq(receipt.verdicts[2].status, PRECHECK_STATUS_INVALID_ED25519)
      assert_eq(receipt.verdicts[3].status, PRECHECK_STATUS_OK)
      match ref_digest {
        None => ref_digest = Some(receipt.precheck_digest)
        Some(d) => assert_eq(receipt.precheck_digest, d)
      }
    }
  }
}

///|
test "MC-04 fail-closed worker fault injection leaves SMT root untouched" {
  let verifier = real_cip49_verifier()
  let fix = make_conway_block_fixture(8, 0, 77UL, sign_ed25519=true)
  let pre_root = ledger_state_root(1L, fix.cas, fix.ledger_state)

  // Invalid configs rejected cleanly
  let ok_runner = in_process_chunk_runner(1, 4)
  assert_true(
    apply_bbody_multicore(fix.cas, fix.ledger_state, fix.block, verifier, 0, 4, ok_runner)
      is Err(InvalidMulticoreConfig(_)),
  )
  assert_true(
    apply_bbody_multicore(fix.cas, fix.ledger_state, fix.block, verifier, 33, 4, ok_runner)
      is Err(InvalidMulticoreConfig(_)),
  )
  assert_true(
    apply_bbody_multicore(fix.cas, fix.ledger_state, fix.block, verifier, 4, 0, ok_runner)
      is Err(InvalidMulticoreConfig(_)),
  )
  assert_true(
    apply_bbody_multicore(fix.cas, fix.ledger_state, fix.block, verifier, 4, 257, ok_runner)
      is Err(InvalidMulticoreConfig(_)),
  )

  // All 5 worker/protocol faults fail closed as WorkerPrecheckFailed (NEVER BbodyFailed!)
  let faults : Array[ConwayWorkerFaultKind] = [
    WorkerLost(2),
    TruncatedBatchReply,
    CorruptedItemDigest(3),
    SwappedSlots(1, 5),
    MalformedVerdictFrame(4),
  ]
  for i = 0; i < faults.length(); i = i + 1 {
    let bad_runner = fault_injecting_chunk_runner(4, 2, faults[i])
    match
      apply_bbody_multicore(
        fix.cas,
        fix.ledger_state,
        fix.block,
        verifier,
        4,
        2,
        bad_runner,
      ) {
      Err(WorkerPrecheckFailed(_)) => ()
      _ => abort("expected fail-closed WorkerPrecheckFailed on injected worker fault")
    }
  }
  assert_eq(ledger_state_root(1L, fix.cas, fix.ledger_state), pre_root)
}

///|
test "MC-05 4000-tx Conway fixture generator (independent + conflict-heavy + precheck benchmark items)" {
  // 1. 4,000-tx independent Conway block fixture
  let fix_ind = make_conway_block_fixture(4000, 0, 42UL)
  assert_eq(fix_ind.tx_count, 4000)
  assert_eq(fix_ind.block.txs.length(), 4000)
  assert_eq(fix_ind.conflict_count, 0)
  assert_true(fix_ind.expected_valid)
  assert_eq(fix_ind.block.declared_body_size, compute_bbody_size(fix_ind.block.txs))

  // 2. 4,000-tx conflict-heavy Conway block fixture (40% chained conflicts)
  let fix_conf = make_conway_block_fixture(4000, 40, 99UL)
  assert_eq(fix_conf.tx_count, 4000)
  assert_eq(fix_conf.block.txs.length(), 4000)
  assert_true(fix_conf.conflict_count > 1200)
  assert_true(fix_conf.expected_valid)

  // 3. 4,000-tx pure CONWAY_UTXO_PRECHECK wire payloads (25% CIP-49 + 100% Ed25519)
  let bench_items = make_conway_precheck_benchmark_items(4000, 25, 7UL)
  assert_eq(bench_items.length(), 4000)
  // Verify distinct item digests and evaluate a 32-item slice across W=1,4,16 with out-of-order chunks
  assert_true(@ccodec.sha256_digest(bench_items[0]) != @ccodec.sha256_digest(bench_items[3999]))
  let slice : Array[Bytes] = []
  for i = 0; i < 32; i = i + 1 {
    slice.push(bench_items[i])
  }
  let r1 = merge_conway_precheck_verdicts(
    1,
    1,
    slice,
    (in_process_chunk_runner(1, 1).run_chunks)(1, slice).unwrap(),
  ).unwrap()
  assert_eq(r1.first_error_slot, -1)
  for w in [4, 16] {
    let ooo = out_of_order_chunk_runner(w, 8, (w * 521).to_uint64())
    let rw = merge_conway_precheck_verdicts(
      w,
      8,
      slice,
      (ooo.run_chunks)(8, slice).unwrap(),
    ).unwrap()
    assert_eq(rw.first_error_slot, -1)
    assert_eq(rw.precheck_digest, r1.precheck_digest)
  }
}

///|
test "AUDIT-3-FIXES unknown scenario InvalidScenario, HighSRejected detail, and CERTS -> GOV -> UTXOW order" {
  // Fix 1: Unknown UTxO & Gov scenario IDs MUST return explicit InvalidScenario error (NEVER fall through!)
  let bad_u = demo_utxo_scenario_json("nonexistent_scenario_xyz")
  assert_true(bad_u.contains("\"accepted\":false"))
  assert_true(bad_u.contains("\"error\":\"InvalidScenario\""))
  assert_true(demo_utxo_scenario_checked("nonexistent_scenario_xyz") is Err(_))
  assert_true(demo_utxo_scenario_checked("cip49_valid") is Ok(_))

  let bad_g = demo_step_gov_scenario_json("unknown_gov_scenario")
  assert_true(bad_g.contains("\"accepted\":false"))
  assert_true(bad_g.contains("\"error\":\"InvalidScenario\""))

  // Pre-CERTS refund scenario now genuinely implemented (no longer falls through!)
  let pre_certs = demo_utxo_scenario_json("pre_certs_refund_conservation")
  assert_true(pre_certs.contains("\"accepted\":true"))
  assert_true(pre_certs.contains("\"refund_lovelace\":2000000"))
  assert_true(pre_certs.contains("\"current_pp_key_deposit\":9000000"))

  // Fix 2: High-S scenario detail MUST report HighSRejected (NEVER "verified cleanly"!)
  let high_s = demo_utxo_scenario_json("cip49_high_s_inverted")
  assert_true(high_s.contains("\"accepted\":true"))
  assert_true(high_s.contains("HighSRejected"))
  assert_false(high_s.contains("verified cleanly"))

  // Fix 3: Ledger rule order accurately reported as CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state)
  let info = demo_conway_info_json()
  assert_true(
    info.contains("CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state)"),
  )
  assert_true(
    pre_certs.contains("CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state)"),
  )
}

///|
test "DIRECT-PROVED-KERNELS runtime wiring matches hoskinson/selune_cardano_conway/kernels with zero drift" {
  assert_eq(checked_add_coin(100L, 250L), Some(350L))
  assert_eq(checked_add_coin(9223372036854775807L, 1L), None)
  assert_eq(@ck.conway_checked_add_i64(100L, 250L), (true, 350L))
  assert_true(@ck.conway_value_conserved(1000L, 50L, 25L, 800L, 200L, 50L, 25L))
  assert_eq(@ck.donation_accrual_gated(false, 100L, 500L), (true, 100L))
  assert_eq(@ck.donation_accrual_gated(true, 100L, 500L), (true, 600L))
  assert_eq(@ck.conway_min_fee_checked(155381L, 44L, 300L, 50000L, 12000L), (true, 230581L))
  assert_true(collateral_meets_percentage(300000UL, 200000UL, 150UL))
  assert_false(collateral_meets_percentage(299999UL, 200000UL, 150UL))
  assert_eq(@ck.collateral_conserves_ada(500000L, 200000L, 10000L), (true, 310000L))
  let t : UInt64 = 2305843009213693951UL
  assert_true(meets_rational_threshold(2UL * t, 3UL * t, Some({ num: 2UL, den: 3UL })))
  assert_false(meets_rational_threshold(2UL * t - 1UL, 3UL * t, Some({ num: 2UL, den: 3UL })))
  assert_eq(@ck.conway_epoch_reconcile(1000L, 5000L, 120L, 350L, 250L, 400L), (true, 5370L))
}

///|
test "MC-06 unneeded failing CIP-49 ref_script (state-injected) matches serial apply_bbody across W=1,2,4,8" {
  let verifier = real_cip49_verifier()
  let pp = PParams::default_conway()
  let (pub_c, pub_u, dig_b, sig_low, sig_high) = sample_cip49_vector()
  let alice = mk_addr("alice")
  let bob = mk_addr("bob")
  let needed_ok_sc : ScriptRef = {
    script_hash: "needed_ok_cip49",
    kind: PlutusV3,
    size_bytes: 96,
    program: Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=sig_low, invert=false),
  }
  let unneeded_malformed_sc : ScriptRef = {
    script_hash: "unneeded_malformed_cip49",
    kind: PlutusV3,
    size_bytes: 120,
    program: Cip49VerifyEcdsa(pubkey=pub_u, digest=dig_b, sig=sig_low, invert=false),
  }
  let unneeded_failing_sc : ScriptRef = {
    script_hash: "unneeded_failing_cip49",
    kind: PlutusV3,
    size_bytes: 120,
    program: Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=sig_high, invert=false),
  }
  let needed_ok_addr : Addr = {
    network: Testnet,
    payment_cred: ScriptHash(needed_ok_sc.script_hash),
    stake_cred: None,
  }
  let bad_needed_addr : Addr = {
    network: Testnet,
    payment_cred: ScriptHash(unneeded_malformed_sc.script_hash),
    stake_cred: None,
  }
  let u_spend_with_ref : TxIn = { tx_id: "seed_cr01", tx_ix: 0 }
  let u_ref_mal : TxIn = { tx_id: "seed_cr01", tx_ix: 1 }
  let u_ref_fail : TxIn = { tx_id: "seed_cr01", tx_ix: 2 }
  let u_script_ok : TxIn = { tx_id: "seed_cr01", tx_ix: 3 }
  let u_col : TxIn = { tx_id: "seed_cr01", tx_ix: 4 }
  let u_ref_ok : TxIn = { tx_id: "seed_cr01", tx_ix: 5 }
  let u_script_bad : TxIn = { tx_id: "seed_cr01", tx_ix: 6 }

  let ls : LedgerState = {
    utxo_state: {
      utxos: [
        // Ordinary pubkey spend UTxO carrying an unneeded failing CIP-49 ref_script
        {
          tx_in: u_spend_with_ref,
          tx_out: {
            addr: alice,
            value: Value::ada(20_000_000L),
            datum: NoDatum,
            ref_script: Some(unneeded_failing_sc),
          },
        },
        // Reference-input UTxO carrying an unneeded malformed CIP-49 ref_script (65B pubkey)
        {
          tx_in: u_ref_mal,
          tx_out: {
            addr: bob,
            value: Value::ada(5_000_000L),
            datum: NoDatum,
            ref_script: Some(unneeded_malformed_sc),
          },
        },
        // Reference-input UTxO carrying an unneeded failing CIP-49 ref_script (high-S, invert=false)
        {
          tx_in: u_ref_fail,
          tx_out: {
            addr: bob,
            value: Value::ada(5_000_000L),
            datum: NoDatum,
            ref_script: Some(unneeded_failing_sc),
          },
        },
        // Script-locked spend UTxO needing `needed_ok_sc`
        {
          tx_in: u_script_ok,
          tx_out: {
            addr: needed_ok_addr,
            value: Value::ada(20_000_000L),
            datum: InlineDatum(b"\x01"),
            ref_script: None,
          },
        },
        // Collateral UTxO
        {
          tx_in: u_col,
          tx_out: {
            addr: alice,
            value: Value::ada(10_000_000L),
            datum: NoDatum,
            ref_script: None,
          },
        },
        // Reference-input UTxO supplying `needed_ok_sc`
        {
          tx_in: u_ref_ok,
          tx_out: {
            addr: bob,
            value: Value::ada(5_000_000L),
            datum: NoDatum,
            ref_script: Some(needed_ok_sc),
          },
        },
        // Script-locked spend UTxO that genuinely needs `unneeded_malformed_sc`
        {
          tx_in: u_script_bad,
          tx_out: {
            addr: bad_needed_addr,
            value: Value::ada(20_000_000L),
            datum: InlineDatum(b"\x01"),
            ref_script: None,
          },
        },
      ],
      deposited: 0L,
      fees: 0L,
      gov_state: mk_empty_gov_state(pp),
      donation: 0L,
    },
    cert_state: CertState::empty(),
  }
  let cas : ChainAccountState = { treasury: 1_000_000_000L, reserves: 0L }

  // tx0: ordinary KeyHash spend on UTxO with unneeded failing ref_script + two unneeded ref_inputs
  let tx0_body : TxBody = {
    ..TxBody::empty(),
    inputs: [u_spend_with_ref],
    reference_inputs: [u_ref_mal, u_ref_fail],
    outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
    fee: 1_000_000L,
  }
  let tx0 : ConwayTx = {
    body: tx0_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [mk_signed_vkey_wit(tx0_body, "alice", "mc06-tx0")],
    },
    is_phase2_valid: true,
    aux_data: None,
  }

  // tx1: script-locked spend needing `needed_ok_sc` (via u_ref_ok) while ALSO referencing `u_ref_mal`
  let tx1_w_base : TxWitnessSet = {
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
    scripts: [],
    datums: [],
    redeemers: [
      {
        purpose: "spend:0",
        script_hash: needed_ok_sc.script_hash,
        ex_units: { mem: 1000L, steps: 10_000L },
      },
    ],
  }
  let tx1_body : TxBody = {
    ..TxBody::empty(),
    inputs: [u_script_ok],
    reference_inputs: [u_ref_ok, u_ref_mal],
    collateral_inputs: [u_col],
    outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
    fee: 1_000_000L,
    script_integrity_hash: compute_script_integrity_hash(tx1_w_base),
  }
  let tx1 : ConwayTx = {
    body: tx1_body,
    witnesses: {
      ..tx1_w_base,
      vkey_witnesses: [mk_signed_vkey_wit(tx1_body, "alice", "mc06-tx1")],
    },
    is_phase2_valid: true,
    aux_data: None,
  }

  let block = make_conway_block(20L, 1L, { major: 10, minor: 0 }, [tx0, tx1])
  let serial_out = apply_bbody(cas, ls, block, verifier).unwrap()
  let mut ref_digest : @ct.Digest32? = None

  for w in [1, 2, 4, 8] {
    for ooo in [false, true] {
      let runner = if ooo {
        out_of_order_chunk_runner(w, 1, (w * 613 + 7).to_uint64())
      } else {
        in_process_chunk_runner(w, 1)
      }
      let mc_out = apply_bbody_multicore(cas, ls, block, verifier, w, 1, runner).unwrap()
      assert_eq(mc_out.bbody.state_root, serial_out.state_root)
      assert_eq(mc_out.bbody.events, serial_out.events)
      assert_eq(mc_out.bbody.limits, serial_out.limits)
      assert_eq(mc_out.precheck.first_error_slot, -1)
      match ref_digest {
        None => ref_digest = Some(mc_out.precheck.precheck_digest)
        Some(d) => assert_eq(mc_out.precheck.precheck_digest, d)
      }
    }
  }

  // Negative parity check: when a script-locked spend ACTUALLY NEEDS `unneeded_malformed_sc`
  // via `u_ref_mal`, Phase 1 flags PRECHECK_STATUS_CIP49_ABORT_MALFORMED AND both serial &
  // multicore reject identically with BbodyFailed.
  let bad_w_base : TxWitnessSet = {
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
    scripts: [],
    datums: [],
    redeemers: [
      {
        purpose: "spend:0",
        script_hash: unneeded_malformed_sc.script_hash,
        ex_units: { mem: 1000L, steps: 10_000L },
      },
    ],
  }
  let bad_body : TxBody = {
    ..TxBody::empty(),
    inputs: [u_script_bad],
    reference_inputs: [u_ref_mal],
    collateral_inputs: [u_col],
    outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
    fee: 1_000_000L,
    script_integrity_hash: compute_script_integrity_hash(bad_w_base),
  }
  let bad_tx : ConwayTx = {
    body: bad_body,
    witnesses: {
      ..bad_w_base,
      vkey_witnesses: [mk_signed_vkey_wit(bad_body, "alice", "mc06-bad")],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let bad_block = make_conway_block(21L, 1L, { major: 10, minor: 0 }, [bad_tx])
  let bad_items = encode_conway_precheck_items(bad_block, ls.utxo_state, pp)
  let bad_verdict = decode_verdict_frame(0, eval_conway_precheck_item(bad_items[0])).unwrap()
  assert_eq(bad_verdict.status, PRECHECK_STATUS_CIP49_ABORT_MALFORMED)
  let serial_bad = apply_bbody(cas, ls, bad_block, verifier)
  let mc_bad = apply_bbody_multicore(
    cas,
    ls,
    bad_block,
    verifier,
    4,
    1,
    in_process_chunk_runner(4, 1),
  )
  match (serial_bad, mc_bad) {
    (Err(se), Err(BbodyFailed(me))) => assert_eq(me, se)
    _ => abort("expected identical BbodyFailed when needed CIP-49 ref_script is malformed")
  }
}

///|
test "MC-07 on-chain Block A creates failing ref_script UTxO -> Block B references it across W=1,2,4,8" {
  let verifier = real_cip49_verifier()
  let pp = PParams::default_conway()
  let (_pub_c, pub_u, dig_b, sig_low, _sig_high) = sample_cip49_vector()
  let alice = mk_addr("alice")
  let failing_ref_sc : ScriptRef = {
    script_hash: "onchain_malformed_cip49",
    kind: PlutusV3,
    size_bytes: 120,
    program: Cip49VerifyEcdsa(pubkey=pub_u, digest=dig_b, sig=sig_low, invert=false),
  }
  // Clean genesis with ONLY plain pubkey UTxO (no pre-seeded scripts!)
  let gen_in : TxIn = { tx_id: "genesis_ab", tx_ix: 0 }
  let ls0 : LedgerState = {
    utxo_state: {
      utxos: [
        {
          tx_in: gen_in,
          tx_out: {
            addr: alice,
            value: Value::ada(50_000_000L),
            datum: NoDatum,
            ref_script: None,
          },
        },
      ],
      deposited: 0L,
      fees: 0L,
      gov_state: mk_empty_gov_state(pp),
      donation: 0L,
    },
    cert_state: CertState::empty(),
  }
  let cas0 : ChainAccountState = { treasury: 1_000_000_000L, reserves: 0L }

  // Block A: creates UTxO #0 carrying `failing_ref_sc` on-chain + plain change UTxO #1
  let tx_a_body : TxBody = {
    ..TxBody::empty(),
    inputs: [gen_in],
    outputs: [
      {
        addr: alice,
        value: Value::ada(10_000_000L),
        datum: NoDatum,
        ref_script: Some(failing_ref_sc),
      },
      {
        addr: alice,
        value: Value::ada(39_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    fee: 1_000_000L,
  }
  let tx_a : ConwayTx = {
    body: tx_a_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [mk_signed_vkey_wit(tx_a_body, "alice", "mc07-block-a")],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let tx_a_id = compute_tx_id(tx_a_body)
  let block_a = make_conway_block(30L, 1L, { major: 10, minor: 0 }, [tx_a])
  let serial_a = apply_bbody(cas0, ls0, block_a, verifier).unwrap()

  // Block B: spends tx_a#1 (ordinary pubkey spend) while referencing tx_a#0 in reference_inputs
  let tx_b_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: tx_a_id, tx_ix: 1 }],
    reference_inputs: [{ tx_id: tx_a_id, tx_ix: 0 }],
    outputs: [
      {
        addr: alice,
        value: Value::ada(38_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    fee: 1_000_000L,
  }
  let tx_b : ConwayTx = {
    body: tx_b_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [mk_signed_vkey_wit(tx_b_body, "alice", "mc07-block-b")],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let block_b = make_conway_block(31L, 1L, { major: 10, minor: 0 }, [tx_b])
  let serial_b = apply_bbody(cas0, serial_a.ledger_state, block_b, verifier).unwrap()

  let mut ref_digest_b : @ct.Digest32? = None
  for w in [1, 2, 4, 8] {
    let runner_a = out_of_order_chunk_runner(w, 1, (w * 307 + 11).to_uint64())
    let mc_a = apply_bbody_multicore(cas0, ls0, block_a, verifier, w, 1, runner_a).unwrap()
    assert_eq(mc_a.bbody.state_root, serial_a.state_root)
    assert_eq(mc_a.precheck.first_error_slot, -1)

    let runner_b = out_of_order_chunk_runner(w, 1, (w * 509 + 23).to_uint64())
    let mc_b = apply_bbody_multicore(
      cas0,
      mc_a.bbody.ledger_state,
      block_b,
      verifier,
      w,
      1,
      runner_b,
    ).unwrap()
    assert_eq(mc_b.bbody.state_root, serial_b.state_root)
    assert_eq(mc_b.bbody.events, serial_b.events)
    assert_eq(mc_b.bbody.limits, serial_b.limits)
    assert_eq(mc_b.precheck.first_error_slot, -1)
    match ref_digest_b {
      None => ref_digest_b = Some(mc_b.precheck.precheck_digest)
      Some(d) => assert_eq(mc_b.precheck.precheck_digest, d)
    }
  }
}

///|
test "MC-08 >1024 witnesses and >1024 CIP-49 hooks accepted without artificial Phase 1 cap" {
  let verifier = real_cip49_verifier()
  let pp : PParams = {
    ..PParams::default_conway(),
    max_tx_size: 262_144,
  }
  let alice = mk_addr("alice")
  let gen_in : TxIn = { tx_id: "gen_d211", tx_ix: 0 }
  let ls : LedgerState = {
    utxo_state: {
      utxos: [
        {
          tx_in: gen_in,
          tx_out: {
            addr: alice,
            value: Value::ada(500_000_000L),
            datum: NoDatum,
            ref_script: None,
          },
        },
      ],
      deposited: 0L,
      fees: 0L,
      gov_state: mk_empty_gov_state(pp),
      donation: 0L,
    },
    cert_state: CertState::empty(),
  }
  let cas : ChainAccountState = { treasury: 1_000_000_000L, reserves: 0L }

  // 1. Real Conway tx with 1,025 attached valid Ed25519 VKey witnesses (exceeds former 1024 cap)
  let body : TxBody = {
    ..TxBody::empty(),
    inputs: [gen_in],
    outputs: [{ addr: alice, value: Value::ada(490_000_000L), datum: NoDatum, ref_script: None }],
    fee: 10_000_000L,
  }
  let base_wit = mk_signed_vkey_wit(body, "alice", "mc08-ed-1025")
  let wits : Array[VKeyWitness] = []
  for _i = 0; _i < 1025; _i = _i + 1 {
    wits.push(base_wit)
  }
  let tx_1025 : ConwayTx = {
    body,
    witnesses: { ..TxWitnessSet::empty(), vkey_witnesses: wits },
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_true(tx_serialized_size(tx_1025) <= pp.max_tx_size)
  let block = make_conway_block(40L, 1L, { major: 10, minor: 0 }, [tx_1025])

  let serial_out = apply_bbody(cas, ls, block, verifier).unwrap()
  let mc_out = apply_bbody_multicore(
    cas,
    ls,
    block,
    verifier,
    4,
    1,
    out_of_order_chunk_runner(4, 1, 808UL),
  ).unwrap()
  assert_eq(mc_out.bbody.state_root, serial_out.state_root)
  assert_eq(mc_out.bbody.events, serial_out.events)
  assert_eq(mc_out.precheck.first_error_slot, -1)

  // 2. Phase 1 payload with 1,025 CIP-49 hooks (`is_phase2_valid = true`, exceeds former 1024 cap):
  //    entries 0..1023 exercise O(1) high-S rejection inverted to true, and entry 1024 executes a
  //    full low-S secp256k1 ECDSA verification past index 1024.
  let (pub_c, _pub_u, dig_b, sig_low, sig_high) = sample_cip49_vector()
  let cip_frame_buf : Array[Byte] = []
  cip_frame_buf.push(b'\x43')
  cip_frame_buf.push(b'\x57')
  cip_frame_buf.push(b'\x50')
  cip_frame_buf.push(b'\x43')
  cip_frame_buf.push(b'\x01')
  mc_put_u32_le(cip_frame_buf, 0) // slot
  mc_put_len_bytes(cip_frame_buf, @utf8.encode("tx_1025_cip49"))
  mc_put_u32_le(cip_frame_buf, 200_000) // tx_size
  mc_put_u32_le(cip_frame_buf, 262_144) // max_tx_size
  cip_frame_buf.push(b'\x01') // is_phase2_valid = true (verifies all 1,025 CIP-49 hooks!)
  mc_put_u32_le(cip_frame_buf, 1) // input_count
  cip_frame_buf.push(b'\x00') // disjoint
  mc_put_i64_le(cip_frame_buf, 1_000_000L) // fee
  mc_put_i64_le(cip_frame_buf, 0L) // donation
  cip_frame_buf.push(b'\x00') // no aux
  cip_frame_buf.push(b'\x00') // no aux hash
  cip_frame_buf.push(b'\x00') // no sup sih
  cip_frame_buf.push(b'\x00') // no exp sih
  mc_put_u32_le(cip_frame_buf, 0) // ed_count = 0
  mc_put_u32_le(cip_frame_buf, 1025) // cip_count = 1025 (> 1024!)
  let sh_bytes = @utf8.encode("p")
  for i = 0; i < 1025; i = i + 1 {
    mc_put_len_bytes(cip_frame_buf, sh_bytes)
    mc_put_len_bytes(cip_frame_buf, pub_c)
    mc_put_len_bytes(cip_frame_buf, dig_b)
    if i < 1024 {
      mc_put_len_bytes(cip_frame_buf, sig_high)
      cip_frame_buf.push(b'\x01') // invert = true (HighSRejected -> true)
    } else {
      mc_put_len_bytes(cip_frame_buf, sig_low)
      cip_frame_buf.push(b'\x00') // invert = false (full secp256k1 ECDSA valid)
    }
  }
  let cip_item = Bytes::from_array(cip_frame_buf)
  let cip_v = decode_verdict_frame(0, eval_conway_precheck_item(cip_item)).unwrap()
  assert_eq(cip_v.status, PRECHECK_STATUS_OK)

  // 3. Truncated malicious frames claiming huge ed_count / cip_count still fail closed as MALFORMED_ITEM
  let bad_ed_short : Array[Byte] = []
  bad_ed_short.push(b'\x43')
  bad_ed_short.push(b'\x57')
  bad_ed_short.push(b'\x50')
  bad_ed_short.push(b'\x43')
  bad_ed_short.push(b'\x01')
  mc_put_u32_le(bad_ed_short, 0)
  mc_put_len_bytes(bad_ed_short, @utf8.encode("t"))
  mc_put_u32_le(bad_ed_short, 100)
  mc_put_u32_le(bad_ed_short, 16384)
  bad_ed_short.push(b'\x01')
  mc_put_u32_le(bad_ed_short, 1)
  bad_ed_short.push(b'\x00')
  mc_put_i64_le(bad_ed_short, 100L)
  mc_put_i64_le(bad_ed_short, 0L)
  bad_ed_short.push(b'\x00')
  bad_ed_short.push(b'\x00')
  bad_ed_short.push(b'\x00')
  bad_ed_short.push(b'\x00')
  let bad_cip_short = bad_ed_short.copy()
  mc_put_u32_le(bad_ed_short, 100_000)
  let bad_ed_v = decode_verdict_frame(
    0,
    eval_conway_precheck_item(Bytes::from_array(bad_ed_short)),
  ).unwrap()
  assert_eq(bad_ed_v.status, PRECHECK_STATUS_MALFORMED_ITEM)
  assert_eq(bad_ed_v.detail, "invalid_ed_count")

  mc_put_u32_le(bad_cip_short, 0) // ed_count = 0
  mc_put_u32_le(bad_cip_short, 100_000) // cip_count = 100_000 on truncated frame
  let bad_cip_v = decode_verdict_frame(
    0,
    eval_conway_precheck_item(Bytes::from_array(bad_cip_short)),
  ).unwrap()
  assert_eq(bad_cip_v.status, PRECHECK_STATUS_MALFORMED_ITEM)
  assert_eq(bad_cip_v.detail, "invalid_cip49_count")
}

///|
/// Finding #1 regression in Conway multicore precheck:
/// An inverted CIP-49 script (`invert = true`, succeeds on Plutus `False`) with `r >= n` or `s >= n`
/// MUST abort with `PRECHECK_STATUS_CIP49_ABORT_MALFORMED`, whereas `r == 0` or `s == 0` with
/// `invert = true` succeeds as catchable Plutus `False` (`PRECHECK_STATUS_OK`).
test "Finding #1 CIP-49 conway_multicore: r>=n and s>=n with invert=true abort as MalformedInputError while r==0/s==0 invert cleanly" {
  let (pub_c, _pub_u, dig_b, sig_low, _sig_high) = sample_cip49_vector()
  let n_k1 = @ccodec.hex_to_bytes("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141") catch {
    _ => abort("bad n_k1 hex")
  }
  let zero32 = Bytes::make(32, b'\x00')
  let r_valid = Bytes::from_array(Array::makei(32, fn(i) { sig_low[i] }))
  let s_valid = Bytes::from_array(Array::makei(32, fn(i) { sig_low[32 + i] }))
  let mk_sig = fn(a : Bytes, b : Bytes) -> Bytes {
    Bytes::from_array(
      Array::makei(64, fn(i) { if i < 32 { a[i] } else { b[i - 32] } }),
    )
  }
  let build_single_cip_frame = fn(sig64 : Bytes, inv : Bool) -> Bytes {
    let buf : Array[Byte] = [b'\x43', b'\x57', b'\x50', b'\x43', b'\x01']
    mc_put_u32_le(buf, 0)
    mc_put_len_bytes(buf, @utf8.encode("tx_f1_cip49"))
    mc_put_u32_le(buf, 1024)
    mc_put_u32_le(buf, 16384)
    buf.push(b'\x01') // is_phase2_valid = true
    mc_put_u32_le(buf, 1)
    buf.push(b'\x00')
    mc_put_i64_le(buf, 1_000_000L)
    mc_put_i64_le(buf, 0L)
    buf.push(b'\x00')
    buf.push(b'\x00')
    buf.push(b'\x00')
    buf.push(b'\x00')
    mc_put_u32_le(buf, 0) // ed_count = 0
    mc_put_u32_le(buf, 1) // cip_count = 1
    mc_put_len_bytes(buf, @utf8.encode("p"))
    mc_put_len_bytes(buf, pub_c)
    mc_put_len_bytes(buf, dig_b)
    mc_put_len_bytes(buf, sig64)
    buf.push(if inv { b'\x01' } else { b'\x00' })
    Bytes::from_array(buf)
  }

  for oor_sig in [mk_sig(n_k1, s_valid), mk_sig(r_valid, n_k1)] {
    let v = decode_verdict_frame(
      0,
      eval_conway_precheck_item(build_single_cip_frame(oor_sig, true)),
    ).unwrap()
    assert_eq(v.status, PRECHECK_STATUS_CIP49_ABORT_MALFORMED)
    assert_true(v.detail.contains("MalformedInputError"))
  }

  for zero_sig in [mk_sig(zero32, s_valid), mk_sig(r_valid, zero32)] {
    let v_inv = decode_verdict_frame(
      0,
      eval_conway_precheck_item(build_single_cip_frame(zero_sig, true)),
    ).unwrap()
    assert_eq(v_inv.status, PRECHECK_STATUS_OK)
    let v_plain = decode_verdict_frame(
      0,
      eval_conway_precheck_item(build_single_cip_frame(zero_sig, false)),
    ).unwrap()
    assert_eq(v_plain.status, PRECHECK_STATUS_CIP49_FALSE)
    assert_true(v_plain.detail.contains("ZeroComponent"))
  }
}

///|
test "Wave 5B 8-16 conway_multicore Schnorr hook Phase-1/Phase-2 parity" {
  let pk_ok = @ccodec.hex_to_bytes("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659") catch {
    _ => abort("bad pk")
  }
  let msg_ok = @ccodec.hex_to_bytes("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89") catch {
    _ => abort("bad msg")
  }
  let sig_ok = @ccodec.hex_to_bytes("6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a") catch {
    _ => abort("bad sig")
  }
  let sig_bad = @ccodec.hex_to_bytes("6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0b") catch {
    _ => abort("bad sig_bad")
  }
  let pk_offcurve = @ccodec.hex_to_bytes("eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34") catch {
    _ => abort("bad offcurve")
  }
  let pp = PParams::default_conway()
  let alice_kh = "sch_alice"
  let alice_addr : Addr = { network: Testnet, payment_cred: KeyHash(alice_kh), stake_cred: None }

  let mk_sch_tx = fn(sh : String, pk : Bytes, sig : Bytes, inv : Bool) -> (UTxOState, ConwayTx) {
    let sc : ScriptRef = {
      script_hash: sh,
      kind: PlutusV3,
      size_bytes: 96,
      program: Cip49VerifySchnorr(pubkey=pk, msg=msg_ok, sig~, invert=inv),
    }
    let sc_addr : Addr = { network: Testnet, payment_cred: ScriptHash(sh), stake_cred: None }
    let us : UTxOState = {
      utxos: [
        {
          tx_in: { tx_id: "g_sch", tx_ix: 0 },
          tx_out: { addr: sc_addr, value: Value::ada(20_000_000L), datum: InlineDatum(b"\x01"), ref_script: None },
        },
        {
          tx_in: { tx_id: "g_sch", tx_ix: 1 },
          tx_out: { addr: alice_addr, value: Value::ada(20_000_000L), datum: NoDatum, ref_script: None },
        },
      ],
      deposited: 0L,
      fees: 0L,
      gov_state: mk_empty_gov_state(pp),
      donation: 0L,
    }
    let wits : TxWitnessSet = {
      vkey_witnesses: [{ key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None }],
      scripts: [sc],
      datums: [],
      redeemers: [{ purpose: "spend:0", script_hash: sh, ex_units: { mem: 1000L, steps: 10000L } }],
    }
    let body : TxBody = {
      ..TxBody::empty(),
      inputs: [{ tx_id: "g_sch", tx_ix: 0 }],
      collateral_inputs: [{ tx_id: "g_sch", tx_ix: 1 }],
      outputs: [{ addr: alice_addr, value: Value::ada(18_000_000L), datum: NoDatum, ref_script: None }],
      collateral_return: Some({ addr: alice_addr, value: Value::ada(17_000_000L), datum: NoDatum, ref_script: None }),
      total_collateral: Some(3_000_000L),
      fee: 2_000_000L,
      script_integrity_hash: compute_script_integrity_hash(wits),
    }
    (us, { body, witnesses: wits, is_phase2_valid: true, aux_data: None })
  }

  // 1. Valid Schnorr -> PRECHECK_STATUS_OK AND multicore/serial BBODY bit-identical!
  let (us_ok, tx_ok) = mk_sch_tx("sch_ok", pk_ok, sig_ok, false)
  let blk_ok = make_conway_block(10L, 0L, { major: 10, minor: 0 }, [tx_ok])
  let item_ok = encode_conway_precheck_items(blk_ok, us_ok, pp)[0]
  assert_eq(decode_verdict_frame(0, eval_conway_precheck_item(item_ok)).unwrap().status, PRECHECK_STATUS_OK)
  let cas : ChainAccountState = { treasury: 0L, reserves: 0L }
  let ls_ok : LedgerState = { utxo_state: us_ok, cert_state: CertState::empty() }
  let verifier = real_cip49_verifier()
  let ser_out = apply_bbody(cas, ls_ok, blk_ok, verifier).unwrap()
  let mc_out = apply_bbody_multicore(cas, ls_ok, blk_ok, verifier, 4, 1, in_process_chunk_runner(4, 1)).unwrap()
  assert_eq(mc_out.bbody.state_root, ser_out.state_root)
  assert_eq(mc_out.precheck.first_error_slot, -1)

  // 2. Bad Schnorr sig (invert=false) -> PRECHECK_STATUS_CIP49_FALSE
  let (us_bad, tx_bad) = mk_sch_tx("sch_bad", pk_ok, sig_bad, false)
  let blk_bad = make_conway_block(10L, 0L, { major: 10, minor: 0 }, [tx_bad])
  let v_bad = decode_verdict_frame(0, eval_conway_precheck_item(encode_conway_precheck_items(blk_bad, us_bad, pp)[0])).unwrap()
  assert_eq(v_bad.status, PRECHECK_STATUS_CIP49_FALSE)

  // 3. Bad Schnorr sig (invert=true) -> catchable False => PRECHECK_STATUS_OK
  let (us_inv, tx_inv) = mk_sch_tx("sch_inv", pk_ok, sig_bad, true)
  let blk_inv = make_conway_block(10L, 0L, { major: 10, minor: 0 }, [tx_inv])
  let v_inv = decode_verdict_frame(0, eval_conway_precheck_item(encode_conway_precheck_items(blk_inv, us_inv, pp)[0])).unwrap()
  assert_eq(v_inv.status, PRECHECK_STATUS_OK)

  // 4. Off-curve Schnorr pubkey EVEN with invert=true -> PRECHECK_STATUS_CIP49_ABORT_MALFORMED
  let (us_mal, tx_mal) = mk_sch_tx("sch_mal", pk_offcurve, sig_ok, true)
  let blk_mal = make_conway_block(10L, 0L, { major: 10, minor: 0 }, [tx_mal])
  let v_mal = decode_verdict_frame(0, eval_conway_precheck_item(encode_conway_precheck_items(blk_mal, us_mal, pp)[0])).unwrap()
  assert_eq(v_mal.status, PRECHECK_STATUS_CIP49_ABORT_MALFORMED)
}
