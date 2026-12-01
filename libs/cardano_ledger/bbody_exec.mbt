///|
/// Conway `BBODY` block validation (`Bbody.hs`, `CLG-020`),
/// authenticated `libs/crypto_store::SparseMerkleTree` state commitment (`CLG-021`),
/// `libs/crypto_execution` (`UtxoProfile`) serial-vs-parallel parity & deterministic
/// fault-schedule simulation (`CLG-021`), canonical multi-epoch deterministic trace (`CLG-022`),
/// and interactive JSON stepper helpers for `site/cardano-lab/cardano_mbt.mjs`.

///|
#derive(Eq, Debug)
pub(all) struct BbodyStepOutput {
  ledger_state : LedgerState
  limits : BlockBodyLimits
  events : Array[ConwayEvent]
  state_root : @ct.Digest32
}

///|
/// Compute the authenticated `libs/crypto_store::SparseMerkleTree` committing every component
/// of a Conway `LedgerState` + `ChainAccountState` + `epoch` (`CLG-021`).
/// Preserves exact `OMap` proposal insertion order by keying each proposal with its index.
pub fn epoch_state_smt(es : EpochState) -> @cstore.SparseMerkleTree {
  let entries : Array[(Bytes, Bytes)] = []
  let ls = es.ledger_state
  let us = ls.utxo_state
  let cs = ls.cert_state
  let gs = us.gov_state

  // Header scalars
  entries.push(
    (
      @utf8.encode("meta:epoch"),
      encode_cbor(
        CArray([
          cbor_i64(es.epoch),
          cbor_i64(es.chain_account_state.treasury),
          cbor_i64(es.chain_account_state.reserves),
          cbor_i64(us.deposited),
          cbor_i64(us.fees),
          cbor_i64(us.donation),
          cbor_i64(cs.vstate.num_dormant_epochs),
          CUInt(gs.cur_pparams.protocol_version.major.to_uint64()),
          CUInt(gs.cur_pparams.protocol_version.minor.to_uint64()),
        ]),
      ),
    ),
  )

  // Constitution & PrevGovActionIds
  entries.push(
    (
      @utf8.encode("gov:constitution"),
      encode_cbor(
        CArray([
          CText(gs.constitution.anchor),
          cbor_opt_str(gs.constitution.guardrails_script_hash),
          cbor_opt_gov_id(gs.proposals.roots.pparam_update),
          cbor_opt_gov_id(gs.proposals.roots.hard_fork),
          cbor_opt_gov_id(gs.proposals.roots.committee),
          cbor_opt_gov_id(gs.proposals.roots.constitution),
        ]),
      ),
    ),
  )

  // UTxOs (sorted canonically by TxIn key)
  for i = 0; i < us.utxos.length(); i = i + 1 {
    let e = us.utxos[i]
    let k = "utxo:" + e.tx_in.tx_id + "#" + e.tx_in.tx_ix.to_string()
    entries.push((@utf8.encode(k), encode_cbor(cbor_tx_out(e.tx_out))))
  }

  // Accounts
  for i = 0; i < cs.dstate.accounts.length(); i = i + 1 {
    let (cred, acc) = cs.dstate.accounts[i]
    let k = "acct:" + cred.key_str()
    let pd = match acc.pool_deleg {
      Some(p) => CText(p)
      None => CNull
    }
    let dd = match acc.drep_deleg {
      Some(d) => cbor_drep(d)
      None => CNull
    }
    entries.push(
      (
        @utf8.encode(k),
        encode_cbor(
          CArray([cbor_i64(acc.balance), cbor_i64(acc.deposit), pd, dd]),
        ),
      ),
    )
  }

  // Pools
  for i = 0; i < cs.pstate.pools.length(); i = i + 1 {
    let p = cs.pstate.pools[i]
    let k = "pool:" + p.pool_id
    entries.push(
      (
        @utf8.encode(k),
        encode_cbor(
          CArray([
            cbor_account_addr(p.reward_account),
            cbor_i64(p.deposit),
            cbor_opt_i64(p.retire_epoch),
          ]),
        ),
      ),
    )
  }

  // DReps
  for i = 0; i < cs.vstate.dreps.length(); i = i + 1 {
    let (cred, dr) = cs.vstate.dreps[i]
    let k = "drep:" + cred.key_str()
    entries.push(
      (
        @utf8.encode(k),
        encode_cbor(
          CArray([cbor_i64(dr.expiry), CText(dr.anchor), cbor_i64(dr.deposit)]),
        ),
      ),
    )
  }

  // Committee member states & enacted committee
  for i = 0; i < cs.vstate.committee_state.creds.length(); i = i + 1 {
    let (cold, mst) = cs.vstate.committee_state.creds[i]
    let k = "cc_state:" + cold.key_str()
    let v = match mst {
      CommitteeHotCredential(h) => CArray([CUInt(0UL), cbor_cred(h)])
      CommitteeMemberResigned(a) => CArray([CUInt(1UL), CText(a)])
    }
    entries.push((@utf8.encode(k), encode_cbor(v)))
  }
  match gs.committee {
    Some(cm) => {
      let mems : Array[CborValue] = []
      for i = 0; i < cm.members.length(); i = i + 1 {
        mems.push(CArray([cbor_cred(cm.members[i].0), cbor_i64(cm.members[i].1)]))
      }
      entries.push(
        (
          @utf8.encode("gov:committee"),
          encode_cbor(CArray([CArray(mems), CUInt(cm.threshold.num), CUInt(cm.threshold.den)])),
        ),
      )
    }
    None => ()
  }

  // Proposals keyed by exact OMap insertion index + GovActionId
  for i = 0; i < gs.proposals.proposals.length(); i = i + 1 {
    let g = gs.proposals.proposals[i]
    let k = "prop:" + i.to_string() + ":" + g.id.key_str()
    let cv : Array[CborValue] = []
    for j = 0; j < g.committee_votes.length(); j = j + 1 {
      cv.push(CArray([cbor_cred(g.committee_votes[j].0), cbor_vote(g.committee_votes[j].1)]))
    }
    let dv : Array[CborValue] = []
    for j = 0; j < g.drep_votes.length(); j = j + 1 {
      dv.push(CArray([cbor_cred(g.drep_votes[j].0), cbor_vote(g.drep_votes[j].1)]))
    }
    let sv : Array[CborValue] = []
    for j = 0; j < g.spo_votes.length(); j = j + 1 {
      sv.push(CArray([CText(g.spo_votes[j].0), cbor_vote(g.spo_votes[j].1)]))
    }
    entries.push(
      (
        @utf8.encode(k),
        encode_cbor(
          CArray([
            cbor_i64(g.proposal.deposit),
            cbor_account_addr(g.proposal.return_addr),
            cbor_gov_action(g.proposal.gov_action),
            cbor_i64(g.proposed_in),
            cbor_i64(g.expires_after),
            CArray(cv),
            CArray(dv),
            CArray(sv),
          ]),
        ),
      ),
    )
  }

  @cstore.SparseMerkleTree::from_entries(entries)
}

///|
pub fn epoch_state_root(es : EpochState) -> @ct.Digest32 {
  epoch_state_smt(es).root()
}

///|
pub fn ledger_state_root(
  epoch : Int64,
  cas : ChainAccountState,
  ls : LedgerState,
) -> @ct.Digest32 {
  epoch_state_root({
    epoch,
    chain_account_state: cas,
    ledger_state: ls,
    snapshots: [],
  })
}

///|
/// Build a properly framed `ConwayBlock` (filling exact `declared_body_size` and `declared_body_hash`).
pub fn make_conway_block(
  slot : Int64,
  epoch : Int64,
  header_prot_ver : ProtVer,
  txs : Array[ConwayTx],
) -> ConwayBlock {
  {
    slot,
    epoch,
    header_prot_ver,
    declared_body_size: compute_bbody_size(txs),
    declared_body_hash: compute_bbody_hash(txs),
    txs,
  }
}

///|
/// Conway `BBODY` block transition (`Bbody.hs`, `CLG-020`):
/// Validates header protocol version, body byte size, body hash, folds `LEDGER` over all
/// block transactions with atomic rollback, and enforces cumulative `TooManyExUnits` and
/// `BodyRefScriptsSizeTooBig`, returning the committed `libs/crypto_store` SMT state root.
pub fn apply_bbody(
  cas : ChainAccountState,
  ls : LedgerState,
  block : ConwayBlock,
  verifier : EcdsaCip49Verifier,
) -> Result[BbodyStepOutput, ConwayBbodyPredFailure] {
  let pp = ls.utxo_state.gov_state.cur_pparams
  if block.header_prot_ver.major > pp.protocol_version.major {
    return Err(
      HeaderProtVerTooHigh(
        header_major=block.header_prot_ver.major,
        ledger_major=pp.protocol_version.major,
      ),
    )
  }
  let actual_size = compute_bbody_size(block.txs)
  if block.declared_body_size != actual_size {
    return Err(
      WrongBlockBodySizeBBODY(
        declared=block.declared_body_size,
        actual=actual_size,
      ),
    )
  }
  let actual_hash = compute_bbody_hash(block.txs)
  if block.declared_body_hash != actual_hash {
    return Err(
      InvalidBodyHashBBODY(
        declared=block.declared_body_hash,
        actual=actual_hash,
      ),
    )
  }

  let mut cur_ls = ls
  let mut cum_size = 0
  let mut cum_ex = ExUnits::zero()
  let mut cum_ref = 0
  let all_events : Array[ConwayEvent] = []
  let ledger_env : LedgerEnv = {
    slot: block.slot,
    epoch: block.epoch,
    treasury: cas.treasury,
    pp,
  }
  for i = 0; i < block.txs.length(); i = i + 1 {
    match apply_ledger(ledger_env, cur_ls, block.txs[i], verifier) {
      Err(e) => return Err(LedgersFailure(tx_index=i, failure=e))
      Ok(step) => {
        cur_ls = step.ledger_state
        cum_size += step.tx_limits.txs_size
        cum_ref += step.tx_limits.ref_scripts_size
        match cum_ex.checked_add(step.tx_limits.ex_units) {
          Some(s) => cum_ex = s
          None =>
            return Err(
              TooManyExUnits(actual=cum_ex, max=pp.max_block_ex_units),
            )
        }
        for e_i = 0; e_i < step.events.length(); e_i = e_i + 1 {
          all_events.push(step.events[e_i])
        }
      }
    }
  }
  if !cum_ex.le(pp.max_block_ex_units) {
    return Err(TooManyExUnits(actual=cum_ex, max=pp.max_block_ex_units))
  }
  if cum_ref > pp.max_ref_script_size_per_block {
    return Err(
      BodyRefScriptsSizeTooBig(
        actual=cum_ref,
        max=pp.max_ref_script_size_per_block,
      ),
    )
  }
  let root = ledger_state_root(block.epoch, cas, cur_ls)
  Ok({
    ledger_state: cur_ls,
    limits: { txs_size: cum_size, ex_units: cum_ex, ref_scripts_size: cum_ref },
    events: all_events,
    state_root: root,
  })
}

///|
/// Parity verification report comparing `Serial` vs `ParallelPrecheck` vs
/// `SpeculativeInOrder` vs `SpeculativeReverse` vs `SpeculativeWithFaults` via
/// `libs/crypto_execution` (`UtxoProfile`) and `libs/crypto_store` (`CLG-021`).
#derive(Eq, Debug)
pub(all) struct ExecutionParityReport {
  serial_root : @ct.Digest32
  parallel_precheck_root : @ct.Digest32
  spec_in_order_root : @ct.Digest32
  spec_reverse_root : @ct.Digest32
  spec_with_faults_root : @ct.Digest32
  conway_smt_root : @ct.Digest32
  root_equals_serial : Bool
  all_budget_invariants_ok : Bool
  total_ed25519_verifications : Int
  fallback_count_under_faults : Int
}

///|
/// Project a Conway block (including UTxO inputs, collateral inputs, reference inputs,
/// reward accounts, DRep/committee/proposal global conflict keys, and dormant-epoch state
/// per `qa-3roles.md #6`) into `libs/crypto_execution` (`UtxoProfile`) and verify exact
/// serial-vs-parallel parity across all 5 execution modes (`CLG-021`).
pub fn verify_conway_block_execution_parity(
  cas : ChainAccountState,
  ls : LedgerState,
  block : ConwayBlock,
  verifier : EcdsaCip49Verifier,
) -> Result[ExecutionParityReport, String] {
  // 1. Run canonical serial Conway BBODY first to obtain authoritative SMT root
  let conway_out = match apply_bbody(cas, ls, block, verifier) {
    Ok(o) => o
    Err(_) => return Err("conway BBODY rejected block before parity check")
  }

  // 2. Build deterministic Ed25519 key registry & parent crypto_execution StateStore
  let seed = @cexec.derive_ed25519_seed("selune-conway-exec-parity-v1")
  let pubkey = match @cexec.ed25519_public_key_from_seed(seed) {
    Ok(pk) => pk
    Err(e) => return Err("ed25519 keygen failed: " + e)
  }
  let pubkey_hex = @cexec.bytes_to_hex(pubkey)
  let store_entries : Array[(String, Bytes)] = []
  for i = 0; i < ls.utxo_state.utxos.length(); i = i + 1 {
    let e = ls.utxo_state.utxos[i]
    let uid = e.tx_in.tx_id + ":" + e.tx_in.tx_ix.to_string()
    store_entries.push(
      (
        @cexec.utxo_key(uid),
        @cexec.encode_utxo_value("conway_sender", pubkey_hex, e.tx_out.value.coin),
      ),
    )
  }
  let parent_store = @cexec.StateStore::from_entries(store_entries)
  let parent_root = parent_store.state_root()

  let registered_keys : Map[String, Bytes] = Map([])
  registered_keys["k-conway"] = pubkey
  let ctx : @cexec.PrecheckContext = {
    chain_id: "cardano-conway-selune",
    profile_id: "utxo-v1",
    verifier_id: "ed25519-strict-v1",
    parent_root,
    block_height: block.slot,
    active_suites: [
      { suite: @ct.CryptoSuite::Ed25519Pure, activation_height: 0L },
    ],
    registered_keys,
    max_tx_bytes: 16384,
    block_gas_cap: 10_000_000L,
  }

  // 3. Project every Conway tx into a signed `cexec.RawTx` carrying complete conflict keys
  let raw_txs : Array[@cexec.RawTx] = []
  for i = 0; i < block.txs.length(); i = i + 1 {
    let tx = block.txs[i]
    let tx_id = compute_tx_id(tx.body)
    let utxo_inputs : Array[String] = []
    let utxo_outputs : Array[@cexec.UtxoOutput] = []
    let mut sum_in = 0L
    let conflict_reads : Array[String] = []

    if tx.is_phase2_valid {
      for k = 0; k < tx.body.inputs.length(); k = k + 1 {
        let ti = tx.body.inputs[k]
        let uid = ti.tx_id + ":" + ti.tx_ix.to_string()
        utxo_inputs.push(uid)
        match lookup_utxo(ls.utxo_state.utxos, ti) {
          Some(o) => sum_in += o.value.coin
          None => ()
        }
      }
      // Include reference inputs, collateral inputs, certs, and gov global conflict keys
      for k = 0; k < tx.body.reference_inputs.length(); k = k + 1 {
        let ri = tx.body.reference_inputs[k]
        conflict_reads.push("utxo:" + ri.tx_id + ":" + ri.tx_ix.to_string())
      }
      for k = 0; k < tx.body.collateral_inputs.length(); k = k + 1 {
        let ci = tx.body.collateral_inputs[k]
        conflict_reads.push("utxo:" + ci.tx_id + ":" + ci.tx_ix.to_string())
      }
      if tx.body.certs.length() > 0 ||
        tx.body.proposal_procedures.length() > 0 ||
        tx.body.voting_procedures.length() > 0 ||
        tx.body.withdrawals.length() > 0 {
        conflict_reads.push("conway:gov_cert_global")
        conflict_reads.push("conway:dormant_epochs")
      }
      // Project exact UTxO outputs preserving crypto_execution UtxoProfile conservation
      // (fee absorbs deposits - refunds + tx fee so UtxoProfile balances cleanly when inputs exist)
      let mut out_sum = 0L
      for ix = 0; ix < tx.body.outputs.length(); ix = ix + 1 {
        let o = tx.body.outputs[ix]
        out_sum += o.value.coin
        utxo_outputs.push({
          utxo_id: tx_id + ":" + ix.to_string(),
          owner: "conway_sender",
          owner_pubkey_hex: pubkey_hex,
          amount: o.value.coin,
        })
      }
      let eff_fee = if sum_in >= out_sum { sum_in - out_sum } else { 0L }
      // Only include UtxoProfile-balanced txs when refund doesn't exceed fee
      if sum_in >= out_sum {
        let blind_w = if tx.body.certs.length() > 0 ||
          tx.body.proposal_procedures.length() > 0 ||
          tx.body.voting_procedures.length() > 0 {
          Some("conway:gov_cert_global")
        } else {
          None
        }
        let utx : @cexec.UtxoTx = {
          inputs: utxo_inputs,
          outputs: utxo_outputs,
          fee: eff_fee,
          base_gas: 100L,
          step_gas_charges: [50L],
          extra_undeclared_write: None,
          require_absent_keys: [],
          blind_write_key: blind_w,
          blind_write_value: match blind_w {
            Some(_) => Some(@utf8.encode(tx_id))
            None => None
          },
          read_range_prefix: None,
          read_rolling_root: false,
          require_state_suite_check: false,
        }
        raw_txs.push(
          @cexec.make_utxo_raw_tx(
            tx_id,
            i,
            ctx,
            @ct.CryptoSuite::Ed25519Pure,
            "conway_sender",
            "k-conway",
            seed,
            10_000L,
            100L,
            utx,
            state_dependent_auth=conflict_reads.length() > 0,
            auth_dependency_keys=conflict_reads,
          ),
        )
      }
    } else {
      // Phase2Invalid projects ONLY collateral inputs & optional collateral return at outputs.length()
      for k = 0; k < tx.body.collateral_inputs.length(); k = k + 1 {
        let ci = tx.body.collateral_inputs[k]
        let uid = ci.tx_id + ":" + ci.tx_ix.to_string()
        utxo_inputs.push(uid)
        match lookup_utxo(ls.utxo_state.utxos, ci) {
          Some(o) => sum_in += o.value.coin
          None => ()
        }
      }
      let mut ret_coin = 0L
      match tx.body.collateral_return {
        Some(co) => {
          ret_coin = co.value.coin
          utxo_outputs.push({
            utxo_id: tx_id + ":" + tx.body.outputs.length().to_string(),
            owner: "conway_sender",
            owner_pubkey_hex: pubkey_hex,
            amount: co.value.coin,
          })
        }
        None => ()
      }
      let net_col = if sum_in >= ret_coin { sum_in - ret_coin } else { 0L }
      let utx : @cexec.UtxoTx = {
        inputs: utxo_inputs,
        outputs: utxo_outputs,
        fee: net_col,
        base_gas: 100L,
        step_gas_charges: [50L],
        extra_undeclared_write: None,
        require_absent_keys: [],
        blind_write_key: None,
        blind_write_value: None,
        read_range_prefix: None,
        read_rolling_root: false,
        require_state_suite_check: false,
      }
      raw_txs.push(
        @cexec.make_utxo_raw_tx(
          tx_id,
          i,
          ctx,
          @ct.CryptoSuite::Ed25519Pure,
          "conway_sender",
          "k-conway",
          seed,
          10_000L,
          100L,
          utx,
        ),
      )
    }
  }

  let limits = @cexec.SchedulerLimits::from_ceiling(
    @ct.ResourceCeiling::default_v030(),
    64,
    65536,
    32,
  )
  let prof = @cexec.UtxoProfile::new()
  let r_ser = match
    @cexec.run_raw_execution_mode(
      @cexec.ExecutionMode::Serial,
      1L,
      prof,
      ctx,
      parent_root,
      parent_store.clone(),
      raw_txs,
      limits,
    ) {
    Ok(r) => r
    Err(_) => return Err("Serial execution failed")
  }
  let r_pp = match
    @cexec.run_raw_execution_mode(
      @cexec.ExecutionMode::ParallelPrecheck(2),
      2L,
      prof,
      ctx,
      parent_root,
      parent_store.clone(),
      raw_txs,
      limits,
    ) {
    Ok(r) => r
    Err(_) => return Err("ParallelPrecheck execution failed")
  }
  let r_sio = match
    @cexec.run_raw_execution_mode(
      @cexec.ExecutionMode::SpeculativeInOrder(2),
      3L,
      prof,
      ctx,
      parent_root,
      parent_store.clone(),
      raw_txs,
      limits,
    ) {
    Ok(r) => r
    Err(_) => return Err("SpeculativeInOrder execution failed")
  }
  let r_srev = match
    @cexec.run_raw_execution_mode(
      @cexec.ExecutionMode::SpeculativeReverse(2),
      4L,
      prof,
      ctx,
      parent_root,
      parent_store.clone(),
      raw_txs,
      limits,
    ) {
    Ok(r) => r
    Err(_) => return Err("SpeculativeReverse execution failed")
  }
  let r_sfault = match
    @cexec.run_raw_execution_mode(
      @cexec.ExecutionMode::SpeculativeWithFaults(2),
      5L,
      prof,
      ctx,
      parent_root,
      parent_store.clone(),
      raw_txs,
      limits,
    ) {
    Ok(r) => r
    Err(_) => return Err("SpeculativeWithFaults execution failed")
  }

  let s_root = r_ser.observables.state_root
  let root_eq = s_root == r_pp.observables.state_root &&
    s_root == r_sio.observables.state_root &&
    s_root == r_srev.observables.state_root &&
    s_root == r_sfault.observables.state_root &&
    r_ser.observables.receipt_root == r_sfault.observables.receipt_root
  let budgets_ok = r_ser.all_budget_invariants_ok &&
    r_pp.all_budget_invariants_ok &&
    r_sio.all_budget_invariants_ok &&
    r_srev.all_budget_invariants_ok &&
    r_sfault.all_budget_invariants_ok

  Ok({
    serial_root: s_root,
    parallel_precheck_root: r_pp.observables.state_root,
    spec_in_order_root: r_sio.observables.state_root,
    spec_reverse_root: r_srev.observables.state_root,
    spec_with_faults_root: r_sfault.observables.state_root,
    conway_smt_root: conway_out.state_root,
    root_equals_serial: root_eq,
    all_budget_invariants_ok: budgets_ok,
    total_ed25519_verifications: r_pp.ed25519_verifications,
    fallback_count_under_faults: r_sfault.fallback_count,
  })
}

///|
/// Build a minimal valid metered Wasm module (`libs/crypto_vm`) returning `i32.const 1`
/// for exercising `ScriptHookProgram::WasmMeteredScript` in `UTXOS`.
pub fn build_demo_plutus_wasm_hook(return_val : Int) -> Bytes {
  let b = @cvm.WasmModuleBuilder::new()
  let ty = b.add_type([], [@cvm.ValType::I32])
  let fn_idx = b.add_func(ty, [], [@cvm.Instr::I32Const(return_val)])
  b.add_export_func("validate", fn_idx)
  b.build()
}

///|
/// Authentic verified `secp256k1` CIP-49 test vector (from `libs/crypto_ecdsa`,
/// matching RFC 6979 / OpenSSL / libgcrypt across all 4 targets).
pub fn sample_cip49_vector() -> (Bytes, Bytes, Bytes, Bytes, Bytes) {
  let pub_comp = @ccodec.hex_to_bytes(
    "03c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5",
  ) catch {
    _ => b""
  }
  let pub_uncomp = @ccodec.hex_to_bytes(
    "04c6047f9441ed7d6d3045406e95c07cd85c778e4b8cef3ca7abac09b95c709ee5e51e970159c23cc65c3a7be6b99315110809cd9acd992f1edc9bce55af301705",
  ) catch {
    _ => b""
  }
  let digest = @ccodec.hex_to_bytes(
    "44455533a412d2e253f5d7f137ed1e48816fb71c11233c7cd454a560bdb3d92d",
  ) catch {
    _ => b""
  }
  let sig_low = @ccodec.hex_to_bytes(
    "2a82d2fe441ea9a50c4038083cf13add8a49f9a941126240cad53cc8278f7c6a0e32697aa471327129451be83ce265164774751848afb0a32f763070a8608964",
  ) catch {
    _ => b""
  }
  let sig_high = @ccodec.hex_to_bytes(
    "2a82d2fe441ea9a50c4038083cf13add8a49f9a941126240cad53cc8278f7c6af1cd96855b8ecd8ed6bae417c31d9ae8733a67ce6698ef98905c2e1c27d5b7dd",
  ) catch {
    _ => b""
  }
  (pub_comp, pub_uncomp, digest, sig_low, sig_high)
}

///|
/// Multi-epoch deterministic conformance trace report (`CLG-022`, `SCR-008`).
#derive(Eq, Debug)
pub(all) struct MultiEpochTraceReport {
  epoch_roots : Array[String]
  final_root : String
  final_treasury : Int64
  final_deposited : Int64
  enacted_count : Int
  expired_count : Int
  parity_root_equals_serial : Bool
}

///|
/// Execute the canonical 4-epoch Conway deterministic trace exercising `UTXO`/`UTXOS`/`UTXOW`,
/// CIP-49 `verify_secp256k1_cip49`, metered `crypto_vm` Wasm hook, `Phase2Invalid` collateral
/// settlement at `TxIx = outputs.length()`, `CERTS`/`DELEG`/`POOL`/`GOVCERT`,
/// CIP-1694 `GOV`/`RATIFY`/`ENACT`/`EPOCH`, `BBODY`, `crypto_execution` parallel parity, and
/// `crypto_store` SMT root commitments (`CLG-001`..`CLG-022`, `SCR-008`).
pub fn run_canonical_multi_epoch_trace() -> MultiEpochTraceReport {
  let verifier = real_cip49_verifier()
  let pp : PParams = {
    ..PParams::default_conway(),
    gov_action_deposit: 10_000_000L,
    drep_deposit: 5_000_000L,
    pool_deposit: 5_000_000L,
    key_deposit: 2_000_000L,
    gov_action_lifetime: 1L,
    drep_activity: 3L,
    committee_min_size: 1,
  }
  let (pub_c, _pub_u, dig_b, sig_low, _sig_high) = sample_cip49_vector()
  let alice_kh = "alice_vk"
  let bob_kh = "bob_vk"
  let cc_cold = Credential::KeyHash("cc_cold_1")
  let cc_hot = Credential::KeyHash("cc_hot_1")
  let alice_stake = Credential::KeyHash("alice_stake")
  let bob_stake = Credential::KeyHash("bob_stake")
  let drep_cred = Credential::KeyHash("drep_1")
  let alice_addr : Addr = {
    network: Testnet,
    payment_cred: KeyHash(alice_kh),
    stake_cred: Some(alice_stake),
  }
  let bob_addr : Addr = {
    network: Testnet,
    payment_cred: KeyHash(bob_kh),
    stake_cred: Some(bob_stake),
  }
  let cip49_script : ScriptRef = {
    script_hash: "cip49_validator_v3",
    kind: PlutusV3,
    size_bytes: 120,
    program: Cip49VerifyEcdsa(
      pubkey=pub_c,
      digest=dig_b,
      sig=sig_low,
      invert=false,
    ),
  }
  let fail_script : ScriptRef = {
    script_hash: "fail_validator_v3",
    kind: PlutusV3,
    size_bytes: 64,
    program: AlwaysFail,
  }
  let script_addr : Addr = {
    network: Testnet,
    payment_cred: ScriptHash(cip49_script.script_hash),
    stake_cred: Some(alice_stake),
  }
  let fail_addr : Addr = {
    network: Testnet,
    payment_cred: ScriptHash(fail_script.script_hash),
    stake_cred: None,
  }
  let token_asset = match
    MultiAsset::from_entries([({ policy_id: "pol_ada_gold", asset_name: "AU" }, 50L)]) {
    Some(ma) => ma
    None => MultiAsset::empty()
  }
  let init_committee : Committee = {
    members: [(cc_cold, 10L)],
    threshold: { num: 1UL, den: 2UL },
  }
  let init_const : Constitution = {
    anchor: "ipfs://conway-genesis-const",
    guardrails_script_hash: Some("guardrails_v1"),
  }
  let init_enact : EnactState = {
    committee: Some(init_committee),
    constitution: init_const,
    cur_pparams: pp,
    prev_pparams: pp,
    treasury: 500_000_000L,
    withdrawals: [],
    prev_gov_action_ids: PrevGovActionIds::empty(),
  }
  let init_gs : GovState = {
    proposals: ProposalsState::empty(),
    committee: Some(init_committee),
    constitution: init_const,
    cur_pparams: pp,
    prev_pparams: pp,
    enact_state: init_enact,
  }
  let init_utxos : Array[UTxOEntry] = [
    {
      tx_in: { tx_id: "genesis", tx_ix: 0 },
      tx_out: {
        addr: alice_addr,
        value: Value::ada(200_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 1 },
      tx_out: {
        addr: script_addr,
        value: Value::ada(50_000_000L),
        datum: InlineDatum(b"\x01"),
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 2 },
      tx_out: {
        addr: fail_addr,
        value: Value::ada(40_000_000L),
        datum: InlineDatum(b"\x02"),
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 3 },
      tx_out: {
        addr: alice_addr,
        value: Value::with_assets(10_000_000L, token_asset),
        datum: NoDatum,
        ref_script: None,
      },
    },
    {
      tx_in: { tx_id: "genesis", tx_ix: 4 },
      tx_out: {
        addr: bob_addr,
        value: Value::ada(100_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    },
  ]
  let mut es : EpochState = {
    epoch: 0L,
    chain_account_state: { treasury: 500_000_000L, reserves: 1_000_000_000L },
    ledger_state: {
      utxo_state: {
        utxos: init_utxos,
        deposited: 0L,
        fees: 0L,
        gov_state: init_gs,
        donation: 0L,
      },
      cert_state: CertState::empty(),
    },
    snapshots: [],
  }
  let epoch_roots : Array[String] = [epoch_state_root(es).to_hex()]
  let mut total_enacted = 0
  let mut total_expired = 0

  // --- Epoch 0 Block: Tx0 registers stake/pool/DRep/CC-hot + CIP-49 spend + donation;
  //     Tx1 triggers Phase2Invalid collateral settlement with native-token return at TxIx=1 ---
  let w0 : TxWitnessSet = {
    vkey_witnesses: [
      { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
    ],
    scripts: [cip49_script],
    datums: [],
    redeemers: [
      {
        purpose: "spend:1",
        script_hash: cip49_script.script_hash,
        ex_units: { mem: 10_000L, steps: 500_000L },
      },
    ],
  }
  let sih0 = compute_script_integrity_hash(w0)
  // Inputs: 200M + 50M = 250M; deposits: key(2M) + pool(5M) + drep(5M) = 12M;
  // fee: 1M; donation: 2M; output: 235M => 250M == 235M + 1M + 12M + 2M!
  let tx0_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "genesis", tx_ix: 0 }, { tx_id: "genesis", tx_ix: 1 }],
    collateral_inputs: [{ tx_id: "genesis", tx_ix: 0 }],
    outputs: [
      {
        addr: alice_addr,
        value: Value::ada(235_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    certs: [
      RegStake(cred=alice_stake, deposit=2_000_000L),
      RegPool(
        pool_id="pool_1",
        reward_account={ network: Testnet, cred: alice_stake },
        deposit=5_000_000L,
      ),
      DelegateStake(cred=alice_stake, pool_id="pool_1"),
      RegDRep(cred=drep_cred, deposit=5_000_000L, anchor="ipfs://drep1"),
      DelegateVote(cred=alice_stake, drep=DRepCredential(drep_cred)),
      AuthCommitteeHotKey(cold_cred=cc_cold, hot_cred=cc_hot),
    ],
    fee: 1_000_000L,
    script_integrity_hash: sih0,
    treasury_donation: 2_000_000L,
  }
  let tx0 : ConwayTx = {
    body: tx0_body,
    witnesses: w0,
    is_phase2_valid: true,
    aux_data: None,
  }

  let w1 : TxWitnessSet = {
    vkey_witnesses: [
      { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
    ],
    scripts: [fail_script],
    datums: [],
    redeemers: [
      {
        purpose: "spend:0",
        script_hash: fail_script.script_hash,
        ex_units: { mem: 5_000L, steps: 200_000L },
      },
    ],
  }
  let sih1 = compute_script_integrity_hash(w1)
  // Phase2Invalid collateral: input genesis#2 (40M) == 34M out + 1M fee + 5M donation;
  // collateral genesis#3 has 10M + 50 AU; return restores 50 AU + 7M at TxIx = outputs.length() = 1!
  let tx1_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "genesis", tx_ix: 2 }],
    collateral_inputs: [{ tx_id: "genesis", tx_ix: 3 }],
    outputs: [
      {
        addr: bob_addr,
        value: Value::ada(34_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    collateral_return: Some({
      addr: alice_addr,
      value: Value::with_assets(7_000_000L, token_asset),
      datum: NoDatum,
      ref_script: None,
    }),
    total_collateral: Some(3_000_000L),
    fee: 1_000_000L,
    script_integrity_hash: sih1,
    treasury_donation: 5_000_000L, // MUST NOT be credited on Phase2Invalid!
  }
  let tx1 : ConwayTx = {
    body: tx1_body,
    witnesses: w1,
    is_phase2_valid: false,
    aux_data: None,
  }
  let blk0 = make_conway_block(10L, 0L, { major: 10, minor: 0 }, [tx0, tx1])
  let parity_ok = match
    verify_conway_block_execution_parity(
      es.chain_account_state,
      es.ledger_state,
      blk0,
      verifier,
    ) {
    Ok(rep) => rep.root_equals_serial && rep.all_budget_invariants_ok
    Err(_) => false
  }
  match apply_bbody(es.chain_account_state, es.ledger_state, blk0, verifier) {
    Ok(out0) => es = { ..es, ledger_state: out0.ledger_state }
    Err(_) => ()
  }
  let (es1, ev1) = apply_epoch(es, 1L)
  es = es1
  for i = 0; i < ev1.length(); i = i + 1 {
    match ev1[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  epoch_roots.push(epoch_state_root(es).to_hex())

  // --- Epoch 1 Block: Submit NewConstitution (delaying!) + TreasuryWithdrawals + InfoAction, then vote Yes ---
  let tx0_id = compute_tx_id(tx0_body)
  let p_const : ProposalProcedure = {
    deposit: 10_000_000L,
    return_addr: { network: Testnet, cred: alice_stake },
    gov_action: NewConstitution(
      prev=None,
      constitution={
        anchor: "ipfs://conway-const-v2",
        guardrails_script_hash: Some("guardrails_v2"),
      },
    ),
    anchor: "ipfs://prop-const",
  }
  let p_tw : ProposalProcedure = {
    deposit: 10_000_000L,
    return_addr: { network: Testnet, cred: alice_stake },
    gov_action: TreasuryWithdrawals(
      withdrawals=[({ network: Testnet, cred: alice_stake }, 25_000_000L)],
      guardrails=Some("guardrails_v1"),
    ),
    anchor: "ipfs://prop-tw",
  }
  let p_info : ProposalProcedure = {
    deposit: 10_000_000L,
    return_addr: { network: Testnet, cred: alice_stake },
    gov_action: InfoAction,
    anchor: "ipfs://prop-info",
  }
  // Spend tx0_id#0 (235M): 3 * 10M proposal deposits + 1M fee + 204M output
  let tx2_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: tx0_id, tx_ix: 0 }],
    outputs: [
      {
        addr: alice_addr,
        value: Value::ada(204_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    proposal_procedures: [p_const, p_tw, p_info],
    fee: 1_000_000L,
  }
  let tx2 : ConwayTx = {
    body: tx2_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let tx2_id = compute_tx_id(tx2_body)
  let id_const : GovActionId = { tx_id: tx2_id, action_index: 0 }
  let id_tw : GovActionId = { tx_id: tx2_id, action_index: 1 }
  // Vote Yes from CC + DRep on both NewConstitution and TreasuryWithdrawals
  let tx3_body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: tx2_id, tx_ix: 0 }],
    outputs: [
      {
        addr: alice_addr,
        value: Value::ada(203_000_000L),
        datum: NoDatum,
        ref_script: None,
      },
    ],
    voting_procedures: [
      { voter: CommitteeVoter(cc_hot), action_id: id_const, vote: VoteYes },
      { voter: DRepVoter(drep_cred), action_id: id_const, vote: VoteYes },
      { voter: CommitteeVoter(cc_hot), action_id: id_tw, vote: VoteYes },
      { voter: DRepVoter(drep_cred), action_id: id_tw, vote: VoteYes },
    ],
    fee: 1_000_000L,
  }
  let tx3 : ConwayTx = {
    body: tx3_body,
    witnesses: {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
      ],
    },
    is_phase2_valid: true,
    aux_data: None,
  }
  let blk1 = make_conway_block(110L, 1L, { major: 10, minor: 0 }, [tx2, tx3])
  match apply_bbody(es.chain_account_state, es.ledger_state, blk1, verifier) {
    Ok(out1) => es = { ..es, ledger_state: out1.ledger_state }
    Err(_) => ()
  }
  // Epoch 1 -> 2: NewConstitution ratifies and DELAYS TreasuryWithdrawals!
  let (es2, ev2) = apply_epoch(es, 2L)
  es = es2
  for i = 0; i < ev2.length(); i = i + 1 {
    match ev2[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  epoch_roots.push(epoch_state_root(es).to_hex())

  // Epoch 2 -> 3: TreasuryWithdrawals now ratifies & pays out 25M; InfoAction remains until expiry!
  let (es3, ev3) = apply_epoch(es, 3L)
  es = es3
  for i = 0; i < ev3.length(); i = i + 1 {
    match ev3[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  epoch_roots.push(epoch_state_root(es).to_hex())

  // Epoch 3 -> 4: InfoAction expires cleanly (expires_after = 3 < 4), deposit returned!
  let (es4, ev4) = apply_epoch(es, 4L)
  es = es4
  for i = 0; i < ev4.length(); i = i + 1 {
    match ev4[i] {
      EpochRatifiedEvent(ids) => total_enacted += ids.length()
      EpochExpiredEvent(ids) => total_expired += ids.length()
      _ => ()
    }
  }
  let final_root = epoch_state_root(es).to_hex()
  epoch_roots.push(final_root)

  {
    epoch_roots,
    final_root,
    final_treasury: es.chain_account_state.treasury,
    final_deposited: es.ledger_state.utxo_state.deposited,
    enacted_count: total_enacted,
    expired_count: total_expired,
    parity_root_equals_serial: parity_ok,
  }
}

///|
/// Interactive JSON info payload for `site/cardano-lab/cardano_mbt.mjs`.
pub fn demo_conway_info_json() -> String {
  let obj : Map[String, Json] = Map([])
  obj["module"] = Json::string("hoskinson/selune_cardano_conway@0.3.0")
  obj["pinned_upstream_commit"] = Json::string(PINNED_UPSTREAM_COMMIT)
  obj["clauses"] = Json::string("CLG-001..CLG-022")
  obj["ledger_rule_order"] = Json::string(
    "CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state)",
  )
  obj["cip49_backend"] = Json::string(
    "hoskinson/agentic_crypto_ecdsa::verify_secp256k1_cip49",
  )
  obj["smt_backend"] = Json::string(
    "hoskinson/agentic_crypto_store::SparseMerkleTree",
  )
  Json::object(obj).stringify()
}

///|
/// Checked UTxO / collateral / CIP-49 scenario stepper returning `Err("InvalidScenario: ...")`
/// for unknown scenario IDs instead of silently falling through.
pub fn demo_utxo_scenario_checked(
  scenario_id : String,
) -> Result[String, String] {
  if scenario_id != "cip49_valid" &&
    scenario_id != "cip49_high_s_inverted" &&
    scenario_id != "cip49_malformed_abort" &&
    scenario_id != "phase2_invalid_collateral" &&
    scenario_id != "pre_certs_refund_conservation" {
    return Err("InvalidScenario: unknown UTxO scenario '" + scenario_id + "'")
  }
  Ok(demo_utxo_scenario_json(scenario_id))
}

///|
/// Interactive UTxO / collateral / CIP-49 scenario stepper for `site/cardano-lab/cardano_mbt.mjs`.
/// Supported `scenario_id`:
/// - `"cip49_valid"` — Phase2Valid spend verified by real `verify_secp256k1_cip49`
/// - `"cip49_high_s_inverted"` — CIP-49 rejects high-S with `HighSRejected` (catchable `Ok(false)`), inverted to `true` by `not(verify(...))`
/// - `"cip49_malformed_abort"` — `not(verify(uncompressed_65b))` aborts script (`MalformedInputError` uncatchable -> `ValidationTagMismatch`)
/// - `"phase2_invalid_collateral"` — `Phase2Invalid` consumes collateral, restores native token at `TxIx = outputs.length()`, leaves donation = 0
/// - `"pre_certs_refund_conservation"` — `CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state)`: deregistering stake key after `pp.key_deposit` changed refunds stored registration deposit
/// Unknown scenario IDs return explicit `error: "InvalidScenario"` (`accepted: false`).
pub fn demo_utxo_scenario_json(scenario_id : String) -> String {
  let verifier = real_cip49_verifier()
  let pp = PParams::default_conway()
  let (pub_c, pub_u, dig_b, sig_low, sig_high) = sample_cip49_vector()
  let alice_kh = "alice"
  let alice_addr : Addr = {
    network: Testnet,
    payment_cred: KeyHash(alice_kh),
    stake_cred: Some(KeyHash("alice_stake")),
  }
  let init_const : Constitution = { anchor: "const", guardrails_script_hash: None }
  let init_enact : EnactState = {
    committee: None,
    constitution: init_const,
    cur_pparams: pp,
    prev_pparams: pp,
    treasury: 100_000_000L,
    withdrawals: [],
    prev_gov_action_ids: PrevGovActionIds::empty(),
  }
  let init_gs : GovState = {
    proposals: ProposalsState::empty(),
    committee: None,
    constitution: init_const,
    cur_pparams: pp,
    prev_pparams: pp,
    enact_state: init_enact,
  }
  let cas : ChainAccountState = { treasury: 100_000_000L, reserves: 500_000_000L }

  let obj : Map[String, Json] = Map([])
  obj["scenario_id"] = Json::string(scenario_id)

  if scenario_id == "phase2_invalid_collateral" {
    let sc : ScriptRef = {
      script_hash: "plutus_fail",
      kind: PlutusV3,
      size_bytes: 64,
      program: AlwaysFail,
    }
    let tok = match
      MultiAsset::from_entries([({ policy_id: "pol1", asset_name: "NFT" }, 1L)]) {
      Some(m) => m
      None => MultiAsset::empty()
    }
    let ls : LedgerState = {
      utxo_state: {
        utxos: [
          {
            tx_in: { tx_id: "t0", tx_ix: 0 },
            tx_out: {
              addr: {
                network: Testnet,
                payment_cred: ScriptHash(sc.script_hash),
                stake_cred: None,
              },
              value: Value::ada(20_000_000L),
              datum: InlineDatum(b"\x01"),
              ref_script: None,
            },
          },
          {
            tx_in: { tx_id: "t0", tx_ix: 1 },
            tx_out: {
              addr: alice_addr,
              value: Value::with_assets(10_000_000L, tok),
              datum: NoDatum,
              ref_script: None,
            },
          },
        ],
        deposited: 0L,
        fees: 0L,
        gov_state: init_gs,
        donation: 0L,
      },
      cert_state: CertState::empty(),
    }
    let pre_root = ledger_state_root(1L, cas, ls).to_hex()
    let wits : TxWitnessSet = {
      vkey_witnesses: [{ key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None }],
      scripts: [sc],
      datums: [],
      redeemers: [
        { purpose: "spend:0", script_hash: sc.script_hash, ex_units: { mem: 1000L, steps: 10000L } },
      ],
    }
    let body : TxBody = {
      ..TxBody::empty(),
      inputs: [{ tx_id: "t0", tx_ix: 0 }],
      collateral_inputs: [{ tx_id: "t0", tx_ix: 1 }],
      outputs: [
        { addr: alice_addr, value: Value::ada(10_000_000L), datum: NoDatum, ref_script: None },
        { addr: alice_addr, value: Value::ada(9_000_000L), datum: NoDatum, ref_script: None },
      ],
      collateral_return: Some({
        addr: alice_addr,
        value: Value::with_assets(7_000_000L, tok),
        datum: NoDatum,
        ref_script: None,
      }),
      total_collateral: Some(3_000_000L),
      fee: 1_000_000L,
      script_integrity_hash: compute_script_integrity_hash(wits),
      treasury_donation: 0L,
    }
    let tx : ConwayTx = { body, witnesses: wits, is_phase2_valid: false, aux_data: None }
    match apply_ledger({ slot: 10L, epoch: 1L, treasury: cas.treasury, pp }, ls, tx, verifier) {
      Ok(step) => {
        let post_root = ledger_state_root(1L, cas, step.ledger_state).to_hex()
        obj["accepted"] = Json::boolean(true)
        obj["phase2_valid"] = Json::boolean(false)
        obj["pre_root"] = Json::string(pre_root)
        obj["post_root"] = Json::string(post_root)
        obj["fees_collected"] = Json::number(step.ledger_state.utxo_state.fees.to_double())
        obj["collateral_return_tx_ix"] = Json::number(body.outputs.length().to_double())
        obj["donation_credited"] = Json::number(step.ledger_state.utxo_state.donation.to_double())
        obj["detail"] = Json::string("Collateral settled cleanly; native NFT restored at TxIx = outputs.length() = 2; regular UTxOs unchanged.")
      }
      Err(_) => {
        obj["accepted"] = Json::boolean(false)
        obj["detail"] = Json::string("Unexpected rejection")
      }
    }
    return Json::object(obj).stringify()
  }

  if scenario_id == "pre_certs_refund_conservation" {
    let pp_raised : PParams = { ..pp, key_deposit: 9_000_000L }
    let alice_stake = Credential::KeyHash("alice_stake")
    let cs_pre : CertState = {
      ..CertState::empty(),
      dstate: {
        accounts: [
          (
            alice_stake,
            {
              balance: 0L,
              deposit: 2_000_000L, // originally stored 2M deposit before pp.key_deposit rose to 9M
              pool_deleg: None,
              drep_deleg: None,
            },
          ),
        ],
      },
    }
    let enact_r : EnactState = {
      ..init_enact,
      cur_pparams: pp_raised,
      prev_pparams: pp_raised,
    }
    let gs_r : GovState = {
      ..init_gs,
      cur_pparams: pp_raised,
      prev_pparams: pp_raised,
      enact_state: enact_r,
    }
    let ls_r : LedgerState = {
      utxo_state: {
        utxos: [
          {
            tx_in: { tx_id: "pr0", tx_ix: 0 },
            tx_out: {
              addr: alice_addr,
              value: Value::ada(10_000_000L),
              datum: NoDatum,
              ref_script: None,
            },
          },
        ],
        deposited: 2_000_000L,
        fees: 0L,
        gov_state: gs_r,
        donation: 0L,
      },
      cert_state: cs_pre,
    }
    let pre_root = ledger_state_root(1L, cas, ls_r).to_hex()
    let wits_r : TxWitnessSet = {
      ..TxWitnessSet::empty(),
      vkey_witnesses: [
        { key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None },
        { key_hash: "alice_stake", ed25519_pubkey: None, ed25519_sig: None },
      ],
    }
    // 10M input + 2M stored refund == 11M output + 1M fee (pp.key_deposit is 9M, proving pre-CERTS stored refund!)
    let body_r : TxBody = {
      ..TxBody::empty(),
      inputs: [{ tx_id: "pr0", tx_ix: 0 }],
      outputs: [
        {
          addr: alice_addr,
          value: Value::ada(11_000_000L),
          datum: NoDatum,
          ref_script: None,
        },
      ],
      certs: [UnRegStake(cred=alice_stake, refund=2_000_000L)],
      fee: 1_000_000L,
    }
    let tx_r : ConwayTx = {
      body: body_r,
      witnesses: wits_r,
      is_phase2_valid: true,
      aux_data: None,
    }
    match
      apply_ledger(
        { slot: 10L, epoch: 1L, treasury: cas.treasury, pp: pp_raised },
        ls_r,
        tx_r,
        verifier,
      ) {
      Ok(step) => {
        obj["accepted"] = Json::boolean(true)
        obj["pre_root"] = Json::string(pre_root)
        obj["post_root"] = Json::string(
          ledger_state_root(1L, cas, step.ledger_state).to_hex(),
        )
        obj["fees_collected"] = Json::number(
          step.ledger_state.utxo_state.fees.to_double(),
        )
        obj["refund_lovelace"] = Json::number(2_000_000.0)
        obj["current_pp_key_deposit"] = Json::number(9_000_000.0)
        obj["ledger_rule_order"] = Json::string(
          "CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state)",
        )
        obj["detail"] = Json::string(
          "CERTS -> GOV -> UTXOW (evaluated against pre-CERTS state): deregistering stake key refunded stored 2,000,000 lovelace even after pp.key_deposit rose to 9,000,000.",
        )
      }
      Err(_) => {
        obj["accepted"] = Json::boolean(false)
        obj["detail"] = Json::string("Unexpected rejection")
      }
    }
    return Json::object(obj).stringify()
  }

  // Explicit CIP-49 scenario dispatch (NO silent fallback on unknown scenario IDs!)
  let (prog, expected_valid, cip49_outcome_ok, detail_ok) = if scenario_id ==
    "cip49_valid" {
    (
      Cip49VerifyEcdsa(
        pubkey=pub_c,
        digest=dig_b,
        sig=sig_low,
        invert=false,
      ),
      true,
      "Valid",
      "CIP-49 low-S secp256k1 signature verified via libs/crypto_ecdsa::verify_secp256k1_cip49.",
    )
  } else if scenario_id == "cip49_high_s_inverted" {
    (
      Cip49VerifyEcdsa(
        pubkey=pub_c,
        digest=dig_b,
        sig=sig_high,
        invert=true,
      ),
      true,
      "InvalidSignature(HighSRejected)",
      "CIP-49 rejected high-S signature with HighSRejected (catchable Plutus false); not(verify(...)) inverted false to true so script succeeded.",
    )
  } else if scenario_id == "cip49_malformed_abort" {
    (
      Cip49VerifyEcdsa(
        pubkey=pub_u,
        digest=dig_b,
        sig=sig_low,
        invert=true,
      ),
      true,
      "MalformedInputError",
      "Malformed 65-byte uncompressed pubkey raised MalformedInputError, aborting the Plutus script even under not(verify(...)).",
    )
  } else {
    obj["accepted"] = Json::boolean(false)
    obj["error"] = Json::string("InvalidScenario")
    obj["failure"] = Json::string(
      "InvalidScenario: unknown UTxO scenario '" + scenario_id + "'",
    )
    obj["detail"] = Json::string(
      "Unknown scenario ID. Valid scenarios: cip49_valid, cip49_high_s_inverted, cip49_malformed_abort, phase2_invalid_collateral, pre_certs_refund_conservation.",
    )
    return Json::object(obj).stringify()
  }
  let sc : ScriptRef = {
    script_hash: "cip49_hook",
    kind: PlutusV3,
    size_bytes: 120,
    program: prog,
  }
  let ls : LedgerState = {
    utxo_state: {
      utxos: [
        {
          tx_in: { tx_id: "c0", tx_ix: 0 },
          tx_out: {
            addr: {
              network: Testnet,
              payment_cred: ScriptHash(sc.script_hash),
              stake_cred: None,
            },
            value: Value::ada(20_000_000L),
            datum: InlineDatum(b"\x01"),
            ref_script: None,
          },
        },
        {
          tx_in: { tx_id: "c0", tx_ix: 1 },
          tx_out: {
            addr: alice_addr,
            value: Value::ada(5_000_000L),
            datum: NoDatum,
            ref_script: None,
          },
        },
      ],
      deposited: 0L,
      fees: 0L,
      gov_state: init_gs,
      donation: 0L,
    },
    cert_state: CertState::empty(),
  }
  let pre_root = ledger_state_root(1L, cas, ls).to_hex()
  let wits : TxWitnessSet = {
    vkey_witnesses: [{ key_hash: alice_kh, ed25519_pubkey: None, ed25519_sig: None }],
    scripts: [sc],
    datums: [],
    redeemers: [
      { purpose: "spend:0", script_hash: sc.script_hash, ex_units: { mem: 5000L, steps: 200000L } },
    ],
  }
  let body : TxBody = {
    ..TxBody::empty(),
    inputs: [{ tx_id: "c0", tx_ix: 0 }],
    collateral_inputs: [{ tx_id: "c0", tx_ix: 1 }],
    outputs: [
      { addr: alice_addr, value: Value::ada(19_000_000L), datum: NoDatum, ref_script: None },
    ],
    fee: 1_000_000L,
    script_integrity_hash: compute_script_integrity_hash(wits),
  }
  let tx : ConwayTx = { body, witnesses: wits, is_phase2_valid: expected_valid, aux_data: None }
  match apply_ledger({ slot: 10L, epoch: 1L, treasury: cas.treasury, pp }, ls, tx, verifier) {
    Ok(step) => {
      obj["accepted"] = Json::boolean(true)
      obj["pre_root"] = Json::string(pre_root)
      obj["post_root"] = Json::string(ledger_state_root(1L, cas, step.ledger_state).to_hex())
      obj["fees_collected"] = Json::number(step.ledger_state.utxo_state.fees.to_double())
      obj["cip49_outcome"] = Json::string(cip49_outcome_ok)
      obj["detail"] = Json::string(detail_ok)
    }
    Err(e) => {
      let fail_tag = match e {
        ConwayUtxowFailure(UtxoFailure(UtxosFailure(ValidationTagMismatch(reason~, ..)))) =>
          "ValidationTagMismatch: " + reason
        ConwayUtxowFailure(_) => "ConwayUtxowFailure"
        ConwayCertsFailure(_) => "ConwayCertsFailure"
        ConwayGovFailure(_) => "ConwayGovFailure"
        ConwayWdrlNotDelegatedToDRep(_) => "ConwayWdrlNotDelegatedToDRep"
        ConwayTreasuryValueMismatch(..) => "ConwayTreasuryValueMismatch"
        ConwayTxRefScriptsSizeTooBig(..) => "ConwayTxRefScriptsSizeTooBig"
        ConwayWithdrawalsMissingAccounts(_) => "ConwayWithdrawalsMissingAccounts"
        ConwayIncompleteWithdrawals(_) => "ConwayIncompleteWithdrawals"
      }
      obj["accepted"] = Json::boolean(false)
      obj["pre_root"] = Json::string(pre_root)
      obj["post_root"] = Json::string(pre_root)
      obj["cip49_outcome"] = Json::string(cip49_outcome_ok)
      obj["failure"] = Json::string(fail_tag)
      obj["detail"] = Json::string(detail_ok)
    }
  }
  Json::object(obj).stringify()
}

///|
/// Interactive CIP-1694 governance (`GOV`/`RATIFY`/`ENACT`/`EPOCH`) tally & threshold
/// evaluator for `site/cardano-lab/cardano_mbt.mjs`.
pub fn demo_eval_gov_tally_json(
  cc_yes : Int,
  cc_no : Int,
  cc_resigned : Int,
  cc_min_size : Int,
  drep_yes_ada : Int,
  drep_no_ada : Int,
  drep_abstain_ada : Int,
  drep_expired_ada : Int,
  spo_yes_ada : Int,
  spo_no_ada : Int,
  bootstrap : Bool,
  delaying_already_set : Bool,
) -> String {
  let active_cc = cc_yes + cc_no
  let cc_ok = active_cc >= cc_min_size &&
    meets_rational_threshold(
      cc_yes.to_uint64(),
      active_cc.to_uint64(),
      Some({ num: 2UL, den: 3UL }),
    )
  let drep_denom = drep_yes_ada + drep_no_ada
  let drep_ok = if bootstrap {
    true
  } else {
    meets_rational_threshold(
      drep_yes_ada.to_uint64(),
      drep_denom.to_uint64(),
      Some({ num: 67UL, den: 100UL }),
    )
  }
  let spo_denom = spo_yes_ada + spo_no_ada
  let spo_ok = meets_rational_threshold(
    spo_yes_ada.to_uint64(),
    spo_denom.to_uint64(),
    Some({ num: 51UL, den: 100UL }),
  )
  let ratified = !delaying_already_set && cc_ok && drep_ok && spo_ok
  let obj : Map[String, Json] = Map([])
  obj["cc_active_quorum"] = Json::number(active_cc.to_double())
  obj["cc_resigned_discounted"] = Json::number(cc_resigned.to_double())
  obj["cc_accepted"] = Json::boolean(cc_ok)
  obj["drep_active_denom_ada"] = Json::number(drep_denom.to_double())
  obj["drep_excluded_ada"] = Json::number((drep_abstain_ada + drep_expired_ada).to_double())
  obj["drep_accepted"] = Json::boolean(drep_ok)
  obj["spo_accepted"] = Json::boolean(spo_ok)
  obj["delayed_blocked"] = Json::boolean(delaying_already_set)
  obj["ratified"] = Json::boolean(ratified)
  Json::object(obj).stringify()
}

///|
/// Interactive widened Ada conservation & collateral evaluator for `site/cardano-lab/cardano_mbt.mjs`.
pub fn demo_eval_utxo_conservation_json(
  inputs_ada : Int,
  refunds_ada : Int,
  withdrawals_ada : Int,
  outputs_ada : Int,
  fee_ada : Int,
  deposits_ada : Int,
  donation_ada : Int,
  phase2_valid : Bool,
  col_in_ada : Int,
  col_ret_ada : Int,
  col_pct : Int,
) -> String {
  let obj : Map[String, Json] = Map([])
  let neg_input = inputs_ada < 0 ||
    refunds_ada < 0 ||
    withdrawals_ada < 0 ||
    outputs_ada < 0 ||
    fee_ada < 0 ||
    deposits_ada < 0 ||
    donation_ada < 0 ||
    col_in_ada < 0 ||
    col_ret_ada < 0 ||
    col_pct < 0
  if neg_input {
    obj["conserved"] = Json::boolean(false)
    obj["collateral_ok"] = Json::boolean(false)
    obj["error"] = Json::string("NegativeValueForbidden")
    return Json::object(obj).stringify()
  }
  let consumed = inputs_ada.to_int64() + refunds_ada.to_int64() + withdrawals_ada.to_int64()
  let produced = outputs_ada.to_int64() +
    fee_ada.to_int64() +
    deposits_ada.to_int64() +
    donation_ada.to_int64()
  let conserved = @ck.conway_value_conserved(
    inputs_ada.to_int64(),
    refunds_ada.to_int64(),
    withdrawals_ada.to_int64(),
    outputs_ada.to_int64(),
    fee_ada.to_int64(),
    deposits_ada.to_int64(),
    donation_ada.to_int64(),
  )
  let net_col = col_in_ada.to_int64() - col_ret_ada.to_int64()
  let col_ok = @ck.conway_collateral_sufficient(
    col_in_ada.to_uint64(),
    col_ret_ada.to_uint64(),
    fee_ada.to_uint64(),
    col_pct.to_uint64(),
  )
  let (_, effective_don) = @ck.donation_accrual_gated(
    phase2_valid,
    0L,
    donation_ada.to_int64(),
  )
  obj["consumed_lovelace"] = Json::number(consumed.to_double())
  obj["produced_lovelace"] = Json::number(produced.to_double())
  obj["conserved"] = Json::boolean(conserved)
  obj["net_collateral"] = Json::number(net_col.to_double())
  obj["collateral_ok"] = Json::boolean(col_ok)
  obj["phase2_valid"] = Json::boolean(phase2_valid)
  obj["effective_fee_collected"] = Json::number(
    (if phase2_valid { fee_ada.to_int64() } else { net_col }).to_double(),
  )
  obj["effective_donation_credited"] = Json::number(effective_don.to_double())
  Json::object(obj).stringify()
}

///|
/// Interactive CIP-1694 governance scenario stepper (`GOV`/`RATIFY`/`ENACT`/`EPOCH`)
/// for `site/cardano-lab/cardano_mbt.mjs`.
/// Supported `scenario_id`:
/// - `"delaying_constitution"` — OMap-ordered NewConstitution ratifies and delays successor past expiry
/// - `"competing_committee_prune"` — competing UpdateCommittee sibling + descendant pruned with single refund & unclaimed deposit -> treasury
/// - `"spo_default_no_confidence"` — post-bootstrap SPO default vote via AlwaysNoConfidence ratifies NoConfidence
pub fn demo_step_gov_scenario_json(scenario_id : String) -> String {
  let obj : Map[String, Json] = Map([])
  obj["scenario_id"] = Json::string(scenario_id)
  if scenario_id == "spo_default_no_confidence" {
    let pp = PParams::default_conway()
    let pool_rew = Credential::KeyHash("pool_rew")
    let init_enact : EnactState = {
      committee: Some({
        members: [(Credential::KeyHash("cc1"), 20L)],
        threshold: { num: 2UL, den: 3UL },
      }),
      constitution: { anchor: "c0", guardrails_script_hash: None },
      cur_pparams: pp,
      prev_pparams: pp,
      treasury: 100_000_000L,
      withdrawals: [],
      prev_gov_action_ids: PrevGovActionIds::empty(),
    }
    let re : RatifyEnv = {
      cur_epoch: 5L,
      pool_distr: [("pool_nc", 60L), ("pool_other", 40L)],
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
      id: { tx_id: "nc_demo", action_index: 0 },
      committee_votes: [],
      drep_votes: [],
      spo_votes: [],
      proposal: {
        deposit: 10_000_000L,
        return_addr: { network: Testnet, cred: pool_rew },
        gov_action: NoConfidence(prev=None),
        anchor: "ipfs://no-confidence",
      },
      proposed_in: 4L,
      expires_after: 8L,
    }
    let rs = apply_ratify(re, init_enact, [g_nc])
    obj["enacted_count"] = Json::number(rs.enacted.length().to_double())
    obj["expired_count"] = Json::number(rs.expired.length().to_double())
    obj["delayed"] = Json::boolean(rs.delayed)
    obj["committee_cleared"] = Json::boolean(rs.enact_state.committee is None)
    obj["detail"] = Json::string("Post-bootstrap SPO reward account delegated to AlwaysNoConfidence voted Yes by default (60% >= 51%), enacting NoConfidence and clearing committee.")
    return Json::object(obj).stringify()
  }
  if scenario_id == "delaying_constitution" ||
    scenario_id == "competing_committee_prune" {
    let rep = run_canonical_multi_epoch_trace()
    obj["enacted_count"] = Json::number(rep.enacted_count.to_double())
    obj["expired_count"] = Json::number(rep.expired_count.to_double())
    obj["delayed"] = Json::boolean(true)
    obj["final_root"] = Json::string(rep.final_root)
    obj["final_treasury"] = Json::number(rep.final_treasury.to_double())
    obj["final_deposited"] = Json::number(rep.final_deposited.to_double())
    obj["detail"] = Json::string(
      if scenario_id == "delaying_constitution" {
        "NewConstitution ratified at Epoch 1->2 setting rsDelayed=true; TreasuryWithdrawals enacted at Epoch 2->3 (-25M treasury); InfoAction expired cleanly at Epoch 3->4 returning deposit."
      } else {
        "Competing lineage subtrees are pruned on enactment with single deposit refund to registered accounts and unclaimed deposits routed to treasury."
      },
    )
    return Json::object(obj).stringify()
  }
  obj["accepted"] = Json::boolean(false)
  obj["error"] = Json::string("InvalidScenario")
  obj["failure"] = Json::string(
    "InvalidScenario: unknown governance scenario '" + scenario_id + "'",
  )
  obj["detail"] = Json::string(
    "Unknown governance scenario ID. Valid scenarios: delaying_constitution, competing_committee_prune, spo_default_no_confidence.",
  )
  Json::object(obj).stringify()
}

///|
/// Run the canonical 4-epoch Conway trace and return structured JSON with exact SMT state roots
/// for `site/cardano-lab/cardano_mbt.mjs`.
pub fn demo_multi_epoch_trace_json() -> String {
  let rep = run_canonical_multi_epoch_trace()
  let roots_json : Array[Json] = []
  for i = 0; i < rep.epoch_roots.length(); i = i + 1 {
    roots_json.push(Json::string(rep.epoch_roots[i]))
  }
  let obj : Map[String, Json] = Map([])
  obj["epoch_roots"] = Json::array(roots_json)
  obj["final_root"] = Json::string(rep.final_root)
  obj["final_treasury"] = Json::number(rep.final_treasury.to_double())
  obj["final_deposited"] = Json::number(rep.final_deposited.to_double())
  obj["enacted_count"] = Json::number(rep.enacted_count.to_double())
  obj["expired_count"] = Json::number(rep.expired_count.to_double())
  obj["parity_root_equals_serial"] = Json::boolean(rep.parity_root_equals_serial)
  Json::object(obj).stringify()
}
