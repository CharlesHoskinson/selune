///|
test "align_up_checked positive and one-premise drop controls (SWB5-011, SWB5-121)" {
  // Positive witnesses
  assert_eq(@v5_proofs.align_up_checked(256, 256, 1024), (true, 256))
  assert_eq(@v5_proofs.align_up_checked(0, 256, 1024), (true, 0))
  assert_eq(@v5_proofs.align_up_checked(1, 16, 16), (true, 16))
  assert_eq(@v5_proofs.align_up_checked(257, 256, 1024), (true, 512))
  // Drop controls: zero/negative align, limit exceeded on rounding, negative inputs, Int32 overflow
  assert_eq(@v5_proofs.align_up_checked(256, 0, 1024), (false, 0))
  assert_eq(@v5_proofs.align_up_checked(256, -16, 1024), (false, 0))
  assert_eq(@v5_proofs.align_up_checked(1023, 16, 1023), (false, 0))
  assert_eq(@v5_proofs.align_up_checked(-1, 16, 1024), (false, 0))
  assert_eq(@v5_proofs.align_up_checked(16, 16, -1), (false, 0))
  assert_eq(@v5_proofs.align_up_checked(2147483647, 16, 2147483647), (false, 0))
}

///|
test "checked_record_offset positive and one-premise drop controls (SWB5-011, SWB5-121)" {
  // Positive witnesses
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 256, 256, 512), (true, 256))
  assert_eq(@v5_proofs.checked_record_offset(64, 0, 256, 256, 320), (true, 64))
  assert_eq(@v5_proofs.checked_record_offset(0, 2, 256, 48, 560), (true, 512))
  // Drop controls: cap 511, product overflow, stride < record_len, bad base/index/record_len
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 256, 256, 511), (false, 0))
  assert_eq(
    @v5_proofs.checked_record_offset(0, 10000000, 256, 256, 2147483647),
    (false, 0),
  )
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 128, 256, 512), (false, 0))
  assert_eq(@v5_proofs.checked_record_offset(-1, 1, 256, 256, 512), (false, 0))
  assert_eq(@v5_proofs.checked_record_offset(0, -1, 256, 256, 512), (false, 0))
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 256, 0, 512), (false, 0))
}

///|
test "owns_disjoint_slice positive and one-premise drop controls (SWB5-023, SWB5-027, SWB5-028)" {
  // Positive witnesses: adjacent 16-byte spans in either order
  assert_true(@v5_proofs.owns_disjoint_slice(1, 1, 1, 0, 16, 16, 16, 64))
  assert_true(@v5_proofs.owns_disjoint_slice(1, 1, 1, 16, 16, 0, 16, 64))
  // Drop controls: 1-byte overlap, stale owner A/B, capacity exceeded, inactive gen, overflow
  assert_false(@v5_proofs.owns_disjoint_slice(1, 1, 1, 0, 16, 15, 16, 64))
  assert_false(@v5_proofs.owns_disjoint_slice(2, 1, 2, 0, 16, 16, 16, 64))
  assert_false(@v5_proofs.owns_disjoint_slice(2, 2, 1, 0, 16, 16, 16, 64))
  assert_false(@v5_proofs.owns_disjoint_slice(1, 1, 1, 0, 16, 16, 16, 31))
  assert_false(@v5_proofs.owns_disjoint_slice(0, 0, 0, 0, 16, 16, 16, 64))
  assert_false(@v5_proofs.owns_disjoint_slice(1, 1, 1, 0, 0, 16, 16, 64))
  assert_false(
    @v5_proofs.owns_disjoint_slice(1, 1, 1, 0, 16, 2147483640, 16, 2147483647),
  )
}

///|
test "fits_byte_budget positive and one-premise drop controls (SWB5-023, SWB5-047)" {
  // Positive witness
  assert_true(@v5_proofs.fits_byte_budget(256, 256, 512))
  assert_true(@v5_proofs.fits_byte_budget(0, 0, 0))
  // Drop controls: over by 1, negative used/requested/limit, 32-bit sum wraparound
  assert_false(@v5_proofs.fits_byte_budget(256, 257, 512))
  assert_false(@v5_proofs.fits_byte_budget(-1, 256, 512))
  assert_false(@v5_proofs.fits_byte_budget(256, -1, 512))
  assert_false(@v5_proofs.fits_byte_budget(0, 0, -1))
  assert_false(@v5_proofs.fits_byte_budget(2147483640, 16, 2147483647))
}

///|
test "graph_admissible positive and one-premise drop controls (SWB5-061..063, SWB5-072)" {
  // Positive witness: opaque(0) -> snapshot_resolve(1) -> foreground(2) -> final_resolve(3) -> post(4)
  assert_true(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
      false,
    ),
  )
  // Drop 1: remove final resolve with MSAA enabled
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, false, true, true, true, 0, 1, 2, 3, 4, true, true, true,
      false,
    ),
  )
  // Drop 2: route active write attachment back into pass (rw feedback)
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
      true,
    ),
  )
  // Drop 3: unsupported profile
  assert_false(
    @v5_proofs.graph_admissible(
      false, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
      false,
    ),
  )
  // Drop 4: stale target generation
  assert_false(
    @v5_proofs.graph_admissible(
      true, 2, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, true,
      false,
    ),
  )
  // Drop 5: drop MSAA depth preservation
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, false, true, true, 0, 1, 2, 3, 4, true, true, true,
      false,
    ),
  )
  // Drop 6: SSAO without single-sample replay
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, true, true, false, 0, 1, 2, 3, 4, true, true, true,
      false,
    ),
  )
  // Drop 7: post scheduled before final resolve
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, true, true, true, 0, 1, 2, 4, 3, true, true, true,
      false,
    ),
  )
  // Drop 8: incompatible producer / cycle / aliased write attachment
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, false, true, true,
      false,
    ),
  )
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, false, true,
      false,
    ),
  )
  assert_false(
    @v5_proofs.graph_admissible(
      true, 1, 1, true, true, true, true, true, 0, 1, 2, 3, 4, true, true, false,
      false,
    ),
  )
}

///|
test "capture_identity_equal positive and one-premise drop controls (SWB5-068)" {
  assert_true(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 24, 401, 501,
    ),
  )
  // Drop clip
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 2, 12, 24, 401, 501,
    ),
  )
  // Drop sample numerator and denominator
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 13, 24, 401, 501,
    ),
  )
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 48, 401, 501,
    ),
  )
  // Drop asset digest
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 102, 201, 301, 1, 12, 24, 401, 501,
    ),
  )
  // Drop color profile
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 24, 401, 502,
    ),
  )
  // Drop profile, fixture, scene setup, and invalid zero denominator
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 202, 301, 1, 12, 24, 401, 501,
    ),
  )
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 302, 1, 12, 24, 401, 501,
    ),
  )
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 24, 401, 501, 101, 201, 301, 1, 12, 24, 402, 501,
    ),
  )
  assert_false(
    @v5_proofs.capture_identity_equal(
      101, 201, 301, 1, 12, 0, 401, 501, 101, 201, 301, 1, 12, 0, 401, 501,
    ),
  )
}

///|
test "generation_equal positive and one-premise drop controls (SWB5-045, SWB5-072, SWB5-084)" {
  assert_true(@v5_proofs.generation_equal(3, 3))
  assert_false(@v5_proofs.generation_equal(3, 2))
  assert_false(@v5_proofs.generation_equal(3, 4))
  assert_false(@v5_proofs.generation_equal(0, 0))
  assert_false(@v5_proofs.generation_equal(-1, -1))
}

///|
test "can_attach_evidence positive and one-premise drop controls (SWB5-127)" {
  // Positive: attach L1 current-tree model evidence (passed=1) as L1
  assert_true(@v5_proofs.can_attach_evidence(1001, 1001, 1, 1, 1, 1, 1, 1))
  // Positive: attach L3 current-tree model evidence (proved=0) as L3
  assert_true(@v5_proofs.can_attach_evidence(1001, 1001, 1, 1, 0, 0, 3, 3))
  // Drop tree
  assert_false(@v5_proofs.can_attach_evidence(1001, 1002, 1, 1, 1, 1, 1, 1))
  // Drop tier non-upgrade: promote L1 to L3
  assert_false(@v5_proofs.can_attach_evidence(1001, 1001, 1, 1, 1, 1, 1, 3))
  // Drop scope: substitute implementation scope (2) vs model receipt (1)
  assert_false(@v5_proofs.can_attach_evidence(1001, 1001, 2, 1, 1, 1, 1, 1))
  // Drop exact verdict: upgrade unknown (6) to passed (1)
  assert_false(@v5_proofs.can_attach_evidence(1001, 1001, 1, 1, 6, 1, 1, 1))
  // Drop tier-verdict rule: claim proved (0) at L1 (1)
  assert_false(@v5_proofs.can_attach_evidence(1001, 1001, 1, 1, 0, 0, 1, 1))
  // Drop vocabulary bounds
  assert_false(@v5_proofs.can_attach_evidence(1001, 1001, 1, 1, 10, 10, 1, 1))
  assert_false(@v5_proofs.can_attach_evidence(1001, 1001, 1, 1, 1, 1, 4, 4))
}

///|
test "N02-A frozen ABI descriptor bounds re-check (SWB5-011, SWB5-121)" {
  // Material UBO: 256 B aligned to portable 256 B minUniformBufferOffsetAlignment
  assert_eq(@v5_proofs.align_up_checked(256, 256, 1024), (true, 256))
  // UV table: 14 entries * 48 B = 672 B raw -> 768 B dynamic stride at 256 B align
  assert_eq(@v5_proofs.align_up_checked(672, 256, 1024), (true, 768))
  assert_eq(@v5_proofs.align_up_checked(672, 256, 767), (false, 0))
  // Local UV entries 0..13 fit inside 672 B; index 14 is refused
  assert_eq(@v5_proofs.checked_record_offset(0, 13, 48, 48, 672), (true, 624))
  assert_eq(@v5_proofs.checked_record_offset(0, 14, 48, 48, 672), (false, 0))
  // Two aligned UV table slots (stride 768, record 672) fit in 1536 B; 1439 B fails
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 768, 672, 1536), (true, 768))
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 768, 672, 1439), (false, 0))
  // 80 B light record stride fits; overlapping 64 B stride refused
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 80, 80, 160), (true, 80))
  assert_eq(@v5_proofs.checked_record_offset(0, 1, 64, 80, 160), (false, 0))
  // Disjoint material UBO [0, 256) and aligned UV UBO [256, 1024)
  assert_true(@v5_proofs.owns_disjoint_slice(1, 1, 1, 0, 256, 256, 768, 1024))
  assert_false(@v5_proofs.owns_disjoint_slice(1, 1, 1, 0, 256, 255, 768, 1024))
  // Portable fragment stage budget: 11 material + 3 IBL + 1 shadow + 1 unit-15 = 16
  assert_true(@v5_proofs.fits_byte_budget(15, 1, 16))
  assert_false(@v5_proofs.fits_byte_budget(16, 1, 16))
}
