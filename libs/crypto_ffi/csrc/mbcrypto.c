/*
 * MoonBit Agentic Platform — Optional Keyed Crypto C ABI v1 Implementation
 *
 * Pure C11 + POSIX pthreads implementation of FIPS 180-4 SHA-256 and RFC 2104 HMAC-SHA256
 * behind an opaque generation-counted handle table with in-flight cancellation protection.
 */

#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif

#include "mbcrypto.h"

#include <pthread.h>
#include <setjmp.h>
#include <string.h>

/* -------------------------------------------------------------------------- */
/* Best-effort explicit volatile zeroization                                  */
/* -------------------------------------------------------------------------- */

static void mbcrypto_secure_zero(void *ptr, size_t len) {
    if (ptr == NULL || len == 0U) {
        return;
    }
    volatile uint8_t *p = (volatile uint8_t *)ptr;
    while (len-- > 0U) {
        *p++ = 0U;
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(ptr) : "memory");
#endif
}

/* -------------------------------------------------------------------------- */
/* Pure FIPS 180-4 SHA-256                                                    */
/* -------------------------------------------------------------------------- */

typedef struct {
    uint32_t state[8];
    uint64_t bit_len;
    uint8_t  buf[64];
    size_t   buf_len;
} sha256_ctx_t;

static const uint32_t SHA256_K[64] = {
    0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U,
    0x3956c25bU, 0x59f111f1U, 0x923f82a4U, 0xab1c5ed5U,
    0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
    0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U,
    0xe49b69c1U, 0xefbe4786U, 0x0fc19dc6U, 0x240ca1ccU,
    0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
    0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U,
    0xc6e00bf3U, 0xd5a79147U, 0x06ca6351U, 0x14292967U,
    0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
    0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U,
    0xa2bfe8a1U, 0xa81a664bU, 0xc24b8b70U, 0xc76c51a3U,
    0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
    0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U,
    0x391c0cb3U, 0x4ed8aa4aU, 0x5b9cca4fU, 0x682e6ff3U,
    0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
    0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U
};

static inline uint32_t rotr32(uint32_t x, uint32_t n) {
    return (x >> n) | (x << (32U - n));
}

static inline uint32_t load_be32(const uint8_t p[4]) {
    return ((uint32_t)p[0] << 24) |
           ((uint32_t)p[1] << 16) |
           ((uint32_t)p[2] << 8)  |
           ((uint32_t)p[3]);
}

static inline void store_be32(uint8_t p[4], uint32_t v) {
    p[0] = (uint8_t)((v >> 24) & 0xFFU);
    p[1] = (uint8_t)((v >> 16) & 0xFFU);
    p[2] = (uint8_t)((v >> 8)  & 0xFFU);
    p[3] = (uint8_t)(v & 0xFFU);
}

static void sha256_compress(sha256_ctx_t *ctx, const uint8_t block[64]) {
    uint32_t w[64];
    for (int i = 0; i < 16; ++i) {
        w[i] = load_be32(block + (size_t)i * 4U);
    }
    for (int i = 16; i < 64; ++i) {
        uint32_t s0 = rotr32(w[i - 15], 7U) ^ rotr32(w[i - 15], 18U) ^ (w[i - 15] >> 3U);
        uint32_t s1 = rotr32(w[i - 2], 17U) ^ rotr32(w[i - 2], 19U) ^ (w[i - 2] >> 10U);
        w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }

    uint32_t a = ctx->state[0];
    uint32_t b = ctx->state[1];
    uint32_t c = ctx->state[2];
    uint32_t d = ctx->state[3];
    uint32_t e = ctx->state[4];
    uint32_t f = ctx->state[5];
    uint32_t g = ctx->state[6];
    uint32_t h = ctx->state[7];

    for (int i = 0; i < 64; ++i) {
        uint32_t S1 = rotr32(e, 6U) ^ rotr32(e, 11U) ^ rotr32(e, 25U);
        uint32_t ch = (e & f) ^ ((~e) & g);
        uint32_t temp1 = h + S1 + ch + SHA256_K[i] + w[i];
        uint32_t S0 = rotr32(a, 2U) ^ rotr32(a, 13U) ^ rotr32(a, 22U);
        uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
        uint32_t temp2 = S0 + maj;

        h = g;
        g = f;
        f = e;
        e = d + temp1;
        d = c;
        c = b;
        b = a;
        a = temp1 + temp2;
    }

    ctx->state[0] += a;
    ctx->state[1] += b;
    ctx->state[2] += c;
    ctx->state[3] += d;
    ctx->state[4] += e;
    ctx->state[5] += f;
    ctx->state[6] += g;
    ctx->state[7] += h;

    mbcrypto_secure_zero(w, sizeof(w));
}

static void sha256_init(sha256_ctx_t *ctx) {
    ctx->state[0] = 0x6a09e667U;
    ctx->state[1] = 0xbb67ae85U;
    ctx->state[2] = 0x3c6ef372U;
    ctx->state[3] = 0xa54ff53aU;
    ctx->state[4] = 0x510e527fU;
    ctx->state[5] = 0x9b05688cU;
    ctx->state[6] = 0x1f83d9abU;
    ctx->state[7] = 0x5be0cd19U;
    ctx->bit_len  = 0U;
    ctx->buf_len  = 0U;
}

static void sha256_update(sha256_ctx_t *ctx, const uint8_t *data, size_t len) {
    if (len == 0U || data == NULL) {
        return;
    }
    ctx->bit_len += (uint64_t)len * 8ULL;

    size_t offset = 0U;
    if (ctx->buf_len > 0U) {
        size_t need = 64U - ctx->buf_len;
        size_t take = (len < need) ? len : need;
        memcpy(ctx->buf + ctx->buf_len, data, take);
        ctx->buf_len += take;
        offset += take;
        if (ctx->buf_len == 64U) {
            sha256_compress(ctx, ctx->buf);
            ctx->buf_len = 0U;
        }
    }

    while (offset + 64U <= len) {
        sha256_compress(ctx, data + offset);
        offset += 64U;
    }

    if (offset < len) {
        size_t rem = len - offset;
        memcpy(ctx->buf, data + offset, rem);
        ctx->buf_len = rem;
    }
}

static void sha256_final(sha256_ctx_t *ctx, uint8_t out[32]) {
    uint64_t total_bits = ctx->bit_len;
    uint8_t pad = 0x80U;
    ctx->buf[ctx->buf_len++] = pad;

    if (ctx->buf_len > 56U) {
        memset(ctx->buf + ctx->buf_len, 0, 64U - ctx->buf_len);
        sha256_compress(ctx, ctx->buf);
        ctx->buf_len = 0U;
    }

    memset(ctx->buf + ctx->buf_len, 0, 56U - ctx->buf_len);
    for (int i = 0; i < 8; ++i) {
        ctx->buf[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xFFU);
    }
    sha256_compress(ctx, ctx->buf);

    for (int i = 0; i < 8; ++i) {
        store_be32(out + (size_t)i * 4U, ctx->state[i]);
    }

    mbcrypto_secure_zero(ctx, sizeof(*ctx));
}

/* -------------------------------------------------------------------------- */
/* Boundary fault/panic containment                                           */
/* -------------------------------------------------------------------------- */

static _Thread_local jmp_buf  g_boundary_jmp;
static _Thread_local int      g_boundary_armed = 0;
static _Thread_local uint64_t g_active_scope_id = 0ULL;
static _Thread_local int      g_in_foreign_call = 0;

typedef struct {
    int       active;
    uint64_t  scope_id;
    pthread_t owner;
} active_scope_slot_t;

static pthread_mutex_t     g_scope_mu = PTHREAD_MUTEX_INITIALIZER;
static uint64_t            g_next_scope_id = 1ULL;
static active_scope_slot_t g_active_scopes[MBCRYPTO_MAX_SCOPES];

static void mbcrypto_internal_panic(int code) {
    if (g_boundary_armed) {
        longjmp(g_boundary_jmp, code != 0 ? code : 1);
    }
}

static inline void mbcrypto_assert_invariant(int cond, int code) {
    if (!cond) {
        mbcrypto_internal_panic(code);
    }
}

/* -------------------------------------------------------------------------- */
/* Opaque Handle Table with Generation Counter & In-Flight Drain              */
/* -------------------------------------------------------------------------- */

enum {
    SLOT_FREE      = 0U,
    SLOT_LIVE      = 1U,
    SLOT_RETIRING  = 2U,
    SLOT_EXHAUSTED = 3U
};

typedef struct {
    pthread_mutex_t mu;
    pthread_cond_t  cv;
    uint32_t        generation; /* never 0 */
    uint32_t        state;
    uint32_t        active_ops;
    uint8_t         key_block[64]; /* RFC 2104 K0 */
} key_slot_t;

static pthread_once_t  g_init_once = PTHREAD_ONCE_INIT;
static pthread_mutex_t g_table_mu  = PTHREAD_MUTEX_INITIALIZER;
static uint32_t        g_next_slot = 0U;
static key_slot_t      g_slots[MBCRYPTO_MAX_SLOTS];

#ifdef MBCRYPTO_TEST_HOOKS
static pthread_mutex_t  g_hook_mu  = PTHREAD_MUTEX_INITIALIZER;
static mbcrypto_hook_fn g_hook_fn  = NULL;
static void            *g_hook_ctx = NULL;
#endif

static void mbcrypto_init_table(void) {
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        pthread_mutex_init(&g_slots[i].mu, NULL);
        pthread_cond_init(&g_slots[i].cv, NULL);
        g_slots[i].generation = 1U;
        g_slots[i].state      = SLOT_FREE;
        g_slots[i].active_ops = 0U;
        memset(g_slots[i].key_block, 0, sizeof(g_slots[i].key_block));
    }
}

static inline mbcrypto_status_t make_status(uint32_t code, uint32_t detail) {
    mbcrypto_status_t st;
    st.code   = code;
    st.detail = detail;
    return st;
}

static inline uint32_t handle_slot_id(mbcrypto_handle_t h) {
    return (uint32_t)(h & 0xFFFFFFFFULL);
}

static inline uint32_t handle_generation(mbcrypto_handle_t h) {
    return (uint32_t)((h >> 32) & 0xFFFFFFFFULL);
}

static inline mbcrypto_handle_t make_handle(uint32_t slot_idx, uint32_t gen) {
    return (((uint64_t)gen) << 32) | (uint64_t)(slot_idx + 1U);
}

static void derive_k0(const uint8_t *key, size_t key_len, uint8_t k0[64]) {
    mbcrypto_assert_invariant(k0 != NULL, 10);
    memset(k0, 0, 64U);
    if (key_len > 64U) {
        sha256_ctx_t ctx;
        sha256_init(&ctx);
        sha256_update(&ctx, key, key_len);
        sha256_final(&ctx, k0);
    } else if (key_len > 0U && key != NULL) {
        memcpy(k0, key, key_len);
    }
}

/* -------------------------------------------------------------------------- */
/* Core ABI v1 Entry Points                                                   */
/* -------------------------------------------------------------------------- */

mbcrypto_status_t mbcrypto_hmac_sha256_key_new(
    const uint8_t *key, size_t key_len, mbcrypto_handle_t *out)
{
    if (out == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out = 0ULL;

    if (key == NULL && key_len > 0U) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_KEY);
    }
    if (key_len > MBCRYPTO_MAX_KEY_LEN) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    }

    pthread_once(&g_init_once, mbcrypto_init_table);

    if (setjmp(g_boundary_jmp) != 0) {
        g_boundary_armed = 0;
        *out = 0ULL;
        return make_status(MBCRYPTO_ERR_PANIC_CONTAINED, MBCRYPTO_DETAIL_TRAP_CAUGHT);
    }
    g_boundary_armed = 1;

    uint8_t k0[64];
    derive_k0(key, key_len, k0);

    mbcrypto_handle_t allocated = 0ULL;
    pthread_mutex_lock(&g_table_mu);
    for (uint32_t probe = 0U; probe < MBCRYPTO_MAX_SLOTS; ++probe) {
        uint32_t idx = (g_next_slot + probe) % MBCRYPTO_MAX_SLOTS;
        key_slot_t *slot = &g_slots[idx];
        pthread_mutex_lock(&slot->mu);
        if (slot->state == SLOT_FREE && slot->active_ops == 0U) {
            memcpy(slot->key_block, k0, sizeof(slot->key_block));
            slot->state = SLOT_LIVE;
            allocated   = make_handle(idx, slot->generation);
            g_next_slot = (idx + 1U) % MBCRYPTO_MAX_SLOTS;
            pthread_mutex_unlock(&slot->mu);
            break;
        }
        pthread_mutex_unlock(&slot->mu);
    }
    pthread_mutex_unlock(&g_table_mu);

    mbcrypto_secure_zero(k0, sizeof(k0));
    g_boundary_armed = 0;

    if (allocated == 0ULL) {
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_NONE);
    }

    *out = allocated;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

static mbcrypto_status_t mbcrypto_hmac_sha256_core(
    mbcrypto_handle_t h, const uint8_t *msg, size_t len, uint8_t out32[32])
{
    if (g_in_foreign_call != 0) {
        return make_status(MBCRYPTO_ERR_REENTRANT_CALL, MBCRYPTO_DETAIL_REENTRY_DENIED);
    }
    if (out32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    if (msg == NULL && len > 0U) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    if (len > MBCRYPTO_MAX_MSG_LEN) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    }

    uint32_t slot_id = handle_slot_id(h);
    uint32_t gen     = handle_generation(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS || gen == 0U) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }

    pthread_once(&g_init_once, mbcrypto_init_table);

    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    if (slot->state == SLOT_EXHAUSTED) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (slot->generation != gen) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    if (slot->state == SLOT_RETIRING) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_RETIRING);
    }
    if (slot->state != SLOT_LIVE) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_FREE);
    }
    slot->active_ops++;
    pthread_mutex_unlock(&slot->mu);

    mbcrypto_status_t result = make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
    g_in_foreign_call = 1;

    if (setjmp(g_boundary_jmp) != 0) {
        g_boundary_armed = 0;
        g_in_foreign_call = 0;
        memset(out32, 0, MBCRYPTO_HMAC_SHA256_LEN);
        result = make_status(MBCRYPTO_ERR_PANIC_CONTAINED, MBCRYPTO_DETAIL_TRAP_CAUGHT);
        goto release_active;
    }
    g_boundary_armed = 1;

#ifdef MBCRYPTO_TEST_HOOKS
    {
        mbcrypto_hook_fn fn = NULL;
        void *ctx = NULL;
        pthread_mutex_lock(&g_hook_mu);
        fn  = g_hook_fn;
        ctx = g_hook_ctx;
        pthread_mutex_unlock(&g_hook_mu);
        if (fn != NULL) {
            fn(ctx);
        }
    }
#endif

    /*
     * While active_ops > 0, slot->key_block is guaranteed immutable and non-zeroized
     * because mbcrypto_key_free blocks until active_ops drains to 0.
     */
    {
        uint8_t ipad[64];
        uint8_t opad[64];
        uint8_t inner_digest[32];
        sha256_ctx_t ctx;

        for (size_t i = 0U; i < 64U; ++i) {
            ipad[i] = (uint8_t)(slot->key_block[i] ^ 0x36U);
            opad[i] = (uint8_t)(slot->key_block[i] ^ 0x5cU);
        }

        sha256_init(&ctx);
        sha256_update(&ctx, ipad, 64U);
        if (len > 0U) {
            sha256_update(&ctx, msg, len);
        }
        sha256_final(&ctx, inner_digest);

        sha256_init(&ctx);
        sha256_update(&ctx, opad, 64U);
        sha256_update(&ctx, inner_digest, 32U);
        sha256_final(&ctx, out32);

        mbcrypto_secure_zero(ipad, sizeof(ipad));
        mbcrypto_secure_zero(opad, sizeof(opad));
        mbcrypto_secure_zero(inner_digest, sizeof(inner_digest));
    }

    g_boundary_armed = 0;
    g_in_foreign_call = 0;

release_active:
    pthread_mutex_lock(&slot->mu);
    slot->active_ops--;
    if (slot->active_ops == 0U && slot->state == SLOT_RETIRING) {
        pthread_cond_broadcast(&slot->cv);
    }
    pthread_mutex_unlock(&slot->mu);

    return result;
}

mbcrypto_status_t mbcrypto_hmac_sha256(
    mbcrypto_handle_t h, const uint8_t *msg, size_t len, uint8_t out32[32])
{
    return mbcrypto_hmac_sha256_core(h, msg, len, out32);
}

mbcrypto_status_t mbcrypto_key_free(mbcrypto_handle_t h) {
    uint32_t slot_id = handle_slot_id(h);
    uint32_t gen     = handle_generation(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS || gen == 0U) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }

    pthread_once(&g_init_once, mbcrypto_init_table);

    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    if (slot->state == SLOT_EXHAUSTED) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (slot->generation != gen) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    if (slot->state == SLOT_RETIRING) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_RETIRING);
    }
    if (slot->state != SLOT_LIVE) {
        pthread_mutex_unlock(&slot->mu);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_FREE);
    }

    /* Transition to RETIRING so no new operations may start on this handle. */
    slot->state = SLOT_RETIRING;
    uint32_t detail = MBCRYPTO_DETAIL_NONE;
    while (slot->active_ops > 0U) {
        detail = MBCRYPTO_DETAIL_WAITED_IN_FLIGHT;
        pthread_cond_wait(&slot->cv, &slot->mu);
    }

    /*
     * All in-flight operations have drained; overwrite key block on free.
     * If generation has reached UINT32_MAX, permanently retire the slot
     * (SLOT_EXHAUSTED) instead of wrapping back to generation 1.
     */
    mbcrypto_secure_zero(slot->key_block, sizeof(slot->key_block));
    if (slot->generation == UINT32_MAX) {
        slot->state = SLOT_EXHAUSTED;
    } else {
        slot->generation = slot->generation + 1U;
        slot->state      = SLOT_FREE;
    }
    pthread_mutex_unlock(&slot->mu);

    return make_status(MBCRYPTO_OK, detail);
}

/* -------------------------------------------------------------------------- */
/* Utility & Diagnostics                                                      */
/* -------------------------------------------------------------------------- */

uint32_t mbcrypto_abi_version(void) {
    return MBCRYPTO_ABI_VERSION;
}

int mbcrypto_ct_equal32(const uint8_t a[32], const uint8_t b[32]) {
    if (a == NULL || b == NULL) {
        return 0;
    }
    uint8_t diff = 0U;
    for (size_t i = 0U; i < 32U; ++i) {
        diff |= (uint8_t)(a[i] ^ b[i]);
    }
    return diff == 0U ? 1 : 0;
}

uint32_t mbcrypto_active_slots_count(void) {
    pthread_once(&g_init_once, mbcrypto_init_table);
    uint32_t count = 0U;
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        pthread_mutex_lock(&g_slots[i].mu);
        if (g_slots[i].state == SLOT_LIVE || g_slots[i].state == SLOT_RETIRING) {
            count++;
        }
        pthread_mutex_unlock(&g_slots[i].mu);
    }
    return count;
}

/* -------------------------------------------------------------------------- */
/* Flat-return MoonBit Native FFI Shims (packs code<<32 | detail into uint64) */
/* -------------------------------------------------------------------------- */

static inline uint64_t pack_status(mbcrypto_status_t st) {
    return (((uint64_t)st.code) << 32) | (uint64_t)st.detail;
}

uint64_t mbcrypto_mbt_key_new(const uint8_t *key, int32_t key_len, uint64_t *out_status) {
    mbcrypto_handle_t h = 0ULL;
    mbcrypto_status_t st;
    if (key_len < 0) {
        st = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    } else {
        st = mbcrypto_hmac_sha256_key_new(key, (size_t)key_len, &h);
    }
    if (out_status != NULL) {
        *out_status = pack_status(st);
    }
    return h;
}

uint64_t mbcrypto_mbt_hmac_sha256(
    mbcrypto_handle_t h, const uint8_t *msg, int32_t msg_len, uint8_t *out32)
{
    mbcrypto_status_t st;
    if (msg_len < 0) {
        st = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    } else {
        st = mbcrypto_hmac_sha256(h, msg, (size_t)msg_len, out32);
    }
    return pack_status(st);
}

uint64_t mbcrypto_mbt_key_free(mbcrypto_handle_t h) {
    return pack_status(mbcrypto_key_free(h));
}

/* -------------------------------------------------------------------------- */
/* Scoped Foreign Byte View Guards (SCR-016)                                  */
/* -------------------------------------------------------------------------- */

mbcrypto_status_t mbcrypto_scope_enter(uint64_t *out_scope_id) {
    if (out_scope_id == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out_scope_id = 0ULL;
    if (g_active_scope_id != 0ULL || g_in_foreign_call != 0) {
        return make_status(MBCRYPTO_ERR_REENTRANT_CALL, MBCRYPTO_DETAIL_REENTRY_DENIED);
    }

    pthread_mutex_lock(&g_scope_mu);
    uint32_t free_idx = MBCRYPTO_MAX_SCOPES;
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SCOPES; ++i) {
        if (!g_active_scopes[i].active) {
            free_idx = i;
            break;
        }
    }
    if (free_idx == MBCRYPTO_MAX_SCOPES) {
        pthread_mutex_unlock(&g_scope_mu);
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SCOPE_CAPACITY);
    }

    uint64_t id = g_next_scope_id++;
    if (id == 0ULL) {
        id = g_next_scope_id++;
    }
    g_active_scopes[free_idx].active   = 1;
    g_active_scopes[free_idx].scope_id = id;
    g_active_scopes[free_idx].owner    = pthread_self();
    pthread_mutex_unlock(&g_scope_mu);

    g_active_scope_id = id;
    *out_scope_id = id;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_scope_validate(uint64_t scope_id) {
    if (scope_id == 0ULL) {
        return make_status(MBCRYPTO_ERR_ESCAPED_VIEW, MBCRYPTO_DETAIL_VIEW_EXPIRED);
    }
    if (g_active_scope_id == scope_id) {
        return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
    }

    pthread_t self = pthread_self();
    int owned_by_other = 0;
    pthread_mutex_lock(&g_scope_mu);
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SCOPES; ++i) {
        if (g_active_scopes[i].active && g_active_scopes[i].scope_id == scope_id) {
            if (!pthread_equal(g_active_scopes[i].owner, self)) {
                owned_by_other = 1;
            }
            break;
        }
    }
    pthread_mutex_unlock(&g_scope_mu);

    if (owned_by_other) {
        return make_status(MBCRYPTO_ERR_ESCAPED_VIEW, MBCRYPTO_DETAIL_VIEW_THREAD_MISMATCH);
    }
    return make_status(MBCRYPTO_ERR_ESCAPED_VIEW, MBCRYPTO_DETAIL_VIEW_EXPIRED);
}

mbcrypto_status_t mbcrypto_scope_exit(uint64_t scope_id) {
    if (g_in_foreign_call != 0) {
        return make_status(MBCRYPTO_ERR_REENTRANT_CALL, MBCRYPTO_DETAIL_REENTRY_DENIED);
    }
    mbcrypto_status_t valid = mbcrypto_scope_validate(scope_id);
    if (valid.code != MBCRYPTO_OK) {
        return valid;
    }

    pthread_mutex_lock(&g_scope_mu);
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SCOPES; ++i) {
        if (g_active_scopes[i].active && g_active_scopes[i].scope_id == scope_id) {
            g_active_scopes[i].active   = 0;
            g_active_scopes[i].scope_id = 0ULL;
            break;
        }
    }
    pthread_mutex_unlock(&g_scope_mu);

    g_active_scope_id = 0ULL;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

uint32_t mbcrypto_active_scopes_count(void) {
    uint32_t count = 0U;
    pthread_mutex_lock(&g_scope_mu);
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SCOPES; ++i) {
        if (g_active_scopes[i].active) {
            count++;
        }
    }
    pthread_mutex_unlock(&g_scope_mu);
    return count;
}

mbcrypto_status_t mbcrypto_hmac_sha256_slice(
    mbcrypto_handle_t h,
    uint64_t scope_id,
    const uint8_t *backing,
    size_t total,
    size_t offset,
    size_t len,
    uint8_t out32[32])
{
    if (g_in_foreign_call != 0) {
        return make_status(MBCRYPTO_ERR_REENTRANT_CALL, MBCRYPTO_DETAIL_REENTRY_DENIED);
    }
    mbcrypto_status_t scope_st = mbcrypto_scope_validate(scope_id);
    if (scope_st.code != MBCRYPTO_OK) {
        return scope_st;
    }
    if (out32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    if (backing == NULL && total > 0U) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    /* SCR-016: check len against total minus offset before pointer arithmetic */
    if (offset > total || len > (total - offset)) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_OOB_SLICE);
    }
    if (len > MBCRYPTO_MAX_MSG_LEN) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    }
    const uint8_t *slice_ptr = (len == 0U) ? NULL : (backing + offset);
    return mbcrypto_hmac_sha256_core(h, slice_ptr, len, out32);
}

mbcrypto_status_t mbcrypto_ct_equal_slice(
    uint64_t scope_id,
    const uint8_t *backing,
    size_t total,
    size_t offset,
    size_t len,
    const uint8_t *other,
    size_t other_len,
    int *out_eq)
{
    if (g_in_foreign_call != 0) {
        return make_status(MBCRYPTO_ERR_REENTRANT_CALL, MBCRYPTO_DETAIL_REENTRY_DENIED);
    }
    mbcrypto_status_t scope_st = mbcrypto_scope_validate(scope_id);
    if (scope_st.code != MBCRYPTO_OK) {
        return scope_st;
    }
    if (out_eq == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out_eq = 0;
    if ((backing == NULL && total > 0U) || (other == NULL && other_len > 0U)) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    if (offset > total || len > (total - offset)) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_OOB_SLICE);
    }
    if (len != other_len) {
        return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
    }
    g_in_foreign_call = 1;
    uint8_t diff = 0U;
    if (len > 0U) {
        const uint8_t *slice_ptr = backing + offset;
        for (size_t i = 0U; i < len; ++i) {
            diff |= (uint8_t)(slice_ptr[i] ^ other[i]);
        }
    }
    g_in_foreign_call = 0;
    *out_eq = (diff == 0U) ? 1 : 0;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

uint64_t mbcrypto_mbt_scope_enter(uint64_t *out_status) {
    uint64_t scope_id = 0ULL;
    mbcrypto_status_t st = mbcrypto_scope_enter(&scope_id);
    if (out_status != NULL) {
        *out_status = pack_status(st);
    }
    return scope_id;
}

uint64_t mbcrypto_mbt_scope_validate(uint64_t scope_id) {
    return pack_status(mbcrypto_scope_validate(scope_id));
}

uint64_t mbcrypto_mbt_scope_exit(uint64_t scope_id) {
    return pack_status(mbcrypto_scope_exit(scope_id));
}

uint32_t mbcrypto_mbt_active_scopes_count(void) {
    return mbcrypto_active_scopes_count();
}

uint64_t mbcrypto_mbt_hmac_sha256_slice(
    mbcrypto_handle_t h,
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    uint8_t *out32)
{
    if (total < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    if (offset < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_NEG_OFFSET));
    }
    if (len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_NEG_LEN));
    }
    return pack_status(mbcrypto_hmac_sha256_slice(
        h, scope_id, backing, (size_t)total, (size_t)offset, (size_t)len, out32));
}

uint64_t mbcrypto_mbt_ct_equal_slice(
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    const uint8_t *other,
    int32_t other_len,
    int32_t *out_eq)
{
    if (out_eq == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    *out_eq = 0;
    if (total < 0 || other_len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    if (offset < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_NEG_OFFSET));
    }
    if (len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_NEG_LEN));
    }
    int eq = 0;
    mbcrypto_status_t st = mbcrypto_ct_equal_slice(
        scope_id, backing, (size_t)total, (size_t)offset, (size_t)len,
        other, (size_t)other_len, &eq);
    *out_eq = (int32_t)eq;
    return pack_status(st);
}

/* -------------------------------------------------------------------------- */
/* Optional Test Hooks (compiled only with -DMBCRYPTO_TEST_HOOKS)             */
/* -------------------------------------------------------------------------- */

#ifdef MBCRYPTO_TEST_HOOKS
void mbcrypto_test_set_in_flight_hook(mbcrypto_hook_fn fn, void *ctx) {
    pthread_mutex_lock(&g_hook_mu);
    g_hook_fn  = fn;
    g_hook_ctx = ctx;
    pthread_mutex_unlock(&g_hook_mu);
}

int mbcrypto_test_slot_is_zeroed(mbcrypto_handle_t h) {
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS) {
        return 0;
    }
    pthread_once(&g_init_once, mbcrypto_init_table);
    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    uint8_t acc = 0U;
    for (size_t i = 0U; i < sizeof(slot->key_block); ++i) {
        acc |= slot->key_block[i];
    }
    pthread_mutex_unlock(&slot->mu);
    return acc == 0U ? 1 : 0;
}

int mbcrypto_test_slot_is_exhausted(mbcrypto_handle_t h) {
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS) {
        return 0;
    }
    pthread_once(&g_init_once, mbcrypto_init_table);
    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    int exhausted = (slot->state == SLOT_EXHAUSTED) ? 1 : 0;
    pthread_mutex_unlock(&slot->mu);
    return exhausted;
}

mbcrypto_handle_t mbcrypto_test_set_slot_generation(mbcrypto_handle_t h, uint32_t gen) {
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS || gen == 0U) {
        return 0ULL;
    }
    pthread_once(&g_init_once, mbcrypto_init_table);
    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    slot->generation = gen;
    mbcrypto_handle_t updated = make_handle(slot_id - 1U, gen);
    pthread_mutex_unlock(&slot->mu);
    return updated;
}

mbcrypto_status_t mbcrypto_test_trigger_panic_containment(void) {
    if (setjmp(g_boundary_jmp) != 0) {
        g_boundary_armed = 0;
        return make_status(MBCRYPTO_ERR_PANIC_CONTAINED, MBCRYPTO_DETAIL_TRAP_CAUGHT);
    }
    g_boundary_armed = 1;
    mbcrypto_internal_panic(42);
    g_boundary_armed = 0;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}
#endif
