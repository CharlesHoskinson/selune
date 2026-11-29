///|
/// Pure `moon prove`-verified formal kernels for the paired A-E retrieval and live-landing benchmark.
/// Zero `proof_axiomatized` assumptions; zero external imports.
///
/// Verified properties (discharged live by Z3 via `moon prove`):
/// 1. Bootstrap CI ordering (`lo <= median && median <= hi`) and valid quantile index ordering.
/// 2. Exact live retrieval trial count (`5 * 9 * 5 == 225` total; `9 * 5 == 45` per arm).
/// 3. Byte-to-token ceiling bound (`(bytes + 3) / 4`) and landing-rate bounds (`[0, 10000]` bps).
/// 4. Strict paired stratum cardinality guard.

///|
/// Compute the ordered `(lo, median, hi)` CI summary from three arbitrary samples
/// and verify `lo <= median && median <= hi` for all bounded integers.
pub fn verify_ci_ordering_from_samples(a : Int, b : Int, c : Int) -> Bool where {
  proof_require: a >= -100000000 && a <= 100000000 && b >= -100000000 && b <= 100000000 && c >= -100000000 && c <= 100000000,
  proof_ensure: res => res == true,
} {
  let ab_min = if a <= b { a } else { b }
  let ab_max = if a <= b { b } else { a }
  let lo = if ab_min <= c { ab_min } else { c }
  let hi = if ab_max >= c { ab_max } else { c }
  let median = if c < ab_min {
    ab_min
  } else if c > ab_max {
    ab_max
  } else {
    c
  }
  lo <= median && median <= hi
}

///|
/// Quantile index monotonicity for bootstrap CI bounds (`2.5%`, `50%`, `97.5%` on `n` sorted resamples):
/// guarantees `0 <= lo_idx <= med_idx <= hi_idx < n` so on any sorted array `lo <= median && median <= hi`.
pub fn bootstrap_quantile_indices_ordered(n : Int) -> Bool where {
  proof_require: n >= 1 && n <= 100000,
  proof_ensure: res => res == true,
} {
  let lo_idx = (n - 1) * 25 / 1000
  let med_idx = (n - 1) * 500 / 1000
  let hi_idx = (n - 1) * 975 / 1000
  0 <= lo_idx && lo_idx <= med_idx && med_idx <= hi_idx && hi_idx < n
}

///|
/// Exact live retrieval trial count product for any valid benchmark configuration.
pub fn trial_count(
  n_arms : Int,
  n_tasks : Int,
  n_repeats : Int,
) -> Int where {
  proof_require: n_arms >= 1 && n_arms <= 16 && n_tasks >= 1 && n_tasks <= 64 && n_repeats >= 1 && n_repeats <= 64,
  proof_ensure: res => res == n_arms * n_tasks * n_repeats && res >= 1,
} {
  n_arms * n_tasks * n_repeats
}

///|
/// Exact canonical paired A-E live retrieval trial count (`5 arms * 9 tasks * 5 repeats == 225`).
pub fn canonical_trial_count() -> Int where {
  proof_ensure: res => res == 225 && res == 5 * 9 * 5,
} {
  let n_arms = 5
  let n_tasks = 9
  let n_repeats = 5
  n_arms * n_tasks * n_repeats
}

///|
/// Exact per-arm observation count (`9 tasks * 5 repeats == 45`, and `45 * 5 == 225`).
pub fn canonical_per_arm_count() -> Int where {
  proof_ensure: res => res == 45 && res * 5 == 225,
} {
  9 * 5
}

///|
/// Ceiling-by-4 byte-to-token estimator `(bytes + 3) / 4` used in the live-landing arm:
/// proves non-negativity and exact ceiling bracket `bytes <= 4 * tok <= bytes + 3`.
pub fn estimated_tokens_from_bytes_ceil4(byte_count : Int) -> Int where {
  proof_require: byte_count >= 0 && byte_count <= 100000000,
  proof_ensure: res => res >= 0 && 4 * res >= byte_count && 4 * res <= byte_count + 3,
} {
  (byte_count + 3) / 4
}

///|
/// Landing rate in basis points (`0..10000`) for live-landing verification:
/// guarantees `0 <= rate_bps <= 10000` whenever `0 <= landed <= attempted` and `attempted >= 1`.
pub fn land_rate_bps(landed : Int, attempted : Int) -> Int where {
  proof_require: attempted >= 1 && attempted <= 10000 && landed >= 0 && landed <= attempted,
  proof_ensure: res => res >= 0 && res <= 10000,
} {
  landed * 10000 / attempted
}

///|
/// Strict paired stratum cardinality guard: paired bootstrap requires identical positive sizes.
pub fn paired_stratum_valid(with_count : Int, without_count : Int) -> Bool where {
  proof_require: with_count >= 0 && without_count >= 0,
  proof_ensure: res => res == (with_count > 0 && with_count == without_count),
} {
  with_count > 0 && with_count == without_count
}

///|
test "verified benchmark proof kernels match runtime behavior" {
  assert_true(verify_ci_ordering_from_samples(42, -7, 19))
  assert_true(verify_ci_ordering_from_samples(5, 5, 5))
  assert_true(bootstrap_quantile_indices_ordered(2000))
  assert_true(bootstrap_quantile_indices_ordered(1))
  assert_eq(trial_count(5, 9, 5), 225)
  assert_eq(canonical_trial_count(), 225)
  assert_eq(canonical_per_arm_count(), 45)
  assert_eq(estimated_tokens_from_bytes_ceil4(0), 0)
  assert_eq(estimated_tokens_from_bytes_ceil4(1), 1)
  assert_eq(estimated_tokens_from_bytes_ceil4(4), 1)
  assert_eq(estimated_tokens_from_bytes_ceil4(5), 2)
  assert_eq(land_rate_bps(9, 9), 10000)
  assert_eq(land_rate_bps(0, 9), 0)
  assert_true(paired_stratum_valid(45, 45))
  assert_false(paired_stratum_valid(45, 44))
  assert_false(paired_stratum_valid(0, 0))
}
