/*
 * NIST P-256 (secp256r1) Constant-Time Signing & Fixed-Base Scalar Mul (ARMv8-A / C11)
 *
 * STRICT SEPARATION (JASMIN-SF-020 / JASMIN-SF-022):
 * - Separate secret translation unit: NEVER linked into verify-only workers.
 * - Compiled with: -O2 -mgeneral-regs-only
 * - Wraps secret execution in PSTATE.DIT = 1 toggle/restore when HWCAP_DIT is present.
 * - Single-TU compact 4x64 CIOS Montgomery Fp (shift-sub n0'=1 reduction, 16 wide muls;
 *   dedicated 10-mul squaring) & Fn over p256_field.h.
 * - L1d-resident 2-phase Signed Booth Comb (w=6, 22 rows x 32 points = 44.0 KiB) with
 *   full-row branchless CT scan, branchless sign/zero/identity handling, and Renes-Costello-Batina
 *   (ePrint 2015/1060, Alg. 5 & 6) complete a=-3 projective point addition & doubling.
 * - Fixed-step SafeGCD62 (10 x 62 = 620 >= 590 divsteps, delta_0 = 1/2, inv(0) == 0).
 * - Explicit volatile scrub of transient secret state before every exit.
 */

#include <stddef.h>
#include <stdint.h>
#include "../sf_precomp_p256.h"
#include "p256_field.h"

#if defined(SFJ_ARM64_JASMIN_KERNELS) && !defined(__CPROVER__) && !defined(__CPROVER)

#ifndef SFJ_P256_CT_IN_DIT_LINKAGE
#if defined(__GNUC__) || defined(__clang__)
#define SFJ_P256_CT_IN_DIT_LINKAGE __attribute__((visibility("hidden"), noinline))
#else
#define SFJ_P256_CT_IN_DIT_LINKAGE SFJ_HIDDEN
#endif
#endif

SFJ_P256_CT_IN_DIT_LINKAGE void sfj_p256_scalar_mul_base_ct_arm_in_dit(
    uint64_t out_x[4], uint64_t out_y[4], const uint64_t k[4],
    sfj_arm64_sign_ws_t *ws)
{
    sfj_arm_p256_scalar_mul_base_ct_ws_stack(
        out_x, out_y, k, sfj_p256_precomp_ct_table, ws);
    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t keep = ~sfj_p256_ct_nonzero_mask(wipe_or);
    out_x[0] &= keep; out_x[1] &= keep; out_x[2] &= keep; out_x[3] &= keep;
    out_y[0] &= keep; out_y[1] &= keep; out_y[2] &= keep; out_y[3] &= keep;
}

SFJ_HIDDEN void sfj_p256_scalar_mul_base_ct_arm(
    uint64_t out_x[4], uint64_t out_y[4], const uint64_t k[4])
{
    int args_ok = (out_x != NULL) && (out_y != NULL) && (k != NULL);
    sfj_sigmask_state_t sig = args_ok ? sfj_sigmask_enter() : sfj_sigmask_none();
    sfj_arm64_sign_ws_t *ws = sig.ok ? sfj_arm64_ws_acquire_standalone() : NULL;
    uint64_t saved_dit = 0ULL;
    int dit_before = 0;
    int dit_after = 0;
    uint64_t wipe_or = ~0ULL;
    uint64_t ok = 0ULL;
    uint64_t keep = 0ULL;
    (void)((ws != NULL) ? (
        saved_dit = sfj_arm_dit_enter(),
        dit_before = ((saved_dit & 1ULL) != 0ULL) && (sfj_arm_dit_is_active() != 0),
        (void)(dit_before ? (sfj_p256_scalar_mul_base_ct_arm_in_dit(out_x, out_y, k, ws), 0) : 0),
        wipe_or = sfj_arm64_ws_wipe_verify_all(ws),
        dit_after = dit_before ? sfj_arm_dit_is_active() : 0,
        ok = (uint64_t)(dit_before && dit_after && (wipe_or == 0ULL)),
        keep = 0ULL - ok,
        out_x[0] &= keep, out_x[1] &= keep, out_x[2] &= keep, out_x[3] &= keep,
        out_y[0] &= keep, out_y[1] &= keep, out_y[2] &= keep, out_y[3] &= keep,
        sfj_arm_dit_leave(saved_dit),
        sfj_arm64_ws_release_fallback(ws),
        0) : (
        (void)((out_x != NULL) ? (out_x[0] = 0ULL, out_x[1] = 0ULL, out_x[2] = 0ULL, out_x[3] = 0ULL, 0) : 0),
        (void)((out_y != NULL) ? (out_y[0] = 0ULL, out_y[1] = 0ULL, out_y[2] = 0ULL, out_y[3] = 0ULL, 0) : 0),
        0));
    (void)(sig.ok ? (sfj_sigmask_leave(sig), 0) : 0);
}

SFJ_P256_CT_IN_DIT_LINKAGE int32_t sfj_p256_sign_core_ct_arm_in_dit(
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t k[4],
    const uint64_t d[4],
    const uint64_t z[4],
    sfj_arm64_sign_ws_t *ws)
{
    uint64_t st_base = sfj_arm_p256_sign_core_ct_ws_stack(
        out_r, out_s, k, d, z, sfj_p256_precomp_ct_table, ws);
    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t wipe_bad = sfj_p256_ct_nonzero_mask(wipe_or);
    uint64_t keep = ~wipe_bad;
    out_r[0] &= keep; out_r[1] &= keep; out_r[2] &= keep; out_r[3] &= keep;
    out_s[0] &= keep; out_s[1] &= keep; out_s[2] &= keep; out_s[3] &= keep;
    uint64_t st_final = (st_base & keep) | ((uint64_t)SFJ_ERROR & wipe_bad);
    return (int32_t)st_final;
}

SFJ_HIDDEN int32_t sfj_p256_sign_core_ct_arm(
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t k[4],
    const uint64_t d[4],
    const uint64_t z[4])
{
    int args_ok = (out_r != NULL) && (out_s != NULL) &&
                  (k != NULL) && (d != NULL) && (z != NULL);
    sfj_sigmask_state_t sig = args_ok ? sfj_sigmask_enter() : sfj_sigmask_none();
    sfj_arm64_sign_ws_t *ws = sig.ok ? sfj_arm64_ws_acquire_standalone() : NULL;
    int32_t status = SFJ_ERROR;
    uint64_t saved_dit = 0ULL;
    int dit_before = 0;
    int dit_after = 0;
    uint64_t wipe_or = ~0ULL;
    uint64_t ok = 0ULL;
    uint64_t keep = 0ULL;
    (void)((ws != NULL) ? (
        saved_dit = sfj_arm_dit_enter(),
        dit_before = ((saved_dit & 1ULL) != 0ULL) && (sfj_arm_dit_is_active() != 0),
        status = dit_before
            ? sfj_p256_sign_core_ct_arm_in_dit(out_r, out_s, k, d, z, ws)
            : SFJ_ERROR,
        wipe_or = sfj_arm64_ws_wipe_verify_all(ws),
        dit_after = dit_before ? sfj_arm_dit_is_active() : 0,
        ok = (uint64_t)(dit_before && dit_after && (wipe_or == 0ULL)),
        keep = 0ULL - ok,
        out_r[0] &= keep, out_r[1] &= keep, out_r[2] &= keep, out_r[3] &= keep,
        out_s[0] &= keep, out_s[1] &= keep, out_s[2] &= keep, out_s[3] &= keep,
        status = ok ? status : SFJ_ERROR,
        sfj_arm_dit_leave(saved_dit),
        sfj_arm64_ws_release_fallback(ws),
        0) : (
        (void)((out_r != NULL) ? (out_r[0] = 0ULL, out_r[1] = 0ULL, out_r[2] = 0ULL, out_r[3] = 0ULL, 0) : 0),
        (void)((out_s != NULL) ? (out_s[0] = 0ULL, out_s[1] = 0ULL, out_s[2] = 0ULL, out_s[3] = 0ULL, 0) : 0),
        0));
    (void)(sig.ok ? (sfj_sigmask_leave(sig), 0) : 0);
    return status;
}

#else /* C11 reference / CBMC verification path */

typedef __int128 sfj_i128_t;

#if defined(__clang__) && !defined(__CPROVER__)
typedef unsigned long long p256_ct_carry_t;
#define P256_CT_ADDC64(a, b, cin, cout) __builtin_addcll((a), (b), (cin), (cout))
#define P256_CT_SUBB64(a, b, bin, bout) __builtin_subcll((a), (b), (bin), (bout))
#else
typedef uint64_t p256_ct_carry_t;
#define P256_CT_ADDC64(a, b, cin, cout) sfj_addc64((a), (b), (cin), (cout))
#define P256_CT_SUBB64(a, b, bin, bout) sfj_subb64((a), (b), (bin), (bout))
#endif

typedef sfj_arm64_proj_t p256_proj_t;

typedef struct {
    int64_t zeta;
    int64_t u;
    int64_t v;
    int64_t q;
    int64_t r;
} p256_sg62_step_t;

/* ============================================================================
 * Constant-Time Compact CIOS Fp Montgomery Helpers & Masked Selection
 * ============================================================================ */

SFJ_ALWAYS_INLINE void p256_ct_fp_sub_p_if_ge(
    uint64_t out[4], uint64_t u0, uint64_t u1, uint64_t u2, uint64_t u3, uint64_t c4)
{
    p256_ct_carry_t bor = 0;
    uint64_t d0 = P256_CT_SUBB64(u0, SFJ_P256_P0, 0, &bor);
    uint64_t d1 = P256_CT_SUBB64(u1, SFJ_P256_P1, bor, &bor);
    uint64_t d2 = P256_CT_SUBB64(u2, SFJ_P256_P2, bor, &bor);
    uint64_t d3 = P256_CT_SUBB64(u3, SFJ_P256_P3, bor, &bor);
    (void)P256_CT_SUBB64(c4, 0ULL, bor, &bor);
    uint64_t keep = sfj_p256_ct_bit_mask((uint64_t)bor);
    uint64_t use  = ~keep;
    out[0] = (u0 & keep) | (d0 & use);
    out[1] = (u1 & keep) | (d1 & use);
    out[2] = (u2 & keep) | (d2 & use);
    out[3] = (u3 & keep) | (d3 & use);
}

#define P256_CT_CIOS_RED(s0, s1, s2, s3, s4, t0, t1, t2, t3, t4) do { \
    uint64_t _m = (s0);                                               \
    uint64_t _lo32 = _m << 32, _hi32 = _m >> 32;                      \
    p256_ct_carry_t _b = 0, _cr = 0;                                  \
    uint64_t _p3_lo = P256_CT_SUBB64(_m, _lo32, 0, &_b);              \
    uint64_t _p3_hi = P256_CT_SUBB64(_m, _hi32, _b, &_b);             \
    (t0) = P256_CT_ADDC64((s1), _lo32, 0, &_cr);                      \
    (t1) = P256_CT_ADDC64((s2), _hi32, _cr, &_cr);                    \
    (t2) = P256_CT_ADDC64((s3), _p3_lo, _cr, &_cr);                   \
    (t3) = P256_CT_ADDC64((s4), _p3_hi, _cr, &_cr);                   \
    (t4) = (uint64_t)_cr;                                             \
} while (0)

/* Unrolled 4x64 CIOS Montgomery multiply (zero branches, aliasing-safe) */
SFJ_ALWAYS_INLINE void p256_ct_fp_mul_in(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
    uint64_t t0, t1, t2, t3, t4;

    /* Row 0 */
    {
        sfj_u128_t p0 = (sfj_u128_t)a0 * b0;
        sfj_u128_t p1 = (sfj_u128_t)a1 * b0;
        sfj_u128_t p2 = (sfj_u128_t)a2 * b0;
        sfj_u128_t p3 = (sfj_u128_t)a3 * b0;
        p256_ct_carry_t c = 0;
        uint64_t s0 = (uint64_t)p0;
        uint64_t s1 = P256_CT_ADDC64((uint64_t)p1, (uint64_t)(p0 >> 64), 0, &c);
        uint64_t s2 = P256_CT_ADDC64((uint64_t)p2, (uint64_t)(p1 >> 64), c, &c);
        uint64_t s3 = P256_CT_ADDC64((uint64_t)p3, (uint64_t)(p2 >> 64), c, &c);
        uint64_t s4 = P256_CT_ADDC64(0ULL, (uint64_t)(p3 >> 64), c, &c);
        P256_CT_CIOS_RED(s0, s1, s2, s3, s4, t0, t1, t2, t3, t4);
    }

    #define P256_CT_CIOS_ROW(bval) do {                                      \
        sfj_u128_t p0 = (sfj_u128_t)a0 * (bval);                             \
        sfj_u128_t p1 = (sfj_u128_t)a1 * (bval);                             \
        sfj_u128_t p2 = (sfj_u128_t)a2 * (bval);                             \
        sfj_u128_t p3 = (sfj_u128_t)a3 * (bval);                             \
        p256_ct_carry_t c1 = 0, c2 = 0;                                      \
        uint64_t s0 = P256_CT_ADDC64(t0, (uint64_t)p0, 0, &c1);              \
        uint64_t s1 = P256_CT_ADDC64(t1, (uint64_t)p1, c1, &c1);             \
        uint64_t s2 = P256_CT_ADDC64(t2, (uint64_t)p2, c1, &c1);             \
        uint64_t s3 = P256_CT_ADDC64(t3, (uint64_t)p3, c1, &c1);             \
        uint64_t s4 = P256_CT_ADDC64(t4, 0ULL, c1, &c1);                     \
        s1 = P256_CT_ADDC64(s1, (uint64_t)(p0 >> 64), 0, &c2);               \
        s2 = P256_CT_ADDC64(s2, (uint64_t)(p1 >> 64), c2, &c2);              \
        s3 = P256_CT_ADDC64(s3, (uint64_t)(p2 >> 64), c2, &c2);              \
        s4 = P256_CT_ADDC64(s4, (uint64_t)(p3 >> 64), c2, &c2);              \
        P256_CT_CIOS_RED(s0, s1, s2, s3, s4, t0, t1, t2, t3, t4);            \
    } while (0)

    P256_CT_CIOS_ROW(b1);
    P256_CT_CIOS_ROW(b2);
    P256_CT_CIOS_ROW(b3);
    #undef P256_CT_CIOS_ROW

    p256_ct_fp_sub_p_if_ge(out, t0, t1, t2, t3, t4);
}

/* Dedicated 10-mul squaring + 4 shift-sub Montgomery reduction steps (zero branches) */
SFJ_ALWAYS_INLINE void p256_ct_fp_sqr_in(uint64_t out[4], const uint64_t a[4]) {
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    sfj_u128_t p01 = (sfj_u128_t)a0 * a1;
    sfj_u128_t p02 = (sfj_u128_t)a0 * a2;
    sfj_u128_t p03 = (sfj_u128_t)a0 * a3;
    sfj_u128_t p12 = (sfj_u128_t)a1 * a2;
    sfj_u128_t p13 = (sfj_u128_t)a1 * a3;
    sfj_u128_t p23 = (sfj_u128_t)a2 * a3;

    p256_ct_carry_t c = 0;
    uint64_t s1 = (uint64_t)p01;
    uint64_t s2 = P256_CT_ADDC64((uint64_t)p02, (uint64_t)(p01 >> 64), 0, &c);
    uint64_t s3 = P256_CT_ADDC64((uint64_t)p03, (uint64_t)(p02 >> 64), c, &c);
    uint64_t s4 = P256_CT_ADDC64((uint64_t)p13, (uint64_t)(p03 >> 64), c, &c);
    uint64_t s5 = P256_CT_ADDC64((uint64_t)p23, (uint64_t)(p13 >> 64), c, &c);
    uint64_t s6 = P256_CT_ADDC64(0ULL, (uint64_t)(p23 >> 64), c, &c);

    c = 0;
    s3 = P256_CT_ADDC64(s3, (uint64_t)p12, 0, &c);
    s4 = P256_CT_ADDC64(s4, (uint64_t)(p12 >> 64), c, &c);
    s5 = P256_CT_ADDC64(s5, 0ULL, c, &c);
    s6 = P256_CT_ADDC64(s6, 0ULL, c, &c);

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
    uint64_t r1 = P256_CT_ADDC64(s1, (uint64_t)(d00 >> 64), 0, &c);
    uint64_t r2 = P256_CT_ADDC64(s2, (uint64_t)d11, c, &c);
    uint64_t r3 = P256_CT_ADDC64(s3, (uint64_t)(d11 >> 64), c, &c);
    uint64_t t4 = P256_CT_ADDC64(s4, (uint64_t)d22, c, &c);
    uint64_t t5 = P256_CT_ADDC64(s5, (uint64_t)(d22 >> 64), c, &c);
    uint64_t t6 = P256_CT_ADDC64(s6, (uint64_t)d33, c, &c);
    uint64_t t7 = P256_CT_ADDC64(s7, (uint64_t)(d33 >> 64), c, &c);

    #define P256_CT_SQR_RED() do {                                       \
        uint64_t _m = r0, _lo32 = _m << 32, _hi32 = _m >> 32;            \
        p256_ct_carry_t _b = 0, _cr = 0;                                 \
        uint64_t _p3_lo = P256_CT_SUBB64(_m, _lo32, 0, &_b);             \
        uint64_t _p3_hi = P256_CT_SUBB64(_m, _hi32, _b, &_b);            \
        uint64_t _n0 = P256_CT_ADDC64(r1, _lo32, 0, &_cr);               \
        uint64_t _n1 = P256_CT_ADDC64(r2, _hi32, _cr, &_cr);             \
        uint64_t _n2 = P256_CT_ADDC64(r3, _p3_lo, _cr, &_cr);            \
        uint64_t _n3 = _p3_hi + (uint64_t)_cr;                           \
        r0 = _n0; r1 = _n1; r2 = _n2; r3 = _n3;                          \
    } while (0)

    P256_CT_SQR_RED();
    P256_CT_SQR_RED();
    P256_CT_SQR_RED();
    P256_CT_SQR_RED();
    #undef P256_CT_SQR_RED

    c = 0;
    uint64_t u0 = P256_CT_ADDC64(r0, t4, 0, &c);
    uint64_t u1 = P256_CT_ADDC64(r1, t5, c, &c);
    uint64_t u2 = P256_CT_ADDC64(r2, t6, c, &c);
    uint64_t u3 = P256_CT_ADDC64(r3, t7, c, &c);
    p256_ct_fp_sub_p_if_ge(out, u0, u1, u2, u3, (uint64_t)c);
}

#if !defined(__CPROVER__)
__attribute__((noinline))
#endif
static void p256_ct_fp_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    p256_ct_fp_mul_in(out, a, b);
}

static inline void p256_ct_fp_from_mont(uint64_t out[4], const uint64_t a[4]) {
    uint64_t r0 = a[0], r1 = a[1], r2 = a[2], r3 = a[3];
    #define P256_CT_FM_RED() do {                                        \
        uint64_t _m = r0, _lo32 = _m << 32, _hi32 = _m >> 32;            \
        p256_ct_carry_t _b = 0, _cr = 0;                                 \
        uint64_t _p3_lo = P256_CT_SUBB64(_m, _lo32, 0, &_b);             \
        uint64_t _p3_hi = P256_CT_SUBB64(_m, _hi32, _b, &_b);            \
        uint64_t _n0 = P256_CT_ADDC64(r1, _lo32, 0, &_cr);               \
        uint64_t _n1 = P256_CT_ADDC64(r2, _hi32, _cr, &_cr);             \
        uint64_t _n2 = P256_CT_ADDC64(r3, _p3_lo, _cr, &_cr);            \
        uint64_t _n3 = _p3_hi + (uint64_t)_cr;                           \
        r0 = _n0; r1 = _n1; r2 = _n2; r3 = _n3;                          \
    } while (0)
    P256_CT_FM_RED();
    P256_CT_FM_RED();
    P256_CT_FM_RED();
    P256_CT_FM_RED();
    #undef P256_CT_FM_RED
    p256_ct_fp_sub_p_if_ge(out, r0, r1, r2, r3, 0ULL);
}

SFJ_ALWAYS_INLINE void p256_ct_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    p256_ct_carry_t c = 0;
    uint64_t u0 = P256_CT_ADDC64(a[0], b[0], 0, &c);
    uint64_t u1 = P256_CT_ADDC64(a[1], b[1], c, &c);
    uint64_t u2 = P256_CT_ADDC64(a[2], b[2], c, &c);
    uint64_t u3 = P256_CT_ADDC64(a[3], b[3], c, &c);
    p256_ct_fp_sub_p_if_ge(out, u0, u1, u2, u3, (uint64_t)c);
}

SFJ_ALWAYS_INLINE void p256_ct_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    p256_ct_carry_t bor = 0;
    uint64_t u0 = P256_CT_SUBB64(a[0], b[0], 0, &bor);
    uint64_t u1 = P256_CT_SUBB64(a[1], b[1], bor, &bor);
    uint64_t u2 = P256_CT_SUBB64(a[2], b[2], bor, &bor);
    uint64_t u3 = P256_CT_SUBB64(a[3], b[3], bor, &bor);

    uint64_t mask = sfj_p256_ct_bit_mask((uint64_t)bor);
    p256_ct_carry_t c = 0;
    out[0] = P256_CT_ADDC64(u0, SFJ_P256_P0 & mask, 0, &c);
    out[1] = P256_CT_ADDC64(u1, SFJ_P256_P1 & mask, c, &c);
    out[2] = P256_CT_ADDC64(u2, SFJ_P256_P2 & mask, c, &c);
    out[3] = P256_CT_ADDC64(u3, SFJ_P256_P3 & mask, c, &c);
}

#if defined(__GNUC__) || defined(__clang__)
__attribute__((unused))
#endif
SFJ_ALWAYS_INLINE void p256_ct_fp_neg(uint64_t out[4], const uint64_t a[4]) {
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t nz_mask = sfj_p256_ct_nonzero_mask(a0 | a1 | a2 | a3);
    p256_ct_carry_t bor = 0;
    uint64_t d0 = P256_CT_SUBB64(SFJ_P256_P0, a0, 0, &bor);
    uint64_t d1 = P256_CT_SUBB64(SFJ_P256_P1, a1, bor, &bor);
    uint64_t d2 = P256_CT_SUBB64(SFJ_P256_P2, a2, bor, &bor);
    uint64_t d3 = P256_CT_SUBB64(SFJ_P256_P3, a3, bor, &bor);
    out[0] = d0 & nz_mask;
    out[1] = d1 & nz_mask;
    out[2] = d2 & nz_mask;
    out[3] = d3 & nz_mask;
}

SFJ_ALWAYS_INLINE void p256_ct_cselect_mask(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4], uint64_t mask)
{
    uint64_t nm = ~mask;
    out[0] = (a[0] & nm) | (b[0] & mask);
    out[1] = (a[1] & nm) | (b[1] & mask);
    out[2] = (a[2] & nm) | (b[2] & mask);
    out[3] = (a[3] & nm) | (b[3] & mask);
}

/* ============================================================================
 * Fixed-Step SafeGCD62 (delta_0 = 1/2, zeta_0 = -1, 10 x 62 = 620 >= 590)
 * ============================================================================ */

static inline sfj_i128_t p256_ct_i128_asr62(sfj_i128_t x) {
    sfj_u128_t ux = (sfj_u128_t)x;
    sfj_u128_t sign = (sfj_u128_t)0 - (ux >> 127);
    sfj_u128_t shifted = (ux >> 62) | (sign << 66);
    return (sfj_i128_t)shifted;
}

static inline int64_t p256_ct_u64_to_i64(uint64_t u) {
    return (int64_t)u;
}

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
static int64_t p256_ct_divsteps62_half(
    int64_t zeta, uint64_t f0, uint64_t g0, int64_t out_uvqr[4])
{
    uint64_t f = f0, g = g0;
    uint64_t u = 1ULL, v = 0ULL, q = 0ULL, r = 1ULL;
    uint64_t uz = (uint64_t)zeta;

#define P256_CT_DS_STEP()                                                       \
    do {                                                                        \
        uint64_t g_odd = g & 1ULL;                                              \
        uint64_t zeta_neg = uz >> 63;                                           \
        uint64_t c1_m = sfj_p256_ct_barrier_u64(0ULL - (zeta_neg & g_odd));     \
        uint64_t g_m = sfj_p256_ct_barrier_u64(0ULL - g_odd);                   \
        uint64_t nc1_m = ~c1_m;                                                 \
        uint64_t m_add = g_m & nc1_m;                                           \
        uint64_t f_old = f, g_old = g;                                          \
        uint64_t u_old = u, v_old = v, q_old = q, r_old = r;                    \
        uz = (uz ^ c1_m) - 1ULL;                                                \
        f = (f_old & nc1_m) | (g_old & c1_m);                                   \
        g = (g_old + (f_old & m_add) - (f_old & c1_m)) >> 1;                    \
        q = q_old + (u_old & m_add) - (u_old & c1_m);                           \
        r = r_old + (v_old & m_add) - (v_old & c1_m);                           \
        u = ((u_old & nc1_m) | (q_old & c1_m)) << 1;                            \
        v = ((v_old & nc1_m) | (r_old & c1_m)) << 1;                            \
    } while (0)

#define P256_CT_DS_STEP8()                                                      \
    do {                                                                        \
        P256_CT_DS_STEP(); P256_CT_DS_STEP(); P256_CT_DS_STEP(); P256_CT_DS_STEP(); \
        P256_CT_DS_STEP(); P256_CT_DS_STEP(); P256_CT_DS_STEP(); P256_CT_DS_STEP(); \
    } while (0)

    P256_CT_DS_STEP8(); P256_CT_DS_STEP8(); P256_CT_DS_STEP8(); P256_CT_DS_STEP8();
    P256_CT_DS_STEP8(); P256_CT_DS_STEP8(); P256_CT_DS_STEP8();
    P256_CT_DS_STEP(); P256_CT_DS_STEP(); P256_CT_DS_STEP();
    P256_CT_DS_STEP(); P256_CT_DS_STEP(); P256_CT_DS_STEP();

#undef P256_CT_DS_STEP8
#undef P256_CT_DS_STEP

    out_uvqr[0] = p256_ct_u64_to_i64(u);
    out_uvqr[1] = p256_ct_u64_to_i64(v);
    out_uvqr[2] = p256_ct_u64_to_i64(q);
    out_uvqr[3] = p256_ct_u64_to_i64(r);
    return p256_ct_u64_to_i64(uz);
}

#define P256_CT_LIN2(ACC, A, X, B, Y) \
    ((ACC) + (sfj_i128_t)(A) * (sfj_i128_t)(X) + (sfj_i128_t)(B) * (sfj_i128_t)(Y))
#define P256_CT_LIN3(ACC, A, X, B, Y, C, Z) \
    ((ACC) + (sfj_i128_t)(A) * (sfj_i128_t)(X) + (sfj_i128_t)(B) * (sfj_i128_t)(Y) + (sfj_i128_t)(C) * (sfj_i128_t)(Z))
#define P256_CT_LO62(X) ((int64_t)((uint64_t)(X) & SFJ_SG62_M62))

static void p256_ct_safegcd62_modinv_limbs(
    uint64_t out[4],
    uint64_t x0, uint64_t x1, uint64_t x2, uint64_t x3,
    int64_t mod0, int64_t mod1, int64_t mod2, int64_t mod3, int64_t mod4,
    uint64_t m_inv62,
    int64_t uvqr[4])
{
    int64_t g0 = (int64_t)(x0 & SFJ_SG62_M62);
    int64_t g1 = (int64_t)(((x0 >> 62) | (x1 << 2)) & SFJ_SG62_M62);
    int64_t g2 = (int64_t)(((x1 >> 60) | (x2 << 4)) & SFJ_SG62_M62);
    int64_t g3 = (int64_t)(((x2 >> 58) | (x3 << 6)) & SFJ_SG62_M62);
    int64_t g4 = (int64_t)(x3 >> 56);

    int64_t f0 = mod0, f1 = mod1, f2 = mod2, f3 = mod3, f4 = mod4;
    int64_t d0 = 0LL,  d1 = 0LL,  d2 = 0LL,  d3 = 0LL,  d4 = 0LL;
    int64_t e0 = 1LL,  e1 = 0LL,  e2 = 0LL,  e3 = 0LL,  e4 = 0LL;
    int64_t zeta = -1LL;

    for (uint64_t batch = 0ULL; batch < 9ULL; batch++) {
        zeta = p256_ct_divsteps62_half(zeta, (uint64_t)f0, (uint64_t)g0, uvqr);
        int64_t u = uvqr[0], v = uvqr[1], q = uvqr[2], r = uvqr[3];

        uint64_t sd_m = sfj_p256_ct_bit_mask(((uint64_t)d4) >> 63);
        uint64_t se_m = sfj_p256_ct_bit_mask(((uint64_t)e4) >> 63);

        uint64_t md_init_u = ((uint64_t)u & sd_m) + ((uint64_t)v & se_m);
        uint64_t me_init_u = ((uint64_t)q & sd_m) + ((uint64_t)r & se_m);
        uint64_t d_delta = ((((uint64_t)u * (uint64_t)d0 +
                              (uint64_t)v * (uint64_t)e0) * m_inv62) +
                            md_init_u) & SFJ_SG62_M62;
        uint64_t e_delta = ((((uint64_t)q * (uint64_t)d0 +
                              (uint64_t)r * (uint64_t)e0) * m_inv62) +
                            me_init_u) & SFJ_SG62_M62;
        int64_t md = p256_ct_u64_to_i64(md_init_u - d_delta);
        int64_t me = p256_ct_u64_to_i64(me_init_u - e_delta);

        sfj_i128_t cd = P256_CT_LIN3((sfj_i128_t)0, u, d0, v, e0, md, mod0);
        cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d1, v, e1, md, mod1);
        int64_t nd0 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d2, v, e2, md, mod2);
        int64_t nd1 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d3, v, e3, md, mod3);
        int64_t nd2 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d4, v, e4, md, mod4);
        int64_t nd3 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        int64_t nd4 = (int64_t)cd;

        sfj_i128_t ce = P256_CT_LIN3((sfj_i128_t)0, q, d0, r, e0, me, mod0);
        ce = p256_ct_i128_asr62(ce);
        ce = P256_CT_LIN3(ce, q, d1, r, e1, me, mod1);
        int64_t ne0 = P256_CT_LO62(ce); ce = p256_ct_i128_asr62(ce);
        ce = P256_CT_LIN3(ce, q, d2, r, e2, me, mod2);
        int64_t ne1 = P256_CT_LO62(ce); ce = p256_ct_i128_asr62(ce);
        ce = P256_CT_LIN3(ce, q, d3, r, e3, me, mod3);
        int64_t ne2 = P256_CT_LO62(ce); ce = p256_ct_i128_asr62(ce);
        ce = P256_CT_LIN3(ce, q, d4, r, e4, me, mod4);
        int64_t ne3 = P256_CT_LO62(ce); ce = p256_ct_i128_asr62(ce);
        int64_t ne4 = (int64_t)ce;

        d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;
        e0 = ne0; e1 = ne1; e2 = ne2; e3 = ne3; e4 = ne4;

        sfj_i128_t cf = P256_CT_LIN2((sfj_i128_t)0, u, f0, v, g0);
        cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f1, v, g1);
        int64_t nf0 = P256_CT_LO62(cf); cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f2, v, g2);
        int64_t nf1 = P256_CT_LO62(cf); cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f3, v, g3);
        int64_t nf2 = P256_CT_LO62(cf); cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f4, v, g4);
        int64_t nf3 = P256_CT_LO62(cf); cf = p256_ct_i128_asr62(cf);
        int64_t nf4 = (int64_t)cf;

        sfj_i128_t cg = P256_CT_LIN2((sfj_i128_t)0, q, f0, r, g0);
        cg = p256_ct_i128_asr62(cg);
        cg = P256_CT_LIN2(cg, q, f1, r, g1);
        int64_t ng0 = P256_CT_LO62(cg); cg = p256_ct_i128_asr62(cg);
        cg = P256_CT_LIN2(cg, q, f2, r, g2);
        int64_t ng1 = P256_CT_LO62(cg); cg = p256_ct_i128_asr62(cg);
        cg = P256_CT_LIN2(cg, q, f3, r, g3);
        int64_t ng2 = P256_CT_LO62(cg); cg = p256_ct_i128_asr62(cg);
        cg = P256_CT_LIN2(cg, q, f4, r, g4);
        int64_t ng3 = P256_CT_LO62(cg); cg = p256_ct_i128_asr62(cg);
        int64_t ng4 = (int64_t)cg;

        f0 = nf0; f1 = nf1; f2 = nf2; f3 = nf3; f4 = nf4;
        g0 = ng0; g1 = ng1; g2 = ng2; g3 = ng3; g4 = ng4;
    }

    {
        zeta = p256_ct_divsteps62_half(zeta, (uint64_t)f0, (uint64_t)g0, uvqr);
        int64_t u = uvqr[0], v = uvqr[1];

        uint64_t sd_m = sfj_p256_ct_bit_mask(((uint64_t)d4) >> 63);
        uint64_t se_m = sfj_p256_ct_bit_mask(((uint64_t)e4) >> 63);

        uint64_t md_init_u = ((uint64_t)u & sd_m) + ((uint64_t)v & se_m);
        uint64_t d_delta = ((((uint64_t)u * (uint64_t)d0 +
                              (uint64_t)v * (uint64_t)e0) * m_inv62) +
                            md_init_u) & SFJ_SG62_M62;
        int64_t md = p256_ct_u64_to_i64(md_init_u - d_delta);

        sfj_i128_t cd = P256_CT_LIN3((sfj_i128_t)0, u, d0, v, e0, md, mod0);
        cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d1, v, e1, md, mod1);
        int64_t nd0 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d2, v, e2, md, mod2);
        int64_t nd1 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d3, v, e3, md, mod3);
        int64_t nd2 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        cd = P256_CT_LIN3(cd, u, d4, v, e4, md, mod4);
        int64_t nd3 = P256_CT_LO62(cd); cd = p256_ct_i128_asr62(cd);
        int64_t nd4 = (int64_t)cd;

        sfj_i128_t cf = P256_CT_LIN2((sfj_i128_t)0, u, f0, v, g0);
        cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f1, v, g1);
        cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f2, v, g2);
        cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f3, v, g3);
        cf = p256_ct_i128_asr62(cf);
        cf = P256_CT_LIN2(cf, u, f4, v, g4);
        cf = p256_ct_i128_asr62(cf);
        f4 = (int64_t)cf;

        d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;
    }

    {
        uint64_t m1 = sfj_p256_ct_bit_mask(((uint64_t)d4) >> 63);
        uint64_t c = (uint64_t)d0 + ((uint64_t)mod0 & m1);
        d0 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d1 + ((uint64_t)mod1 & m1);
        d1 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d2 + ((uint64_t)mod2 & m1);
        d2 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d3 + ((uint64_t)mod3 & m1);
        d3 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        d4 = p256_ct_u64_to_i64((uint64_t)d4 + c + ((uint64_t)mod4 & m1));
    }
    {
        uint64_t fm = sfj_p256_ct_bit_mask(((uint64_t)f4) >> 63);
        uint64_t nfm = ~fm;

        uint64_t c = 0ULL - (uint64_t)d0;
        int64_t ng0 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        c -= (uint64_t)d1;
        int64_t ng1 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        c -= (uint64_t)d2;
        int64_t ng2 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        c -= (uint64_t)d3;
        int64_t ng3 = (int64_t)(c & SFJ_SG62_M62); c = 0ULL - (c >> 63);
        int64_t ng4 = p256_ct_u64_to_i64(c - (uint64_t)d4);

        d0 = p256_ct_u64_to_i64(((uint64_t)d0 & nfm) | ((uint64_t)ng0 & fm));
        d1 = p256_ct_u64_to_i64(((uint64_t)d1 & nfm) | ((uint64_t)ng1 & fm));
        d2 = p256_ct_u64_to_i64(((uint64_t)d2 & nfm) | ((uint64_t)ng2 & fm));
        d3 = p256_ct_u64_to_i64(((uint64_t)d3 & nfm) | ((uint64_t)ng3 & fm));
        d4 = p256_ct_u64_to_i64(((uint64_t)d4 & nfm) | ((uint64_t)ng4 & fm));
    }
    {
        uint64_t m2 = sfj_p256_ct_bit_mask(((uint64_t)d4) >> 63);
        uint64_t c = (uint64_t)d0 + ((uint64_t)mod0 & m2);
        d0 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d1 + ((uint64_t)mod1 & m2);
        d1 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d2 + ((uint64_t)mod2 & m2);
        d2 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        c += (uint64_t)d3 + ((uint64_t)mod3 & m2);
        d3 = (int64_t)(c & SFJ_SG62_M62); c >>= 62;
        d4 = p256_ct_u64_to_i64((uint64_t)d4 + c + ((uint64_t)mod4 & m2));
    }

    uint64_t l0 = (uint64_t)d0, l1 = (uint64_t)d1, l2 = (uint64_t)d2,
             l3 = (uint64_t)d3, l4 = (uint64_t)d4;
    out[0] = l0 | (l1 << 62);
    out[1] = (l1 >> 2) | (l2 << 60);
    out[2] = (l2 >> 4) | (l3 << 58);
    out[3] = (l3 >> 6) | (l4 << 56);

    {
        volatile int64_t *vuv = (volatile int64_t *)uvqr;
        vuv[0] = 0LL; vuv[1] = 0LL; vuv[2] = 0LL; vuv[3] = 0LL;
#if !defined(__CPROVER__) && (defined(__GNUC__) || defined(__clang__))
        __asm__ __volatile__("" :: "r"(vuv) : "memory");
#endif
    }
}

static inline void p256_ct_safegcd62_modinv(
    uint64_t out[4],
    const uint64_t x[4],
    int64_t mod0, int64_t mod1, int64_t mod2, int64_t mod3, int64_t mod4,
    uint64_t m_inv62,
    int64_t uvqr[4])
{
    p256_ct_safegcd62_modinv_limbs(
        out, x[0], x[1], x[2], x[3],
        mod0, mod1, mod2, mod3, mod4, m_inv62, uvqr);
}

#undef P256_CT_LIN2
#undef P256_CT_LIN3
#undef P256_CT_LO62

/* ============================================================================
 * Renes-Costello-Batina Complete Projective Addition (Alg. 5) & Doubling (Alg. 6)
 * for a = -3 (P-256) in Montgomery Fp: zero exceptional cases, zero branches,
 * zero automatic stack arrays (all temporaries live in locked workspace rcb_t).
 * ============================================================================ */

#if !defined(__CPROVER__)
__attribute__((noinline))
#endif
static void p256_rcb_madd_ct(
    p256_proj_t *out,
    const p256_proj_t *p,
    const uint64_t x2[4],
    const uint64_t y2[4],
    uint64_t rcb_t[60])
{
    static const uint64_t bm[4] = {
        SFJ_P256_B_MONT_0, SFJ_P256_B_MONT_1, SFJ_P256_B_MONT_2, SFJ_P256_B_MONT_3
    };
    uint64_t *t0  = rcb_t + 0U;
    uint64_t *t1  = rcb_t + 4U;
    uint64_t *t3  = rcb_t + 8U;
    uint64_t *t4  = rcb_t + 12U;
    uint64_t *u   = rcb_t + 16U;
    uint64_t *bz  = rcb_t + 20U;
    uint64_t *xt  = rcb_t + 24U;
    uint64_t *ap  = rcb_t + 28U;
    uint64_t *am  = rcb_t + 32U;
    uint64_t *bu  = rcb_t + 36U;
    uint64_t *z3  = rcb_t + 40U;
    uint64_t *bb  = rcb_t + 44U;
    uint64_t *cc  = rcb_t + 48U;
    uint64_t *tmp = rcb_t + 52U;

    p256_ct_fp_mul_in(t0, p->x, x2);
    p256_ct_fp_mul_in(t1, p->y, y2);
    p256_ct_fp_add(t3, x2, y2);
    p256_ct_fp_add(t4, p->x, p->y);
    p256_ct_fp_mul_in(t3, t3, t4);
    p256_ct_fp_add(t4, t0, t1);
    p256_ct_fp_sub(t3, t3, t4);

    p256_ct_fp_mul_in(t4, y2, p->z);
    p256_ct_fp_add(t4, t4, p->y);
    p256_ct_fp_mul_in(u, x2, p->z);
    p256_ct_fp_add(u, u, p->x);

    p256_ct_fp_mul_in(bz, bm, p->z);
    p256_ct_fp_sub(xt, u, bz);
    p256_ct_fp_add(tmp, xt, xt);
    p256_ct_fp_add(xt, tmp, xt);

    p256_ct_fp_sub(ap, t1, xt);
    p256_ct_fp_add(am, t1, xt);

    p256_ct_fp_mul_in(bu, bm, u);
    p256_ct_fp_add(tmp, p->z, p->z);
    p256_ct_fp_add(z3, tmp, p->z);
    p256_ct_fp_sub(bb, bu, z3);
    p256_ct_fp_sub(bb, bb, t0);
    p256_ct_fp_add(tmp, bb, bb);
    p256_ct_fp_add(bb, tmp, bb);

    p256_ct_fp_add(tmp, t0, t0);
    p256_ct_fp_add(cc, tmp, t0);
    p256_ct_fp_sub(cc, cc, z3);

    p256_ct_fp_mul_in(out->x, t3, am);
    p256_ct_fp_mul_in(tmp, t4, bb);
    p256_ct_fp_sub(out->x, out->x, tmp);

    p256_ct_fp_mul_in(out->y, am, ap);
    p256_ct_fp_mul_in(tmp, cc, bb);
    p256_ct_fp_add(out->y, out->y, tmp);

    p256_ct_fp_mul_in(out->z, t4, ap);
    p256_ct_fp_mul_in(tmp, t3, cc);
    p256_ct_fp_add(out->z, out->z, tmp);
}

#if !defined(__CPROVER__)
__attribute__((noinline))
#endif
static void p256_rcb_dbl_ct(p256_proj_t *p, uint64_t rcb_t[60]) {
    static const uint64_t bm[4] = {
        SFJ_P256_B_MONT_0, SFJ_P256_B_MONT_1, SFJ_P256_B_MONT_2, SFJ_P256_B_MONT_3
    };
    uint64_t *t0  = rcb_t + 0U;
    uint64_t *t1  = rcb_t + 4U;
    uint64_t *t2  = rcb_t + 8U;
    uint64_t *t3  = rcb_t + 12U;
    uint64_t *u   = rcb_t + 16U;
    uint64_t *bt  = rcb_t + 20U;
    uint64_t *xt  = rcb_t + 24U;
    uint64_t *ap  = rcb_t + 28U;
    uint64_t *am  = rcb_t + 32U;
    uint64_t *bu  = rcb_t + 36U;
    uint64_t *z3  = rcb_t + 40U;
    uint64_t *bb  = rcb_t + 44U;
    uint64_t *cc  = rcb_t + 48U;
    uint64_t *yz  = rcb_t + 52U;
    uint64_t *tmp = rcb_t + 56U;

    p256_ct_fp_sqr_in(t0, p->x);
    p256_ct_fp_sqr_in(t1, p->y);
    p256_ct_fp_sqr_in(t2, p->z);
    p256_ct_fp_mul_in(t3, p->x, p->y);
    p256_ct_fp_add(t3, t3, t3);
    p256_ct_fp_mul_in(u, p->x, p->z);
    p256_ct_fp_add(u, u, u);

    p256_ct_fp_mul_in(bt, bm, t2);
    p256_ct_fp_sub(xt, u, bt);
    p256_ct_fp_add(tmp, xt, xt);
    p256_ct_fp_add(xt, tmp, xt);

    p256_ct_fp_sub(ap, t1, xt);
    p256_ct_fp_add(am, t1, xt);

    p256_ct_fp_mul_in(bu, bm, u);
    p256_ct_fp_add(tmp, t2, t2);
    p256_ct_fp_add(z3, tmp, t2);
    p256_ct_fp_sub(bb, bu, z3);
    p256_ct_fp_sub(bb, bb, t0);
    p256_ct_fp_add(tmp, bb, bb);
    p256_ct_fp_add(bb, tmp, bb);

    p256_ct_fp_add(tmp, t0, t0);
    p256_ct_fp_add(cc, tmp, t0);
    p256_ct_fp_sub(cc, cc, z3);

    p256_ct_fp_mul_in(yz, p->y, p->z);
    p256_ct_fp_add(yz, yz, yz);

    p256_ct_fp_mul_in(p->x, am, t3);
    p256_ct_fp_mul_in(tmp, yz, bb);
    p256_ct_fp_sub(p->x, p->x, tmp);

    p256_ct_fp_mul_in(p->y, am, ap);
    p256_ct_fp_mul_in(tmp, cc, bb);
    p256_ct_fp_add(p->y, p->y, tmp);

    p256_ct_fp_mul_in(p->z, yz, t1);
    p256_ct_fp_add(p->z, p->z, p->z);
    p256_ct_fp_add(p->z, p->z, p->z);
}

/* ============================================================================
 * L1d-Resident 2-Phase w=6 Signed Booth Comb Fixed-Base Scalar Mul (CT)
 * ============================================================================ */

static void p256_ct_booth_scan_row(
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t *row_ptr,
    uint64_t mag,
    uint64_t sign)
{
    uint64_t rx0 = 0ULL, rx1 = 0ULL, rx2 = 0ULL, rx3 = 0ULL;
    uint64_t ry0 = 0ULL, ry1 = 0ULL, ry2 = 0ULL, ry3 = 0ULL;

    for (uint64_t col = 0ULL; col < 32ULL; col++) {
        uint64_t idx = col + 1ULL;
        uint64_t eq_mask = ~sfj_p256_ct_nonzero_mask(idx ^ mag);
        const uint64_t *pt = row_ptr + (col << 3);
        rx0 |= pt[0] & eq_mask;
        rx1 |= pt[1] & eq_mask;
        rx2 |= pt[2] & eq_mask;
        rx3 |= pt[3] & eq_mask;
        ry0 |= pt[4] & eq_mask;
        ry1 |= pt[5] & eq_mask;
        ry2 |= pt[6] & eq_mask;
        ry3 |= pt[7] & eq_mask;
    }

    out_x[0] = rx0; out_x[1] = rx1; out_x[2] = rx2; out_x[3] = rx3;

    /* Pure-register conditional negation of y mod p_256 (zero local stack arrays). */
    uint64_t nz_mask = sfj_p256_ct_nonzero_mask(ry0 | ry1 | ry2 | ry3);
    p256_ct_carry_t bor = 0;
    uint64_t ny0 = P256_CT_SUBB64(SFJ_P256_P0, ry0, 0, &bor) & nz_mask;
    uint64_t ny1 = P256_CT_SUBB64(SFJ_P256_P1, ry1, bor, &bor) & nz_mask;
    uint64_t ny2 = P256_CT_SUBB64(SFJ_P256_P2, ry2, bor, &bor) & nz_mask;
    uint64_t ny3 = P256_CT_SUBB64(SFJ_P256_P3, ry3, bor, &bor) & nz_mask;
    uint64_t smask = sfj_p256_ct_bit_mask(sign);
    uint64_t nsmask = ~smask;
    out_y[0] = (ry0 & nsmask) | (ny0 & smask);
    out_y[1] = (ry1 & nsmask) | (ny1 & smask);
    out_y[2] = (ry2 & nsmask) | (ny2 & smask);
    out_y[3] = (ry3 & nsmask) | (ny3 & smask);
}

static void p256_ct_scalar_mul_base_core(
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4],
    sfj_arm64_sign_ws_t *ws)
{
    static const uint64_t zero[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    static const uint64_t r_mont[4] = {
        SFJ_P256_R_MONT_0, SFJ_P256_R_MONT_1, SFJ_P256_R_MONT_2, SFJ_P256_R_MONT_3
    };
    uint64_t k0 = k[0], k1 = k[1], k2 = k[2], k3 = k[3];
    p256_proj_t *acc = &ws->scratch.acc;
    p256_proj_t *nxt = &ws->scratch.nxt;
    uint64_t *px = ws->scratch.px;
    uint64_t *py = ws->scratch.py;

    /* Phase 1: Odd 6-bit Booth digits d_{2i+1} for i = 0..20 */
    uint64_t s0 = (k0 >> 5) | (k1 << 59);
    uint64_t s1 = (k1 >> 5) | (k2 << 59);
    uint64_t s2 = (k2 >> 5) | (k3 << 59);
    uint64_t s3 = (k3 >> 5);

    {
        uint64_t v = s0 & 0x7FULL;
        uint64_t sign = (v >> 6) & 1ULL;
        uint64_t smask = sfj_p256_ct_bit_mask(sign);
        uint64_t mag = (((v ^ smask) & 0x7FULL) + 1ULL) >> 1;
        p256_ct_booth_scan_row(px, py, sfj_p256_precomp_ct_table, mag, sign);
        uint64_t nz = sfj_p256_ct_nonzero_mask(mag);
        p256_ct_cselect_mask(acc->x, zero, px, nz);
        p256_ct_cselect_mask(acc->y, r_mont, py, nz);
        p256_ct_cselect_mask(acc->z, zero, r_mont, nz);
        s0 = (s0 >> 12) | (s1 << 52);
        s1 = (s1 >> 12) | (s2 << 52);
        s2 = (s2 >> 12) | (s3 << 52);
        s3 >>= 12;
    }

    for (uint64_t row = 1ULL; row < 21ULL; row++) {
        uint64_t v = s0 & 0x7FULL;
        uint64_t sign = (v >> 6) & 1ULL;
        uint64_t smask = sfj_p256_ct_bit_mask(sign);
        uint64_t mag = (((v ^ smask) & 0x7FULL) + 1ULL) >> 1;
        p256_ct_booth_scan_row(px, py, sfj_p256_precomp_ct_table + (row << 8), mag, sign);
        p256_rcb_madd_ct(nxt, acc, px, py, ws->scratch.rcb_t);
        uint64_t nz = sfj_p256_ct_nonzero_mask(mag);
        p256_ct_cselect_mask(acc->x, acc->x, nxt->x, nz);
        p256_ct_cselect_mask(acc->y, acc->y, nxt->y, nz);
        p256_ct_cselect_mask(acc->z, acc->z, nxt->z, nz);
        s0 = (s0 >> 12) | (s1 << 52);
        s1 = (s1 >> 12) | (s2 << 52);
        s2 = (s2 >> 12) | (s3 << 52);
        s3 >>= 12;
    }

    for (uint64_t d = 0ULL; d < 6ULL; d++) {
        p256_rcb_dbl_ct(acc, ws->scratch.rcb_t);
    }

    /* Phase 2: Even 6-bit Booth digits d_{2i} for i = 0..21 */
    s0 = k0 << 1;
    s1 = (k1 << 1) | (k0 >> 63);
    s2 = (k2 << 1) | (k1 >> 63);
    s3 = (k3 << 1) | (k2 >> 63);
    uint64_t s4 = k3 >> 63;

    for (uint64_t row = 0ULL; row < 22ULL; row++) {
        uint64_t v = s0 & 0x7FULL;
        uint64_t sign = (v >> 6) & 1ULL;
        uint64_t smask = sfj_p256_ct_bit_mask(sign);
        uint64_t mag = (((v ^ smask) & 0x7FULL) + 1ULL) >> 1;
        p256_ct_booth_scan_row(px, py, sfj_p256_precomp_ct_table + (row << 8), mag, sign);
        p256_rcb_madd_ct(nxt, acc, px, py, ws->scratch.rcb_t);
        uint64_t nz = sfj_p256_ct_nonzero_mask(mag);
        p256_ct_cselect_mask(acc->x, acc->x, nxt->x, nz);
        p256_ct_cselect_mask(acc->y, acc->y, nxt->y, nz);
        p256_ct_cselect_mask(acc->z, acc->z, nxt->z, nz);
        s0 = (s0 >> 12) | (s1 << 52);
        s1 = (s1 >> 12) | (s2 << 52);
        s2 = (s2 >> 12) | (s3 << 52);
        s3 = (s3 >> 12) | (s4 << 52);
        s4 >>= 12;
    }

    /* Normalize (X_m : Y_m : Z_m) -> canonical affine (x, y) via fixed-step SafeGCD62 */
    p256_ct_fp_from_mont(ws->scratch.z_std, acc->z);
    p256_ct_safegcd62_modinv(
        ws->scratch.z_inv, ws->scratch.z_std,
        (int64_t)SFJ_P256_PM62_0, (int64_t)SFJ_P256_PM62_1,
        (int64_t)SFJ_P256_PM62_2, (int64_t)SFJ_P256_PM62_3,
        (int64_t)SFJ_P256_PM62_4, SFJ_P256_P_INV62,
        ws->scratch.sg_uvqr_i64);

    p256_ct_fp_mul(out_x, acc->x, ws->scratch.z_inv);
    p256_ct_fp_mul(out_y, acc->y, ws->scratch.z_inv);

    k0 = sfj_p256_ct_barrier_u64(0ULL); k1 = sfj_p256_ct_barrier_u64(0ULL);
    k2 = sfj_p256_ct_barrier_u64(0ULL); k3 = sfj_p256_ct_barrier_u64(0ULL);
    s0 = sfj_p256_ct_barrier_u64(0ULL); s1 = sfj_p256_ct_barrier_u64(0ULL);
    s2 = sfj_p256_ct_barrier_u64(0ULL); s3 = sfj_p256_ct_barrier_u64(0ULL);
    s4 = sfj_p256_ct_barrier_u64(0ULL);
    (void)k0; (void)k1; (void)k2; (void)k3;
    (void)s0; (void)s1; (void)s2; (void)s3; (void)s4;
}

/* ============================================================================
 * Exported CT Entrypoints
 *
 * Single-outer PSTATE.DIT ownership (V032-H-022) & Locked Workspace Scratch (R1-02):
 * - *_in_dit helpers execute ZERO DIT enter/leave transitions and store ALL
 *   transitive secret intermediates in caller/locked sfj_arm64_sign_ws_t *ws,
 *   explicitly wiping + readback-verifying ws->scratch inside DIT before exit.
 * - Direct standalone entrypoints acquire a guarded mlocked fallback slot and
 *   retain their own sfj_arm_dit_enter/leave bracket.
 * ============================================================================ */

#ifndef SFJ_P256_CT_IN_DIT_LINKAGE
#if defined(__GNUC__) || defined(__clang__)
#define SFJ_P256_CT_IN_DIT_LINKAGE __attribute__((visibility("hidden"), noinline))
#else
#define SFJ_P256_CT_IN_DIT_LINKAGE SFJ_HIDDEN
#endif
#endif

SFJ_P256_CT_IN_DIT_LINKAGE void sfj_p256_scalar_mul_base_ct_arm_in_dit(
    uint64_t out_x[4], uint64_t out_y[4], const uint64_t k[4],
    sfj_arm64_sign_ws_t *ws)
{
    p256_ct_scalar_mul_base_core(out_x, out_y, k, ws);
    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t keep = ~sfj_p256_ct_nonzero_mask(wipe_or);
    out_x[0] &= keep; out_x[1] &= keep; out_x[2] &= keep; out_x[3] &= keep;
    out_y[0] &= keep; out_y[1] &= keep; out_y[2] &= keep; out_y[3] &= keep;
}

SFJ_HIDDEN void sfj_p256_scalar_mul_base_ct_arm(
    uint64_t out_x[4], uint64_t out_y[4], const uint64_t k[4])
{
    sfj_arm64_sign_ws_t *ws = sfj_arm64_ws_acquire_standalone();
    uint64_t saved_dit = sfj_arm_dit_enter();
    sfj_p256_scalar_mul_base_ct_arm_in_dit(out_x, out_y, k, ws);
    sfj_arm_dit_leave(saved_dit);
    sfj_arm64_ws_release_fallback(ws);
}

SFJ_ALWAYS_INLINE sfj_u256_t p256_ct_fn_mul_val(sfj_u256_t a, sfj_u256_t b)
{
    sfj_u512_t t1 = sfj_mul_4x4(a.v0, a.v1, a.v2, a.v3, b.v0, b.v1, b.v2, b.v3);
    sfj_u256_t mid = sfj_p256_fn_mont_reduce512_val(t1);
    sfj_u512_t t2 = sfj_mul_4x4(mid.v0, mid.v1, mid.v2, mid.v3,
                                SFJ_P256_FN_R2_0, SFJ_P256_FN_R2_1,
                                SFJ_P256_FN_R2_2, SFJ_P256_FN_R2_3);
    return sfj_p256_fn_mont_reduce512_val(t2);
}

SFJ_ALWAYS_INLINE sfj_u256_t p256_ct_fn_add_val(sfj_u256_t a, sfj_u256_t b)
{
    uint64_t c = 0ULL;
    uint64_t u0 = sfj_addc64(a.v0, b.v0, 0ULL, &c);
    uint64_t u1 = sfj_addc64(a.v1, b.v1, c, &c);
    uint64_t u2 = sfj_addc64(a.v2, b.v2, c, &c);
    uint64_t u3 = sfj_addc64(a.v3, b.v3, c, &c);
    return sfj_p256_fn_sub_n_if_ge_val(u0, u1, u2, u3, c);
}

SFJ_P256_CT_IN_DIT_LINKAGE int32_t sfj_p256_sign_core_ct_arm_in_dit(
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t k[4],
    const uint64_t d[4],
    const uint64_t z[4],
    sfj_arm64_sign_ws_t *ws)
{
    /* All transitive secret intermediates (rx, ry, k_inv, projective acc/nxt,
     * RCB temporaries, SafeGCD divsteps) reside strictly in locked ws->scratch
     * with zero automatic thread-stack arrays (R1-02). */

    /* [k]G via L1-resident w=6 Booth comb + RCB complete addition + SafeGCD62 Z^-1 */
    p256_ct_scalar_mul_base_core(ws->scratch.rx, ws->scratch.ry, k, ws);

    /* k_inv = (k mod n_256)^-1 mod n_256 directly into ws->scratch.k_inv */
    {
        sfj_u256_t kr = sfj_p256_fn_sub_n_if_ge_val(k[0], k[1], k[2], k[3], 0ULL);
        p256_ct_safegcd62_modinv_limbs(
            ws->scratch.k_inv, kr.v0, kr.v1, kr.v2, kr.v3,
            (int64_t)SFJ_P256_NM62_0, (int64_t)SFJ_P256_NM62_1,
            (int64_t)SFJ_P256_NM62_2, (int64_t)SFJ_P256_NM62_3,
            (int64_t)SFJ_P256_NM62_4, SFJ_P256_N_INV62,
            ws->scratch.sg_uvqr_i64);
        kr.v0 = sfj_p256_ct_barrier_u64(0ULL);
        kr.v1 = sfj_p256_ct_barrier_u64(0ULL);
        kr.v2 = sfj_p256_ct_barrier_u64(0ULL);
        kr.v3 = sfj_p256_ct_barrier_u64(0ULL);
        (void)kr;
    }

    /* Check k in [1, n_256 - 1] branchlessly directly from caller mlocked buffer k */
    uint64_t k_ok;
    {
        uint64_t k0 = k[0], k1 = k[1], k2 = k[2], k3 = k[3];
        p256_ct_carry_t bor = 0;
        (void)P256_CT_SUBB64(k0, SFJ_P256_N0, 0, &bor);
        (void)P256_CT_SUBB64(k1, SFJ_P256_N1, bor, &bor);
        (void)P256_CT_SUBB64(k2, SFJ_P256_N2, bor, &bor);
        (void)P256_CT_SUBB64(k3, SFJ_P256_N3, bor, &bor);
        uint64_t k_lt_n = sfj_p256_ct_bit_mask((uint64_t)bor);
        uint64_t k_nz   = sfj_p256_ct_nonzero_mask(k0 | k1 | k2 | k3);
        k_ok = k_lt_n & k_nz;
        k0 = sfj_p256_ct_barrier_u64(0ULL); k1 = sfj_p256_ct_barrier_u64(0ULL);
        k2 = sfj_p256_ct_barrier_u64(0ULL); k3 = sfj_p256_ct_barrier_u64(0ULL);
        (void)k0; (void)k1; (void)k2; (void)k3;
    }

    /* r = rx mod n_256, and s = k^-1 * (z + r * d) mod n_256 strictly in registers
     * AFTER all arithmetic subcalls complete, writing outputs BEFORE workspace wipe. */
    sfj_u256_t rr = sfj_p256_fn_sub_n_if_ge_val(
        ws->scratch.rx[0], ws->scratch.rx[1], ws->scratch.rx[2], ws->scratch.rx[3], 0ULL);
    sfj_u256_t dr = sfj_p256_fn_sub_n_if_ge_val(d[0], d[1], d[2], d[3], 0ULL);
    sfj_u256_t rd = p256_ct_fn_mul_val(rr, dr);
    dr.v0 = sfj_p256_ct_barrier_u64(0ULL);
    dr.v1 = sfj_p256_ct_barrier_u64(0ULL);
    dr.v2 = sfj_p256_ct_barrier_u64(0ULL);
    dr.v3 = sfj_p256_ct_barrier_u64(0ULL);
    (void)dr;

    sfj_u256_t zr = sfj_p256_fn_sub_n_if_ge_val(z[0], z[1], z[2], z[3], 0ULL);
    sfj_u256_t z_rd = p256_ct_fn_add_val(zr, rd);
    sfj_u256_t kinv_v = {
        ws->scratch.k_inv[0], ws->scratch.k_inv[1],
        ws->scratch.k_inv[2], ws->scratch.k_inv[3]
    };
    sfj_u256_t sv = p256_ct_fn_mul_val(kinv_v, z_rd);

    uint64_t r_nz = sfj_p256_ct_nonzero_mask(rr.v0 | rr.v1 | rr.v2 | rr.v3);
    uint64_t s_nz = sfj_p256_ct_nonzero_mask(sv.v0 | sv.v1 | sv.v2 | sv.v3);
    uint64_t ok_mask = k_ok & r_nz & s_nz;

    out_r[0] = rr.v0 & ok_mask;
    out_r[1] = rr.v1 & ok_mask;
    out_r[2] = rr.v2 & ok_mask;
    out_r[3] = rr.v3 & ok_mask;

    out_s[0] = sv.v0 & ok_mask;
    out_s[1] = sv.v1 & ok_mask;
    out_s[2] = sv.v2 & ok_mask;
    out_s[3] = sv.v3 & ok_mask;

    rr.v0 = sfj_p256_ct_barrier_u64(0ULL); rr.v1 = sfj_p256_ct_barrier_u64(0ULL);
    rr.v2 = sfj_p256_ct_barrier_u64(0ULL); rr.v3 = sfj_p256_ct_barrier_u64(0ULL);
    sv.v0 = sfj_p256_ct_barrier_u64(0ULL); sv.v1 = sfj_p256_ct_barrier_u64(0ULL);
    sv.v2 = sfj_p256_ct_barrier_u64(0ULL); sv.v3 = sfj_p256_ct_barrier_u64(0ULL);
    rd.v0 = sfj_p256_ct_barrier_u64(0ULL); rd.v1 = sfj_p256_ct_barrier_u64(0ULL);
    rd.v2 = sfj_p256_ct_barrier_u64(0ULL); rd.v3 = sfj_p256_ct_barrier_u64(0ULL);
    z_rd.v0 = sfj_p256_ct_barrier_u64(0ULL); z_rd.v1 = sfj_p256_ct_barrier_u64(0ULL);
    z_rd.v2 = sfj_p256_ct_barrier_u64(0ULL); z_rd.v3 = sfj_p256_ct_barrier_u64(0ULL);
    kinv_v.v0 = sfj_p256_ct_barrier_u64(0ULL); kinv_v.v1 = sfj_p256_ct_barrier_u64(0ULL);
    kinv_v.v2 = sfj_p256_ct_barrier_u64(0ULL); kinv_v.v3 = sfj_p256_ct_barrier_u64(0ULL);
    (void)rr; (void)sv; (void)rd; (void)z_rd; (void)kinv_v;

    /* Explicit workspace wipe + readback verification inside active DIT scope */
    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t wipe_bad = sfj_p256_ct_nonzero_mask(wipe_or);
    uint64_t keep = ~wipe_bad;
    out_r[0] &= keep; out_r[1] &= keep; out_r[2] &= keep; out_r[3] &= keep;
    out_s[0] &= keep; out_s[1] &= keep; out_s[2] &= keep; out_s[3] &= keep;

    uint64_t st_base = (1ULL - (ok_mask & 1ULL)) << 1;
    uint64_t st_final = (st_base & keep) | ((uint64_t)SFJ_ERROR & wipe_bad);
    return (int32_t)st_final;
}

SFJ_HIDDEN int32_t sfj_p256_sign_core_ct_arm(
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t k[4],
    const uint64_t d[4],
    const uint64_t z[4])
{
    sfj_arm64_sign_ws_t *ws = sfj_arm64_ws_acquire_standalone();
    uint64_t saved_dit = sfj_arm_dit_enter();
    int32_t status = sfj_p256_sign_core_ct_arm_in_dit(out_r, out_s, k, d, z, ws);
    sfj_arm_dit_leave(saved_dit);
    sfj_arm64_ws_release_fallback(ws);
    return status;
}
#endif /* SFJ_ARM64_JASMIN_KERNELS */
