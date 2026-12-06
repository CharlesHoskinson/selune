///|
test "v4_parent_valid and v4_topo_step_valid boundaries" {
  assert_true(@v4_proofs.v4_parent_valid(0, -1, 3))
  assert_true(@v4_proofs.v4_parent_valid(2, 1, 3))
  assert_false(@v4_proofs.v4_parent_valid(1, 1, 3))
  assert_false(@v4_proofs.v4_parent_valid(2, 99, 3))
  assert_true(@v4_proofs.v4_topo_step_valid(-1, 0, 3))
  assert_true(@v4_proofs.v4_topo_step_valid(0, 2, 3))
  assert_false(@v4_proofs.v4_topo_step_valid(2, 1, 3))
  assert_false(@v4_proofs.v4_topo_step_valid(1, 3, 3))
}

///|
test "v4_slice_fits prevents 32-bit wraparound and checks alignment" {
  assert_true(@v4_proofs.v4_slice_fits(64, 16, 48, 16))
  assert_false(@v4_proofs.v4_slice_fits(64, 18, 16, 4))
  // Wraparound negative control: offset + count would wrap Int32
  assert_false(@v4_proofs.v4_slice_fits(2147483647, 2147483632, 32, 16))
  assert_true(@v4_proofs.v4_slice_fits(2147483647, 2147483632, 15, 16))
}

///|
test "v4_lease_transition_ok fences published bytes and stale generations" {
  assert_eq(@v4_proofs.v4_lease_transition_ok(0, 1, -1, 0), (true, 1))
  assert_eq(@v4_proofs.v4_lease_transition_ok(1, 1, 1, 1), (true, 2))
  assert_eq(@v4_proofs.v4_lease_transition_ok(2, 1, 1, 2), (false, 2))
  assert_eq(@v4_proofs.v4_lease_transition_ok(2, 2, 1, 3), (false, 2))
  assert_eq(@v4_proofs.v4_lease_transition_ok(2, 1, 1, 3), (true, 0))
}

///|
test "v4_worker_ticket_admit and v4_backend_select and v4_handle_generation_admit" {
  assert_eq(@v4_proofs.v4_worker_ticket_admit(2, 5, 2, 5, 0, 3), (true, 2))
  assert_eq(@v4_proofs.v4_worker_ticket_admit(2, 5, 1, 5, 0, 3), (false, 3))
  assert_eq(@v4_proofs.v4_worker_ticket_admit(2, 5, 2, 5, 1, 3), (false, 3))
  assert_eq(@v4_proofs.v4_backend_select(1, 1), 1)
  assert_eq(@v4_proofs.v4_backend_select(0, 1), 2)
  assert_eq(@v4_proofs.v4_backend_select(0, 0), 3)
  assert_true(@v4_proofs.v4_handle_generation_admit(3, 3, 1, 1))
  assert_false(@v4_proofs.v4_handle_generation_admit(3, 2, 1, 1))
  assert_false(@v4_proofs.v4_handle_generation_admit(3, 3, 0, 1))
}

///|
test "v4_glb_header_valid and v4_accessor_span_fits overflow safety" {
  let magic = 1179937895
  // 12 header + 8 json hdr + 16 json + 8 bin hdr + 32 bin = 76
  assert_true(@v4_proofs.v4_glb_header_valid(magic, 2, 76, 76, 16, 1, 32))
  assert_true(@v4_proofs.v4_glb_header_valid(magic, 2, 36, 36, 16, 0, 0))
  assert_false(@v4_proofs.v4_glb_header_valid(magic, 1, 36, 36, 16, 0, 0))
  assert_false(@v4_proofs.v4_glb_header_valid(magic, 2, 76, 72, 16, 1, 32))
  assert_false(
    @v4_proofs.v4_glb_header_valid(
      magic, 2, 2147483647, 2147483647, 2147483644, 1, 2147483644,
    ),
  )

  assert_true(@v4_proofs.v4_accessor_span_fits(64, 16, 3, 16, 12))
  assert_false(@v4_proofs.v4_accessor_span_fits(64, 48, 2, 16, 12))
  // Multiplication overflow negative control: count * stride would overflow Int32
  assert_false(
    @v4_proofs.v4_accessor_span_fits(64, 0, 2147483647, 2147483647, 4),
  )
  assert_true(@v4_proofs.v4_accessor_span_fits(64, 64, 0, 0, 12))
}

///|
test "v4_rational_valid and v4_review_matches" {
  assert_true(@v4_proofs.v4_rational_valid(12, 0, 24, 24, 1))
  assert_false(@v4_proofs.v4_rational_valid(-1, 0, 24, 24, 1))
  assert_false(@v4_proofs.v4_rational_valid(25, 0, 24, 24, 1))
  assert_false(@v4_proofs.v4_rational_valid(12, 0, 24, 24, 0))

  assert_true(@v4_proofs.v4_review_matches(2, 1, 24, 2, 1, 24, 2, 1, 1, 0))
  assert_false(@v4_proofs.v4_review_matches(2, 1, 24, 2, 1, 24, 3, 1, 1, 0))
  assert_true(@v4_proofs.v4_review_matches(2, 1, 24, 2, 1, 24, 3, 1, 1, 1))
  assert_false(@v4_proofs.v4_review_matches(2, 1, 24, 1, 1, 24, 1, 1, 1, 1))
}

///|
test "v4_job_settle_valid, v4_publish_cas_valid, and v4_hot_reload_admit" {
  assert_eq(@v4_proofs.v4_job_settle_valid(1, 2, 1, 2, 0), (true, 1))
  assert_eq(@v4_proofs.v4_job_settle_valid(1, 2, 0, 2, 0), (false, 0))
  assert_eq(@v4_proofs.v4_job_settle_valid(1, 2, 1, 1, 0), (false, 0))
  assert_eq(@v4_proofs.v4_job_settle_valid(1, 2, 1, 2, 1), (false, 1))

  assert_eq(@v4_proofs.v4_publish_cas_valid(3, 10, 3, 1, 1), (true, 4))
  assert_eq(@v4_proofs.v4_publish_cas_valid(10, 10, 10, 1, 1), (false, 10))
  assert_eq(@v4_proofs.v4_publish_cas_valid(3, 10, 2, 1, 1), (false, 3))
  assert_eq(@v4_proofs.v4_publish_cas_valid(3, 10, 3, 0, 1), (false, 3))
  assert_eq(@v4_proofs.v4_publish_cas_valid(3, 10, 3, 1, 0), (false, 3))

  assert_eq(@v4_proofs.v4_hot_reload_admit(3, 2, 3, 1), (true, 3))
  assert_eq(@v4_proofs.v4_hot_reload_admit(3, 2, 1, 1), (false, 2))
  assert_eq(@v4_proofs.v4_hot_reload_admit(3, 2, 3, 0), (false, 2))
}

///|
test "v4_slab_subslice_fits and v4_shared_transport_admit (Phase 0 invariants)" {
  assert_true(@v4_proofs.v4_slab_subslice_fits(1024, 256, 128, 640, 4))
  assert_false(@v4_proofs.v4_slab_subslice_fits(1024, 256, 128, 644, 4))
  assert_false(@v4_proofs.v4_slab_subslice_fits(1024, 258, 128, 64, 4))
  assert_false(
    @v4_proofs.v4_slab_subslice_fits(2147483647, 2147483640, 16, 4, 4),
  )

  assert_eq(@v4_proofs.v4_shared_transport_admit(1, 1, 1, 1), 1)
  assert_eq(@v4_proofs.v4_shared_transport_admit(0, 1, 1, 1), 0)
  assert_eq(@v4_proofs.v4_shared_transport_admit(1, 0, 1, 1), 0)
  assert_eq(@v4_proofs.v4_shared_transport_admit(1, 1, 0, 1), 0)
  assert_eq(@v4_proofs.v4_shared_transport_admit(1, 1, 1, 0), 0)
}

///|
test "Wave 3 bridging kernels: glb chunk/padding/typed accessor/meshopt, stage/human, rollback, IK" {
  // SWB4-041 chunk & bin padding
  assert_true(@v4_proofs.v4_glb_chunk_fits(76, 12, 16))
  assert_false(@v4_proofs.v4_glb_chunk_fits(76, 12, 18))
  assert_false(@v4_proofs.v4_glb_chunk_fits(76, 72, 4))
  assert_true(@v4_proofs.v4_bin_padding_valid(29, 32))
  assert_false(@v4_proofs.v4_bin_padding_valid(28, 32))
  assert_false(@v4_proofs.v4_bin_padding_valid(29, 30))

  // SWB4-042 6-arg typed accessor span
  assert_true(@v4_proofs.v4_accessor_span_fits_typed(64, 16, 3, 4, 3, 16))
  assert_true(@v4_proofs.v4_accessor_span_fits_typed(48, 0, 4, 4, 3, 0))
  assert_false(@v4_proofs.v4_accessor_span_fits_typed(64, 48, 2, 4, 3, 16))
  assert_false(
    @v4_proofs.v4_accessor_span_fits_typed(64, 0, 2147483647, 4, 4, 2147483644),
  )

  // SWB4-044 meshopt decompressed len
  assert_true(@v4_proofs.v4_meshopt_decompressed_len_valid(100, 12, 1200, 67108864))
  assert_false(@v4_proofs.v4_meshopt_decompressed_len_valid(100, 12, 1204, 67108864))
  assert_false(@v4_proofs.v4_meshopt_decompressed_len_valid(2147483647, 16, 16, 67108864))

  // SWB4-124 / SWB4-126 review stage step & human approval
  assert_true(@v4_proofs.v4_stage_step_valid(0, 1, 1, 1, 1, 1))
  assert_false(@v4_proofs.v4_stage_step_valid(0, 2, 1, 1, 1, 1))
  assert_false(@v4_proofs.v4_stage_step_valid(2, 3, 1, 1, 1, 0))
  assert_true(@v4_proofs.v4_human_final_approval_valid(3, 1, 1, 1, 1, 1, 1))
  assert_false(@v4_proofs.v4_human_final_approval_valid(3, 1, 1, 0, 1, 1, 1))

  // SWB4-246 monotonic rollback CAS
  assert_eq(@v4_proofs.v4_rollback_cas_step_valid(3, 3, 10, 1, 1, 1, 1), (true, 4))
  assert_eq(@v4_proofs.v4_rollback_cas_step_valid(3, 2, 10, 1, 1, 1, 1), (false, 3))
  assert_eq(@v4_proofs.v4_rollback_cas_step_valid(3, 3, 10, 4, 1, 1, 1), (false, 3))
  assert_eq(@v4_proofs.v4_rollback_cas_step_valid(3, 3, 10, 1, 0, 1, 1), (false, 3))

  // SWB4-008 IK bound & single root-motion application
  assert_true(@v4_proofs.v4_ik_bound_and_root_motion_valid(16, 16, 1))
  assert_false(@v4_proofs.v4_ik_bound_and_root_motion_valid(17, 16, 1))
  assert_false(@v4_proofs.v4_ik_bound_and_root_motion_valid(8, 16, 2))
}
