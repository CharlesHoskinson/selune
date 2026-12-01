/*
 * MoonBit Agentic Platform — Optional Keyed Crypto C ABI v1 Implementation
 *
 * Pure C11 + POSIX pthreads implementation of FIPS 180-4 SHA-256 and RFC 2104 HMAC-SHA256
 * behind an opaque generation-counted handle table with in-flight cancellation protection.
 */

#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE
#endif

#include "mbcrypto.h"

#include <pthread.h>
#include <setjmp.h>
#include <stdlib.h>
#include <string.h>
#if defined(__unix__) || defined(__APPLE__)
#include <sys/mman.h>
#include <sys/types.h>
#include <unistd.h>
#if !defined(MAP_ANONYMOUS) && defined(MAP_ANON)
#define MAP_ANONYMOUS MAP_ANON
#endif
#endif

#ifdef __linux__
#ifndef MADV_DONTFORK
#error "MADV_DONTFORK is required on Linux for guarded secret and key arenas"
#endif
#ifndef MADV_DONTDUMP
#error "MADV_DONTDUMP is required on Linux for guarded secret and key arenas"
#endif
#endif

/* -------------------------------------------------------------------------- */
/* Best-effort explicit volatile / explicit_bzero zeroization                 */
/* -------------------------------------------------------------------------- */

static void mbcrypto_secure_zero(void *ptr, size_t len) {
    if (ptr == NULL || len == 0U) {
        return;
    }
#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 202311L
    memset_explicit(ptr, 0, len);
#elif (defined(__GLIBC__) && (__GLIBC__ > 2 || (__GLIBC__ == 2 && __GLIBC_MINOR__ >= 25))) || \
      defined(__OpenBSD__) || defined(__FreeBSD__) || defined(__NetBSD__)
    explicit_bzero(ptr, len);
#endif
    volatile unsigned char *p = (volatile unsigned char *)ptr;
    for (size_t i = 0U; i < len; ++i) {
        p[i] = 0U;
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(ptr) : "memory");
#endif
}

static int mbcrypto_volatile_is_all_zero(const void *ptr, size_t len) {
    if (ptr == NULL) {
        return 0;
    }
    const volatile unsigned char *p = (const volatile unsigned char *)ptr;
    unsigned char acc = 0U;
    for (size_t i = 0U; i < len; ++i) {
        acc |= p[i];
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(ptr) : "memory");
#endif
    return acc == 0U ? 1 : 0;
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

/* -------------------------------------------------------------------------- */
/* Guarded mmap Region Infrastructure (D1-F4, D1-F5, SOL-03, CR-09)           */
/* -------------------------------------------------------------------------- */

typedef struct {
    int      state;        /* 0=uninit, 1=ready, -1=failed_or_forked */
    pid_t    owner_pid;    /* getpid() at init; != getpid() in forked child */
    uint8_t *mmap_base;    /* start of before-guard PROT_NONE page */
    uint8_t *data_base;    /* start of page-aligned RW data region */
    size_t   data_bytes;   /* page-aligned RW data byte length */
    size_t   total_bytes;  /* data_bytes + 2 * page_size */
    uint32_t policy_flags; /* MBCRYPTO_ARENA_FLAG_* */
    int      mlocked;      /* 1 if mlock() succeeded on data_base */
} mbcrypto_guarded_region_t;

typedef struct {
    pthread_mutex_t mu;
    pthread_cond_t  cv;
    uint32_t        generation; /* never 0 */
    uint32_t        state;
    uint32_t        active_ops;
    /* Key bytes live strictly in g_key_region guarded mmap (zero .bss secrets). */
} key_slot_t;

typedef struct {
    uint32_t generation; /* never 0 */
    uint32_t state;      /* SLOT_FREE, SLOT_LIVE, SLOT_EXHAUSTED */
    uint32_t len;        /* 1..MBCRYPTO_SECRET_ARENA_MAX_LEN when live */
    int      mlocked;    /* 1 if arena backing page lock succeeded, else 0 */
} secret_arena_slot_t;

static pthread_once_t            g_lifecycle_once   = PTHREAD_ONCE_INIT;
static pthread_mutex_t           g_table_mu         = PTHREAD_MUTEX_INITIALIZER;
static int                       g_slots_meta_init  = 0;
static uint32_t                  g_next_slot        = 0U;
static key_slot_t                g_slots[MBCRYPTO_MAX_SLOTS];
static mbcrypto_guarded_region_t g_key_region       = { 0, 0, NULL, NULL, 0U, 0U, 0U, 0 };

static pthread_mutex_t           g_secret_mu        = PTHREAD_MUTEX_INITIALIZER;
static uint32_t                  g_secret_next_slot = 0U;
static uint64_t                  g_secret_wipe_count = 0ULL;
static uint64_t                  g_secret_read_count = 0ULL;
static secret_arena_slot_t       g_secret_slots[MBCRYPTO_SECRET_ARENA_MAX_SLOTS];
static mbcrypto_guarded_region_t g_secret_region    = { 0, 0, NULL, NULL, 0U, 0U, 0U, 0 };

#ifdef MBCRYPTO_TEST_HOOKS
static pthread_mutex_t  g_hook_mu             = PTHREAD_MUTEX_INITIALIZER;
static mbcrypto_hook_fn g_hook_fn             = NULL;
static void            *g_hook_ctx            = NULL;
static int              g_test_force_mlock_fail = 0;
#endif

static int mbcrypto_region_is_forked(const mbcrypto_guarded_region_t *reg) {
#if defined(__unix__) || defined(__APPLE__)
    return (reg->owner_pid != (pid_t)0 && getpid() != reg->owner_pid) ? 1 : 0;
#else
    (void)reg;
    return 0;
#endif
}

/*
 * Drop arena pointers in a forked child WITHOUT dereferencing, munlocking,
 * or munmapping the parent's MADV_DONTFORK address range (D1-F4 / CR-09).
 * Preserves owner_pid (parent PID) so getpid() != owner_pid remains true.
 */
static void mbcrypto_region_drop_in_child(mbcrypto_guarded_region_t *reg) {
    if (reg->state != 0 || reg->owner_pid != (pid_t)0) {
        reg->state        = -1;
        reg->mmap_base    = NULL;
        reg->data_base    = NULL;
        reg->data_bytes   = 0U;
        reg->total_bytes  = 0U;
        reg->policy_flags = 0U;
        reg->mlocked      = 0;
    }
}

static void mbcrypto_region_teardown_locked(mbcrypto_guarded_region_t *reg) {
    if (mbcrypto_region_is_forked(reg)) {
        mbcrypto_region_drop_in_child(reg);
        return;
    }
    if (reg->state == 1 && reg->mmap_base != NULL) {
        mbcrypto_secure_zero(reg->data_base, reg->data_bytes);
#if defined(__unix__) || defined(__APPLE__)
        if (reg->mlocked) {
            (void)munlock(reg->data_base, reg->data_bytes);
        }
        (void)munmap(reg->mmap_base, reg->total_bytes);
#endif
    }
    reg->mmap_base    = NULL;
    reg->data_base    = NULL;
    reg->data_bytes   = 0U;
    reg->total_bytes  = 0U;
    reg->policy_flags = 0U;
    reg->mlocked      = 0;
    reg->owner_pid    = (pid_t)0;
    reg->state        = 0;
}

static void mbcrypto_arenas_atexit_cleanup(void) {
    /*
     * Fork-safe process exit teardown: in a forked child, NEVER touch or unmap
     * parent MADV_DONTFORK ranges even if the child remapped that address.
     */
    if (!mbcrypto_region_is_forked(&g_secret_region)) {
        pthread_mutex_lock(&g_secret_mu);
        mbcrypto_region_teardown_locked(&g_secret_region);
        g_secret_next_slot = 0U;
        pthread_mutex_unlock(&g_secret_mu);
    } else {
        mbcrypto_region_drop_in_child(&g_secret_region);
    }

    if (!mbcrypto_region_is_forked(&g_key_region)) {
        pthread_mutex_lock(&g_table_mu);
        mbcrypto_region_teardown_locked(&g_key_region);
        g_next_slot = 0U;
        pthread_mutex_unlock(&g_table_mu);
    } else {
        mbcrypto_region_drop_in_child(&g_key_region);
    }
}

#if defined(__unix__) || defined(__APPLE__)
static void mbcrypto_atfork_child(void) {
    /*
     * Runs strictly in the single-threaded forked child after fork():
     * 1. Reset mutexes/condvars so parent thread locks never deadlock the child.
     * 2. Invalidate any parent-initialized guarded regions WITHOUT dereferencing
     *    or munmapping their MADV_DONTFORK address ranges (D1-F4 / CR-09).
     */
    pthread_mutex_init(&g_secret_mu, NULL);
    pthread_mutex_init(&g_table_mu, NULL);
    pthread_mutex_init(&g_scope_mu, NULL);
#ifdef MBCRYPTO_TEST_HOOKS
    pthread_mutex_init(&g_hook_mu, NULL);
#endif
    if (g_slots_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            pthread_mutex_init(&g_slots[i].mu, NULL);
            pthread_cond_init(&g_slots[i].cv, NULL);
            g_slots[i].state      = SLOT_FREE;
            g_slots[i].active_ops = 0U;
        }
    }
    mbcrypto_region_drop_in_child(&g_secret_region);
    mbcrypto_region_drop_in_child(&g_key_region);
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_ARENA_MAX_SLOTS; ++i) {
        g_secret_slots[i].state   = SLOT_FREE;
        g_secret_slots[i].len     = 0U;
        g_secret_slots[i].mlocked = 0;
    }
    g_secret_next_slot = 0U;
    g_next_slot        = 0U;
}
#endif

static void mbcrypto_register_lifecycle(void) {
#if defined(__unix__) || defined(__APPLE__)
    (void)pthread_atfork(NULL, NULL, mbcrypto_atfork_child);
#endif
    (void)atexit(mbcrypto_arenas_atexit_cleanup);
}

static int mbcrypto_region_try_mlock_locked(mbcrypto_guarded_region_t *reg) {
#if defined(__unix__) || defined(__APPLE__)
    if (mbcrypto_region_is_forked(reg) || reg->state != 1 || reg->data_base == NULL) {
        return 0;
    }
    if (reg->mlocked) {
        return 1;
    }
#ifdef MBCRYPTO_TEST_HOOKS
    if (g_test_force_mlock_fail) {
        return 0;
    }
#endif
    if (mlock(reg->data_base, reg->data_bytes) == 0) {
        reg->mlocked = 1;
        reg->policy_flags |= MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE;
        return 1;
    }
    return 0;
#else
    (void)reg;
    return 0;
#endif
}

static int mbcrypto_region_init_locked(mbcrypto_guarded_region_t *reg, size_t raw_bytes) {
    if (mbcrypto_region_is_forked(reg)) {
        mbcrypto_region_drop_in_child(reg);
        return 0;
    }
    if (reg->state == 1) {
        return 1;
    }
    if (reg->state < 0) {
        return 0;
    }
#if defined(__unix__) || defined(__APPLE__)
    pthread_once(&g_lifecycle_once, mbcrypto_register_lifecycle);

    long ps = sysconf(_SC_PAGESIZE);
    size_t page_size = (ps > 0 && (((size_t)ps & ((size_t)ps - 1U)) == 0U))
        ? (size_t)ps : 4096U;
    size_t data_bytes = (raw_bytes + page_size - 1U) & ~(page_size - 1U);
    size_t total_bytes = data_bytes + (2U * page_size);

    void *mapped = mmap(NULL, total_bytes, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (mapped == MAP_FAILED) {
        reg->state = -1;
        return 0;
    }
    uint8_t *base = (uint8_t *)mapped;
    uint8_t *data = base + page_size;

    if ((((uintptr_t)data & (page_size - 1U)) != 0U) ||
        mprotect(data, data_bytes, PROT_READ | PROT_WRITE) != 0) {
        (void)munmap(base, total_bytes);
        reg->state = -1;
        return 0;
    }
    uint32_t flags = MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED | MBCRYPTO_ARENA_FLAG_GUARD_PAGES;

#ifdef __linux__
    /* SOL-03: fail closed on Linux if MADV_DONTFORK or MADV_DONTDUMP cannot be applied. */
    if (madvise(data, data_bytes, MADV_DONTFORK) != 0 ||
        madvise(data, data_bytes, MADV_DONTDUMP) != 0) {
        (void)munmap(base, total_bytes);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK | MBCRYPTO_ARENA_FLAG_DONTDUMP;
#else
#ifdef MADV_DONTFORK
    if (madvise(data, data_bytes, MADV_DONTFORK) != 0) {
        (void)munmap(base, total_bytes);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK;
#endif
#ifdef MADV_DONTDUMP
    if (madvise(data, data_bytes, MADV_DONTDUMP) != 0) {
        (void)munmap(base, total_bytes);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTDUMP;
#endif
#endif

    int locked = 0;
#ifdef MBCRYPTO_TEST_HOOKS
    if (!g_test_force_mlock_fail && mlock(data, data_bytes) == 0) {
        locked = 1;
        flags |= MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE;
    }
#else
    if (mlock(data, data_bytes) == 0) {
        locked = 1;
        flags |= MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE;
    }
#endif

    mbcrypto_secure_zero(data, data_bytes);
    reg->mmap_base    = base;
    reg->data_base    = data;
    reg->data_bytes   = data_bytes;
    reg->total_bytes  = total_bytes;
    reg->policy_flags = flags;
    reg->mlocked      = locked;
    reg->owner_pid    = getpid();
    reg->state        = 1;
    return 1;
#else
    (void)raw_bytes;
    reg->state = -1;
    return 0;
#endif
}

static int mbcrypto_key_arena_ensure_init_locked(void) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        mbcrypto_region_drop_in_child(&g_key_region);
        return 0;
    }
    if (!g_slots_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            pthread_mutex_init(&g_slots[i].mu, NULL);
            pthread_cond_init(&g_slots[i].cv, NULL);
            g_slots[i].generation = 1U;
            g_slots[i].state      = SLOT_FREE;
            g_slots[i].active_ops = 0U;
        }
        g_slots_meta_init = 1;
    }
    int was_uninit = (g_key_region.state == 0);
    if (!mbcrypto_region_init_locked(&g_key_region, (size_t)MBCRYPTO_MAX_SLOTS * 64U)) {
        return 0;
    }
    if (was_uninit) {
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            g_slots[i].generation = 1U;
            g_slots[i].state      = SLOT_FREE;
            g_slots[i].active_ops = 0U;
        }
        g_next_slot = 0U;
    }
    return 1;
}

static inline uint8_t *mbcrypto_key_slot_ptr_from_base(uint8_t *base, uint32_t idx) {
    return base + ((size_t)idx * 64U);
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
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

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
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_key_region);
        pthread_mutex_unlock(&g_table_mu);
        mbcrypto_secure_zero(k0, sizeof(k0));
        g_boundary_armed = 0;
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    uint8_t *key_data = g_key_region.data_base;
    for (uint32_t probe = 0U; probe < MBCRYPTO_MAX_SLOTS; ++probe) {
        uint32_t idx = (g_next_slot + probe) % MBCRYPTO_MAX_SLOTS;
        key_slot_t *slot = &g_slots[idx];
        pthread_mutex_lock(&slot->mu);
        if (slot->state == SLOT_FREE && slot->active_ops == 0U) {
            memcpy(mbcrypto_key_slot_ptr_from_base(key_data, idx), k0, 64U);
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
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint32_t slot_id = handle_slot_id(h);
    uint32_t gen     = handle_generation(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS || gen == 0U) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }

    pthread_mutex_lock(&g_table_mu);
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_key_region);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    const uint8_t *key_block =
        mbcrypto_key_slot_ptr_from_base(g_key_region.data_base, slot_id - 1U);
    pthread_mutex_unlock(&g_table_mu);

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
     * While active_ops > 0, key_block (in guarded mmap) is guaranteed immutable
     * and non-zeroized because mbcrypto_key_free blocks until active_ops drains to 0.
     */
    {
        uint8_t ipad[64];
        uint8_t opad[64];
        uint8_t inner_digest[32];
        sha256_ctx_t ctx;

        for (size_t i = 0U; i < 64U; ++i) {
            ipad[i] = (uint8_t)(key_block[i] ^ 0x36U);
            opad[i] = (uint8_t)(key_block[i] ^ 0x5cU);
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
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint32_t slot_id = handle_slot_id(h);
    uint32_t gen     = handle_generation(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS || gen == 0U) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }

    pthread_mutex_lock(&g_table_mu);
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_key_region);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    uint8_t *key_block =
        mbcrypto_key_slot_ptr_from_base(g_key_region.data_base, slot_id - 1U);
    pthread_mutex_unlock(&g_table_mu);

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
     * All in-flight operations have drained; overwrite key block in guarded mmap
     * via explicit_bzero + volatile barrier and verify all bytes are zero.
     */
    mbcrypto_secure_zero(key_block, 64U);
    int wiped_ok = mbcrypto_volatile_is_all_zero(key_block, 64U);
    if (slot->generation == UINT32_MAX) {
        slot->state = SLOT_EXHAUSTED;
    } else {
        slot->generation = slot->generation + 1U;
        slot->state      = SLOT_FREE;
    }
    pthread_mutex_unlock(&slot->mu);

    if (!wiped_ok) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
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
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return 0U;
    }
    pthread_mutex_lock(&g_table_mu);
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0U;
    }
    pthread_mutex_unlock(&g_table_mu);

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

uint32_t mbcrypto_key_arena_policy_flags(void) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return 0U;
    }
    pthread_mutex_lock(&g_table_mu);
    uint32_t flags = 0U;
    if (mbcrypto_key_arena_ensure_init_locked()) {
        flags = g_key_region.policy_flags;
    }
    pthread_mutex_unlock(&g_table_mu);
    return flags;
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
/* Scoped Native Secret Arena (guarded mmap + MADV_DONTFORK + MADV_DONTDUMP)  */
/* -------------------------------------------------------------------------- */

/* -------------------------------------------------------------------------- */
/* Scoped Native Secret Arena (generation-tagged, explicit_bzero + mmap)      */
/* -------------------------------------------------------------------------- */

static uint8_t *mbcrypto_secret_slot_ptr_locked(uint32_t idx) {
    return g_secret_region.data_base + ((size_t)idx * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN);
}

static int mbcrypto_secret_arena_ensure_init_locked(void) {
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        mbcrypto_region_drop_in_child(&g_secret_region);
        return 0;
    }
    int was_uninit = (g_secret_region.state == 0);
    size_t raw_bytes =
        (size_t)MBCRYPTO_SECRET_ARENA_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN;
    if (!mbcrypto_region_init_locked(&g_secret_region, raw_bytes)) {
        return 0;
    }
    if (was_uninit) {
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_ARENA_MAX_SLOTS; ++i) {
            g_secret_slots[i].generation = 1U;
            g_secret_slots[i].state      = SLOT_FREE;
            g_secret_slots[i].len        = 0U;
            g_secret_slots[i].mlocked    = 0;
        }
        g_secret_next_slot = 0U;
    }
    return 1;
}

static mbcrypto_status_t mbcrypto_secret_resolve_live_locked(
    mbcrypto_handle_t h, uint32_t *out_idx)
{
    if (h == 0ULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }
    uint32_t slot_id = handle_slot_id(h);
    uint32_t gen     = handle_generation(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_SECRET_ARENA_MAX_SLOTS || gen == 0U) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }
    uint32_t idx = slot_id - 1U;
    secret_arena_slot_t *slot = &g_secret_slots[idx];
    if (slot->state == SLOT_EXHAUSTED) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (slot->state == SLOT_FREE) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_FREE);
    }
    if (slot->generation != gen) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    *out_idx = idx;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_alloc_with_flags(
    size_t len, uint32_t alloc_flags, mbcrypto_handle_t *out, int *out_mlocked)
{
    if (out == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out = 0ULL;
    if (out_mlocked != NULL) {
        *out_mlocked = 0;
    }
    if ((alloc_flags & ~MBCRYPTO_ALLOC_STRICT_GUARDED) != 0U) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
    }
    if (len < MBCRYPTO_SECRET_ARENA_MIN_LEN || len > MBCRYPTO_SECRET_ARENA_MAX_LEN) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    }
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }

    int locked = mbcrypto_region_try_mlock_locked(&g_secret_region);
    if ((alloc_flags & MBCRYPTO_ALLOC_REQUIRE_MLOCK) != 0U && !locked) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_MLOCK_REQUIRED);
    }
    if ((alloc_flags & MBCRYPTO_ALLOC_STRICT_GUARDED) == MBCRYPTO_ALLOC_STRICT_GUARDED) {
        uint32_t required =
            MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED |
            MBCRYPTO_ARENA_FLAG_GUARD_PAGES |
            MBCRYPTO_ARENA_FLAG_DONTFORK |
            MBCRYPTO_ARENA_FLAG_DONTDUMP |
            MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE;
        if ((g_secret_region.policy_flags & required) != required) {
            pthread_mutex_unlock(&g_secret_mu);
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
        }
    }

    for (uint32_t attempt = 0U; attempt < MBCRYPTO_SECRET_ARENA_MAX_SLOTS; ++attempt) {
        uint32_t idx = (g_secret_next_slot + attempt) % MBCRYPTO_SECRET_ARENA_MAX_SLOTS;
        secret_arena_slot_t *slot = &g_secret_slots[idx];
        if (slot->state == SLOT_FREE) {
            uint8_t *slot_mem = mbcrypto_secret_slot_ptr_locked(idx);
            mbcrypto_secure_zero(slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);
            slot->state   = SLOT_LIVE;
            slot->len     = (uint32_t)len;
            slot->mlocked = locked;
            mbcrypto_handle_t h = make_handle(idx, slot->generation);
            g_secret_next_slot = (idx + 1U) % MBCRYPTO_SECRET_ARENA_MAX_SLOTS;
            pthread_mutex_unlock(&g_secret_mu);
            *out = h;
            if (out_mlocked != NULL) {
                *out_mlocked = locked;
            }
            return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
}

mbcrypto_status_t mbcrypto_secret_alloc(
    size_t len, mbcrypto_handle_t *out, int *out_mlocked)
{
    return mbcrypto_secret_alloc_with_flags(len, MBCRYPTO_ALLOC_BEST_EFFORT, out, out_mlocked);
}

mbcrypto_status_t mbcrypto_secret_load(
    mbcrypto_handle_t h, const uint8_t *src, size_t len)
{
    if (src == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_KEY);
    }
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st;
    }
    uint32_t slot_len = g_secret_slots[idx].len;
    if (len > (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_OOB_SLICE);
    }
    if (len == 0U || len != (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    uint8_t *slot_mem = mbcrypto_secret_slot_ptr_locked(idx);
    mbcrypto_secure_zero(slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);
    memcpy(slot_mem, src, len);
    pthread_mutex_unlock(&g_secret_mu);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_read(
    mbcrypto_handle_t h, uint8_t *dst, size_t len)
{
    if (dst == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st;
    }
    uint32_t slot_len = g_secret_slots[idx].len;
    if (len > (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_OOB_SLICE);
    }
    if (len == 0U || len != (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    memcpy(dst, mbcrypto_secret_slot_ptr_locked(idx), len);
    g_secret_read_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

/* -------------------------------------------------------------------------- */
/* Zero-Division Constant-Time U256 / Limb Wipe / RFC 6979 DRBG (SOL-03)      */
/* -------------------------------------------------------------------------- */

static inline uint64_t load_be64(const uint8_t p[8]) {
    return ((uint64_t)p[0] << 56) | ((uint64_t)p[1] << 48) |
           ((uint64_t)p[2] << 40) | ((uint64_t)p[3] << 32) |
           ((uint64_t)p[4] << 24) | ((uint64_t)p[5] << 16) |
           ((uint64_t)p[6] << 8)  | (uint64_t)p[7];
}

static inline void store_be64(uint8_t p[8], uint64_t v) {
    p[0] = (uint8_t)(v >> 56);
    p[1] = (uint8_t)(v >> 48);
    p[2] = (uint8_t)(v >> 40);
    p[3] = (uint8_t)(v >> 32);
    p[4] = (uint8_t)(v >> 24);
    p[5] = (uint8_t)(v >> 16);
    p[6] = (uint8_t)(v >> 8);
    p[7] = (uint8_t)v;
}

/* Load 32-byte big-endian scalar into 4 little-endian U256 limbs (l0..l3). */
static void load_u256_be_to_le4(const uint8_t be32[32], uint64_t out4[4]) {
    out4[0] = load_be64(be32 + 24U); /* l0: bits   0..63  */
    out4[1] = load_be64(be32 + 16U); /* l1: bits  64..127 */
    out4[2] = load_be64(be32 +  8U); /* l2: bits 128..191 */
    out4[3] = load_be64(be32 +  0U); /* l3: bits 192..255 */
}

static void store_u256_le4_to_be(const uint64_t in4[4], uint8_t be32[32]) {
    store_be64(be32 +  0U, in4[3]);
    store_be64(be32 +  8U, in4[2]);
    store_be64(be32 + 16U, in4[1]);
    store_be64(be32 + 24U, in4[0]);
}

static uint64_t ct_sbb_u64(
    uint64_t a, uint64_t b, uint64_t borrow_in, uint64_t *out)
{
    uint64_t d1 = a - b;
    uint64_t b1 = ((~a & b) | ((~(a ^ b)) & d1)) >> 63;
    uint64_t d2 = d1 - borrow_in;
    uint64_t b2 = ((~d1 & borrow_in) | ((~(d1 ^ borrow_in)) & d2)) >> 63;
    *out = d2;
    return b1 | b2;
}

/* Constant-time 256-bit subtraction: diff = a - b; returns borrow (1 iff a < b). */
static uint64_t ct_sub_u256(
    uint64_t diff[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t borrow = 0ULL;
    borrow = ct_sbb_u64(a[0], b[0], borrow, &diff[0]);
    borrow = ct_sbb_u64(a[1], b[1], borrow, &diff[1]);
    borrow = ct_sbb_u64(a[2], b[2], borrow, &diff[2]);
    borrow = ct_sbb_u64(a[3], b[3], borrow, &diff[3]);
    return borrow;
}

/* Returns 1ULL iff a != 0, 0ULL iff a == 0, in constant time. */
static uint64_t ct_u256_is_nonzero(const uint64_t a[4]) {
    uint64_t acc = a[0] | a[1] | a[2] | a[3];
    return (acc | (0ULL - acc)) >> 63;
}

/* Constant-time RFC 6979 Sec 2.3.4 bits2octets for 256-bit orders (> 2^255):
 * single conditional subtraction z >= order ? z - order : z. */
static void ct_bits2octets_mod_order(
    uint8_t h1_be32[32], const uint8_t digest32[32], const uint64_t order[4])
{
    uint64_t z[4];
    uint64_t diff[4];
    uint64_t res[4];
    load_u256_be_to_le4(digest32, z);
    uint64_t borrow = ct_sub_u256(diff, z, order);
    /* borrow == 0 => z >= order => select diff; borrow == 1 => z < order => select z */
    uint64_t use_sub = 0ULL - (1ULL - borrow);
    for (size_t i = 0U; i < 4U; ++i) {
        res[i] = (z[i] & ~use_sub) | (diff[i] & use_sub);
    }
    store_u256_le4_to_be(res, h1_be32);
    mbcrypto_secure_zero(z, sizeof(z));
    mbcrypto_secure_zero(diff, sizeof(diff));
    mbcrypto_secure_zero(res, sizeof(res));
}

/* Pure stack-wiped HMAC-SHA-256 with a 32-byte key and up to 4 scatter segments.
 * Alias-safe: out32 may overlap key32 or any msg segment. */
static void mbcrypto_hmac_sha256_k32(
    const uint8_t key32[32],
    const uint8_t *m1, size_t l1,
    const uint8_t *m2, size_t l2,
    const uint8_t *m3, size_t l3,
    const uint8_t *m4, size_t l4,
    uint8_t out32[32])
{
    uint8_t ipad[64];
    uint8_t opad[64];
    uint8_t inner[32];
    uint8_t tmp_out[32];
    sha256_ctx_t ctx;

    for (size_t i = 0U; i < 32U; ++i) {
        ipad[i] = (uint8_t)(key32[i] ^ 0x36U);
        opad[i] = (uint8_t)(key32[i] ^ 0x5cU);
    }
    for (size_t i = 32U; i < 64U; ++i) {
        ipad[i] = 0x36U;
        opad[i] = 0x5cU;
    }

    sha256_init(&ctx);
    sha256_update(&ctx, ipad, sizeof(ipad));
    if (m1 != NULL && l1 > 0U) {
        sha256_update(&ctx, m1, l1);
    }
    if (m2 != NULL && l2 > 0U) {
        sha256_update(&ctx, m2, l2);
    }
    if (m3 != NULL && l3 > 0U) {
        sha256_update(&ctx, m3, l3);
    }
    if (m4 != NULL && l4 > 0U) {
        sha256_update(&ctx, m4, l4);
    }
    sha256_final(&ctx, inner);

    sha256_init(&ctx);
    sha256_update(&ctx, opad, sizeof(opad));
    sha256_update(&ctx, inner, sizeof(inner));
    sha256_final(&ctx, tmp_out);

    memcpy(out32, tmp_out, 32U);

    mbcrypto_secure_zero(ipad, sizeof(ipad));
    mbcrypto_secure_zero(opad, sizeof(opad));
    mbcrypto_secure_zero(inner, sizeof(inner));
    mbcrypto_secure_zero(tmp_out, sizeof(tmp_out));
    mbcrypto_secure_zero(&ctx, sizeof(ctx));
}

mbcrypto_status_t mbcrypto_secret_read_u64_le4(
    mbcrypto_handle_t h, uint64_t out4[4])
{
    if (out4 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    out4[0] = 0ULL;
    out4[1] = 0ULL;
    out4[2] = 0ULL;
    out4[3] = 0ULL;

    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st;
    }
    if (g_secret_slots[idx].len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_locked(idx), out4);
    g_secret_read_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

void mbcrypto_wipe_u64_array(uint64_t *buf, uint32_t len) {
    if (buf == NULL || len == 0U) {
        return;
    }
    if (sizeof(size_t) < 8U && len > 0x1FFFFFFFU) {
        return;
    }
    size_t nbytes = (size_t)len << 3;
    mbcrypto_secure_zero(buf, nbytes);
    volatile uint64_t *vp = (volatile uint64_t *)buf;
    for (uint32_t i = 0U; i < len; ++i) {
        vp[i] = 0ULL;
    }
    const volatile uint64_t *rvp = (const volatile uint64_t *)buf;
    uint64_t acc = 0ULL;
    for (uint32_t i = 0U; i < len; ++i) {
        acc |= rvp[i];
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : "+r"(acc) : "r"(buf) : "memory");
#else
    (void)acc;
#endif
}

mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k(
    mbcrypto_handle_t secret_handle,
    const uint8_t digest32[32],
    const uint8_t order_be32[32],
    uint32_t retry_idx,
    uint32_t alloc_flags,
    mbcrypto_handle_t *out_k_handle)
{
    if (out_k_handle == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out_k_handle = 0ULL;
    if (digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    if (order_be32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_KEY);
    }
    if ((alloc_flags & ~MBCRYPTO_ALLOC_STRICT_GUARDED) != 0U) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
    }
    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRIES) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
    }
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint64_t order[4]   = { 0ULL, 0ULL, 0ULL, 0ULL };
    uint64_t x_limbs[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    uint64_t cand[4]    = { 0ULL, 0ULL, 0ULL, 0ULL };
    uint64_t diff[4]    = { 0ULL, 0ULL, 0ULL, 0ULL };
    uint8_t  x[32];
    uint8_t  h1[32];
    uint8_t  K[32];
    uint8_t  V[32];
    uint8_t  k_out[32];
    mbcrypto_status_t ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);

    memset(x, 0, sizeof(x));
    memset(h1, 0, sizeof(h1));
    memset(K, 0, sizeof(K));
    memset(V, 0, sizeof(V));
    memset(k_out, 0, sizeof(k_out));

    load_u256_be_to_le4(order_be32, order);
    /* Require a 256-bit curve order (> 2^255) so bits2octets needs at most 1 sub. */
    if ((order[3] >> 63) == 0ULL) {
        ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_ORDER);
        goto cleanup;
    }

    /* Read 32-byte private key directly from guarded secret arena slot. */
    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        ret = make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
        goto cleanup;
    }
    {
        uint32_t idx = 0U;
        mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(secret_handle, &idx);
        if (st.code != MBCRYPTO_OK) {
            pthread_mutex_unlock(&g_secret_mu);
            ret = st;
            goto cleanup;
        }
        if (g_secret_slots[idx].len != 32U) {
            pthread_mutex_unlock(&g_secret_mu);
            ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
            goto cleanup;
        }
        memcpy(x, mbcrypto_secret_slot_ptr_locked(idx), 32U);
        g_secret_read_count += 1ULL;
    }
    pthread_mutex_unlock(&g_secret_mu);

    /* Validate 1 <= x < order in constant time. */
    load_u256_be_to_le4(x, x_limbs);
    if ((ct_u256_is_nonzero(x_limbs) & ct_sub_u256(diff, x_limbs, order)) != 1ULL) {
        ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
        goto cleanup;
    }

    /* RFC 6979 Sec 2.3.4: h1 = bits2octets(digest32) mod order */
    ct_bits2octets_mod_order(h1, digest32, order);

    /* RFC 6979 Sec 3.2 steps b..g */
    memset(V, 0x01, 32U);
    memset(K, 0x00, 32U);
    {
        const uint8_t marker0 = 0x00U;
        const uint8_t marker1 = 0x01U;

        /* Step d & e */
        mbcrypto_hmac_sha256_k32(K, V, 32U, &marker0, 1U, x, 32U, h1, 32U, K);
        mbcrypto_hmac_sha256_k32(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);

        /* Step f & g */
        mbcrypto_hmac_sha256_k32(K, V, 32U, &marker1, 1U, x, 32U, h1, 32U, K);
        mbcrypto_hmac_sha256_k32(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);

        /* Step h: generate candidates until retry_idx-th valid 1 <= T < order */
        uint32_t accepted = 0U;
        int found = 0;
        for (uint32_t step = 0U; step < MBCRYPTO_RFC6979_MAX_DRBG_STEPS; ++step) {
            mbcrypto_hmac_sha256_k32(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);
            load_u256_be_to_le4(V, cand);
            uint64_t valid = ct_u256_is_nonzero(cand) & ct_sub_u256(diff, cand, order);
            if (valid == 1ULL) {
                if (accepted == retry_idx) {
                    memcpy(k_out, V, 32U);
                    found = 1;
                    break;
                }
                accepted += 1U;
            }
            /* Step h.3: K = HMAC(K, V || 0x00); V = HMAC(K, V) */
            mbcrypto_hmac_sha256_k32(K, V, 32U, &marker0, 1U, NULL, 0U, NULL, 0U, K);
            mbcrypto_hmac_sha256_k32(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);
        }

        if (!found) {
            ret = make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
            goto cleanup;
        }
    }

    /* Allocate winning k directly in guarded mmap secret arena (alloc_flags). */
    {
        mbcrypto_handle_t k_handle = 0ULL;
        mbcrypto_status_t st = mbcrypto_secret_alloc_with_flags(
            32U, alloc_flags, &k_handle, NULL);
        if (st.code != MBCRYPTO_OK) {
            ret = st;
            goto cleanup;
        }
        st = mbcrypto_secret_load(k_handle, k_out, 32U);
        if (st.code != MBCRYPTO_OK) {
            (void)mbcrypto_secret_wipe_free(k_handle);
            ret = st;
            goto cleanup;
        }
        *out_k_handle = k_handle;
        ret = make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
    }

cleanup:
    mbcrypto_secure_zero(x, sizeof(x));
    mbcrypto_secure_zero(h1, sizeof(h1));
    mbcrypto_secure_zero(K, sizeof(K));
    mbcrypto_secure_zero(V, sizeof(V));
    mbcrypto_secure_zero(k_out, sizeof(k_out));
    mbcrypto_wipe_u64_array(x_limbs, 4U);
    mbcrypto_wipe_u64_array(cand, 4U);
    mbcrypto_wipe_u64_array(diff, 4U);
    mbcrypto_wipe_u64_array(order, 4U);
    (void)mbcrypto_volatile_is_all_zero(x, sizeof(x));
    (void)mbcrypto_volatile_is_all_zero(K, sizeof(K));
    (void)mbcrypto_volatile_is_all_zero(V, sizeof(V));
    (void)mbcrypto_volatile_is_all_zero(k_out, sizeof(k_out));
    return ret;
}

mbcrypto_status_t mbcrypto_secret_query(
    mbcrypto_handle_t h, uint32_t *out_len, int *out_mlocked)
{
    if (out_len == NULL && out_mlocked == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st;
    }
    if (out_len != NULL) {
        *out_len = g_secret_slots[idx].len;
    }
    if (out_mlocked != NULL) {
        *out_mlocked = g_secret_slots[idx].mlocked;
    }
    pthread_mutex_unlock(&g_secret_mu);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_wipe_free(mbcrypto_handle_t h) {
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st;
    }
    secret_arena_slot_t *slot = &g_secret_slots[idx];
    uint8_t *slot_mem = mbcrypto_secret_slot_ptr_locked(idx);
    mbcrypto_secure_zero(slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);
    int verified_zero = mbcrypto_volatile_is_all_zero(
        slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);

    slot->mlocked = 0;
    slot->len     = 0U;

    if (slot->generation == UINT32_MAX) {
        slot->state = SLOT_EXHAUSTED;
    } else {
        slot->generation += 1U;
        slot->state = SLOT_FREE;
    }
    g_secret_wipe_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);

    if (!verified_zero) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_wipe_all(void) {
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int all_verified = 1;
    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        int forked = mbcrypto_region_is_forked(&g_secret_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(
            MBCRYPTO_ERR_INTERNAL,
            forked ? MBCRYPTO_DETAIL_FORKED_CHILD : MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_ARENA_MAX_SLOTS; ++i) {
        secret_arena_slot_t *slot = &g_secret_slots[i];
        uint8_t *slot_mem = mbcrypto_secret_slot_ptr_locked(i);
        mbcrypto_secure_zero(slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);
        if (!mbcrypto_volatile_is_all_zero(slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN)) {
            all_verified = 0;
        }
        if (slot->state == SLOT_LIVE) {
            slot->mlocked = 0;
            slot->len     = 0U;
            if (slot->generation == UINT32_MAX) {
                slot->state = SLOT_EXHAUSTED;
            } else {
                slot->generation += 1U;
                slot->state = SLOT_FREE;
            }
            g_secret_wipe_count += 1ULL;
        }
    }
    pthread_mutex_unlock(&g_secret_mu);

    if (!all_verified) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

uint32_t mbcrypto_secret_arena_active_count(void) {
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return 0U;
    }
    uint32_t count = 0U;
    pthread_mutex_lock(&g_secret_mu);
    if (mbcrypto_secret_arena_ensure_init_locked()) {
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_ARENA_MAX_SLOTS; ++i) {
            if (g_secret_slots[i].state == SLOT_LIVE) {
                count += 1U;
            }
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    return count;
}

uint64_t mbcrypto_secret_arena_wipe_count(void) {
    pthread_mutex_lock(&g_secret_mu);
    uint64_t count = g_secret_wipe_count;
    pthread_mutex_unlock(&g_secret_mu);
    return count;
}

uint64_t mbcrypto_secret_arena_read_count(void) {
    pthread_mutex_lock(&g_secret_mu);
    uint64_t count = g_secret_read_count;
    pthread_mutex_unlock(&g_secret_mu);
    return count;
}

uint32_t mbcrypto_secret_arena_policy_flags(void) {
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return 0U;
    }
    pthread_mutex_lock(&g_secret_mu);
    uint32_t flags = 0U;
    if (mbcrypto_secret_arena_ensure_init_locked()) {
        flags = g_secret_region.policy_flags;
    }
    pthread_mutex_unlock(&g_secret_mu);
    return flags;
}

int mbcrypto_secret_arena_slot_is_wiped(mbcrypto_handle_t h) {
    if (mbcrypto_region_is_forked(&g_secret_region)) {
        return 0;
    }
    uint32_t slot_id = handle_slot_id(h);
    uint32_t gen     = handle_generation(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_SECRET_ARENA_MAX_SLOTS || gen == 0U) {
        return 0;
    }
    uint32_t idx = slot_id - 1U;
    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_secret_mu);
        return 0;
    }
    /* Only report wiped if the handle is no longer live (freed or retired). */
    secret_arena_slot_t *slot = &g_secret_slots[idx];
    int handle_still_live = (slot->state == SLOT_LIVE && slot->generation == gen);
    int all_zero = 0;
    if (!handle_still_live) {
        all_zero = mbcrypto_volatile_is_all_zero(
            mbcrypto_secret_slot_ptr_locked(idx), MBCRYPTO_SECRET_ARENA_MAX_LEN);
    }
    pthread_mutex_unlock(&g_secret_mu);
    return all_zero;
}

/* Flat-return MoonBit FFI shims for the Scoped Secret Arena */
uint64_t mbcrypto_mbt_secret_alloc_with_flags(
    int32_t len, uint32_t alloc_flags, int32_t *out_mlocked, uint64_t *out_status)
{
    if (out_status == NULL || out_mlocked == NULL) {
        return 0ULL;
    }
    *out_mlocked = 0;
    if (len < 0) {
        *out_status = pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
        return 0ULL;
    }
    mbcrypto_handle_t h = 0ULL;
    int locked = 0;
    mbcrypto_status_t st = mbcrypto_secret_alloc_with_flags((size_t)len, alloc_flags, &h, &locked);
    *out_mlocked = (int32_t)locked;
    *out_status = pack_status(st);
    return h;
}

uint64_t mbcrypto_mbt_secret_alloc(
    int32_t len, int32_t *out_mlocked, uint64_t *out_status)
{
    return mbcrypto_mbt_secret_alloc_with_flags(
        len, MBCRYPTO_ALLOC_BEST_EFFORT, out_mlocked, out_status);
}

uint64_t mbcrypto_mbt_secret_load(
    mbcrypto_handle_t h, const uint8_t *src, int32_t len)
{
    if (len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    return pack_status(mbcrypto_secret_load(h, src, (size_t)len));
}

uint64_t mbcrypto_mbt_secret_read(
    mbcrypto_handle_t h, uint8_t *dst, int32_t len)
{
    if (len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    return pack_status(mbcrypto_secret_read(h, dst, (size_t)len));
}

uint64_t mbcrypto_mbt_secret_read_u64_le4(
    mbcrypto_handle_t h, uint64_t *out4, int32_t out4_len)
{
    if (out4 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (out4_len != 4) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    return pack_status(mbcrypto_secret_read_u64_le4(h, out4));
}

void mbcrypto_mbt_wipe_u64_array(uint64_t *buf, int32_t len) {
    if (buf == NULL || len <= 0) {
        return;
    }
    mbcrypto_wipe_u64_array(buf, (uint32_t)len);
}

uint64_t mbcrypto_mbt_rfc6979_sha256_derive_k(
    mbcrypto_handle_t secret_handle,
    const uint8_t *digest32,
    int32_t digest_len,
    const uint8_t *order_be32,
    int32_t order_len,
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_status)
{
    if (out_status == NULL) {
        return 0ULL;
    }
    if (digest_len != 32 || order_len != 32) {
        *out_status = pack_status(
            make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
        return 0ULL;
    }
    mbcrypto_handle_t k_handle = 0ULL;
    mbcrypto_status_t st = mbcrypto_rfc6979_sha256_derive_k(
        secret_handle, digest32, order_be32, retry_idx, alloc_flags, &k_handle);
    *out_status = pack_status(st);
    return k_handle;
}

uint64_t mbcrypto_mbt_secret_wipe_free(mbcrypto_handle_t h) {
    return pack_status(mbcrypto_secret_wipe_free(h));
}

uint64_t mbcrypto_mbt_secret_wipe_all(void) {
    return pack_status(mbcrypto_secret_wipe_all());
}

int32_t mbcrypto_mbt_secret_slot_is_wiped(mbcrypto_handle_t h) {
    return (int32_t)mbcrypto_secret_arena_slot_is_wiped(h);
}

uint32_t mbcrypto_mbt_key_arena_policy_flags(void) {
    return mbcrypto_key_arena_policy_flags();
}

/* -------------------------------------------------------------------------- */
/* Optional Test Hooks (compiled only with -DMBCRYPTO_TEST_HOOKS)             */
/* -------------------------------------------------------------------------- */

#ifdef MBCRYPTO_TEST_HOOKS
void mbcrypto_test_set_force_mlock_fail(int force_fail) {
    pthread_mutex_lock(&g_secret_mu);
    g_test_force_mlock_fail = force_fail ? 1 : 0;
    pthread_mutex_unlock(&g_secret_mu);
}

int mbcrypto_secret_verify_wiped_for_test(mbcrypto_handle_t h) {
    return mbcrypto_secret_arena_slot_is_wiped(h);
}

mbcrypto_handle_t mbcrypto_test_set_secret_slot_generation(
    mbcrypto_handle_t h, uint32_t gen)
{
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_SECRET_ARENA_MAX_SLOTS || gen == 0U) {
        return 0ULL;
    }
    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_secret_mu);
        return 0ULL;
    }
    g_secret_slots[slot_id - 1U].generation = gen;
    mbcrypto_handle_t updated = make_handle(slot_id - 1U, gen);
    pthread_mutex_unlock(&g_secret_mu);
    return updated;
}

int mbcrypto_test_secret_slot_is_exhausted(mbcrypto_handle_t h) {
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_SECRET_ARENA_MAX_SLOTS) {
        return 0;
    }
    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_secret_mu);
        return 0;
    }
    int exhausted = (g_secret_slots[slot_id - 1U].state == SLOT_EXHAUSTED) ? 1 : 0;
    pthread_mutex_unlock(&g_secret_mu);
    return exhausted;
}

const volatile uint8_t *mbcrypto_test_secret_slot_addr(mbcrypto_handle_t h) {
    pthread_mutex_lock(&g_secret_mu);
    if (!mbcrypto_secret_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_secret_mu);
        return NULL;
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(h, &idx);
    const volatile uint8_t *ptr = (st.code == MBCRYPTO_OK)
        ? (const volatile uint8_t *)mbcrypto_secret_slot_ptr_locked(idx) : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_secret_guard_before_addr(void) {
    pthread_mutex_lock(&g_secret_mu);
    const volatile uint8_t *ptr = mbcrypto_secret_arena_ensure_init_locked()
        ? (const volatile uint8_t *)g_secret_region.mmap_base : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_secret_guard_after_addr(void) {
    pthread_mutex_lock(&g_secret_mu);
    const volatile uint8_t *ptr = mbcrypto_secret_arena_ensure_init_locked()
        ? (const volatile uint8_t *)(g_secret_region.data_base + g_secret_region.data_bytes) : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

void mbcrypto_test_secret_arena_teardown(void) {
    pthread_mutex_lock(&g_secret_mu);
    mbcrypto_region_teardown_locked(&g_secret_region);
    g_secret_next_slot = 0U;
    pthread_mutex_unlock(&g_secret_mu);
}

const volatile uint8_t *mbcrypto_test_key_slot_addr(mbcrypto_handle_t h) {
    uint32_t slot_id = handle_slot_id(h);
    uint32_t gen     = handle_generation(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS || gen == 0U) {
        return NULL;
    }
    pthread_mutex_lock(&g_table_mu);
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return NULL;
    }
    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    const volatile uint8_t *ptr = (slot->state == SLOT_LIVE && slot->generation == gen)
        ? (const volatile uint8_t *)mbcrypto_key_slot_ptr_from_base(g_key_region.data_base, slot_id - 1U)
        : NULL;
    pthread_mutex_unlock(&slot->mu);
    pthread_mutex_unlock(&g_table_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_key_guard_before_addr(void) {
    pthread_mutex_lock(&g_table_mu);
    const volatile uint8_t *ptr = mbcrypto_key_arena_ensure_init_locked()
        ? (const volatile uint8_t *)g_key_region.mmap_base : NULL;
    pthread_mutex_unlock(&g_table_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_key_guard_after_addr(void) {
    pthread_mutex_lock(&g_table_mu);
    const volatile uint8_t *ptr = mbcrypto_key_arena_ensure_init_locked()
        ? (const volatile uint8_t *)(g_key_region.data_base + g_key_region.data_bytes) : NULL;
    pthread_mutex_unlock(&g_table_mu);
    return ptr;
}

void mbcrypto_test_key_arena_teardown(void) {
    pthread_mutex_lock(&g_table_mu);
    mbcrypto_region_teardown_locked(&g_key_region);
    g_next_slot = 0U;
    pthread_mutex_unlock(&g_table_mu);
}

void mbcrypto_test_set_in_flight_hook(mbcrypto_hook_fn fn, void *ctx) {
    pthread_mutex_lock(&g_hook_mu);
    g_hook_fn  = fn;
    g_hook_ctx = ctx;
    pthread_mutex_unlock(&g_hook_mu);
}

int mbcrypto_test_slot_is_zeroed(mbcrypto_handle_t h) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return 0;
    }
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS) {
        return 0;
    }
    pthread_mutex_lock(&g_table_mu);
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0;
    }
    const uint8_t *key_block =
        mbcrypto_key_slot_ptr_from_base(g_key_region.data_base, slot_id - 1U);
    pthread_mutex_unlock(&g_table_mu);

    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    int zeroed = mbcrypto_volatile_is_all_zero(key_block, 64U);
    pthread_mutex_unlock(&slot->mu);
    return zeroed;
}

int mbcrypto_test_slot_is_exhausted(mbcrypto_handle_t h) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return 0;
    }
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS) {
        return 0;
    }
    pthread_mutex_lock(&g_table_mu);
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0;
    }
    pthread_mutex_unlock(&g_table_mu);

    key_slot_t *slot = &g_slots[slot_id - 1U];
    pthread_mutex_lock(&slot->mu);
    int exhausted = (slot->state == SLOT_EXHAUSTED) ? 1 : 0;
    pthread_mutex_unlock(&slot->mu);
    return exhausted;
}

mbcrypto_handle_t mbcrypto_test_set_slot_generation(mbcrypto_handle_t h, uint32_t gen) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return 0ULL;
    }
    uint32_t slot_id = handle_slot_id(h);
    if (slot_id == 0U || slot_id > MBCRYPTO_MAX_SLOTS || gen == 0U) {
        return 0ULL;
    }
    pthread_mutex_lock(&g_table_mu);
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0ULL;
    }
    pthread_mutex_unlock(&g_table_mu);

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
