///|
/// Conway `LEDGER` state transition system (`Ledger.hs:383-457`, `CLG-019`).
///
/// Exact upstream evaluation order:
/// - On `Phase2Valid`: `validateTreasuryValue` -> `validateRefScriptSize` ->
///   withdrawal delegation (`!bootstrap`) & missing/incomplete withdrawal checks ->
///   `updateDormantDRepExpiries` -> `updateVotingDRepExpiries` -> `drainAccounts` ->
///   `CERTS` -> `GOV` -> `UTXOW` (receiving **pre-`CERTS` `cert_state`** so deregistration
///   deposit refunds are visible during `UTXO` value preservation!).
/// - On `Phase2Invalid`: skips `CERTS` and `GOV` completely and runs `UTXOW` for
///   deterministic collateral settlement.

///|
#derive(Eq, Debug)
pub(all) struct LedgerEnv {
  slot : Int64
  epoch : Int64
  treasury : Int64
  pp : PParams
}

///|
#derive(Eq, Debug)
pub(all) struct LedgerStepOutput {
  ledger_state : LedgerState
  tx_limits : BlockBodyLimits
  events : Array[ConwayEvent]
}

///|
/// Execute a single Conway transaction through `LEDGER` (`Ledger.hs:conwayLedgerTransitionTRC`).
pub fn apply_ledger(
  env : LedgerEnv,
  ls : LedgerState,
  tx : ConwayTx,
  verifier : EcdsaCip49Verifier,
) -> Result[LedgerStepOutput, ConwayLedgerPredFailure] {
  let pre_cert_state = ls.cert_state
  let utxo_state0 = ls.utxo_state
  let pp = env.pp
  let ref_scripts_size = collect_ref_scripts_size(utxo_state0.utxos, tx)

  let (utxo_state1, cert_state_after_certs) = if tx.is_phase2_valid {
    let body = tx.body

    // 1. validateTreasuryValue
    match body.current_treasury_value {
      Some(decl) =>
        if decl != env.treasury {
          return Err(
            ConwayTreasuryValueMismatch(declared=decl, actual=env.treasury),
          )
        }
      None => ()
    }

    // 2. validateRefScriptSize
    if ref_scripts_size > pp.max_ref_script_size_per_tx {
      return Err(
        ConwayTxRefScriptsSizeTooBig(
          actual=ref_scripts_size,
          max=pp.max_ref_script_size_per_tx,
        ),
      )
    }

    // 3. Withdrawal presence, completeness, and post-bootstrap DRep delegation
    // Evaluated against PRE-CERTS accounts so a tx can withdraw all rewards and
    // deregister the account in the same transaction!
    let missing_wdrl : Array[AccountAddr] = []
    let incomplete_wdrl : Array[(AccountAddr, Int64, Int64)] = []
    let undelegated_wdrl : Array[Credential] = []
    let bootstrap = is_bootstrap_phase(pp.protocol_version)
    for i = 0; i < body.withdrawals.length(); i = i + 1 {
      let (acct, amt) = body.withdrawals[i]
      match lookup_account(pre_cert_state.dstate, acct.cred) {
        None => missing_wdrl.push(acct)
        Some(acc) => {
          if !bootstrap && amt > 0L {
            match acct.cred {
              KeyHash(_) =>
                if acc.drep_deleg is None {
                  undelegated_wdrl.push(acct.cred)
                }
              ScriptHash(_) => ()
            }
          }
          if amt != acc.balance {
            incomplete_wdrl.push((acct, amt, acc.balance))
          }
        }
      }
    }
    if !bootstrap && undelegated_wdrl.length() > 0 {
      return Err(ConwayWdrlNotDelegatedToDRep(undelegated_wdrl))
    }
    if missing_wdrl.length() > 0 {
      return Err(ConwayWithdrawalsMissingAccounts(missing_wdrl))
    }
    if incomplete_wdrl.length() > 0 {
      return Err(ConwayIncompleteWithdrawals(incomplete_wdrl))
    }

    // 4. DRep expiry bumps (dormant + voting) and drain withdrawn reward balances
    let cs_dormant = update_dormant_drep_expiries(tx, pre_cert_state)
    let cs_voting = update_voting_drep_expiries(
      tx,
      env.epoch,
      pp.drep_activity,
      cs_dormant,
    )
    let cs_drained : CertState = {
      ..cs_voting,
      dstate: drain_accounts(body.withdrawals, cs_voting.dstate),
    }

    // 5. CERTS left-to-right fold
    let gov_state0 = utxo_state0.gov_state
    let certs_env : CertsEnv = {
      pp,
      cur_epoch: env.epoch,
      cur_committee: gov_state0.committee,
      committee_proposals: proposals_with_committee_purpose(gov_state0.proposals),
    }
    let cs_after = match apply_certs(certs_env, cs_drained, body.certs) {
      Ok(c) => c
      Err(e) => return Err(ConwayCertsFailure(e))
    }

    // 6. GOV (sees post-CERTS certState!)
    let gov_env : GovEnv = {
      tx_id: compute_tx_id(body),
      cur_epoch: env.epoch,
      pp,
      guardrails_script_hash: gov_state0.constitution.guardrails_script_hash,
      cert_state: cs_after,
      cur_committee: gov_state0.committee,
    }
    let props_after = match
      apply_gov(
        gov_env,
        gov_state0.proposals,
        body.voting_procedures,
        body.proposal_procedures,
      ) {
      Ok(p) => p
      Err(e) => return Err(ConwayGovFailure(e))
    }
    let us1 : UTxOState = {
      ..utxo_state0,
      gov_state: { ..gov_state0, proposals: props_after },
    }
    (us1, cs_after)
  } else {
    (utxo_state0, pre_cert_state)
  }

  // 7. UTXOW receives unmodified PRE-CERTS `cert_state` in UtxoEnv so deregistration
  // refunds of originally stored deposits are visible to UTXO value preservation!
  let utxo_env : UtxoEnv = { slot: env.slot, pp, pre_cert_state }
  let (utxo_state2, events) = match
    apply_utxow(utxo_env, utxo_state1, tx, verifier) {
    Ok(res) => res
    Err(e) => return Err(ConwayUtxowFailure(e))
  }

  // 8. Reconcile `utxos_deposited` with `total_obligation` on Phase2Valid
  let utxo_state_final = if tx.is_phase2_valid {
    match total_obligation(cert_state_after_certs, utxo_state2.gov_state) {
      Some(dep) => { ..utxo_state2, deposited: dep }
      None => utxo_state2
    }
  } else {
    utxo_state2
  }

  let tx_ex = match sum_tx_ex_units(tx) {
    Some(eu) => eu
    None => ExUnits::zero()
  }
  let tx_limits : BlockBodyLimits = {
    txs_size: tx_serialized_size(tx),
    ex_units: tx_ex,
    ref_scripts_size,
  }
  Ok({
    ledger_state: {
      utxo_state: utxo_state_final,
      cert_state: cert_state_after_certs,
    },
    tx_limits,
    events,
  })
}
