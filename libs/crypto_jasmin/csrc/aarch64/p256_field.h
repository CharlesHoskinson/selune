/*
 * NIST P-256 (secp256r1) 4x64 Montgomery Fp & Fn + Fixed-Step SafeGCD (10x62, delta=1/2)
 * Single-TU AArch64 / C11 unsigned __uint128_t kernels.
 *
 * Representation & ABI invariants:
 * - Four least-significant-word-first unsigned uint64_t limbs (L[0] .. L[3]).
 * - Canonical outputs strictly in [0, p_256 - 1] (Fp) or [0, n_256 - 1] (Fn) at every ABI boundary.
 * - Montgomery radix R = 2^256 for both Fp and Fn:
 *     * Fp modulus p_256 = 2^256 - 2^224 + 2^192 + 2^96 - 1, n0'_p = -p_256^-1 mod 2^64 = 1.
 *     * Fn modulus n_256 = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551,
 *       n0'_n = -n_256^-1 mod 2^64 = 0xccd1c8aaee00bc4f (general Montgomery modulus).
 * - Because 2*p_256 > 2^256 and 2*n_256 > 2^256, every Montgomery reduction and addition
 *   preserves the 5th-limb carry before final branchless masked subtraction.
 * - Fixed-step SafeGCD62 with delta_0 = 1/2 (zeta_0 = -1): 10 batches x 62 = 620 divsteps
 *   (exceeds the 590-step proven worst-case bound for all 256-bit odd moduli), fail-closed
 *   inv(0) == 0, zero loops/branches in the CT unit.
 * - All functions are aliasing-safe (inputs loaded before writing outputs).
 */

#ifndef SFJ_P256_FIELD_H
#define SFJ_P256_FIELD_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/* ============================================================================
 * Public C ABI declarations for P-256 field & scalar kernels
 * ============================================================================ */

void sfj_p256_fp_to_mont(uint64_t out[4], const uint64_t a[4]);
void sfj_p256_fp_from_mont(uint64_t out[4], const uint64_t a[4]);
void sfj_p256_fp_mul_mont(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
void sfj_p256_fp_sqr_mont(uint64_t out[4], const uint64_t a[4]);
void sfj_p256_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
void sfj_p256_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
void sfj_p256_fp_neg(uint64_t out[4], const uint64_t a[4]);
void sfj_p256_fp_cselect(uint64_t out[4], const uint64_t a[4], const uint64_t b[4], uint64_t cond);
void sfj_p256_fp_inv_ct(uint64_t out[4], const uint64_t a[4]);
uint64_t sfj_p256_fp_sqrt_pub(uint64_t out[4], const uint64_t a[4]);

void sfj_p256_fn_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
void sfj_p256_fn_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
void sfj_p256_fn_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
void sfj_p256_fn_inv_ct(uint64_t out[4], const uint64_t a[4]);

#ifdef __cplusplus
}
#endif

/* ============================================================================
 * Pinned P-256 Fp & Fn Constants
 * ============================================================================ */

/* p_256 = 2^256 - 2^224 + 2^192 + 2^96 - 1 */
#define SFJ_P256_P0 0xFFFFFFFFFFFFFFFFULL
#define SFJ_P256_P1 0x00000000FFFFFFFFULL
#define SFJ_P256_P2 0x0000000000000000ULL
#define SFJ_P256_P3 0xFFFFFFFF00000001ULL

/* R^2 mod p_256 where R = 2^256 */
#define SFJ_P256_FP_R2_0 0x0000000000000003ULL
#define SFJ_P256_FP_R2_1 0xFFFFFFFBFFFFFFFFULL
#define SFJ_P256_FP_R2_2 0xFFFFFFFFFFFFFFFEULL
#define SFJ_P256_FP_R2_3 0x00000004FFFFFFFDULL

/* p_256 in 5x62-bit limbs + p_256^-1 mod 2^62 */
#define SFJ_P256_PM62_0 0x3FFFFFFFFFFFFFFFULL
#define SFJ_P256_PM62_1 0x00000003FFFFFFFFULL
#define SFJ_P256_PM62_2 0x0000000000000000ULL
#define SFJ_P256_PM62_3 0x3FFFFFC000000040ULL
#define SFJ_P256_PM62_4 0x00000000000000FFULL
#define SFJ_P256_P_INV62 0x3FFFFFFFFFFFFFFFULL

/* n_256 = 0xffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551 */
#define SFJ_P256_N0 0xF3B9CAC2FC632551ULL
#define SFJ_P256_N1 0xBCE6FAADA7179E84ULL
#define SFJ_P256_N2 0xFFFFFFFFFFFFFFFFULL
#define SFJ_P256_N3 0xFFFFFFFF00000000ULL

/* n0'_n = -n_256^-1 mod 2^64 (satisfies N0 * N0_PRIME == 2^64 - 1 mod 2^64) */
#define SFJ_P256_N0_PRIME 0xCCD1C8AAEE00BC4FULL

/* R^2 mod n_256 where R = 2^256 */
#define SFJ_P256_FN_R2_0 0x83244C95BE79EEA2ULL
#define SFJ_P256_FN_R2_1 0x4699799C49BD6FA6ULL
#define SFJ_P256_FN_R2_2 0x2845B2392B6BEC59ULL
#define SFJ_P256_FN_R2_3 0x66E12D94F3D95620ULL

/* n_256 in 5x62-bit limbs + n_256^-1 mod 2^62 */
#define SFJ_P256_NM62_0 0x33B9CAC2FC632551ULL
#define SFJ_P256_NM62_1 0x339BEAB69C5E7A13ULL
#define SFJ_P256_NM62_2 0x3FFFFFFFFFFFFFFBULL
#define SFJ_P256_NM62_3 0x3FFFFFC00000003FULL
#define SFJ_P256_NM62_4 0x00000000000000FFULL
#define SFJ_P256_N_INV62 0x332E375511FF43B1ULL

#define SFJ_SG62_M62 0x3FFFFFFFFFFFFFFFULL

/* ============================================================================
 * Constant-Time Primitives (zero secret branches across GCC/Clang/LLVM-IR)
 * ============================================================================ */

static inline uint64_t sfj_p256_ct_barrier_u64(uint64_t x) {
#if defined(__CPROVER__)
    return x;
#else
    __asm__ volatile("" : "+r"(x) ::);
    return x;
#endif
}

static inline uint64_t sfj_p256_ct_nonzero_mask(uint64_t x) {
    uint64_t nz = (x | (0ULL - x)) >> 63;
    return sfj_p256_ct_barrier_u64(0ULL - nz);
}

static inline uint64_t sfj_p256_ct_bit_mask(uint64_t bit01) {
    return sfj_p256_ct_barrier_u64(0ULL - (bit01 & 1ULL));
}

static inline void sfj_p256_scrub_u64(uint64_t *v) {
#if defined(__CPROVER__)
    *v = 0ULL;
#else
    uint64_t z = 0ULL;
    __asm__ volatile("" : "+r"(z) :: "memory");
    *v = z;
#endif
}

/* ============================================================================
 * 64-bit Carry / Borrow / Wide-Product Helpers (unsigned __uint128_t)
 * ============================================================================ */

typedef unsigned __int128 sfj_u128_t;

#if defined(__CPROVER__)
#define SFJ_ALWAYS_INLINE static inline
#else
#define SFJ_ALWAYS_INLINE static inline __attribute__((always_inline))
#endif

typedef struct {
    uint64_t v0, v1, v2, v3;
} sfj_u256_t;

typedef struct {
    uint64_t v0, v1, v2, v3, v4, v5, v6, v7;
} sfj_u512_t;

SFJ_ALWAYS_INLINE uint64_t sfj_addc64(uint64_t a, uint64_t b, uint64_t cin, uint64_t *cout) {
    sfj_u128_t s = (sfj_u128_t)a + (sfj_u128_t)b + (sfj_u128_t)cin;
    *cout = (uint64_t)(s >> 64);
    return (uint64_t)s;
}

SFJ_ALWAYS_INLINE uint64_t sfj_subb64(uint64_t a, uint64_t b, uint64_t bin, uint64_t *bout) {
    sfj_u128_t d = (sfj_u128_t)a - (sfj_u128_t)b - (sfj_u128_t)bin;
    *bout = (uint64_t)((d >> 64) & 1ULL);
    return (uint64_t)d;
}

/* Full 4x4 unsigned multiply -> 8x64 limbs by value (zero local stack array, zero canary) */
SFJ_ALWAYS_INLINE sfj_u512_t sfj_mul_4x4(
    uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3,
    uint64_t b0, uint64_t b1, uint64_t b2, uint64_t b3)
{
    sfj_u512_t t;
    sfj_u128_t acc;
    uint64_t c;

    /* Row 0: a * b0 */
    acc = (sfj_u128_t)a0 * b0;
    t.v0 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a1 * b0 + c;
    t.v1 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a2 * b0 + c;
    t.v2 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a3 * b0 + c;
    t.v3 = (uint64_t)acc; t.v4 = (uint64_t)(acc >> 64);

    /* Row 1: + a * b1 */
    acc = (sfj_u128_t)a0 * b1 + t.v1;
    t.v1 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a1 * b1 + t.v2 + c;
    t.v2 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a2 * b1 + t.v3 + c;
    t.v3 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a3 * b1 + t.v4 + c;
    t.v4 = (uint64_t)acc; t.v5 = (uint64_t)(acc >> 64);

    /* Row 2: + a * b2 */
    acc = (sfj_u128_t)a0 * b2 + t.v2;
    t.v2 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a1 * b2 + t.v3 + c;
    t.v3 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a2 * b2 + t.v4 + c;
    t.v4 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a3 * b2 + t.v5 + c;
    t.v5 = (uint64_t)acc; t.v6 = (uint64_t)(acc >> 64);

    /* Row 3: + a * b3 */
    acc = (sfj_u128_t)a0 * b3 + t.v3;
    t.v3 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a1 * b3 + t.v4 + c;
    t.v4 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a2 * b3 + t.v5 + c;
    t.v5 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a3 * b3 + t.v6 + c;
    t.v6 = (uint64_t)acc; t.v7 = (uint64_t)(acc >> 64);

    return t;
}

/* Dedicated 4x4 squaring -> 8x64 limbs by value (10 64x64->128 products instead of 16) */
SFJ_ALWAYS_INLINE sfj_u512_t sfj_sqr_4x4(
    uint64_t a0, uint64_t a1, uint64_t a2, uint64_t a3)
{
    sfj_u512_t t;
    sfj_u128_t acc;
    uint64_t c;
    uint64_t s1, s2, s3, s4, s5, s6, s7;

    /* Upper triangle (6 off-diagonal products) */
    acc = (sfj_u128_t)a0 * a1;
    s1 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a0 * a2 + c;
    s2 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a0 * a3 + c;
    s3 = (uint64_t)acc; s4 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)a1 * a2 + s3;
    s3 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)a1 * a3 + s4 + c;
    s4 = (uint64_t)acc; s5 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)a2 * a3 + s5;
    s5 = (uint64_t)acc; s6 = (uint64_t)(acc >> 64);

    /* Double off-diagonal sum (<< 1) */
    s7 = s6 >> 63;
    s6 = (s6 << 1) | (s5 >> 63);
    s5 = (s5 << 1) | (s4 >> 63);
    s4 = (s4 << 1) | (s3 >> 63);
    s3 = (s3 << 1) | (s2 >> 63);
    s2 = (s2 << 1) | (s1 >> 63);
    s1 = (s1 << 1);

    /* Add 4 diagonal squares */
    acc = (sfj_u128_t)a0 * a0;
    t.v0 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)s1 + c;
    t.v1 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)a1 * a1 + s2 + c;
    t.v2 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)s3 + c;
    t.v3 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)a2 * a2 + s4 + c;
    t.v4 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)s5 + c;
    t.v5 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)a3 * a3 + s6 + c;
    t.v6 = (uint64_t)acc; c = (uint64_t)(acc >> 64);
    t.v7 = s7 + c;

    return t;
}

/* ============================================================================
 * P-256 Fp Specialized 4x64 Montgomery Arithmetic (n0' = 1, 5th-limb carry)
 * ============================================================================ */

SFJ_ALWAYS_INLINE void sfj_p256_fp_red_step(
    uint64_t *r0, uint64_t *r1, uint64_t *r2, uint64_t *r3)
{
    uint64_t m = *r0;
    uint64_t lo32 = m << 32;
    uint64_t hi32 = m >> 32;
    sfj_u128_t mp3 = (sfj_u128_t)m * (sfj_u128_t)SFJ_P256_P3;
    uint64_t p3_lo = (uint64_t)mp3;
    uint64_t p3_hi = (uint64_t)(mp3 >> 64);

    sfj_u128_t acc;
    uint64_t c;

    acc = (sfj_u128_t)(*r1) + lo32;
    *r0 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)(*r2) + hi32 + c;
    *r1 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)(*r3) + p3_lo + c;
    *r2 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    *r3 = p3_hi + c;
}

/* Final canonical reduction of 5-limb value (c4, u3, u2, u1, u0) < 2*p_256 to [0, p_256 - 1]. */
SFJ_ALWAYS_INLINE sfj_u256_t sfj_p256_fp_sub_p_if_ge_val(
    uint64_t u0, uint64_t u1, uint64_t u2, uint64_t u3, uint64_t c4)
{
    uint64_t b = 0ULL;
    uint64_t d0 = sfj_subb64(u0, SFJ_P256_P0, 0ULL, &b);
    uint64_t d1 = sfj_subb64(u1, SFJ_P256_P1, b, &b);
    uint64_t d2 = sfj_subb64(u2, SFJ_P256_P2, b, &b);
    uint64_t d3 = sfj_subb64(u3, SFJ_P256_P3, b, &b);
    uint64_t borrow5 = 0ULL;
    (void)sfj_subb64(c4, 0ULL, b, &borrow5);
    uint64_t keep_u = sfj_p256_ct_bit_mask(borrow5);
    uint64_t use_d = ~keep_u;

    sfj_u256_t res;
    res.v0 = (u0 & keep_u) | (d0 & use_d);
    res.v1 = (u1 & keep_u) | (d1 & use_d);
    res.v2 = (u2 & keep_u) | (d2 & use_d);
    res.v3 = (u3 & keep_u) | (d3 & use_d);
    return res;
}

SFJ_ALWAYS_INLINE void sfj_u256_store(uint64_t out[4], sfj_u256_t v) {
    out[0] = v.v0;
    out[1] = v.v1;
    out[2] = v.v2;
    out[3] = v.v3;
}

SFJ_ALWAYS_INLINE sfj_u256_t sfj_p256_fp_mont_reduce512_val(sfj_u512_t t) {
    uint64_t r0 = t.v0, r1 = t.v1, r2 = t.v2, r3 = t.v3;
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);

    /* Add upper half t.v4..t.v7 with explicit 5th-limb carry c in {0, 1} */
    uint64_t c = 0ULL;
    uint64_t u0 = sfj_addc64(r0, t.v4, 0ULL, &c);
    uint64_t u1 = sfj_addc64(r1, t.v5, c, &c);
    uint64_t u2 = sfj_addc64(r2, t.v6, c, &c);
    uint64_t u3 = sfj_addc64(r3, t.v7, c, &c);

    return sfj_p256_fp_sub_p_if_ge_val(u0, u1, u2, u3, c);
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_mul_mont_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_u512_t t = sfj_mul_4x4(a[0], a[1], a[2], a[3], b[0], b[1], b[2], b[3]);
    sfj_u256_store(out, sfj_p256_fp_mont_reduce512_val(t));
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_sqr_mont_inline(uint64_t out[4], const uint64_t a[4]) {
    sfj_u512_t t = sfj_sqr_4x4(a[0], a[1], a[2], a[3]);
    sfj_u256_store(out, sfj_p256_fp_mont_reduce512_val(t));
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_to_mont_inline(uint64_t out[4], const uint64_t a[4]) {
    sfj_u512_t t = sfj_mul_4x4(a[0], a[1], a[2], a[3],
                               SFJ_P256_FP_R2_0, SFJ_P256_FP_R2_1,
                               SFJ_P256_FP_R2_2, SFJ_P256_FP_R2_3);
    sfj_u256_store(out, sfj_p256_fp_mont_reduce512_val(t));
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_from_mont_inline(uint64_t out[4], const uint64_t a[4]) {
    uint64_t r0 = a[0], r1 = a[1], r2 = a[2], r3 = a[3];
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fp_red_step(&r0, &r1, &r2, &r3);
    sfj_u256_store(out, sfj_p256_fp_sub_p_if_ge_val(r0, r1, r2, r3, 0ULL));
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_add_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t c = 0ULL;
    uint64_t u0 = sfj_addc64(a[0], b[0], 0ULL, &c);
    uint64_t u1 = sfj_addc64(a[1], b[1], c, &c);
    uint64_t u2 = sfj_addc64(a[2], b[2], c, &c);
    uint64_t u3 = sfj_addc64(a[3], b[3], c, &c);
    sfj_u256_store(out, sfj_p256_fp_sub_p_if_ge_val(u0, u1, u2, u3, c));
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_sub_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t bor = 0ULL;
    uint64_t u0 = sfj_subb64(a[0], b[0], 0ULL, &bor);
    uint64_t u1 = sfj_subb64(a[1], b[1], bor, &bor);
    uint64_t u2 = sfj_subb64(a[2], b[2], bor, &bor);
    uint64_t u3 = sfj_subb64(a[3], b[3], bor, &bor);

    uint64_t mask = sfj_p256_ct_bit_mask(bor);
    uint64_t c = 0ULL;
    out[0] = sfj_addc64(u0, SFJ_P256_P0 & mask, 0ULL, &c);
    out[1] = sfj_addc64(u1, SFJ_P256_P1 & mask, c, &c);
    out[2] = sfj_addc64(u2, SFJ_P256_P2 & mask, c, &c);
    out[3] = sfj_addc64(u3, SFJ_P256_P3 & mask, c, &c);
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_neg_inline(uint64_t out[4], const uint64_t a[4]) {
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t nz_mask = sfj_p256_ct_nonzero_mask(a0 | a1 | a2 | a3);
    uint64_t bor = 0ULL;
    uint64_t d0 = sfj_subb64(SFJ_P256_P0, a0, 0ULL, &bor);
    uint64_t d1 = sfj_subb64(SFJ_P256_P1, a1, bor, &bor);
    uint64_t d2 = sfj_subb64(SFJ_P256_P2, a2, bor, &bor);
    uint64_t d3 = sfj_subb64(SFJ_P256_P3, a3, bor, &bor);
    out[0] = d0 & nz_mask;
    out[1] = d1 & nz_mask;
    out[2] = d2 & nz_mask;
    out[3] = d3 & nz_mask;
}

SFJ_ALWAYS_INLINE void sfj_p256_fp_cselect_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4], uint64_t cond)
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
    uint64_t m = sfj_p256_ct_nonzero_mask(cond);
    uint64_t nm = ~m;
    out[0] = (a0 & nm) | (b0 & m);
    out[1] = (a1 & nm) | (b1 & m);
    out[2] = (a2 & nm) | (b2 & m);
    out[3] = (a3 & nm) | (b3 & m);
}

/* ============================================================================
 * P-256 Fn General 4x64 Montgomery Arithmetic (n0' = 0xccd1c8aaee00bc4f)
 * ============================================================================ */

SFJ_ALWAYS_INLINE void sfj_p256_fn_red_step(
    uint64_t *r0, uint64_t *r1, uint64_t *r2, uint64_t *r3)
{
    uint64_t m = (*r0) * SFJ_P256_N0_PRIME;
    sfj_u128_t acc;
    uint64_t c;

    acc = (sfj_u128_t)(*r0) + (sfj_u128_t)m * (sfj_u128_t)SFJ_P256_N0;
    c = (uint64_t)(acc >> 64); /* low 64 bits are guaranteed 0 */

    acc = (sfj_u128_t)(*r1) + (sfj_u128_t)m * (sfj_u128_t)SFJ_P256_N1 + c;
    *r0 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)(*r2) + (sfj_u128_t)m * (sfj_u128_t)SFJ_P256_N2 + c;
    *r1 = (uint64_t)acc; c = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)(*r3) + (sfj_u128_t)m * (sfj_u128_t)SFJ_P256_N3 + c;
    *r2 = (uint64_t)acc;
    *r3 = (uint64_t)(acc >> 64);
}

SFJ_ALWAYS_INLINE sfj_u256_t sfj_p256_fn_sub_n_if_ge_val(
    uint64_t u0, uint64_t u1, uint64_t u2, uint64_t u3, uint64_t c4)
{
    uint64_t b = 0ULL;
    uint64_t d0 = sfj_subb64(u0, SFJ_P256_N0, 0ULL, &b);
    uint64_t d1 = sfj_subb64(u1, SFJ_P256_N1, b, &b);
    uint64_t d2 = sfj_subb64(u2, SFJ_P256_N2, b, &b);
    uint64_t d3 = sfj_subb64(u3, SFJ_P256_N3, b, &b);
    uint64_t borrow5 = 0ULL;
    (void)sfj_subb64(c4, 0ULL, b, &borrow5);
    uint64_t keep_u = sfj_p256_ct_bit_mask(borrow5);
    uint64_t use_d = ~keep_u;

    sfj_u256_t res;
    res.v0 = (u0 & keep_u) | (d0 & use_d);
    res.v1 = (u1 & keep_u) | (d1 & use_d);
    res.v2 = (u2 & keep_u) | (d2 & use_d);
    res.v3 = (u3 & keep_u) | (d3 & use_d);
    return res;
}

SFJ_ALWAYS_INLINE sfj_u256_t sfj_p256_fn_mont_reduce512_val(sfj_u512_t t) {
    uint64_t r0 = t.v0, r1 = t.v1, r2 = t.v2, r3 = t.v3;
    sfj_p256_fn_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fn_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fn_red_step(&r0, &r1, &r2, &r3);
    sfj_p256_fn_red_step(&r0, &r1, &r2, &r3);

    uint64_t c = 0ULL;
    uint64_t u0 = sfj_addc64(r0, t.v4, 0ULL, &c);
    uint64_t u1 = sfj_addc64(r1, t.v5, c, &c);
    uint64_t u2 = sfj_addc64(r2, t.v6, c, &c);
    uint64_t u3 = sfj_addc64(r3, t.v7, c, &c);

    return sfj_p256_fn_sub_n_if_ge_val(u0, u1, u2, u3, c);
}

SFJ_ALWAYS_INLINE void sfj_p256_fn_mul_mont_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_u512_t t = sfj_mul_4x4(a[0], a[1], a[2], a[3], b[0], b[1], b[2], b[3]);
    sfj_u256_store(out, sfj_p256_fn_mont_reduce512_val(t));
}

/* Canonical scalar multiply: (a * b) mod n_256 = mont_mul(mont_mul(a, b), R^2 mod n_256) */
SFJ_ALWAYS_INLINE void sfj_p256_fn_mul_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_u512_t t1 = sfj_mul_4x4(a[0], a[1], a[2], a[3], b[0], b[1], b[2], b[3]);
    sfj_u256_t mid = sfj_p256_fn_mont_reduce512_val(t1);
    sfj_u512_t t2 = sfj_mul_4x4(mid.v0, mid.v1, mid.v2, mid.v3,
                                SFJ_P256_FN_R2_0, SFJ_P256_FN_R2_1,
                                SFJ_P256_FN_R2_2, SFJ_P256_FN_R2_3);
    sfj_u256_store(out, sfj_p256_fn_mont_reduce512_val(t2));
}

SFJ_ALWAYS_INLINE void sfj_p256_fn_add_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t c = 0ULL;
    uint64_t u0 = sfj_addc64(a[0], b[0], 0ULL, &c);
    uint64_t u1 = sfj_addc64(a[1], b[1], c, &c);
    uint64_t u2 = sfj_addc64(a[2], b[2], c, &c);
    uint64_t u3 = sfj_addc64(a[3], b[3], c, &c);
    sfj_u256_store(out, sfj_p256_fn_sub_n_if_ge_val(u0, u1, u2, u3, c));
}

SFJ_ALWAYS_INLINE void sfj_p256_fn_sub_inline(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t bor = 0ULL;
    uint64_t u0 = sfj_subb64(a[0], b[0], 0ULL, &bor);
    uint64_t u1 = sfj_subb64(a[1], b[1], bor, &bor);
    uint64_t u2 = sfj_subb64(a[2], b[2], bor, &bor);
    uint64_t u3 = sfj_subb64(a[3], b[3], bor, &bor);

    uint64_t mask = sfj_p256_ct_bit_mask(bor);
    uint64_t c = 0ULL;
    out[0] = sfj_addc64(u0, SFJ_P256_N0 & mask, 0ULL, &c);
    out[1] = sfj_addc64(u1, SFJ_P256_N1 & mask, c, &c);
    out[2] = sfj_addc64(u2, SFJ_P256_N2 & mask, c, &c);
    out[3] = sfj_addc64(u3, SFJ_P256_N3 & mask, c, &c);
}

#endif /* SFJ_P256_FIELD_H */
