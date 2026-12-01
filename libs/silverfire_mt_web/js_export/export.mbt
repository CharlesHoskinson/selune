///|
/// JS ESM foreign-library exports for `libs/silverfire_mt_web/` workers and host pool.
/// Every exported function operates purely on public `Bytes` (`Uint8Array` in JS)
/// with zero `SharedArrayBuffer` and zero custody/secret dependencies.

///|
fn u64_from_parts(lo : Int, hi : Int) -> UInt64 {
  lo.reinterpret_as_uint().to_uint64() |
  (hi.reinterpret_as_uint().to_uint64() << 32)
}

///|
#export_name("sfmt_kernel_build_digest")
pub fn sfmt_kernel_build_digest() -> Bytes {
  @mt.kernel_build_digest()
}

///|
#export_name("sfmt_kernel_table_digest")
pub fn sfmt_kernel_table_digest() -> Bytes {
  @mt.kernel_table_digest()
}

///|
#export_name("sfmt_worker_warmup_ready")
pub fn sfmt_worker_warmup_ready(
  epoch_lo : Int,
  epoch_hi : Int,
  worker_id : Int,
  pid : Int,
) -> Bytes {
  match
    @mt.worker_warmup_ready_frame(
      u64_from_parts(epoch_lo, epoch_hi),
      worker_id.reinterpret_as_uint(),
      pid.reinterpret_as_uint(),
    ) {
    Ok(b) => b
    Err(_) => Bytes::from_array([])
  }
}

///|
#export_name("sfmt_execute_chunk_frame")
pub fn sfmt_execute_chunk_frame(req_frame : Bytes) -> Bytes {
  @mt.execute_chunk_frame_binary(req_frame)
}

///|
#export_name("sfmt_merge_response_bundle")
pub fn sfmt_merge_response_bundle(bundle : Bytes) -> Bytes {
  @mt.merge_response_bundle_binary(bundle)
}

///|
#export_name("sfmt_sha256_item")
pub fn sfmt_sha256_item(item : Bytes) -> Bytes {
  @codec.sha256_bytes(item)
}
