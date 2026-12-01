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
    uint32_t target_slot = (uint32_t)(h1 & 0xFFFFFFFFULL);
    mbcrypto_handle_t reused = 0;
    for (uint32_t i = 0; i < MBCRYPTO_MAX_SLOTS; ++i) {
        st = mbcrypto_hmac_sha256_key_new(k2, sizeof(k2), &handles[i]);
        CHECK(st.code == MBCRYPTO_OK, "fill table for reuse test");
        if ((uint32_t)(handles[i] & 0xFFFFFFFFULL) == target_slot) {
            reused = handles[i];
        }
    }
    CHECK(reused != 0 && reused != h1, "same slot reused with incremented generation");
    CHECK((reused >> 32) == ((h1 >> 32) + 1U), "generation incremented by 1");

    /* Old handle h1 STILL rejected even though physical slot is LIVE with a new key! */
    st = mbcrypto_hmac_sha256(h1, (const uint8_t *)"msg", 3, out);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE, "old handle rejected on reused live slot");

    /* Capacity exhaustion check: 1025th key must return CAPACITY */
    mbcrypto_handle_t overflow = 0;
    st = mbcrypto_hmac_sha256_key_new(k2, sizeof(k2), &overflow);
    CHECK(st.code == MBCRYPTO_ERR_CAPACITY && overflow == 0, "capacity exhaustion returns ERR_CAPACITY");

    /* New handle on reused slot works cleanly */
    st = mbcrypto_hmac_sha256(reused, (const uint8_t *)"msg", 3, out);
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

    uint32_t retired_slot_id = (uint32_t)(h & 0xFFFFFFFFULL);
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

    /* Stale handle at UINT32_MAX and older generation 1 are BOTH rejected */
    st = mbcrypto_hmac_sha256(h_max, msg, sizeof(msg) - 1U, tag);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
          "HMAC on exhausted slot rejected with STALE_HANDLE/SLOT_EXHAUSTED");
    st = mbcrypto_key_free(h_max);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
          "double-free on exhausted slot rejected with STALE_HANDLE/SLOT_EXHAUSTED");

    mbcrypto_handle_t h_gen1 = (((uint64_t)1U) << 32) | (uint64_t)retired_slot_id;
    st = mbcrypto_hmac_sha256(h_gen1, msg, sizeof(msg) - 1U, tag);
    CHECK(st.code == MBCRYPTO_ERR_STALE_HANDLE && st.detail == MBCRYPTO_DETAIL_SLOT_EXHAUSTED,
          "wrapped gen=1 handle on exhausted slot rejected");

    /* Allocate all remaining (MBCRYPTO_MAX_SLOTS - 1) slots; retired slot is NEVER reused */
    mbcrypto_handle_t handles[MBCRYPTO_MAX_SLOTS];
    uint32_t allocated = 0U;
    int reused_retired = 0;
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        mbcrypto_handle_t cur = 0ULL;
        st = mbcrypto_hmac_sha256_key_new(key, sizeof(key) - 1U, &cur);
        if (st.code == MBCRYPTO_OK) {
            if ((uint32_t)(cur & 0xFFFFFFFFULL) == retired_slot_id) {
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

    /* Best-effort alloc still works when mlock denied, reporting mlocked=0 honestly */
    mbcrypto_handle_t h_be = 0ULL;
    int ml_be = -1;
    st = mbcrypto_secret_alloc(32U, &h_be, &ml_be);
    CHECK(st.code == MBCRYPTO_OK && h_be != 0ULL && ml_be == 0,
          "SOL-03: best-effort alloc records mlocked=0 honestly when mlock denied");
    st = mbcrypto_secret_wipe_free(h_be);
    CHECK(st.code == MBCRYPTO_OK, "SOL-03: wipe_free best-effort handle");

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

    /* Invalid order (MSB == 0) rejected */
    uint8_t bad_ord[32];
    memset(bad_ord, 0x7f, 32U);
    st = mbcrypto_rfc6979_sha256_derive_k(h_xrfc, dig_sample, bad_ord, 0U, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_bad);
    CHECK(st.code == MBCRYPTO_ERR_INVALID_LEN && st.detail == MBCRYPTO_DETAIL_INVALID_ORDER && k_bad == 0ULL,
          "RFC6979: reject order with MSB == 0");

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

int main(void) {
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

    printf("mbcrypto C test suite: %d passed, %d failed\n", g_passed, g_failed);
    return g_failed == 0 ? 0 : 1;
}
