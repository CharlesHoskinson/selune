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
