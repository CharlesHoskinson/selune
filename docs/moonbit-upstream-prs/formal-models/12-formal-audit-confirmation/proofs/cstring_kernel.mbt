///|
/// Upstream PR #2 — Checked Owned `CString` + `cells_rename` `-errno` Adapter Z3 Kernel.
/// Proves under BOTH default `prelude_proof` and exact 32-bit/64-bit `prelude_proof_machine_int`:
///   1. Terminated buffer length `p_len + 1` (empty -> `[0]` of length `1`).
///   2. `BytesView` / `StringView` slice bounds without 32-bit signed overflow.
///   3. Exact view-relative interior-NUL byte offset `nul_base_idx - start`.
///   4. UTF-16 surrogate code-unit classification (NUL / lone high / lone low / scalar).
///   5. Header-checked `cells_rename` adapter preserving exact `0` and `-errno`.
///   6. Witness that direct `rename` binding loses `-errno` (`-1 != -saved_errno`).

///|
/// Owned `CString` storage length for a validated non-NUL payload of length `p_len`.
/// Empty input (`p_len == 0`) produces `[0]` (length `1`, terminator at index `0`).
pub fn cstring_buf_len(p_len : Int) -> Int where {
  proof_require: valid_cstr_payload_len(p_len),
  proof_ensure: res => res == p_len + 1 && res >= 1,
} {
  p_len + 1
}

///|
/// Proves that every view-relative index `i` inside a validated slice `[start, start + view_len)`
/// of a backing buffer of length `base_len` maps to an in-bounds base offset `start + i < base_len`
/// with zero 32-bit signed integer overflow.
pub fn view_slice_index_in_bounds(
  base_len : Int,
  start : Int,
  view_len : Int,
  i : Int,
) -> Int where {
  proof_require: valid_view_bounds(base_len, start, view_len) &&
    i >= 0 &&
    i < view_len,
  proof_ensure: res => res == start + i && res >= start && res < base_len,
} {
  start + i
}

///|
/// Proves exact view-relative byte offset reporting when an interior NUL is found
/// at backing-buffer index `nul_base_idx` inside `[start, start + view_len)`.
pub fn interior_nul_relative_offset(
  base_len : Int,
  start : Int,
  view_len : Int,
  nul_base_idx : Int,
) -> Int where {
  proof_require: valid_view_bounds(base_len, start, view_len) &&
    nul_base_idx >= start &&
    nul_base_idx < start + view_len,
  proof_ensure: res => res == nul_base_idx - start && res >= 0 && res < view_len,
} {
  nul_base_idx - start
}

///|
/// Strict UTF-16 code unit classification (`0=NUL, 1=high surrogate, 2=low surrogate, 3=scalar`).
pub fn utf16_surrogate_classify(u : Int) -> Int where {
  proof_require: u >= 0 && u <= 65535,
  proof_ensure: res => u16_classify_post(res, u),
} {
  if u == 0 {
    0
  } else if u >= 55296 && u <= 56319 {
    1
  } else if u >= 56320 && u <= 57343 {
    2
  } else {
    3
  }
}

///|
/// Header-checked `cells_rename` adapter return convention:
/// `rename(src, dst) == 0 ? 0 : -errno`.
pub fn cells_rename_adapter_return(c_ret : Int, saved_errno : Int) -> Int where {
  proof_require: valid_c_ret(c_ret) && valid_errno(saved_errno),
  proof_ensure: res => rename_adapter_post(res, c_ret, saved_errno),
} {
  if c_ret == 0 {
    0
  } else {
    0 - saved_errno
  }
}

///|
/// Witness that a direct `extern "C" fn rename` binding (returning `-1`) loses
/// specific negative errno values for every `saved_errno >= 2` (ENOENT=2, EACCES=13, EXDEV=18).
pub fn buggy_direct_rename_loses_errno_witness(saved_errno : Int) -> Bool where {
  proof_require: saved_errno >= 2 && saved_errno <= 1000,
  proof_ensure: res => res == true,
} {
  let adapter_ret = cells_rename_adapter_return(-1, saved_errno)
  let buggy_direct_ret = -1
  adapter_ret == 0 - saved_errno && buggy_direct_ret != adapter_ret
}
