///|
/// Formally verified pure-integer Silverfire Q14 manual-gate and change-root
/// spec-gate kernels (`libs/validate/proofs/kernel.mbt`).
///
/// Discharged via `moon prove --deny-warn` under BOTH:
///   1. Default mathematical-Int prelude, AND
///   2. 32-bit signed machine-Int prelude (`prelude_proof_machine_int`).
///
/// Zero external imports, zero `proof_axiomatized` assumptions.
/// Directly imported and called by production code in `libs/validate`.

///|
/// Q14-17: Manual code-fact anchor resolution kernel.
/// An anchor is admissible iff the file exists, `1 <= line_no <= file_lines`,
/// the referenced symbol matches, and the live file SHA-256 digest matches.
pub fn q14_manual_anchor_admissible(
  path_exists : Bool,
  line_no : Int,
  file_lines : Int,
  symbol_matched : Bool,
  digest_matched : Bool,
) -> Bool where {
  proof_require: line_no >= 0 && file_lines >= 0,
  proof_ensure: res =>
    res ==
    (
      path_exists &&
      line_no >= 1 &&
      line_no <= file_lines &&
      symbol_matched &&
      digest_matched
    ) &&
    !(!path_exists && res) &&
    !(line_no < 1 && res) &&
    !(line_no > file_lines && res) &&
    !(!symbol_matched && res) &&
    !(!digest_matched && res),
} {
  path_exists &&
  line_no >= 1 &&
  line_no <= file_lines &&
  symbol_matched &&
  digest_matched
}

///|
/// Q14-18: Manual metric/verdict/level verification kernel.
/// A count, verdict, or level statement in the generated manual is admissible
/// iff it is backed by a verified Receipt whose decoded bytes, tree OID,
/// verdict word, evidence level, and metric value all match independently.
pub fn q14_manual_metric_admissible(
  has_receipt : Bool,
  receipt_bytes_verified : Bool,
  tree_matches : Bool,
  verdict_matches : Bool,
  level_matches : Bool,
  value_matches : Bool,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (
      has_receipt &&
      receipt_bytes_verified &&
      tree_matches &&
      verdict_matches &&
      level_matches &&
      value_matches
    ) &&
    !(!has_receipt && res) &&
    !(!receipt_bytes_verified && res) &&
    !(!tree_matches && res) &&
    !(!verdict_matches && res) &&
    !(!level_matches && res) &&
    !(!value_matches && res),
} {
  has_receipt &&
  receipt_bytes_verified &&
  tree_matches &&
  verdict_matches &&
  level_matches &&
  value_matches
}

///|
/// Q14-18 / W2-09: Rendered visible prose/table metric admissibility kernel.
/// Requires verified marker binding, non-empty receipt `reads`, every `read`
/// present and SHA-256 matched on the measured tree, exact equality of
/// rendered visible count, verdict, level, receipt digest, AND exact equality
/// of displayed package list and per-package subtotals against verified
/// per-package proof evidence (rejecting any hand-edited prose count, package
/// list, or subtotal even with intact markers).
pub fn q14_manual_rendered_metric_admissible(
  marker_admissible : Bool,
  reads_nonempty : Bool,
  all_reads_match_tree : Bool,
  rendered_count_matches : Bool,
  rendered_verdict_matches : Bool,
  rendered_level_matches : Bool,
  rendered_receipt_matches : Bool,
  rendered_packages_match : Bool,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (
      marker_admissible &&
      reads_nonempty &&
      all_reads_match_tree &&
      rendered_count_matches &&
      rendered_verdict_matches &&
      rendered_level_matches &&
      rendered_receipt_matches &&
      rendered_packages_match
    ) &&
    !(!marker_admissible && res) &&
    !(!reads_nonempty && res) &&
    !(!all_reads_match_tree && res) &&
    !(!rendered_count_matches && res) &&
    !(!rendered_verdict_matches && res) &&
    !(!rendered_level_matches && res) &&
    !(!rendered_receipt_matches && res) &&
    !(!rendered_packages_match && res),
} {
  marker_admissible &&
  reads_nonempty &&
  all_reads_match_tree &&
  rendered_count_matches &&
  rendered_verdict_matches &&
  rendered_level_matches &&
  rendered_receipt_matches &&
  rendered_packages_match
}

///|
/// Q14-18 / W2-09: Per-package proof evidence breakdown admissibility kernel.
/// When a receipt records per-package proof subtotals (`expected_pkg_count > 0`),
/// the displayed manual breakdown is admissible iff:
///   1. no unrun package path reference appears on the rendered metric line,
///   2. the displayed package list has exact cardinality (`rendered_pkg_count == expected_pkg_count`),
///   3. every expected `(package, count)` pair matches 1-to-1 (`matched_pkg_count == expected_pkg_count`),
///   4. the sum of per-package subtotals equals the verified total (`subtotal_sum == total_goals`),
///   5. every verified package count is positive (`all_pkg_counts_positive`).
/// When `expected_pkg_count == 0`, no package breakdown may be claimed (`rendered_pkg_count == 0`).
pub fn q14_manual_package_breakdown_admissible(
  expected_pkg_count : Int,
  rendered_pkg_count : Int,
  matched_pkg_count : Int,
  subtotal_sum : Int,
  total_goals : Int,
  all_pkg_counts_positive : Bool,
  no_unrun_pkg_refs : Bool,
) -> Bool where {
  proof_require: expected_pkg_count >= 0 &&
  rendered_pkg_count >= 0 &&
  matched_pkg_count >= 0 &&
  matched_pkg_count <= expected_pkg_count &&
  matched_pkg_count <= rendered_pkg_count &&
  subtotal_sum >= 0 &&
  total_goals >= 0,
  proof_ensure: res =>
    res ==
    (
      no_unrun_pkg_refs &&
      (
        (expected_pkg_count == 0 && rendered_pkg_count == 0) ||
        (
          expected_pkg_count > 0 &&
          rendered_pkg_count == expected_pkg_count &&
          matched_pkg_count == expected_pkg_count &&
          subtotal_sum == total_goals &&
          all_pkg_counts_positive
        )
      )
    ) &&
    !(!no_unrun_pkg_refs && res) &&
    !(expected_pkg_count > 0 && rendered_pkg_count != expected_pkg_count && res) &&
    !(expected_pkg_count > 0 && matched_pkg_count < expected_pkg_count && res) &&
    !(expected_pkg_count > 0 && subtotal_sum != total_goals && res) &&
    !(expected_pkg_count > 0 && !all_pkg_counts_positive && res) &&
    !(expected_pkg_count == 0 && rendered_pkg_count > 0 && res),
} {
  if !no_unrun_pkg_refs {
    false
  } else if expected_pkg_count == 0 {
    rendered_pkg_count == 0
  } else {
    rendered_pkg_count == expected_pkg_count &&
    matched_pkg_count == expected_pkg_count &&
    subtotal_sum == total_goals &&
    all_pkg_counts_positive
  }
}

///|
/// Q14-16 / W2-09: Git tree OID and external artifact placement admissibility kernel.
/// Rejects commit OIDs supplied as tree (`!is_tree_object`), stale/mismatched
/// tree OIDs (`!matches_head_tree`), and in-tree output paths (`!out_outside_repo`).
pub fn q14_manual_tree_oid_admissible(
  is_tree_object : Bool,
  matches_head_tree : Bool,
  out_outside_repo : Bool,
) -> Bool where {
  proof_ensure: res =>
    res == (is_tree_object && matches_head_tree && out_outside_repo) &&
    !(!is_tree_object && res) &&
    !(!matches_head_tree && res) &&
    !(!out_outside_repo && res),
} {
  is_tree_object && matches_head_tree && out_outside_repo
}

///|
/// Q14-23 & Q14-24: Change-root ledger layout kernel.
/// Strictly rejects any path under `openspec/specs`, any `obligations.delta.mars`
/// file, any path traversal, and any non-canonical OpenSpec ledger path.
pub fn q14_ledger_layout_admissible(
  is_under_openspec_specs : Bool,
  is_delta_file : Bool,
  is_canonical_change_root : Bool,
  has_traversal : Bool,
) -> Bool where {
  proof_ensure: res =>
    !(is_under_openspec_specs && res) &&
    !(is_delta_file && res) &&
    !(has_traversal && res) &&
    (!res || is_canonical_change_root) &&
    (
      res ==
      (
        !is_under_openspec_specs &&
        !is_delta_file &&
        !has_traversal &&
        is_canonical_change_root
      )
    ),
} {
  !is_under_openspec_specs &&
  !is_delta_file &&
  !has_traversal &&
  is_canonical_change_root
}

///|
/// Q14-27: Interoperability specification layout conformance kernel.
/// Accepts a spec document iff it states `openspec/changes/<change>/obligations.mars`
/// as canonical and does NOT prescribe legacy `openspec/specs` or `obligations.delta.mars`.
pub fn q14_interop_doc_conforms(
  has_canonical_change_root : Bool,
  prescribes_legacy_specs_dir : Bool,
  prescribes_legacy_delta : Bool,
) -> Bool where {
  proof_ensure: res =>
    res ==
    (
      has_canonical_change_root &&
      !prescribes_legacy_specs_dir &&
      !prescribes_legacy_delta
    ) &&
    !(!has_canonical_change_root && res) &&
    !(prescribes_legacy_specs_dir && res) &&
    !(prescribes_legacy_delta && res),
} {
  has_canonical_change_root &&
  !prescribes_legacy_specs_dir &&
  !prescribes_legacy_delta
}

///|
test "q14 proved kernels witness and negative controls" {
  // Q14-17
  assert_true(q14_manual_anchor_admissible(true, 10, 50, true, true))
  assert_false(q14_manual_anchor_admissible(false, 10, 50, true, true))
  assert_false(q14_manual_anchor_admissible(true, 0, 50, true, true))
  assert_false(q14_manual_anchor_admissible(true, 51, 50, true, true))
  assert_false(q14_manual_anchor_admissible(true, 10, 50, false, true))
  assert_false(q14_manual_anchor_admissible(true, 10, 50, true, false))

  // Q14-18
  assert_true(q14_manual_metric_admissible(true, true, true, true, true, true))
  assert_false(q14_manual_metric_admissible(false, true, true, true, true, true))
  assert_false(q14_manual_metric_admissible(true, false, true, true, true, true))
  assert_false(q14_manual_metric_admissible(true, true, false, true, true, true))
  assert_false(q14_manual_metric_admissible(true, true, true, false, true, true))
  assert_false(q14_manual_metric_admissible(true, true, true, true, false, true))
  assert_false(q14_manual_metric_admissible(true, true, true, true, true, false))

  // Q14-23 / Q14-24
  assert_true(q14_ledger_layout_admissible(false, false, true, false))
  assert_false(q14_ledger_layout_admissible(true, false, false, false))
  assert_false(q14_ledger_layout_admissible(false, true, false, false))
  assert_false(q14_ledger_layout_admissible(false, false, true, true))
  assert_false(q14_ledger_layout_admissible(false, false, false, false))

  // Q14-18 rendered metric + package breakdown + tree OID
  assert_true(
    q14_manual_rendered_metric_admissible(true, true, true, true, true, true, true, true),
  )
  assert_false(
    q14_manual_rendered_metric_admissible(true, false, true, true, true, true, true, true),
  )
  assert_false(
    q14_manual_rendered_metric_admissible(true, true, false, true, true, true, true, true),
  )
  assert_false(
    q14_manual_rendered_metric_admissible(true, true, true, false, true, true, true, true),
  )
  assert_false(
    q14_manual_rendered_metric_admissible(true, true, true, true, false, true, true, true),
  )
  assert_false(
    q14_manual_rendered_metric_admissible(true, true, true, true, true, false, true, true),
  )
  assert_false(
    q14_manual_rendered_metric_admissible(true, true, true, true, true, true, false, true),
  )
  assert_false(
    q14_manual_rendered_metric_admissible(true, true, true, true, true, true, true, false),
  )
  assert_true(q14_manual_package_breakdown_admissible(2, 2, 2, 16, 16, true, true))
  assert_true(q14_manual_package_breakdown_admissible(0, 0, 0, 0, 11, true, true))
  assert_false(q14_manual_package_breakdown_admissible(2, 3, 2, 16, 16, true, true))
  assert_false(q14_manual_package_breakdown_admissible(2, 2, 1, 16, 16, true, true))
  assert_false(q14_manual_package_breakdown_admissible(2, 2, 2, 15, 16, true, true))
  assert_false(q14_manual_package_breakdown_admissible(2, 2, 2, 16, 16, false, true))
  assert_false(q14_manual_package_breakdown_admissible(2, 2, 2, 16, 16, true, false))
  assert_false(q14_manual_package_breakdown_admissible(0, 1, 0, 0, 11, true, true))
  assert_true(q14_manual_tree_oid_admissible(true, true, true))
  assert_false(q14_manual_tree_oid_admissible(false, true, true))
  assert_false(q14_manual_tree_oid_admissible(true, false, true))
  assert_false(q14_manual_tree_oid_admissible(true, true, false))

  // Q14-27
  assert_true(q14_interop_doc_conforms(true, false, false))
  assert_false(q14_interop_doc_conforms(false, false, false))
  assert_false(q14_interop_doc_conforms(true, true, false))
  assert_false(q14_interop_doc_conforms(true, false, true))
}
