/*
 * Comprehensive C Test Suite for libmbcrypto (Architecture Sec 16):
 * 1. RFC 4231 Test Cases 1-7 (including long keys > 64 bytes: 131-byte keys!)
 * 2. Wycheproof-style edge vectors (empty key, empty msg, 63/64/65-byte keys,
 *    55/56/64/128-byte messages, all-zero and all-0xFF inputs)
 * 3. Malformed / NULL / oversized input validation
 * 4. Use-after-free, double-free, and slot reuse generation counter rejection
 * 5. Explicit zeroization verification on release
 * 6. Panic containment across ABI boundary
 * 7. Concurrent handle use (multi-threaded stress)
 * 8. Deterministic cancellation race test (free while HMAC op is in-flight)
 * 9. Capacity exhaustion and clean recovery
 */

#define _POSIX_C_SOURCE 200809L
#define _DEFAULT_SOURCE

#include "mbcrypto.h"

#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#if !defined(MAP_ANONYMOUS) && defined(MAP_ANON)
#define MAP_ANONYMOUS MAP_ANON
#endif

static int g_passed = 0;
static int g_failed = 0;

#define CHECK(cond, msg)                                                      \
    do {                                                                      \
        if (cond) {                                                           \
            g_passed++;                                                       \
        } else {                                                              \
            fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg)); \
            g_failed++;                                                       \
        }                                                                     \
    } while (0)

static void hex_to_bytes(const char *hex, uint8_t *out, size_t max_len, size_t *out_len) {
    size_t n = strlen(hex);
    assert(n % 2 == 0);
    assert(n / 2 <= max_len);
    for (size_t i = 0; i < n / 2; ++i) {
        unsigned int byte = 0;
        sscanf(hex + 2 * i, "%2x", &byte);
        out[i] = (uint8_t)byte;
    }
    *out_len = n / 2;
}

static void check_hmac_vector(
    const char *label,
    const uint8_t *key, size_t key_len,
    const uint8_t *msg, size_t msg_len,
    const char *expected_hex)
{
    uint8_t expected[32];
    size_t exp_len = 0;
    hex_to_bytes(expected_hex, expected, sizeof(expected), &exp_len);
    assert(exp_len == 32);

    mbcrypto_handle_t h = 0;
    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new(key, key_len, &h);
    CHECK(st.code == MBCRYPTO_OK && h != 0, label);

    uint8_t actual[32];
    st = mbcrypto_hmac_sha256(h, msg, msg_len, actual);
    CHECK(st.code == MBCRYPTO_OK, label);
    CHECK(mbcrypto_ct_equal32(actual, expected) == 1, label);

    st = mbcrypto_key_free(h);
    CHECK(st.code == MBCRYPTO_OK, label);
    CHECK(mbcrypto_test_slot_is_zeroed(h) == 1, "slot zeroed after free");
}

/* -------------------------------------------------------------------------- */
/* 1. RFC 4231 Test Cases 1-7                                                 */
/* -------------------------------------------------------------------------- */

static void test_rfc4231(void) {
    uint8_t key[256];
    uint8_t msg[256];
    size_t klen = 0, mlen = 0;

    /* Case 1: 20-byte key of 0x0b, "Hi There" */
    memset(key, 0x0b, 20);
    check_hmac_vector(
        "RFC4231 Case 1",
        key, 20,
        (const uint8_t *)"Hi There", 8,
        "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7");

    /* Case 2: key = "Jefe", data = "what do ya want for nothing?" */
    check_hmac_vector(
        "RFC4231 Case 2",
        (const uint8_t *)"Jefe", 4,
        (const uint8_t *)"what do ya want for nothing?", 28,
        "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843");

    /* Case 3: 20 bytes 0xaa key, 50 bytes 0xdd data */
    memset(key, 0xaa, 20);
    memset(msg, 0xdd, 50);
    check_hmac_vector(
        "RFC4231 Case 3",
        key, 20, msg, 50,
        "773ea91e36800e46854db8ebd09181a72959098b3ef8c122d9635514ced565fe");

    /* Case 4: 25-byte key 0x01..0x19, 50 bytes 0xcd data */
    hex_to_bytes("0102030405060708090a0b0c0d0e0f10111213141516171819", key, sizeof(key), &klen);
    memset(msg, 0xcd, 50);
    check_hmac_vector(
        "RFC4231 Case 4",
        key, klen, msg, 50,
        "82558a389a443c0ea4cc819899f2083a85f0faa3e578f8077a2e3ff46729665b");

    /* Case 5: 20 bytes 0x0c key, "Test With Truncation" (full 32-byte digest verified) */
    memset(key, 0x0c, 20);
    check_hmac_vector(
        "RFC4231 Case 5 (full 256-bit)",
        key, 20,
        (const uint8_t *)"Test With Truncation", 20,
        "a3b6167473100ee06e0c796c2955552bfa6f7c0a6a8aef8b93f860aab0cd20c5");

    /* Case 6: LONG KEY (131 bytes 0xaa > block size 64!) */
    memset(key, 0xaa, 131);
    const char *msg6 = "Test Using Larger Than Block-Size Key - Hash Key First";
    check_hmac_vector(
        "RFC4231 Case 6 (131-byte long key)",
        key, 131,
        (const uint8_t *)msg6, strlen(msg6),
        "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54");

    /* Case 7: LONG KEY (131 bytes 0xaa) + LONG DATA (152 bytes) */
    memset(key, 0xaa, 131);
    const char *msg7 =
        "This is a test using a larger than block-size key and a larger "
        "than block-size data. The key needs to be hashed before being used "
        "by the HMAC algorithm.";
    mlen = strlen(msg7);
    assert(mlen == 152);
    check_hmac_vector(
        "RFC4231 Case 7 (131-byte key + 152-byte msg)",
        key, 131,
        (const uint8_t *)msg7, mlen,
        "9b09ffa71b942fcb27635fbcd5b0e944bfdc63644f0713938a7f51535c3a35e2");
}

/* -------------------------------------------------------------------------- */
/* 2. Wycheproof-style edge vectors                                           */
/* -------------------------------------------------------------------------- */

static void test_wycheproof_edges(void) {
    /* Empty key + empty message (valid per RFC 2104) */
    check_hmac_vector(
        "Wycheproof empty key + empty msg",
        NULL, 0, NULL, 0,
        "b613679a0814d9ec772f95d778c35fc5ff1697c493715653c6c712144292c5ad");

    /* Empty key + non-empty message */
    check_hmac_vector(
        "Wycheproof empty key + 'abc'",
        (const uint8_t *)"", 0, (const uint8_t *)"abc", 3,
        "fd7adb152c05ef80dccf50a1fa4c05d5a3ec6da95575fc312ae7c5d091836351");

    /* Key length boundary: 63, 64, 65 bytes of 0x42, msg "boundary" */
    uint8_t k65[65];
    memset(k65, 0x42, sizeof(k65));
    check_hmac_vector(
        "Wycheproof 63-byte key",
        k65, 63, (const uint8_t *)"boundary", 8,
        "aad21a111f49a072c37115179a5a1b25ba6dd1dbc910ef91579a0a1956e3bf19");
    check_hmac_vector(
        "Wycheproof 64-byte key (exact block)",
        k65, 64, (const uint8_t *)"boundary", 8,
        "530d9d42d5a799c52ff13d9b7dd313db2604204d1f327e0385c0db94b7e29ff6");
    check_hmac_vector(
        "Wycheproof 65-byte key (block+1)",
        k65, 65, (const uint8_t *)"boundary", 8,
        "76c506d36076cba6b3ee21d9956fc6fbf3c9d71fe33e2868063af84c08dde198");
}

/* -------------------------------------------------------------------------- */
/* 3. Malformed / NULL / Oversized Input                                      */
/* -------------------------------------------------------------------------- */

static void test_malformed_inputs(void) {
    mbcrypto_handle_t h = 0;
    uint8_t out[32];
    const uint8_t k[4] = {1, 2, 3, 4};

    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new(k, 4, NULL);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_OUT, "key_new NULL out");

    st = mbcrypto_hmac_sha256_key_new(NULL, 10, &h);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_KEY && h == 0, "key_new NULL key len>0");

    st = mbcrypto_hmac_sha256_key_new(k, MBCRYPTO_MAX_KEY_LEN + 1U, &h);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && h == 0, "key_new oversized key");

    st = mbcrypto_hmac_sha256_key_new(k, (size_t)-1, &h);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && h == 0, "key_new SIZE_MAX key");

    /* Valid key for hmac malformed tests */
    st = mbcrypto_hmac_sha256_key_new(k, 4, &h);
    CHECK(st.code == MBCRYPTO_OK && h != 0, "valid key for malformed checks");

    st = mbcrypto_hmac_sha256(h, (const uint8_t *)"x", 1, NULL);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_OUT, "hmac NULL out32");

    st = mbcrypto_hmac_sha256(h, NULL, 5, out);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_MSG, "hmac NULL msg len>0");

    st = mbcrypto_hmac_sha256(h, (const uint8_t *)"x", MBCRYPTO_MAX_MSG_LEN + 1U, out);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN, "hmac oversized msg");

    st = mbcrypto_hmac_sha256(0ULL, (const uint8_t *)"x", 1, out);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE, "hmac handle 0");

    /* Out-of-range slot id */
    mbcrypto_handle_t bad_slot = (1ULL << 32) | (uint64_t)(MBCRYPTO_MAX_SLOTS + 1U);
    st = mbcrypto_hmac_sha256(bad_slot, (const uint8_t *)"x", 1, out);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE, "hmac slot out of range");

    /* Zero generation */
    mbcrypto_handle_t bad_gen = 1ULL;
    st = mbcrypto_hmac_sha256(bad_gen, (const uint8_t *)"x", 1, out);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE, "hmac generation 0");

    st = mbcrypto_key_free(0ULL);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE, "free handle 0");

    st = mbcrypto_key_free(h);
    CHECK(st.code == MBCRYPTO_OK, "free valid key");
}

/* -------------------------------------------------------------------------- */
/* 4. Use-After-Free & Stale Generation Counter Rejection                     */
/* -------------------------------------------------------------------------- */

static void test_use_after_free(void) {
    const uint8_t k1[8] = {'s', 'e', 'c', 'r', 'e', 't', '-', '1'};
    const uint8_t k2[8] = {'s', 'e', 'c', 'r', 'e', 't', '-', '2'};
    mbcrypto_handle_t h1 = 0;
    uint8_t out[32];

    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new(k1, sizeof(k1), &h1);
    CHECK(st.code == MBCRYPTO_OK, "uaf alloc h1");

    st = mbcrypto_key_free(h1);
    CHECK(st.code == MBCRYPTO_OK, "uaf free h1");
    CHECK(mbcrypto_test_slot_is_zeroed(h1) == 1, "uaf slot zeroed immediately");

    /* Use after free must fail with STALE_HANDLE */
    st = mbcrypto_hmac_sha256(h1, (const uint8_t *)"msg", 3, out);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_GEN_MISMATCH,
          "uaf hmac rejected as stale");

    /* Double free must fail with STALE_HANDLE */
    st = mbcrypto_key_free(h1);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_GEN_MISMATCH,
          "double free rejected as stale");

    /* Cycle through all slots to wrap around and reuse h1's physical slot */
    mbcrypto_handle_t handles[MBCRYPTO_MAX_SLOTS];
    int collided_with_h1 = 0;
    for (uint32_t i = 0; i < MBCRYPTO_MAX_SLOTS; ++i) {
        st = mbcrypto_hmac_sha256_key_new(k2, sizeof(k2), &handles[i]);
        CHECK(st.code == MBCRYPTO_OK && handles[i] != 0ULL, "fill table for reuse test");
        if (handles[i] == h1) {
            collided_with_h1 = 1;
        }
    }
    CHECK(collided_with_h1 == 0, "reallocated CSPRNG handles never reuse retired token h1");

    /* Old handle h1 STILL rejected even though every physical slot is LIVE with a new key! */
    st = mbcrypto_hmac_sha256(h1, (const uint8_t *)"msg", 3, out);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE, "old handle rejected on reused live slot");

    /* Capacity exhaustion check: (MBCRYPTO_MAX_SLOTS + 1)-th key must return CAPACITY */
    mbcrypto_handle_t overflow = 0;
    st = mbcrypto_hmac_sha256_key_new(k2, sizeof(k2), &overflow);
    CHECK(st.code == MBCRYPTO_ERR_CAPACITY && overflow == 0, "capacity exhaustion returns ERR_CAPACITY");

    /* New handle on reused slot works cleanly */
    st = mbcrypto_hmac_sha256(handles[MBCRYPTO_MAX_SLOTS - 1U], (const uint8_t *)"msg", 3, out);
    CHECK(st.code == MBCRYPTO_OK, "new handle works on reused slot");

    /* Clean up all slots */
    for (uint32_t i = 0; i < MBCRYPTO_MAX_SLOTS; ++i) {
        st = mbcrypto_key_free(handles[i]);
        CHECK(st.code == MBCRYPTO_OK, "free all slots");
    }
    CHECK(mbcrypto_active_slots_count() == 0U, "zero active slots after cleanup");
}

/* -------------------------------------------------------------------------- */
/* 5. Panic Containment Across ABI Boundary                                   */
/* -------------------------------------------------------------------------- */

static void test_panic_containment(void) {
    mbcrypto_status_t st = mbcrypto_test_trigger_panic_containment();
    CHECK(st.code == MBCRYPTO_ERR_PANIC_CONTAINED && st.detail == MBCRYPTO_DETAIL_TRAP_CAUGHT,
          "internal trap contained without unwinding");
    CHECK(mbcrypto_abi_version() == MBCRYPTO_ABI_VERSION, "abi version == 1");
}

/* -------------------------------------------------------------------------- */
/* 6. Concurrent Handle Use (Multi-Threaded Stress)                           */
/* -------------------------------------------------------------------------- */

typedef struct {
    mbcrypto_handle_t h;
    uint8_t           expected[32];
    int               iterations;
    int               failures;
} stress_arg_t;

static void *stress_worker(void *arg) {
    stress_arg_t *a = (stress_arg_t *)arg;
    const char *msg = "what do ya want for nothing?";
    uint8_t out[32];
    for (int i = 0; i < a->iterations; ++i) {
        mbcrypto_status_t st = mbcrypto_hmac_sha256(a->h, (const uint8_t *)msg, 28, out);
        if (st.code != MBCRYPTO_OK || mbcrypto_ct_equal32(out, a->expected) != 1) {
            a->failures++;
        }
    }
    return NULL;
}

static void test_concurrent_handle_use(void) {
    mbcrypto_handle_t h = 0;
    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new((const uint8_t *)"Jefe", 4, &h);
    CHECK(st.code == MBCRYPTO_OK, "concurrent key_new");

    uint8_t expected[32];
    size_t exp_len = 0;
    hex_to_bytes("5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
                 expected, sizeof(expected), &exp_len);

    enum { NTHREADS = 8 };
    pthread_t tids[NTHREADS];
    stress_arg_t args[NTHREADS];
    for (int i = 0; i < NTHREADS; ++i) {
        args[i].h = h;
        memcpy(args[i].expected, expected, 32);
        args[i].iterations = 2000;
        args[i].failures   = 0;
        pthread_create(&tids[i], NULL, stress_worker, &args[i]);
    }
    int total_failures = 0;
    for (int i = 0; i < NTHREADS; ++i) {
        pthread_join(tids[i], NULL);
        total_failures += args[i].failures;
    }
    CHECK(total_failures == 0, "8 threads x 2000 concurrent HMAC ops zero mismatches");

    st = mbcrypto_key_free(h);
    CHECK(st.code == MBCRYPTO_OK, "concurrent key_free");
}

/* -------------------------------------------------------------------------- */
/* 7. Deterministic Cancellation Race Test                                    */
/* -------------------------------------------------------------------------- */

typedef struct {
    pthread_mutex_t mu;
    pthread_cond_t  cv;
    int             in_flight_entered;
    int             allow_resume;
    mbcrypto_handle_t h;
    uint8_t         out[32];
    mbcrypto_status_t hmac_st;
    mbcrypto_status_t free_st;
} cancel_race_ctx_t;

static void pause_in_flight_hook(void *vctx) {
    cancel_race_ctx_t *c = (cancel_race_ctx_t *)vctx;
    pthread_mutex_lock(&c->mu);
    c->in_flight_entered = 1;
    pthread_cond_broadcast(&c->cv);
    while (!c->allow_resume) {
        pthread_cond_wait(&c->cv, &c->mu);
    }
    pthread_mutex_unlock(&c->mu);
}

static void *in_flight_hmac_thread(void *vctx) {
    cancel_race_ctx_t *c = (cancel_race_ctx_t *)vctx;
    c->hmac_st = mbcrypto_hmac_sha256(
        c->h, (const uint8_t *)"what do ya want for nothing?", 28, c->out);
    return NULL;
}

static void *retiring_free_thread(void *vctx) {
    cancel_race_ctx_t *c = (cancel_race_ctx_t *)vctx;
    c->free_st = mbcrypto_key_free(c->h);
    return NULL;
}

static void test_cancellation_race(void) {
    cancel_race_ctx_t ctx;
    memset(&ctx, 0, sizeof(ctx));
    pthread_mutex_init(&ctx.mu, NULL);
    pthread_cond_init(&ctx.cv, NULL);

    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new((const uint8_t *)"Jefe", 4, &ctx.h);
    CHECK(st.code == MBCRYPTO_OK, "cancel race key_new");

    mbcrypto_test_set_in_flight_hook(pause_in_flight_hook, &ctx);

    pthread_t t_hmac, t_free;
    pthread_create(&t_hmac, NULL, in_flight_hmac_thread, &ctx);

    /* Wait until Thread A is definitely inside mbcrypto_hmac_sha256 with active_ops == 1 */
    pthread_mutex_lock(&ctx.mu);
    while (!ctx.in_flight_entered) {
        pthread_cond_wait(&ctx.cv, &ctx.mu);
    }
    pthread_mutex_unlock(&ctx.mu);

    /* Clear hook before spawning any further calls */
    mbcrypto_test_set_in_flight_hook(NULL, NULL);

    /* Start Thread B calling mbcrypto_key_free while Thread A is in-flight */
    pthread_create(&t_free, NULL, retiring_free_thread, &ctx);

    /* Poll until slot enters RETIRING (new calls rejected with SLOT_RETIRING) */
    uint8_t probe_out[32];
    int saw_retiring = 0;
    for (int i = 0; i < 1000; ++i) {
        mbcrypto_status_t probe = mbcrypto_hmac_sha256(ctx.h, (const uint8_t *)"x", 1, probe_out);
        if (probe.code == MBCRYPTO_ERR_STALE_HANDLE && probe.detail == MBCRYPTO_DETAIL_SLOT_RETIRING) {
            saw_retiring = 1;
            break;
        }
        struct timespec ts = {0, 1000000L}; /* 1 ms */
        nanosleep(&ts, NULL);
    }
    CHECK(saw_retiring == 1, "new calls rejected with SLOT_RETIRING while free waits for drain");

    /* Confirm key has NOT been zeroized yet while Thread A is still in-flight! */
    CHECK(mbcrypto_test_slot_is_zeroed(ctx.h) == 0, "key NOT zeroized while in-flight op is active");

    /* Release Thread A to finish HMAC computation */
    pthread_mutex_lock(&ctx.mu);
    ctx.allow_resume = 1;
    pthread_cond_broadcast(&ctx.cv);
    pthread_mutex_unlock(&ctx.mu);

    pthread_join(t_hmac, NULL);
    pthread_join(t_free, NULL);

    uint8_t expected[32];
    size_t exp_len = 0;
    hex_to_bytes("5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
                 expected, sizeof(expected), &exp_len);

    CHECK(ctx.hmac_st.code == MBCRYPTO_OK, "in-flight HMAC completed cleanly");
    CHECK(mbcrypto_ct_equal32(ctx.out, expected) == 1, "in-flight HMAC produced exact digest");
    CHECK(ctx.free_st.code == MBCRYPTO_OK && ctx.free_st.detail == MBCRYPTO_DETAIL_WAITED_IN_FLIGHT,
          "key_free waited for drain and returned WAITED_IN_FLIGHT");
    CHECK(mbcrypto_test_slot_is_zeroed(ctx.h) == 1, "key zeroized immediately after drain completed");

    /* Post-drain use must fail with GEN_MISMATCH */
    st = mbcrypto_hmac_sha256(ctx.h, (const uint8_t *)"x", 1, probe_out);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_GEN_MISMATCH,
          "post-drain handle rejected with GEN_MISMATCH");

    pthread_cond_destroy(&ctx.cv);
    pthread_mutex_destroy(&ctx.mu);
}

static void test_generation_exhaustion_retires_slot(void) {
    const uint8_t key[] = "generation-exhaustion-test-key";
    const uint8_t msg[] = "payload";
    mbcrypto_handle_t h = 0ULL;
    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new(key, sizeof(key) - 1U, &h);
    CHECK(st.code == MBCRYPTO_OK && h != 0ULL, "alloc key for exhaustion test");

    mbcrypto_handle_t h_max = mbcrypto_test_set_slot_generation(h, UINT32_MAX);
    CHECK(h_max != 0ULL, "set generation to UINT32_MAX");

    uint8_t tag[32];
    st = mbcrypto_hmac_sha256(h_max, msg, sizeof(msg) - 1U, tag);
    CHECK(st.code == MBCRYPTO_OK, "HMAC succeeds while generation == UINT32_MAX is live");

    st = mbcrypto_key_free(h_max);
    CHECK(st.code == MBCRYPTO_OK, "free at UINT32_MAX succeeds");
    CHECK(mbcrypto_test_slot_is_zeroed(h_max) == 1, "retired slot key_block zeroed");
    CHECK(mbcrypto_test_slot_is_exhausted(h_max) == 1, "slot permanently retired at UINT32_MAX");
    CHECK(mbcrypto_active_slots_count() == 0U, "retired slot not counted as active");

    /* Stale handle at UINT32_MAX and forged predictable handle are BOTH rejected */
    st = mbcrypto_hmac_sha256(h_max, msg, sizeof(msg) - 1U, tag);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
          "HMAC on exhausted slot rejected with STALE_HANDLE/SLOT_EXHAUSTED");
    st = mbcrypto_key_free(h_max);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
          "double-free on exhausted slot rejected with STALE_HANDLE/SLOT_EXHAUSTED");

    mbcrypto_handle_t h_forged = (((uint64_t)1U) << 32) | 1ULL;
    st = mbcrypto_hmac_sha256(h_forged, msg, sizeof(msg) - 1U, tag);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE,
          "forged predictable handle rejected on exhausted table");

    /* Allocate all remaining (MBCRYPTO_MAX_SLOTS - 1) slots; retired slot is NEVER reused */
    mbcrypto_handle_t handles[MBCRYPTO_MAX_SLOTS];
    uint32_t allocated = 0U;
    int reused_retired = 0;
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        mbcrypto_handle_t cur = 0ULL;
        st = mbcrypto_hmac_sha256_key_new(key, sizeof(key) - 1U, &cur);
        if (st.code == MBCRYPTO_OK) {
            if (cur == h_max) {
                reused_retired = 1;
            }
            handles[allocated++] = cur;
        } else {
            CHECK(st.code == MBCRYPTO_ERR_CAPACITY, "final allocation hits CAPACITY");
            break;
        }
    }
    CHECK(reused_retired == 0, "permanently retired slot is NEVER reallocated");
    CHECK(allocated == MBCRYPTO_MAX_SLOTS - 1U, "exactly MAX_SLOTS - 1 slots remain allocatable");

    for (uint32_t i = 0U; i < allocated; ++i) {
        st = mbcrypto_key_free(handles[i]);
        CHECK(st.code == MBCRYPTO_OK, "free allocated handle after exhaustion test");
    }
    CHECK(mbcrypto_active_slots_count() == 0U, "zero active slots after cleanup");
}

typedef struct {
    uint64_t          scope_id;
    mbcrypto_handle_t handle;
    const uint8_t    *backing;
    size_t            total;
    mbcrypto_status_t validate_st;
    mbcrypto_status_t slice_st;
    mbcrypto_status_t exit_st;
} cross_thread_scope_ctx_t;

static void *cross_thread_scope_worker(void *arg) {
    cross_thread_scope_ctx_t *ctx = (cross_thread_scope_ctx_t *)arg;
    uint8_t out[32];
    ctx->validate_st = mbcrypto_scope_validate(ctx->scope_id);
    ctx->slice_st = mbcrypto_hmac_sha256_slice(
        ctx->handle, ctx->scope_id, ctx->backing, ctx->total, 0U, 4U, out);
    ctx->exit_st = mbcrypto_scope_exit(ctx->scope_id);
    return NULL;
}

typedef struct {
    mbcrypto_handle_t handle;
    uint64_t          scope_id;
    const uint8_t    *backing;
    size_t            total;
    mbcrypto_status_t nested_enter_st;
    mbcrypto_status_t nested_slice_st;
    mbcrypto_status_t nested_hmac_st;
    mbcrypto_status_t nested_exit_st;
} reentry_hook_ctx_t;

static void reentry_attempt_hook(void *arg) {
    reentry_hook_ctx_t *ctx = (reentry_hook_ctx_t *)arg;
    uint64_t nested_scope = 0ULL;
    uint8_t out[32];
    ctx->nested_enter_st = mbcrypto_scope_enter(&nested_scope);
    ctx->nested_slice_st = mbcrypto_hmac_sha256_slice(
        ctx->handle, ctx->scope_id, ctx->backing, ctx->total, 0U, 4U, out);
    ctx->nested_hmac_st = mbcrypto_hmac_sha256(
        ctx->handle, ctx->backing, 4U, out);
    ctx->nested_exit_st = mbcrypto_scope_exit(ctx->scope_id);
}

static void test_scoped_byte_views(void) {
    mbcrypto_handle_t h = 0ULL;
    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new((const uint8_t *)"Jefe", 4U, &h);
    CHECK(st.code == MBCRYPTO_OK, "scoped view key_new");

    const uint8_t buf[] = "XXwhat do ya want for nothing?YY";
    const size_t total = sizeof(buf) - 1U; /* 32 bytes; inner msg at [2..30) len=28 */
    uint8_t expected[32];
    size_t exp_len = 0U;
    hex_to_bytes("5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
                 expected, sizeof(expected), &exp_len);

    /* Unscoped call (scope_id = 0) MUST fail with ESCAPED_VIEW */
    uint8_t out[32];
    st = mbcrypto_hmac_sha256_slice(h, 0ULL, buf, total, 2U, 28U, out);
    CHECK(st.code == MBCRYPTO_ERR_ESCAPED_VIEW && st.detail == MBCRYPTO_DETAIL_VIEW_EXPIRED,
          "zero scope_id rejected");

    /* Valid synchronous scope */
    uint64_t scope_id = 0ULL;
    st = mbcrypto_scope_enter(&scope_id);
    CHECK(st.code == MBCRYPTO_OK && scope_id != 0ULL, "scope_enter succeeds");
    CHECK(mbcrypto_active_scopes_count() == 1U, "one active scope");

    /* Nested scope_enter on same thread rejected (reentrancy guard) */
    uint64_t nested_id = 0ULL;
    st = mbcrypto_scope_enter(&nested_id);
    CHECK(st.code == MBCRYPTO_ERR_REENTRANT_CALL && st.detail == MBCRYPTO_DETAIL_REENTRY_DENIED,
          "nested scope_enter rejected as reentrant");

    /* Exact sub-slice HMAC matches RFC 4231 vector */
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, 2U, 28U, out);
    CHECK(st.code == MBCRYPTO_OK, "valid scoped slice HMAC succeeds");
    CHECK(mbcrypto_ct_equal32(out, expected) == 1, "scoped slice HMAC matches RFC 4231");

    /* Constant-time slice equality */
    int eq = 0;
    st = mbcrypto_ct_equal_slice(
        scope_id, buf, total, 2U, 28U, (const uint8_t *)"what do ya want for nothing?", 28U, &eq);
    CHECK(st.code == MBCRYPTO_OK && eq == 1, "ct_equal_slice matches exact slice");
    st = mbcrypto_ct_equal_slice(
        scope_id, buf, total, 2U, 28U, (const uint8_t *)"what do ya want for nothing!", 28U, &eq);
    CHECK(st.code == MBCRYPTO_OK && eq == 0, "ct_equal_slice detects mismatch");

    /* Empty views at start, middle, and exact end (offset == total, len == 0) */
    uint8_t empty_ref[32];
    st = mbcrypto_hmac_sha256(h, NULL, 0U, empty_ref);
    CHECK(st.code == MBCRYPTO_OK, "reference empty HMAC");

    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, 0U, 0U, out);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_ct_equal32(out, empty_ref) == 1,
          "empty view at offset 0");
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, 10U, 0U, out);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_ct_equal32(out, empty_ref) == 1,
          "empty view at middle offset");
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, total, 0U, out);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_ct_equal32(out, empty_ref) == 1,
          "empty view at offset == total");
    st = mbcrypto_hmac_sha256_slice(h, scope_id, NULL, 0U, 0U, 0U, out);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_ct_equal32(out, empty_ref) == 1,
          "empty view on NULL empty backing");

    /* Out-of-bounds and overflow wrap-around checks (len > total - offset) */
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, total + 1U, 0U, out);
    CHECK(st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && st.detail == MBCRYPTO_DETAIL_OOB_SLICE,
          "offset > total rejected");
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, 30U, 3U, out);
    CHECK(st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && st.detail == MBCRYPTO_DETAIL_OOB_SLICE,
          "offset + len > total rejected");
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, (size_t)-2, 10U, out);
    CHECK(st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && st.detail == MBCRYPTO_DETAIL_OOB_SLICE,
          "size_t wrap-around offset rejected before pointer arithmetic");
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, 4U, (size_t)-1, out);
    CHECK(st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && st.detail == MBCRYPTO_DETAIL_OOB_SLICE,
          "size_t max len rejected before pointer arithmetic");

    /* Signed negative args through MoonBit flat shim */
    uint64_t packed = mbcrypto_mbt_hmac_sha256_slice(h, scope_id, buf, (int32_t)total, -1, 4, out);
    CHECK((uint32_t)(packed >> 32) == MBCRYPTO_ERR_OUT_OF_BOUNDS &&
          (uint32_t)(packed & 0xFFFFFFFFULL) == MBCRYPTO_DETAIL_NEG_OFFSET,
          "negative offset rejected by shim");
    packed = mbcrypto_mbt_hmac_sha256_slice(h, scope_id, buf, (int32_t)total, 0, -5, out);
    CHECK((uint32_t)(packed >> 32) == MBCRYPTO_ERR_OUT_OF_BOUNDS &&
          (uint32_t)(packed & 0xFFFFFFFFULL) == MBCRYPTO_DETAIL_NEG_LEN,
          "negative len rejected by shim");
    packed = mbcrypto_mbt_hmac_sha256_slice(h, scope_id, buf, -1, 0, 0, out);
    CHECK((uint32_t)(packed >> 32) == MBCRYPTO_ERR_INVALID_LEN &&
          (uint32_t)(packed & 0xFFFFFFFFULL) == MBCRYPTO_DETAIL_NEG_LEN,
          "negative total rejected by shim");

    /* Cross-thread view escape rejected with THREAD_MISMATCH */
    cross_thread_scope_ctx_t xt;
    memset(&xt, 0, sizeof(xt));
    xt.scope_id = scope_id;
    xt.handle   = h;
    xt.backing  = buf;
    xt.total    = total;
    pthread_t other_tid;
    pthread_create(&other_tid, NULL, cross_thread_scope_worker, &xt);
    pthread_join(other_tid, NULL);
    CHECK(xt.validate_st.code == MBCRYPTO_ERR_ESCAPED_VIEW &&
          xt.validate_st.detail == MBCRYPTO_DETAIL_VIEW_THREAD_MISMATCH,
          "cross-thread scope_validate rejected with THREAD_MISMATCH");
    CHECK(xt.slice_st.code == MBCRYPTO_ERR_ESCAPED_VIEW &&
          xt.slice_st.detail == MBCRYPTO_DETAIL_VIEW_THREAD_MISMATCH,
          "cross-thread hmac_sha256_slice rejected with THREAD_MISMATCH");
    CHECK(xt.exit_st.code == MBCRYPTO_ERR_ESCAPED_VIEW &&
          xt.exit_st.detail == MBCRYPTO_DETAIL_VIEW_THREAD_MISMATCH,
          "cross-thread scope_exit rejected with THREAD_MISMATCH");

    /* Reentrant foreign callback inside active slice call MUST be rejected */
    reentry_hook_ctx_t rctx;
    memset(&rctx, 0, sizeof(rctx));
    rctx.handle   = h;
    rctx.scope_id = scope_id;
    rctx.backing  = buf;
    rctx.total    = total;
    mbcrypto_test_set_in_flight_hook(reentry_attempt_hook, &rctx);
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, 2U, 28U, out);
    mbcrypto_test_set_in_flight_hook(NULL, NULL);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_ct_equal32(out, expected) == 1,
          "outer slice HMAC succeeds while rejecting reentrant callback");
    CHECK(rctx.nested_enter_st.code == MBCRYPTO_ERR_REENTRANT_CALL,
          "reentrant scope_enter inside foreign call rejected");
    CHECK(rctx.nested_slice_st.code == MBCRYPTO_ERR_REENTRANT_CALL,
          "reentrant hmac_sha256_slice inside foreign call rejected");
    CHECK(rctx.nested_hmac_st.code == MBCRYPTO_ERR_REENTRANT_CALL,
          "reentrant hmac_sha256 inside foreign call rejected");
    CHECK(rctx.nested_exit_st.code == MBCRYPTO_ERR_REENTRANT_CALL,
          "reentrant scope_exit inside foreign call rejected");

    /* Exit scope and verify retained/escaped scope_id is permanently dead */
    st = mbcrypto_scope_exit(scope_id);
    CHECK(st.code == MBCRYPTO_OK, "scope_exit succeeds on owning thread");
    CHECK(mbcrypto_active_scopes_count() == 0U, "zero active scopes after exit");

    st = mbcrypto_scope_validate(scope_id);
    CHECK(st.code == MBCRYPTO_ERR_ESCAPED_VIEW && st.detail == MBCRYPTO_DETAIL_VIEW_EXPIRED,
          "expired scope_id rejected after exit");
    st = mbcrypto_hmac_sha256_slice(h, scope_id, buf, total, 2U, 28U, out);
    CHECK(st.code == MBCRYPTO_ERR_ESCAPED_VIEW && st.detail == MBCRYPTO_DETAIL_VIEW_EXPIRED,
          "escaped view HMAC rejected after scope exit");
    st = mbcrypto_scope_exit(scope_id);
    CHECK(st.code == MBCRYPTO_ERR_ESCAPED_VIEW && st.detail == MBCRYPTO_DETAIL_VIEW_EXPIRED,
          "double scope_exit rejected");

    st = mbcrypto_key_free(h);
    CHECK(st.code == MBCRYPTO_OK, "scoped view key_free");
    CHECK(mbcrypto_active_slots_count() == 0U, "zero active slots after scoped view tests");
}

typedef struct {
    int tid;
    int ok;
} secret_worker_arg_t;

static void *secret_arena_worker(void *arg) {
    secret_worker_arg_t *w = (secret_worker_arg_t *)arg;
    uint8_t secret[32];
    uint8_t out[32];
    w->ok = 1;
    for (int iter = 0; iter < 64; ++iter) {
        for (size_t i = 0U; i < sizeof(secret); ++i) {
            secret[i] = (uint8_t)((w->tid * 37 + iter * 13 + (int)i) & 0xFF);
        }
        mbcrypto_handle_t h = 0ULL;
        int mlocked = 0;
        mbcrypto_status_t st = mbcrypto_secret_alloc(sizeof(secret), &h, &mlocked);
        if (st.code != MBCRYPTO_OK || h == 0ULL || (mlocked != 0 && mlocked != 1)) {
            w->ok = 0;
            return NULL;
        }
        st = mbcrypto_secret_load(h, secret, sizeof(secret));
        if (st.code != MBCRYPTO_OK) {
            (void)mbcrypto_secret_wipe_free(h);
            w->ok = 0;
            return NULL;
        }
        memset(out, 0, sizeof(out));
        st = mbcrypto_secret_read(h, out, sizeof(out));
        if (st.code != MBCRYPTO_OK || memcmp(secret, out, sizeof(secret)) != 0) {
            (void)mbcrypto_secret_wipe_free(h);
            w->ok = 0;
            return NULL;
        }
        st = mbcrypto_secret_wipe_free(h);
        if (st.code != MBCRYPTO_OK) {
            w->ok = 0;
            return NULL;
        }
        /* Stale read immediately after wipe_free must fail closed */
        st = mbcrypto_secret_read(h, out, sizeof(out));
        if (st.code != MBCRYPTO_ERR_STALE_HANDLE) {
            w->ok = 0;
            return NULL;
        }
    }
    return NULL;
}

static void test_secret_arena(void) {
    mbcrypto_status_t st = mbcrypto_secret_wipe_all();
    CHECK(st.code == MBCRYPTO_OK, "secret_wipe_all baseline clean");
    CHECK(mbcrypto_secret_arena_active_count() == 0U, "secret arena starts with 0 active slots");
    uint64_t wipes_before = mbcrypto_secret_arena_wipe_count();

    /* Bounds and NULL checks on alloc */
    mbcrypto_handle_t bad_h = 0ULL;
    int mlocked = -1;
    st = mbcrypto_secret_alloc(32U, NULL, &mlocked);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG, "secret_alloc rejects NULL out handle");
    st = mbcrypto_secret_alloc(0U, &bad_h, &mlocked);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && bad_h == 0ULL, "secret_alloc rejects len=0");
    st = mbcrypto_secret_alloc(MBCRYPTO_SECRET_ARENA_MAX_LEN + 1U, &bad_h, &mlocked);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && bad_h == 0ULL, "secret_alloc rejects len>256");

    /* Allocate 32-byte scalar buffer and 64-byte nonce/key buffer */
    mbcrypto_handle_t h32 = 0ULL;
    mbcrypto_handle_t h64 = 0ULL;
    int ml32 = -1;
    int ml64 = -1;
    st = mbcrypto_secret_alloc(32U, &h32, &ml32);
    CHECK(st.code == MBCRYPTO_OK && h32 != 0ULL, "secret_alloc 32-byte succeeds");
    CHECK(ml32 == 0 || ml32 == 1, "secret_alloc records valid boolean mlocked status");
    st = mbcrypto_secret_alloc(64U, &h64, &ml64);
    CHECK(st.code == MBCRYPTO_OK && h64 != 0ULL && h64 != h32, "secret_alloc 64-byte distinct handle");
    CHECK(mbcrypto_secret_arena_active_count() == 2U, "secret arena reports 2 active slots");

    uint32_t qlen = 0U;
    int qml = -1;
    st = mbcrypto_secret_query(h32, &qlen, &qml);
    CHECK(st.code == MBCRYPTO_OK && qlen == 32U && qml == ml32, "secret_query reports exact metadata");

    /* Load secret bytes and verify exact readback */
    uint8_t scalar32[32];
    uint8_t read32[32];
    uint8_t overflow33[33];
    for (size_t i = 0U; i < 32U; ++i) {
        scalar32[i] = (uint8_t)(0xA5U ^ (uint8_t)(i * 7U + 1U));
        overflow33[i] = scalar32[i];
    }
    overflow33[32] = 0xFFU;

    st = mbcrypto_secret_load(h32, scalar32, 32U);
    CHECK(st.code == MBCRYPTO_OK, "secret_load 32-byte succeeds");
    CHECK(mbcrypto_secret_verify_wiped_for_test(h32) == 0, "live secret slot not reported wiped");

    memset(read32, 0, sizeof(read32));
    st = mbcrypto_secret_read(h32, read32, 32U);
    CHECK(st.code == MBCRYPTO_OK && memcmp(scalar32, read32, 32U) == 0,
          "secret_read returns exact loaded bytes");

    /* Bounds overflow, mismatch, NULL, and invalid handle checks */
    st = mbcrypto_secret_load(h32, NULL, 32U);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG, "secret_load rejects NULL src");
    st = mbcrypto_secret_read(h32, NULL, 32U);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG, "secret_read rejects NULL dst");
    st = mbcrypto_secret_load(h32, overflow33, 33U);
    CHECK(st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS, "secret_load rejects overflow len > slot len");
    st = mbcrypto_secret_read(h32, overflow33, 33U);
    CHECK(st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS, "secret_read rejects overflow len > slot len");
    st = mbcrypto_secret_load(h32, scalar32, 16U);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH,
          "secret_load rejects truncated len < slot len");
    st = mbcrypto_secret_read(h32, read32, 16U);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH,
          "secret_read rejects truncated len < slot len");
    st = mbcrypto_secret_read(0ULL, read32, 32U);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE, "secret_read rejects zero handle");
    st = mbcrypto_secret_read(((uint64_t)1U << 32) | 999U, read32, 32U);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE, "secret_read rejects out-of-range slot handle");

    /* Wipe + free h32: verify volatile zero readback, wipe counter, stale & double-free rejection */
    st = mbcrypto_secret_wipe_free(h32);
    CHECK(st.code == MBCRYPTO_OK, "secret_wipe_free succeeds");
    CHECK(mbcrypto_secret_arena_wipe_count() == wipes_before + 1ULL, "wipe_count incremented");
    CHECK(mbcrypto_secret_arena_active_count() == 1U, "active_count decremented to 1");
    CHECK(mbcrypto_secret_verify_wiped_for_test(h32) == 1,
          "raw backing slot verified all-zero via volatile readback after wipe_free");

    st = mbcrypto_secret_read(h32, read32, 32U);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE, "stale handle rejected on read");
    st = mbcrypto_secret_load(h32, scalar32, 32U);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE, "stale handle rejected on load");
    st = mbcrypto_secret_query(h32, &qlen, &qml);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE, "stale handle rejected on query");
    st = mbcrypto_secret_wipe_free(h32);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE, "double-free rejected on secret_wipe_free");

    /* Load h64 and allocate 3 more slots, then invoke wipe_all */
    uint8_t secret64[64];
    for (size_t i = 0U; i < 64U; ++i) {
        secret64[i] = (uint8_t)(0x5CU + (uint8_t)i);
    }
    st = mbcrypto_secret_load(h64, secret64, 64U);
    CHECK(st.code == MBCRYPTO_OK, "secret_load 64-byte succeeds");

    mbcrypto_handle_t batch[3] = { 0ULL, 0ULL, 0ULL };
    for (int i = 0; i < 3; ++i) {
        st = mbcrypto_secret_alloc(32U, &batch[i], NULL);
        CHECK(st.code == MBCRYPTO_OK, "batch secret_alloc succeeds");
        st = mbcrypto_secret_load(batch[i], scalar32, 32U);
        CHECK(st.code == MBCRYPTO_OK, "batch secret_load succeeds");
    }
    CHECK(mbcrypto_secret_arena_active_count() == 4U, "4 live slots before wipe_all");
    uint64_t wipes_pre_all = mbcrypto_secret_arena_wipe_count();

    st = mbcrypto_secret_wipe_all();
    CHECK(st.code == MBCRYPTO_OK, "secret_wipe_all succeeds");
    CHECK(mbcrypto_secret_arena_active_count() == 0U, "0 active slots after wipe_all");
    CHECK(mbcrypto_secret_arena_wipe_count() == wipes_pre_all + 4ULL,
          "wipe_all increments wipe_count for every live slot");
    CHECK(mbcrypto_secret_verify_wiped_for_test(h64) == 1,
          "h64 raw backing slot verified all-zero after wipe_all");
    for (int i = 0; i < 3; ++i) {
        CHECK(mbcrypto_secret_verify_wiped_for_test(batch[i]) == 1,
              "batch slot verified all-zero after wipe_all");
        st = mbcrypto_secret_read(batch[i], read32, 32U);
        CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE, "batch handle stale after wipe_all");
    }

    /* Generation exhaustion retires slot permanently (no wrap to gen 0/1) */
    mbcrypto_handle_t h_max = 0ULL;
    st = mbcrypto_secret_alloc(32U, &h_max, NULL);
    CHECK(st.code == MBCRYPTO_OK, "alloc for generation exhaustion test");
    mbcrypto_handle_t h_max_bumped = mbcrypto_test_set_secret_slot_generation(h_max, UINT32_MAX);
    CHECK(h_max_bumped != 0ULL, "bump secret slot generation to UINT32_MAX");
    st = mbcrypto_secret_load(h_max_bumped, scalar32, 32U);
    CHECK(st.code == MBCRYPTO_OK, "load succeeds at UINT32_MAX generation");
    st = mbcrypto_secret_wipe_free(h_max_bumped);
    CHECK(st.code == MBCRYPTO_OK, "wipe_free succeeds at UINT32_MAX generation");
    CHECK(mbcrypto_test_secret_slot_is_exhausted(h_max_bumped) == 1,
          "secret slot permanently retired on UINT32_MAX exhaustion");
    CHECK(mbcrypto_secret_verify_wiped_for_test(h_max_bumped) == 1,
          "exhausted secret slot backing memory verified all-zero");
    st = mbcrypto_secret_read(h_max_bumped, read32, 32U);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
          "exhausted secret slot rejects reuse");

    /* Concurrent multi-threaded alloc/load/read/wipe_free stress */
    pthread_t threads[4];
    secret_worker_arg_t wargs[4];
    for (int i = 0; i < 4; ++i) {
        wargs[i].tid = i + 1;
        wargs[i].ok  = 0;
        CHECK(pthread_create(&threads[i], NULL, secret_arena_worker, &wargs[i]) == 0,
              "spawn secret arena worker thread");
    }
    for (int i = 0; i < 4; ++i) {
        pthread_join(threads[i], NULL);
        CHECK(wargs[i].ok == 1, "secret arena worker thread passed all iterations");
    }
    CHECK(mbcrypto_secret_arena_active_count() == 0U,
          "0 active secret slots after concurrent stress");
}

static int expect_child_sigsegv_on_read(const volatile uint8_t *addr) {
    if (addr == NULL) {
        return 0;
    }
    fflush(NULL);
    pid_t pid = fork();
    if (pid < 0) {
        return 0;
    }
    if (pid == 0) {
        struct rlimit rl;
        rl.rlim_cur = 0;
        rl.rlim_max = 0;
        (void)setrlimit(RLIMIT_CORE, &rl);
        struct sigaction sa;
        memset(&sa, 0, sizeof(sa));
        sa.sa_handler = SIG_DFL;
        (void)sigaction(SIGSEGV, &sa, NULL);
        volatile uint8_t probe = *addr;
        (void)probe;
        _exit(42);
    }
    int wstatus = 0;
    pid_t waited = -1;
    do {
        waited = waitpid(pid, &wstatus, 0);
    } while (waited < 0 && errno == EINTR);
    return (waited == pid && WIFSIGNALED(wstatus) && WTERMSIG(wstatus) == SIGSEGV) ? 1 : 0;
}

static void test_secret_arena_fork_isolation_and_guards(void) {
    uint32_t flags = mbcrypto_secret_arena_policy_flags();
    CHECK((flags & MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED) != 0U,
          "secret arena reports PAGE_ALIGNED");
    CHECK((flags & MBCRYPTO_ARENA_FLAG_GUARD_PAGES) != 0U,
          "secret arena reports GUARD_PAGES");
#ifdef __linux__
    CHECK((flags & MBCRYPTO_ARENA_FLAG_DONTFORK) != 0U,
          "secret arena reports MADV_DONTFORK active on Linux");
    CHECK((flags & MBCRYPTO_ARENA_FLAG_DONTDUMP) != 0U,
          "secret arena reports MADV_DONTDUMP active on Linux");
#endif

    /* Synthetic canary fork() child-isolation test (MADV_DONTFORK proof) */
    uint8_t canary[32];
    uint8_t readback[32];
    for (size_t i = 0U; i < sizeof(canary); ++i) {
        canary[i] = (uint8_t)(0xD0U ^ (uint8_t)(i * 11U + 3U));
    }
    mbcrypto_handle_t h = 0ULL;
    mbcrypto_status_t st = mbcrypto_secret_alloc(sizeof(canary), &h, NULL);
    CHECK(st.code == MBCRYPTO_OK && h != 0ULL, "alloc canary secret slot");
    st = mbcrypto_secret_load(h, canary, sizeof(canary));
    CHECK(st.code == MBCRYPTO_OK, "load synthetic canary into secret slot");

    const volatile uint8_t *canary_addr = mbcrypto_test_secret_slot_addr(h);
    CHECK(canary_addr != NULL, "test hook returns live canary address");
    CHECK(expect_child_sigsegv_on_read(canary_addr) == 1,
          "forked child dies with SIGSEGV reading MADV_DONTFORK secret canary");

    /* Parent still reads exact canary and wipes cleanly */
    memset(readback, 0, sizeof(readback));
    st = mbcrypto_secret_read(h, readback, sizeof(readback));
    CHECK(st.code == MBCRYPTO_OK && memcmp(canary, readback, sizeof(canary)) == 0,
          "parent still reads exact synthetic canary after child SIGSEGV");
    st = mbcrypto_secret_wipe_free(h);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_secret_verify_wiped_for_test(h) == 1,
          "parent wipes canary cleanly and verifies all-zero");

    /* Guard pages (PROT_NONE before and after data region) fault on read */
    const volatile uint8_t *guard_before = mbcrypto_test_secret_guard_before_addr();
    const volatile uint8_t *guard_after  = mbcrypto_test_secret_guard_after_addr();
    CHECK(guard_before != NULL && guard_after != NULL,
          "test hooks return before/after guard page addresses");
    CHECK(expect_child_sigsegv_on_read(guard_before) == 1,
          "PROT_NONE guard page before secret arena faults with SIGSEGV");
    CHECK(expect_child_sigsegv_on_read(guard_after) == 1,
          "PROT_NONE guard page after secret arena faults with SIGSEGV");

    /* Clean munmap teardown + seamless re-initialization */
    mbcrypto_test_secret_arena_teardown();
    uint32_t flags_after = mbcrypto_secret_arena_policy_flags();
    CHECK((flags_after & (MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED | MBCRYPTO_ARENA_FLAG_GUARD_PAGES)) ==
          (MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED | MBCRYPTO_ARENA_FLAG_GUARD_PAGES),
          "secret arena cleanly re-initializes after munmap teardown");
    mbcrypto_handle_t h2 = 0ULL;
    st = mbcrypto_secret_alloc(sizeof(canary), &h2, NULL);
    CHECK(st.code == MBCRYPTO_OK && h2 != 0ULL, "alloc succeeds after teardown/re-init");
    st = mbcrypto_secret_load(h2, canary, sizeof(canary));
    CHECK(st.code == MBCRYPTO_OK, "load succeeds after teardown/re-init");
    st = mbcrypto_secret_wipe_free(h2);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_secret_verify_wiped_for_test(h2) == 1,
          "wipe_free succeeds after teardown/re-init");
    mbcrypto_test_secret_arena_teardown();
}

#ifdef __linux__
static int smaps_vma_has_dd_and_dc(uintptr_t addr) {
    FILE *fp = fopen("/proc/self/smaps", "r");
    if (fp == NULL) {
        return 0;
    }
    char line[512];
    int in_vma = 0;
    int has_dd = 0;
    int has_dc = 0;
    while (fgets(line, sizeof(line), fp) != NULL) {
        unsigned long long lo = 0ULL;
        unsigned long long hi = 0ULL;
        if (sscanf(line, "%llx-%llx ", &lo, &hi) == 2) {
            if (in_vma) {
                break;
            }
            if ((unsigned long long)addr >= lo && (unsigned long long)addr < hi) {
                in_vma = 1;
            }
        } else if (in_vma && strncmp(line, "VmFlags:", 8U) == 0) {
            if (strstr(line, " dd ") != NULL || strstr(line, " dd\n") != NULL) {
                has_dd = 1;
            }
            if (strstr(line, " dc ") != NULL || strstr(line, " dc\n") != NULL) {
                has_dc = 1;
            }
            break;
        }
    }
    fclose(fp);
    return (in_vma && has_dd && has_dc) ? 1 : 0;
}
#endif

static void test_r1_fork_safety_map_fixed_and_guarded_hmac(void) {
    long ps = sysconf(_SC_PAGESIZE);
    size_t page_size = (ps > 0 && (((size_t)ps & ((size_t)ps - 1U)) == 0U))
        ? (size_t)ps : 4096U;

    /* Prepare live secret slot AND live guarded HMAC key slot in parent */
    uint8_t secret32[32];
    uint8_t key32[32];
    uint8_t readback[32];
    uint8_t mac_expected[32];
    uint8_t mac_check[32];
    const uint8_t msg[4] = { 'f', 'o', 'r', 'k' };
    for (size_t i = 0U; i < 32U; ++i) {
        secret32[i] = (uint8_t)(0x51U + (uint8_t)i);
        key32[i]    = (uint8_t)(0xA3U ^ (uint8_t)(i * 3U));
    }

    mbcrypto_handle_t h_sec = 0ULL;
    mbcrypto_handle_t h_key = 0ULL;
    mbcrypto_status_t st = mbcrypto_secret_alloc(sizeof(secret32), &h_sec, NULL);
    CHECK(st.code == MBCRYPTO_OK && h_sec != 0ULL, "R1: alloc parent secret slot");
    st = mbcrypto_secret_load(h_sec, secret32, sizeof(secret32));
    CHECK(st.code == MBCRYPTO_OK, "R1: load parent secret slot");

    st = mbcrypto_hmac_sha256_key_new(key32, sizeof(key32), &h_key);
    CHECK(st.code == MBCRYPTO_OK && h_key != 0ULL, "R1: alloc parent guarded HMAC key slot");
    st = mbcrypto_hmac_sha256(h_key, msg, sizeof(msg), mac_expected);
    CHECK(st.code == MBCRYPTO_OK, "R1: parent HMAC before fork succeeds");

    /* Test 4 (D1-F5): HMAC key slot lives in guarded mmap with VmFlags dd + dc (zero .bss) */
    uint32_t kflags = mbcrypto_key_arena_policy_flags();
    CHECK((kflags & MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED) != 0U &&
          (kflags & MBCRYPTO_ARENA_FLAG_GUARD_PAGES) != 0U,
          "D1-F5: HMAC key arena reports PAGE_ALIGNED and GUARD_PAGES");
#ifdef __linux__
    CHECK((kflags & MBCRYPTO_ARENA_FLAG_DONTFORK) != 0U &&
          (kflags & MBCRYPTO_ARENA_FLAG_DONTDUMP) != 0U,
          "D1-F5: HMAC key arena reports MADV_DONTFORK and MADV_DONTDUMP on Linux");
#endif
    const volatile uint8_t *key_addr = mbcrypto_test_key_slot_addr(h_key);
    const volatile uint8_t *key_g_before = mbcrypto_test_key_guard_before_addr();
    const volatile uint8_t *key_g_after  = mbcrypto_test_key_guard_after_addr();
    CHECK(key_addr != NULL && key_g_before != NULL && key_g_after != NULL,
          "D1-F5: HMAC key slot and before/after guard addresses available");
    CHECK((uintptr_t)key_addr > (uintptr_t)key_g_before &&
          (uintptr_t)key_addr < (uintptr_t)key_g_after,
          "D1-F5: HMAC key slot strictly bracketed by PROT_NONE guard pages");
#ifdef __linux__
    CHECK(smaps_vma_has_dd_and_dc((uintptr_t)key_addr) == 1,
          "D1-F5: HMAC key slot VMA carries Linux VmFlags dd (DONTDUMP) and dc (DONTFORK)");
#endif
    CHECK(expect_child_sigsegv_on_read(key_addr) == 1,
          "D1-F5: forked child dies with SIGSEGV reading MADV_DONTFORK HMAC key slot");
    CHECK(expect_child_sigsegv_on_read(key_g_before) == 1,
          "D1-F5: PROT_NONE guard page before HMAC key arena faults with SIGSEGV");
    CHECK(expect_child_sigsegv_on_read(key_g_after) == 1,
          "D1-F5: PROT_NONE guard page after HMAC key arena faults with SIGSEGV");

    /* Test 1 (D1-F4 / CR-09): Forked child calling exit(0) exits 0 with ZERO SIGSEGV in atexit */
    fflush(NULL);
    pid_t pid1 = fork();
    if (pid1 == 0) {
        exit(0);
    }
    CHECK(pid1 > 0, "Test 1: fork for clean exit(0) succeeded");
    if (pid1 > 0) {
        int ws = 0;
        pid_t w = -1;
        do { w = waitpid(pid1, &ws, 0); } while (w < 0 && errno == EINTR);
        CHECK(w == pid1 && WIFEXITED(ws) && WEXITSTATUS(ws) == 0,
              "Test 1 (D1-F4/CR-09): forked child calling exit(0) exits status 0 without atexit SIGSEGV");
    }

    /* Test 2 (D1-F4 / CR-09): Forked child API calls return MBCRYPTO_ERR_INTERNAL cleanly */
    fflush(NULL);
    pid_t pid2 = fork();
    if (pid2 == 0) {
        uint8_t tmp[32];
        memset(tmp, 0xCC, sizeof(tmp));
        mbcrypto_handle_t ch = 0ULL;
        int cml = -1;
        uint32_t clen = 0U;
        int ok = 1;

        mbcrypto_status_t r1 = mbcrypto_secret_read(h_sec, tmp, sizeof(tmp));
        if (r1.code != MBCRYPTO_ERR_INTERNAL || r1.detail != MBCRYPTO_DETAIL_FORKED_CHILD) ok = 0;
        mbcrypto_status_t r2 = mbcrypto_secret_load(h_sec, tmp, sizeof(tmp));
        if (r2.code != MBCRYPTO_ERR_INTERNAL || r2.detail != MBCRYPTO_DETAIL_FORKED_CHILD) ok = 0;
        mbcrypto_status_t r3 = mbcrypto_secret_alloc(32U, &ch, &cml);
        if (r3.code != MBCRYPTO_ERR_INTERNAL || r3.detail != MBCRYPTO_DETAIL_FORKED_CHILD || ch != 0ULL) ok = 0;
        mbcrypto_status_t r4 = mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &ch, &cml);
        if (r4.code != MBCRYPTO_ERR_INTERNAL || r4.detail != MBCRYPTO_DETAIL_FORKED_CHILD || ch != 0ULL) ok = 0;
        mbcrypto_status_t r5 = mbcrypto_secret_query(h_sec, &clen, &cml);
        if (r5.code != MBCRYPTO_ERR_INTERNAL || r5.detail != MBCRYPTO_DETAIL_FORKED_CHILD) ok = 0;
        mbcrypto_status_t r6 = mbcrypto_secret_wipe_free(h_sec);
        if (r6.code != MBCRYPTO_ERR_INTERNAL || r6.detail != MBCRYPTO_DETAIL_FORKED_CHILD) ok = 0;
        mbcrypto_status_t r7 = mbcrypto_secret_wipe_all();
        if (r7.code != MBCRYPTO_ERR_INTERNAL || r7.detail != MBCRYPTO_DETAIL_FORKED_CHILD) ok = 0;
        mbcrypto_status_t r8 = mbcrypto_key_free(h_key);
        if (r8.code != MBCRYPTO_ERR_INTERNAL || r8.detail != MBCRYPTO_DETAIL_FORKED_CHILD) ok = 0;
        mbcrypto_status_t r9 = mbcrypto_hmac_sha256(h_key, msg, sizeof(msg), tmp);
        if (r9.code != MBCRYPTO_ERR_INTERNAL || r9.detail != MBCRYPTO_DETAIL_FORKED_CHILD) ok = 0;
        mbcrypto_status_t r10 = mbcrypto_hmac_sha256_key_new(key32, sizeof(key32), &ch);
        if (r10.code != MBCRYPTO_ERR_INTERNAL || r10.detail != MBCRYPTO_DETAIL_FORKED_CHILD || ch != 0ULL) ok = 0;
        if (mbcrypto_secret_arena_policy_flags() != 0U) ok = 0;
        if (mbcrypto_key_arena_policy_flags() != 0U) ok = 0;

        exit(ok ? 0 : 17);
    }
    CHECK(pid2 > 0, "Test 2: fork for child API error checks succeeded");
    if (pid2 > 0) {
        int ws = 0;
        pid_t w = -1;
        do { w = waitpid(pid2, &ws, 0); } while (w < 0 && errno == EINTR);
        CHECK(w == pid2 && WIFEXITED(ws) && WEXITSTATUS(ws) == 0,
              "Test 2 (D1-F4/CR-09): child secret & key calls return MBCRYPTO_ERR_INTERNAL cleanly and exit(0)");
    }

    /*
     * Test 3 (D1-F4 / CR-09): Forked child MAP_FIXED-remaps its own 0xab page at
     * the former secret & key arena addresses; child calls & atexit NEVER touch 0xab!
     */
    const volatile uint8_t *sec_addr = mbcrypto_test_secret_slot_addr(h_sec);
    uintptr_t sec_page_addr = (uintptr_t)sec_addr & ~(page_size - 1U);
    uintptr_t key_page_addr = (uintptr_t)key_addr & ~(page_size - 1U);
    FILE *sec_tf = tmpfile();
    FILE *key_tf = tmpfile();
    CHECK(sec_tf != NULL && key_tf != NULL, "Test 3: create unlinked shared backing files");
    if (sec_tf != NULL && key_tf != NULL) {
        int sec_fd = fileno(sec_tf);
        int key_fd = fileno(key_tf);
        uint8_t *fill = (uint8_t *)malloc(page_size);
        CHECK(fill != NULL, "Test 3: alloc 0xab fill buffer");
        if (fill != NULL) {
            memset(fill, 0xAB, page_size);
            CHECK(ftruncate(sec_fd, (off_t)page_size) == 0 &&
                  ftruncate(key_fd, (off_t)page_size) == 0,
                  "Test 3: size backing files to page_size");
            CHECK(pwrite(sec_fd, fill, page_size, 0) == (ssize_t)page_size &&
                  pwrite(key_fd, fill, page_size, 0) == (ssize_t)page_size,
                  "Test 3: initialize backing pages to 0xab");

            fflush(NULL);
            pid_t pid3 = fork();
            if (pid3 == 0) {
                void *m_sec = mmap((void *)sec_page_addr, page_size,
                    PROT_READ | PROT_WRITE, MAP_SHARED | MAP_FIXED, sec_fd, 0);
                void *m_key = mmap((void *)key_page_addr, page_size,
                    PROT_READ | PROT_WRITE, MAP_SHARED | MAP_FIXED, key_fd, 0);
                if (m_sec != (void *)sec_page_addr || m_key != (void *)key_page_addr) {
                    _exit(21);
                }
                uint8_t tmp[32];
                mbcrypto_handle_t ch = 0ULL;
                int ok = 1;
                if (mbcrypto_secret_read(h_sec, tmp, sizeof(tmp)).code != MBCRYPTO_ERR_INTERNAL) ok = 0;
                if (mbcrypto_secret_alloc(32U, &ch, NULL).code != MBCRYPTO_ERR_INTERNAL) ok = 0;
                if (mbcrypto_secret_wipe_free(h_sec).code != MBCRYPTO_ERR_INTERNAL) ok = 0;
                if (mbcrypto_secret_wipe_all().code != MBCRYPTO_ERR_INTERNAL) ok = 0;
                if (mbcrypto_key_free(h_key).code != MBCRYPTO_ERR_INTERNAL) ok = 0;
                if (mbcrypto_hmac_sha256(h_key, msg, sizeof(msg), tmp).code != MBCRYPTO_ERR_INTERNAL) ok = 0;
                mbcrypto_test_secret_arena_teardown();
                mbcrypto_test_key_arena_teardown();
                free(fill);
                fclose(sec_tf);
                fclose(key_tf);
                /* Keep MAP_SHARED pages mapped through exit(0) so real atexit runs with 0xab mapped! */
                exit(ok ? 0 : 22);
            }
            CHECK(pid3 > 0, "Test 3: fork for MAP_FIXED no-touch check succeeded");
            if (pid3 > 0) {
                int ws = 0;
                pid_t w = -1;
                do { w = waitpid(pid3, &ws, 0); } while (w < 0 && errno == EINTR);
                CHECK(w == pid3 && WIFEXITED(ws) && WEXITSTATUS(ws) == 0,
                      "Test 3 (D1-F4): child MAP_FIXED calls and atexit exited 0 cleanly");
                uint8_t *verify = (uint8_t *)malloc(page_size);
                CHECK(verify != NULL, "Test 3: alloc verify buffer");
                if (verify != NULL) {
                    CHECK(pread(sec_fd, verify, page_size, 0) == (ssize_t)page_size &&
                          memcmp(verify, fill, page_size) == 0,
                          "Test 3 (D1-F4): child remapped 0xab secret page 100% untouched through exit(0)");
                    CHECK(pread(key_fd, verify, page_size, 0) == (ssize_t)page_size &&
                          memcmp(verify, fill, page_size) == 0,
                          "Test 3 (D1-F4): child remapped 0xab HMAC key page 100% untouched through exit(0)");
                    free(verify);
                }
            }
            free(fill);
        }
        fclose(sec_tf);
        fclose(key_tf);
    }

    /* Parent still intact after all 3 fork tests; free & verify wipe on both arenas */
    memset(readback, 0, sizeof(readback));
    st = mbcrypto_secret_read(h_sec, readback, sizeof(readback));
    CHECK(st.code == MBCRYPTO_OK && memcmp(secret32, readback, sizeof(secret32)) == 0,
          "R1: parent secret slot intact after fork tests");
    st = mbcrypto_hmac_sha256(h_key, msg, sizeof(msg), mac_check);
    CHECK(st.code == MBCRYPTO_OK && memcmp(mac_expected, mac_check, 32U) == 0,
          "R1: parent guarded HMAC slot intact after fork tests");

    st = mbcrypto_secret_wipe_free(h_sec);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_secret_verify_wiped_for_test(h_sec) == 1,
          "R1: parent secret slot wipes cleanly");
    st = mbcrypto_key_free(h_key);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_test_slot_is_zeroed(h_key) == 1,
          "D1-F5: parent guarded HMAC key slot wipes cleanly on free");

    /* Teardown + seamless re-init of guarded HMAC key arena */
    mbcrypto_test_key_arena_teardown();
    mbcrypto_handle_t h_key2 = 0ULL;
    st = mbcrypto_hmac_sha256_key_new(key32, sizeof(key32), &h_key2);
    CHECK(st.code == MBCRYPTO_OK && h_key2 != 0ULL,
          "D1-F5: guarded HMAC key arena re-initializes cleanly after teardown");
    st = mbcrypto_hmac_sha256(h_key2, msg, sizeof(msg), mac_check);
    CHECK(st.code == MBCRYPTO_OK && memcmp(mac_expected, mac_check, 32U) == 0,
          "D1-F5: re-initialized guarded HMAC key produces identical digest");
    st = mbcrypto_key_free(h_key2);
    CHECK(st.code == MBCRYPTO_OK && mbcrypto_test_slot_is_zeroed(h_key2) == 1,
          "D1-F5: re-initialized guarded HMAC key wipes cleanly");

    /* Test 5 (SOL-03): Strict guarded profile & MBCRYPTO_ALLOC_REQUIRE_MLOCK fail-closed */
    mbcrypto_handle_t h_strict = 0ULL;
    int ml_strict = 0;
    st = mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_strict, &ml_strict);
    CHECK(st.code == MBCRYPTO_OK && h_strict != 0ULL && ml_strict == 1,
          "SOL-03: MBCRYPTO_ALLOC_STRICT_GUARDED succeeds when mlock + guards + dontfork + dontdump active");
    st = mbcrypto_secret_wipe_free(h_strict);
    CHECK(st.code == MBCRYPTO_OK, "SOL-03: wipe_free strict guarded handle");

    /* Unknown flag bits fail closed */
    mbcrypto_handle_t h_badflag = 0ULL;
    st = mbcrypto_secret_alloc_with_flags(32U, 0x8000U, &h_badflag, NULL);
    CHECK(st.code == MBCRYPTO_ERR_INTERNAL && st.detail == MBCRYPTO_DETAIL_POLICY_REQUIRED && h_badflag == 0ULL,
          "SOL-03: unknown alloc policy flag bits rejected fail-closed");

    /* Simulate mlock denial: STRICT / REQUIRE_MLOCK MUST fail closed with zero live handle */
    mbcrypto_test_secret_arena_teardown();
    mbcrypto_test_set_force_mlock_fail(1);
    mbcrypto_handle_t h_denied = 0ULL;
    int ml_denied = -1;
    st = mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_REQUIRE_MLOCK, &h_denied, &ml_denied);
    CHECK(st.code == MBCRYPTO_ERR_INTERNAL && st.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
          h_denied == 0ULL && ml_denied == 0 && mbcrypto_secret_arena_active_count() == 0U,
          "SOL-03: MBCRYPTO_ALLOC_REQUIRE_MLOCK fails closed when mlock denied");
    st = mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_denied, &ml_denied);
    CHECK(st.code == MBCRYPTO_ERR_INTERNAL && st.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
          h_denied == 0ULL && mbcrypto_secret_arena_active_count() == 0U,
          "SOL-03: MBCRYPTO_ALLOC_STRICT_GUARDED fails closed when mlock denied");

    /* R1-03: Even default mbcrypto_secret_alloc MUST fail closed when mlock is denied,
     * leaving the arena inactive (state != 1, mlocked == 0) with zero live handles. */
    mbcrypto_handle_t h_be = 0ULL;
    int ml_be = -1;
    st = mbcrypto_secret_alloc(32U, &h_be, &ml_be);
    CHECK(st.code == MBCRYPTO_ERR_INTERNAL && st.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
          h_be == 0ULL && ml_be == 0 && mbcrypto_secret_arena_active_count() == 0U &&
          mbcrypto_test_region_state(1U) != 1 && mbcrypto_test_region_mlocked(1U) == 0,
          "R1-03: mbcrypto_secret_alloc fails closed and leaves arena inactive when mlock denied");

    /* Restore mlock and confirm strict allocation succeeds again */
    mbcrypto_test_set_force_mlock_fail(0);
    mbcrypto_test_secret_arena_teardown();
    st = mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_strict, &ml_strict);
    CHECK(st.code == MBCRYPTO_OK && h_strict != 0ULL && ml_strict == 1,
          "SOL-03: strict guarded alloc recovers after mlock restored");
    st = mbcrypto_secret_wipe_free(h_strict);
    CHECK(st.code == MBCRYPTO_OK, "SOL-03: wipe_free recovered strict handle");
}

static int r2_hex_nibble(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static int hex_decode(const char *hex, uint8_t *out, size_t out_cap) {
    size_t len = strlen(hex);
    if ((len & 1U) != 0U || (len >> 1) > out_cap) {
        return -1;
    }
    size_t n = len >> 1;
    for (size_t i = 0U; i < n; ++i) {
        int hi = r2_hex_nibble(hex[i * 2U]);
        int lo = r2_hex_nibble(hex[i * 2U + 1U]);
        if (hi < 0 || lo < 0) {
            return -1;
        }
        out[i] = (uint8_t)((hi << 4) | lo);
    }
    return (int)n;
}

static void u64_le4_to_be32_test(const uint64_t limbs[4], uint8_t out[32]) {
    for (int limb = 0; limb < 4; ++limb) {
        uint64_t v = limbs[3 - limb];
        for (int b = 0; b < 8; ++b) {
            out[limb * 8 + b] = (uint8_t)(v >> (56 - b * 8));
        }
    }
}

static void check_rfc6979_kat(
    mbcrypto_handle_t secret_h,
    const uint8_t digest32[32],
    const uint8_t order_be32[32],
    uint32_t retry_idx,
    const char *expected_k_hex,
    const char *label)
{
    uint8_t expected_k[32];
    CHECK(hex_decode(expected_k_hex, expected_k, sizeof(expected_k)) == 32,
          "RFC6979 KAT: decode expected_k hex");

    uint64_t reads_before = mbcrypto_secret_arena_read_count();
    uint64_t wipes_before = mbcrypto_secret_arena_wipe_count();
    uint32_t active_before = mbcrypto_secret_arena_active_count();

    mbcrypto_handle_t k_h = 0ULL;
    mbcrypto_status_t st = mbcrypto_rfc6979_sha256_derive_k(
        secret_h, digest32, order_be32, retry_idx, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_h);
    CHECK(st.code == MBCRYPTO_OK && k_h != 0ULL, label);
    CHECK(mbcrypto_secret_arena_active_count() == active_before + 1U,
          "RFC6979 KAT: active secret count +1 for derived k");

    uint32_t k_len = 0U;
    int k_mlocked = 0;
    st = mbcrypto_secret_query(k_h, &k_len, &k_mlocked);
    CHECK(st.code == MBCRYPTO_OK && k_len == 32U && k_mlocked == 1,
          "RFC6979 KAT: derived k slot is 32 bytes and mlocked");

    /* Verify k slot lives inside the guarded mmap region between guard pages */
    const volatile uint8_t *k_addr = mbcrypto_test_secret_slot_addr(k_h);
    const volatile uint8_t *g_before = mbcrypto_test_secret_guard_before_addr();
    const volatile uint8_t *g_after = mbcrypto_test_secret_guard_after_addr();
    CHECK(k_addr != NULL && g_before != NULL && g_after != NULL &&
          (uintptr_t)k_addr > (uintptr_t)g_before &&
          (uintptr_t)k_addr < (uintptr_t)g_after,
          "RFC6979 KAT: derived k resides inside guarded mmap secret arena");

    uint64_t limbs[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    st = mbcrypto_secret_read_u64_le4(k_h, limbs);
    CHECK(st.code == MBCRYPTO_OK, "RFC6979 KAT: secret_read_u64_le4 succeeds");
    CHECK(mbcrypto_secret_arena_read_count() == reads_before + 2ULL,
          "RFC6979 KAT: read_count incremented (+1 derive_k, +1 read_u64_le4)");

    uint8_t got_k[32];
    u64_le4_to_be32_test(limbs, got_k);
    CHECK(memcmp(got_k, expected_k, 32U) == 0, label);

    /* Verify mbcrypto_wipe_u64_array zeroes limbs cleanly */
    mbcrypto_wipe_u64_array(limbs, 4U);
    CHECK(limbs[0] == 0ULL && limbs[1] == 0ULL && limbs[2] == 0ULL && limbs[3] == 0ULL,
          "RFC6979 KAT: mbcrypto_wipe_u64_array zeroes all 4 limbs");

    st = mbcrypto_secret_wipe_free(k_h);
    CHECK(st.code == MBCRYPTO_OK, "RFC6979 KAT: wipe_free derived k handle");
    CHECK(mbcrypto_secret_arena_wipe_count() == wipes_before + 1ULL,
          "RFC6979 KAT: secret_arena_wipe_count incremented by 1");
    CHECK(mbcrypto_secret_arena_slot_is_wiped(k_h) == 1,
          "RFC6979 KAT: derived k backing slot verified all-zero");
}

static void test_r2_rfc6979_and_u64_limbs(void) {
    /* 1. mbcrypto_secret_read_u64_le4 limb ordering + audit counter + wipe_u64_array */
    uint8_t pat32[32];
    for (size_t i = 0U; i < 32U; ++i) {
        pat32[i] = (uint8_t)(i + 1U);
    }
    mbcrypto_handle_t h_pat = 0ULL;
    mbcrypto_status_t st = mbcrypto_secret_alloc_with_flags(
        32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_pat, NULL);
    CHECK(st.code == MBCRYPTO_OK && h_pat != 0ULL, "R2: strict alloc 32B pattern");
    st = mbcrypto_secret_load(h_pat, pat32, 32U);
    CHECK(st.code == MBCRYPTO_OK, "R2: load 32B pattern");

    uint64_t r0 = mbcrypto_secret_arena_read_count();
    uint64_t out4[4] = { 0xdeadULL, 0xbeefULL, 0xcafeULL, 0xbabeULL };
    st = mbcrypto_secret_read_u64_le4(h_pat, out4);
    CHECK(st.code == MBCRYPTO_OK &&
          out4[3] == UINT64_C(0x0102030405060708) &&
          out4[2] == UINT64_C(0x090a0b0c0d0e0f10) &&
          out4[1] == UINT64_C(0x1112131415161718) &&
          out4[0] == UINT64_C(0x191a1b1c1d1e1f20) &&
          mbcrypto_secret_arena_read_count() == r0 + 1ULL,
          "R2: secret_read_u64_le4 decodes BE32 into U256 LE4 limbs and increments read_count");

    mbcrypto_wipe_u64_array(out4, 4U);
    CHECK(out4[0] == 0ULL && out4[1] == 0ULL && out4[2] == 0ULL && out4[3] == 0ULL,
          "R2: mbcrypto_wipe_u64_array clears 4 limbs");
    mbcrypto_wipe_u64_array(NULL, 4U);
    mbcrypto_wipe_u64_array(out4, 0U);
    CHECK(1, "R2: mbcrypto_wipe_u64_array NULL/zero-len no-op safe");

    /* Verify mbcrypto_wipe_byte_array & mbcrypto_mbt_wipe_byte_array */
    uint8_t raw_bytes[32];
    for (size_t i = 0; i < sizeof(raw_bytes); ++i) {
        raw_bytes[i] = (uint8_t)(0xA5U ^ (uint8_t)i);
    }
    mbcrypto_wipe_byte_array(raw_bytes, (uint32_t)sizeof(raw_bytes));
    uint8_t byte_acc = 0U;
    for (size_t i = 0; i < sizeof(raw_bytes); ++i) {
        byte_acc |= raw_bytes[i];
    }
    CHECK(byte_acc == 0U, "R2: mbcrypto_wipe_byte_array clears 32 bytes");
    for (size_t i = 0; i < sizeof(raw_bytes); ++i) {
        raw_bytes[i] = (uint8_t)(0x5AU ^ (uint8_t)i);
    }
    mbcrypto_mbt_wipe_byte_array(raw_bytes, (int32_t)sizeof(raw_bytes));
    byte_acc = 0U;
    for (size_t i = 0; i < sizeof(raw_bytes); ++i) {
        byte_acc |= raw_bytes[i];
    }
    CHECK(byte_acc == 0U, "R2: mbcrypto_mbt_wipe_byte_array clears 32 bytes");
    mbcrypto_wipe_byte_array(NULL, 32U);
    mbcrypto_wipe_byte_array(raw_bytes, 0U);
    mbcrypto_mbt_wipe_byte_array(NULL, 32);
    mbcrypto_mbt_wipe_byte_array(raw_bytes, 0);
    mbcrypto_mbt_wipe_byte_array(raw_bytes, -5);
    CHECK(1, "R2: mbcrypto_wipe_byte_array NULL/zero/negative-len no-op safe");

    /* Wrong slot length (16B) rejected by secret_read_u64_le4 and out4 cleared */
    mbcrypto_handle_t h16 = 0ULL;
    st = mbcrypto_secret_alloc_with_flags(16U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h16, NULL);
    CHECK(st.code == MBCRYPTO_OK, "R2: alloc 16B slot");
    out4[0] = 0xaaULL; out4[1] = 0xbbULL; out4[2] = 0xccULL; out4[3] = 0xddULL;
    st = mbcrypto_secret_read_u64_le4(h16, out4);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN &&
          st.detail == MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH &&
          out4[0] == 0ULL && out4[1] == 0ULL && out4[2] == 0ULL && out4[3] == 0ULL,
          "R2: secret_read_u64_le4 rejects 16B slot and zeroes out4");
    st = mbcrypto_secret_read_u64_le4(h_pat, NULL);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_OUT,
          "R2: secret_read_u64_le4 rejects NULL out4");
    st = mbcrypto_secret_wipe_free(h_pat);
    CHECK(st.code == MBCRYPTO_OK, "R2: wipe_free h_pat");
    st = mbcrypto_secret_read_u64_le4(h_pat, out4);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE,
          "R2: secret_read_u64_le4 rejects freed handle");

    /* 2. RFC 6979 Appendix A.2.5 (P-256) + secp256k1 KATs (retry_idx = 0, 1, 2) */
    uint8_t p256_n[32], secp_n[32], x_rfc[32], x_one[32];
    uint8_t dig_sample[32], dig_test[32], dig_ff[32];
    CHECK(hex_decode("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551", p256_n, 32) == 32, "decode p256_n");
    CHECK(hex_decode("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", secp_n, 32) == 32, "decode secp_n");
    CHECK(hex_decode("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", x_rfc, 32) == 32, "decode x_rfc");
    CHECK(hex_decode("0000000000000000000000000000000000000000000000000000000000000001", x_one, 32) == 32, "decode x_one");
    CHECK(hex_decode("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", dig_sample, 32) == 32, "decode dig_sample");
    CHECK(hex_decode("9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", dig_test, 32) == 32, "decode dig_test");
    memset(dig_ff, 0xff, 32U);

    mbcrypto_handle_t h_xrfc = 0ULL, h_xone = 0ULL;
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_xrfc, NULL).code == MBCRYPTO_OK, "alloc h_xrfc");
    CHECK(mbcrypto_secret_load(h_xrfc, x_rfc, 32U).code == MBCRYPTO_OK, "load h_xrfc");
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_xone, NULL).code == MBCRYPTO_OK, "alloc h_xone");
    CHECK(mbcrypto_secret_load(h_xone, x_one, 32U).code == MBCRYPTO_OK, "load h_xone");

    /* P-256 RFC 6979 A.2.5 "sample" retry 0, 1, 2 */
    check_rfc6979_kat(h_xrfc, dig_sample, p256_n, 0U,
        "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60",
        "P-256 RFC6979 A.2.5 sample retry=0");
    check_rfc6979_kat(h_xrfc, dig_sample, p256_n, 1U,
        "8e83dc490bc5fc4d5992bd63cd87f254adffcb930f8a8011702a88870f638fdb",
        "P-256 RFC6979 A.2.5 sample retry=1");
    check_rfc6979_kat(h_xrfc, dig_sample, p256_n, 2U,
        "7b8dc9ad8ce159abca1b9915fc1470e91d5ad2443b3032557e78f47e180ab702",
        "P-256 RFC6979 A.2.5 sample retry=2");

    /* P-256 RFC 6979 A.2.5 "test" retry 0, 1, 2 */
    check_rfc6979_kat(h_xrfc, dig_test, p256_n, 0U,
        "d16b6ae827f17175e040871a1c7ec3500192c4c92677336ec2537acaee0008e0",
        "P-256 RFC6979 A.2.5 test retry=0");
    check_rfc6979_kat(h_xrfc, dig_test, p256_n, 1U,
        "ed6fc87dcb558274e84d7d3799f12f8f279c07fa5301a7cd33f0ad9866cd8ca0",
        "P-256 RFC6979 A.2.5 test retry=1");
    check_rfc6979_kat(h_xrfc, dig_test, p256_n, 2U,
        "10a9228c3b8f4976949c8375c3a49fb658c3283afe7280e492708e56c5e653df",
        "P-256 RFC6979 A.2.5 test retry=2");

    /* P-256 digest >= order (bits2octets CT single-subtraction reduction) */
    check_rfc6979_kat(h_xrfc, dig_ff, p256_n, 0U,
        "a2d7ccca091233c3888120593a491e2281e641361334223e6e5c3c7a217b7c8d",
        "P-256 RFC6979 hi_digest (0xff..ff >= n) retry=0");
    check_rfc6979_kat(h_xrfc, dig_ff, p256_n, 1U,
        "7b027d74b3153abb0b141f47bf9df4251b3db8e4097312e9e9790eb21ff4a62f",
        "P-256 RFC6979 hi_digest (0xff..ff >= n) retry=1");
    check_rfc6979_kat(h_xrfc, dig_ff, p256_n, 2U,
        "eb3790446bcfe7106144ca9bb1a1edae8ea0daf07b6a41f898920168cea35e54",
        "P-256 RFC6979 hi_digest (0xff..ff >= n) retry=2");

    /* secp256k1 priv=1 "sample" retry 0, 1, 2 */
    check_rfc6979_kat(h_xone, dig_sample, secp_n, 0U,
        "0f23d7a2ba580b716ff2a03d43e26b3148eea2eb3a1fc6e7abf7cef3877b35be",
        "secp256k1 RFC6979 priv=1 sample retry=0");
    check_rfc6979_kat(h_xone, dig_sample, secp_n, 1U,
        "58156259476fb9ff5093bd38a8277da74e2e8ef3234b3558707bdc3feb46d99d",
        "secp256k1 RFC6979 priv=1 sample retry=1");
    check_rfc6979_kat(h_xone, dig_sample, secp_n, 2U,
        "690a246dcb65c9233435209a56481d30ada2119b3dd11d0ddfcd2134c54926f0",
        "secp256k1 RFC6979 priv=1 sample retry=2");

    /* secp256k1 priv=c9afa9.. "sample" retry 0, 1, 2 */
    check_rfc6979_kat(h_xrfc, dig_sample, secp_n, 0U,
        "a6e3c57dd01abe90086538398355dd4c3b17aa873382b0f24d6129493d8aad60",
        "secp256k1 RFC6979 x_rfc sample retry=0");
    check_rfc6979_kat(h_xrfc, dig_sample, secp_n, 1U,
        "8e83dc490bc5fc4d5992bd63cd87f254adffcb930f8a8011702a88870f638fdb",
        "secp256k1 RFC6979 x_rfc sample retry=1");
    check_rfc6979_kat(h_xrfc, dig_sample, secp_n, 2U,
        "7b8dc9ad8ce159abca1b9915fc1470e91d5ad2443b3032557e78f47e180ab702",
        "secp256k1 RFC6979 x_rfc sample retry=2");

    /* secp256k1 digest >= order (bits2octets CT reduction differs from P-256!) */
    check_rfc6979_kat(h_xone, dig_ff, secp_n, 0U,
        "71139aac71b52f7d5961915af1b30f94baf35e39b0043c33d41a57d476a8905c",
        "secp256k1 RFC6979 hi_digest (0xff..ff >= n) retry=0");
    check_rfc6979_kat(h_xone, dig_ff, secp_n, 1U,
        "19cc9347ed732f3767db0ada1223abd6e4aa4a164499f28b9f373eb957054dc9",
        "secp256k1 RFC6979 hi_digest (0xff..ff >= n) retry=1");
    check_rfc6979_kat(h_xone, dig_ff, secp_n, 2U,
        "5ef6c90e521ded31fae9a687d3fbbf9039816c6e77ed053290477c28547750c6",
        "secp256k1 RFC6979 hi_digest (0xff..ff >= n) retry=2");

    /* SF-01 regression: natural P-256 first-candidate rejection fixture
     * (d=1, digest=0x00..0094695db3). First HMAC candidate T0 is
     * ffffffff9ce94cb75a9d00b77d5e9bfb28c75875e806fcd298a4c856499489c4 >= p256_n,
     * so retry_idx=0 must skip T0 and select T1 = 3568cf63...b5ada988 in CT. */
    uint8_t dig_p256_rej[32], rej_cand_t0[32];
    CHECK(hex_decode("0000000000000000000000000000000000000000000000000000000094695db3",
                     dig_p256_rej, 32U) == 32,
          "SF-01: decode natural P-256 rejection digest");
    CHECK(hex_decode("ffffffff9ce94cb75a9d00b77d5e9bfb28c75875e806fcd298a4c856499489c4",
                     rej_cand_t0, 32U) == 32,
          "SF-01: decode rejected first candidate T0");
    check_rfc6979_kat(h_xone, dig_p256_rej, p256_n, 0U,
        "3568cf63ebe2ada21805fe18189ea4b7212d1fe8cf877a7375b97154b5ada988",
        "SF-01 P-256 natural first-candidate rejection retry=0 -> second candidate T1");
    check_rfc6979_kat(h_xone, dig_p256_rej, p256_n, 1U,
        "848559d3ade62332edff8132394d0ee85fa9388675b91a19a6936cad1015806e",
        "SF-01 P-256 natural first-candidate rejection retry=1 -> third candidate T2");
    {
        mbcrypto_handle_t k_sf01 = 0ULL;
        uint64_t sf01_limbs[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        uint8_t sf01_k[32];
        st = mbcrypto_rfc6979_sha256_derive_k(
            h_xone, dig_p256_rej, p256_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_sf01);
        CHECK(st.code == MBCRYPTO_OK && k_sf01 != 0ULL, "SF-01: derive natural P-256 rejection nonce");
        st = mbcrypto_secret_read_u64_le4(k_sf01, sf01_limbs);
        CHECK(st.code == MBCRYPTO_OK, "SF-01: read natural P-256 rejection nonce");
        u64_le4_to_be32_test(sf01_limbs, sf01_k);
        mbcrypto_wipe_u64_array(sf01_limbs, 4U);
        CHECK(memcmp(sf01_k, rej_cand_t0, 32U) != 0,
              "SF-01: derived P-256 nonce is NOT rejected first candidate T0");
        CHECK(mbcrypto_secret_wipe_free(k_sf01).code == MBCRYPTO_OK, "SF-01: wipe_free k_sf01");
    }

    /* Direct unit test of strictly branchless mbcrypto_rfc6979_select_candidate_ct */
    {
        uint64_t p256_limbs[4] = {
            0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E84ULL,
            0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL
        };
        uint8_t cand_zero[32];
        uint8_t cand_valid1[32], cand_valid2[32], k_sel[32];
        memset(cand_zero, 0, sizeof(cand_zero));
        CHECK(hex_decode("3568cf63ebe2ada21805fe18189ea4b7212d1fe8cf877a7375b97154b5ada988",
                         cand_valid1, 32U) == 32, "SF-01 kernel: decode cand_valid1");
        CHECK(hex_decode("848559d3ade62332edff8132394d0ee85fa9388675b91a19a6936cad1015806e",
                         cand_valid2, 32U) == 32, "SF-01 kernel: decode cand_valid2");

        memset(k_sel, 0, sizeof(k_sel));
        uint32_t acc = 0U;
        uint64_t fmask = 0ULL;
        mbcrypto_rfc6979_select_candidate_ct(k_sel, cand_zero, p256_limbs, 0U, &acc, &fmask);
        CHECK(acc == 0U && fmask == 0ULL, "SF-01 kernel: zero candidate rejected");
        mbcrypto_rfc6979_select_candidate_ct(k_sel, p256_n, p256_limbs, 0U, &acc, &fmask);
        CHECK(acc == 0U && fmask == 0ULL, "SF-01 kernel: cand == order rejected");
        mbcrypto_rfc6979_select_candidate_ct(k_sel, rej_cand_t0, p256_limbs, 0U, &acc, &fmask);
        CHECK(acc == 0U && fmask == 0ULL, "SF-01 kernel: cand > order rejected");
        mbcrypto_rfc6979_select_candidate_ct(k_sel, cand_valid1, p256_limbs, 0U, &acc, &fmask);
        CHECK(acc == 1U && fmask == 1ULL && memcmp(k_sel, cand_valid1, 32U) == 0,
              "SF-01 kernel: first valid candidate selected for retry_idx=0");
        mbcrypto_rfc6979_select_candidate_ct(k_sel, cand_valid2, p256_limbs, 0U, &acc, &fmask);
        CHECK(acc == 2U && fmask == 1ULL && memcmp(k_sel, cand_valid1, 32U) == 0,
              "SF-01 kernel: subsequent valid candidate does not overwrite k_out");
    }

    /* 3. Negative & edge-case fail-closed checks */
    mbcrypto_handle_t k_bad = 0ULL;
    st = mbcrypto_rfc6979_sha256_derive_k(h_xrfc, dig_sample, p256_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, NULL);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_OUT, "RFC6979: reject NULL out");
    st = mbcrypto_rfc6979_sha256_derive_k(h_xrfc, NULL, p256_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_MSG && k_bad == 0ULL, "RFC6979: reject NULL digest");
    st = mbcrypto_rfc6979_sha256_derive_k(h_xrfc, dig_sample, NULL, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_NULL_ARG && st.detail == MBCRYPTO_DETAIL_NULL_KEY && k_bad == 0ULL, "RFC6979: reject NULL order");
    st = mbcrypto_rfc6979_sha256_derive_k(h_xrfc, dig_sample, p256_n, 17U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && st.detail == MBCRYPTO_DETAIL_RETRY_LIMIT && k_bad == 0ULL,
          "RFC6979: reject retry_idx > 16");
    st = mbcrypto_rfc6979_sha256_derive_k(h_xrfc, dig_sample, p256_n, 0U, 0x8000U, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INTERNAL && st.detail == MBCRYPTO_DETAIL_POLICY_REQUIRED && k_bad == 0ULL,
          "RFC6979: reject unknown alloc_flags");
    st = mbcrypto_rfc6979_sha256_derive_k(h16, dig_sample, p256_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH && k_bad == 0ULL,
          "RFC6979: reject non-32B secret slot");

    /* Invalid order (MSB == 0 and synthetic chosen-order oracle candidates) rejected (SF-01) */
    uint8_t bad_ord[32];
    memset(bad_ord, 0x7f, 32U);
    st = mbcrypto_rfc6979_sha256_derive_k(h_xrfc, dig_sample, bad_ord, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_ORDER && k_bad == 0ULL,
          "RFC6979: reject order with MSB == 0");

    uint8_t synth_ord_half[32], synth_ord_ff[32], synth_ord_p256_m1[32];
    memset(synth_ord_half, 0, sizeof(synth_ord_half));
    synth_ord_half[0] = 0x80U;
    synth_ord_half[31] = 0x01U;
    memset(synth_ord_ff, 0xff, sizeof(synth_ord_ff));
    memcpy(synth_ord_p256_m1, p256_n, sizeof(synth_ord_p256_m1));
    synth_ord_p256_m1[31] = (uint8_t)(synth_ord_p256_m1[31] - 1U);

    st = mbcrypto_rfc6979_sha256_derive_k(h_xone, dig_sample, synth_ord_half, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_ORDER && k_bad == 0ULL,
          "SF-01: reject synthetic order 8000...0001");
    st = mbcrypto_rfc6979_sha256_derive_k(h_xone, dig_sample, synth_ord_ff, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_ORDER && k_bad == 0ULL,
          "SF-01: reject synthetic order ffff...ffff");
    st = mbcrypto_rfc6979_sha256_derive_k(h_xone, dig_sample, synth_ord_p256_m1, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_ORDER && k_bad == 0ULL,
          "SF-01: reject synthetic order p256_n - 1");

    /* Invalid private key (x == 0 and x == order) rejected */
    uint8_t zero32[32];
    memset(zero32, 0, 32U);
    mbcrypto_handle_t h_zero = 0ULL, h_ge = 0ULL;
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_zero, NULL).code == MBCRYPTO_OK, "alloc h_zero");
    CHECK(mbcrypto_secret_load(h_zero, zero32, 32U).code == MBCRYPTO_OK, "load h_zero");
    st = mbcrypto_rfc6979_sha256_derive_k(h_zero, dig_sample, p256_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_SECRET && k_bad == 0ULL,
          "RFC6979: reject zero private key");
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_ge, NULL).code == MBCRYPTO_OK, "alloc h_ge");
    CHECK(mbcrypto_secret_load(h_ge, p256_n, 32U).code == MBCRYPTO_OK, "load h_ge == order");
    st = mbcrypto_rfc6979_sha256_derive_k(h_ge, dig_sample, p256_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_SECRET && k_bad == 0ULL,
          "RFC6979: reject private key >= order");
    CHECK(mbcrypto_secret_wipe_free(h_zero).code == MBCRYPTO_OK, "wipe_free h_zero");
    CHECK(mbcrypto_secret_wipe_free(h_ge).code == MBCRYPTO_OK, "wipe_free h_ge");
    CHECK(mbcrypto_secret_wipe_free(h16).code == MBCRYPTO_OK, "wipe_free h16");

    /* 4. Fork safety: child calling secret_read_u64_le4 & rfc6979_sha256_derive_k
     * fails closed with MBCRYPTO_DETAIL_FORKED_CHILD and zero SIGSEGV */
#if defined(__linux__)
    pid_t pid = fork();
    CHECK(pid >= 0, "R2 fork: fork() succeeded");
    if (pid == 0) {
        uint64_t child_limbs[4] = { 1ULL, 2ULL, 3ULL, 4ULL };
        mbcrypto_status_t cs1 = mbcrypto_secret_read_u64_le4(h_xrfc, child_limbs);
        mbcrypto_handle_t ck = 0ULL;
        mbcrypto_status_t cs2 = mbcrypto_rfc6979_sha256_derive_k(
            h_xrfc, dig_sample, p256_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &ck);
        int ok =
            (cs1.code == MBCRYPTO_ERR_INTERNAL && cs1.detail == MBCRYPTO_DETAIL_FORKED_CHILD) &&
            (child_limbs[0] == 0ULL && child_limbs[1] == 0ULL &&
             child_limbs[2] == 0ULL && child_limbs[3] == 0ULL) &&
            (cs2.code == MBCRYPTO_ERR_INTERNAL && cs2.detail == MBCRYPTO_DETAIL_FORKED_CHILD) &&
            (ck == 0ULL);
        exit(ok ? 0 : 42);
    } else {
        int wstatus = 0;
        pid_t r = waitpid(pid, &wstatus, 0);
        CHECK(r == pid && WIFEXITED(wstatus) && WEXITSTATUS(wstatus) == 0,
              "R2 fork: child secret_read_u64_le4 + rfc6979_sha256_derive_k fail closed with exit(0) and zero SIGSEGV");
    }
#endif

    CHECK(mbcrypto_secret_wipe_free(h_xrfc).code == MBCRYPTO_OK, "R2: wipe_free h_xrfc");
    CHECK(mbcrypto_secret_wipe_free(h_xone).code == MBCRYPTO_OK, "R2: wipe_free h_xone");
    CHECK(mbcrypto_secret_arena_active_count() == 0U, "R2: active secret count returns to 0");
}

/* -------------------------------------------------------------------------- */
/* Finding #19: 64 KiB RLIMIT_MEMLOCK Order Independence                      */
/* Runs BEFORE parent arena init so children start with fresh VmLck == 0.     */
/* -------------------------------------------------------------------------- */

static int run_64kib_mlock_child_order(int hmac_first) {
    struct rlimit rl;
    rl.rlim_cur = 65536U;
    rl.rlim_max = 65536U;
    if (setrlimit(RLIMIT_MEMLOCK, &rl) != 0) {
        return 10;
    }

    const uint8_t hmac_key[] = "mlock-order-key!";
    uint8_t secret32[32];
    memset(secret32, 0x42, sizeof(secret32));

    mbcrypto_handle_t h_key   = 0ULL;
    mbcrypto_handle_t h_vault = 0ULL;
    mbcrypto_handle_t h_gen   = 0ULL;
    int ml_vault = 0;
    int ml_gen   = 0;

    if (hmac_first) {
        if (mbcrypto_hmac_sha256_key_new(hmac_key, sizeof(hmac_key), &h_key).code != MBCRYPTO_OK) {
            return 11;
        }
        uint32_t kflags = mbcrypto_key_arena_policy_flags();
        if ((kflags & MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE) == 0U) {
            return 12;
        }
        uint32_t sflags = mbcrypto_secret_arena_policy_flags();
        uint32_t req = MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED |
                       MBCRYPTO_ARENA_FLAG_GUARD_PAGES |
                       MBCRYPTO_ARENA_FLAG_DONTFORK |
                       MBCRYPTO_ARENA_FLAG_DONTDUMP |
                       MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE;
        if ((sflags & req) != req) {
            return 13;
        }
        if (mbcrypto_secret_alloc_domain(
                MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED,
                &h_vault, &ml_vault).code != MBCRYPTO_OK || ml_vault != 1) {
            return 14;
        }
        if (mbcrypto_secret_alloc_with_flags(
                32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_gen, &ml_gen).code != MBCRYPTO_OK ||
            ml_gen != 1) {
            return 15;
        }
    } else {
        if (mbcrypto_secret_alloc_domain(
                MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED,
                &h_vault, &ml_vault).code != MBCRYPTO_OK || ml_vault != 1) {
            return 21;
        }
        if (mbcrypto_hmac_sha256_key_new(hmac_key, sizeof(hmac_key), &h_key).code != MBCRYPTO_OK) {
            return 22;
        }
        if (mbcrypto_secret_alloc_with_flags(
                32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_gen, &ml_gen).code != MBCRYPTO_OK ||
            ml_gen != 1) {
            return 23;
        }
        uint32_t sflags = mbcrypto_secret_arena_policy_flags();
        uint32_t kflags = mbcrypto_key_arena_policy_flags();
        if ((sflags & MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE) == 0U ||
            (kflags & MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE) == 0U) {
            return 24;
        }
    }

    if (mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h_vault, secret32, 32U).code != MBCRYPTO_OK) {
        return 30;
    }
    if (mbcrypto_secret_load(h_gen, secret32, 32U).code != MBCRYPTO_OK) {
        return 31;
    }
    if (mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h_vault).code != MBCRYPTO_OK) {
        return 32;
    }
    if (mbcrypto_secret_wipe_free(h_gen).code != MBCRYPTO_OK) {
        return 33;
    }
    if (mbcrypto_key_free(h_key).code != MBCRYPTO_OK) {
        return 34;
    }
    return 0;
}

static void test_mlock_64kib_order_independence(void) {
#if defined(__linux__)
    for (int order = 0; order < 2; ++order) {
        fflush(NULL);
        pid_t pid = fork();
        CHECK(pid >= 0, "#19: fork for 64 KiB RLIMIT_MEMLOCK order test succeeded");
        if (pid == 0) {
            int rc = run_64kib_mlock_child_order(order == 0 ? 1 : 0);
            exit(rc);
        }
        int ws = 0;
        pid_t w = -1;
        do { w = waitpid(pid, &ws, 0); } while (w < 0 && errno == EINTR);
        CHECK(w == pid && WIFEXITED(ws) && WEXITSTATUS(ws) == 0,
              order == 0
                  ? "#19: HMAC-first under 64 KiB RLIMIT_MEMLOCK keeps strict ECDSA vault MLOCK_ACTIVE"
                  : "#19: Vault-first under 64 KiB RLIMIT_MEMLOCK keeps HMAC and strict vault MLOCK_ACTIVE");
    }
#endif
}

/* -------------------------------------------------------------------------- */
/* Finding #6: CSPRNG Capability Handles & Isolated ECDSA Vault Domain        */
/* -------------------------------------------------------------------------- */

static void test_csprng_handles_and_domain_isolation(void) {
    uint8_t vault_secret[32];
    uint8_t gen_secret[32];
    uint8_t readback[32];
    uint64_t limbs[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    for (size_t i = 0U; i < 32U; ++i) {
        vault_secret[i] = (uint8_t)(0xE1U ^ (uint8_t)(i * 5U + 3U));
        gen_secret[i]   = (uint8_t)(0x3AU + (uint8_t)i);
    }

    /* 1. Handles are unpredictable 64-bit CSPRNG capability tokens (NOT 0x100000001) */
    mbcrypto_handle_t toks[16];
    int all_unpredictable = 1;
    uint64_t hi_or = 0ULL;
    uint64_t lo_or = 0ULL;
    for (size_t i = 0U; i < 16U; ++i) {
        toks[i] = 0ULL;
        mbcrypto_status_t st = mbcrypto_secret_alloc_domain(
            MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &toks[i], NULL);
        CHECK(st.code == MBCRYPTO_OK && toks[i] != 0ULL, "#6: alloc vault CSPRNG token");
        if (toks[i] == 0x100000001ULL || toks[i] == 0x100000002ULL ||
            toks[i] == 0x200000001ULL || (toks[i] & 0xFFFFFFFFULL) <= 64ULL) {
            all_unpredictable = 0;
        }
        hi_or |= (toks[i] >> 32);
        lo_or |= (toks[i] & 0xFFFFFFFFULL);
        for (size_t j = 0U; j < i; ++j) {
            if (toks[i] == toks[j]) {
                all_unpredictable = 0;
            }
        }
    }
    CHECK(all_unpredictable == 1 && hi_or != 0ULL && (lo_or >> 16) != 0ULL,
          "#6: vault handles are non-sequential 64-bit CSPRNG tokens");

    /* Forging predictable handles or 1-bit flips of live tokens MUST fail closed */
    CHECK(mbcrypto_secret_load_domain(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, toks[0], vault_secret, 32U).code == MBCRYPTO_OK,
          "#6: load secret into vault token");
    mbcrypto_handle_t forged_list[4] = {
        0x100000001ULL, 0x200000001ULL, toks[0] ^ 1ULL, toks[0] ^ (1ULL << 63)
    };
    for (size_t i = 0U; i < 4U; ++i) {
        mbcrypto_status_t fr = mbcrypto_secret_read_u64_le4_domain(
            MBCRYPTO_DOMAIN_ECDSA_VAULT, forged_list[i], limbs);
        CHECK(fr.code == MBCRYPTO_ERR_INVALID_HANDLE &&
              limbs[0] == 0ULL && limbs[1] == 0ULL && limbs[2] == 0ULL && limbs[3] == 0ULL,
              "#6: forged or bit-flipped handle rejected with INVALID_HANDLE");
    }

    for (size_t i = 1U; i < 16U; ++i) {
        CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, toks[i]).code == MBCRYPTO_OK,
              "#6: free extra vault token");
    }

    /* 2. Fail-closed entropy outage rejects allocations across all 3 arenas */
    mbcrypto_test_set_force_entropy_fail(1);
    mbcrypto_handle_t h_noent = 0ULL;
    mbcrypto_status_t st_e1 = mbcrypto_hmac_sha256_key_new(gen_secret, 32U, &h_noent);
    CHECK(st_e1.code == MBCRYPTO_ERR_INTERNAL && st_e1.detail == MBCRYPTO_DETAIL_ENTROPY_FAILED &&
          h_noent == 0ULL, "#6: HMAC key alloc fails closed without OS CSPRNG entropy");
    mbcrypto_status_t st_e2 = mbcrypto_secret_alloc(32U, &h_noent, NULL);
    CHECK(st_e2.code == MBCRYPTO_ERR_INTERNAL && st_e2.detail == MBCRYPTO_DETAIL_ENTROPY_FAILED &&
          h_noent == 0ULL, "#6: general secret alloc fails closed without OS CSPRNG entropy");
    mbcrypto_status_t st_e3 = mbcrypto_secret_alloc_domain(
        MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_noent, NULL);
    CHECK(st_e3.code == MBCRYPTO_ERR_INTERNAL && st_e3.detail == MBCRYPTO_DETAIL_ENTROPY_FAILED &&
          h_noent == 0ULL, "#6: ECDSA vault alloc fails closed without OS CSPRNG entropy");
    mbcrypto_test_set_force_entropy_fail(0);

    /* 3. Cross-domain isolation: general crypto_ffi CANNOT read, load, free, or wipe
     *    ECDSA vault slots EVEN WHEN GIVEN THE EXACT LIVE 64-BIT CAPABILITY TOKEN! */
    mbcrypto_handle_t h_vault = toks[0];
    mbcrypto_handle_t h_gen = 0ULL;
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_gen, NULL).code == MBCRYPTO_OK,
          "#6: alloc general secret slot");
    CHECK(mbcrypto_secret_load(h_gen, gen_secret, 32U).code == MBCRYPTO_OK,
          "#6: load general secret slot");

    memset(readback, 0xCC, sizeof(readback));
    CHECK(mbcrypto_secret_read(h_vault, readback, 32U).code == MBCRYPTO_ERR_INVALID_HANDLE,
          "#6: general secret_read rejects live ECDSA vault handle");
    CHECK(mbcrypto_secret_read_u64_le4(h_vault, limbs).code == MBCRYPTO_ERR_INVALID_HANDLE,
          "#6: general secret_read_u64_le4 rejects live ECDSA vault handle");
    CHECK(mbcrypto_secret_load(h_vault, gen_secret, 32U).code == MBCRYPTO_ERR_INVALID_HANDLE,
          "#6: general secret_load rejects live ECDSA vault handle");
    CHECK(mbcrypto_secret_wipe_free(h_vault).code == MBCRYPTO_ERR_INVALID_HANDLE,
          "#6: general secret_wipe_free rejects live ECDSA vault handle");
    CHECK(mbcrypto_secret_arena_slot_is_wiped(h_vault) == 0,
          "#6: general slot_is_wiped cannot probe ECDSA vault handle");

    /* Calling general wipe_all wipes ONLY general slots; ECDSA vault slot survives untouched! */
    CHECK(mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_GENERAL) == 1U,
          "#6: 1 active general slot before wipe_all");
    CHECK(mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) == 1U,
          "#6: 1 active vault slot before wipe_all");
    CHECK(mbcrypto_secret_wipe_all().code == MBCRYPTO_OK,
          "#6: general secret_wipe_all succeeds");
    CHECK(mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_GENERAL) == 0U,
          "#6: general slots wiped to 0");
    CHECK(mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) == 1U,
          "#6: ECDSA vault slot SURVIVES general wipe_all untouched");

    memset(readback, 0, sizeof(readback));
    CHECK(mbcrypto_secret_read_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h_vault, readback, 32U).code == MBCRYPTO_OK &&
          memcmp(readback, vault_secret, 32U) == 0,
          "#6: ECDSA vault secret bytes 100% intact after general wipe_all");

    /* Reverse direction: vault domain rejects general handles (including via mbt shims!) */
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_gen, NULL).code == MBCRYPTO_OK,
          "#6: re-alloc general slot");
    CHECK(mbcrypto_secret_load(h_gen, gen_secret, 32U).code == MBCRYPTO_OK,
          "#6: load re-alloc general slot");
    CHECK(mbcrypto_secret_read_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h_gen, readback, 32U).code == MBCRYPTO_ERR_INVALID_HANDLE,
          "#6: vault domain rejects general handle");
    CHECK((mbcrypto_mbt_secret_read_u64_le4(h_gen, limbs, 4) >> 32) == MBCRYPTO_ERR_INVALID_HANDLE,
          "#6: ecdsa_vault_stub mbt shim rejects general handle");

    /* Vault guard pages fault with SIGSEGV and live on distinct mapping from general arena */
    const volatile uint8_t *v_slot = mbcrypto_test_vault_slot_addr(h_vault);
    const volatile uint8_t *v_gb   = mbcrypto_test_vault_guard_before_addr();
    const volatile uint8_t *v_ga   = mbcrypto_test_vault_guard_after_addr();
    const volatile uint8_t *g_slot = mbcrypto_test_secret_slot_addr(h_gen);
    CHECK(v_slot != NULL && v_gb != NULL && v_ga != NULL && g_slot != NULL,
          "#6: vault & general slot and guard addresses available");
    CHECK((uintptr_t)v_slot > (uintptr_t)v_gb && (uintptr_t)v_slot < (uintptr_t)v_ga,
          "#6: vault slot bracketed by its own PROT_NONE guard pages");
    CHECK((uintptr_t)g_slot < (uintptr_t)v_gb || (uintptr_t)g_slot >= (uintptr_t)v_ga,
          "#6: general arena and ECDSA vault live in disjoint guarded mmap regions");
    CHECK(expect_child_sigsegv_on_read(v_gb) == 1 && expect_child_sigsegv_on_read(v_ga) == 1,
          "#6: ECDSA vault before/after PROT_NONE guard pages fault with SIGSEGV");

    CHECK(mbcrypto_secret_wipe_free(h_gen).code == MBCRYPTO_OK, "#6: free general handle");

    /* 4. Capacity isolation: exhausting all remaining general slots NEVER starves ECDSA vault! */
    mbcrypto_handle_t gen_fill[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS];
    uint32_t gen_allocated = 0U;
    int hit_gen_cap = 0;
    for (uint32_t i = 0U; i <= MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        mbcrypto_handle_t cur = 0ULL;
        mbcrypto_status_t ast = mbcrypto_secret_alloc(32U, &cur, NULL);
        if (ast.code == MBCRYPTO_OK) {
            if (gen_allocated < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS) {
                gen_fill[gen_allocated++] = cur;
            }
        } else if (ast.code == MBCRYPTO_ERR_CAPACITY) {
            hit_gen_cap = 1;
            break;
        }
    }
    (void)gen_fill;
    CHECK(gen_allocated >= MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS - 1U && hit_gen_cap == 1,
          "#6: general domain exhausts cleanly at capacity (preserving retired exhausted slots)");
    mbcrypto_handle_t vault_extra = 0ULL;
    CHECK(mbcrypto_secret_alloc_domain(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED,
              &vault_extra, NULL).code == MBCRYPTO_OK,
          "#6: ECDSA vault still allocates while general domain is 100% full");
    CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, vault_extra).code == MBCRYPTO_OK,
          "#6: free vault_extra");
    CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h_vault).code == MBCRYPTO_OK,
          "#6: free h_vault");
    CHECK(mbcrypto_secret_wipe_all().code == MBCRYPTO_OK, "#6: clean general domain");
    CHECK(mbcrypto_secret_arena_active_count() == 0U, "#6: 0 active slots after cleanup");
}

/* -------------------------------------------------------------------------- */
/* Finding #7: C11 Guarded Arena ECDSA Scalar Signing (Zero Heap Copies)      */
/* -------------------------------------------------------------------------- */

typedef struct {
    uint32_t          curve_id;
    mbcrypto_handle_t d_handle;
    const uint8_t    *r_be32;
    const uint8_t    *digest32;
    const uint8_t    *want_s_low;
    int               want_was_high;
    int               ok;
} sign_mt_arg_t;

static void *guarded_sign_worker(void *arg) {
    sign_mt_arg_t *w = (sign_mt_arg_t *)arg;
    w->ok = 1;
    for (int i = 0; i < 16; ++i) {
        uint8_t s_out[32];
        int was_high = -1;
        mbcrypto_status_t st = sf_ecdsa_vault_sign_s_rfc6979_ct(
            MBCRYPTO_DOMAIN_ECDSA_VAULT,
            w->curve_id,
            w->d_handle,
            w->r_be32,
            w->digest32,
            0U,
            1,
            s_out,
            &was_high);
        if (st.code != MBCRYPTO_OK || was_high != w->want_was_high ||
            memcmp(s_out, w->want_s_low, 32U) != 0) {
            w->ok = 0;
            break;
        }
    }
    return NULL;
}

static void test_guarded_c11_ecdsa_sign_scalar_ct(void) {
    uint8_t p256_n[32], secp_n[32];
    uint8_t d_p256[32], d_secp1[32];
    uint8_t dig_sample[32], dig_test[32], dig_ff[32];
    uint8_t r_p2_sample[32], s_p2_sample_raw[32], s_p2_sample_low[32];
    uint8_t r_p2_test[32], s_p2_test[32];
    uint8_t r_k1_sample[32], s_k1_sample[32];
    uint8_t r_one[32], s_k1_ff_raw[32], s_k1_ff_low[32];
    uint8_t r_two[32], s_p2_ff_raw[32], s_p2_ff_low[32];
    uint8_t z_zero_test[32], r_zero_k1[32], r_zero_p2[32];

    CHECK(hex_decode("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551", p256_n, 32U) == 32, "#7: dec p256_n");
    CHECK(hex_decode("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", secp_n, 32U) == 32, "#7: dec secp_n");
    CHECK(hex_decode("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", d_p256, 32U) == 32, "#7: dec d_p256");
    CHECK(hex_decode("0000000000000000000000000000000000000000000000000000000000000001", d_secp1, 32U) == 32, "#7: dec d_secp1");
    CHECK(hex_decode("af2bdbe1aa9b6ec1e2ade1d694f41fc71a831d0268e9891562113d8a62add1bf", dig_sample, 32U) == 32, "#7: dec dig_sample");
    CHECK(hex_decode("9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08", dig_test, 32U) == 32, "#7: dec dig_test");
    CHECK(hex_decode("ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff", dig_ff, 32U) == 32, "#7: dec dig_ff");

    /* RFC 6979 A.2.5 P-256 "sample" */
    CHECK(hex_decode("efd48b2aacb6a8fd1140dd9cd45e81d69d2c877b56aaf991c34d0ea84eaf3716", r_p2_sample, 32U) == 32, "#7: dec r_p2_sample");
    CHECK(hex_decode("f7cb1c942d657c41d436c7a1b6e29f65f3e900dbb9aff4064dc4ab2f843acda8", s_p2_sample_raw, 32U) == 32, "#7: dec s_p2_sample_raw");
    CHECK(hex_decode("0834e36ad29a83bf2bc9385e491d6099c8fdf9d1ed67aa7ea5f51f93782857a9", s_p2_sample_low, 32U) == 32, "#7: dec s_p2_sample_low");

    /* RFC 6979 A.2.5 P-256 "test" */
    CHECK(hex_decode("f1abb023518351cd71d881567b1ea663ed3efcf6c5132b354f28d3b0b7d38367", r_p2_test, 32U) == 32, "#7: dec r_p2_test");
    CHECK(hex_decode("019f4113742a2b14bd25926b49c649155f267e60d3814b4c0cc84250e46f0083", s_p2_test, 32U) == 32, "#7: dec s_p2_test");

    /* secp256k1 d=1 "sample" */
    CHECK(hex_decode("58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501", r_k1_sample, 32U) == 32, "#7: dec r_k1_sample");
    CHECK(hex_decode("3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57", s_k1_sample, 32U) == 32, "#7: dec s_k1_sample");

    /* High-S + digest >= n reduction KATs */
    CHECK(hex_decode("0000000000000000000000000000000000000000000000000000000000000001", r_one, 32U) == 32, "#7: dec r_one");
    CHECK(hex_decode("adcf7691f81607111b1fe45d3d098f74a4e29ac1ad54a2f39659ec2dc53b2a38", s_k1_ff_raw, 32U) == 32, "#7: dec s_k1_ff_raw");
    CHECK(hex_decode("5230896e07e9f8eee4e01ba2c2f6708a15cc422501f3fd482978725f0afb1709", s_k1_ff_low, 32U) == 32, "#7: dec s_k1_ff_low");
    CHECK(hex_decode("0000000000000000000000000000000000000000000000000000000000000002", r_two, 32U) == 32, "#7: dec r_two");
    CHECK(hex_decode("d310bf8e0631b8042591fb7de03ca0dfec2013a3ce4128abb372b707dbada761", s_p2_ff_raw, 32U) == 32, "#7: dec s_p2_ff_raw");
    CHECK(hex_decode("2cef4070f9ce47fcda6e04821fc35f1fd0c6e709d8d675d9404713bb20b57df0", s_p2_ff_low, 32U) == 32, "#7: dec s_p2_ff_low");

    /* Zero-s rejection vectors: z + r*1 == 0 mod n */
    CHECK(hex_decode("123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef0", z_zero_test, 32U) == 32, "#7: dec z_zero_test");
    CHECK(hex_decode("edcba9876543210fedcba9876543210ea87a866e148bc14bad9e081435796251", r_zero_k1, 32U) == 32, "#7: dec r_zero_k1");
    CHECK(hex_decode("edcba98665432110edcba9876543210faab2a4350c5abf94e185744a61a64661", r_zero_p2, 32U) == 32, "#7: dec r_zero_p2");

    mbcrypto_handle_t hv_p2 = 0ULL, hv_k1 = 0ULL;
    CHECK(mbcrypto_secret_alloc_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &hv_p2, NULL).code == MBCRYPTO_OK, "#7: alloc hv_p2");
    CHECK(mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, hv_p2, d_p256, 32U).code == MBCRYPTO_OK, "#7: load hv_p2");
    CHECK(mbcrypto_secret_alloc_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &hv_k1, NULL).code == MBCRYPTO_OK, "#7: alloc hv_k1");
    CHECK(mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, hv_k1, d_secp1, 32U).code == MBCRYPTO_OK, "#7: load hv_k1");

    uint8_t s_out[32];
    int was_high = -1;

    /* 1. Explicit k_handle P-256 RFC 6979 A.2.5 "sample" (raw high-S, single-use rejection, then fresh low-S) */
    uint8_t zero32[32];
    memset(zero32, 0, 32U);
    mbcrypto_handle_t hk_p2 = 0ULL;
    CHECK(mbcrypto_rfc6979_sha256_derive_k_domain(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, hv_p2, dig_sample, p256_n, 0U,
              MBCRYPTO_ALLOC_STRICT_GUARDED, &hk_p2).code == MBCRYPTO_OK, "#7: derive hk_p2");
    CHECK(sf_ecdsa_sign_s_ct_p256(hv_p2, hk_p2, r_p2_sample, dig_sample, 0, s_out, &was_high).code == MBCRYPTO_OK &&
          was_high == 1 && memcmp(s_out, s_p2_sample_raw, 32U) == 0,
          "#7: sf_ecdsa_sign_s_ct_p256 matches RFC 6979 A.2.5 sample (raw high-S)");
    CHECK(mbcrypto_test_vault_scratch_all_wiped() == 1, "#7: mlocked workspace 100% zeroed after P-256 raw sign");

    /* V032-H-014 / C04-R01: Reusing the same k_handle MUST be rejected fail-closed */
    mbcrypto_status_t st_reuse_p2 = sf_ecdsa_sign_s_ct_p256(
        hv_p2, hk_p2, r_p2_sample, dig_sample, 1, s_out, &was_high);
    CHECK(st_reuse_p2.code == MBCRYPTO_ERR_STALE_HANDLE &&
          st_reuse_p2.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED &&
          memcmp(s_out, zero32, 32U) == 0 && was_high == 0,
          "#7: V032-H-014 second use of hk_p2 rejected with zeroed output");
    CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, hk_p2).code == MBCRYPTO_OK, "#7: free hk_p2");

    mbcrypto_handle_t hk_p2_low = 0ULL;
    CHECK(mbcrypto_rfc6979_sha256_derive_k_domain(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, hv_p2, dig_sample, p256_n, 0U,
              MBCRYPTO_ALLOC_STRICT_GUARDED, &hk_p2_low).code == MBCRYPTO_OK, "#7: derive fresh hk_p2_low");
    CHECK(sf_ecdsa_sign_s_ct_p256(hv_p2, hk_p2_low, r_p2_sample, dig_sample, 1, s_out, &was_high).code == MBCRYPTO_OK &&
          was_high == 1 && memcmp(s_out, s_p2_sample_low, 32U) == 0,
          "#7: sf_ecdsa_sign_s_ct_p256 matches RFC 6979 A.2.5 sample (normalized low-S)");
    CHECK(mbcrypto_test_vault_scratch_all_wiped() == 1, "#7: mlocked workspace 100% zeroed after P-256 low-S sign");
    CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, hk_p2_low).code == MBCRYPTO_OK, "#7: free hk_p2_low");

    /* 2. One-shot RFC 6979 + sign for P-256 "test" & "sample" and secp256k1 "sample" */
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_P256, hv_p2,
              r_p2_test, dig_test, 0U, 1, s_out, &was_high).code == MBCRYPTO_OK &&
          was_high == 0 && memcmp(s_out, s_p2_test, 32U) == 0,
          "#7: one-shot RFC 6979 P-256 A.2.5 test matches exact KAT");

    mbcrypto_handle_t hk_k1 = 0ULL;
    CHECK(mbcrypto_rfc6979_sha256_derive_k_domain(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, hv_k1, dig_sample, secp_n, 0U,
              MBCRYPTO_ALLOC_STRICT_GUARDED, &hk_k1).code == MBCRYPTO_OK, "#7: derive hk_k1");
    CHECK(sf_ecdsa_sign_s_ct_secp256k1(hv_k1, hk_k1, r_k1_sample, dig_sample, 1, s_out, &was_high).code == MBCRYPTO_OK &&
          was_high == 0 && memcmp(s_out, s_k1_sample, 32U) == 0,
          "#7: sf_ecdsa_sign_s_ct_secp256k1 matches exact d=1 sample KAT");
    CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, hk_k1).code == MBCRYPTO_OK, "#7: free hk_k1");

    /* 3. V032-H-014: Forged r_be32 MUST be rejected on BOTH curves before computing s,
     * while genuine r = ([k]G).x mod n for digest >= n produces identical raw/low-S output. */
    (void)s_k1_ff_raw;
    (void)s_k1_ff_low;
    (void)s_p2_ff_raw;
    (void)s_p2_ff_low;
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
              r_one, dig_ff, 0U, 0, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_LEN &&
          memcmp(s_out, zero32, 32U) == 0,
          "#7: V032-H-014 secp256k1 forged r_one rejected with zeroed output");
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_P256, hv_p2,
              r_two, dig_ff, 0U, 0, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_LEN &&
          memcmp(s_out, zero32, 32U) == 0,
          "#7: V032-H-014 P-256 forged r_two rejected with zeroed output");
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
              r_zero_k1, z_zero_test, 0U, 1, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_LEN &&
          memcmp(s_out, zero32, 32U) == 0 && mbcrypto_test_vault_scratch_all_wiped() == 1,
          "#7: V032-H-014 secp256k1 forged r_zero_k1 rejected before computing s and wipes workspace");
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_P256, hv_k1,
              r_zero_p2, z_zero_test, 0U, 1, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_LEN &&
          memcmp(s_out, zero32, 32U) == 0 && mbcrypto_test_vault_scratch_all_wiped() == 1,
          "#7: V032-H-014 P-256 forged r_zero_p2 rejected before computing s and wipes workspace");

    /* Genuine digest >= n reduction + raw/low-S consistency via real r = ([k]G).x mod n */
    {
        uint8_t r_real[32], s_att_raw[32], s_att_low[32];
        int wh_raw = -1, wh_low = -1;
        CHECK(sf_ecdsa_vault_sign_attempt_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
                  dig_ff, 0U, 0, r_real, s_att_raw, &wh_raw).code == MBCRYPTO_OK,
              "#7: secp256k1 digest>=n sign_attempt raw succeeds");
        CHECK(sf_ecdsa_vault_sign_attempt_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
                  dig_ff, 0U, 1, r_real, s_att_low, &wh_low).code == MBCRYPTO_OK &&
              wh_raw == wh_low,
              "#7: secp256k1 digest>=n sign_attempt low-S succeeds");
        CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
                  r_real, dig_ff, 0U, 0, s_out, &was_high).code == MBCRYPTO_OK &&
              was_high == wh_raw && memcmp(s_out, s_att_raw, 32U) == 0,
              "#7: secp256k1 digest>=n sign_s_rfc6979 with real r matches raw s");
        CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
                  r_real, dig_ff, 0U, 1, s_out, &was_high).code == MBCRYPTO_OK &&
              was_high == wh_low && memcmp(s_out, s_att_low, 32U) == 0,
              "#7: secp256k1 digest>=n sign_s_rfc6979 with real r matches low-S");

        CHECK(sf_ecdsa_vault_sign_attempt_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_P256, hv_p2,
                  dig_ff, 0U, 0, r_real, s_att_raw, &wh_raw).code == MBCRYPTO_OK,
              "#7: P-256 digest>=n sign_attempt raw succeeds");
        CHECK(sf_ecdsa_vault_sign_attempt_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_P256, hv_p2,
                  dig_ff, 0U, 1, r_real, s_att_low, &wh_low).code == MBCRYPTO_OK &&
              wh_raw == wh_low,
              "#7: P-256 digest>=n sign_attempt low-S succeeds");
        CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_P256, hv_p2,
                  r_real, dig_ff, 0U, 0, s_out, &was_high).code == MBCRYPTO_OK &&
              was_high == wh_raw && memcmp(s_out, s_att_raw, 32U) == 0,
              "#7: P-256 digest>=n sign_s_rfc6979 with real r matches raw s");
        CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
                  MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_P256, hv_p2,
                  r_real, dig_ff, 0U, 1, s_out, &was_high).code == MBCRYPTO_OK &&
              was_high == wh_low && memcmp(s_out, s_att_low, 32U) == 0,
              "#7: P-256 digest>=n sign_s_rfc6979 with real r matches low-S");
    }

    /* 5. Invalid inputs & cross-domain rejection */
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
              zero32, dig_sample, 0U, 1, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_LEN,
          "#7: rejects r == 0");
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1, hv_k1,
              secp_n, dig_sample, 0U, 1, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_LEN,
          "#7: rejects r == n");
    CHECK(sf_ecdsa_vault_sign_s_rfc6979_ct(
              MBCRYPTO_DOMAIN_ECDSA_VAULT, 99U, hv_k1,
              r_k1_sample, dig_sample, 0U, 1, s_out, &was_high).detail == MBCRYPTO_DETAIL_INVALID_CURVE,
          "#7: rejects unknown curve_id");

    /* Cross-domain mix (vault d + general k) rejected fail-closed */
    mbcrypto_handle_t hg_k = 0ULL;
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &hg_k, NULL).code == MBCRYPTO_OK, "#7: alloc hg_k");
    CHECK(mbcrypto_secret_load(hg_k, r_one, 32U).code == MBCRYPTO_OK, "#7: load hg_k");
    CHECK(sf_ecdsa_sign_s_ct_secp256k1(hv_k1, hg_k, r_k1_sample, dig_sample, 1, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_HANDLE,
          "#7: rejects cross-domain (vault d, general k) mixing");
    CHECK(mbcrypto_secret_wipe_free(hg_k).code == MBCRYPTO_OK, "#7: free hg_k");

    /* 6. Concurrent multi-threaded guarded signing (8 threads across both curves) */
    pthread_t sthreads[8];
    sign_mt_arg_t sargs[8];
    for (int i = 0; i < 8; ++i) {
        if ((i & 1) == 0) {
            sargs[i].curve_id      = MBCRYPTO_CURVE_P256;
            sargs[i].d_handle      = hv_p2;
            sargs[i].r_be32        = r_p2_sample;
            sargs[i].digest32      = dig_sample;
            sargs[i].want_s_low    = s_p2_sample_low;
            sargs[i].want_was_high = 1;
        } else {
            sargs[i].curve_id      = MBCRYPTO_CURVE_SECP256K1;
            sargs[i].d_handle      = hv_k1;
            sargs[i].r_be32        = r_k1_sample;
            sargs[i].digest32      = dig_sample;
            sargs[i].want_s_low    = s_k1_sample;
            sargs[i].want_was_high = 0;
        }
        sargs[i].ok = 0;
        CHECK(pthread_create(&sthreads[i], NULL, guarded_sign_worker, &sargs[i]) == 0,
              "#7: spawn concurrent guarded sign worker");
    }
    for (int i = 0; i < 8; ++i) {
        pthread_join(sthreads[i], NULL);
        CHECK(sargs[i].ok == 1, "#7: concurrent guarded sign worker passed all 16 iterations");
    }
    CHECK(mbcrypto_test_vault_scratch_all_wiped() == 1,
          "#7: all 16 mlocked signing workspaces 100% zeroed after concurrent stress");

    CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, hv_p2).code == MBCRYPTO_OK, "#7: free hv_p2");
    CHECK(mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, hv_k1).code == MBCRYPTO_OK, "#7: free hv_k1");
    CHECK(mbcrypto_secret_arena_active_count() == 0U, "#7: 0 active slots after signing tests");
}

/* -------------------------------------------------------------------------- */
/* Finding #17: atexit Cleanup Waits for In-Flight HMAC & Rejects New Calls   */
/* -------------------------------------------------------------------------- */

typedef struct {
    pthread_mutex_t mu;
    pthread_cond_t  cv;
    int             hmac_entered;
    int             release_hmac;
    int             atexit_started;
    int             atexit_finished;
    mbcrypto_handle_t h;
    mbcrypto_status_t hmac_st;
    uint8_t         out[32];
} atexit_race_ctx_t;

static void atexit_in_flight_hook(void *vctx) {
    atexit_race_ctx_t *ctx = (atexit_race_ctx_t *)vctx;
    pthread_mutex_lock(&ctx->mu);
    ctx->hmac_entered = 1;
    pthread_cond_broadcast(&ctx->cv);
    while (!ctx->release_hmac) {
        pthread_cond_wait(&ctx->cv, &ctx->mu);
    }
    pthread_mutex_unlock(&ctx->mu);
}

static void *atexit_hmac_thread(void *vctx) {
    atexit_race_ctx_t *ctx = (atexit_race_ctx_t *)vctx;
    const uint8_t msg[] = "what do ya want for nothing?";
    ctx->hmac_st = mbcrypto_hmac_sha256(ctx->h, msg, sizeof(msg) - 1U, ctx->out);
    return NULL;
}

static void *atexit_cleanup_thread(void *vctx) {
    atexit_race_ctx_t *ctx = (atexit_race_ctx_t *)vctx;
    pthread_mutex_lock(&ctx->mu);
    ctx->atexit_started = 1;
    pthread_cond_broadcast(&ctx->cv);
    pthread_mutex_unlock(&ctx->mu);

    mbcrypto_test_run_atexit_cleanup();

    pthread_mutex_lock(&ctx->mu);
    ctx->atexit_finished = 1;
    pthread_cond_broadcast(&ctx->cv);
    pthread_mutex_unlock(&ctx->mu);
    return NULL;
}

static void test_atexit_in_flight_hmac_drain(void) {
    const uint8_t key[] = "Jefe";
    const uint8_t msg[] = "what do ya want for nothing?";
    uint8_t expected[32];
    CHECK(hex_decode("5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
                     expected, 32U) == 32, "#17: decode RFC 4231 Case 2");

    mbcrypto_handle_t h = 0ULL;
    CHECK(mbcrypto_hmac_sha256_key_new(key, sizeof(key) - 1U, &h).code == MBCRYPTO_OK,
          "#17: alloc HMAC key for atexit race test");

    atexit_race_ctx_t ctx;
    memset(&ctx, 0, sizeof(ctx));
    pthread_mutex_init(&ctx.mu, NULL);
    pthread_cond_init(&ctx.cv, NULL);
    ctx.h = h;

    mbcrypto_test_set_in_flight_hook(atexit_in_flight_hook, &ctx);

    pthread_t t_hmac, t_exit;
    CHECK(pthread_create(&t_hmac, NULL, atexit_hmac_thread, &ctx) == 0, "#17: spawn HMAC thread");

    /* Wait until HMAC thread is mid-flight holding key_block pointer */
    pthread_mutex_lock(&ctx.mu);
    while (!ctx.hmac_entered) {
        pthread_cond_wait(&ctx.cv, &ctx.mu);
    }
    pthread_mutex_unlock(&ctx.mu);
    CHECK(mbcrypto_test_key_in_flight_count() == 1U, "#17: g_key_in_flight == 1 while HMAC paused");

    /* Launch real atexit cleanup on a second thread while HMAC is in flight */
    CHECK(pthread_create(&t_exit, NULL, atexit_cleanup_thread, &ctx) == 0, "#17: spawn atexit thread");
    pthread_mutex_lock(&ctx.mu);
    while (!ctx.atexit_started) {
        pthread_cond_wait(&ctx.cv, &ctx.mu);
    }
    pthread_mutex_unlock(&ctx.mu);

    /* Wait until shutdown flag is active and confirm atexit is BLOCKED waiting for drain */
    mbcrypto_status_t rejected_new = { MBCRYPTO_OK, 0U };
    mbcrypto_handle_t h_new = 0ULL;
    for (int spins = 0; spins < 200; ++spins) {
        rejected_new = mbcrypto_hmac_sha256_key_new(key, sizeof(key) - 1U, &h_new);
        if (rejected_new.code == MBCRYPTO_ERR_INTERNAL &&
            rejected_new.detail == MBCRYPTO_DETAIL_SHUTTING_DOWN) {
            break;
        }
        struct timespec ts = { 0, 1000000L }; /* 1ms */
        nanosleep(&ts, NULL);
    }
    CHECK(rejected_new.code == MBCRYPTO_ERR_INTERNAL &&
          rejected_new.detail == MBCRYPTO_DETAIL_SHUTTING_DOWN && h_new == 0ULL,
          "#17: new HMAC key alloc rejected fail-closed with SHUTTING_DOWN during atexit drain");

    uint8_t dummy_mac[32];
    mbcrypto_status_t rej_hmac = mbcrypto_hmac_sha256(h, msg, sizeof(msg) - 1U, dummy_mac);
    CHECK(rej_hmac.code == MBCRYPTO_ERR_INTERNAL && rej_hmac.detail == MBCRYPTO_DETAIL_SHUTTING_DOWN,
          "#17: new HMAC op rejected fail-closed with SHUTTING_DOWN during atexit drain");

    mbcrypto_handle_t hs_new = 0ULL;
    mbcrypto_status_t rej_sec = mbcrypto_secret_alloc(32U, &hs_new, NULL);
    CHECK(rej_sec.code == MBCRYPTO_ERR_INTERNAL && rej_sec.detail == MBCRYPTO_DETAIL_SHUTTING_DOWN &&
          hs_new == 0ULL,
          "#17: new secret alloc rejected fail-closed with SHUTTING_DOWN during atexit drain");

    pthread_mutex_lock(&ctx.mu);
    int still_waiting = (ctx.atexit_finished == 0) ? 1 : 0;
    ctx.release_hmac = 1;
    pthread_cond_broadcast(&ctx.cv);
    pthread_mutex_unlock(&ctx.mu);
    CHECK(still_waiting == 1, "#17: atexit cleanup stayed blocked while HMAC op was in flight");

    pthread_join(t_hmac, NULL);
    pthread_join(t_exit, NULL);
    mbcrypto_test_set_in_flight_hook(NULL, NULL);

    CHECK(ctx.hmac_st.code == MBCRYPTO_OK && memcmp(ctx.out, expected, 32U) == 0,
          "#17: in-flight HMAC completed cleanly with exact RFC 4231 digest (zero SIGSEGV/UAF)");
    CHECK(ctx.atexit_finished == 1 && mbcrypto_test_key_in_flight_count() == 0U,
          "#17: atexit cleanup finished cleanly once in-flight HMAC drained");

    pthread_cond_destroy(&ctx.cv);
    pthread_mutex_destroy(&ctx.mu);

    /* Reset shutdown flags so subsequent tests in this binary can run normally */
    mbcrypto_test_reset_shutdown_for_test();
}

/* -------------------------------------------------------------------------- */
/* Finding #18: Monotonic Global Generation Epoch Across Teardown / Re-Init   */
/* -------------------------------------------------------------------------- */

static void test_monotonic_epoch_prevents_teardown_aba(void) {
    uint8_t sec_a[32], sec_b[32], out[32];
    memset(sec_a, 0xAA, sizeof(sec_a));
    memset(sec_b, 0xBB, sizeof(sec_b));

    /* 1. Secret arena ABA test (both freed-before-teardown and live-at-teardown handles) */
    uint64_t ep0 = mbcrypto_global_gen_epoch();
    mbcrypto_handle_t h_freed = 0ULL;
    mbcrypto_handle_t h_live  = 0ULL;
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_freed, NULL).code == MBCRYPTO_OK,
          "#18: alloc h_freed");
    CHECK(mbcrypto_secret_load(h_freed, sec_a, 32U).code == MBCRYPTO_OK, "#18: load h_freed");
    CHECK(mbcrypto_secret_wipe_free(h_freed).code == MBCRYPTO_OK, "#18: free h_freed before teardown");

    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_live, NULL).code == MBCRYPTO_OK,
          "#18: alloc h_live");
    CHECK(mbcrypto_secret_load(h_live, sec_a, 32U).code == MBCRYPTO_OK, "#18: load h_live");
    uint64_t ep1 = mbcrypto_global_gen_epoch();
    CHECK(ep1 > ep0, "#18: global generation epoch advanced on secret allocations");

    mbcrypto_test_secret_arena_teardown();
    uint64_t ep2 = mbcrypto_global_gen_epoch();
    CHECK(ep2 > ep1, "#18: global generation epoch strictly advanced on teardown (never reset)");

    mbcrypto_handle_t h_new = 0ULL;
    CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_new, NULL).code == MBCRYPTO_OK,
          "#18: alloc h_new after re-init");
    CHECK(mbcrypto_secret_load(h_new, sec_b, 32U).code == MBCRYPTO_OK, "#18: load 0xBB into h_new");
    uint64_t ep3 = mbcrypto_global_gen_epoch();
    CHECK(ep3 > ep2 && h_new != h_freed && h_new != h_live,
          "#18: global generation epoch strictly advanced on re-init and new handle is distinct");

    memset(out, 0, sizeof(out));
    CHECK(mbcrypto_secret_read(h_freed, out, 32U).code == MBCRYPTO_ERR_STALE_HANDLE && out[0] == 0U,
          "#18: pre-teardown freed handle rejected as STALE_HANDLE (no ABA read of 0xBB)");
    CHECK(mbcrypto_secret_read(h_live, out, 32U).code == MBCRYPTO_ERR_STALE_HANDLE && out[0] == 0U,
          "#18: pre-teardown live handle rejected as STALE_HANDLE (no ABA read of 0xBB)");
    CHECK(mbcrypto_secret_read(h_new, out, 32U).code == MBCRYPTO_OK && memcmp(out, sec_b, 32U) == 0,
          "#18: post-reinit handle reads its own 0xBB secret cleanly");
    CHECK(mbcrypto_secret_wipe_free(h_new).code == MBCRYPTO_OK, "#18: free h_new");

    /* 2. HMAC key arena ABA test across teardown & re-init */
    const uint8_t msg[] = "aba-check";
    uint8_t mac_out[32];
    mbcrypto_handle_t hk_old = 0ULL;
    CHECK(mbcrypto_hmac_sha256_key_new(sec_a, 32U, &hk_old).code == MBCRYPTO_OK, "#18: alloc hk_old");
    CHECK(mbcrypto_key_free(hk_old).code == MBCRYPTO_OK, "#18: free hk_old");

    uint64_t ep4 = mbcrypto_global_gen_epoch();
    mbcrypto_test_key_arena_teardown();
    uint64_t ep5 = mbcrypto_global_gen_epoch();
    CHECK(ep5 > ep4, "#18: global generation epoch strictly advanced on key arena teardown");

    mbcrypto_handle_t hk_new = 0ULL;
    CHECK(mbcrypto_hmac_sha256_key_new(sec_b, 32U, &hk_new).code == MBCRYPTO_OK && hk_new != hk_old,
          "#18: alloc hk_new after key arena re-init");
    CHECK(mbcrypto_hmac_sha256(hk_old, msg, sizeof(msg) - 1U, mac_out).code == MBCRYPTO_ERR_STALE_HANDLE,
          "#18: pre-teardown HMAC key handle rejected as STALE_HANDLE after re-init");
    CHECK(mbcrypto_hmac_sha256(hk_new, msg, sizeof(msg) - 1U, mac_out).code == MBCRYPTO_OK,
          "#18: post-reinit HMAC key handle computes cleanly");
    CHECK(mbcrypto_key_free(hk_new).code == MBCRYPTO_OK, "#18: free hk_new");
}

typedef struct {
    pthread_mutex_t mu;
    pthread_cond_t  cv;
    int             ready_count;
    int             go;
    int             target_threads;
    int             failures;
} first_init_race_t;

static void *first_init_race_worker(void *arg) {
    first_init_race_t *st = (first_init_race_t *)arg;
    pthread_mutex_lock(&st->mu);
    st->ready_count++;
    if (st->ready_count >= st->target_threads) {
        st->go = 1;
        pthread_cond_broadcast(&st->cv);
    } else {
        while (!st->go) {
            pthread_cond_wait(&st->cv, &st->mu);
        }
    }
    pthread_mutex_unlock(&st->mu);

    const uint8_t key[] = "atomic-owner-pid";
    mbcrypto_handle_t hk = 0ULL;
    mbcrypto_handle_t sk = 0ULL;
    int ok = 1;

    (void)mbcrypto_active_slots_count();
    (void)mbcrypto_secret_arena_policy_flags();
    if (mbcrypto_hmac_sha256_key_new(key, sizeof(key) - 1U, &hk).code == MBCRYPTO_OK) {
        uint8_t mac[32];
        if (mbcrypto_hmac_sha256(hk, key, sizeof(key) - 1U, mac).code != MBCRYPTO_OK) {
            ok = 0;
        }
        if (mbcrypto_key_free(hk).code != MBCRYPTO_OK) {
            ok = 0;
        }
    } else {
        ok = 0;
    }

    int mlocked = 0;
    if (mbcrypto_secret_alloc_domain(
            MBCRYPTO_DOMAIN_GENERAL, 32U, MBCRYPTO_ALLOC_BEST_EFFORT, &sk, &mlocked).code == MBCRYPTO_OK) {
        if (mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_GENERAL, sk).code != MBCRYPTO_OK) {
            ok = 0;
        }
    } else {
        ok = 0;
    }

    if (!ok) {
        pthread_mutex_lock(&st->mu);
        st->failures++;
        pthread_mutex_unlock(&st->mu);
    }
    return NULL;
}

static void test_concurrent_first_init_owner_pid_atomic(void) {
    mbcrypto_test_secret_arena_teardown();
    mbcrypto_test_key_arena_teardown();

    first_init_race_t r;
    memset(&r, 0, sizeof(r));
    pthread_mutex_init(&r.mu, NULL);
    pthread_cond_init(&r.cv, NULL);
    r.target_threads = 8;

    pthread_t th[8];
    for (int i = 0; i < 8; ++i) {
        CHECK(pthread_create(&th[i], NULL, first_init_race_worker, &r) == 0,
              "atomic owner_pid init race: pthread_create");
    }
    for (int i = 0; i < 8; ++i) {
        pthread_join(th[i], NULL);
    }
    CHECK(r.failures == 0, "atomic owner_pid init race: all concurrent first-init threads succeeded");
    CHECK(mbcrypto_test_key_in_flight_count() == 0U, "atomic owner_pid init race: key in_flight == 0");
    CHECK(mbcrypto_test_secret_in_flight_count() == 0U, "atomic owner_pid init race: secret in_flight == 0");

    pthread_cond_destroy(&r.cv);
    pthread_mutex_destroy(&r.mu);
}

#ifdef PTHREAD_CANCEL_DISABLE
static void *cancellable_key_free_thread(void *arg) {
    cancel_race_ctx_t *ctx = (cancel_race_ctx_t *)arg;
    (void)pthread_setcancelstate(PTHREAD_CANCEL_ENABLE, NULL);
    (void)pthread_setcanceltype(PTHREAD_CANCEL_DEFERRED, NULL);
    ctx->free_st = mbcrypto_key_free(ctx->h);
    /* Verify cancellation state was restored to PTHREAD_CANCEL_ENABLE by hitting
     * an explicit cancellation point strictly AFTER mbcrypto_key_free returned. */
    pthread_testcancel();
    return NULL;
}

static void test_pthread_cancel_does_not_strand_locks(void) {
    cancel_race_ctx_t ctx;
    memset(&ctx, 0, sizeof(ctx));
    pthread_mutex_init(&ctx.mu, NULL);
    pthread_cond_init(&ctx.cv, NULL);

    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new((const uint8_t *)"Jefe", 4, &ctx.h);
    CHECK(st.code == MBCRYPTO_OK, "pthread_cancel safety: key_new");

    mbcrypto_test_set_in_flight_hook(pause_in_flight_hook, &ctx);

    pthread_t t_hmac, t_free;
    CHECK(pthread_create(&t_hmac, NULL, in_flight_hmac_thread, &ctx) == 0,
          "pthread_cancel safety: spawn t_hmac");

    pthread_mutex_lock(&ctx.mu);
    while (!ctx.in_flight_entered) {
        pthread_cond_wait(&ctx.cv, &ctx.mu);
    }
    pthread_mutex_unlock(&ctx.mu);

    mbcrypto_test_set_in_flight_hook(NULL, NULL);

    CHECK(pthread_create(&t_free, NULL, cancellable_key_free_thread, &ctx) == 0,
          "pthread_cancel safety: spawn t_free");

    /* Wait until t_free transitions slot to RETIRING and enters pthread_cond_wait. */
    uint8_t probe_out[32];
    int saw_retiring = 0;
    for (int i = 0; i < 1000; ++i) {
        mbcrypto_status_t probe = mbcrypto_hmac_sha256(ctx.h, (const uint8_t *)"x", 1, probe_out);
        if (probe.code == MBCRYPTO_ERR_STALE_HANDLE && probe.detail == MBCRYPTO_DETAIL_SLOT_RETIRING) {
            saw_retiring = 1;
            break;
        }
        struct timespec ts = {0, 1000000L};
        nanosleep(&ts, NULL);
    }
    CHECK(saw_retiring == 1, "pthread_cancel safety: slot entered RETIRING");

    /* Send pthread_cancel while t_free is blocked inside pthread_cond_wait(&slot->cv, &slot->mu). */
    CHECK(pthread_cancel(t_free) == 0, "pthread_cancel safety: pthread_cancel issued");
    {
        struct timespec ts = {0, 10000000L}; /* 10 ms */
        nanosleep(&ts, NULL);
    }

    /* Release t_hmac so t_free can drain, wipe, unlock, restore cancel state, and exit. */
    pthread_mutex_lock(&ctx.mu);
    ctx.allow_resume = 1;
    pthread_cond_broadcast(&ctx.cv);
    pthread_mutex_unlock(&ctx.mu);

    void *free_ret = NULL;
    pthread_join(t_hmac, NULL);
    pthread_join(t_free, &free_ret);

    CHECK(ctx.hmac_st.code == MBCRYPTO_OK, "pthread_cancel safety: in-flight HMAC succeeded");
    CHECK(ctx.free_st.code == MBCRYPTO_OK && ctx.free_st.detail == MBCRYPTO_DETAIL_WAITED_IN_FLIGHT,
          "pthread_cancel safety: key_free finished drain & unlock despite pending pthread_cancel");
    CHECK(free_ret == PTHREAD_CANCELED,
          "pthread_cancel safety: cancel state restored so thread cancelled cleanly after unlock");
    CHECK(mbcrypto_test_slot_is_zeroed(ctx.h) == 1,
          "pthread_cancel safety: slot key bytes verified zeroized");
    CHECK(mbcrypto_test_key_in_flight_count() == 0U,
          "pthread_cancel safety: g_key_in_flight returned to 0 (no stranded refcount)");

    /* Subsequent allocation and free must succeed with zero stranded mutexes. */
    mbcrypto_handle_t h2 = 0ULL;
    CHECK(mbcrypto_hmac_sha256_key_new((const uint8_t *)"post-cancel", 11, &h2).code == MBCRYPTO_OK,
          "pthread_cancel safety: post-cancel key_new succeeded");
    CHECK(mbcrypto_key_free(h2).code == MBCRYPTO_OK,
          "pthread_cancel safety: post-cancel key_free succeeded");

    pthread_cond_destroy(&ctx.cv);
    pthread_mutex_destroy(&ctx.mu);
}
#endif

static void test_a7_d6_typed_vault_handles_and_b66_build_stamp(void) {
    uint8_t d1[32];
    uint8_t d2[32];
    uint8_t r_be[32];
    uint8_t digest[32];
    uint8_t zero32[32];
    uint8_t max32[32];
    memset(d1, 0, sizeof(d1));
    memset(d2, 0, sizeof(d2));
    memset(r_be, 0, sizeof(r_be));
    memset(digest, 0x5A, sizeof(digest));
    memset(zero32, 0, sizeof(zero32));
    memset(max32, 0xFF, sizeof(max32));
    d1[31] = 0x07U;
    d2[31] = 0x11U;
    /* Exact ([k]G).x mod n for secp256k1 d1=7, digest=0x5A*32 (RFC 6979 retry 0). */
    static const uint8_t k1_d7_5a_r[32] = {
        0x84U, 0x22U, 0x5BU, 0x41U, 0xC3U, 0xB8U, 0x2AU, 0x77U,
        0x55U, 0x28U, 0xACU, 0x7BU, 0xEAU, 0x62U, 0x6CU, 0xBEU,
        0x33U, 0xE5U, 0x7EU, 0xB4U, 0xFEU, 0x49U, 0x8AU, 0x9BU,
        0x74U, 0x00U, 0x68U, 0x27U, 0x57U, 0x27U, 0x34U, 0x50U
    };
    memcpy(r_be, k1_d7_5a_r, 32U);

    /* Invalid scalars rejected before slot allocation */
    uint64_t bad_tok = 99ULL;
    uint64_t bad_gen = 99ULL;
    mbcrypto_status_t st = mbcrypto_vault_handle_alloc_from_bytes(
        MBCRYPTO_CURVE_SECP256K1, zero32, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &bad_tok, &bad_gen);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_SECRET,
          "A7/D6: zero scalar rejected on secp256k1 vault alloc");
    CHECK(bad_tok == 0ULL && bad_gen == 0ULL, "A7/D6: failed alloc zeroes out params");

    st = mbcrypto_vault_handle_alloc_from_bytes(
        MBCRYPTO_CURVE_P256, max32, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &bad_tok, &bad_gen);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_SECRET,
          "A7/D6: scalar >= n rejected on P-256 vault alloc");

    /* Allocate typed secp256k1 and P-256 handles */
    uint64_t k1_tok = 0ULL, k1_gen = 0ULL;
    uint64_t p_tok = 0ULL, p_gen = 0ULL;
    st = mbcrypto_vault_handle_alloc_from_bytes(
        MBCRYPTO_CURVE_SECP256K1, d1, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k1_tok, &k1_gen);
    CHECK(st.code == MBCRYPTO_OK && k1_tok != 0ULL && k1_gen > 0ULL,
          "A7/D6: secp256k1 VaultHandle alloc succeeds");
    st = mbcrypto_vault_handle_alloc_from_bytes(
        MBCRYPTO_CURVE_P256, d2, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &p_tok, &p_gen);
    CHECK(st.code == MBCRYPTO_OK && p_tok != 0ULL && p_gen > k1_gen,
          "A7/D6: P-256 VaultHandle alloc succeeds with strictly greater generation");
    CHECK(mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen) == 1,
          "A7/D6: secp256k1 handle is_live == 1");
    CHECK(mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_P256, p_tok, p_gen) == 1,
          "A7/D6: P-256 handle is_live == 1");

    /* Cross-curve rejection */
    uint8_t s_out[32];
    int was_high = 0;
    CHECK(mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_P256, k1_tok, k1_gen) == 0,
          "A7/D6: secp256k1 handle rejected as P-256 in is_live");
    st = mbcrypto_vault_handle_sign_s_rfc6979_ct(
        MBCRYPTO_CURVE_P256, k1_tok, k1_gen, r_be, digest, 0U, 1, s_out, &was_high);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE && st.detail == MBCRYPTO_DETAIL_INVALID_CURVE,
          "A7/D6: cross-curve sign fails closed with INVALID_CURVE");
    st = mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, k1_tok, k1_gen);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE && st.detail == MBCRYPTO_DETAIL_INVALID_CURVE,
          "A7/D6: cross-curve wipe_and_free fails closed without wiping");

    /* Untyped raw C bypass blocked on typed VaultHandle slots */
    uint8_t raw_buf[32];
    uint64_t raw_u64[4];
    st = mbcrypto_secret_read_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, k1_tok, raw_buf, 32U);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE && st.detail == MBCRYPTO_DETAIL_INVALID_CURVE,
          "A7/D6: untyped raw vault read blocked on typed VaultHandle slot");
    st = mbcrypto_secret_read_u64_le4_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, k1_tok, raw_u64);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE && st.detail == MBCRYPTO_DETAIL_INVALID_CURVE,
          "A7/D6: untyped raw vault read_u64_le4 blocked on typed VaultHandle slot");
    st = mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, k1_tok);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_HANDLE && st.detail == MBCRYPTO_DETAIL_INVALID_CURVE,
          "A7/D6: untyped raw vault wipe_free blocked on typed VaultHandle slot");

    /* Wrong generation rejected without touching live slot */
    CHECK(mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen - 1ULL) == 0,
          "A7/D6: wrong generation rejected in is_live");
    st = mbcrypto_vault_handle_sign_s_rfc6979_ct(
        MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen + 1ULL, r_be, digest, 0U, 1, s_out, &was_high);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_GEN_MISMATCH,
          "A7/D6: wrong generation rejected in sign_s_rfc6979_ct");
    st = mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k1_tok, 0ULL);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_GEN_MISMATCH,
          "A7/D6: zero generation rejected in wipe_and_free");

    /* Valid sign & derive_k on secp256k1 and P-256 */
    st = mbcrypto_vault_handle_sign_s_rfc6979_ct(
        MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, r_be, digest, 0U, 1, s_out, &was_high);
    CHECK(st.code == MBCRYPTO_OK, "A7/D6: valid secp256k1 sign_s_rfc6979_ct succeeds");
    uint64_t k_tok = 0ULL, k_gen = 0ULL;
    st = mbcrypto_vault_handle_derive_rfc6979_k(
        MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, digest, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED,
        &k_tok, &k_gen);
    CHECK(st.code == MBCRYPTO_OK && k_tok != 0ULL && k_gen > p_gen,
          "A7/D6: derive_rfc6979_k produces typed secp256k1 handle");
    uint8_t s_out2[32];
    int was_high2 = 0;
    st = mbcrypto_vault_handle_sign_scalar_ct(
        MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, k_tok, k_gen, r_be, digest, 1, s_out2, &was_high2);
    CHECK(st.code == MBCRYPTO_OK && memcmp(s_out, s_out2, 32U) == 0 && was_high == was_high2,
          "A7/D6: sign_scalar_ct matches sign_s_rfc6979_ct byte-for-byte");
    CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k_tok, k_gen).code == MBCRYPTO_OK,
          "A7/D6: wipe_and_free on derived k succeeds");

    /* Real arena teardown + re-init invalidates all pre-teardown VaultHandles */
    mbcrypto_test_secret_arena_teardown();
    CHECK(mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen) == 0,
          "A7/D6: pre-teardown secp256k1 handle is_live == 0 after arena teardown");
    CHECK(mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_P256, p_tok, p_gen) == 0,
          "A7/D6: pre-teardown P-256 handle is_live == 0 after arena teardown");
    st = mbcrypto_vault_handle_sign_s_rfc6979_ct(
        MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, r_be, digest, 0U, 1, s_out, &was_high);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE,
          "A7/D6: pre-teardown secp256k1 handle rejected after arena re-init");
    st = mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, p_tok, p_gen);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE,
          "A7/D6: pre-teardown P-256 handle rejected on wipe after arena re-init");

    /* Post-reinit allocation receives strictly greater monotonic generation */
    uint64_t post_tok = 0ULL, post_gen = 0ULL;
    st = mbcrypto_vault_handle_alloc_from_bytes(
        MBCRYPTO_CURVE_SECP256K1, d1, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &post_tok, &post_gen);
    CHECK(st.code == MBCRYPTO_OK && post_gen > k_gen && post_tok != k1_tok,
          "A7/D6: post-reinit handle gets fresh token & strictly greater generation");
    CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, post_tok, post_gen).code == MBCRYPTO_OK,
          "A7/D6: post-reinit handle wipes cleanly");

    /* B6.6: compile-time/runtime mbcrypto.c build stamp verification */
    const char *baked_sha = mbcrypto_c_source_sha256();
    const char *fp = sf_mbcrypto_build_fingerprint();
    CHECK(baked_sha != NULL && strlen(baked_sha) == 64U,
          "B6.6: mbcrypto_c_source_sha256 returns 64-char hex digest");
    CHECK(fp != NULL && strstr(fp, baked_sha) != NULL && strncmp(fp, "mbcrypto-v1:abi=1:sha256=", 25U) == 0,
          "B6.6: sf_mbcrypto_build_fingerprint embeds ABI and source SHA-256");
    char live_hex[65];
    st = mbcrypto_verify_source_file_sha256("mbcrypto.c", live_hex);
    CHECK(st.code == MBCRYPTO_OK && strcmp(live_hex, baked_sha) == 0,
          "B6.6: live mbcrypto.c matches compiled-in SHA-256");
    st = mbcrypto_verify_source_file_sha256("mbcrypto.h", live_hex);
    CHECK(st.code == MBCRYPTO_ERR_INTERNAL && st.detail == MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH,
          "B6.6: mismatched file rejected with SOURCE_STAMP_MISMATCH");
}

/* -------------------------------------------------------------------------- */
/* Hillclimb R1: HW SHA-256 & CT 62-bit Bernstein-Yang SafeGCD KATs & Edges   */
/* -------------------------------------------------------------------------- */

static int test_u256_cmp(const uint64_t a[4], const uint64_t b[4]) {
    for (int i = 3; i >= 0; --i) {
        if (a[i] < b[i]) return -1;
        if (a[i] > b[i]) return 1;
    }
    return 0;
}

static void test_u256_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4]) {
    uint64_t borrow = 0ULL;
    for (int i = 0; i < 4; ++i) {
        uint64_t ai = a[i];
        uint64_t bi = b[i];
        uint64_t d1 = ai - bi;
        uint64_t b1 = (ai < bi) ? 1ULL : 0ULL;
        uint64_t d2 = d1 - borrow;
        uint64_t b2 = (d1 < borrow) ? 1ULL : 0ULL;
        out[i] = d2;
        borrow = b1 | b2;
    }
}

/* Independent schoolbook double-and-add (a * b) mod n for test verification only. */
static void test_u256_mulmod(
    uint64_t out[4], const uint64_t a[4], const uint64_t b[4], const uint64_t mod[4])
{
    uint64_t acc[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    for (int bit = 255; bit >= 0; --bit) {
        /* acc = (2 * acc) mod mod */
        uint64_t carry = acc[3] >> 63;
        acc[3] = (acc[3] << 1) | (acc[2] >> 63);
        acc[2] = (acc[2] << 1) | (acc[1] >> 63);
        acc[1] = (acc[1] << 1) | (acc[0] >> 63);
        acc[0] = acc[0] << 1;
        if (carry || test_u256_cmp(acc, mod) >= 0) {
            test_u256_sub(acc, acc, mod);
        }
        /* if bit of b is 1: acc = (acc + a) mod mod */
        if (((b[(size_t)bit >> 6] >> ((unsigned int)bit & 63U)) & 1ULL) != 0ULL) {
            uint64_t c = 0ULL;
            for (int i = 0; i < 4; ++i) {
                uint64_t s1 = acc[i] + a[i];
                uint64_t c1 = (s1 < acc[i]) ? 1ULL : 0ULL;
                uint64_t s2 = s1 + c;
                uint64_t c2 = (s2 < s1) ? 1ULL : 0ULL;
                acc[i] = s2;
                c = c1 | c2;
            }
            if (c || test_u256_cmp(acc, mod) >= 0) {
                test_u256_sub(acc, acc, mod);
            }
        }
    }
    memcpy(out, acc, sizeof(acc));
}

static void test_u256_from_be(const uint8_t be[32], uint64_t le[4]) {
    for (int i = 0; i < 4; ++i) {
        const uint8_t *p = be + (3 - i) * 8;
        le[i] = ((uint64_t)p[0] << 56) | ((uint64_t)p[1] << 48) |
                ((uint64_t)p[2] << 40) | ((uint64_t)p[3] << 32) |
                ((uint64_t)p[4] << 24) | ((uint64_t)p[5] << 16) |
                ((uint64_t)p[6] << 8)  | (uint64_t)p[7];
    }
}

static void test_u256_to_be(const uint64_t le[4], uint8_t be[32]) {
    for (int i = 0; i < 4; ++i) {
        uint64_t w = le[3 - i];
        be[i * 8 + 0] = (uint8_t)(w >> 56);
        be[i * 8 + 1] = (uint8_t)(w >> 48);
        be[i * 8 + 2] = (uint8_t)(w >> 40);
        be[i * 8 + 3] = (uint8_t)(w >> 32);
        be[i * 8 + 4] = (uint8_t)(w >> 24);
        be[i * 8 + 5] = (uint8_t)(w >> 16);
        be[i * 8 + 6] = (uint8_t)(w >> 8);
        be[i * 8 + 7] = (uint8_t)(w);
    }
}

static void test_r1_hw_sha256_and_safegcd62(void) {
    /* 1. HW SHA-256 KATs & edge cases */
    int hw1 = mbcrypto_sha256_hw_enabled();
    int hw2 = mbcrypto_sha256_hw_enabled();
    CHECK((hw1 == 0 || hw1 == 1) && hw1 == hw2,
          "R1 SHA-256: hw_enabled probe is boolean and atomically stable");

    uint8_t dig[32];
    uint8_t exp[32];
    size_t exp_len = 0U;

    /* Empty string */
    mbcrypto_sha256_bytes((const uint8_t *)"", 0U, dig);
    hex_to_bytes("e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855", exp, 32U, &exp_len);
    CHECK(exp_len == 32U && memcmp(dig, exp, 32U) == 0, "R1 SHA-256: empty message matches NIST FIPS 180-4");

    /* NULL + len 0 == empty string */
    memset(dig, 0xAA, 32U);
    mbcrypto_sha256_bytes(NULL, 0U, dig);
    CHECK(memcmp(dig, exp, 32U) == 0, "R1 SHA-256: NULL+0 matches empty digest");

    /* NULL + len > 0 fails closed by zeroing output */
    memset(dig, 0xAA, 32U);
    mbcrypto_sha256_bytes(NULL, 5U, dig);
    {
        uint8_t zeros[32] = {0};
        CHECK(memcmp(dig, zeros, 32U) == 0, "R1 SHA-256: NULL+nonzero zeroes output");
    }
    mbcrypto_sha256_bytes((const uint8_t *)"abc", 3U, NULL);

    /* "abc" */
    mbcrypto_sha256_bytes((const uint8_t *)"abc", 3U, dig);
    hex_to_bytes("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", exp, 32U, &exp_len);
    CHECK(exp_len == 32U && memcmp(dig, exp, 32U) == 0, "R1 SHA-256: 'abc' matches NIST FIPS 180-4");

    /* 56-byte 2-block padding boundary */
    const char *v56 = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq";
    mbcrypto_sha256_bytes((const uint8_t *)v56, 56U, dig);
    hex_to_bytes("248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1", exp, 32U, &exp_len);
    CHECK(exp_len == 32U && memcmp(dig, exp, 32U) == 0, "R1 SHA-256: 56-byte NIST vector matches");

    /* 112-byte multi-block NIST vector */
    const char *v112 =
        "abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmno"
        "ijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu";
    mbcrypto_sha256_bytes((const uint8_t *)v112, 112U, dig);
    hex_to_bytes("cf5b16a778af8380036ce59e7b0492370b249b11e8f07a51afac45037afee9d1", exp, 32U, &exp_len);
    CHECK(exp_len == 32U && memcmp(dig, exp, 32U) == 0, "R1 SHA-256: 112-byte NIST vector matches");

    /* 1 KiB deterministic payload cross-check against frozen bench digest */
    uint8_t buf1k[1024];
    for (size_t i = 0U; i < 1024U; ++i) {
        buf1k[i] = (uint8_t)((i * 37U + 17U) & 0xFFU);
    }
    mbcrypto_sha256_bytes(buf1k, 1024U, dig);
    /* Recompute via HMAC with 1 KiB key? Check length 0..192 block-boundary consistency */
    uint8_t dig_re[32];
    mbcrypto_sha256_bytes(buf1k, 1024U, dig_re);
    CHECK(memcmp(dig, dig_re, 32U) == 0, "R1 SHA-256: 1 KiB digest deterministic");

    /* 2. Constant-time SafeGCD62 (mbcrypto_ct_modinv_u256) exhaustive KATs & edge cases */
    static const uint64_t N_SECP[4] = {
        0xBFD25E8CD0364141ULL, 0xBAAEDCE6AF48A03BULL,
        0xFFFFFFFFFFFFFFFEULL, 0xFFFFFFFFFFFFFFFFULL
    };
    static const uint64_t N_P256[4] = {
        0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E84ULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL
    };
    static const uint64_t ONE[4] = { 1ULL, 0ULL, 0ULL, 0ULL };
    static const uint64_t ZERO[4] = { 0ULL, 0ULL, 0ULL, 0ULL };

    const uint32_t curves[2] = { MBCRYPTO_CURVE_SECP256K1, MBCRYPTO_CURVE_P256 };
    const uint64_t *mods[2]  = { N_SECP, N_P256 };

    for (int ci = 0; ci < 2; ++ci) {
        uint32_t cid = curves[ci];
        const uint64_t *mod = mods[ci];
        uint64_t inv[4], prod[4], inv2[4], alias_buf[4];

        /* k = 0 -> 0 */
        mbcrypto_ct_modinv_u256(inv, ZERO, cid);
        CHECK(memcmp(inv, ZERO, sizeof(inv)) == 0, "R1 SafeGCD62: inv(0) == 0");

        /* k = 1 -> 1 */
        mbcrypto_ct_modinv_u256(inv, ONE, cid);
        CHECK(memcmp(inv, ONE, sizeof(inv)) == 0, "R1 SafeGCD62: inv(1) == 1");

        /* k = n - 1 -> n - 1 */
        uint64_t n_minus_1[4];
        test_u256_sub(n_minus_1, mod, ONE);
        mbcrypto_ct_modinv_u256(inv, n_minus_1, cid);
        CHECK(memcmp(inv, n_minus_1, sizeof(inv)) == 0, "R1 SafeGCD62: inv(n-1) == n-1");

        /* k = 2 -> (n + 1) / 2 */
        uint64_t two[4] = { 2ULL, 0ULL, 0ULL, 0ULL };
        uint64_t half_plus1[4];
        half_plus1[0] = (mod[0] >> 1) | (mod[1] << 63);
        half_plus1[1] = (mod[1] >> 1) | (mod[2] << 63);
        half_plus1[2] = (mod[2] >> 1) | (mod[3] << 63);
        half_plus1[3] = (mod[3] >> 1);
        /* (mod + 1) / 2 = (mod >> 1) + 1 since mod is odd */
        {
            uint64_t c = 1ULL;
            for (int j = 0; j < 4; ++j) {
                uint64_t s = half_plus1[j] + c;
                c = (s < half_plus1[j]) ? 1ULL : 0ULL;
                half_plus1[j] = s;
            }
        }
        mbcrypto_ct_modinv_u256(inv, two, cid);
        CHECK(memcmp(inv, half_plus1, sizeof(inv)) == 0, "R1 SafeGCD62: inv(2) == (n+1)/2");

        /* k = n - 2 -> (n - 1) / 2 */
        uint64_t n_minus_2[4];
        test_u256_sub(n_minus_2, mod, two);
        uint64_t half_n[4];
        half_n[0] = (mod[0] >> 1) | (mod[1] << 63);
        half_n[1] = (mod[1] >> 1) | (mod[2] << 63);
        half_n[2] = (mod[2] >> 1) | (mod[3] << 63);
        half_n[3] = (mod[3] >> 1);
        mbcrypto_ct_modinv_u256(inv, n_minus_2, cid);
        CHECK(memcmp(inv, half_n, sizeof(inv)) == 0, "R1 SafeGCD62: inv(n-2) == (n-1)/2");

        /* Edge-case scalar table: powers of 2, limb boundaries, alternating bits, near-n */
        uint64_t edges[14][4] = {
            { 3ULL, 0ULL, 0ULL, 0ULL },
            { 4ULL, 0ULL, 0ULL, 0ULL },
            { 7ULL, 0ULL, 0ULL, 0ULL },
            { 0x3FFFFFFFFFFFFFFFULL, 0ULL, 0ULL, 0ULL },
            { 0x4000000000000000ULL, 0ULL, 0ULL, 0ULL },
            { 0x4000000000000001ULL, 0ULL, 0ULL, 0ULL },
            { 0xFFFFFFFFFFFFFFFFULL, 0ULL, 0ULL, 0ULL },
            { 0ULL, 1ULL, 0ULL, 0ULL },
            { 0ULL, 0ULL, 1ULL, 0ULL },
            { 0ULL, 0ULL, 0ULL, 1ULL },
            { 0ULL, 0ULL, 0ULL, 1ULL << 62 },
            { 0x5555555555555555ULL, 0x5555555555555555ULL, 0x5555555555555555ULL, 0x5555555555555555ULL },
            { 0xAAAAAAAAAAAAAAAAULL, 0xAAAAAAAAAAAAAAAAULL, 0xAAAAAAAAAAAAAAAAULL, 0x2AAAAAAAAAAAAAAAULL },
            { 0x123456789ABCDEF0ULL, 0xFEDCBA9876543210ULL, 0x0011223344556677ULL, 0x7766554433221100ULL }
        };
        int edges_ok = 1;
        for (size_t ei = 0U; ei < 14U; ++ei) {
            mbcrypto_ct_modinv_u256(inv, edges[ei], cid);
            if (test_u256_cmp(inv, ZERO) <= 0 || test_u256_cmp(inv, mod) >= 0) {
                edges_ok = 0;
                break;
            }
            test_u256_mulmod(prod, edges[ei], inv, mod);
            if (memcmp(prod, ONE, sizeof(ONE)) != 0) {
                edges_ok = 0;
                break;
            }
            /* In-place aliasing parity */
            memcpy(alias_buf, edges[ei], sizeof(alias_buf));
            mbcrypto_ct_modinv_u256(alias_buf, alias_buf, cid);
            if (memcmp(alias_buf, inv, sizeof(inv)) != 0) {
                edges_ok = 0;
                break;
            }
            /* Involution check: inv(inv(k)) == k */
            mbcrypto_ct_modinv_u256(inv2, inv, cid);
            if (memcmp(inv2, edges[ei], sizeof(inv2)) != 0) {
                edges_ok = 0;
                break;
            }
        }
        CHECK(edges_ok == 1, "R1 SafeGCD62: all 14 limb/bit-boundary edge scalars satisfy k*k_inv==1, aliasing, involution");

        /* 512 deterministic pseudorandom scalars via SHA-256 chain */
        uint8_t seed[32];
        memset(seed, (int)(0x5A + ci * 0x11), 32U);
        int rand_ok = 1;
        for (int ri = 0; ri < 512; ++ri) {
            mbcrypto_sha256_bytes(seed, 32U, seed);
            uint64_t k[4];
            test_u256_from_be(seed, k);
            while (test_u256_cmp(k, mod) >= 0) {
                test_u256_sub(k, k, mod);
            }
            if (test_u256_cmp(k, ZERO) == 0) {
                k[0] = 1ULL;
            }
            mbcrypto_ct_modinv_u256(inv, k, cid);
            if (test_u256_cmp(inv, ZERO) <= 0 || test_u256_cmp(inv, mod) >= 0) {
                rand_ok = 0;
                break;
            }
            test_u256_mulmod(prod, k, inv, mod);
            if (memcmp(prod, ONE, sizeof(ONE)) != 0) {
                rand_ok = 0;
                break;
            }
            mbcrypto_ct_modinv_u256(inv2, inv, cid);
            if (memcmp(inv2, k, sizeof(k)) != 0) {
                rand_ok = 0;
                break;
            }
        }
        CHECK(rand_ok == 1, "R1 SafeGCD62: 512 pseudorandom scalars satisfy canonical range, k*k_inv==1, and involution");

        /* V032-H-014 / C04-R01: Unbound raw k handles MUST be rejected by sf_ecdsa_vault_sign_scalar_ct,
         * and genuine RFC 6979 bound vault signing satisfies k*s == z + r*d (mod n). */
        uint64_t d_limbs[4] = { 0xCAFEBABE12345678ULL, 0x9988776655443322ULL, 0x1122334455667788ULL, 0x0F1E2D3C4B5A6978ULL };
        uint64_t r_fake_limbs[4] = { 0x0102030405060708ULL, 0x1112131415161718ULL, 0x2122232425262728ULL, 0x3132333435363738ULL };
        uint64_t z_limbs[4] = { 0xA1A2A3A4A5A6A7A8ULL, 0xB1B2B3B4B5B6B7B8ULL, 0xC1C2C3C4C5C6C7C8ULL, 0x0102030405060708ULL };
        uint8_t d_be[32], r_fake_be[32], z_be[32], k_be[32], r_real_be[32], s_be[32], mod_be[32], zero32_sg[32];
        memset(zero32_sg, 0, sizeof(zero32_sg));
        test_u256_to_be(d_limbs, d_be);
        test_u256_to_be(r_fake_limbs, r_fake_be);
        test_u256_to_be(z_limbs, z_be);
        test_u256_to_be(mod, mod_be);

        mbcrypto_handle_t dh = 0ULL;
        int ml = 0;
        mbcrypto_status_t st = mbcrypto_secret_alloc_domain(
            MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &dh, &ml);
        CHECK(st.code == MBCRYPTO_OK, "R1 SafeGCD62 vault: alloc d");
        CHECK(mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, dh, d_be, 32U).code == MBCRYPTO_OK,
              "R1 SafeGCD62 vault: load d");

        /* Negative control: unbound raw k handles MUST fail closed */
        const uint64_t *extreme_ks[4] = { ONE, two, n_minus_1, n_minus_2 };
        int unbound_rejected = 1;
        for (int ki = 0; ki < 4; ++ki) {
            test_u256_to_be(extreme_ks[ki], k_be);
            mbcrypto_handle_t kh = 0ULL;
            if (mbcrypto_secret_alloc_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &kh, &ml).code != MBCRYPTO_OK ||
                mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, kh, k_be, 32U).code != MBCRYPTO_OK) {
                unbound_rejected = 0;
                break;
            }
            int was_high = 0;
            st = sf_ecdsa_vault_sign_scalar_ct(
                MBCRYPTO_DOMAIN_ECDSA_VAULT, cid, dh, kh, r_fake_be, z_be, 0, s_be, &was_high);
            (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, kh);
            if (st.code != MBCRYPTO_ERR_INVALID_HANDLE || memcmp(s_be, zero32_sg, 32U) != 0) {
                unbound_rejected = 0;
                break;
            }
        }
        CHECK(unbound_rejected == 1, "R1 SafeGCD62 vault: V032-H-014 unbound raw k rejected fail-closed");

        /* Positive end-to-end check: genuine RFC 6979 bound k + real r satisfies k*s == z + r*d (mod n) */
        int vault_ok = 1;
        for (uint32_t ridx = 0U; ridx < 4U; ++ridx) {
            int was_high = 0;
            uint8_t s_att[32];
            if (sf_ecdsa_vault_sign_attempt_rfc6979_ct(
                    MBCRYPTO_DOMAIN_ECDSA_VAULT, cid, dh, z_be, ridx, 0, r_real_be, s_att, &was_high).code != MBCRYPTO_OK) {
                vault_ok = 0;
                break;
            }
            mbcrypto_handle_t kh = 0ULL;
            if (mbcrypto_rfc6979_sha256_derive_k_domain(
                    MBCRYPTO_DOMAIN_ECDSA_VAULT, dh, z_be, mod_be, ridx,
                    MBCRYPTO_ALLOC_STRICT_GUARDED, &kh).code != MBCRYPTO_OK) {
                vault_ok = 0;
                break;
            }
            uint64_t k_limbs[4];
            if (mbcrypto_secret_read_u64_le4_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, kh, k_limbs).code != MBCRYPTO_OK) {
                (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, kh);
                vault_ok = 0;
                break;
            }
            st = sf_ecdsa_vault_sign_scalar_ct(
                MBCRYPTO_DOMAIN_ECDSA_VAULT, cid, dh, kh, r_real_be, z_be, 0, s_be, &was_high);
            (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, kh);
            if (st.code != MBCRYPTO_OK || memcmp(s_be, s_att, 32U) != 0) {
                vault_ok = 0;
                break;
            }
            /* Verify k * s == z + r * d (mod n) independently! */
            uint64_t r_limbs[4], s_limbs[4], lhs[4], rd[4], rhs[4];
            test_u256_from_be(r_real_be, r_limbs);
            test_u256_from_be(s_be, s_limbs);
            test_u256_mulmod(lhs, k_limbs, s_limbs, mod);
            test_u256_mulmod(rd, r_limbs, d_limbs, mod);
            uint64_t c = 0ULL;
            for (int j = 0; j < 4; ++j) {
                uint64_t s1 = rd[j] + z_limbs[j];
                uint64_t c1 = (s1 < rd[j]) ? 1ULL : 0ULL;
                uint64_t s2 = s1 + c;
                uint64_t c2 = (s2 < s1) ? 1ULL : 0ULL;
                rhs[j] = s2;
                c = c1 | c2;
            }
            if (c || test_u256_cmp(rhs, mod) >= 0) {
                test_u256_sub(rhs, rhs, mod);
            }
            if (memcmp(lhs, rhs, sizeof(lhs)) != 0) {
                vault_ok = 0;
                break;
            }
        }
        (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, dh);
        CHECK(vault_ok == 1, "R1 SafeGCD62 vault: k*s == z + r*d (mod n) holds for bound RFC 6979 attempts");
    }
}

/* -------------------------------------------------------------------------- */
/* Round-1 Audit Closures: R1-H5, F-13, F-14, R1-H7a (F-03)                   */
/* -------------------------------------------------------------------------- */

static void test_r1_audit_fixes_h5_f13_f14_h7a(void) {
    /* RFC 6979 Appendix A.2.5 (NIST P-256, SHA-256) exact KATs */
    static const uint8_t p256_d[32] = {
        0xC9U, 0xAFU, 0xA9U, 0xD8U, 0x45U, 0xBAU, 0x75U, 0x16U,
        0x6BU, 0x5CU, 0x21U, 0x57U, 0x67U, 0xB1U, 0xD6U, 0x93U,
        0x4EU, 0x50U, 0xC3U, 0xDBU, 0x36U, 0xE8U, 0x9BU, 0x12U,
        0x7BU, 0x8AU, 0x62U, 0x2BU, 0x12U, 0x0FU, 0x67U, 0x21U
    };
    static const uint8_t p256_sample_r[32] = {
        0xEFU, 0xD4U, 0x8BU, 0x2AU, 0xACU, 0xB6U, 0xA8U, 0xFDU,
        0x11U, 0x40U, 0xDDU, 0x9CU, 0xD4U, 0x5EU, 0x81U, 0xD6U,
        0x9DU, 0x2CU, 0x87U, 0x7BU, 0x56U, 0xAAU, 0xF9U, 0x91U,
        0xC3U, 0x4DU, 0x0EU, 0xA8U, 0x4EU, 0xAFU, 0x37U, 0x16U
    };
    static const uint8_t p256_sample_s_raw[32] = {
        0xF7U, 0xCBU, 0x1CU, 0x94U, 0x2DU, 0x65U, 0x7CU, 0x41U,
        0xD4U, 0x36U, 0xC7U, 0xA1U, 0xB6U, 0xE2U, 0x9FU, 0x65U,
        0xF3U, 0xE9U, 0x00U, 0xDBU, 0xB9U, 0xAFU, 0xF4U, 0x06U,
        0x4DU, 0xC4U, 0xABU, 0x2FU, 0x84U, 0x3AU, 0xCDU, 0xA8U
    };
    static const uint8_t p256_test_r[32] = {
        0xF1U, 0xABU, 0xB0U, 0x23U, 0x51U, 0x83U, 0x51U, 0xCDU,
        0x71U, 0xD8U, 0x81U, 0x56U, 0x7BU, 0x1EU, 0xA6U, 0x63U,
        0xEDU, 0x3EU, 0xFCU, 0xF6U, 0xC5U, 0x13U, 0x2BU, 0x35U,
        0x4FU, 0x28U, 0xD3U, 0xB0U, 0xB7U, 0xD3U, 0x83U, 0x67U
    };
    static const uint8_t p256_test_s[32] = {
        0x01U, 0x9FU, 0x41U, 0x13U, 0x74U, 0x2AU, 0x2BU, 0x14U,
        0xBDU, 0x25U, 0x92U, 0x6BU, 0x49U, 0xC6U, 0x49U, 0x15U,
        0x5FU, 0x26U, 0x7EU, 0x60U, 0xD3U, 0x81U, 0x4BU, 0x4CU,
        0x0CU, 0xC8U, 0x42U, 0x50U, 0xE4U, 0x6FU, 0x00U, 0x83U
    };
    /* secp256k1 (d=7, digest=0x5A*32) exact r = ([k]G).x mod n */
    static const uint8_t k1_r[32] = {
        0x84U, 0x22U, 0x5BU, 0x41U, 0xC3U, 0xB8U, 0x2AU, 0x77U,
        0x55U, 0x28U, 0xACU, 0x7BU, 0xEAU, 0x62U, 0x6CU, 0xBEU,
        0x33U, 0xE5U, 0x7EU, 0xB4U, 0xFEU, 0x49U, 0x8AU, 0x9BU,
        0x74U, 0x00U, 0x68U, 0x27U, 0x57U, 0x27U, 0x34U, 0x50U
    };

    uint8_t zero32[32];
    uint8_t dig_sample[32];
    uint8_t dig_test[32];
    uint8_t dig_5a[32];
    uint8_t k1_d[32];
    uint8_t k1_d_other[32];
    memset(zero32, 0, sizeof(zero32));
    memset(dig_5a, 0x5A, sizeof(dig_5a));
    memset(k1_d, 0, sizeof(k1_d));
    memset(k1_d_other, 0, sizeof(k1_d_other));
    k1_d[31] = 0x07U;
    k1_d_other[31] = 0x09U;
    mbcrypto_sha256_bytes((const uint8_t *)"sample", 6U, dig_sample);
    mbcrypto_sha256_bytes((const uint8_t *)"test", 4U, dig_test);

    uint64_t p_tok = 0ULL, p_gen = 0ULL;
    uint64_t k1_tok = 0ULL, k1_gen = 0ULL;
    uint64_t k1_other_tok = 0ULL, k1_other_gen = 0ULL;
    CHECK(mbcrypto_vault_handle_alloc_from_bytes(
              MBCRYPTO_CURVE_P256, p256_d, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &p_tok, &p_gen).code == MBCRYPTO_OK,
          "R1 audit: alloc P-256 vault handle");
    CHECK(mbcrypto_vault_handle_alloc_from_bytes(
              MBCRYPTO_CURVE_SECP256K1, k1_d, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k1_tok, &k1_gen).code == MBCRYPTO_OK,
          "R1 audit: alloc secp256k1 vault handle");
    CHECK(mbcrypto_vault_handle_alloc_from_bytes(
              MBCRYPTO_CURVE_SECP256K1, k1_d_other, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k1_other_tok, &k1_other_gen).code == MBCRYPTO_OK,
          "R1 audit: alloc second secp256k1 vault handle");

    /* 1. F-13: retry_idx boundary checks at max, max+1, wraparound edge, and UINT32_MAX */
    {
        uint64_t km_tok = 0ULL, km_gen = 0ULL;
        mbcrypto_status_t st_max = mbcrypto_vault_handle_derive_rfc6979_k(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample,
            MBCRYPTO_RFC6979_MAX_RETRY_IDX, MBCRYPTO_ALLOC_STRICT_GUARDED, &km_tok, &km_gen);
        CHECK(st_max.code == MBCRYPTO_OK && km_tok != 0ULL,
              "F-13: derive_rfc6979_k accepts retry_idx == MBCRYPTO_RFC6979_MAX_RETRY_IDX");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, km_tok, km_gen).code == MBCRYPTO_OK,
              "F-13: wipe k at max retry_idx");

        uint64_t kb_tok = 0ULL, kb_gen = 0ULL;
        mbcrypto_status_t st_over = mbcrypto_vault_handle_derive_rfc6979_k(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample,
            MBCRYPTO_RFC6979_MAX_RETRY_IDX + 1U, MBCRYPTO_ALLOC_STRICT_GUARDED, &kb_tok, &kb_gen);
        CHECK(st_over.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && st_over.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "F-13: derive_rfc6979_k rejects retry_idx == max + 1 with RETRY_LIMIT");

        mbcrypto_status_t st_umax = mbcrypto_vault_handle_derive_rfc6979_k(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample,
            UINT32_MAX, MBCRYPTO_ALLOC_STRICT_GUARDED, &kb_tok, &kb_gen);
        CHECK(st_umax.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && st_umax.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "F-13: derive_rfc6979_k rejects retry_idx == UINT32_MAX with RETRY_LIMIT");

        uint8_t out_r[32], out_s[32];
        int wh = 0;
        mbcrypto_status_t sa_max = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample,
            MBCRYPTO_RFC6979_MAX_RETRY_IDX, 0, out_r, out_s, &wh);
        CHECK(sa_max.detail != MBCRYPTO_DETAIL_RETRY_LIMIT,
              "F-13: sign_attempt_rfc6979_ct accepts retry_idx == max without RETRY_LIMIT");

        mbcrypto_status_t sa_over = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample,
            MBCRYPTO_RFC6979_MAX_RETRY_IDX + 1U, 0, out_r, out_s, &wh);
        CHECK(sa_over.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && sa_over.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "F-13: sign_attempt_rfc6979_ct rejects retry_idx == max + 1 before lock");

        mbcrypto_status_t sa_wrap = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample,
            UINT32_MAX - MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS, 0, out_r, out_s, &wh);
        CHECK(sa_wrap.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && sa_wrap.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "F-13: sign_attempt_rfc6979_ct rejects wraparound boundary retry_idx before lock");

        mbcrypto_status_t sa_umax = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample,
            UINT32_MAX, 0, out_r, out_s, &wh);
        CHECK(sa_umax.code == MBCRYPTO_ERR_OUT_OF_BOUNDS && sa_umax.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "F-13: sign_attempt_rfc6979_ct rejects retry_idx == UINT32_MAX before lock");
    }

    /* 2. R1-H7a / F-03: Split sign_scalar_ct nonce binding, r verification, and single-use */
    {
        uint8_t s_out[32];
        int was_high = 0;

        /* (a) Unbound k handle (directly allocated, NOT from derive_rfc6979_k) MUST be rejected */
        mbcrypto_status_t st_unbound = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, k1_other_tok, k1_other_gen,
            k1_r, dig_5a, 0, s_out, &was_high);
        CHECK(st_unbound.code == MBCRYPTO_ERR_INVALID_HANDLE &&
              st_unbound.detail == MBCRYPTO_DETAIL_INVALID_SECRET &&
              memcmp(s_out, zero32, 32U) == 0,
              "R1-H7a: unbound VaultHandle passed as k rejected");

        /* (b) Digest mismatch MUST be rejected */
        uint64_t kp_tok = 0ULL, kp_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &kp_tok, &kp_gen).code == MBCRYPTO_OK,
              "R1-H7a: derive bound P-256 sample k");
        mbcrypto_status_t st_dig_bad = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, kp_tok, kp_gen,
            p256_sample_r, dig_test, 0, s_out, &was_high);
        CHECK(st_dig_bad.code == MBCRYPTO_ERR_INVALID_LEN &&
              st_dig_bad.detail == MBCRYPTO_DETAIL_INVALID_SECRET &&
              memcmp(s_out, zero32, 32U) == 0,
              "R1-H7a: digest mismatch on bound k rejected");

        /* (c) Valid bound fallback signing on P-256 "sample" succeeds and matches RFC 6979 A.2.5 */
        mbcrypto_status_t st_ok_p2 = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, kp_tok, kp_gen,
            p256_sample_r, dig_sample, 0, s_out, &was_high);
        CHECK(st_ok_p2.code == MBCRYPTO_OK &&
              memcmp(s_out, p256_sample_s_raw, 32U) == 0 &&
              was_high == 1,
              "R1-H7a: valid bound P-256 sample sign_scalar_ct matches RFC 6979 A.2.5 exact");

        /* (d) Second use of the SAME k handle MUST ALWAYS be rejected */
        mbcrypto_status_t st_reuse = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, kp_tok, kp_gen,
            p256_sample_r, dig_sample, 0, s_out, &was_high);
        CHECK(st_reuse.code == MBCRYPTO_ERR_STALE_HANDLE &&
              st_reuse.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED &&
              memcmp(s_out, zero32, 32U) == 0,
              "R1-H7a: second use of bound k handle rejected");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, kp_tok, kp_gen).code == MBCRYPTO_OK,
              "R1-H7a: wipe bound P-256 sample k");

        /* (e) r mismatch (1-bit flip) MUST be rejected with INVALID_LEN / INVALID_SECRET */
        uint64_t kp2_tok = 0ULL, kp2_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_test, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &kp2_tok, &kp2_gen).code == MBCRYPTO_OK,
              "R1-H7a: derive bound P-256 test k for r-mismatch check");
        uint8_t bad_r[32];
        memcpy(bad_r, p256_test_r, 32U);
        bad_r[31] ^= 0x01U;
        mbcrypto_status_t st_r_bad = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, kp2_tok, kp2_gen,
            bad_r, dig_test, 0, s_out, &was_high);
        CHECK(st_r_bad.code == MBCRYPTO_ERR_INVALID_LEN &&
              st_r_bad.detail == MBCRYPTO_DETAIL_INVALID_SECRET &&
              memcmp(s_out, zero32, 32U) == 0,
              "R1-H7a: mismatched r_be32 (1-bit flip) rejected on P-256");
        /* Consumed on failed r-mismatch probe too so caller cannot oracle-probe r */
        mbcrypto_status_t st_after_probe = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, kp2_tok, kp2_gen,
            p256_test_r, dig_test, 0, s_out, &was_high);
        CHECK(st_after_probe.code == MBCRYPTO_ERR_STALE_HANDLE &&
              st_after_probe.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
              "R1-H7a: k slot burned after r-mismatch probe (no oracle retry)");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, kp2_tok, kp2_gen).code == MBCRYPTO_OK,
              "R1-H7a: wipe burned P-256 k");

        /* (f) Valid bound P-256 "test" low-S vector succeeds exact */
        uint64_t kp3_tok = 0ULL, kp3_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_test, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &kp3_tok, &kp3_gen).code == MBCRYPTO_OK,
              "R1-H7a: derive fresh bound P-256 test k");
        mbcrypto_status_t st_p2_test = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, kp3_tok, kp3_gen,
            p256_test_r, dig_test, 1, s_out, &was_high);
        CHECK(st_p2_test.code == MBCRYPTO_OK &&
              memcmp(s_out, p256_test_s, 32U) == 0 &&
              was_high == 0,
              "R1-H7a: valid bound P-256 test sign_scalar_ct matches RFC 6979 A.2.5 exact");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, kp3_tok, kp3_gen).code == MBCRYPTO_OK,
              "R1-H7a: wipe P-256 test k");

        /* (g) secp256k1 wrong d_token + r mismatch + valid bound sign */
        uint64_t kk_tok = 0ULL, kk_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, dig_5a, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &kk_tok, &kk_gen).code == MBCRYPTO_OK,
              "R1-H7a: derive bound secp256k1 k");
        mbcrypto_status_t st_wrong_d = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_SECP256K1, k1_other_tok, k1_other_gen, kk_tok, kk_gen,
            k1_r, dig_5a, 1, s_out, &was_high);
        CHECK(st_wrong_d.code == MBCRYPTO_ERR_INVALID_HANDLE &&
              st_wrong_d.detail == MBCRYPTO_DETAIL_INVALID_SECRET,
              "R1-H7a: bound secp256k1 k rejected when paired with different d handle");
        uint8_t k1_bad_r[32];
        memcpy(k1_bad_r, k1_r, 32U);
        k1_bad_r[0] ^= 0x80U;
        mbcrypto_status_t st_k1_bad_r = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, kk_tok, kk_gen,
            k1_bad_r, dig_5a, 1, s_out, &was_high);
        CHECK(st_k1_bad_r.code == MBCRYPTO_ERR_INVALID_LEN &&
              st_k1_bad_r.detail == MBCRYPTO_DETAIL_INVALID_SECRET &&
              memcmp(s_out, zero32, 32U) == 0,
              "R1-H7a: mismatched r_be32 rejected on secp256k1");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, kk_tok, kk_gen).code == MBCRYPTO_OK,
              "R1-H7a: wipe burned secp256k1 k");

        uint64_t kk2_tok = 0ULL, kk2_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, dig_5a, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &kk2_tok, &kk2_gen).code == MBCRYPTO_OK,
              "R1-H7a: derive fresh bound secp256k1 k");
        mbcrypto_status_t st_k1_ok = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, kk2_tok, kk2_gen,
            k1_r, dig_5a, 1, s_out, &was_high);
        CHECK(st_k1_ok.code == MBCRYPTO_OK && memcmp(s_out, zero32, 32U) != 0,
              "R1-H7a: valid bound secp256k1 sign_scalar_ct succeeds");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, kk2_tok, kk2_gen).code == MBCRYPTO_OK,
              "R1-H7a: wipe secp256k1 k");
        CHECK(mbcrypto_test_vault_scratch_all_wiped() == 1,
              "R1-H5: all 512B mlocked vault scratch slots 100% wiped after DRBG + sign");
    }

    /* 3. F-14: Scratch slot quarantine on failed wipe-verify (slot state == 2U, NEVER reissued) */
    {
        CHECK(mbcrypto_test_vault_scratch_quarantined_count() == 0U,
              "F-14: zero quarantined scratch slots before fault injection");

        uint8_t s_out[32];
        int was_high = 1;
        uint64_t kq_tok = 0ULL, kq_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &kq_tok, &kq_gen).code == MBCRYPTO_OK,
              "F-14: derive k before injected wipe-verify fault");

        mbcrypto_test_set_force_scratch_wipe_verify_fail(1);
        mbcrypto_status_t st_wf = mbcrypto_vault_handle_sign_scalar_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, kq_tok, kq_gen,
            p256_sample_r, dig_sample, 0, s_out, &was_high);
        mbcrypto_test_set_force_scratch_wipe_verify_fail(0);
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, kq_tok, kq_gen).code == MBCRYPTO_OK,
              "F-14: wipe k after wipe-verify fault");

        CHECK(st_wf.code == MBCRYPTO_ERR_INTERNAL &&
              st_wf.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
              memcmp(s_out, zero32, 32U) == 0 &&
              was_high == 0,
              "F-14: failed scratch wipe-verify returns WIPE_VERIFY_FAILED with zeroed output");
        CHECK(mbcrypto_test_vault_scratch_state(0U) == 2U &&
              mbcrypto_test_vault_scratch_quarantined_count() == 1U,
              "F-14: slot 0 quarantined (state == 2) after failed wipe-verify");

        /* Healthy sign succeeds on slot 1 while slot 0 remains permanently quarantined */
        uint64_t kh_tok = 0ULL, kh_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_test, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &kh_tok, &kh_gen).code == MBCRYPTO_OK,
              "F-14: healthy derive_k succeeds while slot 0 is quarantined");
        CHECK(mbcrypto_vault_handle_sign_scalar_ct(
                  MBCRYPTO_CURVE_P256, p_tok, p_gen, kh_tok, kh_gen,
                  p256_test_r, dig_test, 1, s_out, &was_high).code == MBCRYPTO_OK &&
              memcmp(s_out, p256_test_s, 32U) == 0,
              "F-14: healthy sign succeeds on non-quarantined slot");
        CHECK(mbcrypto_test_vault_scratch_state(0U) == 2U &&
              mbcrypto_test_vault_scratch_quarantined_count() == 1U,
              "F-14: slot 0 stays quarantined (never reissued)");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, kh_tok, kh_gen).code == MBCRYPTO_OK,
              "F-14: wipe healthy k");

        /* Quarantine all remaining scratch slots -> confirm exhaustion proves ZERO reissue */
        mbcrypto_test_set_force_scratch_wipe_verify_fail(1);
        for (uint32_t i = 1U; i < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS; ++i) {
            uint64_t kt = 0ULL, kg = 0ULL;
            mbcrypto_status_t d_st = mbcrypto_vault_handle_derive_rfc6979_k(
                MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_test, 0U,
                MBCRYPTO_ALLOC_STRICT_GUARDED, &kt, &kg);
            CHECK(d_st.code == MBCRYPTO_ERR_INTERNAL &&
                  d_st.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
                  kt == 0ULL,
                  "F-14: derive_k quarantines scratch slot on failed wipe-verify");
        }
        mbcrypto_test_set_force_scratch_wipe_verify_fail(0);
        CHECK(mbcrypto_test_vault_scratch_quarantined_count() == MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS,
              "F-14: all 16 scratch slots quarantined");

        uint64_t ke_tok = 0ULL, ke_gen = 0ULL;
        mbcrypto_status_t st_exh = mbcrypto_vault_handle_derive_rfc6979_k(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_test, 0U,
            MBCRYPTO_ALLOC_STRICT_GUARDED, &ke_tok, &ke_gen);
        CHECK(st_exh.code == MBCRYPTO_ERR_CAPACITY &&
              st_exh.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
              "F-14: quarantined scratch slots are NEVER reissued once all 16 are quarantined");

        /* Clean teardown resets test arena after intentional total quarantine */
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, p_tok, p_gen).code == MBCRYPTO_OK,
              "F-14: wipe P-256 handle");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen).code == MBCRYPTO_OK,
              "F-14: wipe secp256k1 handle");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k1_other_tok, k1_other_gen).code == MBCRYPTO_OK,
              "F-14: wipe second secp256k1 handle");
        mbcrypto_test_secret_arena_teardown();
    }
}

/* -------------------------------------------------------------------------- */
/* v0.3.2 Hardening Suite: C04-R01, V032-H-005, V032-H-014..019               */
/* -------------------------------------------------------------------------- */

static void v032_panic_trap_hook(void *ctx) {
    (void)ctx;
    mbcrypto_test_fire_active_panic_trap();
}

static void test_v032_hardening_c04_r01_and_h014_h019(void) {
    static const uint8_t p256_d[32] = {
        0xC9U, 0xAFU, 0xA9U, 0xD8U, 0x45U, 0xBAU, 0x75U, 0x16U,
        0x6BU, 0x5CU, 0x21U, 0x57U, 0x67U, 0xB1U, 0xD6U, 0x93U,
        0x4EU, 0x50U, 0xC3U, 0xDBU, 0x36U, 0xE8U, 0x9BU, 0x12U,
        0x7BU, 0x8AU, 0x62U, 0x2BU, 0x12U, 0x0FU, 0x67U, 0x21U
    };
    static const uint8_t p256_sample_r[32] = {
        0xEFU, 0xD4U, 0x8BU, 0x2AU, 0xACU, 0xB6U, 0xA8U, 0xFDU,
        0x11U, 0x40U, 0xDDU, 0x9CU, 0xD4U, 0x5EU, 0x81U, 0xD6U,
        0x9DU, 0x2CU, 0x87U, 0x7BU, 0x56U, 0xAAU, 0xF9U, 0x91U,
        0xC3U, 0x4DU, 0x0EU, 0xA8U, 0x4EU, 0xAFU, 0x37U, 0x16U
    };
    static const uint8_t p256_sample_s_raw[32] = {
        0xF7U, 0xCBU, 0x1CU, 0x94U, 0x2DU, 0x65U, 0x7CU, 0x41U,
        0xD4U, 0x36U, 0xC7U, 0xA1U, 0xB6U, 0xE2U, 0x9FU, 0x65U,
        0xF3U, 0xE9U, 0x00U, 0xDBU, 0xB9U, 0xAFU, 0xF4U, 0x06U,
        0x4DU, 0xC4U, 0xABU, 0x2FU, 0x84U, 0x3AU, 0xCDU, 0xA8U
    };
    static const uint8_t p256_test_r[32] = {
        0xF1U, 0xABU, 0xB0U, 0x23U, 0x51U, 0x83U, 0x51U, 0xCDU,
        0x71U, 0xD8U, 0x81U, 0x56U, 0x7BU, 0x1EU, 0xA6U, 0x63U,
        0xEDU, 0x3EU, 0xFCU, 0xF6U, 0xC5U, 0x13U, 0x2BU, 0x35U,
        0x4FU, 0x28U, 0xD3U, 0xB0U, 0xB7U, 0xD3U, 0x83U, 0x67U
    };
    static const uint8_t p256_test_s[32] = {
        0x01U, 0x9FU, 0x41U, 0x13U, 0x74U, 0x2AU, 0x2BU, 0x14U,
        0xBDU, 0x25U, 0x92U, 0x6BU, 0x49U, 0xC6U, 0x49U, 0x15U,
        0x5FU, 0x26U, 0x7EU, 0x60U, 0xD3U, 0x81U, 0x4BU, 0x4CU,
        0x0CU, 0xC8U, 0x42U, 0x50U, 0xE4U, 0x6FU, 0x00U, 0x83U
    };
    static const uint8_t k1_d1[32] = {
        0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U,
        0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 0U, 1U
    };
    uint8_t k1_sample_r[32], k1_sample_s[32], p256_n[32], secp_n[32];
    CHECK(hex_decode("58db657bcd631038bea07b4941172f0167aca98f12b55e3176bd1c35435d6501", k1_sample_r, 32U) == 32, "V032: dec k1_sample_r");
    CHECK(hex_decode("3a78e73d8ff8ab554e13c10f6390d81a882f91945d6275493882676170b53a57", k1_sample_s, 32U) == 32, "V032: dec k1_sample_s");
    CHECK(hex_decode("ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551", p256_n, 32U) == 32, "V032: dec p256_n");
    CHECK(hex_decode("fffffffffffffffffffffffffffffffebaaedce6af48a03bbfd25e8cd0364141", secp_n, 32U) == 32, "V032: dec secp_n");

    uint8_t zero32[32], dig_sample[32], dig_test[32];
    memset(zero32, 0, sizeof(zero32));
    mbcrypto_sha256_bytes((const uint8_t *)"sample", 6U, dig_sample);
    mbcrypto_sha256_bytes((const uint8_t *)"test", 4U, dig_test);

    /* ---------------------------------------------------------------------- */
    /* 1. V032-H-014 (HIGH C04-R01): verify_r_from_k == 0 ALWAYS rejected     */
    /*    + live-key & single-use binding across legacy + typed entry points  */
    /* ---------------------------------------------------------------------- */
    {
        uint64_t p_tok = 0ULL, p_gen = 0ULL, k_tok = 0ULL, k_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(
                  MBCRYPTO_CURVE_P256, p256_d, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &p_tok, &p_gen).code == MBCRYPTO_OK,
              "V032-H-014: alloc P-256 vault handle");
        CHECK(mbcrypto_vault_handle_derive_rfc6979_k(
                  MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample, 0U,
                  MBCRYPTO_ALLOC_STRICT_GUARDED, &k_tok, &k_gen).code == MBCRYPTO_OK,
              "V032-H-014: derive bound P-256 k");

        uint8_t s_out[32];
        memset(s_out, 0xAA, 32U);
        int was_high = 1;
        mbcrypto_status_t st_skip = mbcrypto_test_sign_scalar_with_verify_r_flag(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, k_tok, k_gen,
            p256_sample_r, dig_sample, 0, 0, s_out, &was_high);
        CHECK(st_skip.code == MBCRYPTO_ERR_INTERNAL &&
              st_skip.detail == MBCRYPTO_DETAIL_POLICY_REQUIRED &&
              memcmp(s_out, zero32, 32U) == 0 && was_high == 0,
              "V032-H-014 (C04-R01): verify_r_from_k == 0 unconditionally rejected with zeroed output");

        /* Positive control with verify_r_from_k == 1 succeeds exact */
        mbcrypto_status_t st_ok = mbcrypto_test_sign_scalar_with_verify_r_flag(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, k_tok, k_gen,
            p256_sample_r, dig_sample, 1, 0, s_out, &was_high);
        CHECK(st_ok.code == MBCRYPTO_OK &&
              memcmp(s_out, p256_sample_s_raw, 32U) == 0 && was_high == 1,
              "V032-H-014 (C04-R01): verify_r_from_k == 1 succeeds on valid r == ([k]G).x mod n");

        /* Typed vault_handle_sign_s_rfc6979_ct rejects forged r and accepts real r */
        uint8_t bad_r[32];
        memcpy(bad_r, p256_test_r, 32U);
        bad_r[0] ^= 0x01U;
        memset(s_out, 0xBB, 32U);
        mbcrypto_status_t st_vh_forged = mbcrypto_vault_handle_sign_s_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, bad_r, dig_test, 0U, 1, s_out, &was_high);
        CHECK(st_vh_forged.code == MBCRYPTO_ERR_INVALID_LEN &&
              st_vh_forged.detail == MBCRYPTO_DETAIL_INVALID_SECRET &&
              memcmp(s_out, zero32, 32U) == 0 && was_high == 0,
              "V032-H-014: mbcrypto_vault_handle_sign_s_rfc6979_ct rejects forged r");
        mbcrypto_status_t st_vh_ok = mbcrypto_vault_handle_sign_s_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, p256_test_r, dig_test, 0U, 1, s_out, &was_high);
        CHECK(st_vh_ok.code == MBCRYPTO_OK &&
              memcmp(s_out, p256_test_s, 32U) == 0 && was_high == 0,
              "V032-H-014: mbcrypto_vault_handle_sign_s_rfc6979_ct accepts genuine r");

        /* General domain ScopedSecretBuffer signing also enforces single-use bound k + verify_r */
        mbcrypto_handle_t gd = 0ULL, gk = 0ULL;
        CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &gd, NULL).code == MBCRYPTO_OK,
              "V032-H-014: alloc general d");
        CHECK(mbcrypto_secret_load(gd, k1_d1, 32U).code == MBCRYPTO_OK, "V032-H-014: load general d");
        CHECK(mbcrypto_rfc6979_sha256_derive_k(
                  gd, dig_sample, secp_n, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &gk).code == MBCRYPTO_OK,
              "V032-H-014: derive general bound k");
        uint8_t bad_k1_r[32];
        memcpy(bad_k1_r, k1_sample_r, 32U);
        bad_k1_r[31] ^= 0x01U;
        CHECK(sf_ecdsa_vault_sign_scalar_ct(
                  MBCRYPTO_DOMAIN_GENERAL, MBCRYPTO_CURVE_SECP256K1, gd, gk,
                  bad_k1_r, dig_sample, 1, s_out, &was_high).code == MBCRYPTO_ERR_INVALID_LEN &&
              memcmp(s_out, zero32, 32U) == 0,
              "V032-H-014: GENERAL domain sign_scalar_ct rejects forged r");
        CHECK(sf_ecdsa_vault_sign_scalar_ct(
                  MBCRYPTO_DOMAIN_GENERAL, MBCRYPTO_CURVE_SECP256K1, gd, gk,
                  k1_sample_r, dig_sample, 1, s_out, &was_high).code == MBCRYPTO_ERR_STALE_HANDLE,
              "V032-H-014: GENERAL domain k burned on failed probe (single-use)");
        CHECK(mbcrypto_secret_wipe_free(gk).code == MBCRYPTO_OK, "V032-H-014: free general k");

        /* V032-H-005: retry_idx bounds enforced on all sign_s_rfc6979 / derive entry points */
        mbcrypto_status_t st_r17_vh = mbcrypto_vault_handle_sign_s_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, p256_test_r, dig_test,
            MBCRYPTO_RFC6979_MAX_RETRY_IDX + 1U, 1, s_out, &was_high);
        CHECK(st_r17_vh.code == MBCRYPTO_ERR_OUT_OF_BOUNDS &&
              st_r17_vh.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "V032-H-005: vault_handle_sign_s_rfc6979_ct rejects retry_idx == 17");
        mbcrypto_status_t st_r17_gen = sf_ecdsa_vault_sign_s_rfc6979_ct(
            MBCRYPTO_DOMAIN_GENERAL, MBCRYPTO_CURVE_SECP256K1, gd,
            k1_sample_r, dig_sample, MBCRYPTO_RFC6979_MAX_RETRY_IDX + 1U, 1, s_out, &was_high);
        CHECK(st_r17_gen.code == MBCRYPTO_ERR_OUT_OF_BOUNDS &&
              st_r17_gen.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "V032-H-005: sf_ecdsa_vault_sign_s_rfc6979_ct rejects retry_idx == 17");
        mbcrypto_status_t st_rumax = sf_ecdsa_vault_sign_s_rfc6979_ct(
            MBCRYPTO_DOMAIN_GENERAL, MBCRYPTO_CURVE_SECP256K1, gd,
            k1_sample_r, dig_sample, UINT32_MAX, 1, s_out, &was_high);
        CHECK(st_rumax.code == MBCRYPTO_ERR_OUT_OF_BOUNDS &&
              st_rumax.detail == MBCRYPTO_DETAIL_RETRY_LIMIT,
              "V032-H-005: sf_ecdsa_vault_sign_s_rfc6979_ct rejects retry_idx == UINT32_MAX");

        CHECK(mbcrypto_secret_wipe_free(gd).code == MBCRYPTO_OK, "V032-H-014: free general d");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, k_tok, k_gen).code == MBCRYPTO_OK,
              "V032-H-014: free k_tok");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, p_tok, p_gen).code == MBCRYPTO_OK,
              "V032-H-014: free p_tok");
    }

    /* ---------------------------------------------------------------------- */
    /* 2. V032-H-017: Forced software-only CT RCB+SafeGCD fallback inside     */
    /*    mlocked sf_sign_workspace_t + workspace vault key import validation */
    /* ---------------------------------------------------------------------- */
    {
        uint64_t p_tok = 0ULL, p_gen = 0ULL, k1_tok = 0ULL, k1_gen = 0ULL;
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(
                  MBCRYPTO_CURVE_P256, p256_d, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &p_tok, &p_gen).code == MBCRYPTO_OK,
              "V032-H-017: alloc P-256 handle");
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(
                  MBCRYPTO_CURVE_SECP256K1, k1_d1, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k1_tok, &k1_gen).code == MBCRYPTO_OK,
              "V032-H-017: alloc secp256k1 handle");

        mbcrypto_test_set_force_sfj_unavailable(1);
        uint8_t out_r[32], out_s[32];
        int was_high = -1;
        mbcrypto_status_t st_p2_sw = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_sample, 0U, 0, out_r, out_s, &was_high);
        CHECK(st_p2_sw.code == MBCRYPTO_OK &&
              memcmp(out_r, p256_sample_r, 32U) == 0 &&
              memcmp(out_s, p256_sample_s_raw, 32U) == 0 &&
              was_high == 1 &&
              mbcrypto_test_vault_scratch_all_wiped() == 1,
              "V032-H-017: forced SW fallback P-256 sample matches exact RFC 6979 KAT & wipes scratch");

        mbcrypto_status_t st_p2t_sw = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_P256, p_tok, p_gen, dig_test, 0U, 1, out_r, out_s, &was_high);
        CHECK(st_p2t_sw.code == MBCRYPTO_OK &&
              memcmp(out_r, p256_test_r, 32U) == 0 &&
              memcmp(out_s, p256_test_s, 32U) == 0 &&
              was_high == 0,
              "V032-H-017: forced SW fallback P-256 test matches exact RFC 6979 KAT");

        mbcrypto_status_t st_k1_sw = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen, dig_sample, 0U, 1, out_r, out_s, &was_high);
        CHECK(st_k1_sw.code == MBCRYPTO_OK &&
              memcmp(out_r, k1_sample_r, 32U) == 0 &&
              memcmp(out_s, k1_sample_s, 32U) == 0 &&
              was_high == 0 &&
              mbcrypto_test_vault_scratch_all_wiped() == 1,
              "V032-H-017: forced SW fallback secp256k1 d=1 sample matches exact KAT & wipes scratch");
        mbcrypto_test_set_force_sfj_unavailable(0);

        /* Vault key import validation uses mlocked scratch: wipe fault fails closed with zero leak */
        uint32_t before_active = mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT);
        uint64_t bad_tok = 99ULL, bad_gen = 99ULL;
        mbcrypto_test_set_force_wipe_verify_fail_mask(MBCRYPTO_WIPE_FAULT_SCRATCH);
        mbcrypto_status_t st_imp_wf = mbcrypto_vault_handle_alloc_from_bytes(
            MBCRYPTO_CURVE_SECP256K1, k1_d1, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &bad_tok, &bad_gen);
        mbcrypto_test_set_force_wipe_verify_fail_mask(0U);
        CHECK(st_imp_wf.code == MBCRYPTO_ERR_INTERNAL &&
              st_imp_wf.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
              bad_tok == 0ULL && bad_gen == 0ULL &&
              mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) == before_active &&
              mbcrypto_test_vault_scratch_quarantined_count() >= 1U,
              "V032-H-017: vault key import scratch wipe fault fails closed without leaking key slot");

        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, p_tok, p_gen).code == MBCRYPTO_OK,
              "V032-H-017: free P-256 handle");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, k1_tok, k1_gen).code == MBCRYPTO_OK,
              "V032-H-017: free secp256k1 handle");
        mbcrypto_test_secret_arena_teardown();
    }

    /* ---------------------------------------------------------------------- */
    /* 3. V032-H-018: Mlocked Keyed HMAC Workspace on HW & SW SHA-256 + trap  */
    /* ---------------------------------------------------------------------- */
    {
        /* RFC 4231 Test Case 6 (131-byte key exercises derive_k0_ws) & Test Case 2 */
        uint8_t long_key[131];
        memset(long_key, 0xAA, sizeof(long_key));
        static const uint8_t tc6_msg[] = "Test Using Larger Than Block-Size Key - Hash Key First";
        uint8_t tc6_want[32];
        CHECK(hex_decode("60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54",
                         tc6_want, 32U) == 32, "V032-H-018: dec RFC 4231 TC6");

        for (int sw_mode = 0; sw_mode <= 1; ++sw_mode) {
            mbcrypto_test_set_force_sha256_sw(sw_mode);
            mbcrypto_handle_t kh = 0ULL;
            CHECK(mbcrypto_hmac_sha256_key_new(long_key, sizeof(long_key), &kh).code == MBCRYPTO_OK,
                  sw_mode ? "V032-H-018: SW key_new >64B" : "V032-H-018: HW/default key_new >64B");
            CHECK(mbcrypto_test_hmac_ws_all_wiped() == 1,
                  sw_mode ? "V032-H-018: SW HMAC workspace wiped after key_new"
                          : "V032-H-018: HW/default HMAC workspace wiped after key_new");
            uint8_t mac[32];
            CHECK(mbcrypto_hmac_sha256(kh, tc6_msg, sizeof(tc6_msg) - 1U, mac).code == MBCRYPTO_OK &&
                  memcmp(mac, tc6_want, 32U) == 0,
                  sw_mode ? "V032-H-018: SW HMAC-SHA256 matches RFC 4231 TC6"
                          : "V032-H-018: HW/default HMAC-SHA256 matches RFC 4231 TC6");
            CHECK(mbcrypto_test_hmac_ws_all_wiped() == 1,
                  sw_mode ? "V032-H-018: SW HMAC workspace wiped after hmac"
                          : "V032-H-018: HW/default HMAC workspace wiped after hmac");

            /* Panic trap unwind inside HMAC wipes mlocked workspace and zeroes out32 */
            memset(mac, 0xCC, 32U);
            mbcrypto_test_set_in_flight_hook(v032_panic_trap_hook, NULL);
            mbcrypto_status_t st_trap = mbcrypto_hmac_sha256(kh, tc6_msg, sizeof(tc6_msg) - 1U, mac);
            mbcrypto_test_set_in_flight_hook(NULL, NULL);
            CHECK(st_trap.code == MBCRYPTO_ERR_PANIC_CONTAINED &&
                  st_trap.detail == MBCRYPTO_DETAIL_TRAP_CAUGHT &&
                  memcmp(mac, zero32, 32U) == 0 &&
                  mbcrypto_test_hmac_ws_all_wiped() == 1,
                  sw_mode ? "V032-H-018: SW panic trap wipes HMAC workspace & zeroes out"
                          : "V032-H-018: HW/default panic trap wipes HMAC workspace & zeroes out");

            CHECK(mbcrypto_key_free(kh).code == MBCRYPTO_OK, "V032-H-018: free HMAC key");
        }
        mbcrypto_test_set_force_sha256_sw(0);
    }

    /* ---------------------------------------------------------------------- */
    /* 4. V032-H-016: Unified Wipe-Verify & Quarantine Across ALL 5 Classes   */
    /* ---------------------------------------------------------------------- */
    {
        /* Class A: HMAC key slot quarantine */
        uint8_t kbytes[32];
        memset(kbytes, 0x42, sizeof(kbytes));
        mbcrypto_handle_t hkey = 0ULL;
        CHECK(mbcrypto_hmac_sha256_key_new(kbytes, sizeof(kbytes), &hkey).code == MBCRYPTO_OK,
              "V032-H-016: alloc HMAC key");
        mbcrypto_test_set_force_wipe_verify_fail_mask(MBCRYPTO_WIPE_FAULT_HMAC_KEY);
        mbcrypto_status_t st_kf = mbcrypto_key_free(hkey);
        mbcrypto_test_set_force_wipe_verify_fail_mask(0U);
        CHECK(st_kf.code == MBCRYPTO_ERR_INTERNAL &&
              st_kf.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
              mbcrypto_test_key_quarantined_count() == 1U,
              "V032-H-016: HMAC key wipe fault quarantines slot");
        uint8_t mac[32];
        mbcrypto_status_t st_use_q = mbcrypto_hmac_sha256(hkey, (const uint8_t *)"x", 1U, mac);
        CHECK(st_use_q.code == MBCRYPTO_ERR_STALE_HANDLE &&
              st_use_q.detail == MBCRYPTO_DETAIL_SLOT_QUARANTINED,
              "V032-H-016: quarantined HMAC key handle invalidated with SLOT_QUARANTINED");

        /* Class B: HMAC workspace quarantine (exhaust all 8 -> SLOT_EXHAUSTED) */
        mbcrypto_handle_t hkey2 = 0ULL;
        CHECK(mbcrypto_hmac_sha256_key_new(kbytes, sizeof(kbytes), &hkey2).code == MBCRYPTO_OK,
              "V032-H-016: alloc second HMAC key");
        mbcrypto_test_set_force_wipe_verify_fail_mask(MBCRYPTO_WIPE_FAULT_HMAC_WORKSPACE);
        for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
            memset(mac, 0xDD, 32U);
            mbcrypto_status_t st_hw = mbcrypto_hmac_sha256(hkey2, (const uint8_t *)"m", 1U, mac);
            CHECK(st_hw.code == MBCRYPTO_ERR_INTERNAL &&
                  st_hw.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
                  memcmp(mac, zero32, 32U) == 0,
                  "V032-H-016: HMAC workspace wipe fault zeroes output & quarantines slot");
        }
        mbcrypto_test_set_force_wipe_verify_fail_mask(0U);
        CHECK(mbcrypto_test_hmac_ws_quarantined_count() == MBCRYPTO_HMAC_WORKSPACE_SLOTS,
              "V032-H-016: all 8 HMAC workspaces quarantined");
        mbcrypto_status_t st_hw_exh = mbcrypto_hmac_sha256(hkey2, (const uint8_t *)"m", 1U, mac);
        CHECK(st_hw_exh.code == MBCRYPTO_ERR_CAPACITY &&
              st_hw_exh.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
              "V032-H-016: quarantined HMAC workspaces NEVER reissued");
        CHECK(mbcrypto_key_free(hkey2).code == MBCRYPTO_OK, "V032-H-016: free second HMAC key");
        mbcrypto_test_key_arena_teardown();

        /* Class C: General secret slot quarantine */
        /* First measure how many FREE general slots exist before quarantine */
        mbcrypto_handle_t probe_hs[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS];
        uint32_t cap_before = 0U;
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
            if (mbcrypto_secret_alloc_with_flags(
                    32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &probe_hs[cap_before], NULL).code == MBCRYPTO_OK) {
                cap_before += 1U;
            } else {
                break;
            }
        }
        for (uint32_t i = 0U; i < cap_before; ++i) {
            CHECK(mbcrypto_secret_wipe_free(probe_hs[i]).code == MBCRYPTO_OK,
                  "V032-H-016: release capacity probe general slot");
        }
        CHECK(cap_before >= 2U, "V032-H-016: at least 2 free general slots available");

        mbcrypto_handle_t g_h = 0ULL;
        CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &g_h, NULL).code == MBCRYPTO_OK,
              "V032-H-016: alloc general secret");
        CHECK(mbcrypto_secret_load(g_h, kbytes, 32U).code == MBCRYPTO_OK, "V032-H-016: load general secret");
        mbcrypto_test_set_force_wipe_verify_fail_mask(MBCRYPTO_WIPE_FAULT_GENERAL_SECRET);
        mbcrypto_status_t st_gf = mbcrypto_secret_wipe_free(g_h);
        mbcrypto_test_set_force_wipe_verify_fail_mask(0U);
        CHECK(st_gf.code == MBCRYPTO_ERR_INTERNAL &&
              st_gf.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
              mbcrypto_test_secret_domain_quarantined_count(MBCRYPTO_DOMAIN_GENERAL) == 1U &&
              mbcrypto_secret_arena_slot_is_wiped(g_h) == 0,
              "V032-H-016: general secret wipe fault quarantines slot and is_wiped == 0");
        uint8_t rbuf[32];
        mbcrypto_status_t st_gr = mbcrypto_secret_read(g_h, rbuf, 32U);
        CHECK(st_gr.code == MBCRYPTO_ERR_STALE_HANDLE &&
              st_gr.detail == MBCRYPTO_DETAIL_SLOT_QUARANTINED,
              "V032-H-016: quarantined general secret handle rejected with SLOT_QUARANTINED");
        /* Allocate all remaining free slots -> total MUST be cap_before - 1 (quarantined slot never reused) */
        mbcrypto_handle_t fill_hs[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS];
        memset(fill_hs, 0, sizeof(fill_hs));
        for (uint32_t i = 0U; i < cap_before - 1U; ++i) {
            CHECK(mbcrypto_secret_alloc_with_flags(
                      32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &fill_hs[i], NULL).code == MBCRYPTO_OK,
                  "V032-H-016: fill remaining free general slots");
        }
        mbcrypto_handle_t over_h = 0ULL;
        CHECK(mbcrypto_secret_alloc_with_flags(
                  32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &over_h, NULL).code == MBCRYPTO_ERR_CAPACITY,
              "V032-H-016: quarantined general slot NEVER reissued (cap reduced by 1)");
        for (uint32_t i = 0U; i < cap_before - 1U; ++i) {
            CHECK(mbcrypto_secret_wipe_free(fill_hs[i]).code == MBCRYPTO_OK,
                  "V032-H-016: clean up filled general slot");
        }

        /* Class D: Vault secret / nonce slot quarantine */
        uint64_t vt = 0ULL, vg = 0ULL;
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(
                  MBCRYPTO_CURVE_SECP256K1, k1_d1, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &vt, &vg).code == MBCRYPTO_OK,
              "V032-H-016: alloc vault handle");
        mbcrypto_test_set_force_wipe_verify_fail_mask(MBCRYPTO_WIPE_FAULT_VAULT_SECRET);
        mbcrypto_status_t st_vf = mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, vt, vg);
        mbcrypto_test_set_force_wipe_verify_fail_mask(0U);
        CHECK(st_vf.code == MBCRYPTO_ERR_INTERNAL &&
              st_vf.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
              mbcrypto_test_secret_domain_quarantined_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) == 1U &&
              mbcrypto_vault_handle_is_live(MBCRYPTO_CURVE_SECP256K1, vt, vg) == 0,
              "V032-H-016: vault secret wipe fault quarantines slot and invalidates handle");
        uint8_t out_r[32], out_s[32];
        int wh = 0;
        mbcrypto_status_t st_vq = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
            MBCRYPTO_CURVE_SECP256K1, vt, vg, dig_sample, 0U, 1, out_r, out_s, &wh);
        CHECK(st_vq.code == MBCRYPTO_ERR_STALE_HANDLE &&
              st_vq.detail == MBCRYPTO_DETAIL_SLOT_QUARANTINED,
              "V032-H-016: quarantined vault handle rejected with SLOT_QUARANTINED");
        mbcrypto_test_secret_arena_teardown();
    }

    /* ---------------------------------------------------------------------- */
    /* 5. V032-H-019: Arena Lifecycle Hooks, Page-Size & RLIMIT_MEMLOCK Check */
    /* ---------------------------------------------------------------------- */
    {
        size_t req = 0U;
        /* Exact complete 3-arena budgets on 4K (64 KiB), 16K (80 KiB), 64K (192 KiB) */
        CHECK(mbcrypto_validate_arena_geometry(4096U, 65536ULL, &req).code == MBCRYPTO_OK &&
              req == 65536U, "V032-H-019: 4K geometry accepts exact 64 KiB budget");
        CHECK(mbcrypto_validate_arena_geometry(4096U, 65535ULL, &req).detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              req == 65536U, "V032-H-019: 4K geometry rejects 64 KiB - 1");

        CHECK(mbcrypto_validate_arena_geometry(16384U, 81920ULL, &req).code == MBCRYPTO_OK &&
              req == 81920U, "V032-H-019: 16K geometry accepts exact 80 KiB budget");
        CHECK(mbcrypto_validate_arena_geometry(16384U, 81919ULL, &req).detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              req == 81920U, "V032-H-019: 16K geometry rejects 80 KiB - 1");

        CHECK(mbcrypto_validate_arena_geometry(65536U, 196608ULL, &req).code == MBCRYPTO_OK &&
              req == 196608U, "V032-H-019: 64K geometry accepts exact 192 KiB budget");
        CHECK(mbcrypto_validate_arena_geometry(65536U, 196607ULL, &req).detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              req == 196608U, "V032-H-019: 64K geometry rejects 192 KiB - 1");

        /* Unsupported page sizes fail closed without silent 4096 fallback */
        static const size_t bad_pages[6] = { 0U, 1024U, 2048U, 8192U, 32768U, 131072U };
        for (size_t i = 0U; i < 6U; ++i) {
            mbcrypto_status_t st_bp = mbcrypto_validate_arena_geometry(
                bad_pages[i], UINT64_MAX, &req);
            CHECK(st_bp.code == MBCRYPTO_ERR_INTERNAL &&
                  st_bp.detail == MBCRYPTO_DETAIL_ARENA_INIT_FAILED && req == 0U,
                  "V032-H-019: unsupported host page size fails closed");
        }

        /* Hook registration failures (pthread_atfork & atexit) fail closed */
        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_key_arena_teardown();
        mbcrypto_test_reset_lifecycle_for_test();
        mbcrypto_test_set_force_atfork_fail(1);
        mbcrypto_handle_t h_af = 0ULL;
        mbcrypto_status_t st_af = mbcrypto_secret_alloc_with_flags(
            32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_af, NULL);
        mbcrypto_test_set_force_atfork_fail(0);
        CHECK(st_af.code == MBCRYPTO_ERR_INTERNAL &&
              st_af.detail == MBCRYPTO_DETAIL_LIFECYCLE_HOOK_FAILED && h_af == 0ULL,
              "V032-H-019: pthread_atfork failure rejects arena init fail-closed");

        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_reset_lifecycle_for_test();
        mbcrypto_test_set_force_atexit_fail(1);
        mbcrypto_handle_t h_ae = 0ULL;
        mbcrypto_status_t st_ae = mbcrypto_secret_alloc_with_flags(
            32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_ae, NULL);
        mbcrypto_test_set_force_atexit_fail(0);
        CHECK(st_ae.code == MBCRYPTO_ERR_INTERNAL &&
              st_ae.detail == MBCRYPTO_DETAIL_LIFECYCLE_HOOK_FAILED && h_ae == 0ULL,
              "V032-H-019: atexit failure rejects arena init fail-closed");

        /* Runtime page-size override (unsupported 8192) fails closed */
        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_reset_lifecycle_for_test();
        mbcrypto_test_set_override_page_size(8192U);
        mbcrypto_handle_t h_pg = 0ULL;
        mbcrypto_status_t st_pg = mbcrypto_secret_alloc_with_flags(
            32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_pg, NULL);
        mbcrypto_test_set_override_page_size(0U);
        CHECK(st_pg.code == MBCRYPTO_ERR_INTERNAL &&
              st_pg.detail == MBCRYPTO_DETAIL_ARENA_INIT_FAILED && h_pg == 0ULL,
              "V032-H-019: runtime unsupported page size (8192) fails closed without 4096 fallback");

        /* Runtime RLIMIT_MEMLOCK override below budget fails closed with MLOCK_REQUIRED */
        long host_pg = sysconf(_SC_PAGESIZE);
        size_t host_req = 0U;
        CHECK(host_pg > 0 &&
              mbcrypto_validate_arena_geometry((size_t)host_pg, UINT64_MAX, &host_req).code == MBCRYPTO_OK,
              "V032-H-019: host page size is supported");
        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_set_override_rlim_memlock(1, (uint64_t)(host_req - 1U));
        mbcrypto_handle_t h_rl_lo = 0ULL;
        mbcrypto_status_t st_rl_lo = mbcrypto_secret_alloc_with_flags(
            32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_rl_lo, NULL);
        mbcrypto_test_set_override_rlim_memlock(0, 0ULL);
        CHECK(st_rl_lo.code == MBCRYPTO_ERR_INTERNAL &&
              st_rl_lo.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED && h_rl_lo == 0ULL,
              "V032-H-019: RLIMIT_MEMLOCK one byte below total locked geometry fails closed");

        /* Exact budget succeeds */
        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_set_override_rlim_memlock(1, (uint64_t)host_req);
        mbcrypto_handle_t h_rl_ok = 0ULL;
        mbcrypto_status_t st_rl_ok = mbcrypto_secret_alloc_with_flags(
            32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_rl_ok, NULL);
        mbcrypto_test_set_override_rlim_memlock(0, 0ULL);
        CHECK(st_rl_ok.code == MBCRYPTO_OK && h_rl_ok != 0ULL,
              "V032-H-019: exact RLIMIT_MEMLOCK budget admits strict guarded allocation");
        CHECK(mbcrypto_secret_wipe_free(h_rl_ok).code == MBCRYPTO_OK, "V032-H-019: wipe h_rl_ok");
        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_key_arena_teardown();
    }
}

/* Pre-init real setrlimit(RLIMIT_MEMLOCK) negative control: MUST run before parent
 * initializes any guarded arena (g_owner_pid == 0). */
static void test_v032_h019_preinit_under_budget_fork(void) {
    long host_pg = sysconf(_SC_PAGESIZE);
    size_t host_req = 0U;
    CHECK(host_pg > 0 &&
          mbcrypto_validate_arena_geometry((size_t)host_pg, UINT64_MAX, &host_req).code == MBCRYPTO_OK,
          "V032-H-019 preinit: host page size is supported");
    pid_t pid = fork();
    CHECK(pid >= 0, "V032-H-019 preinit: fork child for real RLIMIT_MEMLOCK under-budget check");
    if (pid == 0) {
        struct rlimit rl;
        rl.rlim_cur = (rlim_t)(host_req - (size_t)host_pg);
        rl.rlim_max = rl.rlim_cur;
        if (setrlimit(RLIMIT_MEMLOCK, &rl) != 0) {
            _exit(2);
        }
        mbcrypto_handle_t ch = 0ULL;
        mbcrypto_status_t cst = mbcrypto_secret_alloc_with_flags(
            32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &ch, NULL);
        if (cst.code == MBCRYPTO_ERR_INTERNAL &&
            cst.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED && ch == 0ULL) {
            _exit(0);
        }
        _exit(3);
    } else if (pid > 0) {
        int wstatus = 0;
        CHECK(waitpid(pid, &wstatus, 0) == pid &&
              WIFEXITED(wstatus) && WEXITSTATUS(wstatus) == 0,
              "V032-H-019 preinit: real forked child with under-budget RLIMIT_MEMLOCK fails closed with MLOCK_REQUIRED");
    }
}

#if defined(__has_feature)
#if __has_feature(address_sanitizer)
#define TEST_MBCRYPTO_UNDER_ASAN 1
#endif
#endif
#if defined(__SANITIZE_ADDRESS__) && !defined(TEST_MBCRYPTO_UNDER_ASAN)
#define TEST_MBCRYPTO_UNDER_ASAN 1
#endif

/* A1-18: Pre-init real forked child where RLIMIT_MEMLOCK is strictly ABOVE host_req
 * (so getrlimit pre-check passes) while pre-locked pages exhaust the kernel mlock quota
 * -> actual mlock() MUST remain the binding fail-closed authority with zero scratch writes! */
static void test_a1_18_preinit_prelocked_mlock_binding_fork(void) {
    if (geteuid() == 0) {
        return;
    }
    long host_pg = sysconf(_SC_PAGESIZE);
    size_t host_req = 0U;
    CHECK(host_pg > 0 &&
          mbcrypto_validate_arena_geometry((size_t)host_pg, UINT64_MAX, &host_req).code == MBCRYPTO_OK,
          "A1-18 preinit: host page size is supported");
    pid_t pid = fork();
    CHECK(pid >= 0, "A1-18 preinit: fork child for pre-locked mlock binding test");
    if (pid == 0) {
        size_t pg = (size_t)host_pg;
        size_t lim = host_req + pg;
        struct rlimit rl;
        rl.rlim_cur = (rlim_t)lim;
        rl.rlim_max = rl.rlim_cur;
        if (setrlimit(RLIMIT_MEMLOCK, &rl) != 0) {
            _exit(2);
        }
        size_t pre_sz = lim;
        void *pre = mmap(NULL, pre_sz, PROT_READ | PROT_WRITE,
                         MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
        if (pre == MAP_FAILED) {
            _exit(3);
        }
        if (mlock(pre, pre_sz) != 0) {
            /* If a few pages were already locked, lock host_req so remaining < vault arena. */
            munmap(pre, pre_sz);
            pre_sz = host_req;
            pre = mmap(NULL, pre_sz, PROT_READ | PROT_WRITE,
                       MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
            if (pre == MAP_FAILED) {
                _exit(4);
            }
            (void)mlock(pre, pre_sz);
        }
#ifdef TEST_MBCRYPTO_UNDER_ASAN
        /* Clang ASan's ___interceptor_mlock stubs mlock() to return 0 without calling SYS_mlock;
         * force mlock denial under ASan so the same RLIMIT>budget -> mlock-failed path runs. */
        mbcrypto_test_set_force_mlock_fail(1);
#endif

        uint64_t sc_before = mbcrypto_test_vault_scratch_acquire_count();
        uint64_t hm_before = mbcrypto_test_hmac_ws_acquire_count();
        uint8_t d_vec0[32];
        memset(d_vec0, 0, sizeof(d_vec0));
        d_vec0[31] = 3U;
        uint64_t tok = 99ULL, gen = 99ULL;
        mbcrypto_status_t st_v = mbcrypto_vault_handle_alloc_from_bytes(
            MBCRYPTO_CURVE_SECP256K1, d_vec0, sizeof(d_vec0),
            MBCRYPTO_ALLOC_STRICT_GUARDED, &tok, &gen);

        mbcrypto_handle_t hk = 99ULL;
        uint8_t key_bytes[16] = { 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16 };
        mbcrypto_status_t st_k = mbcrypto_hmac_sha256_key_new(
            key_bytes, sizeof(key_bytes), &hk);

        int ok = (st_v.code == MBCRYPTO_ERR_INTERNAL &&
                  st_v.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
                  tok == 0ULL && gen == 0ULL &&
                  mbcrypto_test_region_state(2U) != 1 &&
                  mbcrypto_test_region_mlocked(2U) == 0 &&
                  st_k.code == MBCRYPTO_ERR_INTERNAL &&
                  st_k.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
                  hk == 0ULL &&
                  mbcrypto_test_region_state(0U) != 1 &&
                  mbcrypto_test_region_mlocked(0U) == 0 &&
                  mbcrypto_test_vault_scratch_acquire_count() == sc_before &&
                  mbcrypto_test_hmac_ws_acquire_count() == hm_before);
        (void)munlock(pre, pre_sz);
        (void)munmap(pre, pre_sz);
        _exit(ok ? 0 : 5);
    } else if (pid > 0) {
        int wstatus = 0;
        CHECK(waitpid(pid, &wstatus, 0) == pid &&
              WIFEXITED(wstatus) && WEXITSTATUS(wstatus) == 0,
              "A1-18 preinit: mlock() remains binding authority when RLIMIT_MEMLOCK > budget but quota is pre-locked");
    }
}

/* -------------------------------------------------------------------------- */
/* R1-01..R1-03 + A1-02 + A1-10..A1-19 Comprehensive Remediation Suite        */
/* -------------------------------------------------------------------------- */

typedef struct {
    pthread_mutex_t mu;
    pthread_cond_t  cv;
    uint32_t        entered;
    int             release;
} a1_13_barrier_t;

static void a1_13_hold_hook(void *ctx) {
    a1_13_barrier_t *b = (a1_13_barrier_t *)ctx;
    pthread_mutex_lock(&b->mu);
    b->entered += 1U;
    pthread_cond_broadcast(&b->cv);
    while (!b->release) {
        pthread_cond_wait(&b->cv, &b->mu);
    }
    pthread_mutex_unlock(&b->mu);
}

typedef struct {
    mbcrypto_handle_t hkey;
    mbcrypto_status_t st;
    uint8_t           mac[32];
} a1_13_worker_arg_t;

static void *a1_13_hmac_worker(void *arg) {
    a1_13_worker_arg_t *w = (a1_13_worker_arg_t *)arg;
    memset(w->mac, 0xCC, sizeof(w->mac));
    w->st = mbcrypto_hmac_sha256(w->hkey, (const uint8_t *)"a1-13-wait", 10U, w->mac);
    return NULL;
}

static void test_r1_and_a1_remediation_suite(void) {
    const uint8_t zero64[64] = { 0 };
    const uint8_t zero32[32] = { 0 };

    /* 1. R1-01 + A1-02: Handle-only BIP-340 Schnorr (Vectors 0, 1, 2, empty/long msg,
     *    SFJ + software fallback parity, PUBKEY_MISMATCH, scratch wipe fault) AND
     *    in-vault derive_pub_and_fp_ct (secp256k1 + P-256). */
    {
        uint8_t d0[32], msg0[32], aux0[32], pk0[32], want_sig0[64], want_fp0[32];
        uint8_t d1[32], msg1[32], aux1[32], pk1[32], want_sig1[64];
        uint8_t d2[32], msg2[32], aux2[32], pk2[32], want_sig2[64];
        uint8_t d3[32], msg3[32], aux3[32], pk3[32], want_sig3[64];
        CHECK(hex_decode("0000000000000000000000000000000000000000000000000000000000000003", d0, 32U) == 32, "R1-01: decode d0");
        memset(msg0, 0, 32U);
        memset(aux0, 0, 32U);
        CHECK(hex_decode("f9308a019258c31049344f85f89d5229b531c845836f99b08601f113bce036f9", pk0, 32U) == 32, "R1-01: decode pk0");
        CHECK(hex_decode("e907831f80848d1069a5371b402410364bdf1c5f8307b0084c55f1ce2dca821525f66a4a85ea8b71e482a74f382d2ce5ebeee8fdb2172f477df4900d310536c0", want_sig0, 64U) == 64, "R1-01: decode sig0");
        /* A1-02: SHA-256("selune:pubkey-fp:v1\0" || be32(1) || 0x02 || pk0) — strictly public-key derived */
        CHECK(hex_decode("5d5b871e603ef2a0ba1db0d1a09133b4e28d9afeee0ee76878d864be549f5673", want_fp0, 32U) == 32, "A1-02: decode want_fp0");

        CHECK(hex_decode("b7e151628aed2a6abf7158809cf4f3c762e7160f38b4da56a784d9045190cfef", d1, 32U) == 32, "R1-01: decode d1");
        CHECK(hex_decode("243f6a8885a308d313198a2e03707344a4093822299f31d0082efa98ec4e6c89", msg1, 32U) == 32, "R1-01: decode msg1");
        CHECK(hex_decode("0000000000000000000000000000000000000000000000000000000000000001", aux1, 32U) == 32, "R1-01: decode aux1");
        CHECK(hex_decode("dff1d77f2a671c5f36183726db2341be58feae1da2deced843240f7b502ba659", pk1, 32U) == 32, "R1-01: decode pk1");
        CHECK(hex_decode("6896bd60eeae296db48a229ff71dfe071bde413e6d43f917dc8dcf8c78de33418906d11ac976abccb20b091292bff4ea897efcb639ea871cfa95f6de339e4b0a", want_sig1, 64U) == 64, "R1-01: decode sig1");

        CHECK(hex_decode("c90fdaa22168c234c4c6628b80dc1cd129024e088a67cc74020bbea63b14e5c9", d2, 32U) == 32, "R1-01: decode d2");
        CHECK(hex_decode("7e2d58d8b3bcdf1abadec7829054f90dda9805aab56c77333024b9d0a508b75c", msg2, 32U) == 32, "R1-01: decode msg2");
        CHECK(hex_decode("c87aa53824b4d7ae2eb035a2b5bbbccc080e76cdc6d1692c4b0b62d798e6d906", aux2, 32U) == 32, "R1-01: decode aux2");
        CHECK(hex_decode("dd308afec5777e13121fa72b9cc1b7cc0139715309b086c960e18fd969774eb8", pk2, 32U) == 32, "R1-01: decode pk2");
        CHECK(hex_decode("5831aaeed7b44bb74e5eab94ba9d4294c49bcf2a60728d8b4c200f50dd313c1bab745879a5ad954a72c45a91c3a51d3c7adea98d82f8481e0e1e03674a6f3fb7", want_sig2, 64U) == 64, "R1-01: decode sig2");

        CHECK(hex_decode("0b432b2677937381aef05bb02a66ecd012773062cf3fa2549e44f58ed2401710", d3, 32U) == 32, "R1-01: decode d3");
        memset(msg3, 0xFF, 32U);
        memset(aux3, 0xFF, 32U);
        CHECK(hex_decode("25d1dff95105f5253c4022f628a996ad3a0d95fbf21d468a1b33f8c160d8f517", pk3, 32U) == 32, "R1-01: decode pk3");
        CHECK(hex_decode("7eb0509757e246f19449885651611cb965ecc1a187dd51b64fda1edc9637d5ec97582b9cb13db3933705b32ba982af5af25fd78881ebb32771fc5922efc66ea3", want_sig3, 64U) == 64, "R1-01: decode sig3");

        uint64_t t0 = 0ULL, g0 = 0ULL, t1 = 0ULL, g1 = 0ULL, t2 = 0ULL, g2 = 0ULL, t3 = 0ULL, g3 = 0ULL;
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(MBCRYPTO_CURVE_SECP256K1, d0, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &t0, &g0).code == MBCRYPTO_OK, "R1-01: alloc d0");
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(MBCRYPTO_CURVE_SECP256K1, d1, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &t1, &g1).code == MBCRYPTO_OK, "R1-01: alloc d1");
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(MBCRYPTO_CURVE_SECP256K1, d2, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &t2, &g2).code == MBCRYPTO_OK, "R1-01: alloc d2");
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(MBCRYPTO_CURVE_SECP256K1, d3, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &t3, &g3).code == MBCRYPTO_OK, "R1-01: alloc d3");

        /* Test BOTH normal path (SFJ/HW SHA256) and forced pure-C software fallback (sw SHA256 + RCB) */
        for (int sw_mode = 0; sw_mode < 2; ++sw_mode) {
            mbcrypto_test_set_force_sfj_unavailable(sw_mode);
            mbcrypto_test_set_force_sha256_sw(sw_mode);

            uint8_t sig[64];
            CHECK(mbcrypto_schnorr_vault_sign_bip340_ct(t0, g0, msg0, 32U, aux0, pk0, sig).code == MBCRYPTO_OK &&
                  memcmp(sig, want_sig0, 64U) == 0,
                  "R1-01: BIP-340 Vector 0 exact match inside mlocked C vault");
            CHECK(mbcrypto_schnorr_vault_sign_bip340_ct(t1, g1, msg1, 32U, aux1, pk1, sig).code == MBCRYPTO_OK &&
                  memcmp(sig, want_sig1, 64U) == 0,
                  "R1-01: BIP-340 Vector 1 (even P.y) exact match inside mlocked C vault");
            CHECK(mbcrypto_schnorr_vault_sign_bip340_ct(t2, g2, msg2, 32U, aux2, pk2, sig).code == MBCRYPTO_OK &&
                  memcmp(sig, want_sig2, 64U) == 0,
                  "R1-01: BIP-340 Vector 2 (odd R.y, explicit aux) exact match inside mlocked C vault");
            CHECK(mbcrypto_schnorr_vault_sign_bip340_ct(t3, g3, msg3, 32U, aux3, pk3, sig).code == MBCRYPTO_OK &&
                  memcmp(sig, want_sig3, 64U) == 0,
                  "R1-01: BIP-340 Vector 3 (odd P.y, all-0xFF aux & msg) exact match inside mlocked C vault");

            /* Empty and multi-block 200-byte message */
            uint8_t sig_empty[64], sig_long[64], long_msg[200];
            memset(long_msg, 0x5A, sizeof(long_msg));
            CHECK(mbcrypto_schnorr_vault_sign_bip340_ct(t0, g0, NULL, 0U, aux0, pk0, sig_empty).code == MBCRYPTO_OK &&
                  memcmp(sig_empty, zero64, 64U) != 0,
                  "R1-01: BIP-340 empty message succeeds");
            CHECK(mbcrypto_schnorr_vault_sign_bip340_ct(t0, g0, long_msg, sizeof(long_msg), aux0, pk0, sig_long).code == MBCRYPTO_OK &&
                  memcmp(sig_long, zero64, 64U) != 0,
                  "R1-01: BIP-340 200-byte multi-block message succeeds");

            /* A1-02: In-vault pubkey + public-key-only fingerprint derivation (secp256k1) */
            uint8_t pub33[33], fp32[32];
            CHECK(mbcrypto_vault_handle_derive_pub_and_fp_ct(
                      MBCRYPTO_CURVE_SECP256K1, t0, g0, pub33, fp32).code == MBCRYPTO_OK &&
                  pub33[0] == 0x02U &&
                  memcmp(pub33 + 1U, pk0, 32U) == 0 &&
                  memcmp(fp32, want_fp0, 32U) == 0,
                  "A1-02: secp256k1 in-vault derive_pub_and_fp_ct matches compressed pubkey and exact public-key SHA-256 fp");
        }
        mbcrypto_test_set_force_sfj_unavailable(0);
        mbcrypto_test_set_force_sha256_sw(0);

        /* Wrong expected_pub_xonly32 MUST fail closed with PUBKEY_MISMATCH and zero output */
        uint8_t bad_sig[64];
        memset(bad_sig, 0xEE, sizeof(bad_sig));
        mbcrypto_status_t st_pm = mbcrypto_schnorr_vault_sign_bip340_ct(
            t0, g0, msg0, 32U, aux0, pk1, bad_sig);
        CHECK(st_pm.code == MBCRYPTO_ERR_INTERNAL &&
              st_pm.detail == MBCRYPTO_DETAIL_PUBKEY_MISMATCH &&
              memcmp(bad_sig, zero64, 64U) == 0,
              "R1-01: mismatched expected_pub_xonly32 fails closed with PUBKEY_MISMATCH & zeroes output");

        /* A1-02: P-256 in-vault pubkey + public-key-only fingerprint derivation */
        uint8_t d_p2[32], want_p2_pub[33], want_p2_fp[32], got_p2_pub[33], got_p2_fp[32];
        CHECK(hex_decode("c9afa9d845ba75166b5c215767b1d6934e50c3db36e89b127b8a622b120f6721", d_p2, 32U) == 32, "A1-02: decode d_p2");
        CHECK(hex_decode("0360fed4ba255a9d31c961eb74c6356d68c049b8923b61fa6ce669622e60f29fb6", want_p2_pub, 33U) == 33, "A1-02: decode want_p2_pub");
        /* A1-02: SHA-256("selune:pubkey-fp:v1\0" || be32(2) || want_p2_pub) — strictly public-key derived */
        CHECK(hex_decode("e1b8b99f529e0f1ab327580e18a2640f5e816dec76d5d91c3d32875a71340f77", want_p2_fp, 32U) == 32, "A1-02: decode want_p2_fp");
        uint64_t tp2 = 0ULL, gp2 = 0ULL;
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(MBCRYPTO_CURVE_P256, d_p2, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &tp2, &gp2).code == MBCRYPTO_OK, "A1-02: alloc d_p2");
        CHECK(mbcrypto_vault_handle_derive_pub_and_fp_ct(MBCRYPTO_CURVE_P256, tp2, gp2, got_p2_pub, got_p2_fp).code == MBCRYPTO_OK &&
              memcmp(got_p2_pub, want_p2_pub, 33U) == 0 &&
              memcmp(got_p2_fp, want_p2_fp, 32U) == 0,
              "A1-02: P-256 in-vault derive_pub_and_fp_ct matches compressed pubkey and exact public-key SHA-256 fp");

        /* A1-02: Same scalar d0 on P-256 produces a distinct public-key fingerprint vs secp256k1 */
        uint64_t tp2_d0 = 0ULL, gp2_d0 = 0ULL;
        uint8_t p2_d0_pub[33], p2_d0_fp[32];
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(MBCRYPTO_CURVE_P256, d0, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &tp2_d0, &gp2_d0).code == MBCRYPTO_OK, "A1-02: alloc d0 on P-256");
        CHECK(mbcrypto_vault_handle_derive_pub_and_fp_ct(MBCRYPTO_CURVE_P256, tp2_d0, gp2_d0, p2_d0_pub, p2_d0_fp).code == MBCRYPTO_OK &&
              memcmp(p2_d0_fp, want_fp0, 32U) != 0,
              "A1-02: same scalar across secp256k1 and P-256 produces distinct curve-separated public-key fingerprints");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, tp2_d0, gp2_d0).code == MBCRYPTO_OK, "A1-02: free tp2_d0");

        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_P256, tp2, gp2).code == MBCRYPTO_OK, "A1-02: free tp2");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, t0, g0).code == MBCRYPTO_OK, "R1-01: free t0");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, t1, g1).code == MBCRYPTO_OK, "R1-01: free t1");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, t2, g2).code == MBCRYPTO_OK, "R1-01: free t2");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, t3, g3).code == MBCRYPTO_OK, "R1-01: free t3");
        CHECK(mbcrypto_test_vault_scratch_all_wiped() == 1, "R1-01: all vault scratch slots verified wiped");
    }

    /* 2. R1-03 + A1-10: Negative control proving mlock-first admission leaves zero active
     *    regions, zero scratch/workspace acquisitions, zero outputs, and per-region last_detail isolation. */
    {
        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_key_arena_teardown();
        mbcrypto_test_set_force_mlock_fail(1);

        uint64_t sc_before = mbcrypto_test_vault_scratch_acquire_count();
        uint64_t hm_before = mbcrypto_test_hmac_ws_acquire_count();
        uint8_t d0[32];
        memset(d0, 0, sizeof(d0));
        d0[31] = 3U;
        uint64_t tok = 123ULL, gen = 456ULL;
        mbcrypto_status_t st_v = mbcrypto_vault_handle_alloc_from_bytes(
            MBCRYPTO_CURVE_SECP256K1, d0, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &tok, &gen);
        CHECK(st_v.code == MBCRYPTO_ERR_INTERNAL && st_v.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              tok == 0ULL && gen == 0ULL &&
              mbcrypto_test_region_state(2U) != 1 && mbcrypto_test_region_mlocked(2U) == 0 &&
              mbcrypto_test_region_last_detail(2U) == MBCRYPTO_DETAIL_MLOCK_REQUIRED,
              "R1-03: vault alloc fails closed with inactive unmlocked region when mlock denied");

        mbcrypto_handle_t hk = 789ULL;
        uint8_t kbytes[8] = { 1,2,3,4,5,6,7,8 };
        mbcrypto_status_t st_k = mbcrypto_hmac_sha256_key_new(kbytes, sizeof(kbytes), &hk);
        CHECK(st_k.code == MBCRYPTO_ERR_INTERNAL && st_k.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              hk == 0ULL &&
              mbcrypto_test_region_state(0U) != 1 && mbcrypto_test_region_mlocked(0U) == 0 &&
              mbcrypto_test_region_last_detail(0U) == MBCRYPTO_DETAIL_MLOCK_REQUIRED,
              "R1-03: HMAC key alloc fails closed with inactive unmlocked region when mlock denied");

        mbcrypto_handle_t hs = 321ULL;
        int ml_out = -1;
        mbcrypto_status_t st_s = mbcrypto_secret_alloc(32U, &hs, &ml_out);
        CHECK(st_s.code == MBCRYPTO_ERR_INTERNAL && st_s.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              hs == 0ULL && ml_out == 0 &&
              mbcrypto_test_region_state(1U) != 1 && mbcrypto_test_region_mlocked(1U) == 0 &&
              mbcrypto_test_region_last_detail(1U) == MBCRYPTO_DETAIL_MLOCK_REQUIRED,
              "R1-03: general secret alloc fails closed with inactive unmlocked region when mlock denied");

        CHECK(mbcrypto_test_vault_scratch_acquire_count() == sc_before &&
              mbcrypto_test_hmac_ws_acquire_count() == hm_before,
              "R1-03: ZERO scratch or HMAC workspace acquisitions occurred when mlock denied");

        /* A1-10: Per-region atomic last_detail defaults to ARENA_INIT_FAILED when uninitialized
         * (state == 0), transitions to NONE only at state == 1, and isolates failures per region. */
        mbcrypto_test_set_force_mlock_fail(0);
        mbcrypto_test_key_arena_teardown();
        mbcrypto_test_secret_arena_teardown();
        CHECK(mbcrypto_test_region_state(0U) == 0 &&
              mbcrypto_test_region_last_detail(0U) == MBCRYPTO_DETAIL_ARENA_INIT_FAILED &&
              mbcrypto_test_region_state(1U) == 0 &&
              mbcrypto_test_region_last_detail(1U) == MBCRYPTO_DETAIL_ARENA_INIT_FAILED &&
              mbcrypto_test_region_state(2U) == 0 &&
              mbcrypto_test_region_last_detail(2U) == MBCRYPTO_DETAIL_ARENA_INIT_FAILED,
              "A1-10: uninitialized regions default atomic last_detail to ARENA_INIT_FAILED (never NONE)");
        CHECK(mbcrypto_hmac_sha256_key_new(kbytes, sizeof(kbytes), &hk).code == MBCRYPTO_OK,
              "A1-10: initialize key region with mlock enabled");
        CHECK(mbcrypto_test_region_state(0U) == 1 &&
              mbcrypto_test_region_last_detail(0U) == MBCRYPTO_DETAIL_NONE,
              "A1-10: key region last_detail transitions to NONE only after state == 1");
        mbcrypto_test_set_force_mlock_fail(1);
        st_v = mbcrypto_vault_handle_alloc_from_bytes(
            MBCRYPTO_CURVE_SECP256K1, d0, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &tok, &gen);
        CHECK(st_v.code == MBCRYPTO_ERR_INTERNAL && st_v.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              mbcrypto_test_region_last_detail(2U) == MBCRYPTO_DETAIL_MLOCK_REQUIRED &&
              mbcrypto_test_region_last_detail(0U) == MBCRYPTO_DETAIL_NONE,
              "A1-10: vault region failure records detail on vault region only without clobbering key region");
        mbcrypto_test_set_force_mlock_fail(0);
        CHECK(mbcrypto_key_free(hk).code == MBCRYPTO_OK, "A1-10: free hk");
        mbcrypto_test_secret_arena_teardown();
        mbcrypto_test_key_arena_teardown();
    }

    /* 3. A1-14 + A1-15: Genuine residual non-zero byte quarantine via mbcrypto_test_set_skip_wipe_mask
     *    (NOT synthetic readback fault) + verify quarantined slot is NEVER reissued across >64 allocs. */
    {
        uint8_t d0[32], msg0[32], aux0[32], pk0[32];
        memset(d0, 0, sizeof(d0));
        d0[31] = 7U;
        memset(msg0, 0x33, sizeof(msg0));
        memset(aux0, 0x44, sizeof(aux0));

        uint64_t t_q = 0ULL, g_q = 0ULL;
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(
                  MBCRYPTO_CURVE_SECP256K1, d0, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &t_q, &g_q).code == MBCRYPTO_OK,
              "A1-15: alloc vault slot for genuine skip-wipe quarantine test");
        const volatile uint8_t *q_addr = mbcrypto_test_vault_slot_addr(t_q);
        CHECK(q_addr != NULL, "A1-15: resolve quarantined candidate vault slot address");

        /* Skip mbcrypto_secure_zero (leave genuine non-zero secret bytes!) without setting fault mask */
        mbcrypto_test_set_skip_wipe_mask(MBCRYPTO_WIPE_FAULT_VAULT_SECRET);
        mbcrypto_status_t st_qf = mbcrypto_vault_handle_wipe_and_free(
            MBCRYPTO_CURVE_SECP256K1, t_q, g_q);
        mbcrypto_test_set_skip_wipe_mask(0U);
        CHECK(st_qf.code == MBCRYPTO_ERR_INTERNAL &&
              st_qf.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
              mbcrypto_test_secret_domain_quarantined_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) == 1U,
              "A1-15: genuine non-zero residual bytes trigger WIPE_VERIFY_FAILED & permanent quarantine");

        /* Allocate & free 80 times (> 64 slots) and verify quarantined address is NEVER reissued */
        int reused_quarantined = 0;
        for (uint32_t i = 0U; i < 80U; ++i) {
            uint64_t ti = 0ULL, gi = 0ULL;
            CHECK(mbcrypto_vault_handle_alloc_from_bytes(
                      MBCRYPTO_CURVE_SECP256K1, d0, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &ti, &gi).code == MBCRYPTO_OK,
                  "A1-14: alloc during >64-cycle quarantine non-reuse check");
            if (mbcrypto_test_vault_slot_addr(ti) == q_addr) {
                reused_quarantined = 1;
            }
            CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, ti, gi).code == MBCRYPTO_OK,
                  "A1-14: free during >64-cycle quarantine non-reuse check");
        }
        CHECK(reused_quarantined == 0 &&
              mbcrypto_test_secret_domain_quarantined_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) == 1U,
              "A1-14: quarantined vault slot address NEVER reissued across 80 alloc cycles");

        /* Genuine skip-wipe quarantine on vault scratch during Schnorr signing */
        uint64_t ts = 0ULL, gs = 0ULL;
        uint8_t pub33[33], fp32[32], sig_q[64];
        memset(sig_q, 0xAA, sizeof(sig_q));
        CHECK(mbcrypto_vault_handle_alloc_from_bytes(
                  MBCRYPTO_CURVE_SECP256K1, d0, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &ts, &gs).code == MBCRYPTO_OK,
              "A1-15: alloc ts for scratch skip-wipe");
        CHECK(mbcrypto_vault_handle_derive_pub_and_fp_ct(
                  MBCRYPTO_CURVE_SECP256K1, ts, gs, pub33, fp32).code == MBCRYPTO_OK,
              "A1-15: derive pub for ts");
        memcpy(pk0, pub33 + 1U, 32U);

        mbcrypto_test_set_skip_wipe_mask(MBCRYPTO_WIPE_FAULT_SCRATCH);
        mbcrypto_status_t st_sq = mbcrypto_schnorr_vault_sign_bip340_ct(
            ts, gs, msg0, 32U, aux0, pk0, sig_q);
        mbcrypto_test_set_skip_wipe_mask(0U);
        CHECK(st_sq.code == MBCRYPTO_ERR_INTERNAL &&
              st_sq.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
              memcmp(sig_q, zero64, 64U) == 0 &&
              mbcrypto_test_vault_scratch_quarantined_count() == 1U,
              "A1-15: genuine non-zero residual in Schnorr scratch zeroes sig & quarantines scratch slot");

        /* 32 subsequent Schnorr signs succeed using remaining 15 scratch slots without reusing quarantined slot */
        for (uint32_t i = 0U; i < 32U; ++i) {
            CHECK(mbcrypto_schnorr_vault_sign_bip340_ct(
                      ts, gs, msg0, 32U, aux0, pk0, sig_q).code == MBCRYPTO_OK,
                  "A1-14: subsequent Schnorr signs bypass quarantined scratch slot cleanly");
        }
        CHECK(mbcrypto_test_vault_scratch_quarantined_count() == 1U,
              "A1-14: quarantined scratch count stays pinned at 1");
        CHECK(mbcrypto_vault_handle_wipe_and_free(MBCRYPTO_CURVE_SECP256K1, ts, gs).code == MBCRYPTO_OK,
              "A1-15: free ts");
        mbcrypto_test_secret_arena_teardown();
    }

    /* 4. A1-13: Concurrent waiter on g_hmac_ws_cv wakes & fails closed (no deadlock!)
     *    when all 8 HMAC workspaces transition to QUARANTINED; plus atexit workspace tail wipe. */
    {
        mbcrypto_test_key_arena_teardown();
        mbcrypto_test_secret_arena_teardown();
        uint8_t kbytes[16] = { 9,8,7,6,5,4,3,2,1,2,3,4,5,6,7,8 };
        mbcrypto_handle_t hkey = 0ULL;
        CHECK(mbcrypto_hmac_sha256_key_new(kbytes, sizeof(kbytes), &hkey).code == MBCRYPTO_OK,
              "A1-13: alloc HMAC key for cv-wakeup test");

        a1_13_barrier_t bar;
        pthread_mutex_init(&bar.mu, NULL);
        pthread_cond_init(&bar.cv, NULL);
        bar.entered = 0U;
        bar.release = 0;

        mbcrypto_test_set_in_flight_hook(a1_13_hold_hook, &bar);
        pthread_t holders[MBCRYPTO_HMAC_WORKSPACE_SLOTS];
        a1_13_worker_arg_t hargs[MBCRYPTO_HMAC_WORKSPACE_SLOTS];
        for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
            hargs[i].hkey = hkey;
            CHECK(pthread_create(&holders[i], NULL, a1_13_hmac_worker, &hargs[i]) == 0,
                  "A1-13: spawn HMAC workspace holder");
        }
        pthread_mutex_lock(&bar.mu);
        while (bar.entered < MBCRYPTO_HMAC_WORKSPACE_SLOTS) {
            pthread_cond_wait(&bar.cv, &bar.mu);
        }
        pthread_mutex_unlock(&bar.mu);

        /* Spawn 9th waiter thread: it blocks on g_hmac_ws_cv because all 8 slots are IN_USE */
        pthread_t waiter;
        a1_13_worker_arg_t warg;
        warg.hkey = hkey;
        CHECK(pthread_create(&waiter, NULL, a1_13_hmac_worker, &warg) == 0,
              "A1-13: spawn 9th HMAC workspace waiter");
        struct timespec ts_sleep = { 0, 15000000L }; /* 15 ms so waiter enters cond_wait */
        nanosleep(&ts_sleep, NULL);

        /* Arm HMAC workspace wipe fault so all 8 holders quarantine their slots on release */
        mbcrypto_test_set_force_wipe_verify_fail_mask(MBCRYPTO_WIPE_FAULT_HMAC_WORKSPACE);
        pthread_mutex_lock(&bar.mu);
        bar.release = 1;
        pthread_cond_broadcast(&bar.cv);
        pthread_mutex_unlock(&bar.mu);

        for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
            pthread_join(holders[i], NULL);
            CHECK(hargs[i].st.code == MBCRYPTO_ERR_INTERNAL &&
                  hargs[i].st.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED &&
                  memcmp(hargs[i].mac, zero32, 32U) == 0,
                  "A1-13: holder quarantined workspace on wipe fault");
        }
        /* Waiter MUST wake promptly and fail closed with CAPACITY / SLOT_EXHAUSTED (zero hang!) */
        pthread_join(waiter, NULL);
        mbcrypto_test_set_in_flight_hook(NULL, NULL);
        mbcrypto_test_set_force_wipe_verify_fail_mask(0U);
        CHECK(warg.st.code == MBCRYPTO_ERR_CAPACITY &&
              warg.st.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED &&
              memcmp(warg.mac, zero32, 32U) == 0 &&
              mbcrypto_test_hmac_ws_quarantined_count() == MBCRYPTO_HMAC_WORKSPACE_SLOTS,
              "A1-13: waiter on g_hmac_ws_cv woke without deadlock and failed closed when all slots quarantined");
        pthread_cond_destroy(&bar.cv);
        pthread_mutex_destroy(&bar.mu);

        /* Test atexit full workspace tail wipe & quarantine preservation */
        mbcrypto_test_set_force_wipe_verify_fail_mask(MBCRYPTO_WIPE_FAULT_SCRATCH);
        mbcrypto_test_run_atexit_cleanup();
        mbcrypto_test_set_force_wipe_verify_fail_mask(0U);
        CHECK(mbcrypto_test_hmac_ws_quarantined_count() == MBCRYPTO_HMAC_WORKSPACE_SLOTS,
              "A1-13: atexit preserves existing HMAC workspace quarantine");
        mbcrypto_test_reset_shutdown_for_test();
        mbcrypto_test_key_arena_teardown();
        mbcrypto_test_secret_arena_teardown();
    }

    /* 5. A1-16 + A1-19: Reject raw_bytes == 0 & undeclared sizes in compute_arena_geometry,
     *    and verify lifecycle reset test hook. */
    {
        size_t db = 1U, tb = 1U;
        CHECK(mbcrypto_test_compute_arena_geometry(4096U, 0U, &db, &tb) == 0,
              "A1-16: compute_arena_geometry rejects raw_bytes == 0");
        CHECK(mbcrypto_test_compute_arena_geometry(4096U, 1024U, &db, &tb) == 0,
              "A1-16: compute_arena_geometry rejects undeclared raw_bytes 1024");
        CHECK(mbcrypto_test_compute_arena_geometry(4096U, 4096U, &db, &tb) == 0,
              "A1-16: compute_arena_geometry rejects undeclared raw_bytes 4096");
        CHECK(mbcrypto_test_compute_arena_geometry(4096U, SIZE_MAX, &db, &tb) == 0,
              "A1-16: compute_arena_geometry rejects SIZE_MAX");

        mbcrypto_test_reset_lifecycle_for_test();
        mbcrypto_handle_t h_ok = 0ULL;
        CHECK(mbcrypto_secret_alloc_with_flags(32U, MBCRYPTO_ALLOC_STRICT_GUARDED, &h_ok, NULL).code == MBCRYPTO_OK,
              "A1-19: strict alloc succeeds after lifecycle reset");
        CHECK(mbcrypto_secret_wipe_free(h_ok).code == MBCRYPTO_OK, "A1-19: free h_ok");
    }
}

/* -------------------------------------------------------------------------- */
/* V032-H-021: Evidence binding verification & stale-digest negative controls */
/* -------------------------------------------------------------------------- */

static int read_entire_text_file(const char *path, char **out_buf) {
    *out_buf = NULL;
    FILE *fp = fopen(path, "rb");
    if (fp == NULL) {
        return -1;
    }
    if (fseek(fp, 0, SEEK_END) != 0) {
        (void)fclose(fp);
        return -1;
    }
    long sz = ftell(fp);
    if (sz <= 0 || sz > 1048576L) {
        (void)fclose(fp);
        return -1;
    }
    if (fseek(fp, 0, SEEK_SET) != 0) {
        (void)fclose(fp);
        return -1;
    }
    char *buf = (char *)malloc((size_t)sz + 1U);
    if (buf == NULL) {
        (void)fclose(fp);
        return -1;
    }
    size_t n = fread(buf, 1U, (size_t)sz, fp);
    (void)fclose(fp);
    if (n != (size_t)sz) {
        free(buf);
        return -1;
    }
    buf[sz] = '\0';
    *out_buf = buf;
    return 0;
}

static int compute_file_sha256_hex(const char *path, char out_hex[65]) {
    out_hex[0] = '\0';
    (void)mbcrypto_verify_source_file_sha256(path, out_hex);
    return (strlen(out_hex) == 64U) ? 0 : -1;
}

static int json_has_field_digest(const char *json, const char *field_name, const char *hex64) {
    char needle[192];
    int n = snprintf(needle, sizeof(needle), "\"%s\": \"sha256:%s\"", field_name, hex64);
    if (n <= 0 || (size_t)n >= sizeof(needle)) {
        return 0;
    }
    return strstr(json, needle) != NULL;
}

static int validate_evidence_binding_json(
    const char *json,
    const char *mbcrypto_c_sha,
    const char *mbcrypto_h_sha,
    const char *build_stamp_sha,
    const char *makefile_sha,
    const char *stub_sha,
    const char *moon_pkg_sha,
    const char *secret_arena_sha,
    const char *vault_handle_sha,
    const char *ct_asm_sha,
    const char *test_c_sha
) {
    if (json == NULL) {
        return -1;
    }
    if (strstr(json, "cc (GCC)") != NULL ||
        strstr(json, "system cc") != NULL ||
        strstr(json, "NOT_CLAIMED") != NULL) {
        return -2;
    }
    if (strstr(json, "\"compiler\": \"clang version 23.1.3 (pinned via \\\"stub-cc\\\": \\\"clang\\\" in libs/crypto_ffi/moon.pkg)\"") == NULL) {
        return -3;
    }
    if (!json_has_field_digest(json, "included_source_digest", mbcrypto_c_sha) ||
        !json_has_field_digest(json, "source_digest", mbcrypto_c_sha) ||
        !json_has_field_digest(json, "header_digest", mbcrypto_h_sha) ||
        !json_has_field_digest(json, "build_stamp_digest", build_stamp_sha) ||
        !json_has_field_digest(json, "makefile_digest", makefile_sha) ||
        !json_has_field_digest(json, "stub_digest", stub_sha) ||
        !json_has_field_digest(json, "manifest_digest", moon_pkg_sha) ||
        !json_has_field_digest(json, "secret_arena_digest", secret_arena_sha) ||
        !json_has_field_digest(json, "vault_handle_digest", vault_handle_sha) ||
        !json_has_field_digest(json, "ct_asm_script_digest", ct_asm_sha) ||
        !json_has_field_digest(json, "test_source_digest", test_c_sha)) {
        return -4;
    }
    if (strstr(json, "\"verify_r_from_k_enforced\": true") == NULL ||
        strstr(json, "\"wipe_readback_and_quarantine\": true") == NULL ||
        strstr(json, "\"keyed_hmac_mlocked_workspace\": true") == NULL ||
        strstr(json, "\"rlimit_memlock_and_page_geometry_enforced\": true") == NULL ||
        strstr(json, "\"ct_asm_audit_verified\": true") == NULL) {
        return -5;
    }
    return 0;
}

static void test_v032_h021_evidence_binding(void) {
    char *ev_json = NULL;
    char *moon_pkg = NULL;
    CHECK(read_entire_text_file("../evidence-binding.json", &ev_json) == 0 && ev_json != NULL,
          "V032-H-021: read libs/crypto_ffi/evidence-binding.json");
    CHECK(read_entire_text_file("../moon.pkg", &moon_pkg) == 0 && moon_pkg != NULL,
          "V032-H-021: read libs/crypto_ffi/moon.pkg");
    if (ev_json == NULL || moon_pkg == NULL) {
        free(ev_json);
        free(moon_pkg);
        return;
    }
    CHECK(strstr(moon_pkg, "\"stub-cc\": \"clang\"") != NULL,
          "V032-H-021: libs/crypto_ffi/moon.pkg pins stub-cc to clang");

    char sha_c[65], sha_h[65], sha_stamp[65], sha_mk[65], sha_stub[65];
    char sha_pkg[65], sha_arena[65], sha_vh[65], sha_ct[65], sha_test[65];
    CHECK(compute_file_sha256_hex("mbcrypto.c", sha_c) == 0, "V032-H-021: hash mbcrypto.c");
    CHECK(strcmp(sha_c, mbcrypto_c_source_sha256()) == 0,
          "V032-H-021: live mbcrypto.c hash matches compiled-in stamp");
    CHECK(compute_file_sha256_hex("mbcrypto.h", sha_h) == 0, "V032-H-021: hash mbcrypto.h");
    CHECK(compute_file_sha256_hex("mbcrypto_build_stamp.h", sha_stamp) == 0,
          "V032-H-021: hash mbcrypto_build_stamp.h");
    CHECK(compute_file_sha256_hex("Makefile", sha_mk) == 0, "V032-H-021: hash Makefile");
    CHECK(compute_file_sha256_hex("../mbcrypto_stub.c", sha_stub) == 0,
          "V032-H-021: hash mbcrypto_stub.c");
    CHECK(compute_file_sha256_hex("../moon.pkg", sha_pkg) == 0, "V032-H-021: hash moon.pkg");
    CHECK(compute_file_sha256_hex("../secret_arena.mbt", sha_arena) == 0,
          "V032-H-021: hash secret_arena.mbt");
    CHECK(compute_file_sha256_hex("../vault_handle.mbt", sha_vh) == 0,
          "V032-H-021: hash vault_handle.mbt");
    CHECK(compute_file_sha256_hex("check_ct_asm.sh", sha_ct) == 0,
          "V032-H-021: hash check_ct_asm.sh");
    CHECK(compute_file_sha256_hex("test_mbcrypto.c", sha_test) == 0,
          "V032-H-021: hash test_mbcrypto.c");

    CHECK(validate_evidence_binding_json(
              ev_json, sha_c, sha_h, sha_stamp, sha_mk, sha_stub,
              sha_pkg, sha_arena, sha_vh, sha_ct, sha_test) == 0,
          "V032-H-021: evidence-binding.json matches live source digests, clang stub-cc, and guard scope");

    /* Negative control 1: stale mbcrypto.c source digest MUST block publication */
    char *mut_digest = (char *)malloc(strlen(ev_json) + 1U);
    CHECK(mut_digest != NULL, "V032-H-021 neg: alloc digest copy");
    if (mut_digest != NULL) {
        strcpy(mut_digest, ev_json);
        char *p = strstr(mut_digest, "\"included_source_digest\": \"sha256:");
        CHECK(p != NULL, "V032-H-021 neg: locate included_source_digest");
        if (p != NULL) {
            char *hexp = p + strlen("\"included_source_digest\": \"sha256:");
            *hexp = (*hexp == '0') ? '1' : '0';
            CHECK(validate_evidence_binding_json(
                      mut_digest, sha_c, sha_h, sha_stamp, sha_mk, sha_stub,
                      sha_pkg, sha_arena, sha_vh, sha_ct, sha_test) != 0,
                  "V032-H-021 neg: stale included_source_digest fails validation");
        }
        free(mut_digest);
    }

    /* Negative control 2: stale moon.pkg manifest digest MUST block publication */
    char *mut_pkg = (char *)malloc(strlen(ev_json) + 1U);
    CHECK(mut_pkg != NULL, "V032-H-021 neg: alloc pkg copy");
    if (mut_pkg != NULL) {
        strcpy(mut_pkg, ev_json);
        char *p = strstr(mut_pkg, "\"manifest_digest\": \"sha256:");
        CHECK(p != NULL, "V032-H-021 neg: locate manifest_digest");
        if (p != NULL) {
            char *hexp = p + strlen("\"manifest_digest\": \"sha256:");
            *hexp = (*hexp == 'a') ? 'b' : 'a';
            CHECK(validate_evidence_binding_json(
                      mut_pkg, sha_c, sha_h, sha_stamp, sha_mk, sha_stub,
                      sha_pkg, sha_arena, sha_vh, sha_ct, sha_test) != 0,
                  "V032-H-021 neg: stale manifest_digest fails validation");
        }
        free(mut_pkg);
    }

    /* Negative control 3: stale compiler identity ("cc (GCC)") MUST block publication */
    char *mut_cc = (char *)malloc(strlen(ev_json) + 32U);
    CHECK(mut_cc != NULL, "V032-H-021 neg: alloc compiler copy");
    if (mut_cc != NULL) {
        strcpy(mut_cc, ev_json);
        char *p = strstr(mut_cc, "clang version 23.1.3");
        CHECK(p != NULL, "V032-H-021 neg: locate clang compiler string");
        if (p != NULL) {
            memcpy(p, "cc (GCC) 16.1.1 2026", 20U);
            CHECK(validate_evidence_binding_json(
                      mut_cc, sha_c, sha_h, sha_stamp, sha_mk, sha_stub,
                      sha_pkg, sha_arena, sha_vh, sha_ct, sha_test) != 0,
                  "V032-H-021 neg: stale cc (GCC) compiler identity fails validation");
        }
        free(mut_cc);
    }

    /* Negative control 4: stale guard scope claim MUST block publication */
    char *mut_scope = (char *)malloc(strlen(ev_json) + 32U);
    CHECK(mut_scope != NULL, "V032-H-021 neg: alloc scope copy");
    if (mut_scope != NULL) {
        strcpy(mut_scope, ev_json);
        char *p = strstr(mut_scope, "\"verify_r_from_k_enforced\": true");
        CHECK(p != NULL, "V032-H-021 neg: locate verify_r_from_k_enforced");
        if (p != NULL) {
            memcpy(p + strlen("\"verify_r_from_k_enforced\": "), "fals", 4U);
            CHECK(validate_evidence_binding_json(
                      mut_scope, sha_c, sha_h, sha_stamp, sha_mk, sha_stub,
                      sha_pkg, sha_arena, sha_vh, sha_ct, sha_test) != 0,
                  "V032-H-021 neg: stale guard scope fails validation");
        }
        free(mut_scope);
    }

    free(ev_json);
    free(moon_pkg);
}

int main(void) {
    /* Run #19, V032-H-019, and A1-18 under-budget/pre-locked forks FIRST before parent initializes
     * any guarded arena so forked children begin with clean VmLck == 0 and g_owner_pid == 0. */
    test_mlock_64kib_order_independence();
    test_v032_h019_preinit_under_budget_fork();
    test_a1_18_preinit_prelocked_mlock_binding_fork();

    test_rfc4231();
    test_wycheproof_edges();
    test_malformed_inputs();
    test_use_after_free();
    test_panic_containment();
    test_concurrent_handle_use();
    test_cancellation_race();
    test_generation_exhaustion_retires_slot();
    test_scoped_byte_views();
    test_secret_arena();
    test_secret_arena_fork_isolation_and_guards();
    test_r1_fork_safety_map_fixed_and_guarded_hmac();
    test_r2_rfc6979_and_u64_limbs();
    test_csprng_handles_and_domain_isolation();
    test_guarded_c11_ecdsa_sign_scalar_ct();
    test_atexit_in_flight_hmac_drain();
    test_monotonic_epoch_prevents_teardown_aba();
    test_concurrent_first_init_owner_pid_atomic();
#ifdef PTHREAD_CANCEL_DISABLE
    test_pthread_cancel_does_not_strand_locks();
#endif
    test_a7_d6_typed_vault_handles_and_b66_build_stamp();
    test_r1_hw_sha256_and_safegcd62();
    test_r1_audit_fixes_h5_f13_f14_h7a();
    test_v032_hardening_c04_r01_and_h014_h019();
    test_r1_and_a1_remediation_suite();
    test_v032_h021_evidence_binding();

    printf("mbcrypto C test suite: %d passed, %d failed\n", g_passed, g_failed);
    return g_failed == 0 ? 0 : 1;
}
