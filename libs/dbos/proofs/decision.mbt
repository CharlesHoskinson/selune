///|
// Encode exit categories without assuming a bounded OS exit range.
pub fn category(
  code : Int32,
) -> Int32 where {
  proof_ensure: r => {
    (r == 0 && code == 0) || (r == 1 && code > 0) || (r == -1 && code < 0)
  },
} {
  if code == 0 {
    0
  } else if code > 0 {
    1
  } else {
    -1
  }
}

///|
pub fn can_certify(
  success : Bool,
  positive : Bool,
) -> Bool where {
  proof_ensure: r => r == (success && positive),
} {
  if success {
    positive
  } else {
    false
  }
}

///|
// A truncated prefix is terminal only on failure. No additional steps may
// follow a failed step. The caller checks names and individual exit categories.
pub fn valid_prefix(
  expected : Int32,
  seen : Int32,
  prefix_ok : Bool,
  last_ok : Bool,
) -> Bool where {
  proof_ensure: r => {
    r ==
    (
      (prefix_ok && seen > 0 && seen <= expected && !last_ok) ||
      (prefix_ok && seen > 0 && seen == expected)
    )
  },
} {
  if seen <= 0 || seen > expected || !prefix_ok {
    false
  } else if last_ok {
    seen == expected
  } else {
    true
  }
}

///|
pub fn allow_proof(
  verification : Bool,
  test_ok : Bool,
  committed : Int32,
) -> Bool where {
  proof_ensure: r => r == (verification && test_ok && committed == 1),
} {
  if committed != 1 {
    false
  } else {
    verification && test_ok
  }
}

///|
// A claimed but unconfirmed prompt needs operator reconciliation.
pub fn may_send(
  lead_ok : Bool,
  claimed : Bool,
  sent : Bool,
) -> Bool where {
  proof_ensure: r => r == (lead_ok && !claimed && !sent),
} {
  if claimed || sent {
    false
  } else {
    lead_ok
  }
}

///|
pub fn tick_due(
  minute : Int32,
) -> Bool where {
  proof_ensure: r => r == (minute == 7 || minute == 27 || minute == 47),
} {
  minute == 7 || minute == 27 || minute == 47
}

///|
pub fn item_action(
  closed : Bool,
  actionable : Bool,
  flagged : Bool,
  due : Bool,
) -> Int32 where {
  proof_ensure: r => (r == 3) == closed,
  proof_ensure: r => (r == 2) == (!closed && actionable && !flagged),
  proof_ensure: r => (r == 1) == (!closed && due && !(actionable && !flagged)),
} {
  if closed {
    3
  } else if actionable && !flagged {
    2
  } else if due {
    1
  } else {
    0
  }
}

///|
/// Evaluate the scheduler on a UTC minute of the hour.
pub fn watch_due(
  minute : Int32,
) -> Bool where {
  proof_ensure: r => r == (minute >= 0 && minute < 60 && minute % 5 == 0),
} {
  minute >= 0 && minute < 60 && minute % 5 == 0
}
