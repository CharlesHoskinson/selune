///|
test "swb6_002_dirty_subtree_mul_budget_controls" {
  // Positive: dirty parent+descendants (3) + clean sibling subtree (7) in 10-node graph
  assert_eq(@v6_proofs.dirty_subtree_mul_budget(10, 3, 7), (true, 3, 0))
  // Zero dirty nodes incurs zero multiplies
  assert_eq(@v6_proofs.dirty_subtree_mul_budget(10, 0, 10), (true, 0, 0))
  // Negative control: always-dirty claiming all 10 nodes alongside 7 clean siblings
  assert_eq(@v6_proofs.dirty_subtree_mul_budget(10, 10, 7), (false, 0, 0))
  // Negative inputs refused
  assert_eq(@v6_proofs.dirty_subtree_mul_budget(-1, 0, 0), (false, 0, 0))
  assert_eq(@v6_proofs.dirty_subtree_mul_budget(10, -1, 0), (false, 0, 0))
  assert_eq(@v6_proofs.dirty_subtree_mul_budget(10, 0, -1), (false, 0, 0))
}

///|
test "swb6_008_rational_tick_advance_controls" {
  assert_eq(@v6_proofs.rational_tick_advance_checked(0, 60, 1), (true, 1, 60))
  // Pause interval (step == 0) keeps exact tick numerator
  assert_eq(@v6_proofs.rational_tick_advance_checked(120, 60, 0), (true, 120, 60))
  // Exact INT_MAX boundary succeeds
  assert_eq(
    @v6_proofs.rational_tick_advance_checked(2147483646, 1000, 1),
    (true, 2147483647, 1000),
  )
  // Negative controls: zero/negative denominator, negative tick/step, overflow
  assert_eq(@v6_proofs.rational_tick_advance_checked(0, 0, 1), (false, 0, 0))
  assert_eq(@v6_proofs.rational_tick_advance_checked(0, -60, 1), (false, 0, 0))
  assert_eq(@v6_proofs.rational_tick_advance_checked(-1, 60, 1), (false, 0, 0))
  assert_eq(@v6_proofs.rational_tick_advance_checked(10, 60, -1), (false, 0, 0))
  assert_eq(
    @v6_proofs.rational_tick_advance_checked(2147483647, 60, 1),
    (false, 0, 0),
  )
}

///|
test "swb6_010_vertex_layout_bounds_controls" {
  // Interleaved stride 32B: position [0..12), normal [12..24), uv [24..32) for 4 verts in 128B
  assert_eq(@v6_proofs.vertex_layout_bounds_checked(32, 0, 12, 4, 128), (true, 108))
  assert_eq(@v6_proofs.vertex_layout_bounds_checked(32, 24, 8, 4, 128), (true, 128))
  // Empty draw (0 vertices) reads 0 bytes
  assert_eq(@v6_proofs.vertex_layout_bounds_checked(32, 24, 8, 0, 0), (true, 0))
  // Negative control: final attribute overruns buffer by one 4B component
  assert_eq(@v6_proofs.vertex_layout_bounds_checked(32, 24, 8, 4, 124), (false, 0))
  // Negative control: attribute spills past stride
  assert_eq(@v6_proofs.vertex_layout_bounds_checked(32, 28, 8, 4, 256), (false, 0))
  // Overflowing vertex_count * stride refused
  assert_eq(
    @v6_proofs.vertex_layout_bounds_checked(65536, 0, 12, 65536, 2147483647),
    (false, 0),
  )
}

///|
test "swb6_014_procedural_mesh_budget_controls" {
  assert_eq(@v6_proofs.procedural_mesh_budget_checked(1, 1, 4), (true, 4))
  assert_eq(@v6_proofs.procedural_mesh_budget_checked(32, 16, 1024), (true, 561))
  // Negative controls: zero/negative segments, over-budget, product overflow
  assert_eq(@v6_proofs.procedural_mesh_budget_checked(0, 16, 1024), (false, 0))
  assert_eq(@v6_proofs.procedural_mesh_budget_checked(16, 0, 1024), (false, 0))
  assert_eq(@v6_proofs.procedural_mesh_budget_checked(-4, 8, 1024), (false, 0))
  assert_eq(@v6_proofs.procedural_mesh_budget_checked(16, 16, 288), (false, 0))
  assert_eq(@v6_proofs.procedural_mesh_budget_checked(16, 16, 289), (true, 289))
  assert_eq(
    @v6_proofs.procedural_mesh_budget_checked(65536, 65536, 2147483647),
    (false, 0),
  )
}

///|
test "swb6_019_material_uv_slot_admission_controls" {
  assert_true(@v6_proofs.material_uv_slot_admitted(0, 1, true))
  assert_true(@v6_proofs.material_uv_slot_admitted(1, 2, true))
  // Negative control: TEXCOORD_1 requested on mesh providing only TEXCOORD_0
  assert_false(@v6_proofs.material_uv_slot_admitted(1, 1, true))
  // Negative control: unsupported extension refused fail-closed
  assert_false(@v6_proofs.material_uv_slot_admitted(0, 2, false))
  // Negative / empty UV sets refused
  assert_false(@v6_proofs.material_uv_slot_admitted(-1, 2, true))
  assert_false(@v6_proofs.material_uv_slot_admitted(0, 0, true))
}

///|
test "swb6_021_texture_unit_budget_controls" {
  // WebGL2 16-fragment baseline + 2 vertex deformation textures (joint + morph)
  assert_eq(@v6_proofs.texture_unit_budget_checked(16, 2, 16, 16, 32), (true, 18))
  assert_eq(@v6_proofs.texture_unit_budget_checked(0, 0, 16, 16, 32), (true, 0))
  // Negative controls: +1 over fragment, vertex, combined, and INT_MAX addition overflow
  assert_eq(@v6_proofs.texture_unit_budget_checked(17, 2, 16, 16, 32), (false, 0))
  assert_eq(@v6_proofs.texture_unit_budget_checked(16, 17, 16, 16, 32), (false, 0))
  assert_eq(@v6_proofs.texture_unit_budget_checked(16, 16, 16, 16, 24), (false, 0))
  assert_eq(
    @v6_proofs.texture_unit_budget_checked(
      2000000000, 2000000000, 2147483647, 2147483647, 2147483647,
    ),
    (false, 0),
  )
  assert_eq(@v6_proofs.texture_unit_budget_checked(-1, 2, 16, 16, 32), (false, 0))
}

///|
test "swb6_034_light_ubo_record_offset_controls" {
  // Canonical 32-byte header + 64 x 80-byte records = 5152 bytes total
  assert_eq(@v6_proofs.light_ubo_record_offset_checked(0), (true, 32))
  assert_eq(@v6_proofs.light_ubo_record_offset_checked(1), (true, 112))
  assert_eq(@v6_proofs.light_ubo_record_offset_checked(63), (true, 5072))
  // Negative controls: out-of-range indices rejected
  assert_eq(@v6_proofs.light_ubo_record_offset_checked(-1), (false, 0))
  assert_eq(@v6_proofs.light_ubo_record_offset_checked(64), (false, 0))
  assert_eq(@v6_proofs.light_ubo_record_offset_checked(2147483647), (false, 0))
}

///|
test "swb6_038_shader_stage_dependency_controls" {
  assert_true(@v6_proofs.shader_stage_dependency_valid(0, 0, 0))
  assert_true(@v6_proofs.shader_stage_dependency_valid(0, 1, 0))
  assert_true(@v6_proofs.shader_stage_dependency_valid(1, 1, 0))
  assert_true(@v6_proofs.shader_stage_dependency_valid(1, 1, 1))
  assert_true(@v6_proofs.shader_stage_dependency_valid(2, 2, 0))
  // Negative controls: derivatives outside fragment, backward frag->vert, cross-compute, bad tags
  assert_false(@v6_proofs.shader_stage_dependency_valid(0, 0, 1))
  assert_false(@v6_proofs.shader_stage_dependency_valid(0, 1, 1))
  assert_false(@v6_proofs.shader_stage_dependency_valid(1, 0, 1))
  assert_false(@v6_proofs.shader_stage_dependency_valid(1, 0, 0))
  assert_false(@v6_proofs.shader_stage_dependency_valid(2, 2, 1))
  assert_false(@v6_proofs.shader_stage_dependency_valid(0, 2, 0))
  assert_false(@v6_proofs.shader_stage_dependency_valid(1, 1, 2))
  assert_false(@v6_proofs.shader_stage_dependency_valid(-1, 1, 0))
}

///|
test "swb6_042_pipeline_cache_key_match_controls" {
  assert_true(@v6_proofs.pipeline_cache_key_match(true, true, true, true, true))
  // Individual one-premise drop controls: every structural field is required
  assert_false(@v6_proofs.pipeline_cache_key_match(false, true, true, true, true))
  assert_false(@v6_proofs.pipeline_cache_key_match(true, false, true, true, true))
  assert_false(@v6_proofs.pipeline_cache_key_match(true, true, false, true, true))
  assert_false(@v6_proofs.pipeline_cache_key_match(true, true, true, false, true))
  assert_false(@v6_proofs.pipeline_cache_key_match(true, true, true, true, false))
}

///|
test "swb6_046_light_selection_cap_controls" {
  assert_eq(@v6_proofs.light_selection_cap_checked(0), (true, 0, 0))
  assert_eq(@v6_proofs.light_selection_cap_checked(64), (true, 64, 0))
  // SWB6-046 65-light boundary: 64 selected + 1 overflow
  assert_eq(@v6_proofs.light_selection_cap_checked(65), (true, 64, 1))
  assert_eq(@v6_proofs.light_selection_cap_checked(100), (true, 64, 36))
  // Negative count rejected
  assert_eq(@v6_proofs.light_selection_cap_checked(-1), (false, 0, 0))
  assert_eq(@v6_proofs.light_selection_cap_checked(-2147483648), (false, 0, 0))
}

///|
test "swb6_053_shadow_layer_span_alloc_controls" {
  // Disjoint sequential allocations inside 16-layer depth array
  assert_eq(@v6_proofs.shadow_layer_span_alloc_checked(0, 4, 16), (true, 0, 4))
  assert_eq(@v6_proofs.shadow_layer_span_alloc_checked(4, 1, 16), (true, 4, 5))
  assert_eq(@v6_proofs.shadow_layer_span_alloc_checked(5, 6, 16), (true, 5, 11))
  // SWB6-053 negative control: 5 layers left, 6-face point light refused (no partial alloc)
  assert_eq(@v6_proofs.shadow_layer_span_alloc_checked(11, 6, 16), (false, 0, 0))
  // Exact fit (6 layers left, 6 requested) succeeds
  assert_eq(@v6_proofs.shadow_layer_span_alloc_checked(10, 6, 16), (true, 10, 16))
  // Overflowing addition near INT_MAX refused cleanly
  assert_eq(
    @v6_proofs.shadow_layer_span_alloc_checked(2147483642, 6, 2147483647),
    (false, 0, 0),
  )
  // Invalid zero/negative request or negative used refused
  assert_eq(@v6_proofs.shadow_layer_span_alloc_checked(0, 0, 16), (false, 0, 0))
  assert_eq(@v6_proofs.shadow_layer_span_alloc_checked(-1, 1, 16), (false, 0, 0))
}

///|
test "swb6_073_gltf_accessor_bounds_controls" {
  // Tightly packed (byte_stride == 0)
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(64, 0, 100, 12, 1264),
    (true, 1264),
  )
  // Strided (byte_stride == 32 >= elem_bytes == 12)
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(16, 32, 4, 12, 128),
    (true, 124),
  )
  // Empty count == 0 at valid offset
  assert_eq(@v6_proofs.gltf_accessor_bounds_checked(128, 0, 0, 12, 128), (true, 128))
  // Negative controls: 1-byte overrun, stride < elem_bytes, negative lengths, overflow
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(64, 0, 100, 12, 1263),
    (false, 0),
  )
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(0, 8, 4, 12, 128),
    (false, 0),
  )
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(-1, 0, 4, 12, 128),
    (false, 0),
  )
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(0, -12, 4, 12, 128),
    (false, 0),
  )
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(0, 0, -1, 12, 128),
    (false, 0),
  )
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(0, 0, 4, 0, 128),
    (false, 0),
  )
  assert_eq(
    @v6_proofs.gltf_accessor_bounds_checked(0, 1048576, 4096, 12, 2147483647),
    (false, 0),
  )
}
