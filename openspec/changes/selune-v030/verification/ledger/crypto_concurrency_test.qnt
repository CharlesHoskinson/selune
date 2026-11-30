module crypto_concurrency_test {
  import crypto_concurrency.* from "./crypto_concurrency"

  run conflictingAndDisjointResultsTest =
    initWith(20)
      .then(dispatch(1)).then(dispatch(3))
      .then(receive(3, 0)).then(receive(1, 0))
      .then(advance).expect(staleAtHead and node.cursor == 1).then(advance)
      .expect(node.prefix.store.get("y").value == 2)
      .then(dispatch(4)).then(receive(4, 0))
      .then(advance).expect(staleAtHead and node.prefix.store.get("x").version == 3).then(advance)
      .expect(reusableAtHead and node.cursor == 4)
      .then(advance).then(advance).then(publish)
      .expect(serialPrefix and atomicPublication and node.durable.gas == 14)

  run stateAuthorizationRunsOnCurrentPrefixTest =
    initWith(20)
      .then(advance).then(dispatch(5)).then(receive(5, 0))
      .then(advance).then(advance).then(advance).then(advance)
      .expect(staleAtHead and node.cursor == 5).then(advance)
      .expect(node.prefix.receipts.nth(5).outcome == Applied and serialPrefix)

  run fullWorkerQueueDoesNotBlockHeadTest =
    initWith(20)
      .then(dispatch(3)).then(dispatch(4))
      .then(receive(3, 0)).then(receive(4, 0))
      .expect(node.ready.keys().size() == workerLimit)
      .then(advance)
      .expect(node.cursor == 1 and boundedWorkers and serialPrefix)

  run cancelledWorkCountsUntilDrainTest =
    initWith(20)
      .then(dispatch(1)).then(cancel(1))
      .expect(node.draining.contains((1, 0)) and reservedWork(node) == 3 and not(canDispatch(4)))
      .then(receive(1, 0)).then(dispatch(4))
      .expect(node.running == Set(4) and node.ready.keys().size() == 0 and boundedWorkers)

  run oldNativeWorkCountsAfterRestartTest =
    initWith(20)
      .then(dispatch(1)).then(crash)
      .expect(node.draining.contains((1, 0)) and reservedWork(node) == 3 and not(canDispatch(4)))
      .then(receive(1, 0)).then(dispatch(4))
      .expect(node.running == Set(4) and boundedWorkers and atomicPublication)

  run lateAndDuplicateRepliesTest =
    initWith(20)
      .then(dispatch(0)).then(advance).then(crash)
      .expect(node.draining.contains((0, 0)))
      .then(dispatch(0)).then(receive(0, 0))
      .expect(node.running.contains(0) and node.ready.keys().size() == 0 and
        not(node.draining.contains((0, 0))))
      .then(receive(0, 1)).then(receive(0, 1))
      .expect(node.ready.keys() == Set(0) and node.running.size() == 0 and node.cursor == 0)
      .then(advance)
      .expect(node.cursor == 1 and serialPrefix and atomicPublication)

  run postPublicationCrashTest =
    initWith(20)
      .then(advance).then(advance).then(advance).then(advance).then(advance).then(advance)
      .then(publish).then(crash)
      .expect(published and atomicPublication and node.cursor == order.length())

  run blockGasRejectsBeforePublicationTest =
    initWith(11)
      .then(advance).then(advance).then(advance).then(advance).then(advance)
      .expect(rejected and deterministicLimit and node.durable == emptyPrefix)
      .then(crash)
      .expect(node.cursor == 0 and atomicPublication)

  run exactBlockGasCapPublishesTest =
    initWith(14)
      .then(advance).then(advance).then(advance).then(advance).then(advance).then(advance)
      .then(publish)
      .expect(node.durable.gas == node.limit and atomicPublication)

  run omittedVersionValidationIsDetectedTest =
    initWith(20)
      .then(dispatch(1)).then(receive(1, 0)).then(advance).then(advanceWith(false))
      .expect(not(serialPrefix) and node.prefix.receipts.nth(1).outcome == MissingInput)
}
