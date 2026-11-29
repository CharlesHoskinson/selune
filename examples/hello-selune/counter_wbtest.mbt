///|
test "checked_add detects Int64 overflow and underflow without wraparound" {
  let max_i64 = 9223372036854775807L
  let min_i64 = -9223372036854775807L - 1L
  assert_eq(checked_add(40L, 2L), Some(42L))
  assert_eq(checked_add(max_i64, 1L), None)
  assert_eq(checked_add(min_i64, -1L), None)
  assert_eq(checked_add(max_i64, min_i64), Some(-1L))
}

///|
test "checked_deposit enforces capacity bounds and rejects non-positive amounts" {
  let max_i64 = 9223372036854775807L
  assert_eq(checked_deposit(10L, 15L, 25L), Some(25L))
  assert_eq(checked_deposit(10L, 16L, 25L), None)
  assert_eq(checked_deposit(10L, 0L, 25L), None)
  assert_eq(checked_deposit(10L, -5L, 25L), None)
  // Overflow boundary at Int64.max_value
  assert_eq(checked_deposit(max_i64 - 5L, 5L, max_i64), Some(max_i64))
  assert_eq(checked_deposit(max_i64 - 5L, 6L, max_i64), None)
}

///|
test "checked_withdraw prevents overdraft and rejects non-positive amounts" {
  assert_eq(checked_withdraw(25L, 10L, 100L), Some(15L))
  assert_eq(checked_withdraw(25L, 25L, 100L), Some(0L))
  assert_eq(checked_withdraw(25L, 26L, 100L), None)
  assert_eq(checked_withdraw(25L, 0L, 100L), None)
  assert_eq(checked_withdraw(25L, -1L, 100L), None)
}

///|
test "checked_escrow_transfer conserves total value and rejects out-of-bounds steps" {
  assert_eq(checked_escrow_transfer(60L, 20L, 25L, 100L), Some((35L, 45L)))
  // Overdraft rejected atomically
  assert_eq(checked_escrow_transfer(10L, 20L, 15L, 100L), None)
  // Recipient capacity overflow rejected atomically
  assert_eq(checked_escrow_transfer(60L, 90L, 15L, 100L), None)
}

///|
test "EscrowCounter immutable transitions preserve invariants" {
  assert_eq(EscrowCounter::new(-1L), None)
  let c0 = EscrowCounter::new(100L).unwrap()
  assert_eq(c0.balance(), 0L)
  assert_eq(c0.capacity(), 100L)
  let c1 = c0.deposit(40L).unwrap()
  assert_eq(c1.balance(), 40L)
  // Failed deposit does not alter c1
  assert_eq(c1.deposit(61L), None)
  let c2 = c1.withdraw(15L).unwrap()
  assert_eq(c2.balance(), 25L)
  assert_eq(c2.withdraw(26L), None)
}
