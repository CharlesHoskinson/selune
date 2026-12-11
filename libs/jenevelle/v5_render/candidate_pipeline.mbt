///|
/// Real Integrated Jenevelle v5 Candidate Pipeline Assembly (`N10-B2` / `R1-H02`).
/// Composes all 8 sibling v5 MoonBit packages (`v5_material`, `v5_shader`,
/// `v5_lighting`, `v5_ibl`, `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`,
/// `v5_proofs`) with `v5_render` coverage/sidedness (`SWB5-004`),
/// upload arena orchestration (`align_up_checked`, `checked_record_offset`),
/// and evidence-gate admission (`can_attach_evidence`, `SWB5-127`).
///
/// `V5-R1-H02`: Pure frame planning NEVER fabricates a live WebGL2 or WebGPU
/// observation. Hardware execution classification defaults to `unknown` when
/// unobserved and classifies strictly from explicit runtime observations passed
/// by the actual browser/native execution boundary.

///|
#derive(Eq, Debug)
pub(all) enum CandidateBackendTarget {
  CandidateWebGpu
  CandidateWebGl2
}

///|
pub fn CandidateBackendTarget::label(self : CandidateBackendTarget) -> String {
  match self {
    CandidateWebGpu => "webgpu"
    CandidateWebGl2 => "webgl2"
  }
}

///|
/// Explicit runtime graphics observation passed in from real browser/native
/// context acquisition and pixel readback (`V5-R1-H02`).
#derive(Eq, Debug)
pub(all) struct RuntimeExecutionObservation {
  execution_id : String
  webgpu_adapter_present : Bool
  webgpu_is_fallback_adapter : Bool?
  webgpu_vendor : String
  webgpu_architecture : String
  webgpu_device : String
  webgpu_description : String
  webgpu_native_submit_verified : Bool
  webgl2_context_acquired : Bool
  webgl2_live_pixels_verified : Bool
  webgl2_renderer_string : String
  host_graphics_corroborated : Bool
  webgpu_explicitly_unsupported : Bool
}

///|
/// Default unobserved execution state: zero fabricated GPU/WebGL2 claims.
pub fn RuntimeExecutionObservation::unobserved() -> RuntimeExecutionObservation {
  {
    execution_id: "",
    webgpu_adapter_present: false,
    webgpu_is_fallback_adapter: None,
    webgpu_vendor: "",
    webgpu_architecture: "",
    webgpu_device: "",
    webgpu_description: "",
    webgpu_native_submit_verified: false,
    webgl2_context_acquired: false,
    webgl2_live_pixels_verified: false,
    webgl2_renderer_string: "",
    host_graphics_corroborated: false,
    webgpu_explicitly_unsupported: false,
  }
}

///|
#derive(Eq, Debug)
pub(all) struct AssembledV5Candidate {
  frame : FrameInput
  backend_target : CandidateBackendTarget
  material_digest_sha256 : String
  material_ubo_bytes : Int
  abi_reflected_ok : Bool
  fragment_unit_count : Int
  upload_arena_bytes_used : Int
  selected_light_count : Int
  environment_mode : String
  post_pass_count : Int
  lookdev_fixture_count : Int
  rc4_carry_forward_fixture : String
  hardware_evidence_class : String
  opaque_draw_count : Int
  blend_draw_count : Int
}

///|
/// Builds the default directional key light for integrated candidate checks.
pub fn default_candidate_lights() -> Array[@v5_lighting.LightEntry] {
  [
    {
      light: @v5_lighting.Directional({
        stable_id: 1U,
        color_linear: { x: 1.0, y: 0.98, z: 0.95 },
        intensity: 3.0,
        emission_direction: { x: -0.5, y: -0.8, z: -0.3 },
        casts_shadow: true,
        csm_enabled: true,
      }),
      declared_priority: 1,
      importance_score: 10.0,
      enabled: true,
    },
  ]
}

///|
/// Builds the default layered OPAQUE + MASK + BLEND coverage cards for `SWB5-004`.
pub fn default_candidate_coverage_requests() -> Array[PrimitiveCoverageRequest] {
  [
    {
      primitive_id: 1,
      alpha_mode: Opaque,
      alpha_cutoff: 0.5,
      double_sided: false,
      has_transmission: false,
      view_depth: 2.0,
    },
    {
      primitive_id: 2,
      alpha_mode: Mask,
      alpha_cutoff: 0.5,
      double_sided: true,
      has_transmission: false,
      view_depth: 3.0,
    },
    {
      primitive_id: 3,
      alpha_mode: Blend,
      alpha_cutoff: 0.5,
      double_sided: false,
      has_transmission: false,
      view_depth: 5.0,
    },
  ]
}

///|
/// Classifies hardware execution honesty strictly from observed runtime
/// acquisition and pixel readback (`V5-R1-H02`). Never fabricates a live
/// WebGL2 or hardware WebGPU observation; when no runtime observation has been
/// supplied (`obs.execution_id == ""`), returns `"unknown"`.
pub fn classify_observed_runtime_execution(
  backend_target : CandidateBackendTarget,
  obs : RuntimeExecutionObservation,
) -> String {
  if obs.execution_id.length() == 0 {
    return @v5_webgpu_hw.InconclusiveUnknown.to_wire_string()
  }
  let adapter : @v5_webgpu_hw.AdapterObservation = if obs.webgpu_adapter_present {
    @v5_webgpu_hw.AdapterObservation::new(
      true,
      true,
      obs.webgpu_is_fallback_adapter,
      obs.webgpu_vendor,
      obs.webgpu_architecture,
      obs.webgpu_device,
      obs.webgpu_description,
    )
  } else {
    @v5_webgpu_hw.AdapterObservation::unavailable()
  }
  let wgsl_exec : @v5_webgpu_hw.NativeWgslExecutionEvidence = if obs.webgpu_native_submit_verified {
    @v5_webgpu_hw.NativeWgslExecutionEvidence::shaded_complete()
  } else {
    @v5_webgpu_hw.NativeWgslExecutionEvidence::none()
  }
  let webgl2_obs : @v5_webgpu_hw.WebGl2Observation = {
    context_acquired: obs.webgl2_context_acquired,
    live_pixels_verified: obs.webgl2_live_pixels_verified,
    renderer_string: obs.webgl2_renderer_string,
  }
  let host_graphics : @v5_webgpu_hw.HostGraphicsRecord? = if obs.host_graphics_corroborated &&
    obs.execution_id.length() > 0 &&
    obs.webgpu_vendor.length() > 0 {
    Some({
      source: @v5_webgpu_hw.NativeHostProbe,
      execution_id: obs.execution_id,
      gpu_model: obs.webgpu_vendor + " " + obs.webgpu_architecture,
      driver: "corroborated",
      graphics_backend: "d3d12_or_metal_or_vulkan",
    })
  } else {
    None
  }
  let requested_mode : @v5_webgpu_hw.RequestedRenderMode = match backend_target {
    CandidateWebGpu => @v5_webgpu_hw.PreferredWebGpuMode
    CandidateWebGl2 => @v5_webgpu_hw.ForcedWebGl2Mode
  }
  let qual_input : @v5_webgpu_hw.QualificationInput = {
    execution_id: obs.execution_id,
    requested_mode,
    adapter,
    wgsl_execution: wgsl_exec,
    webgl2: webgl2_obs,
    host_graphics,
    webgpu_explicitly_unsupported: obs.webgpu_explicitly_unsupported,
  }
  @v5_webgpu_hw.classify_hardware_evidence(qual_input).evidence_class.to_wire_string()
}

///|
/// Executes the complete end-to-end Jenevelle v5 candidate frame planner across
/// all 8 sibling packages (`v5_material`, `v5_shader`, `v5_lighting`, `v5_ibl`,
/// `v5_postfx`, `v5_lookdev`, `v5_webgpu_hw`, `v5_proofs`).
/// When `runtime_obs` is omitted, `hardware_evidence_class` honestly remains
/// `"unknown"` (`V5-R1-H02`).
pub fn assemble_v5_candidate_frame(
  frame : FrameInput,
  backend_target : CandidateBackendTarget,
  gltf_material_json : String?,
  light_entries : Array[@v5_lighting.LightEntry],
  coverage_requests : Array[PrimitiveCoverageRequest],
  arena_capacity_bytes : Int,
  runtime_obs? : RuntimeExecutionObservation = RuntimeExecutionObservation::unobserved(),
) -> Result[AssembledV5Candidate, String] {
  // 1. Checked 8-tuple frame-input validation
  match validate_frame_input(frame) {
    Err(_) => return Err("frame_input_invalid")
    Ok(_) => ()
  }
  if frame.renderer_generation < 1 {
    return Err("renderer_generation_must_be_positive")
  }

  // 2. `v5_material`: decode glTF material JSON (or default core) & compile canonical 256 B record
  let material_ir = match gltf_material_json {
    Some(raw_json) =>
      match @v5_material.decode_gltf_material_json(raw_json, 0) {
        Err(_) => return Err("v5_material_decode_refused")
        Ok(ir) => ir
      }
    None => @v5_material.MaterialIR::default_core()
  }
  let compiled_material = match
    @v5_material.compile_material_record(
      material_ir,
      opts=@v5_material.MaterialPackOptions::default_unpacked(),
    ) {
    Err(_) => return Err("v5_material_compile_refused")
    Ok(rec) => rec
  }

  // 3. `v5_shader`: validate canonical reflected ABI layout & 16-unit portable fragment budget
  let reflected_abi = @v5_shader.canonical_reflected_abi_layout(
    observed_min_ubo_alignment=V5_PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
  )
  match
    @v5_shader.validate_reflected_abi(
      reflected_abi,
      V5_PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
    ) {
    Err(_) => return Err("v5_shader_reflected_abi_refused")
    Ok(_) => ()
  }
  let variant_plan = @v5_shader.canonical_fragment_variant_plan(
    @v5_shader.CoreMrIblShadow,
  )
  let stage_limits = match backend_target {
    CandidateWebGpu => @v5_shader.portable_webgpu_stage_limits()
    CandidateWebGl2 => @v5_shader.portable_webgl2_stage_limits()
  }
  let unit_summary = match
    @v5_shader.validate_fragment_unit_plan(variant_plan, stage_limits) {
    Err(_) => return Err("v5_shader_unit_budget_refused")
    Ok(s) => s
  }

  // 4. `v5_lighting`: select bounded light list for active generation
  let light_budget = match backend_target {
    CandidateWebGpu => @v5_lighting.LightBudgetProfile::webgpu_portable()
    CandidateWebGl2 => @v5_lighting.LightBudgetProfile::webgl2_portable()
  }
  let light_list = match
    @v5_lighting.select_bounded_light_list_for_generation(
      light_entries,
      None,
      light_budget,
      frame.renderer_generation,
      frame.renderer_generation,
    ) {
    Err(_) => return Err("v5_lighting_selection_refused")
    Ok(ll) => ll
  }

  // 5. `v5_render/orchestration` (`v5_proofs::align_up_checked` & `checked_record_offset`)
  let upload_plan = match
    orchestrate_frame_upload_plan(
      frame,
      1,
      1,
      light_list.selected.length(),
      V5_PORTABLE_UNIFORM_OFFSET_ALIGNMENT,
      arena_capacity_bytes,
    ) {
    Err(_) => return Err("v5_render_upload_orchestration_refused")
    Ok(p) => p
  }

  // 6. `v5_ibl`: initialize active environment binding (analytic hemisphere fallback) & audit non-blank
  let fallback_hemi = @v5_ibl.AnalyticHemisphereProfile::default_profile()
  let env_binding = @v5_ibl.ActiveEnvironmentBinding::initial(
    fallback=fallback_hemi,
  )
  match
    @v5_ibl.audit_active_environment_not_blank(
      env_binding.mode,
      env_binding.fallback.sky_color_linear,
    ) {
    Err(_) => return Err("v5_ibl_blank_environment_refused")
    Ok(_) => ()
  }

  // 7. `v5_postfx`: compile linear HDR + post-processing pass graph for active generation
  let hdr_probe = match backend_target {
    CandidateWebGpu => @v5_postfx.default_webgpu_hdr_probe()
    CandidateWebGl2 => @v5_postfx.default_webgl2_hdr_probe()
  }
  let post_req = @v5_postfx.PostPlanRequest::default_hdr_silhouette(
    device_generation=frame.renderer_generation,
    target_generation=frame.renderer_generation,
  )
  let post_plan = match @v5_postfx.compile_post_plan(hdr_probe, post_req) {
    Err(_) => return Err("v5_postfx_compile_refused")
    Ok(pp) => pp
  }

  // 8. `v5_lookdev`: bind pinned v5 fixtures & RC4 round-trip carry-forward tolerances
  let lookdev_fixtures = @v5_lookdev.all_required_fixtures()
  let rc4_carry = @v5_lookdev.canonical_rc4_round_trip_carry_forward()

  // 9. `v5_webgpu_hw`: admit active device generation handle & classify STRICTLY from runtime_obs
  let gen_handle = @v5_webgpu_hw.DeviceGenerationHandle::new(
    frame.renderer_generation,
    1,
    @v5_webgpu_hw.RenderPipeline,
    1,
  )
  match
    @v5_webgpu_hw.admit_generation_handle(gen_handle, frame.renderer_generation) {
    Err(_) => return Err("v5_webgpu_hw_generation_refused")
    Ok(_) => ()
  }
  let hw_class_str = classify_observed_runtime_execution(
    backend_target,
    runtime_obs,
  )

  // 10. `SWB5-004`: coverage & sidedness draw-order planning
  let (opaque_draws, blend_draws) = match
    plan_coverage_draw_order(coverage_requests) {
    Err(_) => return Err("v5_render_coverage_plan_refused")
    Ok(pair) => pair
  }

  Ok({
    frame,
    backend_target,
    material_digest_sha256: compiled_material.material_digest_sha256,
    material_ubo_bytes: compiled_material.ubo_bytes.length(),
    abi_reflected_ok: true,
    fragment_unit_count: unit_summary.texture_count,
    upload_arena_bytes_used: upload_plan.total_arena_bytes_used,
    selected_light_count: light_list.selected.length(),
    environment_mode: env_binding.mode.as_str(),
    post_pass_count: post_plan.passes.length(),
    lookdev_fixture_count: lookdev_fixtures.length(),
    rc4_carry_forward_fixture: rc4_carry.criteria_version,
    hardware_evidence_class: hw_class_str,
    opaque_draw_count: opaque_draws.length(),
    blend_draw_count: blend_draws.length(),
  })
}
