///|
/// Dual-prelude `moon prove` verified Q13 pipeline queue scheduling, retry cap,
/// and Erratum E2 consecutive-candidate streak kernels (`hoskinson/agentic_queue/proofs`).

///|
/// Q13-01, Q13-14, Q13-41: Refuse enqueueing Stage 4b (`5`) candidates while
/// Stage 4a (`4`) has not reached `done`, and require candidate target stage to
/// match active stage.
pub fn q13_queue_stage_accepts_enqueue(
  active_stage_code : Int32,
  target_stage_code : Int32,
  stage4a_done : Bool,
) -> Bool where {
  proof_require: 1 <= active_stage_code &&
  active_stage_code <= 7 &&
  1 <= target_stage_code &&
  target_stage_code <= 7,
  proof_ensure: res => {
    (if target_stage_code == 5 && !stage4a_done { !res } else { true }) &&
    (if active_stage_code != target_stage_code { !res } else { true }) &&
    res ==
    (
      active_stage_code == target_stage_code &&
      (target_stage_code != 5 || stage4a_done)
    )
  },
} {
  active_stage_code == target_stage_code &&
  (target_stage_code != 5 || stage4a_done)
}

///|
/// Q13-32, Q13-33, Q13-34, Q13-45 (Erratum E2): Update consecutive distinct
/// candidate `tool-error` streak when a candidate completes (`0..3`).
pub fn q13_queue_next_e2_streak(
  prev_streak : Int32,
  finished_with_tool_error : Bool,
) -> Int32 where {
  proof_require: 0 <= prev_streak && prev_streak <= 3,
  proof_ensure: res => {
    0 <= res &&
    res <= 3 &&
    (if !finished_with_tool_error { res == 0 } else { true }) &&
    (if finished_with_tool_error && prev_streak < 3 {
      res == prev_streak + 1
    } else {
      true
    }) &&
    (if finished_with_tool_error && prev_streak == 3 { res == 3 } else { true })
  },
} {
  if !finished_with_tool_error {
    0
  } else if prev_streak < 3 {
    prev_streak + 1
  } else {
    3
  }
}

///|
/// Q13-32, Q13-33: Per-candidate retry gate (`attempts_so_far` in `1..3`).
/// Returns `true` iff another retry on the exact same inputs is permitted.
pub fn q13_queue_may_retry_candidate(
  attempts_so_far : Int32,
  is_retryable : Bool,
) -> Bool where {
  proof_require: 1 <= attempts_so_far && attempts_so_far <= 3,
  proof_ensure: res => {
    (if !is_retryable { !res } else { true }) &&
    (if attempts_so_far >= 3 { !res } else { true }) &&
    res == (is_retryable && attempts_so_far < 3)
  },
} {
  is_retryable && attempts_so_far < 3
}

///|
test "q13 queue proof kernels match runtime contracts" {
  assert_true(q13_queue_stage_accepts_enqueue(4, 4, false))
  assert_false(q13_queue_stage_accepts_enqueue(5, 5, false))
  assert_true(q13_queue_stage_accepts_enqueue(5, 5, true))
  assert_false(q13_queue_stage_accepts_enqueue(4, 5, true))
  assert_eq(q13_queue_next_e2_streak(0, true), 1)
  assert_eq(q13_queue_next_e2_streak(2, true), 3)
  assert_eq(q13_queue_next_e2_streak(2, false), 0)
  assert_true(q13_queue_may_retry_candidate(1, true))
  assert_true(q13_queue_may_retry_candidate(2, true))
  assert_false(q13_queue_may_retry_candidate(3, true))
  assert_false(q13_queue_may_retry_candidate(1, false))
}
