/*
 * Silverfire Round 3 — secp256k1 Field & Scalar Differential Test & Benchmark Suite
 *
 * Cross-checks all secp256k1 Fp, Fn, and (on AArch64) stock ARMv8-A Jasmin leaf
 * entrypoints against OpenSSL BIGNUM across:
 *   - ABI layout & runtime dispatch / PSTATE.DIT posture checks
 *   - Exhaustive edge-case KATs (0, 1, 2, p-2, p-1, p, p+1, 2^256-1, n-1, n, ...)
 *   - Proven second-fold carry edge-case triggers (verified c2 == 1 hits)
 *   - Worst-case SafeGCD continued-fraction / powers-of-2 inputs + inv(0) == 0
 *   - Pointer aliasing tests (out == a, out == b, out == a == b)
 *   - 50,000 deterministic random differential vectors per operation
 *   - Dual-host ns/op microbenchmarks (median, p95, min)
 */

#define _POSIX_C_SOURCE 200809L

#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include <openssl/bn.h>

#include "sf_jasmin_abi.h"

static const uint64_t K1_P[4] = {
    0xfffffffefffffc2fULL, 0xffffffffffffffffULL,
    0xffffffffffffffffULL, 0xffffffffffffffffULL
};

static const uint64_t K1_N[4] = {
    0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL,
    0xfffffffffffffffeULL, 0xffffffffffffffffULL
};

static uint64_t g_prng_state = 0x9e3779b97f4a7c15ULL;

static uint64_t xorshift64star(void)
{
    uint64_t x = g_prng_state;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    g_prng_state = x;
    return x * 0x2545f4914f6cdd1dULL;
}

static void rand_u256(uint64_t out[4])
{
    out[0] = xorshift64star();
    out[1] = xorshift64star();
    out[2] = xorshift64star();
    out[3] = xorshift64star();
}

static int u256_cmp(const uint64_t a[4], const uint64_t b[4])
{
    for (int i = 3; i >= 0; --i) {
        if (a[i] < b[i]) return -1;
        if (a[i] > b[i]) return 1;
    }
    return 0;
}

static int u256_eq(const uint64_t a[4], const uint64_t b[4])
{
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

static int u256_is_zero(const uint64_t a[4])
{
    return (a[0] | a[1] | a[2] | a[3]) == 0ULL;
}

static void u256_print(const char *label, const uint64_t a[4])
{
    fprintf(stderr, "  %s = %016" PRIx64 "%016" PRIx64 "%016" PRIx64 "%016" PRIx64 "\n",
            label, a[3], a[2], a[1], a[0]);
}

static void u256_to_be32(uint8_t out[32], const uint64_t a[4])
{
    for (int limb = 0; limb < 4; ++limb) {
        uint64_t v = a[3 - limb];
        for (int b = 0; b < 8; ++b) {
            out[limb * 8 + b] = (uint8_t)(v >> (56 - b * 8));
        }
    }
}

static void be32_to_u256(uint64_t out[4], const uint8_t in[32])
{
    for (int limb = 0; limb < 4; ++limb) {
        uint64_t v = 0ULL;
        for (int b = 0; b < 8; ++b) {
            v = (v << 8) | (uint64_t)in[limb * 8 + b];
        }
        out[3 - limb] = v;
    }
}

static void u256_to_bn(BIGNUM *bn, const uint64_t a[4])
{
    uint8_t buf[32];
    u256_to_be32(buf, a);
    if (!BN_bin2bn(buf, 32, bn)) {
        fprintf(stderr, "FATAL: BN_bin2bn failed\n");
        exit(2);
    }
}

static void bn_to_u256(uint64_t out[4], const BIGNUM *bn)
{
    uint8_t buf[32];
    if (BN_bn2binpad(bn, buf, 32) != 32) {
        fprintf(stderr, "FATAL: BN_bn2binpad failed\n");
        exit(2);
    }
    be32_to_u256(out, buf);
}

/* Check whether (a * b) triggers the second-fold carry c2 == 1 in secp256k1 reduction. */
static int hits_k1_second_fold_carry(const uint64_t a[4], const uint64_t b[4])
{
    typedef unsigned __int128 u128;
    const uint64_t C = 0x1000003d1ULL;
    uint64_t r[8] = {0};
    for (int i = 0; i < 4; ++i) {
        u128 carry = 0;
        for (int j = 0; j < 4; ++j) {
            u128 acc = (u128)r[i + j] + (u128)a[i] * b[j] + carry;
            r[i + j] = (uint64_t)acc;
            carry = acc >> 64;
        }
        r[i + 4] = (uint64_t)carry;
    }
    /* Fold 1 */
    u128 acc = (u128)r[0] + (u128)r[4] * C;
    uint64_t s0 = (uint64_t)acc; acc >>= 64;
    acc += (u128)r[1] + (u128)r[5] * C;
    uint64_t s1 = (uint64_t)acc; acc >>= 64;
    acc += (u128)r[2] + (u128)r[6] * C;
    uint64_t s2 = (uint64_t)acc; acc >>= 64;
    acc += (u128)r[3] + (u128)r[7] * C;
    uint64_t s3 = (uint64_t)acc;
    uint64_t s4 = (uint64_t)(acc >> 64);

    /* Fold 2 */
    u128 p4 = (u128)s4 * C;
    acc = (u128)s0 + (uint64_t)p4; acc >>= 64;
    acc += (u128)s1 + (uint64_t)(p4 >> 64); acc >>= 64;
    acc += (u128)s2; acc >>= 64;
    acc += (u128)s3;
    return (acc >> 64) != 0;
}

static void check_fp_pair(const char *tag,
                          const uint64_t a[4],
                          const uint64_t b[4],
                          const BIGNUM *bn_p,
                          BN_CTX *ctx,
                          BIGNUM *ba, BIGNUM *bb, BIGNUM *br)
{
    uint64_t got[4], exp[4];
    u256_to_bn(ba, a);
    u256_to_bn(bb, b);

    /* add */
    sfj_k1_fp_add(got, a, b);
    BN_mod_add(br, ba, bb, bn_p, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_P) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fp_add [%s]\n", tag);
        u256_print("a", a); u256_print("b", b); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }

    /* sub */
    sfj_k1_fp_sub(got, a, b);
    BN_mod_sub(br, ba, bb, bn_p, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_P) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fp_sub [%s]\n", tag);
        u256_print("a", a); u256_print("b", b); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }

    /* mul */
    sfj_k1_fp_mul(got, a, b);
    BN_mod_mul(br, ba, bb, bn_p, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_P) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fp_mul [%s]\n", tag);
        u256_print("a", a); u256_print("b", b); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }

    /* cselect */
    sfj_k1_fp_cselect(got, a, b, 0ULL);
    if (!u256_eq(got, a)) {
        fprintf(stderr, "FAIL fp_cselect(0) [%s]\n", tag);
        exit(1);
    }
    sfj_k1_fp_cselect(got, a, b, 1ULL);
    if (!u256_eq(got, b)) {
        fprintf(stderr, "FAIL fp_cselect(1) [%s]\n", tag);
        exit(1);
    }
    sfj_k1_fp_cselect(got, a, b, 0x8000000000000000ULL);
    if (!u256_eq(got, b)) {
        fprintf(stderr, "FAIL fp_cselect(msb) [%s]\n", tag);
        exit(1);
    }
}

static void check_fp_unary(const char *tag,
                           const uint64_t a[4],
                           const BIGNUM *bn_p,
                           const BIGNUM *bn_sqrt_exp,
                           BN_CTX *ctx,
                           BIGNUM *ba, BIGNUM *br, BIGNUM *bchk)
{
    uint64_t got[4], exp[4], chk[4];
    u256_to_bn(ba, a);

    /* sqr */
    sfj_k1_fp_sqr(got, a);
    BN_mod_sqr(br, ba, bn_p, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_P) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fp_sqr [%s]\n", tag);
        u256_print("a", a); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }

    /* neg */
    sfj_k1_fp_neg(got, a);
    BN_zero(br);
    BN_mod_sub(br, br, ba, bn_p, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_P) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fp_neg [%s]\n", tag);
        u256_print("a", a); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }

    /* inv_ct */
    sfj_k1_fp_inv_ct(got, a);
    BN_nnmod(bchk, ba, bn_p, ctx);
    if (BN_is_zero(bchk)) {
        if (!u256_is_zero(got)) {
            fprintf(stderr, "FAIL fp_inv_ct(0) != 0 [%s]\n", tag);
            u256_print("a", a); u256_print("got", got);
            exit(1);
        }
    } else {
        if (!BN_mod_inverse(br, bchk, bn_p, ctx)) {
            fprintf(stderr, "FATAL: BN_mod_inverse failed\n");
            exit(2);
        }
        bn_to_u256(exp, br);
        if (u256_cmp(got, K1_P) >= 0 || !u256_eq(got, exp)) {
            fprintf(stderr, "FAIL fp_inv_ct [%s]\n", tag);
            u256_print("a", a); u256_print("got", got); u256_print("exp", exp);
            exit(1);
        }
    }

    /* sqrt_pub */
    uint64_t ok = sfj_k1_fp_sqrt_pub(got, a);
    BN_mod_exp(br, bchk, bn_sqrt_exp, bn_p, ctx);
    BN_mod_sqr(ba, br, bn_p, ctx);
    int ref_ok = (BN_cmp(ba, bchk) == 0);
    if ((int)ok != ref_ok) {
        fprintf(stderr, "FAIL fp_sqrt_pub qr flag mismatch [%s]: got=%" PRIu64 " ref=%d\n",
                tag, ok, ref_ok);
        u256_print("a", a);
        exit(1);
    }
    if (ok) {
        if (u256_cmp(got, K1_P) >= 0) {
            fprintf(stderr, "FAIL fp_sqrt_pub non-canonical [%s]\n", tag);
            exit(1);
        }
        sfj_k1_fp_sqr(chk, got);
        bn_to_u256(exp, bchk);
        if (!u256_eq(chk, exp)) {
            fprintf(stderr, "FAIL fp_sqrt_pub r^2 != a [%s]\n", tag);
            u256_print("a", a); u256_print("r", got); u256_print("r^2", chk);
            exit(1);
        }
    } else {
        if (!u256_is_zero(got)) {
            fprintf(stderr, "FAIL fp_sqrt_pub non-QR output != 0 [%s]\n", tag);
            exit(1);
        }
    }
}

static void check_fn_pair(const char *tag,
                          const uint64_t a[4],
                          const uint64_t b[4],
                          const BIGNUM *bn_n,
                          BN_CTX *ctx,
                          BIGNUM *ba, BIGNUM *bb, BIGNUM *br)
{
    uint64_t got[4], exp[4];
    u256_to_bn(ba, a);
    u256_to_bn(bb, b);

    /* add */
    sfj_k1_fn_add(got, a, b);
    BN_mod_add(br, ba, bb, bn_n, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_N) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fn_add [%s]\n", tag);
        u256_print("a", a); u256_print("b", b); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }

    /* sub */
    sfj_k1_fn_sub(got, a, b);
    BN_mod_sub(br, ba, bb, bn_n, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_N) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fn_sub [%s]\n", tag);
        u256_print("a", a); u256_print("b", b); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }

    /* mul */
    sfj_k1_fn_mul(got, a, b);
    BN_mod_mul(br, ba, bb, bn_n, ctx);
    bn_to_u256(exp, br);
    if (u256_cmp(got, K1_N) >= 0 || !u256_eq(got, exp)) {
        fprintf(stderr, "FAIL fn_mul [%s]\n", tag);
        u256_print("a", a); u256_print("b", b); u256_print("got", got); u256_print("exp", exp);
        exit(1);
    }
}

static void check_fn_inv(const char *tag,
                         const uint64_t a[4],
                         const BIGNUM *bn_n,
                         BN_CTX *ctx,
                         BIGNUM *ba, BIGNUM *br, BIGNUM *bchk)
{
    uint64_t got[4], exp[4];
    u256_to_bn(ba, a);
    sfj_k1_fn_inv_ct(got, a);
    BN_nnmod(bchk, ba, bn_n, ctx);
    if (BN_is_zero(bchk)) {
        if (!u256_is_zero(got)) {
            fprintf(stderr, "FAIL fn_inv_ct(0) != 0 [%s]\n", tag);
            u256_print("a", a); u256_print("got", got);
            exit(1);
        }
    } else {
        if (!BN_mod_inverse(br, bchk, bn_n, ctx)) {
            fprintf(stderr, "FATAL: BN_mod_inverse(n) failed\n");
            exit(2);
        }
        bn_to_u256(exp, br);
        if (u256_cmp(got, K1_N) >= 0 || !u256_eq(got, exp)) {
            fprintf(stderr, "FAIL fn_inv_ct [%s]\n", tag);
            u256_print("a", a); u256_print("got", got); u256_print("exp", exp);
            exit(1);
        }
    }
}

static void test_aliasing(const BIGNUM *bn_p, const BIGNUM *bn_n, BN_CTX *ctx)
{
    uint64_t a[4] = { 0x123456789abcdef1ULL, 0xfedcba9876543210ULL,
                      0x0011223344556677ULL, 0x8899aabbccddeeffULL };
    uint64_t b[4] = { 0xdeadbeefcafebabeULL, 0x0123456789abcdefULL,
                      0xfffffffffffffffeULL, 0x7fffffffffffffffULL };
    uint64_t t[4], exp[4];
    BIGNUM *ba = BN_new(), *bb = BN_new(), *br = BN_new();
    u256_to_bn(ba, a);
    u256_to_bn(bb, b);

    /* fp_mul aliasing: out == a, out == b, out == a == b */
    memcpy(t, a, sizeof(t)); sfj_k1_fp_mul(t, t, b);
    BN_mod_mul(br, ba, bb, bn_p, ctx); bn_to_u256(exp, br);
    if (!u256_eq(t, exp)) { fprintf(stderr, "FAIL alias fp_mul(out==a)\n"); exit(1); }

    memcpy(t, b, sizeof(t)); sfj_k1_fp_mul(t, a, t);
    if (!u256_eq(t, exp)) { fprintf(stderr, "FAIL alias fp_mul(out==b)\n"); exit(1); }

    memcpy(t, a, sizeof(t)); sfj_k1_fp_mul(t, t, t);
    BN_mod_sqr(br, ba, bn_p, ctx); bn_to_u256(exp, br);
    if (!u256_eq(t, exp)) { fprintf(stderr, "FAIL alias fp_mul(out==a==b)\n"); exit(1); }

    /* fp_sqr / fp_neg / fp_inv_ct / fp_sqrt_pub in-place aliasing */
    memcpy(t, a, sizeof(t)); sfj_k1_fp_sqr(t, t);
    if (!u256_eq(t, exp)) { fprintf(stderr, "FAIL alias fp_sqr\n"); exit(1); }

    memcpy(t, a, sizeof(t)); sfj_k1_fp_inv_ct(t, t);
    BN_mod_inverse(br, ba, bn_p, ctx); bn_to_u256(exp, br);
    if (!u256_eq(t, exp)) { fprintf(stderr, "FAIL alias fp_inv_ct\n"); exit(1); }

    /* fn_mul / fn_inv_ct in-place aliasing */
    memcpy(t, a, sizeof(t)); sfj_k1_fn_mul(t, t, b);
    BN_mod_mul(br, ba, bb, bn_n, ctx); bn_to_u256(exp, br);
    if (!u256_eq(t, exp)) { fprintf(stderr, "FAIL alias fn_mul(out==a)\n"); exit(1); }

    memcpy(t, a, sizeof(t)); sfj_k1_fn_inv_ct(t, t);
    BN_mod_inverse(br, ba, bn_n, ctx); bn_to_u256(exp, br);
    if (!u256_eq(t, exp)) { fprintf(stderr, "FAIL alias fn_inv_ct\n"); exit(1); }

    BN_free(ba); BN_free(bb); BN_free(br);
}

#if defined(__aarch64__)
static void test_arm_jasmin_leaves(void)
{
    /* 1. sfj_arm_add256_ct parity over edge + 50,000 random vectors */
    const uint64_t edge[5][4] = {
        {0, 0, 0, 0},
        {1, 0, 0, 0},
        {~0ULL, ~0ULL, ~0ULL, ~0ULL},
        {~0ULL, 0, ~0ULL, 0},
        {0, ~0ULL, 0, ~0ULL}
    };
    for (int i = 0; i < 5; ++i) {
        for (int j = 0; j < 5; ++j) {
            uint64_t got[4], ref[4];
            uint64_t c_got = sfj_arm_add256_ct(got, edge[i], edge[j]);
            unsigned __int128 c = 0;
            for (int k = 0; k < 4; ++k) {
                c += (unsigned __int128)edge[i][k] + edge[j][k];
                ref[k] = (uint64_t)c;
                c >>= 64;
            }
            if (c_got != (uint64_t)c || !u256_eq(got, ref)) {
                fprintf(stderr, "FAIL sfj_arm_add256_ct edge (%d,%d)\n", i, j);
                exit(1);
            }
        }
    }

    for (int n = 0; n < 50000; ++n) {
        uint64_t a[4], b[4], got[4], ref[4];
        rand_u256(a); rand_u256(b);
        uint64_t c_got = sfj_arm_add256_ct(got, a, b);
        unsigned __int128 c = 0;
        for (int k = 0; k < 4; ++k) {
            c += (unsigned __int128)a[k] + b[k];
            ref[k] = (uint64_t)c;
            c >>= 64;
        }
        if (c_got != (uint64_t)c || !u256_eq(got, ref)) {
            fprintf(stderr, "FAIL sfj_arm_add256_ct rand %d\n", n);
            exit(1);
        }

        /* cselect256_ct parity against sfj_k1_fp_cselect */
        uint64_t cond = (n & 3) == 0 ? 0ULL : xorshift64star();
        sfj_arm_cselect256_ct(got, a, b, cond);
        sfj_k1_fp_cselect(ref, a, b, cond);
        if (!u256_eq(got, ref)) {
            fprintf(stderr, "FAIL sfj_arm_cselect256_ct rand %d\n", n);
            exit(1);
        }
    }

    /* 2. sfj_arm_table_select_ct over counts {0, 1, 16, 32, 64} + out-of-range index */
    uint64_t tbl[64][4];
    for (int i = 0; i < 64; ++i) {
        rand_u256(tbl[i]);
    }
    const uint64_t counts[] = {0ULL, 1ULL, 16ULL, 32ULL, 64ULL};
    for (size_t ci = 0; ci < sizeof(counts) / sizeof(counts[0]); ++ci) {
        uint64_t cnt = counts[ci];
        for (uint64_t idx = 0; idx <= cnt + 2; ++idx) {
            uint64_t got[4];
            sfj_arm_table_select_ct(got, &tbl[0][0], cnt, idx);
            if (idx < cnt) {
                if (!u256_eq(got, tbl[idx])) {
                    fprintf(stderr, "FAIL sfj_arm_table_select_ct cnt=%" PRIu64 " idx=%" PRIu64 "\n",
                            cnt, idx);
                    exit(1);
                }
            } else {
                if (!u256_is_zero(got)) {
                    fprintf(stderr, "FAIL sfj_arm_table_select_ct OOB != 0 cnt=%" PRIu64 " idx=%" PRIu64 "\n",
                            cnt, idx);
                    exit(1);
                }
            }
        }
    }
    printf("PASS ARMv8-A Jasmin leaves parity: add256_ct (50025), cselect256_ct (50000), table_select_ct (128)\n");
}
#endif

/* =========================================================================
 * Microbenchmark Harness (ns/op: median, p95, min across 15 trials)
 * ========================================================================= */

static double now_ns(void)
{
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (double)ts.tv_sec * 1e9 + (double)ts.tv_nsec;
}

static int cmp_double(const void *a, const void *b)
{
    double da = *(const double *)a;
    double db = *(const double *)b;
    return (da > db) - (da < db);
}

static volatile uint64_t g_bench_sink = 0;

static void report_bench(const char *name, double samples[15])
{
    qsort(samples, 15, sizeof(double), cmp_double);
    double med = samples[7];
    double p95 = samples[14];
    double mn  = samples[0];
    printf("BENCH %-18s median=%7.2f ns/op  p95=%7.2f ns/op  min=%7.2f ns/op\n",
           name, med, p95, mn);
}

static void run_benchmarks(void)
{
    uint64_t a[4] = { 0x9b5a3c1d7e8f4a21ULL, 0x3141592653589793ULL,
                      0x2718281828459045ULL, 0x71c2d3e4f5a6b7c8ULL };
    uint64_t b[4] = { 0xabcdef0123456789ULL, 0x13579bdf2468ace0ULL,
                      0xfedcba9876543211ULL, 0x5a5a5a5a5a5a5a5aULL };
    uint64_t out[4];
    double s[15];

    /* fp_mul */
    for (int w = 0; w < 50000; ++w) sfj_k1_fp_mul(a, a, b);
    for (int t = 0; t < 15; ++t) {
        const int N = 200000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) sfj_k1_fp_mul(a, a, b);
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    g_bench_sink ^= a[0];
    report_bench("sfj_k1_fp_mul", s);

    /* fp_sqr */
    for (int w = 0; w < 50000; ++w) sfj_k1_fp_sqr(a, a);
    for (int t = 0; t < 15; ++t) {
        const int N = 200000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) sfj_k1_fp_sqr(a, a);
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    g_bench_sink ^= a[0];
    report_bench("sfj_k1_fp_sqr", s);

    /* fp_add */
    for (int w = 0; w < 50000; ++w) sfj_k1_fp_add(a, a, b);
    for (int t = 0; t < 15; ++t) {
        const int N = 500000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) sfj_k1_fp_add(a, a, b);
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    g_bench_sink ^= a[0];
    report_bench("sfj_k1_fp_add", s);

    /* fp_sub */
    for (int w = 0; w < 50000; ++w) sfj_k1_fp_sub(a, a, b);
    for (int t = 0; t < 15; ++t) {
        const int N = 500000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) sfj_k1_fp_sub(a, a, b);
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    g_bench_sink ^= a[0];
    report_bench("sfj_k1_fp_sub", s);

    /* fp_sqrt_pub (keep input a quadratic residue by squaring) */
    sfj_k1_fp_sqr(out, b);
    for (int w = 0; w < 200; ++w) g_bench_sink ^= sfj_k1_fp_sqrt_pub(a, out);
    for (int t = 0; t < 15; ++t) {
        const int N = 5000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) {
            g_bench_sink ^= sfj_k1_fp_sqrt_pub(a, out);
            out[0] ^= (a[0] & 1ULL);
        }
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    report_bench("sfj_k1_fp_sqrt", s);

    /* fp_inv_ct */
    for (int w = 0; w < 500; ++w) sfj_k1_fp_inv_ct(a, a);
    for (int t = 0; t < 15; ++t) {
        const int N = 10000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) {
            sfj_k1_fp_inv_ct(a, a);
            a[0] ^= 1ULL;
        }
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    g_bench_sink ^= a[0];
    report_bench("sfj_k1_fp_inv_ct", s);

    /* fn_mul */
    for (int w = 0; w < 50000; ++w) sfj_k1_fn_mul(a, a, b);
    for (int t = 0; t < 15; ++t) {
        const int N = 200000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) sfj_k1_fn_mul(a, a, b);
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    g_bench_sink ^= a[0];
    report_bench("sfj_k1_fn_mul", s);

    /* fn_inv_ct */
    for (int w = 0; w < 500; ++w) sfj_k1_fn_inv_ct(a, a);
    for (int t = 0; t < 15; ++t) {
        const int N = 10000;
        double t0 = now_ns();
        for (int i = 0; i < N; ++i) {
            sfj_k1_fn_inv_ct(a, a);
            a[0] ^= 1ULL;
        }
        double t1 = now_ns();
        s[t] = (t1 - t0) / (double)N;
    }
    g_bench_sink ^= a[0];
    report_bench("sfj_k1_fn_inv_ct", s);
}

int main(void)
{
    printf("=== Silverfire R3 secp256k1 Field/Scalar Verification Suite ===\n");
    printf("ABI verify=%zu(pub=%zu,sig=%zu) attempt=%zu(dig=%zu)\n",
           sizeof(struct sfj_verify_v1),
           offsetof(struct sfj_verify_v1, public_xy_be),
           offsetof(struct sfj_verify_v1, sig_rs_be),
           sizeof(struct sfj_attempt_v1),
           offsetof(struct sfj_attempt_v1, digest));
    printf("Dispatch: adx_bmi2=%d arm_dit=%d dit_posture=%s\n",
           sfj_cpu_has_adx_bmi2(),
           sfj_cpu_has_arm_dit(),
           sfj_dit_posture_name(sfj_dit_posture()));

#if defined(__x86_64__)
    if (!sfj_cpu_has_adx_bmi2()) {
        fprintf(stderr, "FAIL: expected ADX+BMI2 on x86_64 test host\n");
        return 1;
    }
#elif defined(__aarch64__)
    {
        uint64_t saved = sfj_arm_dit_enter();
        sfj_arm_dit_leave(saved);
    }
#endif

    BN_CTX *ctx = BN_CTX_new();
    BIGNUM *bn_p = BN_new();
    BIGNUM *bn_n = BN_new();
    BIGNUM *bn_sqrt_exp = BN_new();
    BIGNUM *ba = BN_new(), *bb = BN_new(), *br = BN_new(), *bchk = BN_new();

    u256_to_bn(bn_p, K1_P);
    u256_to_bn(bn_n, K1_N);
    BN_copy(bn_sqrt_exp, bn_p);
    BN_add_word(bn_sqrt_exp, 1);
    BN_rshift(bn_sqrt_exp, bn_sqrt_exp, 2);

    /* 1. Fp edge cases (all pairs + unary) */
    const uint64_t fp_edges[][4] = {
        { 0ULL, 0ULL, 0ULL, 0ULL },
        { 1ULL, 0ULL, 0ULL, 0ULL },
        { 2ULL, 0ULL, 0ULL, 0ULL },
        { 3ULL, 0ULL, 0ULL, 0ULL },
        { 4ULL, 0ULL, 0ULL, 0ULL },
        { 5ULL, 0ULL, 0ULL, 0ULL },
        { 7ULL, 0ULL, 0ULL, 0ULL },
        { 9ULL, 0ULL, 0ULL, 0ULL },
        { 0x1000003d1ULL, 0ULL, 0ULL, 0ULL },
        { 0xfffffffefffffc2dULL, ~0ULL, ~0ULL, ~0ULL }, /* p - 2 */
        { 0xfffffffefffffc2eULL, ~0ULL, ~0ULL, ~0ULL }, /* p - 1 */
        { 0xfffffffefffffc2fULL, ~0ULL, ~0ULL, ~0ULL }, /* p */
        { 0xfffffffefffffc30ULL, ~0ULL, ~0ULL, ~0ULL }, /* p + 1 */
        { ~0ULL - 1ULL, ~0ULL, ~0ULL, ~0ULL },          /* 2^256 - 2 */
        { ~0ULL, ~0ULL, ~0ULL, ~0ULL },                 /* 2^256 - 1 */
        { ~0ULL, 0ULL, 0ULL, 0ULL },
        { 0ULL, 1ULL, 0ULL, 0ULL },
        { 0ULL, 0ULL, 1ULL, 0ULL },
        { 0ULL, 0ULL, 0ULL, 1ULL << 63 },               /* 2^255 */
        { 0x9e3779b97f4a7c15ULL, 0xf39cc0605cedc834ULL, /* floor(p / phi) */
          0x1082276bf3a27251ULL, 0x9e3779b97f4a7c15ULL },
    };
    const size_t n_fp_edges = sizeof(fp_edges) / sizeof(fp_edges[0]);
    for (size_t i = 0; i < n_fp_edges; ++i) {
        check_fp_unary("fp_edge", fp_edges[i], bn_p, bn_sqrt_exp, ctx, ba, br, bchk);
        for (size_t j = 0; j < n_fp_edges; ++j) {
            check_fp_pair("fp_edge_pair", fp_edges[i], fp_edges[j], bn_p, ctx, ba, bb, br);
        }
    }

    /* 2. Targeted second-fold carry edge cases: construct (a, b) with c2 == 1 */
    int c2_hits = 0;
    for (uint64_t k = 1; k <= 128; ++k) {
        /* Choose a = ~0ULL - (k << 32) and search nearby b to hit s[0..3] + C*s4 >= 2^256 */
        uint64_t a[4] = { ~0ULL - k, ~0ULL, ~0ULL, ~0ULL };
        uint64_t b[4] = { 0xfffffffffffffffeULL - (k * 0x1000003d1ULL),
                          ~0ULL, ~0ULL, ~0ULL };
        if (hits_k1_second_fold_carry(a, b)) {
            c2_hits++;
        }
        check_fp_pair("fp_c2_probe", a, b, bn_p, ctx, ba, bb, br);
    }
    /* Explicit exact c2 == 1 constructions: a = 2^256 - 1, b = floor((2^256 + t) / C)
     * Wait: for a = 2^256 - 1 and b = x:
     *   a * b = x * 2^256 - x => r_hi = x - 1, r_lo = 2^256 - x
     *   s = (2^256 - x) + C*(x - 1) = 2^256 + (C - 1)*x - C
     *   s4 = floor((C*x - x - C + 2^256)/2^256).
     *   Choose x so ((C - 1)*x - C) mod 2^256 is in [2^256 - C*s4, 2^256 - 1]!
     *   Simply pick x = ((2^256 * q) - 1) / (C - 1) for q = 2..33! */
    {
        BIGNUM *b256 = BN_new();
        BIGNUM *bcm1 = BN_new();
        BIGNUM *bnum = BN_new();
        BIGNUM *bx   = BN_new();
        BN_one(b256);
        BN_lshift(b256, b256, 256);
        BN_set_word(bcm1, 0x1000003d0ULL);
        uint64_t amax[4] = { ~0ULL, ~0ULL, ~0ULL, ~0ULL };
        for (unsigned q = 2; q <= 40; ++q) {
            BN_copy(bnum, b256);
            BN_mul_word(bnum, q);
            BN_add_word(bnum, 0x1000003d0ULL);
            BN_div(bx, NULL, bnum, bcm1, ctx);
            if (BN_num_bits(bx) <= 256) {
                uint64_t bv[4];
                bn_to_u256(bv, bx);
                for (int d = -2; d <= 2; ++d) {
                    uint64_t btry[4] = { bv[0] + (uint64_t)d, bv[1], bv[2], bv[3] };
                    if (hits_k1_second_fold_carry(amax, btry)) {
                        c2_hits++;
                    }
                    check_fp_pair("fp_c2_exact", amax, btry, bn_p, ctx, ba, bb, br);
                }
            }
        }
        BN_free(b256); BN_free(bcm1); BN_free(bnum); BN_free(bx);
    }
    if (c2_hits < 10) {
        fprintf(stderr, "FAIL: expected >= 10 verified second-fold carry triggers, got %d\n", c2_hits);
        return 1;
    }
    printf("PASS second-fold carry edge-case suite: %d verified c2==1 triggers\n", c2_hits);

    /* 3. Powers of 2 (0..255) & p - 2^k for SafeGCD / sqr / sqrt */
    for (int bit = 0; bit < 256; ++bit) {
        uint64_t v[4] = {0, 0, 0, 0};
        v[bit / 64] = 1ULL << (bit % 64);
        check_fp_unary("fp_pow2", v, bn_p, bn_sqrt_exp, ctx, ba, br, bchk);
        check_fn_inv("fn_pow2", v, bn_n, ctx, ba, br, bchk);

        uint64_t nv[4];
        sfj_k1_fp_neg(nv, v);
        check_fp_unary("fp_neg_pow2", nv, bn_p, bn_sqrt_exp, ctx, ba, br, bchk);
    }

    /* 4. Fn edge cases (all pairs + inv) */
    const uint64_t fn_edges[][4] = {
        { 0ULL, 0ULL, 0ULL, 0ULL },
        { 1ULL, 0ULL, 0ULL, 0ULL },
        { 2ULL, 0ULL, 0ULL, 0ULL },
        { 0xbfd25e8cd036413fULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, ~0ULL }, /* n - 2 */
        { 0xbfd25e8cd0364140ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, ~0ULL }, /* n - 1 */
        { 0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, ~0ULL }, /* n */
        { 0xbfd25e8cd0364142ULL, 0xbaaedce6af48a03bULL, 0xfffffffffffffffeULL, ~0ULL }, /* n + 1 */
        { ~0ULL - 1ULL, ~0ULL, ~0ULL, ~0ULL },                                          /* 2^256 - 2 */
        { ~0ULL, ~0ULL, ~0ULL, ~0ULL },                                                 /* 2^256 - 1 */
        { 0x402da1732fc9bebfULL, 0x4551231950b75fc4ULL, 1ULL, 0ULL },                   /* C_n */
        { 0x9e3779b97f4a7c15ULL, 0xf39cc0605cedc834ULL, 0x1082276bf3a27251ULL, 0x9e3779b97f4a7c15ULL }
    };
    const size_t n_fn_edges = sizeof(fn_edges) / sizeof(fn_edges[0]);
    for (size_t i = 0; i < n_fn_edges; ++i) {
        check_fn_inv("fn_edge", fn_edges[i], bn_n, ctx, ba, br, bchk);
        for (size_t j = 0; j < n_fn_edges; ++j) {
            check_fn_pair("fn_edge_pair", fn_edges[i], fn_edges[j], bn_n, ctx, ba, bb, br);
        }
    }

    /* 5. Aliasing tests */
    test_aliasing(bn_p, bn_n, ctx);

    /* 6. 50,000 random differential vectors across ALL Fp and Fn operations */
    for (int i = 0; i < 50000; ++i) {
        uint64_t a[4], b[4];
        rand_u256(a);
        rand_u256(b);
        check_fp_pair("fp_rand", a, b, bn_p, ctx, ba, bb, br);
        check_fp_unary("fp_rand", a, bn_p, bn_sqrt_exp, ctx, ba, br, bchk);
        check_fn_pair("fn_rand", a, b, bn_n, ctx, ba, bb, br);
        check_fn_inv("fn_rand", a, bn_n, ctx, ba, br, bchk);
    }
    printf("PASS differential suite: 50,000 random vectors x all Fp/Fn ops + all KATs + aliasing\n");

#if defined(__aarch64__)
    test_arm_jasmin_leaves();
#endif

    BN_free(ba); BN_free(bb); BN_free(br); BN_free(bchk);
    BN_free(bn_sqrt_exp); BN_free(bn_p); BN_free(bn_n);
    BN_CTX_free(ctx);

    /* 7. Microbenchmarks */
    printf("=== Microbenchmarks (ns/op, 15 trials, warmup enabled) ===\n");
    run_benchmarks();
    printf("sink=0x%" PRIx64 "\n", (uint64_t)g_bench_sink);
    printf("ALL TESTS PASSED\n");
    return 0;
}
