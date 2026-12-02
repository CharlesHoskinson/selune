/*
 * Silverfire AArch64 Public secp256k1 Verification & Decompression TU
 *
 * Strictly separate from secp256k1_point_ct.c and sf_precomp_secp_ct.c:
 * linked into verify-only workers (selune_mcw) with ZERO secret signing code
 * and ZERO CT comb table symbols.
 *
 * Single-TU static inline over csrc/aarch64/secp256k1_field.h:
 * - Lazy 4x64 [0, 2^256) internal Fp arithmetic (canonicalized at checks/ABI)
 * - Fast variable-time 62-bit SafeGCD (strictly static inside this public TU)
 * - 4-way GLV endomorphism (lambda, beta) splitting u1, u2 into 128-bit halves
 * - Precomputed w=13 G & phi(G) tables (192 KiB, passed via g_tbl)
 * - True zero-inversion Global-Z effective-affine w=5 Q-table ([Q..15Q]) + phi(Q)
 * - Jacobian a=0 doubling (3M+4S) & madd-2004-hmv (8M+3S / 9M+3S zscaled)
 * - Projective ECDSA check X == r*Z^2 (and r+n < p), rejecting infinity/degenerate
 * - BIP-340 Schnorr verify (X == r_x*Z^2 first, then single var-time Z^-1 for even Y)
 * - Public point decompression (x^3 + 7)^((p+1)/4) with parity selection
 */

#define SFJ_SECP_PUB_ONLY 1
#include "sf_precomp_secp.h"
#include "secp256k1_field.h"

/* secp256k1 prime p, order n, half_n, p - n, and GLV constants */
static const uint64_t K1_P[4] = {
    0xfffffffefffffc2fULL, 0xffffffffffffffffULL,
    0xffffffffffffffffULL, 0xffffffffffffffffULL
};

static const uint64_t K1_N[4] = {
    0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL,
    0xfffffffffffffffeULL, 0xffffffffffffffffULL
};

static const uint64_t K1_HALF_N[4] = {
    0xdfe92f46681b20a0ULL, 0x5d576e7357a4501dULL,
    0xffffffffffffffffULL, 0x7fffffffffffffffULL
};

/* p - n = 0x1_4551231950b75fc4_402da1722fc9baee */
static const uint64_t K1_P_MINUS_N[4] = {
    0x402da1722fc9baeeULL, 0x4551231950b75fc4ULL,
    0x0000000000000001ULL, 0x0000000000000000ULL
};

static const uint64_t K1_BETA[4] = {
    0xc1396c28719501eeULL, 0x9cf0497512f58995ULL,
    0x6e64479eac3434e9ULL, 0x7ae96a2b657c0710ULL
};

static const uint64_t K1_LAMBDA[4] = {
    0xdf02967c1b23bd72ULL, 0x122e22ea20816678ULL,
    0xa5261c028812645aULL, 0x5363ad4cc05c30e0ULL
};

static const uint64_t K1_GLV_MB1[4] = {
    0x6f547fa90abfe4c3ULL, 0xe4437ed6010e8828ULL, 0ULL, 0ULL
};

static const uint64_t K1_GLV_B2[4] = {
    0xe86c90e49284eb15ULL, 0x3086d221a7d46bcdULL, 0ULL, 0ULL
};

static const uint64_t K1_GLV_G1[4] = {
    0xe893209a45dbb031ULL, 0x3daa8a1471e8ca7fULL,
    0xe86c90e49284eb15ULL, 0x3086d221a7d46bcdULL
};

static const uint64_t K1_GLV_G2[4] = {
    0x1571b4ae8ac47f71ULL, 0x221208ac9df506c6ULL,
    0x6f547fa90abfe4c4ULL, 0xe4437ed6010e8828ULL
};

#if defined(__GNUC__) || defined(__clang__)
#define PUB_INLINE static inline __attribute__((always_inline))
#define PUB_NOINLINE static __attribute__((noinline))
#else
#define PUB_INLINE static inline
#define PUB_NOINLINE static
#endif

#define K1_HALF_P1_0 0xffffffff7ffffe18ULL
#define K1_HALF_P1_1 0xffffffffffffffffULL
#define K1_HALF_P1_2 0xffffffffffffffffULL
#define K1_HALF_P1_3 0x7fffffffffffffffULL

/* =========================================================================
 * Fast Public 4x64 Lazy Fp Arithmetic (values kept in [0, 2^256))
 * ========================================================================= */

PUB_INLINE int pub_u256_lt(const uint64_t a[4], const uint64_t b[4])
{
    if (a[3] != b[3]) return a[3] < b[3];
    if (a[2] != b[2]) return a[2] < b[2];
    if (a[1] != b[1]) return a[1] < b[1];
    return a[0] < b[0];
}

PUB_INLINE int pub_u256_is_zero(const uint64_t a[4])
{
    return (a[0] | a[1] | a[2] | a[3]) == 0ULL;
}

PUB_INLINE void pub_fp_canon(uint64_t r[4])
{
    /* a >= p iff a[3]==~0 && a[2]==~0 && a[1]==~0 && a[0] >= P0 */
    if (__builtin_expect(r[3] == SFJ_K1_P123 && r[2] == SFJ_K1_P123 &&
                         r[1] == SFJ_K1_P123 && r[0] >= SFJ_K1_P0, 0)) {
        r[0] -= SFJ_K1_P0;
        r[1] = 0ULL;
        r[2] = 0ULL;
        r[3] = 0ULL;
    }
}

PUB_INLINE int pub_fp_is_zero(const uint64_t a[4])
{
    uint64_t t[4] = { a[0], a[1], a[2], a[3] };
    pub_fp_canon(t);
    return (t[0] | t[1] | t[2] | t[3]) == 0ULL;
}

PUB_INLINE int pub_fp_eq(const uint64_t a[4], const uint64_t b[4])
{
    uint64_t ta[4] = { a[0], a[1], a[2], a[3] };
    uint64_t tb[4] = { b[0], b[1], b[2], b[3] };
    pub_fp_canon(ta);
    pub_fp_canon(tb);
    return ((ta[0] ^ tb[0]) | (ta[1] ^ tb[1]) |
            (ta[2] ^ tb[2]) | (ta[3] ^ tb[3])) == 0ULL;
}

#if defined(__clang__) && defined(__aarch64__)
#define PUB_HAS_ADDC 1
PUB_INLINE uint64_t pub_addc(uint64_t a, uint64_t b, uint64_t ci, uint64_t *co)
{
    unsigned long c_out;
    unsigned long res = __builtin_addcl((unsigned long)a, (unsigned long)b,
                                        (unsigned long)ci, &c_out);
    *co = (uint64_t)c_out;
    return (uint64_t)res;
}
PUB_INLINE uint64_t pub_subc(uint64_t a, uint64_t b, uint64_t bi, uint64_t *bo)
{
    unsigned long b_out;
    unsigned long res = __builtin_subcl((unsigned long)a, (unsigned long)b,
                                        (unsigned long)bi, &b_out);
    *bo = (uint64_t)b_out;
    return (uint64_t)res;
}
#endif

PUB_INLINE void pub_fp_reduce512(uint64_t out[4], const uint64_t r[8])
{
#ifdef PUB_HAS_ADDC
    sfj_u128_t p4 = (sfj_u128_t)r[4] * SFJ_K1_P_C;
    sfj_u128_t p5 = (sfj_u128_t)r[5] * SFJ_K1_P_C;
    sfj_u128_t p6 = (sfj_u128_t)r[6] * SFJ_K1_P_C;
    sfj_u128_t p7 = (sfj_u128_t)r[7] * SFJ_K1_P_C;

    uint64_t c = 0, c2 = 0;
    uint64_t s0 = pub_addc(r[0], (uint64_t)p4, 0, &c);
    uint64_t s1 = pub_addc(r[1], (uint64_t)p5, c, &c);
    uint64_t s2 = pub_addc(r[2], (uint64_t)p6, c, &c);
    uint64_t s3 = pub_addc(r[3], (uint64_t)p7, c, &c);
    uint64_t s4 = c;

    s1 = pub_addc(s1, (uint64_t)(p4 >> 64), 0, &c);
    s2 = pub_addc(s2, (uint64_t)(p5 >> 64), c, &c);
    s3 = pub_addc(s3, (uint64_t)(p6 >> 64), c, &c);
    s4 = pub_addc(s4, (uint64_t)(p7 >> 64), c, &c);

    sfj_u128_t q4 = (sfj_u128_t)s4 * SFJ_K1_P_C;
    uint64_t t0 = pub_addc(s0, (uint64_t)q4, 0, &c2);
    uint64_t t1 = pub_addc(s1, (uint64_t)(q4 >> 64), c2, &c2);
    uint64_t t2 = pub_addc(s2, 0ULL, c2, &c2);
    uint64_t t3 = pub_addc(s3, 0ULL, c2, &c2);

    if (__builtin_expect(c2 != 0ULL, 0)) {
        t0 = pub_addc(t0, SFJ_K1_P_C, 0, &c);
        t1 += c;
    }
    out[0] = t0; out[1] = t1; out[2] = t2; out[3] = t3;
#else
    sfj_u128_t acc = (sfj_u128_t)r[0] + (sfj_u128_t)r[4] * SFJ_K1_P_C;
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[1] + (sfj_u128_t)r[5] * SFJ_K1_P_C;
    uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[2] + (sfj_u128_t)r[6] * SFJ_K1_P_C;
    uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3] + (sfj_u128_t)r[7] * SFJ_K1_P_C;
    uint64_t s3 = (uint64_t)acc;
    uint64_t s4 = (uint64_t)(acc >> 64);

    sfj_u128_t p4 = (sfj_u128_t)s4 * SFJ_K1_P_C;
    acc = (sfj_u128_t)s0 + (uint64_t)p4;
    uint64_t t0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1 + (uint64_t)(p4 >> 64);
    uint64_t t1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2;
    uint64_t t2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3;
    uint64_t t3 = (uint64_t)acc;
    uint64_t c2 = (uint64_t)(acc >> 64);

    if (__builtin_expect(c2 != 0ULL, 0)) {
        acc = (sfj_u128_t)t0 + SFJ_K1_P_C;
        t0 = (uint64_t)acc;
        t1 += (uint64_t)(acc >> 64);
    }
    out[0] = t0; out[1] = t1; out[2] = t2; out[3] = t3;
#endif
}

/* Row-wise 4x64 multiply -> 512-bit product + lazy secp256k1 reduction */
PUB_INLINE void pub_fp_mul(uint64_t out[4],
                           const uint64_t a[4],
                           const uint64_t b[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
    uint64_t r[8];
#ifdef PUB_HAS_ADDC
    uint64_t c;
    sfj_u128_t p0, p1, p2, p3;

    /* Row 0 */
    p0 = (sfj_u128_t)a0 * b0; p1 = (sfj_u128_t)a0 * b1;
    p2 = (sfj_u128_t)a0 * b2; p3 = (sfj_u128_t)a0 * b3;
    r[0] = (uint64_t)p0;
    r[1] = pub_addc((uint64_t)(p0 >> 64), (uint64_t)p1, 0, &c);
    r[2] = pub_addc((uint64_t)(p1 >> 64), (uint64_t)p2, c, &c);
    r[3] = pub_addc((uint64_t)(p2 >> 64), (uint64_t)p3, c, &c);
    r[4] = (uint64_t)(p3 >> 64) + c;

    /* Row 1 */
    p0 = (sfj_u128_t)a1 * b0; p1 = (sfj_u128_t)a1 * b1;
    p2 = (sfj_u128_t)a1 * b2; p3 = (sfj_u128_t)a1 * b3;
    r[1] = pub_addc(r[1], (uint64_t)p0, 0, &c);
    r[2] = pub_addc(r[2], (uint64_t)p1, c, &c);
    r[3] = pub_addc(r[3], (uint64_t)p2, c, &c);
    r[4] = pub_addc(r[4], (uint64_t)p3, c, &c);
    r[5] = c;
    r[2] = pub_addc(r[2], (uint64_t)(p0 >> 64), 0, &c);
    r[3] = pub_addc(r[3], (uint64_t)(p1 >> 64), c, &c);
    r[4] = pub_addc(r[4], (uint64_t)(p2 >> 64), c, &c);
    r[5] = pub_addc(r[5], (uint64_t)(p3 >> 64), c, &c);

    /* Row 2 */
    p0 = (sfj_u128_t)a2 * b0; p1 = (sfj_u128_t)a2 * b1;
    p2 = (sfj_u128_t)a2 * b2; p3 = (sfj_u128_t)a2 * b3;
    r[2] = pub_addc(r[2], (uint64_t)p0, 0, &c);
    r[3] = pub_addc(r[3], (uint64_t)p1, c, &c);
    r[4] = pub_addc(r[4], (uint64_t)p2, c, &c);
    r[5] = pub_addc(r[5], (uint64_t)p3, c, &c);
    r[6] = c;
    r[3] = pub_addc(r[3], (uint64_t)(p0 >> 64), 0, &c);
    r[4] = pub_addc(r[4], (uint64_t)(p1 >> 64), c, &c);
    r[5] = pub_addc(r[5], (uint64_t)(p2 >> 64), c, &c);
    r[6] = pub_addc(r[6], (uint64_t)(p3 >> 64), c, &c);

    /* Row 3 */
    p0 = (sfj_u128_t)a3 * b0; p1 = (sfj_u128_t)a3 * b1;
    p2 = (sfj_u128_t)a3 * b2; p3 = (sfj_u128_t)a3 * b3;
    r[3] = pub_addc(r[3], (uint64_t)p0, 0, &c);
    r[4] = pub_addc(r[4], (uint64_t)p1, c, &c);
    r[5] = pub_addc(r[5], (uint64_t)p2, c, &c);
    r[6] = pub_addc(r[6], (uint64_t)p3, c, &c);
    r[7] = c;
    r[4] = pub_addc(r[4], (uint64_t)(p0 >> 64), 0, &c);
    r[5] = pub_addc(r[5], (uint64_t)(p1 >> 64), c, &c);
    r[6] = pub_addc(r[6], (uint64_t)(p2 >> 64), c, &c);
    r[7] = pub_addc(r[7], (uint64_t)(p3 >> 64), c, &c);
#else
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
#endif
    pub_fp_reduce512(out, r);
}

PUB_INLINE void pub_fp_sqr(uint64_t out[4], const uint64_t a[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t r[8];
#ifdef PUB_HAS_ADDC
    uint64_t c;
    sfj_u128_t p01 = (sfj_u128_t)a0 * a1;
    sfj_u128_t p02 = (sfj_u128_t)a0 * a2;
    sfj_u128_t p03 = (sfj_u128_t)a0 * a3;
    sfj_u128_t p12 = (sfj_u128_t)a1 * a2;
    sfj_u128_t p13 = (sfj_u128_t)a1 * a3;
    sfj_u128_t p23 = (sfj_u128_t)a2 * a3;

    r[1] = (uint64_t)p01;
    r[2] = pub_addc((uint64_t)(p01 >> 64), (uint64_t)p02, 0, &c);
    r[3] = pub_addc((uint64_t)(p02 >> 64), (uint64_t)p03, c, &c);
    r[4] = (uint64_t)(p03 >> 64) + c;

    r[3] = pub_addc(r[3], (uint64_t)p12, 0, &c);
    r[4] = pub_addc(r[4], (uint64_t)p13, c, &c);
    r[5] = c;
    r[4] = pub_addc(r[4], (uint64_t)(p12 >> 64), 0, &c);
    r[5] = pub_addc(r[5], (uint64_t)(p13 >> 64), c, &c);

    r[5] = pub_addc(r[5], (uint64_t)p23, 0, &c);
    r[6] = (uint64_t)(p23 >> 64) + c;

    r[7] = r[6] >> 63;
    r[6] = (r[6] << 1) | (r[5] >> 63);
    r[5] = (r[5] << 1) | (r[4] >> 63);
    r[4] = (r[4] << 1) | (r[3] >> 63);
    r[3] = (r[3] << 1) | (r[2] >> 63);
    r[2] = (r[2] << 1) | (r[1] >> 63);
    r[1] = (r[1] << 1);

    sfj_u128_t d0 = (sfj_u128_t)a0 * a0;
    sfj_u128_t d1 = (sfj_u128_t)a1 * a1;
    sfj_u128_t d2 = (sfj_u128_t)a2 * a2;
    sfj_u128_t d3 = (sfj_u128_t)a3 * a3;
    r[0] = (uint64_t)d0;
    r[1] = pub_addc(r[1], (uint64_t)(d0 >> 64), 0, &c);
    r[2] = pub_addc(r[2], (uint64_t)d1, c, &c);
    r[3] = pub_addc(r[3], (uint64_t)(d1 >> 64), c, &c);
    r[4] = pub_addc(r[4], (uint64_t)d2, c, &c);
    r[5] = pub_addc(r[5], (uint64_t)(d2 >> 64), c, &c);
    r[6] = pub_addc(r[6], (uint64_t)d3, c, &c);
    r[7] = r[7] + (uint64_t)(d3 >> 64) + c;
#else
    sfj_u128_t acc;

    acc = (sfj_u128_t)a0 * a1; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * a2; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * a3; r[3] = (uint64_t)acc; r[4] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r[3] + (sfj_u128_t)a1 * a2; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a1 * a3; r[4] = (uint64_t)acc; r[5] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r[5] + (sfj_u128_t)a2 * a3; r[5] = (uint64_t)acc; r[6] = (uint64_t)(acc >> 64);

    r[7] = r[6] >> 63;
    r[6] = (r[6] << 1) | (r[5] >> 63);
    r[5] = (r[5] << 1) | (r[4] >> 63);
    r[4] = (r[4] << 1) | (r[3] >> 63);
    r[3] = (r[3] << 1) | (r[2] >> 63);
    r[2] = (r[2] << 1) | (r[1] >> 63);
    r[1] = (r[1] << 1);

    acc = (sfj_u128_t)a0 * a0; r[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[1];   r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[2] + (sfj_u128_t)a1 * a1; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[3];   r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[4] + (sfj_u128_t)a2 * a2; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[5];   r[5] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[6] + (sfj_u128_t)a3 * a3; r[6] = (uint64_t)acc; acc >>= 64;
    r[7] = r[7] + (uint64_t)acc;
#endif
    pub_fp_reduce512(out, r);
}

PUB_INLINE void pub_fp_add(uint64_t out[4],
                           const uint64_t a[4],
                           const uint64_t b[4])
{
#ifdef PUB_HAS_ADDC
    uint64_t c0, c1;
    uint64_t s0 = pub_addc(a[0], b[0], 0, &c0);
    uint64_t s1 = pub_addc(a[1], b[1], c0, &c0);
    uint64_t s2 = pub_addc(a[2], b[2], c0, &c0);
    uint64_t s3 = pub_addc(a[3], b[3], c0, &c0);
    uint64_t m0 = 0ULL - c0;
    s0 = pub_addc(s0, SFJ_K1_P_C & m0, 0, &c1);
    s1 = pub_addc(s1, 0ULL, c1, &c1);
    s2 = pub_addc(s2, 0ULL, c1, &c1);
    s3 = pub_addc(s3, 0ULL, c1, &c1);
    s0 += SFJ_K1_P_C & (0ULL - c1);
    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
#else
    sfj_u128_t acc = (sfj_u128_t)a[0] + b[0];
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[1] + b[1]; uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[2] + b[2]; uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[3] + b[3]; uint64_t s3 = (uint64_t)acc;
    uint64_t c0 = (uint64_t)(acc >> 64);

    uint64_t m0 = 0ULL - c0;
    acc = (sfj_u128_t)s0 + (SFJ_K1_P_C & m0); s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1; s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2; s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3; s3 = (uint64_t)acc;
    uint64_t c1 = (uint64_t)(acc >> 64);
    s0 += SFJ_K1_P_C & (0ULL - c1);

    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
#endif
}

PUB_INLINE void pub_fp_sub(uint64_t out[4],
                           const uint64_t a[4],
                           const uint64_t b[4])
{
#ifdef PUB_HAS_ADDC
    uint64_t b0, b1;
    uint64_t d0 = pub_subc(a[0], b[0], 0, &b0);
    uint64_t d1 = pub_subc(a[1], b[1], b0, &b0);
    uint64_t d2 = pub_subc(a[2], b[2], b0, &b0);
    uint64_t d3 = pub_subc(a[3], b[3], b0, &b0);
    uint64_t m0 = 0ULL - b0;
    d0 = pub_subc(d0, SFJ_K1_P_C & m0, 0, &b1);
    d1 = pub_subc(d1, 0ULL, b1, &b1);
    d2 = pub_subc(d2, 0ULL, b1, &b1);
    d3 = pub_subc(d3, 0ULL, b1, &b1);
    d0 -= SFJ_K1_P_C & (0ULL - b1);
    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
#else
    sfj_u128_t acc = (sfj_u128_t)a[0] - b[0];
    uint64_t d0 = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[1] - b[1] - bw; uint64_t d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[2] - b[2] - bw; uint64_t d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[3] - b[3] - bw; uint64_t d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    uint64_t m0 = 0ULL - bw;
    acc = (sfj_u128_t)d0 - (SFJ_K1_P_C & m0); d0 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d1 - bw; d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d2 - bw; d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d3 - bw; d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    d0 -= SFJ_K1_P_C & (0ULL - bw);

    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
#endif
}

PUB_INLINE void pub_fp_neg_canon(uint64_t out[4], const uint64_t a[4])
{
    /* Fast negation for canonical non-zero a in (0, p): out = p - a */
    sfj_u128_t acc = (sfj_u128_t)SFJ_K1_P0 - a[0];
    uint64_t d0 = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)SFJ_K1_P123 - a[1] - bw; uint64_t d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)SFJ_K1_P123 - a[2] - bw; uint64_t d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    uint64_t d3 = SFJ_K1_P123 - a[3] - bw;
    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
}

PUB_INLINE void pub_fp_neg(uint64_t out[4], const uint64_t a[4])
{
    uint64_t ac[4] = { a[0], a[1], a[2], a[3] };
    pub_fp_canon(ac);
    if (__builtin_expect(pub_u256_is_zero(ac), 0)) {
        out[0] = 0; out[1] = 0; out[2] = 0; out[3] = 0;
        return;
    }
    pub_fp_neg_canon(out, ac);
}

PUB_INLINE void pub_fp_dbl(uint64_t out[4], const uint64_t a[4])
{
    uint64_t hi = a[3] >> 63;
    uint64_t s3 = (a[3] << 1) | (a[2] >> 63);
    uint64_t s2 = (a[2] << 1) | (a[1] >> 63);
    uint64_t s1 = (a[1] << 1) | (a[0] >> 63);
    uint64_t s0 = (a[0] << 1);
    uint64_t m0 = 0ULL - hi;
    sfj_u128_t acc = (sfj_u128_t)s0 + (SFJ_K1_P_C & m0); s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1; s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2; s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3; s3 = (uint64_t)acc;
    s0 += SFJ_K1_P_C & (0ULL - (uint64_t)(acc >> 64));
    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
}

PUB_INLINE void pub_fp_half(uint64_t out[4], const uint64_t a[4])
{
    uint64_t odd = 0ULL - (a[0] & 1ULL);
    uint64_t s0 = (a[0] >> 1) | (a[1] << 63);
    uint64_t s1 = (a[1] >> 1) | (a[2] << 63);
    uint64_t s2 = (a[2] >> 1) | (a[3] << 63);
    uint64_t s3 = (a[3] >> 1);
    sfj_u128_t acc = (sfj_u128_t)s0 + (K1_HALF_P1_0 & odd);
    out[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1 + (K1_HALF_P1_1 & odd);
    out[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2 + (K1_HALF_P1_2 & odd);
    out[2] = (uint64_t)acc; acc >>= 64;
    out[3] = s3 + (K1_HALF_P1_3 & odd) + (uint64_t)acc;
}

PUB_INLINE void pub_fp_mul_small(uint64_t out[4], const uint64_t a[4], uint64_t k)
{
    sfj_u128_t acc = (sfj_u128_t)a[0] * k; uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[1] * k; uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[2] * k; uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[3] * k; uint64_t s3 = (uint64_t)acc;
    uint64_t hi = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)s0 + hi * SFJ_K1_P_C; s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1; s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2; s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3; s3 = (uint64_t)acc;
    s0 += SFJ_K1_P_C & (0ULL - (uint64_t)(acc >> 64));
    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
}

/* =========================================================================
 * Fast Variable-Time 62-bit SafeGCD (STRICTLY PUBLIC — unreachable from CT)
 * ========================================================================= */

typedef struct {
    int64_t u, v, q, r;
} pub_sg_trans_t;

typedef struct {
    int64_t v[5];
} pub_sg_s62_t;

static inline int64_t pub_sg_divsteps_62_var(int64_t eta,
                                             uint64_t f0,
                                             uint64_t g0,
                                             pub_sg_trans_t *t)
{
    uint64_t u = 1, v = 0, q = 0, r = 1;
    uint64_t f = f0, g = g0;
    int i = 62;

    for (;;) {
        int zeros = (g == 0ULL) ? i : __builtin_ctzll(g);
        if (zeros > i) zeros = i;
        g >>= zeros;
        u <<= zeros;
        v <<= zeros;
        eta -= zeros;
        i -= zeros;
        if (i == 0) break;
        if (eta < 0) {
            uint64_t tmp;
            eta = -eta;
            tmp = f; f = g; g = (uint64_t)(-(int64_t)tmp);
            tmp = u; u = q; q = (uint64_t)(-(int64_t)tmp);
            tmp = v; v = r; r = (uint64_t)(-(int64_t)tmp);
        }
        int limit = ((int)eta + 1 > i) ? i : (int)eta + 1;
        uint64_t m = ((~0ULL) >> (64 - limit)) & 63ULL;
        uint64_t w = (f * g * (f * f - 2ULL)) & m;
        g += f * w;
        q += u * w;
        r += v * w;
    }
    t->u = (int64_t)u;
    t->v = (int64_t)v;
    t->q = (int64_t)q;
    t->r = (int64_t)r;
    return eta;
}

static inline void pub_sg_update_de_62(pub_sg_s62_t *d,
                                       pub_sg_s62_t *e,
                                       const pub_sg_trans_t *t,
                                       const int64_t mod[5],
                                       uint64_t modinv62)
{
    const int64_t M62 = (int64_t)SFJ_SG_M62;
    const int64_t u = t->u, v = t->v, q = t->q, r = t->r;
    int64_t d0 = d->v[0], d1 = d->v[1], d2 = d->v[2], d3 = d->v[3], d4 = d->v[4];
    int64_t e0 = e->v[0], e1 = e->v[1], e2 = e->v[2], e3 = e->v[3], e4 = e->v[4];

    int64_t sd = d4 >> 63;
    int64_t se = e4 >> 63;
    int64_t md = (u & sd) + (v & se);
    int64_t me = (q & sd) + (r & se);

    __int128 cd = (__int128)u * d0 + (__int128)v * e0;
    __int128 ce = (__int128)q * d0 + (__int128)r * e0;
    md -= (int64_t)(((modinv62 * (uint64_t)cd) + (uint64_t)md) & SFJ_SG_M62);
    me -= (int64_t)(((modinv62 * (uint64_t)ce) + (uint64_t)me) & SFJ_SG_M62);

    cd += (__int128)mod[0] * md;
    ce += (__int128)mod[0] * me;
    cd >>= 62; ce >>= 62;

    cd += (__int128)u * d1 + (__int128)v * e1 + (__int128)mod[1] * md;
    ce += (__int128)q * d1 + (__int128)r * e1 + (__int128)mod[1] * me;
    d->v[0] = (int64_t)cd & M62; cd >>= 62;
    e->v[0] = (int64_t)ce & M62; ce >>= 62;

    cd += (__int128)u * d2 + (__int128)v * e2 + (__int128)mod[2] * md;
    ce += (__int128)q * d2 + (__int128)r * e2 + (__int128)mod[2] * me;
    d->v[1] = (int64_t)cd & M62; cd >>= 62;
    e->v[1] = (int64_t)ce & M62; ce >>= 62;

    cd += (__int128)u * d3 + (__int128)v * e3 + (__int128)mod[3] * md;
    ce += (__int128)q * d3 + (__int128)r * e3 + (__int128)mod[3] * me;
    d->v[2] = (int64_t)cd & M62; cd >>= 62;
    e->v[2] = (int64_t)ce & M62; ce >>= 62;

    cd += (__int128)u * d4 + (__int128)v * e4 + (__int128)mod[4] * md;
    ce += (__int128)q * d4 + (__int128)r * e4 + (__int128)mod[4] * me;
    d->v[3] = (int64_t)cd & M62; cd >>= 62;
    e->v[3] = (int64_t)ce & M62; ce >>= 62;

    d->v[4] = (int64_t)cd;
    e->v[4] = (int64_t)ce;
}

static inline void pub_sg_update_fg_62(pub_sg_s62_t *f,
                                       pub_sg_s62_t *g,
                                       const pub_sg_trans_t *t)
{
    const int64_t M62 = (int64_t)SFJ_SG_M62;
    const int64_t u = t->u, v = t->v, q = t->q, r = t->r;
    int64_t f0 = f->v[0], f1 = f->v[1], f2 = f->v[2], f3 = f->v[3], f4 = f->v[4];
    int64_t g0 = g->v[0], g1 = g->v[1], g2 = g->v[2], g3 = g->v[3], g4 = g->v[4];

    __int128 cf = (__int128)u * f0 + (__int128)v * g0;
    __int128 cg = (__int128)q * f0 + (__int128)r * g0;
    cf >>= 62; cg >>= 62;

    cf += (__int128)u * f1 + (__int128)v * g1;
    cg += (__int128)q * f1 + (__int128)r * g1;
    f->v[0] = (int64_t)cf & M62; cf >>= 62;
    g->v[0] = (int64_t)cg & M62; cg >>= 62;

    cf += (__int128)u * f2 + (__int128)v * g2;
    cg += (__int128)q * f2 + (__int128)r * g2;
    f->v[1] = (int64_t)cf & M62; cf >>= 62;
    g->v[1] = (int64_t)cg & M62; cg >>= 62;

    cf += (__int128)u * f3 + (__int128)v * g3;
    cg += (__int128)q * f3 + (__int128)r * g3;
    f->v[2] = (int64_t)cf & M62; cf >>= 62;
    g->v[2] = (int64_t)cg & M62; cg >>= 62;

    cf += (__int128)u * f4 + (__int128)v * g4;
    cg += (__int128)q * f4 + (__int128)r * g4;
    f->v[3] = (int64_t)cf & M62; cf >>= 62;
    g->v[3] = (int64_t)cg & M62; cg >>= 62;

    f->v[4] = (int64_t)cf;
    g->v[4] = (int64_t)cg;
}

static void pub_modinv62_var(uint64_t out[4],
                             const uint64_t x[4],
                             const int64_t mod[5],
                             uint64_t modinv62)
{
    if (pub_u256_is_zero(x)) {
        out[0] = 0; out[1] = 0; out[2] = 0; out[3] = 0;
        return;
    }
    pub_sg_s62_t f, g, d, e;
    for (int i = 0; i < 5; ++i) f.v[i] = mod[i];
    g.v[0] = (int64_t)(x[0] & SFJ_SG_M62);
    g.v[1] = (int64_t)(((x[0] >> 62) | (x[1] << 2)) & SFJ_SG_M62);
    g.v[2] = (int64_t)(((x[1] >> 60) | (x[2] << 4)) & SFJ_SG_M62);
    g.v[3] = (int64_t)(((x[2] >> 58) | (x[3] << 6)) & SFJ_SG_M62);
    g.v[4] = (int64_t)(x[3] >> 56);

    d.v[0] = 0; d.v[1] = 0; d.v[2] = 0; d.v[3] = 0; d.v[4] = 0;
    e.v[0] = 1; e.v[1] = 0; e.v[2] = 0; e.v[3] = 0; e.v[4] = 0;
    int64_t eta = -1;

    for (;;) {
        pub_sg_trans_t t;
        eta = pub_sg_divsteps_62_var(eta, (uint64_t)f.v[0], (uint64_t)g.v[0], &t);
        pub_sg_update_de_62(&d, &e, &t, mod, modinv62);
        pub_sg_update_fg_62(&f, &g, &t);
        if ((g.v[0] | g.v[1] | g.v[2] | g.v[3] | g.v[4]) == 0) break;
    }

    const int64_t M62 = (int64_t)SFJ_SG_M62;
    int64_t d0 = d.v[0], d1 = d.v[1], d2 = d.v[2], d3 = d.v[3], d4 = d.v[4];
    if (d4 < 0) {
        d0 += mod[0]; d1 += d0 >> 62; d0 &= M62;
        d1 += mod[1]; d2 += d1 >> 62; d1 &= M62;
        d2 += mod[2]; d3 += d2 >> 62; d2 &= M62;
        d3 += mod[3]; d4 += d3 >> 62; d3 &= M62;
        d4 += mod[4];
    }
    if (f.v[4] < 0) {
        d0 = -d0; d1 = -d1 + (d0 >> 62); d0 &= M62;
        d2 = -d2 + (d1 >> 62); d1 &= M62;
        d3 = -d3 + (d2 >> 62); d2 &= M62;
        d4 = -d4 + (d3 >> 62); d3 &= M62;
    }
    if (d4 < 0) {
        d0 += mod[0]; d1 += d0 >> 62; d0 &= M62;
        d1 += mod[1]; d2 += d1 >> 62; d1 &= M62;
        d2 += mod[2]; d3 += d2 >> 62; d2 &= M62;
        d3 += mod[3]; d4 += d3 >> 62; d3 &= M62;
        d4 += mod[4];
    }

    uint64_t l0 = (uint64_t)d0, l1 = (uint64_t)d1, l2 = (uint64_t)d2;
    uint64_t l3 = (uint64_t)d3, l4 = (uint64_t)d4;
    out[0] = l0 | (l1 << 62);
    out[1] = (l1 >> 2) | (l2 << 60);
    out[2] = (l2 >> 4) | (l3 << 58);
    out[3] = (l3 >> 6) | (l4 << 56);
}

static inline void pub_fn_inv(uint64_t out[4], const uint64_t a[4])
{
    static const int64_t mod_n[5] = {
        (int64_t)SFJ_K1_NM0, (int64_t)SFJ_K1_NM1, (int64_t)SFJ_K1_NM2,
        (int64_t)SFJ_K1_NM3, (int64_t)SFJ_K1_NM4
    };
    uint64_t ac[4] = { a[0], a[1], a[2], a[3] };
    sfj_k1_fn_canon_limbs(ac);
    pub_modinv62_var(out, ac, mod_n, SFJ_K1_NINV62);
}

static inline void pub_fp_inv(uint64_t out[4], const uint64_t a[4])
{
    static const int64_t mod_p[5] = {
        (int64_t)SFJ_K1_PM0, (int64_t)SFJ_K1_PM123, (int64_t)SFJ_K1_PM123,
        (int64_t)SFJ_K1_PM123, (int64_t)SFJ_K1_PM4
    };
    uint64_t ac[4] = { a[0], a[1], a[2], a[3] };
    pub_fp_canon(ac);
    pub_modinv62_var(out, ac, mod_p, SFJ_K1_PINV62);
}

/* =========================================================================
 * GLV Endomorphism Split & 128-bit wNAF Encoder
 * ========================================================================= */

/* Compute rounded ((a * b) + 2^383) >> 384 into out[0..3] (fits in < 2^130). */
static inline void pub_mul_shift_384(uint64_t out[4],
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

    uint64_t rnd = r[5] >> 63;
    acc = (sfj_u128_t)r[6] + rnd;
    out[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r[7];
    out[1] = (uint64_t)acc;
    out[2] = (uint64_t)(acc >> 64);
    out[3] = 0ULL;
    (void)r[0];
}

static inline void pub_fn_neg(uint64_t out[4], const uint64_t a[4])
{
    uint64_t zero[4] = { 0, 0, 0, 0 };
    sfj_k1_fn_sub_inline(out, zero, a);
}

PUB_INLINE void pub_mul_128x128(uint64_t out[4], const uint64_t a[2], const uint64_t b[2])
{
    sfj_u128_t acc = (sfj_u128_t)a[0] * b[0];
    out[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[0] * b[1];
    uint64_t t1 = (uint64_t)acc; uint64_t t2 = (uint64_t)(acc >> 64);
    acc = (sfj_u128_t)t1 + (sfj_u128_t)a[1] * b[0];
    out[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)t2 + (sfj_u128_t)a[1] * b[1];
    out[2] = (uint64_t)acc;
    out[3] = (uint64_t)(acc >> 64);
}

static void pub_glv_split(const uint64_t k[4],
                          int *neg1, uint64_t abs1[2],
                          int *neg2, uint64_t abs2[2])
{
    uint64_t c1[4], c2[4], p1[4], p2[4], r1[4], r2[4], t1[4];
    pub_mul_shift_384(c1, k, K1_GLV_G1);
    pub_mul_shift_384(c2, k, K1_GLV_G2);

    /* c1, c2 < 2^128 and mb1, b2 < 2^128 => products < 2^255 < n directly! */
    pub_mul_128x128(p1, c1, K1_GLV_MB1);
    pub_mul_128x128(p2, c2, K1_GLV_B2);

    if (pub_u256_lt(p1, p2)) {
        /* r2 = p1 - p2 < 0 => neg2 = 1, abs2 = p2 - p1 (< 2^128) */
        *neg2 = 1;
        sfj_u128_t acc = (sfj_u128_t)p2[0] - p1[0];
        abs2[0] = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
        abs2[1] = p2[1] - p1[1] - bw;
        /* r1 = k - (-abs2)*lambda = k + abs2 * lambda (mod n) */
        r2[0] = abs2[0]; r2[1] = abs2[1]; r2[2] = 0; r2[3] = 0;
        sfj_k1_fn_mul_inline(t1, r2, K1_LAMBDA);
        sfj_k1_fn_add_inline(r1, k, t1);
    } else {
        /* r2 = p1 - p2 >= 0 => neg2 = 0, abs2 = p1 - p2 (< 2^128) */
        *neg2 = 0;
        sfj_u128_t acc = (sfj_u128_t)p1[0] - p2[0];
        abs2[0] = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
        abs2[1] = p1[1] - p2[1] - bw;
        /* r1 = k - abs2 * lambda (mod n) */
        r2[0] = abs2[0]; r2[1] = abs2[1]; r2[2] = 0; r2[3] = 0;
        sfj_k1_fn_mul_inline(t1, r2, K1_LAMBDA);
        sfj_k1_fn_sub_inline(r1, k, t1);
    }

    if (pub_u256_lt(K1_HALF_N, r1)) {
        *neg1 = 1;
        pub_fn_neg(r1, r1);
    } else {
        *neg1 = 0;
    }
    abs1[0] = r1[0]; abs1[1] = r1[1];
}

static int pub_wnaf_encode_128(const uint64_t k[2], int w, int16_t out[132])
{
    uint64_t k0 = k[0], k1 = k[1], k2 = 0ULL;
    const int two_w = 1 << w;
    const int half = two_w >> 1;
    const uint64_t mask_w = (uint64_t)(two_w - 1);
    int i = 0;

    while ((k0 | k1 | k2) != 0ULL) {
        if ((k0 & 1ULL) != 0ULL) {
            int d_u = (int)(k0 & mask_w);
            if (d_u >= half) {
                int d = d_u - two_w;
                out[i] = (int16_t)d;
                uint64_t add_v = (uint64_t)(-d);
                uint64_t s0 = k0 + add_v;
                if (s0 < k0) {
                    k1 += 1ULL;
                    if (k1 == 0ULL) k2 += 1ULL;
                }
                k0 = s0;
            } else {
                out[i] = (int16_t)d_u;
                k0 -= (uint64_t)d_u;
            }
        } else {
            out[i] = 0;
        }
        k0 = (k0 >> 1) | (k1 << 63);
        k1 = (k1 >> 1) | (k2 << 63);
        k2 >>= 1;
        ++i;
    }
    return i;
}

/* =========================================================================
 * Jacobian a=0 Doubling (3M+4S), Mixed Add (8M+3S / 9M+3S), Global-Z Q-Table
 * ========================================================================= */

typedef struct {
    uint64_t x[4];
    uint64_t y[4];
    uint64_t z[4];
    int inf;
} pub_jac_t;

PUB_INLINE void pub_jac_set_inf(pub_jac_t *r)
{
    r->x[0] = 0; r->x[1] = 0; r->x[2] = 0; r->x[3] = 0;
    r->y[0] = 1; r->y[1] = 0; r->y[2] = 0; r->y[3] = 0;
    r->z[0] = 0; r->z[1] = 0; r->z[2] = 0; r->z[3] = 0;
    r->inf = 1;
}

/* secp256k1 (a = 0) Jacobian doubling: 3M + 4S with Z3 = Y*Z and L = (3/2)*X^2
 * = X^2 + half(X^2) (zero mul3, zero mul4, zero mul8, zero dbl(Z3), no is_zero(Y)!). */
PUB_INLINE void pub_jac_dbl_body(uint64_t rx[4], uint64_t ry[4], uint64_t rz[4])
{
    uint64_t s[4], l[4], t[4], x2[4], s2[4], l2[4], tmp[4];

    pub_fp_sqr(x2, rx);             /* X^2 (1S) */
    pub_fp_sqr(s, ry);              /* S = Y^2 (2S) */
    pub_fp_mul(t, rx, s);           /* T = X * Y^2 (1M) */
    pub_fp_half(tmp, x2);           /* (1/2) * X^2 */
    pub_fp_add(l, x2, tmp);         /* L = (3/2) * X^2 (ZERO mul!) */
    pub_fp_sqr(l2, l);              /* L^2 (3S) */
    pub_fp_sqr(s2, s);              /* S^2 = Y^4 (4S) */

    pub_fp_mul(rz, ry, rz);         /* Z3 = Y * Z (2M) */
    pub_fp_dbl(tmp, t);             /* 2 * T */
    pub_fp_sub(rx, l2, tmp);        /* X3 = L^2 - 2*T */
    pub_fp_sub(tmp, t, rx);         /* T - X3 */
    pub_fp_mul(ry, l, tmp);         /* L * (T - X3) (3M) */
    pub_fp_sub(ry, ry, s2);         /* Y3 = L*(T - X3) - Y^4 */
}

PUB_NOINLINE void pub_jac_dbl(pub_jac_t *r)
{
    if (__builtin_expect(r->inf, 0)) return;
    pub_jac_dbl_body(r->x, r->y, r->z);
}

/* Fused n consecutive Jacobian doublings: keeps (X, Y, Z) in local regs/frame! */
PUB_NOINLINE void pub_jac_dbl_n(pub_jac_t *r, int n)
{
    if (__builtin_expect(r->inf, 0)) return;
    uint64_t rx[4] = { r->x[0], r->x[1], r->x[2], r->x[3] };
    uint64_t ry[4] = { r->y[0], r->y[1], r->y[2], r->y[3] };
    uint64_t rz[4] = { r->z[0], r->z[1], r->z[2], r->z[3] };
    for (int i = 0; i < n; ++i) {
        pub_jac_dbl_body(rx, ry, rz);
    }
    for (int i = 0; i < 4; ++i) {
        r->x[i] = rx[i]; r->y[i] = ry[i]; r->z[i] = rz[i];
    }
}

/* Jacobian 2Q from affine Q = (qx, qy, 1): 2M + 4S with Z3 = qy */
PUB_INLINE void pub_dbl_affine(uint64_t dx[4], uint64_t dy[4], uint64_t dz[4],
                               const uint64_t qx[4], const uint64_t qy[4])
{
    uint64_t s[4], l[4], t[4], x2[4], s2[4], l2[4], tmp[4];

    pub_fp_sqr(x2, qx);
    pub_fp_sqr(s, qy);
    pub_fp_mul(t, qx, s);
    pub_fp_mul_small(l, x2, 3ULL);
    pub_fp_half(l, l);
    pub_fp_sqr(l2, l);
    pub_fp_sqr(s2, s);
    for (int i = 0; i < 4; ++i) dz[i] = qy[i];
    pub_fp_dbl(tmp, t);
    pub_fp_sub(dx, l2, tmp);
    pub_fp_sub(tmp, t, dx);
    pub_fp_mul(dy, l, tmp);
    pub_fp_sub(dy, dy, s2);
}

/* Mixed Jacobian + Affine addition (madd-2004-hmv: 8M + 3S) */
PUB_NOINLINE void pub_jac_add_mixed(pub_jac_t *r,
                                    const uint64_t qx[4],
                                    const uint64_t qy[4])
{
    if (__builtin_expect(r->inf, 0)) {
        for (int i = 0; i < 4; ++i) { r->x[i] = qx[i]; r->y[i] = qy[i]; }
        r->z[0] = 1; r->z[1] = 0; r->z[2] = 0; r->z[3] = 0;
        r->inf = 0;
        return;
    }
    uint64_t z1z1[4], u2[4], s2[4], h[4], rr[4], hh[4], hhh[4], tmp[4];

    pub_fp_sqr(z1z1, r->z);
    pub_fp_mul(u2, qx, z1z1);
    pub_fp_mul(tmp, r->z, z1z1);
    pub_fp_mul(s2, qy, tmp);
    pub_fp_sub(h, u2, r->x);
    pub_fp_sub(rr, s2, r->y);

    if (__builtin_expect(pub_fp_is_zero(h), 0)) {
        if (pub_fp_is_zero(rr)) {
            pub_jac_dbl(r);
        } else {
            pub_jac_set_inf(r);
        }
        return;
    }

    pub_fp_sqr(hh, h);
    pub_fp_mul(hhh, h, hh);
    pub_fp_mul(u2, r->x, hh);       /* V = X1 * HH */
    pub_fp_mul(r->z, r->z, h);      /* Z3 = Z1 * H */

    pub_fp_sqr(tmp, rr);
    pub_fp_sub(tmp, tmp, hhh);
    pub_fp_dbl(z1z1, u2);
    pub_fp_sub(r->x, tmp, z1z1);    /* X3 = rr^2 - HHH - 2*V */

    pub_fp_sub(tmp, u2, r->x);
    pub_fp_mul(s2, rr, tmp);
    pub_fp_mul(tmp, r->y, hhh);
    pub_fp_sub(r->y, s2, tmp);      /* Y3 = rr*(V - X3) - Y1*HHH */
}

/* Global-Z scaled mixed addition (9M + 3S): adds true affine (gx, gy) to
 * (rx, ry, rz) on the Z_global-isomorphic curve (Z_true = rz * zg). */
PUB_NOINLINE void pub_jac_add_mixed_zscaled(pub_jac_t *r,
                                            const uint64_t gx[4],
                                            const uint64_t gy[4],
                                            const uint64_t zg[4])
{
    if (__builtin_expect(r->inf, 0)) {
        uint64_t z2[4], z3[4];
        pub_fp_sqr(z2, zg);
        pub_fp_mul(z3, z2, zg);
        pub_fp_mul(r->x, gx, z2);
        pub_fp_mul(r->y, gy, z3);
        r->z[0] = 1; r->z[1] = 0; r->z[2] = 0; r->z[3] = 0;
        r->inf = 0;
        return;
    }
    uint64_t az[4], az2[4], u2[4], s2[4], h[4], rr[4], hh[4], hhh[4];

    pub_fp_mul(az, r->z, zg);
    pub_fp_sqr(az2, az);
    pub_fp_mul(u2, gx, az2);
    pub_fp_mul(s2, az, az2);
    pub_fp_mul(s2, gy, s2);
    pub_fp_sub(h, u2, r->x);
    pub_fp_sub(rr, s2, r->y);

    if (__builtin_expect(pub_fp_is_zero(h), 0)) {
        if (pub_fp_is_zero(rr)) {
            pub_jac_dbl(r);
        } else {
            pub_jac_set_inf(r);
        }
        return;
    }

    pub_fp_sqr(hh, h);
    pub_fp_mul(hhh, h, hh);
    pub_fp_mul(u2, r->x, hh);
    pub_fp_mul(r->z, r->z, h);

    pub_fp_sqr(az, rr);
    pub_fp_sub(az, az, hhh);
    pub_fp_dbl(az2, u2);
    pub_fp_sub(r->x, az, az2);

    pub_fp_sub(az, u2, r->x);
    pub_fp_mul(s2, rr, az);
    pub_fp_mul(az, r->y, hhh);
    pub_fp_sub(r->y, s2, az);
}

/* Zero-inversion Global-Z effective-affine table [Q, 3Q, ..., 15Q] (8 points) */
static int pub_build_q_globalz_8(const uint64_t q0x[4],
                                 const uint64_t q0y[4],
                                 uint64_t out_x[8][4],
                                 uint64_t out_y[8][4],
                                 uint64_t z_global[4])
{
    if (pub_fp_is_zero(q0y)) return 0;

    uint64_t px[4], py[4], dx[4], dy[4];
    uint64_t rzr[8][4];
    uint64_t z2[4], z3[4];

    pub_dbl_affine(dx, dy, z_global, q0x, q0y);
    pub_fp_sqr(z2, z_global);
    pub_fp_mul(z3, z2, z_global);
    pub_fp_mul(px, q0x, z2);
    pub_fp_mul(py, q0y, z3);

    for (int i = 1; i < 8; ++i) {
        uint64_t h[4], rr[4], hh[4], hhh[4], u1[4], s1[4], t6[4], t7[4];
        pub_fp_sub(h, dx, px);
        if (__builtin_expect(pub_fp_is_zero(h), 0)) return 0;
        pub_fp_sub(rr, dy, py);
        pub_fp_sqr(hh, h);
        pub_fp_mul(hhh, h, hh);
        pub_fp_mul(u1, px, hh);
        pub_fp_mul(s1, py, hhh);
        if (i == 1) {
            for (int j = 0; j < 4; ++j) { out_x[0][j] = u1[j]; out_y[0][j] = s1[j]; }
        }
        pub_fp_sqr(t6, rr);
        pub_fp_sub(t6, t6, hhh);
        pub_fp_dbl(t7, u1);
        pub_fp_sub(px, t6, t7);
        pub_fp_sub(t6, u1, px);
        pub_fp_mul(t7, rr, t6);
        pub_fp_sub(py, t7, s1);
        for (int j = 0; j < 4; ++j) {
            out_x[i][j] = px[j];
            out_y[i][j] = py[j];
            rzr[i][j] = h[j];
        }
        if (i + 1 < 8) {
            pub_fp_add(dx, u1, hhh);
            pub_fp_mul(dy, dy, hhh);
        }
    }

    uint64_t zs[4], zs2[4], zs3[4];
    for (int j = 0; j < 4; ++j) zs[j] = rzr[7][j];
    for (int k = 6; k >= 1; --k) {
        pub_fp_sqr(zs2, zs);
        pub_fp_mul(zs3, zs2, zs);
        pub_fp_mul(out_x[k], out_x[k], zs2);
        pub_fp_mul(out_y[k], out_y[k], zs3);
        if (k == 1) {
            pub_fp_mul(out_x[0], out_x[0], zs2);
            pub_fp_mul(out_y[0], out_y[0], zs3);
        } else {
            pub_fp_mul(zs, zs, rzr[k]);
        }
    }
    pub_fp_mul(zs, zs, rzr[1]);
    pub_fp_mul(z_global, z_global, zs);
    return 1;
}

/* Compute Jacobian R = u1*G + u2*Q using 4-way GLV Joint Straus wNAF */
static void pub_verify_linear_comb(const uint64_t u1[4],
                                   const uint64_t u2[4],
                                   const uint64_t qx[4],
                                   const uint64_t qy[4],
                                   const uint64_t *g_tbl,
                                   pub_jac_t *res)
{
    int neg1, neg2, neg3, neg4;
    uint64_t abs1[2], abs2[2], abs3[2], abs4[2];
    pub_glv_split(u1, &neg1, abs1, &neg2, abs2);
    pub_glv_split(u2, &neg3, abs3, &neg4, abs4);

    int16_t w1[132], w2[132], w3[132], w4[132];
    int l1 = pub_wnaf_encode_128(abs1, (int)SFJ_K1_PUB_W, w1);
    int l2 = pub_wnaf_encode_128(abs2, (int)SFJ_K1_PUB_W, w2);
    int l3 = pub_wnaf_encode_128(abs3, 5, w3);
    int l4 = pub_wnaf_encode_128(abs4, 5, w4);

    int max_len = l1;
    if (l2 > max_len) max_len = l2;
    if (l3 > max_len) max_len = l3;
    if (l4 > max_len) max_len = l4;

    for (int i = l1; i < max_len; ++i) w1[i] = 0;
    for (int i = l2; i < max_len; ++i) w2[i] = 0;
    for (int i = l3; i < max_len; ++i) w3[i] = 0;
    for (int i = l4; i < max_len; ++i) w4[i] = 0;

    pub_jac_set_inf(res);
    if (max_len == 0) return;

    const uint64_t *g_xy = g_tbl;
    const uint64_t *phig_x = g_tbl + SFJ_K1_PUB_PHIG_X_OFFSET;
    uint64_t py_buf[4];

    if (l3 == 0 && l4 == 0) {
        for (int bit = max_len - 1; bit >= 0; --bit) {
            if (bit < max_len - 1) pub_jac_dbl(res);
            if (bit < l1 && w1[bit] != 0) {
                int d = w1[bit];
                int eff_neg = (d < 0) ? !neg1 : neg1;
                size_t idx = (size_t)(((d < 0 ? -d : d) - 1) >> 1);
                const uint64_t *px = g_xy + idx * 8;
                const uint64_t *py = px + 4;
                if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
                pub_jac_add_mixed(res, px, py);
            }
            if (bit < l2 && w2[bit] != 0) {
                int d = w2[bit];
                int eff_neg = (d < 0) ? !neg2 : neg2;
                size_t idx = (size_t)(((d < 0 ? -d : d) - 1) >> 1);
                const uint64_t *px = phig_x + idx * 4;
                const uint64_t *py = g_xy + idx * 8 + 4;
                if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
                pub_jac_add_mixed(res, px, py);
            }
        }
        return;
    }

    uint64_t q_x[8][4], q_y[8][4], phiq_x[8][4], z_global[4];
    int ok_gz = pub_build_q_globalz_8(qx, qy, q_x, q_y, z_global);
    if (__builtin_expect(!ok_gz, 0)) {
        /* Defensive fallback for non-prime-order edge inputs */
        l3 = pub_wnaf_encode_128(abs3, 2, w3);
        l4 = pub_wnaf_encode_128(abs4, 2, w4);
        max_len = l1;
        if (l2 > max_len) max_len = l2;
        if (l3 > max_len) max_len = l3;
        if (l4 > max_len) max_len = l4;
        uint64_t px_phi[4];
        pub_fp_mul(px_phi, qx, K1_BETA);
        for (int bit = max_len - 1; bit >= 0; --bit) {
            if (bit < max_len - 1) pub_jac_dbl(res);
            if (bit < l1 && w1[bit] != 0) {
                int d = w1[bit];
                int eff_neg = (d < 0) ? !neg1 : neg1;
                size_t idx = (size_t)(((d < 0 ? -d : d) - 1) >> 1);
                const uint64_t *px = g_xy + idx * 8;
                const uint64_t *py = px + 4;
                if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
                pub_jac_add_mixed(res, px, py);
            }
            if (bit < l2 && w2[bit] != 0) {
                int d = w2[bit];
                int eff_neg = (d < 0) ? !neg2 : neg2;
                size_t idx = (size_t)(((d < 0 ? -d : d) - 1) >> 1);
                const uint64_t *px = phig_x + idx * 4;
                const uint64_t *py = g_xy + idx * 8 + 4;
                if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
                pub_jac_add_mixed(res, px, py);
            }
            if (bit < l3 && w3[bit] != 0) {
                int eff_neg = (w3[bit] < 0) ? !neg3 : neg3;
                const uint64_t *py = qy;
                if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
                pub_jac_add_mixed(res, qx, py);
            }
            if (bit < l4 && w4[bit] != 0) {
                int eff_neg = (w4[bit] < 0) ? !neg4 : neg4;
                const uint64_t *py = qy;
                if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
                pub_jac_add_mixed(res, px_phi, py);
            }
        }
        return;
    }

    if (l4 > 0) {
        for (int i = 0; i < 8; ++i) {
            pub_fp_mul(phiq_x[i], q_x[i], K1_BETA);
        }
    }

    int bit = max_len - 1;
    while (bit >= 0) {
        int d1 = w1[bit];
        if (d1 != 0) {
            int eff_neg = (d1 < 0) ? !neg1 : neg1;
            size_t idx = (size_t)(((d1 < 0 ? -d1 : d1) - 1) >> 1);
            const uint64_t *px = g_xy + idx * 8;
            const uint64_t *py = px + 4;
            if (eff_neg) { pub_fp_neg_canon(py_buf, py); py = py_buf; }
            pub_jac_add_mixed_zscaled(res, px, py, z_global);
        }
        int d2 = w2[bit];
        if (d2 != 0) {
            int eff_neg = (d2 < 0) ? !neg2 : neg2;
            size_t idx = (size_t)(((d2 < 0 ? -d2 : d2) - 1) >> 1);
            const uint64_t *px = phig_x + idx * 4;
            const uint64_t *py = g_xy + idx * 8 + 4;
            if (eff_neg) { pub_fp_neg_canon(py_buf, py); py = py_buf; }
            pub_jac_add_mixed_zscaled(res, px, py, z_global);
        }
        int d3 = w3[bit];
        if (d3 != 0) {
            int eff_neg = (d3 < 0) ? !neg3 : neg3;
            size_t idx = (size_t)(((d3 < 0 ? -d3 : d3) - 1) >> 1);
            const uint64_t *py = q_y[idx];
            if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
            pub_jac_add_mixed(res, q_x[idx], py);
        }
        int d4 = w4[bit];
        if (d4 != 0) {
            int eff_neg = (d4 < 0) ? !neg4 : neg4;
            size_t idx = (size_t)(((d4 < 0 ? -d4 : d4) - 1) >> 1);
            const uint64_t *py = q_y[idx];
            if (eff_neg) { pub_fp_neg(py_buf, py); py = py_buf; }
            pub_jac_add_mixed(res, phiq_x[idx], py);
        }
        if (bit == 0) break;
        int dbls = 0;
        do {
            --bit;
            ++dbls;
        } while (bit > 0 && (w1[bit] | w2[bit] | w3[bit] | w4[bit]) == 0);
        pub_jac_dbl_n(res, dbls);
    }

    if (!res->inf) {
        pub_fp_mul(res->z, res->z, z_global);
    }
}

/* Validate affine point (qx, qy): strictly < p and satisfies y^2 == x^3 + 7 (mod p) */
static inline int pub_point_is_valid(const uint64_t qx[4], const uint64_t qy[4])
{
    if (!pub_u256_lt(qx, K1_P) || !pub_u256_lt(qy, K1_P)) return 0;
    uint64_t y2[4], x2[4], rhs[4];
    static const uint64_t seven[4] = { 7ULL, 0ULL, 0ULL, 0ULL };
    pub_fp_sqr(y2, qy);
    pub_fp_sqr(x2, qx);
    pub_fp_mul(rhs, x2, qx);
    pub_fp_add(rhs, rhs, seven);
    return pub_fp_eq(y2, rhs);
}

/* =========================================================================
 * Exported Public Entrypoints (AArch64)
 * ========================================================================= */

SFJ_HIDDEN uint64_t sfj_k1_verify_ecdsa_arm(const uint64_t z_in[4],
                                            const uint64_t r_in[4],
                                            const uint64_t s_in[4],
                                            const uint64_t qxy_in[8],
                                            const uint64_t *g_tbl)
{
    if (pub_u256_is_zero(r_in) || !pub_u256_lt(r_in, K1_N)) return SFJ_INVALID;
    if (pub_u256_is_zero(s_in) || !pub_u256_lt(s_in, K1_N)) return SFJ_INVALID;
    if (!pub_point_is_valid(qxy_in, qxy_in + 4)) return SFJ_INVALID;

    uint64_t z[4] = { z_in[0], z_in[1], z_in[2], z_in[3] };
    sfj_k1_fn_canon_limbs(z);

    uint64_t s_inv[4], u1[4], u2[4];
    pub_fn_inv(s_inv, s_in);
    sfj_k1_fn_mul_inline(u1, z, s_inv);
    sfj_k1_fn_mul_inline(u2, r_in, s_inv);

    pub_jac_t R;
    pub_verify_linear_comb(u1, u2, qxy_in, qxy_in + 4, g_tbl, &R);
    if (R.inf || pub_fp_is_zero(R.z)) return SFJ_INVALID;

    uint64_t z2[4], lhs[4];
    pub_fp_sqr(z2, R.z);
    pub_fp_mul(lhs, r_in, z2);
    if (pub_fp_eq(R.x, lhs)) return SFJ_OK;

    if (pub_u256_lt(r_in, K1_P_MINUS_N)) {
        uint64_t r_plus_n[4];
        sfj_u128_t acc = (sfj_u128_t)r_in[0] + K1_N[0];
        r_plus_n[0] = (uint64_t)acc; acc >>= 64;
        acc += (sfj_u128_t)r_in[1] + K1_N[1]; r_plus_n[1] = (uint64_t)acc; acc >>= 64;
        acc += (sfj_u128_t)r_in[2] + K1_N[2]; r_plus_n[2] = (uint64_t)acc; acc >>= 64;
        acc += (sfj_u128_t)r_in[3] + K1_N[3]; r_plus_n[3] = (uint64_t)acc;
        pub_fp_mul(lhs, r_plus_n, z2);
        if (pub_fp_eq(R.x, lhs)) return SFJ_OK;
    }

    return SFJ_INVALID;
}

SFJ_HIDDEN uint64_t sfj_k1_verify_bip340_arm(const uint64_t e_in[4],
                                             const uint64_t rx_in[4],
                                             const uint64_t s_in[4],
                                             const uint64_t pxy_in[8],
                                             const uint64_t *g_tbl)
{
    if (!pub_u256_lt(rx_in, K1_P)) return SFJ_INVALID;
    if (!pub_u256_lt(s_in, K1_N)) return SFJ_INVALID;
    if ((pxy_in[4] & 1ULL) != 0ULL) return SFJ_INVALID; /* P.y must be even */
    if (!pub_point_is_valid(pxy_in, pxy_in + 4)) return SFJ_INVALID;

    uint64_t e[4] = { e_in[0], e_in[1], e_in[2], e_in[3] };
    sfj_k1_fn_canon_limbs(e);
    uint64_t neg_e[4];
    pub_fn_neg(neg_e, e);

    pub_jac_t R;
    pub_verify_linear_comb(s_in, neg_e, pxy_in, pxy_in + 4, g_tbl, &R);
    if (R.inf || pub_fp_is_zero(R.z)) return SFJ_INVALID;

    /* Projective X == rx_in * Z^2 check before incurring Z^-1 */
    uint64_t z2[4], lhs[4];
    pub_fp_sqr(z2, R.z);
    pub_fp_mul(lhs, rx_in, z2);
    if (!pub_fp_eq(R.x, lhs)) return SFJ_INVALID;

    /* Recover affine y_R = Y * Z^-3 and require even parity */
    uint64_t z_inv[4], z2_inv[4], z3_inv[4], aff_y[4];
    pub_fp_inv(z_inv, R.z);
    pub_fp_sqr(z2_inv, z_inv);
    pub_fp_mul(z3_inv, z2_inv, z_inv);
    pub_fp_mul(aff_y, R.y, z3_inv);
    pub_fp_canon(aff_y);
    return ((aff_y[0] & 1ULL) == 0ULL) ? SFJ_OK : SFJ_INVALID;
}

static inline void pub_fp_sqr_n(uint64_t r[4], const uint64_t a[4], int n)
{
    r[0] = a[0]; r[1] = a[1]; r[2] = a[2]; r[3] = a[3];
    for (int i = 0; i < n; ++i) pub_fp_sqr(r, r);
}

SFJ_HIDDEN uint64_t sfj_k1_pub_decompress_arm(uint64_t out_xy[8],
                                              const uint64_t x_in[4],
                                              uint64_t y_odd)
{
    if (!pub_u256_lt(x_in, K1_P)) {
        for (int i = 0; i < 8; ++i) out_xy[i] = 0ULL;
        return SFJ_INVALID;
    }
    static const uint64_t seven[4] = { 7ULL, 0ULL, 0ULL, 0ULL };
    uint64_t x2[4], rhs[4];
    pub_fp_sqr(x2, x_in);
    pub_fp_mul(rhs, x2, x_in);
    pub_fp_add(rhs, rhs, seven);
    pub_fp_canon(rhs);

    uint64_t t[4], v2[4], v3[4], v6[4], v9[4], v11[4], v22[4], v44[4];
    uint64_t v88[4], v176[4], v220[4], v223[4], chk[4];

    pub_fp_sqr(t, rhs); pub_fp_mul(v2, t, rhs);
    pub_fp_sqr(t, v2);  pub_fp_mul(v3, t, rhs);
    pub_fp_sqr_n(t, v3, 3);  pub_fp_mul(v6, t, v3);
    pub_fp_sqr_n(t, v6, 3);  pub_fp_mul(v9, t, v3);
    pub_fp_sqr_n(t, v9, 2);  pub_fp_mul(v11, t, v2);
    pub_fp_sqr_n(t, v11, 11); pub_fp_mul(v22, t, v11);
    pub_fp_sqr_n(t, v22, 22); pub_fp_mul(v44, t, v22);
    pub_fp_sqr_n(t, v44, 44); pub_fp_mul(v88, t, v44);
    pub_fp_sqr_n(t, v88, 88); pub_fp_mul(v176, t, v88);
    pub_fp_sqr_n(t, v176, 44); pub_fp_mul(v220, t, v44);
    pub_fp_sqr_n(t, v220, 3);  pub_fp_mul(v223, t, v3);
    pub_fp_sqr_n(t, v223, 23); pub_fp_mul(t, t, v22);
    pub_fp_sqr_n(t, t, 6);     pub_fp_mul(t, t, v2);
    pub_fp_sqr(t, t);
    pub_fp_sqr(t, t);
    pub_fp_canon(t);

    pub_fp_sqr(chk, t);
    if (!pub_fp_eq(chk, rhs)) {
        for (int i = 0; i < 8; ++i) out_xy[i] = 0ULL;
        return SFJ_INVALID;
    }

    if ((t[0] & 1ULL) != (y_odd & 1ULL)) {
        pub_fp_neg(t, t);
    }
    for (int i = 0; i < 4; ++i) {
        out_xy[i] = x_in[i];
        out_xy[4 + i] = t[i];
    }
    return SFJ_OK;
}
