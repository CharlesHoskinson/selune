/*
 * NIST P-256 (secp256r1) Precomputed Table Bindings & Coarse Point Kernel ABI
 *
 * Separation invariant (JASMIN-SF-020 / JASMIN-SF-022):
 * - Public verification tables live in sf_precomp_p256_pub.c (w=13 wNAF, 128 KiB).
 * - Secret CT signing tables live in sf_precomp_p256_ct.c (2-phase w=6 Booth comb, 44 KiB).
 * - Public translation units define SFJ_P256_PUB_ONLY before including this header so
 *   verify-only workers never reference or link signing kernels or secret comb tables.
 */

#ifndef SF_PRECOMP_P256_H
#define SF_PRECOMP_P256_H

#include <stdint.h>
#include "sf_jasmin_abi.h"

#ifdef __cplusplus
extern "C" {
#endif

/* ============================================================================
 * Pinned P-256 Curve Constants in Montgomery 4x64 Form (R = 2^256 mod p_256)
 * ============================================================================ */

/* Montgomery 1 = R mod p_256 = 2^256 - p_256 */
#define SFJ_P256_R_MONT_0 0x0000000000000001ULL
#define SFJ_P256_R_MONT_1 0xFFFFFFFF00000000ULL
#define SFJ_P256_R_MONT_2 0xFFFFFFFFFFFFFFFFULL
#define SFJ_P256_R_MONT_3 0x00000000FFFFFFFEULL

/* Curve parameter b in Montgomery form: b * R mod p_256 */
#define SFJ_P256_B_MONT_0 0xD89CDF6229C4BDDFULL
#define SFJ_P256_B_MONT_1 0xACF005CD78843090ULL
#define SFJ_P256_B_MONT_2 0xE5A220ABF7212ED6ULL
#define SFJ_P256_B_MONT_3 0xDC30061D04874834ULL

/* p_256 - n_256 (exact 128-bit threshold for the ECDSA projective r + n < p check) */
#define SFJ_P256_P_MINUS_N_0 0x0C46353D039CDAAEULL
#define SFJ_P256_P_MINUS_N_1 0x4319055358E8617BULL
#define SFJ_P256_P_MINUS_N_2 0x0000000000000000ULL
#define SFJ_P256_P_MINUS_N_3 0x0000000000000000ULL

/* Table shape constants */
#define SFJ_P256_PUB_WNAF_WIDTH   13U
#define SFJ_P256_PUB_NUM_POINTS   2048U
#define SFJ_P256_PUB_TABLE_U64S   (SFJ_P256_PUB_NUM_POINTS * 8U)
#define SFJ_P256_PUB_TABLE_BYTES  (SFJ_P256_PUB_TABLE_U64S * 8U)

#define SFJ_P256_CT_BOOTH_WIDTH   6U
#define SFJ_P256_CT_NUM_ROWS      22U
#define SFJ_P256_CT_COLS_PER_ROW  32U
#define SFJ_P256_CT_TABLE_U64S    (SFJ_P256_CT_NUM_ROWS * SFJ_P256_CT_COLS_PER_ROW * 8U)
#define SFJ_P256_CT_TABLE_BYTES   (SFJ_P256_CT_TABLE_U64S * 8U)

struct sfj_p256_precomp_meta {
    const char *domain_tag;
    const char *generator;
    uint32_t width;
    uint32_t rows;
    uint32_t entries_per_row;
    uint32_t point_bytes;
    uint32_t total_bytes;
    uint8_t sha256[32];
};

/* ============================================================================
 * Public Verification Table & Entrypoints (verify-only safe)
 * ============================================================================ */

extern const struct sfj_p256_precomp_meta sfj_p256_precomp_pub_meta;
extern const uint64_t sfj_p256_precomp_pub_table[SFJ_P256_PUB_TABLE_U64S];

SFJ_HIDDEN int32_t sfj_p256_verify_x86(const struct sfj_verify_v1 *in,
                                       const uint64_t *g_pub_table);
SFJ_HIDDEN int32_t sfj_p256_pub_decompress_x86(uint8_t out_xy_be[64],
                                               const uint8_t comp33[33]);

SFJ_HIDDEN int32_t sfj_p256_verify_arm(const struct sfj_verify_v1 *in);
SFJ_HIDDEN int32_t sfj_p256_pub_decompress_arm(uint8_t out_xy_be[64],
                                               const uint8_t comp33[33]);

#ifndef SFJ_P256_PUB_ONLY
/* ============================================================================
 * Secret Constant-Time Signing Table & Entrypoints (NEVER linked in verify-only)
 * ============================================================================ */

extern const struct sfj_p256_precomp_meta sfj_p256_precomp_ct_meta;
extern const uint64_t sfj_p256_precomp_ct_table[SFJ_P256_CT_TABLE_U64S];

SFJ_HIDDEN void sfj_p256_scalar_mul_base_ct_x86(uint64_t out_x[4],
                                                uint64_t out_y[4],
                                                const uint64_t k[4],
                                                const uint64_t *g_ct_table);
SFJ_HIDDEN int32_t sfj_p256_sign_core_ct_x86(uint64_t out_r[4],
                                             uint64_t out_s[4],
                                             const uint64_t k[4],
                                             const uint64_t d[4],
                                             const uint64_t z[4],
                                             const uint64_t *g_ct_table);

SFJ_HIDDEN void sfj_p256_scalar_mul_base_ct_arm(uint64_t out_x[4],
                                                uint64_t out_y[4],
                                                const uint64_t k[4]);
SFJ_HIDDEN int32_t sfj_p256_sign_core_ct_arm(uint64_t out_r[4],
                                             uint64_t out_s[4],
                                             const uint64_t k[4],
                                             const uint64_t d[4],
                                             const uint64_t z[4]);

/* Internal no-nested-DIT leaf helpers invoked strictly inside the outer
 * verified PSTATE.DIT frame in sf_jasmin_ct_bridge.c (V032-H-022 / R1-02).
 * Direct callers outside the vault frame MUST call the wrappers above. */
SFJ_HIDDEN void sfj_p256_scalar_mul_base_ct_arm_in_dit(uint64_t out_x[4],
                                                       uint64_t out_y[4],
                                                       const uint64_t k[4],
                                                       sfj_arm64_sign_ws_t *ws);
SFJ_HIDDEN int32_t sfj_p256_sign_core_ct_arm_in_dit(uint64_t out_r[4],
                                                    uint64_t out_s[4],
                                                    const uint64_t k[4],
                                                    const uint64_t d[4],
                                                    const uint64_t z[4],
                                                    sfj_arm64_sign_ws_t *ws);
#endif /* SFJ_P256_PUB_ONLY */

#ifdef __cplusplus
}
#endif

#endif /* SF_PRECOMP_P256_H */
