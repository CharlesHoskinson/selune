// Parameterized Formal Quint Specification of the MoonBit Agentic Platform
// Transaction Engine (Commit Queue):
// Read-set commits, conflict replay, evidence closure binding, hotspot leases,
// speculative batch merge queue of arbitrary depth MAX_SPEC_DEPTH, automatic
// bisection on failure, cancellation, revert-as-ordinary-candidate, and atomic
// single batch-tip publish.
//
// Authoritative design: Architecture Sections 7, 14, 15, and CONTRACTS.md Sec 3.
//
// Parametric verification scope (resolves Honest Gap #4):
// - Module `commit_queue_param` abstracts over EVERY value of the 4 protocol
//   domain constants:
//     * `CANDS: Set[int]`        — arbitrary finite set of candidate IDs
//     * `DEFS: Set[int]`         — arbitrary finite set of logical definition IDs
//     * `HOTSPOTS: Set[int]`     — arbitrary finite set of shared hotspot IDs
//     * `MAX_SPEC_DEPTH: int`    — arbitrary speculative batch prefix depth bound
// - Zero hardcoded candidate, definition, hotspot, shape, or depth IDs exist
//   inside `commit_queue_param`.
// - `spec/commit_queue_param_proofs.lean` machine-checks ALL 5 global safety
//   invariants + `all_invariants` + `inv_all` in Lean 4.35.0 + Veil 2.0
//   universally quantified over every `(CANDS, DEFS, HOTSPOTS, MAX_SPEC_DEPTH)`.
// - Concrete instantiations (`commit_queue_param_small`, `commit_queue_param_large`)
//   at the bottom of this file support Quint simulation and scenario tests.
// - Note: `spec/commit_queue.qnt` remains unchanged as the pinned bounded 3-candidate
//   instance for the 34 ITF conformance traces (`libs/sim/`) and MARS 1.0 golden
//   fixtures (`mars-next/examples/selune_commit_queue/`).

module commit_queue_param {

  // =========================================================================
  // Protocol Domain Parameters (universally quantified in Veil 2.0 / Lean 4)
  // =========================================================================

  const CANDS: Set[int]
  const DEFS: Set[int]
  const HOTSPOTS: Set[int]
  const MAX_SPEC_DEPTH: int

  // =========================================================================
  // Types
  // =========================================================================

  type CandStatus =
    | Idle
    | Proposed
    | Validated
    | Queued
    | Committed
    | Failed
    | Cancelled

  type SpecOutcome =
    | SpecPending
    | SpecPass
    | SpecFail

  type Candidate = {
    status: CandStatus,
    baseRev: int,
    // Fixed-domain map over DEFS: 0 means definition not in read set; >=1 is seen version.
    readSet: int -> int,
    // Subset of DEFS modified by this candidate (always subset of readSet domain).
    writeDefs: Set[int],
    // Subset of HOTSPOTS that must be leased by this candidate at publish time.
    needsLease: Set[int],
    // Increments on each semantic replay (1 on initial proposal).
    generation: int,
    // Fresh positive injective closure digest over each proposal / replay closure.
    closureDigest: int,
    // True iff validation passed for evidenceClosure.
    evidenceValid: bool,
    // Exact closureDigest for which current evidence was produced (0 if none).
    evidenceClosure: int,
    // Whether the candidate's own obligations pass in isolation.
    aloneValid: bool,
    // True iff this candidate is a revert queued as an ordinary candidate.
    isRevert: bool,
    // Target revision being reverted (0 if not a revert).
    revertTargetRev: int,
  }

  // Immutable member provenance entry appended on every accepted candidate commit.
  // - `rev` is the single accepted batch-tip revision (`headRev + 1`) whose merged tree
  //   passed whole-program validation (`revWholeProgramOk.get(rev) == true`).
  // - `prefixSpecOutcome` records the exact speculative check outcome observed for this
  //   member's prefix (`queue[0..pos)`) at publish time (`SpecPass | SpecFail | SpecPending`).
  // - `wholeProgramPassed` is true IFF this member's own prefix explicitly observed `SpecPass`
  //   (NEVER true for a failed or unchecked earlier prefix when only a longer batch tip passed!).
  // - `batchTipPassed` records that the accepted batch-tip tree `rev` passed whole-program check.
  type CommitRecord = {
    candId: int,
    rev: int,
    closureDigest: int,
    evidenceValid: bool,
    evidenceClosure: int,
    readSet: int -> int,
    headVersionsAtCommit: int -> int,
    wholeProgramPassed: bool,
    prefixSpecOutcome: SpecOutcome,
    batchTipPassed: bool,
    aloneValid: bool,
  }

  // =========================================================================
  // Derived Parametric Domain
  // =========================================================================

  // Speculative prefix depths 1..MAX_SPEC_DEPTH (empty when MAX_SPEC_DEPTH < 1).
  pure val SPEC_DEPTHS: Set[int] = 1.to(MAX_SPEC_DEPTH)

  // =========================================================================
  // State Variables
  // =========================================================================

  // Current accepted repository head revision (0 at init).
  var headRev: int
  // Monotonic append-only list of all accepted revisions (List(0) at init).
  var history: List[int]
  // Previous length of history, used to assert monotonic non-shrinking history.
  var prevHistoryLen: int
  // Current definition versions at headRev (1-based; 0 reserved for "unread" in readSet).
  var headVersions: int -> int
  // Whole-program check result recorded for every accepted revision.
  var revWholeProgramOk: int -> bool
  // Per-candidate protocol state over CANDS.
  var candidates: int -> Candidate
  // Ordered speculative merge queue of Queued candidate IDs (max length MAX_SPEC_DEPTH).
  var queue: List[int]
  // Speculative batch whole-program check outcome per prefix length (1..MAX_SPEC_DEPTH).
  var specResults: int -> SpecOutcome
  // Hotspot lease table: hotspotId -> holder candId (0 = unleased).
  var leases: int -> int
  // Append-only commit audit log (one entry per committed candidate).
  var acceptedCommits: List[CommitRecord]
  // Set of all accepted revision IDs (monotonic).
  var committedSet: Set[int]
  // Set of all candidate IDs that have been committed.
  var committedCandIds: Set[int]
  // Set of all candidate IDs that have been cancelled (monotonic, terminal).
  var cancelledCands: Set[int]
  // Set of revisions whose prior evidence was marked superseded by a landed revert.
  var supersededRevs: Set[int]
  // Monotonic strictly positive allocator for collision-free closure digests (starts at 1).
  var nextClosureDigest: int

  // =========================================================================
  // Pure Functional Logic
  // =========================================================================

  pure val emptyReadSet: int -> int =
    DEFS.mapBy(_ => 0)

  pure val emptyCandidate: Candidate = {
    status: Idle,
    baseRev: 0,
    readSet: emptyReadSet,
    writeDefs: Set(),
    needsLease: Set(),
    generation: 0,
    closureDigest: 0,
    evidenceValid: false,
    evidenceClosure: 0,
    aloneValid: false,
    isRevert: false,
    revertTargetRev: 0,
  }

  pure val pendingSpecResults: int -> SpecOutcome =
    SPEC_DEPTHS.mapBy(_ => SpecPending)

  pure def buildReadSet(readDefs: Set[int], versions: int -> int): int -> int =
    DEFS.mapBy(d => if (readDefs.contains(d)) versions.get(d) else 0)

  // True iff every read definition in cand.readSet matches the given versions map.
  pure def readSetMatches(cand: Candidate, versions: int -> int): bool =
    DEFS.forall(d => cand.readSet.get(d) == 0 or versions.get(d) == cand.readSet.get(d))

  // True iff candidate holds all hotspot leases it requires.
  pure def holdsRequiredLeases(candId: int, cand: Candidate, leaseMap: int -> int): bool =
    cand.needsLease.forall(h => leaseMap.get(h) == candId)

  // True iff candidate has valid evidence bound to its exact current closureDigest.
  pure def hasValidEvidence(cand: Candidate): bool =
    cand.evidenceValid and cand.closureDigest > 0 and cand.evidenceClosure == cand.closureDigest

  // Apply one candidate's writes to a versions map (advancing each written def version by 1).
  pure def applyWrites(versions: int -> int, writeDefs: Set[int]): int -> int =
    DEFS.mapBy(d => if (writeDefs.contains(d)) versions.get(d) + 1 else versions.get(d))

  // Release all hotspot leases held by any candidate in releasedIds.
  pure def releaseLeasesFor(leaseMap: int -> int, releasedIds: Set[int]): int -> int =
    HOTSPOTS.mapBy(h => if (releasedIds.contains(leaseMap.get(h))) 0 else leaseMap.get(h))

  // Remove a candidate id from a list.
  pure def listRemove(xs: List[int], target: int): List[int] =
    xs.select(x => x != target)

  // Check if a list contains an element.
  pure def listContains(xs: List[int], target: int): bool =
    xs.foldl(false, (acc, x) => acc or x == target)

  // Check sequentially whether prefix queue[0..k) is admissible on top of versions:
  // every candidate in the prefix is Queued, not cancelled, has valid closure-bound
  // evidence, aloneValid, holds its required leases, and its read-set matches the
  // accumulated head versions after all earlier candidates in the prefix commit.
  pure def prefixAdmissible(
    q: List[int],
    k: int,
    cands: int -> Candidate,
    versions: int -> int,
    leaseMap: int -> int,
    cancelled: Set[int]
  ): bool = {
    if (k < 1 or k > q.length()) false
    else {
      val pref = q.slice(0, k)
      val res = pref.foldl({ ok: true, curVersions: versions }, (acc, cid) => {
        val c = cands.get(cid)
        val stepOk = and {
          acc.ok,
          c.status == Queued,
          not(cancelled.contains(cid)),
          c.aloneValid,
          hasValidEvidence(c),
          readSetMatches(c, acc.curVersions),
          holdsRequiredLeases(cid, c, leaseMap),
        }
        {
          ok: stepOk,
          curVersions: if (stepOk) applyWrites(acc.curVersions, c.writeDefs) else acc.curVersions,
        }
      })
      res.ok
    }
  }

  // Compute the single accepted batch-tip revision, post-commit versions, per-member
  // provenance records, committed candidate IDs, and superseded revs for prefix q[0..k).
  pure def applyBatchPublish(
    q: List[int],
    k: int,
    cands: int -> Candidate,
    startHead: int,
    startVersions: int -> int,
    specRes: int -> SpecOutcome,
    batchTipPassed: bool
  ): {
    newHead: int,
    newVersions: int -> int,
    addedRecords: List[CommitRecord],
    committedIds: Set[int],
    newlySuperseded: Set[int],
  } = {
    val tipRev = startHead + 1
    val pref = q.slice(0, k)
    val res = pref.foldl(
      {
        prefixIdx: 0,
        newVersions: startVersions,
        addedRecords: List(),
        committedIds: Set(),
        newlySuperseded: Set(),
      },
      (acc, cid) => {
        val c = cands.get(cid)
        val pos = acc.prefixIdx + 1
        val pOut = specRes.get(pos)
        val rec: CommitRecord = {
          candId: cid,
          rev: tipRev,
          closureDigest: c.closureDigest,
          evidenceValid: c.evidenceValid,
          evidenceClosure: c.evidenceClosure,
          readSet: c.readSet,
          headVersionsAtCommit: acc.newVersions,
          wholeProgramPassed: pOut == SpecPass,
          prefixSpecOutcome: pOut,
          batchTipPassed: batchTipPassed,
          aloneValid: c.aloneValid,
        }
        val sup = if (c.isRevert and c.revertTargetRev > 0) Set(c.revertTargetRev) else Set()
        {
          prefixIdx: pos,
          newVersions: applyWrites(acc.newVersions, c.writeDefs),
          addedRecords: acc.addedRecords.append(rec),
          committedIds: acc.committedIds.union(Set(cid)),
          newlySuperseded: acc.newlySuperseded.union(sup),
        }
      }
    )
    {
      newHead: tipRev,
      newVersions: res.newVersions,
      addedRecords: res.addedRecords,
      committedIds: res.committedIds,
      newlySuperseded: res.newlySuperseded,
    }
  }

  // Add all elements of a list to a set.
  pure def listToSet(xs: List[int]): Set[int] =
    xs.foldl(Set(), (s, x) => s.union(Set(x)))

  // =========================================================================
  // Initialization
  // =========================================================================

  action init: bool = all {
    headRev' = 0,
    history' = List(0),
    prevHistoryLen' = 1,
    headVersions' = DEFS.mapBy(_ => 1),
    revWholeProgramOk' = Map(0 -> true),
    candidates' = CANDS.mapBy(_ => emptyCandidate),
    queue' = List(),
    specResults' = pendingSpecResults,
    leases' = HOTSPOTS.mapBy(_ => 0),
    acceptedCommits' = List(),
    committedSet' = Set(0),
    committedCandIds' = Set(),
    cancelledCands' = Set(),
    supersededRevs' = Set(),
    nextClosureDigest' = 1,
  }

  // =========================================================================
  // Protocol Actions
  // =========================================================================

  // 1. Agent proposes a new candidate with arbitrary valid read/write subsets of DEFS
  //    and arbitrary required hotspot subset of HOTSPOTS, based on current headRev.
  action propose(
    candId: int,
    readDefs: Set[int],
    writeDefs: Set[int],
    reqLeases: Set[int],
    aloneOk: bool
  ): bool = {
    val c = candidates.get(candId)
    val rSet = buildReadSet(readDefs, headVersions)
    val digest = nextClosureDigest
    val nextCand: Candidate = {
      status: Proposed,
      baseRev: headRev,
      readSet: rSet,
      writeDefs: writeDefs,
      needsLease: reqLeases,
      generation: 1,
      closureDigest: digest,
      evidenceValid: false,
      evidenceClosure: 0,
      aloneValid: aloneOk,
      isRevert: false,
      revertTargetRev: 0,
    }
    all {
      candId.in(CANDS),
      readDefs.subseteq(DEFS),
      writeDefs.subseteq(readDefs),
      reqLeases.subseteq(HOTSPOTS),
      c.status == Idle,
      not(cancelledCands.contains(candId)),
      not(committedCandIds.contains(candId)),
      candidates' = candidates.put(candId, nextCand),
      nextClosureDigest' = nextClosureDigest + 1,
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      queue' = queue,
      specResults' = specResults,
      leases' = leases,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
    }
  }

  // 1b. Propose a revert of an existing accepted revision (>0) as an ordinary queued candidate.
  action proposeRevert(
    candId: int,
    readDefs: Set[int],
    writeDefs: Set[int],
    targetRev: int
  ): bool = {
    val c = candidates.get(candId)
    val rSet = buildReadSet(readDefs, headVersions)
    val digest = nextClosureDigest
    val nextCand: Candidate = {
      status: Proposed,
      baseRev: headRev,
      readSet: rSet,
      writeDefs: writeDefs,
      needsLease: Set(),
      generation: 1,
      closureDigest: digest,
      evidenceValid: false,
      evidenceClosure: 0,
      aloneValid: true,
      isRevert: true,
      revertTargetRev: targetRev,
    }
    all {
      candId.in(CANDS),
      readDefs.subseteq(DEFS),
      writeDefs.subseteq(readDefs),
      targetRev > 0,
      committedSet.contains(targetRev),
      c.status == Idle,
      not(cancelledCands.contains(candId)),
      not(committedCandIds.contains(candId)),
      candidates' = candidates.put(candId, nextCand),
      nextClosureDigest' = nextClosureDigest + 1,
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      queue' = queue,
      specResults' = specResults,
      leases' = leases,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
    }
  }

  // 2. Acquire a short hotspot lease for an active candidate that requires it.
  action acquireLease(candId: int, hotspot: int): bool = {
    val c = candidates.get(candId)
    all {
      candId.in(CANDS),
      hotspot.in(HOTSPOTS),
      c.status.in(Set(Proposed, Validated, Queued)),
      c.needsLease.contains(hotspot),
      leases.get(hotspot) == 0,
      leases' = leases.put(hotspot, candId),
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      candidates' = candidates,
      queue' = queue,
      specResults' = specResults,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // 3. Short lease expires or is voluntarily released; invalidates pending/passed spec results
  //    if the holder was already queued.
  action releaseLease(candId: int, hotspot: int): bool = {
    val wasQueued = listContains(queue, candId)
    all {
      candId.in(CANDS),
      hotspot.in(HOTSPOTS),
      leases.get(hotspot) == candId,
      leases' = leases.put(hotspot, 0),
      specResults' = if (wasQueued) pendingSpecResults else specResults,
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      candidates' = candidates,
      queue' = queue,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // 4. Validate a Proposed candidate in isolation (sandbox + evidence cache),
  //    producing closure-bound evidence on pass or marking Failed on obligation failure.
  action validateCandidate(candId: int): bool = {
    val c = candidates.get(candId)
    val nextCand: Candidate =
      if (c.aloneValid) {
        { ...c, status: Validated, evidenceValid: true, evidenceClosure: c.closureDigest }
      } else {
        { ...c, status: Failed, evidenceValid: false, evidenceClosure: 0 }
      }
    all {
      candId.in(CANDS),
      c.status == Proposed,
      not(cancelledCands.contains(candId)),
      candidates' = candidates.put(candId, nextCand),
      leases' = if (c.aloneValid) leases else releaseLeasesFor(leases, Set(candId)),
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      queue' = queue,
      specResults' = specResults,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // 5. Enqueue a Validated candidate whose read-set currently matches headVersions and
  //    whose evidence matches its exact closure.
  action enqueueCandidate(candId: int): bool = {
    val c = candidates.get(candId)
    val nextQueue = queue.append(candId)
    val newPos = nextQueue.length()
    all {
      candId.in(CANDS),
      c.status == Validated,
      not(cancelledCands.contains(candId)),
      not(listContains(queue, candId)),
      queue.length() < MAX_SPEC_DEPTH,
      hasValidEvidence(c),
      readSetMatches(c, headVersions),
      candidates' = candidates.put(candId, { ...c, status: Queued }),
      queue' = nextQueue,
      // Existing prefix spec results (< newPos) remain valid; newPos starts SpecPending.
      specResults' = specResults.put(newPos, SpecPending),
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      leases' = leases,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // 6. Replay a candidate on read-set conflict onto current headRev.
  //    Crucially, replay allocates a fresh closureDigest and INVALIDATES prior evidence so
  //    stale evidence from the old closure can never be reused.
  action replayCandidate(candId: int, replayOk: bool): bool = {
    val c = candidates.get(candId)
    val rDefs = DEFS.filter(d => c.readSet.get(d) > 0)
    val newReadSet = buildReadSet(rDefs, headVersions)
    val nextGen = c.generation + 1
    val newDigest = nextClosureDigest
    val nextCand: Candidate =
      if (replayOk) {
        {
          ...c,
          status: Proposed,
          baseRev: headRev,
          readSet: newReadSet,
          generation: nextGen,
          closureDigest: newDigest,
          evidenceValid: false,
          evidenceClosure: 0,
        }
      } else {
        {
          ...c,
          status: Failed,
          evidenceValid: false,
          evidenceClosure: 0,
        }
      }
    all {
      candId.in(CANDS),
      c.status.in(Set(Proposed, Validated)),
      not(cancelledCands.contains(candId)),
      // Only triggered when a genuine read-set conflict exists with current headVersions.
      not(readSetMatches(c, headVersions)),
      candidates' = candidates.put(candId, nextCand),
      nextClosureDigest' = if (replayOk) nextClosureDigest + 1 else nextClosureDigest,
      leases' = if (replayOk) leases else releaseLeasesFor(leases, Set(candId)),
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      queue' = queue,
      specResults' = specResults,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
    }
  }

  // 7. Speculative batch whole-program check for prefix length k in 1..MAX_SPEC_DEPTH.
  //    May complete in any order across depths (modeling parallel speculation).
  //    `wholeProgramOk = false` models "Passes Alone, Fails Together" (or a whole-program error).
  action evalSpecBatch(prefixLen: int, wholeProgramOk: bool): bool = {
    val admissible = prefixAdmissible(queue, prefixLen, candidates, headVersions, leases, cancelledCands)
    val outcome = if (admissible and wholeProgramOk) SpecPass else SpecFail
    all {
      prefixLen.in(SPEC_DEPTHS),
      prefixLen <= queue.length(),
      specResults.get(prefixLen) == SpecPending,
      specResults' = specResults.put(prefixLen, outcome),
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      candidates' = candidates,
      queue' = queue,
      leases' = leases,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // 8. Atomic publish of a passing speculative batch prefix queue[0..prefixLen).
  //    Re-checks every commit precondition at publish time (atomic commit gate),
  //    advances main ONCE to the validated batch-tip revision `pub.newHead`, records
  //    `revWholeProgramOk[pub.newHead] = true` ONLY for that validated tip, and
  //    keeps per-member provenance (`prefixSpecOutcome`, `wholeProgramPassed`) distinct.
  action publishBatch(prefixLen: int): bool = {
    val pub = applyBatchPublish(queue, prefixLen, candidates, headRev, headVersions, specResults, true)
    val remainingQueue = queue.slice(prefixLen, queue.length())
    val nextCands = CANDS.mapBy(cid =>
      if (pub.committedIds.contains(cid)) { ...candidates.get(cid), status: Committed }
      else candidates.get(cid)
    )
    all {
      prefixLen.in(SPEC_DEPTHS),
      prefixLen <= queue.length(),
      specResults.get(prefixLen) == SpecPass,
      // Re-verify all preconditions atomically at publish time!
      prefixAdmissible(queue, prefixLen, candidates, headVersions, leases, cancelledCands),
      headRev' = pub.newHead,
      history' = history.append(pub.newHead),
      prevHistoryLen' = history.length(),
      headVersions' = pub.newVersions,
      revWholeProgramOk' = revWholeProgramOk.put(pub.newHead, true),
      candidates' = nextCands,
      queue' = remainingQueue,
      // Head moved: reset speculative batch results for remaining queued candidates.
      specResults' = pendingSpecResults,
      leases' = releaseLeasesFor(leases, pub.committedIds),
      acceptedCommits' = acceptedCommits.concat(pub.addedRecords),
      committedSet' = committedSet.union(Set(pub.newHead)),
      committedCandIds' = committedCandIds.union(pub.committedIds),
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs.union(pub.newlySuperseded),
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // 9. Automatic bisection when speculative batch prefix [0..prefixLen) fails.
  //    - If prefixLen == 1: evict queue[0]. If stale read-set or missing lease, return to Proposed
  //      for replay/re-acquisition (invalidating evidence); otherwise mark Failed and release leases.
  //    - If prefixLen > 1: bisect at mid = prefixLen / 2; keep [0..mid) and tail [prefixLen..end)
  //      in queue, and eject the suspect second half [mid..prefixLen) back to Proposed (with
  //      evidence invalidated) so the passing prefix can land and ejected items revalidate.
  action bisectBatch(prefixLen: int): bool = {
    val mid = if (prefixLen == 1) 0 else prefixLen / 2
    val ejectedSlice = queue.slice(mid, prefixLen)
    val ejectedIds = listToSet(ejectedSlice)
    val keptQueue = queue.slice(0, mid).concat(queue.slice(prefixLen, queue.length()))
    val nextCands = CANDS.mapBy(cid =>
      if (ejectedIds.contains(cid)) {
        val c = candidates.get(cid)
        if (prefixLen == 1 and readSetMatches(c, headVersions) and holdsRequiredLeases(cid, c, leases)) {
          // Single candidate at head with matching read-set and leases failed whole-program check.
          { ...c, status: Failed, evidenceValid: false, evidenceClosure: 0 }
        } else {
          // Stale read-set, missing lease, or batch interaction conflict -> eject to Proposed for replay/revalidation.
          { ...c, status: Proposed, evidenceValid: false, evidenceClosure: 0 }
        }
      } else {
        candidates.get(cid)
      }
    )
    val failedIds = ejectedIds.filter(cid => nextCands.get(cid).status == Failed)
    // Preserve spec results for prefixes strictly inside kept [0..mid), reset depths > mid.
    val nextSpec = SPEC_DEPTHS.mapBy(d =>
      if (d <= mid) specResults.get(d) else SpecPending
    )
    all {
      prefixLen.in(SPEC_DEPTHS),
      prefixLen <= queue.length(),
      specResults.get(prefixLen) == SpecFail,
      candidates' = nextCands,
      queue' = keptQueue,
      specResults' = nextSpec,
      leases' = releaseLeasesFor(leases, failedIds),
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // 10. Cancel an uncommitted, uncancelled candidate at any stage (Proposed, Validated, or Queued).
  //     Removes it from the queue, resets affected spec results, releases leases, and marks Cancelled.
  action cancelCandidate(candId: int): bool = {
    val c = candidates.get(candId)
    val wasQueued = listContains(queue, candId)
    all {
      candId.in(CANDS),
      c.status.in(Set(Proposed, Validated, Queued)),
      not(cancelledCands.contains(candId)),
      candidates' = candidates.put(candId, {
        ...c,
        status: Cancelled,
        evidenceValid: false,
        evidenceClosure: 0,
      }),
      queue' = if (wasQueued) listRemove(queue, candId) else queue,
      specResults' = if (wasQueued) pendingSpecResults else specResults,
      leases' = releaseLeasesFor(leases, Set(candId)),
      cancelledCands' = cancelledCands.union(Set(candId)),
      headRev' = headRev,
      history' = history,
      prevHistoryLen' = history.length(),
      headVersions' = headVersions,
      revWholeProgramOk' = revWholeProgramOk,
      acceptedCommits' = acceptedCommits,
      committedSet' = committedSet,
      committedCandIds' = committedCandIds,
      supersededRevs' = supersededRevs,
      nextClosureDigest' = nextClosureDigest,
    }
  }

  // =========================================================================
  // Next-State Relation (fully parametric over CANDS, DEFS, HOTSPOTS, MAX_SPEC_DEPTH)
  // =========================================================================

  action stepPropose: bool = {
    nondet candId = CANDS.oneOf()
    nondet readDefs = DEFS.powerset().oneOf()
    nondet writeDefs = readDefs.powerset().oneOf()
    nondet reqLeases = HOTSPOTS.powerset().oneOf()
    nondet aloneOk = Set(true, false).oneOf()
    propose(candId, readDefs, writeDefs, reqLeases, aloneOk)
  }

  action stepProposeRevert: bool = {
    nondet candId = CANDS.oneOf()
    nondet readDefs = DEFS.powerset().oneOf()
    nondet writeDefs = readDefs.powerset().oneOf()
    nondet targetRev = committedSet.exclude(Set(0)).oneOf()
    proposeRevert(candId, readDefs, writeDefs, targetRev)
  }

  action stepAcquireLease: bool = {
    nondet candId = CANDS.oneOf()
    nondet hotspot = HOTSPOTS.oneOf()
    acquireLease(candId, hotspot)
  }

  action stepReleaseLease: bool = {
    nondet candId = CANDS.oneOf()
    nondet hotspot = HOTSPOTS.oneOf()
    releaseLease(candId, hotspot)
  }

  action stepValidate: bool = {
    nondet candId = CANDS.oneOf()
    validateCandidate(candId)
  }

  action stepEnqueue: bool = {
    nondet candId = CANDS.oneOf()
    enqueueCandidate(candId)
  }

  action stepReplay: bool = {
    nondet candId = CANDS.oneOf()
    nondet replayOk = Set(true, false).oneOf()
    replayCandidate(candId, replayOk)
  }

  action stepEvalSpecBatch: bool = {
    nondet prefixLen = SPEC_DEPTHS.oneOf()
    nondet wholeProgramOk = Set(true, false).oneOf()
    evalSpecBatch(prefixLen, wholeProgramOk)
  }

  action stepPublishBatch: bool = {
    nondet prefixLen = SPEC_DEPTHS.oneOf()
    publishBatch(prefixLen)
  }

  action stepBisectBatch: bool = {
    nondet prefixLen = SPEC_DEPTHS.oneOf()
    bisectBatch(prefixLen)
  }

  action stepCancel: bool = {
    nondet candId = CANDS.oneOf()
    cancelCandidate(candId)
  }

  action step: bool = any {
    stepPropose,
    stepProposeRevert,
    stepAcquireLease,
    stepReleaseLease,
    stepValidate,
    stepEnqueue,
    stepReplay,
    stepEvalSpecBatch,
    stepPublishBatch,
    stepBisectBatch,
    stepCancel,
  }

  // =========================================================================
  // Five Global Safety Invariants (Architecture Sec 15 & CONTRACTS.md Sec 3)
  // =========================================================================

  // Invariant 1: No accepted revision fails the whole-program check, and no batch member
  //              receives a per-member passing claim unless its own prefix actually passed.
  val inv_no_bad_accepted_revision: bool = and {
    history.foldl(true, (ok, r) => ok and revWholeProgramOk.get(r)),
    acceptedCommits.foldl(true, (ok, rec) =>
      ok
        and rec.aloneValid
        and rec.batchTipPassed
        and committedSet.contains(rec.rev)
        and revWholeProgramOk.get(rec.rev)
        and (rec.wholeProgramPassed == (rec.prefixSpecOutcome == SpecPass))
    ),
  }

  // Invariant 2: Every committed candidate's read set matched the head at commit.
  val inv_read_set_matched_at_commit: bool =
    acceptedCommits.foldl(true, (ok, rec) =>
      ok and DEFS.forall(d =>
        rec.readSet.get(d) == 0 or rec.headVersionsAtCommit.get(d) == rec.readSet.get(d)
      )
    )

  // Invariant 3: Evidence used for a commit refers to that candidate's exact closure.
  val inv_evidence_matches_closure: bool = and {
    acceptedCommits.foldl(true, (ok, rec) =>
      ok and rec.evidenceValid and rec.closureDigest > 0 and rec.evidenceClosure == rec.closureDigest
    ),
    CANDS.forall(cid => {
      val c = candidates.get(cid)
      (c.status == Queued) implies hasValidEvidence(c)
    }),
  }

  // Invariant 4: No accepted commit is lost (monotonic history & commit log, even across reverts).
  val inv_no_accepted_commit_lost: bool = and {
    history.length() >= 1,
    history.length() >= prevHistoryLen,
    history.nth(0) == 0,
    history.nth(history.length() - 1) == headRev,
    committedSet.forall(r => listContains(history, r)),
    supersededRevs.forall(r => committedSet.contains(r) and listContains(history, r)),
    committedCandIds.forall(cid =>
      candidates.get(cid).status == Committed
        and acceptedCommits.foldl(false, (found, rec) => found or rec.candId == cid)
    ),
  }

  // Invariant 5: A cancelled candidate never publishes.
  val inv_cancelled_never_publishes: bool = and {
    cancelledCands.intersect(committedCandIds) == Set(),
    acceptedCommits.foldl(true, (ok, rec) => ok and not(cancelledCands.contains(rec.candId))),
    cancelledCands.forall(cid =>
      candidates.get(cid).status == Cancelled and not(listContains(queue, cid))
    ),
  }

  // Combined global invariant for single-command verification.
  val all_invariants: bool = and {
    inv_no_bad_accepted_revision,
    inv_read_set_matched_at_commit,
    inv_evidence_matches_closure,
    inv_no_accepted_commit_lost,
    inv_cancelled_never_publishes,
  }

  // Alias exposing the `inv_all` verification entry point alongside `all_invariants`.
  val inv_all: bool = all_invariants

  // =========================================================================
  // Reachability Witnesses / Observations (confirming no dead actions)
  // =========================================================================

  val w_committed_any: bool = acceptedCommits.length() >= 1
  val w_spec_batch_2_published: bool = acceptedCommits.length() >= 2
  val w_spec_batch_full_queued: bool = MAX_SPEC_DEPTH >= 1 and queue.length() == MAX_SPEC_DEPTH
  val w_replayed: bool = CANDS.exists(cid => candidates.get(cid).generation >= 2)
  val w_bisected: bool = SPEC_DEPTHS.exists(d => specResults.get(d) == SpecFail)
  val w_cancelled: bool = cancelledCands.size() >= 1
  val w_lease_held: bool = HOTSPOTS.exists(h => leases.get(h) != 0)
  val w_reverted: bool = supersededRevs.size() >= 1
  val w_failed_prefix_batch_published: bool =
    acceptedCommits.foldl(false, (found, rec) =>
      found or (rec.prefixSpecOutcome == SpecFail and not(rec.wholeProgramPassed) and rec.batchTipPassed)
    )
}

// Concrete bounded 3-candidate instance (matching the original 3/2/1/3 domain).
module commit_queue_param_small {
  import commit_queue_param(
    CANDS = Set(1, 2, 3),
    DEFS = Set(1, 2),
    HOTSPOTS = Set(1),
    MAX_SPEC_DEPTH = 3,
  ).*
}

// Larger concrete instance (5 candidates, 4 defs, 2 hotspots, speculative depth 4).
module commit_queue_param_large {
  import commit_queue_param(
    CANDS = Set(1, 2, 3, 4, 5),
    DEFS = Set(1, 2, 3, 4),
    HOTSPOTS = Set(1, 2),
    MAX_SPEC_DEPTH = 4,
  ).*
}
