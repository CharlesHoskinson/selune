/*
 * Silverfire Jasmin Public Verify-Only Bridge (JASMIN-SF-020 / CAG-26)
 *
 * Strictly public translation unit: links ONLY public verification tables and
 * public verification/decompression kernels. NEVER references any secret, CT,
 * comb, vault, signing, or DIT symbols (verified via nm -a on selune_mcw).
 */

#ifndef SFJ_PUB_ONLY
#define SFJ_PUB_ONLY 1
#endif
#ifndef SFJ_SECP_PUB_ONLY
#define SFJ_SECP_PUB_ONLY 1
#endif
#ifndef SFJ_P256_PUB_ONLY
#define SFJ_P256_PUB_ONLY 1
#endif

#include <stdint.h>
#include <string.h>

#include "sf_jasmin_abi.h"
#include "sf_precomp_secp.h"
#include "sf_precomp_p256.h"

static inline uint64_t sfj_pub_load_be64(const uint8_t p[8])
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

static inline void sfj_pub_store_be64(uint8_t p[8], uint64_t v)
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

static inline void sfj_pub_be32_to_le4(const uint8_t in[32], uint64_t out[4])
{
    out[3] = sfj_pub_load_be64(in +  0U);
    out[2] = sfj_pub_load_be64(in +  8U);
    out[1] = sfj_pub_load_be64(in + 16U);
    out[0] = sfj_pub_load_be64(in + 24U);
}

static inline void sfj_pub_le4_to_be32(const uint64_t in[4], uint8_t out[32])
{
    sfj_pub_store_be64(out +  0U, in[3]);
    sfj_pub_store_be64(out +  8U, in[2]);
    sfj_pub_store_be64(out + 16U, in[1]);
    sfj_pub_store_be64(out + 24U, in[0]);
}

SFJ_HIDDEN int32_t sfj_pub_backend_ready(void)
{
#if defined(__x86_64__)
    return sfj_cpu_has_adx_bmi2() ? 1 : 0;
#elif defined(__aarch64__)
    return 1;
#else
    return 0;
#endif
}

SFJ_HIDDEN int32_t sfj_verify_v1(const struct sfj_verify_v1 *in)
{
    if (in == NULL) {
        return SFJ_ERROR;
    }
    if ((((uintptr_t)in) & 7U) != 0U) {
        return SFJ_ERROR;
    }
    if (in->abi != SFJ_ABI_V1) {
        return SFJ_ERROR;
    }

#if defined(__x86_64__)
    if (!sfj_cpu_has_adx_bmi2()) {
        return SFJ_ERROR;
    }
    if (in->suite == SFJ_K1_ECDSA) {
        uint64_t z[4], r[4], s[4], qxy[8];
        sfj_pub_be32_to_le4(in->digest_or_challenge, z);
        sfj_pub_be32_to_le4(in->sig_rs_be, r);
        sfj_pub_be32_to_le4(in->sig_rs_be + 32U, s);
        sfj_pub_be32_to_le4(in->public_xy_be, qxy);
        sfj_pub_be32_to_le4(in->public_xy_be + 32U, qxy + 4U);
        return (int32_t)sfj_k1_verify_ecdsa_x86(z, r, s, qxy, sfj_k1_pub_g_table);
    }
    if (in->suite == SFJ_K1_BIP340) {
        uint64_t e[4], rx[4], s[4], pxy[8];
        sfj_pub_be32_to_le4(in->digest_or_challenge, e);
        sfj_pub_be32_to_le4(in->sig_rs_be, rx);
        sfj_pub_be32_to_le4(in->sig_rs_be + 32U, s);
        sfj_pub_be32_to_le4(in->public_xy_be, pxy);
        sfj_pub_be32_to_le4(in->public_xy_be + 32U, pxy + 4U);
        return (int32_t)sfj_k1_verify_bip340_x86(e, rx, s, pxy, sfj_k1_pub_g_table);
    }
    if (in->suite == SFJ_P256_ECDSA) {
        return sfj_p256_verify_x86(in, sfj_p256_precomp_pub_table);
    }
    return SFJ_ERROR;
#elif defined(__aarch64__)
    if (in->suite == SFJ_K1_ECDSA) {
        uint64_t z[4], r[4], s[4], qxy[8];
        sfj_pub_be32_to_le4(in->digest_or_challenge, z);
        sfj_pub_be32_to_le4(in->sig_rs_be, r);
        sfj_pub_be32_to_le4(in->sig_rs_be + 32U, s);
        sfj_pub_be32_to_le4(in->public_xy_be, qxy);
        sfj_pub_be32_to_le4(in->public_xy_be + 32U, qxy + 4U);
        return (int32_t)sfj_k1_verify_ecdsa_arm(z, r, s, qxy, sfj_k1_pub_g_table);
    }
    if (in->suite == SFJ_K1_BIP340) {
        uint64_t e[4], rx[4], s[4], pxy[8];
        sfj_pub_be32_to_le4(in->digest_or_challenge, e);
        sfj_pub_be32_to_le4(in->sig_rs_be, rx);
        sfj_pub_be32_to_le4(in->sig_rs_be + 32U, s);
        sfj_pub_be32_to_le4(in->public_xy_be, pxy);
        sfj_pub_be32_to_le4(in->public_xy_be + 32U, pxy + 4U);
        return (int32_t)sfj_k1_verify_bip340_arm(e, rx, s, pxy, sfj_k1_pub_g_table);
    }
    if (in->suite == SFJ_P256_ECDSA) {
        return sfj_p256_verify_arm(in);
    }
    return SFJ_ERROR;
#else
    return SFJ_ERROR;
#endif
}

SFJ_HIDDEN int32_t sfj_decompress_v1(uint32_t suite,
                                     uint8_t out_xy_be[64],
                                     const uint8_t comp33[33])
{
    if (out_xy_be == NULL || comp33 == NULL) {
        return SFJ_ERROR;
    }
    if (!sfj_pub_backend_ready()) {
        return -1;
    }

#if defined(__x86_64__)
    if (suite == SFJ_K1_ECDSA) {
        uint8_t tag = comp33[0];
        if (tag != 0x02U && tag != 0x03U) {
            memset(out_xy_be, 0, 64U);
            return SFJ_INVALID;
        }
        uint64_t x[4], out_xy[8];
        sfj_pub_be32_to_le4(comp33 + 1U, x);
        uint64_t rc = sfj_k1_pub_decompress_x86(out_xy, x, (uint64_t)(tag & 1U));
        if (rc != (uint64_t)SFJ_OK) {
            memset(out_xy_be, 0, 64U);
            return SFJ_INVALID;
        }
        sfj_pub_le4_to_be32(out_xy, out_xy_be);
        sfj_pub_le4_to_be32(out_xy + 4U, out_xy_be + 32U);
        return SFJ_OK;
    }
    if (suite == SFJ_P256_ECDSA) {
        return sfj_p256_pub_decompress_x86(out_xy_be, comp33);
    }
    return SFJ_ERROR;
#elif defined(__aarch64__)
    if (suite == SFJ_K1_ECDSA) {
        uint8_t tag = comp33[0];
        if (tag != 0x02U && tag != 0x03U) {
            memset(out_xy_be, 0, 64U);
            return SFJ_INVALID;
        }
        uint64_t x[4], out_xy[8];
        sfj_pub_be32_to_le4(comp33 + 1U, x);
        uint64_t rc = sfj_k1_pub_decompress_arm(out_xy, x, (uint64_t)(tag & 1U));
        if (rc != (uint64_t)SFJ_OK) {
            memset(out_xy_be, 0, 64U);
            return SFJ_INVALID;
        }
        sfj_pub_le4_to_be32(out_xy, out_xy_be);
        sfj_pub_le4_to_be32(out_xy + 4U, out_xy_be + 32U);
        return SFJ_OK;
    }
    if (suite == SFJ_P256_ECDSA) {
        return sfj_p256_pub_decompress_arm(out_xy_be, comp33);
    }
    return SFJ_ERROR;
#else
    (void)suite;
    return -1;
#endif
}

/*
 * Fast zero-allocation limb-level public entrypoints for MoonBit native callers.
 * Returns:
 *   0  -> SFJ_OK (valid)
 *   1  -> SFJ_INVALID (invalid math / off-curve / out-of-range)
 *  -1  -> backend unavailable on this CPU (caller falls back cleanly to portable R2)
 */
SFJ_HIDDEN int32_t sfj_k1_pub_verify_ecdsa_limbs(
    const uint64_t z[4],
    const uint64_t r[4],
    const uint64_t s[4],
    const uint64_t qxy[8])
{
    if (!sfj_pub_backend_ready()) {
        return -1;
    }
#if defined(__x86_64__)
    return (int32_t)sfj_k1_verify_ecdsa_x86(z, r, s, qxy, sfj_k1_pub_g_table);
#elif defined(__aarch64__)
    return (int32_t)sfj_k1_verify_ecdsa_arm(z, r, s, qxy, sfj_k1_pub_g_table);
#else
    (void)z; (void)r; (void)s; (void)qxy;
    return -1;
#endif
}

SFJ_HIDDEN int32_t sfj_k1_pub_verify_bip340_limbs(
    const uint64_t e[4],
    const uint64_t rx[4],
    const uint64_t s[4],
    const uint64_t pxy[8])
{
    if (!sfj_pub_backend_ready()) {
        return -1;
    }
#if defined(__x86_64__)
    return (int32_t)sfj_k1_verify_bip340_x86(e, rx, s, pxy, sfj_k1_pub_g_table);
#elif defined(__aarch64__)
    return (int32_t)sfj_k1_verify_bip340_arm(e, rx, s, pxy, sfj_k1_pub_g_table);
#else
    (void)e; (void)rx; (void)s; (void)pxy;
    return -1;
#endif
}

SFJ_HIDDEN int32_t sfj_k1_pub_decompress_limbs(
    uint64_t out_y[4],
    const uint64_t x[4],
    uint64_t y_odd)
{
    if (!sfj_pub_backend_ready()) {
        return -1;
    }
#if defined(__x86_64__) || defined(__aarch64__)
    uint64_t out_xy[8];
#if defined(__x86_64__)
    uint64_t rc = sfj_k1_pub_decompress_x86(out_xy, x, y_odd & 1ULL);
#else
    uint64_t rc = sfj_k1_pub_decompress_arm(out_xy, x, y_odd & 1ULL);
#endif
    if (rc != (uint64_t)SFJ_OK) {
        out_y[0] = 0ULL; out_y[1] = 0ULL; out_y[2] = 0ULL; out_y[3] = 0ULL;
        return SFJ_INVALID;
    }
    out_y[0] = out_xy[4];
    out_y[1] = out_xy[5];
    out_y[2] = out_xy[6];
    out_y[3] = out_xy[7];
    return SFJ_OK;
#else
    (void)out_y; (void)x; (void)y_odd;
    return -1;
#endif
}

SFJ_HIDDEN int32_t sfj_p256_pub_verify_ecdsa_limbs(
    const uint64_t z[4],
    const uint64_t r[4],
    const uint64_t s[4],
    const uint64_t qxy[8])
{
    if (!sfj_pub_backend_ready()) {
        return -1;
    }
    _Alignas(16) struct sfj_verify_v1 req;
    req.abi = SFJ_ABI_V1;
    req.suite = SFJ_P256_ECDSA;
    sfj_pub_le4_to_be32(z, req.digest_or_challenge);
    sfj_pub_le4_to_be32(qxy, req.public_xy_be);
    sfj_pub_le4_to_be32(qxy + 4U, req.public_xy_be + 32U);
    sfj_pub_le4_to_be32(r, req.sig_rs_be);
    sfj_pub_le4_to_be32(s, req.sig_rs_be + 32U);
    return sfj_verify_v1(&req);
}

SFJ_HIDDEN int32_t sfj_p256_pub_decompress_limbs(
    uint64_t out_y[4],
    const uint64_t x[4],
    uint64_t y_odd)
{
    if (!sfj_pub_backend_ready()) {
        return -1;
    }
    uint8_t comp33[33];
    uint8_t out_xy_be[64];
    comp33[0] = (uint8_t)((y_odd & 1ULL) ? 0x03U : 0x02U);
    sfj_pub_le4_to_be32(x, comp33 + 1U);
    int32_t rc = sfj_decompress_v1(SFJ_P256_ECDSA, out_xy_be, comp33);
    if (rc != SFJ_OK) {
        out_y[0] = 0ULL; out_y[1] = 0ULL; out_y[2] = 0ULL; out_y[3] = 0ULL;
        return rc;
    }
    sfj_pub_be32_to_le4(out_xy_be + 32U, out_y);
    return SFJ_OK;
}
