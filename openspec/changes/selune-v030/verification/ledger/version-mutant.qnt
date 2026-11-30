module crypto_concurrency {
  type Cell = { present: bool, value: int, version: int }
  type Store = str -> Cell
  type Outcome = Applied | MissingInput | BadAuthorization | ExpectedAbsent
  type Effect = { outcome: Outcome, gas: int, writes: Store }
  type Receipt = { index: int, outcome: Outcome, gas: int }
  type Prefix = { store: Store, gas: int, receipts: List[Receipt] }
  type Phase = Applying | Rejected | Published
  type Attempt = { effect: Effect, versions: str -> int }
  type Node = {
    cursor: int, prefix: Prefix, durable: Prefix, phase: Phase, limit: int,
    epoch: int, started: Set[int], running: Set[int], ready: int -> Attempt,
    draining: Set[(int, int)],
  }

  pure val order = List(0, 1, 2, 3, 4, 5)
  pure val slots = Set(0, 1, 2, 3, 4, 5)
  pure val workerLimit = 2
  pure val workLimit = 5
  pure val absent = { present: false, value: 0, version: 0 }
  pure val parent: Store = Map("x" -> absent, "y" -> absent, "w" -> absent,
    "z" -> { present: true, value: 0, version: 0 })
  pure val emptyPrefix: Prefix = { store: parent, gas: 0, receipts: List() }

  pure def write(i: int, key: str, value: int, gas: int): Effect = {
    outcome: Applied,
    gas: gas,
    writes: Map(key -> { present: true, value: value, version: i + 1 }),
  }

  pure def evaluate(i: int, store: Store): Effect =
    if (i == 0) write(i, "x", 1, 2)
    else if (i == 1) {
      val x = store.get("x")
      if (x.present) write(i, "y", x.value + 1, 4)
      else { outcome: MissingInput, gas: 1, writes: Map() }
    }
    else if (i == 2) { outcome: Applied, gas: 2,
      writes: Map("x" -> { ...absent, version: i + 1 }) }
    else if (i == 3) {
      if (store.get("x").present) { outcome: ExpectedAbsent, gas: 1, writes: Map() }
      else write(i, "w", 1, 2)
    }
    else if (i == 4) write(i, "z", store.get("z").value + 1, 3)
    else if (store.get("w").present) { outcome: Applied, gas: 1, writes: Map() }
    else { outcome: BadAuthorization, gas: 1, writes: Map() }

  pure def appendEffect(prefix: Prefix, i: int, effect: Effect): Prefix = {
    store: effect.writes.keys().fold(prefix.store,
      (store, key) => store.put(key, effect.writes.get(key))),
    gas: prefix.gas + effect.gas,
    receipts: prefix.receipts.append({ index: i, outcome: effect.outcome, gas: effect.gas }),
  }

  pure def reference(until: int): Prefix = order.foldl(emptyPrefix,
    (prefix, i) => if (i < until) appendEffect(prefix, i, evaluate(i, prefix.store)) else prefix)

  // The actual host must build this complete bounded point bundle. The fixture declares it directly.
  pure def footprint(i: int): Set[str] =
    if (i == 0 or i == 2) Set("x")
    else if (i == 1) Set("x", "y")
    else if (i == 3) Set("x", "w")
    else if (i == 4) Set("z")
    else Set("w")

  pure def speculate(i: int): Attempt = {
    effect: evaluate(i, parent),
    versions: footprint(i).mapBy(key => parent.get(key).version),
  }

  pure def stillCurrent(attempt: Attempt, store: Store): bool =
    attempt.versions.keys().forall(key => attempt.versions.get(key) == store.get(key).version)

  pure def forget(ready: int -> Attempt, i: int): int -> Attempt =
    ready.keys().exclude(Set(i)).mapBy(key => ready.get(key))

  pure def work(i: int): int = if (i == 1 or i == 4) 3 else 2

  pure def reservedItems(n: Node): int = n.running.size() + n.ready.keys().size() + n.draining.size()

  pure def reservedWork(n: Node): int =
    n.running.union(n.ready.keys()).fold(0, (sum, i) => sum + work(i)) +
    n.draining.fold(0, (sum, ticket) => sum + work(ticket._1))

  var node: Node

  action initWith(limit: int): bool = node' = {
    cursor: 0, prefix: emptyPrefix, durable: emptyPrefix, phase: Applying, limit: limit,
    epoch: 0, started: Set(), running: Set(), ready: Map(), draining: Set(),
  }

  action init: bool = {
    nondet limit = Set(11, 20).oneOf()
    initWith(limit)
  }

  def canDispatch(i: int): bool =
    node.phase == Applying and slots.contains(i) and node.cursor <= i and i < node.cursor + 5 and
    not(node.started.contains(i)) and reservedItems(node) < workerLimit and
    reservedWork(node) + work(i) <= workLimit

  action dispatch(i: int): bool = all {
    canDispatch(i),
    node' = { ...node, started: node.started.union(Set(i)), running: node.running.union(Set(i)) },
  }

  action cancel(i: int): bool = all {
    node.running.contains(i),
    node' = { ...node, running: node.running.exclude(Set(i)),
      draining: node.draining.union(Set((i, node.epoch))) },
  }

  action receive(i: int, epoch: int): bool = {
    val ticket = (i, epoch)
    if (epoch == node.epoch and node.running.contains(i)) {
      val ready = if (node.phase == Applying and i >= node.cursor)
        node.ready.put(i, speculate(i)) else node.ready
      node' = { ...node, running: node.running.exclude(Set(i)), ready: ready }
    } else if (node.draining.contains(ticket)) {
      node' = { ...node, draining: node.draining.exclude(Set(ticket)) }
    } else node' = node
  }

  def reusableAtHead: bool =
    if (node.ready.keys().contains(node.cursor))
      stillCurrent(node.ready.get(node.cursor), node.prefix.store)
    else false

  // Only the coordinator calls this action. It always has capacity for an inline attempt.
  action advanceWith(checkVersions: bool): bool = all {
    node.phase == Applying and node.cursor < order.length(),
    {
      val i = node.cursor
      val hasResult = node.ready.keys().contains(i)
      val attempt = if (hasResult) node.ready.get(i) else speculate(i)
      val reusable = hasResult and (not(checkVersions) or stillCurrent(attempt, node.prefix.store))
      val effect = if (reusable) attempt.effect else evaluate(i, node.prefix.store)
      val advanced = appendEffect(node.prefix, i, effect)
      if (advanced.gas > node.limit) node' = { ...node, phase: Rejected, ready: Map() }
      else node' = { ...node,
        cursor: i + 1, prefix: advanced, ready: forget(node.ready, i),
      }
    },
  }

  action advance: bool = advanceWith(true)

  action publish: bool = all {
    node.phase == Applying and node.cursor == order.length(),
    node' = { ...node, durable: node.prefix, phase: Published },
  }

  action crash: bool = all {
    node.epoch < 2,
    node' = { ...node,
      phase: if (node.phase == Published) Published else Applying,
      cursor: node.durable.receipts.length(), prefix: node.durable,
      epoch: node.epoch + 1, started: Set(), running: Set(), ready: Map(),
      draining: node.draining.union(node.running.map(i => (i, node.epoch))),
    },
  }

  action coordinatorStep: bool = any { advanceWith(false), publish }

  action step: bool = any {
    { nondet i = slots.oneOf() dispatch(i) },
    { nondet i = node.running.oneOf() receive(i, node.epoch) },
    { nondet i = node.running.oneOf() cancel(i) },
    { nondet ticket = node.draining.oneOf() receive(ticket._1, ticket._2) },
    coordinatorStep,
    crash,
    all { node.phase != Applying, node' = node },
  }

  val serialPrefix = node.prefix == reference(node.cursor)

  val atomicPublication = if (node.phase == Published)
    node.durable == reference(order.length()) and node.durable.gas <= node.limit
  else node.durable == emptyPrefix

  val deterministicLimit = node.prefix.gas <= node.limit and
    (node.phase != Rejected or reference(node.cursor + 1).gas > node.limit)

  val boundedWorkers = reservedItems(node) <= workerLimit and reservedWork(node) <= workLimit and
    node.running.intersect(node.ready.keys()).size() == 0 and
    node.running.union(node.ready.keys()).subseteq(node.started) and
    node.running.forall(i => not(node.draining.contains((i, node.epoch)))) and
    node.ready.keys().forall(i => i >= node.cursor)

  val published = node.phase == Published
  val rejected = node.phase == Rejected
  val staleAtHead = node.ready.keys().contains(node.cursor) and not(reusableAtHead)
  val drainingAfterRestart = node.draining.exists(ticket => ticket._2 < node.epoch)

  temporal eventuallyTerminal = coordinatorStep.weakFair(Set(node)) implies
    eventually(always(published or rejected))
}
