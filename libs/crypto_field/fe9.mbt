///|
/// Zero-allocation nominal curve-typed flat `9×29-bit` base-field engine
/// (`Fe9Secp256k1` and `Fe9P256`, each backed by a private `FixedArray[UInt64]`
/// of length 9) for `secp256k1` (`2^261 == 256*2^29 + 31264 mod p`) and `P-256`
/// (`9×29 -> 16×32` + zero-mul FIPS 186-4 Solinas reduction).
///
/// Invariants:
/// - 100% pure portable MoonBit: ZERO C FFI, ZERO `/` or `%`, bit-identical across
///   `native`, `wasm`, `wasm-gc`, and `js`.
/// - ZERO heap allocations inside all field operations (`mul`, `sqr`, `add`, `sub`,
///   `neg`, `dbl`, `mul3`, `mul21`, `ct_select`, `is_zero_mask`, `eq_mask`).
/// - For canonical same-curve inputs (`l0..l7 < 2^29`, `l8 < 2^24`, `< p`), all outputs
///   are strictly canonical in `[0, p - 1]` and all operations are aliasing-safe (`out`
///   may alias `a` or `b`; `Fe9Table*::copy_range_from` handles overlapping same-table
///   copies with memmove semantics) and constant-time (zero secret-dependent branches or
///   indexing).

///|
const FE9_M29 : UInt64 = 0x1FFF_FFFFUL

///|
const FE9_M24 : UInt64 = 0x00FF_FFFFUL

///|
const FE9_M29_I64 : Int64 = 0x1FFF_FFFFL

///|
const FE9_M32 : UInt64 = 0xFFFF_FFFFUL

///|
const FE9_M32_I64 : Int64 = 0xFFFF_FFFFL

// Pinned secp256k1 prime `p = 2^256 - 2^32 - 977` in 9×29-bit limbs
const SECP_P0 : Int64 = 0x1FFF_FC2FL
const SECP_P1 : Int64 = 0x1FFF_FFF7L
const SECP_P2 : Int64 = 0x1FFF_FFFFL
const SECP_P3 : Int64 = 0x1FFF_FFFFL
const SECP_P4 : Int64 = 0x1FFF_FFFFL
const SECP_P5 : Int64 = 0x1FFF_FFFFL
const SECP_P6 : Int64 = 0x1FFF_FFFFL
const SECP_P7 : Int64 = 0x1FFF_FFFFL
const SECP_P8 : Int64 = 0x00FF_FFFFL

// Pinned P-256 prime `p = 2^256 - 2^224 + 2^192 + 2^96 - 1` in 9×29-bit limbs
const P256_P0 : Int64 = 0x1FFF_FFFFL
const P256_P1 : Int64 = 0x1FFF_FFFFL
const P256_P2 : Int64 = 0x1FFF_FFFFL
const P256_P3 : Int64 = 0x0000_01FFL
const P256_P4 : Int64 = 0x0000_0000L
const P256_P5 : Int64 = 0x0000_0000L
const P256_P6 : Int64 = 0x0004_0000L
const P256_P7 : Int64 = 0x1FE0_0000L
const P256_P8 : Int64 = 0x00FF_FFFFL

// ============================================================================
// Nominal Curve-Typed Opaque Canonical Fe9 & Fe9Table Types (`CAG-02`, Bone 1)
// ============================================================================

///|
/// Hard upper bound on `Fe9Table*` element count (`SOL-01`): guarantees `count * 9`
/// and Comb group spans `(group_idx + 1) * 15 * 9` can never overflow 32-bit `Int`.
pub const FE9_TABLE_MAX_COUNT : Int = 65536

///|
/// Opaque nominal `secp256k1` canonical `9×29-bit` base-field element
/// (`limbs.length() == 9`, `l0..l7 < 2^29`, `l8 < 2^24`, canonical `< p_secp256k1`).
/// Separate nominal type from `Fe9P256`: passing a `P-256` element to any
/// `secp256k1` arithmetic, conversion, copy, select, or table op is a compile-time error.
pub struct Fe9Secp256k1 {
  priv limbs : FixedArray[UInt64]
}

///|
/// Opaque nominal `P-256` canonical `9×29-bit` base-field element
/// (`limbs.length() == 9`, `l0..l7 < 2^29`, `l8 < 2^24`, canonical `< p_P256`).
/// Separate nominal type from `Fe9Secp256k1`: passing a `secp256k1` element to any
/// `P-256` arithmetic, conversion, copy, select, or table op is a compile-time error.
pub struct Fe9P256 {
  priv limbs : FixedArray[UInt64]
}

///|
/// Opaque nominal flat table of `count` canonical `Fe9Secp256k1` elements
/// (`data.length() == count * 9`). Private backing enforces single bounds checks
/// at table access boundaries (zero native OOB UB) and curve isolation at compile time.
pub struct Fe9TableSecp256k1 {
  priv data : FixedArray[UInt64]
  priv count : Int
}

///|
/// Opaque nominal flat table of `count` canonical `Fe9P256` elements
/// (`data.length() == count * 9`). Private backing enforces single bounds checks
/// at table access boundaries (zero native OOB UB) and curve isolation at compile time.
pub struct Fe9TableP256 {
  priv data : FixedArray[UInt64]
  priv count : Int
}

// ============================================================================
// Private shared low-level limb & table storage helpers (never exported)
// ============================================================================

///|
fn fe9_limbs_wipe(d : FixedArray[UInt64]) -> Unit {
  d.unsafe_set(0, 0UL)
  d.unsafe_set(1, 0UL)
  d.unsafe_set(2, 0UL)
  d.unsafe_set(3, 0UL)
  d.unsafe_set(4, 0UL)
  d.unsafe_set(5, 0UL)
  d.unsafe_set(6, 0UL)
  d.unsafe_set(7, 0UL)
  d.unsafe_set(8, 0UL)
}

///|
fn fe9_limbs_copy(d : FixedArray[UInt64], s : FixedArray[UInt64]) -> Unit {
  d.unsafe_set(0, s.unsafe_get(0))
  d.unsafe_set(1, s.unsafe_get(1))
  d.unsafe_set(2, s.unsafe_get(2))
  d.unsafe_set(3, s.unsafe_get(3))
  d.unsafe_set(4, s.unsafe_get(4))
  d.unsafe_set(5, s.unsafe_get(5))
  d.unsafe_set(6, s.unsafe_get(6))
  d.unsafe_set(7, s.unsafe_get(7))
  d.unsafe_set(8, s.unsafe_get(8))
}

///|
fn fe9_limbs_set_u64(d : FixedArray[UInt64], v : UInt64) -> Unit {
  d.unsafe_set(0, v & FE9_M29)
  d.unsafe_set(1, (v >> 29) & FE9_M29)
  d.unsafe_set(2, v >> 58)
  d.unsafe_set(3, 0UL)
  d.unsafe_set(4, 0UL)
  d.unsafe_set(5, 0UL)
  d.unsafe_set(6, 0UL)
  d.unsafe_set(7, 0UL)
  d.unsafe_set(8, 0UL)
}

///|
/// Internal unpack of already-canonical `< p` `U256` into 9×29-bit `dst`
/// (`dst[0..7] < 2^29`, `dst[8] < 2^24`).
fn fe9_from_u256_raw(d : FixedArray[UInt64], x : @core.U256) -> Unit {
  let l0 = x.l0
  let l1 = x.l1
  let l2 = x.l2
  let l3 = x.l3
  d.unsafe_set(0, l0 & FE9_M29)
  d.unsafe_set(1, (l0 >> 29) & FE9_M29)
  d.unsafe_set(2, ((l0 >> 58) | (l1 << 6)) & FE9_M29)
  d.unsafe_set(3, (l1 >> 23) & FE9_M29)
  d.unsafe_set(4, ((l1 >> 52) | (l2 << 12)) & FE9_M29)
  d.unsafe_set(5, (l2 >> 17) & FE9_M29)
  d.unsafe_set(6, ((l2 >> 46) | (l3 << 18)) & FE9_M29)
  d.unsafe_set(7, (l3 >> 11) & FE9_M29)
  d.unsafe_set(8, l3 >> 40)
}

///|
fn fe9_limbs_to_u256(al : FixedArray[UInt64]) -> @core.U256 {
  let a0 = al.unsafe_get(0)
  let a1 = al.unsafe_get(1)
  let a2 = al.unsafe_get(2)
  let a3 = al.unsafe_get(3)
  let a4 = al.unsafe_get(4)
  let a5 = al.unsafe_get(5)
  let a6 = al.unsafe_get(6)
  let a7 = al.unsafe_get(7)
  let a8 = al.unsafe_get(8)
  let l0 = a0 | (a1 << 29) | (a2 << 58)
  let l1 = (a2 >> 6) | (a3 << 23) | (a4 << 52)
  let l2 = (a4 >> 12) | (a5 << 17) | (a6 << 46)
  let l3 = (a6 >> 18) | (a7 << 11) | (a8 << 40)
  @core.U256::from_limbs(l0, l1, l2, l3)
}

///|
fn fe9_limbs_is_zero_mask(al : FixedArray[UInt64]) -> UInt64 {
  let d = al.unsafe_get(0) |
    al.unsafe_get(1) |
    al.unsafe_get(2) |
    al.unsafe_get(3) |
    al.unsafe_get(4) |
    al.unsafe_get(5) |
    al.unsafe_get(6) |
    al.unsafe_get(7) |
    al.unsafe_get(8)
  let nz = (d | (0UL - d)) >> 63
  0UL - (1UL ^ nz)
}

///|
fn fe9_limbs_eq_mask(
  al : FixedArray[UInt64],
  bl : FixedArray[UInt64],
) -> UInt64 {
  let d = (al.unsafe_get(0) ^ bl.unsafe_get(0)) |
    (al.unsafe_get(1) ^ bl.unsafe_get(1)) |
    (al.unsafe_get(2) ^ bl.unsafe_get(2)) |
    (al.unsafe_get(3) ^ bl.unsafe_get(3)) |
    (al.unsafe_get(4) ^ bl.unsafe_get(4)) |
    (al.unsafe_get(5) ^ bl.unsafe_get(5)) |
    (al.unsafe_get(6) ^ bl.unsafe_get(6)) |
    (al.unsafe_get(7) ^ bl.unsafe_get(7)) |
    (al.unsafe_get(8) ^ bl.unsafe_get(8))
  let nz = (d | (0UL - d)) >> 63
  0UL - (1UL ^ nz)
}

///|
fn fe9_limbs_ct_select(
  d : FixedArray[UInt64],
  mask : UInt64,
  t : FixedArray[UInt64],
  f : FixedArray[UInt64],
) -> Unit {
  let f0 = f.unsafe_get(0)
  d.unsafe_set(0, f0 ^ (mask & (t.unsafe_get(0) ^ f0)))
  let f1 = f.unsafe_get(1)
  d.unsafe_set(1, f1 ^ (mask & (t.unsafe_get(1) ^ f1)))
  let f2 = f.unsafe_get(2)
  d.unsafe_set(2, f2 ^ (mask & (t.unsafe_get(2) ^ f2)))
  let f3 = f.unsafe_get(3)
  d.unsafe_set(3, f3 ^ (mask & (t.unsafe_get(3) ^ f3)))
  let f4 = f.unsafe_get(4)
  d.unsafe_set(4, f4 ^ (mask & (t.unsafe_get(4) ^ f4)))
  let f5 = f.unsafe_get(5)
  d.unsafe_set(5, f5 ^ (mask & (t.unsafe_get(5) ^ f5)))
  let f6 = f.unsafe_get(6)
  d.unsafe_set(6, f6 ^ (mask & (t.unsafe_get(6) ^ f6)))
  let f7 = f.unsafe_get(7)
  d.unsafe_set(7, f7 ^ (mask & (t.unsafe_get(7) ^ f7)))
  let f8 = f.unsafe_get(8)
  d.unsafe_set(8, f8 ^ (mask & (t.unsafe_get(8) ^ f8)))
}

///|
fn fe9_table_load_raw(
  s : FixedArray[UInt64],
  count : Int,
  idx : Int,
  d : FixedArray[UInt64],
) -> Bool {
  if idx < 0 || count < 0 || count > FE9_TABLE_MAX_COUNT || idx >= count {
    return false
  }
  let off = idx * 9
  if off < 0 || off > s.length() - 9 || d.length() < 9 {
    return false
  }
  d.unsafe_set(0, s.unsafe_get(off))
  d.unsafe_set(1, s.unsafe_get(off + 1))
  d.unsafe_set(2, s.unsafe_get(off + 2))
  d.unsafe_set(3, s.unsafe_get(off + 3))
  d.unsafe_set(4, s.unsafe_get(off + 4))
  d.unsafe_set(5, s.unsafe_get(off + 5))
  d.unsafe_set(6, s.unsafe_get(off + 6))
  d.unsafe_set(7, s.unsafe_get(off + 7))
  d.unsafe_set(8, s.unsafe_get(off + 8))
  true
}

///|
fn fe9_table_store_raw(
  d : FixedArray[UInt64],
  count : Int,
  idx : Int,
  s : FixedArray[UInt64],
) -> Bool {
  if idx < 0 || count < 0 || count > FE9_TABLE_MAX_COUNT || idx >= count {
    return false
  }
  let off = idx * 9
  if off < 0 || off > d.length() - 9 || s.length() < 9 {
    return false
  }
  d.unsafe_set(off, s.unsafe_get(0))
  d.unsafe_set(off + 1, s.unsafe_get(1))
  d.unsafe_set(off + 2, s.unsafe_get(2))
  d.unsafe_set(off + 3, s.unsafe_get(3))
  d.unsafe_set(off + 4, s.unsafe_get(4))
  d.unsafe_set(off + 5, s.unsafe_get(5))
  d.unsafe_set(off + 6, s.unsafe_get(6))
  d.unsafe_set(off + 7, s.unsafe_get(7))
  d.unsafe_set(off + 8, s.unsafe_get(8))
  true
}

///|
fn fe9_table_copy_range_raw(
  d : FixedArray[UInt64],
  d_count : Int,
  dst_start : Int,
  s : FixedArray[UInt64],
  s_count : Int,
  src_start : Int,
  count : Int,
) -> Bool {
  if count < 0 ||
    dst_start < 0 ||
    src_start < 0 ||
    d_count < 0 ||
    s_count < 0 ||
    d_count > FE9_TABLE_MAX_COUNT ||
    s_count > FE9_TABLE_MAX_COUNT ||
    dst_start > d_count ||
    src_start > s_count ||
    count > d_count - dst_start ||
    count > s_count - src_start {
    return false
  }
  let n_words = count * 9
  let d_off = dst_start * 9
  let s_off = src_start * 9
  if d_off > d.length() - n_words || s_off > s.length() - n_words {
    return false
  }
  if n_words == 0 {
    return true
  }
  if physical_equal(d, s) {
    if d_off == s_off {
      return true
    }
    if d_off > s_off {
      for i = n_words - 1; i >= 0; i = i - 1 {
        d.unsafe_set(d_off + i, s.unsafe_get(s_off + i))
      }
      return true
    }
  }
  for i = 0; i < n_words; i = i + 1 {
    d.unsafe_set(d_off + i, s.unsafe_get(s_off + i))
  }
  true
}

///|
fn fe9_table_ct_lookup_comb_pair_raw(
  cx : FixedArray[UInt64],
  cx_count : Int,
  cy : FixedArray[UInt64],
  cy_count : Int,
  group_idx : Int,
  nib : UInt64,
  px : FixedArray[UInt64],
  py : FixedArray[UInt64],
) -> Bool {
  let (group_ok_x, g_off) = @proof_kernels.comb_15_group_bounds_ok(
    group_idx,
    cx_count,
    cx.length(),
  )
  let (group_ok_y, g_off_y) = @proof_kernels.comb_15_group_bounds_ok(
    group_idx,
    cy_count,
    cy.length(),
  )
  if !group_ok_x ||
    !group_ok_y ||
    g_off != g_off_y ||
    !@proof_kernels.comb_table_15_offset_in_bounds(g_off, cx.length()) ||
    !@proof_kernels.comb_table_15_offset_in_bounds(g_off, cy.length()) ||
    px.length() < 9 ||
    py.length() < 9 {
    return false
  }
  for limb_i = 0; limb_i < 9; limb_i = limb_i + 1 {
    px.unsafe_set(limb_i, cx.unsafe_get(g_off + limb_i))
    py.unsafe_set(limb_i, cy.unsafe_get(g_off + limb_i))
  }
  for d = 2; d <= 15; d = d + 1 {
    let diff = nib ^ d.to_uint64()
    let nz_bit = (diff | (0UL - diff)) >> 63
    let eq_mask = 0UL - (1UL ^ nz_bit)
    let off = g_off + (d - 1) * 9
    for limb_i = 0; limb_i < 9; limb_i = limb_i + 1 {
      let cur_x = px.unsafe_get(limb_i)
      px.unsafe_set(
        limb_i,
        cur_x ^ (eq_mask & (cx.unsafe_get(off + limb_i) ^ cur_x)),
      )
      let cur_y = py.unsafe_get(limb_i)
      py.unsafe_set(
        limb_i,
        cur_y ^ (eq_mask & (cy.unsafe_get(off + limb_i) ^ cur_y)),
      )
    }
  }
  true
}

///|
fn fe9_table_wipe_raw(data : FixedArray[UInt64]) -> Unit {
  let n = data.length()
  for i = 0; i < n; i = i + 1 {
    data.unsafe_set(i, 0UL)
  }
}

// ============================================================================
// Fe9TableSecp256k1 & Fe9TableP256 public nominal methods
// ============================================================================

///|
/// Checked constructor rejecting negative or oversized counts
/// (`count < 0 || count > FE9_TABLE_MAX_COUNT`) BEFORE multiplying `count * 9` (`SOL-01`).
pub fn Fe9TableSecp256k1::new_checked(count : Int) -> Fe9TableSecp256k1? {
  if count < 0 || count > FE9_TABLE_MAX_COUNT {
    return None
  }
  Some({ data: FixedArray::make(count * 9, 0UL), count })
}

///|
/// Allocate a zero-initialized `secp256k1` table of `count` slots.
/// Aborts on negative or oversized counts (`count < 0 || count > FE9_TABLE_MAX_COUNT`).
pub fn Fe9TableSecp256k1::new(count : Int) -> Fe9TableSecp256k1 {
  match Fe9TableSecp256k1::new_checked(count) {
    Some(t) => t
    None =>
      abort("Fe9TableSecp256k1::new: count out of safe bounds [0, 65536]")
  }
}

///|
pub fn Fe9TableSecp256k1::len(self : Fe9TableSecp256k1) -> Int {
  self.count
}

///|
/// Load element `idx` from `self` into `Fe9Secp256k1` `dst`. Returns `false` if out of range.
pub fn Fe9TableSecp256k1::load_into(
  self : Fe9TableSecp256k1,
  idx : Int,
  dst : Fe9Secp256k1,
) -> Bool {
  fe9_table_load_raw(self.data, self.count, idx, dst.limbs)
}

///|
/// Store `Fe9Secp256k1` `src` into slot `idx` of `self`. Returns `false` if out of range.
pub fn Fe9TableSecp256k1::store_from(
  self : Fe9TableSecp256k1,
  idx : Int,
  src : Fe9Secp256k1,
) -> Bool {
  fe9_table_store_raw(self.data, self.count, idx, src.limbs)
}

///|
/// Copy `count` elements from `src[src_start..]` into `self[dst_start..]` (same curve).
/// Overlapping same-table copies are handled safely with `memmove` semantics.
pub fn Fe9TableSecp256k1::copy_range_from(
  self : Fe9TableSecp256k1,
  dst_start : Int,
  src : Fe9TableSecp256k1,
  src_start : Int,
  count : Int,
) -> Bool {
  fe9_table_copy_range_raw(
    self.data,
    self.count,
    dst_start,
    src.data,
    src.count,
    src_start,
    count,
  )
}

///|
/// Constant-time 15-entry Comb lookup for public `group_idx` and secret `nib in 0..15`
/// over `secp256k1` tables `(comb_x, comb_y)` into `(out_x, out_y)`.
pub fn Fe9TableSecp256k1::ct_lookup_comb_pair(
  comb_x : Fe9TableSecp256k1,
  comb_y : Fe9TableSecp256k1,
  group_idx : Int,
  nib : UInt64,
  out_x : Fe9Secp256k1,
  out_y : Fe9Secp256k1,
) -> Bool {
  fe9_table_ct_lookup_comb_pair_raw(
    comb_x.data,
    comb_x.count,
    comb_y.data,
    comb_y.count,
    group_idx,
    nib,
    out_x.limbs,
    out_y.limbs,
  )
}

///|
/// Explicitly zero all words in `self` (best-effort managed-heap scratch wipe).
pub fn Fe9TableSecp256k1::wipe(self : Fe9TableSecp256k1) -> Unit {
  fe9_table_wipe_raw(self.data)
}

///|
/// Checked constructor rejecting negative or oversized counts
/// (`count < 0 || count > FE9_TABLE_MAX_COUNT`) BEFORE multiplying `count * 9` (`SOL-01`).
pub fn Fe9TableP256::new_checked(count : Int) -> Fe9TableP256? {
  if count < 0 || count > FE9_TABLE_MAX_COUNT {
    return None
  }
  Some({ data: FixedArray::make(count * 9, 0UL), count })
}

///|
/// Allocate a zero-initialized `P-256` table of `count` slots.
/// Aborts on negative or oversized counts (`count < 0 || count > FE9_TABLE_MAX_COUNT`).
pub fn Fe9TableP256::new(count : Int) -> Fe9TableP256 {
  match Fe9TableP256::new_checked(count) {
    Some(t) => t
    None => abort("Fe9TableP256::new: count out of safe bounds [0, 65536]")
  }
}

///|
pub fn Fe9TableP256::len(self : Fe9TableP256) -> Int {
  self.count
}

///|
/// Load element `idx` from `self` into `Fe9P256` `dst`. Returns `false` if out of range.
pub fn Fe9TableP256::load_into(
  self : Fe9TableP256,
  idx : Int,
  dst : Fe9P256,
) -> Bool {
  fe9_table_load_raw(self.data, self.count, idx, dst.limbs)
}

///|
/// Store `Fe9P256` `src` into slot `idx` of `self`. Returns `false` if out of range.
pub fn Fe9TableP256::store_from(
  self : Fe9TableP256,
  idx : Int,
  src : Fe9P256,
) -> Bool {
  fe9_table_store_raw(self.data, self.count, idx, src.limbs)
}

///|
/// Copy `count` elements from `src[src_start..]` into `self[dst_start..]` (same curve).
/// Overlapping same-table copies are handled safely with `memmove` semantics.
pub fn Fe9TableP256::copy_range_from(
  self : Fe9TableP256,
  dst_start : Int,
  src : Fe9TableP256,
  src_start : Int,
  count : Int,
) -> Bool {
  fe9_table_copy_range_raw(
    self.data,
    self.count,
    dst_start,
    src.data,
    src.count,
    src_start,
    count,
  )
}

///|
/// Constant-time 15-entry Comb lookup for public `group_idx` and secret `nib in 0..15`
/// over `P-256` tables `(comb_x, comb_y)` into `(out_x, out_y)`.
pub fn Fe9TableP256::ct_lookup_comb_pair(
  comb_x : Fe9TableP256,
  comb_y : Fe9TableP256,
  group_idx : Int,
  nib : UInt64,
  out_x : Fe9P256,
  out_y : Fe9P256,
) -> Bool {
  fe9_table_ct_lookup_comb_pair_raw(
    comb_x.data,
    comb_x.count,
    comb_y.data,
    comb_y.count,
    group_idx,
    nib,
    out_x.limbs,
    out_y.limbs,
  )
}

///|
/// Explicitly zero all words in `self` (best-effort managed-heap scratch wipe).
pub fn Fe9TableP256::wipe(self : Fe9TableP256) -> Unit {
  fe9_table_wipe_raw(self.data)
}

// ============================================================================
// Curve-Typed Element Helpers: secp256k1 & P-256
// ============================================================================

///|
/// Allocate canonical zero `secp256k1` `Fe9Secp256k1` element.
pub fn fe9_secp_zero() -> Fe9Secp256k1 {
  { limbs: FixedArray::make(9, 0UL) }
}

///|
/// Explicitly zero all 9 limbs of `dst` (best-effort managed-heap scratch wipe, `CAG-24/25`).
pub fn fe9_secp_wipe(dst : Fe9Secp256k1) -> Unit {
  fe9_limbs_wipe(dst.limbs)
}

///|
pub fn fe9_secp_copy(dst : Fe9Secp256k1, src : Fe9Secp256k1) -> Unit {
  fe9_limbs_copy(dst.limbs, src.limbs)
}

///|
pub fn fe9_secp_set_u64(dst : Fe9Secp256k1, v : UInt64) -> Unit {
  fe9_limbs_set_u64(dst.limbs, v)
}

///|
/// Canonical unpack of arbitrary `U256` into `secp256k1` `Fe9Secp256k1` (`< p_secp256k1`).
pub fn fe9_secp_from_u256(dst : Fe9Secp256k1, x : @core.U256) -> Unit {
  fe9_from_u256_raw(dst.limbs, ct_sub_if_ge_pure(x, k_secp256k1_p))
}

///|
/// Checked canonical constructor for `secp256k1` `Fe9Secp256k1` from raw 29-bit limb array
/// (public-input path only). Strictly requires `src.length() == 9` (rejecting both short `< 9`
/// and overlong `> 9` arrays) and `src[i] <= 0x1FFF_FFFFUL` (`< 2^29`) for all 9 limbs;
/// canonically reduces any valid 9×29-bit value (including `>= p`) into `[0, p_secp256k1 - 1]`
/// with `l0..l7 < 2^29` and `l8 < 2^24`.
pub fn fe9_secp_from_raw_limbs(src : FixedArray[UInt64]) -> Fe9Secp256k1? {
  if src.length() != 9 {
    return None
  }
  for i = 0; i < 9; i = i + 1 {
    if src[i] > FE9_M29 {
      return None
    }
  }
  let out = fe9_secp_zero()
  fe9_secp_reduce_d17(
    out.limbs,
    src[0],
    src[1],
    src[2],
    src[3],
    src[4],
    src[5],
    src[6],
    src[7],
    src[8],
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
  )
  Some(out)
}

///|
/// Pack canonical `Fe9Secp256k1` (`l0..l7 < 2^29`, `l8 < 2^24`, `< p_secp256k1`) into `U256`.
/// Explicit domain erasure: converts a `secp256k1` field element to an untyped integer.
pub fn fe9_secp_to_u256(a : Fe9Secp256k1) -> @core.U256 {
  fe9_limbs_to_u256(a.limbs)
}

///|
/// Branchless CT zero check: returns `0xFFFF_FFFF_FFFF_FFFFUL` if `a == 0`, else `0UL`.
pub fn fe9_secp_is_zero_mask(a : Fe9Secp256k1) -> UInt64 {
  fe9_limbs_is_zero_mask(a.limbs)
}

///|
pub fn fe9_secp_is_zero(a : Fe9Secp256k1) -> Bool {
  fe9_secp_is_zero_mask(a) != 0UL
}

///|
/// Branchless CT equality mask on `Fe9Secp256k1`: returns `0xFFFF_FFFF_FFFF_FFFFUL` iff `a == b`.
pub fn fe9_secp_eq_mask(a : Fe9Secp256k1, b : Fe9Secp256k1) -> UInt64 {
  fe9_limbs_eq_mask(a.limbs, b.limbs)
}

///|
pub fn fe9_secp_eq(a : Fe9Secp256k1, b : Fe9Secp256k1) -> Bool {
  fe9_secp_eq_mask(a, b) != 0UL
}

///|
/// Branchless CT select on `Fe9Secp256k1`: sets `dst = if_true` when
/// `mask == 0xFFFF_FFFF_FFFF_FFFFUL`, else `if_false` when `mask == 0UL`.
pub fn fe9_secp_ct_select(
  dst : Fe9Secp256k1,
  mask : UInt64,
  if_true : Fe9Secp256k1,
  if_false : Fe9Secp256k1,
) -> Unit {
  fe9_limbs_ct_select(dst.limbs, mask, if_true.limbs, if_false.limbs)
}

///|
/// Allocate canonical zero `P-256` `Fe9P256` element.
pub fn fe9_p256_zero() -> Fe9P256 {
  { limbs: FixedArray::make(9, 0UL) }
}

///|
/// Explicitly zero all 9 limbs of `dst` (best-effort managed-heap scratch wipe, `CAG-24/25`).
pub fn fe9_p256_wipe(dst : Fe9P256) -> Unit {
  fe9_limbs_wipe(dst.limbs)
}

///|
pub fn fe9_p256_copy(dst : Fe9P256, src : Fe9P256) -> Unit {
  fe9_limbs_copy(dst.limbs, src.limbs)
}

///|
pub fn fe9_p256_set_u64(dst : Fe9P256, v : UInt64) -> Unit {
  fe9_limbs_set_u64(dst.limbs, v)
}

///|
/// Canonical unpack of arbitrary `U256` into `P-256` `Fe9P256` (`< p_P256`).
pub fn fe9_p256_from_u256(dst : Fe9P256, x : @core.U256) -> Unit {
  fe9_from_u256_raw(dst.limbs, ct_sub_if_ge_pure(x, k_p256_p))
}

///|
/// Checked canonical constructor for `P-256` `Fe9P256` from raw 29-bit limb array
/// (public-input path only). Strictly requires `src.length() == 9` (rejecting both short `< 9`
/// and overlong `> 9` arrays) and `src[i] <= 0x1FFF_FFFFUL` (`< 2^29`) for all 9 limbs;
/// canonically reduces any valid 9×29-bit value (including `>= p`) into `[0, p_P256 - 1]`
/// with `l0..l7 < 2^29` and `l8 < 2^24`.
pub fn fe9_p256_from_raw_limbs(src : FixedArray[UInt64]) -> Fe9P256? {
  if src.length() != 9 {
    return None
  }
  for i = 0; i < 9; i = i + 1 {
    if src[i] > FE9_M29 {
      return None
    }
  }
  let out = fe9_p256_zero()
  fe9_p256_reduce_d17(
    out.limbs,
    src[0],
    src[1],
    src[2],
    src[3],
    src[4],
    src[5],
    src[6],
    src[7],
    src[8],
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
    0UL,
  )
  Some(out)
}

///|
/// Pack canonical `Fe9P256` (`l0..l7 < 2^29`, `l8 < 2^24`, `< p_P256`) into `U256`.
/// Explicit domain erasure: converts a `P-256` field element to an untyped integer.
pub fn fe9_p256_to_u256(a : Fe9P256) -> @core.U256 {
  fe9_limbs_to_u256(a.limbs)
}

///|
/// Branchless CT zero check: returns `0xFFFF_FFFF_FFFF_FFFFUL` if `a == 0`, else `0UL`.
pub fn fe9_p256_is_zero_mask(a : Fe9P256) -> UInt64 {
  fe9_limbs_is_zero_mask(a.limbs)
}

///|
pub fn fe9_p256_is_zero(a : Fe9P256) -> Bool {
  fe9_p256_is_zero_mask(a) != 0UL
}

///|
/// Branchless CT equality mask on `Fe9P256`: returns `0xFFFF_FFFF_FFFF_FFFFUL` iff `a == b`.
pub fn fe9_p256_eq_mask(a : Fe9P256, b : Fe9P256) -> UInt64 {
  fe9_limbs_eq_mask(a.limbs, b.limbs)
}

///|
pub fn fe9_p256_eq(a : Fe9P256, b : Fe9P256) -> Bool {
  fe9_p256_eq_mask(a, b) != 0UL
}

///|
/// Branchless CT select on `Fe9P256`: sets `dst = if_true` when
/// `mask == 0xFFFF_FFFF_FFFF_FFFFUL`, else `if_false` when `mask == 0UL`.
pub fn fe9_p256_ct_select(
  dst : Fe9P256,
  mask : UInt64,
  if_true : Fe9P256,
  if_false : Fe9P256,
) -> Unit {
  fe9_limbs_ct_select(dst.limbs, mask, if_true.limbs, if_false.limbs)
}

// ============================================================================
// secp256k1 9×29-bit field engine (`p = 2^256 - 2^32 - 977`)
// ============================================================================

///|
pub fn fe9_secp_from_fp(dst : Fe9Secp256k1, x : FpSecp256k1) -> Unit {
  fe9_from_u256_raw(dst.limbs, x.inner)
}

///|
/// Convert canonical `Fe9Secp256k1` to `FpSecp256k1`, enforcing canonical `< p` reduction.
pub fn fe9_secp_to_fp(a : Fe9Secp256k1) -> FpSecp256k1 {
  { inner: ct_sub_if_ge_pure(fe9_secp_to_u256(a), k_secp256k1_p) }
}

///|
/// Branchless canonicalize `0 <= r < 2p` into `[0, p - 1]` and store into `out`.
/// Uses `r >= p <=> r + 2^32 + 977 >= 2^256` (`2^32 = 8 * 2^29`).
fn fe9_secp_store_canon(
  out : FixedArray[UInt64],
  r0 : UInt64,
  r1 : UInt64,
  r2 : UInt64,
  r3 : UInt64,
  r4 : UInt64,
  r5 : UInt64,
  r6 : UInt64,
  r7 : UInt64,
  r8 : UInt64,
) -> Unit {
  let u0 = r0 + 977UL
  let s0 = u0 & FE9_M29
  let u1 = r1 + 8UL + (u0 >> 29)
  let s1 = u1 & FE9_M29
  let u2 = r2 + (u1 >> 29)
  let s2 = u2 & FE9_M29
  let u3 = r3 + (u2 >> 29)
  let s3 = u3 & FE9_M29
  let u4 = r4 + (u3 >> 29)
  let s4 = u4 & FE9_M29
  let u5 = r5 + (u4 >> 29)
  let s5 = u5 & FE9_M29
  let u6 = r6 + (u5 >> 29)
  let s6 = u6 & FE9_M29
  let u7 = r7 + (u6 >> 29)
  let s7 = u7 & FE9_M29
  let u8 = r8 + (u7 >> 29)
  let ge = u8 >> 24
  let s8 = u8 & FE9_M24
  let ge_nz = (ge | (0UL - ge)) >> 63
  let mask = 0UL - ge_nz
  out.unsafe_set(0, r0 ^ (mask & (r0 ^ s0)))
  out.unsafe_set(1, r1 ^ (mask & (r1 ^ s1)))
  out.unsafe_set(2, r2 ^ (mask & (r2 ^ s2)))
  out.unsafe_set(3, r3 ^ (mask & (r3 ^ s3)))
  out.unsafe_set(4, r4 ^ (mask & (r4 ^ s4)))
  out.unsafe_set(5, r5 ^ (mask & (r5 ^ s5)))
  out.unsafe_set(6, r6 ^ (mask & (r6 ^ s6)))
  out.unsafe_set(7, r7 ^ (mask & (r7 ^ s7)))
  out.unsafe_set(8, r8 ^ (mask & (r8 ^ s8)))
}

///|
/// Reduce 17 raw schoolbook sums `d0..d16` (`< 9 * 2^58 < 2^62`) mod secp256k1 `p`
/// into canonical `out` in `[0, p - 1]`.
fn fe9_secp_reduce_d17(
  out : FixedArray[UInt64],
  d0 : UInt64,
  d1 : UInt64,
  d2 : UInt64,
  d3 : UInt64,
  d4 : UInt64,
  d5 : UInt64,
  d6 : UInt64,
  d7 : UInt64,
  d8 : UInt64,
  d9 : UInt64,
  d10 : UInt64,
  d11 : UInt64,
  d12 : UInt64,
  d13 : UInt64,
  d14 : UInt64,
  d15 : UInt64,
  d16 : UInt64,
) -> Unit {
  // Stage 1: carry-propagate raw schoolbook sums into 29-bit limbs s0..s8, h0..h8
  let s0 = d0 & FE9_M29
  let x1 = d1 + (d0 >> 29)
  let s1 = x1 & FE9_M29
  let x2 = d2 + (x1 >> 29)
  let s2 = x2 & FE9_M29
  let x3 = d3 + (x2 >> 29)
  let s3 = x3 & FE9_M29
  let x4 = d4 + (x3 >> 29)
  let s4 = x4 & FE9_M29
  let x5 = d5 + (x4 >> 29)
  let s5 = x5 & FE9_M29
  let x6 = d6 + (x5 >> 29)
  let s6 = x6 & FE9_M29
  let x7 = d7 + (x6 >> 29)
  let s7 = x7 & FE9_M29
  let x8 = d8 + (x7 >> 29)
  let s8 = x8 & FE9_M29
  let x9 = d9 + (x8 >> 29)
  let h0 = x9 & FE9_M29
  let x10 = d10 + (x9 >> 29)
  let h1 = x10 & FE9_M29
  let x11 = d11 + (x10 >> 29)
  let h2 = x11 & FE9_M29
  let x12 = d12 + (x11 >> 29)
  let h3 = x12 & FE9_M29
  let x13 = d13 + (x12 >> 29)
  let h4 = x13 & FE9_M29
  let x14 = d14 + (x13 >> 29)
  let h5 = x14 & FE9_M29
  let x15 = d15 + (x14 >> 29)
  let h6 = x15 & FE9_M29
  let x16 = d16 + (x15 >> 29)
  let h7 = x16 & FE9_M29
  let h8 = x16 >> 29 // < 2^19

  // Stage 2: fold h0..h8 via `2^261 == 256 * 2^29 + 31264 (mod p)`
  let t0 = s0 + h0 * 31264UL
  let t1 = s1 + h1 * 31264UL + (h0 << 8) + (t0 >> 29)
  let t2 = s2 + h2 * 31264UL + (h1 << 8) + (t1 >> 29)
  let t3 = s3 + h3 * 31264UL + (h2 << 8) + (t2 >> 29)
  let t4 = s4 + h4 * 31264UL + (h3 << 8) + (t3 >> 29)
  let t5 = s5 + h5 * 31264UL + (h4 << 8) + (t4 >> 29)
  let t6 = s6 + h6 * 31264UL + (h5 << 8) + (t5 >> 29)
  let t7 = s7 + h7 * 31264UL + (h6 << 8) + (t6 >> 29)
  let t8 = s8 + h8 * 31264UL + (h7 << 8) + (t7 >> 29)
  let top = (h8 << 8) + (t8 >> 29) // < 2^28

  // Stage 3: fold `top * 2^261 = top * 31264 + (top << 8) * 2^29`
  let v0 = (t0 & FE9_M29) + top * 31264UL
  let v1 = (t1 & FE9_M29) + (top << 8) + (v0 >> 29)
  let v2 = (t2 & FE9_M29) + (v1 >> 29)
  let v3 = (t3 & FE9_M29) + (v2 >> 29)
  let v4 = (t4 & FE9_M29) + (v3 >> 29)
  let v5 = (t5 & FE9_M29) + (v4 >> 29)
  let v6 = (t6 & FE9_M29) + (v5 >> 29)
  let v7 = (t7 & FE9_M29) + (v6 >> 29)
  let v8 = (t8 & FE9_M29) + (v7 >> 29)

  // Stage 4: fold overflow above 2^256 (`ov = v8 >> 24 <= 32`) via `2^256 == 8 * 2^29 + 977`
  let ov = v8 >> 24
  let w0 = (v0 & FE9_M29) + ov * 977UL
  let w1 = (v1 & FE9_M29) + (ov << 3) + (w0 >> 29)
  let w2 = (v2 & FE9_M29) + (w1 >> 29)
  let w3 = (v3 & FE9_M29) + (w2 >> 29)
  let w4 = (v4 & FE9_M29) + (w3 >> 29)
  let w5 = (v5 & FE9_M29) + (w4 >> 29)
  let w6 = (v6 & FE9_M29) + (w5 >> 29)
  let w7 = (v7 & FE9_M29) + (w6 >> 29)
  let w8 = (v8 & FE9_M24) + (w7 >> 29)
  // Guaranteed: val(w0..w8) < 2^256 + 32 * (2^32 + 977) < 2p
  fe9_secp_store_canon(
    out,
    w0 & FE9_M29,
    w1 & FE9_M29,
    w2 & FE9_M29,
    w3 & FE9_M29,
    w4 & FE9_M29,
    w5 & FE9_M29,
    w6 & FE9_M29,
    w7 & FE9_M29,
    w8,
  )
}

///|
/// Zero-allocation `secp256k1` `Fe9` multiplication (`81` `UInt64` muls).
pub fn fe9_secp_mul(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
  b_fe : Fe9Secp256k1,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let b = b_fe.limbs
  let a0 = a.unsafe_get(0)
  let a1 = a.unsafe_get(1)
  let a2 = a.unsafe_get(2)
  let a3 = a.unsafe_get(3)
  let a4 = a.unsafe_get(4)
  let a5 = a.unsafe_get(5)
  let a6 = a.unsafe_get(6)
  let a7 = a.unsafe_get(7)
  let a8 = a.unsafe_get(8)
  let b0 = b.unsafe_get(0)
  let b1 = b.unsafe_get(1)
  let b2 = b.unsafe_get(2)
  let b3 = b.unsafe_get(3)
  let b4 = b.unsafe_get(4)
  let b5 = b.unsafe_get(5)
  let b6 = b.unsafe_get(6)
  let b7 = b.unsafe_get(7)
  let b8 = b.unsafe_get(8)

  let d0 = a0 * b0
  let d1 = a0 * b1 + a1 * b0
  let d2 = a0 * b2 + a1 * b1 + a2 * b0
  let d3 = a0 * b3 + a1 * b2 + a2 * b1 + a3 * b0
  let d4 = a0 * b4 + a1 * b3 + a2 * b2 + a3 * b1 + a4 * b0
  let d5 = a0 * b5 + a1 * b4 + a2 * b3 + a3 * b2 + a4 * b1 + a5 * b0
  let d6 = a0 * b6 + a1 * b5 + a2 * b4 + a3 * b3 + a4 * b2 + a5 * b1 + a6 * b0
  let d7 = a0 * b7 +
    a1 * b6 +
    a2 * b5 +
    a3 * b4 +
    a4 * b3 +
    a5 * b2 +
    a6 * b1 +
    a7 * b0
  let d8 = a0 * b8 +
    a1 * b7 +
    a2 * b6 +
    a3 * b5 +
    a4 * b4 +
    a5 * b3 +
    a6 * b2 +
    a7 * b1 +
    a8 * b0
  let d9 = a1 * b8 +
    a2 * b7 +
    a3 * b6 +
    a4 * b5 +
    a5 * b4 +
    a6 * b3 +
    a7 * b2 +
    a8 * b1
  let d10 = a2 * b8 +
    a3 * b7 +
    a4 * b6 +
    a5 * b5 +
    a6 * b4 +
    a7 * b3 +
    a8 * b2
  let d11 = a3 * b8 + a4 * b7 + a5 * b6 + a6 * b5 + a7 * b4 + a8 * b3
  let d12 = a4 * b8 + a5 * b7 + a6 * b6 + a7 * b5 + a8 * b4
  let d13 = a5 * b8 + a6 * b7 + a7 * b6 + a8 * b5
  let d14 = a6 * b8 + a7 * b7 + a8 * b6
  let d15 = a7 * b8 + a8 * b7
  let d16 = a8 * b8

  fe9_secp_reduce_d17(
    out, d0, d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11, d12, d13, d14, d15,
    d16,
  )
}

///|
/// Zero-allocation `secp256k1` `Fe9` squaring (**45** `UInt64` muls exploiting symmetry!).
pub fn fe9_secp_sqr(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let a0 = a.unsafe_get(0)
  let a1 = a.unsafe_get(1)
  let a2 = a.unsafe_get(2)
  let a3 = a.unsafe_get(3)
  let a4 = a.unsafe_get(4)
  let a5 = a.unsafe_get(5)
  let a6 = a.unsafe_get(6)
  let a7 = a.unsafe_get(7)
  let a8 = a.unsafe_get(8)

  let a0_2 = a0 << 1
  let a1_2 = a1 << 1
  let a2_2 = a2 << 1
  let a3_2 = a3 << 1
  let a4_2 = a4 << 1
  let a5_2 = a5 << 1
  let a6_2 = a6 << 1
  let a7_2 = a7 << 1

  let d0 = a0 * a0
  let d1 = a0_2 * a1
  let d2 = a0_2 * a2 + a1 * a1
  let d3 = a0_2 * a3 + a1_2 * a2
  let d4 = a0_2 * a4 + a1_2 * a3 + a2 * a2
  let d5 = a0_2 * a5 + a1_2 * a4 + a2_2 * a3
  let d6 = a0_2 * a6 + a1_2 * a5 + a2_2 * a4 + a3 * a3
  let d7 = a0_2 * a7 + a1_2 * a6 + a2_2 * a5 + a3_2 * a4
  let d8 = a0_2 * a8 + a1_2 * a7 + a2_2 * a6 + a3_2 * a5 + a4 * a4
  let d9 = a1_2 * a8 + a2_2 * a7 + a3_2 * a6 + a4_2 * a5
  let d10 = a2_2 * a8 + a3_2 * a7 + a4_2 * a6 + a5 * a5
  let d11 = a3_2 * a8 + a4_2 * a7 + a5_2 * a6
  let d12 = a4_2 * a8 + a5_2 * a7 + a6 * a6
  let d13 = a5_2 * a8 + a6_2 * a7
  let d14 = a6_2 * a8 + a7 * a7
  let d15 = a7_2 * a8
  let d16 = a8 * a8

  fe9_secp_reduce_d17(
    out, d0, d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11, d12, d13, d14, d15,
    d16,
  )
}

///|
pub fn fe9_secp_add(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
  b_fe : Fe9Secp256k1,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let b = b_fe.limbs
  let w0 = a.unsafe_get(0) + b.unsafe_get(0)
  let w1 = a.unsafe_get(1) + b.unsafe_get(1) + (w0 >> 29)
  let w2 = a.unsafe_get(2) + b.unsafe_get(2) + (w1 >> 29)
  let w3 = a.unsafe_get(3) + b.unsafe_get(3) + (w2 >> 29)
  let w4 = a.unsafe_get(4) + b.unsafe_get(4) + (w3 >> 29)
  let w5 = a.unsafe_get(5) + b.unsafe_get(5) + (w4 >> 29)
  let w6 = a.unsafe_get(6) + b.unsafe_get(6) + (w5 >> 29)
  let w7 = a.unsafe_get(7) + b.unsafe_get(7) + (w6 >> 29)
  let w8 = a.unsafe_get(8) + b.unsafe_get(8) + (w7 >> 29)
  fe9_secp_store_canon(
    out,
    w0 & FE9_M29,
    w1 & FE9_M29,
    w2 & FE9_M29,
    w3 & FE9_M29,
    w4 & FE9_M29,
    w5 & FE9_M29,
    w6 & FE9_M29,
    w7 & FE9_M29,
    w8,
  )
}

///|
pub fn fe9_secp_sub(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
  b_fe : Fe9Secp256k1,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let b = b_fe.limbs
  let d0 = a.unsafe_get(0).reinterpret_as_int64() +
    SECP_P0 -
    b.unsafe_get(0).reinterpret_as_int64()
  let r0 = (d0 & FE9_M29_I64).reinterpret_as_uint64()
  let d1 = a.unsafe_get(1).reinterpret_as_int64() +
    SECP_P1 -
    b.unsafe_get(1).reinterpret_as_int64() +
    (d0 >> 29)
  let r1 = (d1 & FE9_M29_I64).reinterpret_as_uint64()
  let d2 = a.unsafe_get(2).reinterpret_as_int64() +
    SECP_P2 -
    b.unsafe_get(2).reinterpret_as_int64() +
    (d1 >> 29)
  let r2 = (d2 & FE9_M29_I64).reinterpret_as_uint64()
  let d3 = a.unsafe_get(3).reinterpret_as_int64() +
    SECP_P3 -
    b.unsafe_get(3).reinterpret_as_int64() +
    (d2 >> 29)
  let r3 = (d3 & FE9_M29_I64).reinterpret_as_uint64()
  let d4 = a.unsafe_get(4).reinterpret_as_int64() +
    SECP_P4 -
    b.unsafe_get(4).reinterpret_as_int64() +
    (d3 >> 29)
  let r4 = (d4 & FE9_M29_I64).reinterpret_as_uint64()
  let d5 = a.unsafe_get(5).reinterpret_as_int64() +
    SECP_P5 -
    b.unsafe_get(5).reinterpret_as_int64() +
    (d4 >> 29)
  let r5 = (d5 & FE9_M29_I64).reinterpret_as_uint64()
  let d6 = a.unsafe_get(6).reinterpret_as_int64() +
    SECP_P6 -
    b.unsafe_get(6).reinterpret_as_int64() +
    (d5 >> 29)
  let r6 = (d6 & FE9_M29_I64).reinterpret_as_uint64()
  let d7 = a.unsafe_get(7).reinterpret_as_int64() +
    SECP_P7 -
    b.unsafe_get(7).reinterpret_as_int64() +
    (d6 >> 29)
  let r7 = (d7 & FE9_M29_I64).reinterpret_as_uint64()
  let d8 = a.unsafe_get(8).reinterpret_as_int64() +
    SECP_P8 -
    b.unsafe_get(8).reinterpret_as_int64() +
    (d7 >> 29)
  let r8 = d8.reinterpret_as_uint64()
  fe9_secp_store_canon(out, r0, r1, r2, r3, r4, r5, r6, r7, r8)
}

///|
pub fn fe9_secp_neg(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let d0 = SECP_P0 - a.unsafe_get(0).reinterpret_as_int64()
  let r0 = (d0 & FE9_M29_I64).reinterpret_as_uint64()
  let d1 = SECP_P1 - a.unsafe_get(1).reinterpret_as_int64() + (d0 >> 29)
  let r1 = (d1 & FE9_M29_I64).reinterpret_as_uint64()
  let d2 = SECP_P2 - a.unsafe_get(2).reinterpret_as_int64() + (d1 >> 29)
  let r2 = (d2 & FE9_M29_I64).reinterpret_as_uint64()
  let d3 = SECP_P3 - a.unsafe_get(3).reinterpret_as_int64() + (d2 >> 29)
  let r3 = (d3 & FE9_M29_I64).reinterpret_as_uint64()
  let d4 = SECP_P4 - a.unsafe_get(4).reinterpret_as_int64() + (d3 >> 29)
  let r4 = (d4 & FE9_M29_I64).reinterpret_as_uint64()
  let d5 = SECP_P5 - a.unsafe_get(5).reinterpret_as_int64() + (d4 >> 29)
  let r5 = (d5 & FE9_M29_I64).reinterpret_as_uint64()
  let d6 = SECP_P6 - a.unsafe_get(6).reinterpret_as_int64() + (d5 >> 29)
  let r6 = (d6 & FE9_M29_I64).reinterpret_as_uint64()
  let d7 = SECP_P7 - a.unsafe_get(7).reinterpret_as_int64() + (d6 >> 29)
  let r7 = (d7 & FE9_M29_I64).reinterpret_as_uint64()
  let d8 = SECP_P8 - a.unsafe_get(8).reinterpret_as_int64() + (d7 >> 29)
  let r8 = d8.reinterpret_as_uint64()
  fe9_secp_store_canon(out, r0, r1, r2, r3, r4, r5, r6, r7, r8)
}

///|
pub fn fe9_secp_dbl(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let w0 = a.unsafe_get(0) << 1
  let w1 = (a.unsafe_get(1) << 1) + (w0 >> 29)
  let w2 = (a.unsafe_get(2) << 1) + (w1 >> 29)
  let w3 = (a.unsafe_get(3) << 1) + (w2 >> 29)
  let w4 = (a.unsafe_get(4) << 1) + (w3 >> 29)
  let w5 = (a.unsafe_get(5) << 1) + (w4 >> 29)
  let w6 = (a.unsafe_get(6) << 1) + (w5 >> 29)
  let w7 = (a.unsafe_get(7) << 1) + (w6 >> 29)
  let w8 = (a.unsafe_get(8) << 1) + (w7 >> 29)
  fe9_secp_store_canon(
    out,
    w0 & FE9_M29,
    w1 & FE9_M29,
    w2 & FE9_M29,
    w3 & FE9_M29,
    w4 & FE9_M29,
    w5 & FE9_M29,
    w6 & FE9_M29,
    w7 & FE9_M29,
    w8,
  )
}

///|
/// Internal branchless small-constant multiply for `1 <= k <= 64` (zero overflow: `64 * 2^29 < 2^36`).
fn fe9_secp_mul_small_bounded(
  out : FixedArray[UInt64],
  a : FixedArray[UInt64],
  k : UInt64,
) -> Unit {
  let w0 = a.unsafe_get(0) * k
  let w1 = a.unsafe_get(1) * k + (w0 >> 29)
  let w2 = a.unsafe_get(2) * k + (w1 >> 29)
  let w3 = a.unsafe_get(3) * k + (w2 >> 29)
  let w4 = a.unsafe_get(4) * k + (w3 >> 29)
  let w5 = a.unsafe_get(5) * k + (w4 >> 29)
  let w6 = a.unsafe_get(6) * k + (w5 >> 29)
  let w7 = a.unsafe_get(7) * k + (w6 >> 29)
  let w8 = a.unsafe_get(8) * k + (w7 >> 29)
  let ov = w8 >> 24
  let v0 = (w0 & FE9_M29) + ov * 977UL
  let v1 = (w1 & FE9_M29) + (ov << 3) + (v0 >> 29)
  let v2 = (w2 & FE9_M29) + (v1 >> 29)
  let v3 = (w3 & FE9_M29) + (v2 >> 29)
  let v4 = (w4 & FE9_M29) + (v3 >> 29)
  let v5 = (w5 & FE9_M29) + (v4 >> 29)
  let v6 = (w6 & FE9_M29) + (v5 >> 29)
  let v7 = (w7 & FE9_M29) + (v6 >> 29)
  let v8 = (w8 & FE9_M24) + (v7 >> 29)
  fe9_secp_store_canon(
    out,
    v0 & FE9_M29,
    v1 & FE9_M29,
    v2 & FE9_M29,
    v3 & FE9_M29,
    v4 & FE9_M29,
    v5 & FE9_M29,
    v6 & FE9_M29,
    v7 & FE9_M29,
    v8,
  )
}

///|
/// Branchless CT `3 * a mod p_secp256k1` (zero branches, zero allocations).
pub fn fe9_secp_mul3(out_fe : Fe9Secp256k1, a_fe : Fe9Secp256k1) -> Unit {
  fe9_secp_mul_small_bounded(out_fe.limbs, a_fe.limbs, 3UL)
}

///|
/// Branchless CT `8 * a mod p_secp256k1` (zero branches, zero allocations).
pub fn fe9_secp_mul8(out_fe : Fe9Secp256k1, a_fe : Fe9Secp256k1) -> Unit {
  fe9_secp_mul_small_bounded(out_fe.limbs, a_fe.limbs, 8UL)
}

///|
/// Branchless CT `21 * a mod p_secp256k1` (`b3 = 3*7`, zero branches, zero allocations).
pub fn fe9_secp_mul21(out_fe : Fe9Secp256k1, a_fe : Fe9Secp256k1) -> Unit {
  fe9_secp_mul_small_bounded(out_fe.limbs, a_fe.limbs, 21UL)
}

///|
/// Branchless CT `k * a mod p_secp256k1` for small curve constants (`0 <= k <= 63`,
/// clamped via `k & 63UL` so overflow is structurally impossible with zero branches).
pub fn fe9_secp_mul_small_ct(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
  k : UInt64,
) -> Unit {
  fe9_secp_mul_small_bounded(out_fe.limbs, a_fe.limbs, k & 63UL)
}

///|
/// Multiply canonical `secp256k1` `Fe9Secp256k1` by any `k : UInt64` (`0 <= k <= UInt64::MAX`)
/// with zero `UInt64` overflow (`CAG-02`). Fast 1-pass fold for `k <= 64UL`; full `Fe9Secp256k1`
/// multiplication fallback for `k > 64UL`.
pub fn fe9_secp_mul_small(
  out_fe : Fe9Secp256k1,
  a_fe : Fe9Secp256k1,
  k : UInt64,
) -> Unit {
  if k <= 64UL {
    fe9_secp_mul_small_bounded(out_fe.limbs, a_fe.limbs, k)
  } else {
    let kf = fe9_secp_zero()
    fe9_secp_set_u64(kf, k)
    fe9_secp_mul(out_fe, a_fe, kf)
  }
}

///|
/// Constant-time `secp256k1` `a^(p - 2) mod p` on flat `Fe9Secp256k1` scratch (exact pinned chain).
pub fn fe9_secp_inv_ct(out : Fe9Secp256k1, a : Fe9Secp256k1) -> Unit {
  let x2 = fe9_secp_zero()
  let x3 = fe9_secp_zero()
  let x6 = fe9_secp_zero()
  let x9 = fe9_secp_zero()
  let x11 = fe9_secp_zero()
  let x22 = fe9_secp_zero()
  let x44 = fe9_secp_zero()
  let x88 = fe9_secp_zero()
  let x176 = fe9_secp_zero()
  let t = fe9_secp_zero()

  fe9_secp_sqr(x2, a)
  fe9_secp_mul(x2, x2, a)

  fe9_secp_sqr(x3, x2)
  fe9_secp_mul(x3, x3, a)

  fe9_secp_sqr(x6, x3)
  fe9_secp_sqr(x6, x6)
  fe9_secp_sqr(x6, x6)
  fe9_secp_mul(x6, x6, x3)

  fe9_secp_sqr(x9, x6)
  fe9_secp_sqr(x9, x9)
  fe9_secp_sqr(x9, x9)
  fe9_secp_mul(x9, x9, x3)

  fe9_secp_sqr(x11, x9)
  fe9_secp_sqr(x11, x11)
  fe9_secp_mul(x11, x11, x2)

  fe9_secp_copy(x22, x11)
  for _i = 0; _i < 11; _i = _i + 1 {
    fe9_secp_sqr(x22, x22)
  }
  fe9_secp_mul(x22, x22, x11)

  fe9_secp_copy(x44, x22)
  for _i = 0; _i < 22; _i = _i + 1 {
    fe9_secp_sqr(x44, x44)
  }
  fe9_secp_mul(x44, x44, x22)

  fe9_secp_copy(x88, x44)
  for _i = 0; _i < 44; _i = _i + 1 {
    fe9_secp_sqr(x88, x88)
  }
  fe9_secp_mul(x88, x88, x44)

  fe9_secp_copy(x176, x88)
  for _i = 0; _i < 88; _i = _i + 1 {
    fe9_secp_sqr(x176, x176)
  }
  fe9_secp_mul(x176, x176, x88)

  fe9_secp_copy(t, x176)
  for _i = 0; _i < 44; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x44)
  for _i = 0; _i < 3; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x3)
  for _i = 0; _i < 23; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x22)
  for _i = 0; _i < 5; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, a)
  for _i = 0; _i < 3; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x2)
  fe9_secp_sqr(t, t)
  fe9_secp_sqr(t, t)
  fe9_secp_mul(out, t, a)
  fe9_secp_wipe(x2)
  fe9_secp_wipe(x3)
  fe9_secp_wipe(x6)
  fe9_secp_wipe(x9)
  fe9_secp_wipe(x11)
  fe9_secp_wipe(x22)
  fe9_secp_wipe(x44)
  fe9_secp_wipe(x88)
  fe9_secp_wipe(x176)
  fe9_secp_wipe(t)
}

///|
/// `secp256k1` square root `a^((p + 1) / 4) mod p`, returning `true` iff `out^2 == a`.
/// Allocates 11 temporary `Fe9Secp256k1` scratch limb arrays (`FixedArray::make(9, 0UL)`)
/// per call for the fixed addition chain and verification check (no allocations inside
/// individual `fe9_secp_mul`/`fe9_secp_sqr` steps).
pub fn fe9_secp_sqrt_opt(out : Fe9Secp256k1, a : Fe9Secp256k1) -> Bool {
  let x2 = fe9_secp_zero()
  let x3 = fe9_secp_zero()
  let x6 = fe9_secp_zero()
  let x9 = fe9_secp_zero()
  let x11 = fe9_secp_zero()
  let x22 = fe9_secp_zero()
  let x44 = fe9_secp_zero()
  let x88 = fe9_secp_zero()
  let x176 = fe9_secp_zero()
  let t = fe9_secp_zero()
  let check = fe9_secp_zero()

  fe9_secp_sqr(x2, a)
  fe9_secp_mul(x2, x2, a)
  fe9_secp_sqr(x3, x2)
  fe9_secp_mul(x3, x3, a)
  fe9_secp_sqr(x6, x3)
  fe9_secp_sqr(x6, x6)
  fe9_secp_sqr(x6, x6)
  fe9_secp_mul(x6, x6, x3)
  fe9_secp_sqr(x9, x6)
  fe9_secp_sqr(x9, x9)
  fe9_secp_sqr(x9, x9)
  fe9_secp_mul(x9, x9, x3)
  fe9_secp_sqr(x11, x9)
  fe9_secp_sqr(x11, x11)
  fe9_secp_mul(x11, x11, x2)

  fe9_secp_copy(x22, x11)
  for _i = 0; _i < 11; _i = _i + 1 {
    fe9_secp_sqr(x22, x22)
  }
  fe9_secp_mul(x22, x22, x11)

  fe9_secp_copy(x44, x22)
  for _i = 0; _i < 22; _i = _i + 1 {
    fe9_secp_sqr(x44, x44)
  }
  fe9_secp_mul(x44, x44, x22)

  fe9_secp_copy(x88, x44)
  for _i = 0; _i < 44; _i = _i + 1 {
    fe9_secp_sqr(x88, x88)
  }
  fe9_secp_mul(x88, x88, x44)

  fe9_secp_copy(x176, x88)
  for _i = 0; _i < 88; _i = _i + 1 {
    fe9_secp_sqr(x176, x176)
  }
  fe9_secp_mul(x176, x176, x88)

  fe9_secp_copy(t, x176)
  for _i = 0; _i < 44; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x44)
  for _i = 0; _i < 3; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x3)
  for _i = 0; _i < 23; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x22)
  for _i = 0; _i < 6; _i = _i + 1 {
    fe9_secp_sqr(t, t)
  }
  fe9_secp_mul(t, t, x2)
  fe9_secp_sqr(t, t)
  fe9_secp_sqr(t, t)

  fe9_secp_sqr(check, t)
  if fe9_secp_eq(check, a) {
    fe9_secp_copy(out, t)
    true
  } else {
    false
  }
}

// ============================================================================
// P-256 9×29-bit field engine (zero-mul FIPS 186-4 Solinas reduction!)
// ============================================================================

///|
pub fn fe9_p256_from_fp(dst : Fe9P256, x : FpP256) -> Unit {
  fe9_from_u256_raw(dst.limbs, x.to_u256())
}

///|
/// Convert canonical `Fe9P256` to `FpP256`, enforcing canonical `< p` before Montgomery encoding.
pub fn fe9_p256_to_fp(a : Fe9P256) -> FpP256 {
  let u = ct_sub_if_ge_pure(fe9_p256_to_u256(a), k_p256_p)
  { mont: mont_from_normal(u, k_p256_p_mont_r2, k_p256_p, P256_P_M0INV) }
}

///|
/// Branchless canonicalize `0 <= r < 2p` (in 9×29-bit limbs) mod P-256 `p`.
fn fe9_p256_store_canon(
  out : FixedArray[UInt64],
  r0 : UInt64,
  r1 : UInt64,
  r2 : UInt64,
  r3 : UInt64,
  r4 : UInt64,
  r5 : UInt64,
  r6 : UInt64,
  r7 : UInt64,
  r8 : UInt64,
) -> Unit {
  let d0 = r0.reinterpret_as_int64() - P256_P0
  let s0 = (d0 & FE9_M29_I64).reinterpret_as_uint64()
  let d1 = r1.reinterpret_as_int64() - P256_P1 + (d0 >> 29)
  let s1 = (d1 & FE9_M29_I64).reinterpret_as_uint64()
  let d2 = r2.reinterpret_as_int64() - P256_P2 + (d1 >> 29)
  let s2 = (d2 & FE9_M29_I64).reinterpret_as_uint64()
  let d3 = r3.reinterpret_as_int64() - P256_P3 + (d2 >> 29)
  let s3 = (d3 & FE9_M29_I64).reinterpret_as_uint64()
  let d4 = r4.reinterpret_as_int64() - P256_P4 + (d3 >> 29)
  let s4 = (d4 & FE9_M29_I64).reinterpret_as_uint64()
  let d5 = r5.reinterpret_as_int64() - P256_P5 + (d4 >> 29)
  let s5 = (d5 & FE9_M29_I64).reinterpret_as_uint64()
  let d6 = r6.reinterpret_as_int64() - P256_P6 + (d5 >> 29)
  let s6 = (d6 & FE9_M29_I64).reinterpret_as_uint64()
  let d7 = r7.reinterpret_as_int64() - P256_P7 + (d6 >> 29)
  let s7 = (d7 & FE9_M29_I64).reinterpret_as_uint64()
  let d8 = r8.reinterpret_as_int64() - P256_P8 + (d7 >> 29)
  // If d8 < 0 (r < p): borrow_mask = 0xFFFF_FFFF_FFFF_FFFF (keep r); else 0 (use s)
  let borrow_mask = (d8 >> 63).reinterpret_as_uint64()
  let s8 = d8.reinterpret_as_uint64() & FE9_M24
  out.unsafe_set(0, s0 ^ (borrow_mask & (r0 ^ s0)))
  out.unsafe_set(1, s1 ^ (borrow_mask & (r1 ^ s1)))
  out.unsafe_set(2, s2 ^ (borrow_mask & (r2 ^ s2)))
  out.unsafe_set(3, s3 ^ (borrow_mask & (r3 ^ s3)))
  out.unsafe_set(4, s4 ^ (borrow_mask & (r4 ^ s4)))
  out.unsafe_set(5, s5 ^ (borrow_mask & (r5 ^ s5)))
  out.unsafe_set(6, s6 ^ (borrow_mask & (r6 ^ s6)))
  out.unsafe_set(7, s7 ^ (borrow_mask & (r7 ^ s7)))
  out.unsafe_set(8, s8 ^ (borrow_mask & (r8 ^ s8)))
}

///|
/// Exact `18×29-bit` -> `16×32-bit` unpack + zero-mul FIPS 186-4 NIST P-256 Solinas reduction
/// + branchless CT `[0, p - 1]` canonicalization + repack into `9×29-bit` `out`.
fn fe9_p256_reduce_d17(
  out : FixedArray[UInt64],
  d0 : UInt64,
  d1 : UInt64,
  d2 : UInt64,
  d3 : UInt64,
  d4 : UInt64,
  d5 : UInt64,
  d6 : UInt64,
  d7 : UInt64,
  d8 : UInt64,
  d9 : UInt64,
  d10 : UInt64,
  d11 : UInt64,
  d12 : UInt64,
  d13 : UInt64,
  d14 : UInt64,
  d15 : UInt64,
  d16 : UInt64,
) -> Unit {
  // Stage 1: carry raw schoolbook sums into 18 29-bit limbs t0..t17 (512 bits total)
  let t0 = d0 & FE9_M29
  let x1 = d1 + (d0 >> 29)
  let t1 = x1 & FE9_M29
  let x2 = d2 + (x1 >> 29)
  let t2 = x2 & FE9_M29
  let x3 = d3 + (x2 >> 29)
  let t3 = x3 & FE9_M29
  let x4 = d4 + (x3 >> 29)
  let t4 = x4 & FE9_M29
  let x5 = d5 + (x4 >> 29)
  let t5 = x5 & FE9_M29
  let x6 = d6 + (x5 >> 29)
  let t6 = x6 & FE9_M29
  let x7 = d7 + (x6 >> 29)
  let t7 = x7 & FE9_M29
  let x8 = d8 + (x7 >> 29)
  let t8 = x8 & FE9_M29
  let x9 = d9 + (x8 >> 29)
  let t9 = x9 & FE9_M29
  let x10 = d10 + (x9 >> 29)
  let t10 = x10 & FE9_M29
  let x11 = d11 + (x10 >> 29)
  let t11 = x11 & FE9_M29
  let x12 = d12 + (x11 >> 29)
  let t12 = x12 & FE9_M29
  let x13 = d13 + (x12 >> 29)
  let t13 = x13 & FE9_M29
  let x14 = d14 + (x13 >> 29)
  let t14 = x14 & FE9_M29
  let x15 = d15 + (x14 >> 29)
  let t15 = x15 & FE9_M29
  let x16 = d16 + (x15 >> 29)
  let t16 = x16 & FE9_M29
  let t17 = x16 >> 29 // <= 19 bits for product < 2^512

  // Stage 2: exact 18×29 -> 16×32 unpack into signed Int64 words c0..c15
  let c0 = ((t0 | (t1 << 29)) & FE9_M32).reinterpret_as_int64()
  let c1 = (((t1 >> 3) | (t2 << 26)) & FE9_M32).reinterpret_as_int64()
  let c2 = (((t2 >> 6) | (t3 << 23)) & FE9_M32).reinterpret_as_int64()
  let c3 = (((t3 >> 9) | (t4 << 20)) & FE9_M32).reinterpret_as_int64()
  let c4 = (((t4 >> 12) | (t5 << 17)) & FE9_M32).reinterpret_as_int64()
  let c5 = (((t5 >> 15) | (t6 << 14)) & FE9_M32).reinterpret_as_int64()
  let c6 = (((t6 >> 18) | (t7 << 11)) & FE9_M32).reinterpret_as_int64()
  let c7 = (((t7 >> 21) | (t8 << 8)) & FE9_M32).reinterpret_as_int64()
  let c8 = (((t8 >> 24) | (t9 << 5)) & FE9_M32).reinterpret_as_int64()
  let c9 = (((t9 >> 27) | (t10 << 2) | (t11 << 31)) & FE9_M32).reinterpret_as_int64()
  let c10 = (((t11 >> 1) | (t12 << 28)) & FE9_M32).reinterpret_as_int64()
  let c11 = (((t12 >> 4) | (t13 << 25)) & FE9_M32).reinterpret_as_int64()
  let c12 = (((t13 >> 7) | (t14 << 22)) & FE9_M32).reinterpret_as_int64()
  let c13 = (((t14 >> 10) | (t15 << 19)) & FE9_M32).reinterpret_as_int64()
  let c14 = (((t15 >> 13) | (t16 << 16)) & FE9_M32).reinterpret_as_int64()
  let c15 = (((t16 >> 16) | (t17 << 13)) & FE9_M32).reinterpret_as_int64()

  // Stage 3: Zero-mul FIPS 186-4 §D.2.3 Solinas reduction (exact verified column sums)
  let acc0 = c0 + c8 + c9 - c11 - c12 - c13 - c14
  let acc1 = c1 + c9 + c10 - c12 - c13 - c14 - c15 + (acc0 >> 32)
  let acc2 = c2 + c10 + c11 - c13 - c14 - c15 + (acc1 >> 32)
  let acc3 = c3 +
    (c11 << 1) +
    (c12 << 1) +
    c13 -
    c15 -
    c8 -
    c9 +
    (acc2 >> 32)
  let acc4 = c4 + (c12 << 1) + (c13 << 1) + c14 - c9 - c10 + (acc3 >> 32)
  let acc5 = c5 + (c13 << 1) + (c14 << 1) + c15 - c10 - c11 + (acc4 >> 32)
  let acc6 = c6 +
    c13 +
    c14 +
    (c14 << 1) +
    (c15 << 1) -
    c8 -
    c9 +
    (acc5 >> 32)
  let acc7 = c7 +
    c8 +
    c15 +
    (c15 << 1) -
    c10 -
    c11 -
    c12 -
    c13 +
    (acc6 >> 32)

  // Stage 4: fold signed carry k in [-4, +6] via `k * 2^256 == k * (2^224 - 2^192 - 2^96 + 1)`
  let k = acc7 >> 32
  let b0 = (acc0 & FE9_M32_I64) + k
  let b1 = (acc1 & FE9_M32_I64) + (b0 >> 32)
  let b2 = (acc2 & FE9_M32_I64) + (b1 >> 32)
  let b3 = (acc3 & FE9_M32_I64) - k + (b2 >> 32)
  let b4 = (acc4 & FE9_M32_I64) + (b3 >> 32)
  let b5 = (acc5 & FE9_M32_I64) + (b4 >> 32)
  let b6 = (acc6 & FE9_M32_I64) - k + (b5 >> 32)
  let b7 = (acc7 & FE9_M32_I64) + k + (b6 >> 32)
  // Guaranteed: -p < V < 2p, with k2 = b7 >> 32 in {-1, 0, +1}.
  let k2 = b7 >> 32

  // Stage 5A: if k2 < 0 (k2 == -1), add p branchlessly -> result strictly in [0, 2p - 1]
  let neg_m = k2 >> 63 // -1L if k2 < 0 else 0L
  let add_f = neg_m & FE9_M32_I64 // 0xFFFF_FFFFL if negative else 0L
  let add_1 = neg_m & 1L
  let n0 = (b0 & FE9_M32_I64) + add_f
  let n1 = (b1 & FE9_M32_I64) + add_f + (n0 >> 32)
  let n2 = (b2 & FE9_M32_I64) + add_f + (n1 >> 32)
  let n3 = (b3 & FE9_M32_I64) + (n2 >> 32)
  let n4 = (b4 & FE9_M32_I64) + (n3 >> 32)
  let n5 = (b5 & FE9_M32_I64) + (n4 >> 32)
  let n6 = (b6 & FE9_M32_I64) + add_1 + (n5 >> 32)
  let n7 = (b7 & FE9_M32_I64) + add_f + (n6 >> 32)
  // Top carry word after Step 5A: 1 if k2 == +1, else 0 (since k2 == -1 added +p which carries +1 canceling -1!)
  let top_carry = (k2 + (n7 >> 32)) & 1L

  let v0 = n0 & FE9_M32_I64
  let v1 = n1 & FE9_M32_I64
  let v2 = n2 & FE9_M32_I64
  let v3 = n3 & FE9_M32_I64
  let v4 = n4 & FE9_M32_I64
  let v5 = n5 & FE9_M32_I64
  let v6 = n6 & FE9_M32_I64
  let v7 = n7 & FE9_M32_I64

  // Stage 5B: branchless conditional subtraction of p (if V >= p)
  let s0 = v0 - FE9_M32_I64
  let s1 = v1 - FE9_M32_I64 + (s0 >> 32)
  let s2 = v2 - FE9_M32_I64 + (s1 >> 32)
  let s3 = v3 + (s2 >> 32)
  let s4 = v4 + (s3 >> 32)
  let s5 = v5 + (s4 >> 32)
  let s6 = v6 - 1L + (s5 >> 32)
  let s7 = v7 - FE9_M32_I64 + (s6 >> 32)
  let s_top = top_carry + (s7 >> 32)
  // If s_top < 0 (V < p): keep_v = -1L; else keep_v = 0L (use s)
  let keep_v = (s_top >> 63).reinterpret_as_uint64()

  let u0 = ((s0 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v0.reinterpret_as_uint64()) ^ ((s0 & FE9_M32_I64).reinterpret_as_uint64())))
  let u1 = ((s1 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v1.reinterpret_as_uint64()) ^ ((s1 & FE9_M32_I64).reinterpret_as_uint64())))
  let u2 = ((s2 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v2.reinterpret_as_uint64()) ^ ((s2 & FE9_M32_I64).reinterpret_as_uint64())))
  let u3 = ((s3 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v3.reinterpret_as_uint64()) ^ ((s3 & FE9_M32_I64).reinterpret_as_uint64())))
  let u4 = ((s4 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v4.reinterpret_as_uint64()) ^ ((s4 & FE9_M32_I64).reinterpret_as_uint64())))
  let u5 = ((s5 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v5.reinterpret_as_uint64()) ^ ((s5 & FE9_M32_I64).reinterpret_as_uint64())))
  let u6 = ((s6 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v6.reinterpret_as_uint64()) ^ ((s6 & FE9_M32_I64).reinterpret_as_uint64())))
  let u7 = ((s7 & FE9_M32_I64).reinterpret_as_uint64()) ^
    (keep_v & ((v7.reinterpret_as_uint64()) ^ ((s7 & FE9_M32_I64).reinterpret_as_uint64())))

  // Stage 6: repack canonical 8×32-bit u0..u7 into 9×29-bit out[0..8]
  out.unsafe_set(0, u0 & FE9_M29)
  out.unsafe_set(1, ((u0 >> 29) | (u1 << 3)) & FE9_M29)
  out.unsafe_set(2, ((u1 >> 26) | (u2 << 6)) & FE9_M29)
  out.unsafe_set(3, ((u2 >> 23) | (u3 << 9)) & FE9_M29)
  out.unsafe_set(4, ((u3 >> 20) | (u4 << 12)) & FE9_M29)
  out.unsafe_set(5, ((u4 >> 17) | (u5 << 15)) & FE9_M29)
  out.unsafe_set(6, ((u5 >> 14) | (u6 << 18)) & FE9_M29)
  out.unsafe_set(7, ((u6 >> 11) | (u7 << 21)) & FE9_M29)
  out.unsafe_set(8, u7 >> 8)
}

///|
/// Zero-allocation `P-256` `Fe9` multiplication (`81` `UInt64` muls + zero-mul Solinas).
pub fn fe9_p256_mul(
  out_fe : Fe9P256,
  a_fe : Fe9P256,
  b_fe : Fe9P256,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let b = b_fe.limbs
  let a0 = a.unsafe_get(0)
  let a1 = a.unsafe_get(1)
  let a2 = a.unsafe_get(2)
  let a3 = a.unsafe_get(3)
  let a4 = a.unsafe_get(4)
  let a5 = a.unsafe_get(5)
  let a6 = a.unsafe_get(6)
  let a7 = a.unsafe_get(7)
  let a8 = a.unsafe_get(8)
  let b0 = b.unsafe_get(0)
  let b1 = b.unsafe_get(1)
  let b2 = b.unsafe_get(2)
  let b3 = b.unsafe_get(3)
  let b4 = b.unsafe_get(4)
  let b5 = b.unsafe_get(5)
  let b6 = b.unsafe_get(6)
  let b7 = b.unsafe_get(7)
  let b8 = b.unsafe_get(8)

  let d0 = a0 * b0
  let d1 = a0 * b1 + a1 * b0
  let d2 = a0 * b2 + a1 * b1 + a2 * b0
  let d3 = a0 * b3 + a1 * b2 + a2 * b1 + a3 * b0
  let d4 = a0 * b4 + a1 * b3 + a2 * b2 + a3 * b1 + a4 * b0
  let d5 = a0 * b5 + a1 * b4 + a2 * b3 + a3 * b2 + a4 * b1 + a5 * b0
  let d6 = a0 * b6 + a1 * b5 + a2 * b4 + a3 * b3 + a4 * b2 + a5 * b1 + a6 * b0
  let d7 = a0 * b7 +
    a1 * b6 +
    a2 * b5 +
    a3 * b4 +
    a4 * b3 +
    a5 * b2 +
    a6 * b1 +
    a7 * b0
  let d8 = a0 * b8 +
    a1 * b7 +
    a2 * b6 +
    a3 * b5 +
    a4 * b4 +
    a5 * b3 +
    a6 * b2 +
    a7 * b1 +
    a8 * b0
  let d9 = a1 * b8 +
    a2 * b7 +
    a3 * b6 +
    a4 * b5 +
    a5 * b4 +
    a6 * b3 +
    a7 * b2 +
    a8 * b1
  let d10 = a2 * b8 +
    a3 * b7 +
    a4 * b6 +
    a5 * b5 +
    a6 * b4 +
    a7 * b3 +
    a8 * b2
  let d11 = a3 * b8 + a4 * b7 + a5 * b6 + a6 * b5 + a7 * b4 + a8 * b3
  let d12 = a4 * b8 + a5 * b7 + a6 * b6 + a7 * b5 + a8 * b4
  let d13 = a5 * b8 + a6 * b7 + a7 * b6 + a8 * b5
  let d14 = a6 * b8 + a7 * b7 + a8 * b6
  let d15 = a7 * b8 + a8 * b7
  let d16 = a8 * b8

  fe9_p256_reduce_d17(
    out, d0, d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11, d12, d13, d14, d15,
    d16,
  )
}

///|
/// Zero-allocation `P-256` `Fe9` squaring (**45** `UInt64` muls + zero-mul Solinas!).
pub fn fe9_p256_sqr(
  out_fe : Fe9P256,
  a_fe : Fe9P256,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let a0 = a.unsafe_get(0)
  let a1 = a.unsafe_get(1)
  let a2 = a.unsafe_get(2)
  let a3 = a.unsafe_get(3)
  let a4 = a.unsafe_get(4)
  let a5 = a.unsafe_get(5)
  let a6 = a.unsafe_get(6)
  let a7 = a.unsafe_get(7)
  let a8 = a.unsafe_get(8)

  let a0_2 = a0 << 1
  let a1_2 = a1 << 1
  let a2_2 = a2 << 1
  let a3_2 = a3 << 1
  let a4_2 = a4 << 1
  let a5_2 = a5 << 1
  let a6_2 = a6 << 1
  let a7_2 = a7 << 1

  let d0 = a0 * a0
  let d1 = a0_2 * a1
  let d2 = a0_2 * a2 + a1 * a1
  let d3 = a0_2 * a3 + a1_2 * a2
  let d4 = a0_2 * a4 + a1_2 * a3 + a2 * a2
  let d5 = a0_2 * a5 + a1_2 * a4 + a2_2 * a3
  let d6 = a0_2 * a6 + a1_2 * a5 + a2_2 * a4 + a3 * a3
  let d7 = a0_2 * a7 + a1_2 * a6 + a2_2 * a5 + a3_2 * a4
  let d8 = a0_2 * a8 + a1_2 * a7 + a2_2 * a6 + a3_2 * a5 + a4 * a4
  let d9 = a1_2 * a8 + a2_2 * a7 + a3_2 * a6 + a4_2 * a5
  let d10 = a2_2 * a8 + a3_2 * a7 + a4_2 * a6 + a5 * a5
  let d11 = a3_2 * a8 + a4_2 * a7 + a5_2 * a6
  let d12 = a4_2 * a8 + a5_2 * a7 + a6 * a6
  let d13 = a5_2 * a8 + a6_2 * a7
  let d14 = a6_2 * a8 + a7 * a7
  let d15 = a7_2 * a8
  let d16 = a8 * a8

  fe9_p256_reduce_d17(
    out, d0, d1, d2, d3, d4, d5, d6, d7, d8, d9, d10, d11, d12, d13, d14, d15,
    d16,
  )
}

///|
pub fn fe9_p256_add(
  out_fe : Fe9P256,
  a_fe : Fe9P256,
  b_fe : Fe9P256,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let b = b_fe.limbs
  let w0 = a.unsafe_get(0) + b.unsafe_get(0)
  let w1 = a.unsafe_get(1) + b.unsafe_get(1) + (w0 >> 29)
  let w2 = a.unsafe_get(2) + b.unsafe_get(2) + (w1 >> 29)
  let w3 = a.unsafe_get(3) + b.unsafe_get(3) + (w2 >> 29)
  let w4 = a.unsafe_get(4) + b.unsafe_get(4) + (w3 >> 29)
  let w5 = a.unsafe_get(5) + b.unsafe_get(5) + (w4 >> 29)
  let w6 = a.unsafe_get(6) + b.unsafe_get(6) + (w5 >> 29)
  let w7 = a.unsafe_get(7) + b.unsafe_get(7) + (w6 >> 29)
  let w8 = a.unsafe_get(8) + b.unsafe_get(8) + (w7 >> 29)
  fe9_p256_store_canon(
    out,
    w0 & FE9_M29,
    w1 & FE9_M29,
    w2 & FE9_M29,
    w3 & FE9_M29,
    w4 & FE9_M29,
    w5 & FE9_M29,
    w6 & FE9_M29,
    w7 & FE9_M29,
    w8,
  )
}

///|
pub fn fe9_p256_sub(
  out_fe : Fe9P256,
  a_fe : Fe9P256,
  b_fe : Fe9P256,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let b = b_fe.limbs
  let d0 = a.unsafe_get(0).reinterpret_as_int64() +
    P256_P0 -
    b.unsafe_get(0).reinterpret_as_int64()
  let r0 = (d0 & FE9_M29_I64).reinterpret_as_uint64()
  let d1 = a.unsafe_get(1).reinterpret_as_int64() +
    P256_P1 -
    b.unsafe_get(1).reinterpret_as_int64() +
    (d0 >> 29)
  let r1 = (d1 & FE9_M29_I64).reinterpret_as_uint64()
  let d2 = a.unsafe_get(2).reinterpret_as_int64() +
    P256_P2 -
    b.unsafe_get(2).reinterpret_as_int64() +
    (d1 >> 29)
  let r2 = (d2 & FE9_M29_I64).reinterpret_as_uint64()
  let d3 = a.unsafe_get(3).reinterpret_as_int64() +
    P256_P3 -
    b.unsafe_get(3).reinterpret_as_int64() +
    (d2 >> 29)
  let r3 = (d3 & FE9_M29_I64).reinterpret_as_uint64()
  let d4 = a.unsafe_get(4).reinterpret_as_int64() +
    P256_P4 -
    b.unsafe_get(4).reinterpret_as_int64() +
    (d3 >> 29)
  let r4 = (d4 & FE9_M29_I64).reinterpret_as_uint64()
  let d5 = a.unsafe_get(5).reinterpret_as_int64() +
    P256_P5 -
    b.unsafe_get(5).reinterpret_as_int64() +
    (d4 >> 29)
  let r5 = (d5 & FE9_M29_I64).reinterpret_as_uint64()
  let d6 = a.unsafe_get(6).reinterpret_as_int64() +
    P256_P6 -
    b.unsafe_get(6).reinterpret_as_int64() +
    (d5 >> 29)
  let r6 = (d6 & FE9_M29_I64).reinterpret_as_uint64()
  let d7 = a.unsafe_get(7).reinterpret_as_int64() +
    P256_P7 -
    b.unsafe_get(7).reinterpret_as_int64() +
    (d6 >> 29)
  let r7 = (d7 & FE9_M29_I64).reinterpret_as_uint64()
  let d8 = a.unsafe_get(8).reinterpret_as_int64() +
    P256_P8 -
    b.unsafe_get(8).reinterpret_as_int64() +
    (d7 >> 29)
  let r8 = d8.reinterpret_as_uint64()
  fe9_p256_store_canon(out, r0, r1, r2, r3, r4, r5, r6, r7, r8)
}

///|
pub fn fe9_p256_neg(
  out_fe : Fe9P256,
  a_fe : Fe9P256,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let d0 = P256_P0 - a.unsafe_get(0).reinterpret_as_int64()
  let r0 = (d0 & FE9_M29_I64).reinterpret_as_uint64()
  let d1 = P256_P1 - a.unsafe_get(1).reinterpret_as_int64() + (d0 >> 29)
  let r1 = (d1 & FE9_M29_I64).reinterpret_as_uint64()
  let d2 = P256_P2 - a.unsafe_get(2).reinterpret_as_int64() + (d1 >> 29)
  let r2 = (d2 & FE9_M29_I64).reinterpret_as_uint64()
  let d3 = P256_P3 - a.unsafe_get(3).reinterpret_as_int64() + (d2 >> 29)
  let r3 = (d3 & FE9_M29_I64).reinterpret_as_uint64()
  let d4 = P256_P4 - a.unsafe_get(4).reinterpret_as_int64() + (d3 >> 29)
  let r4 = (d4 & FE9_M29_I64).reinterpret_as_uint64()
  let d5 = P256_P5 - a.unsafe_get(5).reinterpret_as_int64() + (d4 >> 29)
  let r5 = (d5 & FE9_M29_I64).reinterpret_as_uint64()
  let d6 = P256_P6 - a.unsafe_get(6).reinterpret_as_int64() + (d5 >> 29)
  let r6 = (d6 & FE9_M29_I64).reinterpret_as_uint64()
  let d7 = P256_P7 - a.unsafe_get(7).reinterpret_as_int64() + (d6 >> 29)
  let r7 = (d7 & FE9_M29_I64).reinterpret_as_uint64()
  let d8 = P256_P8 - a.unsafe_get(8).reinterpret_as_int64() + (d7 >> 29)
  let r8 = d8.reinterpret_as_uint64()
  fe9_p256_store_canon(out, r0, r1, r2, r3, r4, r5, r6, r7, r8)
}

///|
pub fn fe9_p256_dbl(
  out_fe : Fe9P256,
  a_fe : Fe9P256,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let w0 = a.unsafe_get(0) << 1
  let w1 = (a.unsafe_get(1) << 1) + (w0 >> 29)
  let w2 = (a.unsafe_get(2) << 1) + (w1 >> 29)
  let w3 = (a.unsafe_get(3) << 1) + (w2 >> 29)
  let w4 = (a.unsafe_get(4) << 1) + (w3 >> 29)
  let w5 = (a.unsafe_get(5) << 1) + (w4 >> 29)
  let w6 = (a.unsafe_get(6) << 1) + (w5 >> 29)
  let w7 = (a.unsafe_get(7) << 1) + (w6 >> 29)
  let w8 = (a.unsafe_get(8) << 1) + (w7 >> 29)
  fe9_p256_store_canon(
    out,
    w0 & FE9_M29,
    w1 & FE9_M29,
    w2 & FE9_M29,
    w3 & FE9_M29,
    w4 & FE9_M29,
    w5 & FE9_M29,
    w6 & FE9_M29,
    w7 & FE9_M29,
    w8,
  )
}

///|
/// Compute `3 * a mod p` for P-256 without heap allocations (safe when `out` aliases `a`).
pub fn fe9_p256_mul3(
  out_fe : Fe9P256,
  a_fe : Fe9P256,
) -> Unit {
  let out = out_fe.limbs
  let a = a_fe.limbs
  let a0 = a.unsafe_get(0)
  let a1 = a.unsafe_get(1)
  let a2 = a.unsafe_get(2)
  let a3 = a.unsafe_get(3)
  let a4 = a.unsafe_get(4)
  let a5 = a.unsafe_get(5)
  let a6 = a.unsafe_get(6)
  let a7 = a.unsafe_get(7)
  let a8 = a.unsafe_get(8)
  // Compute 2a mod p first, then add a mod p (both < p -> sum < 2p)
  let w0 = a0 << 1
  let w1 = (a1 << 1) + (w0 >> 29)
  let w2 = (a2 << 1) + (w1 >> 29)
  let w3 = (a3 << 1) + (w2 >> 29)
  let w4 = (a4 << 1) + (w3 >> 29)
  let w5 = (a5 << 1) + (w4 >> 29)
  let w6 = (a6 << 1) + (w5 >> 29)
  let w7 = (a7 << 1) + (w6 >> 29)
  let w8 = (a8 << 1) + (w7 >> 29)
  fe9_p256_store_canon(
    out,
    w0 & FE9_M29,
    w1 & FE9_M29,
    w2 & FE9_M29,
    w3 & FE9_M29,
    w4 & FE9_M29,
    w5 & FE9_M29,
    w6 & FE9_M29,
    w7 & FE9_M29,
    w8,
  )
  let q0 = out.unsafe_get(0) + a0
  let q1 = out.unsafe_get(1) + a1 + (q0 >> 29)
  let q2 = out.unsafe_get(2) + a2 + (q1 >> 29)
  let q3 = out.unsafe_get(3) + a3 + (q2 >> 29)
  let q4 = out.unsafe_get(4) + a4 + (q3 >> 29)
  let q5 = out.unsafe_get(5) + a5 + (q4 >> 29)
  let q6 = out.unsafe_get(6) + a6 + (q5 >> 29)
  let q7 = out.unsafe_get(7) + a7 + (q6 >> 29)
  let q8 = out.unsafe_get(8) + a8 + (q7 >> 29)
  fe9_p256_store_canon(
    out,
    q0 & FE9_M29,
    q1 & FE9_M29,
    q2 & FE9_M29,
    q3 & FE9_M29,
    q4 & FE9_M29,
    q5 & FE9_M29,
    q6 & FE9_M29,
    q7 & FE9_M29,
    q8,
  )
}

///|
/// Constant-time `P-256` `a^(p - 2) mod p` on flat `Fe9` scratch (exact pinned chain).
pub fn fe9_p256_inv_ct(out : Fe9P256, a : Fe9P256) -> Unit {
  let x2 = fe9_p256_zero()
  let x4 = fe9_p256_zero()
  let x8 = fe9_p256_zero()
  let x16 = fe9_p256_zero()
  let x32 = fe9_p256_zero()
  let x30 = fe9_p256_zero()
  let t = fe9_p256_zero()

  fe9_p256_sqr(x2, a)
  fe9_p256_mul(x2, x2, a)

  fe9_p256_sqr(x4, x2)
  fe9_p256_sqr(x4, x4)
  fe9_p256_mul(x4, x4, x2)

  fe9_p256_copy(x8, x4)
  for _i = 0; _i < 4; _i = _i + 1 {
    fe9_p256_sqr(x8, x8)
  }
  fe9_p256_mul(x8, x8, x4)

  fe9_p256_copy(x16, x8)
  for _i = 0; _i < 8; _i = _i + 1 {
    fe9_p256_sqr(x16, x16)
  }
  fe9_p256_mul(x16, x16, x8)

  fe9_p256_copy(x32, x16)
  for _i = 0; _i < 16; _i = _i + 1 {
    fe9_p256_sqr(x32, x32)
  }
  fe9_p256_mul(x32, x32, x16)

  fe9_p256_copy(x30, x16)
  for _i = 0; _i < 8; _i = _i + 1 {
    fe9_p256_sqr(x30, x30)
  }
  fe9_p256_mul(x30, x30, x8)
  for _i = 0; _i < 4; _i = _i + 1 {
    fe9_p256_sqr(x30, x30)
  }
  fe9_p256_mul(x30, x30, x4)
  fe9_p256_sqr(x30, x30)
  fe9_p256_sqr(x30, x30)
  fe9_p256_mul(x30, x30, x2)

  fe9_p256_copy(t, x32)
  for _i = 0; _i < 32; _i = _i + 1 {
    fe9_p256_sqr(t, t)
  }
  fe9_p256_mul(t, t, a)
  for _i = 0; _i < 128; _i = _i + 1 {
    fe9_p256_sqr(t, t)
  }
  fe9_p256_mul(t, t, x32)
  for _i = 0; _i < 32; _i = _i + 1 {
    fe9_p256_sqr(t, t)
  }
  fe9_p256_mul(t, t, x32)
  for _i = 0; _i < 30; _i = _i + 1 {
    fe9_p256_sqr(t, t)
  }
  fe9_p256_mul(t, t, x30)
  fe9_p256_sqr(t, t)
  fe9_p256_sqr(t, t)
  fe9_p256_mul(out, t, a)
  fe9_p256_wipe(x2)
  fe9_p256_wipe(x4)
  fe9_p256_wipe(x8)
  fe9_p256_wipe(x16)
  fe9_p256_wipe(x32)
  fe9_p256_wipe(x30)
  fe9_p256_wipe(t)
}

///|
/// `P-256` square root `a^((p + 1) / 4) mod p`, returning `true` iff `out^2 == a`.
/// Allocates 7 temporary `Fe9P256` scratch limb arrays (`FixedArray::make(9, 0UL)`)
/// per call for the fixed addition chain and verification check (no allocations inside
/// individual `fe9_p256_mul`/`fe9_p256_sqr` steps).
pub fn fe9_p256_sqrt_opt(out : Fe9P256, a : Fe9P256) -> Bool {
  let x2 = fe9_p256_zero()
  let x4 = fe9_p256_zero()
  let x8 = fe9_p256_zero()
  let x16 = fe9_p256_zero()
  let x32 = fe9_p256_zero()
  let t = fe9_p256_zero()
  let check = fe9_p256_zero()

  fe9_p256_sqr(x2, a)
  fe9_p256_mul(x2, x2, a)

  fe9_p256_sqr(x4, x2)
  fe9_p256_sqr(x4, x4)
  fe9_p256_mul(x4, x4, x2)

  fe9_p256_copy(x8, x4)
  for _i = 0; _i < 4; _i = _i + 1 {
    fe9_p256_sqr(x8, x8)
  }
  fe9_p256_mul(x8, x8, x4)

  fe9_p256_copy(x16, x8)
  for _i = 0; _i < 8; _i = _i + 1 {
    fe9_p256_sqr(x16, x16)
  }
  fe9_p256_mul(x16, x16, x8)

  fe9_p256_copy(x32, x16)
  for _i = 0; _i < 16; _i = _i + 1 {
    fe9_p256_sqr(x32, x32)
  }
  fe9_p256_mul(x32, x32, x16)

  fe9_p256_copy(t, x32)
  for _i = 0; _i < 32; _i = _i + 1 {
    fe9_p256_sqr(t, t)
  }
  fe9_p256_mul(t, t, a)
  for _i = 0; _i < 96; _i = _i + 1 {
    fe9_p256_sqr(t, t)
  }
  fe9_p256_mul(t, t, a)
  for _i = 0; _i < 94; _i = _i + 1 {
    fe9_p256_sqr(t, t)
  }

  fe9_p256_sqr(check, t)
  if fe9_p256_eq(check, a) {
    fe9_p256_copy(out, t)
    true
  } else {
    false
  }
}

///|
/// Fast public-input field inversion `a^{-1} mod p_secp256k1` via zero-alloc Binary EGCD.
/// PUBLIC VERIFICATION INPUTS ONLY — never call on secret scalars or secret nonces!
/// Total & terminating on all inputs: returns canonical zero when `a == 0` or `a mod p == 0`.
#internal(vartime, "variable-time inversion; allowed only for public verification")
pub fn fe9_secp_inv_public(out : Fe9Secp256k1, a : Fe9Secp256k1) -> Unit {
  let u = fe9_secp_to_u256(a)
  let inv = inv_mod_odd_u256_public(u, k_secp256k1_p)
  fe9_from_u256_raw(out.limbs, inv)
}

///|
/// Fast public-input field inversion `a^{-1} mod p_P256` via zero-alloc Binary EGCD.
/// PUBLIC VERIFICATION INPUTS ONLY — never call on secret scalars or secret nonces!
/// Total & terminating on all inputs: returns canonical zero when `a == 0` or `a mod p == 0`.
#internal(vartime, "variable-time inversion; allowed only for public verification")
pub fn fe9_p256_inv_public(out : Fe9P256, a : Fe9P256) -> Unit {
  let u = fe9_p256_to_u256(a)
  let inv = inv_mod_odd_u256_public(u, k_p256_p)
  fe9_from_u256_raw(out.limbs, inv)
}
