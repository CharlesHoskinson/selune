///|
/// Multi-limb 256-bit unsigned scalar arithmetic (`U256` / `U512`) built strictly
/// on portable split-limb primitives (`SCR-002`, `SCR-004`, `SCR-008`).
///
/// Representation: 4 little-endian 64-bit limbs:
/// `value = l0 + l1 * 2^64 + l2 * 2^128 + l3 * 2^192`.

///|
/// Unsigned 256-bit integer (4 little-endian `UInt64` limbs).
#derive(Debug)
pub(all) struct U256 {
  l0 : UInt64
  l1 : UInt64
  l2 : UInt64
  l3 : UInt64
}

///|
/// Unsigned 512-bit integer (`hi * 2^256 + lo`) for exact 256x256 widening multiplication.
#derive(Debug)
pub(all) struct U512 {
  lo : U256
  hi : U256
}

///|
/// Result of 256-bit addition with carry (`carry in {0, 1}`).
#derive(Eq, Debug)
pub(all) struct U256Carry {
  value : U256
  carry : UInt64
}

///|
/// Result of 256-bit subtraction with borrow (`borrow in {0, 1}`).
#derive(Eq, Debug)
pub(all) struct U256Borrow {
  value : U256
  borrow : UInt64
}

///|
pub fn U256::zero() -> U256 {
  { l0: 0UL, l1: 0UL, l2: 0UL, l3: 0UL }
}

///|
pub fn U256::one() -> U256 {
  { l0: 1UL, l1: 0UL, l2: 0UL, l3: 0UL }
}

///|
pub fn U256::max() -> U256 {
  let m = 0xFFFF_FFFF_FFFF_FFFFUL
  { l0: m, l1: m, l2: m, l3: m }
}

///|
pub fn U256::from_u64(v : UInt64) -> U256 {
  { l0: v, l1: 0UL, l2: 0UL, l3: 0UL }
}

///|
pub fn U256::from_limbs(
  l0 : UInt64,
  l1 : UInt64,
  l2 : UInt64,
  l3 : UInt64,
) -> U256 {
  { l0, l1, l2, l3 }
}

///|
pub fn U256::to_limbs(self : U256) -> (UInt64, UInt64, UInt64, UInt64) {
  (self.l0, self.l1, self.l2, self.l3)
}

///|
/// Constant-time equality for `U256` (accumulates XOR across all 4 limbs).
pub fn ct_eq_u256(a : U256, b : U256) -> Choice {
  let diff = (a.l0 ^ b.l0) | (a.l1 ^ b.l1) | (a.l2 ^ b.l2) | (a.l3 ^ b.l3)
  ct_is_zero_u64(diff)
}

///|
/// Constant-time zero check for `U256`.
pub fn ct_is_zero_u256(a : U256) -> Choice {
  ct_is_zero_u64(a.l0 | a.l1 | a.l2 | a.l3)
}

///|
/// Constant-time `Eq` implementation for `U256` (no short-circuiting).
pub impl Eq for U256 with equal(self, other) {
  ct_eq_u256(self, other).to_bool()
}

///|
/// Constant-time `Eq` implementation for `U512` (no short-circuiting).
pub impl Eq for U512 with equal(self, other) {
  ct_eq_u256(self.lo, other.lo).bit_and(ct_eq_u256(self.hi, other.hi)).to_bool()
}

///|
/// Constant-time conditional select for `U256`.
pub fn ct_select_u256(choice : Choice, if_true : U256, if_false : U256) -> U256 {
  {
    l0: ct_select_u64(choice, if_true.l0, if_false.l0),
    l1: ct_select_u64(choice, if_true.l1, if_false.l1),
    l2: ct_select_u64(choice, if_true.l2, if_false.l2),
    l3: ct_select_u64(choice, if_true.l3, if_false.l3),
  }
}

///|
/// Constant-time conditional swap for `U256` pairs.
pub fn ct_swap_u256(choice : Choice, a : U256, b : U256) -> (U256, U256) {
  let (l0a, l0b) = ct_swap_u64(choice, a.l0, b.l0)
  let (l1a, l1b) = ct_swap_u64(choice, a.l1, b.l1)
  let (l2a, l2b) = ct_swap_u64(choice, a.l2, b.l2)
  let (l3a, l3b) = ct_swap_u64(choice, a.l3, b.l3)
  ({ l0: l0a, l1: l1a, l2: l2a, l3: l3a }, { l0: l0b, l1: l1b, l2: l2b, l3: l3b })
}

///|
/// Constant-time table lookup scanning every entry (no secret-dependent indexing).
/// Returns `U256::zero()` if `index >= table.length()`.
pub fn ct_lookup_u256(table : FixedArray[U256], index : UInt) -> U256 {
  let mut acc = U256::zero()
  for i = 0; i < table.length(); i = i + 1 {
    let hit = ct_eq_u32(i.reinterpret_as_uint(), index)
    acc = ct_select_u256(hit, table[i], acc)
  }
  acc
}

///|
/// Branch-free 256-bit addition with carry-in (`carry_in & 1`).
pub fn U256::adc(self : U256, other : U256, carry_in : UInt64) -> U256Carry {
  let r0 = adc_u64(self.l0, other.l0, carry_in)
  let r1 = adc_u64(self.l1, other.l1, r0.carry)
  let r2 = adc_u64(self.l2, other.l2, r1.carry)
  let r3 = adc_u64(self.l3, other.l3, r2.carry)
  {
    value: { l0: r0.value, l1: r1.value, l2: r2.value, l3: r3.value },
    carry: r3.carry,
  }
}

///|
pub fn U256::add_with_carry(self : U256, other : U256) -> U256Carry {
  self.adc(other, 0UL)
}

///|
pub fn U256::wrapping_add(self : U256, other : U256) -> U256 {
  self.adc(other, 0UL).value
}

///|
/// Branch-free 256-bit subtraction with borrow-in (`borrow_in & 1`).
pub fn U256::sbb(self : U256, other : U256, borrow_in : UInt64) -> U256Borrow {
  let r0 = sbb_u64(self.l0, other.l0, borrow_in)
  let r1 = sbb_u64(self.l1, other.l1, r0.borrow)
  let r2 = sbb_u64(self.l2, other.l2, r1.borrow)
  let r3 = sbb_u64(self.l3, other.l3, r2.borrow)
  {
    value: { l0: r0.value, l1: r1.value, l2: r2.value, l3: r3.value },
    borrow: r3.borrow,
  }
}

///|
pub fn U256::sub_with_borrow(self : U256, other : U256) -> U256Borrow {
  self.sbb(other, 0UL)
}

///|
pub fn U256::wrapping_sub(self : U256, other : U256) -> U256 {
  self.sbb(other, 0UL).value
}

///|
/// Constant-time unsigned comparison `a < b` (exact via 4-limb `sbb` borrow).
pub fn ct_lt_u256(a : U256, b : U256) -> Choice {
  Choice::from_bit(a.sbb(b, 0UL).borrow)
}

///|
/// Constant-time unsigned comparison `a >= b`.
pub fn ct_ge_u256(a : U256, b : U256) -> Choice {
  ct_lt_u256(a, b).not()
}

///|
/// Exact 256x64 -> 320-bit widening multiplication returning `(low_256, high_u64)`.
pub fn U256::mul_u64(self : U256, rhs : UInt64) -> (U256, UInt64) {
  let m0 = mac_u64(0UL, self.l0, rhs, 0UL)
  let m1 = mac_u64(0UL, self.l1, rhs, m0.hi)
  let m2 = mac_u64(0UL, self.l2, rhs, m1.hi)
  let m3 = mac_u64(0UL, self.l3, rhs, m2.hi)
  ({ l0: m0.lo, l1: m1.lo, l2: m2.lo, l3: m3.lo }, m3.hi)
}

///|
/// Exact 256x256 -> 512-bit schoolbook widening multiplication (`U512`).
/// Fully unrolled, branch-free, zero heap allocation, provably overflow-free.
pub fn U256::mul_wide(self : U256, other : U256) -> U512 {
  // Row 0: self.l0 * other
  let m00 = mac_u64(0UL, self.l0, other.l0, 0UL)
  let m01 = mac_u64(0UL, self.l0, other.l1, m00.hi)
  let m02 = mac_u64(0UL, self.l0, other.l2, m01.hi)
  let m03 = mac_u64(0UL, self.l0, other.l3, m02.hi)

  let r0 = m00.lo
  let mut r1 = m01.lo
  let mut r2 = m02.lo
  let mut r3 = m03.lo
  let mut r4 = m03.hi

  // Row 1: self.l1 * other
  let m10 = mac_u64(r1, self.l1, other.l0, 0UL)
  let m11 = mac_u64(r2, self.l1, other.l1, m10.hi)
  let m12 = mac_u64(r3, self.l1, other.l2, m11.hi)
  let m13 = mac_u64(r4, self.l1, other.l3, m12.hi)

  r1 = m10.lo
  r2 = m11.lo
  r3 = m12.lo
  r4 = m13.lo
  let mut r5 = m13.hi

  // Row 2: self.l2 * other
  let m20 = mac_u64(r2, self.l2, other.l0, 0UL)
  let m21 = mac_u64(r3, self.l2, other.l1, m20.hi)
  let m22 = mac_u64(r4, self.l2, other.l2, m21.hi)
  let m23 = mac_u64(r5, self.l2, other.l3, m22.hi)

  r2 = m20.lo
  r3 = m21.lo
  r4 = m22.lo
  r5 = m23.lo
  let mut r6 = m23.hi

  // Row 3: self.l3 * other
  let m30 = mac_u64(r3, self.l3, other.l0, 0UL)
  let m31 = mac_u64(r4, self.l3, other.l1, m30.hi)
  let m32 = mac_u64(r5, self.l3, other.l2, m31.hi)
  let m33 = mac_u64(r6, self.l3, other.l3, m32.hi)

  r3 = m30.lo
  r4 = m31.lo
  r5 = m32.lo
  r6 = m33.lo
  let r7 = m33.hi

  {
    lo: { l0: r0, l1: r1, l2: r2, l3: r3 },
    hi: { l0: r4, l1: r5, l2: r6, l3: r7 },
  }
}

///|
pub fn U256::wrapping_mul(self : U256, other : U256) -> U256 {
  self.mul_wide(other).lo
}

///|
pub fn U256::square_wide(self : U256) -> U512 {
  self.mul_wide(self)
}

///|
/// Constant-time modular addition `(self + other) mod modulus`.
///
/// Precondition (caller-enforced canonical inputs):
/// - `modulus > 0`
/// - `self < modulus` and `other < modulus`
///
/// Guarantee under precondition:
/// Because `0 <= self + other < 2 * modulus`, a single constant-time conditional
/// subtraction of `modulus` always produces the exact canonical residue in
/// `[0, modulus)`, including when `self + other >= 2^256`.
///
/// Out-of-contract non-canonical inputs (`self >= modulus` or `other >= modulus`):
/// This primitive intentionally performs at most one subtraction of `modulus`
/// (no multi-step reduction). Unreduced inputs may return a non-canonical value
/// `>= modulus` (e.g., `add_mod(m, m, m) == m`) or, when `self + other >= 2^256 + modulus`,
/// a value in a different residue class modulo `modulus`. Callers must reduce inputs
/// into `[0, modulus)` before calling `add_mod`.
pub fn U256::add_mod(self : U256, other : U256, modulus : U256) -> U256 {
  let sum = self.adc(other, 0UL)
  let reduced = sum.value.sbb(modulus, 0UL)
  // Keep `sum.value` iff `sum.carry == 0` AND `reduced.borrow == 1` (i.e. sum < modulus).
  let keep_sum = ct_is_zero_u64(sum.carry).bit_and(
    Choice::from_bit(reduced.borrow),
  )
  ct_select_u256(keep_sum, sum.value, reduced.value)
}

///|
/// Constant-time modular subtraction `(self - other) mod modulus`.
///
/// Precondition (caller-enforced canonical inputs):
/// - `modulus > 0`
/// - `self < modulus` and `other < modulus`
///
/// Guarantee under precondition:
/// Because `-modulus < self - other < modulus`, a single constant-time conditional
/// addition of `modulus` on borrow always produces the exact canonical residue in
/// `[0, modulus)`.
///
/// Out-of-contract non-canonical inputs (`self >= modulus` or `other >= modulus`):
/// This primitive intentionally performs at most one conditional addition of `modulus`
/// (no pre-reduction of operands). Unreduced inputs may return a non-canonical value
/// `>= modulus` (e.g., `sub_mod(m, 0, m) == m`) or, when `other - self > modulus`,
/// a value in a different residue class modulo `modulus`. Callers must reduce inputs
/// into `[0, modulus)` before calling `sub_mod`.
pub fn U256::sub_mod(self : U256, other : U256, modulus : U256) -> U256 {
  let diff = self.sbb(other, 0UL)
  let adjusted = diff.value.adc(modulus, 0UL)
  ct_select_u256(Choice::from_bit(diff.borrow), adjusted.value, diff.value)
}

///|
fn read_u64_le(src : Bytes, offset : Int) -> UInt64 {
  src[offset].to_uint64() |
  (src[offset + 1].to_uint64() << 8) |
  (src[offset + 2].to_uint64() << 16) |
  (src[offset + 3].to_uint64() << 24) |
  (src[offset + 4].to_uint64() << 32) |
  (src[offset + 5].to_uint64() << 40) |
  (src[offset + 6].to_uint64() << 48) |
  (src[offset + 7].to_uint64() << 56)
}

///|
fn read_u64_be(src : Bytes, offset : Int) -> UInt64 {
  (src[offset].to_uint64() << 56) |
  (src[offset + 1].to_uint64() << 48) |
  (src[offset + 2].to_uint64() << 40) |
  (src[offset + 3].to_uint64() << 32) |
  (src[offset + 4].to_uint64() << 24) |
  (src[offset + 5].to_uint64() << 16) |
  (src[offset + 6].to_uint64() << 8) |
  src[offset + 7].to_uint64()
}

///|
fn write_u64_le(dst : FixedArray[Byte], offset : Int, v : UInt64) -> Unit {
  dst[offset] = (v & 0xFFUL).to_byte()
  dst[offset + 1] = ((v >> 8) & 0xFFUL).to_byte()
  dst[offset + 2] = ((v >> 16) & 0xFFUL).to_byte()
  dst[offset + 3] = ((v >> 24) & 0xFFUL).to_byte()
  dst[offset + 4] = ((v >> 32) & 0xFFUL).to_byte()
  dst[offset + 5] = ((v >> 40) & 0xFFUL).to_byte()
  dst[offset + 6] = ((v >> 48) & 0xFFUL).to_byte()
  dst[offset + 7] = ((v >> 56) & 0xFFUL).to_byte()
}

///|
fn write_u64_be(dst : FixedArray[Byte], offset : Int, v : UInt64) -> Unit {
  dst[offset] = ((v >> 56) & 0xFFUL).to_byte()
  dst[offset + 1] = ((v >> 48) & 0xFFUL).to_byte()
  dst[offset + 2] = ((v >> 40) & 0xFFUL).to_byte()
  dst[offset + 3] = ((v >> 32) & 0xFFUL).to_byte()
  dst[offset + 4] = ((v >> 24) & 0xFFUL).to_byte()
  dst[offset + 5] = ((v >> 16) & 0xFFUL).to_byte()
  dst[offset + 6] = ((v >> 8) & 0xFFUL).to_byte()
  dst[offset + 7] = (v & 0xFFUL).to_byte()
}

///|
/// Decode exactly 32 little-endian bytes into `U256` with stable cross-target error codes (`SCR-008`).
pub fn U256::from_le_bytes(src : Bytes) -> Result[U256, @ct.ProtocolErrorCode] {
  if src.length() < 32 {
    return Err(@ct.ProtocolErrorCode::InvalidEncoding)
  }
  if src.length() > 32 {
    return Err(@ct.ProtocolErrorCode::TrailingBytes)
  }
  Ok({
    l0: read_u64_le(src, 0),
    l1: read_u64_le(src, 8),
    l2: read_u64_le(src, 16),
    l3: read_u64_le(src, 24),
  })
}

///|
/// Decode exactly 32 big-endian bytes into `U256` with stable cross-target error codes (`SCR-008`).
pub fn U256::from_be_bytes(src : Bytes) -> Result[U256, @ct.ProtocolErrorCode] {
  if src.length() < 32 {
    return Err(@ct.ProtocolErrorCode::InvalidEncoding)
  }
  if src.length() > 32 {
    return Err(@ct.ProtocolErrorCode::TrailingBytes)
  }
  Ok({
    l3: read_u64_be(src, 0),
    l2: read_u64_be(src, 8),
    l1: read_u64_be(src, 16),
    l0: read_u64_be(src, 24),
  })
}

///|
pub fn U256::to_le_bytes(self : U256) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  write_u64_le(out, 0, self.l0)
  write_u64_le(out, 8, self.l1)
  write_u64_le(out, 16, self.l2)
  write_u64_le(out, 24, self.l3)
  Bytes::from_array(out)
}

///|
pub fn U256::to_be_bytes(self : U256) -> Bytes {
  let out = FixedArray::make(32, b'\x00')
  write_u64_be(out, 0, self.l3)
  write_u64_be(out, 8, self.l2)
  write_u64_be(out, 16, self.l1)
  write_u64_be(out, 24, self.l0)
  Bytes::from_array(out)
}

///|
fn bytes_to_hex(src : Bytes) -> String {
  let lut = "0123456789abcdef"
  let sb = StringBuilder(capacity=src.length() * 2)
  for i = 0; i < src.length(); i = i + 1 {
    let b = src[i].to_int()
    sb.write_char(lut.get_char((b >> 4) & 0xF).unwrap())
    sb.write_char(lut.get_char(b & 0xF).unwrap())
  }
  sb.to_string()
}

///|
pub fn U256::to_hex_be(self : U256) -> String {
  bytes_to_hex(self.to_be_bytes())
}

///|
fn parse_lower_hex_code_unit(c : Int) -> Int {
  if c >= 48 && c <= 57 {
    c - 48
  } else if c >= 97 && c <= 102 {
    c - 87
  } else {
    -1
  }
}

///|
/// Decode a strict canonical 64-character lowercase big-endian hex string into `U256`
/// (`SCR-008`, `V032-H-008`).
///
/// Documented case policy:
/// - Accepts ONLY lowercase ASCII `[0-9a-f]` of exact length 64.
/// - Rejects uppercase `[A-F]`, mixed case, non-hex or non-ASCII characters, and short
///   inputs (`< 64` code units) with `Err(ProtocolErrorCode::InvalidEncoding)`.
/// - Rejects overlong inputs (`> 64` code units) with `Err(ProtocolErrorCode::TrailingBytes)`.
/// - Identical across all 4 targets (`native`, `wasm`, `wasm-gc`, `js`).
pub fn U256::from_hex_be(hex : String) -> Result[U256, @ct.ProtocolErrorCode] {
  let units = hex.code_units()
  if units.length() < 64 {
    return Err(@ct.ProtocolErrorCode::InvalidEncoding)
  }
  if units.length() > 64 {
    return Err(@ct.ProtocolErrorCode::TrailingBytes)
  }
  let buf = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    let hi = parse_lower_hex_code_unit(units[i * 2].to_int())
    let lo = parse_lower_hex_code_unit(units[i * 2 + 1].to_int())
    if hi < 0 || lo < 0 {
      return Err(@ct.ProtocolErrorCode::InvalidEncoding)
    }
    buf[i] = ((hi << 4) | lo).to_byte()
  }
  U256::from_be_bytes(Bytes::from_array(buf))
}

///|
pub fn U256::from_digest32_le(d : @ct.Digest32) -> U256 {
  let b = d.to_bytes()
  {
    l0: read_u64_le(b, 0),
    l1: read_u64_le(b, 8),
    l2: read_u64_le(b, 16),
    l3: read_u64_le(b, 24),
  }
}

///|
pub fn U256::to_digest32_le(self : U256) -> @ct.Digest32 {
  @ct.Digest32::from_bytes(self.to_le_bytes()).unwrap()
}

///|
pub fn U256::from_digest32_be(d : @ct.Digest32) -> U256 {
  let b = d.to_bytes()
  {
    l3: read_u64_be(b, 0),
    l2: read_u64_be(b, 8),
    l1: read_u64_be(b, 16),
    l0: read_u64_be(b, 24),
  }
}

///|
pub fn U256::to_digest32_be(self : U256) -> @ct.Digest32 {
  @ct.Digest32::from_bytes(self.to_be_bytes()).unwrap()
}

///|
pub fn U512::to_le_bytes(self : U512) -> Bytes {
  let out = FixedArray::make(64, b'\x00')
  write_u64_le(out, 0, self.lo.l0)
  write_u64_le(out, 8, self.lo.l1)
  write_u64_le(out, 16, self.lo.l2)
  write_u64_le(out, 24, self.lo.l3)
  write_u64_le(out, 32, self.hi.l0)
  write_u64_le(out, 40, self.hi.l1)
  write_u64_le(out, 48, self.hi.l2)
  write_u64_le(out, 56, self.hi.l3)
  Bytes::from_array(out)
}

///|
pub fn U512::to_be_bytes(self : U512) -> Bytes {
  let out = FixedArray::make(64, b'\x00')
  write_u64_be(out, 0, self.hi.l3)
  write_u64_be(out, 8, self.hi.l2)
  write_u64_be(out, 16, self.hi.l1)
  write_u64_be(out, 24, self.hi.l0)
  write_u64_be(out, 32, self.lo.l3)
  write_u64_be(out, 40, self.lo.l2)
  write_u64_be(out, 48, self.lo.l1)
  write_u64_be(out, 56, self.lo.l0)
  Bytes::from_array(out)
}

///|
pub fn U512::to_hex_be(self : U512) -> String {
  bytes_to_hex(self.to_be_bytes())
}
