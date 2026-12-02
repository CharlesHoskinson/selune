// Adversarial Quint Specification: POSIX 2-File WAL (`wal.v3`) + Separate
// External Anti-Rollback Anchor (`.anchor`) Crash/Rollback & Torn-Write Model.
//
// Models `libs/crypto_custody/file_sink_native.mbt` and
// `libs/crypto_custody/custody_fs_stub.c`:
//   - Two-file commit path: O(1) binary WAL append (`pwrite` + `fdatasync`)
//     followed immediately by atomic external `.anchor` commit (`write` +
//     `fsync` + `rename` + parent-dir `fsync`).
//   - Pre-commit short-write rollback (`ftruncate` + `fdatasync` + `fstat`
//     size verification) vs ambiguous rollback failure (mandatory sink fence).
//   - `SIGKILL` crash + journal-only rollback adversary replacing `wal.v3`
//     with an older clean prefix while leaving the separate `.anchor` intact.
//   - Fail-closed startup cross-check (`ReopenStartup`) rejecting both torn
//     WAL tails and any prefix with `wal_tip < disk_anchor`.
//
// Scope:
//   - Covers: immediate vs lagging anchor persistence (`S:F-01`), partial-write
//     truncate verification vs unverified truncate, post-WAL anchor write
//     failure fencing, scaled ancestor-window crossing (`wal_tip > ANCESTOR_WINDOW`)
//     and WAL checkpoint compaction with anchor continuity (`B-07`),
//     crash-recovery reopen validation, and negative controls.
//   - Does NOT cover: byte-level HMAC/SHA-256 framing (abstracted to monotonic
//     sequence tips and `wal_torn`) or `flock` PID inheritance.
//   - Update rule: update and re-verify this spec before altering WAL/anchor
//     commit order, compaction, or fencing rules in `libs/crypto_custody/`.

module CustodyWalAnchorTypes {
  type WalMode =
    | FixedImmediateAnchor
    | BuggyLaggingAnchor
    | BuggyUnverifiedTruncate

  type ReopenStatus =
    | NoReopen
    | ReopenAccepted
    | ReopenRejected

  type WalAction =
    | ActInit
    | ActAppendWalReservation
    | ActAppendWalResolution
    | ActCompactWalCheckpoint
    | ActPartialWriteTruncateOk
    | ActPartialWriteTruncateFail
    | ActAnchorWriteFail
    | ActCrashSigkill
    | ActJournalOnlyRollback
    | ActReopenAccepted
    | ActReopenRejected
}

module CustodyWalAnchorCore {
  import CustodyWalAnchorTypes.*

  const INIT_MODE: WalMode

  // Scaled ancestor-window bound for 20-step bounded simulation: production
  // `JOURNAL_MAX_CHAIN_HISTORY = 32` is scaled here to `ANCESTOR_WINDOW = 3`
  // so crossing `ANCESTOR_WINDOW + 1 = 4` and executing durable compaction
  // with anchor continuity are reachable well within `MAX_STEPS = 20`.
  pure val ANCESTOR_WINDOW: int = 3
  pure val MAX_TIP: int = 8

  // =========================================================================
  // State Variables
  // =========================================================================

  // Highest intact sequence tip currently durable in `wal.v3`.
  var wal_tip: int
  // Sequence tip durably persisted in the separate external `.anchor` file.
  var disk_anchor: int
  // Highest sequence tip acknowledged `Ok(())` to the custody caller.
  var acknowledged_tip: int
  // Highest sequence tip absorbed into a durable compacted checkpoint.
  var compacted_tip: int
  // Number of completed durable WAL compactions.
  var compaction_count: int
  // True once live WAL commits cross `ANCESTOR_WINDOW + 1`.
  var ancestor_window_crossed: bool
  // True iff `wal.v3` currently holds an untruncated partial/torn tail.
  var wal_torn: bool
  // True iff the sink is fenced after an ambiguous write/sync/anchor fault.
  var fenced: bool
  // Fixed or negative-control fault mode for this module instance.
  var mode: WalMode

  // Process crash/reopen and reservation-phase tracking.
  var crashed: bool
  var pending_reservation: bool
  var reopened_tip: int
  var reopen_status: ReopenStatus
  var silent_rollback_observed: bool
  var accepted_append_after_torn: bool
  var last_action: WalAction

  // =========================================================================
  // Pure Functional Helpers
  // =========================================================================

  pure def canLiveWrite(isCrashed: bool, isFenced: bool, tip: int): bool =
    not(isCrashed) and not(isFenced) and tip < MAX_TIP

  pure def anchorAfterCommit(m: WalMode, curAnchor: int, newTip: int): int =
    if (m == BuggyLaggingAnchor) curAnchor else newTip

  pure def fenceAfterTruncateFail(m: WalMode, curFenced: bool): bool =
    if (m == BuggyUnverifiedTruncate) curFenced else true

  pure def canStartupAccept(isTorn: bool, tip: int, anchor: int): bool =
    not(isTorn) and tip >= anchor

  // =========================================================================
  // Initialization
  // =========================================================================

  action init: bool = all {
    wal_tip' = 0,
    disk_anchor' = 0,
    acknowledged_tip' = 0,
    compacted_tip' = 0,
    compaction_count' = 0,
    ancestor_window_crossed' = false,
    wal_torn' = false,
    fenced' = false,
    mode' = INIT_MODE,
    crashed' = false,
    pending_reservation' = false,
    reopened_tip' = -1,
    reopen_status' = NoReopen,
    silent_rollback_observed' = false,
    accepted_append_after_torn' = false,
    last_action' = ActInit,
  }

  // =========================================================================
  // Transitions (Normal Custody Commits, Compaction, Faults, Rollback, Reopen)
  // =========================================================================

  // Append a nonce-reservation WAL record and acknowledge it to the caller.
  // In `FixedImmediateAnchor`, `disk_anchor` is atomically advanced before ack.
  // In `BuggyLaggingAnchor`, `disk_anchor` lags behind (deferred anchor write).
  action AppendWalReservation: bool = {
    val nextTip = wal_tip + 1
    all {
      canLiveWrite(crashed, fenced, wal_tip),
      not(pending_reservation),
      wal_tip' = nextTip,
      disk_anchor' = anchorAfterCommit(mode, disk_anchor, nextTip),
      acknowledged_tip' = nextTip,
      compacted_tip' = compacted_tip,
      compaction_count' = compaction_count,
      ancestor_window_crossed' = (ancestor_window_crossed or nextTip > ANCESTOR_WINDOW),
      wal_torn' = wal_torn,
      fenced' = fenced,
      mode' = mode,
      crashed' = crashed,
      pending_reservation' = true,
      reopened_tip' = reopened_tip,
      reopen_status' = reopen_status,
      silent_rollback_observed' = silent_rollback_observed,
      accepted_append_after_torn' = (accepted_append_after_torn or wal_torn),
      last_action' = ActAppendWalReservation,
    }
  }

  // Append a signing-resolution WAL record closing the pending reservation.
  action AppendWalResolution: bool = {
    val nextTip = wal_tip + 1
    all {
      canLiveWrite(crashed, fenced, wal_tip),
      pending_reservation,
      wal_tip' = nextTip,
      disk_anchor' = anchorAfterCommit(mode, disk_anchor, nextTip),
      acknowledged_tip' = nextTip,
      compacted_tip' = compacted_tip,
      compaction_count' = compaction_count,
      ancestor_window_crossed' = (ancestor_window_crossed or nextTip > ANCESTOR_WINDOW),
      wal_torn' = wal_torn,
      fenced' = fenced,
      mode' = mode,
      crashed' = crashed,
      pending_reservation' = false,
      reopened_tip' = reopened_tip,
      reopen_status' = reopen_status,
      silent_rollback_observed' = silent_rollback_observed,
      accepted_append_after_torn' = (accepted_append_after_torn or wal_torn),
      last_action' = ActAppendWalResolution,
    }
  }

  // Durable WAL compaction at a clean resolution boundary: folds live WAL tip
  // into a durable checkpoint while preserving external anchor dominance.
  action CompactWalCheckpoint: bool = all {
    not(crashed),
    not(fenced),
    not(wal_torn),
    not(pending_reservation),
    wal_tip > compacted_tip,
    wal_tip' = wal_tip,
    disk_anchor' = anchorAfterCommit(mode, disk_anchor, wal_tip),
    acknowledged_tip' = acknowledged_tip,
    compacted_tip' = wal_tip,
    compaction_count' = compaction_count + 1,
    ancestor_window_crossed' = (ancestor_window_crossed or wal_tip > ANCESTOR_WINDOW),
    wal_torn' = false,
    fenced' = fenced,
    mode' = mode,
    crashed' = crashed,
    pending_reservation' = false,
    reopened_tip' = reopened_tip,
    reopen_status' = reopen_status,
    silent_rollback_observed' = silent_rollback_observed,
    accepted_append_after_torn' = accepted_append_after_torn,
    last_action' = ActCompactWalCheckpoint,
  }

  // Short `pwrite` followed by verified `ftruncate + fdatasync + fstat == old_size`.
  // Returns definite pre-commit failure (`-1`): WAL stays intact, sink stays unfenced.
  action PartialWriteAndTruncateOk: bool = all {
    canLiveWrite(crashed, fenced, wal_tip),
    not(wal_torn),
    wal_tip' = wal_tip,
    disk_anchor' = disk_anchor,
    acknowledged_tip' = acknowledged_tip,
    compacted_tip' = compacted_tip,
    compaction_count' = compaction_count,
    ancestor_window_crossed' = ancestor_window_crossed,
    wal_torn' = false,
    fenced' = fenced,
    mode' = mode,
    crashed' = crashed,
    pending_reservation' = pending_reservation,
    reopened_tip' = reopened_tip,
    reopen_status' = reopen_status,
    silent_rollback_observed' = silent_rollback_observed,
    accepted_append_after_torn' = accepted_append_after_torn,
    last_action' = ActPartialWriteTruncateOk,
  }

  // Short `pwrite` followed by failed `ftruncate`, `fdatasync`, or `fstat` verify.
  // Leaves a torn trailing write on disk (`wal_torn = true`).
  // Fixed mode returns `-2` and MUST fence the sink immediately.
  // `BuggyUnverifiedTruncate` forgets to fence, allowing future appends over torn tail.
  action PartialWriteAndTruncateFail: bool = all {
    canLiveWrite(crashed, fenced, wal_tip),
    not(wal_torn),
    wal_tip' = wal_tip,
    disk_anchor' = disk_anchor,
    acknowledged_tip' = acknowledged_tip,
    compacted_tip' = compacted_tip,
    compaction_count' = compaction_count,
    ancestor_window_crossed' = ancestor_window_crossed,
    wal_torn' = true,
    fenced' = fenceAfterTruncateFail(mode, fenced),
    mode' = mode,
    crashed' = crashed,
    pending_reservation' = pending_reservation,
    reopened_tip' = reopened_tip,
    reopen_status' = reopen_status,
    silent_rollback_observed' = silent_rollback_observed,
    accepted_append_after_torn' = accepted_append_after_torn,
    last_action' = ActPartialWriteTruncateFail,
  }

  // WAL append (`pwrite` + `fdatasync`) succeeded on disk, then atomic `.anchor`
  // write failed. Caller receives an ambiguous-commit error (NOT acknowledged)
  // and the live sink is fenced immediately.
  action AnchorWriteFail: bool = all {
    canLiveWrite(crashed, fenced, wal_tip),
    not(wal_torn),
    wal_tip' = wal_tip + 1,
    disk_anchor' = disk_anchor,
    acknowledged_tip' = acknowledged_tip,
    compacted_tip' = compacted_tip,
    compaction_count' = compaction_count,
    ancestor_window_crossed' = (ancestor_window_crossed or (wal_tip + 1) > ANCESTOR_WINDOW),
    wal_torn' = false,
    fenced' = true,
    mode' = mode,
    crashed' = crashed,
    pending_reservation' = not(pending_reservation),
    reopened_tip' = reopened_tip,
    reopen_status' = reopen_status,
    silent_rollback_observed' = silent_rollback_observed,
    accepted_append_after_torn' = accepted_append_after_torn,
    last_action' = ActAnchorWriteFail,
  }

  // Abrupt `SIGKILL` crash: live process terminates without close-time flush.
  action CrashSigkill: bool = all {
    not(crashed),
    wal_tip' = wal_tip,
    disk_anchor' = disk_anchor,
    acknowledged_tip' = acknowledged_tip,
    compacted_tip' = compacted_tip,
    compaction_count' = compaction_count,
    ancestor_window_crossed' = ancestor_window_crossed,
    wal_torn' = wal_torn,
    fenced' = fenced,
    mode' = mode,
    crashed' = true,
    pending_reservation' = pending_reservation,
    reopened_tip' = reopened_tip,
    reopen_status' = NoReopen,
    silent_rollback_observed' = silent_rollback_observed,
    accepted_append_after_torn' = accepted_append_after_torn,
    last_action' = ActCrashSigkill,
  }

  // Offline rollback adversary: restores `wal.v3` to an older clean prefix
  // `target_tip < wal_tip` while leaving the separate `.anchor` intact.
  action JournalOnlyRollback(target_tip: int): bool = all {
    crashed,
    wal_tip > 0,
    target_tip >= 0,
    target_tip < wal_tip,
    wal_tip' = target_tip,
    disk_anchor' = disk_anchor,
    acknowledged_tip' = acknowledged_tip,
    compacted_tip' = compacted_tip,
    compaction_count' = compaction_count,
    ancestor_window_crossed' = ancestor_window_crossed,
    wal_torn' = false,
    fenced' = fenced,
    mode' = mode,
    crashed' = true,
    pending_reservation' = (target_tip % 2 == 1),
    reopened_tip' = reopened_tip,
    reopen_status' = NoReopen,
    silent_rollback_observed' = silent_rollback_observed,
    accepted_append_after_torn' = accepted_append_after_torn,
    last_action' = ActJournalOnlyRollback,
  }

  // Startup verification (`load_verified_disk_state`): cross-checks `wal.v3`
  // integrity and `wal_tip >= disk_anchor`. Fails closed on any torn WAL or
  // rollback below `disk_anchor`.
  action ReopenStartup: bool = {
    val ok = canStartupAccept(wal_torn, wal_tip, disk_anchor)
    all {
      crashed,
      reopen_status == NoReopen,
      wal_tip' = wal_tip,
      disk_anchor' = disk_anchor,
      acknowledged_tip' = acknowledged_tip,
      compacted_tip' = compacted_tip,
      compaction_count' = compaction_count,
      ancestor_window_crossed' = ancestor_window_crossed,
      wal_torn' = wal_torn,
      fenced' = if (ok) false else true,
      mode' = mode,
      crashed' = not(ok),
      pending_reservation' = pending_reservation,
      reopened_tip' = if (ok) wal_tip else reopened_tip,
      reopen_status' = if (ok) ReopenAccepted else ReopenRejected,
      silent_rollback_observed' = (silent_rollback_observed or (ok and (wal_tip < acknowledged_tip or wal_tip < compacted_tip))),
      accepted_append_after_torn' = accepted_append_after_torn,
      last_action' = if (ok) ActReopenAccepted else ActReopenRejected,
    }
  }

  action step: bool = {
    val rollbackTargets = if (crashed and wal_tip > 0) 0.to(wal_tip - 1) else Set()
    any {
      AppendWalReservation,
      AppendWalResolution,
      CompactWalCheckpoint,
      PartialWriteAndTruncateOk,
      PartialWriteAndTruncateFail,
      AnchorWriteFail,
      CrashSigkill,
      {
        nondet target_tip = rollbackTargets.oneOf()
        JournalOnlyRollback(target_tip)
      },
      ReopenStartup,
    }
  }

  // =========================================================================
  // Safety Invariants
  // =========================================================================

  // After `CrashSigkill` + `JournalOnlyRollback`, `ReopenStartup` MUST NEVER
  // accept a WAL prefix older than `acknowledged_tip` or `compacted_tip`.
  val NoSilentRollback: bool = and {
    not(crashed) implies (wal_tip >= acknowledged_tip and wal_tip >= compacted_tip),
    not(silent_rollback_observed),
  }

  // After `PartialWriteAndTruncateFail`, the sink MUST be fenced and MUST NEVER
  // accept another append over the torn WAL tail.
  val NoTornAppendAfterFault: bool = and {
    wal_torn implies fenced,
    not(accepted_append_after_torn),
  }

  // Separate external anchor always dominates every acknowledged commit and compaction.
  val AnchorDominatesAck: bool =
    disk_anchor >= acknowledged_tip and disk_anchor >= compacted_tip

  val SafetyInv: bool = and {
    NoSilentRollback,
    NoTornAppendAfterFault,
    AnchorDominatesAck,
    wal_tip >= 0,
    wal_tip <= MAX_TIP,
    compacted_tip >= 0,
    compacted_tip <= MAX_TIP,
    compaction_count >= 0,
    disk_anchor >= 0,
    acknowledged_tip >= 0,
  }

  // =========================================================================
  // Reachability Witnesses (confirm non-vacuity of every adversary/fault path)
  // =========================================================================

  val WitCommitPair: bool = last_action == ActAppendWalResolution and acknowledged_tip >= 2
  val WitTruncateOk: bool = last_action == ActPartialWriteTruncateOk
  val WitTruncateFailFenced: bool = last_action == ActPartialWriteTruncateFail and wal_torn and fenced
  val WitAnchorWriteFailFenced: bool = last_action == ActAnchorWriteFail and fenced
  val WitRollbackRejected: bool = last_action == ActReopenRejected and wal_tip < acknowledged_tip
  val WitCleanReopenAfterCrash: bool = last_action == ActReopenAccepted and reopened_tip >= 1
  val WitWindowCrossedAndCompacted: bool =
    ancestor_window_crossed and
    compaction_count >= 1 and
    compacted_tip >= ANCESTOR_WINDOW + 1 and
    disk_anchor >= compacted_tip
}

// ===========================================================================
// Positive Model (Fixed Immediate External Anchor + Verified Truncate Fencing)
// ===========================================================================
module CustodyWalAnchorSafe {
  import CustodyWalAnchorTypes.*
  import CustodyWalAnchorCore(INIT_MODE = FixedImmediateAnchor).*

  // Deterministic scenario: reservation -> resolution -> SIGKILL -> rollback -> REJECTED.
  run rollbackRejectedTest =
    init
      .then(AppendWalReservation)
      .then(AppendWalResolution)
      .then(CrashSigkill)
      .then(JournalOnlyRollback(0))
      .then(ReopenStartup)
      .expect(
        SafetyInv and
        reopen_status == ReopenRejected and
        crashed and
        fenced and
        disk_anchor == 2 and
        acknowledged_tip == 2
      )

  // Deterministic scenario: short write + verified truncate ok -> sink remains usable;
  // then short write + truncate fail -> sink is fenced and torn reopen is rejected.
  run truncateOkThenFailFencedTest =
    init
      .then(AppendWalReservation)
      .then(PartialWriteAndTruncateOk)
      .then(AppendWalResolution)
      .then(PartialWriteAndTruncateFail)
      .expect(SafetyInv and wal_torn and fenced and acknowledged_tip == 2)
      .then(CrashSigkill)
      .then(ReopenStartup)
      .expect(SafetyInv and reopen_status == ReopenRejected and crashed and fenced)

  // Deterministic scenario: anchor write failure fences sink without acknowledging
  // the uncommitted tip; clean reopen succeeds at wal_tip >= acknowledged_tip.
  run anchorWriteFailRecoveryTest =
    init
      .then(AppendWalReservation)
      .then(AnchorWriteFail)
      .expect(SafetyInv and fenced and wal_tip == 2 and disk_anchor == 1 and acknowledged_tip == 1)
      .then(CrashSigkill)
      .then(ReopenStartup)
      .expect(SafetyInv and reopen_status == ReopenAccepted and reopened_tip == 2)

  // Deterministic scenario (B-07): cross scaled ancestor window (`ANCESTOR_WINDOW + 1 = 4`),
  // compact durable checkpoint, then reject post-compaction rollback below compacted tip.
  run compactionCrossesWindowTest =
    init
      .then(AppendWalReservation)
      .then(AppendWalResolution)
      .then(AppendWalReservation)
      .then(AppendWalResolution)
      .then(CompactWalCheckpoint)
      .expect(
        SafetyInv and
        WitWindowCrossedAndCompacted and
        compacted_tip == 4 and
        disk_anchor == 4
      )
      .then(CrashSigkill)
      .then(JournalOnlyRollback(1))
      .then(ReopenStartup)
      .expect(SafetyInv and reopen_status == ReopenRejected and crashed and fenced)
}

// ===========================================================================
// Negative Control 1 (S:F-01 — Buggy Lagging External Anchor -> Silent Rollback)
// ===========================================================================
module CustodyWalAnchorBuggyLag {
  import CustodyWalAnchorTypes.*
  import CustodyWalAnchorCore(INIT_MODE = BuggyLaggingAnchor).*

  // Reproduces S:F-01 in 4 steps: AppendWalReservation -> CrashSigkill ->
  // JournalOnlyRollback(0) -> ReopenStartup silently accepts tip 0 < ack 1.
  run sf01SilentRollback4StepTest =
    init
      .then(AppendWalReservation)
      .then(CrashSigkill)
      .then(JournalOnlyRollback(0))
      .then(ReopenStartup)
      .expect(
        not(NoSilentRollback) and
        reopen_status == ReopenAccepted and
        reopened_tip == 0 and
        acknowledged_tip == 1
      )
}

// ===========================================================================
// Negative Control 2 (Buggy Unverified Truncate -> Unfenced Append Over Torn WAL)
// ===========================================================================
module CustodyWalAnchorBuggyTruncate {
  import CustodyWalAnchorTypes.*
  import CustodyWalAnchorCore(INIT_MODE = BuggyUnverifiedTruncate).*

  // Reproduces unverified truncate failure in 2 steps: PartialWriteAndTruncateFail
  // leaves sink unfenced, then AppendWalReservation writes over the torn WAL.
  run unverifiedTruncate2StepTest =
    init
      .then(PartialWriteAndTruncateFail)
      .expect(not(NoTornAppendAfterFault) and wal_torn and not(fenced))
      .then(AppendWalReservation)
      .expect(not(NoTornAppendAfterFault) and accepted_append_after_torn)
}
