///|
fn valid_tree_hex() -> String {
  "8df7c34972fb64e36e3077615f60eacffb264426"
}

///|
fn valid_sha256(ch : String) -> String {
  let buf = StringBuilder()
  for i = 0; i < 64; i = i + 1 {
    buf.write_string(ch)
  }
  buf.to_string()
}

///|
fn sample_frame_input() -> FrameInput {
  {
    tree: valid_tree_hex(),
    scene_revision: valid_sha256("a"),
    artifact_sha256: valid_sha256("b"),
    clip: "walk_cycle_01",
    rational_sample: { num: 6, den: 24 },
    scene_ticket: 42,
    renderer_generation: 3,
    profile_sha256: valid_sha256("c"),
  }
}

///|
test "validate_frame_input accepts valid v5 8-tuple and rejects malformed fields" {
  let ok_frame = sample_frame_input()
  assert_eq(validate_frame_input(ok_frame), Ok(ok_frame))

  assert_true(
    validate_frame_input({ ..ok_frame, tree: "not-hex" }) is Err(InvalidTree(_)),
  )
  assert_true(
    validate_frame_input({ ..ok_frame, scene_revision: "ABCDEF" })
    is Err(InvalidSceneRevisionDigest(_)),
  )
  assert_true(
    validate_frame_input({ ..ok_frame, artifact_sha256: valid_sha256("g") })
    is Err(InvalidArtifactDigest(_)),
  )
  assert_true(validate_frame_input({ ..ok_frame, clip: "" }) is Err(EmptyClip))
  assert_true(
    validate_frame_input({ ..ok_frame, rational_sample: { num: 1, den: 0 } })
    is Err(InvalidRationalSample(..)),
  )
  assert_true(
    validate_frame_input({ ..ok_frame, rational_sample: { num: -1, den: 24 } })
    is Err(InvalidRationalSample(..)),
  )
  assert_true(
    validate_frame_input({ ..ok_frame, scene_ticket: -1 })
    is Err(NegativeSceneTicket(-1)),
  )
  assert_true(
    validate_frame_input({ ..ok_frame, renderer_generation: -2 })
    is Err(NegativeRendererGeneration(-2)),
  )
  assert_true(
    validate_frame_input({ ..ok_frame, profile_sha256: "deadbeef" })
    is Err(InvalidProfileDigest(_)),
  )
}

///|
test "verify_worker_reply enforces exact 8-tuple and buffer descriptor generation/alignment" {
  let expected = sample_frame_input()
  let good_buf : ValidatedBufferDescriptor = {
    buffer_id: "material_ubo",
    byte_offset: 256,
    byte_length: 256,
    align: 256,
    generation: 3,
  }
  assert_eq(
    verify_worker_reply(expected, { frame: expected, buffers: [good_buf] }),
    Ok(()),
  )

  assert_true(
    verify_worker_reply(expected, {
      frame: { ..expected, scene_ticket: 41 },
      buffers: [good_buf],
    })
    is Err(StaleSceneTicket(expected=42, actual=41)),
  )
  assert_true(
    verify_worker_reply(expected, {
      frame: { ..expected, renderer_generation: 2 },
      buffers: [good_buf],
    })
    is Err(StaleRendererGeneration(expected=3, actual=2)),
  )
  assert_true(
    verify_worker_reply(expected, {
      frame: { ..expected, profile_sha256: valid_sha256("d") },
      buffers: [good_buf],
    })
    is Err(FieldMismatch(field="profile_sha256")),
  )
  assert_true(
    verify_worker_reply(expected, {
      frame: expected,
      buffers: [{ ..good_buf, generation: 2 }],
    })
    is Err(InvalidBufferDescriptor(buffer_id="material_ubo", ..)),
  )
  assert_true(
    verify_worker_reply(expected, {
      frame: expected,
      buffers: [{ ..good_buf, byte_offset: 128 }],
    })
    is Err(InvalidBufferDescriptor(buffer_id="material_ubo", ..)),
  )
}

///|
test "classify_backend_execution enforces 4-condition hardware_webgpu qualification" {
  let qualified : HardwareAdapterObservation = {
    adapter_present: true,
    is_fallback_adapter: Some(false),
    vendor: "nvidia",
    architecture: "blackwell",
    device: "",
    description: "",
    native_submit_verified: true,
    host_graphics_corroborated: true,
    known_software_renderer: false,
    webgl2_live: false,
    static_checkpoint_rendered: true,
  }
  assert_eq(classify_backend_execution(qualified), HardwareWebGPU)
  assert_eq(
    classify_backend_execution({ ..qualified, known_software_renderer: true }),
    SoftwareWebGPU,
  )
  assert_eq(
    classify_backend_execution({ ..qualified, is_fallback_adapter: None }),
    Unknown,
  )
  assert_eq(
    classify_backend_execution({
      ..qualified,
      host_graphics_corroborated: false,
    }),
    Unknown,
  )
  assert_eq(
    classify_backend_execution({
      ..qualified,
      adapter_present: false,
      webgl2_live: true,
    }),
    WebGL2Fallback,
  )
}

///|
test "evidence tier lattice is non-upgradable and verdict vocabulary is exact 10 values" {
  assert_true(can_claim_evidence_tier(L0, L0))
  assert_true(can_claim_evidence_tier(L3, L2))
  assert_false(can_claim_evidence_tier(L0, L1))
  assert_false(can_claim_evidence_tier(L1, L2))
  assert_false(can_claim_evidence_tier(L2, L3))

  let all = all_evidence_verdicts()
  assert_eq(all.length(), 10)
  for i = 0; i < all.length(); i = i + 1 {
    let v = all[i]
    assert_eq(EvidenceVerdict::parse(v.label()), Some(v))
  }
  assert_eq(EvidenceVerdict::parse("ok"), None)
  assert_eq(EvidenceVerdict::parse("green"), None)
  assert_true(EvidenceVerdict::Unknown.is_inconclusive())
  assert_false(EvidenceVerdict::Unknown.is_positive_terminal())
}

///|
test "validate_pass_order accepts canonical linear HDR graph and rejects early post reads" {
  let canonical : Array[PassOrderStage] = [
    SkinStage,
    ShadowDepth,
    SsaoReplay,
    OpaqueMaskedMsaa,
    OpaqueSnapshotResolve,
    TransmissiveTransparentMsaa,
    FinalColorResolve,
    Bloom,
    ToneMapping,
    SdrAntiAliasing,
    SrgbPresent,
  ]
  assert_eq(validate_pass_order(canonical), Ok(()))

  let bad : Array[PassOrderStage] = [
    SkinStage,
    OpaqueMaskedMsaa,
    OpaqueSnapshotResolve,
    Bloom,
    FinalColorResolve,
    ToneMapping,
    SrgbPresent,
  ]
  assert_true(validate_pass_order(bad) is Err(_))
}

///|
test "SWB5-004 coverage, depth-write, blend back-to-front sort, sidedness, and negative controls" {
  let cards : Array[PrimitiveCoverageRequest] = [
    {
      primitive_id: 20,
      alpha_mode: Blend,
      alpha_cutoff: 0.5,
      double_sided: true,
      has_transmission: false,
      view_depth: 5.0,
    },
    {
      primitive_id: 10,
      alpha_mode: Opaque,
      alpha_cutoff: 0.5,
      double_sided: false,
      has_transmission: false,
      view_depth: 2.0,
    },
    {
      primitive_id: 15,
      alpha_mode: Mask,
      alpha_cutoff: 0.5,
      double_sided: true,
      has_transmission: false,
      view_depth: 3.0,
    },
    {
      primitive_id: 18,
      alpha_mode: Blend,
      alpha_cutoff: 0.5,
      double_sided: false,
      has_transmission: false,
      view_depth: 5.0,
    },
    {
      primitive_id: 25,
      alpha_mode: Blend,
      alpha_cutoff: 0.5,
      double_sided: false,
      has_transmission: true,
      view_depth: 8.5,
    },
  ]
  match plan_coverage_draw_order(cards) {
    Err(_) => fail("expected valid SWB5-004 draw plan")
    Ok((opaque_masked, blend)) => {
      assert_eq(opaque_masked.length(), 2)
      assert_eq(opaque_masked[0].primitive_id, 10)
      assert_eq(opaque_masked[0].depth_write, true)
      assert_eq(opaque_masked[0].cull_mode, Back)
      assert_eq(opaque_masked[1].primitive_id, 15)
      assert_eq(opaque_masked[1].depth_write, true)
      assert_eq(opaque_masked[1].discard_below_cutoff, true)
      assert_eq(opaque_masked[1].cull_mode, None)
      assert_eq(opaque_masked[1].flip_backface_normal_and_tangent, true)

      // Back-to-front (8.5 -> 5.0 tie id 18 -> 5.0 tie id 20) with depth_test=true, depth_write=false
      assert_eq(blend.length(), 3)
      assert_eq(blend[0].primitive_id, 25)
      assert_eq(blend[1].primitive_id, 18)
      assert_eq(blend[2].primitive_id, 20)
      for i = 0; i < blend.length(); i = i + 1 {
        assert_eq(blend[i].pass_bucket, TransmissiveBlendPass)
        assert_eq(blend[i].depth_test, true)
        assert_eq(blend[i].depth_write, false)
        assert_eq(blend[i].blend_path, StraightSourceIntoLinear)
      }

      // Cutoff texel evaluation: exact cutoff survives, below cutoff discards
      assert_true(evaluate_mask_fragment_survives(0.5, 0.5))
      assert_false(evaluate_mask_fragment_survives(0.499, 0.5))

      // Sidedness: single-sided back face culled, double-sided back face normal flips
      assert_eq(evaluate_sided_normal_z(1.0, true, false), Some(1.0))
      assert_eq(evaluate_sided_normal_z(1.0, false, false), None)
      assert_eq(evaluate_sided_normal_z(1.0, false, true), Some(-1.0))

      // Positive observation controls
      assert_eq(validate_coverage_observation(opaque_masked[1], 0.5, true), Ok(()))
      assert_eq(validate_coverage_observation(opaque_masked[1], 0.25, false), Ok(()))
      assert_eq(validate_coverage_observation(blend[0], 0.4, false), Ok(()))

      // SWB5-004 Negative Control 1: masked depth written below cutoff MUST be detected
      assert_eq(
        validate_coverage_observation(opaque_masked[1], 0.25, true),
        Err("masked_depth_written_below_cutoff"),
      )

      // SWB5-004 Negative Control 2: BLEND written into opaque depth pass MUST be detected
      let mutated_blend : AssignedCoveragePolicy = {
        ..blend[0],
        pass_bucket: OpaqueMaskedPass,
        depth_write: true,
      }
      assert_eq(
        validate_coverage_observation(mutated_blend, 0.4, true),
        Err("blend_written_into_opaque_depth_pass"),
      )
    }
  }
}

///|
test "WD-SF-008 orchestrate_frame_upload_plan invokes v5_proofs::align_up_checked and checked_record_offset" {
  let frame = sample_frame_input()
  // 2 materials (256 B each -> offsets 0, 256), 14 UV entries per material (672 B -> stride 768 B, offsets 512, 1280),
  // 3 lights (80 B each -> base aligned up from 1952 to 2048 -> offsets 2048, 2128, 2208 -> total 2288 B)
  match orchestrate_frame_upload_plan(frame, 2, 14, 3, 256, 4096) {
    Err(_) => fail("expected valid frame upload orchestration plan")
    Ok(plan) => {
      assert_eq(plan.material_slots.length(), 2)
      assert_eq(plan.material_slots[0].byte_offset, 0)
      assert_eq(plan.material_slots[1].byte_offset, 256)
      assert_eq(plan.uv_table_slots.length(), 2)
      assert_eq(plan.uv_table_slots[0].byte_offset, 512)
      assert_eq(plan.uv_table_slots[0].aligned_stride, 768)
      assert_eq(plan.uv_table_slots[1].byte_offset, 1280)
      assert_eq(plan.light_slots.length(), 3)
      assert_eq(plan.light_slots[0].byte_offset, 2048)
      assert_eq(plan.light_slots[1].byte_offset, 2128)
      assert_eq(plan.light_slots[2].byte_offset, 2208)
      assert_eq(plan.total_arena_bytes_used, 2288)
    }
  }

  // Direct helper positive + negative controls exercising v5_proofs kernels
  assert_eq(compute_aligned_uniform_stride("uv_table", 672, 256, 4096), Ok(768))
  assert_true(
    compute_aligned_uniform_stride("uv_table", 672, 0, 4096)
    is Err(AlignmentRejected(..)),
  )
  assert_true(
    compute_aligned_uniform_stride("uv_table", 672, 256, 700)
    is Err(AlignmentRejected(..)),
  )
  assert_eq(compute_upload_record_offset("mat", 0, 1, 256, 256, 512), Ok(256))
  assert_true(
    compute_upload_record_offset("mat", 0, 2, 256, 256, 512)
    is Err(OffsetRejected(..)),
  )

  // Arena overflow rejected by checked_record_offset
  assert_true(
    orchestrate_frame_upload_plan(frame, 2, 14, 3, 256, 2200)
    is Err(OffsetRejected(..)),
  )
  // Invalid UV entry count (> 14) rejected
  assert_true(
    orchestrate_frame_upload_plan(frame, 1, 15, 0, 256, 4096)
    is Err(UvEntryCountOutOfRange(15)),
  )
}

///|
test "SWB5-127 / WD-SF-008 admit_evidence_receipt and assemble_release_evidence invoke v5_proofs::can_attach_evidence" {
  let tree = valid_tree_hex()
  let l0_req : ReceiptAttachmentRequest = {
    requirement_id: "SWB5-124",
    candidate_tree: tree,
    receipt_tree: tree,
    expected_scope: Empirical,
    receipt_scope: Empirical,
    observed_verdict: Passed,
    claimed_verdict: Passed,
    observed_tier: L0,
    claimed_tier: L0,
    receipt_path: "receipts/jenevelle-v5/n10/wave1-receipt.json",
    receipt_sha256: valid_sha256("1"),
  }
  let l2_req : ReceiptAttachmentRequest = {
    requirement_id: "SWB5-011",
    candidate_tree: tree,
    receipt_tree: tree,
    expected_scope: Implementation,
    receipt_scope: Implementation,
    observed_verdict: Proved,
    claimed_verdict: Proved,
    observed_tier: L2,
    claimed_tier: L2,
    receipt_path: "receipts/jenevelle-v5/n09/wave1-receipt.json",
    receipt_sha256: valid_sha256("2"),
  }
  let open_req : ReceiptAttachmentRequest = {
    requirement_id: "SWB5-081",
    candidate_tree: tree,
    receipt_tree: tree,
    expected_scope: Empirical,
    receipt_scope: Empirical,
    observed_verdict: Unknown,
    claimed_verdict: Unknown,
    observed_tier: L0,
    claimed_tier: L0,
    receipt_path: "receipts/jenevelle-v5/n07/wave2-receipt.json",
    receipt_sha256: valid_sha256("3"),
  }

  match assemble_release_evidence(tree, [l0_req, l2_req, open_req]) {
    Err(_) => fail("expected valid L0 + L2 + honest Unknown release evidence assembly")
    Ok(admitted) => {
      assert_eq(admitted.length(), 3)
      assert_eq(admitted[0].verdict, Passed)
      assert_eq(admitted[1].verdict, Proved)
      assert_eq(admitted[2].verdict, Unknown)
    }
  }

  // SWB5-127 Negative Control 1: promoting Unknown -> Passed refused by kernel
  assert_true(
    admit_evidence_receipt({ ..open_req, claimed_verdict: Passed })
    is Err(KernelAttachmentRefused(reason="verdict_inflation_or_mismatch", ..)),
  )

  // SWB5-127 Negative Control 2: promoting L1 bounded to Proved refused by kernel
  assert_true(
    admit_evidence_receipt({
      ..l2_req,
      observed_tier: L1,
      claimed_tier: L1,
      observed_verdict: Proved,
      claimed_verdict: Proved,
    })
    is Err(KernelAttachmentRefused(reason="proved_below_l2_forbidden", ..)),
  )

  // SWB5-127 Negative Control 3: tier upgrade L0 -> L2 refused by kernel
  assert_true(
    admit_evidence_receipt({ ..l0_req, claimed_tier: L2 })
    is Err(KernelAttachmentRefused(reason="evidence_tier_upgrade_forbidden", ..)),
  )

  // SWB5-127 Negative Control 4: model scope closing implementation row refused by kernel
  assert_true(
    admit_evidence_receipt({ ..l2_req, receipt_scope: Model })
    is Err(KernelAttachmentRefused(reason="scope_mismatch", ..)),
  )

  // SWB5-127 Negative Control 5: stale receipt from another tree refused by kernel
  assert_true(
    admit_evidence_receipt({
      ..l0_req,
      receipt_tree: "7ecf85cad429c3ed63304690dc56358b718c51b5",
    })
    is Err(KernelAttachmentRefused(reason="tree_mismatch_or_invalid", ..)),
  )

  // V5-R1-C01 / V5-R2-C01 requirement-level byte-verified admission & ledger completeness/uniqueness
  let verified_l0 : VerifiedReceiptAttachment = {
    request: l0_req,
    observed_requirement_id: l0_req.requirement_id,
    expected_receipt_path: l0_req.receipt_path,
    rehashed_receipt_sha256: l0_req.receipt_sha256,
  }
  let verified_l2 : VerifiedReceiptAttachment = {
    request: l2_req,
    observed_requirement_id: l2_req.requirement_id,
    expected_receipt_path: l2_req.receipt_path,
    rehashed_receipt_sha256: l2_req.receipt_sha256,
  }
  let ledger_ids = [l0_req.requirement_id, l2_req.requirement_id]
  match
    assemble_verified_release_evidence(
      tree,
      ledger_ids,
      [verified_l0, verified_l2],
    ) {
    Err(_) => fail("expected valid byte-verified release evidence batch")
    Ok(admitted) => assert_eq(admitted.length(), 2)
  }
  // V5-R1-C01 Negative Control 6: receipt path mismatch fails admission
  assert_true(
    admit_verified_evidence_receipt({
      ..verified_l0,
      expected_receipt_path: "receipts/jenevelle-v5/n10/wave3-receipt.json",
    })
    is Err(ReceiptPathMismatch(..)),
  )
  // V5-R1-C01 Negative Control 7: rehashed receipt SHA-256 mismatch fails admission
  assert_true(
    admit_verified_evidence_receipt({
      ..verified_l0,
      rehashed_receipt_sha256: valid_sha256("9"),
    })
    is Err(ReceiptDigestMismatch(..)),
  )
  // V5-R1-C01 Negative Control 8: path traversal in receipt path refused
  assert_true(
    admit_verified_evidence_receipt({
      request: { ..l0_req, receipt_path: "../outside.json" },
      observed_requirement_id: l0_req.requirement_id,
      expected_receipt_path: "../outside.json",
      rehashed_receipt_sha256: l0_req.receipt_sha256,
    })
    is Err(EmptyReceiptPath),
  )
  // V5-R1-C01 Negative Control 9: empty verified batch refused
  assert_true(
    assemble_verified_release_evidence(tree, ledger_ids, [])
    is Err(EmptyRequirementId),
  )
  // V5-R2-C01 Negative Control 10: substituted requirement row inside receipt refused
  assert_true(
    admit_verified_evidence_receipt({
      ..verified_l0,
      observed_requirement_id: l2_req.requirement_id,
    })
    is Err(RequirementIdMismatch(..)),
  )
  // V5-R2-C01 Negative Control 11: duplicate requirement_id refused
  assert_true(
    assemble_verified_release_evidence(
      tree,
      ledger_ids,
      [verified_l0, verified_l0],
    )
    is Err(DuplicateRequirementId(_)),
  )
  // V5-R2-C01 Negative Control 12: missing ledger requirement refused
  assert_true(
    assemble_verified_release_evidence(tree, ledger_ids, [verified_l0])
    is Err(MissingLedgerRequirement(_)),
  )
  // V5-R2-C01 Negative Control 13: unexpected requirement_id not in ledger refused
  assert_true(
    assemble_verified_release_evidence(
      tree,
      [l0_req.requirement_id],
      [verified_l0, verified_l2],
    )
    is Err(UnexpectedRequirementId(_)),
  )
}

///|
test "N10-B2 / V5-R1-H02 assemble_v5_candidate_frame integrates all 8 sibling v5 packages without fabricating GPU observations" {
  let frame = sample_frame_input()
  let lights = default_candidate_lights()
  let cards = default_candidate_coverage_requests()

  // Positive control 1: Pure WebGPU candidate assembly without runtime observation stays honest "unknown"
  match
    assemble_v5_candidate_frame(
      frame,
      CandidateWebGpu,
      None,
      lights,
      cards,
      4096,
    ) {
    Err(e) => fail("expected valid WebGPU candidate assembly, got: " + e)
    Ok(c) => {
      assert_eq(c.material_ubo_bytes, 256)
      assert_true(c.abi_reflected_ok)
      assert_true(c.fragment_unit_count <= 16)
      assert_true(c.upload_arena_bytes_used > 0)
      assert_eq(c.selected_light_count, 1)
      assert_eq(c.environment_mode, "analytic_hemisphere_fallback")
      assert_true(c.post_pass_count >= 5)
      assert_true(c.lookdev_fixture_count >= 5)
      assert_eq(c.hardware_evidence_class, "unknown")
      assert_eq(c.opaque_draw_count, 2)
      assert_eq(c.blend_draw_count, 1)
    }
  }

  // Positive control 2: Pure WebGL2 candidate assembly without runtime observation ALSO stays "unknown" (V5-R1-H02)
  let gltf_mat = "{\"materials\":[{\"name\":\"CorePBR\",\"pbrMetallicRoughness\":{\"baseColorFactor\":[0.8,0.6,0.4,1.0],\"metallicFactor\":0.25,\"roughnessFactor\":0.5}}]}"
  match
    assemble_v5_candidate_frame(
      frame,
      CandidateWebGl2,
      Some(gltf_mat),
      lights,
      cards,
      4096,
    ) {
    Err(e) => fail("expected valid WebGL2 candidate assembly, got: " + e)
    Ok(c) => {
      assert_eq(c.material_ubo_bytes, 256)
      assert_eq(c.hardware_evidence_class, "unknown")
    }
  }

  // Positive control 3: Explicit observed WebGL2 context + verified live pixel readback -> "webgl2_fallback"
  let observed_webgl2 : RuntimeExecutionObservation = {
    ..RuntimeExecutionObservation::unobserved(),
    execution_id: "exec-live-webgl2-1",
    webgl2_context_acquired: true,
    webgl2_live_pixels_verified: true,
    webgl2_renderer_string: "ANGLE (Google, Vulkan 1.3.0 (SwiftShader Device))",
  }
  match
    assemble_v5_candidate_frame(
      frame,
      CandidateWebGl2,
      Some(gltf_mat),
      lights,
      cards,
      4096,
      runtime_obs=observed_webgl2,
    ) {
    Err(e) => fail("expected observed WebGL2 candidate assembly, got: " + e)
    Ok(c) => assert_eq(c.hardware_evidence_class, "webgl2_fallback")
  }

  // Negative control (V5-R1-H02): WebGL2 context acquired WITHOUT verified live pixel readback stays "unknown"
  match
    assemble_v5_candidate_frame(
      frame,
      CandidateWebGl2,
      Some(gltf_mat),
      lights,
      cards,
      4096,
      runtime_obs={
        ..observed_webgl2,
        webgl2_live_pixels_verified: false,
      },
    ) {
    Err(e) => fail("expected unobserved pixel readback assembly, got: " + e)
    Ok(c) => assert_eq(c.hardware_evidence_class, "unknown")
  }

  // Negative control 1: malformed glTF JSON refused by v5_material
  assert_eq(
    assemble_v5_candidate_frame(
      frame,
      CandidateWebGpu,
      Some("{\"extensionsRequired\":[\"KHR_unknown_unsupported_ext\"],\"materials\":[{}]}"),
      lights,
      cards,
      4096,
    ),
    Err("v5_material_decode_refused"),
  )

  // Negative control 2: arena too small refused by v5_proofs::checked_record_offset
  assert_eq(
    assemble_v5_candidate_frame(frame, CandidateWebGpu, None, lights, cards, 128),
    Err("v5_render_upload_orchestration_refused"),
  )

  // Negative control 3: zero renderer generation refused
  assert_eq(
    assemble_v5_candidate_frame(
      { ..frame, renderer_generation: 0 },
      CandidateWebGpu,
      None,
      lights,
      cards,
      4096,
    ),
    Err("renderer_generation_must_be_positive"),
  )
}
