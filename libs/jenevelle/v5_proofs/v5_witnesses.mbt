///|
/// Positive reachability witnesses and one-premise drop negative controls for all
/// 8 `v5_proofs` production kernels (`WD-SF-007`, `WD-SF-009`).
/// Each private function directly invokes its production kernel in `v5_kernels.mbt`
/// and is discharged by `moon prove` under BOTH the default mathematical-Int prelude
/// and `prelude_proof_machine_int` with a normalized WhyML `contract_digest`.

///|
fn wit_align_up_checked_positive() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok1, v1) = align_up_checked(256, 256, 1024)
  let (ok2, v2) = align_up_checked(257, 256, 1024)
  ok1 && v1 == 256 && ok2 && v2 == 512
}

///|
fn drop_align_up_checked_zero_alignment() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = align_up_checked(256, 0, 1024)
  ok
}

///|
fn drop_align_up_checked_limit_exceeded() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = align_up_checked(1023, 16, 1023)
  ok
}

///|
fn drop_align_up_checked_overflow() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = align_up_checked(2147483647, 16, 2147483647)
  ok
}

///|
fn wit_checked_record_offset_positive() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok, off) = checked_record_offset(0, 1, 256, 256, 512)
  ok && off == 256
}

///|
fn drop_checked_record_offset_cap_511() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = checked_record_offset(0, 1, 256, 256, 511)
  ok
}

///|
fn drop_checked_record_offset_product_overflow() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = checked_record_offset(0, 10000000, 256, 256, 2147483647)
  ok
}

///|
fn drop_checked_record_offset_bad_stride() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = checked_record_offset(0, 1, 128, 256, 512)
  ok
}

///|
fn wit_owns_disjoint_slice_positive() -> Bool where {
  proof_ensure: res => res,
} {
  owns_disjoint_slice(1, 1, 1, 0, 16, 16, 16, 64)
}

///|
fn drop_owns_disjoint_slice_overlap() -> Bool where {
  proof_ensure: res => !res,
} {
  owns_disjoint_slice(1, 1, 1, 0, 16, 15, 16, 64)
}

///|
fn drop_owns_disjoint_slice_stale_owner() -> Bool where {
  proof_ensure: res => !res,
} {
  owns_disjoint_slice(2, 1, 2, 0, 16, 16, 16, 64)
}

///|
fn drop_owns_disjoint_slice_exceed_cap() -> Bool where {
  proof_ensure: res => !res,
} {
  owns_disjoint_slice(1, 1, 1, 0, 16, 16, 16, 31)
}

///|
fn wit_fits_byte_budget_positive() -> Bool where {
  proof_ensure: res => res,
} {
  fits_byte_budget(256, 256, 512)
}

///|
fn drop_fits_byte_budget_over_by_one() -> Bool where {
  proof_ensure: res => !res,
} {
  fits_byte_budget(256, 257, 512)
}

///|
fn drop_fits_byte_budget_negative() -> Bool where {
  proof_ensure: res => !res,
} {
  fits_byte_budget(-1, 256, 512) || fits_byte_budget(256, -1, 512)
}

///|
fn drop_fits_byte_budget_overflow() -> Bool where {
  proof_ensure: res => !res,
} {
  fits_byte_budget(2147483640, 16, 2147483647)
}

///|
fn wit_graph_admissible_positive() -> Bool where {
  proof_ensure: res => res,
} {
  graph_admissible(
    true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
    false,
  )
}

///|
fn drop_graph_admissible_no_final_resolve() -> Bool where {
  proof_ensure: res => !res,
} {
  graph_admissible(
    true, 1, 1, true, false, true, true, true, 0, 1, 2, 3, 4, true, true, true,
    false,
  )
}

///|
fn drop_graph_admissible_rw_feedback() -> Bool where {
  proof_ensure: res => !res,
} {
  graph_admissible(
    true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
    true,
  )
}

///|
fn drop_graph_admissible_stale_target_gen() -> Bool where {
  proof_ensure: res => !res,
} {
  graph_admissible(
    true, 2, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
    false,
  )
}

///|
fn drop_graph_admissible_unsupported_profile() -> Bool where {
  proof_ensure: res => !res,
} {
  graph_admissible(
    false, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
    false,
  )
}

///|
fn wit_capture_identity_equal_positive() -> Bool where {
  proof_ensure: res => res,
} {
  capture_identity_equal(
    101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 24, 401, 501,
  )
}

///|
fn drop_capture_identity_equal_clip() -> Bool where {
  proof_ensure: res => !res,
} {
  capture_identity_equal(
    101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 2, 12, 24, 401, 501,
  )
}

///|
fn drop_capture_identity_equal_sample() -> Bool where {
  proof_ensure: res => !res,
} {
  capture_identity_equal(
    101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 13, 24, 401, 501,
  )
}

///|
fn drop_capture_identity_equal_asset_digest() -> Bool where {
  proof_ensure: res => !res,
} {
  capture_identity_equal(
    101, 201, 301, 1, 12, 24, 401, 501, 102, 201, 301, 1, 12, 24, 401, 501,
  )
}

///|
fn drop_capture_identity_equal_color_profile() -> Bool where {
  proof_ensure: res => !res,
} {
  capture_identity_equal(
    101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 24, 401, 502,
  )
}

///|
fn wit_generation_equal_positive() -> Bool where {
  proof_ensure: res => res,
} {
  generation_equal(3, 3)
}

///|
fn drop_generation_equal_preceding() -> Bool where {
  proof_ensure: res => !res,
} {
  generation_equal(3, 2)
}

///|
fn wit_can_attach_evidence_positive() -> Bool where {
  proof_ensure: res => res,
} {
  can_attach_evidence(1001, 1001, 1, 1, 1, 1, 1, 1)
}

///|
fn drop_can_attach_evidence_tree() -> Bool where {
  proof_ensure: res => !res,
} {
  can_attach_evidence(1001, 1002, 1, 1, 1, 1, 1, 1)
}

///|
fn drop_can_attach_evidence_tier_upgrade() -> Bool where {
  proof_ensure: res => !res,
} {
  can_attach_evidence(1001, 1001, 1, 1, 1, 1, 1, 3)
}

///|
fn drop_can_attach_evidence_scope() -> Bool where {
  proof_ensure: res => !res,
} {
  can_attach_evidence(1001, 1001, 2, 1, 1, 1, 1, 1)
}

///|
fn drop_can_attach_evidence_verdict_upgrade() -> Bool where {
  proof_ensure: res => !res,
} {
  can_attach_evidence(1001, 1001, 1, 1, 6, 1, 1, 1)
}

///|
fn init {
  let _ = wit_align_up_checked_positive()
  let _ = drop_align_up_checked_zero_alignment()
  let _ = drop_align_up_checked_limit_exceeded()
  let _ = drop_align_up_checked_overflow()
  let _ = wit_checked_record_offset_positive()
  let _ = drop_checked_record_offset_cap_511()
  let _ = drop_checked_record_offset_product_overflow()
  let _ = drop_checked_record_offset_bad_stride()
  let _ = wit_owns_disjoint_slice_positive()
  let _ = drop_owns_disjoint_slice_overlap()
  let _ = drop_owns_disjoint_slice_stale_owner()
  let _ = drop_owns_disjoint_slice_exceed_cap()
  let _ = wit_fits_byte_budget_positive()
  let _ = drop_fits_byte_budget_over_by_one()
  let _ = drop_fits_byte_budget_negative()
  let _ = drop_fits_byte_budget_overflow()
  let _ = wit_graph_admissible_positive()
  let _ = drop_graph_admissible_no_final_resolve()
  let _ = drop_graph_admissible_rw_feedback()
  let _ = drop_graph_admissible_stale_target_gen()
  let _ = drop_graph_admissible_unsupported_profile()
  let _ = wit_capture_identity_equal_positive()
  let _ = drop_capture_identity_equal_clip()
  let _ = drop_capture_identity_equal_sample()
  let _ = drop_capture_identity_equal_asset_digest()
  let _ = drop_capture_identity_equal_color_profile()
  let _ = wit_generation_equal_positive()
  let _ = drop_generation_equal_preceding()
  let _ = wit_can_attach_evidence_positive()
  let _ = drop_can_attach_evidence_tree()
  let _ = drop_can_attach_evidence_tier_upgrade()
  let _ = drop_can_attach_evidence_scope()
  let _ = drop_can_attach_evidence_verdict_upgrade()
}
