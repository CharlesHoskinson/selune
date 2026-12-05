/*
 * NIST P-256 constant-time AArch64 C11 hybrid translation unit.
 * Compiled with: -O2 -mgeneral-regs-only
 * Verified by: 3-lane CT asm check (gcc, clang, LLVM-IR) + CBMC/Bitwuzla + OpenSSL differential tests.
 *
 * Notice: ZERO local stack arrays in exported scalar wrappers (eliminates stack-canary branches),
 * ZERO loops and ZERO conditional branches across all exported CT functions.
 */

#include "p256_field.h"
#include "sf_jasmin_abi.h"

#if defined(SFJ_ARM64_JASMIN_KERNELS) && !defined(__CPROVER__) && !defined(__CPROVER)

void sfj_p256_fp_to_mont(uint64_t out[4], const uint64_t a[4]) {
    sfj_arm_p256_fp_to_mont(out, a);
}

void sfj_p256_fp_from_mont(uint64_t out[4], const uint64_t a[4]) {
    sfj_arm_p256_fp_from_mont(out, a);
}

void sfj_p256_fp_mul_mont(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_arm_p256_fp_mul_mont(out, a, b);
}

void sfj_p256_fp_sqr_mont(uint64_t out[4], const uint64_t a[4]) {
    sfj_arm_p256_fp_sqr_mont(out, a);
}

void sfj_p256_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_arm_p256_fp_add(out, a, b);
}

void sfj_p256_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_arm_p256_fp_sub(out, a, b);
}

void sfj_p256_fp_neg(uint64_t out[4], const uint64_t a[4]) {
    sfj_arm_p256_fp_neg(out, a);
}

void sfj_p256_fp_cselect(uint64_t out[4], const uint64_t a[4], const uint64_t b[4], uint64_t cond) {
    sfj_arm_p256_fp_cselect(out, a, b, cond);
}

void sfj_p256_fp_inv_ct(uint64_t out[4], const uint64_t a[4]) {
    uint64_t dit = sfj_arm_dit_enter();
    sfj_arm_p256_fp_inv_ct(out, a);
    sfj_arm_dit_leave(dit);
}

void sfj_p256_fn_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_arm_p256_fn_mul(out, a, b);
}

void sfj_p256_fn_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_arm_p256_fn_add(out, a, b);
}

void sfj_p256_fn_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_arm_p256_fn_sub(out, a, b);
}

void sfj_p256_fn_inv_ct(uint64_t out[4], const uint64_t a[4]) {
    uint64_t dit = sfj_arm_dit_enter();
    sfj_arm_p256_fn_inv_ct(out, a);
    sfj_arm_dit_leave(dit);
}

#else /* C11 reference / CBMC verification path */

typedef __int128 sfj_i128_t;

/* Explicit 2's-complement signed arithmetic shift right by 62 bits via unsigned bit ops
 * to stay free of signed-shift implementation-defined behavior under CBMC. */
static inline sfj_i128_t sfj_i128_asr62(sfj_i128_t x) {
    sfj_u128_t ux = (sfj_u128_t)x;
    sfj_u128_t sign = (sfj_u128_t)0 - (ux >> 127);
    sfj_u128_t shifted = (ux >> 62) | (sign << 66);
    return (sfj_i128_t)shifted;
}

/* Safe unsigned-to-signed bit reinterpretation without overflow */
static inline int64_t sfj_u64_to_i64(uint64_t u) {
    return (int64_t)u;
}

/* ============================================================================
 * Exported P-256 Fp & Fn Montgomery / Modular Arithmetic (CT)
 * ============================================================================ */

void sfj_p256_fp_to_mont(uint64_t out[4], const uint64_t a[4]) {
    sfj_p256_fp_to_mont_inline(out, a);
}

void sfj_p256_fp_from_mont(uint64_t out[4], const uint64_t a[4]) {
    sfj_p256_fp_from_mont_inline(out, a);
}

void sfj_p256_fp_mul_mont(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_p256_fp_mul_mont_inline(out, a, b);
}

void sfj_p256_fp_sqr_mont(uint64_t out[4], const uint64_t a[4]) {
    sfj_p256_fp_sqr_mont_inline(out, a);
}

void sfj_p256_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_p256_fp_add_inline(out, a, b);
}

void sfj_p256_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_p256_fp_sub_inline(out, a, b);
}

void sfj_p256_fp_neg(uint64_t out[4], const uint64_t a[4]) {
    sfj_p256_fp_neg_inline(out, a);
}

void sfj_p256_fp_cselect(uint64_t out[4], const uint64_t a[4], const uint64_t b[4], uint64_t cond) {
    sfj_p256_fp_cselect_inline(out, a, b, cond);
}

void sfj_p256_fn_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_p256_fn_mul_inline(out, a, b);
}

void sfj_p256_fn_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_p256_fn_add_inline(out, a, b);
}

void sfj_p256_fn_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    sfj_p256_fn_sub_inline(out, a, b);
}

/* ============================================================================
 * Fixed-Step SafeGCD62 (delta_0 = 1/2, zeta_0 = -1, 10 x 62 = 620 >= 590)
 * ============================================================================ */

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
static int64_t sfj_p256_safegcd62_divsteps_half_ct(
    int64_t zeta,
    uint64_t f0,
    uint64_t g0,
    uint64_t out_uvqr[4])
{
    uint64_t f = f0;
    uint64_t g = g0;
    uint64_t u = 1ULL;
    uint64_t v = 0ULL;
    uint64_t q = 0ULL;
    uint64_t r = 1ULL;
    uint64_t uz = (uint64_t)zeta;

#define SFJ_SG62_STEP()                                                         \
    do {                                                                        \
        uint64_t g_odd = g & 1ULL;                                              \
        uint64_t zeta_neg = uz >> 63;                                           \
        uint64_t c1_m = sfj_p256_ct_barrier_u64(0ULL - (zeta_neg & g_odd));     \
        uint64_t g_m = sfj_p256_ct_barrier_u64(0ULL - g_odd);                   \
        uint64_t nc1_m = ~c1_m;                                                 \
        uint64_t m_add = g_m & nc1_m;                                           \
        uint64_t f_old = f;                                                     \
        uint64_t g_old = g;                                                     \
        uint64_t u_old = u;                                                     \
        uint64_t v_old = v;                                                     \
        uint64_t q_old = q;                                                     \
        uint64_t r_old = r;                                                     \
        uz = (uz ^ c1_m) - 1ULL;                                                \
        f = (f_old & nc1_m) | (g_old & c1_m);                                   \
        g = (g_old + (f_old & m_add) - (f_old & c1_m)) >> 1;                    \
        q = q_old + (u_old & m_add) - (u_old & c1_m);                           \
        r = r_old + (v_old & m_add) - (v_old & c1_m);                           \
        u = ((u_old & nc1_m) | (q_old & c1_m)) << 1;                            \
        v = ((v_old & nc1_m) | (r_old & c1_m)) << 1;                            \
    } while (0)

#define SFJ_SG62_STEP8()                                                        \
    do {                                                                        \
        SFJ_SG62_STEP(); SFJ_SG62_STEP(); SFJ_SG62_STEP(); SFJ_SG62_STEP();     \
        SFJ_SG62_STEP(); SFJ_SG62_STEP(); SFJ_SG62_STEP(); SFJ_SG62_STEP();     \
    } while (0)

    /* 7*8 + 6 = 62 straight-line divsteps: zero loops, zero conditional branches. */
    SFJ_SG62_STEP8();
    SFJ_SG62_STEP8();
    SFJ_SG62_STEP8();
    SFJ_SG62_STEP8();
    SFJ_SG62_STEP8();
    SFJ_SG62_STEP8();
    SFJ_SG62_STEP8();
    SFJ_SG62_STEP();
    SFJ_SG62_STEP();
    SFJ_SG62_STEP();
    SFJ_SG62_STEP();
    SFJ_SG62_STEP();
    SFJ_SG62_STEP();

#undef SFJ_SG62_STEP8
#undef SFJ_SG62_STEP

    out_uvqr[0] = u;
    out_uvqr[1] = v;
    out_uvqr[2] = q;
    out_uvqr[3] = r;
    return sfj_u64_to_i64(uz);
}

#define SFJ_LIN2(ACC, A, X, B, Y) \
    ((ACC) + (sfj_i128_t)(A) * (sfj_i128_t)(X) + (sfj_i128_t)(B) * (sfj_i128_t)(Y))
#define SFJ_LIN3(ACC, A, X, B, Y, C, Z) \
    ((ACC) + (sfj_i128_t)(A) * (sfj_i128_t)(X) + (sfj_i128_t)(B) * (sfj_i128_t)(Y) + (sfj_i128_t)(C) * (sfj_i128_t)(Z))
#define SFJ_LO62(X) ((int64_t)((uint64_t)(X) & SFJ_SG62_M62))

static inline void sfj_p256_safegcd62_modinv_core(
    uint64_t out[4],
    const uint64_t x[4],
    int64_t mod0, int64_t mod1, int64_t mod2, int64_t mod3, int64_t mod4,
    uint64_t m_inv62)
{
    /* Load x[0..3] before reusing out[0..3] as uvqr scratch (aliasing-safe, zero stack array). */
    uint64_t x0 = x[0], x1 = x[1], x2 = x[2], x3 = x[3];

    int64_t g0 = (int64_t)(x0 & SFJ_SG62_M62);
    int64_t g1 = (int64_t)(((x0 >> 62) | (x1 << 2)) & SFJ_SG62_M62);
    int64_t g2 = (int64_t)(((x1 >> 60) | (x2 << 4)) & SFJ_SG62_M62);
    int64_t g3 = (int64_t)(((x2 >> 58) | (x3 << 6)) & SFJ_SG62_M62);
    int64_t g4 = (int64_t)(x3 >> 56);

    int64_t f0 = mod0, f1 = mod1, f2 = mod2, f3 = mod3, f4 = mod4;
    int64_t d0 = 0LL,  d1 = 0LL,  d2 = 0LL,  d3 = 0LL,  d4 = 0LL;
    int64_t e0 = 1LL,  e1 = 0LL,  e2 = 0LL,  e3 = 0LL,  e4 = 0LL;
    int64_t zeta = -1LL; /* delta_0 = 1/2 => proven worst-case 590 divsteps */

#define SFJ_SG62_BATCH_FULL()                                                   \
    do {                                                                        \
        zeta = sfj_p256_safegcd62_divsteps_half_ct(                             \
            zeta, (uint64_t)f0, (uint64_t)g0, out);                             \
        int64_t u = sfj_u64_to_i64(out[0]);                                     \
        int64_t v = sfj_u64_to_i64(out[1]);                                     \
        int64_t q = sfj_u64_to_i64(out[2]);                                     \
        int64_t r = sfj_u64_to_i64(out[3]);                                     \
                                                                                \
        uint64_t sd_m = sfj_p256_ct_bit_mask(((uint64_t)d4) >> 63);             \
        uint64_t se_m = sfj_p256_ct_bit_mask(((uint64_t)e4) >> 63);             \
                                                                                \
        uint64_t md_init_u = ((uint64_t)u & sd_m) + ((uint64_t)v & se_m);       \
        uint64_t me_init_u = ((uint64_t)q & sd_m) + ((uint64_t)r & se_m);       \
        uint64_t d_delta = ((((uint64_t)u * (uint64_t)d0 +                      \
                              (uint64_t)v * (uint64_t)e0) * m_inv62) +          \
                            md_init_u) & SFJ_SG62_M62;                          \
        uint64_t e_delta = ((((uint64_t)q * (uint64_t)d0 +                      \
                              (uint64_t)r * (uint64_t)e0) * m_inv62) +          \
                            me_init_u) & SFJ_SG62_M62;                          \
        int64_t md = sfj_u64_to_i64(md_init_u - d_delta);                       \
        int64_t me = sfj_u64_to_i64(me_init_u - e_delta);                       \
                                                                                \
        sfj_i128_t cd = SFJ_LIN3((sfj_i128_t)0, u, d0, v, e0, md, mod0);        \
        cd = sfj_i128_asr62(cd);                                                \
        cd = SFJ_LIN3(cd, u, d1, v, e1, md, mod1);                              \
        int64_t nd0 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);                    \
        cd = SFJ_LIN3(cd, u, d2, v, e2, md, mod2);                              \
        int64_t nd1 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);                    \
        cd = SFJ_LIN3(cd, u, d3, v, e3, md, mod3);                              \
        int64_t nd2 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);                    \
        cd = SFJ_LIN3(cd, u, d4, v, e4, md, mod4);                              \
        int64_t nd3 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);                    \
        int64_t nd4 = (int64_t)cd;                                              \
                                                                                \
        sfj_i128_t ce = SFJ_LIN3((sfj_i128_t)0, q, d0, r, e0, me, mod0);        \
        ce = sfj_i128_asr62(ce);                                                \
        ce = SFJ_LIN3(ce, q, d1, r, e1, me, mod1);                              \
        int64_t ne0 = SFJ_LO62(ce); ce = sfj_i128_asr62(ce);                    \
        ce = SFJ_LIN3(ce, q, d2, r, e2, me, mod2);                              \
        int64_t ne1 = SFJ_LO62(ce); ce = sfj_i128_asr62(ce);                    \
        ce = SFJ_LIN3(ce, q, d3, r, e3, me, mod3);                              \
        int64_t ne2 = SFJ_LO62(ce); ce = sfj_i128_asr62(ce);                    \
        ce = SFJ_LIN3(ce, q, d4, r, e4, me, mod4);                              \
        int64_t ne3 = SFJ_LO62(ce); ce = sfj_i128_asr62(ce);                    \
        int64_t ne4 = (int64_t)ce;                                              \
                                                                                \
        d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;                       \
        e0 = ne0; e1 = ne1; e2 = ne2; e3 = ne3; e4 = ne4;                       \
                                                                                \
        sfj_i128_t cf = SFJ_LIN2((sfj_i128_t)0, u, f0, v, g0);                  \
        cf = sfj_i128_asr62(cf);                                                \
        cf = SFJ_LIN2(cf, u, f1, v, g1);                                        \
        int64_t nf0 = SFJ_LO62(cf); cf = sfj_i128_asr62(cf);                    \
        cf = SFJ_LIN2(cf, u, f2, v, g2);                                        \
        int64_t nf1 = SFJ_LO62(cf); cf = sfj_i128_asr62(cf);                    \
        cf = SFJ_LIN2(cf, u, f3, v, g3);                                        \
        int64_t nf2 = SFJ_LO62(cf); cf = sfj_i128_asr62(cf);                    \
        cf = SFJ_LIN2(cf, u, f4, v, g4);                                        \
        int64_t nf3 = SFJ_LO62(cf); cf = sfj_i128_asr62(cf);                    \
        int64_t nf4 = (int64_t)cf;                                              \
                                                                                \
        sfj_i128_t cg = SFJ_LIN2((sfj_i128_t)0, q, f0, r, g0);                  \
        cg = sfj_i128_asr62(cg);                                                \
        cg = SFJ_LIN2(cg, q, f1, r, g1);                                        \
        int64_t ng0 = SFJ_LO62(cg); cg = sfj_i128_asr62(cg);                    \
        cg = SFJ_LIN2(cg, q, f2, r, g2);                                        \
        int64_t ng1 = SFJ_LO62(cg); cg = sfj_i128_asr62(cg);                    \
        cg = SFJ_LIN2(cg, q, f3, r, g3);                                        \
        int64_t ng2 = SFJ_LO62(cg); cg = sfj_i128_asr62(cg);                    \
        cg = SFJ_LIN2(cg, q, f4, r, g4);                                        \
        int64_t ng3 = SFJ_LO62(cg); cg = sfj_i128_asr62(cg);                    \
        int64_t ng4 = (int64_t)cg;                                              \
                                                                                \
        f0 = nf0; f1 = nf1; f2 = nf2; f3 = nf3; f4 = nf4;                       \
        g0 = ng0; g1 = ng1; g2 = ng2; g3 = ng3; g4 = ng4;                       \
    } while (0)

    /* 9 full batches (558 divsteps) + 1 final batch (62 divsteps) = 620 >= 590 proven bound. */
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();
    SFJ_SG62_BATCH_FULL();

    /* Final 10th batch: only d and sign of f are needed (g == 0 after <= 590 steps). */
    {
        zeta = sfj_p256_safegcd62_divsteps_half_ct(
            zeta, (uint64_t)f0, (uint64_t)g0, out);
        int64_t u = sfj_u64_to_i64(out[0]);
        int64_t v = sfj_u64_to_i64(out[1]);

        uint64_t sd_m = sfj_p256_ct_bit_mask(((uint64_t)d4) >> 63);
        uint64_t se_m = sfj_p256_ct_bit_mask(((uint64_t)e4) >> 63);

        uint64_t md_init_u = ((uint64_t)u & sd_m) + ((uint64_t)v & se_m);
        uint64_t d_delta = ((((uint64_t)u * (uint64_t)d0 +
                              (uint64_t)v * (uint64_t)e0) * m_inv62) +
                            md_init_u) & SFJ_SG62_M62;
        int64_t md = sfj_u64_to_i64(md_init_u - d_delta);

        sfj_i128_t cd = SFJ_LIN3((sfj_i128_t)0, u, d0, v, e0, md, mod0);
        cd = sfj_i128_asr62(cd);
        cd = SFJ_LIN3(cd, u, d1, v, e1, md, mod1);
        int64_t nd0 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);
        cd = SFJ_LIN3(cd, u, d2, v, e2, md, mod2);
        int64_t nd1 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);
        cd = SFJ_LIN3(cd, u, d3, v, e3, md, mod3);
        int64_t nd2 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);
        cd = SFJ_LIN3(cd, u, d4, v, e4, md, mod4);
        int64_t nd3 = SFJ_LO62(cd); cd = sfj_i128_asr62(cd);
        int64_t nd4 = (int64_t)cd;

        sfj_i128_t cf = SFJ_LIN2((sfj_i128_t)0, u, f0, v, g0);
        cf = sfj_i128_asr62(cf);
        cf = SFJ_LIN2(cf, u, f1, v, g1);
        cf = sfj_i128_asr62(cf);
        cf = SFJ_LIN2(cf, u, f2, v, g2);
        cf = sfj_i128_asr62(cf);
        cf = SFJ_LIN2(cf, u, f3, v, g3);
        cf = sfj_i128_asr62(cf);
        cf = SFJ_LIN2(cf, u, f4, v, g4);
        cf = sfj_i128_asr62(cf);
        f4 = (int64_t)cf;

        d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;
    }

#undef SFJ_SG62_BATCH_FULL

    /* Normalize d in (-2M, M) with sign of f in {-1, +1} into canonical [0, M). */
    /* Step 1: if d < 0, d += M => d in (-M, M). */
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
        d4 = sfj_u64_to_i64((uint64_t)d4 + c + ((uint64_t)mod4 & m1));
    }

    /* Step 2: if f < 0, d = -d => d in (-M, M) with d * x == +1 mod M. */
    {
        uint64_t fm = sfj_p256_ct_bit_mask(((uint64_t)f4) >> 63);
        uint64_t nfm = ~fm;

        uint64_t c = 0ULL - (uint64_t)d0;
        int64_t ng0 = (int64_t)(c & SFJ_SG62_M62);
        c = 0ULL - (c >> 63);
        c -= (uint64_t)d1;
        int64_t ng1 = (int64_t)(c & SFJ_SG62_M62);
        c = 0ULL - (c >> 63);
        c -= (uint64_t)d2;
        int64_t ng2 = (int64_t)(c & SFJ_SG62_M62);
        c = 0ULL - (c >> 63);
        c -= (uint64_t)d3;
        int64_t ng3 = (int64_t)(c & SFJ_SG62_M62);
        c = 0ULL - (c >> 63);
        int64_t ng4 = sfj_u64_to_i64(c - (uint64_t)d4);

        d0 = sfj_u64_to_i64(((uint64_t)d0 & nfm) | ((uint64_t)ng0 & fm));
        d1 = sfj_u64_to_i64(((uint64_t)d1 & nfm) | ((uint64_t)ng1 & fm));
        d2 = sfj_u64_to_i64(((uint64_t)d2 & nfm) | ((uint64_t)ng2 & fm));
        d3 = sfj_u64_to_i64(((uint64_t)d3 & nfm) | ((uint64_t)ng3 & fm));
        d4 = sfj_u64_to_i64(((uint64_t)d4 & nfm) | ((uint64_t)ng4 & fm));
    }

    /* Step 3: if d < 0, d += M => d in [0, M). */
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
        d4 = sfj_u64_to_i64((uint64_t)d4 + c + ((uint64_t)mod4 & m2));
    }

    /* Pack canonical 5x62 result [0, M) into 4x64 little-endian limbs.
     * Note: for x == 0, d == 0 and f == M > 0, producing out == 0 (fail-closed). */
    {
        uint64_t l0 = (uint64_t)d0;
        uint64_t l1 = (uint64_t)d1;
        uint64_t l2 = (uint64_t)d2;
        uint64_t l3 = (uint64_t)d3;
        uint64_t l4 = (uint64_t)d4;
        out[0] = l0 | (l1 << 62);
        out[1] = (l1 >> 2) | (l2 << 60);
        out[2] = (l2 >> 4) | (l3 << 58);
        out[3] = (l3 >> 6) | (l4 << 56);
    }

    /* Scrub transient secret state before return. */
    {
        uint64_t s0 = (uint64_t)d0, s1 = (uint64_t)d1, s2 = (uint64_t)d2;
        uint64_t s3 = (uint64_t)d3, s4 = (uint64_t)d4;
        uint64_t t0 = (uint64_t)e0, t1 = (uint64_t)e1, t2 = (uint64_t)e2;
        uint64_t t3 = (uint64_t)e3, t4 = (uint64_t)e4;
        sfj_p256_scrub_u64(&s0); sfj_p256_scrub_u64(&s1); sfj_p256_scrub_u64(&s2);
        sfj_p256_scrub_u64(&s3); sfj_p256_scrub_u64(&s4);
        sfj_p256_scrub_u64(&t0); sfj_p256_scrub_u64(&t1); sfj_p256_scrub_u64(&t2);
        sfj_p256_scrub_u64(&t3); sfj_p256_scrub_u64(&t4);
    }
}

#undef SFJ_LIN2
#undef SFJ_LIN3
#undef SFJ_LO62

void sfj_p256_fp_inv_ct(uint64_t out[4], const uint64_t a[4]) {
    uint64_t dit = sfj_arm_dit_enter();
    sfj_p256_safegcd62_modinv_core(
        out, a,
        (int64_t)SFJ_P256_PM62_0,
        (int64_t)SFJ_P256_PM62_1,
        (int64_t)SFJ_P256_PM62_2,
        (int64_t)SFJ_P256_PM62_3,
        (int64_t)SFJ_P256_PM62_4,
        SFJ_P256_P_INV62);
    sfj_arm_dit_leave(dit);
}

void sfj_p256_fn_inv_ct(uint64_t out[4], const uint64_t a[4]) {
    uint64_t dit = sfj_arm_dit_enter();
    sfj_p256_safegcd62_modinv_core(
        out, a,
        (int64_t)SFJ_P256_NM62_0,
        (int64_t)SFJ_P256_NM62_1,
        (int64_t)SFJ_P256_NM62_2,
        (int64_t)SFJ_P256_NM62_3,
        (int64_t)SFJ_P256_NM62_4,
        SFJ_P256_N_INV62);
    sfj_arm_dit_leave(dit);
}
#endif /* SFJ_ARM64_JASMIN_KERNELS */
