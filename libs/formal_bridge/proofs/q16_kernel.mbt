///|
/// Pure dual-prelude `moon prove`-verified kernels for Silverfire v1.0.0 T16
/// Formal QA Bridge (`hoskinson/formal_bridge/proofs`).
///
/// Imported and called directly by production `libs/formal_bridge/q16_qa_bridge.mbt`
/// where every return value directly governs the accept/reject decision.

///|
/// Per-tool positive + negative control pair kernel in `formal_bridge`.
/// Returns `1` iff positive verdict passed, negative verdict caught fault,
/// tree OID matches, and tree is clean (`dirty_count == 0`), else `0`.
pub fn q16_bridge_control_pair_ok(
  pos_verdict_ok : Bool,
  neg_verdict_ok : Bool,
  tree_match : Bool,
  clean_tree : Bool,
) -> Int where {
  proof_ensure: res => q16_bridge_binary(res) &&
    (!(!pos_verdict_ok || !neg_verdict_ok || !tree_match || !clean_tree) ||
      res == 0) &&
    (!(pos_verdict_ok && neg_verdict_ok && tree_match && clean_tree) ||
      res == 1),
} {
  if pos_verdict_ok && neg_verdict_ok && tree_match && clean_tree {
    1
  } else {
    0
  }
}

///|
/// Uninstalled tool disclosure policy kernel in `formal_bridge`.
/// Rejects any uninstalled tool claiming positive status or release credit.
pub fn q16_bridge_uninstalled_policy_ok(
  is_installed : Bool,
  claimed_positive : Bool,
  claimed_release_credit : Bool,
) -> Bool where {
  proof_ensure: res => (!(!is_installed &&
      (claimed_positive || claimed_release_credit)) ||
      !res) &&
    (!(is_installed || (!claimed_positive && !claimed_release_credit)) || res),
} {
  is_installed || (!claimed_positive && !claimed_release_credit)
}

///|
/// Overall formal QA manifest validation verdict kernel (`0` = passed, `1` = failed).
pub fn q16_bridge_manifest_verdict_code(
  schema_ok : Bool,
  installed_covered : Int,
  missing_count : Int,
  failed_count : Int,
  clean_tree : Bool,
  uninstalled_violations : Int,
  duplicate_count : Int,
) -> Int where {
  proof_ensure: res => q16_bridge_binary(res) &&
    (!(!schema_ok || !clean_tree) || res == 1) &&
    (q16_bridge_ten(installed_covered) || res == 1) &&
    (q16_bridge_zero(missing_count) || res == 1) &&
    (q16_bridge_zero(failed_count) || res == 1) &&
    (q16_bridge_zero(uninstalled_violations) || res == 1) &&
    (q16_bridge_zero(duplicate_count) || res == 1) &&
    (!(schema_ok &&
      q16_bridge_ten(installed_covered) &&
      q16_bridge_zero(missing_count) &&
      q16_bridge_zero(failed_count) &&
      clean_tree &&
      q16_bridge_zero(uninstalled_violations) &&
      q16_bridge_zero(duplicate_count)) ||
      res == 0),
} {
  if schema_ok &&
    installed_covered == 10 &&
    missing_count == 0 &&
    failed_count == 0 &&
    clean_tree &&
    uninstalled_violations == 0 &&
    duplicate_count == 0 {
    0
  } else {
    1
  }
}
