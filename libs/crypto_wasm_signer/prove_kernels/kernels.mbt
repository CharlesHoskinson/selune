///|
/// Dual-prelude `moon prove` verified bounds kernels for `libs/crypto_wasm_signer/`
/// (`hoskinson/agentic_crypto_wasm_prove_kernels@0.3.1`).
///
/// Directly imported by the production linear-memory Wasm signing core
/// (zero mirror files): 13 bounds/layout/lifecycle/sampling guards are invoked
/// directly at runtime, and 3 scale-invariant 64-bit arithmetic model kernels
/// (`widened_scalar_range_bounds_u64`, `widened_384_top_carry_zero`,
/// `zero_share_from_one_based_u64`) provide companion bounded-integer proofs
/// alongside the full-width Lean 4 `WasmSigningAlgebra` theorems. Every proved
/// function is bitwise-free, division-free, and modulo-free so every
/// verification condition discharges under BOTH the default `prelude_proof`
/// AND exact finite-width `prelude_proof_machine_int` with ZERO
/// `proof_axiomatized` assumptions.

// ============================================================================
// Linear-Memory ABI Constants (ABI-CONTRACT.md §2, selune-wasm-signer-abi-v1)
// ============================================================================

///|
pub const ABI_NULL_GUARD_END : Int = 4096

///|
pub const ABI_SECRET_BASE : Int = 4096

///|
pub const ABI_SECRET_LEN : Int = 8192

///|
pub const ABI_SECRET_KEY_PTR : Int = 4096

///|
pub const ABI_SECRET_KEY_LEN : Int = 32

///|
pub const ABI_ENTROPY_PTR : Int = 4128

///|
pub const ABI_ENTROPY_LEN : Int = 256

///|
pub const ABI_SENTINEL_PTR : Int = 4608

///|
pub const ABI_SENTINEL_LEN : Int = 64

///|
pub const ABI_PUB_BASE : Int = 12288

///|
pub const ABI_PUB_LEN : Int = 4096

///|
pub const ABI_PUBKEY_IN_PTR : Int = 12288

///|
pub const ABI_PUBKEY_IN_MAX : Int = 65

///|
pub const ABI_DIGEST_IN_PTR : Int = 12416

///|
pub const ABI_DIGEST_IN_LEN : Int = 32

///|
pub const ABI_RAW_SIG_IN_PTR : Int = 12544

///|
pub const ABI_RAW_SIG_IN_LEN : Int = 64

///|
pub const ABI_SIG_OUT_PTR : Int = 12672

///|
pub const ABI_SIG_OUT_MAX : Int = 128

///|
pub const ABI_PUBKEY_OUT_PTR : Int = 12800

///|
pub const ABI_PUBKEY_OUT_MAX : Int = 65

///|
pub const ABI_TRANSCRIPT_PTR : Int = 16384

///|
pub const ABI_TRANSCRIPT_MAX : Int = 1048576

///|
pub const ABI_HEAP_START : Int = 1310720

///|
pub const ABI_MEMORY_BYTES : Int = 4194304

///|
pub const WIDENED_SCALAR_BITS : Int = 384

///|
pub const WIDENED_SCALAR_LIMBS : Int = 12

///|
pub const R1_LIMBS_32 : Int = 4

///|
pub const ORDER_LIMBS_32 : Int = 8

///|
pub const ENTROPY_FALLBACK_OFFSET : Int = 176

///|
pub const ENTROPY_FALLBACK_LEN : Int = 80

///|
pub const STATE_IDLE : Int = 0

///|
pub const STATE_BEGUN : Int = 1

///|
pub const STATE_SIGNED_VERIFIED : Int = 2

///|
pub const STATE_CLEARED : Int = 3

///|
pub const STATE_FAILED : Int = 4

///|
pub const ERR_CODE_SINGLE_ATTEMPT_VIOLATION : Int = -10

///|
pub const ERR_CODE_INVALID_STATE : Int = -11

// ============================================================================
// 1. Widened 384-Bit Scalar Limb Carry & Range Bounds (WASM-SIGN-015)
// ============================================================================

///|
/// 32-bit limb multiply-accumulate with carry fits in `UInt64` without overflow:
/// `a * b + acc + carry <= (2^32 - 1)^2 + 2*(2^32 - 1) = 2^64 - 1`.
pub fn widened_mac32_in_u64(
  a : UInt64,
  b : UInt64,
  acc : UInt64,
  carry : UInt64,
) -> UInt64 where {
  proof_require: 0UL <= a &&
    a <= 4294967295UL &&
    0UL <= b &&
    b <= 4294967295UL &&
    0UL <= acc &&
    acc <= 4294967295UL &&
    0UL <= carry &&
    carry <= 4294967295UL,
  proof_ensure: res => res == a * b + acc + carry &&
    0UL <= res &&
    res <= 18446744073709551615UL,
} {
  a * b + acc + carry
}

///|
/// 32-bit limb addition with 1-bit carry fits strictly within `2^33 - 1`,
/// guaranteeing the propagated carry-out is in `{0, 1}`.
pub fn widened_add32_carry_in_u64(
  a : UInt64,
  b : UInt64,
  carry : UInt64,
) -> UInt64 where {
  proof_require: 0UL <= a &&
    a <= 4294967295UL &&
    0UL <= b &&
    b <= 4294967295UL &&
    0UL <= carry &&
    carry <= 1UL,
  proof_ensure: res => res == a + b + carry &&
    0UL <= res &&
    res <= 8589934591UL,
} {
  a + b + carry
}

///|
/// Schoolbook product index guard for `r1 (4x32-bit) * n (8x32-bit)` into a
/// 12-limb (`384`-bit) buffer: every write `i + j` and carry write `i + j + 1`
/// lies strictly within `[0, 11]`.
pub fn widened_384_schoolbook_index_ok(
  r1_limb_idx : Int,
  n_limb_idx : Int,
) -> Bool where {
  proof_ensure: ok => if r1_limb_idx < 0 ||
    r1_limb_idx >= 4 ||
    n_limb_idx < 0 ||
    n_limb_idx >= 8 {
    !ok
  } else {
    ok &&
    0 <= r1_limb_idx + n_limb_idx &&
    r1_limb_idx + n_limb_idx <= 10 &&
    r1_limb_idx + n_limb_idx + 1 < 12
  },
} {
  r1_limb_idx >= 0 && r1_limb_idx < 4 && n_limb_idx >= 0 && n_limb_idx < 8
}

///|
/// Fixed 384-bit MSB-to-LSB scalar multiplication schedule step guard:
/// admits all bits `0 <= bit < 384` (explicitly pinning both endpoints `0` and
/// `383` and rejecting 256-bit truncation at `383`), returning `(admitted, bit - 1)`.
pub fn widened_384_bit_schedule_step(bit : Int) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (ok, next_bit) =>
      (if bit < 0 || bit >= 384 {
        !ok && next_bit == bit
      } else {
        ok &&
        0 <= bit &&
        bit < 384 &&
        next_bit == bit - 1 &&
        next_bit >= -1 &&
        next_bit < bit
      }) &&
      (if bit == 383 || bit == 256 || bit == 0 { ok } else { true }) &&
      (if bit == -1 || bit == 384 { !ok } else { true })
  },
} {
  if bit < 0 || bit >= 384 {
    (false, bit)
  } else {
    (true, bit - 1)
  }
}

///|
/// Exact abstract widened-scalar range bound proof (`WASM-SIGN-015`):
/// for `1 <= k < n` and `1 <= r1 <= r1_max` with `r1_max * n` bounded in `UInt64`,
/// proves `n + 1 <= k + r1 * n <= (r1_max + 1) * n - 1` and `k + r1 * n < (r1_max + 1) * n`.
/// (Scale-invariant algebra matching `n + 1 <= k + r1 * n <= 2^128 * n - 1 < 2^384`.)
pub fn widened_scalar_range_bounds_u64(
  k : UInt64,
  r1 : UInt64,
  n : UInt64,
  r1_max : UInt64,
) -> UInt64 where {
  proof_require: 2UL <= n &&
    n <= 4294967295UL &&
    1UL <= k &&
    k < n &&
    1UL <= r1_max &&
    r1_max <= 4294967294UL &&
    1UL <= r1 &&
    r1 <= r1_max,
  proof_ensure: expanded => expanded == k + r1 * n &&
    n + 1UL <= expanded &&
    expanded <= (r1_max + 1UL) * n - 1UL &&
    expanded < (r1_max + 1UL) * n,
} {
  k + r1 * n
}

///|
/// Top-limb 384-bit non-overflow witness for `K = k + r1 * n`:
/// `n_top <= 2^32 - 1` and `r1_top <= 2^32 - 1` with `k < n < 2^256` ensures
/// `k + r1 * n <= (n - 1) + (2^128 - 1) * n = 2^128 * n - 1 < 2^384`,
/// modeled via the top-32-bit-radix ceiling `(r1_max_word + 1) * n_word <= 2^64 - 1`
/// when `n_word <= 2^32 - 1` and `r1_max_word = 2^32 - 1`.
pub fn widened_384_top_carry_zero(
  n_hi32 : UInt64,
  r1_hi32 : UInt64,
  carry_in : UInt64,
) -> UInt64 where {
  proof_require: 0UL <= n_hi32 &&
    n_hi32 <= 4294967295UL &&
    0UL <= r1_hi32 &&
    r1_hi32 <= 4294967295UL &&
    0UL <= carry_in &&
    carry_in <= 4294967295UL,
  proof_ensure: top => top == r1_hi32 * n_hi32 + carry_in &&
    top <= 18446744069414584320UL &&
    top < 18446744073709551615UL,
} {
  r1_hi32 * n_hi32 + carry_in
}

// ============================================================================
// 2. Linear-Memory ABI Checked Offset & Disjointness Bounds
// ============================================================================

///|
/// Static linear-memory ABI layout proof (`ABI-CONTRACT.md` §2):
/// verifies that null guard (`0..4096`), secret arena (`4096..12288`),
/// all secret sub-slots (`SECRET_KEY`, `ENTROPY`, `SENTINEL`), public metadata/output
/// arena (`12288..16384`), all public sub-slots (`PUBKEY_IN`, `DIGEST_IN`, `RAW_SIG_IN`,
/// `SIG_OUT`, `PUBKEY_OUT`), and the 1 MiB transcript buffer (`16384..1064960`) are
/// pairwise disjoint and strictly below `HEAP_START = 1310720 < 4194304 = WASM_MEMORY_BYTES`.
pub fn abi_layout_disjoint_and_bounded() -> Bool where {
  proof_ensure: ok => ok &&
    ABI_NULL_GUARD_END == 4096 &&
    ABI_SECRET_BASE >= ABI_NULL_GUARD_END &&
    ABI_SECRET_KEY_PTR >= ABI_SECRET_BASE &&
    ABI_SECRET_KEY_PTR + ABI_SECRET_KEY_LEN <= ABI_ENTROPY_PTR &&
    ABI_ENTROPY_PTR + ABI_ENTROPY_LEN <= ABI_SENTINEL_PTR &&
    ABI_SENTINEL_PTR + ABI_SENTINEL_LEN <= ABI_SECRET_BASE + ABI_SECRET_LEN &&
    ABI_SECRET_BASE + ABI_SECRET_LEN <= ABI_PUB_BASE &&
    ABI_PUBKEY_IN_PTR >= ABI_PUB_BASE &&
    ABI_PUBKEY_IN_PTR + ABI_PUBKEY_IN_MAX <= ABI_DIGEST_IN_PTR &&
    ABI_DIGEST_IN_PTR + ABI_DIGEST_IN_LEN <= ABI_RAW_SIG_IN_PTR &&
    ABI_RAW_SIG_IN_PTR + ABI_RAW_SIG_IN_LEN <= ABI_SIG_OUT_PTR &&
    ABI_SIG_OUT_PTR + ABI_SIG_OUT_MAX <= ABI_PUBKEY_OUT_PTR &&
    ABI_PUBKEY_OUT_PTR + ABI_PUBKEY_OUT_MAX <= ABI_PUB_BASE + ABI_PUB_LEN &&
    ABI_PUB_BASE + ABI_PUB_LEN <= ABI_TRANSCRIPT_PTR &&
    ABI_TRANSCRIPT_PTR + ABI_TRANSCRIPT_MAX <= ABI_HEAP_START &&
    ABI_HEAP_START < ABI_MEMORY_BYTES,
} {
  true
}

///|
/// Overflow-safe checked slice validator within a declared ABI region below `HEAP_START`.
/// Uses subtract-before-add so `base + offset + len` cannot overflow signed 32-bit `Int`.
pub fn abi_region_slice_ok(
  offset : Int,
  len : Int,
  region_base : Int,
  region_cap : Int,
) -> Bool where {
  proof_ensure: ok => if region_base < 4096 ||
    region_cap < 0 ||
    region_base > 1310720 ||
    region_cap > 1310720 - region_base ||
    offset < 0 ||
    len < 0 ||
    len > region_cap ||
    offset > region_cap - len {
    !ok
  } else {
    ok &&
    4096 <= region_base + offset &&
    region_base + offset + len <= region_base + region_cap &&
    region_base + region_cap <= 1310720
  },
} {
  if region_base < 4096 ||
    region_cap < 0 ||
    region_base > 1310720 ||
    region_cap > 1310720 - region_base ||
    offset < 0 ||
    len < 0 ||
    len > region_cap ||
    offset > region_cap - len {
    false
  } else {
    true
  }
}

///|
/// Checked 1 MiB transcript input length validator (`TRANSCRIPT_PTR = 16384`, cap `1048576`).
pub fn abi_transcript_len_ok(input_len : Int) -> Bool where {
  proof_ensure: ok => if input_len < 0 || input_len > 1048576 {
    !ok
  } else {
    ok &&
    0 <= input_len &&
    input_len <= 1048576 &&
    16384 + input_len <= 1064960 &&
    1064960 < 1310720
  },
} {
  input_len >= 0 && input_len <= 1048576
}

///|
/// Verifies the declared in-module `memory.fill` wipe range `[4096, 12288)` covers
/// every secret slot (`SECRET_KEY`, `ENTROPY`, `SENTINEL`) and stops strictly before
/// the public metadata/output arena (`12288`) and MoonBit linear heap (`1310720`).
pub fn abi_secret_wipe_range_ok(base : Int, len : Int) -> Bool where {
  proof_ensure: ok => if base != 4096 || len != 8192 {
    !ok
  } else {
    ok &&
    base == 4096 &&
    base + len == 12288 &&
    base <= ABI_SECRET_KEY_PTR &&
    ABI_SECRET_KEY_PTR + ABI_SECRET_KEY_LEN <= base + len &&
    base <= ABI_ENTROPY_PTR &&
    ABI_ENTROPY_PTR + ABI_ENTROPY_LEN <= base + len &&
    base <= ABI_SENTINEL_PTR &&
    ABI_SENTINEL_PTR + ABI_SENTINEL_LEN <= base + len &&
    base + len <= ABI_PUB_BASE &&
    base + len < ABI_HEAP_START
  },
} {
  base == 4096 && len == 8192
}

// ============================================================================
// 3. Bounded Rejection-Sampling & Share Range Guarantees (WASM-SIGN-016, 017, 050)
// ============================================================================

///|
/// Overflow-safe bounded draw step from the 256-byte entropy pool (or 80-byte fallback pool).
/// Guarantees strict monotonic cursor advancement (`next_cursor > cursor`) and exact slice
/// containment `[cursor, next_cursor) <= pool_len`, guaranteeing loop termination.
pub fn rejection_pool_draw_step(
  cursor : Int,
  draw_len : Int,
  pool_len : Int,
) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (ok, next_cursor) =>
      if cursor < 0 ||
        draw_len <= 0 ||
        pool_len < 0 ||
        pool_len > 256 ||
        draw_len > pool_len ||
        cursor > pool_len - draw_len {
        !ok && next_cursor == cursor
      } else {
        ok &&
        next_cursor == cursor + draw_len &&
        next_cursor > cursor &&
        next_cursor <= pool_len &&
        0 <= cursor
      }
  },
} {
  if cursor < 0 ||
    draw_len <= 0 ||
    pool_len < 0 ||
    pool_len > 256 ||
    draw_len > pool_len ||
    cursor > pool_len - draw_len {
    (false, cursor)
  } else {
    (true, cursor + draw_len)
  }
}

///|
/// Bounded rejection-sampling admission for `r1 in [1, 2^128 - 1]` represented as two 64-bit words:
/// accepts iff at least one half is nonzero, rejecting `r1 == 0`.
pub fn r1_candidate_admitted(r1_lo : UInt64, r1_hi : UInt64) -> Bool where {
  proof_ensure: ok => if r1_lo == 0UL && r1_hi == 0UL {
    !ok
  } else {
    ok && (r1_lo != 0UL || r1_hi != 0UL)
  },
} {
  r1_lo != 0UL || r1_hi != 0UL
}

///|
/// Bounded rejection-sampling admission for nonzero field masks (`lambda in F_p*`, `b in F_n*`):
/// accepts iff candidate is strictly nonzero AND strictly less than the modulus.
pub fn nonzero_mask_candidate_admitted(
  is_zero : Bool,
  is_lt_modulus : Bool,
) -> Bool where {
  proof_ensure: ok => (if is_zero || !is_lt_modulus { !ok } else { ok }) &&
    (if is_zero { !ok } else { true }) &&
    (if !is_lt_modulus { !ok } else { true }),
} {
  !is_zero && is_lt_modulus
}

///|
/// Uniform `d0 in F_n` (including `d0 == 0`) from 1-based rejection sampling (`design.md` §4):
/// accepts `1 <= cand <= modulus` and returns `cand - 1 in [0, modulus - 1]`.
/// Explicitly pins `cand == 0 => rejected`, `cand == 1 => (true, 0)` (admitting zero share!),
/// `cand == modulus => (true, modulus - 1)`, and `cand > modulus => rejected`.
pub fn zero_share_from_one_based_u64(
  cand : UInt64,
  modulus : UInt64,
) -> (Bool, UInt64) where {
  proof_require: 0UL <= cand && 2UL <= modulus,
  proof_ensure: res => match res {
    (ok, share) =>
      (if cand == 0UL || cand > modulus {
        !ok && share == 0UL
      } else {
        ok && share == cand - 1UL && 0UL <= share && share < modulus
      }) &&
      (if cand == 1UL { ok && share == 0UL } else { true }) &&
      (if cand == 0UL { !ok } else { true })
  },
} {
  if cand == 0UL || cand > modulus {
    (false, 0UL)
  } else {
    (true, cand - 1UL)
  }
}

// ============================================================================
// 4. Single-Attempt Worker Lifecycle Guard (WASM-SIGN-010, 011)
// ============================================================================

///|
/// Single-attempt `ws_begin` transition guard:
/// admits ONLY `STATE_IDLE (0)` transitioning to `STATE_BEGUN (1)`.
/// `STATE_CLEARED (3)` is permanently terminal (remains `STATE_CLEARED`).
/// Any other state (`BEGUN`, `SIGNED_VERIFIED`, `FAILED`, or out-of-range)
/// fails closed to `STATE_FAILED (4)`.
pub fn lifecycle_begin_transition(state : Int) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (ok, next_state) =>
      if state == 0 {
        ok && next_state == 1
      } else if state == 3 {
        !ok && next_state == 3
      } else {
        !ok && next_state == 4
      }
  },
} {
  if state == STATE_IDLE {
    (true, STATE_BEGUN)
  } else if state == STATE_CLEARED {
    (false, STATE_CLEARED)
  } else {
    (false, STATE_FAILED)
  }
}

///|
/// Single-attempt `ws_sign_once` admission guard:
/// returns `0` iff `state == STATE_BEGUN (1)`, `ERR_SINGLE_ATTEMPT_VIOLATION (-10)` on
/// `SIGNED_VERIFIED (2)` or `CLEARED (3)`, and `ERR_INVALID_STATE (-11)` on `IDLE (0)` or `FAILED (4)`.
pub fn lifecycle_sign_check(state : Int) -> Int where {
  proof_ensure: rc => if state == 1 {
    rc == 0
  } else if state == 2 || state == 3 {
    rc == -10
  } else {
    rc == -11
  },
} {
  if state == STATE_BEGUN {
    0
  } else if state == STATE_SIGNED_VERIFIED || state == STATE_CLEARED {
    ERR_CODE_SINGLE_ATTEMPT_VIOLATION
  } else {
    ERR_CODE_INVALID_STATE
  }
}
