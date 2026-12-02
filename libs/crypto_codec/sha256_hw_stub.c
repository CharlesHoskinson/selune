/*
 * Native-only runtime-detected hardware SHA-256 stub for hoskinson/agentic_crypto_codec.
 *
 * Pure public FIPS 180-4 SHA-256 compression with atomic one-time CPU capability probing:
 *   - aarch64: getauxval(AT_HWCAP) & HWCAP_SHA2 -> ARMv8 Crypto vsha256* intrinsics
 *   - x86_64:  CPUID.7.0:EBX[29] & SSE4.1       -> Intel SHA-NI _mm_sha256* intrinsics
 *   - fallback: portable ISO C11 FIPS 180-4 compression
 *
 * Strictly zero key/signing/custody/secret symbols (safe for verify-only workers).
 */

#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE
#endif

#include <moonbit.h>
#include <stdatomic.h>
#include <stddef.h>
#include <stdint.h>
#include <string.h>

#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
#if defined(__linux__)
#include <sys/auxv.h>
#ifndef HWCAP_SHA2
#define HWCAP_SHA2 (1UL << 6)
#endif
#endif
#include <arm_neon.h>
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
#include <cpuid.h>
#include <immintrin.h>
#endif

static const uint32_t SF_CODEC_SHA256_K[64] = {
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

static inline uint32_t sf_codec_rotr32(uint32_t x, uint32_t n) {
    return (x >> n) | (x << (32U - n));
}

static inline uint32_t sf_codec_load_be32(const uint8_t *p) {
    return ((uint32_t)p[0] << 24) |
           ((uint32_t)p[1] << 16) |
           ((uint32_t)p[2] << 8)  |
           ((uint32_t)p[3]);
}

static inline void sf_codec_store_be32(uint8_t *p, uint32_t v) {
    p[0] = (uint8_t)((v >> 24) & 0xFFU);
    p[1] = (uint8_t)((v >> 16) & 0xFFU);
    p[2] = (uint8_t)((v >> 8)  & 0xFFU);
    p[3] = (uint8_t)(v & 0xFFU);
}

static void sf_codec_sha256_compress_sw(uint32_t state[8], const uint8_t block[64]) {
    uint32_t w[64];
    for (int i = 0; i < 16; ++i) {
        w[i] = sf_codec_load_be32(block + (size_t)i * 4U);
    }
    for (int i = 16; i < 64; ++i) {
        uint32_t s0 = sf_codec_rotr32(w[i - 15], 7U) ^ sf_codec_rotr32(w[i - 15], 18U) ^ (w[i - 15] >> 3U);
        uint32_t s1 = sf_codec_rotr32(w[i - 2], 17U) ^ sf_codec_rotr32(w[i - 2], 19U) ^ (w[i - 2] >> 10U);
        w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }

    uint32_t a = state[0], b = state[1], c = state[2], d = state[3];
    uint32_t e = state[4], f = state[5], g = state[6], h = state[7];

    for (int i = 0; i < 64; ++i) {
        uint32_t S1 = sf_codec_rotr32(e, 6U) ^ sf_codec_rotr32(e, 11U) ^ sf_codec_rotr32(e, 25U);
        uint32_t ch = (e & f) ^ ((~e) & g);
        uint32_t t1 = h + S1 + ch + SF_CODEC_SHA256_K[i] + w[i];
        uint32_t S0 = sf_codec_rotr32(a, 2U) ^ sf_codec_rotr32(a, 13U) ^ sf_codec_rotr32(a, 22U);
        uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
        uint32_t t2 = S0 + maj;

        h = g; g = f; f = e; e = d + t1;
        d = c; c = b; b = a; a = t1 + t2;
    }

    state[0] += a; state[1] += b; state[2] += c; state[3] += d;
    state[4] += e; state[5] += f; state[6] += g; state[7] += h;
}

#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
__attribute__((target("+crypto")))
static void sf_codec_sha256_compress_blocks_armv8(
    uint32_t state[8], const uint8_t *blocks, size_t nblocks)
{
    uint32x4_t abcd = vld1q_u32(state);
    uint32x4_t efgh = vld1q_u32(state + 4);

    const uint32x4_t k0  = vld1q_u32(&SF_CODEC_SHA256_K[ 0]);
    const uint32x4_t k1  = vld1q_u32(&SF_CODEC_SHA256_K[ 4]);
    const uint32x4_t k2  = vld1q_u32(&SF_CODEC_SHA256_K[ 8]);
    const uint32x4_t k3  = vld1q_u32(&SF_CODEC_SHA256_K[12]);
    const uint32x4_t k4  = vld1q_u32(&SF_CODEC_SHA256_K[16]);
    const uint32x4_t k5  = vld1q_u32(&SF_CODEC_SHA256_K[20]);
    const uint32x4_t k6  = vld1q_u32(&SF_CODEC_SHA256_K[24]);
    const uint32x4_t k7  = vld1q_u32(&SF_CODEC_SHA256_K[28]);
    const uint32x4_t k8  = vld1q_u32(&SF_CODEC_SHA256_K[32]);
    const uint32x4_t k9  = vld1q_u32(&SF_CODEC_SHA256_K[36]);
    const uint32x4_t k10 = vld1q_u32(&SF_CODEC_SHA256_K[40]);
    const uint32x4_t k11 = vld1q_u32(&SF_CODEC_SHA256_K[44]);
    const uint32x4_t k12 = vld1q_u32(&SF_CODEC_SHA256_K[48]);
    const uint32x4_t k13 = vld1q_u32(&SF_CODEC_SHA256_K[52]);
    const uint32x4_t k14 = vld1q_u32(&SF_CODEC_SHA256_K[56]);
    const uint32x4_t k15 = vld1q_u32(&SF_CODEC_SHA256_K[60]);

    for (size_t blk = 0U; blk < nblocks; ++blk) {
        const uint8_t *p = blocks + blk * 64U;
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
        uint32x4_t t0 = vaddq_u32(m0, k0);
        uint32x4_t t1 = vaddq_u32(m1, k1);
        uint32x4_t abcd_prev;

#define SF_ARM_STEP(TCUR, TNEXT, MNEXT, KNEXT, M0, M1, M2, M3)       \
        do {                                                         \
            abcd_prev = abcd;                                        \
            abcd = vsha256hq_u32(abcd, efgh, (TCUR));                \
            (M0) = vsha256su0q_u32((M0), (M1));                      \
            efgh = vsha256h2q_u32(efgh, abcd_prev, (TCUR));          \
            (M0) = vsha256su1q_u32((M0), (M2), (M3));                \
            (TNEXT) = vaddq_u32((MNEXT), (KNEXT));                   \
        } while (0)

#define SF_ARM_TAIL(TCUR)                                            \
        do {                                                         \
            abcd_prev = abcd;                                        \
            abcd = vsha256hq_u32(abcd, efgh, (TCUR));                \
            efgh = vsha256h2q_u32(efgh, abcd_prev, (TCUR));          \
        } while (0)

        SF_ARM_STEP(t0, t0, m2, k2,  m0, m1, m2, m3);
        SF_ARM_STEP(t1, t1, m3, k3,  m1, m2, m3, m0);
        SF_ARM_STEP(t0, t0, m0, k4,  m2, m3, m0, m1);
        SF_ARM_STEP(t1, t1, m1, k5,  m3, m0, m1, m2);

        SF_ARM_STEP(t0, t0, m2, k6,  m0, m1, m2, m3);
        SF_ARM_STEP(t1, t1, m3, k7,  m1, m2, m3, m0);
        SF_ARM_STEP(t0, t0, m0, k8,  m2, m3, m0, m1);
        SF_ARM_STEP(t1, t1, m1, k9,  m3, m0, m1, m2);

        SF_ARM_STEP(t0, t0, m2, k10, m0, m1, m2, m3);
        SF_ARM_STEP(t1, t1, m3, k11, m1, m2, m3, m0);
        SF_ARM_STEP(t0, t0, m0, k12, m2, m3, m0, m1);
        SF_ARM_STEP(t1, t1, m1, k13, m3, m0, m1, m2);

        SF_ARM_TAIL(t0); t0 = vaddq_u32(m2, k14);
        SF_ARM_TAIL(t1); t1 = vaddq_u32(m3, k15);
        SF_ARM_TAIL(t0);
        SF_ARM_TAIL(t1);

#undef SF_ARM_STEP
#undef SF_ARM_TAIL

        abcd = vaddq_u32(abcd, abcd_orig);
        efgh = vaddq_u32(efgh, efgh_orig);
    }

    vst1q_u32(state, abcd);
    vst1q_u32(state + 4, efgh);
}
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
__attribute__((target("sha,sse4.1")))
static void sf_codec_sha256_compress_blocks_x86_shani(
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

#define SF_X86_R4(M, KOFF)                                                                    \
        do {                                                                                  \
            msg = _mm_add_epi32((M), _mm_loadu_si128((const __m128i *)(const void *)&SF_CODEC_SHA256_K[(KOFF)])); \
            state1 = _mm_sha256rnds2_epu32(state1, state0, msg);                              \
            msg = _mm_shuffle_epi32(msg, 0x0E);                                               \
            state0 = _mm_sha256rnds2_epu32(state0, state1, msg);                              \
        } while (0)

#define SF_X86_SU(M0, M1, M2, M3)                                                             \
        do {                                                                                  \
            (M0) = _mm_sha256msg1_epu32((M0), (M1));                                          \
            (M0) = _mm_add_epi32((M0), _mm_alignr_epi8((M3), (M2), 4));                       \
            (M0) = _mm_sha256msg2_epu32((M0), (M3));                                          \
        } while (0)

        SF_X86_R4(m0,  0); SF_X86_SU(m0, m1, m2, m3);
        SF_X86_R4(m1,  4); SF_X86_SU(m1, m2, m3, m0);
        SF_X86_R4(m2,  8); SF_X86_SU(m2, m3, m0, m1);
        SF_X86_R4(m3, 12); SF_X86_SU(m3, m0, m1, m2);

        SF_X86_R4(m0, 16); SF_X86_SU(m0, m1, m2, m3);
        SF_X86_R4(m1, 20); SF_X86_SU(m1, m2, m3, m0);
        SF_X86_R4(m2, 24); SF_X86_SU(m2, m3, m0, m1);
        SF_X86_R4(m3, 28); SF_X86_SU(m3, m0, m1, m2);

        SF_X86_R4(m0, 32); SF_X86_SU(m0, m1, m2, m3);
        SF_X86_R4(m1, 36); SF_X86_SU(m1, m2, m3, m0);
        SF_X86_R4(m2, 40); SF_X86_SU(m2, m3, m0, m1);
        SF_X86_R4(m3, 44); SF_X86_SU(m3, m0, m1, m2);

        SF_X86_R4(m0, 48);
        SF_X86_R4(m1, 52);
        SF_X86_R4(m2, 56);
        SF_X86_R4(m3, 60);

#undef SF_X86_R4
#undef SF_X86_SU

        state0 = _mm_add_epi32(state0, state0_orig);
        state1 = _mm_add_epi32(state1, state1_orig);
    }

    tmp = _mm_shuffle_epi32(state0, 0x1B);
    s1 = _mm_shuffle_epi32(state1, 0xB1);
    _mm_storeu_si128((__m128i *)(void *)state, _mm_blend_epi16(tmp, s1, 0xF0));
    _mm_storeu_si128((__m128i *)(void *)(state + 4), _mm_alignr_epi8(s1, tmp, 8));
}
#endif

static _Atomic int g_sf_codec_sha256_hw = 0; /* 0 = unprobed, 1 = sw, 2 = hw */

static int sf_codec_sha256_hw_detect(void) {
    int cached = atomic_load_explicit(&g_sf_codec_sha256_hw, memory_order_relaxed);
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
    atomic_store_explicit(&g_sf_codec_sha256_hw, has_hw ? 2 : 1, memory_order_relaxed);
    return has_hw;
}

static void sf_codec_sha256_compress_blocks_impl(
    uint32_t state[8], const uint8_t *blocks, size_t nblocks)
{
    if (nblocks == 0U) {
        return;
    }
#if !defined(__CPROVER__) && !defined(CPROVER) && defined(__aarch64__) && (defined(__GNUC__) || defined(__clang__))
    if (sf_codec_sha256_hw_detect()) {
        sf_codec_sha256_compress_blocks_armv8(state, blocks, nblocks);
        return;
    }
#elif !defined(__CPROVER__) && !defined(CPROVER) && (defined(__x86_64__) || defined(_M_X64)) && (defined(__GNUC__) || defined(__clang__))
    if (sf_codec_sha256_hw_detect()) {
        sf_codec_sha256_compress_blocks_x86_shani(state, blocks, nblocks);
        return;
    }
#endif
    for (size_t i = 0U; i < nblocks; ++i) {
        sf_codec_sha256_compress_sw(state, blocks + i * 64U);
    }
}

MOONBIT_FFI_EXPORT
void sf_codec_sha256_bytes(const uint8_t *data, int32_t len, uint8_t *out32) {
    if (out32 == NULL || len < 0) {
        return;
    }
    size_t ulen = (size_t)len;
    uint32_t state[8] = {
        0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
        0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U
    };
    size_t full_blocks = ulen >> 6;
    if (full_blocks > 0U) {
        sf_codec_sha256_compress_blocks_impl(state, data, full_blocks);
    }
    size_t offset = full_blocks << 6;
    size_t rem = ulen - offset;
    uint8_t tail[64];
    if (rem > 0U) {
        memcpy(tail, data + offset, rem);
    }
    tail[rem] = 0x80U;
    size_t tail_pos = rem + 1U;
    if (tail_pos > 56U) {
        memset(tail + tail_pos, 0, 64U - tail_pos);
        sf_codec_sha256_compress_blocks_impl(state, tail, 1U);
        tail_pos = 0U;
    }
    memset(tail + tail_pos, 0, 56U - tail_pos);
    uint64_t total_bits = (uint64_t)ulen * 8ULL;
    for (int i = 0; i < 8; ++i) {
        tail[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xFFU);
    }
    sf_codec_sha256_compress_blocks_impl(state, tail, 1U);
    for (int i = 0; i < 8; ++i) {
        sf_codec_store_be32(out32 + (size_t)i * 4U, state[i]);
    }
}

MOONBIT_FFI_EXPORT
void sf_codec_sha256_update_and_pad(
    uint32_t *state8, const uint8_t *data, int32_t len, uint64_t prefix_bytes)
{
    if (state8 == NULL || len < 0) {
        return;
    }
    size_t ulen = (size_t)len;
    size_t full_blocks = ulen >> 6;
    if (full_blocks > 0U) {
        sf_codec_sha256_compress_blocks_impl(state8, data, full_blocks);
    }
    size_t offset = full_blocks << 6;
    size_t rem = ulen - offset;
    uint8_t tail[64];
    if (rem > 0U) {
        memcpy(tail, data + offset, rem);
    }
    tail[rem] = 0x80U;
    size_t tail_pos = rem + 1U;
    if (tail_pos > 56U) {
        memset(tail + tail_pos, 0, 64U - tail_pos);
        sf_codec_sha256_compress_blocks_impl(state8, tail, 1U);
        tail_pos = 0U;
    }
    memset(tail + tail_pos, 0, 56U - tail_pos);
    uint64_t total_bits = (prefix_bytes + (uint64_t)ulen) * 8ULL;
    for (int i = 0; i < 8; ++i) {
        tail[56 + i] = (uint8_t)((total_bits >> (56 - i * 8)) & 0xFFU);
    }
    sf_codec_sha256_compress_blocks_impl(state8, tail, 1U);
}

MOONBIT_FFI_EXPORT
void sf_codec_sha256_compress_blocks_slice(
    uint32_t *state8, const uint8_t *src, int32_t offset, int32_t nblocks)
{
    if (state8 == NULL || src == NULL || offset < 0 || nblocks <= 0) {
        return;
    }
    sf_codec_sha256_compress_blocks_impl(state8, src + (size_t)offset, (size_t)nblocks);
}

MOONBIT_FFI_EXPORT
void sf_codec_sha256_compress_words(
    uint32_t *state8,
    uint32_t w0, uint32_t w1, uint32_t w2, uint32_t w3,
    uint32_t w4, uint32_t w5, uint32_t w6, uint32_t w7,
    uint32_t w8, uint32_t w9, uint32_t w10, uint32_t w11,
    uint32_t w12, uint32_t w13, uint32_t w14, uint32_t w15)
{
    if (state8 == NULL) {
        return;
    }
    uint8_t block[64];
    sf_codec_store_be32(block +  0U, w0);  sf_codec_store_be32(block +  4U, w1);
    sf_codec_store_be32(block +  8U, w2);  sf_codec_store_be32(block + 12U, w3);
    sf_codec_store_be32(block + 16U, w4);  sf_codec_store_be32(block + 20U, w5);
    sf_codec_store_be32(block + 24U, w6);  sf_codec_store_be32(block + 28U, w7);
    sf_codec_store_be32(block + 32U, w8);  sf_codec_store_be32(block + 36U, w9);
    sf_codec_store_be32(block + 40U, w10); sf_codec_store_be32(block + 44U, w11);
    sf_codec_store_be32(block + 48U, w12); sf_codec_store_be32(block + 52U, w13);
    sf_codec_store_be32(block + 56U, w14); sf_codec_store_be32(block + 60U, w15);
    sf_codec_sha256_compress_blocks_impl(state8, block, 1U);
}
