///|
/// Portable split-limb wide arithmetic (`SCR-004`, `SCR-008`).
///
/// Design invariants:
/// - Zero target intrinsics, zero FFI, zero ambient capabilities (`SCR-007`).
/// - Branch-free, comparison-free unsigned arithmetic using explicit half-limb
///   splitting so every intermediate operation has a proven no-overflow bound
///   and produces bit-identical results across `native`, `wasm`, `wasm-gc`, and `js`.

///|
const MASK16_U32 : UInt = 0xFFFFU

///|
const BASE16_U32 : UInt = 0x10000U

///|
const MASK32_U64 : UInt64 = 0xFFFF_FFFFUL

///|
const BASE32_U64 : UInt64 = 0x1_0000_0000UL

///|
/// Exact 64-bit product of two 32-bit unsigned limbs: `hi * 2^32 + lo`.
#derive(Eq, Debug)
pub(all) struct WideU32 {
  lo : UInt
  hi : UInt
}

///|
/// Exact 128-bit product of two 64-bit unsigned limbs: `hi * 2^64 + lo`.
#derive(Eq, Debug)
pub(all) struct WideU64 {
  lo : UInt64
  hi : UInt64
}

///|
/// Result of 32-bit addition with carry: `value + carry * 2^32`, `carry in {0, 1}`.
#derive(Eq, Debug)
pub(all) struct LimbCarryU32 {
  value : UInt
  carry : UInt
}

///|
/// Result of 32-bit subtraction with borrow: `value - borrow * 2^32`, `borrow in {0, 1}`.
#derive(Eq, Debug)
pub(all) struct LimbBorrowU32 {
  value : UInt
  borrow : UInt
}

///|
/// Result of 64-bit addition with carry: `value + carry * 2^64`, `carry in {0, 1}`.
#derive(Eq, Debug)
pub(all) struct LimbCarryU64 {
  value : UInt64
  carry : UInt64
}

///|
/// Result of 64-bit subtraction with borrow: `value - borrow * 2^64`, `borrow in {0, 1}`.
#derive(Eq, Debug)
pub(all) struct LimbBorrowU64 {
  value : UInt64
  borrow : UInt64
}

///|
/// Exact portable 32x32 -> 64-bit widening multiplication via 16-bit split limbs.
/// Uses pure 32-bit `UInt` operations without relying on 64-bit widening intrinsics.
///
/// Intermediate bounds (`0 <= a0, a1, b0, b1 <= 2^16 - 1`):
/// - `p00, p01, p10, p11 <= (2^16 - 1)^2 = 0xFFFE_0001 < 2^32`
/// - `c0 = p00 >> 16 <= 0xFFFE`
/// - `t1 = c0 + (p01 & 0xFFFF) + (p10 & 0xFFFF) <= 0xFFFE + 0xFFFF + 0xFFFF = 0x2_FFFC < 2^18`
/// - `c1 = t1 >> 16 <= 2`
/// - `t2 = c1 + (p01 >> 16) + (p10 >> 16) + (p11 & 0xFFFF) <= 2 + 0xFFFE + 0xFFFE + 0xFFFF = 0x2_FFFD < 2^18`
/// - `c2 = t2 >> 16 <= 2`
/// - `hi_1 = c2 + (p11 >> 16) = floor(a * b / 2^48) <= 0xFFFF`
pub fn mul_wide_u32(a : UInt, b : UInt) -> WideU32 {
  let a0 = a & MASK16_U32
  let a1 = a >> 16
  let b0 = b & MASK16_U32
  let b1 = b >> 16

  let p00 = a0 * b0
  let p01 = a0 * b1
  let p10 = a1 * b0
  let p11 = a1 * b1

  let lo_0 = p00 & MASK16_U32
  let c0 = p00 >> 16

  let t1 = c0 + (p01 & MASK16_U32) + (p10 & MASK16_U32)
  let lo_1 = t1 & MASK16_U32
  let c1 = t1 >> 16

  let t2 = c1 + (p01 >> 16) + (p10 >> 16) + (p11 & MASK16_U32)
  let hi_0 = t2 & MASK16_U32
  let c2 = t2 >> 16

  let hi_1 = c2 + (p11 >> 16)
  { lo: (lo_1 << 16) | lo_0, hi: (hi_1 << 16) | hi_0 }
}

///|
/// Exact portable 64x64 -> 128-bit widening multiplication via 32-bit split limbs.
/// Uses pure 64-bit `UInt64` operations without target 128-bit intrinsics.
///
/// Intermediate bounds (`0 <= a0, a1, b0, b1 <= 2^32 - 1`):
/// - `p00, p01, p10, p11 <= (2^32 - 1)^2 = 0xFFFF_FFFE_0000_0001 < 2^64`
/// - `c0 = p00 >> 32 <= 2^32 - 2`
/// - `t1 = c0 + (p01 & MASK32) + (p10 & MASK32) <= 3 * 2^32 - 4 < 2^34`
/// - `c1 = t1 >> 32 <= 2`
/// - `t2 = c1 + (p01 >> 32) + (p10 >> 32) + (p11 & MASK32) <= 3 * 2^32 - 3 < 2^34`
/// - `c2 = t2 >> 32 <= 2`
/// - `hi_1 = c2 + (p11 >> 32) = floor(a * b / 2^96) <= 2^32 - 1`
pub fn mul_wide_u64(a : UInt64, b : UInt64) -> WideU64 {
  let a0 = a & MASK32_U64
  let a1 = a >> 32
  let b0 = b & MASK32_U64
  let b1 = b >> 32

  let p00 = a0 * b0
  let p01 = a0 * b1
  let p10 = a1 * b0
  let p11 = a1 * b1

  let lo_0 = p00 & MASK32_U64
  let c0 = p00 >> 32

  let t1 = c0 + (p01 & MASK32_U64) + (p10 & MASK32_U64)
  let lo_1 = t1 & MASK32_U64
  let c1 = t1 >> 32

  let t2 = c1 + (p01 >> 32) + (p10 >> 32) + (p11 & MASK32_U64)
  let hi_0 = t2 & MASK32_U64
  let c2 = t2 >> 32

  let hi_1 = c2 + (p11 >> 32)
  { lo: (lo_1 << 32) | lo_0, hi: (hi_1 << 32) | hi_0 }
}

///|
/// Branch-free 32-bit addition with carry: `a + b + (carry_in & 1)`.
///
/// Intermediate bounds (`cin in {0, 1}`):
/// - `lo_sum <= (2^16 - 1) + (2^16 - 1) + 1 = 2^17 - 1 < 2^32`
/// - `hi_sum <= (2^16 - 1) + (2^16 - 1) + 1 = 2^17 - 1 < 2^32`
/// - `carry = hi_sum >> 16 in {0, 1}`
pub fn adc_u32(a : UInt, b : UInt, carry_in : UInt) -> LimbCarryU32 {
  let cin = carry_in & 1U
  let lo_sum = (a & MASK16_U32) + (b & MASK16_U32) + cin
  let hi_sum = (a >> 16) + (b >> 16) + (lo_sum >> 16)
  {
    value: ((hi_sum & MASK16_U32) << 16) | (lo_sum & MASK16_U32),
    carry: hi_sum >> 16,
  }
}

///|
/// Branch-free 32-bit subtraction with borrow: `a - b - (borrow_in & 1)`.
///
/// Intermediate bounds (`bin in {0, 1}`):
/// - `lo_diff = 2^16 + a_lo - b_lo - bin in [0, 2^17 - 1]` (zero underflow/overflow)
/// - `lo_borrow = 1 - (lo_diff >> 16) in {0, 1}`
/// - `hi_diff = 2^16 + a_hi - b_hi - lo_borrow in [0, 2^17 - 1]` (zero underflow/overflow)
/// - `borrow = 1 - (hi_diff >> 16) in {0, 1}`
pub fn sbb_u32(a : UInt, b : UInt, borrow_in : UInt) -> LimbBorrowU32 {
  let bin = borrow_in & 1U
  let lo_diff = BASE16_U32 + (a & MASK16_U32) - (b & MASK16_U32) - bin
  let lo_borrow = 1U - (lo_diff >> 16)
  let hi_diff = BASE16_U32 + (a >> 16) - (b >> 16) - lo_borrow
  {
    value: ((hi_diff & MASK16_U32) << 16) | (lo_diff & MASK16_U32),
    borrow: 1U - (hi_diff >> 16),
  }
}

///|
/// Branch-free 64-bit addition with carry: `a + b + (carry_in & 1)`.
///
/// Intermediate bounds (`cin in {0, 1}`):
/// - `lo_sum <= (2^32 - 1) + (2^32 - 1) + 1 = 2^33 - 1 < 2^64`
/// - `hi_sum <= (2^32 - 1) + (2^32 - 1) + 1 = 2^33 - 1 < 2^64`
/// - `carry = hi_sum >> 32 in {0, 1}`
pub fn adc_u64(a : UInt64, b : UInt64, carry_in : UInt64) -> LimbCarryU64 {
  let cin = carry_in & 1UL
  let lo_sum = (a & MASK32_U64) + (b & MASK32_U64) + cin
  let hi_sum = (a >> 32) + (b >> 32) + (lo_sum >> 32)
  {
    value: ((hi_sum & MASK32_U64) << 32) | (lo_sum & MASK32_U64),
    carry: hi_sum >> 32,
  }
}

///|
/// Branch-free 64-bit subtraction with borrow: `a - b - (borrow_in & 1)`.
///
/// Intermediate bounds (`bin in {0, 1}`):
/// - `lo_diff = 2^32 + a_lo - b_lo - bin in [0, 2^33 - 1]` (zero underflow/overflow)
/// - `lo_borrow = 1 - (lo_diff >> 32) in {0, 1}`
/// - `hi_diff = 2^32 + a_hi - b_hi - lo_borrow in [0, 2^33 - 1]` (zero underflow/overflow)
/// - `borrow = 1 - (hi_diff >> 32) in {0, 1}`
pub fn sbb_u64(a : UInt64, b : UInt64, borrow_in : UInt64) -> LimbBorrowU64 {
  let bin = borrow_in & 1UL
  let lo_diff = BASE32_U64 + (a & MASK32_U64) - (b & MASK32_U64) - bin
  let lo_borrow = 1UL - (lo_diff >> 32)
  let hi_diff = BASE32_U64 + (a >> 32) - (b >> 32) - lo_borrow
  {
    value: ((hi_diff & MASK32_U64) << 32) | (lo_diff & MASK32_U64),
    borrow: 1UL - (hi_diff >> 32),
  }
}

///|
/// Exact 64-bit multiply-accumulate: `acc + a * b + carry_in = hi * 2^64 + lo`.
///
/// Exact mathematical bound:
/// `acc + a * b + carry_in <= (2^64 - 1) + (2^64 - 1)^2 + (2^64 - 1) = 2^128 - 1`.
/// Therefore `prod.hi + s1.carry + s2.carry <= 2^64 - 1` never overflows `UInt64`.
pub fn mac_u64(
  acc : UInt64,
  a : UInt64,
  b : UInt64,
  carry_in : UInt64,
) -> WideU64 {
  let prod = mul_wide_u64(a, b)
  let s1 = adc_u64(prod.lo, acc, 0UL)
  let s2 = adc_u64(s1.value, carry_in, 0UL)
  { lo: s2.value, hi: prod.hi + s1.carry + s2.carry }
}
