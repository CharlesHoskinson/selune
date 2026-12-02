/*
 * NIST P-256 Fp & Fn 4x64 Montgomery + SafeGCD Exhaustive KAT, Edge-Case,
 * 50,000-Vector OpenSSL BIGNUM Differential Oracle, and ns/op Microbenchmark.
 *
 * Self-contained extern prototypes (zero dependency on sf_jasmin_abi.h) so
 * identical test binaries link against either:
 *   - x86-64 Jasmin assembly: gen/x86_64/p256_fp_mont.s + gen/x86_64/p256_fn_mont.s
 *   - AArch64 C11 hybrid:     csrc/aarch64/p256_field_ct.c + csrc/aarch64/p256_field_pub.c
 */

#define _POSIX_C_SOURCE 200809L

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#include <openssl/bn.h>

/* ============================================================================
 * Direct extern ABI declarations (SysV AMD64 & AAPCS64)
 * ============================================================================ */

extern void sfj_p256_fp_to_mont(uint64_t out[4], const uint64_t a[4]);
extern void sfj_p256_fp_from_mont(uint64_t out[4], const uint64_t a[4]);
extern void sfj_p256_fp_mul_mont(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sfj_p256_fp_sqr_mont(uint64_t out[4], const uint64_t a[4]);
extern void sfj_p256_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sfj_p256_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sfj_p256_fp_neg(uint64_t out[4], const uint64_t a[4]);
extern void sfj_p256_fp_cselect(uint64_t out[4], const uint64_t a[4], const uint64_t b[4], uint64_t cond);
extern void sfj_p256_fp_inv_ct(uint64_t out[4], const uint64_t a[4]);
extern uint64_t sfj_p256_fp_sqrt_pub(uint64_t out[4], const uint64_t a[4]);

extern void sfj_p256_fn_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sfj_p256_fn_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sfj_p256_fn_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]);
extern void sfj_p256_fn_inv_ct(uint64_t out[4], const uint64_t a[4]);

/* ============================================================================
 * Constants & Helpers
 * ============================================================================ */

static const uint64_t P256_P[4] = {
    0xFFFFFFFFFFFFFFFFULL, 0x00000000FFFFFFFFULL,
    0x0000000000000000ULL, 0xFFFFFFFF00000001ULL
};

static const uint64_t P256_FP_R[4] = {
    0x0000000000000001ULL, 0xFFFFFFFF00000000ULL,
    0xFFFFFFFFFFFFFFFFULL, 0x00000000FFFFFFFEULL
};

static const uint64_t P256_FP_R2[4] = {
    0x0000000000000003ULL, 0xFFFFFFFBFFFFFFFFULL,
    0xFFFFFFFFFFFFFFFEULL, 0x00000004FFFFFFFDULL
};

static const uint64_t P256_N[4] = {
    0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E84ULL,
    0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL
};

static const uint64_t P256_N0_PRIME = 0xCCD1C8AAEE00BC4FULL;

static const uint64_t P256_FN_R[4] = {
    0x0C46353D039CDAAFULL, 0x4319055258E8617BULL,
    0x0000000000000000ULL, 0x00000000FFFFFFFFULL
};

static const uint64_t P256_FN_R2[4] = {
    0x83244C95BE79EEA2ULL, 0x4699799C49BD6FA6ULL,
    0x2845B2392B6BEC59ULL, 0x66E12D94F3D95620ULL
};

/* Deterministic SplitMix64 PRNG (pinned seed for reproducible 50,000-vector runs) */
static uint64_t g_prng_state = 0x517CC1B727220A95ULL;

static uint64_t rng_next_u64(void) {
    uint64_t z = (g_prng_state += 0x9E3779B97F4A7C15ULL);
    z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9ULL;
    z = (z ^ (z >> 27)) * 0x94D049BB133111EBULL;
    return z ^ (z >> 31);
}

static int u256_cmp(const uint64_t a[4], const uint64_t b[4]) {
    for (int i = 3; i >= 0; --i) {
        if (a[i] < b[i]) return -1;
        if (a[i] > b[i]) return 1;
    }
    return 0;
}

static int u256_eq(const uint64_t a[4], const uint64_t b[4]) {
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

static int u256_is_zero(const uint64_t a[4]) {
    return (a[0] | a[1] | a[2] | a[3]) == 0ULL;
}

static void u256_print(const char *label, const uint64_t a[4]) {
    fprintf(stderr, "  %s = 0x%016llx_%016llx_%016llx_%016llx\n",
            label,
            (unsigned long long)a[3], (unsigned long long)a[2],
            (unsigned long long)a[1], (unsigned long long)a[0]);
}

static void u256_to_bn(BIGNUM *bn, const uint64_t a[4]) {
    uint8_t be[32];
    for (int i = 0; i < 4; ++i) {
        uint64_t v = a[3 - i];
        be[i * 8 + 0] = (uint8_t)(v >> 56);
        be[i * 8 + 1] = (uint8_t)(v >> 48);
        be[i * 8 + 2] = (uint8_t)(v >> 40);
        be[i * 8 + 3] = (uint8_t)(v >> 32);
        be[i * 8 + 4] = (uint8_t)(v >> 24);
        be[i * 8 + 5] = (uint8_t)(v >> 16);
        be[i * 8 + 6] = (uint8_t)(v >> 8);
        be[i * 8 + 7] = (uint8_t)(v);
    }
    if (!BN_bin2bn(be, 32, bn)) {
        fprintf(stderr, "FATAL: BN_bin2bn failed\n");
        exit(2);
    }
}

static void bn_to_u256(uint64_t out[4], const BIGNUM *bn) {
    uint8_t be[32];
    if (BN_bn2binpad(bn, be, 32) != 32) {
        fprintf(stderr, "FATAL: BN_bn2binpad failed\n");
        exit(2);
    }
    for (int i = 0; i < 4; ++i) {
        int off = (3 - i) * 8;
        out[i] = ((uint64_t)be[off + 0] << 56) | ((uint64_t)be[off + 1] << 48) |
                 ((uint64_t)be[off + 2] << 40) | ((uint64_t)be[off + 3] << 32) |
                 ((uint64_t)be[off + 4] << 24) | ((uint64_t)be[off + 5] << 16) |
                 ((uint64_t)be[off + 6] << 8)  | ((uint64_t)be[off + 7]);
    }
}

static void rng_canonical(uint64_t out[4], const uint64_t mod[4]) {
    do {
        out[0] = rng_next_u64();
        out[1] = rng_next_u64();
        out[2] = rng_next_u64();
        out[3] = rng_next_u64();
    } while (u256_cmp(out, mod) >= 0);
}

static void fail_mismatch(
    const char *op, int idx,
    const uint64_t a[4], const uint64_t b[4],
    const uint64_t got[4], const uint64_t exp[4])
{
    fprintf(stderr, "FAIL [%s] case #%d\n", op, idx);
    if (a) u256_print("a  ", a);
    if (b) u256_print("b  ", b);
    u256_print("got", got);
    u256_print("exp", exp);
    exit(1);
}

static void check_canonical(const char *op, int idx, const uint64_t got[4], const uint64_t mod[4]) {
    if (u256_cmp(got, mod) >= 0) {
        fprintf(stderr, "FAIL [%s] case #%d NON-CANONICAL output >= modulus!\n", op, idx);
        u256_print("got", got);
        u256_print("mod", mod);
        exit(1);
    }
}

/* ============================================================================
 * Test Suite: KAT, Extreme Carry Edge Cases, Aliasing, and 50,000 Diff Vectors
 * ============================================================================ */

static void check_fp_pair(
    BN_CTX *ctx, const BIGNUM *bn_p, const BIGNUM *bn_r, const BIGNUM *bn_rinv,
    const BIGNUM *bn_euler_exp,
    int idx, const uint64_t a[4], const uint64_t b[4], int check_expensive)
{
    BIGNUM *ba = BN_new(), *bb = BN_new(), *be = BN_new(), *bt = BN_new();
    uint64_t got[4], exp[4];

    u256_to_bn(ba, a);
    u256_to_bn(bb, b);

    /* 1. to_mont: a * R mod p */
    sfj_p256_fp_to_mont(got, a);
    check_canonical("fp_to_mont", idx, got, P256_P);
    BN_mod_mul(be, ba, bn_r, bn_p, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fp_to_mont", idx, a, NULL, got, exp);

    /* 2. from_mont: a * R^-1 mod p */
    sfj_p256_fp_from_mont(got, a);
    check_canonical("fp_from_mont", idx, got, P256_P);
    BN_mod_mul(be, ba, bn_rinv, bn_p, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fp_from_mont", idx, a, NULL, got, exp);

    /* 3. Round-trip: from_mont(to_mont(a)) == a */
    uint64_t rt[4];
    sfj_p256_fp_to_mont(rt, a);
    sfj_p256_fp_from_mont(rt, rt); /* also tests aliasing out == a */
    check_canonical("fp_mont_rt", idx, rt, P256_P);
    if (!u256_eq(rt, a)) fail_mismatch("fp_mont_rt", idx, a, NULL, rt, a);

    /* 4. mul_mont: a * b * R^-1 mod p */
    sfj_p256_fp_mul_mont(got, a, b);
    check_canonical("fp_mul_mont", idx, got, P256_P);
    BN_mod_mul(bt, ba, bb, bn_p, ctx);
    BN_mod_mul(be, bt, bn_rinv, bn_p, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fp_mul_mont", idx, a, b, got, exp);

    /* 5. sqr_mont: a^2 * R^-1 mod p */
    sfj_p256_fp_sqr_mont(got, a);
    check_canonical("fp_sqr_mont", idx, got, P256_P);
    BN_mod_sqr(bt, ba, bn_p, ctx);
    BN_mod_mul(be, bt, bn_rinv, bn_p, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fp_sqr_mont", idx, a, NULL, got, exp);

    /* 6. add: (a + b) mod p */
    sfj_p256_fp_add(got, a, b);
    check_canonical("fp_add", idx, got, P256_P);
    BN_mod_add(be, ba, bb, bn_p, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fp_add", idx, a, b, got, exp);

    /* 7. sub: (a - b) mod p */
    sfj_p256_fp_sub(got, a, b);
    check_canonical("fp_sub", idx, got, P256_P);
    BN_mod_sub(be, ba, bb, bn_p, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fp_sub", idx, a, b, got, exp);

    /* 8. neg: (-a) mod p */
    sfj_p256_fp_neg(got, a);
    check_canonical("fp_neg", idx, got, P256_P);
    BN_zero(bt);
    BN_mod_sub(be, bt, ba, bn_p, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fp_neg", idx, a, NULL, got, exp);

    /* 9. cselect: cond==0 -> a, cond!=0 -> b */
    sfj_p256_fp_cselect(got, a, b, 0ULL);
    if (!u256_eq(got, a)) fail_mismatch("fp_cselect(0)", idx, a, b, got, a);
    sfj_p256_fp_cselect(got, a, b, 1ULL);
    if (!u256_eq(got, b)) fail_mismatch("fp_cselect(1)", idx, a, b, got, b);
    sfj_p256_fp_cselect(got, a, b, 0x8000000000000000ULL);
    if (!u256_eq(got, b)) fail_mismatch("fp_cselect(msb)", idx, a, b, got, b);

    if (check_expensive) {
        /* 10. inv_ct: a^-1 mod p (and inv(0) == 0) */
        sfj_p256_fp_inv_ct(got, a);
        check_canonical("fp_inv_ct", idx, got, P256_P);
        if (u256_is_zero(a)) {
            uint64_t z[4] = {0, 0, 0, 0};
            if (!u256_eq(got, z)) fail_mismatch("fp_inv_ct(0)", idx, a, NULL, got, z);
        } else {
            if (!BN_mod_inverse(be, ba, bn_p, ctx)) {
                fprintf(stderr, "FATAL: BN_mod_inverse failed on nonzero Fp\n");
                exit(2);
            }
            bn_to_u256(exp, be);
            if (!u256_eq(got, exp)) fail_mismatch("fp_inv_ct", idx, a, NULL, got, exp);
        }

        /* 11. sqrt_pub: y^2 == a mod p iff QR, else returns 0 and writes 0 */
        uint64_t ok = sfj_p256_fp_sqrt_pub(got, a);
        check_canonical("fp_sqrt_pub", idx, got, P256_P);
        if (u256_is_zero(a)) {
            uint64_t z[4] = {0, 0, 0, 0};
            if (ok != 1ULL || !u256_eq(got, z)) fail_mismatch("fp_sqrt_pub(0)", idx, a, NULL, got, z);
        } else {
            /* Legendre symbol a^((p-1)/2) mod p: 1 => QR, p-1 => QNR */
            BN_mod_exp(bt, ba, bn_euler_exp, bn_p, ctx);
            int is_qr = BN_is_one(bt);
            if ((int)ok != is_qr) {
                fprintf(stderr, "FAIL [fp_sqrt_pub] case #%d QR flag mismatch got=%llu exp=%d\n",
                        idx, (unsigned long long)ok, is_qr);
                u256_print("a", a);
                exit(1);
            }
            if (is_qr) {
                u256_to_bn(bt, got);
                BN_mod_sqr(be, bt, bn_p, ctx);
                if (BN_cmp(be, ba) != 0) {
                    bn_to_u256(exp, be);
                    fail_mismatch("fp_sqrt_pub(y^2!=a)", idx, a, NULL, exp, a);
                }
            } else {
                uint64_t z[4] = {0, 0, 0, 0};
                if (!u256_eq(got, z)) fail_mismatch("fp_sqrt_pub(QNR!=0)", idx, a, NULL, got, z);
            }
        }
    }

    BN_free(ba); BN_free(bb); BN_free(be); BN_free(bt);
}

static void check_fn_pair(
    BN_CTX *ctx, const BIGNUM *bn_n,
    int idx, const uint64_t a[4], const uint64_t b[4], int check_inv)
{
    BIGNUM *ba = BN_new(), *bb = BN_new(), *be = BN_new();
    uint64_t got[4], exp[4];

    u256_to_bn(ba, a);
    u256_to_bn(bb, b);

    /* 1. fn_mul: (a * b) mod n */
    sfj_p256_fn_mul(got, a, b);
    check_canonical("fn_mul", idx, got, P256_N);
    BN_mod_mul(be, ba, bb, bn_n, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fn_mul", idx, a, b, got, exp);

    /* 2. fn_add: (a + b) mod n */
    sfj_p256_fn_add(got, a, b);
    check_canonical("fn_add", idx, got, P256_N);
    BN_mod_add(be, ba, bb, bn_n, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fn_add", idx, a, b, got, exp);

    /* 3. fn_sub: (a - b) mod n */
    sfj_p256_fn_sub(got, a, b);
    check_canonical("fn_sub", idx, got, P256_N);
    BN_mod_sub(be, ba, bb, bn_n, ctx);
    bn_to_u256(exp, be);
    if (!u256_eq(got, exp)) fail_mismatch("fn_sub", idx, a, b, got, exp);

    if (check_inv) {
        /* 4. fn_inv_ct: a^-1 mod n (and inv(0) == 0) */
        sfj_p256_fn_inv_ct(got, a);
        check_canonical("fn_inv_ct", idx, got, P256_N);
        if (u256_is_zero(a)) {
            uint64_t z[4] = {0, 0, 0, 0};
            if (!u256_eq(got, z)) fail_mismatch("fn_inv_ct(0)", idx, a, NULL, got, z);
        } else {
            if (!BN_mod_inverse(be, ba, bn_n, ctx)) {
                fprintf(stderr, "FATAL: BN_mod_inverse failed on nonzero Fn\n");
                exit(2);
            }
            bn_to_u256(exp, be);
            if (!u256_eq(got, exp)) fail_mismatch("fn_inv_ct", idx, a, NULL, got, exp);
        }
    }

    BN_free(ba); BN_free(bb); BN_free(be);
}

static void test_aliasing(BN_CTX *ctx, const BIGNUM *bn_p, const BIGNUM *bn_n,
                          const BIGNUM *bn_rinv)
{
    uint64_t a[4] = { 0xCAFEBABE12345678ULL, 0xDEADBEEF87654321ULL,
                      0x0123456789ABCDEFULL, 0x7FFFFFFF00000001ULL };
    uint64_t b[4] = { 0xFFFFFFFFFFFFFFFEULL, 0x00000000FFFFFFFFULL,
                      0x0000000000000000ULL, 0xFFFFFFFF00000000ULL };
    uint64_t ref[4], x[4], y[4];

    /* fp_mul_mont: out==a, out==b, out==a==b */
    sfj_p256_fp_mul_mont(ref, a, b);
    memcpy(x, a, 32); sfj_p256_fp_mul_mont(x, x, b);
    if (!u256_eq(x, ref)) fail_mismatch("alias fp_mul_mont out==a", 0, a, b, x, ref);
    memcpy(y, b, 32); sfj_p256_fp_mul_mont(y, a, y);
    if (!u256_eq(y, ref)) fail_mismatch("alias fp_mul_mont out==b", 1, a, b, y, ref);
    sfj_p256_fp_mul_mont(ref, a, a);
    memcpy(x, a, 32); sfj_p256_fp_mul_mont(x, x, x);
    if (!u256_eq(x, ref)) fail_mismatch("alias fp_mul_mont out==a==b", 2, a, a, x, ref);

    /* fp_sqr_mont: out==a */
    sfj_p256_fp_sqr_mont(ref, a);
    memcpy(x, a, 32); sfj_p256_fp_sqr_mont(x, x);
    if (!u256_eq(x, ref)) fail_mismatch("alias fp_sqr_mont", 3, a, NULL, x, ref);

    /* fp_add, fp_sub, fp_neg, fp_cselect, fp_inv_ct, fp_sqrt_pub */
    sfj_p256_fp_add(ref, a, b);
    memcpy(x, a, 32); sfj_p256_fp_add(x, x, b);
    if (!u256_eq(x, ref)) fail_mismatch("alias fp_add", 4, a, b, x, ref);
    sfj_p256_fp_sub(ref, a, b);
    memcpy(x, b, 32); sfj_p256_fp_sub(x, a, x);
    if (!u256_eq(x, ref)) fail_mismatch("alias fp_sub", 5, a, b, x, ref);
    sfj_p256_fp_neg(ref, a);
    memcpy(x, a, 32); sfj_p256_fp_neg(x, x);
    if (!u256_eq(x, ref)) fail_mismatch("alias fp_neg", 6, a, NULL, x, ref);
    memcpy(x, a, 32); sfj_p256_fp_cselect(x, x, b, 1ULL);
    if (!u256_eq(x, b)) fail_mismatch("alias fp_cselect", 7, a, b, x, b);
    sfj_p256_fp_inv_ct(ref, a);
    memcpy(x, a, 32); sfj_p256_fp_inv_ct(x, x);
    if (!u256_eq(x, ref)) fail_mismatch("alias fp_inv_ct", 8, a, NULL, x, ref);

    /* fn_mul, fn_add, fn_sub, fn_inv_ct */
    uint64_t sa[4] = { 0x1122334455667788ULL, 0x99AABBCCDDEEFF00ULL,
                       0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFE00000000ULL };
    uint64_t sb[4] = { 0xF3B9CAC2FC632550ULL, 0xBCE6FAADA7179E84ULL,
                       0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL }; /* n - 1 */
    sfj_p256_fn_mul(ref, sa, sb);
    memcpy(x, sa, 32); sfj_p256_fn_mul(x, x, sb);
    if (!u256_eq(x, ref)) fail_mismatch("alias fn_mul", 9, sa, sb, x, ref);
    sfj_p256_fn_inv_ct(ref, sa);
    memcpy(x, sa, 32); sfj_p256_fn_inv_ct(x, x);
    if (!u256_eq(x, ref)) fail_mismatch("alias fn_inv_ct", 10, sa, NULL, x, ref);

    (void)ctx; (void)bn_p; (void)bn_n; (void)bn_rinv;
}

/* ============================================================================
 * High-Resolution ns/op Microbenchmark
 * ============================================================================ */

static uint64_t now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
}

static int cmp_double(const void *a, const void *b) {
    double da = *(const double *)a;
    double db = *(const double *)b;
    return (da > db) - (da < db);
}

static volatile uint64_t g_bench_sink = 0ULL;

static void run_benchmarks(void) {
    const int TRIALS = 7;
    double samples[7];

    uint64_t a[4] = { 0x1122334455667788ULL, 0x99AABBCCDDEEFF01ULL,
                      0xFEDCBA9876543210ULL, 0x70123456789ABCDEULL };
    uint64_t b[4] = { 0x0F1E2D3C4B5A6978ULL, 0x8796A5B4C3D2E1F0ULL,
                      0x13579BDF2468ACE0ULL, 0x6123456789ABCDEFULL };
    uint64_t out[4];

    /* Warmup */
    for (int i = 0; i < 20000; ++i) {
        sfj_p256_fp_mul_mont(a, a, b);
    }

    printf("\n=== P-256 Microbenchmarks (median of %d trials, ns/op) ===\n", TRIALS);

#define BENCH_OP(NAME, ITERS, BODY) do {                                      \
    for (int _t = 0; _t < TRIALS; ++_t) {                                     \
        uint64_t _t0 = now_ns();                                              \
        for (int _i = 0; _i < (ITERS); ++_i) { BODY; }                        \
        uint64_t _t1 = now_ns();                                              \
        samples[_t] = (double)(_t1 - _t0) / (double)(ITERS);                  \
        g_bench_sink ^= out[0] ^ a[0];                                        \
    }                                                                         \
    qsort(samples, (size_t)TRIALS, sizeof(double), cmp_double);               \
    printf("BENCH %-16s median = %8.2f ns/op  (min = %8.2f, max = %8.2f)\n",  \
           (NAME), samples[TRIALS / 2], samples[0], samples[TRIALS - 1]);     \
} while (0)

    BENCH_OP("fp_mul_mont",  1000000, sfj_p256_fp_mul_mont(a, a, b));
    BENCH_OP("fp_sqr_mont",  1000000, sfj_p256_fp_sqr_mont(a, a));
    BENCH_OP("fp_add",       1000000, sfj_p256_fp_add(a, a, b));
    BENCH_OP("fp_sub",       1000000, sfj_p256_fp_sub(a, a, b));
    BENCH_OP("fp_to_mont",   1000000, sfj_p256_fp_to_mont(a, a));
    BENCH_OP("fp_from_mont", 1000000, sfj_p256_fp_from_mont(a, a));
    BENCH_OP("fp_sqrt_pub",    20000, g_bench_sink ^= sfj_p256_fp_sqrt_pub(out, a); a[0] ^= 1ULL);
    BENCH_OP("fp_inv_ct",      50000, sfj_p256_fp_inv_ct(out, a); a[0] ^= out[0] | 1ULL);

    /* Ensure canonical Fn inputs */
    a[3] &= 0x7FFFFFFF00000000ULL;
    b[3] &= 0x7FFFFFFF00000000ULL;
    BENCH_OP("fn_mul",       1000000, sfj_p256_fn_mul(a, a, b));
    BENCH_OP("fn_inv_ct",      50000, sfj_p256_fn_inv_ct(out, a); a[0] ^= out[0] | 1ULL);

#undef BENCH_OP
}

int main(void) {
    /* 0. Verify exact Montgomery inverse constant identity: n0' * n[0] == -1 mod 2^64 */
    uint64_t check_n0p = P256_N[0] * P256_N0_PRIME;
    if (check_n0p != 0xFFFFFFFFFFFFFFFFULL) {
        fprintf(stderr, "FAIL: n0' * n[0] mod 2^64 = 0x%016llx != 0xFFFFFFFFFFFFFFFF\n",
                (unsigned long long)check_n0p);
        return 1;
    }
    uint64_t check_p0p = P256_P[0] * 1ULL;
    if (check_p0p != 0xFFFFFFFFFFFFFFFFULL) {
        fprintf(stderr, "FAIL: p0' * p[0] mod 2^64 != -1\n");
        return 1;
    }

    /* 0b. Explicit Montgomery radix constant KATs */
    {
        uint64_t one[4] = { 1ULL, 0ULL, 0ULL, 0ULL }, got[4];
        sfj_p256_fp_to_mont(got, one);
        if (!u256_eq(got, P256_FP_R)) fail_mismatch("KAT fp_to_mont(1)!=R", 0, one, NULL, got, P256_FP_R);
        sfj_p256_fp_to_mont(got, P256_FP_R);
        if (!u256_eq(got, P256_FP_R2)) fail_mismatch("KAT fp_to_mont(R)!=R^2", 0, P256_FP_R, NULL, got, P256_FP_R2);
        sfj_p256_fp_from_mont(got, P256_FP_R);
        if (!u256_eq(got, one)) fail_mismatch("KAT fp_from_mont(R)!=1", 0, P256_FP_R, NULL, got, one);
        sfj_p256_fn_mul(got, P256_FN_R, P256_FN_R);
        if (!u256_eq(got, P256_FN_R2)) fail_mismatch("KAT fn_mul(R_n,R_n)!=R_n^2", 0, P256_FN_R, P256_FN_R, got, P256_FN_R2);
    }

    BN_CTX *ctx = BN_CTX_new();
    BIGNUM *bn_p = BN_new(), *bn_n = BN_new();
    BIGNUM *bn_r = BN_new(), *bn_rinv = BN_new(), *bn_euler_exp = BN_new();
    u256_to_bn(bn_p, P256_P);
    u256_to_bn(bn_n, P256_N);

    BN_one(bn_r);
    BN_lshift(bn_r, bn_r, 256);
    BN_mod_inverse(bn_rinv, bn_r, bn_p, ctx);
    BN_sub(bn_euler_exp, bn_p, BN_value_one());
    BN_rshift1(bn_euler_exp, bn_euler_exp);

    /* 1. Exhaustive Fp edge-case matrix (all pairs of extreme carry & boundary values!) */
    static const uint64_t fp_edges[][4] = {
        { 0ULL, 0ULL, 0ULL, 0ULL },                                                     /* 0 */
        { 1ULL, 0ULL, 0ULL, 0ULL },                                                     /* 1 */
        { 2ULL, 0ULL, 0ULL, 0ULL },                                                     /* 2 */
        { 3ULL, 0ULL, 0ULL, 0ULL },                                                     /* 3 (QNR test) */
        { 4ULL, 0ULL, 0ULL, 0ULL },                                                     /* 4 (QR = 2^2) */
        { 0xFFFFFFFFFFFFFFFEULL, 0x00000000FFFFFFFFULL, 0ULL, 0xFFFFFFFF00000001ULL },  /* p - 1 */
        { 0xFFFFFFFFFFFFFFFDULL, 0x00000000FFFFFFFFULL, 0ULL, 0xFFFFFFFF00000001ULL },  /* p - 2 */
        { 0xFFFFFFFFFFFFFFFCULL, 0x00000000FFFFFFFFULL, 0ULL, 0xFFFFFFFF00000001ULL },  /* p - 3 */
        { 0x0000000000000001ULL, 0xFFFFFFFF00000000ULL, 0xFFFFFFFFFFFFFFFFULL, 0x00000000FFFFFFFEULL }, /* R mod p */
        { 0x0000000000000003ULL, 0xFFFFFFFBFFFFFFFFULL, 0xFFFFFFFFFFFFFFFEULL, 0x00000004FFFFFFFDULL }, /* R^2 mod p */
        { 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFEFFFFFFFFULL }, /* max limbs below p */
        { 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0xFFFFFFFF00000000ULL }, /* high carry trigger */
        { 0xFFFFFFFFFFFFFFFFULL, 0x00000000FFFFFFFEULL, 0x0000000000000000ULL, 0xFFFFFFFF00000001ULL }, /* p - 2^64 */
        { 0x7FFFFFFFFFFFFFFFULL, 0x000000007FFFFFFFULL, 0x8000000000000000ULL, 0x7FFFFFFF80000000ULL }, /* (p-1)/2 */
        { 0xAAAAAAAAAAAAAAAAULL, 0x5555555555555555ULL, 0xAAAAAAAAAAAAAAAAULL, 0x5555555555555555ULL }, /* alt bits (SafeGCD stress) */
        { 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0x0000000000000000ULL, 0xFFFFFFFE00000001ULL }, /* 5th-limb carry stress */
    };
    const int n_fp_edges = (int)(sizeof(fp_edges) / sizeof(fp_edges[0]));
    int edge_idx = 0;
    for (int i = 0; i < n_fp_edges; ++i) {
        for (int j = 0; j < n_fp_edges; ++j) {
            check_fp_pair(ctx, bn_p, bn_r, bn_rinv, bn_euler_exp,
                          edge_idx++, fp_edges[i], fp_edges[j], (j == 0));
        }
    }

    /* Explicit Montgomery 5th-limb carry trigger check:
     * Verify (p - 1) * (p - 1) * R^-1 mod p == R^-1 mod p (since (-1)*(-1) = 1),
     * AND (p - 1) + (p - 1) mod p == p - 2! */
    {
        uint64_t pm1[4] = { P256_P[0] - 1ULL, P256_P[1], P256_P[2], P256_P[3] };
        uint64_t r_mont[4], prod[4], out_norm[4], one[4] = { 1ULL, 0ULL, 0ULL, 0ULL };
        sfj_p256_fp_to_mont(r_mont, pm1); /* (-1) * R mod p = p - R mod p */
        sfj_p256_fp_mul_mont(prod, r_mont, r_mont); /* (+1) * R mod p */
        sfj_p256_fp_from_mont(out_norm, prod);
        if (!u256_eq(out_norm, one)) {
            fail_mismatch("fp_mont (-1)*(-1)!=1", 0, pm1, pm1, out_norm, one);
        }
        /* Also test sqr_mont(p - 1) directly (highest possible 512-bit input!) */
        uint64_t s1[4], s2[4];
        sfj_p256_fp_sqr_mont(s1, pm1);
        sfj_p256_fp_mul_mont(s2, pm1, pm1);
        if (!u256_eq(s1, s2)) {
            fail_mismatch("fp_sqr_mont(p-1)!=fp_mul_mont(p-1,p-1)", 0, pm1, pm1, s1, s2);
        }
    }

    /* 2. Exhaustive Fn edge-case matrix (all pairs of extreme carry & boundary values!) */
    static const uint64_t fn_edges[][4] = {
        { 0ULL, 0ULL, 0ULL, 0ULL },                                                     /* 0 */
        { 1ULL, 0ULL, 0ULL, 0ULL },                                                     /* 1 */
        { 2ULL, 0ULL, 0ULL, 0ULL },                                                     /* 2 */
        { 0xF3B9CAC2FC632550ULL, 0xBCE6FAADA7179E84ULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL }, /* n - 1 */
        { 0xF3B9CAC2FC63254FULL, 0xBCE6FAADA7179E84ULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL }, /* n - 2 */
        { 0x0C46353D039CDAAFULL, 0x4319055258E8617BULL, 0x0000000000000000ULL, 0x00000000FFFFFFFFULL }, /* R mod n */
        { 0x83244C95BE79EEA2ULL, 0x4699799C49BD6FA6ULL, 0x2845B2392B6BEC59ULL, 0x66E12D94F3D95620ULL }, /* R^2 mod n */
        { 0x79DCE5617E3192A8ULL, 0xDE737D56D38BCF42ULL, 0xFFFFFFFFFFFFFFFFULL, 0x7FFFFFFF80000000ULL }, /* (n-1)/2 */
        { 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFEFFFFFFFFULL }, /* max limbs below n */
        { 0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E83ULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL }, /* n - 2^64 */
        { 0xAAAAAAAAAAAAAAAAULL, 0x5555555555555555ULL, 0xAAAAAAAAAAAAAAAAULL, 0x5555555555555555ULL }, /* alt bits */
        { 0x0000000000000001ULL, 0x0000000000000000ULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFEFFFFFFFFULL }, /* carry stress */
    };
    const int n_fn_edges = (int)(sizeof(fn_edges) / sizeof(fn_edges[0]));
    int fn_edge_idx = 0;
    for (int i = 0; i < n_fn_edges; ++i) {
        for (int j = 0; j < n_fn_edges; ++j) {
            check_fn_pair(ctx, bn_n, fn_edge_idx++, fn_edges[i], fn_edges[j], (j == 0));
        }
    }

    /* 3. SafeGCD worst-case continued-fraction / Fibonacci-ratio stress inputs */
    {
        BIGNUM *f_prev = BN_new(), *f_cur = BN_new(), *f_next = BN_new();
        BN_one(f_prev); BN_one(f_cur);
        for (int k = 0; k < 370; ++k) {
            BN_add(f_next, f_prev, f_cur);
            BN_copy(f_prev, f_cur);
            BN_copy(f_cur, f_next);
            if (BN_num_bits(f_cur) >= 250 && BN_cmp(f_cur, bn_n) < 0) {
                uint64_t fib[4];
                bn_to_u256(fib, f_cur);
                check_fp_pair(ctx, bn_p, bn_r, bn_rinv, bn_euler_exp, 90000 + k, fib, fib, 1);
                check_fn_pair(ctx, bn_n, 90000 + k, fib, fib, 1);
            }
        }
        BN_free(f_prev); BN_free(f_cur); BN_free(f_next);
    }

    /* 4. Aliasing tests */
    test_aliasing(ctx, bn_p, bn_n, bn_rinv);

    /* 5. 50,000 Random Differential Vectors against OpenSSL BIGNUM */
    const int N_DIFF = 50000;
    for (int i = 0; i < N_DIFF; ++i) {
        uint64_t a[4], b[4];
        rng_canonical(a, P256_P);
        rng_canonical(b, P256_P);
        /* Run inv_ct and sqrt_pub on every 10th vector (5,000 full SafeGCD + sqrt oracle checks)
         * and mul/sqr/add/sub/neg/to_mont/from_mont/cselect on ALL 50,000 vectors! */
        int do_heavy = (i < 1000) || ((i % 10) == 0);
        check_fp_pair(ctx, bn_p, bn_r, bn_rinv, bn_euler_exp, i, a, b, do_heavy);

        rng_canonical(a, P256_N);
        rng_canonical(b, P256_N);
        check_fn_pair(ctx, bn_n, i, a, b, do_heavy);
    }

    printf("PASS: P-256 KAT (%d Fp edge pairs, %d Fn edge pairs, Fibonacci SafeGCD, aliasing)\n",
           n_fp_edges * n_fp_edges, n_fn_edges * n_fn_edges);
    printf("PASS: P-256 50,000-vector OpenSSL BIGNUM differential suite (Fp & Fn canonical < p/n, inv(0)==0)\n");

    BN_free(bn_p); BN_free(bn_n); BN_free(bn_r); BN_free(bn_rinv); BN_free(bn_euler_exp);
    BN_CTX_free(ctx);

    run_benchmarks();
    return 0;
}
