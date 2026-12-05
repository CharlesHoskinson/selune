// Formal Quint specification of the SelûneCraft v3 lunar conduit network:
// bounded topology with a line, a branch, a cycle and dynamic cuts, source
// strength 8 with decay 1 per hop, and deterministic position-sorted per-tick
// update application.
//
// Authoritative requirements:
//   - SC3-C-004: Lunar conduit decay (settled strength of each conduit block is
//     the maximum of 0 and source strength (8) minus path length over all paths
//     from active sources; range 0..8; cut branches and cycles hold no stale
//     or excess strength).
//   - SC3-C-005: Deterministic conduit updates (when two or more conduit blocks
//     change in one tick, updates apply in canonical position-sorted order,
//     independent of arrival/insertion order).
//
// Scope:
//   - Covers: 10-node bounded topology (line 0..8 plus branch/cycle node 9
//     connected to 2 and 4), dynamic place/cut/source-on/source-off edits,
//     per-tick edit batching, canonical position-sorted application, bounded
//     propagation queue settling, exact max-over-paths oracle, reachability
//     witnesses, and all four VERIFICATION-PLAN.md defect mutants.
//   - Does NOT cover: 3D chunk coordinate hashing, actuator side effects
//     (SC3-C-013), or save/load serialization.

module selunecraft_lunar_conduit_core {

  // =========================================================================
  // Model Configuration Constant
  // =========================================================================

  // Mode selector for safe spec vs negative-control mutants:
  //   "safe"              - faithful SC3-C-004 + SC3-C-005 specification
  //   "no_decay"          - mutant: copies neighbour strength without -1 decay
  //   "settled_overshoot" - mutant: active source settles at strength 9 (> 8)
  //   "stale_after_cut"   - mutant: fails to clear prior non-source strengths on cut
  //   "insertion_order"   - mutant: applies queued tick edits in arrival order
  //   "merge_bug"         - mutant: EDIT_PLACE preserves prior isSource instead of whole-node replacement
  const MODE: str

  // =========================================================================
  // Constants & Bounded Topology (Line + Branch + Cycle + Cut)
  // =========================================================================

  pure val MAX_STRENGTH: int = 8

  pure val NODES: Set[int] = 0.to(9)
  pure val NODE_ORDER: List[int] = [0, 1, 2, 3, 4, 5, 6, 7, 8, 9]

  // Edit kinds aligned to MoonBit `src/survival/conduit.mbt:132-165` ascending rank order:
  //   None (CUT=1) < Wire (PLACE=2) < Switch(false) (SRC_OFF=3) < Source (SRC_ON=4)
  // Higher rank applies last and wins same-position conflicts:
  //   PLACE + CUT -> Wire; SRC_ON + SRC_OFF -> Source; CUT + SRC_ON -> Source.
  pure val EDIT_CUT: int = 1
  pure val EDIT_PLACE: int = 2
  pure val EDIT_SRC_OFF: int = 3
  pure val EDIT_SRC_ON: int = 4
  pure val EDIT_KINDS: Set[int] = Set(EDIT_CUT, EDIT_PLACE, EDIT_SRC_OFF, EDIT_SRC_ON)
  pure val EDIT_KIND_ORDER: List[int] = [EDIT_CUT, EDIT_PLACE, EDIT_SRC_OFF, EDIT_SRC_ON]

  // Undirected adjacency:
  //   Line:   0 - 1 - 2 - 3 - 4 - 5 - 6 - 7 - 8 (distance 0..8 from node 0)
  //   Branch / Cycle: node 9 adjacent to 2 and 4 (cycle 2-3-4-9-2; optional source at 9)
  pure def neighbors(n: int): Set[int] =
    if (n == 0) Set(1)
    else if (n == 1) Set(0, 2)
    else if (n == 2) Set(1, 3, 9)
    else if (n == 3) Set(2, 4)
    else if (n == 4) Set(3, 5, 9)
    else if (n == 5) Set(4, 6)
    else if (n == 6) Set(5, 7)
    else if (n == 7) Set(6, 8)
    else if (n == 8) Set(7)
    else if (n == 9) Set(2, 4)
    else Set()

  // =========================================================================
  // Types & Pure Mathematical Oracles
  // =========================================================================

  type Edit = {
    pos: int,
    kind: int
  }

  // Canonical (pos, kind)-sorted order (ascending node index 0..9, then ascending edit kind 1..4).
  // Completely determined by the multiset of edits in the batch, independent of arrival order,
  // including competing edits targeting the SAME position.
  pure def sortByPos(edits: List[Edit]): List[Edit] =
    NODE_ORDER.foldl([], (accP, p) =>
      EDIT_KIND_ORDER.foldl(accP, (accK, k) =>
        accK.concat(edits.select(e => e.pos == p and e.kind == k))
      )
    )

  pure def reverseEdits(edits: List[Edit]): List[Edit] =
    edits.foldl([], (acc, e) => [e].concat(acc))

  pure def orderForMode(mode: str, edits: List[Edit]): List[Edit] =
    if (mode == "insertion_order") edits else sortByPos(edits)

  pure def minNode(s: Set[int]): int =
    s.fold(10, (acc, n) => if (n < acc) n else acc)

  // One Bellman-Ford max-path relaxation step (source strength 8, decay 1 per hop).
  pure def relaxOnce(
    pr: int -> bool,
    sr: int -> bool,
    vals: int -> int
  ): int -> int =
    NODES.mapBy(n =>
      if (not(pr.get(n))) 0
      else if (sr.get(n)) MAX_STRENGTH
      else neighbors(n).fold(0, (acc, nb) =>
        if (pr.get(nb) and (vals.get(nb) - 1 > acc)) vals.get(nb) - 1 else acc
      )
    )

  // Exact specification oracle: max(0, 8 - path_length) over all paths from active
  // sources through present blocks. 8 relaxations suffice because paths > 8 contribute 0.
  pure def expectedStrengths(pr: int -> bool, sr: int -> bool): int -> int = {
    val base = NODES.mapBy(n => if (pr.get(n) and sr.get(n)) MAX_STRENGTH else 0)
    val r1 = relaxOnce(pr, sr, base)
    val r2 = relaxOnce(pr, sr, r1)
    val r3 = relaxOnce(pr, sr, r2)
    val r4 = relaxOnce(pr, sr, r3)
    val r5 = relaxOnce(pr, sr, r4)
    val r6 = relaxOnce(pr, sr, r5)
    val r7 = relaxOnce(pr, sr, r6)
    relaxOnce(pr, sr, r7)
  }

  // Whole-node replacement matching `src/survival/conduit.mbt:132-165,321-349`:
  //   EDIT_CUT (1)     -> None          (present = false, isSource = false)
  //   EDIT_PLACE (2)   -> Wire          (present = true,  isSource = false)
  //   EDIT_SRC_OFF (3) -> Switch(false) (present = true,  isSource = false)
  //   EDIT_SRC_ON (4)  -> Source(8)     (present = true,  isSource = true)
  pure def applyEditsPresent(pr: int -> bool, edits: List[Edit]): int -> bool =
    edits.foldl(pr, (acc, e) =>
      if (e.kind == EDIT_CUT) acc.set(e.pos, false)
      else acc.set(e.pos, true)
    )

  pure def applyEditsSource(mode: str, sr: int -> bool, edits: List[Edit]): int -> bool =
    if (mode == "merge_bug")
      edits.foldl(sr, (acc, e) =>
        if (e.kind == EDIT_SRC_ON) acc.set(e.pos, true)
        else if (e.kind == EDIT_CUT or e.kind == EDIT_SRC_OFF) acc.set(e.pos, false)
        else acc
      )
    else
      edits.foldl(sr, (acc, e) =>
        if (e.kind == EDIT_SRC_ON) acc.set(e.pos, true)
        else acc.set(e.pos, false)
      )

  // Independent declarative post-state oracle for whole-node replacement and
  // canonical rank precedence (`EDIT_CUT < EDIT_PLACE < EDIT_SRC_OFF < EDIT_SRC_ON`).
  // Operates directly on the raw unordered `batch` without calling `orderForMode`,
  // `applyEditsPresent`, or `applyEditsSource`: catches `EDIT_PLACE` preserving
  // `isSource`, `EDIT_CUT` leaving `present`, untouched-node drift, and rank swaps.
  pure def postStateMatchesWholeNodeSpec(
    prevPr: int -> bool,
    prevSr: int -> bool,
    nextPr: int -> bool,
    nextSr: int -> bool,
    batch: List[Edit]
  ): bool =
    NODES.forall(n => {
      val hasCut = batch.indices().exists(i => batch[i].pos == n and batch[i].kind == EDIT_CUT)
      val hasPlace = batch.indices().exists(i => batch[i].pos == n and batch[i].kind == EDIT_PLACE)
      val hasSrcOff = batch.indices().exists(i => batch[i].pos == n and batch[i].kind == EDIT_SRC_OFF)
      val hasSrcOn = batch.indices().exists(i => batch[i].pos == n and batch[i].kind == EDIT_SRC_ON)
      if (hasSrcOn)
        nextPr.get(n) and nextSr.get(n)
      else if (hasSrcOff)
        nextPr.get(n) and not(nextSr.get(n))
      else if (hasPlace)
        nextPr.get(n) and not(nextSr.get(n))
      else if (hasCut)
        not(nextPr.get(n)) and not(nextSr.get(n))
      else
        nextPr.get(n) == prevPr.get(n) and nextSr.get(n) == prevSr.get(n)
    })

  // =========================================================================
  // State Variables
  // =========================================================================

  var present: int -> bool
  var isSource: int -> bool
  // Independent twin state produced by feeding `reverseEdits(pendingEdits)`
  // through the exact same `orderForMode(MODE, ...)` scheduler on each tick.
  var revPresent: int -> bool
  var revSource: int -> bool
  var strength: int -> int
  var dirtyQueue: Set[int]
  var pendingEdits: List[Edit]
  var everCompetingBatch: bool
  var everCutSettledZero: bool
  // True iff every applied tick satisfied whole-node replacement on `isSource`
  // (in particular, `EDIT_PLACE` over an active source clears `isSource` to false).
  var wholeNodeReplaceOk: bool

  // Settled: the propagation queue is empty and no present neighbour can improve
  // any node's strength (when settled, strengths are stable).
  val isSettled: bool = dirtyQueue.size() == 0

  // =========================================================================
  // Initial State (Settled line + branch + cycle powered from source at 0)
  // =========================================================================

  pure val initPresent: int -> bool = NODES.mapBy(_ => true)
  pure val initSource: int -> bool = NODES.mapBy(n => n == 0)

  action init = all {
    present' = initPresent,
    isSource' = initSource,
    revPresent' = initPresent,
    revSource' = initSource,
    strength' = expectedStrengths(initPresent, initSource),
    dirtyQueue' = Set(),
    pendingEdits' = [],
    everCompetingBatch' = false,
    everCutSettledZero' = false,
    wholeNodeReplaceOk' = true,
  }

  // =========================================================================
  // Transitions
  // =========================================================================

  // Queue a conduit edit for the current tick (up to 3 edits per tick; competing
  // edits at the SAME position are explicitly allowed to test order independence).
  action enqueueEdit(pos: int, kind: int): bool = all {
    NODES.contains(pos),
    EDIT_KINDS.contains(kind),
    pendingEdits.length() < 3,
    pendingEdits' = pendingEdits.append({ pos: pos, kind: kind }),
    present' = present,
    isSource' = isSource,
    revPresent' = revPresent,
    revSource' = revSource,
    strength' = strength,
    dirtyQueue' = dirtyQueue,
    everCompetingBatch' = everCompetingBatch,
    everCutSettledZero' = everCutSettledZero,
    wholeNodeReplaceOk' = wholeNodeReplaceOk,
  }

  // Apply all queued edits for this tick and seed the propagation queue.
  // Simultaneously evaluates the reversed arrival order through the same scheduler.
  action applyTick: bool = {
    val ordered = orderForMode(MODE, pendingEdits)
    val revOrdered = orderForMode(MODE, reverseEdits(pendingEdits))
    val nextPresent = applyEditsPresent(present, ordered)
    val nextSource = applyEditsSource(MODE, isSource, ordered)
    val nextRevPresent = applyEditsPresent(revPresent, revOrdered)
    val nextRevSource = applyEditsSource(MODE, revSource, revOrdered)
    val srcStrength =
      if (MODE == "settled_overshoot") MAX_STRENGTH + 1
      else MAX_STRENGTH
    val nextStrength =
      if (MODE == "stale_after_cut")
        NODES.mapBy(n =>
          if (not(nextPresent.get(n))) 0
          else if (nextSource.get(n)) MAX_STRENGTH
          else strength.get(n)
        )
      else
        NODES.mapBy(n =>
          if (nextPresent.get(n) and nextSource.get(n)) srcStrength
          else 0
        )
    val activeSources = NODES.filter(n => nextPresent.get(n) and nextSource.get(n))
    all {
      pendingEdits.length() > 0,
      present' = nextPresent,
      isSource' = nextSource,
      revPresent' = nextRevPresent,
      revSource' = nextRevSource,
      strength' = nextStrength,
      dirtyQueue' = activeSources,
      pendingEdits' = [],
      everCompetingBatch' = (everCompetingBatch or (pendingEdits.length() >= 2)),
      everCutSettledZero' = (
        everCutSettledZero or
        (activeSources.size() == 0 and
         NODES.exists(n => not(nextPresent.get(n))) and
         NODES.exists(n => nextPresent.get(n) and nextStrength.get(n) == 0))
      ),
      wholeNodeReplaceOk' = (
        wholeNodeReplaceOk and
        postStateMatchesWholeNodeSpec(present, isSource, nextPresent, nextSource, pendingEdits)
      ),
    }
  }

  // Propagate conduit strength from the minimum-position node in dirtyQueue.
  action settleStep: bool = {
    val u = minNode(dirtyQueue)
    val su = strength.get(u)
    val propVal =
      if (MODE == "no_decay") su
      else if (su > 0) su - 1
      else 0
    val improved = neighbors(u).filter(v =>
      present.get(v) and not(isSource.get(v)) and propVal > strength.get(v)
    )
    val nextStrength = NODES.mapBy(n =>
      if (improved.contains(n)) propVal else strength.get(n)
    )
    val nextDirty = dirtyQueue.exclude(Set(u)).union(improved)
    val cutZeroNow =
      nextDirty.size() == 0 and
      NODES.exists(n => not(present.get(n))) and
      NODES.exists(n => present.get(n) and not(isSource.get(n)) and nextStrength.get(n) == 0)
    all {
      dirtyQueue.size() > 0,
      present' = present,
      isSource' = isSource,
      revPresent' = revPresent,
      revSource' = revSource,
      strength' = nextStrength,
      dirtyQueue' = nextDirty,
      pendingEdits' = pendingEdits,
      everCompetingBatch' = everCompetingBatch,
      everCutSettledZero' = (everCutSettledZero or cutZeroNow),
      wholeNodeReplaceOk' = wholeNodeReplaceOk,
    }
  }

  action step = any {
    {
      nondet p = NODES.oneOf()
      nondet k = EDIT_KINDS.oneOf()
      enqueueEdit(p, k)
    },
    applyTick,
    settleStep,
  }

  // =========================================================================
  // Safety Invariants (Parameter-Free Boolean State Predicates)
  // Order fixed in VERIFICATION-PLAN.md:
  //   inv_range, inv_max_over_paths, inv_schedule_independent, inv_all
  // =========================================================================

  // SC3-C-004 (range): Every conduit strength lies in 0..8.
  val inv_range: bool =
    NODES.forall(n => strength.get(n) >= 0 and strength.get(n) <= MAX_STRENGTH)

  // SC3-C-004 (exact decay): Whenever settled (empty update queue), every block
  // holds exactly max(0, 8 - shortest_path_length) over all paths from active sources.
  val inv_max_over_paths: bool =
    isSettled implies NODES.forall(n =>
      strength.get(n) == expectedStrengths(present, isSource).get(n)
    )

  // SC3-C-005 (determinism): Genuine arrival-order commutativity (no `sortByPos`
  // restatement or `prevPresent`/`prevSource` ghost): applying every tick batch in
  // forward arrival order vs reversed arrival order MUST produce identical topology
  // and identical settled equilibrium strengths.
  val inv_schedule_independent: bool =
    present == revPresent and
    isSource == revSource and
    expectedStrengths(present, isSource) == expectedStrengths(revPresent, revSource)

  // SC3-C-004 / whole-node replacement: applying `EDIT_PLACE` (Wire) over an
  // active source clears `isSource` to false rather than merging prior source state.
  val inv_whole_node_replace: bool =
    wholeNodeReplaceOk

  // Conjunction of all four safety invariants.
  val inv_all: bool =
    inv_range and inv_max_over_paths and inv_schedule_independent and inv_whole_node_replace

  // =========================================================================
  // Non-Vacuity Reachability Witnesses
  // =========================================================================

  val wit_nonzero_path: bool =
    isSettled and NODES.exists(n => present.get(n) and not(isSource.get(n)) and strength.get(n) > 0)

  val wit_competing_changes: bool =
    everCompetingBatch and inv_schedule_independent
}

// ===========================================================================
// Main Safe Specification Module (default --main for this file)
// ===========================================================================

module selunecraft_lunar_conduit {
  import selunecraft_lunar_conduit_core(MODE = "safe").*

  // Deterministic single settle step (or stutter if already settled).
  action settleAll: bool =
    if (dirtyQueue.size() > 0) settleStep
    else all {
      present' = present,
      isSource' = isSource,
      revPresent' = revPresent,
      revSource' = revSource,
      strength' = strength,
      dirtyQueue' = dirtyQueue,
      pendingEdits' = pendingEdits,
      everCompetingBatch' = everCompetingBatch,
      everCutSettledZero' = everCutSettledZero,
      wholeNodeReplaceOk' = wholeNodeReplaceOk,
    }

  // Witness run: exercises line decay (8..0), stronger branch join from source 9,
  // cycle 2-3-4-9-2, cut clearing downstream to 0, and competing same-position edits
  // arriving in non-canonical order resolving to the exact canonical resulting strengths.
  run witnessLineBranchCycleCutAndOrderTest =
    init
      // Initial line+cycle from source 0: 0->8, 1->7, 2->6, 3->5, 9->5, 4->4, 5->3, 6->2, 7->1, 8->0
      .expect(
        inv_all and
        wit_nonzero_path and
        strength.get(0) == 8 and
        strength.get(2) == 6 and
        strength.get(4) == 4 and
        strength.get(8) == 0 and
        strength.get(9) == 5
      )
      // Two competing changes in one tick in reverse position order (pos 9 then pos 1):
      // turn on source at 9 and cut conduit at 1!
      .then(enqueueEdit(9, EDIT_SRC_ON))
      .then(enqueueEdit(1, EDIT_CUT))
      .then(applyTick)
      .then(settleAll).then(settleAll).then(settleAll).then(settleAll)
      .then(settleAll).then(settleAll).then(settleAll).then(settleAll)
      .then(settleAll).then(settleAll)
      .expect(
        inv_all and
        isSettled and
        wit_competing_changes and
        // Node 1 is cut -> 0; source 9 powers 2 & 4 at 7, 3 at 6, 5 at 6, 6 at 5, 7 at 4, 8 at 3
        strength.get(0) == 8 and
        strength.get(1) == 0 and
        strength.get(9) == 8 and
        strength.get(4) == 7 and
        strength.get(2) == 7 and
        strength.get(3) == 6 and
        strength.get(8) == 3
      )
      // Cut source 9 and node 1 stays cut -> nodes 2..9 must all settle to 0 (no stale cycle!)
      .then(enqueueEdit(9, EDIT_SRC_OFF))
      .then(applyTick)
      .then(settleAll).then(settleAll)
      .expect(
        inv_all and
        isSettled and
        strength.get(0) == 8 and
        strength.get(2) == 0 and
        strength.get(3) == 0 and
        strength.get(4) == 0 and
        strength.get(9) == 0
      )
      // Same-position competing edits in non-canonical arrival order:
      // 1) EDIT_PLACE (2) then EDIT_CUT (1) at pos 1 -> CUT < PLACE so Wire wins (`present=true`)
      // 2) EDIT_SRC_ON (4) then EDIT_SRC_OFF (3) at pos 2 -> SRC_OFF < SRC_ON so Source wins (`strength=8`)
      .then(enqueueEdit(1, EDIT_PLACE))
      .then(enqueueEdit(1, EDIT_CUT))
      .then(applyTick)
      .then(settleAll).then(settleAll).then(settleAll).then(settleAll)
      .then(settleAll).then(settleAll).then(settleAll).then(settleAll)
      .then(settleAll).then(settleAll)
      .expect(
        inv_all and
        isSettled and
        present.get(1) == true and
        isSource.get(1) == false and
        strength.get(1) == 7
      )
      .then(enqueueEdit(2, EDIT_SRC_ON))
      .then(enqueueEdit(2, EDIT_SRC_OFF))
      .then(applyTick)
      .then(settleAll).then(settleAll).then(settleAll).then(settleAll)
      .then(settleAll).then(settleAll).then(settleAll).then(settleAll)
      .then(settleAll).then(settleAll)
      .expect(
        inv_all and
        isSettled and
        present.get(2) == true and
        isSource.get(2) == true and
        strength.get(2) == 8 and
        strength.get(3) == 7
      )

  // Whole-node replacement witness (RC3-M4 / RC3-M7):
  // 1) Replacing active source at pos 0 with Wire (EDIT_PLACE) clears power to 0.
  // 2) CUT + SRC_OFF at pos 5 resolves to Switch(false) (present=true, isSource=false).
  run witnessWholeNodeReplacementTest =
    init
      .expect(inv_all and isSettled and isSource.get(0) == true and strength.get(0) == 8 and strength.get(1) == 7)
      .then(enqueueEdit(0, EDIT_PLACE))
      .then(applyTick)
      .then(settleAll)
      .expect(
        inv_all and
        isSettled and
        present.get(0) == true and
        isSource.get(0) == false and
        strength.get(0) == 0 and
        strength.get(1) == 0 and
        strength.get(2) == 0
      )
      .then(enqueueEdit(5, EDIT_SRC_OFF))
      .then(enqueueEdit(5, EDIT_CUT))
      .then(applyTick)
      .then(settleAll)
      .expect(
        inv_all and
        isSettled and
        present.get(5) == true and
        isSource.get(5) == false and
        strength.get(5) == 0
      )
}

// ===========================================================================
// Negative-Control Mutants (Exact Kill Sets from VERIFICATION-PLAN.md)
// ===========================================================================

// Mutant 1: no-decay copy
// Exact kill set: {inv_max_over_paths, inv_all}
module selunecraft_lunar_conduit_mut_no_decay {
  import selunecraft_lunar_conduit_core(MODE = "no_decay").*

  run killNoDecayTest =
    init
      .then(enqueueEdit(8, EDIT_PLACE))
      .then(applyTick)
      .then(settleStep).then(settleStep).then(settleStep).then(settleStep)
      .then(settleStep).then(settleStep).then(settleStep).then(settleStep)
      .then(settleStep).then(settleStep)
      .expect(
        isSettled and
        inv_range and
        not(inv_max_over_paths) and
        inv_schedule_independent and
        not(inv_all) and
        strength.get(1) == 8
      )
}

// Mutant 2: settled overshoot above 8
// Exact kill set: {inv_range, inv_max_over_paths, inv_all}
module selunecraft_lunar_conduit_mut_settled_overshoot {
  import selunecraft_lunar_conduit_core(MODE = "settled_overshoot").*

  run killSettledOvershootTest =
    init
      .then(enqueueEdit(1, EDIT_CUT))
      .then(applyTick)
      .then(settleStep)
      .expect(
        isSettled and
        not(inv_range) and
        not(inv_max_over_paths) and
        inv_schedule_independent and
        not(inv_all) and
        strength.get(0) == 9
      )
}

// Mutant 3: stale-after-cut
// Exact kill set: {inv_max_over_paths, inv_all}
module selunecraft_lunar_conduit_mut_stale_after_cut {
  import selunecraft_lunar_conduit_core(MODE = "stale_after_cut").*

  run killStaleAfterCutTest =
    init
      .then(enqueueEdit(1, EDIT_CUT))
      .then(applyTick)
      .then(settleStep)
      .expect(
        isSettled and
        inv_range and
        not(inv_max_over_paths) and
        inv_schedule_independent and
        not(inv_all) and
        strength.get(2) == 6
      )
}

// Mutant 4: insertion-order application
// Exact kill set: {inv_schedule_independent, inv_whole_node_replace, inv_all}
// Killed via REAL same-position competing edits causing observably different
// resulting strength (node 1 settles to 0 instead of canonical 8) and violating
// canonical rank precedence.
module selunecraft_lunar_conduit_mut_insertion_order {
  import selunecraft_lunar_conduit_core(MODE = "insertion_order").*

  run killInsertionOrderTest =
    init
      .then(enqueueEdit(1, EDIT_SRC_ON))
      .then(enqueueEdit(1, EDIT_CUT))
      .then(applyTick)
      .then(settleStep)
      .expect(
        isSettled and
        inv_range and
        inv_max_over_paths and
        strength.get(1) == 0 and
        not(inv_schedule_independent) and
        not(inv_whole_node_replace) and
        not(inv_all)
      )
}

// Mutant 5: merge-semantics EDIT_PLACE (preserves prior isSource over an active source)
// Exact kill set: {inv_whole_node_replace, inv_all}
module selunecraft_lunar_conduit_mut_merge_bug {
  import selunecraft_lunar_conduit_core(MODE = "merge_bug").*

  run killMergeBugTest =
    init
      .then(enqueueEdit(1, EDIT_CUT))
      .then(enqueueEdit(0, EDIT_PLACE))
      .then(applyTick)
      .then(settleStep)
      .expect(
        isSettled and
        inv_range and
        inv_max_over_paths and
        inv_schedule_independent and
        isSource.get(0) == true and
        strength.get(0) == 8 and
        not(inv_whole_node_replace) and
        not(inv_all)
      )
}
