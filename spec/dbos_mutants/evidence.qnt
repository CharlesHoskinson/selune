// One verification ID. Atomic commits abstract DBOS step persistence.
// A crash before commit may repeat computation, never the committed record.
module dbos_workflow {
  var tests: int
  var proofs: int
  var testOK: bool
  var proofOK: bool
  var failed: bool
  var accepted: bool
  var replayed: bool

  action init = all {
    tests' = 0, proofs' = 0, testOK' = false, proofOK' = false,
    failed' = false, accepted' = false, replayed' = false
  }
  action testCommit(ok: bool): bool = all {
    tests == 0, tests' = 1, testOK' = ok, failed' = not(ok),
    proofs' = proofs, proofOK' = proofOK, accepted' = accepted, replayed' = replayed
  }
  action proofCommit(ok: bool): bool = all {
    testOK, proofs == 0, proofs' = 1, proofOK' = ok, failed' = not(ok),
    tests' = tests, testOK' = testOK, accepted' = ok, replayed' = replayed
  }
  action resume = all {
    tests' = tests, proofs' = proofs, testOK' = testOK, proofOK' = proofOK,
    failed' = failed, accepted' = (tests == 1 and not(failed)), replayed' = true
  }
  action step = any { testCommit(true), testCommit(false), proofCommit(true), proofCommit(false), resume }
  val inv_order = proofs > 0 implies testOK
  val inv_evidence = accepted implies (testOK and proofOK)
  val inv_once = tests <= 1 and proofs <= 1
  val inv_failure = failed implies not(accepted)
  val inv_all = inv_order and inv_evidence and inv_once and inv_failure
  val wit_replayed = replayed and accepted and tests == 1 and proofs == 1
  run recoveryTest = init.then(testCommit(true)).then(resume).then(proofCommit(true)).then(resume).expect(wit_replayed)
  run failedTest = init.then(testCommit(false)).then(resume).expect(failed and not(accepted) and proofs == 0)
  run rejectedProofTest = init.then(testCommit(true)).then(proofCommit(false)).then(resume).expect(failed and not(accepted))
}
