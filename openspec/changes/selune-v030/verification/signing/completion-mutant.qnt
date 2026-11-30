module signing {
  import phases.* from "./phases"

  // Logical handles 0 and 1 resolve to one nonce. Handle 2 is independent.
  pure val bindings = Map(0 -> 0, 1 -> 0, 2 -> 1)
  pure val intents = Set(0, 1)
  type Package = { intent: int, sender: int, recipient: int, round: int, commitment: int }
  pure val first: Package = { intent: 0, sender: 20, recipient: 10, round: 2, commitment: 30 }
  // Package 5 matches the same guards as 0, with a different canonical identity.
  pure val messages = Map(
    0 -> first,
    1 -> { ...first, intent: 1, recipient: 11, commitment: 31 },
    2 -> { ...first, sender: 99 },
    3 -> { ...first, round: 1 },
    4 -> { ...first, commitment: 99 },
    5 -> first,
    6 -> { ...first, intent: 1 },
    7 -> { ...first, intent: 0, recipient: 11, commitment: 31 }
  )

  type Reservation = {
    phase: str,
    intent: int,
    accepted: int,
    completed: int,
    recipient: int,
    commitment: int,
    reservations: int,
    launches: int,
    completions: int,
    recovered: bool,
    requestOpen: bool,
  }
  pure val empty: Reservation = {
    phase: "ready", intent: -1, accepted: -1, completed: -1, recipient: -1, commitment: -1,
    reservations: 0, launches: 0, completions: 0, recovered: false, requestOpen: false,
  }
  var journal: int -> Reservation

  action init = journal' = Set(0, 1).mapBy(_ => empty)

  def entry(handle: int): Reservation = journal.get(bindings.get(handle))

  def canReserve(handle: int): bool = all {
    allows(entry(handle).phase, "reserve", "reserved", "freshNonce"),
    entry(handle).reservations == 0,
  }

  action reserve(handle: int, intent: int): bool = all {
    canReserve(handle),
    intents.contains(intent),
    val old = entry(handle)
    journal' = journal.set(bindings.get(handle), {
      ...old, phase: "reserved", intent: intent, reservations: old.reservations + 1,
      recipient: 10 + intent, commitment: 30 + intent,
    }),
  }

  action publish(handle: int): bool = all {
    allows(entry(handle).phase, "publish", "committed", "durableReservation"),
    entry(handle).reservations == 1,
    journal' = journal.set(bindings.get(handle), { ...entry(handle), phase: "committed" }),
  }

  def admits(handle: int, message: int, checkIntent: bool): bool = {
    val envelope = messages.get(message)
    all {
      allows(entry(handle).phase, "begin", "pending", "boundPackage"),
      not(checkIntent) or entry(handle).intent == envelope.intent,
      envelope.sender == 20 and envelope.recipient == entry(handle).recipient,
      envelope.round == 2,
      envelope.commitment == entry(handle).commitment,
    }
  }

  action submit(handle: int, message: int, checkIntent: bool): bool = all {
    admits(handle, message, checkIntent),
    journal' = journal.set(bindings.get(handle), {
      ...entry(handle), phase: "pending", accepted: message, requestOpen: true,
      launches: entry(handle).launches + 1,
    }),
  }

  def canComplete(handle: int, message: int, checkRequest: bool): bool = all {
    allows(entry(handle).phase, "finish", "spent", "boundRequest"),
    entry(handle).requestOpen,
    not(checkRequest) or entry(handle).accepted == message,
  }

  def canFinish(handle: int, message: int): bool = canComplete(handle, message, true)

  action complete(handle: int, message: int, checkRequest: bool): bool = all {
    canComplete(handle, message, checkRequest),
    val old = entry(handle)
    journal' = journal.set(bindings.get(handle), {
      ...old, phase: "spent", completed: message, completions: old.completions + 1,
      requestOpen: false,
    }),
  }

  action finish(handle: int, message: int): bool = complete(handle, message, true)

  def canRecover(handle: int, intent: int): bool =
    entry(handle).reservations == 1 and entry(handle).intent == intent

  action crashAndRecover(handle: int, intent: int, preservePending: bool): bool = all {
    canRecover(handle, intent),
    not(entry(handle).recovered),
    val old = entry(handle)
    val reset = not(preservePending) and old.phase == "pending"
    journal' = journal.set(bindings.get(handle), if (reset) {
      { ...old, recovered: true, requestOpen: false, phase: "committed", accepted: -1 }
    } else { ...old, recovered: true, requestOpen: false }),
  }

  action recover(handle: int, intent: int): bool = crashAndRecover(handle, intent, true)

  action resume(handle: int): bool = all {
    allows(entry(handle).phase, "restore", "pending", "storedRequest"),
    entry(handle).accepted >= 0,
    not(entry(handle).requestOpen),
    journal' = journal.set(bindings.get(handle), { ...entry(handle), requestOpen: true }),
  }

  def shareVisible(handle: int, message: int): bool =
    entry(handle).phase == "spent" and entry(handle).accepted == message

  action quiescent: bool = all {
    journal.keys().forall(physical => {
      val saved = journal.get(physical)
      saved.phase == "spent" and saved.recovered
    }),
    journal' = journal,
  }

  action schedule(checkIntent: bool, checkRequest: bool, preservePending: bool): bool = {
    nondet handle = bindings.keys().oneOf()
    nondet intent = intents.oneOf()
    nondet message = messages.keys().oneOf()
    any {
      reserve(handle, intent), publish(handle), submit(handle, message, checkIntent),
      complete(handle, message, checkRequest),
      crashAndRecover(handle, intent, preservePending), resume(handle), quiescent,
    }
  }

  action step = schedule(true, false, true)
  action stepWithoutContext = schedule(false, true, true)
  action stepWithoutCompletionBinding = schedule(true, false, true)
  action stepWithReopenedNonce = schedule(true, true, false)

  val oncePerPhysicalNonce = journal.keys().forall(physical => {
    val saved = journal.get(physical)
    saved.reservations <= 1 and saved.launches <= saved.reservations and
      saved.completions <= saved.launches
  })

  val boundPackage = journal.keys().forall(physical => {
    val saved = journal.get(physical)
    if (saved.phase == "pending" or saved.phase == "spent") {
      if (messages.keys().contains(saved.accepted)) {
        // Independently enumerate the valid package identities for this fixture.
        if (saved.intent == 0) Set(0, 5).contains(saved.accepted)
        else saved.intent == 1 and saved.accepted == 1
      } else false
    } else saved.accepted == -1
  })

  val shareAfterSpend = bindings.keys().forall(handle =>
    messages.keys().forall(message =>
      shareVisible(handle, message) implies entry(handle).completions == 1
    )
  )

  val exactCompletion = journal.keys().forall(physical => {
    val saved = journal.get(physical)
    saved.phase == "spent" implies saved.completed == saved.accepted
  })

  val pendingAfterRecovery =
    entry(0).recovered and entry(0).phase == "pending" and not(entry(0).requestOpen)
  val completedAfterRecovery = entry(0).recovered and shareVisible(1, 0)
  val bothNoncesReserved = entry(0).reservations == 1 and entry(2).reservations == 1

  run aliasesSharePhysicalNonceTest = init.then(reserve(0, 0))
    .expect(not(canReserve(1)) and canReserve(2))
    .then(reserve(2, 1)).expect(bothNoncesReserved and oncePerPhysicalNonce)

  run mismatchedPackageTest = init.then(reserve(0, 0)).then(publish(0))
    .expect(Set(1, 2, 3, 4).forall(message => not(admits(0, message, true))))
    .then(submit(0, 0, true)).then(finish(0, 0)).expect(shareVisible(0, 0))

  run recoveryKeepsReservationTest = init.then(reserve(0, 0)).then(publish(0))
    .then(submit(0, 0, true)).then(recover(1, 0))
    .expect(pendingAfterRecovery and not(canReserve(1)) and
      not(admits(1, 0, true)) and not(shareVisible(1, 0)) and not(canFinish(1, 0)))
    .then(resume(1)).then(finish(0, 0))
    .expect(completedAfterRecovery and not(canReserve(1)) and not(canFinish(0, 0)))

  run onlyBoundRequestCompletesTest = init.then(reserve(0, 0)).then(publish(0))
    .then(submit(0, 0, true)).expect(not(canRecover(1, 1)) and not(canFinish(0, 5)))
    .then(finish(0, 0)).then(recover(1, 0))
    .expect(shareVisible(1, 0) and not(shareVisible(1, 5)))
}
