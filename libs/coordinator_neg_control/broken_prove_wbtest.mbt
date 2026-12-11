///|
test "The mutant outputs violate the intended contracts at concrete inputs" {
  let (_, idle, queue) = broken_backfill_drops_saturation(0, 3, 1)
  assert_true(queue > 0 && idle > 2)
  assert_true(broken_ram_budget_overflows_i32(1, 1073741824, 0))
  assert_false(1073741824 <= 0)
}
