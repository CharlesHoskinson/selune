///|
/// Exported host ABI entry points for `hoskinson/jenevelle/v4_bench`.
/// Identical public signatures across `native`, `js`, `wasm-gc`, and `wasm`.

///|
#export_name("v4_bench_target_id")
pub fn v4_bench_target_id() -> Int32 {
  slab_target_id()
}

///|
#export_name("v4_bench_slab_base")
pub fn v4_bench_slab_base() -> Int32 {
  slab_base_offset()
}

///|
#export_name("v4_bench_slab_capacity")
pub fn v4_bench_slab_capacity() -> Int32 {
  slab_capacity_bytes()
}

///|
#export_name("v4_bench_slab_reserve")
pub fn v4_bench_slab_reserve(capacity_bytes : Int32) -> Int32 {
  slab_reserve_bytes(capacity_bytes)
}

///|
#export_name("v4_bench_slab_fnv1a")
pub fn v4_bench_slab_fnv1a(rel_off : Int32, byte_len : Int32) -> Int32 {
  fnv1a_32_slab(rel_off, byte_len).reinterpret_as_int()
}

///|
#export_name("v4_bench_w1_init")
pub fn v4_bench_w1_init() -> Int32 {
  w1_init()
}

///|
#export_name("v4_bench_w1_compute")
pub fn v4_bench_w1_compute(frame_idx : Int32) -> Int32 {
  w1_compute(frame_idx)
}

///|
#export_name("v4_bench_w1_pack")
pub fn v4_bench_w1_pack() -> Int32 {
  w1_pack()
}

///|
#export_name("v4_bench_w1_step")
pub fn v4_bench_w1_step(frame_idx : Int32) -> Int32 {
  w1_step(frame_idx)
}

///|
#export_name("v4_bench_w2_init")
pub fn v4_bench_w2_init() -> Int32 {
  w2_init()
}

///|
#export_name("v4_bench_w2_compute")
pub fn v4_bench_w2_compute(frame_idx : Int32) -> Int32 {
  w2_compute(frame_idx)
}

///|
#export_name("v4_bench_w2_pack")
pub fn v4_bench_w2_pack() -> Int32 {
  w2_pack()
}

///|
#export_name("v4_bench_w2_step")
pub fn v4_bench_w2_step(frame_idx : Int32) -> Int32 {
  w2_step(frame_idx)
}

///|
#export_name("v4_bench_w3_init")
pub fn v4_bench_w3_init() -> Int32 {
  w3_init()
}

///|
#export_name("v4_bench_w3_compute")
pub fn v4_bench_w3_compute(variant : Int32) -> Int32 {
  w3_compute(variant)
}

///|
#export_name("v4_bench_w3_pack")
pub fn v4_bench_w3_pack() -> Int32 {
  w3_pack()
}

///|
#export_name("v4_bench_w3_step")
pub fn v4_bench_w3_step(variant : Int32) -> Int32 {
  w3_step(variant)
}

///|
#export_name("v4_bench_w3_quad_count")
pub fn v4_bench_w3_quad_count() -> Int32 {
  w3_quad_count()
}

///|
#export_name("v4_bench_w4_init")
pub fn v4_bench_w4_init(seed : Int32) -> Int32 {
  w4_init(seed.reinterpret_as_uint())
}

///|
#export_name("v4_bench_w4_compute")
pub fn v4_bench_w4_compute(steps : Int32) -> Int32 {
  w4_compute(steps)
}

///|
#export_name("v4_bench_w4_pack")
pub fn v4_bench_w4_pack() -> Int32 {
  w4_pack()
}

///|
#export_name("v4_bench_w4_step")
pub fn v4_bench_w4_step(steps : Int32) -> Int32 {
  w4_step(steps)
}

///|
#export_name("v4_bench_probe_staging_pattern")
pub fn v4_bench_probe_staging_pattern(word_count : Int32) -> Int32 {
  probe_staging_write_pattern(word_count).reinterpret_as_int()
}

///|
#export_name("v4_bench_probe_opaque_gc_array")
pub fn v4_bench_probe_opaque_gc_array() -> FixedArray[Byte] {
  probe_opaque_gc_array()
}
