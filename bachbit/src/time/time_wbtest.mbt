///|
test "whitebox: checked_add_i64 and checked_mul_i64 overflow boundaries" {
  assert_eq(checked_add_i64(I64_MAX, 1L), None)
  assert_eq(checked_add_i64(-I64_MAX, -1L), None)
  assert_eq(checked_add_i64(100L, -42L), Some(58L))
  assert_eq(checked_mul_i64(I64_MAX, 2L), None)
  assert_eq(checked_mul_i64(I64_MIN, -1L), None)
  assert_eq(checked_mul_i64(3037000500L, 3037000500L), None)
  assert_eq(checked_mul_i64(3037000499L, 3037000499L), Some(9223372030926249001L))
}

///|
test "whitebox: cross-target deterministic hash_time_unit stability" {
  let t0 = Rat::zero()
  let t1 = Rat::of(1L, 3L)
  let t2 = Rat::of(-5L, 7L)
  let h0 = hash_time_unit(t0, 0UL)
  let h1 = hash_time_unit(t1, 0UL)
  let h2 = hash_time_unit(t2, 42UL)
  assert_true(h0 >= 0.0 && h0 < 1.0)
  assert_true(h1 >= 0.0 && h1 < 1.0)
  assert_true(h2 >= 0.0 && h2 < 1.0)
  assert_eq(h0, hash_time_unit(t0, 0UL))
  assert_eq(h1, hash_time_unit(t1, 0UL))
  assert_eq(h2, hash_time_unit(t2, 42UL))
  // Different seeds or times diverge
  assert_true(h0 != hash_time_unit(t0, 1UL))
  assert_true(h0 != h1)
}
