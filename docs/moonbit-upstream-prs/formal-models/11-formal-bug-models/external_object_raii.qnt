// Formal Quint + Veil 2.0 specification of MoonBit 1.0 RC1 external-object RAII
// runtime bugs and RFC FFI-03 fixes:
//
// 1. Unaligned trailing finalizer pointer in `moonbit_make_external_object`
//    (`~/.moon/lib/runtime/runtime.c:1553-1562`, line 1558):
//    `(uint8_t*)result + payload_size` causes unaligned store/load UB (`SIGBUS`)
//    whenever `payload_size % 8 != 0`.
// 2. Unguarded `moonbit_decref(NULL)` dereference (`~/.moon/lib/runtime/runtime.c:595-597`):
//    `Moonbit_object_header(NULL)->rc` segfaults when fallible FFI returns `NULL`
//    for an optional external handle (`OwnedPtr[T]?`).
// 3. Eager Perceus last-use parent drop UAF & drop-ordering violation on unpinned
//    `EXTERNAL` child handles (`03-extern-ptr-raii/DESIGN.md` Sections 1.2, 3.3, 3.4, 4.1-4.3).
//
// Models BOTH:
// - `buggy_external_obj`: unaligned `payload_size`, unguarded `decref(NULL)`, unpinned
//   child `Stmt`, non-idempotent / unguarded parent close.
// - `fixed_external_obj`: `align_up(payload_size, 8)`, null-guarded decref, idempotent
//   `.close()`, `Busy`-guarded parent close, and traced `EXTERNAL_PINNED` parent slot
//   enforcing `dbRc >= active_children + owner_refs` and strict child-before-parent drop.

module external_object_raii_base {
  // Fix switches (false = current MoonBit 1.0 RC1 runtime + unpinned EXTERNAL;
  // true = RFC FFI-03 hardened runtime & OwnedPtr[T] with #pin)
  const FIX_ALIGNMENT: bool
  const FIX_NULL_DECREF: bool
  const FIX_PARENT_PINNING: bool
  const FIX_IDEMPOTENT_CLOSE: bool

  pure val ALIGN: int = 8
  pure val PAYLOAD_SIZES: Set[int] = Set(1, 4, 8, 12, 16, 20, 24)
  pure val STMTS: Set[int] = Set(1, 2)

  type StmtState =
    | StmtUnused
    | StmtOpen      // raw C sqlite3_stmt* is live; Perceus box live
    | StmtClosed    // explicit .close() disarmed raw ptr; Perceus box still reachable
    | StmtFreed     // Perceus RC reached 0 and finalizer ran

  type DbState =
    | DbNone
    | DbOpen
    | DbClosed
    | DbFreed

  type OpKind =
    | OpInit
    | OpAllocExternalObj
    | OpFallibleOpenNullDrop
    | OpOpenDb
    | OpPrepareStmt
    | OpStmtStep
    | OpOwnerDropDbBinding
    | OpDbExplicitClose
    | OpStmtExplicitClose
    | OpStmtGcFinalize
    | OpDoneStutter

  pure def alignUp8(sz: int): int =
    ((sz + ALIGN - 1) / ALIGN) * ALIGN

  pure def finalizerOffset(sz: int): int =
    if (FIX_ALIGNMENT) alignUp8(sz) else sz

  // =========================================================================
  // State Variables
  // =========================================================================

  // Allocation & alignment tracking
  var allocCount: int
  var lastPayloadSize: int
  var lastFinalizerOffset: int
  var unalignedAccessCount: int

  // Null-return decref tracking
  var nullDropAttempts: int
  var nullDecrefCrashCount: int

  // Parent Db lifecycle & Perceus RC state
  var dbState: DbState
  var dbRawAlive: bool
  var dbOwnerRefs: int          // 1 while MoonBit caller holds `db` binding, 0 after last static use
  var dbRc: int                 // Actual Perceus RC of Db external object
  var dbLiveStmts: int          // Active pinned child counter (for Busy check)
  var dbFinalizeCount: int      // Number of times C sqlite3_close ran
  var dbFinalizedAt: int        // Monotonic drop sequence timestamp (0 if not yet finalized)

  // Child Stmt lifecycle & pinning state (up to 2 concurrent statements)
  var stmtState: int -> StmtState
  var stmtRawAlive: int -> bool
  var stmtPinsDb: int -> bool
  var stmtFinalizeCount: int -> int
  var stmtFinalizedAt: int -> int

  // Safety fault counters & drop ordering clock
  var seq: int
  var parentUafCount: int
  var doubleFinalizeCount: int
  var lastOp: OpKind

  val openStmtCount: int =
    STMTS.filter(s => stmtState.get(s) == StmtOpen).size()

  action init: bool = all {
    allocCount' = 0,
    lastPayloadSize' = 0,
    lastFinalizerOffset' = 0,
    unalignedAccessCount' = 0,
    nullDropAttempts' = 0,
    nullDecrefCrashCount' = 0,
    dbState' = DbNone,
    dbRawAlive' = false,
    dbOwnerRefs' = 0,
    dbRc' = 0,
    dbLiveStmts' = 0,
    dbFinalizeCount' = 0,
    dbFinalizedAt' = 0,
    stmtState' = Map(1 -> StmtUnused, 2 -> StmtUnused),
    stmtRawAlive' = Map(1 -> false, 2 -> false),
    stmtPinsDb' = Map(1 -> false, 2 -> false),
    stmtFinalizeCount' = Map(1 -> 0, 2 -> 0),
    stmtFinalizedAt' = Map(1 -> 0, 2 -> 0),
    seq' = 1,
    parentUafCount' = 0,
    doubleFinalizeCount' = 0,
    lastOp' = OpInit,
  }

  // Action 1: Allocate external object with arbitrary payload_size (tests runtime.c:1558 alignment)
  action allocExternalObj(sz: int): bool = {
    val off = finalizerOffset(sz)
    val badAlign = if (off % ALIGN != 0) 1 else 0
    all {
      allocCount < 2,
      PAYLOAD_SIZES.contains(sz),
      allocCount' = allocCount + 1,
      lastPayloadSize' = sz,
      lastFinalizerOffset' = off,
      unalignedAccessCount' = unalignedAccessCount + badAlign,
      nullDropAttempts' = nullDropAttempts,
      nullDecrefCrashCount' = nullDecrefCrashCount,
      dbState' = dbState,
      dbRawAlive' = dbRawAlive,
      dbOwnerRefs' = dbOwnerRefs,
      dbRc' = dbRc,
      dbLiveStmts' = dbLiveStmts,
      dbFinalizeCount' = dbFinalizeCount,
      dbFinalizedAt' = dbFinalizedAt,
      stmtState' = stmtState,
      stmtRawAlive' = stmtRawAlive,
      stmtPinsDb' = stmtPinsDb,
      stmtFinalizeCount' = stmtFinalizeCount,
      stmtFinalizedAt' = stmtFinalizedAt,
      seq' = seq,
      parentUafCount' = parentUafCount,
      doubleFinalizeCount' = doubleFinalizeCount,
      lastOp' = OpAllocExternalObj,
    }
  }

  // Action 2: Fallible FFI returns NULL (`None` in null-niche `OwnedPtr[T]?`), then scope drops it
  // Tests runtime.c:595 `moonbit_decref(NULL)` crash vs null-guarded drop.
  action fallibleOpenReturnsNullAndDrops: bool = {
    val crashed = if (FIX_NULL_DECREF) 0 else 1
    all {
      nullDropAttempts < 1,
      allocCount' = allocCount,
      lastPayloadSize' = lastPayloadSize,
      lastFinalizerOffset' = lastFinalizerOffset,
      unalignedAccessCount' = unalignedAccessCount,
      nullDropAttempts' = nullDropAttempts + 1,
      nullDecrefCrashCount' = nullDecrefCrashCount + crashed,
      dbState' = dbState,
      dbRawAlive' = dbRawAlive,
      dbOwnerRefs' = dbOwnerRefs,
      dbRc' = dbRc,
      dbLiveStmts' = dbLiveStmts,
      dbFinalizeCount' = dbFinalizeCount,
      dbFinalizedAt' = dbFinalizedAt,
      stmtState' = stmtState,
      stmtRawAlive' = stmtRawAlive,
      stmtPinsDb' = stmtPinsDb,
      stmtFinalizeCount' = stmtFinalizeCount,
      stmtFinalizedAt' = stmtFinalizedAt,
      seq' = seq,
      parentUafCount' = parentUafCount,
      doubleFinalizeCount' = doubleFinalizeCount,
      lastOp' = OpFallibleOpenNullDrop,
    }
  }

  // Action 3: Open parent `Db` external handle (payload = 24 bytes = 3 words)
  action openDb: bool = {
    val off = finalizerOffset(24)
    val badAlign = if (off % ALIGN != 0) 1 else 0
    all {
      dbState == DbNone,
      allocCount' = allocCount,
      lastPayloadSize' = 24,
      lastFinalizerOffset' = off,
      unalignedAccessCount' = unalignedAccessCount + badAlign,
      nullDropAttempts' = nullDropAttempts,
      nullDecrefCrashCount' = nullDecrefCrashCount,
      dbState' = DbOpen,
      dbRawAlive' = true,
      dbOwnerRefs' = 1,
      dbRc' = 1,
      dbLiveStmts' = 0,
      dbFinalizeCount' = 0,
      dbFinalizedAt' = 0,
      stmtState' = stmtState,
      stmtRawAlive' = stmtRawAlive,
      stmtPinsDb' = stmtPinsDb,
      stmtFinalizeCount' = stmtFinalizeCount,
      stmtFinalizedAt' = stmtFinalizedAt,
      seq' = seq,
      parentUafCount' = parentUafCount,
      doubleFinalizeCount' = doubleFinalizeCount,
      lastOp' = OpOpenDb,
    }
  }

  // Action 4: Prepare child `Stmt` from live `Db`
  // With FIX_PARENT_PINNING: increments `dbRc` and `dbLiveStmts`, storing traced `parent` slot.
  // Without FIX_PARENT_PINNING: `dbRc` is NOT incremented -> eager last-use drop frees `Db`!
  action prepareStmt(s: int): bool = all {
    STMTS.contains(s),
    dbState == DbOpen,
    dbOwnerRefs >= 1,
    dbRawAlive,
    stmtState.get(s) == StmtUnused,
    allocCount' = allocCount,
    lastPayloadSize' = lastPayloadSize,
    lastFinalizerOffset' = lastFinalizerOffset,
    unalignedAccessCount' = unalignedAccessCount,
    nullDropAttempts' = nullDropAttempts,
    nullDecrefCrashCount' = nullDecrefCrashCount,
    dbState' = dbState,
    dbRawAlive' = dbRawAlive,
    dbOwnerRefs' = dbOwnerRefs,
    dbRc' = if (FIX_PARENT_PINNING) dbRc + 1 else dbRc,
    dbLiveStmts' = if (FIX_PARENT_PINNING) dbLiveStmts + 1 else dbLiveStmts,
    dbFinalizeCount' = dbFinalizeCount,
    dbFinalizedAt' = dbFinalizedAt,
    stmtState' = stmtState.set(s, StmtOpen),
    stmtRawAlive' = stmtRawAlive.set(s, true),
    stmtPinsDb' = stmtPinsDb.set(s, FIX_PARENT_PINNING),
    stmtFinalizeCount' = stmtFinalizeCount,
    stmtFinalizedAt' = stmtFinalizedAt,
    seq' = seq,
    parentUafCount' = parentUafCount,
    doubleFinalizeCount' = doubleFinalizeCount,
    lastOp' = OpPrepareStmt,
  }

  // Action 5: Execute `stmt.step()` on an open child statement.
  // Requires parent C `sqlite3*` (`dbRawAlive`) to still be live; otherwise UAF!
  action stmtStep(s: int): bool = {
    val uaf = if (not(dbRawAlive)) 1 else 0
    all {
      STMTS.contains(s),
      stmtState.get(s) == StmtOpen,
      stmtRawAlive.get(s),
      allocCount' = allocCount,
      lastPayloadSize' = lastPayloadSize,
      lastFinalizerOffset' = lastFinalizerOffset,
      unalignedAccessCount' = unalignedAccessCount,
      nullDropAttempts' = nullDropAttempts,
      nullDecrefCrashCount' = nullDecrefCrashCount,
      dbState' = dbState,
      dbRawAlive' = dbRawAlive,
      dbOwnerRefs' = dbOwnerRefs,
      dbRc' = dbRc,
      dbLiveStmts' = dbLiveStmts,
      dbFinalizeCount' = dbFinalizeCount,
      dbFinalizedAt' = dbFinalizedAt,
      stmtState' = stmtState,
      stmtRawAlive' = stmtRawAlive,
      stmtPinsDb' = stmtPinsDb,
      stmtFinalizeCount' = stmtFinalizeCount,
      stmtFinalizedAt' = stmtFinalizedAt,
      seq' = seq,
      parentUafCount' = parentUafCount + uaf,
      doubleFinalizeCount' = doubleFinalizeCount,
      lastOp' = OpStmtStep,
    }
  }

  // Action 6: Eager Perceus last-use drop of caller's `db` binding!
  // Fires immediately after `db.prepare(...)`, BEFORE `stmt.step()`!
  action ownerDropDbBinding: bool = {
    val nextRc = dbRc - 1
    val hitsZero = nextRc == 0
    val shouldRunFinalizer = hitsZero and (dbRawAlive or not(FIX_IDEMPOTENT_CLOSE))
    val doubleFin = if (shouldRunFinalizer and not(dbRawAlive)) 1 else 0
    all {
      dbOwnerRefs == 1,
      dbRc >= 1,
      allocCount' = allocCount,
      lastPayloadSize' = lastPayloadSize,
      lastFinalizerOffset' = lastFinalizerOffset,
      unalignedAccessCount' = unalignedAccessCount,
      nullDropAttempts' = nullDropAttempts,
      nullDecrefCrashCount' = nullDecrefCrashCount,
      dbState' = if (hitsZero) DbFreed else dbState,
      dbRawAlive' = if (shouldRunFinalizer) false else dbRawAlive,
      dbOwnerRefs' = 0,
      dbRc' = nextRc,
      dbLiveStmts' = dbLiveStmts,
      dbFinalizeCount' = if (shouldRunFinalizer) dbFinalizeCount + 1 else dbFinalizeCount,
      dbFinalizedAt' = if (shouldRunFinalizer and dbFinalizedAt == 0) seq else dbFinalizedAt,
      stmtState' = stmtState,
      stmtRawAlive' = stmtRawAlive,
      stmtPinsDb' = stmtPinsDb,
      stmtFinalizeCount' = stmtFinalizeCount,
      stmtFinalizedAt' = stmtFinalizedAt,
      seq' = if (shouldRunFinalizer) seq + 1 else seq,
      parentUafCount' = parentUafCount,
      doubleFinalizeCount' = doubleFinalizeCount + doubleFin,
      lastOp' = OpOwnerDropDbBinding,
    }
  }

  // Action 7: Explicit `db.close()` while owner holds `db` binding.
  // Fixed: Busy-checked (`dbLiveStmts == 0`) & idempotent (no-op if already closed).
  // Buggy: unguarded close frees `db` even with live stmts, or double-closes!
  action dbExplicitClose: bool = {
    val busyRefused = FIX_PARENT_PINNING and dbLiveStmts > 0
    val alreadyClosedNoOp = FIX_IDEMPOTENT_CLOSE and not(dbRawAlive)
    val runsClose = not(busyRefused) and not(alreadyClosedNoOp)
    val doubleFin = if (runsClose and not(dbRawAlive)) 1 else 0
    all {
      dbOwnerRefs == 1,
      dbState == DbOpen or dbState == DbClosed,
      // Bound repeated no-op closes so explicit state space stays crisp
      if (alreadyClosedNoOp) dbFinalizeCount <= 1 else true,
      allocCount' = allocCount,
      lastPayloadSize' = lastPayloadSize,
      lastFinalizerOffset' = lastFinalizerOffset,
      unalignedAccessCount' = unalignedAccessCount,
      nullDropAttempts' = nullDropAttempts,
      nullDecrefCrashCount' = nullDecrefCrashCount,
      dbState' = if (runsClose) DbClosed else dbState,
      dbRawAlive' = if (runsClose) false else dbRawAlive,
      dbOwnerRefs' = dbOwnerRefs,
      dbRc' = dbRc,
      dbLiveStmts' = dbLiveStmts,
      dbFinalizeCount' = if (runsClose) dbFinalizeCount + 1 else dbFinalizeCount,
      dbFinalizedAt' = if (runsClose and dbFinalizedAt == 0) seq else dbFinalizedAt,
      stmtState' = stmtState,
      stmtRawAlive' = stmtRawAlive,
      stmtPinsDb' = stmtPinsDb,
      stmtFinalizeCount' = stmtFinalizeCount,
      stmtFinalizedAt' = stmtFinalizedAt,
      seq' = if (runsClose) seq + 1 else seq,
      parentUafCount' = parentUafCount,
      doubleFinalizeCount' = doubleFinalizeCount + doubleFin,
      lastOp' = OpDbExplicitClose,
    }
  }

  // Action 8: Explicit `stmt.close()` — disarms raw ptr, runs `sqlite3_finalize` ONCE,
  // then strictly AFTER finalizer releases parent pin (`decref(parent)`).
  action stmtExplicitClose(s: int): bool = {
    val isOpen = stmtState.get(s) == StmtOpen
    val wasAlive = stmtRawAlive.get(s)
    val wasPinned = stmtPinsDb.get(s)
    val alreadyClosedNoOp = FIX_IDEMPOTENT_CLOSE and not(wasAlive)
    val runsStmtFin = not(alreadyClosedNoOp)
    val stmtDoubleFin = if (runsStmtFin and not(wasAlive)) 1 else 0
    val seqAfterStmt = if (runsStmtFin) seq + 1 else seq
    // Release parent pin strictly AFTER stmt finalizer
    val nextDbRc = if (wasPinned) dbRc - 1 else dbRc
    val nextDbLive = if (wasPinned) dbLiveStmts - 1 else dbLiveStmts
    val dbHitsZero = wasPinned and nextDbRc == 0
    val runsDbFin = dbHitsZero and (dbRawAlive or not(FIX_IDEMPOTENT_CLOSE))
    val dbDoubleFin = if (runsDbFin and not(dbRawAlive)) 1 else 0
    val seqFinal = if (runsDbFin) seqAfterStmt + 1 else seqAfterStmt
    all {
      STMTS.contains(s),
      isOpen or stmtState.get(s) == StmtClosed,
      allocCount' = allocCount,
      lastPayloadSize' = lastPayloadSize,
      lastFinalizerOffset' = lastFinalizerOffset,
      unalignedAccessCount' = unalignedAccessCount,
      nullDropAttempts' = nullDropAttempts,
      nullDecrefCrashCount' = nullDecrefCrashCount,
      dbState' = if (dbHitsZero) DbFreed else dbState,
      dbRawAlive' = if (runsDbFin) false else dbRawAlive,
      dbOwnerRefs' = dbOwnerRefs,
      dbRc' = nextDbRc,
      dbLiveStmts' = nextDbLive,
      dbFinalizeCount' = if (runsDbFin) dbFinalizeCount + 1 else dbFinalizeCount,
      dbFinalizedAt' = if (runsDbFin and dbFinalizedAt == 0) seqAfterStmt else dbFinalizedAt,
      stmtState' = stmtState.set(s, StmtClosed),
      stmtRawAlive' = if (runsStmtFin) stmtRawAlive.set(s, false) else stmtRawAlive,
      stmtPinsDb' = stmtPinsDb.set(s, false),
      stmtFinalizeCount' =
        if (runsStmtFin) stmtFinalizeCount.set(s, stmtFinalizeCount.get(s) + 1)
        else stmtFinalizeCount,
      stmtFinalizedAt' =
        if (runsStmtFin and stmtFinalizedAt.get(s) == 0) stmtFinalizedAt.set(s, seq)
        else stmtFinalizedAt,
      seq' = seqFinal,
      parentUafCount' = parentUafCount,
      doubleFinalizeCount' = doubleFinalizeCount + stmtDoubleFin + dbDoubleFin,
      lastOp' = OpStmtExplicitClose,
    }
  }

  // Action 9: Perceus GC drops child `Stmt` when its RC reaches 0.
  // If already explicitly closed (ptr == NULL) and FIX_IDEMPOTENT_CLOSE, becomes no-op!
  // Otherwise runs `sqlite3_finalize(stmt)` at `seq`, THEN decrefs pinned `parent` at `seq + 1`.
  action stmtGcFinalize(s: int): bool = {
    val st = stmtState.get(s)
    val wasAlive = stmtRawAlive.get(s)
    val wasPinned = stmtPinsDb.get(s)
    val runsStmtFin = wasAlive or not(FIX_IDEMPOTENT_CLOSE)
    val stmtDoubleFin = if (runsStmtFin and not(wasAlive)) 1 else 0
    val seqAfterStmt = if (runsStmtFin) seq + 1 else seq
    val nextDbRc = if (wasPinned) dbRc - 1 else dbRc
    val nextDbLive = if (wasPinned) dbLiveStmts - 1 else dbLiveStmts
    val dbHitsZero = wasPinned and nextDbRc == 0
    val runsDbFin = dbHitsZero and (dbRawAlive or not(FIX_IDEMPOTENT_CLOSE))
    val dbDoubleFin = if (runsDbFin and not(dbRawAlive)) 1 else 0
    val seqFinal = if (runsDbFin) seqAfterStmt + 1 else seqAfterStmt
    all {
      STMTS.contains(s),
      st == StmtOpen or st == StmtClosed,
      allocCount' = allocCount,
      lastPayloadSize' = lastPayloadSize,
      lastFinalizerOffset' = lastFinalizerOffset,
      unalignedAccessCount' = unalignedAccessCount,
      nullDropAttempts' = nullDropAttempts,
      nullDecrefCrashCount' = nullDecrefCrashCount,
      dbState' = if (dbHitsZero) DbFreed else dbState,
      dbRawAlive' = if (runsDbFin) false else dbRawAlive,
      dbOwnerRefs' = dbOwnerRefs,
      dbRc' = nextDbRc,
      dbLiveStmts' = nextDbLive,
      dbFinalizeCount' = if (runsDbFin) dbFinalizeCount + 1 else dbFinalizeCount,
      dbFinalizedAt' = if (runsDbFin and dbFinalizedAt == 0) seqAfterStmt else dbFinalizedAt,
      stmtState' = stmtState.set(s, StmtFreed),
      stmtRawAlive' = if (runsStmtFin) stmtRawAlive.set(s, false) else stmtRawAlive,
      stmtPinsDb' = stmtPinsDb.set(s, false),
      stmtFinalizeCount' =
        if (runsStmtFin) stmtFinalizeCount.set(s, stmtFinalizeCount.get(s) + 1)
        else stmtFinalizeCount,
      stmtFinalizedAt' =
        if (runsStmtFin and stmtFinalizedAt.get(s) == 0) stmtFinalizedAt.set(s, seq)
        else stmtFinalizedAt,
      seq' = seqFinal,
      parentUafCount' = parentUafCount,
      doubleFinalizeCount' = doubleFinalizeCount + stmtDoubleFin + dbDoubleFin,
      lastOp' = OpStmtGcFinalize,
    }
  }

  action stutter: bool = all {
    allocCount' = allocCount,
    lastPayloadSize' = lastPayloadSize,
    lastFinalizerOffset' = lastFinalizerOffset,
    unalignedAccessCount' = unalignedAccessCount,
    nullDropAttempts' = nullDropAttempts,
    nullDecrefCrashCount' = nullDecrefCrashCount,
    dbState' = dbState,
    dbRawAlive' = dbRawAlive,
    dbOwnerRefs' = dbOwnerRefs,
    dbRc' = dbRc,
    dbLiveStmts' = dbLiveStmts,
    dbFinalizeCount' = dbFinalizeCount,
    dbFinalizedAt' = dbFinalizedAt,
    stmtState' = stmtState,
    stmtRawAlive' = stmtRawAlive,
    stmtPinsDb' = stmtPinsDb,
    stmtFinalizeCount' = stmtFinalizeCount,
    stmtFinalizedAt' = stmtFinalizedAt,
    seq' = seq,
    parentUafCount' = parentUafCount,
    doubleFinalizeCount' = doubleFinalizeCount,
    lastOp' = OpDoneStutter,
  }

  action step: bool = any {
    nondet sz = PAYLOAD_SIZES.oneOf()
    allocExternalObj(sz),
    fallibleOpenReturnsNullAndDrops,
    openDb,
    nondet s = STMTS.oneOf()
    prepareStmt(s),
    nondet s = STMTS.oneOf()
    stmtStep(s),
    ownerDropDbBinding,
    dbExplicitClose,
    nondet s = STMTS.oneOf()
    stmtExplicitClose(s),
    nondet s = STMTS.oneOf()
    stmtGcFinalize(s),
    stutter,
  }

  // =========================================================================
  // Safety Invariants
  // =========================================================================

  // 1. Trailing finalizer slot is always 8-byte aligned (fixes runtime.c:1558)
  val inv_finalizer_aligned: bool =
    unalignedAccessCount == 0 and (lastFinalizerOffset % ALIGN == 0)

  // 2. Null-niche optional handle drop never dereferences NULL (fixes runtime.c:595)
  val inv_no_null_decref: bool =
    nullDecrefCrashCount == 0

  // 3. No child Stmt ever steps against a closed/freed parent Db
  val inv_no_parent_uaf: bool =
    parentUafCount == 0

  // 4. Every C destructor runs at most once (idempotent .close() + no-op GC finalizer)
  val inv_no_double_finalize: bool =
    doubleFinalizeCount == 0 and
    dbFinalizeCount <= 1 and
    STMTS.forall(s => stmtFinalizeCount.get(s) <= 1)

  // 5. Traced parent RC always covers active children + owner refs (`parent.rc >= active_children + owner_refs`)
  val inv_parent_rc_covers_children: bool =
    (dbState == DbOpen or dbState == DbClosed) implies
      (dbRc >= openStmtCount + dbOwnerRefs)

  // 6. Strict child-before-parent drop ordering: parent Db never finalizes while any child Stmt is open,
  //    and every finalized child Stmt finalized strictly BEFORE Db (`StmtDrop.seq < DbDrop.seq`).
  val inv_strict_child_before_parent: bool =
    (dbFinalizedAt > 0) implies (
      openStmtCount == 0 and
      STMTS.forall(s =>
        (stmtFinalizedAt.get(s) > 0) implies (stmtFinalizedAt.get(s) < dbFinalizedAt)
      )
    )

  // Combined safety invariant
  val inv_all: bool =
    inv_finalizer_aligned and
    inv_no_null_decref and
    inv_no_parent_uaf and
    inv_no_double_finalize and
    inv_parent_rc_covers_children and
    inv_strict_child_before_parent
}

// ===========================================================================
// Buggy MoonBit 1.0 RC1 external-object runtime + unpinned EXTERNAL handles
// ===========================================================================
module buggy_external_obj {
  import external_object_raii_base(
    FIX_ALIGNMENT = false,
    FIX_NULL_DECREF = false,
    FIX_PARENT_PINNING = false,
    FIX_IDEMPOTENT_CLOSE = false,
  ).*
}

// ===========================================================================
// Fixed RFC FFI-03 runtime + OwnedPtr[T] with alignment, null-guard,
// idempotent .close(), and traced EXTERNAL_PINNED parent pinning
// ===========================================================================
module fixed_external_obj {
  import external_object_raii_base(
    FIX_ALIGNMENT = true,
    FIX_NULL_DECREF = true,
    FIX_PARENT_PINNING = true,
    FIX_IDEMPOTENT_CLOSE = true,
  ).*
}
