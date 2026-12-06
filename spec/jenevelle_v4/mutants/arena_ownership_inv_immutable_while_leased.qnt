// Jenevelle v4 ArenaOwnershipModel (SWB4-038).
// Covers: producer-to-consumer staging lease ownership, byte immutability while
// a reader lease is active, and generation fencing across arena resets/memory growth.
// Out of scope: byte-level GPUQueue.writeBuffer host marshalling.
module arena_ownership {
  pure val defect = 1

  // Lease state: 0 = Free, 1 = ProducerWriting, 2 = PublishedToConsumer
  type Arena = {
    arenaGen: int,
    leaseState: int,
    leaseGen: int,
    readerHolding: bool,
    mutatedWhilePublished: bool,
    consumedStaleGen: bool,
    retiredCount: int
  }

  var s: Arena

  action init = s' = {
    arenaGen: 0,
    leaseState: 0,
    leaseGen: -1,
    readerHolding: false,
    mutatedWhilePublished: false,
    consumedStaleGen: false,
    retiredCount: 0
  }

  action beginWrite = all {
    s.leaseState == 0,
    not(s.readerHolding),
    s' = s.with("leaseState", 1).with("leaseGen", s.arenaGen)
  }

  action publishFrame = all {
    s.leaseState == 1,
    s.leaseGen == s.arenaGen,
    s' = s.with("leaseState", 2).with("readerHolding", true)
  }

  // Producer attempting to reuse/overwrite published bytes before reader retires.
  action producerOverwriteAttempt = all {
    s.leaseState == 2,
    s.readerHolding,
    val allowOverwrite = if (defect == 1) true else false
    s' = if (allowOverwrite) s.with("mutatedWhilePublished", true) else s
  }

  action consumerAckRetire = all {
    s.leaseState == 2,
    s.readerHolding,
    s.leaseGen == s.arenaGen,
    s' = s.with("leaseState", 0)
          .with("readerHolding", false)
          .with("leaseGen", -1)
          .with("retiredCount", s.retiredCount + 1)
  }

  action growOrResetArena = all {
    s.arenaGen < 3,
    s' = s.with("arenaGen", s.arenaGen + 1)
          .with("leaseState", 0)
          .with("readerHolding", false)
          .with("leaseGen", -1)
  }

  // Consumer attempting to read a view from prior arenaGen 0 after growth/reset.
  action consumeStaleViewAttempt = all {
    s.arenaGen > 0,
    val viewGen = 0
    val admit = if (defect == 2) true else (viewGen == s.arenaGen)
    s' = if (admit) s.with("consumedStaleGen", true) else s
  }

  action idle = s' = s

  action step = any {
    beginWrite,
    publishFrame,
    producerOverwriteAttempt,
    consumerAckRetire,
    growOrResetArena,
    consumeStaleViewAttempt,
    idle
  }

  val inv_immutable_while_leased = not(s.mutatedWhilePublished)
  val inv_generation_fenced =
    not(s.consumedStaleGen) and
    ((s.leaseState == 2) implies (s.leaseGen == s.arenaGen and s.readerHolding))
  val inv_all = and { inv_immutable_while_leased, inv_generation_fenced }
  val wit_publish_and_retire = s.retiredCount >= 1 and s.arenaGen >= 1 and s.leaseState == 0
  val not_wit_publish_and_retire = not(wit_publish_and_retire)
}
