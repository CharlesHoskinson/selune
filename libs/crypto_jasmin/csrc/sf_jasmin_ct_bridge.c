/*
 * Silverfire Jasmin Secret Constant-Time Signing Bridge (Guarded Vault Only)
 *
 * Strictly separated from sf_jasmin_pub_bridge.c: linked ONLY into guarded
 * native vault signing targets (libs/crypto_ffi and libs/crypto_ecdsa vault stub,
 * completely garbage-collected out of verify-only workers like selune_mcw).
 */

#include <stdint.h>
#include <string.h>

#include "sf_jasmin_abi.h"
#include "sf_precomp_secp.h"
#include "sf_precomp_p256.h"

#ifndef SFJ_CT_BRIDGE_LINKAGE
#define SFJ_CT_BRIDGE_LINKAGE SFJ_HIDDEN
#endif

extern SFJ_HIDDEN int sfj_arm_dit_is_active(void);

static int g_sfj_vault_last_dit_posture = SFJ_DIT_UNAVAILABLE;

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_last_dit_posture(void);
SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_last_dit_posture(void)
{
    return (int32_t)__atomic_load_n(&g_sfj_vault_last_dit_posture, __ATOMIC_ACQUIRE);
}

static void sfj_ct_bridge_scrub_u64(uint64_t *p, size_t n)
{
    volatile uint64_t *vp = (volatile uint64_t *)p;
    for (size_t i = 0U; i < n; ++i) {
        vp[i] = 0ULL;
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" :: "r"(vp) : "memory");
#endif
}

static inline uint64_t sfj_ct_load_be64(const uint8_t p[8])
{
    return ((uint64_t)p[0] << 56) |
           ((uint64_t)p[1] << 48) |
           ((uint64_t)p[2] << 40) |
           ((uint64_t)p[3] << 32) |
           ((uint64_t)p[4] << 24) |
           ((uint64_t)p[5] << 16) |
           ((uint64_t)p[6] <<  8) |
           ((uint64_t)p[7]);
}

static inline void sfj_ct_store_be64(uint8_t p[8], uint64_t v)
{
    p[0] = (uint8_t)(v >> 56);
    p[1] = (uint8_t)(v >> 48);
    p[2] = (uint8_t)(v >> 40);
    p[3] = (uint8_t)(v >> 32);
    p[4] = (uint8_t)(v >> 24);
    p[5] = (uint8_t)(v >> 16);
    p[6] = (uint8_t)(v >>  8);
    p[7] = (uint8_t)(v);
}

static inline void sfj_ct_be32_to_le4(const uint8_t in[32], uint64_t out[4])
{
    out[3] = sfj_ct_load_be64(in +  0U);
    out[2] = sfj_ct_load_be64(in +  8U);
    out[1] = sfj_ct_load_be64(in + 16U);
    out[0] = sfj_ct_load_be64(in + 24U);
}

static inline void sfj_ct_le4_to_be32(const uint64_t in[4], uint8_t out[32])
{
    sfj_ct_store_be64(out +  0U, in[3]);
    sfj_ct_store_be64(out +  8U, in[2]);
    sfj_ct_store_be64(out + 16U, in[1]);
    sfj_ct_store_be64(out + 24U, in[0]);
}

struct sfj_vault_frame {
    uint64_t d_le[4];
    uint64_t k_le[4];
    uint8_t  out_r_be[32];
    uint8_t  out_s_be[32];
};

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_ct_available(void)
{
#if defined(__x86_64__)
    return sfj_cpu_has_adx_bmi2() ? 1 : 0;
#elif defined(__aarch64__)
    return sfj_cpu_has_arm_dit() ? 1 : 0;
#else
    return 0;
#endif
}

/*
 * Executes one constant-time ECDSA signing attempt ([k]G + r + s) strictly on
 * caller-supplied mlocked vault limb buffers:
 *   curve_id == 1 (secp256k1): calls sfj_k1_sign_core_ct_{x86,arm}(out_rs, d, k, z, comb_tbl)
 *   curve_id == 2 (P-256):     calls sfj_p256_sign_core_ct_{x86,arm}(out_r, out_s, k, d, z[, comb_tbl])
 *
 * Returns SFJ_OK (0), SFJ_RETRY (2), SFJ_ERROR (3), or -1 if CPU lacks required ISA/DIT.
 */
SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_sign_core_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4])
{
    if (out_r == NULL || out_s == NULL || d == NULL || k == NULL || z == NULL) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        if (out_r != NULL) {
            sfj_ct_bridge_scrub_u64(out_r, 4U);
        }
        if (out_s != NULL) {
            sfj_ct_bridge_scrub_u64(out_s, 4U);
        }
        return SFJ_ERROR;
    }
    if (!sfj_vault_ct_available()) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return -1;
    }

#if defined(__x86_64__)
    if (curve_id != (uint32_t)SFJ_K1_ECDSA && curve_id != (uint32_t)SFJ_P256_ECDSA) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return SFJ_ERROR;
    }
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     sfj_dit_posture(), __ATOMIC_RELEASE);
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        uint64_t out_rs[8];
        /* Note secp256k1 kernel argument order: (out_rs, d, k, z, comb_tbl). */
        uint64_t rc = sfj_k1_sign_core_ct_x86(out_rs, d, k, z, sfj_k1_ct_comb_table);
        for (size_t i = 0U; i < 4U; ++i) {
            out_r[i] = out_rs[i];
            out_s[i] = out_rs[4U + i];
        }
        sfj_ct_bridge_scrub_u64(out_rs, 8U);
        return (int32_t)rc;
    }
    /* Note P-256 kernel argument order: (out_r, out_s, k, d, z, comb_tbl). */
    return sfj_p256_sign_core_ct_x86(out_r, out_s, k, d, z, sfj_p256_precomp_ct_table);
#elif defined(__aarch64__)
    if (curve_id != (uint32_t)SFJ_K1_ECDSA && curve_id != (uint32_t)SFJ_P256_ECDSA) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return SFJ_ERROR;
    }

    /* Single outer PSTATE.DIT frame (V032-H-022): enter once, verify live bit-24
     * readback before secret work, call no-nested-DIT *_in_dit leaf helper,
     * re-verify bit 24 before exit, and restore caller's prior DIT state on every exit. */
    uint64_t saved_dit = sfj_arm_dit_enter();
    int dit_before = sfj_arm_dit_is_active();
    if ((saved_dit & 1ULL) == 0ULL || !dit_before) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        sfj_arm_dit_leave(saved_dit);
        return -1;
    }

    int32_t ret = SFJ_ERROR;
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        uint64_t out_rs[8];
        /* Note secp256k1 kernel argument order: (out_rs, d, k, z, comb_tbl). */
        uint64_t rc = sfj_k1_sign_core_ct_arm_in_dit(
            out_rs, d, k, z, sfj_k1_ct_comb_table);
        for (size_t i = 0U; i < 4U; ++i) {
            out_r[i] = out_rs[i];
            out_s[i] = out_rs[4U + i];
        }
        sfj_ct_bridge_scrub_u64(out_rs, 8U);
        ret = (int32_t)rc;
    } else {
        /* Note P-256 kernel argument order: (out_r, out_s, k, d, z). */
        ret = sfj_p256_sign_core_ct_arm_in_dit(out_r, out_s, k, d, z);
    }

    int dit_after = sfj_arm_dit_is_active();
    int verified_posture = (dit_before && dit_after) ? SFJ_DIT_ENFORCED
                                                     : SFJ_DIT_UNAVAILABLE;
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     verified_posture, __ATOMIC_RELEASE);
    if (!dit_after) {
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        ret = SFJ_ERROR;
    }
    sfj_arm_dit_leave(saved_dit);
    return ret;
#else
    (void)curve_id;
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
    sfj_ct_bridge_scrub_u64(out_r, 4U);
    sfj_ct_bridge_scrub_u64(out_s, 4U);
    return -1;
#endif
}

/*
 * Checked vault signing boundary enforcing r == ([k]G).x mod n binding (A2-02 / V032-H-014):
 * - verify_r_from_k == 0 is unconditionally rejected with SFJ_ERROR, SFJ_DIT_NOT_RUN posture,
 *   and zeroed outputs before entering any secret signing leaf.
 * - When expected_r != NULL, verifies in constant time that the k-derived r equals expected_r;
 *   any mismatch zeroes outputs and fails closed with SFJ_ERROR.
 */
SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_sign_s_checked_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    const uint64_t expected_r[4],
    int verify_r_from_k);

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_sign_s_checked_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    const uint64_t expected_r[4],
    int verify_r_from_k)
{
    if (verify_r_from_k == 0 || out_r == NULL || out_s == NULL ||
        d == NULL || k == NULL || z == NULL) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        if (out_r != NULL) {
            sfj_ct_bridge_scrub_u64(out_r, 4U);
        }
        if (out_s != NULL) {
            sfj_ct_bridge_scrub_u64(out_s, 4U);
        }
        return SFJ_ERROR;
    }

    int32_t rc = sfj_vault_sign_core_ct(curve_id, out_r, out_s, d, k, z);
    if (rc != SFJ_OK) {
        sfj_ct_bridge_scrub_u64(out_r, 4U);
        sfj_ct_bridge_scrub_u64(out_s, 4U);
        return rc;
    }

    if (expected_r != NULL) {
        uint64_t diff = (out_r[0] ^ expected_r[0]) |
                        (out_r[1] ^ expected_r[1]) |
                        (out_r[2] ^ expected_r[2]) |
                        (out_r[3] ^ expected_r[3]);
        if (diff != 0ULL) {
            sfj_ct_bridge_scrub_u64(out_r, 4U);
            sfj_ct_bridge_scrub_u64(out_s, 4U);
            return SFJ_ERROR;
        }
    }
    return SFJ_OK;
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_vault_scalar_mul_base_ct(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4])
{
    if (out_x == NULL || out_y == NULL || k == NULL) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        if (out_x != NULL) {
            sfj_ct_bridge_scrub_u64(out_x, 4U);
        }
        if (out_y != NULL) {
            sfj_ct_bridge_scrub_u64(out_y, 4U);
        }
        return SFJ_ERROR;
    }
    if (!sfj_vault_ct_available()) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        return -1;
    }

#if defined(__x86_64__)
    if (curve_id != (uint32_t)SFJ_K1_ECDSA && curve_id != (uint32_t)SFJ_P256_ECDSA) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        return SFJ_ERROR;
    }
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     sfj_dit_posture(), __ATOMIC_RELEASE);
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        uint64_t out_xy[8];
        uint64_t finite = sfj_k1_scalar_mul_base_ct_x86(out_xy, k, sfj_k1_ct_comb_table);
        for (size_t i = 0U; i < 4U; ++i) {
            out_x[i] = out_xy[i];
            out_y[i] = out_xy[4U + i];
        }
        sfj_ct_bridge_scrub_u64(out_xy, 8U);
        return (finite == 1ULL) ? SFJ_OK : SFJ_INVALID;
    }
    sfj_p256_scalar_mul_base_ct_x86(out_x, out_y, k, sfj_p256_precomp_ct_table);
    uint64_t nz = out_x[0] | out_x[1] | out_x[2] | out_x[3] |
                  out_y[0] | out_y[1] | out_y[2] | out_y[3];
    return (nz != 0ULL) ? SFJ_OK : SFJ_INVALID;
#elif defined(__aarch64__)
    if (curve_id != (uint32_t)SFJ_K1_ECDSA && curve_id != (uint32_t)SFJ_P256_ECDSA) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        return SFJ_ERROR;
    }

    uint64_t saved_dit = sfj_arm_dit_enter();
    int dit_before = sfj_arm_dit_is_active();
    if ((saved_dit & 1ULL) == 0ULL || !dit_before) {
        __atomic_store_n(&g_sfj_vault_last_dit_posture,
                         SFJ_DIT_UNAVAILABLE, __ATOMIC_RELEASE);
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        sfj_arm_dit_leave(saved_dit);
        return -1;
    }

    int32_t ret = SFJ_ERROR;
    if (curve_id == (uint32_t)SFJ_K1_ECDSA) {
        uint64_t out_xy[8];
        uint64_t finite = sfj_k1_scalar_mul_base_ct_arm_in_dit(
            out_xy, k, sfj_k1_ct_comb_table);
        for (size_t i = 0U; i < 4U; ++i) {
            out_x[i] = out_xy[i];
            out_y[i] = out_xy[4U + i];
        }
        sfj_ct_bridge_scrub_u64(out_xy, 8U);
        ret = (finite == 1ULL) ? SFJ_OK : SFJ_INVALID;
    } else {
        sfj_p256_scalar_mul_base_ct_arm_in_dit(out_x, out_y, k);
        uint64_t nz = out_x[0] | out_x[1] | out_x[2] | out_x[3] |
                      out_y[0] | out_y[1] | out_y[2] | out_y[3];
        ret = (nz != 0ULL) ? SFJ_OK : SFJ_INVALID;
    }

    int dit_after = sfj_arm_dit_is_active();
    int verified_posture = (dit_before && dit_after) ? SFJ_DIT_ENFORCED
                                                     : SFJ_DIT_UNAVAILABLE;
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     verified_posture, __ATOMIC_RELEASE);
    if (!dit_after) {
        sfj_ct_bridge_scrub_u64(out_x, 4U);
        sfj_ct_bridge_scrub_u64(out_y, 4U);
        ret = SFJ_ERROR;
    }
    sfj_arm_dit_leave(saved_dit);
    return ret;
#else
    (void)curve_id;
    __atomic_store_n(&g_sfj_vault_last_dit_posture,
                     SFJ_DIT_NOT_RUN, __ATOMIC_RELEASE);
    sfj_ct_bridge_scrub_u64(out_x, 4U);
    sfj_ct_bridge_scrub_u64(out_y, 4U);
    return -1;
#endif
}

SFJ_CT_BRIDGE_LINKAGE int32_t sfj_sign_attempt_v1(
    struct sfj_vault_frame *frame,
    const struct sfj_attempt_v1 *in)
{
    if (frame == NULL || in == NULL) {
        return SFJ_ERROR;
    }
    if ((((uintptr_t)in) & 7U) != 0U || (((uintptr_t)frame) & 15U) != 0U) {
        return SFJ_ERROR;
    }
    if (in->abi != SFJ_ABI_V1) {
        return SFJ_ERROR;
    }
    if (in->suite != SFJ_K1_ECDSA && in->suite != SFJ_P256_ECDSA) {
        return SFJ_ERROR;
    }
    memset(frame->out_r_be, 0, 32U);
    memset(frame->out_s_be, 0, 32U);

    uint64_t z_le[4], r_le[4], s_le[4];
    sfj_ct_be32_to_le4(in->digest, z_le);
    int32_t rc = sfj_vault_sign_core_ct(
        in->suite, r_le, s_le, frame->d_le, frame->k_le, z_le);
    if (rc == SFJ_OK) {
        sfj_ct_le4_to_be32(r_le, frame->out_r_be);
        sfj_ct_le4_to_be32(s_le, frame->out_s_be);
    }
    sfj_ct_bridge_scrub_u64(z_le, 4U);
    sfj_ct_bridge_scrub_u64(r_le, 4U);
    sfj_ct_bridge_scrub_u64(s_le, 4U);
    return (rc < 0) ? SFJ_ERROR : rc;
}
