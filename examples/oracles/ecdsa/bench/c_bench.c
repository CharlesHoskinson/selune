#ifdef __linux__
#define _GNU_SOURCE
#endif
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include <time.h>
#ifdef __linux__
#include <link.h>
#endif

#include <openssl/evp.h>
#include <openssl/ec.h>
#include <openssl/bn.h>
#include <openssl/ecdsa.h>
#include <openssl/param_build.h>
#include <openssl/core_names.h>
#include <openssl/opensslv.h>
#include <openssl/crypto.h>
#include <openssl/provider.h>

#include <gcrypt.h>

#include <nettle/ecdsa.h>
#include <nettle/ecc-curve.h>
#include <nettle/sha2.h>
#include <nettle/hmac.h>
#include <nettle/version.h>

#ifdef SF_NETTLE_LENGTH_ARG
#define SF_DIGEST_LENGTH SHA256_DIGEST_SIZE,
#else
#define SF_DIGEST_LENGTH
#endif
#include <gmp.h>

#ifdef HAVE_LIBSECP256K1
#include <secp256k1.h>
#ifndef LIBSECP256K1_VERSION
#define LIBSECP256K1_VERSION "unknown"
#endif
#endif

#include "wycheproof_corpus.h"

#define TARGET_BATCH_NS 6000000LL
#define NUM_BATCHES 25

static int64_t now_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + (int64_t)ts.tv_nsec;
}

static int cmp_double(const void *a, const void *b) {
    double da = *(const double *)a;
    double db = *(const double *)b;
    return (da < db) ? -1 : (da > db ? 1 : 0);
}

static void hex_encode(const uint8_t *in, size_t len, char *out) {
    static const char lut[] = "0123456789abcdef";
    for (size_t i = 0; i < len; i++) {
        out[2 * i] = lut[in[i] >> 4];
        out[2 * i + 1] = lut[in[i] & 0x0f];
    }
    out[2 * len] = '\0';
}

static int hex_decode(const char *hex, uint8_t *out, size_t max_len) {
    size_t n = strlen(hex);
    if ((n & 1) != 0 || n / 2 > max_len) return -1;
    for (size_t i = 0; i < n / 2; i++) {
        unsigned int v = 0;
        for (int k = 0; k < 2; k++) {
            char c = hex[2 * i + (size_t)k];
            unsigned int nib;
            if (c >= '0' && c <= '9') nib = (unsigned int)(c - '0');
            else if (c >= 'a' && c <= 'f') nib = (unsigned int)(c - 'a' + 10);
            else if (c >= 'A' && c <= 'F') nib = (unsigned int)(c - 'A' + 10);
            else return -1;
            v = (v << 4) | nib;
        }
        out[i] = (uint8_t)v;
    }
    return (int)(n / 2);
}

static int32_t first4_le(const uint8_t *b) {
    uint32_t v = (uint32_t)b[0] | ((uint32_t)b[1] << 8) | ((uint32_t)b[2] << 16) | ((uint32_t)b[3] << 24);
    return (int32_t)v;
}

/* Shared pinned frozen inputs (identical to bench_core.mbt & run_bench.mjs) */
static uint8_t INPUT_32B[32];
static uint8_t INPUT_1KIB[1024];
static uint8_t HMAC_KEY_32B[32];
static uint8_t PRIV_32B[32];

static uint8_t K1_PUB_UNCOMP[65];
static uint8_t K1_DIGEST[32];
static uint8_t K1_R[32];
static uint8_t K1_S[32];
static uint8_t K1_DER[128];
static size_t K1_DER_LEN = 0;

static uint8_t P256_PUB_UNCOMP[65];
static uint8_t P256_DIGEST[32];
static uint8_t P256_R[32];
static uint8_t P256_S[32];
static uint8_t P256_DER[128];
static size_t P256_DER_LEN = 0;

static uint8_t A25_DIGEST[32];
static uint8_t A25_R[32];
static uint8_t A25_S[32];
static uint8_t A25_DER[128];
static size_t A25_DER_LEN = 0;

static const char *MATT_MSG = "Matt Corallo likes ponies a little too much..... :)";
static uint8_t MATT_DIGEST[32];

static void init_pinned_inputs(void) {
    hex_decode("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", INPUT_32B, 32);
    for (int i = 0; i < 1024; i++) INPUT_1KIB[i] = (uint8_t)((i * 37 + 17) & 0xff);
    hex_decode("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", HMAC_KEY_32B, 32);
    memcpy(PRIV_32B, HMAC_KEY_32B, 32);

    hex_decode("042c8c31fc9f990c6b55e3865a184a4ce50e09481f2eaeb3e60ec1cea13a6ae64564b95e4fdb6948c0386e189b006a29f686769b011704275e4459822dc3328085", K1_PUB_UNCOMP, 65);
    memcpy(K1_DIGEST, INPUT_32B, 32);
    hex_decode("432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c8", K1_R, 32);
    hex_decode("530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", K1_S, 32);
    K1_DER_LEN = (size_t)hex_decode("30440220432310e32cb80eb6503a26ce83cc165c783b870845fb8aad6d970889fcd7a6c80220530128b6b81c548874a6305d93ed071ca6e05074d85863d4056ce89b02bfab69", K1_DER, 128);

    hex_decode("0460fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb67903fe1008b8bc99a41ae9e95628bc64f2f1b20c2d7e9f5177a3c294d4462299", P256_PUB_UNCOMP, 65);
    hex_decode("9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", P256_DIGEST, 32);
    hex_decode("f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367", P256_R, 32);
    hex_decode("019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083", P256_S, 32);
    P256_DER_LEN = (size_t)hex_decode("3045022100f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d383670220019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083", P256_DER, 128);

    memcpy(A25_DIGEST, INPUT_32B, 32);
    hex_decode("efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716", A25_R, 32);
    hex_decode("f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8", A25_S, 32);
    A25_DER_LEN = (size_t)hex_decode("3046022100efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716022100f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8", A25_DER, 128);

    unsigned int md_len = 0;
    EVP_Digest(MATT_MSG, strlen(MATT_MSG), MATT_DIGEST, &md_len, EVP_sha256(), NULL);
}

typedef int32_t (*bench_fn_t)(void *ctx, int iters);

typedef struct {
    int iters_per_batch;
    double median_us;
    double p95_us;
    double ops_per_sec;
    int32_t checksum;
} BenchResult;

static BenchResult run_bench_op(void *ctx, bench_fn_t fn, int warmup, int init_iters) {
    int32_t acc = fn(ctx, warmup);
    int iters = init_iters;
    for (int c = 0; c < 10; c++) {
        int64_t t0 = now_ns();
        acc ^= fn(ctx, iters);
        int64_t dt = now_ns() - t0;
        if (dt >= TARGET_BATCH_NS) break;
        if (dt <= 0) {
            iters *= 4;
        } else {
            int scale = (int)(TARGET_BATCH_NS / dt) + 1;
            if (scale < 2) scale = 2;
            if (scale > 8) scale = 8;
            int next = iters * scale;
            iters = (next > 500000) ? 500000 : next;
        }
    }
    double samples[NUM_BATCHES];
    for (int b = 0; b < NUM_BATCHES; b++) {
        int64_t t0 = now_ns();
        acc ^= fn(ctx, iters);
        int64_t dt = now_ns() - t0;
        samples[b] = ((double)dt / 1000.0) / (double)iters;
    }
    qsort(samples, NUM_BATCHES, sizeof(double), cmp_double);
    BenchResult r;
    r.iters_per_batch = iters;
    r.median_us = samples[NUM_BATCHES / 2];
    r.p95_us = samples[23];
    r.ops_per_sec = 1000000.0 / r.median_us;
    r.checksum = acc;
    return r;
}

typedef struct {
    int vectors;
    int strict_matched;
    double median_suite_ms;
    double p95_suite_ms;
    double median_us_per_vec;
    double vecs_per_sec;
    int32_t checksum;
} CorpusResult;

typedef int32_t (*corpus_fn_t)(void *ctx);

static CorpusResult run_bench_corpus(void *ctx, corpus_fn_t fn, int vectors) {
    int32_t matched = fn(ctx);
    int32_t acc = matched;
    /* Calibrate reps per batch so each batch >= 5 ms */
    int reps = 1;
    for (int c = 0; c < 8; c++) {
        int64_t t0 = now_ns();
        for (int r = 0; r < reps; r++) acc ^= fn(ctx);
        int64_t dt = now_ns() - t0;
        if (dt >= TARGET_BATCH_NS || reps >= 64) break;
        reps *= 2;
    }
    double samples_ms[NUM_BATCHES];
    for (int b = 0; b < NUM_BATCHES; b++) {
        int64_t t0 = now_ns();
        for (int r = 0; r < reps; r++) acc ^= fn(ctx);
        int64_t dt = now_ns() - t0;
        samples_ms[b] = ((double)dt / 1000000.0) / (double)reps;
    }
    qsort(samples_ms, NUM_BATCHES, sizeof(double), cmp_double);
    CorpusResult out;
    out.vectors = vectors;
    out.strict_matched = (int)matched;
    out.median_suite_ms = samples_ms[NUM_BATCHES / 2];
    out.p95_suite_ms = samples_ms[23];
    out.median_us_per_vec = (out.median_suite_ms * 1000.0) / (double)vectors;
    out.vecs_per_sec = ((double)vectors * 1000.0) / out.median_suite_ms;
    out.checksum = acc;
    return out;
}

static void print_json_escaped(const char *s) {
    if (s == NULL) {
        fputs("null", stdout);
        return;
    }
    putchar('"');
    for (const unsigned char *p = (const unsigned char *)s; *p != '\0'; ++p) {
        if (*p == '"' || *p == '\\') {
            putchar('\\');
            putchar((int)*p);
        } else if (*p == '\n') {
            fputs("\\n", stdout);
        } else if (*p == '\r') {
            fputs("\\r", stdout);
        } else if (*p == '\t') {
            fputs("\\t", stdout);
        } else if (*p >= 0x20U) {
            putchar((int)*p);
        }
    }
    putchar('"');
}

#ifdef __linux__
typedef struct {
    int count;
} PhdrCollectCtx;

static int collect_crypto_phdr_cb(struct dl_phdr_info *info, size_t size, void *data) {
    (void)size;
    PhdrCollectCtx *ctx = (PhdrCollectCtx *)data;
    if (info == NULL || info->dlpi_name == NULL || info->dlpi_name[0] == '\0') {
        return 0;
    }
    const char *name = info->dlpi_name;
    if (strstr(name, "libcrypto") != NULL ||
        strstr(name, "libgcrypt") != NULL ||
        strstr(name, "libhogweed") != NULL ||
        strstr(name, "libnettle") != NULL ||
        strstr(name, "libsecp256k1") != NULL ||
        strstr(name, "libgmp") != NULL) {
        if (ctx->count > 0) {
            fputs(", ", stdout);
        }
        print_json_escaped(name);
        ctx->count += 1;
    }
    return 0;
}
#endif

static void print_provenance_json(void) {
    const char *ia32cap = getenv("OPENSSL_ia32cap");
    const char *armcap = getenv("OPENSSL_armcap");
    const OSSL_PROVIDER *sha_prov = EVP_MD_get0_provider(EVP_sha256());
    const char *sha_prov_name = (sha_prov != NULL) ? OSSL_PROVIDER_get0_name(sha_prov) : "unavailable";
    const char *cflags_str =
#ifdef BENCH_CFLAGS_STR
        BENCH_CFLAGS_STR;
#elif defined(HAVE_LIBSECP256K1)
        "-std=c11 -O3 -Wall -Wextra -Werror -Wpedantic -DHAVE_LIBSECP256K1=1";
#else
        "-std=c11 -O3 -Wall -Wextra -Werror -Wpedantic";
#endif
    const char *ldflags_str =
#ifdef BENCH_LDFLAGS_STR
        BENCH_LDFLAGS_STR;
#elif defined(HAVE_LIBSECP256K1)
        "-lcrypto -lgcrypt -lhogweed -lnettle -lgmp -lsecp256k1";
#else
        "-lcrypto -lgcrypt -lhogweed -lnettle -lgmp";
#endif
    printf("  \"provenance\": {\n");
    printf("    \"compiler\": ");
    print_json_escaped(
#ifdef __clang__
        "clang " __VERSION__
#elif defined(__GNUC__)
        "gcc " __VERSION__
#else
        "unknown-cc"
#endif
    );
    printf(",\n");
    printf("    \"cflags\": ");
    print_json_escaped(cflags_str);
    printf(",\n");
    printf("    \"ldflags\": ");
    print_json_escaped(ldflags_str);
    printf(",\n");
    printf("    \"loaded_library_paths\": [");
#ifdef __linux__
    {
        PhdrCollectCtx pctx = { 0 };
        dl_iterate_phdr(collect_crypto_phdr_cb, &pctx);
    }
#endif
    printf("],\n");
    printf("    \"openssl_dispatch\": {\n");
    printf("      \"observed\": true,\n");
    printf("      \"version\": ");
    print_json_escaped(OpenSSL_version(OPENSSL_VERSION));
    printf(",\n");
    printf("      \"cflags\": ");
    print_json_escaped(OpenSSL_version(OPENSSL_CFLAGS));
    printf(",\n");
    printf("      \"platform\": ");
    print_json_escaped(OpenSSL_version(OPENSSL_PLATFORM));
    printf(",\n");
    printf("      \"active_sha256_provider\": ");
    print_json_escaped(sha_prov_name);
    printf(",\n");
    printf("      \"env_openssl_ia32cap\": ");
    print_json_escaped(ia32cap);
    printf(",\n");
    printf("      \"env_openssl_armcap\": ");
    print_json_escaped(armcap);
    printf(",\n");
    printf("      \"p256_asm_symbol_probe\": {\"status\": \"unavailable_predeclared_probe\", \"claim_excluded\": true, \"reason\": \"OpenSSL 3 public EVP API does not expose internal EC_GROUP kernel symbol\"}\n");
    printf("    },\n");
    printf("    \"blinding_posture\": {\n");
    printf("      \"openssl\": \"openssl_default_ec_blinding\",\n");
    printf("      \"libgcrypt\": \"libgcrypt_rfc6979_default\",\n");
#ifdef HAVE_LIBSECP256K1
    printf("      \"nettle\": \"nettle_deterministic_sha256_prng_no_blinding\",\n");
    printf("      \"libsecp256k1\": \"context_randomized_secp256k1_context_randomize\"\n");
#else
    printf("      \"nettle\": \"nettle_deterministic_sha256_prng_no_blinding\"\n");
#endif
    printf("    }\n");
    printf("  },\n");
}

static void print_op_json(const char *name, BenchResult r, int trailing_comma) {
    printf("      \"%s\": {\"status\": \"ok\", \"batches\": %d, \"iters_per_batch\": %d, "
           "\"median_us\": %.4f, \"p95_us\": %.4f, \"ops_per_sec\": %.2f, \"checksum\": %d}%s\n",
           name, NUM_BATCHES, r.iters_per_batch, r.median_us, r.p95_us, r.ops_per_sec,
           r.checksum, trailing_comma ? "," : "");
}

static void print_corpus_json(const char *name, CorpusResult r, int trailing_comma) {
    printf("      \"%s\": {\"status\": \"ok\", \"vectors\": %d, \"strict_matched\": %d, \"batches\": %d, "
           "\"median_suite_ms\": %.4f, \"p95_suite_ms\": %.4f, \"median_us_per_vec\": %.4f, "
           "\"vecs_per_sec\": %.2f, \"checksum\": %d}%s\n",
           name, r.vectors, r.strict_matched, NUM_BATCHES, r.median_suite_ms, r.p95_suite_ms,
           r.median_us_per_vec, r.vecs_per_sec, r.checksum, trailing_comma ? "," : "");
}

/* ============================================================================
 * OpenSSL 3.6.5 helpers & kernels
 * ============================================================================ */

static EVP_PKEY *ossl_make_pub(const char *group, const uint8_t pub_uncomp[65]) {
    OSSL_PARAM_BLD *bld = OSSL_PARAM_BLD_new();
    OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, group, 0);
    OSSL_PARAM_BLD_push_octet_string(bld, OSSL_PKEY_PARAM_PUB_KEY, pub_uncomp, 65);
    OSSL_PARAM *params = OSSL_PARAM_BLD_to_param(bld);
    EVP_PKEY_CTX *kctx = EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
    EVP_PKEY *pkey = NULL;
    EVP_PKEY_fromdata_init(kctx);
    EVP_PKEY_fromdata(kctx, &pkey, EVP_PKEY_PUBLIC_KEY, params);
    EVP_PKEY_CTX_free(kctx);
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(bld);
    return pkey;
}

static EVP_PKEY *ossl_make_priv(const char *group, const uint8_t priv[32], const uint8_t pub_uncomp[65]) {
    BIGNUM *d = BN_bin2bn(priv, 32, NULL);
    OSSL_PARAM_BLD *bld = OSSL_PARAM_BLD_new();
    OSSL_PARAM_BLD_push_utf8_string(bld, OSSL_PKEY_PARAM_GROUP_NAME, group, 0);
    OSSL_PARAM_BLD_push_octet_string(bld, OSSL_PKEY_PARAM_PUB_KEY, pub_uncomp, 65);
    OSSL_PARAM_BLD_push_BN(bld, OSSL_PKEY_PARAM_PRIV_KEY, d);
    OSSL_PARAM *params = OSSL_PARAM_BLD_to_param(bld);
    EVP_PKEY_CTX *kctx = EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
    EVP_PKEY *pkey = NULL;
    EVP_PKEY_fromdata_init(kctx);
    EVP_PKEY_fromdata(kctx, &pkey, EVP_PKEY_KEYPAIR, params);
    EVP_PKEY_CTX_free(kctx);
    OSSL_PARAM_free(params);
    OSSL_PARAM_BLD_free(bld);
    BN_free(d);
    return pkey;
}

typedef struct {
    EVP_MD *md;
    EVP_MD_CTX *mctx;
    const uint8_t *buf;
    size_t len;
} OsslHashCtx;

static int32_t ossl_sha256_bench(void *vctx, int iters) {
    OsslHashCtx *c = (OsslHashCtx *)vctx;
    uint8_t out[32];
    unsigned int olen = 32;
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        EVP_DigestInit_ex2(c->mctx, c->md, NULL);
        EVP_DigestUpdate(c->mctx, c->buf, c->len);
        EVP_DigestFinal_ex(c->mctx, out, &olen);
        acc ^= first4_le(out) ^ i;
    }
    return acc;
}

typedef struct {
    EVP_MAC *mac;
    EVP_MAC_CTX *ctx;
} OsslHmacCtx;

static int32_t ossl_hmac_bench(void *vctx, int iters) {
    OsslHmacCtx *c = (OsslHmacCtx *)vctx;
    OSSL_PARAM params[2];
    params[0] = OSSL_PARAM_construct_utf8_string(OSSL_MAC_PARAM_DIGEST, "SHA256", 0);
    params[1] = OSSL_PARAM_construct_end();
    uint8_t out[32];
    size_t olen = 32;
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        EVP_MAC_init(c->ctx, HMAC_KEY_32B, 32, params);
        EVP_MAC_update(c->ctx, INPUT_32B, 32);
        EVP_MAC_final(c->ctx, out, &olen, 32);
        acc ^= first4_le(out) ^ i;
    }
    return acc;
}

typedef struct {
    EVP_PKEY *pkey;
    const uint8_t *digest;
    const uint8_t *der;
    size_t der_len;
} OsslVerifyCtx;

static int32_t ossl_verify_bench(void *vctx, int iters) {
    OsslVerifyCtx *c = (OsslVerifyCtx *)vctx;
    EVP_PKEY_CTX *pctx = EVP_PKEY_CTX_new_from_pkey(NULL, c->pkey, NULL);
    int32_t ok_cnt = 0;
    for (int i = 0; i < iters; i++) {
        EVP_PKEY_verify_init(pctx);
        int rc = EVP_PKEY_verify(pctx, c->der, c->der_len, c->digest, 32);
        if (rc != 1) {
            fprintf(stderr, "openssl verify failed!\n");
            exit(1);
        }
        ok_cnt++;
    }
    EVP_PKEY_CTX_free(pctx);
    return ok_cnt;
}

typedef struct {
    EVP_PKEY *pkey;
    const uint8_t *digest;
} OsslSignCtx;

static int32_t ossl_sign_bench(void *vctx, int iters) {
    OsslSignCtx *c = (OsslSignCtx *)vctx;
    EVP_PKEY_CTX *pctx = EVP_PKEY_CTX_new_from_pkey(NULL, c->pkey, NULL);
    unsigned int nonce_type = 1; /* RFC 6979 deterministic */
    OSSL_PARAM params[3];
    params[0] = OSSL_PARAM_construct_uint(OSSL_SIGNATURE_PARAM_NONCE_TYPE, &nonce_type);
    params[1] = OSSL_PARAM_construct_utf8_string(OSSL_SIGNATURE_PARAM_DIGEST, "SHA256", 0);
    params[2] = OSSL_PARAM_construct_end();
    uint8_t sig[128];
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        size_t slen = sizeof(sig);
        if (EVP_PKEY_sign_init_ex(pctx, params) <= 0 ||
            EVP_PKEY_sign(pctx, sig, &slen, c->digest, 32) <= 0) {
            fprintf(stderr, "openssl RFC 6979 sign failed!\n");
            exit(1);
        }
        acc ^= (int32_t)sig[4] ^ (int32_t)sig[slen - 1] ^ i;
    }
    EVP_PKEY_CTX_free(pctx);
    return acc;
}

typedef struct {
    EVP_PKEY **keys;
    EVP_PKEY_CTX **vctxs;
    const WpCaseMeta *meta;
    const uint8_t *digests;
    const uint8_t *ders;
    int case_count;
    int valid_only;
} OsslWpCtx;

static int32_t ossl_wp_run(void *vctx) {
    OsslWpCtx *c = (OsslWpCtx *)vctx;
    int32_t matched = 0;
    for (int i = 0; i < c->case_count; i++) {
        if (c->valid_only && !c->meta[i].expected_valid) continue;
        EVP_PKEY_CTX *vc = c->vctxs[c->meta[i].key_idx];
        EVP_PKEY_verify_init(vc);
        int ok = (EVP_PKEY_verify(vc, c->ders + c->meta[i].der_off, (size_t)c->meta[i].der_len,
                                  c->digests + i * 32, 32) == 1) ? 1 : 0;
        if (c->valid_only) {
            if (!ok) {
                fprintf(stderr, "openssl wycheproof valid tc=%d failed!\n", c->meta[i].tc_id);
                exit(1);
            }
            matched++;
        } else {
            if (ok == c->meta[i].expected_valid) matched++;
        }
    }
    return matched;
}

static int ossl_sign_exact_rfc6979(
    const char *group,
    const uint8_t priv[32],
    const uint8_t pub_uncomp[65],
    const uint8_t digest[32],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    EVP_PKEY *pkey = ossl_make_priv(group, priv, pub_uncomp);
    EVP_PKEY_CTX *pctx = EVP_PKEY_CTX_new_from_pkey(NULL, pkey, NULL);
    unsigned int nonce_type = 1;
    OSSL_PARAM params[3];
    params[0] = OSSL_PARAM_construct_uint(OSSL_SIGNATURE_PARAM_NONCE_TYPE, &nonce_type);
    params[1] = OSSL_PARAM_construct_utf8_string(OSSL_SIGNATURE_PARAM_DIGEST, "SHA256", 0);
    params[2] = OSSL_PARAM_construct_end();
    size_t slen = *der_len_out;
    int ok = (EVP_PKEY_sign_init_ex(pctx, params) > 0 &&
              EVP_PKEY_sign(pctx, der_out, &slen, digest, 32) > 0);
    if (ok) {
        *der_len_out = slen;
        const unsigned char *p = der_out;
        ECDSA_SIG *esig = d2i_ECDSA_SIG(NULL, &p, (long)slen);
        const BIGNUM *r = NULL, *s = NULL;
        ECDSA_SIG_get0(esig, &r, &s);
        BN_bn2binpad(r, r_out, 32);
        BN_bn2binpad(s, s_out, 32);
        ECDSA_SIG_free(esig);
    }
    EVP_PKEY_CTX_free(pctx);
    EVP_PKEY_free(pkey);
    return ok;
}

/* ============================================================================
 * libgcrypt 1.12.4 helpers & kernels
 * ============================================================================ */

typedef struct {
    const uint8_t *buf;
    size_t len;
} GcryHashCtx;

static int32_t gcry_sha256_bench(void *vctx, int iters) {
    GcryHashCtx *c = (GcryHashCtx *)vctx;
    uint8_t out[32];
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        gcry_md_hash_buffer(GCRY_MD_SHA256, out, c->buf, c->len);
        acc ^= first4_le(out) ^ i;
    }
    return acc;
}

static int32_t gcry_hmac_bench(void *vctx, int iters) {
    gcry_mac_hd_t hd = *(gcry_mac_hd_t *)vctx;
    uint8_t out[32];
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        size_t olen = 32;
        gcry_mac_reset(hd);
        gcry_mac_write(hd, INPUT_32B, 32);
        gcry_mac_read(hd, out, &olen);
        acc ^= first4_le(out) ^ i;
    }
    return acc;
}

typedef struct {
    gcry_sexp_t s_pub;
    gcry_sexp_t s_data;
    gcry_sexp_t s_sig;
} GcryVerifyCtx;

static int32_t gcry_verify_bench(void *vctx, int iters) {
    GcryVerifyCtx *c = (GcryVerifyCtx *)vctx;
    int32_t ok = 0;
    for (int i = 0; i < iters; i++) {
        if (gcry_pk_verify(c->s_sig, c->s_data, c->s_pub) != 0) {
            fprintf(stderr, "libgcrypt verify failed!\n");
            exit(1);
        }
        ok++;
    }
    return ok;
}

typedef struct {
    gcry_sexp_t s_priv;
    gcry_sexp_t s_data;
} GcrySignCtx;

static int32_t gcry_sign_bench(void *vctx, int iters) {
    GcrySignCtx *c = (GcrySignCtx *)vctx;
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        gcry_sexp_t s_sig = NULL;
        if (gcry_pk_sign(&s_sig, c->s_data, c->s_priv) != 0) {
            fprintf(stderr, "libgcrypt sign failed!\n");
            exit(1);
        }
        gcry_sexp_t sr = gcry_sexp_find_token(s_sig, "r", 0);
        size_t rlen = 0;
        const char *rb = gcry_sexp_nth_data(sr, 1, &rlen);
        if (rb && rlen > 0) acc ^= (int32_t)(uint8_t)rb[0] ^ i;
        gcry_sexp_release(sr);
        gcry_sexp_release(s_sig);
    }
    return acc;
}

typedef struct {
    gcry_sexp_t *pubs;
    gcry_sexp_t *datas;
    gcry_sexp_t *sigs;
    int *key_idxs;
    int count;
} GcryWpValidCtx;

static int32_t gcry_wp_valid_run(void *vctx) {
    GcryWpValidCtx *c = (GcryWpValidCtx *)vctx;
    int32_t ok = 0;
    for (int i = 0; i < c->count; i++) {
        if (gcry_pk_verify(c->sigs[i], c->datas[i], c->pubs[c->key_idxs[i]]) != 0) {
            fprintf(stderr, "libgcrypt wycheproof valid idx=%d failed!\n", i);
            exit(1);
        }
        ok++;
    }
    return ok;
}

static int encode_rs_to_der(const uint8_t r[32], const uint8_t s[32], uint8_t *der_out, size_t *der_len_out) {
    ECDSA_SIG *esig = ECDSA_SIG_new();
    BIGNUM *br = BN_bin2bn(r, 32, NULL);
    BIGNUM *bs = BN_bin2bn(s, 32, NULL);
    ECDSA_SIG_set0(esig, br, bs);
    unsigned char *tmp = NULL;
    int dlen = i2d_ECDSA_SIG(esig, &tmp);
    ECDSA_SIG_free(esig);
    if (dlen <= 0 || (size_t)dlen > *der_len_out) {
        OPENSSL_free(tmp);
        return 0;
    }
    memcpy(der_out, tmp, (size_t)dlen);
    *der_len_out = (size_t)dlen;
    OPENSSL_free(tmp);
    return 1;
}

static int gcry_sign_exact_rfc6979(
    const char *curve,
    const uint8_t priv[32],
    const uint8_t digest[32],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    gcry_sexp_t s_key = NULL, s_data = NULL, s_sig = NULL;
    gcry_sexp_build(&s_key, NULL, "(private-key (ecc (curve %s) (d %b)))", curve, 32, priv);
    gcry_sexp_build(&s_data, NULL, "(data (flags rfc6979) (hash sha256 %b))", 32, digest);
    int ok = (gcry_pk_sign(&s_sig, s_data, s_key) == 0);
    if (ok) {
        gcry_sexp_t sr = gcry_sexp_find_token(s_sig, "r", 0);
        gcry_sexp_t ss = gcry_sexp_find_token(s_sig, "s", 0);
        gcry_mpi_t mr = gcry_sexp_nth_mpi(sr, 1, GCRYMPI_FMT_USG);
        gcry_mpi_t ms = gcry_sexp_nth_mpi(ss, 1, GCRYMPI_FMT_USG);
        memset(r_out, 0, 32);
        memset(s_out, 0, 32);
        size_t rlen = (gcry_mpi_get_nbits(mr) + 7) / 8;
        size_t slen = (gcry_mpi_get_nbits(ms) + 7) / 8;
        size_t nw = 0;
        if (rlen > 0) gcry_mpi_print(GCRYMPI_FMT_USG, r_out + (32 - rlen), rlen, &nw, mr);
        if (slen > 0) gcry_mpi_print(GCRYMPI_FMT_USG, s_out + (32 - slen), slen, &nw, ms);
        gcry_mpi_release(mr);
        gcry_mpi_release(ms);
        gcry_sexp_release(sr);
        gcry_sexp_release(ss);
        ok = encode_rs_to_der(r_out, s_out, der_out, der_len_out);
    }
    gcry_sexp_release(s_sig);
    gcry_sexp_release(s_data);
    gcry_sexp_release(s_key);
    return ok;
}

/* ============================================================================
 * Nettle / Hogweed 4.0 helpers & kernels
 * ============================================================================ */

typedef struct {
    const uint8_t *buf;
    size_t len;
} NettleHashCtx;

static int32_t nettle_sha256_bench(void *vctx, int iters) {
    NettleHashCtx *c = (NettleHashCtx *)vctx;
    struct sha256_ctx ctx;
    uint8_t out[32];
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        sha256_init(&ctx);
        sha256_update(&ctx, c->len, c->buf);
        sha256_digest(&ctx, SF_DIGEST_LENGTH out);
        acc ^= first4_le(out) ^ i;
    }
    return acc;
}

static int32_t nettle_hmac_bench(void *vctx, int iters) {
    (void)vctx;
    struct hmac_sha256_ctx ctx;
    uint8_t out[32];
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        hmac_sha256_set_key(&ctx, 32, HMAC_KEY_32B);
        hmac_sha256_update(&ctx, 32, INPUT_32B);
        hmac_sha256_digest(&ctx, SF_DIGEST_LENGTH out);
        acc ^= first4_le(out) ^ i;
    }
    return acc;
}

typedef struct {
    struct ecc_point pub;
    struct dsa_signature sig;
    const uint8_t *digest;
} NettleVerifyCtx;

static int32_t nettle_verify_bench(void *vctx, int iters) {
    NettleVerifyCtx *c = (NettleVerifyCtx *)vctx;
    int32_t ok = 0;
    for (int i = 0; i < iters; i++) {
        if (!ecdsa_verify(&c->pub, 32, c->digest, &c->sig)) {
            fprintf(stderr, "nettle verify failed!\n");
            exit(1);
        }
        ok++;
    }
    return ok;
}

typedef struct {
    uint64_t counter;
    uint8_t seed[32];
} NettleDetRng;

static void nettle_det_random(void *vctx, size_t length, uint8_t *dst) {
    NettleDetRng *rng = (NettleDetRng *)vctx;
    size_t pos = 0;
    while (pos < length) {
        struct sha256_ctx s;
        uint8_t blk[32];
        sha256_init(&s);
        sha256_update(&s, 32, rng->seed);
        sha256_update(&s, sizeof(rng->counter), (const uint8_t *)&rng->counter);
        sha256_digest(&s, SF_DIGEST_LENGTH blk);
        rng->counter++;
        size_t take = (length - pos < 32) ? (length - pos) : 32;
        memcpy(dst + pos, blk, take);
        pos += take;
    }
}

typedef struct {
    struct ecc_scalar priv;
    NettleDetRng rng;
    const uint8_t *digest;
} NettleSignCtx;

static int32_t nettle_sign_bench(void *vctx, int iters) {
    NettleSignCtx *c = (NettleSignCtx *)vctx;
    struct dsa_signature sig;
    dsa_signature_init(&sig);
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        ecdsa_sign(&c->priv, &c->rng, nettle_det_random, 32, c->digest, &sig);
        acc ^= (int32_t)mpz_get_ui(sig.r) ^ (int32_t)mpz_get_ui(sig.s) ^ i;
    }
    dsa_signature_clear(&sig);
    return acc;
}

typedef struct {
    struct ecc_point *pubs;
    struct dsa_signature *sigs;
    const uint8_t **digests;
    int *key_idxs;
    int count;
} NettleWpValidCtx;

static int32_t nettle_wp_valid_run(void *vctx) {
    NettleWpValidCtx *c = (NettleWpValidCtx *)vctx;
    int32_t ok = 0;
    for (int i = 0; i < c->count; i++) {
        if (!ecdsa_verify(&c->pubs[c->key_idxs[i]], 32, c->digests[i], &c->sigs[i])) {
            fprintf(stderr, "nettle wycheproof valid idx=%d failed!\n", i);
            exit(1);
        }
        ok++;
    }
    return ok;
}

static int nettle_sign_p256_exact(
    const uint8_t priv[32],
    const uint8_t digest[32],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    struct ecc_scalar key;
    mpz_t d;
    mpz_init(d);
    mpz_import(d, 32, 1, 1, 1, 0, priv);
    ecc_scalar_init(&key, nettle_get_secp_256r1());
    ecc_scalar_set(&key, d);
    mpz_clear(d);

    NettleDetRng rng;
    rng.counter = 1;
    memcpy(rng.seed, digest, 32);
    struct dsa_signature sig;
    dsa_signature_init(&sig);
    ecdsa_sign(&key, &rng, nettle_det_random, 32, digest, &sig);

    memset(r_out, 0, 32);
    memset(s_out, 0, 32);
    size_t rc = 0, sc = 0;
    uint8_t rtmp[32], stmp[32];
    mpz_export(rtmp, &rc, 1, 1, 1, 0, sig.r);
    mpz_export(stmp, &sc, 1, 1, 1, 0, sig.s);
    memcpy(r_out + (32 - rc), rtmp, rc);
    memcpy(s_out + (32 - sc), stmp, sc);

    dsa_signature_clear(&sig);
    ecc_scalar_clear(&key);
    return encode_rs_to_der(r_out, s_out, der_out, der_len_out);
}

#ifdef HAVE_LIBSECP256K1
/* ============================================================================
 * Bitcoin Core libsecp256k1 helpers & kernels
 * ============================================================================ */

static void secp_fill_rand32(uint8_t out[32]) {
    FILE *f = fopen("/dev/urandom", "rb");
    if (f) {
        size_t n = fread(out, 1, 32, f);
        fclose(f);
        if (n == 32) return;
    }
    for (int i = 0; i < 32; i++) {
        out[i] = (uint8_t)(INPUT_32B[i] ^ (uint8_t)(0xa5u ^ (uint8_t)i));
    }
}

typedef struct {
    const secp256k1_context *ctx;
    const secp256k1_pubkey *pub;
    const uint8_t *digest;
    const uint8_t *der;
    size_t der_len;
} SecpVerifyCtx;

static int32_t secp_verify_bench(void *vctx, int iters) {
    SecpVerifyCtx *c = (SecpVerifyCtx *)vctx;
    int32_t ok_cnt = 0;
    for (int i = 0; i < iters; i++) {
        secp256k1_ecdsa_signature sig;
        if (!secp256k1_ecdsa_signature_parse_der(c->ctx, &sig, c->der, c->der_len) ||
            !secp256k1_ecdsa_verify(c->ctx, &sig, c->digest, c->pub)) {
            fprintf(stderr, "libsecp256k1 verify failed!\n");
            exit(1);
        }
        ok_cnt++;
    }
    return ok_cnt;
}

typedef struct {
    const secp256k1_context *ctx;
    const uint8_t *priv;
    const uint8_t *digest;
} SecpSignCtx;

static int32_t secp_sign_bench(void *vctx, int iters) {
    SecpSignCtx *c = (SecpSignCtx *)vctx;
    uint8_t der[128];
    int32_t acc = 0;
    for (int i = 0; i < iters; i++) {
        secp256k1_ecdsa_signature sig;
        size_t dlen = sizeof(der);
        if (!secp256k1_ecdsa_sign(c->ctx, &sig, c->digest, c->priv,
                                  secp256k1_nonce_function_rfc6979, NULL) ||
            !secp256k1_ecdsa_signature_serialize_der(c->ctx, der, &dlen, &sig)) {
            fprintf(stderr, "libsecp256k1 RFC 6979 sign failed!\n");
            exit(1);
        }
        acc ^= (int32_t)der[4] ^ (int32_t)der[dlen - 1] ^ i;
    }
    return acc;
}

typedef struct {
    const secp256k1_context *ctx;
    const secp256k1_pubkey *keys;
    const WpCaseMeta *meta;
    const uint8_t *digests;
    const uint8_t *ders;
    int case_count;
    int valid_only;
} SecpWpCtx;

static int32_t secp_wp_run(void *vctx) {
    SecpWpCtx *c = (SecpWpCtx *)vctx;
    int32_t matched = 0;
    for (int i = 0; i < c->case_count; i++) {
        if (c->valid_only && !c->meta[i].expected_valid) continue;
        secp256k1_ecdsa_signature sig;
        int ok = 0;
        if (secp256k1_ecdsa_signature_parse_der(
                c->ctx, &sig, c->ders + c->meta[i].der_off, (size_t)c->meta[i].der_len)) {
            ok = secp256k1_ecdsa_verify(
                c->ctx, &sig, c->digests + i * 32, &c->keys[c->meta[i].key_idx]) ? 1 : 0;
        }
        if (c->valid_only) {
            if (!ok) {
                fprintf(stderr, "libsecp256k1 wycheproof valid tc=%d failed!\n", c->meta[i].tc_id);
                exit(1);
            }
            matched++;
        } else {
            if (ok == c->meta[i].expected_valid) matched++;
        }
    }
    return matched;
}

static int secp_sign_exact_rfc6979_low_s(
    const secp256k1_context *ctx,
    const uint8_t priv[32],
    const uint8_t digest[32],
    uint8_t r_out[32],
    uint8_t s_out[32],
    uint8_t *der_out,
    size_t *der_len_out
) {
    secp256k1_ecdsa_signature sig;
    uint8_t compact[64];
    if (!secp256k1_ecdsa_sign(ctx, &sig, digest, priv,
                              secp256k1_nonce_function_rfc6979, NULL)) {
        return 0;
    }
    if (!secp256k1_ecdsa_signature_serialize_compact(ctx, compact, &sig)) {
        return 0;
    }
    memcpy(r_out, compact, 32);
    memcpy(s_out, compact + 32, 32);
    return secp256k1_ecdsa_signature_serialize_der(ctx, der_out, der_len_out, &sig) ? 1 : 0;
}
#endif

/* ============================================================================
 * Cross-verify CLI mode:
 *   ./c_bench --xverify <openssl|libgcrypt|nettle|libsecp256k1> <secp256k1|p256> <pub_uncomp_hex> <dig_hex> <der_hex> <r_hex> <s_hex>
 * ============================================================================ */

static int run_xverify_cli(int argc, char **argv) {
    if (argc < 9) return 2;
    const char *engine = argv[2];
    const char *curve = argv[3];
    uint8_t pub_uncomp[65], dig[32], der[128], r[32], s[32];
    if (hex_decode(argv[4], pub_uncomp, 65) != 65) return 2;
    if (hex_decode(argv[5], dig, 32) != 32) return 2;
    int der_len = hex_decode(argv[6], der, 128);
    if (der_len <= 0) return 2;
    if (hex_decode(argv[7], r, 32) != 32) return 2;
    if (hex_decode(argv[8], s, 32) != 32) return 2;

    int ok = 0;
    if (strcmp(engine, "openssl") == 0) {
        const char *grp = (strcmp(curve, "secp256k1") == 0) ? "secp256k1" : "prime256v1";
        EVP_PKEY *pkey = ossl_make_pub(grp, pub_uncomp);
        EVP_PKEY_CTX *pctx = EVP_PKEY_CTX_new_from_pkey(NULL, pkey, NULL);
        EVP_PKEY_verify_init(pctx);
        ok = (EVP_PKEY_verify(pctx, der, (size_t)der_len, dig, 32) == 1) ? 1 : 0;
        EVP_PKEY_CTX_free(pctx);
        EVP_PKEY_free(pkey);
    } else if (strcmp(engine, "libgcrypt") == 0) {
        const char *cname = (strcmp(curve, "secp256k1") == 0) ? "secp256k1" : "NIST P-256";
        gcry_sexp_t spub = NULL, sdata = NULL, ssig = NULL;
        gcry_sexp_build(&spub, NULL, "(public-key (ecc (curve %s) (q %b)))", cname, 65, pub_uncomp);
        gcry_sexp_build(&sdata, NULL, "(data (flags raw) (value %b))", 32, dig);
        gcry_sexp_build(&ssig, NULL, "(sig-val (ecdsa (r %b) (s %b)))", 32, r, 32, s);
        ok = (gcry_pk_verify(ssig, sdata, spub) == 0) ? 1 : 0;
        gcry_sexp_release(ssig);
        gcry_sexp_release(sdata);
        gcry_sexp_release(spub);
    } else if (strcmp(engine, "nettle") == 0 && strcmp(curve, "p256") == 0) {
        struct ecc_point pub;
        struct dsa_signature sig;
        mpz_t x, y;
        mpz_init(x);
        mpz_init(y);
        mpz_import(x, 32, 1, 1, 1, 0, pub_uncomp + 1);
        mpz_import(y, 32, 1, 1, 1, 0, pub_uncomp + 33);
        ecc_point_init(&pub, nettle_get_secp_256r1());
        if (ecc_point_set(&pub, x, y)) {
            dsa_signature_init(&sig);
            mpz_import(sig.r, 32, 1, 1, 1, 0, r);
            mpz_import(sig.s, 32, 1, 1, 1, 0, s);
            ok = ecdsa_verify(&pub, 32, dig, &sig) ? 1 : 0;
            dsa_signature_clear(&sig);
        }
        ecc_point_clear(&pub);
        mpz_clear(x);
        mpz_clear(y);
#ifdef HAVE_LIBSECP256K1
    } else if (strcmp(engine, "libsecp256k1") == 0 && strcmp(curve, "secp256k1") == 0) {
        secp256k1_context *ctx = secp256k1_context_create(SECP256K1_CONTEXT_NONE);
        secp256k1_pubkey pub;
        secp256k1_ecdsa_signature sig;
        if (ctx &&
            secp256k1_ec_pubkey_parse(ctx, &pub, pub_uncomp, 65) &&
            secp256k1_ecdsa_signature_parse_der(ctx, &sig, der, (size_t)der_len)) {
            ok = secp256k1_ecdsa_verify(ctx, &sig, dig, &pub) ? 1 : 0;
        }
        if (ctx) secp256k1_context_destroy(ctx);
#endif
    }
    printf("%d\n", ok);
    return 0;
}

int main(int argc, char **argv) {
    if (!gcry_check_version(GCRYPT_VERSION)) {
        fprintf(stderr, "libgcrypt init failed\n");
        return 1;
    }
    gcry_control(GCRYCTL_DISABLE_SECMEM, 0);
    gcry_control(GCRYCTL_INITIALIZATION_FINISHED, 0);
    init_pinned_inputs();

    if (argc >= 2 && strcmp(argv[1], "--xverify") == 0) {
        return run_xverify_cli(argc, argv);
    }

    /* Verify self-check checksums match OpenSSL */
    uint8_t chk_h32[32], chk_h1k[32], chk_hm[32];
    unsigned int olen = 32;
    EVP_Digest(INPUT_32B, 32, chk_h32, &olen, EVP_sha256(), NULL);
    EVP_Digest(INPUT_1KIB, 1024, chk_h1k, &olen, EVP_sha256(), NULL);
    {
        EVP_MAC *mac = EVP_MAC_fetch(NULL, "HMAC", NULL);
        EVP_MAC_CTX *mctx = EVP_MAC_CTX_new(mac);
        OSSL_PARAM params[2];
        params[0] = OSSL_PARAM_construct_utf8_string(OSSL_MAC_PARAM_DIGEST, "SHA256", 0);
        params[1] = OSSL_PARAM_construct_end();
        size_t ml = 32;
        EVP_MAC_init(mctx, HMAC_KEY_32B, 32, params);
        EVP_MAC_update(mctx, INPUT_32B, 32);
        EVP_MAC_final(mctx, chk_hm, &ml, 32);
        EVP_MAC_CTX_free(mctx);
        EVP_MAC_free(mac);
    }
    int32_t self_chk = first4_le(chk_h32) ^ first4_le(chk_h1k) ^ first4_le(chk_hm);

    /* ---- 1. OpenSSL 3.6.5 ---- */
    EVP_MD *ossl_md = EVP_MD_fetch(NULL, "SHA256", NULL);
    EVP_MD_CTX *ossl_mctx = EVP_MD_CTX_new();
    OsslHashCtx oh32 = { ossl_md, ossl_mctx, INPUT_32B, 32 };
    OsslHashCtx oh1k = { ossl_md, ossl_mctx, INPUT_1KIB, 1024 };
    BenchResult ossl_r_sha32 = run_bench_op(&oh32, ossl_sha256_bench, 200, 10000);
    BenchResult ossl_r_sha1k = run_bench_op(&oh1k, ossl_sha256_bench, 200, 10000);

    EVP_MAC *ossl_mac = EVP_MAC_fetch(NULL, "HMAC", NULL);
    EVP_MAC_CTX *ossl_mac_ctx = EVP_MAC_CTX_new(ossl_mac);
    OsslHmacCtx ohm = { ossl_mac, ossl_mac_ctx };
    BenchResult ossl_r_hmac = run_bench_op(&ohm, ossl_hmac_bench, 200, 5000);

    EVP_PKEY *ossl_k1_pub = ossl_make_pub("secp256k1", K1_PUB_UNCOMP);
    EVP_PKEY *ossl_p256_pub = ossl_make_pub("prime256v1", P256_PUB_UNCOMP);
    EVP_PKEY *ossl_k1_priv = ossl_make_priv("secp256k1", PRIV_32B, K1_PUB_UNCOMP);
    EVP_PKEY *ossl_p256_priv = ossl_make_priv("prime256v1", PRIV_32B, P256_PUB_UNCOMP);

    OsslVerifyCtx ov_k1 = { ossl_k1_pub, K1_DIGEST, K1_DER, K1_DER_LEN };
    OsslVerifyCtx ov_p256 = { ossl_p256_pub, P256_DIGEST, P256_DER, P256_DER_LEN };
    OsslVerifyCtx ov_a25 = { ossl_p256_pub, A25_DIGEST, A25_DER, A25_DER_LEN };
    OsslSignCtx os_k1 = { ossl_k1_priv, K1_DIGEST };
    OsslSignCtx os_p256 = { ossl_p256_priv, P256_DIGEST };

    BenchResult ossl_r_vk1 = run_bench_op(&ov_k1, ossl_verify_bench, 20, 100);
    BenchResult ossl_r_vp256 = run_bench_op(&ov_p256, ossl_verify_bench, 20, 200);
    BenchResult ossl_r_sk1 = run_bench_op(&os_k1, ossl_sign_bench, 20, 100);
    BenchResult ossl_r_sp256 = run_bench_op(&os_p256, ossl_sign_bench, 20, 200);
    BenchResult ossl_r_a25 = run_bench_op(&ov_a25, ossl_verify_bench, 20, 200);

    /* OpenSSL Wycheproof v1 corpora */
    EVP_PKEY *owp_k1_keys[WP_K1_KEY_COUNT];
    EVP_PKEY_CTX *owp_k1_ctxs[WP_K1_KEY_COUNT];
    for (int k = 0; k < WP_K1_KEY_COUNT; k++) {
        owp_k1_keys[k] = ossl_make_pub("secp256k1", WP_K1_KEYS_UNCOMP + k * 65);
        owp_k1_ctxs[k] = EVP_PKEY_CTX_new_from_pkey(NULL, owp_k1_keys[k], NULL);
    }
    OsslWpCtx owp_k1_valid_ctx = { owp_k1_keys, owp_k1_ctxs, WP_K1_META, WP_K1_DIGESTS, WP_K1_DERS, WP_K1_CASE_COUNT, 1 };
    OsslWpCtx owp_k1_all_ctx = { owp_k1_keys, owp_k1_ctxs, WP_K1_META, WP_K1_DIGESTS, WP_K1_DERS, WP_K1_CASE_COUNT, 0 };
    CorpusResult ossl_wp_k1_valid = run_bench_corpus(&owp_k1_valid_ctx, ossl_wp_run, WP_K1_VALID_COUNT);
    CorpusResult ossl_wp_k1_all = run_bench_corpus(&owp_k1_all_ctx, ossl_wp_run, WP_K1_CASE_COUNT);
    for (int k = 0; k < WP_K1_KEY_COUNT; k++) {
        EVP_PKEY_CTX_free(owp_k1_ctxs[k]);
        EVP_PKEY_free(owp_k1_keys[k]);
    }

    EVP_PKEY *owp_p256_keys[WP_P256_KEY_COUNT];
    EVP_PKEY_CTX *owp_p256_ctxs[WP_P256_KEY_COUNT];
    for (int k = 0; k < WP_P256_KEY_COUNT; k++) {
        owp_p256_keys[k] = ossl_make_pub("prime256v1", WP_P256_KEYS_UNCOMP + k * 65);
        owp_p256_ctxs[k] = EVP_PKEY_CTX_new_from_pkey(NULL, owp_p256_keys[k], NULL);
    }
    OsslWpCtx owp_p256_valid_ctx = { owp_p256_keys, owp_p256_ctxs, WP_P256_META, WP_P256_DIGESTS, WP_P256_DERS, WP_P256_CASE_COUNT, 1 };
    OsslWpCtx owp_p256_all_ctx = { owp_p256_keys, owp_p256_ctxs, WP_P256_META, WP_P256_DIGESTS, WP_P256_DERS, WP_P256_CASE_COUNT, 0 };
    CorpusResult ossl_wp_p256_valid = run_bench_corpus(&owp_p256_valid_ctx, ossl_wp_run, WP_P256_VALID_COUNT);
    CorpusResult ossl_wp_p256_all = run_bench_corpus(&owp_p256_all_ctx, ossl_wp_run, WP_P256_CASE_COUNT);
    for (int k = 0; k < WP_P256_KEY_COUNT; k++) {
        EVP_PKEY_CTX_free(owp_p256_ctxs[k]);
        EVP_PKEY_free(owp_p256_keys[k]);
    }

    EVP_PKEY_free(ossl_k1_pub);
    EVP_PKEY_free(ossl_p256_pub);
    EVP_PKEY_free(ossl_k1_priv);
    EVP_PKEY_free(ossl_p256_priv);
    EVP_MAC_CTX_free(ossl_mac_ctx);
    EVP_MAC_free(ossl_mac);
    EVP_MD_CTX_free(ossl_mctx);
    EVP_MD_free(ossl_md);

    /* ---- 2. libgcrypt 1.12.4 ---- */
    GcryHashCtx gh32 = { INPUT_32B, 32 };
    GcryHashCtx gh1k = { INPUT_1KIB, 1024 };
    BenchResult gcry_r_sha32 = run_bench_op(&gh32, gcry_sha256_bench, 200, 10000);
    BenchResult gcry_r_sha1k = run_bench_op(&gh1k, gcry_sha256_bench, 200, 10000);

    gcry_mac_hd_t gmac;
    gcry_mac_open(&gmac, GCRY_MAC_HMAC_SHA256, 0, NULL);
    gcry_mac_setkey(gmac, HMAC_KEY_32B, 32);
    BenchResult gcry_r_hmac = run_bench_op(&gmac, gcry_hmac_bench, 200, 5000);
    gcry_mac_close(gmac);

    GcryVerifyCtx gv_k1, gv_p256, gv_a25;
    gcry_sexp_build(&gv_k1.s_pub, NULL, "(public-key (ecc (curve secp256k1) (q %b)))", 65, K1_PUB_UNCOMP);
    gcry_sexp_build(&gv_k1.s_data, NULL, "(data (flags raw) (value %b))", 32, K1_DIGEST);
    gcry_sexp_build(&gv_k1.s_sig, NULL, "(sig-val (ecdsa (r %b) (s %b)))", 32, K1_R, 32, K1_S);

    gcry_sexp_build(&gv_p256.s_pub, NULL, "(public-key (ecc (curve %s) (q %b)))", "NIST P-256", 65, P256_PUB_UNCOMP);
    gcry_sexp_build(&gv_p256.s_data, NULL, "(data (flags raw) (value %b))", 32, P256_DIGEST);
    gcry_sexp_build(&gv_p256.s_sig, NULL, "(sig-val (ecdsa (r %b) (s %b)))", 32, P256_R, 32, P256_S);

    gcry_sexp_build(&gv_a25.s_pub, NULL, "(public-key (ecc (curve %s) (q %b)))", "NIST P-256", 65, P256_PUB_UNCOMP);
    gcry_sexp_build(&gv_a25.s_data, NULL, "(data (flags raw) (value %b))", 32, A25_DIGEST);
    gcry_sexp_build(&gv_a25.s_sig, NULL, "(sig-val (ecdsa (r %b) (s %b)))", 32, A25_R, 32, A25_S);

    GcrySignCtx gs_k1, gs_p256;
    gcry_sexp_build(&gs_k1.s_priv, NULL, "(private-key (ecc (curve secp256k1) (d %b)))", 32, PRIV_32B);
    gcry_sexp_build(&gs_k1.s_data, NULL, "(data (flags rfc6979) (hash sha256 %b))", 32, K1_DIGEST);
    gcry_sexp_build(&gs_p256.s_priv, NULL, "(private-key (ecc (curve %s) (d %b)))", "NIST P-256", 32, PRIV_32B);
    gcry_sexp_build(&gs_p256.s_data, NULL, "(data (flags rfc6979) (hash sha256 %b))", 32, P256_DIGEST);

    BenchResult gcry_r_vk1 = run_bench_op(&gv_k1, gcry_verify_bench, 20, 40);
    BenchResult gcry_r_vp256 = run_bench_op(&gv_p256, gcry_verify_bench, 20, 40);
    BenchResult gcry_r_sk1 = run_bench_op(&gs_k1, gcry_sign_bench, 20, 40);
    BenchResult gcry_r_sp256 = run_bench_op(&gs_p256, gcry_sign_bench, 20, 40);
    BenchResult gcry_r_a25 = run_bench_op(&gv_a25, gcry_verify_bench, 20, 40);

    gcry_sexp_release(gv_k1.s_pub); gcry_sexp_release(gv_k1.s_data); gcry_sexp_release(gv_k1.s_sig);
    gcry_sexp_release(gv_p256.s_pub); gcry_sexp_release(gv_p256.s_data); gcry_sexp_release(gv_p256.s_sig);
    gcry_sexp_release(gv_a25.s_pub); gcry_sexp_release(gv_a25.s_data); gcry_sexp_release(gv_a25.s_sig);
    gcry_sexp_release(gs_k1.s_priv); gcry_sexp_release(gs_k1.s_data);
    gcry_sexp_release(gs_p256.s_priv); gcry_sexp_release(gs_p256.s_data);

    /* libgcrypt Wycheproof v1 valid corpora */
    gcry_sexp_t gwp_k1_pubs[WP_K1_KEY_COUNT];
    for (int k = 0; k < WP_K1_KEY_COUNT; k++) {
        gcry_sexp_build(&gwp_k1_pubs[k], NULL, "(public-key (ecc (curve secp256k1) (q %b)))", 65, WP_K1_KEYS_UNCOMP + k * 65);
    }
    gcry_sexp_t gwp_k1_datas[WP_K1_VALID_COUNT], gwp_k1_sigs[WP_K1_VALID_COUNT];
    int gwp_k1_kidx[WP_K1_VALID_COUNT];
    int gk = 0;
    for (int i = 0; i < WP_K1_CASE_COUNT; i++) {
        if (!WP_K1_META[i].expected_valid) continue;
        gcry_sexp_build(&gwp_k1_datas[gk], NULL, "(data (flags raw) (value %b))", 32, WP_K1_DIGESTS + i * 32);
        gcry_sexp_build(&gwp_k1_sigs[gk], NULL, "(sig-val (ecdsa (r %b) (s %b)))", 32, WP_K1_RS_R + i * 32, 32, WP_K1_RS_S + i * 32);
        gwp_k1_kidx[gk] = WP_K1_META[i].key_idx;
        gk++;
    }
    GcryWpValidCtx gwp_k1_ctx = { gwp_k1_pubs, gwp_k1_datas, gwp_k1_sigs, gwp_k1_kidx, gk };
    CorpusResult gcry_wp_k1_valid = run_bench_corpus(&gwp_k1_ctx, gcry_wp_valid_run, WP_K1_VALID_COUNT);
    for (int k = 0; k < WP_K1_KEY_COUNT; k++) gcry_sexp_release(gwp_k1_pubs[k]);
    for (int i = 0; i < gk; i++) { gcry_sexp_release(gwp_k1_datas[i]); gcry_sexp_release(gwp_k1_sigs[i]); }

    gcry_sexp_t gwp_p256_pubs[WP_P256_KEY_COUNT];
    for (int k = 0; k < WP_P256_KEY_COUNT; k++) {
        gcry_sexp_build(&gwp_p256_pubs[k], NULL, "(public-key (ecc (curve %s) (q %b)))", "NIST P-256", 65, WP_P256_KEYS_UNCOMP + k * 65);
    }
    gcry_sexp_t gwp_p256_datas[WP_P256_VALID_COUNT], gwp_p256_sigs[WP_P256_VALID_COUNT];
    int gwp_p256_kidx[WP_P256_VALID_COUNT];
    int gp = 0;
    for (int i = 0; i < WP_P256_CASE_COUNT; i++) {
        if (!WP_P256_META[i].expected_valid) continue;
        gcry_sexp_build(&gwp_p256_datas[gp], NULL, "(data (flags raw) (value %b))", 32, WP_P256_DIGESTS + i * 32);
        gcry_sexp_build(&gwp_p256_sigs[gp], NULL, "(sig-val (ecdsa (r %b) (s %b)))", 32, WP_P256_RS_R + i * 32, 32, WP_P256_RS_S + i * 32);
        gwp_p256_kidx[gp] = WP_P256_META[i].key_idx;
        gp++;
    }
    GcryWpValidCtx gwp_p256_ctx = { gwp_p256_pubs, gwp_p256_datas, gwp_p256_sigs, gwp_p256_kidx, gp };
    CorpusResult gcry_wp_p256_valid = run_bench_corpus(&gwp_p256_ctx, gcry_wp_valid_run, WP_P256_VALID_COUNT);
    for (int k = 0; k < WP_P256_KEY_COUNT; k++) gcry_sexp_release(gwp_p256_pubs[k]);
    for (int i = 0; i < gp; i++) { gcry_sexp_release(gwp_p256_datas[i]); gcry_sexp_release(gwp_p256_sigs[i]); }

    /* ---- 3. Nettle / Hogweed 4.0 ---- */
    NettleHashCtx nh32 = { INPUT_32B, 32 };
    NettleHashCtx nh1k = { INPUT_1KIB, 1024 };
    BenchResult nettle_r_sha32 = run_bench_op(&nh32, nettle_sha256_bench, 200, 10000);
    BenchResult nettle_r_sha1k = run_bench_op(&nh1k, nettle_sha256_bench, 200, 10000);
    BenchResult nettle_r_hmac = run_bench_op(NULL, nettle_hmac_bench, 200, 5000);

    NettleVerifyCtx nv_p256, nv_a25;
    {
        mpz_t x, y;
        mpz_init(x); mpz_init(y);
        mpz_import(x, 32, 1, 1, 1, 0, P256_PUB_UNCOMP + 1);
        mpz_import(y, 32, 1, 1, 1, 0, P256_PUB_UNCOMP + 33);
        ecc_point_init(&nv_p256.pub, nettle_get_secp_256r1());
        ecc_point_set(&nv_p256.pub, x, y);
        dsa_signature_init(&nv_p256.sig);
        mpz_import(nv_p256.sig.r, 32, 1, 1, 1, 0, P256_R);
        mpz_import(nv_p256.sig.s, 32, 1, 1, 1, 0, P256_S);
        nv_p256.digest = P256_DIGEST;

        ecc_point_init(&nv_a25.pub, nettle_get_secp_256r1());
        ecc_point_set(&nv_a25.pub, x, y);
        dsa_signature_init(&nv_a25.sig);
        mpz_import(nv_a25.sig.r, 32, 1, 1, 1, 0, A25_R);
        mpz_import(nv_a25.sig.s, 32, 1, 1, 1, 0, A25_S);
        nv_a25.digest = A25_DIGEST;
        mpz_clear(x); mpz_clear(y);
    }
    NettleSignCtx ns_p256;
    {
        mpz_t d;
        mpz_init(d);
        mpz_import(d, 32, 1, 1, 1, 0, PRIV_32B);
        ecc_scalar_init(&ns_p256.priv, nettle_get_secp_256r1());
        ecc_scalar_set(&ns_p256.priv, d);
        mpz_clear(d);
        ns_p256.rng.counter = 1;
        memcpy(ns_p256.rng.seed, P256_DIGEST, 32);
        ns_p256.digest = P256_DIGEST;
    }

    BenchResult nettle_r_vp256 = run_bench_op(&nv_p256, nettle_verify_bench, 20, 100);
    BenchResult nettle_r_sp256 = run_bench_op(&ns_p256, nettle_sign_bench, 20, 100);
    BenchResult nettle_r_a25 = run_bench_op(&nv_a25, nettle_verify_bench, 20, 100);

    dsa_signature_clear(&nv_p256.sig); ecc_point_clear(&nv_p256.pub);
    dsa_signature_clear(&nv_a25.sig); ecc_point_clear(&nv_a25.pub);
    ecc_scalar_clear(&ns_p256.priv);

    /* Nettle Wycheproof v1 P-256 valid corpus */
    struct ecc_point nwp_pubs[WP_P256_KEY_COUNT];
    for (int k = 0; k < WP_P256_KEY_COUNT; k++) {
        mpz_t x, y;
        mpz_init(x); mpz_init(y);
        mpz_import(x, 32, 1, 1, 1, 0, WP_P256_KEYS_UNCOMP + k * 65 + 1);
        mpz_import(y, 32, 1, 1, 1, 0, WP_P256_KEYS_UNCOMP + k * 65 + 33);
        ecc_point_init(&nwp_pubs[k], nettle_get_secp_256r1());
        ecc_point_set(&nwp_pubs[k], x, y);
        mpz_clear(x); mpz_clear(y);
    }
    struct dsa_signature nwp_sigs[WP_P256_VALID_COUNT];
    const uint8_t *nwp_digs[WP_P256_VALID_COUNT];
    int nwp_kidx[WP_P256_VALID_COUNT];
    int np = 0;
    for (int i = 0; i < WP_P256_CASE_COUNT; i++) {
        if (!WP_P256_META[i].expected_valid) continue;
        dsa_signature_init(&nwp_sigs[np]);
        mpz_import(nwp_sigs[np].r, 32, 1, 1, 1, 0, WP_P256_RS_R + i * 32);
        mpz_import(nwp_sigs[np].s, 32, 1, 1, 1, 0, WP_P256_RS_S + i * 32);
        nwp_digs[np] = WP_P256_DIGESTS + i * 32;
        nwp_kidx[np] = WP_P256_META[i].key_idx;
        np++;
    }
    NettleWpValidCtx nwp_ctx = { nwp_pubs, nwp_sigs, nwp_digs, nwp_kidx, np };
    CorpusResult nettle_wp_p256_valid = run_bench_corpus(&nwp_ctx, nettle_wp_valid_run, WP_P256_VALID_COUNT);
    for (int k = 0; k < WP_P256_KEY_COUNT; k++) ecc_point_clear(&nwp_pubs[k]);
    for (int i = 0; i < np; i++) dsa_signature_clear(&nwp_sigs[i]);

#ifdef HAVE_LIBSECP256K1
    /* ---- 3b. Bitcoin Core libsecp256k1 ---- */
    secp256k1_context *secp_ctx = secp256k1_context_create(SECP256K1_CONTEXT_NONE);
    if (!secp_ctx) {
        fprintf(stderr, "libsecp256k1 context create failed\n");
        return 1;
    }
    {
        uint8_t secp_seed[32];
        secp_fill_rand32(secp_seed);
        if (!secp256k1_context_randomize(secp_ctx, secp_seed)) {
            fprintf(stderr, "libsecp256k1 context_randomize failed\n");
            secp256k1_context_destroy(secp_ctx);
            return 1;
        }
    }

    secp256k1_pubkey secp_k1_pub;
    if (!secp256k1_ec_pubkey_parse(secp_ctx, &secp_k1_pub, K1_PUB_UNCOMP, 65)) {
        fprintf(stderr, "libsecp256k1 K1 pubkey parse failed\n");
        secp256k1_context_destroy(secp_ctx);
        return 1;
    }

    /* Self-check: sign pinned frozen vector, assert exact DER parity with Silverfire, and cross-verify */
    {
        secp256k1_ecdsa_signature sig_gen, sig_chk;
        uint8_t der_gen[128];
        size_t der_gen_len = sizeof(der_gen);
        if (!secp256k1_ecdsa_sign(secp_ctx, &sig_gen, K1_DIGEST, PRIV_32B,
                                  secp256k1_nonce_function_rfc6979, NULL) ||
            !secp256k1_ecdsa_signature_serialize_der(secp_ctx, der_gen, &der_gen_len, &sig_gen)) {
            fprintf(stderr, "libsecp256k1 frozen sign self-check failed\n");
            secp256k1_context_destroy(secp_ctx);
            return 1;
        }
        if (der_gen_len != K1_DER_LEN || memcmp(der_gen, K1_DER, K1_DER_LEN) != 0) {
            fprintf(stderr, "libsecp256k1 frozen sign DER parity mismatch vs Silverfire!\n");
            secp256k1_context_destroy(secp_ctx);
            return 1;
        }
        if (!secp256k1_ecdsa_signature_parse_der(secp_ctx, &sig_chk, der_gen, der_gen_len) ||
            !secp256k1_ecdsa_verify(secp_ctx, &sig_chk, K1_DIGEST, &secp_k1_pub)) {
            fprintf(stderr, "libsecp256k1 frozen sign cross-verify failed!\n");
            secp256k1_context_destroy(secp_ctx);
            return 1;
        }
    }

    SecpVerifyCtx sv_k1 = { secp_ctx, &secp_k1_pub, K1_DIGEST, K1_DER, K1_DER_LEN };
    SecpSignCtx ss_k1 = { secp_ctx, PRIV_32B, K1_DIGEST };
    BenchResult secp_r_vk1 = run_bench_op(&sv_k1, secp_verify_bench, 20, 200);
    BenchResult secp_r_sk1 = run_bench_op(&ss_k1, secp_sign_bench, 20, 200);

    secp256k1_pubkey swp_k1_keys[WP_K1_KEY_COUNT];
    for (int k = 0; k < WP_K1_KEY_COUNT; k++) {
        if (!secp256k1_ec_pubkey_parse(secp_ctx, &swp_k1_keys[k], WP_K1_KEYS_UNCOMP + k * 65, 65)) {
            fprintf(stderr, "libsecp256k1 wycheproof pubkey %d parse failed\n", k);
            secp256k1_context_destroy(secp_ctx);
            return 1;
        }
    }
    SecpWpCtx swp_k1_valid_ctx = { secp_ctx, swp_k1_keys, WP_K1_META, WP_K1_DIGESTS, WP_K1_DERS, WP_K1_CASE_COUNT, 1 };
    SecpWpCtx swp_k1_all_ctx = { secp_ctx, swp_k1_keys, WP_K1_META, WP_K1_DIGESTS, WP_K1_DERS, WP_K1_CASE_COUNT, 0 };
    CorpusResult secp_wp_k1_valid = run_bench_corpus(&swp_k1_valid_ctx, secp_wp_run, WP_K1_VALID_COUNT);
    CorpusResult secp_wp_k1_all = run_bench_corpus(&swp_k1_all_ctx, secp_wp_run, WP_K1_CASE_COUNT);

    uint8_t sk1_r[32], sk1_s[32], sk1_der[128]; size_t sk1_dlen = 128;
    if (!secp_sign_exact_rfc6979_low_s(secp_ctx, PRIV_32B, MATT_DIGEST, sk1_r, sk1_s, sk1_der, &sk1_dlen)) {
        fprintf(stderr, "libsecp256k1 Matt Corallo sign failed\n");
        secp256k1_context_destroy(secp_ctx);
        return 1;
    }
    {
        secp256k1_ecdsa_signature matt_chk;
        if (!secp256k1_ecdsa_signature_parse_der(secp_ctx, &matt_chk, sk1_der, sk1_dlen) ||
            !secp256k1_ecdsa_verify(secp_ctx, &matt_chk, MATT_DIGEST, &secp_k1_pub)) {
            fprintf(stderr, "libsecp256k1 Matt Corallo cross-verify failed\n");
            secp256k1_context_destroy(secp_ctx);
            return 1;
        }
    }
    char h_sk1_r[65], h_sk1_s[65], h_sk1_der[257];
    hex_encode(sk1_r, 32, h_sk1_r); hex_encode(sk1_s, 32, h_sk1_s); hex_encode(sk1_der, sk1_dlen, h_sk1_der);

    secp256k1_context_destroy(secp_ctx);
#endif

    /* ---- 4. Matt Corallo 51-byte cross-implementation signatures ---- */
    uint8_t ok1_r[32], ok1_s[32], ok1_der[128]; size_t ok1_dlen = 128;
    uint8_t op2_r[32], op2_s[32], op2_der[128]; size_t op2_dlen = 128;
    uint8_t gk1_r[32], gk1_s[32], gk1_der[128]; size_t gk1_dlen = 128;
    uint8_t gp2_r[32], gp2_s[32], gp2_der[128]; size_t gp2_dlen = 128;
    uint8_t np2_r[32], np2_s[32], np2_der[128]; size_t np2_dlen = 128;

    ossl_sign_exact_rfc6979("secp256k1", PRIV_32B, K1_PUB_UNCOMP, MATT_DIGEST, ok1_r, ok1_s, ok1_der, &ok1_dlen);
    ossl_sign_exact_rfc6979("prime256v1", PRIV_32B, P256_PUB_UNCOMP, MATT_DIGEST, op2_r, op2_s, op2_der, &op2_dlen);
    gcry_sign_exact_rfc6979("secp256k1", PRIV_32B, MATT_DIGEST, gk1_r, gk1_s, gk1_der, &gk1_dlen);
    gcry_sign_exact_rfc6979("NIST P-256", PRIV_32B, MATT_DIGEST, gp2_r, gp2_s, gp2_der, &gp2_dlen);
    nettle_sign_p256_exact(PRIV_32B, MATT_DIGEST, np2_r, np2_s, np2_der, &np2_dlen);

    char h_ok1_r[65], h_ok1_s[65], h_ok1_der[257];
    char h_op2_r[65], h_op2_s[65], h_op2_der[257];
    char h_gk1_r[65], h_gk1_s[65], h_gk1_der[257];
    char h_gp2_r[65], h_gp2_s[65], h_gp2_der[257];
    char h_np2_r[65], h_np2_s[65], h_np2_der[257];
    char h_matt_dig[65];

    hex_encode(MATT_DIGEST, 32, h_matt_dig);
    hex_encode(ok1_r, 32, h_ok1_r); hex_encode(ok1_s, 32, h_ok1_s); hex_encode(ok1_der, ok1_dlen, h_ok1_der);
    hex_encode(op2_r, 32, h_op2_r); hex_encode(op2_s, 32, h_op2_s); hex_encode(op2_der, op2_dlen, h_op2_der);
    hex_encode(gk1_r, 32, h_gk1_r); hex_encode(gk1_s, 32, h_gk1_s); hex_encode(gk1_der, gk1_dlen, h_gk1_der);
    hex_encode(gp2_r, 32, h_gp2_r); hex_encode(gp2_s, 32, h_gp2_s); hex_encode(gp2_der, gp2_dlen, h_gp2_der);
    hex_encode(np2_r, 32, h_np2_r); hex_encode(np2_s, 32, h_np2_s); hex_encode(np2_der, np2_dlen, h_np2_der);

    /* Emit JSON */
    printf("{\n");
    printf("  \"self_check_checksum\": %d,\n", self_chk);
    print_provenance_json();
    printf("  \"versions\": {\n");
    printf("    \"openssl\": \"%s\",\n", OpenSSL_version(OPENSSL_VERSION));
    printf("    \"libgcrypt\": \"%s\",\n", gcry_check_version(NULL));
#ifdef HAVE_LIBSECP256K1
    printf("    \"nettle\": \"%d.%d\",\n", nettle_version_major(), nettle_version_minor());
    printf("    \"libsecp256k1\": \"%s\"\n", LIBSECP256K1_VERSION);
#else
    printf("    \"nettle\": \"%d.%d\",\n", nettle_version_major(), nettle_version_minor());
    printf("    \"libsecp256k1\": null\n");
#endif
    printf("  },\n");
    printf("  \"engines\": {\n");

    printf("    \"openssl\": {\n      \"ops\": {\n");
    print_op_json("sha256_32b", ossl_r_sha32, 1);
    print_op_json("sha256_1kib", ossl_r_sha1k, 1);
    print_op_json("hmac_sha256_32b", ossl_r_hmac, 1);
    print_op_json("secp256k1_verify", ossl_r_vk1, 1);
    print_op_json("p256_verify", ossl_r_vp256, 1);
    print_op_json("secp256k1_sign_ct", ossl_r_sk1, 1);
    print_op_json("p256_sign_ct", ossl_r_sp256, 1);
    print_op_json("rfc6979_a25_p256_verify", ossl_r_a25, 0);
    printf("      },\n      \"corpora\": {\n");
    print_corpus_json("wycheproof_k1_valid", ossl_wp_k1_valid, 1);
    print_corpus_json("wycheproof_k1_all", ossl_wp_k1_all, 1);
    print_corpus_json("wycheproof_p256_valid", ossl_wp_p256_valid, 1);
    print_corpus_json("wycheproof_p256_all", ossl_wp_p256_all, 0);
    printf("      }\n    },\n");

    printf("    \"libgcrypt\": {\n      \"ops\": {\n");
    print_op_json("sha256_32b", gcry_r_sha32, 1);
    print_op_json("sha256_1kib", gcry_r_sha1k, 1);
    print_op_json("hmac_sha256_32b", gcry_r_hmac, 1);
    print_op_json("secp256k1_verify", gcry_r_vk1, 1);
    print_op_json("p256_verify", gcry_r_vp256, 1);
    print_op_json("secp256k1_sign_ct", gcry_r_sk1, 1);
    print_op_json("p256_sign_ct", gcry_r_sp256, 1);
    print_op_json("rfc6979_a25_p256_verify", gcry_r_a25, 0);
    printf("      },\n      \"corpora\": {\n");
    print_corpus_json("wycheproof_k1_valid", gcry_wp_k1_valid, 1);
    print_corpus_json("wycheproof_p256_valid", gcry_wp_p256_valid, 0);
    printf("      }\n    },\n");

    printf("    \"nettle\": {\n      \"ops\": {\n");
    print_op_json("sha256_32b", nettle_r_sha32, 1);
    print_op_json("sha256_1kib", nettle_r_sha1k, 1);
    print_op_json("hmac_sha256_32b", nettle_r_hmac, 1);
    printf("      \"secp256k1_verify\": {\"status\": \"unsupported_curve_upstream\"},\n");
    print_op_json("p256_verify", nettle_r_vp256, 1);
    printf("      \"secp256k1_sign_ct\": {\"status\": \"unsupported_curve_upstream\"},\n");
    print_op_json("p256_sign_ct", nettle_r_sp256, 1);
    print_op_json("rfc6979_a25_p256_verify", nettle_r_a25, 0);
    printf("      },\n      \"corpora\": {\n");
    print_corpus_json("wycheproof_p256_valid", nettle_wp_p256_valid, 0);
#ifdef HAVE_LIBSECP256K1
    printf("      }\n    },\n");

    printf("    \"libsecp256k1\": {\n      \"ops\": {\n");
    printf("      \"sha256_32b\": {\"status\": \"unsupported_op_upstream\"},\n");
    printf("      \"sha256_1kib\": {\"status\": \"unsupported_op_upstream\"},\n");
    printf("      \"hmac_sha256_32b\": {\"status\": \"unsupported_op_upstream\"},\n");
    print_op_json("secp256k1_verify", secp_r_vk1, 1);
    printf("      \"p256_verify\": {\"status\": \"unsupported_curve_upstream\"},\n");
    print_op_json("secp256k1_sign_ct", secp_r_sk1, 1);
    printf("      \"p256_sign_ct\": {\"status\": \"unsupported_curve_upstream\"},\n");
    printf("      \"rfc6979_a25_p256_verify\": {\"status\": \"unsupported_curve_upstream\"}\n");
    printf("      },\n      \"corpora\": {\n");
    print_corpus_json("wycheproof_k1_valid", secp_wp_k1_valid, 1);
    print_corpus_json("wycheproof_k1_all", secp_wp_k1_all, 0);
    printf("      }\n    }\n");
#else
    printf("      }\n    }\n");
#endif

    printf("  },\n");
    printf("  \"matt_corallo\": {\n");
    printf("    \"sha256_hex\": \"%s\",\n", h_matt_dig);
    printf("    \"openssl_secp256k1\": {\"r_hex\": \"%s\", \"s_hex\": \"%s\", \"der_hex\": \"%s\"},\n", h_ok1_r, h_ok1_s, h_ok1_der);
    printf("    \"openssl_p256\": {\"r_hex\": \"%s\", \"s_hex\": \"%s\", \"der_hex\": \"%s\"},\n", h_op2_r, h_op2_s, h_op2_der);
    printf("    \"libgcrypt_secp256k1\": {\"r_hex\": \"%s\", \"s_hex\": \"%s\", \"der_hex\": \"%s\"},\n", h_gk1_r, h_gk1_s, h_gk1_der);
    printf("    \"libgcrypt_p256\": {\"r_hex\": \"%s\", \"s_hex\": \"%s\", \"der_hex\": \"%s\"},\n", h_gp2_r, h_gp2_s, h_gp2_der);
#ifdef HAVE_LIBSECP256K1
    printf("    \"nettle_p256\": {\"r_hex\": \"%s\", \"s_hex\": \"%s\", \"der_hex\": \"%s\"},\n", h_np2_r, h_np2_s, h_np2_der);
    printf("    \"libsecp256k1_secp256k1\": {\"r_hex\": \"%s\", \"s_hex\": \"%s\", \"der_hex\": \"%s\"}\n", h_sk1_r, h_sk1_s, h_sk1_der);
#else
    printf("    \"nettle_p256\": {\"r_hex\": \"%s\", \"s_hex\": \"%s\", \"der_hex\": \"%s\"}\n", h_np2_r, h_np2_s, h_np2_der);
#endif
    printf("  }\n");
    printf("}\n");
    return 0;
}
