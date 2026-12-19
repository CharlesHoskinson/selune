///|
/// Silverfire Q13 stage-scoped candidate queue scheduler with retry cap (`Q13-32`,
/// `Q13-33`), Stage 4a/4b split gating (`Q13-14`, `Q13-41`), and Erratum E2
/// consecutive-candidate `tool-error` streak tracking (`Q13-34`, `Q13-45..47`).
/// Directly governed by dual-prelude proved kernels in `hoskinson/agentic_queue/proofs`.

///|
#derive(Eq, Debug)
pub(all) struct PipelineQueuedCandidate {
  candidate_id : String
  stage_code : Int32 // 1..7 (4 = Stage 4a, 5 = Stage 4b, 7 = Stage 6)
  seams : Array[String]
  attempts_used : Int32
  rejected_retry_exhausted : Bool
}

///|
pub struct PipelineStageQueue {
  active_stage_code : Int32
  stage4a_done : Bool
  mut consecutive_tool_error_candidates : Int32
  mut checker_fault_opened : Bool
  queued : Array[PipelineQueuedCandidate]
}

///|
pub fn PipelineStageQueue::new(
  active_stage_code~ : Int32,
  stage4a_done? : Bool = false,
) -> PipelineStageQueue {
  let clamped = if active_stage_code < 1 {
    1
  } else if active_stage_code > 7 {
    7
  } else {
    active_stage_code
  }
  {
    active_stage_code: clamped,
    stage4a_done,
    consecutive_tool_error_candidates: 0,
    checker_fault_opened: false,
    queued: [],
  }
}

///|
/// Q13-14, Q13-41: Enqueue a candidate ONLY when `@kproofs.q13_queue_stage_accepts_enqueue`
/// permits it (blocks Stage 4b enqueue whenever `stage4a_done == false`).
pub fn PipelineStageQueue::enqueue_candidate(
  self : PipelineStageQueue,
  candidate_id : String,
  target_stage_code : Int32,
  seams : Array[String],
) -> Result[Unit, String] {
  if target_stage_code < 1 || target_stage_code > 7 {
    return Err("Q13 invalid pipeline stage code: " + target_stage_code.to_string())
  }
  if !@kproofs.q13_queue_stage_accepts_enqueue(
      self.active_stage_code,
      target_stage_code,
      self.stage4a_done,
    ) {
    return Err(
      "Q13-14/Q13-41 queue refused candidate '" +
      candidate_id +
      "' for stage " +
      target_stage_code.to_string() +
      " (active=" +
      self.active_stage_code.to_string() +
      ", stage4a_done=" +
      self.stage4a_done.to_string() +
      ")",
    )
  }
  self.queued.push({
    candidate_id,
    stage_code: target_stage_code,
    seams,
    attempts_used: 0,
    rejected_retry_exhausted: false,
  })
  Ok(())
}

///|
/// Q13-32, Q13-33, Q13-34, Q13-45: Record one evaluation attempt for a queued
/// candidate, enforcing retry cap 2 (3 attempts max) and updating the Erratum E2
/// consecutive distinct candidate `tool-error` streak upon candidate completion.
/// Returns `(should_retry, rejected_retry_exhausted, opened_checker_fault)`.
pub fn PipelineStageQueue::record_attempt(
  self : PipelineStageQueue,
  candidate_id : String,
  outcome : @rt.EvidenceStatus,
) -> Result[(Bool, Bool, Bool), String] {
  let mut idx = -1
  for i in 0..<self.queued.length() {
    if self.queued[i].candidate_id == candidate_id {
      idx = i
      break
    }
  }
  if idx < 0 {
    return Err("candidate not found in pipeline stage queue: " + candidate_id)
  }
  let cur = self.queued[idx]
  let next_attempts = if cur.attempts_used >= 3 {
    3
  } else {
    cur.attempts_used + 1
  }
  let is_retryable = outcome == @rt.ToolError || outcome == @rt.Timeout
  let may_retry = @kproofs.q13_queue_may_retry_candidate(
    next_attempts, is_retryable,
  )
  if may_retry {
    self.queued[idx] = { ..cur, attempts_used: next_attempts }
    return Ok((true, false, false))
  }
  // Candidate finished (either definitive verdict or 3rd retryable attempt exhausted)
  let exhausted = is_retryable && next_attempts >= 3
  let finished_tool_error = outcome == @rt.ToolError
  let prev_streak = if self.consecutive_tool_error_candidates < 0 {
    0
  } else if self.consecutive_tool_error_candidates > 3 {
    3
  } else {
    self.consecutive_tool_error_candidates
  }
  let next_streak = @kproofs.q13_queue_next_e2_streak(
    prev_streak, finished_tool_error,
  )
  self.consecutive_tool_error_candidates = next_streak
  let opened_now = next_streak >= 3
  if opened_now {
    self.checker_fault_opened = true
  }
  self.queued[idx] = {
    ..cur,
    attempts_used: next_attempts,
    rejected_retry_exhausted: exhausted,
  }
  Ok((false, exhausted, opened_now))
}
