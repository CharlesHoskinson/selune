///|
/// Conway CIP-1694 `GOV` transition system (`Gov.hs`, `CLG-013`, `CLG-014`).
/// Validates votes (existence, non-expiration, voter registration/election, role/bootstrap
/// eligibility) and proposals (exact deposit, network IDs, registered return accounts,
/// guardrails script hash, per-purpose `PrevGovActionId` lineage, monotonic hard-fork version,
/// committee conflict/expiration, bootstrap restrictions), preserving exact `OMap` insertion order.

///|
#derive(Eq, Debug)
pub(all) struct GovEnv {
  tx_id : String
  cur_epoch : Int64
  pp : PParams
  guardrails_script_hash : String?
  cert_state : CertState
  cur_committee : Committee?
}

///|
pub fn clone_gov_action_state(g : GovActionState) -> GovActionState {
  let cv : Array[(Credential, Vote)] = []
  for i = 0; i < g.committee_votes.length(); i = i + 1 {
    cv.push(g.committee_votes[i])
  }
  let dv : Array[(Credential, Vote)] = []
  for i = 0; i < g.drep_votes.length(); i = i + 1 {
    dv.push(g.drep_votes[i])
  }
  let sv : Array[(String, Vote)] = []
  for i = 0; i < g.spo_votes.length(); i = i + 1 {
    sv.push(g.spo_votes[i])
  }
  {
    ..g,
    committee_votes: cv,
    drep_votes: dv,
    spo_votes: sv,
  }
}

///|
pub fn clone_proposals_state(ps : ProposalsState) -> ProposalsState {
  let out : Array[GovActionState] = []
  for i = 0; i < ps.proposals.length(); i = i + 1 {
    out.push(clone_gov_action_state(ps.proposals[i]))
  }
  { roots: ps.roots, proposals: out }
}

///|
pub fn lookup_proposal(ps : ProposalsState, id : GovActionId) -> GovActionState? {
  for i = 0; i < ps.proposals.length(); i = i + 1 {
    if ps.proposals[i].id == id {
      return Some(ps.proposals[i])
    }
  }
  None
}

///|
pub fn proposals_with_committee_purpose(
  ps : ProposalsState,
) -> Array[GovActionState] {
  let out : Array[GovActionState] = []
  for i = 0; i < ps.proposals.length(); i = i + 1 {
    match ps.proposals[i].proposal.gov_action {
      UpdateCommittee(..) | NoConfidence(..) => out.push(ps.proposals[i])
      _ => ()
    }
  }
  out
}

///|
fn is_elected_committee_hot_cred(
  cur_committee : Committee?,
  committee_state : CommitteeState,
  hot_cred : Credential,
) -> Bool {
  match cur_committee {
    None => false
    Some(cm) => {
      for i = 0; i < cm.members.length(); i = i + 1 {
        let (cold, _exp) = cm.members[i]
        match lookup_committee_member_state(committee_state, cold) {
          Some(CommitteeHotCredential(h)) =>
            if h == hot_cred {
              return true
            }
          _ => ()
        }
      }
      false
    }
  }
}

///|
fn is_registered_committee_hot_cred(
  committee_state : CommitteeState,
  hot_cred : Credential,
) -> Bool {
  for i = 0; i < committee_state.creds.length(); i = i + 1 {
    match committee_state.creds[i].1 {
      CommitteeHotCredential(h) =>
        if h == hot_cred {
          return true
        }
      _ => ()
    }
  }
  false
}

///|
/// CIP-1694 voter role eligibility per governance action type (`Gov.hs:checkVoter`).
fn voter_allowed_for_action(voter : Voter, action : GovAction) -> Bool {
  match voter {
    CommitteeVoter(_) =>
      match action {
        NoConfidence(..) | UpdateCommittee(..) => false
        _ => true
      }
    DRepVoter(_) => true
    StakePoolVoter(_) =>
      match action {
        NoConfidence(..)
        | UpdateCommittee(..)
        | HardForkInitiation(..)
        | InfoAction => true
        ParameterChange(update~, ..) => update.security_relevant
        TreasuryWithdrawals(..) | NewConstitution(..) => false
      }
  }
}

///|
fn upsert_cred_vote(
  votes : Array[(Credential, Vote)],
  cred : Credential,
  vote : Vote,
) -> Array[(Credential, Vote)] {
  let out : Array[(Credential, Vote)] = []
  let mut replaced = false
  for i = 0; i < votes.length(); i = i + 1 {
    if votes[i].0 == cred {
      out.push((cred, vote))
      replaced = true
    } else {
      out.push(votes[i])
    }
  }
  if !replaced {
    out.push((cred, vote))
  }
  // Canonical sorted order for 4-target determinism (SCR-008)
  for i = 1; i < out.length(); i = i + 1 {
    let cur = out[i]
    let mut j = i - 1
    while j >= 0 && compare_str_lex(out[j].0.key_str(), cur.0.key_str()) > 0 {
      out[j + 1] = out[j]
      j -= 1
    }
    out[j + 1] = cur
  }
  out
}

///|
fn upsert_spo_vote(
  votes : Array[(String, Vote)],
  pool_id : String,
  vote : Vote,
) -> Array[(String, Vote)] {
  let out : Array[(String, Vote)] = []
  let mut replaced = false
  for i = 0; i < votes.length(); i = i + 1 {
    if votes[i].0 == pool_id {
      out.push((pool_id, vote))
      replaced = true
    } else {
      out.push(votes[i])
    }
  }
  if !replaced {
    out.push((pool_id, vote))
  }
  for i = 1; i < out.length(); i = i + 1 {
    let cur = out[i]
    let mut j = i - 1
    while j >= 0 && compare_str_lex(out[j].0, cur.0) > 0 {
      out[j + 1] = out[j]
      j -= 1
    }
    out[j + 1] = cur
  }
  out
}

///|
fn prot_ver_can_follow(prev_ver : ProtVer, next_ver : ProtVer) -> Bool {
  (next_ver.major == prev_ver.major + 1 && next_ver.minor == 0) ||
  (next_ver.major == prev_ver.major && next_ver.minor == prev_ver.minor + 1)
}

///|
fn valid_prev_action_for_purpose(
  ps : ProposalsState,
  root_id : GovActionId?,
  prev : GovActionId?,
  matches_purpose : (GovAction) -> Bool,
) -> Bool {
  if prev == root_id {
    return true
  }
  match prev {
    None => false
    Some(pid) =>
      match lookup_proposal(ps, pid) {
        Some(gas) => matches_purpose(gas.proposal.gov_action)
        None => false
      }
  }
}

///|
fn validate_and_apply_votes(
  env : GovEnv,
  ps : ProposalsState,
  votes : Array[VotingProcedure],
) -> Result[ProposalsState, ConwayGovPredFailure] {
  if votes.length() == 0 {
    return Ok(ps)
  }
  let missing_actions : Array[GovActionId] = []
  let missing_voters : Array[Voter] = []
  let unelected_cc : Array[Credential] = []
  let expired_votes : Array[(Voter, GovActionId)] = []
  let bootstrap_disallowed : Array[(Voter, GovActionId)] = []
  let role_disallowed : Array[(Voter, GovActionId)] = []
  let bootstrap = is_bootstrap_phase(env.pp.protocol_version)

  for i = 0; i < votes.length(); i = i + 1 {
    let vp = votes[i]
    // 1. Check voter existence / election
    match vp.voter {
      CommitteeVoter(hot) =>
        if !is_registered_committee_hot_cred(
          env.cert_state.vstate.committee_state,
          hot,
        ) {
          missing_voters.push(vp.voter)
        } else if !is_elected_committee_hot_cred(
          env.cur_committee,
          env.cert_state.vstate.committee_state,
          hot,
        ) {
          unelected_cc.push(hot)
        }
      DRepVoter(cred) =>
        if lookup_drep(env.cert_state.vstate, cred) is None {
          missing_voters.push(vp.voter)
        }
      StakePoolVoter(pool_id) =>
        if lookup_pool(env.cert_state.pstate, pool_id) is None {
          missing_voters.push(vp.voter)
        }
    }
    // 2. Check target governance action existence & expiration
    match lookup_proposal(ps, vp.action_id) {
      None => missing_actions.push(vp.action_id)
      Some(gas) => {
        if gas.expires_after < env.cur_epoch {
          expired_votes.push((vp.voter, vp.action_id))
        }
        if bootstrap {
          match vp.voter {
            DRepVoter(_) => bootstrap_disallowed.push((vp.voter, vp.action_id))
            _ => ()
          }
        }
        if !voter_allowed_for_action(vp.voter, gas.proposal.gov_action) {
          role_disallowed.push((vp.voter, vp.action_id))
        }
      }
    }
  }
  if missing_voters.length() > 0 {
    return Err(VotersDoNotExist(missing_voters))
  }
  if unelected_cc.length() > 0 {
    return Err(UnelectedCommitteeVoters(unelected_cc))
  }
  if missing_actions.length() > 0 {
    return Err(GovActionsDoNotExist(missing_actions))
  }
  if expired_votes.length() > 0 {
    return Err(VotingOnExpiredGovAction(expired_votes))
  }
  if bootstrap_disallowed.length() > 0 {
    return Err(DisallowedVotesDuringBootstrap(bootstrap_disallowed))
  }
  if role_disallowed.length() > 0 {
    return Err(DisallowedVoters(role_disallowed))
  }

  let next = clone_proposals_state(ps)
  for i = 0; i < votes.length(); i = i + 1 {
    let vp = votes[i]
    for j = 0; j < next.proposals.length(); j = j + 1 {
      if next.proposals[j].id == vp.action_id {
        let g = next.proposals[j]
        next.proposals[j] = match vp.voter {
          CommitteeVoter(hot) => {
            ..g,
            committee_votes: upsert_cred_vote(g.committee_votes, hot, vp.vote),
          }
          DRepVoter(cred) => {
            ..g,
            drep_votes: upsert_cred_vote(g.drep_votes, cred, vp.vote),
          }
          StakePoolVoter(pool_id) => {
            ..g,
            spo_votes: upsert_spo_vote(g.spo_votes, pool_id, vp.vote),
          }
        }
        break
      }
    }
  }
  Ok(next)
}

///|
fn validate_and_apply_proposals(
  env : GovEnv,
  ps : ProposalsState,
  proposals : Array[ProposalProcedure],
) -> Result[ProposalsState, ConwayGovPredFailure] {
  let next = clone_proposals_state(ps)
  let bootstrap = is_bootstrap_phase(env.pp.protocol_version)
  for idx = 0; idx < proposals.length(); idx = idx + 1 {
    let p = proposals[idx]
    if p.deposit != env.pp.gov_action_deposit {
      return Err(
        ProposalDepositIncorrect(
          supplied=p.deposit,
          expected=env.pp.gov_action_deposit,
        ),
      )
    }
    if p.return_addr.network != env.pp.network {
      return Err(ProposalProcedureNetworkIdMismatch(p.return_addr, env.pp.network))
    }
    if lookup_account(env.cert_state.dstate, p.return_addr.cred) is None {
      return Err(ProposalReturnAccountDoesNotExist(p.return_addr))
    }
    match p.gov_action {
      ParameterChange(prev~, update~, guardrails~) => {
        if guardrails != env.guardrails_script_hash {
          return Err(
            InvalidGuardrailsScriptHash(
              supplied=guardrails,
              expected=env.guardrails_script_hash,
            ),
          )
        }
        let ok_prev = valid_prev_action_for_purpose(
          next,
          next.roots.pparam_update,
          prev,
          fn(a) { match a { ParameterChange(..) => true; _ => false } },
        )
        if !ok_prev {
          return Err(InvalidPrevGovActionId(prev))
        }
        match update.min_fee_a {
          Some(v) =>
            if v < 0L {
              return Err(MalformedProposal("negative min_fee_a"))
            }
          None => ()
        }
        match update.min_fee_b {
          Some(v) =>
            if v < 0L {
              return Err(MalformedProposal("negative min_fee_b"))
            }
          None => ()
        }
        match update.max_tx_size {
          Some(v) =>
            if v <= 0 {
              return Err(MalformedProposal("non-positive max_tx_size"))
            }
          None => ()
        }
      }
      HardForkInitiation(prev~, prot_ver~) => {
        let ok_prev = valid_prev_action_for_purpose(
          next,
          next.roots.hard_fork,
          prev,
          fn(a) { match a { HardForkInitiation(..) => true; _ => false } },
        )
        if !ok_prev {
          return Err(InvalidPrevGovActionId(prev))
        }
        let parent_ver = match prev {
          None => env.pp.protocol_version
          Some(pid) =>
            match lookup_proposal(next, pid) {
              Some(gas) =>
                match gas.proposal.gov_action {
                  HardForkInitiation(prot_ver=pv, ..) => pv
                  _ => env.pp.protocol_version
                }
              None => env.pp.protocol_version
            }
        }
        if !prot_ver_can_follow(parent_ver, prot_ver) {
          return Err(ProposalCantFollow(prev_ver=parent_ver, next_ver=prot_ver))
        }
      }
      TreasuryWithdrawals(withdrawals~, guardrails~) => {
        if bootstrap {
          return Err(DisallowedProposalDuringBootstrap("TreasuryWithdrawals"))
        }
        if guardrails != env.guardrails_script_hash {
          return Err(
            InvalidGuardrailsScriptHash(
              supplied=guardrails,
              expected=env.guardrails_script_hash,
            ),
          )
        }
        let wrong_net : Array[AccountAddr] = []
        let missing_accts : Array[AccountAddr] = []
        let mut total = U128::zero()
        for w = 0; w < withdrawals.length(); w = w + 1 {
          let (acct, amt) = withdrawals[w]
          if acct.network != env.pp.network {
            wrong_net.push(acct)
          }
          if lookup_account(env.cert_state.dstate, acct.cred) is None {
            missing_accts.push(acct)
          }
          if amt < 0L {
            return Err(MalformedProposal("negative treasury withdrawal"))
          }
          match U128::from_nonneg_i64(amt) {
            Some(u) =>
              match total.checked_add(u) {
                Some(s) => total = s
                None => return Err(MalformedProposal("treasury withdrawal overflow"))
              }
            None => return Err(MalformedProposal("negative treasury withdrawal"))
          }
        }
        if wrong_net.length() > 0 {
          return Err(TreasuryWithdrawalsNetworkIdMismatch(wrong_net, env.pp.network))
        }
        if missing_accts.length() > 0 {
          return Err(TreasuryWithdrawalReturnAccountsDoNotExist(missing_accts))
        }
        if total.is_zero() {
          return Err(ZeroTreasuryWithdrawals)
        }
      }
      NoConfidence(prev~) => {
        if bootstrap {
          return Err(DisallowedProposalDuringBootstrap("NoConfidence"))
        }
        let ok_prev = valid_prev_action_for_purpose(
          next,
          next.roots.committee,
          prev,
          fn(a) {
            match a {
              NoConfidence(..) | UpdateCommittee(..) => true
              _ => false
            }
          },
        )
        if !ok_prev {
          return Err(InvalidPrevGovActionId(prev))
        }
      }
      UpdateCommittee(prev~, removed~, added~, threshold~) => {
        if bootstrap {
          return Err(DisallowedProposalDuringBootstrap("UpdateCommittee"))
        }
        let ok_prev = valid_prev_action_for_purpose(
          next,
          next.roots.committee,
          prev,
          fn(a) {
            match a {
              NoConfidence(..) | UpdateCommittee(..) => true
              _ => false
            }
          },
        )
        if !ok_prev {
          return Err(InvalidPrevGovActionId(prev))
        }
        if threshold.den == 0UL || threshold.num > threshold.den {
          return Err(MalformedProposal("invalid committee threshold"))
        }
        let conflicts : Array[Credential] = []
        let too_small : Array[(Credential, Int64)] = []
        for a_i = 0; a_i < added.length(); a_i = a_i + 1 {
          let (cred, exp) = added[a_i]
          if exp <= env.cur_epoch {
            too_small.push((cred, exp))
          }
          for r_i = 0; r_i < removed.length(); r_i = r_i + 1 {
            if removed[r_i] == cred {
              conflicts.push(cred)
              break
            }
          }
        }
        if conflicts.length() > 0 {
          return Err(ConflictingCommitteeUpdate(conflicts))
        }
        if too_small.length() > 0 {
          return Err(ExpirationEpochTooSmall(too_small))
        }
      }
      NewConstitution(prev~, ..) => {
        if bootstrap {
          return Err(DisallowedProposalDuringBootstrap("NewConstitution"))
        }
        let ok_prev = valid_prev_action_for_purpose(
          next,
          next.roots.constitution,
          prev,
          fn(a) { match a { NewConstitution(..) => true; _ => false } },
        )
        if !ok_prev {
          return Err(InvalidPrevGovActionId(prev))
        }
      }
      InfoAction => ()
    }
    let gas : GovActionState = {
      id: { tx_id: env.tx_id, action_index: idx },
      committee_votes: [],
      drep_votes: [],
      spo_votes: [],
      proposal: p,
      proposed_in: env.cur_epoch,
      expires_after: env.cur_epoch + env.pp.gov_action_lifetime,
    }
    next.proposals.push(gas)
  }
  Ok(next)
}

///|
/// Execute the Conway `GOV` transition (`Gov.hs:conwayGovTransition`).
pub fn apply_gov(
  env : GovEnv,
  ps : ProposalsState,
  votes : Array[VotingProcedure],
  proposals : Array[ProposalProcedure],
) -> Result[ProposalsState, ConwayGovPredFailure] {
  match validate_and_apply_votes(env, ps, votes) {
    Err(e) => Err(e)
    Ok(after_votes) => validate_and_apply_proposals(env, after_votes, proposals)
  }
}
