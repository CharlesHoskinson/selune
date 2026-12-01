///|
/// Serial reference oracle, schedule-independent conformance replay (`SCR-033`),
/// genuinely distinct `ParallelPrecheck` pipeline (`RB-26`), and measured
/// speculation admission gate (`SCR-034`, `RB-26`).

///|
/// Canonical observables compared across serial, parallel-precheck, and
/// speculative schedules (`SCR-033`, `SCR-038`).
#derive(Eq, Debug)
pub(all) struct ExecutionObservables {
  accepted : Bool
  rejected_reason : @ct.ProtocolErrorCode?
  rejected_at_slot : Int?
  ordered_result_bytes : Array[Bytes]
  total_gas : Int64
  receipts : Array[TxReceipt]
  state_root : @ct.Digest32
  receipt_root : @ct.Digest32
}

///|
/// Pure serial reference fold over checked transactions in block order (`RB-25`: checked gas).
pub fn[P : LedgerProfile] serial_reference_fold(
  profile : P,
  precheck_ctx : PrecheckContext,
  parent_store : StateStore,
  txs : Array[CheckedTx],
) -> ExecutionObservables {
  let staged = parent_store.clone()
  let receipts : Array[TxReceipt] = []
  let ordered_results : Array[Bytes] = []
  let mut total_gas = 0L
  for i = 0; i < txs.length(); i = i + 1 {
    let tx = txs[i]
    let (effect, _, _, _, _) = evaluate_checked_tx(profile, tx, staged)
    let next_total = match checked_add_nonneg_i64(total_gas, effect.gas) {
      None =>
        return {
          accepted: false,
          rejected_reason: Some(@ct.ProtocolErrorCode::OutOfGas),
          rejected_at_slot: Some(i),
          ordered_result_bytes: ordered_results,
          total_gas,
          receipts,
          state_root: parent_store.state_root(),
          receipt_root: compute_receipt_root(receipts),
        }
      Some(t) => t
    }
    if next_total > precheck_ctx.block_gas_cap {
      return {
        accepted: false,
        rejected_reason: Some(@ct.ProtocolErrorCode::OutOfGas),
        rejected_at_slot: Some(i),
        ordered_result_bytes: ordered_results,
        total_gas,
        receipts,
        state_root: parent_store.state_root(),
        receipt_root: compute_receipt_root(receipts),
      }
    }
    staged.apply_writes(effect.writes)
    total_gas = next_total
    let rcpt : TxReceipt = {
      slot: i,
      tx_id: tx.tx_id(),
      payload_digest: tx.payload_digest(),
      outcome: effect.outcome,
      error_code: effect.error_code,
      gas_charged: effect.gas,
      result_bytes: effect.result_bytes,
    }
    receipts.push(rcpt)
    ordered_results.push(effect.result_bytes)
  }
  {
    accepted: true,
    rejected_reason: None,
    rejected_at_slot: None,
    ordered_result_bytes: ordered_results,
    total_gas,
    receipts,
    state_root: staged.state_root(),
    receipt_root: compute_receipt_root(receipts),
  }
}

///|
/// Conformance comparison verdict (`SCR-033`).
#derive(Eq, Debug)
pub(all) enum ConformanceVerdict {
  Matched
  Diverged(first_divergent_slot~ : Int, field~ : String, detail~ : String)
}

///|
/// Compares candidate observables against serial reference observables,
/// reporting the exact first divergent slot/field on mismatch (`SCR-033`).
pub fn compare_observables(
  expected : ExecutionObservables,
  actual : ExecutionObservables,
) -> ConformanceVerdict {
  let min_rcpts = if expected.receipts.length() < actual.receipts.length() {
    expected.receipts.length()
  } else {
    actual.receipts.length()
  }
  for i = 0; i < min_rcpts; i = i + 1 {
    if expected.receipts[i] != actual.receipts[i] {
      return ConformanceVerdict::Diverged(
        first_divergent_slot=i,
        field="receipt",
        detail="receipt_mismatch_at_slot_" + i.to_string(),
      )
    }
    if expected.ordered_result_bytes[i] != actual.ordered_result_bytes[i] {
      return ConformanceVerdict::Diverged(
        first_divergent_slot=i,
        field="result_bytes",
        detail="result_bytes_mismatch_at_slot_" + i.to_string(),
      )
    }
  }
  if expected.receipts.length() != actual.receipts.length() {
    return ConformanceVerdict::Diverged(
      first_divergent_slot=min_rcpts,
      field="receipt_count",
      detail="expected=" +
      expected.receipts.length().to_string() +
      ",actual=" +
      actual.receipts.length().to_string(),
    )
  }
  if expected.accepted != actual.accepted {
    return ConformanceVerdict::Diverged(
      first_divergent_slot=expected.rejected_at_slot.unwrap_or(min_rcpts),
      field="accepted",
      detail="expected=" +
      expected.accepted.to_string() +
      ",actual=" +
      actual.accepted.to_string(),
    )
  }
  if expected.rejected_reason != actual.rejected_reason ||
    expected.rejected_at_slot != actual.rejected_at_slot {
    return ConformanceVerdict::Diverged(
      first_divergent_slot=expected.rejected_at_slot.unwrap_or(min_rcpts),
      field="rejected_reason",
      detail="rejection_metadata_mismatch",
    )
  }
  if expected.total_gas != actual.total_gas {
    return ConformanceVerdict::Diverged(
      first_divergent_slot=min_rcpts,
      field="total_gas",
      detail="expected=" +
      expected.total_gas.to_string() +
      ",actual=" +
      actual.total_gas.to_string(),
    )
  }
  if expected.receipt_root != actual.receipt_root {
    return ConformanceVerdict::Diverged(
      first_divergent_slot=min_rcpts,
      field="receipt_root",
      detail="receipt_root_mismatch",
    )
  }
  if expected.state_root != actual.state_root {
    return ConformanceVerdict::Diverged(
      first_divergent_slot=min_rcpts,
      field="state_root",
      detail="state_root_mismatch",
    )
  }
  ConformanceVerdict::Matched
}

///|
/// Explicit scheduler action recorded for deterministic replay (`SCR-033`, `RB-26`).
#derive(Eq, Debug)
pub(all) enum ScheduleEvent {
  PrecheckLaneComplete(
    lane_id~ : Int,
    worker_count~ : Int,
    verified_slots~ : Int,
    lane_digest~ : @ct.Digest32
  )
  Dispatch(slot~ : Int, peer_id~ : String)
  CompleteSlot(slot~ : Int)
  CancelSlot(slot~ : Int)
  TimeoutSlot(slot~ : Int, elapsed_ms~ : Int64)
  QuiesceAllDraining
  DeliverDuplicateForSlot(slot~ : Int)
  AdvanceCursor
  CrashRestart
  SealAndPublish
}

///|
/// Per-event snapshot captured during replay (`SCR-033`).
#derive(Eq, Debug)
pub(all) struct TraceStep {
  event_index : Int
  cursor : Int
  phase : CoordinatorPhase
  staged_gas : Int64
  receipt_count : Int
  budget_invariants_ok : Bool
}

///|
/// Supported execution modes (`SCR-033`, `SCR-034`, `RB-26`):
/// `ParallelPrecheck(workers)` executes a partitioned multi-lane precheck with
/// cryptographic per-lane digest commitments verified during replay before
/// serial cursor evaluation.
#derive(Eq, Debug)
pub(all) enum ExecutionMode {
  Serial
  ParallelPrecheck(Int)
  SpeculativeInOrder(Int)
  SpeculativeReverse(Int)
  SpeculativeWithFaults(Int)
}

///|
/// Saved schedule replay inputs, event log, observables, and observed telemetry (`SCR-033`, `RB-26`).
#derive(Debug)
pub struct ScheduleReplayResult {
  mode : ExecutionMode
  events : Array[ScheduleEvent]
  trace : Array[TraceStep]
  observables : ExecutionObservables
  all_budget_invariants_ok : Bool
  reused_count : Int
  fallback_count : Int
  discarded_replies : Int
  operational_event_count : Int
  precheck_lanes_used : Int
  precheck_lane_digests : Array[@ct.Digest32]
  ed25519_verifications : Int
  actual_eval_calls : Int
  actual_state_reads : Int
  actual_state_writes : Int
  peak_reserved_items : Int
  peak_reserved_bytes : Int
  peak_reserved_snapshots : Int
  peak_reserved_work : Int64
  published : Bool
}

///|
/// Replays an exact sequence of `ScheduleEvent`s against `Coordinator[P]` +
/// `BlockWriter`, verifying per-lane `PrecheckLaneComplete` digests and
/// capturing per-step trace snapshots and budget invariants (`SCR-033`, `RB-26`).
pub fn[P : LedgerProfile] replay_schedule(
  mode : ExecutionMode,
  coordinator_id : Int64,
  profile : P,
  precheck_ctx : PrecheckContext,
  artifact_digest : @ct.Digest32,
  parent_store : StateStore,
  txs : Array[CheckedTx],
  limits : SchedulerLimits,
  events : Array[ScheduleEvent],
  precheck_lanes_used? : Int = 1,
  ed25519_verifications? : Int = 0,
) -> Result[ScheduleReplayResult, @ct.ProtocolErrorCode] {
  let coord = match
    Coordinator::new(
      coordinator_id, profile, precheck_ctx, artifact_digest, parent_store, txs,
      limits,
    ) {
    Ok(c) => c
    Err(code) => return Err(code)
  }
  let writer = BlockWriter::new(parent_store)
  let live_tickets : Map[Int, WorkerTicket] = Map([])
  let draining_tickets : Array[WorkerTicket] = []
  let completed_replies : Map[Int, WorkerReply] = Map([])
  let verified_precheck_lanes : Map[Int, @ct.Digest32] = Map([])
  let verified_precheck_slots : Map[Int, Bool] = Map([])
  let verified_lane_digests : Array[@ct.Digest32] = []
  let trace : Array[TraceStep] = []
  let mut all_ok = true
  let mut rejected_at_slot : Int? = None
  let mut published = false
  let required_parallel_lanes : Int? = match mode {
    ExecutionMode::ParallelPrecheck(w) => Some(if w < 1 { 1 } else { w })
    _ => None
  }

  for idx = 0; idx < events.length(); idx = idx + 1 {
    let ev = events[idx]
    match ev {
      ScheduleEvent::PrecheckLaneComplete(
        lane_id~,
        worker_count~,
        verified_slots~,
        lane_digest~
      ) => {
        let w = if worker_count < 1 { 1 } else { worker_count }
        match required_parallel_lanes {
          Some(req_w) =>
            if w != req_w {
              return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
            }
          None => ()
        }
        if lane_id < 0 || lane_id >= w {
          return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
        }
        if verified_precheck_lanes.contains(lane_id) {
          return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
        }
        let (expected_slots, expected_digest) = compute_expected_lane_digest(
          txs, w, lane_id,
        )
        if expected_slots.length() != verified_slots ||
          expected_digest != lane_digest {
          return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
        }
        verified_precheck_lanes[lane_id] = lane_digest
        verified_lane_digests.push(lane_digest)
        for s in expected_slots {
          verified_precheck_slots[s] = true
        }
      }
      ScheduleEvent::Dispatch(slot~, peer_id~) =>
        match coord.dispatch_speculation(slot, peer_id) {
          Ok(ticket) => live_tickets[slot] = ticket
          Err(_) => ()
        }
      ScheduleEvent::CompleteSlot(slot~) =>
        match live_tickets.get(slot) {
          Some(ticket) => {
            let reply = coord.execute_worker(ticket)
            let _ = coord.deliver_reply(reply)
            completed_replies[slot] = reply
            live_tickets.remove(slot)
          }
          None => ()
        }
      ScheduleEvent::CancelSlot(slot~) =>
        match live_tickets.get(slot) {
          Some(ticket) =>
            if coord.cancel_worker(ticket) {
              draining_tickets.push(ticket)
              live_tickets.remove(slot)
            }
          None => ()
        }
      ScheduleEvent::TimeoutSlot(slot~, elapsed_ms~) =>
        match live_tickets.get(slot) {
          Some(ticket) => {
            let reply = WorkerReply::faulted(
              ticket,
              WorkerFault::WallClockTimeout(elapsed_ms~),
            )
            let _ = coord.deliver_reply(reply)
            draining_tickets.push(ticket)
            live_tickets.remove(slot)
          }
          None => ()
        }
      ScheduleEvent::QuiesceAllDraining => {
        for t in draining_tickets {
          let _ = coord.confirm_worker_quiescence(t)
        }
        draining_tickets.clear()
      }
      ScheduleEvent::DeliverDuplicateForSlot(slot~) =>
        match completed_replies.get(slot) {
          Some(reply) => {
            let _ = coord.deliver_reply(reply)
          }
          None => ()
        }
      ScheduleEvent::AdvanceCursor => {
        match required_parallel_lanes {
          Some(_) =>
            if coord.cursor() < txs.length() &&
              !verified_precheck_slots.contains(coord.cursor()) {
              return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
            }
          None => ()
        }
        match coord.advance_cursor() {
          AdvanceOutcome::BlockRejectedOverGas(slot~, ..) =>
            rejected_at_slot = Some(slot)
          _ => ()
        }
      }
      ScheduleEvent::CrashRestart => {
        for _, t in live_tickets {
          draining_tickets.push(t)
        }
        live_tickets.clear()
        coord.crash_restart()
        rejected_at_slot = None
      }
      ScheduleEvent::SealAndPublish =>
        match coord.seal() {
          Ok(block) =>
            match writer.publish(block) {
              PublishOutcome::Published(_) => published = true
              _ => ()
            }
          Err(_) => ()
        }
    }
    let inv_ok = coord.check_budget_invariants()
    if !inv_ok {
      all_ok = false
    }
    trace.push({
      event_index: idx,
      cursor: coord.cursor(),
      phase: coord.phase(),
      staged_gas: coord.staged_gas(),
      receipt_count: coord.receipts().length(),
      budget_invariants_ok: inv_ok,
    })
  }

  match required_parallel_lanes {
    Some(req_w) =>
      if verified_precheck_lanes.length() != req_w ||
        verified_precheck_slots.length() != txs.length() {
        return Err(@ct.ProtocolErrorCode::BoundaryMismatch)
      }
    None => ()
  }

  let rcpts = coord.receipts()
  let result_bytes : Array[Bytes] = []
  for r in rcpts {
    result_bytes.push(r.result_bytes)
  }
  let (accepted, rejected_reason, final_root) = match coord.phase() {
    CoordinatorPhase::Sealed => (true, None, writer.durable_root())
    CoordinatorPhase::Applying =>
      if coord.cursor() == txs.length() {
        (true, None, coord.staged_store_snapshot().state_root())
      } else {
        (
          false,
          Some(@ct.ProtocolErrorCode::BoundaryMismatch),
          parent_store.state_root(),
        )
      }
    CoordinatorPhase::Rejected(code) =>
      (false, Some(code), parent_store.state_root())
  }
  let observables : ExecutionObservables = {
    accepted,
    rejected_reason,
    rejected_at_slot,
    ordered_result_bytes: result_bytes,
    total_gas: coord.staged_gas(),
    receipts: rcpts,
    state_root: final_root,
    receipt_root: compute_receipt_root(rcpts),
  }
  Ok({
    mode,
    events: events.copy(),
    trace,
    observables,
    all_budget_invariants_ok: all_ok,
    reused_count: coord.reused_count(),
    fallback_count: coord.fallback_count(),
    discarded_replies: coord.discarded_replies(),
    operational_event_count: coord.operational_events().length(),
    precheck_lanes_used,
    precheck_lane_digests: verified_lane_digests,
    ed25519_verifications,
    actual_eval_calls: coord.actual_eval_calls(),
    actual_state_reads: coord.actual_state_reads(),
    actual_state_writes: coord.actual_state_writes(),
    peak_reserved_items: coord.peak_reserved_items(),
    peak_reserved_bytes: coord.peak_reserved_bytes(),
    peak_reserved_snapshots: coord.peak_reserved_snapshots(),
    peak_reserved_work: coord.peak_reserved_work(),
    published,
  })
}

///|
/// Builds a deterministic schedule event list for the given `ExecutionMode`
/// bound to the concrete per-lane digests of `txs` (`RB-26`).
pub fn build_schedule_events(
  mode : ExecutionMode,
  txs : Array[CheckedTx],
) -> Array[ScheduleEvent] {
  let tx_count = txs.length()
  let events : Array[ScheduleEvent] = []
  match mode {
    ExecutionMode::Serial => {
      for _i = 0; _i < tx_count; _i = _i + 1 {
        events.push(ScheduleEvent::AdvanceCursor)
      }
      events.push(ScheduleEvent::SealAndPublish)
    }
    ExecutionMode::ParallelPrecheck(workers) => {
      let w = if workers < 1 { 1 } else { workers }
      let mut lane = w - 1
      while lane >= 0 {
        let (slots, lane_digest) = compute_expected_lane_digest(txs, w, lane)
        events.push(
          ScheduleEvent::PrecheckLaneComplete(
            lane_id=lane,
            worker_count=w,
            verified_slots=slots.length(),
            lane_digest~,
          ),
        )
        lane = lane - 1
      }
      for _i = 0; _i < tx_count; _i = _i + 1 {
        events.push(ScheduleEvent::AdvanceCursor)
      }
      events.push(ScheduleEvent::SealAndPublish)
    }
    ExecutionMode::SpeculativeInOrder(workers) => {
      let w = if workers < 1 { 1 } else { workers }
      let mut base = 0
      while base < tx_count {
        let end = if base + w < tx_count { base + w } else { tx_count }
        for s = base; s < end; s = s + 1 {
          events.push(
            ScheduleEvent::Dispatch(
              slot=s,
              peer_id="peer-" + (s % w).to_string(),
            ),
          )
        }
        for s = base; s < end; s = s + 1 {
          events.push(ScheduleEvent::CompleteSlot(slot=s))
        }
        for _s = base; _s < end; _s = _s + 1 {
          events.push(ScheduleEvent::AdvanceCursor)
        }
        base = end
      }
      events.push(ScheduleEvent::SealAndPublish)
    }
    ExecutionMode::SpeculativeReverse(workers) => {
      let w = if workers < 1 { 1 } else { workers }
      let mut base = 0
      while base < tx_count {
        let end = if base + w < tx_count { base + w } else { tx_count }
        for s = base; s < end; s = s + 1 {
          events.push(
            ScheduleEvent::Dispatch(
              slot=s,
              peer_id="peer-" + (s % w).to_string(),
            ),
          )
        }
        let mut s = end - 1
        while s >= base {
          events.push(ScheduleEvent::CompleteSlot(slot=s))
          s = s - 1
        }
        for _k = base; _k < end; _k = _k + 1 {
          events.push(ScheduleEvent::AdvanceCursor)
        }
        base = end
      }
      events.push(ScheduleEvent::SealAndPublish)
    }
    ExecutionMode::SpeculativeWithFaults(workers) => {
      let w = if workers < 1 { 1 } else { workers }
      if tx_count > 0 {
        events.push(ScheduleEvent::Dispatch(slot=0, peer_id="peer-0"))
        if tx_count > 1 {
          events.push(ScheduleEvent::Dispatch(slot=1, peer_id="peer-1"))
          events.push(ScheduleEvent::TimeoutSlot(slot=1, elapsed_ms=250L))
        }
        events.push(ScheduleEvent::CancelSlot(slot=0))
        events.push(ScheduleEvent::CrashRestart)
        events.push(ScheduleEvent::QuiesceAllDraining)
      }
      let mut base = 0
      while base < tx_count {
        let end = if base + w < tx_count { base + w } else { tx_count }
        for s = base; s < end; s = s + 1 {
          events.push(
            ScheduleEvent::Dispatch(
              slot=s,
              peer_id="peer-" + (s % w).to_string(),
            ),
          )
        }
        let mut s = end - 1
        while s >= base {
          events.push(ScheduleEvent::CompleteSlot(slot=s))
          events.push(ScheduleEvent::DeliverDuplicateForSlot(slot=s))
          s = s - 1
        }
        for _k = base; _k < end; _k = _k + 1 {
          events.push(ScheduleEvent::AdvanceCursor)
        }
        base = end
      }
      events.push(ScheduleEvent::SealAndPublish)
    }
  }
  events
}

///|
fn build_events_from_lane_reports(
  lanes : Array[PrecheckLaneReport],
  worker_count : Int,
  tx_count : Int,
) -> Array[ScheduleEvent] {
  let w = if worker_count < 1 { 1 } else { worker_count }
  let events : Array[ScheduleEvent] = []
  for lr in lanes {
    events.push(
      ScheduleEvent::PrecheckLaneComplete(
        lane_id=lr.lane_id,
        worker_count=w,
        verified_slots=lr.slots_checked.length(),
        lane_digest=lr.lane_digest,
      ),
    )
  }
  for _i = 0; _i < tx_count; _i = _i + 1 {
    events.push(ScheduleEvent::AdvanceCursor)
  }
  events.push(ScheduleEvent::SealAndPublish)
  events
}

///|
/// Runs an `ExecutionMode` end-to-end starting from raw transactions, exercising
/// distinct precheck pipelines for `Serial` (sequential 1-lane) vs
/// `ParallelPrecheck(w)` (partitioned multi-lane precheck + cryptographic
/// per-lane digest verification on replay) vs `Speculative*(w)` (`RB-26`).
pub fn[P : LedgerProfile] run_raw_execution_mode(
  mode : ExecutionMode,
  coordinator_id : Int64,
  profile : P,
  precheck_ctx : PrecheckContext,
  artifact_digest : @ct.Digest32,
  parent_store : StateStore,
  raw_txs : Array[RawTx],
  limits : SchedulerLimits,
) -> Result[ScheduleReplayResult, @ct.ProtocolErrorCode] {
  match mode {
    ExecutionMode::Serial => {
      let checked = match public_precheck_batch(raw_txs, precheck_ctx) {
        Ok(arr) => arr
        Err(_) => return Err(@ct.ProtocolErrorCode::UnauthorizedOperation)
      }
      let events = build_schedule_events(mode, checked)
      replay_schedule(
        mode,
        coordinator_id,
        profile,
        precheck_ctx,
        artifact_digest,
        parent_store,
        checked,
        limits,
        events,
        precheck_lanes_used=1,
        ed25519_verifications=checked.length(),
      )
    }
    ExecutionMode::ParallelPrecheck(w) => {
      let out = match public_precheck_parallel_lanes(raw_txs, precheck_ctx, w) {
        Ok(o) => o
        Err(_) => return Err(@ct.ProtocolErrorCode::UnauthorizedOperation)
      }
      let events = build_events_from_lane_reports(
        out.lanes,
        w,
        out.checked.length(),
      )
      replay_schedule(
        mode,
        coordinator_id,
        profile,
        precheck_ctx,
        artifact_digest,
        parent_store,
        out.checked,
        limits,
        events,
        precheck_lanes_used=out.lanes.length(),
        ed25519_verifications=out.total_ed25519_verifications,
      )
    }
    ExecutionMode::SpeculativeInOrder(w)
    | ExecutionMode::SpeculativeReverse(w)
    | ExecutionMode::SpeculativeWithFaults(w) => {
      let out = match public_precheck_parallel_lanes(raw_txs, precheck_ctx, w) {
        Ok(o) => o
        Err(_) => return Err(@ct.ProtocolErrorCode::UnauthorizedOperation)
      }
      let events = build_schedule_events(mode, out.checked)
      replay_schedule(
        mode,
        coordinator_id,
        profile,
        precheck_ctx,
        artifact_digest,
        parent_store,
        out.checked,
        limits,
        events,
        precheck_lanes_used=out.lanes.length(),
        ed25519_verifications=out.total_ed25519_verifications,
      )
    }
  }
}

///|
/// Runs an `ExecutionMode` over already-prechecked transactions. For
/// `ParallelPrecheck(w)`, runs lane-partitioned digest verification via
/// `verify_checked_txs_parallel_lanes` and verifies every per-lane commitment
/// during replay (`RB-26`).
pub fn[P : LedgerProfile] run_execution_mode(
  mode : ExecutionMode,
  coordinator_id : Int64,
  profile : P,
  precheck_ctx : PrecheckContext,
  artifact_digest : @ct.Digest32,
  parent_store : StateStore,
  txs : Array[CheckedTx],
  limits : SchedulerLimits,
) -> Result[ScheduleReplayResult, @ct.ProtocolErrorCode] {
  match mode {
    ExecutionMode::ParallelPrecheck(w) => {
      let lanes = match verify_checked_txs_parallel_lanes(txs, precheck_ctx, w) {
        Ok(ls) => ls
        Err(code) => return Err(code)
      }
      let events = build_events_from_lane_reports(lanes, w, txs.length())
      replay_schedule(
        mode,
        coordinator_id,
        profile,
        precheck_ctx,
        artifact_digest,
        parent_store,
        txs,
        limits,
        events,
        precheck_lanes_used=lanes.length(),
        ed25519_verifications=0,
      )
    }
    _ => {
      let lanes_used = match mode {
        ExecutionMode::Serial => 1
        ExecutionMode::SpeculativeInOrder(w)
        | ExecutionMode::SpeculativeReverse(w)
        | ExecutionMode::SpeculativeWithFaults(w) => if w < 1 { 1 } else { w }
        ExecutionMode::ParallelPrecheck(_) => 1
      }
      let events = build_schedule_events(mode, txs)
      replay_schedule(
        mode,
        coordinator_id,
        profile,
        precheck_ctx,
        artifact_digest,
        parent_store,
        txs,
        limits,
        events,
        precheck_lanes_used=lanes_used,
        ed25519_verifications=0,
      )
    }
  }
}

///|
/// Finds the first event index where two replay traces diverge (`SCR-033`).
pub fn find_first_divergent_trace_step(
  expected_trace : Array[TraceStep],
  actual_trace : Array[TraceStep],
) -> Int? {
  let min_len = if expected_trace.length() < actual_trace.length() {
    expected_trace.length()
  } else {
    actual_trace.length()
  }
  for i = 0; i < min_len; i = i + 1 {
    if expected_trace[i] != actual_trace[i] {
      return Some(i)
    }
  }
  if expected_trace.length() != actual_trace.length() {
    return Some(min_len)
  }
  None
}

///|
/// ============================================================================
/// Speculation Admission Gate: Policy Bounds Over Caller-Supplied Samples +
/// Live Observed Execution Parity & Evaluation Counts (`SCR-034`, `RB-26`)
/// ============================================================================
#derive(Eq, Debug)
pub(all) enum WorkloadClass {
  Independent
  Mixed
  HotKey
}

///|
pub(all) struct WorkloadCase {
  name : String
  workload_class : WorkloadClass
  parent_store : StateStore
  precheck_ctx : PrecheckContext
  raw_txs : Array[RawTx]
}

///|
/// Caller-supplied benchmark timing & memory inputs for a workload case (`RB-26`).
/// Accepts harness or fixture timing samples directly without synthesizing
/// timings from self-declared `work_units`; all timing fields must be positive.
#derive(Eq, Debug)
pub(all) struct MeasuredBenchmarkSample {
  case_name : String
  serial_elapsed_ns : Int64
  precheck_elapsed_ns : Int64
  speculative_elapsed_ns : Int64
  serial_p99_ns : Int64
  speculative_p99_ns : Int64
  peak_rss_bytes : Int
}

///|
/// Policy threshold recorded BEFORE measurement (`SCR-034`).
#derive(Eq, Debug)
pub(all) struct SpeculationPolicy {
  policy_id : String
  corpus_digest : @ct.Digest32
  require_schedule_parity : Bool
  require_resource_bounds : Bool
  min_throughput_speedup_bps : Int
  max_tail_latency_ratio_bps : Int
  max_memory_high_water_bytes : Int
  max_fallback_fraction_bps : Int
  max_redundant_work_bps : Int
}

///|
/// Computes a canonical corpus digest BEFORE running gate measurements (`SCR-034`).
pub fn compute_corpus_digest(cases : Array[WorkloadCase]) -> @ct.Digest32 {
  let chunks : Array[Bytes] = [u32_be_bytes(cases.length())]
  for c in cases {
    chunks.push(@utf8.encode(c.name))
    let cls_tag = match c.workload_class {
      WorkloadClass::Independent => 1
      WorkloadClass::Mixed => 2
      WorkloadClass::HotKey => 3
    }
    chunks.push(u32_be_bytes(cls_tag))
    chunks.push(c.parent_store.state_root().to_bytes())
    chunks.push(u32_be_bytes(c.raw_txs.length()))
    for r in c.raw_txs {
      chunks.push(canonical_encode_tx_signing_bytes(r, c.precheck_ctx))
    }
  }
  sha256_domain("selune.v030.speculation_corpus.v1", chunks)
}

///|
#derive(Eq, Debug)
pub(all) struct WorkloadMetrics {
  name : String
  workload_class : WorkloadClass
  tx_count : Int
  serial_elapsed_ns : Int64
  precheck_elapsed_ns : Int64
  speculative_elapsed_ns : Int64
  throughput_vs_serial_bps : Int
  throughput_vs_precheck_bps : Int
  tail_latency_serial_ns : Int64
  tail_latency_speculative_ns : Int64
  tail_latency_ratio_bps : Int
  memory_high_water_bytes : Int
  reused_slots : Int
  fallback_slots : Int
  actual_eval_calls : Int
  fallback_fraction_bps : Int
  redundant_work_bps : Int
  schedule_parity_passed : Bool
  resource_bounds_passed : Bool
}

///|
#derive(Eq, Debug)
pub(all) enum GateFailureReason {
  CorpusDigestMismatch
  MissingOrInvalidMeasurement(case_name~ : String)
  ScheduleParityFailed(case_name~ : String)
  ResourceBoundsFailed(case_name~ : String)
  InsufficientThroughput(actual_bps~ : Int, required_bps~ : Int)
  TailLatencyExceeded(actual_bps~ : Int, max_bps~ : Int)
  MemoryHighWaterExceeded(actual_bytes~ : Int, max_bytes~ : Int)
  FallbackFractionExceeded(actual_bps~ : Int, max_bps~ : Int)
  RedundantWorkExceeded(actual_bps~ : Int, max_bps~ : Int)
}

///|
#derive(Eq, Debug)
pub(all) struct SpeculationGateReport {
  policy_id : String
  corpus_digest : @ct.Digest32
  worker_count : Int
  cases : Array[WorkloadMetrics]
  aggregate_throughput_vs_serial_bps : Int
  aggregate_throughput_vs_precheck_bps : Int
  worst_tail_latency_ratio_bps : Int
  peak_memory_high_water_bytes : Int
  aggregate_fallback_fraction_bps : Int
  aggregate_redundant_work_bps : Int
}

///|
#derive(Eq, Debug)
pub(all) enum SpeculationGateDecision {
  AdmitSpeculative(SpeculationGateReport)
  UseOrderedBaseline(
    selected_mode~ : ExecutionMode,
    reasons~ : Array[GateFailureReason],
    report~ : SpeculationGateReport
  )
}

///|
const I32_MAX_I64 : Int64 = 2147483647L

///|
const I32_MAX : Int = 2147483647

///|
/// Computes exact `floor((r * 10000) / den)` for `0 <= r < den <= I64_MAX`
/// using overflow-free unsigned 64-bit doubling (`2 * den < 2^64`).
fn scale_remainder_bps(r : Int64, den : Int64) -> Int64 {
  if r <= 0L {
    return 0L
  }
  if r <= I64_MAX / 10000L {
    return r * 10000L / den
  }
  let d = den.reinterpret_as_uint64()
  let mut cur_q = 0UL
  let mut cur_r = r.reinterpret_as_uint64()
  let mut acc_q = 0UL
  let mut acc_r = 0UL
  let mut m = 10000
  while m > 0 {
    if (m & 1) == 1 {
      acc_q = acc_q + cur_q
      acc_r = acc_r + cur_r
      if acc_r >= d {
        acc_r = acc_r - d
        acc_q = acc_q + 1UL
      }
    }
    cur_q = cur_q + cur_q
    cur_r = cur_r + cur_r
    if cur_r >= d {
      cur_r = cur_r - d
      cur_q = cur_q + 1UL
    }
    m = m >> 1
  }
  acc_q.reinterpret_as_int64()
}

///|
/// Overflow-safe, truncation-free basis-points ratio `floor((num * 10000) / den)`
/// (`RB-26`). Saturates to `Int::max_value` (`2147483647`) instead of wrapping
/// `Int64` or truncating to 32-bit `Int`.
pub fn bps_ratio(num : Int64, den : Int64) -> Int {
  if num <= 0L || den <= 0L {
    return 0
  }
  let q = num / den
  if q > I32_MAX_I64 / 10000L {
    return I32_MAX
  }
  let r = num % den
  let rem_bps = scale_remainder_bps(r, den)
  let total = q * 10000L + rem_bps
  if total >= I32_MAX_I64 {
    I32_MAX
  } else {
    total.to_int()
  }
}

///|
fn find_measurement_for_case(
  samples : Array[MeasuredBenchmarkSample],
  name : String,
) -> MeasuredBenchmarkSample? {
  for s in samples {
    if s.case_name == name {
      return Some(s)
    }
  }
  None
}

///|
/// Evaluates caller-supplied benchmark samples (`measurements`: harness/fixture
/// timing inputs) against `policy` thresholds while executing live `Serial`,
/// `ParallelPrecheck(w)`, and `SpeculativeReverse(w)` runs to verify schedule
/// parity, budget invariants, and actual observed evaluation/fallback counts
/// (`SCR-034`, `RB-26`). Never synthesizes timings from self-declared `work_units`.
pub fn[P : LedgerProfile] evaluate_speculation_gate(
  policy : SpeculationPolicy,
  profile : P,
  artifact_digest : @ct.Digest32,
  corpus : Array[WorkloadCase],
  measurements : Array[MeasuredBenchmarkSample],
  worker_count : Int,
  limits : SchedulerLimits,
) -> SpeculationGateDecision {
  let w = if worker_count < 1 { 1 } else { worker_count }
  let actual_corpus_digest = compute_corpus_digest(corpus)
  let failures : Array[GateFailureReason] = []
  if actual_corpus_digest != policy.corpus_digest {
    failures.push(GateFailureReason::CorpusDigestMismatch)
  }

  let metrics : Array[WorkloadMetrics] = []
  let mut sum_serial_ns = 0L
  let mut sum_precheck_ns = 0L
  let mut sum_spec_ns = 0L
  let mut worst_tail_bps = 0
  let mut peak_mem = 0
  let mut total_slots = 0
  let mut total_fallbacks = 0
  let mut total_useful_evals = 0
  let mut total_actual_evals = 0

  for idx = 0; idx < corpus.length(); idx = idx + 1 {
    let c = corpus[idx]
    let sample = match find_measurement_for_case(measurements, c.name) {
      None => {
        failures.push(
          GateFailureReason::MissingOrInvalidMeasurement(case_name=c.name),
        )
        continue
      }
      Some(s) =>
        if s.serial_elapsed_ns <= 0L ||
          s.precheck_elapsed_ns <= 0L ||
          s.speculative_elapsed_ns <= 0L ||
          s.serial_p99_ns <= 0L ||
          s.speculative_p99_ns <= 0L ||
          s.peak_rss_bytes < 0 {
          failures.push(
            GateFailureReason::MissingOrInvalidMeasurement(case_name=c.name),
          )
          continue
        } else {
          s
        }
    }
    let serial_res = match
      run_raw_execution_mode(
        ExecutionMode::Serial,
        500L + idx.to_int64() * 10L,
        profile,
        c.precheck_ctx,
        artifact_digest,
        c.parent_store,
        c.raw_txs,
        limits,
      ) {
      Ok(r) => r
      Err(_) => {
        failures.push(GateFailureReason::ScheduleParityFailed(case_name=c.name))
        continue
      }
    }
    let precheck_res = match
      run_raw_execution_mode(
        ExecutionMode::ParallelPrecheck(w),
        1000L + idx.to_int64() * 10L,
        profile,
        c.precheck_ctx,
        artifact_digest,
        c.parent_store,
        c.raw_txs,
        limits,
      ) {
      Ok(r) => r
      Err(_) => {
        failures.push(GateFailureReason::ScheduleParityFailed(case_name=c.name))
        continue
      }
    }
    let spec_res = match
      run_raw_execution_mode(
        ExecutionMode::SpeculativeReverse(w),
        2000L + idx.to_int64() * 10L,
        profile,
        c.precheck_ctx,
        artifact_digest,
        c.parent_store,
        c.raw_txs,
        limits,
      ) {
      Ok(r) => r
      Err(_) => {
        failures.push(GateFailureReason::ScheduleParityFailed(case_name=c.name))
        continue
      }
    }
    let parity_ok = compare_observables(
        serial_res.observables,
        precheck_res.observables,
      ) ==
      ConformanceVerdict::Matched &&
      compare_observables(serial_res.observables, spec_res.observables) ==
      ConformanceVerdict::Matched
    let bounds_ok = precheck_res.all_budget_invariants_ok &&
      spec_res.all_budget_invariants_ok
    if policy.require_schedule_parity && !parity_ok {
      failures.push(GateFailureReason::ScheduleParityFailed(case_name=c.name))
    }
    if policy.require_resource_bounds && !bounds_ok {
      failures.push(GateFailureReason::ResourceBoundsFailed(case_name=c.name))
    }

    let tail_bps = bps_ratio(sample.speculative_p99_ns, sample.serial_p99_ns)
    let coord_mem = spec_res.peak_reserved_bytes +
      spec_res.peak_reserved_snapshots * 64
    let mem_hw = if sample.peak_rss_bytes > coord_mem {
      sample.peak_rss_bytes
    } else {
      coord_mem
    }
    let slot_count = spec_res.reused_count + spec_res.fallback_count
    let fb_bps = if slot_count > 0 {
      bps_ratio(spec_res.fallback_count.to_int64(), slot_count.to_int64())
    } else {
      0
    }
    // Redundant work measured strictly from ACTUAL extra `evaluate_tx` calls observed!
    let extra_evals = if spec_res.actual_eval_calls > slot_count {
      spec_res.actual_eval_calls - slot_count
    } else {
      0
    }
    let red_bps = if slot_count > 0 {
      bps_ratio(extra_evals.to_int64(), slot_count.to_int64())
    } else {
      0
    }

    sum_serial_ns = checked_add_nonneg_i64(
      sum_serial_ns,
      sample.serial_elapsed_ns,
    ).unwrap_or(I64_MAX)
    sum_precheck_ns = checked_add_nonneg_i64(
      sum_precheck_ns,
      sample.precheck_elapsed_ns,
    ).unwrap_or(I64_MAX)
    sum_spec_ns = checked_add_nonneg_i64(
      sum_spec_ns,
      sample.speculative_elapsed_ns,
    ).unwrap_or(I64_MAX)
    if tail_bps > worst_tail_bps {
      worst_tail_bps = tail_bps
    }
    if mem_hw > peak_mem {
      peak_mem = mem_hw
    }
    total_slots = total_slots + slot_count
    total_fallbacks = total_fallbacks + spec_res.fallback_count
    total_useful_evals = total_useful_evals + slot_count
    total_actual_evals = total_actual_evals + spec_res.actual_eval_calls

    metrics.push({
      name: c.name,
      workload_class: c.workload_class,
      tx_count: c.raw_txs.length(),
      serial_elapsed_ns: sample.serial_elapsed_ns,
      precheck_elapsed_ns: sample.precheck_elapsed_ns,
      speculative_elapsed_ns: sample.speculative_elapsed_ns,
      throughput_vs_serial_bps: bps_ratio(
        sample.serial_elapsed_ns,
        sample.speculative_elapsed_ns,
      ),
      throughput_vs_precheck_bps: bps_ratio(
        sample.precheck_elapsed_ns,
        sample.speculative_elapsed_ns,
      ),
      tail_latency_serial_ns: sample.serial_p99_ns,
      tail_latency_speculative_ns: sample.speculative_p99_ns,
      tail_latency_ratio_bps: tail_bps,
      memory_high_water_bytes: mem_hw,
      reused_slots: spec_res.reused_count,
      fallback_slots: spec_res.fallback_count,
      actual_eval_calls: spec_res.actual_eval_calls,
      fallback_fraction_bps: fb_bps,
      redundant_work_bps: red_bps,
      schedule_parity_passed: parity_ok,
      resource_bounds_passed: bounds_ok,
    })
  }

  let agg_vs_serial = bps_ratio(sum_serial_ns, sum_spec_ns)
  let agg_vs_precheck = bps_ratio(sum_precheck_ns, sum_spec_ns)
  let agg_fb_bps = if total_slots > 0 {
    bps_ratio(total_fallbacks.to_int64(), total_slots.to_int64())
  } else {
    0
  }
  let agg_extra_evals = if total_actual_evals > total_useful_evals {
    total_actual_evals - total_useful_evals
  } else {
    0
  }
  let agg_red_bps = if total_useful_evals > 0 {
    bps_ratio(agg_extra_evals.to_int64(), total_useful_evals.to_int64())
  } else {
    0
  }

  if agg_vs_serial < policy.min_throughput_speedup_bps {
    failures.push(
      GateFailureReason::InsufficientThroughput(
        actual_bps=agg_vs_serial,
        required_bps=policy.min_throughput_speedup_bps,
      ),
    )
  }
  if worst_tail_bps > policy.max_tail_latency_ratio_bps {
    failures.push(
      GateFailureReason::TailLatencyExceeded(
        actual_bps=worst_tail_bps,
        max_bps=policy.max_tail_latency_ratio_bps,
      ),
    )
  }
  if peak_mem > policy.max_memory_high_water_bytes {
    failures.push(
      GateFailureReason::MemoryHighWaterExceeded(
        actual_bytes=peak_mem,
        max_bytes=policy.max_memory_high_water_bytes,
      ),
    )
  }
  if agg_fb_bps > policy.max_fallback_fraction_bps {
    failures.push(
      GateFailureReason::FallbackFractionExceeded(
        actual_bps=agg_fb_bps,
        max_bps=policy.max_fallback_fraction_bps,
      ),
    )
  }
  if agg_red_bps > policy.max_redundant_work_bps {
    failures.push(
      GateFailureReason::RedundantWorkExceeded(
        actual_bps=agg_red_bps,
        max_bps=policy.max_redundant_work_bps,
      ),
    )
  }

  let report : SpeculationGateReport = {
    policy_id: policy.policy_id,
    corpus_digest: actual_corpus_digest,
    worker_count: w,
    cases: metrics,
    aggregate_throughput_vs_serial_bps: agg_vs_serial,
    aggregate_throughput_vs_precheck_bps: agg_vs_precheck,
    worst_tail_latency_ratio_bps: worst_tail_bps,
    peak_memory_high_water_bytes: peak_mem,
    aggregate_fallback_fraction_bps: agg_fb_bps,
    aggregate_redundant_work_bps: agg_red_bps,
  }
  if failures.is_empty() {
    SpeculationGateDecision::AdmitSpeculative(report)
  } else {
    SpeculationGateDecision::UseOrderedBaseline(
      selected_mode=ExecutionMode::ParallelPrecheck(w),
      reasons=failures,
      report~,
    )
  }
}
