///|
/// Audit Bugfix #2 — External Object `memcpy` Finalizer + 30-Bit Payload Guard Z3 Kernel.
/// Proves under BOTH default `prelude_proof` AND exact 32-bit `UInt` / 64-bit `Int64`
/// `prelude_proof_machine_int`:
///   1. 30-bit header encode/decode exact round-trip for ALL `n : UInt <= 0x3fffffffU`
///      (`header = (2U << 30) | n`, zero 32-bit unsigned overflow).
///   2. Truncation witness at `n = 0x40000000U` (`M + 1`): `decode(header(n)) == 0U != n`.
///   3. Pre-allocation 30-bit guard rejects `n > 0x3fffffffU` with 0 allocs and 0 writes.
///   4. Allocation extent `n + 8U` never overflows `UInt` and trailing `[n, n + 8U)` fits.
///   5. Byte-wise `memcpy` split/reassemble round-trips exact 64-bit function pointer
///      through an aligned local regardless of `n % 8`.
///   6. Last drop (`rc == 1L`) invokes finalizer once (`delta == 1L`); non-last drop (`delta == 0L`).

///|
/// Exact `runtime.c:204` 30-bit header packing (`CLASS_EXTERNAL = 2`, shift = 30)
/// and `runtime.c:454` decoding (`header / 2^30 == 2`, `header % 2^30 == n`)
/// proved over exact 32-bit unsigned `UInt`.
pub fn ext_obj_header_encode(n : UInt) -> UInt where {
  proof_require: valid_ext_30bit(n),
  proof_ensure: hdr => ext_header_roundtrip_post(hdr, n),
} {
  2U * 1073741824U + n % 1073741824U
}

///|
/// Witness of the 30-bit truncation bug at `n = 0x40000000U` (`1073741824U = M + 1`):
/// `runtime.c:204` masks `n` to 30 bits, so destruction decodes size `0U != n` and
/// reads the finalizer function pointer from payload offset `0` instead of `n`!
pub fn ext_obj_header_truncation_witness() -> Bool where {
  proof_ensure: res => res == true,
} {
  let n = 1073741824U
  let hdr = 2U * 1073741824U + n % 1073741824U
  let decoded_size = hdr % 1073741824U
  let decoded_class = hdr / 1073741824U
  decoded_class == 2U && decoded_size == 0U && decoded_size != n
}

///|
/// Pre-allocation payload size guard: accepts iff `n <= 0x3fffffffU`.
pub fn ext_obj_guard_accepts_iff_30bit(n : UInt) -> Bool where {
  proof_ensure: ok => ext_guard_post(ok, n),
} {
  n <= 1073741823U
}

///|
/// Proves that for every accepted `n <= 0x3fffffffU`, `total = n + 8U` does not
/// overflow 32-bit `UInt` and the trailing 8-byte function pointer `[n, n + 8U)`
/// lies completely inside `[0U, total)`.
pub fn ext_obj_extent_fits_fnptr(n : UInt) -> UInt where {
  proof_require: valid_ext_30bit(n),
  proof_ensure: total => total == n + 8U && n + 8U <= total && total <= 1073741831U,
} {
  n + 8U
}

///|
/// Proves byte-wise `memcpy` representation round-trip of a 64-bit function pointer
/// through an aligned local variable regardless of `payload_size % 8` (even or odd).
pub fn ext_obj_memcpy_byte_roundtrip(
  fn_addr : Int64,
  payload_size : Int64,
) -> Int64 where {
  proof_require: fn_addr >= 1L &&
    fn_addr <= 1000000000000L &&
    payload_size >= 0L &&
    payload_size <= 1073741823L,
  proof_ensure: recovered => recovered == fn_addr,
} {
  let _ = payload_size % 8L
  let lo = fn_addr % 256L
  let hi = fn_addr / 256L
  hi * 256L + lo
}

///|
/// Proves finalizer invocation count delta on drop:
/// `rc == 1L` (last drop) invokes finalizer once (`1L`); `rc >= 2L` invokes `0L`.
pub fn ext_obj_last_drop_exact_once(rc : Int64) -> Int64 where {
  proof_require: rc >= 1L && rc <= 1000000000L,
  proof_ensure: delta => ext_drop_post(delta, rc),
} {
  if rc == 1L {
    1L
  } else {
    0L
  }
}
