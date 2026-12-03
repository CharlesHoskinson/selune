/*
 * Silverfire secp256k1 Precomputed Tables & Coarse-Grained Kernel Declarations
 *
 * Strictly separates public verification tables/entrypoints from secret signing
 * tables/entrypoints so verify-only workers link ONLY public objects.
 *
 * Table geometry:
 * - Public G / phi(G) w=13 odd multiples: 2048 affine 4x64 points for G
 *   (interleaved {x[4], y[4]}, 64-byte aligned, 128 KiB) followed immediately
 *   by 2048 affine 4x64 x-coordinates for phi(G) = (beta * x, y) (64 KiB).
 *   Total public table footprint: 192 KiB (L2-resident).
 * - Secret CT signed Booth comb (B=11, t=6, d=4, covering 264 bits):
 *   11 blocks x 32 affine 4x64 points = 352 points = 22,528 bytes (22.0 KiB,
 *   strictly L1d-resident on both x86-64 Lion Cove and ARMv9 Cortex-X925).
 */

#ifndef SF_PRECOMP_SECP_H
#define SF_PRECOMP_SECP_H

#include <stdint.h>
#include "sf_jasmin_abi.h"

#ifdef __cplusplus
extern "C" {
#endif

/* Public verification w=13 odd-multiples table constants */
#define SFJ_K1_PUB_W              13U
#define SFJ_K1_PUB_N              2048U
#define SFJ_K1_PUB_G_XY_U64S      (SFJ_K1_PUB_N * 8U)    /* 16384 u64 = 128 KiB */
#define SFJ_K1_PUB_PHIG_X_U64S    (SFJ_K1_PUB_N * 4U)    /*  8192 u64 =  64 KiB */
#define SFJ_K1_PUB_TOTAL_U64S     (SFJ_K1_PUB_G_XY_U64S + SFJ_K1_PUB_PHIG_X_U64S)
#define SFJ_K1_PUB_PHIG_X_OFFSET  SFJ_K1_PUB_G_XY_U64S   /* byte offset 131072  */

/* Secret signing L1d-resident signed Booth comb constants (B=11, t=6, d=4) */
#define SFJ_K1_COMB_BLOCKS        11U
#define SFJ_K1_COMB_TEETH         6U
#define SFJ_K1_COMB_SPACING       4U
#define SFJ_K1_COMB_ROW_POINTS    32U
#define SFJ_K1_COMB_TOTAL_POINTS  (SFJ_K1_COMB_BLOCKS * SFJ_K1_COMB_ROW_POINTS)
#define SFJ_K1_COMB_TOTAL_U64S    (SFJ_K1_COMB_TOTAL_POINTS * 8U) /* 2816 u64 = 22 KiB */

/* =========================================================================
 * Public Verification Table & Entrypoints (sf_precomp_secp_pub.c + *_pub)
 * ========================================================================= */
#ifndef SFJ_SECP_CT_ONLY

SFJ_HIDDEN extern const uint64_t sfj_k1_pub_g_table[SFJ_K1_PUB_TOTAL_U64S];
SFJ_HIDDEN extern const uint8_t  sfj_k1_pub_table_sha256[32];

#if defined(__x86_64__)
SFJ_HIDDEN uint64_t sfj_k1_verify_ecdsa_x86(const uint64_t z_in[4],
                                            const uint64_t r_in[4],
                                            const uint64_t s_in[4],
                                            const uint64_t qxy_in[8],
                                            const uint64_t *g_tbl);

SFJ_HIDDEN uint64_t sfj_k1_verify_bip340_x86(const uint64_t e_in[4],
                                             const uint64_t rx_in[4],
                                             const uint64_t s_in[4],
                                             const uint64_t pxy_in[8],
                                             const uint64_t *g_tbl);

SFJ_HIDDEN uint64_t sfj_k1_pub_decompress_x86(uint64_t out_xy[8],
                                              const uint64_t x_in[4],
                                              uint64_t y_odd);
#endif

#if defined(__aarch64__)
SFJ_HIDDEN uint64_t sfj_k1_verify_ecdsa_arm(const uint64_t z_in[4],
                                            const uint64_t r_in[4],
                                            const uint64_t s_in[4],
                                            const uint64_t qxy_in[8],
                                            const uint64_t *g_tbl);

SFJ_HIDDEN uint64_t sfj_k1_verify_bip340_arm(const uint64_t e_in[4],
                                             const uint64_t rx_in[4],
                                             const uint64_t s_in[4],
                                             const uint64_t pxy_in[8],
                                             const uint64_t *g_tbl);

SFJ_HIDDEN uint64_t sfj_k1_pub_decompress_arm(uint64_t out_xy[8],
                                              const uint64_t x_in[4],
                                              uint64_t y_odd);
#endif

#endif /* !SFJ_SECP_CT_ONLY */

/* =========================================================================
 * Secret Signing Table & Entrypoints (sf_precomp_secp_ct.c + *_ct)
 * ========================================================================= */
#ifndef SFJ_SECP_PUB_ONLY

SFJ_HIDDEN extern const uint64_t sfj_k1_ct_comb_table[SFJ_K1_COMB_TOTAL_U64S];
SFJ_HIDDEN extern const uint8_t  sfj_k1_ct_table_sha256[32];

#if defined(__x86_64__)
SFJ_HIDDEN uint64_t sfj_k1_scalar_mul_base_ct_x86(uint64_t out_xy[8],
                                                  const uint64_t k_in[4],
                                                  const uint64_t *comb_tbl);

SFJ_HIDDEN uint64_t sfj_k1_sign_core_ct_x86(uint64_t out_rs[8],
                                            const uint64_t d_in[4],
                                            const uint64_t k_in[4],
                                            const uint64_t z_in[4],
                                            const uint64_t *comb_tbl);
#endif

#if defined(__aarch64__)
SFJ_HIDDEN uint64_t sfj_k1_scalar_mul_base_ct_arm(uint64_t out_xy[8],
                                                  const uint64_t k_in[4],
                                                  const uint64_t *comb_tbl);

SFJ_HIDDEN uint64_t sfj_k1_sign_core_ct_arm(uint64_t out_rs[8],
                                            const uint64_t d_in[4],
                                            const uint64_t k_in[4],
                                            const uint64_t z_in[4],
                                            const uint64_t *comb_tbl);

/* Internal no-nested-DIT leaf helpers invoked strictly inside the outer
 * verified PSTATE.DIT frame in sf_jasmin_ct_bridge.c (V032-H-022 / R1-02).
 * Direct callers outside the vault frame MUST call the wrappers above. */
SFJ_HIDDEN uint64_t sfj_k1_scalar_mul_base_ct_arm_in_dit(uint64_t out_xy[8],
                                                         const uint64_t k_in[4],
                                                         const uint64_t *comb_tbl,
                                                         sfj_arm64_sign_ws_t *ws);

SFJ_HIDDEN uint64_t sfj_k1_sign_core_ct_arm_in_dit(uint64_t out_rs[8],
                                                   const uint64_t d_in[4],
                                                   const uint64_t k_in[4],
                                                   const uint64_t z_in[4],
                                                   const uint64_t *comb_tbl,
                                                   sfj_arm64_sign_ws_t *ws);
#endif

#endif /* !SFJ_SECP_PUB_ONLY */

#ifdef __cplusplus
}
#endif

#endif /* SF_PRECOMP_SECP_H */
