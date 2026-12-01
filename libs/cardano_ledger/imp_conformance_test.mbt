///|
/// Blackbox conformance & Imp differential acceptance suite for
/// `hoskinson/selune_cardano_conway@0.3.0` (`CLG-001`..`CLG-022`, `SCR-008`).
///
/// Provenance note (`qa-3roles.md #5`):
/// Scenarios tagged `hand_ported_from_haskell_imp` trace directly to the pinned
/// `IntersectMBO/cardano-ledger` commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0`
/// (`examples/oracles/cardano-ledger/MANIFEST.sha256`).

///|
test "CLG-022 canonical 4-epoch Conway trace determinism and exact pinned SMT roots (SCR-008)" {
  let rep = @selune_cardano_conway.run_canonical_multi_epoch_trace()
  assert_eq(rep.epoch_roots.length(), 5)
  assert_eq(rep.final_root.length(), 64)
  assert_eq(rep.final_root, rep.epoch_roots[4])
  // Exact pinned 4-target SHA-256 SMT state roots (verified identical on native, wasm, wasm-gc, js!)
  assert_eq(rep.epoch_roots[0], "607fd76fafdce020122d25504dde9a6fc6d6cf0416cf57a089933cb83cbd1002")
  assert_eq(rep.epoch_roots[1], "f2c0abf1ce30bbfc37188103aabed0764b5bdf254b4a00938776d31f55dfe255")
  assert_eq(rep.epoch_roots[2], "4f0a40850a8a89de29c6a0613cec8f5e2d7902343f276ed311f3bc4c7e6454b5")
  assert_eq(rep.epoch_roots[3], "fde8df520f4bdc9195d03553b67f4f05810ad623538479386a51c939504ca2df")
  assert_eq(rep.final_root, "4e774b04be41c5bc3e736a5d80648c8476e715af1858b2bddbc6e63bf2fce5a6")
  // NewConstitution + TreasuryWithdrawals enacted; InfoAction expired cleanly!
  assert_eq(rep.enacted_count, 2)
  assert_eq(rep.expired_count, 1)
  // Active obligations at epoch 4: alice stake (2M) + pool_1 (5M) + drep_1 (5M) = 12M
  assert_eq(rep.final_deposited, 12_000_000L)
  // Treasury: 500M + (1M fee + 3M collateral + 2M donation @ ep0) + (2M fees @ ep1) - 25M withdrawal = 483M
  assert_eq(rep.final_treasury, 483_000_000L)
  assert_true(rep.parity_root_equals_serial)

  // Re-running MUST produce bit-for-bit identical epoch roots and final digest (SCR-008)
  let rep2 = @selune_cardano_conway.run_canonical_multi_epoch_trace()
  assert_eq(rep, rep2)
}

///|
test "CLG-007 blackbox direct libs/crypto_ecdsa CIP-49 and injectable verifier seam" {
  let (pub_c, pub_u, dig_b, sig_low, sig_high) = @selune_cardano_conway.sample_cip49_vector()
  // Direct libs/crypto_ecdsa check matches our real_cip49_verifier wrapper 1-for-1
  assert_eq(@ecdsa.verify_secp256k1_cip49(pub_c, dig_b, sig_low), @ecdsa.Cip49VerifyOutcome::Valid)
  let real_v = @selune_cardano_conway.real_cip49_verifier()
  assert_eq(real_v.verify(pub_c, dig_b, sig_low), Ok(true))
  assert_eq(real_v.verify(pub_c, dig_b, sig_high), Ok(false))
  assert_true(real_v.verify(pub_u, dig_b, sig_low) is Err(_))

  // Injectable EcdsaCip49Verifier seam works cleanly for isolated mocks
  let mock_v = @selune_cardano_conway.EcdsaCip49Verifier::new(fn(pk, dg, sg) {
    if pk.length() != 33 || dg.length() != 32 || sg.length() != 64 {
      Err("MalformedInputError: mock length")
    } else {
      Ok(pk[0] == b'\x02')
    }
  })
  assert_eq(mock_v.verify(Bytes::make(33, b'\x02'), Bytes::make(32, b'\x00'), Bytes::make(64, b'\x01')), Ok(true))
  assert_eq(mock_v.verify(Bytes::make(33, b'\x03'), Bytes::make(32, b'\x00'), Bytes::make(64, b'\x01')), Ok(false))
  assert_true(mock_v.verify(Bytes::make(65, b'\x04'), Bytes::make(32, b'\x00'), Bytes::make(64, b'\x01')) is Err(_))
}

///|
test "CLG-003..005 blackbox widened U128 arithmetic built on libs/crypto_core" {
  let max_u64 : UInt64 = 0xFFFF_FFFF_FFFF_FFFFUL
  let prod = @selune_cardano_conway.U128::mul_u64(max_u64, max_u64)
  let direct = @ccore.mul_wide_u64(max_u64, max_u64)
  assert_eq(prod.hi, direct.hi)
  assert_eq(prod.lo, direct.lo)
  // Collateral percentage check at huge fee values (no Int64 wraparound!)
  let big_fee : UInt64 = 1_000_000_000_000_000_000UL
  assert_true(@selune_cardano_conway.collateral_meets_percentage(1_500_000_000_000_000_000UL, big_fee, 150UL))
  assert_false(@selune_cardano_conway.collateral_meets_percentage(1_499_999_999_999_999_999UL, big_fee, 150UL))
  // Digest32 and crypto_codec SHA-256 sanity
  let empty_root = @cstore.smt_empty_root()
  assert_eq(empty_root.to_hex().length(), 64)
  let h = @ccodec.sha256_digest(b"cardano-conway-selune")
  assert_eq(h.to_bytes().length(), 32)
  assert_eq(@ct.CryptoSuite::Ed25519Pure.wire_tag(), 2)
}

///|
test "CLG-015 blackbox CC threshold==0 with min_size>0 vs min_size==0 (hand_ported_from_haskell_imp: RatifySpec.hs:165-329)" {
  let cc_cold = @selune_cardano_conway.Credential::KeyHash("cc_only")
  let cm_zero : @selune_cardano_conway.Committee = {
    members: [(cc_cold, 10L)],
    threshold: { num: 0UL, den: 1UL },
  }
  let gas : @selune_cardano_conway.GovActionState = {
    id: { tx_id: "p0", action_index: 0 },
    committee_votes: [],
    drep_votes: [],
    spo_votes: [],
    proposal: {
      deposit: 100L,
      return_addr: { network: Testnet, cred: KeyHash("s") },
      gov_action: ParameterChange(
        prev=None,
        update=@selune_cardano_conway.PParamsUpdate::empty(),
        guardrails=None,
      ),
      anchor: "a",
    },
    proposed_in: 1L,
    expires_after: 5L,
  }
  // Empty committee_state => 0 active members!
  let re : @selune_cardano_conway.RatifyEnv = {
    cur_epoch: 2L,
    pool_distr: [],
    drep_distr: [],
    dreps: [],
    committee_state: { creds: [] },
    accounts: { accounts: [] },
    pools: { pools: [] },
  }
  // min_size = 1 with 0 active members MUST reject even though threshold == 0!
  let pp1 : @selune_cardano_conway.PParams = {
    ..@selune_cardano_conway.PParams::default_conway(),
    committee_min_size: 1,
  }
  let rs1 : @selune_cardano_conway.RatifyState = {
    enact_state: {
      committee: Some(cm_zero),
      constitution: { anchor: "c", guardrails_script_hash: None },
      cur_pparams: pp1,
      prev_pparams: pp1,
      treasury: 0L,
      withdrawals: [],
      prev_gov_action_ids: @selune_cardano_conway.PrevGovActionIds::empty(),
    },
    enacted: [],
    expired: [],
    delayed: false,
  }
  assert_false(@selune_cardano_conway.committee_accepted(re, rs1, gas))

  // min_size = 0 with threshold == 0 MUST accept!
  let pp0 : @selune_cardano_conway.PParams = { ..pp1, committee_min_size: 0 }
  let rs0 : @selune_cardano_conway.RatifyState = {
    ..rs1,
    enact_state: { ..rs1.enact_state, cur_pparams: pp0, prev_pparams: pp0 },
  }
  assert_true(@selune_cardano_conway.committee_accepted(re, rs0, gas))
}

///|
test "CLG-019 blackbox bootstrap withdrawal without DRep delegation allowed (hand_ported_from_haskell_imp: CertsSpec.hs)" {
  let pp_boot = @selune_cardano_conway.PParams::default_conway(
    protocol_version={ major: 9, minor: 0 },
  )
  let verifier = @selune_cardano_conway.real_cip49_verifier()
  let alice_stake = @selune_cardano_conway.Credential::KeyHash("alice_s")
  let alice_addr : @selune_cardano_conway.Addr = {
    network: Testnet,
    payment_cred: KeyHash("alice"),
    stake_cred: Some(alice_stake),
  }
  let cs : @selune_cardano_conway.CertState = {
    ..@selune_cardano_conway.CertState::empty(),
    dstate: {
      accounts: [
        (
          alice_stake,
          { balance: 2_000_000L, deposit: 2_000_000L, pool_deleg: None, drep_deleg: None },
        ),
      ],
    },
  }
  let enact : @selune_cardano_conway.EnactState = {
    committee: None,
    constitution: { anchor: "c", guardrails_script_hash: None },
    cur_pparams: pp_boot,
    prev_pparams: pp_boot,
    treasury: 100_000_000L,
    withdrawals: [],
    prev_gov_action_ids: @selune_cardano_conway.PrevGovActionIds::empty(),
  }
  let ls : @selune_cardano_conway.LedgerState = {
    utxo_state: {
      utxos: [
        {
          tx_in: { tx_id: "b0", tx_ix: 0 },
          tx_out: {
            addr: alice_addr,
            value: @selune_cardano_conway.Value::ada(10_000_000L),
            datum: NoDatum,
            ref_script: None,
          },
        },
      ],
      deposited: 2_000_000L,
      fees: 0L,
      gov_state: {
        proposals: @selune_cardano_conway.ProposalsState::empty(),
        committee: None,
        constitution: { anchor: "c", guardrails_script_hash: None },
        cur_pparams: pp_boot,
        prev_pparams: pp_boot,
        enact_state: enact,
      },
      donation: 0L,
    },
    cert_state: cs,
  }
  let tx : @selune_cardano_conway.ConwayTx = {
    body: {
      ..@selune_cardano_conway.TxBody::empty(),
      inputs: [{ tx_id: "b0", tx_ix: 0 }],
      outputs: [
        {
          addr: alice_addr,
          value: @selune_cardano_conway.Value::ada(11_000_000L),
          datum: NoDatum,
          ref_script: None,
        },
      ],
      withdrawals: [({ network: Testnet, cred: alice_stake }, 2_000_000L)],
      fee: 1_000_000L,
    },
    witnesses: {
      ..@selune_cardano_conway.TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None },
        { key_hash: "alice_s", ed25519_pubkey: None, ed25519_sig: None },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let res = @selune_cardano_conway.apply_ledger(
    { slot: 10L, epoch: 1L, treasury: 100_000_000L, pp: pp_boot },
    ls,
    tx,
    verifier,
  )
  assert_true(res is Ok(_))
}

///|
test "CLG-021 blackbox crypto_execution and crypto_vm integration + JS lab stepper JSON API" {
  // Verify crypto_vm direct metered execution helper
  let wasm = @selune_cardano_conway.build_demo_plutus_wasm_hook(7)
  let r = @cvm.validate_and_execute(
    wasm,
    "validate",
    [],
    b"",
    @cvm.StateStore::empty(),
    @cvm.ExecutionMode::ReadOnly,
    @cvm.VmAdmissionPolicy::default_v030(),
  )
  assert_true(r is Ok(_))
  // Verify crypto_execution UtxoProfile is reachable cleanly
  let prof = @cexec.UtxoProfile::new()
  assert_eq(prof.version, 1)

  // Verify JS lab demo JSON entrypoints return valid structured JSON
  let info = @selune_cardano_conway.demo_conway_info_json()
  assert_true(info.contains("1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0"))
  let u_valid = @selune_cardano_conway.demo_utxo_scenario_json("cip49_valid")
  assert_true(u_valid.contains("\"accepted\":true"))
  let u_inv = @selune_cardano_conway.demo_utxo_scenario_json("cip49_high_s_inverted")
  assert_true(u_inv.contains("\"accepted\":true"))
  let u_abort = @selune_cardano_conway.demo_utxo_scenario_json("cip49_malformed_abort")
  assert_true(u_abort.contains("\"accepted\":false"))
  let u_col = @selune_cardano_conway.demo_utxo_scenario_json("phase2_invalid_collateral")
  assert_true(u_col.contains("\"collateral_return_tx_ix\":2"))
  let g_rat = @selune_cardano_conway.demo_eval_gov_tally_json(2, 1, 1, 2, 70, 30, 50, 100, 60, 40, false, false)
  assert_true(g_rat.contains("\"ratified\":true"))
  let g_del = @selune_cardano_conway.demo_eval_gov_tally_json(2, 1, 1, 2, 70, 30, 50, 100, 60, 40, false, true)
  assert_true(g_del.contains("\"ratified\":false"))
  let cons_ok = @selune_cardano_conway.demo_eval_utxo_conservation_json(20, 2, 3, 21, 1, 2, 1, true, 5, 3, 150)
  assert_true(cons_ok.contains("\"conserved\":true"))
  assert_true(cons_ok.contains("\"collateral_ok\":true"))
  let gov_nc = @selune_cardano_conway.demo_step_gov_scenario_json("spo_default_no_confidence")
  assert_true(gov_nc.contains("\"committee_cleared\":true"))
  let trace_json = @selune_cardano_conway.demo_multi_epoch_trace_json()
  assert_true(trace_json.contains("\"parity_root_equals_serial\":true"))
  assert_true(trace_json.contains("4e774b04be41c5bc3e736a5d80648c8476e715af1858b2bddbc6e63bf2fce5a6"))
}
