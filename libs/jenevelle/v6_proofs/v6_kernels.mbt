///|
/// Formally verified pure-Int production kernels for Jenevelle v6
/// (`libs/jenevelle/v6_proofs/v6_kernels.mbt`), covering all 12 L2 requirements
/// in `design.md`: `SWB6-002`, `SWB6-008`, `SWB6-010`, `SWB6-014`, `SWB6-019`,
/// `SWB6-021`, `SWB6-034`, `SWB6-038`, `SWB6-042`, `SWB6-046`, `SWB6-053`,
/// and `SWB6-073`.
/// Discharged via `moon prove` under BOTH the default mathematical-Int prelude
/// and 32-bit `prelude_proof_machine_int`.

///|
/// `SWB6-002`: Dirty subtree matrix recomputation budget.
/// Verifies that dirty propagation touches strictly `dirty_nodes` and that
/// `clean_siblings` incur `0` matrix multiplications within `total_nodes`.
pub fn dirty_subtree_mul_budget(
  total_nodes : Int,
  dirty_nodes : Int,
  clean_siblings : Int,
) -> (Bool, Int, Int) where {
  proof_ensure: res => {
    match res {
      (ok, dirty_muls, clean_sibling_muls) =>
        if ok {
          dirty_subtree_mul_budget_result_valid(
            total_nodes, dirty_nodes, clean_siblings, dirty_muls, clean_sibling_muls,
          )
        } else {
          dirty_muls == 0 &&
          clean_sibling_muls == 0 &&
          !dirty_subtree_inputs_valid(total_nodes, dirty_nodes, clean_siblings)
        }
    }
  },
} {
  if total_nodes < 0 ||
    total_nodes > 2147483647 ||
    dirty_nodes < 0 ||
    clean_siblings < 0 ||
    dirty_nodes > total_nodes {
    (false, 0, 0)
  } else if clean_siblings <= total_nodes - dirty_nodes {
    (true, dirty_nodes, 0)
  } else {
    (false, 0, 0)
  }
}

///|
/// `SWB6-008`: Checked deterministic rational frame-time increment.
/// Advances `tick_num / tick_den` by `step / tick_den`, preserving `tick_den`
/// and rejecting zero/negative denominators, negative ticks/steps, or 32-bit overflow.
pub fn rational_tick_advance_checked(
  tick_num : Int,
  tick_den : Int,
  step : Int,
) -> (Bool, Int, Int) where {
  proof_ensure: res => {
    match res {
      (ok, next_num, next_den) =>
        if ok {
          rational_tick_advance_result_valid(
            tick_num, tick_den, step, next_num, next_den,
          )
        } else {
          next_num == 0 &&
          next_den == 0 &&
          !rational_tick_inputs_valid(tick_num, tick_den, step)
        }
    }
  },
} {
  if tick_num < 0 ||
    tick_num > 2147483647 ||
    tick_den <= 0 ||
    tick_den > 2147483647 ||
    step < 0 {
    (false, 0, 0)
  } else if step <= 2147483647 - tick_num {
    (true, tick_num + step, tick_den)
  } else {
    (false, 0, 0)
  }
}

///|
/// `SWB6-010`: Checked interleaved vertex attribute layout bounds.
/// Guarantees `offset + elem_bytes <= stride` and that the final interleaved
/// vertex attribute end byte `(vertex_count - 1) * stride + offset + elem_bytes`
/// never overruns `buffer_bytes` or overflows 32-bit signed integers.
pub fn vertex_layout_bounds_checked(
  stride : Int,
  offset : Int,
  elem_bytes : Int,
  vertex_count : Int,
  buffer_bytes : Int,
) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (ok, end_byte) =>
        if ok {
          vertex_layout_bounds_result_valid(
            stride, offset, elem_bytes, vertex_count, buffer_bytes, end_byte,
          )
        } else {
          end_byte == 0 &&
          !vertex_layout_bounds_valid(
            stride, offset, elem_bytes, vertex_count, buffer_bytes,
          )
        }
    }
  },
} {
  if stride <= 0 ||
    stride > 2147483647 ||
    elem_bytes <= 0 ||
    elem_bytes > stride ||
    offset < 0 ||
    vertex_count < 0 ||
    vertex_count > 2147483647 ||
    buffer_bytes < 0 ||
    buffer_bytes > 2147483647 {
    (false, 0)
  } else if offset > stride - elem_bytes {
    (false, 0)
  } else if vertex_count == 0 {
    (true, 0)
  } else {
    let first_end = offset + elem_bytes
    if first_end > buffer_bytes {
      (false, 0)
    } else {
      let rem = buffer_bytes - first_end
      let last_index = vertex_count - 1
      if last_index <= rem / stride {
        let span_before_last = last_index * stride
        (true, span_before_last + first_end)
      } else {
        (false, 0)
      }
    }
  }
}

///|
/// `SWB6-014`: Checked procedural primitive grid vertex budget.
/// Rejects negative or zero segment counts, overflow, or vertex totals
/// `(segments_u + 1) * (segments_v + 1)` exceeding `max_verts`.
pub fn procedural_mesh_budget_checked(
  segments_u : Int,
  segments_v : Int,
  max_verts : Int,
) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (ok, vertex_count) =>
        if ok {
          procedural_mesh_budget_result_valid(
            segments_u, segments_v, max_verts, vertex_count,
          )
        } else {
          vertex_count == 0 &&
          !procedural_mesh_budget_valid(segments_u, segments_v, max_verts)
        }
    }
  },
} {
  if segments_u <= 0 ||
    segments_u > 2147483646 ||
    segments_v <= 0 ||
    segments_v > 2147483646 ||
    max_verts <= 0 ||
    max_verts > 2147483647 {
    (false, 0)
  } else {
    let cols = segments_u + 1
    let rows = segments_v + 1
    if cols <= max_verts / rows {
      (true, cols * rows)
    } else {
      (false, 0)
    }
  }
}

///|
/// `SWB6-019`: Fail-closed material UV slot and extension admission gate.
/// Admits only when `ext_supported` holds and `0 <= required_uv_set < available_uv_sets`.
pub fn material_uv_slot_admitted(
  required_uv_set : Int,
  available_uv_sets : Int,
  ext_supported : Bool,
) -> Bool where {
  proof_ensure: res => {
    res ==
    material_uv_slot_admitted_spec(
      required_uv_set, available_uv_sets, ext_supported,
    )
  },
} {
  ext_supported && 0 <= required_uv_set && required_uv_set < available_uv_sets
}

///|
/// `SWB6-021`: Checked fragment, vertex (joint+morph textures), and combined
/// texture-unit ceiling enforcement without signed integer overflow.
pub fn texture_unit_budget_checked(
  frag_units : Int,
  vert_units : Int,
  max_frag : Int,
  max_vert : Int,
  max_combined : Int,
) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (ok, combined_units) =>
        if ok {
          texture_unit_budget_result_valid(
            frag_units, vert_units, max_frag, max_vert, max_combined, combined_units,
          )
        } else {
          combined_units == 0 &&
          !texture_unit_budget_valid(
            frag_units, vert_units, max_frag, max_vert, max_combined,
          )
        }
    }
  },
} {
  if frag_units < 0 ||
    vert_units < 0 ||
    max_frag < 0 ||
    max_frag > 2147483647 ||
    max_vert < 0 ||
    max_vert > 2147483647 ||
    max_combined < 0 ||
    max_combined > 2147483647 ||
    frag_units > max_frag ||
    vert_units > max_vert ||
    frag_units > max_combined {
    (false, 0)
  } else if vert_units <= max_combined - frag_units {
    (true, frag_units + vert_units)
  } else {
    (false, 0)
  }
}

///|
/// `SWB6-034`: Canonical cross-backend Light UBO record offset kernel.
/// Enforces the 32-byte header + 64 x 80-byte record ABI (`32 + light_index * 80`,
/// record 0 at `32`, record 63 at `5072`, total block size `5152` bytes).
pub fn light_ubo_record_offset_checked(light_index : Int) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (ok, byte_offset) =>
        if ok {
          light_ubo_record_offset_result_valid(light_index, byte_offset)
        } else {
          byte_offset == 0 && !light_ubo_index_valid(light_index)
        }
    }
  },
} {
  if light_index < 0 || light_index >= 64 {
    (false, 0)
  } else {
    (true, 32 + light_index * 80)
  }
}

///|
/// `SWB6-038`: Shader stage dependency and screen-space derivative admission gate.
/// Stage codes: `0` = vertex, `1` = fragment, `2` = compute.
/// Screen-space derivatives (`uses_derivative == 1`) are admitted strictly in
/// fragment stage (`producer_stage == 1 && consumer_stage == 1`), never vertex (`0`)
/// or compute (`2`); non-derivative links allow same-stage or `0 -> 1` varyings.
pub fn shader_stage_dependency_valid(
  producer_stage : Int,
  consumer_stage : Int,
  uses_derivative : Int,
) -> Bool where {
  proof_ensure: res => {
    res ==
    shader_stage_dependency_valid_spec(
      producer_stage, consumer_stage, uses_derivative,
    )
  },
} {
  let prod_ok = producer_stage == 0 ||
    producer_stage == 1 ||
    producer_stage == 2
  let cons_ok = consumer_stage == 0 ||
    consumer_stage == 1 ||
    consumer_stage == 2
  let deriv_ok = uses_derivative == 0 || uses_derivative == 1
  if !prod_ok || !cons_ok || !deriv_ok {
    false
  } else if uses_derivative == 1 {
    producer_stage == 1 && consumer_stage == 1
  } else {
    producer_stage == consumer_stage ||
    (producer_stage == 0 && consumer_stage == 1)
  }
}

///|
/// `SWB6-042`: Structural pipeline variant cache identity check.
/// Reuse requires all five structural equality predicates (IR descriptor,
/// binding layout, attachment formats, sample count, and device generation);
/// hash equality alone is insufficient.
pub fn pipeline_cache_key_match(
  ir_eq : Bool,
  layout_eq : Bool,
  format_eq : Bool,
  samples_eq : Bool,
  gen_eq : Bool,
) -> Bool where {
  proof_ensure: res => {
    res ==
    pipeline_cache_key_match_spec(
      ir_eq, layout_eq, format_eq, samples_eq, gen_eq,
    )
  },
} {
  ir_eq && layout_eq && format_eq && samples_eq && gen_eq
}

///|
/// `SWB6-046`: Deterministic 64-light selection cap and overflow count kernel.
/// Proves `0 <= selected <= 64`, `selected + overflow == candidate_count`,
/// and rejects negative candidate counts.
pub fn light_selection_cap_checked(
  candidate_count : Int,
) -> (Bool, Int, Int) where {
  proof_ensure: res => {
    match res {
      (ok, selected, overflow) =>
        if ok {
          light_selection_cap_result_valid(candidate_count, selected, overflow)
        } else {
          selected == 0 &&
          overflow == 0 &&
          !light_selection_inputs_valid(candidate_count)
        }
    }
  },
} {
  if candidate_count < 0 || candidate_count > 2147483647 {
    (false, 0, 0)
  } else if candidate_count <= 64 {
    (true, candidate_count, 0)
  } else {
    (true, 64, candidate_count - 64)
  }
}

///|
/// `SWB6-053`: Checked shadow depth-array layer span allocator.
/// Allocates disjoint live span `[used_layers, used_layers + requested_layers)`
/// inside `budget_layers` and refuses partial allocation when remaining layers
/// are insufficient (e.g., degrading a 6-face point shadow when 5 layers remain).
pub fn shadow_layer_span_alloc_checked(
  used_layers : Int,
  requested_layers : Int,
  budget_layers : Int,
) -> (Bool, Int, Int) where {
  proof_ensure: res => {
    match res {
      (ok, span_start, span_end) =>
        if ok {
          shadow_layer_span_result_valid(
            used_layers, requested_layers, budget_layers, span_start, span_end,
          )
        } else {
          span_start == 0 &&
          span_end == 0 &&
          !shadow_layer_span_valid(
            used_layers, requested_layers, budget_layers,
          )
        }
    }
  },
} {
  if budget_layers < 0 ||
    budget_layers > 2147483647 ||
    used_layers < 0 ||
    used_layers > budget_layers ||
    requested_layers <= 0 {
    (false, 0, 0)
  } else if requested_layers <= budget_layers - used_layers {
    (true, used_layers, used_layers + requested_layers)
  } else {
    (false, 0, 0)
  }
}

///|
/// `SWB6-073`: Checked glTF accessor buffer span bounds verifier.
/// Supports tightly packed (`byte_stride == 0`) and strided (`byte_stride >= elem_bytes`)
/// accessors, proves the checked byte span never exceeds `buffer_len`, and
/// rejects negative or overflowing lengths before GPU upload.
pub fn gltf_accessor_bounds_checked(
  byte_offset : Int,
  byte_stride : Int,
  count : Int,
  elem_bytes : Int,
  buffer_len : Int,
) -> (Bool, Int) where {
  proof_ensure: res => {
    match res {
      (ok, end_byte) =>
        if ok {
          gltf_accessor_bounds_result_valid(
            byte_offset, byte_stride, count, elem_bytes, buffer_len, end_byte,
          )
        } else {
          end_byte == 0 &&
          !gltf_accessor_bounds_valid(
            byte_offset, byte_stride, count, elem_bytes, buffer_len,
          )
        }
    }
  },
} {
  if byte_offset < 0 ||
    byte_stride < 0 ||
    count < 0 ||
    count > 2147483647 ||
    elem_bytes <= 0 ||
    elem_bytes > 2147483647 ||
    buffer_len < 0 ||
    buffer_len > 2147483647 ||
    byte_offset > buffer_len {
    (false, 0)
  } else if byte_stride != 0 &&
    (byte_stride < elem_bytes || byte_stride > 2147483647) {
    (false, 0)
  } else if count == 0 {
    (true, byte_offset)
  } else {
    let rem_after_offset = buffer_len - byte_offset
    if elem_bytes > rem_after_offset {
      (false, 0)
    } else {
      let tail_budget = rem_after_offset - elem_bytes
      let last_index = count - 1
      let eff_stride = if byte_stride == 0 { elem_bytes } else { byte_stride }
      if last_index <= tail_budget / eff_stride {
        let step_bytes = last_index * eff_stride
        (true, byte_offset + step_bytes + elem_bytes)
      } else {
        (false, 0)
      }
    }
  }
}
