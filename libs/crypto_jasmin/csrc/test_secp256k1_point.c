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
extern SFJ_HIDDEN int32_t sfj_test_sfb_xyzz_add_self(
    const uint64_t px[4],
    const uint64_t py[4],
    const uint64_t exp_2px[4],
    const uint64_t exp_2py[4]);
extern SFJ_HIDDEN void sfj_test_sfb_set_qtable_write_fail_at(int countdown);
extern SFJ_HIDDEN int32_t sfj_test_sfb_qtable_error_controls(
    const uint64_t k1_qx[4],
    const uint64_t k1_qy[4]);
#endif

static void store_le32_buf(uint8_t *dst, uint32_t v)
{
    dst[0] = (uint8_t)(v & 0xffU);
    dst[1] = (uint8_t)((v >> 8) & 0xffU);
    dst[2] = (uint8_t)((v >> 16) & 0xffU);
    dst[3] = (uint8_t)((v >> 24) & 0xffU);
}

static void u256_sub_mod_n(uint64_t out[4], const uint64_t n[4], const uint64_t s[4])
{
    unsigned __int128 borrow = 0;
    for (int i = 0; i < 4; ++i) {
        unsigned __int128 a = (unsigned __int128)n[i];
        unsigned __int128 b = (unsigned __int128)s[i] + borrow;
        if (a >= b) {
            out[i] = (uint64_t)(a - b);
            borrow = 0;
        } else {
            out[i] = (uint64_t)((((unsigned __int128)1 << 64) + a) - b);
            borrow = 1;
        }
    }
    assert(borrow == 0);
}

static size_t append_bip340_item(
    uint8_t *buf, size_t off,
    const uint8_t pk32[32], const uint8_t msg32[32], const uint8_t sig64[64])
{
    const uint32_t item_len = (4U + 32U) + (4U + 32U) + (4U + 64U);
    store_le32_buf(buf + off, item_len); off += 4U;
    store_le32_buf(buf + off, 32U); off += 4U;
    memcpy(buf + off, pk32, 32U); off += 32U;
    store_le32_buf(buf + off, 32U); off += 4U;
    memcpy(buf + off, msg32, 32U); off += 32U;
    store_le32_buf(buf + off, 64U); off += 4U;
    memcpy(buf + off, sig64, 64U); off += 64U;
    return off;
}

static void test_vault_dit_and_fallback(void)
{
    const uint64_t d[4] = { 0x1122334455667788ULL, 0x99aabbccddeeff00ULL,
                            0x0123456789abcdefULL, 0x1020304050607080ULL };
    const uint64_t k[4] = { 0xfeedfacecafebeefULL, 0x0badc0de12345678ULL,
                            0xabcdef0123456789ULL, 0x0f1e2d3c4b5a6978ULL };
    const uint64_t z[4] = { 0xdeadbeef00112233ULL, 0x445566778899aabbULL,
                            0xccddeeff11223344ULL, 0x5566778899aabbccULL };

    uint64_t ref_xy[8], ref_rs[8];
    assert(SFJ_SCALAR_MUL_CT(ref_xy, k, sfj_k1_ct_comb_table) == 1ULL);
    assert(SFJ_SIGN_CORE_CT(ref_rs, d, k, z, sfj_k1_ct_comb_table) == (uint64_t)SFJ_OK);

    assert(sfj_vault_ct_available() == 1);

    uint64_t vx[4], vy[4], vr[4], vs[4];
#if defined(__aarch64__)
    /* Before entering DIT scope: PSTATE.DIT bit 24 must be 0 and posture not ENFORCED. */
    assert(sfj_cpu_has_arm_dit() == 1);
    assert(sfj_arm_dit_is_active() == 0);
    assert(sfj_dit_posture() == SFJ_DIT_UNAVAILABLE);

    /* Explicit DIT scope: bit 24 == 1 before & after direct kernel, restored afterward. */
    uint64_t saved = sfj_arm_dit_enter();
    assert((saved & 1ULL) == 1ULL);
    assert(sfj_arm_dit_is_active() == 1);
    assert(sfj_dit_posture() == SFJ_DIT_ENFORCED);
    uint64_t tmp_xy[8];
    assert(SFJ_SCALAR_MUL_CT(tmp_xy, k, sfj_k1_ct_comb_table) == 1ULL);
    assert(sfj_arm_dit_is_active() == 1);
    sfj_arm_dit_leave(saved);
    assert(sfj_arm_dit_is_active() == 0);
    assert(sfj_dit_posture() == SFJ_DIT_UNAVAILABLE);
#endif

    /* Vault bridge calls: verify output parity, single-outer DIT transition count,
     * readback enforcement, and caller prior-state restoration on OK/RETRY/ERROR exits. */
#if defined(__aarch64__) && defined(SFJ_TEST_HOOKS)
    sfj_test_reset_dit_counters();
#endif
    assert(sfj_vault_scalar_mul_base_ct(SFJ_K1_ECDSA, vx, vy, k) == SFJ_OK);
    assert(memcmp(vx, ref_xy, 32U) == 0 && memcmp(vy, ref_xy + 4U, 32U) == 0);
#if defined(__aarch64__)
    assert(sfj_vault_last_dit_posture() == SFJ_DIT_ENFORCED);
    assert(sfj_arm_dit_is_active() == 0);
#ifdef SFJ_TEST_HOOKS
    assert(sfj_test_get_dit_enter_count() == 1ULL);
    assert(sfj_test_get_dit_leave_count() == 1ULL);
    sfj_test_reset_dit_counters();
#endif
#endif

    assert(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, vr, vs, d, k, z) == SFJ_OK);
    assert(memcmp(vr, ref_rs, 32U) == 0 && memcmp(vs, ref_rs + 4U, 32U) == 0);
#if defined(__aarch64__)
    assert(sfj_vault_last_dit_posture() == SFJ_DIT_ENFORCED);
    assert(sfj_arm_dit_is_active() == 0);
#ifdef SFJ_TEST_HOOKS
    assert(sfj_test_get_dit_enter_count() == 1ULL);
    assert(sfj_test_get_dit_leave_count() == 1ULL);

    /* Unsuccessful signing exit (k == 0 -> SFJ_RETRY): single outer DIT, restored to 0. */
    const uint64_t zero4[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    sfj_test_reset_dit_counters();
    assert(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, vr, vs, d, zero4, z) == SFJ_RETRY);
    assert((vr[0] | vr[1] | vr[2] | vr[3] | vs[0] | vs[1] | vs[2] | vs[3]) == 0ULL);
    assert(sfj_vault_last_dit_posture() == SFJ_DIT_ENFORCED);
    assert(sfj_arm_dit_is_active() == 0);
    assert(sfj_test_get_dit_enter_count() == 1ULL);
    assert(sfj_test_get_dit_leave_count() == 1ULL);

    /* Invalid curve_id error exit (A2-14): rejected before entering DIT,
     * sets SFJ_DIT_NOT_RUN ("not_run") posture and zeroes outputs. */
    for (int i = 0; i < 4; ++i) {
        vr[i] = 0xdeadbeefcafebabeULL ^ (uint64_t)i;
        vs[i] = 0x0badc0defeedfaceULL ^ (uint64_t)i;
        vx[i] = 0x1122334455667788ULL ^ (uint64_t)i;
        vy[i] = 0x99aabbccddeeff00ULL ^ (uint64_t)i;
    }
    sfj_test_reset_dit_counters();
    assert(sfj_vault_sign_core_ct(99U, vr, vs, d, k, z) == SFJ_ERROR);
    assert((vr[0] | vr[1] | vr[2] | vr[3] | vs[0] | vs[1] | vs[2] | vs[3]) == 0ULL);
    assert(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN);
    assert(strcmp(sfj_dit_posture_name(sfj_vault_last_dit_posture()), "not_run") == 0);
    assert(sfj_arm_dit_is_active() == 0);
    assert(sfj_test_get_dit_enter_count() == 0ULL);
    assert(sfj_test_get_dit_leave_count() == 0ULL);

    assert(sfj_vault_scalar_mul_base_ct(99U, vx, vy, k) == SFJ_ERROR);
    assert((vx[0] | vx[1] | vx[2] | vx[3] | vy[0] | vy[1] | vy[2] | vy[3]) == 0ULL);
    assert(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN);
    assert(sfj_test_get_dit_enter_count() == 0ULL);
    assert(sfj_test_get_dit_leave_count() == 0ULL);

    /* Caller already had PSTATE.DIT == 1: outer vault preserves prior DIT == 1 on OK and RETRY. */
    uint64_t caller_dit = sfj_arm_dit_enter();
    assert((caller_dit & 1ULL) == 1ULL && sfj_arm_dit_is_active() == 1);
    sfj_test_reset_dit_counters();
    assert(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, vr, vs, d, k, z) == SFJ_OK);
    assert(sfj_arm_dit_is_active() == 1);
    assert(sfj_test_get_dit_enter_count() == 1ULL);
    assert(sfj_test_get_dit_leave_count() == 1ULL);
    sfj_test_reset_dit_counters();
    assert(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, vr, vs, d, zero4, z) == SFJ_RETRY);
    assert(sfj_arm_dit_is_active() == 1);
    assert(sfj_test_get_dit_enter_count() == 1ULL);
    assert(sfj_test_get_dit_leave_count() == 1ULL);
    sfj_arm_dit_leave(caller_dit);
    assert(sfj_arm_dit_is_active() == 0);

    /* Standalone direct leaf entrypoints remain individually DIT-guarded (1 enter, 1 leave). */
    sfj_test_reset_dit_counters();
    assert(SFJ_SIGN_CORE_CT(ref_rs, d, k, z, sfj_k1_ct_comb_table) == (uint64_t)SFJ_OK);
    assert(sfj_arm_dit_is_active() == 0);
    assert(sfj_test_get_dit_enter_count() == 1ULL);
    assert(sfj_test_get_dit_leave_count() == 1ULL);

    /* Simulated HWCAP_DIT == 0 must disable the ARM64 CT accelerator cleanly (fallback -1). */
    sfj_test_set_arm_dit_override(0);
    assert(sfj_cpu_has_arm_dit() == 0);
    assert(sfj_vault_ct_available() == 0);
    assert(sfj_dit_posture() == SFJ_DIT_UNAVAILABLE);
    assert(sfj_arm_dit_is_active() == 0);
    assert(sfj_arm_dit_enter() == 0ULL);
    assert(sfj_vault_scalar_mul_base_ct(SFJ_K1_ECDSA, vx, vy, k) == -1);
    assert(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE);
    assert(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, vr, vs, d, k, z) == -1);
    assert(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE);
    sfj_test_set_arm_dit_override(-1);
    assert(sfj_cpu_has_arm_dit() == 1);
    assert(sfj_vault_ct_available() == 1);
#endif
#endif

    /* Explicit RFC 6979 KAT tests through sfj_vault_sign_core_ct for BOTH curves (A2-02)
     * plus verify_r_from_k == 0 negative control & argument-order swap guard. */
    {
        /* RFC 6979 Appendix A.2.5 key & SHA-256("sample") digest (d != k) */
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

        uint64_t kr[4], ks[4], pr[4], ps[4], swap_r[4], swap_s[4];
        assert(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, kr, ks, kat_d, kat_k, kat_z) == SFJ_OK);
        assert(memcmp(kr, kat_k1_r, 32U) == 0 && memcmp(ks, kat_k1_s, 32U) == 0);
        assert(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, pr, ps, kat_d, kat_k, kat_z) == SFJ_OK);
        assert(memcmp(pr, kat_p256_r, 32U) == 0 && memcmp(ps, kat_p256_s, 32U) == 0);

        /* Swapping (d, k) must yield different (r, s) on both curves (guards k1 vs P-256 order). */
        assert(sfj_vault_sign_core_ct(SFJ_K1_ECDSA, swap_r, swap_s, kat_k, kat_d, kat_z) == SFJ_OK);
        assert(memcmp(swap_r, kat_k1_r, 32U) != 0 && memcmp(swap_s, kat_k1_s, 32U) != 0);
        assert(sfj_vault_sign_core_ct(SFJ_P256_ECDSA, swap_r, swap_s, kat_k, kat_d, kat_z) == SFJ_OK);
        assert(memcmp(swap_r, kat_p256_r, 32U) != 0 && memcmp(swap_s, kat_p256_s, 32U) != 0);

        /* Negative control (A2-02): verify_r_from_k == 0 MUST return SFJ_ERROR with zeroed outputs. */
        for (int i = 0; i < 4; ++i) {
            kr[i] = 0xfeedface11111111ULL ^ (uint64_t)i;
            ks[i] = 0xdeadbeef22222222ULL ^ (uint64_t)i;
        }
        assert(sfj_vault_sign_s_checked_ct(SFJ_K1_ECDSA, kr, ks, kat_d, kat_k, kat_z, kat_k1_r, 0) == SFJ_ERROR);
        assert((kr[0] | kr[1] | kr[2] | kr[3] | ks[0] | ks[1] | ks[2] | ks[3]) == 0ULL);
        assert(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN);

        for (int i = 0; i < 4; ++i) {
            pr[i] = 0xfeedface33333333ULL ^ (uint64_t)i;
            ps[i] = 0xdeadbeef44444444ULL ^ (uint64_t)i;
        }
        assert(sfj_vault_sign_s_checked_ct(SFJ_P256_ECDSA, pr, ps, kat_d, kat_k, kat_z, kat_p256_r, 0) == SFJ_ERROR);
        assert((pr[0] | pr[1] | pr[2] | pr[3] | ps[0] | ps[1] | ps[2] | ps[3]) == 0ULL);
        assert(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN);

        /* Mismatched expected_r with verify_r_from_k == 1 MUST return SFJ_ERROR with zeroed outputs. */
        uint64_t bad_r[4] = { kat_k1_r[0] ^ 1ULL, kat_k1_r[1], kat_k1_r[2], kat_k1_r[3] };
        assert(sfj_vault_sign_s_checked_ct(SFJ_K1_ECDSA, kr, ks, kat_d, kat_k, kat_z, bad_r, 1) == SFJ_ERROR);
        assert((kr[0] | kr[1] | kr[2] | kr[3] | ks[0] | ks[1] | ks[2] | ks[3]) == 0ULL);

        /* Positive control: verify_r_from_k == 1 with exact expected_r succeeds for both curves. */
        assert(sfj_vault_sign_s_checked_ct(SFJ_K1_ECDSA, kr, ks, kat_d, kat_k, kat_z, kat_k1_r, 1) == SFJ_OK);
        assert(memcmp(kr, kat_k1_r, 32U) == 0 && memcmp(ks, kat_k1_s, 32U) == 0);
        assert(sfj_vault_sign_s_checked_ct(SFJ_P256_ECDSA, pr, ps, kat_d, kat_k, kat_z, kat_p256_r, 1) == SFJ_OK);
        assert(memcmp(pr, kat_p256_r, 32U) == 0 && memcmp(ps, kat_p256_s, 32U) == 0);

        /* Early curve-error return on x86_64 and aarch64 sets SFJ_DIT_NOT_RUN & zeroes outputs (A2-14). */
        for (int i = 0; i < 4; ++i) {
            kr[i] = 0xaaaa555511112222ULL;
            ks[i] = 0xbbbb666633334444ULL;
        }
        assert(sfj_vault_sign_core_ct(99U, kr, ks, kat_d, kat_k, kat_z) == SFJ_ERROR);
        assert((kr[0] | kr[1] | kr[2] | kr[3] | ks[0] | ks[1] | ks[2] | ks[3]) == 0ULL);
        assert(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN);
        assert(strcmp(sfj_dit_posture_name(sfj_vault_last_dit_posture()), "not_run") == 0);

        /* R1-02: Explicit 64-byte aligned workspace API parity, full in-DIT wipe verification
         * on OK/RETRY/ERROR exits, misaligned-ws rejection, and mlocked fallback pool check. */
        {
            sfj_arm64_sign_ws_t ws;
            uint64_t wx[4], wy[4], wr[4], ws_s[4];
            const uint64_t zero4_ws[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
            const uint8_t *ws_bytes = (const uint8_t *)&ws;
            uint8_t or_all;

#if defined(__linux__)
            assert(sfj_arm64_ws_pool_is_mlocked() == 1);
#endif
            memset(&ws, 0xA5, sizeof(ws));
            assert(sfj_vault_scalar_mul_base_ct_ws(SFJ_K1_ECDSA, wx, wy, k, &ws) == SFJ_OK);
            assert(memcmp(wx, ref_xy, 32U) == 0 && memcmp(wy, ref_xy + 4U, 32U) == 0);
            or_all = 0U;
            for (size_t i = 0U; i < sizeof(ws); ++i) { or_all |= ws_bytes[i]; }
            assert(or_all == 0U);

            memset(&ws, 0x5A, sizeof(ws));
            assert(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, wr, ws_s, kat_d, kat_k, kat_z, &ws) == SFJ_OK);
            assert(memcmp(wr, kat_k1_r, 32U) == 0 && memcmp(ws_s, kat_k1_s, 32U) == 0);
            or_all = 0U;
            for (size_t i = 0U; i < sizeof(ws); ++i) { or_all |= ws_bytes[i]; }
            assert(or_all == 0U);

            memset(&ws, 0xCC, sizeof(ws));
            assert(sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, wr, ws_s, kat_d, kat_k, kat_z, &ws) == SFJ_OK);
            assert(memcmp(wr, kat_p256_r, 32U) == 0 && memcmp(ws_s, kat_p256_s, 32U) == 0);
            or_all = 0U;
            for (size_t i = 0U; i < sizeof(ws); ++i) { or_all |= ws_bytes[i]; }
            assert(or_all == 0U);

            /* SFJ_RETRY exit must also wipe every byte of ws and zero outputs */
            memset(&ws, 0x3C, sizeof(ws));
            assert(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, wr, ws_s, kat_d, zero4_ws, kat_z, &ws) == SFJ_RETRY);
            assert((wr[0] | wr[1] | wr[2] | wr[3] | ws_s[0] | ws_s[1] | ws_s[2] | ws_s[3]) == 0ULL);
            or_all = 0U;
            for (size_t i = 0U; i < sizeof(ws); ++i) { or_all |= ws_bytes[i]; }
            assert(or_all == 0U);

            /* Misaligned workspace pointer must fail closed with SFJ_ERROR & SFJ_DIT_NOT_RUN */
            uint8_t raw_ws[sizeof(sfj_arm64_sign_ws_t) + 64U];
            memset(raw_ws, 0x77, sizeof(raw_ws));
            uintptr_t mis_addr = ((uintptr_t)raw_ws + 63U) & ~(uintptr_t)63U;
            mis_addr += 8U; /* strictly misaligned for 64-byte alignment */
            for (int i = 0; i < 4; ++i) { wr[i] = 0x1111ULL; ws_s[i] = 0x2222ULL; }
            assert(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, wr, ws_s, kat_d, kat_k, kat_z,
                                             (sfj_arm64_sign_ws_t *)mis_addr) == SFJ_ERROR);
            assert((wr[0] | wr[1] | wr[2] | wr[3] | ws_s[0] | ws_s[1] | ws_s[2] | ws_s[3]) == 0ULL);
            assert(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN);

            for (int i = 0; i < 4; ++i) { wx[i] = 0x3333ULL; wy[i] = 0x4444ULL; }
            assert(sfj_vault_scalar_mul_base_ct_ws(SFJ_K1_ECDSA, wx, wy, k,
                                                   (sfj_arm64_sign_ws_t *)mis_addr) == SFJ_ERROR);
            assert((wx[0] | wx[1] | wx[2] | wx[3] | wy[0] | wy[1] | wy[2] | wy[3]) == 0ULL);
            assert(sfj_vault_last_dit_posture() == SFJ_DIT_NOT_RUN);
        }
    }

    printf("PASS [k1 vault DIT guard, R1-02 locked workspace wipe/align, RFC 6979 KATs (k1+p256), A2-02/A2-14 & HWCAP_DIT=0 fallback]\n");
}

static void test_schnorr_xyzz_and_negated_batch(secp256k1_context *ctx)
{
#ifdef SFJ_TEST_HOOKS
    /* 1. Direct XYZZ self-addition test: sfb_xyzz_add(P, P) == 2P (G and 7*G). */
    const uint64_t k1[4] = { 1ULL, 0ULL, 0ULL, 0ULL };
    const uint64_t k2[4] = { 2ULL, 0ULL, 0ULL, 0ULL };
    const uint64_t k7[4] = { 7ULL, 0ULL, 0ULL, 0ULL };
    const uint64_t k14[4] = { 14ULL, 0ULL, 0ULL, 0ULL };
    uint64_t p1[8], p2[8], p7[8], p14[8];
    assert(SFJ_SCALAR_MUL_CT(p1, k1, sfj_k1_ct_comb_table) == 1ULL);
    assert(SFJ_SCALAR_MUL_CT(p2, k2, sfj_k1_ct_comb_table) == 1ULL);
    assert(SFJ_SCALAR_MUL_CT(p7, k7, sfj_k1_ct_comb_table) == 1ULL);
    assert(SFJ_SCALAR_MUL_CT(p14, k14, sfj_k1_ct_comb_table) == 1ULL);
    assert(sfj_test_sfb_xyzz_add_self(p1, p1 + 4U, p2, p2 + 4U) == 0);
    assert(sfj_test_sfb_xyzz_add_self(p7, p7 + 4U, p14, p14 + 4U) == 0);

    /* 1b. Precomputation table bounded-write & invalid-input negative controls (V032-H-012). */
    assert(sfj_test_sfb_qtable_error_controls(p1, p1 + 4U) == 0);
    assert(sfj_test_sfb_qtable_error_controls(p7, p7 + 4U) == 0);

    /* 1c. Chunk-level negative control: injected Q-table write failure returns explicit SFJ_ERROR. */
    {
        uint8_t k1_sk[32], k1_msg[32], k1_pk33[33], k1_sig64[64];
        rng_bytes(k1_sk, 32U);
        rng_bytes(k1_msg, 32U);
        k1_sk[0] &= 0x7fU;
        k1_sk[31] |= 1U;
        secp256k1_pubkey pk;
        assert(secp256k1_ec_pubkey_create(ctx, &pk, k1_sk) == 1);
        size_t pk_len = 33U;
        assert(secp256k1_ec_pubkey_serialize(ctx, k1_pk33, &pk_len, &pk, SECP256K1_EC_COMPRESSED) == 1);
        secp256k1_ecdsa_signature esig;
        assert(secp256k1_ecdsa_sign(ctx, &esig, k1_msg, k1_sk, NULL, NULL) == 1);
        assert(secp256k1_ecdsa_signature_serialize_compact(ctx, k1_sig64, &esig) == 1);

        uint8_t echunk[256];
        size_t eoff = 0U;
        const uint32_t item_len = (4U + 33U) + (4U + 32U) + (4U + 64U);
        store_le32_buf(echunk + eoff, item_len); eoff += 4U;
        store_le32_buf(echunk + eoff, 33U); eoff += 4U;
        memcpy(echunk + eoff, k1_pk33, 33U); eoff += 33U;
        store_le32_buf(echunk + eoff, 32U); eoff += 4U;
        memcpy(echunk + eoff, k1_msg, 32U); eoff += 32U;
        store_le32_buf(echunk + eoff, 64U); eoff += 4U;
        memcpy(echunk + eoff, k1_sig64, 64U); eoff += 64U;

        uint8_t est[1] = { 0xffU };
        sfj_test_sfb_set_qtable_write_fail_at(-1);
        assert(sfj_pub_verify_ecdsa_k1_chunk(echunk, (int32_t)eoff, 1,
                                             SFJ_BATCH_PROFILE_K1_CIP49, est) == SFJ_OK);
        assert(est[0] == (uint8_t)SFJ_BATCH_OK);

        est[0] = 0xffU;
        sfj_test_sfb_set_qtable_write_fail_at(2);
        assert(sfj_pub_verify_ecdsa_k1_chunk(echunk, (int32_t)eoff, 1,
                                             SFJ_BATCH_PROFILE_K1_CIP49, est) == SFJ_ERROR);
        sfj_test_sfb_set_qtable_write_fail_at(-1);
    }
    printf("PASS [sfb precomp Q-table bounded-write & invalid-input negative controls]\n");
#endif

    /* 2. 6-item (>= 4) BIP-340 Schnorr batch tests:
     *    a) 6 valid signatures -> all SFJ_BATCH_OK
     *    b) 6 negated-relation signatures s_i*G == -(R_i + e_i*P_i) (hits P+P in batch add!)
     *       -> all SFJ_BATCH_INVALID_SIG per index
     *    c) Mixed 6-item batch (even indices valid, odd indices negated) -> exact per-index verdicts */
    enum { N_BATCH = 6 };
    uint8_t pks[N_BATCH][32];
    uint8_t msgs[N_BATCH][32];
    uint8_t sigs_valid[N_BATCH][64];
    uint8_t sigs_neg[N_BATCH][64];

    for (int i = 0; i < N_BATCH; ++i) {
        uint8_t sk[32], aux[32];
        rng_bytes(sk, 32U);
        rng_bytes(aux, 32U);
        rng_bytes(msgs[i], 32U);
        sk[0] &= 0x7fU;
        sk[31] |= 1U;

        secp256k1_keypair kp;
        assert(secp256k1_keypair_create(ctx, &kp, sk) == 1);
        secp256k1_xonly_pubkey xpk;
        assert(secp256k1_keypair_xonly_pub(ctx, &xpk, NULL, &kp) == 1);
        assert(secp256k1_xonly_pubkey_serialize(ctx, pks[i], &xpk) == 1);
        assert(secp256k1_schnorrsig_sign32(ctx, sigs_valid[i], msgs[i], &kp, aux) == 1);
        assert(secp256k1_schnorrsig_verify(ctx, sigs_valid[i], msgs[i], 32U, &xpk) == 1);

        /* Negate s -> s_neg = n - s mod n so s_neg*G == -(R + e*P). */
        memcpy(sigs_neg[i], sigs_valid[i], 32U);
        uint64_t s_le[4], s_neg_le[4];
        be32_to_u64le(sigs_valid[i] + 32U, s_le);
        u256_sub_mod_n(s_neg_le, TEST_K1_N, s_le);
        u64le_to_be32(s_neg_le, sigs_neg[i] + 32U);
        assert(secp256k1_schnorrsig_verify(ctx, sigs_neg[i], msgs[i], 32U, &xpk) == 0);
    }

    uint8_t chunk[N_BATCH * 256];
    uint8_t status[N_BATCH];
    size_t off = 0U;

    /* 2a: All 6 valid -> SFJ_BATCH_OK */
    for (int i = 0; i < N_BATCH; ++i) {
        off = append_bip340_item(chunk, off, pks[i], msgs[i], sigs_valid[i]);
    }
    memset(status, 0xff, sizeof(status));
    assert(sfj_pub_verify_bip340_chunk(chunk, (int32_t)off, N_BATCH, SFJ_BATCH_FLAG_NONE, status) == SFJ_OK);
    for (int i = 0; i < N_BATCH; ++i) {
        assert(status[i] == (uint8_t)SFJ_BATCH_OK);
    }

    /* 2b: All 6 negated-relation -> SFJ_BATCH_INVALID_SIG per index */
    off = 0U;
    for (int i = 0; i < N_BATCH; ++i) {
        off = append_bip340_item(chunk, off, pks[i], msgs[i], sigs_neg[i]);
    }
    memset(status, 0xff, sizeof(status));
    assert(sfj_pub_verify_bip340_chunk(chunk, (int32_t)off, N_BATCH, SFJ_BATCH_FLAG_NONE, status) == SFJ_OK);
    for (int i = 0; i < N_BATCH; ++i) {
        assert(status[i] == (uint8_t)SFJ_BATCH_INVALID_SIG);
    }

    /* 2c: Mixed batch (even valid, odd negated) -> exact per-index verdicts */
    off = 0U;
    for (int i = 0; i < N_BATCH; ++i) {
        off = append_bip340_item(chunk, off, pks[i], msgs[i],
                                 (i & 1) ? sigs_neg[i] : sigs_valid[i]);
    }
    memset(status, 0xff, sizeof(status));
    assert(sfj_pub_verify_bip340_chunk(chunk, (int32_t)off, N_BATCH, SFJ_BATCH_FLAG_NONE, status) == SFJ_OK);
    for (int i = 0; i < N_BATCH; ++i) {
        assert(status[i] == (uint8_t)((i & 1) ? SFJ_BATCH_INVALID_SIG : SFJ_BATCH_OK));
    }

    printf("PASS [sfb_xyzz_add(P,P)==2P & 6-item negated-relation BIP-340 Schnorr batch]\n");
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

    test_vault_dit_and_fallback();
    test_schnorr_xyzz_and_negated_batch(ctx);
    test_edge_cases(ctx);
    test_10k_differential(ctx);
    run_benchmarks(ctx);

    secp256k1_context_destroy(ctx);
    return 0;
}
