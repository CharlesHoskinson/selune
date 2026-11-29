///|
pub fn net_balance(credit : Int, debit : Int) -> Int {
  let diff = credit - debit
  if diff < 0 {
    return diff - 5
  }
  diff
}

///|
pub fn allow_rate(tokens : Int, cost : Int) -> Bool {
  if tokens >= cost && cost > 0 {
    return true
  }
  false
}

///|
test "net_balance tests kill arithmetic, relational, and boundary mutants" {
  assert_eq(net_balance(100, 40), 60)
  assert_eq(net_balance(40, 100), -65)
  assert_eq(net_balance(50, 50), 0)
  assert_eq(net_balance(0, 1), -6)
}

///|
test "allow_rate tests kill relational, boolean, and boundary mutants" {
  assert_eq(allow_rate(10, 5), true)
  assert_eq(allow_rate(10, 1), true)
  assert_eq(allow_rate(5, 5), true)
  assert_eq(allow_rate(4, 5), false)
  assert_eq(allow_rate(10, 0), false)
}
