///|
test "effect v4 concurrency bug classes DST (2000 seeded schedules + negative control)" {
  let s1 = @agentic_sim.run_effect_concurrency_dst(0xEFFE4C00UL, 2000)
  let s2 = @agentic_sim.run_effect_concurrency_dst(0xEFFE4C00UL, 2000)
  assert_eq(s1, s2)
  assert_eq(s1.violations, 0)
  assert_eq(s1.schedules_run, 2000)
  assert_true(s1.negative_control_caught)
}
