// Deterministic scenario tests for parameterized `spec/commit_queue_param.qnt`
// across TWO distinct parameterizations:
//   1. `commit_queue_param_small_test`: 3 candidates, 2 defs, 1 hotspot, MAX_SPEC_DEPTH = 3
//   2. `commit_queue_param_large_test`: 5 candidates, 4 defs, 2 hotspots, MAX_SPEC_DEPTH = 4
//
// Run tests:
//   quint test spec/commit_queue_param_test.qnt --main commit_queue_param_small_test
//   quint test spec/commit_queue_param_test.qnt --main commit_queue_param_large_test

module commit_queue_param_small_test {
  import commit_queue_param(
    CANDS = Set(1, 2, 3),
    DEFS = Set(1, 2),
    HOTSPOTS = Set(1),
    MAX_SPEC_DEPTH = 3,
  ).* from "./commit_queue_param"

  run happySingleCommitParamTest = {
    init
      .then(propose(1, Set(1), Set(1), Set(), true))
      .then(validateCandidate(1))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(
        all_invariants
          and inv_all
          and headRev == 1
          and acceptedCommits.length() == 1
          and history == List(0, 1)
      )
  }

  run failedPrefixBatchTipParamTest = {
    init
      .then(propose(1, Set(1), Set(1), Set(), true))
      .then(propose(2, Set(2), Set(2), Set(), true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(enqueueCandidate(1))
      .then(enqueueCandidate(2))
      .then(evalSpecBatch(1, false))
      .then(evalSpecBatch(2, true))
      .then(publishBatch(2))
      .expect(
        all_invariants
          and inv_all
          and w_failed_prefix_batch_published
          and headRev == 1
          and history == List(0, 1)
          and acceptedCommits.length() == 2
          and acceptedCommits.nth(0).prefixSpecOutcome == SpecFail
          and not(acceptedCommits.nth(0).wholeProgramPassed)
          and acceptedCommits.nth(1).wholeProgramPassed
      )
  }

  run cancelAndRevertParamTest = {
    init
      .then(propose(1, Set(1), Set(1), Set(1), true))
      .then(acquireLease(1, 1))
      .then(validateCandidate(1))
      .then(enqueueCandidate(1))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .then(propose(2, Set(2), Set(2), Set(), true))
      .then(cancelCandidate(2))
      .then(proposeRevert(3, Set(1), Set(1), 1))
      .then(validateCandidate(3))
      .then(enqueueCandidate(3))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(
        all_invariants
          and inv_all
          and w_cancelled
          and w_reverted
          and supersededRevs == Set(1)
          and headRev == 2
          and history == List(0, 1, 2)
      )
  }
}

module commit_queue_param_large_test {
  import commit_queue_param(
    CANDS = Set(1, 2, 3, 4, 5),
    DEFS = Set(1, 2, 3, 4),
    HOTSPOTS = Set(1, 2),
    MAX_SPEC_DEPTH = 4,
  ).* from "./commit_queue_param"

  // Full depth-4 speculative batch across 4 disjoint definitions + multi-hotspot lease!
  run depthFourDisjointMultiHotspotBatchTest = {
    init
      .then(propose(1, Set(1), Set(1), Set(1, 2), true))
      .then(propose(2, Set(2), Set(2), Set(), true))
      .then(propose(3, Set(3), Set(3), Set(), true))
      .then(propose(4, Set(4), Set(4), Set(), true))
      .then(acquireLease(1, 1))
      .then(acquireLease(1, 2))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(validateCandidate(3))
      .then(validateCandidate(4))
      .then(enqueueCandidate(1))
      .then(enqueueCandidate(2))
      .then(enqueueCandidate(3))
      .then(enqueueCandidate(4))
      .expect(w_spec_batch_full_queued and w_lease_held and queue.length() == 4)
      .then(evalSpecBatch(4, true))
      .then(publishBatch(4))
      .expect(
        all_invariants
          and inv_all
          and headRev == 1
          and history == List(0, 1)
          and acceptedCommits.length() == 4
          and leases.get(1) == 0
          and leases.get(2) == 0
          and queue.length() == 0
      )
  }

  // Depth-4 bisection (mid = 4 / 2 = 2): ejects [2..4), keeps [0..2), lands prefix 2,
  // then replays conflicting candidate 5 on multi-def write!
  run depthFourBisectAndMultiDefReplayTest = {
    init
      .then(propose(1, Set(1, 3), Set(1, 3), Set(), true))
      .then(propose(2, Set(2), Set(2), Set(), true))
      .then(propose(3, Set(4), Set(4), Set(), true))
      .then(propose(4, Set(4), Set(), Set(), true))
      .then(propose(5, Set(3, 4), Set(3), Set(), true))
      .then(validateCandidate(1))
      .then(validateCandidate(2))
      .then(validateCandidate(3))
      .then(validateCandidate(4))
      .then(validateCandidate(5))
      .then(enqueueCandidate(1))
      .then(enqueueCandidate(2))
      .then(enqueueCandidate(3))
      .then(enqueueCandidate(4))
      .then(evalSpecBatch(2, true))
      .then(evalSpecBatch(4, false))
      .then(bisectBatch(4))
      .expect(
        all_invariants
          and queue == List(1, 2)
          and candidates.get(3).status == Proposed
          and candidates.get(4).status == Proposed
          and specResults.get(2) == SpecPass
      )
      .then(publishBatch(2))
      .then(replayCandidate(5, true))
      .then(validateCandidate(5))
      .then(enqueueCandidate(5))
      .then(evalSpecBatch(1, true))
      .then(publishBatch(1))
      .expect(
        all_invariants
          and inv_all
          and w_replayed
          and headRev == 2
          and history == List(0, 1, 2)
          and acceptedCommits.length() == 3
      )
  }
}
