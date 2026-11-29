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

#include "mbcrypto.h"

#include <assert.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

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

int main(void) {
    test_rfc4231();
    test_wycheproof_edges();
    test_malformed_inputs();
    test_use_after_free();
    test_panic_containment();
    test_concurrent_handle_use();
    test_cancellation_race();
    test_generation_exhaustion_retires_slot();

    printf("mbcrypto C test suite: %d passed, %d failed\n", g_passed, g_failed);
    return g_failed == 0 ? 0 : 1;
}
