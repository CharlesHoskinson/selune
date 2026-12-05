///|
/// Pinned domain parameters (`curve-params.json` schema v2) and fixed-sequence
/// addition-chain schedules for `secp256k1`, `secp256r1` (P-256), and `toy_f79_b7`
/// (`ECDSA-001`, `ECDSA-004`, `ALG-Q4`).
///
/// Pure portable MoonBit: zero `/`, zero `%`, zero FFI, zero ambient I/O.
/// All constant `U256` moduli/parameters are cached in module-level bindings
/// for zero-allocation getters. Addition chains are cached in package-private
/// bindings for zero-allocation internal evaluation, while public getters
/// return detached defensive copies so callers cannot mutate shared schedules.

///|
let k_secp256k1_p : @core.U256 = @core.U256::from_limbs(
  0xFFFF_FFFE_FFFF_FC2FUL,
  0xFFFF_FFFF_FFFF_FFFFUL,
  0xFFFF_FFFF_FFFF_FFFFUL,
  0xFFFF_FFFF_FFFF_FFFFUL,
)

///|
let k_secp256k1_n : @core.U256 = @core.U256::from_limbs(
  0xBFD2_5E8C_D036_4141UL,
  0xBAAE_DCE6_AF48_A03BUL,
  0xFFFF_FFFF_FFFF_FFFEUL,
  0xFFFF_FFFF_FFFF_FFFFUL,
)

///|
let k_secp256k1_half_n : @core.U256 = @core.U256::from_limbs(
  0xDFE9_2F46_681B_20A0UL,
  0x5D57_6E73_57A4_501DUL,
  0xFFFF_FFFF_FFFF_FFFFUL,
  0x7FFF_FFFF_FFFF_FFFFUL,
)

///|
let k_secp256k1_n_c : @core.U256 = @core.U256::from_limbs(
  0x402D_A173_2FC9_BEBFUL,
  0x4551_2319_50B7_5FC4UL,
  0x0000_0000_0000_0001UL,
  0x0000_0000_0000_0000UL,
)

///|
let k_p256_p : @core.U256 = @core.U256::from_limbs(
  0xFFFF_FFFF_FFFF_FFFFUL,
  0x0000_0000_FFFF_FFFFUL,
  0x0000_0000_0000_0000UL,
  0xFFFF_FFFF_0000_0001UL,
)

///|
let k_p256_p_mont_r : @core.U256 = @core.U256::from_limbs(
  0x0000_0000_0000_0001UL,
  0xFFFF_FFFF_0000_0000UL,
  0xFFFF_FFFF_FFFF_FFFFUL,
  0x0000_0000_FFFF_FFFEUL,
)

///|
let k_p256_p_mont_r2 : @core.U256 = @core.U256::from_limbs(
  0x0000_0000_0000_0003UL,
  0xFFFF_FFFB_FFFF_FFFFUL,
  0xFFFF_FFFF_FFFF_FFFEUL,
  0x0000_0004_FFFF_FFFDUL,
)

///|
let k_p256_n : @core.U256 = @core.U256::from_limbs(
  0xF3B9_CAC2_FC63_2551UL,
  0xBCE6_FAAD_A717_9E84UL,
  0xFFFF_FFFF_FFFF_FFFFUL,
  0xFFFF_FFFF_0000_0000UL,
)

///|
let k_p256_half_n : @core.U256 = @core.U256::from_limbs(
  0x79DC_E561_7E31_92A8UL,
  0xDE73_7D56_D38B_CF42UL,
  0x7FFF_FFFF_FFFF_FFFFUL,
  0x7FFF_FFFF_8000_0000UL,
)

///|
let k_p256_n_mont_r : @core.U256 = @core.U256::from_limbs(
  0x0C46_353D_039C_DAAFUL,
  0x4319_0552_58E8_617BUL,
  0x0000_0000_0000_0000UL,
  0x0000_0000_FFFF_FFFFUL,
)

///|
let k_p256_n_mont_r2 : @core.U256 = @core.U256::from_limbs(
  0x8324_4C95_BE79_EEA2UL,
  0x4699_799C_49BD_6FA6UL,
  0x2845_B239_2B6B_EC59UL,
  0x66E1_2D94_F3D9_5620UL,
)

///|
/// Pinned secp256k1 prime `p = 2^256 - 2^32 - 977`.
pub fn secp256k1_p() -> @core.U256 {
  k_secp256k1_p
}

///|
/// Pinned secp256k1 reduction constant `2^256 mod p = 0x1000003D1`.
pub const SECP256K1_P_C : UInt64 = 0x1_0000_03D1UL

///|
/// Pinned secp256k1 subgroup order `n`.
pub fn secp256k1_n() -> @core.U256 {
  k_secp256k1_n
}

///|
/// Pinned secp256k1 low-S threshold `floor(n / 2)`.
pub fn secp256k1_half_n() -> @core.U256 {
  k_secp256k1_half_n
}

///|
/// Pinned secp256k1 scalar reduction constant `2^256 mod n`.
pub fn secp256k1_n_c() -> @core.U256 {
  k_secp256k1_n_c
}

///|
/// Pinned P-256 (`secp256r1`) prime `p`.
pub fn p256_p() -> @core.U256 {
  k_p256_p
}

///|
/// Pinned P-256 Montgomery `R mod p` (`R = 2^256`).
pub fn p256_p_mont_r() -> @core.U256 {
  k_p256_p_mont_r
}

///|
/// Pinned P-256 Montgomery `R^2 mod p`.
pub fn p256_p_mont_r2() -> @core.U256 {
  k_p256_p_mont_r2
}

///|
/// Pinned P-256 Montgomery `-p^{-1} mod 2^64 = 1`.
pub const P256_P_M0INV : UInt64 = 0x0000_0000_0000_0001UL

///|
/// Pinned P-256 (`secp256r1`) subgroup order `n`.
pub fn p256_n() -> @core.U256 {
  k_p256_n
}

///|
/// Pinned P-256 low-S threshold `floor(n / 2)`.
pub fn p256_half_n() -> @core.U256 {
  k_p256_half_n
}

///|
/// Pinned P-256 scalar Montgomery `R mod n`.
pub fn p256_n_mont_r() -> @core.U256 {
  k_p256_n_mont_r
}

///|
/// Pinned P-256 scalar Montgomery `R^2 mod n`.
pub fn p256_n_mont_r2() -> @core.U256 {
  k_p256_n_mont_r2
}

///|
/// Pinned P-256 scalar Montgomery `-n^{-1} mod 2^64 = 0xccd1c8aaee00bc4f`.
pub const P256_N_M0INV : UInt64 = 0xCCD1_C8AA_EE00_BC4FUL

///|
/// Fixed-sequence addition-chain operation (`ALG-Q4`, `ECDSA-004`).
/// Every step operates on public register indices in `[0, 18)`.
/// - `Sqr(dst, src, count)`: `slots[dst] = slots[src]^(2^count)` (`count >= 1`).
/// - `Mul(dst, lhs, rhs)`: `slots[dst] = slots[lhs] * slots[rhs]`.
#derive(Eq, Debug)
pub(all) enum ChainOp {
  Sqr(Int, Int, Int)
  Mul(Int, Int, Int)
}

///|
/// Explicit fixed addition-chain schedule (`slots[0]` = input `x`, result in `out_slot`).
/// Private fields prevent external callers from mutating cached schedules in place.
#derive(Eq, Debug)
pub struct AdditionChain {
  priv ops : Array[ChainOp]
  priv out_slot : Int
}

///|
/// Return a detached defensive copy of the addition-chain operations so caller
/// mutations cannot corrupt either this `AdditionChain` or cached schedules.
pub fn AdditionChain::ops(self : AdditionChain) -> Array[ChainOp] {
  self.ops.copy()
}

///|
/// Return the output register slot index for this addition-chain schedule.
pub fn AdditionChain::out_slot(self : AdditionChain) -> Int {
  self.out_slot
}

///|
/// Return a detached defensive copy of a cached `AdditionChain` so caller
/// mutations to `ops` cannot corrupt the package-private schedules.
fn clone_addition_chain(chain : AdditionChain) -> AdditionChain {
  { ops: chain.ops.copy(), out_slot: chain.out_slot }
}

///|
fn build_secp256k1_p_inv_chain() -> AdditionChain {
  {
    ops: [
      Sqr(1, 0, 1),
      Mul(1, 1, 0),
      Sqr(2, 1, 1),
      Mul(2, 2, 0),
      Sqr(3, 2, 3),
      Mul(3, 3, 2),
      Sqr(4, 3, 3),
      Mul(4, 4, 2),
      Sqr(5, 4, 2),
      Mul(5, 5, 1),
      Sqr(6, 5, 11),
      Mul(6, 6, 5),
      Sqr(7, 6, 22),
      Mul(7, 7, 6),
      Sqr(8, 7, 44),
      Mul(8, 8, 7),
      Sqr(9, 8, 88),
      Mul(9, 9, 8),
      Sqr(10, 9, 44),
      Mul(10, 10, 7),
      Sqr(10, 10, 3),
      Mul(10, 10, 2),
      Sqr(10, 10, 23),
      Mul(10, 10, 6),
      Sqr(10, 10, 5),
      Mul(10, 10, 0),
      Sqr(10, 10, 3),
      Mul(10, 10, 1),
      Sqr(10, 10, 2),
      Mul(10, 10, 0),
    ],
    out_slot: 10,
  }
}

///|
let k_secp256k1_p_inv_chain : AdditionChain = build_secp256k1_p_inv_chain()

///|
/// Fixed-sequence addition chain for `secp256k1 p - 2`
/// (`fffffffffffffffffffffffffffffffffffffffffffffffffffffffefffffc2d`).
/// Returns a detached defensive copy so caller mutations cannot corrupt internal schedules.
pub fn secp256k1_p_inv_chain() -> AdditionChain {
  clone_addition_chain(k_secp256k1_p_inv_chain)
}

///|
fn build_secp256k1_sqrt_chain() -> AdditionChain {
  {
    ops: [
      Sqr(1, 0, 1),
      Mul(1, 1, 0),
      Sqr(2, 1, 1),
      Mul(2, 2, 0),
      Sqr(3, 2, 3),
      Mul(3, 3, 2),
      Sqr(4, 3, 3),
      Mul(4, 4, 2),
      Sqr(5, 4, 2),
      Mul(5, 5, 1),
      Sqr(6, 5, 11),
      Mul(6, 6, 5),
      Sqr(7, 6, 22),
      Mul(7, 7, 6),
      Sqr(8, 7, 44),
      Mul(8, 8, 7),
      Sqr(9, 8, 88),
      Mul(9, 9, 8),
      Sqr(10, 9, 44),
      Mul(10, 10, 7),
      Sqr(10, 10, 3),
      Mul(10, 10, 2),
      Sqr(10, 10, 23),
      Mul(10, 10, 6),
      Sqr(10, 10, 6),
      Mul(10, 10, 1),
      Sqr(10, 10, 2),
    ],
    out_slot: 10,
  }
}

///|
let k_secp256k1_sqrt_chain : AdditionChain = build_secp256k1_sqrt_chain()

///|
/// Fixed-sequence addition chain for `secp256k1 (p + 1) / 4`
/// (`3fffffffffffffffffffffffffffffffffffffffffffffffffffffffbfffff0c`).
/// Returns a detached defensive copy so caller mutations cannot corrupt internal schedules.
pub fn secp256k1_sqrt_chain() -> AdditionChain {
  clone_addition_chain(k_secp256k1_sqrt_chain)
}

///|
fn build_p256_p_inv_chain() -> AdditionChain {
  {
    ops: [
      Sqr(1, 0, 1),
      Mul(1, 1, 0),
      Sqr(2, 1, 2),
      Mul(2, 2, 1),
      Sqr(3, 2, 4),
      Mul(3, 3, 2),
      Sqr(4, 3, 8),
      Mul(4, 4, 3),
      Sqr(5, 4, 16),
      Mul(5, 5, 4),
      Sqr(6, 4, 8),
      Mul(6, 6, 3),
      Sqr(6, 6, 4),
      Mul(6, 6, 2),
      Sqr(6, 6, 2),
      Mul(6, 6, 1),
      Sqr(7, 5, 32),
      Mul(7, 7, 0),
      Sqr(7, 7, 128),
      Mul(7, 7, 5),
      Sqr(7, 7, 32),
      Mul(7, 7, 5),
      Sqr(7, 7, 30),
      Mul(7, 7, 6),
      Sqr(7, 7, 2),
      Mul(7, 7, 0),
    ],
    out_slot: 7,
  }
}

///|
let k_p256_p_inv_chain : AdditionChain = build_p256_p_inv_chain()

///|
/// Fixed-sequence addition chain for `P-256 p - 2`
/// (`ffffffff00000001000000000000000000000000fffffffffffffffffffffffd`).
/// Returns a detached defensive copy so caller mutations cannot corrupt internal schedules.
pub fn p256_p_inv_chain() -> AdditionChain {
  clone_addition_chain(k_p256_p_inv_chain)
}

///|
fn build_p256_sqrt_chain() -> AdditionChain {
  {
    ops: [
      Sqr(1, 0, 1),
      Mul(1, 1, 0),
      Sqr(2, 1, 2),
      Mul(2, 2, 1),
      Sqr(3, 2, 4),
      Mul(3, 3, 2),
      Sqr(4, 3, 8),
      Mul(4, 4, 3),
      Sqr(5, 4, 16),
      Mul(5, 5, 4),
      Sqr(6, 5, 32),
      Mul(6, 6, 0),
      Sqr(6, 6, 96),
      Mul(6, 6, 0),
      Sqr(6, 6, 94),
    ],
    out_slot: 6,
  }
}

///|
let k_p256_sqrt_chain : AdditionChain = build_p256_sqrt_chain()

///|
/// Fixed-sequence addition chain for `P-256 (p + 1) / 4`
/// (`3fffffffc0000000400000000000000000000000400000000000000000000000`).
/// Returns a detached defensive copy so caller mutations cannot corrupt internal schedules.
pub fn p256_sqrt_chain() -> AdditionChain {
  clone_addition_chain(k_p256_sqrt_chain)
}

///|
/// Append fixed 4-bit window precomputation `slots[0..14] = x^1..x^15` (public schedule).
fn push_window4_table(ops : Array[ChainOp]) -> Unit {
  ops.push(Sqr(1, 0, 1))
  ops.push(Mul(2, 1, 0))
  ops.push(Sqr(3, 1, 1))
  ops.push(Mul(4, 3, 0))
  ops.push(Sqr(5, 2, 1))
  ops.push(Mul(6, 5, 0))
  ops.push(Sqr(7, 3, 1))
  ops.push(Mul(8, 7, 0))
  ops.push(Sqr(9, 4, 1))
  ops.push(Mul(10, 9, 0))
  ops.push(Sqr(11, 5, 1))
  ops.push(Mul(12, 11, 0))
  ops.push(Sqr(13, 6, 1))
  ops.push(Mul(14, 13, 0))
}

///|
/// Append fixed public 4-bit nibble steps for a 64-bit word (MSB nibble first) into `acc_slot`.
fn push_u64_nibbles(ops : Array[ChainOp], acc_slot : Int, w : UInt64) -> Unit {
  for shift = 60; shift >= 0; shift = shift - 4 {
    let nib = ((w >> shift) & 0xFUL).to_int()
    ops.push(Sqr(acc_slot, acc_slot, 4))
    if nib != 0 {
      ops.push(Mul(acc_slot, acc_slot, nib - 1))
    }
  }
}

///|
fn build_secp256k1_n_inv_chain() -> AdditionChain {
  let ops : Array[ChainOp] = []
  push_window4_table(ops)
  ops.push(Sqr(16, 14, 4))
  ops.push(Mul(16, 16, 14))
  ops.push(Sqr(17, 16, 8))
  ops.push(Mul(17, 17, 16))
  ops.push(Sqr(16, 17, 16))
  ops.push(Mul(16, 16, 17))
  ops.push(Sqr(17, 16, 32))
  ops.push(Mul(17, 17, 16))
  ops.push(Sqr(15, 17, 32))
  ops.push(Mul(15, 15, 16))
  ops.push(Sqr(16, 14, 4))
  ops.push(Mul(16, 16, 14))
  ops.push(Sqr(17, 16, 8))
  ops.push(Mul(17, 17, 16))
  ops.push(Sqr(15, 15, 16))
  ops.push(Mul(15, 15, 17))
  ops.push(Sqr(15, 15, 8))
  ops.push(Mul(15, 15, 16))
  ops.push(Sqr(15, 15, 4))
  ops.push(Mul(15, 15, 14))
  ops.push(Sqr(15, 15, 3))
  ops.push(Mul(15, 15, 6))
  ops.push(Sqr(15, 15, 1))
  push_u64_nibbles(ops, 15, 0xBAAE_DCE6_AF48_A03BUL)
  push_u64_nibbles(ops, 15, 0xBFD2_5E8C_D036_413FUL)
  { ops, out_slot: 15 }
}

///|
let k_secp256k1_n_inv_chain : AdditionChain = build_secp256k1_n_inv_chain()

///|
/// Fixed-sequence addition chain for `secp256k1 n - 2`
/// (`fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd036413f`).
/// Returns a detached defensive copy so caller mutations cannot corrupt internal schedules.
pub fn secp256k1_n_inv_chain() -> AdditionChain {
  clone_addition_chain(k_secp256k1_n_inv_chain)
}

///|
fn build_p256_n_inv_chain() -> AdditionChain {
  let ops : Array[ChainOp] = []
  push_window4_table(ops)
  ops.push(Sqr(16, 14, 4))
  ops.push(Mul(16, 16, 14))
  ops.push(Sqr(17, 16, 8))
  ops.push(Mul(17, 17, 16))
  ops.push(Sqr(16, 17, 16))
  ops.push(Mul(16, 16, 17))
  ops.push(Sqr(17, 16, 32))
  ops.push(Mul(17, 17, 16))
  ops.push(Sqr(15, 16, 96))
  ops.push(Mul(15, 15, 17))
  push_u64_nibbles(ops, 15, 0xBCE6_FAAD_A717_9E84UL)
  push_u64_nibbles(ops, 15, 0xF3B9_CAC2_FC63_254FUL)
  { ops, out_slot: 15 }
}

///|
let k_p256_n_inv_chain : AdditionChain = build_p256_n_inv_chain()

///|
/// Fixed-sequence addition chain for `P-256 n - 2`
/// (`ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc63254f`).
/// Returns a detached defensive copy so caller mutations cannot corrupt internal schedules.
pub fn p256_n_inv_chain() -> AdditionChain {
  clone_addition_chain(k_p256_n_inv_chain)
}
