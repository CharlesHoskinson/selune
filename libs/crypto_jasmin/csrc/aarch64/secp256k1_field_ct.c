/*
 * Silverfire AArch64 Constant-Time secp256k1 Field & Scalar Kernel TU
 *
 * Compiled strictly with: -std=c11 -O2 -mgeneral-regs-only -fno-lto
 * Verified by:
 *   1. Three-lane CT assembly & LLVM-IR gate (gcc -O2 -S, clang -O2 -S, clang -emit-llvm)
 *      -> ZERO conditional branches (even under distro -fstack-protector-strong),
 *         ZERO udiv/sdiv, native MUL + UMULH verified.
 *   2. CBMC + Bitwuzla bounded safety/bounds/overflow/unwinding proof.
 *   3. PSTATE.DIT runtime guard (sfj_arm_dit_enter/leave) on top-level inversions.
 *   4. Compiler-barriered register scrub before return.
 */

#include "sf_jasmin_abi.h"
#include "secp256k1_field.h"

#if defined(SFJ_ARM64_JASMIN_KERNELS) && !defined(__CPROVER__) && !defined(__CPROVER)

SFJ_HIDDEN void sfj_k1_fp_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_arm_k1_fp_mul(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fp_sqr(uint64_t out[4], const uint64_t a[4])
{
    sfj_arm_k1_fp_sqr(out, a);
}

SFJ_HIDDEN void sfj_k1_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_arm_k1_fp_add(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_arm_k1_fp_sub(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fp_neg(uint64_t out[4], const uint64_t a[4])
{
    sfj_arm_k1_fp_neg(out, a);
}

SFJ_HIDDEN void sfj_k1_fp_cselect(uint64_t out[4], const uint64_t a[4], const uint64_t b[4], uint64_t cond)
{
    sfj_arm_k1_fp_cselect(out, a, b, cond);
}

SFJ_HIDDEN void sfj_k1_fp_inv_ct(uint64_t out[4], const uint64_t a[4])
{
    uint64_t dit = sfj_arm_dit_enter();
    sfj_arm_k1_fp_inv_ct(out, a);
    sfj_arm_dit_leave(dit);
}

SFJ_HIDDEN void sfj_k1_fn_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_arm_k1_fn_mul(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fn_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_arm_k1_fn_add(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fn_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfj_arm_k1_fn_sub(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fn_inv_ct(uint64_t out[4], const uint64_t a[4])
{
    uint64_t dit = sfj_arm_dit_enter();
    sfj_arm_k1_fn_inv_ct(out, a);
    sfj_arm_dit_leave(dit);
}

#else /* C11 reference / CBMC verification path */

/* Straight-line 59 constant-time Bernstein-Yang divsteps (delta = 1/2 via zeta = -(delta + 1/2)),
 * scaled by 8 (u_init = r_init = 8) so matrix division shifts by 62 bits.
 * Zero loops, zero branches, zero signed UB. */
#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
static uint64_t sfj_k1_sg59_divsteps_ct(uint64_t zeta,
                                        uint64_t f0,
                                        uint64_t g0,
                                        uint64_t out_uvqr[4])
{
    uint64_t f = f0;
    uint64_t g = g0;
    uint64_t u = 8ULL;
    uint64_t v = 0ULL;
    uint64_t q = 0ULL;
    uint64_t r = 8ULL;

#define SFJ_SG59_STEP_1()                                                      \
    do {                                                                       \
        uint64_t mask1 = sfj_ct_barrier_u64(0ULL - (zeta >> 63));              \
        uint64_t mask2 = sfj_ct_barrier_u64(0ULL - (g & 1ULL));                \
        uint64_t x = (f ^ mask1) - mask1;                                      \
        uint64_t y = (u ^ mask1) - mask1;                                      \
        uint64_t z = (v ^ mask1) - mask1;                                      \
        g = g + (x & mask2);                                                   \
        q = q + (y & mask2);                                                   \
        r = r + (z & mask2);                                                   \
        uint64_t m = sfj_ct_barrier_u64(mask1 & mask2);                        \
        zeta = (zeta ^ m) - 1ULL;                                              \
        f = f + (g & m);                                                       \
        u = u + (q & m);                                                       \
        v = v + (r & m);                                                       \
        g >>= 1;                                                               \
        u <<= 1;                                                               \
        v <<= 1;                                                               \
    } while (0)

#define SFJ_SG59_STEP_8()                                                      \
    do {                                                                       \
        SFJ_SG59_STEP_1(); SFJ_SG59_STEP_1(); SFJ_SG59_STEP_1(); SFJ_SG59_STEP_1(); \
        SFJ_SG59_STEP_1(); SFJ_SG59_STEP_1(); SFJ_SG59_STEP_1(); SFJ_SG59_STEP_1(); \
    } while (0)

    /* 7 * 8 + 3 = 59 straight-line divsteps. */
    SFJ_SG59_STEP_8();
    SFJ_SG59_STEP_8();
    SFJ_SG59_STEP_8();
    SFJ_SG59_STEP_8();
    SFJ_SG59_STEP_8();
    SFJ_SG59_STEP_8();
    SFJ_SG59_STEP_8();
    SFJ_SG59_STEP_1();
    SFJ_SG59_STEP_1();
    SFJ_SG59_STEP_1();

#undef SFJ_SG59_STEP_8
#undef SFJ_SG59_STEP_1

    out_uvqr[0] = u;
    out_uvqr[1] = v;
    out_uvqr[2] = q;
    out_uvqr[3] = r;
    return zeta;
}

static inline void sfj_k1_sg59_inv_core(uint64_t out[4],
                                        uint64_t x0,
                                        uint64_t x1,
                                        uint64_t x2,
                                        uint64_t x3,
                                        uint64_t mod0,
                                        uint64_t mod1,
                                        uint64_t mod2,
                                        uint64_t mod3,
                                        uint64_t mod4,
                                        uint64_t inv62)
{
    uint64_t f0 = mod0, f1 = mod1, f2 = mod2, f3 = mod3, f4 = mod4;
    uint64_t g0 = x0 & SFJ_SG_M62;
    uint64_t g1 = ((x0 >> 62) | (x1 << 2)) & SFJ_SG_M62;
    uint64_t g2 = ((x1 >> 60) | (x2 << 4)) & SFJ_SG_M62;
    uint64_t g3 = ((x2 >> 58) | (x3 << 6)) & SFJ_SG_M62;
    uint64_t g4 = x3 >> 56;

    uint64_t d0 = 0ULL, d1 = 0ULL, d2 = 0ULL, d3 = 0ULL, d4 = 0ULL;
    uint64_t e0 = 1ULL, e1 = 0ULL, e2 = 0ULL, e3 = 0ULL, e4 = 0ULL;
    uint64_t zeta = ~0ULL; /* -1 in two's complement (delta = 1/2) */

#define SFJ_SG62_DE_STEP(U, V, MD, ND0, ND1, ND2, ND3, ND4)                    \
    do {                                                                       \
        sfj_u128_t _c = sfj_smul128_sn((U), d0) + sfj_smul128_sn((V), e0) +    \
                        sfj_smul128_sn((MD), mod0);                            \
        _c = sfj_asr128_62(_c);                                                \
        _c += sfj_smul128_sn((U), d1) + sfj_smul128_sn((V), e1) +              \
              sfj_smul128_sn((MD), mod1);                                      \
        (ND0) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        _c += sfj_smul128_sn((U), d2) + sfj_smul128_sn((V), e2) +              \
              sfj_smul128_sn((MD), mod2);                                      \
        (ND1) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        _c += sfj_smul128_sn((U), d3) + sfj_smul128_sn((V), e3) +              \
              sfj_smul128_sn((MD), mod3);                                      \
        (ND2) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        _c += sfj_smul128_ss((U), d4) + sfj_smul128_ss((V), e4) +              \
              sfj_smul128_sn((MD), mod4);                                      \
        (ND3) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        (ND4) = (uint64_t)_c;                                                  \
    } while (0)

#define SFJ_SG62_FG_STEP(U, V, NF0, NF1, NF2, NF3, NF4)                        \
    do {                                                                       \
        sfj_u128_t _c = sfj_smul128_sn((U), f0) + sfj_smul128_sn((V), g0);     \
        _c = sfj_asr128_62(_c);                                                \
        _c += sfj_smul128_sn((U), f1) + sfj_smul128_sn((V), g1);               \
        (NF0) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        _c += sfj_smul128_sn((U), f2) + sfj_smul128_sn((V), g2);               \
        (NF1) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        _c += sfj_smul128_sn((U), f3) + sfj_smul128_sn((V), g3);               \
        (NF2) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        _c += sfj_smul128_ss((U), f4) + sfj_smul128_ss((V), g4);               \
        (NF3) = (uint64_t)_c & SFJ_SG_M62; _c = sfj_asr128_62(_c);             \
        (NF4) = (uint64_t)_c;                                                  \
    } while (0)

#define SFJ_SG59_BATCH_FULL()                                                  \
    do {                                                                       \
        zeta = sfj_k1_sg59_divsteps_ct(zeta, f0, g0, out);                     \
        uint64_t _u = out[0], _v = out[1], _q = out[2], _r = out[3];           \
        uint64_t _sd = sfj_ct_barrier_u64(0ULL - (d4 >> 63));                  \
        uint64_t _se = sfj_ct_barrier_u64(0ULL - (e4 >> 63));                  \
        uint64_t _mdi = (_u & _sd) + (_v & _se);                               \
        uint64_t _mei = (_q & _sd) + (_r & _se);                               \
        uint64_t _dd = (((_u * d0 + _v * e0) * inv62) + _mdi) & SFJ_SG_M62;    \
        uint64_t _ed = (((_q * d0 + _r * e0) * inv62) + _mei) & SFJ_SG_M62;    \
        uint64_t _md = _mdi - _dd;                                             \
        uint64_t _me = _mei - _ed;                                             \
        uint64_t _nd0, _nd1, _nd2, _nd3, _nd4;                                 \
        uint64_t _ne0, _ne1, _ne2, _ne3, _ne4;                                 \
        uint64_t _nf0, _nf1, _nf2, _nf3, _nf4;                                 \
        uint64_t _ng0, _ng1, _ng2, _ng3, _ng4;                                 \
        SFJ_SG62_DE_STEP(_u, _v, _md, _nd0, _nd1, _nd2, _nd3, _nd4);           \
        SFJ_SG62_DE_STEP(_q, _r, _me, _ne0, _ne1, _ne2, _ne3, _ne4);           \
        SFJ_SG62_FG_STEP(_u, _v, _nf0, _nf1, _nf2, _nf3, _nf4);                \
        SFJ_SG62_FG_STEP(_q, _r, _ng0, _ng1, _ng2, _ng3, _ng4);                \
        d0 = _nd0; d1 = _nd1; d2 = _nd2; d3 = _nd3; d4 = _nd4;                 \
        e0 = _ne0; e1 = _ne1; e2 = _ne2; e3 = _ne3; e4 = _ne4;                 \
        f0 = _nf0; f1 = _nf1; f2 = _nf2; f3 = _nf3; f4 = _nf4;                 \
        g0 = _ng0; g1 = _ng1; g2 = _ng2; g3 = _ng3; g4 = _ng4;                 \
    } while (0)

    /* 9 full batches (531 divsteps) + 1 final batch (59 divsteps) = 590 divsteps. */
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();
    SFJ_SG59_BATCH_FULL();

    /* Final 10th batch: only d and sign(f) are needed (g == 0 after 590 divsteps). */
    {
        zeta = sfj_k1_sg59_divsteps_ct(zeta, f0, g0, out);
        uint64_t _u = out[0], _v = out[1];
        uint64_t _sd = sfj_ct_barrier_u64(0ULL - (d4 >> 63));
        uint64_t _se = sfj_ct_barrier_u64(0ULL - (e4 >> 63));
        uint64_t _mdi = (_u & _sd) + (_v & _se);
        uint64_t _dd = (((_u * d0 + _v * e0) * inv62) + _mdi) & SFJ_SG_M62;
        uint64_t _md = _mdi - _dd;
        uint64_t _nd0, _nd1, _nd2, _nd3, _nd4;
        uint64_t _nf0, _nf1, _nf2, _nf3, _nf4;
        SFJ_SG62_DE_STEP(_u, _v, _md, _nd0, _nd1, _nd2, _nd3, _nd4);
        SFJ_SG62_FG_STEP(_u, _v, _nf0, _nf1, _nf2, _nf3, _nf4);
        d0 = _nd0; d1 = _nd1; d2 = _nd2; d3 = _nd3; d4 = _nd4;
        f4 = _nf4;
        (void)_nf0; (void)_nf1; (void)_nf2; (void)_nf3;
    }

#undef SFJ_SG59_BATCH_FULL
#undef SFJ_SG62_FG_STEP
#undef SFJ_SG62_DE_STEP

    /* Normalize d in (-2M, M) with sign(f) in {-1, +1} into canonical [0, M):
     *   1. If d < 0: d += M
     *   2. If f < 0: d = -d
     *   3. If d < 0: d += M
     */
    {
        uint64_t m1 = sfj_ct_barrier_u64(0ULL - (d4 >> 63));
        uint64_t c = d0 + (mod0 & m1); d0 = c & SFJ_SG_M62; c >>= 62;
        c += d1 + (mod1 & m1); d1 = c & SFJ_SG_M62; c >>= 62;
        c += d2 + (mod2 & m1); d2 = c & SFJ_SG_M62; c >>= 62;
        c += d3 + (mod3 & m1); d3 = c & SFJ_SG_M62; c >>= 62;
        d4 = d4 + c + (mod4 & m1);
    }

    {
        uint64_t fm = sfj_ct_barrier_u64(0ULL - (f4 >> 63));
        uint64_t c = 0ULL - d0;
        uint64_t ng0 = c & SFJ_SG_M62; c = 0ULL - (c >> 63);
        c -= d1;
        uint64_t ng1 = c & SFJ_SG_M62; c = 0ULL - (c >> 63);
        c -= d2;
        uint64_t ng2 = c & SFJ_SG_M62; c = 0ULL - (c >> 63);
        c -= d3;
        uint64_t ng3 = c & SFJ_SG_M62; c = 0ULL - (c >> 63);
        uint64_t ng4 = c - d4;

        d0 = sfj_ct_select_u64(d0, ng0, fm);
        d1 = sfj_ct_select_u64(d1, ng1, fm);
        d2 = sfj_ct_select_u64(d2, ng2, fm);
        d3 = sfj_ct_select_u64(d3, ng3, fm);
        d4 = sfj_ct_select_u64(d4, ng4, fm);
    }

    {
        uint64_t m2 = sfj_ct_barrier_u64(0ULL - (d4 >> 63));
        uint64_t c = d0 + (mod0 & m2); d0 = c & SFJ_SG_M62; c >>= 62;
        c += d1 + (mod1 & m2); d1 = c & SFJ_SG_M62; c >>= 62;
        c += d2 + (mod2 & m2); d2 = c & SFJ_SG_M62; c >>= 62;
        c += d3 + (mod3 & m2); d3 = c & SFJ_SG_M62; c >>= 62;
        d4 = d4 + c + (mod4 & m2);
    }

    out[0] = d0 | (d1 << 62);
    out[1] = (d1 >> 2) | (d2 << 60);
    out[2] = (d2 >> 4) | (d3 << 58);
    out[3] = (d3 >> 6) | (d4 << 56);

    /* Compiler-barriered register scrub of all transient scalar state. */
    f0 = sfj_ct_barrier_u64(0ULL); f1 = sfj_ct_barrier_u64(0ULL);
    f2 = sfj_ct_barrier_u64(0ULL); f3 = sfj_ct_barrier_u64(0ULL);
    f4 = sfj_ct_barrier_u64(0ULL);
    g0 = sfj_ct_barrier_u64(0ULL); g1 = sfj_ct_barrier_u64(0ULL);
    g2 = sfj_ct_barrier_u64(0ULL); g3 = sfj_ct_barrier_u64(0ULL);
    g4 = sfj_ct_barrier_u64(0ULL);
    d0 = sfj_ct_barrier_u64(0ULL); d1 = sfj_ct_barrier_u64(0ULL);
    d2 = sfj_ct_barrier_u64(0ULL); d3 = sfj_ct_barrier_u64(0ULL);
    d4 = sfj_ct_barrier_u64(0ULL);
    e0 = sfj_ct_barrier_u64(0ULL); e1 = sfj_ct_barrier_u64(0ULL);
    e2 = sfj_ct_barrier_u64(0ULL); e3 = sfj_ct_barrier_u64(0ULL);
    e4 = sfj_ct_barrier_u64(0ULL);
    zeta = sfj_ct_barrier_u64(0ULL);
    (void)f0; (void)f1; (void)f2; (void)f3; (void)f4;
    (void)g0; (void)g1; (void)g2; (void)g3; (void)g4;
    (void)d0; (void)d1; (void)d2; (void)d3; (void)d4;
    (void)e0; (void)e1; (void)e2; (void)e3; (void)e4;
    (void)zeta;
}

/* =========================================================================
 * Exported Constant-Time ABI Entrypoints (secp256k1 Fp & Fn)
 * ========================================================================= */

SFJ_HIDDEN void sfj_k1_fp_mul(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
    sfj_k1_fp_mul_inline(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fp_sqr(uint64_t out[4], const uint64_t a[4])
{
    sfj_k1_fp_sqr_inline(out, a);
}

SFJ_HIDDEN void sfj_k1_fp_add(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
    sfj_k1_fp_add_inline(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fp_sub(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
    sfj_k1_fp_sub_inline(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fp_neg(uint64_t out[4], const uint64_t a[4])
{
    sfj_k1_fp_neg_inline(out, a);
}

SFJ_HIDDEN void sfj_k1_fp_cselect(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4],
                                  uint64_t cond)
{
    sfj_k1_fp_cselect_inline(out, a, b, cond);
}

SFJ_HIDDEN void sfj_k1_fp_inv_ct(uint64_t out[4], const uint64_t a[4])
{
    uint64_t dit = sfj_arm_dit_enter();
    uint64_t x0 = a[0], x1 = a[1], x2 = a[2], x3 = a[3];
    /* Canonicalize x mod p_k1 in scalar registers (aliasing-safe). */
    sfj_u128_t c = (sfj_u128_t)x0 + SFJ_K1_P_C;
    uint64_t t0 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)x1; uint64_t t1 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)x2; uint64_t t2 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)x3; uint64_t t3 = (uint64_t)c;
    uint64_t m = sfj_ct_bit_mask((uint64_t)(c >> 64));
    x0 = sfj_ct_select_u64(x0, t0, m);
    x1 = sfj_ct_select_u64(x1, t1, m);
    x2 = sfj_ct_select_u64(x2, t2, m);
    x3 = sfj_ct_select_u64(x3, t3, m);

    sfj_k1_sg59_inv_core(out, x0, x1, x2, x3,
                         SFJ_K1_PM0, SFJ_K1_PM123, SFJ_K1_PM123,
                         SFJ_K1_PM123, SFJ_K1_PM4, SFJ_K1_PINV62);
    sfj_arm_dit_leave(dit);
}

SFJ_HIDDEN void sfj_k1_fn_mul(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
    sfj_k1_fn_mul_inline(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fn_add(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
    sfj_k1_fn_add_inline(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fn_sub(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
    sfj_k1_fn_sub_inline(out, a, b);
}

SFJ_HIDDEN void sfj_k1_fn_inv_ct(uint64_t out[4], const uint64_t a[4])
{
    uint64_t dit = sfj_arm_dit_enter();
    uint64_t x0 = a[0], x1 = a[1], x2 = a[2], x3 = a[3];
    /* Canonicalize x mod n_k1 in scalar registers (aliasing-safe). */
    sfj_u128_t c = (sfj_u128_t)x0 + SFJ_K1_CN0;
    uint64_t t0 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)x1 + SFJ_K1_CN1; uint64_t t1 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)x2 + SFJ_K1_CN2; uint64_t t2 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)x3; uint64_t t3 = (uint64_t)c;
    uint64_t m = sfj_ct_bit_mask((uint64_t)(c >> 64));
    x0 = sfj_ct_select_u64(x0, t0, m);
    x1 = sfj_ct_select_u64(x1, t1, m);
    x2 = sfj_ct_select_u64(x2, t2, m);
    x3 = sfj_ct_select_u64(x3, t3, m);

    sfj_k1_sg59_inv_core(out, x0, x1, x2, x3,
                         SFJ_K1_NM0, SFJ_K1_NM1, SFJ_K1_NM2,
                         SFJ_K1_NM3, SFJ_K1_NM4, SFJ_K1_NINV62);
    sfj_arm_dit_leave(dit);
}
#endif /* SFJ_ARM64_JASMIN_KERNELS */
