///|
test "verified conservation kernel rejects Int64 overflow and wraparound" {
  let max_i64 = 9223372036854775807L
  let min_i64 = -9223372036854775808L

  assert_eq(@kernel.checked_add_i64(max_i64, 1L), None)
  assert_eq(@kernel.checked_add_i64(min_i64, -1L), None)
  assert_eq(@kernel.checked_add_i64(min_i64, min_i64), None)
  assert_eq(@kernel.checked_add_i64(max_i64, -max_i64), Some(0L))
  assert_eq(@kernel.checked_add_i64(min_i64, max_i64), Some(-1L))

  assert_eq(@kernel.checked_neg_i64(min_i64), None)
  assert_eq(@kernel.checked_neg_i64(max_i64), Some(-max_i64))
  assert_eq(@kernel.checked_neg_i64(0L), Some(0L))

  // Two Int64.min_value wrap to 0 in two's complement but MUST NOT be balanced!
  assert_eq(@kernel.is_balanced_pair(min_i64, min_i64), false)
  assert_eq(@kernel.is_balanced_pair(max_i64, -max_i64), true)
  assert_eq(@kernel.is_balanced_pair(100L, -100L), true)
  assert_eq(@kernel.is_balanced_pair(100L, -90L), false)

  assert_eq(@kernel.apply_balanced_step(0L, 5000L), 0L)
  assert_eq(@kernel.apply_balanced_step(0L, max_i64), 0L)
  assert_eq(@kernel.apply_posting_pair(0L, 1250L, -1250L), 0L)
  assert_eq(@kernel.apply_posting_pair(0L, max_i64, -max_i64), 0L)
  assert_eq(@kernel.apply_delta(max_i64, 1L), None)
  assert_eq(@kernel.apply_delta(100L, -40L), Some(60L))
}
