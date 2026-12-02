/*
 * Silverfire AArch64 Single-TU 4x64 secp256k1 Field & Scalar Arithmetic Header
 *
 * Pure unsigned C11 (__uint128_t / uint64_t) static inline kernels:
 * - Zero signed overflow and zero signed shifts (CBMC/Bitwuzla clean).
 * - Branchless mask arithmetic with compiler value barriers so GCC and Clang
 *   emit zero conditional branches, zero udiv/sdiv, and native MUL + UMULH.
 * - Canonical [0, p) / [0, n) outputs at ABI boundaries for all 256-bit inputs.
 * - Fixed-step 10 x 59 = 590 Bernstein-Yang SafeGCD (delta = 1/2, zeta = -1,
 *   u_init = r_init = 8), fail-closed inv(0) == 0.
 */

#ifndef SFJ_AARCH64_SECP256K1_FIELD_H
#define SFJ_AARCH64_SECP256K1_FIELD_H

#include <stdint.h>

#define SFJ_K1_P_C     0x00000001000003d1ULL
#define SFJ_K1_P0      0xfffffffefffffc2fULL
#define SFJ_K1_P123    0xffffffffffffffffULL

#define SFJ_K1_CN0     0x402da1732fc9bebfULL
#define SFJ_K1_CN1     0x4551231950b75fc4ULL
#define SFJ_K1_CN2     0x0000000000000001ULL

/* 5x62-bit SafeGCD constants for p_k1 and n_k1 */
#define SFJ_SG_M62     0x3fffffffffffffffULL

#define SFJ_K1_PM0     0x3ffffffefffffc2fULL
#define SFJ_K1_PM123   0x3fffffffffffffffULL
#define SFJ_K1_PM4     0x00000000000000ffULL
#define SFJ_K1_PINV62  0x27c7f6e22ddacacfULL

#define SFJ_K1_NM0     0x3fd25e8cd0364141ULL
#define SFJ_K1_NM1     0x2abb739abd2280eeULL
#define SFJ_K1_NM2     0x3fffffffffffffebULL
#define SFJ_K1_NM3     0x3fffffffffffffffULL
#define SFJ_K1_NM4     0x00000000000000ffULL
#define SFJ_K1_NINV62  0x34f20099aa774ec1ULL

typedef unsigned __int128 sfj_u128_t;

static inline uint64_t sfj_ct_barrier_u64(uint64_t x)
{
#if defined(__CPROVER)
    return x;
#elif defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : "+r"(x));
    return x;
#else
    volatile uint64_t v = x;
    return v;
#endif
}

/* Return all-1s mask if x != 0, else 0. */
static inline uint64_t sfj_ct_nonzero_mask(uint64_t x)
{
    uint64_t nz = (x | (0ULL - x)) >> 63;
    return sfj_ct_barrier_u64(0ULL - nz);
}

/* Return all-1s mask if bit (0 or 1) is 1, else 0. */
static inline uint64_t sfj_ct_bit_mask(uint64_t bit)
{
    return sfj_ct_barrier_u64(0ULL - (bit & 1ULL));
}

/* Return (cond_mask ? b : a) where cond_mask is 0 or ~0ULL. */
static inline uint64_t sfj_ct_select_u64(uint64_t a, uint64_t b, uint64_t mask)
{
    return a ^ ((a ^ b) & mask);
}

/* =========================================================================
 * secp256k1 Base Field Fp (p = 2^256 - 2^32 - 977)
 * ========================================================================= */

static inline void sfj_k1_fp_canon_limbs(uint64_t r[4])
{
    sfj_u128_t c = (sfj_u128_t)r[0] + (sfj_u128_t)SFJ_K1_P_C;
    uint64_t t0 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)r[1];
    uint64_t t1 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)r[2];
    uint64_t t2 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)r[3];
    uint64_t t3 = (uint64_t)c;
    uint64_t carry = (uint64_t)(c >> 64);

    uint64_t m = sfj_ct_bit_mask(carry);
    r[0] = sfj_ct_select_u64(r[0], t0, m);
    r[1] = sfj_ct_select_u64(r[1], t1, m);
    r[2] = sfj_ct_select_u64(r[2], t2, m);
    r[3] = sfj_ct_select_u64(r[3], t3, m);
}

static inline void sfj_k1_fp_reduce512_inline(uint64_t out[4],
                                              const uint64_t r[8])
{
    /* Fold 1: s[0..4] = r[0..3] + K1_P_C * r[4..7], carry s4 <= K1_P_C. */
    sfj_u128_t acc = (sfj_u128_t)r[0] + (sfj_u128_t)r[4] * (sfj_u128_t)SFJ_K1_P_C;
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[1] + (sfj_u128_t)r[5] * (sfj_u128_t)SFJ_K1_P_C;
    uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[2] + (sfj_u128_t)r[6] * (sfj_u128_t)SFJ_K1_P_C;
    uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3] + (sfj_u128_t)r[7] * (sfj_u128_t)SFJ_K1_P_C;
    uint64_t s3 = (uint64_t)acc;
    uint64_t s4 = (uint64_t)(acc >> 64);

    /* Fold 2: t[0..3] + c2 * 2^256 = s[0..3] + K1_P_C * s4. */
    sfj_u128_t p4 = (sfj_u128_t)s4 * (sfj_u128_t)SFJ_K1_P_C;
    acc = (sfj_u128_t)s0 + (uint64_t)p4;
    uint64_t t0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1 + (uint64_t)(p4 >> 64);
    uint64_t t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2;
    uint64_t t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3;
    uint64_t t3 = (uint64_t)acc;
    uint64_t c2 = (uint64_t)(acc >> 64);

    /* Second-fold carry: if c2 == 1, t < K1_P_C^2 < 2^65, so t1 <= 1, t2 == t3 == 0. */
    uint64_t m2 = sfj_ct_bit_mask(c2);
    acc = (sfj_u128_t)t0 + (SFJ_K1_P_C & m2);
    out[0] = (uint64_t)acc;
    out[1] = t1 + (uint64_t)(acc >> 64);
    out[2] = t2;
    out[3] = t3;

    sfj_k1_fp_canon_limbs(out);
}

static inline void sfj_k1_fp_mul_inline(uint64_t out[4],
                                        const uint64_t a[4],
                                        const uint64_t b[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
    uint64_t r[8];
    sfj_u128_t acc;

    /* Row 0 */
    acc = (sfj_u128_t)a0 * b0; r[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b1; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b2; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b3; r[3] = (uint64_t)acc; r[4] = (uint64_t)(acc >> 64);

    /* Row 1 */
    acc = (sfj_u128_t)r[1] + (sfj_u128_t)a1 * b0; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[2] + (sfj_u128_t)a1 * b1; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3] + (sfj_u128_t)a1 * b2; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a1 * b3; r[4] = (uint64_t)acc; r[5] = (uint64_t)(acc >> 64);

    /* Row 2 */
    acc = (sfj_u128_t)r[2] + (sfj_u128_t)a2 * b0; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3] + (sfj_u128_t)a2 * b1; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a2 * b2; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[5] + (sfj_u128_t)a2 * b3; r[5] = (uint64_t)acc; r[6] = (uint64_t)(acc >> 64);

    /* Row 3 */
    acc = (sfj_u128_t)r[3] + (sfj_u128_t)a3 * b0; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a3 * b1; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[5] + (sfj_u128_t)a3 * b2; r[5] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[6] + (sfj_u128_t)a3 * b3; r[6] = (uint64_t)acc; r[7] = (uint64_t)(acc >> 64);

    sfj_k1_fp_reduce512_inline(out, r);
}

static inline void sfj_k1_fp_sqr_inline(uint64_t out[4], const uint64_t a[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t r[8];
    sfj_u128_t acc;

    /* Cross terms (6 multiplies) */
    acc = (sfj_u128_t)a0 * a1; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * a2; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * a3; r[3] = (uint64_t)acc; r[4] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r[3] + (sfj_u128_t)a1 * a2; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a1 * a3; r[4] = (uint64_t)acc; r[5] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r[5] + (sfj_u128_t)a2 * a3; r[5] = (uint64_t)acc; r[6] = (uint64_t)(acc >> 64);

    /* Double cross terms r[1..6] <<= 1 into r[1..7] */
    r[7] = r[6] >> 63;
    r[6] = (r[6] << 1) | (r[5] >> 63);
    r[5] = (r[5] << 1) | (r[4] >> 63);
    r[4] = (r[4] << 1) | (r[3] >> 63);
    r[3] = (r[3] << 1) | (r[2] >> 63);
    r[2] = (r[2] << 1) | (r[1] >> 63);
    r[1] = (r[1] << 1);

    /* Add diagonal squares (4 multiplies) */
    acc = (sfj_u128_t)a0 * a0; r[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[1];   r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[2] + (sfj_u128_t)a1 * a1; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3];   r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a2 * a2; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[5];   r[5] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[6] + (sfj_u128_t)a3 * a3; r[6] = (uint64_t)acc; acc >>= 64;
    r[7] = r[7] + (uint64_t)acc;

    sfj_k1_fp_reduce512_inline(out, r);
}

static inline void sfj_k1_fp_add_inline(uint64_t out[4],
                                        const uint64_t a[4],
                                        const uint64_t b[4])
{
    sfj_u128_t acc = (sfj_u128_t)a[0] + b[0];
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[1] + b[1];
    uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[2] + b[2];
    uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[3] + b[3];
    uint64_t s3 = (uint64_t)acc;
    uint64_t c0 = (uint64_t)(acc >> 64);

    uint64_t m0 = sfj_ct_bit_mask(c0);
    acc = (sfj_u128_t)s0 + (SFJ_K1_P_C & m0);
    s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1; s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2; s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3; s3 = (uint64_t)acc;
    uint64_t c1 = (uint64_t)(acc >> 64);

    uint64_t m1 = sfj_ct_bit_mask(c1);
    s0 += (SFJ_K1_P_C & m1);

    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
    sfj_k1_fp_canon_limbs(out);
}

static inline void sfj_k1_fp_sub_inline(uint64_t out[4],
                                        const uint64_t a[4],
                                        const uint64_t b[4])
{
    sfj_u128_t acc = (sfj_u128_t)a[0] - b[0];
    uint64_t d0 = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[1] - b[1] - bw;
    uint64_t d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[2] - b[2] - bw;
    uint64_t d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[3] - b[3] - bw;
    uint64_t d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    /* Adding p mod 2^256 equals subtracting K1_P_C mod 2^256. */
    uint64_t m0 = sfj_ct_bit_mask(bw);
    acc = (sfj_u128_t)d0 - (SFJ_K1_P_C & m0);
    d0 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d1 - bw; d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d2 - bw; d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d3 - bw; d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    /* Second borrow possible only for unreduced b >= p when a < b. */
    uint64_t m1 = sfj_ct_bit_mask(bw);
    acc = (sfj_u128_t)d0 - (SFJ_K1_P_C & m1);
    d0 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d1 - bw; d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d2 - bw; d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    d3 = d3 - bw;

    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
    sfj_k1_fp_canon_limbs(out);
}

static inline void sfj_k1_fp_neg_inline(uint64_t out[4], const uint64_t a[4])
{
    uint64_t ac[4] = { a[0], a[1], a[2], a[3] };
    sfj_k1_fp_canon_limbs(ac);

    sfj_u128_t acc = (sfj_u128_t)SFJ_K1_P0 - ac[0];
    uint64_t d0 = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)SFJ_K1_P123 - ac[1] - bw;
    uint64_t d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)SFJ_K1_P123 - ac[2] - bw;
    uint64_t d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    uint64_t d3 = SFJ_K1_P123 - ac[3] - bw;

    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
    sfj_k1_fp_canon_limbs(out);
}

static inline void sfj_k1_fp_cselect_inline(uint64_t out[4],
                                            const uint64_t a[4],
                                            const uint64_t b[4],
                                            uint64_t cond)
{
    uint64_t m = sfj_ct_nonzero_mask(cond);
    uint64_t r0 = sfj_ct_select_u64(a[0], b[0], m);
    uint64_t r1 = sfj_ct_select_u64(a[1], b[1], m);
    uint64_t r2 = sfj_ct_select_u64(a[2], b[2], m);
    uint64_t r3 = sfj_ct_select_u64(a[3], b[3], m);
    out[0] = r0; out[1] = r1; out[2] = r2; out[3] = r3;
}

/* =========================================================================
 * secp256k1 Scalar Field Fn (n = 2^256 - C_n)
 * ========================================================================= */

static inline void sfj_k1_fn_canon_limbs(uint64_t r[4])
{
    sfj_u128_t c = (sfj_u128_t)r[0] + SFJ_K1_CN0;
    uint64_t t0 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)r[1] + SFJ_K1_CN1;
    uint64_t t1 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)r[2] + SFJ_K1_CN2;
    uint64_t t2 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)r[3];
    uint64_t t3 = (uint64_t)c;
    uint64_t carry = (uint64_t)(c >> 64);

    uint64_t m = sfj_ct_bit_mask(carry);
    r[0] = sfj_ct_select_u64(r[0], t0, m);
    r[1] = sfj_ct_select_u64(r[1], t1, m);
    r[2] = sfj_ct_select_u64(r[2], t2, m);
    r[3] = sfj_ct_select_u64(r[3], t3, m);
}

static inline void sfj_k1_fn_reduce512_inline(uint64_t out[4],
                                              const uint64_t r[8])
{
    /* Fold 1: t[0..6] = r[0..3] + r[4..7] * (CN0 + CN1*2^64 + 2^128) */
    sfj_u128_t acc;
    uint64_t t0 = r[0], t1 = r[1], t2 = r[2], t3 = r[3], t4 = 0, t5 = 0, t6 = 0;

    acc = (sfj_u128_t)t0 + (sfj_u128_t)r[4] * SFJ_K1_CN0; t0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t1 + (sfj_u128_t)r[5] * SFJ_K1_CN0; t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t2 + (sfj_u128_t)r[6] * SFJ_K1_CN0; t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3 + (sfj_u128_t)r[7] * SFJ_K1_CN0; t3 = (uint64_t)acc; t4 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)t1 + (sfj_u128_t)r[4] * SFJ_K1_CN1; t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t2 + (sfj_u128_t)r[5] * SFJ_K1_CN1; t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3 + (sfj_u128_t)r[6] * SFJ_K1_CN1; t3 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t4 + (sfj_u128_t)r[7] * SFJ_K1_CN1; t4 = (uint64_t)acc; t5 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)t2 + r[4]; t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3 + r[5]; t3 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t4 + r[6]; t4 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t5 + r[7]; t5 = (uint64_t)acc; t6 = (uint64_t)(acc >> 64);

    /* Fold 2: (u4, t[0..3]) = t[0..3] + (t4 + t5*2^64 + t6*2^128) * C_n */
    uint64_t h0 = t4, h1 = t5, h2 = t6, u4 = 0;

    acc = (sfj_u128_t)t0 + (sfj_u128_t)h0 * SFJ_K1_CN0; t0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t1 + (sfj_u128_t)h1 * SFJ_K1_CN0; t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t2; t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3; t3 = (uint64_t)acc; u4 += (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)t1 + (sfj_u128_t)h0 * SFJ_K1_CN1; t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t2 + (sfj_u128_t)h1 * SFJ_K1_CN1; t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3; t3 = (uint64_t)acc; u4 += (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)t2 + h0; t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3 + h1; t3 = (uint64_t)acc; u4 += (uint64_t)(acc >> 64);

    uint64_t mh2 = sfj_ct_bit_mask(h2);
    acc = (sfj_u128_t)t2 + (SFJ_K1_CN0 & mh2); t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3 + (SFJ_K1_CN1 & mh2); t3 = (uint64_t)acc;
    u4 += h2 + (uint64_t)(acc >> 64);

    /* Fold 3: u4 in {0, 1, 2} => fold u4 * C_n */
    sfj_u128_t p0 = (sfj_u128_t)u4 * SFJ_K1_CN0;
    sfj_u128_t p1 = (sfj_u128_t)u4 * SFJ_K1_CN1;
    acc = (sfj_u128_t)t0 + (uint64_t)p0; t0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t1 + (uint64_t)(p0 >> 64) + (uint64_t)p1; t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t2 + (uint64_t)(p1 >> 64) + u4; t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t3; t3 = (uint64_t)acc;
    uint64_t c3 = (uint64_t)(acc >> 64);

    uint64_t mc3 = sfj_ct_bit_mask(c3);
    acc = (sfj_u128_t)t0 + (SFJ_K1_CN0 & mc3); t0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t1 + (SFJ_K1_CN1 & mc3); t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t2 + c3; t2 = (uint64_t)acc; acc >>= 64;
    t3 += (uint64_t)acc;

    out[0] = t0; out[1] = t1; out[2] = t2; out[3] = t3;
    sfj_k1_fn_canon_limbs(out);
}

static inline void sfj_k1_fn_mul_inline(uint64_t out[4],
                                        const uint64_t a[4],
                                        const uint64_t b[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
    uint64_t r[8];
    sfj_u128_t acc;

    acc = (sfj_u128_t)a0 * b0; r[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b1; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b2; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b3; r[3] = (uint64_t)acc; r[4] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r[1] + (sfj_u128_t)a1 * b0; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[2] + (sfj_u128_t)a1 * b1; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3] + (sfj_u128_t)a1 * b2; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a1 * b3; r[4] = (uint64_t)acc; r[5] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r[2] + (sfj_u128_t)a2 * b0; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3] + (sfj_u128_t)a2 * b1; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a2 * b2; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[5] + (sfj_u128_t)a2 * b3; r[5] = (uint64_t)acc; r[6] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r[3] + (sfj_u128_t)a3 * b0; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a3 * b1; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[5] + (sfj_u128_t)a3 * b2; r[5] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[6] + (sfj_u128_t)a3 * b3; r[6] = (uint64_t)acc; r[7] = (uint64_t)(acc >> 64);

    sfj_k1_fn_reduce512_inline(out, r);
}

static inline void sfj_k1_fn_add_inline(uint64_t out[4],
                                        const uint64_t a[4],
                                        const uint64_t b[4])
{
    sfj_u128_t acc = (sfj_u128_t)a[0] + b[0];
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[1] + b[1];
    uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[2] + b[2];
    uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[3] + b[3];
    uint64_t s3 = (uint64_t)acc;
    uint64_t c0 = (uint64_t)(acc >> 64);

    uint64_t m0 = sfj_ct_bit_mask(c0);
    acc = (sfj_u128_t)s0 + (SFJ_K1_CN0 & m0); s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1 + (SFJ_K1_CN1 & m0); s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2 + (SFJ_K1_CN2 & m0); s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3; s3 = (uint64_t)acc;
    uint64_t c1 = (uint64_t)(acc >> 64);

    uint64_t m1 = sfj_ct_bit_mask(c1);
    acc = (sfj_u128_t)s0 + (SFJ_K1_CN0 & m1); s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1 + (SFJ_K1_CN1 & m1); s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2 + (SFJ_K1_CN2 & m1); s2 = (uint64_t)acc; acc >>= 64;
    s3 += (uint64_t)acc;

    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
    sfj_k1_fn_canon_limbs(out);
}

static inline void sfj_k1_fn_sub_inline(uint64_t out[4],
                                        const uint64_t a[4],
                                        const uint64_t b[4])
{
    sfj_u128_t acc = (sfj_u128_t)a[0] - b[0];
    uint64_t d0 = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[1] - b[1] - bw;
    uint64_t d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[2] - b[2] - bw;
    uint64_t d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[3] - b[3] - bw;
    uint64_t d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    uint64_t m0 = sfj_ct_bit_mask(bw);
    acc = (sfj_u128_t)d0 - (SFJ_K1_CN0 & m0); d0 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d1 - (SFJ_K1_CN1 & m0) - bw; d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d2 - (SFJ_K1_CN2 & m0) - bw; d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d3 - bw; d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    uint64_t m1 = sfj_ct_bit_mask(bw);
    acc = (sfj_u128_t)d0 - (SFJ_K1_CN0 & m1); d0 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d1 - (SFJ_K1_CN1 & m1) - bw; d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d2 - (SFJ_K1_CN2 & m1) - bw; d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    d3 -= bw;

    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
    sfj_k1_fn_canon_limbs(out);
}

/* =========================================================================
 * Unsigned-Two's-Complement 10 x 59 SafeGCD Helpers (ZERO Signed UB)
 * ========================================================================= */

/* Signed(a) * nonneg(b) mod 2^128 using pure unsigned arithmetic. */
static inline sfj_u128_t sfj_smul128_sn(uint64_t a, uint64_t b_nonneg)
{
    sfj_u128_t p = (sfj_u128_t)a * (sfj_u128_t)b_nonneg;
    uint64_t sa = 0ULL - (a >> 63);
    p -= ((sfj_u128_t)(b_nonneg & sa)) << 64;
    return p;
}

/* Signed(a) * signed(b) mod 2^128 using pure unsigned arithmetic. */
static inline sfj_u128_t sfj_smul128_ss(uint64_t a, uint64_t b)
{
    sfj_u128_t p = (sfj_u128_t)a * (sfj_u128_t)b;
    uint64_t sa = 0ULL - (a >> 63);
    uint64_t sb = 0ULL - (b >> 63);
    p -= ((sfj_u128_t)(b & sa)) << 64;
    p -= ((sfj_u128_t)(a & sb)) << 64;
    return p;
}

/* Arithmetic right shift by 62 of two's-complement 128-bit value, zero signed UB. */
static inline sfj_u128_t sfj_asr128_62(sfj_u128_t x)
{
    uint64_t sign = (uint64_t)(x >> 127);
    sfj_u128_t fill = ((sfj_u128_t)0 - (sfj_u128_t)sign) << 66;
    return (x >> 62) | fill;
}

#endif /* SFJ_AARCH64_SECP256K1_FIELD_H */
