///|
/// Pure `moon prove`-verified anti-weakening policy kernels (`hoskinson/agentic_policy/proofs`).
/// Zero external imports, zero `proof_axiomatized` assumptions.

///|
/// Policy anti-weakening monotonicity for test count:
/// any reduction (`new_count < old_count`) is unconditionally rejected.
pub fn test_count_monotonic_ok(old_count : Int, new_count : Int) -> Bool where {
  proof_require: old_count >= 0 && new_count >= 0,
  proof_ensure: res => (new_count < old_count) == !res &&
    (res == (new_count >= old_count)),
} {
  new_count >= old_count
}

///|
/// Policy anti-weakening monotonicity for non-trivial assertions:
/// losing assertions (`new_asserts < old_asserts`) is rejected.
pub fn assertion_count_monotonic_ok(
  old_asserts : Int,
  new_asserts : Int,
) -> Bool where {
  proof_require: old_asserts >= 0 && new_asserts >= 0,
  proof_ensure: res => (new_asserts < old_asserts) == !res &&
    (res == (new_asserts >= old_asserts)),
} {
  new_asserts >= old_asserts
}

///|
/// Skipped-test non-increase invariant: introducing any new `#skip` test is rejected.
pub fn skipped_tests_non_increasing(
  old_skipped : Int,
  new_skipped : Int,
) -> Bool where {
  proof_require: old_skipped >= 0 && new_skipped >= 0,
  proof_ensure: res => (new_skipped > old_skipped) == !res &&
    (res == (new_skipped <= old_skipped)),
} {
  new_skipped <= old_skipped
}

///|
/// Fail-closed policy decision kernel:
/// - Held-out paths are ALWAYS rejected regardless of tokens.
/// - Any weakening (deleted/skipped/contract-weakened) without BOTH a valid spec-only
///   reviewer token AND explicit `approved_weakening` is ALWAYS rejected.
pub fn policy_gate_allows(
  is_held_out : Bool,
  is_protected : Bool,
  has_weakening : Bool,
  has_valid_token : Bool,
  approved_weakening : Bool,
  allow_additive_without_token : Bool,
  is_purely_additive : Bool,
) -> Bool where {
  proof_ensure: res => (!is_held_out || !res) &&
    (!(has_weakening && !(has_valid_token && approved_weakening)) || !res) &&
    (!(is_protected && !has_valid_token && !(allow_additive_without_token && is_purely_additive)) || !res),
} {
  if is_held_out {
    false
  } else if has_weakening && !(has_valid_token && approved_weakening) {
    false
  } else if is_protected &&
    !has_valid_token &&
    !(allow_additive_without_token && is_purely_additive) {
    false
  } else {
    true
  }
}

///|
/// Scoped mutation gate soundness: tool errors or surviving mutants NEVER pass,
/// and at least one mutant must be killed.
pub fn mutation_gate_passes(
  killed : Int,
  survived : Int,
  tool_errors : Int,
) -> Bool where {
  proof_require: killed >= 0 && survived >= 0 && tool_errors >= 0,
  proof_ensure: res => (tool_errors > 0 || survived > 0 || killed == 0) == !res,
} {
  tool_errors == 0 && survived == 0 && killed > 0
}

///|
test "policy proof kernels match runtime expectations" {
  assert_true(test_count_monotonic_ok(5, 5))
  assert_true(test_count_monotonic_ok(5, 6))
  assert_false(test_count_monotonic_ok(5, 4))
  assert_false(assertion_count_monotonic_ok(3, 2))
  assert_true(assertion_count_monotonic_ok(3, 3))
  assert_false(skipped_tests_non_increasing(0, 1))
  assert_true(skipped_tests_non_increasing(0, 0))
  assert_false(policy_gate_allows(true, true, false, true, true, true, true))
  assert_false(policy_gate_allows(false, true, true, true, false, false, false))
  assert_true(policy_gate_allows(false, true, false, false, false, true, true))
  assert_true(mutation_gate_passes(13, 0, 0))
  assert_false(mutation_gate_passes(12, 1, 0))
  assert_false(mutation_gate_passes(13, 0, 1))
  assert_false(mutation_gate_passes(0, 0, 0))
}
