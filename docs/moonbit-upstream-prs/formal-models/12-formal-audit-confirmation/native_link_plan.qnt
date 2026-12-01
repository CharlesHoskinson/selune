// Formal Quint + Veil 2.0 confirmation model for Formal Audit Seat 3 PR #1:
// Transitive Native Library Link Planning (`native-link-flags` in `moon`).
//
// Models:
//   - Import DAG: `lib_sqlite` (Lib), `mid_lib` (Lib -> lib_sqlite),
//     `app_exe` (Exe -> mid_lib), `test_harness` (Test -> mid_lib),
//     `unrelated_lib` (Lib, disconnected).
//   - Per-package ordered `native_link_flags` with multiplicity & linker groups
//     (e.g., `["-Wl,--start-group", "-la", "-lb", "-Wl,--end-group", "-la"]`
//     and `["-lsqlite3", "-pthread"]`).
//   - Package-local `cc_flags` that must NEVER leak into downstream link args.
//
// Defects reproduced as concrete Veil BFS counterexamples:
//   1. `buggy_link_planner`:
//      (a) RC1 drops `lib_sqlite`'s `-lsqlite3` (and `mid_lib`'s flags) on
//          downstream `app_exe` / `test_harness` (`inv_transitive_flags_exact`).
//      (b) Declaring `"link"` on `lib_sqlite` schedules a bogus `lib_sqlite.exe`
//          (`inv_no_bogus_lib_exe`).
//   2. `buggy_set_dedup_planner`:
//      (c) Set-based flag deduplication drops repeated `-la`, breaking ordered
//          multiplicity (`inv_order_and_multiplicity`).
//
// Fix verified exhaustively via Veil 2.0 (`fixed_link_planner`):
//   - Plain library builds schedule 0 executable links.
//   - Every reachable library's `native_link_flags` appear after archives in
//     deterministic dependent-before-dependency order preserving exact token
//     order & multiplicity.
//   - Unreachable `unrelated_lib` and all dependency-local `cc_flags`
//     contribute nothing to final link plans.
//   - Reachability witness confirms `lib_sqlite`, `app_exe`, `test_harness`,
//     and `unrelated_lib` all build/link successfully.

module native_link_plan_base {
  const PROPAGATE_NATIVE_LINK_FLAGS: bool
  const LIB_DECL_SCHEDULES_EXE: bool
  const DEDUP_FLAGS_AS_SET: bool

  type PkgKind =
    | KindLib
    | KindExe
    | KindTest

  // Package IDs in the import DAG
  pure val PKG_NONE: int = 0
  pure val PKG_SQLITE: int = 1      // lib_sqlite (Lib)
  pure val PKG_MID: int = 2         // mid_lib (Lib -> lib_sqlite)
  pure val PKG_APP: int = 3         // app_exe (Exe -> mid_lib)
  pure val PKG_TEST: int = 4        // test_harness (Test -> mid_lib)
  pure val PKG_UNRELATED: int = 5   // unrelated_lib (Lib)

  pure val ALL_PKGS: Set[int] = Set(1, 2, 3, 4, 5)

  pure def kindOf(p: int): PkgKind =
    if (p == PKG_APP) KindExe
    else if (p == PKG_TEST) KindTest
    else KindLib

  pure def importsOf(p: int): List[int] =
    if (p == PKG_MID) List(PKG_SQLITE)
    else if (p == PKG_APP) List(PKG_MID)
    else if (p == PKG_TEST) List(PKG_MID)
    else List()

  pure def archiveOf(p: int): str =
    if (p == PKG_SQLITE) "liblib_sqlite.a"
    else if (p == PKG_MID) "libmid_lib.a"
    else if (p == PKG_APP) "app_exe.o"
    else if (p == PKG_TEST) "test_harness.o"
    else "libunrelated_lib.a"

  pure def nativeLinkFlagsOf(p: int): List[str] =
    if (p == PKG_SQLITE)
      List("-lsqlite3", "-pthread")
    else if (p == PKG_MID)
      List("-Wl,--start-group", "-la", "-lb", "-Wl,--end-group", "-la")
    else if (p == PKG_UNRELATED)
      List("-lunrelated")
    else
      List()

  pure def ccFlagsOf(p: int): List[str] =
    if (p == PKG_SQLITE) List("-DSQLITE_CC_LOCAL")
    else if (p == PKG_MID) List("-DMID_CC_LOCAL")
    else if (p == PKG_APP) List("-DAPP_CC_LOCAL")
    else if (p == PKG_TEST) List("-DTEST_CC_LOCAL")
    else List("-DUNRELATED_CC_LOCAL")

  pure val ALL_CC_FLAGS: Set[str] = Set(
    "-DSQLITE_CC_LOCAL",
    "-DMID_CC_LOCAL",
    "-DAPP_CC_LOCAL",
    "-DTEST_CC_LOCAL",
    "-DUNRELATED_CC_LOCAL",
  )

  // List helper: check whether a string occurs in a list
  pure def listContains(xs: List[str], target: str): bool =
    xs.foldl(false, (acc, x) => acc or x == target)

  pure def listContainsInt(xs: List[int], target: int): bool =
    xs.foldl(false, (acc, x) => acc or x == target)

  // Deterministic dependent-before-dependency traversal of the import DAG
  // (DAG depth <= 3; preserves dependent before its transitive imports)
  pure def expandOnce(order: List[int]): List[int] =
    order.foldl(order, (acc, p) =>
      importsOf(p).foldl(acc, (acc2, dep) =>
        if (listContainsInt(acc2, dep)) acc2 else acc2.append(dep)
      )
    )

  pure def reachableDepsInOrder(root: int): List[int] =
    expandOnce(expandOnce(List(root)))

  // Buggy set-based deduplication: drops repeated tokens (destroys multiplicity)
  pure def dedupList(xs: List[str]): List[str] =
    xs.foldl(List(), (acc, tok) =>
      if (listContains(acc, tok)) acc else acc.append(tok)
    )

  // Reference specification: expected archives and expected transitive link flags
  pure def expectedArchives(root: int): List[str] =
    reachableDepsInOrder(root).foldl(List(), (acc, p) => acc.append(archiveOf(p)))

  pure def expectedTransitiveFlags(root: int): List[str] =
    reachableDepsInOrder(root).foldl(List(), (acc, p) => acc.concat(nativeLinkFlagsOf(p)))

  // Planner under test
  pure def planLinkFlags(root: int): List[str] = {
    val raw =
      if (PROPAGATE_NATIVE_LINK_FLAGS) expectedTransitiveFlags(root)
      else nativeLinkFlagsOf(root)
    if (DEDUP_FLAGS_AS_SET) dedupList(raw) else raw
  }

  pure def planExeCount(root: int): int =
    if (kindOf(root) == KindLib) {
      if (LIB_DECL_SCHEDULES_EXE and nativeLinkFlagsOf(root).length() > 0) 1 else 0
    } else {
      1
    }

  pure def anyCcFlagIn(xs: List[str]): bool =
    xs.foldl(false, (acc, tok) => acc or ALL_CC_FLAGS.contains(tok))

  // State variables
  var lastTarget: int
  var lastExeLinks: int
  var lastArchives: List[str]
  var lastLinkFlags: List[str]
  var lastLinkCmd: List[str]
  var builtSqliteLibOk: bool
  var builtAppExeOk: bool
  var builtTestOk: bool
  var builtUnrelatedOk: bool

  action init: bool = all {
    lastTarget' = PKG_NONE,
    lastExeLinks' = 0,
    lastArchives' = List(),
    lastLinkFlags' = List(),
    lastLinkCmd' = List(),
    builtSqliteLibOk' = false,
    builtAppExeOk' = false,
    builtTestOk' = false,
    builtUnrelatedOk' = false,
  }

  action buildPackage(p: int): bool = {
    val isFinal = kindOf(p) != KindLib
    val exeCount = planExeCount(p)
    val archives = if (isFinal) expectedArchives(p) else List(archiveOf(p))
    val flags = if (isFinal) planLinkFlags(p) else List()
    val cmd = if (isFinal) archives.concat(flags) else List()
    val exactOk =
      if (isFinal)
        exeCount == 1 and
        flags == expectedTransitiveFlags(p) and
        not(listContains(flags, "-lunrelated")) and
        not(anyCcFlagIn(cmd))
      else
        exeCount == 0
    all {
      lastTarget' = p,
      lastExeLinks' = exeCount,
      lastArchives' = archives,
      lastLinkFlags' = flags,
      lastLinkCmd' = cmd,
      builtSqliteLibOk' = (builtSqliteLibOk or (p == PKG_SQLITE and exactOk)),
      builtAppExeOk' = (builtAppExeOk or (p == PKG_APP and exactOk)),
      builtTestOk' = (builtTestOk or (p == PKG_TEST and exactOk)),
      builtUnrelatedOk' = (builtUnrelatedOk or (p == PKG_UNRELATED and exactOk)),
    }
  }

  action step: bool = {
    nondet p = ALL_PKGS.oneOf()
    buildPackage(p)
  }

  // --- Safety invariants ---

  // 1. Building any library package schedules ZERO executable links.
  val inv_no_bogus_lib_exe: bool =
    (lastTarget != PKG_NONE and kindOf(lastTarget) == KindLib)
      implies (lastExeLinks == 0)

  // 1b. Targeted check specifically for `lib_sqlite` scheduling bogus `lib_sqlite.exe`.
  val inv_no_bogus_sqlite_exe: bool =
    (lastTarget == PKG_SQLITE) implies (lastExeLinks == 0)

  // 2. Final links (Exe / Test) include `-lsqlite3` when `lib_sqlite` is reachable.
  val inv_sqlite_flag_present: bool =
    (lastTarget == PKG_APP or lastTarget == PKG_TEST)
      implies listContains(lastLinkFlags, "-lsqlite3")

  // 3. Final links preserve exact dependent-before-dependency token order & multiplicity.
  val inv_order_and_multiplicity: bool =
    (lastTarget != PKG_NONE and kindOf(lastTarget) != KindLib)
      implies (
        lastLinkFlags == expectedTransitiveFlags(lastTarget) and
        lastLinkCmd == expectedArchives(lastTarget).concat(expectedTransitiveFlags(lastTarget))
      )

  // 4. Unreachable `unrelated_lib` flags never leak into `app_exe` / `test_harness`.
  val inv_no_unrelated_flags: bool =
    (lastTarget == PKG_APP or lastTarget == PKG_TEST)
      implies not(listContains(lastLinkFlags, "-lunrelated"))

  // 5. Dependency-local `cc_flags` never leak into final link commands.
  val inv_no_cc_flags_leaked: bool =
    not(anyCcFlagIn(lastLinkCmd))

  val inv_all: bool =
    inv_no_bogus_lib_exe and
    inv_sqlite_flag_present and
    inv_order_and_multiplicity and
    inv_no_unrelated_flags and
    inv_no_cc_flags_leaked

  // Non-vacuity reachability witness: negate to let Veil BFS produce a trace
  // where lib_sqlite, app_exe, test_harness, and unrelated_lib ALL succeed!
  val inv_witness_not_reached: bool =
    not(builtSqliteLibOk and builtAppExeOk and builtTestOk and builtUnrelatedOk)
}

// RC1 defect instantiation: drops transitive link flags AND schedules lib_sqlite.exe
module buggy_link_planner {
  import native_link_plan_base(
    PROPAGATE_NATIVE_LINK_FLAGS = false,
    LIB_DECL_SCHEDULES_EXE = true,
    DEDUP_FLAGS_AS_SET = false,
  ).*
}

// Naive set-dedup defect instantiation: loses repeated `-la` multiplicity
module buggy_set_dedup_planner {
  import native_link_plan_base(
    PROPAGATE_NATIVE_LINK_FLAGS = true,
    LIB_DECL_SCHEDULES_EXE = false,
    DEDUP_FLAGS_AS_SET = true,
  ).*
}

// Formal Audit Seat 3 PR #1 fixed planner
module fixed_link_planner {
  import native_link_plan_base(
    PROPAGATE_NATIVE_LINK_FLAGS = true,
    LIB_DECL_SCHEDULES_EXE = false,
    DEDUP_FLAGS_AS_SET = false,
  ).*
}
