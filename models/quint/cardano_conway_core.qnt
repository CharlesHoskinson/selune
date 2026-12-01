// Parameterized Cardano Conway Ledger + CIP-1694 Governance Quint Core Model
// (`CLG-002`..`CLG-005`, `CLG-014`..`CLG-019`, `CLG-023`, `qa-3roles.md`).
//
// Models:
//   - Bounded UTxO map with spend inputs S, collateral inputs C, pure reference inputs R
//   - Reward accounts with registration-time storedDeposit (pre-CERTS UTXOW refund snapshot)
//   - Active DReps (with expiry epochs & CERTS->GOV intra-tx registration/voting visibility)
//   - Constitutional Committee (with irreversible resignation, term expiry, minSize, quorum)
//   - Per-purpose PrevGovActionId lineage (Committee, Constitution, HardFork, PParamUpdate)
//   - Insertion-ordered proposal List preserving OMap/OSet tie-break order
//   - Enactment snapshot vs live proposals
//   - Exact Phase-2 validity tag & collateral-only settlement (`applyPhase2InvalidTx`, `rejectTagMismatch`)
//   - Exact CIP-1694 epoch ratification/enactment priority fold, zero-denominator guard,
//     delaying-action isolation (<= 1/epoch), sibling/descendant pruning, and once-per-proposal
//     deposit refunds (to registered return account or treasury).
//
// Instantiated cleanly (all 8 MUT_* flags false) in `cardano_conway.qnt`,
// and with one single mutant enabled per file in `cardano_conway_mutants/cm1..cm8`.

module cardano_conway_core {
  // === Mutant Flags (one per CM1..CM8) ===
  const MUT_REFUND_CURRENT_PARAM: bool     // CM1 -> violates invGlobalAdaConserved
  const MUT_OMIT_PRUNED_DEPOSIT: bool      // CM2 -> violates invDepositMatchesObligations
  const MUT_PHASE2_INVALID_GOV_LEAK: bool  // CM3 -> violates invPhase2InvalidNoGovLeak
  const MUT_SKIP_TAG_MISMATCH: bool        // CM4 -> violates invValidationTagChecked
  const MUT_ZERO_DENOM_CROSS_MUL: bool     // CM5 -> violates invZeroDenomRejected
  const MUT_OMIT_DELAYING_LOCK: bool       // CM6 -> violates invSingleDelayingAction
  const MUT_SORT_TIES_BY_ID: bool          // CM7 -> violates invInsertionOrderTies
  const MUT_DELETE_REF_INPUTS: bool        // CM8 -> violates invPureRefInputPreserved

  // === Domain Constants ===
  pure val KIND_NO_CONFIDENCE: str = "NoConfidence"
  pure val KIND_UPDATE_COMMITTEE: str = "UpdateCommittee"
  pure val KIND_NEW_CONSTITUTION: str = "NewConstitution"
  pure val KIND_HARD_FORK: str = "HardForkInitiation"
  pure val KIND_PARAM_CHANGE: str = "ParameterChange"
  pure val KIND_TREASURY_WITHDRAWAL: str = "TreasuryWithdrawals"
  pure val KIND_INFO: str = "InfoAction"

  pure val ALL_KINDS: Set[str] = Set(
    KIND_NO_CONFIDENCE,
    KIND_UPDATE_COMMITTEE,
    KIND_NEW_CONSTITUTION,
    KIND_HARD_FORK,
    KIND_PARAM_CHANGE,
    KIND_TREASURY_WITHDRAWAL,
    KIND_INFO
  )

  pure val ACCOUNTS: Set[str] = Set("acc1", "acc2")
  pure val DREPS: Set[str] = Set("drep1", "drep2")
  pure val CC_MEMBERS: Set[str] = Set("cc1", "cc2")
  pure val GOV_ID_POOL: Set[int] = Set(20, 10, 30, 15, 25, 5)

  pure val PURE_REF_TXIN: int = 1
  pure val INITIAL_KEY_DEPOSIT: int = 200
  pure val UPDATED_KEY_DEPOSIT: int = 300
  pure val INITIAL_GOV_DEPOSIT: int = 150
  pure val DREP_DEPOSIT: int = 100
  pure val TX_FEE: int = 20
  pure val COLLATERAL_NET: int = 50
  pure val INITIAL_GLOBAL_ADA: int = 13100
  pure val MAX_PROPOSALS: int = 5
  pure val MAX_EPOCH: int = 6

  // === Types ===
  type UtxoEntry = {
    value: int,
    isScriptLocked: bool,
    isRefScriptHolder: bool,
  }

  type AccountEntry = {
    registered: bool,
    balance: int,
    storedDeposit: int,
    drepDeleg: str,
  }

  type DRepEntry = {
    registered: bool,
    storedDeposit: int,
    expiryEpoch: int,
    stake: int,
  }

  type CcMemberEntry = {
    hotAuthorized: bool,
    resigned: bool,
    termEpoch: int,
  }

  type CommitteeState = {
    active: bool,
    members: str -> CcMemberEntry,
    minSize: int,
    threshNum: int,
    threshDen: int,
  }

  type PrevIds = {
    committee: int,
    constitution: int,
    hardFork: int,
    pparam: int,
  }

  type EnactSnapshot = {
    prevIds: PrevIds,
    ppKeyDeposit: int,
    ppGovDeposit: int,
    committee: CommitteeState,
    constitutionVer: int,
    protocolVer: int,
    treasury: int,
  }

  type Proposal = {
    govId: int,
    kind: str,
    parentId: int,
    returnAcc: str,
    storedDeposit: int,
    expiresAfter: int,
    withdrawalAmt: int,
    newKeyDeposit: int,
    ccVotes: str -> str,
    drepVotes: str -> str,
    spoYes: int,
    spoDenom: int,
    drepThreshNum: int,
    drepThreshDen: int,
    spoThreshNum: int,
    spoThreshDen: int,
  }

  type RatifyFoldState = {
    enact: EnactSnapshot,
    delayed: bool,
    enactedIds: Set[int],
    enactedDelayingCount: int,
    expiredIds: Set[int],
    withdrawalsPaid: str -> int,
    zeroDenomViolation: bool,
    tieOrderViolation: bool,
  }

  // === Pure Helpers ===

  // Exact CIP-1694 priority order (CLG-016, qa-3roles.md #4):
  // NoConfidence > UpdateCommittee > NewConstitution > HardForkInitiation
  //   > ParameterChange > TreasuryWithdrawals > InfoAction
  pure def actionPriority(k: str): int =
    if (k == KIND_NO_CONFIDENCE) 0
    else if (k == KIND_UPDATE_COMMITTEE) 1
    else if (k == KIND_NEW_CONSTITUTION) 2
    else if (k == KIND_HARD_FORK) 3
    else if (k == KIND_PARAM_CHANGE) 4
    else if (k == KIND_TREASURY_WITHDRAWAL) 5
    else 6

  pure def isDelayingAction(k: str): bool =
    k == KIND_NO_CONFIDENCE or
    k == KIND_UPDATE_COMMITTEE or
    k == KIND_NEW_CONSTITUTION or
    k == KIND_HARD_FORK

  pure def actionPurpose(k: str): str =
    if (k == KIND_NO_CONFIDENCE or k == KIND_UPDATE_COMMITTEE) "Committee"
    else if (k == KIND_NEW_CONSTITUTION) "Constitution"
    else if (k == KIND_HARD_FORK) "HardFork"
    else if (k == KIND_PARAM_CHANGE) "PParamUpdate"
    else "None"

  pure def getPrevId(prev: PrevIds, purpose: str): int =
    if (purpose == "Committee") prev.committee
    else if (purpose == "Constitution") prev.constitution
    else if (purpose == "HardFork") prev.hardFork
    else if (purpose == "PParamUpdate") prev.pparam
    else 0

  pure def setPrevId(prev: PrevIds, purpose: str, newId: int): PrevIds =
    if (purpose == "Committee") { ...prev, committee: newId }
    else if (purpose == "Constitution") { ...prev, constitution: newId }
    else if (purpose == "HardFork") { ...prev, hardFork: newId }
    else if (purpose == "PParamUpdate") { ...prev, pparam: newId }
    else prev

  // Exact zero-denominator rational threshold predicate (Ratify.hs:132,177,235):
  // qn == 0 -> accepted; qn > 0 and denom == 0 -> REJECTED (false) unless CM5 enabled!
  pure def meetsThreshold(
    yes: int,
    denom: int,
    qn: int,
    qd: int,
    bugZeroDenom: bool
  ): bool =
    if (qn == 0) true
    else if (bugZeroDenom) yes * qd >= denom * qn
    else denom > 0 and yes * qd >= denom * qn

  pure def zeroDenomTriggered(denom: int, qn: int): bool =
    qn > 0 and denom == 0

  pure def activeCcMembers(comm: CommitteeState, curEpoch: int): Set[str] =
    CC_MEMBERS.filter(m => {
      val st = comm.members.get(m)
      st.hotAuthorized and not(st.resigned) and curEpoch <= st.termEpoch
    })

  pure def ccVoteTotals(p: Proposal, comm: CommitteeState, curEpoch: int): (int, int) = {
    val active = activeCcMembers(comm, curEpoch)
    val yes = active.fold(0, (acc, m) => acc + (if (p.ccVotes.get(m) == "Yes") 1 else 0))
    val denom = active.fold(0, (acc, m) => acc + (if (p.ccVotes.get(m) != "Abstain") 1 else 0))
    (yes, denom)
  }

  pure def drepVoteTotals(p: Proposal, curDreps: str -> DRepEntry, curEpoch: int): (int, int) = {
    val active = DREPS.filter(d => {
      val st = curDreps.get(d)
      st.registered and curEpoch <= st.expiryEpoch
    })
    val yes = active.fold(0, (acc, d) =>
      acc + (if (p.drepVotes.get(d) == "Yes") curDreps.get(d).stake else 0)
    )
    val denom = active.fold(0, (acc, d) =>
      acc + (if (p.drepVotes.get(d) != "Abstain") curDreps.get(d).stake else 0)
    )
    (yes, denom)
  }

  pure def ccRequired(kind: str): bool =
    kind != KIND_NO_CONFIDENCE and kind != KIND_UPDATE_COMMITTEE and kind != KIND_INFO

  pure def checkProposalRatifiable(
    p: Proposal,
    enact: EnactSnapshot,
    curDreps: str -> DRepEntry,
    curEpoch: int,
    delayed: bool,
    bugZeroDenom: bool,
    bugOmitDelay: bool
  ): bool = {
    val purpose = actionPurpose(p.kind)
    val prevOk = (purpose == "None") or (p.parentId == getPrevId(enact.prevIds, purpose))
    val notDelayed = bugOmitDelay or not(delayed)
    val canWithdraw = (p.kind != KIND_TREASURY_WITHDRAWAL) or (p.withdrawalAmt <= enact.treasury)
    val isInfo = (p.kind == KIND_INFO)

    val ccT = ccVoteTotals(p, enact.committee, curEpoch)
    val ccYes = ccT._1
    val ccDenom = ccT._2
    val ccActiveCount = activeCcMembers(enact.committee, curEpoch).size()
    val ccOk =
      if (not(ccRequired(p.kind))) true
      else if (not(enact.committee.active)) false
      else if (ccActiveCount < enact.committee.minSize) false
      else meetsThreshold(ccYes, ccDenom, enact.committee.threshNum, enact.committee.threshDen, bugZeroDenom)

    val drepT = drepVoteTotals(p, curDreps, curEpoch)
    val drepOk = meetsThreshold(drepT._1, drepT._2, p.drepThreshNum, p.drepThreshDen, bugZeroDenom)
    val spoOk = meetsThreshold(p.spoYes, p.spoDenom, p.spoThreshNum, p.spoThreshDen, bugZeroDenom)

    not(isInfo) and prevOk and notDelayed and canWithdraw and ccOk and drepOk and spoOk
  }

  pure def proposalHadZeroDenom(
    p: Proposal,
    enact: EnactSnapshot,
    curDreps: str -> DRepEntry,
    curEpoch: int
  ): bool = {
    val ccT = ccVoteTotals(p, enact.committee, curEpoch)
    val drepT = drepVoteTotals(p, curDreps, curEpoch)
    val ccZero = ccRequired(p.kind) and zeroDenomTriggered(ccT._2, enact.committee.threshNum)
    val drepZero = zeroDenomTriggered(drepT._2, p.drepThreshNum)
    val spoZero = zeroDenomTriggered(p.spoDenom, p.spoThreshNum)
    ccZero or drepZero or spoZero
  }

  pure def enactAction(p: Proposal, enact: EnactSnapshot): EnactSnapshot = {
    val purpose = actionPurpose(p.kind)
    val nextPrev = setPrevId(enact.prevIds, purpose, p.govId)
    if (p.kind == KIND_NO_CONFIDENCE) {
      { ...enact, prevIds: nextPrev, committee: { ...enact.committee, active: false } }
    } else if (p.kind == KIND_UPDATE_COMMITTEE) {
      { ...enact, prevIds: nextPrev, committee: { ...enact.committee, active: true } }
    } else if (p.kind == KIND_NEW_CONSTITUTION) {
      { ...enact, prevIds: nextPrev, constitutionVer: enact.constitutionVer + 1 }
    } else if (p.kind == KIND_HARD_FORK) {
      { ...enact, prevIds: nextPrev, protocolVer: enact.protocolVer + 1 }
    } else if (p.kind == KIND_PARAM_CHANGE) {
      { ...enact, prevIds: nextPrev, ppKeyDeposit: p.newKeyDeposit }
    } else if (p.kind == KIND_TREASURY_WITHDRAWAL) {
      { ...enact, treasury: enact.treasury - p.withdrawalAmt }
    } else {
      enact
    }
  }

  // Insert proposal into a list sorted by ascending govId (used ONLY under buggy CM7)
  pure def insertSortedById(xs: List[Proposal], prop: Proposal): List[Proposal] = {
    val smaller = xs.foldl(List(), (acc, x) => if (x.govId < prop.govId) acc.append(x) else acc)
    val larger = xs.foldl(List(), (acc, x) => if (x.govId >= prop.govId) acc.append(x) else acc)
    smaller.append(prop).concat(larger)
  }

  pure def sortListById(xs: List[Proposal]): List[Proposal] =
    xs.foldl(List(), (acc, x) => insertSortedById(acc, x))

  // Order proposals by exact CIP-1694 priority; preserve insertion order on ties (unless CM7)
  pure def orderProposals(props: List[Proposal], bugSortById: bool): List[Proposal] =
    List(0, 1, 2, 3, 4, 5, 6).foldl(List(), (acc, prio) => {
      val bucket = props.foldl(List(), (b, p) => if (actionPriority(p.kind) == prio) b.append(p) else b)
      val orderedBucket = if (bugSortById) sortListById(bucket) else bucket
      acc.concat(orderedBucket)
    })

  // Find index of govId in original insertion-ordered proposal list (-1 if absent)
  pure def indexInList(props: List[Proposal], targetId: int): int = {
    val res = props.foldl((0, -1), (st, p) =>
      if (st._2 >= 0) (st._1 + 1, st._2)
      else if (p.govId == targetId) (st._1 + 1, st._1)
      else (st._1 + 1, -1)
    )
    res._2
  }

  // Detect if enacting `p` bypassed an earlier-inserted equal-priority proposal `q` that was also
  // cleanly ratifiable at the exact same EnactSnapshot (catches CM7!)
  pure def bypassedEarlierTie(
    origProps: List[Proposal],
    p: Proposal,
    enactedIds: Set[int],
    enact: EnactSnapshot,
    curDreps: str -> DRepEntry,
    curEpoch: int,
    delayed: bool
  ): bool = {
    val pIdx = indexInList(origProps, p.govId)
    origProps.foldl(false, (hit, q) =>
      hit or (
        q.govId != p.govId and
        indexInList(origProps, q.govId) < pIdx and
        actionPriority(q.kind) == actionPriority(p.kind) and
        not(enactedIds.contains(q.govId)) and
        checkProposalRatifiable(q, enact, curDreps, curEpoch, delayed, false, false)
      )
    )
  }

  pure def reachSurvivingStep(
    candidates: List[Proposal],
    finalPrev: PrevIds,
    cur: Set[int]
  ): Set[int] =
    candidates.foldl(cur, (acc, p) => {
      val purpose = actionPurpose(p.kind)
      val ok = (purpose == "None") or
        (p.parentId == getPrevId(finalPrev, purpose)) or
        acc.contains(p.parentId)
      if (ok) acc.union(Set(p.govId)) else acc
    })

  // Compute surviving proposal IDs after enactment & expiration via bounded lineage reachability
  // (prunes competing siblings and all descendants of pruned/expired proposals)
  pure def computeSurvivingIds(
    origProps: List[Proposal],
    enactedIds: Set[int],
    expiredIds: Set[int],
    finalPrev: PrevIds
  ): Set[int] = {
    val candidates = origProps.foldl(List(), (acc, p) =>
      if (not(enactedIds.contains(p.govId)) and not(expiredIds.contains(p.govId))) acc.append(p)
      else acc
    )
    // Fixed-point over <= MAX_PROPOSALS = 5 passes
    val s1 = reachSurvivingStep(candidates, finalPrev, Set())
    val s2 = reachSurvivingStep(candidates, finalPrev, s1)
    val s3 = reachSurvivingStep(candidates, finalPrev, s2)
    val s4 = reachSurvivingStep(candidates, finalPrev, s3)
    reachSurvivingStep(candidates, finalPrev, s4)
  }

  pure def utxoValueSum(u: int -> UtxoEntry): int =
    u.keys().fold(0, (acc, k) => acc + u.get(k).value)

  pure def accountsBalanceSum(accs: str -> AccountEntry): int =
    ACCOUNTS.fold(0, (acc, a) => acc + accs.get(a).balance)

  pure def accountsDepositSum(accs: str -> AccountEntry): int =
    ACCOUNTS.fold(0, (acc, a) => acc + (if (accs.get(a).registered) accs.get(a).storedDeposit else 0))

  pure def drepsDepositSum(ds: str -> DRepEntry): int =
    DREPS.fold(0, (acc, d) => acc + (if (ds.get(d).registered) ds.get(d).storedDeposit else 0))

  pure def proposalsDepositSum(props: List[Proposal]): int =
    props.foldl(0, (acc, p) => acc + p.storedDeposit)

  pure def defaultYesVotes(voters: Set[str]): str -> str =
    voters.mapBy(_ => "Yes")

  pure def defaultAbstainVotes(voters: Set[str]): str -> str =
    voters.mapBy(_ => "Abstain")

  // === State Variables ===
  var epoch: int
  var utxo: int -> UtxoEntry
  var nextTxIn: int
  var accounts: str -> AccountEntry
  var dreps: str -> DRepEntry
  var enactState: EnactSnapshot
  var epochStartEnactSnapshot: EnactSnapshot
  var proposals: List[Proposal]
  var usedGovIds: Set[int]
  var reserves: int
  var fees: int
  var utxosDeposited: int
  var donations: int

  // Observability / Witness & Invariant Counters
  var validTxCommittedCount: int
  var collateralSettledCount: int
  var tagMismatchRejectedCount: int
  var totalEnactedCount: int
  var totalPrunedCount: int
  var totalExpiredCount: int
  var maxEpochDelayingEnacted: int
  var phase2InvalidLeaked: bool
  var tagMismatchCommitted: bool
  var zeroDenomRatified: bool
  var tieOrderViolation: bool
  var refInputDeleted: bool

  // === Derived Accounting Values ===
  val totalObligations: int =
    accountsDepositSum(accounts) + drepsDepositSum(dreps) + proposalsDepositSum(proposals)

  val globalAda: int =
    utxoValueSum(utxo) +
    accountsBalanceSum(accounts) +
    enactState.treasury +
    reserves +
    fees +
    utxosDeposited +
    donations

  // === Initial State ===
  pure val initialCommittee: CommitteeState = {
    active: true,
    members: Map(
      "cc1" -> { hotAuthorized: true, resigned: false, termEpoch: 5 },
      "cc2" -> { hotAuthorized: true, resigned: false, termEpoch: 2 }
    ),
    minSize: 1,
    threshNum: 1,
    threshDen: 2,
  }

  pure val initialEnact: EnactSnapshot = {
    prevIds: { committee: 0, constitution: 0, hardFork: 0, pparam: 0 },
    ppKeyDeposit: INITIAL_KEY_DEPOSIT,
    ppGovDeposit: INITIAL_GOV_DEPOSIT,
    committee: initialCommittee,
    constitutionVer: 1,
    protocolVer: 9,
    treasury: 1000,
  }

  action init = all {
    epoch' = 1,
    utxo' = Map(
      1 -> { value: 500, isScriptLocked: false, isRefScriptHolder: true },
      2 -> { value: 2000, isScriptLocked: false, isRefScriptHolder: false },
      3 -> { value: 2000, isScriptLocked: false, isRefScriptHolder: false },
      4 -> { value: 1000, isScriptLocked: false, isRefScriptHolder: false },
      5 -> { value: 1000, isScriptLocked: false, isRefScriptHolder: false }
    ),
    nextTxIn' = 6,
    accounts' = Map(
      "acc1" -> { registered: true, balance: 100, storedDeposit: INITIAL_KEY_DEPOSIT, drepDeleg: "drep1" },
      "acc2" -> { registered: true, balance: 0, storedDeposit: INITIAL_KEY_DEPOSIT, drepDeleg: "drep1" }
    ),
    dreps' = Map(
      "drep1" -> { registered: true, storedDeposit: DREP_DEPOSIT, expiryEpoch: 3, stake: 600 },
      "drep2" -> { registered: false, storedDeposit: 0, expiryEpoch: 0, stake: 400 }
    ),
    enactState' = initialEnact,
    epochStartEnactSnapshot' = initialEnact,
    proposals' = List(),
    usedGovIds' = Set(),
    reserves' = 5000,
    fees' = 0,
    utxosDeposited' = INITIAL_KEY_DEPOSIT + INITIAL_KEY_DEPOSIT + DREP_DEPOSIT,
    donations' = 0,
    validTxCommittedCount' = 0,
    collateralSettledCount' = 0,
    tagMismatchRejectedCount' = 0,
    totalEnactedCount' = 0,
    totalPrunedCount' = 0,
    totalExpiredCount' = 0,
    maxEpochDelayingEnacted' = 0,
    phase2InvalidLeaked' = false,
    tagMismatchCommitted' = false,
    zeroDenomRatified' = false,
    tieOrderViolation' = false,
    refInputDeleted' = false,
  }

  // === Transitions ===

  // 1. applyValidTx (CLG-002, CLG-003, CLG-008..CLG-014, CLG-019):
  // Runs CERTS -> GOV (post-cert) while UTXOW receives pre-CERTS refund snapshot.
  // UTxO frame: U' = (U \ {spendId}) ∪ {nextTxIn -> changeOut}; pure reference input refId untouched.
  //
  // certOp: "none" | "regDrep2" | "deregAcc2" | "resignCc1" | "resignCc2"
  // govOp:  "none" | "propose" | "voteAllYes" | "voteDrepAbstain"
  action applyValidTx(
    spendId: int,
    refId: int,
    certOp: str,
    govOp: str,
    propId: int,
    propKind: str,
    parentIsExisting: bool,
    donationAmt: int,
    withdrawAcc1: bool
  ): bool = {
    val preAccs = accounts
    val preDreps = dreps
    val spendOk = utxo.keys().contains(spendId) and spendId != PURE_REF_TXIN
    val refOk = utxo.keys().contains(refId) and refId != spendId
    val inVal = if (spendOk) utxo.get(spendId).value else 0

    // Stage 1: CERTS
    val certValid =
      if (certOp == "none") true
      else if (certOp == "regDrep2") not(dreps.get("drep2").registered)
      else if (certOp == "deregAcc2") preAccs.get("acc2").registered and preAccs.get("acc2").balance == 0
      else if (certOp == "resignCc1") not(enactState.committee.members.get("cc1").resigned)
      else if (certOp == "resignCc2") not(enactState.committee.members.get("cc2").resigned)
      else false

    val postCertAccs =
      if (certOp == "deregAcc2") {
        accounts.set("acc2", { ...accounts.get("acc2"), registered: false, storedDeposit: 0 })
      } else accounts

    val postCertDreps =
      if (certOp == "regDrep2") {
        dreps.set("drep2", { registered: true, storedDeposit: DREP_DEPOSIT, expiryEpoch: epoch + 2, stake: 400 })
      } else dreps

    val postCertCommittee =
      if (certOp == "resignCc1") {
        {
          ...enactState.committee,
          members: enactState.committee.members.set("cc1", { ...enactState.committee.members.get("cc1"), hotAuthorized: false, resigned: true })
        }
      } else if (certOp == "resignCc2") {
        {
          ...enactState.committee,
          members: enactState.committee.members.set("cc2", { ...enactState.committee.members.get("cc2"), hotAuthorized: false, resigned: true })
        }
      } else enactState.committee

    // Pre-CERTS stored refund (CM1 bug: refunds current ppKeyDeposit instead of pre-CERTS storedDeposit!)
    val storedRefundActual = if (certOp == "deregAcc2") preAccs.get("acc2").storedDeposit else 0
    val txRefund =
      if (certOp == "deregAcc2") {
        if (MUT_REFUND_CURRENT_PARAM) enactState.ppKeyDeposit else storedRefundActual
      } else 0
    val certDeposit = if (certOp == "regDrep2") DREP_DEPOSIT else 0

    // Reward withdrawal (post-bootstrap requires DRep delegation and full drain)
    val wdrlAmt =
      if (withdrawAcc1 and postCertAccs.get("acc1").registered and postCertAccs.get("acc1").balance > 0 and postCertAccs.get("acc1").drepDeleg != "")
        postCertAccs.get("acc1").balance
      else 0
    val wdrlOk = not(withdrawAcc1) or wdrlAmt > 0
    val finalAccs =
      if (wdrlAmt > 0) postCertAccs.set("acc1", { ...postCertAccs.get("acc1"), balance: 0 })
      else postCertAccs

    // Stage 2: GOV (sees post-CERTS DReps, accounts, and committee!)
    val purpose = actionPurpose(propKind)
    val existingSamePurpose = proposals.foldl(List(), (acc, p) =>
      if (actionPurpose(p.kind) == purpose and purpose != "None") acc.append(p) else acc
    )
    val resolvedParent =
      if (purpose == "None") 0
      else if (parentIsExisting and existingSamePurpose.length() > 0) existingSamePurpose.head().govId
      else getPrevId(enactState.prevIds, purpose)

    val propCanSubmit =
      govOp == "propose" and
      GOV_ID_POOL.contains(propId) and
      not(usedGovIds.contains(propId)) and
      ALL_KINDS.contains(propKind) and
      proposals.length() < MAX_PROPOSALS and
      finalAccs.get("acc1").registered and
      (not(parentIsExisting) or existingSamePurpose.length() > 0)

    val newProp: Proposal = {
      govId: propId,
      kind: propKind,
      parentId: resolvedParent,
      returnAcc: if (propKind == KIND_INFO and finalAccs.get("acc2").registered) "acc2" else "acc1",
      storedDeposit: enactState.ppGovDeposit,
      expiresAfter: epoch + 1,
      withdrawalAmt: if (propKind == KIND_TREASURY_WITHDRAWAL) 200 else 0,
      newKeyDeposit: if (propKind == KIND_PARAM_CHANGE) UPDATED_KEY_DEPOSIT else enactState.ppKeyDeposit,
      ccVotes: defaultYesVotes(CC_MEMBERS),
      drepVotes: defaultYesVotes(DREPS),
      spoYes: 2,
      spoDenom: 2,
      drepThreshNum: 1,
      drepThreshDen: 2,
      spoThreshNum: 1,
      spoThreshDen: 2,
    }

    val govValid =
      if (govOp == "none") true
      else if (govOp == "propose") propCanSubmit
      else if (govOp == "voteAllYes") proposals.length() > 0 and (postCertDreps.get("drep1").registered or postCertDreps.get("drep2").registered)
      else if (govOp == "voteDrepAbstain") proposals.length() > 0 and postCertDreps.get("drep1").registered
      else false

    val propDeposit = if (govOp == "propose") enactState.ppGovDeposit else 0

    val nextProposals =
      if (govOp == "propose") proposals.append(newProp)
      else if (govOp == "voteAllYes")
        proposals.foldl(List(), (acc, p) => acc.append({ ...p, ccVotes: defaultYesVotes(CC_MEMBERS), drepVotes: defaultYesVotes(DREPS) }))
      else if (govOp == "voteDrepAbstain")
        proposals.foldl(List(), (acc, p) => acc.append({ ...p, drepVotes: defaultAbstainVotes(DREPS) }))
      else proposals

    // Voting extends active DRep expiry (CLG-012)
    val finalDreps =
      if (govOp == "voteAllYes" or govOp == "voteDrepAbstain") {
        DREPS.mapBy(d => {
          val st = postCertDreps.get(d)
          if (st.registered) { ...st, expiryEpoch: epoch + 2 } else st
        })
      } else postCertDreps

    // Stage 3: UTXOW / UTXO value preservation (CLG-003)
    val totalDeposit = certDeposit + propDeposit
    val consumed = inVal + txRefund + wdrlAmt
    val outVal = consumed - TX_FEE - totalDeposit - donationAmt
    val valueConserved = (donationAmt >= 0) and (outVal >= 0) and (consumed == outVal + TX_FEE + totalDeposit + donationAmt)

    val removedIds = if (MUT_DELETE_REF_INPUTS) Set(spendId, refId) else Set(spendId)
    val remainingKeys = utxo.keys().exclude(removedIds)
    val baseUtxo = remainingKeys.mapBy(k => utxo.get(k))
    val nextUtxo =
      if (outVal > 0) baseUtxo.put(nextTxIn, { value: outVal, isScriptLocked: false, isRefScriptHolder: false })
      else baseUtxo

    all {
      spendOk,
      refOk,
      certValid,
      wdrlOk,
      govValid,
      valueConserved,
      utxo' = nextUtxo,
      nextTxIn' = if (outVal > 0) nextTxIn + 1 else nextTxIn,
      accounts' = finalAccs,
      dreps' = finalDreps,
      enactState' = { ...enactState, committee: postCertCommittee },
      epochStartEnactSnapshot' = epochStartEnactSnapshot,
      proposals' = nextProposals,
      usedGovIds' = if (govOp == "propose") usedGovIds.union(Set(propId)) else usedGovIds,
      reserves' = reserves,
      fees' = fees + TX_FEE,
      utxosDeposited' = utxosDeposited + totalDeposit - storedRefundActual,
      donations' = donations + donationAmt,
      epoch' = epoch,
      validTxCommittedCount' = validTxCommittedCount + 1,
      collateralSettledCount' = collateralSettledCount,
      tagMismatchRejectedCount' = tagMismatchRejectedCount,
      totalEnactedCount' = totalEnactedCount,
      totalPrunedCount' = totalPrunedCount,
      totalExpiredCount' = totalExpiredCount,
      maxEpochDelayingEnacted' = maxEpochDelayingEnacted,
      phase2InvalidLeaked' = phase2InvalidLeaked,
      tagMismatchCommitted' = tagMismatchCommitted,
      zeroDenomRatified' = zeroDenomRatified,
      tieOrderViolation' = tieOrderViolation,
      refInputDeleted' = (refInputDeleted or not(nextUtxo.keys().contains(refId))),
    }
  }

  // 2. applyPhase2InvalidTx (CLG-005, CLG-019):
  // When isValidTag == false and scriptHookPass == false:
  //   U' = (U \ {collatId}) ∪ O_c, net collateral added to fees;
  //   ALL staged certs, governance updates, withdrawals, and donations are DISCARDED!
  // CM3 leaks a staged governance/cert change; CM4 omits the scriptHookPass == false check!
  action applyPhase2InvalidTx(
    collatId: int,
    isValidTag: bool,
    scriptHookPass: bool
  ): bool = {
    val collatOk =
      utxo.keys().contains(collatId) and
      collatId != PURE_REF_TXIN and
      not(utxo.get(collatId).isScriptLocked) and
      utxo.get(collatId).value >= COLLATERAL_NET

    val tagOk = (not(isValidTag)) and (MUT_SKIP_TAG_MISMATCH or not(scriptHookPass))
    val retVal = if (collatOk) utxo.get(collatId).value - COLLATERAL_NET else 0
    val baseUtxo = utxo.keys().exclude(Set(collatId)).mapBy(k => utxo.get(k))
    val nextUtxo =
      if (retVal > 0) baseUtxo.put(nextTxIn, { value: retVal, isScriptLocked: false, isRefScriptHolder: false })
      else baseUtxo

    // Under CM3, a staged DRep expiry extension / governance vote leaks despite Phase2Invalid!
    val leakedDreps =
      if (MUT_PHASE2_INVALID_GOV_LEAK) {
        dreps.set("drep1", { ...dreps.get("drep1"), expiryEpoch: epoch + 10 })
      } else dreps

    all {
      collatOk,
      tagOk,
      utxo' = nextUtxo,
      nextTxIn' = if (retVal > 0) nextTxIn + 1 else nextTxIn,
      accounts' = accounts,
      dreps' = leakedDreps,
      enactState' = enactState,
      epochStartEnactSnapshot' = epochStartEnactSnapshot,
      proposals' = proposals,
      usedGovIds' = usedGovIds,
      reserves' = reserves,
      fees' = fees + COLLATERAL_NET,
      utxosDeposited' = utxosDeposited,
      donations' = donations,
      epoch' = epoch,
      validTxCommittedCount' = validTxCommittedCount,
      collateralSettledCount' = collateralSettledCount + 1,
      tagMismatchRejectedCount' = tagMismatchRejectedCount,
      totalEnactedCount' = totalEnactedCount,
      totalPrunedCount' = totalPrunedCount,
      totalExpiredCount' = totalExpiredCount,
      maxEpochDelayingEnacted' = maxEpochDelayingEnacted,
      phase2InvalidLeaked' = (phase2InvalidLeaked or MUT_PHASE2_INVALID_GOV_LEAK),
      tagMismatchCommitted' = (tagMismatchCommitted or (isValidTag != scriptHookPass)),
      zeroDenomRatified' = zeroDenomRatified,
      tieOrderViolation' = tieOrderViolation,
      refInputDeleted' = refInputDeleted,
    }
  }

  // 3. rejectTagMismatch (CLG-005):
  // When isValidTag disagrees with scriptHookPass, reject with ZERO ledger state change!
  action rejectTagMismatch(isValidTag: bool, scriptHookPass: bool): bool = all {
    isValidTag != scriptHookPass,
    utxo' = utxo,
    nextTxIn' = nextTxIn,
    accounts' = accounts,
    dreps' = dreps,
    enactState' = enactState,
    epochStartEnactSnapshot' = epochStartEnactSnapshot,
    proposals' = proposals,
    usedGovIds' = usedGovIds,
    reserves' = reserves,
    fees' = fees,
    utxosDeposited' = utxosDeposited,
    donations' = donations,
    epoch' = epoch,
    validTxCommittedCount' = validTxCommittedCount,
    collateralSettledCount' = collateralSettledCount,
    tagMismatchRejectedCount' = tagMismatchRejectedCount + 1,
    totalEnactedCount' = totalEnactedCount,
    totalPrunedCount' = totalPrunedCount,
    totalExpiredCount' = totalExpiredCount,
    maxEpochDelayingEnacted' = maxEpochDelayingEnacted,
    phase2InvalidLeaked' = phase2InvalidLeaked,
    tagMismatchCommitted' = tagMismatchCommitted,
    zeroDenomRatified' = zeroDenomRatified,
    tieOrderViolation' = tieOrderViolation,
    refInputDeleted' = refInputDeleted,
  }

  // 4. epochRatifyEnact (CLG-015, CLG-016, CLG-017, CLG-018):
  // Runs exact priority-ordered RATIFY/ENACT fold preserving insertion order on ties,
  // zero-denominator guard, delaying-action lock (<= 1/epoch), sibling/descendant pruning,
  // once-per-proposal deposit refunds (registered account or treasury), and donation flush.
  action epochRatifyEnact: bool = {
    val ordered = orderProposals(proposals, MUT_SORT_TIES_BY_ID)
    val initFold: RatifyFoldState = {
      enact: enactState,
      delayed: false,
      enactedIds: Set(),
      enactedDelayingCount: 0,
      expiredIds: Set(),
      withdrawalsPaid: ACCOUNTS.mapBy(_ => 0),
      zeroDenomViolation: false,
      tieOrderViolation: false,
    }
    val folded = ordered.foldl(initFold, (rs, p) => {
      val accepted = checkProposalRatifiable(
        p,
        rs.enact,
        dreps,
        epoch,
        rs.delayed,
        MUT_ZERO_DENOM_CROSS_MUL,
        MUT_OMIT_DELAYING_LOCK
      )
      if (accepted) {
        val zeroHit = proposalHadZeroDenom(p, rs.enact, dreps, epoch)
        val tieHit = bypassedEarlierTie(
          proposals, p, rs.enactedIds, rs.enact, dreps, epoch, rs.delayed
        )
        val nextEnact = enactAction(p, rs.enact)
        val nextWdrl =
          if (p.kind == KIND_TREASURY_WITHDRAWAL) {
            rs.withdrawalsPaid.set(p.returnAcc, rs.withdrawalsPaid.get(p.returnAcc) + p.withdrawalAmt)
          } else rs.withdrawalsPaid
        {
          enact: nextEnact,
          delayed: rs.delayed or isDelayingAction(p.kind),
          enactedIds: rs.enactedIds.union(Set(p.govId)),
          enactedDelayingCount: rs.enactedDelayingCount + (if (isDelayingAction(p.kind)) 1 else 0),
          expiredIds: rs.expiredIds,
          withdrawalsPaid: nextWdrl,
          zeroDenomViolation: rs.zeroDenomViolation or zeroHit,
          tieOrderViolation: rs.tieOrderViolation or tieHit,
        }
      } else if (p.expiresAfter < epoch) {
        { ...rs, expiredIds: rs.expiredIds.union(Set(p.govId)) }
      } else {
        rs
      }
    })

    // Prune competing siblings and descendants against updated per-purpose PrevGovActionIds
    val survivingIds = computeSurvivingIds(
      proposals,
      folded.enactedIds,
      folded.expiredIds,
      folded.enact.prevIds
    )
    val nextProposals = proposals.foldl(List(), (acc, p) =>
      if (survivingIds.contains(p.govId)) acc.append(p) else acc
    )
    val prunedIds = proposals.foldl(Set(), (acc, p) =>
      if (not(survivingIds.contains(p.govId)) and not(folded.enactedIds.contains(p.govId)) and not(folded.expiredIds.contains(p.govId)))
        acc.union(Set(p.govId))
      else acc
    )

    // Refund deposits ONCE per removed proposal (CM2 omits pruned sibling deposit refund!)
    val refundEligible = proposals.foldl(List(), (acc, p) => {
      val removed = not(survivingIds.contains(p.govId))
      val isPruned = prunedIds.contains(p.govId)
      if (removed and (not(MUT_OMIT_PRUNED_DEPOSIT) or not(isPruned))) acc.append(p)
      else acc
    })

    val refundedTotal = refundEligible.foldl(0, (acc, p) => acc + p.storedDeposit)
    val accRefunds = refundEligible.foldl(ACCOUNTS.mapBy(_ => 0), (m, p) =>
      if (accounts.get(p.returnAcc).registered) {
        m.set(p.returnAcc, m.get(p.returnAcc) + p.storedDeposit)
      } else m
    )
    val unclaimedToTreasury = refundEligible.foldl(0, (acc, p) =>
      acc + (if (not(accounts.get(p.returnAcc).registered)) p.storedDeposit else 0)
    )

    // Apply enacted TreasuryWithdrawals (unregistered withdrawal target falls back to treasury)
    val wdrlUnclaimed = ACCOUNTS.fold(0, (acc, a) =>
      acc + (if (not(accounts.get(a).registered)) folded.withdrawalsPaid.get(a) else 0)
    )
    val nextAccounts = ACCOUNTS.mapBy(a => {
      val st = accounts.get(a)
      if (st.registered) {
        { ...st, balance: st.balance + accRefunds.get(a) + folded.withdrawalsPaid.get(a) }
      } else st
    })

    val nextTreasury = folded.enact.treasury + unclaimedToTreasury + wdrlUnclaimed + donations
    val finalEnact = { ...folded.enact, treasury: nextTreasury }
    val nextMaxDelay =
      if (folded.enactedDelayingCount > maxEpochDelayingEnacted) folded.enactedDelayingCount
      else maxEpochDelayingEnacted

    all {
      epoch < MAX_EPOCH,
      epoch' = epoch + 1,
      utxo' = utxo,
      nextTxIn' = nextTxIn,
      accounts' = nextAccounts,
      dreps' = dreps,
      enactState' = finalEnact,
      epochStartEnactSnapshot' = enactState,
      proposals' = nextProposals,
      usedGovIds' = usedGovIds,
      reserves' = reserves,
      fees' = fees,
      utxosDeposited' = utxosDeposited - refundedTotal,
      donations' = 0,
      validTxCommittedCount' = validTxCommittedCount,
      collateralSettledCount' = collateralSettledCount,
      tagMismatchRejectedCount' = tagMismatchRejectedCount,
      totalEnactedCount' = totalEnactedCount + folded.enactedIds.size(),
      totalPrunedCount' = totalPrunedCount + prunedIds.size(),
      totalExpiredCount' = totalExpiredCount + folded.expiredIds.size(),
      maxEpochDelayingEnacted' = nextMaxDelay,
      phase2InvalidLeaked' = phase2InvalidLeaked,
      tagMismatchCommitted' = tagMismatchCommitted,
      zeroDenomRatified' = (zeroDenomRatified or folded.zeroDenomViolation),
      tieOrderViolation' = (tieOrderViolation or folded.tieOrderViolation),
      refInputDeleted' = refInputDeleted,
    }
  }

  // === Nondeterministic Step (clean high-enabledness branches over all STS transitions) ===
  action step = {
    val spendable = utxo.keys().exclude(Set(PURE_REF_TXIN))
    val availIds = GOV_ID_POOL.exclude(usedGovIds)
    any {
      // Branch 1: Submit a governance proposal (with optional intra-tx CERTS + donation)
      all {
        spendable.size() > 0,
        availIds.size() > 0,
        proposals.length() < MAX_PROPOSALS,
        {
          nondet spendId = spendable.oneOf()
          nondet propId = availIds.oneOf()
          nondet propKind = ALL_KINDS.oneOf()
          nondet parentIsExisting = Set(false, true).oneOf()
          nondet donationAmt = Set(0, 25).oneOf()
          val purpose = actionPurpose(propKind)
          val hasSame = proposals.foldl(false, (hit, p) => hit or (actionPurpose(p.kind) == purpose and purpose != "None"))
          val useExisting = parentIsExisting and hasSame
          applyValidTx(spendId, PURE_REF_TXIN, "none", "propose", propId, propKind, useExisting, donationAmt, false)
        }
      },
      // Branch 2: Certificate / reward-withdrawal transaction (CERTS -> GOV ordering & storedDeposit refund)
      all {
        spendable.size() > 0,
        {
          nondet spendId = spendable.oneOf()
          nondet certOp = Set("regDrep2", "deregAcc2", "resignCc1", "resignCc2", "none").oneOf()
          val wdrlChoices = if (accounts.get("acc1").balance > 0) Set(false, true) else Set(false)
          nondet withdrawAcc1 = wdrlChoices.oneOf()
          applyValidTx(spendId, PURE_REF_TXIN, certOp, "none", 0, KIND_INFO, false, 0, withdrawAcc1)
        }
      },
      // Branch 3: Governance voting (all-Yes or DRep-Abstain triggering zero-denom check)
      all {
        spendable.size() > 0,
        proposals.length() > 0,
        {
          nondet spendId = spendable.oneOf()
          nondet govOp = Set("voteAllYes", "voteDrepAbstain").oneOf()
          applyValidTx(spendId, PURE_REF_TXIN, "none", govOp, 0, KIND_INFO, false, 0, false)
        }
      },
      // Branch 4: Phase-2 invalid tx (collateral settlement, or tag mismatch under CM4)
      all {
        spendable.size() > 0,
        {
          nondet collatId = spendable.oneOf()
          nondet scriptPass = Set(false, true).oneOf()
          applyPhase2InvalidTx(collatId, false, scriptPass)
        }
      },
      // Branch 5: Reject isValidTag vs scriptHookPass mismatch (no-op)
      {
        nondet tag = Set(false, true).oneOf()
        rejectTagMismatch(tag, not(tag))
      },
      // Branch 6: Epoch boundary RATIFY / ENACT / prune / refund / flush donations
      epochRatifyEnact,
    }
  }

  // === 8 Core Safety Invariants (CM1..CM8 Targets) ===

  // Target of CM1: Global Ada supply is conserved identically across all tx & epoch transitions
  val invGlobalAdaConserved: bool =
    globalAda == INITIAL_GLOBAL_ADA

  // Target of CM2: utxosDeposited matches exact totalObligations (accounts + DReps + live proposals)
  val invDepositMatchesObligations: bool =
    utxosDeposited == totalObligations

  // Target of CM3: Phase2Invalid collateral settlement never leaks staged gov/cert writes
  val invPhase2InvalidNoGovLeak: bool =
    not(phase2InvalidLeaked)

  // Target of CM4: No transaction commits when isValid disagrees with script hook result
  val invValidationTagChecked: bool =
    not(tagMismatchCommitted)

  // Target of CM5: Positive ratification threshold with zero denominator never ratifies
  val invZeroDenomRejected: bool =
    not(zeroDenomRatified)

  // Target of CM6: At most 1 delaying action enacts per epoch
  val invSingleDelayingAction: bool =
    maxEpochDelayingEnacted <= 1

  // Target of CM7: Equal-priority proposals preserve OMap insertion order on ties
  val invInsertionOrderTies: bool =
    not(tieOrderViolation)

  // Target of CM8: Pure reference inputs R are never deleted from UTxO
  val invPureRefInputPreserved: bool =
    not(refInputDeleted) and utxo.keys().contains(PURE_REF_TXIN)

  val invAll: bool = all {
    invGlobalAdaConserved,
    invDepositMatchesObligations,
    invPhase2InvalidNoGovLeak,
    invValidationTagChecked,
    invZeroDenomRejected,
    invSingleDelayingAction,
    invInsertionOrderTies,
    invPureRefInputPreserved,
  }

  // === 3 Reachability Witnesses ===
  val witnessValidTxCommit: bool = validTxCommittedCount > 0
  val witnessCollateralSettlement: bool = collateralSettledCount > 0
  val witnessEpochRatifyAndPrune: bool = totalEnactedCount > 0 and totalPrunedCount > 0

  val negWitnessValidTxCommit: bool = not(witnessValidTxCommit)
  val negWitnessCollateralSettlement: bool = not(witnessCollateralSettlement)
  val negWitnessEpochRatifyAndPrune: bool = not(witnessEpochRatifyAndPrune)
}
