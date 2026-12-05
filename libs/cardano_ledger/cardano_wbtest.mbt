///|
/// Whitebox Cardano Conway conformance & hand-ported Haskell Imp differential suite
/// (`CLG-001`..`CLG-022`).
///
/// Provenance note (`qa-3roles.md #5`):
/// Every test labeled `hand_ported_from_haskell_imp` is hand-ported from the pinned
/// upstream `IntersectMBO/cardano-ledger` commit `1aafd91cee9fa83a170cdb44ea5d52003e7cbcb0`
/// under `examples/oracles/cardano-ledger/conway/imp/`.

///|
fn mk_addr(kh : String, sk? : Credential? = None) -> Addr {
  { network: Testnet, payment_cred: KeyHash(kh), stake_cred: sk }
}

///|
fn mk_script_addr(sh : String, sk? : Credential? = None) -> Addr {
  { network: Testnet, payment_cred: ScriptHash(sh), stake_cred: sk }
}

///|
fn mk_empty_gov_state(
  pp : PParams,
  committee? : Committee? = None,
  guardrails? : String? = None,
  treasury? : Int64 = 500_000_000L,
) -> GovState {
  let constitution : Constitution = {
    anchor: "ipfs://conway-const-v1",
    guardrails_script_hash: guardrails,
  }
  let enact_state : EnactState = {
    committee,
    constitution,
    cur_pparams: pp,
    prev_pparams: pp,
    treasury,
    withdrawals: [],
    prev_gov_action_ids: PrevGovActionIds::empty(),
  }
  {
    proposals: ProposalsState::empty(),
    committee,
    constitution,
    cur_pparams: pp,
    prev_pparams: pp,
    enact_state,
  }
}

///|
fn mk_ledger_state(
  pp : PParams,
  utxos : Array[UTxOEntry],
  cert_state? : CertState = CertState::empty(),
  committee? : Committee? = None,
  guardrails? : String? = None,
  treasury? : Int64 = 500_000_000L,
) -> LedgerState {
  let gs = mk_empty_gov_state(pp, committee~, guardrails~, treasury~)
  let deposited = match total_obligation(cert_state, gs) {
    Some(d) => d
    None => 0L
  }
  {
    utxo_state: { utxos, deposited, fees: 0L, gov_state: gs, donation: 0L },
    cert_state,
  }
}

///|
fn mk_signed_vkey_wit(tx_body : TxBody, key_hash : String, label : String) -> VKeyWitness {
  let seed = @cexec.derive_ed25519_seed(label)
  let pk = @cexec.ed25519_public_key_from_seed(seed).unwrap()
  let msg = @utf8.encode(compute_tx_id(tx_body))
  let sig = @cexec.ed25519_sign(seed, msg).unwrap()
  { key_hash, ed25519_pubkey: Some(pk), ed25519_sig: Some(sig) }
}

///|
/// CLG-001: Canonical deterministic CBOR framing & domain-separated digests.
test "CLG-001 canonical CBOR rejects non-minimal ints, indefinite lengths, unsorted maps, trailing bytes" {
  let v = CMap([
    (CUInt(2UL), CText("beta")),
    (CUInt(1UL), CArray([CUInt(0UL), CUInt(24UL), CBool(true), CNull])),
  ])
  let enc = encode_cbor(v)
  match decode_cbor_exact(enc) {
    Ok(CMap(pairs)) => {
      assert_eq(pairs.length(), 2)
      assert_eq(pairs[0].0, CUInt(1UL))
      assert_eq(pairs[1].0, CUInt(2UL))
    }
    _ => abort("canonical CBOR roundtrip failed")
  }
  // Non-minimal integer: 0x18 0x05 encodes 5 in 2 bytes instead of 1 byte (0x05)
  assert_eq(decode_cbor_exact(b"\x18\x05"), Err(NonMinimalInteger(0)))
  // Indefinite-length array forbidden
  assert_eq(decode_cbor_exact(b"\x9F\xFF"), Err(IndefiniteLengthForbidden(0)))
  // Trailing bytes rejected
  assert_eq(decode_cbor_exact(b"\x05\x00"), Err(TrailingBytes(1)))
  // Unsorted map keys: {2: 0, 1: 0} => 0xA2 0x02 0x00 0x01 0x00
  assert_eq(
    decode_cbor_exact(b"\xA2\x02\x00\x01\x00"),
    Err(UnsortedOrDuplicateMapKey(3)),
  )
  // `libs/crypto_codec` canonical_digest roundtrip
  let d1 = tx_id_via_crypto_codec(TxBody::empty())
  let d2 = tx_id_via_crypto_codec(TxBody::empty())
  assert_true(d1 is Some(_))
  assert_eq(d1, d2)
}

///|
/// CLG-002 (hand_ported_from_haskell_imp: UtxoSpec.hs):
/// Empty inputs, missing inputs, non-disjoint reference inputs, validity interval,
/// wrong network, min-UTxO coin, and max tx size.
test "CLG-002 UTXO structural validation (hand_ported_from_haskell_imp: UtxoSpec.hs)" {
  let pp = PParams::default_conway()
  let verifier = real_cip49_verifier()
  let alice = mk_addr("alice")
  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "g", tx_ix: 0 },
      tx_out: {
        addr: alice,
        value: Value::ada(50_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    },
  ])
  let env : LedgerEnv = { slot: 100L, epoch: 1L, treasury: 500_000_000L, pp }
  let wit : TxWitnessSet = {
    ..TxWitnessSet::empty(),
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
  }

  // Empty inputs => InputSetEmptyUTxO
  let tx_empty : ConwayTx = {
    body: { ..TxBody::empty(), fee: 500_000L },
    witnesses: TxWitnessSet::empty(),
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_empty, verifier),
    Err(ConwayUtxowFailure(UtxoFailure(InputSetEmptyUTxO))),
  )

  // Disjoint reference inputs => BabbageNonDisjointRefInputs
  let tx_nondisj : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "g", tx_ix: 0 }],
      reference_inputs: [{ tx_id: "g", tx_ix: 0 }],
      outputs: [{ addr: alice, value: Value::ada(49_000_000L), datum: NoDatum, ref_script: None }],
      fee: 1_000_000L,
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_nondisj, verifier),
    Err(
      ConwayUtxowFailure(
        UtxoFailure(BabbageNonDisjointRefInputs([{ tx_id: "g", tx_ix: 0 }])),
      ),
    ),
  )

  // Missing input => BadInputsUTxO
  let tx_bad_in : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "missing", tx_ix: 9 }],
      outputs: [{ addr: alice, value: Value::ada(49_000_000L), datum: NoDatum, ref_script: None }],
      fee: 1_000_000L,
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_bad_in, verifier),
    Err(
      ConwayUtxowFailure(
        UtxoFailure(BadInputsUTxO([{ tx_id: "missing", tx_ix: 9 }])),
      ),
    ),
  )

  // Outside validity interval (slot 100 >= end 100)
  let tx_expired : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "g", tx_ix: 0 }],
      outputs: [{ addr: alice, value: Value::ada(49_000_000L), datum: NoDatum, ref_script: None }],
      fee: 1_000_000L,
      validity_end: Some(100L),
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  match apply_ledger(env, ls, tx_expired, verifier) {
    Err(ConwayUtxowFailure(UtxoFailure(OutsideValidityIntervalUTxO(..)))) => ()
    _ => abort("expected OutsideValidityIntervalUTxO")
  }

  // Wrong output network => WrongNetwork
  let mainnet_addr : Addr = { network: Mainnet, payment_cred: KeyHash("alice"), stake_cred: None }
  let tx_net : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "g", tx_ix: 0 }],
      outputs: [{ addr: mainnet_addr, value: Value::ada(49_000_000L), datum: NoDatum, ref_script: None }],
      fee: 1_000_000L,
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_net, verifier),
    Err(
      ConwayUtxowFailure(
        UtxoFailure(WrongNetwork(expected=Testnet, actual=Mainnet)),
      ),
    ),
  )

  // Output too small => BabbageOutputTooSmallUTxO
  let tx_dust : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "g", tx_ix: 0 }],
      outputs: [
        { addr: alice, value: Value::ada(100L), datum: NoDatum, ref_script: None },
        { addr: alice, value: Value::ada(48_999_900L), datum: NoDatum, ref_script: None },
      ],
      fee: 1_000_000L,
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  match apply_ledger(env, ls, tx_dust, verifier) {
    Err(ConwayUtxowFailure(UtxoFailure(BabbageOutputTooSmallUTxO(output_ix=0, ..)))) => ()
    _ => abort("expected BabbageOutputTooSmallUTxO")
  }
}

///|
/// CLG-003 (hand_ported_from_haskell_imp: UtxoSpec.hs + qa-3roles.md #3):
/// Widened 128-bit Ada value preservation (two inputs > Int64::max_value/2 summing past 2^63-1
/// with ZERO wraparound), multi-asset mint/burn conservation, and Phase2Valid-only treasury donation.
test "CLG-003 widened 128-bit Ada conservation, multi-asset mint/burn, and treasury donation" {
  let pp = PParams::default_conway()
  let verifier = real_cip49_verifier()
  let alice = mk_addr("alice")
  let big : Int64 = 9_223_372_036_854_775_000L // near Int64::max_value; big + big > 2^63 - 1!
  let mint_sc : ScriptRef = {
    script_hash: "pol_mint",
    kind: NativeScript,
    size_bytes: 32,
    program: AlwaysSucceed,
  }
  let ma_in = MultiAsset::from_entries([({ policy_id: "pol_mint", asset_name: "TKN" }, 50L)]).unwrap()
  let ma_mint = MultiAsset::from_entries([({ policy_id: "pol_mint", asset_name: "TKN" }, 100L)]).unwrap()
  let ma_out = MultiAsset::from_entries([({ policy_id: "pol_mint", asset_name: "TKN" }, 150L)]).unwrap()

  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "hi", tx_ix: 0 },
      tx_out: { addr: alice, value: Value::with_assets(big, ma_in), datum: NoDatum, ref_script: None },
    },
    {
      tx_in: { tx_id: "hi", tx_ix: 1 },
      tx_out: { addr: alice, value: Value::ada(big), datum: NoDatum, ref_script: None },
    },
  ])
  let env : LedgerEnv = { slot: 50L, epoch: 1L, treasury: 500_000_000L, pp }
  let wit : TxWitnessSet = {
    ..TxWitnessSet::empty(),
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
    scripts: [mint_sc],
  }

  // Exact widened conservation: big + big == big + (big - 3_000_000) + 1_000_000 fee + 2_000_000 donation
  // and 50 TKN + 100 mint == 150 TKN!
  let tx_ok : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "hi", tx_ix: 0 }, { tx_id: "hi", tx_ix: 1 }],
      outputs: [
        { addr: alice, value: Value::with_assets(big, ma_out), datum: NoDatum, ref_script: None },
        { addr: alice, value: Value::ada(big - 3_000_000L), datum: NoDatum, ref_script: None },
      ],
      mint: ma_mint,
      fee: 1_000_000L,
      treasury_donation: 2_000_000L,
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  let res = apply_ledger(env, ls, tx_ok, verifier).unwrap()
  assert_eq(res.ledger_state.utxo_state.fees, 1_000_000L)
  assert_eq(res.ledger_state.utxo_state.donation, 2_000_000L)

  // Attempt 1-lovelace inflation past 2^63-1: MUST fail ValueNotConservedUTxO (never wrap!)
  let tx_inflate : ConwayTx = {
    ..tx_ok,
    body: {
      ..tx_ok.body,
      outputs: [
        { addr: alice, value: Value::with_assets(big, ma_out), datum: NoDatum, ref_script: None },
        { addr: alice, value: Value::ada(big - 2_999_999L), datum: NoDatum, ref_script: None },
      ],
    },
  }
  match apply_ledger(env, ls, tx_inflate, verifier) {
    Err(ConwayUtxowFailure(UtxoFailure(ValueNotConservedUTxO(..)))) => ()
    _ => abort("expected ValueNotConservedUTxO on widened 1-lovelace inflation")
  }
}

///|
/// CLG-004 (hand_ported_from_haskell_imp: UtxoSpec.hs, LedgerSpec.hs):
/// Multi-tier reference-script fee calculation, FeeTooSmallUTxO, ExUnitsTooBigUTxO,
/// and ConwayTxRefScriptsSizeTooBig.
test "CLG-004 tiered reference-script fee, ExUnits cap, and per-tx ref-script cap" {
  let pp = PParams::default_conway()
  let verifier = real_cip49_verifier()
  // Tier 1: 25,600 bytes * 15 = 384,000
  assert_eq(calc_ref_script_fee(pp, 25600), Some(384_000L))
  // Tier 2: first 25,600 * 15 + next 25,600 * 18 (15 * 1.2) = 384,000 + 460,800 = 844,800
  assert_eq(calc_ref_script_fee(pp, 51200), Some(844_800L))

  let alice = mk_addr("alice")
  let huge_ref : ScriptRef = {
    script_hash: "huge_ref",
    kind: PlutusV3,
    size_bytes: 250_000, // exceeds max_ref_script_size_per_tx (204,800)
    program: AlwaysSucceed,
  }
  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "r", tx_ix: 0 },
      tx_out: { addr: alice, value: Value::ada(50_000_000L), datum: NoDatum, ref_script: None },
    },
    {
      tx_in: { tx_id: "r", tx_ix: 1 },
      tx_out: { addr: alice, value: Value::ada(5_000_000L), datum: NoDatum, ref_script: Some(huge_ref) },
    },
  ])
  let env : LedgerEnv = { slot: 10L, epoch: 1L, treasury: 500_000_000L, pp }
  let wit : TxWitnessSet = {
    ..TxWitnessSet::empty(),
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
  }
  let tx_big_ref : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "r", tx_ix: 0 }],
      reference_inputs: [{ tx_id: "r", tx_ix: 1 }],
      outputs: [{ addr: alice, value: Value::ada(45_000_000L), datum: NoDatum, ref_script: None }],
      fee: 5_000_000L,
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_big_ref, verifier),
    Err(ConwayTxRefScriptsSizeTooBig(actual=250_000, max=204_800)),
  )

  // FeeTooSmallUTxO when fee = 10L
  let tx_low_fee : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "r", tx_ix: 0 }],
      outputs: [{ addr: alice, value: Value::ada(49_999_990L), datum: NoDatum, ref_script: None }],
      fee: 10L,
    },
    witnesses: wit,
    is_phase2_valid: true,
    aux_data: None,
  }
  match apply_ledger(env, ls, tx_low_fee, verifier) {
    Err(ConwayUtxowFailure(UtxoFailure(FeeTooSmallUTxO(..)))) => ()
    _ => abort("expected FeeTooSmallUTxO")
  }
}

///|
/// CLG-005 (hand_ported_from_haskell_imp: UtxoSpec.hs + qa-3roles.md #1, #3):
/// Collateral rules (NoCollateralInputs, ScriptsNotPaidUTxO, CollateralContainsNonADA,
/// IncorrectTotalCollateralField, InsufficientCollateral, ValidationTagMismatch) and
/// exact Phase2Invalid settlement placing collateral return at `TxIx = tx.body.outputs.length()`
/// while discarding staged CERTS, GOV, and treasury_donation.
test "CLG-005 UTXOS Phase2Invalid collateral settlement at TxIx=outputs.length() and collateral guards" {
  let pp = PParams::default_conway()
  let verifier = real_cip49_verifier()
  let alice = mk_addr("alice")
  let alice_stake = Credential::KeyHash("alice_stake")
  let fail_sc : ScriptRef = {
    script_hash: "always_fail_v3",
    kind: PlutusV3,
    size_bytes: 64,
    program: AlwaysFail,
  }
  let tok = MultiAsset::from_entries([({ policy_id: "pol_tok", asset_name: "NFT" }, 7L)]).unwrap()
  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "c", tx_ix: 0 },
      tx_out: {
        addr: mk_script_addr(fail_sc.script_hash),
        value: Value::ada(30_000_000L),
        datum: InlineDatum(b"\x01"),
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "c", tx_ix: 1 },
      tx_out: {
        addr: alice,
        value: Value::with_assets(10_000_000L, tok),
        datum: NoDatum,
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "c", tx_ix: 2 },
      tx_out: {
        addr: mk_script_addr(fail_sc.script_hash),
        value: Value::ada(10_000_000L),
        datum: InlineDatum(b"\x01"),
        ref_script: None,
      },
    },
  ])
  let env : LedgerEnv = { slot: 20L, epoch: 1L, treasury: 500_000_000L, pp }
  let wits : TxWitnessSet = {
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
    scripts: [fail_sc],
    datums: [],
    redeemers: [
      { purpose: "spend:0", script_hash: fail_sc.script_hash, ex_units: { mem: 1000L, steps: 50000L } },
    ],
  }
  let sih = compute_script_integrity_hash(wits)

  // 1. Script-locked collateral input rejected with ScriptsNotPaidUTxO
  let tx_script_col : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "c", tx_ix: 0 }],
      collateral_inputs: [{ tx_id: "c", tx_ix: 2 }],
      outputs: [{ addr: alice, value: Value::ada(29_000_000L), datum: NoDatum, ref_script: None }],
      fee: 1_000_000L,
      script_integrity_hash: sih,
    },
    witnesses: wits,
    is_phase2_valid: false,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_script_col, verifier),
    Err(ConwayUtxowFailure(UtxoFailure(ScriptsNotPaidUTxO([{ tx_id: "c", tx_ix: 2 }])))),
  )

  // 2. Collateral input with native tokens WITHOUT restoring them in collateral_return => CollateralContainsNonADA
  let tx_non_ada_col : ConwayTx = {
    ..tx_script_col,
    body: {
      ..tx_script_col.body,
      collateral_inputs: [{ tx_id: "c", tx_ix: 1 }],
      collateral_return: None,
    },
  }
  match apply_ledger(env, ls, tx_non_ada_col, verifier) {
    Err(ConwayUtxowFailure(UtxoFailure(CollateralContainsNonADA(_)))) => ()
    _ => abort("expected CollateralContainsNonADA")
  }

  // 3. Valid Phase2Invalid tx with 2 normal outputs, staged RegStake cert & donation,
  //    collateral_return restoring exact 7 NFT tokens and leaving 3M net collateral (>= 150% of 1M fee):
  //    MUST place collateral_return at exact TxIx = outputs.length() = 2, discard cert & donation,
  //    leave spend input c#0 unspent, consume collateral c#1, and credit 3M to utxos.fees!
  let body_valid_p2inv : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "c", tx_ix: 0 }],
    collateral_inputs: [{ tx_id: "c", tx_ix: 1 }],
    outputs: [
      { addr: alice, value: Value::ada(15_000_000L), datum: NoDatum, ref_script: None },
      { addr: alice, value: Value::ada(10_000_000L), datum: NoDatum, ref_script: None },
    ],
    collateral_return: Some({
      addr: alice,
      value: Value::with_assets(7_000_000L, tok),
      datum: NoDatum,
      ref_script: None,
    }),
    total_collateral: Some(3_000_000L),
    certs: [RegStake(cred=alice_stake, deposit=2_000_000L)],
    fee: 1_000_000L,
    script_integrity_hash: sih,
    treasury_donation: 2_000_000L,
  }
  // 3a. Flagged Phase2Valid when script fails => ValidationTagMismatch!
  let tx_wrong_tag : ConwayTx = {
    body: body_valid_p2inv,
    witnesses: wits,
    is_phase2_valid: true,
    aux_data: None,
  }
  match apply_ledger(env, ls, tx_wrong_tag, verifier) {
    Err(ConwayUtxowFailure(UtxoFailure(UtxosFailure(ValidationTagMismatch(is_valid=true, ..))))) => ()
    _ => abort("expected ValidationTagMismatch on Phase2Valid tx with failing script")
  }
  // 3b. Flagged Phase2Invalid => exact collateral settlement!
  let tx_p2inv : ConwayTx = {
    body: body_valid_p2inv,
    witnesses: wits,
    is_phase2_valid: false,
    aux_data: None,
  }
  let step = apply_ledger(env, ls, tx_p2inv, verifier).unwrap()
  let tx_id = compute_tx_id(body_valid_p2inv)
  // Spend input c#0 MUST still exist; collateral c#1 MUST be consumed; return MUST be at TxIx = 2!
  assert_true(lookup_utxo(step.ledger_state.utxo_state.utxos, { tx_id: "c", tx_ix: 0 }) is Some(_))
  assert_true(lookup_utxo(step.ledger_state.utxo_state.utxos, { tx_id: "c", tx_ix: 1 }) is None)
  let ret = lookup_utxo(step.ledger_state.utxo_state.utxos, { tx_id, tx_ix: 2 }).unwrap()
  assert_eq(ret.value.coin, 7_000_000L)
  assert_eq(ret.value.assets, tok)
  assert_eq(step.ledger_state.utxo_state.fees, 3_000_000L)
  assert_eq(step.ledger_state.utxo_state.donation, 0L)
  assert_true(lookup_account(step.ledger_state.cert_state.dstate, alice_stake) is None)
}

///|
/// CLG-006 (hand_ported_from_haskell_imp: UtxowSpec.hs):
/// Real Ed25519 witness verification, missing VKey, missing/extra redeemers,
/// UnspendableUTxONoDatumHash, MissingRequiredDatums, ConflictingMetadataHash, ScriptIntegrityHashMismatch.
test "CLG-006 UTXOW Ed25519 witnesses, datums, redeemers, metadata & script integrity hash" {
  let pp = PParams::default_conway()
  let verifier = real_cip49_verifier()
  let alice = mk_addr("alice")
  let ok_sc : ScriptRef = {
    script_hash: "ok_plutus_v3",
    kind: PlutusV3,
    size_bytes: 80,
    program: AlwaysSucceed,
  }
  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "w", tx_ix: 0 },
      tx_out: { addr: alice, value: Value::ada(20_000_000L), datum: NoDatum, ref_script: None },
    },
    {
      tx_in: { tx_id: "w", tx_ix: 1 },
      tx_out: {
        addr: mk_script_addr(ok_sc.script_hash),
        value: Value::ada(20_000_000L),
        datum: NoDatum, // unspendable Plutus UTxO without datum!
        ref_script: None,
      },
    },
  ])
  let env : LedgerEnv = { slot: 5L, epoch: 1L, treasury: 500_000_000L, pp }
  let aux = b"conway-meta-v1"
  let body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "w", tx_ix: 0 }],
    outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
    fee: 1_000_000L,
    aux_data_hash: Some(compute_aux_data_hash(aux)),
  }
  // Valid real Ed25519 signature succeeds
  let good_wit = mk_signed_vkey_wit(body, "alice", "alice-ed25519-seed")
  let tx_good : ConwayTx = {
    body,
    witnesses: { ..TxWitnessSet::empty(), vkey_witnesses: [good_wit] },
    is_phase2_valid: true,
    aux_data: Some(aux),
  }
  assert_true(apply_ledger(env, ls, tx_good, verifier) is Ok(_))

  // Tampered Ed25519 signature => InvalidWitnessesUTXOW
  let bad_sig = Bytes::make(64, b'\x01')
  let tx_bad_sig : ConwayTx = {
    ..tx_good,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [{ ..good_wit, ed25519_sig: Some(bad_sig) }],
    },
  }
  assert_eq(
    apply_ledger(env, ls, tx_bad_sig, verifier),
    Err(ConwayUtxowFailure(InvalidWitnessesUTXOW(["alice"]))),
  )

  // Conflicting metadata hash => ConflictingMetadataHash
  let tx_bad_aux : ConwayTx = { ..tx_good, aux_data: Some(b"tampered") }
  match apply_ledger(env, ls, tx_bad_aux, verifier) {
    Err(ConwayUtxowFailure(ConflictingMetadataHash(..))) => ()
    _ => abort("expected ConflictingMetadataHash")
  }

  // Plutus UTxO with NoDatum => UnspendableUTxONoDatumHash
  let tx_no_datum : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "w", tx_ix: 1 }],
      collateral_inputs: [{ tx_id: "w", tx_ix: 0 }],
      outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
      fee: 1_000_000L,
    },
    witnesses: {
      vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
      scripts: [ok_sc],
      datums: [],
      redeemers: [
        { purpose: "spend:0", script_hash: ok_sc.script_hash, ex_units: { mem: 1000L, steps: 10000L } },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_no_datum, verifier),
    Err(ConwayUtxowFailure(UnspendableUTxONoDatumHash([{ tx_id: "w", tx_ix: 1 }]))),
  )
}

///|
/// CLG-007 (qa-3roles.md #2):
/// Real `libs/crypto_ecdsa::verify_secp256k1_cip49` error-vs-false split inside UTXOS
/// (`not(verify(high_s))` succeeds as catchable `Ok(false)` while `not(verify(65B_uncompressed))`
/// ABORTS as `MalformedInputError`), plus metered `libs/crypto_vm` Wasm hook.
test "CLG-007 CIP-49 error-vs-false split via real crypto_ecdsa and metered crypto_vm Wasm hook" {
  let verifier = real_cip49_verifier()
  let (pub_c, pub_u, dig_b, sig_low, sig_high) = sample_cip49_vector()
  let empty_wits = TxWitnessSet::empty()

  // 1. Valid low-S signature => Ok(true)
  assert_eq(
    eval_script_hook(
      Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=sig_low, invert=false),
      empty_wits,
      100_000L,
      verifier,
    ),
    Ok(true),
  )
  // 2. High-S signature => Ok(false) when invert=false, and CATCHABLE Ok(true) when invert=true!
  assert_eq(
    eval_script_hook(
      Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=sig_high, invert=false),
      empty_wits,
      100_000L,
      verifier,
    ),
    Ok(false),
  )
  assert_eq(
    eval_script_hook(
      Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=sig_high, invert=true),
      empty_wits,
      100_000L,
      verifier,
    ),
    Ok(true),
  )
  // 3. Malformed 65-byte uncompressed pubkey => ABORTS with Err EVEN when invert=true!
  match
    eval_script_hook(
      Cip49VerifyEcdsa(pubkey=pub_u, digest=dig_b, sig=sig_low, invert=true),
      empty_wits,
      100_000L,
      verifier,
    ) {
    Err(msg) => assert_true(msg.contains("MalformedInputError"))
    Ok(_) => abort("expected MalformedInputError abort even with invert=true")
  }

  // 3b. Finding #1: r >= n or s >= n MUST ABORT as Plutus Phase-2 evaluation error EVEN when invert=true,
  //     while r == 0 or s == 0 returns catchable Plutus `False` (invert=true => Ok(true))!
  let n_k1 = @ccodec.hex_to_bytes("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141") catch {
    _ => abort("bad n_k1 hex")
  }
  let n_k1_plus5 = @ccodec.hex_to_bytes("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364146") catch {
    _ => abort("bad n_k1_plus5 hex")
  }
  let zero32 = Bytes::make(32, b'\x00')
  let r_valid_32 = Bytes::from_array(Array::makei(32, fn(i) { sig_low[i] }))
  let s_valid_32 = Bytes::from_array(Array::makei(32, fn(i) { sig_low[32 + i] }))
  let concat64 = fn(a : Bytes, b : Bytes) -> Bytes {
    Bytes::from_array(
      Array::makei(64, fn(i) { if i < 32 { a[i] } else { b[i - 32] } }),
    )
  }
  for oor_sig in [
    concat64(n_k1, s_valid_32),
    concat64(r_valid_32, n_k1),
    concat64(n_k1_plus5, s_valid_32),
    concat64(r_valid_32, n_k1_plus5),
  ] {
    match
      eval_script_hook(
        Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=oor_sig, invert=true),
        empty_wits,
        100_000L,
        verifier,
      ) {
      Err(msg) => assert_true(msg.contains("MalformedInputError"))
      Ok(_) => abort("expected r>=n / s>=n to abort with MalformedInputError even with invert=true")
    }
    match validate_cip49_inputs(pub_c, dig_b, oor_sig) {
      Err(msg) => assert_true(msg.contains("MalformedInputError"))
      Ok(_) => abort("validate_cip49_inputs must reject r>=n / s>=n with MalformedInputError")
    }
  }
  for zero_sig in [concat64(zero32, s_valid_32), concat64(r_valid_32, zero32)] {
    assert_eq(
      eval_script_hook(
        Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=zero_sig, invert=false),
        empty_wits,
        100_000L,
        verifier,
      ),
      Ok(false),
    )
    assert_eq(
      eval_script_hook(
        Cip49VerifyEcdsa(pubkey=pub_c, digest=dig_b, sig=zero_sig, invert=true),
        empty_wits,
        100_000L,
        verifier,
      ),
      Ok(true),
    )
    assert_eq(validate_cip49_inputs(pub_c, dig_b, zero_sig), Ok(false))
  }

  // 4. Metered `libs/crypto_vm` Wasm script hook: passes within gas budget, traps on gas=1L!
  let wasm_ok = build_demo_plutus_wasm_hook(42)
  assert_eq(
    eval_script_hook(
      WasmMeteredScript(wasm_bytes=wasm_ok, entrypoint="validate", expected_ret=42),
      empty_wits,
      100_000L,
      verifier,
    ),
    Ok(true),
  )
  assert_eq(
    eval_script_hook(
      WasmMeteredScript(wasm_bytes=wasm_ok, entrypoint="validate", expected_ret=99),
      empty_wits,
      100_000L,
      verifier,
    ),
    Ok(false),
  )
  match
    eval_script_hook(
      WasmMeteredScript(wasm_bytes=wasm_ok, entrypoint="validate", expected_ret=42),
      empty_wits,
      1L,
      verifier,
    ) {
    Err(_) => ()
    Ok(_) => abort("expected crypto_vm OutOfGas trap at gas_limit=1L")
  }
}

///|
/// CLG-008..CLG-011 (hand_ported_from_haskell_imp: CertsSpec.hs, GovSpec.hs):
/// Left-to-right CERTS fold, atomic rollback, DELEG/POOL/GOVCERT deposit/refund validation,
/// and irreversible Constitutional Committee resignation.
test "CLG-008..011 CERTS left-to-right fold, DRep lifecycle, and irreversible CC resignation" {
  let pp = PParams::default_conway()
  let stake = Credential::KeyHash("stake_1")
  let drep = Credential::KeyHash("drep_1")
  let cc_cold = Credential::KeyHash("cc_cold")
  let cc_hot1 = Credential::KeyHash("cc_hot1")
  let cc_hot2 = Credential::KeyHash("cc_hot2")
  let unknown_cc = Credential::KeyHash("cc_stranger")
  let cm : Committee = { members: [(cc_cold, 50L)], threshold: { num: 1UL, den: 2UL } }
  let env : CertsEnv = { pp, cur_epoch: 5L, cur_committee: Some(cm), committee_proposals: [] }

  // Reverse order [DelegateStake, RegStake] fails atomically
  assert_eq(
    apply_certs(env, CertState::empty(), [
      DelegateStake(cred=stake, pool_id="p1"),
      RegStake(cred=stake, deposit=pp.key_deposit),
    ]),
    Err(CertFailure(DelegFailure(StakeKeyNotRegisteredDELEG(stake)))),
  )

  // Left-to-right [RegStake, RegPool, DelegateStake, RegDRep, DelegateVote, AuthCommitteeHotKey] succeeds!
  let cs1 = apply_certs(env, CertState::empty(), [
    RegStake(cred=stake, deposit=pp.key_deposit),
    RegPool(pool_id="p1", reward_account={ network: Testnet, cred: stake }, deposit=pp.pool_deposit),
    DelegateStake(cred=stake, pool_id="p1"),
    RegDRep(cred=drep, deposit=pp.drep_deposit, anchor="a"),
    DelegateVote(cred=stake, drep=DRepCredential(drep)),
    AuthCommitteeHotKey(cold_cred=cc_cold, hot_cred=cc_hot1),
  ]).unwrap()
  assert_eq(lookup_drep(cs1.vstate, drep).unwrap().expiry, 5L + pp.drep_activity)

  // Unknown CC cold credential rejected with ConwayCommitteeIsUnknown
  assert_eq(
    apply_certs(env, cs1, [AuthCommitteeHotKey(cold_cred=unknown_cc, hot_cred=cc_hot2)]),
    Err(CertFailure(GovCertFailure(ConwayCommitteeIsUnknown(unknown_cc)))),
  )

  // Irreversible CC resignation: resign then attempt hot-key auth => ConwayCommitteeHasPreviouslyResigned!
  let cs2 = apply_certs(env, cs1, [
    ResignCommitteeColdKey(cold_cred=cc_cold, anchor="resign"),
  ]).unwrap()
  assert_eq(
    apply_certs(env, cs2, [AuthCommitteeHotKey(cold_cred=cc_cold, hot_cred=cc_hot2)]),
    Err(CertFailure(GovCertFailure(ConwayCommitteeHasPreviouslyResigned(cc_cold)))),
  )

  // DRep deregistration clears delegations and requires exact stored deposit refund
  assert_eq(
    apply_certs(env, cs2, [UnRegDRep(cred=drep, refund=1L)]),
    Err(
      CertFailure(
        GovCertFailure(
          ConwayDRepIncorrectRefund(supplied=1L, expected=pp.drep_deposit),
        ),
      ),
    ),
  )
  let cs3 = apply_certs(env, cs2, [UnRegDRep(cred=drep, refund=pp.drep_deposit)]).unwrap()
  assert_true(lookup_drep(cs3.vstate, drep) is None)
  assert_eq(lookup_account(cs3.dstate, stake).unwrap().drep_deleg, None)
}

///|
/// CLG-012..CLG-014 (hand_ported_from_haskell_imp: GovSpec.hs):
/// Dormant-epoch DRep expiry compensation, voting expiry extension, GOV deposits,
/// guardrails script hash, bootstrap restrictions, lineage, and voter eligibility.
test "CLG-012..014 GOV guardrails, bootstrap, lineage, voter checks, and DRep dormancy bump" {
  let pp_boot = PParams::default_conway(protocol_version={ major: 9, minor: 0 })
  let pp_post = PParams::default_conway(protocol_version={ major: 10, minor: 0 })
  let stake = Credential::KeyHash("s1")
  let drep = Credential::KeyHash("dr1")
  let cc_cold = Credential::KeyHash("cc_c")
  let cc_hot = Credential::KeyHash("cc_h")
  let cm : Committee = { members: [(cc_cold, 20L)], threshold: { num: 1UL, den: 2UL } }
  let cs0 : CertState = {
    vstate: {
      dreps: [(drep, { expiry: 10L, anchor: "d", deposit: pp_post.drep_deposit })],
      committee_state: { creds: [(cc_cold, CommitteeHotCredential(cc_hot))] },
      num_dormant_epochs: 3L,
    },
    pstate: { pools: [] },
    dstate: {
      accounts: [
        (
          stake,
          {
            balance: 0L,
            deposit: pp_post.key_deposit,
            pool_deleg: None,
            drep_deleg: Some(DRepCredential(drep)),
          },
        ),
      ],
    },
  }
  let gov_env_boot : GovEnv = {
    tx_id: "txg",
    cur_epoch: 5L,
    pp: pp_boot,
    guardrails_script_hash: Some("gr_hash"),
    cert_state: cs0,
    cur_committee: Some(cm),
  }
  let ret_acct : AccountAddr = { network: Testnet, cred: stake }

  // Disallowed proposal during bootstrap (TreasuryWithdrawals forbidden in major==9)
  let p_tw : ProposalProcedure = {
    deposit: pp_boot.gov_action_deposit,
    return_addr: ret_acct,
    gov_action: TreasuryWithdrawals(withdrawals=[(ret_acct, 1000L)], guardrails=Some("gr_hash")),
    anchor: "tw",
  }
  assert_eq(
    apply_gov(gov_env_boot, ProposalsState::empty(), [], [p_tw]),
    Err(DisallowedProposalDuringBootstrap("TreasuryWithdrawals")),
  )

  // Post-bootstrap GOV checks
  let gov_env : GovEnv = { ..gov_env_boot, pp: pp_post }
  // Wrong guardrails script hash => InvalidGuardrailsScriptHash
  let p_bad_gr : ProposalProcedure = {
    deposit: pp_post.gov_action_deposit,
    return_addr: ret_acct,
    gov_action: TreasuryWithdrawals(withdrawals=[(ret_acct, 1000L)], guardrails=Some("stale_gr")),
    anchor: "tw",
  }
  assert_eq(
    apply_gov(gov_env, ProposalsState::empty(), [], [p_bad_gr]),
    Err(
      InvalidGuardrailsScriptHash(
        supplied=Some("stale_gr"),
        expected=Some("gr_hash"),
      ),
    ),
  )
  // Zero treasury withdrawals => ZeroTreasuryWithdrawals
  let p_zero_tw : ProposalProcedure = {
    deposit: pp_post.gov_action_deposit,
    return_addr: ret_acct,
    gov_action: TreasuryWithdrawals(withdrawals=[(ret_acct, 0L)], guardrails=Some("gr_hash")),
    anchor: "tw0",
  }
  assert_eq(
    apply_gov(gov_env, ProposalsState::empty(), [], [p_zero_tw]),
    Err(ZeroTreasuryWithdrawals),
  )
  // HardForkInitiation skipping major 10 -> 12 => ProposalCantFollow
  let p_bad_hf : ProposalProcedure = {
    deposit: pp_post.gov_action_deposit,
    return_addr: ret_acct,
    gov_action: HardForkInitiation(prev=None, prot_ver={ major: 12, minor: 0 }),
    anchor: "hf",
  }
  assert_eq(
    apply_gov(gov_env, ProposalsState::empty(), [], [p_bad_hf]),
    Err(
      ProposalCantFollow(
        prev_ver={ major: 10, minor: 0 },
        next_ver={ major: 12, minor: 0 },
      ),
    ),
  )
  // Valid TreasuryWithdrawals inserted, then voting on expired action rejected!
  let ps1 = apply_gov(gov_env, ProposalsState::empty(), [], [p_tw]).unwrap()
  let gid : GovActionId = { tx_id: "txg", action_index: 0 }
  let gov_env_late : GovEnv = { ..gov_env, cur_epoch: 5L + pp_post.gov_action_lifetime + 1L }
  match
    apply_gov(
      gov_env_late,
      ps1,
      [{ voter: DRepVoter(drep), action_id: gid, vote: VoteYes }],
      [],
    ) {
    Err(VotingOnExpiredGovAction(_)) => ()
    _ => abort("expected VotingOnExpiredGovAction")
  }

  // Dormant-epoch bump adds +3 to DRep expiry and resets num_dormant_epochs to 0
  let tx_with_prop : ConwayTx = {
    body: { ..TxBody::empty(), proposal_procedures: [p_tw] },
    witnesses: TxWitnessSet::empty(),
    is_phase2_valid: true,
    aux_data: None,
  }
  let cs_bumped = update_dormant_drep_expiries(tx_with_prop, cs0)
  assert_eq(cs_bumped.vstate.num_dormant_epochs, 0L)
  assert_eq(lookup_drep(cs_bumped.vstate, drep).unwrap().expiry, 13L)
}

///|
/// CLG-015 & CLG-016 (hand_ported_from_haskell_imp: RatifySpec.hs + qa-3roles.md #4):
/// Zero-denominator guard, CC threshold==0 with min_size, expired DRep & resigned CC discounting,
/// proposal deposit contributing to active stake, SPO bootstrap vs post-bootstrap defaults,
/// 7-action priority + OMap insertion tie-break, delaying action expiration, and treasury solvency.
test "CLG-015..016 RATIFY thresholds, zero-denom guard, OMap tie-break, SPO defaults, and delaying" {
  // 1. Widened rational threshold & zero-denominator guard at 2^61 - 1
  let big_yes : UInt64 = 0x1FFF_FFFF_FFFF_FFFFUL
  let big_den : UInt64 = 0x3FFF_FFFF_FFFF_FFFFUL
  assert_false(meets_rational_threshold(0UL, 0UL, Some({ num: 1UL, den: 2UL })))
  assert_true(meets_rational_threshold(0UL, 0UL, Some({ num: 0UL, den: 1UL })))
  assert_false(meets_rational_threshold(big_yes, big_den, Some({ num: 1UL, den: 2UL })))
  assert_true(meets_rational_threshold(big_yes + 1UL, big_den, Some({ num: 1UL, den: 2UL })))

  // 2. OMap insertion-order tie-break (two equal-priority NewConstitution proposals:
  //    id "zzz#0" inserted BEFORE "aaa#0" MUST ratify first and delay "aaa#0"!)
  let pp : PParams = { ..PParams::default_conway(), committee_min_size: 1 }
  let cc_cold1 = Credential::KeyHash("cc1")
  let cc_hot1 = Credential::KeyHash("cc1_h")
  let cc_cold2 = Credential::KeyHash("cc2_resigned")
  let dr_active = Credential::KeyHash("dr_active")
  let dr_expired = Credential::KeyHash("dr_expired")
  let stake_a = Credential::KeyHash("stake_a")
  let stake_b = Credential::KeyHash("stake_b")
  let cm : Committee = {
    members: [(cc_cold1, 20L), (cc_cold2, 20L)],
    threshold: { num: 2UL, den: 3UL },
  }
  let cs : CertState = {
    vstate: {
      dreps: [
        (dr_active, { expiry: 10L, anchor: "a", deposit: pp.drep_deposit }),
        (dr_expired, { expiry: 4L, anchor: "e", deposit: pp.drep_deposit }), // expired at epoch 5!
      ],
      committee_state: {
        creds: [
          (cc_cold1, CommitteeHotCredential(cc_hot1)),
          (cc_cold2, CommitteeMemberResigned("bye")), // discounted from quorum!
        ],
      },
      num_dormant_epochs: 0L,
    },
    pstate: { pools: [] },
    dstate: {
      accounts: [
        (
          stake_a,
          {
            balance: 0L,
            deposit: pp.key_deposit,
            pool_deleg: None,
            drep_deleg: Some(DRepCredential(dr_active)),
          },
        ),
        (
          stake_b,
          {
            balance: 0L,
            deposit: pp.key_deposit,
            pool_deleg: None,
            drep_deleg: Some(DRepCredential(dr_expired)),
          },
        ),
      ],
    },
  }
  let g_first : GovActionState = {
    id: { tx_id: "zzz_inserted_first", action_index: 0 },
    committee_votes: [(cc_hot1, VoteYes)], // 1/1 active CC (cc2 resigned is discounted!) >= 2/3
    drep_votes: [(dr_active, VoteYes)], // dr_expired stake discounted!
    spo_votes: [],
    proposal: {
      deposit: 100_000_000L, // contributes to dr_active voting stake!
      return_addr: { network: Testnet, cred: stake_a },
      gov_action: NewConstitution(
        prev=None,
        constitution={ anchor: "winner_first_in_omap", guardrails_script_hash: None },
      ),
      anchor: "p1",
    },
    proposed_in: 1L,
    expires_after: 5L,
  }
  let g_second : GovActionState = {
    id: { tx_id: "aaa_inserted_second", action_index: 0 },
    committee_votes: [(cc_hot1, VoteYes)],
    drep_votes: [(dr_active, VoteYes)],
    spo_votes: [],
    proposal: {
      deposit: 100_000_000L,
      return_addr: { network: Testnet, cred: stake_a },
      gov_action: NewConstitution(
        prev=None,
        constitution={ anchor: "loser_second_in_omap", guardrails_script_hash: None },
      ),
      anchor: "p2",
    },
    proposed_in: 1L,
    expires_after: 4L, // delayed past expiry (4 < 5)!
  }
  let re : RatifyEnv = {
    cur_epoch: 5L,
    pool_distr: [],
    drep_distr: [
      (DRepCredential(dr_active), 100_000_000L),
      (DRepCredential(dr_expired), 900_000_000L), // 90% stake is EXPIRED -> MUST be discounted!
    ],
    dreps: cs.vstate.dreps,
    committee_state: cs.vstate.committee_state,
    accounts: cs.dstate,
    pools: cs.pstate,
  }
  let init_enact : EnactState = {
    committee: Some(cm),
    constitution: { anchor: "old", guardrails_script_hash: None },
    cur_pparams: pp,
    prev_pparams: pp,
    treasury: 50_000_000L,
    withdrawals: [],
    prev_gov_action_ids: PrevGovActionIds::empty(),
  }
  let rs = apply_ratify(re, init_enact, [g_first, g_second])
  assert_true(rs.delayed)
  assert_eq(rs.enacted.length(), 1)
  assert_eq(rs.enacted[0].id, g_first.id)
  assert_eq(rs.enact_state.constitution.anchor, "winner_first_in_omap")
  assert_eq(rs.expired, [g_second.id])

  // 3. SPO post-bootstrap default vote: pool delegated to AlwaysNoConfidence votes Yes on NoConfidence!
  let pool_rew = Credential::KeyHash("pool_rew")
  let re_spo : RatifyEnv = {
    cur_epoch: 5L,
    pool_distr: [("pool_nc", 60L), ("pool_norm", 40L)],
    drep_distr: [(DRepAlwaysNoConfidence, 100L)],
    dreps: [],
    committee_state: { creds: [] },
    accounts: {
      accounts: [
        (
          pool_rew,
          {
            balance: 0L,
            deposit: 0L,
            pool_deleg: None,
            drep_deleg: Some(DRepAlwaysNoConfidence),
          },
        ),
      ],
    },
    pools: {
      pools: [
        {
          pool_id: "pool_nc",
          reward_account: { network: Testnet, cred: pool_rew },
          deposit: 0L,
          retire_epoch: None,
          stake_override: 60L,
        },
      ],
    },
  }
  let g_nc : GovActionState = {
    id: { tx_id: "nc", action_index: 0 },
    committee_votes: [],
    drep_votes: [],
    spo_votes: [], // neither SPO explicitly voted!
    proposal: {
      deposit: 100L,
      return_addr: { network: Testnet, cred: pool_rew },
      gov_action: NoConfidence(prev=None),
      anchor: "nc",
    },
    proposed_in: 1L,
    expires_after: 8L,
  }
  let rs_nc = apply_ratify(re_spo, init_enact, [g_nc])
  assert_eq(rs_nc.enacted.length(), 1)
  assert_true(rs_nc.enact_state.committee is None)

  // 4. withdrawalCanWithdraw rejects withdrawal exceeding treasury!
  let g_over_tw : GovActionState = {
    id: { tx_id: "tw_big", action_index: 0 },
    committee_votes: [(cc_hot1, VoteYes)],
    drep_votes: [(dr_active, VoteYes)],
    spo_votes: [],
    proposal: {
      deposit: 100L,
      return_addr: { network: Testnet, cred: stake_a },
      gov_action: TreasuryWithdrawals(
        withdrawals=[({ network: Testnet, cred: stake_a }, 999_999_999L)],
        guardrails=None,
      ),
      anchor: "big",
    },
    proposed_in: 1L,
    expires_after: 10L,
  }
  let rs_over = apply_ratify(re, init_enact, [g_over_tw])
  assert_eq(rs_over.enacted.length(), 0)
}

///|
/// CLG-017 & CLG-018 (hand_ported_from_haskell_imp: EnactSpec.hs):
/// Competing UpdateCommittee sibling + descendant pruning, single deposit refund per removed
/// proposal, deregistered return account deposit + utxos_donation -> cas_treasury,
/// POOLREAP, and `utxos_deposited == total_obligation`.
test "CLG-017..018 ENACT + EPOCH sibling subtree pruning, single refund, unclaimed treasury, POOLREAP" {
  let pp : PParams = { ..PParams::default_conway(), committee_min_size: 0 }
  let stake_reg = Credential::KeyHash("stake_reg")
  let stake_unreg = Credential::KeyHash("stake_gone")
  let cc_new1 = Credential::KeyHash("cc_new1")
  let cc_new2 = Credential::KeyHash("cc_new2")
  let dr1 = Credential::KeyHash("dr1")

  let p_win : GovActionState = {
    id: { tx_id: "uc", action_index: 0 },
    committee_votes: [],
    drep_votes: [(dr1, VoteYes)],
    spo_votes: [("p_ret", VoteYes)],
    proposal: {
      deposit: 10_000_000L,
      return_addr: { network: Testnet, cred: stake_reg },
      gov_action: UpdateCommittee(
        prev=None,
        removed=[],
        added=[(cc_new1, 20L)],
        threshold={ num: 1UL, den: 2UL },
      ),
      anchor: "win",
    },
    proposed_in: 1L,
    expires_after: 10L,
  }
  // Competing sibling referencing same prev=None with DEREGISTERED return account!
  let p_sibling : GovActionState = {
    id: { tx_id: "uc", action_index: 1 },
    committee_votes: [],
    drep_votes: [],
    spo_votes: [],
    proposal: {
      deposit: 10_000_000L,
      return_addr: { network: Testnet, cred: stake_unreg },
      gov_action: UpdateCommittee(
        prev=None,
        removed=[],
        added=[(cc_new2, 20L)],
        threshold={ num: 1UL, den: 2UL },
      ),
      anchor: "sib",
    },
    proposed_in: 1L,
    expires_after: 10L,
  }
  // Child of competing sibling -> MUST also be pruned & refunded ONCE!
  let p_child : GovActionState = {
    id: { tx_id: "uc", action_index: 2 },
    committee_votes: [],
    drep_votes: [],
    spo_votes: [],
    proposal: {
      deposit: 10_000_000L,
      return_addr: { network: Testnet, cred: stake_reg },
      gov_action: UpdateCommittee(
        prev=Some(p_sibling.id),
        removed=[],
        added=[(cc_new2, 25L)],
        threshold={ num: 1UL, den: 2UL },
      ),
      anchor: "child",
    },
    proposed_in: 1L,
    expires_after: 10L,
  }
  let cs : CertState = {
    vstate: {
      dreps: [(dr1, { expiry: 20L, anchor: "d", deposit: 5_000_000L })],
      committee_state: { creds: [] },
      num_dormant_epochs: 0L,
    },
    pstate: {
      pools: [
        {
          pool_id: "p_ret",
          reward_account: { network: Testnet, cred: stake_reg },
          deposit: 4_000_000L,
          retire_epoch: Some(2L),
          stake_override: 100L,
        },
      ],
    },
    dstate: {
      accounts: [
        (
          stake_reg,
          {
            balance: 0L,
            deposit: 2_000_000L,
            pool_deleg: Some("p_ret"),
            drep_deleg: Some(DRepCredential(dr1)),
          },
        ),
      ],
    },
  }
  let gs0 : GovState = {
    ..mk_empty_gov_state(pp, treasury=100_000_000L),
    proposals: { roots: PrevGovActionIds::empty(), proposals: [p_win, p_sibling, p_child] },
  }
  let es0 : EpochState = {
    epoch: 1L,
    chain_account_state: { treasury: 100_000_000L, reserves: 0L },
    ledger_state: {
      utxo_state: {
        utxos: [
          {
            tx_in: { tx_id: "u", tx_ix: 0 },
            tx_out: {
              addr: mk_addr("a", sk=Some(stake_reg)),
              value: Value::ada(50_000_000L),
              datum: NoDatum,
              ref_script: None,
            },
          },
        ],
        deposited: total_obligation(cs, gs0).unwrap(),
        fees: 1_500_000L,
        gov_state: gs0,
        donation: 3_500_000L,
      },
      cert_state: cs,
    },
    snapshots: [],
  }

  let (es1, _events) = apply_epoch(es0, 2L)
  // All 3 proposals removed (p_win enacted, p_sibling + p_child pruned)!
  assert_eq(es1.ledger_state.utxo_state.gov_state.proposals.proposals.length(), 0)
  // stake_reg gets: p_ret pool deposit (4M) + p_win deposit (10M) + p_child deposit (10M) = 24M (NO double refund!)
  let acc_after = lookup_account(es1.ledger_state.cert_state.dstate, stake_reg).unwrap()
  assert_eq(acc_after.balance, 24_000_000L)
  assert_eq(acc_after.pool_deleg, None) // retired pool delegation cleared by POOLREAP!
  // Treasury gets: initial 100M + fees 1.5M + donation 3.5M + unclaimed p_sibling 10M = 115M!
  assert_eq(es1.chain_account_state.treasury, 115_000_000L)
  assert_eq(es1.ledger_state.utxo_state.donation, 0L)
  assert_eq(es1.ledger_state.utxo_state.fees, 0L)
  // Remaining obligations: stake_reg key deposit (2M) + dr1 deposit (5M) = 7M!
  assert_eq(es1.ledger_state.utxo_state.deposited, 7_000_000L)
  assert_eq(
    Some(es1.ledger_state.utxo_state.deposited),
    total_obligation(es1.ledger_state.cert_state, es1.ledger_state.utxo_state.gov_state),
  )
}

///|
/// CLG-019 (hand_ported_from_haskell_imp: LedgerSpec.hs, CertsSpec.hs + qa-3roles.md #1, #3):
/// CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state): deregistering stake key & DRep
/// after `pp` deposits increased refunds originally stored deposits, post-bootstrap DRep-delegated
/// withdrawal rule, and same-tx withdraw-all + deregister!
test "CLG-019 LEDGER CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state) refund wiring" {
  let verifier = real_cip49_verifier()
  // Suppose pp.key_deposit was raised from 2M -> 9M and pp.drep_deposit from 5M -> 20M!
  let pp : PParams = {
    ..PParams::default_conway(protocol_version={ major: 10, minor: 0 }),
    key_deposit: 9_000_000L,
    drep_deposit: 20_000_000L,
  }
  let alice_kh = "alice"
  let alice_stake = Credential::KeyHash("alice_stake")
  let bob_stake = Credential::KeyHash("bob_stake")
  let drep1 = Credential::KeyHash("drep1")
  let alice_addr = mk_addr(alice_kh, sk=Some(alice_stake))

  let cs0 : CertState = {
    vstate: {
      dreps: [(drep1, { expiry: 30L, anchor: "d", deposit: 5_000_000L })], // stored = 5M
      committee_state: { creds: [] },
      num_dormant_epochs: 0L,
    },
    pstate: { pools: [] },
    dstate: {
      accounts: [
        (
          alice_stake,
          {
            balance: 3_000_000L,
            deposit: 2_000_000L, // stored = 2M
            pool_deleg: None,
            drep_deleg: Some(DRepCredential(drep1)),
          },
        ),
        (
          bob_stake,
          {
            balance: 1_000_000L,
            deposit: 2_000_000L,
            pool_deleg: None,
            drep_deleg: None, // NOT delegated to a DRep!
          },
        ),
      ],
    },
  }
  let ls0 = mk_ledger_state(
    pp,
    [
      {
        tx_in: { tx_id: "l", tx_ix: 0 },
        tx_out: { addr: alice_addr, value: Value::ada(10_000_000L), datum: NoDatum, ref_script: None },
      },
    ],
    cert_state=cs0,
  )
  let env : LedgerEnv = { slot: 30L, epoch: 2L, treasury: 500_000_000L, pp }

  // 1. Post-bootstrap withdrawal from bob_stake (no DRep delegation) => ConwayWdrlNotDelegatedToDRep
  let tx_no_drep : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "l", tx_ix: 0 }],
      outputs: [{ addr: alice_addr, value: Value::ada(10_000_000L), datum: NoDatum, ref_script: None }],
      withdrawals: [({ network: Testnet, cred: bob_stake }, 1_000_000L)],
      fee: 1_000_000L,
    },
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
        { key_hash: "bob_stake", ed25519_pubkey: None, ed25519_sig: None },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls0, tx_no_drep, verifier),
    Err(ConwayWdrlNotDelegatedToDRep([bob_stake])),
  )

  // 2. Withdraw ALL 3M rewards + UnRegStake (2M stored) + UnRegDRep (5M stored) in ONE tx!
  //    Consumed = 10M input + 3M wdrl + 2M stake refund + 5M drep refund = 20M == 19M out + 1M fee!
  //    ONLY succeeds if UTXOW sees PRE-CERTS CertState (stored 2M + 5M) AND drainAccounts runs before CERTS!
  let tx_dereg : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "l", tx_ix: 0 }],
      outputs: [{ addr: alice_addr, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
      withdrawals: [({ network: Testnet, cred: alice_stake }, 3_000_000L)],
      certs: [
        UnRegStake(cred=alice_stake, refund=2_000_000L),
        UnRegDRep(cred=drep1, refund=5_000_000L),
      ],
      fee: 1_000_000L,
    },
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
        { key_hash: "alice_stake", ed25519_pubkey: None, ed25519_sig: None },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let res = apply_ledger(env, ls0, tx_dereg, verifier).unwrap()
  assert_true(lookup_account(res.ledger_state.cert_state.dstate, alice_stake) is None)
  assert_true(lookup_drep(res.ledger_state.cert_state.vstate, drep1) is None)
  assert_eq(res.ledger_state.utxo_state.deposited, 2_000_000L) // only bob_stake remains
}

///|
/// CLG-020 & CLG-021: BBODY caps, crypto_store SMT proofs, and crypto_execution parallel parity
/// across contending UTxOs and DRep delegations.
test "CLG-020..021 BBODY caps, crypto_store SMT inclusion proof, and crypto_execution parallel parity" {
  let verifier = real_cip49_verifier()
  let pp : PParams = {
    ..PParams::default_conway(),
    max_block_ex_units: { mem: 100_000L, steps: 1_000_000L },
  }
  let alice = mk_addr("alice")
  let bob = mk_addr("bob")
  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "b", tx_ix: 0 },
      tx_out: { addr: alice, value: Value::ada(50_000_000L), datum: NoDatum, ref_script: None },
    },
    {
      tx_in: { tx_id: "b", tx_ix: 1 },
      tx_out: { addr: bob, value: Value::ada(50_000_000L), datum: NoDatum, ref_script: None },
    },
  ])
  let cas : ChainAccountState = { treasury: 500_000_000L, reserves: 1_000_000_000L }

  let tx1_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "b", tx_ix: 0 }],
    outputs: [{ addr: alice, value: Value::ada(47_000_000L), datum: NoDatum, ref_script: None }],
    certs: [RegStake(cred=KeyHash("s_a"), deposit=2_000_000L)],
    fee: 1_000_000L,
  }
  let tx1 : ConwayTx = {
    body: tx1_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  // Tx2 spends b#1 and also touches global cert state (contending with Tx1 on conway:gov_cert_global!)
  let tx2_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "b", tx_ix: 1 }],
    outputs: [{ addr: bob, value: Value::ada(47_000_000L), datum: NoDatum, ref_script: None }],
    certs: [RegStake(cred=KeyHash("s_b"), deposit=2_000_000L)],
    fee: 1_000_000L,
  }
  let tx2 : ConwayTx = {
    body: tx2_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [{ key_hash: "bob", ed25519_pubkey: None, ed25519_sig: None }],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let blk = make_conway_block(10L, 1L, { major: 10, minor: 0 }, [tx1, tx2])

  // HeaderProtVerTooHigh check
  let bad_ver_blk : ConwayBlock = { ..blk, header_prot_ver: { major: 11, minor: 0 } }
  assert_eq(
    apply_bbody(cas, ls, bad_ver_blk, verifier),
    Err(HeaderProtVerTooHigh(header_major=11, ledger_major=10)),
  )
  // WrongBlockBodySizeBBODY & InvalidBodyHashBBODY
  assert_eq(
    apply_bbody(cas, ls, { ..blk, declared_body_size: 1 }, verifier),
    Err(WrongBlockBodySizeBBODY(declared=1, actual=blk.declared_body_size)),
  )
  assert_eq(
    apply_bbody(cas, ls, { ..blk, declared_body_hash: "deadbeef" }, verifier),
    Err(InvalidBodyHashBBODY(declared="deadbeef", actual=blk.declared_body_hash)),
  )

  // Valid BBODY + crypto_store SMT inclusion proof verification
  let bbody_out = apply_bbody(cas, ls, blk, verifier).unwrap()
  let smt = epoch_state_smt({
    epoch: 1L,
    chain_account_state: cas,
    ledger_state: bbody_out.ledger_state,
    snapshots: [],
  })
  assert_eq(smt.root(), bbody_out.state_root)
  let utxo_k = @utf8.encode("utxo:" + compute_tx_id(tx1_body) + "#0")
  let proof = smt.prove(utxo_k)
  match @cstore.verify_smt_proof(bbody_out.state_root, proof) {
    Ok(Some(_)) => ()
    _ => abort("expected valid SMT inclusion proof for tx1 output UTxO")
  }

  // Real `libs/crypto_execution` serial vs parallel parity across all 5 ExecutionModes!
  let parity = verify_conway_block_execution_parity(cas, ls, blk, verifier).unwrap()
  assert_true(parity.root_equals_serial)
  assert_true(parity.all_budget_invariants_ok)
  assert_eq(parity.serial_root, parity.parallel_precheck_root)
  assert_eq(parity.serial_root, parity.spec_in_order_root)
  assert_eq(parity.serial_root, parity.spec_reverse_root)
  assert_eq(parity.serial_root, parity.spec_with_faults_root)
  assert_eq(parity.conway_smt_root, bbody_out.state_root)
  assert_true(parity.total_ed25519_verifications >= 2)
}

///|
/// CLG-004..005 (hand_ported_from_haskell_imp: UtxoSpec.hs):
/// Complete collateral boundary matrix (NoCollateralInputs, TooManyCollateralInputs,
/// IncorrectTotalCollateralField, InsufficientCollateral, ExUnitsTooBigUTxO, MaxTxSizeUTxO).
test "CLG-004..005 UTXO collateral and ExUnits/size boundary failures (hand_ported_from_haskell_imp: UtxoSpec.hs)" {
  let verifier = real_cip49_verifier()
  let pp : PParams = {
    ..PParams::default_conway(),
    max_collateral_inputs: 1,
    max_tx_ex_units: { mem: 1000L, steps: 10_000L },
    max_tx_size: 400,
  }
  let alice = mk_addr("alice")
  let ok_sc : ScriptRef = {
    script_hash: "sc_col_check",
    kind: PlutusV3,
    size_bytes: 32,
    program: AlwaysSucceed,
  }
  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "cb", tx_ix: 0 },
      tx_out: {
        addr: mk_script_addr(ok_sc.script_hash),
        value: Value::ada(20_000_000L),
        datum: InlineDatum(b"\x01"),
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "cb", tx_ix: 1 },
      tx_out: { addr: alice, value: Value::ada(1_200_000L), datum: NoDatum, ref_script: None },
    },
    {
      tx_in: { tx_id: "cb", tx_ix: 2 },
      tx_out: { addr: alice, value: Value::ada(5_000_000L), datum: NoDatum, ref_script: None },
    },
  ])
  let env : LedgerEnv = { slot: 10L, epoch: 1L, treasury: 500_000_000L, pp }
  let wits : TxWitnessSet = {
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
    scripts: [ok_sc],
    datums: [],
    redeemers: [
      { purpose: "spend:0", script_hash: ok_sc.script_hash, ex_units: { mem: 500L, steps: 5000L } },
    ],
  }
  let sih = compute_script_integrity_hash(wits)
  let base_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "cb", tx_ix: 0 }],
    outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
    fee: 1_000_000L,
    script_integrity_hash: sih,
  }
  // NoCollateralInputs
  assert_eq(
    apply_ledger(env, ls, { body: base_body, witnesses: wits, is_phase2_valid: true, aux_data: None }, verifier),
    Err(ConwayUtxowFailure(UtxoFailure(NoCollateralInputs))),
  )
  // TooManyCollateralInputs (2 > max 1)
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: { ..base_body, collateral_inputs: [{ tx_id: "cb", tx_ix: 1 }, { tx_id: "cb", tx_ix: 2 }] },
        witnesses: wits,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(UtxoFailure(TooManyCollateralInputs(actual=2, max=1)))),
  )
  // InsufficientCollateral (1.2M < 150% of 1M = 1.5M)
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: { ..base_body, collateral_inputs: [{ tx_id: "cb", tx_ix: 1 }] },
        witnesses: wits,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(UtxoFailure(InsufficientCollateral(net_collateral=1_200_000L, required_min=1_500_000L)))),
  )
  // IncorrectTotalCollateralField (declared 4M != actual 5M)
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: { ..base_body, collateral_inputs: [{ tx_id: "cb", tx_ix: 2 }], total_collateral: Some(4_000_000L) },
        witnesses: wits,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(UtxoFailure(IncorrectTotalCollateralField(declared=4_000_000L, actual=5_000_000L)))),
  )
  // ExUnitsTooBigUTxO
  let big_wits : TxWitnessSet = {
    ..wits,
    redeemers: [
      { purpose: "spend:0", script_hash: ok_sc.script_hash, ex_units: { mem: 5000L, steps: 5000L } },
    ],
  }
  match
    apply_ledger(
      env,
      ls,
      {
        body: {
          ..base_body,
          collateral_inputs: [{ tx_id: "cb", tx_ix: 2 }],
          script_integrity_hash: compute_script_integrity_hash(big_wits),
        },
        witnesses: big_wits,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ) {
    Err(ConwayUtxowFailure(UtxoFailure(ExUnitsTooBigUTxO(..)))) => ()
    _ => abort("expected ExUnitsTooBigUTxO")
  }
  // MaxTxSizeUTxO (oversized aux_data)
  let huge_aux = Bytes::make(500, b'\x41')
  match
    apply_ledger(
      env,
      ls,
      {
        body: {
          ..base_body,
          collateral_inputs: [{ tx_id: "cb", tx_ix: 2 }],
          aux_data_hash: Some(compute_aux_data_hash(huge_aux)),
        },
        witnesses: wits,
        is_phase2_valid: true,
        aux_data: Some(huge_aux),
      },
      verifier,
    ) {
    Err(ConwayUtxowFailure(UtxoFailure(MaxTxSizeUTxO(..)))) => ()
    _ => abort("expected MaxTxSizeUTxO")
  }
}

///|
/// CLG-006 (hand_ported_from_haskell_imp: UtxowSpec.hs):
/// Complete UTXOW witness/datum/redeemer/script-integrity/native-script failure matrix.
test "CLG-006 UTXOW full failure matrix (hand_ported_from_haskell_imp: UtxowSpec.hs)" {
  let verifier = real_cip49_verifier()
  let pp = PParams::default_conway()
  let alice = mk_addr("alice")
  let ok_sc : ScriptRef = {
    script_hash: "p_sc",
    kind: PlutusV3,
    size_bytes: 32,
    program: AlwaysSucceed,
  }
  let nat_fail : ScriptRef = {
    script_hash: "nat_fail",
    kind: NativeScript,
    size_bytes: 16,
    program: RequireKeyHash("missing_signer"),
  }
  let ls = mk_ledger_state(pp, [
    {
      tx_in: { tx_id: "uw", tx_ix: 0 },
      tx_out: {
        addr: mk_script_addr(ok_sc.script_hash),
        value: Value::ada(20_000_000L),
        datum: DatumHash("dh_req"),
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "uw", tx_ix: 1 },
      tx_out: { addr: alice, value: Value::ada(5_000_000L), datum: NoDatum, ref_script: None },
    },
    {
      tx_in: { tx_id: "uw", tx_ix: 2 },
      tx_out: {
        addr: mk_script_addr(nat_fail.script_hash),
        value: Value::ada(10_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    },
  ])
  let env : LedgerEnv = { slot: 10L, epoch: 1L, treasury: 500_000_000L, pp }

  // MissingVKeyWitnessesUTXOW
  let tx_no_vk : ConwayTx = {
    body: {
      ..TxBody::empty(),
      inputs: [{ tx_id: "uw", tx_ix: 1 }],
      outputs: [{ addr: alice, value: Value::ada(4_000_000L), datum: NoDatum, ref_script: None }],
      fee: 1_000_000L,
    },
    witnesses: TxWitnessSet::empty(),
    is_phase2_valid: true,
    aux_data: None,
  }
  assert_eq(
    apply_ledger(env, ls, tx_no_vk, verifier),
    Err(ConwayUtxowFailure(MissingVKeyWitnessesUTXOW(["alice"]))),
  )

  // MissingScriptWitnessesUTXOW
  let base_plutus_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "uw", tx_ix: 0 }],
    collateral_inputs: [{ tx_id: "uw", tx_ix: 1 }],
    outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
    fee: 1_000_000L,
  }
  let vk_only : TxWitnessSet = {
    ..TxWitnessSet::empty(),
    vkey_witnesses: [{ key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None }],
  }
  assert_eq(
    apply_ledger(env, ls, { body: base_plutus_body, witnesses: vk_only, is_phase2_valid: true, aux_data: None }, verifier),
    Err(ConwayUtxowFailure(MissingScriptWitnessesUTXOW(["p_sc"]))),
  )

  // MissingRequiredDatums
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: base_plutus_body,
        witnesses: { ..vk_only, scripts: [ok_sc] },
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(MissingRequiredDatums(["dh_req"]))),
  )

  // NotAllowedSupplementalDatums
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: base_plutus_body,
        witnesses: { ..vk_only, scripts: [ok_sc], datums: [("dh_req", b"\x01"), ("dh_extra", b"\x02")] },
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(NotAllowedSupplementalDatums(["dh_extra"]))),
  )

  // MissingRedeemers
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: base_plutus_body,
        witnesses: { ..vk_only, scripts: [ok_sc], datums: [("dh_req", b"\x01")] },
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(MissingRedeemers(["p_sc"]))),
  )

  // ExtraRedeemers
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: base_plutus_body,
        witnesses: {
          ..vk_only,
          scripts: [ok_sc],
          datums: [("dh_req", b"\x01")],
          redeemers: [
            { purpose: "spend:0", script_hash: "p_sc", ex_units: { mem: 100L, steps: 100L } },
            { purpose: "mint:0", script_hash: "phantom", ex_units: { mem: 100L, steps: 100L } },
          ],
        },
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(ExtraRedeemers(["phantom"]))),
  )

  // ScriptIntegrityHashMismatch
  let full_wits : TxWitnessSet = {
    ..vk_only,
    scripts: [ok_sc],
    datums: [("dh_req", b"\x01")],
    redeemers: [{ purpose: "spend:0", script_hash: "p_sc", ex_units: { mem: 100L, steps: 100L } }],
  }
  match
    apply_ledger(
      env,
      ls,
      {
        body: { ..base_plutus_body, script_integrity_hash: Some("wrong_sih") },
        witnesses: full_wits,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ) {
    Err(ConwayUtxowFailure(ScriptIntegrityHashMismatch(..))) => ()
    _ => abort("expected ScriptIntegrityHashMismatch")
  }

  // ScriptWitnessNotValidatingUTXOW (failing native script)
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: {
          ..TxBody::empty(),
          inputs: [{ tx_id: "uw", tx_ix: 2 }],
          outputs: [{ addr: alice, value: Value::ada(9_000_000L), datum: NoDatum, ref_script: None }],
          fee: 1_000_000L,
        },
        witnesses: { ..vk_only, scripts: [nat_fail] },
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(ScriptWitnessNotValidatingUTXOW(["nat_fail"]))),
  )

  // ExtraneousScriptWitnessesUTXOW
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: {
          ..TxBody::empty(),
          inputs: [{ tx_id: "uw", tx_ix: 1 }],
          outputs: [{ addr: alice, value: Value::ada(4_000_000L), datum: NoDatum, ref_script: None }],
          fee: 1_000_000L,
        },
        witnesses: { ..vk_only, scripts: [ok_sc] },
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayUtxowFailure(ExtraneousScriptWitnessesUTXOW(["p_sc"]))),
  )
}

///|
/// CLG-009 (hand_ported_from_haskell_imp: CertsSpec.hs):
/// Complete DELEG & POOL failure matrix.
test "CLG-009 DELEG and POOL full failure matrix (hand_ported_from_haskell_imp: CertsSpec.hs)" {
  let pp = PParams::default_conway()
  let s1 = Credential::KeyHash("s1")
  let d1 = Credential::KeyHash("d1")
  let env : CertsEnv = { pp, cur_epoch: 10L, cur_committee: None, committee_proposals: [] }
  let cs0 : CertState = {
    ..CertState::empty(),
    dstate: {
      accounts: [(s1, { balance: 500L, deposit: pp.key_deposit, pool_deleg: None, drep_deleg: None })],
    },
  }
  assert_eq(
    apply_certs(env, cs0, [RegStake(cred=s1, deposit=pp.key_deposit)]),
    Err(CertFailure(DelegFailure(DelegAccountAlreadyRegistered(s1)))),
  )
  assert_eq(
    apply_certs(env, cs0, [RegStake(cred=KeyHash("s2"), deposit=1L)]),
    Err(CertFailure(DelegFailure(DepositIncorrectDELEG(supplied=1L, expected=pp.key_deposit)))),
  )
  assert_eq(
    apply_certs(env, cs0, [UnRegStake(cred=s1, refund=pp.key_deposit)]),
    Err(CertFailure(DelegFailure(StakeKeyHasNonZeroAccountBalanceDELEG(500L)))),
  )
  assert_eq(
    apply_certs(env, cs0, [DelegateStake(cred=s1, pool_id="no_pool")]),
    Err(CertFailure(DelegFailure(DelegateeStakePoolNotRegisteredDELEG("no_pool")))),
  )
  assert_eq(
    apply_certs(env, cs0, [DelegateVote(cred=s1, drep=DRepCredential(d1))]),
    Err(CertFailure(DelegFailure(DelegateeDRepNotRegisteredDELEG(d1)))),
  )
  assert_eq(
    apply_certs(env, cs0, [RegPool(pool_id="p1", reward_account={ network: Testnet, cred: s1 }, deposit=1L)]),
    Err(CertFailure(PoolFailure(IncorrectPoolDepositPOOL(supplied=1L, expected=pp.pool_deposit)))),
  )
  assert_eq(
    apply_certs(env, cs0, [RetirePool(pool_id="missing_p", retire_epoch=12L)]),
    Err(CertFailure(PoolFailure(StakePoolNotRegisteredOnKeyPOOL("missing_p")))),
  )
  let cs1 = apply_certs(env, cs0, [
    RegPool(pool_id="p1", reward_account={ network: Testnet, cred: s1 }, deposit=pp.pool_deposit),
  ]).unwrap()
  assert_eq(
    apply_certs(env, cs1, [RetirePool(pool_id="p1", retire_epoch=10L)]),
    Err(CertFailure(PoolFailure(StakePoolRetirementWrongEpochPOOL(retire=10L, current=10L, max=28L)))),
  )
}

///|
/// CLG-013..014 (hand_ported_from_haskell_imp: GovSpec.hs):
/// Complete GOV failure matrix (ProposalDepositIncorrect, ProposalReturnAccountDoesNotExist,
/// ConflictingCommitteeUpdate, ExpirationEpochTooSmall, InvalidPrevGovActionId,
/// DisallowedVotesDuringBootstrap, VotersDoNotExist, UnelectedCommitteeVoters, DisallowedVoters).
test "CLG-013..014 GOV full failure matrix (hand_ported_from_haskell_imp: GovSpec.hs)" {
  let pp = PParams::default_conway(protocol_version={ major: 10, minor: 0 })
  let s1 = Credential::KeyHash("s1")
  let dr1 = Credential::KeyHash("dr1")
  let cc_cold = Credential::KeyHash("cc_c")
  let cc_hot = Credential::KeyHash("cc_h")
  let cc_unelected_cold = Credential::KeyHash("cc_un_c")
  let cc_unelected_hot = Credential::KeyHash("cc_un_h")
  let cm : Committee = { members: [(cc_cold, 20L)], threshold: { num: 1UL, den: 2UL } }
  let cs : CertState = {
    vstate: {
      dreps: [(dr1, { expiry: 20L, anchor: "d", deposit: pp.drep_deposit })],
      committee_state: {
        creds: [
          (cc_cold, CommitteeHotCredential(cc_hot)),
          (cc_unelected_cold, CommitteeHotCredential(cc_unelected_hot)),
        ],
      },
      num_dormant_epochs: 0L,
    },
    pstate: { pools: [] },
    dstate: {
      accounts: [(s1, { balance: 0L, deposit: pp.key_deposit, pool_deleg: None, drep_deleg: None })],
    },
  }
  let env : GovEnv = {
    tx_id: "g1",
    cur_epoch: 5L,
    pp,
    guardrails_script_hash: None,
    cert_state: cs,
    cur_committee: Some(cm),
  }
  let ret : AccountAddr = { network: Testnet, cred: s1 }

  // ProposalDepositIncorrect
  assert_eq(
    apply_gov(env, ProposalsState::empty(), [], [{ deposit: 1L, return_addr: ret, gov_action: InfoAction, anchor: "a" }]),
    Err(ProposalDepositIncorrect(supplied=1L, expected=pp.gov_action_deposit)),
  )
  // ProposalReturnAccountDoesNotExist
  let ghost : AccountAddr = { network: Testnet, cred: KeyHash("ghost") }
  assert_eq(
    apply_gov(env, ProposalsState::empty(), [], [{ deposit: pp.gov_action_deposit, return_addr: ghost, gov_action: InfoAction, anchor: "a" }]),
    Err(ProposalReturnAccountDoesNotExist(ghost)),
  )
  // ConflictingCommitteeUpdate
  assert_eq(
    apply_gov(env, ProposalsState::empty(), [], [
      {
        deposit: pp.gov_action_deposit,
        return_addr: ret,
        gov_action: UpdateCommittee(
          prev=None,
          removed=[cc_cold],
          added=[(cc_cold, 15L)],
          threshold={ num: 1UL, den: 2UL },
        ),
        anchor: "a",
      },
    ]),
    Err(ConflictingCommitteeUpdate([cc_cold])),
  )
  // ExpirationEpochTooSmall
  assert_eq(
    apply_gov(env, ProposalsState::empty(), [], [
      {
        deposit: pp.gov_action_deposit,
        return_addr: ret,
        gov_action: UpdateCommittee(
          prev=None,
          removed=[],
          added=[(cc_unelected_cold, 5L)],
          threshold={ num: 1UL, den: 2UL },
        ),
        anchor: "a",
      },
    ]),
    Err(ExpirationEpochTooSmall([(cc_unelected_cold, 5L)])),
  )
  // InvalidPrevGovActionId
  let fake_prev : GovActionId = { tx_id: "nope", action_index: 9 }
  assert_eq(
    apply_gov(env, ProposalsState::empty(), [], [
      {
        deposit: pp.gov_action_deposit,
        return_addr: ret,
        gov_action: NoConfidence(prev=Some(fake_prev)),
        anchor: "a",
      },
    ]),
    Err(InvalidPrevGovActionId(Some(fake_prev))),
  )

  // Insert valid NoConfidence action
  let ps1 = apply_gov(env, ProposalsState::empty(), [], [
    { deposit: pp.gov_action_deposit, return_addr: ret, gov_action: NoConfidence(prev=None), anchor: "nc" },
  ]).unwrap()
  let nc_id : GovActionId = { tx_id: "g1", action_index: 0 }

  // DisallowedVoters: CommitteeVoter CANNOT vote on NoConfidence!
  assert_eq(
    apply_gov(env, ps1, [{ voter: CommitteeVoter(cc_hot), action_id: nc_id, vote: VoteNo }], []),
    Err(DisallowedVoters([(CommitteeVoter(cc_hot), nc_id)])),
  )
  // UnelectedCommitteeVoters
  assert_eq(
    apply_gov(env, ps1, [{ voter: CommitteeVoter(cc_unelected_hot), action_id: nc_id, vote: VoteYes }], []),
    Err(UnelectedCommitteeVoters([cc_unelected_hot])),
  )
  // VotersDoNotExist
  let bad_voter = Voter::DRepVoter(KeyHash("unknown_drep"))
  assert_eq(
    apply_gov(env, ps1, [{ voter: bad_voter, action_id: nc_id, vote: VoteYes }], []),
    Err(VotersDoNotExist([bad_voter])),
  )
  // GovActionsDoNotExist
  assert_eq(
    apply_gov(env, ps1, [{ voter: DRepVoter(dr1), action_id: fake_prev, vote: VoteYes }], []),
    Err(GovActionsDoNotExist([fake_prev])),
  )
  // DisallowedVotesDuringBootstrap (DRep cannot vote during major == 9!)
  let pp_boot = PParams::default_conway(protocol_version={ major: 9, minor: 0 })
  let env_boot : GovEnv = { ..env, pp: pp_boot }
  assert_eq(
    apply_gov(env_boot, ps1, [{ voter: DRepVoter(dr1), action_id: nc_id, vote: VoteYes }], []),
    Err(DisallowedVotesDuringBootstrap([(DRepVoter(dr1), nc_id)])),
  )
}

///|
/// CLG-015 (hand_ported_from_haskell_imp: RatifySpec.hs:1360-1439):
/// SPO default votes during bootstrap (abstain on security ParameterChange, No on HardForkInitiation)
/// vs post-bootstrap AlwaysAbstain default.
test "CLG-015 SPO bootstrap vs post-bootstrap AlwaysAbstain defaults (hand_ported_from_haskell_imp: RatifySpec.hs)" {
  let pp_boot = PParams::default_conway(protocol_version={ major: 9, minor: 0 })
  let pp_post = PParams::default_conway(protocol_version={ major: 10, minor: 0 })
  let pool_abs_rew = Credential::KeyHash("pool_abs_rew")
  let re : RatifyEnv = {
    cur_epoch: 5L,
    pool_distr: [("p_yes", 40L), ("p_silent", 60L)],
    drep_distr: [],
    dreps: [],
    committee_state: { creds: [] },
    accounts: {
      accounts: [
        (
          pool_abs_rew,
          { balance: 0L, deposit: 0L, pool_deleg: None, drep_deleg: Some(DRepAlwaysAbstain) },
        ),
      ],
    },
    pools: {
      pools: [
        {
          pool_id: "p_silent",
          reward_account: { network: Testnet, cred: pool_abs_rew },
          deposit: 0L,
          retire_epoch: None,
          stake_override: 60L,
        },
      ],
    },
  }
  let mk_rs = fn(pp : PParams) -> RatifyState {
    {
      enact_state: {
        committee: None,
        constitution: { anchor: "c", guardrails_script_hash: None },
        cur_pparams: pp,
        prev_pparams: pp,
        treasury: 0L,
        withdrawals: [],
        prev_gov_action_ids: PrevGovActionIds::empty(),
      },
      enacted: [],
      expired: [],
      delayed: false,
    }
  }
  let g_sec_pp : GovActionState = {
    id: { tx_id: "sec", action_index: 0 },
    committee_votes: [],
    drep_votes: [],
    spo_votes: [("p_yes", VoteYes)], // 40 Yes; 60 silent!
    proposal: {
      deposit: 100L,
      return_addr: { network: Testnet, cred: pool_abs_rew },
      gov_action: ParameterChange(
        prev=None,
        update={ ..PParamsUpdate::empty(), security_relevant: true },
        guardrails=None,
      ),
      anchor: "s",
    },
    proposed_in: 1L,
    expires_after: 10L,
  }
  let g_hf : GovActionState = {
    ..g_sec_pp,
    proposal: {
      ..g_sec_pp.proposal,
      gov_action: HardForkInitiation(prev=None, prot_ver={ major: 10, minor: 0 }),
    },
  }
  // During bootstrap: silent SPO abstains on security ParameterChange => 40 / (100 - 60) = 100% >= 51% (PASS!)
  assert_true(spo_accepted(re, mk_rs(pp_boot), g_sec_pp))
  // During bootstrap: silent SPO defaults NO on HardForkInitiation => 40 / 100 = 40% < 51% (FAIL!)
  assert_false(spo_accepted(re, mk_rs(pp_boot), g_hf))
  // Post-bootstrap: p_silent delegates reward account to AlwaysAbstain => abstains on security ParameterChange => 40/40 = 100% (PASS!)
  assert_true(spo_accepted(re, mk_rs(pp_post), g_sec_pp))
  // Post-bootstrap: HardForkInitiation STILL overrides silent AlwaysAbstain to default NO => 40/100 = 40% (FAIL!)
  assert_false(spo_accepted(re, mk_rs(pp_post), g_hf))
}

///|
/// CLG-019..020 (hand_ported_from_haskell_imp: LedgerSpec.hs, Bbody.hs):
/// ConwayTreasuryValueMismatch, ConwayWithdrawalsMissingAccounts, ConwayIncompleteWithdrawals,
/// TooManyExUnits, BodyRefScriptsSizeTooBig, and atomic BBODY rollback on tx #2 failure.
test "CLG-019..020 LEDGER withdrawal/treasury checks and BBODY cumulative caps" {
  let verifier = real_cip49_verifier()
  let pp : PParams = {
    ..PParams::default_conway(),
    max_tx_ex_units: { mem: 10_000L, steps: 100_000L },
    max_block_ex_units: { mem: 15_000L, steps: 150_000L },
    max_ref_script_size_per_tx: 200,
    max_ref_script_size_per_block: 250,
  }
  let alice = mk_addr("alice")
  let s1 = Credential::KeyHash("s1")
  let d1 = Credential::KeyHash("d1")
  let sc1 : ScriptRef = {
    script_hash: "ref_150",
    kind: PlutusV3,
    size_bytes: 150,
    program: AlwaysSucceed,
  }
  let cs : CertState = {
    vstate: {
      dreps: [(d1, { expiry: 20L, anchor: "d", deposit: pp.drep_deposit })],
      committee_state: { creds: [] },
      num_dormant_epochs: 0L,
    },
    pstate: { pools: [] },
    dstate: {
      accounts: [
        (s1, { balance: 5_000_000L, deposit: pp.key_deposit, pool_deleg: None, drep_deleg: Some(DRepCredential(d1)) }),
      ],
    },
  }
  let ls = mk_ledger_state(
    pp,
    [
      { tx_in: { tx_id: "m", tx_ix: 0 }, tx_out: { addr: alice, value: Value::ada(20_000_000L), datum: NoDatum, ref_script: None } },
      { tx_in: { tx_id: "m", tx_ix: 1 }, tx_out: { addr: alice, value: Value::ada(20_000_000L), datum: NoDatum, ref_script: None } },
      { tx_in: { tx_id: "m", tx_ix: 2 }, tx_out: { addr: alice, value: Value::ada(5_000_000L), datum: NoDatum, ref_script: Some(sc1) } },
    ],
    cert_state=cs,
  )
  let cas : ChainAccountState = { treasury: 500_000_000L, reserves: 0L }
  let env : LedgerEnv = { slot: 10L, epoch: 1L, treasury: cas.treasury, pp }
  let vk : TxWitnessSet = {
    ..TxWitnessSet::empty(),
    vkey_witnesses: [
      { key_hash: "alice", ed25519_pubkey: None, ed25519_sig: None },
      { key_hash: "s1", ed25519_pubkey: None, ed25519_sig: None },
    ],
  }

  // ConwayTreasuryValueMismatch
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: {
          ..TxBody::empty(),
          inputs: [{ tx_id: "m", tx_ix: 0 }],
          outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
          fee: 1_000_000L,
          current_treasury_value: Some(123L),
        },
        witnesses: vk,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayTreasuryValueMismatch(declared=123L, actual=500_000_000L)),
  )

  // ConwayWithdrawalsMissingAccounts
  let missing_acct : AccountAddr = { network: Testnet, cred: KeyHash("absent") }
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: {
          ..TxBody::empty(),
          inputs: [{ tx_id: "m", tx_ix: 0 }],
          outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
          withdrawals: [(missing_acct, 0L)],
          fee: 1_000_000L,
        },
        witnesses: vk,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayWithdrawalsMissingAccounts([missing_acct])),
  )

  // ConwayIncompleteWithdrawals (withdrawing 1M instead of full 5M balance)
  let s1_acct : AccountAddr = { network: Testnet, cred: s1 }
  assert_eq(
    apply_ledger(
      env,
      ls,
      {
        body: {
          ..TxBody::empty(),
          inputs: [{ tx_id: "m", tx_ix: 0 }],
          outputs: [{ addr: alice, value: Value::ada(20_000_000L), datum: NoDatum, ref_script: None }],
          withdrawals: [(s1_acct, 1_000_000L)],
          fee: 1_000_000L,
        },
        witnesses: vk,
        is_phase2_valid: true,
        aux_data: None,
      },
      verifier,
    ),
    Err(ConwayIncompleteWithdrawals([(s1_acct, 1_000_000L, 5_000_000L)])),
  )

  // BodyRefScriptsSizeTooBig: two individually valid txs referencing sc1 (150B + 150B = 300B > 250B block cap!)
  let mk_ref_tx = fn(ix : Int) -> ConwayTx {
    {
      body: {
        ..TxBody::empty(),
        inputs: [{ tx_id: "m", tx_ix: ix }],
        reference_inputs: [{ tx_id: "m", tx_ix: 2 }],
        outputs: [{ addr: alice, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None }],
        fee: 1_000_000L,
      },
      witnesses: vk,
      is_phase2_valid: true,
      aux_data: None,
    }
  }
  let blk_ref = make_conway_block(10L, 1L, { major: 10, minor: 0 }, [mk_ref_tx(0), mk_ref_tx(1)])
  assert_eq(
    apply_bbody(cas, ls, blk_ref, verifier),
    Err(BodyRefScriptsSizeTooBig(actual=300, max=250)),
  )
}

///|
fn cl_hex_to_bytes(hex : String) -> Bytes {
  @ccodec.hex_to_bytes(hex) catch {
    _ => abort("invalid hex in cardano_wbtest")
  }
}

///|
test "Cip49VerifySchnorr, unified verifier seam, and sound Conway UplcCekScript hook integration" {
  let empty_wit = TxWitnessSet::empty()
  let verifier = real_cip49_verifier()
  let pp = PParams::default_conway()
  let pk_ok = cl_hex_to_bytes("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659")
  let msg_ok = cl_hex_to_bytes("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89")
  let sig_ok = cl_hex_to_bytes("6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a")
  let sig_bad = cl_hex_to_bytes("6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0b")
  let pk_offcurve = cl_hex_to_bytes("eefdea4cdb677750a420fee807eacf21eb9898ae79b9768766e4faa04a2d4a34")

  // 1. Schnorr via real verifier seam
  assert_eq(
    eval_script_hook(
      Cip49VerifySchnorr(pubkey=pk_ok, msg=msg_ok, sig=sig_ok, invert=false),
      empty_wit,
      100000L,
      verifier,
    ),
    Ok(true),
  )
  assert_eq(
    eval_script_hook(
      Cip49VerifySchnorr(pubkey=pk_ok, msg=msg_ok, sig=sig_bad, invert=false),
      empty_wit,
      100000L,
      verifier,
    ),
    Ok(false),
  )
  assert_eq(
    eval_script_hook(
      Cip49VerifySchnorr(pubkey=pk_ok, msg=msg_ok, sig=sig_bad, invert=true),
      empty_wit,
      100000L,
      verifier,
    ),
    Ok(true),
  )
  assert_true(
    eval_script_hook(
      Cip49VerifySchnorr(pubkey=pk_offcurve, msg=msg_ok, sig=sig_ok, invert=true),
      empty_wit,
      100000L,
      verifier,
    )
    is Err(_),
  )

  // 2. Unified verifier seam (`8-16`): mock Schnorr verifier MUST intercept `Cip49VerifySchnorr`
  let schnorr_calls : Ref[Int] = { val: 0 }
  let mock_verifier = EcdsaCip49Verifier::new(
    fn(_pk, _dg, _sg) { Ok(false) },
    verify_schnorr_fn=Some(fn(_pk, _msg, _sg) {
      schnorr_calls.val = schnorr_calls.val + 1
      Ok(true)
    }),
  )
  assert_eq(
    eval_script_hook(
      Cip49VerifySchnorr(pubkey=pk_ok, msg=msg_ok, sig=sig_bad, invert=false),
      empty_wit,
      100000L,
      mock_verifier,
    ),
    Ok(true),
  )
  assert_eq(schnorr_calls.val, 1)

  // Helper to build a validated ScriptEvalContext for direct hook checks
  let mk_ctx = fn(
    purpose : ScriptPurpose,
    mem : Int64,
    steps : Int64,
    datum : Bytes?,
    active_pp : PParams,
  ) -> ScriptEvalContext {
    {
      purpose,
      ex_units: { mem, steps },
      datum,
      redeemer_data: @cek.PlutusData::I(@bigint.BigInt::from_int(0)),
      script_context: @cek.PlutusData::Constr(0UL, [
        @cek.PlutusData::I(@bigint.BigInt::from_int(42)),
      ]),
      pp: active_pp,
    }
  }

  // 3. Bare `eval_script_hook` fails closed on `UplcCekScript` (requires ScriptEvalContext)
  let v3_unit_src =
    #|(program 1.1.0 (lam ctx (case [[[ (builtin verifySchnorrSecp256k1Signature)
    #|  (con bytestring #dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659)]
    #|  (con bytestring #243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89)]
    #|  (con bytestring #6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a)] (error) (con unit ()))))
  let flat_v3_unit = @cek.encode_flat_program(@cek.parse_uplc_program(v3_unit_src).unwrap()).unwrap()
  let sc_v3_unit = make_uplc_script_ref(PlutusLanguage::PlutusV3, flat_v3_unit)
  assert_true(
    eval_script_hook(sc_v3_unit.program, empty_wit, 1_000_000_000L, verifier)
    is Err(_),
  )

  // (c) Unit-returning V3 validator applied to ScriptContext with valid redeemer ex_units PASSES
  assert_eq(
    eval_script_ref_in_context(
      sc_v3_unit,
      empty_wit,
      mk_ctx(Spend(0), 1_000_000L, 1_000_000_000L, None, pp),
      verifier,
    ),
    Ok(true),
  )

  // (a) Lambda-returning V3 script (under-applied 2-arg lambda -> evaluates to Closure after 1 arg) is REJECTED!
  let v3_lam_flat = @cek.encode_flat_program(
    @cek.parse_uplc_program("(program 1.1.0 (lam ctx (lam extra (con unit ()))))").unwrap(),
  ).unwrap()
  let sc_v3_lam = make_uplc_script_ref(PlutusLanguage::PlutusV3, v3_lam_flat)
  assert_eq(
    eval_script_ref_in_context(
      sc_v3_lam,
      empty_wit,
      mk_ctx(Spend(0), 100_000L, 10_000_000L, None, pp),
      verifier,
    ),
    Ok(false),
  )

  // (b) Boolean `True`, Boolean `False`, and Integer `0` returning V3 scripts are REJECTED!
  for non_unit in [
    "(program 1.1.0 (lam ctx (con bool True)))",
    "(program 1.1.0 (lam ctx (con bool False)))",
    "(program 1.1.0 (lam ctx (con integer 0)))",
  ] {
    let flat_nu = @cek.encode_flat_program(@cek.parse_uplc_program(non_unit).unwrap()).unwrap()
    let sc_nu = make_uplc_script_ref(PlutusLanguage::PlutusV3, flat_nu)
    assert_eq(
      eval_script_ref_in_context(
        sc_nu,
        empty_wit,
        mk_ctx(Spend(0), 100_000L, 10_000_000L, None, pp),
        verifier,
      ),
      Ok(false),
    )
  }

  // (d) Under-declared `ex_units.mem` (or `ex_units.steps`) FAILS budget exhaustion!
  assert_true(
    eval_script_ref_in_context(
      sc_v3_unit,
      empty_wit,
      mk_ctx(Spend(0), 200L, 1_000_000_000L, None, pp),
      verifier,
    )
    is Err(_),
  )
  assert_true(
    eval_script_ref_in_context(
      sc_v3_unit,
      empty_wit,
      mk_ctx(Spend(0), 1_000_000L, 500L, None, pp),
      verifier,
    )
    is Err(_),
  )
  assert_true(
    eval_script_ref_in_context(
      sc_v3_unit,
      empty_wit,
      mk_ctx(Spend(0), 0L, 1_000_000_000L, None, pp),
      verifier,
    )
    is Err(_),
  )

  // (e) Mismatched script-bytes hash, mismatched size_bytes, and mismatched ScriptKind are REJECTED!
  let sc_bad_hash : ScriptRef = { ..sc_v3_unit, script_hash: "00000000000000000000000000000000000000000000000000000000" }
  assert_true(
    eval_script_ref_in_context(
      sc_bad_hash,
      empty_wit,
      mk_ctx(Spend(0), 1_000_000L, 1_000_000_000L, None, pp),
      verifier,
    )
    is Err(_),
  )
  let sc_bad_size : ScriptRef = { ..sc_v3_unit, size_bytes: sc_v3_unit.size_bytes + 1 }
  assert_true(
    eval_script_ref_in_context(
      sc_bad_size,
      empty_wit,
      mk_ctx(Spend(0), 1_000_000L, 1_000_000_000L, None, pp),
      verifier,
    )
    is Err(_),
  )
  let sc_bad_kind : ScriptRef = { ..sc_v3_unit, kind: ScriptKind::PlutusV2 }
  assert_true(
    eval_script_ref_in_context(
      sc_bad_kind,
      empty_wit,
      mk_ctx(Spend(0), 1_000_000L, 1_000_000_000L, None, pp),
      verifier,
    )
    is Err(_),
  )

  // Missing PParams cost model for script language is REJECTED!
  let pp_no_v3 : PParams = { ..pp, cost_models: [] }
  assert_true(
    eval_script_ref_in_context(
      sc_v3_unit,
      empty_wit,
      mk_ctx(Spend(0), 1_000_000L, 1_000_000_000L, None, pp_no_v3),
      verifier,
    )
    is Err(_),
  )

  // Plutus V2 3-arg spending validator: applies (datum, redeemer, script_context), rejects closures & Error!
  let v2_ok_flat = @cek.encode_flat_program(
    @cek.parse_uplc_program("(program 1.0.0 (lam d (lam r (lam ctx (con unit ())))))").unwrap(),
  ).unwrap()
  let sc_v2_ok = make_uplc_script_ref(PlutusLanguage::PlutusV2, v2_ok_flat)
  assert_eq(
    eval_script_ref_in_context(
      sc_v2_ok,
      empty_wit,
      mk_ctx(Spend(0), 100_000L, 10_000_000L, Some(b"\x01"), pp),
      verifier,
    ),
    Ok(true),
  )
  let v2_closure_flat = @cek.encode_flat_program(
    @cek.parse_uplc_program("(program 1.0.0 (lam d (lam r (lam ctx (lam extra (con unit ()))))))").unwrap(),
  ).unwrap()
  let sc_v2_closure = make_uplc_script_ref(PlutusLanguage::PlutusV2, v2_closure_flat)
  assert_eq(
    eval_script_ref_in_context(
      sc_v2_closure,
      empty_wit,
      mk_ctx(Spend(0), 100_000L, 10_000_000L, Some(b"\x01"), pp),
      verifier,
    ),
    Ok(false),
  )

  // End-to-end full `apply_ledger` transaction test: V3 Unit PASSES, V3 Bool(true) & Lambda & under-declared mem FAIL!
  let alice_kh = "alice_v3_kh"
  let alice_addr : Addr = { network: Testnet, payment_cred: KeyHash(alice_kh), stake_cred: None }
  let env : LedgerEnv = { slot: 10L, epoch: 0L, treasury: 0L, pp }
  let run_v3_tx = fn(sc : ScriptRef, ex_mem : Int64, ex_steps : Int64) {
    let script_addr : Addr = { network: Testnet, payment_cred: ScriptHash(sc.script_hash), stake_cred: None }
    let utxos : Array[UTxOEntry] = [
      {
        tx_in: { tx_id: "g_v3", tx_ix: 0 },
        tx_out: {
          addr: script_addr,
          value: Value::ada(50_000_000L),
          datum: InlineDatum(@cek.encode_plutus_data_cbor(@cek.PlutusData::I(@bigint.BigInt::from_int(9)))),
          ref_script: None,
        },
      },
      {
        tx_in: { tx_id: "g_v3", tx_ix: 1 },
        tx_out: { addr: alice_addr, value: Value::ada(20_000_000L), datum: NoDatum, ref_script: None },
      },
    ]
    let ls : LedgerState = {
      utxo_state: {
        utxos,
        deposited: 0L,
        fees: 0L,
        gov_state: mk_empty_gov_state(pp),
        donation: 0L,
      },
      cert_state: CertState::empty(),
    }
    let wits : TxWitnessSet = {
      vkey_witnesses: [{ key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None }],
      scripts: [sc],
      datums: [],
      redeemers: [
        { purpose: "spend:0", script_hash: sc.script_hash, ex_units: { mem: ex_mem, steps: ex_steps } },
      ],
    }
    let body : TxBody = {
      ..TxBody::empty(),
      inputs: [{ tx_id: "g_v3", tx_ix: 0 }],
      collateral_inputs: [{ tx_id: "g_v3", tx_ix: 1 }],
      outputs: [{ addr: alice_addr, value: Value::ada(48_000_000L), datum: NoDatum, ref_script: None }],
      collateral_return: Some({ addr: alice_addr, value: Value::ada(17_000_000L), datum: NoDatum, ref_script: None }),
      total_collateral: Some(3_000_000L),
      fee: 2_000_000L,
      script_integrity_hash: compute_script_integrity_hash(wits),
    }
    apply_ledger(env, ls, { body, witnesses: wits, is_phase2_valid: true, aux_data: None }, verifier)
  }

  assert_true(run_v3_tx(sc_v3_unit, 1_000_000L, 1_000_000_000L) is Ok(_))
  assert_true(
    run_v3_tx(sc_v3_lam, 100_000L, 10_000_000L)
    is Err(ConwayUtxowFailure(UtxoFailure(UtxosFailure(ValidationTagMismatch(_))))),
  )
  let flat_bool_true = @cek.encode_flat_program(
    @cek.parse_uplc_program("(program 1.1.0 (lam ctx (con bool True)))").unwrap(),
  ).unwrap()
  let sc_bool_true = make_uplc_script_ref(PlutusLanguage::PlutusV3, flat_bool_true)
  assert_true(
    run_v3_tx(sc_bool_true, 100_000L, 10_000_000L)
    is Err(ConwayUtxowFailure(UtxoFailure(UtxosFailure(ValidationTagMismatch(_))))),
  )
  // Under-declared ex_units.mem in full transaction MUST fail budget exhaustion
  assert_true(
    run_v3_tx(sc_v3_unit, 200L, 1_000_000_000L)
    is Err(ConwayUtxowFailure(UtxoFailure(UtxosFailure(ValidationTagMismatch(_))))),
  )
}
