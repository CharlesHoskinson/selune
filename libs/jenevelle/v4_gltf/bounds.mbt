///|
/// Pure, overflow-safe arithmetic bounds kernels for Jenevelle v4 GLB 2.0 admission
/// (`SWB4-041`, `SWB4-042`, `SWB4-046`), exported for `N04` formal proof binding
/// (`libs/jenevelle/v4_proofs` and `spec/JenevelleV4Kernels.lean`).
///
/// Every bounds predicate uses subtraction-from-capacity and division checks on
/// non-negative 32-bit signed integers so no intermediate addition or multiplication
/// can wrap or overflow, even at `Int::max_value` (`2147483647`).

///|
/// GLB 2.0 magic constant `"glTF"` (`0x46546C67` little-endian).
pub const V4_GLB_MAGIC : UInt = 0x46546C67U

///|
/// GLB 2.0 required binary format version (`2`).
pub const V4_GLB_VERSION : UInt = 2U

///|
/// GLB 2.0 JSON chunk type `"JSON"` (`0x4E4F534A` little-endian).
pub const V4_GLB_CHUNK_JSON : UInt = 0x4E4F534AU

///|
/// GLB 2.0 BIN chunk type `"BIN\0"` (`0x004E4942` little-endian).
pub const V4_GLB_CHUNK_BIN : UInt = 0x004E4942U

///|
/// Fixed GLB 2.0 header size in bytes (`magic + version + length`).
pub const V4_GLB_HEADER_BYTES : Int = 12

///|
/// Fixed GLB 2.0 per-chunk header size in bytes (`chunkLength + chunkType`).
pub const V4_GLB_CHUNK_HEADER_BYTES : Int = 8

///|
/// Minimum valid GLB 2.0 envelope size (12-byte header + 8-byte JSON chunk header).
pub const V4_GLB_MIN_BYTES : Int = 20

///|
/// Maximum supported core skin joint influences per vertex (`SWB4-043`).
pub const V4_CORE_MAX_INFLUENCES : Int = 4

///|
/// Maximum decompressed bytes permitted for a single `EXT_meshopt_compression` view (64 MiB).
pub const V4_MAX_DECOMPRESSED_VIEW_BYTES : Int = 67108864

///|
/// Maximum allowed joints in a single core-profile skin (`SWB4-043`).
pub const V4_CORE_MAX_JOINTS : Int = 256

///|
/// Maximum allowed morph targets per mesh in the core profile (`SWB4-043`).
pub const V4_CORE_MAX_MORPH_TARGETS : Int = 32

///|
/// Validates a GLB 2.0 header before allocating from declared lengths (`SWB4-041`).
/// Checks magic, version `2`, minimum length (`>= 20`), exact declared/actual byte match,
/// and 4-byte envelope alignment.
pub fn v4_glb_header_valid(
  magic : UInt,
  version : UInt,
  declared_len : Int,
  actual_len : Int,
) -> Bool {
  magic == V4_GLB_MAGIC &&
  version == V4_GLB_VERSION &&
  declared_len >= V4_GLB_MIN_BYTES &&
  actual_len >= V4_GLB_MIN_BYTES &&
  declared_len == actual_len &&
  (declared_len & 3) == 0
}

///|
/// Overflow-safe GLB chunk framing predicate (`SWB4-041`).
/// Verifies that an 8-byte chunk header plus `chunk_len` payload bytes at `cursor`
/// fit inside `total_len` using subtraction from capacity, and that `chunk_len` is 4-byte aligned.
pub fn v4_glb_chunk_fits(
  total_len : Int,
  cursor : Int,
  chunk_len : Int,
) -> Bool {
  if total_len < V4_GLB_MIN_BYTES ||
    cursor < V4_GLB_HEADER_BYTES ||
    cursor > total_len ||
    chunk_len < 0 ||
    (chunk_len & 3) != 0 {
    return false
  }
  let remaining = total_len - cursor
  if remaining < V4_GLB_CHUNK_HEADER_BYTES {
    return false
  }
  let payload_budget = remaining - V4_GLB_CHUNK_HEADER_BYTES
  chunk_len <= payload_budget
}

///|
/// Validates the glTF 2.0 BIN chunk padding relation (`SWB4-041`).
/// `bin_chunk_len` must be 4-byte aligned and exceed `declared_buf_len` by at most 3 pad bytes.
pub fn v4_bin_padding_valid(declared_buf_len : Int, bin_chunk_len : Int) -> Bool {
  declared_buf_len >= 0 &&
  bin_chunk_len >= 0 &&
  (bin_chunk_len & 3) == 0 &&
  declared_buf_len <= bin_chunk_len &&
  bin_chunk_len - declared_buf_len <= 3
}

///|
/// Overflow-safe bufferView bounds predicate (`SWB4-042`).
/// Reuses `@proofs.v3_upload_fits` (subtraction-from-capacity check) with `byte_length > 0`.
pub fn v4_buffer_view_fits(
  bin_len : Int,
  byte_offset : Int,
  byte_length : Int,
) -> Bool {
  if bin_len < 0 || byte_offset < 0 || byte_length <= 0 {
    return false
  }
  @proofs.v3_upload_fits(bin_len, byte_offset, byte_length)
}

///|
/// Pure element byte-size calculation for glTF 2.0 core accessor types (`SWB4-042`).
/// Returns `comp_size * comp_count` for valid component sizes (`1`, `2`, `4`) and
/// component counts (`1`, `2`, `3`, `4`, `9`, `16`), requiring `comp_size == 4` for
/// matrix types (`MAT2`/`MAT3`/`MAT4` with unpadded columns) and returning `0` otherwise.
pub fn v4_accessor_elem_size(comp_size : Int, comp_count : Int) -> Int {
  let valid_comp = comp_size == 1 || comp_size == 2 || comp_size == 4
  if !valid_comp {
    return 0
  }
  match comp_count {
    1 | 2 | 3 | 4 => comp_size * comp_count
    9 | 16 => if comp_size == 4 { comp_size * comp_count } else { 0 }
    _ => 0
  }
}

///|
/// Overflow-safe accessor span predicate (`SWB4-042`).
/// Verifies `acc_offset + (count - 1) * effective_stride + elem_size <= view_len`
/// in mathematical integers using ONLY subtraction from `view_len` and floor division
/// by `effective_stride`, preventing any 32-bit signed multiplication or addition overflow.
///
/// - `byte_stride == 0` denotes tightly packed elements (`effective_stride = elem_size`).
/// - Non-zero `byte_stride` must satisfy `byte_stride >= elem_size` and `byte_stride % comp_size == 0`.
/// - `acc_offset` must be non-negative and aligned to `comp_size`.
pub fn v4_accessor_span_fits(
  view_len : Int,
  acc_offset : Int,
  count : Int,
  comp_size : Int,
  comp_count : Int,
  byte_stride : Int,
) -> Bool {
  if view_len < 0 || acc_offset < 0 || count <= 0 || byte_stride < 0 {
    return false
  }
  let elem_size = v4_accessor_elem_size(comp_size, comp_count)
  if elem_size <= 0 {
    return false
  }
  if acc_offset % comp_size != 0 {
    return false
  }
  let stride = if byte_stride == 0 {
    elem_size
  } else {
    if byte_stride < elem_size || byte_stride % comp_size != 0 {
      return false
    }
    byte_stride
  }
  if acc_offset > view_len {
    return false
  }
  let remaining = view_len - acc_offset
  if elem_size > remaining {
    return false
  }
  let tail_budget = remaining - elem_size
  let steps = count - 1
  if steps == 0 {
    return true
  }
  steps <= tail_budget / stride
}

///|
/// Overflow-safe element byte offset computation within a backing buffer (`SWB4-042`).
/// Returns the exact non-negative byte offset `view_offset + acc_offset + index * stride`
/// when `[offset, offset + elem_size)` lies inside `[0, bin_len]`, or `-1` otherwise.
pub fn v4_accessor_element_offset(
  view_offset : Int,
  acc_offset : Int,
  index : Int,
  stride : Int,
  bin_len : Int,
  elem_size : Int,
) -> Int {
  if view_offset < 0 ||
    acc_offset < 0 ||
    index < 0 ||
    stride <= 0 ||
    bin_len < 0 ||
    elem_size <= 0 ||
    stride < elem_size {
    return -1
  }
  if view_offset > bin_len {
    return -1
  }
  let after_view = bin_len - view_offset
  if acc_offset > after_view {
    return -1
  }
  let after_acc = after_view - acc_offset
  if elem_size > after_acc {
    return -1
  }
  let step_budget = after_acc - elem_size
  if index > step_budget / stride {
    return -1
  }
  view_offset + acc_offset + index * stride
}

///|
/// Overflow-safe check that a compressed `EXT_meshopt_compression` view's decoded
/// byte size `count * byte_stride` fits within both `declared_view_len` and `max_bytes`
/// without computing a wrapping product (`SWB4-044`).
/// Note: glTF quantized/filtered views (e.g. QUATERNION i16) may declare a larger
/// fallback `bufferView.byteLength` than `count * byte_stride`.
pub fn v4_meshopt_decompressed_len_valid(
  count : Int,
  byte_stride : Int,
  declared_view_len : Int,
  max_bytes : Int,
) -> Bool {
  if count <= 0 ||
    byte_stride <= 0 ||
    declared_view_len <= 0 ||
    max_bytes <= 0 {
    return false
  }
  let cap = if declared_view_len < max_bytes {
    declared_view_len
  } else {
    max_bytes
  }
  count <= cap / byte_stride
}

///|
/// Overflow-safe staging arena slice check (`SWB4-046`).
/// Reuses `@proofs.v3_upload_fits` and requires power-of-two `align` dividing `offset`.
pub fn v4_staging_slice_fits(
  capacity : Int,
  offset : Int,
  count : Int,
  align : Int,
) -> Bool {
  if capacity < 0 || offset < 0 || count < 0 || align <= 0 {
    return false
  }
  if (align & (align - 1)) != 0 {
    return false
  }
  if (offset & (align - 1)) != 0 {
    return false
  }
  @proofs.v3_upload_fits(capacity, offset, count)
}

///|
/// Pure worker ticket numerical identity predicate (`SWB4-046`).
/// Verifies positive revision/generation and exact match between active ticket and reply.
pub fn v4_worker_ticket_matches(
  active_rev : Int,
  active_gen : Int,
  reply_rev : Int,
  reply_gen : Int,
) -> Bool {
  active_rev > 0 &&
  active_gen > 0 &&
  active_rev == reply_rev &&
  active_gen == reply_gen
}

///|
/// Pure bounded worker admission check delegating to `@proofs.v3_worker_admit` (`SWB4-046`).
/// Returns `(admitted, next_in_flight)`.
pub fn v4_worker_slot_admit(in_flight : Int) -> (Bool, Int) {
  if in_flight < 0 || in_flight >= 4 {
    return (false, in_flight)
  }
  let next = @proofs.v3_worker_admit(in_flight)
  (next > in_flight, next)
}
