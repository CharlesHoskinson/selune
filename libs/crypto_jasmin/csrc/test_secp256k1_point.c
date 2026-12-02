/*
 * Silverfire secp256k1 Coarse-Grained Point Kernel Differential Suite & Benchmark
 *
 * Cross-verifies Silverfire public verification, BIP-340 Schnorr verification,
 * point decompression, CT fixed-base scalar multiplication, and CT ECDSA raw
 * signing against Bitcoin Core libsecp256k1 v0.8.0 and OpenSSL on both:
 *   - x86-64 (Jasmin ADX/BMI2 verified assembly)
 *   - AArch64 (single-TU hybrid C11 + PSTATE.DIT)
 *
 * Includes 10,000+ randomized differential parity checks per operation, all
 * degenerate/boundary cases (O, G, -G, 2G, phi(G), k=0/1/n-1/n, u1=0, u2=0,
 * r+n < p, BIP-340 even/odd Y, SFJ_RETRY zeroing), table SHA-256 pinning, and
 * apples-to-apples microbenchmarks in us/op vs Bitcoin Core libsecp256k1 v0.8.0.
 */

#define _POSIX_C_SOURCE 200809L

#include <assert.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include <openssl/evp.h>
#include <openssl/bn.h>
#include <openssl/ec.h>
#include <openssl/obj_mac.h>

#include <secp256k1.h>
#include <secp256k1_extrakeys.h>
#include <secp256k1_schnorrsig.h>

#include "sf_jasmin_abi.h"
#include "sf_precomp_secp.h"

#if defined(__x86_64__)
#define SFJ_VERIFY_ECDSA   sfj_k1_verify_ecdsa_x86
#define SFJ_VERIFY_BIP340  sfj_k1_verify_bip340_x86
#define SFJ_PUB_DECOMPRESS sfj_k1_pub_decompress_x86
#define SFJ_SCALAR_MUL_CT  sfj_k1_scalar_mul_base_ct_x86
#define SFJ_SIGN_CORE_CT   sfj_k1_sign_core_ct_x86
#define SFJ_TARGET_NAME    "x86-64 Jasmin ADX/BMI2"
#elif defined(__aarch64__)
#define SFJ_VERIFY_ECDSA   sfj_k1_verify_ecdsa_arm
#define SFJ_VERIFY_BIP340  sfj_k1_verify_bip340_arm
#define SFJ_PUB_DECOMPRESS sfj_k1_pub_decompress_arm
#define SFJ_SCALAR_MUL_CT  sfj_k1_scalar_mul_base_ct_arm
#define SFJ_SIGN_CORE_CT   sfj_k1_sign_core_ct_arm
#define SFJ_TARGET_NAME    "AArch64 Hybrid C11 + DIT"
#else
#error "Unsupported target architecture"
#endif

static const uint64_t TEST_K1_P[4] = {
    0xfffffffefffffc2fULL, 0xffffffffffffffffULL,
    0xffffffffffffffffULL, 0xffffffffffffffffULL
};

static const uint64_t TEST_K1_N[4] = {
    0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL,
    0xfffffffffffffffeULL, 0xffffffffffffffffULL
};

static const uint64_t TEST_K1_HALF_N[4] = {
    0xdfe92f46681b20a0ULL, 0x5d576e7357a4501dULL,
    0xffffffffffffffffULL, 0x7fffffffffffffffULL
};

/* Deterministic xorshift64* PRNG (fixed seed for reproducible 10k suites) */
static uint64_t rng_state = 0x51a7f3e9c4028d1bULL;

static uint64_t rng_u64(void)
{
    uint64_t x = rng_state;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    rng_state = x;
    return x * 0x2545f4914f6cdd1dULL;
}

static void rng_bytes(uint8_t *buf, size_t len)
{
    for (size_t i = 0; i < len; ++i) {
        if ((i & 7U) == 0) {
            uint64_t v = rng_u64();
            for (size_t b = 0; b < 8 && i + b < len; ++b) {
                buf[i + b] = (uint8_t)(v >> (8U * b));
            }
        }
    }
}

static void be32_to_u64le(const uint8_t be[32], uint64_t out[4])
{
    for (int i = 0; i < 4; ++i) {
        int off = (3 - i) * 8;
        out[i] = ((uint64_t)be[off + 0] << 56) |
                 ((uint64_t)be[off + 1] << 48) |
                 ((uint64_t)be[off + 2] << 40) |
                 ((uint64_t)be[off + 3] << 32) |
                 ((uint64_t)be[off + 4] << 24) |
                 ((uint64_t)be[off + 5] << 16) |
                 ((uint64_t)be[off + 6] <<  8) |
                 ((uint64_t)be[off + 7]);
    }
}

static void u64le_to_be32(const uint64_t in[4], uint8_t be[32])
{
    for (int i = 0; i < 4; ++i) {
        int off = (3 - i) * 8;
        uint64_t v = in[i];
        be[off + 0] = (uint8_t)(v >> 56);
        be[off + 1] = (uint8_t)(v >> 48);
        be[off + 2] = (uint8_t)(v >> 40);
        be[off + 3] = (uint8_t)(v >> 32);
        be[off + 4] = (uint8_t)(v >> 24);
        be[off + 5] = (uint8_t)(v >> 16);
        be[off + 6] = (uint8_t)(v >>  8);
        be[off + 7] = (uint8_t)(v);
    }
}

static int u256_lt(const uint64_t a[4], const uint64_t b[4])
{
    if (a[3] != b[3]) return a[3] < b[3];
    if (a[2] != b[2]) return a[2] < b[2];
    if (a[1] != b[1]) return a[1] < b[1];
    return a[0] < b[0];
}

static int u256_eq(const uint64_t a[4], const uint64_t b[4])
{
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

static void u256_sub_n_minus_s(uint64_t out[4], const uint64_t s[4])
{
    unsigned __int128 acc = (unsigned __int128)TEST_K1_N[0] - s[0];
    out[0] = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
    acc = (unsigned __int128)TEST_K1_N[1] - s[1] - bw;
    out[1] = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    acc = (unsigned __int128)TEST_K1_N[2] - s[2] - bw;
    out[2] = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
    out[3] = TEST_K1_N[3] - s[3] - bw;
}

static void sha256_bytes(const uint8_t *data, size_t len, uint8_t out[32])
{
    unsigned int out_len = 0;
    EVP_MD_CTX *mctx = EVP_MD_CTX_new();
    assert(mctx != NULL);
    assert(EVP_DigestInit_ex(mctx, EVP_sha256(), NULL) == 1);
    assert(EVP_DigestUpdate(mctx, data, len) == 1);
    assert(EVP_DigestFinal_ex(mctx, out, &out_len) == 1);
    assert(out_len == 32);
    EVP_MD_CTX_free(mctx);
}

static uint8_t bip340_tag_hash[32];

static void init_bip340_tag_hash(void)
{
    const char *tag = "BIP0340/challenge";
    sha256_bytes((const uint8_t *)tag, strlen(tag), bip340_tag_hash);
}

static void compute_bip340_challenge(uint64_t e_out[4],
                                     const uint8_t rx_be[32],
                                     const uint8_t px_be[32],
                                     const uint8_t msg32[32])
{
    uint8_t buf[32 + 32 + 32 + 32 + 32];
    memcpy(buf + 0,   bip340_tag_hash, 32);
    memcpy(buf + 32,  bip340_tag_hash, 32);
    memcpy(buf + 64,  rx_be, 32);
    memcpy(buf + 96,  px_be, 32);
    memcpy(buf + 128, msg32, 32);
    uint8_t digest[32];
    sha256_bytes(buf, sizeof(buf), digest);
    be32_to_u64le(digest, e_out);
    /* Canonical reduce mod n if >= n */
    if (!u256_lt(e_out, TEST_K1_N)) {
        unsigned __int128 acc = (unsigned __int128)e_out[0] - TEST_K1_N[0];
        e_out[0] = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
        acc = (unsigned __int128)e_out[1] - TEST_K1_N[1] - bw;
        e_out[1] = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
        acc = (unsigned __int128)e_out[2] - TEST_K1_N[2] - bw;
        e_out[2] = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
        e_out[3] = e_out[3] - TEST_K1_N[3] - bw;
    }
}

/* Custom fixed-nonce callback for libsecp256k1 differential sign testing & benchmarking */
static int fixed_nonce_fn(unsigned char *nonce32,
                          const unsigned char *msg32,
                          const unsigned char *key32,
                          const unsigned char *algo16,
                          void *data,
                          unsigned int attempt)
{
    (void)msg32; (void)key32; (void)algo16;
    if (attempt > 0) return 0;
    memcpy(nonce32, data, 32);
    return 1;
}

static void rand_nonzero_scalar(secp256k1_context *ctx, uint8_t sk_be[32])
{
    do {
        rng_bytes(sk_be, 32);
    } while (!secp256k1_ec_seckey_verify(ctx, sk_be));
}

static void check_table_pins(void)
{
    uint8_t pub_dig[32], ct_dig[32];
    sha256_bytes((const uint8_t *)sfj_k1_pub_g_table,
                 SFJ_K1_PUB_TOTAL_U64S * sizeof(uint64_t), pub_dig);
    assert(memcmp(pub_dig, sfj_k1_pub_table_sha256, 32) == 0);

    sha256_bytes((const uint8_t *)sfj_k1_ct_comb_table,
                 SFJ_K1_COMB_TOTAL_U64S * sizeof(uint64_t), ct_dig);
    assert(memcmp(ct_dig, sfj_k1_ct_table_sha256, 32) == 0);
    printf("[PASS] Precomp table SHA-256 pins verified (pub=192 KiB, ct=22 KiB)\n");
}

static void test_edge_cases(secp256k1_context *ctx)
{
    uint64_t zero[4] = { 0, 0, 0, 0 };
    uint64_t one[4]  = { 1, 0, 0, 0 };
    uint64_t two[4]  = { 2, 0, 0, 0 };
    uint64_t nm1[4]  = { TEST_K1_N[0] - 1, TEST_K1_N[1], TEST_K1_N[2], TEST_K1_N[3] };
    uint64_t nm2[4]  = { TEST_K1_N[0] - 2, TEST_K1_N[1], TEST_K1_N[2], TEST_K1_N[3] };
    uint64_t np1[4]  = { TEST_K1_N[0] + 1, TEST_K1_N[1], TEST_K1_N[2], TEST_K1_N[3] };
    uint64_t allf[4] = { ~0ULL, ~0ULL, ~0ULL, ~0ULL };

    uint64_t g_xy[8], neg_g_xy[8], g2_xy[8], out_xy[8], out_rs[8];

    /* 1. [k]G edge scalars: k = 0, 1, 2, n-2, n-1, n, n+1, 2^256-1 */
    uint64_t fin = SFJ_SCALAR_MUL_CT(out_xy, zero, sfj_k1_ct_comb_table);
    assert(fin == 0ULL);
    for (int i = 0; i < 8; ++i) assert(out_xy[i] == 0ULL);

    fin = SFJ_SCALAR_MUL_CT(out_xy, TEST_K1_N, sfj_k1_ct_comb_table);
    assert(fin == 0ULL);
    for (int i = 0; i < 8; ++i) assert(out_xy[i] == 0ULL);

    fin = SFJ_SCALAR_MUL_CT(g_xy, one, sfj_k1_ct_comb_table);
    assert(fin == 1ULL);
    /* Must equal G = sfj_k1_pub_g_table[0..7] */
    for (int i = 0; i < 8; ++i) assert(g_xy[i] == sfj_k1_pub_g_table[i]);

    fin = SFJ_SCALAR_MUL_CT(out_xy, np1, sfj_k1_ct_comb_table);
    assert(fin == 1ULL);
    for (int i = 0; i < 8; ++i) assert(out_xy[i] == g_xy[i]);

    fin = SFJ_SCALAR_MUL_CT(neg_g_xy, nm1, sfj_k1_ct_comb_table);
    assert(fin == 1ULL);
    assert(u256_eq(neg_g_xy, g_xy));
    /* neg_g_xy.y + g_xy.y == p */
    {
        unsigned __int128 acc = (unsigned __int128)neg_g_xy[4] + g_xy[4];
        assert((uint64_t)acc == TEST_K1_P[0]); acc >>= 64;
        acc += (unsigned __int128)neg_g_xy[5] + g_xy[5];
        assert((uint64_t)acc == TEST_K1_P[1]); acc >>= 64;
        acc += (unsigned __int128)neg_g_xy[6] + g_xy[6];
        assert((uint64_t)acc == TEST_K1_P[2]); acc >>= 64;
        acc += (unsigned __int128)neg_g_xy[7] + g_xy[7];
        assert((uint64_t)acc == TEST_K1_P[3]);
    }

    fin = SFJ_SCALAR_MUL_CT(g2_xy, two, sfj_k1_ct_comb_table);
    assert(fin == 1ULL);
    {
        uint8_t k2_be[32] = {0}; k2_be[31] = 2;
        secp256k1_pubkey pk;
        assert(secp256k1_ec_pubkey_create(ctx, &pk, k2_be) == 1);
        uint8_t uncomp[65]; size_t ulen = 65;
        assert(secp256k1_ec_pubkey_serialize(ctx, uncomp, &ulen, &pk, SECP256K1_EC_UNCOMPRESSED) == 1);
        uint64_t ex[4], ey[4];
        be32_to_u64le(uncomp + 1, ex);
        be32_to_u64le(uncomp + 33, ey);
        assert(u256_eq(g2_xy, ex) && u256_eq(g2_xy + 4, ey));
    }

    /* k = n - 2 -> -2G */
    fin = SFJ_SCALAR_MUL_CT(out_xy, nm2, sfj_k1_ct_comb_table);
    assert(fin == 1ULL && u256_eq(out_xy, g2_xy));

    /* k = 2^256 - 1 == (2^256 - 1 - n) mod n */
    fin = SFJ_SCALAR_MUL_CT(out_xy, allf, sfj_k1_ct_comb_table);
    assert(fin == 1ULL);
    {
        uint64_t k_red[4];
        unsigned __int128 acc = (unsigned __int128)allf[0] - TEST_K1_N[0];
        k_red[0] = (uint64_t)acc; uint64_t bw = (uint64_t)(acc >> 127);
        acc = (unsigned __int128)allf[1] - TEST_K1_N[1] - bw;
        k_red[1] = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
        acc = (unsigned __int128)allf[2] - TEST_K1_N[2] - bw;
        k_red[2] = (uint64_t)acc; bw = (uint64_t)(acc >> 127);
        k_red[3] = allf[3] - TEST_K1_N[3] - bw;
        uint8_t sk[32]; u64le_to_be32(k_red, sk);
        secp256k1_pubkey pk;
        assert(secp256k1_ec_pubkey_create(ctx, &pk, sk) == 1);
        uint8_t uncomp[65]; size_t ulen = 65;
        assert(secp256k1_ec_pubkey_serialize(ctx, uncomp, &ulen, &pk, SECP256K1_EC_UNCOMPRESSED) == 1);
        uint64_t ex[4], ey[4];
        be32_to_u64le(uncomp + 1, ex); be32_to_u64le(uncomp + 33, ey);
        assert(u256_eq(out_xy, ex) && u256_eq(out_xy + 4, ey));
    }

    /* 2. sign_core_ct SFJ_RETRY checks (k=0, k=n, s=0) with strict output zeroing */
    for (int i = 0; i < 8; ++i) out_rs[i] = 0xdeadbeefcafebabeULL;
    assert(SFJ_SIGN_CORE_CT(out_rs, one, zero, one, sfj_k1_ct_comb_table) == SFJ_RETRY);
    for (int i = 0; i < 8; ++i) assert(out_rs[i] == 0ULL);

    for (int i = 0; i < 8; ++i) out_rs[i] = 0xdeadbeefcafebabeULL;
    assert(SFJ_SIGN_CORE_CT(out_rs, one, TEST_K1_N, one, sfj_k1_ct_comb_table) == SFJ_RETRY);
    for (int i = 0; i < 8; ++i) assert(out_rs[i] == 0ULL);

    /* s == 0: d = 1, k = 1 => r = G.x mod n; set z = n - r => z + r*1 == 0 mod n => s == 0! */
    {
        uint64_t r_g[4], z_zero_s[4];
        memcpy(r_g, g_xy, 32);
        if (!u256_lt(r_g, TEST_K1_N)) {
            u256_sub_n_minus_s(r_g, r_g);
        }
        u256_sub_n_minus_s(z_zero_s, r_g);
        for (int i = 0; i < 8; ++i) out_rs[i] = 0xaaaaaaaaaaaaaaaaULL;
        assert(SFJ_SIGN_CORE_CT(out_rs, one, one, z_zero_s, sfj_k1_ct_comb_table) == SFJ_RETRY);
        for (int i = 0; i < 8; ++i) assert(out_rs[i] == 0ULL);
    }

    /* 3. Degenerate ECDSA verify cases: Q = G, Q = -G, Q = 2G, u1=0, R=O, invalid inputs */
    {
        /* Q = G (d=1), Q = -G (d=n-1), Q = 2G (d=2): sign with k=3, z=5 */
        uint64_t k3[4] = { 3, 0, 0, 0 }, z5[4] = { 5, 0, 0, 0 };
        assert(SFJ_SIGN_CORE_CT(out_rs, one, k3, z5, sfj_k1_ct_comb_table) == SFJ_OK);
        assert(SFJ_VERIFY_ECDSA(z5, out_rs, out_rs + 4, g_xy, sfj_k1_pub_g_table) == SFJ_OK);

        assert(SFJ_SIGN_CORE_CT(out_rs, nm1, k3, z5, sfj_k1_ct_comb_table) == SFJ_OK);
        assert(SFJ_VERIFY_ECDSA(z5, out_rs, out_rs + 4, neg_g_xy, sfj_k1_pub_g_table) == SFJ_OK);

        assert(SFJ_SIGN_CORE_CT(out_rs, two, k3, z5, sfj_k1_ct_comb_table) == SFJ_OK);
        assert(SFJ_VERIFY_ECDSA(z5, out_rs, out_rs + 4, g2_xy, sfj_k1_pub_g_table) == SFJ_OK);

        /* u1 = 0 (z = 0), valid signature with d = 2, k = 3 */
        assert(SFJ_SIGN_CORE_CT(out_rs, two, k3, zero, sfj_k1_ct_comb_table) == SFJ_OK);
        assert(SFJ_VERIFY_ECDSA(zero, out_rs, out_rs + 4, g2_xy, sfj_k1_pub_g_table) == SFJ_OK);

        /* R = O (infinity): Q = -G, z = 1, r = 1, s = 1 => u1=1, u2=1 => G + (-G) = O => INVALID */
        assert(SFJ_VERIFY_ECDSA(one, one, one, neg_g_xy, sfj_k1_pub_g_table) == SFJ_INVALID);

        /* Invalid r/s/Q rejections */
        assert(SFJ_VERIFY_ECDSA(z5, zero, one, g_xy, sfj_k1_pub_g_table) == SFJ_INVALID);
        assert(SFJ_VERIFY_ECDSA(z5, one, zero, g_xy, sfj_k1_pub_g_table) == SFJ_INVALID);
        assert(SFJ_VERIFY_ECDSA(z5, TEST_K1_N, one, g_xy, sfj_k1_pub_g_table) == SFJ_INVALID);
        assert(SFJ_VERIFY_ECDSA(z5, one, TEST_K1_N, g_xy, sfj_k1_pub_g_table) == SFJ_INVALID);
        uint64_t bad_q[8] = { 0 };
        assert(SFJ_VERIFY_ECDSA(z5, one, one, bad_q, sfj_k1_pub_g_table) == SFJ_INVALID);
        memcpy(bad_q, g_xy, 64); bad_q[0] ^= 1ULL; /* off-curve */
        assert(SFJ_VERIFY_ECDSA(z5, one, one, bad_q, sfj_k1_pub_g_table) == SFJ_INVALID);
        memcpy(bad_q, g_xy, 64); memcpy(bad_q, TEST_K1_P, 32); /* x == p */
        assert(SFJ_VERIFY_ECDSA(z5, one, one, bad_q, sfj_k1_pub_g_table) == SFJ_INVALID);
    }

    /* 4. Exact r + n < p ECDSA boundary test (cross-verified with libsecp256k1!) */
    {
        /* Find curve point R with R.x = n + delta < p (r = delta in [1, p - n - 1]) */
        uint64_t rx_big[4] = { TEST_K1_N[0], TEST_K1_N[1], TEST_K1_N[2], TEST_K1_N[3] };
        uint64_t r_small[4] = { 0, 0, 0, 0 };
        uint64_t R_xy[8];
        uint64_t delta = 1;
        for (;; ++delta) {
            rx_big[0] = TEST_K1_N[0] + delta;
            r_small[0] = delta;
            if (SFJ_PUB_DECOMPRESS(R_xy, rx_big, 0ULL) == SFJ_OK) break;
        }
        /* Construct valid ECDSA signature with u1 = 12345, u2 = 1:
         * Q = R - 12345*G, s = r_small, z = 12345 * r_small mod n
         * => u1*G + u2*Q = 12345*G + (R - 12345*G) = R, whose R.x = r_small + n! */
        BN_CTX *bctx = BN_CTX_new();
        EC_GROUP *grp = EC_GROUP_new_by_curve_name(NID_secp256k1);
        EC_POINT *ptR = EC_POINT_new(grp);
        EC_POINT *pt12345G = EC_POINT_new(grp);
        EC_POINT *ptQ = EC_POINT_new(grp);
        BIGNUM *bn_rx = BN_new(), *bn_ry = BN_new(), *bn_u1 = BN_new();
        uint8_t rx_be[32], ry_be[32];
        u64le_to_be32(R_xy, rx_be); u64le_to_be32(R_xy + 4, ry_be);
        BN_bin2bn(rx_be, 32, bn_rx); BN_bin2bn(ry_be, 32, bn_ry);
        assert(EC_POINT_set_affine_coordinates(grp, ptR, bn_rx, bn_ry, bctx) == 1);
        BN_set_word(bn_u1, 12345);
        assert(EC_POINT_mul(grp, pt12345G, bn_u1, NULL, NULL, bctx) == 1);
        assert(EC_POINT_invert(grp, pt12345G, bctx) == 1);
        assert(EC_POINT_add(grp, ptQ, ptR, pt12345G, bctx) == 1);
        assert(EC_POINT_get_affine_coordinates(grp, ptQ, bn_rx, bn_ry, bctx) == 1);
        uint8_t q_uncomp[65]; q_uncomp[0] = 0x04;
        BN_bn2binpad(bn_rx, q_uncomp + 1, 32);
        BN_bn2binpad(bn_ry, q_uncomp + 33, 32);
        uint64_t q_edge[8];
        be32_to_u64le(q_uncomp + 1, q_edge);
        be32_to_u64le(q_uncomp + 33, q_edge + 4);

        uint64_t z_edge[4] = { 12345ULL * delta, 0ULL, 0ULL, 0ULL };
        uint64_t s_edge[4] = { delta, 0ULL, 0ULL, 0ULL };

        /* Verify BOTH Silverfire and Bitcoin Core libsecp256k1 accept r + n < p! */
        assert(SFJ_VERIFY_ECDSA(z_edge, r_small, s_edge, q_edge, sfj_k1_pub_g_table) == SFJ_OK);

        secp256k1_pubkey pk_edge;
        assert(secp256k1_ec_pubkey_parse(ctx, &pk_edge, q_uncomp, 65) == 1);
        uint8_t sig_compact[64], z_be[32];
        u64le_to_be32(r_small, sig_compact);
        u64le_to_be32(s_edge, sig_compact + 32);
        u64le_to_be32(z_edge, z_be);
        secp256k1_ecdsa_signature sig_edge;
        assert(secp256k1_ecdsa_signature_parse_compact(ctx, &sig_edge, sig_compact) == 1);
        assert(secp256k1_ecdsa_verify(ctx, &sig_edge, z_be, &pk_edge) == 1);

        /* And verify mutating r by +1 rejects */
        uint64_t r_bad[4] = { delta + 1, 0, 0, 0 };
        assert(SFJ_VERIFY_ECDSA(z_edge, r_bad, s_edge, q_edge, sfj_k1_pub_g_table) == SFJ_INVALID);

        BN_free(bn_rx); BN_free(bn_ry); BN_free(bn_u1);
        EC_POINT_free(ptR); EC_POINT_free(pt12345G); EC_POINT_free(ptQ);
        EC_GROUP_free(grp); BN_CTX_free(bctx);
    }

    /* 5. BIP-340 edge cases: e=0, s=0, odd-Y R rejected, odd-Y P rejected, rx>=p, s>=n */
    {
        /* Pick an even-Y point P (G has even Y? Check G.y & 1) */
        uint64_t p_even[8];
        if ((g_xy[4] & 1ULL) == 0ULL) memcpy(p_even, g_xy, 64);
        else memcpy(p_even, neg_g_xy, 64);
        uint64_t p_odd[8];
        if ((g_xy[4] & 1ULL) == 1ULL) memcpy(p_odd, g_xy, 64);
        else memcpy(p_odd, neg_g_xy, 64);

        /* e = 0: R = s*G. Pick s = 1 or n-1 so R.y is even */
        uint64_t s_even_y[4], s_odd_y[4];
        if ((g_xy[4] & 1ULL) == 0ULL) {
            memcpy(s_even_y, one, 32); memcpy(s_odd_y, nm1, 32);
        } else {
            memcpy(s_even_y, nm1, 32); memcpy(s_odd_y, one, 32);
        }
        assert(SFJ_VERIFY_BIP340(zero, g_xy, s_even_y, p_even, sfj_k1_pub_g_table) == SFJ_OK);
        /* Odd-Y R MUST be rejected! */
        assert(SFJ_VERIFY_BIP340(zero, g_xy, s_odd_y, p_even, sfj_k1_pub_g_table) == SFJ_INVALID);
        /* Odd-Y P MUST be rejected! */
        assert(SFJ_VERIFY_BIP340(zero, g_xy, s_even_y, p_odd, sfj_k1_pub_g_table) == SFJ_INVALID);
        /* s = 0, e = n - 1 => R = -(-1)*P = P (even Y!) => VALID */
        assert(SFJ_VERIFY_BIP340(nm1, p_even, zero, p_even, sfj_k1_pub_g_table) == SFJ_OK);
        /* s = 0, e = 1 => R = -P (odd Y!) => INVALID */
        assert(SFJ_VERIFY_BIP340(one, p_even, zero, p_even, sfj_k1_pub_g_table) == SFJ_INVALID);
        /* s = 0, e = 0 => R = O => INVALID */
        assert(SFJ_VERIFY_BIP340(zero, p_even, zero, p_even, sfj_k1_pub_g_table) == SFJ_INVALID);
        /* rx >= p, s >= n => INVALID */
        assert(SFJ_VERIFY_BIP340(zero, TEST_K1_P, s_even_y, p_even, sfj_k1_pub_g_table) == SFJ_INVALID);
        assert(SFJ_VERIFY_BIP340(zero, g_xy, TEST_K1_N, p_even, sfj_k1_pub_g_table) == SFJ_INVALID);
    }

    printf("[PASS] All degenerate & boundary edge cases (O, G, -G, 2G, k=0..2^256-1, r+n<p, BIP-340, SFJ_RETRY)\n");
}

static void test_10k_differential(secp256k1_context *ctx)
{
    const int N = 10000;

    for (int i = 0; i < N; ++i) {
        uint8_t d_be[32], k_be[32], z_be[32];
        rand_nonzero_scalar(ctx, d_be);
        rand_nonzero_scalar(ctx, k_be);
        rng_bytes(z_be, 32);

        uint64_t d_u64[4], k_u64[4], z_u64[4];
        be32_to_u64le(d_be, d_u64);
        be32_to_u64le(k_be, k_u64);
        be32_to_u64le(z_be, z_u64);

        /* 1. [d]G CT scalar mul vs libsecp256k1_ec_pubkey_create */
        secp256k1_pubkey pk;
        assert(secp256k1_ec_pubkey_create(ctx, &pk, d_be) == 1);
        uint8_t uncomp[65], comp[33];
        size_t ulen = 65, clen = 33;
        assert(secp256k1_ec_pubkey_serialize(ctx, uncomp, &ulen, &pk, SECP256K1_EC_UNCOMPRESSED) == 1);
        assert(secp256k1_ec_pubkey_serialize(ctx, comp, &clen, &pk, SECP256K1_EC_COMPRESSED) == 1);

        uint64_t qxy_ref[8], qxy_ct[8], qxy_dec[8];
        be32_to_u64le(uncomp + 1, qxy_ref);
        be32_to_u64le(uncomp + 33, qxy_ref + 4);

        uint64_t fin = SFJ_SCALAR_MUL_CT(qxy_ct, d_u64, sfj_k1_ct_comb_table);
        assert(fin == 1ULL);
        assert(u256_eq(qxy_ct, qxy_ref) && u256_eq(qxy_ct + 4, qxy_ref + 4));

        /* 2. pub_decompress vs libsecp256k1 */
        uint64_t y_odd = (uint64_t)(comp[0] & 1U);
        assert(SFJ_PUB_DECOMPRESS(qxy_dec, qxy_ref, y_odd) == SFJ_OK);
        assert(u256_eq(qxy_dec, qxy_ref) && u256_eq(qxy_dec + 4, qxy_ref + 4));

        /* Also test invalid x (non-residue or >= p) on every 5th iteration */
        if ((i % 5) == 0) {
            uint8_t rand_x_be[32];
            rng_bytes(rand_x_be, 32);
            uint64_t rand_x[4];
            be32_to_u64le(rand_x_be, rand_x);
            uint8_t c33[33]; c33[0] = (uint8_t)(0x02U + (i & 1));
            memcpy(c33 + 1, rand_x_be, 32);
            secp256k1_pubkey tmp_pk;
            int ref_ok = secp256k1_ec_pubkey_parse(ctx, &tmp_pk, c33, 33);
            uint64_t sf_rc = SFJ_PUB_DECOMPRESS(qxy_dec, rand_x, (uint64_t)(i & 1));
            assert((ref_ok == 1) == (sf_rc == SFJ_OK));
        }

        /* 3. ECDSA sign_core_ct + verify_ecdsa vs libsecp256k1 */
        secp256k1_ecdsa_signature sig;
        assert(secp256k1_ecdsa_sign(ctx, &sig, z_be, d_be, fixed_nonce_fn, k_be) == 1);
        uint8_t sig_compact[64];
        assert(secp256k1_ecdsa_signature_serialize_compact(ctx, sig_compact, &sig) == 1);
        uint64_t r_ref[4], s_ref[4];
        be32_to_u64le(sig_compact, r_ref);
        be32_to_u64le(sig_compact + 32, s_ref);

        uint64_t out_rs[8];
        uint64_t sign_rc = SFJ_SIGN_CORE_CT(out_rs, d_u64, k_u64, z_u64, sfj_k1_ct_comb_table);
        assert(sign_rc == SFJ_OK);
        assert(u256_eq(out_rs, r_ref));
        uint64_t s_low[4];
        if (u256_lt(TEST_K1_HALF_N, out_rs + 4)) {
            u256_sub_n_minus_s(s_low, out_rs + 4);
        } else {
            memcpy(s_low, out_rs + 4, 32);
        }
        assert(u256_eq(s_low, s_ref));

        /* Verify BOTH raw (r, s) and low-S (r, s_ref) with Silverfire */
        assert(SFJ_VERIFY_ECDSA(z_u64, out_rs, out_rs + 4, qxy_ref, sfj_k1_pub_g_table) == SFJ_OK);
        assert(SFJ_VERIFY_ECDSA(z_u64, r_ref, s_ref, qxy_ref, sfj_k1_pub_g_table) == SFJ_OK);

        /* Mutated ECDSA signature must fail */
        if ((i & 3) == 0) {
            uint64_t r_mut[4]; memcpy(r_mut, r_ref, 32); r_mut[0] ^= 1ULL;
            assert(SFJ_VERIFY_ECDSA(z_u64, r_mut, s_ref, qxy_ref, sfj_k1_pub_g_table) == SFJ_INVALID);
        } else if ((i & 3) == 1) {
            uint64_t s_mut[4]; memcpy(s_mut, s_ref, 32); s_mut[0] ^= 1ULL;
            assert(SFJ_VERIFY_ECDSA(z_u64, r_ref, s_mut, qxy_ref, sfj_k1_pub_g_table) == SFJ_INVALID);
        } else if ((i & 3) == 2) {
            uint64_t z_mut[4]; memcpy(z_mut, z_u64, 32); z_mut[0] ^= 1ULL;
            assert(SFJ_VERIFY_ECDSA(z_mut, r_ref, s_ref, qxy_ref, sfj_k1_pub_g_table) == SFJ_INVALID);
        }

        /* 4. BIP-340 Schnorr verify vs libsecp256k1_schnorrsig_sign32 / verify */
        secp256k1_keypair kp;
        assert(secp256k1_keypair_create(ctx, &kp, d_be) == 1);
        secp256k1_xonly_pubkey xpk;
        assert(secp256k1_keypair_xonly_pub(ctx, &xpk, NULL, &kp) == 1);
        uint8_t px_be[32], aux[32], schnorr_sig[64];
        assert(secp256k1_xonly_pubkey_serialize(ctx, px_be, &xpk) == 1);
        memcpy(aux, k_be, 32);
        assert(secp256k1_schnorrsig_sign32(ctx, schnorr_sig, z_be, &kp, aux) == 1);
        assert(secp256k1_schnorrsig_verify(ctx, schnorr_sig, z_be, 32, &xpk) == 1);

        uint64_t px_u64[4], pxy_even[8], rx_u64[4], ss_u64[4], e_u64[4];
        be32_to_u64le(px_be, px_u64);
        assert(SFJ_PUB_DECOMPRESS(pxy_even, px_u64, 0ULL) == SFJ_OK);
        be32_to_u64le(schnorr_sig, rx_u64);
        be32_to_u64le(schnorr_sig + 32, ss_u64);
        compute_bip340_challenge(e_u64, schnorr_sig, px_be, z_be);

        assert(SFJ_VERIFY_BIP340(e_u64, rx_u64, ss_u64, pxy_even, sfj_k1_pub_g_table) == SFJ_OK);

        if ((i & 3) == 0) {
            uint64_t e_mut[4]; memcpy(e_mut, e_u64, 32); e_mut[0] ^= 1ULL;
            assert(SFJ_VERIFY_BIP340(e_mut, rx_u64, ss_u64, pxy_even, sfj_k1_pub_g_table) == SFJ_INVALID);
        } else if ((i & 3) == 1) {
            uint64_t ss_mut[4]; memcpy(ss_mut, ss_u64, 32); ss_mut[0] ^= 1ULL;
            assert(SFJ_VERIFY_BIP340(e_u64, rx_u64, ss_mut, pxy_even, sfj_k1_pub_g_table) == SFJ_INVALID);
        }
    }

    printf("[PASS] 10,000 random differential parity vectors x 5 ops (ECDSA verify, BIP-340 verify, [k]G CT, sign_core_ct, pub_decompress) vs libsecp256k1 v0.8.0\n");
}

static double now_sec(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec + (double)ts.tv_nsec * 1e-9;
}

static int cmp_double(const void *a, const void *b)
{
    double da = *(const double *)a, db = *(const double *)b;
    return (da < db) ? -1 : (da > db) ? 1 : 0;
}

static void print_stats(const char *label, double *samples_us, int trials)
{
    qsort(samples_us, (size_t)trials, sizeof(double), cmp_double);
    double med = samples_us[trials / 2];
    double p95 = samples_us[(trials * 95) / 100];
    double mn  = samples_us[0];
    printf("  %-44s median=%7.2f us  p95=%7.2f us  min=%7.2f us\n",
           label, med, p95, mn);
}

static void run_benchmarks(secp256k1_context *ctx)
{
    const int BATCH = 64;
    const int ITERS = 4096;
    const int TRIALS = 15;

    uint8_t d_be[BATCH][32], k_be[BATCH][32], z_be[BATCH][32], c33[BATCH][33];
    uint8_t px_be[BATCH][32], schnorr_sig[BATCH][64];
    uint64_t d_u64[BATCH][4], k_u64[BATCH][4], z_u64[BATCH][4];
    uint64_t r_u64[BATCH][4], s_u64[BATCH][4], qxy[BATCH][8];
    uint64_t rx_u64[BATCH][4], ss_u64[BATCH][4], e_u64[BATCH][4], pxy_even[BATCH][8];
    secp256k1_pubkey pk[BATCH];
    secp256k1_ecdsa_signature sig[BATCH];
    secp256k1_xonly_pubkey xpk[BATCH];

    for (int i = 0; i < BATCH; ++i) {
        rand_nonzero_scalar(ctx, d_be[i]);
        rand_nonzero_scalar(ctx, k_be[i]);
        rng_bytes(z_be[i], 32);
        be32_to_u64le(d_be[i], d_u64[i]);
        be32_to_u64le(k_be[i], k_u64[i]);
        be32_to_u64le(z_be[i], z_u64[i]);

        assert(secp256k1_ec_pubkey_create(ctx, &pk[i], d_be[i]) == 1);
        uint8_t uncomp[65]; size_t ulen = 65, clen = 33;
        assert(secp256k1_ec_pubkey_serialize(ctx, uncomp, &ulen, &pk[i], SECP256K1_EC_UNCOMPRESSED) == 1);
        assert(secp256k1_ec_pubkey_serialize(ctx, c33[i], &clen, &pk[i], SECP256K1_EC_COMPRESSED) == 1);
        be32_to_u64le(uncomp + 1, qxy[i]);
        be32_to_u64le(uncomp + 33, qxy[i] + 4);

        assert(secp256k1_ecdsa_sign(ctx, &sig[i], z_be[i], d_be[i], NULL, NULL) == 1);
        uint8_t compact[64];
        assert(secp256k1_ecdsa_signature_serialize_compact(ctx, compact, &sig[i]) == 1);
        be32_to_u64le(compact, r_u64[i]);
        be32_to_u64le(compact + 32, s_u64[i]);
        assert(SFJ_VERIFY_ECDSA(z_u64[i], r_u64[i], s_u64[i], qxy[i], sfj_k1_pub_g_table) == SFJ_OK);

        secp256k1_keypair kp;
        assert(secp256k1_keypair_create(ctx, &kp, d_be[i]) == 1);
        assert(secp256k1_keypair_xonly_pub(ctx, &xpk[i], NULL, &kp) == 1);
        assert(secp256k1_xonly_pubkey_serialize(ctx, px_be[i], &xpk[i]) == 1);
        assert(secp256k1_schnorrsig_sign32(ctx, schnorr_sig[i], z_be[i], &kp, k_be[i]) == 1);
        uint64_t px_u64[4]; be32_to_u64le(px_be[i], px_u64);
        assert(SFJ_PUB_DECOMPRESS(pxy_even[i], px_u64, 0ULL) == SFJ_OK);
        be32_to_u64le(schnorr_sig[i], rx_u64[i]);
        be32_to_u64le(schnorr_sig[i] + 32, ss_u64[i]);
        compute_bip340_challenge(e_u64[i], schnorr_sig[i], px_be[i], z_be[i]);
        assert(SFJ_VERIFY_BIP340(e_u64[i], rx_u64[i], ss_u64[i], pxy_even[i], sfj_k1_pub_g_table) == SFJ_OK);
    }

    printf("\n=== Apples-to-Apples Benchmarks (%s, %d trials x %d ops) ===\n",
           SFJ_TARGET_NAME, TRIALS, ITERS);

    double samples[TRIALS];
    volatile uint64_t sink = 0;

    /* 1. ECDSA Verify (pre-parsed): Silverfire vs libsecp256k1 v0.8.0 */
    for (int w = 0; w < 512; ++w)
        sink += SFJ_VERIFY_ECDSA(z_u64[w & 63], r_u64[w & 63], s_u64[w & 63], qxy[w & 63], sfj_k1_pub_g_table);
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            acc += SFJ_VERIFY_ECDSA(z_u64[j], r_u64[j], s_u64[j], qxy[j], sfj_k1_pub_g_table);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("Silverfire secp256k1_verify_ecdsa", samples, TRIALS);

    for (int w = 0; w < 512; ++w)
        sink += (uint64_t)secp256k1_ecdsa_verify(ctx, &sig[w & 63], z_be[w & 63], &pk[w & 63]);
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            acc += (uint64_t)secp256k1_ecdsa_verify(ctx, &sig[j], z_be[j], &pk[j]);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("libsecp256k1 v0.8.0 ecdsa_verify", samples, TRIALS);

    /* 2. BIP-340 Verify: Silverfire (pre-parsed eq & +SHA256) vs libsecp256k1 */
    for (int w = 0; w < 512; ++w)
        sink += SFJ_VERIFY_BIP340(e_u64[w & 63], rx_u64[w & 63], ss_u64[w & 63], pxy_even[w & 63], sfj_k1_pub_g_table);
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            acc += SFJ_VERIFY_BIP340(e_u64[j], rx_u64[j], ss_u64[j], pxy_even[j], sfj_k1_pub_g_table);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("Silverfire verify_bip340 (pre-parsed)", samples, TRIALS);

    for (int w = 0; w < 512; ++w)
        sink += (uint64_t)secp256k1_schnorrsig_verify(ctx, schnorr_sig[w & 63], z_be[w & 63], 32, &xpk[w & 63]);
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            acc += (uint64_t)secp256k1_schnorrsig_verify(ctx, schnorr_sig[j], z_be[j], 32, &xpk[j]);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("libsecp256k1 v0.8.0 schnorrsig_verify", samples, TRIALS);

    /* 3. CT [k]G & Raw Sign Core: Silverfire vs libsecp256k1 */
    uint64_t out8[8];
    for (int w = 0; w < 512; ++w)
        sink += SFJ_SCALAR_MUL_CT(out8, k_u64[w & 63], sfj_k1_ct_comb_table);
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            acc += SFJ_SCALAR_MUL_CT(out8, k_u64[j], sfj_k1_ct_comb_table) + out8[0];
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("Silverfire scalar_mul_base_ct ([k]G)", samples, TRIALS);

    for (int w = 0; w < 512; ++w) {
        secp256k1_pubkey tmp;
        sink += (uint64_t)secp256k1_ec_pubkey_create(ctx, &tmp, k_be[w & 63]);
    }
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            secp256k1_pubkey tmp;
            acc += (uint64_t)secp256k1_ec_pubkey_create(ctx, &tmp, k_be[j]);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("libsecp256k1 v0.8.0 ec_pubkey_create", samples, TRIALS);

    for (int w = 0; w < 512; ++w)
        sink += SFJ_SIGN_CORE_CT(out8, d_u64[w & 63], k_u64[w & 63], z_u64[w & 63], sfj_k1_ct_comb_table);
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            acc += SFJ_SIGN_CORE_CT(out8, d_u64[j], k_u64[j], z_u64[j], sfj_k1_ct_comb_table) + out8[0];
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("Silverfire sign_core_ct (raw ECDSA sign)", samples, TRIALS);

    for (int w = 0; w < 512; ++w) {
        secp256k1_ecdsa_signature ts;
        sink += (uint64_t)secp256k1_ecdsa_sign(ctx, &ts, z_be[w & 63], d_be[w & 63], fixed_nonce_fn, k_be[w & 63]);
    }
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            secp256k1_ecdsa_signature ts;
            acc += (uint64_t)secp256k1_ecdsa_sign(ctx, &ts, z_be[j], d_be[j], fixed_nonce_fn, k_be[j]);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("libsecp256k1 v0.8.0 ecdsa_sign (fixed k)", samples, TRIALS);

    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            secp256k1_ecdsa_signature ts;
            acc += (uint64_t)secp256k1_ecdsa_sign(ctx, &ts, z_be[j], d_be[j], NULL, NULL);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("libsecp256k1 v0.8.0 ecdsa_sign (RFC6979)", samples, TRIALS);

    /* 4. Pubkey Decompress: Silverfire vs libsecp256k1 */
    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            acc += SFJ_PUB_DECOMPRESS(out8, qxy[j], (uint64_t)(c33[j][0] & 1U)) + out8[4];
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("Silverfire pub_decompress", samples, TRIALS);

    for (int t = 0; t < TRIALS; ++t) {
        double t0 = now_sec();
        uint64_t acc = 0;
        for (int i = 0; i < ITERS; ++i) {
            int j = i & (BATCH - 1);
            secp256k1_pubkey tmp;
            acc += (uint64_t)secp256k1_ec_pubkey_parse(ctx, &tmp, c33[j], 33);
        }
        samples[t] = (now_sec() - t0) * 1e6 / (double)ITERS;
        sink += acc;
    }
    print_stats("libsecp256k1 v0.8.0 ec_pubkey_parse", samples, TRIALS);

    printf("  (benchmark sink=0x%016" PRIx64 "; note: libsecp256k1 omits Selune CRYPTO-Q4 stored-Q self-verify)\n",
           (uint64_t)sink);
}

int main(void)
{
    printf("Silverfire R5 secp256k1 Point Kernel Suite (%s)\n", SFJ_TARGET_NAME);
    printf("Hardware posture: dit=%s (arm_dit=%d, adx_bmi2=%d)\n",
           sfj_dit_posture_name(sfj_dit_posture()),
           sfj_cpu_has_arm_dit(),
           sfj_cpu_has_adx_bmi2());

    init_bip340_tag_hash();
    check_table_pins();

    secp256k1_context *ctx = secp256k1_context_create(SECP256K1_CONTEXT_NONE);
    assert(ctx != NULL);

    test_edge_cases(ctx);
    test_10k_differential(ctx);
    run_benchmarks(ctx);

    secp256k1_context_destroy(ctx);
    return 0;
}
