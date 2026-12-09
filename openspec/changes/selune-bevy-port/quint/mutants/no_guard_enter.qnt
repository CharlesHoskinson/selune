// Hearth phase 1: schedule ordering and state-transition semantics.
// Models HRT-029 (system order), HRT-030 (system set order), HRT-031 (chain),
// HRT-046 (exit, transition, enter order), HRT-047 (same-state guard) and
// HRT-048 (set re-enters the same state) of openspec/changes/selune-bevy-port.
// Source: Bevy v0.20.1 crates/bevy_ecs/src/schedule/config.rs:377,
// crates/bevy_state/src/state/transitions.rs:225-230, 250, 267 and
// crates/bevy_state/src/state/resources.rs:198-232.
// Not covered: run conditions, apply-deferred points, multi-threaded executors,
// sub-states and computed states. Bounded model only; no Lean binding yet.
module hearth_phase1_no_guard_enter {
  // ---------- schedule part ----------
  // Systems 0..3. Set S1 = {0, 1}, set S2 = {2, 3}, S1 ordered before S2.
  pure val SYSTEMS = Set(0, 1, 2, 3)
  pure val S1 = Set(0, 1)
  pure val S2 = Set(2, 3)

  // Explicit system edges: 0 before 1 (a chain inside S1).
  pure def before(a: int, b: int): bool =
    (a == 0 and b == 1) or (S1.contains(a) and S2.contains(b))

  var ran: List[int]

  pure def done(l: List[int]): Set[int] = l.foldl(Set(), (s, x) => s.union(Set(x)))

  // A system is ready when every system ordered before it has finished.
  pure def ready(l: List[int], s: int): bool =
    not(done(l).contains(s)) and SYSTEMS.forall(a => before(a, s) implies done(l).contains(a))

  // ---------- state part ----------
  type StateName = A | B
  type Pending = Unchanged | Pend(StateName) | PendIfDifferent(StateName)
  type Phase = Exit(StateName) | Trans(StateName) | Enter(StateName)

  var current: StateName
  var nextState: Pending
  var log: List[Phase]

  action init = all {
    ran' = List(),
    current' = A,
    nextState' = Unchanged,
    log' = List(),
  }

  action runSystem = nondet s = SYSTEMS.oneOf()
    all {
      ready(ran, s),
      ran' = ran.append(s),
      current' = current, nextState' = nextState, log' = log,
    }

  action request = nondet t = Set(A, B).oneOf()
    nondet same = Set(true, false).oneOf()
    all {
      log.length() < 6,
      nextState' = if (same) Pend(t) else PendIfDifferent(t),
      ran' = ran, current' = current, log' = log,
    }

  // StateTransition: exit schedules, then transition schedules, then enter schedules.
  pure def phases(src: StateName, dst: StateName, allowSame: bool): List[Phase] =
    if (src == dst and not(allowSame)) List(Trans(dst), Enter(dst))
    else List(Exit(src), Trans(dst), Enter(dst))

  action applyTransition = all {
    nextState != Unchanged,
    match nextState {
      | Pend(t) => all { log' = log.concat(phases(current, t, true)), current' = t }
      | PendIfDifferent(t) => all { log' = log.concat(phases(current, t, false)), current' = t }
      | Unchanged => all { log' = log, current' = current }
    },
    nextState' = Unchanged,
    ran' = ran,
  }

  action step = any { runSystem, request, applyTransition }

  // ---------- invariants ----------
  pure def idx(l: List[int], s: int): int =
    l.indices().fold(-1, (acc, i) => if (l[i] == s) i else acc)

  // HRT-029 and HRT-031: an ordered pair never runs out of order.
  val inv_system_order = SYSTEMS.forall(a => SYSTEMS.forall(b =>
    (before(a, b) and done(ran).contains(b)) implies (done(ran).contains(a) and idx(ran, a) < idx(ran, b))))

  // HRT-030: no member of S2 runs before every member of S1 has run.
  val inv_set_order = S2.forall(b => done(ran).contains(b) implies S1.forall(a => done(ran).contains(a) and idx(ran, a) < idx(ran, b)))

  // HRT-046: every Enter entry is directly preceded by a Trans entry, and every Exit entry is directly followed by one.
  val inv_transition_order = log.indices().forall(i => match log[i] {
    | Enter(_) => i >= 1 and (match log[i - 1] { | Trans(_) => true | _ => false })
    | Exit(_) => i + 1 < log.length() and (match log[i + 1] { | Trans(_) => true | _ => false })
    | Trans(_) => true
  })

  // HRT-047: a Trans entry without a preceding Exit is a same-state transition (guarded).
  val inv_same_state_guard = log.indices().forall(i => match log[i] {
    | Trans(t) => (i == 0 or (match log[i - 1] { | Exit(_) => false | _ => true })) implies
        (i + 1 >= log.length() or (match log[i + 1] { | Enter(_) => false | _ => true }))
    | _ => true
  })

  val inv_all = inv_system_order and inv_set_order and inv_transition_order and inv_same_state_guard

  // Reachability witness: all four systems ran and a same-state re-entry happened.
  val wit_reentered = not(ran.length() == 4 and log.indices().exists(i => i >= 2 and (match log[i] {
    | Enter(t) => (match log[i - 2] { | Exit(f) => f == t | _ => false })
    | _ => false
  })))
}
