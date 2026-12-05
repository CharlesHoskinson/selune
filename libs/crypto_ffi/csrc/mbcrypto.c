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
#include "mbcrypto_build_stamp.h"

#if defined(SELUNE_RELEASE_BUILD) && \
    (defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS))
#error "MBCRYPTO_TEST_HOOKS / SELUNE_VAULT_TEST_HOOKS are forbidden in SELUNE_RELEASE_BUILD"
#endif

#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <setjmp.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#if defined(__unix__) || defined(__APPLE__)
#if !defined(__CPROVER__) && !defined(CPROVER)
#include <signal.h>
#endif
#include <sys/mman.h>
#include <sys/resource.h>
#include <sys/types.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/random.h>
#if !defined(__CPROVER__) && !defined(CPROVER)
#include <sys/syscall.h>
#endif
#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
#include <sys/auxv.h>
#ifndef HWCAP_SHA2
#define HWCAP_SHA2 (1UL << 6)
#endif
#endif
#endif
#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
#include <arm_neon.h>
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
#include <cpuid.h>
#include <immintrin.h>
#endif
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

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE void mbcrypto_sha256_compress_sw_ws(
    uint32_t state[8], const uint8_t block[64], uint32_t w[64])
{
    /* Use w[0..15] as a 16-word sliding message schedule and w[16..23] as the
     * working digest registers (a..h) inside the caller-owned mlocked workspace.
     * This keeps register pressure <= 8 GPRs so neither GCC nor Clang spills
     * secret state or workspace pointers to stack/red-zone slots on x86-64 or
     * ARM64 (SFC-023 / R1-02 / A1-12). */
    volatile uint32_t *vw = (volatile uint32_t *)w;
    volatile uint32_t *st = vw + 16;

    for (uint32_t i = 0U; i < 16U; ++i) {
        vw[i] = load_be32(block + (size_t)i * 4U);
    }

    for (uint32_t i = 0U; i < 8U; ++i) {
        st[i] = state[i];
    }

    for (uint32_t i = 0U; i < 64U; ++i) {
        uint32_t wi;
        if (i < 16U) {
            wi = vw[i];
        } else {
            uint32_t w15 = vw[(i + 1U) & 15U];
            uint32_t w2  = vw[(i + 14U) & 15U];
            uint32_t s0  = rotr32(w15, 7U) ^ rotr32(w15, 18U) ^ (w15 >> 3U);
            uint32_t s1  = rotr32(w2, 17U) ^ rotr32(w2, 19U) ^ (w2 >> 10U);
            wi = vw[i & 15U] + s0 + vw[(i + 9U) & 15U] + s1;
            vw[i & 15U] = wi;
        }

        uint32_t e = st[4];
        uint32_t f = st[5];
        uint32_t g = st[6];
        uint32_t h = st[7];
        uint32_t t = h
            + (rotr32(e, 6U) ^ rotr32(e, 11U) ^ rotr32(e, 25U))
            + ((e & f) ^ ((~e) & g))
            + SHA256_K[i]
            + wi;

        uint32_t d = st[3];
        st[7] = g;
        st[6] = f;
        st[5] = e;
        st[4] = d + t;

        uint32_t a = st[0];
        uint32_t b = st[1];
        uint32_t c = st[2];
        t += (rotr32(a, 2U) ^ rotr32(a, 13U) ^ rotr32(a, 22U))
           + ((a & b) ^ (a & c) ^ (b & c));
        st[3] = c;
        st[2] = b;
        st[1] = a;
        st[0] = t;
    }

    for (uint32_t i = 0U; i < 8U; ++i) {
        state[i] += st[i];
    }

    /* Inline volatile wipe keeps mbcrypto_sha256_compress_sw_ws a pure leaf
     * function with zero stack spills (R1-02 / A1-12). */
    for (uint32_t i = 0U; i < 64U; ++i) {
        vw[i] = 0U;
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(w) : "memory");
#endif
}

static inline void sha256_compress_sw_ws(
    uint32_t state[8], const uint8_t block[64], uint32_t w[64])
{
    mbcrypto_sha256_compress_sw_ws(state, block, w);
}

static void sha256_compress_sw(uint32_t state[8], const uint8_t block[64]) {
    uint32_t w[64];
    sha256_compress_sw_ws(state, block, w);
}

#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa, target("+crypto")))
#else
__attribute__((noinline, target("+crypto")))
#endif
MBCRYPTO_LINKAGE void mbcrypto_sha256_compress_block_armv8(
    uint32_t state[8], const uint8_t p[64])
{
    /* Single-block leaf kernel: zero loop -> zero LICM hoisting of SHA256_K ->
     * ALL active vectors fit strictly in caller-saved v0..v7, v16..v31 with
     * ZERO stack frame and ZERO stack stores in both GCC and Clang (A1-12). */
    uint32x4_t abcd = vld1q_u32(state);
    uint32x4_t efgh = vld1q_u32(state + 4);
    uint32x4_t abcd_orig = abcd;
    uint32x4_t efgh_orig = efgh;

#if defined(__BYTE_ORDER__) && (__BYTE_ORDER__ == __ORDER_BIG_ENDIAN__)
    uint32x4_t m0 = vreinterpretq_u32_u8(vld1q_u8(p + 0U));
    uint32x4_t m1 = vreinterpretq_u32_u8(vld1q_u8(p + 16U));
    uint32x4_t m2 = vreinterpretq_u32_u8(vld1q_u8(p + 32U));
    uint32x4_t m3 = vreinterpretq_u32_u8(vld1q_u8(p + 48U));
#else
    uint32x4_t m0 = vreinterpretq_u32_u8(vrev32q_u8(vld1q_u8(p + 0U)));
    uint32x4_t m1 = vreinterpretq_u32_u8(vrev32q_u8(vld1q_u8(p + 16U)));
    uint32x4_t m2 = vreinterpretq_u32_u8(vrev32q_u8(vld1q_u8(p + 32U)));
    uint32x4_t m3 = vreinterpretq_u32_u8(vrev32q_u8(vld1q_u8(p + 48U)));
#endif
    uint32x4_t t0 = vaddq_u32(m0, vld1q_u32(&SHA256_K[0]));
    uint32x4_t t1 = vaddq_u32(m1, vld1q_u32(&SHA256_K[4]));
    uint32x4_t abcd_prev;

#define MB_ARMV8_STEP(TCUR, TNEXT, MNEXT, KOFF, M0, M1, M2, M3)          \
    do {                                                                 \
        abcd_prev = abcd;                                                \
        abcd = vsha256hq_u32(abcd, efgh, (TCUR));                        \
        (M0) = vsha256su0q_u32((M0), (M1));                              \
        efgh = vsha256h2q_u32(efgh, abcd_prev, (TCUR));                  \
        (M0) = vsha256su1q_u32((M0), (M2), (M3));                        \
        (TNEXT) = vaddq_u32((MNEXT), vld1q_u32(&SHA256_K[(KOFF)]));      \
    } while (0)

#define MB_ARMV8_TAIL(TCUR)                                              \
    do {                                                                 \
        abcd_prev = abcd;                                                \
        abcd = vsha256hq_u32(abcd, efgh, (TCUR));                        \
        efgh = vsha256h2q_u32(efgh, abcd_prev, (TCUR));                  \
    } while (0)

    MB_ARMV8_STEP(t0, t0, m2,  8, m0, m1, m2, m3);
    MB_ARMV8_STEP(t1, t1, m3, 12, m1, m2, m3, m0);
    MB_ARMV8_STEP(t0, t0, m0, 16, m2, m3, m0, m1);
    MB_ARMV8_STEP(t1, t1, m1, 20, m3, m0, m1, m2);

    MB_ARMV8_STEP(t0, t0, m2, 24, m0, m1, m2, m3);
    MB_ARMV8_STEP(t1, t1, m3, 28, m1, m2, m3, m0);
    MB_ARMV8_STEP(t0, t0, m0, 32, m2, m3, m0, m1);
    MB_ARMV8_STEP(t1, t1, m1, 36, m3, m0, m1, m2);

    MB_ARMV8_STEP(t0, t0, m2, 40, m0, m1, m2, m3);
    MB_ARMV8_STEP(t1, t1, m3, 44, m1, m2, m3, m0);
    MB_ARMV8_STEP(t0, t0, m0, 48, m2, m3, m0, m1);
    MB_ARMV8_STEP(t1, t1, m1, 52, m3, m0, m1, m2);

    MB_ARMV8_TAIL(t0); t0 = vaddq_u32(m2, vld1q_u32(&SHA256_K[56]));
    MB_ARMV8_TAIL(t1); t1 = vaddq_u32(m3, vld1q_u32(&SHA256_K[60]));
    MB_ARMV8_TAIL(t0);
    MB_ARMV8_TAIL(t1);

#undef MB_ARMV8_STEP
#undef MB_ARMV8_TAIL

    abcd = vaddq_u32(abcd, abcd_orig);
    efgh = vaddq_u32(efgh, efgh_orig);

    vst1q_u32(state, abcd);
    vst1q_u32(state + 4, efgh);
}

static void sha256_compress_blocks_armv8(
    uint32_t state[8], const uint8_t *blocks, size_t nblocks)
{
    for (size_t blk = 0U; blk < nblocks; ++blk) {
        mbcrypto_sha256_compress_block_armv8(state, blocks + blk * 64U);
    }
}
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
__attribute__((target("sha,sse4.1")))
static void sha256_compress_blocks_x86_shani(
    uint32_t state[8], const uint8_t *blocks, size_t nblocks)
{
    const __m128i shuf_mask = _mm_set_epi64x(
        (long long)0x0c0d0e0f08090a0bULL, (long long)0x0405060700010203ULL);
    __m128i tmp = _mm_shuffle_epi32(
        _mm_loadu_si128((const __m128i *)(const void *)state), 0xB1);
    __m128i s1 = _mm_shuffle_epi32(
        _mm_loadu_si128((const __m128i *)(const void *)(state + 4)), 0x1B);
    __m128i state0 = _mm_alignr_epi8(tmp, s1, 8);
    __m128i state1 = _mm_blend_epi16(s1, tmp, 0xF0);

    for (size_t blk = 0U; blk < nblocks; ++blk) {
        const uint8_t *p = blocks + blk * 64U;
        __m128i state0_orig = state0;
        __m128i state1_orig = state1;

        __m128i m0 = _mm_shuffle_epi8(
            _mm_loadu_si128((const __m128i *)(const void *)(p + 0U)), shuf_mask);
        __m128i m1 = _mm_shuffle_epi8(
            _mm_loadu_si128((const __m128i *)(const void *)(p + 16U)), shuf_mask);
        __m128i m2 = _mm_shuffle_epi8(
            _mm_loadu_si128((const __m128i *)(const void *)(p + 32U)), shuf_mask);
        __m128i m3 = _mm_shuffle_epi8(
            _mm_loadu_si128((const __m128i *)(const void *)(p + 48U)), shuf_mask);
        __m128i msg;

#define MB_X86_SHA256_4ROUNDS(M, KOFF)                                                      \
        do {                                                                                \
            msg = _mm_add_epi32((M), _mm_loadu_si128((const __m128i *)(const void *)&SHA256_K[(KOFF)])); \
            state1 = _mm_sha256rnds2_epu32(state1, state0, msg);                            \
            msg = _mm_shuffle_epi32(msg, 0x0E);                                             \
            state0 = _mm_sha256rnds2_epu32(state0, state1, msg);                            \
        } while (0)

#define MB_X86_SHA256_SCHED(M0, M1, M2, M3)                                                 \
        do {                                                                                \
            (M0) = _mm_sha256msg1_epu32((M0), (M1));                                        \
            (M0) = _mm_add_epi32((M0), _mm_alignr_epi8((M3), (M2), 4));                     \
            (M0) = _mm_sha256msg2_epu32((M0), (M3));                                        \
        } while (0)

        MB_X86_SHA256_4ROUNDS(m0,  0); MB_X86_SHA256_SCHED(m0, m1, m2, m3);
        MB_X86_SHA256_4ROUNDS(m1,  4); MB_X86_SHA256_SCHED(m1, m2, m3, m0);
        MB_X86_SHA256_4ROUNDS(m2,  8); MB_X86_SHA256_SCHED(m2, m3, m0, m1);
        MB_X86_SHA256_4ROUNDS(m3, 12); MB_X86_SHA256_SCHED(m3, m0, m1, m2);

        MB_X86_SHA256_4ROUNDS(m0, 16); MB_X86_SHA256_SCHED(m0, m1, m2, m3);
        MB_X86_SHA256_4ROUNDS(m1, 20); MB_X86_SHA256_SCHED(m1, m2, m3, m0);
        MB_X86_SHA256_4ROUNDS(m2, 24); MB_X86_SHA256_SCHED(m2, m3, m0, m1);
        MB_X86_SHA256_4ROUNDS(m3, 28); MB_X86_SHA256_SCHED(m3, m0, m1, m2);

        MB_X86_SHA256_4ROUNDS(m0, 32); MB_X86_SHA256_SCHED(m0, m1, m2, m3);
        MB_X86_SHA256_4ROUNDS(m1, 36); MB_X86_SHA256_SCHED(m1, m2, m3, m0);
        MB_X86_SHA256_4ROUNDS(m2, 40); MB_X86_SHA256_SCHED(m2, m3, m0, m1);
        MB_X86_SHA256_4ROUNDS(m3, 44); MB_X86_SHA256_SCHED(m3, m0, m1, m2);

        MB_X86_SHA256_4ROUNDS(m0, 48);
        MB_X86_SHA256_4ROUNDS(m1, 52);
        MB_X86_SHA256_4ROUNDS(m2, 56);
        MB_X86_SHA256_4ROUNDS(m3, 60);

#undef MB_X86_SHA256_4ROUNDS
#undef MB_X86_SHA256_SCHED

        state0 = _mm_add_epi32(state0, state0_orig);
        state1 = _mm_add_epi32(state1, state1_orig);
    }

    tmp = _mm_shuffle_epi32(state0, 0x1B);
    s1 = _mm_shuffle_epi32(state1, 0xB1);
    _mm_storeu_si128((__m128i *)(void *)state, _mm_blend_epi16(tmp, s1, 0xF0));
    _mm_storeu_si128((__m128i *)(void *)(state + 4), _mm_alignr_epi8(s1, tmp, 8));
}
#endif

static _Atomic int g_sha256_hw_state = 0; /* 0 = unknown, 1 = sw, 2 = hw */
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
static _Atomic int g_test_force_sha256_sw = 0;
#endif

static int mbcrypto_sha256_hw_detect(void) {
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_force_sha256_sw, memory_order_acquire) != 0) {
        return 0;
    }
#endif
    int cached = atomic_load_explicit(&g_sha256_hw_state, memory_order_relaxed);
    if (cached != 0) {
        return cached == 2 ? 1 : 0;
    }
    int has_hw = 0;
#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
#if defined(__linux__)
    unsigned long hwcap = getauxval(AT_HWCAP);
    has_hw = ((hwcap & HWCAP_SHA2) != 0UL) ? 1 : 0;
#elif defined(__APPLE__)
    has_hw = 1;
#endif
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
    unsigned int max_leaf = __get_cpuid_max(0U, NULL);
    if (max_leaf >= 7U) {
        unsigned int eax = 0U, ebx = 0U, ecx = 0U, edx = 0U;
        if (__get_cpuid(1U, &eax, &ebx, &ecx, &edx) != 0) {
            int has_ssse3 = ((ecx & (1U << 9)) != 0U) ? 1 : 0;
            int has_sse41 = ((ecx & (1U << 19)) != 0U) ? 1 : 0;
            if (has_ssse3 && has_sse41 &&
                __get_cpuid_count(7U, 0U, &eax, &ebx, &ecx, &edx) != 0) {
                has_hw = ((ebx & (1U << 29)) != 0U) ? 1 : 0;
            }
        }
    }
#endif
    atomic_store_explicit(&g_sha256_hw_state, has_hw ? 2 : 1, memory_order_relaxed);
    return has_hw;
}

MBCRYPTO_LINKAGE int mbcrypto_sha256_hw_enabled(void) {
    return mbcrypto_sha256_hw_detect();
}

static void sha256_compress_blocks_ws(
    uint32_t state[8], const uint8_t *blocks, size_t nblocks, uint32_t w[64])
{
    if (nblocks == 0U) {
        return;
    }
#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
    if (mbcrypto_sha256_hw_detect()) {
        sha256_compress_blocks_armv8(state, blocks, nblocks);
        return;
    }
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
    if (mbcrypto_sha256_hw_detect()) {
        sha256_compress_blocks_x86_shani(state, blocks, nblocks);
        return;
    }
#endif
    for (size_t i = 0U; i < nblocks; ++i) {
        sha256_compress_sw_ws(state, blocks + i * 64U, w);
    }
}

static void sha256_compress_blocks(
    uint32_t state[8], const uint8_t *blocks, size_t nblocks)
{
    if (nblocks == 0U) {
        return;
    }
#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
    if (mbcrypto_sha256_hw_detect()) {
        sha256_compress_blocks_armv8(state, blocks, nblocks);
        return;
    }
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
    if (mbcrypto_sha256_hw_detect()) {
        sha256_compress_blocks_x86_shani(state, blocks, nblocks);
        return;
    }
#endif
    for (size_t i = 0U; i < nblocks; ++i) {
        sha256_compress_sw(state, blocks + i * 64U);
    }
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

static void sha256_update_ws(
    sha256_ctx_t *ctx, const uint8_t *data, size_t len, uint32_t w[64])
{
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
            sha256_compress_blocks_ws(ctx->state, ctx->buf, 1U, w);
            ctx->buf_len = 0U;
        }
    }

    size_t rem_after_head = len - offset;
    size_t full_blocks = rem_after_head >> 6;
    if (full_blocks > 0U) {
        sha256_compress_blocks_ws(ctx->state, data + offset, full_blocks, w);
        offset += full_blocks << 6;
    }

    if (offset < len) {
        size_t rem = len - offset;
        memcpy(ctx->buf, data + offset, rem);
        ctx->buf_len = rem;
    }
}

static void sha256_final_ws(
    sha256_ctx_t *ctx, uint8_t out[32], uint32_t w[64])
{
    uint64_t total_bits = ctx->bit_len;
    uint8_t pad = 0x80U;
    ctx->buf[ctx->buf_len++] = pad;

    if (ctx->buf_len > 56U) {
        memset(ctx->buf + ctx->buf_len, 0, 64U - ctx->buf_len);
        sha256_compress_blocks_ws(ctx->state, ctx->buf, 1U, w);
        ctx->buf_len = 0U;
    }

    memset(ctx->buf + ctx->buf_len, 0, 56U - ctx->buf_len);
    for (int i = 0; i < 8; ++i) {
        ctx->buf[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xFFU);
    }
    sha256_compress_blocks_ws(ctx->state, ctx->buf, 1U, w);

    for (int i = 0; i < 8; ++i) {
        store_be32(out + (size_t)i * 4U, ctx->state[i]);
    }

    mbcrypto_secure_zero(ctx, sizeof(*ctx));
    mbcrypto_secure_zero(w, 64U * sizeof(uint32_t));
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
            sha256_compress_blocks(ctx->state, ctx->buf, 1U);
            ctx->buf_len = 0U;
        }
    }

    size_t rem_after_head = len - offset;
    size_t full_blocks = rem_after_head >> 6;
    if (full_blocks > 0U) {
        sha256_compress_blocks(ctx->state, data + offset, full_blocks);
        offset += full_blocks << 6;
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
        sha256_compress_blocks(ctx->state, ctx->buf, 1U);
        ctx->buf_len = 0U;
    }

    memset(ctx->buf + ctx->buf_len, 0, 56U - ctx->buf_len);
    for (int i = 0; i < 8; ++i) {
        ctx->buf[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xFFU);
    }
    sha256_compress_blocks(ctx->state, ctx->buf, 1U);

    for (int i = 0; i < 8; ++i) {
        store_be32(out + (size_t)i * 4U, ctx->state[i]);
    }

    mbcrypto_secure_zero(ctx, sizeof(*ctx));
}

MBCRYPTO_LINKAGE void mbcrypto_sha256_bytes(
    const uint8_t *msg, size_t len, uint8_t out32[32])
{
    if (out32 == NULL) {
        return;
    }
    if (msg == NULL && len > 0U) {
        memset(out32, 0, 32U);
        return;
    }
    uint32_t state[8] = {
        0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
        0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U
    };
    size_t full_blocks = len >> 6;
    if (full_blocks > 0U) {
        sha256_compress_blocks(state, msg, full_blocks);
    }
    size_t offset = full_blocks << 6;
    size_t rem = len - offset;
    uint8_t tail[64];
    if (rem > 0U) {
        memcpy(tail, msg + offset, rem);
    }
    tail[rem] = 0x80U;
    size_t tail_pos = rem + 1U;
    if (tail_pos > 56U) {
        memset(tail + tail_pos, 0, 64U - tail_pos);
        sha256_compress_blocks(state, tail, 1U);
        tail_pos = 0U;
    }
    memset(tail + tail_pos, 0, 56U - tail_pos);
    uint64_t total_bits = (uint64_t)len * 8ULL;
    for (int i = 0; i < 8; ++i) {
        tail[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xFFU);
    }
    sha256_compress_blocks(state, tail, 1U);
    for (int i = 0; i < 8; ++i) {
        store_be32(out32 + (size_t)i * 4U, state[i]);
    }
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
    SLOT_FREE        = 0U,
    SLOT_LIVE        = 1U,
    SLOT_RETIRING    = 2U,
    SLOT_EXHAUSTED   = 3U,
    SLOT_QUARANTINED = 4U
};

/* Guarded-arena keyed HMAC-SHA-256 working state (exact 512 B), placed strictly
 * in the mlocked tail of g_key_region so zero key-dependent HMAC intermediates
 * or software SHA-256 schedules (sha_w[64]) live on the thread stack (V032-H-018). */
typedef struct {
    sha256_ctx_t ctx;        /* 112 B on LP64 */
    uint8_t      pad[64];    /*  64 B (reused for k0 / ipad / opad) */
    uint8_t      inner[32];  /*  32 B */
    uint8_t      tmp_out[32];/*  32 B */
    uint32_t     sha_w[64];  /* 256 B (software SHA-256 message schedule) */
    uint8_t      reserved[MBCRYPTO_HMAC_WORKSPACE_SLOT_BYTES - sizeof(sha256_ctx_t) - 64U - 32U - 32U - (64U * sizeof(uint32_t))];
} sf_hmac_keyed_workspace_t;

_Static_assert(sizeof(sf_hmac_keyed_workspace_t) == MBCRYPTO_HMAC_WORKSPACE_SLOT_BYTES,
               "sf_hmac_keyed_workspace_t must fit exactly in one 512-byte mlocked HMAC workspace slot");

#define MBCRYPTO_KEY_REGION_RAW_BYTES \
    (((size_t)MBCRYPTO_MAX_SLOTS * 64U) + \
     ((size_t)MBCRYPTO_HMAC_WORKSPACE_SLOTS * (size_t)MBCRYPTO_HMAC_WORKSPACE_SLOT_BYTES))
#define MBCRYPTO_SECRET_REGION_RAW_BYTES \
    ((size_t)MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN)
#define MBCRYPTO_VAULT_REGION_RAW_BYTES \
    (((size_t)MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN) + \
     ((size_t)MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS * (size_t)MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES))

/* -------------------------------------------------------------------------- */
/* Guarded mmap Region Infrastructure (D1-F4, D1-F5, SOL-03, CR-09)           */
/* -------------------------------------------------------------------------- */

#define MBCRYPTO_KEY_RETIRED_RING_CAP    1024U
#define MBCRYPTO_SECRET_RETIRED_RING_CAP 512U

typedef struct {
    int            state;        /* 0=uninit, 1=ready, -1=failed_or_forked */
    _Atomic pid_t  owner_pid;    /* getpid() at init; != getpid() in forked child */
    uint8_t       *mmap_base;    /* start of before-guard PROT_NONE page */
    uint8_t       *data_base;    /* start of page-aligned RW data region */
    size_t         data_bytes;   /* page-aligned RW data byte length */
    size_t         total_bytes;  /* data_bytes + 2 * page_size */
    uint32_t         policy_flags; /* MBCRYPTO_ARENA_FLAG_* */
    int              mlocked;      /* 1 if mlock() succeeded on data_base */
    _Atomic uint32_t last_detail;  /* A1-10: per-region init failure detail (ARENA_INIT_FAILED until state == 1) */
} mbcrypto_guarded_region_t;

/* R1-03: Unconditionally enforce full PAGE_ALIGNED | GUARD_PAGES | DONTFORK |
 * DONTDUMP | MLOCK_ACTIVE admission across ALL platforms (never weaken off Linux). */
#define MBCRYPTO_REQUIRED_GUARDED_FLAGS \
    (MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED | \
     MBCRYPTO_ARENA_FLAG_GUARD_PAGES  | \
     MBCRYPTO_ARENA_FLAG_DONTFORK     | \
     MBCRYPTO_ARENA_FLAG_DONTDUMP     | \
     MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE)

static inline int mbcrypto_region_is_admitted_locked(const mbcrypto_guarded_region_t *reg) {
    if (reg == NULL) {
        return 0;
    }
    if (reg->state != 1 || reg->data_base == NULL || reg->mlocked != 1) {
        return 0;
    }
    if ((reg->policy_flags & MBCRYPTO_REQUIRED_GUARDED_FLAGS) != MBCRYPTO_REQUIRED_GUARDED_FLAGS) {
        return 0;
    }
    return 1;
}

typedef struct {
    pthread_mutex_t mu;
    pthread_cond_t  cv;
    uint64_t        token;       /* live 64-bit CSPRNG capability token (0 if free/exhausted) */
    uint64_t        last_token;  /* last retired token (for zeroed/exhausted diagnostics) */
    uint64_t        gen_epoch;   /* monotonic process-wide generation epoch */
    uint32_t        generation;  /* never 0; never reset to 1 on teardown/re-init */
    uint32_t        state;
    uint32_t        active_ops;
    /* Key bytes live strictly in g_key_region guarded mmap (zero .bss secrets). */
} key_slot_t;

typedef struct {
    uint64_t token;       /* live 64-bit CSPRNG capability token (0 if free/exhausted) */
    uint64_t last_token;  /* last retired token (for slot_is_wiped/exhausted diagnostics) */
    uint64_t gen_epoch;   /* monotonic process-wide generation epoch */
    uint32_t generation;  /* never 0; never reset to 1 on teardown/re-init */
    uint32_t state;       /* SLOT_FREE, SLOT_LIVE, SLOT_EXHAUSTED */
    uint32_t domain;      /* MBCRYPTO_DOMAIN_GENERAL or MBCRYPTO_DOMAIN_ECDSA_VAULT */
    uint32_t curve_id;    /* 0 = untyped/general; MBCRYPTO_CURVE_* = typed VaultHandle */
    uint32_t len;         /* 1..MBCRYPTO_SECRET_ARENA_MAX_LEN when live */
    int      mlocked;     /* 1 if arena backing page lock succeeded, else 0 */
    /* R1-H7a / F-03: RFC 6979 nonce-slot binding to (d, gen, curve, digest, retry_idx) */
    uint8_t  rfc6979_bound;
    uint8_t  rfc6979_consumed;
    uint32_t bound_curve_id;
    uint32_t bound_retry_idx;
    uint64_t bound_d_token;
    uint64_t bound_d_gen;
    uint8_t  bound_digest32[32];
} secret_arena_slot_t;

enum {
    MBCRYPTO_SCRATCH_FREE        = 0U,
    MBCRYPTO_SCRATCH_IN_USE      = 1U,
    MBCRYPTO_SCRATCH_QUARANTINED = 2U
};

/* A1-14: Non-vacuous uncast static range & ordering proofs for SLOT_QUARANTINED and scratch states. */
_Static_assert(SLOT_QUARANTINED == 4U &&
               SLOT_QUARANTINED <= UINT8_MAX &&
               SLOT_QUARANTINED <= UINT32_MAX &&
               sizeof(((key_slot_t *)0)->state) == sizeof(uint32_t) &&
               sizeof(((secret_arena_slot_t *)0)->state) == sizeof(uint32_t),
               "slot state fields must hold uncast SLOT_QUARANTINED without truncation");
_Static_assert(SLOT_FREE == 0U && SLOT_LIVE == 1U && SLOT_RETIRING == 2U &&
               SLOT_EXHAUSTED == 3U && SLOT_QUARANTINED == 4U,
               "slot state enum values must remain distinct and ordered");
_Static_assert(MBCRYPTO_SCRATCH_QUARANTINED == 2U &&
               MBCRYPTO_SCRATCH_QUARANTINED <= UINT8_MAX &&
               MBCRYPTO_SCRATCH_FREE < MBCRYPTO_SCRATCH_IN_USE &&
               MBCRYPTO_SCRATCH_IN_USE < MBCRYPTO_SCRATCH_QUARANTINED,
               "uncast scratch state enum values must fit in uint8_t without truncation");

static pthread_mutex_t           g_lifecycle_mu         = PTHREAD_MUTEX_INITIALIZER;
static _Atomic int               g_lifecycle_registered = 0; /* 0=uninit, 1=ok, -1=failed (sticky in production; A1-19) */
static int                       g_atfork_installed     = 0;
static int                       g_atexit_installed     = 0;
static _Atomic uint64_t          g_global_gen_epoch     = 1ULL;
static _Atomic pid_t             g_owner_pid            = (pid_t)0;

static pthread_mutex_t           g_table_mu         = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t            g_key_drain_cv     = PTHREAD_COND_INITIALIZER;
static pthread_cond_t            g_hmac_ws_cv       = PTHREAD_COND_INITIALIZER;
static int                       g_slots_meta_init  = 0;
static int                       g_key_shutting_down = 0;
static uint32_t                  g_key_in_flight    = 0U;
static uint32_t                  g_next_slot        = 0U;
static key_slot_t                g_slots[MBCRYPTO_MAX_SLOTS];
static uint8_t                   g_hmac_ws_state[MBCRYPTO_HMAC_WORKSPACE_SLOTS];
static uint64_t                  g_key_retired_tokens[MBCRYPTO_KEY_RETIRED_RING_CAP];
static uint32_t                  g_key_retired_head = 0U;
static mbcrypto_guarded_region_t g_key_region       = { 0, 0, NULL, NULL, 0U, 0U, 0U, 0, MBCRYPTO_DETAIL_ARENA_INIT_FAILED };

static pthread_mutex_t           g_secret_mu             = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t            g_secret_drain_cv       = PTHREAD_COND_INITIALIZER;
static int                       g_secret_meta_init      = 0;
static int                       g_secret_shutting_down  = 0;
static uint32_t                  g_secret_in_flight      = 0U;
static uint32_t                  g_secret_next_slot      = 0U;
static uint32_t                  g_vault_next_slot       = 0U;
static uint64_t                  g_secret_wipe_count     = 0ULL;
static uint64_t                  g_secret_read_count     = 0ULL;
static secret_arena_slot_t       g_secret_slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS];
static secret_arena_slot_t       g_vault_slots[MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS];
static uint64_t                  g_secret_retired_tokens[MBCRYPTO_SECRET_RETIRED_RING_CAP];
static uint32_t                  g_secret_retired_head   = 0U;
static uint64_t                  g_vault_retired_tokens[MBCRYPTO_SECRET_RETIRED_RING_CAP];
static uint32_t                  g_vault_retired_head    = 0U;
static uint8_t                   g_vault_scratch_in_use[MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS];
static mbcrypto_guarded_region_t g_secret_region         = { 0, 0, NULL, NULL, 0U, 0U, 0U, 0, MBCRYPTO_DETAIL_ARENA_INIT_FAILED };
static mbcrypto_guarded_region_t g_vault_region          = { 0, 0, NULL, NULL, 0U, 0U, 0U, 0, MBCRYPTO_DETAIL_ARENA_INIT_FAILED };

#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
static pthread_mutex_t  g_hook_mu                            = PTHREAD_MUTEX_INITIALIZER;
static mbcrypto_hook_fn g_hook_fn                            = NULL;
static void            *g_hook_ctx                           = NULL;
static mbcrypto_hook_fn g_test_midsign_hook_fn               = NULL;
static void            *g_test_midsign_hook_ctx              = NULL;
static _Atomic int      g_test_force_mlock_fail              = 0;
static _Atomic int      g_test_force_entropy_fail            = 0;
static _Atomic int      g_test_force_scratch_wipe_verify_fail = 0;
static _Atomic uint32_t g_test_force_wipe_verify_fail_mask   = 0U;
static _Atomic uint32_t g_test_skip_wipe_mask                = 0U;
static _Atomic int      g_test_force_atfork_fail             = 0;
static _Atomic int      g_test_force_atexit_fail             = 0;
static _Atomic size_t   g_test_override_page_size            = 0U;
static _Atomic int      g_test_override_rlim_active          = 0;
static _Atomic uint64_t g_test_override_rlim_memlock         = 0ULL;
static _Atomic int      g_test_force_sfj_unavailable         = 0;
static _Atomic uint64_t g_test_vault_scratch_acquire_count   = 0ULL;
static _Atomic uint64_t g_test_hmac_ws_acquire_count         = 0ULL;

static void mbcrypto_test_run_midsign_hook(void) {
    mbcrypto_hook_fn fn = NULL;
    void *ctx = NULL;
    pthread_mutex_lock(&g_hook_mu);
    fn  = g_test_midsign_hook_fn;
    ctx = g_test_midsign_hook_ctx;
    pthread_mutex_unlock(&g_hook_mu);
    if (fn != NULL) {
        fn(ctx);
    }
}
#endif

enum {
    MBCRYPTO_WIPE_CLASS_SCRATCH        = (1U << 0),
    MBCRYPTO_WIPE_CLASS_HMAC_KEY       = (1U << 1),
    MBCRYPTO_WIPE_CLASS_GENERAL_SECRET = (1U << 2),
    MBCRYPTO_WIPE_CLASS_VAULT_SECRET   = (1U << 3),
    MBCRYPTO_WIPE_CLASS_HMAC_WORKSPACE = (1U << 4)
};

/* Unified wipe + volatile all-zero readback verification across all 5 secret
 * storage classes (general, HMAC key, vault/nonce, sign scratch, HMAC workspace). */
static int mbcrypto_wipe_and_verify_mem(void *ptr, size_t len, uint32_t wipe_class) {
    int skip_zero = 0;
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if ((atomic_load_explicit(&g_test_skip_wipe_mask, memory_order_acquire) & wipe_class) != 0U) {
        skip_zero = 1;
    }
#endif
    if (!skip_zero) {
        mbcrypto_secure_zero(ptr, len);
    }
    int wiped_ok = mbcrypto_volatile_is_all_zero(ptr, len);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (wipe_class == MBCRYPTO_WIPE_CLASS_SCRATCH &&
        atomic_load_explicit(&g_test_force_scratch_wipe_verify_fail, memory_order_acquire) != 0) {
        wiped_ok = 0;
    }
    if ((atomic_load_explicit(&g_test_force_wipe_verify_fail_mask, memory_order_acquire) & wipe_class) != 0U) {
        wiped_ok = 0;
    }
#else
    (void)wipe_class;
#endif
    return wiped_ok;
}

static void mbcrypto_secret_slot_clear_rfc6979_binding(secret_arena_slot_t *slot) {
    slot->rfc6979_bound    = 0U;
    slot->rfc6979_consumed = 0U;
    slot->bound_curve_id   = 0U;
    slot->bound_retry_idx  = 0U;
    slot->bound_d_token    = 0ULL;
    slot->bound_d_gen      = 0ULL;
    mbcrypto_secure_zero(slot->bound_digest32, sizeof(slot->bound_digest32));
}

static inline uint64_t mbcrypto_advance_global_epoch(void) {
    return atomic_fetch_add_explicit(&g_global_gen_epoch, 1ULL, memory_order_acq_rel) + 1ULL;
}

uint64_t mbcrypto_global_gen_epoch(void) {
    return atomic_load_explicit(&g_global_gen_epoch, memory_order_acquire);
}

/* -------------------------------------------------------------------------- */
/* OS CSPRNG for 64-bit Unpredictable Capability Handle Tokens (Fail-Closed)  */
/* -------------------------------------------------------------------------- */

static int mbcrypto_csprng_bytes(uint8_t *buf, size_t len) {
    if (buf == NULL || len == 0U) {
        return 0;
    }
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_force_entropy_fail, memory_order_acquire) != 0) {
        return 0;
    }
#endif
#if defined(__linux__)
    size_t got = 0U;
    int fallback_urandom = 0;
    while (got < len) {
        ssize_t n = getrandom(buf + got, len - got, 0U);
        if (n > 0) {
            got += (size_t)n;
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else if (n < 0 && errno == ENOSYS) {
            fallback_urandom = 1;
            break;
        } else {
            mbcrypto_secure_zero(buf, len);
            return 0;
        }
    }
    if (!fallback_urandom) {
        return 1;
    }
#elif defined(__APPLE__) || defined(__FreeBSD__) || defined(__OpenBSD__) || defined(__NetBSD__)
    arc4random_buf(buf, len);
    return 1;
#endif
#if defined(__unix__) || defined(__APPLE__)
    int fd = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        mbcrypto_secure_zero(buf, len);
        return 0;
    }
    size_t off = 0U;
    while (off < len) {
        ssize_t n = read(fd, buf + off, len - off);
        if (n > 0) {
            off += (size_t)n;
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else {
            (void)close(fd);
            mbcrypto_secure_zero(buf, len);
            return 0;
        }
    }
    (void)close(fd);
    return 1;
#else
    mbcrypto_secure_zero(buf, len);
    return 0;
#endif
}

static int mbcrypto_csprng_u64_nonzero(uint64_t *out) {
    if (out == NULL) {
        return 0;
    }
    for (uint32_t tries = 0U; tries < 8U; ++tries) {
        uint8_t raw[8];
        if (!mbcrypto_csprng_bytes(raw, sizeof(raw))) {
            return 0;
        }
        uint64_t v = ((uint64_t)raw[0] << 56) | ((uint64_t)raw[1] << 48) |
                     ((uint64_t)raw[2] << 40) | ((uint64_t)raw[3] << 32) |
                     ((uint64_t)raw[4] << 24) | ((uint64_t)raw[5] << 16) |
                     ((uint64_t)raw[6] << 8)  | ((uint64_t)raw[7]);
        mbcrypto_secure_zero(raw, sizeof(raw));
        if (v != 0ULL) {
            *out = v;
            return 1;
        }
    }
    return 0;
}

static void mbcrypto_record_retired_token(
    uint64_t *ring, uint32_t cap, uint32_t *head, uint64_t token)
{
    if (token == 0ULL) {
        return;
    }
    ring[*head % cap] = token;
    *head = (*head + 1U) % cap;
}

static int mbcrypto_ring_contains_token(
    const uint64_t *ring, uint32_t cap, uint64_t token)
{
    if (token == 0ULL) {
        return 0;
    }
    uint64_t found = 0ULL;
    for (uint32_t i = 0U; i < cap; ++i) {
        uint64_t diff = ring[i] ^ token;
        uint64_t is_eq = 1ULL - ((diff | (0ULL - diff)) >> 63);
        found |= is_eq;
    }
    return found != 0ULL ? 1 : 0;
}

static int mbcrypto_key_token_in_use_locked(uint64_t token) {
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        if (g_slots[i].token == token || g_slots[i].last_token == token) {
            return 1;
        }
    }
    return mbcrypto_ring_contains_token(
        g_key_retired_tokens, MBCRYPTO_KEY_RETIRED_RING_CAP, token);
}

static int mbcrypto_key_gen_token_locked(uint64_t *out_token) {
    for (uint32_t tries = 0U; tries < 16U; ++tries) {
        uint64_t tok = 0ULL;
        if (!mbcrypto_csprng_u64_nonzero(&tok)) {
            return 0;
        }
        if (!mbcrypto_key_token_in_use_locked(tok)) {
            *out_token = tok;
            return 1;
        }
    }
    return 0;
}

static int mbcrypto_region_is_forked(const mbcrypto_guarded_region_t *reg) {
#if defined(__unix__) || defined(__APPLE__)
    pid_t cur = getpid();
    pid_t reg_owner = atomic_load_explicit(&reg->owner_pid, memory_order_acquire);
    if (reg_owner != (pid_t)0 && cur != reg_owner) {
        return 1;
    }
    pid_t global_owner = atomic_load_explicit(&g_owner_pid, memory_order_acquire);
    if (global_owner != (pid_t)0 && cur != global_owner) {
        return 1;
    }
    return 0;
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
    pid_t reg_owner = atomic_load_explicit(&reg->owner_pid, memory_order_acquire);
    if (reg->state != 0 || reg_owner != (pid_t)0) {
        reg->state        = -1;
        reg->mmap_base    = NULL;
        reg->data_base    = NULL;
        reg->data_bytes   = 0U;
        reg->total_bytes  = 0U;
        reg->policy_flags = 0U;
        reg->mlocked      = 0;
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_FORKED_CHILD, memory_order_release);
    }
}

static void mbcrypto_region_teardown_locked(mbcrypto_guarded_region_t *reg) {
    if (mbcrypto_region_is_forked(reg)) {
        mbcrypto_region_drop_in_child(reg);
        return;
    }
    if (reg->state == 1 && reg->mmap_base != NULL) {
        if (reg->data_base != NULL && reg->data_bytes > 0U) {
            mbcrypto_secure_zero(reg->data_base, reg->data_bytes);
            (void)mbcrypto_volatile_is_all_zero(reg->data_base, reg->data_bytes);
        }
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
    atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_ARENA_INIT_FAILED, memory_order_release);
    atomic_store_explicit(&reg->owner_pid, (pid_t)0, memory_order_release);
    reg->state        = 0;
}

static void mbcrypto_secret_retire_slots_on_teardown_locked(
    secret_arena_slot_t *slots, uint64_t *retired_ring, uint32_t *retired_head)
{
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        secret_arena_slot_t *slot = &slots[i];
        if (slot->token != 0ULL) {
            slot->last_token = slot->token;
            mbcrypto_record_retired_token(
                retired_ring, MBCRYPTO_SECRET_RETIRED_RING_CAP, retired_head, slot->token);
            slot->token = 0ULL;
        }
        slot->curve_id = 0U;
        slot->len      = 0U;
        slot->mlocked  = 0;
        mbcrypto_secret_slot_clear_rfc6979_binding(slot);
        if (slot->state != SLOT_EXHAUSTED && slot->state != SLOT_QUARANTINED) {
            if (slot->generation == UINT32_MAX) {
                slot->state = SLOT_EXHAUSTED;
            } else {
                slot->generation = (slot->generation == 0U) ? 2U : (slot->generation + 1U);
                slot->state      = SLOT_FREE;
            }
        }
    }
}

static void mbcrypto_key_retire_slots_on_teardown_locked(void) {
    if (!g_slots_meta_init) {
        return;
    }
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        key_slot_t *slot = &g_slots[i];
        pthread_mutex_lock(&slot->mu);
        if (slot->token != 0ULL) {
            slot->last_token = slot->token;
            mbcrypto_record_retired_token(
                g_key_retired_tokens, MBCRYPTO_KEY_RETIRED_RING_CAP,
                &g_key_retired_head, slot->token);
            slot->token = 0ULL;
        }
        slot->active_ops = 0U;
        if (slot->state != SLOT_EXHAUSTED && slot->state != SLOT_QUARANTINED) {
            if (slot->generation == UINT32_MAX) {
                slot->state = SLOT_EXHAUSTED;
            } else {
                slot->generation = (slot->generation == 0U) ? 2U : (slot->generation + 1U);
                slot->state      = SLOT_FREE;
            }
        }
        pthread_mutex_unlock(&slot->mu);
    }
}

static inline int mbcrypto_cancel_disable(void) {
#ifdef PTHREAD_CANCEL_DISABLE
    int old_state = PTHREAD_CANCEL_ENABLE;
    (void)pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &old_state);
    return old_state;
#else
    return 0;
#endif
}

static inline void mbcrypto_cancel_restore(int old_state) {
#ifdef PTHREAD_CANCEL_DISABLE
    (void)pthread_setcancelstate(old_state, NULL);
#else
    (void)old_state;
#endif
}

/* SFC-026: Mask maskable signals outside the synchronous fault set
 * (SIGSEGV/BUS/FPE/ILL/TRAP/SYS/ABRT) across secret signing/derivation regions
 * using raw Linux SYS_rt_sigprocmask on a scalar 64-bit mask (zero stack
 * sigset_t array, zero sigfillset@plt, zero __stack_chk_fail@plt), and enforce
 * fail-closed host signal posture (rejecting non-default dispositions on those
 * 7 catchable excluded signals outside ASan). */
#if defined(__clang__)
#if __has_attribute(no_stack_protector)
#define MBCRYPTO_NO_SSP __attribute__((no_stack_protector))
#else
#define MBCRYPTO_NO_SSP
#endif
#elif defined(__GNUC__) && (__GNUC__ >= 11)
#define MBCRYPTO_NO_SSP __attribute__((no_stack_protector))
#else
#define MBCRYPTO_NO_SSP
#endif

#if defined(__SANITIZE_ADDRESS__)
#define MBCRYPTO_ASAN_ACTIVE 1
#elif defined(__has_feature)
#if __has_feature(address_sanitizer)
#define MBCRYPTO_ASAN_ACTIVE 1
#endif
#endif

#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__linux__)
typedef struct {
    uint64_t mask;
    int ok;
} mbcrypto_sigmask_state_t;

#ifndef MBCRYPTO_ASAN_ACTIVE
struct mbcrypto_kernel_sigaction {
    void (*ksa_handler)(int);
    unsigned long ksa_flags;
    void (*ksa_restorer)(void);
    uint64_t ksa_mask;
};
#endif

static const uint64_t MBCRYPTO_LINUX_EXCLUDED_SIG_BITS =
    (1ULL << ((unsigned)SIGSEGV - 1U)) |
    (1ULL << ((unsigned)SIGBUS  - 1U)) |
    (1ULL << ((unsigned)SIGFPE  - 1U)) |
    (1ULL << ((unsigned)SIGILL  - 1U)) |
    (1ULL << ((unsigned)SIGTRAP - 1U)) |
    (1ULL << ((unsigned)SIGSYS  - 1U)) |
    (1ULL << ((unsigned)SIGABRT - 1U)) |
    (1ULL << ((unsigned)SIGKILL - 1U)) |
    (1ULL << ((unsigned)SIGSTOP - 1U));

#ifndef MBCRYPTO_ASAN_ACTIVE
__attribute__((noinline)) MBCRYPTO_NO_SSP
static int mbcrypto_host_signal_posture_ok(void) {
    static const int excluded_catchable[7] = {
        SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGTRAP, SIGSYS, SIGABRT
    };
    for (size_t i = 0U; i < 7U; ++i) {
        struct mbcrypto_kernel_sigaction old_ksa;
        old_ksa.ksa_handler = SIG_IGN;
        old_ksa.ksa_flags = 0UL;
        old_ksa.ksa_restorer = NULL;
        old_ksa.ksa_mask = 0ULL;
        long rc = syscall(SYS_rt_sigaction, excluded_catchable[i],
                          (const void *)NULL, &old_ksa, (size_t)8U);
        if (rc != 0L) {
            return 0;
        }
        if (old_ksa.ksa_handler != SIG_DFL ||
            (old_ksa.ksa_flags & (unsigned long)SA_SIGINFO) != 0UL) {
            return 0;
        }
    }
    return 1;
}
#endif

__attribute__((noinline)) MBCRYPTO_NO_SSP
static mbcrypto_sigmask_state_t mbcrypto_sigmask_enter(void) {
    mbcrypto_sigmask_state_t st;
    st.mask = 0ULL;
    st.ok = 0;
#ifndef MBCRYPTO_ASAN_ACTIVE
    if (!mbcrypto_host_signal_posture_ok()) {
        return st;
    }
#endif
    static const uint64_t block_mask = ~MBCRYPTO_LINUX_EXCLUDED_SIG_BITS;
    uint64_t old_mask = 0ULL;
    long rc = syscall(SYS_rt_sigprocmask, SIG_BLOCK,
                      &block_mask, &old_mask, (size_t)8U);
    if (rc != 0L) {
        return st;
    }
    st.mask = old_mask;
    st.ok = 1;
    return st;
}

__attribute__((noinline)) MBCRYPTO_NO_SSP
static void mbcrypto_sigmask_leave(mbcrypto_sigmask_state_t state) {
    if (!state.ok) {
        return;
    }
    uint64_t restore_mask = state.mask;
    if (syscall(SYS_rt_sigprocmask, SIG_SETMASK,
                &restore_mask, (void *)NULL, (size_t)8U) != 0L) {
        abort();
    }
}
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__unix__) || defined(__APPLE__))
typedef struct {
    sigset_t mask;
    int ok;
} mbcrypto_sigmask_state_t;

#ifndef MBCRYPTO_ASAN_ACTIVE
static int mbcrypto_host_signal_posture_ok(void) {
    static const int excluded_catchable[7] = {
        SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGTRAP, SIGSYS, SIGABRT
    };
    for (size_t i = 0U; i < 7U; ++i) {
        struct sigaction old_sa;
        memset(&old_sa, 0, sizeof(old_sa));
        if (sigaction(excluded_catchable[i], NULL, &old_sa) != 0) {
            return 0;
        }
        if ((old_sa.sa_flags & SA_SIGINFO) != 0 || old_sa.sa_handler != SIG_DFL) {
            return 0;
        }
    }
    return 1;
}
#endif

static mbcrypto_sigmask_state_t mbcrypto_sigmask_enter(void) {
    mbcrypto_sigmask_state_t st;
    memset(&st, 0, sizeof(st));
#ifndef MBCRYPTO_ASAN_ACTIVE
    if (!mbcrypto_host_signal_posture_ok()) {
        return st;
    }
#endif
    sigset_t block_set;
    if (sigfillset(&block_set) != 0) {
        return st;
    }
    (void)sigdelset(&block_set, SIGSEGV);
    (void)sigdelset(&block_set, SIGBUS);
    (void)sigdelset(&block_set, SIGFPE);
    (void)sigdelset(&block_set, SIGILL);
    (void)sigdelset(&block_set, SIGTRAP);
    (void)sigdelset(&block_set, SIGSYS);
    (void)sigdelset(&block_set, SIGABRT);
    (void)sigdelset(&block_set, SIGKILL);
    (void)sigdelset(&block_set, SIGSTOP);
    if (pthread_sigmask(SIG_BLOCK, &block_set, &st.mask) != 0) {
        return st;
    }
    st.ok = 1;
    return st;
}

static void mbcrypto_sigmask_leave(mbcrypto_sigmask_state_t state) {
    if (!state.ok) {
        return;
    }
    if (pthread_sigmask(SIG_SETMASK, &state.mask, NULL) != 0) {
        abort();
    }
}
#else
typedef struct {
    int ok;
} mbcrypto_sigmask_state_t;

static mbcrypto_sigmask_state_t mbcrypto_sigmask_enter(void) {
    mbcrypto_sigmask_state_t st;
    st.ok = 1;
    return st;
}

static void mbcrypto_sigmask_leave(mbcrypto_sigmask_state_t state) {
    (void)state;
}
#endif

__attribute__((noinline)) MBCRYPTO_NO_SSP
static int mbcrypto_sigmask_leave_checked(mbcrypto_sigmask_state_t state) {
    mbcrypto_sigmask_leave(state);
#if !defined(__CPROVER__) && !defined(CPROVER) && !defined(MBCRYPTO_ASAN_ACTIVE) && \
    (defined(__linux__) || defined(__unix__) || defined(__APPLE__))
    return mbcrypto_host_signal_posture_ok();
#else
    return 1;
#endif
}

static void mbcrypto_arenas_atexit_cleanup(void) {
    /*
     * Fork-safe, cancellation-safe, and in-flight-safe process exit teardown:
     * 1. In a forked child, NEVER touch or unmap parent MADV_DONTFORK ranges.
     * 2. In the owning process, set shutting_down (rejecting all new calls),
     *    wait for all in-flight operations to drain, wipe AND volatile-verify
     *    the full workspace tail (A1-13) quarantining any slot that fails
     *    verification, unmap arenas, wake any waiters, and advance epoch.
     */
    int old_cancel = mbcrypto_cancel_disable();
    if (!mbcrypto_region_is_forked(&g_secret_region) &&
        !mbcrypto_region_is_forked(&g_vault_region)) {
        pthread_mutex_lock(&g_secret_mu);
        g_secret_shutting_down = 1;
        while (g_secret_in_flight > 0U) {
            pthread_cond_wait(&g_secret_drain_cv, &g_secret_mu);
        }
        /* A1-13: Wipe & volatile-verify every vault sign-scratch workspace slot
         * BEFORE unmapping g_vault_region; preserve quarantine on failure. */
        if (g_vault_region.state == 1 && g_vault_region.data_base != NULL) {
            size_t scratch_base =
                (size_t)MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN;
            for (uint32_t i = 0U; i < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS; ++i) {
                uint8_t *sp = g_vault_region.data_base + scratch_base +
                    ((size_t)i * (size_t)MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES);
                int ok = mbcrypto_wipe_and_verify_mem(
                    sp, MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES, MBCRYPTO_WIPE_CLASS_SCRATCH);
                if (!ok) {
                    g_vault_scratch_in_use[i] = MBCRYPTO_SCRATCH_QUARANTINED;
                } else if (g_vault_scratch_in_use[i] != MBCRYPTO_SCRATCH_QUARANTINED) {
                    g_vault_scratch_in_use[i] = MBCRYPTO_SCRATCH_FREE;
                }
            }
        }
        mbcrypto_region_teardown_locked(&g_secret_region);
        mbcrypto_region_teardown_locked(&g_vault_region);
        (void)mbcrypto_advance_global_epoch();
        if (g_secret_meta_init) {
            mbcrypto_secret_retire_slots_on_teardown_locked(
                g_secret_slots, g_secret_retired_tokens, &g_secret_retired_head);
            mbcrypto_secret_retire_slots_on_teardown_locked(
                g_vault_slots, g_vault_retired_tokens, &g_vault_retired_head);
        }
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS; ++i) {
            if (g_vault_scratch_in_use[i] != MBCRYPTO_SCRATCH_QUARANTINED) {
                g_vault_scratch_in_use[i] = MBCRYPTO_SCRATCH_FREE;
            }
        }
        g_secret_next_slot = 0U;
        g_vault_next_slot  = 0U;
        pthread_mutex_unlock(&g_secret_mu);
    } else {
        pthread_mutex_lock(&g_secret_mu);
        mbcrypto_region_drop_in_child(&g_secret_region);
        mbcrypto_region_drop_in_child(&g_vault_region);
        pthread_mutex_unlock(&g_secret_mu);
    }

    if (!mbcrypto_region_is_forked(&g_key_region)) {
        pthread_mutex_lock(&g_table_mu);
        g_key_shutting_down = 1;
        pthread_cond_broadcast(&g_hmac_ws_cv);
        while (g_key_in_flight > 0U) {
            pthread_cond_wait(&g_key_drain_cv, &g_table_mu);
        }
        /* A1-13: Wipe & volatile-verify the full HMAC workspace tail BEFORE unmapping
         * g_key_region; quarantine any slot failing readback verification instead of
         * blindly flipping states to FREE. */
        if (g_key_region.state == 1 && g_key_region.data_base != NULL) {
            size_t ws_base = (size_t)MBCRYPTO_MAX_SLOTS * 64U;
            for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
                uint8_t *wp = g_key_region.data_base + ws_base +
                    ((size_t)i * (size_t)MBCRYPTO_HMAC_WORKSPACE_SLOT_BYTES);
                int ok = mbcrypto_wipe_and_verify_mem(
                    wp, MBCRYPTO_HMAC_WORKSPACE_SLOT_BYTES, MBCRYPTO_WIPE_CLASS_HMAC_WORKSPACE);
                if (!ok) {
                    g_hmac_ws_state[i] = MBCRYPTO_SCRATCH_QUARANTINED;
                } else if (g_hmac_ws_state[i] != MBCRYPTO_SCRATCH_QUARANTINED) {
                    g_hmac_ws_state[i] = MBCRYPTO_SCRATCH_FREE;
                }
            }
        }
        mbcrypto_region_teardown_locked(&g_key_region);
        (void)mbcrypto_advance_global_epoch();
        mbcrypto_key_retire_slots_on_teardown_locked();
        for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
            if (g_hmac_ws_state[i] != MBCRYPTO_SCRATCH_QUARANTINED) {
                g_hmac_ws_state[i] = MBCRYPTO_SCRATCH_FREE;
            }
        }
        g_next_slot = 0U;
        pthread_cond_broadcast(&g_hmac_ws_cv);
        pthread_mutex_unlock(&g_table_mu);
    } else {
        pthread_mutex_lock(&g_table_mu);
        mbcrypto_region_drop_in_child(&g_key_region);
        pthread_cond_broadcast(&g_hmac_ws_cv);
        pthread_mutex_unlock(&g_table_mu);
    }
    mbcrypto_cancel_restore(old_cancel);
}

#if defined(__unix__) || defined(__APPLE__)
static void mbcrypto_atfork_child(void) {
    /*
     * Runs strictly in the single-threaded forked child after fork():
     * 1. Reset mutexes/condvars so parent thread locks never deadlock the child.
     * 2. Invalidate any parent-initialized guarded regions WITHOUT dereferencing
     *    or munmapping their MADV_DONTFORK address ranges (D1-F4 / CR-09).
     */
    pthread_mutex_init(&g_lifecycle_mu, NULL);
    pthread_mutex_init(&g_secret_mu, NULL);
    pthread_cond_init(&g_secret_drain_cv, NULL);
    pthread_mutex_init(&g_table_mu, NULL);
    pthread_cond_init(&g_key_drain_cv, NULL);
    pthread_cond_init(&g_hmac_ws_cv, NULL);
    pthread_mutex_init(&g_scope_mu, NULL);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    pthread_mutex_init(&g_hook_mu, NULL);
#endif
    g_key_in_flight        = 0U;
    g_key_shutting_down    = 0;
    g_secret_in_flight     = 0U;
    g_secret_shutting_down = 0;
    if (g_slots_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            pthread_mutex_init(&g_slots[i].mu, NULL);
            pthread_cond_init(&g_slots[i].cv, NULL);
            g_slots[i].token      = 0ULL;
            g_slots[i].state      = SLOT_FREE;
            g_slots[i].active_ops = 0U;
        }
    }
    mbcrypto_region_drop_in_child(&g_secret_region);
    mbcrypto_region_drop_in_child(&g_vault_region);
    mbcrypto_region_drop_in_child(&g_key_region);
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        g_secret_slots[i].token    = 0ULL;
        g_secret_slots[i].state    = SLOT_FREE;
        g_secret_slots[i].curve_id = 0U;
        g_secret_slots[i].len      = 0U;
        g_secret_slots[i].mlocked  = 0;
        g_vault_slots[i].token     = 0ULL;
        g_vault_slots[i].state     = SLOT_FREE;
        g_vault_slots[i].curve_id  = 0U;
        g_vault_slots[i].len       = 0U;
        g_vault_slots[i].mlocked   = 0;
    }
    memset(g_vault_scratch_in_use, 0, sizeof(g_vault_scratch_in_use));
    memset(g_hmac_ws_state, 0, sizeof(g_hmac_ws_state));
    g_secret_next_slot = 0U;
    g_vault_next_slot  = 0U;
    g_next_slot        = 0U;
}
#endif

typedef struct {
    size_t page_size;
    size_t key_data_bytes;
    size_t secret_data_bytes;
    size_t vault_data_bytes;
    size_t total_lock_bytes;
    size_t region_data_bytes;
    size_t region_total_bytes;
} mbcrypto_arena_geometry_t;

static int mbcrypto_is_supported_page_size(size_t page_size) {
    return (page_size == 4096U || page_size == 16384U || page_size == 65536U) ? 1 : 0;
}

static int mbcrypto_round_up_page(size_t raw_bytes, size_t page_size, size_t *out_rounded) {
    if (out_rounded == NULL || !mbcrypto_is_supported_page_size(page_size) || raw_bytes == 0U) {
        return 0;
    }
    if (raw_bytes > SIZE_MAX - (page_size - 1U)) {
        return 0;
    }
    size_t rounded = (raw_bytes + page_size - 1U) & ~(page_size - 1U);
    if (rounded < raw_bytes || (rounded & (page_size - 1U)) != 0U) {
        return 0;
    }
    *out_rounded = rounded;
    return 1;
}

static int mbcrypto_is_declared_region_raw_bytes(size_t raw_bytes) {
    return (raw_bytes == MBCRYPTO_KEY_REGION_RAW_BYTES ||
            raw_bytes == MBCRYPTO_SECRET_REGION_RAW_BYTES ||
            raw_bytes == MBCRYPTO_VAULT_REGION_RAW_BYTES) ? 1 : 0;
}

static int mbcrypto_compute_arena_geometry(
    size_t page_size, size_t raw_bytes, mbcrypto_arena_geometry_t *out)
{
    /* A1-16: Reject raw_bytes == 0 and any undeclared region size fail-closed. */
    if (out == NULL || !mbcrypto_is_supported_page_size(page_size) ||
        raw_bytes == 0U || !mbcrypto_is_declared_region_raw_bytes(raw_bytes)) {
        return 0;
    }
    size_t key_db = 0U, sec_db = 0U, vault_db = 0U, reg_db = 0U;
    if (!mbcrypto_round_up_page(MBCRYPTO_KEY_REGION_RAW_BYTES, page_size, &key_db) ||
        !mbcrypto_round_up_page(MBCRYPTO_SECRET_REGION_RAW_BYTES, page_size, &sec_db) ||
        !mbcrypto_round_up_page(MBCRYPTO_VAULT_REGION_RAW_BYTES, page_size, &vault_db) ||
        !mbcrypto_round_up_page(raw_bytes, page_size, &reg_db)) {
        return 0;
    }
    if (key_db > SIZE_MAX - sec_db || (key_db + sec_db) > SIZE_MAX - vault_db) {
        return 0;
    }
    if (reg_db > SIZE_MAX - (2U * page_size)) {
        return 0;
    }
    out->page_size          = page_size;
    out->key_data_bytes     = key_db;
    out->secret_data_bytes  = sec_db;
    out->vault_data_bytes   = vault_db;
    out->total_lock_bytes   = key_db + sec_db + vault_db;
    out->region_data_bytes  = reg_db;
    out->region_total_bytes = reg_db + (2U * page_size);
    return 1;
}

static inline mbcrypto_status_t make_status(uint32_t code, uint32_t detail);

mbcrypto_status_t mbcrypto_validate_arena_geometry(
    size_t page_size,
    uint64_t rlim_memlock_cur,
    size_t *out_required_lock_bytes)
{
    if (out_required_lock_bytes != NULL) {
        *out_required_lock_bytes = 0U;
    }
    mbcrypto_arena_geometry_t geom;
    if (!mbcrypto_compute_arena_geometry(page_size, MBCRYPTO_VAULT_REGION_RAW_BYTES, &geom)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
    }
    if (out_required_lock_bytes != NULL) {
        *out_required_lock_bytes = geom.total_lock_bytes;
    }
    if (rlim_memlock_cur < (uint64_t)geom.total_lock_bytes) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_MLOCK_REQUIRED);
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

/* Production fail-closed lifecycle registration (A1-19):
 * Once pthread_atfork or atexit registration fails, g_lifecycle_registered
 * stays permanently -1 for the lifetime of the process so no guarded arena
 * can ever open without fork/exit protection. Only test builds expose
 * mbcrypto_test_reset_lifecycle_for_test() to isolate negative-control tests. */
static int mbcrypto_ensure_lifecycle_registered(void) {
    int cur = atomic_load_explicit(&g_lifecycle_registered, memory_order_acquire);
    if (cur == 1) {
        return 1;
    }
    pthread_mutex_lock(&g_lifecycle_mu);
    cur = atomic_load_explicit(&g_lifecycle_registered, memory_order_acquire);
    if (cur != 0) {
        pthread_mutex_unlock(&g_lifecycle_mu);
        return (cur == 1) ? 1 : 0;
    }
    int atfork_rc = 0;
    int atexit_rc = 0;
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_force_atfork_fail, memory_order_acquire) != 0) {
        atfork_rc = ENOMEM;
    } else
#endif
    if (!g_atfork_installed) {
#if defined(__unix__) || defined(__APPLE__)
        atfork_rc = pthread_atfork(NULL, NULL, mbcrypto_atfork_child);
#endif
        if (atfork_rc == 0) {
            g_atfork_installed = 1;
        }
    }
    if (atfork_rc != 0) {
        atomic_store_explicit(&g_lifecycle_registered, -1, memory_order_release);
        pthread_mutex_unlock(&g_lifecycle_mu);
        return 0;
    }
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_force_atexit_fail, memory_order_acquire) != 0) {
        atexit_rc = -1;
    } else
#endif
    if (!g_atexit_installed) {
        atexit_rc = atexit(mbcrypto_arenas_atexit_cleanup);
        if (atexit_rc == 0) {
            g_atexit_installed = 1;
        }
    }
    if (atexit_rc != 0) {
        atomic_store_explicit(&g_lifecycle_registered, -1, memory_order_release);
        pthread_mutex_unlock(&g_lifecycle_mu);
        return 0;
    }
    atomic_store_explicit(&g_lifecycle_registered, 1, memory_order_release);
    pthread_mutex_unlock(&g_lifecycle_mu);
    return 1;
}

/* A1-10: Per-region atomic init failure detail (no cross-region global clobbering,
 * defaults to MBCRYPTO_DETAIL_ARENA_INIT_FAILED until state == 1). */
static uint32_t mbcrypto_arena_init_failure_detail(const mbcrypto_guarded_region_t *reg) {
    if (reg == NULL) {
        return MBCRYPTO_DETAIL_ARENA_INIT_FAILED;
    }
    if (mbcrypto_region_is_forked(reg)) {
        return MBCRYPTO_DETAIL_FORKED_CHILD;
    }
    uint32_t detail = atomic_load_explicit(&reg->last_detail, memory_order_acquire);
    return (detail != MBCRYPTO_DETAIL_NONE)
        ? detail
        : MBCRYPTO_DETAIL_ARENA_INIT_FAILED;
}

#if defined(__linux__) && !defined(__CPROVER__) && !defined(CPROVER)
/* A1-18: Check Linux CapEff bit 14 (CAP_IPC_LOCK) so privileged processes with
 * CAP_IPC_LOCK are not falsely rejected by the RLIMIT_MEMLOCK precheck; actual
 * mlock() remains the final binding authority. */
static int mbcrypto_has_cap_ipc_lock(void) {
    int fd = open("/proc/self/status", O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        return 0;
    }
    char buf[2048];
    size_t total = 0U;
    while (total + 1U < sizeof(buf)) {
        ssize_t n = read(fd, buf + total, sizeof(buf) - 1U - total);
        if (n > 0) {
            total += (size_t)n;
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else {
            break;
        }
    }
    (void)close(fd);
    buf[total] = '\0';

    const char *p = buf;
    while (*p != '\0') {
        if (strncmp(p, "CapEff:", 7U) == 0) {
            p += 7U;
            while (*p == ' ' || *p == '\t') {
                ++p;
            }
            uint64_t cap_eff = 0ULL;
            int any = 0;
            while ((*p >= '0' && *p <= '9') ||
                   (*p >= 'a' && *p <= 'f') ||
                   (*p >= 'A' && *p <= 'F')) {
                uint64_t nib = 0ULL;
                if (*p >= '0' && *p <= '9') nib = (uint64_t)(*p - '0');
                else if (*p >= 'a' && *p <= 'f') nib = (uint64_t)(*p - 'a' + 10);
                else nib = (uint64_t)(*p - 'A' + 10);
                cap_eff = (cap_eff << 4) | nib;
                any = 1;
                ++p;
            }
            if (any && ((cap_eff & (1ULL << 14)) != 0ULL)) {
                return 1;
            }
            return 0;
        }
        while (*p != '\0' && *p != '\n') {
            ++p;
        }
        if (*p == '\n') {
            ++p;
        }
    }
    return 0;
}
#else
static int mbcrypto_has_cap_ipc_lock(void) {
    return 0;
}
#endif

/* A1-17 / A1-18: Compiled identically under CBMC (where getrlimit is modeled
 * nondeterministically in harness_mbcrypto_arena.c). When CAP_IPC_LOCK is
 * absent, enforces the complete 3-arena RLIMIT_MEMLOCK envelope; mlock()
 * itself remains the final binding authority on admission. */
static int mbcrypto_check_rlimit_memlock_budget(size_t required_lock_bytes) {
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_override_rlim_active, memory_order_acquire) != 0) {
        uint64_t lim = atomic_load_explicit(&g_test_override_rlim_memlock, memory_order_acquire);
        return (lim >= (uint64_t)required_lock_bytes) ? 1 : 0;
    }
#endif
#if defined(__unix__) || defined(__APPLE__)
    struct rlimit rl;
    if (getrlimit(RLIMIT_MEMLOCK, &rl) != 0) {
        return 0;
    }
    const rlim_t rlim_inf = (rlim_t)(~(rlim_t)0U);
    if (rl.rlim_cur == rlim_inf ||
        (uint64_t)rl.rlim_cur >= (uint64_t)required_lock_bytes) {
        return 1;
    }
    if (mbcrypto_has_cap_ipc_lock()) {
        return 1;
    }
    return 0;
#else
    (void)required_lock_bytes;
    return 0;
#endif
}

static int mbcrypto_region_try_mlock_locked(mbcrypto_guarded_region_t *reg) {
#if defined(__unix__) || defined(__APPLE__)
    if (mbcrypto_region_is_forked(reg) || reg->state != 1 || reg->data_base == NULL) {
        return 0;
    }
    if (reg->mlocked) {
        return 1;
    }
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_force_mlock_fail, memory_order_acquire) != 0) {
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
    if (reg == NULL) {
        return 0;
    }
    if (mbcrypto_region_is_forked(reg)) {
        mbcrypto_region_drop_in_child(reg);
        return 0;
    }
    if (reg->state == 1) {
        return mbcrypto_region_is_admitted_locked(reg);
    }
    if (reg->state < 0) {
        return 0;
    }
    /* A1-16: Reject raw_bytes == 0 or undeclared region sizes fail-closed. */
    if (raw_bytes == 0U || !mbcrypto_is_declared_region_raw_bytes(raw_bytes)) {
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_ARENA_INIT_FAILED, memory_order_release);
        reg->state = -1;
        return 0;
    }
#if defined(__unix__) || defined(__APPLE__)
    /* V032-H-019: Require verified pthread_atfork + atexit registration before opening arenas. */
    if (!mbcrypto_ensure_lifecycle_registered()) {
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_LIFECYCLE_HOOK_FAILED, memory_order_release);
        reg->state = -1;
        return 0;
    }

    /* V032-H-019: Require supported 4K/16K/64K host page geometry (fail closed otherwise). */
    size_t page_size = 0U;
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    size_t override_ps = atomic_load_explicit(&g_test_override_page_size, memory_order_acquire);
    if (override_ps != 0U) {
        page_size = override_ps;
    } else
#endif
    {
        long ps = sysconf(_SC_PAGESIZE);
        if (ps <= 0) {
            atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_ARENA_INIT_FAILED, memory_order_release);
            reg->state = -1;
            return 0;
        }
        page_size = (size_t)ps;
    }
    mbcrypto_arena_geometry_t geom;
    if (!mbcrypto_compute_arena_geometry(page_size, raw_bytes, &geom)) {
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_ARENA_INIT_FAILED, memory_order_release);
        reg->state = -1;
        return 0;
    }

    /* V032-H-019 / A1-17 / A1-18: Validate host RLIMIT_MEMLOCK against complete locked geometry. */
    if (!mbcrypto_check_rlimit_memlock_budget(geom.total_lock_bytes)) {
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_MLOCK_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }

    size_t data_bytes = geom.region_data_bytes;
    size_t total_bytes = geom.region_total_bytes;

    void *mapped = mmap(NULL, total_bytes, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (mapped == MAP_FAILED) {
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_ARENA_INIT_FAILED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    uint8_t *base = (uint8_t *)mapped;
    uint8_t *data = base + page_size;

    if ((((uintptr_t)data & (page_size - 1U)) != 0U) ||
        mprotect(data, data_bytes, PROT_READ | PROT_WRITE) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_ARENA_INIT_FAILED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    uint32_t flags = MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED | MBCRYPTO_ARENA_FLAG_GUARD_PAGES;

#ifdef __linux__
    /* SOL-03 / R1-03: fail closed on Linux if MADV_DONTFORK or MADV_DONTDUMP cannot be applied. */
    if (madvise(data, data_bytes, MADV_DONTFORK) != 0 ||
        madvise(data, data_bytes, MADV_DONTDUMP) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_ARENA_INIT_FAILED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK | MBCRYPTO_ARENA_FLAG_DONTDUMP;
#else
    /* R1-03: Non-Linux builds MUST apply BOTH an equivalent no-inherit flag
     * (MADV_DONTFORK or minherit(INHERIT_ZERO/INHERIT_NONE)) AND an equivalent
     * no-dump flag (MADV_DONTDUMP or MADV_NOCORE); otherwise fail closed with
     * MBCRYPTO_DETAIL_POLICY_REQUIRED (never weaken guarded admission off Linux). */
#if defined(MADV_DONTFORK)
    if (madvise(data, data_bytes, MADV_DONTFORK) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK;
#elif defined(INHERIT_ZERO)
    if (minherit(data, data_bytes, INHERIT_ZERO) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK;
#elif defined(MAP_INHERIT_ZERO)
    if (minherit(data, data_bytes, MAP_INHERIT_ZERO) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK;
#elif defined(INHERIT_NONE)
    if (minherit(data, data_bytes, INHERIT_NONE) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK;
#elif defined(MAP_INHERIT_NONE)
    if (minherit(data, data_bytes, MAP_INHERIT_NONE) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTFORK;
#endif
#if defined(MADV_DONTDUMP)
    if (madvise(data, data_bytes, MADV_DONTDUMP) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTDUMP;
#elif defined(MADV_NOCORE)
    if (madvise(data, data_bytes, MADV_NOCORE) != 0) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
    flags |= MBCRYPTO_ARENA_FLAG_DONTDUMP;
#endif
    if ((flags & (MBCRYPTO_ARENA_FLAG_DONTFORK | MBCRYPTO_ARENA_FLAG_DONTDUMP)) !=
        (MBCRYPTO_ARENA_FLAG_DONTFORK | MBCRYPTO_ARENA_FLAG_DONTDUMP)) {
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
        reg->state = -1;
        return 0;
    }
#endif

    /* R1-03 / A1-18: mlock() is the binding admission authority. On ANY mlock
     * failure, immediately munmap and fail closed — NEVER leave the region
     * active (reg->state != 1) or permit any secret scratch/data movement. */
    int locked = 0;
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_force_mlock_fail, memory_order_acquire) == 0 &&
        mlock(data, data_bytes) == 0) {
        locked = 1;
        flags |= MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE;
    }
#else
    if (mlock(data, data_bytes) == 0) {
        locked = 1;
        flags |= MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE;
    }
#endif
    if (!locked || (flags & MBCRYPTO_REQUIRED_GUARDED_FLAGS) != MBCRYPTO_REQUIRED_GUARDED_FLAGS) {
        if (locked) {
            (void)munlock(data, data_bytes);
        }
        (void)munmap(base, total_bytes);
        reg->mmap_base    = NULL;
        reg->data_base    = NULL;
        reg->data_bytes   = 0U;
        reg->total_bytes  = 0U;
        reg->policy_flags = 0U;
        reg->mlocked      = 0;
        atomic_store_explicit(
            &reg->last_detail,
            locked ? MBCRYPTO_DETAIL_POLICY_REQUIRED : MBCRYPTO_DETAIL_MLOCK_REQUIRED,
            memory_order_release);
        reg->state        = -1;
        return 0;
    }

    pid_t self_pid = getpid();
    pid_t expected_zero = (pid_t)0;
    if (!atomic_compare_exchange_strong_explicit(
            &g_owner_pid, &expected_zero, self_pid,
            memory_order_acq_rel, memory_order_acquire) &&
        expected_zero != self_pid) {
        (void)munlock(data, data_bytes);
        (void)munmap(base, total_bytes);
        atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_FORKED_CHILD, memory_order_release);
        reg->state = -1;
        return 0;
    }

    mbcrypto_secure_zero(data, data_bytes);
    reg->mmap_base    = base;
    reg->data_base    = data;
    reg->data_bytes   = data_bytes;
    reg->total_bytes  = total_bytes;
    reg->policy_flags = flags;
    reg->mlocked      = 1;
    atomic_store_explicit(&reg->owner_pid, self_pid, memory_order_release);
    reg->state        = 1;
    atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_NONE, memory_order_release);
    (void)mbcrypto_advance_global_epoch();
    return 1;
#else
    (void)raw_bytes;
    atomic_store_explicit(&reg->last_detail, MBCRYPTO_DETAIL_POLICY_REQUIRED, memory_order_release);
    reg->state = -1;
    return 0;
#endif
}

static int mbcrypto_key_arena_ensure_init_locked(void) {
    if (g_key_shutting_down != 0) {
        return 0;
    }
    if (mbcrypto_region_is_forked(&g_key_region)) {
        mbcrypto_region_drop_in_child(&g_key_region);
        return 0;
    }
    if (!g_slots_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            pthread_mutex_init(&g_slots[i].mu, NULL);
            pthread_cond_init(&g_slots[i].cv, NULL);
            g_slots[i].token      = 0ULL;
            g_slots[i].last_token = 0ULL;
            g_slots[i].gen_epoch  = 0ULL;
            g_slots[i].generation = 1U;
            g_slots[i].state      = SLOT_FREE;
            g_slots[i].active_ops = 0U;
        }
        memset(g_hmac_ws_state, 0, sizeof(g_hmac_ws_state));
        g_slots_meta_init = 1;
    }
    int was_uninit = (g_key_region.state == 0);
    if (!mbcrypto_region_init_locked(&g_key_region, MBCRYPTO_KEY_REGION_RAW_BYTES)) {
        return 0;
    }
    if (was_uninit) {
        /* Monotonic generation across re-init: NEVER reset slot->generation or un-quarantine! */
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            if (g_slots[i].state != SLOT_EXHAUSTED && g_slots[i].state != SLOT_QUARANTINED) {
                g_slots[i].token      = 0ULL;
                g_slots[i].state      = SLOT_FREE;
                g_slots[i].active_ops = 0U;
                if (g_slots[i].generation == 0U) {
                    g_slots[i].generation = 1U;
                }
            }
        }
        for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
            if (g_hmac_ws_state[i] != MBCRYPTO_SCRATCH_QUARANTINED) {
                g_hmac_ws_state[i] = MBCRYPTO_SCRATCH_FREE;
            }
        }
        g_next_slot = 0U;
    }
    return mbcrypto_region_is_admitted_locked(&g_key_region);
}

static inline uint8_t *mbcrypto_key_slot_ptr_from_base(uint8_t *base, uint32_t idx) {
    return base + ((size_t)idx * 64U);
}

static inline sf_hmac_keyed_workspace_t *mbcrypto_hmac_ws_ptr_locked(uint32_t ws_idx) {
    size_t base_bytes = (size_t)MBCRYPTO_MAX_SLOTS * 64U;
    return (sf_hmac_keyed_workspace_t *)(void *)(
        g_key_region.data_base + base_bytes +
        ((size_t)ws_idx * (size_t)MBCRYPTO_HMAC_WORKSPACE_SLOT_BYTES));
}

/* Acquire a free mlocked HMAC workspace slot under g_table_mu (V032-H-018 / R1-03 / A1-13).
 * Requires verified locked + guarded region admission BEFORE selecting any slot.
 * Quarantined workspace slots are NEVER reissued. If all non-quarantined slots
 * are momentarily busy, waits on g_hmac_ws_cv; if shutting down, un-admitted,
 * or all slots are permanently quarantined, returns 0 immediately fail-closed. */
static int mbcrypto_hmac_ws_acquire_locked(
    uint32_t *out_idx, sf_hmac_keyed_workspace_t **out_ws)
{
    for (;;) {
        if (g_key_shutting_down != 0 ||
            !mbcrypto_region_is_admitted_locked(&g_key_region)) {
            return 0;
        }
        int any_non_quarantined = 0;
        for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
            if (g_hmac_ws_state[i] == MBCRYPTO_SCRATCH_FREE) {
                g_hmac_ws_state[i] = MBCRYPTO_SCRATCH_IN_USE;
                sf_hmac_keyed_workspace_t *ws = mbcrypto_hmac_ws_ptr_locked(i);
                mbcrypto_secure_zero(ws, sizeof(*ws));
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
                atomic_fetch_add_explicit(&g_test_hmac_ws_acquire_count, 1ULL, memory_order_relaxed);
#endif
                *out_idx = i;
                *out_ws  = ws;
                return 1;
            }
            if (g_hmac_ws_state[i] != MBCRYPTO_SCRATCH_QUARANTINED) {
                any_non_quarantined = 1;
            }
        }
        if (!any_non_quarantined) {
            return 0;
        }
        pthread_cond_wait(&g_hmac_ws_cv, &g_table_mu);
    }
}

/* Wipe + volatile-verify an mlocked HMAC workspace slot and release under g_table_mu.
 * Failed readback permanently quarantines the workspace slot (V032-H-016 / V032-H-018). */
static int mbcrypto_hmac_ws_wipe_and_release(
    uint32_t ws_idx, sf_hmac_keyed_workspace_t *ws)
{
    int wiped_ok = mbcrypto_wipe_and_verify_mem(
        ws, sizeof(*ws), MBCRYPTO_WIPE_CLASS_HMAC_WORKSPACE);
    pthread_mutex_lock(&g_table_mu);
    if (wiped_ok) {
        g_hmac_ws_state[ws_idx] = MBCRYPTO_SCRATCH_FREE;
    } else {
        g_hmac_ws_state[ws_idx] = MBCRYPTO_SCRATCH_QUARANTINED;
    }
    pthread_cond_broadcast(&g_hmac_ws_cv);
    pthread_mutex_unlock(&g_table_mu);
    return wiped_ok;
}

static inline mbcrypto_status_t make_status(uint32_t code, uint32_t detail) {
    mbcrypto_status_t st;
    st.code   = code;
    st.detail = detail;
    return st;
}

static mbcrypto_status_t mbcrypto_key_resolve_live_locked(
    mbcrypto_handle_t h, uint32_t *out_idx)
{
    if (h == 0ULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }
    int found_retiring    = 0;
    int found_exhausted   = 0;
    int found_quarantined = 0;
    int found_retired     = 0;
    uint32_t matched_idx  = MBCRYPTO_MAX_SLOTS;

    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        key_slot_t *slot = &g_slots[i];
        if (slot->token == h) {
            if (slot->state == SLOT_LIVE) {
                matched_idx = i;
            } else if (slot->state == SLOT_RETIRING) {
                found_retiring = 1;
            }
        }
        if (slot->last_token == h) {
            if (slot->state == SLOT_QUARANTINED) {
                found_quarantined = 1;
            } else if (slot->state == SLOT_EXHAUSTED) {
                found_exhausted = 1;
            } else {
                found_retired = 1;
            }
        }
    }
    if (matched_idx < MBCRYPTO_MAX_SLOTS) {
        *out_idx = matched_idx;
        return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
    }
    if (found_retiring) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_RETIRING);
    }
    if (found_quarantined) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_QUARANTINED);
    }
    if (found_exhausted) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (found_retired ||
        mbcrypto_ring_contains_token(
            g_key_retired_tokens, MBCRYPTO_KEY_RETIRED_RING_CAP, h)) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
}

static void derive_k0_ws(
    const uint8_t *key, size_t key_len, sf_hmac_keyed_workspace_t *hws)
{
    mbcrypto_assert_invariant(hws != NULL, 10);
    memset(hws->pad, 0, 64U);
    if (key_len > 64U) {
        sha256_init(&hws->ctx);
        sha256_update_ws(&hws->ctx, key, key_len, hws->sha_w);
        sha256_final_ws(&hws->ctx, hws->pad, hws->sha_w);
    } else if (key_len > 0U && key != NULL) {
        memcpy(hws->pad, key, key_len);
    }
}

/* -------------------------------------------------------------------------- */
/* Core ABI v1 Entry Points                                                   */
/* -------------------------------------------------------------------------- */

static mbcrypto_status_t mbcrypto_hmac_sha256_key_new_impl(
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

    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0) {
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(&g_key_region);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t hws_idx_local = MBCRYPTO_HMAC_WORKSPACE_SLOTS;
    sf_hmac_keyed_workspace_t *hws_local = NULL;
    if (!mbcrypto_hmac_ws_acquire_locked(&hws_idx_local, &hws_local)) {
        int shutting_down = g_key_shutting_down;
        int admitted = mbcrypto_region_is_admitted_locked(&g_key_region);
        uint32_t detail = mbcrypto_arena_init_failure_detail(&g_key_region);
        pthread_mutex_unlock(&g_table_mu);
        if (shutting_down) {
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
        }
        if (!admitted) {
            return make_status(MBCRYPTO_ERR_INTERNAL,
                               (g_key_region.mlocked == 0) ? MBCRYPTO_DETAIL_MLOCK_REQUIRED : detail);
        }
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    g_key_in_flight++;
    pthread_mutex_unlock(&g_table_mu);

    volatile uint32_t hws_idx = hws_idx_local;
    sf_hmac_keyed_workspace_t * volatile hws = hws_local;
    mbcrypto_handle_t allocated = 0ULL;
    mbcrypto_status_t err_st = make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_NONE);

    if (setjmp(g_boundary_jmp) != 0) {
        g_boundary_armed = 0;
        *out = 0ULL;
        err_st = make_status(MBCRYPTO_ERR_PANIC_CONTAINED, MBCRYPTO_DETAIL_TRAP_CAUGHT);
        goto release_hws;
    }
    g_boundary_armed = 1;

    derive_k0_ws(key, key_len, hws);

    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0) {
        pthread_mutex_unlock(&g_table_mu);
        g_boundary_armed = 0;
        err_st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
        goto release_hws;
    }
    uint8_t *key_data = g_key_region.data_base;
    for (uint32_t probe = 0U; probe < MBCRYPTO_MAX_SLOTS; ++probe) {
        uint32_t idx = (g_next_slot + probe) % MBCRYPTO_MAX_SLOTS;
        key_slot_t *slot = &g_slots[idx];
        pthread_mutex_lock(&slot->mu);
        if (slot->state == SLOT_FREE && slot->active_ops == 0U) {
            uint64_t tok = 0ULL;
            if (!mbcrypto_key_gen_token_locked(&tok)) {
                pthread_mutex_unlock(&slot->mu);
                err_st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ENTROPY_FAILED);
                break;
            }
            memcpy(mbcrypto_key_slot_ptr_from_base(key_data, idx), hws->pad, 64U);
            slot->token     = tok;
            slot->gen_epoch = mbcrypto_advance_global_epoch();
            slot->state     = SLOT_LIVE;
            allocated       = tok;
            g_next_slot     = (idx + 1U) % MBCRYPTO_MAX_SLOTS;
            pthread_mutex_unlock(&slot->mu);
            break;
        }
        pthread_mutex_unlock(&slot->mu);
    }
    pthread_mutex_unlock(&g_table_mu);
    g_boundary_armed = 0;

release_hws:
    {
        int ws_wiped_ok = mbcrypto_hmac_ws_wipe_and_release(hws_idx, hws);
        pthread_mutex_lock(&g_table_mu);
        if (g_key_in_flight > 0U) {
            g_key_in_flight--;
        }
        if (g_key_in_flight == 0U && g_key_shutting_down != 0) {
            pthread_cond_broadcast(&g_key_drain_cv);
        }
        pthread_mutex_unlock(&g_table_mu);
        if (!ws_wiped_ok) {
            if (allocated != 0ULL) {
                (void)mbcrypto_key_free(allocated);
                allocated = 0ULL;
            }
            *out = 0ULL;
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
        }
    }

    if (allocated == 0ULL) {
        return err_st;
    }

    *out = allocated;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_hmac_sha256_key_new(
    const uint8_t *key, size_t key_len, mbcrypto_handle_t *out)
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new_impl(key, key_len, out);
    mbcrypto_cancel_restore(old_cancel);
    return st;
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
    memset(out32, 0, MBCRYPTO_HMAC_SHA256_LEN);
    if (msg == NULL && len > 0U) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    if (len > MBCRYPTO_MAX_MSG_LEN) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    }
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }
    if (h == 0ULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }

    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0) {
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(&g_key_region);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_key_resolve_live_locked(h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_table_mu);
        return st;
    }

    key_slot_t *slot = &g_slots[idx];
    const uint8_t *key_block =
        mbcrypto_key_slot_ptr_from_base(g_key_region.data_base, idx);
    pthread_mutex_lock(&slot->mu);
    if (slot->state == SLOT_QUARANTINED) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_QUARANTINED);
    }
    if (slot->state == SLOT_EXHAUSTED) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (slot->state == SLOT_RETIRING) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_RETIRING);
    }
    if (slot->state != SLOT_LIVE || slot->token != h) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    slot->active_ops++;
    g_key_in_flight++;
    pthread_mutex_unlock(&slot->mu);

    uint32_t hws_idx_local = MBCRYPTO_HMAC_WORKSPACE_SLOTS;
    sf_hmac_keyed_workspace_t *hws_local = NULL;
    if (!mbcrypto_hmac_ws_acquire_locked(&hws_idx_local, &hws_local)) {
        int shutting_down = g_key_shutting_down;
        int admitted = mbcrypto_region_is_admitted_locked(&g_key_region);
        uint32_t detail = mbcrypto_arena_init_failure_detail(&g_key_region);
        pthread_mutex_lock(&slot->mu);
        slot->active_ops--;
        if (slot->active_ops == 0U && slot->state == SLOT_RETIRING) {
            pthread_cond_broadcast(&slot->cv);
        }
        pthread_mutex_unlock(&slot->mu);
        if (g_key_in_flight > 0U) {
            g_key_in_flight--;
        }
        if (g_key_in_flight == 0U && g_key_shutting_down != 0) {
            pthread_cond_broadcast(&g_key_drain_cv);
        }
        pthread_mutex_unlock(&g_table_mu);
        if (shutting_down) {
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
        }
        if (!admitted) {
            return make_status(MBCRYPTO_ERR_INTERNAL,
                               (g_key_region.mlocked == 0) ? MBCRYPTO_DETAIL_MLOCK_REQUIRED : detail);
        }
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    pthread_mutex_unlock(&g_table_mu);

    volatile uint32_t hws_idx = hws_idx_local;
    sf_hmac_keyed_workspace_t * volatile hws = hws_local;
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

#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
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
     * V032-H-018: All key-dependent HMAC intermediates (ipad/opad, inner digest,
     * SHA-256 ctx, and software SHA-256 message schedule sha_w[64]) stay strictly
     * inside mlocked sf_hmac_keyed_workspace_t (zero thread-stack secrets).
     */
    {
        sf_hmac_keyed_workspace_t *ws_ptr = hws;
        for (size_t i = 0U; i < 64U; ++i) {
            ws_ptr->pad[i] = (uint8_t)(key_block[i] ^ 0x36U);
        }
        sha256_init(&ws_ptr->ctx);
        sha256_update_ws(&ws_ptr->ctx, ws_ptr->pad, 64U, ws_ptr->sha_w);
        if (len > 0U) {
            sha256_update_ws(&ws_ptr->ctx, msg, len, ws_ptr->sha_w);
        }
        sha256_final_ws(&ws_ptr->ctx, ws_ptr->inner, ws_ptr->sha_w);

        for (size_t i = 0U; i < 64U; ++i) {
            ws_ptr->pad[i] = (uint8_t)(key_block[i] ^ 0x5cU);
        }
        sha256_init(&ws_ptr->ctx);
        sha256_update_ws(&ws_ptr->ctx, ws_ptr->pad, 64U, ws_ptr->sha_w);
        sha256_update_ws(&ws_ptr->ctx, ws_ptr->inner, 32U, ws_ptr->sha_w);
        sha256_final_ws(&ws_ptr->ctx, ws_ptr->tmp_out, ws_ptr->sha_w);

        memcpy(out32, ws_ptr->tmp_out, 32U);
    }

    g_boundary_armed = 0;
    g_in_foreign_call = 0;

release_active:
    {
        int ws_wiped_ok = mbcrypto_hmac_ws_wipe_and_release(hws_idx, hws);
        pthread_mutex_lock(&slot->mu);
        slot->active_ops--;
        if (slot->active_ops == 0U && slot->state == SLOT_RETIRING) {
            pthread_cond_broadcast(&slot->cv);
        }
        pthread_mutex_unlock(&slot->mu);

        pthread_mutex_lock(&g_table_mu);
        if (g_key_in_flight > 0U) {
            g_key_in_flight--;
        }
        if (g_key_in_flight == 0U && g_key_shutting_down != 0) {
            pthread_cond_broadcast(&g_key_drain_cv);
        }
        pthread_mutex_unlock(&g_table_mu);

        if (!ws_wiped_ok) {
            memset(out32, 0, MBCRYPTO_HMAC_SHA256_LEN);
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
        }
    }

    return result;
}

mbcrypto_status_t mbcrypto_hmac_sha256(
    mbcrypto_handle_t h, const uint8_t *msg, size_t len, uint8_t out32[32])
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_status_t st = mbcrypto_hmac_sha256_core(h, msg, len, out32);
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

static mbcrypto_status_t mbcrypto_key_free_impl(mbcrypto_handle_t h) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }
    if (h == 0ULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }

    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0) {
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_key_arena_ensure_init_locked()) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(&g_key_region);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_key_resolve_live_locked(h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_table_mu);
        return st;
    }

    key_slot_t *slot = &g_slots[idx];
    uint8_t *key_block =
        mbcrypto_key_slot_ptr_from_base(g_key_region.data_base, idx);
    pthread_mutex_lock(&slot->mu);
    if (slot->state == SLOT_QUARANTINED) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_QUARANTINED);
    }
    if (slot->state == SLOT_EXHAUSTED) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (slot->state == SLOT_RETIRING) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_RETIRING);
    }
    if (slot->state != SLOT_LIVE || slot->token != h) {
        pthread_mutex_unlock(&slot->mu);
        pthread_mutex_unlock(&g_table_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }

    /* Transition to RETIRING and pin g_key_in_flight while draining & wiping. */
    slot->state = SLOT_RETIRING;
    g_key_in_flight++;
    pthread_mutex_unlock(&g_table_mu);

    uint32_t detail = MBCRYPTO_DETAIL_NONE;
    while (slot->active_ops > 0U) {
        detail = MBCRYPTO_DETAIL_WAITED_IN_FLIGHT;
        pthread_cond_wait(&slot->cv, &slot->mu);
    }

    /*
     * V032-H-016: Unified wipe + volatile all-zero readback verification.
     * Failed readback permanently quarantines the key slot (NEVER reusable).
     */
    int wiped_ok = mbcrypto_wipe_and_verify_mem(
        key_block, 64U, MBCRYPTO_WIPE_CLASS_HMAC_KEY);
    pthread_mutex_unlock(&slot->mu);

    /* Finalize slot retirement under strict lock order g_table_mu -> slot->mu. */
    pthread_mutex_lock(&g_table_mu);
    pthread_mutex_lock(&slot->mu);
    slot->last_token = h;
    slot->token      = 0ULL;
    mbcrypto_record_retired_token(
        g_key_retired_tokens, MBCRYPTO_KEY_RETIRED_RING_CAP,
        &g_key_retired_head, h);
    if (!wiped_ok) {
        slot->state = SLOT_QUARANTINED;
    } else if (slot->generation == UINT32_MAX) {
        slot->state = SLOT_EXHAUSTED;
    } else {
        slot->generation = slot->generation + 1U;
        slot->state      = SLOT_FREE;
    }
    pthread_mutex_unlock(&slot->mu);

    if (g_key_in_flight > 0U) {
        g_key_in_flight--;
    }
    if (g_key_in_flight == 0U && g_key_shutting_down != 0) {
        pthread_cond_broadcast(&g_key_drain_cv);
    }
    pthread_mutex_unlock(&g_table_mu);

    if (!wiped_ok) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    return make_status(MBCRYPTO_OK, detail);
}

mbcrypto_status_t mbcrypto_key_free(mbcrypto_handle_t h) {
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_status_t st = mbcrypto_key_free_impl(h);
    mbcrypto_cancel_restore(old_cancel);
    return st;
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
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0 || !mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        mbcrypto_cancel_restore(old_cancel);
        return 0U;
    }
    uint32_t count = 0U;
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        pthread_mutex_lock(&g_slots[i].mu);
        if (g_slots[i].state == SLOT_LIVE || g_slots[i].state == SLOT_RETIRING) {
            count++;
        }
        pthread_mutex_unlock(&g_slots[i].mu);
    }
    pthread_mutex_unlock(&g_table_mu);
    mbcrypto_cancel_restore(old_cancel);
    return count;
}

uint32_t mbcrypto_key_arena_policy_flags(void) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return 0U;
    }
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_table_mu);
    uint32_t flags = 0U;
    if (g_key_shutting_down == 0 && mbcrypto_key_arena_ensure_init_locked()) {
        flags = g_key_region.policy_flags;
    }
    pthread_mutex_unlock(&g_table_mu);
    mbcrypto_cancel_restore(old_cancel);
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

    int old_cancel = mbcrypto_cancel_disable();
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
        mbcrypto_cancel_restore(old_cancel);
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
    mbcrypto_cancel_restore(old_cancel);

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
    int old_cancel = mbcrypto_cancel_disable();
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
    mbcrypto_cancel_restore(old_cancel);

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

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_scope_mu);
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SCOPES; ++i) {
        if (g_active_scopes[i].active && g_active_scopes[i].scope_id == scope_id) {
            g_active_scopes[i].active   = 0;
            g_active_scopes[i].scope_id = 0ULL;
            break;
        }
    }
    pthread_mutex_unlock(&g_scope_mu);
    mbcrypto_cancel_restore(old_cancel);

    g_active_scope_id = 0ULL;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

uint32_t mbcrypto_active_scopes_count(void) {
    uint32_t count = 0U;
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_scope_mu);
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SCOPES; ++i) {
        if (g_active_scopes[i].active) {
            count++;
        }
    }
    pthread_mutex_unlock(&g_scope_mu);
    mbcrypto_cancel_restore(old_cancel);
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
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_status_t st = mbcrypto_hmac_sha256_core(h, slice_ptr, len, out32);
    mbcrypto_cancel_restore(old_cancel);
    return st;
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
/* Domain-Isolated Native Secret & ECDSA Vault Arenas                         */
/* (guarded mmap + MADV_DONTFORK + MADV_DONTDUMP + CSPRNG tokens + mlock)     */
/* -------------------------------------------------------------------------- */

typedef struct {
    mbcrypto_guarded_region_t *region;
    secret_arena_slot_t       *slots;
    uint32_t                  *next_slot;
    uint64_t                  *retired_ring;
    uint32_t                  *retired_head;
    size_t                     raw_bytes;
} secret_domain_view_t;

static int mbcrypto_secret_get_domain_view(uint32_t domain, secret_domain_view_t *out) {
    if (out == NULL) {
        return 0;
    }
    if (domain == MBCRYPTO_DOMAIN_GENERAL) {
        out->region       = &g_secret_region;
        out->slots        = g_secret_slots;
        out->next_slot    = &g_secret_next_slot;
        out->retired_ring = g_secret_retired_tokens;
        out->retired_head = &g_secret_retired_head;
        out->raw_bytes    =
            (size_t)MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN;
        return 1;
    }
    if (domain == MBCRYPTO_DOMAIN_ECDSA_VAULT) {
        out->region       = &g_vault_region;
        out->slots        = g_vault_slots;
        out->next_slot    = &g_vault_next_slot;
        out->retired_ring = g_vault_retired_tokens;
        out->retired_head = &g_vault_retired_head;
        out->raw_bytes    =
            ((size_t)MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN) +
            ((size_t)MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS *
             (size_t)MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES);
        return 1;
    }
    return 0;
}

static void mbcrypto_secret_meta_init_once_locked(void) {
    if (g_secret_meta_init) {
        return;
    }
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        g_secret_slots[i].token      = 0ULL;
        g_secret_slots[i].last_token = 0ULL;
        g_secret_slots[i].gen_epoch  = 0ULL;
        g_secret_slots[i].generation = 1U;
        g_secret_slots[i].state      = SLOT_FREE;
        g_secret_slots[i].domain     = MBCRYPTO_DOMAIN_GENERAL;
        g_secret_slots[i].curve_id   = 0U;
        g_secret_slots[i].len        = 0U;
        g_secret_slots[i].mlocked    = 0;
        mbcrypto_secret_slot_clear_rfc6979_binding(&g_secret_slots[i]);

        g_vault_slots[i].token       = 0ULL;
        g_vault_slots[i].last_token  = 0ULL;
        g_vault_slots[i].gen_epoch   = 0ULL;
        g_vault_slots[i].generation  = 1U;
        g_vault_slots[i].state       = SLOT_FREE;
        g_vault_slots[i].domain      = MBCRYPTO_DOMAIN_ECDSA_VAULT;
        g_vault_slots[i].curve_id    = 0U;
        g_vault_slots[i].len         = 0U;
        g_vault_slots[i].mlocked     = 0;
        mbcrypto_secret_slot_clear_rfc6979_binding(&g_vault_slots[i]);
    }
    memset(g_vault_scratch_in_use, 0, sizeof(g_vault_scratch_in_use));
    g_secret_meta_init = 1;
}

static inline uint8_t *mbcrypto_secret_slot_ptr_from_view(
    const secret_domain_view_t *view, uint32_t idx)
{
    return view->region->data_base + ((size_t)idx * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN);
}

static inline uint8_t *mbcrypto_vault_scratch_ptr_locked(uint32_t scratch_idx) {
    size_t base_bytes =
        (size_t)MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS * (size_t)MBCRYPTO_SECRET_ARENA_MAX_LEN;
    return g_vault_region.data_base + base_bytes +
           ((size_t)scratch_idx * (size_t)MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES);
}

static int mbcrypto_secret_domain_ensure_init_locked(
    uint32_t domain, secret_domain_view_t *out_view)
{
    if (g_secret_shutting_down != 0) {
        return 0;
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return 0;
    }
    if (mbcrypto_region_is_forked(view.region)) {
        mbcrypto_region_drop_in_child(view.region);
        return 0;
    }
    mbcrypto_secret_meta_init_once_locked();

    int was_uninit = (view.region->state == 0);
    if (!mbcrypto_region_init_locked(view.region, view.raw_bytes)) {
        return 0;
    }
    if (was_uninit) {
        /* Monotonic generation across re-init: NEVER reset slot->generation or un-quarantine! */
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
            if (view.slots[i].state != SLOT_EXHAUSTED &&
                view.slots[i].state != SLOT_QUARANTINED) {
                view.slots[i].token   = 0ULL;
                view.slots[i].state   = SLOT_FREE;
                view.slots[i].domain  = domain;
                view.slots[i].len     = 0U;
                view.slots[i].mlocked = 0;
                mbcrypto_secret_slot_clear_rfc6979_binding(&view.slots[i]);
                if (view.slots[i].generation == 0U) {
                    view.slots[i].generation = 1U;
                }
            }
        }
        *view.next_slot = 0U;
        if (domain == MBCRYPTO_DOMAIN_ECDSA_VAULT) {
            for (uint32_t i = 0U; i < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS; ++i) {
                if (g_vault_scratch_in_use[i] != MBCRYPTO_SCRATCH_QUARANTINED) {
                    g_vault_scratch_in_use[i] = MBCRYPTO_SCRATCH_FREE;
                }
            }
        }
    }
    if (out_view != NULL) {
        *out_view = view;
    }
    return mbcrypto_region_is_admitted_locked(view.region);
}

static int mbcrypto_secret_token_in_use_locked(uint64_t token) {
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        if (g_secret_slots[i].token == token || g_secret_slots[i].last_token == token ||
            g_vault_slots[i].token == token || g_vault_slots[i].last_token == token) {
            return 1;
        }
    }
    if (mbcrypto_ring_contains_token(
            g_secret_retired_tokens, MBCRYPTO_SECRET_RETIRED_RING_CAP, token)) {
        return 1;
    }
    if (mbcrypto_ring_contains_token(
            g_vault_retired_tokens, MBCRYPTO_SECRET_RETIRED_RING_CAP, token)) {
        return 1;
    }
    return 0;
}

static int mbcrypto_secret_gen_token_locked(uint64_t *out_token) {
    for (uint32_t tries = 0U; tries < 16U; ++tries) {
        uint64_t tok = 0ULL;
        if (!mbcrypto_csprng_u64_nonzero(&tok)) {
            return 0;
        }
        if (!mbcrypto_secret_token_in_use_locked(tok)) {
            *out_token = tok;
            return 1;
        }
    }
    return 0;
}

/* Constant-time scan over the caller's domain ONLY; never crosses namespaces. */
static mbcrypto_status_t mbcrypto_secret_resolve_live_locked(
    const secret_domain_view_t *view,
    uint32_t domain,
    mbcrypto_handle_t h,
    uint32_t *out_idx)
{
    if (h == 0ULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
    }

    uint64_t found_live        = 0ULL;
    uint32_t live_idx          = 0U;
    uint64_t found_quarantined = 0ULL;
    uint64_t found_exhausted   = 0ULL;
    uint64_t found_retired     = 0ULL;

    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        const secret_arena_slot_t *slot = &view->slots[i];

        uint64_t tok_diff = slot->token ^ h;
        uint64_t tok_eq   = 1ULL - ((tok_diff | (0ULL - tok_diff)) >> 63);
        uint64_t st_live  = (slot->state == SLOT_LIVE && slot->domain == domain) ? 1ULL : 0ULL;
        uint64_t hit_live = tok_eq & st_live;
        uint32_t mask32   = (uint32_t)(0U - (uint32_t)hit_live);
        live_idx          = (live_idx & ~mask32) | (i & mask32);
        found_live       |= hit_live;

        uint64_t ltok_diff = slot->last_token ^ h;
        uint64_t ltok_eq   = 1ULL - ((ltok_diff | (0ULL - ltok_diff)) >> 63);
        uint64_t st_quar   = (slot->state == SLOT_QUARANTINED) ? 1ULL : 0ULL;
        uint64_t st_exh    = (slot->state == SLOT_EXHAUSTED) ? 1ULL : 0ULL;
        found_quarantined |= (ltok_eq & st_quar);
        found_exhausted   |= (ltok_eq & st_exh);
        found_retired     |= (ltok_eq & (1ULL - st_exh) & (1ULL - st_quar));
    }

    if (found_live != 0ULL) {
        *out_idx = live_idx;
        return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
    }
    if (found_quarantined != 0ULL) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_QUARANTINED);
    }
    if (found_exhausted != 0ULL) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (found_retired != 0ULL ||
        mbcrypto_ring_contains_token(
            view->retired_ring, MBCRYPTO_SECRET_RETIRED_RING_CAP, h)) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_SLOT_RANGE);
}

static mbcrypto_status_t mbcrypto_secret_alloc_in_view_locked(
    const secret_domain_view_t *view,
    uint32_t domain,
    size_t len,
    uint32_t alloc_flags,
    mbcrypto_handle_t *out,
    int *out_mlocked)
{
    /* R1-03: Require verified mlock + guard-page + DONTFORK + DONTDUMP region
     * admission under g_secret_mu BEFORE allocating any slot or moving bytes. */
    if (!mbcrypto_region_is_admitted_locked(view->region)) {
        uint32_t detail = (view->region != NULL && view->region->mlocked == 0)
            ? MBCRYPTO_DETAIL_MLOCK_REQUIRED
            : mbcrypto_arena_init_failure_detail(view->region);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    int locked = mbcrypto_region_try_mlock_locked(view->region);
    if (!locked) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_MLOCK_REQUIRED);
    }
    if ((alloc_flags & MBCRYPTO_ALLOC_STRICT_GUARDED) == MBCRYPTO_ALLOC_STRICT_GUARDED) {
        if ((view->region->policy_flags & MBCRYPTO_REQUIRED_GUARDED_FLAGS) !=
            MBCRYPTO_REQUIRED_GUARDED_FLAGS) {
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
        }
    }

    for (uint32_t attempt = 0U; attempt < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++attempt) {
        uint32_t idx = (*view->next_slot + attempt) % MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS;
        secret_arena_slot_t *slot = &view->slots[idx];
        if (slot->state == SLOT_FREE) {
            uint64_t tok = 0ULL;
            if (!mbcrypto_secret_gen_token_locked(&tok)) {
                return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ENTROPY_FAILED);
            }
            uint8_t *slot_mem = mbcrypto_secret_slot_ptr_from_view(view, idx);
            mbcrypto_secure_zero(slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);
            slot->token     = tok;
            slot->gen_epoch = mbcrypto_advance_global_epoch();
            slot->domain    = domain;
            slot->curve_id  = 0U;
            slot->state     = SLOT_LIVE;
            slot->len       = (uint32_t)len;
            slot->mlocked   = locked;
            mbcrypto_secret_slot_clear_rfc6979_binding(slot);
            *view->next_slot = (idx + 1U) % MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS;
            *out = tok;
            if (out_mlocked != NULL) {
                *out_mlocked = locked;
            }
            return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
        }
    }
    return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
}

mbcrypto_status_t mbcrypto_secret_alloc_domain(
    uint32_t domain, size_t len, uint32_t alloc_flags,
    mbcrypto_handle_t *out, int *out_mlocked)
{
    if (out == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out = 0ULL;
    if (out_mlocked != NULL) {
        *out_mlocked = 0;
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if ((alloc_flags & ~MBCRYPTO_ALLOC_STRICT_GUARDED) != 0U) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
    }
    if (len < MBCRYPTO_SECRET_ARENA_MIN_LEN || len > MBCRYPTO_SECRET_ARENA_MAX_LEN) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    mbcrypto_status_t st = mbcrypto_secret_alloc_in_view_locked(
        &view, domain, len, alloc_flags, out, out_mlocked);
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_secret_alloc_with_flags(
    size_t len, uint32_t alloc_flags, mbcrypto_handle_t *out, int *out_mlocked)
{
    return mbcrypto_secret_alloc_domain(
        MBCRYPTO_DOMAIN_GENERAL, len, alloc_flags, out, out_mlocked);
}

mbcrypto_status_t mbcrypto_secret_alloc(
    size_t len, mbcrypto_handle_t *out, int *out_mlocked)
{
    return mbcrypto_secret_alloc_domain(
        MBCRYPTO_DOMAIN_GENERAL, len, MBCRYPTO_ALLOC_BEST_EFFORT, out, out_mlocked);
}

mbcrypto_status_t mbcrypto_secret_load_domain(
    uint32_t domain, mbcrypto_handle_t h, const uint8_t *src, size_t len)
{
    if (src == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_KEY);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(&view, domain, h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st;
    }
    if (view.slots[idx].curve_id != 0U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    uint32_t slot_len = view.slots[idx].len;
    if (len > (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_OOB_SLICE);
    }
    if (len == 0U || len != (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    uint8_t *slot_mem = mbcrypto_secret_slot_ptr_from_view(&view, idx);
    mbcrypto_secure_zero(slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);
    memcpy(slot_mem, src, len);
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_load(
    mbcrypto_handle_t h, const uint8_t *src, size_t len)
{
    return mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_GENERAL, h, src, len);
}

mbcrypto_status_t mbcrypto_secret_read_domain(
    uint32_t domain, mbcrypto_handle_t h, uint8_t *dst, size_t len)
{
    if (dst == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(&view, domain, h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st;
    }
    if (view.slots[idx].curve_id != 0U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    uint32_t slot_len = view.slots[idx].len;
    if (len > (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_OOB_SLICE);
    }
    if (len == 0U || len != (size_t)slot_len) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    memcpy(dst, mbcrypto_secret_slot_ptr_from_view(&view, idx), len);
    g_secret_read_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_read(
    mbcrypto_handle_t h, uint8_t *dst, size_t len)
{
    return mbcrypto_secret_read_domain(MBCRYPTO_DOMAIN_GENERAL, h, dst, len);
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
static inline uint64_t mbcrypto_ct_value_barrier_u64(uint64_t v) {
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : "+r"(v));
    return v;
#else
    volatile uint64_t tmp = v;
    return tmp;
#endif
}

static uint64_t ct_u256_is_nonzero(const uint64_t a[4]) {
    uint64_t acc = a[0] | a[1] | a[2] | a[3];
    return (acc | (0ULL - acc)) >> 63;
}

/* Constant-time RFC 6979 Sec 2.3.4 bits2octets for 256-bit orders (> 2^255):
 * single conditional subtraction z >= order ? z - order : z using scalar
 * registers only (zero stack arrays). */
static void ct_bits2octets_mod_order(
    uint8_t h1_be32[32], const uint8_t digest32[32], const uint64_t order[4])
{
    uint64_t z0 = load_be64(digest32 + 24U);
    uint64_t z1 = load_be64(digest32 + 16U);
    uint64_t z2 = load_be64(digest32 +  8U);
    uint64_t z3 = load_be64(digest32 +  0U);

    uint64_t d0 = 0ULL, d1 = 0ULL, d2 = 0ULL, d3 = 0ULL;
    uint64_t borrow = 0ULL;
    borrow = ct_sbb_u64(z0, order[0], borrow, &d0);
    borrow = ct_sbb_u64(z1, order[1], borrow, &d1);
    borrow = ct_sbb_u64(z2, order[2], borrow, &d2);
    borrow = ct_sbb_u64(z3, order[3], borrow, &d3);

    uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - borrow));
    uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
    store_be64(h1_be32 +  0U, (z3 & keep_sub) | (d3 & use_sub));
    store_be64(h1_be32 +  8U, (z2 & keep_sub) | (d2 & use_sub));
    store_be64(h1_be32 + 16U, (z1 & keep_sub) | (d1 & use_sub));
    store_be64(h1_be32 + 24U, (z0 & keep_sub) | (d0 & use_sub));
}

typedef struct {
    uint64_t x[4];
    uint64_t y[4];
    uint64_t z[4];
} sf_proj_pt_t;

/* Guarded-arena HMAC-SHA-256 working state (240 B on LP64), embedded inside
 * sf_sign_workspace_t so zero DRBG/HMAC secrets live on the thread stack. */
typedef struct {
    sha256_ctx_t ctx;        /* 112 B on LP64 */
    uint8_t      pad[64];    /*  64 B (reused sequentially for ipad then opad) */
    uint8_t      inner[32];  /*  32 B */
    uint8_t      tmp_out[32];/*  32 B */
} sf_hmac_k32_scratch_t;

/* Exactly 768 bytes, placed directly inside a dedicated mlocked, guard-paged,
 * MADV_DONTFORK|MADV_DONTDUMP slot in g_vault_region (R1-H5 / F-05 / V032-H-017 / R1-01 / R1-02).
 * Phase 1 (drbg) holds x_be, h1, K, V, k_be, HMAC working state, and sha_w[64];
 * Phase 2a (rcb) holds all complete-projective [k]G fallback intermediates
 * (acc, gen, sum, 8 x U256 temporaries, mont_t[5], using ws->tmp as mont_diff[4])
 * with zero thread-stack secret arrays;
 * Phase 2b (sign) holds ECDSA scalar-signing intermediates (r_m, r_y aligned with
 * rcb.r_x/r_y, k_inv, z_m, acc, s_out, r_calc_be, mont_t[5], mont_diff[4]);
 * Phase 2c (schnorr) holds BIP-340 Schnorr signing & pubkey/fp derivation state
 * (r_x/r_y aligned with rcb.r_x/r_y, p_x_be, r_x_be, t_be, aux_h, sha_ctx,
 * sha_w[64], mont_t[5], mont_diff[4], acc) strictly inside mlocked memory. */
typedef struct {
    uint64_t d[4];
    uint64_t k[4];
    uint64_t tmp[4];
    union {
        struct {
            uint8_t               x_be[32];
            uint8_t               h1[32];
            uint8_t               K[32];
            uint8_t               V[32];
            uint8_t               k_be[32];
            sf_hmac_k32_scratch_t hmac;
            uint32_t              sha_w[64];
            uint64_t              found_mask;
            uint32_t              accepted;
            uint32_t              pad0;
        } drbg;
        struct {
            uint64_t     r_x[4];
            uint64_t     r_y[4];
            sf_proj_pt_t acc;
            sf_proj_pt_t gen;
            sf_proj_pt_t sum;
            uint64_t     t[8][4];
            uint64_t     mont_t[5];
            uint8_t      pad_rcb[24];
        } rcb;
        struct {
            uint64_t r_m[4];
            uint64_t r_y[4];
            uint64_t k_inv[4];
            uint64_t z_m[4];
            uint64_t acc[4];
            uint64_t s_out[4];
            uint8_t  r_calc_be[32];
            uint64_t mont_t[5];
            uint64_t mont_diff[4];
            uint8_t  pad_sign[376];
        } sign;
        struct {
            uint64_t     r_x[4];
            uint64_t     r_y[4];
            uint8_t      p_x_be[32];
            uint8_t      r_x_be[32];
            uint8_t      t_be[32];
            uint8_t      aux_h[32];
            sha256_ctx_t sha_ctx;
            uint32_t     sha_w[64];
            uint64_t     mont_t[5];
            uint64_t     mont_diff[4];
            uint64_t     acc[4];
            uint8_t      pad_sch[8];
        } schnorr;
    } phase;
} sf_sign_workspace_t;

_Static_assert(sizeof(sf_sign_workspace_t) == MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES,
               "sf_sign_workspace_t must fit exactly in one 768-byte mlocked vault scratch slot");

/* Acquire a free (state == MBCRYPTO_SCRATCH_FREE) mlocked vault scratch slot
 * under g_secret_mu (R1-03 / F-14). Requires verified mlock + guard-page +
 * DONTFORK + DONTDUMP region admission BEFORE touching or returning any slot.
 * Quarantined slots (state == 2U) are NEVER reissued. */
static int mbcrypto_vault_scratch_acquire_locked(
    uint32_t *out_idx, sf_sign_workspace_t **out_ws)
{
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_region_is_admitted_locked(&g_vault_region)) {
        return 0;
    }
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS; ++i) {
        if (g_vault_scratch_in_use[i] == MBCRYPTO_SCRATCH_FREE) {
            g_vault_scratch_in_use[i] = MBCRYPTO_SCRATCH_IN_USE;
            sf_sign_workspace_t *ws =
                (sf_sign_workspace_t *)(void *)mbcrypto_vault_scratch_ptr_locked(i);
            mbcrypto_secure_zero(ws, sizeof(*ws));
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
            atomic_fetch_add_explicit(&g_test_vault_scratch_acquire_count, 1ULL, memory_order_relaxed);
#endif
            *out_idx = i;
            *out_ws  = ws;
            return 1;
        }
    }
    return 0;
}

/* Wipe and verify an mlocked vault scratch slot, then release under g_secret_mu.
 * F-14 / V032-H-016: Unified wipe-verify; failed readback permanently quarantines
 * the slot (MBCRYPTO_SCRATCH_QUARANTINED = 2U) so it can NEVER be reissued. */
static int mbcrypto_vault_scratch_wipe_and_release(
    uint32_t ws_idx, sf_sign_workspace_t *ws, int count_wipe)
{
    int wiped_ok = mbcrypto_wipe_and_verify_mem(
        ws, sizeof(*ws), MBCRYPTO_WIPE_CLASS_SCRATCH);
    pthread_mutex_lock(&g_secret_mu);
    if (wiped_ok) {
        if (count_wipe != 0) {
            g_secret_wipe_count += 1ULL;
        }
        g_vault_scratch_in_use[ws_idx] = MBCRYPTO_SCRATCH_FREE;
    } else {
        g_vault_scratch_in_use[ws_idx] = MBCRYPTO_SCRATCH_QUARANTINED;
    }
    if (g_secret_in_flight > 0U) {
        g_secret_in_flight -= 1U;
    }
    if (g_secret_in_flight == 0U && g_secret_shutting_down != 0) {
        pthread_cond_broadcast(&g_secret_drain_cv);
    }
    pthread_mutex_unlock(&g_secret_mu);
    return wiped_ok;
}

/* Guarded-arena HMAC-SHA-256 with a 32-byte key and up to 4 scatter segments.
 * All working state (ctx/pad/inner/tmp_out and software SHA-256 schedule sha_w)
 * lives strictly in mlocked sf_sign_workspace_t (zero thread-stack secrets).
 * Alias-safe: out32 may overlap key32 or any msg segment. */
static void mbcrypto_hmac_sha256_k32_ws(
    sf_hmac_k32_scratch_t *hs,
    uint32_t sha_w[64],
    const uint8_t key32[32],
    const uint8_t *m1, size_t l1,
    const uint8_t *m2, size_t l2,
    const uint8_t *m3, size_t l3,
    const uint8_t *m4, size_t l4,
    uint8_t out32[32])
{
    for (size_t i = 0U; i < 32U; ++i) {
        hs->pad[i] = (uint8_t)(key32[i] ^ 0x36U);
    }
    for (size_t i = 32U; i < 64U; ++i) {
        hs->pad[i] = 0x36U;
    }

    sha256_init(&hs->ctx);
    sha256_update_ws(&hs->ctx, hs->pad, sizeof(hs->pad), sha_w);
    if (m1 != NULL && l1 > 0U) {
        sha256_update_ws(&hs->ctx, m1, l1, sha_w);
    }
    if (m2 != NULL && l2 > 0U) {
        sha256_update_ws(&hs->ctx, m2, l2, sha_w);
    }
    if (m3 != NULL && l3 > 0U) {
        sha256_update_ws(&hs->ctx, m3, l3, sha_w);
    }
    if (m4 != NULL && l4 > 0U) {
        sha256_update_ws(&hs->ctx, m4, l4, sha_w);
    }
    sha256_final_ws(&hs->ctx, hs->inner, sha_w);

    for (size_t i = 0U; i < 32U; ++i) {
        hs->pad[i] = (uint8_t)(key32[i] ^ 0x5cU);
    }
    for (size_t i = 32U; i < 64U; ++i) {
        hs->pad[i] = 0x5cU;
    }

    sha256_init(&hs->ctx);
    sha256_update_ws(&hs->ctx, hs->pad, sizeof(hs->pad), sha_w);
    sha256_update_ws(&hs->ctx, hs->inner, sizeof(hs->inner), sha_w);
    sha256_final_ws(&hs->ctx, hs->tmp_out, sha_w);

    memcpy(out32, hs->tmp_out, 32U);
    mbcrypto_secure_zero(hs, sizeof(*hs));
    mbcrypto_secure_zero(sha_w, 64U * sizeof(uint32_t));
}

mbcrypto_status_t mbcrypto_secret_read_u64_le4_domain(
    uint32_t domain, mbcrypto_handle_t h, uint64_t out4[4])
{
    if (out4 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    out4[0] = 0ULL;
    out4[1] = 0ULL;
    out4[2] = 0ULL;
    out4[3] = 0ULL;

    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(&view, domain, h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st;
    }
    if (view.slots[idx].curve_id != 0U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    if (view.slots[idx].len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, idx), out4);
    g_secret_read_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_read_u64_le4(
    mbcrypto_handle_t h, uint64_t out4[4])
{
    return mbcrypto_secret_read_u64_le4_domain(MBCRYPTO_DOMAIN_GENERAL, h, out4);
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

void mbcrypto_wipe_byte_array(uint8_t *buf, uint32_t len) {
    if (buf == NULL || len == 0U) {
        return;
    }
    mbcrypto_secure_zero(buf, (size_t)len);
    volatile uint8_t *vp = (volatile uint8_t *)buf;
    for (uint32_t i = 0U; i < len; ++i) {
        vp[i] = 0U;
    }
    const volatile uint8_t *rvp = (const volatile uint8_t *)buf;
    uint32_t acc = 0U;
    for (uint32_t i = 0U; i < len; ++i) {
        acc |= (uint32_t)rvp[i];
    }
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : "+r"(acc) : "r"(buf) : "memory");
#else
    (void)acc;
#endif
}

_Static_assert(
    MBCRYPTO_RFC6979_MAX_RETRY_IDX == MBCRYPTO_RFC6979_MAX_RETRIES &&
    MBCRYPTO_RFC6979_MAX_RETRY_IDX <= (UINT32_MAX - 1U - MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS) &&
    (MBCRYPTO_RFC6979_MAX_RETRY_IDX + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS) <=
        MBCRYPTO_RFC6979_MAX_DRBG_STEPS,
    "RFC 6979 fixed CT window must not overflow uint32_t and must fit within MBCRYPTO_RFC6979_MAX_DRBG_STEPS");

static int mbcrypto_is_supported_curve_order_be32(const uint8_t order_be32[32]);
static uint32_t mbcrypto_curve_id_for_order_be32(const uint8_t order_be32[32]);

static inline uint64_t ct_sbb_u64_borrow_only(
    uint64_t a, uint64_t b, uint64_t borrow_in)
{
    uint64_t d1 = a - b;
    uint64_t b1 = ((~a & b) | ((~(a ^ b)) & d1)) >> 63;
    uint64_t d2 = d1 - borrow_in;
    uint64_t b2 = ((~d1 & borrow_in) | ((~(d1 ^ borrow_in)) & d2)) >> 63;
    return b1 | b2;
}

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
void mbcrypto_rfc6979_select_candidate_ct(
    uint8_t k_out[32],
    const uint8_t cand_v[32],
    const uint64_t order[4],
    uint32_t retry_idx,
    uint32_t *accepted,
    uint64_t *found_mask)
{
    /* Load 32-byte big-endian candidate V into 4 little-endian U256 limbs in
     * scalar registers (no local stack arrays -> zero stack-canary branches and
     * zero stack spills of secret candidate limbs). */
    uint64_t c0 = load_be64(cand_v + 24U);
    uint64_t c1 = load_be64(cand_v + 16U);
    uint64_t c2 = load_be64(cand_v +  8U);
    uint64_t c3 = load_be64(cand_v +  0U);

    uint64_t nz_acc = c0 | c1 | c2 | c3;
    uint64_t is_nz = (nz_acc | (0ULL - nz_acc)) >> 63;

    uint64_t borrow = 0ULL;
    borrow = ct_sbb_u64_borrow_only(c0, order[0], borrow);
    borrow = ct_sbb_u64_borrow_only(c1, order[1], borrow);
    borrow = ct_sbb_u64_borrow_only(c2, order[2], borrow);
    borrow = ct_sbb_u64_borrow_only(c3, order[3], borrow);

    uint64_t valid = mbcrypto_ct_value_barrier_u64(is_nz & borrow);

    uint64_t acc_xor = (uint64_t)(*accepted) ^ (uint64_t)retry_idx;
    uint64_t eq_retry = mbcrypto_ct_value_barrier_u64(
        1ULL ^ (((acc_xor | (0ULL - acc_xor)) >> 63) & 1ULL));
    uint64_t not_found = mbcrypto_ct_value_barrier_u64(
        1ULL ^ (*found_mask & 1ULL));
    uint64_t take = mbcrypto_ct_value_barrier_u64(valid & eq_retry & not_found);
    uint64_t take_mask = mbcrypto_ct_value_barrier_u64(0ULL - take);
    uint64_t keep_mask = mbcrypto_ct_value_barrier_u64(~take_mask);

    /* Straight-line 4 x 8-byte masked selection into k_out (zero loops, zero branches). */
    uint64_t k3 = load_be64(k_out +  0U);
    uint64_t k2 = load_be64(k_out +  8U);
    uint64_t k1 = load_be64(k_out + 16U);
    uint64_t k0 = load_be64(k_out + 24U);

    store_be64(k_out +  0U, (k3 & keep_mask) | (c3 & take_mask));
    store_be64(k_out +  8U, (k2 & keep_mask) | (c2 & take_mask));
    store_be64(k_out + 16U, (k1 & keep_mask) | (c1 & take_mask));
    store_be64(k_out + 24U, (k0 & keep_mask) | (c0 & take_mask));

    *found_mask |= take;
    *accepted += (uint32_t)valid;
}

static mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain_impl(
    uint32_t domain,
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
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if ((alloc_flags & ~MBCRYPTO_ALLOC_STRICT_GUARDED) != 0U) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
    }
    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
    }
    if (mbcrypto_region_is_forked(view.region) || mbcrypto_region_is_forked(&g_vault_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    /* Restrict order_be32 strictly to the supported 256-bit curve orders
     * (secp256k1 and P-256) to close arbitrary chosen-order oracles (SF-01).
     * Both orders satisfy order > 2^255 so bits2octets needs at most 1 sub. */
    if (!mbcrypto_is_supported_curve_order_be32(order_be32)) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_ORDER);
    }
    uint32_t derived_curve_id = mbcrypto_curve_id_for_order_be32(order_be32);
    if (derived_curve_id == 0U) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_ORDER);
    }

    uint64_t order[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    load_u256_be_to_le4(order_be32, order);

    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;
    uint64_t d_gen_epoch = 0ULL;
    mbcrypto_status_t ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);

    /* Read 32-byte private key directly from guarded secret/vault arena into
     * mlocked sf_sign_workspace_t (zero thread-stack copies of d/K/V/k). */
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    int dom_ok = mbcrypto_secret_domain_ensure_init_locked(domain, &view);
    int vlt_ok = dom_ok ? mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL) : 0;
    if (!dom_ok || !vlt_ok) {
        uint32_t detail = mbcrypto_region_is_forked(view.region) ||
                          mbcrypto_region_is_forked(&g_vault_region)
            ? MBCRYPTO_DETAIL_FORKED_CHILD
            : mbcrypto_arena_init_failure_detail(!dom_ok ? view.region : &g_vault_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    {
        uint32_t idx = 0U;
        mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(&view, domain, secret_handle, &idx);
        if (st.code != MBCRYPTO_OK) {
            pthread_mutex_unlock(&g_secret_mu);
            return st;
        }
        if (view.slots[idx].len != 32U) {
            pthread_mutex_unlock(&g_secret_mu);
            return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
        }
        if (view.slots[idx].curve_id != 0U && view.slots[idx].curve_id != derived_curve_id) {
            pthread_mutex_unlock(&g_secret_mu);
            return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
        }
        if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
            pthread_mutex_unlock(&g_secret_mu);
            return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
        }
        d_gen_epoch = view.slots[idx].gen_epoch;
        memcpy(ws->phase.drbg.x_be, mbcrypto_secret_slot_ptr_from_view(&view, idx), 32U);
        load_u256_be_to_le4(ws->phase.drbg.x_be, ws->d);
        g_secret_read_count += 1ULL;
        g_secret_in_flight  += 1U;
    }
    pthread_mutex_unlock(&g_secret_mu);

    /* Validate 1 <= x < order in constant time inside mlocked workspace. */
    if ((ct_u256_is_nonzero(ws->d) & ct_sub_u256(ws->tmp, ws->d, order)) != 1ULL) {
        ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
        goto cleanup;
    }

    /* RFC 6979 Sec 2.3.4: h1 = bits2octets(digest32) mod order */
    ct_bits2octets_mod_order(ws->phase.drbg.h1, digest32, order);

    /* RFC 6979 Sec 3.2 steps b..g strictly inside guarded mlocked workspace */
    memset(ws->phase.drbg.V, 0x01, 32U);
    memset(ws->phase.drbg.K, 0x00, 32U);
    {
        const uint8_t marker0 = 0x00U;
        const uint8_t marker1 = 0x01U;

        /* Step d & e */
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, &marker0, 1U,
            ws->phase.drbg.x_be, 32U, ws->phase.drbg.h1, 32U,
            ws->phase.drbg.K);
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
            ws->phase.drbg.V);

        /* Step f & g */
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, &marker1, 1U,
            ws->phase.drbg.x_be, 32U, ws->phase.drbg.h1, 32U,
            ws->phase.drbg.K);
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
            ws->phase.drbg.V);

        /* Step h: pure public fixed-iteration constant-time DRBG schedule (SF-01). */
        ws->phase.drbg.accepted   = 0U;
        ws->phase.drbg.found_mask = 0ULL;
        const uint32_t fixed_steps =
            retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;

        for (uint32_t step = 0U; step < fixed_steps; ++step) {
            mbcrypto_hmac_sha256_k32_ws(
                &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
                ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
                ws->phase.drbg.V);
            mbcrypto_rfc6979_select_candidate_ct(
                ws->phase.drbg.k_be, ws->phase.drbg.V, order, retry_idx,
                &ws->phase.drbg.accepted, &ws->phase.drbg.found_mask);
            /* Step h.3: K = HMAC(K, V || 0x00); V = HMAC(K, V) */
            mbcrypto_hmac_sha256_k32_ws(
                &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
                ws->phase.drbg.V, 32U, &marker0, 1U, NULL, 0U, NULL, 0U,
                ws->phase.drbg.K);
            mbcrypto_hmac_sha256_k32_ws(
                &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
                ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
                ws->phase.drbg.V);
        }

        int found = (mbcrypto_ct_value_barrier_u64(ws->phase.drbg.found_mask) != 0ULL) ? 1 : 0;
        if (!found) {
            ret = make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
            goto cleanup;
        }
    }

    /* Allocate and populate winning k directly from guarded workspace into domain arena,
     * binding it to (secret_handle, d_gen_epoch, derived_curve_id, retry_idx, digest32)
     * so every signing surface enforces live-key & single-use RFC 6979 binding (V032-H-014). */
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
        goto cleanup;
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        ret = make_status(MBCRYPTO_ERR_INTERNAL, detail);
        goto cleanup;
    }
    {
        uint32_t d_live_idx = 0U;
        mbcrypto_status_t d_st = mbcrypto_secret_resolve_live_locked(
            &view, domain, secret_handle, &d_live_idx);
        if (d_st.code != MBCRYPTO_OK) {
            pthread_mutex_unlock(&g_secret_mu);
            ret = d_st;
            goto cleanup;
        }
        if (view.slots[d_live_idx].gen_epoch != d_gen_epoch) {
            pthread_mutex_unlock(&g_secret_mu);
            ret = make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
            goto cleanup;
        }
        mbcrypto_handle_t k_handle = 0ULL;
        mbcrypto_status_t st = mbcrypto_secret_alloc_in_view_locked(
            &view, domain, 32U, alloc_flags, &k_handle, NULL);
        if (st.code != MBCRYPTO_OK) {
            pthread_mutex_unlock(&g_secret_mu);
            ret = st;
            goto cleanup;
        }
        uint32_t k_idx = 0U;
        st = mbcrypto_secret_resolve_live_locked(&view, domain, k_handle, &k_idx);
        if (st.code != MBCRYPTO_OK) {
            pthread_mutex_unlock(&g_secret_mu);
            ret = st;
            goto cleanup;
        }
        uint8_t *k_mem = mbcrypto_secret_slot_ptr_from_view(&view, k_idx);
        mbcrypto_secure_zero(k_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN);
        memcpy(k_mem, ws->phase.drbg.k_be, 32U);
        secret_arena_slot_t *k_slot = &view.slots[k_idx];
        k_slot->rfc6979_bound    = 1U;
        k_slot->rfc6979_consumed = 0U;
        k_slot->bound_curve_id   = derived_curve_id;
        k_slot->bound_retry_idx  = retry_idx;
        k_slot->bound_d_token    = secret_handle;
        k_slot->bound_d_gen      = d_gen_epoch;
        memcpy(k_slot->bound_digest32, digest32, 32U);
        *out_k_handle = k_handle;
        ret = make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
    }
    pthread_mutex_unlock(&g_secret_mu);

cleanup:
    mbcrypto_wipe_u64_array(order, 4U);
    if (!mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0)) {
        if (*out_k_handle != 0ULL) {
            (void)mbcrypto_secret_wipe_free_domain(domain, *out_k_handle);
            *out_k_handle = 0ULL;
        }
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    return ret;
}

mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain(
    uint32_t domain,
    mbcrypto_handle_t secret_handle,
    const uint8_t digest32[32],
    const uint8_t order_be32[32],
    uint32_t retry_idx,
    uint32_t alloc_flags,
    mbcrypto_handle_t *out_k_handle)
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_k_handle != NULL) {
            *out_k_handle = 0ULL;
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = mbcrypto_rfc6979_sha256_derive_k_domain_impl(
        domain, secret_handle, digest32, order_be32, retry_idx, alloc_flags, out_k_handle);
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (st.code == MBCRYPTO_OK && out_k_handle != NULL && *out_k_handle != 0ULL) {
            (void)mbcrypto_secret_wipe_free_domain(domain, *out_k_handle);
        }
        if (out_k_handle != NULL) {
            *out_k_handle = 0ULL;
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k(
    mbcrypto_handle_t secret_handle,
    const uint8_t digest32[32],
    const uint8_t order_be32[32],
    uint32_t retry_idx,
    uint32_t alloc_flags,
    mbcrypto_handle_t *out_k_handle)
{
    return mbcrypto_rfc6979_sha256_derive_k_domain(
        MBCRYPTO_DOMAIN_GENERAL,
        secret_handle,
        digest32,
        order_be32,
        retry_idx,
        alloc_flags,
        out_k_handle);
}

/* -------------------------------------------------------------------------- */
/* Constant-Time C11 Guarded Arena ECDSA Scalar Signing (secp256k1 & P-256)   */
/* s = k^(-1) * (z + r * d) mod n via Montgomery + Fermat k^(n-2) mod n       */
/* -------------------------------------------------------------------------- */

typedef struct {
    uint64_t n[4];
    uint64_t n_minus_2[4];
    uint64_t half_n[4];
    uint64_t r_mod_n[4];
    uint64_t r2_mod_n[4];
    uint64_t n0_prime;
    uint8_t  order_be32[32];
} mbcrypto_curve_order_t;

static const mbcrypto_curve_order_t CURVE_ORDER_SECP256K1 = {
    { 0xBFD25E8CD0364141ULL, 0xBAAEDCE6AF48A03BULL, 0xFFFFFFFFFFFFFFFEULL, 0xFFFFFFFFFFFFFFFFULL },
    { 0xBFD25E8CD036413FULL, 0xBAAEDCE6AF48A03BULL, 0xFFFFFFFFFFFFFFFEULL, 0xFFFFFFFFFFFFFFFFULL },
    { 0xDFE92F46681B20A0ULL, 0x5D576E7357A4501DULL, 0xFFFFFFFFFFFFFFFFULL, 0x7FFFFFFFFFFFFFFFULL },
    { 0x402DA1732FC9BEBFULL, 0x4551231950B75FC4ULL, 0x0000000000000001ULL, 0x0000000000000000ULL },
    { 0x896CF21467D7D140ULL, 0x741496C20E7CF878ULL, 0xE697F5E45BCD07C6ULL, 0x9D671CD581C69BC5ULL },
    0x4B0DFF665588B13FULL,
    {
        0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU,
        0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFEU,
        0xBAU, 0xAEU, 0xDCU, 0xE6U, 0xAFU, 0x48U, 0xA0U, 0x3BU,
        0xBFU, 0xD2U, 0x5EU, 0x8CU, 0xD0U, 0x36U, 0x41U, 0x41U
    }
};

static const mbcrypto_curve_order_t CURVE_ORDER_P256 = {
    { 0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E84ULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL },
    { 0xF3B9CAC2FC63254FULL, 0xBCE6FAADA7179E84ULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL },
    { 0x79DCE5617E3192A8ULL, 0xDE737D56D38BCF42ULL, 0x7FFFFFFFFFFFFFFFULL, 0x7FFFFFFF80000000ULL },
    { 0x0C46353D039CDAAFULL, 0x4319055258E8617BULL, 0x0000000000000000ULL, 0x00000000FFFFFFFFULL },
    { 0x83244C95BE79EEA2ULL, 0x4699799C49BD6FA6ULL, 0x2845B2392B6BEC59ULL, 0x66E12D94F3D95620ULL },
    0xCCD1C8AAEE00BC4FULL,
    {
        0xFFU, 0xFFU, 0xFFU, 0xFFU, 0x00U, 0x00U, 0x00U, 0x00U,
        0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU, 0xFFU,
        0xBCU, 0xE6U, 0xFAU, 0xADU, 0xA7U, 0x17U, 0x9EU, 0x84U,
        0xF3U, 0xB9U, 0xCAU, 0xC2U, 0xFCU, 0x63U, 0x25U, 0x51U
    }
};

static int mbcrypto_is_supported_curve_order_be32(const uint8_t order_be32[32]) {
    if (order_be32 == NULL) {
        return 0;
    }
    int eq_secp = mbcrypto_ct_equal32(order_be32, CURVE_ORDER_SECP256K1.order_be32);
    int eq_p256 = mbcrypto_ct_equal32(order_be32, CURVE_ORDER_P256.order_be32);
    return (eq_secp | eq_p256) != 0 ? 1 : 0;
}

static uint32_t mbcrypto_curve_id_for_order_be32(const uint8_t order_be32[32]) {
    if (order_be32 == NULL) {
        return 0U;
    }
    if (mbcrypto_ct_equal32(order_be32, CURVE_ORDER_SECP256K1.order_be32) == 1) {
        return MBCRYPTO_CURVE_SECP256K1;
    }
    if (mbcrypto_ct_equal32(order_be32, CURVE_ORDER_P256.order_be32) == 1) {
        return MBCRYPTO_CURVE_P256;
    }
    return 0U;
}

static const mbcrypto_curve_order_t *mbcrypto_curve_order_for_id(uint32_t curve_id) {
    if (curve_id == MBCRYPTO_CURVE_SECP256K1) {
        return &CURVE_ORDER_SECP256K1;
    }
    if (curve_id == MBCRYPTO_CURVE_P256) {
        return &CURVE_ORDER_P256;
    }
    return NULL;
}

static inline uint64_t ct_adc_u64(
    uint64_t a, uint64_t b, uint64_t carry_in, uint64_t *out)
{
    uint64_t s1 = a + b;
    uint64_t c1 = ((a & b) | ((a | b) & ~s1)) >> 63;
    uint64_t s2 = s1 + carry_in;
    uint64_t c2 = ((s1 & carry_in) | ((s1 | carry_in) & ~s2)) >> 63;
    *out = s2;
    return c1 | c2;
}

#if !defined(__SIZEOF_INT128__) || defined(__CPROVER__) || defined(CPROVER)
/* Constant-time 64x64 -> 128-bit unsigned multiply fallback for toolchains
 * without __int128 or CBMC harnesses. */
static inline void ct_mul64_full(uint64_t a, uint64_t b, uint64_t *hi, uint64_t *lo) {
#if defined(__SIZEOF_INT128__)
    __extension__ unsigned __int128 p = (unsigned __int128)a * (unsigned __int128)b;
    *lo = (uint64_t)p;
    *hi = (uint64_t)(p >> 64);
#else
    uint64_t a_lo = (uint32_t)a;
    uint64_t a_hi = a >> 32;
    uint64_t b_lo = (uint32_t)b;
    uint64_t b_hi = b >> 32;

    uint64_t p0 = a_lo * b_lo;
    uint64_t p1 = a_lo * b_hi;
    uint64_t p2 = a_hi * b_lo;
    uint64_t p3 = a_hi * b_hi;

    uint64_t mid = (p0 >> 32) + (uint32_t)p1 + (uint32_t)p2;
    *lo = (p0 & 0xFFFFFFFFULL) | (mid << 32);
    *hi = p3 + (p1 >> 32) + (p2 >> 32) + (mid >> 32);
#endif
}
#endif

/* Constant-time modular addition: out = (a + b) mod n, for 0 <= a, b < n < 2^256.
 * Uses workspace-backed scratch sum[4] and diff[4] (zero stack arrays, R1-02). */
static void ct_mod_add_u256_ws(
    uint64_t out[4],
    const uint64_t a[4],
    const uint64_t b[4],
    const uint64_t n[4],
    uint64_t sum[4],
    uint64_t diff[4])
{
    uint64_t carry = 0ULL;
    carry = ct_adc_u64(a[0], b[0], carry, &sum[0]);
    carry = ct_adc_u64(a[1], b[1], carry, &sum[1]);
    carry = ct_adc_u64(a[2], b[2], carry, &sum[2]);
    carry = ct_adc_u64(a[3], b[3], carry, &sum[3]);

    uint64_t borrow = ct_sub_u256(diff, sum, n);
    uint64_t need_sub = carry | (1ULL - borrow);
    uint64_t mask = mbcrypto_ct_value_barrier_u64(0ULL - need_sub);
    uint64_t keep = mbcrypto_ct_value_barrier_u64(~mask);
    out[0] = (sum[0] & keep) | (diff[0] & mask);
    out[1] = (sum[1] & keep) | (diff[1] & mask);
    out[2] = (sum[2] & keep) | (diff[2] & mask);
    out[3] = (sum[3] & keep) | (diff[3] & mask);

    volatile uint64_t *vs = (volatile uint64_t *)sum;
    volatile uint64_t *vd = (volatile uint64_t *)diff;
    vs[0] = 0ULL; vs[1] = 0ULL; vs[2] = 0ULL; vs[3] = 0ULL;
    vd[0] = 0ULL; vd[1] = 0ULL; vd[2] = 0ULL; vd[3] = 0ULL;
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(sum), "r"(diff) : "memory");
#endif
}

#if defined(__CPROVER__) || defined(CPROVER)
/* CBMC harness_mbcrypto_sf01 bridge delegating directly to workspace-backed ct_mod_add_u256_ws. */
static void ct_mod_add_u256(
    uint64_t out[4],
    const uint64_t a[4],
    const uint64_t b[4],
    const uint64_t n[4])
{
    uint64_t sum_ws[4];
    uint64_t diff_ws[4];
    ct_mod_add_u256_ws(out, a, b, n, sum_ws, diff_ws);
}
#endif

/* Constant-time modular subtraction: out = (a - b) mod n, for 0 <= a, b < n < 2^256.
 * Uses workspace-backed scratch diff[4] and sum[4] (zero stack arrays, R1-02). */
static void ct_mod_sub_u256_ws(
    uint64_t out[4],
    const uint64_t a[4],
    const uint64_t b[4],
    const uint64_t n[4],
    uint64_t diff[4],
    uint64_t sum[4])
{
    uint64_t borrow = ct_sub_u256(diff, a, b);
    uint64_t carry = 0ULL;
    carry = ct_adc_u64(diff[0], n[0], carry, &sum[0]);
    carry = ct_adc_u64(diff[1], n[1], carry, &sum[1]);
    carry = ct_adc_u64(diff[2], n[2], carry, &sum[2]);
    (void)ct_adc_u64(diff[3], n[3], carry, &sum[3]);

    uint64_t mask = mbcrypto_ct_value_barrier_u64(0ULL - borrow);
    uint64_t keep = mbcrypto_ct_value_barrier_u64(~mask);
    out[0] = (diff[0] & keep) | (sum[0] & mask);
    out[1] = (diff[1] & keep) | (sum[1] & mask);
    out[2] = (diff[2] & keep) | (sum[2] & mask);
    out[3] = (diff[3] & keep) | (sum[3] & mask);

    volatile uint64_t *vd = (volatile uint64_t *)diff;
    volatile uint64_t *vs = (volatile uint64_t *)sum;
    vd[0] = 0ULL; vd[1] = 0ULL; vd[2] = 0ULL; vd[3] = 0ULL;
    vs[0] = 0ULL; vs[1] = 0ULL; vs[2] = 0ULL; vs[3] = 0ULL;
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(diff), "r"(sum) : "memory");
#endif
}

/* Constant-time CIOS Montgomery multiplication: out = a * b * R^(-1) mod mod.
 * Strictly straight-line, zero conditional branches, zero divisions, zero stack
 * arrays (t[5] and diff[4] reside in mlocked sf_sign_workspace_t; R1-02).
 * Safe when out aliases a and/or b. Inline volatile wipes t and diff before return. */
#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE void mbcrypto_ct_mont_mul_mod_u256_ws(
    uint64_t out[4],
    const uint64_t a[4],
    const uint64_t b[4],
    const uint64_t mod[4],
    uint64_t n0_prime,
    uint64_t t[5],
    uint64_t diff[4])
{
    /* Keep all transient Montgomery limbs in caller-owned workspace t[5] via
     * volatile stores/loads and perform the final conditional subtraction in
     * registers so neither GCC nor Clang spills secret values to stack slots
     * or reloads the 7th stack-passed parameter on x86-64 (SFC-023). */
    (void)diff;
    volatile uint64_t *vt = (volatile uint64_t *)t;
    vt[0] = 0ULL; vt[1] = 0ULL; vt[2] = 0ULL; vt[3] = 0ULL; vt[4] = 0ULL;

#if defined(__SIZEOF_INT128__) && !defined(__CPROVER__) && !defined(CPROVER)
#define SF_CIOS_MUL_ADD_LIMB(AI, BJ, TJ_IDX)                                \
    do {                                                                    \
        __extension__ unsigned __int128 acc_ =                              \
            (unsigned __int128)(AI) * (unsigned __int128)(BJ) +             \
            (unsigned __int128)vt[(TJ_IDX)] +                               \
            (unsigned __int128)carry;                                       \
        vt[(TJ_IDX)] = (uint64_t)acc_;                                      \
        carry = (uint64_t)(acc_ >> 64);                                     \
    } while (0)

#define SF_CIOS_RED_LIMB(MVAL, MODJ, J_IDX)                                 \
    do {                                                                    \
        __extension__ unsigned __int128 acc_ =                              \
            (unsigned __int128)(MVAL) * (unsigned __int128)(MODJ) +         \
            (unsigned __int128)vt[(J_IDX)] +                                \
            (unsigned __int128)carry;                                       \
        vt[(J_IDX) - 1U] = (uint64_t)acc_;                                  \
        carry = (uint64_t)(acc_ >> 64);                                     \
    } while (0)

#define SF_CIOS_ROUND(AI_EXPR)                                              \
    do {                                                                    \
        uint64_t ai = (AI_EXPR);                                            \
        uint64_t carry = 0ULL;                                              \
        SF_CIOS_MUL_ADD_LIMB(ai, b[0], 0U);                                 \
        SF_CIOS_MUL_ADD_LIMB(ai, b[1], 1U);                                 \
        SF_CIOS_MUL_ADD_LIMB(ai, b[2], 2U);                                 \
        SF_CIOS_MUL_ADD_LIMB(ai, b[3], 3U);                                 \
        __extension__ unsigned __int128 top1_ =                             \
            (unsigned __int128)vt[4] + (unsigned __int128)carry;            \
        vt[4] = (uint64_t)top1_;                                            \
        uint64_t extra = (uint64_t)(top1_ >> 64);                           \
        uint64_t m = vt[0] * n0_prime;                                      \
        __extension__ unsigned __int128 acc0_ =                             \
            (unsigned __int128)m * (unsigned __int128)mod[0] +              \
            (unsigned __int128)vt[0];                                       \
        carry = (uint64_t)(acc0_ >> 64);                                    \
        SF_CIOS_RED_LIMB(m, mod[1], 1U);                                    \
        SF_CIOS_RED_LIMB(m, mod[2], 2U);                                    \
        SF_CIOS_RED_LIMB(m, mod[3], 3U);                                    \
        __extension__ unsigned __int128 top2_ =                             \
            (unsigned __int128)vt[4] + (unsigned __int128)carry;            \
        vt[3] = (uint64_t)top2_;                                            \
        vt[4] = extra + (uint64_t)(top2_ >> 64);                            \
    } while (0)
#else
#define SF_CIOS_MUL_ADD_LIMB(AI, BJ, TJ_IDX)                      \
    do {                                                          \
        uint64_t hi_ = 0ULL, lo_ = 0ULL;                          \
        ct_mul64_full((AI), (BJ), &hi_, &lo_);                    \
        uint64_t s1_ = 0ULL, s2_ = 0ULL;                          \
        uint64_t c1_ = ct_adc_u64(vt[(TJ_IDX)], lo_, 0ULL, &s1_); \
        uint64_t c2_ = ct_adc_u64(s1_, carry, 0ULL, &s2_);        \
        vt[(TJ_IDX)] = s2_;                                       \
        carry = hi_ + c1_ + c2_;                                  \
    } while (0)

#define SF_CIOS_RED_LIMB(MVAL, MODJ, J_IDX)                       \
    do {                                                          \
        uint64_t hi_ = 0ULL, lo_ = 0ULL;                          \
        ct_mul64_full((MVAL), (MODJ), &hi_, &lo_);                \
        uint64_t s1_ = 0ULL, s2_ = 0ULL;                          \
        uint64_t c1_ = ct_adc_u64(vt[(J_IDX)], lo_, 0ULL, &s1_);  \
        uint64_t c2_ = ct_adc_u64(s1_, carry, 0ULL, &s2_);        \
        vt[(J_IDX) - 1U] = s2_;                                   \
        carry = hi_ + c1_ + c2_;                                  \
    } while (0)

#define SF_CIOS_ROUND(AI_EXPR)                                    \
    do {                                                          \
        uint64_t ai = (AI_EXPR);                                  \
        uint64_t carry = 0ULL;                                    \
        SF_CIOS_MUL_ADD_LIMB(ai, b[0], 0U);                       \
        SF_CIOS_MUL_ADD_LIMB(ai, b[1], 1U);                       \
        SF_CIOS_MUL_ADD_LIMB(ai, b[2], 2U);                       \
        SF_CIOS_MUL_ADD_LIMB(ai, b[3], 3U);                       \
        uint64_t t4_s_ = 0ULL;                                    \
        uint64_t extra = ct_adc_u64(vt[4], carry, 0ULL, &t4_s_);  \
        vt[4] = t4_s_;                                            \
        uint64_t m = vt[0] * n0_prime;                            \
        uint64_t hi0 = 0ULL, lo0 = 0ULL, dummy = 0ULL;            \
        ct_mul64_full(m, mod[0], &hi0, &lo0);                     \
        uint64_t c0 = ct_adc_u64(vt[0], lo0, 0ULL, &dummy);       \
        carry = hi0 + c0;                                         \
        SF_CIOS_RED_LIMB(m, mod[1], 1U);                          \
        SF_CIOS_RED_LIMB(m, mod[2], 2U);                          \
        SF_CIOS_RED_LIMB(m, mod[3], 3U);                          \
        uint64_t s_top = 0ULL;                                    \
        uint64_t c_top2 = ct_adc_u64(vt[4], carry, 0ULL, &s_top); \
        vt[3] = s_top;                                            \
        vt[4] = extra + c_top2;                                   \
    } while (0)
#endif

    SF_CIOS_ROUND(a[0]);
    SF_CIOS_ROUND(a[1]);
    SF_CIOS_ROUND(a[2]);
    SF_CIOS_ROUND(a[3]);

#undef SF_CIOS_ROUND
#undef SF_CIOS_RED_LIMB
#undef SF_CIOS_MUL_ADD_LIMB

#if defined(__SIZEOF_INT128__) && !defined(__CPROVER__) && !defined(CPROVER)
    /* Compute final borrow of t[0..3] - mod[0..3] using only 1 live carry
     * register, then apply conditional masked subtraction t - (mod & mask)
     * directly into out[0..3] (zero live d0..d3/u0..u3 register pressure). */
    __extension__ unsigned __int128 chk0 =
        (unsigned __int128)vt[0] - (unsigned __int128)mod[0];
    uint64_t borrow = (uint64_t)(chk0 >> 127);
    __extension__ unsigned __int128 chk1 =
        (unsigned __int128)vt[1] - (unsigned __int128)mod[1] - (unsigned __int128)borrow;
    borrow = (uint64_t)(chk1 >> 127);
    __extension__ unsigned __int128 chk2 =
        (unsigned __int128)vt[2] - (unsigned __int128)mod[2] - (unsigned __int128)borrow;
    borrow = (uint64_t)(chk2 >> 127);
    __extension__ unsigned __int128 chk3 =
        (unsigned __int128)vt[3] - (unsigned __int128)mod[3] - (unsigned __int128)borrow;
    borrow = (uint64_t)(chk3 >> 127);

    uint64_t need_sub = vt[4] | (1ULL - borrow);
    uint64_t mask = mbcrypto_ct_value_barrier_u64(0ULL - need_sub);

    __extension__ unsigned __int128 res0 =
        (unsigned __int128)vt[0] - (unsigned __int128)(mod[0] & mask);
    out[0] = (uint64_t)res0;
    uint64_t bw = (uint64_t)(res0 >> 127);
    __extension__ unsigned __int128 res1 =
        (unsigned __int128)vt[1] - (unsigned __int128)(mod[1] & mask) - (unsigned __int128)bw;
    out[1] = (uint64_t)res1;
    bw = (uint64_t)(res1 >> 127);
    __extension__ unsigned __int128 res2 =
        (unsigned __int128)vt[2] - (unsigned __int128)(mod[2] & mask) - (unsigned __int128)bw;
    out[2] = (uint64_t)res2;
    bw = (uint64_t)(res2 >> 127);
    __extension__ unsigned __int128 res3 =
        (unsigned __int128)vt[3] - (unsigned __int128)(mod[3] & mask) - (unsigned __int128)bw;
    out[3] = (uint64_t)res3;

    vt[0] = 0ULL; vt[1] = 0ULL; vt[2] = 0ULL; vt[3] = 0ULL; vt[4] = 0ULL;
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(t) : "memory");
#endif
#else
    volatile uint64_t *vd = (volatile uint64_t *)diff;
    uint64_t borrow = ct_sub_u256(diff, t, mod);
    uint64_t need_sub = vt[4] | (1ULL - borrow);
    uint64_t mask = mbcrypto_ct_value_barrier_u64(0ULL - need_sub);
    uint64_t keep = mbcrypto_ct_value_barrier_u64(~mask);
    out[0] = (vt[0] & keep) | (vd[0] & mask);
    out[1] = (vt[1] & keep) | (vd[1] & mask);
    out[2] = (vt[2] & keep) | (vd[2] & mask);
    out[3] = (vt[3] & keep) | (vd[3] & mask);

    vt[0] = 0ULL; vt[1] = 0ULL; vt[2] = 0ULL; vt[3] = 0ULL; vt[4] = 0ULL;
    vd[0] = 0ULL; vd[1] = 0ULL; vd[2] = 0ULL; vd[3] = 0ULL;
#if defined(__GNUC__) || defined(__clang__)
    __asm__ __volatile__("" : : "r"(t), "r"(diff) : "memory");
#endif
#endif
}

static inline void ct_mont_mul_u256_ws(
    uint64_t out[4],
    const uint64_t a[4],
    const uint64_t b[4],
    const mbcrypto_curve_order_t *curve,
    uint64_t mont_t[5],
    uint64_t mont_diff[4])
{
    mbcrypto_ct_mont_mul_mod_u256_ws(
        out, a, b, curve->n, curve->n0_prime, mont_t, mont_diff);
}

/* -------------------------------------------------------------------------- */
/* Constant-Time 62-Bit Bernstein-Yang SafeGCD Modular Inversion (U256 mod n) */
/* Zero branches, zero divisions, zero local stack arrays, compiler-barriered */
/* -------------------------------------------------------------------------- */

#define SG62_M62 0x3FFFFFFFFFFFFFFFULL

_Static_assert(
    ((0xBFD25E8CD0364141ULL * (0ULL - 0x4B0DFF665588B13FULL)) & SG62_M62) == 1ULL,
    "secp256k1 order n * (-n0_prime) must equal 1 mod 2^62");
_Static_assert(
    ((0xF3B9CAC2FC632551ULL * (0ULL - 0xCCD1C8AAEE00BC4FULL)) & SG62_M62) == 1ULL,
    "p256 order n * (-n0_prime) must equal 1 mod 2^62");

#if defined(__SIZEOF_INT128__)
__extension__ typedef __int128 sg62_i128_t;
#else
typedef struct {
    uint64_t lo;
    int64_t  hi;
} sg62_i128_t;

static inline sg62_i128_t sg62_i128_add(sg62_i128_t a, sg62_i128_t b) {
    uint64_t lo = a.lo + b.lo;
    uint64_t carry = (lo < a.lo) ? 1ULL : 0ULL;
    sg62_i128_t r;
    r.lo = lo;
    r.hi = (int64_t)((uint64_t)a.hi + (uint64_t)b.hi + carry);
    return r;
}

static inline sg62_i128_t sg62_i128_mul(int64_t a, int64_t b) {
    uint64_t ua = (uint64_t)a;
    uint64_t ub = (uint64_t)b;
    uint64_t hi = 0ULL, lo = 0ULL;
    ct_mul64_full(ua, ub, &hi, &lo);
    uint64_t a_neg = 0ULL - (ua >> 63);
    uint64_t b_neg = 0ULL - (ub >> 63);
    hi -= (ub & a_neg);
    hi -= (ua & b_neg);
    sg62_i128_t r;
    r.lo = lo;
    r.hi = (int64_t)hi;
    return r;
}

static inline int64_t sg62_i128_lo62(sg62_i128_t x) {
    return (int64_t)(x.lo & SG62_M62);
}

static inline sg62_i128_t sg62_i128_shr62(sg62_i128_t x) {
    uint64_t uhi = (uint64_t)x.hi;
    uint64_t sign_ext = 0ULL - (uhi >> 63);
    sg62_i128_t r;
    r.lo = (x.lo >> 62) | (uhi << 2);
    r.hi = (int64_t)((uhi >> 62) | (sign_ext << 2));
    return r;
}

static inline int64_t sg62_i128_to_i64(sg62_i128_t x) {
    return (int64_t)x.lo;
}
#endif

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE int64_t mbcrypto_safegcd62_divsteps_ct(
    int64_t delta,
    uint64_t f0,
    uint64_t g0,
    uint64_t out_uvqr[4])
{
    uint64_t f = f0;
    uint64_t g = g0;
    uint64_t u = 1ULL;
    uint64_t v = 0ULL;
    uint64_t q = 0ULL;
    uint64_t r = 1ULL;

#define SG62_DIVSTEP_1()                                                      \
    do {                                                                      \
        uint64_t g_odd = g & 1ULL;                                            \
        uint64_t delta_pos = ((uint64_t)(0LL - delta)) >> 63;                 \
        uint64_t c1_m = mbcrypto_ct_value_barrier_u64(                        \
            0ULL - (delta_pos & g_odd));                                      \
        uint64_t g_m = mbcrypto_ct_value_barrier_u64(0ULL - g_odd);           \
        uint64_t nc1_m = ~c1_m;                                               \
        uint64_t m_add = g_m & nc1_m;                                         \
        uint64_t f_old = f;                                                   \
        uint64_t g_old = g;                                                   \
        uint64_t u_old = u;                                                   \
        uint64_t v_old = v;                                                   \
        uint64_t q_old = q;                                                   \
        uint64_t r_old = r;                                                   \
        delta = (int64_t)(((uint64_t)delta ^ c1_m) - c1_m) + 1LL;             \
        f = (f_old & nc1_m) | (g_old & c1_m);                                 \
        g = (g_old + (f_old & m_add) - (f_old & c1_m)) >> 1;                  \
        q = q_old + (u_old & m_add) - (u_old & c1_m);                         \
        r = r_old + (v_old & m_add) - (v_old & c1_m);                         \
        u = ((u_old & nc1_m) | (q_old & c1_m)) << 1;                          \
        v = ((v_old & nc1_m) | (r_old & c1_m)) << 1;                          \
    } while (0)

#define SG62_DIVSTEP_8()                                                      \
    do {                                                                      \
        SG62_DIVSTEP_1(); SG62_DIVSTEP_1(); SG62_DIVSTEP_1(); SG62_DIVSTEP_1(); \
        SG62_DIVSTEP_1(); SG62_DIVSTEP_1(); SG62_DIVSTEP_1(); SG62_DIVSTEP_1(); \
    } while (0)

    /* 62 straight-line constant-time divsteps (7*8 + 6 = 62): zero loops, zero branches. */
    SG62_DIVSTEP_8();
    SG62_DIVSTEP_8();
    SG62_DIVSTEP_8();
    SG62_DIVSTEP_8();
    SG62_DIVSTEP_8();
    SG62_DIVSTEP_8();
    SG62_DIVSTEP_8();
    SG62_DIVSTEP_1();
    SG62_DIVSTEP_1();
    SG62_DIVSTEP_1();
    SG62_DIVSTEP_1();
    SG62_DIVSTEP_1();
    SG62_DIVSTEP_1();

#undef SG62_DIVSTEP_8
#undef SG62_DIVSTEP_1

    out_uvqr[0] = u;
    out_uvqr[1] = v;
    out_uvqr[2] = q;
    out_uvqr[3] = r;
    return delta;
}

#if defined(__SIZEOF_INT128__)
#define SG62_LIN2_STEP(ACC, A, X, B, Y) \
    ((ACC) + (sg62_i128_t)(A) * (sg62_i128_t)(X) + (sg62_i128_t)(B) * (sg62_i128_t)(Y))
#define SG62_LIN3_STEP(ACC, A, X, B, Y, C, Z) \
    ((ACC) + (sg62_i128_t)(A) * (sg62_i128_t)(X) + (sg62_i128_t)(B) * (sg62_i128_t)(Y) + (sg62_i128_t)(C) * (sg62_i128_t)(Z))
#define SG62_ZERO128() ((sg62_i128_t)0)
#define SG62_LO62(X) ((int64_t)((uint64_t)(X) & SG62_M62))
#define SG62_SHR62(X) ((X) >> 62)
#define SG62_TO64(X) ((int64_t)(X))
#else
#define SG62_LIN2_STEP(ACC, A, X, B, Y) \
    sg62_i128_add(sg62_i128_add((ACC), sg62_i128_mul((A), (X))), sg62_i128_mul((B), (Y)))
#define SG62_LIN3_STEP(ACC, A, X, B, Y, C, Z) \
    sg62_i128_add(SG62_LIN2_STEP((ACC), (A), (X), (B), (Y)), sg62_i128_mul((C), (Z)))
#define SG62_ZERO128() ((sg62_i128_t){ 0ULL, 0LL })
#define SG62_LO62(X) sg62_i128_lo62(X)
#define SG62_SHR62(X) sg62_i128_shr62(X)
#define SG62_TO64(X) sg62_i128_to_i64(X)
#endif

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE void mbcrypto_ct_modinv_u256(
    uint64_t out[4],
    const uint64_t x[4],
    uint32_t curve_id)
{
    /* Branchlessly select modulus n and m_inv62 = (-n0_prime) mod 2^62 from curve_id. */
    uint64_t p256_diff = (uint64_t)(curve_id ^ MBCRYPTO_CURVE_P256);
    uint64_t is_p256 = mbcrypto_ct_value_barrier_u64(
        1ULL ^ (((p256_diff | (0ULL - p256_diff)) >> 63) & 1ULL));
    uint64_t p256_m = mbcrypto_ct_value_barrier_u64(0ULL - is_p256);
    uint64_t k1_m = mbcrypto_ct_value_barrier_u64(~p256_m);

    uint64_t n0 = (CURVE_ORDER_SECP256K1.n[0] & k1_m) | (CURVE_ORDER_P256.n[0] & p256_m);
    uint64_t n1 = (CURVE_ORDER_SECP256K1.n[1] & k1_m) | (CURVE_ORDER_P256.n[1] & p256_m);
    uint64_t n2 = (CURVE_ORDER_SECP256K1.n[2] & k1_m) | (CURVE_ORDER_P256.n[2] & p256_m);
    uint64_t n3 = (CURVE_ORDER_SECP256K1.n[3] & k1_m) | (CURVE_ORDER_P256.n[3] & p256_m);
    uint64_t n0p = (CURVE_ORDER_SECP256K1.n0_prime & k1_m) | (CURVE_ORDER_P256.n0_prime & p256_m);
    uint64_t m_inv62 = (0ULL - n0p) & SG62_M62;

    /* Unpack modulus M into 5 signed 62-bit limbs (mod0..mod3 in [0, 2^62), mod4 in [0, 255]). */
    int64_t mod0 = (int64_t)(n0 & SG62_M62);
    int64_t mod1 = (int64_t)(((n0 >> 62) | (n1 << 2)) & SG62_M62);
    int64_t mod2 = (int64_t)(((n1 >> 60) | (n2 << 4)) & SG62_M62);
    int64_t mod3 = (int64_t)(((n2 >> 58) | (n3 << 6)) & SG62_M62);
    int64_t mod4 = (int64_t)(n3 >> 56);

    /* Load x[0..3] before writing scratch transition matrix into out[0..3] (aliasing-safe). */
    uint64_t x0 = x[0];
    uint64_t x1 = x[1];
    uint64_t x2 = x[2];
    uint64_t x3 = x[3];

    int64_t g0 = (int64_t)(x0 & SG62_M62);
    int64_t g1 = (int64_t)(((x0 >> 62) | (x1 << 2)) & SG62_M62);
    int64_t g2 = (int64_t)(((x1 >> 60) | (x2 << 4)) & SG62_M62);
    int64_t g3 = (int64_t)(((x2 >> 58) | (x3 << 6)) & SG62_M62);
    int64_t g4 = (int64_t)(x3 >> 56);

    int64_t f0 = mod0, f1 = mod1, f2 = mod2, f3 = mod3, f4 = mod4;
    int64_t d0 = 0LL,  d1 = 0LL,  d2 = 0LL,  d3 = 0LL,  d4 = 0LL;
    int64_t e0 = 1LL,  e1 = 0LL,  e2 = 0LL,  e3 = 0LL,  e4 = 0LL;
    int64_t delta = 1LL;

#define SG62_BATCH_FULL()                                                     \
    do {                                                                      \
        delta = mbcrypto_safegcd62_divsteps_ct(                               \
            delta, (uint64_t)f0, (uint64_t)g0, out);                          \
        int64_t u = (int64_t)out[0];                                          \
        int64_t v = (int64_t)out[1];                                          \
        int64_t q = (int64_t)out[2];                                          \
        int64_t r = (int64_t)out[3];                                          \
                                                                              \
        /* Update (d, e) mod M keeping d, e in (-2M, M). */                   \
        uint64_t sd_b = mbcrypto_ct_value_barrier_u64(((uint64_t)d4) >> 63);  \
        uint64_t sd_m = mbcrypto_ct_value_barrier_u64(0ULL - sd_b);           \
        uint64_t se_b = mbcrypto_ct_value_barrier_u64(((uint64_t)e4) >> 63);  \
        uint64_t se_m = mbcrypto_ct_value_barrier_u64(0ULL - se_b);           \
                                                                              \
        int64_t md_init = (int64_t)((uint64_t)u & sd_m) +                     \
                          (int64_t)((uint64_t)v & se_m);                      \
        int64_t me_init = (int64_t)((uint64_t)q & sd_m) +                     \
                          (int64_t)((uint64_t)r & se_m);                      \
                                                                              \
        uint64_t d_delta = ((((uint64_t)u * (uint64_t)d0 +                    \
                              (uint64_t)v * (uint64_t)e0) * m_inv62) +        \
                            (uint64_t)md_init) & SG62_M62;                    \
        uint64_t e_delta = ((((uint64_t)q * (uint64_t)d0 +                    \
                              (uint64_t)r * (uint64_t)e0) * m_inv62) +        \
                            (uint64_t)me_init) & SG62_M62;                    \
        int64_t md = md_init - (int64_t)d_delta;                              \
        int64_t me = me_init - (int64_t)e_delta;                              \
                                                                              \
        sg62_i128_t cd = SG62_LIN3_STEP(SG62_ZERO128(), u, d0, v, e0, md, mod0); \
        cd = SG62_SHR62(cd);                                                  \
        cd = SG62_LIN3_STEP(cd, u, d1, v, e1, md, mod1);                      \
        int64_t nd0 = SG62_LO62(cd); cd = SG62_SHR62(cd);                     \
        cd = SG62_LIN3_STEP(cd, u, d2, v, e2, md, mod2);                      \
        int64_t nd1 = SG62_LO62(cd); cd = SG62_SHR62(cd);                     \
        cd = SG62_LIN3_STEP(cd, u, d3, v, e3, md, mod3);                      \
        int64_t nd2 = SG62_LO62(cd); cd = SG62_SHR62(cd);                     \
        cd = SG62_LIN3_STEP(cd, u, d4, v, e4, md, mod4);                      \
        int64_t nd3 = SG62_LO62(cd); cd = SG62_SHR62(cd);                     \
        int64_t nd4 = SG62_TO64(cd);                                          \
                                                                              \
        sg62_i128_t ce = SG62_LIN3_STEP(SG62_ZERO128(), q, d0, r, e0, me, mod0); \
        ce = SG62_SHR62(ce);                                                  \
        ce = SG62_LIN3_STEP(ce, q, d1, r, e1, me, mod1);                      \
        int64_t ne0 = SG62_LO62(ce); ce = SG62_SHR62(ce);                     \
        ce = SG62_LIN3_STEP(ce, q, d2, r, e2, me, mod2);                      \
        int64_t ne1 = SG62_LO62(ce); ce = SG62_SHR62(ce);                     \
        ce = SG62_LIN3_STEP(ce, q, d3, r, e3, me, mod3);                      \
        int64_t ne2 = SG62_LO62(ce); ce = SG62_SHR62(ce);                     \
        ce = SG62_LIN3_STEP(ce, q, d4, r, e4, me, mod4);                      \
        int64_t ne3 = SG62_LO62(ce); ce = SG62_SHR62(ce);                     \
        int64_t ne4 = SG62_TO64(ce);                                          \
                                                                              \
        d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;                     \
        e0 = ne0; e1 = ne1; e2 = ne2; e3 = ne3; e4 = ne4;                     \
                                                                              \
        /* Update (f, g) = ((u*f + v*g)/2^62, (q*f + r*g)/2^62). */           \
        sg62_i128_t cf = SG62_LIN2_STEP(SG62_ZERO128(), u, f0, v, g0);        \
        cf = SG62_SHR62(cf);                                                  \
        cf = SG62_LIN2_STEP(cf, u, f1, v, g1);                                \
        int64_t nf0 = SG62_LO62(cf); cf = SG62_SHR62(cf);                     \
        cf = SG62_LIN2_STEP(cf, u, f2, v, g2);                                \
        int64_t nf1 = SG62_LO62(cf); cf = SG62_SHR62(cf);                     \
        cf = SG62_LIN2_STEP(cf, u, f3, v, g3);                                \
        int64_t nf2 = SG62_LO62(cf); cf = SG62_SHR62(cf);                     \
        cf = SG62_LIN2_STEP(cf, u, f4, v, g4);                                \
        int64_t nf3 = SG62_LO62(cf); cf = SG62_SHR62(cf);                     \
        int64_t nf4 = SG62_TO64(cf);                                          \
                                                                              \
        sg62_i128_t cg = SG62_LIN2_STEP(SG62_ZERO128(), q, f0, r, g0);        \
        cg = SG62_SHR62(cg);                                                  \
        cg = SG62_LIN2_STEP(cg, q, f1, r, g1);                                \
        int64_t ng0 = SG62_LO62(cg); cg = SG62_SHR62(cg);                     \
        cg = SG62_LIN2_STEP(cg, q, f2, r, g2);                                \
        int64_t ng1 = SG62_LO62(cg); cg = SG62_SHR62(cg);                     \
        cg = SG62_LIN2_STEP(cg, q, f3, r, g3);                                \
        int64_t ng2 = SG62_LO62(cg); cg = SG62_SHR62(cg);                     \
        cg = SG62_LIN2_STEP(cg, q, f4, r, g4);                                \
        int64_t ng3 = SG62_LO62(cg); cg = SG62_SHR62(cg);                     \
        int64_t ng4 = SG62_TO64(cg);                                          \
                                                                              \
        f0 = nf0; f1 = nf1; f2 = nf2; f3 = nf3; f4 = nf4;                     \
        g0 = ng0; g1 = ng1; g2 = ng2; g3 = ng3; g4 = ng4;                     \
    } while (0)

    /* 11 full batches (682 divsteps) + 1 final batch (62 divsteps) = 744 >= 741 proven bound. */
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();
    SG62_BATCH_FULL();

    /* Final 12th batch: only d and f are needed (g is guaranteed 0 after 741 divsteps). */
    {
        delta = mbcrypto_safegcd62_divsteps_ct(
            delta, (uint64_t)f0, (uint64_t)g0, out);
        int64_t u = (int64_t)out[0];
        int64_t v = (int64_t)out[1];

        uint64_t sd_b = mbcrypto_ct_value_barrier_u64(((uint64_t)d4) >> 63);
        uint64_t sd_m = mbcrypto_ct_value_barrier_u64(0ULL - sd_b);
        uint64_t se_b = mbcrypto_ct_value_barrier_u64(((uint64_t)e4) >> 63);
        uint64_t se_m = mbcrypto_ct_value_barrier_u64(0ULL - se_b);

        int64_t md_init = (int64_t)((uint64_t)u & sd_m) +
                          (int64_t)((uint64_t)v & se_m);
        uint64_t d_delta = ((((uint64_t)u * (uint64_t)d0 +
                              (uint64_t)v * (uint64_t)e0) * m_inv62) +
                            (uint64_t)md_init) & SG62_M62;
        int64_t md = md_init - (int64_t)d_delta;

        sg62_i128_t cd = SG62_LIN3_STEP(SG62_ZERO128(), u, d0, v, e0, md, mod0);
        cd = SG62_SHR62(cd);
        cd = SG62_LIN3_STEP(cd, u, d1, v, e1, md, mod1);
        int64_t nd0 = SG62_LO62(cd); cd = SG62_SHR62(cd);
        cd = SG62_LIN3_STEP(cd, u, d2, v, e2, md, mod2);
        int64_t nd1 = SG62_LO62(cd); cd = SG62_SHR62(cd);
        cd = SG62_LIN3_STEP(cd, u, d3, v, e3, md, mod3);
        int64_t nd2 = SG62_LO62(cd); cd = SG62_SHR62(cd);
        cd = SG62_LIN3_STEP(cd, u, d4, v, e4, md, mod4);
        int64_t nd3 = SG62_LO62(cd); cd = SG62_SHR62(cd);
        int64_t nd4 = SG62_TO64(cd);

        sg62_i128_t cf = SG62_LIN2_STEP(SG62_ZERO128(), u, f0, v, g0);
        cf = SG62_SHR62(cf);
        cf = SG62_LIN2_STEP(cf, u, f1, v, g1);
        cf = SG62_SHR62(cf);
        cf = SG62_LIN2_STEP(cf, u, f2, v, g2);
        cf = SG62_SHR62(cf);
        cf = SG62_LIN2_STEP(cf, u, f3, v, g3);
        cf = SG62_SHR62(cf);
        cf = SG62_LIN2_STEP(cf, u, f4, v, g4);
        cf = SG62_SHR62(cf);
        f4 = SG62_TO64(cf);

        d0 = nd0; d1 = nd1; d2 = nd2; d3 = nd3; d4 = nd4;
    }

#undef SG62_BATCH_FULL
#undef SG62_LIN2_STEP
#undef SG62_LIN3_STEP
#undef SG62_ZERO128
#undef SG62_LO62
#undef SG62_SHR62
#undef SG62_TO64

    /* Normalize d in (-2M, M) with sign of f in {-1, +1} into canonical [0, M):
     *   1. If d < 0: d += M          => d in (-M, M)
     *   2. If f < 0: d = -d          => d in (-M, M) with d * x == +1 mod M
     *   3. If d < 0: d += M          => d in [0, M)
     */
    {
        uint64_t m1 = mbcrypto_ct_value_barrier_u64(
            0ULL - mbcrypto_ct_value_barrier_u64(((uint64_t)d4) >> 63));
        uint64_t c = (uint64_t)d0 + ((uint64_t)mod0 & m1);
        d0 = (int64_t)(c & SG62_M62); c >>= 62;
        c += (uint64_t)d1 + ((uint64_t)mod1 & m1);
        d1 = (int64_t)(c & SG62_M62); c >>= 62;
        c += (uint64_t)d2 + ((uint64_t)mod2 & m1);
        d2 = (int64_t)(c & SG62_M62); c >>= 62;
        c += (uint64_t)d3 + ((uint64_t)mod3 & m1);
        d3 = (int64_t)(c & SG62_M62); c >>= 62;
        d4 = d4 + (int64_t)c + (int64_t)((uint64_t)mod4 & m1);
    }

    {
        uint64_t fm = mbcrypto_ct_value_barrier_u64(
            0ULL - mbcrypto_ct_value_barrier_u64(((uint64_t)f4) >> 63));
        uint64_t nfm = mbcrypto_ct_value_barrier_u64(~fm);

        int64_t c = 0LL - d0;
        int64_t ng0 = (int64_t)((uint64_t)c & SG62_M62);
        c = -(int64_t)(((uint64_t)c) >> 63);
        c -= d1;
        int64_t ng1 = (int64_t)((uint64_t)c & SG62_M62);
        c = -(int64_t)(((uint64_t)c) >> 63);
        c -= d2;
        int64_t ng2 = (int64_t)((uint64_t)c & SG62_M62);
        c = -(int64_t)(((uint64_t)c) >> 63);
        c -= d3;
        int64_t ng3 = (int64_t)((uint64_t)c & SG62_M62);
        c = -(int64_t)(((uint64_t)c) >> 63);
        int64_t ng4 = c - d4;

        d0 = (int64_t)(((uint64_t)d0 & nfm) | ((uint64_t)ng0 & fm));
        d1 = (int64_t)(((uint64_t)d1 & nfm) | ((uint64_t)ng1 & fm));
        d2 = (int64_t)(((uint64_t)d2 & nfm) | ((uint64_t)ng2 & fm));
        d3 = (int64_t)(((uint64_t)d3 & nfm) | ((uint64_t)ng3 & fm));
        d4 = (int64_t)(((uint64_t)d4 & nfm) | ((uint64_t)ng4 & fm));
    }

    {
        uint64_t m2 = mbcrypto_ct_value_barrier_u64(
            0ULL - mbcrypto_ct_value_barrier_u64(((uint64_t)d4) >> 63));
        uint64_t c = (uint64_t)d0 + ((uint64_t)mod0 & m2);
        d0 = (int64_t)(c & SG62_M62); c >>= 62;
        c += (uint64_t)d1 + ((uint64_t)mod1 & m2);
        d1 = (int64_t)(c & SG62_M62); c >>= 62;
        c += (uint64_t)d2 + ((uint64_t)mod2 & m2);
        d2 = (int64_t)(c & SG62_M62); c >>= 62;
        c += (uint64_t)d3 + ((uint64_t)mod3 & m2);
        d3 = (int64_t)(c & SG62_M62); c >>= 62;
        d4 = d4 + (int64_t)c + (int64_t)((uint64_t)mod4 & m2);
    }

    /* Pack canonical 5x62 result [0, M) into 4x64 little-endian limbs. */
    {
        uint64_t l0 = (uint64_t)d0;
        uint64_t l1 = (uint64_t)d1;
        uint64_t l2 = (uint64_t)d2;
        uint64_t l3 = (uint64_t)d3;
        uint64_t l4 = (uint64_t)d4;
        out[0] = l0 | (l1 << 62);
        out[1] = (l1 >> 2) | (l2 << 60);
        out[2] = (l2 >> 4) | (l3 << 58);
        out[3] = (l3 >> 6) | (l4 << 56);
    }

    /* Compiler-barriered register scrub of scalar intermediates (zero loops/arrays). */
    f0 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    f1 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    f2 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    f3 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    f4 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    g0 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    g1 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    g2 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    g3 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    g4 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    d0 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    d1 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    d2 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    d3 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    d4 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    e0 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    e1 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    e2 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    e3 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    e4 = (int64_t)mbcrypto_ct_value_barrier_u64(0ULL);
    (void)delta;
    (void)f0; (void)f1; (void)f2; (void)f3; (void)f4;
    (void)g0; (void)g1; (void)g2; (void)g3; (void)g4;
    (void)d0; (void)d1; (void)d2; (void)d3; (void)d4;
    (void)e0; (void)e1; (void)e2; (void)e3; (void)e4;
}

#ifdef MBCRYPTO_ENABLE_SFJ_CT
extern int32_t sfj_vault_ct_available(void);
extern int32_t sfj_vault_sign_core_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4]);
extern int32_t sfj_vault_scalar_mul_base_ct(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4]);
#endif

/* -------------------------------------------------------------------------- */
/* Constant-Time C11 [k]G Fallback (Renes-Costello-Batina Complete Formulas)  */
/* Used by mbcrypto_vault_handle_sign_scalar_ct to verify r == ([k]G).x mod n */
/* even when the accelerated SFJ CT backend is unavailable (R1-H7a / F-03).   */
/* -------------------------------------------------------------------------- */

typedef struct {
    uint64_t p[4];
    uint64_t p_minus_2[4];
    uint64_t r_mod_p[4];
    uint64_t p0_prime;
    uint64_t b_mont[4];
    uint64_t b3_mont[4];
    uint64_t gx_mont[4];
    uint64_t gy_mont[4];
    int      a_is_minus_3;
} mbcrypto_curve_fp_t;

static const mbcrypto_curve_fp_t CURVE_FP_SECP256K1 = {
    { 0xFFFFFFFEFFFFFC2FULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL },
    { 0xFFFFFFFEFFFFFC2DULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFFFFFFFFFFULL },
    { 0x00000001000003D1ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL },
    0xD838091DD2253531ULL,
    { 0x0000000700001AB7ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL },
    { 0x0000001500005025ULL, 0x0000000000000000ULL, 0x0000000000000000ULL, 0x0000000000000000ULL },
    { 0xD7362E5A487E2097ULL, 0x231E295329BC66DBULL, 0x979F48C033FD129CULL, 0x9981E643E9089F48ULL },
    { 0xB15EA6D2D3DBABE2ULL, 0x8DFC5D5D1F1DC64DULL, 0x70B6B59AAC19C136ULL, 0xCF3F851FD4A582D6ULL },
    0
};

static const mbcrypto_curve_fp_t CURVE_FP_P256 = {
    { 0xFFFFFFFFFFFFFFFFULL, 0x00000000FFFFFFFFULL, 0x0000000000000000ULL, 0xFFFFFFFF00000001ULL },
    { 0xFFFFFFFFFFFFFFFDULL, 0x00000000FFFFFFFFULL, 0x0000000000000000ULL, 0xFFFFFFFF00000001ULL },
    { 0x0000000000000001ULL, 0xFFFFFFFF00000000ULL, 0xFFFFFFFFFFFFFFFFULL, 0x00000000FFFFFFFEULL },
    0x0000000000000001ULL,
    { 0xD89CDF6229C4BDDFULL, 0xACF005CD78843090ULL, 0xE5A220ABF7212ED6ULL, 0xDC30061D04874834ULL },
    { 0x89D69E267D4E399FULL, 0x06D01166698C91B2ULL, 0xB0E66203E5638C84ULL, 0x949012590D95D89CULL },
    { 0x79E730D418A9143CULL, 0x75BA95FC5FEDB601ULL, 0x79FB732B77622510ULL, 0x18905F76A53755C6ULL },
    { 0xDDF25357CE95560AULL, 0x8B4AB8E4BA19E45CULL, 0xD2E88688DD21F325ULL, 0x8571FF1825885D85ULL },
    1
};

_Static_assert(
    (0xFFFFFFFEFFFFFC2FULL * 0xD838091DD2253531ULL) == 0xFFFFFFFFFFFFFFFFULL,
    "secp256k1 p * p0_prime must equal -1 mod 2^64");
_Static_assert(
    (0xFFFFFFFFFFFFFFFFULL * 0x0000000000000001ULL) == 0xFFFFFFFFFFFFFFFFULL,
    "p256 p * p0_prime must equal -1 mod 2^64");

_Static_assert(
    offsetof(sf_sign_workspace_t, phase.rcb.r_x) == offsetof(sf_sign_workspace_t, phase.sign.r_m) &&
    offsetof(sf_sign_workspace_t, phase.rcb.r_y) == offsetof(sf_sign_workspace_t, phase.sign.r_y) &&
    offsetof(sf_sign_workspace_t, phase.rcb.r_x) == offsetof(sf_sign_workspace_t, phase.schnorr.r_x) &&
    offsetof(sf_sign_workspace_t, phase.rcb.r_y) == offsetof(sf_sign_workspace_t, phase.schnorr.r_y),
    "sf_sign_workspace_t rcb output must share common initial sequence with sign.r_m/r_y and schnorr.r_x/r_y");

static const uint64_t SF_U256_ONE[4] = { 1ULL, 0ULL, 0ULL, 0ULL };

/* All field-inversion intermediates live strictly in mlocked ws->phase.rcb (R1-02 / V032-H-017). */
static void sf_fp_inv_mont_ct_ws(
    uint64_t out[4],
    const uint64_t a_mont[4],
    uint64_t acc[4],
    uint64_t prod[4],
    uint64_t mont_t[5],
    uint64_t mont_diff[4],
    const mbcrypto_curve_fp_t *fp)
{
    for (size_t i = 0U; i < 4U; ++i) {
        acc[i] = fp->r_mod_p[i];
    }
    for (int bit = 255; bit >= 0; --bit) {
        mbcrypto_ct_mont_mul_mod_u256_ws(acc, acc, acc, fp->p, fp->p0_prime, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(prod, acc, a_mont, fp->p, fp->p0_prime, mont_t, mont_diff);
        uint64_t eb = (fp->p_minus_2[(size_t)(bit >> 6)] >> (bit & 63)) & 1ULL;
        uint64_t mask = mbcrypto_ct_value_barrier_u64(0ULL - eb);
        uint64_t keep = mbcrypto_ct_value_barrier_u64(~mask);
        for (size_t i = 0U; i < 4U; ++i) {
            acc[i] = (acc[i] & keep) | (prod[i] & mask);
        }
    }
    for (size_t i = 0U; i < 4U; ++i) {
        out[i] = acc[i];
    }
    mbcrypto_secure_zero(acc, 4U * sizeof(uint64_t));
    mbcrypto_secure_zero(prod, 4U * sizeof(uint64_t));
}

/* Complete projective addition (Renes-Costello-Batina 2015, Alg. 7 for a=0,
 * Alg. 4 for a=-3). All 8 U256 temporaries + Montgomery/mod scratch live in
 * mlocked ws->phase.rcb / ws->tmp (zero thread-stack secret arrays, R1-02). */
static void sf_rcb_add_ct_ws(
    sf_proj_pt_t *out,
    const sf_proj_pt_t *p1,
    const sf_proj_pt_t *p2,
    uint64_t t[8][4],
    uint64_t mont_t[5],
    uint64_t mont_diff[4],
    const mbcrypto_curve_fp_t *fp)
{
    uint64_t *t0 = t[0];
    uint64_t *t1 = t[1];
    uint64_t *t2 = t[2];
    uint64_t *t3 = t[3];
    uint64_t *t4 = t[4];
    uint64_t *x3 = t[5];
    uint64_t *y3 = t[6];
    uint64_t *z3 = t[7];
    const uint64_t *p = fp->p;
    uint64_t p0 = fp->p0_prime;

    mbcrypto_ct_mont_mul_mod_u256_ws(t0, p1->x, p2->x, p, p0, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(t1, p1->y, p2->y, p, p0, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(t2, p1->z, p2->z, p, p0, mont_t, mont_diff);
    ct_mod_add_u256_ws(t3, p1->x, p1->y, p, mont_t, mont_diff);
    ct_mod_add_u256_ws(t4, p2->x, p2->y, p, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(t3, t3, t4, p, p0, mont_t, mont_diff);
    ct_mod_add_u256_ws(t4, t0, t1, p, mont_t, mont_diff);
    ct_mod_sub_u256_ws(t3, t3, t4, p, mont_diff, mont_t);
    ct_mod_add_u256_ws(t4, p1->y, p1->z, p, mont_t, mont_diff);
    ct_mod_add_u256_ws(x3, p2->y, p2->z, p, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(t4, t4, x3, p, p0, mont_t, mont_diff);
    ct_mod_add_u256_ws(x3, t1, t2, p, mont_t, mont_diff);
    ct_mod_sub_u256_ws(t4, t4, x3, p, mont_diff, mont_t);
    ct_mod_add_u256_ws(x3, p1->x, p1->z, p, mont_t, mont_diff);
    ct_mod_add_u256_ws(y3, p2->x, p2->z, p, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(x3, x3, y3, p, p0, mont_t, mont_diff);
    ct_mod_add_u256_ws(y3, t0, t2, p, mont_t, mont_diff);
    ct_mod_sub_u256_ws(y3, x3, y3, p, mont_diff, mont_t);

    if (fp->a_is_minus_3 == 0) {
        /* Algorithm 7 (a = 0, secp256k1) */
        ct_mod_add_u256_ws(x3, t0, t0, p, mont_t, mont_diff);
        ct_mod_add_u256_ws(t0, x3, t0, p, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(t2, fp->b3_mont, t2, p, p0, mont_t, mont_diff);
        ct_mod_add_u256_ws(z3, t1, t2, p, mont_t, mont_diff);
        ct_mod_sub_u256_ws(t1, t1, t2, p, mont_diff, mont_t);
        mbcrypto_ct_mont_mul_mod_u256_ws(y3, fp->b3_mont, y3, p, p0, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(x3, t4, y3, p, p0, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(t2, t3, t1, p, p0, mont_t, mont_diff);
        ct_mod_sub_u256_ws(x3, t2, x3, p, mont_diff, mont_t);
        mbcrypto_ct_mont_mul_mod_u256_ws(y3, y3, t0, p, p0, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(t1, t1, z3, p, p0, mont_t, mont_diff);
        ct_mod_add_u256_ws(y3, t1, y3, p, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(t0, t0, t3, p, p0, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(z3, z3, t4, p, p0, mont_t, mont_diff);
        ct_mod_add_u256_ws(z3, z3, t0, p, mont_t, mont_diff);
    } else {
        /* Algorithm 4 (a = -3, NIST P-256) */
        mbcrypto_ct_mont_mul_mod_u256_ws(z3, fp->b_mont, t2, p, p0, mont_t, mont_diff);
        ct_mod_sub_u256_ws(x3, y3, z3, p, mont_diff, mont_t);
        ct_mod_add_u256_ws(z3, x3, x3, p, mont_t, mont_diff);
        ct_mod_add_u256_ws(x3, x3, z3, p, mont_t, mont_diff);
        ct_mod_sub_u256_ws(z3, t1, x3, p, mont_diff, mont_t);
        ct_mod_add_u256_ws(x3, t1, x3, p, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(y3, fp->b_mont, y3, p, p0, mont_t, mont_diff);
        ct_mod_add_u256_ws(t1, t2, t2, p, mont_t, mont_diff);
        ct_mod_add_u256_ws(t2, t1, t2, p, mont_t, mont_diff);
        ct_mod_sub_u256_ws(y3, y3, t2, p, mont_diff, mont_t);
        ct_mod_sub_u256_ws(y3, y3, t0, p, mont_diff, mont_t);
        ct_mod_add_u256_ws(t1, y3, y3, p, mont_t, mont_diff);
        ct_mod_add_u256_ws(y3, t1, y3, p, mont_t, mont_diff);
        ct_mod_add_u256_ws(t1, t0, t0, p, mont_t, mont_diff);
        ct_mod_add_u256_ws(t0, t1, t0, p, mont_t, mont_diff);
        ct_mod_sub_u256_ws(t0, t0, t2, p, mont_diff, mont_t);
        mbcrypto_ct_mont_mul_mod_u256_ws(t1, t4, y3, p, p0, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(t2, t0, y3, p, p0, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(y3, x3, z3, p, p0, mont_t, mont_diff);
        ct_mod_add_u256_ws(y3, y3, t2, p, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(x3, t3, x3, p, p0, mont_t, mont_diff);
        ct_mod_sub_u256_ws(x3, x3, t1, p, mont_diff, mont_t);
        mbcrypto_ct_mont_mul_mod_u256_ws(z3, t4, z3, p, p0, mont_t, mont_diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(t1, t3, t0, p, p0, mont_t, mont_diff);
        ct_mod_add_u256_ws(z3, z3, t1, p, mont_t, mont_diff);
    }

    for (size_t i = 0U; i < 4U; ++i) {
        out->x[i] = x3[i];
        out->y[i] = y3[i];
        out->z[i] = z3[i];
    }
    mbcrypto_secure_zero(t, 8U * 4U * sizeof(uint64_t));
}

/* Complete CT [ws->k]G strictly inside mlocked ws->phase.rcb (zero stack secret
 * arrays, R1-02 / V032-H-017). Writes affine (x, y) into ws->phase.rcb.r_x / r_y and
 * wipes acc/gen/sum/t/mont_t/tmp before returning. */
static int32_t sf_vault_scalar_mul_base_ct_ws(
    uint32_t curve_id,
    sf_sign_workspace_t *ws)
{
    const mbcrypto_curve_fp_t *fp =
        (curve_id == MBCRYPTO_CURVE_SECP256K1) ? &CURVE_FP_SECP256K1
        : ((curve_id == MBCRYPTO_CURVE_P256) ? &CURVE_FP_P256 : NULL);
    if (fp == NULL || ws == NULL) {
        return 3;
    }

    sf_proj_pt_t *acc = &ws->phase.rcb.acc;
    sf_proj_pt_t *gen = &ws->phase.rcb.gen;
    sf_proj_pt_t *sum = &ws->phase.rcb.sum;
    uint64_t *mont_t = ws->phase.rcb.mont_t;
    uint64_t *mont_diff = ws->tmp;
    mbcrypto_secure_zero(acc, sizeof(*acc));
    mbcrypto_secure_zero(gen, sizeof(*gen));
    mbcrypto_secure_zero(sum, sizeof(*sum));
    mbcrypto_secure_zero(ws->phase.rcb.t, sizeof(ws->phase.rcb.t));
    mbcrypto_secure_zero(ws->phase.rcb.mont_t, sizeof(ws->phase.rcb.mont_t));
    mbcrypto_secure_zero(ws->tmp, sizeof(ws->tmp));

    for (size_t i = 0U; i < 4U; ++i) {
        acc->y[i] = fp->r_mod_p[i];
        gen->x[i] = fp->gx_mont[i];
        gen->y[i] = fp->gy_mont[i];
        gen->z[i] = fp->r_mod_p[i];
    }

    for (int bit = 255; bit >= 0; --bit) {
        sf_rcb_add_ct_ws(acc, acc, acc, ws->phase.rcb.t, mont_t, mont_diff, fp);
        sf_rcb_add_ct_ws(sum, acc, gen, ws->phase.rcb.t, mont_t, mont_diff, fp);
        uint64_t kb = mbcrypto_ct_value_barrier_u64(
            (ws->k[(size_t)(bit >> 6)] >> (bit & 63)) & 1ULL);
        uint64_t mask = mbcrypto_ct_value_barrier_u64(0ULL - kb);
        uint64_t keep = mbcrypto_ct_value_barrier_u64(~mask);
        for (size_t i = 0U; i < 4U; ++i) {
            acc->x[i] = (acc->x[i] & keep) | (sum->x[i] & mask);
            acc->y[i] = (acc->y[i] & keep) | (sum->y[i] & mask);
            acc->z[i] = (acc->z[i] & keep) | (sum->z[i] & mask);
        }
    }

    uint64_t finite = ct_u256_is_nonzero(acc->z);
    uint64_t *z_inv = ws->phase.rcb.t[0];
    uint64_t *ax_m  = ws->phase.rcb.t[3];
    uint64_t *ay_m  = ws->phase.rcb.t[4];
    sf_fp_inv_mont_ct_ws(
        z_inv, acc->z, ws->phase.rcb.t[1], ws->phase.rcb.t[2], mont_t, mont_diff, fp);
    mbcrypto_ct_mont_mul_mod_u256_ws(ax_m, acc->x, z_inv, fp->p, fp->p0_prime, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(ay_m, acc->y, z_inv, fp->p, fp->p0_prime, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(ws->phase.rcb.r_x, ax_m, SF_U256_ONE, fp->p, fp->p0_prime, mont_t, mont_diff);
    mbcrypto_ct_mont_mul_mod_u256_ws(ws->phase.rcb.r_y, ay_m, SF_U256_ONE, fp->p, fp->p0_prime, mont_t, mont_diff);

    mbcrypto_secure_zero(acc, sizeof(*acc));
    mbcrypto_secure_zero(gen, sizeof(*gen));
    mbcrypto_secure_zero(sum, sizeof(*sum));
    mbcrypto_secure_zero(ws->phase.rcb.t, sizeof(ws->phase.rcb.t));
    mbcrypto_secure_zero(ws->phase.rcb.mont_t, sizeof(ws->phase.rcb.mont_t));
    mbcrypto_secure_zero(ws->tmp, sizeof(ws->tmp));
    return (finite == 1ULL) ? 0 : 1;
}

static int sf_vault_use_sfj_backend(void) {
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    if (atomic_load_explicit(&g_test_force_sfj_unavailable, memory_order_acquire) != 0) {
        return 0;
    }
#endif
#ifdef MBCRYPTO_ENABLE_SFJ_CT
    return sfj_vault_ct_available() != 0 ? 1 : 0;
#else
    return 0;
#endif
}

/* Compute r = ([k]G).x mod n into ws->phase.sign.r_calc_be (and ws->phase.sign.r_m)
 * in constant time strictly inside mlocked ws, preferring the accelerated SFJ CT
 * backend when available and falling back to the mlocked pure-C11 CT RCB core. */
static mbcrypto_status_t sf_vault_compute_r_be32_from_k_ct(
    uint32_t curve_id,
    const mbcrypto_curve_order_t *curve,
    sf_sign_workspace_t *ws)
{
    int32_t mul_rc = -1;
#ifdef MBCRYPTO_ENABLE_SFJ_CT
    if (sf_vault_use_sfj_backend()) {
        mul_rc = sfj_vault_scalar_mul_base_ct(
            curve_id, ws->phase.sign.r_m, ws->phase.sign.r_y, ws->k);
    } else {
        mul_rc = sf_vault_scalar_mul_base_ct_ws(curve_id, ws);
    }
#else
    mul_rc = sf_vault_scalar_mul_base_ct_ws(curve_id, ws);
#endif
    if (mul_rc != 0) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
    }

    /* Reduce affine x in [0, p) modulo n (p < 2*n for both secp256k1 & P-256). */
    uint64_t r_borrow = ct_sub_u256(ws->tmp, ws->phase.sign.r_m, curve->n);
    uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - r_borrow));
    uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
    for (size_t i = 0U; i < 4U; ++i) {
        ws->phase.sign.r_m[i] =
            (ws->phase.sign.r_m[i] & keep_sub) | (ws->tmp[i] & use_sub);
    }
    if (ct_u256_is_nonzero(ws->phase.sign.r_m) == 0ULL) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
    }
    store_u256_le4_to_be(ws->phase.sign.r_m, ws->phase.sign.r_calc_be);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

/* Shared CT scalar signing core strictly inside mlocked sf_sign_workspace_t.
 * Caller has already populated ws->d and ws->k under g_secret_mu.
 * V032-H-014 / C04-R01: verify_r_from_k == 0 is unconditionally rejected with
 * MBCRYPTO_ERR_INTERNAL / MBCRYPTO_DETAIL_POLICY_REQUIRED and zeroed outputs. */
static mbcrypto_status_t sf_ecdsa_vault_sign_scalar_ws_compute_ct(
    uint32_t curve_id,
    const mbcrypto_curve_order_t *curve,
    sf_sign_workspace_t *ws,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int verify_r_from_k,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    memset(out_s_be32, 0, 32U);
    if (out_was_high_s != NULL) {
        *out_was_high_s = 0;
    }
    if (verify_r_from_k == 0) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
    }

    /* Validate 1 <= d < n, 1 <= k < n, 1 <= r < n strictly inside mlocked workspace. */
    load_u256_be_to_le4(r_be32, ws->phase.sign.r_m);
    uint64_t d_ok = ct_u256_is_nonzero(ws->d) & ct_sub_u256(ws->tmp, ws->d, curve->n);
    uint64_t k_ok = ct_u256_is_nonzero(ws->k) & ct_sub_u256(ws->tmp, ws->k, curve->n);
    uint64_t r_ok = ct_u256_is_nonzero(ws->phase.sign.r_m) &
                    ct_sub_u256(ws->tmp, ws->phase.sign.r_m, curve->n);
    if ((d_ok & k_ok & r_ok) != 1ULL) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
    }

    /* R1-H7a / F-03 / V032-H-014: Unconditionally recompute r = ([k]G).x mod n
     * inside the vault and compare in constant time against caller-supplied r_be32. */
    {
        mbcrypto_status_t rst = sf_vault_compute_r_be32_from_k_ct(curve_id, curve, ws);
        if (rst.code != MBCRYPTO_OK) {
            return rst;
        }
        if (mbcrypto_ct_equal32(ws->phase.sign.r_calc_be, r_be32) != 1) {
            return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
        }
        load_u256_be_to_le4(r_be32, ws->phase.sign.r_m);
    }

    /* Reduce digest z = bits2int(digest32) mod n in constant time (n > 2^255). */
    load_u256_be_to_le4(digest32, ws->phase.sign.z_m);
    {
        uint64_t z_borrow = ct_sub_u256(ws->tmp, ws->phase.sign.z_m, curve->n);
        uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - z_borrow));
        uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
        for (size_t i = 0U; i < 4U; ++i) {
            ws->phase.sign.z_m[i] =
                (ws->phase.sign.z_m[i] & keep_sub) | (ws->tmp[i] & use_sub);
        }
    }

    /* Enter Montgomery domain: x_m = x * R mod n (keep ws->k unscaled for SafeGCD). */
    ct_mont_mul_u256_ws(ws->d, ws->d, curve->r2_mod_n, curve,
                        ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
    ct_mont_mul_u256_ws(ws->phase.sign.r_m, ws->phase.sign.r_m, curve->r2_mod_n, curve,
                        ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
    ct_mont_mul_u256_ws(ws->phase.sign.z_m, ws->phase.sign.z_m, curve->r2_mod_n, curve,
                        ws->phase.sign.mont_t, ws->phase.sign.mont_diff);

    /* acc = (z + r * d) * R mod n */
    ct_mont_mul_u256_ws(ws->phase.sign.acc, ws->phase.sign.r_m, ws->d, curve,
                        ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
    ct_mod_add_u256_ws(ws->phase.sign.acc, ws->phase.sign.acc, ws->phase.sign.z_m, curve->n,
                       ws->phase.sign.mont_t, ws->phase.sign.mont_diff);

    /* Constant-time 62-bit Bernstein-Yang SafeGCD inversion: k_inv = k^(-1) mod n
     * (branchless, zero-division, compiler-barriered, scratch inside mlocked ws). */
    mbcrypto_ct_modinv_u256(ws->phase.sign.k_inv, ws->k, curve_id);

    /* s = MontMul((z + r * d) * R, k^(-1)) = k^(-1) * (z + r * d) mod n. */
    ct_mont_mul_u256_ws(ws->phase.sign.s_out, ws->phase.sign.acc, ws->phase.sign.k_inv, curve,
                        ws->phase.sign.mont_t, ws->phase.sign.mont_diff);

    if (ct_u256_is_nonzero(ws->phase.sign.s_out) == 0ULL) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
    }

    /* Constant-time high-S detection (s > floor(n/2)) and optional low-S normalization. */
    {
        uint64_t is_high_s = ct_sub_u256(ws->tmp, curve->half_n, ws->phase.sign.s_out);
        (void)ct_sub_u256(ws->tmp, curve->n, ws->phase.sign.s_out);
        uint64_t do_neg = mbcrypto_ct_value_barrier_u64(
            (normalize_low_s != 0 ? 1ULL : 0ULL) & is_high_s);
        uint64_t neg_mask  = mbcrypto_ct_value_barrier_u64(0ULL - do_neg);
        uint64_t keep_mask = mbcrypto_ct_value_barrier_u64(~neg_mask);
        for (size_t i = 0U; i < 4U; ++i) {
            ws->phase.sign.s_out[i] =
                (ws->phase.sign.s_out[i] & keep_mask) | (ws->tmp[i] & neg_mask);
        }
        store_u256_le4_to_be(ws->phase.sign.s_out, out_s_be32);
        if (out_was_high_s != NULL) {
            *out_was_high_s = (int)is_high_s;
        }
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

static mbcrypto_status_t sf_ecdsa_vault_sign_scalar_ct_impl(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_s_be32, 0, 32U);
    if (out_was_high_s != NULL) {
        *out_was_high_s = 0;
    }
    if (r_be32 == NULL || digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region) || mbcrypto_region_is_forked(&g_vault_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;

    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    int dom_ok = mbcrypto_secret_domain_ensure_init_locked(domain, &view);
    int vlt_ok = dom_ok ? mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL) : 0;
    if (!dom_ok || !vlt_ok) {
        uint32_t detail = mbcrypto_region_is_forked(view.region) ||
                          mbcrypto_region_is_forked(&g_vault_region)
            ? MBCRYPTO_DETAIL_FORKED_CHILD
            : mbcrypto_arena_init_failure_detail(!dom_ok ? view.region : &g_vault_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t d_idx = 0U;
    uint32_t k_idx = 0U;
    mbcrypto_status_t st_d = mbcrypto_secret_resolve_live_locked(&view, domain, d_handle, &d_idx);
    if (st_d.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st_d;
    }
    mbcrypto_status_t st_k = mbcrypto_secret_resolve_live_locked(&view, domain, k_handle, &k_idx);
    if (st_k.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st_k;
    }
    secret_arena_slot_t *d_slot = &view.slots[d_idx];
    secret_arena_slot_t *k_slot = &view.slots[k_idx];
    if (d_slot->len != 32U || k_slot->len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    if ((d_slot->curve_id != 0U && d_slot->curve_id != curve_id) ||
        (k_slot->curve_id != 0U && k_slot->curve_id != curve_id)) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    /* V032-H-014 / C04-R01: Enforce strict single-use RFC 6979 attempt binding
     * and live key generation match on ALL production signing entry points. */
    if (d_idx == k_idx || k_slot->rfc6979_bound != 1U) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_SECRET);
    }
    if (k_slot->rfc6979_consumed != 0U) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (k_slot->bound_d_token != d_handle ||
        k_slot->bound_d_gen != d_slot->gen_epoch ||
        k_slot->bound_curve_id != curve_id) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_SECRET);
    }
    if (mbcrypto_ct_equal32(k_slot->bound_digest32, digest32) != 1) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
    }
    if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }

    /* Consume k atomically under g_secret_mu so concurrent/second use always fails. */
    k_slot->rfc6979_consumed = 1U;
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, d_idx), ws->d);
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, k_idx), ws->k);
    g_secret_read_count += 2ULL;
    g_secret_in_flight  += 1U;
    pthread_mutex_unlock(&g_secret_mu);

    mbcrypto_status_t ret = sf_ecdsa_vault_sign_scalar_ws_compute_ct(
        curve_id, curve, ws, r_be32, digest32, 1, normalize_low_s, out_s_be32, out_was_high_s);

    if (!mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0)) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    if (ret.code != MBCRYPTO_OK) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
    }
    return ret;
}

mbcrypto_status_t sf_ecdsa_vault_sign_scalar_ct(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = sf_ecdsa_vault_sign_scalar_ct_impl(
        domain, curve_id, d_handle, k_handle, r_be32, digest32,
        normalize_low_s, out_s_be32, out_was_high_s);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    mbcrypto_test_run_midsign_hook();
#endif
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t sf_ecdsa_sign_s_ct_secp256k1(
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    return sf_ecdsa_vault_sign_scalar_ct(
        MBCRYPTO_DOMAIN_ECDSA_VAULT,
        MBCRYPTO_CURVE_SECP256K1,
        d_handle,
        k_handle,
        r_be32,
        digest32,
        normalize_low_s,
        out_s_be32,
        out_was_high_s);
}

mbcrypto_status_t sf_ecdsa_sign_s_ct_p256(
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    return sf_ecdsa_vault_sign_scalar_ct(
        MBCRYPTO_DOMAIN_ECDSA_VAULT,
        MBCRYPTO_CURVE_P256,
        d_handle,
        k_handle,
        r_be32,
        digest32,
        normalize_low_s,
        out_s_be32,
        out_was_high_s);
}

static mbcrypto_status_t sf_ecdsa_vault_sign_s_rfc6979_ct_impl(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_s_be32, 0, 32U);
    if (out_was_high_s != NULL) {
        *out_was_high_s = 0;
    }
    if (r_be32 == NULL || digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    /* V032-H-005: Enforce pinned retry_idx upper bound strictly before lock/query. */
    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
    }
    uint32_t k_alloc_flags = MBCRYPTO_ALLOC_STRICT_GUARDED;
    if (domain == MBCRYPTO_DOMAIN_GENERAL) {
        int d_mlocked = 0;
        mbcrypto_status_t qst = mbcrypto_secret_query_domain(domain, d_handle, NULL, &d_mlocked);
        if (qst.code != MBCRYPTO_OK) {
            return qst;
        }
        k_alloc_flags = d_mlocked ? MBCRYPTO_ALLOC_STRICT_GUARDED : MBCRYPTO_ALLOC_BEST_EFFORT;
    }

    mbcrypto_handle_t k_handle = 0ULL;
    mbcrypto_status_t st = mbcrypto_rfc6979_sha256_derive_k_domain(
        domain, d_handle, digest32, curve->order_be32, retry_idx, k_alloc_flags, &k_handle);
    if (st.code != MBCRYPTO_OK) {
        return st;
    }

    mbcrypto_status_t sign_st = sf_ecdsa_vault_sign_scalar_ct(
        domain,
        curve_id,
        d_handle,
        k_handle,
        r_be32,
        digest32,
        normalize_low_s,
        out_s_be32,
        out_was_high_s);

    mbcrypto_status_t free_st = mbcrypto_secret_wipe_free_domain(domain, k_handle);
    if (free_st.code != MBCRYPTO_OK &&
        free_st.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return free_st;
    }
    if (sign_st.code != MBCRYPTO_OK) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return sign_st;
    }
    if (free_st.code != MBCRYPTO_OK) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return free_st;
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t sf_ecdsa_vault_sign_s_rfc6979_ct(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_status_t st = sf_ecdsa_vault_sign_s_rfc6979_ct_impl(
        domain, curve_id, d_handle, r_be32, digest32, retry_idx,
        normalize_low_s, out_s_be32, out_was_high_s);
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_secret_query_domain(
    uint32_t domain, mbcrypto_handle_t h, uint32_t *out_len, int *out_mlocked)
{
    if (out_len == NULL && out_mlocked == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(&view, domain, h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st;
    }
    if (out_len != NULL) {
        *out_len = view.slots[idx].len;
    }
    if (out_mlocked != NULL) {
        *out_mlocked = view.slots[idx].mlocked;
    }
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_query(
    mbcrypto_handle_t h, uint32_t *out_len, int *out_mlocked)
{
    return mbcrypto_secret_query_domain(MBCRYPTO_DOMAIN_GENERAL, h, out_len, out_mlocked);
}

mbcrypto_status_t mbcrypto_secret_wipe_free_domain(uint32_t domain, mbcrypto_handle_t h) {
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(&view, domain, h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st;
    }
    if (view.slots[idx].curve_id != 0U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    secret_arena_slot_t *slot = &view.slots[idx];
    uint8_t *slot_mem = mbcrypto_secret_slot_ptr_from_view(&view, idx);
    uint32_t wipe_class = (domain == MBCRYPTO_DOMAIN_ECDSA_VAULT)
        ? MBCRYPTO_WIPE_CLASS_VAULT_SECRET
        : MBCRYPTO_WIPE_CLASS_GENERAL_SECRET;
    int verified_zero = mbcrypto_wipe_and_verify_mem(
        slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN, wipe_class);

    slot->last_token = h;
    slot->token      = 0ULL;
    slot->curve_id   = 0U;
    slot->mlocked    = 0;
    slot->len        = 0U;
    mbcrypto_secret_slot_clear_rfc6979_binding(slot);
    mbcrypto_record_retired_token(
        view.retired_ring, MBCRYPTO_SECRET_RETIRED_RING_CAP, view.retired_head, h);

    if (!verified_zero) {
        /* V032-H-016: Failed wipe readback permanently quarantines the slot; handle
         * is invalidated and the slot can never be reissued. */
        slot->state = SLOT_QUARANTINED;
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }

    if (slot->generation == UINT32_MAX) {
        slot->state = SLOT_EXHAUSTED;
    } else {
        slot->generation += 1U;
        slot->state = SLOT_FREE;
    }
    g_secret_wipe_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_secret_wipe_free(mbcrypto_handle_t h) {
    return mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_GENERAL, h);
}

mbcrypto_status_t mbcrypto_secret_wipe_all_domain(uint32_t domain) {
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int all_verified = 1;
    uint32_t wipe_class = (domain == MBCRYPTO_DOMAIN_ECDSA_VAULT)
        ? MBCRYPTO_WIPE_CLASS_VAULT_SECRET
        : MBCRYPTO_WIPE_CLASS_GENERAL_SECRET;
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        secret_arena_slot_t *slot = &view.slots[i];
        uint8_t *slot_mem = mbcrypto_secret_slot_ptr_from_view(&view, i);
        int verified_zero = mbcrypto_wipe_and_verify_mem(
            slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN, wipe_class);
        if (!verified_zero) {
            all_verified = 0;
        }
        if (slot->state == SLOT_QUARANTINED) {
            continue;
        }
        if (slot->state == SLOT_LIVE) {
            slot->last_token = slot->token;
            mbcrypto_record_retired_token(
                view.retired_ring, MBCRYPTO_SECRET_RETIRED_RING_CAP,
                view.retired_head, slot->token);
            slot->token    = 0ULL;
            slot->curve_id = 0U;
            slot->mlocked  = 0;
            slot->len      = 0U;
            mbcrypto_secret_slot_clear_rfc6979_binding(slot);
            if (!verified_zero) {
                slot->state = SLOT_QUARANTINED;
            } else if (slot->generation == UINT32_MAX) {
                slot->state = SLOT_EXHAUSTED;
                g_secret_wipe_count += 1ULL;
            } else {
                slot->generation += 1U;
                slot->state = SLOT_FREE;
                g_secret_wipe_count += 1ULL;
            }
        } else if (!verified_zero) {
            slot->state = SLOT_QUARANTINED;
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);

    if (!all_verified) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

/* Strictly scoped to MBCRYPTO_DOMAIN_GENERAL; NEVER wipes MBCRYPTO_DOMAIN_ECDSA_VAULT. */
mbcrypto_status_t mbcrypto_secret_wipe_all(void) {
    return mbcrypto_secret_wipe_all_domain(MBCRYPTO_DOMAIN_GENERAL);
}

uint32_t mbcrypto_secret_arena_domain_active_count(uint32_t domain) {
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return 0U;
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return 0U;
    }
    uint32_t count = 0U;
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down == 0 && g_secret_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
            if (view.slots[i].state == SLOT_LIVE) {
                count += 1U;
            }
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return count;
}

uint32_t mbcrypto_secret_arena_active_count(void) {
    if (mbcrypto_region_is_forked(&g_secret_region) ||
        mbcrypto_region_is_forked(&g_vault_region)) {
        return 0U;
    }
    uint32_t count = 0U;
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down == 0 && g_secret_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
            if (g_secret_slots[i].state == SLOT_LIVE) {
                count += 1U;
            }
            if (g_vault_slots[i].state == SLOT_LIVE) {
                count += 1U;
            }
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return count;
}

uint64_t mbcrypto_secret_arena_wipe_count(void) {
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    uint64_t count = g_secret_wipe_count;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return count;
}

uint64_t mbcrypto_secret_arena_read_count(void) {
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    uint64_t count = g_secret_read_count;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return count;
}

uint32_t mbcrypto_secret_arena_policy_flags(void) {
    if (mbcrypto_region_is_forked(&g_secret_region) ||
        mbcrypto_region_is_forked(&g_vault_region)) {
        return 0U;
    }
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    uint32_t flags = 0U;
    if (g_secret_shutting_down == 0 &&
        mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL) &&
        mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_GENERAL, NULL)) {
        flags = g_vault_region.policy_flags & g_secret_region.policy_flags;
    }
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return flags;
}

int mbcrypto_secret_arena_slot_is_wiped_domain(uint32_t domain, mbcrypto_handle_t h) {
    if (h == 0ULL) {
        return 0;
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return 0;
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return 0;
    }
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_secret_domain_ensure_init_locked(domain, &view)) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return 0;
    }
    /* Never report wiped if the handle is still live in this domain. */
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        if (view.slots[i].state == SLOT_LIVE && view.slots[i].token == h) {
            pthread_mutex_unlock(&g_secret_mu);
            mbcrypto_cancel_restore(old_cancel);
            return 0;
        }
    }
    int all_zero = 0;
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        if (view.slots[i].last_token == h &&
            view.slots[i].state != SLOT_LIVE &&
            view.slots[i].state != SLOT_QUARANTINED) {
            all_zero = mbcrypto_volatile_is_all_zero(
                mbcrypto_secret_slot_ptr_from_view(&view, i),
                MBCRYPTO_SECRET_ARENA_MAX_LEN);
            break;
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return all_zero;
}

int mbcrypto_secret_arena_slot_is_wiped(mbcrypto_handle_t h) {
    return mbcrypto_secret_arena_slot_is_wiped_domain(MBCRYPTO_DOMAIN_GENERAL, h);
}

/* -------------------------------------------------------------------------- */
/* Flat-return MoonBit FFI Shims (Domain-Parameterized + Vault-Bound)         */
/* -------------------------------------------------------------------------- */

uint64_t mbcrypto_mbt_secret_alloc_domain(
    uint32_t domain, int32_t len, uint32_t alloc_flags,
    int32_t *out_mlocked, uint64_t *out_status)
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
    mbcrypto_status_t st = mbcrypto_secret_alloc_domain(
        domain, (size_t)len, alloc_flags, &h, &locked);
    *out_mlocked = (int32_t)locked;
    *out_status  = pack_status(st);
    return h;
}

uint64_t mbcrypto_mbt_secret_load_domain(
    uint32_t domain, mbcrypto_handle_t h, const uint8_t *src, int32_t len)
{
    if (len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    return pack_status(mbcrypto_secret_load_domain(domain, h, src, (size_t)len));
}

uint64_t mbcrypto_mbt_secret_read_domain(
    uint32_t domain, mbcrypto_handle_t h, uint8_t *dst, int32_t len)
{
    if (len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    return pack_status(mbcrypto_secret_read_domain(domain, h, dst, (size_t)len));
}

uint64_t mbcrypto_mbt_secret_read_u64_le4_domain(
    uint32_t domain, mbcrypto_handle_t h, uint64_t *out4, int32_t out4_len)
{
    if (out4 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (out4_len != 4) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    return pack_status(mbcrypto_secret_read_u64_le4_domain(domain, h, out4));
}

uint64_t mbcrypto_mbt_rfc6979_sha256_derive_k_domain(
    uint32_t domain,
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
    mbcrypto_status_t st = mbcrypto_rfc6979_sha256_derive_k_domain(
        domain, secret_handle, digest32, order_be32, retry_idx, alloc_flags, &k_handle);
    *out_status = pack_status(st);
    return k_handle;
}

uint64_t mbcrypto_mbt_secret_wipe_free_domain(uint32_t domain, mbcrypto_handle_t h) {
    return pack_status(mbcrypto_secret_wipe_free_domain(domain, h));
}

uint64_t mbcrypto_mbt_secret_wipe_all_domain(uint32_t domain) {
    return pack_status(mbcrypto_secret_wipe_all_domain(domain));
}

int32_t mbcrypto_mbt_secret_slot_is_wiped_domain(uint32_t domain, mbcrypto_handle_t h) {
    return (int32_t)mbcrypto_secret_arena_slot_is_wiped_domain(domain, h);
}

uint64_t mbcrypto_mbt_ecdsa_sign_scalar_ct_domain(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (r_len != 32 || digest_len != 32 || out_s_len != 32) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    int was_high = 0;
    mbcrypto_status_t st = sf_ecdsa_vault_sign_scalar_ct(
        domain, curve_id, d_handle, k_handle,
        r_be32, digest32, normalize_low_s != 0 ? 1 : 0,
        out_s_be32, &was_high);
    if (out_was_high_s != NULL) {
        *out_was_high_s = (int32_t)was_high;
    }
    return pack_status(st);
}

uint64_t mbcrypto_mbt_ecdsa_sign_s_rfc6979_ct_domain(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (r_len != 32 || digest_len != 32 || out_s_len != 32) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    int was_high = 0;
    mbcrypto_status_t st = sf_ecdsa_vault_sign_s_rfc6979_ct(
        domain, curve_id, d_handle,
        r_be32, digest32, retry_idx, normalize_low_s != 0 ? 1 : 0,
        out_s_be32, &was_high);
    if (out_was_high_s != NULL) {
        *out_was_high_s = (int32_t)was_high;
    }
    return pack_status(st);
}

/*
 * Legacy MoonBit flat shims invoked exclusively by `libs/crypto_ecdsa/ecdsa_vault_stub.c`:
 * Bound strictly to MBCRYPTO_DOMAIN_ECDSA_VAULT so ECDSA custody keys live in a
 * completely isolated guarded mmap region unreachable from general crypto_ffi callers.
 */
uint64_t mbcrypto_mbt_secret_alloc_with_flags(
    int32_t len, uint32_t alloc_flags, int32_t *out_mlocked, uint64_t *out_status)
{
    return mbcrypto_mbt_secret_alloc_domain(
        MBCRYPTO_DOMAIN_ECDSA_VAULT, len, alloc_flags, out_mlocked, out_status);
}

uint64_t mbcrypto_mbt_secret_load(
    mbcrypto_handle_t h, const uint8_t *src, int32_t len)
{
    return mbcrypto_mbt_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h, src, len);
}

uint64_t mbcrypto_mbt_secret_read_u64_le4(
    mbcrypto_handle_t h, uint64_t *out4, int32_t out4_len)
{
    return mbcrypto_mbt_secret_read_u64_le4_domain(
        MBCRYPTO_DOMAIN_ECDSA_VAULT, h, out4, out4_len);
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
    return mbcrypto_mbt_rfc6979_sha256_derive_k_domain(
        MBCRYPTO_DOMAIN_ECDSA_VAULT,
        secret_handle, digest32, digest_len,
        order_be32, order_len, retry_idx, alloc_flags, out_status);
}

uint64_t mbcrypto_mbt_secret_wipe_free(mbcrypto_handle_t h) {
    return mbcrypto_mbt_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, h);
}

/* General crypto_ffi flat shims (strictly MBCRYPTO_DOMAIN_GENERAL). */
uint64_t mbcrypto_mbt_secret_alloc(
    int32_t len, int32_t *out_mlocked, uint64_t *out_status)
{
    return mbcrypto_mbt_secret_alloc_domain(
        MBCRYPTO_DOMAIN_GENERAL, len, MBCRYPTO_ALLOC_BEST_EFFORT, out_mlocked, out_status);
}

uint64_t mbcrypto_mbt_secret_read(
    mbcrypto_handle_t h, uint8_t *dst, int32_t len)
{
    return mbcrypto_mbt_secret_read_domain(MBCRYPTO_DOMAIN_GENERAL, h, dst, len);
}

void mbcrypto_mbt_wipe_u64_array(uint64_t *buf, int32_t len) {
    if (buf == NULL || len <= 0) {
        return;
    }
    mbcrypto_wipe_u64_array(buf, (uint32_t)len);
}

void mbcrypto_mbt_wipe_byte_array(uint8_t *buf, int32_t len) {
    if (buf == NULL || len <= 0) {
        return;
    }
    mbcrypto_wipe_byte_array(buf, (uint32_t)len);
}

uint64_t mbcrypto_mbt_secret_wipe_all(void) {
    return mbcrypto_mbt_secret_wipe_all_domain(MBCRYPTO_DOMAIN_GENERAL);
}

int32_t mbcrypto_mbt_secret_slot_is_wiped(mbcrypto_handle_t h) {
    return mbcrypto_mbt_secret_slot_is_wiped_domain(MBCRYPTO_DOMAIN_GENERAL, h);
}

uint32_t mbcrypto_mbt_key_arena_policy_flags(void) {
    return mbcrypto_key_arena_policy_flags();
}

/* -------------------------------------------------------------------------- */
/* Curve- & Generation-Tagged Opaque VaultHandle Implementation (A7 / D6)     */
/* -------------------------------------------------------------------------- */

static mbcrypto_status_t mbcrypto_secret_resolve_typed_vault_locked(
    const secret_domain_view_t *view,
    uint64_t token,
    uint64_t expected_gen_epoch,
    uint32_t expected_curve_id,
    uint32_t *out_idx)
{
    if (mbcrypto_curve_order_for_id(expected_curve_id) == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    if (expected_gen_epoch == 0ULL) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(
        view, MBCRYPTO_DOMAIN_ECDSA_VAULT, token, &idx);
    if (st.code != MBCRYPTO_OK) {
        return st;
    }
    const secret_arena_slot_t *slot = &view->slots[idx];
    if (slot->gen_epoch != expected_gen_epoch) {
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_GEN_MISMATCH);
    }
    if (slot->curve_id != expected_curve_id) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    *out_idx = idx;
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

static mbcrypto_status_t mbcrypto_vault_handle_verify_live_pair(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    if (mbcrypto_curve_order_for_id(curve_id) == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_typed_vault_locked(
        &view, token, expected_generation, curve_id, &idx);
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_vault_handle_alloc_from_bytes(
    uint32_t curve_id,
    const uint8_t *secret32,
    size_t len,
    uint32_t alloc_flags,
    uint64_t *out_token,
    uint64_t *out_generation)
{
    if (out_token == NULL || out_generation == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out_token = 0ULL;
    *out_generation = 0ULL;
    if (secret32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_KEY);
    }
    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    if (len != 32U) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    if ((alloc_flags & ~MBCRYPTO_ALLOC_STRICT_GUARDED) != 0U) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
    }

    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;
    mbcrypto_handle_t tok = 0ULL;
    uint64_t gen_epoch = 0ULL;

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    /* R1-03: Verify mlock + guard-page + DONTFORK + DONTDUMP admission AND alloc_flags
     * policy under g_secret_mu BEFORE acquiring any scratch slot or reading secret32. */
    if (!mbcrypto_region_is_admitted_locked(view.region)) {
        uint32_t detail = (view.region->mlocked == 0)
            ? MBCRYPTO_DETAIL_MLOCK_REQUIRED
            : mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    if ((alloc_flags & MBCRYPTO_ALLOC_STRICT_GUARDED) == MBCRYPTO_ALLOC_STRICT_GUARDED &&
        (view.region->policy_flags & MBCRYPTO_REQUIRED_GUARDED_FLAGS) !=
            MBCRYPTO_REQUIRED_GUARDED_FLAGS) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_POLICY_REQUIRED);
    }
    if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
        uint32_t code = mbcrypto_region_is_admitted_locked(&g_vault_region)
            ? MBCRYPTO_ERR_CAPACITY
            : MBCRYPTO_ERR_INTERNAL;
        uint32_t detail = mbcrypto_region_is_admitted_locked(&g_vault_region)
            ? MBCRYPTO_DETAIL_SLOT_EXHAUSTED
            : MBCRYPTO_DETAIL_MLOCK_REQUIRED;
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(code, detail);
    }
    g_secret_in_flight += 1U;

    /* V032-H-017: Constant-time validation 1 <= d < n(curve) strictly inside
     * mlocked sf_sign_workspace_t (zero thread-stack d_le/tmp arrays). */
    load_u256_be_to_le4(secret32, ws->d);
    uint64_t d_ok = ct_u256_is_nonzero(ws->d) & ct_sub_u256(ws->tmp, ws->d, curve->n);
    if (d_ok != 1ULL) {
        pthread_mutex_unlock(&g_secret_mu);
        int wiped_ok = mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0);
        mbcrypto_cancel_restore(old_cancel);
        if (!wiped_ok) {
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
        }
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
    }

    int mlocked = 0;
    mbcrypto_status_t st = mbcrypto_secret_alloc_in_view_locked(
        &view, MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, alloc_flags, &tok, &mlocked);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        int wiped_ok = mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0);
        mbcrypto_cancel_restore(old_cancel);
        if (!wiped_ok) {
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
        }
        return st;
    }
    uint32_t idx = 0U;
    mbcrypto_status_t rst = mbcrypto_secret_resolve_live_locked(
        &view, MBCRYPTO_DOMAIN_ECDSA_VAULT, tok, &idx);
    if (rst.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        int wiped_ok = mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0);
        mbcrypto_cancel_restore(old_cancel);
        if (!wiped_ok) {
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
        }
        return rst;
    }
    memcpy(mbcrypto_secret_slot_ptr_from_view(&view, idx), secret32, 32U);
    view.slots[idx].curve_id = curve_id;
    gen_epoch = view.slots[idx].gen_epoch;
    pthread_mutex_unlock(&g_secret_mu);

    if (!mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0)) {
        (void)mbcrypto_vault_handle_wipe_and_free(curve_id, tok, gen_epoch);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    *out_token = tok;
    *out_generation = gen_epoch;
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

static mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    int verify_typed_vault,
    uint64_t expected_generation,
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_r_be32[32],
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    if (out_r_be32 == NULL || out_s_be32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_r_be32, 0, 32U);
    memset(out_s_be32, 0, 32U);
    if (out_was_high_s != NULL) {
        *out_was_high_s = 0;
    }
    if (digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    /* F-13: Enforce pinned retry_idx upper bound strictly BEFORE locking g_secret_mu
     * to prevent uint32_t wraparound or unbounded DRBG work holding scratch/in-flight. */
    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region) || mbcrypto_region_is_forked(&g_vault_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    /* Select backend using public CPUID metadata BEFORE resolving any secret slot.
     * V032-H-017: When SFJ CT is unavailable (non-accelerated host or standalone
     * build), execute the complete CT RCB [k]G + Montgomery + SafeGCD62 fallback
     * strictly inside the mlocked sf_sign_workspace_t (never drop to heap limbs). */
    int use_sfj = sf_vault_use_sfj_backend();

    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;
    mbcrypto_status_t ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);

    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    int dom_ok = mbcrypto_secret_domain_ensure_init_locked(domain, &view);
    int vlt_ok = dom_ok ? mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL) : 0;
    if (!dom_ok || !vlt_ok) {
        uint32_t detail = mbcrypto_region_is_forked(view.region) ||
                          mbcrypto_region_is_forked(&g_vault_region)
            ? MBCRYPTO_DETAIL_FORKED_CHILD
            : mbcrypto_arena_init_failure_detail(!dom_ok ? view.region : &g_vault_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t d_idx = 0U;
    mbcrypto_status_t st_d;
    if (verify_typed_vault != 0) {
        st_d = mbcrypto_secret_resolve_typed_vault_locked(
            &view, d_handle, expected_generation, curve_id, &d_idx);
    } else {
        st_d = mbcrypto_secret_resolve_live_locked(&view, domain, d_handle, &d_idx);
        if (st_d.code == MBCRYPTO_OK &&
            view.slots[d_idx].curve_id != 0U &&
            view.slots[d_idx].curve_id != curve_id) {
            st_d = make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
        }
    }
    if (st_d.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st_d;
    }
    if (view.slots[d_idx].len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }

    /* R1-H5 / F-05: Copy d directly into mlocked sf_sign_workspace_t (zero stack copy). */
    memcpy(ws->phase.drbg.x_be, mbcrypto_secret_slot_ptr_from_view(&view, d_idx), 32U);
    load_u256_be_to_le4(ws->phase.drbg.x_be, ws->d);
    g_secret_read_count += 1ULL;
    g_secret_in_flight  += 1U;
    pthread_mutex_unlock(&g_secret_mu);

    /* Validate 1 <= d < n in constant time inside the mlocked workspace. */
    uint64_t d_ok = ct_u256_is_nonzero(ws->d) & ct_sub_u256(ws->tmp, ws->d, curve->n);
    if (d_ok != 1ULL) {
        ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
        goto cleanup;
    }

    /* Phase 1: SF-01 exact retry_idx + 5 fixed-window RFC 6979 HMAC-SHA-256 DRBG
     * strictly inside mlocked ws->phase.drbg (zero thread-stack secret arrays). */
    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) {
        ret = make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
        goto cleanup;
    }
    ct_bits2octets_mod_order(ws->phase.drbg.h1, digest32, curve->n);
    memset(ws->phase.drbg.V, 0x01, 32U);
    memset(ws->phase.drbg.K, 0x00, 32U);
    {
        const uint8_t marker0 = 0x00U;
        const uint8_t marker1 = 0x01U;
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, &marker0, 1U,
            ws->phase.drbg.x_be, 32U, ws->phase.drbg.h1, 32U,
            ws->phase.drbg.K);
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
            ws->phase.drbg.V);
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, &marker1, 1U,
            ws->phase.drbg.x_be, 32U, ws->phase.drbg.h1, 32U,
            ws->phase.drbg.K);
        mbcrypto_hmac_sha256_k32_ws(
            &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
            ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
            ws->phase.drbg.V);

        ws->phase.drbg.accepted   = 0U;
        ws->phase.drbg.found_mask = 0ULL;
        const uint32_t fixed_steps =
            retry_idx + 1U + MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS;

        for (uint32_t step = 0U; step < fixed_steps; ++step) {
            mbcrypto_hmac_sha256_k32_ws(
                &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
                ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
                ws->phase.drbg.V);
            mbcrypto_rfc6979_select_candidate_ct(
                ws->phase.drbg.k_be, ws->phase.drbg.V, curve->n, retry_idx,
                &ws->phase.drbg.accepted, &ws->phase.drbg.found_mask);
            mbcrypto_hmac_sha256_k32_ws(
                &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
                ws->phase.drbg.V, 32U, &marker0, 1U, NULL, 0U, NULL, 0U,
                ws->phase.drbg.K);
            mbcrypto_hmac_sha256_k32_ws(
                &ws->phase.drbg.hmac, ws->phase.drbg.sha_w, ws->phase.drbg.K,
                ws->phase.drbg.V, 32U, NULL, 0U, NULL, 0U, NULL, 0U,
                ws->phase.drbg.V);
        }

        int found = (mbcrypto_ct_value_barrier_u64(ws->phase.drbg.found_mask) != 0ULL) ? 1 : 0;
        load_u256_be_to_le4(ws->phase.drbg.k_be, ws->k);
        /* Wipe Phase-1 DRBG & HMAC state completely before entering Phase 2 SignCore. */
        mbcrypto_secure_zero(&ws->phase.drbg, sizeof(ws->phase.drbg));

        if (!found) {
            ret = make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
            goto cleanup;
        }
    }

    /* Phase 2: Validate 1 <= k < n and execute complete CT [k]G + r + s strictly
     * inside mlocked sf_sign_workspace_t (accelerated SFJ or software CT RCB+SafeGCD). */
    uint64_t k_ok = ct_u256_is_nonzero(ws->k) & ct_sub_u256(ws->tmp, ws->k, curve->n);
    if (k_ok != 1ULL) {
        ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
        goto cleanup;
    }

    if (use_sfj != 0) {
#ifdef MBCRYPTO_ENABLE_SFJ_CT
        load_u256_be_to_le4(digest32, ws->phase.sign.z_m);
        {
            uint64_t z_borrow = ct_sub_u256(ws->tmp, ws->phase.sign.z_m, curve->n);
            uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - z_borrow));
            uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
            for (size_t i = 0U; i < 4U; ++i) {
                ws->phase.sign.z_m[i] =
                    (ws->phase.sign.z_m[i] & keep_sub) | (ws->tmp[i] & use_sub);
            }
        }
        {
            int32_t sfj_rc = sfj_vault_sign_core_ct(
                curve_id, ws->phase.sign.r_m, ws->phase.sign.s_out,
                ws->d, ws->k, ws->phase.sign.z_m);
            if (sfj_rc == 2) { /* SFJ_RETRY: zero r or zero s */
                ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
                goto cleanup;
            }
            if (sfj_rc < 0) { /* SFC-025: FEAT_DIT absent or readback failed */
                ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_BACKEND_UNAVAILABLE);
                goto cleanup;
            }
            if (sfj_rc != 0) {
                ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
                goto cleanup;
            }
        }
#else
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_BACKEND_UNAVAILABLE);
        goto cleanup;
#endif
    } else {
        mbcrypto_status_t rst = sf_vault_compute_r_be32_from_k_ct(curve_id, curve, ws);
        if (rst.code != MBCRYPTO_OK) {
            ret = rst;
            goto cleanup;
        }
        load_u256_be_to_le4(digest32, ws->phase.sign.z_m);
        {
            uint64_t z_borrow = ct_sub_u256(ws->tmp, ws->phase.sign.z_m, curve->n);
            uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - z_borrow));
            uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
            for (size_t i = 0U; i < 4U; ++i) {
                ws->phase.sign.z_m[i] =
                    (ws->phase.sign.z_m[i] & keep_sub) | (ws->tmp[i] & use_sub);
            }
        }
        ct_mont_mul_u256_ws(ws->d, ws->d, curve->r2_mod_n, curve,
                            ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
        ct_mont_mul_u256_ws(ws->phase.sign.r_m, ws->phase.sign.r_m, curve->r2_mod_n, curve,
                            ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
        ct_mont_mul_u256_ws(ws->phase.sign.z_m, ws->phase.sign.z_m, curve->r2_mod_n, curve,
                            ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
        ct_mont_mul_u256_ws(ws->phase.sign.acc, ws->phase.sign.r_m, ws->d, curve,
                            ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
        ct_mod_add_u256_ws(ws->phase.sign.acc, ws->phase.sign.acc, ws->phase.sign.z_m, curve->n,
                           ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
        mbcrypto_ct_modinv_u256(ws->phase.sign.k_inv, ws->k, curve_id);
        ct_mont_mul_u256_ws(ws->phase.sign.s_out, ws->phase.sign.acc, ws->phase.sign.k_inv, curve,
                            ws->phase.sign.mont_t, ws->phase.sign.mont_diff);
        load_u256_be_to_le4(ws->phase.sign.r_calc_be, ws->phase.sign.r_m);
    }

    if ((ct_u256_is_nonzero(ws->phase.sign.r_m) &
         ct_u256_is_nonzero(ws->phase.sign.s_out)) == 0ULL) {
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
        goto cleanup;
    }

    /* Constant-time high-S detection (s > floor(n/2)) and optional low-S normalization. */
    {
        uint64_t is_high_s = ct_sub_u256(ws->tmp, curve->half_n, ws->phase.sign.s_out);
        (void)ct_sub_u256(ws->tmp, curve->n, ws->phase.sign.s_out);
        uint64_t do_neg = mbcrypto_ct_value_barrier_u64(
            (normalize_low_s != 0 ? 1ULL : 0ULL) & is_high_s);
        uint64_t neg_mask  = mbcrypto_ct_value_barrier_u64(0ULL - do_neg);
        uint64_t keep_mask = mbcrypto_ct_value_barrier_u64(~neg_mask);
        for (size_t i = 0U; i < 4U; ++i) {
            ws->phase.sign.s_out[i] =
                (ws->phase.sign.s_out[i] & keep_mask) | (ws->tmp[i] & neg_mask);
        }
        store_u256_le4_to_be(ws->phase.sign.r_m, out_r_be32);
        store_u256_le4_to_be(ws->phase.sign.s_out, out_s_be32);
        if (out_was_high_s != NULL) {
            *out_was_high_s = (int)is_high_s;
        }
    }

    ret = make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);

cleanup:
    if (!mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 1)) {
        memset(out_r_be32, 0, 32U);
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    if (ret.code != MBCRYPTO_OK) {
        memset(out_r_be32, 0, 32U);
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
    }
    return ret;
}

mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_r_be32[32],
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_r_be32 != NULL) {
            memset(out_r_be32, 0, 32U);
        }
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
        domain, curve_id, d_handle, 0, 0ULL, digest32, retry_idx,
        normalize_low_s, out_r_be32, out_s_be32, out_was_high_s);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    mbcrypto_test_run_midsign_hook();
#endif
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (out_r_be32 != NULL) {
            memset(out_r_be32, 0, 32U);
        }
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_r_be32[32],
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_r_be32 != NULL) {
            memset(out_r_be32, 0, 32U);
        }
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = sf_ecdsa_vault_sign_attempt_rfc6979_ct_impl(
        MBCRYPTO_DOMAIN_ECDSA_VAULT, curve_id, token, 1, expected_generation,
        digest32, retry_idx, normalize_low_s, out_r_be32, out_s_be32, out_was_high_s);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    mbcrypto_test_run_midsign_hook();
#endif
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (out_r_be32 != NULL) {
            memset(out_r_be32, 0, 32U);
        }
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

/* -------------------------------------------------------------------------- */
/* Guarded Native BIP-340 Schnorr Signing & In-Vault Pubkey/FP (R1-01 / A1-02)*/
/* -------------------------------------------------------------------------- */

static const uint8_t SF_BIP340_TAG_AUX[32] = {
    0xf1U, 0xefU, 0x4eU, 0x5eU, 0xc0U, 0x63U, 0xcaU, 0xdaU,
    0x6dU, 0x94U, 0xcaU, 0xfaU, 0x9dU, 0x98U, 0x7eU, 0xa0U,
    0x69U, 0x26U, 0x58U, 0x39U, 0xecU, 0xc1U, 0x1fU, 0x97U,
    0x2dU, 0x77U, 0xa5U, 0x2eU, 0xd8U, 0xc1U, 0xccU, 0x90U
};

static const uint8_t SF_BIP340_TAG_NONCE[32] = {
    0x07U, 0x49U, 0x77U, 0x34U, 0xa7U, 0x9bU, 0xcbU, 0x35U,
    0x5bU, 0x9bU, 0x8cU, 0x7dU, 0x03U, 0x4fU, 0x12U, 0x1cU,
    0xf4U, 0x34U, 0xd7U, 0x3eU, 0xf7U, 0x2dU, 0xdaU, 0x19U,
    0x87U, 0x00U, 0x61U, 0xfbU, 0x52U, 0xbfU, 0xebU, 0x2fU
};

static const uint8_t SF_BIP340_TAG_CHALLENGE[32] = {
    0x7bU, 0xb5U, 0x2dU, 0x7aU, 0x9fU, 0xefU, 0x58U, 0x32U,
    0x3eU, 0xb1U, 0xbfU, 0x7aU, 0x40U, 0x7dU, 0xb3U, 0x82U,
    0xd2U, 0xf3U, 0xf2U, 0xd8U, 0x1bU, 0xb1U, 0x22U, 0x4fU,
    0x49U, 0xfeU, 0x51U, 0x8fU, 0x6dU, 0x48U, 0xd3U, 0x7cU
};

/* A1-02: Public-key-only domain separator ("selune:pubkey-fp:v1\0", 20 bytes).
 * Fingerprint is strictly SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)
 * with ZERO hash of private scalar d. */
static const uint8_t SF_PUBKEY_FP_DOMAIN[20] = {
    's','e','l','u','n','e',':',
    'p','u','b','k','e','y','-','f','p',':','v','1','\0'
};

static int32_t sf_vault_point_mul_base_ct(
    uint32_t curve_id,
    sf_sign_workspace_t *ws)
{
#ifdef MBCRYPTO_ENABLE_SFJ_CT
    if (sf_vault_use_sfj_backend()) {
        return sfj_vault_scalar_mul_base_ct(
            curve_id, ws->phase.rcb.r_x, ws->phase.rcb.r_y, ws->k);
    }
#endif
    return sf_vault_scalar_mul_base_ct_ws(curve_id, ws);
}

static mbcrypto_status_t sf_schnorr_vault_sign_bip340_ct_impl(
    uint32_t domain,
    mbcrypto_handle_t d_handle,
    int verify_typed_vault,
    uint64_t expected_generation,
    const uint8_t *msg,
    size_t msg_len,
    const uint8_t aux32[32],
    const uint8_t expected_pub_xonly32[32],
    uint8_t out_sig64[64])
{
    if (out_sig64 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_sig64, 0, 64U);
    if (aux32 == NULL || expected_pub_xonly32 == NULL || (msg == NULL && msg_len > 0U)) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    if (msg_len > MBCRYPTO_MAX_MSG_LEN) {
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT);
    }

    const mbcrypto_curve_order_t *curve = &CURVE_ORDER_SECP256K1;
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region) || mbcrypto_region_is_forked(&g_vault_region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;
    mbcrypto_status_t ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);

    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    int dom_ok = mbcrypto_secret_domain_ensure_init_locked(domain, &view);
    int vlt_ok = dom_ok ? mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL) : 0;
    if (!dom_ok || !vlt_ok) {
        uint32_t detail = mbcrypto_region_is_forked(view.region) ||
                          mbcrypto_region_is_forked(&g_vault_region)
            ? MBCRYPTO_DETAIL_FORKED_CHILD
            : mbcrypto_arena_init_failure_detail(!dom_ok ? view.region : &g_vault_region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    /* R1-03: Require verified mlock + guard-page admission BEFORE touching any secret or scratch. */
    if (!mbcrypto_region_is_admitted_locked(view.region) ||
        !mbcrypto_region_is_admitted_locked(&g_vault_region)) {
        uint32_t detail = (!mbcrypto_region_is_admitted_locked(view.region))
            ? (view.region->mlocked == 0 ? MBCRYPTO_DETAIL_MLOCK_REQUIRED
                                         : mbcrypto_arena_init_failure_detail(view.region))
            : (g_vault_region.mlocked == 0 ? MBCRYPTO_DETAIL_MLOCK_REQUIRED
                                           : mbcrypto_arena_init_failure_detail(&g_vault_region));
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }

    uint32_t d_idx = 0U;
    mbcrypto_status_t st_d;
    if (verify_typed_vault != 0) {
        st_d = mbcrypto_secret_resolve_typed_vault_locked(
            &view, d_handle, expected_generation, MBCRYPTO_CURVE_SECP256K1, &d_idx);
    } else {
        st_d = mbcrypto_secret_resolve_live_locked(&view, domain, d_handle, &d_idx);
        if (st_d.code == MBCRYPTO_OK &&
            view.slots[d_idx].curve_id != 0U &&
            view.slots[d_idx].curve_id != MBCRYPTO_CURVE_SECP256K1) {
            st_d = make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
        }
    }
    if (st_d.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st_d;
    }
    if (view.slots[d_idx].len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
        uint32_t code = mbcrypto_region_is_admitted_locked(&g_vault_region)
            ? MBCRYPTO_ERR_CAPACITY
            : MBCRYPTO_ERR_INTERNAL;
        uint32_t detail = mbcrypto_region_is_admitted_locked(&g_vault_region)
            ? MBCRYPTO_DETAIL_SLOT_EXHAUSTED
            : MBCRYPTO_DETAIL_MLOCK_REQUIRED;
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(code, detail);
    }

    /* Copy private scalar d strictly into mlocked sf_sign_workspace_t (zero stack/heap egress). */
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, d_idx), ws->d);
    g_secret_read_count += 1ULL;
    g_secret_in_flight  += 1U;
    pthread_mutex_unlock(&g_secret_mu);

    /* Validate 1 <= d < n in constant time inside mlocked workspace. */
    if ((ct_u256_is_nonzero(ws->d) & ct_sub_u256(ws->tmp, ws->d, curve->n)) != 1ULL) {
        ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
        goto cleanup;
    }

    /* Step 1: Compute P = [d]G strictly inside mlocked workspace, verify P.x == expected_pub_xonly32,
     * and branchlessly normalize d' = has_even_y(P) ? d : n - d. */
    for (size_t i = 0U; i < 4U; ++i) {
        ws->k[i] = ws->d[i];
    }
    if (sf_vault_point_mul_base_ct(MBCRYPTO_CURVE_SECP256K1, ws) != 0) {
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
        goto cleanup;
    }
    {
        uint64_t p_y_odd = mbcrypto_ct_value_barrier_u64(ws->phase.rcb.r_y[0] & 1ULL);
        (void)ct_sub_u256(ws->tmp, curve->n, ws->d);
        uint64_t neg_m  = mbcrypto_ct_value_barrier_u64(0ULL - p_y_odd);
        uint64_t keep_m = mbcrypto_ct_value_barrier_u64(~neg_m);
        for (size_t i = 0U; i < 4U; ++i) {
            ws->d[i] = (ws->d[i] & keep_m) | (ws->tmp[i] & neg_m);
        }
        mbcrypto_secure_zero(ws->tmp, sizeof(ws->tmp));
        mbcrypto_secure_zero(ws->k, sizeof(ws->k));
    }
    store_u256_le4_to_be(ws->phase.rcb.r_x, ws->phase.schnorr.p_x_be);
    mbcrypto_secure_zero(ws->phase.rcb.r_x, sizeof(ws->phase.rcb.r_x));
    mbcrypto_secure_zero(ws->phase.rcb.r_y, sizeof(ws->phase.rcb.r_y));
    if (mbcrypto_ct_equal32(ws->phase.schnorr.p_x_be, expected_pub_xonly32) != 1) {
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_PUBKEY_MISMATCH);
        goto cleanup;
    }

    /* Step 2: t = bytes(d') XOR H_aux(aux32); rand = H_nonce(t || P.x || msg); k0 = int(rand) mod n. */
    sha256_init(&ws->phase.schnorr.sha_ctx);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, SF_BIP340_TAG_AUX, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, SF_BIP340_TAG_AUX, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, aux32, 32U, ws->phase.schnorr.sha_w);
    sha256_final_ws(&ws->phase.schnorr.sha_ctx, ws->phase.schnorr.aux_h, ws->phase.schnorr.sha_w);

    store_u256_le4_to_be(ws->d, ws->phase.schnorr.t_be);
    for (size_t i = 0U; i < 32U; ++i) {
        ws->phase.schnorr.t_be[i] ^= ws->phase.schnorr.aux_h[i];
    }
    mbcrypto_secure_zero(ws->phase.schnorr.aux_h, sizeof(ws->phase.schnorr.aux_h));

    sha256_init(&ws->phase.schnorr.sha_ctx);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, SF_BIP340_TAG_NONCE, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, SF_BIP340_TAG_NONCE, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, ws->phase.schnorr.t_be, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, expected_pub_xonly32, 32U, ws->phase.schnorr.sha_w);
    if (msg_len > 0U) {
        sha256_update_ws(&ws->phase.schnorr.sha_ctx, msg, msg_len, ws->phase.schnorr.sha_w);
    }
    sha256_final_ws(&ws->phase.schnorr.sha_ctx, ws->phase.schnorr.aux_h, ws->phase.schnorr.sha_w);
    mbcrypto_secure_zero(ws->phase.schnorr.t_be, sizeof(ws->phase.schnorr.t_be));

    /* Constant-time k0 = int(rand) mod n (n > 2^255 => at most 1 conditional subtraction). */
    load_u256_be_to_le4(ws->phase.schnorr.aux_h, ws->k);
    mbcrypto_secure_zero(&ws->phase.schnorr, sizeof(ws->phase.schnorr));
    {
        uint64_t k_borrow = ct_sub_u256(ws->tmp, ws->k, curve->n);
        uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - k_borrow));
        uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
        for (size_t i = 0U; i < 4U; ++i) {
            ws->k[i] = (ws->k[i] & keep_sub) | (ws->tmp[i] & use_sub);
        }
        mbcrypto_secure_zero(ws->tmp, sizeof(ws->tmp));
    }
    if (mbcrypto_ct_value_barrier_u64(ct_u256_is_nonzero(ws->k)) == 0ULL) {
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
        goto cleanup;
    }

    /* Step 3: Compute R = [k0]G strictly inside mlocked workspace and branchlessly
     * normalize k = has_even_y(R) ? k0 : n - k0. */
    if (sf_vault_point_mul_base_ct(MBCRYPTO_CURVE_SECP256K1, ws) != 0) {
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
        goto cleanup;
    }
    {
        uint64_t r_y_odd = mbcrypto_ct_value_barrier_u64(ws->phase.rcb.r_y[0] & 1ULL);
        (void)ct_sub_u256(ws->tmp, curve->n, ws->k);
        uint64_t neg_m  = mbcrypto_ct_value_barrier_u64(0ULL - r_y_odd);
        uint64_t keep_m = mbcrypto_ct_value_barrier_u64(~neg_m);
        for (size_t i = 0U; i < 4U; ++i) {
            ws->k[i] = (ws->k[i] & keep_m) | (ws->tmp[i] & neg_m);
        }
        mbcrypto_secure_zero(ws->tmp, sizeof(ws->tmp));
    }
    store_u256_le4_to_be(ws->phase.rcb.r_x, ws->phase.schnorr.r_x_be);
    mbcrypto_secure_zero(ws->phase.rcb.r_x, sizeof(ws->phase.rcb.r_x));
    mbcrypto_secure_zero(ws->phase.rcb.r_y, sizeof(ws->phase.rcb.r_y));

    /* Step 4: e = int(H_chal(R.x || P.x || msg)) mod n; s = (k + e * d') mod n. */
    sha256_init(&ws->phase.schnorr.sha_ctx);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, SF_BIP340_TAG_CHALLENGE, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, SF_BIP340_TAG_CHALLENGE, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, ws->phase.schnorr.r_x_be, 32U, ws->phase.schnorr.sha_w);
    sha256_update_ws(&ws->phase.schnorr.sha_ctx, expected_pub_xonly32, 32U, ws->phase.schnorr.sha_w);
    if (msg_len > 0U) {
        sha256_update_ws(&ws->phase.schnorr.sha_ctx, msg, msg_len, ws->phase.schnorr.sha_w);
    }
    sha256_final_ws(&ws->phase.schnorr.sha_ctx, ws->phase.schnorr.t_be, ws->phase.schnorr.sha_w);

    load_u256_be_to_le4(ws->phase.schnorr.t_be, ws->phase.schnorr.acc);
    {
        uint64_t e_borrow = ct_sub_u256(ws->tmp, ws->phase.schnorr.acc, curve->n);
        uint64_t use_sub  = mbcrypto_ct_value_barrier_u64(0ULL - (1ULL - e_borrow));
        uint64_t keep_sub = mbcrypto_ct_value_barrier_u64(~use_sub);
        for (size_t i = 0U; i < 4U; ++i) {
            ws->phase.schnorr.acc[i] =
                (ws->phase.schnorr.acc[i] & keep_sub) | (ws->tmp[i] & use_sub);
        }
        mbcrypto_secure_zero(ws->tmp, sizeof(ws->tmp));
    }

    /* d_m = d' * R mod n; acc = MontMul(e, d_m) = e * d' mod n; acc = (k + e * d') mod n. */
    ct_mont_mul_u256_ws(ws->d, ws->d, curve->r2_mod_n, curve,
                        ws->phase.schnorr.mont_t, ws->phase.schnorr.mont_diff);
    ct_mont_mul_u256_ws(ws->phase.schnorr.acc, ws->phase.schnorr.acc, ws->d, curve,
                        ws->phase.schnorr.mont_t, ws->phase.schnorr.mont_diff);
    ct_mod_add_u256_ws(ws->phase.schnorr.acc, ws->k, ws->phase.schnorr.acc, curve->n,
                       ws->phase.schnorr.mont_t, ws->phase.schnorr.mont_diff);

    memcpy(out_sig64, ws->phase.schnorr.r_x_be, 32U);
    store_u256_le4_to_be(ws->phase.schnorr.acc, out_sig64 + 32U);
    ret = make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);

cleanup:
    if (!mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 1)) {
        memset(out_sig64, 0, 64U);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    if (ret.code != MBCRYPTO_OK) {
        memset(out_sig64, 0, 64U);
    }
    return ret;
}

mbcrypto_status_t sf_schnorr_vault_sign_bip340_ct(
    uint32_t domain,
    mbcrypto_handle_t d_handle,
    const uint8_t *msg,
    size_t msg_len,
    const uint8_t aux32[32],
    const uint8_t expected_pub_xonly32[32],
    uint8_t out_sig64[64])
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_sig64 != NULL) {
            memset(out_sig64, 0, 64U);
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = sf_schnorr_vault_sign_bip340_ct_impl(
        domain, d_handle, 0, 0ULL, msg, msg_len, aux32, expected_pub_xonly32, out_sig64);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    mbcrypto_test_run_midsign_hook();
#endif
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (out_sig64 != NULL) {
            memset(out_sig64, 0, 64U);
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_schnorr_vault_sign_bip340_ct(
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *msg,
    size_t msg_len,
    const uint8_t aux32[32],
    const uint8_t expected_pub_xonly32[32],
    uint8_t out_sig64[64])
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_sig64 != NULL) {
            memset(out_sig64, 0, 64U);
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = sf_schnorr_vault_sign_bip340_ct_impl(
        MBCRYPTO_DOMAIN_ECDSA_VAULT, token, 1, expected_generation,
        msg, msg_len, aux32, expected_pub_xonly32, out_sig64);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    mbcrypto_test_run_midsign_hook();
#endif
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (out_sig64 != NULL) {
            memset(out_sig64, 0, 64U);
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

/* A1-02: Derive compressed SEC1 pubkey Q = [d]G (33 bytes) AND public-key-only
 * fingerprint SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)
 * strictly inside mlocked sf_sign_workspace_t with ZERO hash of private scalar d
 * and zero secret egress. */
static mbcrypto_status_t mbcrypto_vault_handle_derive_pub_and_fp_ct_impl(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint8_t out_pub_sec1_33[33],
    uint8_t out_fp32[32])
{
    if (out_pub_sec1_33 == NULL || out_fp32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_pub_sec1_33, 0, 33U);
    memset(out_fp32, 0, 32U);

    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;
    mbcrypto_status_t ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    if (!mbcrypto_region_is_admitted_locked(view.region)) {
        uint32_t detail = (view.region->mlocked == 0)
            ? MBCRYPTO_DETAIL_MLOCK_REQUIRED
            : mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t d_idx = 0U;
    mbcrypto_status_t st_d = mbcrypto_secret_resolve_typed_vault_locked(
        &view, token, expected_generation, curve_id, &d_idx);
    if (st_d.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st_d;
    }
    if (view.slots[d_idx].len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
        uint32_t code = mbcrypto_region_is_admitted_locked(&g_vault_region)
            ? MBCRYPTO_ERR_CAPACITY
            : MBCRYPTO_ERR_INTERNAL;
        uint32_t detail = mbcrypto_region_is_admitted_locked(&g_vault_region)
            ? MBCRYPTO_DETAIL_SLOT_EXHAUSTED
            : MBCRYPTO_DETAIL_MLOCK_REQUIRED;
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(code, detail);
    }

    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, d_idx), ws->d);
    for (size_t i = 0U; i < 4U; ++i) {
        ws->k[i] = ws->d[i];
    }
    g_secret_read_count += 1ULL;
    g_secret_in_flight  += 1U;
    pthread_mutex_unlock(&g_secret_mu);

    if ((ct_u256_is_nonzero(ws->d) & ct_sub_u256(ws->tmp, ws->d, curve->n)) != 1ULL) {
        ret = make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
        goto cleanup;
    }
    if (sf_vault_point_mul_base_ct(curve_id, ws) != 0) {
        ret = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_ZERO_SCALAR);
        goto cleanup;
    }

    uint8_t prefix = (uint8_t)(0x02U | (uint8_t)(ws->phase.rcb.r_y[0] & 1ULL));
    store_u256_le4_to_be(ws->phase.rcb.r_x, ws->phase.schnorr.p_x_be);
    /* A1-02: Zero private scalar d and point coordinates BEFORE hashing the public key. */
    mbcrypto_secure_zero(ws->d, sizeof(ws->d));
    mbcrypto_secure_zero(ws->k, sizeof(ws->k));
    mbcrypto_secure_zero(ws->phase.rcb.r_x, sizeof(ws->phase.rcb.r_x));
    mbcrypto_secure_zero(ws->phase.rcb.r_y, sizeof(ws->phase.rcb.r_y));

    /* A1-02: Public-key-only fingerprint:
     * SHA-256("selune:pubkey-fp:v1\0" (20B) || be32(curve_id) (4B) || pub_compressed33 (33B)). */
    uint8_t cid_be[4];
    cid_be[0] = (uint8_t)((curve_id >> 24) & 0xFFU);
    cid_be[1] = (uint8_t)((curve_id >> 16) & 0xFFU);
    cid_be[2] = (uint8_t)((curve_id >> 8)  & 0xFFU);
    cid_be[3] = (uint8_t)(curve_id & 0xFFU);
    sha256_init(&ws->phase.schnorr.sha_ctx);
    sha256_update_ws(
        &ws->phase.schnorr.sha_ctx,
        SF_PUBKEY_FP_DOMAIN, sizeof(SF_PUBKEY_FP_DOMAIN),
        ws->phase.schnorr.sha_w);
    sha256_update_ws(
        &ws->phase.schnorr.sha_ctx,
        cid_be, sizeof(cid_be),
        ws->phase.schnorr.sha_w);
    sha256_update_ws(
        &ws->phase.schnorr.sha_ctx,
        &prefix, 1U,
        ws->phase.schnorr.sha_w);
    sha256_update_ws(
        &ws->phase.schnorr.sha_ctx,
        ws->phase.schnorr.p_x_be, 32U,
        ws->phase.schnorr.sha_w);
    sha256_final_ws(&ws->phase.schnorr.sha_ctx, ws->phase.schnorr.aux_h, ws->phase.schnorr.sha_w);

    out_pub_sec1_33[0] = prefix;
    memcpy(out_pub_sec1_33 + 1U, ws->phase.schnorr.p_x_be, 32U);
    memcpy(out_fp32, ws->phase.schnorr.aux_h, 32U);
    ret = make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);

cleanup:
    if (!mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0)) {
        memset(out_pub_sec1_33, 0, 33U);
        memset(out_fp32, 0, 32U);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    if (ret.code != MBCRYPTO_OK) {
        memset(out_pub_sec1_33, 0, 33U);
        memset(out_fp32, 0, 32U);
    }
    mbcrypto_cancel_restore(old_cancel);
    return ret;
}

mbcrypto_status_t mbcrypto_vault_handle_derive_pub_and_fp_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint8_t out_pub_sec1_33[33],
    uint8_t out_fp32[32])
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_pub_sec1_33 != NULL) {
            memset(out_pub_sec1_33, 0, 33U);
        }
        if (out_fp32 != NULL) {
            memset(out_fp32, 0, 32U);
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = mbcrypto_vault_handle_derive_pub_and_fp_ct_impl(
        curve_id, token, expected_generation, out_pub_sec1_33, out_fp32);
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (out_pub_sec1_33 != NULL) {
            memset(out_pub_sec1_33, 0, 33U);
        }
        if (out_fp32 != NULL) {
            memset(out_fp32, 0, 32U);
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_vault_handle_sign_s_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_s_be32, 0, 32U);
    if (out_was_high_s != NULL) {
        *out_was_high_s = 0;
    }
    if (r_be32 == NULL || digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    if (mbcrypto_curve_order_for_id(curve_id) == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    /* V032-H-005: Enforce pinned retry_idx upper bound before arena access. */
    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
    }

    /* V032-H-014: Route atomically through typed derive_rfc6979_k + sign_scalar_ct
     * (enforcing live generation match, single-use k binding, and verify_r_from_k=1). */
    uint64_t k_tok = 0ULL;
    uint64_t k_gen = 0ULL;
    mbcrypto_status_t dst = mbcrypto_vault_handle_derive_rfc6979_k(
        curve_id, token, expected_generation, digest32,
        retry_idx, MBCRYPTO_ALLOC_STRICT_GUARDED, &k_tok, &k_gen);
    if (dst.code != MBCRYPTO_OK) {
        return dst;
    }

    mbcrypto_status_t sign_st = mbcrypto_vault_handle_sign_scalar_ct(
        curve_id, token, expected_generation, k_tok, k_gen,
        r_be32, digest32, normalize_low_s, out_s_be32, out_was_high_s);

    mbcrypto_status_t free_st = mbcrypto_vault_handle_wipe_and_free(curve_id, k_tok, k_gen);
    if (free_st.code != MBCRYPTO_OK &&
        free_st.detail == MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return free_st;
    }
    if (sign_st.code != MBCRYPTO_OK) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return sign_st;
    }
    if (free_st.code != MBCRYPTO_OK) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return free_st;
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

static mbcrypto_status_t mbcrypto_vault_handle_sign_scalar_ct_impl(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    uint64_t k_token,
    uint64_t k_expected_generation,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_s_be32, 0, 32U);
    if (out_was_high_s != NULL) {
        *out_was_high_s = 0;
    }
    if (r_be32 == NULL || digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t d_idx = 0U;
    uint32_t k_idx = 0U;
    mbcrypto_status_t st_d = mbcrypto_secret_resolve_typed_vault_locked(
        &view, d_token, d_expected_generation, curve_id, &d_idx);
    if (st_d.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st_d;
    }
    mbcrypto_status_t st_k = mbcrypto_secret_resolve_typed_vault_locked(
        &view, k_token, k_expected_generation, curve_id, &k_idx);
    if (st_k.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st_k;
    }
    if (view.slots[d_idx].len != 32U || view.slots[k_idx].len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }

    /* R1-H7a / F-03: Enforce strict RFC 6979 nonce-slot binding and single-use
     * consumption BEFORE computing s. Reject unbound k, reused k, mismatched
     * (d_token, d_gen, curve_id), or mismatched digest32. */
    secret_arena_slot_t *k_slot = &view.slots[k_idx];
    if (d_idx == k_idx || k_slot->rfc6979_bound != 1U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_SECRET);
    }
    if (k_slot->rfc6979_consumed != 0U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_STALE_HANDLE, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    if (k_slot->bound_d_token != d_token ||
        k_slot->bound_d_gen != d_expected_generation ||
        k_slot->bound_curve_id != curve_id) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_SECRET);
    }
    if (mbcrypto_ct_equal32(k_slot->bound_digest32, digest32) != 1) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_INVALID_SECRET);
    }
    if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }

    /* Consume k atomically under g_secret_mu so concurrent/second use always fails. */
    k_slot->rfc6979_consumed = 1U;
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, d_idx), ws->d);
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, k_idx), ws->k);
    g_secret_read_count += 2ULL;
    g_secret_in_flight  += 1U;
    pthread_mutex_unlock(&g_secret_mu);

    /* Compute & verify r_be32 == ([k]G).x mod n in CT, then compute s inside ws. */
    mbcrypto_status_t ret = sf_ecdsa_vault_sign_scalar_ws_compute_ct(
        curve_id, curve, ws, r_be32, digest32, 1, normalize_low_s, out_s_be32, out_was_high_s);

    int wiped_ok = mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0);
    mbcrypto_cancel_restore(old_cancel);

    if (!wiped_ok) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    if (ret.code != MBCRYPTO_OK) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
    }
    return ret;
}

mbcrypto_status_t mbcrypto_vault_handle_sign_scalar_ct(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    uint64_t k_token,
    uint64_t k_expected_generation,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    int old_cancel = mbcrypto_cancel_disable();
    mbcrypto_sigmask_state_t saved_sigmask = mbcrypto_sigmask_enter();
    if (!saved_sigmask.ok) {
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_status_t st = mbcrypto_vault_handle_sign_scalar_ct_impl(
        curve_id, d_token, d_expected_generation, k_token, k_expected_generation,
        r_be32, digest32, normalize_low_s, out_s_be32, out_was_high_s);
#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
    mbcrypto_test_run_midsign_hook();
#endif
    int posture_ok = mbcrypto_sigmask_leave_checked(saved_sigmask);
    if (!posture_ok) {
        if (out_s_be32 != NULL) {
            memset(out_s_be32, 0, 32U);
        }
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        st = make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_NONE);
    }
    mbcrypto_cancel_restore(old_cancel);
    return st;
}

mbcrypto_status_t mbcrypto_vault_handle_derive_rfc6979_k(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    const uint8_t digest32[32],
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_k_token,
    uint64_t *out_k_generation)
{
    if (out_k_token == NULL || out_k_generation == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    *out_k_token = 0ULL;
    *out_k_generation = 0ULL;
    if (digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    if (retry_idx > MBCRYPTO_RFC6979_MAX_RETRY_IDX) {
        return make_status(MBCRYPTO_ERR_OUT_OF_BOUNDS, MBCRYPTO_DETAIL_RETRY_LIMIT);
    }
    mbcrypto_status_t vst = mbcrypto_vault_handle_verify_live_pair(
        curve_id, d_token, d_expected_generation);
    if (vst.code != MBCRYPTO_OK) {
        return vst;
    }
    mbcrypto_handle_t k_tok = 0ULL;
    mbcrypto_status_t dst = mbcrypto_rfc6979_sha256_derive_k_domain(
        MBCRYPTO_DOMAIN_ECDSA_VAULT,
        d_token,
        digest32,
        curve->order_be32,
        retry_idx,
        alloc_flags,
        &k_tok);
    if (dst.code != MBCRYPTO_OK) {
        return dst;
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, k_tok);
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    uint32_t d_idx = 0U;
    mbcrypto_status_t dst_live = mbcrypto_secret_resolve_typed_vault_locked(
        &view, d_token, d_expected_generation, curve_id, &d_idx);
    if (dst_live.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, k_tok);
        return dst_live;
    }
    uint32_t k_idx = 0U;
    mbcrypto_status_t kst = mbcrypto_secret_resolve_live_locked(
        &view, MBCRYPTO_DOMAIN_ECDSA_VAULT, k_tok, &k_idx);
    if (kst.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return kst;
    }
    secret_arena_slot_t *k_slot = &view.slots[k_idx];
    k_slot->curve_id         = curve_id;
    k_slot->rfc6979_bound    = 1U;
    k_slot->rfc6979_consumed = 0U;
    k_slot->bound_curve_id   = curve_id;
    k_slot->bound_retry_idx  = retry_idx;
    k_slot->bound_d_token    = d_token;
    k_slot->bound_d_gen      = d_expected_generation;
    memcpy(k_slot->bound_digest32, digest32, 32U);
    *out_k_token = k_tok;
    *out_k_generation = k_slot->gen_epoch;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_vault_handle_read_u64_le4(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint64_t out4[4])
{
    if (out4 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    out4[0] = 0ULL;
    out4[1] = 0ULL;
    out4[2] = 0ULL;
    out4[3] = 0ULL;

    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }
    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_typed_vault_locked(
        &view, token, expected_generation, curve_id, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st;
    }
    if (view.slots[idx].len != 32U) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH);
    }
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, idx), out4);
    g_secret_read_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

mbcrypto_status_t mbcrypto_vault_handle_wipe_and_free(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    if (mbcrypto_region_is_forked(view.region)) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_FORKED_CHILD);
    }

    int old_cancel = mbcrypto_cancel_disable();
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SHUTTING_DOWN);
    }
    if (!mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        uint32_t detail = mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_typed_vault_locked(
        &view, token, expected_generation, curve_id, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return st;
    }
    secret_arena_slot_t *slot = &view.slots[idx];
    uint8_t *slot_mem = mbcrypto_secret_slot_ptr_from_view(&view, idx);
    int verified_zero = mbcrypto_wipe_and_verify_mem(
        slot_mem, MBCRYPTO_SECRET_ARENA_MAX_LEN, MBCRYPTO_WIPE_CLASS_VAULT_SECRET);

    slot->last_token = token;
    slot->token      = 0ULL;
    slot->curve_id   = 0U;
    slot->mlocked    = 0;
    slot->len        = 0U;
    mbcrypto_secret_slot_clear_rfc6979_binding(slot);
    mbcrypto_record_retired_token(
        view.retired_ring, MBCRYPTO_SECRET_RETIRED_RING_CAP, view.retired_head, token);

    if (!verified_zero) {
        /* V032-H-016: Failed wipe readback permanently quarantines the vault slot. */
        slot->state = SLOT_QUARANTINED;
        pthread_mutex_unlock(&g_secret_mu);
        mbcrypto_cancel_restore(old_cancel);
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }

    if (slot->generation == UINT32_MAX) {
        slot->state = SLOT_EXHAUSTED;
    } else {
        slot->generation += 1U;
        slot->state = SLOT_FREE;
    }
    g_secret_wipe_count += 1ULL;
    pthread_mutex_unlock(&g_secret_mu);
    mbcrypto_cancel_restore(old_cancel);
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
}

int mbcrypto_vault_handle_is_live(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    mbcrypto_status_t st = mbcrypto_vault_handle_verify_live_pair(
        curve_id, token, expected_generation);
    return st.code == MBCRYPTO_OK ? 1 : 0;
}

uint64_t mbcrypto_mbt_vault_handle_alloc_from_bytes(
    uint32_t curve_id,
    const uint8_t *secret32,
    int32_t secret_len,
    uint32_t alloc_flags,
    uint64_t *out_token,
    uint64_t *out_generation)
{
    if (secret_len < 0) {
        if (out_token != NULL) {
            *out_token = 0ULL;
        }
        if (out_generation != NULL) {
            *out_generation = 0ULL;
        }
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    return pack_status(mbcrypto_vault_handle_alloc_from_bytes(
        curve_id, secret32, (size_t)secret_len, alloc_flags, out_token, out_generation));
}

uint64_t mbcrypto_mbt_vault_handle_sign_attempt_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    int32_t normalize_low_s,
    uint8_t *out_r_be32,
    int32_t out_r_len,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    if (out_r_be32 == NULL || out_s_be32 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (digest_len != 32 || out_r_len != 32 || out_s_len != 32) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    int was_high = 0;
    mbcrypto_status_t st = mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
        curve_id, token, expected_generation, digest32, retry_idx,
        normalize_low_s != 0 ? 1 : 0, out_r_be32, out_s_be32, &was_high);
    if (out_was_high_s != NULL) {
        *out_was_high_s = (int32_t)was_high;
    }
    return pack_status(st);
}

uint64_t mbcrypto_mbt_vault_handle_sign_schnorr_bip340_ct(
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *msg,
    int32_t msg_len,
    const uint8_t *aux32,
    int32_t aux_len,
    const uint8_t *expected_pub_xonly32,
    int32_t pub_len,
    uint8_t *out_sig64,
    int32_t out_sig_len)
{
    if (out_sig64 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (msg_len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    if (aux_len != 32 || pub_len != 32 || out_sig_len != 64) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    return pack_status(mbcrypto_schnorr_vault_sign_bip340_ct(
        token, expected_generation, msg, (size_t)msg_len,
        aux32, expected_pub_xonly32, out_sig64));
}

uint64_t mbcrypto_mbt_schnorr_sign_bip340_ct_domain(
    uint32_t domain,
    mbcrypto_handle_t d_handle,
    const uint8_t *msg,
    int32_t msg_len,
    const uint8_t *aux32,
    int32_t aux_len,
    const uint8_t *expected_pub_xonly32,
    int32_t pub_len,
    uint8_t *out_sig64,
    int32_t out_sig_len)
{
    if (out_sig64 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (msg_len < 0) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_NEG_LEN));
    }
    if (aux_len != 32 || pub_len != 32 || out_sig_len != 64) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    return pack_status(sf_schnorr_vault_sign_bip340_ct(
        domain, d_handle, msg, (size_t)msg_len,
        aux32, expected_pub_xonly32, out_sig64));
}

uint64_t mbcrypto_mbt_vault_handle_derive_pub_and_fp_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint8_t *out_pub_sec1_33,
    int32_t out_pub_len,
    uint8_t *out_fp32,
    int32_t out_fp_len)
{
    if (out_pub_sec1_33 == NULL || out_fp32 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (out_pub_len != 33 || out_fp_len != 32) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    return pack_status(mbcrypto_vault_handle_derive_pub_and_fp_ct(
        curve_id, token, expected_generation, out_pub_sec1_33, out_fp32));
}

uint64_t mbcrypto_mbt_vault_handle_sign_s_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (r_len != 32 || digest_len != 32 || out_s_len != 32) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    int was_high = 0;
    mbcrypto_status_t st = mbcrypto_vault_handle_sign_s_rfc6979_ct(
        curve_id, token, expected_generation, r_be32, digest32,
        retry_idx, normalize_low_s != 0 ? 1 : 0, out_s_be32, &was_high);
    if (out_was_high_s != NULL) {
        *out_was_high_s = (int32_t)was_high;
    }
    return pack_status(st);
}

uint64_t mbcrypto_mbt_vault_handle_sign_scalar_ct(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    uint64_t k_token,
    uint64_t k_expected_generation,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return pack_status(make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT));
    }
    if (r_len != 32 || digest_len != 32 || out_s_len != 32) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    int was_high = 0;
    mbcrypto_status_t st = mbcrypto_vault_handle_sign_scalar_ct(
        curve_id, d_token, d_expected_generation, k_token, k_expected_generation,
        r_be32, digest32, normalize_low_s != 0 ? 1 : 0, out_s_be32, &was_high);
    if (out_was_high_s != NULL) {
        *out_was_high_s = (int32_t)was_high;
    }
    return pack_status(st);
}

uint64_t mbcrypto_mbt_vault_handle_derive_rfc6979_k(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_k_token,
    uint64_t *out_k_generation)
{
    if (digest_len != 32) {
        if (out_k_token != NULL) {
            *out_k_token = 0ULL;
        }
        if (out_k_generation != NULL) {
            *out_k_generation = 0ULL;
        }
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    return pack_status(mbcrypto_vault_handle_derive_rfc6979_k(
        curve_id, d_token, d_expected_generation, digest32,
        retry_idx, alloc_flags, out_k_token, out_k_generation));
}

uint64_t mbcrypto_mbt_vault_handle_read_u64_le4(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint64_t *out4,
    int32_t out4_len)
{
    if (out4_len != 4) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH));
    }
    return pack_status(mbcrypto_vault_handle_read_u64_le4(
        curve_id, token, expected_generation, out4));
}

uint64_t mbcrypto_mbt_vault_handle_wipe_and_free(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    return pack_status(mbcrypto_vault_handle_wipe_and_free(
        curve_id, token, expected_generation));
}

int32_t mbcrypto_mbt_vault_handle_is_live(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    return (int32_t)mbcrypto_vault_handle_is_live(
        curve_id, token, expected_generation);
}

/* -------------------------------------------------------------------------- */
/* Compile-Time / Runtime Build Stamp & Source SHA-256 Binding (B6.6)         */
/* -------------------------------------------------------------------------- */

#define MBCRYPTO_STR_EXPAND(x) #x
#define MBCRYPTO_STR(x) MBCRYPTO_STR_EXPAND(x)

_Static_assert(MBCRYPTO_ABI_VERSION == 1U, "keep MBCRYPTO_BAKED_BUILD_FINGERPRINT abi literal in sync");
static const char MBCRYPTO_BAKED_SOURCE_SHA256[] = MBCRYPTO_SOURCE_SHA256;
static const char MBCRYPTO_BAKED_BUILD_FINGERPRINT[] =
    "mbcrypto-v1:abi=1"
    ":sha256=" MBCRYPTO_SOURCE_SHA256
    ":stamp=" MBCRYPTO_STAMP_MODE
    ":lines=" MBCRYPTO_STR(__LINE__);

const char *mbcrypto_c_source_sha256(void) {
    return MBCRYPTO_BAKED_SOURCE_SHA256;
}

const char *sf_mbcrypto_build_fingerprint(void) {
    return MBCRYPTO_BAKED_BUILD_FINGERPRINT;
}

mbcrypto_status_t mbcrypto_verify_source_file_sha256(
    const char *source_path,
    char out_live_hex65[65])
{
    if (source_path == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    if (out_live_hex65 != NULL) {
        memset(out_live_hex65, 0, 65U);
    }
#if defined(__unix__) || defined(__APPLE__)
    int fd = open(source_path, O_RDONLY);
    if (fd < 0) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH);
    }
    sha256_ctx_t ctx;
    sha256_init(&ctx);
    uint8_t buf[4096];
    for (;;) {
        ssize_t n = read(fd, buf, sizeof(buf));
        if (n < 0) {
            if (errno == EINTR) {
                continue;
            }
            (void)close(fd);
            return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH);
        }
        if (n == 0) {
            break;
        }
        sha256_update(&ctx, buf, (size_t)n);
    }
    (void)close(fd);

    uint8_t digest[32];
    sha256_final(&ctx, digest);
    static const char HEX_DIGITS[] = "0123456789abcdef";
    char live_hex[65];
    for (size_t i = 0U; i < 32U; ++i) {
        live_hex[i * 2U]      = HEX_DIGITS[(digest[i] >> 4) & 0x0FU];
        live_hex[i * 2U + 1U] = HEX_DIGITS[digest[i] & 0x0FU];
    }
    live_hex[64] = '\0';
    if (out_live_hex65 != NULL) {
        memcpy(out_live_hex65, live_hex, 65U);
    }

    const char *baked = mbcrypto_c_source_sha256();
    size_t baked_len = strlen(baked);
    if (baked_len != 64U) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH);
    }
    uint8_t diff = 0U;
    for (size_t i = 0U; i < 64U; ++i) {
        diff |= (uint8_t)(baked[i] ^ live_hex[i]);
    }
    if (diff != 0U) {
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH);
    }
    return make_status(MBCRYPTO_OK, MBCRYPTO_DETAIL_NONE);
#else
    (void)source_path;
    return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH);
#endif
}

int32_t mbcrypto_mbt_c_source_sha256(uint8_t *out_buf, int32_t out_cap) {
    if (out_buf == NULL || out_cap <= 0) {
        return 0;
    }
    const char *s = mbcrypto_c_source_sha256();
    size_t n = strlen(s);
    if (n > (size_t)out_cap) {
        n = (size_t)out_cap;
    }
    memcpy(out_buf, s, n);
    return (int32_t)n;
}

int32_t mbcrypto_mbt_build_fingerprint(uint8_t *out_buf, int32_t out_cap) {
    if (out_buf == NULL || out_cap <= 0) {
        return 0;
    }
    const char *s = sf_mbcrypto_build_fingerprint();
    size_t n = strlen(s);
    if (n > (size_t)out_cap) {
        n = (size_t)out_cap;
    }
    memcpy(out_buf, s, n);
    return (int32_t)n;
}

uint64_t mbcrypto_mbt_verify_source_file_sha256(
    const uint8_t *path_utf8,
    int32_t path_len,
    uint8_t *out_live_hex64,
    int32_t out_cap)
{
    if (path_utf8 == NULL || path_len <= 0 || path_len >= 4096) {
        return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT));
    }
    char path_cstr[4096];
    for (int32_t i = 0; i < path_len; ++i) {
        if (path_utf8[i] == 0U) {
            return pack_status(make_status(MBCRYPTO_ERR_INVALID_LEN, MBCRYPTO_DETAIL_LEN_LIMIT));
        }
        path_cstr[i] = (char)path_utf8[i];
    }
    path_cstr[path_len] = '\0';
    char live_hex[65];
    mbcrypto_status_t st = mbcrypto_verify_source_file_sha256(path_cstr, live_hex);
    if (out_live_hex64 != NULL && out_cap >= 64) {
        memcpy(out_live_hex64, live_hex, 64U);
    }
    return pack_status(st);
}

/* -------------------------------------------------------------------------- */
/* Optional Test Hooks (compiled only with -DMBCRYPTO_TEST_HOOKS)             */
/* -------------------------------------------------------------------------- */

#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
void mbcrypto_test_set_force_mlock_fail(int force_fail) {
    atomic_store_explicit(&g_test_force_mlock_fail, force_fail ? 1 : 0, memory_order_release);
}

void mbcrypto_test_set_force_entropy_fail(int force_fail) {
    atomic_store_explicit(&g_test_force_entropy_fail, force_fail ? 1 : 0, memory_order_release);
}

void mbcrypto_test_set_force_scratch_wipe_verify_fail(int force_fail) {
    atomic_store_explicit(
        &g_test_force_scratch_wipe_verify_fail, force_fail ? 1 : 0, memory_order_release);
}

void mbcrypto_test_set_force_wipe_verify_fail_mask(uint32_t fault_mask) {
    atomic_store_explicit(&g_test_force_wipe_verify_fail_mask, fault_mask, memory_order_release);
}

void mbcrypto_test_set_skip_wipe_mask(uint32_t skip_mask) {
    atomic_store_explicit(&g_test_skip_wipe_mask, skip_mask, memory_order_release);
}

int mbcrypto_test_region_state(uint32_t region_kind) {
    if (region_kind == 0U) {
        pthread_mutex_lock(&g_table_mu);
        int st = g_key_region.state;
        pthread_mutex_unlock(&g_table_mu);
        return st;
    }
    pthread_mutex_lock(&g_secret_mu);
    int st = (region_kind == 1U) ? g_secret_region.state : g_vault_region.state;
    pthread_mutex_unlock(&g_secret_mu);
    return st;
}

int mbcrypto_test_region_mlocked(uint32_t region_kind) {
    if (region_kind == 0U) {
        pthread_mutex_lock(&g_table_mu);
        int ml = g_key_region.mlocked;
        pthread_mutex_unlock(&g_table_mu);
        return ml;
    }
    pthread_mutex_lock(&g_secret_mu);
    int ml = (region_kind == 1U) ? g_secret_region.mlocked : g_vault_region.mlocked;
    pthread_mutex_unlock(&g_secret_mu);
    return ml;
}

uint32_t mbcrypto_test_region_last_detail(uint32_t region_kind) {
    if (region_kind == 0U) {
        return atomic_load_explicit(&g_key_region.last_detail, memory_order_acquire);
    }
    const mbcrypto_guarded_region_t *reg =
        (region_kind == 1U) ? &g_secret_region : &g_vault_region;
    return atomic_load_explicit(&reg->last_detail, memory_order_acquire);
}

uint64_t mbcrypto_test_vault_scratch_acquire_count(void) {
    return atomic_load_explicit(&g_test_vault_scratch_acquire_count, memory_order_acquire);
}

uint64_t mbcrypto_test_hmac_ws_acquire_count(void) {
    return atomic_load_explicit(&g_test_hmac_ws_acquire_count, memory_order_acquire);
}

int mbcrypto_test_compute_arena_geometry(
    size_t page_size,
    size_t raw_bytes,
    size_t *out_data_bytes,
    size_t *out_total_bytes)
{
    mbcrypto_arena_geometry_t geom;
    int ok = mbcrypto_compute_arena_geometry(page_size, raw_bytes, &geom);
    if (ok) {
        if (out_data_bytes != NULL) {
            *out_data_bytes = geom.region_data_bytes;
        }
        if (out_total_bytes != NULL) {
            *out_total_bytes = geom.region_total_bytes;
        }
    }
    return ok;
}

void mbcrypto_test_set_force_atfork_fail(int force_fail) {
    atomic_store_explicit(&g_test_force_atfork_fail, force_fail ? 1 : 0, memory_order_release);
}

void mbcrypto_test_set_force_atexit_fail(int force_fail) {
    atomic_store_explicit(&g_test_force_atexit_fail, force_fail ? 1 : 0, memory_order_release);
}

void mbcrypto_test_reset_lifecycle_for_test(void) {
    pthread_mutex_lock(&g_lifecycle_mu);
    atomic_store_explicit(&g_lifecycle_registered, 0, memory_order_release);
    pthread_mutex_unlock(&g_lifecycle_mu);
}

void mbcrypto_test_set_override_page_size(size_t page_size) {
    atomic_store_explicit(&g_test_override_page_size, page_size, memory_order_release);
}

void mbcrypto_test_set_override_rlim_memlock(int active, uint64_t limit_bytes) {
    atomic_store_explicit(&g_test_override_rlim_memlock, limit_bytes, memory_order_release);
    atomic_store_explicit(&g_test_override_rlim_active, active ? 1 : 0, memory_order_release);
}

void mbcrypto_test_set_force_sha256_sw(int force_sw) {
    atomic_store_explicit(&g_test_force_sha256_sw, force_sw ? 1 : 0, memory_order_release);
}

void mbcrypto_test_set_force_sfj_unavailable(int force_unavail) {
    atomic_store_explicit(&g_test_force_sfj_unavailable, force_unavail ? 1 : 0, memory_order_release);
}

void mbcrypto_test_run_atexit_cleanup(void) {
    mbcrypto_arenas_atexit_cleanup();
}

void mbcrypto_test_reset_shutdown_for_test(void) {
    pthread_mutex_lock(&g_secret_mu);
    g_secret_shutting_down = 0;
    pthread_mutex_unlock(&g_secret_mu);

    pthread_mutex_lock(&g_table_mu);
    g_key_shutting_down = 0;
    pthread_mutex_unlock(&g_table_mu);
}

uint32_t mbcrypto_test_key_in_flight_count(void) {
    pthread_mutex_lock(&g_table_mu);
    uint32_t n = g_key_in_flight;
    pthread_mutex_unlock(&g_table_mu);
    return n;
}

uint32_t mbcrypto_test_secret_in_flight_count(void) {
    pthread_mutex_lock(&g_secret_mu);
    uint32_t n = g_secret_in_flight;
    pthread_mutex_unlock(&g_secret_mu);
    return n;
}

int mbcrypto_test_vault_scratch_all_wiped(void) {
    if (mbcrypto_region_is_forked(&g_vault_region)) {
        return 0;
    }
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL)) {
        pthread_mutex_unlock(&g_secret_mu);
        return 0;
    }
    int all_zero = 1;
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS; ++i) {
        if (g_vault_scratch_in_use[i] != MBCRYPTO_SCRATCH_FREE ||
            !mbcrypto_volatile_is_all_zero(
                mbcrypto_vault_scratch_ptr_locked(i),
                MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES)) {
            all_zero = 0;
            break;
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    return all_zero;
}

uint32_t mbcrypto_test_vault_scratch_quarantined_count(void) {
    pthread_mutex_lock(&g_secret_mu);
    uint32_t n = 0U;
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS; ++i) {
        if (g_vault_scratch_in_use[i] == MBCRYPTO_SCRATCH_QUARANTINED) {
            n += 1U;
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    return n;
}

uint8_t mbcrypto_test_vault_scratch_state(uint32_t scratch_idx) {
    if (scratch_idx >= MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS) {
        return 0xFFU;
    }
    pthread_mutex_lock(&g_secret_mu);
    uint8_t st = g_vault_scratch_in_use[scratch_idx];
    pthread_mutex_unlock(&g_secret_mu);
    return st;
}

int mbcrypto_test_hmac_ws_all_wiped(void) {
    if (mbcrypto_region_is_forked(&g_key_region)) {
        return 0;
    }
    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0 || !mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0;
    }
    int all_zero = 1;
    for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
        if (g_hmac_ws_state[i] != MBCRYPTO_SCRATCH_FREE ||
            !mbcrypto_volatile_is_all_zero(
                mbcrypto_hmac_ws_ptr_locked(i),
                sizeof(sf_hmac_keyed_workspace_t))) {
            all_zero = 0;
            break;
        }
    }
    pthread_mutex_unlock(&g_table_mu);
    return all_zero;
}

uint32_t mbcrypto_test_hmac_ws_quarantined_count(void) {
    pthread_mutex_lock(&g_table_mu);
    uint32_t n = 0U;
    for (uint32_t i = 0U; i < MBCRYPTO_HMAC_WORKSPACE_SLOTS; ++i) {
        if (g_hmac_ws_state[i] == MBCRYPTO_SCRATCH_QUARANTINED) {
            n += 1U;
        }
    }
    pthread_mutex_unlock(&g_table_mu);
    return n;
}

uint32_t mbcrypto_test_key_quarantined_count(void) {
    pthread_mutex_lock(&g_table_mu);
    uint32_t n = 0U;
    if (g_slots_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            if (g_slots[i].state == SLOT_QUARANTINED) {
                n += 1U;
            }
        }
    }
    pthread_mutex_unlock(&g_table_mu);
    return n;
}

uint32_t mbcrypto_test_secret_domain_quarantined_count(uint32_t domain) {
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(domain, &view)) {
        return 0U;
    }
    pthread_mutex_lock(&g_secret_mu);
    uint32_t n = 0U;
    if (g_secret_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
            if (view.slots[i].state == SLOT_QUARANTINED) {
                n += 1U;
            }
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    return n;
}

mbcrypto_status_t mbcrypto_test_sign_scalar_with_verify_r_flag(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    uint64_t k_token,
    uint64_t k_expected_generation,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int verify_r_from_k,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s)
{
    if (out_s_be32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_OUT);
    }
    memset(out_s_be32, 0, 32U);
    if (out_was_high_s != NULL) {
        *out_was_high_s = 0;
    }
    if (r_be32 == NULL || digest32 == NULL) {
        return make_status(MBCRYPTO_ERR_NULL_ARG, MBCRYPTO_DETAIL_NULL_MSG);
    }
    const mbcrypto_curve_order_t *curve = mbcrypto_curve_order_for_id(curve_id);
    if (curve == NULL) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_INVALID_CURVE);
    }
    secret_domain_view_t view;
    if (!mbcrypto_secret_get_domain_view(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        return make_status(MBCRYPTO_ERR_INVALID_HANDLE, MBCRYPTO_DETAIL_DOMAIN_MISMATCH);
    }
    uint32_t ws_idx = MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS;
    sf_sign_workspace_t *ws = NULL;
    pthread_mutex_lock(&g_secret_mu);
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        uint32_t detail = (g_secret_shutting_down != 0)
            ? MBCRYPTO_DETAIL_SHUTTING_DOWN
            : mbcrypto_arena_init_failure_detail(view.region);
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_INTERNAL, detail);
    }
    uint32_t d_idx = 0U, k_idx = 0U;
    mbcrypto_status_t st_d = mbcrypto_secret_resolve_typed_vault_locked(
        &view, d_token, d_expected_generation, curve_id, &d_idx);
    if (st_d.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st_d;
    }
    mbcrypto_status_t st_k = mbcrypto_secret_resolve_typed_vault_locked(
        &view, k_token, k_expected_generation, curve_id, &k_idx);
    if (st_k.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return st_k;
    }
    if (!mbcrypto_vault_scratch_acquire_locked(&ws_idx, &ws)) {
        pthread_mutex_unlock(&g_secret_mu);
        return make_status(MBCRYPTO_ERR_CAPACITY, MBCRYPTO_DETAIL_SLOT_EXHAUSTED);
    }
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, d_idx), ws->d);
    load_u256_be_to_le4(mbcrypto_secret_slot_ptr_from_view(&view, k_idx), ws->k);
    g_secret_in_flight += 1U;
    pthread_mutex_unlock(&g_secret_mu);

    mbcrypto_status_t ret = sf_ecdsa_vault_sign_scalar_ws_compute_ct(
        curve_id, curve, ws, r_be32, digest32,
        verify_r_from_k, normalize_low_s, out_s_be32, out_was_high_s);
    if (!mbcrypto_vault_scratch_wipe_and_release(ws_idx, ws, 0)) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
        return make_status(MBCRYPTO_ERR_INTERNAL, MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED);
    }
    if (ret.code != MBCRYPTO_OK) {
        memset(out_s_be32, 0, 32U);
        if (out_was_high_s != NULL) {
            *out_was_high_s = 0;
        }
    }
    return ret;
}

int mbcrypto_secret_verify_wiped_for_test(mbcrypto_handle_t h) {
    return mbcrypto_secret_arena_slot_is_wiped_domain(MBCRYPTO_DOMAIN_GENERAL, h);
}

mbcrypto_handle_t mbcrypto_test_set_secret_slot_generation(
    mbcrypto_handle_t h, uint32_t gen)
{
    if (h == 0ULL || gen == 0U) {
        return 0ULL;
    }
    pthread_mutex_lock(&g_secret_mu);
    secret_domain_view_t view;
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_GENERAL, &view)) {
        pthread_mutex_unlock(&g_secret_mu);
        return 0ULL;
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(
        &view, MBCRYPTO_DOMAIN_GENERAL, h, &idx);
    if (st.code != MBCRYPTO_OK) {
        pthread_mutex_unlock(&g_secret_mu);
        return 0ULL;
    }
    view.slots[idx].generation = gen;
    pthread_mutex_unlock(&g_secret_mu);
    return h;
}

int mbcrypto_test_secret_slot_is_exhausted(mbcrypto_handle_t h) {
    if (h == 0ULL) {
        return 0;
    }
    pthread_mutex_lock(&g_secret_mu);
    secret_domain_view_t view;
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_GENERAL, &view)) {
        pthread_mutex_unlock(&g_secret_mu);
        return 0;
    }
    int exhausted = 0;
    for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
        if ((view.slots[i].token == h || view.slots[i].last_token == h) &&
            view.slots[i].state == SLOT_EXHAUSTED) {
            exhausted = 1;
            break;
        }
    }
    pthread_mutex_unlock(&g_secret_mu);
    return exhausted;
}

const volatile uint8_t *mbcrypto_test_secret_slot_addr(mbcrypto_handle_t h) {
    pthread_mutex_lock(&g_secret_mu);
    secret_domain_view_t view;
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_GENERAL, &view)) {
        pthread_mutex_unlock(&g_secret_mu);
        return NULL;
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(
        &view, MBCRYPTO_DOMAIN_GENERAL, h, &idx);
    const volatile uint8_t *ptr = (st.code == MBCRYPTO_OK)
        ? (const volatile uint8_t *)mbcrypto_secret_slot_ptr_from_view(&view, idx) : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_secret_guard_before_addr(void) {
    pthread_mutex_lock(&g_secret_mu);
    const volatile uint8_t *ptr =
        (g_secret_shutting_down == 0 &&
         mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_GENERAL, NULL))
        ? (const volatile uint8_t *)g_secret_region.mmap_base : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_secret_guard_after_addr(void) {
    pthread_mutex_lock(&g_secret_mu);
    const volatile uint8_t *ptr =
        (g_secret_shutting_down == 0 &&
         mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_GENERAL, NULL))
        ? (const volatile uint8_t *)(g_secret_region.data_base + g_secret_region.data_bytes) : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_vault_slot_addr(mbcrypto_handle_t h) {
    pthread_mutex_lock(&g_secret_mu);
    secret_domain_view_t view;
    if (g_secret_shutting_down != 0 ||
        !mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, &view)) {
        pthread_mutex_unlock(&g_secret_mu);
        return NULL;
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_secret_resolve_live_locked(
        &view, MBCRYPTO_DOMAIN_ECDSA_VAULT, h, &idx);
    const volatile uint8_t *ptr = (st.code == MBCRYPTO_OK)
        ? (const volatile uint8_t *)mbcrypto_secret_slot_ptr_from_view(&view, idx) : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_vault_guard_before_addr(void) {
    pthread_mutex_lock(&g_secret_mu);
    const volatile uint8_t *ptr =
        (g_secret_shutting_down == 0 &&
         mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL))
        ? (const volatile uint8_t *)g_vault_region.mmap_base : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_vault_guard_after_addr(void) {
    pthread_mutex_lock(&g_secret_mu);
    const volatile uint8_t *ptr =
        (g_secret_shutting_down == 0 &&
         mbcrypto_secret_domain_ensure_init_locked(MBCRYPTO_DOMAIN_ECDSA_VAULT, NULL))
        ? (const volatile uint8_t *)(g_vault_region.data_base + g_vault_region.data_bytes) : NULL;
    pthread_mutex_unlock(&g_secret_mu);
    return ptr;
}

void mbcrypto_test_secret_arena_teardown(void) {
    pthread_mutex_lock(&g_secret_mu);
    mbcrypto_region_teardown_locked(&g_secret_region);
    mbcrypto_region_teardown_locked(&g_vault_region);
    (void)mbcrypto_advance_global_epoch();
    if (g_secret_meta_init) {
        mbcrypto_secret_retire_slots_on_teardown_locked(
            g_secret_slots, g_secret_retired_tokens, &g_secret_retired_head);
        mbcrypto_secret_retire_slots_on_teardown_locked(
            g_vault_slots, g_vault_retired_tokens, &g_vault_retired_head);
        for (uint32_t i = 0U; i < MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS; ++i) {
            if (g_secret_slots[i].state == SLOT_QUARANTINED) {
                g_secret_slots[i].state = SLOT_FREE;
            }
            if (g_vault_slots[i].state == SLOT_QUARANTINED) {
                g_vault_slots[i].state = SLOT_FREE;
            }
        }
    }
    memset(g_vault_scratch_in_use, 0, sizeof(g_vault_scratch_in_use));
    g_secret_next_slot = 0U;
    g_vault_next_slot  = 0U;
    pthread_mutex_unlock(&g_secret_mu);
}

const volatile uint8_t *mbcrypto_test_key_slot_addr(mbcrypto_handle_t h) {
    if (h == 0ULL) {
        return NULL;
    }
    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0 || !mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return NULL;
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_key_resolve_live_locked(h, &idx);
    const volatile uint8_t *ptr = NULL;
    if (st.code == MBCRYPTO_OK) {
        key_slot_t *slot = &g_slots[idx];
        pthread_mutex_lock(&slot->mu);
        if (slot->state == SLOT_LIVE && slot->token == h) {
            ptr = (const volatile uint8_t *)mbcrypto_key_slot_ptr_from_base(
                g_key_region.data_base, idx);
        }
        pthread_mutex_unlock(&slot->mu);
    }
    pthread_mutex_unlock(&g_table_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_key_guard_before_addr(void) {
    pthread_mutex_lock(&g_table_mu);
    const volatile uint8_t *ptr =
        (g_key_shutting_down == 0 && mbcrypto_key_arena_ensure_init_locked())
        ? (const volatile uint8_t *)g_key_region.mmap_base : NULL;
    pthread_mutex_unlock(&g_table_mu);
    return ptr;
}

const volatile uint8_t *mbcrypto_test_key_guard_after_addr(void) {
    pthread_mutex_lock(&g_table_mu);
    const volatile uint8_t *ptr =
        (g_key_shutting_down == 0 && mbcrypto_key_arena_ensure_init_locked())
        ? (const volatile uint8_t *)(g_key_region.data_base + g_key_region.data_bytes) : NULL;
    pthread_mutex_unlock(&g_table_mu);
    return ptr;
}

void mbcrypto_test_key_arena_teardown(void) {
    pthread_mutex_lock(&g_table_mu);
    mbcrypto_region_teardown_locked(&g_key_region);
    (void)mbcrypto_advance_global_epoch();
    mbcrypto_key_retire_slots_on_teardown_locked();
    if (g_slots_meta_init) {
        for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
            pthread_mutex_lock(&g_slots[i].mu);
            if (g_slots[i].state == SLOT_QUARANTINED) {
                g_slots[i].state = SLOT_FREE;
            }
            pthread_mutex_unlock(&g_slots[i].mu);
        }
    }
    memset(g_hmac_ws_state, 0, sizeof(g_hmac_ws_state));
    g_next_slot = 0U;
    pthread_mutex_unlock(&g_table_mu);
}

void mbcrypto_test_set_in_flight_hook(mbcrypto_hook_fn fn, void *ctx) {
    pthread_mutex_lock(&g_hook_mu);
    g_hook_fn  = fn;
    g_hook_ctx = ctx;
    pthread_mutex_unlock(&g_hook_mu);
}

void mbcrypto_test_set_midsign_hook(mbcrypto_hook_fn fn, void *ctx) {
    pthread_mutex_lock(&g_hook_mu);
    g_test_midsign_hook_fn  = fn;
    g_test_midsign_hook_ctx = ctx;
    pthread_mutex_unlock(&g_hook_mu);
}

int mbcrypto_test_slot_is_zeroed(mbcrypto_handle_t h) {
    if (h == 0ULL || mbcrypto_region_is_forked(&g_key_region)) {
        return 0;
    }
    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0 || !mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0;
    }
    int zeroed = 0;
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        key_slot_t *slot = &g_slots[i];
        pthread_mutex_lock(&slot->mu);
        if (slot->token == h || slot->last_token == h) {
            const uint8_t *key_block =
                mbcrypto_key_slot_ptr_from_base(g_key_region.data_base, i);
            zeroed = mbcrypto_volatile_is_all_zero(key_block, 64U);
            pthread_mutex_unlock(&slot->mu);
            break;
        }
        pthread_mutex_unlock(&slot->mu);
    }
    pthread_mutex_unlock(&g_table_mu);
    return zeroed;
}

int mbcrypto_test_slot_is_exhausted(mbcrypto_handle_t h) {
    if (h == 0ULL || mbcrypto_region_is_forked(&g_key_region)) {
        return 0;
    }
    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0 || !mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0;
    }
    int exhausted = 0;
    for (uint32_t i = 0U; i < MBCRYPTO_MAX_SLOTS; ++i) {
        key_slot_t *slot = &g_slots[i];
        pthread_mutex_lock(&slot->mu);
        if ((slot->token == h || slot->last_token == h) &&
            slot->state == SLOT_EXHAUSTED) {
            exhausted = 1;
            pthread_mutex_unlock(&slot->mu);
            break;
        }
        pthread_mutex_unlock(&slot->mu);
    }
    pthread_mutex_unlock(&g_table_mu);
    return exhausted;
}

mbcrypto_handle_t mbcrypto_test_set_slot_generation(mbcrypto_handle_t h, uint32_t gen) {
    if (h == 0ULL || gen == 0U || mbcrypto_region_is_forked(&g_key_region)) {
        return 0ULL;
    }
    pthread_mutex_lock(&g_table_mu);
    if (g_key_shutting_down != 0 || !mbcrypto_key_arena_ensure_init_locked()) {
        pthread_mutex_unlock(&g_table_mu);
        return 0ULL;
    }
    uint32_t idx = 0U;
    mbcrypto_status_t st = mbcrypto_key_resolve_live_locked(h, &idx);
    mbcrypto_handle_t updated = 0ULL;
    if (st.code == MBCRYPTO_OK) {
        key_slot_t *slot = &g_slots[idx];
        pthread_mutex_lock(&slot->mu);
        if (slot->state == SLOT_LIVE && slot->token == h) {
            slot->generation = gen;
            updated = h;
        }
        pthread_mutex_unlock(&slot->mu);
    }
    pthread_mutex_unlock(&g_table_mu);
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

void mbcrypto_test_fire_active_panic_trap(void) {
    mbcrypto_internal_panic(99);
}
#endif
