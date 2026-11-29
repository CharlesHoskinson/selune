// Deterministic scenario tests and 5 invariant bug-injection negative controls
// for spec/commit_queue.qnt.
//
// Run tests:
//   quint test spec/commit_queue_test.qnt --main commit_queue_test
//
// Run negative controls (each MUST report a violation of its target invariant):
//   quint run spec/commit_queue_test.qnt --main commit_queue_test --step bugStep_1_bad_rev --invariant inv_no_bad_accepted_revision --max-samples 500
//   quint run spec/commit_queue_test.qnt --main commit_queue_test --step bugStep_2_stale_read_set --invariant inv_read_set_matched_at_commit --max-samples 500
//   quint run spec/commit_queue_test.qnt --main commit_queue_test --step bugStep_3_stale_evidence --invariant inv_evidence_matches_closure --max-samples 500
//   quint run spec/commit_queue_test.qnt --main commit_queue_test --step bugStep_4_lost_commit --invariant inv_no_accepted_commit_lost --max-samples 500
//   quint run spec/commit_queue_test.qnt --main commit_queue_test --step bugStep_5_cancelled_publishes --invariant inv_cancelled_never_publishes --max-samples 500

module commit_queue_test {
  import commit_queue.* from "./commit_queue"

  // =========================================================================
  // Positive Deterministic Tests
  // =========================================================================

  run happySingleCommitTest = {
    init
      .then(propose(1, 1, false, true))
      .then(validateCandidate(1))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(all_invariants and headRev == 1 and acceptedCommits.length() == 1 and history == List(0, 1))
  }

  run speculativeBatchTwoDisjointTest = {
    // Candidate 1 touches def 1, candidate 2 touches def 2 -> disjoint, land atomically in batch 2.
    // Only prefix 2 (A+B) was whole-program checked (`SpecPass`); prefix 1 (A) was `SpecPending`.
    // Only ONE accepted revision (rev 1 = batch tip A+B) is appended to history; member A records
    // `prefixSpecOutcome == SpecPending` and `wholeProgramPassed == false` (no false pass claim!).
    init
      .then(propose(1, 1, false, true))
      .then(propose(2, 2, false, true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(enqueueCandidate(2))
      .then(evalSpecBatch(2, true))
      .then(publishBatch(2))
      .expect(
        all_invariants
          and headRev == 1
          and history == List(0, 1)
          and revWholeProgramOk.get(1)
          and acceptedCommits.length() == 2
          and acceptedCommits.nth(0).rev == 1
          and acceptedCommits.nth(0).prefixSpecOutcome == SpecPending
          and not(acceptedCommits.nth(0).wholeProgramPassed)
          and acceptedCommits.nth(0).batchTipPassed
          and acceptedCommits.nth(1).rev == 1
          and acceptedCommits.nth(1).prefixSpecOutcome == SpecPass
          and acceptedCommits.nth(1).wholeProgramPassed
          and acceptedCommits.nth(1).batchTipPassed
          and queue.length() == 0
      )
  }

  run failedPrefixBatchTipLandsWithoutFalsePassTest = {
    // Audit F01 regression witness: prefix A (1) explicitly FAILS whole-program check,
    // while combined batch A+B (2) PASSES whole-program check and lands as a single accepted
    // batch-tip revision (`history == List(0, 1)`). Member A MUST NOT receive a per-member
    // passing claim (`wholeProgramPassed == false`, `prefixSpecOutcome == SpecFail`).
    init
      .then(propose(1, 1, false, true))
      .then(propose(2, 2, false, true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(enqueueCandidate(2))
      .then(evalSpecBatch(1, false))
      .then(evalSpecBatch(2, true))
      .expect(specResults.get(1) == SpecFail and specResults.get(2) == SpecPass)
      .then(publishBatch(2))
      .expect(
        all_invariants
          and inv_all
          and headRev == 1
          and history == List(0, 1)
          and revWholeProgramOk.get(1)
          and acceptedCommits.length() == 2
          and acceptedCommits.nth(0).candId == 1
          and acceptedCommits.nth(0).rev == 1
          and acceptedCommits.nth(0).prefixSpecOutcome == SpecFail
          and not(acceptedCommits.nth(0).wholeProgramPassed)
          and acceptedCommits.nth(0).batchTipPassed
          and acceptedCommits.nth(1).candId == 2
          and acceptedCommits.nth(1).rev == 1
          and acceptedCommits.nth(1).prefixSpecOutcome == SpecPass
          and acceptedCommits.nth(1).wholeProgramPassed
          and acceptedCommits.nth(1).batchTipPassed
      )
  }

  run passesAloneFailsTogetherBisectTest = {
    // A (1), B (2), C (3) all pass alone and enter queue [1, 2, 3].
    // Whole-program check passes for A (prefix 1) and fails for A+B (prefix 2).
    // Bisection ejects B back to Proposed, keeps [1, 3], then A publishes cleanly!
    init
      .then(propose(1, 1, false, true))
      .then(propose(2, 2, false, true))
      .then(propose(3, 1, false, true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(validateCandidate(3))
      .then(enqueueCandidate(1))
      .then(enqueueCandidate(2))
      .then(enqueueCandidate(3))
      .expect(queue == List(1, 2, 3))
      .then(evalSpecBatch(1, true))
      .then(evalSpecBatch(2, false))
      .expect(specResults.get(1) == SpecPass and specResults.get(2) == SpecFail)
      .then(bisectBatch(2))
      .expect(queue == List(1, 3) and candidates.get(2).status == Proposed and not(candidates.get(2).evidenceValid))
      .then(publishBatch(1))
      .expect(all_invariants and headRev == 1 and candidates.get(1).status == Committed and queue == List(3))
  }

  run readSetConflictAndReplayTest = {
    // Both 1 and 2 read def 1 at v1. Candidate 1 lands (def 1 -> v2).
    // Candidate 2 replays onto headRev=1 (generation 2, new closureDigest, evidence invalidated),
    // re-validates for the new closure, enqueues, and publishes cleanly.
    init
      .then(propose(1, 1, false, true))
      .then(propose(2, 3, false, true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(headRev == 1 and headVersions.get(1) == 2 and not(readSetMatches(candidates.get(2), headVersions)))
      .then(replayCandidate(2, true))
      .expect(
        candidates.get(2).status == Proposed
          and candidates.get(2).generation == 2
          and candidates.get(2).readSet.get(1) == 2
          and not(candidates.get(2).evidenceValid)
      )
      .then(validateCandidate(2))
      .then(enqueueCandidate(2))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(all_invariants and headRev == 2 and acceptedCommits.length() == 2)
  }

  run hotspotLeaseContentionTest = {
    // Both 1 and 2 need hotspot 1. Candidate 1 acquires lease, commits (releasing lease),
    // then candidate 2 acquires lease and commits.
    init
      .then(propose(1, 1, true, true))
      .then(propose(2, 2, true, true))
      .then(acquireLease(1, 1))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(leases.get(1) == 0 and headRev == 1)
      .then(acquireLease(2, 1))
      .then(enqueueCandidate(2))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(all_invariants and leases.get(1) == 0 and headRev == 2)
  }

  run cancelQueuedCandidateTest = {
    init
      .then(propose(1, 1, true, true))
      .then(acquireLease(1, 1))
      .then(validateCandidate(1))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(cancelCandidate(1))
      .expect(
        all_invariants
          and candidates.get(1).status == Cancelled
          and cancelledCands.contains(1)
          and queue.length() == 0
          and leases.get(1) == 0
      )
  }

  run revertAsOrdinaryCandidateTest = {
    // Commit 1 lands -> rev 1. Revert candidate 2 targeting rev 1 lands -> rev 2.
    // History is monotonic [0, 1, 2]; rev 1 is marked superseded, never dropped.
    init
      .then(propose(1, 1, false, true))
      .then(validateCandidate(1))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .then(proposeRevert(2, 1, 1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(2))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(
        all_invariants
          and history == List(0, 1, 2)
          and committedSet == Set(0, 1, 2)
          and supersededRevs == Set(1)
      )
  }

  // =========================================================================
  // Bug-Injection Actions (Negative Controls for Each of the 5 Invariants)
  // =========================================================================

  // Bug 1a: Publish a batch that FAILED whole-program check (violates inv_no_bad_accepted_revision).
  action bugPublishWithoutWholeProgramCheck(prefixLen: int): bool = {
    val pub = applyBatchPublish(queue, prefixLen, candidates, headRev, headVersions, specResults, false)
    val remainingQueue = queue.slice(prefixLen, queue.length())
    val nextCands = CANDS.mapBy(cid =>
      if (pub.committedIds.contains(cid)) { ...candidates.get(cid), status: Committed }
      else candidates.get(cid)
    )
    all {
      prefixLen.in(SPEC_DEPTHS),
      prefixLen <= queue.length(),
      specResults.get(prefixLen) == SpecFail,
      headRev' = pub.newHead,
      history' = history.append(pub.newHead),
      prevHistoryLen' = history.length(),
      headVersions' = pub.newVersions,
      revWholeProgramOk' = revWholeProgramOk.put(pub.newHead, false),
      candidates' = nextCands,
      queue' = remainingQueue,
      specResults' = pendingSpecResults,
      leases' = releaseLeasesFor(leases, pub.committedIds),
      acceptedCommits' = acceptedCommits.concat(pub.addedRecords),
      committedSet' = committedSet.union(Set(pub.newHead)),
      committedCandIds' = committedCandIds.union(pub.committedIds),
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs.union(pub.newlySuperseded),
    }
  }

  // Bug 1b (Audit F01 bug control): Publish passing batch A+B while prefix A FAILED,
  //         and erroneously record `wholeProgramPassed = true` for member A!
  //         (MUST violate strengthened `inv_no_bad_accepted_revision`!)
  action bugMarkFailedPrefixPassed(prefixLen: int): bool = {
    val pub = applyBatchPublish(queue, prefixLen, candidates, headRev, headVersions, specResults, true)
    val forgedRecords = pub.addedRecords.foldl(List(), (acc, r) =>
      acc.append({ ...r, wholeProgramPassed: true })
    )
    val remainingQueue = queue.slice(prefixLen, queue.length())
    val nextCands = CANDS.mapBy(cid =>
      if (pub.committedIds.contains(cid)) { ...candidates.get(cid), status: Committed }
      else candidates.get(cid)
    )
    all {
      prefixLen.in(SPEC_DEPTHS),
      prefixLen >= 2,
      prefixLen <= queue.length(),
      specResults.get(1) == SpecFail,
      specResults.get(prefixLen) == SpecPass,
      prefixAdmissible(queue, prefixLen, candidates, headVersions, leases, cancelledCands),
      headRev' = pub.newHead,
      history' = history.append(pub.newHead),
      prevHistoryLen' = history.length(),
      headVersions' = pub.newVersions,
      revWholeProgramOk' = revWholeProgramOk.put(pub.newHead, true),
      candidates' = nextCands,
      queue' = remainingQueue,
      specResults' = pendingSpecResults,
      leases' = releaseLeasesFor(leases, pub.committedIds),
      acceptedCommits' = acceptedCommits.concat(forgedRecords),
      committedSet' = committedSet.union(Set(pub.newHead)),
      committedCandIds' = committedCandIds.union(pub.committedIds),
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs.union(pub.newlySuperseded),
    }
  }

  // Bug 2: Commit a Validated candidate whose read-set is STALE without replaying
  //        (violates inv_read_set_matched_at_commit).
  action bugPublishStaleReadSet(candId: int): bool = {
    val c = candidates.get(candId)
    val nextRev = headRev + 1
    val rec: CommitRecord = {
      candId: candId,
      rev: nextRev,
      closureDigest: c.closureDigest,
      evidenceValid: c.evidenceValid,
      evidenceClosure: c.evidenceClosure,
      readSet: c.readSet,
      headVersionsAtCommit: headVersions,
      wholeProgramPassed: true,
      prefixSpecOutcome: SpecPass,
      batchTipPassed: true,
      aloneValid: c.aloneValid,
    }
    all {
      candId.in(CANDS),
      c.status == Validated,
      not(readSetMatches(c, headVersions)),
      headRev' = nextRev,
      history' = history.append(nextRev),
      prevHistoryLen' = history.length(),
      headVersions' = applyWrites(headVersions, c.writeDefs),
      revWholeProgramOk' = revWholeProgramOk.put(nextRev, true),
      candidates' = candidates.put(candId, { ...c, status: Committed }),
      queue' = queue,
      specResults' = pendingSpecResults,
      leases' = releaseLeasesFor(leases, Set(candId)),
      acceptedCommits' = acceptedCommits.append(rec),
      committedSet' = committedSet.union(Set(nextRev)),
      committedCandIds' = committedCandIds.union(Set(candId)),
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
    }
  }

  // Bug 3: Replay updates closureDigest but FAILS to invalidate stale evidence,
  //        then commits with evidenceClosure != closureDigest
  //        (violates inv_evidence_matches_closure).
  action bugCommitWithStaleEvidence(candId: int): bool = {
    val c = candidates.get(candId)
    val rDefs = DEFS.filter(d => c.readSet.get(d) > 0)
    val newReadSet = buildReadSet(rDefs, headVersions)
    val nextGen = c.generation + 1
    val newDigest = computeClosureDigest(candId, headRev, nextGen, newReadSet, c.writeDefs)
    val nextRev = headRev + 1
    val rec: CommitRecord = {
      candId: candId,
      rev: nextRev,
      closureDigest: newDigest,
      evidenceValid: true,
      // BUG: reuses pre-replay evidenceClosure!
      evidenceClosure: c.evidenceClosure,
      readSet: newReadSet,
      headVersionsAtCommit: headVersions,
      wholeProgramPassed: true,
      prefixSpecOutcome: SpecPass,
      batchTipPassed: true,
      aloneValid: c.aloneValid,
    }
    all {
      candId.in(CANDS),
      c.status == Validated,
      c.evidenceValid,
      not(readSetMatches(c, headVersions)),
      headRev' = nextRev,
      history' = history.append(nextRev),
      prevHistoryLen' = history.length(),
      headVersions' = applyWrites(headVersions, c.writeDefs),
      revWholeProgramOk' = revWholeProgramOk.put(nextRev, true),
      candidates' = candidates.put(candId, {
        ...c,
        status: Committed,
        baseRev: headRev,
        readSet: newReadSet,
        generation: nextGen,
        closureDigest: newDigest,
      }),
      queue' = queue,
      specResults' = pendingSpecResults,
      leases' = releaseLeasesFor(leases, Set(candId)),
      acceptedCommits' = acceptedCommits.append(rec),
      committedSet' = committedSet.union(Set(nextRev)),
      committedCandIds' = committedCandIds.union(Set(candId)),
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
    }
  }

  // Bug 4: Force-push / truncate history dropping an accepted revision
  //        (violates inv_no_accepted_commit_lost).
  action bugDropAcceptedCommit: bool = all {
    history.length() >= 2,
    headRev' = history.nth(history.length() - 2),
    history' = history.slice(0, history.length() - 1),
    prevHistoryLen' = history.length(),
    headVersions' = headVersions,
    revWholeProgramOk' = revWholeProgramOk,
    candidates' = candidates,
    queue' = queue,
    specResults' = specResults,
    leases' = leases,
    acceptedCommits' = acceptedCommits,
    committedSet' = committedSet,
    committedCandIds' = committedCandIds,
    cancelledCands' = cancelledCands,
    supersededRevs' = supersededRevs,
  }

  // Bug 5: Race condition publishes a cancelled candidate
  //        (violates inv_cancelled_never_publishes).
  action bugPublishCancelledCandidate(candId: int): bool = {
    val c = candidates.get(candId)
    val nextRev = headRev + 1
    val rec: CommitRecord = {
      candId: candId,
      rev: nextRev,
      closureDigest: c.closureDigest,
      evidenceValid: true,
      evidenceClosure: c.closureDigest,
      readSet: c.readSet,
      headVersionsAtCommit: headVersions,
      wholeProgramPassed: true,
      prefixSpecOutcome: SpecPass,
      batchTipPassed: true,
      aloneValid: true,
    }
    all {
      candId.in(CANDS),
      cancelledCands.contains(candId),
      readSetMatches(c, headVersions),
      c.closureDigest > 0,
      headRev' = nextRev,
      history' = history.append(nextRev),
      prevHistoryLen' = history.length(),
      headVersions' = applyWrites(headVersions, c.writeDefs),
      revWholeProgramOk' = revWholeProgramOk.put(nextRev, true),
      candidates' = candidates.put(candId, { ...c, status: Committed }),
      queue' = queue,
      specResults' = pendingSpecResults,
      leases' = releaseLeasesFor(leases, Set(candId)),
      acceptedCommits' = acceptedCommits.append(rec),
      committedSet' = committedSet.union(Set(nextRev)),
      committedCandIds' = committedCandIds.union(Set(candId)),
      cancelledCands' = cancelledCands,
      supersededRevs' = supersededRevs,
    }
  }

  // Buggy step relations for randomized negative-control verification (`quint run`).
  action bugStep_1_bad_rev: bool = any {
    step,
    { nondet k = SPEC_DEPTHS.oneOf(); bugPublishWithoutWholeProgramCheck(k) },
  }

  action bugStep_1b_failed_prefix_passed: bool = any {
    step,
    { nondet k = SPEC_DEPTHS.oneOf(); bugMarkFailedPrefixPassed(k) },
  }

  action bugStep_2_stale_read_set: bool = any {
    step,
    { nondet cid = CANDS.oneOf(); bugPublishStaleReadSet(cid) },
  }

  action bugStep_3_stale_evidence: bool = any {
    step,
    { nondet cid = CANDS.oneOf(); bugCommitWithStaleEvidence(cid) },
  }

  action bugStep_4_lost_commit: bool = any {
    step,
    bugDropAcceptedCommit,
  }

  action bugStep_5_cancelled_publishes: bool = any {
    step,
    { nondet cid = CANDS.oneOf(); bugPublishCancelledCandidate(cid) },
  }

  // =========================================================================
  // Deterministic Negative Control `run` Tests (assert each bug is caught!)
  // =========================================================================

  run bug1CaughtByInvNoBadRevisionTest = {
    init
      .then(propose(1, 1, false, true))
      .then(validateCandidate(1))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, false))
      .then(bugPublishWithoutWholeProgramCheck(1))
      .expect(not(inv_no_bad_accepted_revision))
  }

  run bug1bFailedPrefixMarkedPassedCaughtTest = {
    // Audit F01 negative control: if a buggy publisher marks member A `wholeProgramPassed = true`
    // when prefix A failed and only A+B passed, `inv_no_bad_accepted_revision` MUST fail!
    init
      .then(propose(1, 1, false, true))
      .then(propose(2, 2, false, true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(enqueueCandidate(2))
      .then(evalSpecBatch(1, false))
      .then(evalSpecBatch(2, true))
      .then(bugMarkFailedPrefixPassed(2))
      .expect(not(inv_no_bad_accepted_revision))
  }

  run bug2CaughtByInvReadSetMatchedTest = {
    init
      .then(propose(1, 1, false, true))
      .then(propose(2, 1, false, true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .then(bugPublishStaleReadSet(2))
      .expect(not(inv_read_set_matched_at_commit))
  }

  run bug3CaughtByInvEvidenceMatchesClosureTest = {
    init
      .then(propose(1, 1, false, true))
      .then(propose(2, 1, false, true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .then(bugCommitWithStaleEvidence(2))
      .expect(not(inv_evidence_matches_closure))
  }

  run bug4CaughtByInvNoAcceptedCommitLostTest = {
    init
      .then(propose(1, 1, false, true))
      .then(validateCandidate(1))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .then(bugDropAcceptedCommit)
      .expect(not(inv_no_accepted_commit_lost))
  }

  run bug5CaughtByInvCancelledNeverPublishesTest = {
    init
      .then(propose(1, 1, false, true))
      .then(validateCandidate(1))
      .then(cancelCandidate(1))
      .then(bugPublishCancelledCandidate(1))
      .expect(not(inv_cancelled_never_publishes))
  }
}
