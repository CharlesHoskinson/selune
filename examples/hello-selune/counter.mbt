///|
/// Overflow-checked signed 64-bit addition returning `None` on overflow/underflow.
pub fn checked_add(a : Int64, b : Int64) -> Int64? where {
  proof_ensure: res => match res {
    Some(v) => add_in_range(a, b) && v == a + b
    None => !add_in_range(a, b)
  },
} {
  if b >= 0L {
    if a > 9223372036854775807L - b {
      None
    } else {
      Some(a + b)
    }
  } else if a < (-9223372036854775807L - 1L) - b {
    None
  } else {
    Some(a + b)
  }
}

///|
/// Bounded escrow deposit: requires `0 <= balance <= cap`, rejects non-positive
/// or over-capacity amounts without wraparound, and guarantees the post-state stays in bounds.
pub fn checked_deposit(
  balance : Int64,
  amount : Int64,
  cap : Int64,
) -> Int64? where {
  proof_require: valid_bounds(balance, cap),
  proof_ensure: res => match res {
    Some(next) =>
      can_deposit(balance, amount, cap) &&
      valid_bounds(next, cap) &&
      next == balance + amount
    None => !can_deposit(balance, amount, cap)
  },
} {
  if amount <= 0L || amount > cap - balance {
    None
  } else {
    Some(balance + amount)
  }
}

///|
/// Bounded escrow withdrawal: requires `0 <= balance <= cap`, rejects non-positive
/// or overdraft amounts, and guarantees `0 <= next <= cap`.
pub fn checked_withdraw(
  balance : Int64,
  amount : Int64,
  cap : Int64,
) -> Int64? where {
  proof_require: valid_bounds(balance, cap),
  proof_ensure: res => match res {
    Some(next) =>
      can_withdraw(balance, amount, cap) &&
      valid_bounds(next, cap) &&
      next == balance - amount
    None => !can_withdraw(balance, amount, cap)
  },
} {
  if amount <= 0L || amount > balance {
    None
  } else {
    Some(balance - amount)
  }
}

///|
/// Checked atomic escrow transfer between two bounded accounts.
/// Guarantees both post-balances remain within `[0, cap]` and total value is conserved.
pub fn checked_escrow_transfer(
  from_bal : Int64,
  to_bal : Int64,
  amount : Int64,
  cap : Int64,
) -> (Int64, Int64)? where {
  proof_require: valid_bounds(from_bal, cap) &&
    valid_bounds(to_bal, cap) &&
    add_in_range(from_bal, to_bal),
  proof_ensure: res => match res {
    Some((next_from, next_to)) =>
      valid_bounds(next_from, cap) &&
      valid_bounds(next_to, cap) &&
      conserves_total(from_bal, to_bal, next_from, next_to)
    None => true
  },
} {
  match checked_withdraw(from_bal, amount, cap) {
    None => None
    Some(next_from) =>
      match checked_deposit(to_bal, amount, cap) {
        None => None
        Some(next_to) => Some((next_from, next_to))
      }
  }
}

///|
/// Immutable bounded escrow counter built atop the proved arithmetic kernel.
#derive(Eq, Debug)
pub struct EscrowCounter {
  balance : Int64
  capacity : Int64
}

///|
pub fn EscrowCounter::new(capacity : Int64) -> EscrowCounter? {
  if capacity < 0L {
    None
  } else {
    Some({ balance: 0L, capacity })
  }
}

///|
pub fn EscrowCounter::balance(self : EscrowCounter) -> Int64 {
  self.balance
}

///|
pub fn EscrowCounter::capacity(self : EscrowCounter) -> Int64 {
  self.capacity
}

///|
pub fn EscrowCounter::deposit(
  self : EscrowCounter,
  amount : Int64,
) -> EscrowCounter? {
  if self.balance < 0L || self.balance > self.capacity {
    return None
  }
  match checked_deposit(self.balance, amount, self.capacity) {
    Some(next) => Some({ balance: next, capacity: self.capacity })
    None => None
  }
}

///|
pub fn EscrowCounter::withdraw(
  self : EscrowCounter,
  amount : Int64,
) -> EscrowCounter? {
  if self.balance < 0L || self.balance > self.capacity {
    return None
  }
  match checked_withdraw(self.balance, amount, self.capacity) {
    Some(next) => Some({ balance: next, capacity: self.capacity })
    None => None
  }
}
