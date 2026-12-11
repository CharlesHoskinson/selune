///|
/// Wave 1 (`N05-A`) + Wave 2 (`N05-B`) positive and negative control suite for
/// `hoskinson/jenevelle/v5_postfx` covering `SWB5-061`..`SWB5-067`, `SWB5-072`,
/// `WD-SF-008` proved kernel wiring (`@v5_proofs.graph_admissible`,
/// `@v5_proofs.generation_equal`), `SPEC-R2-L01` unit 15 exclusivity, CPU
/// bloom/tonemap/sRGB/SSAO/MSAA kernels, and WGSL/GLSL ES 3.00 shader emitters
/// across `js`, `native`, and `wasm-gc`.

///|
fn find_pass_index(plan : PostPlan, kind : PostPassKind) -> Int32 {
  for i = 0; i < plan.passes.length(); i = i + 1 {
    if plan.passes[i].kind == kind {
      return i
    }
  }
  -1
}

///|
fn clone_plan_with_passes(
  plan : PostPlan,
  passes : Array[PostPassNode],
) -> PostPlan {
  {
    schema_version: plan.schema_version,
    backend: plan.backend,
    profile: plan.profile,
    width: plan.width,
    height: plan.height,
    device_generation: plan.device_generation,
    target_generation: plan.target_generation,
    handles: plan.handles.copy(),
    passes,
    optional_decisions: plan.optional_decisions.copy(),
    bloom_profile: plan.bloom_profile,
    tone_map_profile: plan.tone_map_profile,
    output_encoding: plan.output_encoding,
  }
}

///|
fn abs_d(x : Double) -> Double {
  if x < 0.0 {
    -x
  } else {
    x
  }
}

///|
fn mk_solid_image(
  w : Int32,
  h : Int32,
  domain : ColorDomain,
  c : LinearRgba,
  sample_count~ : Int32 = 1,
) -> HdrImage {
  let pixels : Array[LinearRgba] = []
  for _i = 0; _i < w * h; _i = _i + 1 {
    pixels.push(c)
  }
  { width: w, height: h, domain, sample_count, pixels, }
}

///|
test "SWB5-061 positive: WebGPU rgba16float, WebGL2 RGBA16F+HALF_FLOAT, rg11b10ufloat fallback, LDR degradation, and static checkpoint" {
  let wgpu_probe = default_webgpu_hdr_probe(sample_count=4)
  let wgpu_profile = match select_target_profile(wgpu_probe, 4) {
    Ok(p) => p
    Err(e) => abort("expected WebGPU HDR admission, got: " + e.code())
  }
  assert_eq(wgpu_profile.kind, HdrWebGpuRgba16Float)
  assert_eq(wgpu_profile.color_format, Rgba16Float)
  assert_eq(wgpu_profile.depth_format, Depth32Float)
  assert_eq(wgpu_profile.sample_count, 4)
  assert_true(wgpu_profile.hdr_enabled)
  assert_true(wgpu_profile.msaa_enabled)

  let gl_probe = default_webgl2_hdr_probe(sample_count=4)
  let gl_profile = match select_target_profile(gl_probe, 4) {
    Ok(p) => p
    Err(e) => abort("expected WebGL2 HDR admission, got: " + e.code())
  }
  assert_eq(gl_profile.kind, HdrWebGl2Rgba16fHalfFloat)
  assert_eq(gl_profile.color_format, Rgba16fHalfFloat)
  assert_eq(gl_profile.depth_format, DepthComponent24)
  assert_eq(gl_profile.sample_count, 4)
  assert_true(gl_profile.hdr_enabled)

  // Secondary HDR fallback: rgba16float unrenderable -> rg11b10ufloat HDR fallback admitted.
  let no_f16_wgpu : BackendCapabilityProbe = {
    ..wgpu_probe,
    hdr_probe: {
      ..wgpu_probe.hdr_probe,
      color_renderable: false,
      framebuffer_complete: false,
    },
  }
  let rg11_probe = default_rg11b10ufloat_probe(sample_count=4, renderable=true)
  let rg11_profile = match
    select_target_profile_with_fallback(no_f16_wgpu, Some(rg11_probe), 4) {
    Ok(p) => p
    Err(e) => abort("expected rg11b10ufloat fallback, got: " + e.code())
  }
  assert_eq(rg11_profile.kind, HdrRg11b10UfloatFallback)
  assert_eq(rg11_profile.color_format, Rg11b10Ufloat)
  assert_true(rg11_profile.hdr_enabled)
  assert_true(
    rg11_profile.degradation_reasons.contains("fallback_to_rg11b10ufloat_hdr"),
  )

  // WebGL2 without float color attachment degrades explicitly to LDR and disables HDR bloom.
  let no_float_probe = default_webgl2_no_float_probe(ldr_supported=true)
  let ldr_profile = match select_target_profile(no_float_probe, 4) {
    Ok(p) => p
    Err(e) => abort("expected LDR degradation, got: " + e.code())
  }
  assert_eq(ldr_profile.kind, LdrDegraded)
  assert_false(ldr_profile.hdr_enabled)
  assert_eq(ldr_profile.disabled_hdr_effects, [LinearBloom])
  assert_true(ldr_profile.degradation_reasons.length() > 0)

  // When both HDR and LDR fail, preserve visible static checkpoint (never a blank frame).
  let static_probe = default_webgl2_no_float_probe(ldr_supported=false)
  let static_profile = match select_target_profile(static_probe, 4) {
    Ok(p) => p
    Err(e) => abort("expected static checkpoint fallback, got: " + e.code())
  }
  assert_eq(static_profile.kind, StaticCheckpointPreserved)
  assert_true(static_profile.preserves_visible_checkpoint)
  let static_plan = match
    compile_post_plan(static_probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected static checkpoint plan, got: " + e.code())
  }
  assert_eq(static_plan.passes.length(), 0)
}

///|
test "SWB5-061 negative: incomplete WebGL2 FBO cannot enter HDR and blank frame without checkpoint is refused" {
  let incomplete_probe = default_webgl2_incomplete_fbo_probe()
  let (hdr_ok, reasons) = probe_hdr_admissible(incomplete_probe, 4)
  assert_false(hdr_ok)
  assert_true(reasons.contains("hdr_framebuffer_incomplete"))

  let selected = match select_target_profile(incomplete_probe, 4) {
    Ok(p) => p
    Err(e) => abort("expected degraded fallback, got: " + e.code())
  }
  assert_false(selected.hdr_enabled)
  assert_eq(selected.kind, LdrDegraded)

  // Mutant: forcing an HDR plan against an incomplete FBO probe is refused via `@v5_proofs.graph_admissible`.
  let valid_gl_probe = default_webgl2_hdr_probe(sample_count=4)
  let hdr_plan = match
    compile_post_plan(valid_gl_probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected valid WebGL2 HDR plan, got: " + e.code())
  }
  assert_true(
    validate_post_plan(hdr_plan, incomplete_probe)
    is Err(
      IncompleteFramebufferRefused(backend=WebGl2, format=Rgba16fHalfFloat),
    ),
  )

  // Mutant: missing blending support on HDR probe cannot enter HDR.
  let no_blend_probe : BackendCapabilityProbe = {
    ..valid_gl_probe,
    hdr_probe: { ..valid_gl_probe.hdr_probe, blending_supported: false, },
  }
  assert_true(
    validate_post_plan(hdr_plan, no_blend_probe)
    is Err(CapabilityMismatch(pass_id="hdr_profile", ..)),
  )

  // Mutant: no HDR, no LDR, and no visible checkpoint refuses blank frame.
  let blank_probe : BackendCapabilityProbe = {
    ..default_webgl2_no_float_probe(ldr_supported=false),
    has_visible_checkpoint: false,
  }
  assert_true(
    select_target_profile(blank_probe, 4) is Err(NoAdmissibleTargetProfile(..)),
  )
}

///|
test "SWB5-062 positive: silhouette MSAA two-stage resolve order, SPEC-R2-L01 unit 15 roles, and full CPU frame execution" {
  let req = PostPlanRequest::default_hdr_silhouette(
    width=8,
    height=8,
    requested_sample_count=4,
  )
  for
    probe in [
      default_webgpu_hdr_probe(sample_count=4),
      default_webgl2_hdr_probe(sample_count=4),
    ] {
    let plan = match compile_post_plan(probe, req) {
      Ok(p) => p
      Err(e) => abort("expected canonical HDR MSAA plan, got: " + e.code())
    }
    let i_ssao_r = find_pass_index(plan, SsaoInputReplay)
    let i_ssao_o = find_pass_index(plan, SsaoOcclusion)
    let i_opaque = find_pass_index(plan, OpaqueMaskedScene)
    let i_snap = find_pass_index(plan, OpaqueSnapshotResolve)
    let i_fg = find_pass_index(plan, ForegroundTransmissiveTransparent)
    let i_final = find_pass_index(plan, FinalColorResolve)
    let i_bloom_comp = find_pass_index(plan, LinearHdrBloomComposite)
    let i_tm = find_pass_index(plan, ToneMapping)
    let i_aa = find_pass_index(plan, OptionalSdrAntiAliasing)
    let i_pres = find_pass_index(plan, SrgbPresentation)

    assert_true(i_ssao_r >= 0 && i_ssao_r < i_ssao_o && i_ssao_o < i_opaque)
    assert_true(i_opaque < i_snap && i_snap < i_fg && i_fg < i_final)
    assert_true(
      i_final < i_bloom_comp &&
      i_bloom_comp < i_tm &&
      i_tm < i_aa &&
      i_aa < i_pres,
    )
    assert_eq(i_pres, plan.passes.length() - 1)
    assert_eq(plan.passes[i_opaque].writes, plan.passes[i_fg].writes)

    // SPEC-R2-L01 unit 15 mutual exclusivity check.
    assert_eq(
      resolve_unit15_roles(plan),
      Ok((Unit15SsaoResult, Unit15OpaqueSnapshot)),
    )

    // Execute full end-to-end HDR MSAA frame through PostGraphController::execute_frame.
    let ctrl = PostGraphController::new()
    match ctrl.activate_with_pool(plan, probe) {
      Ok(_) => ()
      Err(e) => abort("expected activation with pool, got: " + e.code())
    }
    let direct_s = mk_solid_image(
      8,
      8,
      SceneLinearHdr,
      LinearRgba::new(0.4, 0.3, 0.2, 1.0),
      sample_count=4,
    )
    let indirect_s = mk_solid_image(
      8,
      8,
      SceneLinearHdr,
      LinearRgba::new(0.2, 0.2, 0.2, 1.0),
      sample_count=4,
    )
    let blend_s = mk_solid_image(
      8,
      8,
      SceneLinearHdr,
      LinearRgba::new(0.9, 0.1, 0.1, 0.25),
      sample_count=4,
    )
    let depth : Array[Double] = []
    let nx : Array[Double] = []
    let ny : Array[Double] = []
    let nz : Array[Double] = []
    let t_mask : Array[Double] = []
    for y = 0; y < 8; y = y + 1 {
      for x = 0; x < 8; x = x + 1 {
        // Recessed cavity at (4, 4) produces real SSAO occlusion.
        depth.push(if x == 4 && y == 4 { 0.85 } else { 0.50 })
        nx.push(0.0)
        ny.push(0.0)
        nz.push(1.0)
        t_mask.push(if x >= 4 { 0.6 } else { 0.0 })
      }
    }
    let frame_out = match
      ctrl.execute_frame(plan, probe, {
        opaque_direct_msaa: [direct_s, direct_s, direct_s, direct_s],
        opaque_indirect_msaa: [indirect_s, indirect_s, indirect_s, indirect_s],
        ssao_replay: Some({
          width: 8,
          height: 8,
          sample_count: 1,
          depth,
          normal_x: nx,
          normal_y: ny,
          normal_z: nz,
        }),
        transmissive_mask: t_mask,
        transmissive_ior_tint: LinearRgba::new(0.85, 0.95, 1.0, 1.0),
        blend_overlay_msaa: [blend_s, blend_s, blend_s, blend_s],
      }) {
      Ok(o) => o
      Err(e) => abort("expected full execute_frame pass, got: " + e.code())
    }
    assert_eq(frame_out.unit15_opaque_role, Unit15SsaoResult)
    assert_eq(frame_out.unit15_foreground_role, Unit15OpaqueSnapshot)
    assert_eq(frame_out.opaque_snapshot.sample_count, 1)
    assert_eq(frame_out.final_resolved_hdr.sample_count, 1)
    // Verify foreground blend + transmissive actually changed final_resolved_hdr vs opaque_snapshot!
    assert_true(
      abs_d(
        frame_out.final_resolved_hdr.pixels[0].r -
        frame_out.opaque_snapshot.pixels[0].r,
      ) >
      0.05,
    )
    // Verify SSAO darkened the cavity indirect term (pixel (4,4)) while leaving flat surface (0,0) unoccluded!
    match frame_out.ssao_occlusion {
      Some(occ) => {
        assert_true(occ.pixels[4 * 8 + 4].r < 0.5)
        assert_true(occ.pixels[0].r > 0.99)
      }
      None => abort("expected SSAO occlusion buffer")
    }
    assert_eq(frame_out.presented.presented_srgb_u8.length(), 8 * 8 * 4)
  }

  // Count=1 path copies opaque snapshot to a distinct target and validates cleanly.
  let probe_1x = default_webgpu_hdr_probe(sample_count=1)
  let plan_1x = match
    compile_post_plan(
      probe_1x,
      PostPlanRequest::default_hdr_silhouette(requested_sample_count=1),
    ) {
    Ok(p) => p
    Err(e) => abort("expected 1x HDR plan, got: " + e.code())
  }
  assert_eq(plan_1x.profile.sample_count, 1)
  assert_false(plan_1x.profile.msaa_enabled)
}

///|
test "SWB5-062 negative: early final resolve, opaque-snapshot post read, MSAA depth blit for SSAO, unit15 conflict, and lost MSAA depth fail" {
  let probe = default_webgpu_hdr_probe(sample_count=4)
  let plan = match
    compile_post_plan(probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected base plan, got: " + e.code())
  }

  // Mutant 1: Early final resolve placed before foreground pass.
  let i_fg = find_pass_index(plan, ForegroundTransmissiveTransparent)
  let i_final = find_pass_index(plan, FinalColorResolve)
  let early_passes = plan.passes.copy()
  let tmp = early_passes[i_fg]
  early_passes[i_fg] = early_passes[i_final]
  early_passes[i_final] = tmp
  assert_true(
    validate_post_plan(clone_plan_with_passes(plan, early_passes), probe)
    is Err(EarlyResolveHazard(..)),
  )

  // Mutant 2: Post pass reads pre-foreground OpaqueSnapshot instead of FinalResolvedColor.
  let i_snap = find_pass_index(plan, OpaqueSnapshotResolve)
  let snap_id = match plan.passes[i_snap].resolve_target {
    Some(id) => id
    None => abort("missing snapshot target")
  }
  let i_bloom0 = find_pass_index(plan, LinearHdrBloomDownsample(0))
  let snap_read_passes = plan.passes.copy()
  snap_read_passes[i_bloom0] = {
    ..snap_read_passes[i_bloom0],
    reads: [snap_id],
  }
  assert_true(
    validate_post_plan(clone_plan_with_passes(plan, snap_read_passes), probe)
    is Err(EarlyResolveHazard(..)),
  )

  // Mutant 3: SSAO replay attempts backend-native MSAA depth blit.
  let blit_passes = plan.passes.copy()
  blit_passes[find_pass_index(plan, SsaoInputReplay)] = {
    ..blit_passes[find_pass_index(plan, SsaoInputReplay)],
    uses_msaa_depth_blit: true,
  }
  assert_true(
    validate_post_plan(clone_plan_with_passes(plan, blit_passes), probe)
    is Err(MsaaDepthBlitRefused(..)),
  )

  // Mutant 4: SSAO occlusion fed MSAA SceneDepth attachment.
  let i_opaque = find_pass_index(plan, OpaqueMaskedScene)
  let msaa_depth_id = plan.passes[i_opaque].writes[1]
  let i_ssao_occ = find_pass_index(plan, SsaoOcclusion)
  let bad_occ = {
    ..plan.passes[i_ssao_occ],
    reads: [msaa_depth_id, plan.passes[i_ssao_occ].reads[1]],
  }
  let reordered : Array[PostPassNode] = []
  let opaque_no_ssao = {
    ..plan.passes[i_opaque],
    reads: [plan.passes[i_opaque].reads[0], plan.passes[i_opaque].reads[1]],
  }
  reordered.push(opaque_no_ssao)
  reordered.push(plan.passes[i_snap])
  reordered.push(plan.passes[find_pass_index(plan, SsaoInputReplay)])
  reordered.push(bad_occ)
  for k = i_fg; k < plan.passes.length(); k = k + 1 {
    reordered.push(plan.passes[k])
  }
  assert_true(
    validate_post_plan(clone_plan_with_passes(plan, reordered), probe)
    is Err(MsaaDepthBlitRefused(..)),
  )

  // Mutant 5: CPU SSAO kernel fed multisampled replay buffer (`sample_count = 4`) is refused.
  assert_true(
    compute_ssao_single_sample({
      width: 2,
      height: 2,
      sample_count: 4,
      depth: [0.5, 0.5, 0.5, 0.5],
      normal_x: [0.0, 0.0, 0.0, 0.0],
      normal_y: [0.0, 0.0, 0.0, 0.0],
      normal_z: [1.0, 1.0, 1.0, 1.0],
    })
    is Err(MsaaDepthBlitRefused(..)),
  )

  // Mutant 6: Post pass directly samples unresolved MSAA SceneColor.
  let msaa_color_id = plan.passes[i_opaque].writes[0]
  let unresolved_msaa_passes = plan.passes.copy()
  unresolved_msaa_passes[i_bloom0] = {
    ..unresolved_msaa_passes[i_bloom0],
    reads: [msaa_color_id],
  }
  assert_true(
    validate_post_plan(
      clone_plan_with_passes(plan, unresolved_msaa_passes),
      probe,
    )
    is Err(UnresolvedMsaaPostRead(..)),
  )

  // Mutant 7: Foreground pass loses MSAA depth preservation.
  let lost_depth_passes = plan.passes.copy()
  lost_depth_passes[i_fg] = {
    ..lost_depth_passes[i_fg],
    preserves_msaa_depth: false,
  }
  assert_true(
    validate_post_plan(clone_plan_with_passes(plan, lost_depth_passes), probe)
    is Err(ForegroundMsaaDepthLost(..)),
  )

  // Mutant 8: SPEC-R2-L01 violation — foreground pass binds BOTH opaque_snapshot AND SSAO on unit 15.
  let ssao_occ_id = plan.passes[i_ssao_occ].writes[0]
  let unit15_conflict_passes = plan.passes.copy()
  let fg_reads = unit15_conflict_passes[i_fg].reads.copy()
  fg_reads.push(ssao_occ_id)
  unit15_conflict_passes[i_fg] = {
    ..unit15_conflict_passes[i_fg],
    reads: fg_reads,
  }
  assert_true(
    validate_post_plan(
      clone_plan_with_passes(plan, unit15_conflict_passes),
      probe,
    )
    is Err(Unit15BindingConflict(..)),
  )
}

///|
test "SWB5-063 positive: controller activates valid ordered post graph on both WebGPU and WebGL2 via v5_proofs::graph_admissible" {
  for
    probe in [
      default_webgpu_hdr_probe(sample_count=4),
      default_webgl2_hdr_probe(sample_count=4),
    ] {
    let valid_plan = match
      compile_post_plan(probe, PostPlanRequest::default_hdr_silhouette()) {
      Ok(p) => p
      Err(e) => abort("expected valid plan, got: " + e.code())
    }
    let ctrl = PostGraphController::new()
    let summary = match ctrl.submit_plan(valid_plan, probe) {
      Ok(s) => s
      Err(e) => abort("expected activation, got: " + e.code())
    }
    assert_true(summary.acyclic)
    assert_true(summary.no_read_write_feedback)
    assert_true(summary.all_reads_resolved)
    assert_true(summary.distinct_write_attachments)
    assert_eq(ctrl.active_plan, Some(valid_plan))
  }
}

///|
test "SWB5-063 negative: feedback, cycles, unresolved reads, ping-pong alias, and descriptor budget overruns are refused while leaving active graph intact" {
  for
    probe in [
      default_webgpu_hdr_probe(sample_count=4),
      default_webgl2_hdr_probe(sample_count=4),
    ] {
    let valid_plan = match
      compile_post_plan(probe, PostPlanRequest::default_hdr_silhouette()) {
      Ok(p) => p
      Err(e) => abort("expected valid plan, got: " + e.code())
    }
    let ctrl = PostGraphController::new()
    match ctrl.submit_plan(valid_plan, probe) {
      Ok(_) => ()
      Err(e) => abort("expected initial activation, got: " + e.code())
    }

    // Negative 1: Read/write attachment feedback hazard.
    let i_tm = find_pass_index(valid_plan, ToneMapping)
    let tm_write = valid_plan.passes[i_tm].writes[0]
    let feedback_passes = valid_plan.passes.copy()
    feedback_passes[i_tm] = {
      ..feedback_passes[i_tm],
      reads: [feedback_passes[i_tm].reads[0], tm_write],
    }
    assert_true(
      ctrl.submit_plan(
        clone_plan_with_passes(valid_plan, feedback_passes),
        probe,
      )
      is Err(ReadWriteFeedbackHazard(pass_id="tone_mapping", ..)),
    )
    assert_eq(ctrl.active_plan, Some(valid_plan))

    // Negative 2: Cyclic dependency.
    let i_aa = find_pass_index(valid_plan, OptionalSdrAntiAliasing)
    let aa_write = valid_plan.passes[i_aa].writes[0]
    let cyclic_passes = valid_plan.passes.copy()
    cyclic_passes[i_tm] = {
      ..cyclic_passes[i_tm],
      reads: [cyclic_passes[i_tm].reads[0], aa_write],
    }
    assert_true(
      ctrl.submit_plan(clone_plan_with_passes(valid_plan, cyclic_passes), probe)
      is Err(CyclicDependency(..)),
    )
    assert_eq(ctrl.active_plan, Some(valid_plan))

    // Negative 3: Unknown handle reference.
    let unknown_passes = valid_plan.passes.copy()
    unknown_passes[i_tm] = { ..unknown_passes[i_tm], reads: [9999], }
    assert_true(
      ctrl.submit_plan(
        clone_plan_with_passes(valid_plan, unknown_passes),
        probe,
      )
      is Err(UnknownHandleReference(pass_id="tone_mapping", handle_id=9999)),
    )

    // Negative 4: Acyclic unresolved read.
    let unproduced_handle : AttachmentHandle = {
      handle_id: 9900,
      name: "unproduced_hdr",
      role: BloomComposite,
      format: valid_plan.profile.color_format,
      color_domain: SceneLinearHdr,
      sample_count: 1,
      width: valid_plan.width,
      height: valid_plan.height,
      device_generation: valid_plan.device_generation,
      target_generation: valid_plan.target_generation,
      lifecycle: Active,
      is_external_upstream: false,
    }
    let handles_with_unproduced = valid_plan.handles.copy()
    handles_with_unproduced.push(unproduced_handle)
    let unresolved_passes = valid_plan.passes.copy()
    unresolved_passes[i_tm] = { ..unresolved_passes[i_tm], reads: [9900], }
    let unresolved_plan : PostPlan = {
      ..valid_plan,
      handles: handles_with_unproduced,
      passes: unresolved_passes,
    }
    assert_true(
      ctrl.submit_plan(unresolved_plan, probe)
      is Err(UnresolvedRead(pass_id="tone_mapping", handle_id=9900)),
    )
    assert_eq(ctrl.active_plan, Some(valid_plan))

    // Negative 5: Ping-pong alias hazard.
    let i_b0 = find_pass_index(valid_plan, LinearHdrBloomDownsample(0))
    let i_b2 = find_pass_index(valid_plan, LinearHdrBloomDownsample(2))
    let alias_passes = valid_plan.passes.copy()
    alias_passes[i_b2] = {
      ..alias_passes[i_b2],
      writes: [valid_plan.passes[i_b0].writes[0]],
    }
    assert_true(
      ctrl.submit_plan(clone_plan_with_passes(valid_plan, alias_passes), probe)
      is Err(PingPongAliasHazard(..)),
    )

    // Negative 6: Pass descriptor texture budget exceeded (> 4).
    let over_tex_passes = valid_plan.passes.copy()
    over_tex_passes[i_tm] = {
      ..over_tex_passes[i_tm],
      descriptor_texture_count: 5,
    }
    assert_true(
      ctrl.submit_plan(
        clone_plan_with_passes(valid_plan, over_tex_passes),
        probe,
      )
      is Err(PassDescriptorTextureBudgetExceeded(count=5, limit=4, ..)),
    )
    assert_eq(ctrl.active_plan, Some(valid_plan))
  }
}

///|
test "SWB5-064 positive: scene-linear HDR bloom filters bright highlights above threshold symmetrically and ignores sub-threshold swatches" {
  let probe = default_webgpu_hdr_probe(sample_count=4)
  let req = PostPlanRequest::default_hdr_silhouette()
  let plan = match compile_post_plan(probe, req) {
    Ok(p) => p
    Err(e) => abort("expected linear HDR bloom plan, got: " + e.code())
  }
  assert_true(plan.bloom_profile.enabled)
  assert_true(plan.bloom_profile.evaluated_pre_tonemap)

  // Sub-threshold swatch (0.65 linear < threshold 1.0) produces exact 0.0 bloom contribution.
  let sub_img = mk_solid_image(
    16,
    16,
    SceneLinearHdr,
    LinearRgba::new(0.65, 0.65, 0.65, 1.0),
  )
  let bloom_prof = BloomProfile::default_linear_hdr(
    threshold_linear=1.0,
    intensity=0.5,
    mip_levels=3,
  )
  let sub_res = match run_linear_hdr_bloom(sub_img, bloom_prof) {
    Ok(r) => r
    Err(e) => abort("expected sub-threshold bloom ok, got: " + e.code())
  }
  assert_true(abs_d(sub_res.bright_pass.pixels[0].r) < 1.0e-12)
  assert_true(abs_d(sub_res.composite_hdr.pixels[0].r - 0.65) < 1.0e-12)

  // Isolated bright center impulse (16.0 linear) produces symmetric H/V bloom halo.
  let imp_pixels : Array[LinearRgba] = []
  for y = 0; y < 16; y = y + 1 {
    for x = 0; x < 16; x = x + 1 {
      if (x == 7 || x == 8) && (y == 7 || y == 8) {
        imp_pixels.push(LinearRgba::new(16.0, 16.0, 16.0, 1.0))
      } else {
        imp_pixels.push(LinearRgba::new(0.0, 0.0, 0.0, 1.0))
      }
    }
  }
  let imp_img : HdrImage = {
    width: 16,
    height: 16,
    domain: SceneLinearHdr,
    sample_count: 1,
    pixels: imp_pixels,
  }
  let imp_res = match run_linear_hdr_bloom(imp_img, bloom_prof) {
    Ok(r) => r
    Err(e) => abort("expected impulse bloom ok, got: " + e.code())
  }
  assert_eq(imp_res.downsample_mips.length(), 3)
  assert_eq(imp_res.upsample_mips.length(), 3)
  // Check halo exists outside the 2x2 impulse core and is axially symmetric!
  let halo_x = imp_res.composite_hdr.pixels[7 * 16 + 11].r
  let halo_y = imp_res.composite_hdr.pixels[11 * 16 + 7].r
  assert_true(halo_x > 0.05)
  assert_true(abs_d(halo_x - halo_y) < 1.0e-9)
}

///|
test "SWB5-064 negative: post-tonemap/sRGB bloom mutant diverges, non-linear domain refused, and swapped separable pass breaks symmetry" {
  let probe = default_webgpu_hdr_probe(sample_count=4)
  let req = PostPlanRequest::default_hdr_silhouette()
  let post_tm_req : PostPlanRequest = {
    ..req,
    bloom_profile: { ..req.bloom_profile, evaluated_pre_tonemap: false, },
  }
  assert_true(
    compile_post_plan(probe, post_tm_req) is Err(BloomAfterToneMapHazard(..)),
  )

  // Non-SceneLinearHdr image passed to bright-pass is refused.
  let sdr_img = mk_solid_image(
    8,
    8,
    DisplayLinearSrgb,
    LinearRgba::new(0.9, 0.9, 0.9, 1.0),
  )
  assert_true(
    bloom_extract_bright_linear(sdr_img, 1.0)
    is Err(BloomAfterToneMapHazard(..)),
  )

  // Post-tonemap sRGB mutant fails threshold separation on a 4.0 linear highlight!
  let bright_hdr = mk_solid_image(
    8,
    8,
    SceneLinearHdr,
    LinearRgba::new(4.0, 4.0, 4.0, 1.0),
  )
  let bloom_prof = BloomProfile::default_linear_hdr(
    threshold_linear=1.0,
    intensity=0.5,
    mip_levels=2,
  )
  let linear_res = match run_linear_hdr_bloom(bright_hdr, bloom_prof) {
    Ok(r) => r
    Err(e) => abort("expected linear bloom, got: " + e.code())
  }
  let srgb_mutant = match
    bloom_post_tonemap_srgb_mutant(
      bright_hdr,
      ToneMapProfile::default_for(AgX),
      bloom_prof,
    ) {
    Ok(m) => m
    Err(e) => abort("expected mutant output, got: " + e.code())
  }
  // Linear bloom adds +2.0 to 4.0 -> 6.0; post-tonemap sRGB clips <= 1.0 so bloom adds ~0!
  assert_true(linear_res.composite_hdr.pixels[0].r > 5.5)
  assert_true(srgb_mutant.pixels[0].r < 1.1)

  // Swapped separable pass (H twice, no V) breaks H/V symmetry on isolated center impulse!
  let imp_pixels : Array[LinearRgba] = []
  for y = 0; y < 16; y = y + 1 {
    for x = 0; x < 16; x = x + 1 {
      if (x == 7 || x == 8) && (y == 7 || y == 8) {
        imp_pixels.push(LinearRgba::new(16.0, 16.0, 16.0, 1.0))
      } else {
        imp_pixels.push(LinearRgba::new(0.0, 0.0, 0.0, 1.0))
      }
    }
  }
  let imp_img : HdrImage = {
    width: 16,
    height: 16,
    domain: SceneLinearHdr,
    sample_count: 1,
    pixels: imp_pixels,
  }
  let swapped = match bloom_swapped_separable_mutant(imp_img, bloom_prof) {
    Ok(r) => r
    Err(e) => abort("expected swapped mutant, got: " + e.code())
  }
  let sw_hx = swapped.composite_hdr.pixels[7 * 16 + 11].r
  let sw_hy = swapped.composite_hdr.pixels[11 * 16 + 7].r
  assert_true(abs_d(sw_hx - sw_hy) > 0.1)
}

///|
test "SWB5-065 positive: all six pinned Three.js tone mapping operators obey exact curves and exposure sweeps" {
  let probe = default_webgpu_hdr_probe(sample_count=4)
  assert_eq(ToneMapOperator::core_v5().length(), 4)
  assert_eq(ToneMapOperator::all().length(), 6)

  for op in ToneMapOperator::all() {
    let req = PostPlanRequest::default_hdr_silhouette(operator=op)
    let plan = match compile_post_plan(probe, req) {
      Ok(p) => p
      Err(e) =>
        abort(
          "expected valid tone map plan for " + op.label() + ": " + e.code(),
        )
    }
    assert_eq(plan.tone_map_profile.operator, op)
    assert_eq(plan.tone_map_profile.exposure_applications, 1)

    // Monotonicity across exposure sweep [0.5, 1.0, 2.0] on linear midtone (0.5, 0.5, 0.5).
    let mid = LinearRgba::new(0.5, 0.5, 0.5, 1.0)
    let y05 = match
      apply_tone_mapping(mid, ToneMapProfile::default_for(op, exposure=0.5)) {
      Ok(c) => linear_rec709_luminance(c)
      Err(e) => abort("tonemap 0.5 failed: " + e.code())
    }
    let y10 = match
      apply_tone_mapping(mid, ToneMapProfile::default_for(op, exposure=1.0)) {
      Ok(c) => linear_rec709_luminance(c)
      Err(e) => abort("tonemap 1.0 failed: " + e.code())
    }
    let y20 = match
      apply_tone_mapping(mid, ToneMapProfile::default_for(op, exposure=2.0)) {
      Ok(c) => linear_rec709_luminance(c)
      Err(e) => abort("tonemap 2.0 failed: " + e.code())
    }
    assert_true(y05 < y10 && y10 < y20)
  }

  // Pin exact Three.js mathematical curve anchors on neutral gray (0.18) and highlight (4.0, 0.8, 0.2):
  let gray = LinearRgba::new(0.18, 0.18, 0.18, 1.0)
  // Reinhard(0.18) = 0.18 / 1.18 = 0.15254237...
  let rh = tonemap_reinhard(gray, 1.0)
  assert_true(abs_d(rh.r - 0.18 / 1.18) < 1.0e-9)
  // Linear(0.18) = 0.18
  assert_true(abs_d(tonemap_linear(gray, 1.0).r - 0.18) < 1.0e-9)
  // Neutral(0.18): x=0.18 >= 0.08 -> offset=0.04 -> 0.14 < 0.76 -> exact 0.14!
  let neu = tonemap_neutral(gray, 1.0)
  assert_true(abs_d(neu.r - 0.14) < 1.0e-9)
  // AgX(0.18) preserves near-neutral white balance (~0.184) and compresses highlight (4.0, 0.8, 0.2) smoothly < 1.0.
  let agx_g = tonemap_agx(gray, 1.0)
  assert_true(
    abs_d(agx_g.r - agx_g.g) < 0.01 && agx_g.r > 0.15 && agx_g.r < 0.23,
  )
  let hi = LinearRgba::new(4.0, 0.8, 0.2, 1.0)
  let agx_hi = tonemap_agx(hi, 1.0)
  let aces_hi = tonemap_aces_filmic(hi, 1.0)
  assert_true(agx_hi.r > 0.6 && agx_hi.r <= 1.0)
  assert_true(aces_hi.r > 0.7 && aces_hi.r <= 1.0)
}

///|
test "SWB5-065 negative: wrong operator substitution diverges and double/invalid exposure is refused" {
  let probe = default_webgpu_hdr_probe(sample_count=4)

  // Negative 1: Substituting ACESFilmic for AgX on saturated highlight diverges measurably.
  let hi = LinearRgba::new(4.0, 0.8, 0.2, 1.0)
  let agx_hi = tonemap_agx(hi, 1.0)
  let aces_hi = tonemap_aces_filmic(hi, 1.0)
  let delta = abs_d(agx_hi.r - aces_hi.r) +
    abs_d(agx_hi.g - aces_hi.g) +
    abs_d(agx_hi.b - aces_hi.b)
  assert_true(delta > 0.15)

  // Negative 2: Double exposure refused at config & plan level.
  let double_exp_req : PostPlanRequest = {
    ..PostPlanRequest::default_hdr_silhouette(operator=AgX),
    tone_map_profile: {
      ..ToneMapProfile::default_for(AgX),
      exposure_applications: 2,
    },
  }
  assert_true(
    compile_post_plan(probe, double_exp_req)
    is Err(DuplicateExposureHazard(applications=2)),
  )
  assert_true(
    apply_tone_mapping(hi, double_exp_req.tone_map_profile)
    is Err(DuplicateExposureHazard(applications=2)),
  )

  // Negative 3: Non-positive exposure & wrong working space refused.
  let neg_exp_req : PostPlanRequest = {
    ..PostPlanRequest::default_hdr_silhouette(operator=ACESFilmic),
    tone_map_profile: {
      ..ToneMapProfile::default_for(ACESFilmic),
      exposure: 0.0,
    },
  }
  assert_true(
    compile_post_plan(probe, neg_exp_req) is Err(InvalidToneMapConfig(..)),
  )
  let bad_space_req : PostPlanRequest = {
    ..PostPlanRequest::default_hdr_silhouette(operator=Neutral),
    tone_map_profile: {
      ..ToneMapProfile::default_for(Neutral),
      working_space: "display-p3-nonstandard",
    },
  }
  assert_true(
    compile_post_plan(probe, bad_space_req) is Err(InvalidToneMapConfig(..)),
  )
}

///|
test "SWB5-066 positive: output pass encodes sRGB exactly once identically across hardware sRGB and explicit shader modes" {
  let hw_probe = default_webgpu_hdr_probe(presentation_format=Bgra8UnormSrgb)
  let hw_plan = match
    compile_post_plan(hw_probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected hardware sRGB plan, got: " + e.code())
  }
  let sw_probe = default_webgl2_hdr_probe(presentation_format=Rgba8Unorm)
  let sw_plan = match
    compile_post_plan(sw_probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected explicit shader sRGB plan, got: " + e.code())
  }

  // Linear midtone 0.18 -> sRGB ~0.461 -> unorm8 118 in BOTH modes.
  let mid_img = mk_solid_image(
    2,
    2,
    DisplayLinearSrgb,
    LinearRgba::new(0.18, 0.18, 0.18, 1.0),
  )
  let hw_frame = match
    encode_output_srgb_image(mid_img, hw_plan.output_encoding) {
    Ok(f) => f
    Err(e) => abort("expected hw frame, got: " + e.code())
  }
  let sw_frame = match
    encode_output_srgb_image(mid_img, sw_plan.output_encoding) {
    Ok(f) => f
    Err(e) => abort("expected sw frame, got: " + e.code())
  }
  assert_eq(hw_frame.presented_srgb_u8, sw_frame.presented_srgb_u8)
  assert_eq(hw_frame.presented_srgb_u8[0], 118)
  // Hardware mode writes linear 0.18 to sRGB swapchain; shader mode writes encoded ~0.461.
  assert_true(abs_d(hw_frame.shader_written_rgb.pixels[0].r - 0.18) < 1.0e-9)
  assert_true(abs_d(sw_frame.shader_written_rgb.pixels[0].r - 0.4613) < 0.002)

  // Verify round-trip SRGBToLinear(LinearToSRGB(0.18)) ~= 0.18.
  let rt = srgb_to_linear_channel(linear_to_srgb_channel(0.18))
  assert_true(abs_d(rt - 0.18) < 1.0e-4)
}

///|
test "SWB5-066 negative: double sRGB and missing sRGB mutants are rejected and diverge sharply on neutral midtone" {
  let hw_probe = default_webgpu_hdr_probe(presentation_format=Bgra8UnormSrgb)
  let hw_plan = match
    compile_post_plan(hw_probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected hardware sRGB plan, got: " + e.code())
  }
  let double_enc : OutputEncodingProfile = {
    ..hw_plan.output_encoding,
    shader_encodes_srgb: true,
    srgb_encode_count: 2,
  }
  let mid_img = mk_solid_image(
    2,
    2,
    DisplayLinearSrgb,
    LinearRgba::new(0.18, 0.18, 0.18, 1.0),
  )
  assert_true(
    validate_post_plan({ ..hw_plan, output_encoding: double_enc, }, hw_probe)
    is Err(DoubleSrgbEncodingHazard(target_format=Bgra8UnormSrgb)),
  )
  assert_true(
    encode_output_srgb_image(mid_img, double_enc)
    is Err(DoubleSrgbEncodingHazard(target_format=Bgra8UnormSrgb)),
  )

  // Quantitative pixel divergence on midtone 0.18: single=118, double=182 (+64), missing=46 (-72).
  let dbl_u8 = double_srgb_mutant_u8(mid_img)
  let miss_u8 = missing_srgb_mutant_u8(mid_img)
  assert_true(dbl_u8[0] - 118 >= 60)
  assert_true(118 - miss_u8[0] >= 70)

  let sw_probe = default_webgl2_hdr_probe(presentation_format=Rgba8Unorm)
  let sw_plan = match
    compile_post_plan(sw_probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected shader sRGB plan, got: " + e.code())
  }
  let missing_enc : OutputEncodingProfile = {
    ..sw_plan.output_encoding,
    shader_encodes_srgb: false,
    srgb_encode_count: 0,
  }
  assert_true(
    validate_post_plan({ ..sw_plan, output_encoding: missing_enc, }, sw_probe)
    is Err(MissingSrgbEncodingHazard(target_format=Rgba8Unorm)),
  )
}

///|
test "SWB5-067 positive: explicit availability decisions (enabled, degraded, disabled_unsupported, omitted) for SSAO, FXAA, and SMAA" {
  let req_fxaa = PostPlanRequest::default_hdr_silhouette()
  let req_smaa : PostPlanRequest = { ..req_fxaa, sdr_aa_method: Smaa, }

  // Depth-enabled SMAA profile admits both SSAO and SMAA.
  let full_probe = default_webgpu_hdr_probe(single_sample_depth_sampling=true)
  let smaa_plan = match compile_post_plan(full_probe, req_smaa) {
    Ok(p) => p
    Err(e) => abort("expected SMAA plan, got: " + e.code())
  }
  match find_optional_decision(smaa_plan.optional_decisions, SdrAntiAliasing) {
    Some(d) => {
      assert_eq(d.state, Enabled)
      assert_eq(d.reason_code, "admitted_sdr_smaa")
    }
    None => abort("missing SDR AA decision")
  }

  // Profile without single-sample depth sampling marks SSAO DisabledUnsupported, keeps FXAA Enabled.
  let no_depth_probe = default_webgpu_hdr_probe(
    single_sample_depth_sampling=false,
  )
  let no_depth_plan = match compile_post_plan(no_depth_probe, req_fxaa) {
    Ok(p) => p
    Err(e) => abort("expected no-depth plan, got: " + e.code())
  }
  assert_eq(find_pass_index(no_depth_plan, SsaoInputReplay), -1)
  assert_true(find_pass_index(no_depth_plan, OptionalSdrAntiAliasing) >= 0)
  match find_optional_decision(no_depth_plan.optional_decisions, Ssao) {
    Some(d) => {
      assert_eq(d.state, DisabledUnsupported)
      assert_eq(d.reason_code, "missing_single_sample_depth_sampling")
    }
    None => abort("missing SSAO optional decision")
  }

  // Reduced-feature profile marks SSAO, Bloom, and FXAA Degraded explicitly.
  let reduced_probe = default_webgpu_hdr_probe(reduced_feature_profile=true)
  let reduced_plan = match compile_post_plan(reduced_probe, req_fxaa) {
    Ok(p) => p
    Err(e) => abort("expected reduced-feature plan, got: " + e.code())
  }
  for d in reduced_plan.optional_decisions {
    assert_eq(d.state, Degraded)
    assert_eq(d.reason_code, "reduced_feature_profile")
  }

  // Verify CPU FXAA and SMAA smooth a high-contrast step edge cleanly.
  let step_pixels : Array[LinearRgba] = []
  for _y = 0; _y < 4; _y = _y + 1 {
    for x = 0; x < 4; x = x + 1 {
      let v = if x < 2 { 0.0 } else { 1.0 }
      step_pixels.push(LinearRgba::new(v, v, v, 1.0))
    }
  }
  let step_img : HdrImage = {
    width: 4,
    height: 4,
    domain: DisplayLinearSrgb,
    sample_count: 1,
    pixels: step_pixels,
  }
  let fxaa_out = apply_sdr_aa(step_img, Fxaa)
  let smaa_out = apply_sdr_aa(step_img, Smaa)
  assert_true(fxaa_out.pixels[1].r > 0.0 && fxaa_out.pixels[1].r < 0.5)
  assert_true(
    smaa_out.pixels[1].r > 0.0 && smaa_out.pixels[1].r < fxaa_out.pixels[1].r,
  )
}

///|
test "SWB5-067 negative: disabled FXAA presented as enabled or SSAO without depth sampling fails" {
  let req = PostPlanRequest::default_hdr_silhouette()
  let reduced_probe = default_webgpu_hdr_probe(reduced_feature_profile=true)
  let reduced_plan = match compile_post_plan(reduced_probe, req) {
    Ok(p) => p
    Err(e) => abort("expected reduced-feature plan, got: " + e.code())
  }

  let false_aa_decisions : Array[OptionalPassDecision] = []
  for d in reduced_plan.optional_decisions {
    if d.pass_kind == SdrAntiAliasing {
      false_aa_decisions.push({
        ..d,
        state: Enabled,
        reason_code: "fake_enabled",
      })
    } else {
      false_aa_decisions.push(d)
    }
  }
  assert_true(
    validate_post_plan(
      { ..reduced_plan, optional_decisions: false_aa_decisions, },
      reduced_probe,
    )
    is Err(OptionalPassDecisionMismatch(pass_kind=SdrAntiAliasing, ..)),
  )

  let full_probe = default_webgpu_hdr_probe(single_sample_depth_sampling=true)
  let no_depth_probe = default_webgpu_hdr_probe(
    single_sample_depth_sampling=false,
  )
  let full_plan = match compile_post_plan(full_probe, req) {
    Ok(p) => p
    Err(e) => abort("expected full plan, got: " + e.code())
  }
  assert_true(
    validate_post_plan(full_plan, no_depth_probe)
    is Err(DisabledOptionalPassSampled(pass_kind=Ssao, ..)),
  )
}

///|
test "SWB5-072 positive: controller and target pool publish generation-compatible sets across resize and device recovery via v5_proofs::generation_equal" {
  let probe = default_webgpu_hdr_probe(sample_count=4)
  let ctrl = PostGraphController::new()

  let plan_gen1 = match
    compile_post_plan(
      probe,
      PostPlanRequest::default_hdr_silhouette(
        width=1280,
        height=720,
        device_generation=1,
        target_generation=1,
      ),
    ) {
    Ok(p) => p
    Err(e) => abort("expected gen1 plan, got: " + e.code())
  }
  let (_, pool1) = match ctrl.activate_with_pool(plan_gen1, probe) {
    Ok(res) => res
    Err(e) => abort("expected gen1 activate, got: " + e.code())
  }
  assert_eq(pool1.validate_plan_handles(plan_gen1), Ok(()))

  // Resize to 1920x1080 (device_gen=1, target_gen=2).
  let plan_gen2 = match
    compile_post_plan(
      probe,
      PostPlanRequest::default_hdr_silhouette(
        width=1920,
        height=1080,
        device_generation=1,
        target_generation=2,
      ),
    ) {
    Ok(p) => p
    Err(e) => abort("expected gen2 resize plan, got: " + e.code())
  }
  let (_, pool2) = match ctrl.activate_with_pool(plan_gen2, probe) {
    Ok(res) => res
    Err(e) => abort("expected gen2 activate, got: " + e.code())
  }
  assert_eq(pool2.active_target_generation, 2)
  assert_eq(pool2.active_width, 1920)
  assert_true(pool2.retiring_handles.length() > 0)

  // Device recovery (device_gen=2, target_gen=3).
  let plan_gen3 = match
    compile_post_plan(
      probe,
      PostPlanRequest::default_hdr_silhouette(
        width=1920,
        height=1080,
        device_generation=2,
        target_generation=3,
      ),
    ) {
    Ok(p) => p
    Err(e) => abort("expected gen3 recovery plan, got: " + e.code())
  }
  let (_, pool3) = match ctrl.activate_with_pool(plan_gen3, probe) {
    Ok(res) => res
    Err(e) => abort("expected gen3 activate, got: " + e.code())
  }
  assert_eq(pool3.active_device_generation, 2)
  assert_eq(pool3.active_target_generation, 3)

  let (pool3_fenced, retired) = pool3.retire_fenced(2)
  assert_true(retired.length() > 0)
  assert_eq(pool3_fenced.retiring_handles.length(), 0)
  for h in retired {
    assert_eq(h.lifecycle, Retired)
  }
}

///|
test "SWB5-072 negative: stale generation, mismatched handle generation, old-size reuse, and incomplete target set are refused via v5_proofs::generation_equal" {
  let probe = default_webgpu_hdr_probe(sample_count=4)
  let plan_gen1 = match
    compile_post_plan(
      probe,
      PostPlanRequest::default_hdr_silhouette(
        width=1280,
        height=720,
        device_generation=1,
        target_generation=1,
      ),
    ) {
    Ok(p) => p
    Err(e) => abort("expected gen1 plan, got: " + e.code())
  }
  let plan_gen3 = match
    compile_post_plan(
      probe,
      PostPlanRequest::default_hdr_silhouette(
        width=1920,
        height=1080,
        device_generation=2,
        target_generation=3,
      ),
    ) {
    Ok(p) => p
    Err(e) => abort("expected gen3 plan, got: " + e.code())
  }
  let pool3 = match TargetPoolState::from_plan(plan_gen3) {
    Ok(pool) => pool
    Err(e) => abort("expected gen3 pool, got: " + e.code())
  }

  // Negative 1: Late old-generation publish refused.
  assert_true(
    pool3.publish_target_set(
      plan_gen1.handles,
      1280,
      720,
      1,
      1,
      plan_gen1.profile,
    )
    is Err(StaleGenerationRefused(..)),
  )

  // Negative 2: Old plan from gen1 refused before submission via `@v5_proofs.generation_equal`.
  assert_true(
    pool3.validate_plan_handles(plan_gen1) is Err(StaleGenerationRefused(..)),
  )

  // Negative 3: Single handle carrying stale target_generation inside gen3 plan refused via `@v5_proofs.graph_admissible` + `@v5_proofs.generation_equal`.
  let stale_handles = plan_gen3.handles.copy()
  stale_handles[3] = { ..stale_handles[3], target_generation: 2, }
  let stale_plan : PostPlan = { ..plan_gen3, handles: stale_handles, }
  assert_true(
    validate_post_plan(stale_plan, probe) is Err(StaleGenerationRefused(..)),
  )

  // Negative 4: Old-size handle (1280x720) smuggled under unchanged effect name.
  let smuggled_handles = plan_gen3.handles.copy()
  smuggled_handles[2] = { ..smuggled_handles[2], width: 1280, height: 720, }
  let smuggled_plan : PostPlan = { ..plan_gen3, handles: smuggled_handles, }
  assert_true(
    pool3.validate_plan_handles(smuggled_plan)
    is Err(DimensionMismatchRefused(..)),
  )
  assert_true(
    validate_post_plan(smuggled_plan, probe)
    is Err(DimensionMismatchRefused(..)),
  )

  // Negative 5: Incomplete target set missing core roles refused.
  assert_true(
    pool3.publish_target_set(
      [plan_gen3.handles[0]],
      1920,
      1080,
      2,
      4,
      plan_gen3.profile,
    )
    is Err(IncompleteTargetSetRefused(..)),
  )
}

///|
test "WGSL and GLSL ES 3.00 post shader emitters preserve ABI, single sRGB, single-sample SSAO, and RT V-flip parity" {
  let hw_probe = default_webgpu_hdr_probe(presentation_format=Bgra8UnormSrgb)
  let sw_probe = default_webgl2_hdr_probe(presentation_format=Rgba8Unorm)
  for op in ToneMapOperator::all() {
    let p_hw = match
      compile_post_plan(
        hw_probe,
        PostPlanRequest::default_hdr_silhouette(operator=op),
      ) {
      Ok(p) => p
      Err(e) => abort("hw plan failed: " + e.code())
    }
    let sh_hw = match emit_post_shaders(p_hw) {
      Ok(s) => s
      Err(e) => abort("hw shader emit failed: " + e.code())
    }
    assert_false(sh_hw.wgsl_output_tonemap.contains("linear_to_srgb("))
    assert_false(sh_hw.glsl_output_tonemap.contains("linear_to_srgb("))
    assert_true(sh_hw.glsl_output_tonemap.contains("1.0 - v_uv.y"))
    assert_false(sh_hw.wgsl_output_tonemap.contains("1.0 - uv.y"))

    let p_sw = match
      compile_post_plan(
        sw_probe,
        PostPlanRequest::default_hdr_silhouette(operator=op),
      ) {
      Ok(p) => p
      Err(e) => abort("sw plan failed: " + e.code())
    }
    let sh_sw = match emit_post_shaders(p_sw) {
      Ok(s) => s
      Err(e) => abort("sw shader emit failed: " + e.code())
    }
    assert_true(sh_sw.wgsl_output_tonemap.contains("linear_to_srgb("))
    assert_true(sh_sw.glsl_output_tonemap.contains("linear_to_srgb("))

    // Negative shader mutant: double-sRGB shader validated against HardwareSrgbTarget is rejected!
    assert_true(
      validate_emitted_post_shaders(p_hw, sh_sw)
      is Err(DoubleSrgbEncodingHazard(..)),
    )
    // Negative shader mutant: multisampled SSAO shader is rejected!
    let bad_ssao_shader : EmittedPostShaders = {
      ..sh_hw,
      wgsl_ssao: "@group(3) @binding(0) var u_d: texture_depth_multisampled_2d;",
    }
    assert_true(
      validate_emitted_post_shaders(p_hw, bad_ssao_shader)
      is Err(MsaaDepthBlitRefused(..)),
    )
  }
}

///|
test "canonical_descriptor is deterministic across targets" {
  let probe = default_webgpu_hdr_probe(sample_count=4)
  let plan = match
    compile_post_plan(probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("expected plan, got: " + e.code())
  }
  let desc = plan.canonical_descriptor()
  assert_true(desc.contains("\"schema_version\":\"jenevelle.v5.postfx/1\""))
  assert_true(desc.contains("\"backend\":\"webgpu\""))
  assert_true(desc.contains("\"profile\":\"hdr_webgpu_rgba16float\""))
  assert_true(desc.contains("\"tone_map\":\"AgX\""))
  assert_true(desc.contains("\"srgb_encode_count\":1"))
}

///|
test "SWB6-037: pure MoonBit SHA-256 matches FIPS 180-4 vectors and shader digests are deterministic" {
  assert_eq(
    sha256_utf8_hex(""),
    "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855",
  )
  assert_eq(
    sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  assert_eq(
    sha256_utf8_hex("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq"),
    "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1",
  )
  assert_true(is_valid_sha256_hex(sha256_utf8_hex("jenevelle")))
  assert_false(is_valid_sha256_hex("not-a-digest"))

  let probe = default_webgpu_hdr_probe(presentation_format=Bgra8UnormSrgb)
  let plan = match
    compile_post_plan(probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("plan failed: " + e.code())
  }
  let sh1 = match emit_post_shaders(plan) {
    Ok(s) => s
    Err(e) => abort("emit_post_shaders failed: " + e.code())
  }
  let sh2 = match emit_post_shaders(plan) {
    Ok(s) => s
    Err(e) => abort("emit_post_shaders 2 failed: " + e.code())
  }
  let d1 = sh1.digests()
  let d2 = sh2.digests()
  assert_eq(d1, d2)
  assert_true(is_valid_sha256_hex(d1.wgsl_ssao_sha256))
  assert_true(is_valid_sha256_hex(d1.glsl_ssao_sha256))
  assert_true(is_valid_sha256_hex(d1.combined_sha256))
  assert_true(verify_shader_digest(sh1.wgsl_ssao, d1.wgsl_ssao_sha256))
  assert_false(
    verify_shader_digest(sh1.wgsl_ssao + " ", d1.wgsl_ssao_sha256),
  )
}

///|
test "SWB6-037: Horizon-Based GTAO replaces constant-1.0 SSAO stub in WGSL and GLSL ES 3.00 and rejects stub mutant" {
  let probe = default_webgpu_hdr_probe(presentation_format=Bgra8UnormSrgb)
  let plan = match
    compile_post_plan(probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("plan failed: " + e.code())
  }
  let sh = match emit_post_shaders(plan) {
    Ok(s) => s
    Err(e) => abort("emit_post_shaders failed: " + e.code())
  }
  // Constant-1.0 stub expressions must be completely gone.
  assert_false(sh.wgsl_ssao.contains("d * 0.0"))
  assert_false(sh.wgsl_ssao.contains("abs(n.z) * 0.0"))
  assert_false(sh.glsl_ssao.contains("d * 0.0"))
  assert_false(sh.glsl_ssao.contains("abs(n.z) * 0.0"))
  // Real Horizon-Based GTAO math must be present in both WGSL and GLSL ES 3.00.
  assert_true(sh.wgsl_ssao.contains("reconstruct_view_pos"))
  assert_true(sh.wgsl_ssao.contains("linearize_depth"))
  assert_true(sh.wgsl_ssao.contains("gtao_integrate_slice"))
  assert_true(sh.wgsl_ssao.contains("GTAO_SLICES"))
  assert_true(sh.wgsl_ssao.contains("GTAO_STEPS"))
  assert_true(sh.wgsl_ssao.contains("proj_n"))
  assert_true(sh.wgsl_ssao.contains("fall_pos"))
  assert_true(sh.wgsl_ssao.contains("raw_d >= 0.9999"))
  assert_false(sh.wgsl_ssao.contains("texture_depth_multisampled_2d"))
  assert_false(sh.wgsl_ssao.contains("1.0 - uv.y"))

  assert_true(sh.glsl_ssao.contains("#version 300 es"))
  assert_true(sh.glsl_ssao.contains("reconstruct_view_pos"))
  assert_true(sh.glsl_ssao.contains("linearize_depth"))
  assert_true(sh.glsl_ssao.contains("gtao_integrate_slice"))
  assert_true(sh.glsl_ssao.contains("GTAO_SLICES"))
  assert_true(sh.glsl_ssao.contains("GTAO_STEPS"))
  assert_true(sh.glsl_ssao.contains("proj_n"))
  assert_true(sh.glsl_ssao.contains("1.0 - v_uv.y"))
  assert_false(sh.glsl_ssao.contains("sampler2DMS"))

  // Negative control: substituting the legacy constant-1.0 SSAO stub is refused!
  let stub_ssao : EmittedPostShaders = {
    ..sh,
    wgsl_ssao: "@group(3) @binding(0) var u_ssao_depth: texture_2d<f32>; fn fs_ssao() { let ao = clamp(1.0 - max(0.0, d * 0.0 + abs(n.z) * 0.0), 0.0, 1.0); }",
  }
  assert_true(
    validate_emitted_post_shaders(plan, stub_ssao) is Err(ShaderStubRefused(..)),
  )
}

///|
test "SWB6-056..063: full production shader bundle emits paired WGSL+GLSL variants with SHA-256 digests and enforces LDR bloom refusal & tamper check" {
  let hdr_probe = default_webgpu_hdr_probe(presentation_format=Bgra8UnormSrgb)
  let ops : Array[ToneMapOperator] = [AgX, ACESFilmic, Neutral]
  for op in ops {
    let hdr_plan = match
      compile_post_plan(
        hdr_probe,
        PostPlanRequest::default_hdr_silhouette(operator=op),
      ) {
      Ok(p) => p
      Err(e) => abort("hdr plan failed: " + e.code())
    }
    let cfg = PostShaderBundleConfig::full_production_hdr(
      outline_width_px=3,
      lut_domain=DisplayLinearSrgb,
    )
    let b1 = match emit_post_shader_bundle(hdr_plan, config=cfg) {
      Ok(b) => b
      Err(e) => abort("emit_post_shader_bundle failed: " + e.code())
    }
    let b2 = match emit_post_shader_bundle(hdr_plan, config=cfg) {
      Ok(b) => b
      Err(e) => abort("emit_post_shader_bundle 2 failed: " + e.code())
    }
    // Determinism across repeated emissions.
    assert_eq(b1.manifest_sha256, b2.manifest_sha256)
    assert_eq(b1.variants.length(), 16)
    assert_true(b1.hdr_enabled)
    assert_true(b1.bloom_enabled)
    assert_eq(b1.bloom_pass_count, 4)
    assert_eq(b1.srgb_encode_count, 1)
    assert_true(b1.verify_all_digests())
    assert_true(validate_post_shader_bundle(hdr_plan, b1) is Ok(_))

    // Verify all 8 production shader families are present in both WGSL and GLSL ES 3.00.
    let gtao = b1.find_variant(GtaoHorizonOcclusion).unwrap()
    assert_true(gtao.wgsl_source.contains("gtao_integrate_slice"))
    assert_true(gtao.glsl_source.contains("gtao_integrate_slice"))

    let bloom_b = b1.find_variant(BloomMaskedBright).unwrap()
    assert_true(bloom_b.wgsl_source.contains("u_bloom_mask"))
    assert_true(bloom_b.glsl_source.contains("u_bloom_mask"))
    assert_true(b1.find_variant(BloomDownsample) is Some(_))
    assert_true(b1.find_variant(BloomSeparableBlur) is Some(_))
    assert_true(b1.find_variant(BloomUpsample) is Some(_))

    let smaa_w = b1.find_variant(SmaaBlendWeights).unwrap()
    assert_true(smaa_w.wgsl_source.contains("u_area_tex"))
    assert_true(smaa_w.wgsl_source.contains("u_search_tex"))
    assert_true(smaa_w.glsl_source.contains("u_area_tex"))
    assert_true(b1.find_variant(SmaaEdgeDetect) is Some(_))
    assert_true(b1.find_variant(SmaaNeighborhoodBlend) is Some(_))

    let traa = b1.find_variant(TemporalReprojectionAa).unwrap()
    assert_true(traa.wgsl_source.contains("rgb_to_ycocg"))
    assert_true(traa.wgsl_source.contains("reset_history"))
    assert_true(traa.glsl_source.contains("rgb_to_ycocg"))
    assert_true(traa.glsl_source.contains("disoccluded"))

    let ssr = b1.find_variant(ScreenSpaceReflections).unwrap()
    assert_true(ssr.wgsl_source.contains("u_fallback_env"))
    assert_true(ssr.wgsl_source.contains("edge_fade_band"))
    assert_true(ssr.wgsl_source.contains("let scene_color = textureSampleLevel(u_scene_color"))
    assert_true(ssr.wgsl_source.contains("mix(scene_color.rgb, refl_color, refl_weight)"))
    assert_false(ssr.wgsl_source.contains("textureSample("))
    assert_true(ssr.glsl_source.contains("mix(fallback, hit_color, confidence)"))
    assert_true(ssr.glsl_source.contains("vec4 scene_color = texture(u_scene_color, rt_uv);"))
    assert_true(ssr.glsl_source.contains("mix(scene_color.rgb, refl_color, refl_weight)"))

    let dof_c = b1.find_variant(DepthOfFieldCoc).unwrap()
    let dof_b = b1.find_variant(DepthOfFieldBokeh).unwrap()
    assert_true(dof_c.wgsl_source.contains("dof_linearize_depth"))
    assert_true(dof_b.wgsl_source.contains("fg_acc"))
    assert_true(dof_b.glsl_source.contains("bg_acc"))

    let outline = b1.find_variant(StableIdOutline).unwrap()
    assert_true(outline.wgsl_source.contains("declared_width_px=3"))
    assert_true(outline.wgsl_source.contains("id_is_selected"))
    assert_true(
      outline.glsl_source.contains("center_depth > neighbor_min_d + depth_eps"),
    )

    let lut = b1.find_variant(ColorGradingLut3d).unwrap()
    assert_true(lut.wgsl_source.contains("sample_lut3d_trilinear"))
    assert_true(lut.glsl_source.contains("precision highp sampler3D;"))
    assert_true(lut.glsl_source.contains("domain=display_linear_srgb"))

    let fxaa = b1.find_variant(Fxaa311Quality).unwrap()
    assert_true(fxaa.wgsl_source.contains("fs_fxaa_311"))
    assert_true(fxaa.glsl_source.contains("fxaa_ign_dither"))

    // Negative control (SWB6-037): 1-character tamper in emitted source fails digest check!
    let tampered_variants : Array[EmittedShaderVariant] = []
    for v in b1.variants {
      if v.kind == GtaoHorizonOcclusion {
        tampered_variants.push({ ..v, wgsl_source: v.wgsl_source + " " })
      } else {
        tampered_variants.push(v)
      }
    }
    let tampered_bundle : EmittedPostShaderBundle = {
      ..b1,
      variants: tampered_variants,
    }
    assert_false(tampered_bundle.verify_all_digests())
    assert_true(
      validate_post_shader_bundle(hdr_plan, tampered_bundle)
      is Err(ShaderDigestMismatch(..)),
    )
  }

  // SWB6-056: 8-bit RGBA8 LDR fallback emits 0 bloom passes and refuses forced bloom!
  let ldr_probe = default_webgl2_no_float_probe(ldr_supported=true)
  let ldr_plan = match
    compile_post_plan(ldr_probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("ldr plan failed: " + e.code())
  }
  let ldr_bundle = match emit_post_shader_bundle(ldr_plan) {
    Ok(b) => b
    Err(e) => abort("ldr bundle failed: " + e.code())
  }
  assert_false(ldr_bundle.hdr_enabled)
  assert_false(ldr_bundle.bloom_enabled)
  assert_eq(ldr_bundle.bloom_pass_count, 0)
  assert_true(ldr_bundle.find_variant(BloomMaskedBright) is None)
  assert_true(ldr_bundle.verify_all_digests())

  let forced_bloom_cfg : PostShaderBundleConfig = {
    ..PostShaderBundleConfig::default_for_plan(ldr_plan),
    bloom_enabled: true,
  }
  assert_true(
    emit_post_shader_bundle(ldr_plan, config=forced_bloom_cfg)
    is Err(BloomOnLdrTargetRefused(..)),
  )
}

///|
test "SWB6-055 & SWB6-063 positive: composable post graph admits custom passes, topologically schedules lifetimes, propagates jitter, and sets 0 bloom passes on RGBA8" {
  // Start from canonical HDR graph and insert a caller-registered custom HDR pass
  // AFTER bloom and BEFORE tone mapping (appended out-of-order at the tail of `passes`!).
  let base = ComposablePostGraph::default_hdr_graph(
    backend=WebGpu,
    width=1920,
    height=1080,
    scene_color_format=Rgba16Float,
    presentation_format=Bgra8UnormSrgb,
    temporal_jitter_enabled=true,
    bloom_enabled=true,
    gtao_enabled=true,
    ssr_enabled=true,
    aa_method=Smaa,
  )
  let custom_att : ComposableAttachmentDecl = {
    attachment_id: "custom_lens_hdr",
    format: Rgba16Float,
    color_domain: SceneLinearHdr,
    width: 1920,
    height: 1080,
    sample_count: 1,
    is_external_input: false,
    is_presentation_output: false,
  }
  let custom_pass : ComposablePassDecl = {
    pass_id: "custom_chromatic_aberration",
    stage: CustomUserPass("chromatic_aberration"),
    reads: ["bloom_composite_hdr"],
    writes: ["custom_lens_hdr"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: false,
    requires_hdr_target: true,
    texture_binding_count: 1,
  }
  let updated_tonemap : ComposablePassDecl = {
    pass_id: "tone_mapping",
    stage: ToneMappingPass,
    reads: ["custom_lens_hdr"],
    writes: ["tonemapped_sdr"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: 1,
  }
  let graph = base
    .with_attachment(custom_att)
    .replace_pass("tone_mapping", updated_tonemap)
    .with_custom_pass(custom_pass)

  let sched1 = match compile_composable_post_graph(graph) {
    Ok(s) => s
    Err(e) => abort("expected valid composable schedule, got: " + e.code())
  }
  let sched2 = match compile_composable_post_graph(graph) {
    Ok(s) => s
    Err(e) => abort("expected valid composable schedule 2, got: " + e.code())
  }
  assert_eq(sched1, sched2)
  assert_true(is_valid_sha256_hex(sched1.schedule_sha256))
  assert_true(sched1.hdr_enabled)
  assert_eq(sched1.bloom_pass_count, 3)
  assert_eq(sched1.custom_pass_count, 1)
  assert_eq(sched1.srgb_encode_count, 1)
  assert_true(sched1.gpu_targets_allocated > 0)

  // Topological sort must place custom_chromatic_aberration AFTER bloom and BEFORE tone_mapping!
  let bloom_idx = sched1.find_pass_order("bloom_upsample_composite")
  let custom_idx = sched1.find_pass_order("custom_chromatic_aberration")
  let tonemap_idx = sched1.find_pass_order("tone_mapping")
  let traa_idx = sched1.find_pass_order("temporal_reprojection_aa")
  assert_true(traa_idx >= 0 && traa_idx < bloom_idx)
  assert_true(bloom_idx >= 0 && bloom_idx < custom_idx)
  assert_true(custom_idx < tonemap_idx)

  // Verify resource lifetime calculation and transient slot pooling.
  let custom_lt = sched1.find_lifetime("custom_lens_hdr").unwrap()
  assert_true(custom_lt.is_transient)
  assert_eq(custom_lt.first_write_index, custom_idx)
  assert_eq(custom_lt.first_use_index, custom_idx)
  assert_eq(custom_lt.last_use_index, tonemap_idx)
  assert_true(custom_lt.allocated_slot >= 0)
  // Multiple non-overlapping same-format HDR transients share pooled slots.
  let mut transient_count : Int32 = 0
  for lt in sched1.lifetimes {
    if lt.is_transient {
      transient_count = transient_count + 1
    }
  }
  assert_true(sched1.pooled_transient_slot_count < transient_count)

  // Verify coherent subpixel jitter propagation to opaque, transmission, and reflection passes!
  assert_true(sched1.jitter_report.temporal_jitter_enabled)
  assert_true(sched1.jitter_report.opaque_jitter_propagated)
  assert_true(sched1.jitter_report.transmission_jitter_propagated)
  assert_true(sched1.jitter_report.reflection_jitter_propagated)
  assert_true(sched1.jitter_report.coherent)
  assert_true(validate_composable_jitter_coherence(sched1) is Ok(_))

  // Positive 8-bit RGBA8 LDR graph: 0 bloom passes, single sRGB encode.
  let ldr_graph = ComposablePostGraph::default_ldr_rgba8_graph()
  let ldr_sched = match compile_composable_post_graph(ldr_graph) {
    Ok(s) => s
    Err(e) => abort("expected valid RGBA8 schedule, got: " + e.code())
  }
  assert_false(ldr_sched.hdr_enabled)
  assert_eq(ldr_sched.bloom_pass_count, 0)
  assert_eq(ldr_sched.srgb_encode_count, 1)
}

///|
test "SWB6-055, SWB6-056, SWB6-063 negative: composable post graph refuses cycles, RBW, same-pass aliases, bloom-after-tonemap, bloom-on-RGBA8, double-sRGB, and jitter mismatch" {
  let base = ComposablePostGraph::default_hdr_graph(
    backend=WebGpu,
    presentation_format=Bgra8UnormSrgb,
    temporal_jitter_enabled=true,
    bloom_enabled=true,
    ssr_enabled=true,
  )

  // 1. Same-pass read/write attachment alias (SWB6-055).
  let self_alias_graph = base.with_custom_pass({
    pass_id: "bad_self_alias",
    stage: CustomUserPass("alias"),
    reads: ["bloom_composite_hdr"],
    writes: ["bloom_composite_hdr"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: 1,
  })
  assert_true(
    compile_composable_post_graph(self_alias_graph)
    is Err(SamePassAttachmentAlias(..)),
  )

  // 2. Dependency cycle between custom passes (SWB6-055).
  let cycle_graph = base
    .with_attachment({
      attachment_id: "cyc_a_buf",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width: 1280,
      height: 720,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    .with_attachment({
      attachment_id: "cyc_b_buf",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width: 1280,
      height: 720,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    .with_custom_pass({
      pass_id: "cycle_a",
      stage: CustomUserPass("cycle_a"),
      reads: ["cyc_b_buf"],
      writes: ["cyc_a_buf"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 1,
    })
    .with_custom_pass({
      pass_id: "cycle_b",
      stage: CustomUserPass("cycle_b"),
      reads: ["cyc_a_buf"],
      writes: ["cyc_b_buf"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 1,
    })
  assert_true(
    compile_composable_post_graph(cycle_graph) is Err(CyclicDependency(..)),
  )

  // 3a. Read-before-write hazard: reading an unwritten transient attachment (SWB6-055).
  let unwritten_rbw_graph = base
    .with_attachment({
      attachment_id: "never_written_buf",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width: 1280,
      height: 720,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    .with_attachment({
      attachment_id: "rbw_out",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width: 1280,
      height: 720,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    .with_custom_pass({
      pass_id: "rbw_reader",
      stage: CustomUserPass("rbw"),
      reads: ["never_written_buf"],
      writes: ["rbw_out"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 1,
    })
  assert_true(
    compile_composable_post_graph(unwritten_rbw_graph)
    is Err(ReadBeforeWriteHazard(..)),
  )

  // 3b. Read-before-write hazard via explicit ordering forcing writer after reader (SWB6-055).
  let explicit_rbw_graph = base
    .with_attachment({
      attachment_id: "early_read_out",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width: 1280,
      height: 720,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    .with_custom_pass({
      pass_id: "early_reader",
      stage: CustomUserPass("early_reader"),
      reads: ["bloom_composite_hdr"],
      writes: ["early_read_out"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 1,
    })
    .replace_pass("bloom_upsample_composite", {
      pass_id: "bloom_upsample_composite",
      stage: LinearHdrBloom,
      reads: ["traa_resolved", "bloom_mip_hdr"],
      writes: ["bloom_composite_hdr"],
      explicit_after: ["early_reader"],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 2,
    })
  assert_true(
    compile_composable_post_graph(explicit_rbw_graph)
    is Err(ReadBeforeWriteHazard(..)),
  )

  // 3c. Strict ordered validator refuses submitted array order with reader before writer.
  let reversed_passes : Array[ComposablePassDecl] = []
  for i = base.passes.length() - 1; i >= 0; i = i - 1 {
    reversed_passes.push(base.passes[i])
  }
  assert_true(
    validate_ordered_composable_graph({ ..base, passes: reversed_passes })
    is Err(ReadBeforeWriteHazard(..)),
  )

  // 4. Bloom scheduled AFTER tone mapping (SWB6-063).
  let post_tm_bloom_graph = base
    .with_attachment({
      attachment_id: "bad_post_tm_bloom_out",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width: 1280,
      height: 720,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    .with_pass({
      pass_id: "bloom_after_tonemap",
      stage: LinearHdrBloom,
      reads: ["tonemapped_sdr"],
      writes: ["bad_post_tm_bloom_out"],
      explicit_after: ["tone_mapping"],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 1,
    })
  assert_true(
    compile_composable_post_graph(post_tm_bloom_graph)
    is Err(BloomAfterToneMapHazard(..)),
  )

  // 5. Bloom enabled on an 8-bit RGBA8 LDR target (SWB6-056).
  let ldr_with_bloom = ComposablePostGraph::default_ldr_rgba8_graph()
    .with_attachment({
      attachment_id: "ldr_bloom_out",
      format: Rgba8Unorm,
      color_domain: DisplayLinearSrgb,
      width: 1280,
      height: 720,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    .with_pass({
      pass_id: "forbidden_ldr_bloom",
      stage: LinearHdrBloom,
      reads: ["transmission_color"],
      writes: ["ldr_bloom_out"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 1,
    })
  assert_true(
    compile_composable_post_graph(ldr_with_bloom)
    is Err(BloomOnLdrTargetRefused(..)),
  )

  // 6a. Double sRGB display encoding on hardware sRGB target (SWB6-063).
  let hw_double_srgb = base.replace_pass("tone_mapping", {
    pass_id: "tone_mapping",
    stage: ToneMappingPass,
    reads: ["bloom_composite_hdr"],
    writes: ["tonemapped_sdr"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: true,
    requires_hdr_target: false,
    texture_binding_count: 1,
  })
  assert_true(
    compile_composable_post_graph(hw_double_srgb)
    is Err(DoubleSrgbEncodingHazard(..)),
  )

  // 6b. Double sRGB display encoding via two explicit shader sRGB passes on Rgba8Unorm.
  let sw_base = ComposablePostGraph::default_hdr_graph(
    backend=WebGl2,
    scene_color_format=Rgba16fHalfFloat,
    presentation_format=Rgba8Unorm,
  )
  let sw_double_srgb = sw_base.replace_pass("display_present", {
    pass_id: "display_present",
    stage: DisplayEncode,
    reads: ["fxaa_sdr"],
    writes: ["presentation_target"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: true,
    requires_hdr_target: false,
    texture_binding_count: 1,
  })
  assert_true(
    compile_composable_post_graph(sw_double_srgb)
    is Err(DoubleSrgbEncodingHazard(..)),
  )

  // 6c. Missing sRGB display encoding on linear Rgba8Unorm target.
  let sw_missing_srgb = sw_base.replace_pass("tone_mapping", {
    pass_id: "tone_mapping",
    stage: ToneMappingPass,
    reads: ["bloom_composite_hdr"],
    writes: ["tonemapped_sdr"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: 1,
  })
  assert_true(
    compile_composable_post_graph(sw_missing_srgb)
    is Err(MissingSrgbEncodingHazard(..)),
  )

  // 7. Unjittered transmission pass breaks temporal jitter coherence (SWB6-063).
  let unjittered_tx = base.replace_pass("transmission_copy", {
    pass_id: "transmission_copy",
    stage: TransmissionCopy,
    reads: ["opaque_color", "scene_depth"],
    writes: ["transmission_color"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: 2,
  })
  assert_true(
    compile_composable_post_graph(unjittered_tx)
    is Err(JitterCoherenceHazard(..)),
  )
  let unjittered_diag = match
    compile_composable_post_graph(unjittered_tx, enforce_jitter_coherence=false) {
    Ok(s) => s
    Err(e) => abort("expected diagnostic schedule, got: " + e.code())
  }
  assert_true(unjittered_diag.jitter_report.opaque_jitter_propagated)
  assert_false(unjittered_diag.jitter_report.transmission_jitter_propagated)
  assert_true(unjittered_diag.jitter_report.reflection_jitter_propagated)
  assert_false(unjittered_diag.jitter_report.coherent)
  assert_true(
    validate_composable_jitter_coherence(unjittered_diag)
    is Err(JitterCoherenceHazard(..)),
  )
}

///|
test "S-05 regression: WGSL post shaders use textureSampleLevel in all branched/looped passes across HDR and LDR bundles" {
  let probe = default_webgpu_hdr_probe(presentation_format=Bgra8UnormSrgb)
  let hdr_plan = match
    compile_post_plan(probe, PostPlanRequest::default_hdr_silhouette()) {
    Ok(p) => p
    Err(e) => abort("HDR plan failed: " + e.code())
  }
  let hdr_bundle = match
    emit_post_shader_bundle(
      hdr_plan,
      config=PostShaderBundleConfig::full_production_hdr(),
    ) {
    Ok(b) => b
    Err(e) => abort("HDR bundle failed: " + e.code())
  }
  assert_eq(hdr_bundle.variants.length(), 16)
  assert_eq(hdr_bundle.enabled_variant_count(), 16)
  assert_true(hdr_bundle.verify_all_digests())
  let explicit_lod_kinds : Array[PostShaderVariantKind] = [
    GtaoHorizonOcclusion,
    BloomSeparableBlur,
    SmaaBlendWeights,
    SmaaNeighborhoodBlend,
    TemporalReprojectionAa,
    ScreenSpaceReflections,
    DepthOfFieldBokeh,
    StableIdOutline,
    Fxaa311Quality,
  ]
  for kind in explicit_lod_kinds {
    let v = hdr_bundle.find_variant(kind).unwrap()
    assert_false(v.wgsl_source.contains("textureSample("))
    assert_true(v.wgsl_source.contains("textureSampleLevel("))
  }
  // Verify direct emit_post_shaders paths share the same uniformity fix.
  let direct = match emit_post_shaders(hdr_plan) {
    Ok(s) => s
    Err(e) => abort("emit_post_shaders failed: " + e.code())
  }
  assert_false(direct.wgsl_ssao.contains("textureSample("))
  assert_true(direct.wgsl_ssao.contains("textureSampleLevel("))
  assert_false(direct.wgsl_bloom_blur.contains("textureSample("))
  assert_true(direct.wgsl_bloom_blur.contains("textureSampleLevel("))

  // Verify LDR fallback bundle (12 variants, 0 bloom) also passes uniformity guard.
  let ldr_probe = default_webgl2_no_float_probe(ldr_supported=true)
  let ldr_req : PostPlanRequest = {
    ..PostPlanRequest::default_hdr_silhouette(),
    bloom_profile: BloomProfile::default_linear_hdr(enabled=false),
  }
  let ldr_plan = match compile_post_plan(ldr_probe, ldr_req) {
    Ok(p) => p
    Err(e) => abort("LDR plan failed: " + e.code())
  }
  let ldr_cfg : PostShaderBundleConfig = {
    ..PostShaderBundleConfig::full_production_hdr(),
    bloom_enabled: false,
  }
  let ldr_bundle = match emit_post_shader_bundle(ldr_plan, config=ldr_cfg) {
    Ok(b) => b
    Err(e) => abort("LDR bundle failed: " + e.code())
  }
  assert_eq(ldr_bundle.variants.length(), 12)
  assert_eq(ldr_bundle.bloom_pass_count, 0)
  assert_true(ldr_bundle.verify_all_digests())
  for v in ldr_bundle.variants {
    if v.kind != SmaaEdgeDetect &&
      v.kind != DepthOfFieldCoc &&
      v.kind != ColorGradingLut3d &&
      v.kind != OutputToneMap {
      assert_false(v.wgsl_source.contains("textureSample("))
      assert_true(v.wgsl_source.contains("textureSampleLevel("))
    }
  }
}
