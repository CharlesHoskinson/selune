///|
/// Whitebox tests for dual-prelude `moon prove` Q16 Formal QA kernels.

///|
test "q16_tool_control_ok: returns 1 iff all 5 conditions hold, else 0" {
  assert_eq(q16_tool_control_ok(true, true, true, true, true), 1)
  assert_eq(q16_tool_control_ok(false, true, true, true, true), 0)
  assert_eq(q16_tool_control_ok(true, false, true, true, true), 0)
  assert_eq(q16_tool_control_ok(true, true, false, true, true), 0)
  assert_eq(q16_tool_control_ok(true, true, true, false, true), 0)
  assert_eq(q16_tool_control_ok(true, true, true, true, false), 0)
}

///|
test "q16_suite_verdict_code: returns 0 iff all 4 checks pass and uninstalled_falsely_credited == 0" {
  assert_eq(q16_suite_verdict_code(true, true, true, true, 0), 0)
  assert_eq(q16_suite_verdict_code(false, true, true, true, 0), 1)
  assert_eq(q16_suite_verdict_code(true, false, true, true, 0), 1)
  assert_eq(q16_suite_verdict_code(true, true, false, true, 0), 1)
  assert_eq(q16_suite_verdict_code(true, true, true, false, 0), 1)
  assert_eq(q16_suite_verdict_code(true, true, true, true, 1), 1)
  assert_eq(q16_suite_verdict_code(true, true, true, true, -1), 1)
}

///|
test "q16_uninstalled_tool_policy: rejects (!is_installed && claimed_positive)" {
  assert_true(q16_uninstalled_tool_policy(true, true))
  assert_true(q16_uninstalled_tool_policy(true, false))
  assert_true(q16_uninstalled_tool_policy(false, false))
  assert_false(q16_uninstalled_tool_policy(false, true))
}

///|
test "q16_installed_coverage_complete and q16_control_receipt_admissible" {
  assert_true(q16_installed_coverage_complete(10, 10, 0, 0))
  assert_false(q16_installed_coverage_complete(10, 9, 1, 0))
  assert_false(q16_installed_coverage_complete(10, 9, 0, 1))
  assert_false(q16_installed_coverage_complete(9, 9, 0, 0))
  assert_true(
    q16_control_receipt_admissible(true, true, true, true, true, true, true),
  )
  assert_false(
    q16_control_receipt_admissible(false, true, true, true, true, true, true),
  )
  assert_false(
    q16_control_receipt_admissible(true, true, false, true, true, true, true),
  )
}
