///|
/// Pure `moon prove`-verified transaction-engine kernels (Architecture Sec 15).
/// Zero `proof_axiomatized` assumptions.

///|
/// Binary bisection midpoint strictly shrinks any failing prefix (`0 <= mid < prefix_len`),
/// proving progress and termination of automatic batch bisection.
pub fn bisect_midpoint(prefix_len : Int) -> Int where {
  proof_require: prefix_len >= 1 && prefix_len <= 1000000,
  proof_ensure: res => res >= 0 && res < prefix_len,
} {
  if prefix_len == 1 {
    0
  } else {
    prefix_len / 2
  }
}

///|
/// Read-set entry matcher: succeeds iff definition was unread (`0`) or equals current head version.
pub fn read_entry_matches(seen_version : Int, head_version : Int) -> Bool where {
  proof_require: seen_version >= 0 && head_version >= 1,
  proof_ensure: res => res == (seen_version == 0 || seen_version == head_version),
} {
  seen_version == 0 || seen_version == head_version
}

///|
/// Exact closure-bound evidence predicate (Invariant 3 kernel):
/// returns true iff evidence is valid, closure is positive, and evidence matches closure.
pub fn evidence_binding_ok(
  cand_closure : Int,
  ev_closure : Int,
  ev_valid : Bool,
) -> Bool where {
  proof_ensure: res => res == (ev_valid && cand_closure > 0 && ev_closure == cand_closure),
} {
  ev_valid && cand_closure > 0 && ev_closure == cand_closure
}

///|
/// Monotonic revision step (Invariant 4 kernel): strictly advances head revision without overflow.
pub fn next_head_rev(head_rev : Int) -> Int where {
  proof_require: head_rev >= 0 && head_rev < 1000000000,
  proof_ensure: res => res == head_rev + 1 && res > head_rev,
} {
  head_rev + 1
}

///|
test "verified pure kernels match runtime behavior" {
  assert_eq(bisect_midpoint(1), 0)
  assert_eq(bisect_midpoint(2), 1)
  assert_eq(bisect_midpoint(3), 1)
  assert_true(read_entry_matches(0, 5))
  assert_true(read_entry_matches(5, 5))
  assert_false(read_entry_matches(4, 5))
  assert_true(evidence_binding_ok(1001102, 1001102, true))
  assert_false(evidence_binding_ok(1001102, 1001101, true))
  assert_eq(next_head_rev(0), 1)
}
