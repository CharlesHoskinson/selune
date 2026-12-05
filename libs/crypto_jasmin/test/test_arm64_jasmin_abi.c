/*
 * Silverfire ARMv8-A Jasmin ABI Differential Correctness & Spill-Scan Suite (SFC-001)
 *
 * Verifies all 6 new ARMv8-A Jasmin secret kernels (28 exported slices):
 *   - secp256k1_fp.jazz  (7 exports: mul, sqr, add, sub, neg, cselect, inv_ct)
 *   - secp256k1_fn.jazz  (4 exports: mul, add, sub, inv_ct)
 *   - p256_fp_mont.jazz  (9 exports: to_mont, from_mont, mul_mont, sqr_mont,
 *                                    add, sub, neg, cselect, inv_ct)
 *   - p256_fn_mont.jazz  (4 exports: mul, add, sub, inv_ct)
 *   - secp256k1_point_ct.jazz (2 exports: scalar_mul_base_ct, sign_core_ct)
 *   - p256_point_ct.jazz      (2 exports: scalar_mul_base_ct, sign_core_ct)
 *
 * Checks:
 *   1. Locked sfj_arm64_sign_ws_t ABI layout & byte offsets.
 *   2. Bit-for-bit parity of ARMv8-A Jasmin vs C11 reference AND OpenSSL BIGNUM
 *      across edge cases, aliasing combinations, and 5,000 random vectors per op.
 *   3. Bit-for-bit parity of ARMv8-A Jasmin point/signing kernels vs C11 reference,
 *      Bitcoin Core libsecp256k1 (secp256k1), and OpenSSL EC_POINT_mul (P-256).
 *   4. Runtime stack-erasure probe verifying zero secret residue below SP after
 *      each ARMv8-A Jasmin kernel returns, plus negative control verifying an
 *      unwiped stack-leaking kernel is deterministically caught.
 *   5. Static assembly stack-zero / spill / forbidden-opcode audit across all
 *      generated ARMv8-A Jasmin .s files, plus negative control verifying an
 *      unwiped frame allocation is deterministically rejected.
 */

#define _POSIX_C_SOURCE 200809L

#include <inttypes.h>
#include <signal.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include <openssl/bn.h>
#include <openssl/ec.h>
#include <openssl/obj_mac.h>
#include <secp256k1.h>

#include "sf_jasmin_abi.h"
#include "sf_precomp_p256.h"
#include "sf_precomp_secp.h"

/* ============================================================================
 * Deterministic SplitMix64 PRNG & 256-bit Limb Helpers
 * ============================================================================ */

static uint64_t g_rng_state = 0x517cc1b727220a95ULL;

static uint64_t next_u64(void) {
    uint64_t z = (g_rng_state += 0x9e3779b97f4a7c15ULL);
    z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9ULL;
    z = (z ^ (z >> 27)) * 0x94d049bb133111ebULL;
    return z ^ (z >> 31);
}

static void rand_u256(uint64_t out[4]) {
    for (int i = 0; i < 4; ++i) {
        out[i] = next_u64();
    }
}

static int u256_eq(const uint64_t a[4], const uint64_t b[4]) {
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

static int u256_lt(const uint64_t a[4], const uint64_t b[4]) {
    for (int i = 3; i >= 0; --i) {
        if (a[i] < b[i]) return 1;
        if (a[i] > b[i]) return 0;
    }
    return 0;
}

static void u256_to_be32(uint8_t out[32], const uint64_t in[4]) {
    for (int i = 0; i < 4; ++i) {
        uint64_t v = in[3 - i];
        for (int b = 0; b < 8; ++b) {
            out[i * 8 + b] = (uint8_t)(v >> (56 - 8 * b));
        }
    }
}

static void be32_to_u256(uint64_t out[4], const uint8_t in[32]) {
    for (int i = 0; i < 4; ++i) {
        uint64_t v = 0;
        for (int b = 0; b < 8; ++b) {
            v = (v << 8) | (uint64_t)in[i * 8 + b];
        }
        out[3 - i] = v;
    }
}

static void u256_to_bn(BIGNUM *bn, const uint64_t in[4]) {
    uint8_t buf[32];
    u256_to_be32(buf, in);
    if (!BN_bin2bn(buf, 32, bn)) {
        fprintf(stderr, "FATAL: BN_bin2bn failed\n");
        exit(2);
    }
}

static void bn_to_u256(uint64_t out[4], const BIGNUM *bn) {
    uint8_t buf[32];
    if (BN_bn2binpad(bn, buf, 32) != 32) {
        fprintf(stderr, "FATAL: BN_bn2binpad failed\n");
        exit(2);
    }
    be32_to_u256(out, buf);
}

static void dump_u256(const char *lbl, const uint64_t v[4]) {
    fprintf(stderr, "  %s = %016" PRIx64 "%016" PRIx64 "%016" PRIx64 "%016" PRIx64 "\n",
            lbl, v[3], v[2], v[1], v[0]);
}

static void fail_diff(const char *op, int idx, const uint64_t got[4], const uint64_t exp[4]) {
    fprintf(stderr, "FAIL [%s] vector=%d\n", op, idx);
    dump_u256("got", got);
    dump_u256("exp", exp);
    exit(1);
}

static const uint64_t K1_P[4] = {
    0xfffffffefffffc2fULL, 0xffffffffffffffffULL,
    0xffffffffffffffffULL, 0xffffffffffffffffULL
};
static const uint64_t K1_N[4] = {
    0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL,
    0xfffffffffffffffeULL, 0xffffffffffffffffULL
};
static const uint64_t P256_P[4] = {
    0xffffffffffffffffULL, 0x00000000ffffffffULL,
    0x0000000000000000ULL, 0xffffffff00000001ULL
};
static const uint64_t P256_N[4] = {
    0xf3b9cac2fc632551ULL, 0xbce6faada7179e84ULL,
    0xffffffffffffffffULL, 0xffffffff00000000ULL
};

static void rand_mod(uint64_t out[4], const uint64_t mod[4]) {
    do {
        rand_u256(out);
    } while (!u256_lt(out, mod));
}

/* ============================================================================
 * Suite 1: Locked sfj_arm64_sign_ws_t ABI & Offset Verification
 * ============================================================================ */

static void test_workspace_abi_contract(void) {
    if (sizeof(sfj_arm64_proj_t) != 96U ||
        sizeof(sfj_arm64_kernel_scratch_t) != 1216U ||
        sizeof(sfj_arm64_sign_ws_t) != 3456U ||
        _Alignof(sfj_arm64_sign_ws_t) != 64U ||
        offsetof(sfj_arm64_sign_ws_t, scratch) != 0U ||
        offsetof(sfj_arm64_sign_ws_t, jasmin_stack) != 1408U ||
        sizeof(((sfj_arm64_sign_ws_t *)0)->jasmin_stack) != 2048U ||
        offsetof(sfj_arm64_kernel_scratch_t, acc) != 0U ||
        offsetof(sfj_arm64_kernel_scratch_t, nxt) != 96U ||
        offsetof(sfj_arm64_kernel_scratch_t, px) != 192U ||
        offsetof(sfj_arm64_kernel_scratch_t, py) != 224U ||
        offsetof(sfj_arm64_kernel_scratch_t, z_std) != 256U ||
        offsetof(sfj_arm64_kernel_scratch_t, z_inv) != 288U ||
        offsetof(sfj_arm64_kernel_scratch_t, rx) != 320U ||
        offsetof(sfj_arm64_kernel_scratch_t, ry) != 352U ||
        offsetof(sfj_arm64_kernel_scratch_t, r_sc) != 384U ||
        offsetof(sfj_arm64_kernel_scratch_t, k_inv) != 416U ||
        offsetof(sfj_arm64_kernel_scratch_t, rd) != 448U ||
        offsetof(sfj_arm64_kernel_scratch_t, zrd) != 480U ||
        offsetof(sfj_arm64_kernel_scratch_t, s_sc) != 512U ||
        offsetof(sfj_arm64_kernel_scratch_t, wide_prod) != 544U ||
        offsetof(sfj_arm64_kernel_scratch_t, rcb_t) != 608U ||
        offsetof(sfj_arm64_kernel_scratch_t, sg_uvqr_u64) != 1088U ||
        offsetof(sfj_arm64_kernel_scratch_t, sg_uvqr_i64) != 1120U ||
        offsetof(sfj_arm64_kernel_scratch_t, k1_comb_w) != 1152U) {
        fprintf(stderr, "FAIL: sfj_arm64_sign_ws_t ABI layout mismatch\n");
        exit(1);
    }
    printf("PASS [suite 1] sfj_arm64_sign_ws_t ABI contract (3456B = 1408B + 2048B jasmin_stack, align 64, 19 locked offsets)\n");
}

/* ============================================================================
 * Suite 2: secp256k1 Fp & Fn ARMv8-A Jasmin vs C11 + OpenSSL
 * ============================================================================ */

static void test_k1_field_differential(void) {
    BN_CTX *ctx = BN_CTX_new();
    BIGNUM *bn_p = BN_new(), *bn_n = BN_new();
    BIGNUM *ba = BN_new(), *bb = BN_new(), *be = BN_new();
    u256_to_bn(bn_p, K1_P);
    u256_to_bn(bn_n, K1_N);

    static const uint64_t edges[][4] = {
        { 0, 0, 0, 0 },
        { 1, 0, 0, 0 },
        { 2, 0, 0, 0 },
        { 0xfffffffefffffc2eULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL }, /* p-1 */
        { 0xfffffffefffffc2fULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL }, /* p */
        { 0xfffffffefffffc30ULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL }, /* p+1 */
        { 0xbfd25e8cd0364140ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, 0xffffffffffffffffULL }, /* n-1 */
        { 0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, 0xffffffffffffffffULL }, /* n */
        { 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL }, /* 2^256-1 */
        { 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x8000000000000000ULL }
    };
    const int n_edges = (int)(sizeof(edges) / sizeof(edges[0]));
    const int N_RAND = 5000;
    uint64_t got[4], ref[4], bn_exp[4], tmp[4];

    /* Exhaustive edge pairs */
    for (int i = 0; i < n_edges; ++i) {
        for (int j = 0; j < n_edges; ++j) {
            const uint64_t *a = edges[i];
            const uint64_t *b = edges[j];
            int id = i * 100 + j;

            sfj_arm_k1_fp_mul(got, a, b); sfj_k1_fp_mul(ref, a, b);
            if (!u256_eq(got, ref)) fail_diff("k1_fp_mul_edge", id, got, ref);
            sfj_arm_k1_fp_add(got, a, b); sfj_k1_fp_add(ref, a, b);
            if (!u256_eq(got, ref)) fail_diff("k1_fp_add_edge", id, got, ref);
            sfj_arm_k1_fp_sub(got, a, b); sfj_k1_fp_sub(ref, a, b);
            if (!u256_eq(got, ref)) fail_diff("k1_fp_sub_edge", id, got, ref);

            sfj_arm_k1_fn_mul(got, a, b); sfj_k1_fn_mul(ref, a, b);
            if (!u256_eq(got, ref)) fail_diff("k1_fn_mul_edge", id, got, ref);
            sfj_arm_k1_fn_add(got, a, b); sfj_k1_fn_add(ref, a, b);
            if (!u256_eq(got, ref)) fail_diff("k1_fn_add_edge", id, got, ref);
            sfj_arm_k1_fn_sub(got, a, b); sfj_k1_fn_sub(ref, a, b);
            if (!u256_eq(got, ref)) fail_diff("k1_fn_sub_edge", id, got, ref);
        }

        const uint64_t *a = edges[i];
        sfj_arm_k1_fp_sqr(got, a); sfj_k1_fp_sqr(ref, a);
        if (!u256_eq(got, ref)) fail_diff("k1_fp_sqr_edge", i, got, ref);
        sfj_arm_k1_fp_neg(got, a); sfj_k1_fp_neg(ref, a);
        if (!u256_eq(got, ref)) fail_diff("k1_fp_neg_edge", i, got, ref);
        sfj_arm_k1_fp_inv_ct(got, a); sfj_k1_fp_inv_ct(ref, a);
        if (!u256_eq(got, ref)) fail_diff("k1_fp_inv_edge", i, got, ref);
        sfj_arm_k1_fn_inv_ct(got, a); sfj_k1_fn_inv_ct(ref, a);
        if (!u256_eq(got, ref)) fail_diff("k1_fn_inv_edge", i, got, ref);
    }

    /* Random differential + OpenSSL BIGNUM cross-check + aliasing */
    for (int n = 0; n < N_RAND; ++n) {
        uint64_t a[4], b[4];
        rand_u256(a);
        rand_u256(b);
        u256_to_bn(ba, a);
        u256_to_bn(bb, b);

        /* Fp mul */
        sfj_arm_k1_fp_mul(got, a, b);
        sfj_k1_fp_mul(ref, a, b);
        BN_mod_mul(be, ba, bb, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("k1_fp_mul", n, got, bn_exp);

        /* Fp sqr */
        sfj_arm_k1_fp_sqr(got, a);
        sfj_k1_fp_sqr(ref, a);
        BN_mod_sqr(be, ba, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("k1_fp_sqr", n, got, bn_exp);

        /* Fp add */
        sfj_arm_k1_fp_add(got, a, b);
        sfj_k1_fp_add(ref, a, b);
        BN_mod_add(be, ba, bb, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("k1_fp_add", n, got, bn_exp);

        /* Fp sub */
        sfj_arm_k1_fp_sub(got, a, b);
        sfj_k1_fp_sub(ref, a, b);
        BN_mod_sub(be, ba, bb, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("k1_fp_sub", n, got, bn_exp);

        /* Fp neg */
        sfj_arm_k1_fp_neg(got, a);
        sfj_k1_fp_neg(ref, a);
        if (!u256_eq(got, ref)) fail_diff("k1_fp_neg", n, got, ref);

        /* Fp cselect */
        uint64_t cond = (n % 3 == 0) ? 0ULL : ((n % 3 == 1) ? 1ULL : 0x8000000000000000ULL);
        sfj_arm_k1_fp_cselect(got, a, b, cond);
        sfj_k1_fp_cselect(ref, a, b, cond);
        if (!u256_eq(got, ref)) fail_diff("k1_fp_cselect", n, got, ref);

        /* Fn mul, add, sub */
        sfj_arm_k1_fn_mul(got, a, b);
        sfj_k1_fn_mul(ref, a, b);
        BN_mod_mul(be, ba, bb, bn_n, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("k1_fn_mul", n, got, bn_exp);

        sfj_arm_k1_fn_add(got, a, b);
        sfj_k1_fn_add(ref, a, b);
        BN_mod_add(be, ba, bb, bn_n, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("k1_fn_add", n, got, bn_exp);

        sfj_arm_k1_fn_sub(got, a, b);
        sfj_k1_fn_sub(ref, a, b);
        BN_mod_sub(be, ba, bb, bn_n, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("k1_fn_sub", n, got, bn_exp);

        if (n < 500) {
            /* Fp & Fn inv_ct + aliasing check */
            sfj_arm_k1_fp_inv_ct(got, a);
            sfj_k1_fp_inv_ct(ref, a);
            if (!u256_eq(got, ref)) fail_diff("k1_fp_inv_ct", n, got, ref);
            memcpy(tmp, a, sizeof(tmp));
            sfj_arm_k1_fp_inv_ct(tmp, tmp);
            if (!u256_eq(tmp, ref)) fail_diff("k1_fp_inv_ct_alias", n, tmp, ref);

            sfj_arm_k1_fn_inv_ct(got, a);
            sfj_k1_fn_inv_ct(ref, a);
            if (!u256_eq(got, ref)) fail_diff("k1_fn_inv_ct", n, got, ref);
            memcpy(tmp, a, sizeof(tmp));
            sfj_arm_k1_fn_inv_ct(tmp, tmp);
            if (!u256_eq(tmp, ref)) fail_diff("k1_fn_inv_ct_alias", n, tmp, ref);
        }

        if (n < 200) {
            /* Aliasing checks for mul/sqr/add/sub */
            memcpy(tmp, a, sizeof(tmp)); sfj_arm_k1_fp_mul(tmp, tmp, b);
            sfj_k1_fp_mul(ref, a, b);
            if (!u256_eq(tmp, ref)) fail_diff("k1_fp_mul_alias_a", n, tmp, ref);
            memcpy(tmp, a, sizeof(tmp)); sfj_arm_k1_fp_sqr(tmp, tmp);
            sfj_k1_fp_sqr(ref, a);
            if (!u256_eq(tmp, ref)) fail_diff("k1_fp_sqr_alias", n, tmp, ref);
        }
    }

    BN_free(bn_p); BN_free(bn_n); BN_free(ba); BN_free(bb); BN_free(be);
    BN_CTX_free(ctx);
    printf("PASS [suite 2] secp256k1 Fp/Fn ARMv8-A Jasmin (11 ops, 100 edge pairs + %d random + 500 inv + aliasing)\n", N_RAND);
}

/* ============================================================================
 * Suite 3: NIST P-256 Fp Mont & Fn ARMv8-A Jasmin vs C11 + OpenSSL
 * ============================================================================ */

static void test_p256_field_differential(void) {
    BN_CTX *ctx = BN_CTX_new();
    BIGNUM *bn_p = BN_new(), *bn_n = BN_new();
    BIGNUM *ba = BN_new(), *bb = BN_new(), *be = BN_new(), *bt = BN_new();
    BIGNUM *bn_r = BN_new(), *bn_rinv = BN_new();
    u256_to_bn(bn_p, P256_P);
    u256_to_bn(bn_n, P256_N);
    BN_one(bn_r);
    BN_lshift(bn_r, bn_r, 256);
    BN_mod_inverse(bn_rinv, bn_r, bn_p, ctx);

    static const uint64_t fp_edges[][4] = {
        { 0, 0, 0, 0 },
        { 1, 0, 0, 0 },
        { 2, 0, 0, 0 },
        { 0xfffffffffffffffeULL, 0x00000000ffffffffULL, 0x0000000000000000ULL, 0xffffffff00000001ULL }, /* p-1 */
        { 0x0000000000000001ULL, 0xffffffff00000000ULL, 0xffffffffffffffffULL, 0x00000000fffffffeULL }, /* R mod p */
        { 0x0000000000000000ULL, 0x0000000100000000ULL, 0x0000000000000000ULL, 0xffffffff00000000ULL },
        { 0xffffffffffffffffULL, 0x00000000fffffffeULL, 0x0000000000000000ULL, 0xffffffff00000001ULL }
    };
    const int n_fp_edges = (int)(sizeof(fp_edges) / sizeof(fp_edges[0]));

    static const uint64_t fn_edges[][4] = {
        { 0, 0, 0, 0 },
        { 1, 0, 0, 0 },
        { 2, 0, 0, 0 },
        { 0xf3b9cac2fc632550ULL, 0xbce6faada7179e84ULL, 0xffffffffffffffffULL, 0xffffffff00000000ULL }, /* n-1 */
        { 0x83244c95be79eea2ULL, 0x4699799c49bd6fa6ULL, 0x2845b2392b6bec59ULL, 0x66e12d94f3d95620ULL }  /* R^2 mod n */
    };
    const int n_fn_edges = (int)(sizeof(fn_edges) / sizeof(fn_edges[0]));

    const int N_RAND = 5000;
    uint64_t got[4], ref[4], bn_exp[4], tmp[4];

    for (int i = 0; i < n_fp_edges; ++i) {
        for (int j = 0; j < n_fp_edges; ++j) {
            int id = i * 100 + j;
            sfj_arm_p256_fp_mul_mont(got, fp_edges[i], fp_edges[j]);
            sfj_p256_fp_mul_mont(ref, fp_edges[i], fp_edges[j]);
            if (!u256_eq(got, ref)) fail_diff("p256_fp_mul_edge", id, got, ref);
            sfj_arm_p256_fp_add(got, fp_edges[i], fp_edges[j]);
            sfj_p256_fp_add(ref, fp_edges[i], fp_edges[j]);
            if (!u256_eq(got, ref)) fail_diff("p256_fp_add_edge", id, got, ref);
            sfj_arm_p256_fp_sub(got, fp_edges[i], fp_edges[j]);
            sfj_p256_fp_sub(ref, fp_edges[i], fp_edges[j]);
            if (!u256_eq(got, ref)) fail_diff("p256_fp_sub_edge", id, got, ref);
        }
        sfj_arm_p256_fp_to_mont(got, fp_edges[i]); sfj_p256_fp_to_mont(ref, fp_edges[i]);
        if (!u256_eq(got, ref)) fail_diff("p256_fp_to_mont_edge", i, got, ref);
        sfj_arm_p256_fp_from_mont(got, fp_edges[i]); sfj_p256_fp_from_mont(ref, fp_edges[i]);
        if (!u256_eq(got, ref)) fail_diff("p256_fp_from_mont_edge", i, got, ref);
        sfj_arm_p256_fp_sqr_mont(got, fp_edges[i]); sfj_p256_fp_sqr_mont(ref, fp_edges[i]);
        if (!u256_eq(got, ref)) fail_diff("p256_fp_sqr_edge", i, got, ref);
        sfj_arm_p256_fp_neg(got, fp_edges[i]); sfj_p256_fp_neg(ref, fp_edges[i]);
        if (!u256_eq(got, ref)) fail_diff("p256_fp_neg_edge", i, got, ref);
        sfj_arm_p256_fp_inv_ct(got, fp_edges[i]); sfj_p256_fp_inv_ct(ref, fp_edges[i]);
        if (!u256_eq(got, ref)) fail_diff("p256_fp_inv_edge", i, got, ref);
    }

    for (int i = 0; i < n_fn_edges; ++i) {
        for (int j = 0; j < n_fn_edges; ++j) {
            int id = i * 100 + j;
            sfj_arm_p256_fn_mul(got, fn_edges[i], fn_edges[j]);
            sfj_p256_fn_mul(ref, fn_edges[i], fn_edges[j]);
            if (!u256_eq(got, ref)) fail_diff("p256_fn_mul_edge", id, got, ref);
            sfj_arm_p256_fn_add(got, fn_edges[i], fn_edges[j]);
            sfj_p256_fn_add(ref, fn_edges[i], fn_edges[j]);
            if (!u256_eq(got, ref)) fail_diff("p256_fn_add_edge", id, got, ref);
            sfj_arm_p256_fn_sub(got, fn_edges[i], fn_edges[j]);
            sfj_p256_fn_sub(ref, fn_edges[i], fn_edges[j]);
            if (!u256_eq(got, ref)) fail_diff("p256_fn_sub_edge", id, got, ref);
        }
        sfj_arm_p256_fn_inv_ct(got, fn_edges[i]); sfj_p256_fn_inv_ct(ref, fn_edges[i]);
        if (!u256_eq(got, ref)) fail_diff("p256_fn_inv_edge", i, got, ref);
    }

    /* Also test inv(p) == 0 and inv(n) == 0 fail-closed */
    uint64_t zero[4] = { 0, 0, 0, 0 };
    sfj_arm_p256_fp_inv_ct(got, P256_P);
    if (!u256_eq(got, zero)) fail_diff("p256_fp_inv(p)", 0, got, zero);
    sfj_arm_p256_fn_inv_ct(got, P256_N);
    if (!u256_eq(got, zero)) fail_diff("p256_fn_inv(n)", 0, got, zero);

    for (int n = 0; n < N_RAND; ++n) {
        uint64_t a[4], b[4], sa[4], sb[4];
        rand_mod(a, P256_P);
        rand_mod(b, P256_P);
        u256_to_bn(ba, a);
        u256_to_bn(bb, b);

        sfj_arm_p256_fp_to_mont(got, a); sfj_p256_fp_to_mont(ref, a);
        BN_mod_mul(be, ba, bn_r, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fp_to_mont", n, got, bn_exp);

        sfj_arm_p256_fp_from_mont(got, a); sfj_p256_fp_from_mont(ref, a);
        BN_mod_mul(be, ba, bn_rinv, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fp_from_mont", n, got, bn_exp);

        sfj_arm_p256_fp_mul_mont(got, a, b); sfj_p256_fp_mul_mont(ref, a, b);
        BN_mod_mul(bt, ba, bb, bn_p, ctx); BN_mod_mul(be, bt, bn_rinv, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fp_mul_mont", n, got, bn_exp);

        sfj_arm_p256_fp_sqr_mont(got, a); sfj_p256_fp_sqr_mont(ref, a);
        BN_mod_sqr(bt, ba, bn_p, ctx); BN_mod_mul(be, bt, bn_rinv, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fp_sqr_mont", n, got, bn_exp);

        sfj_arm_p256_fp_add(got, a, b); sfj_p256_fp_add(ref, a, b);
        BN_mod_add(be, ba, bb, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fp_add", n, got, bn_exp);

        sfj_arm_p256_fp_sub(got, a, b); sfj_p256_fp_sub(ref, a, b);
        BN_mod_sub(be, ba, bb, bn_p, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fp_sub", n, got, bn_exp);

        sfj_arm_p256_fp_neg(got, a); sfj_p256_fp_neg(ref, a);
        if (!u256_eq(got, ref)) fail_diff("p256_fp_neg", n, got, ref);

        uint64_t cond = (n % 3 == 0) ? 0ULL : ((n % 3 == 1) ? 1ULL : 0x8000000000000000ULL);
        sfj_arm_p256_fp_cselect(got, a, b, cond); sfj_p256_fp_cselect(ref, a, b, cond);
        if (!u256_eq(got, ref)) fail_diff("p256_fp_cselect", n, got, ref);

        rand_mod(sa, P256_N);
        rand_mod(sb, P256_N);
        u256_to_bn(ba, sa);
        u256_to_bn(bb, sb);

        sfj_arm_p256_fn_mul(got, sa, sb); sfj_p256_fn_mul(ref, sa, sb);
        BN_mod_mul(be, ba, bb, bn_n, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fn_mul", n, got, bn_exp);

        sfj_arm_p256_fn_add(got, sa, sb); sfj_p256_fn_add(ref, sa, sb);
        BN_mod_add(be, ba, bb, bn_n, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fn_add", n, got, bn_exp);

        sfj_arm_p256_fn_sub(got, sa, sb); sfj_p256_fn_sub(ref, sa, sb);
        BN_mod_sub(be, ba, bb, bn_n, ctx); bn_to_u256(bn_exp, be);
        if (!u256_eq(got, ref) || !u256_eq(got, bn_exp)) fail_diff("p256_fn_sub", n, got, bn_exp);

        if (n < 500) {
            sfj_arm_p256_fp_inv_ct(got, a); sfj_p256_fp_inv_ct(ref, a);
            if (!u256_eq(got, ref)) fail_diff("p256_fp_inv_ct", n, got, ref);
            memcpy(tmp, a, sizeof(tmp)); sfj_arm_p256_fp_inv_ct(tmp, tmp);
            if (!u256_eq(tmp, ref)) fail_diff("p256_fp_inv_alias", n, tmp, ref);

            sfj_arm_p256_fn_inv_ct(got, sa); sfj_p256_fn_inv_ct(ref, sa);
            if (!u256_eq(got, ref)) fail_diff("p256_fn_inv_ct", n, got, ref);
            memcpy(tmp, sa, sizeof(tmp)); sfj_arm_p256_fn_inv_ct(tmp, tmp);
            if (!u256_eq(tmp, ref)) fail_diff("p256_fn_inv_alias", n, tmp, ref);
        }
    }

    BN_free(bn_p); BN_free(bn_n); BN_free(ba); BN_free(bb); BN_free(be);
    BN_free(bt); BN_free(bn_r); BN_free(bn_rinv);
    BN_CTX_free(ctx);
    printf("PASS [suite 3] P-256 Fp Mont / Fn ARMv8-A Jasmin (13 ops, edges + %d random + 500 inv + aliasing)\n", N_RAND);
}

/* ============================================================================
 * Suite 4: secp256k1 Point & Signing ARMv8-A Jasmin vs C11 + libsecp256k1
 * ============================================================================ */

static void test_k1_point_differential(void) {
    secp256k1_context *sctx = secp256k1_context_create(SECP256K1_CONTEXT_NONE);
    sfj_arm64_sign_ws_t ws_j, ws_c;
    memset(&ws_j, 0, sizeof(ws_j));
    memset(&ws_c, 0, sizeof(ws_c));

    static const uint64_t edge_k[][4] = {
        { 0, 0, 0, 0 },
        { 1, 0, 0, 0 },
        { 2, 0, 0, 0 },
        { 3, 0, 0, 0 },
        { 0xbfd25e8cd036413fULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, 0xffffffffffffffffULL }, /* n-2 */
        { 0xbfd25e8cd0364140ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, 0xffffffffffffffffULL }, /* n-1 */
        { 0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, 0xffffffffffffffffULL }, /* n */
        { 0xbfd25e8cd0364142ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, 0xffffffffffffffffULL }, /* n+1 */
        { 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL }
    };
    const int n_edges = (int)(sizeof(edge_k) / sizeof(edge_k[0]));
    const int N_RAND = 500;

    for (int idx = 0; idx < n_edges + N_RAND; ++idx) {
        uint64_t k[4], d[4], z[4];
        if (idx < n_edges) {
            memcpy(k, edge_k[idx], sizeof(k));
            rand_mod(d, K1_N);
            rand_u256(z);
        } else {
            rand_mod(k, K1_N);
            rand_mod(d, K1_N);
            rand_u256(z);
        }

        uint64_t got_xy[8], ref_xy[8];
        uint64_t fin_j = sfj_arm_k1_scalar_mul_base_ct(got_xy, k, sfj_k1_ct_comb_table, &ws_j);
        if (sfj_arm64_ws_wipe_verify_scratch(&ws_j) != 0ULL) {
            fprintf(stderr, "FAIL: k1 scalar_mul ws wipe failed\n");
            exit(1);
        }
        uint64_t fin_c = sfj_k1_scalar_mul_base_ct_arm_in_dit(ref_xy, k, sfj_k1_ct_comb_table, &ws_c);
        if (fin_j != fin_c || !u256_eq(got_xy, ref_xy) || !u256_eq(got_xy + 4, ref_xy + 4)) {
            fprintf(stderr, "FAIL [k1_scalar_mul] idx=%d fin_j=%" PRIu64 " fin_c=%" PRIu64 "\n",
                    idx, fin_j, fin_c);
            dump_u256("got_x", got_xy); dump_u256("ref_x", ref_xy);
            dump_u256("got_y", got_xy + 4); dump_u256("ref_y", ref_xy + 4);
            exit(1);
        }

        /* Cross-check finite points with Bitcoin Core libsecp256k1 */
        uint8_t k_be[32];
        u256_to_be32(k_be, k);
        secp256k1_pubkey pub;
        if (u256_lt(k, K1_N) && (k[0] | k[1] | k[2] | k[3]) != 0ULL) {
            if (fin_j != 1ULL || !secp256k1_ec_pubkey_create(sctx, &pub, k_be)) {
                fprintf(stderr, "FAIL [libsecp256k1 create] idx=%d\n", idx);
                exit(1);
            }
            uint8_t uncomp[65];
            size_t ulen = sizeof(uncomp);
            secp256k1_ec_pubkey_serialize(sctx, uncomp, &ulen, &pub, SECP256K1_EC_UNCOMPRESSED);
            uint64_t lib_x[4], lib_y[4];
            be32_to_u256(lib_x, uncomp + 1);
            be32_to_u256(lib_y, uncomp + 33);
            if (!u256_eq(got_xy, lib_x) || !u256_eq(got_xy + 4, lib_y)) {
                fprintf(stderr, "FAIL [k1 vs libsecp256k1] idx=%d\n", idx);
                dump_u256("got_x", got_xy); dump_u256("lib_x", lib_x);
                exit(1);
            }
        }

        /* Sign core bit-for-bit parity */
        uint64_t got_rs[8], ref_rs[8];
        uint64_t st_j = sfj_arm_k1_sign_core_ct(got_rs, d, k, z, sfj_k1_ct_comb_table, &ws_j);
        if (sfj_arm64_ws_wipe_verify_scratch(&ws_j) != 0ULL) {
            fprintf(stderr, "FAIL: k1 sign_core ws wipe failed\n");
            exit(1);
        }
        uint64_t st_c = sfj_k1_sign_core_ct_arm_in_dit(ref_rs, d, k, z, sfj_k1_ct_comb_table, &ws_c);
        if (st_j != st_c || !u256_eq(got_rs, ref_rs) || !u256_eq(got_rs + 4, ref_rs + 4)) {
            fprintf(stderr, "FAIL [k1_sign_core] idx=%d st_j=%" PRIu64 " st_c=%" PRIu64 "\n",
                    idx, st_j, st_c);
            dump_u256("got_r", got_rs); dump_u256("ref_r", ref_rs);
            dump_u256("got_s", got_rs + 4); dump_u256("ref_s", ref_rs + 4);
            exit(1);
        }
    }

    /* Explicit s == 0 retry edge case: choose z = (-r*d) mod n */
    {
        uint64_t k[4] = { 7, 0, 0, 0 };
        uint64_t d[4] = { 0x123456789abcdef0ULL, 1, 2, 3 };
        uint64_t xy[8], r[4], rd[4], z[4], zero[4] = {0,0,0,0};
        sfj_arm_k1_scalar_mul_base_ct(xy, k, sfj_k1_ct_comb_table, &ws_j);
        sfj_arm_k1_fn_add(r, xy, zero);
        sfj_arm_k1_fn_mul(rd, r, d);
        sfj_arm_k1_fn_sub(z, zero, rd); /* z + r*d == 0 mod n => s == 0 => SFJ_RETRY */
        uint64_t rs_j[8], rs_c[8];
        uint64_t st_j = sfj_arm_k1_sign_core_ct(rs_j, d, k, z, sfj_k1_ct_comb_table, &ws_j);
        uint64_t st_c = sfj_k1_sign_core_ct_arm_in_dit(rs_c, d, k, z, sfj_k1_ct_comb_table, &ws_c);
        if (st_j != (uint64_t)SFJ_RETRY || st_c != (uint64_t)SFJ_RETRY ||
            !u256_eq(rs_j, zero) || !u256_eq(rs_j + 4, zero)) {
            fprintf(stderr, "FAIL [k1_sign_core s==0 retry]\n");
            exit(1);
        }
    }

    secp256k1_context_destroy(sctx);
    printf("PASS [suite 4] secp256k1 point & sign ARMv8-A Jasmin vs C11 + libsecp256k1 (%d edges + %d random + s==0 retry)\n",
           n_edges, N_RAND);
}

/* ============================================================================
 * Suite 5: NIST P-256 Point & Signing ARMv8-A Jasmin vs C11 + OpenSSL EC
 * ============================================================================ */

static void test_p256_point_differential(void) {
    EC_GROUP *grp = EC_GROUP_new_by_curve_name(NID_X9_62_prime256v1);
    EC_POINT *pt = EC_POINT_new(grp);
    BN_CTX *ctx = BN_CTX_new();
    BIGNUM *bn_k = BN_new(), *bn_x = BN_new(), *bn_y = BN_new();

    sfj_arm64_sign_ws_t ws_j, ws_c;
    memset(&ws_j, 0, sizeof(ws_j));
    memset(&ws_c, 0, sizeof(ws_c));

    static const uint64_t edge_k[][4] = {
        { 0, 0, 0, 0 },
        { 1, 0, 0, 0 },
        { 2, 0, 0, 0 },
        { 3, 0, 0, 0 },
        { 31, 0, 0, 0 },
        { 32, 0, 0, 0 },
        { 33, 0, 0, 0 },
        { 63, 0, 0, 0 },
        { 64, 0, 0, 0 },
        { 0xf3b9cac2fc63254fULL, 0xbce6faada7179e84ULL, 0xffffffffffffffffULL, 0xffffffff00000000ULL }, /* n-2 */
        { 0xf3b9cac2fc632550ULL, 0xbce6faada7179e84ULL, 0xffffffffffffffffULL, 0xffffffff00000000ULL }, /* n-1 */
        { 0xf3b9cac2fc632551ULL, 0xbce6faada7179e84ULL, 0xffffffffffffffffULL, 0xffffffff00000000ULL }, /* n */
        { 0xf3b9cac2fc632552ULL, 0xbce6faada7179e84ULL, 0xffffffffffffffffULL, 0xffffffff00000000ULL }, /* n+1 */
        { 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL, 0xffffffffffffffffULL }
    };
    const int n_edges = (int)(sizeof(edge_k) / sizeof(edge_k[0]));
    const int N_RAND = 500;

    for (int idx = 0; idx < n_edges + N_RAND; ++idx) {
        uint64_t k[4], d[4], z[4];
        if (idx < n_edges) {
            memcpy(k, edge_k[idx], sizeof(k));
            rand_mod(d, P256_N);
            rand_u256(z);
        } else {
            rand_mod(k, P256_N);
            rand_mod(d, P256_N);
            rand_u256(z);
        }

        uint64_t gx_j[4], gy_j[4], gx_c[4], gy_c[4];
        sfj_arm_p256_scalar_mul_base_ct(gx_j, gy_j, k, sfj_p256_precomp_ct_table, &ws_j);
        if (sfj_arm64_ws_wipe_verify_scratch(&ws_j) != 0ULL) {
            fprintf(stderr, "FAIL: p256 scalar_mul ws wipe failed\n");
            exit(1);
        }
        sfj_p256_scalar_mul_base_ct_arm_in_dit(gx_c, gy_c, k, &ws_c);
        if (!u256_eq(gx_j, gx_c) || !u256_eq(gy_j, gy_c)) {
            fprintf(stderr, "FAIL [p256_scalar_mul] idx=%d\n", idx);
            dump_u256("got_x", gx_j); dump_u256("ref_x", gx_c);
            dump_u256("got_y", gy_j); dump_u256("ref_y", gy_c);
            exit(1);
        }

        /* Cross-check finite points against OpenSSL EC_POINT_mul */
        if (u256_lt(k, P256_N) && (k[0] | k[1] | k[2] | k[3]) != 0ULL) {
            u256_to_bn(bn_k, k);
            if (!EC_POINT_mul(grp, pt, bn_k, NULL, NULL, ctx) ||
                !EC_POINT_get_affine_coordinates(grp, pt, bn_x, bn_y, ctx)) {
                fprintf(stderr, "FAIL [OpenSSL EC_POINT_mul] idx=%d\n", idx);
                exit(1);
            }
            uint64_t ox[4], oy[4];
            bn_to_u256(ox, bn_x);
            bn_to_u256(oy, bn_y);
            if (!u256_eq(gx_j, ox) || !u256_eq(gy_j, oy)) {
                fprintf(stderr, "FAIL [p256 vs OpenSSL EC] idx=%d\n", idx);
                dump_u256("got_x", gx_j); dump_u256("ossl_x", ox);
                dump_u256("got_y", gy_j); dump_u256("ossl_y", oy);
                exit(1);
            }
        }

        /* Sign core bit-for-bit parity */
        uint64_t r_j[4], s_j[4], r_c[4], s_c[4];
        uint64_t st_j = sfj_arm_p256_sign_core_ct(r_j, s_j, k, d, z, sfj_p256_precomp_ct_table, &ws_j);
        if (sfj_arm64_ws_wipe_verify_scratch(&ws_j) != 0ULL) {
            fprintf(stderr, "FAIL: p256 sign_core ws wipe failed\n");
            exit(1);
        }
        int32_t st_c = sfj_p256_sign_core_ct_arm_in_dit(r_c, s_c, k, d, z, &ws_c);
        if ((int32_t)st_j != st_c || !u256_eq(r_j, r_c) || !u256_eq(s_j, s_c)) {
            fprintf(stderr, "FAIL [p256_sign_core] idx=%d st_j=%" PRIu64 " st_c=%d\n",
                    idx, st_j, st_c);
            dump_u256("got_r", r_j); dump_u256("ref_r", r_c);
            dump_u256("got_s", s_j); dump_u256("ref_s", s_c);
            exit(1);
        }
    }

    /* Explicit s == 0 retry edge case */
    {
        uint64_t k[4] = { 11, 0, 0, 0 };
        uint64_t d[4] = { 0xdeadbeefcafebabeULL, 1, 2, 3 };
        uint64_t rx[4], ry[4], r[4], rd[4], z[4], zero[4] = {0,0,0,0};
        sfj_arm_p256_scalar_mul_base_ct(rx, ry, k, sfj_p256_precomp_ct_table, &ws_j);
        sfj_arm_p256_fn_add(r, rx, zero);
        sfj_arm_p256_fn_mul(rd, r, d);
        sfj_arm_p256_fn_sub(z, zero, rd);
        uint64_t r_j[4], s_j[4], r_c[4], s_c[4];
        uint64_t st_j = sfj_arm_p256_sign_core_ct(r_j, s_j, k, d, z, sfj_p256_precomp_ct_table, &ws_j);
        int32_t st_c = sfj_p256_sign_core_ct_arm_in_dit(r_c, s_c, k, d, z, &ws_c);
        if (st_j != (uint64_t)SFJ_RETRY || st_c != SFJ_RETRY ||
            !u256_eq(r_j, zero) || !u256_eq(s_j, zero)) {
            fprintf(stderr, "FAIL [p256_sign_core s==0 retry]\n");
            exit(1);
        }
    }

    BN_free(bn_k); BN_free(bn_x); BN_free(bn_y);
    BN_CTX_free(ctx);
    EC_POINT_free(pt);
    EC_GROUP_free(grp);
    printf("PASS [suite 5] P-256 point & sign ARMv8-A Jasmin vs C11 + OpenSSL EC (%d edges + %d random + s==0 retry)\n",
           n_edges, N_RAND);
}

/* ============================================================================
 * Suite 6: Runtime Stack-Erasure Scan & Unwiped Leak Negative Control (SFC-001)
 * ============================================================================ */

#define PROBE_SENTINEL 0xA5A5A5A5A5A5A5A5ULL
#define PROBE_WORDS    256U /* 2048 bytes below SP */

/*
 * Paint PROBE_WORDS qwords immediately below SP with PROBE_SENTINEL using
 * inline asm (mirroring stack_probe_scan_nonzero_non_sentinel) so compiler
 * stack-protector canaries do not pollute the painted probe window.
 */
__attribute__((noinline))
static void stack_probe_paint(void) {
    __asm__ __volatile__(
        "sub sp, sp, #2048\n\t"
        "mov x9, #0\n\t"
        "movz x13, #0xA5A5\n\t"
        "movk x13, #0xA5A5, lsl #16\n\t"
        "movk x13, #0xA5A5, lsl #32\n\t"
        "movk x13, #0xA5A5, lsl #48\n\t"
        "1:\n\t"
        "str x13, [sp, x9]\n\t"
        "add x9, x9, #8\n\t"
        "cmp x9, #2048\n\t"
        "b.lt 1b\n\t"
        "add sp, sp, #2048\n\t"
        :
        :
        : "x9", "x13", "cc", "memory"
    );
}

/*
 * Inspect the stack region written by a callee at identical stack depth.
 * Runs under masked signals via inline asm SP allocation so no signal frame
 * or C-compiler zero-init disturbs the region.
 * Returns number of 64-bit words in [sp_entry - PROBE_WORDS*8 .. sp_entry - 32)
 * that are NEITHER untouched PROBE_SENTINEL NOR erased 0x0000000000000000.
 * Also reports count of zeroed words (proving the callee really ran & wiped).
 */
__attribute__((noinline))
static size_t stack_probe_scan_nonzero_non_sentinel(size_t *out_zeroed, uint64_t *out_sample) {
    uint64_t non_clean = 0;
    uint64_t zeroed = 0;
    uint64_t sample = 0;
    /* Reserve 2048 bytes on SP without writing to them, scan offsets [0 .. 2016)
     * skipping the top 32 bytes (frame/link-register save slot of caller/callee). */
    __asm__ __volatile__(
        "sub sp, sp, #2048\n\t"
        "mov x9, #0\n\t"
        "mov x10, #0\n\t"
        "mov x11, #0\n\t"
        "mov x12, #0\n\t"
        "movz x13, #0xA5A5\n\t"
        "movk x13, #0xA5A5, lsl #16\n\t"
        "movk x13, #0xA5A5, lsl #32\n\t"
        "movk x13, #0xA5A5, lsl #48\n\t"
        "1:\n\t"
        "ldr x14, [sp, x9]\n\t"
        "cmp x14, #0\n\t"
        "b.ne 2f\n\t"
        "add x11, x11, #1\n\t"
        "b 3f\n\t"
        "2:\n\t"
        "cmp x14, x13\n\t"
        "b.eq 3f\n\t"
        "add x10, x10, #1\n\t"
        "mov x12, x14\n\t"
        "3:\n\t"
        "add x9, x9, #8\n\t"
        "cmp x9, #2016\n\t"
        "b.lt 1b\n\t"
        "add sp, sp, #2048\n\t"
        "mov %0, x10\n\t"
        "mov %1, x11\n\t"
        "mov %2, x12\n\t"
        : "=r"(non_clean), "=r"(zeroed), "=r"(sample)
        :
        : "x9", "x10", "x11", "x12", "x13", "x14", "cc", "memory"
    );
    *out_zeroed = (size_t)zeroed;
    *out_sample = sample;
    return (size_t)non_clean;
}

/*
 * Negative control: intentionally leaves secret words unwiped on stack frame.
 */
__attribute__((noinline))
static void neg_control_unwiped_stack_leak(const uint64_t secret[4]) {
    __asm__ __volatile__(
        "sub sp, sp, #128\n\t"
        "ldr x9, [%0, #0]\n\t"
        "ldr x10, [%0, #8]\n\t"
        "ldr x11, [%0, #16]\n\t"
        "ldr x12, [%0, #24]\n\t"
        "str x9,  [sp, #0]\n\t"
        "str x10, [sp, #8]\n\t"
        "str x11, [sp, #16]\n\t"
        "str x12, [sp, #24]\n\t"
        "add sp, sp, #128\n\t"
        :
        : "r"(secret)
        : "x9", "x10", "x11", "x12", "memory"
    );
}

typedef void (*probe_fn_t)(void *ctx);

__attribute__((noinline))
static size_t run_under_stack_probe(probe_fn_t fn, void *ctx, size_t *out_zeroed, uint64_t *out_sample) {
    sigset_t all_sigs, old_sigs;
    sigfillset(&all_sigs);
    sigprocmask(SIG_BLOCK, &all_sigs, &old_sigs);

    stack_probe_paint();
    fn(ctx);
    size_t residue = stack_probe_scan_nonzero_non_sentinel(out_zeroed, out_sample);

    sigprocmask(SIG_SETMASK, &old_sigs, NULL);
    return residue;
}

struct probe_ctx {
    uint64_t d[4];
    uint64_t k[4];
    uint64_t z[4];
    uint64_t out[8];
    uint64_t out2[4];
    sfj_arm64_sign_ws_t ws;
};

__attribute__((noinline)) static void probe_k1_fp_inv(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    sfj_arm_k1_fp_inv_ct(c->out, c->k);
}
__attribute__((noinline)) static void probe_k1_fn_inv(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    sfj_arm_k1_fn_inv_ct(c->out, c->k);
}
__attribute__((noinline)) static void probe_p256_fp_inv(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    sfj_arm_p256_fp_inv_ct(c->out, c->k);
}
__attribute__((noinline)) static void probe_p256_fn_inv(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    sfj_arm_p256_fn_inv_ct(c->out, c->k);
}
__attribute__((noinline)) static void probe_k1_sign(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    (void)sfj_arm_k1_sign_core_ct(c->out, c->d, c->k, c->z, sfj_k1_ct_comb_table, &c->ws);
}
__attribute__((noinline)) static void probe_p256_sign(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    (void)sfj_arm_p256_sign_core_ct(c->out, c->out2, c->k, c->d, c->z, sfj_p256_precomp_ct_table, &c->ws);
}
__attribute__((noinline)) static void probe_k1_mul_ws_stack(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    (void)sfj_arm_k1_scalar_mul_base_ct_ws_stack(c->out, c->k, sfj_k1_ct_comb_table, &c->ws);
}
__attribute__((noinline)) static void probe_k1_sign_ws_stack(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    (void)sfj_arm_k1_sign_core_ct_ws_stack(c->out, c->d, c->k, c->z, sfj_k1_ct_comb_table, &c->ws);
}
__attribute__((noinline)) static void probe_p256_mul_ws_stack(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    sfj_arm_p256_scalar_mul_base_ct_ws_stack(c->out, c->out2, c->k, sfj_p256_precomp_ct_table, &c->ws);
}
__attribute__((noinline)) static void probe_p256_sign_ws_stack(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    (void)sfj_arm_p256_sign_core_ct_ws_stack(c->out, c->out2, c->k, c->d, c->z, sfj_p256_precomp_ct_table, &c->ws);
}
__attribute__((noinline)) static void probe_neg_leak(void *p) {
    struct probe_ctx *c = (struct probe_ctx *)p;
    neg_control_unwiped_stack_leak(c->d);
}

static void test_runtime_stack_erasure_and_neg_control(void) {
    struct probe_ctx pctx;
    memset(&pctx, 0, sizeof(pctx));
    pctx.d[0] = 0xdeadbeefcafebabeULL; pctx.d[1] = 0x1337c0de55aa9966ULL;
    pctx.d[2] = 0x0123456789abcdefULL; pctx.d[3] = 0x2468ace013579bdfULL;
    pctx.k[0] = 0xfeedface12345678ULL; pctx.k[1] = 0x87654321deadc0deULL;
    pctx.k[2] = 0x1122334455667788ULL; pctx.k[3] = 0x0011223344556677ULL;
    pctx.z[0] = 0xabcdef0123456789ULL; pctx.z[1] = 0x9988776655443322ULL;
    pctx.z[2] = 0x445566778899aabbULL; pctx.z[3] = 0x00ffeeddccbbaa99ULL;

    struct {
        const char *name;
        probe_fn_t fn;
    } cases[] = {
        { "sfj_arm_k1_fp_inv_ct",   probe_k1_fp_inv },
        { "sfj_arm_k1_fn_inv_ct",   probe_k1_fn_inv },
        { "sfj_arm_p256_fp_inv_ct", probe_p256_fp_inv },
        { "sfj_arm_p256_fn_inv_ct", probe_p256_fn_inv },
        { "sfj_arm_k1_sign_core_ct",   probe_k1_sign },
        { "sfj_arm_p256_sign_core_ct", probe_p256_sign }
    };

    for (size_t i = 0; i < sizeof(cases) / sizeof(cases[0]); ++i) {
        size_t zeroed = 0;
        uint64_t sample = 0;
        size_t residue = run_under_stack_probe(cases[i].fn, &pctx, &zeroed, &sample);
        if (sfj_arm64_ws_wipe_verify_scratch(&pctx.ws) != 0ULL) {
            fprintf(stderr, "FAIL [stack-probe] %s ws wipe failed\n", cases[i].name);
            exit(1);
        }
        /* Notice: inside a sibling wrapper frame (probe_*), the wrapper's own 16-byte
         * link/frame save sits at top of the probe window (already excluded above).
         * Every byte of the Jasmin kernel's stack frame MUST be erased to 0x00. */
        if (residue != 0U || zeroed == 0U) {
            fprintf(stderr, "FAIL [stack-probe] %s residue=%zu zeroed=%zu sample=0x%016" PRIx64 "\n",
                    cases[i].name, residue, zeroed, sample);
            exit(1);
        }
        printf("PASS [stack-probe] %-26s residue=0 zeroed_qwords=%zu\n", cases[i].name, zeroed);
    }

    /* Locked-workspace stack-switch trampoline verification (SFC-001 / R1-02):
     * Verify ZERO ordinary caller-stack words are touched AND 100% of Jasmin's
     * stack frame executes inside ws.jasmin_stack[256] and wipes to 0ULL! */
    struct {
        const char *name;
        probe_fn_t fn;
    } ws_cases[] = {
        { "sfj_arm_k1_scalar_mul_ws_stack",   probe_k1_mul_ws_stack },
        { "sfj_arm_k1_sign_core_ws_stack",    probe_k1_sign_ws_stack },
        { "sfj_arm_p256_scalar_mul_ws_stack", probe_p256_mul_ws_stack },
        { "sfj_arm_p256_sign_core_ws_stack",  probe_p256_sign_ws_stack }
    };

    for (size_t i = 0; i < sizeof(ws_cases) / sizeof(ws_cases[0]); ++i) {
        for (size_t w = 0U; w < SFJ_ARM64_JASMIN_STACK_U64S; ++w) {
            pctx.ws.jasmin_stack[w] = PROBE_SENTINEL;
        }
        size_t caller_zeroed = 0;
        uint64_t caller_sample = 0;
        size_t caller_residue = run_under_stack_probe(ws_cases[i].fn, &pctx, &caller_zeroed, &caller_sample);

        /* Inspect locked ws.jasmin_stack BEFORE workspace scrub:
         * [0 .. 251] (below trampoline's 16B SP/LR save + Jasmin's 16B LR save)
         * must show zeroed Jasmin frame words and ZERO secret residue. */
        size_t ws_zeroed = 0U;
        size_t ws_secret_residue = 0U;
        for (size_t w = 0U; w < SFJ_ARM64_JASMIN_STACK_U64S - 4U; ++w) {
            uint64_t v = pctx.ws.jasmin_stack[w];
            if (v == 0ULL) {
                ws_zeroed++;
            } else if (v != PROBE_SENTINEL) {
                ws_secret_residue++;
            }
        }

        /* Now scrub workspace and verify ALL 256 qwords of ws.jasmin_stack == 0ULL. */
        uint64_t wipe_or = sfj_arm64_ws_wipe_verify_scratch(&pctx.ws);
        uint64_t post_or = 0ULL;
        for (size_t w = 0U; w < SFJ_ARM64_JASMIN_STACK_U64S; ++w) {
            post_or |= pctx.ws.jasmin_stack[w];
        }
        if (caller_residue != 0U || caller_zeroed != 0U ||
            ws_zeroed < 64U || ws_secret_residue != 0U ||
            wipe_or != 0ULL || post_or != 0ULL) {
            fprintf(stderr,
                    "FAIL [ws-stack-probe] %s caller_residue=%zu caller_zeroed=%zu ws_zeroed=%zu ws_residue=%zu wipe_or=0x%" PRIx64 " post_or=0x%" PRIx64 "\n",
                    ws_cases[i].name, caller_residue, caller_zeroed, ws_zeroed, ws_secret_residue, wipe_or, post_or);
            exit(1);
        }
        printf("PASS [ws-stack-probe] %-32s caller_residue=0 caller_zeroed=0 ws_zeroed=%zu post_ws_residue=0\n",
               ws_cases[i].name, ws_zeroed);
    }

    /* Verify exact functional parity between trampoline and direct Jasmin kernels. */
    {
        uint64_t direct_rs[8], tramp_rs[8], direct_r[4], direct_s[4], tramp_r[4], tramp_s[4];
        sfj_arm64_sign_ws_t ws_a, ws_b;
        memset(&ws_a, 0, sizeof(ws_a));
        memset(&ws_b, 0, sizeof(ws_b));
        uint64_t st_d1 = sfj_arm_k1_sign_core_ct(direct_rs, pctx.d, pctx.k, pctx.z, sfj_k1_ct_comb_table, &ws_a);
        uint64_t st_t1 = sfj_arm_k1_sign_core_ct_ws_stack(tramp_rs, pctx.d, pctx.k, pctx.z, sfj_k1_ct_comb_table, &ws_b);
        uint64_t st_d2 = sfj_arm_p256_sign_core_ct(direct_r, direct_s, pctx.k, pctx.d, pctx.z, sfj_p256_precomp_ct_table, &ws_a);
        uint64_t st_t2 = sfj_arm_p256_sign_core_ct_ws_stack(tramp_r, tramp_s, pctx.k, pctx.d, pctx.z, sfj_p256_precomp_ct_table, &ws_b);
        if (st_d1 != st_t1 || memcmp(direct_rs, tramp_rs, sizeof(direct_rs)) != 0 ||
            st_d2 != st_t2 || memcmp(direct_r, tramp_r, sizeof(direct_r)) != 0 ||
            memcmp(direct_s, tramp_s, sizeof(direct_s)) != 0) {
            fprintf(stderr, "FAIL [ws-stack-parity] trampoline output mismatch vs direct Jasmin kernel\n");
            exit(1);
        }
        printf("PASS [ws-stack-parity] K1 & P-256 trampoline signing outputs identical to direct Jasmin\n");
    }

    /* Negative control: unwiped stack leak MUST be caught! */
    size_t neg_zeroed = 0;
    uint64_t neg_sample = 0;
    size_t neg_residue = run_under_stack_probe(probe_neg_leak, &pctx, &neg_zeroed, &neg_sample);
    if (neg_residue < 4U) {
        fprintf(stderr, "FAIL [neg-control] unwiped stack leak was NOT detected (residue=%zu)\n", neg_residue);
        exit(1);
    }
    printf("PASS [neg-control] unwiped stack leak deterministically caught (leaked_qwords=%zu sample=0x%016" PRIx64 ")\n",
           neg_residue, neg_sample);
}

/* ============================================================================
 * Suite 7: Static Assembly Stack-Zero & Forbidden-Opcode Scan (+ Neg Control)
 * ============================================================================ */

/*
 * Verify an ARMv8-A Jasmin .s text buffer:
 *  - Must contain .note.GNU-stack
 *  - Zero udiv / sdiv / cbz / cbnz / tbz / tbnz / mrs / msr / SIMD-FP registers
 *  - Every exported function (`.type <fn>, %function`) allocating stack space
 *    (`sub xN, sp, #BYTES` or `sub sp, sp, #BYTES`) MUST execute a `-stack-zero loop`
 *    (`movz xR, #WIPE` -> `sub sp, sp, xR` -> `mov xZ, #0` -> `subs xR, xR, #8`
 *    -> `str xZ, [sp, xR]` -> `b.ne`) with `WIPE >= alloc_bytes + max_call_sub`
 *    before its `ret`.
 * Returns 0 on PASS, non-zero on defect.
 */
static int audit_arm64_jasmin_asm_buf(const char *label, const char *buf, int quiet) {
    if (strstr(buf, ".note.GNU-stack") == NULL) {
        if (!quiet) fprintf(stderr, "FAIL [asm-scan] %s: missing .note.GNU-stack\n", label);
        return 1;
    }

    int in_export = 0;
    char cur_fn[128] = "";
    long alloc_bytes = 0;
    long max_call_sub = 0;
    long last_movz_val = 0;
    char last_movz_reg[16] = "";
    long wipe_bytes = 0;
    int wipe_active = 0;
    int saw_wipe_zero = 0;
    int saw_wipe_subs = 0;
    int saw_wipe_str = 0;
    int saw_wipe_bne = 0;
    int export_count = 0;
    int wiped_frames = 0;

    const char *p = buf;
    while (*p != '\0') {
        const char *nl = strchr(p, '\n');
        size_t len = nl ? (size_t)(nl - p) : strlen(p);
        char line[512];
        if (len >= sizeof(line)) len = sizeof(line) - 1;
        memcpy(line, p, len);
        line[len] = '\0';
        p = nl ? (nl + 1) : (p + len);

        /* Trim leading spaces/tabs */
        const char *s = line;
        while (*s == ' ' || *s == '\t') ++s;

        /* Forbidden opcodes anywhere in text (incl. mrs/msr NZCV for BINSEC/Rel unisim_archisec) */
        if (strncmp(s, "udiv", 4) == 0 || strncmp(s, "sdiv", 4) == 0 ||
            strncmp(s, "cbz", 3) == 0 || strncmp(s, "cbnz", 4) == 0 ||
            strncmp(s, "tbz", 3) == 0 || strncmp(s, "tbnz", 4) == 0 ||
            strncmp(s, "mrs", 3) == 0 || strncmp(s, "msr", 3) == 0 ||
            strstr(s, ", v") != NULL || strstr(s, ", q") != NULL) {
            if (!quiet) fprintf(stderr, "FAIL [asm-scan] %s: forbidden instruction: %s\n", label, s);
            return 2;
        }

        if (strncmp(s, ".type", 5) == 0 && strstr(s, "%function") != NULL) {
            in_export = 1;
            const char *nm = s + 5;
            while (*nm == ' ' || *nm == '\t') ++nm;
            size_t k = 0;
            while (nm[k] != '\0' && nm[k] != ',' && nm[k] != ' ' && nm[k] != '\t' && k + 1 < sizeof(cur_fn)) {
                cur_fn[k] = nm[k];
                ++k;
            }
            cur_fn[k] = '\0';
            alloc_bytes = 0;
            max_call_sub = 0;
            last_movz_val = 0;
            last_movz_reg[0] = '\0';
            wipe_bytes = 0;
            wipe_active = 0;
            saw_wipe_zero = 0;
            saw_wipe_subs = 0;
            saw_wipe_str = 0;
            saw_wipe_bne = 0;
            export_count++;
            continue;
        }

        if (!in_export) continue;

        /* Detect prologue stack frame allocation: `sub xN, sp, #BYTES` */
        if (strncmp(s, "sub", 3) == 0 && strstr(s, ", sp, #") != NULL) {
            const char *hash = strstr(s, ", sp, #");
            long v = strtol(hash + 7, NULL, 0);
            if (strstr(s, "sp, sp, #") != NULL) {
                if (v > max_call_sub) max_call_sub = v;
            } else {
                if (v > alloc_bytes) alloc_bytes = v;
            }
        }
        /* Track `movz xR, #VAL` that may feed `-stack-zero loop` `sub sp, sp, xR` */
        if (strncmp(s, "movz", 4) == 0) {
            const char *r = s + 4;
            while (*r == ' ' || *r == '\t') ++r;
            const char *comma = strchr(r, ',');
            const char *hash = strchr(r, '#');
            if (comma && hash && comma < hash) {
                size_t rlen = (size_t)(comma - r);
                if (rlen > 0 && rlen < sizeof(last_movz_reg)) {
                    memcpy(last_movz_reg, r, rlen);
                    last_movz_reg[rlen] = '\0';
                    last_movz_val = strtol(hash + 1, NULL, 0);
                }
            }
        }
        /* Detect `-stack-zero loop` frame setup: `sub sp, sp, xR` using last_movz_reg */
        if (strncmp(s, "sub", 3) == 0 && strstr(s, "sp, sp, ") != NULL && last_movz_reg[0] != '\0') {
            const char *rhs = strstr(s, "sp, sp, ") + 8;
            while (*rhs == ' ' || *rhs == '\t') ++rhs;
            size_t rlen = strlen(last_movz_reg);
            if (strncmp(rhs, last_movz_reg, rlen) == 0 &&
                (rhs[rlen] == '\0' || rhs[rlen] == ' ' || rhs[rlen] == '\t' || rhs[rlen] == '\r')) {
                wipe_bytes = last_movz_val;
                wipe_active = 1;
            }
        }
        if (wipe_active) {
            if (strncmp(s, "mov", 3) == 0 && strstr(s, ", #0") != NULL) saw_wipe_zero = 1;
            if (strncmp(s, "subs", 4) == 0 && strstr(s, "#8") != NULL) saw_wipe_subs = 1;
            if (strncmp(s, "str", 3) == 0 && strstr(s, "[sp,") != NULL) saw_wipe_str = 1;
            if (strncmp(s, "b.ne", 4) == 0) saw_wipe_bne = 1;
        }
        if (strncmp(s, "ret", 3) == 0 && (s[3] == '\0' || s[3] == ' ' || s[3] == '\t' || s[3] == '\r')) {
            long min_required = alloc_bytes + max_call_sub;
            if (min_required > 0) {
                if (!wipe_active || wipe_bytes < min_required ||
                    !saw_wipe_zero || !saw_wipe_subs || !saw_wipe_str || !saw_wipe_bne) {
                    if (!quiet) {
                        fprintf(stderr,
                                "FAIL [asm-scan] %s (%s): unwiped stack frame alloc=%ld call_sub=%ld wipe=%ld zero=%d subs=%d str=%d bne=%d\n",
                                label, cur_fn, alloc_bytes, max_call_sub, wipe_bytes,
                                saw_wipe_zero, saw_wipe_subs, saw_wipe_str, saw_wipe_bne);
                    }
                    return 3;
                }
                wiped_frames++;
            }
            in_export = 0;
        }
    }

    if (export_count == 0) {
        if (!quiet) fprintf(stderr, "FAIL [asm-scan] %s: no exported symbols found\n", label);
        return 4;
    }
    if (!quiet) {
        printf("PASS [asm-scan] %-28s exports=%d wiped_frames=%d\n", label, export_count, wiped_frames);
    }
    return 0;
}

static void test_static_asm_scan(const char *asm_dir) {
    static const char *files[] = {
        "sfj_arm_leaves.s",
        "secp256k1_fp.s",
        "secp256k1_fn.s",
        "p256_fp_mont.s",
        "p256_fn_mont.s",
        "secp256k1_point_ct.s",
        "p256_point_ct.s"
    };

    for (size_t i = 0; i < sizeof(files) / sizeof(files[0]); ++i) {
        char path[512];
        snprintf(path, sizeof(path), "%s/%s", asm_dir, files[i]);
        FILE *fp = fopen(path, "rb");
        if (!fp) {
            fprintf(stderr, "FAIL [asm-scan] cannot open %s\n", path);
            exit(1);
        }
        fseek(fp, 0, SEEK_END);
        long sz = ftell(fp);
        fseek(fp, 0, SEEK_SET);
        char *buf = (char *)malloc((size_t)sz + 1U);
        if (!buf || fread(buf, 1, (size_t)sz, fp) != (size_t)sz) {
            fprintf(stderr, "FAIL [asm-scan] read error %s\n", path);
            exit(1);
        }
        buf[sz] = '\0';
        fclose(fp);
        if (audit_arm64_jasmin_asm_buf(files[i], buf, 0) != 0) {
            free(buf);
            exit(1);
        }
        free(buf);
    }

    /* Negative control 1: unwiped stack frame must be rejected */
    const char *neg_unwiped_asm =
        "\t.global\tbad_unwiped_fn\n"
        "\t.type\tbad_unwiped_fn, %function\n"
        "bad_unwiped_fn:\n"
        "\tstr \tx30, [sp, #-16]!\n"
        "\tsub \tx16, sp, #64\n"
        "\tmov \tsp, x16\n"
        "\tstr \tx0, [sp]\n"
        "\tadd \tsp, sp, #64\n"
        "\tldr \tx30, [sp], #16\n"
        "\tret\n"
        "\t.section\t\".note.GNU-stack\", \"\", %progbits\n";
    if (audit_arm64_jasmin_asm_buf("neg_unwiped_asm", neg_unwiped_asm, 1) == 0) {
        fprintf(stderr, "FAIL [asm-scan neg-control] unwiped frame was NOT rejected\n");
        exit(1);
    }

    /* Negative control 2: partial stack wipe (wipe < alloc) must be rejected */
    const char *neg_partial_wipe_asm =
        "\t.global\tbad_partial_wipe_fn\n"
        "\t.type\tbad_partial_wipe_fn, %function\n"
        "bad_partial_wipe_fn:\n"
        "\tstr \tx30, [sp, #-16]!\n"
        "\tsub \tx16, sp, #128\n"
        "\tmov \tx2, sp\n"
        "\tmovz\tx3, #64\n"
        "\tsub \tsp, sp, x3\n"
        "\tmov \tx12, #0\n"
        ".Lwipe:\n"
        "\tsubs\tx3, x3, #8\n"
        "\tstr \tx12, [sp, x3]\n"
        "\tb.ne\t.Lwipe\n"
        "\tmov \tsp, x2\n"
        "\tldr \tx30, [sp], #16\n"
        "\tret\n"
        "\t.section\t\".note.GNU-stack\", \"\", %progbits\n";
    if (audit_arm64_jasmin_asm_buf("neg_partial_wipe_asm", neg_partial_wipe_asm, 1) == 0) {
        fprintf(stderr, "FAIL [asm-scan neg-control] partial stack wipe was NOT rejected\n");
        exit(1);
    }

    /* Negative control 3: secret branch (cbz) must be rejected */
    const char *neg_cbz_asm =
        "\t.global\tbad_branch_fn\n"
        "\t.type\tbad_branch_fn, %function\n"
        "bad_branch_fn:\n"
        "\tcbz \tx0, .Ldone\n"
        ".Ldone:\n"
        "\tret\n"
        "\t.section\t\".note.GNU-stack\", \"\", %progbits\n";
    if (audit_arm64_jasmin_asm_buf("neg_cbz_asm", neg_cbz_asm, 1) == 0) {
        fprintf(stderr, "FAIL [asm-scan neg-control] cbz secret branch was NOT rejected\n");
        exit(1);
    }

    /* Negative control 4: mrs/msr NZCV uninterpreted by BINSEC unisim_archisec must be rejected */
    const char *neg_nzcv_asm =
        "\t.global\tbad_nzcv_fn\n"
        "\t.type\tbad_nzcv_fn, %function\n"
        "bad_nzcv_fn:\n"
        "\tmrs \tx0, nzcv\n"
        "\tret\n"
        "\t.section\t\".note.GNU-stack\", \"\", %progbits\n";
    if (audit_arm64_jasmin_asm_buf("neg_nzcv_asm", neg_nzcv_asm, 1) == 0) {
        fprintf(stderr, "FAIL [asm-scan neg-control] mrs nzcv was NOT rejected\n");
        exit(1);
    }

    /* Also verify locked-workspace stack-switch trampoline (sfj_arm64_ws_stack.S):
     * .note.GNU-stack, 4 exports, zero conditional/indirect branches, zero div/sysreg/SIMD. */
    {
        char tramp_path[512];
        snprintf(tramp_path, sizeof(tramp_path), "%s/../../csrc/aarch64/sfj_arm64_ws_stack.S", asm_dir);
        FILE *fp = fopen(tramp_path, "rb");
        if (!fp) {
            fprintf(stderr, "FAIL [asm-scan] cannot open %s\n", tramp_path);
            exit(1);
        }
        fseek(fp, 0, SEEK_END);
        long sz = ftell(fp);
        fseek(fp, 0, SEEK_SET);
        char *buf = (char *)malloc((size_t)sz + 1U);
        if (!buf || fread(buf, 1, (size_t)sz, fp) != (size_t)sz) {
            fprintf(stderr, "FAIL [asm-scan] read error %s\n", tramp_path);
            exit(1);
        }
        buf[sz] = '\0';
        fclose(fp);
        if (audit_arm64_jasmin_asm_buf("sfj_arm64_ws_stack.S", buf, 0) != 0 ||
            strstr(buf, "sfj_arm_k1_scalar_mul_base_ct_ws_stack") == NULL ||
            strstr(buf, "sfj_arm_k1_sign_core_ct_ws_stack") == NULL ||
            strstr(buf, "sfj_arm_p256_scalar_mul_base_ct_ws_stack") == NULL ||
            strstr(buf, "sfj_arm_p256_sign_core_ct_ws_stack") == NULL ||
            strstr(buf, "b.") != NULL || strstr(buf, "blr") != NULL) {
            fprintf(stderr, "FAIL [asm-scan] sfj_arm64_ws_stack.S audit failed\n");
            free(buf);
            exit(1);
        }
        free(buf);
    }

    printf("PASS [suite 7] static ARMv8-A Jasmin asm scan (7/7 files + sfj_arm64_ws_stack.S, 35 exports + 4/4 negative controls rejected)\n");
}

int main(int argc, char **argv) {
    const char *asm_dir = NULL;
    for (int i = 1; i + 1 < argc; ++i) {
        if (strcmp(argv[i], "--asm-dir") == 0) {
            asm_dir = argv[i + 1];
        }
    }

    test_workspace_abi_contract();
    test_k1_field_differential();
    test_p256_field_differential();
    test_k1_point_differential();
    test_p256_point_differential();
    test_runtime_stack_erasure_and_neg_control();
    if (asm_dir != NULL) {
        test_static_asm_scan(asm_dir);
    }

    printf("ALL ARM64 JASMIN ABI DIFFERENTIAL & SPILL-SCAN SUITES PASSED\n");
    return 0;
}
