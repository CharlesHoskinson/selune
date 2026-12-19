///|
test "Q13 queue scheduling enforces 4a/4b split, retry cap 2, and E2 3-candidate streak + reset" {
  // Q13-14 / Q13-41: Stage 4b enqueue blocked while stage4a_done=false
  let q_blocked = PipelineStageQueue::new(active_stage_code=5, stage4a_done=false)
  assert_true(q_blocked.enqueue_candidate("perf-1", 5, ["s1"]) is Err(_))
  // Allowed once stage4a_done=true
  let q_ok = PipelineStageQueue::new(active_stage_code=5, stage4a_done=true)
  assert_true(q_ok.enqueue_candidate("perf-1", 5, ["s1"]) is Ok(_))

  // Q13-32 / Q13-33 / Q13-46: 3 tool-error attempts on 1 candidate -> streak=1, NO fault
  let q = PipelineStageQueue::new(active_stage_code=4, stage4a_done=false)
  q.enqueue_candidate("c1", 4, ["a"]).unwrap()
  assert_eq(q.record_attempt("c1", @rt.ToolError).unwrap(), (true, false, false))
  assert_eq(q.record_attempt("c1", @rt.ToolError).unwrap(), (true, false, false))
  assert_eq(q.record_attempt("c1", @rt.ToolError).unwrap(), (false, true, false))
  assert_eq(q.consecutive_tool_error_candidates, 1)
  assert_false(q.checker_fault_opened)

  // Q13-45: non-tool-error candidate resets streak to 0
  q.enqueue_candidate("c2", 4, ["b"]).unwrap()
  assert_eq(q.record_attempt("c2", @rt.Failed).unwrap(), (false, false, false))
  assert_eq(q.consecutive_tool_error_candidates, 0)

  // Q13-34 / Q13-47: 3 consecutive distinct candidates exhausting tool-error open fault
  for cid in ["e1", "e2", "e3"] {
    q.enqueue_candidate(cid, 4, ["x"]).unwrap()
    let _ = q.record_attempt(cid, @rt.ToolError).unwrap()
    let _ = q.record_attempt(cid, @rt.ToolError).unwrap()
    let (_, exh, opened) = q.record_attempt(cid, @rt.ToolError).unwrap()
    assert_true(exh)
    if cid == "e3" {
      assert_true(opened)
    } else {
      assert_false(opened)
    }
  }
  assert_eq(q.consecutive_tool_error_candidates, 3)
  assert_true(q.checker_fault_opened)
}
