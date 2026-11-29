// Formal Quint + Veil 2.0 specification of the MoonBit 1.0 RC1 Perceus CLAM RC
// exit-free Lloop liveness & borrowed-value use-after-free / double-free bug.
//
// Real-world source evidence:
// - Compiler: moonc v1.0.0-rc1+3c0520448 (shared Perceus CLAM RC pass: native release,
//   native debug, and wasm1 backends).
// - Selune trigger: libs/mcp/cmd/server/http_stdio.mbt:535-583 (start_http) & 586-609.
// - Standalone reproducer & root-cause matrix:
//   /mnt/ai-scratch/moonbit-ffi-sprint/01-perceus-rc-bug/DESIGN.md
//
// Models BOTH:
// - `buggy_perceus`: borrow-by-liveness encoding without explicit borrow guards,
//   exit-free Lloop live_break = Set(), and GetField not keeping container live in
//   owned-use set (reproduces Modes 1, 1b, 2, and 3!).
// - `fixed_perceus`: explicit `borrowed` var-set guard on drop/drop-specialize
//   (Section 6.1) + exit-free Lloop borrowed seeding & GetField read-use invariant
//   (Section 6.2), while still legitimately reclaiming owned locals (zero leaks).

module perceus_loop_liveness_base {
  // Compiler fix switches (false/false/false = moonc v1.0.0-rc1 buggy pass;
  // true/true/true = proposed upstream fix).
  const USE_EXPLICIT_BORROW_GUARD: bool
  const SEED_EXIT_FREE_LOOPS: bool
  const TRACK_GETFIELD_READ_USE: bool

  // Heap object identifiers
  pure val OBJ_OPTS: int = 1      // ServerOpts struct (caller-owned, rc=1; owns HOST, REPOS)
  pure val OBJ_HOST: int = 2      // opts.host : String (dynamic heap string, rc=1)
  pure val OBJ_REPOS: int = 3     // opts.allow_repos : Array[String] (dynamic heap array, rc=1)
  pure val OBJ_PARAM_S: int = 4   // s : String (caller-owned param aliased by keep[0], rc=1)
  pure val OBJ_LOCAL: int = 5     // tmp : String (callee-owned local allocated in pre-loop, rc=1)
  pure val ALL_OBJS: Set[int] = Set(1, 2, 3, 4, 5)

  // CLAM SSA variable identifiers (1:1 with heap objects in this single-frame model)
  pure val V_OPTS: int = 1
  pure val V_HOST: int = 2        // borrowed immutable projection: opts->$0
  pure val V_REPOS: int = 3       // borrowed immutable projection: opts->$1
  pure val V_S: int = 4           // borrowed plain parameter: s
  pure val V_LOCAL: int = 5       // owned local binding: tmp

  // Borrowed variable set: borrowed params + immutable projections from borrowed roots
  pure val BORROWED_VARS: Set[int] = Set(1, 2, 3, 4)
  pure val LIVE_OUT_RETURN: Set[int] = BORROWED_VARS

  type Pattern =
    | PatUnset
    | PatMode1ExitFree       // serve(opts): read opts.host & opts.allow_repos before `while true { use(opts) }`
    | PatMode1bBranchToInf   // h = opts.host; if enterLoop { while true { use(opts) } } else { return }
    | PatMode2UnusedParam    // f(s, keep): read s before `while true { use(keep[0]) }` (s unused in loop)
    | PatMode3EntryDecref    // f(opts): opts used ONLY in immutable projections before `while true { noop }`
    | PatControlBounded      // serve(opts): bounded `while running { use(opts); running = false }`

  type Phase =
    | PhIdle
    | PhAtEntry
    | PhAtPreLoop
    | PhAtBranch
    | PhPreLoopDrops
    | PhInLoop
    | PhLoopIter
    | PhReturned
    | PhCallerDone

  type OpKind =
    | OpInit
    | OpSelectPattern
    | OpEntryPassClean
    | OpEntryBogusDecrefOpts
    | OpPreLoopGetFieldsAndAlloc
    | OpBranchTakeThen
    | OpBranchTakeElseReturn
    | OpEmitPreLoopDrops
    | OpLoopDerefBorrowed
    | OpLoopExitToReturn
    | OpLoopAbortUnwind
    | OpCallerDropOwned

  // =========================================================================
  // Pure CLAM Backward-Liveness & Drop-Insertion Pass
  // =========================================================================

  pure def loopHasExit(p: Pattern): bool =
    p == PatControlBounded

  // Variables syntactically referenced inside the Lloop body
  pure def bodyUses(p: Pattern): Set[int] =
    if (p == PatMode1ExitFree or p == PatMode1bBranchToInf or p == PatControlBounded) {
      Set(V_OPTS)
    } else {
      Set()
    }

  // Backward liveness propagated across Lbreak:
  // BUGGY: exit-free Lloop has no break edge -> live_break = Set()
  // FIXED: exit-free Lloop seeds BORROWED_VARS so borrowed bindings never starve
  pure def liveBreak(p: Pattern): Set[int] =
    if (loopHasExit(p)) {
      LIVE_OUT_RETURN
    } else if (SEED_EXIT_FREE_LOOPS) {
      BORROWED_VARS
    } else {
      Set()
    }

  // Least fixed point of Lloop header liveness: lfp(lambda X. bodyUses U liveBreak)
  pure def liveInLoop(p: Pattern): Set[int] =
    bodyUses(p).union(liveBreak(p))

  // Whether CLAM marks V_OPTS as read-used by GetField(opts, host/repos) in PreLoop
  pure def preLoopBaseUses(p: Pattern): Set[int] =
    if (p == PatMode3EntryDecref) {
      if (TRACK_GETFIELD_READ_USE) Set(V_OPTS) else Set()
    } else if (p == PatMode1ExitFree or p == PatMode1bBranchToInf or p == PatControlBounded) {
      Set(V_OPTS)
    } else {
      Set()
    }

  // Drop guard: should compiler emit decref(v) when v is not in liveAfter?
  pure def emitDropAllowed(v: int, liveAfter: Set[int]): bool =
    not(liveAfter.contains(v)) and
      (not(USE_EXPLICIT_BORROW_GUARD) or not(BORROWED_VARS.contains(v)))

  // Mode 3 bug check: compiler emits decref(V_OPTS) AT FUNCTION ENTRY before GetField!
  pure def bogusEntryDecrefOpts(p: Pattern): bool =
    p == PatMode3EntryDecref and
      emitDropAllowed(V_OPTS, preLoopBaseUses(p).union(liveInLoop(p)))

  // Variables active at the end of PreLoop (candidates for drop before entering loop)
  pure def preLoopCandidates(p: Pattern): Set[int] =
    if (p == PatMode1ExitFree or p == PatControlBounded or p == PatMode3EntryDecref) {
      Set(V_HOST, V_REPOS, V_LOCAL)
    } else if (p == PatMode1bBranchToInf) {
      Set(V_HOST, V_LOCAL)
    } else if (p == PatMode2UnusedParam) {
      Set(V_S, V_LOCAL)
    } else {
      Set()
    }

  // Exact set of decref(v) calls inserted on the edge entering Lloop
  pure def dropsBeforeLoop(p: Pattern): Set[int] =
    preLoopCandidates(p).filter(v => emitDropAllowed(v, liveInLoop(p)))

  // Exact set of decref(v) calls inserted on the normal-return branch (else of Mode 1b)
  pure def dropsBeforeReturn(p: Pattern): Set[int] =
    preLoopCandidates(p).filter(v => emitDropAllowed(v, LIVE_OUT_RETURN))

  // =========================================================================
  // Pure Runtime Heap Decref Helper (with transitive struct field drop)
  // =========================================================================

  type HeapEffect = {
    rc: int -> int,
    freed: Set[int],
    doubleFrees: int,
  }

  pure def decrefSingle(o: int, curRc: int -> int, curFreed: Set[int]): HeapEffect = {
    val c = curRc.get(o)
    if (c <= 0 or curFreed.contains(o)) {
      { rc: curRc, freed: curFreed, doubleFrees: 1 }
    } else if (c == 1) {
      { rc: curRc.set(o, 0), freed: curFreed.union(Set(o)), doubleFrees: 0 }
    } else {
      { rc: curRc.set(o, c - 1), freed: curFreed, doubleFrees: 0 }
    }
  }

  // Dropping ServerOpts (OBJ_OPTS) to rc=0 invokes moonbit_drop_object(opts),
  // which transitively decrefs its owned fields OBJ_HOST and OBJ_REPOS.
  pure def decrefObj(o: int, curRc: int -> int, curFreed: Set[int]): HeapEffect = {
    val e1 = decrefSingle(o, curRc, curFreed)
    if (o == OBJ_OPTS and e1.doubleFrees == 0 and e1.rc.get(OBJ_OPTS) == 0) {
      val e2 = decrefSingle(OBJ_HOST, e1.rc, e1.freed)
      val e3 = decrefSingle(OBJ_REPOS, e2.rc, e2.freed)
      {
        rc: e3.rc,
        freed: e3.freed,
        doubleFrees: e1.doubleFrees + e2.doubleFrees + e3.doubleFrees,
      }
    } else {
      e1
    }
  }

  pure def applyDecrefSet(objs: Set[int], curRc: int -> int, curFreed: Set[int]): HeapEffect =
    objs.fold(
      { rc: curRc, freed: curFreed, doubleFrees: 0 },
      (acc, o) => {
        val e = decrefObj(o, acc.rc, acc.freed)
        { rc: e.rc, freed: e.freed, doubleFrees: acc.doubleFrees + e.doubleFrees }
      }
    )

  pure def countDerefUafs(objs: Set[int], curRc: int -> int, curFreed: Set[int]): int =
    objs.fold(0, (acc, o) =>
      if (curRc.get(o) <= 0 or curFreed.contains(o)) acc + 1 else acc
    )

  // =========================================================================
  // State Variables
  // =========================================================================

  var pat: Pattern
  var phase: Phase
  var rc: int -> int
  var freed: Set[int]
  var uafCount: int
  var doubleFreeCount: int
  var borrowedDecrefCount: int
  var enteredLoop: bool
  var loopSteps: int
  var lastOp: OpKind

  action init: bool = all {
    pat' = PatUnset,
    phase' = PhIdle,
    rc' = Map(
      OBJ_OPTS -> 1,
      OBJ_HOST -> 1,
      OBJ_REPOS -> 1,
      OBJ_PARAM_S -> 1,
      OBJ_LOCAL -> 0,
    ),
    freed' = Set(),
    uafCount' = 0,
    doubleFreeCount' = 0,
    borrowedDecrefCount' = 0,
    enteredLoop' = false,
    loopSteps' = 0,
    lastOp' = OpInit,
  }

  // Step 1: Caller invokes callee with one of the 5 empirical compiler patterns
  action selectPattern(p: Pattern): bool = all {
    phase == PhIdle,
    p != PatUnset,
    pat' = p,
    phase' = PhAtEntry,
    rc' = rc,
    freed' = freed,
    uafCount' = uafCount,
    doubleFreeCount' = doubleFreeCount,
    borrowedDecrefCount' = borrowedDecrefCount,
    enteredLoop' = false,
    loopSteps' = 0,
    lastOp' = OpSelectPattern,
  }

  // Step 2: Function entry — Mode 3 emits bogus decref(opts) BEFORE GetField loads!
  action runFunctionEntry: bool = all {
    phase == PhAtEntry,
    if (bogusEntryDecrefOpts(pat)) {
      val eff = decrefObj(OBJ_OPTS, rc, freed)
      all {
        rc' = eff.rc,
        freed' = eff.freed,
        doubleFreeCount' = doubleFreeCount + eff.doubleFrees,
        borrowedDecrefCount' = borrowedDecrefCount + 1,
        lastOp' = OpEntryBogusDecrefOpts,
      }
    } else {
      all {
        rc' = rc,
        freed' = freed,
        doubleFreeCount' = doubleFreeCount,
        borrowedDecrefCount' = borrowedDecrefCount,
        lastOp' = OpEntryPassClean,
      }
    },
    pat' = pat,
    phase' = PhAtPreLoop,
    uafCount' = uafCount,
    enteredLoop' = enteredLoop,
    loopSteps' = loopSteps,
  }

  // Step 3: Pre-loop body — loads borrowed projections (GetField) / reads s, allocates owned local
  action runPreLoop: bool = {
    val readObjs =
      if (pat == PatMode1ExitFree or pat == PatControlBounded or pat == PatMode3EntryDecref) {
        Set(OBJ_OPTS, OBJ_HOST, OBJ_REPOS)
      } else if (pat == PatMode1bBranchToInf) {
        Set(OBJ_OPTS, OBJ_HOST)
      } else {
        Set(OBJ_PARAM_S)
      }
    val newUafs = countDerefUafs(readObjs, rc, freed)
    val nextPhase =
      if (pat == PatMode1bBranchToInf) PhAtBranch else PhPreLoopDrops
    all {
      phase == PhAtPreLoop,
      pat' = pat,
      phase' = nextPhase,
      // Callee allocates owned local `tmp` (rc = 1)
      rc' = rc.set(OBJ_LOCAL, 1),
      freed' = freed,
      uafCount' = uafCount + newUafs,
      doubleFreeCount' = doubleFreeCount,
      borrowedDecrefCount' = borrowedDecrefCount,
      enteredLoop' = enteredLoop,
      loopSteps' = loopSteps,
      lastOp' = OpPreLoopGetFieldsAndAlloc,
    }
  }

  // Step 3b (Mode 1b only): Branch to `then` (while true) vs `else` (return)
  action takeBranchThen: bool = all {
    phase == PhAtBranch,
    pat' = pat,
    phase' = PhPreLoopDrops,
    rc' = rc,
    freed' = freed,
    uafCount' = uafCount,
    doubleFreeCount' = doubleFreeCount,
    borrowedDecrefCount' = borrowedDecrefCount,
    enteredLoop' = true,
    loopSteps' = loopSteps,
    lastOp' = OpBranchTakeThen,
  }

  action takeBranchElseReturn: bool = {
    val drops = dropsBeforeReturn(pat)
    val eff = applyDecrefSet(drops, rc, freed)
    val badBorrowed = drops.intersect(BORROWED_VARS).size()
    all {
      phase == PhAtBranch,
      pat' = pat,
      phase' = PhReturned,
      rc' = eff.rc,
      freed' = eff.freed,
      uafCount' = uafCount,
      doubleFreeCount' = doubleFreeCount + eff.doubleFrees,
      borrowedDecrefCount' = borrowedDecrefCount + badBorrowed,
      enteredLoop' = false,
      loopSteps' = loopSteps,
      lastOp' = OpBranchTakeElseReturn,
    }
  }

  // Step 4: Execute compiler-inserted pre-loop drops right before entering Lloop
  action runPreLoopDrops: bool = {
    val drops = dropsBeforeLoop(pat)
    val eff = applyDecrefSet(drops, rc, freed)
    val badBorrowed = drops.intersect(BORROWED_VARS).size()
    all {
      phase == PhPreLoopDrops,
      pat' = pat,
      phase' = PhInLoop,
      rc' = eff.rc,
      freed' = eff.freed,
      uafCount' = uafCount,
      doubleFreeCount' = doubleFreeCount + eff.doubleFrees,
      borrowedDecrefCount' = borrowedDecrefCount + badBorrowed,
      enteredLoop' = true,
      loopSteps' = loopSteps,
      lastOp' = OpEmitPreLoopDrops,
    }
  }

  // Step 5: Execute one iteration inside Lloop — dereferences live borrowed data!
  action runLoopIteration: bool = {
    val loopReads =
      if (pat == PatMode1ExitFree or pat == PatControlBounded) {
        Set(OBJ_OPTS, OBJ_HOST, OBJ_REPOS)
      } else if (pat == PatMode1bBranchToInf) {
        Set(OBJ_OPTS, OBJ_HOST)
      } else if (pat == PatMode2UnusedParam) {
        // Loop reads keep[0], which aliases caller-owned OBJ_PARAM_S
        Set(OBJ_PARAM_S)
      } else {
        // Mode 3: loop body is noop; caller-owned opts was already UAF'd + double-freed before loop
        Set()
      }
    val newUafs = countDerefUafs(loopReads, rc, freed)
    all {
      phase == PhInLoop or phase == PhLoopIter,
      loopSteps < 2,
      pat' = pat,
      phase' = PhLoopIter,
      rc' = rc,
      freed' = freed,
      uafCount' = uafCount + newUafs,
      doubleFreeCount' = doubleFreeCount,
      borrowedDecrefCount' = borrowedDecrefCount,
      enteredLoop' = enteredLoop,
      loopSteps' = loopSteps + 1,
      lastOp' = OpLoopDerefBorrowed,
    }
  }

  // Step 6a: Bounded loop exits normally via break -> return
  action exitBoundedLoop: bool = all {
    phase == PhLoopIter,
    loopHasExit(pat),
    pat' = pat,
    phase' = PhReturned,
    rc' = rc,
    freed' = freed,
    uafCount' = uafCount,
    doubleFreeCount' = doubleFreeCount,
    borrowedDecrefCount' = borrowedDecrefCount,
    enteredLoop' = enteredLoop,
    loopSteps' = loopSteps,
    lastOp' = OpLoopExitToReturn,
  }

  // Step 6b: Exit-free loop terminates/unwinds back to caller (e.g., exception/signal/caller frame drop)
  // Models caller still owning opts & keep[0] and dropping them when caller scope ends.
  action unwindExitFreeToCaller: bool = all {
    phase == PhLoopIter,
    not(loopHasExit(pat)),
    loopSteps >= 1,
    pat' = pat,
    phase' = PhReturned,
    rc' = rc,
    freed' = freed,
    uafCount' = uafCount,
    doubleFreeCount' = doubleFreeCount,
    borrowedDecrefCount' = borrowedDecrefCount,
    enteredLoop' = enteredLoop,
    loopSteps' = loopSteps,
    lastOp' = OpLoopAbortUnwind,
  }

  // Step 7: Caller drops its owned arguments (opts -> transitively host & repos; and keep[0] == s)
  action callerCleanup: bool = {
    val e1 = decrefObj(OBJ_OPTS, rc, freed)
    val e2 = decrefObj(OBJ_PARAM_S, e1.rc, e1.freed)
    all {
      phase == PhReturned,
      pat' = pat,
      phase' = PhCallerDone,
      rc' = e2.rc,
      freed' = e2.freed,
      uafCount' = uafCount,
      doubleFreeCount' = doubleFreeCount + e1.doubleFrees + e2.doubleFrees,
      borrowedDecrefCount' = borrowedDecrefCount,
      enteredLoop' = enteredLoop,
      loopSteps' = loopSteps,
      lastOp' = OpCallerDropOwned,
    }
  }

  // Stutter at terminal state
  action doneStutter: bool = all {
    phase == PhCallerDone,
    pat' = pat,
    phase' = phase,
    rc' = rc,
    freed' = freed,
    uafCount' = uafCount,
    doubleFreeCount' = doubleFreeCount,
    borrowedDecrefCount' = borrowedDecrefCount,
    enteredLoop' = enteredLoop,
    loopSteps' = loopSteps,
    lastOp' = lastOp,
  }

  action step: bool = any {
    selectPattern(PatMode1ExitFree),
    selectPattern(PatMode1bBranchToInf),
    selectPattern(PatMode2UnusedParam),
    selectPattern(PatMode3EntryDecref),
    selectPattern(PatControlBounded),
    runFunctionEntry,
    runPreLoop,
    takeBranchThen,
    takeBranchElseReturn,
    runPreLoopDrops,
    runLoopIteration,
    exitBoundedLoop,
    unwindExitFreeToCaller,
    callerCleanup,
    doneStutter,
  }

  // =========================================================================
  // Safety Invariants
  // =========================================================================

  // No use-after-free on any heap object
  val inv_no_uaf: bool = uafCount == 0

  // No double-free on any heap object
  val inv_no_double_free: bool = doubleFreeCount == 0

  // Combined memory-safety invariant (primary UAF + double-free target)
  val inv_no_uaf_or_double_free: bool =
    uafCount == 0 and doubleFreeCount == 0

  // Per-mode targeted invariants (for capturing minimal counterexample per failure mode)
  val inv_no_mode1_uaf: bool =
    (pat == PatMode1ExitFree) implies (uafCount == 0)

  val inv_no_mode2_uaf: bool =
    (pat == PatMode2UnusedParam) implies (uafCount == 0)

  val inv_no_mode3_entry_uaf_df: bool =
    (pat == PatMode3EntryDecref) implies (uafCount == 0 and doubleFreeCount == 0)

  // No callee-emitted decref on any borrowed parameter or borrowed projection
  val inv_no_borrowed_decref: bool =
    borrowedDecrefCount == 0

  // Every borrowed object retains rc >= 1 throughout loop entry and iteration
  val inv_rc_positive_during_loop: bool =
    (phase == PhInLoop or phase == PhLoopIter) implies (
      rc.get(OBJ_OPTS) >= 1 and
      rc.get(OBJ_HOST) >= 1 and
      rc.get(OBJ_REPOS) >= 1 and
      rc.get(OBJ_PARAM_S) >= 1
    )

  // Non-vacuity: callee-owned local `tmp` is genuinely freed (zero leak) upon exit/loop entry
  val inv_no_owned_local_leak: bool =
    (phase == PhInLoop or phase == PhReturned or phase == PhCallerDone) implies (
      rc.get(OBJ_LOCAL) == 0 and freed.contains(OBJ_LOCAL)
    )

  // Full conjunction verified exhaustively on fixed_perceus
  val inv_all: bool =
    inv_no_uaf_or_double_free and
    inv_no_borrowed_decref and
    inv_rc_positive_during_loop and
    inv_no_owned_local_leak
}

// ===========================================================================
// Buggy MoonBit 1.0 RC1 Perceus CLAM RC pass (reproduces Modes 1, 1b, 2, 3)
// ===========================================================================
module buggy_perceus {
  import perceus_loop_liveness_base(
    USE_EXPLICIT_BORROW_GUARD = false,
    SEED_EXIT_FREE_LOOPS = false,
    TRACK_GETFIELD_READ_USE = false,
  ).*
}

// ===========================================================================
// Fixed Perceus CLAM RC pass (explicit borrow guard + exit-free loop seeding
// + GetField read-use invariant)
// ===========================================================================
module fixed_perceus {
  import perceus_loop_liveness_base(
    USE_EXPLICIT_BORROW_GUARD = true,
    SEED_EXIT_FREE_LOOPS = true,
    TRACK_GETFIELD_READ_USE = true,
  ).*
}
