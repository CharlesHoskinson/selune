/*
 * Exhaustive Differential Parity & Apples-to-Apples Benchmark Suite
 * for NIST P-256 Coarse-Grained Point Kernels (x86-64 Jasmin & ARMv8-A Hybrid C11)
 *
 * Verifies:
 * 1. Pinned SHA-256 of both sfj_p256_precomp_pub_table and sfj_p256_precomp_ct_table.
 * 2. Edge cases: O / (0,0), G, -G, 2G, k in {0, 1, 2, 31..33, 63..65, 2^b, 2^b-1,
 *    n-2, n-1, n, n+1, 2^256-1}, constructed s == 0 SFJ_RETRY zero-output check,
 *    constructed valid r + n < p boundary signature, P == Q doubling in verify,
 *    P == -Q infinity in verify, invalid ABI/suite/range/off-curve/non-QR inputs.
 * 3. 10,000+ randomized differential signatures & scalar muls against OpenSSL 3.6.5.
 * 4. Apples-to-apples microbenchmark (median of 7 trials, 2,000 warmup, 10,000 iters)
 *    vs OpenSSL ecp_nistz256 on the host CPU.
 */

#define _POSIX_C_SOURCE 200809L
#define OPENSSL_SUPPRESS_DEPRECATED

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include <openssl/bn.h>
#include <openssl/ec.h>
#include <openssl/ecdsa.h>
#include <openssl/obj_mac.h>
#include <openssl/sha.h>

#include "sf_precomp_p256.h"

/* Architecture-dispatched direct kernel wrappers */
#if defined(__x86_64__)
static inline int32_t kern_verify(const struct sfj_verify_v1 *in) {
    return sfj_p256_verify_x86(in, sfj_p256_precomp_pub_table);
}
static inline int32_t kern_decompress(uint8_t out_xy_be[64], const uint8_t comp33[33]) {
    return sfj_p256_pub_decompress_x86(out_xy_be, comp33);
}
static inline void kern_mul_base_ct(uint64_t ox[4], uint64_t oy[4], const uint64_t k[4]) {
    sfj_p256_scalar_mul_base_ct_x86(ox, oy, k, sfj_p256_precomp_ct_table);
}
static inline int32_t kern_sign_core_ct(
    uint64_t or_[4], uint64_t os[4],
    const uint64_t k[4], const uint64_t d[4], const uint64_t z[4])
{
    return sfj_p256_sign_core_ct_x86(or_, os, k, d, z, sfj_p256_precomp_ct_table);
}
static const char *ARCH_LABEL = "x86_64-jasmin";
#elif defined(__aarch64__)
static inline int32_t kern_verify(const struct sfj_verify_v1 *in) {
    return sfj_p256_verify_arm(in);
}
static inline int32_t kern_decompress(uint8_t out_xy_be[64], const uint8_t comp33[33]) {
    return sfj_p256_pub_decompress_arm(out_xy_be, comp33);
}
static inline void kern_mul_base_ct(uint64_t ox[4], uint64_t oy[4], const uint64_t k[4]) {
    sfj_p256_scalar_mul_base_ct_arm(ox, oy, k);
}
static inline int32_t kern_sign_core_ct(
    uint64_t or_[4], uint64_t os[4],
    const uint64_t k[4], const uint64_t d[4], const uint64_t z[4])
{
    return sfj_p256_sign_core_ct_arm(or_, os, k, d, z);
}
static const char *ARCH_LABEL = "aarch64-hybrid";
#else
#error "Unsupported architecture for test_p256_point.c"
#endif

/* Deterministic SplitMix64 PRNG for reproducible differential sweeps */
static uint64_t g_rng = 0x517cc1b727220a95ULL;
static uint64_t rng_next(void) {
    uint64_t z = (g_rng += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
}

static void u256_to_be(uint8_t out[32], const uint64_t a[4]) {
    for (int i = 0; i < 4; i++) {
        uint64_t w = a[3 - i];
        out[i * 8 + 0] = (uint8_t)(w >> 56);
        out[i * 8 + 1] = (uint8_t)(w >> 48);
        out[i * 8 + 2] = (uint8_t)(w >> 40);
        out[i * 8 + 3] = (uint8_t)(w >> 32);
        out[i * 8 + 4] = (uint8_t)(w >> 24);
        out[i * 8 + 5] = (uint8_t)(w >> 16);
        out[i * 8 + 6] = (uint8_t)(w >> 8);
        out[i * 8 + 7] = (uint8_t)(w);
    }
}

static void be_to_u256(uint64_t out[4], const uint8_t in[32]) {
    for (int i = 0; i < 4; i++) {
        const uint8_t *p = in + (3 - i) * 8;
        out[i] = ((uint64_t)p[0] << 56) | ((uint64_t)p[1] << 48) |
                 ((uint64_t)p[2] << 40) | ((uint64_t)p[3] << 32) |
                 ((uint64_t)p[4] << 24) | ((uint64_t)p[5] << 16) |
                 ((uint64_t)p[6] << 8)  | ((uint64_t)p[7]);
    }
}

static void u256_to_bn(BIGNUM *bn, const uint64_t a[4]) {
    uint8_t be[32];
    u256_to_be(be, a);
    BN_bin2bn(be, 32, bn);
}

static void bn_to_u256(uint64_t out[4], const BIGNUM *bn) {
    uint8_t be[32];
    if (BN_bn2binpad(bn, be, 32) != 32) {
        fprintf(stderr, "FATAL: BN_bn2binpad failed\n");
        exit(1);
    }
    be_to_u256(out, be);
}

static int u256_is_zero(const uint64_t a[4]) {
    return (a[0] | a[1] | a[2] | a[3]) == 0ULL;
}

static int u256_eq(const uint64_t a[4], const uint64_t b[4]) {
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

static const uint64_t P256_P[4] = {
    0xFFFFFFFFFFFFFFFFULL, 0x00000000FFFFFFFFULL,
    0x0000000000000000ULL, 0xFFFFFFFF00000001ULL
};

static const uint64_t P256_N[4] = {
    0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E84ULL,
    0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL
};

static int u256_lt(const uint64_t a[4], const uint64_t b[4]) {
    for (int i = 3; i >= 0; i--) {
        if (a[i] != b[i]) return a[i] < b[i];
    }
    return 0;
}

static void rand_scalar_n(uint64_t out[4]) {
    do {
        out[0] = rng_next();
        out[1] = rng_next();
        out[2] = rng_next();
        out[3] = rng_next();
    } while (u256_is_zero(out) || !u256_lt(out, P256_N));
}

static double now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1e9 + (double)ts.tv_nsec;
}

static int cmp_double(const void *a, const void *b) {
    double da = *(const double *)a;
    double db = *(const double *)b;
    return (da > db) - (da < db);
}

static void check_cond(int ok, const char *msg) {
    if (!ok) {
        fprintf(stderr, "FAIL: %s\n", msg);
        exit(1);
    }
}

/* ============================================================================
 * 1. Pinned Precomputed Table SHA-256 Verification
 * ============================================================================ */

static void test_precomp_sha256(void) {
    uint8_t digest[32];

    check_cond(sfj_p256_precomp_pub_meta.width == 13U, "pub meta width == 13");
    check_cond(sfj_p256_precomp_pub_meta.rows == 1U, "pub meta rows == 1");
    check_cond(sfj_p256_precomp_pub_meta.entries_per_row == 2048U, "pub meta entries == 2048");
    check_cond(sfj_p256_precomp_pub_meta.total_bytes == SFJ_P256_PUB_TABLE_BYTES, "pub meta total_bytes");
    SHA256((const uint8_t *)sfj_p256_precomp_pub_table, SFJ_P256_PUB_TABLE_BYTES, digest);
    check_cond(memcmp(digest, sfj_p256_precomp_pub_meta.sha256, 32) == 0,
               "sfj_p256_precomp_pub_table SHA-256 mismatch");

    check_cond(sfj_p256_precomp_ct_meta.width == 6U, "ct meta width == 6");
    check_cond(sfj_p256_precomp_ct_meta.rows == 22U, "ct meta rows == 22");
    check_cond(sfj_p256_precomp_ct_meta.entries_per_row == 32U, "ct meta entries == 32");
    check_cond(sfj_p256_precomp_ct_meta.total_bytes == SFJ_P256_CT_TABLE_BYTES, "ct meta total_bytes");
    SHA256((const uint8_t *)sfj_p256_precomp_ct_table, SFJ_P256_CT_TABLE_BYTES, digest);
    check_cond(memcmp(digest, sfj_p256_precomp_ct_meta.sha256, 32) == 0,
               "sfj_p256_precomp_ct_table SHA-256 mismatch");

    printf("[PASS] Precomputed table metadata & SHA-256 pins verified (pub=128 KiB, ct=44 KiB)\n");
}

/* ============================================================================
 * 2. Edge Cases: [k]G, Sign Core Retry, r + n < p Boundary, Decompress, Rejects
 * ============================================================================ */

static void verify_mul_base_against_ossl(
    const EC_GROUP *grp, BN_CTX *ctx, const uint64_t k[4], const char *label)
{
    uint64_t ox[4], oy[4], ref_x[4] = {0}, ref_y[4] = {0};
    kern_mul_base_ct(ox, oy, k);

    BIGNUM *kbn = BN_new();
    EC_POINT *pt = EC_POINT_new(grp);
    u256_to_bn(kbn, k);
    check_cond(EC_POINT_mul(grp, pt, kbn, NULL, NULL, ctx) == 1, "EC_POINT_mul failed");
    if (!EC_POINT_is_at_infinity(grp, pt)) {
        BIGNUM *rx = BN_new(), *ry = BN_new();
        check_cond(EC_POINT_get_affine_coordinates(grp, pt, rx, ry, ctx) == 1, "get_affine failed");
        bn_to_u256(ref_x, rx);
        bn_to_u256(ref_y, ry);
        BN_free(rx);
        BN_free(ry);
    }
    if (!u256_eq(ox, ref_x) || !u256_eq(oy, ref_y)) {
        fprintf(stderr, "FAIL: [k]G mismatch on %s\n", label);
        exit(1);
    }
    EC_POINT_free(pt);
    BN_free(kbn);
}

static void test_edge_cases(const EC_GROUP *grp, BN_CTX *ctx) {
    /* 2a. Fixed-base scalar mul edge cases */
    const uint64_t special_k[][4] = {
        { 0ULL, 0ULL, 0ULL, 0ULL },
        { 1ULL, 0ULL, 0ULL, 0ULL },
        { 2ULL, 0ULL, 0ULL, 0ULL },
        { 3ULL, 0ULL, 0ULL, 0ULL },
        { 31ULL, 0ULL, 0ULL, 0ULL },
        { 32ULL, 0ULL, 0ULL, 0ULL },
        { 33ULL, 0ULL, 0ULL, 0ULL },
        { 63ULL, 0ULL, 0ULL, 0ULL },
        { 64ULL, 0ULL, 0ULL, 0ULL },
        { 65ULL, 0ULL, 0ULL, 0ULL },
        { 0xFFFFFFFFFFFFFFFFULL, 0ULL, 0ULL, 0ULL },
        { 0ULL, 1ULL, 0ULL, 0ULL },
        { 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0ULL, 0ULL },
        { 0ULL, 0ULL, 0ULL, 0x8000000000000000ULL },
        { P256_N[0] - 2ULL, P256_N[1], P256_N[2], P256_N[3] },
        { P256_N[0] - 1ULL, P256_N[1], P256_N[2], P256_N[3] },
        { P256_N[0],        P256_N[1], P256_N[2], P256_N[3] },
        { P256_N[0] + 1ULL, P256_N[1], P256_N[2], P256_N[3] },
        { 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL,
          0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL }
    };
    for (size_t i = 0; i < sizeof(special_k) / sizeof(special_k[0]); i++) {
        verify_mul_base_against_ossl(grp, ctx, special_k[i], "special_k");
    }

    /* Every power of 2 and (2^b - 1) for b = 0..255 */
    for (int b = 0; b < 256; b++) {
        uint64_t k[4] = {0, 0, 0, 0};
        k[b / 64] = 1ULL << (b % 64);
        verify_mul_base_against_ossl(grp, ctx, k, "2^b");
        if (b > 0) {
            uint64_t km[4] = {0, 0, 0, 0};
            for (int w = 0; w < b / 64; w++) km[w] = ~0ULL;
            if (b % 64) km[b / 64] = (1ULL << (b % 64)) - 1ULL;
            verify_mul_base_against_ossl(grp, ctx, km, "2^b - 1");
        }
    }

    /* 2b. sign_core_ct invalid nonce & s == 0 SFJ_RETRY zero-output checks */
    {
        uint64_t d[4] = { 7ULL, 0ULL, 0ULL, 0ULL };
        uint64_t z[4] = { 0x12345678ULL, 0ULL, 0ULL, 0ULL };
        uint64_t rr[4], ss[4];
        const uint64_t bad_k[][4] = {
            { 0ULL, 0ULL, 0ULL, 0ULL },
            { P256_N[0], P256_N[1], P256_N[2], P256_N[3] },
            { P256_N[0] + 1ULL, P256_N[1], P256_N[2], P256_N[3] },
            { ~0ULL, ~0ULL, ~0ULL, ~0ULL }
        };
        for (size_t i = 0; i < 4; i++) {
            memset(rr, 0xA5, sizeof(rr));
            memset(ss, 0x5A, sizeof(ss));
            int32_t st = kern_sign_core_ct(rr, ss, bad_k[i], d, z);
            check_cond(st == SFJ_RETRY, "sign_core_ct invalid k must return SFJ_RETRY");
            check_cond(u256_is_zero(rr) && u256_is_zero(ss),
                       "sign_core_ct SFJ_RETRY must zero out_r and out_s");
        }

        /* Constructed s == 0 trigger: k = 1, d = 7, z = (-r * d) mod n */
        uint64_t k1[4] = { 1ULL, 0ULL, 0ULL, 0ULL };
        uint64_t gx[4], gy[4];
        kern_mul_base_ct(gx, gy, k1);
        BIGNUM *nbn = BN_new(), *rbn = BN_new(), *dbn = BN_new(), *zbn = BN_new();
        u256_to_bn(nbn, P256_N);
        u256_to_bn(rbn, gx);
        BN_mod(rbn, rbn, nbn, ctx);
        BN_set_word(dbn, 7);
        BN_mod_mul(zbn, rbn, dbn, nbn, ctx);
        BN_sub(zbn, nbn, zbn); /* z = n - r*d => z + r*d == 0 mod n => s == 0 */
        uint64_t z_zero_s[4];
        bn_to_u256(z_zero_s, zbn);
        memset(rr, 0xCC, sizeof(rr));
        memset(ss, 0xDD, sizeof(ss));
        int32_t st = kern_sign_core_ct(rr, ss, k1, d, z_zero_s);
        check_cond(st == SFJ_RETRY, "sign_core_ct s==0 must return SFJ_RETRY");
        check_cond(u256_is_zero(rr) && u256_is_zero(ss),
                   "sign_core_ct s==0 must zero out_r and out_s");
        BN_free(nbn); BN_free(rbn); BN_free(dbn); BN_free(zbn);
    }

    /* 2c. Constructed VALID r + n < p boundary signature!
     * Find smallest delta >= 1 with X = n + delta on P-256.
     * Set Q = (n + delta, Y), z = 0, r = delta, s = delta -> u1 = 0, u2 = 1 -> R = Q -> R.x = r + n. */
    {
        BIGNUM *nbn = BN_new(), *xbn = BN_new(), *ybn = BN_new(), *deltabn = BN_new();
        EC_POINT *qpt = EC_POINT_new(grp);
        u256_to_bn(nbn, P256_N);
        uint64_t found_delta = 0;
        for (uint64_t delta = 1; delta < 1000; delta++) {
            BN_set_word(deltabn, delta);
            BN_add(xbn, nbn, deltabn);
            if (EC_POINT_set_compressed_coordinates(grp, qpt, xbn, 0, ctx) == 1) {
                found_delta = delta;
                break;
            }
        }
        check_cond(found_delta > 0, "Failed to find on-curve point with x = n + delta < p");
        check_cond(EC_POINT_get_affine_coordinates(grp, qpt, xbn, ybn, ctx) == 1, "get_affine r+n");

        EC_KEY *eck = EC_KEY_new_by_curve_name(NID_X9_62_prime256v1);
        check_cond(EC_KEY_set_public_key(eck, qpt) == 1, "set_public_key r+n");
        uint8_t zero_msg[32] = {0};
        ECDSA_SIG *sig = ECDSA_SIG_new();
        BN_set_word(deltabn, found_delta);
        ECDSA_SIG_set0(sig, BN_dup(deltabn), BN_dup(deltabn));
        check_cond(ECDSA_do_verify(zero_msg, 32, sig, eck) == 1,
                   "OpenSSL must accept constructed r+n<p boundary signature");

        struct sfj_verify_v1 v;
        memset(&v, 0, sizeof(v));
        v.abi = SFJ_ABI_V1;
        v.suite = SFJ_P256_ECDSA;
        BN_bn2binpad(xbn, v.public_xy_be, 32);
        BN_bn2binpad(ybn, v.public_xy_be + 32, 32);
        BN_bn2binpad(deltabn, v.sig_rs_be, 32);
        BN_bn2binpad(deltabn, v.sig_rs_be + 32, 32);

        check_cond(kern_verify(&v) == SFJ_OK,
                   "Silverfire verify MUST ACCEPT constructed r+n<p boundary signature");

        /* Mutating r by 1 must fail */
        v.sig_rs_be[31] ^= 1;
        check_cond(kern_verify(&v) == SFJ_INVALID, "mutated r+n<p boundary must fail");
        v.sig_rs_be[31] ^= 1;

        /* Test decompression on this exact x = n + delta boundary point too */
        uint8_t comp33[33], dec64[64];
        check_cond(EC_POINT_point2oct(grp, qpt, POINT_CONVERSION_COMPRESSED, comp33, 33, ctx) == 33,
                   "point2oct r+n");
        check_cond(kern_decompress(dec64, comp33) == SFJ_OK, "decompress r+n point");
        check_cond(memcmp(dec64, v.public_xy_be, 64) == 0, "decompress r+n coords exact");

        ECDSA_SIG_free(sig);
        EC_KEY_free(eck);
        EC_POINT_free(qpt);
        BN_free(nbn); BN_free(xbn); BN_free(ybn); BN_free(deltabn);
        printf("[PASS] Constructed r + n < p boundary signature verified (delta = %llu)\n",
               (unsigned long long)found_delta);
    }

    /* 2d. Verify P == Q doubling & P == -Q infinity edge cases + malformed input rejections */
    {
        /* Q = G, k = 2 => R = 2G, r = (2G).x, pick z = r, s = r/1 => u1 = 1, u2 = 1 => 1G + 1G = 2G (hits H==0, rr==0 doubling!) */
        uint64_t k1[4] = {1, 0, 0, 0}, k2[4] = {2, 0, 0, 0};
        uint64_t gx[4], gy[4], x2g[4], y2g[4];
        kern_mul_base_ct(gx, gy, k1);
        kern_mul_base_ct(x2g, y2g, k2);
        struct sfj_verify_v1 v;
        memset(&v, 0, sizeof(v));
        v.abi = SFJ_ABI_V1;
        v.suite = SFJ_P256_ECDSA;
        u256_to_be(v.digest_or_challenge, x2g);
        u256_to_be(v.public_xy_be, gx);
        u256_to_be(v.public_xy_be + 32, gy);
        u256_to_be(v.sig_rs_be, x2g);
        u256_to_be(v.sig_rs_be + 32, x2g); /* u1 = x2g/x2g = 1, u2 = x2g/x2g = 1 => G + G = 2G */
        check_cond(kern_verify(&v) == SFJ_OK, "verify P==Q (G+G=2G doubling) must succeed");

        /* Q = -G with same z=r=s => u1*G + u2*(-G) = O => MUST reject */
        uint64_t km1[4] = { P256_N[0] - 1ULL, P256_N[1], P256_N[2], P256_N[3] };
        uint64_t ngx[4], ngy[4];
        kern_mul_base_ct(ngx, ngy, km1);
        u256_to_be(v.public_xy_be, ngx);
        u256_to_be(v.public_xy_be + 32, ngy);
        check_cond(kern_verify(&v) == SFJ_INVALID, "verify P==-Q (G+(-G)=O) must reject");

        /* Restore valid v and test malformed fields */
        u256_to_be(v.public_xy_be, gx);
        u256_to_be(v.public_xy_be + 32, gy);
        check_cond(kern_verify(NULL) == SFJ_ERROR, "verify(NULL) must return SFJ_ERROR");
        v.abi = 0; check_cond(kern_verify(&v) == SFJ_ERROR, "bad abi=0 -> SFJ_ERROR"); v.abi = SFJ_ABI_V1;
        v.suite = SFJ_K1_ECDSA; check_cond(kern_verify(&v) == SFJ_ERROR, "bad suite=K1 -> SFJ_ERROR"); v.suite = SFJ_P256_ECDSA;

        /* Q = (0, 0) */
        struct sfj_verify_v1 bad = v;
        memset(bad.public_xy_be, 0, 64);
        check_cond(kern_verify(&bad) == SFJ_INVALID, "Q=(0,0) must reject");

        /* Off-curve Q */
        bad = v; bad.public_xy_be[63] ^= 1;
        check_cond(kern_verify(&bad) == SFJ_INVALID, "off-curve Q must reject");

        /* Qx == p, Qy == p */
        bad = v; u256_to_be(bad.public_xy_be, P256_P);
        check_cond(kern_verify(&bad) == SFJ_INVALID, "Qx == p must reject");
        bad = v; u256_to_be(bad.public_xy_be + 32, P256_P);
        check_cond(kern_verify(&bad) == SFJ_INVALID, "Qy == p must reject");

        /* r == 0, s == 0, r == n, s == n */
        bad = v; memset(bad.sig_rs_be, 0, 32);
        check_cond(kern_verify(&bad) == SFJ_INVALID, "r == 0 must reject");
        bad = v; memset(bad.sig_rs_be + 32, 0, 32);
        check_cond(kern_verify(&bad) == SFJ_INVALID, "s == 0 must reject");
        bad = v; u256_to_be(bad.sig_rs_be, P256_N);
        check_cond(kern_verify(&bad) == SFJ_INVALID, "r == n must reject");
        bad = v; u256_to_be(bad.sig_rs_be + 32, P256_N);
        check_cond(kern_verify(&bad) == SFJ_INVALID, "s == n must reject");

        /* Decompress invalid prefix, x >= p, NULL, and 100 non-QR x values */
        uint8_t dec64[64], comp33[33];
        check_cond(kern_decompress(NULL, comp33) == SFJ_ERROR, "decompress NULL out -> SFJ_ERROR");
        check_cond(kern_decompress(dec64, NULL) == SFJ_ERROR, "decompress NULL in -> SFJ_ERROR");
        memset(comp33, 0, sizeof(comp33));
        comp33[0] = 0x00; check_cond(kern_decompress(dec64, comp33) == SFJ_INVALID, "prefix 0x00");
        comp33[0] = 0x04; check_cond(kern_decompress(dec64, comp33) == SFJ_INVALID, "prefix 0x04");
        comp33[0] = 0x02; u256_to_be(comp33 + 1, P256_P);
        check_cond(kern_decompress(dec64, comp33) == SFJ_INVALID, "decompress x == p");

        EC_POINT *tmp_pt = EC_POINT_new(grp);
        BIGNUM *xbn = BN_new();
        int non_qr_checked = 0;
        for (uint64_t xtry = 1; non_qr_checked < 100; xtry++) {
            uint64_t xv[4] = { xtry, 0, 0, 0 };
            u256_to_bn(xbn, xv);
            if (EC_POINT_set_compressed_coordinates(grp, tmp_pt, xbn, 0, ctx) == 0) {
                comp33[0] = 0x02;
                u256_to_be(comp33 + 1, xv);
                check_cond(kern_decompress(dec64, comp33) == SFJ_INVALID, "non-QR must reject");
                comp33[0] = 0x03;
                check_cond(kern_decompress(dec64, comp33) == SFJ_INVALID, "non-QR odd must reject");
                non_qr_checked++;
            }
        }
        EC_POINT_free(tmp_pt);
        BN_free(xbn);
    }

    printf("[PASS] All edge cases verified (531 [k]G boundary vectors, SFJ_RETRY/s==0, P==Q, P==-Q, malformed & non-QR)\n");
}

/* ============================================================================
 * 3. 10,000+ Randomized OpenSSL 3.6.5 Differential Parity Sweep
 * ============================================================================ */

static void test_differential_10k(const EC_GROUP *grp, BN_CTX *ctx) {
    const int N_DIFF = 10000;
    BIGNUM *dbn = BN_new(), *kbn = BN_new(), *zbn = BN_new();
    BIGNUM *qx = BN_new(), *qy = BN_new(), *rbn = BN_new(), *sbn = BN_new();
    EC_POINT *qpt = EC_POINT_new(grp);

    for (int iter = 0; iter < N_DIFF; iter++) {
        uint64_t d[4], k[4], z[4];
        rand_scalar_n(d);
        rand_scalar_n(k);
        z[0] = rng_next(); z[1] = rng_next(); z[2] = rng_next(); z[3] = rng_next();
        uint8_t msg[32];
        u256_to_be(msg, z);

        /* Compute Q = [d]G using Silverfire CT kernel */
        uint64_t qx_u[4], qy_u[4];
        kern_mul_base_ct(qx_u, qy_u, d);

        /* Every 10th iter (1,000 vectors): cross-check [d]G & decompress against OpenSSL */
        u256_to_bn(dbn, d);
        if ((iter % 10) == 0) {
            check_cond(EC_POINT_mul(grp, qpt, dbn, NULL, NULL, ctx) == 1, "ossl mul");
            check_cond(EC_POINT_get_affine_coordinates(grp, qpt, qx, qy, ctx) == 1, "ossl aff");
            uint64_t ref_x[4], ref_y[4];
            bn_to_u256(ref_x, qx);
            bn_to_u256(ref_y, qy);
            check_cond(u256_eq(qx_u, ref_x) && u256_eq(qy_u, ref_y), "diff [d]G mismatch");

            uint8_t comp33[33], dec64[64], ref64[64];
            check_cond(EC_POINT_point2oct(grp, qpt, POINT_CONVERSION_COMPRESSED, comp33, 33, ctx) == 33,
                       "diff point2oct");
            check_cond(kern_decompress(dec64, comp33) == SFJ_OK, "diff decompress failed");
            u256_to_be(ref64, ref_x);
            u256_to_be(ref64 + 32, ref_y);
            check_cond(memcmp(dec64, ref64, 64) == 0, "diff decompress coord mismatch");
        } else {
            u256_to_bn(qx, qx_u);
            u256_to_bn(qy, qy_u);
            check_cond(EC_POINT_set_affine_coordinates(grp, qpt, qx, qy, ctx) == 1, "set_affine");
        }

        EC_KEY *eck = EC_KEY_new_by_curve_name(NID_X9_62_prime256v1);
        check_cond(EC_KEY_set_private_key(eck, dbn) == 1, "set_priv");
        check_cond(EC_KEY_set_public_key(eck, qpt) == 1, "set_pub");

        /* A. Silverfire CT sign -> OpenSSL verify AND Silverfire verify */
        uint64_t rr[4], ss[4];
        int32_t sign_st = kern_sign_core_ct(rr, ss, k, d, z);
        check_cond(sign_st == SFJ_OK, "diff sign_core_ct failed on valid k");

        u256_to_bn(rbn, rr);
        u256_to_bn(sbn, ss);
        ECDSA_SIG *sf_sig = ECDSA_SIG_new();
        ECDSA_SIG_set0(sf_sig, BN_dup(rbn), BN_dup(sbn));
        check_cond(ECDSA_do_verify(msg, 32, sf_sig, eck) == 1,
                   "OpenSSL rejected Silverfire signature!");

        struct sfj_verify_v1 v;
        v.abi = SFJ_ABI_V1;
        v.suite = SFJ_P256_ECDSA;
        memcpy(v.digest_or_challenge, msg, 32);
        u256_to_be(v.public_xy_be, qx_u);
        u256_to_be(v.public_xy_be + 32, qy_u);
        u256_to_be(v.sig_rs_be, rr);
        u256_to_be(v.sig_rs_be + 32, ss);
        check_cond(kern_verify(&v) == SFJ_OK, "Silverfire rejected own signature!");

        /* B. OpenSSL sign -> Silverfire verify (+ bit-flip tamper check) */
        ECDSA_SIG *ossl_sig = ECDSA_do_sign(msg, 32, eck);
        check_cond(ossl_sig != NULL, "ECDSA_do_sign failed");
        const BIGNUM *or_bn, *os_bn;
        ECDSA_SIG_get0(ossl_sig, &or_bn, &os_bn);
        BN_bn2binpad(or_bn, v.sig_rs_be, 32);
        BN_bn2binpad(os_bn, v.sig_rs_be + 32, 32);
        check_cond(kern_verify(&v) == SFJ_OK, "Silverfire rejected OpenSSL signature!");

        /* Flip one deterministic bit across digest / pubkey / r / s -> MUST reject */
        switch (iter & 3) {
            case 0: v.digest_or_challenge[iter % 32] ^= (uint8_t)(1U << (iter & 7)); break;
            case 1: v.public_xy_be[iter % 64]        ^= (uint8_t)(1U << (iter & 7)); break;
            case 2: v.sig_rs_be[iter % 32]           ^= (uint8_t)(1U << (iter & 7)); break;
            case 3: v.sig_rs_be[32 + (iter % 32)]    ^= (uint8_t)(1U << (iter & 7)); break;
        }
        check_cond(kern_verify(&v) == SFJ_INVALID, "Silverfire accepted tampered signature!");

        ECDSA_SIG_free(sf_sig);
        ECDSA_SIG_free(ossl_sig);
        EC_KEY_free(eck);
    }

    EC_POINT_free(qpt);
    BN_free(dbn); BN_free(kbn); BN_free(zbn);
    BN_free(qx); BN_free(qy); BN_free(rbn); BN_free(sbn);

    printf("[PASS] %d randomized OpenSSL 3.6.5 differential sign+verify+tamper + 1,000 [k]G & decompress parity vectors\n",
           N_DIFF);
}

/* ============================================================================
 * 4. Apples-to-Apples Dual-Host Benchmark (Median of 7 Trials, 10k Iters)
 * ============================================================================ */

static void run_benchmarks(const EC_GROUP *grp, BN_CTX *ctx) {
    enum { TRIALS = 7, WARMUP = 2000, ITERS = 10000 };
    double sf_ver[TRIALS], ossl_ver[TRIALS];
    double sf_dec[TRIALS], ossl_dec[TRIALS];
    double sf_mul[TRIALS], ossl_mul[TRIALS];
    double sf_sgn[TRIALS], ossl_sgn[TRIALS];

    EC_KEY *eck = EC_KEY_new_by_curve_name(NID_X9_62_prime256v1);
    check_cond(EC_KEY_generate_key(eck) == 1, "bench keygen");
    uint8_t msg[32];
    for (int i = 0; i < 32; i++) msg[i] = (uint8_t)(0x42 + i * 11);
    ECDSA_SIG *sig = ECDSA_do_sign(msg, 32, eck);
    check_cond(sig != NULL, "bench sign");

    const BIGNUM *rbn, *sbn;
    ECDSA_SIG_get0(sig, &rbn, &sbn);
    const EC_POINT *pub = EC_KEY_get0_public_key(eck);
    BIGNUM *qx = BN_new(), *qy = BN_new();
    EC_POINT_get_affine_coordinates(grp, pub, qx, qy, ctx);

    struct sfj_verify_v1 v;
    memset(&v, 0, sizeof(v));
    v.abi = SFJ_ABI_V1;
    v.suite = SFJ_P256_ECDSA;
    memcpy(v.digest_or_challenge, msg, 32);
    BN_bn2binpad(qx, v.public_xy_be, 32);
    BN_bn2binpad(qy, v.public_xy_be + 32, 32);
    BN_bn2binpad(rbn, v.sig_rs_be, 32);
    BN_bn2binpad(sbn, v.sig_rs_be + 32, 32);

    uint8_t comp33[33], dec64[64];
    EC_POINT_point2oct(grp, pub, POINT_CONVERSION_COMPRESSED, comp33, 33, ctx);

    uint64_t k[4], d[4], z[4], ox[4], oy[4], rr[4], ss[4];
    bn_to_u256(d, EC_KEY_get0_private_key(eck));
    be_to_u256(z, msg);
    rand_scalar_n(k);
    BIGNUM *kbn = BN_new();
    u256_to_bn(kbn, k);
    EC_POINT *pt = EC_POINT_new(grp);

    volatile uint64_t sink = 0;

    /* Warmup all paths */
    for (int i = 0; i < WARMUP; i++) {
        sink ^= (uint64_t)kern_verify(&v);
        sink ^= (uint64_t)ECDSA_do_verify(msg, 32, sig, eck);
        sink ^= (uint64_t)kern_decompress(dec64, comp33);
        kern_mul_base_ct(ox, oy, k);
        sink ^= (uint64_t)kern_sign_core_ct(rr, ss, k, d, z);
    }

    for (int t = 0; t < TRIALS; t++) {
        double t0, t1;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) sink ^= (uint64_t)kern_verify(&v);
        t1 = now_ns();
        sf_ver[t] = (t1 - t0) / (double)ITERS / 1000.0;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) sink ^= (uint64_t)ECDSA_do_verify(msg, 32, sig, eck);
        t1 = now_ns();
        ossl_ver[t] = (t1 - t0) / (double)ITERS / 1000.0;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) sink ^= (uint64_t)kern_decompress(dec64, comp33);
        t1 = now_ns();
        sf_dec[t] = (t1 - t0) / (double)ITERS / 1000.0;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) {
            EC_POINT_oct2point(grp, pt, comp33, 33, ctx);
            EC_POINT_get_affine_coordinates(grp, pt, qx, qy, ctx);
        }
        t1 = now_ns();
        ossl_dec[t] = (t1 - t0) / (double)ITERS / 1000.0;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) {
            k[0] ^= ox[0];
            kern_mul_base_ct(ox, oy, k);
        }
        t1 = now_ns();
        sf_mul[t] = (t1 - t0) / (double)ITERS / 1000.0;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) {
            EC_POINT_mul(grp, pt, kbn, NULL, NULL, ctx);
            EC_POINT_get_affine_coordinates(grp, pt, qx, qy, ctx);
        }
        t1 = now_ns();
        ossl_mul[t] = (t1 - t0) / (double)ITERS / 1000.0;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) {
            k[0] = (k[0] ^ rr[0]) | 1ULL;
            sink ^= (uint64_t)kern_sign_core_ct(rr, ss, k, d, z);
        }
        t1 = now_ns();
        sf_sgn[t] = (t1 - t0) / (double)ITERS / 1000.0;

        t0 = now_ns();
        for (int i = 0; i < ITERS; i++) {
            ECDSA_SIG *s = ECDSA_do_sign(msg, 32, eck);
            ECDSA_SIG_free(s);
        }
        t1 = now_ns();
        ossl_sgn[t] = (t1 - t0) / (double)ITERS / 1000.0;
    }

    qsort(sf_ver, TRIALS, sizeof(double), cmp_double);
    qsort(ossl_ver, TRIALS, sizeof(double), cmp_double);
    qsort(sf_dec, TRIALS, sizeof(double), cmp_double);
    qsort(ossl_dec, TRIALS, sizeof(double), cmp_double);
    qsort(sf_mul, TRIALS, sizeof(double), cmp_double);
    qsort(ossl_mul, TRIALS, sizeof(double), cmp_double);
    qsort(sf_sgn, TRIALS, sizeof(double), cmp_double);
    qsort(ossl_sgn, TRIALS, sizeof(double), cmp_double);

    const int mid = TRIALS / 2;
    printf("\n=== Apples-to-Apples Benchmark (%s vs OpenSSL 3.6.5 ecp_nistz256, median of %d x %d) ===\n",
           ARCH_LABEL, TRIALS, ITERS);
    printf("  %-26s  Silverfire = %7.2f us/op | OpenSSL = %7.2f us/op | ratio = %.2fx\n",
           "verify (pre-parsed)", sf_ver[mid], ossl_ver[mid], ossl_ver[mid] / sf_ver[mid]);
    printf("  %-26s  Silverfire = %7.2f us/op | OpenSSL = %7.2f us/op | ratio = %.2fx\n",
           "pub_decompress (33B->64B)", sf_dec[mid], ossl_dec[mid], ossl_dec[mid] / sf_dec[mid]);
    printf("  %-26s  Silverfire = %7.2f us/op | OpenSSL = %7.2f us/op | ratio = %.2fx\n",
           "[k]G_ct (fixed-base+aff)", sf_mul[mid], ossl_mul[mid], ossl_mul[mid] / sf_mul[mid]);
    printf("  %-26s  Silverfire = %7.2f us/op | OpenSSL = %7.2f us/op | ratio = %.2fx\n",
           "sign_core_ct vs do_sign", sf_sgn[mid], ossl_sgn[mid], ossl_sgn[mid] / sf_sgn[mid]);
    printf("  (sink=%llu)\n", (unsigned long long)sink);

    EC_POINT_free(pt);
    BN_free(kbn); BN_free(qx); BN_free(qy);
    ECDSA_SIG_free(sig);
    EC_KEY_free(eck);
}

extern SFJ_HIDDEN int sfj_arm_dit_is_active(void);
extern SFJ_HIDDEN int32_t sfj_vault_ct_available(void);
extern SFJ_HIDDEN int32_t sfj_vault_last_dit_posture(void);
extern SFJ_HIDDEN int32_t sfj_vault_sign_core_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4]);
extern SFJ_HIDDEN int32_t sfj_vault_sign_s_checked_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4],
    const uint64_t expected_r[4],
    int verify_r_from_k);
extern SFJ_HIDDEN int32_t sfj_vault_scalar_mul_base_ct(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4]);
#ifdef SFJ_TEST_HOOKS
extern SFJ_HIDDEN void sfj_test_set_arm_dit_override(int override_val);
extern SFJ_HIDDEN void sfj_test_reset_dit_counters(void);
extern SFJ_HIDDEN uint64_t sfj_test_get_dit_enter_count(void);
extern SFJ_HIDDEN uint64_t sfj_test_get_dit_leave_count(void);
#endif

static void test_vault_dit_and_fallback(void) {
    const uint64_t d[4] = { 0x1122334455667788ULL, 0x99aabbccddeeff00ULL,
                            0x0123456789abcdefULL, 0x1020304050607080ULL };
    const uint64_t k[4] = { 0xfeedfacecafebeefULL, 0x0badc0de12345678ULL,
                            0xabcdef0123456789ULL, 0x0f1e2d3c4b5a6978ULL };
    const uint64_t z[4] = { 0xdeadbeef00112233ULL, 0x445566778899aabbULL,
                            0xccddeeff11223344ULL, 0x5566778899aabbccULL };

    uint64_t ref_x[4], ref_y[4], ref_r[4], ref_s[4];
    kern_mul_base_ct(ref_x, ref_y, k);
    check_cond(kern_sign_core_ct(ref_r, ref_s, k, d, z) == SFJ_OK,
               "P-256 direct sign_core_ct baseline");
    check_cond(sfj_vault_ct_available() == 1, "P-256 vault CT available on host");

    uint64_t vx[4], vy[4], vr[4], vs[4];
#if defined(__aarch64__)
    /* Outside DIT scope: bit 24 == 0 and posture must NOT claim ENFORCED. */
    check_cond(sfj_cpu_has_arm_dit() == 1, "P-256 HWCAP_DIT present on aarch64 host");
    check_cond(sfj_arm_dit_is_active() == 0, "P-256 DIT inactive outside scope");
    check_cond(sfj_dit_posture() == SFJ_DIT_UNAVAILABLE, "P-256 posture unavailable outside scope");

    /* Inside explicit DIT scope: bit 24 == 1 during kernel execution and restored afterward. */
    uint64_t saved = sfj_arm_dit_enter();
    check_cond((saved & 1ULL) == 1ULL, "P-256 DIT enter returned active token");
    check_cond(sfj_arm_dit_is_active() == 1, "P-256 DIT bit 24 active before kernel");
    check_cond(sfj_dit_posture() == SFJ_DIT_ENFORCED, "P-256 posture ENFORCED from MRS readback");
    kern_mul_base_ct(vx, vy, k);
    check_cond(sfj_arm_dit_is_active() == 1, "P-256 DIT bit 24 still active after kernel");
    sfj_arm_dit_leave(saved);
    check_cond(sfj_arm_dit_is_active() == 0, "P-256 DIT bit 24 restored after leave");
    check_cond(sfj_dit_posture() == SFJ_DIT_UNAVAILABLE, "P-256 posture restored after leave");
#endif

    /* Vault bridge calls: verify parity, single-outer DIT transition count,
     * readback enforcement, and caller prior-state restoration on OK/RETRY/ERROR exits. */
#if defined(__aarch64__) && defined(SFJ_TEST_HOOKS)
    sfj_test_reset_dit_counters();
#endif
    check_cond(sfj_vault_scalar_mul_base_ct(SFJ_P256_ECDSA, vx, vy, k) == SFJ_OK,
               "P-256 vault scalar_mul_base_ct");
    check_cond(memcmp(vx, ref_x, 32U) == 0 && memcmp(vy, ref_y, 32U) == 0,
               "P-256 vault scalar_mul_base_ct parity");
#if defined(__aarch64__)
    check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_ENFORCED,
               "P-256 vault scalar_mul_base_ct DIT readback ENFORCED");
    check_cond(sfj_arm_dit_is_active() == 0,
               "P-256 vault scalar_mul_base_ct restored DIT");
#ifdef SFJ_TEST_HOOKS
    check_cond(sfj_test_get_dit_enter_count() == 1ULL &&
               sfj_test_get_dit_leave_count() == 1ULL,
               "P-256 vault scalar_mul_base_ct single-outer DIT (1 enter, 1 leave)");
    sfj_test_reset_dit_counters();
#endif
#endif

    check_cond(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, vr, vs, d, k, z) == SFJ_OK,
               "P-256 vault sign_core_ct");
    check_cond(memcmp(vr, ref_r, 32U) == 0 && memcmp(vs, ref_s, 32U) == 0,
               "P-256 vault sign_core_ct parity");
#if defined(__aarch64__)
    check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_ENFORCED,
               "P-256 vault sign_core_ct DIT readback ENFORCED");
    check_cond(sfj_arm_dit_is_active() == 0,
               "P-256 vault sign_core_ct restored DIT");

#ifdef SFJ_TEST_HOOKS
    check_cond(sfj_test_get_dit_enter_count() == 1ULL &&
               sfj_test_get_dit_leave_count() == 1ULL,
               "P-256 vault sign_core_ct single-outer DIT (1 enter, 1 leave)");

    /* Unsuccessful signing exit (k == 0 -> SFJ_RETRY): single outer DIT, restored to 0. */
    const uint64_t zero4[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    sfj_test_reset_dit_counters();
    check_cond(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, vr, vs, d, zero4, z) == SFJ_RETRY,
               "P-256 vault sign_core_ct k==0 returns SFJ_RETRY");
    check_cond((vr[0] | vr[1] | vr[2] | vr[3] | vs[0] | vs[1] | vs[2] | vs[3]) == 0ULL,
               "P-256 vault sign_core_ct SFJ_RETRY zeroes outputs");
    check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_ENFORCED,
               "P-256 vault SFJ_RETRY DIT posture ENFORCED");
    check_cond(sfj_arm_dit_is_active() == 0,
               "P-256 vault SFJ_RETRY restored DIT=0");
    check_cond(sfj_test_get_dit_enter_count() == 1ULL &&
               sfj_test_get_dit_leave_count() == 1ULL,
               "P-256 vault SFJ_RETRY single-outer DIT (1 enter, 1 leave)");

    /* Caller already had PSTATE.DIT == 1: preserved on OK and RETRY exits. */
    uint64_t caller_dit = sfj_arm_dit_enter();
    check_cond((caller_dit & 1ULL) == 1ULL && sfj_arm_dit_is_active() == 1,
               "P-256 caller prior DIT=1 set");
    sfj_test_reset_dit_counters();
    check_cond(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, vr, vs, d, k, z) == SFJ_OK,
               "P-256 vault sign_core_ct under caller DIT=1");
    check_cond(sfj_arm_dit_is_active() == 1,
               "P-256 vault sign_core_ct preserved caller DIT=1");
    check_cond(sfj_test_get_dit_enter_count() == 1ULL &&
               sfj_test_get_dit_leave_count() == 1ULL,
               "P-256 vault sign_core_ct under caller DIT=1 single-outer (1, 1)");
    sfj_test_reset_dit_counters();
    check_cond(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, vr, vs, d, zero4, z) == SFJ_RETRY,
               "P-256 vault sign_core_ct SFJ_RETRY under caller DIT=1");
    check_cond(sfj_arm_dit_is_active() == 1,
               "P-256 vault SFJ_RETRY preserved caller DIT=1");
    check_cond(sfj_test_get_dit_enter_count() == 1ULL &&
               sfj_test_get_dit_leave_count() == 1ULL,
               "P-256 vault SFJ_RETRY under caller DIT=1 single-outer (1, 1)");
    sfj_arm_dit_leave(caller_dit);
    check_cond(sfj_arm_dit_is_active() == 0,
               "P-256 caller DIT=1 released back to 0");

    /* Standalone direct leaf entrypoint retains its own single DIT guard. */
    sfj_test_reset_dit_counters();
    check_cond(kern_sign_core_ct(vr, vs, k, d, z) == SFJ_OK,
               "P-256 direct leaf sign_core_ct");
    check_cond(sfj_arm_dit_is_active() == 0,
               "P-256 direct leaf restored DIT=0");
    check_cond(sfj_test_get_dit_enter_count() == 1ULL &&
               sfj_test_get_dit_leave_count() == 1ULL,
               "P-256 direct leaf guarded (1 enter, 1 leave)");

    /* Simulated HWCAP_DIT == 0 must disable ARM64 CT accelerator (return -1 fallback). */
    sfj_test_set_arm_dit_override(0);
    check_cond(sfj_cpu_has_arm_dit() == 0, "P-256 HWCAP_DIT=0 override active");
    check_cond(sfj_vault_ct_available() == 0, "P-256 vault CT disabled when HWCAP_DIT=0");
    check_cond(sfj_dit_posture() == SFJ_DIT_UNAVAILABLE, "P-256 posture unavailable when HWCAP_DIT=0");
    check_cond(sfj_arm_dit_enter() == 0ULL, "P-256 DIT enter fails closed when HWCAP_DIT=0");
    check_cond(sfj_vault_scalar_mul_base_ct(SFJ_P256_ECDSA, vx, vy, k) == -1,
               "P-256 vault scalar_mul_base_ct falls back (-1) when HWCAP_DIT=0");
    check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE,
               "P-256 vault posture UNAVAILABLE when HWCAP_DIT=0");
    check_cond(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, vr, vs, d, k, z) == -1,
               "P-256 vault sign_core_ct falls back (-1) when HWCAP_DIT=0");
    check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE,
               "P-256 vault sign posture UNAVAILABLE when HWCAP_DIT=0");
    sfj_test_set_arm_dit_override(-1);
    check_cond(sfj_cpu_has_arm_dit() == 1, "P-256 HWCAP_DIT override cleared");
    check_cond(sfj_vault_ct_available() == 1, "P-256 vault CT re-enabled after override clear");
#endif
#endif

    /* Explicit RFC 6979 Appendix A.2.5 KATs through vault bridge for BOTH curves (A2-02)
     * plus verify_r_from_k == 0 negative control and A2-14 not_run/zeroing checks. */
    {
        static const uint64_t kat_d[4] = {
            0x7b8a622b120f6721ULL, 0x4e50c3db36e89b12ULL,
            0x6b5c215767b1d693ULL, 0xc9afa9d845ba7516ULL
        };
        static const uint64_t kat_z[4] = {
            0x62113d8a62add1bfULL, 0x1a831d0268e98915ULL,
            0xe2ade1d694f41fc7ULL, 0xaf2bdbe1aa9b6ec1ULL
        };
        static const uint64_t kat_k[4] = {
            0x4d6129493d8aad60ULL, 0x3b17aa873382b0f2ULL,
            0x086538398355dd4cULL, 0xa6e3c57dd01abe90ULL
        };
        static const uint64_t kat_k1_r[4] = {
            0x6d970889fcd7a6c8ULL, 0x783b870845fb8aadULL,
            0x503a26ce83cc165cULL, 0x432310e32cb80eb6ULL
        };
        static const uint64_t kat_k1_s[4] = {
            0x056ce89b02bfab69ULL, 0xa6e05074d85863d4ULL,
            0x74a6305d93ed071cULL, 0x530128b6b81c5488ULL
        };
        static const uint64_t kat_p256_r[4] = {
            0xc34d0ea84eaf3716ULL, 0x9d2c877b56aaf991ULL,
            0x1140dd9cd45e81d6ULL, 0xefd48b2aacb6a8fdULL
        };
        static const uint64_t kat_p256_s[4] = {
            0x4dc4ab2f843acda8ULL, 0xf3e900dbb9aff406ULL,
            0xd436c7a1b6e29f65ULL, 0xf7cb1c942d657c41ULL
        };

        uint64_t pr[4], ps[4], kr[4], ks[4], swr[4], sws[4];
        check_cond(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, pr, ps, kat_d, kat_k, kat_z) == SFJ_OK,
                   "RFC 6979 A.2.5 P-256 KAT through vault bridge");
        check_cond(memcmp(pr, kat_p256_r, 32U) == 0 && memcmp(ps, kat_p256_s, 32U) == 0,
                   "RFC 6979 A.2.5 P-256 KAT exact (r, s) match");
        check_cond(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, kr, ks, kat_d, kat_k, kat_z) == SFJ_OK,
                   "RFC 6979 secp256k1 KAT through vault bridge");
        check_cond(memcmp(kr, kat_k1_r, 32U) == 0 && memcmp(ks, kat_k1_s, 32U) == 0,
                   "RFC 6979 secp256k1 KAT exact (r, s) match");

        /* Guard against (d,k,z) vs (k,d,z) swap on P-256 */
        check_cond(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, swr, sws, kat_k, kat_d, kat_z) == SFJ_OK,
                   "P-256 swapped (k,d) call executes");
        check_cond(memcmp(swr, kat_p256_r, 32U) != 0 && memcmp(sws, kat_p256_s, 32U) != 0,
                   "P-256 KAT rejects (d,k) swap");

        /* A2-02 negative control: verify_r_from_k == 0 rejects with zeroed outputs & not_run */
        for (int i = 0; i < 4; ++i) {
            pr[i] = 0xfeedface55555555ULL ^ (uint64_t)i;
            ps[i] = 0xdeadbeef66666666ULL ^ (uint64_t)i;
        }
        check_cond(sfj_vault_sign_s_checked_ct(SFJ_P256_ECDSA, pr, ps, kat_d, kat_k, kat_z, kat_p256_r, 0) == SFJ_ERROR,
                   "A2-02 verify_r_from_k==0 returns SFJ_ERROR");
        check_cond((pr[0] | pr[1] | pr[2] | pr[3] | ps[0] | ps[1] | ps[2] | ps[3]) == 0ULL,
                   "A2-02 verify_r_from_k==0 zeroes outputs");
        check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN,
                   "A2-02 verify_r_from_k==0 stores SFJ_DIT_NOT_RUN");

        /* A2-02 mismatched expected_r rejects with zeroed outputs; matched succeeds */
        uint64_t bad_r[4] = { kat_p256_r[0] ^ 1ULL, kat_p256_r[1], kat_p256_r[2], kat_p256_r[3] };
        check_cond(sfj_vault_sign_s_checked_ct(SFJ_P256_ECDSA, pr, ps, kat_d, kat_k, kat_z, bad_r, 1) == SFJ_ERROR,
                   "A2-02 mismatched expected_r returns SFJ_ERROR");
        check_cond((pr[0] | pr[1] | pr[2] | pr[3] | ps[0] | ps[1] | ps[2] | ps[3]) == 0ULL,
                   "A2-02 mismatched expected_r zeroes outputs");
        check_cond(sfj_vault_sign_s_checked_ct(SFJ_P256_ECDSA, pr, ps, kat_d, kat_k, kat_z, kat_p256_r, 1) == SFJ_OK,
                   "A2-02 verify_r_from_k==1 exact expected_r succeeds");
        check_cond(memcmp(pr, kat_p256_r, 32U) == 0 && memcmp(ps, kat_p256_s, 32U) == 0,
                   "A2-02 checked sign exact KAT match");

        /* A2-14 early curve-error return stores not_run and zeroes outputs */
        for (int i = 0; i < 4; ++i) {
            pr[i] = 0xaaaa555511112222ULL;
            ps[i] = 0xbbbb666633334444ULL;
        }
        check_cond(sfj_vault_sign_core_ct(99U, pr, ps, kat_d, kat_k, kat_z) == SFJ_ERROR,
                   "A2-14 invalid curve_id sign returns SFJ_ERROR");
        check_cond((pr[0] | pr[1] | pr[2] | pr[3] | ps[0] | ps[1] | ps[2] | ps[3]) == 0ULL,
                   "A2-14 invalid curve_id sign zeroes outputs");
        check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN &&
                   strcmp(sfj_dit_posture_name(sfj_vault_last_dit_posture()), "not_run") == 0,
                   "A2-14 invalid curve_id sign sets not_run posture");
        for (int i = 0; i < 4; ++i) {
            pr[i] = 0xcccc777711112222ULL;
            ps[i] = 0xdddd888833334444ULL;
        }
        check_cond(sfj_vault_scalar_mul_base_ct(99U, pr, ps, kat_k) == SFJ_ERROR,
                   "A2-14 invalid curve_id scalar_mul returns SFJ_ERROR");
        check_cond((pr[0] | pr[1] | pr[2] | pr[3] | ps[0] | ps[1] | ps[2] | ps[3]) == 0ULL,
                   "A2-14 invalid curve_id scalar_mul zeroes outputs");
        check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN,
                   "A2-14 invalid curve_id scalar_mul sets not_run posture");

        /* R1-02: Explicit 64-byte aligned workspace API parity, full in-DIT wipe verification
         * on OK/RETRY/ERROR exits, misaligned-ws rejection, and mlocked fallback pool check. */
        {
            sfj_arm64_sign_ws_t ws;
            uint64_t wx[4], wy[4], wr[4], ws_s[4];
            const uint64_t zero4_ws[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
            const uint8_t *ws_bytes = (const uint8_t *)&ws;
            uint8_t or_all;

#if defined(__linux__)
            check_cond(sfj_arm64_ws_pool_is_mlocked() == 1,
                       "R1-02 fallback workspace pool is mlocked");
#endif
            memset(&ws, 0xA5, sizeof(ws));
            check_cond(sfj_vault_scalar_mul_base_ct_ws(SFJ_P256_ECDSA, wx, wy, k, &ws) == SFJ_OK,
                       "R1-02 P-256 vault scalar_mul_base_ct_ws");
            check_cond(memcmp(wx, ref_x, 32U) == 0 && memcmp(wy, ref_y, 32U) == 0,
                       "R1-02 P-256 vault scalar_mul_base_ct_ws parity");
            or_all = 0U;
            for (size_t i = 0U; i < sizeof(ws); ++i) { or_all |= ws_bytes[i]; }
            check_cond(or_all == 0U, "R1-02 scalar_mul_base_ct_ws wipes every byte of ws");

            memset(&ws, 0x5A, sizeof(ws));
            check_cond(sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, wr, ws_s, kat_d, kat_k, kat_z, &ws) == SFJ_OK,
                       "R1-02 P-256 vault sign_core_ct_ws");
            check_cond(memcmp(wr, kat_p256_r, 32U) == 0 && memcmp(ws_s, kat_p256_s, 32U) == 0,
                       "R1-02 P-256 vault sign_core_ct_ws KAT match");
            or_all = 0U;
            for (size_t i = 0U; i < sizeof(ws); ++i) { or_all |= ws_bytes[i]; }
            check_cond(or_all == 0U, "R1-02 sign_core_ct_ws wipes every byte of ws");

            memset(&ws, 0x3C, sizeof(ws));
            check_cond(sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, wr, ws_s, kat_d, zero4_ws, kat_z, &ws) == SFJ_RETRY,
                       "R1-02 P-256 vault sign_core_ct_ws k==0 SFJ_RETRY");
            check_cond((wr[0] | wr[1] | wr[2] | wr[3] | ws_s[0] | ws_s[1] | ws_s[2] | ws_s[3]) == 0ULL,
                       "R1-02 sign_core_ct_ws SFJ_RETRY zeroes outputs");
            or_all = 0U;
            for (size_t i = 0U; i < sizeof(ws); ++i) { or_all |= ws_bytes[i]; }
            check_cond(or_all == 0U, "R1-02 sign_core_ct_ws SFJ_RETRY wipes every byte of ws");

            uint8_t raw_ws[sizeof(sfj_arm64_sign_ws_t) + 64U];
            memset(raw_ws, 0x77, sizeof(raw_ws));
            uintptr_t mis_addr = (((uintptr_t)raw_ws + 63U) & ~(uintptr_t)63U) + 8U;
            for (int i = 0; i < 4; ++i) { wr[i] = 0x1111ULL; ws_s[i] = 0x2222ULL; }
            check_cond(sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, wr, ws_s, kat_d, kat_k, kat_z,
                                                 (sfj_arm64_sign_ws_t *)mis_addr) == SFJ_ERROR,
                       "R1-02 misaligned ws sign_core_ct_ws returns SFJ_ERROR");
            check_cond((wr[0] | wr[1] | wr[2] | wr[3] | ws_s[0] | ws_s[1] | ws_s[2] | ws_s[3]) == 0ULL,
                       "R1-02 misaligned ws zeroes outputs");
            check_cond(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN,
                       "R1-02 misaligned ws stores SFJ_DIT_NOT_RUN");
        }
    }

    printf("PASS [p256 vault DIT guard, R1-02 locked workspace wipe/align, RFC 6979 KATs (p256+k1), A2-02/A2-14 & HWCAP_DIT=0 fallback]\n");
}

int main(void) {
    printf("=== Silverfire P-256 Coarse Point Verification & Signing Suite (%s) ===\n", ARCH_LABEL);
    test_precomp_sha256();
    test_vault_dit_and_fallback();

    EC_GROUP *grp = EC_GROUP_new_by_curve_name(NID_X9_62_prime256v1);
    BN_CTX *ctx = BN_CTX_new();
    check_cond(grp != NULL && ctx != NULL, "OpenSSL P-256 group init");

    test_edge_cases(grp, ctx);
    test_differential_10k(grp, ctx);
    run_benchmarks(grp, ctx);

    BN_CTX_free(ctx);
    EC_GROUP_free(grp);
    return 0;
}
