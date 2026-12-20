///|
/// Pure dual-prelude `moon prove`-verified kernels for Silverfire v1.0.0 Q14
/// (`Q14-01`..`Q14-08`, `Q14-10`, `Q14-11`).
///
/// Imported and called directly by production `libs/mars/src/checker/q14_v1_scope.mbt`
/// where every return value directly governs the accept/reject verdict
/// (WD-SF-007, WD-SF-008, WD-SF-009).

///|
/// Q14-01 & Q14-02: Minimum requirement set file and run-open receipt binding
/// checked unconditionally against BOTH the frozen Silverfire v1.0.0 canonical
/// approval anchor (`121` IDs + canonical SHA-256) AND the out-of-band
/// council-approved SHA-256 digest AND committed git `HEAD:spec/minimum-requirement-set.txt`.
pub fn q14_min_set_digest_admissible(
  file_present : Bool,
  file_digest_valid : Bool,
  min_set_count : Int,
  run_open_verified : Bool,
  run_open_digest_valid : Bool,
  file_matches_run_open : Bool,
  expected_digest_valid : Bool,
  file_matches_expected : Bool,
  run_open_matches_expected : Bool,
  file_matches_canonical_anchor : Bool,
  run_open_matches_canonical_anchor : Bool,
  expected_matches_canonical_anchor : Bool,
  git_object_matches_file : Bool,
) -> Bool where {
  proof_ensure: res => (!(!file_present || !file_digest_valid) || !res) &&
    (q14_canonical_min_set_count(min_set_count) || !res) &&
    (!(!run_open_verified || !run_open_digest_valid || !file_matches_run_open) ||
      !res) &&
    (!(!expected_digest_valid ||
      !file_matches_expected ||
      !run_open_matches_expected) ||
      !res) &&
    (!(!file_matches_canonical_anchor ||
      !run_open_matches_canonical_anchor ||
      !expected_matches_canonical_anchor ||
      !git_object_matches_file) ||
      !res) &&
    (!(file_present &&
      file_digest_valid &&
      q14_canonical_min_set_count(min_set_count) &&
      run_open_verified &&
      run_open_digest_valid &&
      file_matches_run_open &&
      expected_digest_valid &&
      file_matches_expected &&
      run_open_matches_expected &&
      file_matches_canonical_anchor &&
      run_open_matches_canonical_anchor &&
      expected_matches_canonical_anchor &&
      git_object_matches_file) ||
      res),
} {
  file_present &&
  file_digest_valid &&
  min_set_count == 121 &&
  run_open_verified &&
  run_open_digest_valid &&
  file_matches_run_open &&
  expected_digest_valid &&
  file_matches_expected &&
  run_open_matches_expected &&
  file_matches_canonical_anchor &&
  run_open_matches_canonical_anchor &&
  expected_matches_canonical_anchor &&
  git_object_matches_file
}

///|
/// Q14-03: Release plan completeness gate.
/// Accepts exact canonical 121-ID minimum set or any superset (`missing_count == 0`,
/// `min_set_count == 121`); rejects any non-canonical cardinality or omitted ID.
pub fn q14_plan_completeness_admissible(
  min_set_count : Int,
  missing_count : Int,
) -> Bool where {
  proof_ensure: res => (q14_canonical_min_set_count(min_set_count) || !res) &&
    (q14_zero_violations(missing_count) || !res) &&
    (!(q14_canonical_min_set_count(min_set_count) &&
      q14_zero_violations(missing_count)) ||
      res),
} {
  min_set_count == 121 && missing_count == 0
}

///|
/// Q14-04: Freeze gate fresh passed-receipt completeness on exact current clean tree.
/// Fails closed if `min_set_count != 121`, if any ID is missing/stale/failed, if
/// `dirty_count != 0`, if `verified_passed_count < min_set_count`, or if
/// tree/toolchain digest is invalid.
pub fn q14_receipts_on_tree_admissible(
  min_set_count : Int,
  verified_passed_count : Int,
  missing_or_stale_count : Int,
  dirty_count : Int,
  tree_valid : Bool,
  toolchain_valid : Bool,
) -> Bool where {
  proof_ensure: res => (q14_canonical_min_set_count(min_set_count) || !res) &&
    (q14_zero_violations(missing_or_stale_count) || !res) &&
    (q14_clean_tree(dirty_count) || !res) &&
    (!(verified_passed_count < min_set_count) || !res) &&
    (!(!tree_valid || !toolchain_valid) || !res) &&
    (!(q14_canonical_min_set_count(min_set_count) &&
      verified_passed_count >= min_set_count &&
      q14_zero_violations(missing_or_stale_count) &&
      q14_clean_tree(dirty_count) &&
      tree_valid &&
      toolchain_valid) ||
      res),
} {
  min_set_count == 121 &&
  verified_passed_count >= min_set_count &&
  missing_or_stale_count == 0 &&
  dirty_count == 0 &&
  tree_valid &&
  toolchain_valid
}

///|
/// Q14-05: Release gate path discharge credit kernel.
/// Awards ZERO credit (`false`) to any path that is disabled, stubbed, or omitted
/// from active execution, regardless of receipt status.
pub fn q14_path_credit_admissible(
  is_disabled : Bool,
  is_stubbed : Bool,
  omitted_from_active : Bool,
  receipt_verified : Bool,
  verdict_passing : Bool,
  on_current_clean_tree : Bool,
) -> Bool where {
  proof_ensure: res => (!(is_disabled || is_stubbed || omitted_from_active) ||
      !res) &&
    (!(!receipt_verified || !verdict_passing || !on_current_clean_tree) || !res) &&
    (!(!is_disabled &&
      !is_stubbed &&
      !omitted_from_active &&
      receipt_verified &&
      verdict_passing &&
      on_current_clean_tree) ||
      res),
} {
  !is_disabled &&
  !is_stubbed &&
  !omitted_from_active &&
  receipt_verified &&
  verdict_passing &&
  on_current_clean_tree
}

///|
/// Q14-11 (`W4-03`): Core zero-crypto transitive dependency closure admission kernel.
/// Requires ALL 10 mandatory core roots (`checked_modules >= 10`), ZERO direct or
/// transitive edges to any crypto or cardano package, AND ZERO unresolved,
/// unreadable, or ambiguous dependencies.
pub fn q14_core_closure_admissible(
  checked_modules : Int,
  crypto_edge_count : Int,
  cardano_edge_count : Int,
  unresolved_dep_count : Int,
) -> Bool where {
  proof_ensure: res => (q14_min_core_roots(checked_modules) || !res) &&
    (q14_zero_violations(crypto_edge_count) || !res) &&
    (q14_zero_violations(cardano_edge_count) || !res) &&
    (q14_zero_violations(unresolved_dep_count) || !res) &&
    (!(q14_min_core_roots(checked_modules) &&
      q14_zero_violations(crypto_edge_count) &&
      q14_zero_violations(cardano_edge_count) &&
      q14_zero_violations(unresolved_dep_count)) ||
      res),
} {
  checked_modules >= 10 &&
  crypto_edge_count == 0 &&
  cardano_edge_count == 0 &&
  unresolved_dep_count == 0
}

///|
/// Q14-06: Clean-install build admission kernel.
/// Rejects any package relying on local cache copies, failing `--frozen`, or
/// attempting network fetches during clean-install verification.
pub fn q14_clean_install_admissible(
  copied_clean : Bool,
  no_local_cache_copied : Bool,
  frozen_build_ok : Bool,
  network_fetch_count : Int,
) -> Bool where {
  proof_ensure: res => (!(!copied_clean ||
      !no_local_cache_copied ||
      !frozen_build_ok) ||
      !res) &&
    (q14_zero_violations(network_fetch_count) || !res) &&
    (!(copied_clean &&
      no_local_cache_copied &&
      frozen_build_ok &&
      q14_zero_violations(network_fetch_count)) ||
      res),
} {
  copied_clean &&
  no_local_cache_copied &&
  frozen_build_ok &&
  network_fetch_count == 0
}

///|
/// Q14-07: Crypto domain-pack 6-stage pipeline chain admission kernel.
/// Requires a valid domain pack declaring all 7 stage checkpoints (`stage-1`,
/// `stage-2`, `stage-3`, `stage-4a`, `stage-4b`, `stage-5`, `stage-6`) AND
/// verified chained gate receipts for every one of those 7 checkpoints.
pub fn q14_crypto_pack_six_stages_admissible(
  pack_valid : Bool,
  decl_s1 : Bool,
  decl_s2 : Bool,
  decl_s3 : Bool,
  decl_s4a : Bool,
  decl_s4b : Bool,
  decl_s5 : Bool,
  decl_s6 : Bool,
  rcpt_s1 : Bool,
  rcpt_s2 : Bool,
  rcpt_s3 : Bool,
  rcpt_s4a : Bool,
  rcpt_s4b : Bool,
  rcpt_s5 : Bool,
  rcpt_s6 : Bool,
  chain_valid : Bool,
) -> Bool where {
  proof_ensure: res => (!(!pack_valid || !chain_valid) || !res) &&
    (q14_all_crypto_stages_present(
      decl_s1, decl_s2, decl_s3, decl_s4a, decl_s4b, decl_s5, decl_s6,
    ) ||
      !res) &&
    (q14_all_crypto_stages_present(
      rcpt_s1, rcpt_s2, rcpt_s3, rcpt_s4a, rcpt_s4b, rcpt_s5, rcpt_s6,
    ) ||
      !res) &&
    (!(pack_valid &&
      chain_valid &&
      q14_all_crypto_stages_present(
        decl_s1, decl_s2, decl_s3, decl_s4a, decl_s4b, decl_s5, decl_s6,
      ) &&
      q14_all_crypto_stages_present(
        rcpt_s1, rcpt_s2, rcpt_s3, rcpt_s4a, rcpt_s4b, rcpt_s5, rcpt_s6,
      )) ||
      res),
} {
  pack_valid &&
  chain_valid &&
  decl_s1 &&
  decl_s2 &&
  decl_s3 &&
  decl_s4a &&
  decl_s4b &&
  decl_s5 &&
  decl_s6 &&
  rcpt_s1 &&
  rcpt_s2 &&
  rcpt_s3 &&
  rcpt_s4a &&
  rcpt_s4b &&
  rcpt_s5 &&
  rcpt_s6
}

///|
/// Q14-08: Non-crypto example stages 1..4 admission kernel.
/// Requires ZERO crypto/cardano imports AND verified chained gate receipts for
/// `stage-1`, `stage-2`, `stage-3`, `stage-4a`, `stage-4b`.
pub fn q14_noncrypto_stages1to4_admissible(
  zero_crypto_imports : Bool,
  rcpt_s1 : Bool,
  rcpt_s2 : Bool,
  rcpt_s3 : Bool,
  rcpt_s4a : Bool,
  rcpt_s4b : Bool,
  chain_valid : Bool,
) -> Bool where {
  proof_ensure: res => (!(!zero_crypto_imports || !chain_valid) || !res) &&
    (q14_all_noncrypto_s1_to_s4_present(
      rcpt_s1, rcpt_s2, rcpt_s3, rcpt_s4a, rcpt_s4b,
    ) ||
      !res) &&
    (!(zero_crypto_imports &&
      chain_valid &&
      q14_all_noncrypto_s1_to_s4_present(
        rcpt_s1, rcpt_s2, rcpt_s3, rcpt_s4a, rcpt_s4b,
      )) ||
      res),
} {
  zero_crypto_imports &&
  chain_valid &&
  rcpt_s1 &&
  rcpt_s2 &&
  rcpt_s3 &&
  rcpt_s4a &&
  rcpt_s4b
}

///|
/// Q14-10: Non-crypto Stage 5 EasyCrypt functional specification gate kernel.
/// Directly called by production `libs/mars/src/checker/q14_v1_scope.mbt` to
/// govern Stage 5 EasyCrypt specification checks and Stage 5 gate receipt issuance.
pub fn non_crypto_stage5_easycrypt_spec_ok(
  kernel_present : Bool,
  ec_spec_present : Bool,
  ec_spec_nonempty : Bool,
  binds_kernel_name : Bool,
  has_functional_contract : Bool,
  zero_crypto_imports : Bool,
) -> Bool where {
  proof_ensure: res => (!(!kernel_present ||
      !ec_spec_present ||
      !ec_spec_nonempty ||
      !binds_kernel_name ||
      !has_functional_contract ||
      !zero_crypto_imports) ||
      !res) &&
    (!(kernel_present &&
      ec_spec_present &&
      ec_spec_nonempty &&
      binds_kernel_name &&
      has_functional_contract &&
      zero_crypto_imports) ||
      res),
} {
  kernel_present &&
  ec_spec_present &&
  ec_spec_nonempty &&
  binds_kernel_name &&
  has_functional_contract &&
  zero_crypto_imports
}
