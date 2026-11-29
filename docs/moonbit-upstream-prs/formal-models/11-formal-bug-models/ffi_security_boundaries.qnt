// Formal Quint + Veil 2.0 specification of two MoonBit / Selune FFI security boundaries:
//
// 1. Interior-NUL C-string silent truncation across the C ABI:
//    - `~/.moon/lib/runtime/env.c:616` (`getenv((const char*)key)` without NUL scan)
//    - `libs/facts/cmd/facts_stub.c:38-44`, `libs/cells/cmd/cells_stub.c:37-43`,
//      `libs/mcp/cmd/server/mcp_server_stub.c:35-42` (`copy_cstr` blind memcpy + NUL)
//    - Fix (`02-cstr-marshaling/DESIGN.md`): pre-FFI NUL scan rejecting `InteriorNul(idx)`,
//      guaranteeing `c_len == mbt_len` for every admitted C ABI call.
//
// 2. Symlink-swap TOCTOU path-authorization bypass:
//    - `libs/mcp/cmd/server/paths_auth.mbt:367-424` (`safe_realpath` + `is_within_root`
//      prefix check followed by a separate string-path `open(p)`).
//    - Attacker flips directory entry via `renameat2(RENAME_EXCHANGE)` in the window.
//    - Fix (`07-sys-posix/DESIGN.md`): single-step atomic capability
//      `DirFd::openat2(RESOLVE_BENEATH | RESOLVE_NO_SYMLINKS | RESOLVE_NO_MAGICLINKS)`.

module ffi_security_boundaries_base {
  // Security fix switches
  const CHECK_INTERIOR_NUL: bool
  const USE_ATOMIC_OPENAT2: bool

  type StrProfile =
    | StrNone
    | StrCleanShort          // len=12, no NUL ("/tmp/ok.txt")
    | StrCleanLong           // len=300, no NUL (>256B heap fallback)
    | StrInteriorNulAttack   // len=25, first NUL at byte 9 ("/tmp/safe\0/../etc/passwd")
    | StrLeadingNul          // len=8, first NUL at byte 0 ("\0secret")
    | StrTailNul             // len=310, first NUL at byte 300 (heap-tail interior NUL)

  type SlotKind =
    | SlotRealSubdir         // Real directory inode confined beneath workspace root
    | SlotEscapingSymlink    // Symlink pointing to OUTSIDE_SECRET outside root

  type PathOpPhase =
    | PathIdle
    | PathCheckedPendingOpen // Legacy TOCTOU window: realpath passed, open() not yet executed!

  type OpKind =
    | OpInit
    | OpCallCstrAdmitted
    | OpCallCstrRejectedNul
    | OpAttackerSwapSymlink
    | OpLegacyRealpathPass
    | OpLegacyRealpathReject
    | OpLegacyOpenConfined
    | OpLegacyOpenEscaped
    | OpAtomicOpenat2Confined
    | OpAtomicOpenat2Blocked
    | OpStutter

  pure val STR_PROFILES: Set[StrProfile] = Set(
    StrCleanShort,
    StrCleanLong,
    StrInteriorNulAttack,
    StrLeadingNul,
    StrTailNul,
  )

  pure def mbtLen(p: StrProfile): int =
    if (p == StrCleanShort) 12
    else if (p == StrCleanLong) 300
    else if (p == StrInteriorNulAttack) 25
    else if (p == StrLeadingNul) 8
    else if (p == StrTailNul) 310
    else 0

  // -1 means no interior NUL; >= 0 is the 0-based UTF-8 byte offset of first 0x00
  pure def firstNulIndex(p: StrProfile): int =
    if (p == StrInteriorNulAttack) 9
    else if (p == StrLeadingNul) 0
    else if (p == StrTailNul) 300
    else -1

  // Length observed by C (`strlen(const char*)`) once passed across the C ABI
  pure def observedCLen(p: StrProfile): int = {
    val idx = firstNulIndex(p)
    if (idx >= 0) idx else mbtLen(p)
  }

  // =========================================================================
  // State Variables
  // =========================================================================

  // Part A: C-string FFI boundary
  var cstrCalls: int
  var lastStrProfile: StrProfile
  var lastAdmittedCstr: bool
  var lastCstrMbtLen: int
  var lastCstrCLen: int
  var rejectedNulCalls: int
  var cstrTruncationCount: int

  // Part B: Filesystem & path-confinement boundary
  var slotKind: SlotKind
  var swapCount: int
  var pathPhase: PathOpPhase
  var legacyCheckPassed: bool
  var confinedOpens: int
  var blockedEscapes: int
  var pathEscapeCount: int
  var outsideTouched: bool
  var lastOp: OpKind

  action init: bool = all {
    cstrCalls' = 0,
    lastStrProfile' = StrNone,
    lastAdmittedCstr' = false,
    lastCstrMbtLen' = 0,
    lastCstrCLen' = 0,
    rejectedNulCalls' = 0,
    cstrTruncationCount' = 0,
    slotKind' = SlotRealSubdir,
    swapCount' = 0,
    pathPhase' = PathIdle,
    legacyCheckPassed' = false,
    confinedOpens' = 0,
    blockedEscapes' = 0,
    pathEscapeCount' = 0,
    outsideTouched' = false,
    lastOp' = OpInit,
  }

  // -------------------------------------------------------------------------
  // Part A: Passing a MoonBit String/Bytes across C ABI
  // -------------------------------------------------------------------------
  action callCStringAbi(prof: StrProfile): bool = {
    val ml = mbtLen(prof)
    val nulIdx = firstNulIndex(prof)
    val hasNul = nulIdx >= 0
    val rejected = CHECK_INTERIOR_NUL and hasNul
    val cl = observedCLen(prof)
    val truncated = (not(rejected) and cl < ml)
    all {
      cstrCalls < 2,
      STR_PROFILES.contains(prof),
      cstrCalls' = cstrCalls + 1,
      lastStrProfile' = prof,
      lastAdmittedCstr' = not(rejected),
      lastCstrMbtLen' = if (rejected) 0 else ml,
      lastCstrCLen' = if (rejected) 0 else cl,
      rejectedNulCalls' = if (rejected) rejectedNulCalls + 1 else rejectedNulCalls,
      cstrTruncationCount' = if (truncated) cstrTruncationCount + 1 else cstrTruncationCount,
      slotKind' = slotKind,
      swapCount' = swapCount,
      pathPhase' = pathPhase,
      legacyCheckPassed' = legacyCheckPassed,
      confinedOpens' = confinedOpens,
      blockedEscapes' = blockedEscapes,
      pathEscapeCount' = pathEscapeCount,
      outsideTouched' = outsideTouched,
      lastOp' = if (rejected) OpCallCstrRejectedNul else OpCallCstrAdmitted,
    }
  }

  // -------------------------------------------------------------------------
  // Part B: Concurrent Attacker Symlink Swap (`renameat2(RENAME_EXCHANGE)`)
  // -------------------------------------------------------------------------
  action attackerSwapSymlink: bool = all {
    swapCount < 3,
    cstrCalls' = cstrCalls,
    lastStrProfile' = lastStrProfile,
    lastAdmittedCstr' = lastAdmittedCstr,
    lastCstrMbtLen' = lastCstrMbtLen,
    lastCstrCLen' = lastCstrCLen,
    rejectedNulCalls' = rejectedNulCalls,
    cstrTruncationCount' = cstrTruncationCount,
    slotKind' =
      if (slotKind == SlotRealSubdir) SlotEscapingSymlink else SlotRealSubdir,
    swapCount' = swapCount + 1,
    pathPhase' = pathPhase,
    legacyCheckPassed' = legacyCheckPassed,
    confinedOpens' = confinedOpens,
    blockedEscapes' = blockedEscapes,
    pathEscapeCount' = pathEscapeCount,
    outsideTouched' = outsideTouched,
    lastOp' = OpAttackerSwapSymlink,
  }

  // -------------------------------------------------------------------------
  // Part B (Legacy Buggy): Two-step `safe_realpath` + prefix check -> `open(p)`
  // -------------------------------------------------------------------------
  action legacyRealpathCheck: bool = {
    val withinRoot = slotKind == SlotRealSubdir
    all {
      not(USE_ATOMIC_OPENAT2),
      pathPhase == PathIdle,
      confinedOpens + blockedEscapes + pathEscapeCount < 2,
      cstrCalls' = cstrCalls,
      lastStrProfile' = lastStrProfile,
      lastAdmittedCstr' = lastAdmittedCstr,
      lastCstrMbtLen' = lastCstrMbtLen,
      lastCstrCLen' = lastCstrCLen,
      rejectedNulCalls' = rejectedNulCalls,
      cstrTruncationCount' = cstrTruncationCount,
      slotKind' = slotKind,
      swapCount' = swapCount,
      // If prefix check succeeds, enter TOCTOU race window before open()!
      pathPhase' = if (withinRoot) PathCheckedPendingOpen else PathIdle,
      legacyCheckPassed' = withinRoot,
      confinedOpens' = confinedOpens,
      blockedEscapes' = if (withinRoot) blockedEscapes else blockedEscapes + 1,
      pathEscapeCount' = pathEscapeCount,
      outsideTouched' = outsideTouched,
      lastOp' = if (withinRoot) OpLegacyRealpathPass else OpLegacyRealpathReject,
    }
  }

  action legacyOpenAfterCheck: bool = {
    // Kernel resolves current directory entry at time of open()!
    val escaped = slotKind == SlotEscapingSymlink
    all {
      not(USE_ATOMIC_OPENAT2),
      pathPhase == PathCheckedPendingOpen,
      legacyCheckPassed,
      cstrCalls' = cstrCalls,
      lastStrProfile' = lastStrProfile,
      lastAdmittedCstr' = lastAdmittedCstr,
      lastCstrMbtLen' = lastCstrMbtLen,
      lastCstrCLen' = lastCstrCLen,
      rejectedNulCalls' = rejectedNulCalls,
      cstrTruncationCount' = cstrTruncationCount,
      slotKind' = slotKind,
      swapCount' = swapCount,
      pathPhase' = PathIdle,
      legacyCheckPassed' = false,
      confinedOpens' = if (escaped) confinedOpens else confinedOpens + 1,
      blockedEscapes' = blockedEscapes,
      pathEscapeCount' = if (escaped) pathEscapeCount + 1 else pathEscapeCount,
      outsideTouched' = (outsideTouched or escaped),
      lastOp' = if (escaped) OpLegacyOpenEscaped else OpLegacyOpenConfined,
    }
  }

  // -------------------------------------------------------------------------
  // Part B (Fixed): Single-step atomic capability `DirFd::openat2(RESOLVE_BENEATH)`
  // -------------------------------------------------------------------------
  action atomicOpenat2: bool = {
    val withinRoot = slotKind == SlotRealSubdir
    all {
      USE_ATOMIC_OPENAT2,
      pathPhase == PathIdle,
      confinedOpens + blockedEscapes < 2,
      cstrCalls' = cstrCalls,
      lastStrProfile' = lastStrProfile,
      lastAdmittedCstr' = lastAdmittedCstr,
      lastCstrMbtLen' = lastCstrMbtLen,
      lastCstrCLen' = lastCstrCLen,
      rejectedNulCalls' = rejectedNulCalls,
      cstrTruncationCount' = cstrTruncationCount,
      slotKind' = slotKind,
      swapCount' = swapCount,
      pathPhase' = PathIdle,
      legacyCheckPassed' = false,
      // Single atomic kernel step: either opens confined inode OR rejects with ELOOP/EXDEV
      confinedOpens' = if (withinRoot) confinedOpens + 1 else confinedOpens,
      blockedEscapes' = if (withinRoot) blockedEscapes else blockedEscapes + 1,
      pathEscapeCount' = pathEscapeCount,
      outsideTouched' = outsideTouched,
      lastOp' = if (withinRoot) OpAtomicOpenat2Confined else OpAtomicOpenat2Blocked,
    }
  }

  action stutter: bool = all {
    cstrCalls' = cstrCalls,
    lastStrProfile' = lastStrProfile,
    lastAdmittedCstr' = lastAdmittedCstr,
    lastCstrMbtLen' = lastCstrMbtLen,
    lastCstrCLen' = lastCstrCLen,
    rejectedNulCalls' = rejectedNulCalls,
    cstrTruncationCount' = cstrTruncationCount,
    slotKind' = slotKind,
    swapCount' = swapCount,
    pathPhase' = pathPhase,
    legacyCheckPassed' = legacyCheckPassed,
    confinedOpens' = confinedOpens,
    blockedEscapes' = blockedEscapes,
    pathEscapeCount' = pathEscapeCount,
    outsideTouched' = outsideTouched,
    lastOp' = OpStutter,
  }

  action step: bool = any {
    nondet prof = STR_PROFILES.oneOf()
    callCStringAbi(prof),
    attackerSwapSymlink,
    legacyRealpathCheck,
    legacyOpenAfterCheck,
    atomicOpenat2,
    stutter,
  }

  // =========================================================================
  // Safety Invariants
  // =========================================================================

  // 1. No interior-NUL truncation across C ABI (`c_len == mbt_len` for every admitted call)
  val inv_no_cstr_truncation: bool =
    cstrTruncationCount == 0 and
    (lastAdmittedCstr implies (lastCstrCLen == lastCstrMbtLen))

  // 2. Zero symlink-swap TOCTOU escapes outside workspace root
  val inv_no_toctou_escape: bool =
    pathEscapeCount == 0 and not(outsideTouched)

  // Combined security invariant
  val inv_all: bool =
    inv_no_cstr_truncation and inv_no_toctou_escape
}

// ===========================================================================
// Buggy model: unchecked C-string ABI (`env.c:616`, `copy_cstr`) +
// two-step `safe_realpath` / `open` TOCTOU (`paths_auth.mbt:367-424`)
// ===========================================================================
module buggy_cstr_and_path {
  import ffi_security_boundaries_base(
    CHECK_INTERIOR_NUL = false,
    USE_ATOMIC_OPENAT2 = false,
  ).*
}

// ===========================================================================
// Fixed model: pre-FFI NUL scan (`CString`/`with_cstr`/`#cstr`) +
// single-step atomic capability `DirFd::openat2(RESOLVE_BENEATH)`
// ===========================================================================
module fixed_cstr_and_path {
  import ffi_security_boundaries_base(
    CHECK_INTERIOR_NUL = true,
    USE_ATOMIC_OPENAT2 = true,
  ).*
}
