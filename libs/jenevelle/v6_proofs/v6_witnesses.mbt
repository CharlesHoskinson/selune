///|
/// Positive reachability witnesses and one-premise drop negative controls for
/// all 12 `v6_proofs` production kernels (`SWB6-002`, `SWB6-008`, `SWB6-010`,
/// `SWB6-014`, `SWB6-019`, `SWB6-021`, `SWB6-034`, `SWB6-038`, `SWB6-042`,
/// `SWB6-046`, `SWB6-053`, `SWB6-073`).
/// Discharged under BOTH the default mathematical-Int prelude and
/// `prelude_proof_machine_int`.

///|
fn wit_dirty_subtree_mul_budget_positive() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok, dirty_muls, clean_muls) = dirty_subtree_mul_budget(10, 3, 7)
  ok && dirty_muls == 3 && clean_muls == 0
}

///|
fn drop_dirty_subtree_over_total() -> Bool where {
  proof_ensure: res => !res,
} {
  // Always-dirty fault claiming all 10 nodes dirty alongside 7 clean siblings
  let (ok, _, _) = dirty_subtree_mul_budget(10, 10, 7)
  ok
}

///|
fn drop_dirty_subtree_negative_dirty() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = dirty_subtree_mul_budget(10, -1, 5)
  ok
}

///|
fn wit_rational_tick_advance_and_pause() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok1, num1, den1) = rational_tick_advance_checked(12, 60, 1)
  let (ok2, num2, den2) = rational_tick_advance_checked(13, 60, 0)
  ok1 && num1 == 13 && den1 == 60 && ok2 && num2 == 13 && den2 == 60
}

///|
fn drop_rational_tick_zero_den() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = rational_tick_advance_checked(0, 0, 1)
  ok
}

///|
fn drop_rational_tick_negative_den() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = rational_tick_advance_checked(0, -60, 1)
  ok
}

///|
fn drop_rational_tick_overflow() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = rational_tick_advance_checked(2147483647, 60, 1)
  ok
}

///|
fn wit_vertex_layout_bounds_positive() -> Bool where {
  proof_ensure: res => res,
} {
  // Stride 32B, UV attribute at offset 24B (8B vec2<f32>), 4 vertices in 128B buffer
  let (ok, end_byte) = vertex_layout_bounds_checked(32, 24, 8, 4, 128)
  ok && end_byte == 128
}

///|
fn drop_vertex_layout_overruns_buffer() -> Bool where {
  proof_ensure: res => !res,
} {
  // Final attribute overruns 124B buffer by 4 bytes (1 float component)
  let (ok, _) = vertex_layout_bounds_checked(32, 24, 8, 4, 124)
  ok
}

///|
fn drop_vertex_layout_exceeds_stride() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = vertex_layout_bounds_checked(32, 28, 8, 4, 256)
  ok
}

///|
fn wit_procedural_mesh_budget_positive() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok, verts) = procedural_mesh_budget_checked(16, 8, 256)
  ok && verts == 153
}

///|
fn drop_procedural_mesh_zero_segments() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = procedural_mesh_budget_checked(0, 8, 256)
  ok
}

///|
fn drop_procedural_mesh_over_budget() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = procedural_mesh_budget_checked(16, 16, 256)
  ok
}

///|
fn drop_procedural_mesh_overflow_product() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = procedural_mesh_budget_checked(65536, 65536, 2147483647)
  ok
}

///|
fn wit_material_uv_slot_admitted_positive() -> Bool where {
  proof_ensure: res => res,
} {
  material_uv_slot_admitted(0, 2, true) &&
  material_uv_slot_admitted(1, 2, true)
}

///|
fn drop_material_uv_slot_missing_texcoord1() -> Bool where {
  proof_ensure: res => !res,
} {
  // SWB6-019 negative control: TEXCOORD_1 requested when only TEXCOORD_0 exists
  material_uv_slot_admitted(1, 1, true)
}

///|
fn drop_material_uv_slot_unsupported_ext() -> Bool where {
  proof_ensure: res => !res,
} {
  material_uv_slot_admitted(0, 2, false)
}

///|
fn wit_texture_unit_budget_positive() -> Bool where {
  proof_ensure: res => res,
} {
  // 16-unit fragment floor + 2 vertex deformation textures (joint + morph) <= 32 combined
  let (ok, combined) = texture_unit_budget_checked(16, 2, 16, 16, 32)
  ok && combined == 18
}

///|
fn drop_texture_unit_frag_exceeded() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = texture_unit_budget_checked(17, 2, 16, 16, 32)
  ok
}

///|
fn drop_texture_unit_vert_exceeded() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = texture_unit_budget_checked(16, 17, 16, 16, 32)
  ok
}

///|
fn drop_texture_unit_combined_exceeded() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = texture_unit_budget_checked(16, 16, 16, 16, 24)
  ok
}

///|
fn drop_texture_unit_combined_overflow() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = texture_unit_budget_checked(
    2000000000, 2000000000, 2147483647, 2147483647, 2147483647,
  )
  ok
}

///|
fn wit_light_ubo_record_offset_endpoints() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok0, off0) = light_ubo_record_offset_checked(0)
  let (ok63, off63) = light_ubo_record_offset_checked(63)
  ok0 && off0 == 32 && ok63 && off63 == 5072 && off63 + 80 == 5152
}

///|
fn drop_light_ubo_record_index_negative() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = light_ubo_record_offset_checked(-1)
  ok
}

///|
fn drop_light_ubo_record_index_64() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = light_ubo_record_offset_checked(64)
  ok
}

///|
fn wit_shader_stage_dependency_valid_positive() -> Bool where {
  proof_ensure: res => res,
} {
  shader_stage_dependency_valid(0, 0, 0) &&
  shader_stage_dependency_valid(0, 1, 0) &&
  shader_stage_dependency_valid(1, 1, 0) &&
  shader_stage_dependency_valid(1, 1, 1) &&
  shader_stage_dependency_valid(2, 2, 0)
}

///|
fn drop_shader_stage_derivative_in_vertex() -> Bool where {
  proof_ensure: res => !res,
} {
  shader_stage_dependency_valid(0, 0, 1)
}

///|
fn drop_shader_stage_fragment_derivative_to_vertex() -> Bool where {
  proof_ensure: res => !res,
} {
  // SWB6-038 negative control: fragment screen-space derivative linked to vertex output
  shader_stage_dependency_valid(1, 0, 1)
}

///|
fn drop_shader_stage_derivative_in_compute() -> Bool where {
  proof_ensure: res => !res,
} {
  shader_stage_dependency_valid(2, 2, 1)
}

///|
fn wit_pipeline_cache_key_match_positive() -> Bool where {
  proof_ensure: res => res,
} {
  pipeline_cache_key_match(true, true, true, true, true)
}

///|
fn drop_pipeline_cache_ir_diff() -> Bool where {
  proof_ensure: res => !res,
} {
  pipeline_cache_key_match(false, true, true, true, true)
}

///|
fn drop_pipeline_cache_layout_diff() -> Bool where {
  proof_ensure: res => !res,
} {
  pipeline_cache_key_match(true, false, true, true, true)
}

///|
fn drop_pipeline_cache_format_diff() -> Bool where {
  proof_ensure: res => !res,
} {
  pipeline_cache_key_match(true, true, false, true, true)
}

///|
fn drop_pipeline_cache_samples_diff() -> Bool where {
  proof_ensure: res => !res,
} {
  pipeline_cache_key_match(true, true, true, false, true)
}

///|
fn drop_pipeline_cache_gen_diff() -> Bool where {
  proof_ensure: res => !res,
} {
  pipeline_cache_key_match(true, true, true, true, false)
}

///|
fn wit_light_selection_cap_positive() -> Bool where {
  proof_ensure: res => res,
} {
  let (ok1, sel1, ov1) = light_selection_cap_checked(64)
  let (ok2, sel2, ov2) = light_selection_cap_checked(65)
  ok1 && sel1 == 64 && ov1 == 0 && ok2 && sel2 == 64 && ov2 == 1
}

///|
fn drop_light_selection_negative_count() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = light_selection_cap_checked(-1)
  ok
}

///|
fn wit_shadow_layer_span_alloc_positive() -> Bool where {
  proof_ensure: res => res,
} {
  // 4 cascades [0,4) + 1 spot [4,5) + 6-face point light [5,11) inside 16-layer budget
  let (ok1, s1, e1) = shadow_layer_span_alloc_checked(0, 4, 16)
  let (ok2, s2, e2) = shadow_layer_span_alloc_checked(e1, 1, 16)
  let (ok3, s3, e3) = shadow_layer_span_alloc_checked(e2, 6, 16)
  ok1 && s1 == 0 && e1 == 4 &&
  ok2 && s2 == 4 && e2 == 5 &&
  ok3 && s3 == 5 && e3 == 11
}

///|
fn drop_shadow_layer_point6_with_5_remaining() -> Bool where {
  proof_ensure: res => !res,
} {
  // SWB6-053 negative control: 5 layers remaining (16 - 11 = 5), 6-face point shadow refused
  let (ok, _, _) = shadow_layer_span_alloc_checked(11, 6, 16)
  ok
}

///|
fn drop_shadow_layer_zero_request() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _, _) = shadow_layer_span_alloc_checked(0, 0, 16)
  ok
}

///|
fn wit_gltf_accessor_bounds_packed_and_strided() -> Bool where {
  proof_ensure: res => res,
} {
  // Tightly packed VEC3<f32> (12B * 100 at offset 64 => end 1264)
  let (ok1, end1) = gltf_accessor_bounds_checked(64, 0, 100, 12, 1264)
  // Strided VEC3<f32> (stride 32B, 4 elements at offset 16 => 16 + 3*32 + 12 = 124)
  let (ok2, end2) = gltf_accessor_bounds_checked(16, 32, 4, 12, 128)
  ok1 && end1 == 1264 && ok2 && end2 == 124
}

///|
fn drop_gltf_accessor_overruns_buffer() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = gltf_accessor_bounds_checked(64, 0, 100, 12, 1263)
  ok
}

///|
fn drop_gltf_accessor_stride_smaller_than_elem() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = gltf_accessor_bounds_checked(0, 8, 4, 12, 128)
  ok
}

///|
fn drop_gltf_accessor_overflow_span() -> Bool where {
  proof_ensure: res => !res,
} {
  let (ok, _) = gltf_accessor_bounds_checked(0, 1048576, 4096, 12, 2147483647)
  ok
}

///|
fn init {
  let _ = wit_dirty_subtree_mul_budget_positive()
  let _ = drop_dirty_subtree_over_total()
  let _ = drop_dirty_subtree_negative_dirty()
  let _ = wit_rational_tick_advance_and_pause()
  let _ = drop_rational_tick_zero_den()
  let _ = drop_rational_tick_negative_den()
  let _ = drop_rational_tick_overflow()
  let _ = wit_vertex_layout_bounds_positive()
  let _ = drop_vertex_layout_overruns_buffer()
  let _ = drop_vertex_layout_exceeds_stride()
  let _ = wit_procedural_mesh_budget_positive()
  let _ = drop_procedural_mesh_zero_segments()
  let _ = drop_procedural_mesh_over_budget()
  let _ = drop_procedural_mesh_overflow_product()
  let _ = wit_material_uv_slot_admitted_positive()
  let _ = drop_material_uv_slot_missing_texcoord1()
  let _ = drop_material_uv_slot_unsupported_ext()
  let _ = wit_texture_unit_budget_positive()
  let _ = drop_texture_unit_frag_exceeded()
  let _ = drop_texture_unit_vert_exceeded()
  let _ = drop_texture_unit_combined_exceeded()
  let _ = drop_texture_unit_combined_overflow()
  let _ = wit_light_ubo_record_offset_endpoints()
  let _ = drop_light_ubo_record_index_negative()
  let _ = drop_light_ubo_record_index_64()
  let _ = wit_shader_stage_dependency_valid_positive()
  let _ = drop_shader_stage_derivative_in_vertex()
  let _ = drop_shader_stage_fragment_derivative_to_vertex()
  let _ = drop_shader_stage_derivative_in_compute()
  let _ = wit_pipeline_cache_key_match_positive()
  let _ = drop_pipeline_cache_ir_diff()
  let _ = drop_pipeline_cache_layout_diff()
  let _ = drop_pipeline_cache_format_diff()
  let _ = drop_pipeline_cache_samples_diff()
  let _ = drop_pipeline_cache_gen_diff()
  let _ = wit_light_selection_cap_positive()
  let _ = drop_light_selection_negative_count()
  let _ = wit_shadow_layer_span_alloc_positive()
  let _ = drop_shadow_layer_point6_with_5_remaining()
  let _ = drop_shadow_layer_zero_request()
  let _ = wit_gltf_accessor_bounds_packed_and_strided()
  let _ = drop_gltf_accessor_overruns_buffer()
  let _ = drop_gltf_accessor_stride_smaller_than_elem()
  let _ = drop_gltf_accessor_overflow_span()
}
