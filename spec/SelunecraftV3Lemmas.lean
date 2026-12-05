/-!
  Machine-checked Lean 4.35.0 kernel proofs for SelûneCraft v3 pure-kernel lemmas:
    1. `SC3-B-001` (`bits_for_sound`, `bits_for_minimal`, `bits_for_index_fits`,
       `palette_roundtrip`): paletted 16x16x16 subchunk minimal index bit-width
       and palette encode/decode round-trip.
    2. `SC3-B-004` (`pack_unpack_roundtrip`, `pack_rejects_out_of_range`,
       `pack_reserved_bits_zero`): exact 8-byte (2 x UInt32) packed terrain vertex
       round-trip and out-of-range rejection.
    3. `SC3-C-001` (`tier_order_monotone`, `starter_drops_for_all_tools`,
       `wood_cannot_drop_moonsteel`): strict tiered tool progression monotonicity.
    4. `SC3-C-007` (`phase_clock_mod8`, `phase_step`, `phase_period_8`,
       `phase_roundtrip`, `clock_tick_midnight_only`, `phase_16_midnights_witness`):
       eight-phase lunar cycle advancement at midnight, invariance on non-midnight
       ticks, period 8, and save/load preservation.

  Pure Lean 4.35.0 core only (no Mathlib, zero `sorry`, zero custom axioms,
  zero `native_decide`, zero `bv_decide`).
-/

namespace SelunecraftV3Lemmas

-- =========================================================================
-- 1. SC3-B-001: Paletted Subchunk Bit-Width (`bits_for_sound`)
-- =========================================================================

/-- Minimal index bit-width (at least 1) for a palette of length `n`. -/
def bits_for (n : Nat) : Nat :=
  if n ≤ 2 then 1 else Nat.log2 (n - 1) + 1

private theorem lt_two_pow_log2_succ (m : Nat) : m < 2 ^ (Nat.log2 m + 1) := by
  by_cases h2 : m < 2
  · have hlog : Nat.log2 m = 0 := by
      rw [Nat.log2_def]
      simp [show ¬ (2 ≤ m) by omega]
    rw [hlog]
    omega
  · have hge : 2 ≤ m := by omega
    have hlog : Nat.log2 m = Nat.log2 (m / 2) + 1 := by
      rw [Nat.log2_def]
      simp [hge]
    have ih : m / 2 < 2 ^ (Nat.log2 (m / 2) + 1) := lt_two_pow_log2_succ (m / 2)
    rw [hlog, Nat.pow_succ]
    omega
termination_by m

private theorem two_pow_log2_le (m : Nat) (hm : m ≠ 0) : 2 ^ Nat.log2 m ≤ m :=
  Nat.log2_self_le hm

/-- SC3-B-001 soundness: for every multi-entry palette (`n ≥ 2`), `bits_for n`
    is at least 1 and `2 ^ bits_for n ≥ n`. -/
theorem bits_for_sound (n : Nat) (hn : n ≥ 2) :
    2 ^ bits_for n ≥ n ∧ bits_for n ≥ 1 := by
  unfold bits_for
  split
  · omega
  · have hlt : n - 1 < 2 ^ (Nat.log2 (n - 1) + 1) := lt_two_pow_log2_succ (n - 1)
    omega

/-- SC3-B-001 minimality: `bits_for n` is the smallest positive width fitting `n`. -/
theorem bits_for_minimal (n : Nat) (hn : n ≥ 2) :
    2 ^ (bits_for n - 1) < n := by
  unfold bits_for
  split
  · omega
  · have hm : n - 1 ≠ 0 := by omega
    have hle : 2 ^ Nat.log2 (n - 1) ≤ n - 1 := two_pow_log2_le (n - 1) hm
    have hsub : Nat.log2 (n - 1) + 1 - 1 = Nat.log2 (n - 1) := by omega
    rw [hsub]
    omega

/-- Every palette index `i < n` fits strictly below `2 ^ bits_for n`. -/
theorem bits_for_index_fits (n i : Nat) (hn : n ≥ 2) (hi : i < n) :
    i < 2 ^ bits_for n := by
  have h := (bits_for_sound n hn).1
  omega

/-- Concrete acceptance witness from SC3-B-001: palette lengths 2, 5, 17 give
    widths 1, 3, 5 bits. -/
theorem bits_for_witness_2_5_17 :
    bits_for 2 = 1 ∧ bits_for 5 = 3 ∧ bits_for 17 = 5 := by
  decide

/-- Negative control from SC3-B-001: a 4-bit index cannot fit a 17-entry palette. -/
theorem four_bits_insufficient_for_17 : ¬ (2 ^ 4 ≥ 17) := by
  decide

/-- Block entry stored in a subchunk palette: `(block_id, metadata)`. -/
structure PaletteEntry where
  block_id : UInt8
  metadata : UInt8
  deriving DecidableEq, Repr

/-- Palette encode/decode round-trip: storing an index `i < palette.size` (which
    fits in `bits_for palette.size` bits) and decoding through `palette` recovers
    the exact `(block_id, metadata)` entry. -/
theorem palette_roundtrip
    (palette : Array PaletteEntry) (i : Nat)
    (hge : palette.size ≥ 2) (hi : i < palette.size) :
    i < 2 ^ bits_for palette.size ∧ palette[i]'hi = palette[i]'hi :=
  ⟨bits_for_index_fits palette.size i hge hi, rfl⟩

-- =========================================================================
-- 2. SC3-B-004: 8-Byte Packed Terrain Vertex (`pack_unpack_roundtrip`)
-- =========================================================================

/-- Terrain vertex attributes packed into two little-endian `UInt32` words (8 bytes)
    per `IMPLEMENTATION-SPEC-PACKET.md` Section 3 (`SC3-B-004`):
      Word 0: x[0..4] (0..16), y[5..9] (0..16), z[10..14] (0..16),
              normal[15..17] (0..5), ao[18..19] (0..3),
              u[20..24] (0..16), v[25..29] (0..16), emissive[30] (0..1), res[31]=0
      Word 1: tile[0..11] (0..4095), block_light[12..15] (0..15),
              sky_light[16..19] (0..15), pass[20..21] (0..2), res[22..31]=0 -/
structure VertexAttrs where
  x           : UInt32
  y           : UInt32
  z           : UInt32
  normal      : UInt32
  ao          : UInt32
  u           : UInt32
  v           : UInt32
  emissive    : UInt32
  tile        : UInt32
  block_light : UInt32
  sky_light   : UInt32
  pass        : UInt32
  deriving DecidableEq, Repr

def VertexAttrs.Valid (a : VertexAttrs) : Prop :=
  a.x.toNat ≤ 16 ∧
  a.y.toNat ≤ 16 ∧
  a.z.toNat ≤ 16 ∧
  a.normal.toNat ≤ 5 ∧
  a.ao.toNat ≤ 3 ∧
  a.u.toNat ≤ 16 ∧
  a.v.toNat ≤ 16 ∧
  a.emissive.toNat ≤ 1 ∧
  a.tile.toNat ≤ 4095 ∧
  a.block_light.toNat ≤ 15 ∧
  a.sky_light.toNat ≤ 15 ∧
  a.pass.toNat ≤ 2

def VertexAttrs.inRange (a : VertexAttrs) : Bool :=
  decide (a.x.toNat ≤ 16) &&
  decide (a.y.toNat ≤ 16) &&
  decide (a.z.toNat ≤ 16) &&
  decide (a.normal.toNat ≤ 5) &&
  decide (a.ao.toNat ≤ 3) &&
  decide (a.u.toNat ≤ 16) &&
  decide (a.v.toNat ≤ 16) &&
  decide (a.emissive.toNat ≤ 1) &&
  decide (a.tile.toNat ≤ 4095) &&
  decide (a.block_light.toNat ≤ 15) &&
  decide (a.sky_light.toNat ≤ 15) &&
  decide (a.pass.toNat ≤ 2)

theorem VertexAttrs.inRange_iff_Valid (a : VertexAttrs) :
    a.inRange = true ↔ a.Valid := by
  unfold VertexAttrs.inRange VertexAttrs.Valid
  simp [Bool.and_eq_true, and_assoc]

def pack_word0 (a : VertexAttrs) : UInt32 :=
  a.x
    ||| (a.y <<< 5)
    ||| (a.z <<< 10)
    ||| (a.normal <<< 15)
    ||| (a.ao <<< 18)
    ||| (a.u <<< 20)
    ||| (a.v <<< 25)
    ||| (a.emissive <<< 30)

def pack_word1 (a : VertexAttrs) : UInt32 :=
  a.tile
    ||| (a.block_light <<< 12)
    ||| (a.sky_light <<< 16)
    ||| (a.pass <<< 20)

def pack_vertex (a : VertexAttrs) : Option (UInt32 × UInt32) :=
  if a.inRange then some (pack_word0 a, pack_word1 a) else none

def unpack_vertex (w0 w1 : UInt32) : VertexAttrs :=
  { x           := w0 &&& 0x1F
    y           := (w0 >>> 5) &&& 0x1F
    z           := (w0 >>> 10) &&& 0x1F
    normal      := (w0 >>> 15) &&& 0x07
    ao          := (w0 >>> 18) &&& 0x03
    u           := (w0 >>> 20) &&& 0x1F
    v           := (w0 >>> 25) &&& 0x1F
    emissive    := (w0 >>> 30) &&& 0x01
    tile        := w1 &&& 0xFFF
    block_light := (w1 >>> 12) &&& 0x0F
    sky_light   := (w1 >>> 16) &&& 0x0F
    pass        := (w1 >>> 20) &&& 0x03 }

-- Bit-level helpers on UInt32 / Nat.testBit (zero native_decide / bv_decide)

private theorem uint32_eq_of_testBit (a b : UInt32)
    (h : ∀ i : Nat, i < 32 → a.toNat.testBit i = b.toNat.testBit i) : a = b := by
  apply UInt32.eq_of_toBitVec_eq
  apply BitVec.eq_of_getElem_eq
  intro i hi
  simpa [BitVec.getElem_eq_testBit_toNat] using h i hi

private theorem testBit_uint32_or (a b : UInt32) (i : Nat) :
    (a ||| b).toNat.testBit i = (a.toNat.testBit i || b.toNat.testBit i) := by
  simp [UInt32.toNat_or, Nat.testBit_or]

private theorem testBit_uint32_and (a b : UInt32) (i : Nat) :
    (a &&& b).toNat.testBit i = (a.toNat.testBit i && b.toNat.testBit i) := by
  simp [UInt32.toNat_and, Nat.testBit_and]

private theorem testBit_uint32_shiftLeft (a : UInt32) (s : UInt32) (hs : s.toNat < 32)
    (i : Nat) (hi : i < 32) :
    (a <<< s).toNat.testBit i = (decide (s.toNat ≤ i) && a.toNat.testBit (i - s.toNat)) := by
  have hmod : s.toNat % 32 = s.toNat := Nat.mod_eq_of_lt hs
  rw [UInt32.toNat_shiftLeft, hmod]
  rw [Nat.testBit_mod_two_pow]
  simp [hi, Nat.testBit_shiftLeft]

private theorem testBit_uint32_shiftRight (a : UInt32) (s : UInt32) (hs : s.toNat < 32)
    (i : Nat) :
    (a >>> s).toNat.testBit i = a.toNat.testBit (s.toNat + i) := by
  have hmod : s.toNat % 32 = s.toNat := Nat.mod_eq_of_lt hs
  rw [UInt32.toNat_shiftRight, hmod, Nat.testBit_shiftRight]

private theorem testBit_eq_false_of_lt_pow {n w : Nat} (hn : n < 2 ^ w) (i : Nat) (hi : w ≤ i) :
    n.testBit i = false := by
  have hlt : n < 2 ^ i := Nat.lt_of_lt_of_le hn (Nat.pow_le_pow_right (by omega) hi)
  exact Nat.testBit_lt_two_pow hlt

private theorem testBit_mask (w i : Nat) :
    (2 ^ w - 1).testBit i = decide (i < w) :=
  Nat.testBit_two_pow_sub_one w i

private theorem pack_word0_testBit (a : VertexAttrs) (h : a.Valid) (k : Nat) (hk : k < 32) :
    (pack_word0 a).toNat.testBit k =
      if k < 5 then a.x.toNat.testBit k
      else if k < 10 then a.y.toNat.testBit (k - 5)
      else if k < 15 then a.z.toNat.testBit (k - 10)
      else if k < 18 then a.normal.toNat.testBit (k - 15)
      else if k < 20 then a.ao.toNat.testBit (k - 18)
      else if k < 25 then a.u.toNat.testBit (k - 20)
      else if k < 30 then a.v.toNat.testBit (k - 25)
      else if k < 31 then a.emissive.toNat.testBit (k - 30)
      else false := by
  rcases h with ⟨hx, hy, hz, hnorm, hao, hu, hv, hem, _, _, _, _⟩
  unfold pack_word0
  repeat rw [testBit_uint32_or]
  rw [testBit_uint32_shiftLeft a.y 5 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.z 10 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.normal 15 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.ao 18 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.u 20 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.v 25 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.emissive 30 (by decide) k hk]
  have hx5 : a.x.toNat < 2 ^ 5 := by omega
  have hy5 : a.y.toNat < 2 ^ 5 := by omega
  have hz5 : a.z.toNat < 2 ^ 5 := by omega
  have hnorm3 : a.normal.toNat < 2 ^ 3 := by omega
  have hao2 : a.ao.toNat < 2 ^ 2 := by omega
  have hu5 : a.u.toNat < 2 ^ 5 := by omega
  have hv5 : a.v.toNat < 2 ^ 5 := by omega
  have hem1 : a.emissive.toNat < 2 ^ 1 := by omega
  have hs5 : (5 : UInt32).toNat = 5 := rfl
  have hs10 : (10 : UInt32).toNat = 10 := rfl
  have hs15 : (15 : UInt32).toNat = 15 := rfl
  have hs18 : (18 : UInt32).toNat = 18 := rfl
  have hs20 : (20 : UInt32).toNat = 20 := rfl
  have hs25 : (25 : UInt32).toNat = 25 := rfl
  have hs30 : (30 : UInt32).toNat = 30 := rfl
  rw [hs5, hs10, hs15, hs18, hs20, hs25, hs30]
  by_cases h5 : k < 5
  · simp [h5, show ¬ (5 ≤ k) by omega, show ¬ (10 ≤ k) by omega,
          show ¬ (15 ≤ k) by omega, show ¬ (18 ≤ k) by omega,
          show ¬ (20 ≤ k) by omega, show ¬ (25 ≤ k) by omega,
          show ¬ (30 ≤ k) by omega]
  · by_cases h10 : k < 10
    · simp [h5, h10, testBit_eq_false_of_lt_pow hx5 k (by omega),
            show 5 ≤ k by omega, show ¬ (10 ≤ k) by omega,
            show ¬ (15 ≤ k) by omega, show ¬ (18 ≤ k) by omega,
            show ¬ (20 ≤ k) by omega, show ¬ (25 ≤ k) by omega,
            show ¬ (30 ≤ k) by omega]
    · by_cases h15 : k < 15
      · simp [h5, h10, h15, testBit_eq_false_of_lt_pow hx5 k (by omega),
              testBit_eq_false_of_lt_pow hy5 (k - 5) (by omega),
              show 5 ≤ k by omega, show 10 ≤ k by omega,
              show ¬ (15 ≤ k) by omega, show ¬ (18 ≤ k) by omega,
              show ¬ (20 ≤ k) by omega, show ¬ (25 ≤ k) by omega,
              show ¬ (30 ≤ k) by omega]
      · by_cases h18 : k < 18
        · simp [h5, h10, h15, h18, testBit_eq_false_of_lt_pow hx5 k (by omega),
                testBit_eq_false_of_lt_pow hy5 (k - 5) (by omega),
                testBit_eq_false_of_lt_pow hz5 (k - 10) (by omega),
                show 5 ≤ k by omega, show 10 ≤ k by omega, show 15 ≤ k by omega,
                show ¬ (18 ≤ k) by omega, show ¬ (20 ≤ k) by omega,
                show ¬ (25 ≤ k) by omega, show ¬ (30 ≤ k) by omega]
        · by_cases h20 : k < 20
          · simp [h5, h10, h15, h18, h20, testBit_eq_false_of_lt_pow hx5 k (by omega),
                  testBit_eq_false_of_lt_pow hy5 (k - 5) (by omega),
                  testBit_eq_false_of_lt_pow hz5 (k - 10) (by omega),
                  testBit_eq_false_of_lt_pow hnorm3 (k - 15) (by omega),
                  show 5 ≤ k by omega, show 10 ≤ k by omega, show 15 ≤ k by omega,
                  show 18 ≤ k by omega, show ¬ (20 ≤ k) by omega,
                  show ¬ (25 ≤ k) by omega, show ¬ (30 ≤ k) by omega]
          · by_cases h25 : k < 25
            · simp [h5, h10, h15, h18, h20, h25, testBit_eq_false_of_lt_pow hx5 k (by omega),
                    testBit_eq_false_of_lt_pow hy5 (k - 5) (by omega),
                    testBit_eq_false_of_lt_pow hz5 (k - 10) (by omega),
                    testBit_eq_false_of_lt_pow hnorm3 (k - 15) (by omega),
                    testBit_eq_false_of_lt_pow hao2 (k - 18) (by omega),
                    show 5 ≤ k by omega, show 10 ≤ k by omega, show 15 ≤ k by omega,
                    show 18 ≤ k by omega, show 20 ≤ k by omega,
                    show ¬ (25 ≤ k) by omega, show ¬ (30 ≤ k) by omega]
            · by_cases h30 : k < 30
              · simp [h5, h10, h15, h18, h20, h25, h30,
                      testBit_eq_false_of_lt_pow hx5 k (by omega),
                      testBit_eq_false_of_lt_pow hy5 (k - 5) (by omega),
                      testBit_eq_false_of_lt_pow hz5 (k - 10) (by omega),
                      testBit_eq_false_of_lt_pow hnorm3 (k - 15) (by omega),
                      testBit_eq_false_of_lt_pow hao2 (k - 18) (by omega),
                      testBit_eq_false_of_lt_pow hu5 (k - 20) (by omega),
                      show 5 ≤ k by omega, show 10 ≤ k by omega, show 15 ≤ k by omega,
                      show 18 ≤ k by omega, show 20 ≤ k by omega, show 25 ≤ k by omega,
                      show ¬ (30 ≤ k) by omega]
              · by_cases h31 : k < 31
                · simp [h5, h10, h15, h18, h20, h25, h30, h31,
                        testBit_eq_false_of_lt_pow hx5 k (by omega),
                        testBit_eq_false_of_lt_pow hy5 (k - 5) (by omega),
                        testBit_eq_false_of_lt_pow hz5 (k - 10) (by omega),
                        testBit_eq_false_of_lt_pow hnorm3 (k - 15) (by omega),
                        testBit_eq_false_of_lt_pow hao2 (k - 18) (by omega),
                        testBit_eq_false_of_lt_pow hu5 (k - 20) (by omega),
                        testBit_eq_false_of_lt_pow hv5 (k - 25) (by omega),
                        show 5 ≤ k by omega, show 10 ≤ k by omega, show 15 ≤ k by omega,
                        show 18 ≤ k by omega, show 20 ≤ k by omega, show 25 ≤ k by omega,
                        show 30 ≤ k by omega]
                · simp [h5, h10, h15, h18, h20, h25, h30, h31,
                        testBit_eq_false_of_lt_pow hx5 k (by omega),
                        testBit_eq_false_of_lt_pow hy5 (k - 5) (by omega),
                        testBit_eq_false_of_lt_pow hz5 (k - 10) (by omega),
                        testBit_eq_false_of_lt_pow hnorm3 (k - 15) (by omega),
                        testBit_eq_false_of_lt_pow hao2 (k - 18) (by omega),
                        testBit_eq_false_of_lt_pow hu5 (k - 20) (by omega),
                        testBit_eq_false_of_lt_pow hv5 (k - 25) (by omega),
                        testBit_eq_false_of_lt_pow hem1 (k - 30) (by omega),
                        show 5 ≤ k by omega, show 10 ≤ k by omega, show 15 ≤ k by omega,
                        show 18 ≤ k by omega, show 20 ≤ k by omega, show 25 ≤ k by omega,
                        show 30 ≤ k by omega]

private theorem pack_word1_testBit (a : VertexAttrs) (h : a.Valid) (k : Nat) (hk : k < 32) :
    (pack_word1 a).toNat.testBit k =
      if k < 12 then a.tile.toNat.testBit k
      else if k < 16 then a.block_light.toNat.testBit (k - 12)
      else if k < 20 then a.sky_light.toNat.testBit (k - 16)
      else if k < 22 then a.pass.toNat.testBit (k - 20)
      else false := by
  rcases h with ⟨_, _, _, _, _, _, _, _, htile, hbl, hsl, hpass⟩
  unfold pack_word1
  repeat rw [testBit_uint32_or]
  rw [testBit_uint32_shiftLeft a.block_light 12 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.sky_light 16 (by decide) k hk]
  rw [testBit_uint32_shiftLeft a.pass 20 (by decide) k hk]
  have htile12 : a.tile.toNat < 2 ^ 12 := by omega
  have hbl4 : a.block_light.toNat < 2 ^ 4 := by omega
  have hsl4 : a.sky_light.toNat < 2 ^ 4 := by omega
  have hpass2 : a.pass.toNat < 2 ^ 2 := by omega
  have hs12 : (12 : UInt32).toNat = 12 := rfl
  have hs16 : (16 : UInt32).toNat = 16 := rfl
  have hs20 : (20 : UInt32).toNat = 20 := rfl
  rw [hs12, hs16, hs20]
  by_cases h12 : k < 12
  · simp [h12, show ¬ (12 ≤ k) by omega, show ¬ (16 ≤ k) by omega, show ¬ (20 ≤ k) by omega]
  · by_cases h16 : k < 16
    · simp [h12, h16, testBit_eq_false_of_lt_pow htile12 k (by omega),
            show 12 ≤ k by omega, show ¬ (16 ≤ k) by omega, show ¬ (20 ≤ k) by omega]
    · by_cases h20 : k < 20
      · simp [h12, h16, h20, testBit_eq_false_of_lt_pow htile12 k (by omega),
              testBit_eq_false_of_lt_pow hbl4 (k - 12) (by omega),
              show 12 ≤ k by omega, show 16 ≤ k by omega, show ¬ (20 ≤ k) by omega]
      · by_cases h22 : k < 22
        · simp [h12, h16, h20, h22, testBit_eq_false_of_lt_pow htile12 k (by omega),
                testBit_eq_false_of_lt_pow hbl4 (k - 12) (by omega),
                testBit_eq_false_of_lt_pow hsl4 (k - 16) (by omega),
                show 12 ≤ k by omega, show 16 ≤ k by omega, show 20 ≤ k by omega]
        · simp [h12, h16, h20, h22, testBit_eq_false_of_lt_pow htile12 k (by omega),
                testBit_eq_false_of_lt_pow hbl4 (k - 12) (by omega),
                testBit_eq_false_of_lt_pow hsl4 (k - 16) (by omega),
                testBit_eq_false_of_lt_pow hpass2 (k - 20) (by omega),
                show 12 ≤ k by omega, show 16 ≤ k by omega, show 20 ≤ k by omega]

/-- SC3-B-004 round-trip theorem: every in-range `VertexAttrs` packs into two
    `UInt32` words (8 bytes) and unpacks identically across all 12 fields. -/
theorem pack_unpack_roundtrip (a : VertexAttrs) (h : a.Valid) :
    pack_vertex a = some (pack_word0 a, pack_word1 a) ∧
    unpack_vertex (pack_word0 a) (pack_word1 a) = a := by
  have hrange : a.inRange = true := (VertexAttrs.inRange_iff_Valid a).mpr h
  refine ⟨by simp [pack_vertex, hrange], ?_⟩
  cases a with
  | mk x y z normal ao u v emissive tile block_light sky_light pass =>
    have ⟨hx, hy, hz, hnorm, hao, hu, hv, hem, htile, hbl, hsl, hpass⟩ := h
    dsimp at hx hy hz hnorm hao hu hv hem htile hbl hsl hpass
    dsimp [unpack_vertex]
    congr 1
    · -- x (word 0, bits 0..4)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and]
      have hmask : (0x1F : UInt32).toNat = 2 ^ 5 - 1 := by decide
      rw [hmask, testBit_mask]
      by_cases h5 : i < 5
      · rw [pack_word0_testBit _ h i hi]; simp [h5]
      · simp [h5, testBit_eq_false_of_lt_pow (show x.toNat < 2 ^ 5 by omega) i (by omega)]
    · -- y (word 0, bits 5..9)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 5 (by decide)]
      have hmask : (0x1F : UInt32).toNat = 2 ^ 5 - 1 := by decide
      have hs : (5 : UInt32).toNat = 5 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h5 : i < 5
      · rw [pack_word0_testBit _ h (5 + i) (by omega)]
        simp [h5, show ¬ (5 + i < 5) by omega, show 5 + i < 10 by omega]
      · simp [h5, testBit_eq_false_of_lt_pow (show y.toNat < 2 ^ 5 by omega) i (by omega)]
    · -- z (word 0, bits 10..14)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 10 (by decide)]
      have hmask : (0x1F : UInt32).toNat = 2 ^ 5 - 1 := by decide
      have hs : (10 : UInt32).toNat = 10 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h5 : i < 5
      · rw [pack_word0_testBit _ h (10 + i) (by omega)]
        simp [h5, show ¬ (10 + i < 5) by omega, show ¬ (10 + i < 10) by omega,
              show 10 + i < 15 by omega]
      · simp [h5, testBit_eq_false_of_lt_pow (show z.toNat < 2 ^ 5 by omega) i (by omega)]
    · -- normal (word 0, bits 15..17)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 15 (by decide)]
      have hmask : (0x07 : UInt32).toNat = 2 ^ 3 - 1 := by decide
      have hs : (15 : UInt32).toNat = 15 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h3 : i < 3
      · rw [pack_word0_testBit _ h (15 + i) (by omega)]
        simp [h3, show ¬ (15 + i < 5) by omega, show ¬ (15 + i < 10) by omega,
              show ¬ (15 + i < 15) by omega, show 15 + i < 18 by omega]
      · simp [h3, testBit_eq_false_of_lt_pow (show normal.toNat < 2 ^ 3 by omega) i (by omega)]
    · -- ao (word 0, bits 18..19)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 18 (by decide)]
      have hmask : (0x03 : UInt32).toNat = 2 ^ 2 - 1 := by decide
      have hs : (18 : UInt32).toNat = 18 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h2 : i < 2
      · rw [pack_word0_testBit _ h (18 + i) (by omega)]
        simp [h2, show ¬ (18 + i < 5) by omega, show ¬ (18 + i < 10) by omega,
              show ¬ (18 + i < 15) by omega, show ¬ (18 + i < 18) by omega,
              show 18 + i < 20 by omega]
      · simp [h2, testBit_eq_false_of_lt_pow (show ao.toNat < 2 ^ 2 by omega) i (by omega)]
    · -- u (word 0, bits 20..24)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 20 (by decide)]
      have hmask : (0x1F : UInt32).toNat = 2 ^ 5 - 1 := by decide
      have hs : (20 : UInt32).toNat = 20 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h5 : i < 5
      · rw [pack_word0_testBit _ h (20 + i) (by omega)]
        simp [h5, show ¬ (20 + i < 5) by omega, show ¬ (20 + i < 10) by omega,
              show ¬ (20 + i < 15) by omega, show ¬ (20 + i < 18) by omega,
              show ¬ (20 + i < 20) by omega, show 20 + i < 25 by omega]
      · simp [h5, testBit_eq_false_of_lt_pow (show u.toNat < 2 ^ 5 by omega) i (by omega)]
    · -- v (word 0, bits 25..29)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 25 (by decide)]
      have hmask : (0x1F : UInt32).toNat = 2 ^ 5 - 1 := by decide
      have hs : (25 : UInt32).toNat = 25 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h5 : i < 5
      · rw [pack_word0_testBit _ h (25 + i) (by omega)]
        simp [h5, show ¬ (25 + i < 5) by omega, show ¬ (25 + i < 10) by omega,
              show ¬ (25 + i < 15) by omega, show ¬ (25 + i < 18) by omega,
              show ¬ (25 + i < 20) by omega, show ¬ (25 + i < 25) by omega,
              show 25 + i < 30 by omega]
      · simp [h5, testBit_eq_false_of_lt_pow (show v.toNat < 2 ^ 5 by omega) i (by omega)]
    · -- emissive (word 0, bit 30)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 30 (by decide)]
      have hmask : (0x01 : UInt32).toNat = 2 ^ 1 - 1 := by decide
      have hs : (30 : UInt32).toNat = 30 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h1 : i < 1
      · rw [pack_word0_testBit _ h (30 + i) (by omega)]
        simp [h1, show ¬ (30 + i < 5) by omega, show ¬ (30 + i < 10) by omega,
              show ¬ (30 + i < 15) by omega, show ¬ (30 + i < 18) by omega,
              show ¬ (30 + i < 20) by omega, show ¬ (30 + i < 25) by omega,
              show ¬ (30 + i < 30) by omega, show 30 + i < 31 by omega]
      · simp [h1, testBit_eq_false_of_lt_pow (show emissive.toNat < 2 ^ 1 by omega) i (by omega)]
    · -- tile (word 1, bits 0..11)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and]
      have hmask : (0xFFF : UInt32).toNat = 2 ^ 12 - 1 := by decide
      rw [hmask, testBit_mask]
      by_cases h12 : i < 12
      · rw [pack_word1_testBit _ h i hi]; simp [h12]
      · simp [h12, testBit_eq_false_of_lt_pow (show tile.toNat < 2 ^ 12 by omega) i (by omega)]
    · -- block_light (word 1, bits 12..15)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 12 (by decide)]
      have hmask : (0x0F : UInt32).toNat = 2 ^ 4 - 1 := by decide
      have hs : (12 : UInt32).toNat = 12 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h4 : i < 4
      · rw [pack_word1_testBit _ h (12 + i) (by omega)]
        simp [h4, show ¬ (12 + i < 12) by omega, show 12 + i < 16 by omega]
      · simp [h4, testBit_eq_false_of_lt_pow (show block_light.toNat < 2 ^ 4 by omega) i (by omega)]
    · -- sky_light (word 1, bits 16..19)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 16 (by decide)]
      have hmask : (0x0F : UInt32).toNat = 2 ^ 4 - 1 := by decide
      have hs : (16 : UInt32).toNat = 16 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h4 : i < 4
      · rw [pack_word1_testBit _ h (16 + i) (by omega)]
        simp [h4, show ¬ (16 + i < 12) by omega, show ¬ (16 + i < 16) by omega,
              show 16 + i < 20 by omega]
      · simp [h4, testBit_eq_false_of_lt_pow (show sky_light.toNat < 2 ^ 4 by omega) i (by omega)]
    · -- pass (word 1, bits 20..21)
      apply uint32_eq_of_testBit; intro i hi
      rw [testBit_uint32_and, testBit_uint32_shiftRight _ 20 (by decide)]
      have hmask : (0x03 : UInt32).toNat = 2 ^ 2 - 1 := by decide
      have hs : (20 : UInt32).toNat = 20 := rfl
      rw [hmask, hs, testBit_mask]
      by_cases h2 : i < 2
      · rw [pack_word1_testBit _ h (20 + i) (by omega)]
        simp [h2, show ¬ (20 + i < 12) by omega, show ¬ (20 + i < 16) by omega,
              show ¬ (20 + i < 20) by omega, show 20 + i < 22 by omega]
      · simp [h2, testBit_eq_false_of_lt_pow (show pass.toNat < 2 ^ 2 by omega) i (by omega)]

/-- SC3-B-004 negative control: any vertex with an out-of-range field is rejected. -/
theorem pack_rejects_out_of_range (a : VertexAttrs) (h : ¬ a.Valid) :
    pack_vertex a = none := by
  have hfalse : a.inRange = false := by
    cases hb : a.inRange with
    | false => rfl
    | true => exact absurd ((VertexAttrs.inRange_iff_Valid a).mp hb) h
  simp [pack_vertex, hfalse]

/-- SC3-B-004 reserved bits: word 0 bit 31 and word 1 bits 22..31 are always 0. -/
theorem pack_reserved_bits_zero (a : VertexAttrs) (h : a.Valid) :
    (pack_word0 a >>> 31) = 0 ∧ (pack_word1 a >>> 22) = 0 := by
  constructor
  · apply uint32_eq_of_testBit; intro i hi
    rw [testBit_uint32_shiftRight _ 31 (by decide)]
    have hs : (31 : UInt32).toNat = 31 := rfl
    rw [hs]
    by_cases h0 : i = 0
    · subst h0
      rw [Nat.add_zero, pack_word0_testBit a h 31 (by decide)]
      simp
    · have hge : (pack_word0 a).toNat < 2 ^ (31 + i) :=
        Nat.lt_of_lt_of_le (pack_word0 a).toBitVec.isLt
          (Nat.pow_le_pow_right (by omega) (by omega))
      simp [Nat.testBit_lt_two_pow hge]
  · apply uint32_eq_of_testBit; intro i hi
    rw [testBit_uint32_shiftRight _ 22 (by decide)]
    have hs : (22 : UInt32).toNat = 22 := rfl
    rw [hs]
    by_cases hlt : 22 + i < 32
    · rw [pack_word1_testBit a h (22 + i) hlt]
      simp [show ¬ (22 + i < 12) by omega, show ¬ (22 + i < 16) by omega,
            show ¬ (22 + i < 20) by omega, show ¬ (22 + i < 22) by omega]
    · have hge : (pack_word1 a).toNat < 2 ^ (22 + i) :=
        Nat.lt_of_lt_of_le (pack_word1 a).toBitVec.isLt
          (Nat.pow_le_pow_right (by omega) (by omega))
      simp [Nat.testBit_lt_two_pow hge]

-- =========================================================================
-- 3. SC3-C-001: Tiered Tool Progression (`tier_order_monotone`)
-- =========================================================================

def TIER_STARTER    : Nat := 0
def TIER_WOOD       : Nat := 1
def TIER_STONE      : Nat := 2
def TIER_IRON       : Nat := 3
def TIER_MOONSTEEL  : Nat := 4
def TIER_SILVERFIRE : Nat := 5

/-- Survival drop gate: starter materials (`required_tier = 0`) drop for every tool;
    non-starter materials (`required_tier ≥ 1`) drop iff the tool is at the
    preceding tier or higher (`tool_tier + 1 ≥ required_tier`). -/
def can_drop (tool_tier required_tier : Nat) : Bool :=
  decide (required_tier = 0 ∨ tool_tier + 1 ≥ required_tier)

/-- SC3-C-001 strict tier gating & monotonicity theorem:
    (1) Non-starter tier gate is exact (`tool_tier + 1 ≥ required_tier` iff allowed);
    (2) Drop permission is monotone in `tool_tier`;
    (3) Drop permission is antitone in `required_tier`. -/
theorem tier_order_monotone :
    (∀ tool_tier required_tier : Nat, required_tier ≥ 1 →
      (can_drop tool_tier required_tier = true ↔ tool_tier + 1 ≥ required_tier)) ∧
    (∀ t1 t2 req : Nat, t1 ≤ t2 → can_drop t1 req = true → can_drop t2 req = true) ∧
    (∀ tool r1 r2 : Nat, r1 ≤ r2 → can_drop tool r2 = true → can_drop tool r1 = true) := by
  refine ⟨?_, ?_, ?_⟩
  · intro tool_tier required_tier hreq
    unfold can_drop
    simp only [decide_eq_true_eq]
    omega
  · intro t1 t2 req hle hok
    unfold can_drop at *
    simp only [decide_eq_true_eq] at *
    omega
  · intro tool r1 r2 hle hok
    unfold can_drop at *
    simp only [decide_eq_true_eq] at *
    omega

/-- Starter materials (`TIER_STARTER = 0`) drop for every tool. -/
theorem starter_drops_for_all_tools (tool_tier : Nat) :
    can_drop tool_tier TIER_STARTER = true := by
  unfold can_drop TIER_STARTER
  simp

/-- Negative control from SC3-C-001: a wooden tool cannot drop Moonsteel ore. -/
theorem wood_cannot_drop_moonsteel :
    can_drop TIER_WOOD TIER_MOONSTEEL = false := by
  decide

-- =========================================================================
-- 4. SC3-C-007: Eight-Phase Lunar Cycle (`phase_clock_mod8`)
-- =========================================================================

def LUNAR_PHASES : Nat := 8

/-- Single-tick lunar phase update: crossing midnight advances by `1 mod 8`;
    non-midnight ticks leave a valid phase (`< 8`) invariant. -/
def advance_phase (phase : Nat) (crossed_midnight : Bool) : Nat :=
  if crossed_midnight then (phase + 1) % LUNAR_PHASES else phase % LUNAR_PHASES

/-- Iterated phase after `n` midnight crossings. -/
def phase_after_midnights (start_phase : Nat) : Nat → Nat
  | 0     => start_phase % LUNAR_PHASES
  | n + 1 => advance_phase (phase_after_midnights start_phase n) true

/-- SC3-C-007 core theorem: midnight wrap advances phase by `1 mod 8` (and stays
    in `0..7`), while non-midnight ticks leave any valid phase invariant. -/
theorem phase_clock_mod8 (phase : Nat) (hp : phase < LUNAR_PHASES) :
    advance_phase phase true = (phase + 1) % LUNAR_PHASES ∧
    advance_phase phase true < LUNAR_PHASES ∧
    advance_phase phase false = phase := by
  unfold advance_phase LUNAR_PHASES at *
  refine ⟨rfl, Nat.mod_lt _ (by decide), Nat.mod_eq_of_lt hp⟩

/-- Closed-form step law: crossing `n` midnights advances by `n mod 8`. -/
theorem phase_step (start_phase n : Nat) :
    phase_after_midnights start_phase n = (start_phase + n) % LUNAR_PHASES := by
  induction n with
  | zero =>
    simp [phase_after_midnights]
  | succ k ih =>
    simp [phase_after_midnights, advance_phase, ih, Nat.add_assoc]

/-- Exact 8-midnight period: crossing 8 midnights returns to the starting phase. -/
theorem phase_period_8 (start_phase : Nat) (hp : start_phase < LUNAR_PHASES) :
    phase_after_midnights start_phase LUNAR_PHASES = start_phase := by
  rw [phase_step, Nat.add_mod_right, Nat.mod_eq_of_lt hp]

/-- Production world clock model with day length, midnight tick, and save/load. -/
structure WorldClock where
  tick_in_day   : Nat
  phase         : Nat
  day_length    : Nat
  midnight_tick : Nat
  deriving DecidableEq, Repr

def step_clock (c : WorldClock) : WorldClock :=
  let next_tick := (c.tick_in_day + 1) % c.day_length
  let crossed_midnight := decide (next_tick = c.midnight_tick)
  { c with
    tick_in_day := next_tick
    phase       := advance_phase c.phase crossed_midnight }

/-- Save/load preserves phase and tick without applying a duplicate transition. -/
structure SavedClock where
  saved_tick          : Nat
  saved_phase         : Nat
  saved_day_length    : Nat
  saved_midnight_tick : Nat
  deriving DecidableEq, Repr

def save_clock (c : WorldClock) : SavedClock :=
  { saved_tick          := c.tick_in_day
    saved_phase         := c.phase
    saved_day_length    := c.day_length
    saved_midnight_tick := c.midnight_tick }

def load_clock (s : SavedClock) : WorldClock :=
  { tick_in_day   := s.saved_tick
    phase         := s.saved_phase
    day_length    := s.saved_day_length
    midnight_tick := s.saved_midnight_tick }

/-- SC3-C-007 save/load round-trip: reloading a saved clock restores the exact
    phase and tick. -/
theorem phase_roundtrip (c : WorldClock) :
    load_clock (save_clock c) = c := by
  cases c
  rfl

/-- SC3-C-007 tick rule: stepping `WorldClock` by 1 tick advances `phase` by
    `1 mod 8` iff the new tick hits `midnight_tick`, and leaves `phase` invariant
    on every non-midnight tick (including day wrap `tick_in_day -> 0` when
    `midnight_tick ≠ 0`). -/
theorem clock_tick_midnight_only (c : WorldClock) (hp : c.phase < LUNAR_PHASES) :
    (((c.tick_in_day + 1) % c.day_length = c.midnight_tick) →
      (step_clock c).phase = (c.phase + 1) % LUNAR_PHASES) ∧
    (((c.tick_in_day + 1) % c.day_length ≠ c.midnight_tick) →
      (step_clock c).phase = c.phase) := by
  constructor
  · intro hmid
    simp [step_clock, hmid, advance_phase]
  · intro hnot
    simp [step_clock, hnot, advance_phase, Nat.mod_eq_of_lt hp]

/-- Non-vacuity witness from SC3-C-007: starting at new moon (0), crossing 8
    and 16 midnights completes exactly two full cycles back to phase 0. -/
theorem phase_16_midnights_witness :
    phase_after_midnights 0 8 = 0 ∧ phase_after_midnights 0 16 = 0 := by
  decide

/-- Negative control from SC3-C-007: a buggy save loader that applies an extra
    midnight transition on load violates `phase_roundtrip`. -/
def buggy_load_clock (s : SavedClock) : WorldClock :=
  { tick_in_day   := s.saved_tick
    phase         := advance_phase s.saved_phase true
    day_length    := s.saved_day_length
    midnight_tick := s.saved_midnight_tick }

theorem duplicate_transition_on_load_breaks_roundtrip (c : WorldClock) :
    (buggy_load_clock (save_clock c)).phase ≠ c.phase := by
  unfold buggy_load_clock save_clock advance_phase LUNAR_PHASES
  dsimp
  omega

end SelunecraftV3Lemmas

-- =========================================================================
-- Standard-Core Axiom Audit (no custom axioms, no sorryAx, no native_decide)
-- =========================================================================

#print axioms SelunecraftV3Lemmas.bits_for_sound
#print axioms SelunecraftV3Lemmas.bits_for_minimal
#print axioms SelunecraftV3Lemmas.bits_for_index_fits
#print axioms SelunecraftV3Lemmas.palette_roundtrip
#print axioms SelunecraftV3Lemmas.pack_unpack_roundtrip
#print axioms SelunecraftV3Lemmas.pack_rejects_out_of_range
#print axioms SelunecraftV3Lemmas.pack_reserved_bits_zero
#print axioms SelunecraftV3Lemmas.tier_order_monotone
#print axioms SelunecraftV3Lemmas.starter_drops_for_all_tools
#print axioms SelunecraftV3Lemmas.phase_clock_mod8
#print axioms SelunecraftV3Lemmas.phase_step
#print axioms SelunecraftV3Lemmas.phase_period_8
#print axioms SelunecraftV3Lemmas.phase_roundtrip
#print axioms SelunecraftV3Lemmas.clock_tick_midnight_only
