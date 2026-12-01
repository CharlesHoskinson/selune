///|
/// Conway Certificate State Transition Systems:
/// `CERTS`, `CERT`, `DELEG`, `POOL`, `GOVCERT`, DRep activity expiry updates,
/// stored deposit/refund accounting, and `totalObligation` (`CLG-008`..`CLG-012`).

///|
#derive(Eq, Debug)
pub(all) struct CertsEnv {
  pp : PParams
  cur_epoch : Int64
  cur_committee : Committee?
  committee_proposals : Array[GovActionState]
}

///|
pub fn clone_dstate(ds : DState) -> DState {
  let out : Array[(Credential, AccountState)] = []
  for i = 0; i < ds.accounts.length(); i = i + 1 {
    out.push(ds.accounts[i])
  }
  { accounts: out }
}

///|
pub fn clone_pstate(ps : PState) -> PState {
  let out : Array[PoolState] = []
  for i = 0; i < ps.pools.length(); i = i + 1 {
    out.push(ps.pools[i])
  }
  { pools: out }
}

///|
pub fn clone_vstate(vs : VState) -> VState {
  let dreps : Array[(Credential, DRepState)] = []
  for i = 0; i < vs.dreps.length(); i = i + 1 {
    dreps.push(vs.dreps[i])
  }
  let creds : Array[(Credential, CommitteeMemberState)] = []
  for i = 0; i < vs.committee_state.creds.length(); i = i + 1 {
    creds.push(vs.committee_state.creds[i])
  }
  {
    dreps,
    committee_state: { creds, },
    num_dormant_epochs: vs.num_dormant_epochs,
  }
}

///|
pub fn clone_cert_state(cs : CertState) -> CertState {
  {
    vstate: clone_vstate(cs.vstate),
    pstate: clone_pstate(cs.pstate),
    dstate: clone_dstate(cs.dstate),
  }
}

///|
pub fn lookup_account(ds : DState, cred : Credential) -> AccountState? {
  for i = 0; i < ds.accounts.length(); i = i + 1 {
    if ds.accounts[i].0 == cred {
      return Some(ds.accounts[i].1)
    }
  }
  None
}

///|
pub fn upsert_account(
  ds : DState,
  cred : Credential,
  acc : AccountState,
) -> DState {
  let next = clone_dstate(ds)
  for i = 0; i < next.accounts.length(); i = i + 1 {
    if next.accounts[i].0 == cred {
      next.accounts[i] = (cred, acc)
      return next
    }
  }
  next.accounts.push((cred, acc))
  next
}

///|
pub fn remove_account(ds : DState, cred : Credential) -> DState {
  let out : Array[(Credential, AccountState)] = []
  for i = 0; i < ds.accounts.length(); i = i + 1 {
    if ds.accounts[i].0 != cred {
      out.push(ds.accounts[i])
    }
  }
  { accounts: out }
}

///|
pub fn lookup_pool(ps : PState, pool_id : String) -> PoolState? {
  for i = 0; i < ps.pools.length(); i = i + 1 {
    if ps.pools[i].pool_id == pool_id {
      return Some(ps.pools[i])
    }
  }
  None
}

///|
pub fn upsert_pool(ps : PState, pool : PoolState) -> PState {
  let next = clone_pstate(ps)
  for i = 0; i < next.pools.length(); i = i + 1 {
    if next.pools[i].pool_id == pool.pool_id {
      next.pools[i] = pool
      return next
    }
  }
  next.pools.push(pool)
  next
}

///|
pub fn lookup_drep(vs : VState, cred : Credential) -> DRepState? {
  for i = 0; i < vs.dreps.length(); i = i + 1 {
    if vs.dreps[i].0 == cred {
      return Some(vs.dreps[i].1)
    }
  }
  None
}

///|
pub fn upsert_drep(vs : VState, cred : Credential, st : DRepState) -> VState {
  let next = clone_vstate(vs)
  for i = 0; i < next.dreps.length(); i = i + 1 {
    if next.dreps[i].0 == cred {
      next.dreps[i] = (cred, st)
      return next
    }
  }
  next.dreps.push((cred, st))
  next
}

///|
pub fn remove_drep(vs : VState, cred : Credential) -> VState {
  let next = clone_vstate(vs)
  let out : Array[(Credential, DRepState)] = []
  for i = 0; i < next.dreps.length(); i = i + 1 {
    if next.dreps[i].0 != cred {
      out.push(next.dreps[i])
    }
  }
  { ..next, dreps: out }
}

///|
pub fn lookup_committee_member_state(
  cs : CommitteeState,
  cold : Credential,
) -> CommitteeMemberState? {
  for i = 0; i < cs.creds.length(); i = i + 1 {
    if cs.creds[i].0 == cold {
      return Some(cs.creds[i].1)
    }
  }
  None
}

///|
fn upsert_committee_member_state(
  cs : CommitteeState,
  cold : Credential,
  st : CommitteeMemberState,
) -> CommitteeState {
  let out : Array[(Credential, CommitteeMemberState)] = []
  let mut replaced = false
  for i = 0; i < cs.creds.length(); i = i + 1 {
    if cs.creds[i].0 == cold {
      out.push((cold, st))
      replaced = true
    } else {
      out.push(cs.creds[i])
    }
  }
  if !replaced {
    out.push((cold, st))
  }
  { creds: out }
}

///|
/// True iff `cold_cred` belongs to the current enacted committee OR is proposed to be
/// added in an active `UpdateCommittee` proposal (`GovCert.hs:checkAndOverwriteCommitteeMemberState`).
pub fn is_known_committee_cold_cred(
  cur_committee : Committee?,
  committee_proposals : Array[GovActionState],
  cold_cred : Credential,
) -> Bool {
  match cur_committee {
    Some(cm) =>
      for i = 0; i < cm.members.length(); i = i + 1 {
        if cm.members[i].0 == cold_cred {
          return true
        }
      }
    None => ()
  }
  for i = 0; i < committee_proposals.length(); i = i + 1 {
    match committee_proposals[i].proposal.gov_action {
      UpdateCommittee(added~, ..) =>
        for j = 0; j < added.length(); j = j + 1 {
          if added[j].0 == cold_cred {
            return true
          }
        }
      _ => ()
    }
  }
  false
}

///|
/// `DELEG` transition (`Deleg.hs`, `CLG-009`).
fn apply_deleg_cert(
  pp : PParams,
  cs : CertState,
  cert : TxCert,
) -> Result[CertState, ConwayDelegPredFailure] {
  match cert {
    RegStake(cred~, deposit~) => {
      if lookup_account(cs.dstate, cred) is Some(_) {
        return Err(DelegAccountAlreadyRegistered(cred))
      }
      if deposit != pp.key_deposit {
        return Err(DepositIncorrectDELEG(supplied=deposit, expected=pp.key_deposit))
      }
      let next_ds = upsert_account(
        cs.dstate,
        cred,
        { balance: 0L, deposit, pool_deleg: None, drep_deleg: None },
      )
      Ok({ ..cs, dstate: next_ds })
    }
    UnRegStake(cred~, refund~) =>
      match lookup_account(cs.dstate, cred) {
        None => Err(StakeKeyNotRegisteredDELEG(cred))
        Some(acc) => {
          if acc.balance != 0L {
            return Err(StakeKeyHasNonZeroAccountBalanceDELEG(acc.balance))
          }
          if refund != acc.deposit {
            return Err(RefundIncorrectDELEG(supplied=refund, expected=acc.deposit))
          }
          Ok({ ..cs, dstate: remove_account(cs.dstate, cred) })
        }
      }
    DelegateStake(cred~, pool_id~) =>
      match lookup_account(cs.dstate, cred) {
        None => Err(StakeKeyNotRegisteredDELEG(cred))
        Some(acc) => {
          if lookup_pool(cs.pstate, pool_id) is None {
            return Err(DelegateeStakePoolNotRegisteredDELEG(pool_id))
          }
          let next_ds = upsert_account(
            cs.dstate,
            cred,
            { ..acc, pool_deleg: Some(pool_id) },
          )
          Ok({ ..cs, dstate: next_ds })
        }
      }
    DelegateVote(cred~, drep~) =>
      match lookup_account(cs.dstate, cred) {
        None => Err(StakeKeyNotRegisteredDELEG(cred))
        Some(acc) => {
          match drep {
            DRepCredential(dc) =>
              if lookup_drep(cs.vstate, dc) is None {
                return Err(DelegateeDRepNotRegisteredDELEG(dc))
              }
            DRepAlwaysAbstain | DRepAlwaysNoConfidence => ()
          }
          let next_ds = upsert_account(
            cs.dstate,
            cred,
            { ..acc, drep_deleg: Some(drep) },
          )
          Ok({ ..cs, dstate: next_ds })
        }
      }
    _ => Ok(cs)
  }
}

///|
/// `POOL` transition (`Pool.hs`, `CLG-009`).
fn apply_pool_cert(
  pp : PParams,
  cur_epoch : Int64,
  cs : CertState,
  cert : TxCert,
) -> Result[CertState, ConwayPoolPredFailure] {
  match cert {
    RegPool(pool_id~, reward_account~, deposit~) =>
      match lookup_pool(cs.pstate, pool_id) {
        None => {
          if deposit != pp.pool_deposit {
            return Err(
              IncorrectPoolDepositPOOL(supplied=deposit, expected=pp.pool_deposit),
            )
          }
          let next_ps = upsert_pool(
            cs.pstate,
            {
              pool_id,
              reward_account,
              deposit,
              retire_epoch: None,
              stake_override: 0L,
            },
          )
          Ok({ ..cs, pstate: next_ps })
        }
        Some(existing) => {
          // Pool re-registration pays 0 new deposit and clears any pending retirement
          if deposit != 0L {
            return Err(IncorrectPoolDepositPOOL(supplied=deposit, expected=0L))
          }
          let next_ps = upsert_pool(
            cs.pstate,
            { ..existing, reward_account, retire_epoch: None },
          )
          Ok({ ..cs, pstate: next_ps })
        }
      }
    RetirePool(pool_id~, retire_epoch~) =>
      match lookup_pool(cs.pstate, pool_id) {
        None => Err(StakePoolNotRegisteredOnKeyPOOL(pool_id))
        Some(existing) => {
          let max_epoch = cur_epoch + pp.pool_max_retire_horizon
          if retire_epoch <= cur_epoch || retire_epoch > max_epoch {
            return Err(
              StakePoolRetirementWrongEpochPOOL(
                retire=retire_epoch,
                current=cur_epoch,
                max=max_epoch,
              ),
            )
          }
          let next_ps = upsert_pool(
            cs.pstate,
            { ..existing, retire_epoch: Some(retire_epoch) },
          )
          Ok({ ..cs, pstate: next_ps })
        }
      }
    _ => Ok(cs)
  }
}

///|
/// `GOVCERT` transition (`GovCert.hs`, `CLG-010`, `CLG-011`).
fn apply_gov_cert(
  env : CertsEnv,
  cs : CertState,
  cert : TxCert,
) -> Result[CertState, ConwayGovCertPredFailure] {
  match cert {
    RegDRep(cred~, deposit~, anchor~) => {
      if lookup_drep(cs.vstate, cred) is Some(_) {
        return Err(ConwayDRepAlreadyRegistered(cred))
      }
      if deposit != env.pp.drep_deposit {
        return Err(
          ConwayDRepIncorrectDeposit(
            supplied=deposit,
            expected=env.pp.drep_deposit,
          ),
        )
      }
      let expiry = env.cur_epoch + env.pp.drep_activity
      let next_vs = upsert_drep(cs.vstate, cred, { expiry, anchor, deposit })
      Ok({ ..cs, vstate: next_vs })
    }
    UnRegDRep(cred~, refund~) =>
      match lookup_drep(cs.vstate, cred) {
        None => Err(ConwayDRepNotRegistered(cred))
        Some(dr) => {
          if refund != dr.deposit {
            return Err(
              ConwayDRepIncorrectRefund(supplied=refund, expected=dr.deposit),
            )
          }
          let next_vs = remove_drep(cs.vstate, cred)
          // Clear any stake-account vote delegations pointing to the deregistered DRep
          let cleaned_accounts : Array[(Credential, AccountState)] = []
          for i = 0; i < cs.dstate.accounts.length(); i = i + 1 {
            let (ac, ast) = cs.dstate.accounts[i]
            let new_drep = match ast.drep_deleg {
              Some(DRepCredential(dc)) =>
                if dc == cred { None } else { ast.drep_deleg }
              other => other
            }
            cleaned_accounts.push((ac, { ..ast, drep_deleg: new_drep }))
          }
          Ok({ ..cs, vstate: next_vs, dstate: { accounts: cleaned_accounts } })
        }
      }
    UpdateDRep(cred~, anchor~) =>
      match lookup_drep(cs.vstate, cred) {
        None => Err(ConwayDRepNotRegistered(cred))
        Some(dr) => {
          let expiry = env.cur_epoch + env.pp.drep_activity
          let next_vs = upsert_drep(
            cs.vstate,
            cred,
            { ..dr, anchor, expiry },
          )
          Ok({ ..cs, vstate: next_vs })
        }
      }
    AuthCommitteeHotKey(cold_cred~, hot_cred~) => {
      if !is_known_committee_cold_cred(
        env.cur_committee,
        env.committee_proposals,
        cold_cred,
      ) {
        return Err(ConwayCommitteeIsUnknown(cold_cred))
      }
      match lookup_committee_member_state(cs.vstate.committee_state, cold_cred) {
        Some(CommitteeMemberResigned(_)) =>
          return Err(ConwayCommitteeHasPreviouslyResigned(cold_cred))
        _ => ()
      }
      let next_cstate = upsert_committee_member_state(
        cs.vstate.committee_state,
        cold_cred,
        CommitteeHotCredential(hot_cred),
      )
      Ok({ ..cs, vstate: { ..cs.vstate, committee_state: next_cstate } })
    }
    ResignCommitteeColdKey(cold_cred~, anchor~) => {
      if !is_known_committee_cold_cred(
        env.cur_committee,
        env.committee_proposals,
        cold_cred,
      ) {
        return Err(ConwayCommitteeIsUnknown(cold_cred))
      }
      match lookup_committee_member_state(cs.vstate.committee_state, cold_cred) {
        Some(CommitteeMemberResigned(_)) =>
          return Err(ConwayCommitteeHasPreviouslyResigned(cold_cred))
        _ => ()
      }
      let next_cstate = upsert_committee_member_state(
        cs.vstate.committee_state,
        cold_cred,
        CommitteeMemberResigned(anchor),
      )
      Ok({ ..cs, vstate: { ..cs.vstate, committee_state: next_cstate } })
    }
    _ => Ok(cs)
  }
}

///|
/// Single certificate `CERT` dispatch (`Cert.hs`, `CLG-008`).
pub fn apply_cert(
  env : CertsEnv,
  cs : CertState,
  cert : TxCert,
) -> Result[CertState, ConwayCertPredFailure] {
  match cert {
    RegStake(..) | UnRegStake(..) | DelegateStake(..) | DelegateVote(..) =>
      match apply_deleg_cert(env.pp, cs, cert) {
        Ok(next) => Ok(next)
        Err(e) => Err(DelegFailure(e))
      }
    RegPool(..) | RetirePool(..) =>
      match apply_pool_cert(env.pp, env.cur_epoch, cs, cert) {
        Ok(next) => Ok(next)
        Err(e) => Err(PoolFailure(e))
      }
    RegDRep(..)
    | UnRegDRep(..)
    | UpdateDRep(..)
    | AuthCommitteeHotKey(..)
    | ResignCommitteeColdKey(..) =>
      match apply_gov_cert(env, cs, cert) {
        Ok(next) => Ok(next)
        Err(e) => Err(GovCertFailure(e))
      }
  }
}

///|
/// Strict left-to-right `CERTS` certificate fold with atomic rollback (`Certs.hs`, `CLG-008`).
pub fn apply_certs(
  env : CertsEnv,
  cs : CertState,
  certs : Array[TxCert],
) -> Result[CertState, ConwayCertsPredFailure] {
  let mut cur = clone_cert_state(cs)
  for i = 0; i < certs.length(); i = i + 1 {
    match apply_cert(env, cur, certs[i]) {
      Ok(next) => cur = next
      Err(e) => return Err(CertFailure(e))
    }
  }
  Ok(cur)
}

///|
/// `updateDormantDRepExpiries` (`Certs.hs`, `Ledger.hs`, `CLG-012`):
/// When a `Phase2Valid` tx submits proposals while dormant epochs have accumulated,
/// bump every registered DRep's `expiry` by `num_dormant_epochs` and reset the counter to `0`.
pub fn update_dormant_drep_expiries(
  tx : ConwayTx,
  cs : CertState,
) -> CertState {
  if tx.body.proposal_procedures.length() == 0 ||
    cs.vstate.num_dormant_epochs == 0L {
    return cs
  }
  let bump = cs.vstate.num_dormant_epochs
  let updated : Array[(Credential, DRepState)] = []
  for i = 0; i < cs.vstate.dreps.length(); i = i + 1 {
    let (cred, dr) = cs.vstate.dreps[i]
    updated.push((cred, { ..dr, expiry: dr.expiry + bump }))
  }
  { ..cs, vstate: { ..cs.vstate, dreps: updated, num_dormant_epochs: 0L } }
}

///|
/// `updateVotingDRepExpiries` (`Certs.hs`, `Ledger.hs`, `CLG-012`):
/// Extends every registered voting DRep's `expiry` to `cur_epoch + drep_activity`.
pub fn update_voting_drep_expiries(
  tx : ConwayTx,
  cur_epoch : Int64,
  drep_activity : Int64,
  cs : CertState,
) -> CertState {
  if tx.body.voting_procedures.length() == 0 {
    return cs
  }
  let mut vs = clone_vstate(cs.vstate)
  let new_expiry = cur_epoch + drep_activity
  for i = 0; i < tx.body.voting_procedures.length(); i = i + 1 {
    match tx.body.voting_procedures[i].voter {
      DRepVoter(cred) =>
        match lookup_drep(vs, cred) {
          Some(dr) => vs = upsert_drep(vs, cred, { ..dr, expiry: new_expiry })
          None => ()
        }
      _ => ()
    }
  }
  { ..cs, vstate: vs }
}

///|
/// `drainAccounts` (`Ledger.hs`): sets reward balance to `0L` for each withdrawn credential.
pub fn drain_accounts(
  withdrawals : Array[(AccountAddr, Int64)],
  ds : DState,
) -> DState {
  let mut cur = clone_dstate(ds)
  for i = 0; i < withdrawals.length(); i = i + 1 {
    let (addr, _amt) = withdrawals[i]
    match lookup_account(cur, addr.cred) {
      Some(acc) => cur = upsert_account(cur, addr.cred, { ..acc, balance: 0L })
      None => ()
    }
  }
  cur
}

///|
/// Compute widened `U128` total deposits paid by a transaction's certificates and proposals,
/// and widened `U128` total refunds returned by deregistering stake keys and DReps
/// reading **stored registration deposits** from `pre_cert_state` (`CLG-003`, `CLG-019`).
pub fn compute_tx_deposits_and_refunds(
  pp : PParams,
  pre_cert_state : CertState,
  body : TxBody,
) -> (U128, U128)? {
  let mut deposits = U128::zero()
  let mut refunds = U128::zero()
  // Track intra-tx registrations sequentially so register-then-deregister uses the exact deposit
  let mut sim_cs = clone_cert_state(pre_cert_state)
  for i = 0; i < body.certs.length(); i = i + 1 {
    match body.certs[i] {
      RegStake(cred~, deposit~) => {
        match U128::from_nonneg_i64(deposit) {
          Some(d) =>
            match deposits.checked_add(d) {
              Some(s) => deposits = s
              None => return None
            }
          None => return None
        }
        sim_cs = {
          ..sim_cs,
          dstate: upsert_account(
            sim_cs.dstate,
            cred,
            { balance: 0L, deposit, pool_deleg: None, drep_deleg: None },
          ),
        }
      }
      UnRegStake(cred~, ..) =>
        match lookup_account(sim_cs.dstate, cred) {
          Some(acc) => {
            match U128::from_nonneg_i64(acc.deposit) {
              Some(r) =>
                match refunds.checked_add(r) {
                  Some(s) => refunds = s
                  None => return None
                }
              None => return None
            }
            sim_cs = { ..sim_cs, dstate: remove_account(sim_cs.dstate, cred) }
          }
          None => ()
        }
      RegPool(pool_id~, reward_account~, deposit~) =>
        if lookup_pool(sim_cs.pstate, pool_id) is None {
          match U128::from_nonneg_i64(deposit) {
            Some(d) =>
              match deposits.checked_add(d) {
                Some(s) => deposits = s
                None => return None
              }
            None => return None
          }
          sim_cs = {
            ..sim_cs,
            pstate: upsert_pool(
              sim_cs.pstate,
              {
                pool_id,
                reward_account,
                deposit,
                retire_epoch: None,
                stake_override: 0L,
              },
            ),
          }
        }
      RegDRep(cred~, deposit~, anchor~) => {
        match U128::from_nonneg_i64(deposit) {
          Some(d) =>
            match deposits.checked_add(d) {
              Some(s) => deposits = s
              None => return None
            }
          None => return None
        }
        sim_cs = {
          ..sim_cs,
          vstate: upsert_drep(
            sim_cs.vstate,
            cred,
            { expiry: 0L, anchor, deposit },
          ),
        }
      }
      UnRegDRep(cred~, ..) =>
        match lookup_drep(sim_cs.vstate, cred) {
          Some(dr) => {
            match U128::from_nonneg_i64(dr.deposit) {
              Some(r) =>
                match refunds.checked_add(r) {
                  Some(s) => refunds = s
                  None => return None
                }
              None => return None
            }
            sim_cs = { ..sim_cs, vstate: remove_drep(sim_cs.vstate, cred) }
          }
          None => ()
        }
      _ => ()
    }
  }
  // Proposal deposits (`pp.gov_action_deposit` per proposal)
  for i = 0; i < body.proposal_procedures.length(); i = i + 1 {
    let dep = body.proposal_procedures[i].deposit
    if dep < 0L {
      return None
    }
    let _ = pp
    match U128::from_nonneg_i64(dep) {
      Some(d) =>
        match deposits.checked_add(d) {
          Some(s) => deposits = s
          None => return None
        }
      None => return None
    }
  }
  Some((deposits, refunds))
}

///|
/// `totalObligation certState govState` (`Epoch.hs`, `CLG-018`):
/// exact sum of all active stake-key, pool, DRep, and live governance proposal deposits.
pub fn total_obligation(cs : CertState, gs : GovState) -> Int64? {
  let mut sum = U128::zero()
  for i = 0; i < cs.dstate.accounts.length(); i = i + 1 {
    match U128::from_nonneg_i64(cs.dstate.accounts[i].1.deposit) {
      Some(d) =>
        match sum.checked_add(d) {
          Some(s) => sum = s
          None => return None
        }
      None => return None
    }
  }
  for i = 0; i < cs.pstate.pools.length(); i = i + 1 {
    match U128::from_nonneg_i64(cs.pstate.pools[i].deposit) {
      Some(d) =>
        match sum.checked_add(d) {
          Some(s) => sum = s
          None => return None
        }
      None => return None
    }
  }
  for i = 0; i < cs.vstate.dreps.length(); i = i + 1 {
    match U128::from_nonneg_i64(cs.vstate.dreps[i].1.deposit) {
      Some(d) =>
        match sum.checked_add(d) {
          Some(s) => sum = s
          None => return None
        }
      None => return None
    }
  }
  for i = 0; i < gs.proposals.proposals.length(); i = i + 1 {
    match U128::from_nonneg_i64(gs.proposals.proposals[i].proposal.deposit) {
      Some(d) =>
        match sum.checked_add(d) {
          Some(s) => sum = s
          None => return None
        }
      None => return None
    }
  }
  sum.to_nonneg_i64()
}
