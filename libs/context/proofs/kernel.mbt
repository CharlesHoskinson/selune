///|
/// Pure `moon prove`-verified context-pack token budget kernels (`hoskinson/agentic_context/proofs`).
/// Zero external imports, zero `proof_axiomatized` assumptions.

///|
/// Token budget cap predicate: satisfied iff `actual <= budget`.
pub fn budget_cap_satisfied(actual : Int, budget : Int) -> Bool where {
  proof_require: actual >= 0 && budget >= 1,
  proof_ensure: res => res == (actual <= budget) && (!res == (actual > budget)),
} {
  actual <= budget
}

///|
/// Admission step for appending an item of `delta` tokens to a pack/expansion:
/// monotonically preserves `used <= budget`.
pub fn admit_token_delta(used : Int, delta : Int, budget : Int) -> Int where {
  proof_require: used >= 0 &&
    delta >= 0 &&
    budget >= 1 &&
    used <= budget &&
    used <= 100000000 &&
    delta <= 100000000,
  proof_ensure: res => res >= used &&
    res <= budget &&
    ((used + delta <= budget) == (res == used + delta)),
} {
  if used + delta <= budget {
    used + delta
  } else {
    used
  }
}

///|
/// Remaining token budget is always non-negative and exact.
pub fn remaining_token_budget(used : Int, budget : Int) -> Int where {
  proof_require: used >= 0 && budget >= 0 && used <= budget,
  proof_ensure: res => res >= 0 && used + res == budget,
} {
  budget - used
}

///|
/// Clamps a candidate token allocation to never exceed `budget`.
pub fn clamp_to_budget(actual : Int, budget : Int) -> Int where {
  proof_require: actual >= 0 && budget >= 0,
  proof_ensure: res => res >= 0 && res <= budget && res <= actual,
} {
  if actual <= budget {
    actual
  } else {
    budget
  }
}

///|
/// Token estimator from byte/char length: always strictly positive (`>= 1`).
pub fn estimate_tokens_from_len(byte_len : Int) -> Int where {
  proof_require: byte_len >= 0 && byte_len <= 100000000,
  proof_ensure: res => res >= 1 && res * 4 >= byte_len,
} {
  let t = (byte_len + 3) / 4
  if t < 1 {
    1
  } else {
    t
  }
}

///|
test "context budget proof kernels match runtime behavior" {
  assert_true(budget_cap_satisfied(616, 650))
  assert_true(budget_cap_satisfied(650, 650))
  assert_false(budget_cap_satisfied(651, 650))
  assert_eq(admit_token_delta(600, 50, 650), 650)
  assert_eq(admit_token_delta(600, 51, 650), 600)
  assert_eq(remaining_token_budget(616, 650), 34)
  assert_eq(clamp_to_budget(800, 650), 650)
  assert_eq(estimate_tokens_from_len(0), 1)
  assert_eq(estimate_tokens_from_len(8), 2)
}
