///|
/// Overflow-checked signed 64-bit addition returning `None` on overflow/underflow.
pub fn checked_add_i64(a : Int64, b : Int64) -> Int64? where {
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
/// Overflow-checked signed 64-bit negation (rejects `Int64.min_value`).
pub fn checked_neg_i64(x : Int64) -> Int64? where {
  proof_ensure: res => match res {
    Some(v) => neg_in_range(x) && v == -x
    None => !neg_in_range(x)
  },
} {
  if x <= -9223372036854775807L - 1L {
    None
  } else {
    Some(-x)
  }
}

///|
/// Checked single-account balance update used by `Ledger::post`.
pub fn apply_delta(balance : Int64, delta : Int64) -> Int64? where {
  proof_ensure: res => match res {
    Some(v) => add_in_range(balance, delta) && v == balance + delta
    None => !add_in_range(balance, delta)
  },
} {
  checked_add_i64(balance, delta)
}

///|
/// Decides exact mathematical balance of a two-posting pair without wraparound.
/// Explicitly rejects `(-9223372036854775808L, -9223372036854775808L)`.
pub fn is_balanced_pair(debit : Int64, credit : Int64) -> Bool where {
  proof_ensure: res => res == exact_balanced_pair(debit, credit),
} {
  match checked_add_i64(debit, credit) {
    Some(s) => s == 0L
    None => false
  }
}

///|
/// Proves that applying a positive debit (+amount) and matching credit (-amount)
/// to a zero trial balance strictly preserves conservation of value without overflow.
pub fn apply_balanced_step(
  before_total : Int64,
  amount : Int64,
) -> Int64 where {
  proof_require: conservation_zero(before_total) && positive_transfer(amount),
  proof_ensure: after => conservation_zero(after),
} {
  let debit = amount
  let credit = -amount
  let mid = before_total + debit
  mid + credit
}

///|
/// Proves that applying any overflow-checked balanced posting pair to a zero trial
/// balance strictly preserves conservation of value (`after == 0`) with zero wraparound.
pub fn apply_posting_pair(
  before_total : Int64,
  debit : Int64,
  credit : Int64,
) -> Int64 where {
  proof_require: conservation_zero(before_total) &&
    exact_balanced_pair(debit, credit),
  proof_ensure: after => conservation_zero(after),
} {
  let mid = before_total + debit
  mid + credit
}
