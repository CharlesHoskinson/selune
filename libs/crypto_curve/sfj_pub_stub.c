/*
 * Native-only public verification & decompression C-FFI stub for
 * hoskinson/agentic_crypto_curve (JASMIN-SF-020 / CAG-26).
 *
 * Strictly public: links ONLY sf_jasmin_pub_bridge.c and public verify kernels.
 * ZERO signing, secret, comb, vault, or DIT symbols.
 */

#include <moonbit.h>
#include <stdint.h>

#define SFJ_PUB_ONLY 1
#define SFJ_SECP_PUB_ONLY 1
#define SFJ_P256_PUB_ONLY 1

#include "sfj_pub_deps/sf_jasmin_pub_bridge_c.h"
#include "sfj_pub_deps/sf_schnorr_batch_pub_c.h"

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_pub_backend_ready(void)
{
    return sfj_pub_backend_ready();
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_k1_pub_decompress(
    uint64_t x0, uint64_t x1, uint64_t x2, uint64_t x3,
    int32_t y_odd,
    uint64_t *out_y4)
{
    if (out_y4 == NULL) {
        return SFJ_ERROR;
    }
    const uint64_t x[4] = { x0, x1, x2, x3 };
    return sfj_k1_pub_decompress_limbs(out_y4, x, (uint64_t)(y_odd != 0 ? 1ULL : 0ULL));
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_p256_pub_decompress(
    uint64_t x0, uint64_t x1, uint64_t x2, uint64_t x3,
    int32_t y_odd,
    uint64_t *out_y4)
{
    if (out_y4 == NULL) {
        return SFJ_ERROR;
    }
    const uint64_t x[4] = { x0, x1, x2, x3 };
    return sfj_p256_pub_decompress_limbs(out_y4, x, (uint64_t)(y_odd != 0 ? 1ULL : 0ULL));
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_k1_verify_ecdsa(
    uint64_t z0, uint64_t z1, uint64_t z2, uint64_t z3,
    uint64_t r0, uint64_t r1, uint64_t r2, uint64_t r3,
    uint64_t s0, uint64_t s1, uint64_t s2, uint64_t s3,
    uint64_t qx0, uint64_t qx1, uint64_t qx2, uint64_t qx3,
    uint64_t qy0, uint64_t qy1, uint64_t qy2, uint64_t qy3)
{
    const uint64_t z[4] = { z0, z1, z2, z3 };
    const uint64_t r[4] = { r0, r1, r2, r3 };
    const uint64_t s[4] = { s0, s1, s2, s3 };
    const uint64_t qxy[8] = { qx0, qx1, qx2, qx3, qy0, qy1, qy2, qy3 };
    return sfj_k1_pub_verify_ecdsa_limbs(z, r, s, qxy);
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_k1_verify_bip340(
    uint64_t e0, uint64_t e1, uint64_t e2, uint64_t e3,
    uint64_t rx0, uint64_t rx1, uint64_t rx2, uint64_t rx3,
    uint64_t s0, uint64_t s1, uint64_t s2, uint64_t s3,
    uint64_t px0, uint64_t px1, uint64_t px2, uint64_t px3,
    uint64_t py0, uint64_t py1, uint64_t py2, uint64_t py3)
{
    const uint64_t e[4] = { e0, e1, e2, e3 };
    const uint64_t rx[4] = { rx0, rx1, rx2, rx3 };
    const uint64_t s[4] = { s0, s1, s2, s3 };
    const uint64_t pxy[8] = { px0, px1, px2, px3, py0, py1, py2, py3 };
    return sfj_k1_pub_verify_bip340_limbs(e, rx, s, pxy);
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_p256_verify_ecdsa(
    uint64_t z0, uint64_t z1, uint64_t z2, uint64_t z3,
    uint64_t r0, uint64_t r1, uint64_t r2, uint64_t r3,
    uint64_t s0, uint64_t s1, uint64_t s2, uint64_t s3,
    uint64_t qx0, uint64_t qx1, uint64_t qx2, uint64_t qx3,
    uint64_t qy0, uint64_t qy1, uint64_t qy2, uint64_t qy3)
{
    const uint64_t z[4] = { z0, z1, z2, z3 };
    const uint64_t r[4] = { r0, r1, r2, r3 };
    const uint64_t s[4] = { s0, s1, s2, s3 };
    const uint64_t qxy[8] = { qx0, qx1, qx2, qx3, qy0, qy1, qy2, qy3 };
    return sfj_p256_pub_verify_ecdsa_limbs(z, r, s, qxy);
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_pub_verify_ecdsa_k1_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    int32_t profile,
    uint8_t *out_status)
{
    if (chunk_buf == NULL || out_status == NULL || chunk_len < 0 ||
        item_count < 0 || profile <= 0) {
        return SFJ_ERROR;
    }
    return sfj_pub_verify_ecdsa_k1_chunk(
        chunk_buf, chunk_len, item_count, (uint32_t)profile, out_status);
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_pub_verify_ecdsa_p256_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    uint8_t *out_status)
{
    if (chunk_buf == NULL || out_status == NULL || chunk_len < 0 ||
        item_count < 0) {
        return SFJ_ERROR;
    }
    return sfj_pub_verify_ecdsa_p256_chunk(
        chunk_buf, chunk_len, item_count, out_status);
}

MOONBIT_FFI_EXPORT
int32_t sfj_mbt_pub_verify_bip340_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    int32_t flags,
    uint8_t *out_status)
{
    if (chunk_buf == NULL || out_status == NULL || chunk_len < 0 ||
        item_count < 0 || flags < 0) {
        return SFJ_ERROR;
    }
    return sfj_pub_verify_bip340_chunk(
        chunk_buf, chunk_len, item_count, (uint32_t)flags, out_status);
}
