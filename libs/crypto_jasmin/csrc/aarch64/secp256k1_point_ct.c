/*
 * Silverfire AArch64 Constant-Time secp256k1 Signing & Fixed-Base Comb TU
 *
 * Strictly separate from secp256k1_point_pub.c and sf_precomp_secp_pub.c.
 * Compiled strictly with: -std=c11 -O2 -mgeneral-regs-only -fno-lto
 *
 * Properties:
 * - Single-TU static inline over csrc/aarch64/secp256k1_field.h.
 * - Runtime PSTATE.DIT = 1 guard via sfj_arm_dit_enter()/sfj_arm_dit_leave().
 * - L1d-resident signed Booth comb (B=11, t=6, d=4, 264-bit coverage, 22 KiB):
 *   3 complete RCB Alg 9 doublings (6M+2S) + 44 full-row 32-entry branchless
 *   masked table scans + 43 complete RCB Alg 8 mixed additions (11M).
 * - Zero secret branches, zero secret-dependent memory addresses, zero udiv/sdiv,
 *   zero signed UB (CBMC/Bitwuzla + 3-lane GCC/Clang asm & LLVM-IR verified).
 * - Fixed-step 10x59 = 590 Bernstein-Yang SafeGCD for Z^-1 mod p and k^-1 mod n,
 *   fail-closed inv(0) == 0.
 * - Explicit volatile wipe of all local secret scratch before exit.
 */

#define SFJ_SECP_CT_ONLY 1
#include "sf_precomp_secp.h"
#include "secp256k1_field.h"

#if defined(SFJ_ARM64_JASMIN_KERNELS) && !defined(__CPROVER__) && !defined(__CPROVER)

#ifndef SFJ_K1_CT_IN_DIT_LINKAGE
#if defined(__GNUC__) || defined(__clang__)
#define SFJ_K1_CT_IN_DIT_LINKAGE __attribute__((visibility("hidden"), noinline))
#else
#define SFJ_K1_CT_IN_DIT_LINKAGE SFJ_HIDDEN
#endif
#endif

SFJ_K1_CT_IN_DIT_LINKAGE uint64_t sfj_k1_scalar_mul_base_ct_arm_in_dit(
    uint64_t out_xy[8],
    const uint64_t k_in[4],
    const uint64_t *comb_tbl,
    sfj_arm64_sign_ws_t *ws)
{
    uint64_t is_finite = sfj_arm_k1_scalar_mul_base_ct_ws_stack(
        out_xy, k_in, comb_tbl, ws);
    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t keep = ~sfj_ct_nonzero_mask(wipe_or);
    out_xy[0] &= keep; out_xy[1] &= keep; out_xy[2] &= keep; out_xy[3] &= keep;
    out_xy[4] &= keep; out_xy[5] &= keep; out_xy[6] &= keep; out_xy[7] &= keep;
    return is_finite & keep;
}

SFJ_HIDDEN uint64_t sfj_k1_scalar_mul_base_ct_arm(uint64_t out_xy[8],
                                                  const uint64_t k_in[4],
                                                  const uint64_t *comb_tbl)
{
    int args_ok = (out_xy != NULL) && (k_in != NULL) && (comb_tbl != NULL);
    sfj_sigmask_state_t sig = args_ok ? sfj_sigmask_enter() : sfj_sigmask_none();
    sfj_arm64_sign_ws_t *ws = sig.ok ? sfj_arm64_ws_acquire_standalone() : NULL;
    uint64_t is_finite = 0ULL;
    uint64_t saved_dit = 0ULL;
    int dit_before = 0;
    int dit_after = 0;
    uint64_t wipe_or = ~0ULL;
    uint64_t ok = 0ULL;
    uint64_t keep = 0ULL;
    (void)((ws != NULL) ? (
        saved_dit = sfj_arm_dit_enter(),
        dit_before = ((saved_dit & 1ULL) != 0ULL) && (sfj_arm_dit_is_active() != 0),
        is_finite = dit_before
            ? sfj_k1_scalar_mul_base_ct_arm_in_dit(out_xy, k_in, comb_tbl, ws)
            : 0ULL,
        wipe_or = sfj_arm64_ws_wipe_verify_all(ws),
        dit_after = dit_before ? sfj_arm_dit_is_active() : 0,
        ok = (uint64_t)(dit_before && dit_after && (wipe_or == 0ULL)),
        keep = 0ULL - ok,
        out_xy[0] &= keep, out_xy[1] &= keep, out_xy[2] &= keep, out_xy[3] &= keep,
        out_xy[4] &= keep, out_xy[5] &= keep, out_xy[6] &= keep, out_xy[7] &= keep,
        is_finite &= keep,
        sfj_arm_dit_leave(saved_dit),
        sfj_arm64_ws_release_fallback(ws),
        0) : (
        (void)((out_xy != NULL) ? (
            out_xy[0] = 0ULL, out_xy[1] = 0ULL, out_xy[2] = 0ULL, out_xy[3] = 0ULL,
            out_xy[4] = 0ULL, out_xy[5] = 0ULL, out_xy[6] = 0ULL, out_xy[7] = 0ULL, 0) : 0),
        0));
    (void)(sig.ok ? (sfj_sigmask_leave(sig), 0) : 0);
    return is_finite;
}

SFJ_K1_CT_IN_DIT_LINKAGE uint64_t sfj_k1_sign_core_ct_arm_in_dit(
    uint64_t out_rs[8],
    const uint64_t d_in[4],
    const uint64_t k_in[4],
    const uint64_t z_in[4],
    const uint64_t *comb_tbl,
    sfj_arm64_sign_ws_t *ws)
{
    uint64_t status = sfj_arm_k1_sign_core_ct_ws_stack(
        out_rs, d_in, k_in, z_in, comb_tbl, ws);
    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t wipe_bad = sfj_ct_nonzero_mask(wipe_or);
    uint64_t keep = ~wipe_bad;
    out_rs[0] &= keep; out_rs[1] &= keep; out_rs[2] &= keep; out_rs[3] &= keep;
    out_rs[4] &= keep; out_rs[5] &= keep; out_rs[6] &= keep; out_rs[7] &= keep;
    return sfj_ct_select_u64(status, (uint64_t)SFJ_ERROR, wipe_bad);
}

SFJ_HIDDEN uint64_t sfj_k1_sign_core_ct_arm(uint64_t out_rs[8],
                                            const uint64_t d_in[4],
                                            const uint64_t k_in[4],
                                            const uint64_t z_in[4],
                                            const uint64_t *comb_tbl)
{
    int args_ok = (out_rs != NULL) && (d_in != NULL) && (k_in != NULL) &&
                  (z_in != NULL) && (comb_tbl != NULL);
    sfj_sigmask_state_t sig = args_ok ? sfj_sigmask_enter() : sfj_sigmask_none();
    sfj_arm64_sign_ws_t *ws = sig.ok ? sfj_arm64_ws_acquire_standalone() : NULL;
    uint64_t status = (uint64_t)SFJ_ERROR;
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
            ? sfj_k1_sign_core_ct_arm_in_dit(out_rs, d_in, k_in, z_in, comb_tbl, ws)
            : (uint64_t)SFJ_ERROR,
        wipe_or = sfj_arm64_ws_wipe_verify_all(ws),
        dit_after = dit_before ? sfj_arm_dit_is_active() : 0,
        ok = (uint64_t)(dit_before && dit_after && (wipe_or == 0ULL)),
        keep = 0ULL - ok,
        out_rs[0] &= keep, out_rs[1] &= keep, out_rs[2] &= keep, out_rs[3] &= keep,
        out_rs[4] &= keep, out_rs[5] &= keep, out_rs[6] &= keep, out_rs[7] &= keep,
        status = ok ? status : (uint64_t)SFJ_ERROR,
        sfj_arm_dit_leave(saved_dit),
        sfj_arm64_ws_release_fallback(ws),
        0) : (
        (void)((out_rs != NULL) ? (
            out_rs[0] = 0ULL, out_rs[1] = 0ULL, out_rs[2] = 0ULL, out_rs[3] = 0ULL,
            out_rs[4] = 0ULL, out_rs[5] = 0ULL, out_rs[6] = 0ULL, out_rs[7] = 0ULL, 0) : 0),
        0));
    (void)(sig.ok ? (sfj_sigmask_leave(sig), 0) : 0);
    return status;
}

#else /* C11 reference / CBMC verification path */

#define CT_K1_N0 0xbfd25e8cd0364141ULL
#define CT_K1_N1 0xbaaedce6af48a03bULL
#define CT_K1_N2 0xfffffffffffffffeULL
#define CT_K1_N3 0xffffffffffffffffULL

#if defined(__GNUC__) || defined(__clang__)
#define CT_INLINE static inline __attribute__((always_inline))
#define CT_NOINLINE static __attribute__((noinline))
#else
#define CT_INLINE static inline
#define CT_NOINLINE static
#endif

CT_INLINE void ct_wipe4(volatile uint64_t *buf)
{
    buf[0] = 0ULL; buf[1] = 0ULL; buf[2] = 0ULL; buf[3] = 0ULL;
#if !defined(__CPROVER) && (defined(__GNUC__) || defined(__clang__))
    __asm__ __volatile__("" : : "r"(buf) : "memory");
#endif
}

/* =========================================================================
 * Constant-Time Lazy [0, 2^256) 4x64 Fp Arithmetic (Zero Secret Branches)
 * ========================================================================= */

#if !defined(__CPROVER) && defined(__clang__) && defined(__aarch64__)
#define CT_HAS_ADDC 1
CT_INLINE uint64_t ct_addc(uint64_t a, uint64_t b, uint64_t ci, uint64_t *co)
{
    unsigned long c_out;
    unsigned long res = __builtin_addcl((unsigned long)a, (unsigned long)b,
                                        (unsigned long)ci, &c_out);
    *co = (uint64_t)c_out;
    return (uint64_t)res;
}
CT_INLINE uint64_t ct_subc(uint64_t a, uint64_t b, uint64_t bi, uint64_t *bo)
{
    unsigned long b_out;
    unsigned long res = __builtin_subcl((unsigned long)a, (unsigned long)b,
                                        (unsigned long)bi, &b_out);
    *bo = (uint64_t)b_out;
    return (uint64_t)res;
}
#endif

CT_INLINE void ct_fp_reduce512_lazy_regs(uint64_t out[4],
                                         uint64_t r0, uint64_t r1,
                                         uint64_t r2, uint64_t r3,
                                         uint64_t r4, uint64_t r5,
                                         uint64_t r6, uint64_t r7)
{
#ifdef CT_HAS_ADDC
    sfj_u128_t p4 = (sfj_u128_t)r4 * SFJ_K1_P_C;
    sfj_u128_t p5 = (sfj_u128_t)r5 * SFJ_K1_P_C;
    sfj_u128_t p6 = (sfj_u128_t)r6 * SFJ_K1_P_C;
    sfj_u128_t p7 = (sfj_u128_t)r7 * SFJ_K1_P_C;

    uint64_t c = 0, c2 = 0;
    uint64_t s0 = ct_addc(r0, (uint64_t)p4, 0, &c);
    uint64_t s1 = ct_addc(r1, (uint64_t)p5, c, &c);
    uint64_t s2 = ct_addc(r2, (uint64_t)p6, c, &c);
    uint64_t s3 = ct_addc(r3, (uint64_t)p7, c, &c);
    uint64_t s4 = c;

    s1 = ct_addc(s1, (uint64_t)(p4 >> 64), 0, &c);
    s2 = ct_addc(s2, (uint64_t)(p5 >> 64), c, &c);
    s3 = ct_addc(s3, (uint64_t)(p6 >> 64), c, &c);
    s4 = ct_addc(s4, (uint64_t)(p7 >> 64), c, &c);

    sfj_u128_t q4 = (sfj_u128_t)s4 * SFJ_K1_P_C;
    uint64_t t0 = ct_addc(s0, (uint64_t)q4, 0, &c2);
    uint64_t t1 = ct_addc(s1, (uint64_t)(q4 >> 64), c2, &c2);
    uint64_t t2 = ct_addc(s2, 0ULL, c2, &c2);
    uint64_t t3 = ct_addc(s3, 0ULL, c2, &c2);

    uint64_t m2 = sfj_ct_bit_mask(c2);
    t0 = ct_addc(t0, SFJ_K1_P_C & m2, 0, &c);
    out[0] = t0;
    out[1] = t1 + c;
    out[2] = t2;
    out[3] = t3;
#else
    sfj_u128_t acc = (sfj_u128_t)r0 + (sfj_u128_t)r4 * SFJ_K1_P_C;
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r1 + (sfj_u128_t)r5 * SFJ_K1_P_C;
    uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r2 + (sfj_u128_t)r6 * SFJ_K1_P_C;
    uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r3 + (sfj_u128_t)r7 * SFJ_K1_P_C;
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

    uint64_t m2 = sfj_ct_bit_mask(c2);
    acc = (sfj_u128_t)t0 + (SFJ_K1_P_C & m2);
    out[0] = (uint64_t)acc;
    out[1] = t1 + (uint64_t)(acc >> 64);
    out[2] = t2;
    out[3] = t3;
#endif
}

CT_INLINE void ct_fp_mul_lazy(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
    uint64_t r0, r1, r2, r3, r4, r5, r6, r7;
#ifdef CT_HAS_ADDC
    uint64_t c;
    sfj_u128_t p0, p1, p2, p3;

    p0 = (sfj_u128_t)a0 * b0; p1 = (sfj_u128_t)a0 * b1;
    p2 = (sfj_u128_t)a0 * b2; p3 = (sfj_u128_t)a0 * b3;
    r0 = (uint64_t)p0;
    r1 = ct_addc((uint64_t)(p0 >> 64), (uint64_t)p1, 0, &c);
    r2 = ct_addc((uint64_t)(p1 >> 64), (uint64_t)p2, c, &c);
    r3 = ct_addc((uint64_t)(p2 >> 64), (uint64_t)p3, c, &c);
    r4 = (uint64_t)(p3 >> 64) + c;

    p0 = (sfj_u128_t)a1 * b0; p1 = (sfj_u128_t)a1 * b1;
    p2 = (sfj_u128_t)a1 * b2; p3 = (sfj_u128_t)a1 * b3;
    r1 = ct_addc(r1, (uint64_t)p0, 0, &c);
    r2 = ct_addc(r2, (uint64_t)p1, c, &c);
    r3 = ct_addc(r3, (uint64_t)p2, c, &c);
    r4 = ct_addc(r4, (uint64_t)p3, c, &c);
    r5 = c;
    r2 = ct_addc(r2, (uint64_t)(p0 >> 64), 0, &c);
    r3 = ct_addc(r3, (uint64_t)(p1 >> 64), c, &c);
    r4 = ct_addc(r4, (uint64_t)(p2 >> 64), c, &c);
    r5 = ct_addc(r5, (uint64_t)(p3 >> 64), c, &c);

    p0 = (sfj_u128_t)a2 * b0; p1 = (sfj_u128_t)a2 * b1;
    p2 = (sfj_u128_t)a2 * b2; p3 = (sfj_u128_t)a2 * b3;
    r2 = ct_addc(r2, (uint64_t)p0, 0, &c);
    r3 = ct_addc(r3, (uint64_t)p1, c, &c);
    r4 = ct_addc(r4, (uint64_t)p2, c, &c);
    r5 = ct_addc(r5, (uint64_t)p3, c, &c);
    r6 = c;
    r3 = ct_addc(r3, (uint64_t)(p0 >> 64), 0, &c);
    r4 = ct_addc(r4, (uint64_t)(p1 >> 64), c, &c);
    r5 = ct_addc(r5, (uint64_t)(p2 >> 64), c, &c);
    r6 = ct_addc(r6, (uint64_t)(p3 >> 64), c, &c);

    p0 = (sfj_u128_t)a3 * b0; p1 = (sfj_u128_t)a3 * b1;
    p2 = (sfj_u128_t)a3 * b2; p3 = (sfj_u128_t)a3 * b3;
    r3 = ct_addc(r3, (uint64_t)p0, 0, &c);
    r4 = ct_addc(r4, (uint64_t)p1, c, &c);
    r5 = ct_addc(r5, (uint64_t)p2, c, &c);
    r6 = ct_addc(r6, (uint64_t)p3, c, &c);
    r7 = c;
    r4 = ct_addc(r4, (uint64_t)(p0 >> 64), 0, &c);
    r5 = ct_addc(r5, (uint64_t)(p1 >> 64), c, &c);
    r6 = ct_addc(r6, (uint64_t)(p2 >> 64), c, &c);
    r7 = ct_addc(r7, (uint64_t)(p3 >> 64), c, &c);
#else
    sfj_u128_t acc;

    acc = (sfj_u128_t)a0 * b0; r0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b1; r1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b2; r2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b3; r3 = (uint64_t)acc; r4 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r1 + (sfj_u128_t)a1 * b0; r1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r2 + (sfj_u128_t)a1 * b1; r2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r3 + (sfj_u128_t)a1 * b2; r3 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r4 + (sfj_u128_t)a1 * b3; r4 = (uint64_t)acc; r5 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r2 + (sfj_u128_t)a2 * b0; r2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r3 + (sfj_u128_t)a2 * b1; r3 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r4 + (sfj_u128_t)a2 * b2; r4 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r5 + (sfj_u128_t)a2 * b3; r5 = (uint64_t)acc; r6 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r3 + (sfj_u128_t)a3 * b0; r3 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r4 + (sfj_u128_t)a3 * b1; r4 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r5 + (sfj_u128_t)a3 * b2; r5 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r6 + (sfj_u128_t)a3 * b3; r6 = (uint64_t)acc; r7 = (uint64_t)(acc >> 64);
#endif
    ct_fp_reduce512_lazy_regs(out, r0, r1, r2, r3, r4, r5, r6, r7);
}

CT_INLINE void ct_fp_sqr_lazy(uint64_t out[4], const uint64_t a[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t r0, r1, r2, r3, r4, r5, r6, r7;
#ifdef CT_HAS_ADDC
    uint64_t c;
    sfj_u128_t p01 = (sfj_u128_t)a0 * a1;
    sfj_u128_t p02 = (sfj_u128_t)a0 * a2;
    sfj_u128_t p03 = (sfj_u128_t)a0 * a3;
    sfj_u128_t p12 = (sfj_u128_t)a1 * a2;
    sfj_u128_t p13 = (sfj_u128_t)a1 * a3;
    sfj_u128_t p23 = (sfj_u128_t)a2 * a3;

    r1 = (uint64_t)p01;
    r2 = ct_addc((uint64_t)(p01 >> 64), (uint64_t)p02, 0, &c);
    r3 = ct_addc((uint64_t)(p02 >> 64), (uint64_t)p03, c, &c);
    r4 = (uint64_t)(p03 >> 64) + c;

    r3 = ct_addc(r3, (uint64_t)p12, 0, &c);
    r4 = ct_addc(r4, (uint64_t)p13, c, &c);
    r5 = c;
    r4 = ct_addc(r4, (uint64_t)(p12 >> 64), 0, &c);
    r5 = ct_addc(r5, (uint64_t)(p13 >> 64), c, &c);

    r5 = ct_addc(r5, (uint64_t)p23, 0, &c);
    r6 = (uint64_t)(p23 >> 64) + c;

    r7 = r6 >> 63;
    r6 = (r6 << 1) | (r5 >> 63);
    r5 = (r5 << 1) | (r4 >> 63);
    r4 = (r4 << 1) | (r3 >> 63);
    r3 = (r3 << 1) | (r2 >> 63);
    r2 = (r2 << 1) | (r1 >> 63);
    r1 = (r1 << 1);

    sfj_u128_t d0 = (sfj_u128_t)a0 * a0;
    sfj_u128_t d1 = (sfj_u128_t)a1 * a1;
    sfj_u128_t d2 = (sfj_u128_t)a2 * a2;
    sfj_u128_t d3 = (sfj_u128_t)a3 * a3;
    r0 = (uint64_t)d0;
    r1 = ct_addc(r1, (uint64_t)(d0 >> 64), 0, &c);
    r2 = ct_addc(r2, (uint64_t)d1, c, &c);
    r3 = ct_addc(r3, (uint64_t)(d1 >> 64), c, &c);
    r4 = ct_addc(r4, (uint64_t)d2, c, &c);
    r5 = ct_addc(r5, (uint64_t)(d2 >> 64), c, &c);
    r6 = ct_addc(r6, (uint64_t)d3, c, &c);
    r7 = r7 + (uint64_t)(d3 >> 64) + c;
#else
    sfj_u128_t acc;

    acc = (sfj_u128_t)a0 * a1; r1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * a2; r2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * a3; r3 = (uint64_t)acc; r4 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r3 + (sfj_u128_t)a1 * a2; r3 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r4 + (sfj_u128_t)a1 * a3; r4 = (uint64_t)acc; r5 = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)r5 + (sfj_u128_t)a2 * a3; r5 = (uint64_t)acc; r6 = (uint64_t)(acc >> 64);

    r7 = r6 >> 63;
    r6 = (r6 << 1) | (r5 >> 63);
    r5 = (r5 << 1) | (r4 >> 63);
    r4 = (r4 << 1) | (r3 >> 63);
    r3 = (r3 << 1) | (r2 >> 63);
    r2 = (r2 << 1) | (r1 >> 63);
    r1 = (r1 << 1);

    acc = (sfj_u128_t)a0 * a0; r0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r1;   r1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r2 + (sfj_u128_t)a1 * a1; r2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r3;   r3 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r4 + (sfj_u128_t)a2 * a2; r4 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r5;   r5 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)r6 + (sfj_u128_t)a3 * a3; r6 = (uint64_t)acc; acc >>= 64;
    r7 = r7 + (uint64_t)acc;
#endif
    ct_fp_reduce512_lazy_regs(out, r0, r1, r2, r3, r4, r5, r6, r7);
}

CT_INLINE void ct_fp_add_lazy(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
#ifdef CT_HAS_ADDC
    uint64_t c0, c1;
    uint64_t s0 = ct_addc(a[0], b[0], 0, &c0);
    uint64_t s1 = ct_addc(a[1], b[1], c0, &c0);
    uint64_t s2 = ct_addc(a[2], b[2], c0, &c0);
    uint64_t s3 = ct_addc(a[3], b[3], c0, &c0);
    uint64_t m0 = sfj_ct_bit_mask(c0);
    s0 = ct_addc(s0, SFJ_K1_P_C & m0, 0, &c1);
    s1 = ct_addc(s1, 0ULL, c1, &c1);
    s2 = ct_addc(s2, 0ULL, c1, &c1);
    s3 = ct_addc(s3, 0ULL, c1, &c1);
    uint64_t m1 = sfj_ct_bit_mask(c1);
    s0 += (SFJ_K1_P_C & m1);
    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
#else
    sfj_u128_t acc = (sfj_u128_t)a[0] + b[0];
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[1] + b[1]; uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[2] + b[2]; uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a[3] + b[3]; uint64_t s3 = (uint64_t)acc;
    uint64_t c0 = (uint64_t)(acc >> 64);

    uint64_t m0 = sfj_ct_bit_mask(c0);
    acc = (sfj_u128_t)s0 + (SFJ_K1_P_C & m0); s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1; s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2; s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3; s3 = (uint64_t)acc;
    uint64_t m1 = sfj_ct_bit_mask((uint64_t)(acc >> 64));
    s0 += (SFJ_K1_P_C & m1);

    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
#endif
}

CT_INLINE void ct_fp_sub_lazy(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4])
{
#ifdef CT_HAS_ADDC
    uint64_t b0, b1;
    uint64_t d0 = ct_subc(a[0], b[0], 0, &b0);
    uint64_t d1 = ct_subc(a[1], b[1], b0, &b0);
    uint64_t d2 = ct_subc(a[2], b[2], b0, &b0);
    uint64_t d3 = ct_subc(a[3], b[3], b0, &b0);
    uint64_t m0 = sfj_ct_bit_mask(b0);
    d0 = ct_subc(d0, SFJ_K1_P_C & m0, 0, &b1);
    d1 = ct_subc(d1, 0ULL, b1, &b1);
    d2 = ct_subc(d2, 0ULL, b1, &b1);
    d3 = ct_subc(d3, 0ULL, b1, &b1);
    uint64_t m1 = sfj_ct_bit_mask(b1);
    d0 -= (SFJ_K1_P_C & m1);
    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
#else
    sfj_u128_t acc = (sfj_u128_t)a[0] - b[0];
    uint64_t d0 = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[1] - b[1] - bw; uint64_t d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[2] - b[2] - bw; uint64_t d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)a[3] - b[3] - bw; uint64_t d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    uint64_t m0 = sfj_ct_bit_mask(bw);
    acc = (sfj_u128_t)d0 - (SFJ_K1_P_C & m0); d0 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d1 - bw; d1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d2 - bw; d2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)d3 - bw; d3 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);

    uint64_t m1 = sfj_ct_bit_mask(bw);
    d0 -= (SFJ_K1_P_C & m1);

    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
#endif
}

CT_INLINE void ct_fp_dbl_lazy(uint64_t out[4], const uint64_t a[4])
{
    uint64_t hi = a[3] >> 63;
    uint64_t s3 = (a[3] << 1) | (a[2] >> 63);
    uint64_t s2 = (a[2] << 1) | (a[1] >> 63);
    uint64_t s1 = (a[1] << 1) | (a[0] >> 63);
    uint64_t s0 = (a[0] << 1);
    uint64_t m0 = sfj_ct_bit_mask(hi);
    sfj_u128_t acc = (sfj_u128_t)s0 + (SFJ_K1_P_C & m0); s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s1; s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s2; s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)s3; s3 = (uint64_t)acc;
    uint64_t m1 = sfj_ct_bit_mask((uint64_t)(acc >> 64));
    s0 += (SFJ_K1_P_C & m1);
    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
}

CT_INLINE void ct_fp_mul_small_lazy(uint64_t out[4],
                                    const uint64_t a[4],
                                    uint64_t k)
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
    uint64_t m1 = sfj_ct_bit_mask((uint64_t)(acc >> 64));
    s0 += (SFJ_K1_P_C & m1);
    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
}

/* =========================================================================
 * Complete Constant-Time Homogeneous Projective RCB Formulas (a=0, b3=21)
 * Exact Renes-Costello-Batina Algorithms 8 & 9 (ePrint 2015/1060)
 * ========================================================================= */

typedef sfj_arm64_proj_t ct_hom_t;

/* Complete doubling for y^2 = x^3 + 7 (b3 = 21): 6M + 2S, ZERO branches,
 * ZERO automatic stack arrays (temporaries live strictly in locked rcb_t). */
CT_NOINLINE void ct_rcb_dbl(ct_hom_t *p, uint64_t rcb_t[60])
{
    uint64_t *t0 = rcb_t + 0U;
    uint64_t *t1 = rcb_t + 4U;
    uint64_t *t2 = rcb_t + 8U;
    uint64_t *x3 = rcb_t + 12U;
    uint64_t *y3 = rcb_t + 16U;
    uint64_t *z3 = rcb_t + 20U;

    ct_fp_sqr_lazy(t0, p->y);               /* t0 = Y^2 */
    ct_fp_mul_small_lazy(z3, t0, 8ULL);     /* Z3 = 8*Y^2 */
    ct_fp_mul_lazy(t1, p->y, p->z);         /* t1 = Y*Z */
    ct_fp_sqr_lazy(t2, p->z);               /* t2 = Z^2 */
    ct_fp_mul_small_lazy(t2, t2, 21ULL);    /* t2 = 21*Z^2 */
    ct_fp_mul_lazy(x3, t2, z3);             /* X3 = 21*Z^2 * 8*Y^2 */
    ct_fp_add_lazy(y3, t0, t2);             /* Y3 = Y^2 + 21*Z^2 */
    ct_fp_mul_lazy(z3, t1, z3);             /* Z3 = 8*Y^3*Z */
    ct_fp_mul_small_lazy(t2, t2, 3ULL);     /* t2 = 63*Z^2 */
    ct_fp_sub_lazy(t0, t0, t2);             /* t0 = Y^2 - 63*Z^2 */
    ct_fp_mul_lazy(y3, t0, y3);             /* Y3 = (Y^2 - 63*Z^2)*(Y^2 + 21*Z^2) */
    ct_fp_add_lazy(y3, x3, y3);             /* Y3 += X3 */
    ct_fp_mul_lazy(t1, p->x, p->y);         /* t1 = X*Y */
    ct_fp_mul_lazy(x3, t0, t1);             /* X3 = (Y^2 - 63*Z^2)*X*Y */
    ct_fp_dbl_lazy(p->x, x3);               /* X = 2*X3 */
    for (int i = 0; i < 4; ++i) {
        p->y[i] = y3[i];
        p->z[i] = z3[i];
    }
}

/* Complete mixed addition (X1,Y1,Z1) + (x2,y2,1) for y^2 = x^3 + 7 (b3 = 21):
 * 11M, ZERO branches, complete for all pairs including O, P=Q, P=-Q,
 * ZERO automatic stack arrays (temporaries live strictly in locked rcb_t). */
CT_NOINLINE void ct_rcb_add_mixed(ct_hom_t *p,
                                  const uint64_t x2[4],
                                  const uint64_t y2[4],
                                  uint64_t rcb_t[60])
{
    uint64_t *t0 = rcb_t + 0U;
    uint64_t *t1 = rcb_t + 4U;
    uint64_t *t2 = rcb_t + 8U;
    uint64_t *t3 = rcb_t + 12U;
    uint64_t *t4 = rcb_t + 16U;
    uint64_t *x3 = rcb_t + 20U;
    uint64_t *y3 = rcb_t + 24U;
    uint64_t *z3 = rcb_t + 28U;

    ct_fp_mul_lazy(t0, p->x, x2);           /* 1: t0 = X1*X2 */
    ct_fp_mul_lazy(t1, p->y, y2);           /* 2: t1 = Y1*Y2 */
    ct_fp_add_lazy(t3, x2, y2);
    ct_fp_add_lazy(t4, p->x, p->y);
    ct_fp_mul_lazy(t3, t3, t4);             /* 3: (X2+Y2)*(X1+Y1) */
    ct_fp_add_lazy(t4, t0, t1);
    ct_fp_sub_lazy(t3, t3, t4);             /* t3 = X1*Y2 + X2*Y1 */
    ct_fp_mul_lazy(t4, y2, p->z);           /* 4: Y2*Z1 */
    ct_fp_add_lazy(t4, t4, p->y);           /* t4 = Y1 + Y2*Z1 */
    ct_fp_mul_lazy(y3, x2, p->z);           /* 5: X2*Z1 */
    ct_fp_add_lazy(y3, y3, p->x);           /* y3 = X1 + X2*Z1 */
    ct_fp_mul_small_lazy(t0, t0, 3ULL);     /* t0 = 3*X1*X2 */
    ct_fp_mul_small_lazy(t2, p->z, 21ULL);  /* t2 = 21*Z1 */
    ct_fp_add_lazy(z3, t1, t2);             /* z3 = Y1*Y2 + 21*Z1 */
    ct_fp_sub_lazy(t1, t1, t2);             /* t1 = Y1*Y2 - 21*Z1 */
    ct_fp_mul_small_lazy(y3, y3, 21ULL);    /* y3 = 21*(X1 + X2*Z1) */
    ct_fp_mul_lazy(x3, t4, y3);             /* 6: t4*y3 */
    ct_fp_mul_lazy(t2, t3, t1);             /* 7: t3*t1 */
    ct_fp_sub_lazy(p->x, t2, x3);           /* X3 = t3*t1 - t4*y3 */
    ct_fp_mul_lazy(y3, y3, t0);             /* 8: y3*t0 */
    ct_fp_mul_lazy(t1, t1, z3);             /* 9: t1*z3 */
    ct_fp_add_lazy(p->y, t1, y3);           /* Y3 = t1*z3 + y3*t0 */
    ct_fp_mul_lazy(t0, t0, t3);             /* 10: t0*t3 */
    ct_fp_mul_lazy(z3, z3, t4);             /* 11: z3*t4 */
    ct_fp_add_lazy(p->z, z3, t0);           /* Z3 = z3*t4 + t0*t3 */
}

/* =========================================================================
 * Signed-Binary 264-bit Recoding & Full-Row 32-Entry Branchless CT Table Scan
 * ========================================================================= */

/* Canonicalize 4x64 limbs mod n_k1 strictly in registers (zero stack copy). */
CT_INLINE void ct_k1_fn_canon_regs(uint64_t *r0,
                                   uint64_t *r1,
                                   uint64_t *r2,
                                   uint64_t *r3)
{
    sfj_u128_t c = (sfj_u128_t)(*r0) + SFJ_K1_CN0;
    uint64_t t0 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)(*r1) + SFJ_K1_CN1;
    uint64_t t1 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)(*r2) + SFJ_K1_CN2;
    uint64_t t2 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)(*r3);
    uint64_t t3 = (uint64_t)c;
    uint64_t m = sfj_ct_bit_mask((uint64_t)(c >> 64));
    *r0 = sfj_ct_select_u64(*r0, t0, m);
    *r1 = sfj_ct_select_u64(*r1, t1, m);
    *r2 = sfj_ct_select_u64(*r2, t2, m);
    *r3 = sfj_ct_select_u64(*r3, t3, m);
}

/* Canonicalize 4x64 limbs mod p_k1 strictly in registers (zero stack copy). */
CT_INLINE void ct_k1_fp_canon_regs(uint64_t *r0,
                                   uint64_t *r1,
                                   uint64_t *r2,
                                   uint64_t *r3)
{
    sfj_u128_t c = (sfj_u128_t)(*r0) + SFJ_K1_P_C;
    uint64_t t0 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)(*r1);
    uint64_t t1 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)(*r2);
    uint64_t t2 = (uint64_t)c; c >>= 64;
    c += (sfj_u128_t)(*r3);
    uint64_t t3 = (uint64_t)c;
    uint64_t m = sfj_ct_bit_mask((uint64_t)(c >> 64));
    *r0 = sfj_ct_select_u64(*r0, t0, m);
    *r1 = sfj_ct_select_u64(*r1, t1, m);
    *r2 = sfj_ct_select_u64(*r2, t2, m);
    *r3 = sfj_ct_select_u64(*r3, t3, m);
}

/* Multiply a[4] by register-resident scalar (b0..b3) mod n_k1 using locked
 * workspace wide_prod[8] (zero automatic stack arrays; R1-02). */
CT_INLINE void ct_k1_fn_mul_rhs_regs(uint64_t out[4],
                                     const uint64_t a[4],
                                     uint64_t b0,
                                     uint64_t b1,
                                     uint64_t b2,
                                     uint64_t b3,
                                     uint64_t wide_prod[8])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    sfj_u128_t acc;

    acc = (sfj_u128_t)a0 * b0; wide_prod[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b1; wide_prod[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b2; wide_prod[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a0 * b3; wide_prod[3] = (uint64_t)acc; wide_prod[4] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)wide_prod[1] + (sfj_u128_t)a1 * b0; wide_prod[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[2] + (sfj_u128_t)a1 * b1; wide_prod[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[3] + (sfj_u128_t)a1 * b2; wide_prod[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[4] + (sfj_u128_t)a1 * b3; wide_prod[4] = (uint64_t)acc; wide_prod[5] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)wide_prod[2] + (sfj_u128_t)a2 * b0; wide_prod[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[3] + (sfj_u128_t)a2 * b1; wide_prod[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[4] + (sfj_u128_t)a2 * b2; wide_prod[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[5] + (sfj_u128_t)a2 * b3; wide_prod[5] = (uint64_t)acc; wide_prod[6] = (uint64_t)(acc >> 64);

    acc = (sfj_u128_t)wide_prod[3] + (sfj_u128_t)a3 * b0; wide_prod[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[4] + (sfj_u128_t)a3 * b1; wide_prod[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[5] + (sfj_u128_t)a3 * b2; wide_prod[5] = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)wide_prod[6] + (sfj_u128_t)a3 * b3; wide_prod[6] = (uint64_t)acc; wide_prod[7] = (uint64_t)(acc >> 64);

    sfj_k1_fn_reduce512_inline(out, wide_prod);
    ct_wipe4(wide_prod);
    ct_wipe4(wide_prod + 4);
}

CT_INLINE void ct_k1_fn_mul_ws(uint64_t out[4],
                               const uint64_t a[4],
                               const uint64_t b[4],
                               uint64_t wide_prod[8])
{
    ct_k1_fn_mul_rhs_regs(out, a, b[0], b[1], b[2], b[3], wide_prod);
}

/* Add register-resident (a0..a3) and b[4] mod n_k1 without copying a to stack. */
CT_INLINE void ct_k1_fn_add_lhs_regs(uint64_t out[4],
                                     uint64_t a0,
                                     uint64_t a1,
                                     uint64_t a2,
                                     uint64_t a3,
                                     const uint64_t b[4])
{
    sfj_u128_t acc = (sfj_u128_t)a0 + b[0];
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a1 + b[1];
    uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a2 + b[2];
    uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)a3 + b[3];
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

/* Recode any 256-bit scalar k_in into eleven 24-bit words w[0..10] encoding
 * B_val = 2^263 + (M >> 1) where M = canon(k_in) + (even ? n : 0) is odd in [1, 2n-2].
 * Reads directly from caller-provided mlocked k_in into registers (zero local kc[] copy). */
static inline void ct_recode_264(uint32_t w[11], const uint64_t k_in[4])
{
    uint64_t k0 = k_in[0], k1 = k_in[1], k2 = k_in[2], k3 = k_in[3];
    ct_k1_fn_canon_regs(&k0, &k1, &k2, &k3);

    uint64_t even_mask = sfj_ct_bit_mask(1ULL - (k0 & 1ULL));
    sfj_u128_t acc = (sfj_u128_t)k0 + (CT_K1_N0 & even_mask);
    uint64_t m0 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)k1 + (CT_K1_N1 & even_mask);
    uint64_t m1 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)k2 + (CT_K1_N2 & even_mask);
    uint64_t m2 = (uint64_t)acc; acc >>= 64;
    acc += (sfj_u128_t)k3 + (CT_K1_N3 & even_mask);
    uint64_t m3 = (uint64_t)acc;
    uint64_t m4 = (uint64_t)(acc >> 64);

    uint64_t b0 = (m0 >> 1) | (m1 << 63);
    uint64_t b1 = (m1 >> 1) | (m2 << 63);
    uint64_t b2 = (m2 >> 1) | (m3 << 63);
    uint64_t b3 = (m3 >> 1) | (m4 << 63);
    uint64_t b4 = 0x80ULL; /* bit 263 = 1 */

    w[0]  = (uint32_t)( b0        & 0xFFFFFFULL);
    w[1]  = (uint32_t)((b0 >> 24) & 0xFFFFFFULL);
    w[2]  = (uint32_t)(((b0 >> 48) | (b1 << 16)) & 0xFFFFFFULL);
    w[3]  = (uint32_t)((b1 >>  8) & 0xFFFFFFULL);
    w[4]  = (uint32_t)((b1 >> 32) & 0xFFFFFFULL);
    w[5]  = (uint32_t)(((b1 >> 56) | (b2 <<  8)) & 0xFFFFFFULL);
    w[6]  = (uint32_t)((b2 >> 16) & 0xFFFFFFULL);
    w[7]  = (uint32_t)((b2 >> 40) & 0xFFFFFFULL);
    w[8]  = (uint32_t)( b3        & 0xFFFFFFULL);
    w[9]  = (uint32_t)((b3 >> 24) & 0xFFFFFFULL);
    w[10] = (uint32_t)(((b3 >> 48) | (b4 << 16)) & 0xFFFFFFULL);

    k0 = sfj_ct_barrier_u64(0ULL); k1 = sfj_ct_barrier_u64(0ULL);
    k2 = sfj_ct_barrier_u64(0ULL); k3 = sfj_ct_barrier_u64(0ULL);
    m0 = sfj_ct_barrier_u64(0ULL); m1 = sfj_ct_barrier_u64(0ULL);
    m2 = sfj_ct_barrier_u64(0ULL); m3 = sfj_ct_barrier_u64(0ULL);
    m4 = sfj_ct_barrier_u64(0ULL);
    b0 = sfj_ct_barrier_u64(0ULL); b1 = sfj_ct_barrier_u64(0ULL);
    b2 = sfj_ct_barrier_u64(0ULL); b3 = sfj_ct_barrier_u64(0ULL);
    (void)k0; (void)k1; (void)k2; (void)k3;
    (void)m0; (void)m1; (void)m2; (void)m3; (void)m4;
    (void)b0; (void)b1; (void)b2; (void)b3;
}

/* Scan all 32 entries of one comb block unconditionally with fixed addresses
 * and masked OR selection; then branchlessly negate y if neg_mask == ~0ULL.
 * Straight-line unrolled 32-entry scan => ZERO branches in this helper! */
CT_NOINLINE void ct_comb_select_row32(uint64_t out_x[4],
                                      uint64_t out_y[4],
                                      const uint64_t *row,
                                      uint64_t idx,
                                      uint64_t neg_mask)
{
    uint64_t x0 = 0, x1 = 0, x2 = 0, x3 = 0;
    uint64_t y0 = 0, y1 = 0, y2 = 0, y3 = 0;

#define CT_SCAN_ONE(I)                                                       \
    do {                                                                     \
        uint64_t _d = (uint64_t)(I) ^ idx;                                   \
        uint64_t _eq = sfj_ct_barrier_u64(~sfj_ct_nonzero_mask(_d));         \
        const uint64_t *_p = row + ((uint64_t)(I) * 8ULL);                   \
        x0 |= _p[0] & _eq;                                                   \
        x1 |= _p[1] & _eq;                                                   \
        x2 |= _p[2] & _eq;                                                   \
        x3 |= _p[3] & _eq;                                                   \
        y0 |= _p[4] & _eq;                                                   \
        y1 |= _p[5] & _eq;                                                   \
        y2 |= _p[6] & _eq;                                                   \
        y3 |= _p[7] & _eq;                                                   \
    } while (0)

#define CT_SCAN_4(BASE) \
    CT_SCAN_ONE((BASE) + 0); CT_SCAN_ONE((BASE) + 1); \
    CT_SCAN_ONE((BASE) + 2); CT_SCAN_ONE((BASE) + 3)

    CT_SCAN_4(0);  CT_SCAN_4(4);  CT_SCAN_4(8);  CT_SCAN_4(12);
    CT_SCAN_4(16); CT_SCAN_4(20); CT_SCAN_4(24); CT_SCAN_4(28);

#undef CT_SCAN_4
#undef CT_SCAN_ONE

    out_x[0] = x0; out_x[1] = x1; out_x[2] = x2; out_x[3] = x3;

    /* Canonical y in (0, p): -y mod p = p - y (never borrows since y < p) */
    sfj_u128_t acc = (sfj_u128_t)SFJ_K1_P0 - y0;
    uint64_t ny0 = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)SFJ_K1_P123 - y1 - bw;
    uint64_t ny1 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (sfj_u128_t)SFJ_K1_P123 - y2 - bw;
    uint64_t ny2 = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    uint64_t ny3 = SFJ_K1_P123 - y3 - bw;

    out_y[0] = sfj_ct_select_u64(y0, ny0, neg_mask);
    out_y[1] = sfj_ct_select_u64(y1, ny1, neg_mask);
    out_y[2] = sfj_ct_select_u64(y2, ny2, neg_mask);
    out_y[3] = sfj_ct_select_u64(y3, ny3, neg_mask);
}

/* =========================================================================
 * Inlined Fixed-Step 10x59 = 590 Constant-Time SafeGCD (Fp and Fn)
 * Zero branches, zero signed UB, fail-closed inv(0) == 0.
 * ========================================================================= */

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
static uint64_t ct_sg59_divsteps(uint64_t zeta,
                                 uint64_t f0,
                                 uint64_t g0,
                                 uint64_t out_uvqr[4])
{
    uint64_t f = f0, g = g0;
    uint64_t u = 8ULL, v = 0ULL, q = 0ULL, r = 8ULL;

#define CT_SG59_STEP_1()                                                       \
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

#define CT_SG59_STEP_8()                                                       \
    do {                                                                       \
        CT_SG59_STEP_1(); CT_SG59_STEP_1(); CT_SG59_STEP_1(); CT_SG59_STEP_1(); \
        CT_SG59_STEP_1(); CT_SG59_STEP_1(); CT_SG59_STEP_1(); CT_SG59_STEP_1(); \
    } while (0)

    CT_SG59_STEP_8(); CT_SG59_STEP_8(); CT_SG59_STEP_8(); CT_SG59_STEP_8();
    CT_SG59_STEP_8(); CT_SG59_STEP_8(); CT_SG59_STEP_8();
    CT_SG59_STEP_1(); CT_SG59_STEP_1(); CT_SG59_STEP_1();

#undef CT_SG59_STEP_8
#undef CT_SG59_STEP_1

    out_uvqr[0] = u; out_uvqr[1] = v; out_uvqr[2] = q; out_uvqr[3] = r;
    return zeta;
}

static void ct_sg59_inv_core(uint64_t out[4],
                             uint64_t x0, uint64_t x1, uint64_t x2, uint64_t x3,
                             uint64_t mod0, uint64_t mod1, uint64_t mod2,
                             uint64_t mod3, uint64_t mod4, uint64_t inv62,
                             uint64_t uvqr[4])
{
    uint64_t f0 = mod0, f1 = mod1, f2 = mod2, f3 = mod3, f4 = mod4;
    uint64_t g0 = x0 & SFJ_SG_M62;
    uint64_t g1 = ((x0 >> 62) | (x1 << 2)) & SFJ_SG_M62;
    uint64_t g2 = ((x1 >> 60) | (x2 << 4)) & SFJ_SG_M62;
    uint64_t g3 = ((x2 >> 58) | (x3 << 6)) & SFJ_SG_M62;
    uint64_t g4 = x3 >> 56;

    uint64_t d0 = 0, d1 = 0, d2 = 0, d3 = 0, d4 = 0;
    uint64_t e0 = 1, e1 = 0, e2 = 0, e3 = 0, e4 = 0;
    uint64_t zeta = ~0ULL;

#define CT_SG62_DE(U, V, MD, ND0, ND1, ND2, ND3, ND4)                          \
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

#define CT_SG62_FG(U, V, NF0, NF1, NF2, NF3, NF4)                              \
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

#define CT_SG59_BATCH()                                                        \
    do {                                                                       \
        zeta = ct_sg59_divsteps(zeta, f0, g0, uvqr);                           \
        uint64_t _u = uvqr[0], _v = uvqr[1], _q = uvqr[2], _r = uvqr[3];       \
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
        CT_SG62_DE(_u, _v, _md, _nd0, _nd1, _nd2, _nd3, _nd4);                 \
        CT_SG62_DE(_q, _r, _me, _ne0, _ne1, _ne2, _ne3, _ne4);                 \
        CT_SG62_FG(_u, _v, _nf0, _nf1, _nf2, _nf3, _nf4);                      \
        CT_SG62_FG(_q, _r, _ng0, _ng1, _ng2, _ng3, _ng4);                      \
        d0 = _nd0; d1 = _nd1; d2 = _nd2; d3 = _nd3; d4 = _nd4;                 \
        e0 = _ne0; e1 = _ne1; e2 = _ne2; e3 = _ne3; e4 = _ne4;                 \
        f0 = _nf0; f1 = _nf1; f2 = _nf2; f3 = _nf3; f4 = _nf4;                 \
        g0 = _ng0; g1 = _ng1; g2 = _ng2; g3 = _ng3; g4 = _ng4;                 \
    } while (0)

    CT_SG59_BATCH(); CT_SG59_BATCH(); CT_SG59_BATCH();
    CT_SG59_BATCH(); CT_SG59_BATCH(); CT_SG59_BATCH();
    CT_SG59_BATCH(); CT_SG59_BATCH(); CT_SG59_BATCH();

    {
        zeta = ct_sg59_divsteps(zeta, f0, g0, uvqr);
        uint64_t _u = uvqr[0], _v = uvqr[1];
        uint64_t _sd = sfj_ct_barrier_u64(0ULL - (d4 >> 63));
        uint64_t _se = sfj_ct_barrier_u64(0ULL - (e4 >> 63));
        uint64_t _mdi = (_u & _sd) + (_v & _se);
        uint64_t _dd = (((_u * d0 + _v * e0) * inv62) + _mdi) & SFJ_SG_M62;
        uint64_t _md = _mdi - _dd;
        uint64_t _nd0, _nd1, _nd2, _nd3, _nd4;
        uint64_t _nf0, _nf1, _nf2, _nf3, _nf4;
        CT_SG62_DE(_u, _v, _md, _nd0, _nd1, _nd2, _nd3, _nd4);
        CT_SG62_FG(_u, _v, _nf0, _nf1, _nf2, _nf3, _nf4);
        d0 = _nd0; d1 = _nd1; d2 = _nd2; d3 = _nd3; d4 = _nd4;
        f4 = _nf4;
        (void)_nf0; (void)_nf1; (void)_nf2; (void)_nf3;
    }

#undef CT_SG59_BATCH
#undef CT_SG62_FG
#undef CT_SG62_DE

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
        c -= d1; uint64_t ng1 = c & SFJ_SG_M62; c = 0ULL - (c >> 63);
        c -= d2; uint64_t ng2 = c & SFJ_SG_M62; c = 0ULL - (c >> 63);
        c -= d3; uint64_t ng3 = c & SFJ_SG_M62; c = 0ULL - (c >> 63);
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

    ct_wipe4(uvqr);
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

static inline void ct_fp_inv(uint64_t out[4], const uint64_t a[4], uint64_t uvqr[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    ct_k1_fp_canon_regs(&a0, &a1, &a2, &a3);
    ct_sg59_inv_core(out, a0, a1, a2, a3,
                     SFJ_K1_PM0, SFJ_K1_PM123, SFJ_K1_PM123,
                     SFJ_K1_PM123, SFJ_K1_PM4, SFJ_K1_PINV62, uvqr);
    a0 = sfj_ct_barrier_u64(0ULL); a1 = sfj_ct_barrier_u64(0ULL);
    a2 = sfj_ct_barrier_u64(0ULL); a3 = sfj_ct_barrier_u64(0ULL);
    (void)a0; (void)a1; (void)a2; (void)a3;
}

static inline void ct_fn_inv(uint64_t out[4], const uint64_t a[4], uint64_t uvqr[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    ct_k1_fn_canon_regs(&a0, &a1, &a2, &a3);
    ct_sg59_inv_core(out, a0, a1, a2, a3,
                     SFJ_K1_NM0, SFJ_K1_NM1, SFJ_K1_NM2,
                     SFJ_K1_NM3, SFJ_K1_NM4, SFJ_K1_NINV62, uvqr);
    a0 = sfj_ct_barrier_u64(0ULL); a1 = sfj_ct_barrier_u64(0ULL);
    a2 = sfj_ct_barrier_u64(0ULL); a3 = sfj_ct_barrier_u64(0ULL);
    (void)a0; (void)a1; (void)a2; (void)a3;
}

/* =========================================================================
 * Core Constant-Time Fixed-Base Signed Booth Comb [k]G (Homogeneous Output)
 * ========================================================================= */

static inline void ct_comb_mul_hom(sfj_arm64_sign_ws_t *ws,
                                   const uint64_t k_in[4],
                                   const uint64_t *comb_tbl)
{
    ct_hom_t *acc = &ws->scratch.acc;
    uint32_t *w   = ws->scratch.k1_comb_w;
    uint64_t *px  = ws->scratch.px;
    uint64_t *py  = ws->scratch.py;

    ct_recode_264(w, k_in);

    /* Phase 3, block 0: initialize accumulator directly from guaranteed non-zero table point */
    {
        uint64_t v = (uint64_t)w[0] >> 3;
        uint64_t bits5 =  (v        & 1ULL)
                       | ((v >>  3) & 2ULL)
                       | ((v >>  6) & 4ULL)
                       | ((v >>  9) & 8ULL)
                       | ((v >> 12) & 16ULL);
        uint64_t c5 = (v >> 20) & 1ULL;
        uint64_t neg_mask = sfj_ct_bit_mask(1ULL - c5);
        uint64_t idx = (bits5 ^ neg_mask) & 31ULL;
        ct_comb_select_row32(acc->x, acc->y, comb_tbl, idx, neg_mask);
        acc->z[0] = 1ULL; acc->z[1] = 0ULL; acc->z[2] = 0ULL; acc->z[3] = 0ULL;
    }

#define CT_COMB_ADD_BLK(PHASE, BLK)                                          \
    do {                                                                     \
        uint64_t _v = (uint64_t)w[(BLK)] >> (PHASE);                         \
        uint64_t _b5 =  (_v        & 1ULL)                                   \
                     | ((_v >>  3) & 2ULL)                                   \
                     | ((_v >>  6) & 4ULL)                                   \
                     | ((_v >>  9) & 8ULL)                                   \
                     | ((_v >> 12) & 16ULL);                                 \
        uint64_t _c5 = (_v >> 20) & 1ULL;                                    \
        uint64_t _nm = sfj_ct_bit_mask(1ULL - _c5);                          \
        uint64_t _idx = (_b5 ^ _nm) & 31ULL;                                 \
        ct_comb_select_row32(px, py, comb_tbl + ((uint64_t)(BLK) * 256ULL),  \
                             _idx, _nm);                                     \
        ct_rcb_add_mixed(acc, px, py, ws->scratch.rcb_t);                    \
    } while (0)

    /* Remaining 10 blocks of phase 3 */
    CT_COMB_ADD_BLK(3, 1); CT_COMB_ADD_BLK(3, 2); CT_COMB_ADD_BLK(3, 3);
    CT_COMB_ADD_BLK(3, 4); CT_COMB_ADD_BLK(3, 5); CT_COMB_ADD_BLK(3, 6);
    CT_COMB_ADD_BLK(3, 7); CT_COMB_ADD_BLK(3, 8); CT_COMB_ADD_BLK(3, 9);
    CT_COMB_ADD_BLK(3, 10);

    /* Phase 2 */
    ct_rcb_dbl(acc, ws->scratch.rcb_t);
    CT_COMB_ADD_BLK(2, 0); CT_COMB_ADD_BLK(2, 1); CT_COMB_ADD_BLK(2, 2);
    CT_COMB_ADD_BLK(2, 3); CT_COMB_ADD_BLK(2, 4); CT_COMB_ADD_BLK(2, 5);
    CT_COMB_ADD_BLK(2, 6); CT_COMB_ADD_BLK(2, 7); CT_COMB_ADD_BLK(2, 8);
    CT_COMB_ADD_BLK(2, 9); CT_COMB_ADD_BLK(2, 10);

    /* Phase 1 */
    ct_rcb_dbl(acc, ws->scratch.rcb_t);
    CT_COMB_ADD_BLK(1, 0); CT_COMB_ADD_BLK(1, 1); CT_COMB_ADD_BLK(1, 2);
    CT_COMB_ADD_BLK(1, 3); CT_COMB_ADD_BLK(1, 4); CT_COMB_ADD_BLK(1, 5);
    CT_COMB_ADD_BLK(1, 6); CT_COMB_ADD_BLK(1, 7); CT_COMB_ADD_BLK(1, 8);
    CT_COMB_ADD_BLK(1, 9); CT_COMB_ADD_BLK(1, 10);

    /* Phase 0 */
    ct_rcb_dbl(acc, ws->scratch.rcb_t);
    CT_COMB_ADD_BLK(0, 0); CT_COMB_ADD_BLK(0, 1); CT_COMB_ADD_BLK(0, 2);
    CT_COMB_ADD_BLK(0, 3); CT_COMB_ADD_BLK(0, 4); CT_COMB_ADD_BLK(0, 5);
    CT_COMB_ADD_BLK(0, 6); CT_COMB_ADD_BLK(0, 7); CT_COMB_ADD_BLK(0, 8);
    CT_COMB_ADD_BLK(0, 9); CT_COMB_ADD_BLK(0, 10);

#undef CT_COMB_ADD_BLK
}

/* =========================================================================
 * Exported Constant-Time Signing Entrypoints (AArch64)
 *
 * Single-outer PSTATE.DIT ownership (V032-H-022) & Locked Workspace Scratch (R1-02):
 * - *_in_dit helpers execute ZERO DIT enter/leave transitions and store ALL
 *   transitive secret intermediates in caller/locked sfj_arm64_sign_ws_t *ws,
 *   explicitly wiping + readback-verifying ws->scratch inside DIT before exit.
 * - Direct standalone entrypoints acquire a guarded mlocked fallback slot and
 *   retain their own sfj_arm_dit_enter/leave bracket.
 * ========================================================================= */

#ifndef SFJ_K1_CT_IN_DIT_LINKAGE
#if defined(__GNUC__) || defined(__clang__)
#define SFJ_K1_CT_IN_DIT_LINKAGE __attribute__((visibility("hidden"), noinline))
#else
#define SFJ_K1_CT_IN_DIT_LINKAGE SFJ_HIDDEN
#endif
#endif

SFJ_K1_CT_IN_DIT_LINKAGE uint64_t sfj_k1_scalar_mul_base_ct_arm_in_dit(
    uint64_t out_xy[8],
    const uint64_t k_in[4],
    const uint64_t *comb_tbl,
    sfj_arm64_sign_ws_t *ws)
{
    ct_hom_t *acc   = &ws->scratch.acc;
    uint64_t *z_inv = ws->scratch.z_inv;
    uint64_t *ax    = ws->scratch.rx;
    uint64_t *ay    = ws->scratch.ry;

    ct_comb_mul_hom(ws, k_in, comb_tbl);

    sfj_k1_fp_canon_limbs(acc->z);
    uint64_t z_or = acc->z[0] | acc->z[1] | acc->z[2] | acc->z[3];
    uint64_t finite_mask = sfj_ct_nonzero_mask(z_or);
    uint64_t is_finite = finite_mask & 1ULL;

    ct_fp_inv(z_inv, acc->z, ws->scratch.sg_uvqr_u64);
    ct_fp_mul_lazy(ax, acc->x, z_inv);
    ct_fp_mul_lazy(ay, acc->y, z_inv);
    sfj_k1_fp_canon_limbs(ax);
    sfj_k1_fp_canon_limbs(ay);

    for (int i = 0; i < 4; ++i) {
        out_xy[i]     = ax[i] & finite_mask;
        out_xy[4 + i] = ay[i] & finite_mask;
    }

    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t keep = ~sfj_ct_nonzero_mask(wipe_or);
    out_xy[0] &= keep; out_xy[1] &= keep; out_xy[2] &= keep; out_xy[3] &= keep;
    out_xy[4] &= keep; out_xy[5] &= keep; out_xy[6] &= keep; out_xy[7] &= keep;

    return is_finite & keep;
}

SFJ_HIDDEN uint64_t sfj_k1_scalar_mul_base_ct_arm(uint64_t out_xy[8],
                                                  const uint64_t k_in[4],
                                                  const uint64_t *comb_tbl)
{
    sfj_arm64_sign_ws_t *ws = sfj_arm64_ws_acquire_standalone();
    uint64_t dit = sfj_arm_dit_enter();
    uint64_t is_finite = sfj_k1_scalar_mul_base_ct_arm_in_dit(out_xy, k_in, comb_tbl, ws);
    sfj_arm_dit_leave(dit);
    sfj_arm64_ws_release_fallback(ws);
    return is_finite;
}

SFJ_K1_CT_IN_DIT_LINKAGE uint64_t sfj_k1_sign_core_ct_arm_in_dit(
    uint64_t out_rs[8],
    const uint64_t d_in[4],
    const uint64_t k_in[4],
    const uint64_t z_in[4],
    const uint64_t *comb_tbl,
    sfj_arm64_sign_ws_t *ws)
{
    /* All transitive secret intermediates (comb digits, homogeneous point
     * accumulator, RCB temporaries, z_inv, k_inv, rx, r_sc, rd, zrd, s_sc,
     * wide_prod, SafeGCD divsteps) reside strictly in locked ws->scratch
     * with zero automatic thread-stack arrays (R1-02). */
    ct_hom_t *acc   = &ws->scratch.acc;
    uint64_t *z_inv = ws->scratch.z_inv;
    uint64_t *rx    = ws->scratch.rx;
    uint64_t *r_sc  = ws->scratch.r_sc;
    uint64_t *k_inv = ws->scratch.k_inv;
    uint64_t *rd    = ws->scratch.rd;
    uint64_t *zrd   = ws->scratch.zrd;
    uint64_t *s_sc  = ws->scratch.s_sc;

    ct_comb_mul_hom(ws, k_in, comb_tbl);

    sfj_k1_fp_canon_limbs(acc->z);
    uint64_t z_nz = sfj_ct_nonzero_mask(acc->z[0] | acc->z[1] | acc->z[2] | acc->z[3]);

    /* Normalize R.x = X * Z^-1 mod p, then r = R.x mod n */
    ct_fp_inv(z_inv, acc->z, ws->scratch.sg_uvqr_u64);
    ct_fp_mul_lazy(rx, acc->x, z_inv);
    sfj_k1_fp_canon_limbs(rx);
    r_sc[0] = rx[0]; r_sc[1] = rx[1]; r_sc[2] = rx[2]; r_sc[3] = rx[3];
    sfj_k1_fn_canon_limbs(r_sc);

    /* s = k^-1 * (z + r * d) mod n; load d_in/z_in/k_in directly into registers
     * AFTER all subcalls complete so neither d nor k spills onto the thread stack. */
    ct_fn_inv(k_inv, k_in, ws->scratch.sg_uvqr_u64);
    {
        uint64_t d0 = d_in[0], d1 = d_in[1], d2 = d_in[2], d3 = d_in[3];
        ct_k1_fn_canon_regs(&d0, &d1, &d2, &d3);
        ct_k1_fn_mul_rhs_regs(rd, r_sc, d0, d1, d2, d3, ws->scratch.wide_prod);
        d0 = sfj_ct_barrier_u64(0ULL); d1 = sfj_ct_barrier_u64(0ULL);
        d2 = sfj_ct_barrier_u64(0ULL); d3 = sfj_ct_barrier_u64(0ULL);
        (void)d0; (void)d1; (void)d2; (void)d3;
    }
    {
        uint64_t z0 = z_in[0], z1 = z_in[1], z2 = z_in[2], z3 = z_in[3];
        ct_k1_fn_canon_regs(&z0, &z1, &z2, &z3);
        ct_k1_fn_add_lhs_regs(zrd, z0, z1, z2, z3, rd);
    }
    ct_k1_fn_mul_ws(s_sc, k_inv, zrd, ws->scratch.wide_prod);

    uint64_t k_nz;
    {
        uint64_t k0 = k_in[0], k1 = k_in[1], k2 = k_in[2], k3 = k_in[3];
        ct_k1_fn_canon_regs(&k0, &k1, &k2, &k3);
        k_nz = sfj_ct_nonzero_mask(k0 | k1 | k2 | k3);
        k0 = sfj_ct_barrier_u64(0ULL); k1 = sfj_ct_barrier_u64(0ULL);
        k2 = sfj_ct_barrier_u64(0ULL); k3 = sfj_ct_barrier_u64(0ULL);
        (void)k0; (void)k1; (void)k2; (void)k3;
    }
    uint64_t r_nz = sfj_ct_nonzero_mask(r_sc[0] | r_sc[1] | r_sc[2] | r_sc[3]);
    uint64_t s_nz = sfj_ct_nonzero_mask(s_sc[0] | s_sc[1] | s_sc[2] | s_sc[3]);
    uint64_t ok_mask = z_nz & k_nz & r_nz & s_nz;

    for (int i = 0; i < 4; ++i) {
        out_rs[i]     = r_sc[i] & ok_mask;
        out_rs[4 + i] = s_sc[i] & ok_mask;
    }

    uint64_t status = sfj_ct_select_u64((uint64_t)SFJ_RETRY, (uint64_t)SFJ_OK, ok_mask);

    /* Explicit workspace wipe + readback verification inside active DIT scope */
    uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(ws);
    uint64_t wipe_bad = sfj_ct_nonzero_mask(wipe_or);
    uint64_t keep = ~wipe_bad;
    out_rs[0] &= keep; out_rs[1] &= keep; out_rs[2] &= keep; out_rs[3] &= keep;
    out_rs[4] &= keep; out_rs[5] &= keep; out_rs[6] &= keep; out_rs[7] &= keep;
    status = sfj_ct_select_u64(status, (uint64_t)SFJ_ERROR, wipe_bad);

    return status;
}

SFJ_HIDDEN uint64_t sfj_k1_sign_core_ct_arm(uint64_t out_rs[8],
                                            const uint64_t d_in[4],
                                            const uint64_t k_in[4],
                                            const uint64_t z_in[4],
                                            const uint64_t *comb_tbl)
{
    sfj_arm64_sign_ws_t *ws = sfj_arm64_ws_acquire_standalone();
    uint64_t dit = sfj_arm_dit_enter();
    uint64_t status = sfj_k1_sign_core_ct_arm_in_dit(out_rs, d_in, k_in, z_in, comb_tbl, ws);
    sfj_arm_dit_leave(dit);
    sfj_arm64_ws_release_fallback(ws);
    return status;
}
#endif /* SFJ_ARM64_JASMIN_KERNELS */
