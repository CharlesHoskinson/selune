///|
/// Production renderer uniform/record upload orchestration (`N10-B`, Wave 2).
/// Directly calls proved kernels `@v5_proofs.align_up_checked` and
/// `@v5_proofs.checked_record_offset` (`WD-SF-008`) without duplicating
/// alignment or bounds-check guard arithmetic inline.
/// Matches frozen Wave 1 ABI descriptor `tools/jenevelle-v5-qa/shader/abi-descriptor.json`
/// (SHA-256 `3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146`).

///|
pub const V5_ABI_DESCRIPTOR_SHA256 : String = "3478f4643c87ae2f9eba3875a125a5ab0baf5de8e0557df98bba283381054146"

///|
pub const V5_MATERIAL_UBO_BYTES : Int = 256

///|
pub const V5_UV_ENTRY_BYTES : Int = 48

///|
pub const V5_UV_TABLE_MAX_ENTRIES : Int = 14

///|
pub const V5_UV_TABLE_MAX_BYTES : Int = 672

///|
pub const V5_LIGHT_RECORD_BYTES : Int = 80

///|
pub const V5_PORTABLE_UNIFORM_OFFSET_ALIGNMENT : Int = 256

///|
#derive(Eq, Debug)
pub(all) struct ArenaUploadSlot {
  kind : String
  index : Int
  byte_offset : Int
  record_bytes : Int
  aligned_stride : Int
  renderer_generation : Int
}

///|
#derive(Eq, Debug)
pub(all) struct FrameUploadOrchestrationPlan {
  frame : FrameInput
  abi_descriptor_sha256 : String
  min_ubo_alignment : Int
  arena_capacity_bytes : Int
  material_slots : Array[ArenaUploadSlot]
  uv_table_slots : Array[ArenaUploadSlot]
  light_slots : Array[ArenaUploadSlot]
  total_arena_bytes_used : Int
}

///|
#derive(Eq, Debug)
pub(all) enum UploadOrchestrationError {
  InvalidFrame(FrameValidationError)
  InvalidCount(kind~ : String, count~ : Int)
  UvEntryCountOutOfRange(Int)
  AlignmentRejected(kind~ : String, record_bytes~ : Int, align~ : Int, limit~ : Int)
  OffsetRejected(kind~ : String, index~ : Int, base~ : Int, stride~ : Int, record_bytes~ : Int, cap~ : Int)
}

///|
/// Production uniform stride computation delegating directly to
/// `@v5_proofs.align_up_checked` (`WD-SF-008`).
pub fn compute_aligned_uniform_stride(
  kind : String,
  record_bytes : Int,
  observed_min_alignment : Int,
  arena_capacity_bytes : Int,
) -> Result[Int, UploadOrchestrationError] {
  let (admit, aligned) = @v5_proofs.align_up_checked(
    record_bytes,
    observed_min_alignment,
    arena_capacity_bytes,
  )
  if !admit {
    return Err(
      AlignmentRejected(
        kind~,
        record_bytes~,
        align=observed_min_alignment,
        limit=arena_capacity_bytes,
      ),
    )
  }
  Ok(aligned)
}

///|
/// Production record byte-offset computation delegating directly to
/// `@v5_proofs.checked_record_offset` (`WD-SF-008`).
pub fn compute_upload_record_offset(
  kind : String,
  base_offset : Int,
  index : Int,
  aligned_stride : Int,
  record_bytes : Int,
  arena_capacity_bytes : Int,
) -> Result[Int, UploadOrchestrationError] {
  let (admit, offset) = @v5_proofs.checked_record_offset(
    base_offset,
    index,
    aligned_stride,
    record_bytes,
    arena_capacity_bytes,
  )
  if !admit {
    return Err(
      OffsetRejected(
        kind~,
        index~,
        base=base_offset,
        stride=aligned_stride,
        record_bytes~,
        cap=arena_capacity_bytes,
      ),
    )
  }
  Ok(offset)
}

///|
/// Orchestrates the per-frame GPU uniform upload arena for materials (256 B UBO),
/// per-material bounded UV tables (up to 14 x 48 B = 672 B), and punctual light
/// records (80 B packed array inside an aligned light UBO block), calling
/// `@v5_proofs.align_up_checked` and `@v5_proofs.checked_record_offset` directly
/// at every stride and record placement boundary.
pub fn orchestrate_frame_upload_plan(
  frame : FrameInput,
  material_count : Int,
  uv_entries_per_material : Int,
  light_count : Int,
  observed_min_ubo_alignment : Int,
  arena_capacity_bytes : Int,
) -> Result[FrameUploadOrchestrationPlan, UploadOrchestrationError] {
  match validate_frame_input(frame) {
    Err(e) => return Err(InvalidFrame(e))
    Ok(_) => ()
  }
  if material_count < 0 {
    return Err(InvalidCount(kind="material", count=material_count))
  }
  if light_count < 0 {
    return Err(InvalidCount(kind="light", count=light_count))
  }
  if uv_entries_per_material < 0 || uv_entries_per_material > V5_UV_TABLE_MAX_ENTRIES {
    return Err(UvEntryCountOutOfRange(uv_entries_per_material))
  }

  let material_slots : Array[ArenaUploadSlot] = []
  let uv_table_slots : Array[ArenaUploadSlot] = []
  let light_slots : Array[ArenaUploadSlot] = []
  let mut cursor = 0

  // 1. Material UBO dynamic slots (256 B each, aligned to observed_min_ubo_alignment)
  if material_count > 0 {
    let (stride_ok, mat_stride) = @v5_proofs.align_up_checked(
      V5_MATERIAL_UBO_BYTES,
      observed_min_ubo_alignment,
      arena_capacity_bytes,
    )
    if !stride_ok {
      return Err(
        AlignmentRejected(
          kind="material_ubo",
          record_bytes=V5_MATERIAL_UBO_BYTES,
          align=observed_min_ubo_alignment,
          limit=arena_capacity_bytes,
        ),
      )
    }
    for i = 0; i < material_count; i = i + 1 {
      let (off_ok, off) = @v5_proofs.checked_record_offset(
        cursor,
        i,
        mat_stride,
        V5_MATERIAL_UBO_BYTES,
        arena_capacity_bytes,
      )
      if !off_ok {
        return Err(
          OffsetRejected(
            kind="material_ubo",
            index=i,
            base=cursor,
            stride=mat_stride,
            record_bytes=V5_MATERIAL_UBO_BYTES,
            cap=arena_capacity_bytes,
          ),
        )
      }
      material_slots.push({
        kind: "material_ubo",
        index: i,
        byte_offset: off,
        record_bytes: V5_MATERIAL_UBO_BYTES,
        aligned_stride: mat_stride,
        renderer_generation: frame.renderer_generation,
      })
    }
    let last_mat = material_slots[material_slots.length() - 1]
    cursor = last_mat.byte_offset + last_mat.record_bytes
  }

  // 2. Per-material bounded UV UBO dynamic slots (48 B x uv_entries_per_material <= 672 B)
  if material_count > 0 && uv_entries_per_material > 0 {
    let uv_table_bytes = uv_entries_per_material * V5_UV_ENTRY_BYTES
    let (base_ok, uv_base) = @v5_proofs.align_up_checked(
      cursor,
      observed_min_ubo_alignment,
      arena_capacity_bytes,
    )
    if !base_ok {
      return Err(
        AlignmentRejected(
          kind="uv_table_base",
          record_bytes=cursor,
          align=observed_min_ubo_alignment,
          limit=arena_capacity_bytes,
        ),
      )
    }
    let (stride_ok, uv_stride) = @v5_proofs.align_up_checked(
      uv_table_bytes,
      observed_min_ubo_alignment,
      arena_capacity_bytes,
    )
    if !stride_ok {
      return Err(
        AlignmentRejected(
          kind="uv_table_stride",
          record_bytes=uv_table_bytes,
          align=observed_min_ubo_alignment,
          limit=arena_capacity_bytes,
        ),
      )
    }
    for i = 0; i < material_count; i = i + 1 {
      let (off_ok, off) = @v5_proofs.checked_record_offset(
        uv_base,
        i,
        uv_stride,
        uv_table_bytes,
        arena_capacity_bytes,
      )
      if !off_ok {
        return Err(
          OffsetRejected(
            kind="uv_table",
            index=i,
            base=uv_base,
            stride=uv_stride,
            record_bytes=uv_table_bytes,
            cap=arena_capacity_bytes,
          ),
        )
      }
      uv_table_slots.push({
        kind: "uv_table",
        index: i,
        byte_offset: off,
        record_bytes: uv_table_bytes,
        aligned_stride: uv_stride,
        renderer_generation: frame.renderer_generation,
      })
    }
    let last_uv = uv_table_slots[uv_table_slots.length() - 1]
    cursor = last_uv.byte_offset + last_uv.record_bytes
  }

  // 3. Punctual light record array (80 B records inside aligned light UBO region)
  if light_count > 0 {
    let (base_ok, light_base) = @v5_proofs.align_up_checked(
      cursor,
      observed_min_ubo_alignment,
      arena_capacity_bytes,
    )
    if !base_ok {
      return Err(
        AlignmentRejected(
          kind="light_ubo_base",
          record_bytes=cursor,
          align=observed_min_ubo_alignment,
          limit=arena_capacity_bytes,
        ),
      )
    }
    for i = 0; i < light_count; i = i + 1 {
      let (off_ok, off) = @v5_proofs.checked_record_offset(
        light_base,
        i,
        V5_LIGHT_RECORD_BYTES,
        V5_LIGHT_RECORD_BYTES,
        arena_capacity_bytes,
      )
      if !off_ok {
        return Err(
          OffsetRejected(
            kind="light_record",
            index=i,
            base=light_base,
            stride=V5_LIGHT_RECORD_BYTES,
            record_bytes=V5_LIGHT_RECORD_BYTES,
            cap=arena_capacity_bytes,
          ),
        )
      }
      light_slots.push({
        kind: "light_record",
        index: i,
        byte_offset: off,
        record_bytes: V5_LIGHT_RECORD_BYTES,
        aligned_stride: V5_LIGHT_RECORD_BYTES,
        renderer_generation: frame.renderer_generation,
      })
    }
    let last_light = light_slots[light_slots.length() - 1]
    cursor = last_light.byte_offset + last_light.record_bytes
  }

  Ok({
    frame,
    abi_descriptor_sha256: V5_ABI_DESCRIPTOR_SHA256,
    min_ubo_alignment: observed_min_ubo_alignment,
    arena_capacity_bytes,
    material_slots,
    uv_table_slots,
    light_slots,
    total_arena_bytes_used: cursor,
  })
}
