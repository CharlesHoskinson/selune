///|
/// Capability probe admission (`SWB5-061`), canonical HDR linear post-graph
/// compiler (`design.md:108-119`), strict resource/order/encoding hazard
/// validator directly gated by `@v5_proofs.graph_admissible` and
/// `@v5_proofs.generation_equal` (`WD-SF-008`, `SWB5-061`..`SWB5-067`,
/// `SWB5-072`), `SPEC-R2-L01` unit 15 mutual exclusivity, active-plan atomic
/// swapper, and generation-compatible target pool lifecycle.

///|
fn is_finite_double(x : Double) -> Bool {
  x == x && x - x == 0.0
}

///|
fn int_array_contains(xs : Array[Int32], target : Int32) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn bloom_mip_dim(base : Int32, level : Int32) -> Int32 {
  let mut d = base
  for _i = 0; _i <= level; _i = _i + 1 {
    d = d / 2
    if d < 1 {
      d = 1
    }
  }
  d
}

///|
/// Default observed capability probe for a capable WebGPU HDR adapter (`rgba16float`).
pub fn default_webgpu_hdr_probe(
  sample_count~ : Int32 = 4,
  single_sample_depth_sampling~ : Bool = true,
  reduced_feature_profile~ : Bool = false,
  presentation_format~ : AttachmentFormat = Bgra8UnormSrgb,
) -> BackendCapabilityProbe {
  let counts = if sample_count > 1 { [1, sample_count] } else { [1] }
  {
    backend: WebGpu,
    hdr_probe: {
      format: Rgba16Float,
      pixel_type_half_float: true,
      texture_format_supported: true,
      color_renderable: true,
      blending_supported: true,
      linear_filtering_supported: true,
      msaa_resolve_supported: true,
      framebuffer_complete: true,
      supported_sample_counts: counts,
    },
    ldr_probe: {
      format: Rgba8Unorm,
      pixel_type_half_float: false,
      texture_format_supported: true,
      color_renderable: true,
      blending_supported: true,
      linear_filtering_supported: true,
      msaa_resolve_supported: true,
      framebuffer_complete: true,
      supported_sample_counts: counts,
    },
    single_sample_depth_sampling,
    depth_attachment_complete: true,
    max_pass_descriptor_textures: V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES,
    presentation_format,
    reduced_feature_profile,
    has_visible_checkpoint: true,
  }
}

///|
/// Default observed capability probe for a capable WebGL2 HDR context (`RGBA16F` + `HALF_FLOAT`).
pub fn default_webgl2_hdr_probe(
  sample_count~ : Int32 = 4,
  single_sample_depth_sampling~ : Bool = true,
  reduced_feature_profile~ : Bool = false,
  presentation_format~ : AttachmentFormat = Srgb8Alpha8,
) -> BackendCapabilityProbe {
  let counts = if sample_count > 1 { [1, sample_count] } else { [1] }
  {
    backend: WebGl2,
    hdr_probe: {
      format: Rgba16fHalfFloat,
      pixel_type_half_float: true,
      texture_format_supported: true,
      color_renderable: true,
      blending_supported: true,
      linear_filtering_supported: true,
      msaa_resolve_supported: true,
      framebuffer_complete: true,
      supported_sample_counts: counts,
    },
    ldr_probe: {
      format: Rgba8Unorm,
      pixel_type_half_float: false,
      texture_format_supported: true,
      color_renderable: true,
      blending_supported: true,
      linear_filtering_supported: true,
      msaa_resolve_supported: true,
      framebuffer_complete: true,
      supported_sample_counts: counts,
    },
    single_sample_depth_sampling,
    depth_attachment_complete: true,
    max_pass_descriptor_textures: V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES,
    presentation_format,
    reduced_feature_profile,
    has_visible_checkpoint: true,
  }
}

///|
/// Default observed capability probe for an optional `rg11b10ufloat` HDR fallback candidate.
pub fn default_rg11b10ufloat_probe(
  sample_count~ : Int32 = 4,
  renderable~ : Bool = true,
) -> FormatCapabilityProbe {
  let counts = if sample_count > 1 { [1, sample_count] } else { [1] }
  {
    format: Rg11b10Ufloat,
    pixel_type_half_float: false,
    texture_format_supported: renderable,
    color_renderable: renderable,
    blending_supported: renderable,
    linear_filtering_supported: renderable,
    msaa_resolve_supported: renderable,
    framebuffer_complete: renderable,
    supported_sample_counts: if renderable {
      counts
    } else {
      []
    },
  }
}

///|
/// WebGL2 profile without float/half-float color attachment renderability (`SWB5-061`).
pub fn default_webgl2_no_float_probe(
  ldr_supported~ : Bool = true,
) -> BackendCapabilityProbe {
  {
    backend: WebGl2,
    hdr_probe: {
      format: Rgba16fHalfFloat,
      pixel_type_half_float: true,
      texture_format_supported: true,
      color_renderable: false,
      blending_supported: false,
      linear_filtering_supported: true,
      msaa_resolve_supported: false,
      framebuffer_complete: false,
      supported_sample_counts: [1],
    },
    ldr_probe: {
      format: Rgba8Unorm,
      pixel_type_half_float: false,
      texture_format_supported: ldr_supported,
      color_renderable: ldr_supported,
      blending_supported: ldr_supported,
      linear_filtering_supported: ldr_supported,
      msaa_resolve_supported: ldr_supported,
      framebuffer_complete: ldr_supported,
      supported_sample_counts: if ldr_supported {
        [1, 4]
      } else {
        []
      },
    },
    single_sample_depth_sampling: ldr_supported,
    depth_attachment_complete: ldr_supported,
    max_pass_descriptor_textures: V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES,
    presentation_format: Srgb8Alpha8,
    reduced_feature_profile: false,
    has_visible_checkpoint: true,
  }
}

///|
/// Negative-control WebGL2 probe where `RGBA16F` texture creation succeeds
/// but framebuffer completeness fails (`SWB5-061`).
pub fn default_webgl2_incomplete_fbo_probe() -> BackendCapabilityProbe {
  {
    backend: WebGl2,
    hdr_probe: {
      format: Rgba16fHalfFloat,
      pixel_type_half_float: true,
      texture_format_supported: true,
      color_renderable: true,
      blending_supported: true,
      linear_filtering_supported: true,
      msaa_resolve_supported: true,
      framebuffer_complete: false,
      supported_sample_counts: [1, 4],
    },
    ldr_probe: {
      format: Rgba8Unorm,
      pixel_type_half_float: false,
      texture_format_supported: true,
      color_renderable: true,
      blending_supported: true,
      linear_filtering_supported: true,
      msaa_resolve_supported: true,
      framebuffer_complete: true,
      supported_sample_counts: [1, 4],
    },
    single_sample_depth_sampling: true,
    depth_attachment_complete: true,
    max_pass_descriptor_textures: V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES,
    presentation_format: Srgb8Alpha8,
    reduced_feature_profile: false,
    has_visible_checkpoint: true,
  }
}

///|
/// Probes whether the observed HDR capabilities can enter the primary linear HDR
/// path (`rgba16float` / `RGBA16F+HALF_FLOAT` or `rg11b10ufloat`) for the
/// requested sample count, returning `(admitted, reasons)`.
pub fn probe_hdr_admissible(
  probe : BackendCapabilityProbe,
  requested_sample_count : Int32,
) -> (Bool, Array[String]) {
  let reasons : Array[String] = []
  let hp = probe.hdr_probe
  if requested_sample_count < 1 {
    reasons.push("invalid_sample_count")
  }
  match probe.backend {
    WebGpu =>
      if hp.format != Rgba16Float && hp.format != Rg11b10Ufloat {
        reasons.push("webgpu_requires_rgba16float_or_rg11b10ufloat")
      }
    WebGl2 => {
      if hp.format != Rgba16fHalfFloat && hp.format != Rg11b10Ufloat {
        reasons.push("webgl2_requires_rgba16f_half_float_or_rg11b10ufloat")
      }
      if hp.format == Rgba16fHalfFloat && !hp.pixel_type_half_float {
        reasons.push("webgl2_missing_half_float_pixel_type")
      }
    }
  }
  if !hp.texture_format_supported {
    reasons.push("hdr_texture_format_unsupported")
  }
  if !hp.color_renderable {
    reasons.push("hdr_color_attachment_not_renderable")
  }
  if !hp.blending_supported {
    reasons.push("hdr_blending_unsupported")
  }
  if !hp.framebuffer_complete {
    reasons.push("hdr_framebuffer_incomplete")
  }
  if !probe.depth_attachment_complete {
    reasons.push("depth_attachment_incomplete")
  }
  if requested_sample_count > 1 && !hp.msaa_resolve_supported {
    reasons.push("hdr_msaa_resolve_unsupported")
  }
  if !int_array_contains(hp.supported_sample_counts, requested_sample_count) {
    reasons.push("hdr_sample_count_unsupported")
  }
  (reasons.length() == 0, reasons)
}

///|
/// Selects the strongest supported `TargetProfile` across the fallback chain
/// (`rgba16float`/`RGBA16F+HALF_FLOAT` -> optional `rg11b10ufloat` -> `LdrDegraded`
/// -> `StaticCheckpointPreserved`, `SWB5-061`).
pub fn select_target_profile_with_fallback(
  probe : BackendCapabilityProbe,
  rg11b10_probe : FormatCapabilityProbe?,
  requested_sample_count : Int32,
) -> Result[TargetProfile, PostGraphError] {
  if requested_sample_count < 1 {
    return Err(
      CapabilityMismatch(
        pass_id="target_selector",
        reason="requested_sample_count must be >= 1",
      ),
    )
  }
  let depth_format = match probe.backend {
    WebGpu => Depth32Float
    WebGl2 => DepthComponent24
  }
  if !probe.presentation_format.is_compatible_with_backend(probe.backend) {
    return Err(
      CapabilityMismatch(
        pass_id="target_selector",
        reason="presentation format incompatible with backend",
      ),
    )
  }
  let (hdr_ok, hdr_reasons) = probe_hdr_admissible(
    probe, requested_sample_count,
  )
  if hdr_ok {
    let kind = if probe.hdr_probe.format == Rg11b10Ufloat {
      HdrRg11b10UfloatFallback
    } else {
      match probe.backend {
        WebGpu => HdrWebGpuRgba16Float
        WebGl2 => HdrWebGl2Rgba16fHalfFloat
      }
    }
    return Ok({
      kind,
      backend: probe.backend,
      color_format: probe.hdr_probe.format,
      depth_format,
      presentation_format: probe.presentation_format,
      sample_count: requested_sample_count,
      hdr_enabled: true,
      msaa_enabled: requested_sample_count > 1,
      manual_bilinear_required: !probe.hdr_probe.linear_filtering_supported,
      degradation_reasons: [],
      disabled_hdr_effects: [],
      preserves_visible_checkpoint: false,
    })
  }
  // If MSAA was requested for primary HDR and only MSAA failed while 1x HDR holds:
  if requested_sample_count > 1 {
    let (hdr_1x_ok, _) = probe_hdr_admissible(probe, 1)
    if hdr_1x_ok {
      let kind = if probe.hdr_probe.format == Rg11b10Ufloat {
        HdrRg11b10UfloatFallback
      } else {
        match probe.backend {
          WebGpu => HdrWebGpuRgba16Float
          WebGl2 => HdrWebGl2Rgba16fHalfFloat
        }
      }
      let degraded = hdr_reasons.copy()
      degraded.push("msaa_downgraded_to_1x")
      return Ok({
        kind,
        backend: probe.backend,
        color_format: probe.hdr_probe.format,
        depth_format,
        presentation_format: probe.presentation_format,
        sample_count: 1,
        hdr_enabled: true,
        msaa_enabled: false,
        manual_bilinear_required: !probe.hdr_probe.linear_filtering_supported,
        degradation_reasons: degraded,
        disabled_hdr_effects: [],
        preserves_visible_checkpoint: false,
      })
    }
  }
  // Secondary HDR fallback: `rg11b10ufloat` when explicitly probed & renderable/complete.
  match rg11b10_probe {
    Some(rg_probe) => {
      let alt_backend_probe : BackendCapabilityProbe = {
        ..probe,
        hdr_probe: rg_probe,
      }
      let (rg_ok, _) = probe_hdr_admissible(
        alt_backend_probe, requested_sample_count,
      )
      if rg_probe.format == Rg11b10Ufloat && rg_ok {
        let reasons = hdr_reasons.copy()
        reasons.push("fallback_to_rg11b10ufloat_hdr")
        return Ok({
          kind: HdrRg11b10UfloatFallback,
          backend: probe.backend,
          color_format: Rg11b10Ufloat,
          depth_format,
          presentation_format: probe.presentation_format,
          sample_count: requested_sample_count,
          hdr_enabled: true,
          msaa_enabled: requested_sample_count > 1,
          manual_bilinear_required: !rg_probe.linear_filtering_supported,
          degradation_reasons: reasons,
          disabled_hdr_effects: [],
          preserves_visible_checkpoint: false,
        })
      }
      if rg_probe.format == Rg11b10Ufloat && requested_sample_count > 1 {
        let (rg_1x_ok, _) = probe_hdr_admissible(alt_backend_probe, 1)
        if rg_1x_ok {
          let reasons = hdr_reasons.copy()
          reasons.push("fallback_to_rg11b10ufloat_hdr_1x")
          return Ok({
            kind: HdrRg11b10UfloatFallback,
            backend: probe.backend,
            color_format: Rg11b10Ufloat,
            depth_format,
            presentation_format: probe.presentation_format,
            sample_count: 1,
            hdr_enabled: true,
            msaa_enabled: false,
            manual_bilinear_required: !rg_probe.linear_filtering_supported,
            degradation_reasons: reasons,
            disabled_hdr_effects: [],
            preserves_visible_checkpoint: false,
          })
        }
      }
    }
    None => ()
  }
  // Degrade to declared LDR profile if complete and usable.
  let lp = probe.ldr_probe
  let ldr_sample_count = if int_array_contains(
      lp.supported_sample_counts,
      requested_sample_count,
    ) &&
    (requested_sample_count == 1 || lp.msaa_resolve_supported) {
    requested_sample_count
  } else if int_array_contains(lp.supported_sample_counts, 1) {
    1
  } else {
    0
  }
  if lp.texture_format_supported &&
    lp.color_renderable &&
    lp.blending_supported &&
    lp.framebuffer_complete &&
    probe.depth_attachment_complete &&
    ldr_sample_count >= 1 {
    let reasons = hdr_reasons.copy()
    reasons.push("degraded_to_ldr_profile")
    return Ok({
      kind: LdrDegraded,
      backend: probe.backend,
      color_format: lp.format,
      depth_format,
      presentation_format: probe.presentation_format,
      sample_count: ldr_sample_count,
      hdr_enabled: false,
      msaa_enabled: ldr_sample_count > 1,
      manual_bilinear_required: !lp.linear_filtering_supported,
      degradation_reasons: reasons,
      disabled_hdr_effects: [LinearBloom],
      preserves_visible_checkpoint: false,
    })
  }
  // Preserve current visible checkpoint if no declared render path works.
  // No blank frame earns a fallback pass.
  if probe.has_visible_checkpoint {
    let reasons = hdr_reasons.copy()
    reasons.push("ldr_profile_unavailable")
    reasons.push("preserved_visible_checkpoint")
    return Ok({
      kind: StaticCheckpointPreserved,
      backend: probe.backend,
      color_format: lp.format,
      depth_format,
      presentation_format: probe.presentation_format,
      sample_count: 1,
      hdr_enabled: false,
      msaa_enabled: false,
      manual_bilinear_required: false,
      degradation_reasons: reasons,
      disabled_hdr_effects: [LinearBloom, Ssao, SdrAntiAliasing],
      preserves_visible_checkpoint: true,
    })
  }
  Err(
    NoAdmissibleTargetProfile(
      reason="no admissible HDR, LDR, or visible static checkpoint path; blank frame refused",
    ),
  )
}

///|
/// Selects the strongest supported `TargetProfile` from observed backend
/// capabilities (`SWB5-061`).
pub fn select_target_profile(
  probe : BackendCapabilityProbe,
  requested_sample_count : Int32,
) -> Result[TargetProfile, PostGraphError] {
  select_target_profile_with_fallback(probe, None, requested_sample_count)
}

///|
/// Computes explicit typed availability decisions (`Enabled`, `Degraded`,
/// `DisabledUnsupported`, `Omitted`) for every optional post effect (`Ssao`,
/// `LinearBloom`, `SdrAntiAliasing`) under `SWB5-067`.
pub fn plan_optional_passes(
  probe : BackendCapabilityProbe,
  profile : TargetProfile,
  req : PostPlanRequest,
) -> Array[OptionalPassDecision] {
  let decisions : Array[OptionalPassDecision] = []

  // 1. SSAO decision (single-sample replay on unit 15 in opaque variants only per SPEC-R2-L01).
  let ssao_decision : OptionalPassDecision = if !req.ssao_requested {
    {
      pass_kind: Ssao,
      requested: false,
      state: Omitted,
      reason_code: "not_requested",
      required_capabilities: [
        "single_sample_depth_sampling", "depth_attachment_complete",
      ],
      bound_handles: [],
    }
  } else if profile.kind == StaticCheckpointPreserved {
    {
      pass_kind: Ssao,
      requested: true,
      state: Degraded,
      reason_code: "static_checkpoint_fallback",
      required_capabilities: [
        "single_sample_depth_sampling", "depth_attachment_complete",
      ],
      bound_handles: [],
    }
  } else if probe.reduced_feature_profile {
    {
      pass_kind: Ssao,
      requested: true,
      state: Degraded,
      reason_code: "reduced_feature_profile",
      required_capabilities: [
        "single_sample_depth_sampling", "depth_attachment_complete",
      ],
      bound_handles: [],
    }
  } else if !probe.single_sample_depth_sampling {
    {
      pass_kind: Ssao,
      requested: true,
      state: DisabledUnsupported,
      reason_code: "missing_single_sample_depth_sampling",
      required_capabilities: [
        "single_sample_depth_sampling", "depth_attachment_complete",
      ],
      bound_handles: [],
    }
  } else if !probe.depth_attachment_complete {
    {
      pass_kind: Ssao,
      requested: true,
      state: DisabledUnsupported,
      reason_code: "depth_attachment_incomplete",
      required_capabilities: [
        "single_sample_depth_sampling", "depth_attachment_complete",
      ],
      bound_handles: [],
    }
  } else {
    {
      pass_kind: Ssao,
      requested: true,
      state: Enabled,
      reason_code: "admitted_single_sample_replay_unit15_opaque_only",
      required_capabilities: [
        "single_sample_depth_sampling", "depth_attachment_complete",
      ],
      bound_handles: [],
    }
  }
  decisions.push(ssao_decision)

  // 2. Linear HDR Bloom decision.
  let bloom_decision : OptionalPassDecision = if !req.bloom_profile.enabled {
    {
      pass_kind: LinearBloom,
      requested: false,
      state: Omitted,
      reason_code: "not_requested",
      required_capabilities: ["hdr_target_profile"],
      bound_handles: [],
    }
  } else if profile.kind == StaticCheckpointPreserved {
    {
      pass_kind: LinearBloom,
      requested: true,
      state: Degraded,
      reason_code: "static_checkpoint_fallback",
      required_capabilities: ["hdr_target_profile"],
      bound_handles: [],
    }
  } else if probe.reduced_feature_profile {
    {
      pass_kind: LinearBloom,
      requested: true,
      state: Degraded,
      reason_code: "reduced_feature_profile",
      required_capabilities: ["hdr_target_profile"],
      bound_handles: [],
    }
  } else if !profile.hdr_enabled {
    {
      pass_kind: LinearBloom,
      requested: true,
      state: DisabledUnsupported,
      reason_code: "hdr_unavailable_ldr_degraded",
      required_capabilities: ["hdr_target_profile"],
      bound_handles: [],
    }
  } else {
    {
      pass_kind: LinearBloom,
      requested: true,
      state: Enabled,
      reason_code: "admitted_scene_linear_hdr",
      required_capabilities: ["hdr_target_profile"],
      bound_handles: [],
    }
  }
  decisions.push(bloom_decision)

  // 3. Optional SDR Anti-Aliasing (FXAA / SMAA) decision.
  let aa_requested = req.sdr_aa_method != None
  let aa_decision : OptionalPassDecision = if !aa_requested {
    {
      pass_kind: SdrAntiAliasing,
      requested: false,
      state: Omitted,
      reason_code: "not_requested",
      required_capabilities: ["sdr_post_target"],
      bound_handles: [],
    }
  } else if profile.kind == StaticCheckpointPreserved {
    {
      pass_kind: SdrAntiAliasing,
      requested: true,
      state: Degraded,
      reason_code: "static_checkpoint_fallback",
      required_capabilities: ["sdr_post_target"],
      bound_handles: [],
    }
  } else if probe.reduced_feature_profile {
    {
      pass_kind: SdrAntiAliasing,
      requested: true,
      state: Degraded,
      reason_code: "reduced_feature_profile",
      required_capabilities: ["sdr_post_target"],
      bound_handles: [],
    }
  } else {
    let reason = match req.sdr_aa_method {
      Smaa => "admitted_sdr_smaa"
      Fxaa => "admitted_sdr_fxaa"
      None => "not_requested"
    }
    {
      pass_kind: SdrAntiAliasing,
      requested: true,
      state: Enabled,
      reason_code: reason,
      required_capabilities: ["sdr_post_target"],
      bound_handles: [],
    }
  }
  decisions.push(aa_decision)

  decisions
}

///|
fn find_optional_decision(
  decisions : Array[OptionalPassDecision],
  kind : OptionalPassKind,
) -> OptionalPassDecision? {
  for d in decisions {
    if d.pass_kind == kind {
      return Some(d)
    }
  }
  None
}

///|
fn find_handle(
  handles : Array[AttachmentHandle],
  handle_id : Int32,
) -> AttachmentHandle? {
  for h in handles {
    if h.handle_id == handle_id {
      return Some(h)
    }
  }
  None
}

///|
/// Validates `SPEC-R2-L01` fragment unit 15 mutual exclusivity: opaque/masked
/// passes bind only `SsaoOcclusion` (never `OpaqueSnapshot`) on unit 15, while
/// foreground transmissive/blended passes bind only `OpaqueSnapshot` (never
/// `SsaoOcclusion`) on unit 15.
pub fn resolve_unit15_roles(
  plan : PostPlan,
) -> Result[(Unit15Role, Unit15Role), PostGraphError] {
  let mut opaque_role = Unit15Unused
  let mut fg_role = Unit15Unused
  for p in plan.passes {
    match p.kind {
      OpaqueMaskedScene => {
        let mut reads_ssao = false
        let mut reads_snap = false
        for rid in p.reads {
          match find_handle(plan.handles, rid) {
            Some(h) =>
              match h.role {
                SsaoOcclusion => reads_ssao = true
                OpaqueSnapshot => reads_snap = true
                _ => ()
              }
            None => ()
          }
        }
        if reads_snap {
          return Err(
            Unit15BindingConflict(
              pass_id=p.pass_id,
              reason="SPEC-R2-L01 violation: opaque/masked pass cannot bind opaque_snapshot on unit 15",
            ),
          )
        }
        opaque_role = if reads_ssao { Unit15SsaoResult } else { Unit15Unused }
      }
      ForegroundTransmissiveTransparent => {
        let mut reads_ssao = false
        let mut reads_snap = false
        for rid in p.reads {
          match find_handle(plan.handles, rid) {
            Some(h) =>
              match h.role {
                SsaoOcclusion => reads_ssao = true
                OpaqueSnapshot => reads_snap = true
                _ => ()
              }
            None => ()
          }
        }
        if reads_ssao {
          return Err(
            Unit15BindingConflict(
              pass_id=p.pass_id,
              reason="SPEC-R2-L01 violation: transmissive/blended foreground pass cannot bind SSAO on unit 15 alongside opaque_snapshot",
            ),
          )
        }
        fg_role = if reads_snap { Unit15OpaqueSnapshot } else { Unit15Unused }
      }
      _ => ()
    }
  }
  Ok((opaque_role, fg_role))
}

///|
fn validate_bloom_config(bloom : BloomProfile) -> Result[Unit, PostGraphError] {
  if !bloom.enabled {
    return Ok(())
  }
  if !bloom.evaluated_pre_tonemap {
    return Err(
      BloomAfterToneMapHazard(
        pass_id="bloom_config",
        reason="bloom threshold must be evaluated in scene-linear HDR before tone mapping",
      ),
    )
  }
  if !is_finite_double(bloom.threshold_linear) || bloom.threshold_linear < 0.0 {
    return Err(
      BloomPyramidHazard(
        pass_id="bloom_config",
        reason="bloom threshold_linear must be finite and >= 0",
      ),
    )
  }
  if !is_finite_double(bloom.intensity) || bloom.intensity < 0.0 {
    return Err(
      BloomPyramidHazard(
        pass_id="bloom_config",
        reason="bloom intensity must be finite and >= 0",
      ),
    )
  }
  if bloom.mip_levels < 1 || bloom.mip_levels > V5_POSTFX_MAX_BLOOM_MIP_LEVELS {
    return Err(
      BloomPyramidHazard(
        pass_id="bloom_config",
        reason="bloom mip_levels must be in 1..<=8",
      ),
    )
  }
  if bloom.separable_axis_order != V5_POSTFX_SEPARABLE_AXIS_ORDER {
    return Err(
      BloomPyramidHazard(
        pass_id="bloom_config",
        reason="bloom separable_axis_order must match pinned horizontal_then_vertical",
      ),
    )
  }
  Ok(())
}

///|
fn validate_tonemap_config(tm : ToneMapProfile) -> Result[Unit, PostGraphError] {
  if tm.exposure_applications != 1 {
    return Err(DuplicateExposureHazard(applications=tm.exposure_applications))
  }
  if !is_finite_double(tm.exposure) || tm.exposure <= 0.0 {
    return Err(
      InvalidToneMapConfig(
        reason="exposure must be finite and strictly positive",
      ),
    )
  }
  if tm.working_space != V5_POSTFX_WORKING_COLOR_SPACE {
    return Err(
      InvalidToneMapConfig(
        reason="working_space must equal pinned linear-srgb-rec709",
      ),
    )
  }
  if tm.threejs_ref_commit != V5_POSTFX_THREEJS_REF_COMMIT {
    return Err(
      InvalidToneMapConfig(
        reason="threejs_ref_commit must match pinned reference commit",
      ),
    )
  }
  Ok(())
}

///|
/// Compiles and validates a canonical `PostPlan` adhering to `design.md:108-119`:
/// optional single-sample SSAO replay & occlusion -> opaque/masked MSAA ->
/// opaque color snapshot resolve -> transmissive/transparent foreground in
/// original MSAA color+depth -> final color resolve -> scene-linear bloom ->
/// tone mapping -> optional SDR AA -> single sRGB presentation.
pub fn compile_post_plan(
  probe : BackendCapabilityProbe,
  req : PostPlanRequest,
) -> Result[PostPlan, PostGraphError] {
  if req.width <= 0 || req.height <= 0 {
    return Err(InvalidDimensions(width=req.width, height=req.height))
  }
  if req.device_generation < 1 || req.target_generation < 1 {
    return Err(
      InvalidGeneration(
        device_generation=req.device_generation,
        target_generation=req.target_generation,
      ),
    )
  }
  match validate_tonemap_config(req.tone_map_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let profile = match select_target_profile(probe, req.requested_sample_count) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let raw_decisions = plan_optional_passes(probe, profile, req)
  let ssao_enabled = match find_optional_decision(raw_decisions, Ssao) {
    Some(d) => d.state == Enabled
    None => false
  }
  let bloom_enabled = match find_optional_decision(raw_decisions, LinearBloom) {
    Some(d) => d.state == Enabled
    None => false
  }
  let aa_enabled = match
    find_optional_decision(raw_decisions, SdrAntiAliasing) {
    Some(d) => d.state == Enabled
    None => false
  }
  let effective_bloom : BloomProfile = {
    enabled: bloom_enabled,
    threshold_linear: req.bloom_profile.threshold_linear,
    intensity: req.bloom_profile.intensity,
    mip_levels: req.bloom_profile.mip_levels,
    separable_axis_order: req.bloom_profile.separable_axis_order,
    evaluated_pre_tonemap: req.bloom_profile.evaluated_pre_tonemap,
    transparent_aware_composite: req.bloom_profile.transparent_aware_composite,
  }
  if bloom_enabled {
    match validate_bloom_config(effective_bloom) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  let output_encoding = OutputEncodingProfile::for_target_format(
    profile.presentation_format,
  )

  // Static checkpoint fallback emits zero scene/post render passes to avoid a blank frame.
  if profile.kind == StaticCheckpointPreserved {
    let plan : PostPlan = {
      schema_version: V5_POSTFX_SCHEMA_VERSION,
      backend: probe.backend,
      profile,
      width: req.width,
      height: req.height,
      device_generation: req.device_generation,
      target_generation: req.target_generation,
      handles: [],
      passes: [],
      optional_decisions: raw_decisions,
      bloom_profile: effective_bloom,
      tone_map_profile: req.tone_map_profile,
      output_encoding,
    }
    match validate_post_plan(plan, probe) {
      Ok(_) => return Ok(plan)
      Err(e) => return Err(e)
    }
  }

  let handles : Array[AttachmentHandle] = []
  let passes : Array[PostPassNode] = []
  let mut next_id = 1
  let alloc = fn(
    name : String,
    role : AttachmentRole,
    format : AttachmentFormat,
    color_domain : ColorDomain,
    sample_count : Int32,
    w : Int32,
    h : Int32,
    is_external_upstream : Bool,
  ) -> Int32 {
    let id = next_id
    next_id = next_id + 1
    handles.push({
      handle_id: id,
      name,
      role,
      format,
      color_domain,
      sample_count,
      width: w,
      height: h,
      device_generation: req.device_generation,
      target_generation: req.target_generation,
      lifecycle: Active,
      is_external_upstream,
    })
    id
  }

  let color_domain = if profile.hdr_enabled {
    SceneLinearHdr
  } else {
    DisplayLinearSrgb
  }
  let ibl_id = alloc(
    "ibl_environment",
    IblEnvironment,
    profile.color_format,
    color_domain,
    1,
    req.width,
    req.height,
    true,
  )
  let shadow_id = alloc(
    "shadow_depth_array",
    ShadowDepthArray,
    profile.depth_format,
    DepthLinear,
    1,
    req.width,
    req.height,
    true,
  )

  let mut ssao_depth_id = 0
  let mut ssao_normal_id = 0
  let mut ssao_occ_id = 0
  if ssao_enabled {
    ssao_depth_id = alloc(
      "ssao_replay_depth",
      SsaoReplayDepth,
      profile.depth_format,
      DepthLinear,
      1,
      req.width,
      req.height,
      false,
    )
    ssao_normal_id = alloc(
      "ssao_replay_view_normal",
      SsaoReplayViewNormal,
      Rgba16FloatViewNormal,
      ViewSpaceNormal,
      1,
      req.width,
      req.height,
      false,
    )
    ssao_occ_id = alloc(
      "ssao_occlusion",
      SsaoOcclusion,
      R8Unorm,
      ScalarOcclusion,
      1,
      req.width,
      req.height,
      false,
    )
    passes.push({
      pass_id: "ssao_input_replay",
      kind: SsaoInputReplay,
      reads: [],
      writes: [ssao_depth_id, ssao_normal_id],
      resolve_source: None,
      resolve_target: None,
      preserves_msaa_color: false,
      preserves_msaa_depth: false,
      depth_test_enabled: true,
      depth_write_enabled: true,
      alpha_blend_depth_write_disabled: false,
      uses_msaa_depth_blit: false,
      ssao_indirect_only: false,
      descriptor_texture_count: 0,
    })
    passes.push({
      pass_id: "ssao_occlusion",
      kind: SsaoOcclusion,
      reads: [ssao_depth_id, ssao_normal_id],
      writes: [ssao_occ_id],
      resolve_source: None,
      resolve_target: None,
      preserves_msaa_color: false,
      preserves_msaa_depth: false,
      depth_test_enabled: false,
      depth_write_enabled: false,
      alpha_blend_depth_write_disabled: false,
      uses_msaa_depth_blit: false,
      ssao_indirect_only: false,
      descriptor_texture_count: 2,
    })
  }

  let scene_color_id = alloc(
    "scene_color",
    SceneColor,
    profile.color_format,
    color_domain,
    profile.sample_count,
    req.width,
    req.height,
    false,
  )
  let scene_depth_id = alloc(
    "scene_depth",
    SceneDepth,
    profile.depth_format,
    DepthLinear,
    profile.sample_count,
    req.width,
    req.height,
    false,
  )
  let opaque_snapshot_id = alloc(
    "opaque_snapshot",
    OpaqueSnapshot,
    profile.color_format,
    color_domain,
    1,
    req.width,
    req.height,
    false,
  )
  let final_hdr_id = alloc(
    "final_resolved_color",
    FinalResolvedColor,
    profile.color_format,
    color_domain,
    1,
    req.width,
    req.height,
    false,
  )

  let opaque_reads : Array[Int32] = [ibl_id, shadow_id]
  if ssao_enabled {
    opaque_reads.push(ssao_occ_id)
  }
  passes.push({
    pass_id: "opaque_masked_scene",
    kind: OpaqueMaskedScene,
    reads: opaque_reads,
    writes: [scene_color_id, scene_depth_id],
    resolve_source: None,
    resolve_target: None,
    preserves_msaa_color: profile.msaa_enabled,
    preserves_msaa_depth: profile.msaa_enabled,
    depth_test_enabled: true,
    depth_write_enabled: true,
    alpha_blend_depth_write_disabled: false,
    uses_msaa_depth_blit: false,
    ssao_indirect_only: true,
    descriptor_texture_count: opaque_reads.length(),
  })

  passes.push({
    pass_id: "opaque_snapshot_resolve",
    kind: OpaqueSnapshotResolve,
    reads: [scene_color_id],
    writes: [opaque_snapshot_id],
    resolve_source: Some(scene_color_id),
    resolve_target: Some(opaque_snapshot_id),
    preserves_msaa_color: true,
    preserves_msaa_depth: true,
    depth_test_enabled: false,
    depth_write_enabled: false,
    alpha_blend_depth_write_disabled: false,
    uses_msaa_depth_blit: false,
    ssao_indirect_only: false,
    descriptor_texture_count: 1,
  })

  passes.push({
    pass_id: "foreground_transmissive_transparent",
    kind: ForegroundTransmissiveTransparent,
    reads: [opaque_snapshot_id, ibl_id, shadow_id],
    writes: [scene_color_id, scene_depth_id],
    resolve_source: None,
    resolve_target: None,
    preserves_msaa_color: true,
    preserves_msaa_depth: true,
    depth_test_enabled: true,
    depth_write_enabled: false,
    alpha_blend_depth_write_disabled: true,
    uses_msaa_depth_blit: false,
    ssao_indirect_only: false,
    descriptor_texture_count: 3,
  })

  passes.push({
    pass_id: "final_color_resolve",
    kind: FinalColorResolve,
    reads: [scene_color_id],
    writes: [final_hdr_id],
    resolve_source: Some(scene_color_id),
    resolve_target: Some(final_hdr_id),
    preserves_msaa_color: false,
    preserves_msaa_depth: false,
    depth_test_enabled: false,
    depth_write_enabled: false,
    alpha_blend_depth_write_disabled: false,
    uses_msaa_depth_blit: false,
    ssao_indirect_only: false,
    descriptor_texture_count: 1,
  })

  let mut tonemap_input_id = final_hdr_id
  let bloom_bound_handles : Array[Int32] = []
  if bloom_enabled {
    let down_ids : Array[Int32] = []
    let mut prev_id = final_hdr_id
    for lvl = 0; lvl < effective_bloom.mip_levels; lvl = lvl + 1 {
      let mw = bloom_mip_dim(req.width, lvl)
      let mh = bloom_mip_dim(req.height, lvl)
      let did = alloc(
        "bloom_down_" + lvl.to_string(),
        BloomDownsampleMip(lvl),
        profile.color_format,
        SceneLinearHdr,
        1,
        mw,
        mh,
        false,
      )
      down_ids.push(did)
      bloom_bound_handles.push(did)
      passes.push({
        pass_id: "bloom_downsample_" + lvl.to_string(),
        kind: LinearHdrBloomDownsample(lvl),
        reads: [prev_id],
        writes: [did],
        resolve_source: None,
        resolve_target: None,
        preserves_msaa_color: false,
        preserves_msaa_depth: false,
        depth_test_enabled: false,
        depth_write_enabled: false,
        alpha_blend_depth_write_disabled: false,
        uses_msaa_depth_blit: false,
        ssao_indirect_only: false,
        descriptor_texture_count: 1,
      })
      prev_id = did
    }
    let mut up_prev_id = down_ids[effective_bloom.mip_levels - 1]
    for step = effective_bloom.mip_levels - 1; step >= 0; step = step - 1 {
      let mw = bloom_mip_dim(req.width, step)
      let mh = bloom_mip_dim(req.height, step)
      let uid = alloc(
        "bloom_up_" + step.to_string(),
        BloomUpsampleMip(step),
        profile.color_format,
        SceneLinearHdr,
        1,
        mw,
        mh,
        false,
      )
      bloom_bound_handles.push(uid)
      let up_reads = if step == effective_bloom.mip_levels - 1 {
        [up_prev_id]
      } else {
        [up_prev_id, down_ids[step]]
      }
      passes.push({
        pass_id: "bloom_upsample_" + step.to_string(),
        kind: LinearHdrBloomUpsample(step),
        reads: up_reads,
        writes: [uid],
        resolve_source: None,
        resolve_target: None,
        preserves_msaa_color: false,
        preserves_msaa_depth: false,
        depth_test_enabled: false,
        depth_write_enabled: false,
        alpha_blend_depth_write_disabled: false,
        uses_msaa_depth_blit: false,
        ssao_indirect_only: false,
        descriptor_texture_count: up_reads.length(),
      })
      up_prev_id = uid
    }
    let bloom_comp_id = alloc(
      "bloom_composite",
      BloomComposite,
      profile.color_format,
      SceneLinearHdr,
      1,
      req.width,
      req.height,
      false,
    )
    bloom_bound_handles.push(bloom_comp_id)
    passes.push({
      pass_id: "bloom_composite",
      kind: LinearHdrBloomComposite,
      reads: [final_hdr_id, up_prev_id],
      writes: [bloom_comp_id],
      resolve_source: None,
      resolve_target: None,
      preserves_msaa_color: false,
      preserves_msaa_depth: false,
      depth_test_enabled: false,
      depth_write_enabled: false,
      alpha_blend_depth_write_disabled: false,
      uses_msaa_depth_blit: false,
      ssao_indirect_only: false,
      descriptor_texture_count: 2,
    })
    tonemap_input_id = bloom_comp_id
  }

  let tonemapped_id = alloc(
    "tone_mapped_sdr",
    ToneMappedSdr,
    Rgba8Unorm,
    DisplayLinearSrgb,
    1,
    req.width,
    req.height,
    false,
  )
  passes.push({
    pass_id: "tone_mapping",
    kind: ToneMapping,
    reads: [tonemap_input_id],
    writes: [tonemapped_id],
    resolve_source: None,
    resolve_target: None,
    preserves_msaa_color: false,
    preserves_msaa_depth: false,
    depth_test_enabled: false,
    depth_write_enabled: false,
    alpha_blend_depth_write_disabled: false,
    uses_msaa_depth_blit: false,
    ssao_indirect_only: false,
    descriptor_texture_count: 1,
  })

  let mut present_input_id = tonemapped_id
  let aa_bound_handles : Array[Int32] = []
  if aa_enabled {
    let aa_id = alloc(
      "sdr_anti_aliased",
      SdrAntiAliased,
      Rgba8Unorm,
      DisplayLinearSrgb,
      1,
      req.width,
      req.height,
      false,
    )
    aa_bound_handles.push(aa_id)
    passes.push({
      pass_id: "sdr_anti_aliasing",
      kind: OptionalSdrAntiAliasing,
      reads: [tonemapped_id],
      writes: [aa_id],
      resolve_source: None,
      resolve_target: None,
      preserves_msaa_color: false,
      preserves_msaa_depth: false,
      depth_test_enabled: false,
      depth_write_enabled: false,
      alpha_blend_depth_write_disabled: false,
      uses_msaa_depth_blit: false,
      ssao_indirect_only: false,
      descriptor_texture_count: 1,
    })
    present_input_id = aa_id
  }

  let present_id = alloc(
    "presentation_target",
    PresentationTarget,
    profile.presentation_format,
    DisplayEncodedSrgb,
    1,
    req.width,
    req.height,
    false,
  )
  passes.push({
    pass_id: "srgb_presentation",
    kind: SrgbPresentation,
    reads: [present_input_id],
    writes: [present_id],
    resolve_source: None,
    resolve_target: None,
    preserves_msaa_color: false,
    preserves_msaa_depth: false,
    depth_test_enabled: false,
    depth_write_enabled: false,
    alpha_blend_depth_write_disabled: false,
    uses_msaa_depth_blit: false,
    ssao_indirect_only: false,
    descriptor_texture_count: 1,
  })

  // Attach bound handle IDs to optional pass decisions for full traceability.
  let bound_decisions : Array[OptionalPassDecision] = []
  for d in raw_decisions {
    match d.pass_kind {
      Ssao =>
        bound_decisions.push({
          pass_kind: d.pass_kind,
          requested: d.requested,
          state: d.state,
          reason_code: d.reason_code,
          required_capabilities: d.required_capabilities,
          bound_handles: if ssao_enabled {
            [ssao_depth_id, ssao_normal_id, ssao_occ_id]
          } else {
            []
          },
        })
      LinearBloom =>
        bound_decisions.push({
          pass_kind: d.pass_kind,
          requested: d.requested,
          state: d.state,
          reason_code: d.reason_code,
          required_capabilities: d.required_capabilities,
          bound_handles: bloom_bound_handles,
        })
      SdrAntiAliasing =>
        bound_decisions.push({
          pass_kind: d.pass_kind,
          requested: d.requested,
          state: d.state,
          reason_code: d.reason_code,
          required_capabilities: d.required_capabilities,
          bound_handles: aa_bound_handles,
        })
    }
  }

  let plan : PostPlan = {
    schema_version: V5_POSTFX_SCHEMA_VERSION,
    backend: probe.backend,
    profile,
    width: req.width,
    height: req.height,
    device_generation: req.device_generation,
    target_generation: req.target_generation,
    handles,
    passes,
    optional_decisions: bound_decisions,
    bloom_profile: effective_bloom,
    tone_map_profile: req.tone_map_profile,
    output_encoding,
  }
  match validate_post_plan(plan, probe) {
    Ok(_) => Ok(plan)
    Err(e) => Err(e)
  }
}

///|
/// Detects cycles in the handle-mediated pass dependency graph using 3-color DFS.
fn detect_pass_cycle(plan : PostPlan) -> Array[String]? {
  let n = plan.passes.length()
  let adj : Array[Array[Int32]] = []
  for _i = 0; _i < n; _i = _i + 1 {
    adj.push([])
  }
  for r_idx = 0; r_idx < n; r_idx = r_idx + 1 {
    let reader = plan.passes[r_idx]
    for h_id in reader.reads {
      let handle_opt = find_handle(plan.handles, h_id)
      let is_scene_multistage = match handle_opt {
        Some(h) => h.role == SceneColor || h.role == SceneDepth
        None => false
      }
      for w_idx = 0; w_idx < n; w_idx = w_idx + 1 {
        if w_idx == r_idx {
          continue
        }
        let writer = plan.passes[w_idx]
        if int_array_contains(writer.writes, h_id) {
          if is_scene_multistage &&
            reader.kind == OpaqueSnapshotResolve &&
            writer.kind == ForegroundTransmissiveTransparent {
            continue
          }
          if !int_array_contains(adj[w_idx], r_idx) {
            adj[w_idx].push(r_idx)
          }
        }
      }
    }
  }
  let color : Array[Int32] = []
  let parent : Array[Int32] = []
  for _i = 0; _i < n; _i = _i + 1 {
    color.push(0)
    parent.push(-1)
  }
  let cycle_ids : Array[String] = []
  let mut found = false
  letrec dfs = (u : Int32) => {
    if found {
      return
    }
    color[u] = 1
    for v in adj[u] {
      if found {
        return
      }
      if color[v] == 1 {
        found = true
        cycle_ids.push(plan.passes[v].pass_id)
        let mut cur = u
        while cur != -1 && cur != v {
          cycle_ids.push(plan.passes[cur].pass_id)
          cur = parent[cur]
        }
        return
      } else if color[v] == 0 {
        parent[v] = u
        dfs(v)
      }
    }
    color[u] = 2
  }
  for i = 0; i < n; i = i + 1 {
    if color[i] == 0 && !found {
      dfs(i)
    }
  }
  if found {
    Some(cycle_ids)
  } else {
    None
  }
}

///|
/// Validates a `PostPlan` against observed capabilities and all `SWB5-061..067`,
/// `SWB5-072` invariants. Directly calls `@v5_proofs.generation_equal` and
/// `@v5_proofs.graph_admissible` as the authoritative admission gates (`WD-SF-008`)
/// without duplicating those predicates inline.
pub fn validate_post_plan(
  plan : PostPlan,
  probe : BackendCapabilityProbe,
) -> Result[PostGraphAdmissionSummary, PostGraphError] {
  if plan.width <= 0 || plan.height <= 0 {
    return Err(InvalidDimensions(width=plan.width, height=plan.height))
  }
  if plan.device_generation < 1 || plan.target_generation < 1 {
    return Err(
      InvalidGeneration(
        device_generation=plan.device_generation,
        target_generation=plan.target_generation,
      ),
    )
  }
  if plan.backend != probe.backend || plan.profile.backend != probe.backend {
    return Err(
      CapabilityMismatch(
        pass_id="plan_header",
        reason="plan backend disagrees with capability probe backend",
      ),
    )
  }

  // Static checkpoint fallback has no render passes and preserves visible checkpoint.
  if plan.profile.kind == StaticCheckpointPreserved {
    if !plan.profile.preserves_visible_checkpoint {
      return Err(
        NoAdmissibleTargetProfile(
          reason="static checkpoint profile must preserve visible checkpoint",
        ),
      )
    }
    if plan.passes.length() != 0 {
      return Err(
        CapabilityMismatch(
          pass_id="static_checkpoint",
          reason="static checkpoint fallback must not execute blank render passes",
        ),
      )
    }
    return Ok({
      capability_supported: true,
      all_reads_resolved: true,
      acyclic: true,
      no_read_write_feedback: true,
      distinct_write_attachments: true,
      opaque_resolved_before_foreground: true,
      foreground_preserves_msaa_depth: true,
      final_resolved_before_post: true,
      ssao_uses_single_sample_replay_only: true,
      bloom_pre_tonemap_linear: true,
      exposure_applied_once: true,
      srgb_encoded_once: true,
      optional_decisions_consistent: true,
      all_handles_current_generation: true,
      pass_count: 0,
      handle_count: plan.handles.length(),
    })
  }

  // Track the first specific diagnostic for any predicate governed by
  // `@v5_proofs.graph_admissible`, WITHOUT bypassing the proved kernel gate.
  let mut kernel_diag : PostGraphError? = None
  let record_kernel_diag = fn(err : PostGraphError) -> Unit {
    if kernel_diag is None {
      kernel_diag = Some(err)
    }
  }

  // 1. SWB5-061 capability support observation (fed to `@v5_proofs.graph_admissible`).
  let mut profile_supported = true
  if plan.profile.hdr_enabled {
    if !probe.hdr_probe.framebuffer_complete {
      profile_supported = false
      record_kernel_diag(
        IncompleteFramebufferRefused(
          backend=probe.backend,
          format=probe.hdr_probe.format,
        ),
      )
    } else {
      let (hdr_ok, reasons) = probe_hdr_admissible(
        probe,
        plan.profile.sample_count,
      )
      if !hdr_ok {
        profile_supported = false
        let msg = if reasons.length() > 0 {
          reasons[0]
        } else {
          "hdr_probe_failed"
        }
        record_kernel_diag(
          CapabilityMismatch(pass_id="hdr_profile", reason=msg),
        )
      }
    }
  } else if plan.profile.kind == LdrDegraded {
    if !probe.ldr_probe.framebuffer_complete {
      profile_supported = false
      record_kernel_diag(
        IncompleteFramebufferRefused(
          backend=probe.backend,
          format=probe.ldr_probe.format,
        ),
      )
    } else if !probe.ldr_probe.color_renderable ||
      !probe.ldr_probe.blending_supported {
      profile_supported = false
      record_kernel_diag(
        CapabilityMismatch(
          pass_id="ldr_profile",
          reason="ldr_color_attachment_or_blending_unsupported",
        ),
      )
    }
  }

  // 2. Handle uniqueness, lifecycle, dimensions, and proved generation gate (`@v5_proofs.generation_equal`).
  let seen_handles : Array[Int32] = []
  let mut effective_handle_target_gen = plan.target_generation
  for h in plan.handles {
    if int_array_contains(seen_handles, h.handle_id) {
      return Err(DuplicateHandleId(handle_id=h.handle_id))
    }
    seen_handles.push(h.handle_id)
    if h.lifecycle != Active {
      return Err(
        RetiredHandleRefused(pass_id="handle_table", handle_id=h.handle_id),
      )
    }
    // WD-SF-008: authoritative device_generation check exclusively via `@v5_proofs.generation_equal`.
    if !@v5_proofs.generation_equal(plan.device_generation, h.device_generation) {
      return Err(
        StaleGenerationRefused(
          expected_device_gen=plan.device_generation,
          actual_device_gen=h.device_generation,
          expected_target_gen=plan.target_generation,
          actual_target_gen=h.target_generation,
        ),
      )
    }
    // WD-SF-008: target_generation mismatch propagates into `@v5_proofs.graph_admissible`.
    if !@v5_proofs.generation_equal(plan.target_generation, h.target_generation) {
      effective_handle_target_gen = h.target_generation
      record_kernel_diag(
        StaleGenerationRefused(
          expected_device_gen=plan.device_generation,
          actual_device_gen=h.device_generation,
          expected_target_gen=plan.target_generation,
          actual_target_gen=h.target_generation,
        ),
      )
    }
    match h.role {
      BloomDownsampleMip(lvl) | BloomUpsampleMip(lvl) => {
        let ew = bloom_mip_dim(plan.width, lvl)
        let eh = bloom_mip_dim(plan.height, lvl)
        if h.width != ew || h.height != eh {
          return Err(
            DimensionMismatchRefused(
              handle_id=h.handle_id,
              expected_width=ew,
              expected_height=eh,
              actual_width=h.width,
              actual_height=h.height,
            ),
          )
        }
      }
      _ =>
        if h.width != plan.width || h.height != plan.height {
          return Err(
            DimensionMismatchRefused(
              handle_id=h.handle_id,
              expected_width=plan.width,
              expected_height=plan.height,
              actual_width=h.width,
              actual_height=h.height,
            ),
          )
        }
    }
  }

  // 3. Pass-level structural facts (feedback, distinct writes, unknown refs, descriptor budget, MSAA blit).
  let seen_pass_ids : Array[String] = []
  let written_unique_handles : Array[Int32] = []
  let mut has_rw_feedback = false
  let mut distinct_write_attachments = true
  let mut producers_compatible = true
  let mut ssao_single_sample_replay = true

  for pass in plan.passes {
    for prev_id in seen_pass_ids {
      if prev_id == pass.pass_id {
        return Err(DuplicatePassId(pass_id=pass.pass_id))
      }
    }
    seen_pass_ids.push(pass.pass_id)

    if pass.uses_msaa_depth_blit {
      let bad_id = if pass.reads.length() > 0 { pass.reads[0] } else { -1 }
      ssao_single_sample_replay = false
      producers_compatible = false
      record_kernel_diag(
        MsaaDepthBlitRefused(
          pass_id=pass.pass_id,
          handle_id=bad_id,
          reason="backend-native MSAA depth blit is strictly prohibited",
        ),
      )
    }

    for rid in pass.reads {
      if find_handle(plan.handles, rid) is None {
        return Err(UnknownHandleReference(pass_id=pass.pass_id, handle_id=rid))
      }
    }
    for wid in pass.writes {
      if find_handle(plan.handles, wid) is None {
        return Err(UnknownHandleReference(pass_id=pass.pass_id, handle_id=wid))
      }
    }
    match pass.resolve_source {
      Some(src) =>
        if find_handle(plan.handles, src) is None {
          return Err(
            UnknownHandleReference(pass_id=pass.pass_id, handle_id=src),
          )
        }
      None => ()
    }
    match pass.resolve_target {
      Some(tgt) =>
        if find_handle(plan.handles, tgt) is None {
          return Err(
            UnknownHandleReference(pass_id=pass.pass_id, handle_id=tgt),
          )
        }
      None => ()
    }

    // SWB5-063: Read/write attachment feedback observation (enforced by `@v5_proofs.graph_admissible`).
    for rid in pass.reads {
      if int_array_contains(pass.writes, rid) {
        has_rw_feedback = true
        record_kernel_diag(
          ReadWriteFeedbackHazard(pass_id=pass.pass_id, handle_id=rid),
        )
      }
    }
    match (pass.resolve_source, pass.resolve_target) {
      (Some(s), Some(t)) =>
        if s == t {
          has_rw_feedback = true
          record_kernel_diag(
            ReadWriteFeedbackHazard(pass_id=pass.pass_id, handle_id=s),
          )
        }
      _ => ()
    }

    // Distinct write attachments observation (enforced by `@v5_proofs.graph_admissible`).
    let local_writes : Array[Int32] = []
    for wid in pass.writes {
      if int_array_contains(local_writes, wid) {
        distinct_write_attachments = false
        record_kernel_diag(
          PingPongAliasHazard(pass_id=pass.pass_id, handle_id=wid),
        )
      }
      local_writes.push(wid)
      match find_handle(plan.handles, wid) {
        Some(h) => {
          let shared_scene_target = (
              h.role == SceneColor || h.role == SceneDepth
            ) &&
            (
              pass.kind == OpaqueMaskedScene ||
              pass.kind == ForegroundTransmissiveTransparent
            )
          if !shared_scene_target {
            if int_array_contains(written_unique_handles, wid) {
              distinct_write_attachments = false
              record_kernel_diag(
                PingPongAliasHazard(pass_id=pass.pass_id, handle_id=wid),
              )
            }
            written_unique_handles.push(wid)
          }
        }
        None => ()
      }
    }

    // design.md:84: SSAO and post passes stay within descriptor limit of 4 textures.
    let is_ssao_or_post = pass.kind == SsaoInputReplay ||
      pass.kind == SsaoOcclusion ||
      pass.kind.is_post_sampling_stage()
    if is_ssao_or_post {
      let limit = if probe.max_pass_descriptor_textures <
        V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES {
        probe.max_pass_descriptor_textures
      } else {
        V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES
      }
      let effective_count = if pass.descriptor_texture_count >
        pass.reads.length() {
        pass.descriptor_texture_count
      } else {
        pass.reads.length()
      }
      if effective_count > limit {
        return Err(
          PassDescriptorTextureBudgetExceeded(
            pass_id=pass.pass_id,
            count=effective_count,
            limit~,
          ),
        )
      }
    }
  }

  // 4. SWB5-063: Cycle observation (enforced by `@v5_proofs.graph_admissible`).
  let acyclic = match detect_pass_cycle(plan) {
    Some(cycle_ids) => {
      record_kernel_diag(CyclicDependency(pass_ids=cycle_ids))
      false
    }
    None => true
  }

  // 5. SWB5-063: Unresolved read / completed producer observation (enforced by `@v5_proofs.graph_admissible`).
  let produced : Array[Int32] = []
  for h in plan.handles {
    if h.is_external_upstream {
      produced.push(h.handle_id)
    }
  }
  for pass in plan.passes {
    for rid in pass.reads {
      if !int_array_contains(produced, rid) {
        producers_compatible = false
        record_kernel_diag(UnresolvedRead(pass_id=pass.pass_id, handle_id=rid))
      }
    }
    match pass.resolve_source {
      Some(src) =>
        if !int_array_contains(produced, src) {
          producers_compatible = false
          record_kernel_diag(
            UnresolvedRead(pass_id=pass.pass_id, handle_id=src),
          )
        }
      None => ()
    }
    for wid in pass.writes {
      if !int_array_contains(produced, wid) {
        produced.push(wid)
      }
    }
    match pass.resolve_target {
      Some(tgt) => if !int_array_contains(produced, tgt) { produced.push(tgt) }
      None => ()
    }
  }

  // 6. Locate stage indices & collect MSAA resolve / SSAO single-sample facts.
  let mut idx_ssao_replay = -1
  let mut idx_ssao_occ = -1
  let mut idx_opaque = -1
  let mut idx_opaque_snap = -1
  let mut idx_foreground = -1
  let mut idx_final_resolve = -1
  let mut idx_tonemap = -1
  let mut idx_sdr_aa = -1
  let mut idx_present = -1
  let mut first_post_idx = -1
  let bloom_indices : Array[Int32] = []

  for i = 0; i < plan.passes.length(); i = i + 1 {
    let p = plan.passes[i]
    if p.kind.is_post_sampling_stage() && first_post_idx < 0 {
      first_post_idx = i
    }
    match p.kind {
      SsaoInputReplay => idx_ssao_replay = i
      SsaoOcclusion => idx_ssao_occ = i
      OpaqueMaskedScene => idx_opaque = i
      OpaqueSnapshotResolve => idx_opaque_snap = i
      ForegroundTransmissiveTransparent => idx_foreground = i
      FinalColorResolve => idx_final_resolve = i
      LinearHdrBloomDownsample(_)
      | LinearHdrBloomUpsample(_)
      | LinearHdrBloomComposite => bloom_indices.push(i)
      ToneMapping => idx_tonemap = i
      OptionalSdrAntiAliasing => idx_sdr_aa = i
      SrgbPresentation => idx_present = i
      SkinAndStage | ShadowDepth => ()
    }
  }

  let mut has_final_resolve = false
  let mut keeps_msaa_depth = false
  let mut snap_target_id = -1

  if idx_opaque >= 0 &&
    idx_opaque_snap >= 0 &&
    idx_foreground >= 0 &&
    idx_final_resolve >= 0 &&
    idx_tonemap >= 0 &&
    idx_present >= 0 {
    if idx_final_resolve < idx_foreground {
      record_kernel_diag(
        EarlyResolveHazard(
          pass_id=plan.passes[idx_final_resolve].pass_id,
          reason="final color resolve executed before transmissive/transparent foreground pass",
        ),
      )
    }
    let opaque_pass = plan.passes[idx_opaque]
    let snap_pass = plan.passes[idx_opaque_snap]
    let fg_pass = plan.passes[idx_foreground]
    let final_pass = plan.passes[idx_final_resolve]

    let mut opaque_color_id = -1
    let mut opaque_depth_id = -1
    for wid in opaque_pass.writes {
      match find_handle(plan.handles, wid) {
        Some(h) =>
          match h.role {
            SceneColor => opaque_color_id = wid
            SceneDepth => opaque_depth_id = wid
            _ => ()
          }
        None => ()
      }
    }

    let snap_target_ok = match snap_pass.resolve_target {
      Some(tid) =>
        match find_handle(plan.handles, tid) {
          Some(h) =>
            if h.role == OpaqueSnapshot && h.sample_count == 1 {
              snap_target_id = tid
              true
            } else {
              record_kernel_diag(
                EarlyResolveHazard(
                  pass_id=snap_pass.pass_id,
                  reason="opaque snapshot resolve target must be distinct single-sample OpaqueSnapshot",
                ),
              )
              false
            }
          None => false
        }
      None => {
        record_kernel_diag(
          EarlyResolveHazard(
            pass_id=snap_pass.pass_id,
            reason="opaque snapshot resolve must declare resolve_target",
          ),
        )
        false
      }
    }

    let fg_depth_ok = opaque_color_id >= 0 &&
      opaque_depth_id >= 0 &&
      snap_pass.preserves_msaa_color &&
      snap_pass.preserves_msaa_depth &&
      int_array_contains(fg_pass.writes, opaque_color_id) &&
      int_array_contains(fg_pass.writes, opaque_depth_id) &&
      fg_pass.preserves_msaa_depth &&
      fg_pass.depth_test_enabled &&
      fg_pass.alpha_blend_depth_write_disabled
    if !fg_depth_ok {
      record_kernel_diag(
        ForegroundMsaaDepthLost(
          pass_id=fg_pass.pass_id,
          reason="foreground pass must retain original MSAA color+depth, keep depth test, and disable alpha-blend depth writes",
        ),
      )
    }
    if !snap_target_ok || !int_array_contains(fg_pass.reads, snap_target_id) {
      producers_compatible = false
      record_kernel_diag(
        EarlyResolveHazard(
          pass_id=fg_pass.pass_id,
          reason="transmissive foreground pass must sample resolved OpaqueSnapshot",
        ),
      )
    }
    keeps_msaa_depth = fg_depth_ok

    let final_target_ok = match final_pass.resolve_target {
      Some(tid) =>
        match find_handle(plan.handles, tid) {
          Some(h) =>
            if h.role == FinalResolvedColor &&
              h.sample_count == 1 &&
              tid != snap_target_id {
              true
            } else {
              record_kernel_diag(
                EarlyResolveHazard(
                  pass_id=final_pass.pass_id,
                  reason="final resolve target must be single-sample FinalResolvedColor distinct from OpaqueSnapshot",
                ),
              )
              false
            }
          None => false
        }
      None => {
        record_kernel_diag(
          EarlyResolveHazard(
            pass_id=final_pass.pass_id,
            reason="final color resolve must declare resolve_target",
          ),
        )
        false
      }
    }
    has_final_resolve = final_target_ok && idx_final_resolve > idx_foreground

    // Post-sampling passes must never sample unresolved MSAA or pre-foreground OpaqueSnapshot.
    for i = 0; i < plan.passes.length(); i = i + 1 {
      let p = plan.passes[i]
      if p.kind.is_post_sampling_stage() {
        if i <= idx_final_resolve {
          has_final_resolve = false
          record_kernel_diag(
            EarlyResolveHazard(
              pass_id=p.pass_id,
              reason="post pass executed before final color resolve",
            ),
          )
        }
        for rid in p.reads {
          match find_handle(plan.handles, rid) {
            Some(h) => {
              if h.sample_count > 1 {
                producers_compatible = false
                has_final_resolve = false
                record_kernel_diag(
                  UnresolvedMsaaPostRead(pass_id=p.pass_id, handle_id=rid),
                )
              }
              if h.role == OpaqueSnapshot || rid == snap_target_id {
                producers_compatible = false
                has_final_resolve = false
                record_kernel_diag(
                  EarlyResolveHazard(
                    pass_id=p.pass_id,
                    reason="post pass sampled pre-foreground OpaqueSnapshot instead of FinalResolvedColor",
                  ),
                )
              }
            }
            None => ()
          }
        }
      }
    }
  } else {
    record_kernel_diag(
      PassOrderViolation(
        pass_id="post_graph",
        expected_after="core_pipeline",
        reason="graph missing one or more required core stages (opaque, snapshot resolve, foreground, final resolve, tone mapping, srgb presentation)",
      ),
    )
  }

  // 7. SSAO single-sample replay observation (enforced by `@v5_proofs.graph_admissible`).
  let ssao_present = idx_ssao_replay >= 0 || idx_ssao_occ >= 0
  if ssao_present {
    if idx_ssao_replay < 0 ||
      idx_ssao_occ < 0 ||
      !(idx_ssao_replay < idx_ssao_occ) {
      ssao_single_sample_replay = false
      record_kernel_diag(
        InvalidSsaoSource(
          pass_id="ssao",
          handle_id=-1,
          reason="SSAO requires SsaoInputReplay strictly before SsaoOcclusion",
        ),
      )
    } else {
      let replay_pass = plan.passes[idx_ssao_replay]
      let occ_pass = plan.passes[idx_ssao_occ]
      for rid in replay_pass.reads {
        match find_handle(plan.handles, rid) {
          Some(h) =>
            if h.sample_count > 1 || h.role == SceneDepth {
              ssao_single_sample_replay = false
              record_kernel_diag(
                MsaaDepthBlitRefused(
                  pass_id=replay_pass.pass_id,
                  handle_id=rid,
                  reason="SSAO replay cannot read or blit SceneDepth / MSAA attachment",
                ),
              )
            }
          None => ()
        }
      }
      let mut wrote_ssao_depth = false
      let mut wrote_ssao_normal = false
      for wid in replay_pass.writes {
        match find_handle(plan.handles, wid) {
          Some(h) => {
            if h.sample_count != 1 {
              ssao_single_sample_replay = false
              record_kernel_diag(
                MsaaDepthBlitRefused(
                  pass_id=replay_pass.pass_id,
                  handle_id=wid,
                  reason="SSAO replay outputs must be single-sample",
                ),
              )
            }
            match h.role {
              SsaoReplayDepth => wrote_ssao_depth = true
              SsaoReplayViewNormal => wrote_ssao_normal = true
              _ => ()
            }
          }
          None => ()
        }
      }
      if !wrote_ssao_depth || !wrote_ssao_normal {
        ssao_single_sample_replay = false
        record_kernel_diag(
          InvalidSsaoSource(
            pass_id=replay_pass.pass_id,
            handle_id=-1,
            reason="SSAO replay must write both single-sample SsaoReplayDepth and SsaoReplayViewNormal",
          ),
        )
      }
      let mut read_ssao_depth = false
      let mut read_ssao_normal = false
      for rid in occ_pass.reads {
        match find_handle(plan.handles, rid) {
          Some(h) => {
            if h.sample_count > 1 || h.role == SceneDepth {
              ssao_single_sample_replay = false
              record_kernel_diag(
                MsaaDepthBlitRefused(
                  pass_id=occ_pass.pass_id,
                  handle_id=rid,
                  reason="SSAO occlusion cannot sample opaque MSAA depth attachment",
                ),
              )
            }
            match h.role {
              SsaoReplayDepth => read_ssao_depth = true
              SsaoReplayViewNormal => read_ssao_normal = true
              _ => {
                ssao_single_sample_replay = false
                record_kernel_diag(
                  InvalidSsaoSource(
                    pass_id=occ_pass.pass_id,
                    handle_id=rid,
                    reason="SSAO occlusion read handle is not single-sample replay depth/normal",
                  ),
                )
              }
            }
          }
          None => ()
        }
      }
      if !read_ssao_depth || !read_ssao_normal {
        ssao_single_sample_replay = false
        record_kernel_diag(
          InvalidSsaoSource(
            pass_id=occ_pass.pass_id,
            handle_id=-1,
            reason="SSAO occlusion requires both single-sample replay depth and view-normal inputs",
          ),
        )
      }
      if idx_opaque >= 0 {
        let opaque_pass = plan.passes[idx_opaque]
        for rid in opaque_pass.reads {
          match find_handle(plan.handles, rid) {
            Some(h) =>
              if h.role == SsaoOcclusion && !opaque_pass.ssao_indirect_only {
                ssao_single_sample_replay = false
                record_kernel_diag(
                  InvalidSsaoSource(
                    pass_id=opaque_pass.pass_id,
                    handle_id=rid,
                    reason="opaque shader must apply SSAO exclusively to its indirect term",
                  ),
                )
              }
            None => ()
          }
        }
      }
    }
  }

  // 8. WD-SF-008: Authoritative L2 dual-prelude proved kernel admission gate!
  let kernel_admitted = @v5_proofs.graph_admissible(
    profile_supported,
    plan.target_generation,
    effective_handle_target_gen,
    plan.profile.msaa_enabled,
    has_final_resolve,
    keeps_msaa_depth,
    ssao_present,
    ssao_single_sample_replay,
    idx_opaque,
    idx_opaque_snap,
    idx_foreground,
    idx_final_resolve,
    first_post_idx,
    producers_compatible,
    acyclic,
    distinct_write_attachments,
    has_rw_feedback,
  )
  if !kernel_admitted {
    match kernel_diag {
      Some(err) => return Err(err)
      None =>
        return Err(
          PassOrderViolation(
            pass_id="v5_proofs::graph_admissible",
            expected_after="kernel_admission_gate",
            reason="v5_proofs::graph_admissible rejected post graph",
          ),
        )
    }
  }

  // 9. SPEC-R2-L01 unit 15 mutual exclusivity check.
  match resolve_unit15_roles(plan) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // 10. SWB5-064: Linear HDR Bloom invariants.
  if bloom_indices.length() > 0 {
    if !plan.bloom_profile.enabled {
      return Err(
        OptionalPassDecisionMismatch(
          pass_kind=LinearBloom,
          reason="bloom passes present while bloom_profile.enabled is false",
        ),
      )
    }
    match validate_bloom_config(plan.bloom_profile) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    if !plan.profile.hdr_enabled {
      return Err(
        CapabilityMismatch(
          pass_id="bloom",
          reason="linear HDR bloom cannot run on non-HDR degraded target profile",
        ),
      )
    }
    let mut last_down = -1
    let mut first_up = -1
    let mut comp_idx = -1
    for bi in bloom_indices {
      let bp = plan.passes[bi]
      if bi > idx_tonemap {
        return Err(
          BloomAfterToneMapHazard(
            pass_id=bp.pass_id,
            reason="bloom pass ordered after tone mapping",
          ),
        )
      }
      for rid in bp.reads {
        match find_handle(plan.handles, rid) {
          Some(h) =>
            if h.color_domain != SceneLinearHdr {
              return Err(
                BloomAfterToneMapHazard(
                  pass_id=bp.pass_id,
                  reason="bloom pass must sample scene-linear HDR domain before tone mapping",
                ),
              )
            }
          None => ()
        }
      }
      match bp.kind {
        LinearHdrBloomDownsample(_) => last_down = bi
        LinearHdrBloomUpsample(_) => if first_up < 0 { first_up = bi }
        LinearHdrBloomComposite => comp_idx = bi
        _ => ()
      }
    }
    if last_down >= 0 && first_up >= 0 && !(last_down < first_up) {
      return Err(
        BloomPyramidHazard(
          pass_id="bloom_pyramid",
          reason="bloom downsample levels must complete before upsample levels",
        ),
      )
    }
    if comp_idx >= 0 && first_up >= 0 && !(first_up < comp_idx) {
      return Err(
        BloomPyramidHazard(
          pass_id="bloom_composite",
          reason="bloom composite must follow upsample pyramid",
        ),
      )
    }
  } else if plan.bloom_profile.enabled &&
    !plan.bloom_profile.evaluated_pre_tonemap {
    return Err(
      BloomAfterToneMapHazard(
        pass_id="bloom_config",
        reason="bloom threshold configured after tone mapping",
      ),
    )
  }

  // 11. SWB5-065: Tone mapping profile invariants.
  match validate_tonemap_config(plan.tone_map_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  // 12. SWB5-067: Optional SDR AA ordering.
  if idx_sdr_aa >= 0 {
    if !(idx_tonemap < idx_sdr_aa && idx_sdr_aa < idx_present) {
      return Err(
        PassOrderViolation(
          pass_id=plan.passes[idx_sdr_aa].pass_id,
          expected_after=plan.passes[idx_tonemap].pass_id,
          reason="optional SDR AA must execute after tone mapping and before sRGB presentation",
        ),
      )
    }
  }

  // 13. SWB5-066: Single sRGB presentation output encoding.
  if idx_present != plan.passes.length() - 1 {
    return Err(
      PassOrderViolation(
        pass_id=plan.passes[idx_present].pass_id,
        expected_after="all_post_passes",
        reason="sRGB presentation must be the final pass in the graph",
      ),
    )
  }
  let present_pass = plan.passes[idx_present]
  if present_pass.writes.length() != 1 {
    return Err(
      MissingSrgbEncodingHazard(
        target_format=plan.output_encoding.target_format,
      ),
    )
  }
  let present_target_fmt = match
    find_handle(plan.handles, present_pass.writes[0]) {
    Some(h) => h.format
    None => plan.output_encoding.target_format
  }
  let hw_srgb = if present_target_fmt.is_srgb_encoded() { 1 } else { 0 }
  let sw_srgb = if plan.output_encoding.shader_encodes_srgb { 1 } else { 0 }
  let actual_srgb_encodes = hw_srgb + sw_srgb
  if actual_srgb_encodes > 1 || plan.output_encoding.srgb_encode_count > 1 {
    return Err(DoubleSrgbEncodingHazard(target_format=present_target_fmt))
  }
  if actual_srgb_encodes == 0 || plan.output_encoding.srgb_encode_count == 0 {
    return Err(MissingSrgbEncodingHazard(target_format=present_target_fmt))
  }

  // 14. SWB5-067: Optional pass decision consistency and disabled-dependency guard.
  let ssao_dec = match find_optional_decision(plan.optional_decisions, Ssao) {
    Some(d) => d
    None =>
      return Err(
        OptionalPassDecisionMismatch(
          pass_kind=Ssao,
          reason="missing explicit OptionalPassDecision for SSAO",
        ),
      )
  }
  if ssao_dec.reason_code == "" {
    return Err(
      OptionalPassDecisionMismatch(
        pass_kind=Ssao,
        reason="SSAO decision requires a non-empty reason_code",
      ),
    )
  }
  if ssao_dec.state == Enabled {
    if !probe.single_sample_depth_sampling || !probe.depth_attachment_complete {
      return Err(
        DisabledOptionalPassSampled(
          pass_id="ssao_occlusion",
          pass_kind=Ssao,
          handle_id=-1,
        ),
      )
    }
    if idx_ssao_replay < 0 || idx_ssao_occ < 0 {
      return Err(
        OptionalPassDecisionMismatch(
          pass_kind=Ssao,
          reason="SSAO marked Enabled but replay/occlusion passes absent from graph",
        ),
      )
    }
  } else {
    if idx_ssao_replay >= 0 || idx_ssao_occ >= 0 {
      return Err(
        OptionalPassDecisionMismatch(
          pass_kind=Ssao,
          reason="SSAO marked inactive but SSAO passes present in graph",
        ),
      )
    }
    for pass in plan.passes {
      for rid in pass.reads {
        match find_handle(plan.handles, rid) {
          Some(h) =>
            if h.role == SsaoOcclusion ||
              h.role == SsaoReplayDepth ||
              h.role == SsaoReplayViewNormal {
              return Err(
                DisabledOptionalPassSampled(
                  pass_id=pass.pass_id,
                  pass_kind=Ssao,
                  handle_id=rid,
                ),
              )
            }
          None => ()
        }
      }
    }
  }

  let aa_dec = match
    find_optional_decision(plan.optional_decisions, SdrAntiAliasing) {
    Some(d) => d
    None =>
      return Err(
        OptionalPassDecisionMismatch(
          pass_kind=SdrAntiAliasing,
          reason="missing explicit OptionalPassDecision for SDR anti-aliasing",
        ),
      )
  }
  if aa_dec.reason_code == "" {
    return Err(
      OptionalPassDecisionMismatch(
        pass_kind=SdrAntiAliasing,
        reason="SDR AA decision requires a non-empty reason_code",
      ),
    )
  }
  if aa_dec.state == Enabled && idx_sdr_aa < 0 {
    return Err(
      OptionalPassDecisionMismatch(
        pass_kind=SdrAntiAliasing,
        reason="disabled SDR AA presented as Enabled while absent from graph",
      ),
    )
  }
  if aa_dec.state != Enabled && idx_sdr_aa >= 0 {
    return Err(
      OptionalPassDecisionMismatch(
        pass_kind=SdrAntiAliasing,
        reason="SDR AA marked inactive while pass present in graph",
      ),
    )
  }

  let bloom_dec = match
    find_optional_decision(plan.optional_decisions, LinearBloom) {
    Some(d) => d
    None =>
      return Err(
        OptionalPassDecisionMismatch(
          pass_kind=LinearBloom,
          reason="missing explicit OptionalPassDecision for linear HDR bloom",
        ),
      )
  }
  if bloom_dec.reason_code == "" {
    return Err(
      OptionalPassDecisionMismatch(
        pass_kind=LinearBloom,
        reason="bloom decision requires a non-empty reason_code",
      ),
    )
  }
  if bloom_dec.state == Enabled && bloom_indices.length() == 0 {
    return Err(
      OptionalPassDecisionMismatch(
        pass_kind=LinearBloom,
        reason="bloom marked Enabled while bloom passes absent from graph",
      ),
    )
  }
  if bloom_dec.state != Enabled && bloom_indices.length() > 0 {
    return Err(
      OptionalPassDecisionMismatch(
        pass_kind=LinearBloom,
        reason="bloom marked inactive while bloom passes present in graph",
      ),
    )
  }

  Ok({
    capability_supported: true,
    all_reads_resolved: true,
    acyclic: true,
    no_read_write_feedback: true,
    distinct_write_attachments: true,
    opaque_resolved_before_foreground: true,
    foreground_preserves_msaa_depth: true,
    final_resolved_before_post: true,
    ssao_uses_single_sample_replay_only: true,
    bloom_pre_tonemap_linear: true,
    exposure_applied_once: true,
    srgb_encoded_once: true,
    optional_decisions_consistent: true,
    all_handles_current_generation: true,
    pass_count: plan.passes.length(),
    handle_count: plan.handles.length(),
  })
}

///|
/// Submits a candidate `PostPlan` to the controller (`SWB5-063`). Invalid plans
/// return a typed refusal error and leave `self.active_plan` unchanged.
pub fn PostGraphController::submit_plan(
  self : PostGraphController,
  candidate : PostPlan,
  probe : BackendCapabilityProbe,
) -> Result[PostGraphAdmissionSummary, PostGraphError] {
  match validate_post_plan(candidate, probe) {
    Err(e) => Err(e)
    Ok(summary) => {
      self.active_plan = Some(candidate)
      Ok(summary)
    }
  }
}

///|
/// Atomically validates `candidate` via `validate_post_plan` (`@v5_proofs.graph_admissible`)
/// and initializes or transitions the target pool (`@v5_proofs.generation_equal`).
/// On any refusal, both `active_plan` and `active_pool` remain unchanged (`SWB5-063`, `SWB5-072`).
pub fn PostGraphController::activate_with_pool(
  self : PostGraphController,
  candidate : PostPlan,
  probe : BackendCapabilityProbe,
) -> Result[(PostGraphAdmissionSummary, TargetPoolState), PostGraphError] {
  let summary = match validate_post_plan(candidate, probe) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let next_pool = match self.active_pool {
    None =>
      match TargetPoolState::from_plan(candidate) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
    Some(existing) =>
      match
        existing.publish_target_set(
          candidate.handles,
          candidate.width,
          candidate.height,
          candidate.device_generation,
          candidate.target_generation,
          candidate.profile,
        ) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
  }
  match next_pool.validate_plan_handles(candidate) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  self.active_plan = Some(candidate)
  self.active_pool = Some(next_pool)
  Ok((summary, next_pool))
}

///|
fn check_required_pool_roles(
  handles : Array[AttachmentHandle],
  profile : TargetProfile,
) -> Result[Unit, PostGraphError] {
  if profile.kind == StaticCheckpointPreserved {
    return Ok(())
  }
  let mut has_scene_color = false
  let mut has_scene_depth = false
  let mut has_opaque_snap = false
  let mut has_final_color = false
  let mut has_tonemap = false
  let mut has_present = false
  for h in handles {
    match h.role {
      SceneColor => has_scene_color = true
      SceneDepth => has_scene_depth = true
      OpaqueSnapshot => has_opaque_snap = true
      FinalResolvedColor => has_final_color = true
      ToneMappedSdr => has_tonemap = true
      PresentationTarget => has_present = true
      _ => ()
    }
  }
  if !has_scene_color ||
    !has_scene_depth ||
    !has_opaque_snap ||
    !has_final_color ||
    !has_tonemap ||
    !has_present {
    return Err(
      IncompleteTargetSetRefused(
        reason="target pool set missing required core attachment role(s)",
      ),
    )
  }
  Ok(())
}

///|
/// Initializes a generation-compatible `TargetPoolState` from a validated
/// `PostPlan` (`SWB5-072`), calling `@v5_proofs.generation_equal` directly (`WD-SF-008`).
pub fn TargetPoolState::from_plan(
  plan : PostPlan,
) -> Result[TargetPoolState, PostGraphError] {
  if plan.width <= 0 || plan.height <= 0 {
    return Err(InvalidDimensions(width=plan.width, height=plan.height))
  }
  if plan.device_generation < 1 || plan.target_generation < 1 {
    return Err(
      InvalidGeneration(
        device_generation=plan.device_generation,
        target_generation=plan.target_generation,
      ),
    )
  }
  match check_required_pool_roles(plan.handles, plan.profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let active : Array[AttachmentHandle] = []
  for h in plan.handles {
    if !@v5_proofs.generation_equal(plan.device_generation, h.device_generation) ||
      !@v5_proofs.generation_equal(plan.target_generation, h.target_generation) {
      return Err(
        StaleGenerationRefused(
          expected_device_gen=plan.device_generation,
          actual_device_gen=h.device_generation,
          expected_target_gen=plan.target_generation,
          actual_target_gen=h.target_generation,
        ),
      )
    }
    active.push({
      handle_id: h.handle_id,
      name: h.name,
      role: h.role,
      format: h.format,
      color_domain: h.color_domain,
      sample_count: h.sample_count,
      width: h.width,
      height: h.height,
      device_generation: h.device_generation,
      target_generation: h.target_generation,
      lifecycle: Active,
      is_external_upstream: h.is_external_upstream,
    })
  }
  Ok({
    active_device_generation: plan.device_generation,
    active_target_generation: plan.target_generation,
    active_width: plan.width,
    active_height: plan.height,
    active_profile: plan.profile,
    active_handles: active,
    retiring_handles: [],
    last_completed_fence_generation: 0,
  })
}

///|
/// Atomically publishes a complete generation-compatible target set on resize
/// or device recovery (`SWB5-072`), enforcing generation membership through
/// `@v5_proofs.generation_equal` (`WD-SF-008`).
pub fn TargetPoolState::publish_target_set(
  self : TargetPoolState,
  candidate_handles : Array[AttachmentHandle],
  new_width : Int32,
  new_height : Int32,
  new_device_gen : Int32,
  new_target_gen : Int32,
  new_profile : TargetProfile,
) -> Result[TargetPoolState, PostGraphError] {
  if new_width <= 0 || new_height <= 0 {
    return Err(InvalidDimensions(width=new_width, height=new_height))
  }
  if new_device_gen < 1 || new_target_gen < 1 {
    return Err(
      InvalidGeneration(
        device_generation=new_device_gen,
        target_generation=new_target_gen,
      ),
    )
  }
  if new_device_gen < self.active_device_generation ||
    (
      @v5_proofs.generation_equal(self.active_device_generation, new_device_gen) &&
      new_target_gen <= self.active_target_generation
    ) {
    return Err(
      StaleGenerationRefused(
        expected_device_gen=self.active_device_generation,
        actual_device_gen=new_device_gen,
        expected_target_gen=self.active_target_generation + 1,
        actual_target_gen=new_target_gen,
      ),
    )
  }
  match check_required_pool_roles(candidate_handles, new_profile) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let seen : Array[Int32] = []
  let promoted : Array[AttachmentHandle] = []
  for h in candidate_handles {
    if int_array_contains(seen, h.handle_id) {
      return Err(DuplicateHandleId(handle_id=h.handle_id))
    }
    seen.push(h.handle_id)
    if !@v5_proofs.generation_equal(new_device_gen, h.device_generation) ||
      !@v5_proofs.generation_equal(new_target_gen, h.target_generation) {
      return Err(
        StaleGenerationRefused(
          expected_device_gen=new_device_gen,
          actual_device_gen=h.device_generation,
          expected_target_gen=new_target_gen,
          actual_target_gen=h.target_generation,
        ),
      )
    }
    match h.role {
      BloomDownsampleMip(lvl) | BloomUpsampleMip(lvl) => {
        let ew = bloom_mip_dim(new_width, lvl)
        let eh = bloom_mip_dim(new_height, lvl)
        if h.width != ew || h.height != eh {
          return Err(
            DimensionMismatchRefused(
              handle_id=h.handle_id,
              expected_width=ew,
              expected_height=eh,
              actual_width=h.width,
              actual_height=h.height,
            ),
          )
        }
      }
      _ =>
        if h.width != new_width || h.height != new_height {
          return Err(
            DimensionMismatchRefused(
              handle_id=h.handle_id,
              expected_width=new_width,
              expected_height=new_height,
              actual_width=h.width,
              actual_height=h.height,
            ),
          )
        }
    }
    promoted.push({
      handle_id: h.handle_id,
      name: h.name,
      role: h.role,
      format: h.format,
      color_domain: h.color_domain,
      sample_count: h.sample_count,
      width: h.width,
      height: h.height,
      device_generation: new_device_gen,
      target_generation: new_target_gen,
      lifecycle: Active,
      is_external_upstream: h.is_external_upstream,
    })
  }
  let next_retiring : Array[AttachmentHandle] = []
  for r in self.retiring_handles {
    next_retiring.push(r)
  }
  for old in self.active_handles {
    if !old.is_external_upstream {
      next_retiring.push({
        handle_id: old.handle_id,
        name: old.name,
        role: old.role,
        format: old.format,
        color_domain: old.color_domain,
        sample_count: old.sample_count,
        width: old.width,
        height: old.height,
        device_generation: old.device_generation,
        target_generation: old.target_generation,
        lifecycle: RetiringFencePending,
        is_external_upstream: false,
      })
    }
  }
  Ok({
    active_device_generation: new_device_gen,
    active_target_generation: new_target_gen,
    active_width: new_width,
    active_height: new_height,
    active_profile: new_profile,
    active_handles: promoted,
    retiring_handles: next_retiring,
    last_completed_fence_generation: self.last_completed_fence_generation,
  })
}

///|
/// Retires fenced handles from previous generations once the last reader fence
/// `completed_fence_generation` has completed (`SWB5-072`).
pub fn TargetPoolState::retire_fenced(
  self : TargetPoolState,
  completed_fence_generation : Int32,
) -> (TargetPoolState, Array[AttachmentHandle]) {
  let kept : Array[AttachmentHandle] = []
  let retired : Array[AttachmentHandle] = []
  for h in self.retiring_handles {
    if h.target_generation <= completed_fence_generation {
      retired.push({
        handle_id: h.handle_id,
        name: h.name,
        role: h.role,
        format: h.format,
        color_domain: h.color_domain,
        sample_count: h.sample_count,
        width: h.width,
        height: h.height,
        device_generation: h.device_generation,
        target_generation: h.target_generation,
        lifecycle: Retired,
        is_external_upstream: h.is_external_upstream,
      })
    } else {
      kept.push(h)
    }
  }
  let next_fence = if completed_fence_generation >
    self.last_completed_fence_generation {
    completed_fence_generation
  } else {
    self.last_completed_fence_generation
  }
  (
    {
      active_device_generation: self.active_device_generation,
      active_target_generation: self.active_target_generation,
      active_width: self.active_width,
      active_height: self.active_height,
      active_profile: self.active_profile,
      active_handles: self.active_handles,
      retiring_handles: kept,
      last_completed_fence_generation: next_fence,
    },
    retired,
  )
}

///|
/// Verifies before submission that every handle used by `plan` belongs to the
/// pool's single active compatible generation and size (`SWB5-072`), using
/// `@v5_proofs.generation_equal` directly (`WD-SF-008`).
pub fn TargetPoolState::validate_plan_handles(
  self : TargetPoolState,
  plan : PostPlan,
) -> Result[Unit, PostGraphError] {
  if !@v5_proofs.generation_equal(
      self.active_device_generation,
      plan.device_generation,
    ) ||
    !@v5_proofs.generation_equal(
      self.active_target_generation,
      plan.target_generation,
    ) {
    return Err(
      StaleGenerationRefused(
        expected_device_gen=self.active_device_generation,
        actual_device_gen=plan.device_generation,
        expected_target_gen=self.active_target_generation,
        actual_target_gen=plan.target_generation,
      ),
    )
  }
  if plan.width != self.active_width || plan.height != self.active_height {
    return Err(
      DimensionMismatchRefused(
        handle_id=-1,
        expected_width=self.active_width,
        expected_height=self.active_height,
        actual_width=plan.width,
        actual_height=plan.height,
      ),
    )
  }
  for h in plan.handles {
    if !@v5_proofs.generation_equal(
        self.active_device_generation,
        h.device_generation,
      ) ||
      !@v5_proofs.generation_equal(
        self.active_target_generation,
        h.target_generation,
      ) {
      return Err(
        StaleGenerationRefused(
          expected_device_gen=self.active_device_generation,
          actual_device_gen=h.device_generation,
          expected_target_gen=self.active_target_generation,
          actual_target_gen=h.target_generation,
        ),
      )
    }
    if h.lifecycle != Active {
      return Err(
        RetiredHandleRefused(pass_id="target_pool", handle_id=h.handle_id),
      )
    }
    match find_handle(self.active_handles, h.handle_id) {
      None =>
        return Err(
          RetiredHandleRefused(pass_id="target_pool", handle_id=h.handle_id),
        )
      Some(pool_h) => {
        if pool_h.lifecycle != Active {
          return Err(
            RetiredHandleRefused(pass_id="target_pool", handle_id=h.handle_id),
          )
        }
        if pool_h.width != h.width || pool_h.height != h.height {
          return Err(
            DimensionMismatchRefused(
              handle_id=h.handle_id,
              expected_width=pool_h.width,
              expected_height=pool_h.height,
              actual_width=h.width,
              actual_height=h.height,
            ),
          )
        }
        if pool_h.format != h.format || pool_h.sample_count != h.sample_count {
          return Err(
            CapabilityMismatch(
              pass_id="target_pool",
              reason="handle format or sample_count diverged from active target pool",
            ),
          )
        }
      }
    }
  }
  Ok(())
}

///|
/// Emits a deterministic canonical JSON descriptor string for a `PostPlan`,
/// identical across `js`, `native`, and `wasm-gc` for Wave 2/3 digest pinning.
pub fn PostPlan::canonical_descriptor(self : PostPlan) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"schema_version\":\"")
  sb.write_string(self.schema_version)
  sb.write_string("\",\"backend\":\"")
  sb.write_string(self.backend.label())
  sb.write_string("\",\"profile\":\"")
  sb.write_string(self.profile.kind.label())
  sb.write_string("\",\"color_format\":\"")
  sb.write_string(self.profile.color_format.label())
  sb.write_string("\",\"depth_format\":\"")
  sb.write_string(self.profile.depth_format.label())
  sb.write_string("\",\"presentation_format\":\"")
  sb.write_string(self.profile.presentation_format.label())
  sb.write_string("\",\"sample_count\":")
  sb.write_string(self.profile.sample_count.to_string())
  sb.write_string(",\"width\":")
  sb.write_string(self.width.to_string())
  sb.write_string(",\"height\":")
  sb.write_string(self.height.to_string())
  sb.write_string(",\"device_generation\":")
  sb.write_string(self.device_generation.to_string())
  sb.write_string(",\"target_generation\":")
  sb.write_string(self.target_generation.to_string())
  sb.write_string(",\"tone_map\":\"")
  sb.write_string(self.tone_map_profile.operator.label())
  sb.write_string("\",\"output_encoding\":\"")
  sb.write_string(self.output_encoding.mode.label())
  sb.write_string("\",\"srgb_encode_count\":")
  sb.write_string(self.output_encoding.srgb_encode_count.to_string())
  sb.write_string(",\"passes\":[")
  for i = 0; i < self.passes.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(",")
    }
    let p = self.passes[i]
    sb.write_string("{\"id\":\"")
    sb.write_string(p.pass_id)
    sb.write_string("\",\"kind\":\"")
    sb.write_string(p.kind.label())
    sb.write_string("\"}")
  }
  sb.write_string("],\"optional_decisions\":[")
  for i = 0; i < self.optional_decisions.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(",")
    }
    let d = self.optional_decisions[i]
    sb.write_string("{\"kind\":\"")
    sb.write_string(d.pass_kind.label())
    sb.write_string("\",\"state\":\"")
    sb.write_string(d.state.label())
    sb.write_string("\",\"reason\":\"")
    sb.write_string(d.reason_code)
    sb.write_string("\"}")
  }
  sb.write_string("]}")
  sb.to_string()
}
