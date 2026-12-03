///|
/// Pure portable MoonBit 30-bit signed Bernstein-Yang SafeGCD (`divsteps_30`)
/// modular inversion for `secp256k1` (`mod p`, `mod n`) and `P-256` (`mod p`, `mod n`).
///
/// Properties:
/// - 100% pure portable MoonBit: ZERO C FFI, ZERO `/` or `%` (zero `udiv`/`sdiv`/`div`/`idiv`),
///   bit-identical across `native`, `wasm`, `wasm-gc`, and `js`.
/// - All helpers and structs are strictly package-private (`fn`, `priv struct`):
///   zero new public API surface (`WD-CAG-004 == 0`).
/// - Constant-time entrypoints (`safegcd30_*_inv_ct`): fixed 20 batches x 30 divsteps = 600
///   divsteps (Bernstein-Yang worst-case literature bound is 590 for 256-bit `M`; executed
///   schedule is fixed 600 steps). Evidence boundary: there is NO SafeGCD30 `L3`
///   convergence claim — `SFC-018` (600-step mathematical convergence) remains explicitly
///   model-open (`OWED`); implementation replay/timing is `L0`; `SFC-022` is a runtime
///   fail-closed guard (masking any unverified inverse to zero and propagating `valid_mask`
///   to checked consumers before state wipe), and ONLY the branch-freeness / compiled
///   disassembly coverage of the CT kernels (`sg30_update_de_30`, `sg30_update_fg_30_ct`,
///   `sg30_normalize_30`, `sg30_invert_ct_core`) is backed at `L2` by disassembly
///   (`V032-H-002`). Zero secret-dependent branches, zero secret-dependent indexing, zero
///   per-iteration heap allocations, fail-closed `0 -> 0` (distinct from `valid_mask == 0`
///   on checked consumers), and best-effort managed-heap zeroization of transient state
///   (`CAG-25`, `V032-H-007`).
/// - Public verification entrypoints (`safegcd30_*_inv_public`): variable-time `divsteps_30_var`
///   with `ctz` jump-ahead, 8-bit modular inverse table, active-limb length shrinking, zero
///   per-iteration heap allocations, and early exit on `g == 0` with deterministic cap (`<= 30`).

///|
const SG30_M30 : Int = 0x3FFF_FFFF

///|
const SG30_M30_U : UInt = 0x3FFF_FFFFU

///|
const SG30_M30_I64 : Int64 = 0x3FFF_FFFFL

///|
const SG30_M30_U64 : UInt64 = 0x3FFF_FFFFUL

///|
/// Nine signed 30-bit limbs representing `sum_{i=0..8} v_i * 2^(30*i)`.
priv struct Signed30 {
  mut v0 : Int
  mut v1 : Int
  mut v2 : Int
  mut v3 : Int
  mut v4 : Int
  mut v5 : Int
  mut v6 : Int
  mut v7 : Int
  mut v8 : Int
}

///|
/// Precomputed odd 256-bit modulus `M` in 9x30-bit unsigned limbs plus `M^{-1} mod 2^30`.
priv struct ModInfo30 {
  m0 : Int
  m1 : Int
  m2 : Int
  m3 : Int
  m4 : Int
  m5 : Int
  m6 : Int
  m7 : Int
  m8 : Int
  inv30 : UInt
}

///|
/// Pinned `secp256k1` base prime `p = 2^256 - 2^32 - 977` in 9x30-bit form.
let k_modinfo30_secp_p : ModInfo30 = {
  m0: 0x3FFF_FC2F,
  m1: 0x3FFF_FFFB,
  m2: 0x3FFF_FFFF,
  m3: 0x3FFF_FFFF,
  m4: 0x3FFF_FFFF,
  m5: 0x3FFF_FFFF,
  m6: 0x3FFF_FFFF,
  m7: 0x3FFF_FFFF,
  m8: 0x0000_FFFF,
  inv30: 0x2DDA_CACFU,
}

///|
/// Pinned `secp256k1` scalar order `n` in 9x30-bit form.
let k_modinfo30_secp_n : ModInfo30 = {
  m0: 0x1036_4141,
  m1: 0x3F49_7A33,
  m2: 0x348A_03BB,
  m3: 0x2BB7_39AB,
  m4: 0x3FFF_FEBA,
  m5: 0x3FFF_FFFF,
  m6: 0x3FFF_FFFF,
  m7: 0x3FFF_FFFF,
  m8: 0x0000_FFFF,
  inv30: 0x2A77_4EC1U,
}

///|
/// Pinned `P-256` base prime `p = 2^256 - 2^224 + 2^192 + 2^96 - 1` in 9x30-bit form.
let k_modinfo30_p256_p : ModInfo30 = {
  m0: 0x3FFF_FFFF,
  m1: 0x3FFF_FFFF,
  m2: 0x3FFF_FFFF,
  m3: 0x0000_003F,
  m4: 0x0000_0000,
  m5: 0x0000_0000,
  m6: 0x0000_1000,
  m7: 0x3FFF_C000,
  m8: 0x0000_FFFF,
  inv30: 0x3FFF_FFFFU,
}

///|
/// Pinned `P-256` scalar order `n` in 9x30-bit form.
let k_modinfo30_p256_n : ModInfo30 = {
  m0: 0x3C63_2551,
  m1: 0x0EE7_2B0B,
  m2: 0x3179_E84F,
  m3: 0x39BE_AB69,
  m4: 0x3FFF_FFBC,
  m5: 0x3FFF_FFFF,
  m6: 0x0000_0FFF,
  m7: 0x3FFF_C000,
  m8: 0x0000_FFFF,
  inv30: 0x11FF_43B1U,
}

///|
/// `R^3 mod n_P256` (`R = 2^256 mod n_P256`) so Montgomery `FnP256` inversion needs only
/// ONE Montgomery multiplication: `mont_mul((x*R)^{-1}, R^3) = x^{-1} * R mod n`.
let k_p256_n_mont_r3 : @core.U256 = @core.U256::from_limbs(
  0xAC8E_BEC9_0B65_A624UL,
  0x111F_28AE_0C05_55C9UL,
  0x2543_B924_6BA5_E93FUL,
  0x503A_54E7_6407_BE65UL,
)

///|
/// `k_sg30_inv256[i] = -(2*i + 1)^{-1} mod 256` (for public `divsteps_30_var` only).
let k_sg30_inv256 : FixedArray[UInt] = [
  0xFFU, 0x55U, 0x33U, 0x49U, 0xC7U, 0x5DU, 0x3BU, 0x11U, 0x0FU, 0xE5U, 0xC3U,
  0x59U, 0xD7U, 0xEDU, 0xCBU, 0x21U, 0x1FU, 0x75U, 0x53U, 0x69U, 0xE7U, 0x7DU,
  0x5BU, 0x31U, 0x2FU, 0x05U, 0xE3U, 0x79U, 0xF7U, 0x0DU, 0xEBU, 0x41U, 0x3FU,
  0x95U, 0x73U, 0x89U, 0x07U, 0x9DU, 0x7BU, 0x51U, 0x4FU, 0x25U, 0x03U, 0x99U,
  0x17U, 0x2DU, 0x0BU, 0x61U, 0x5FU, 0xB5U, 0x93U, 0xA9U, 0x27U, 0xBDU, 0x9BU,
  0x71U, 0x6FU, 0x45U, 0x23U, 0xB9U, 0x37U, 0x4DU, 0x2BU, 0x81U, 0x7FU, 0xD5U,
  0xB3U, 0xC9U, 0x47U, 0xDDU, 0xBBU, 0x91U, 0x8FU, 0x65U, 0x43U, 0xD9U, 0x57U,
  0x6DU, 0x4BU, 0xA1U, 0x9FU, 0xF5U, 0xD3U, 0xE9U, 0x67U, 0xFDU, 0xDBU, 0xB1U,
  0xAFU, 0x85U, 0x63U, 0xF9U, 0x77U, 0x8DU, 0x6BU, 0xC1U, 0xBFU, 0x15U, 0xF3U,
  0x09U, 0x87U, 0x1DU, 0xFBU, 0xD1U, 0xCFU, 0xA5U, 0x83U, 0x19U, 0x97U, 0xADU,
  0x8BU, 0xE1U, 0xDFU, 0x35U, 0x13U, 0x29U, 0xA7U, 0x3DU, 0x1BU, 0xF1U, 0xEFU,
  0xC5U, 0xA3U, 0x39U, 0xB7U, 0xCDU, 0xABU, 0x01U,
]

///|
fn Signed30::wipe(self : Signed30) -> Unit {
  self.v0 = 0
  self.v1 = 0
  self.v2 = 0
  self.v3 = 0
  self.v4 = 0
  self.v5 = 0
  self.v6 = 0
  self.v7 = 0
  self.v8 = 0
}

///|
/// Convert canonical `9x29-bit` `Fe9` limbs directly to `Signed30` (`9x30-bit`).
fn signed30_from_fe9_limbs(a : FixedArray[UInt64]) -> Signed30 {
  let a0 = a.unsafe_get(0)
  let a1 = a.unsafe_get(1)
  let a2 = a.unsafe_get(2)
  let a3 = a.unsafe_get(3)
  let a4 = a.unsafe_get(4)
  let a5 = a.unsafe_get(5)
  let a6 = a.unsafe_get(6)
  let a7 = a.unsafe_get(7)
  let a8 = a.unsafe_get(8)
  {
    v0: (a0 | ((a1 & 1UL) << 29)).to_int(),
    v1: ((a1 >> 1) | ((a2 & 3UL) << 28)).to_int(),
    v2: ((a2 >> 2) | ((a3 & 7UL) << 27)).to_int(),
    v3: ((a3 >> 3) | ((a4 & 15UL) << 26)).to_int(),
    v4: ((a4 >> 4) | ((a5 & 31UL) << 25)).to_int(),
    v5: ((a5 >> 5) | ((a6 & 63UL) << 24)).to_int(),
    v6: ((a6 >> 6) | ((a7 & 127UL) << 23)).to_int(),
    v7: ((a7 >> 7) | ((a8 & 255UL) << 22)).to_int(),
    v8: (a8 >> 8).to_int(),
  }
}

///|
/// Convert canonical `9x29-bit` `Fe9` limbs directly to a 9-element `FixedArray[Int]` (`9x30-bit`).
fn fixed30_from_fe9_limbs(a : FixedArray[UInt64]) -> FixedArray[Int] {
  let a0 = a.unsafe_get(0)
  let a1 = a.unsafe_get(1)
  let a2 = a.unsafe_get(2)
  let a3 = a.unsafe_get(3)
  let a4 = a.unsafe_get(4)
  let a5 = a.unsafe_get(5)
  let a6 = a.unsafe_get(6)
  let a7 = a.unsafe_get(7)
  let a8 = a.unsafe_get(8)
  [
    (a0 | ((a1 & 1UL) << 29)).to_int(),
    ((a1 >> 1) | ((a2 & 3UL) << 28)).to_int(),
    ((a2 >> 2) | ((a3 & 7UL) << 27)).to_int(),
    ((a3 >> 3) | ((a4 & 15UL) << 26)).to_int(),
    ((a4 >> 4) | ((a5 & 31UL) << 25)).to_int(),
    ((a5 >> 5) | ((a6 & 63UL) << 24)).to_int(),
    ((a6 >> 6) | ((a7 & 127UL) << 23)).to_int(),
    ((a7 >> 7) | ((a8 & 255UL) << 22)).to_int(),
    (a8 >> 8).to_int(),
  ]
}

///|
/// Store normalized non-negative `Signed30` (`v0..v7 in [0, 2^30)`, `v8 in [0, 2^16)`)
/// directly into `9x29-bit` `Fe9` limbs.
fn signed30_store_fe9_limbs(out : FixedArray[UInt64], x : Signed30) -> Unit {
  let v0 = x.v0.to_uint64()
  let v1 = x.v1.to_uint64()
  let v2 = x.v2.to_uint64()
  let v3 = x.v3.to_uint64()
  let v4 = x.v4.to_uint64()
  let v5 = x.v5.to_uint64()
  let v6 = x.v6.to_uint64()
  let v7 = x.v7.to_uint64()
  let v8 = x.v8.to_uint64()
  out.unsafe_set(0, v0 & FE9_M29)
  out.unsafe_set(1, ((v0 >> 29) | (v1 << 1)) & FE9_M29)
  out.unsafe_set(2, ((v1 >> 28) | (v2 << 2)) & FE9_M29)
  out.unsafe_set(3, ((v2 >> 27) | (v3 << 3)) & FE9_M29)
  out.unsafe_set(4, ((v3 >> 26) | (v4 << 4)) & FE9_M29)
  out.unsafe_set(5, ((v4 >> 25) | (v5 << 5)) & FE9_M29)
  out.unsafe_set(6, ((v5 >> 24) | (v6 << 6)) & FE9_M29)
  out.unsafe_set(7, ((v6 >> 23) | (v7 << 7)) & FE9_M29)
  out.unsafe_set(8, (v7 >> 22) | (v8 << 8))
}

///|
/// Convert canonical `U256` (`4x64-bit`) to `Signed30` (`9x30-bit`).
fn signed30_from_u256(x : @core.U256) -> Signed30 {
  let l0 = x.l0
  let l1 = x.l1
  let l2 = x.l2
  let l3 = x.l3
  {
    v0: (l0 & SG30_M30_U64).to_int(),
    v1: ((l0 >> 30) & SG30_M30_U64).to_int(),
    v2: (((l0 >> 60) | (l1 << 4)) & SG30_M30_U64).to_int(),
    v3: ((l1 >> 26) & SG30_M30_U64).to_int(),
    v4: (((l1 >> 56) | (l2 << 8)) & SG30_M30_U64).to_int(),
    v5: ((l2 >> 22) & SG30_M30_U64).to_int(),
    v6: (((l2 >> 52) | (l3 << 12)) & SG30_M30_U64).to_int(),
    v7: ((l3 >> 18) & SG30_M30_U64).to_int(),
    v8: (l3 >> 48).to_int(),
  }
}

///|
/// Convert canonical `U256` (`4x64-bit`) directly to a 9-element `FixedArray[Int]` (`9x30-bit`).
fn fixed30_from_u256(x : @core.U256) -> FixedArray[Int] {
  let l0 = x.l0
  let l1 = x.l1
  let l2 = x.l2
  let l3 = x.l3
  [
    (l0 & SG30_M30_U64).to_int(),
    ((l0 >> 30) & SG30_M30_U64).to_int(),
    (((l0 >> 60) | (l1 << 4)) & SG30_M30_U64).to_int(),
    ((l1 >> 26) & SG30_M30_U64).to_int(),
    (((l1 >> 56) | (l2 << 8)) & SG30_M30_U64).to_int(),
    ((l2 >> 22) & SG30_M30_U64).to_int(),
    (((l2 >> 52) | (l3 << 12)) & SG30_M30_U64).to_int(),
    ((l3 >> 18) & SG30_M30_U64).to_int(),
    (l3 >> 48).to_int(),
  ]
}

///|
/// Convert normalized non-negative `Signed30` (`< 2^256`) to `U256` (`4x64-bit`).
fn signed30_to_u256(x : Signed30) -> @core.U256 {
  let v0 = x.v0.to_uint64()
  let v1 = x.v1.to_uint64()
  let v2 = x.v2.to_uint64()
  let v3 = x.v3.to_uint64()
  let v4 = x.v4.to_uint64()
  let v5 = x.v5.to_uint64()
  let v6 = x.v6.to_uint64()
  let v7 = x.v7.to_uint64()
  let v8 = x.v8.to_uint64()
  let l0 = v0 | (v1 << 30) | (v2 << 60)
  let l1 = (v2 >> 4) | (v3 << 26) | (v4 << 56)
  let l2 = (v4 >> 8) | (v5 << 22) | (v6 << 52)
  let l3 = (v6 >> 12) | (v7 << 18) | (v8 << 48)
  @core.U256::from_limbs(l0, l1, l2, l3)
}

///|
/// Unrolled constant-time update `(d, e) <- (t / 2^30) * (d, e) mod M` keeping
/// `d, e in (-2*M, M)` with limbs in `(-2^30, 2^30)`.
/// Marked `#inline(never)` (`R1-18`, `A2-04`) so the compiled binary preserves
/// its independent `StrictBranchless` ELF symbol and never inherits a loop host policy.
#inline(never)
fn sg30_update_de_30(
  d : Signed30,
  e : Signed30,
  u : Int,
  v : Int,
  q : Int,
  r : Int,
  m : ModInfo30,
) -> Unit {
  let u64 = u.to_int64()
  let v64 = v.to_int64()
  let q64 = q.to_int64()
  let r64 = r.to_int64()

  let sd = d.v8 >> 31
  let se = e.v8 >> 31
  let mut md = (u & sd) + (v & se)
  let mut me = (q & sd) + (r & se)

  let d0 = d.v0.to_int64()
  let e0 = e.v0.to_int64()
  let mut cd = u64 * d0 + v64 * e0
  let mut ce = q64 * d0 + r64 * e0

  let md_adj = ((m.inv30 * cd.to_int().reinterpret_as_uint() +
    md.reinterpret_as_uint()) &
    SG30_M30_U).reinterpret_as_int()
  let me_adj = ((m.inv30 * ce.to_int().reinterpret_as_uint() +
    me.reinterpret_as_uint()) &
    SG30_M30_U).reinterpret_as_int()
  md = md - md_adj
  me = me - me_adj
  let md64 = md.to_int64()
  let me64 = me.to_int64()

  cd = (cd + m.m0.to_int64() * md64) >> 30
  ce = (ce + m.m0.to_int64() * me64) >> 30

  let d1 = d.v1.to_int64()
  let e1 = e.v1.to_int64()
  cd = cd + u64 * d1 + v64 * e1 + m.m1.to_int64() * md64
  ce = ce + q64 * d1 + r64 * e1 + m.m1.to_int64() * me64
  d.v0 = (cd & SG30_M30_I64).to_int()
  e.v0 = (ce & SG30_M30_I64).to_int()
  cd = cd >> 30
  ce = ce >> 30

  let d2 = d.v2.to_int64()
  let e2 = e.v2.to_int64()
  cd = cd + u64 * d2 + v64 * e2 + m.m2.to_int64() * md64
  ce = ce + q64 * d2 + r64 * e2 + m.m2.to_int64() * me64
  d.v1 = (cd & SG30_M30_I64).to_int()
  e.v1 = (ce & SG30_M30_I64).to_int()
  cd = cd >> 30
  ce = ce >> 30

  let d3 = d.v3.to_int64()
  let e3 = e.v3.to_int64()
  cd = cd + u64 * d3 + v64 * e3 + m.m3.to_int64() * md64
  ce = ce + q64 * d3 + r64 * e3 + m.m3.to_int64() * me64
  d.v2 = (cd & SG30_M30_I64).to_int()
  e.v2 = (ce & SG30_M30_I64).to_int()
  cd = cd >> 30
  ce = ce >> 30

  let d4 = d.v4.to_int64()
  let e4 = e.v4.to_int64()
  cd = cd + u64 * d4 + v64 * e4 + m.m4.to_int64() * md64
  ce = ce + q64 * d4 + r64 * e4 + m.m4.to_int64() * me64
  d.v3 = (cd & SG30_M30_I64).to_int()
  e.v3 = (ce & SG30_M30_I64).to_int()
  cd = cd >> 30
  ce = ce >> 30

  let d5 = d.v5.to_int64()
  let e5 = e.v5.to_int64()
  cd = cd + u64 * d5 + v64 * e5 + m.m5.to_int64() * md64
  ce = ce + q64 * d5 + r64 * e5 + m.m5.to_int64() * me64
  d.v4 = (cd & SG30_M30_I64).to_int()
  e.v4 = (ce & SG30_M30_I64).to_int()
  cd = cd >> 30
  ce = ce >> 30

  let d6 = d.v6.to_int64()
  let e6 = e.v6.to_int64()
  cd = cd + u64 * d6 + v64 * e6 + m.m6.to_int64() * md64
  ce = ce + q64 * d6 + r64 * e6 + m.m6.to_int64() * me64
  d.v5 = (cd & SG30_M30_I64).to_int()
  e.v5 = (ce & SG30_M30_I64).to_int()
  cd = cd >> 30
  ce = ce >> 30

  let d7 = d.v7.to_int64()
  let e7 = e.v7.to_int64()
  cd = cd + u64 * d7 + v64 * e7 + m.m7.to_int64() * md64
  ce = ce + q64 * d7 + r64 * e7 + m.m7.to_int64() * me64
  d.v6 = (cd & SG30_M30_I64).to_int()
  e.v6 = (ce & SG30_M30_I64).to_int()
  cd = cd >> 30
  ce = ce >> 30

  let d8 = d.v8.to_int64()
  let e8 = e.v8.to_int64()
  cd = cd + u64 * d8 + v64 * e8 + m.m8.to_int64() * md64
  ce = ce + q64 * d8 + r64 * e8 + m.m8.to_int64() * me64
  d.v7 = (cd & SG30_M30_I64).to_int()
  e.v7 = (ce & SG30_M30_I64).to_int()
  d.v8 = (cd >> 30).to_int()
  e.v8 = (ce >> 30).to_int()
}

///|
/// Unrolled constant-time update `(f, g) <- (t / 2^30) * (f, g)`.
/// Marked `#inline(never)` (`R1-18`, `A2-04`) so the compiled binary preserves
/// its independent `StrictBranchless` ELF symbol and never inlines into `sg30_invert_ct_core`.
#inline(never)
fn sg30_update_fg_30_ct(
  f : Signed30,
  g : Signed30,
  u : Int,
  v : Int,
  q : Int,
  r : Int,
) -> Unit {
  let u64 = u.to_int64()
  let v64 = v.to_int64()
  let q64 = q.to_int64()
  let r64 = r.to_int64()

  let f0 = f.v0.to_int64()
  let g0 = g.v0.to_int64()
  let mut cf = (u64 * f0 + v64 * g0) >> 30
  let mut cg = (q64 * f0 + r64 * g0) >> 30

  let f1 = f.v1.to_int64()
  let g1 = g.v1.to_int64()
  cf = cf + u64 * f1 + v64 * g1
  cg = cg + q64 * f1 + r64 * g1
  f.v0 = (cf & SG30_M30_I64).to_int()
  g.v0 = (cg & SG30_M30_I64).to_int()
  cf = cf >> 30
  cg = cg >> 30

  let f2 = f.v2.to_int64()
  let g2 = g.v2.to_int64()
  cf = cf + u64 * f2 + v64 * g2
  cg = cg + q64 * f2 + r64 * g2
  f.v1 = (cf & SG30_M30_I64).to_int()
  g.v1 = (cg & SG30_M30_I64).to_int()
  cf = cf >> 30
  cg = cg >> 30

  let f3 = f.v3.to_int64()
  let g3 = g.v3.to_int64()
  cf = cf + u64 * f3 + v64 * g3
  cg = cg + q64 * f3 + r64 * g3
  f.v2 = (cf & SG30_M30_I64).to_int()
  g.v2 = (cg & SG30_M30_I64).to_int()
  cf = cf >> 30
  cg = cg >> 30

  let f4 = f.v4.to_int64()
  let g4 = g.v4.to_int64()
  cf = cf + u64 * f4 + v64 * g4
  cg = cg + q64 * f4 + r64 * g4
  f.v3 = (cf & SG30_M30_I64).to_int()
  g.v3 = (cg & SG30_M30_I64).to_int()
  cf = cf >> 30
  cg = cg >> 30

  let f5 = f.v5.to_int64()
  let g5 = g.v5.to_int64()
  cf = cf + u64 * f5 + v64 * g5
  cg = cg + q64 * f5 + r64 * g5
  f.v4 = (cf & SG30_M30_I64).to_int()
  g.v4 = (cg & SG30_M30_I64).to_int()
  cf = cf >> 30
  cg = cg >> 30

  let f6 = f.v6.to_int64()
  let g6 = g.v6.to_int64()
  cf = cf + u64 * f6 + v64 * g6
  cg = cg + q64 * f6 + r64 * g6
  f.v5 = (cf & SG30_M30_I64).to_int()
  g.v5 = (cg & SG30_M30_I64).to_int()
  cf = cf >> 30
  cg = cg >> 30

  let f7 = f.v7.to_int64()
  let g7 = g.v7.to_int64()
  cf = cf + u64 * f7 + v64 * g7
  cg = cg + q64 * f7 + r64 * g7
  f.v6 = (cf & SG30_M30_I64).to_int()
  g.v6 = (cg & SG30_M30_I64).to_int()
  cf = cf >> 30
  cg = cg >> 30

  let f8 = f.v8.to_int64()
  let g8 = g.v8.to_int64()
  cf = cf + u64 * f8 + v64 * g8
  cg = cg + q64 * f8 + r64 * g8
  f.v7 = (cf & SG30_M30_I64).to_int()
  g.v7 = (cg & SG30_M30_I64).to_int()
  f.v8 = (cf >> 30).to_int()
  g.v8 = (cg >> 30).to_int()
}

///|
/// Variable-length update `(f, g) <- (t / 2^30) * (f, g)` for `1 <= len <= 9`.
/// PUBLIC VERIFICATION INPUTS ONLY.
fn sg30_update_fg_30_var(
  len : Int,
  f : FixedArray[Int],
  g : FixedArray[Int],
  u : Int,
  v : Int,
  q : Int,
  r : Int,
) -> Unit {
  let u64 = u.to_int64()
  let v64 = v.to_int64()
  let q64 = q.to_int64()
  let r64 = r.to_int64()
  let f0 = f.unsafe_get(0).to_int64()
  let g0 = g.unsafe_get(0).to_int64()
  let mut cf = (u64 * f0 + v64 * g0) >> 30
  let mut cg = (q64 * f0 + r64 * g0) >> 30
  for i = 1; i < len; i = i + 1 {
    let fi = f.unsafe_get(i).to_int64()
    let gi = g.unsafe_get(i).to_int64()
    cf = cf + u64 * fi + v64 * gi
    cg = cg + q64 * fi + r64 * gi
    f.unsafe_set(i - 1, (cf & SG30_M30_I64).to_int())
    g.unsafe_set(i - 1, (cg & SG30_M30_I64).to_int())
    cf = cf >> 30
    cg = cg >> 30
  }
  f.unsafe_set(len - 1, cf.to_int())
  g.unsafe_set(len - 1, cg.to_int())
}

///|
/// Branchless canonical normalization of `r in (-2*M, M)` (negating if `sign < 0`)
/// into `[0, M)` with every limb in `[0, 2^30)`.
/// Marked `#inline(never)` (`R1-18`, `A2-04`) so the compiled binary preserves
/// its independent `StrictBranchless` ELF symbol.
#inline(never)
fn sg30_normalize_30(r : Signed30, sign : Int, m : ModInfo30) -> Unit {
  let mut r0 = r.v0
  let mut r1 = r.v1
  let mut r2 = r.v2
  let mut r3 = r.v3
  let mut r4 = r.v4
  let mut r5 = r.v5
  let mut r6 = r.v6
  let mut r7 = r.v7
  let mut r8 = r.v8

  let cond_add1 = r8 >> 31
  r0 = r0 + (m.m0 & cond_add1)
  r1 = r1 + (m.m1 & cond_add1)
  r2 = r2 + (m.m2 & cond_add1)
  r3 = r3 + (m.m3 & cond_add1)
  r4 = r4 + (m.m4 & cond_add1)
  r5 = r5 + (m.m5 & cond_add1)
  r6 = r6 + (m.m6 & cond_add1)
  r7 = r7 + (m.m7 & cond_add1)
  r8 = r8 + (m.m8 & cond_add1)

  let cond_neg = sign >> 31
  r0 = (r0 ^ cond_neg) - cond_neg
  r1 = (r1 ^ cond_neg) - cond_neg
  r2 = (r2 ^ cond_neg) - cond_neg
  r3 = (r3 ^ cond_neg) - cond_neg
  r4 = (r4 ^ cond_neg) - cond_neg
  r5 = (r5 ^ cond_neg) - cond_neg
  r6 = (r6 ^ cond_neg) - cond_neg
  r7 = (r7 ^ cond_neg) - cond_neg
  r8 = (r8 ^ cond_neg) - cond_neg

  r1 = r1 + (r0 >> 30)
  r0 = r0 & SG30_M30
  r2 = r2 + (r1 >> 30)
  r1 = r1 & SG30_M30
  r3 = r3 + (r2 >> 30)
  r2 = r2 & SG30_M30
  r4 = r4 + (r3 >> 30)
  r3 = r3 & SG30_M30
  r5 = r5 + (r4 >> 30)
  r4 = r4 & SG30_M30
  r6 = r6 + (r5 >> 30)
  r5 = r5 & SG30_M30
  r7 = r7 + (r6 >> 30)
  r6 = r6 & SG30_M30
  r8 = r8 + (r7 >> 30)
  r7 = r7 & SG30_M30

  let cond_add2 = r8 >> 31
  r0 = r0 + (m.m0 & cond_add2)
  r1 = r1 + (m.m1 & cond_add2)
  r2 = r2 + (m.m2 & cond_add2)
  r3 = r3 + (m.m3 & cond_add2)
  r4 = r4 + (m.m4 & cond_add2)
  r5 = r5 + (m.m5 & cond_add2)
  r6 = r6 + (m.m6 & cond_add2)
  r7 = r7 + (m.m7 & cond_add2)
  r8 = r8 + (m.m8 & cond_add2)

  r1 = r1 + (r0 >> 30)
  r0 = r0 & SG30_M30
  r2 = r2 + (r1 >> 30)
  r1 = r1 & SG30_M30
  r3 = r3 + (r2 >> 30)
  r2 = r2 & SG30_M30
  r4 = r4 + (r3 >> 30)
  r3 = r3 & SG30_M30
  r5 = r5 + (r4 >> 30)
  r4 = r4 & SG30_M30
  r6 = r6 + (r5 >> 30)
  r5 = r5 & SG30_M30
  r7 = r7 + (r6 >> 30)
  r6 = r6 & SG30_M30
  r8 = r8 + (r7 >> 30)
  r7 = r7 & SG30_M30

  r.v0 = r0
  r.v1 = r1
  r.v2 = r2
  r.v3 = r3
  r.v4 = r4
  r.v5 = r5
  r.v6 = r6
  r.v7 = r7
  r.v8 = r8
}

///|
/// Strictly branch-free 32-bit zero test returning `-1` (`0xFFFF_FFFF`) iff `x == 0`,
/// and `0` iff `x != 0`. Uses unsigned subtraction to avoid signed overflow.
fn sg30_int_is_zero_mask(x : Int) -> Int {
  let u = x.reinterpret_as_uint()
  let nz = (u | (0U - u)) >> 31
  (0U - (1U ^ nz)).reinterpret_as_int()
}

///|
/// Strictly branch-free all-9-limb zero check returning `-1` iff every limb of `x` is `0`.
fn sg30_signed30_is_zero_mask(x : Signed30) -> Int {
  let acc = x.v0 | x.v1 | x.v2 | x.v3 | x.v4 | x.v5 | x.v6 | x.v7 | x.v8
  sg30_int_is_zero_mask(acc)
}

///|
/// Strictly branch-free `SFC-022` terminal convergence guard evaluated BEFORE wiping `(e, f, g)`.
/// Traverses every signed limb of `(d, f, g)` with fixed bitwise operations:
/// - Nonzero input (`in_is_zero_mask == 0`): authorizes `d` iff `g == 0` AND
///   (`f == +1` in canonical 9x30-bit limbs `(1, 0, ..., 0)` OR `f == -1` in canonical
///   signed-top-limb representation `(SG30_M30, ..., SG30_M30, -1)`).
/// - Zero input (`in_is_zero_mask == -1`): enforces the explicit `0 -> 0` convention,
///   validates `g == 0 && f == m && d == 0`, and masks `d` to `0`.
/// On ANY violation, masks all 9 limbs of `d` to `0` (withholding any unverified inverse
/// or dependent signature) and returns `0` (failure); returns `-1` iff valid.
fn sg30_apply_convergence_guard(
  d : Signed30,
  f : Signed30,
  g : Signed30,
  m : ModInfo30,
  in_is_zero_mask : Int,
) -> Int {
  let g_zero_mask = sg30_signed30_is_zero_mask(g)
  let f_pos1_diff = (f.v0 ^ 1) |
    f.v1 |
    f.v2 |
    f.v3 |
    f.v4 |
    f.v5 |
    f.v6 |
    f.v7 |
    f.v8
  let f_pos1_mask = sg30_int_is_zero_mask(f_pos1_diff)
  let f_neg1_diff = (f.v0 ^ SG30_M30) |
    (f.v1 ^ SG30_M30) |
    (f.v2 ^ SG30_M30) |
    (f.v3 ^ SG30_M30) |
    (f.v4 ^ SG30_M30) |
    (f.v5 ^ SG30_M30) |
    (f.v6 ^ SG30_M30) |
    (f.v7 ^ SG30_M30) |
    (f.v8 ^ -1)
  let f_neg1_mask = sg30_int_is_zero_mask(f_neg1_diff)
  let f_unit_mask = f_pos1_mask | f_neg1_mask
  let f_mod_diff = (f.v0 ^ m.m0) |
    (f.v1 ^ m.m1) |
    (f.v2 ^ m.m2) |
    (f.v3 ^ m.m3) |
    (f.v4 ^ m.m4) |
    (f.v5 ^ m.m5) |
    (f.v6 ^ m.m6) |
    (f.v7 ^ m.m7) |
    (f.v8 ^ m.m8)
  let f_mod_mask = sg30_int_is_zero_mask(f_mod_diff)
  let d_zero_mask = sg30_signed30_is_zero_mask(d)
  let nonzero_auth_mask = (in_is_zero_mask ^ -1) & g_zero_mask & f_unit_mask
  let zero_valid_mask = in_is_zero_mask & g_zero_mask & f_mod_mask & d_zero_mask
  d.v0 = d.v0 & nonzero_auth_mask
  d.v1 = d.v1 & nonzero_auth_mask
  d.v2 = d.v2 & nonzero_auth_mask
  d.v3 = d.v3 & nonzero_auth_mask
  d.v4 = d.v4 & nonzero_auth_mask
  d.v5 = d.v5 & nonzero_auth_mask
  d.v6 = d.v6 & nonzero_auth_mask
  d.v7 = d.v7 & nonzero_auth_mask
  d.v8 = d.v8 & nonzero_auth_mask
  nonzero_auth_mask | zero_valid_mask
}

///|
/// Core constant-time Bernstein-Yang SafeGCD inversion operating strictly on
/// caller-owned `Signed30` workspaces (`d`, `e`, `f`, `g`) with ZERO heap allocations
/// and ZERO reference-count drop branches (`R1-18`, `A2-04`), so compiled disassembly
/// contains ONLY the exact two public counted-loop back-edges (20 outer batches x 30
/// inner divsteps = 600 divsteps). Evaluates the branch-free `SFC-022` convergence
/// guard (`g == 0` and `|f| == 1` for nonzero inputs; `g == 0 && f == m && d == 0` for
/// zero inputs), masks `d` to `0` on any violation or zero input, wipes `e`, `f`, `g`
/// in place (`CAG-24/25`), and returns `-1` iff the terminal invariant held (`0` on failure).
#inline(never)
fn sg30_invert_ct_core(
  d : Signed30,
  e : Signed30,
  f : Signed30,
  g : Signed30,
  m : ModInfo30,
) -> Int {
  let in_is_zero_mask = sg30_signed30_is_zero_mask(g)
  let mut zeta = -1
  // 20 batches x 30 divsteps = 600 executed divsteps (literature bound 590 for 256-bit M;
  // SFC-018 full 600-step P3 convergence remains model-open, guarded at runtime by SFC-022).
  for _iter = 0; _iter < 20; _iter = _iter + 1 {
    let mut fl = f.v0.reinterpret_as_uint()
    let mut gl = g.v0.reinterpret_as_uint()
    let mut u = 1U
    let mut v = 0U
    let mut q = 0U
    let mut r = 1U
    for _step = 0; _step < 30; _step = _step + 1 {
      let mask1 = (zeta >> 31).reinterpret_as_uint()
      let mask2 = 0U - (gl & 1U)
      let x = (fl ^ mask1) - mask1
      let y = (u ^ mask1) - mask1
      let z = (v ^ mask1) - mask1
      gl = gl + (x & mask2)
      q = q + (y & mask2)
      r = r + (z & mask2)
      let cm = mask1 & mask2
      zeta = (zeta ^ cm.reinterpret_as_int()) - 1
      fl = fl + (gl & cm)
      u = u + (q & cm)
      v = v + (r & cm)
      gl = gl >> 1
      u = u << 1
      v = v << 1
    }
    let ui = u.reinterpret_as_int()
    let vi = v.reinterpret_as_int()
    let qi = q.reinterpret_as_int()
    let ri = r.reinterpret_as_int()
    sg30_update_de_30(d, e, ui, vi, qi, ri, m)
    sg30_update_fg_30_ct(f, g, ui, vi, qi, ri)
  }
  let f_sign = f.v8
  sg30_normalize_30(d, f_sign, m)
  let valid_mask = sg30_apply_convergence_guard(d, f, g, m, in_is_zero_mask)
  e.wipe()
  f.wipe()
  g.wipe()
  valid_mask
}

///|
/// Branchless conversion of SafeGCD30 `valid_mask` (`-1` iff convergence verified,
/// `0` iff non-convergent/faulted) into a strict 64-bit mask (`0xFFFF_FFFF_FFFF_FFFFUL`
/// iff `valid_mask == -1`, else `0UL`).
fn sg30_valid_mask_to_u64(valid_mask : Int) -> UInt64 {
  let diff = (valid_mask ^ -1).reinterpret_as_uint()
  let nz = (diff | (0U - diff)) >> 31
  let valid_bit = (1U - nz).to_uint64()
  0UL - valid_bit
}

///|
/// Branchless conversion of SafeGCD30 `valid_mask` (`-1` iff verified) into `@core.Choice`.
fn sg30_valid_mask_to_choice(valid_mask : Int) -> @core.Choice {
  let diff = (valid_mask ^ -1).reinterpret_as_uint()
  let nz = (diff | (0U - diff)) >> 31
  @core.Choice::from_bit((1U - nz).to_uint64())
}

///|
/// Workspace allocator wrapper around `sg30_invert_ct_core` keeping all heap
/// allocations and MoonBit RC drops outside the audited `sg30_invert_ct_core` kernel.
/// Returns BOTH the masked inverse `d` AND the `SFC-022` `valid_mask` (`-1` iff verified,
/// `0` iff faulted/non-convergent) — NEVER discards `valid_mask` (`SFC-022`).
fn safegcd30_invert_ct_alloc(g : Signed30, m : ModInfo30) -> (Signed30, Int) {
  let d : Signed30 = {
    v0: 0,
    v1: 0,
    v2: 0,
    v3: 0,
    v4: 0,
    v5: 0,
    v6: 0,
    v7: 0,
    v8: 0,
  }
  let e : Signed30 = {
    v0: 1,
    v1: 0,
    v2: 0,
    v3: 0,
    v4: 0,
    v5: 0,
    v6: 0,
    v7: 0,
    v8: 0,
  }
  let f : Signed30 = {
    v0: m.m0,
    v1: m.m1,
    v2: m.m2,
    v3: m.m3,
    v4: m.m4,
    v5: m.m5,
    v6: m.m6,
    v7: m.m7,
    v8: m.m8,
  }
  let valid_mask = sg30_invert_ct_core(d, e, f, g, m)
  (d, valid_mask)
}

///|
/// Core variable-time Bernstein-Yang SafeGCD inversion mutating `g` in place (`0 <= g < M < 2^256`).
/// PUBLIC VERIFICATION INPUTS ONLY — NEVER call on secret scalars or secret nonces!
/// Inlines `divsteps_30_var` directly so ZERO tuples or transition structs are allocated inside the loop.
fn sg30_invert_public_core(g : FixedArray[Int], m : ModInfo30) -> Signed30 {
  if (g.unsafe_get(0) |
      g.unsafe_get(1) |
      g.unsafe_get(2) |
      g.unsafe_get(3) |
      g.unsafe_get(4) |
      g.unsafe_get(5) |
      g.unsafe_get(6) |
      g.unsafe_get(7) |
      g.unsafe_get(8)) ==
    0 {
    return { v0: 0, v1: 0, v2: 0, v3: 0, v4: 0, v5: 0, v6: 0, v7: 0, v8: 0 }
  }
  let g_orig0 = g.unsafe_get(0)
  let g_orig1 = g.unsafe_get(1)
  let g_orig2 = g.unsafe_get(2)
  let g_orig3 = g.unsafe_get(3)
  let g_orig4 = g.unsafe_get(4)
  let g_orig5 = g.unsafe_get(5)
  let g_orig6 = g.unsafe_get(6)
  let g_orig7 = g.unsafe_get(7)
  let g_orig8 = g.unsafe_get(8)
  let d : Signed30 = {
    v0: 0,
    v1: 0,
    v2: 0,
    v3: 0,
    v4: 0,
    v5: 0,
    v6: 0,
    v7: 0,
    v8: 0,
  }
  let e : Signed30 = {
    v0: 1,
    v1: 0,
    v2: 0,
    v3: 0,
    v4: 0,
    v5: 0,
    v6: 0,
    v7: 0,
    v8: 0,
  }
  let f : FixedArray[Int] = [
    m.m0,
    m.m1,
    m.m2,
    m.m3,
    m.m4,
    m.m5,
    m.m6,
    m.m7,
    m.m8,
  ]
  let mut len = 9
  let mut eta = -1
  let mut converged = false
  for _iter = 0; _iter < 30; _iter = _iter + 1 {
    let mut fl = f.unsafe_get(0).reinterpret_as_uint()
    let mut gl = g.unsafe_get(0).reinterpret_as_uint()
    let mut u = 1U
    let mut v = 0U
    let mut q = 0U
    let mut r = 1U
    let mut i = 30
    while true {
      let zeros = (gl | (0xFFFF_FFFFU << i)).ctz()
      u = u << zeros
      v = v << zeros
      eta = eta - zeros
      i = i - zeros
      if i == 0 {
        break
      }
      gl = gl >> zeros
      if eta < 0 {
        eta = -eta
        let tf = fl
        fl = gl
        gl = 0U - tf
        let tu = u
        u = q
        q = 0U - tu
        let tv = v
        v = r
        r = 0U - tv
      }
      let eta_p1 = eta + 1
      let limit = if eta_p1 > i { i } else { eta_p1 }
      let mask = (0xFFFF_FFFFU >> (32 - limit)) & 255U
      let idx = ((fl >> 1) & 127U).reinterpret_as_int()
      let w = (gl * k_sg30_inv256.unsafe_get(idx)) & mask
      gl = gl + fl * w
      q = q + u * w
      r = r + v * w
    }
    let ui = u.reinterpret_as_int()
    let vi = v.reinterpret_as_int()
    let qi = q.reinterpret_as_int()
    let ri = r.reinterpret_as_int()
    sg30_update_de_30(d, e, ui, vi, qi, ri, m)
    sg30_update_fg_30_var(len, f, g, ui, vi, qi, ri)
    if g.unsafe_get(0) == 0 {
      let mut nz = 0
      for j = 1; j < len; j = j + 1 {
        nz = nz | g.unsafe_get(j)
      }
      if nz == 0 {
        converged = true
        break
      }
    }
    let fn_top = f.unsafe_get(len - 1)
    let gn_top = g.unsafe_get(len - 1)
    let mut cond = (len - 2) >> 31
    cond = cond | (fn_top ^ (fn_top >> 31))
    cond = cond | (gn_top ^ (gn_top >> 31))
    if cond == 0 {
      let f_prev = f.unsafe_get(len - 2).reinterpret_as_uint() |
        (fn_top.reinterpret_as_uint() << 30)
      let g_prev = g.unsafe_get(len - 2).reinterpret_as_uint() |
        (gn_top.reinterpret_as_uint() << 30)
      f.unsafe_set(len - 2, f_prev.reinterpret_as_int())
      g.unsafe_set(len - 2, g_prev.reinterpret_as_int())
      len = len - 1
    }
  }
  if !converged {
    let x_orig : Signed30 = {
      v0: g_orig0,
      v1: g_orig1,
      v2: g_orig2,
      v3: g_orig3,
      v4: g_orig4,
      v5: g_orig5,
      v6: g_orig6,
      v7: g_orig7,
      v8: g_orig8,
    }
    let m_s30 : Signed30 = {
      v0: m.m0,
      v1: m.m1,
      v2: m.m2,
      v3: m.m3,
      v4: m.m4,
      v5: m.m5,
      v6: m.m6,
      v7: m.m7,
      v8: m.m8,
    }
    return signed30_from_u256(
      inv_mod_odd_u256_public(signed30_to_u256(x_orig), signed30_to_u256(m_s30)),
    )
  }
  sg30_normalize_30(d, f.unsafe_get(len - 1), m)
  d
}

// ============================================================================
// Package-Private Curve-Specific SafeGCD30 Entrypoints
// ============================================================================

///|
fn safegcd30_fe9_secp_inv_ct_checked(
  out : FixedArray[UInt64],
  a : FixedArray[UInt64],
) -> Int {
  let g = signed30_from_fe9_limbs(a)
  let (inv, valid_mask) = safegcd30_invert_ct_alloc(g, k_modinfo30_secp_p)
  signed30_store_fe9_limbs(out, inv)
  inv.wipe()
  valid_mask
}

///|
fn safegcd30_fe9_secp_inv_ct(
  out : FixedArray[UInt64],
  a : FixedArray[UInt64],
) -> Unit {
  let valid_mask = safegcd30_fe9_secp_inv_ct_checked(out, a)
  let m = sg30_valid_mask_to_u64(valid_mask)
  for i = 0; i < 9; i = i + 1 {
    out.unsafe_set(i, out.unsafe_get(i) & m)
  }
}

///|
fn safegcd30_fe9_p256_inv_ct_checked(
  out : FixedArray[UInt64],
  a : FixedArray[UInt64],
) -> Int {
  let g = signed30_from_fe9_limbs(a)
  let (inv, valid_mask) = safegcd30_invert_ct_alloc(g, k_modinfo30_p256_p)
  signed30_store_fe9_limbs(out, inv)
  inv.wipe()
  valid_mask
}

///|
fn safegcd30_fe9_p256_inv_ct(
  out : FixedArray[UInt64],
  a : FixedArray[UInt64],
) -> Unit {
  let valid_mask = safegcd30_fe9_p256_inv_ct_checked(out, a)
  let m = sg30_valid_mask_to_u64(valid_mask)
  for i = 0; i < 9; i = i + 1 {
    out.unsafe_set(i, out.unsafe_get(i) & m)
  }
}

///|
fn safegcd30_fe9_secp_inv_public(
  out : FixedArray[UInt64],
  a : FixedArray[UInt64],
) -> Unit {
  let g = fixed30_from_fe9_limbs(a)
  let inv = sg30_invert_public_core(g, k_modinfo30_secp_p)
  signed30_store_fe9_limbs(out, inv)
}

///|
fn safegcd30_fe9_p256_inv_public(
  out : FixedArray[UInt64],
  a : FixedArray[UInt64],
) -> Unit {
  let g = fixed30_from_fe9_limbs(a)
  let inv = sg30_invert_public_core(g, k_modinfo30_p256_p)
  signed30_store_fe9_limbs(out, inv)
}

///|
fn safegcd30_secp_n_inv_ct(a : @core.U256) -> (@core.U256, Int) {
  let g = signed30_from_u256(a)
  let (inv, valid_mask) = safegcd30_invert_ct_alloc(g, k_modinfo30_secp_n)
  let raw = signed30_to_u256(inv)
  inv.wipe()
  let m = sg30_valid_mask_to_u64(valid_mask)
  let res : @core.U256 = {
    l0: raw.l0 & m,
    l1: raw.l1 & m,
    l2: raw.l2 & m,
    l3: raw.l3 & m,
  }
  (res, valid_mask)
}

///|
fn safegcd30_secp_n_inv_public(a : @core.U256) -> @core.U256 {
  let g = fixed30_from_u256(a)
  let inv = sg30_invert_public_core(g, k_modinfo30_secp_n)
  signed30_to_u256(inv)
}

///|
fn safegcd30_p256_n_inv_ct(a : @core.U256) -> (@core.U256, Int) {
  let g = signed30_from_u256(a)
  let (inv, valid_mask) = safegcd30_invert_ct_alloc(g, k_modinfo30_p256_n)
  let raw = signed30_to_u256(inv)
  inv.wipe()
  let m = sg30_valid_mask_to_u64(valid_mask)
  let res : @core.U256 = {
    l0: raw.l0 & m,
    l1: raw.l1 & m,
    l2: raw.l2 & m,
    l3: raw.l3 & m,
  }
  (res, valid_mask)
}

///|
fn safegcd30_p256_n_inv_public(a : @core.U256) -> @core.U256 {
  let g = fixed30_from_u256(a)
  let inv = sg30_invert_public_core(g, k_modinfo30_p256_n)
  signed30_to_u256(inv)
}
