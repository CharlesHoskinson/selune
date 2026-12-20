///|
/// Pure dual-prelude `moon prove`-verified kernels for Silverfire v1.0.0 T16
/// Formal QA Suite (`q16_tool_control_ok`, `q16_suite_verdict_code`,
/// `q16_uninstalled_tool_policy`, `q16_installed_coverage_complete`,
/// `q16_control_receipt_admissible`).
///
/// Imported and called directly by production `libs/mars/src/checker/q16_formal_qa.mbt`
/// where every return value directly governs the accept/reject verdict
/// (ZERO ignored `@proofs.*` calls).

///|
/// Per-tool positive + negative control admission kernel.
/// Returns `1` iff ALL five conditions hold (`pos_passed`, `neg_caught`,
/// `tree_match`, `clean_tree`, `envelope_ok`), else `0`.
pub fn q16_tool_control_ok(
  pos_passed : Bool,
  neg_caught : Bool,
  tree_match : Bool,
  clean_tree : Bool,
  envelope_ok : Bool,
) -> Int where {
  proof_ensure: res => q16_binary_code(res) &&
    (!(!pos_passed || !neg_caught || !tree_match || !clean_tree || !envelope_ok) ||
      res == 0) &&
    (!(pos_passed && neg_caught && tree_match && clean_tree && envelope_ok) ||
      res == 1),
} {
  if pos_passed && neg_caught && tree_match && clean_tree && envelope_ok {
    1
  } else {
    0
  }
}

///|
/// Overall Formal QA suite verdict code kernel.
/// Returns `0` (`passed`) iff all four gates pass (`all_10_installed_ok`,
/// `ci_matrix_ok`, `forged_vs_honest_ok`, `cached_vs_fresh_ok`) AND
/// `uninstalled_falsely_credited == 0`, else `1` (`failed`).
pub fn q16_suite_verdict_code(
  all_10_installed_ok : Bool,
  ci_matrix_ok : Bool,
  forged_vs_honest_ok : Bool,
  cached_vs_fresh_ok : Bool,
  uninstalled_falsely_credited : Int,
) -> Int where {
  proof_ensure: res => q16_binary_code(res) &&
    (!(!all_10_installed_ok ||
      !ci_matrix_ok ||
      !forged_vs_honest_ok ||
      !cached_vs_fresh_ok) ||
      res == 1) &&
    (q16_zero_count(uninstalled_falsely_credited) || res == 1) &&
    (!(all_10_installed_ok &&
      ci_matrix_ok &&
      forged_vs_honest_ok &&
      cached_vs_fresh_ok &&
      q16_zero_count(uninstalled_falsely_credited)) ||
      res == 0),
} {
  if all_10_installed_ok &&
    ci_matrix_ok &&
    forged_vs_honest_ok &&
    cached_vs_fresh_ok &&
    uninstalled_falsely_credited == 0 {
    0
  } else {
    1
  }
}

///|
/// Uninstalled owner-gated tool policy kernel (`T-OWN-02`).
/// Rejects (`false`) iff `!is_installed && claimed_positive`.
/// Permits honest `NEEDS-RUN` disclosure (`!is_installed && !claimed_positive`).
pub fn q16_uninstalled_tool_policy(
  is_installed : Bool,
  claimed_positive : Bool,
) -> Bool where {
  proof_ensure: res => (!(!is_installed && claimed_positive) || !res) &&
    (!(is_installed || !claimed_positive) || res),
} {
  !(!is_installed && claimed_positive)
}

///|
/// Exact 10-tool installed coverage completion kernel.
/// Admits iff `required_count == 10`, `verified_count == 10`,
/// `missing_count == 0`, and `failed_count == 0`.
pub fn q16_installed_coverage_complete(
  required_count : Int,
  verified_count : Int,
  missing_count : Int,
  failed_count : Int,
) -> Bool where {
  proof_ensure: res => (q16_all_ten_installed(required_count, verified_count) ||
      !res) &&
    (q16_zero_count(missing_count) || !res) &&
    (q16_zero_count(failed_count) || !res) &&
    (!(q16_all_ten_installed(required_count, verified_count) &&
      q16_zero_count(missing_count) &&
      q16_zero_count(failed_count)) ||
      res),
} {
  required_count == 10 &&
  verified_count == 10 &&
  missing_count == 0 &&
  failed_count == 0
}

///|
/// Single control `ReceiptV2` admissibility kernel.
/// Admits a positive or negative control receipt iff `GateVerifier` verified it,
/// its backend and polarity match, its git tree and clean status match, its
/// toolchain digest matches, and its semantic verdict satisfies the control role.
pub fn q16_control_receipt_admissible(
  verified_by_gate : Bool,
  backend_match : Bool,
  polarity_match : Bool,
  tree_match : Bool,
  clean_tree : Bool,
  toolchain_match : Bool,
  verdict_ok : Bool,
) -> Bool where {
  proof_ensure: res => (!(!verified_by_gate ||
      !backend_match ||
      !polarity_match ||
      !tree_match ||
      !clean_tree ||
      !toolchain_match ||
      !verdict_ok) ||
      !res) &&
    (!(verified_by_gate &&
      backend_match &&
      polarity_match &&
      tree_match &&
      clean_tree &&
      toolchain_match &&
      verdict_ok) ||
      res),
} {
  verified_by_gate &&
  backend_match &&
  polarity_match &&
  tree_match &&
  clean_tree &&
  toolchain_match &&
  verdict_ok
}
