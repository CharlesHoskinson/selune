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
