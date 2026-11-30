///|
/// Branch-free constant-time selection, swap, and comparison helpers (`SCR-002`, `SCR-008`).
///
/// Note on Non-Upgradable Evidence (`SCR-002`):
/// Source-level branch-free coding is necessary but NOT sufficient to claim
/// target-level constant-time execution. Release gates MUST pair these helpers
/// with a validated `ConstantTimeEvidenceReceipt` bound to the exact target,
/// toolchain, build flags, and shipped binary (`ct_evidence.mbt`).

///|
/// Constant-time binary choice strictly constrained to `{0, 1}`.
#derive(Debug)
pub struct Choice {
  bit : UInt64
}

///|
pub fn Choice::false_() -> Choice {
  { bit: 0UL }
}

///|
pub fn Choice::true_() -> Choice {
  { bit: 1UL }
}

///|
/// Construct a `Choice` from the least-significant bit of `raw` (branch-free).
pub fn Choice::from_bit(raw : UInt64) -> Choice {
  { bit: raw & 1UL }
}

///|
/// Construct a `Choice` from a public `Bool` at a non-secret boundary.
pub fn Choice::from_bool(flag : Bool) -> Choice {
  if flag {
    { bit: 1UL }
  } else {
    { bit: 0UL }
  }
}

///|
pub fn Choice::to_u64(self : Choice) -> UInt64 {
  self.bit
}

///|
pub fn Choice::to_u32(self : Choice) -> UInt {
  self.bit.to_uint()
}

///|
/// Convert to `Bool` at an explicit public control boundary.
pub fn Choice::to_bool(self : Choice) -> Bool {
  self.bit == 1UL
}

///|
/// Expand `{0, 1}` into all-zeros (`0UL`) or all-ones (`0xFFFF_FFFF_FFFF_FFFFUL`).
pub fn Choice::mask_u64(self : Choice) -> UInt64 {
  0UL - self.bit
}

///|
/// Expand `{0, 1}` into all-zeros (`0U`) or all-ones (`0xFFFF_FFFFU`).
pub fn Choice::mask_u32(self : Choice) -> UInt {
  0U - self.bit.to_uint()
}

///|
/// Expand `{0, 1}` into `0x00` or `0xFF`.
pub fn Choice::mask_byte(self : Choice) -> Byte {
  (0U - self.bit.to_uint()).to_byte()
}

///|
pub fn Choice::not(self : Choice) -> Choice {
  { bit: 1UL ^ self.bit }
}

///|
pub fn Choice::bit_and(self : Choice, other : Choice) -> Choice {
  { bit: self.bit & other.bit }
}

///|
pub fn Choice::bit_or(self : Choice, other : Choice) -> Choice {
  { bit: self.bit | other.bit }
}

///|
pub fn Choice::bit_xor(self : Choice, other : Choice) -> Choice {
  { bit: self.bit ^ other.bit }
}

///|
pub impl Eq for Choice with equal(self, other) {
  (self.bit ^ other.bit) == 0UL
}

///|
/// Constant-time predicate: `x != 0UL`.
pub fn ct_is_nonzero_u64(x : UInt64) -> Choice {
  { bit: (x | (0UL - x)) >> 63 }
}

///|
/// Constant-time predicate: `x == 0UL`.
pub fn ct_is_zero_u64(x : UInt64) -> Choice {
  { bit: 1UL ^ ((x | (0UL - x)) >> 63) }
}

///|
/// Constant-time equality: `a == b`.
pub fn ct_eq_u64(a : UInt64, b : UInt64) -> Choice {
  ct_is_zero_u64(a ^ b)
}

///|
/// Constant-time unsigned less-than: `a < b` (uses branch-free `sbb_u64` borrow).
pub fn ct_lt_u64(a : UInt64, b : UInt64) -> Choice {
  { bit: sbb_u64(a, b, 0UL).borrow }
}

///|
/// Constant-time unsigned greater-than: `a > b`.
pub fn ct_gt_u64(a : UInt64, b : UInt64) -> Choice {
  ct_lt_u64(b, a)
}

///|
/// Constant-time unsigned less-than-or-equal: `a <= b`.
pub fn ct_le_u64(a : UInt64, b : UInt64) -> Choice {
  ct_lt_u64(b, a).not()
}

///|
/// Constant-time unsigned greater-than-or-equal: `a >= b`.
pub fn ct_ge_u64(a : UInt64, b : UInt64) -> Choice {
  ct_lt_u64(a, b).not()
}

///|
/// Constant-time predicate: `x != 0U`.
pub fn ct_is_nonzero_u32(x : UInt) -> Choice {
  { bit: ((x | (0U - x)) >> 31).to_uint64() }
}

///|
/// Constant-time predicate: `x == 0U`.
pub fn ct_is_zero_u32(x : UInt) -> Choice {
  { bit: 1UL ^ ((x | (0U - x)) >> 31).to_uint64() }
}

///|
/// Constant-time equality: `a == b` for 32-bit unsigned integers.
pub fn ct_eq_u32(a : UInt, b : UInt) -> Choice {
  ct_is_zero_u32(a ^ b)
}

///|
/// Constant-time unsigned less-than: `a < b` for 32-bit unsigned integers.
pub fn ct_lt_u32(a : UInt, b : UInt) -> Choice {
  { bit: sbb_u32(a, b, 0U).borrow.to_uint64() }
}

///|
/// Constant-time equality for single bytes.
pub fn ct_eq_byte(a : Byte, b : Byte) -> Choice {
  ct_eq_u32(a.to_uint(), b.to_uint())
}

///|
/// Constant-time select for `UInt64`: returns `if_true` when `choice == 1`, else `if_false`.
pub fn ct_select_u64(
  choice : Choice,
  if_true : UInt64,
  if_false : UInt64,
) -> UInt64 {
  let mask = choice.mask_u64()
  if_false ^ (mask & (if_true ^ if_false))
}

///|
/// Constant-time select for `UInt`: returns `if_true` when `choice == 1`, else `if_false`.
pub fn ct_select_u32(
  choice : Choice,
  if_true : UInt,
  if_false : UInt,
) -> UInt {
  let mask = choice.mask_u32()
  if_false ^ (mask & (if_true ^ if_false))
}

///|
/// Constant-time select for `Byte`: returns `if_true` when `choice == 1`, else `if_false`.
pub fn ct_select_byte(
  choice : Choice,
  if_true : Byte,
  if_false : Byte,
) -> Byte {
  ct_select_u32(choice, if_true.to_uint(), if_false.to_uint()).to_byte()
}

///|
/// Constant-time conditional swap for `UInt64` pairs.
pub fn ct_swap_u64(
  choice : Choice,
  a : UInt64,
  b : UInt64,
) -> (UInt64, UInt64) {
  let mask = choice.mask_u64()
  let diff = mask & (a ^ b)
  (a ^ diff, b ^ diff)
}

///|
/// Constant-time conditional swap for `UInt` pairs.
pub fn ct_swap_u32(choice : Choice, a : UInt, b : UInt) -> (UInt, UInt) {
  let mask = choice.mask_u32()
  let diff = mask & (a ^ b)
  (a ^ diff, b ^ diff)
}

///|
/// Constant-time in-place conditional swap of equal-length `UInt64` arrays.
/// Lengths are public; returns `false` without mutating if lengths differ.
pub fn ct_cswap_u64_array(
  choice : Choice,
  a : FixedArray[UInt64],
  b : FixedArray[UInt64],
) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mask = choice.mask_u64()
  for i = 0; i < a.length(); i = i + 1 {
    let diff = mask & (a[i] ^ b[i])
    a[i] = a[i] ^ diff
    b[i] = b[i] ^ diff
  }
  true
}

///|
/// Constant-time in-place conditional swap of equal-length byte arrays.
/// Lengths are public; returns `false` without mutating if lengths differ.
pub fn ct_cswap_bytes(
  choice : Choice,
  a : FixedArray[Byte],
  b : FixedArray[Byte],
) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mask = choice.mask_u32()
  for i = 0; i < a.length(); i = i + 1 {
    let av = a[i].to_uint()
    let bv = b[i].to_uint()
    let diff = mask & (av ^ bv)
    a[i] = (av ^ diff).to_byte()
    b[i] = (bv ^ diff).to_byte()
  }
  true
}

///|
/// Constant-time equality over `Bytes` (lengths are public; content scan has no early exit).
pub fn ct_eq_bytes(a : Bytes, b : Bytes) -> Choice {
  if a.length() != b.length() {
    return Choice::false_()
  }
  let mut acc = 0U
  for i = 0; i < a.length(); i = i + 1 {
    acc = acc | (a[i].to_uint() ^ b[i].to_uint())
  }
  ct_is_zero_u32(acc)
}

///|
/// Constant-time equality over `FixedArray[Byte]` (no early exit on equal lengths).
pub fn ct_eq_fixed_bytes(a : FixedArray[Byte], b : FixedArray[Byte]) -> Choice {
  if a.length() != b.length() {
    return Choice::false_()
  }
  let mut acc = 0U
  for i = 0; i < a.length(); i = i + 1 {
    acc = acc | (a[i].to_uint() ^ b[i].to_uint())
  }
  ct_is_zero_u32(acc)
}

///|
/// Constant-time equality over frozen `@ct.Digest32` values.
pub fn ct_eq_digest32(a : @ct.Digest32, b : @ct.Digest32) -> Choice {
  ct_eq_bytes(a.to_bytes(), b.to_bytes())
}
