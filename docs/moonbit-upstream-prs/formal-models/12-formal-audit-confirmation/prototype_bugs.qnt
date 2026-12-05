// Formal Quint + Veil 2.0 confirmation model for ALL FOUR Prototype Bugs
// discovered by Critic Audit Seats 1 & 2 across our FFI sprint
// (Owner directive: "same behavior for all bugs we discover"):
//
//   1. 08 — Signed 32-bit `offset + len` overflow (`08-sys-net-stdio/proto/tcp.mbt:80`):
//      Buggy `offset + len > cap` wraps negative in 32-bit signed int -> admits
//      invalid slice into C `recv`. Fixed `0 <= offset <= cap && 0 <= len <= cap - offset`
//      never overflows and makes zero OOB C calls.
//
//   2. 09 — SQLite `column_value` without active `ROW` / bounds (`stmt.mbt:159`)
//      & transaction retry re-entering side effects (`db.mbt:301`):
//      Buggy calls C `sqlite3_column_*` without `HasRow` / valid index, and
//      retries `body(self)` on `BUSY` in body/commit (`bodyCalls > 1`).
//      Fixed enforces `state == StmtHasRow && 0 <= idx < colCount` and
//      `bodyCalls <= 1` (retrying only `BEGIN`, never re-entering body).
//
//   3. 06 — `Command::status()` mutating reusable caps (`sys_process.mbt:709`)
//      & unbounded control-pipe/drain timeout (`sys_process_stub.c:693, 420`):
//      Buggy permanently zeroes `stdout_max_bytes`/`stderr_max_bytes` on the
//      reusable `Command` and blocks/drains past `deadline`.
//      Fixed keeps `configAfter == configBefore` and enforces one unified deadline
//      across both control-pipe wait and output drain.
//
//   4. 02 — Scoped `frame->magic` UAF (`02-cstr-marshaling/proto/cstr_stub.c:386, 405`):
//      Buggy `mbt_cstr_resolve_ptr` reads `frame->magic` from a freed heap frame.
//      Fixed owned `CString` exposes immutable `Bytes` with no retired-frame lookup,
//      making retired-frame dereference unreachable.
//
// Uses disjoint-union subsystem selection (`SysNone -> {Sys08, Sys09, Sys06, Sys02} -> SysNone`)
// so Veil 2.0 exhaustively explores ALL four subsystems in a compact state space.

module prototype_bugs_base {
  const FIX_08_SLICE_OVERFLOW: bool
  const FIX_09_SQLITE_SAFETY: bool
  const FIX_06_PROCESS_SAFETY: bool
  const FIX_02_OWNED_CSTRING: bool

  type Subsys =
    | SysNone
    | Sys08Net
    | Sys09Sqlite
    | Sys06Process
    | Sys02Cstr

  // --- 08 Net slice cases ---
  type NetSliceCase =
    | NetValidMid         // cap=64, offset=0, len=16 -> valid
    | NetValidEdge        // cap=64, offset=48, len=16 -> valid exact edge
    | NetOobSimple        // cap=64, offset=32, len=40 -> invalid
    | NetWrapNearMax      // cap=64, offset=2147483640, len=16 -> i32 wrap = -2147483640 <= 64!
    | NetWrapHalfMax      // cap=1024, offset=1073741824, len=1073741824 -> i32 wrap = -2147483648 <= 1024!

  // --- 09 SQLite phases ---
  type StmtPhase =
    | StmtReady
    | StmtHasRow
    | StmtDone
    | StmtFinalized

  type TxnPhase =
    | TxnIdle
    | TxnBeginBusy
    | TxnInBody
    | TxnInCommit
    | TxnDoneOk
    | TxnDoneErr

  // --- 06 Process phases ---
  type ProcPhase =
    | ProcIdle
    | ProcCtrlPipe
    | ProcDraining
    | ProcTimedOut
    | ProcExited

  // --- 02 Scoped frame vs Owned CString ---
  type FramePhase =
    | FrameIdle
    | FrameLive
    | FrameFreed

  pure val NET_CASES: Set[NetSliceCase] = Set(
    NetValidMid, NetValidEdge, NetOobSimple, NetWrapNearMax, NetWrapHalfMax,
  )
  pure val COL_INDICES: Set[int] = Set(-1, 0, 1, 2)
  pure val COL_COUNT: int = 2
  pure val INITIAL_CAP: int = 4096
  pure val PROC_DEADLINE: int = 3

  // Exact signed 32-bit two's-complement wrap-around
  pure def wrapI32(x: int): int =
    if (x >= 2147483648) x - 4294967296 else x

  pure def netCap(c: NetSliceCase): int =
    if (c == NetWrapHalfMax) 1024 else 64

  pure def netOff(c: NetSliceCase): int =
    if (c == NetValidMid) 0
    else if (c == NetValidEdge) 48
    else if (c == NetOobSimple) 32
    else if (c == NetWrapNearMax) 2147483640
    else 1073741824

  pure def netLen(c: NetSliceCase): int =
    if (c == NetValidMid) 16
    else if (c == NetValidEdge) 16
    else if (c == NetOobSimple) 40
    else if (c == NetWrapNearMax) 16
    else 1073741824

  pure def netMathValid(c: NetSliceCase): bool = {
    val cap = netCap(c)
    val off = netOff(c)
    val len = netLen(c)
    off >= 0 and len >= 0 and (off + len <= cap)
  }

  // State variables
  var activeSys: Subsys

  // 08 Net
  var netOobRecvCalled: bool

  // 09 SQLite
  var stmtPhase: StmtPhase
  var sqlInvalidColCall: bool
  var txnPhase: TxnPhase
  var txnBeginAttempts: int
  var txnBodyCalls: int

  // 06 Process
  var cfgStdoutCap: int
  var cfgStderrCap: int
  var procPhase: ProcPhase
  var procClock: int
  var procBlockedPastDeadline: bool

  // 02 CString frame
  var framePhase: FramePhase
  var cstrRetiredFrameRead: bool

  // Non-vacuity reachability witnesses (one per fixed subsystem)
  var wit08Ok: bool
  var wit09Ok: bool
  var wit06Ok: bool
  var wit02Ok: bool

  action init: bool = all {
    activeSys' = SysNone,
    netOobRecvCalled' = false,
    stmtPhase' = StmtReady,
    sqlInvalidColCall' = false,
    txnPhase' = TxnIdle,
    txnBeginAttempts' = 0,
    txnBodyCalls' = 0,
    cfgStdoutCap' = INITIAL_CAP,
    cfgStderrCap' = INITIAL_CAP,
    procPhase' = ProcIdle,
    procClock' = 0,
    procBlockedPastDeadline' = false,
    framePhase' = FrameIdle,
    cstrRetiredFrameRead' = false,
    wit08Ok' = false,
    wit09Ok' = false,
    wit06Ok' = false,
    wit02Ok' = false,
  }

  // Select a subsystem from SysNone (resets local per-subsystem state cleanly)
  action selectSubsys(s: Subsys): bool = all {
    activeSys == SysNone,
    s != SysNone,
    activeSys' = s,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = StmtReady,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = TxnIdle,
    txnBeginAttempts' = 0,
    txnBodyCalls' = 0,
    cfgStdoutCap' = INITIAL_CAP,
    cfgStderrCap' = INITIAL_CAP,
    procPhase' = ProcIdle,
    procClock' = 0,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = FrameIdle,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  action returnToSelect: bool = all {
    activeSys != SysNone,
    activeSys' = SysNone,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = StmtReady,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = TxnIdle,
    txnBeginAttempts' = 0,
    txnBodyCalls' = 0,
    cfgStdoutCap' = INITIAL_CAP,
    cfgStderrCap' = INITIAL_CAP,
    procPhase' = ProcIdle,
    procClock' = 0,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = FrameIdle,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  // =========================================================================
  // SUBSYSTEM 08: Signed 32-bit `offset + len` overflow (`tcp.mbt:80`)
  // =========================================================================
  action step08ReadInto(c: NetSliceCase): bool = {
    val cap = netCap(c)
    val off = netOff(c)
    val len = netLen(c)
    val admitted =
      if (FIX_08_SLICE_OVERFLOW)
        (0 <= off and off <= cap and 0 <= len and len <= cap - off)
      else
        not(off < 0 or len < 0 or wrapI32(off + len) > cap)
    val oob = admitted and not(netMathValid(c))
    all {
      activeSys == Sys08Net,
      activeSys' = Sys08Net,
      netOobRecvCalled' = (netOobRecvCalled or oob),
      stmtPhase' = stmtPhase,
      sqlInvalidColCall' = sqlInvalidColCall,
      txnPhase' = txnPhase,
      txnBeginAttempts' = txnBeginAttempts,
      txnBodyCalls' = txnBodyCalls,
      cfgStdoutCap' = cfgStdoutCap,
      cfgStderrCap' = cfgStderrCap,
      procPhase' = procPhase,
      procClock' = procClock,
      procBlockedPastDeadline' = procBlockedPastDeadline,
      framePhase' = framePhase,
      cstrRetiredFrameRead' = cstrRetiredFrameRead,
      wit08Ok' = (wit08Ok or (admitted and not(oob) and c == NetValidEdge)),
      wit09Ok' = wit09Ok,
      wit06Ok' = wit06Ok,
      wit02Ok' = wit02Ok,
    }
  }

  // =========================================================================
  // SUBSYSTEM 09: SQLite `column_value` & Transaction Retry (`stmt.mbt:159`, `db.mbt:301`)
  // =========================================================================
  action step09StmtTransition(nextPhase: StmtPhase): bool = all {
    activeSys == Sys09Sqlite,
    stmtPhase != StmtFinalized,
    (stmtPhase == StmtReady and (nextPhase == StmtHasRow or nextPhase == StmtDone or nextPhase == StmtFinalized)) or
    (stmtPhase == StmtHasRow and (nextPhase == StmtDone or nextPhase == StmtReady or nextPhase == StmtFinalized)) or
    (stmtPhase == StmtDone and (nextPhase == StmtReady or nextPhase == StmtFinalized)),
    activeSys' = Sys09Sqlite,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = nextPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = txnPhase,
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = framePhase,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  action step09ColumnValue(idx: int): bool = {
    val valid = stmtPhase == StmtHasRow and idx >= 0 and idx < COL_COUNT
    val callsC = if (FIX_09_SQLITE_SAFETY) valid else true
    val badCall = callsC and not(valid)
    all {
      activeSys == Sys09Sqlite,
      activeSys' = Sys09Sqlite,
      netOobRecvCalled' = netOobRecvCalled,
      stmtPhase' = stmtPhase,
      sqlInvalidColCall' = (sqlInvalidColCall or badCall),
      txnPhase' = txnPhase,
      txnBeginAttempts' = txnBeginAttempts,
      txnBodyCalls' = txnBodyCalls,
      cfgStdoutCap' = cfgStdoutCap,
      cfgStderrCap' = cfgStderrCap,
      procPhase' = procPhase,
      procClock' = procClock,
      procBlockedPastDeadline' = procBlockedPastDeadline,
      framePhase' = framePhase,
      cstrRetiredFrameRead' = cstrRetiredFrameRead,
      wit08Ok' = wit08Ok,
      wit09Ok' = (wit09Ok or (callsC and valid and txnPhase == TxnDoneOk and txnBodyCalls == 1)),
      wit06Ok' = wit06Ok,
      wit02Ok' = wit02Ok,
    }
  }

  action step09TxnBegin(busy: bool): bool = all {
    activeSys == Sys09Sqlite,
    txnPhase == TxnIdle or txnPhase == TxnBeginBusy,
    txnBeginAttempts < 2,
    activeSys' = Sys09Sqlite,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = if (busy) TxnBeginBusy else TxnInBody,
    txnBeginAttempts' = txnBeginAttempts + 1,
    txnBodyCalls' = if (busy) txnBodyCalls else txnBodyCalls + 1,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = framePhase,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  action step09TxnBodyFinish(bodyBusy: bool): bool = all {
    activeSys == Sys09Sqlite,
    txnPhase == TxnInBody,
    activeSys' = Sys09Sqlite,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' =
      if (not(bodyBusy)) TxnInCommit
      else if (FIX_09_SQLITE_SAFETY) TxnDoneErr
      else TxnIdle,   // Buggy rolls back and re-enters outer retry loop -> bodyCalls == 2!
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = framePhase,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  action step09TxnCommit(commitBusy: bool): bool = all {
    activeSys == Sys09Sqlite,
    txnPhase == TxnInCommit,
    activeSys' = Sys09Sqlite,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' =
      if (not(commitBusy)) TxnDoneOk
      else if (FIX_09_SQLITE_SAFETY) TxnDoneErr
      else TxnIdle,   // Buggy `db.mbt:301` rolls back and re-enters body!
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = framePhase,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  // =========================================================================
  // SUBSYSTEM 06: `Command::status()` Cap Mutation & Unified Deadline
  //               (`sys_process.mbt:709`, `sys_process_stub.c:693, 420`)
  // =========================================================================
  action step06CallStatus: bool = all {
    activeSys == Sys06Process,
    procPhase == ProcIdle,
    activeSys' = Sys06Process,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = txnPhase,
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    // Buggy permanently zeroes stdout_max_bytes / stderr_max_bytes on Command!
    cfgStdoutCap' = if (FIX_06_PROCESS_SAFETY) cfgStdoutCap else 0,
    cfgStderrCap' = if (FIX_06_PROCESS_SAFETY) cfgStderrCap else 0,
    procPhase' = ProcCtrlPipe,
    procClock' = 0,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = framePhase,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  action step06CtrlPipeWait(execReady: bool): bool = {
    val timedOutNow = FIX_06_PROCESS_SAFETY and procClock >= PROC_DEADLINE
    val exceeded = not(FIX_06_PROCESS_SAFETY) and procClock >= PROC_DEADLINE
    all {
      activeSys == Sys06Process,
      procPhase == ProcCtrlPipe,
      procClock <= PROC_DEADLINE,
      activeSys' = Sys06Process,
      netOobRecvCalled' = netOobRecvCalled,
      stmtPhase' = stmtPhase,
      sqlInvalidColCall' = sqlInvalidColCall,
      txnPhase' = txnPhase,
      txnBeginAttempts' = txnBeginAttempts,
      txnBodyCalls' = txnBodyCalls,
      cfgStdoutCap' = cfgStdoutCap,
      cfgStderrCap' = cfgStderrCap,
      procPhase' =
        if (timedOutNow) ProcTimedOut
        else if (execReady) ProcDraining
        else ProcCtrlPipe,
      procClock' =
        if (timedOutNow) procClock
        else if (execReady) procClock
        else procClock + 1,
      procBlockedPastDeadline' = (procBlockedPastDeadline or exceeded),
      framePhase' = framePhase,
      cstrRetiredFrameRead' = cstrRetiredFrameRead,
      wit08Ok' = wit08Ok,
      wit09Ok' = wit09Ok,
      wit06Ok' = wit06Ok,
      wit02Ok' = wit02Ok,
    }
  }

  action step06DrainOutput(eofReached: bool): bool = {
    val timedOutNow = FIX_06_PROCESS_SAFETY and procClock >= PROC_DEADLINE
    val exceeded = not(FIX_06_PROCESS_SAFETY) and procClock >= PROC_DEADLINE
    all {
      activeSys == Sys06Process,
      procPhase == ProcDraining,
      procClock <= PROC_DEADLINE,
      activeSys' = Sys06Process,
      netOobRecvCalled' = netOobRecvCalled,
      stmtPhase' = stmtPhase,
      sqlInvalidColCall' = sqlInvalidColCall,
      txnPhase' = txnPhase,
      txnBeginAttempts' = txnBeginAttempts,
      txnBodyCalls' = txnBodyCalls,
      cfgStdoutCap' = cfgStdoutCap,
      cfgStderrCap' = cfgStderrCap,
      procPhase' =
        if (timedOutNow) ProcTimedOut
        else if (eofReached) ProcExited
        else ProcDraining,
      procClock' =
        if (timedOutNow) procClock
        else if (eofReached) procClock
        else procClock + 1,
      procBlockedPastDeadline' = (procBlockedPastDeadline or exceeded),
      framePhase' = framePhase,
      cstrRetiredFrameRead' = cstrRetiredFrameRead,
      wit08Ok' = wit08Ok,
      wit09Ok' = wit09Ok,
      wit06Ok' = (wit06Ok or (
        not(timedOutNow) and eofReached and
        cfgStdoutCap == INITIAL_CAP and cfgStderrCap == INITIAL_CAP
      )),
      wit02Ok' = wit02Ok,
    }
  }

  // =========================================================================
  // SUBSYSTEM 02: Scoped `frame->magic` UAF (`cstr_stub.c:386, 405`)
  // =========================================================================
  action step02Alloc: bool = all {
    activeSys == Sys02Cstr,
    framePhase == FrameIdle,
    activeSys' = Sys02Cstr,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = txnPhase,
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = FrameLive,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  action step02BorrowUse: bool = all {
    activeSys == Sys02Cstr,
    framePhase == FrameLive,
    activeSys' = Sys02Cstr,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = txnPhase,
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = FrameLive,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = true,
  }

  action step02Release: bool = all {
    activeSys == Sys02Cstr,
    framePhase == FrameLive,
    activeSys' = Sys02Cstr,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = txnPhase,
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = FrameFreed,
    cstrRetiredFrameRead' = cstrRetiredFrameRead,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  // Only reachable on buggy scoped-token surface (fixed owned `CString` exposes
  // no heap-frame token and no `mbt_cstr_resolve_ptr` API!)
  action step02ResolveRetiredToken: bool = all {
    activeSys == Sys02Cstr,
    framePhase == FrameFreed,
    not(FIX_02_OWNED_CSTRING),
    activeSys' = Sys02Cstr,
    netOobRecvCalled' = netOobRecvCalled,
    stmtPhase' = stmtPhase,
    sqlInvalidColCall' = sqlInvalidColCall,
    txnPhase' = txnPhase,
    txnBeginAttempts' = txnBeginAttempts,
    txnBodyCalls' = txnBodyCalls,
    cfgStdoutCap' = cfgStdoutCap,
    cfgStderrCap' = cfgStderrCap,
    procPhase' = procPhase,
    procClock' = procClock,
    procBlockedPastDeadline' = procBlockedPastDeadline,
    framePhase' = FrameFreed,
    cstrRetiredFrameRead' = true,
    wit08Ok' = wit08Ok,
    wit09Ok' = wit09Ok,
    wit06Ok' = wit06Ok,
    wit02Ok' = wit02Ok,
  }

  action step: bool = any {
    {
      nondet s = Set(Sys08Net, Sys09Sqlite, Sys06Process, Sys02Cstr).oneOf()
      selectSubsys(s)
    },
    returnToSelect,
    // 08
    {
      nondet c = NET_CASES.oneOf()
      step08ReadInto(c)
    },
    // 09
    {
      nondet p = Set(StmtReady, StmtHasRow, StmtDone, StmtFinalized).oneOf()
      step09StmtTransition(p)
    },
    {
      nondet idx = COL_INDICES.oneOf()
      step09ColumnValue(idx)
    },
    {
      nondet b = Set(false, true).oneOf()
      step09TxnBegin(b)
    },
    {
      nondet b = Set(false, true).oneOf()
      step09TxnBodyFinish(b)
    },
    {
      nondet b = Set(false, true).oneOf()
      step09TxnCommit(b)
    },
    // 06
    step06CallStatus,
    {
      nondet r = Set(false, true).oneOf()
      step06CtrlPipeWait(r)
    },
    {
      nondet e = Set(false, true).oneOf()
      step06DrainOutput(e)
    },
    // 02
    step02Alloc,
    step02BorrowUse,
    step02Release,
    step02ResolveRetiredToken,
  }

  // --- Safety invariants ---

  // 08: Zero invalid/overflow slices ever enter C `recv`.
  val inv_08_no_oob_recv: bool =
    not(netOobRecvCalled)

  // 09a: `column_value` enters C ONLY with `StmtHasRow` and `0 <= idx < colCount`.
  val inv_09_column_valid: bool =
    not(sqlInvalidColCall)

  // 09b: Transaction retry invokes user body at most once (`bodyCalls <= 1`).
  val inv_09_body_at_most_once: bool =
    txnBodyCalls <= 1

  // 06a: `Command::status()` never mutates reusable capture caps.
  val inv_06_config_immutable: bool =
    cfgStdoutCap == INITIAL_CAP and cfgStderrCap == INITIAL_CAP

  // 06b: Unified deadline bounds both control-pipe wait and output drain.
  val inv_06_unified_deadline: bool =
    not(procBlockedPastDeadline) and procClock <= PROC_DEADLINE

  // 02: Retired heap frame is never read (`frame->magic` UAF unreachable).
  val inv_02_no_retired_frame_uaf: bool =
    not(cstrRetiredFrameRead)

  val inv_all: bool =
    inv_08_no_oob_recv and
    inv_09_column_valid and
    inv_09_body_at_most_once and
    inv_06_config_immutable and
    inv_06_unified_deadline and
    inv_02_no_retired_frame_uaf

  // Non-vacuity reachability witness: ALL 4 subsystems reach valid success!
  val inv_witness_not_reached: bool =
    not(wit08Ok and wit09Ok and wit06Ok and wit02Ok)
}

module buggy_prototype_bugs {
  import prototype_bugs_base(
    FIX_08_SLICE_OVERFLOW = false,
    FIX_09_SQLITE_SAFETY = false,
    FIX_06_PROCESS_SAFETY = false,
    FIX_02_OWNED_CSTRING = false,
  ).*
}

module fixed_prototype_bugs {
  import prototype_bugs_base(
    FIX_08_SLICE_OVERFLOW = true,
    FIX_09_SQLITE_SAFETY = true,
    FIX_06_PROCESS_SAFETY = true,
    FIX_02_OWNED_CSTRING = true,
  ).*
}
