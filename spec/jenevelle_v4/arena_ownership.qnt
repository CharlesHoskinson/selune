// Jenevelle v4 ArenaOwnershipModel (SWB4-038).
// Covers: producer-to-consumer staging lease ownership, explicit published byte
// snapshot immutability while a reader lease is active, and generation fencing
// across arena resets/memory growth.
// Out of scope: byte-level GPUQueue.writeBuffer host marshalling.
module arena_ownership {
  pure val defect = 0

  // Lease state: 0 = Free, 1 = ProducerWriting, 2 = PublishedToConsumer
  type Arena = {
    arenaGen: int,
    leaseState: int,
    leaseGen: int,
    readerHolding: bool,
    bufferPayload: int,
    publishedSnapshot: int,
    lastConsumedGen: int,
    retiredCount: int
  }

  var s: Arena

  action init = s' = {
    arenaGen: 0,
    leaseState: 0,
    leaseGen: -1,
    readerHolding: false,
    bufferPayload: 0,
    publishedSnapshot: 0,
    lastConsumedGen: -1,
    retiredCount: 0
  }

  action beginWrite = all {
    s.leaseState == 0,
    not(s.readerHolding),
    s' = s.with("leaseState", 1)
          .with("leaseGen", s.arenaGen)
          .with("bufferPayload", s.bufferPayload + 1)
  }

  action publishFrame = all {
    s.leaseState == 1,
    s.leaseGen == s.arenaGen,
    s' = s.with("leaseState", 2)
          .with("readerHolding", true)
          .with("publishedSnapshot", s.bufferPayload)
  }

  // Producer attempting to reuse/overwrite published bytes before reader retires.
  action producerOverwriteAttempt = all {
    s.leaseState == 2,
    s.readerHolding,
    val allowOverwrite = if (defect == 1) true else false
    s' = if (allowOverwrite) s.with("bufferPayload", s.bufferPayload + 1) else s
  }

  action consumerAckRetire = all {
    s.leaseState == 2,
    s.readerHolding,
    s.leaseGen == s.arenaGen,
    s' = s.with("leaseState", 0)
          .with("readerHolding", false)
          .with("leaseGen", -1)
          .with("lastConsumedGen", s.leaseGen)
          .with("retiredCount", s.retiredCount + 1)
  }

  action growOrResetArena = all {
    s.arenaGen < 3,
    s' = s.with("arenaGen", s.arenaGen + 1)
          .with("leaseState", 0)
          .with("readerHolding", false)
          .with("leaseGen", -1)
          .with("lastConsumedGen", -1)
  }

  // Consumer attempting to read a view from prior arenaGen 0 after growth/reset.
  action consumeStaleViewAttempt = all {
    s.arenaGen > 0,
    val viewGen = 0
    val admit = if (defect == 2) true else (viewGen == s.arenaGen)
    s' = if (admit) s.with("lastConsumedGen", viewGen) else s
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

  val inv_immutable_while_leased =
    (s.leaseState == 2 and s.readerHolding) implies (s.bufferPayload == s.publishedSnapshot)
  val inv_generation_fenced =
    ((s.lastConsumedGen == -1) or (s.lastConsumedGen == s.arenaGen)) and
    ((s.leaseState == 2) implies (s.leaseGen == s.arenaGen and s.readerHolding))
  val inv_all = and { inv_immutable_while_leased, inv_generation_fenced }
  val wit_publish_and_retire =
    s.retiredCount >= 1 and s.arenaGen >= 1 and s.leaseState == 0 and s.publishedSnapshot >= 1
  val not_wit_publish_and_retire = not(wit_publish_and_retire)
}
