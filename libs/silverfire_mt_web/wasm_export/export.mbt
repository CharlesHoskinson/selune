///|
/// WasmGC foreign-library exports for `libs/silverfire_mt_web/` workers and host pool.
/// Uses a minimal 4-function 32-bit word host I/O bridge (`sfmt_io`) with ZERO
/// `SharedArrayBuffer`, ZERO linear-memory allocator ABI, and ZERO custody secrets.

///|
extern "wasm" fn host_in_len() -> Int = "sfmt_io" "in_len"

///|
extern "wasm" fn host_in_word(word_idx : Int) -> Int = "sfmt_io" "in_word"

///|
extern "wasm" fn host_out_begin(len : Int) -> Unit = "sfmt_io" "out_begin"

///|
extern "wasm" fn host_out_word(word_idx : Int, word : Int) -> Unit = "sfmt_io" "out_word"

///|
fn read_host_bytes() -> Bytes {
  let len = host_in_len()
  if len <= 0 {
    return Bytes::from_array([])
  }
  let out = FixedArray::make(len, b'\x00')
  let full_words = len / 4
  for w = 0; w < full_words; w = w + 1 {
    let word = host_in_word(w).reinterpret_as_uint()
    let base = w * 4
    out[base] = (word & 0xFFU).to_byte()
    out[base + 1] = ((word >> 8) & 0xFFU).to_byte()
    out[base + 2] = ((word >> 16) & 0xFFU).to_byte()
    out[base + 3] = ((word >> 24) & 0xFFU).to_byte()
  }
  let rem = len & 3
  if rem > 0 {
    let word = host_in_word(full_words).reinterpret_as_uint()
    let base = full_words * 4
    for k = 0; k < rem; k = k + 1 {
      out[base + k] = ((word >> (k * 8)) & 0xFFU).to_byte()
    }
  }
  Bytes::from_array(out)
}

///|
fn write_host_bytes(data : Bytes) -> Int {
  let len = data.length()
  host_out_begin(len)
  let full_words = len / 4
  for w = 0; w < full_words; w = w + 1 {
    let base = w * 4
    let word = data[base].to_uint() |
      (data[base + 1].to_uint() << 8) |
      (data[base + 2].to_uint() << 16) |
      (data[base + 3].to_uint() << 24)
    host_out_word(w, word.reinterpret_as_int())
  }
  let rem = len & 3
  if rem > 0 {
    let base = full_words * 4
    let mut word = 0U
    for k = 0; k < rem; k = k + 1 {
      word = word | (data[base + k].to_uint() << (k * 8))
    }
    host_out_word(full_words, word.reinterpret_as_int())
  }
  len
}

///|
fn u64_from_parts(lo : Int, hi : Int) -> UInt64 {
  lo.reinterpret_as_uint().to_uint64() |
  (hi.reinterpret_as_uint().to_uint64() << 32)
}

///|
#export_name("sfmt_kernel_build_digest")
pub fn sfmt_kernel_build_digest() -> Int {
  write_host_bytes(@mt.kernel_build_digest())
}

///|
#export_name("sfmt_kernel_table_digest")
pub fn sfmt_kernel_table_digest() -> Int {
  write_host_bytes(@mt.kernel_table_digest())
}

///|
#export_name("sfmt_worker_warmup_ready")
pub fn sfmt_worker_warmup_ready(
  epoch_lo : Int,
  epoch_hi : Int,
  worker_id : Int,
  pid : Int,
) -> Int {
  match
    @mt.worker_warmup_ready_frame(
      u64_from_parts(epoch_lo, epoch_hi),
      worker_id.reinterpret_as_uint(),
      pid.reinterpret_as_uint(),
    ) {
    Ok(b) => write_host_bytes(b)
    Err(_) => write_host_bytes(Bytes::from_array([]))
  }
}

///|
#export_name("sfmt_execute_chunk_frame")
pub fn sfmt_execute_chunk_frame() -> Int {
  let req = read_host_bytes()
  write_host_bytes(@mt.execute_chunk_frame_binary(req))
}

///|
#export_name("sfmt_merge_response_bundle")
pub fn sfmt_merge_response_bundle() -> Int {
  let bundle = read_host_bytes()
  write_host_bytes(@mt.merge_response_bundle_binary(bundle))
}

///|
#export_name("sfmt_sha256_item")
pub fn sfmt_sha256_item() -> Int {
  let item = read_host_bytes()
  write_host_bytes(@codec.sha256_bytes(item))
}
