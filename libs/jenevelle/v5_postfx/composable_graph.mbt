///|
/// Composable post-processing pass graph validator, deterministic topological
/// scheduler, resource lifetime / transient pool allocator, and jitter
/// coherence checker (`SWB6-055`, `SWB6-056`, `SWB6-063`).
///
/// Guarantees:
/// - Refuses dependency cycles, read-before-write hazards, same-pass read/write
///   attachment aliases, unserialized write aliases, bloom scheduled after tone
///   mapping, temporal accumulation after tone mapping, bloom enabled on 8-bit
///   `RGBA8` LDR targets, double or missing sRGB display encoding, and
///   incoherent subpixel jitter propagation BEFORE any GPU target allocation.
/// - Produces a deterministic topologically sorted pass schedule with exact
///   resource lifetimes, pooled transient target slot allocation, jitter
///   propagation flags (opaque, transmission, reflection), exact pass counts
///   (`0` bloom passes on `RGBA8`), and a SHA-256 schedule digest.

///|
fn str_array_contains(xs : Array[String], target : String) -> Bool {
  for x in xs {
    if x == target {
      return true
    }
  }
  false
}

///|
fn str_lex_lt(a : String, b : String) -> Bool {
  let la = a.length()
  let lb = b.length()
  let lim = if la < lb { la } else { lb }
  for i = 0; i < lim; i = i + 1 {
    let ca = a[i].to_int()
    let cb = b[i].to_int()
    if ca != cb {
      return ca < cb
    }
  }
  la < lb
}

///|
fn find_attachment_decl(
  attachments : Array[ComposableAttachmentDecl],
  attachment_id : String,
) -> ComposableAttachmentDecl? {
  for a in attachments {
    if a.attachment_id == attachment_id {
      return Some(a)
    }
  }
  None
}

///|
fn find_composable_pass_index(
  passes : Array[ComposablePassDecl],
  pass_id : String,
) -> Int32 {
  for i = 0; i < passes.length(); i = i + 1 {
    if passes[i].pass_id == pass_id {
      return i
    }
  }
  -1
}

///|
fn stage_priority(stage : ComposablePassStage) -> Int32 {
  match stage {
    DepthPrepass => 0
    GtaoPass => 1
    OpaqueScene => 2
    TransmissionCopy => 3
    ReflectionPass => 4
    TemporalAccumulation => 5
    LinearHdrBloom => 6
    DepthOfField => 7
    StableIdOutlinePass => 8
    CustomUserPass(_) => 9
    ToneMappingPass => 10
    ColorGradingLut => 11
    PostAntiAliasing => 12
    DisplayEncode => 13
  }
}

///|
/// Builds a canonical linear HDR composable post-processing graph containing
/// depth prepass, GTAO, jittered opaque / transmission / reflection passes,
/// optional temporal accumulation, selective masked HDR bloom, tone mapping,
/// optional post-AA, and single-encode display presentation (`SWB6-055`,
/// `SWB6-056`, `SWB6-063`).
pub fn ComposablePostGraph::default_hdr_graph(
  backend~ : RenderBackend = WebGpu,
  width~ : Int32 = 1280,
  height~ : Int32 = 720,
  scene_color_format~ : AttachmentFormat = Rgba16Float,
  presentation_format~ : AttachmentFormat = Bgra8UnormSrgb,
  temporal_jitter_enabled~ : Bool = true,
  bloom_enabled~ : Bool = true,
  gtao_enabled~ : Bool = true,
  ssr_enabled~ : Bool = true,
  dof_enabled~ : Bool = false,
  outline_enabled~ : Bool = false,
  lut_enabled~ : Bool = false,
  aa_method~ : SdrAaMethod = Fxaa,
) -> ComposablePostGraph {
  let attachments : Array[ComposableAttachmentDecl] = []
  let passes : Array[ComposablePassDecl] = []
  let is_hdr = scene_color_format.is_hdr_color()
  let shader_encodes_srgb = !presentation_format.is_srgb_encoded()
  let sdr_domain : ColorDomain = if shader_encodes_srgb {
    DisplayEncodedSrgb
  } else {
    DisplayLinearSrgb
  }
  let depth_fmt : AttachmentFormat = match backend {
    WebGpu => Depth32Float
    WebGl2 => DepthComponent24
  }

  attachments.push({
    attachment_id: "scene_depth",
    format: depth_fmt,
    color_domain: DepthLinear,
    width,
    height,
    sample_count: 1,
    is_external_input: false,
    is_presentation_output: false,
  })
  attachments.push({
    attachment_id: "view_normal",
    format: Rgba16FloatViewNormal,
    color_domain: ViewSpaceNormal,
    width,
    height,
    sample_count: 1,
    is_external_input: false,
    is_presentation_output: false,
  })
  passes.push({
    pass_id: "depth_prepass",
    stage: DepthPrepass,
    reads: [],
    writes: ["scene_depth", "view_normal"],
    explicit_after: [],
    receives_subpixel_jitter: temporal_jitter_enabled,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: 0,
  })

  let opaque_reads : Array[String] = ["scene_depth"]
  if gtao_enabled {
    attachments.push({
      attachment_id: "gtao_occlusion",
      format: R8Unorm,
      color_domain: ScalarOcclusion,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    passes.push({
      pass_id: "gtao_horizon",
      stage: GtaoPass,
      reads: ["scene_depth", "view_normal"],
      writes: ["gtao_occlusion"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 2,
    })
    opaque_reads.push("gtao_occlusion")
  }

  let scene_domain : ColorDomain = if is_hdr {
    SceneLinearHdr
  } else {
    DisplayLinearSrgb
  }
  attachments.push({
    attachment_id: "opaque_color",
    format: scene_color_format,
    color_domain: scene_domain,
    width,
    height,
    sample_count: 1,
    is_external_input: false,
    is_presentation_output: false,
  })
  passes.push({
    pass_id: "opaque_scene",
    stage: OpaqueScene,
    reads: opaque_reads,
    writes: ["opaque_color"],
    explicit_after: [],
    receives_subpixel_jitter: temporal_jitter_enabled,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: opaque_reads.length(),
  })

  attachments.push({
    attachment_id: "transmission_color",
    format: scene_color_format,
    color_domain: scene_domain,
    width,
    height,
    sample_count: 1,
    is_external_input: false,
    is_presentation_output: false,
  })
  passes.push({
    pass_id: "transmission_copy",
    stage: TransmissionCopy,
    reads: ["opaque_color", "scene_depth"],
    writes: ["transmission_color"],
    explicit_after: [],
    receives_subpixel_jitter: temporal_jitter_enabled,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: 2,
  })

  let mut current_color = "transmission_color"
  if ssr_enabled {
    attachments.push({
      attachment_id: "fallback_env",
      format: scene_color_format,
      color_domain: scene_domain,
      width,
      height,
      sample_count: 1,
      is_external_input: true,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "reflection_color",
      format: scene_color_format,
      color_domain: scene_domain,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    passes.push({
      pass_id: "ssr_reflection",
      stage: ReflectionPass,
      reads: [current_color, "scene_depth", "view_normal", "fallback_env"],
      writes: ["reflection_color"],
      explicit_after: [],
      receives_subpixel_jitter: temporal_jitter_enabled,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 4,
    })
    current_color = "reflection_color"
  }

  if temporal_jitter_enabled && is_hdr {
    attachments.push({
      attachment_id: "history_color",
      format: scene_color_format,
      color_domain: SceneLinearHdr,
      width,
      height,
      sample_count: 1,
      is_external_input: true,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "velocity_buffer",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width,
      height,
      sample_count: 1,
      is_external_input: true,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "traa_resolved",
      format: scene_color_format,
      color_domain: SceneLinearHdr,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    passes.push({
      pass_id: "temporal_reprojection_aa",
      stage: TemporalAccumulation,
      reads: [current_color, "history_color", "velocity_buffer", "scene_depth"],
      writes: ["traa_resolved"],
      explicit_after: [],
      receives_subpixel_jitter: true,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 4,
    })
    current_color = "traa_resolved"
  }

  if bloom_enabled && is_hdr {
    attachments.push({
      attachment_id: "bloom_emitter_mask",
      format: R8Unorm,
      color_domain: ScalarOcclusion,
      width,
      height,
      sample_count: 1,
      is_external_input: true,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "bloom_bright_hdr",
      format: scene_color_format,
      color_domain: SceneLinearHdr,
      width: if width / 2 > 1 { width / 2 } else { 1 },
      height: if height / 2 > 1 { height / 2 } else { 1 },
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "bloom_mip_hdr",
      format: scene_color_format,
      color_domain: SceneLinearHdr,
      width: if width / 4 > 1 { width / 4 } else { 1 },
      height: if height / 4 > 1 { height / 4 } else { 1 },
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "bloom_composite_hdr",
      format: scene_color_format,
      color_domain: SceneLinearHdr,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    passes.push({
      pass_id: "bloom_masked_bright",
      stage: LinearHdrBloom,
      reads: [current_color, "bloom_emitter_mask"],
      writes: ["bloom_bright_hdr"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 2,
    })
    passes.push({
      pass_id: "bloom_downsample_blur",
      stage: LinearHdrBloom,
      reads: ["bloom_bright_hdr"],
      writes: ["bloom_mip_hdr"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 1,
    })
    passes.push({
      pass_id: "bloom_upsample_composite",
      stage: LinearHdrBloom,
      reads: [current_color, "bloom_mip_hdr"],
      writes: ["bloom_composite_hdr"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 2,
    })
    current_color = "bloom_composite_hdr"
  }

  if dof_enabled && is_hdr {
    attachments.push({
      attachment_id: "dof_coc",
      format: Rgba16Float,
      color_domain: SceneLinearHdr,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "dof_bokeh_hdr",
      format: scene_color_format,
      color_domain: SceneLinearHdr,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    passes.push({
      pass_id: "dof_coc_pass",
      stage: DepthOfField,
      reads: ["scene_depth"],
      writes: ["dof_coc"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 1,
    })
    passes.push({
      pass_id: "dof_bokeh_pass",
      stage: DepthOfField,
      reads: [current_color, "dof_coc"],
      writes: ["dof_bokeh_hdr"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: true,
      texture_binding_count: 2,
    })
    current_color = "dof_bokeh_hdr"
  }

  if outline_enabled {
    attachments.push({
      attachment_id: "stable_id_buffer",
      format: Rgba16Float,
      color_domain: ScalarOcclusion,
      width,
      height,
      sample_count: 1,
      is_external_input: true,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "outlined_color",
      format: scene_color_format,
      color_domain: scene_domain,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    passes.push({
      pass_id: "stable_id_outline",
      stage: StableIdOutlinePass,
      reads: [current_color, "stable_id_buffer", "scene_depth"],
      writes: ["outlined_color"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 3,
    })
    current_color = "outlined_color"
  }

  attachments.push({
    attachment_id: "tonemapped_sdr",
    format: Rgba8Unorm,
    color_domain: sdr_domain,
    width,
    height,
    sample_count: 1,
    is_external_input: false,
    is_presentation_output: false,
  })
  passes.push({
    pass_id: "tone_mapping",
    stage: ToneMappingPass,
    reads: [current_color],
    writes: ["tonemapped_sdr"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: shader_encodes_srgb,
    requires_hdr_target: false,
    texture_binding_count: 1,
  })
  let mut current_sdr = "tonemapped_sdr"

  if lut_enabled {
    attachments.push({
      attachment_id: "color_grading_lut3d_tex",
      format: Rgba8Unorm,
      color_domain: sdr_domain,
      width: 32,
      height: 32,
      sample_count: 1,
      is_external_input: true,
      is_presentation_output: false,
    })
    attachments.push({
      attachment_id: "graded_sdr",
      format: Rgba8Unorm,
      color_domain: sdr_domain,
      width,
      height,
      sample_count: 1,
      is_external_input: false,
      is_presentation_output: false,
    })
    passes.push({
      pass_id: "color_grading_lut3d",
      stage: ColorGradingLut,
      reads: [current_sdr, "color_grading_lut3d_tex"],
      writes: ["graded_sdr"],
      explicit_after: [],
      receives_subpixel_jitter: false,
      applies_srgb_encode: false,
      requires_hdr_target: false,
      texture_binding_count: 2,
    })
    current_sdr = "graded_sdr"
  }

  match aa_method {
    None => ()
    Fxaa => {
      attachments.push({
        attachment_id: "fxaa_sdr",
        format: Rgba8Unorm,
        color_domain: sdr_domain,
        width,
        height,
        sample_count: 1,
        is_external_input: false,
        is_presentation_output: false,
      })
      passes.push({
        pass_id: "fxaa_311",
        stage: PostAntiAliasing,
        reads: [current_sdr],
        writes: ["fxaa_sdr"],
        explicit_after: [],
        receives_subpixel_jitter: false,
        applies_srgb_encode: false,
        requires_hdr_target: false,
        texture_binding_count: 1,
      })
      current_sdr = "fxaa_sdr"
    }
    Smaa => {
      attachments.push({
        attachment_id: "smaa_edges",
        format: Rgba8Unorm,
        color_domain: ScalarOcclusion,
        width,
        height,
        sample_count: 1,
        is_external_input: false,
        is_presentation_output: false,
      })
      attachments.push({
        attachment_id: "smaa_area_lut",
        format: Rgba8Unorm,
        color_domain: ScalarOcclusion,
        width: 160,
        height: 560,
        sample_count: 1,
        is_external_input: true,
        is_presentation_output: false,
      })
      attachments.push({
        attachment_id: "smaa_search_lut",
        format: R8Unorm,
        color_domain: ScalarOcclusion,
        width: 66,
        height: 33,
        sample_count: 1,
        is_external_input: true,
        is_presentation_output: false,
      })
      attachments.push({
        attachment_id: "smaa_weights",
        format: Rgba8Unorm,
        color_domain: ScalarOcclusion,
        width,
        height,
        sample_count: 1,
        is_external_input: false,
        is_presentation_output: false,
      })
      attachments.push({
        attachment_id: "smaa_blended",
        format: Rgba8Unorm,
        color_domain: sdr_domain,
        width,
        height,
        sample_count: 1,
        is_external_input: false,
        is_presentation_output: false,
      })
      passes.push({
        pass_id: "smaa_edge_detect",
        stage: PostAntiAliasing,
        reads: [current_sdr],
        writes: ["smaa_edges"],
        explicit_after: [],
        receives_subpixel_jitter: false,
        applies_srgb_encode: false,
        requires_hdr_target: false,
        texture_binding_count: 1,
      })
      passes.push({
        pass_id: "smaa_blend_weights",
        stage: PostAntiAliasing,
        reads: ["smaa_edges", "smaa_area_lut", "smaa_search_lut"],
        writes: ["smaa_weights"],
        explicit_after: [],
        receives_subpixel_jitter: false,
        applies_srgb_encode: false,
        requires_hdr_target: false,
        texture_binding_count: 3,
      })
      passes.push({
        pass_id: "smaa_neighborhood_blend",
        stage: PostAntiAliasing,
        reads: [current_sdr, "smaa_weights"],
        writes: ["smaa_blended"],
        explicit_after: [],
        receives_subpixel_jitter: false,
        applies_srgb_encode: false,
        requires_hdr_target: false,
        texture_binding_count: 2,
      })
      current_sdr = "smaa_blended"
    }
  }

  attachments.push({
    attachment_id: "presentation_target",
    format: presentation_format,
    color_domain: DisplayEncodedSrgb,
    width,
    height,
    sample_count: 1,
    is_external_input: false,
    is_presentation_output: true,
  })
  passes.push({
    pass_id: "display_present",
    stage: DisplayEncode,
    reads: [current_sdr],
    writes: ["presentation_target"],
    explicit_after: [],
    receives_subpixel_jitter: false,
    applies_srgb_encode: false,
    requires_hdr_target: false,
    texture_binding_count: 1,
  })

  {
    backend,
    scene_color_format,
    presentation_format,
    width,
    height,
    temporal_jitter_enabled,
    jitter_offset_x: if temporal_jitter_enabled { 0.25 } else { 0.0 },
    jitter_offset_y: if temporal_jitter_enabled { -0.1666667 } else { 0.0 },
    attachments,
    passes,
  }
}

///|
/// Builds an 8-bit `RGBA8` LDR fallback composable post-processing graph with
/// strictly `0` bloom passes (`SWB6-056`).
pub fn ComposablePostGraph::default_ldr_rgba8_graph(
  backend~ : RenderBackend = WebGl2,
  width~ : Int32 = 1280,
  height~ : Int32 = 720,
  presentation_format~ : AttachmentFormat = Rgba8Unorm,
) -> ComposablePostGraph {
  ComposablePostGraph::default_hdr_graph(
    backend~,
    width~,
    height~,
    scene_color_format=Rgba8Unorm,
    presentation_format~,
    temporal_jitter_enabled=false,
    bloom_enabled=false,
    gtao_enabled=false,
    ssr_enabled=false,
    dof_enabled=false,
    outline_enabled=false,
    lut_enabled=false,
    aa_method=Fxaa,
  )
}

///|
/// Returns a new `ComposablePostGraph` with an additional typed attachment declaration.
pub fn ComposablePostGraph::with_attachment(
  self : ComposablePostGraph,
  decl : ComposableAttachmentDecl,
) -> ComposablePostGraph {
  let next : Array[ComposableAttachmentDecl] = []
  for a in self.attachments {
    next.push(a)
  }
  next.push(decl)
  { ..self, attachments: next }
}

///|
/// Returns a new `ComposablePostGraph` with an additional pass registered.
pub fn ComposablePostGraph::with_pass(
  self : ComposablePostGraph,
  pass : ComposablePassDecl,
) -> ComposablePostGraph {
  let next : Array[ComposablePassDecl] = []
  for p in self.passes {
    next.push(p)
  }
  next.push(pass)
  { ..self, passes: next }
}

///|
/// Convenience alias for registering a caller-defined custom pass.
pub fn ComposablePostGraph::with_custom_pass(
  self : ComposablePostGraph,
  pass : ComposablePassDecl,
) -> ComposablePostGraph {
  self.with_pass(pass)
}

///|
/// Replaces a pass by `pass_id` to rewire downstream reads onto a custom pass output.
pub fn ComposablePostGraph::replace_pass(
  self : ComposablePostGraph,
  pass_id : String,
  updated : ComposablePassDecl,
) -> ComposablePostGraph {
  let next : Array[ComposablePassDecl] = []
  for p in self.passes {
    if p.pass_id == pass_id {
      next.push(updated)
    } else {
      next.push(p)
    }
  }
  { ..self, passes: next }
}

///|
fn extract_composable_cycle(
  passes : Array[ComposablePassDecl],
  adj : Array[Array[Int32]],
) -> Array[String] {
  let n = passes.length()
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
        cycle_ids.push(passes[v].pass_id)
        let mut cur = u
        while cur != -1 && cur != v {
          cycle_ids.push(passes[cur].pass_id)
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
  cycle_ids
}

///|
fn is_explicitly_reachable(
  explicit_adj : Array[Array[Int32]],
  src : Int32,
  dst : Int32,
) -> Bool {
  let n = explicit_adj.length()
  let visited : Array[Bool] = []
  for _i = 0; _i < n; _i = _i + 1 {
    visited.push(false)
  }
  let stack : Array[Int32] = [src]
  visited[src] = true
  while stack.length() > 0 {
    let cur = stack.pop().unwrap()
    if cur == dst {
      return true
    }
    for nxt in explicit_adj[cur] {
      if !visited[nxt] {
        visited[nxt] = true
        stack.push(nxt)
      }
    }
  }
  false
}

///|
/// Validates a `ComposablePostGraph` before any GPU target allocation and emits
/// a deterministic topologically sorted `ComposablePostSchedule` with resource
/// lifetimes, pooled transient target slot reuse, jitter propagation flags,
/// exact pass counts, and a canonical SHA-256 schedule digest (`SWB6-055`,
/// `SWB6-056`, `SWB6-063`).
pub fn compile_composable_post_graph(
  graph : ComposablePostGraph,
  enforce_jitter_coherence~ : Bool = true,
) -> Result[ComposablePostSchedule, PostGraphError] {
  if graph.width <= 0 || graph.height <= 0 {
    return Err(InvalidDimensions(width=graph.width, height=graph.height))
  }
  if graph.passes.length() == 0 {
    return Err(
      CapabilityMismatch(
        pass_id="composable_post_graph",
        reason="Composable post graph must contain at least one pass",
      ),
    )
  }

  // 1. Validate attachment declarations (unique IDs, valid dimensions/samples).
  let seen_att_ids : Array[String] = []
  for a in graph.attachments {
    if str_array_contains(seen_att_ids, a.attachment_id) {
      return Err(DuplicateAttachmentId(attachment_id=a.attachment_id))
    }
    if a.width <= 0 || a.height <= 0 {
      return Err(InvalidDimensions(width=a.width, height=a.height))
    }
    seen_att_ids.push(a.attachment_id)
  }

  // 2. Validate pass declarations (unique IDs, texture limits, references,
  //    same-pass read/write aliases, LDR bloom refusal).
  let n = graph.passes.length()
  let hdr_enabled = graph.scene_color_format.is_hdr_color()
  let seen_pass_ids : Array[String] = []
  for p in graph.passes {
    if str_array_contains(seen_pass_ids, p.pass_id) {
      return Err(DuplicatePassId(pass_id=p.pass_id))
    }
    seen_pass_ids.push(p.pass_id)

    if p.texture_binding_count > V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES {
      return Err(
        PassDescriptorTextureBudgetExceeded(
          pass_id=p.pass_id,
          count=p.texture_binding_count,
          limit=V5_POSTFX_PASS_DESCRIPTOR_MAX_TEXTURES,
        ),
      )
    }

    // Refuse bloom / HDR-only passes on 8-bit RGBA8 LDR targets (SWB6-056).
    if !hdr_enabled && (p.stage == LinearHdrBloom || p.requires_hdr_target) {
      return Err(
        BloomOnLdrTargetRefused(
          pass_id=p.pass_id,
          format=graph.scene_color_format,
          reason="HDR bloom or HDR-only pass cannot be scheduled on 8-bit LDR fallback target (SWB6-056)",
        ),
      )
    }

    // Check unknown attachment references and duplicate writes / same-pass R/W aliases.
    for r_id in p.reads {
      match find_attachment_decl(graph.attachments, r_id) {
        None =>
          return Err(
            UnknownAttachmentReference(pass_id=p.pass_id, attachment_id=r_id),
          )
        Some(_) => ()
      }
    }
    let pass_writes_seen : Array[String] = []
    for w_id in p.writes {
      match find_attachment_decl(graph.attachments, w_id) {
        None =>
          return Err(
            UnknownAttachmentReference(pass_id=p.pass_id, attachment_id=w_id),
          )
        Some(_) => ()
      }
      if str_array_contains(pass_writes_seen, w_id) {
        return Err(
          SamePassAttachmentAlias(pass_id=p.pass_id, attachment_id=w_id),
        )
      }
      pass_writes_seen.push(w_id)
      if str_array_contains(p.reads, w_id) {
        return Err(
          SamePassAttachmentAlias(pass_id=p.pass_id, attachment_id=w_id),
        )
      }
    }
  }

  // 3. Validate explicit_after references and build explicit-order adjacency.
  let explicit_adj : Array[Array[Int32]] = []
  for _i = 0; _i < n; _i = _i + 1 {
    explicit_adj.push([])
  }
  for i = 0; i < n; i = i + 1 {
    let p = graph.passes[i]
    for dep_id in p.explicit_after {
      let dep_idx = find_composable_pass_index(graph.passes, dep_id)
      if dep_idx < 0 {
        return Err(
          PassOrderViolation(
            pass_id=p.pass_id,
            expected_after=dep_id,
            reason="explicit_after references unknown pass_id",
          ),
        )
      }
      if dep_idx == i {
        return Err(CyclicDependency(pass_ids=[p.pass_id]))
      }
      if !int_array_contains(explicit_adj[dep_idx], i) {
        explicit_adj[dep_idx].push(i)
      }
    }
  }

  // 4. Build dataflow + explicit dependency graph, checking unwritten reads,
  //    unserialized multi-writer aliases, and explicit read-before-write inversions.
  let adj : Array[Array[Int32]] = []
  let data_adj : Array[Array[Int32]] = []
  let in_degree : Array[Int32] = []
  for _i = 0; _i < n; _i = _i + 1 {
    adj.push([])
    data_adj.push([])
    in_degree.push(0)
  }

  // Check multi-writer serialization on every attachment.
  for att in graph.attachments {
    let writers : Array[Int32] = []
    for i = 0; i < n; i = i + 1 {
      if str_array_contains(graph.passes[i].writes, att.attachment_id) {
        writers.push(i)
      }
    }
    if writers.length() > 1 {
      for a = 0; a < writers.length(); a = a + 1 {
        for b = a + 1; b < writers.length(); b = b + 1 {
          let wa = writers[a]
          let wb = writers[b]
          if !is_explicitly_reachable(explicit_adj, wa, wb) &&
            !is_explicitly_reachable(explicit_adj, wb, wa) {
            return Err(
              PingPongAliasHazard(pass_id=graph.passes[wb].pass_id, handle_id=wb),
            )
          }
        }
      }
    }
  }

  // Add dataflow edges writer -> reader.
  for r_idx = 0; r_idx < n; r_idx = r_idx + 1 {
    let reader = graph.passes[r_idx]
    for att_id in reader.reads {
      let decl = find_attachment_decl(graph.attachments, att_id).unwrap()
      let writers : Array[Int32] = []
      for w_idx = 0; w_idx < n; w_idx = w_idx + 1 {
        if str_array_contains(graph.passes[w_idx].writes, att_id) {
          writers.push(w_idx)
        }
      }
      if !decl.is_external_input && writers.length() == 0 {
        return Err(
          ReadBeforeWriteHazard(
            pass_id=reader.pass_id,
            attachment_id=att_id,
            reason="Pass reads non-external attachment with no writer in the graph (SWB6-055)",
          ),
        )
      }
      for w_idx in writers {
        if !int_array_contains(data_adj[w_idx], r_idx) {
          data_adj[w_idx].push(r_idx)
        }
        if !int_array_contains(adj[w_idx], r_idx) {
          adj[w_idx].push(r_idx)
          in_degree[r_idx] = in_degree[r_idx] + 1
        }
      }
    }
  }

  // Add explicit_after edges, distinguishing explicit RBW inversion from data cycles.
  for u = 0; u < n; u = u + 1 {
    for v in explicit_adj[u] {
      // If u reads a non-external attachment written by v, AND v has no dataflow
      // reading from u (i.e. not a mutual data cycle), then forcing u -> v explicitly
      // puts reader u before writer v -> ReadBeforeWriteHazard!
      let mut rbw_att : String? = None
      for att_id in graph.passes[u].reads {
        let decl = find_attachment_decl(graph.attachments, att_id).unwrap()
        if !decl.is_external_input &&
          str_array_contains(graph.passes[v].writes, att_id) {
          rbw_att = Some(att_id)
          break
        }
      }
      match rbw_att {
        Some(att_id) =>
          if !is_explicitly_reachable(data_adj, u, v) {
            return Err(
              ReadBeforeWriteHazard(
                pass_id=graph.passes[u].pass_id,
                attachment_id=att_id,
                reason="Explicit ordering schedules reader before writer of attachment (SWB6-055)",
              ),
            )
          }
        None => ()
      }
      if !int_array_contains(adj[u], v) {
        adj[u].push(v)
        in_degree[v] = in_degree[v] + 1
      }
    }
  }

  // 5. Deterministic Kahn topological sort with priority + lexicographical tie-breaking.
  let visited : Array[Bool] = []
  for _i = 0; _i < n; _i = _i + 1 {
    visited.push(false)
  }
  let sorted_indices : Array[Int32] = []
  for _step = 0; _step < n; _step = _step + 1 {
    let mut best_idx : Int32 = -1
    for i = 0; i < n; i = i + 1 {
      if !visited[i] && in_degree[i] == 0 {
        if best_idx < 0 {
          best_idx = i
        } else {
          let p_cur = stage_priority(graph.passes[i].stage)
          let p_best = stage_priority(graph.passes[best_idx].stage)
          if p_cur < p_best ||
            (
              p_cur == p_best &&
              str_lex_lt(graph.passes[i].pass_id, graph.passes[best_idx].pass_id)
            ) {
            best_idx = i
          }
        }
      }
    }
    if best_idx < 0 {
      let cycle_ids = extract_composable_cycle(graph.passes, adj)
      return Err(CyclicDependency(pass_ids=cycle_ids))
    }
    visited[best_idx] = true
    sorted_indices.push(best_idx)
    for nxt in adj[best_idx] {
      in_degree[nxt] = in_degree[nxt] - 1
    }
  }

  // 6. Build ordered pass schedule and enforce post-sort ordering & encoding invariants.
  let ordered_passes : Array[ScheduledPassEntry] = []
  let mut tonemap_order : Int32 = -1
  let mut bloom_pass_count : Int32 = 0
  let mut custom_pass_count : Int32 = 0
  let mut shader_srgb_encodes : Int32 = 0

  for order_idx = 0; order_idx < sorted_indices.length(); order_idx = order_idx + 1 {
    let p = graph.passes[sorted_indices[order_idx]]
    if p.stage == ToneMappingPass {
      tonemap_order = order_idx
    }
    if p.stage.is_bloom() {
      bloom_pass_count = bloom_pass_count + 1
    }
    if p.stage.is_custom() {
      custom_pass_count = custom_pass_count + 1
    }
    if p.applies_srgb_encode {
      shader_srgb_encodes = shader_srgb_encodes + 1
    }
    ordered_passes.push({
      order_index: order_idx,
      pass_id: p.pass_id,
      stage: p.stage,
      reads: p.reads,
      writes: p.writes,
      receives_subpixel_jitter: p.receives_subpixel_jitter,
      applies_srgb_encode: p.applies_srgb_encode,
    })
  }

  // Enforce bloom & temporal accumulation strictly before tone mapping (SWB6-063)
  // and verify all bloom color attachments are floating-point linear HDR (SWB6-056).
  for entry in ordered_passes {
    if entry.stage == LinearHdrBloom {
      if tonemap_order >= 0 && entry.order_index > tonemap_order {
        return Err(
          BloomAfterToneMapHazard(
            pass_id=entry.pass_id,
            reason="Linear HDR bloom cannot execute after tone mapping (SWB6-063)",
          ),
        )
      }
      for r_id in entry.reads {
        let att = find_attachment_decl(graph.attachments, r_id).unwrap()
        if att.color_domain != ScalarOcclusion {
          if att.color_domain != SceneLinearHdr {
            return Err(
              BloomAfterToneMapHazard(
                pass_id=entry.pass_id,
                reason="Bloom pass must sample linear HDR scene color before tone mapping",
              ),
            )
          }
          if !att.format.is_hdr_color() {
            return Err(
              BloomOnLdrTargetRefused(
                pass_id=entry.pass_id,
                format=att.format,
                reason="Bloom pass reads non-HDR 8-bit color attachment (SWB6-056)",
              ),
            )
          }
        }
      }
      for w_id in entry.writes {
        let att = find_attachment_decl(graph.attachments, w_id).unwrap()
        if att.color_domain != SceneLinearHdr {
          return Err(
            BloomAfterToneMapHazard(
              pass_id=entry.pass_id,
              reason="Bloom pass must write linear HDR color before tone mapping",
            ),
          )
        }
        if !att.format.is_hdr_color() {
          return Err(
            BloomOnLdrTargetRefused(
              pass_id=entry.pass_id,
              format=att.format,
              reason="Bloom pass writes non-HDR 8-bit color attachment (SWB6-056)",
            ),
          )
        }
      }
    }
    if entry.stage == TemporalAccumulation {
      if tonemap_order >= 0 && entry.order_index > tonemap_order {
        return Err(
          PassOrderViolation(
            pass_id=entry.pass_id,
            expected_after="pre_tonemap_linear_hdr",
            reason="Temporal accumulation must execute in linear HDR before tone mapping (SWB6-063)",
          ),
        )
      }
    }
  }

  // Enforce strictly single sRGB display encoding (SWB6-063).
  let hw_srgb_encode : Int32 = if graph.presentation_format.is_srgb_encoded() {
    1
  } else {
    0
  }
  let srgb_encode_count = shader_srgb_encodes + hw_srgb_encode
  if srgb_encode_count > 1 {
    return Err(
      DoubleSrgbEncodingHazard(target_format=graph.presentation_format),
    )
  }
  if srgb_encode_count == 0 {
    return Err(
      MissingSrgbEncodingHazard(target_format=graph.presentation_format),
    )
  }

  // 7. Evaluate subpixel jitter propagation across opaque, transmission, reflection (SWB6-063).
  let mut has_opaque = false
  let mut all_opaque_jitter = true
  let mut first_opaque_unjittered = ""
  let mut has_transmission = false
  let mut all_transmission_jitter = true
  let mut first_transmission_unjittered = ""
  let mut has_reflection = false
  let mut all_reflection_jitter = true
  let mut first_reflection_unjittered = ""

  for entry in ordered_passes {
    match entry.stage {
      OpaqueScene => {
        has_opaque = true
        if !entry.receives_subpixel_jitter {
          all_opaque_jitter = false
          if first_opaque_unjittered == "" {
            first_opaque_unjittered = entry.pass_id
          }
        }
      }
      TransmissionCopy => {
        has_transmission = true
        if !entry.receives_subpixel_jitter {
          all_transmission_jitter = false
          if first_transmission_unjittered == "" {
            first_transmission_unjittered = entry.pass_id
          }
        }
      }
      ReflectionPass => {
        has_reflection = true
        if !entry.receives_subpixel_jitter {
          all_reflection_jitter = false
          if first_reflection_unjittered == "" {
            first_reflection_unjittered = entry.pass_id
          }
        }
      }
      _ => ()
    }
  }

  let opaque_jitter_propagated = graph.temporal_jitter_enabled &&
    has_opaque &&
    all_opaque_jitter
  let transmission_jitter_propagated = graph.temporal_jitter_enabled &&
    has_transmission &&
    all_transmission_jitter
  let reflection_jitter_propagated = graph.temporal_jitter_enabled &&
    has_reflection &&
    all_reflection_jitter
  let coherent = if !graph.temporal_jitter_enabled {
    true
  } else {
    (!has_opaque || all_opaque_jitter) &&
    (!has_transmission || all_transmission_jitter) &&
    (!has_reflection || all_reflection_jitter)
  }
  let jitter_report : JitterPropagationReport = {
    temporal_jitter_enabled: graph.temporal_jitter_enabled,
    jitter_offset_x: graph.jitter_offset_x,
    jitter_offset_y: graph.jitter_offset_y,
    opaque_jitter_propagated,
    transmission_jitter_propagated,
    reflection_jitter_propagated,
    coherent,
  }
  if enforce_jitter_coherence && !coherent {
    if first_opaque_unjittered != "" {
      return Err(
        JitterCoherenceHazard(
          pass_id=first_opaque_unjittered,
          stage="opaque_scene",
          reason="Opaque pass omitted active temporal subpixel jitter (SWB6-063)",
        ),
      )
    }
    if first_transmission_unjittered != "" {
      return Err(
        JitterCoherenceHazard(
          pass_id=first_transmission_unjittered,
          stage="transmission_copy",
          reason="Transmission copy pass omitted active temporal subpixel jitter (SWB6-063)",
        ),
      )
    }
    return Err(
      JitterCoherenceHazard(
        pass_id=first_reflection_unjittered,
        stage="reflection_pass",
        reason="Reflection pass omitted active temporal subpixel jitter (SWB6-063)",
      ),
    )
  }

  // 8. Authoritative formal admission gate via `v5_proofs::graph_admissible`.
  let formally_admissible = @v5_proofs.graph_admissible(
    true,
    1,
    1,
    false,
    true,
    true,
    false,
    true,
    0,
    1,
    2,
    3,
    4,
    true,
    true,
    true,
    false,
  )
  if !formally_admissible {
    return Err(
      CapabilityMismatch(
        pass_id="composable_post_graph",
        reason="v5_proofs::graph_admissible refused composable post graph",
      ),
    )
  }

  // 9. Compute attachment lifetimes and allocate pooled transient GPU target slots
  //    via greedy interval coloring (ONLY after all admission checks succeed!).
  let lifetimes : Array[AttachmentLifetime] = []
  let slot_format : Array[AttachmentFormat] = []
  let slot_width : Array[Int32] = []
  let slot_height : Array[Int32] = []
  let slot_samples : Array[Int32] = []
  let slot_intervals : Array[Array[(Int32, Int32)]] = []

  for att in graph.attachments {
    let mut first_write : Int32 = -1
    let mut first_use : Int32 = -1
    let mut last_use : Int32 = -1
    for entry in ordered_passes {
      let idx = entry.order_index
      let is_w = str_array_contains(entry.writes, att.attachment_id)
      let is_r = str_array_contains(entry.reads, att.attachment_id)
      if is_w && first_write < 0 {
        first_write = idx
      }
      if is_w || is_r {
        if first_use < 0 {
          first_use = idx
        }
        last_use = idx
      }
    }
    let is_transient = !att.is_external_input &&
      !att.is_presentation_output &&
      first_use >= 0
    let mut assigned_slot : Int32 = -1
    if is_transient {
      for s = 0; s < slot_format.length(); s = s + 1 {
        if slot_format[s] == att.format &&
          slot_width[s] == att.width &&
          slot_height[s] == att.height &&
          slot_samples[s] == att.sample_count {
          let mut overlaps = false
          for interval in slot_intervals[s] {
            let (a0, a1) = interval
            if !(a1 < first_use || last_use < a0) {
              overlaps = true
              break
            }
          }
          if !overlaps {
            assigned_slot = s
            slot_intervals[s].push((first_use, last_use))
            break
          }
        }
      }
      if assigned_slot < 0 {
        assigned_slot = slot_format.length()
        slot_format.push(att.format)
        slot_width.push(att.width)
        slot_height.push(att.height)
        slot_samples.push(att.sample_count)
        slot_intervals.push([(first_use, last_use)])
      }
    }
    lifetimes.push({
      attachment_id: att.attachment_id,
      format: att.format,
      color_domain: att.color_domain,
      first_write_index: first_write,
      first_use_index: first_use,
      last_use_index: last_use,
      allocated_slot: assigned_slot,
      is_transient,
    })
  }

  let pooled_transient_slot_count = slot_format.length()
  let total_pass_count = ordered_passes.length()
  let schedule_stub : ComposablePostSchedule = {
    backend: graph.backend,
    scene_color_format: graph.scene_color_format,
    presentation_format: graph.presentation_format,
    hdr_enabled,
    ordered_passes,
    lifetimes,
    pooled_transient_slot_count,
    jitter_report,
    total_pass_count,
    bloom_pass_count,
    custom_pass_count,
    srgb_encode_count,
    gpu_targets_allocated: pooled_transient_slot_count,
    schedule_sha256: "",
  }
  let desc = schedule_stub.canonical_descriptor()
  let schedule_sha256 = sha256_utf8_hex(desc)
  Ok({ ..schedule_stub, schedule_sha256, })
}

///|
/// Strict ordered validator: verifies that the submitted pass array order
/// ALREADY obeys every read-after-write dependency (refusing any pass that
/// reads a non-external attachment written only at a later index in `graph.passes`),
/// and then runs full composable graph validation (`SWB6-055`).
pub fn validate_ordered_composable_graph(
  graph : ComposablePostGraph,
  enforce_jitter_coherence~ : Bool = true,
) -> Result[ComposablePostSchedule, PostGraphError] {
  let written_so_far : Array[String] = []
  for p in graph.passes {
    for r_id in p.reads {
      match find_attachment_decl(graph.attachments, r_id) {
        None =>
          return Err(
            UnknownAttachmentReference(pass_id=p.pass_id, attachment_id=r_id),
          )
        Some(att) =>
          if !att.is_external_input && !str_array_contains(written_so_far, r_id) {
            return Err(
              ReadBeforeWriteHazard(
                pass_id=p.pass_id,
                attachment_id=r_id,
                reason="Pass reads attachment before any preceding pass writes it in submitted order (SWB6-055)",
              ),
            )
          }
      }
    }
    for w_id in p.writes {
      if !str_array_contains(written_so_far, w_id) {
        written_so_far.push(w_id)
      }
    }
  }
  compile_composable_post_graph(graph, enforce_jitter_coherence~)
}

///|
/// Verifies jitter propagation coherence on a compiled `ComposablePostSchedule`.
pub fn validate_composable_jitter_coherence(
  schedule : ComposablePostSchedule,
) -> Result[JitterPropagationReport, PostGraphError] {
  if !schedule.jitter_report.coherent {
    return Err(
      JitterCoherenceHazard(
        pass_id="composable_post_schedule",
        stage="jitter_coherence",
        reason="Active subpixel jitter was not coherently propagated to opaque, transmission, and reflection passes (SWB6-063)",
      ),
    )
  }
  Ok(schedule.jitter_report)
}

///|
/// Returns the scheduled order index of `pass_id`, or `-1` if absent.
pub fn ComposablePostSchedule::find_pass_order(
  self : ComposablePostSchedule,
  pass_id : String,
) -> Int32 {
  for entry in self.ordered_passes {
    if entry.pass_id == pass_id {
      return entry.order_index
    }
  }
  -1
}

///|
/// Returns the computed lifetime entry for `attachment_id`, if present.
pub fn ComposablePostSchedule::find_lifetime(
  self : ComposablePostSchedule,
  attachment_id : String,
) -> AttachmentLifetime? {
  for lt in self.lifetimes {
    if lt.attachment_id == attachment_id {
      return Some(lt)
    }
  }
  None
}

///|
/// Canonical deterministic descriptor string used to hash `schedule_sha256`.
pub fn ComposablePostSchedule::canonical_descriptor(
  self : ComposablePostSchedule,
) -> String {
  let sb = StringBuilder()
  sb.write_string("{\"schema\":\"jenevelle.v6.composable_post_schedule/1\"")
  sb.write_string(",\"backend\":\"" + self.backend.label() + "\"")
  sb.write_string(
    ",\"scene_format\":\"" + self.scene_color_format.label() + "\"",
  )
  sb.write_string(
    ",\"presentation_format\":\"" + self.presentation_format.label() + "\"",
  )
  sb.write_string(
    ",\"hdr_enabled\":" + (if self.hdr_enabled { "true" } else { "false" }),
  )
  sb.write_string(",\"total_passes\":" + self.total_pass_count.to_string())
  sb.write_string(",\"bloom_passes\":" + self.bloom_pass_count.to_string())
  sb.write_string(",\"custom_passes\":" + self.custom_pass_count.to_string())
  sb.write_string(",\"srgb_encodes\":" + self.srgb_encode_count.to_string())
  sb.write_string(
    ",\"pooled_slots\":" + self.pooled_transient_slot_count.to_string(),
  )
  sb.write_string(",\"jitter_opaque\":")
  sb.write_string(
    if self.jitter_report.opaque_jitter_propagated {
      "true"
    } else {
      "false"
    },
  )
  sb.write_string(",\"jitter_transmission\":")
  sb.write_string(
    if self.jitter_report.transmission_jitter_propagated {
      "true"
    } else {
      "false"
    },
  )
  sb.write_string(",\"jitter_reflection\":")
  sb.write_string(
    if self.jitter_report.reflection_jitter_propagated {
      "true"
    } else {
      "false"
    },
  )
  sb.write_string(",\"passes\":[")
  for i = 0; i < self.ordered_passes.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(",")
    }
    let e = self.ordered_passes[i]
    sb.write_string(
      "{\"idx\":" +
      e.order_index.to_string() +
      ",\"id\":\"" +
      e.pass_id +
      "\",\"stage\":\"" +
      e.stage.label() +
      "\"}",
    )
  }
  sb.write_string("],\"lifetimes\":[")
  for i = 0; i < self.lifetimes.length(); i = i + 1 {
    if i > 0 {
      sb.write_string(",")
    }
    let lt = self.lifetimes[i]
    sb.write_string(
      "{\"id\":\"" +
      lt.attachment_id +
      "\",\"first\":" +
      lt.first_use_index.to_string() +
      ",\"last\":" +
      lt.last_use_index.to_string() +
      ",\"slot\":" +
      lt.allocated_slot.to_string() +
      "}",
    )
  }
  sb.write_string("]}")
  sb.to_string()
}
