/*
 * Silverfire Public Verify-Only Chunked Batch Verification & BIP-340 Schnorr
 * Randomized 128-bit GLV Pippenger MSM (R9)
 *
 * Strictly public translation unit (compiles cleanly on BOTH aarch64 & x86_64):
 * - ZERO secret, CT, comb, vault, signing, or DIT code or symbols.
 * - ZERO dynamic memory allocation (bounded stack workspace for <= 256 items).
 * - ECDSA (secp256k1 CIP-49 / Bitcoin DER, NIST P-256 DER):
 *     * Filters malformed, out-of-range, high-S, and r==0/s==0 lanes up front.
 *     * Executes Montgomery batch s_i^-1 mod n across active nonzero lanes
 *       (1 SafeGCD62 modinv + 3*(M-1) modular multiplications).
 *     * Reuses chunk-local parsed public key Q-tables (and batches P-256 Q-table
 *       Z^-1 across unique keys) for exact per-index verification verdicts.
 * - BIP-340 Schnorr (secp256k1):
 *     * Filters malformed framing/pubkey/range/non-QR r lanes up front.
 *     * Draws fresh 128-bit nonzero OS CSPRNG weights (a_0 = 1, a_i uniform in
 *       [1, 2^128 - 1]) via getrandom() (/dev/urandom fallback on ENOSYS) AFTER
 *       fixing the active chunk.
 *     * Evaluates (sum a_i s_i) G + sum (-a_i) R_i + sum (-(a_i e_i) mod n) P_i == O
 *       via GLV split + signed-window Pippenger XYZZ MSM + w=13 G/phi(G) table.
 *     * AUTOMATICALLY falls back to exact per-index serial BIP-340 verification
 *       on ANY batch failure, unavailable CSPRNG, or M < 4 active lanes so
 *       per-index verdicts are 100% deterministic, exact, and W-invariant.
 */

#ifndef SFJ_PUB_ONLY
#define SFJ_PUB_ONLY 1
#endif
#ifndef SFJ_SECP_PUB_ONLY
#define SFJ_SECP_PUB_ONLY 1
#endif
#ifndef SFJ_P256_PUB_ONLY
#define SFJ_P256_PUB_ONLY 1
#endif

#if !defined(_POSIX_C_SOURCE) && !defined(_GNU_SOURCE)
#define _POSIX_C_SOURCE 200809L
#endif

#include <errno.h>
#include <fcntl.h>
#ifdef SFJ_TEST_HOOKS
#include <stdatomic.h>
#endif
#include <stddef.h>
#include <stdint.h>
#include <string.h>
#include <unistd.h>
#if defined(__linux__)
#include <sys/random.h>
#endif

#include "sf_jasmin_abi.h"
#include "sf_precomp_secp.h"
#include "sf_precomp_p256.h"

#ifndef SFB_MAX_CHUNK
#define SFB_MAX_CHUNK 256U
#endif

#if defined(__GNUC__) || defined(__clang__)
#define SFB_INLINE static inline __attribute__((always_inline, unused))
#define SFB_NOINLINE static __attribute__((noinline))
#else
#define SFB_INLINE static inline
#define SFB_NOINLINE static
#endif

typedef unsigned __int128 sfb_u128_t;

/* =========================================================================
 * Portable Byte / Integer Helpers
 * ========================================================================= */

SFB_INLINE uint32_t sfb_load_le32(const uint8_t *p)
{
    return ((uint32_t)p[0]) |
           ((uint32_t)p[1] << 8) |
           ((uint32_t)p[2] << 16) |
           ((uint32_t)p[3] << 24);
}

SFB_INLINE uint32_t sfb_load_be32(const uint8_t *p)
{
    return ((uint32_t)p[0] << 24) |
           ((uint32_t)p[1] << 16) |
           ((uint32_t)p[2] << 8) |
           ((uint32_t)p[3]);
}

SFB_INLINE void sfb_store_be32(uint8_t *p, uint32_t v)
{
    p[0] = (uint8_t)(v >> 24);
    p[1] = (uint8_t)(v >> 16);
    p[2] = (uint8_t)(v >> 8);
    p[3] = (uint8_t)(v);
}

SFB_INLINE uint64_t sfb_load_be64(const uint8_t *p)
{
    return ((uint64_t)p[0] << 56) |
           ((uint64_t)p[1] << 48) |
           ((uint64_t)p[2] << 40) |
           ((uint64_t)p[3] << 32) |
           ((uint64_t)p[4] << 24) |
           ((uint64_t)p[5] << 16) |
           ((uint64_t)p[6] << 8) |
           ((uint64_t)p[7]);
}

SFB_INLINE uint64_t sfb_load_le64(const uint8_t *p)
{
    return ((uint64_t)p[0]) |
           ((uint64_t)p[1] << 8) |
           ((uint64_t)p[2] << 16) |
           ((uint64_t)p[3] << 24) |
           ((uint64_t)p[4] << 32) |
           ((uint64_t)p[5] << 40) |
           ((uint64_t)p[6] << 48) |
           ((uint64_t)p[7] << 56);
}

SFB_INLINE void sfb_store_be64(uint8_t *p, uint64_t v)
{
    p[0] = (uint8_t)(v >> 56);
    p[1] = (uint8_t)(v >> 48);
    p[2] = (uint8_t)(v >> 40);
    p[3] = (uint8_t)(v >> 32);
    p[4] = (uint8_t)(v >> 24);
    p[5] = (uint8_t)(v >> 16);
    p[6] = (uint8_t)(v >> 8);
    p[7] = (uint8_t)(v);
}

SFB_INLINE void sfb_be32_to_le4(const uint8_t in[32], uint64_t out[4])
{
    out[3] = sfb_load_be64(in + 0U);
    out[2] = sfb_load_be64(in + 8U);
    out[1] = sfb_load_be64(in + 16U);
    out[0] = sfb_load_be64(in + 24U);
}

SFB_INLINE void sfb_le4_to_be32(const uint64_t in[4], uint8_t out[32])
{
    sfb_store_be64(out + 0U, in[3]);
    sfb_store_be64(out + 8U, in[2]);
    sfb_store_be64(out + 16U, in[1]);
    sfb_store_be64(out + 24U, in[0]);
}

SFB_INLINE int sfb_u256_is_zero(const uint64_t a[4])
{
    return (a[0] | a[1] | a[2] | a[3]) == 0ULL;
}

SFB_INLINE int sfb_u256_lt(const uint64_t a[4], const uint64_t b[4])
{
    if (a[3] != b[3]) return a[3] < b[3];
    if (a[2] != b[2]) return a[2] < b[2];
    if (a[1] != b[1]) return a[1] < b[1];
    return a[0] < b[0];
}

SFB_INLINE int sfb_u256_eq(const uint64_t a[4], const uint64_t b[4])
{
    return ((a[0] ^ b[0]) | (a[1] ^ b[1]) | (a[2] ^ b[2]) | (a[3] ^ b[3])) == 0ULL;
}

SFB_INLINE void sfb_u256_copy(uint64_t dst[4], const uint64_t src[4])
{
    dst[0] = src[0];
    dst[1] = src[1];
    dst[2] = src[2];
    dst[3] = src[3];
}

#if defined(__clang__) && (defined(__aarch64__) || defined(__x86_64__))
#define SFB_HAS_ADDC 1
SFB_INLINE uint64_t sfb_addc(uint64_t a, uint64_t b, uint64_t ci, uint64_t *co)
{
    unsigned long c_out;
    unsigned long res = __builtin_addcl((unsigned long)a, (unsigned long)b,
                                        (unsigned long)ci, &c_out);
    *co = (uint64_t)c_out;
    return (uint64_t)res;
}
SFB_INLINE uint64_t sfb_subc(uint64_t a, uint64_t b, uint64_t bi, uint64_t *bo)
{
    unsigned long b_out;
    unsigned long res = __builtin_subcl((unsigned long)a, (unsigned long)b,
                                        (unsigned long)bi, &b_out);
    *bo = (uint64_t)b_out;
    return (uint64_t)res;
}
#else
SFB_INLINE uint64_t sfb_addc(uint64_t a, uint64_t b, uint64_t ci, uint64_t *co)
{
    sfb_u128_t s = (sfb_u128_t)a + (sfb_u128_t)b + (sfb_u128_t)ci;
    *co = (uint64_t)(s >> 64);
    return (uint64_t)s;
}
SFB_INLINE uint64_t sfb_subc(uint64_t a, uint64_t b, uint64_t bi, uint64_t *bo)
{
    sfb_u128_t d = (sfb_u128_t)a - (sfb_u128_t)b - (sfb_u128_t)bi;
    *bo = (uint64_t)(d >> 127);
    return (uint64_t)d;
}
#endif

/* =========================================================================
 * OS CSPRNG (Fresh 128-bit Nonzero Weights for BIP-340 Batch Verification)
 * ========================================================================= */

static int sfb_os_rng_bytes(uint8_t *buf, size_t len)
{
#if defined(__CPROVER__) || defined(__CPROVER)
    extern int sfb_cbmc_os_rng_shim(uint8_t *buf, size_t len);
    return sfb_cbmc_os_rng_shim(buf, len);
#else
    size_t off = 0U;
#if defined(__linux__)
    int use_urandom = 0;
    while (off < len) {
        ssize_t n = getrandom(buf + off, len - off, 0U);
        if (n > 0) {
            off += (size_t)n;
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else if (n < 0 && errno == ENOSYS) {
            use_urandom = 1;
            break;
        } else {
            return -1;
        }
    }
    if (!use_urandom) {
        return 0;
    }
#endif
    int fd = open("/dev/urandom", O_RDONLY | O_CLOEXEC);
    if (fd < 0) {
        return -1;
    }
    while (off < len) {
        ssize_t n = read(fd, buf + off, len - off);
        if (n > 0) {
            off += (size_t)n;
        } else if (n < 0 && errno == EINTR) {
            continue;
        } else {
            close(fd);
            return -1;
        }
    }
    close(fd);
    return 0;
#endif
}

/* =========================================================================
 * Portable Public SHA-256 (for BIP-340 Tagged Challenge Hash)
 * ========================================================================= */

static const uint32_t SFB_SHA256_K[64] = {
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

/* SHA256("BIP0340/challenge") repeated twice (64-byte tagged prefix block). */
static const uint8_t SFB_BIP340_CHALLENGE_PREFIX[64] = {
    0x7b, 0xb5, 0x2d, 0x7a, 0x9f, 0xef, 0x58, 0x32,
    0x3e, 0xb1, 0xbf, 0x7a, 0x40, 0x7d, 0xb3, 0x82,
    0xd2, 0xf3, 0xf2, 0xd8, 0x1b, 0xb1, 0x22, 0x4f,
    0x49, 0xfe, 0x51, 0x8f, 0x6d, 0x48, 0xd3, 0x7c,
    0x7b, 0xb5, 0x2d, 0x7a, 0x9f, 0xef, 0x58, 0x32,
    0x3e, 0xb1, 0xbf, 0x7a, 0x40, 0x7d, 0xb3, 0x82,
    0xd2, 0xf3, 0xf2, 0xd8, 0x1b, 0xb1, 0x22, 0x4f,
    0x49, 0xfe, 0x51, 0x8f, 0x6d, 0x48, 0xd3, 0x7c
};

SFB_INLINE uint32_t sfb_rotr32(uint32_t x, uint32_t n)
{
    return (x >> n) | (x << (32U - n));
}

static void sfb_sha256_compress(uint32_t st[8], const uint8_t blk[64])
{
    uint32_t w[64];
    for (int i = 0; i < 16; ++i) {
        w[i] = sfb_load_be32(blk + (size_t)i * 4U);
    }
    for (int i = 16; i < 64; ++i) {
        uint32_t s0 = sfb_rotr32(w[i - 15], 7U) ^ sfb_rotr32(w[i - 15], 18U) ^ (w[i - 15] >> 3);
        uint32_t s1 = sfb_rotr32(w[i - 2], 17U) ^ sfb_rotr32(w[i - 2], 19U) ^ (w[i - 2] >> 10);
        w[i] = w[i - 16] + s0 + w[i - 7] + s1;
    }

    uint32_t a = st[0], b = st[1], c = st[2], d = st[3];
    uint32_t e = st[4], f = st[5], g = st[6], h = st[7];

    for (int i = 0; i < 64; ++i) {
        uint32_t S1 = sfb_rotr32(e, 6U) ^ sfb_rotr32(e, 11U) ^ sfb_rotr32(e, 25U);
        uint32_t ch = (e & f) ^ ((~e) & g);
        uint32_t t1 = h + S1 + ch + SFB_SHA256_K[i] + w[i];
        uint32_t S0 = sfb_rotr32(a, 2U) ^ sfb_rotr32(a, 13U) ^ sfb_rotr32(a, 22U);
        uint32_t maj = (a & b) ^ (a & c) ^ (b & c);
        uint32_t t2 = S0 + maj;

        h = g; g = f; f = e; e = d + t1;
        d = c; c = b; b = a; a = t1 + t2;
    }

    st[0] += a; st[1] += b; st[2] += c; st[3] += d;
    st[4] += e; st[5] += f; st[6] += g; st[7] += h;
}

static void sfb_bip340_init_midstate(uint32_t mid[8])
{
    mid[0] = 0x6a09e667U; mid[1] = 0xbb67ae85U;
    mid[2] = 0x3c6ef372U; mid[3] = 0xa54ff53aU;
    mid[4] = 0x510e527fU; mid[5] = 0x9b05688cU;
    mid[6] = 0x1f83d9abU; mid[7] = 0x5be0cd19U;
    sfb_sha256_compress(mid, SFB_BIP340_CHALLENGE_PREFIX);
}

static void sfb_bip340_challenge_hash(const uint32_t mid[8],
                                      const uint8_t r32[32],
                                      const uint8_t pk32[32],
                                      const uint8_t *msg,
                                      size_t msg_len,
                                      size_t max_msg_len,
                                      uint8_t out32[32])
{
#ifdef __CPROVER__
    __CPROVER_assert(msg_len <= max_msg_len, "BIP-340 challenge msg_len <= max_msg_len");
    /* Preserve pointer/bounds checks on mid, r32, pk32, msg, and out32 without
     * unrolling 88x64 rounds of SHA-256 over >64B chunk buffers (sfb_sha256_compress
     * is directly verified by CBMC on a symbolic 64-byte block in the harness). */
    uint8_t mix = (uint8_t)(mid[0] ^ r32[0] ^ r32[31] ^ pk32[0] ^ pk32[31]);
    if (msg_len > 0U) {
        mix ^= msg[0] ^ msg[msg_len - 1U];
    }
    for (size_t i = 0U; i < 32U; ++i) {
        out32[i] = (i == 31U) ? (uint8_t)(mix | 1U) : 0U;
    }
    return;
#endif
    uint32_t st[8];
    uint8_t blk[64];
    for (int i = 0; i < 8; ++i) st[i] = mid[i];

    /* Block 1: r32 || pk32 (exact 64 bytes). */
    memcpy(blk, r32, 32U);
    memcpy(blk + 32U, pk32, 32U);
    sfb_sha256_compress(st, blk);

    /* Stream msg in 64-byte blocks (statically bounded by max_msg_len >= msg_len). */
    size_t off = 0U;
    while (off <= max_msg_len && msg_len - off >= 64U) {
        sfb_sha256_compress(st, msg + off);
        off += 64U;
    }

    size_t rem = msg_len - off;
    memset(blk, 0, sizeof(blk));
    if (rem > 0U) {
        memcpy(blk, msg + off, rem);
    }
    blk[rem] = 0x80U;
    if (rem >= 56U) {
        sfb_sha256_compress(st, blk);
        memset(blk, 0, sizeof(blk));
    }
    uint64_t total_bits = (128ULL + (uint64_t)msg_len) * 8ULL;
    sfb_store_be64(blk + 56U, total_bits);
    sfb_sha256_compress(st, blk);

    for (int i = 0; i < 8; ++i) {
        sfb_store_be32(out32 + (size_t)i * 4U, st[i]);
    }
}

/* =========================================================================
 * Shared Variable-Time 62-bit SafeGCD (STRICTLY PUBLIC)
 * ========================================================================= */

#define SFB_SG_M62 0x3fffffffffffffffULL

typedef struct {
    int64_t u, v, q, r;
} sfb_sg_trans_t;

typedef struct {
    int64_t v[5];
} sfb_sg_s62_t;

static inline int64_t sfb_sg_divsteps_62(int64_t eta,
                                         uint64_t f0,
                                         uint64_t g0,
                                         sfb_sg_trans_t *t,
                                         int *ok_out)
{
    uint64_t u = 1ULL, v = 0ULL, q = 0ULL, r = 1ULL;
    uint64_t f = f0, g = g0;
    int i = 62;

    for (int iter = 0; iter < 64; ++iter) {
        int zeros = (g == 0ULL) ? i : __builtin_ctzll(g);
        if (zeros > i) zeros = i;
        g >>= zeros;
        u <<= zeros;
        v <<= zeros;
        eta -= zeros;
        i -= zeros;
        if (i == 0) break;
        if (eta < 0) {
            uint64_t tmp;
            eta = -eta;
            tmp = f; f = g; g = (uint64_t)(-(int64_t)tmp);
            tmp = u; u = q; q = (uint64_t)(-(int64_t)tmp);
            tmp = v; v = r; r = (uint64_t)(-(int64_t)tmp);
        }
        int limit = ((int)eta + 1 > i) ? i : (int)eta + 1;
        uint64_t m = ((~0ULL) >> (64 - limit)) & 63ULL;
        uint64_t w = (f * g * (f * f - 2ULL)) & m;
        g += f * w;
        q += u * w;
        r += v * w;
    }
#if defined(__CPROVER__) || defined(__CPROVER)
    __CPROVER_assert(i == 0, "sfb_sg_divsteps_62 completed all 62 steps");
#endif
    if (i != 0) {
        *ok_out = 0;
        t->u = 0; t->v = 0; t->q = 0; t->r = 0;
        return eta;
    }
    *ok_out = 1;
    t->u = (int64_t)u;
    t->v = (int64_t)v;
    t->q = (int64_t)q;
    t->r = (int64_t)r;
    return eta;
}

static inline void sfb_sg_update_de(sfb_sg_s62_t *d,
                                    sfb_sg_s62_t *e,
                                    const sfb_sg_trans_t *t,
                                    const int64_t mod[5],
                                    uint64_t modinv62)
{
    const int64_t M62 = (int64_t)SFB_SG_M62;
    const int64_t u = t->u, v = t->v, q = t->q, r = t->r;
    int64_t d0 = d->v[0], d1 = d->v[1], d2 = d->v[2], d3 = d->v[3], d4 = d->v[4];
    int64_t e0 = e->v[0], e1 = e->v[1], e2 = e->v[2], e3 = e->v[3], e4 = e->v[4];

    int64_t sd = d4 >> 63;
    int64_t se = e4 >> 63;
    int64_t md = (u & sd) + (v & se);
    int64_t me = (q & sd) + (r & se);

    __int128 cd = (__int128)u * d0 + (__int128)v * e0;
    __int128 ce = (__int128)q * d0 + (__int128)r * e0;
    md -= (int64_t)(((modinv62 * (uint64_t)cd) + (uint64_t)md) & SFB_SG_M62);
    me -= (int64_t)(((modinv62 * (uint64_t)ce) + (uint64_t)me) & SFB_SG_M62);

    cd += (__int128)mod[0] * md;
    ce += (__int128)mod[0] * me;
    cd >>= 62; ce >>= 62;

    cd += (__int128)u * d1 + (__int128)v * e1 + (__int128)mod[1] * md;
    ce += (__int128)q * d1 + (__int128)r * e1 + (__int128)mod[1] * me;
    d->v[0] = (int64_t)cd & M62; cd >>= 62;
    e->v[0] = (int64_t)ce & M62; ce >>= 62;

    cd += (__int128)u * d2 + (__int128)v * e2 + (__int128)mod[2] * md;
    ce += (__int128)q * d2 + (__int128)r * e2 + (__int128)mod[2] * me;
    d->v[1] = (int64_t)cd & M62; cd >>= 62;
    e->v[1] = (int64_t)ce & M62; ce >>= 62;

    cd += (__int128)u * d3 + (__int128)v * e3 + (__int128)mod[3] * md;
    ce += (__int128)q * d3 + (__int128)r * e3 + (__int128)mod[3] * me;
    d->v[2] = (int64_t)cd & M62; cd >>= 62;
    e->v[2] = (int64_t)ce & M62; ce >>= 62;

    cd += (__int128)u * d4 + (__int128)v * e4 + (__int128)mod[4] * md;
    ce += (__int128)q * d4 + (__int128)r * e4 + (__int128)mod[4] * me;
    d->v[3] = (int64_t)cd & M62; cd >>= 62;
    e->v[3] = (int64_t)ce & M62; ce >>= 62;

    d->v[4] = (int64_t)cd;
    e->v[4] = (int64_t)ce;
}

static inline void sfb_sg_update_fg(sfb_sg_s62_t *f,
                                    sfb_sg_s62_t *g,
                                    const sfb_sg_trans_t *t)
{
    const int64_t M62 = (int64_t)SFB_SG_M62;
    const int64_t u = t->u, v = t->v, q = t->q, r = t->r;
    int64_t f0 = f->v[0], f1 = f->v[1], f2 = f->v[2], f3 = f->v[3], f4 = f->v[4];
    int64_t g0 = g->v[0], g1 = g->v[1], g2 = g->v[2], g3 = g->v[3], g4 = g->v[4];

    __int128 cf = (__int128)u * f0 + (__int128)v * g0;
    __int128 cg = (__int128)q * f0 + (__int128)r * g0;
    cf >>= 62; cg >>= 62;

    cf += (__int128)u * f1 + (__int128)v * g1;
    cg += (__int128)q * f1 + (__int128)r * g1;
    f->v[0] = (int64_t)cf & M62; cf >>= 62;
    g->v[0] = (int64_t)cg & M62; cg >>= 62;

    cf += (__int128)u * f2 + (__int128)v * g2;
    cg += (__int128)q * f2 + (__int128)r * g2;
    f->v[1] = (int64_t)cf & M62; cf >>= 62;
    g->v[1] = (int64_t)cg & M62; cg >>= 62;

    cf += (__int128)u * f3 + (__int128)v * g3;
    cg += (__int128)q * f3 + (__int128)r * g3;
    f->v[2] = (int64_t)cf & M62; cf >>= 62;
    g->v[2] = (int64_t)cg & M62; cg >>= 62;

    cf += (__int128)u * f4 + (__int128)v * g4;
    cg += (__int128)q * f4 + (__int128)r * g4;
    f->v[3] = (int64_t)cf & M62; cf >>= 62;
    g->v[3] = (int64_t)cg & M62; cg >>= 62;

    f->v[4] = (int64_t)cf;
    g->v[4] = (int64_t)cg;
}

static int sfb_modinv62_var(uint64_t out[4],
                            const uint64_t x[4],
                            const int64_t mod[5],
                            uint64_t modinv62)
{
    if (sfb_u256_is_zero(x)) {
        out[0] = 0ULL; out[1] = 0ULL; out[2] = 0ULL; out[3] = 0ULL;
        return 0;
    }
    sfb_sg_s62_t f, g, d, e;
    for (int i = 0; i < 5; ++i) f.v[i] = mod[i];
    g.v[0] = (int64_t)(x[0] & SFB_SG_M62);
    g.v[1] = (int64_t)(((x[0] >> 62) | (x[1] << 2)) & SFB_SG_M62);
    g.v[2] = (int64_t)(((x[1] >> 60) | (x[2] << 4)) & SFB_SG_M62);
    g.v[3] = (int64_t)(((x[2] >> 58) | (x[3] << 6)) & SFB_SG_M62);
    g.v[4] = (int64_t)(x[3] >> 56);

    d.v[0] = 0; d.v[1] = 0; d.v[2] = 0; d.v[3] = 0; d.v[4] = 0;
    e.v[0] = 1; e.v[1] = 0; e.v[2] = 0; e.v[3] = 0; e.v[4] = 0;
    int64_t eta = -1;

    for (int outer = 0; outer < 14; ++outer) {
        sfb_sg_trans_t t;
        int step_ok = 0;
        eta = sfb_sg_divsteps_62(eta, (uint64_t)f.v[0], (uint64_t)g.v[0], &t, &step_ok);
        if (!step_ok) {
            out[0] = 0ULL; out[1] = 0ULL; out[2] = 0ULL; out[3] = 0ULL;
            return 0;
        }
        sfb_sg_update_de(&d, &e, &t, mod, modinv62);
        sfb_sg_update_fg(&f, &g, &t);
        if ((g.v[0] | g.v[1] | g.v[2] | g.v[3] | g.v[4]) == 0) break;
    }

    int g_zero = ((g.v[0] | g.v[1] | g.v[2] | g.v[3] | g.v[4]) == 0);
#if defined(__CPROVER__) || defined(__CPROVER)
    __CPROVER_assert(g_zero, "sfb_modinv62_var converged to g == 0 within 14x62 steps");
#endif
    if (!g_zero) {
        out[0] = 0ULL; out[1] = 0ULL; out[2] = 0ULL; out[3] = 0ULL;
        return 0;
    }

    const int64_t M62 = (int64_t)SFB_SG_M62;
    int64_t d0 = d.v[0], d1 = d.v[1], d2 = d.v[2], d3 = d.v[3], d4 = d.v[4];
    if (d4 < 0) {
        d0 += mod[0]; d1 += d0 >> 62; d0 &= M62;
        d1 += mod[1]; d2 += d1 >> 62; d1 &= M62;
        d2 += mod[2]; d3 += d2 >> 62; d2 &= M62;
        d3 += mod[3]; d4 += d3 >> 62; d3 &= M62;
        d4 += mod[4];
    }
    if (f.v[4] < 0) {
        d0 = -d0; d1 = -d1 + (d0 >> 62); d0 &= M62;
        d2 = -d2 + (d1 >> 62); d1 &= M62;
        d3 = -d3 + (d2 >> 62); d2 &= M62;
        d4 = -d4 + (d3 >> 62); d3 &= M62;
    }
    if (d4 < 0) {
        d0 += mod[0]; d1 += d0 >> 62; d0 &= M62;
        d1 += mod[1]; d2 += d1 >> 62; d1 &= M62;
        d2 += mod[2]; d3 += d2 >> 62; d2 &= M62;
        d3 += mod[3]; d4 += d3 >> 62; d3 &= M62;
        d4 += mod[4];
    }

    uint64_t l0 = (uint64_t)d0, l1 = (uint64_t)d1, l2 = (uint64_t)d2;
    uint64_t l3 = (uint64_t)d3, l4 = (uint64_t)d4;
    out[0] = l0 | (l1 << 62);
    out[1] = (l1 >> 2) | (l2 << 60);
    out[2] = (l2 >> 4) | (l3 << 58);
    out[3] = (l3 >> 6) | (l4 << 56);
    return 1;
}

/* =========================================================================
 * Wire Triple & Strict ASN.1 DER Parsing (Zero Heap Allocation)
 * ========================================================================= */

typedef struct {
    const uint8_t *pk;
    size_t pk_len;
    const uint8_t *msg;
    size_t msg_len;
    const uint8_t *sig;
    size_t sig_len;
} sfb_triple_t;

static int sfb_parse_triple(const uint8_t *item, size_t item_len, sfb_triple_t *out)
{
    size_t pos = 0U;
    if (item == NULL || out == NULL || item_len < 12U) return 0;
    if (item_len - pos < 4U) return 0;
    uint32_t l0 = sfb_load_le32(item + pos); pos += 4U;
    if ((size_t)l0 > item_len - pos) return 0;
    out->pk = item + pos; out->pk_len = (size_t)l0; pos += (size_t)l0;

    if (item_len - pos < 4U) return 0;
    uint32_t l1 = sfb_load_le32(item + pos); pos += 4U;
    if ((size_t)l1 > item_len - pos) return 0;
    out->msg = item + pos; out->msg_len = (size_t)l1; pos += (size_t)l1;

    if (item_len - pos < 4U) return 0;
    uint32_t l2 = sfb_load_le32(item + pos); pos += 4U;
    if ((size_t)l2 > item_len - pos) return 0;
    out->sig = item + pos; out->sig_len = (size_t)l2; pos += (size_t)l2;

    return pos == item_len;
}

/* Strict canonical ASN.1 DER ECDSA integer parser (32-byte big-endian unsigned).
 * Accepts strictly minimal non-negative DER INTEGERs fitting in 32 bytes.
 * Any malformed or out-of-spec encoding returns 0 so the caller routes to
 * exact serial fallback (100% parity with MoonBit DER diagnostics). */
static int sfb_der_parse_int32(const uint8_t *der, size_t der_len,
                               size_t *pos_io, uint8_t out32[32])
{
    size_t pos = *pos_io;
    if (pos + 3U > der_len || der[pos] != 0x02U) return 0;
    uint8_t ilen = der[pos + 1U];
    if (ilen == 0U || (ilen & 0x80U) != 0U) return 0;
    pos += 2U;
    if (pos + (size_t)ilen > der_len) return 0;

    const uint8_t *val = der + pos;
    /* Reject negative integers (MSB set). */
    if ((val[0] & 0x80U) != 0U) return 0;
    /* Reject non-minimal leading zero bytes. */
    if (ilen > 1U && val[0] == 0x00U && (val[1] & 0x80U) == 0U) return 0;

    size_t vlen = (size_t)ilen;
    if (vlen > 1U && val[0] == 0x00U) {
        val += 1U;
        vlen -= 1U;
    }
    if (vlen > 32U) return 0;

    memset(out32, 0, 32U);
    memcpy(out32 + (32U - vlen), val, vlen);
    *pos_io = pos + (size_t)ilen;
    return 1;
}

static int sfb_der_parse_rs(const uint8_t *der, size_t der_len,
                            uint8_t r32[32], uint8_t s32[32])
{
    if (der_len < 8U || der_len > 73U || der[0] != 0x30U) return 0;
    uint8_t seq_len = der[1];
    if ((seq_len & 0x80U) != 0U) return 0;
    if ((size_t)seq_len + 2U != der_len) return 0;
    size_t pos = 2U;
    if (!sfb_der_parse_int32(der, der_len, &pos, r32)) return 0;
    if (!sfb_der_parse_int32(der, der_len, &pos, s32)) return 0;
    return pos == der_len;
}

/* =========================================================================
 * secp256k1 4x64 Public Field (Fp), Scalar (Fn), GLV, Jacobian & XYZZ
 * ========================================================================= */

#define SFB_K1_P_C     0x00000001000003d1ULL
#define SFB_K1_P0      0xfffffffefffffc2fULL
#define SFB_K1_P123    0xffffffffffffffffULL
#define SFB_K1_CN0     0x402da1732fc9bebfULL
#define SFB_K1_CN1     0x4551231950b75fc4ULL
#define SFB_K1_CN2     0x0000000000000001ULL

static const uint64_t SFB_K1_P[4] = {
    0xfffffffefffffc2fULL, 0xffffffffffffffffULL,
    0xffffffffffffffffULL, 0xffffffffffffffffULL
};

static const uint64_t SFB_K1_N[4] = {
    0xbfd25e8cd0364141ULL, 0xbaaedce6af48a03bULL,
    0xfffffffffffffffeULL, 0xffffffffffffffffULL
};

static const uint64_t SFB_K1_HALF_N[4] = {
    0xdfe92f46681b20a0ULL, 0x5d576e7357a4501dULL,
    0xffffffffffffffffULL, 0x7fffffffffffffffULL
};

static const uint64_t SFB_K1_P_MINUS_N[4] = {
    0x402da1722fc9baeeULL, 0x4551231950b75fc4ULL,
    0x0000000000000001ULL, 0x0000000000000000ULL
};

static const uint64_t SFB_K1_BETA[4] = {
    0xc1396c28719501eeULL, 0x9cf0497512f58995ULL,
    0x6e64479eac3434e9ULL, 0x7ae96a2b657c0710ULL
};

static const uint64_t SFB_K1_LAMBDA[4] = {
    0xdf02967c1b23bd72ULL, 0x122e22ea20816678ULL,
    0xa5261c028812645aULL, 0x5363ad4cc05c30e0ULL
};

static const uint64_t SFB_K1_GLV_MB1[2] = {
    0x6f547fa90abfe4c3ULL, 0xe4437ed6010e8828ULL
};

static const uint64_t SFB_K1_GLV_B2[2] = {
    0xe86c90e49284eb15ULL, 0x3086d221a7d46bcdULL
};

static const uint64_t SFB_K1_GLV_G1[4] = {
    0xe893209a45dbb031ULL, 0x3daa8a1471e8ca7fULL,
    0xe86c90e49284eb15ULL, 0x3086d221a7d46bcdULL
};

static const uint64_t SFB_K1_GLV_G2[4] = {
    0x1571b4ae8ac47f71ULL, 0x221208ac9df506c6ULL,
    0x6f547fa90abfe4c4ULL, 0xe4437ed6010e8828ULL
};

static const int64_t SFB_K1_NM62[5] = {
    0x3fd25e8cd0364141LL, 0x2abb739abd2280eeLL,
    0x3fffffffffffffebLL, 0x3fffffffffffffffLL,
    0x00000000000000ffLL
};
#define SFB_K1_NINV62 0x34f20099aa774ec1ULL

#define SFB_K1_HALF_P1_0 0xffffffff7ffffe18ULL
#define SFB_K1_HALF_P1_1 0xffffffffffffffffULL
#define SFB_K1_HALF_P1_2 0xffffffffffffffffULL
#define SFB_K1_HALF_P1_3 0x7fffffffffffffffULL

SFB_INLINE void sfb_k1_fp_canon(uint64_t r[4])
{
    if (__builtin_expect(r[3] == SFB_K1_P123 && r[2] == SFB_K1_P123 &&
                         r[1] == SFB_K1_P123 && r[0] >= SFB_K1_P0, 0)) {
        r[0] -= SFB_K1_P0;
        r[1] = 0ULL;
        r[2] = 0ULL;
        r[3] = 0ULL;
    }
}

SFB_INLINE int sfb_k1_fp_is_zero(const uint64_t a[4])
{
    uint64_t t[4] = { a[0], a[1], a[2], a[3] };
    sfb_k1_fp_canon(t);
    return (t[0] | t[1] | t[2] | t[3]) == 0ULL;
}

SFB_INLINE int sfb_k1_fp_eq(const uint64_t a[4], const uint64_t b[4])
{
    uint64_t ta[4] = { a[0], a[1], a[2], a[3] };
    uint64_t tb[4] = { b[0], b[1], b[2], b[3] };
    sfb_k1_fp_canon(ta);
    sfb_k1_fp_canon(tb);
    return sfb_u256_eq(ta, tb);
}

SFB_INLINE void sfb_k1_fp_reduce512(uint64_t out[4], const uint64_t r[8])
{
    sfb_u128_t p4 = (sfb_u128_t)r[4] * SFB_K1_P_C;
    sfb_u128_t p5 = (sfb_u128_t)r[5] * SFB_K1_P_C;
    sfb_u128_t p6 = (sfb_u128_t)r[6] * SFB_K1_P_C;
    sfb_u128_t p7 = (sfb_u128_t)r[7] * SFB_K1_P_C;

    uint64_t c = 0ULL, c2 = 0ULL;
    uint64_t s0 = sfb_addc(r[0], (uint64_t)p4, 0ULL, &c);
    uint64_t s1 = sfb_addc(r[1], (uint64_t)p5, c, &c);
    uint64_t s2 = sfb_addc(r[2], (uint64_t)p6, c, &c);
    uint64_t s3 = sfb_addc(r[3], (uint64_t)p7, c, &c);
    uint64_t s4 = c;

    s1 = sfb_addc(s1, (uint64_t)(p4 >> 64), 0ULL, &c);
    s2 = sfb_addc(s2, (uint64_t)(p5 >> 64), c, &c);
    s3 = sfb_addc(s3, (uint64_t)(p6 >> 64), c, &c);
    s4 = sfb_addc(s4, (uint64_t)(p7 >> 64), c, &c);

    sfb_u128_t q4 = (sfb_u128_t)s4 * SFB_K1_P_C;
    uint64_t t0 = sfb_addc(s0, (uint64_t)q4, 0ULL, &c2);
    uint64_t t1 = sfb_addc(s1, (uint64_t)(q4 >> 64), c2, &c2);
    uint64_t t2 = sfb_addc(s2, 0ULL, c2, &c2);
    uint64_t t3 = sfb_addc(s3, 0ULL, c2, &c2);

    if (__builtin_expect(c2 != 0ULL, 0)) {
        t0 = sfb_addc(t0, SFB_K1_P_C, 0ULL, &c);
        t1 += c;
    }
    out[0] = t0; out[1] = t1; out[2] = t2; out[3] = t3;
}

SFB_INLINE void sfb_k1_fp_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t b0 = b[0], b1 = b[1], b2 = b[2], b3 = b[3];
    uint64_t r[8];
    uint64_t c;
    sfb_u128_t p0, p1, p2, p3;

    p0 = (sfb_u128_t)a0 * b0; p1 = (sfb_u128_t)a0 * b1;
    p2 = (sfb_u128_t)a0 * b2; p3 = (sfb_u128_t)a0 * b3;
    r[0] = (uint64_t)p0;
    r[1] = sfb_addc((uint64_t)(p0 >> 64), (uint64_t)p1, 0ULL, &c);
    r[2] = sfb_addc((uint64_t)(p1 >> 64), (uint64_t)p2, c, &c);
    r[3] = sfb_addc((uint64_t)(p2 >> 64), (uint64_t)p3, c, &c);
    r[4] = (uint64_t)(p3 >> 64) + c;

    p0 = (sfb_u128_t)a1 * b0; p1 = (sfb_u128_t)a1 * b1;
    p2 = (sfb_u128_t)a1 * b2; p3 = (sfb_u128_t)a1 * b3;
    r[1] = sfb_addc(r[1], (uint64_t)p0, 0ULL, &c);
    r[2] = sfb_addc(r[2], (uint64_t)p1, c, &c);
    r[3] = sfb_addc(r[3], (uint64_t)p2, c, &c);
    r[4] = sfb_addc(r[4], (uint64_t)p3, c, &c);
    r[5] = c;
    r[2] = sfb_addc(r[2], (uint64_t)(p0 >> 64), 0ULL, &c);
    r[3] = sfb_addc(r[3], (uint64_t)(p1 >> 64), c, &c);
    r[4] = sfb_addc(r[4], (uint64_t)(p2 >> 64), c, &c);
    r[5] = sfb_addc(r[5], (uint64_t)(p3 >> 64), c, &c);

    p0 = (sfb_u128_t)a2 * b0; p1 = (sfb_u128_t)a2 * b1;
    p2 = (sfb_u128_t)a2 * b2; p3 = (sfb_u128_t)a2 * b3;
    r[2] = sfb_addc(r[2], (uint64_t)p0, 0ULL, &c);
    r[3] = sfb_addc(r[3], (uint64_t)p1, c, &c);
    r[4] = sfb_addc(r[4], (uint64_t)p2, c, &c);
    r[5] = sfb_addc(r[5], (uint64_t)p3, c, &c);
    r[6] = c;
    r[3] = sfb_addc(r[3], (uint64_t)(p0 >> 64), 0ULL, &c);
    r[4] = sfb_addc(r[4], (uint64_t)(p1 >> 64), c, &c);
    r[5] = sfb_addc(r[5], (uint64_t)(p2 >> 64), c, &c);
    r[6] = sfb_addc(r[6], (uint64_t)(p3 >> 64), c, &c);

    p0 = (sfb_u128_t)a3 * b0; p1 = (sfb_u128_t)a3 * b1;
    p2 = (sfb_u128_t)a3 * b2; p3 = (sfb_u128_t)a3 * b3;
    r[3] = sfb_addc(r[3], (uint64_t)p0, 0ULL, &c);
    r[4] = sfb_addc(r[4], (uint64_t)p1, c, &c);
    r[5] = sfb_addc(r[5], (uint64_t)p2, c, &c);
    r[6] = sfb_addc(r[6], (uint64_t)p3, c, &c);
    r[7] = c;
    r[4] = sfb_addc(r[4], (uint64_t)(p0 >> 64), 0ULL, &c);
    r[5] = sfb_addc(r[5], (uint64_t)(p1 >> 64), c, &c);
    r[6] = sfb_addc(r[6], (uint64_t)(p2 >> 64), c, &c);
    r[7] = sfb_addc(r[7], (uint64_t)(p3 >> 64), c, &c);

    sfb_k1_fp_reduce512(out, r);
}

SFB_INLINE void sfb_k1_fp_sqr(uint64_t out[4], const uint64_t a[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t r[8];
    uint64_t c;
    sfb_u128_t p01 = (sfb_u128_t)a0 * a1;
    sfb_u128_t p02 = (sfb_u128_t)a0 * a2;
    sfb_u128_t p03 = (sfb_u128_t)a0 * a3;
    sfb_u128_t p12 = (sfb_u128_t)a1 * a2;
    sfb_u128_t p13 = (sfb_u128_t)a1 * a3;
    sfb_u128_t p23 = (sfb_u128_t)a2 * a3;

    r[1] = (uint64_t)p01;
    r[2] = sfb_addc((uint64_t)(p01 >> 64), (uint64_t)p02, 0ULL, &c);
    r[3] = sfb_addc((uint64_t)(p02 >> 64), (uint64_t)p03, c, &c);
    r[4] = (uint64_t)(p03 >> 64) + c;

    r[3] = sfb_addc(r[3], (uint64_t)p12, 0ULL, &c);
    r[4] = sfb_addc(r[4], (uint64_t)p13, c, &c);
    r[5] = c;
    r[4] = sfb_addc(r[4], (uint64_t)(p12 >> 64), 0ULL, &c);
    r[5] = sfb_addc(r[5], (uint64_t)(p13 >> 64), c, &c);

    r[5] = sfb_addc(r[5], (uint64_t)p23, 0ULL, &c);
    r[6] = (uint64_t)(p23 >> 64) + c;

    r[7] = r[6] >> 63;
    r[6] = (r[6] << 1) | (r[5] >> 63);
    r[5] = (r[5] << 1) | (r[4] >> 63);
    r[4] = (r[4] << 1) | (r[3] >> 63);
    r[3] = (r[3] << 1) | (r[2] >> 63);
    r[2] = (r[2] << 1) | (r[1] >> 63);
    r[1] = (r[1] << 1);

    sfb_u128_t d0 = (sfb_u128_t)a0 * a0;
    sfb_u128_t d1 = (sfb_u128_t)a1 * a1;
    sfb_u128_t d2 = (sfb_u128_t)a2 * a2;
    sfb_u128_t d3 = (sfb_u128_t)a3 * a3;
    r[0] = (uint64_t)d0;
    r[1] = sfb_addc(r[1], (uint64_t)(d0 >> 64), 0ULL, &c);
    r[2] = sfb_addc(r[2], (uint64_t)d1, c, &c);
    r[3] = sfb_addc(r[3], (uint64_t)(d1 >> 64), c, &c);
    r[4] = sfb_addc(r[4], (uint64_t)d2, c, &c);
    r[5] = sfb_addc(r[5], (uint64_t)(d2 >> 64), c, &c);
    r[6] = sfb_addc(r[6], (uint64_t)d3, c, &c);
    r[7] = r[7] + (uint64_t)(d3 >> 64) + c;

    sfb_k1_fp_reduce512(out, r);
}

SFB_INLINE void sfb_k1_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t c = 0ULL;
    uint64_t s0 = sfb_addc(a[0], b[0], 0ULL, &c);
    uint64_t s1 = sfb_addc(a[1], b[1], c, &c);
    uint64_t s2 = sfb_addc(a[2], b[2], c, &c);
    uint64_t s3 = sfb_addc(a[3], b[3], c, &c);
    if (__builtin_expect(c != 0ULL, 0)) {
        s0 = sfb_addc(s0, SFB_K1_P_C, 0ULL, &c);
        s1 = sfb_addc(s1, 0ULL, c, &c);
        s2 = sfb_addc(s2, 0ULL, c, &c);
        s3 = sfb_addc(s3, 0ULL, c, &c);
        if (__builtin_expect(c != 0ULL, 0)) {
            s0 += SFB_K1_P_C;
        }
    }
    out[0] = s0; out[1] = s1; out[2] = s2; out[3] = s3;
}

SFB_INLINE void sfb_k1_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t bw = 0ULL;
    uint64_t d0 = sfb_subc(a[0], b[0], 0ULL, &bw);
    uint64_t d1 = sfb_subc(a[1], b[1], bw, &bw);
    uint64_t d2 = sfb_subc(a[2], b[2], bw, &bw);
    uint64_t d3 = sfb_subc(a[3], b[3], bw, &bw);
    if (__builtin_expect(bw != 0ULL, 0)) {
        d0 = sfb_subc(d0, SFB_K1_P_C, 0ULL, &bw);
        d1 = sfb_subc(d1, 0ULL, bw, &bw);
        d2 = sfb_subc(d2, 0ULL, bw, &bw);
        d3 = sfb_subc(d3, 0ULL, bw, &bw);
        if (__builtin_expect(bw != 0ULL, 0)) {
            d0 -= SFB_K1_P_C;
        }
    }
    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
}

SFB_INLINE void sfb_k1_fp_neg(uint64_t out[4], const uint64_t a[4])
{
    uint64_t t[4] = { a[0], a[1], a[2], a[3] };
    sfb_k1_fp_canon(t);
    if ((t[0] | t[1] | t[2] | t[3]) == 0ULL) {
        out[0] = 0ULL; out[1] = 0ULL; out[2] = 0ULL; out[3] = 0ULL;
        return;
    }
    uint64_t bw = 0ULL;
    out[0] = sfb_subc(SFB_K1_P0, t[0], 0ULL, &bw);
    out[1] = sfb_subc(SFB_K1_P123, t[1], bw, &bw);
    out[2] = sfb_subc(SFB_K1_P123, t[2], bw, &bw);
    out[3] = sfb_subc(SFB_K1_P123, t[3], bw, &bw);
}

SFB_INLINE void sfb_k1_fp_neg_canon(uint64_t out[4], const uint64_t a[4])
{
    uint64_t bw = 0ULL;
    out[0] = sfb_subc(SFB_K1_P0, a[0], 0ULL, &bw);
    out[1] = sfb_subc(SFB_K1_P123, a[1], bw, &bw);
    out[2] = sfb_subc(SFB_K1_P123, a[2], bw, &bw);
    out[3] = sfb_subc(SFB_K1_P123, a[3], bw, &bw);
}

SFB_INLINE void sfb_k1_fp_dbl(uint64_t out[4], const uint64_t a[4])
{
    sfb_k1_fp_add(out, a, a);
}

SFB_INLINE void sfb_k1_fp_half(uint64_t out[4], const uint64_t a[4])
{
    uint64_t odd = 0ULL - (a[0] & 1ULL);
    uint64_t s0 = (a[0] >> 1) | (a[1] << 63);
    uint64_t s1 = (a[1] >> 1) | (a[2] << 63);
    uint64_t s2 = (a[2] >> 1) | (a[3] << 63);
    uint64_t s3 = (a[3] >> 1);
    sfb_u128_t acc = (sfb_u128_t)s0 + (SFB_K1_HALF_P1_0 & odd);
    out[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)s1 + (SFB_K1_HALF_P1_1 & odd);
    out[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)s2 + (SFB_K1_HALF_P1_2 & odd);
    out[2] = (uint64_t)acc; acc >>= 64;
    out[3] = s3 + (SFB_K1_HALF_P1_3 & odd) + (uint64_t)acc;
}

static void sfb_k1_fp_sqr_n(uint64_t r[4], const uint64_t a[4], int n)
{
    sfb_u256_copy(r, a);
    for (int i = 0; i < n; ++i) sfb_k1_fp_sqr(r, r);
}

/* Portable secp256k1 decompress (uses Jasmin ADX/BMI2 on x86_64 when ready,
 * ARM64 pub_decompress on aarch64, or portable C11 fallback). */
static int sfb_k1_decompress_xy(uint64_t out_xy[8], const uint64_t x_in[4], uint64_t y_odd)
{
#if defined(__x86_64__)
    if (sfj_cpu_has_adx_bmi2()) {
        return sfj_k1_pub_decompress_x86(out_xy, x_in, y_odd & 1ULL) == (uint64_t)SFJ_OK;
    }
#elif defined(__aarch64__)
    return sfj_k1_pub_decompress_arm(out_xy, x_in, y_odd & 1ULL) == (uint64_t)SFJ_OK;
#endif
    if (!sfb_u256_lt(x_in, SFB_K1_P)) return 0;
    static const uint64_t seven[4] = { 7ULL, 0ULL, 0ULL, 0ULL };
    uint64_t x2[4], rhs[4];
    sfb_k1_fp_sqr(x2, x_in);
    sfb_k1_fp_mul(rhs, x2, x_in);
    sfb_k1_fp_add(rhs, rhs, seven);
    sfb_k1_fp_canon(rhs);

    uint64_t t[4], v2[4], v3[4], v6[4], v9[4], v11[4], v22[4], v44[4];
    uint64_t v88[4], v176[4], v220[4], v223[4], chk[4];

    sfb_k1_fp_sqr(t, rhs); sfb_k1_fp_mul(v2, t, rhs);
    sfb_k1_fp_sqr(t, v2);  sfb_k1_fp_mul(v3, t, rhs);
    sfb_k1_fp_sqr_n(t, v3, 3);  sfb_k1_fp_mul(v6, t, v3);
    sfb_k1_fp_sqr_n(t, v6, 3);  sfb_k1_fp_mul(v9, t, v3);
    sfb_k1_fp_sqr_n(t, v9, 2);  sfb_k1_fp_mul(v11, t, v2);
    sfb_k1_fp_sqr_n(t, v11, 11); sfb_k1_fp_mul(v22, t, v11);
    sfb_k1_fp_sqr_n(t, v22, 22); sfb_k1_fp_mul(v44, t, v22);
    sfb_k1_fp_sqr_n(t, v44, 44); sfb_k1_fp_mul(v88, t, v44);
    sfb_k1_fp_sqr_n(t, v88, 88); sfb_k1_fp_mul(v176, t, v88);
    sfb_k1_fp_sqr_n(t, v176, 44); sfb_k1_fp_mul(v220, t, v44);
    sfb_k1_fp_sqr_n(t, v220, 3);  sfb_k1_fp_mul(v223, t, v3);
    sfb_k1_fp_sqr_n(t, v223, 23); sfb_k1_fp_mul(t, t, v22);
    sfb_k1_fp_sqr_n(t, t, 6);     sfb_k1_fp_mul(t, t, v2);
    sfb_k1_fp_sqr(t, t);
    sfb_k1_fp_sqr(t, t);
    sfb_k1_fp_canon(t);

    sfb_k1_fp_sqr(chk, t);
    if (!sfb_k1_fp_eq(chk, rhs)) return 0;
    if ((t[0] & 1ULL) != (y_odd & 1ULL)) {
        sfb_k1_fp_neg_canon(t, t);
    }
    sfb_u256_copy(out_xy, x_in);
    sfb_u256_copy(out_xy + 4U, t);
    return 1;
}

static int sfb_k1_point_is_on_curve(const uint64_t x[4], const uint64_t y[4])
{
    if (!sfb_u256_lt(x, SFB_K1_P) || !sfb_u256_lt(y, SFB_K1_P)) return 0;
    static const uint64_t seven[4] = { 7ULL, 0ULL, 0ULL, 0ULL };
    uint64_t y2[4], x2[4], rhs[4];
    sfb_k1_fp_sqr(y2, y);
    sfb_k1_fp_sqr(x2, x);
    sfb_k1_fp_mul(rhs, x2, x);
    sfb_k1_fp_add(rhs, rhs, seven);
    return sfb_k1_fp_eq(y2, rhs);
}

/* secp256k1 scalar field Fn (n = 2^256 - C_N) */
SFB_INLINE void sfb_k1_fn_canon(uint64_t r[4])
{
    if (!sfb_u256_lt(r, SFB_K1_N)) {
        uint64_t bw = 0ULL;
        r[0] = sfb_subc(r[0], SFB_K1_N[0], 0ULL, &bw);
        r[1] = sfb_subc(r[1], SFB_K1_N[1], bw, &bw);
        r[2] = sfb_subc(r[2], SFB_K1_N[2], bw, &bw);
        r[3] = sfb_subc(r[3], SFB_K1_N[3], bw, &bw);
    }
}

SFB_INLINE void sfb_k1_fn_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t c = 0ULL;
    uint64_t s0 = sfb_addc(a[0], b[0], 0ULL, &c);
    uint64_t s1 = sfb_addc(a[1], b[1], c, &c);
    uint64_t s2 = sfb_addc(a[2], b[2], c, &c);
    uint64_t s3 = sfb_addc(a[3], b[3], c, &c);
    uint64_t s[4] = { s0, s1, s2, s3 };
    if (c != 0ULL || !sfb_u256_lt(s, SFB_K1_N)) {
        uint64_t bw = 0ULL;
        s[0] = sfb_subc(s[0], SFB_K1_N[0], 0ULL, &bw);
        s[1] = sfb_subc(s[1], SFB_K1_N[1], bw, &bw);
        s[2] = sfb_subc(s[2], SFB_K1_N[2], bw, &bw);
        s[3] = sfb_subc(s[3], SFB_K1_N[3], bw, &bw);
    }
    sfb_u256_copy(out, s);
}

SFB_INLINE void sfb_k1_fn_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t bw = 0ULL;
    uint64_t d0 = sfb_subc(a[0], b[0], 0ULL, &bw);
    uint64_t d1 = sfb_subc(a[1], b[1], bw, &bw);
    uint64_t d2 = sfb_subc(a[2], b[2], bw, &bw);
    uint64_t d3 = sfb_subc(a[3], b[3], bw, &bw);
    if (bw != 0ULL) {
        uint64_t c = 0ULL;
        d0 = sfb_addc(d0, SFB_K1_N[0], 0ULL, &c);
        d1 = sfb_addc(d1, SFB_K1_N[1], c, &c);
        d2 = sfb_addc(d2, SFB_K1_N[2], c, &c);
        d3 = sfb_addc(d3, SFB_K1_N[3], c, &c);
    }
    out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
}

SFB_INLINE void sfb_k1_fn_neg(uint64_t out[4], const uint64_t a[4])
{
    uint64_t t[4] = { a[0], a[1], a[2], a[3] };
    sfb_k1_fn_canon(t);
    if (sfb_u256_is_zero(t)) {
        out[0] = 0ULL; out[1] = 0ULL; out[2] = 0ULL; out[3] = 0ULL;
        return;
    }
    uint64_t bw = 0ULL;
    out[0] = sfb_subc(SFB_K1_N[0], t[0], 0ULL, &bw);
    out[1] = sfb_subc(SFB_K1_N[1], t[1], bw, &bw);
    out[2] = sfb_subc(SFB_K1_N[2], t[2], bw, &bw);
    out[3] = sfb_subc(SFB_K1_N[3], t[3], bw, &bw);
}

static void sfb_k1_fn_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t r[8];
    sfb_u128_t acc;

    acc = (sfb_u128_t)a[0] * b[0]; r[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)a[0] * b[1]; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)a[0] * b[2]; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)a[0] * b[3]; r[3] = (uint64_t)acc; r[4] = (uint64_t)(acc >> 64);

    acc = (sfb_u128_t)r[1] + (sfb_u128_t)a[1] * b[0]; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[2] + (sfb_u128_t)a[1] * b[1]; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[3] + (sfb_u128_t)a[1] * b[2]; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[4] + (sfb_u128_t)a[1] * b[3]; r[4] = (uint64_t)acc; r[5] = (uint64_t)(acc >> 64);

    acc = (sfb_u128_t)r[2] + (sfb_u128_t)a[2] * b[0]; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[3] + (sfb_u128_t)a[2] * b[1]; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[4] + (sfb_u128_t)a[2] * b[2]; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[5] + (sfb_u128_t)a[2] * b[3]; r[5] = (uint64_t)acc; r[6] = (uint64_t)(acc >> 64);

    acc = (sfb_u128_t)r[3] + (sfb_u128_t)a[3] * b[0]; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[4] + (sfb_u128_t)a[3] * b[1]; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[5] + (sfb_u128_t)a[3] * b[2]; r[5] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[6] + (sfb_u128_t)a[3] * b[3]; r[6] = (uint64_t)acc; r[7] = (uint64_t)(acc >> 64);

    /* Fold 1: t[0..6] = r[0..3] + C_N * r[4..7], where C_N = 2^128 + CN1*2^64 + CN0. */
    uint64_t t[7];
    acc = (sfb_u128_t)r[0] + (sfb_u128_t)r[4] * SFB_K1_CN0;
    t[0] = (uint64_t)acc; acc >>= 64;

    acc += (sfb_u128_t)r[1] + (sfb_u128_t)r[4] * SFB_K1_CN1;
    uint64_t hi1 = (uint64_t)(acc >> 64);
    acc = (sfb_u128_t)(uint64_t)acc + (sfb_u128_t)r[5] * SFB_K1_CN0;
    t[1] = (uint64_t)acc;
    acc = (sfb_u128_t)hi1 + (acc >> 64);

    acc += (sfb_u128_t)r[2] + (sfb_u128_t)r[4] + (sfb_u128_t)r[5] * SFB_K1_CN1;
    uint64_t hi2 = (uint64_t)(acc >> 64);
    acc = (sfb_u128_t)(uint64_t)acc + (sfb_u128_t)r[6] * SFB_K1_CN0;
    t[2] = (uint64_t)acc;
    acc = (sfb_u128_t)hi2 + (acc >> 64);

    acc += (sfb_u128_t)r[3] + (sfb_u128_t)r[5] + (sfb_u128_t)r[6] * SFB_K1_CN1;
    uint64_t hi3 = (uint64_t)(acc >> 64);
    acc = (sfb_u128_t)(uint64_t)acc + (sfb_u128_t)r[7] * SFB_K1_CN0;
    t[3] = (uint64_t)acc;
    acc = (sfb_u128_t)hi3 + (acc >> 64);

    acc += (sfb_u128_t)r[6] + (sfb_u128_t)r[7] * SFB_K1_CN1;
    t[4] = (uint64_t)acc; acc >>= 64;

    acc += (sfb_u128_t)r[7];
    t[5] = (uint64_t)acc;
    t[6] = (uint64_t)(acc >> 64);

    /* Fold 2: u[0..4] = t[0..3] + C_N * t[4..6]. */
    uint64_t u[5];
    acc = (sfb_u128_t)t[0] + (sfb_u128_t)t[4] * SFB_K1_CN0;
    u[0] = (uint64_t)acc; acc >>= 64;

    acc += (sfb_u128_t)t[1] + (sfb_u128_t)t[4] * SFB_K1_CN1;
    uint64_t uhi1 = (uint64_t)(acc >> 64);
    acc = (sfb_u128_t)(uint64_t)acc + (sfb_u128_t)t[5] * SFB_K1_CN0;
    u[1] = (uint64_t)acc;
    acc = (sfb_u128_t)uhi1 + (acc >> 64);

    acc += (sfb_u128_t)t[2] + (sfb_u128_t)t[4] + (sfb_u128_t)t[5] * SFB_K1_CN1;
    uint64_t uhi2 = (uint64_t)(acc >> 64);
    acc = (sfb_u128_t)(uint64_t)acc + (sfb_u128_t)t[6] * SFB_K1_CN0;
    u[2] = (uint64_t)acc;
    acc = (sfb_u128_t)uhi2 + (acc >> 64);

    acc += (sfb_u128_t)t[3] + (sfb_u128_t)t[5] + (sfb_u128_t)t[6] * SFB_K1_CN1;
    u[3] = (uint64_t)acc; acc >>= 64;

    acc += (sfb_u128_t)t[6];
    u[4] = (uint64_t)acc;

    /* Fold 3: fold u[4] (<= 2) * C_N into u[0..3] (converges in <= 2 folds). */
    for (int fold = 0; fold < 4 && u[4] != 0ULL; ++fold) {
        uint64_t k = u[4];
        u[4] = 0ULL;
        acc = (sfb_u128_t)u[0] + (sfb_u128_t)k * SFB_K1_CN0;
        u[0] = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)u[1] + (sfb_u128_t)k * SFB_K1_CN1;
        u[1] = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)u[2] + (sfb_u128_t)k;
        u[2] = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)u[3];
        u[3] = (uint64_t)acc;
        u[4] = (uint64_t)(acc >> 64);
    }
#if defined(__CPROVER__) || defined(__CPROVER)
    __CPROVER_assert(u[4] == 0ULL, "sfb_k1_fn_mul Fold 3 converges with u[4] == 0");
#endif
    sfb_k1_fn_canon(u);
    sfb_u256_copy(out, u);
}

static int sfb_k1_fn_inv(uint64_t out[4], const uint64_t a[4])
{
    uint64_t ac[4] = { a[0], a[1], a[2], a[3] };
    sfb_k1_fn_canon(ac);
    return sfb_modinv62_var(out, ac, SFB_K1_NM62, SFB_K1_NINV62);
}

/* secp256k1 GLV decomposition: k == (+/- abs1) + (+/- abs2) * lambda (mod n). */
static void sfb_mul_shift_384(uint64_t out[2], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t r[8];
    sfb_u128_t acc;

    acc = (sfb_u128_t)a[0] * b[0]; r[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)a[0] * b[1]; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)a[0] * b[2]; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)a[0] * b[3]; r[3] = (uint64_t)acc; r[4] = (uint64_t)(acc >> 64);

    acc = (sfb_u128_t)r[1] + (sfb_u128_t)a[1] * b[0]; r[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[2] + (sfb_u128_t)a[1] * b[1]; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[3] + (sfb_u128_t)a[1] * b[2]; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[4] + (sfb_u128_t)a[1] * b[3]; r[4] = (uint64_t)acc; r[5] = (uint64_t)(acc >> 64);

    acc = (sfb_u128_t)r[2] + (sfb_u128_t)a[2] * b[0]; r[2] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[3] + (sfb_u128_t)a[2] * b[1]; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[4] + (sfb_u128_t)a[2] * b[2]; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[5] + (sfb_u128_t)a[2] * b[3]; r[5] = (uint64_t)acc; r[6] = (uint64_t)(acc >> 64);

    acc = (sfb_u128_t)r[3] + (sfb_u128_t)a[3] * b[0]; r[3] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[4] + (sfb_u128_t)a[3] * b[1]; r[4] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[5] + (sfb_u128_t)a[3] * b[2]; r[5] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)r[6] + (sfb_u128_t)a[3] * b[3]; r[6] = (uint64_t)acc; r[7] = (uint64_t)(acc >> 64);

    uint64_t rnd = r[5] >> 63;
    acc = (sfb_u128_t)r[6] + rnd;
    out[0] = (uint64_t)acc;
    out[1] = r[7] + (uint64_t)(acc >> 64);
    (void)r[0];
}

SFB_INLINE void sfb_mul_128x128(uint64_t out[4], const uint64_t a[2], const uint64_t b[2])
{
    sfb_u128_t acc = (sfb_u128_t)a[0] * b[0];
    out[0] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)a[0] * b[1];
    uint64_t t1 = (uint64_t)acc; uint64_t t2 = (uint64_t)(acc >> 64);
    acc = (sfb_u128_t)t1 + (sfb_u128_t)a[1] * b[0];
    out[1] = (uint64_t)acc; acc >>= 64;
    acc += (sfb_u128_t)t2 + (sfb_u128_t)a[1] * b[1];
    out[2] = (uint64_t)acc;
    out[3] = (uint64_t)(acc >> 64);
}

static void sfb_k1_glv_split(const uint64_t k[4],
                             int *neg1, uint64_t abs1[2],
                             int *neg2, uint64_t abs2[2])
{
    uint64_t c1[2], c2[2], p1[4], p2[4], r1[4], r2[4], t1[4];
    sfb_mul_shift_384(c1, k, SFB_K1_GLV_G1);
    sfb_mul_shift_384(c2, k, SFB_K1_GLV_G2);

    sfb_mul_128x128(p1, c1, SFB_K1_GLV_MB1);
    sfb_mul_128x128(p2, c2, SFB_K1_GLV_B2);

    if (sfb_u256_lt(p1, p2)) {
        *neg2 = 1;
        uint64_t bw = 0ULL;
        abs2[0] = sfb_subc(p2[0], p1[0], 0ULL, &bw);
        abs2[1] = p2[1] - p1[1] - bw;
        r2[0] = abs2[0]; r2[1] = abs2[1]; r2[2] = 0ULL; r2[3] = 0ULL;
        sfb_k1_fn_mul(t1, r2, SFB_K1_LAMBDA);
        sfb_k1_fn_add(r1, k, t1);
    } else {
        *neg2 = 0;
        uint64_t bw = 0ULL;
        abs2[0] = sfb_subc(p1[0], p2[0], 0ULL, &bw);
        abs2[1] = p1[1] - p2[1] - bw;
        r2[0] = abs2[0]; r2[1] = abs2[1]; r2[2] = 0ULL; r2[3] = 0ULL;
        sfb_k1_fn_mul(t1, r2, SFB_K1_LAMBDA);
        sfb_k1_fn_sub(r1, k, t1);
    }

    if (sfb_u256_lt(SFB_K1_HALF_N, r1)) {
        *neg1 = 1;
        sfb_k1_fn_neg(r1, r1);
    } else {
        *neg1 = 0;
    }
    abs1[0] = r1[0];
    abs1[1] = r1[1];
}

/* =========================================================================
 * secp256k1 XYZZ Coordinates & Signed-Window Pippenger MSM (128-bit Scalars)
 * ========================================================================= */

typedef struct {
    uint64_t x[4];
    uint64_t y[4];
    uint64_t zz[4];
    uint64_t zzz[4];
    int inf;
    int is_aff; /* 1 when zz == 1 and zzz == 1 */
} sfb_xyzz_t;

SFB_INLINE void sfb_xyzz_set_inf(sfb_xyzz_t *p)
{
    p->inf = 1;
    p->is_aff = 0;
}

SFB_NOINLINE void sfb_xyzz_dbl(sfb_xyzz_t *p)
{
    if (p->inf || sfb_k1_fp_is_zero(p->y)) {
        p->inf = 1;
        p->is_aff = 0;
        return;
    }
    uint64_t u[4], v[4], w[4], s[4], x2[4], m[4], m2[4], x3[4], y3[4], t[4], wy[4];

    /* dbl-2008-s-1 for a = 0: 6M + 3S */
    sfb_k1_fp_dbl(u, p->y);
    sfb_k1_fp_sqr(v, u);
    sfb_k1_fp_mul(w, u, v);
    sfb_k1_fp_mul(s, p->x, v);
    sfb_k1_fp_sqr(x2, p->x);
    sfb_k1_fp_dbl(t, x2);
    sfb_k1_fp_add(m, t, x2);
    sfb_k1_fp_sqr(m2, m);
    sfb_k1_fp_dbl(t, s);
    sfb_k1_fp_sub(x3, m2, t);
    sfb_k1_fp_sub(t, s, x3);
    sfb_k1_fp_mul(y3, m, t);
    sfb_k1_fp_mul(wy, w, p->y);
    sfb_k1_fp_sub(p->y, y3, wy);
    sfb_u256_copy(p->x, x3);

    if (p->is_aff) {
        sfb_u256_copy(p->zz, v);
        sfb_u256_copy(p->zzz, w);
        p->is_aff = 0;
    } else {
        sfb_k1_fp_mul(p->zz, v, p->zz);
        sfb_k1_fp_mul(p->zzz, w, p->zzz);
    }
}

/* madd-2008-s: XYZZ + Affine -> XYZZ (fast affine+affine shortcut when is_aff=1). */
SFB_NOINLINE void sfb_xyzz_madd(sfb_xyzz_t *a, const uint64_t x2[4], const uint64_t y2[4])
{
    if (a->inf) {
        sfb_u256_copy(a->x, x2);
        sfb_u256_copy(a->y, y2);
        a->zz[0] = 1ULL; a->zz[1] = 0ULL; a->zz[2] = 0ULL; a->zz[3] = 0ULL;
        a->zzz[0] = 1ULL; a->zzz[1] = 0ULL; a->zzz[2] = 0ULL; a->zzz[3] = 0ULL;
        a->inf = 0;
        a->is_aff = 1;
        return;
    }

    uint64_t u2[4], s2[4], p[4], r[4];
    if (a->is_aff) {
        sfb_k1_fp_sub(p, x2, a->x);
        sfb_k1_fp_sub(r, y2, a->y);
    } else {
        sfb_k1_fp_mul(u2, x2, a->zz);
        sfb_k1_fp_mul(s2, y2, a->zzz);
        sfb_k1_fp_sub(p, u2, a->x);
        sfb_k1_fp_sub(r, s2, a->y);
    }

    if (sfb_k1_fp_is_zero(p)) {
        if (sfb_k1_fp_is_zero(r)) {
            sfb_xyzz_dbl(a);
        } else {
            a->inf = 1;
            a->is_aff = 0;
        }
        return;
    }

    uint64_t pp[4], ppp[4], q[4], r2[4], x3[4], y3[4], t[4], y1ppp[4];
    sfb_k1_fp_sqr(pp, p);
    sfb_k1_fp_mul(ppp, p, pp);
    sfb_k1_fp_mul(q, a->x, pp);
    sfb_k1_fp_sqr(r2, r);
    sfb_k1_fp_sub(t, r2, ppp);
    sfb_k1_fp_sub(t, t, q);
    sfb_k1_fp_sub(x3, t, q);
    sfb_k1_fp_sub(t, q, x3);
    sfb_k1_fp_mul(y3, r, t);
    sfb_k1_fp_mul(y1ppp, a->y, ppp);
    sfb_k1_fp_sub(a->y, y3, y1ppp);
    sfb_u256_copy(a->x, x3);

    if (a->is_aff) {
        sfb_u256_copy(a->zz, pp);
        sfb_u256_copy(a->zzz, ppp);
        a->is_aff = 0;
    } else {
        sfb_k1_fp_mul(a->zz, a->zz, pp);
        sfb_k1_fp_mul(a->zzz, a->zzz, ppp);
    }
}

/* add-2008-s: XYZZ + XYZZ -> XYZZ (safe when out aliases a or b). */
SFB_NOINLINE void sfb_xyzz_add(sfb_xyzz_t *out, const sfb_xyzz_t *a, const sfb_xyzz_t *b)
{
    if (a->inf) { *out = *b; return; }
    if (b->inf) { *out = *a; return; }
    if (b->is_aff) {
        sfb_xyzz_t tmp = *a;
        sfb_xyzz_madd(&tmp, b->x, b->y);
        *out = tmp;
        return;
    }
    if (a->is_aff) {
        sfb_xyzz_t tmp = *b;
        sfb_xyzz_madd(&tmp, a->x, a->y);
        *out = tmp;
        return;
    }

    uint64_t u1[4], u2[4], s1[4], s2[4], p[4], r[4];
    sfb_k1_fp_mul(u1, a->x, b->zz);
    sfb_k1_fp_mul(u2, b->x, a->zz);
    sfb_k1_fp_mul(s1, a->y, b->zzz);
    sfb_k1_fp_mul(s2, b->y, a->zzz);
    sfb_k1_fp_sub(p, u2, u1);
    sfb_k1_fp_sub(r, s2, s1);

    if (sfb_k1_fp_is_zero(p)) {
        if (sfb_k1_fp_is_zero(r)) {
            sfb_xyzz_t tmp = *a;
            sfb_xyzz_dbl(&tmp);
            *out = tmp;
        } else {
            out->inf = 1;
            out->is_aff = 0;
        }
        return;
    }

    uint64_t pp[4], ppp[4], q[4], r2[4], x3[4], y3[4], t[4], s1ppp[4];
    uint64_t zz12[4], zzz12[4];
    sfb_k1_fp_sqr(pp, p);
    sfb_k1_fp_mul(ppp, p, pp);
    sfb_k1_fp_mul(q, u1, pp);
    sfb_k1_fp_sqr(r2, r);
    sfb_k1_fp_sub(t, r2, ppp);
    sfb_k1_fp_sub(t, t, q);
    sfb_k1_fp_sub(x3, t, q);
    sfb_k1_fp_sub(t, q, x3);
    sfb_k1_fp_mul(y3, r, t);
    sfb_k1_fp_mul(s1ppp, s1, ppp);
    sfb_k1_fp_sub(y3, y3, s1ppp);
    sfb_k1_fp_mul(zz12, a->zz, b->zz);
    sfb_k1_fp_mul(zzz12, a->zzz, b->zzz);
    sfb_k1_fp_mul(out->zz, zz12, pp);
    sfb_k1_fp_mul(out->zzz, zzz12, ppp);
    sfb_u256_copy(out->x, x3);
    sfb_u256_copy(out->y, y3);
    out->inf = 0;
    out->is_aff = 0;
}

/* =========================================================================
 * secp256k1 Jacobian Helpers (for ECDSA Chunk Verify & S*G in BIP-340 Batch)
 * ========================================================================= */

typedef struct {
    uint64_t x[4];
    uint64_t y[4];
    uint64_t z[4];
    int inf;
} sfb_k1_jac_t;

SFB_INLINE void sfb_k1_jac_dbl_body(uint64_t rx[4], uint64_t ry[4], uint64_t rz[4])
{
    uint64_t s[4], l[4], t[4], x2[4], s2[4], l2[4], tmp[4];

    /* 3M + 4S with L = (3/2)*X^2 and Z3 = Y*Z */
    sfb_k1_fp_sqr(x2, rx);
    sfb_k1_fp_sqr(s, ry);
    sfb_k1_fp_mul(t, rx, s);
    sfb_k1_fp_half(tmp, x2);
    sfb_k1_fp_add(l, x2, tmp);
    sfb_k1_fp_sqr(l2, l);
    sfb_k1_fp_sqr(s2, s);

    sfb_k1_fp_mul(rz, ry, rz);
    sfb_k1_fp_dbl(tmp, t);
    sfb_k1_fp_sub(rx, l2, tmp);
    sfb_k1_fp_sub(tmp, t, rx);
    sfb_k1_fp_mul(ry, l, tmp);
    sfb_k1_fp_sub(ry, ry, s2);
}

SFB_NOINLINE void sfb_k1_jac_dbl(sfb_k1_jac_t *p)
{
    if (p->inf || sfb_k1_fp_is_zero(p->y)) {
        p->inf = 1;
        return;
    }
    sfb_k1_jac_dbl_body(p->x, p->y, p->z);
}

SFB_NOINLINE void sfb_k1_jac_dbl_n(sfb_k1_jac_t *p, int n)
{
    if (p->inf) return;
    uint64_t rx[4] = { p->x[0], p->x[1], p->x[2], p->x[3] };
    uint64_t ry[4] = { p->y[0], p->y[1], p->y[2], p->y[3] };
    uint64_t rz[4] = { p->z[0], p->z[1], p->z[2], p->z[3] };
    for (int i = 0; i < n; ++i) {
        sfb_k1_jac_dbl_body(rx, ry, rz);
    }
    sfb_u256_copy(p->x, rx);
    sfb_u256_copy(p->y, ry);
    sfb_u256_copy(p->z, rz);
}

SFB_NOINLINE void sfb_k1_jac_madd(sfb_k1_jac_t *p, const uint64_t qx[4], const uint64_t qy[4])
{
    if (p->inf) {
        sfb_u256_copy(p->x, qx);
        sfb_u256_copy(p->y, qy);
        p->z[0] = 1ULL; p->z[1] = 0ULL; p->z[2] = 0ULL; p->z[3] = 0ULL;
        p->inf = 0;
        return;
    }
    uint64_t z2[4], u2[4], s2[4], h[4], r[4], h2[4], h3[4], u1h2[4], t[4], x3[4], y3[4];
    sfb_k1_fp_sqr(z2, p->z);
    sfb_k1_fp_mul(u2, qx, z2);
    sfb_k1_fp_mul(t, p->z, z2);
    sfb_k1_fp_mul(s2, qy, t);
    sfb_k1_fp_sub(h, u2, p->x);
    sfb_k1_fp_sub(r, s2, p->y);
    if (sfb_k1_fp_is_zero(h)) {
        if (sfb_k1_fp_is_zero(r)) {
            sfb_k1_jac_dbl(p);
        } else {
            p->inf = 1;
        }
        return;
    }
    sfb_k1_fp_sqr(h2, h);
    sfb_k1_fp_mul(h3, h2, h);
    sfb_k1_fp_mul(u1h2, p->x, h2);
    sfb_k1_fp_sqr(x3, r);
    sfb_k1_fp_sub(x3, x3, h3);
    sfb_k1_fp_dbl(t, u1h2);
    sfb_k1_fp_sub(x3, x3, t);
    sfb_k1_fp_sub(t, u1h2, x3);
    sfb_k1_fp_mul(y3, r, t);
    sfb_k1_fp_mul(t, p->y, h3);
    sfb_k1_fp_sub(p->y, y3, t);
    sfb_k1_fp_mul(p->z, p->z, h);
    sfb_u256_copy(p->x, x3);
}

SFB_NOINLINE void sfb_k1_jac_madd_zscaled(sfb_k1_jac_t *p,
                                    const uint64_t qx[4],
                                    const uint64_t qy[4],
                                    const uint64_t z_global[4])
{
    if (p->inf) {
        uint64_t zg2[4], zg3[4];
        sfb_k1_fp_sqr(zg2, z_global);
        sfb_k1_fp_mul(zg3, zg2, z_global);
        sfb_k1_fp_mul(p->x, qx, zg2);
        sfb_k1_fp_mul(p->y, qy, zg3);
        p->z[0] = 1ULL; p->z[1] = 0ULL; p->z[2] = 0ULL; p->z[3] = 0ULL;
        p->inf = 0;
        return;
    }
    uint64_t zz[4], z2[4], u2[4], s2[4], h[4], r[4], h2[4], h3[4], u1h2[4], t[4], x3[4], y3[4];
    sfb_k1_fp_mul(zz, p->z, z_global);
    sfb_k1_fp_sqr(z2, zz);
    sfb_k1_fp_mul(u2, qx, z2);
    sfb_k1_fp_mul(t, zz, z2);
    sfb_k1_fp_mul(s2, qy, t);
    sfb_k1_fp_sub(h, u2, p->x);
    sfb_k1_fp_sub(r, s2, p->y);
    if (sfb_k1_fp_is_zero(h)) {
        if (sfb_k1_fp_is_zero(r)) {
            sfb_k1_jac_dbl(p);
        } else {
            p->inf = 1;
        }
        return;
    }
    sfb_k1_fp_sqr(h2, h);
    sfb_k1_fp_mul(h3, h2, h);
    sfb_k1_fp_mul(u1h2, p->x, h2);
    sfb_k1_fp_sqr(x3, r);
    sfb_k1_fp_sub(x3, x3, h3);
    sfb_k1_fp_dbl(t, u1h2);
    sfb_k1_fp_sub(x3, x3, t);
    sfb_k1_fp_sub(t, u1h2, x3);
    sfb_k1_fp_mul(y3, r, t);
    sfb_k1_fp_mul(t, p->y, h3);
    sfb_k1_fp_sub(p->y, y3, t);
    sfb_k1_fp_mul(p->z, p->z, h);
    sfb_u256_copy(p->x, x3);
}

static int sfb_k1_wnaf_128(const uint64_t k[2], int w, int16_t out[132])
{
    uint64_t k0 = k[0], k1 = k[1], k2 = 0ULL;
    const int two_w = 1 << w;
    const int half = two_w >> 1;
    const uint64_t mask_w = (uint64_t)(two_w - 1);
    int i = 0;

    while ((k0 | k1 | k2) != 0ULL && i < 132) {
        if ((k0 & 1ULL) != 0ULL) {
            int d_u = (int)(k0 & mask_w);
            if (d_u >= half) {
                int d = d_u - two_w;
                out[i] = (int16_t)d;
                uint64_t add = (uint64_t)(-d);
                uint64_t c = 0ULL;
                k0 = sfb_addc(k0, add, 0ULL, &c);
                k1 = sfb_addc(k1, 0ULL, c, &c);
                k2 += c;
            } else {
                out[i] = (int16_t)d_u;
                k0 -= (uint64_t)d_u;
            }
        } else {
            out[i] = 0;
        }
        k0 = (k0 >> 1) | (k1 << 63);
        k1 = (k1 >> 1) | (k2 << 63);
        k2 >>= 1;
        ++i;
    }
#if defined(__CPROVER__) || defined(__CPROVER)
    __CPROVER_assert((k0 | k1 | k2) == 0ULL, "sfb_k1_wnaf_128 consumed all scalar bits");
#endif
    if ((k0 | k1 | k2) != 0ULL) {
        return -1;
    }
    return i;
}

/* Evaluate S * G into XYZZ using GLV split + w=13 sfj_k1_pub_g_table.
 * Returns 1 on success, 0 on fail-closed wNAF overflow. */
static int sfb_k1_mul_g_xyzz(sfb_xyzz_t *out, const uint64_t s_in[4])
{
    uint64_t s[4] = { s_in[0], s_in[1], s_in[2], s_in[3] };
    sfb_k1_fn_canon(s);
    if (sfb_u256_is_zero(s)) {
        sfb_xyzz_set_inf(out);
        return 1;
    }
    int neg1 = 0, neg2 = 0;
    uint64_t abs1[2], abs2[2];
    sfb_k1_glv_split(s, &neg1, abs1, &neg2, abs2);

    int16_t w1[132], w2[132];
    int l1 = sfb_k1_wnaf_128(abs1, (int)SFJ_K1_PUB_W, w1);
    int l2 = sfb_k1_wnaf_128(abs2, (int)SFJ_K1_PUB_W, w2);
    if (l1 < 0 || l2 < 0) {
        sfb_xyzz_set_inf(out);
        return 0;
    }
    int max_len = (l1 > l2) ? l1 : l2;

    sfb_k1_jac_t r;
    r.inf = 1;
    const uint64_t *g_xy = sfj_k1_pub_g_table;
    const uint64_t *phig_x = sfj_k1_pub_g_table + SFJ_K1_PUB_PHIG_X_OFFSET;
    uint64_t py_buf[4];

    for (int bit = max_len - 1; bit >= 0; --bit) {
        if (!r.inf) sfb_k1_jac_dbl(&r);
        if (bit < l1 && w1[bit] != 0) {
            int d = w1[bit];
            int eff_neg = (d < 0) ? !neg1 : neg1;
            size_t idx = (size_t)(((d < 0 ? -d : d) - 1) >> 1);
            const uint64_t *px = g_xy + idx * 8U;
            const uint64_t *py = px + 4U;
            if (eff_neg) { sfb_k1_fp_neg_canon(py_buf, py); py = py_buf; }
            sfb_k1_jac_madd(&r, px, py);
        }
        if (bit < l2 && w2[bit] != 0) {
            int d = w2[bit];
            int eff_neg = (d < 0) ? !neg2 : neg2;
            size_t idx = (size_t)(((d < 0 ? -d : d) - 1) >> 1);
            const uint64_t *px = phig_x + idx * 4U;
            const uint64_t *py = g_xy + idx * 8U + 4U;
            if (eff_neg) { sfb_k1_fp_neg_canon(py_buf, py); py = py_buf; }
            sfb_k1_jac_madd(&r, px, py);
        }
    }

    if (r.inf || sfb_k1_fp_is_zero(r.z)) {
        sfb_xyzz_set_inf(out);
        return 1;
    }
    sfb_u256_copy(out->x, r.x);
    sfb_u256_copy(out->y, r.y);
    sfb_k1_fp_sqr(out->zz, r.z);
    sfb_k1_fp_mul(out->zzz, out->zz, r.z);
    out->inf = 0;
    out->is_aff = 0;
    return 1;
}

/* =========================================================================
 * secp256k1 Global-Z w=5 Q-Table + Chunk-Local Key Cache (for ECDSA Batch)
 * ========================================================================= */

#define SFB_QTBL_SLOTS 8U
#define SFB_QTBL_LIMBS_PER_SLOT 4U
#define SFB_QTBL_U64_LEN (SFB_QTBL_SLOTS * SFB_QTBL_LIMBS_PER_SLOT)

typedef struct {
    uint8_t raw_pk[65];
    uint8_t raw_len;
    int valid_tbl;
    uint64_t qx[4];
    uint64_t qy[4];
    uint64_t tbl_x[SFB_QTBL_U64_LEN];
    uint64_t tbl_y[SFB_QTBL_U64_LEN];
    uint64_t phiq_x[SFB_QTBL_U64_LEN];
    uint64_t z_global[4];
} sfb_k1_qcache_entry_t;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(SFB_QTBL_SLOTS == 8U, "Q-table slot count must be 8");
_Static_assert(sizeof(((sfb_k1_qcache_entry_t *)0)->tbl_x) ==
               SFB_QTBL_SLOTS * SFB_QTBL_LIMBS_PER_SLOT * sizeof(uint64_t),
               "k1 tbl_x size must match SFB_QTBL_SLOTS * 4 limbs");
_Static_assert(sizeof(((sfb_k1_qcache_entry_t *)0)->tbl_y) ==
               SFB_QTBL_SLOTS * SFB_QTBL_LIMBS_PER_SLOT * sizeof(uint64_t),
               "k1 tbl_y size must match SFB_QTBL_SLOTS * 4 limbs");
_Static_assert(sizeof(((sfb_k1_qcache_entry_t *)0)->phiq_x) ==
               SFB_QTBL_SLOTS * SFB_QTBL_LIMBS_PER_SLOT * sizeof(uint64_t),
               "k1 phiq_x size must match SFB_QTBL_SLOTS * 4 limbs");
#endif

#ifdef SFJ_TEST_HOOKS
static _Atomic int g_sfb_test_qtable_write_fail_at = -1;

SFJ_HIDDEN void sfj_test_sfb_set_qtable_write_fail_at(int countdown);
SFJ_HIDDEN void sfj_test_sfb_set_qtable_write_fail_at(int countdown)
{
    atomic_store_explicit(&g_sfb_test_qtable_write_fail_at, countdown, memory_order_release);
}
#endif

/* Checked bounded precomputation table slot write (V032-H-012 / A2-07 / A2-17).
 * dst holds cap 256-bit (4-limb) slots (cap * 4 uint64_t elements).
 * Returns 1 on success, or 0 without writing on NULL, OOB index, or injected fault. */
static int sfb_qtable_write_u256_checked(uint64_t *dst,
                                         size_t cap,
                                         size_t idx,
                                         const uint64_t src[4])
{
    if (dst == NULL || src == NULL || idx >= cap) {
        return 0;
    }
#ifdef SFJ_TEST_HOOKS
    int cur = atomic_load_explicit(&g_sfb_test_qtable_write_fail_at, memory_order_acquire);
    while (cur >= 0) {
        int next = (cur == 0) ? -1 : (cur - 1);
        if (atomic_compare_exchange_weak_explicit(
                &g_sfb_test_qtable_write_fail_at, &cur, next,
                memory_order_acq_rel, memory_order_acquire)) {
            if (cur == 0) {
                return 0;
            }
            break;
        }
    }
#endif
    sfb_u256_copy(dst + (idx * 4U), src);
    return 1;
}

static void sfb_k1_qtable_invalidate(sfb_k1_qcache_entry_t *e)
{
    if (e == NULL) return;
    e->valid_tbl = 0;
    for (size_t i = 0U; i < SFB_QTBL_U64_LEN; ++i) {
        e->tbl_x[i] = 0ULL;
        e->tbl_y[i] = 0ULL;
        e->phiq_x[i] = 0ULL;
    }
    for (size_t k = 0U; k < 4U; ++k) {
        e->z_global[k] = 0ULL;
    }
}

static int sfb_k1_build_globalz_qtable(sfb_k1_qcache_entry_t *e)
{
    if (e == NULL) return 0;
    sfb_k1_qtable_invalidate(e);

    uint64_t qx[4], qy[4];
    sfb_u256_copy(qx, e->qx);
    sfb_u256_copy(qy, e->qy);
    if (sfb_k1_fp_is_zero(qy)) {
        sfb_k1_qtable_invalidate(e);
        return 0;
    }

    /* 2Q in Jacobian (Z=1 -> Z_2Q = 2*qy) */
    uint64_t xx[4], m[4], yy[4], s[4], x2[4], y2[4], z2[4], t[4];
    sfb_k1_fp_sqr(xx, qx);
    sfb_k1_fp_dbl(t, xx);
    sfb_k1_fp_add(m, t, xx); /* 3*qx^2 */
    sfb_k1_fp_sqr(yy, qy);
    sfb_k1_fp_mul(t, qx, yy);
    sfb_k1_fp_dbl(s, t);
    sfb_k1_fp_dbl(s, s);     /* 4*qx*qy^2 */
    sfb_k1_fp_sqr(x2, m);
    sfb_k1_fp_dbl(t, s);
    sfb_k1_fp_sub(x2, x2, t);
    sfb_k1_fp_sub(t, s, x2);
    sfb_k1_fp_mul(y2, m, t);
    sfb_k1_fp_sqr(t, yy);
    sfb_k1_fp_dbl(t, t);
    sfb_k1_fp_dbl(t, t);
    sfb_k1_fp_dbl(t, t);     /* 8*qy^4 */
    sfb_k1_fp_sub(y2, y2, t);
    sfb_k1_fp_dbl(z2, qy);

    /* Rescale Q to Z = z2 so Q and 2Q share Z = z2 */
    uint64_t z2_2[4], z2_3[4], qx_sc[4], qy_sc[4];
    sfb_k1_fp_sqr(z2_2, z2);
    sfb_k1_fp_mul(z2_3, z2_2, z2);
    sfb_k1_fp_mul(qx_sc, qx, z2_2);
    sfb_k1_fp_mul(qy_sc, qy, z2_3);
    if (!sfb_qtable_write_u256_checked(e->tbl_x, SFB_QTBL_SLOTS, 0U, qx_sc) ||
        !sfb_qtable_write_u256_checked(e->tbl_y, SFB_QTBL_SLOTS, 0U, qy_sc)) {
        sfb_k1_qtable_invalidate(e);
        return 0;
    }

    uint64_t dx[4], dy[4], zr[SFB_QTBL_SLOTS][4], z_acc[4];
    sfb_u256_copy(dx, x2);
    sfb_u256_copy(dy, y2);
    sfb_u256_copy(z_acc, z2);

    uint64_t px[4], py[4];
    sfb_u256_copy(px, e->tbl_x);
    sfb_u256_copy(py, e->tbl_y);

    for (size_t i = 1U; i < SFB_QTBL_SLOTS; ++i) {
        uint64_t h[4], r[4], hh[4], ud[4], up[4], hhh[4], sd[4], xn[4], yn[4], t1[4], t2[4];
        sfb_k1_fp_sub(h, px, dx);
        if (sfb_k1_fp_is_zero(h)) {
            sfb_k1_qtable_invalidate(e);
            return 0;
        }
        sfb_u256_copy(zr[i], h);
        sfb_k1_fp_sub(r, py, dy);
        sfb_k1_fp_sqr(hh, h);
        sfb_k1_fp_mul(ud, dx, hh);
        sfb_k1_fp_mul(up, px, hh);
        sfb_k1_fp_sub(hhh, up, ud);
        sfb_k1_fp_mul(sd, dy, hhh);
        sfb_k1_fp_sqr(t1, r);
        sfb_k1_fp_add(t2, ud, up);
        sfb_k1_fp_sub(xn, t1, t2);
        sfb_k1_fp_sub(t1, ud, xn);
        sfb_k1_fp_mul(t2, r, t1);
        sfb_k1_fp_sub(yn, t2, sd);

        if (!sfb_qtable_write_u256_checked(e->tbl_x, SFB_QTBL_SLOTS, i, xn) ||
            !sfb_qtable_write_u256_checked(e->tbl_y, SFB_QTBL_SLOTS, i, yn)) {
            sfb_k1_qtable_invalidate(e);
            return 0;
        }
        sfb_u256_copy(dx, ud);
        sfb_u256_copy(dy, sd);
        sfb_u256_copy(px, xn);
        sfb_u256_copy(py, yn);
        sfb_k1_fp_mul(z_acc, z_acc, h);
    }

    if (sfb_k1_fp_is_zero(z_acc)) {
        sfb_k1_qtable_invalidate(e);
        return 0;
    }

    /* Rescale tbl[6..0] up to common z_global = z_acc with ZERO field inversions! */
    uint64_t zs[4];
    sfb_u256_copy(zs, zr[7]);
    for (int i = 6; i >= 0; --i) {
        uint64_t zs2[4], zs3[4], rx_i[4], ry_i[4];
        sfb_k1_fp_sqr(zs2, zs);
        sfb_k1_fp_mul(zs3, zs2, zs);
        sfb_k1_fp_mul(rx_i, e->tbl_x + ((size_t)i * 4U), zs2);
        sfb_k1_fp_mul(ry_i, e->tbl_y + ((size_t)i * 4U), zs3);
        if (!sfb_qtable_write_u256_checked(e->tbl_x, SFB_QTBL_SLOTS, (size_t)i, rx_i) ||
            !sfb_qtable_write_u256_checked(e->tbl_y, SFB_QTBL_SLOTS, (size_t)i, ry_i)) {
            sfb_k1_qtable_invalidate(e);
            return 0;
        }
        if (i > 0) {
            sfb_k1_fp_mul(zs, zs, zr[i]);
        }
    }
    sfb_u256_copy(e->z_global, z_acc);
    for (size_t i = 0U; i < SFB_QTBL_SLOTS; ++i) {
        uint64_t bx[4];
        sfb_k1_fp_mul(bx, e->tbl_x + (i * 4U), SFB_K1_BETA);
        if (!sfb_qtable_write_u256_checked(e->phiq_x, SFB_QTBL_SLOTS, i, bx)) {
            sfb_k1_qtable_invalidate(e);
            return 0;
        }
    }
    e->valid_tbl = 1;
    return 1;
}

/* Direct secp256k1 ECDSA verification from pre-computed (u1, u2) + cached Q-table. */
static int sfb_k1_verify_u1u2_cached(const uint64_t u1[4],
                                     const uint64_t u2[4],
                                     const uint64_t r_in[4],
                                     sfb_k1_qcache_entry_t *qc)
{
    int neg1 = 0, neg2 = 0, neg3 = 0, neg4 = 0;
    uint64_t a1[2], a2[2], a3[2], a4[2];
    sfb_k1_glv_split(u1, &neg1, a1, &neg2, a2);
    sfb_k1_glv_split(u2, &neg3, a3, &neg4, a4);

    int16_t w1[132], w2[132], w3[132], w4[132];
    memset(w1, 0, sizeof(w1));
    memset(w2, 0, sizeof(w2));
    memset(w3, 0, sizeof(w3));
    memset(w4, 0, sizeof(w4));

    int l1 = sfb_k1_wnaf_128(a1, (int)SFJ_K1_PUB_W, w1);
    int l2 = sfb_k1_wnaf_128(a2, (int)SFJ_K1_PUB_W, w2);
    int l3 = sfb_k1_wnaf_128(a3, 5, w3);
    int l4 = sfb_k1_wnaf_128(a4, 5, w4);
    if (l1 < 0 || l2 < 0 || l3 < 0 || l4 < 0) {
        return -1;
    }

    int max_len = l1;
    if (l2 > max_len) max_len = l2;
    if (l3 > max_len) max_len = l3;
    if (l4 > max_len) max_len = l4;
    if (max_len == 0) return 0;

    if (!qc->valid_tbl && (l3 > 0 || l4 > 0)) {
        if (!sfb_k1_build_globalz_qtable(qc)) {
            /* Explicit precomputation table error (V032-H-012): table remains unavailable. */
            return -1;
        }
    }

    sfb_k1_jac_t res;
    res.inf = 1;
    const uint64_t *g_xy = sfj_k1_pub_g_table;
    const uint64_t *phig_x = sfj_k1_pub_g_table + SFJ_K1_PUB_PHIG_X_OFFSET;
    uint64_t py_buf[4];

    int use_zg = qc->valid_tbl;
    int bit = max_len - 1;
    while (bit >= 0) {
        int d1 = w1[bit];
        if (d1 != 0) {
            int eff_neg = (d1 < 0) ? !neg1 : neg1;
            size_t idx = (size_t)(((d1 < 0 ? -d1 : d1) - 1) >> 1);
            const uint64_t *px = g_xy + idx * 8U;
            const uint64_t *py = px + 4U;
            if (eff_neg) { sfb_k1_fp_neg_canon(py_buf, py); py = py_buf; }
            if (use_zg) sfb_k1_jac_madd_zscaled(&res, px, py, qc->z_global);
            else        sfb_k1_jac_madd(&res, px, py);
        }
        int d2 = w2[bit];
        if (d2 != 0) {
            int eff_neg = (d2 < 0) ? !neg2 : neg2;
            size_t idx = (size_t)(((d2 < 0 ? -d2 : d2) - 1) >> 1);
            const uint64_t *px = phig_x + idx * 4U;
            const uint64_t *py = g_xy + idx * 8U + 4U;
            if (eff_neg) { sfb_k1_fp_neg_canon(py_buf, py); py = py_buf; }
            if (use_zg) sfb_k1_jac_madd_zscaled(&res, px, py, qc->z_global);
            else        sfb_k1_jac_madd(&res, px, py);
        }
        int d3 = w3[bit];
        if (d3 != 0) {
            int eff_neg = (d3 < 0) ? !neg3 : neg3;
            size_t idx = (size_t)(((d3 < 0 ? -d3 : d3) - 1) >> 1);
            const uint64_t *py = qc->tbl_y + (idx * 4U);
            if (eff_neg) { sfb_k1_fp_neg(py_buf, py); py = py_buf; }
            sfb_k1_jac_madd(&res, qc->tbl_x + (idx * 4U), py);
        }
        int d4 = w4[bit];
        if (d4 != 0) {
            int eff_neg = (d4 < 0) ? !neg4 : neg4;
            size_t idx = (size_t)(((d4 < 0 ? -d4 : d4) - 1) >> 1);
            const uint64_t *py = qc->tbl_y + (idx * 4U);
            if (eff_neg) { sfb_k1_fp_neg(py_buf, py); py = py_buf; }
            sfb_k1_jac_madd(&res, qc->phiq_x + (idx * 4U), py);
        }
        if (bit == 0) break;
        int dbls = 0;
        do {
            --bit;
            ++dbls;
        } while (bit > 0 && (w1[bit] | w2[bit] | w3[bit] | w4[bit]) == 0);
        sfb_k1_jac_dbl_n(&res, dbls);
    }

    if (res.inf || sfb_k1_fp_is_zero(res.z)) return 0;
    if (use_zg) {
        sfb_k1_fp_mul(res.z, res.z, qc->z_global);
    }

    uint64_t z2[4], lhs[4];
    sfb_k1_fp_sqr(z2, res.z);
    sfb_k1_fp_mul(lhs, r_in, z2);
    if (sfb_k1_fp_eq(res.x, lhs)) return 1;

    if (sfb_u256_lt(r_in, SFB_K1_P_MINUS_N)) {
        uint64_t r_plus_n[4], c = 0ULL;
        r_plus_n[0] = sfb_addc(r_in[0], SFB_K1_N[0], 0ULL, &c);
        r_plus_n[1] = sfb_addc(r_in[1], SFB_K1_N[1], c, &c);
        r_plus_n[2] = sfb_addc(r_in[2], SFB_K1_N[2], c, &c);
        r_plus_n[3] = sfb_addc(r_in[3], SFB_K1_N[3], c, &c);
        sfb_k1_fp_mul(lhs, r_plus_n, z2);
        if (sfb_k1_fp_eq(res.x, lhs)) return 1;
    }
    return 0;
}

/* Parse SEC1 pubkey (33B compressed; optionally 65B uncompressed if allow_uncomp)
 * with chunk-local cache lookup. Returns cache index >= 0, or -1 if invalid. */
static int sfb_k1_lookup_or_parse_pk(const uint8_t *pk,
                                     size_t pk_len,
                                     int allow_uncomp,
                                     sfb_k1_qcache_entry_t *cache,
                                     size_t *cache_cnt)
{
    if (pk_len != 33U && !(allow_uncomp && pk_len == 65U)) return -1;
    if (pk_len == 33U && pk[0] != 0x02U && pk[0] != 0x03U) return -1;
    if (pk_len == 65U && pk[0] != 0x04U) return -1;

    size_t n = *cache_cnt;
    for (size_t i = 0U; i < n; ++i) {
        if ((size_t)cache[i].raw_len == pk_len &&
            memcmp(cache[i].raw_pk, pk, pk_len) == 0) {
            return (int)i;
        }
    }

    uint64_t xy[8];
    if (pk_len == 33U) {
        uint64_t x[4];
        sfb_be32_to_le4(pk + 1U, x);
        if (!sfb_k1_decompress_xy(xy, x, (uint64_t)(pk[0] & 1U))) return -1;
    } else {
        sfb_be32_to_le4(pk + 1U, xy);
        sfb_be32_to_le4(pk + 33U, xy + 4U);
        if (!sfb_k1_point_is_on_curve(xy, xy + 4U)) return -1;
    }

    if (n >= SFB_MAX_CHUNK) {
        return -1;
    }
    size_t idx = n;
    memcpy(cache[idx].raw_pk, pk, pk_len);
    cache[idx].raw_len = (uint8_t)pk_len;
    cache[idx].valid_tbl = 0;
    sfb_u256_copy(cache[idx].qx, xy);
    sfb_u256_copy(cache[idx].qy, xy + 4U);
    *cache_cnt = n + 1U;
    return (int)idx;
}

/* =========================================================================
 * Exported Public Entrypoint 1: secp256k1 ECDSA Chunked Batch Verification
 * (Filters zero/out-of-range/high-S up front, Montgomery batch s_i^-1 mod n)
 * ========================================================================= */

typedef struct {
    int orig_idx;
    int qcache_idx;
    uint64_t z[4];
    uint64_t r[4];
    uint64_t s[4];
} sfb_ecdsa_lane_t;

SFJ_HIDDEN int32_t sfj_pub_verify_ecdsa_k1_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    uint32_t profile,
    uint8_t *out_status)
{
    if (!chunk_buf || !out_status || chunk_len < 0 ||
        item_count < 0 || item_count > (int32_t)SFB_MAX_CHUNK) {
        return SFJ_ERROR;
    }
    if (profile != (uint32_t)SFJ_BATCH_PROFILE_K1_CIP49 &&
        profile != (uint32_t)SFJ_BATCH_PROFILE_K1_BITCOIN_DER) {
        return SFJ_ERROR;
    }
    if (item_count == 0) {
        return (chunk_len == 0) ? SFJ_OK : SFJ_ERROR;
    }

    sfb_k1_qcache_entry_t qcache[SFB_MAX_CHUNK];
    size_t qcache_cnt = 0U;
    sfb_ecdsa_lane_t active[SFB_MAX_CHUNK];
    int active_cnt = 0;

    size_t pos = 0U;
    const size_t total = (size_t)chunk_len;
    const int is_cip49 = (profile == (uint32_t)SFJ_BATCH_PROFILE_K1_CIP49);

    /* Phase 1: Parse & filter invalid/malformed/out-of-range/zero lanes up front. */
    for (int i = 0; i < item_count; ++i) {
        if (total - pos < 4U) return SFJ_ERROR;
        uint32_t ilen = sfb_load_le32(chunk_buf + pos);
        pos += 4U;
        if ((size_t)ilen > total - pos) return SFJ_ERROR;
        const uint8_t *item = chunk_buf + pos;
        pos += (size_t)ilen;

        sfb_triple_t tr;
        if (!sfb_parse_triple(item, (size_t)ilen, &tr)) {
            out_status[i] = (uint8_t)SFJ_BATCH_INVALID_ITEM;
            continue;
        }

        int qidx = sfb_k1_lookup_or_parse_pk(tr.pk, tr.pk_len, !is_cip49, qcache, &qcache_cnt);
        if (qidx < 0) {
            out_status[i] = (uint8_t)SFJ_BATCH_MALFORMED;
            continue;
        }

        if (tr.msg_len != 32U) {
            out_status[i] = (uint8_t)SFJ_BATCH_MALFORMED;
            continue;
        }

        uint8_t r32[32], s32[32];
        if (is_cip49) {
            if (tr.sig_len != 64U) {
                out_status[i] = (uint8_t)SFJ_BATCH_MALFORMED;
                continue;
            }
            memcpy(r32, tr.sig, 32U);
            memcpy(s32, tr.sig + 32U, 32U);
        } else {
            if (!sfb_der_parse_rs(tr.sig, tr.sig_len, r32, s32)) {
                /* Route any non-standard DER edge case to exact serial fallback. */
                out_status[i] = (uint8_t)SFJ_BATCH_FALLBACK_SERIAL;
                continue;
            }
        }

        uint64_t r[4], s[4], z[4];
        sfb_be32_to_le4(r32, r);
        sfb_be32_to_le4(s32, s);

        if (!sfb_u256_lt(r, SFB_K1_N) || !sfb_u256_lt(s, SFB_K1_N)) {
            /* CIP-49: r>=n or s>=n is MalformedInputError; Bitcoin DER: InvalidSignature. */
            out_status[i] = is_cip49 ? (uint8_t)SFJ_BATCH_MALFORMED
                                     : (uint8_t)SFJ_BATCH_INVALID_SIG;
            continue;
        }

        /* Enforce strict low-S policy BEFORE Montgomery batch inversion. */
        if (!sfb_u256_is_zero(s) && sfb_u256_lt(SFB_K1_HALF_N, s)) {
            /* CIP-49: high-S is InvalidSignature; Bitcoin DER (BIP-146): MalformedInputError. */
            out_status[i] = is_cip49 ? (uint8_t)SFJ_BATCH_INVALID_SIG
                                     : (uint8_t)SFJ_BATCH_MALFORMED;
            continue;
        }

        /* Filter r == 0 or s == 0 strictly BEFORE Montgomery batch inversion! */
        if (sfb_u256_is_zero(r) || sfb_u256_is_zero(s)) {
            out_status[i] = (uint8_t)SFJ_BATCH_INVALID_SIG;
            continue;
        }

        sfb_be32_to_le4(tr.msg, z);
        sfb_k1_fn_canon(z);

        sfb_ecdsa_lane_t *lane = &active[active_cnt++];
        lane->orig_idx = i;
        lane->qcache_idx = qidx;
        sfb_u256_copy(lane->z, z);
        sfb_u256_copy(lane->r, r);
        sfb_u256_copy(lane->s, s);
    }

    if (pos != total) {
        return SFJ_ERROR;
    }
    if (active_cnt == 0) {
        return SFJ_OK;
    }

    /* Phase 2: Montgomery batch inversion s_j^-1 mod n_k1 (all active s_j in [1, n-1]). */
    uint64_t prefix[SFB_MAX_CHUNK][4];
    uint64_t s_inv[SFB_MAX_CHUNK][4];

    sfb_u256_copy(prefix[0], active[0].s);
    for (int j = 1; j < item_count && j < active_cnt; ++j) {
        sfb_k1_fn_mul(prefix[j], prefix[j - 1], active[j].s);
    }

    uint64_t inv_acc[4];
    if (!sfb_k1_fn_inv(inv_acc, prefix[active_cnt - 1])) {
        return SFJ_ERROR;
    }

    for (int step = 0; step < item_count && step < active_cnt - 1; ++step) {
        int j = active_cnt - 1 - step;
        sfb_k1_fn_mul(s_inv[j], inv_acc, prefix[j - 1]);
        sfb_k1_fn_mul(inv_acc, inv_acc, active[j].s);
    }
    sfb_u256_copy(s_inv[0], inv_acc);

    /* Phase 3: Direct (u1_j, u2_j) per-lane verification with cached Q-tables. */
    for (int j = 0; j < item_count && j < active_cnt; ++j) {
        uint64_t u1[4], u2[4];
        sfb_k1_fn_mul(u1, active[j].z, s_inv[j]);
        sfb_k1_fn_mul(u2, active[j].r, s_inv[j]);
        int ok = sfb_k1_verify_u1u2_cached(u1, u2, active[j].r, &qcache[active[j].qcache_idx]);
        if (ok < 0) {
            return SFJ_ERROR;
        }
        out_status[active[j].orig_idx] = (ok != 0) ? (uint8_t)SFJ_BATCH_OK
                                                   : (uint8_t)SFJ_BATCH_INVALID_SIG;
    }

    return SFJ_OK;
}

/* =========================================================================
 * NIST P-256 4x64 Montgomery Field (Fp), Scalar (Fn), Co-Z Q-Table & Batch
 * ========================================================================= */

#define SFB_P256_P0 0xFFFFFFFFFFFFFFFFULL
#define SFB_P256_P1 0x00000000FFFFFFFFULL
#define SFB_P256_P2 0x0000000000000000ULL
#define SFB_P256_P3 0xFFFFFFFF00000001ULL

static const uint64_t SFB_P256_P[4] = {
    SFB_P256_P0, SFB_P256_P1, SFB_P256_P2, SFB_P256_P3
};

static const uint64_t SFB_P256_N[4] = {
    0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E84ULL,
    0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL
};

static const uint64_t SFB_P256_P_MINUS_N[4] = {
    SFJ_P256_P_MINUS_N_0, SFJ_P256_P_MINUS_N_1,
    SFJ_P256_P_MINUS_N_2, SFJ_P256_P_MINUS_N_3
};

static const uint64_t SFB_P256_FP_R2[4] = {
    0x0000000000000003ULL, 0xFFFFFFFBFFFFFFFFULL,
    0xFFFFFFFFFFFFFFFEULL, 0x00000004FFFFFFFDULL
};

static const uint64_t SFB_P256_FN_R2[4] = {
    0x83244C95BE79EEA2ULL, 0x4699799C49BD6FA6ULL,
    0x2845B2392B6BEC59ULL, 0x66E12D94F3D95620ULL
};

#define SFB_P256_FN_N0_PRIME 0xCCD1C8AAEE00BC4FULL

static const int64_t SFB_P256_PM62[5] = {
    0x3FFFFFFFFFFFFFFFLL, 0x00000003FFFFFFFFLL,
    0x0000000000000000LL, 0x3FFFFFC000000040LL,
    0x00000000000000FFLL
};
#define SFB_P256_P_INV62 0x3FFFFFFFFFFFFFFFULL

static const int64_t SFB_P256_NM62[5] = {
    0x33B9CAC2FC632551LL, 0x339BEAB69C5E7A13LL,
    0x3FFFFFFFFFFFFFFBLL, 0x3FFFFFC00000003FLL,
    0x00000000000000FFLL
};
#define SFB_P256_N_INV62 0x332E375511FF43B1ULL

SFB_INLINE void sfb_p256_fp_sub_p_if_ge(uint64_t out[4],
                                        uint64_t u0, uint64_t u1,
                                        uint64_t u2, uint64_t u3,
                                        uint64_t carry)
{
    uint64_t bw = 0ULL;
    uint64_t d0 = sfb_subc(u0, SFB_P256_P0, 0ULL, &bw);
    uint64_t d1 = sfb_subc(u1, SFB_P256_P1, bw, &bw);
    uint64_t d2 = sfb_subc(u2, SFB_P256_P2, bw, &bw);
    uint64_t d3 = sfb_subc(u3, SFB_P256_P3, bw, &bw);
    if (carry != 0ULL || bw == 0ULL) {
        out[0] = d0; out[1] = d1; out[2] = d2; out[3] = d3;
    } else {
        out[0] = u0; out[1] = u1; out[2] = u2; out[3] = u3;
    }
}

SFB_INLINE void sfb_p256_fp_mul_in(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    uint64_t r0 = 0ULL, r1 = 0ULL, r2 = 0ULL, r3 = 0ULL, r4 = 0ULL;

#define SFB_P256_MUL_STEP(bi_expr) do {                                        \
        uint64_t _bi = (bi_expr);                                              \
        sfb_u128_t _p0 = (sfb_u128_t)a0 * _bi;                                 \
        sfb_u128_t _p1 = (sfb_u128_t)a1 * _bi;                                 \
        sfb_u128_t _p2 = (sfb_u128_t)a2 * _bi;                                 \
        sfb_u128_t _p3 = (sfb_u128_t)a3 * _bi;                                 \
        uint64_t _c = 0ULL, _c2 = 0ULL;                                        \
        uint64_t _t0 = sfb_addc(r0, (uint64_t)_p0, 0ULL, &_c);                 \
        uint64_t _t1 = sfb_addc(r1, (uint64_t)_p1, _c, &_c);                   \
        uint64_t _t2 = sfb_addc(r2, (uint64_t)_p2, _c, &_c);                   \
        uint64_t _t3 = sfb_addc(r3, (uint64_t)_p3, _c, &_c);                   \
        uint64_t _t4 = r4 + _c;                                                \
        _t1 = sfb_addc(_t1, (uint64_t)(_p0 >> 64), 0ULL, &_c2);                \
        _t2 = sfb_addc(_t2, (uint64_t)(_p1 >> 64), _c2, &_c2);                 \
        _t3 = sfb_addc(_t3, (uint64_t)(_p2 >> 64), _c2, &_c2);                 \
        _t4 = sfb_addc(_t4, (uint64_t)(_p3 >> 64), _c2, &_c2);                 \
        uint64_t _t5 = _c2;                                                    \
        uint64_t _m = _t0, _lo32 = _m << 32, _hi32 = _m >> 32;                 \
        uint64_t _bw = 0ULL, _cr = 0ULL;                                       \
        uint64_t _p3_lo = sfb_subc(_m, _lo32, 0ULL, &_bw);                     \
        uint64_t _p3_hi = sfb_subc(_m, _hi32, _bw, &_bw);                      \
        r0 = sfb_addc(_t1, _lo32, 0ULL, &_cr);                                 \
        r1 = sfb_addc(_t2, _hi32, _cr, &_cr);                                  \
        r2 = sfb_addc(_t3, _p3_lo, _cr, &_cr);                                 \
        r3 = sfb_addc(_t4, _p3_hi, _cr, &_cr);                                 \
        r4 = _t5 + _cr;                                                        \
    } while (0)

    SFB_P256_MUL_STEP(b[0]);
    SFB_P256_MUL_STEP(b[1]);
    SFB_P256_MUL_STEP(b[2]);
    SFB_P256_MUL_STEP(b[3]);
#undef SFB_P256_MUL_STEP

    sfb_p256_fp_sub_p_if_ge(out, r0, r1, r2, r3, r4);
}

SFB_INLINE void sfb_p256_fp_sqr_in(uint64_t out[4], const uint64_t a[4])
{
    uint64_t a0 = a[0], a1 = a[1], a2 = a[2], a3 = a[3];
    sfb_u128_t p01 = (sfb_u128_t)a0 * a1;
    sfb_u128_t p02 = (sfb_u128_t)a0 * a2;
    sfb_u128_t p03 = (sfb_u128_t)a0 * a3;
    sfb_u128_t p12 = (sfb_u128_t)a1 * a2;
    sfb_u128_t p13 = (sfb_u128_t)a1 * a3;
    sfb_u128_t p23 = (sfb_u128_t)a2 * a3;

    uint64_t c = 0ULL;
    uint64_t s1 = (uint64_t)p01;
    uint64_t s2 = sfb_addc((uint64_t)(p01 >> 64), (uint64_t)p02, 0ULL, &c);
    uint64_t s3 = sfb_addc((uint64_t)(p02 >> 64), (uint64_t)p03, c, &c);
    uint64_t s4 = (uint64_t)(p03 >> 64) + c;

    s3 = sfb_addc(s3, (uint64_t)p12, 0ULL, &c);
    s4 = sfb_addc(s4, (uint64_t)p13, c, &c);
    uint64_t s5 = c;
    s4 = sfb_addc(s4, (uint64_t)(p12 >> 64), 0ULL, &c);
    s5 = sfb_addc(s5, (uint64_t)(p13 >> 64), c, &c);

    s5 = sfb_addc(s5, (uint64_t)p23, 0ULL, &c);
    uint64_t s6 = (uint64_t)(p23 >> 64) + c;

    uint64_t s7 = s6 >> 63;
    s6 = (s6 << 1) | (s5 >> 63);
    s5 = (s5 << 1) | (s4 >> 63);
    s4 = (s4 << 1) | (s3 >> 63);
    s3 = (s3 << 1) | (s2 >> 63);
    s2 = (s2 << 1) | (s1 >> 63);
    s1 = s1 << 1;

    sfb_u128_t d0 = (sfb_u128_t)a0 * a0;
    sfb_u128_t d1 = (sfb_u128_t)a1 * a1;
    sfb_u128_t d2 = (sfb_u128_t)a2 * a2;
    sfb_u128_t d3 = (sfb_u128_t)a3 * a3;

    uint64_t r0 = (uint64_t)d0;
    uint64_t r1 = sfb_addc(s1, (uint64_t)(d0 >> 64), 0ULL, &c);
    uint64_t r2 = sfb_addc(s2, (uint64_t)d1, c, &c);
    uint64_t r3 = sfb_addc(s3, (uint64_t)(d1 >> 64), c, &c);
    uint64_t t4 = sfb_addc(s4, (uint64_t)d2, c, &c);
    uint64_t t5 = sfb_addc(s5, (uint64_t)(d2 >> 64), c, &c);
    uint64_t t6 = sfb_addc(s6, (uint64_t)d3, c, &c);
    uint64_t t7 = sfb_addc(s7, (uint64_t)(d3 >> 64), c, &c);

#define SFB_P256_SQR_RED() do {                                                \
        uint64_t _m = r0, _lo32 = _m << 32, _hi32 = _m >> 32;                  \
        uint64_t _bw = 0ULL, _cr = 0ULL;                                       \
        uint64_t _p3_lo = sfb_subc(_m, _lo32, 0ULL, &_bw);                     \
        uint64_t _p3_hi = sfb_subc(_m, _hi32, _bw, &_bw);                      \
        uint64_t _n0 = sfb_addc(r1, _lo32, 0ULL, &_cr);                        \
        uint64_t _n1 = sfb_addc(r2, _hi32, _cr, &_cr);                         \
        uint64_t _n2 = sfb_addc(r3, _p3_lo, _cr, &_cr);                        \
        uint64_t _n3 = _p3_hi + _cr;                                           \
        r0 = _n0; r1 = _n1; r2 = _n2; r3 = _n3;                                \
    } while (0)

    SFB_P256_SQR_RED();
    SFB_P256_SQR_RED();
    SFB_P256_SQR_RED();
    SFB_P256_SQR_RED();
#undef SFB_P256_SQR_RED

    uint64_t u0 = sfb_addc(r0, t4, 0ULL, &c);
    uint64_t u1 = sfb_addc(r1, t5, c, &c);
    uint64_t u2 = sfb_addc(r2, t6, c, &c);
    uint64_t u3 = sfb_addc(r3, t7, c, &c);
    sfb_p256_fp_sub_p_if_ge(out, u0, u1, u2, u3, c);
}

SFB_INLINE void sfb_p256_fp_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    sfb_p256_fp_mul_in(out, a, b);
}

SFB_INLINE void sfb_p256_fp_sqr(uint64_t out[4], const uint64_t a[4])
{
    sfb_p256_fp_sqr_in(out, a);
}

SFB_INLINE void sfb_p256_fp_to_mont(uint64_t out[4], const uint64_t a[4])
{
    sfb_p256_fp_mul(out, a, SFB_P256_FP_R2);
}

SFB_INLINE void sfb_p256_fp_from_mont(uint64_t out[4], const uint64_t a[4])
{
    uint64_t r0 = a[0], r1 = a[1], r2 = a[2], r3 = a[3];
    for (int k = 0; k < 4; ++k) {
        uint64_t m = r0, lo32 = m << 32, hi32 = m >> 32;
        uint64_t bw = 0ULL, cr = 0ULL;
        uint64_t p3_lo = sfb_subc(m, lo32, 0ULL, &bw);
        uint64_t p3_hi = sfb_subc(m, hi32, bw, &bw);
        uint64_t n0 = sfb_addc(r1, lo32, 0ULL, &cr);
        uint64_t n1 = sfb_addc(r2, hi32, cr, &cr);
        uint64_t n2 = sfb_addc(r3, p3_lo, cr, &cr);
        uint64_t n3 = p3_hi + cr;
        r0 = n0; r1 = n1; r2 = n2; r3 = n3;
    }
    sfb_p256_fp_sub_p_if_ge(out, r0, r1, r2, r3, 0ULL);
}

SFB_INLINE void sfb_p256_fp_add(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t c = 0ULL;
    uint64_t u0 = sfb_addc(a[0], b[0], 0ULL, &c);
    uint64_t u1 = sfb_addc(a[1], b[1], c, &c);
    uint64_t u2 = sfb_addc(a[2], b[2], c, &c);
    uint64_t u3 = sfb_addc(a[3], b[3], c, &c);
    sfb_p256_fp_sub_p_if_ge(out, u0, u1, u2, u3, c);
}

SFB_INLINE void sfb_p256_fp_sub(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t bw = 0ULL;
    uint64_t u0 = sfb_subc(a[0], b[0], 0ULL, &bw);
    uint64_t u1 = sfb_subc(a[1], b[1], bw, &bw);
    uint64_t u2 = sfb_subc(a[2], b[2], bw, &bw);
    uint64_t u3 = sfb_subc(a[3], b[3], bw, &bw);
    if (bw != 0ULL) {
        uint64_t c = 0ULL;
        u0 = sfb_addc(u0, SFB_P256_P0, 0ULL, &c);
        u1 = sfb_addc(u1, SFB_P256_P1, c, &c);
        u2 = sfb_addc(u2, SFB_P256_P2, c, &c);
        u3 = sfb_addc(u3, SFB_P256_P3, c, &c);
    }
    out[0] = u0; out[1] = u1; out[2] = u2; out[3] = u3;
}

SFB_INLINE void sfb_p256_fp_neg(uint64_t out[4], const uint64_t a[4])
{
    if (sfb_u256_is_zero(a)) {
        out[0] = 0ULL; out[1] = 0ULL; out[2] = 0ULL; out[3] = 0ULL;
        return;
    }
    uint64_t bw = 0ULL;
    out[0] = sfb_subc(SFB_P256_P0, a[0], 0ULL, &bw);
    out[1] = sfb_subc(SFB_P256_P1, a[1], bw, &bw);
    out[2] = sfb_subc(SFB_P256_P2, a[2], bw, &bw);
    out[3] = sfb_subc(SFB_P256_P3, a[3], bw, &bw);
}

SFB_INLINE void sfb_p256_fp_half(uint64_t out[4], const uint64_t a[4])
{
    uint64_t c = 0ULL;
    uint64_t u0 = a[0], u1 = a[1], u2 = a[2], u3 = a[3];
    if ((u0 & 1ULL) != 0ULL) {
        u0 = sfb_addc(u0, SFB_P256_P0, 0ULL, &c);
        u1 = sfb_addc(u1, SFB_P256_P1, c, &c);
        u2 = sfb_addc(u2, SFB_P256_P2, c, &c);
        u3 = sfb_addc(u3, SFB_P256_P3, c, &c);
    }
    out[0] = (u0 >> 1) | (u1 << 63);
    out[1] = (u1 >> 1) | (u2 << 63);
    out[2] = (u2 >> 1) | (u3 << 63);
    out[3] = (u3 >> 1) | (c << 63);
}

static int sfb_p256_is_on_curve_mont(const uint64_t xm[4], const uint64_t ym[4])
{
    static const uint64_t bm[4] = {
        SFJ_P256_B_MONT_0, SFJ_P256_B_MONT_1, SFJ_P256_B_MONT_2, SFJ_P256_B_MONT_3
    };
    uint64_t lhs[4], x2[4], x3[4], x3m[4], rhs[4];
    sfb_p256_fp_sqr(lhs, ym);
    sfb_p256_fp_sqr(x2, xm);
    sfb_p256_fp_mul(x3, x2, xm);
    sfb_p256_fp_add(x3m, xm, xm);
    sfb_p256_fp_add(x3m, x3m, xm);
    sfb_p256_fp_sub(rhs, x3, x3m);
    sfb_p256_fp_add(rhs, rhs, bm);
    return sfb_u256_eq(lhs, rhs);
}

/* P-256 scalar field Fn (Montgomery CIOS with general n0'_n). */
static void sfb_p256_fn_mont_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t r0 = 0ULL, r1 = 0ULL, r2 = 0ULL, r3 = 0ULL, r4 = 0ULL;
    for (int i = 0; i < 4; ++i) {
        uint64_t bi = b[i];
        sfb_u128_t acc = (sfb_u128_t)r0 + (sfb_u128_t)a[0] * bi;
        uint64_t t0 = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)r1 + (sfb_u128_t)a[1] * bi;
        uint64_t t1 = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)r2 + (sfb_u128_t)a[2] * bi;
        uint64_t t2 = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)r3 + (sfb_u128_t)a[3] * bi;
        uint64_t t3 = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)r4;
        uint64_t t4 = (uint64_t)acc;
        uint64_t t5 = (uint64_t)(acc >> 64);

        uint64_t m = t0 * SFB_P256_FN_N0_PRIME;
        acc = (sfb_u128_t)t0 + (sfb_u128_t)m * SFB_P256_N[0];
        acc >>= 64;
        acc += (sfb_u128_t)t1 + (sfb_u128_t)m * SFB_P256_N[1];
        r0 = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)t2 + (sfb_u128_t)m * SFB_P256_N[2];
        r1 = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)t3 + (sfb_u128_t)m * SFB_P256_N[3];
        r2 = (uint64_t)acc; acc >>= 64;
        acc += (sfb_u128_t)t4;
        r3 = (uint64_t)acc;
        r4 = t5 + (uint64_t)(acc >> 64);
    }

    uint64_t u[4] = { r0, r1, r2, r3 };
    if (r4 != 0ULL || !sfb_u256_lt(u, SFB_P256_N)) {
        uint64_t bw = 0ULL;
        u[0] = sfb_subc(u[0], SFB_P256_N[0], 0ULL, &bw);
        u[1] = sfb_subc(u[1], SFB_P256_N[1], bw, &bw);
        u[2] = sfb_subc(u[2], SFB_P256_N[2], bw, &bw);
        u[3] = sfb_subc(u[3], SFB_P256_N[3], bw, &bw);
    }
    sfb_u256_copy(out, u);
}

static void sfb_p256_fn_mul(uint64_t out[4], const uint64_t a[4], const uint64_t b[4])
{
    uint64_t am[4];
    sfb_p256_fn_mont_mul(am, a, SFB_P256_FN_R2);
    sfb_p256_fn_mont_mul(out, am, b);
}

static void sfb_p256_fn_canon(uint64_t r[4])
{
    if (!sfb_u256_lt(r, SFB_P256_N)) {
        uint64_t bw = 0ULL;
        r[0] = sfb_subc(r[0], SFB_P256_N[0], 0ULL, &bw);
        r[1] = sfb_subc(r[1], SFB_P256_N[1], bw, &bw);
        r[2] = sfb_subc(r[2], SFB_P256_N[2], bw, &bw);
        r[3] = sfb_subc(r[3], SFB_P256_N[3], bw, &bw);
    }
}

typedef struct {
    uint64_t x[4];
    uint64_t y[4];
    uint64_t z[4];
} sfb_p256_jac_t;

SFB_NOINLINE void sfb_p256_jac_dbl(sfb_p256_jac_t *p)
{
    if (sfb_u256_is_zero(p->z) || sfb_u256_is_zero(p->y)) {
        memset(p, 0, sizeof(*p));
        return;
    }
    uint64_t delta[4], gamma[4], beta[4], alpha[4], t1[4], t2[4], x3[4], y3[4], z3[4];
    /* dbl-2001-b (a = -3) */
    sfb_p256_fp_sqr(delta, p->z);
    sfb_p256_fp_sqr(gamma, p->y);
    sfb_p256_fp_mul(beta, p->x, gamma);
    sfb_p256_fp_sub(t1, p->x, delta);
    sfb_p256_fp_add(t2, p->x, delta);
    sfb_p256_fp_mul(alpha, t1, t2);
    sfb_p256_fp_add(t1, alpha, alpha);
    sfb_p256_fp_add(alpha, alpha, t1);

    sfb_p256_fp_add(t1, beta, beta);
    sfb_p256_fp_add(t1, t1, t1);       /* 4*beta */
    sfb_p256_fp_add(t2, t1, t1);       /* 8*beta */
    sfb_p256_fp_sqr(x3, alpha);
    sfb_p256_fp_sub(x3, x3, t2);

    sfb_p256_fp_add(z3, p->y, p->z);
    sfb_p256_fp_sqr(z3, z3);
    sfb_p256_fp_sub(z3, z3, gamma);
    sfb_p256_fp_sub(z3, z3, delta);

    sfb_p256_fp_sub(t2, t1, x3);
    sfb_p256_fp_mul(y3, alpha, t2);
    sfb_p256_fp_sqr(t1, gamma);
    sfb_p256_fp_add(t1, t1, t1);
    sfb_p256_fp_add(t1, t1, t1);
    sfb_p256_fp_add(t1, t1, t1);       /* 8*gamma^2 */
    sfb_p256_fp_sub(y3, y3, t1);

    sfb_u256_copy(p->x, x3);
    sfb_u256_copy(p->y, y3);
    sfb_u256_copy(p->z, z3);
}

SFB_NOINLINE void sfb_p256_jac_madd(sfb_p256_jac_t *p, const uint64_t qx[4], const uint64_t qy[4])
{
    static const uint64_t r_mont[4] = {
        SFJ_P256_R_MONT_0, SFJ_P256_R_MONT_1, SFJ_P256_R_MONT_2, SFJ_P256_R_MONT_3
    };
    if (sfb_u256_is_zero(p->z)) {
        sfb_u256_copy(p->x, qx);
        sfb_u256_copy(p->y, qy);
        sfb_u256_copy(p->z, r_mont);
        return;
    }
    uint64_t z1z1[4], u2[4], s2[4], h[4], hh[4], i[4], j[4], r[4], v[4], t1[4], t2[4];
    sfb_p256_fp_sqr(z1z1, p->z);
    sfb_p256_fp_mul(u2, qx, z1z1);
    sfb_p256_fp_mul(t1, p->z, z1z1);
    sfb_p256_fp_mul(s2, qy, t1);
    sfb_p256_fp_sub(h, u2, p->x);
    sfb_p256_fp_sub(r, s2, p->y);
    if (sfb_u256_is_zero(h)) {
        if (sfb_u256_is_zero(r)) {
            sfb_p256_jac_dbl(p);
        } else {
            memset(p, 0, sizeof(*p));
        }
        return;
    }
    sfb_p256_fp_sqr(hh, h);
    sfb_p256_fp_add(i, hh, hh);
    sfb_p256_fp_add(i, i, i);
    sfb_p256_fp_mul(j, h, i);
    sfb_p256_fp_add(r, r, r);
    sfb_p256_fp_mul(v, p->x, i);

    sfb_p256_fp_sqr(t1, r);
    sfb_p256_fp_sub(t1, t1, j);
    sfb_p256_fp_add(t2, v, v);
    sfb_p256_fp_sub(p->x, t1, t2);

    sfb_p256_fp_sub(t1, v, p->x);
    sfb_p256_fp_mul(t2, r, t1);
    sfb_p256_fp_mul(t1, p->y, j);
    sfb_p256_fp_add(t1, t1, t1);
    sfb_p256_fp_sub(p->y, t2, t1);

    sfb_p256_fp_add(t1, p->z, h);
    sfb_p256_fp_sqr(t2, t1);
    sfb_p256_fp_sub(t2, t2, z1z1);
    sfb_p256_fp_sub(p->z, t2, hh);
}

static int sfb_p256_wnaf(int16_t out[257], const uint64_t u[4], int w)
{
    uint64_t t[5] = { u[0], u[1], u[2], u[3], 0ULL };
    const uint64_t mask = (1ULL << w) - 1ULL;
    const int64_t half = 1LL << (w - 1);
    const int64_t modw = 1LL << w;
    int top = 0;
    for (int z = 0; z < 257; ++z) {
        out[z] = 0;
    }

    int i = 0;
    for (int step = 0; step < 257 && i < 257 && (t[0] | t[1] | t[2] | t[3] | t[4]) != 0ULL; ++step) {
        if ((t[0] & 1ULL) != 0ULL) {
            int64_t d = (int64_t)(t[0] & mask);
            if (d >= half) {
                d -= modw;
                uint64_t add = (uint64_t)(-d);
                uint64_t c = 0ULL;
                t[0] = sfb_addc(t[0], add, 0ULL, &c);
                t[1] = sfb_addc(t[1], 0ULL, c, &c);
                t[2] = sfb_addc(t[2], 0ULL, c, &c);
                t[3] = sfb_addc(t[3], 0ULL, c, &c);
                t[4] += c;
            } else {
                t[0] -= (uint64_t)d;
            }
            out[i] = (int16_t)d;
            top = i + 1;
            int rw = w;
            int lw = 64 - rw;
            t[0] = (t[0] >> rw) | (t[1] << lw);
            t[1] = (t[1] >> rw) | (t[2] << lw);
            t[2] = (t[2] >> rw) | (t[3] << lw);
            t[3] = (t[3] >> rw) | (t[4] << lw);
            t[4] >>= rw;
            i += w;
        } else {
            int tz = (t[0] == 0ULL) ? 63 : __builtin_ctzll(t[0]);
            if (tz > 63) tz = 63;
            int lt = 64 - tz;
            t[0] = (t[0] >> tz) | (t[1] << lt);
            t[1] = (t[1] >> tz) | (t[2] << lt);
            t[2] = (t[2] >> tz) | (t[3] << lt);
            t[3] = (t[3] >> tz) | (t[4] << lt);
            t[4] >>= tz;
            i += tz;
        }
    }
#if defined(__CPROVER__) || defined(__CPROVER)
    __CPROVER_assert((t[0] | t[1] | t[2] | t[3] | t[4]) == 0ULL,
                     "sfb_p256_wnaf consumed all scalar bits");
#endif
    if ((t[0] | t[1] | t[2] | t[3] | t[4]) != 0ULL) {
        return -1;
    }
    return top;
}

typedef struct {
    uint8_t raw_pk[65];
    uint8_t raw_len;
    uint64_t qxm[4];
    uint64_t qym[4];
    uint64_t tbl_x[SFB_QTBL_U64_LEN];
    uint64_t tbl_y[SFB_QTBL_U64_LEN];
    uint64_t zr[SFB_QTBL_U64_LEN];
    uint64_t z_acc[4];
    int tbl_ready;
} sfb_p256_qcache_entry_t;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(((sfb_p256_qcache_entry_t *)0)->tbl_x) ==
               SFB_QTBL_SLOTS * SFB_QTBL_LIMBS_PER_SLOT * sizeof(uint64_t),
               "p256 tbl_x size must match SFB_QTBL_SLOTS * 4 limbs");
_Static_assert(sizeof(((sfb_p256_qcache_entry_t *)0)->tbl_y) ==
               SFB_QTBL_SLOTS * SFB_QTBL_LIMBS_PER_SLOT * sizeof(uint64_t),
               "p256 tbl_y size must match SFB_QTBL_SLOTS * 4 limbs");
_Static_assert(sizeof(((sfb_p256_qcache_entry_t *)0)->zr) ==
               SFB_QTBL_SLOTS * SFB_QTBL_LIMBS_PER_SLOT * sizeof(uint64_t),
               "p256 zr size must match SFB_QTBL_SLOTS * 4 limbs");
#endif

static void sfb_p256_qtable_invalidate(sfb_p256_qcache_entry_t *e)
{
    if (e == NULL) return;
    e->tbl_ready = 0;
    for (size_t i = 0U; i < SFB_QTBL_U64_LEN; ++i) {
        e->tbl_x[i] = 0ULL;
        e->tbl_y[i] = 0ULL;
        e->zr[i] = 0ULL;
    }
    for (size_t k = 0U; k < 4U; ++k) {
        e->z_acc[k] = 0ULL;
    }
}

/* Step 1 of P-256 Co-Z Q-table: build projective multiples & accumulate z_acc
 * so ALL unique keys in the chunk share ONE single Montgomery batch Fp inversion! */
static int sfb_p256_qtable_stage1(sfb_p256_qcache_entry_t *e)
{
    static const uint64_t r_mont[4] = {
        SFJ_P256_R_MONT_0, SFJ_P256_R_MONT_1, SFJ_P256_R_MONT_2, SFJ_P256_R_MONT_3
    };
    if (e == NULL) return 0;
    sfb_p256_qtable_invalidate(e);

    if (!sfb_qtable_write_u256_checked(e->tbl_x, SFB_QTBL_SLOTS, 0U, e->qxm) ||
        !sfb_qtable_write_u256_checked(e->tbl_y, SFB_QTBL_SLOTS, 0U, e->qym)) {
        sfb_p256_qtable_invalidate(e);
        return 0;
    }

    uint64_t gamma[4], beta[4], x2[4], alpha[4], zd[4], b4[4], b8[4], xd[4], yd[4], t1[4], g2[4];
    sfb_p256_fp_sqr(gamma, e->qym);
    sfb_p256_fp_mul(beta, e->qxm, gamma);
    sfb_p256_fp_sqr(x2, e->qxm);
    sfb_p256_fp_sub(alpha, x2, r_mont);
    sfb_p256_fp_add(t1, alpha, alpha);
    sfb_p256_fp_add(alpha, t1, alpha);
    sfb_p256_fp_add(zd, e->qym, e->qym);
    if (sfb_u256_is_zero(zd)) {
        sfb_p256_qtable_invalidate(e);
        return 0;
    }

    sfb_p256_fp_add(b4, beta, beta);
    sfb_p256_fp_add(b4, b4, b4);
    sfb_p256_fp_add(b8, b4, b4);
    sfb_p256_fp_sqr(t1, alpha);
    sfb_p256_fp_sub(xd, t1, b8);
    sfb_p256_fp_sqr(g2, gamma);
    sfb_p256_fp_add(g2, g2, g2);
    sfb_p256_fp_add(g2, g2, g2);
    sfb_p256_fp_add(g2, g2, g2);
    sfb_p256_fp_sub(t1, b4, xd);
    sfb_p256_fp_mul(yd, alpha, t1);
    sfb_p256_fp_sub(yd, yd, g2);

    uint64_t zd2[4], zd3[4], xp[4], yp[4];
    sfb_p256_fp_sqr(zd2, zd);
    sfb_p256_fp_mul(zd3, zd2, zd);
    sfb_p256_fp_mul(xp, e->qxm, zd2);
    sfb_p256_fp_mul(yp, e->qym, zd3);
    sfb_u256_copy(e->z_acc, zd);

    for (size_t i = 1U; i < SFB_QTBL_SLOTS; ++i) {
        uint64_t h[4], r[4], hh[4], ud[4], up[4], hhh[4], sd[4], xn[4], yn[4], t2[4];
        sfb_p256_fp_sub(h, xp, xd);
        if (sfb_u256_is_zero(h)) {
            sfb_p256_qtable_invalidate(e);
            return 0;
        }
        if (!sfb_qtable_write_u256_checked(e->zr, SFB_QTBL_SLOTS, i, h)) {
            sfb_p256_qtable_invalidate(e);
            return 0;
        }
        sfb_p256_fp_sub(r, yp, yd);
        sfb_p256_fp_sqr(hh, h);
        sfb_p256_fp_mul(ud, xd, hh);
        sfb_p256_fp_mul(up, xp, hh);
        sfb_p256_fp_sub(hhh, up, ud);
        sfb_p256_fp_mul(sd, yd, hhh);
        sfb_p256_fp_sqr(t1, r);
        sfb_p256_fp_add(t2, ud, up);
        sfb_p256_fp_sub(xn, t1, t2);
        sfb_p256_fp_sub(t1, ud, xn);
        sfb_p256_fp_mul(t2, r, t1);
        sfb_p256_fp_sub(yn, t2, sd);

        if (!sfb_qtable_write_u256_checked(e->tbl_x, SFB_QTBL_SLOTS, i, xn) ||
            !sfb_qtable_write_u256_checked(e->tbl_y, SFB_QTBL_SLOTS, i, yn)) {
            sfb_p256_qtable_invalidate(e);
            return 0;
        }
        sfb_u256_copy(xd, ud); sfb_u256_copy(yd, sd);
        sfb_u256_copy(xp, xn); sfb_u256_copy(yp, yn);
        sfb_p256_fp_mul(e->z_acc, e->z_acc, h);
    }
    if (sfb_u256_is_zero(e->z_acc)) {
        sfb_p256_qtable_invalidate(e);
        return 0;
    }
    return 1;
}

static int sfb_p256_qtable_stage2(sfb_p256_qcache_entry_t *e, const uint64_t z_inv_mont[4])
{
    if (e == NULL || z_inv_mont == NULL || sfb_u256_is_zero(z_inv_mont)) {
        sfb_p256_qtable_invalidate(e);
        return 0;
    }
    e->tbl_ready = 0;

    uint64_t z_inv[4];
    sfb_u256_copy(z_inv, z_inv_mont);
    for (int i = 7; i >= 1; --i) {
        uint64_t inv2[4], inv3[4], rx_i[4], ry_i[4];
        sfb_p256_fp_sqr(inv2, z_inv);
        sfb_p256_fp_mul(inv3, inv2, z_inv);
        sfb_p256_fp_mul(rx_i, e->tbl_x + ((size_t)i * 4U), inv2);
        sfb_p256_fp_mul(ry_i, e->tbl_y + ((size_t)i * 4U), inv3);
        if (!sfb_qtable_write_u256_checked(e->tbl_x, SFB_QTBL_SLOTS, (size_t)i, rx_i) ||
            !sfb_qtable_write_u256_checked(e->tbl_y, SFB_QTBL_SLOTS, (size_t)i, ry_i)) {
            sfb_p256_qtable_invalidate(e);
            return 0;
        }
        if (i > 1) {
            sfb_p256_fp_mul(z_inv, z_inv, e->zr + ((size_t)i * 4U));
        }
    }
    e->tbl_ready = 1;
    return 1;
}

static int sfb_p256_decompress_xy(uint64_t out_x[4], uint64_t out_y[4], const uint8_t comp33[33])
{
    uint8_t out_xy_be[64];
    int32_t rc = sfj_decompress_v1(SFJ_P256_ECDSA, out_xy_be, comp33);
    if (rc == SFJ_OK) {
        sfb_be32_to_le4(out_xy_be, out_x);
        sfb_be32_to_le4(out_xy_be + 32U, out_y);
        return 1;
    }
    if (rc == SFJ_INVALID) {
        return 0;
    }
    /* Portable C11 P-256 decompress fallback (e.g. non-ADX x86-64). */
    uint8_t tag = comp33[0];
    if (tag != 0x02U && tag != 0x03U) return 0;
    uint64_t x[4], xm[4], x2[4], x3[4], x3m[4], rhs[4];
    static const uint64_t bm[4] = {
        SFJ_P256_B_MONT_0, SFJ_P256_B_MONT_1, SFJ_P256_B_MONT_2, SFJ_P256_B_MONT_3
    };
    sfb_be32_to_le4(comp33 + 1U, x);
    if (!sfb_u256_lt(x, SFB_P256_P)) return 0;
    sfb_p256_fp_to_mont(xm, x);
    sfb_p256_fp_sqr(x2, xm);
    sfb_p256_fp_mul(x3, x2, xm);
    sfb_p256_fp_add(x3m, xm, xm);
    sfb_p256_fp_add(x3m, x3m, xm);
    sfb_p256_fp_sub(rhs, x3, x3m);
    sfb_p256_fp_add(rhs, rhs, bm);

    uint64_t t2[4], t4[4], t8[4], t16[4], t32[4], ym[4], chk[4], y[4];
    sfb_p256_fp_sqr(t2, rhs); sfb_p256_fp_mul(t2, t2, rhs);
    sfb_u256_copy(t4, t2); for (int i = 0; i < 2; ++i) sfb_p256_fp_sqr(t4, t4); sfb_p256_fp_mul(t4, t4, t2);
    sfb_u256_copy(t8, t4); for (int i = 0; i < 4; ++i) sfb_p256_fp_sqr(t8, t8); sfb_p256_fp_mul(t8, t8, t4);
    sfb_u256_copy(t16, t8); for (int i = 0; i < 8; ++i) sfb_p256_fp_sqr(t16, t16); sfb_p256_fp_mul(t16, t16, t8);
    sfb_u256_copy(t32, t16); for (int i = 0; i < 16; ++i) sfb_p256_fp_sqr(t32, t32); sfb_p256_fp_mul(t32, t32, t16);
    sfb_u256_copy(ym, t32); for (int i = 0; i < 32; ++i) sfb_p256_fp_sqr(ym, ym); sfb_p256_fp_mul(ym, ym, rhs);
    for (int i = 0; i < 96; ++i) sfb_p256_fp_sqr(ym, ym); sfb_p256_fp_mul(ym, ym, rhs);
    for (int i = 0; i < 94; ++i) sfb_p256_fp_sqr(ym, ym);

    sfb_p256_fp_sqr(chk, ym);
    if (!sfb_u256_eq(chk, rhs)) return 0;
    sfb_p256_fp_from_mont(y, ym);
    if ((y[0] & 1ULL) != (uint64_t)(tag & 1U)) {
        sfb_p256_fp_neg(y, y);
    }
    sfb_u256_copy(out_x, x);
    sfb_u256_copy(out_y, y);
    return 1;
}

static int sfb_p256_lookup_or_parse_pk(const uint8_t *pk,
                                       size_t pk_len,
                                       sfb_p256_qcache_entry_t *cache,
                                       size_t *cache_cnt)
{
    if (pk_len != 33U && pk_len != 65U) return -1;
    if (pk_len == 33U && pk[0] != 0x02U && pk[0] != 0x03U) return -1;
    if (pk_len == 65U && pk[0] != 0x04U) return -1;

    size_t n = *cache_cnt;
    for (size_t i = 0U; i < n; ++i) {
        if ((size_t)cache[i].raw_len == pk_len &&
            memcmp(cache[i].raw_pk, pk, pk_len) == 0) {
            return (int)i;
        }
    }

    uint64_t qx[4], qy[4], qxm[4], qym[4];
    if (pk_len == 33U) {
        if (!sfb_p256_decompress_xy(qx, qy, pk)) return -1;
        sfb_p256_fp_to_mont(qxm, qx);
        sfb_p256_fp_to_mont(qym, qy);
    } else {
        sfb_be32_to_le4(pk + 1U, qx);
        sfb_be32_to_le4(pk + 33U, qy);
        if (!sfb_u256_lt(qx, SFB_P256_P) || !sfb_u256_lt(qy, SFB_P256_P)) return -1;
        sfb_p256_fp_to_mont(qxm, qx);
        sfb_p256_fp_to_mont(qym, qy);
        if (!sfb_p256_is_on_curve_mont(qxm, qym)) return -1;
    }

    if (n >= SFB_MAX_CHUNK) {
        return -1;
    }
    size_t idx = n;
    memcpy(cache[idx].raw_pk, pk, pk_len);
    cache[idx].raw_len = (uint8_t)pk_len;
    sfb_u256_copy(cache[idx].qxm, qxm);
    sfb_u256_copy(cache[idx].qym, qym);
    cache[idx].tbl_ready = 0;
    *cache_cnt = n + 1U;
    return (int)idx;
}

static int sfb_p256_verify_u1u2_cached(const uint64_t u1[4],
                                       const uint64_t u2[4],
                                       const uint64_t r[4],
                                       const sfb_p256_qcache_entry_t *qc)
{
    int16_t naf1[257], naf2[257];
    int top1 = sfb_p256_wnaf(naf1, u1, (int)SFJ_P256_PUB_WNAF_WIDTH);
    int top2 = sfb_p256_wnaf(naf2, u2, 5);
    if (top1 < 0 || top2 < 0) {
        return -1;
    }
    int top = (top1 > top2) ? top1 : top2;

    sfb_p256_jac_t acc;
    memset(&acc, 0, sizeof(acc));

    for (int i = top - 1; i >= 0; --i) {
        if (!sfb_u256_is_zero(acc.z)) {
            sfb_p256_jac_dbl(&acc);
        }
        int16_t d1 = naf1[i];
        if (d1 != 0) {
            int neg = (d1 < 0);
            uint32_t idx = (uint32_t)((neg ? -d1 : d1) - 1) >> 1;
            const uint64_t *pt = sfj_p256_precomp_pub_table + ((size_t)idx << 3);
            if (neg) {
                uint64_t ny[4];
                sfb_p256_fp_neg(ny, pt + 4U);
                sfb_p256_jac_madd(&acc, pt, ny);
            } else {
                sfb_p256_jac_madd(&acc, pt, pt + 4U);
            }
        }
        int16_t d2 = naf2[i];
        if (d2 != 0) {
            int neg = (d2 < 0);
            uint32_t idx = (uint32_t)((neg ? -d2 : d2) - 1) >> 1;
            if (neg) {
                uint64_t ny[4];
                sfb_p256_fp_neg(ny, qc->tbl_y + ((size_t)idx * 4U));
                sfb_p256_jac_madd(&acc, qc->tbl_x + ((size_t)idx * 4U), ny);
            } else {
                sfb_p256_jac_madd(&acc, qc->tbl_x + ((size_t)idx * 4U), qc->tbl_y + ((size_t)idx * 4U));
            }
        }
    }

    if (sfb_u256_is_zero(acc.z)) return 0;

    uint64_t z2[4], r_mont[4], rz2[4];
    sfb_p256_fp_sqr(z2, acc.z);
    sfb_p256_fp_to_mont(r_mont, r);
    sfb_p256_fp_mul(rz2, r_mont, z2);
    if (sfb_u256_eq(acc.x, rz2)) return 1;

    if (sfb_u256_lt(r, SFB_P256_P_MINUS_N)) {
        uint64_t c = 0ULL, rn[4], rn_mont[4], rnz2[4];
        rn[0] = sfb_addc(r[0], SFB_P256_N[0], 0ULL, &c);
        rn[1] = sfb_addc(r[1], SFB_P256_N[1], c, &c);
        rn[2] = sfb_addc(r[2], SFB_P256_N[2], c, &c);
        rn[3] = sfb_addc(r[3], SFB_P256_N[3], c, &c);
        sfb_p256_fp_to_mont(rn_mont, rn);
        sfb_p256_fp_mul(rnz2, rn_mont, z2);
        if (sfb_u256_eq(acc.x, rnz2)) return 1;
    }
    return 0;
}

/* =========================================================================
 * Exported Public Entrypoint 2: NIST P-256 ECDSA Chunked Batch Verification
 * (Filters zero/out-of-range lanes up front, Montgomery batch s_i^-1 mod n
 *  AND Montgomery batch Fp Z^-1 across all unique Q-tables in the chunk)
 * ========================================================================= */

SFJ_HIDDEN int32_t sfj_pub_verify_ecdsa_p256_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    uint8_t *out_status)
{
    if (!chunk_buf || !out_status || chunk_len < 0 ||
        item_count < 0 || item_count > (int32_t)SFB_MAX_CHUNK) {
        return SFJ_ERROR;
    }
    if (item_count == 0) {
        return (chunk_len == 0) ? SFJ_OK : SFJ_ERROR;
    }

    sfb_p256_qcache_entry_t qcache[SFB_MAX_CHUNK];
    size_t qcache_cnt = 0U;
    sfb_ecdsa_lane_t active[SFB_MAX_CHUNK];
    int active_cnt = 0;

    size_t pos = 0U;
    const size_t total = (size_t)chunk_len;

    /* Phase 1: Parse & filter invalid/malformed/out-of-range/zero lanes up front. */
    for (int i = 0; i < item_count; ++i) {
        if (total - pos < 4U) return SFJ_ERROR;
        uint32_t ilen = sfb_load_le32(chunk_buf + pos);
        pos += 4U;
        if ((size_t)ilen > total - pos) return SFJ_ERROR;
        const uint8_t *item = chunk_buf + pos;
        pos += (size_t)ilen;

        sfb_triple_t tr;
        if (!sfb_parse_triple(item, (size_t)ilen, &tr)) {
            out_status[i] = (uint8_t)SFJ_BATCH_INVALID_ITEM;
            continue;
        }

        int qidx = sfb_p256_lookup_or_parse_pk(tr.pk, tr.pk_len, qcache, &qcache_cnt);
        if (qidx < 0) {
            out_status[i] = (uint8_t)SFJ_BATCH_MALFORMED;
            continue;
        }

        if (tr.msg_len != 32U) {
            out_status[i] = (uint8_t)SFJ_BATCH_MALFORMED;
            continue;
        }

        uint8_t r32[32], s32[32];
        if (!sfb_der_parse_rs(tr.sig, tr.sig_len, r32, s32)) {
            out_status[i] = (uint8_t)SFJ_BATCH_FALLBACK_SERIAL;
            continue;
        }

        uint64_t r[4], s[4], z[4];
        sfb_be32_to_le4(r32, r);
        sfb_be32_to_le4(s32, s);

        /* Filter r==0, s==0 (strict DER zero-int -> exact serial parity) and r>=n / s>=n up front. */
        if (sfb_u256_is_zero(r) || sfb_u256_is_zero(s)) {
            out_status[i] = (uint8_t)SFJ_BATCH_FALLBACK_SERIAL;
            continue;
        }
        if (!sfb_u256_lt(r, SFB_P256_N) || !sfb_u256_lt(s, SFB_P256_N)) {
            out_status[i] = (uint8_t)SFJ_BATCH_INVALID_SIG;
            continue;
        }

        sfb_be32_to_le4(tr.msg, z);
        sfb_p256_fn_canon(z);

        sfb_ecdsa_lane_t *lane = &active[active_cnt++];
        lane->orig_idx = i;
        lane->qcache_idx = qidx;
        sfb_u256_copy(lane->z, z);
        sfb_u256_copy(lane->r, r);
        sfb_u256_copy(lane->s, s);
    }

    if (pos != total) {
        return SFJ_ERROR;
    }
    if (active_cnt == 0) {
        return SFJ_OK;
    }

    /* Phase 2: Montgomery batch inversion s_j^-1 mod n_p256 in Montgomery domain. */
    uint64_t s_mont[SFB_MAX_CHUNK][4];
    uint64_t prefix[SFB_MAX_CHUNK][4];
    uint64_t s_inv[SFB_MAX_CHUNK][4];

    for (int j = 0; j < item_count && j < active_cnt; ++j) {
        sfb_p256_fn_mont_mul(s_mont[j], active[j].s, SFB_P256_FN_R2);
    }
    sfb_u256_copy(prefix[0], s_mont[0]);
    for (int j = 1; j < item_count && j < active_cnt; ++j) {
        sfb_p256_fn_mont_mul(prefix[j], prefix[j - 1], s_mont[j]);
    }
    /* Convert product out of Montgomery, invert once via SafeGCD62, convert back. */
    static const uint64_t one[4] = { 1ULL, 0ULL, 0ULL, 0ULL };
    uint64_t prod_std[4], inv_std[4], inv_acc[4];
    sfb_p256_fn_mont_mul(prod_std, prefix[active_cnt - 1], one);
    if (!sfb_modinv62_var(inv_std, prod_std, SFB_P256_NM62, SFB_P256_N_INV62)) {
        return SFJ_ERROR;
    }
    sfb_p256_fn_mont_mul(inv_acc, inv_std, SFB_P256_FN_R2);

    for (int step = 0; step < item_count && step < active_cnt - 1; ++step) {
        int j = active_cnt - 1 - step;
        uint64_t inv_m[4];
        sfb_p256_fn_mont_mul(inv_m, inv_acc, prefix[j - 1]);
        sfb_p256_fn_mont_mul(s_inv[j], inv_m, one);
        sfb_p256_fn_mont_mul(inv_acc, inv_acc, s_mont[j]);
    }
    sfb_p256_fn_mont_mul(s_inv[0], inv_acc, one);

    /* Phase 3: Build P-256 Q-tables for all unique keys sharing ONE batch Fp Z^-1!
     * Fail closed with explicit SFJ_ERROR on any precomputation table write error (V032-H-012). */
    int q_ok_idx[SFB_MAX_CHUNK];
    size_t q_ok_cnt = 0U;
    uint64_t qz_pref[SFB_MAX_CHUNK][4];
    for (size_t u = 0U; u < (size_t)item_count && u < qcache_cnt; ++u) {
        if (!sfb_p256_qtable_stage1(&qcache[u])) {
            return SFJ_ERROR;
        }
        if (q_ok_cnt == 0U) {
            sfb_u256_copy(qz_pref[0], qcache[u].z_acc);
        } else {
            sfb_p256_fp_mul(qz_pref[q_ok_cnt], qz_pref[q_ok_cnt - 1U], qcache[u].z_acc);
        }
        q_ok_idx[q_ok_cnt++] = (int)u;
    }
    if (q_ok_cnt > 0U) {
        uint64_t z_std[4], z_inv_std[4], z_inv_acc[4];
        sfb_p256_fp_from_mont(z_std, qz_pref[q_ok_cnt - 1U]);
        if (!sfb_modinv62_var(z_inv_std, z_std, SFB_P256_PM62, SFB_P256_P_INV62) ||
            sfb_u256_is_zero(z_inv_std)) {
            return SFJ_ERROR;
        }
        sfb_p256_fp_to_mont(z_inv_acc, z_inv_std);
        for (size_t step = 0U; step < (size_t)item_count && step + 1U < q_ok_cnt; ++step) {
            size_t idx_k = q_ok_cnt - 1U - step;
            uint64_t zi[4];
            sfb_p256_fp_mul(zi, z_inv_acc, qz_pref[idx_k - 1U]);
            if (!sfb_p256_qtable_stage2(&qcache[q_ok_idx[idx_k]], zi)) {
                return SFJ_ERROR;
            }
            sfb_p256_fp_mul(z_inv_acc, z_inv_acc, qcache[q_ok_idx[idx_k]].z_acc);
        }
        if (!sfb_p256_qtable_stage2(&qcache[q_ok_idx[0]], z_inv_acc)) {
            return SFJ_ERROR;
        }
    }

    /* Phase 4: Direct (u1_j, u2_j) per-lane verification. */
    for (int j = 0; j < item_count && j < active_cnt; ++j) {
        const sfb_p256_qcache_entry_t *qc = &qcache[active[j].qcache_idx];
        if (!qc->tbl_ready) {
            return SFJ_ERROR;
        }
        uint64_t u1[4], u2[4];
        sfb_p256_fn_mul(u1, active[j].z, s_inv[j]);
        sfb_p256_fn_mul(u2, active[j].r, s_inv[j]);
        int ok = sfb_p256_verify_u1u2_cached(u1, u2, active[j].r, qc);
        if (ok < 0) {
            return SFJ_ERROR;
        }
        out_status[active[j].orig_idx] = ok ? (uint8_t)SFJ_BATCH_OK
                                            : (uint8_t)SFJ_BATCH_INVALID_SIG;
    }

    return SFJ_OK;
}

/* =========================================================================
 * BIP-340 Schnorr Randomized 128-bit GLV Pippenger XYZZ MSM + Serial Fallback
 * ========================================================================= */

SFB_INLINE uint32_t sfb_extract_bits_128(uint64_t s0, uint64_t s1, int bit, int width)
{
    uint64_t mask = (1ULL << width) - 1ULL;
    if (bit >= 128) return 0U;
    if (bit >= 64) {
        return (uint32_t)((s1 >> (bit - 64)) & mask);
    }
    if (bit + width <= 64) {
        return (uint32_t)((s0 >> bit) & mask);
    }
    uint64_t lo = s0 >> bit;
    uint64_t hi = s1 << (64 - bit);
    return (uint32_t)((lo | hi) & mask);
}

/* Evaluate sum_{t=0}^{num_pts-1} sc[t] * (px[t], py[t]) where 0 <= sc[t] < 2^128
 * using signed-digit Pippenger bucket MSM over XYZZ buckets. */
static void sfb_k1_pippenger_xyzz_msm(sfb_xyzz_t *out,
                                      uint64_t (*px)[4],
                                      uint64_t (*py)[4],
                                      uint64_t (*sc)[2],
                                      int num_pts,
                                      int max_pts)
{
    sfb_xyzz_set_inf(out);
    if (num_pts <= 0 || max_pts <= 0) return;
#ifdef __CPROVER__
    __CPROVER_assert(num_pts <= max_pts, "Pippenger MSM num_pts <= max_pts");
#endif

    int c;
    if (num_pts <= 24)       c = 4;
    else if (num_pts <= 96)  c = 5;
    else if (num_pts <= 320) c = 6;
    else                     c = 7;

    const int half = 1 << (c - 1); /* B = 2^(c-1) buckets (<= 64) */
    const int radix = 1 << c;
    const int num_win = (128 / c) + 1; /* <= 33 windows; top digit strictly in [0, half] */

    /* Signed-digit recoding of all 128-bit scalars once up front. */
    int8_t digits[SFB_MAX_CHUNK * 3U][34];
    for (int t = 0; t < max_pts && t < num_pts; ++t) {
        int carry = 0;
        uint64_t s0 = sc[t][0], s1 = sc[t][1];
        for (int w = 0; w < num_win; ++w) {
            uint32_t chunk = sfb_extract_bits_128(s0, s1, w * c, c);
            int val = (int)chunk + carry;
            if (val > half) {
                val -= radix;
                carry = 1;
            } else {
                carry = 0;
            }
            digits[t][w] = (int8_t)val;
        }
    }

    sfb_xyzz_t buckets[64];
    uint64_t ny[4];

    for (int w = num_win - 1; w >= 0; --w) {
        if (w < num_win - 1 && !out->inf) {
            for (int k = 0; k < c; ++k) {
                sfb_xyzz_dbl(out);
            }
        }

        for (int b = 0; b < half; ++b) {
            sfb_xyzz_set_inf(&buckets[b]);
        }

        for (int t = 0; t < max_pts && t < num_pts; ++t) {
            int d = (int)digits[t][w];
            if (d > 0) {
                sfb_xyzz_madd(&buckets[d - 1], px[t], py[t]);
            } else if (d < 0) {
                sfb_k1_fp_neg(ny, py[t]);
                sfb_xyzz_madd(&buckets[-d - 1], px[t], ny);
            }
        }

        sfb_xyzz_t running, win_sum;
        sfb_xyzz_set_inf(&running);
        sfb_xyzz_set_inf(&win_sum);
        for (int b = half - 1; b >= 0; --b) {
            if (!buckets[b].inf) {
                sfb_xyzz_add(&running, &running, &buckets[b]);
            }
            if (!running.inf) {
                sfb_xyzz_add(&win_sum, &win_sum, &running);
            }
        }

        if (!win_sum.inf) {
            sfb_xyzz_add(out, out, &win_sum);
        }
    }
}

/* Single exact BIP-340 verify for serial fallback / small chunks. */
static int sfb_k1_verify_bip340_single(const uint64_t e[4],
                                       const uint64_t rx[4],
                                       const uint64_t s[4],
                                       const uint64_t pxy[8])
{
    int32_t rc = sfj_k1_pub_verify_bip340_limbs(e, rx, s, pxy);
    if (rc == SFJ_OK) return 1;
    if (rc == SFJ_INVALID) return 0;

    /* Portable fallback if CPU lacks ADX/BMI2 on x86_64:
     * Verify s*G - e*P == R with R != O, R.x == rx, R.y even (exact lift_x(rx)). */
    uint64_t rxy[8];
    if (!sfb_k1_decompress_xy(rxy, rx, 0ULL)) return 0;
    uint64_t neg_e[4], neg_ry[4];
    sfb_k1_fn_neg(neg_e, e);
    sfb_k1_fp_neg_canon(neg_ry, rxy + 4U);

    sfb_xyzz_t acc;
    if (!sfb_k1_mul_g_xyzz(&acc, s)) return 0;
    sfb_xyzz_madd(&acc, rx, neg_ry);

    int neg1 = 0, neg2 = 0;
    uint64_t a1[2], a2[2];
    sfb_k1_glv_split(neg_e, &neg1, a1, &neg2, a2);
    uint64_t pts_x[2][4], pts_y[2][4], sc[2][2];
    int npts = 0;
    if ((a1[0] | a1[1]) != 0ULL) {
        sfb_u256_copy(pts_x[npts], pxy);
        if (neg1) sfb_k1_fp_neg_canon(pts_y[npts], pxy + 4U);
        else      sfb_u256_copy(pts_y[npts], pxy + 4U);
        sc[npts][0] = a1[0]; sc[npts][1] = a1[1];
        ++npts;
    }
    if ((a2[0] | a2[1]) != 0ULL) {
        sfb_k1_fp_mul(pts_x[npts], pxy, SFB_K1_BETA);
        sfb_k1_fp_canon(pts_x[npts]);
        if (neg2) sfb_k1_fp_neg_canon(pts_y[npts], pxy + 4U);
        else      sfb_u256_copy(pts_y[npts], pxy + 4U);
        sc[npts][0] = a2[0]; sc[npts][1] = a2[1];
        ++npts;
    }
    sfb_xyzz_t p_term;
    sfb_k1_pippenger_xyzz_msm(&p_term, pts_x, pts_y, sc, npts, 2);
    sfb_xyzz_add(&acc, &acc, &p_term);
    return (acc.inf != 0) ? 1 : 0;
}

typedef struct {
    uint8_t pk32[32];
    uint64_t pxy[8];
    uint64_t acc_e[4];
} sfb_bip340_pk_entry_t;

typedef struct {
    int orig_idx;
    int pk_idx;
    uint64_t rx[4];
    uint64_t ry[4];
    uint64_t s[4];
    uint64_t e[4];
} sfb_bip340_lane_t;

SFJ_HIDDEN int32_t sfj_pub_verify_bip340_chunk(
    const uint8_t *chunk_buf,
    int32_t chunk_len,
    int32_t item_count,
    uint32_t flags,
    uint8_t *out_status)
{
    if (!chunk_buf || !out_status || chunk_len < 0 ||
        item_count < 0 || item_count > (int32_t)SFB_MAX_CHUNK) {
        return SFJ_ERROR;
    }
    if (item_count == 0) {
        return (chunk_len == 0) ? SFJ_OK : SFJ_ERROR;
    }

    uint32_t sha_mid[8];
    sfb_bip340_init_midstate(sha_mid);

    sfb_bip340_pk_entry_t pk_tbl[SFB_MAX_CHUNK];
    int pk_cnt = 0;
    sfb_bip340_lane_t active[SFB_MAX_CHUNK];
    int active_cnt = 0;

    size_t pos = 0U;
    const size_t total = (size_t)chunk_len;

    /* Phase 1: Parse framing, validate pk (lift_x), r < p (lift_x), s < n, hash e. */
    for (int i = 0; i < item_count; ++i) {
        if (total - pos < 4U) return SFJ_ERROR;
        uint32_t ilen = sfb_load_le32(chunk_buf + pos);
        pos += 4U;
        if ((size_t)ilen > total - pos) return SFJ_ERROR;
        const uint8_t *item = chunk_buf + pos;
        pos += (size_t)ilen;

        sfb_triple_t tr;
        if (!sfb_parse_triple(item, (size_t)ilen, &tr)) {
            out_status[i] = (uint8_t)SFJ_BATCH_INVALID_ITEM;
            continue;
        }
        if (tr.pk_len != 32U || tr.sig_len != 64U) {
            out_status[i] = (uint8_t)SFJ_BATCH_MALFORMED;
            continue;
        }

        /* Lookup or lift_x(pk32) once per distinct x-only pubkey in chunk. */
        int pk_idx = -1;
        for (int u = 0; u < i && u < pk_cnt; ++u) {
            if (memcmp(pk_tbl[u].pk32, tr.pk, 32U) == 0) {
                pk_idx = u;
                break;
            }
        }
        if (pk_idx < 0) {
            uint64_t px[4], pxy[8];
            sfb_be32_to_le4(tr.pk, px);
            if (!sfb_k1_decompress_xy(pxy, px, 0ULL)) {
                out_status[i] = (uint8_t)SFJ_BATCH_MALFORMED;
                continue;
            }
            pk_idx = pk_cnt++;
            memcpy(pk_tbl[pk_idx].pk32, tr.pk, 32U);
            for (int k = 0; k < 8; ++k) pk_tbl[pk_idx].pxy[k] = pxy[k];
            pk_tbl[pk_idx].acc_e[0] = 0ULL;
            pk_tbl[pk_idx].acc_e[1] = 0ULL;
            pk_tbl[pk_idx].acc_e[2] = 0ULL;
            pk_tbl[pk_idx].acc_e[3] = 0ULL;
        }

        uint64_t rx[4], s[4];
        sfb_be32_to_le4(tr.sig, rx);
        sfb_be32_to_le4(tr.sig + 32U, s);
        if (!sfb_u256_lt(rx, SFB_K1_P) || !sfb_u256_lt(s, SFB_K1_N)) {
            out_status[i] = (uint8_t)SFJ_BATCH_INVALID_SIG;
            continue;
        }

        /* Lift R = lift_x(rx) with even y; non-QR rx cannot be a valid BIP-340 sig. */
        uint64_t rxy[8];
        if (!sfb_k1_decompress_xy(rxy, rx, 0ULL)) {
            out_status[i] = (uint8_t)SFJ_BATCH_INVALID_SIG;
            continue;
        }

        uint8_t e_be[32];
        sfb_bip340_challenge_hash(sha_mid, tr.sig, tr.pk, tr.msg, tr.msg_len, total, e_be);
        uint64_t e[4];
        sfb_be32_to_le4(e_be, e);
        sfb_k1_fn_canon(e);

        sfb_bip340_lane_t *lane = &active[active_cnt++];
        lane->orig_idx = i;
        lane->pk_idx = pk_idx;
        sfb_u256_copy(lane->rx, rxy);
        sfb_u256_copy(lane->ry, rxy + 4U);
        sfb_u256_copy(lane->s, s);
        sfb_u256_copy(lane->e, e);
    }

    if (pos != total) {
        return SFJ_ERROR;
    }
    if (active_cnt == 0) {
        return SFJ_OK;
    }

    /* Phase 2: Small chunks (< 4) or forced/unavailable OS entropy -> exact serial. */
    int use_batch = (active_cnt >= 4) && ((flags & (uint32_t)SFJ_BATCH_FLAG_FORCE_NO_ENTROPY) == 0U);
    uint64_t weights[SFB_MAX_CHUNK][2];

    if (use_batch) {
        /* Draw fresh 128-bit nonzero OS CSPRNG weights AFTER fixing the chunk (a_0 = 1). */
        weights[0][0] = 1ULL;
        weights[0][1] = 0ULL;

        uint8_t rnd_buf[SFB_MAX_CHUNK * 16U];
        size_t need = (size_t)(active_cnt - 1) * 16U;
        if (sfb_os_rng_bytes(rnd_buf, need) != 0) {
            use_batch = 0;
        } else {
            for (int j = 1; j < item_count && j < active_cnt; ++j) {
                const uint8_t *rp = rnd_buf + (size_t)(j - 1) * 16U;
                uint64_t lo = sfb_load_le64(rp);
                uint64_t hi = sfb_load_le64(rp + 8U);
                int retries = 0;
                while ((lo | hi) == 0ULL && retries < 4) {
                    uint8_t extra[16];
                    if (sfb_os_rng_bytes(extra, 16U) != 0) {
                        use_batch = 0;
                        break;
                    }
                    lo = sfb_load_le64(extra);
                    hi = sfb_load_le64(extra + 8U);
                    ++retries;
                }
                if ((lo | hi) == 0ULL) {
                    use_batch = 0;
                    break;
                }
                weights[j][0] = lo;
                weights[j][1] = hi;
            }
        }
    }

    /* Phase 3: Randomized GLV Pippenger XYZZ MSM batch check. */
    if (use_batch) {
        uint64_t sum_s[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        uint64_t msm_px[SFB_MAX_CHUNK * 3U][4];
        uint64_t msm_py[SFB_MAX_CHUNK * 3U][4];
        uint64_t msm_sc[SFB_MAX_CHUNK * 3U][2];
        int msm_cnt = 0;

        for (int j = 0; j < item_count && j < active_cnt; ++j) {
            uint64_t a4[4] = { weights[j][0], weights[j][1], 0ULL, 0ULL };
            uint64_t term_s[4], term_e[4];
            if (j == 0) {
                sfb_u256_copy(term_s, active[0].s);
                sfb_u256_copy(term_e, active[0].e);
            } else {
                sfb_k1_fn_mul(term_s, a4, active[j].s);
                sfb_k1_fn_mul(term_e, a4, active[j].e);
            }
            sfb_k1_fn_add(sum_s, sum_s, term_s);
            sfb_k1_fn_add(pk_tbl[active[j].pk_idx].acc_e,
                          pk_tbl[active[j].pk_idx].acc_e, term_e);

            /* Add (-a_j) * R_j = a_j * (rx, -ry) directly as 128-bit MSM term. */
            sfb_u256_copy(msm_px[msm_cnt], active[j].rx);
            sfb_k1_fp_neg_canon(msm_py[msm_cnt], active[j].ry);
            msm_sc[msm_cnt][0] = weights[j][0];
            msm_sc[msm_cnt][1] = weights[j][1];
            ++msm_cnt;
        }

        /* Add GLV-split (-(acc_e[u]) mod n) * P_u terms for each unique pubkey. */
        for (int u = 0; u < item_count && u < pk_cnt; ++u) {
            if (sfb_u256_is_zero(pk_tbl[u].acc_e)) continue;
            uint64_t neg_c[4];
            sfb_k1_fn_neg(neg_c, pk_tbl[u].acc_e);
            int neg1 = 0, neg2 = 0;
            uint64_t abs1[2], abs2[2];
            sfb_k1_glv_split(neg_c, &neg1, abs1, &neg2, abs2);

            if ((abs1[0] | abs1[1]) != 0ULL) {
                sfb_u256_copy(msm_px[msm_cnt], pk_tbl[u].pxy);
                if (neg1) sfb_k1_fp_neg_canon(msm_py[msm_cnt], pk_tbl[u].pxy + 4U);
                else      sfb_u256_copy(msm_py[msm_cnt], pk_tbl[u].pxy + 4U);
                msm_sc[msm_cnt][0] = abs1[0];
                msm_sc[msm_cnt][1] = abs1[1];
                ++msm_cnt;
            }
            if ((abs2[0] | abs2[1]) != 0ULL) {
                sfb_k1_fp_mul(msm_px[msm_cnt], pk_tbl[u].pxy, SFB_K1_BETA);
                sfb_k1_fp_canon(msm_px[msm_cnt]);
                if (neg2) sfb_k1_fp_neg_canon(msm_py[msm_cnt], pk_tbl[u].pxy + 4U);
                else      sfb_u256_copy(msm_py[msm_cnt], pk_tbl[u].pxy + 4U);
                msm_sc[msm_cnt][0] = abs2[0];
                msm_sc[msm_cnt][1] = abs2[1];
                ++msm_cnt;
            }
        }

        sfb_xyzz_t msm_acc, sg_acc;
        sfb_k1_pippenger_xyzz_msm(&msm_acc, msm_px, msm_py, msm_sc, msm_cnt, item_count * 3);
        if (!sfb_k1_mul_g_xyzz(&sg_acc, sum_s)) {
            return SFJ_ERROR;
        }
        sfb_xyzz_add(&msm_acc, &msm_acc, &sg_acc);

        if (msm_acc.inf != 0) {
            for (int j = 0; j < item_count && j < active_cnt; ++j) {
                out_status[active[j].orig_idx] = (uint8_t)SFJ_BATCH_OK;
            }
            return SFJ_OK;
        }
        /* Batch equation failed -> automatic exact per-index serial fallback below! */
    }

    /* Phase 4: Exact per-index serial verification fallback (100% W-invariant). */
    for (int j = 0; j < item_count && j < active_cnt; ++j) {
        int ok = sfb_k1_verify_bip340_single(
            active[j].e, active[j].rx, active[j].s, pk_tbl[active[j].pk_idx].pxy);
        out_status[active[j].orig_idx] = ok ? (uint8_t)SFJ_BATCH_OK
                                            : (uint8_t)SFJ_BATCH_INVALID_SIG;
    }
    return SFJ_OK;
}

#ifdef SFJ_TEST_HOOKS
SFJ_HIDDEN int32_t sfj_test_sfb_xyzz_add_self(
    const uint64_t px[4],
    const uint64_t py[4],
    const uint64_t exp_2px[4],
    const uint64_t exp_2py[4]);

SFJ_HIDDEN int32_t sfj_test_sfb_xyzz_add_self(
    const uint64_t px[4],
    const uint64_t py[4],
    const uint64_t exp_2px[4],
    const uint64_t exp_2py[4])
{
    sfb_xyzz_t a, out, out2, out3, out4, dbl_ref, scaled, neg_scaled;
    sfb_u256_copy(a.x, px);
    sfb_u256_copy(a.y, py);
    a.zz[0] = 1ULL; a.zz[1] = 0ULL; a.zz[2] = 0ULL; a.zz[3] = 0ULL;
    a.zzz[0] = 1ULL; a.zzz[1] = 0ULL; a.zzz[2] = 0ULL; a.zzz[3] = 0ULL;
    a.inf = 0;
    a.is_aff = 1;

    /* 1. Affine P + Affine P == 2P */
    sfb_xyzz_add(&out, &a, &a);
    if (out.inf != 0 || sfb_k1_fp_is_zero(out.zz)) return -1;
    uint64_t lhs[4], rhs[4];
    sfb_k1_fp_mul(rhs, exp_2px, out.zz);
    if (!sfb_k1_fp_eq(out.x, rhs)) return -2;
    sfb_k1_fp_mul(rhs, exp_2py, out.zzz);
    if (!sfb_k1_fp_eq(out.y, rhs)) return -3;

    /* 2. Non-affine Q + Q (same Z) == 2Q == 4P */
    dbl_ref = out;
    sfb_xyzz_dbl(&dbl_ref);
    if (dbl_ref.inf != 0 || sfb_k1_fp_is_zero(dbl_ref.zz)) return -4;

    sfb_xyzz_add(&out2, &out, &out);
    if (out2.inf != 0 || sfb_k1_fp_is_zero(out2.zz)) return -5;
    sfb_k1_fp_mul(lhs, out2.x, dbl_ref.zz);
    sfb_k1_fp_mul(rhs, dbl_ref.x, out2.zz);
    if (!sfb_k1_fp_eq(lhs, rhs)) return -6;
    sfb_k1_fp_mul(lhs, out2.y, dbl_ref.zzz);
    sfb_k1_fp_mul(rhs, dbl_ref.y, out2.zzz);
    if (!sfb_k1_fp_eq(lhs, rhs)) return -7;

    /* 3. Non-affine Q + Q' (distinct projective Z = 7*Z_Q) == 2Q */
    const uint64_t z2[4] = { 49ULL, 0ULL, 0ULL, 0ULL };
    const uint64_t z3[4] = { 343ULL, 0ULL, 0ULL, 0ULL };
    sfb_k1_fp_mul(scaled.x, out.x, z2);
    sfb_k1_fp_mul(scaled.y, out.y, z3);
    sfb_k1_fp_mul(scaled.zz, out.zz, z2);
    sfb_k1_fp_mul(scaled.zzz, out.zzz, z3);
    scaled.inf = 0;
    scaled.is_aff = 0;

    sfb_xyzz_add(&out3, &out, &scaled);
    if (out3.inf != 0 || sfb_k1_fp_is_zero(out3.zz)) return -8;
    sfb_k1_fp_mul(lhs, out3.x, dbl_ref.zz);
    sfb_k1_fp_mul(rhs, dbl_ref.x, out3.zz);
    if (!sfb_k1_fp_eq(lhs, rhs)) return -9;
    sfb_k1_fp_mul(lhs, out3.y, dbl_ref.zzz);
    sfb_k1_fp_mul(rhs, dbl_ref.y, out3.zzz);
    if (!sfb_k1_fp_eq(lhs, rhs)) return -10;

    /* 4. Non-affine Q + (-Q') (distinct Z) == O (inf == 1) */
    neg_scaled = scaled;
    sfb_k1_fp_neg_canon(neg_scaled.y, scaled.y);
    sfb_xyzz_add(&out4, &out, &neg_scaled);
    if (out4.inf == 0) return -11;

    return 0;
}

SFJ_HIDDEN int32_t sfj_test_sfb_qtable_error_controls(
    const uint64_t k1_qx[4],
    const uint64_t k1_qy[4]);

static int sfb_u64_arr_is_zero(const uint64_t *a, size_t n)
{
    uint64_t acc = 0ULL;
    for (size_t i = 0U; i < n; ++i) {
        acc |= a[i];
    }
    return acc == 0ULL;
}

SFJ_HIDDEN int32_t sfj_test_sfb_qtable_error_controls(
    const uint64_t k1_qx[4],
    const uint64_t k1_qy[4])
{
    /* 1. Direct bounded table writer rejects NULL and idx >= SFB_QTBL_SLOTS without writing OOB. */
    uint64_t dummy_tbl[SFB_QTBL_U64_LEN];
    memset(dummy_tbl, 0, sizeof(dummy_tbl));
    if (sfb_qtable_write_u256_checked(NULL, SFB_QTBL_SLOTS, 0U, k1_qx) != 0) return -1;
    if (sfb_qtable_write_u256_checked(dummy_tbl, SFB_QTBL_SLOTS, 0U, NULL) != 0) return -2;
    if (sfb_qtable_write_u256_checked(dummy_tbl, SFB_QTBL_SLOTS, SFB_QTBL_SLOTS, k1_qx) != 0) return -3;
    if (sfb_qtable_write_u256_checked(dummy_tbl, SFB_QTBL_SLOTS, 99U, k1_qx) != 0) return -4;

    /* 2. secp256k1 Global-Z Q-table positive control + degenerate input + exhaustive
     *    per-write failure across ALL 38 checked writes (covering all 24 slots; A2-07). */
    sfb_k1_qcache_entry_t k1e;
    memset(&k1e, 0, sizeof(k1e));
    sfb_u256_copy(k1e.qx, k1_qx);
    sfb_u256_copy(k1e.qy, k1_qy);
    if (sfb_k1_build_globalz_qtable(&k1e) != 1 || k1e.valid_tbl != 1) return -5;

    /* Degenerate qy == 0 leaves table unavailable (valid_tbl == 0) and zeroed. */
    memset(k1e.qy, 0, sizeof(k1e.qy));
    if (sfb_k1_build_globalz_qtable(&k1e) != 0 || k1e.valid_tbl != 0) return -6;
    if (!sfb_u256_is_zero(k1e.z_global) ||
        !sfb_u64_arr_is_zero(k1e.tbl_x, SFB_QTBL_U64_LEN) ||
        !sfb_u64_arr_is_zero(k1e.tbl_y, SFB_QTBL_U64_LEN) ||
        !sfb_u64_arr_is_zero(k1e.phiq_x, SFB_QTBL_U64_LEN)) return -7;

    /* Fail EVERY SINGLE ONE of the 38 writes in sfb_k1_build_globalz_qtable (2 init +
     * 14 build + 14 rescale + 8 phiq_x = 38 writes across 24 slots): verify return 0,
     * valid_tbl == 0, and entire table (tbl_x, tbl_y, phiq_x, z_global) completely zeroed! */
    sfb_u256_copy(k1e.qy, k1_qy);
    for (int fault = 0; fault < 38; ++fault) {
        k1e.valid_tbl = 1; /* stale ready flag must be cleared on failure */
        sfj_test_sfb_set_qtable_write_fail_at(fault);
        if (sfb_k1_build_globalz_qtable(&k1e) != 0) return -8;
        if (k1e.valid_tbl != 0) return -9;
        if (!sfb_u256_is_zero(k1e.z_global) ||
            !sfb_u64_arr_is_zero(k1e.tbl_x, SFB_QTBL_U64_LEN) ||
            !sfb_u64_arr_is_zero(k1e.tbl_y, SFB_QTBL_U64_LEN) ||
            !sfb_u64_arr_is_zero(k1e.phiq_x, SFB_QTBL_U64_LEN)) return -10;
    }
    sfj_test_sfb_set_qtable_write_fail_at(-1);

    /* 3. P-256 Co-Z Q-table positive control + exhaustive per-write failure across
     *    all 23 stage1 writes and all 14 stage2 writes (A2-07). */
    sfb_p256_qcache_entry_t p256e;
    memset(&p256e, 0, sizeof(p256e));
    sfb_u256_copy(p256e.qxm, sfj_p256_precomp_pub_table);
    sfb_u256_copy(p256e.qym, sfj_p256_precomp_pub_table + 4U);
    if (sfb_p256_qtable_stage1(&p256e) != 1 || p256e.tbl_ready != 0) return -11;
    uint64_t z_std[4], z_inv_std[4], z_inv_m[4];
    sfb_p256_fp_from_mont(z_std, p256e.z_acc);
    if (!sfb_modinv62_var(z_inv_std, z_std, SFB_P256_PM62, SFB_P256_P_INV62)) return -20;
    sfb_p256_fp_to_mont(z_inv_m, z_inv_std);
    if (sfb_p256_qtable_stage2(&p256e, z_inv_m) != 1 || p256e.tbl_ready != 1) return -12;

    /* Invalid z_inv_mont == 0 in stage2 must fail and leave table unavailable & zeroed. */
    uint64_t zero4[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
    if (sfb_p256_qtable_stage2(&p256e, zero4) != 0 || p256e.tbl_ready != 0) return -13;

    /* Degenerate qym == 0 in stage1 must fail and leave table unavailable & zeroed. */
    memset(p256e.qym, 0, sizeof(p256e.qym));
    if (sfb_p256_qtable_stage1(&p256e) != 0 || p256e.tbl_ready != 0) return -14;

    /* Exhaustive per-write failure for all 23 writes in P-256 stage1 */
    sfb_u256_copy(p256e.qym, sfj_p256_precomp_pub_table + 4U);
    for (int fault = 0; fault < 23; ++fault) {
        p256e.tbl_ready = 1;
        sfj_test_sfb_set_qtable_write_fail_at(fault);
        if (sfb_p256_qtable_stage1(&p256e) != 0 || p256e.tbl_ready != 0) return -15;
        if (!sfb_u256_is_zero(p256e.z_acc) ||
            !sfb_u64_arr_is_zero(p256e.tbl_x, SFB_QTBL_U64_LEN) ||
            !sfb_u64_arr_is_zero(p256e.tbl_y, SFB_QTBL_U64_LEN) ||
            !sfb_u64_arr_is_zero(p256e.zr, SFB_QTBL_U64_LEN)) return -16;
    }

    /* Exhaustive per-write failure for all 14 writes in P-256 stage2 */
    for (int fault = 0; fault < 14; ++fault) {
        sfj_test_sfb_set_qtable_write_fail_at(-1);
        if (sfb_p256_qtable_stage1(&p256e) != 1) return -17;
        sfb_p256_fp_from_mont(z_std, p256e.z_acc);
        if (!sfb_modinv62_var(z_inv_std, z_std, SFB_P256_PM62, SFB_P256_P_INV62)) return -21;
        sfb_p256_fp_to_mont(z_inv_m, z_inv_std);
        p256e.tbl_ready = 1;
        sfj_test_sfb_set_qtable_write_fail_at(fault);
        if (sfb_p256_qtable_stage2(&p256e, z_inv_m) != 0 || p256e.tbl_ready != 0) return -18;
        if (!sfb_u256_is_zero(p256e.z_acc) ||
            !sfb_u64_arr_is_zero(p256e.tbl_x, SFB_QTBL_U64_LEN) ||
            !sfb_u64_arr_is_zero(p256e.tbl_y, SFB_QTBL_U64_LEN) ||
            !sfb_u64_arr_is_zero(p256e.zr, SFB_QTBL_U64_LEN)) return -19;
    }
    sfj_test_sfb_set_qtable_write_fail_at(-1);

    /* 4. Fail-closed sfb_modinv62_var(0) returns 0 with zeroed output (A2-06). */
    uint64_t inv_z[4] = { 1ULL, 2ULL, 3ULL, 4ULL };
    if (sfb_modinv62_var(inv_z, zero4, SFB_P256_PM62, SFB_P256_P_INV62) != 0) return -22;
    if (!sfb_u256_is_zero(inv_z)) return -23;

    return 0;
}
#endif /* SFJ_TEST_HOOKS */
