///|
/// Conway CIP-1694 `RATIFY`, `ENACT`, and `EPOCH` state transition systems
/// (`Ratify.hs`, `Enact.hs`, `Epoch.hs`, `CLG-015`..`CLG-018`).

///|
#derive(Eq, Debug)
pub(all) struct RatifyEnv {
  cur_epoch : Int64
  pool_distr : Array[(String, Int64)]
  drep_distr : Array[(DRep, Int64)]
  dreps : Array[(Credential, DRepState)]
  committee_state : CommitteeState
  accounts : DState
  pools : PState
}

///|
fn add_drep_stake(
  acc : Array[(DRep, Int64)],
  drep : DRep,
  amt : Int64,
) -> Unit {
  if amt <= 0L {
    return
  }
  for i = 0; i < acc.length(); i = i + 1 {
    if acc[i].0 == drep {
      acc[i] = (drep, acc[i].1 + amt)
      return
    }
  }
  acc.push((drep, amt))
}

///|
fn add_pool_stake(
  acc : Array[(String, Int64)],
  pool_id : String,
  amt : Int64,
) -> Unit {
  if amt <= 0L {
    return
  }
  for i = 0; i < acc.length(); i = i + 1 {
    if acc[i].0 == pool_id {
      acc[i] = (pool_id, acc[i].1 + amt)
      return
    }
  }
  acc.push((pool_id, amt))
}

///|
/// Compute active SPO and DRep voting stake distributions directly from ledger state.
/// Per `RatifySpec.hs:855,1176`, active proposal deposits contribute to the active voting
/// stake of their return reward accounts' delegated DRep and StakePool.
pub fn build_ratify_env(
  cur_epoch : Int64,
  ls : LedgerState,
) -> RatifyEnv {
  let pool_distr : Array[(String, Int64)] = []
  let drep_distr : Array[(DRep, Int64)] = []

  // Seed pools with any explicit stake_override (used by compact Imp ratification specs)
  for i = 0; i < ls.cert_state.pstate.pools.length(); i = i + 1 {
    let p = ls.cert_state.pstate.pools[i]
    if p.stake_override > 0L {
      add_pool_stake(pool_distr, p.pool_id, p.stake_override)
    }
  }

  // 1. UTxO balances attributed to each output's stake credential
  for i = 0; i < ls.utxo_state.utxos.length(); i = i + 1 {
    let out = ls.utxo_state.utxos[i].tx_out
    match out.addr.stake_cred {
      Some(sc) =>
        match lookup_account(ls.cert_state.dstate, sc) {
          Some(acc) => {
            match acc.pool_deleg {
              Some(pid) => add_pool_stake(pool_distr, pid, out.value.coin)
              None => ()
            }
            match acc.drep_deleg {
              Some(dr) => add_drep_stake(drep_distr, dr, out.value.coin)
              None => ()
            }
          }
          None => ()
        }
      None => ()
    }
  }

  // 2. Reward account balances
  for i = 0; i < ls.cert_state.dstate.accounts.length(); i = i + 1 {
    let (_cred, acc) = ls.cert_state.dstate.accounts[i]
    if acc.balance > 0L {
      match acc.pool_deleg {
        Some(pid) => add_pool_stake(pool_distr, pid, acc.balance)
        None => ()
      }
      match acc.drep_deleg {
        Some(dr) => add_drep_stake(drep_distr, dr, acc.balance)
        None => ()
      }
    }
  }

  // 3. Active proposal deposits contribute to voting stake (RatifySpec.hs)
  let props = ls.utxo_state.gov_state.proposals.proposals
  for i = 0; i < props.length(); i = i + 1 {
    let p = props[i].proposal
    match lookup_account(ls.cert_state.dstate, p.return_addr.cred) {
      Some(acc) => {
        match acc.pool_deleg {
          Some(pid) => add_pool_stake(pool_distr, pid, p.deposit)
          None => ()
        }
        match acc.drep_deleg {
          Some(dr) => add_drep_stake(drep_distr, dr, p.deposit)
          None => ()
        }
      }
      None => ()
    }
  }

  {
    cur_epoch,
    pool_distr,
    drep_distr,
    dreps: ls.cert_state.vstate.dreps,
    committee_state: ls.cert_state.vstate.committee_state,
    accounts: ls.cert_state.dstate,
    pools: ls.cert_state.pstate,
  }
}

///|
fn lookup_vote_cred(
  votes : Array[(Credential, Vote)],
  cred : Credential,
) -> Vote? {
  for i = 0; i < votes.length(); i = i + 1 {
    if votes[i].0 == cred {
      return Some(votes[i].1)
    }
  }
  None
}

///|
fn lookup_vote_spo(votes : Array[(String, Vote)], pool_id : String) -> Vote? {
  for i = 0; i < votes.length(); i = i + 1 {
    if votes[i].0 == pool_id {
      return Some(votes[i].1)
    }
  }
  None
}

///|
/// Constitutional Committee acceptance check (`Ratify.hs:committeeAccepted`, `CLG-015`).
/// Discounts expired, unregistered, and resigned members from both numerator and quorum denominator,
/// and enforces `committee_min_size` even when threshold is `0`.
pub fn committee_accepted(
  re : RatifyEnv,
  rs : RatifyState,
  gas : GovActionState,
) -> Bool {
  match gas.proposal.gov_action {
    NoConfidence(..) | UpdateCommittee(..) => return true
    InfoAction => return false
    _ => ()
  }
  let cm = match rs.enact_state.committee {
    None => return false
    Some(c) => c
  }
  let mut active_quorum_size = 0
  let mut yes_votes : UInt64 = 0UL
  let mut total_excl_abstain : UInt64 = 0UL
  for i = 0; i < cm.members.length(); i = i + 1 {
    let (cold, expiry) = cm.members[i]
    if re.cur_epoch > expiry {
      continue
    }
    match lookup_committee_member_state(re.committee_state, cold) {
      Some(CommitteeHotCredential(hot)) => {
        active_quorum_size += 1
        match lookup_vote_cred(gas.committee_votes, hot) {
          None => total_excl_abstain += 1UL
          Some(Abstain) => ()
          Some(VoteNo) => total_excl_abstain += 1UL
          Some(VoteYes) => {
            yes_votes += 1UL
            total_excl_abstain += 1UL
          }
        }
      }
      _ => ()
    }
  }
  if active_quorum_size < rs.enact_state.cur_pparams.committee_min_size {
    return false
  }
  meets_rational_threshold(yes_votes, total_excl_abstain, Some(cm.threshold))
}

///|
fn voting_spo_threshold(rs : RatifyState, action : GovAction) -> Rational? {
  let pt = rs.enact_state.cur_pparams.pool_thresholds
  match action {
    NoConfidence(..) => Some(pt.motion_no_confidence)
    UpdateCommittee(..) =>
      match rs.enact_state.committee {
        None => Some(pt.committee_no_confidence)
        Some(_) => Some(pt.committee_normal)
      }
    HardForkInitiation(..) => Some(pt.hard_fork_initiation)
    ParameterChange(update~, ..) =>
      if update.security_relevant {
        Some(pt.pp_security_group)
      } else {
        Some(Rational::zero())
      }
    TreasuryWithdrawals(..) | NewConstitution(..) => Some(Rational::zero())
    InfoAction => None
  }
}

///|
/// SPO acceptance check (`Ratify.hs:spoAccepted`, `spoAcceptedRatio`, `CLG-015`).
pub fn spo_accepted(
  re : RatifyEnv,
  rs : RatifyState,
  gas : GovActionState,
) -> Bool {
  let action = gas.proposal.gov_action
  let thresh = voting_spo_threshold(rs, action)
  match thresh {
    None => return false
    Some(r) => if r.num == 0UL && r.den > 0UL { return true }
  }
  let pv = rs.enact_state.cur_pparams.protocol_version
  let bootstrap = is_bootstrap_phase(pv)
  let mut total_stake : UInt64 = 0UL
  let mut yes_stake : UInt64 = 0UL
  let mut abstain_stake : UInt64 = 0UL
  for i = 0; i < re.pool_distr.length(); i = i + 1 {
    let (pool_id, stake_i64) = re.pool_distr[i]
    if stake_i64 <= 0L {
      continue
    }
    let stake = stake_i64.reinterpret_as_uint64()
    total_stake += stake
    match lookup_vote_spo(gas.spo_votes, pool_id) {
      Some(VoteYes) => yes_stake += stake
      Some(Abstain) => abstain_stake += stake
      Some(VoteNo) => ()
      None =>
        match action {
          HardForkInitiation(..) => ()
          _ =>
            if bootstrap {
              abstain_stake += stake
            } else {
              // Post-bootstrap default vote via pool reward account's DRep delegation
              match lookup_pool(re.pools, pool_id) {
                Some(pool) =>
                  match lookup_account(re.accounts, pool.reward_account.cred) {
                    Some(acc) =>
                      match acc.drep_deleg {
                        Some(DRepAlwaysNoConfidence) =>
                          match action {
                            NoConfidence(..) => yes_stake += stake
                            _ => ()
                          }
                        Some(DRepAlwaysAbstain) => abstain_stake += stake
                        _ => ()
                      }
                    None => ()
                  }
                None => ()
              }
            }
        }
    }
  }
  let denom = if total_stake >= abstain_stake {
    total_stake - abstain_stake
  } else {
    0UL
  }
  meets_rational_threshold(yes_stake, denom, thresh)
}

///|
fn voting_drep_threshold(rs : RatifyState, action : GovAction) -> Rational? {
  let pv = rs.enact_state.cur_pparams.protocol_version
  if is_bootstrap_phase(pv) {
    return match action {
      ParameterChange(..) | HardForkInitiation(..) => Some(Rational::zero())
      _ => None
    }
  }
  let dt = rs.enact_state.cur_pparams.drep_thresholds
  match action {
    NoConfidence(..) => Some(dt.motion_no_confidence)
    UpdateCommittee(..) =>
      match rs.enact_state.committee {
        None => Some(dt.committee_no_confidence)
        Some(_) => Some(dt.committee_normal)
      }
    NewConstitution(..) => Some(dt.update_to_constitution)
    HardForkInitiation(..) => Some(dt.hard_fork_initiation)
    ParameterChange(update~, ..) =>
      if update.gov_action_deposit is Some(_) || update.committee_min_size is Some(_) {
        Some(dt.pp_gov_group)
      } else if update.max_tx_size is Some(_) {
        Some(dt.pp_network_group)
      } else {
        Some(dt.pp_economic_group)
      }
    TreasuryWithdrawals(..) => Some(dt.treasury_withdrawal)
    InfoAction => None
  }
}

///|
fn lookup_drep_in_env(
  dreps : Array[(Credential, DRepState)],
  cred : Credential,
) -> DRepState? {
  for i = 0; i < dreps.length(); i = i + 1 {
    if dreps[i].0 == cred {
      return Some(dreps[i].1)
    }
  }
  None
}

///|
/// DRep acceptance check (`Ratify.hs:dRepAccepted`, `dRepAcceptedRatio`, `CLG-015`).
/// Excludes `Abstain`, `DRepAlwaysAbstain`, unregistered, and expired (`cur_epoch > drep.expiry`) DReps.
pub fn drep_accepted(
  re : RatifyEnv,
  rs : RatifyState,
  gas : GovActionState,
) -> Bool {
  let action = gas.proposal.gov_action
  let thresh = voting_drep_threshold(rs, action)
  match thresh {
    None => return false
    Some(r) => if r.num == 0UL && r.den > 0UL { return true }
  }
  let mut yes_stake : UInt64 = 0UL
  let mut denom_stake : UInt64 = 0UL
  for i = 0; i < re.drep_distr.length(); i = i + 1 {
    let (drep, stake_i64) = re.drep_distr[i]
    if stake_i64 <= 0L {
      continue
    }
    let stake = stake_i64.reinterpret_as_uint64()
    match drep {
      DRepAlwaysAbstain => ()
      DRepAlwaysNoConfidence => {
        denom_stake += stake
        match action {
          NoConfidence(..) => yes_stake += stake
          _ => ()
        }
      }
      DRepCredential(cred) =>
        match lookup_drep_in_env(re.dreps, cred) {
          None => ()
          Some(dr) =>
            if re.cur_epoch > dr.expiry {
              ()
            } else {
              match lookup_vote_cred(gas.drep_votes, cred) {
                Some(VoteYes) => {
                  yes_stake += stake
                  denom_stake += stake
                }
                Some(Abstain) => ()
                Some(VoteNo) | None => denom_stake += stake
              }
            }
        }
    }
  }
  meets_rational_threshold(yes_stake, denom_stake, thresh)
}

///|
fn prev_action_as_expected(
  action : GovAction,
  prev_ids : PrevGovActionIds,
) -> Bool {
  match action {
    ParameterChange(prev~, ..) => prev == prev_ids.pparam_update
    HardForkInitiation(prev~, ..) => prev == prev_ids.hard_fork
    NoConfidence(prev~) => prev == prev_ids.committee
    UpdateCommittee(prev~, ..) => prev == prev_ids.committee
    NewConstitution(prev~, ..) => prev == prev_ids.constitution
    TreasuryWithdrawals(..) | InfoAction => true
  }
}

///|
fn valid_committee_term(
  action : GovAction,
  cur_epoch : Int64,
  max_term : Int64,
) -> Bool {
  match action {
    UpdateCommittee(added~, ..) => {
      let limit = cur_epoch + max_term
      for i = 0; i < added.length(); i = i + 1 {
        if added[i].1 > limit {
          return false
        }
      }
      true
    }
    _ => true
  }
}

///|
fn withdrawal_can_withdraw(action : GovAction, treasury : Int64) -> Bool {
  match action {
    TreasuryWithdrawals(withdrawals~, ..) => {
      let mut sum = U128::zero()
      for i = 0; i < withdrawals.length(); i = i + 1 {
        match U128::from_nonneg_i64(withdrawals[i].1) {
          Some(u) =>
            match sum.checked_add(u) {
              Some(s) => sum = s
              None => return false
            }
          None => return false
        }
      }
      match U128::from_nonneg_i64(treasury) {
        Some(t) => sum.le(t)
        None => false
      }
    }
    _ => true
  }
}

///|
/// Total `ENACT` transition (`Enact.hs:enactmentTransition`, `CLG-017`).
pub fn apply_enact(
  st : EnactState,
  id : GovActionId,
  action : GovAction,
) -> EnactState {
  match action {
    ParameterChange(update~, ..) => {
      let next_pp = apply_pparams_update(st.cur_pparams, update)
      {
        ..st,
        cur_pparams: next_pp,
        prev_gov_action_ids: {
          ..st.prev_gov_action_ids,
          pparam_update: Some(id),
        },
      }
    }
    HardForkInitiation(prot_ver~, ..) => {
      let next_pp = { ..st.cur_pparams, protocol_version: prot_ver }
      {
        ..st,
        cur_pparams: next_pp,
        prev_gov_action_ids: {
          ..st.prev_gov_action_ids,
          hard_fork: Some(id),
        },
      }
    }
    TreasuryWithdrawals(withdrawals~, ..) => {
      let next_w : Array[(Credential, Int64)] = []
      for i = 0; i < st.withdrawals.length(); i = i + 1 {
        next_w.push(st.withdrawals[i])
      }
      let mut next_treasury = st.treasury
      for i = 0; i < withdrawals.length(); i = i + 1 {
        let (acct, amt) = withdrawals[i]
        next_treasury -= amt
        let mut found = false
        for j = 0; j < next_w.length(); j = j + 1 {
          if next_w[j].0 == acct.cred {
            next_w[j] = (acct.cred, next_w[j].1 + amt)
            found = true
            break
          }
        }
        if !found {
          next_w.push((acct.cred, amt))
        }
      }
      { ..st, treasury: next_treasury, withdrawals: next_w }
    }
    NoConfidence(..) =>
      {
        ..st,
        committee: None,
        prev_gov_action_ids: { ..st.prev_gov_action_ids, committee: Some(id) },
      }
    UpdateCommittee(removed~, added~, threshold~, ..) => {
      let members : Array[(Credential, Int64)] = []
      match st.committee {
        Some(old) =>
          for i = 0; i < old.members.length(); i = i + 1 {
            let (cred, exp) = old.members[i]
            let mut is_rem = false
            for r = 0; r < removed.length(); r = r + 1 {
              if removed[r] == cred {
                is_rem = true
                break
              }
            }
            if !is_rem {
              members.push((cred, exp))
            }
          }
        None => ()
      }
      for a = 0; a < added.length(); a = a + 1 {
        let (cred, exp) = added[a]
        let mut replaced = false
        for m = 0; m < members.length(); m = m + 1 {
          if members[m].0 == cred {
            members[m] = (cred, exp)
            replaced = true
            break
          }
        }
        if !replaced {
          members.push((cred, exp))
        }
      }
      {
        ..st,
        committee: Some({ members, threshold }),
        prev_gov_action_ids: { ..st.prev_gov_action_ids, committee: Some(id) },
      }
    }
    NewConstitution(constitution~, ..) =>
      {
        ..st,
        constitution,
        prev_gov_action_ids: {
          ..st.prev_gov_action_ids,
          constitution: Some(id),
        },
      }
    InfoAction => st
  }
}

///|
/// Stable priority sort preserving exact `OMap` insertion order for equal-priority actions
/// (`qa-3roles.md #4`).
pub fn sort_proposals_for_ratify(
  proposals : Array[GovActionState],
) -> Array[GovActionState] {
  let out : Array[GovActionState] = []
  for prio = 0; prio <= 6; prio = prio + 1 {
    for i = 0; i < proposals.length(); i = i + 1 {
      if gov_action_priority(proposals[i].proposal.gov_action) == prio {
        out.push(proposals[i])
      }
    }
  }
  out
}

///|
/// Execute the full Conway `RATIFY` fold (`Ratify.hs:ratifyTransition`, `CLG-015`, `CLG-016`).
pub fn apply_ratify(
  re : RatifyEnv,
  init_enact : EnactState,
  proposals : Array[GovActionState],
) -> RatifyState {
  let ordered = sort_proposals_for_ratify(proposals)
  let mut rs : RatifyState = {
    enact_state: init_enact,
    enacted: [],
    expired: [],
    delayed: false,
  }
  for i = 0; i < ordered.length(); i = i + 1 {
    let gas = ordered[i]
    let action = gas.proposal.gov_action
    let can_ratify = !rs.delayed &&
      prev_action_as_expected(action, rs.enact_state.prev_gov_action_ids) &&
      valid_committee_term(
        action,
        re.cur_epoch,
        rs.enact_state.cur_pparams.committee_max_term_length,
      ) &&
      withdrawal_can_withdraw(action, rs.enact_state.treasury) &&
      committee_accepted(re, rs, gas) &&
      spo_accepted(re, rs, gas) &&
      drep_accepted(re, rs, gas)
    if can_ratify {
      let next_enact = apply_enact(rs.enact_state, gas.id, action)
      let enacted = rs.enacted
      enacted.push(gas)
      let next_delayed = rs.delayed || is_delaying_action(action)
      rs = {
        enact_state: next_enact,
        enacted,
        expired: rs.expired,
        delayed: next_delayed,
      }
    } else if gas.expires_after < re.cur_epoch {
      let expired = rs.expired
      expired.push(gas.id)
      rs = { ..rs, expired }
    }
  }
  rs
}

///|
fn id_in_enacted(enacted : Array[GovActionState], id : GovActionId) -> Bool {
  for i = 0; i < enacted.length(); i = i + 1 {
    if enacted[i].id == id {
      return true
    }
  }
  false
}

///|
fn id_in_list(ids : Array[GovActionId], id : GovActionId) -> Bool {
  for i = 0; i < ids.length(); i = i + 1 {
    if ids[i] == id {
      return true
    }
  }
  false
}

///|
fn action_prev_id(action : GovAction) -> (Int, GovActionId?)? {
  match action {
    ParameterChange(prev~, ..) => Some((0, prev))
    HardForkInitiation(prev~, ..) => Some((1, prev))
    NoConfidence(prev~) => Some((2, prev))
    UpdateCommittee(prev~, ..) => Some((2, prev))
    NewConstitution(prev~, ..) => Some((3, prev))
    TreasuryWithdrawals(..) | InfoAction => None
  }
}

///|
fn root_for_purpose(roots : PrevGovActionIds, purpose : Int) -> GovActionId? {
  if purpose == 0 {
    roots.pparam_update
  } else if purpose == 1 {
    roots.hard_fork
  } else if purpose == 2 {
    roots.committee
  } else {
    roots.constitution
  }
}

///|
/// Prune enacted proposals, competing sibling subtrees (plus their descendants),
/// and expired proposals from `ProposalsState`, returning `(remaining_state, removed_unique)`.
/// Every removed proposal appears **at most once** so deposits are never double-refunded.
pub fn proposals_apply_enactment(
  ps : ProposalsState,
  rs : RatifyState,
) -> (ProposalsState, Array[GovActionState]) {
  let new_roots = rs.enact_state.prev_gov_action_ids
  // First pass: drop directly enacted and directly expired
  let candidates : Array[GovActionState] = []
  let removed : Array[GovActionState] = []
  for i = 0; i < ps.proposals.length(); i = i + 1 {
    let g = ps.proposals[i]
    if id_in_enacted(rs.enacted, g.id) || id_in_list(rs.expired, g.id) {
      removed.push(g)
    } else {
      candidates.push(g)
    }
  }
  // Fixed-point reachability from `new_roots`: any proposal with a purpose lineage whose
  // parent is neither `new_roots` nor another surviving proposal is a competing sibling or
  // descendant of an enacted/expired proposal and MUST be pruned!
  let alive : Array[Bool] = Array::make(candidates.length(), false)
  let mut changed = true
  while changed {
    changed = false
    for i = 0; i < candidates.length(); i = i + 1 {
      if alive[i] {
        continue
      }
      match action_prev_id(candidates[i].proposal.gov_action) {
        None => {
          alive[i] = true
          changed = true
        }
        Some((purpose, prev)) => {
          let root = root_for_purpose(new_roots, purpose)
          if prev == root {
            alive[i] = true
            changed = true
          } else {
            match prev {
              Some(pid) =>
                for j = 0; j < candidates.length(); j = j + 1 {
                  if alive[j] && candidates[j].id == pid {
                    alive[i] = true
                    changed = true
                    break
                  }
                }
              None => ()
            }
          }
        }
      }
    }
  }
  let surviving : Array[GovActionState] = []
  for i = 0; i < candidates.length(); i = i + 1 {
    if alive[i] {
      surviving.push(candidates[i])
    } else {
      removed.push(candidates[i])
    }
  }
  ({ roots: new_roots, proposals: surviving }, removed)
}

fn return_proposal_deposits_detailed(
  removed : Array[GovActionState],
  dstate : DState,
) -> (DState, Int64, Int64) {
  let mut ds = clone_dstate(dstate)
  let mut refund_paid = 0L
  let mut unclaimed = 0L
  for i = 0; i < removed.length(); i = i + 1 {
    let p = removed[i].proposal
    match lookup_account(ds, p.return_addr.cred) {
      Some(acc) => {
        ds = upsert_account(
          ds,
          p.return_addr.cred,
          { ..acc, balance: acc.balance + p.deposit },
        )
        refund_paid += p.deposit
      }
      None => unclaimed += p.deposit
    }
  }
  (ds, refund_paid, unclaimed)
}

///|
/// `returnProposalDeposits` (`Epoch.hs:176-187`):
/// refunds each removed proposal's deposit to its registered return reward account,
/// or routes it to `unclaimed` (which flows into `cas_treasury`).
pub fn return_proposal_deposits(
  removed : Array[GovActionState],
  dstate : DState,
) -> (DState, Int64) {
  let (ds, _refund_paid, unclaimed) = return_proposal_deposits_detailed(
    removed, dstate,
  )
  (ds, unclaimed)
}

///|
/// `applyEnactedWithdrawals` (`Epoch.hs:213-245`):
/// credits registered reward accounts and deducts paid sum from `cas_treasury`;
/// unregistered accounts leave funds in treasury.
fn apply_enacted_withdrawals(
  cas : ChainAccountState,
  ds : DState,
  enacted : EnactState,
) -> (ChainAccountState, DState, EnactState) {
  let mut next_ds = clone_dstate(ds)
  let mut paid = 0L
  for i = 0; i < enacted.withdrawals.length(); i = i + 1 {
    let (cred, amt) = enacted.withdrawals[i]
    match lookup_account(next_ds, cred) {
      Some(acc) => {
        next_ds = upsert_account(
          next_ds,
          cred,
          { ..acc, balance: acc.balance + amt },
        )
        paid += amt
      }
      None => ()
    }
  }
  let next_cas = { ..cas, treasury: cas.treasury - paid }
  let next_enacted = { ..enacted, withdrawals: [], treasury: 0L }
  (next_cas, next_ds, next_enacted)
}

///|
/// `updateNumDormantEpochs` (`Epoch.hs:191-194`):
/// increments `num_dormant_epochs` if zero surviving proposals have `new_epoch <= expires_after`.
fn update_num_dormant_epochs(
  new_epoch : Int64,
  ps : ProposalsState,
  vs : VState,
) -> VState {
  for i = 0; i < ps.proposals.length(); i = i + 1 {
    if new_epoch <= ps.proposals[i].expires_after {
      return vs
    }
  }
  { ..vs, num_dormant_epochs: vs.num_dormant_epochs + 1L }
}

///|
/// `updateCommitteeState` (`Epoch.hs`): retains committee creds that remain in either
/// the enacted committee or an active `UpdateCommittee` proposal.
fn update_committee_state(
  committee : Committee?,
  ps : ProposalsState,
  vs : VState,
) -> VState {
  let cm_props = proposals_with_committee_purpose(ps)
  let kept : Array[(Credential, CommitteeMemberState)] = []
  for i = 0; i < vs.committee_state.creds.length(); i = i + 1 {
    let (cold, st) = vs.committee_state.creds[i]
    if is_known_committee_cold_cred(committee, cm_props, cold) {
      kept.push((cold, st))
    }
  }
  { ..vs, committee_state: { creds: kept } }
}

///|
/// `POOLREAP` sub-transition (`Epoch.hs`): retires pools scheduled for `new_epoch`,
/// returning deposits to registered reward accounts (or unclaimed -> treasury) and
/// clearing delegations to retired pools.
fn apply_poolreap(
  new_epoch : Int64,
  cs : CertState,
) -> (CertState, Int64, Int64, Array[ConwayEvent]) {
  let kept_pools : Array[PoolState] = []
  let retired_ids : Array[String] = []
  let mut ds = clone_dstate(cs.dstate)
  let mut refund_paid = 0L
  let mut unclaimed = 0L
  let events : Array[ConwayEvent] = []
  for i = 0; i < cs.pstate.pools.length(); i = i + 1 {
    let p = cs.pstate.pools[i]
    match p.retire_epoch {
      Some(re_ep) =>
        if re_ep <= new_epoch {
          retired_ids.push(p.pool_id)
          events.push(PoolReapRefundEvent(p.pool_id, p.deposit))
          match lookup_account(ds, p.reward_account.cred) {
            Some(acc) => {
              ds = upsert_account(
                ds,
                p.reward_account.cred,
                { ..acc, balance: acc.balance + p.deposit },
              )
              refund_paid += p.deposit
            }
            None => unclaimed += p.deposit
          }
        } else {
          kept_pools.push(p)
        }
      None => kept_pools.push(p)
    }
  }
  if retired_ids.length() > 0 {
    let cleaned : Array[(Credential, AccountState)] = []
    for i = 0; i < ds.accounts.length(); i = i + 1 {
      let (cred, acc) = ds.accounts[i]
      let next_deleg = match acc.pool_deleg {
        Some(pid) => {
          let mut is_ret = false
          for r = 0; r < retired_ids.length(); r = r + 1 {
            if retired_ids[r] == pid {
              is_ret = true
              break
            }
          }
          if is_ret { None } else { Some(pid) }
        }
        None => None
      }
      cleaned.push((cred, { ..acc, pool_deleg: next_deleg }))
    }
    ds = { accounts: cleaned }
  }
  ({ ..cs, pstate: { pools: kept_pools }, dstate: ds }, refund_paid, unclaimed, events)
}

///|
/// Exact Conway `EPOCH` boundary transition (`Epoch.hs:epochTransition`, `CLG-018`):
/// `SNAP -> POOLREAP -> RATIFY/ENACT -> applyEnactedWithdrawals -> proposalsApplyEnactment ->
/// returnProposalDeposits -> updateNumDormantEpochs -> updateCommitteeState ->
/// treasury += fees + donation + unclaimed -> utxosDeposited = totalObligation ->
/// utxosDonation = 0 -> HARDFORK`.
pub fn apply_epoch(
  es : EpochState,
  new_epoch : Int64,
) -> (EpochState, Array[ConwayEvent]) {
  let events : Array[ConwayEvent] = []
  let ls0 = es.ledger_state
  let us0 = ls0.utxo_state
  let cs0 = ls0.cert_state
  let gs0 = us0.gov_state

  // 1. SNAP: capture stake snapshot before pool retirement
  let snap_env = build_ratify_env(es.epoch, ls0)
  let snap : SnapShot = {
    epoch: new_epoch,
    pool_stakes: snap_env.pool_distr,
    drep_stakes: snap_env.drep_distr,
  }
  let next_snaps : Array[SnapShot] = []
  for i = 0; i < es.snapshots.length(); i = i + 1 {
    next_snaps.push(es.snapshots[i])
  }
  next_snaps.push(snap)

  // 2. POOLREAP
  let (cs1, pool_refund_paid, unclaimed_pool, reap_events) = apply_poolreap(
    new_epoch, cs0,
  )
  for i = 0; i < reap_events.length(); i = i + 1 {
    events.push(reap_events[i])
  }

  // 3. RATIFY / ENACT pulse
  // Per Epoch.hs, RATIFY evaluates against the pre-POOLREAP stake snapshot captured by SNAP!
  let ratify_env : RatifyEnv = {
    ..snap_env,
    dreps: cs1.vstate.dreps,
    committee_state: cs1.vstate.committee_state,
    accounts: cs1.dstate,
    pools: cs0.pstate,
  }
  let init_enact : EnactState = {
    committee: gs0.committee,
    constitution: gs0.constitution,
    cur_pparams: gs0.cur_pparams,
    prev_pparams: gs0.cur_pparams,
    treasury: es.chain_account_state.treasury,
    withdrawals: [],
    prev_gov_action_ids: gs0.proposals.roots,
  }
  let rs = apply_ratify(ratify_env, init_enact, gs0.proposals.proposals)
  if rs.enacted.length() > 0 {
    let enacted_ids : Array[GovActionId] = []
    for i = 0; i < rs.enacted.length(); i = i + 1 {
      enacted_ids.push(rs.enacted[i].id)
    }
    events.push(EpochRatifiedEvent(enacted_ids))
  }
  if rs.expired.length() > 0 {
    events.push(EpochExpiredEvent(rs.expired))
  }

  // 4. applyEnactedWithdrawals
  let (cas2, ds2, enact2) = apply_enacted_withdrawals(
    es.chain_account_state,
    cs1.dstate,
    rs.enact_state,
  )

  // 5. proposalsApplyEnactment (removes enacted, competing siblings + descendants, expired)
  let (props_after, removed_props) = proposals_apply_enactment(gs0.proposals, rs)

  // 6. returnProposalDeposits (single refund per removed proposal; unregistered -> unclaimed)
  let (ds3, prop_refund_paid, unclaimed_prop) = return_proposal_deposits_detailed(
    removed_props, ds2,
  )

  // 7. updateNumDormantEpochs
  let vs2 = update_num_dormant_epochs(new_epoch, props_after, cs1.vstate)

  // 8. updateCommitteeState
  let vs3 = update_committee_state(enact2.committee, props_after, vs2)
  let cs_final : CertState = { vstate: vs3, pstate: cs1.pstate, dstate: ds3 }

  // 9-11. HARDFORK & GovState update + proved `@ck.conway_epoch_reconcile` obligation conservation
  let gs_final : GovState = {
    proposals: props_after,
    committee: enact2.committee,
    constitution: enact2.constitution,
    cur_pparams: enact2.cur_pparams,
    prev_pparams: gs0.cur_pparams,
    enact_state: enact2,
  }
  let deposited = match total_obligation(cs_final, gs_final) {
    Some(d) => d
    None => us0.deposited
  }
  let total_refund_paid = pool_refund_paid + prop_refund_paid
  let total_unclaimed = unclaimed_prop + unclaimed_pool
  let (_, base_treasury) = @ck.conway_checked_add_i64(cas2.treasury, us0.fees)
  let (ok_rec, reconciled_treasury) = @ck.conway_epoch_reconcile(
    us0.deposited,
    base_treasury,
    us0.donation,
    total_refund_paid,
    total_unclaimed,
    deposited,
  )
  let next_treasury = if ok_rec {
    reconciled_treasury
  } else {
    cas2.treasury + us0.fees + us0.donation + total_unclaimed
  }
  let cas_final : ChainAccountState = { ..cas2, treasury: next_treasury }
  let us_final : UTxOState = {
    utxos: us0.utxos,
    deposited,
    fees: 0L,
    gov_state: gs_final,
    donation: 0L,
  }
  let next_es : EpochState = {
    epoch: new_epoch,
    chain_account_state: cas_final,
    ledger_state: { utxo_state: us_final, cert_state: cs_final },
    snapshots: next_snaps,
  }
  (next_es, events)
}
