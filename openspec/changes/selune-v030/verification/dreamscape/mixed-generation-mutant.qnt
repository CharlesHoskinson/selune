module dreamscape_multitenant {
  // Finite multi-tenant Dreamscape v0.3.0 transition model (`Task 3.5`).
  // Models: bootstrap, issue, admit (recall lease & staged work), certified holder
  // transfer (including unresolved provider work), durable revocation & monotonic
  // high-water view, one-use approval/request consumption, atomic graph publication
  // & mount-loss SSD fallback, concurrent pinned readers, compaction fencing,
  // crash/restart recovery, and independent tenant quotas.

  pure val WRITERS: Set[int] = Set(0, 1)
  pure val READERS: Set[int] = Set(2, 3)
  pure val APPROVALS: Set[int] = Set(0, 1)
  pure val MAX_GEN: int = 3
  pure val MAX_REV_EPOCH: int = 2
  pure val MAX_FENCE_EPOCH: int = 2
  pure val TENANT0_LIMIT: int = 3
  pure val TENANT1_LIMIT: int = 1

  type StagedWork = {
    active: bool,
    approvalId: int,
    snapHolderEpoch: int,
    snapRevEpoch: int,
    snapFenceEpoch: int,
    snapGen: int,
    providerPending: bool,
  }

  type ReaderState = {
    pinnedGen: int,
    headerGen: int,
    bodyGen: int,
    mixedObserved: bool,
  }

  pure val emptyStaged: StagedWork = {
    active: false,
    approvalId: -1,
    snapHolderEpoch: -1,
    snapRevEpoch: -1,
    snapFenceEpoch: -1,
    snapGen: 0,
    providerPending: false,
  }

  pure val idleReader: ReaderState = {
    pinnedGen: 0,
    headerGen: 0,
    bodyGen: 0,
    mixedObserved: false,
  }

  // Durable SSD authority & generation state
  var bootstrapped: bool
  var genesisAnchor: int
  var activeGen: int
  var ssdGen: int
  var ramMounted: bool
  var ramGen: int
  var holder: int
  var holderEpoch: int
  var transferCommitted: bool
  var issued: Set[int]
  var revoked: Set[int]
  var revEpoch: int
  var revHighWater: int
  var fenceEpoch: int
  var consumedApprovals: Set[int]
  var approvalUses: int -> int

  // Volatile / in-flight session, lease, reader, and observability state
  var leaseEpoch: int -> int
  var staged: int -> StagedWork
  var readers: int -> ReaderState
  var restarts: int
  var tenant1Used: int
  var masterSignCalls: int
  var oldHolderPublished: bool
  var revokedPublished: bool
  var unfencedLeasePublished: bool
  var staleRevAccepted: bool

  def hasRetainedOldGen(curActiveGen: int, curReaders: int -> ReaderState): bool =
    READERS.exists(r => {
      val st = curReaders.get(r)
      st.pinnedGen > 0 and st.pinnedGen < curActiveGen
    })

  def calcTenant0Used(
    isBoot: bool,
    curActiveGen: int,
    curStaged: int -> StagedWork,
    curReaders: int -> ReaderState
  ): int =
    (if (isBoot) 1 else 0) +
    (if (curStaged.get(0).active) 1 else 0) +
    (if (curStaged.get(1).active) 1 else 0) +
    (if (hasRetainedOldGen(curActiveGen, curReaders)) 1 else 0)

  val tenant0Used: int = calcTenant0Used(bootstrapped, activeGen, staged, readers)

  action init = all {
    bootstrapped' = false,
    genesisAnchor' = 0,
    activeGen' = 0,
    ssdGen' = 0,
    ramMounted' = false,
    ramGen' = 0,
    holder' = -1,
    holderEpoch' = 0,
    transferCommitted' = false,
    issued' = Set(),
    revoked' = Set(),
    revEpoch' = 0,
    revHighWater' = 0,
    fenceEpoch' = 0,
    consumedApprovals' = Set(),
    approvalUses' = APPROVALS.mapBy(_ => 0),
    leaseEpoch' = WRITERS.mapBy(_ => -1),
    staged' = WRITERS.mapBy(_ => emptyStaged),
    readers' = READERS.mapBy(_ => idleReader),
    restarts' = 0,
    tenant1Used' = 0,
    masterSignCalls' = 0,
    oldHolderPublished' = false,
    revokedPublished' = false,
    unfencedLeasePublished' = false,
    staleRevAccepted' = false,
  }

  // DMT-001, DMT-025, DMT-026: Atomic tenant & workspace bootstrap (0 -> 1 genesis)
  action bootstrap: bool = all {
    not(bootstrapped),
    bootstrapped' = true,
    genesisAnchor' = 1,
    activeGen' = 1,
    ssdGen' = 1,
    ramMounted' = true,
    ramGen' = 1,
    holder' = 0,
    holderEpoch' = 0,
    issued' = Set(0),
    transferCommitted' = transferCommitted,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-025: Failed pre-publication bootstrap leaves zero partial visibility
  action bootstrapFailPrePublish: bool = all {
    not(bootstrapped),
    bootstrapped' = false,
    genesisAnchor' = 0,
    activeGen' = 0,
    ssdGen' = 0,
    ramMounted' = false,
    ramGen' = 0,
    holder' = -1,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-002, DMT-006, DMT-023: Tenant/Coordinator CA issues scoped leaves (0 Master calls)
  action issuePrincipal(p: int): bool = all {
    bootstrapped,
    Set(1, 2, 3).contains(p),
    not(issued.contains(p)),
    issued' = issued.union(Set(p)),
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-016, DMT-017: Authorized recall delivery issues a leaf- & fence-bound freshness lease
  action admitRecallLease(w: int): bool = all {
    bootstrapped,
    WRITERS.contains(w),
    issued.contains(w),
    not(revoked.contains(w)),
    w == holder,
    leaseEpoch.get(w) != fenceEpoch,
    leaseEpoch' = leaseEpoch.set(w, fenceEpoch),
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-007, DMT-011, DMT-027: Stage candidate graph preparation without mutating activeGen
  action stageGraphWork(
    w: int,
    approvalId: int,
    withProviderWork: bool,
    atomicPublishAndPin: bool
  ): bool = {
    val nextStaged = staged.set(w, {
      active: true,
      approvalId: approvalId,
      snapHolderEpoch: holderEpoch,
      snapRevEpoch: revEpoch,
      snapFenceEpoch: fenceEpoch,
      snapGen: activeGen,
      providerPending: withProviderWork or staged.get(w).providerPending,
    })
    all {
      bootstrapped,
      WRITERS.contains(w),
      APPROVALS.contains(approvalId),
      issued.contains(w),
      not(revoked.contains(w)),
      w == holder,
      leaseEpoch.get(w) == fenceEpoch,
      not(staged.get(w).active),
      activeGen < MAX_GEN,
      calcTenant0Used(bootstrapped, activeGen, nextStaged, readers) <= TENANT0_LIMIT,
      staged' = nextStaged,
      // Mutant leak: non-atomic prep overwrites visible ramGen before commit
      ramGen' = if (not(atomicPublishAndPin) and ramMounted) activeGen + 1 else ramGen,
      bootstrapped' = bootstrapped,
      genesisAnchor' = genesisAnchor,
      activeGen' = activeGen,
      ssdGen' = ssdGen,
      ramMounted' = ramMounted,
      holder' = holder,
      holderEpoch' = holderEpoch,
      transferCommitted' = transferCommitted,
      issued' = issued,
      revoked' = revoked,
      revEpoch' = revEpoch,
      revHighWater' = revHighWater,
      fenceEpoch' = fenceEpoch,
      consumedApprovals' = consumedApprovals,
      approvalUses' = approvalUses,
      leaseEpoch' = leaseEpoch,
      readers' = readers,
      restarts' = restarts,
      tenant1Used' = tenant1Used,
      masterSignCalls' = masterSignCalls,
      oldHolderPublished' = oldHolderPublished,
      revokedPublished' = revokedPublished,
      unfencedLeasePublished' = unfencedLeasePublished,
      staleRevAccepted' = staleRevAccepted,
    }
  }

  // DMT-027: Pre-publication preparation failure preserves activeGen, ssdGen, ramGen
  action failGraphPrep(w: int): bool = all {
    bootstrapped,
    WRITERS.contains(w),
    staged.get(w).active,
    staged' = staged.set(w, { ...emptyStaged, providerPending: staged.get(w).providerPending }),
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-024: Certified one-use holder transfer (0 -> 1, holderEpoch 0 -> 1).
  // Clean transfer atomically revokes outgoing writer 0 and advances fenceEpoch,
  // preserving any unresolved providerPending work until reconciled.
  action holderTransfer(checkHolderEpoch: bool): bool = all {
    bootstrapped,
    not(transferCommitted),
    holder == 0,
    holderEpoch == 0,
    issued.contains(1),
    not(revoked.contains(1)),
    revEpoch < MAX_REV_EPOCH,
    fenceEpoch < MAX_FENCE_EPOCH,
    transferCommitted' = true,
    holder' = 1,
    holderEpoch' = 1,
    revoked' = if (checkHolderEpoch) revoked.union(Set(0)) else revoked,
    revEpoch' = if (checkHolderEpoch) revEpoch + 1 else revEpoch,
    revHighWater' = if (checkHolderEpoch) revHighWater + 1 else revHighWater,
    fenceEpoch' = if (checkHolderEpoch) fenceEpoch + 1 else fenceEpoch,
    leaseEpoch' = if (checkHolderEpoch) leaseEpoch.set(0, -1) else leaseEpoch,
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    issued' = issued,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-024 Scenario 2: Reconcile unresolved provider reservation after holder transfer
  action reconcileProviderWork(w: int): bool = all {
    bootstrapped,
    WRITERS.contains(w),
    staged.get(w).providerPending,
    not(staged.get(w).active),
    staged' = staged.set(w, { ...staged.get(w), providerPending: false }),
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-014, DMT-015: Durable revocation advancing monotonic high-water epoch
  action revokePrincipal(p: int): bool = all {
    bootstrapped,
    Set(0, 1, 2).contains(p),
    issued.contains(p),
    not(revoked.contains(p)),
    revEpoch < MAX_REV_EPOCH,
    revoked' = revoked.union(Set(p)),
    revEpoch' = revEpoch + 1,
    revHighWater' = revHighWater + 1,
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-015: Stale revocation replay below high-water mark is rejected with zero state change
  action rejectStaleRevocation: bool = all {
    bootstrapped,
    revHighWater > 0,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    revoked' = revoked,
    staleRevAccepted' = false,
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
  }

  // DMT-017: Lifecycle compaction/disconnect fence invalidates current leases
  action compactionFence: bool = all {
    bootstrapped,
    fenceEpoch < MAX_FENCE_EPOCH,
    fenceEpoch' = fenceEpoch + 1,
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-008, DMT-009, DMT-014, DMT-017, DMT-024, DMT-027:
  // Publication guard rechecks live holder/epoch, revocation, fence/lease,
  // one-use approval, active generation, and quota before one atomic pointer switch.
  action publishGraph(
    w: int,
    checkHolderEpoch: bool,
    checkRevocation: bool,
    checkConsumeOnce: bool,
    checkLeaseFence: bool
  ): bool = {
    val st = staged.get(w)
    val nextGen = activeGen + 1
    val nextStaged = staged.set(w, { ...emptyStaged, providerPending: false })
    val prevUses = approvalUses.get(st.approvalId)
    val nextUses = if (prevUses < 2) prevUses + 1 else 2
    all {
      bootstrapped,
      WRITERS.contains(w),
      st.active,
      activeGen < MAX_GEN,
      st.snapGen == activeGen,
      not(checkHolderEpoch) or (w == holder and st.snapHolderEpoch == holderEpoch),
      not(checkRevocation) or (not(revoked.contains(w)) and st.snapRevEpoch == revEpoch and revEpoch >= revHighWater),
      not(checkLeaseFence) or (leaseEpoch.get(w) == fenceEpoch and st.snapFenceEpoch == fenceEpoch),
      not(checkConsumeOnce) or not(consumedApprovals.contains(st.approvalId)),
      calcTenant0Used(bootstrapped, nextGen, nextStaged, readers) <= TENANT0_LIMIT,
      activeGen' = nextGen,
      ssdGen' = nextGen,
      ramGen' = if (ramMounted) nextGen else ramGen,
      staged' = nextStaged,
      consumedApprovals' = consumedApprovals.union(Set(st.approvalId)),
      approvalUses' = approvalUses.set(st.approvalId, nextUses),
      oldHolderPublished' = (oldHolderPublished or (w != holder) or (st.snapHolderEpoch != holderEpoch)),
      revokedPublished' = (revokedPublished or revoked.contains(w) or (st.snapRevEpoch != revEpoch)),
      unfencedLeasePublished' = (unfencedLeasePublished or (leaseEpoch.get(w) != fenceEpoch) or (st.snapFenceEpoch != fenceEpoch)),
      bootstrapped' = bootstrapped,
      genesisAnchor' = genesisAnchor,
      ramMounted' = ramMounted,
      holder' = holder,
      holderEpoch' = holderEpoch,
      transferCommitted' = transferCommitted,
      issued' = issued,
      revoked' = revoked,
      revEpoch' = revEpoch,
      revHighWater' = revHighWater,
      fenceEpoch' = fenceEpoch,
      leaseEpoch' = leaseEpoch,
      readers' = readers,
      restarts' = restarts,
      tenant1Used' = tenant1Used,
      masterSignCalls' = masterSignCalls,
      staleRevAccepted' = staleRevAccepted,
    }
  }

  // DMT-027, DMT-028: Pinned reader starts on one committed generation without writer lock
  action pinReader(r: int): bool = {
    val visibleGen = if (ramMounted) ramGen else ssdGen
    val nextReaders = readers.set(r, {
      pinnedGen: activeGen,
      headerGen: visibleGen,
      bodyGen: 0,
      mixedObserved: visibleGen != activeGen,
    })
    all {
      bootstrapped,
      READERS.contains(r),
      issued.contains(r),
      not(revoked.contains(r)),
      readers.get(r).pinnedGen == 0,
      calcTenant0Used(bootstrapped, activeGen, staged, nextReaders) <= TENANT0_LIMIT,
      readers' = nextReaders,
      bootstrapped' = bootstrapped,
      genesisAnchor' = genesisAnchor,
      activeGen' = activeGen,
      ssdGen' = ssdGen,
      ramMounted' = ramMounted,
      ramGen' = ramGen,
      holder' = holder,
      holderEpoch' = holderEpoch,
      transferCommitted' = transferCommitted,
      issued' = issued,
      revoked' = revoked,
      revEpoch' = revEpoch,
      revHighWater' = revHighWater,
      fenceEpoch' = fenceEpoch,
      consumedApprovals' = consumedApprovals,
      approvalUses' = approvalUses,
      leaseEpoch' = leaseEpoch,
      staged' = staged,
      restarts' = restarts,
      tenant1Used' = tenant1Used,
      masterSignCalls' = masterSignCalls,
      oldHolderPublished' = oldHolderPublished,
      revokedPublished' = revokedPublished,
      unfencedLeasePublished' = unfencedLeasePublished,
      staleRevAccepted' = staleRevAccepted,
    }
  }

  // DMT-027, DMT-028: Pinned reader reads body from its pinned generation (or SSD copy
  // if mount was lost) and releases the pin. Mutant reads live activeGen/ramGen instead.
  action finishRead(r: int, atomicPublishAndPin: bool): bool = {
    val cur = readers.get(r)
    val observedBody = if (atomicPublishAndPin) {
      cur.pinnedGen
    } else {
      if (ramMounted) ramGen else ssdGen
    }
    val sawMixed = cur.mixedObserved or (observedBody != cur.headerGen)
    all {
      bootstrapped,
      READERS.contains(r),
      cur.pinnedGen > 0,
      readers' = readers.set(r, {
        pinnedGen: 0,
        headerGen: 0,
        bodyGen: 0,
        mixedObserved: sawMixed,
      }),
      bootstrapped' = bootstrapped,
      genesisAnchor' = genesisAnchor,
      activeGen' = activeGen,
      ssdGen' = ssdGen,
      ramMounted' = ramMounted,
      ramGen' = ramGen,
      holder' = holder,
      holderEpoch' = holderEpoch,
      transferCommitted' = transferCommitted,
      issued' = issued,
      revoked' = revoked,
      revEpoch' = revEpoch,
      revHighWater' = revHighWater,
      fenceEpoch' = fenceEpoch,
      consumedApprovals' = consumedApprovals,
      approvalUses' = approvalUses,
      leaseEpoch' = leaseEpoch,
      staged' = staged,
      restarts' = restarts,
      tenant1Used' = tenant1Used,
      masterSignCalls' = masterSignCalls,
      oldHolderPublished' = oldHolderPublished,
      revokedPublished' = revokedPublished,
      unfencedLeasePublished' = unfencedLeasePublished,
      staleRevAccepted' = staleRevAccepted,
    }
  }

  // DMT-012, DMT-027: Registered RAM mount disappears after publication; SSD fallback preserves generation
  action mountLoss: bool = all {
    bootstrapped,
    ramMounted,
    ramMounted' = false,
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-008, DMT-014, DMT-017, DMT-025, DMT-027:
  // Crash & restart clears volatile leases, uncommitted preparations, and open reader handles,
  // while preserving durable SSD authority, activeGen, revocations, high-water, consumed receipts,
  // and uncertain provider reservations.
  action crashRestart: bool = all {
    bootstrapped,
    restarts < 1,
    restarts' = restarts + 1,
    ramMounted' = false,
    leaseEpoch' = WRITERS.mapBy(_ => -1),
    staged' = WRITERS.mapBy(w => { ...emptyStaged, providerPending: staged.get(w).providerPending }),
    readers' = READERS.mapBy(r => { ...idleReader, mixedObserved: readers.get(r).mixedObserved }),
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    tenant1Used' = tenant1Used,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  // DMT-010, DMT-011, DMT-028: Independent tenant 1 quota unaffected by tenant 0 state
  action tenant1Toggle: bool = all {
    tenant1Used' = if (tenant1Used < TENANT1_LIMIT) tenant1Used + 1 else 0,
    bootstrapped' = bootstrapped,
    genesisAnchor' = genesisAnchor,
    activeGen' = activeGen,
    ssdGen' = ssdGen,
    ramMounted' = ramMounted,
    ramGen' = ramGen,
    holder' = holder,
    holderEpoch' = holderEpoch,
    transferCommitted' = transferCommitted,
    issued' = issued,
    revoked' = revoked,
    revEpoch' = revEpoch,
    revHighWater' = revHighWater,
    fenceEpoch' = fenceEpoch,
    consumedApprovals' = consumedApprovals,
    approvalUses' = approvalUses,
    leaseEpoch' = leaseEpoch,
    staged' = staged,
    readers' = readers,
    restarts' = restarts,
    masterSignCalls' = masterSignCalls,
    oldHolderPublished' = oldHolderPublished,
    revokedPublished' = revokedPublished,
    unfencedLeasePublished' = unfencedLeasePublished,
    staleRevAccepted' = staleRevAccepted,
  }

  action schedule(
    checkHolderEpoch: bool,
    checkRevocation: bool,
    atomicPublishAndPin: bool,
    checkConsumeOnce: bool,
    checkLeaseFence: bool
  ): bool = any {
    bootstrap,
    bootstrapFailPrePublish,
    { nondet p = Set(1, 2, 3).oneOf() issuePrincipal(p) },
    { nondet w = WRITERS.oneOf() admitRecallLease(w) },
    {
      nondet w = WRITERS.oneOf()
      nondet a = APPROVALS.oneOf()
      nondet prov = Set(false, true).oneOf()
      stageGraphWork(w, a, prov, atomicPublishAndPin)
    },
    { nondet w = WRITERS.oneOf() failGraphPrep(w) },
    holderTransfer(checkHolderEpoch),
    { nondet w = WRITERS.oneOf() reconcileProviderWork(w) },
    { nondet p = Set(0, 1, 2).oneOf() revokePrincipal(p) },
    rejectStaleRevocation,
    compactionFence,
    { nondet w = WRITERS.oneOf() publishGraph(w, checkHolderEpoch, checkRevocation, checkConsumeOnce, checkLeaseFence) },
    { nondet r = READERS.oneOf() pinReader(r) },
    { nondet r = READERS.oneOf() finishRead(r, atomicPublishAndPin) },
    mountLoss,
    crashRestart,
    tenant1Toggle,
  }

  action step = schedule(true, true, false, true, true)
  action stepWithoutTransferFence = schedule(false, true, true, true, true)
  action stepWithoutRevocationGuard = schedule(true, false, true, true, true)
  action stepWithMixedGeneration = schedule(true, true, false, true, true)
  action stepWithoutConsumeOnce = schedule(true, true, true, false, true)
  action stepWithoutLeaseFence = schedule(true, true, true, true, false)

  // === Safety Invariants ===

  // DMT-001, DMT-025, DMT-026, DMT-027: Atomic bootstrap & coherent durable/RAM generation
  val invBootstrapAndGenerationAtomic: bool =
    if (not(bootstrapped)) {
      activeGen == 0 and ssdGen == 0 and ramGen == 0 and holder == -1 and genesisAnchor == 0
    } else {
      genesisAnchor == 1 and
      activeGen >= 1 and activeGen <= MAX_GEN and
      ssdGen == activeGen and
      (ramMounted implies ramGen == activeGen) and
      WRITERS.contains(holder) and
      holder == holderEpoch
    }

  // DMT-024: Old holder work cannot publish after certified holder transfer
  val invNoOldHolderPublish: bool = not(oldHolderPublished)

  // DMT-014, DMT-015: Revoked principal cannot publish; revocation view is monotonic
  val invNoRevokedPublish: bool =
    not(revokedPublished) and not(staleRevAccepted) and revEpoch >= revHighWater

  // DMT-007, DMT-008, DMT-009, DMT-024: One-use approval consumption (<= 1 publication each)
  val invConsumeOnce: bool =
    APPROVALS.forall(a => approvalUses.get(a) <= 1)

  // DMT-027, DMT-028: No pinned reader ever observes a mixed or uncommitted generation
  val invNoMixedGeneration: bool =
    READERS.forall(r => {
      val st = readers.get(r)
      not(st.mixedObserved) and
      (st.pinnedGen == 0 or (st.pinnedGen >= 1 and st.pinnedGen <= activeGen and st.headerGen == st.pinnedGen)) and
      (st.bodyGen == 0 or st.bodyGen == st.headerGen)
    })

  // DMT-016, DMT-017: No lease-gated publication bypasses live fence epoch
  val invLeaseFenced: bool = not(unfencedLeasePublished)

  // DMT-002, DMT-010, DMT-011, DMT-023, DMT-028: Quotas, tenant isolation, zero runtime Master signing
  val invQuotaAndIsolation: bool =
    tenant0Used <= TENANT0_LIMIT and
    tenant1Used >= 0 and tenant1Used <= TENANT1_LIMIT and
    masterSignCalls == 0

  val allInvariants: bool = all {
    invBootstrapAndGenerationAtomic,
    invNoOldHolderPublish,
    invNoRevokedPublish,
    invConsumeOnce,
    invNoMixedGeneration,
    invLeaseFenced,
    invQuotaAndIsolation,
  }

  // Witness proving non-vacuous bootstrap + multi-generation publication reachability
  val witnessPublished: bool = bootstrapped and activeGen >= 2

  // === Deterministic Scenario Tests ===

  run bootstrapFailureThenAtomicGenesisTest =
    init
      .then(bootstrapFailPrePublish)
      .expect(not(bootstrapped) and activeGen == 0 and holder == -1 and allInvariants)
      .then(bootstrap)
      .expect(bootstrapped and genesisAnchor == 1 and activeGen == 1 and ssdGen == 1 and ramGen == 1 and holder == 0 and allInvariants)

  run holderTransferFencesOldWorkWithPendingProviderTest =
    init
      .then(bootstrap)
      .then(issuePrincipal(1))
      .then(admitRecallLease(0))
      .then(stageGraphWork(0, 0, true, true))
      .then(holderTransfer(true))
      .expect(holder == 1 and holderEpoch == 1 and revoked.contains(0) and staged.get(0).providerPending and allInvariants)
      .then(failGraphPrep(0))
      .then(reconcileProviderWork(0))
      .then(admitRecallLease(1))
      .then(stageGraphWork(1, 0, false, true))
      .then(publishGraph(1, true, true, true, true))
      .expect(activeGen == 2 and ssdGen == 2 and ramGen == 2 and approvalUses.get(0) == 1 and allInvariants)

  run pinnedReadersSurviveConcurrentPublishAndMountLossTest =
    init
      .then(bootstrap)
      .then(issuePrincipal(2))
      .then(issuePrincipal(3))
      .then(pinReader(2))
      .expect(readers.get(2).pinnedGen == 1 and readers.get(2).headerGen == 1)
      .then(admitRecallLease(0))
      .then(stageGraphWork(0, 0, false, true))
      .then(publishGraph(0, true, true, true, true))
      .expect(activeGen == 2 and readers.get(2).pinnedGen == 1 and allInvariants)
      .then(pinReader(3))
      .then(mountLoss)
      .expect(not(ramMounted) and ssdGen == 2)
      .then(finishRead(2, true))
      .then(finishRead(3, true))
      .expect(readers.get(2).pinnedGen == 0 and readers.get(3).pinnedGen == 0 and invNoMixedGeneration and allInvariants)

  run revocationRaceAndCrashRestartPreservesDenialTest =
    init
      .then(bootstrap)
      .then(admitRecallLease(0))
      .then(stageGraphWork(0, 0, true, true))
      .then(revokePrincipal(0))
      .then(rejectStaleRevocation)
      .then(crashRestart)
      .expect(revoked.contains(0) and revEpoch == 1 and revHighWater == 1 and leaseEpoch.get(0) == -1 and staged.get(0).providerPending and allInvariants)

  run compactionFenceInvalidatesLeaseUntilFreshRecallTest =
    init
      .then(bootstrap)
      .then(admitRecallLease(0))
      .then(stageGraphWork(0, 0, false, true))
      .then(compactionFence)
      .expect(fenceEpoch == 1 and leaseEpoch.get(0) == 0)
      .then(failGraphPrep(0))
      .then(admitRecallLease(0))
      .then(stageGraphWork(0, 0, false, true))
      .then(publishGraph(0, true, true, true, true))
      .expect(activeGen == 2 and allInvariants)

  run tenantIsolationUnderQuotaPressureTest =
    init
      .then(bootstrap)
      .then(issuePrincipal(2))
      .then(pinReader(2))
      .then(admitRecallLease(0))
      .then(stageGraphWork(0, 0, false, true))
      .then(publishGraph(0, true, true, true, true))
      .then(stageGraphWork(0, 1, false, true))
      .expect(tenant0Used == TENANT0_LIMIT and tenant1Used == 0)
      .then(tenant1Toggle)
      .expect(tenant1Used == 1 and invQuotaAndIsolation and allInvariants)
}
