/*
 * NIST P-256 (secp256r1) Public Verification & Decompression Kernel (ARMv8-A / C11)
 *
 * STRICT SEPARATION (JASMIN-SF-020 / JASMIN-SF-022):
 * - This translation unit is PUBLIC-ONLY (defines SFJ_P256_PUB_ONLY).
 * - It links ONLY sf_precomp_p256_pub.o and NEVER references signing code,
 *   secret scalars, constant-time comb tables, or vault helpers.
 *
 * Algorithms:
 * - Single-TU compact 4x64 CIOS Montgomery Fp (shift-sub n0'=1 reduction, 16 wide muls;
 *   dedicated 10-mul squaring) & Fn over p256_field.h.
 * - Public variable-time CTZ-accelerated SafeGCD62 inversion (s^-1 mod n, Z_global^-1 mod p).
 * - Co-Z (ZADDU) odd-multiples Q table [Q, 3Q, ..., 15Q] (w_Q=5) converted to true affine
 *   via a single Z_global^-1 mod p.
 * - Joint Straus-Shamir multi-scalar multiplication u1*G + u2*Q using w_G=13 wNAF
 *   (2048 affine odd multiples in sfj_p256_precomp_pub_table) + w_Q=5 wNAF,
 *   a=-3 Jacobian doubling (dbl-2001-b, 3M+5S), and mixed affine-Jacobian addition
 *   (madd-2007-bl, 7M+4S) with complete handling of infinity, doubling, and inverse.
 * - Projective final verification: Z != 0 and (X == r*Z^2 or (r < p-n and X == (r+n)*Z^2)).
 */

#define SFJ_P256_PUB_ONLY 1

#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include "../sf_precomp_p256.h"
#include "p256_field.h"

typedef __int128 sfj_i128_t;

#if defined(__clang__) && !defined(__CPROVER__)
typedef unsigned long long p256_carry_t;
#define P256_ADDC64(a, b, cin, cout) __builtin_addcll((a), (b), (cin), (cout))
#define P256_SUBB64(a, b, bin, bout) __builtin_subcll((a), (b), (bin), (bout))
#else
typedef uint64_t p256_carry_t;
#define P256_ADDC64(a, b, cin, cout) sfj_addc64((a), (b), (cin), (cout))
#define P256_SUBB64(a, b, bin, bout) sfj_subb64((a), (b), (bin), (bout))
#endif

/* ============================================================================
 * Compact L1i-Hot P-256 Fp CIOS Montgomery Kernels (Public)
 * ============================================================================ */

#define P256_PUB_CIOS_RED(s0, s1, s2, s3, s4, t0, t1, t2, t3, t4) do { \
    uint64_t _m = (s0);                                                \
    uint64_t _lo32 = _m << 32, _hi32 = _m >> 32;                       \
    p256_carry_t _b = 0, _cr = 0;                                      \
    uint64_t _p3_lo = P256_SUBB64(_m, _lo32, 0, &_b);                  \
    uint64_t _p3_hi = P256_SUBB64(_m, _hi32, _b, &_b);                 \
    (t0) = P256_ADDC64((s1), _lo32, 0, &_cr);                          \
    (t1) = P256_ADDC64((s2), _hi32, _cr, &_cr);                        \
    (t2) = P256_ADDC64((s3), _p3_lo, _cr, &_cr);                       \
    (t3) = P256_ADDC64((s4), _p3_hi, _cr, &_cr);                       \
    (t4) = (uint64_t)_cr;                                              \
} while (0)

SFJ_ALWAYS_INLINE void p256_pub_fp_sub_p_if_ge(
    uint64_t out[4], uint64_t u0, uint64_t u1, uint64_t u2, uint64_t u3, uint64_t c4)
{
    p256_carry_t bor = 0;
    uint64_t d0 = P256_SUBB64(u0, SFJ_P256_P0, 0, &bor);
    uint64_t d1 = P256_SUBB64(u1, SFJ_P256_P1, bor, &bor);
    uint64_t d2 = P256_SUBB64(u2, SFJ_P256_P2, bor, &bor);
    uint64_t d3 = P256_SUBB64(u3, SFJ_P256_P3, bor, &bor);
    (void)P256_SUBB64(c4, 0ULL, bor, &bor);
    out[0] = bor ? u0 : d0;
    out[1] = bor ? u1 : d1;
    out[2] = bor ? u2 : d2;
    out[3] = bor ? u3 : d3;
}

/* Unrolled 4x64 CIOS Montgomery multiply (a, b < p_256 => carry out of limb 4 is provably 0) */
SFJ_ALWAYS_INLINE void p256_pub_fp_mul_in(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t t0, t1, t2, t3, t4;

    /* Row 0 */
    {
        uint64_t bi = b[0];
        sfj_u128_t p0 = (sfj_u128_t)a0 * bi;
        sfj_u128_t p1 = (sfj_u128_t)a1 * bi;
        sfj_u128_t p2 = (sfj_u128_t)a2 * bi;
        sfj_u128_t p3 = (sfj_u128_t)a3 * bi;
        p256_carry_t c = 0;
        uint64_t s0 = (uint64_t)p0;
        uint64_t s1 = P256_ADDC64((uint64_t)p1, (uint64_t)(p0 >> 64), 0, &c);
        uint64_t s2 = P256_ADDC64((uint64_t)p2, (uint64_t)(p1 >> 64), c, &c);
        uint64_t s3 = P256_ADDC64((uint64_t)p3, (uint64_t)(p2 >> 64), c, &c);
        uint64_t s4 = P256_ADDC64(0ULL, (uint64_t)(p3 >> 64), c, &c);
        P256_PUB_CIOS_RED(s0, s1, s2, s3, s4, t0, t1, t2, t3, t4);
    }

    #define P256_PUB_CIOS_ROW(idx) do {                                   \
        uint64_t bi = b[idx];                                             \
        sfj_u128_t p0 = (sfj_u128_t)a0 * bi;                              \
        sfj_u128_t p1 = (sfj_u128_t)a1 * bi;                              \
        sfj_u128_t p2 = (sfj_u128_t)a2 * bi;                              \
        sfj_u128_t p3 = (sfj_u128_t)a3 * bi;                              \
        p256_carry_t c1 = 0, c2 = 0;                                      \
        uint64_t s0 = P256_ADDC64(t0, (uint64_t)p0, 0, &c1);              \
        uint64_t s1 = P256_ADDC64(t1, (uint64_t)p1, c1, &c1);             \
        uint64_t s2 = P256_ADDC64(t2, (uint64_t)p2, c1, &c1);             \
        uint64_t s3 = P256_ADDC64(t3, (uint64_t)p3, c1, &c1);             \
        uint64_t s4 = P256_ADDC64(t4, 0ULL, c1, &c1);                     \
        s1 = P256_ADDC64(s1, (uint64_t)(p0 >> 64), 0, &c2);               \
        s2 = P256_ADDC64(s2, (uint64_t)(p1 >> 64), c2, &c2);              \
        s3 = P256_ADDC64(s3, (uint64_t)(p2 >> 64), c2, &c2);              \
        s4 = P256_ADDC64(s4, (uint64_t)(p3 >> 64), c2, &c2);              \
        P256_PUB_CIOS_RED(s0, s1, s2, s3, s4, t0, t1, t2, t3, t4);        \
    } while (0)

    P256_PUB_CIOS_ROW(1);
    P256_PUB_CIOS_ROW(2);
    P256_PUB_CIOS_ROW(3);
    #undef P256_PUB_CIOS_ROW

    p256_pub_fp_sub_p_if_ge(out, t0, t1, t2, t3, t4);
}

/* Dedicated 10-mul squaring + 4 shift-sub Montgomery reduction steps */
SFJ_ALWAYS_INLINE void p256_pub_fp_sqr_in(uint64_t out[4], const uint64_t a[4]) {
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    sfj_u128_t p01 = (sfj_u128_t)a0 * a1;
    sfj_u128_t p02 = (sfj_u128_t)a0 * a2;
    sfj_u128_t p03 = (sfj_u128_t)a0 * a3;
    sfj_u128_t p12 = (sfj_u128_t)a1 * a2;
    sfj_u128_t p13 = (sfj_u128_t)a1 * a3;
    sfj_u128_t p23 = (sfj_u128_t)a2 * a3;

    p256_carry_t c = 0;
    uint64_t s1 = (uint64_t)p01;
    uint64_t s2 = P256_ADDC64((uint64_t)p02, (uint64_t)(p01 >> 64), 0, &c);
    uint64_t s3 = P256_ADDC64((uint64_t)p03, (uint64_t)(p02 >> 64), c, &c);
    uint64_t s4 = P256_ADDC64((uint64_t)p13, (uint64_t)(p03 >> 64), c, &c);
    uint64_t s5 = P256_ADDC64((uint64_t)p23, (uint64_t)(p13 >> 64), c, &c);
    uint64_t s6 = P256_ADDC64(0ULL, (uint64_t)(p23 >> 64), c, &c);

    c = 0;
    s3 = P256_ADDC64(s3, (uint64_t)p12, 0, &c);
    s4 = P256_ADDC64(s4, (uint64_t)(p12 >> 64), c, &c);
    s5 = P256_ADDC64(s5, 0ULL, c, &c);
    s6 = P256_ADDC64(s6, 0ULL, c, &c);

    uint64_t s7 = s6 >> 63;
    s6 = (s6 << 1) | (s5 >> 63);
    s5 = (s5 << 1) | (s4 >> 63);
    s4 = (s4 << 1) | (s3 >> 63);
    s3 = (s3 << 1) | (s2 >> 63);
    s2 = (s2 << 1) | (s1 >> 63);
    s1 = s1 << 1;

    sfj_u128_t d00 = (sfj_u128_t)a0 * a0;
    sfj_u128_t d11 = (sfj_u128_t)a1 * a1;
    sfj_u128_t d22 = (sfj_u128_t)a2 * a2;
    sfj_u128_t d33 = (sfj_u128_t)a3 * a3;

    c = 0;
    uint64_t r0 = (uint64_t)d00;
    uint64_t r1 = P256_ADDC64(s1, (uint64_t)(d00 >> 64), 0, &c);
    uint64_t r2 = P256_ADDC64(s2, (uint64_t)d11, c, &c);
    uint64_t r3 = P256_ADDC64(s3, (uint64_t)(d11 >> 64), c, &c);
    uint64_t t4 = P256_ADDC64(s4, (uint64_t)d22, c, &c);
    uint64_t t5 = P256_ADDC64(s5, (uint64_t)(d22 >> 64), c, &c);
    uint64_t t6 = P256_ADDC64(s6, (uint64_t)d33, c, &c);
    uint64_t t7 = P256_ADDC64(s7, (uint64_t)(d33 >> 64), c, &c);

    #define P256_PUB_SQR_RED() do {                                       \
        uint64_t _m = r0, _lo32 = _m << 32, _hi32 = _m >> 32;             \
        p256_carry_t _b = 0, _cr = 0;                                     \
        uint64_t _p3_lo = P256_SUBB64(_m, _lo32, 0, &_b);                 \
        uint64_t _p3_hi = P256_SUBB64(_m, _hi32, _b, &_b);                \
        uint64_t _n0 = P256_ADDC64(r1, _lo32, 0, &_cr);                   \
        uint64_t _n1 = P256_ADDC64(r2, _hi32, _cr, &_cr);                 \
        uint64_t _n2 = P256_ADDC64(r3, _p3_lo, _cr, &_cr);                \
        uint64_t _n3 = _p3_hi + (uint64_t)_cr;                            \
        r0 = _n0; r1 = _n1; r2 = _n2; r3 = _n3;                           \
    } while (0)

    P256_PUB_SQR_RED();
    P256_PUB_SQR_RED();
    P256_PUB_SQR_RED();
    P256_PUB_SQR_RED();
    #undef P256_PUB_SQR_RED

    c = 0;
    uint64_t u0 = P256_ADDC64(r0, t4, 0, &c);
    uint64_t u1 = P256_ADDC64(r1, t5, c, &c);
    uint64_t u2 = P256_ADDC64(r2, t6, c, &c);
    uint64_t u3 = P256_ADDC64(r3, t7, c, &c);
    p256_pub_fp_sub_p_if_ge(out, u0, u1, u2, u3, (uint64_t)c);
}

__attribute__((noinline))
static void p256_pub_fp_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    p256_pub_fp_mul_in(out, a, b);
}

__attribute__((noinline))
static void p256_pub_fp_sqr(uint64_t out[4], const uint64_t a[4]) {
    p256_pub_fp_sqr_in(out, a);
}

static inline void p256_pub_fp_to_mont(uint64_t out[4], const uint64_t a[4]) {
    static const uint64_t r2[4] = {
        SFJ_P256_FP_R2_0, SFJ_P256_FP_R2_1, SFJ_P256_FP_R2_2, SFJ_P256_FP_R2_3
    };
    p256_pub_fp_mul(out, a, r2);
}

static inline void p256_pub_fp_from_mont(uint64_t out[4], const uint64_t a[4]) {
    uint64_t r0 = a[0], r1 = a[1], r2 = a[2], r3 = a[3];
    for (int k = 0; k < 4; k++) {
        uint64_t m = r0, lo32 = m << 32, hi32 = m >> 32;
        p256_carry_t b = 0, cr = 0;
        uint64_t p3_lo = P256_SUBB64(m, lo32, 0, &b);
        uint64_t p3_hi = P256_SUBB64(m, hi32, b, &b);
        uint64_t n0 = P256_ADDC64(r1, lo32, 0, &cr);
        uint64_t n1 = P256_ADDC64(r2, hi32, cr, &cr);
        uint64_t n2 = P256_ADDC64(r3, p3_lo, cr, &cr);
        uint64_t n3 = p3_hi + (uint64_t)cr;
        r0 = n0; r1 = n1; r2 = n2; r3 = n3;
    }
    p256_pub_fp_sub_p_if_ge(out, r0, r1, r2, r3, 0ULL);
}

SFJ_ALWAYS_INLINE void p256_pub_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    p256_carry_t c = 0;
    uint64_t u0 = P256_ADDC64(a[0], b[0], 0, &c);
    uint64_t u1 = P256_ADDC64(a[1], b[1], c, &c);
    uint64_t u2 = P256_ADDC64(a[2], b[2], c, &c);
    uint64_t u3 = P256_ADDC64(a[3], b[3], c, &c);
    p256_pub_fp_sub_p_if_ge(out, u0, u1, u2, u3, (uint64_t)c);
}

SFJ_ALWAYS_INLINE void p256_pub_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    p256_carry_t bor = 0;
    uint64_t u0 = P256_SUBB64(a[0], b[0], 0, &bor);
    uint64_t u1 = P256_SUBB64(a[1], b[1], bor, &bor);
    uint64_t u2 = P256_SUBB64(a[2], b[2], bor, &bor);
    uint64_t u3 = P256_SUBB64(a[3], b[3], bor, &bor);

    uint64_t mask = 0ULL - (uint64_t)bor;
    p256_carry_t c = 0;
    out[0] = P256_ADDC64(u0, SFJ_P256_P0 & mask, 0, &c);
    out[1] = P256_ADDC64(u1, SFJ_P256_P1 & mask, c, &c);
    out[2] = P256_ADDC64(u2, SFJ_P256_P2 & mask, c, &c);
    out[3] = P256_ADDC64(u3, SFJ_P256_P3 & mask, c, &c);
}

SFJ_ALWAYS_INLINE void p256_pub_fp_neg(uint64_t out[4], const uint64_t a[4]) {
    if ((a[0] | a[1] | a[2] | a[3]) == 0ULL) {
        out[0] = 0ULL; out[1] = 0ULL; out[2] = 0ULL; out[3] = 0ULL;
        return;
    }
    p256_carry_t bor = 0;
    out[0] = P256_SUBB64(SFJ_P256_P0, a[0], 0, &bor);
    out[1] = P256_SUBB64(SFJ_P256_P1, a[1], bor, &bor);
    out[2] = P256_SUBB64(SFJ_P256_P2, a[2], bor, &bor);
    out[3] = P256_SUBB64(SFJ_P256_P3, a[3], bor, &bor);
}

SFJ_ALWAYS_INLINE int p256_is_zero(const uint64_t a[4]) {
    return (a[0] | a[1] | a[2] | a[3]) == 0ULL;
}

SFJ_ALWAYS_INLINE int p256_eq(const uint64_t a[4], const uint64_t b[4]) {
    return ((a[0] ^ b[0]) | (a[1] ^ b[1]) | (a[2] ^ b[2]) | (a[3] ^ b[3])) == 0ULL;
}

SFJ_ALWAYS_INLINE int p256_lt(const uint64_t a[4], uint64_t m0, uint64_t m1, uint64_t m2, uint64_t m3) {
    p256_carry_t bor = 0;
    (void)P256_SUBB64(a[0], m0, 0, &bor);
    (void)P256_SUBB64(a[1], m1, bor, &bor);
    (void)P256_SUBB64(a[2], m2, bor, &bor);
    (void)P256_SUBB64(a[3], m3, bor, &bor);
    return (int)bor;
}

SFJ_ALWAYS_INLINE void p256_copy(uint64_t dst[4], const uint64_t src[4]) {
    dst[0] = src[0]; dst[1] = src[1]; dst[2] = src[2]; dst[3] = src[3];
}

SFJ_ALWAYS_INLINE void p256_load_be32(uint64_t out[4], const uint8_t in[32]) {
    uint64_t w0 = 0ULL, w1 = 0ULL, w2 = 0ULL, w3 = 0ULL;
    for (int i = 0; i < 8; i++) {
        w3 = (w3 << 8) | in[i];
        w2 = (w2 << 8) | in[8 + i];
        w1 = (w1 << 8) | in[16 + i];
        w0 = (w0 << 8) | in[24 + i];
    }
    out[0] = w0; out[1] = w1; out[2] = w2; out[3] = w3;
}

SFJ_ALWAYS_INLINE void p256_store_be32(uint8_t out[32], const uint64_t a[4]) {
    for (int i = 0; i < 8; i++) {
        out[i]      = (uint8_t)(a[3] >> (56 - 8 * i));
        out[8 + i]  = (uint8_t)(a[2] >> (56 - 8 * i));
        out[16 + i] = (uint8_t)(a[1] >> (56 - 8 * i));
        out[24 + i] = (uint8_t)(a[0] >> (56 - 8 * i));
    }
}

/* ============================================================================
 * Public Variable-Time SafeGCD62 Inversion (CTZ-accelerated, early exit on g==0)
 * ============================================================================ */

static int64_t p256_pub_divsteps62_var(
    int64_t zeta, uint64_t f0, uint64_t g0, int64_t out_t[4])
{
    uint64_t f = f0, g = g0;
    uint64_t u = 1ULL, v = 0ULL, q = 0ULL, r = 1ULL;
    int i = 62;

    for (;;) {
        int zeros = (g == 0ULL) ? i : __builtin_ctzll(g);
        if (zeros > i) zeros = i;
        zeta -= zeros;
        i -= zeros;
        g >>= zeros;
        u <<= zeros;
        v <<= zeros;
        if (i == 0) break;
        if (zeta < 0) {
            zeta = -zeta - 2;
            uint64_t tmp_f = f; f = g; g = (g - tmp_f) >> 1;
            uint64_t tmp_u = u, tmp_v = v;
            u = q << 1; v = r << 1;
            q -= tmp_u; r -= tmp_v;
        } else {
            zeta -= 1;
            g = (g + f) >> 1;
            q += u; r += v;
            u <<= 1; v <<= 1;
        }
        if (--i == 0) break;
    }

    out_t[0] = (int64_t)u; out_t[1] = (int64_t)v;
    out_t[2] = (int64_t)q; out_t[3] = (int64_t)r;
    return zeta;
}

static void p256_pub_modinv_var(
    uint64_t out[4], const uint64_t x[4],
    int64_t mod0, int64_t mod1, int64_t mod2, int64_t mod3, int64_t mod4,
    uint64_t m_inv62)
{
    int64_t g0 = (int64_t)(x[0] & SFJ_SG62_M62);
    int64_t g1 = (int64_t)(((x[0] >> 62) | (x[1] << 2)) & SFJ_SG62_M62);
    int64_t g2 = (int64_t)(((x[1] >> 60) | (x[2] << 4)) & SFJ_SG62_M62);
    int64_t g3 = (int64_t)(((x[2] >> 58) | (x[3] << 6)) & SFJ_SG62_M62);
    int64_t g4 = (int64_t)(x[3] >> 56);

    int64_t f0 = mod0, f1 = mod1, f2 = mod2, f3 = mod3, f4 = mod4;
    int64_t d0 = 0LL,  d1 = 0LL,  d2 = 0LL,  d3 = 0LL,  d4 = 0LL;
    int64_t e0 = 1LL,  e1 = 0LL,  e2 = 0LL,  e3 = 0LL,  e4 = 0LL;
    int64_t zeta = -1LL;

    while ((g0 | g1 | g2 | g3 | g4) != 0LL) {
        int64_t t[4];
        zeta = p256_pub_divsteps62_var(zeta, (uint64_t)f0, (uint64_t)g0, t);
        int64_t u = t[0], v = t[1], q = t[2], r = t[3];

        sfj_i128_t cf = (sfj_i128_t)u * f0 + (sfj_i128_t)v * g0; cf >>= 62;
        cf += (sfj_i128_t)u * f1 + (sfj_i128_t)v * g1;
        int64_t nf0 = (int64_t)((uint64_t)cf & SFJ_SG62_M62); cf >>= 62;
        cf += (sfj_i128_t)u * f2 + (sfj_i128_t)v * g2;
        int64_t nf1 = (int64_t)((uint64_t)cf & SFJ_SG62_M62); cf >>= 62;
        cf += (sfj_i128_t)u * f3 + (sfj_i128_t)v * g3;
        int64_t nf2 = (int64_t)((uint64_t)cf & SFJ_SG62_M62); cf >>= 62;
        cf += (sfj_i128_t)u * f4 + (sfj_i128_t)v * g4;
        int64_t nf3 = (int64_t)((uint64_t)cf & SFJ_SG62_M62); cf >>= 62;
        int64_t nf4 = (int64_t)cf;

        sfj_i128_t cg = (sfj_i128_t)q * f0 + (sfj_i128_t)r * g0; cg >>= 62;
        cg += (sfj_i128_t)q * f1 + (sfj_i128_t)r * g1;
        int64_t ng0 = (int64_t)((uint64_t)cg & SFJ_SG62_M62); cg >>= 62;
        cg += (sfj_i128_t)q * f2 + (sfj_i128_t)r * g2;
        int64_t ng1 = (int64_t)((uint64_t)cg & SFJ_SG62_M62); cg >>= 62;
        cg += (sfj_i128_t)q * f3 + (sfj_i128_t)r * g3;
        int64_t ng2 = (int64_t)((uint64_t)cg & SFJ_SG62_M62); cg >>= 62;
        cg += (sfj_i128_t)q * f4 + (sfj_i128_t)r * g4;
        int64_t ng3 = (int64_t)((uint64_t)cg & SFJ_SG62_M62); cg >>= 62;
        int64_t ng4 = (int64_t)cg;

        f0 = nf0; f1 = nf1; f2 = nf2; f3 = nf3; f4 = nf4;
        g0 = ng0; g1 = ng1; g2 = ng2; g3 = ng3; g4 = ng4;

        uint64_t sd_m = 0ULL - (((uint64_t)d4) >> 63);
        uint64_t se_m = 0ULL - (((uint64_t)e4) >> 63);

        uint64_t md_init = ((uint64_t)u & sd_m) + ((uint64_t)v & se_m);
        uint64_t d_delta = ((((uint64_t)u * (uint64_t)d0 +
                              (uint64_t)v * (uint64_t)e0) * m_inv62) +
                            md_init) & SFJ_SG62_M62;
        int64_t md = (int64_t)(md_init - d_delta);

        sfj_i128_t cd = (sfj_i128_t)u * d0 + (sfj_i128_t)v * e0 + (sfj_i128_t)md * mod0; cd >>= 62;
        cd += (sfj_i128_t)u * d1 + (sfj_i128_t)v * e1 + (sfj_i128_t)md * mod1;
        int64_t nd0 = (int64_t)((uint64_t)cd & SFJ_SG62_M62); cd >>= 62;
        cd += (sfj_i128_t)u * d2 + (sfj_i128_t)v * e2 + (sfj_i128_t)md * mod2;
        int64_t nd1 = (int64_t)((uint64_t)cd & SFJ_SG62_M62); cd >>= 62;
        cd += (sfj_i128_t)u * d3 + (sfj_i128_t)v * e3 + (sfj_i128_t)md * mod3;
        int64_t nd2 = (int64_t)((uint64_t)cd & SFJ_SG62_M62); cd >>= 62;
        cd += (sfj_i128_t)u * d4 + (sfj_i128_t)v * e4 + (sfj_i128_t)md * mod4;
        int64_t nd3 = (int64_t)((uint64_t)cd & SFJ_SG62_M62); cd >>= 62;
        int64_t nd4 = (int64_t)cd;

        if ((g0 | g1 | g2 | g3 | g4) == 0LL) {
            d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;
            break;
        }

        uint64_t me_init = ((uint64_t)q & sd_m) + ((uint64_t)r & se_m);
        uint64_t e_delta = ((((uint64_t)q * (uint64_t)d0 +
                              (uint64_t)r * (uint64_t)e0) * m_inv62) +
                            me_init) & SFJ_SG62_M62;
        int64_t me = (int64_t)(me_init - e_delta);

        sfj_i128_t ce = (sfj_i128_t)q * d0 + (sfj_i128_t)r * e0 + (sfj_i128_t)me * mod0; ce >>= 62;
        ce += (sfj_i128_t)q * d1 + (sfj_i128_t)r * e1 + (sfj_i128_t)me * mod1;
        int64_t ne0 = (int64_t)((uint64_t)ce & SFJ_SG62_M62); ce >>= 62;
        ce += (sfj_i128_t)q * d2 + (sfj_i128_t)r * e2 + (sfj_i128_t)me * mod2;
        int64_t ne1 = (int64_t)((uint64_t)ce & SFJ_SG62_M62); ce >>= 62;
        ce += (sfj_i128_t)q * d3 + (sfj_i128_t)r * e3 + (sfj_i128_t)me * mod3;
        int64_t ne2 = (int64_t)((uint64_t)ce & SFJ_SG62_M62); ce >>= 62;
        ce += (sfj_i128_t)q * d4 + (sfj_i128_t)r * e4 + (sfj_i128_t)me * mod4;
        int64_t ne3 = (int64_t)((uint64_t)ce & SFJ_SG62_M62); ce >>= 62;
        int64_t ne4 = (int64_t)ce;

        d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;
        e0 = ne0; e1 = ne1; e2 = ne2; e3 = ne3; e4 = ne4;
    }

    if (d4 < 0LL) {
        uint64_t c = (uint64_t)d0 + (uint64_t)mod0;
        d0 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d1 + (uint64_t)mod1;
        d1 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d2 + (uint64_t)mod2;
        d2 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d3 + (uint64_t)mod3;
        d3 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        d4 = (int64_t)((uint64_t)d4 + c + (uint64_t)mod4);
    }
    if (f4 < 0LL) {
        uint64_t c = 0ULL - (uint64_t)d0;
        d0 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        c -= (uint64_t)d1;
        d1 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        c -= (uint64_t)d2;
        d2 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        c -= (uint64_t)d3;
        d3 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        d4 = (int64_t)(c - (uint64_t)d4);
    }
    if (d4 < 0LL) {
        uint64_t c = (uint64_t)d0 + (uint64_t)mod0;
        d0 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d1 + (uint64_t)mod1;
        d1 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d2 + (uint64_t)mod2;
        d2 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d3 + (uint64_t)mod3;
        d3 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        d4 = (int64_t)((uint64_t)d4 + c + (uint64_t)mod4);
    }

    uint64_t l0 = (uint64_t)d0, l1 = (uint64_t)d1, l2 = (uint64_t)d2,
             l3 = (uint64_t)d3, l4 = (uint64_t)d4;
    out[0] = l0 | (l1 << 62);
    out[1] = (l1 >> 2) | (l2 << 60);
    out[2] = (l2 >> 4) | (l3 << 58);
    out[3] = (l3 >> 6) | (l4 << 56);
}

/* ============================================================================
 * Public P-256 Jacobian Point Arithmetic (a = -3, Montgomery Fp)
 * ============================================================================ */

typedef struct {
    uint64_t x[4];
    uint64_t y[4];
} p256_aff_t;

typedef struct {
    uint64_t x[4];
    uint64_t y[4];
    uint64_t z[4];
} p256_jac_t;

/* dbl-2001-b (a = -3): 3M + 5S. Inlines mul/sqr inside a single compact noinline kernel for max ILP. */
__attribute__((noinline))
static void p256_jac_dbl_pub(p256_jac_t *p) {
    uint64_t delta[4], gamma[4], beta[4], alpha[4], t1[4], t2[4], b4[4], b8[4], g2[4];

    p256_pub_fp_sqr_in(delta, p->z);
    p256_pub_fp_sqr_in(gamma, p->y);
    p256_pub_fp_mul_in(beta, p->x, gamma);

    p256_pub_fp_sub(t1, p->x, delta);
    p256_pub_fp_add(t2, p->x, delta);
    p256_pub_fp_mul_in(alpha, t1, t2);
    p256_pub_fp_add(t1, alpha, alpha);
    p256_pub_fp_add(alpha, t1, alpha);

    p256_pub_fp_add(b4, beta, beta);
    p256_pub_fp_add(b4, b4, b4);
    p256_pub_fp_add(b8, b4, b4);

    /* Z3 = (Y + Z)^2 - gamma - delta (compute before overwriting Y/Z) */
    p256_pub_fp_add(t1, p->y, p->z);
    p256_pub_fp_sqr_in(t2, t1);
    p256_pub_fp_sub(t2, t2, gamma);
    p256_pub_fp_sub(p->z, t2, delta);

    /* X3 = alpha^2 - 8*beta */
    p256_pub_fp_sqr_in(t1, alpha);
    p256_pub_fp_sub(p->x, t1, b8);

    /* Y3 = alpha * (4*beta - X3) - 8*gamma^2 */
    p256_pub_fp_sub(t1, b4, p->x);
    p256_pub_fp_mul_in(p->y, alpha, t1);
    p256_pub_fp_sqr_in(g2, gamma);
    p256_pub_fp_add(g2, g2, g2);
    p256_pub_fp_add(g2, g2, g2);
    p256_pub_fp_add(g2, g2, g2);
    p256_pub_fp_sub(p->y, p->y, g2);
}

/* madd-2007-bl (Jacobian + Affine, Z2 = 1): 7M + 4S with complete edge-case handling. */
__attribute__((noinline))
static void p256_jac_madd_pub(p256_jac_t *p, const uint64_t qx[4], const uint64_t qy[4]) {
    if (p256_is_zero(p->z)) {
        p256_copy(p->x, qx);
        p256_copy(p->y, qy);
        p->z[0] = SFJ_P256_R_MONT_0;
        p->z[1] = SFJ_P256_R_MONT_1;
        p->z[2] = SFJ_P256_R_MONT_2;
        p->z[3] = SFJ_P256_R_MONT_3;
        return;
    }

    uint64_t z1z1[4], u2[4], s2[4], h[4], rr[4];
    p256_pub_fp_sqr_in(z1z1, p->z);
    p256_pub_fp_mul_in(u2, qx, z1z1);
    p256_pub_fp_mul_in(s2, qy, p->z);
    p256_pub_fp_mul_in(s2, s2, z1z1);

    p256_pub_fp_sub(h, u2, p->x);
    p256_pub_fp_sub(rr, s2, p->y);

    if (p256_is_zero(h)) {
        if (p256_is_zero(rr)) {
            p256_jac_dbl_pub(p);
        } else {
            memset(p, 0, sizeof(*p));
        }
        return;
    }

    uint64_t hh[4], i[4], j[4], r[4], v[4], t1[4], t2[4];
    p256_pub_fp_sqr_in(hh, h);
    p256_pub_fp_add(i, hh, hh);
    p256_pub_fp_add(i, i, i);
    p256_pub_fp_mul_in(j, h, i);
    p256_pub_fp_add(r, rr, rr);
    p256_pub_fp_mul_in(v, p->x, i);

    p256_pub_fp_sqr_in(t1, r);
    p256_pub_fp_sub(t1, t1, j);
    p256_pub_fp_add(t2, v, v);
    p256_pub_fp_sub(p->x, t1, t2);

    p256_pub_fp_sub(t1, v, p->x);
    p256_pub_fp_mul_in(t2, r, t1);
    p256_pub_fp_mul_in(t1, p->y, j);
    p256_pub_fp_add(t1, t1, t1);
    p256_pub_fp_sub(p->y, t2, t1);

    p256_pub_fp_add(t1, p->z, h);
    p256_pub_fp_sqr_in(t2, t1);
    p256_pub_fp_sub(t2, t2, z1z1);
    p256_pub_fp_sub(p->z, t2, hh);
}

/* Build 8 true-affine Montgomery odd multiples [Q, 3Q, ..., 15Q] using Co-Z ZADDU + 1 Z_global^-1. */
static int p256_build_q_table_pub(p256_aff_t qtbl[8], const uint64_t qx[4], const uint64_t qy[4]) {
    static const uint64_t r_mont[4] = {
        SFJ_P256_R_MONT_0, SFJ_P256_R_MONT_1, SFJ_P256_R_MONT_2, SFJ_P256_R_MONT_3
    };
    uint64_t zr[8][4];

    p256_copy(qtbl[0].x, qx);
    p256_copy(qtbl[0].y, qy);

    /* Compute 2Q from affine Q (Z = 1): 2M + 4S */
    uint64_t gamma[4], beta[4], x2[4], alpha[4], zd[4], b4[4], b8[4], xd[4], yd[4], t1[4], g2[4];
    p256_pub_fp_sqr(gamma, qy);
    p256_pub_fp_mul(beta, qx, gamma);
    p256_pub_fp_sqr(x2, qx);
    p256_pub_fp_sub(alpha, x2, r_mont);
    p256_pub_fp_add(t1, alpha, alpha);
    p256_pub_fp_add(alpha, t1, alpha);
    p256_pub_fp_add(zd, qy, qy);
    if (p256_is_zero(zd)) {
        return 0;
    }

    p256_pub_fp_add(b4, beta, beta);
    p256_pub_fp_add(b4, b4, b4);
    p256_pub_fp_add(b8, b4, b4);
    p256_pub_fp_sqr(t1, alpha);
    p256_pub_fp_sub(xd, t1, b8);
    p256_pub_fp_sqr(g2, gamma);
    p256_pub_fp_add(g2, g2, g2);
    p256_pub_fp_add(g2, g2, g2);
    p256_pub_fp_add(g2, g2, g2);
    p256_pub_fp_sub(t1, b4, xd);
    p256_pub_fp_mul(yd, alpha, t1);
    p256_pub_fp_sub(yd, yd, g2);

    /* Rescale Q to Z = zd so P and D share Z = zd */
    uint64_t zd2[4], zd3[4], xp[4], yp[4], z_acc[4];
    p256_pub_fp_sqr(zd2, zd);
    p256_pub_fp_mul(zd3, zd2, zd);
    p256_pub_fp_mul(xp, qx, zd2);
    p256_pub_fp_mul(yp, qy, zd3);
    p256_copy(z_acc, zd);

    for (int i = 1; i < 8; i++) {
        uint64_t h[4], r[4], hh[4], ud[4], up[4], hhh[4], sd[4], xn[4], yn[4], t2[4];
        p256_pub_fp_sub(h, xp, xd);
        if (p256_is_zero(h)) {
            return 0;
        }
        p256_copy(zr[i], h);
        p256_pub_fp_sub(r, yp, yd);
        p256_pub_fp_sqr(hh, h);
        p256_pub_fp_mul(ud, xd, hh);
        p256_pub_fp_mul(up, xp, hh);
        p256_pub_fp_sub(hhh, up, ud);
        p256_pub_fp_mul(sd, yd, hhh);
        p256_pub_fp_sqr(t1, r);
        p256_pub_fp_add(t2, ud, up);
        p256_pub_fp_sub(xn, t1, t2);
        p256_pub_fp_sub(t1, ud, xn);
        p256_pub_fp_mul(t2, r, t1);
        p256_pub_fp_sub(yn, t2, sd);

        p256_copy(qtbl[i].x, xn);
        p256_copy(qtbl[i].y, yn);
        p256_copy(xd, ud); p256_copy(yd, sd);
        p256_copy(xp, xn); p256_copy(yp, yn);
        p256_pub_fp_mul(z_acc, z_acc, h);
    }

    if (p256_is_zero(z_acc)) {
        return 0;
    }

    uint64_t z_std[4], z_inv_std[4], z_inv[4];
    p256_pub_fp_from_mont(z_std, z_acc);
    p256_pub_modinv_var(
        z_inv_std, z_std,
        (int64_t)SFJ_P256_PM62_0, (int64_t)SFJ_P256_PM62_1,
        (int64_t)SFJ_P256_PM62_2, (int64_t)SFJ_P256_PM62_3,
        (int64_t)SFJ_P256_PM62_4, SFJ_P256_P_INV62);
    p256_pub_fp_to_mont(z_inv, z_inv_std);

    for (int i = 7; i >= 1; i--) {
        uint64_t inv2[4], inv3[4];
        p256_pub_fp_sqr(inv2, z_inv);
        p256_pub_fp_mul(inv3, inv2, z_inv);
        p256_pub_fp_mul(qtbl[i].x, qtbl[i].x, inv2);
        p256_pub_fp_mul(qtbl[i].y, qtbl[i].y, inv3);
        if (i > 1) {
            p256_pub_fp_mul(z_inv, z_inv, zr[i]);
        }
    }
    return 1;
}

/* Convert 256-bit scalar u to wNAF of width w (skipping w bits on nonzero digits). */
static int p256_wnaf_encode(int16_t out[257], const uint64_t u[4], int w) {
    uint64_t t[5] = { u[0], u[1], u[2], u[3], 0ULL };
    const uint64_t mask = (1ULL << w) - 1ULL;
    const int64_t half  = 1LL << (w - 1);
    const int64_t modw  = 1LL << w;
    int top = 0;

    memset(out, 0, 257U * sizeof(int16_t));

    int i = 0;
    while ((t[0] | t[1] | t[2] | t[3] | t[4]) != 0ULL) {
        if (t[0] & 1ULL) {
            int64_t d = (int64_t)(t[0] & mask);
            if (d >= half) {
                d -= modw;
                uint64_t add = (uint64_t)(-d);
                p256_carry_t c = 0;
                t[0] = P256_ADDC64(t[0], add, 0, &c);
                t[1] = P256_ADDC64(t[1], 0ULL, c, &c);
                t[2] = P256_ADDC64(t[2], 0ULL, c, &c);
                t[3] = P256_ADDC64(t[3], 0ULL, c, &c);
                t[4] += (uint64_t)c;
            } else {
                t[0] -= (uint64_t)d;
            }
            out[i] = (int16_t)d;
            top = i + 1;

            int rw = w, lw = 64 - w;
            t[0] = (t[0] >> rw) | (t[1] << lw);
            t[1] = (t[1] >> rw) | (t[2] << lw);
            t[2] = (t[2] >> rw) | (t[3] << lw);
            t[3] = (t[3] >> rw) | (t[4] << lw);
            t[4] >>= rw;
            i += w;
        } else {
            int tz = (t[0] == 0ULL) ? 63 : __builtin_ctzll(t[0]);
            if (tz > 63) tz = 63;
            int lt = 64 - tz;
            t[0] = (t[0] >> tz) | (t[1] << lt);
            t[1] = (t[1] >> tz) | (t[2] << lt);
            t[2] = (t[2] >> tz) | (t[3] << lt);
            t[3] = (t[3] >> tz) | (t[4] << lt);
            t[4] >>= tz;
            i += tz;
        }
    }
    return top;
}

static int p256_is_on_curve_mont(const uint64_t xm[4], const uint64_t ym[4]) {
    static const uint64_t bm[4] = {
        SFJ_P256_B_MONT_0, SFJ_P256_B_MONT_1, SFJ_P256_B_MONT_2, SFJ_P256_B_MONT_3
    };
    uint64_t lhs[4], x2[4], x3[4], x3m[4], rhs[4];
    p256_pub_fp_sqr(lhs, ym);
    p256_pub_fp_sqr(x2, xm);
    p256_pub_fp_mul(x3, x2, xm);
    p256_pub_fp_add(x3m, xm, xm);
    p256_pub_fp_add(x3m, x3m, xm);
    p256_pub_fp_sub(rhs, x3, x3m);
    p256_pub_fp_add(rhs, rhs, bm);
    return p256_eq(lhs, rhs);
}

/* ============================================================================
 * Exported Public Entrypoint 1: sfj_p256_verify_arm
 * ============================================================================ */

SFJ_HIDDEN int32_t sfj_p256_verify_arm(const struct sfj_verify_v1 *in) {
    if (in == NULL) {
        return SFJ_ERROR;
    }
    if (in->abi != SFJ_ABI_V1 || in->suite != SFJ_P256_ECDSA) {
        return SFJ_ERROR;
    }

    uint64_t r[4], s[4];
    p256_load_be32(r, in->sig_rs_be);
    p256_load_be32(s, in->sig_rs_be + 32);
    if (p256_is_zero(r) ||
        !p256_lt(r, SFJ_P256_N0, SFJ_P256_N1, SFJ_P256_N2, SFJ_P256_N3)) {
        return SFJ_INVALID;
    }
    if (p256_is_zero(s) ||
        !p256_lt(s, SFJ_P256_N0, SFJ_P256_N1, SFJ_P256_N2, SFJ_P256_N3)) {
        return SFJ_INVALID;
    }

    uint64_t qx[4], qy[4], qxm[4], qym[4];
    p256_load_be32(qx, in->public_xy_be);
    p256_load_be32(qy, in->public_xy_be + 32);
    if (!p256_lt(qx, SFJ_P256_P0, SFJ_P256_P1, SFJ_P256_P2, SFJ_P256_P3) ||
        !p256_lt(qy, SFJ_P256_P0, SFJ_P256_P1, SFJ_P256_P2, SFJ_P256_P3)) {
        return SFJ_INVALID;
    }
    p256_pub_fp_to_mont(qxm, qx);
    p256_pub_fp_to_mont(qym, qy);
    if (!p256_is_on_curve_mont(qxm, qym)) {
        return SFJ_INVALID;
    }

    uint64_t z_raw[4], z[4], w[4], u1[4], u2[4];
    p256_load_be32(z_raw, in->digest_or_challenge);
    sfj_u256_t zv = sfj_p256_fn_sub_n_if_ge_val(z_raw[0], z_raw[1], z_raw[2], z_raw[3], 0ULL);
    z[0] = zv.v0; z[1] = zv.v1; z[2] = zv.v2; z[3] = zv.v3;

    p256_pub_modinv_var(
        w, s,
        (int64_t)SFJ_P256_NM62_0, (int64_t)SFJ_P256_NM62_1,
        (int64_t)SFJ_P256_NM62_2, (int64_t)SFJ_P256_NM62_3,
        (int64_t)SFJ_P256_NM62_4, SFJ_P256_N_INV62);
    sfj_p256_fn_mul_inline(u1, z, w);
    sfj_p256_fn_mul_inline(u2, r, w);

    p256_aff_t qtbl[8];
    if (!p256_build_q_table_pub(qtbl, qxm, qym)) {
        return SFJ_INVALID;
    }

    int16_t naf1[257], naf2[257];
    int top1 = p256_wnaf_encode(naf1, u1, (int)SFJ_P256_PUB_WNAF_WIDTH);
    int top2 = p256_wnaf_encode(naf2, u2, 5);
    int top = (top1 > top2) ? top1 : top2;

    p256_jac_t acc;
    memset(&acc, 0, sizeof(acc));

    for (int i = top - 1; i >= 0; i--) {
        if (!p256_is_zero(acc.z)) {
            p256_jac_dbl_pub(&acc);
        }
        int16_t d1 = naf1[i];
        if (d1 != 0) {
            int neg = (d1 < 0);
            uint32_t idx = (uint32_t)((neg ? -d1 : d1) - 1) >> 1;
            const uint64_t *pt = sfj_p256_precomp_pub_table + ((size_t)idx << 3);
            if (neg) {
                uint64_t ny[4];
                p256_pub_fp_neg(ny, pt + 4);
                p256_jac_madd_pub(&acc, pt, ny);
            } else {
                p256_jac_madd_pub(&acc, pt, pt + 4);
            }
        }
        int16_t d2 = naf2[i];
        if (d2 != 0) {
            int neg = (d2 < 0);
            uint32_t idx = (uint32_t)((neg ? -d2 : d2) - 1) >> 1;
            if (neg) {
                uint64_t ny[4];
                p256_pub_fp_neg(ny, qtbl[idx].y);
                p256_jac_madd_pub(&acc, qtbl[idx].x, ny);
            } else {
                p256_jac_madd_pub(&acc, qtbl[idx].x, qtbl[idx].y);
            }
        }
    }

    if (p256_is_zero(acc.z)) {
        return SFJ_INVALID;
    }

    uint64_t z2[4], r_mont[4], rz2[4];
    p256_pub_fp_sqr(z2, acc.z);
    p256_pub_fp_to_mont(r_mont, r);
    p256_pub_fp_mul(rz2, r_mont, z2);
    if (p256_eq(acc.x, rz2)) {
        return SFJ_OK;
    }

    if (p256_lt(r, SFJ_P256_P_MINUS_N_0, SFJ_P256_P_MINUS_N_1,
                SFJ_P256_P_MINUS_N_2, SFJ_P256_P_MINUS_N_3)) {
        p256_carry_t c = 0;
        uint64_t rn[4], rn_mont[4], rnz2[4];
        rn[0] = P256_ADDC64(r[0], SFJ_P256_N0, 0, &c);
        rn[1] = P256_ADDC64(r[1], SFJ_P256_N1, c, &c);
        rn[2] = P256_ADDC64(r[2], SFJ_P256_N2, c, &c);
        rn[3] = P256_ADDC64(r[3], SFJ_P256_N3, c, &c);
        p256_pub_fp_to_mont(rn_mont, rn);
        p256_pub_fp_mul(rnz2, rn_mont, z2);
        if (p256_eq(acc.x, rnz2)) {
            return SFJ_OK;
        }
    }

    return SFJ_INVALID;
}

/* ============================================================================
 * Exported Public Entrypoint 2: sfj_p256_pub_decompress_arm
 * ============================================================================ */

static void p256_pub_fp_sqr_n(uint64_t a[4], int n) {
    for (int i = 0; i < n; i++) {
        p256_pub_fp_sqr(a, a);
    }
}

static int p256_pub_fp_sqrt_mont(uint64_t out[4], const uint64_t am[4]) {
    uint64_t x2[4], x4[4], x8[4], x16[4], x32[4], y[4], chk[4];

    p256_pub_fp_sqr(x2, am);   p256_pub_fp_mul(x2, x2, am);
    p256_copy(x4, x2);         p256_pub_fp_sqr_n(x4, 2);   p256_pub_fp_mul(x4, x4, x2);
    p256_copy(x8, x4);         p256_pub_fp_sqr_n(x8, 4);   p256_pub_fp_mul(x8, x8, x4);
    p256_copy(x16, x8);        p256_pub_fp_sqr_n(x16, 8);  p256_pub_fp_mul(x16, x16, x8);
    p256_copy(x32, x16);       p256_pub_fp_sqr_n(x32, 16); p256_pub_fp_mul(x32, x32, x16);

    p256_copy(y, x32);         p256_pub_fp_sqr_n(y, 32);   p256_pub_fp_mul(y, y, am);
    p256_pub_fp_sqr_n(y, 96);  p256_pub_fp_mul(y, y, am);
    p256_pub_fp_sqr_n(y, 94);

    p256_pub_fp_sqr(chk, y);
    if (!p256_eq(chk, am)) {
        return 0;
    }
    p256_copy(out, y);
    return 1;
}

SFJ_HIDDEN int32_t sfj_p256_pub_decompress_arm(uint8_t out_xy_be[64], const uint8_t comp33[33]) {
    if (out_xy_be == NULL || comp33 == NULL) {
        return SFJ_ERROR;
    }
    uint8_t tag = comp33[0];
    if (tag != 0x02U && tag != 0x03U) {
        memset(out_xy_be, 0, 64U);
        return SFJ_INVALID;
    }

    uint64_t x[4];
    p256_load_be32(x, comp33 + 1);
    if (!p256_lt(x, SFJ_P256_P0, SFJ_P256_P1, SFJ_P256_P2, SFJ_P256_P3)) {
        memset(out_xy_be, 0, 64U);
        return SFJ_INVALID;
    }

    static const uint64_t bm[4] = {
        SFJ_P256_B_MONT_0, SFJ_P256_B_MONT_1, SFJ_P256_B_MONT_2, SFJ_P256_B_MONT_3
    };
    uint64_t xm[4], x2[4], x3[4], x3m[4], rhs[4], ym[4], y[4];
    p256_pub_fp_to_mont(xm, x);
    p256_pub_fp_sqr(x2, xm);
    p256_pub_fp_mul(x3, x2, xm);
    p256_pub_fp_add(x3m, xm, xm);
    p256_pub_fp_add(x3m, x3m, xm);
    p256_pub_fp_sub(rhs, x3, x3m);
    p256_pub_fp_add(rhs, rhs, bm);

    if (!p256_pub_fp_sqrt_mont(ym, rhs)) {
        memset(out_xy_be, 0, 64U);
        return SFJ_INVALID;
    }

    p256_pub_fp_from_mont(y, ym);
    uint64_t want_odd = (uint64_t)(tag & 1U);
    if ((y[0] & 1ULL) != want_odd) {
        p256_pub_fp_neg(y, y);
    }

    memcpy(out_xy_be, comp33 + 1, 32U);
    p256_store_be32(out_xy_be + 32, y);
    return SFJ_OK;
}
