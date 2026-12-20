///|
/// Whitebox tests for dual-prelude `moon prove` Q16 Formal QA Bridge kernels.

///|
test "q16_bridge kernels: control pair, uninstalled policy, manifest verdict" {
  assert_eq(q16_bridge_control_pair_ok(true, true, true, true), 1)
  assert_eq(q16_bridge_control_pair_ok(false, true, true, true), 0)
  assert_eq(q16_bridge_control_pair_ok(true, false, true, true), 0)
  assert_eq(q16_bridge_control_pair_ok(true, true, false, true), 0)
  assert_eq(q16_bridge_control_pair_ok(true, true, true, false), 0)

  assert_true(q16_bridge_uninstalled_policy_ok(false, false, false))
  assert_false(q16_bridge_uninstalled_policy_ok(false, true, false))
  assert_false(q16_bridge_uninstalled_policy_ok(false, false, true))
  assert_true(q16_bridge_uninstalled_policy_ok(true, true, true))

  assert_eq(q16_bridge_manifest_verdict_code(true, 10, 0, 0, true, 0, 0), 0)
  assert_eq(q16_bridge_manifest_verdict_code(false, 10, 0, 0, true, 0, 0), 1)
  assert_eq(q16_bridge_manifest_verdict_code(true, 9, 1, 0, true, 0, 0), 1)
  assert_eq(q16_bridge_manifest_verdict_code(true, 10, 0, 1, true, 0, 0), 1)
  assert_eq(q16_bridge_manifest_verdict_code(true, 10, 0, 0, false, 0, 0), 1)
  assert_eq(q16_bridge_manifest_verdict_code(true, 10, 0, 0, true, 1, 0), 1)
  assert_eq(q16_bridge_manifest_verdict_code(true, 10, 0, 0, true, 0, 1), 1)
}
