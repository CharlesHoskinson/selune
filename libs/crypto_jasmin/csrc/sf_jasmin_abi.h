/*
 * Silverfire Jasmin Native Accelerator Bridge ABI (v1)
 *
 * Versioned internal C11 ABI for x86-64 (Jasmin ADX/BMI2) and ARMv8-A
 * (hybrid C11 + stock Jasmin leaves) field, scalar, and curve kernels.
 *
 * Conventions:
 * - Four least-significant-word-first unsigned 64-bit limbs (uint64_t[4]),
 *   native little-endian on Linux x86-64 and AArch64.
 * - Network/wire formats in sfj_verify_v1 / sfj_attempt_v1 are fixed-width
 *   big-endian byte arrays.
 * - All field/scalar ABI entrypoints require canonical outputs strictly
 *   below the modulus ([0, p) or [0, n)), and fail-closed inv(0) == 0.
 * - Constant-time selection convention:
 *     cond == 0 => out = a
 *     cond != 0 => out = b
 */

#ifndef SF_JASMIN_ABI_H
#define SF_JASMIN_ABI_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#if defined(__GNUC__) || defined(__clang__)
#define SFJ_HIDDEN __attribute__((visibility("hidden")))
#else
#define SFJ_HIDDEN
#endif

enum {
    SFJ_ABI_V1 = 1,
    SFJ_K1_ECDSA = 1,
    SFJ_P256_ECDSA = 2,
    SFJ_K1_BIP340 = 3,
    SFJ_OK = 0,
    SFJ_INVALID = 1,
    SFJ_RETRY = 2,
    SFJ_ERROR = 3
};

enum sfj_dit_posture_e {
    SFJ_DIT_UNAVAILABLE = 0,
    SFJ_DIT_ASSUMED = 1,
    SFJ_DIT_ENFORCED = 2,
    SFJ_DIT_NOT_RUN = 3
};

struct sfj_verify_v1 {
    uint32_t abi;
    uint32_t suite;
    uint8_t digest_or_challenge[32];
    uint8_t public_xy_be[64];
    uint8_t sig_rs_be[64];
};

struct sfj_attempt_v1 {
    uint32_t abi;
    uint32_t suite;
    uint8_t digest[32];
};

struct sfj_vault_frame;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(struct sfj_verify_v1) == 168U,
               "sfj_verify_v1 must be 168 bytes");
_Static_assert(offsetof(struct sfj_verify_v1, public_xy_be) == 40U,
               "sfj_verify_v1.public_xy_be offset must be 40");
_Static_assert(offsetof(struct sfj_verify_v1, sig_rs_be) == 104U,
               "sfj_verify_v1.sig_rs_be offset must be 104");
_Static_assert(sizeof(struct sfj_attempt_v1) == 40U,
               "sfj_attempt_v1 must be 40 bytes");
_Static_assert(offsetof(struct sfj_attempt_v1, digest) == 8U,
               "sfj_attempt_v1.digest offset must be 8");
#endif

/* Public/guarded bridge entrypoints (verify-only bridge vs guarded vault CT bridge). */
SFJ_HIDDEN int32_t sfj_verify_v1(const struct sfj_verify_v1 *in);
SFJ_HIDDEN int32_t sfj_decompress_v1(uint32_t suite,
                                     uint8_t out_xy_be[64],
                                     const uint8_t comp33[33]);
SFJ_HIDDEN int32_t sfj_sign_attempt_v1(struct sfj_vault_frame *frame,
                                       const struct sfj_attempt_v1 *in);

#ifndef SFJ_PUB_ONLY
/*
 * Explicit 64-byte aligned workspace for ARM64 constant-time signing &
 * fixed-base scalar multiplication (R1-02).
 *
 * Keeps ALL transitive secret-derived intermediates (projective/homogeneous
 * point accumulators, recoded Booth comb digits, SafeGCD divsteps matrices,
 * nonce inverses, RCB temporaries, wide scalar products, and bridge staging)
 * inside a caller-provided mlocked vault workspace or the guarded mlocked
 * internal fallback arena rather than automatic thread-stack arrays.
 */
typedef struct sfj_arm64_proj {
    uint64_t x[4];
    uint64_t y[4];
    uint64_t z[4];
} sfj_arm64_proj_t;

typedef struct sfj_arm64_kernel_scratch {
    sfj_arm64_proj_t acc;
    sfj_arm64_proj_t nxt;
    uint64_t px[4];
    uint64_t py[4];
    uint64_t z_std[4];
    uint64_t z_inv[4];
    uint64_t rx[4];
    uint64_t ry[4];
    uint64_t r_sc[4];
    uint64_t k_inv[4];
    uint64_t rd[4];
    uint64_t zrd[4];
    uint64_t s_sc[4];
    uint64_t wide_prod[8];
    uint64_t rcb_t[60];
    uint64_t sg_uvqr_u64[4];
    int64_t  sg_uvqr_i64[4];
    uint32_t k1_comb_w[12];
    uint32_t _pad[4];
} sfj_arm64_kernel_scratch_t;

#define SFJ_ARM64_JASMIN_STACK_U64S 256U
#define SFJ_ARM64_JASMIN_STACK_BYTES 2048U
#define SFJ_ARM64_WS_JASMIN_STACK_OFFSET 1408U
#define SFJ_ARM64_WS_JASMIN_STACK_TOP_OFFSET 3456U

typedef struct sfj_arm64_sign_ws {
    _Alignas(64) sfj_arm64_kernel_scratch_t scratch;
    uint64_t out_pair[8];
    uint64_t attempt_z[4];
    uint64_t attempt_r[4];
    uint64_t attempt_s[4];
    uint64_t _ws_pad[4];
    uint64_t jasmin_stack[SFJ_ARM64_JASMIN_STACK_U64S];
} sfj_arm64_sign_ws_t;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(sfj_arm64_proj_t) == 96U,
               "sfj_arm64_proj_t must be 96 bytes");
_Static_assert(sizeof(sfj_arm64_kernel_scratch_t) == 1216U,
               "sfj_arm64_kernel_scratch_t must be 1216 bytes");
_Static_assert(sizeof(sfj_arm64_sign_ws_t) == 3456U,
               "sfj_arm64_sign_ws_t must be 3456 bytes");
_Static_assert(_Alignof(sfj_arm64_sign_ws_t) == 64U,
               "sfj_arm64_sign_ws_t must be 64-byte aligned");
_Static_assert(offsetof(sfj_arm64_sign_ws_t, scratch) == 0U,
               "sfj_arm64_sign_ws_t.scratch must start at offset 0");
_Static_assert(offsetof(sfj_arm64_sign_ws_t, jasmin_stack) == SFJ_ARM64_WS_JASMIN_STACK_OFFSET,
               "sfj_arm64_sign_ws_t.jasmin_stack offset must be 1408");
_Static_assert(sizeof(((sfj_arm64_sign_ws_t *)0)->jasmin_stack) == SFJ_ARM64_JASMIN_STACK_BYTES,
               "sfj_arm64_sign_ws_t.jasmin_stack must be 2048 bytes");
_Static_assert((offsetof(sfj_arm64_sign_ws_t, jasmin_stack) & 15U) == 0U &&
               (SFJ_ARM64_WS_JASMIN_STACK_TOP_OFFSET & 15U) == 0U,
               "sfj_arm64_sign_ws_t.jasmin_stack bounds must be 16-byte aligned");
/* Locked byte offsets consumed by ARMv8-A Jasmin point kernels (SFC-001). */
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, acc) == 0U,
               "ws.scratch.acc offset must be 0");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, nxt) == 96U,
               "ws.scratch.nxt offset must be 96");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, px) == 192U,
               "ws.scratch.px offset must be 192");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, py) == 224U,
               "ws.scratch.py offset must be 224");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, z_std) == 256U,
               "ws.scratch.z_std offset must be 256");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, z_inv) == 288U,
               "ws.scratch.z_inv offset must be 288");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, rx) == 320U,
               "ws.scratch.rx offset must be 320");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, ry) == 352U,
               "ws.scratch.ry offset must be 352");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, r_sc) == 384U,
               "ws.scratch.r_sc offset must be 384");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, k_inv) == 416U,
               "ws.scratch.k_inv offset must be 416");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, rd) == 448U,
               "ws.scratch.rd offset must be 448");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, zrd) == 480U,
               "ws.scratch.zrd offset must be 480");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, s_sc) == 512U,
               "ws.scratch.s_sc offset must be 512");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, wide_prod) == 544U,
               "ws.scratch.wide_prod offset must be 544");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, rcb_t) == 608U,
               "ws.scratch.rcb_t offset must be 608");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, sg_uvqr_u64) == 1088U,
               "ws.scratch.sg_uvqr_u64 offset must be 1088");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, sg_uvqr_i64) == 1120U,
               "ws.scratch.sg_uvqr_i64 offset must be 1120");
_Static_assert(offsetof(sfj_arm64_kernel_scratch_t, k1_comb_w) == 1152U,
               "ws.scratch.k1_comb_w offset must be 1152");
#endif

static inline uint64_t sfj_ws_wipe_verify_u64(volatile uint64_t *p, size_t n)
{
    for (size_t i = 0U; i < n; ++i) {
        p[i] = 0ULL;
    }
#if !defined(__CPROVER__) && !defined(__CPROVER) && (defined(__GNUC__) || defined(__clang__))
    __asm__ __volatile__("" :: "r"(p) : "memory");
#endif
    uint64_t acc = 0ULL;
    for (size_t i = 0U; i < n; ++i) {
        acc |= p[i];
    }
#if !defined(__CPROVER__) && !defined(__CPROVER) && (defined(__GNUC__) || defined(__clang__))
    __asm__ __volatile__("" : "+r"(acc) :: "memory");
#endif
    return acc;
}

static inline uint64_t sfj_ws_wipe_verify_i64(volatile int64_t *p, size_t n)
{
    for (size_t i = 0U; i < n; ++i) {
        p[i] = 0LL;
    }
#if !defined(__CPROVER__) && !defined(__CPROVER) && (defined(__GNUC__) || defined(__clang__))
    __asm__ __volatile__("" :: "r"(p) : "memory");
#endif
    uint64_t acc = 0ULL;
    for (size_t i = 0U; i < n; ++i) {
        acc |= (uint64_t)p[i];
    }
#if !defined(__CPROVER__) && !defined(__CPROVER) && (defined(__GNUC__) || defined(__clang__))
    __asm__ __volatile__("" : "+r"(acc) :: "memory");
#endif
    return acc;
}

static inline uint64_t sfj_ws_wipe_verify_u32(volatile uint32_t *p, size_t n)
{
    for (size_t i = 0U; i < n; ++i) {
        p[i] = 0U;
    }
#if !defined(__CPROVER__) && !defined(__CPROVER) && (defined(__GNUC__) || defined(__clang__))
    __asm__ __volatile__("" :: "r"(p) : "memory");
#endif
    uint64_t acc = 0ULL;
    for (size_t i = 0U; i < n; ++i) {
        acc |= (uint64_t)p[i];
    }
#if !defined(__CPROVER__) && !defined(__CPROVER) && (defined(__GNUC__) || defined(__clang__))
    __asm__ __volatile__("" : "+r"(acc) :: "memory");
#endif
    return acc;
}

static inline uint64_t sfj_arm64_ws_wipe_verify_scratch_inline(sfj_arm64_sign_ws_t *ws)
{
    uint64_t acc = 0ULL;
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.acc.x, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.acc.y, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.acc.z, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.nxt.x, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.nxt.y, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.nxt.z, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.px, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.py, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.z_std, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.z_inv, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.rx, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.ry, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.r_sc, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.k_inv, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.rd, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.zrd, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.s_sc, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.wide_prod, 8U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.rcb_t, 60U);
    acc |= sfj_ws_wipe_verify_u64(ws->scratch.sg_uvqr_u64, 4U);
    acc |= sfj_ws_wipe_verify_i64(ws->scratch.sg_uvqr_i64, 4U);
    acc |= sfj_ws_wipe_verify_u32(ws->scratch.k1_comb_w, 12U);
    acc |= sfj_ws_wipe_verify_u32(ws->scratch._pad, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->jasmin_stack, SFJ_ARM64_JASMIN_STACK_U64S);
    return acc;
}

static inline uint64_t sfj_arm64_ws_wipe_verify_all_inline(sfj_arm64_sign_ws_t *ws)
{
    uint64_t acc = sfj_arm64_ws_wipe_verify_scratch_inline(ws);
    acc |= sfj_ws_wipe_verify_u64(ws->out_pair, 8U);
    acc |= sfj_ws_wipe_verify_u64(ws->attempt_z, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->attempt_r, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->attempt_s, 4U);
    acc |= sfj_ws_wipe_verify_u64(ws->_ws_pad, 4U);
    return acc;
}

SFJ_HIDDEN int32_t sfj_vault_sign_core_ct_ws(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    sfj_arm64_sign_ws_t *ws);

SFJ_HIDDEN int32_t sfj_vault_scalar_mul_base_ct_ws(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4],
    sfj_arm64_sign_ws_t *ws);

SFJ_HIDDEN uint64_t sfj_arm64_ws_wipe_verify_scratch(sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN uint64_t sfj_arm64_ws_wipe_verify_all(sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN sfj_arm64_sign_ws_t *sfj_arm64_ws_acquire_standalone(void);
SFJ_HIDDEN void sfj_arm64_ws_release_fallback(sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN int32_t sfj_arm64_ws_pool_is_mlocked(void);

typedef struct sfj_sigmask_state {
#if defined(__linux__)
    uint64_t mask;
#else
    uint64_t mask[16];
#endif
    int ok;
} sfj_sigmask_state_t;

static inline sfj_sigmask_state_t sfj_sigmask_none(void)
{
    sfj_sigmask_state_t s;
#if defined(__linux__)
    s.mask = 0ULL;
#else
    for (size_t i = 0U; i < 16U; ++i) {
        s.mask[i] = 0ULL;
    }
#endif
    s.ok = 0;
    return s;
}

SFJ_HIDDEN int32_t sfj_host_signal_posture_check(void);
SFJ_HIDDEN sfj_sigmask_state_t sfj_sigmask_enter(void);
SFJ_HIDDEN void sfj_sigmask_leave(sfj_sigmask_state_t state);
SFJ_HIDDEN int sfj_arm_dit_is_active(void);

/* =========================================================================
 * ARMv8-A Jasmin Constant-Time Field, Scalar & Point Kernels (SFC-001)
 * Compiled with: jasminc 2026.09.0 -arch armv8a -stack-zero loop -wall
 * Verified with: jasmin-ct --arch=armv8a --doit
 * NEVER linked into verify-only workers (guarded by !SFJ_PUB_ONLY).
 * ========================================================================= */

/* secp256k1 Fp & Fn ARMv8-A Jasmin CT kernels */
SFJ_HIDDEN void sfj_arm_k1_fp_mul(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_k1_fp_sqr(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_arm_k1_fp_add(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_k1_fp_sub(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_k1_fp_neg(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_arm_k1_fp_cselect(uint64_t out[4],
                                      const uint64_t a[4],
                                      const uint64_t b[4],
                                      uint64_t cond);
SFJ_HIDDEN void sfj_arm_k1_fp_inv_ct(uint64_t out[4], const uint64_t a[4]);

SFJ_HIDDEN void sfj_arm_k1_fn_mul(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_k1_fn_add(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_k1_fn_sub(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_k1_fn_inv_ct(uint64_t out[4], const uint64_t a[4]);

/* NIST P-256 Fp Montgomery & Fn ARMv8-A Jasmin CT kernels */
SFJ_HIDDEN void sfj_arm_p256_fp_to_mont(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_arm_p256_fp_from_mont(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_arm_p256_fp_mul_mont(uint64_t out[4],
                                         const uint64_t a[4],
                                         const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_p256_fp_sqr_mont(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_arm_p256_fp_add(uint64_t out[4],
                                    const uint64_t a[4],
                                    const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_p256_fp_sub(uint64_t out[4],
                                    const uint64_t a[4],
                                    const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_p256_fp_neg(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_arm_p256_fp_cselect(uint64_t out[4],
                                        const uint64_t a[4],
                                        const uint64_t b[4],
                                        uint64_t cond);
SFJ_HIDDEN void sfj_arm_p256_fp_inv_ct(uint64_t out[4], const uint64_t a[4]);

SFJ_HIDDEN void sfj_arm_p256_fn_mul(uint64_t out[4],
                                    const uint64_t a[4],
                                    const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_p256_fn_add(uint64_t out[4],
                                    const uint64_t a[4],
                                    const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_p256_fn_sub(uint64_t out[4],
                                    const uint64_t a[4],
                                    const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_p256_fn_inv_ct(uint64_t out[4], const uint64_t a[4]);

/* secp256k1 & NIST P-256 Coarse Point / Signing ARMv8-A Jasmin CT kernels */
SFJ_HIDDEN uint64_t sfj_arm_k1_scalar_mul_base_ct(uint64_t out_xy[8],
                                                  const uint64_t k_in[4],
                                                  const uint64_t *comb_tbl,
                                                  sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN uint64_t sfj_arm_k1_sign_core_ct(uint64_t out_rs[8],
                                            const uint64_t d_in[4],
                                            const uint64_t k_in[4],
                                            const uint64_t z_in[4],
                                            const uint64_t *comb_tbl,
                                            sfj_arm64_sign_ws_t *ws);

SFJ_HIDDEN void sfj_arm_p256_scalar_mul_base_ct(uint64_t out_x[4],
                                                uint64_t out_y[4],
                                                const uint64_t k_in[4],
                                                const uint64_t *g_ct_table,
                                                sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN uint64_t sfj_arm_p256_sign_core_ct(uint64_t out_r[4],
                                              uint64_t out_s[4],
                                              const uint64_t k_in[4],
                                              const uint64_t d_in[4],
                                              const uint64_t z_in[4],
                                              const uint64_t *g_ct_table,
                                              sfj_arm64_sign_ws_t *ws);

/* Locked-workspace stack-switch trampolines (sfj_arm64_ws_stack.S, SFC-001) */
SFJ_HIDDEN uint64_t sfj_arm_k1_scalar_mul_base_ct_ws_stack(
    uint64_t out_xy[8],
    const uint64_t k_in[4],
    const uint64_t *comb_tbl,
    sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN uint64_t sfj_arm_k1_sign_core_ct_ws_stack(
    uint64_t out_rs[8],
    const uint64_t d_in[4],
    const uint64_t k_in[4],
    const uint64_t z_in[4],
    const uint64_t *comb_tbl,
    sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN void sfj_arm_p256_scalar_mul_base_ct_ws_stack(
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k_in[4],
    const uint64_t *g_ct_table,
    sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN uint64_t sfj_arm_p256_sign_core_ct_ws_stack(
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t k_in[4],
    const uint64_t d_in[4],
    const uint64_t z_in[4],
    const uint64_t *g_ct_table,
    sfj_arm64_sign_ws_t *ws);
#endif /* !SFJ_PUB_ONLY */

/* Public verify-only chunked batch status codes, profiles & flags (R9). */
enum {
    SFJ_BATCH_OK = 0,
    SFJ_BATCH_INVALID_SIG = 1,
    SFJ_BATCH_MALFORMED = 2,
    SFJ_BATCH_INVALID_ITEM = 251,
    SFJ_BATCH_FALLBACK_SERIAL = 254
};

enum {
    SFJ_BATCH_PROFILE_K1_CIP49 = 1,
    SFJ_BATCH_PROFILE_K1_BITCOIN_DER = 2,
    SFJ_BATCH_PROFILE_P256_DER = 3
};

enum {
    SFJ_BATCH_FLAG_NONE = 0U,
    SFJ_BATCH_FLAG_FORCE_NO_ENTROPY = 1U
};

SFJ_HIDDEN int32_t sfj_pub_verify_ecdsa_k1_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    uint32_t profile,
    uint8_t *out_status);

SFJ_HIDDEN int32_t sfj_pub_verify_ecdsa_p256_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    uint8_t *out_status);

SFJ_HIDDEN int32_t sfj_pub_verify_bip340_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    uint32_t flags,
    uint8_t *out_status);

SFJ_HIDDEN int32_t sfj_k1_pub_verify_bip340_limbs(
    const uint64_t e[4],
    const uint64_t rx[4],
    const uint64_t s[4],
    const uint64_t pxy[8]);

/* Runtime capability detection & ARMv8.4-DIT hardware posture helpers. */
SFJ_HIDDEN int sfj_cpu_has_adx_bmi2(void);
SFJ_HIDDEN int sfj_cpu_has_arm_dit(void);
SFJ_HIDDEN uint64_t sfj_arm_dit_enter(void);
SFJ_HIDDEN void sfj_arm_dit_leave(uint64_t saved_dit);
SFJ_HIDDEN int sfj_dit_posture(void);
SFJ_HIDDEN const char *sfj_dit_posture_name(int posture);

/* =========================================================================
 * Internal Field & Scalar Test Entrypoints: secp256k1 (Fp & Fn)
 * ========================================================================= */

SFJ_HIDDEN void sfj_k1_fp_mul(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4]);
SFJ_HIDDEN void sfj_k1_fp_sqr(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_k1_fp_add(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4]);
SFJ_HIDDEN void sfj_k1_fp_sub(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4]);
SFJ_HIDDEN void sfj_k1_fp_neg(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_k1_fp_cselect(uint64_t out[4],
                                  const uint64_t a[4],
                                  const uint64_t b[4],
                                  uint64_t cond);
SFJ_HIDDEN void sfj_k1_fp_inv_ct(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN uint64_t sfj_k1_fp_sqrt_pub(uint64_t out[4], const uint64_t a[4]);

SFJ_HIDDEN void sfj_k1_fn_mul(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4]);
SFJ_HIDDEN void sfj_k1_fn_add(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4]);
SFJ_HIDDEN void sfj_k1_fn_sub(uint64_t out[4],
                              const uint64_t a[4],
                              const uint64_t b[4]);
SFJ_HIDDEN void sfj_k1_fn_inv_ct(uint64_t out[4], const uint64_t a[4]);

/* =========================================================================
 * Stock ARMv8-A Jasmin Verified Leaves (aarch64)
 * ========================================================================= */

SFJ_HIDDEN uint64_t sfj_arm_add256_ct(uint64_t out[4],
                                      const uint64_t a[4],
                                      const uint64_t b[4]);
SFJ_HIDDEN void sfj_arm_cselect256_ct(uint64_t out[4],
                                      const uint64_t a[4],
                                      const uint64_t b[4],
                                      uint64_t cond);
SFJ_HIDDEN void sfj_arm_table_select_ct(uint64_t out[4],
                                        const uint64_t *table,
                                        uint64_t count,
                                        uint64_t index);

/* =========================================================================
 * Internal Field & Scalar Test Entrypoints: NIST P-256 (Fp Mont & Fn)
 * ========================================================================= */

SFJ_HIDDEN void sfj_p256_fp_to_mont(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_p256_fp_from_mont(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_p256_fp_mul_mont(uint64_t out[4],
                                     const uint64_t a[4],
                                     const uint64_t b[4]);
SFJ_HIDDEN void sfj_p256_fp_sqr_mont(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_p256_fp_add(uint64_t out[4],
                                const uint64_t a[4],
                                const uint64_t b[4]);
SFJ_HIDDEN void sfj_p256_fp_sub(uint64_t out[4],
                                const uint64_t a[4],
                                const uint64_t b[4]);
SFJ_HIDDEN void sfj_p256_fp_neg(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN void sfj_p256_fp_cselect(uint64_t out[4],
                                    const uint64_t a[4],
                                    const uint64_t b[4],
                                    uint64_t cond);
SFJ_HIDDEN void sfj_p256_fp_inv_ct(uint64_t out[4], const uint64_t a[4]);
SFJ_HIDDEN uint64_t sfj_p256_fp_sqrt_pub(uint64_t out[4], const uint64_t a[4]);

SFJ_HIDDEN void sfj_p256_fn_mul(uint64_t out[4],
                                const uint64_t a[4],
                                const uint64_t b[4]);
SFJ_HIDDEN void sfj_p256_fn_add(uint64_t out[4],
                                const uint64_t a[4],
                                const uint64_t b[4]);
SFJ_HIDDEN void sfj_p256_fn_sub(uint64_t out[4],
                                const uint64_t a[4],
                                const uint64_t b[4]);
SFJ_HIDDEN void sfj_p256_fn_inv_ct(uint64_t out[4], const uint64_t a[4]);

#ifdef __cplusplus
}
#endif

#endif /* SF_JASMIN_ABI_H */
