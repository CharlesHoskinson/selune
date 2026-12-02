/*
 * Tribble — Selune Multi-Layer Continuous Fuzzing Stack
 * Target 2 (c_mbcrypto_rfc6979): libFuzzer + ASan/UBSan + OpenSSL
 * differential harness for mbcrypto_rfc6979_sha256_derive_k_domain and
 * mbcrypto_rfc6979_select_candidate_ct (SF-01).
 *
 * Input format (minimum 98 bytes; shorter inputs are zero-padded):
 *   byte[0]      : flags (curve/order mode, domain selector, alloc flags)
 *   byte[1]      : retry_idx (raw uint8_t, exercising 0..16 valid and >16 OOB)
 *   byte[2..33]  : secret32 (big-endian scalar d)
 *   byte[34..65] : digest32 (SHA-256 message digest)
 *   byte[66..97] : order32 (used verbatim or mutated when order mode selects fuzzed)
 *   byte[98..]   : optional candidate stream for mbcrypto_rfc6979_select_candidate_ct
 *
 * Oracles:
 *  (a) ANY non-allowlisted curve order MUST be rejected with
 *      MBCRYPTO_ERR_INVALID_LEN / MBCRYPTO_DETAIL_INVALID_ORDER (SF-01).
 *  (b) On MBCRYPTO_OK: 1 <= k < order, k matches an independent OpenSSL
 *      HMAC-SHA-256 RFC 6979 Sec 3.2 reference bit-for-bit, and slot cleanup
 *      restores active_count to exact pre-call baseline.
 *  (c) mbcrypto_rfc6979_select_candidate_ct matches exact reference selection
 *      semantics across fuzzed candidate sequences (zero, == order, > order, valid).
 */

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <openssl/evp.h>
#include <openssl/hmac.h>

#include "mbcrypto.h"

static const uint8_t SECP256K1_N[32] = {
    0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
    0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFE,
    0xBA, 0xAE, 0xDC, 0xE6, 0xAF, 0x48, 0xA0, 0x3B,
    0xBF, 0xD2, 0x5E, 0x8C, 0xD0, 0x36, 0x41, 0x41
};

static const uint8_t P256_N[32] = {
    0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0x00, 0x00, 0x00,
    0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF,
    0xBC, 0xE6, 0xFA, 0xAD, 0xA7, 0x17, 0x9E, 0x84,
    0xF3, 0xB9, 0xCA, 0xC2, 0xFC, 0x63, 0x25, 0x51
};

static int be32_is_zero(const uint8_t a[32]) {
    uint8_t acc = 0U;
    for (size_t i = 0U; i < 32U; ++i) acc |= a[i];
    return acc == 0U;
}

static int be32_cmp(const uint8_t a[32], const uint8_t b[32]) {
    for (size_t i = 0U; i < 32U; ++i) {
        if (a[i] < b[i]) return -1;
        if (a[i] > b[i]) return 1;
    }
    return 0;
}

static void be32_sub(uint8_t out[32], const uint8_t a[32], const uint8_t b[32]) {
    unsigned int borrow = 0U;
    for (int i = 31; i >= 0; --i) {
        unsigned int av = a[i];
        unsigned int bv = b[i] + borrow;
        if (av < bv) {
            out[i] = (uint8_t)((av + 256U) - bv);
            borrow = 1U;
        } else {
            out[i] = (uint8_t)(av - bv);
            borrow = 0U;
        }
    }
}

static void be32_to_le4(const uint8_t be[32], uint64_t le4[4]) {
    for (uint32_t limb = 0U; limb < 4U; ++limb) {
        size_t off = (size_t)(3U - limb) * 8U;
        uint64_t v = 0ULL;
        for (size_t j = 0U; j < 8U; ++j) {
            v = (v << 8) | (uint64_t)be[off + j];
        }
        le4[limb] = v;
    }
}

static void le4_to_be32(const uint64_t le4[4], uint8_t be[32]) {
    for (uint32_t limb = 0U; limb < 4U; ++limb) {
        size_t off = (size_t)(3U - limb) * 8U;
        uint64_t v = le4[limb];
        for (int j = 7; j >= 0; --j) {
            be[off + (size_t)j] = (uint8_t)(v & 0xFFULL);
            v >>= 8;
        }
    }
}

static int is_allowlisted_order(const uint8_t order[32]) {
    return (memcmp(order, SECP256K1_N, 32U) == 0) ||
           (memcmp(order, P256_N, 32U) == 0);
}

static void ref_hmac_parts(
    const uint8_t key[32],
    const uint8_t *p1, size_t n1,
    const uint8_t *p2, size_t n2,
    const uint8_t *p3, size_t n3,
    const uint8_t *p4, size_t n4,
    uint8_t out32[32])
{
    uint8_t buf[128];
    size_t pos = 0U;
    if (n1 > 0U) { memcpy(buf + pos, p1, n1); pos += n1; }
    if (n2 > 0U) { memcpy(buf + pos, p2, n2); pos += n2; }
    if (n3 > 0U) { memcpy(buf + pos, p3, n3); pos += n3; }
    if (n4 > 0U) { memcpy(buf + pos, p4, n4); pos += n4; }

    unsigned int out_len = 0U;
    unsigned char *res = HMAC(
        EVP_sha256(), key, 32, buf, pos, out32, &out_len);
    if (res == NULL || out_len != 32U) {
        abort();
    }
}

/* Independent OpenSSL-backed RFC 6979 Sec 3.2 reference for 256-bit orders (> 2^255). */
static int ref_rfc6979_sha256(
    const uint8_t x[32],
    const uint8_t digest32[32],
    const uint8_t order[32],
    uint32_t retry_idx,
    uint8_t k_out[32])
{
    uint8_t h1[32];
    if (be32_cmp(digest32, order) >= 0) {
        be32_sub(h1, digest32, order);
    } else {
        memcpy(h1, digest32, 32U);
    }

    uint8_t V[32], K[32];
    memset(V, 0x01, 32U);
    memset(K, 0x00, 32U);

    const uint8_t m0 = 0x00U;
    const uint8_t m1 = 0x01U;

    ref_hmac_parts(K, V, 32U, &m0, 1U, x, 32U, h1, 32U, K);
    ref_hmac_parts(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);
    ref_hmac_parts(K, V, 32U, &m1, 1U, x, 32U, h1, 32U, K);
    ref_hmac_parts(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);

    uint32_t accepted = 0U;
    for (uint32_t step = 0U; step < MBCRYPTO_RFC6979_MAX_DRBG_STEPS; ++step) {
        ref_hmac_parts(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);
        if (!be32_is_zero(V) && be32_cmp(V, order) < 0) {
            if (accepted == retry_idx) {
                memcpy(k_out, V, 32U);
                return 1;
            }
            accepted++;
        }
        ref_hmac_parts(K, V, 32U, &m0, 1U, NULL, 0U, NULL, 0U, K);
        ref_hmac_parts(K, V, 32U, NULL, 0U, NULL, 0U, NULL, 0U, V);
    }
    return 0;
}

static void fuzz_select_candidate_kernel(
    const uint8_t order_be[32],
    uint32_t retry_idx,
    const uint8_t *tail,
    size_t tail_len)
{
    uint64_t order_le[4];
    be32_to_le4(order_be, order_le);

    uint8_t ct_k[32], ref_k[32];
    memset(ct_k, 0x5A, sizeof(ct_k));
    memset(ref_k, 0x5A, sizeof(ref_k));

    uint32_t ct_acc = 0U, ref_acc = 0U;
    uint64_t ct_found = 0ULL;
    int ref_found = 0;

    /* Always feed adversarial boundary candidates first (0, order, order+1/0xff)
     * plus up to 8 fuzzed 32-byte candidates from tail. */
    uint8_t cands[11][32];
    size_t num_cands = 3U;
    memset(cands[0], 0x00, 32U);
    memcpy(cands[1], order_be, 32U);
    memset(cands[2], 0xFF, 32U);

    size_t pos = 0U;
    while (pos + 32U <= tail_len && num_cands < 11U) {
        memcpy(cands[num_cands++], tail + pos, 32U);
        pos += 32U;
    }

    for (size_t i = 0U; i < num_cands; ++i) {
        mbcrypto_rfc6979_select_candidate_ct(
            ct_k, cands[i], order_le, retry_idx, &ct_acc, &ct_found);

        int valid = (!be32_is_zero(cands[i]) && be32_cmp(cands[i], order_be) < 0) ? 1 : 0;
        if (valid) {
            if (!ref_found && ref_acc == retry_idx) {
                memcpy(ref_k, cands[i], 32U);
                ref_found = 1;
            }
            ref_acc++;
        }

        if (ct_acc != ref_acc) abort();
        if ((ct_found != 0ULL) != (ref_found != 0)) abort();
        if (memcmp(ct_k, ref_k, 32U) != 0) abort();
    }
}

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    if (size < 2U || size > 4096U) {
        return 0;
    }

    uint8_t fixed[98];
    memset(fixed, 0, sizeof(fixed));
    size_t copy_n = size < sizeof(fixed) ? size : sizeof(fixed);
    memcpy(fixed, data, copy_n);

    uint8_t flags = fixed[0];
    uint32_t retry_idx = (flags & 0x40U)
        ? (uint32_t)fixed[1]
        : (uint32_t)(fixed[1] % (MBCRYPTO_RFC6979_MAX_RETRIES + 2U));

    uint8_t secret32[32];
    uint8_t digest32[32];
    uint8_t order32[32];
    memcpy(secret32, fixed + 2U, 32U);
    memcpy(digest32, fixed + 34U, 32U);
    memcpy(order32, fixed + 66U, 32U);

    /* 50% allowlisted curve orders (secp256k1 / P-256), 50% fuzzed/mutated orders */
    uint8_t order_mode = flags & 0x07U;
    if (order_mode == 0U || order_mode == 1U) {
        memcpy(order32, SECP256K1_N, 32U);
    } else if (order_mode == 2U || order_mode == 3U) {
        memcpy(order32, P256_N, 32U);
    } else if (order_mode == 4U) {
        /* Mutate 1 bit of P256_N to probe near-allowlist chosen-order oracle (SF-01) */
        memcpy(order32, P256_N, 32U);
        order32[fixed[66] & 31U] ^= (uint8_t)(1U << (fixed[67] & 7U));
    } else if (order_mode == 5U) {
        /* Mutate 1 bit of SECP256K1_N */
        memcpy(order32, SECP256K1_N, 32U);
        order32[fixed[66] & 31U] ^= (uint8_t)(1U << (fixed[67] & 7U));
    }
    /* order_mode 6..7: completely fuzzed order32 from input bytes */

    /* Exercise direct CT candidate selection kernel */
    const uint8_t *tail = (size > sizeof(fixed)) ? (data + sizeof(fixed)) : NULL;
    size_t tail_len = (size > sizeof(fixed)) ? (size - sizeof(fixed)) : 0U;
    fuzz_select_candidate_kernel(order32, retry_idx, tail, tail_len);

    uint32_t domain = (flags & 0x08U)
        ? MBCRYPTO_DOMAIN_ECDSA_VAULT
        : MBCRYPTO_DOMAIN_GENERAL;
    uint32_t alloc_flags = (flags & 0x10U)
        ? MBCRYPTO_ALLOC_STRICT_GUARDED
        : MBCRYPTO_ALLOC_BEST_EFFORT;

    uint32_t baseline_active = mbcrypto_secret_arena_active_count();

    mbcrypto_handle_t sec_h = 0ULL;
    int mlocked = 0;
    mbcrypto_status_t st = mbcrypto_secret_alloc_domain(
        domain, 32U, alloc_flags, &sec_h, &mlocked);
    if (st.code != MBCRYPTO_OK || sec_h == 0ULL) {
        /* Only acceptable if strict mlock is denied by OS rlimit */
        if (alloc_flags != MBCRYPTO_ALLOC_BEST_EFFORT &&
            st.detail == MBCRYPTO_DETAIL_MLOCK_REQUIRED) {
            return 0;
        }
        abort();
    }

    if (mbcrypto_secret_load_domain(domain, sec_h, secret32, 32U).code != MBCRYPTO_OK) {
        abort();
    }

    mbcrypto_handle_t k_h = 0ULL;
    mbcrypto_status_t dst = mbcrypto_rfc6979_sha256_derive_k_domain(
        domain, sec_h, digest32, order32, retry_idx, alloc_flags, &k_h);

    int allowlisted = is_allowlisted_order(order32);
    int retry_ok = (retry_idx <= MBCRYPTO_RFC6979_MAX_RETRIES);
    int secret_ok = (!be32_is_zero(secret32) && be32_cmp(secret32, order32) < 0);

    if (!retry_ok) {
        if (dst.code != MBCRYPTO_ERR_OUT_OF_BOUNDS ||
            dst.detail != MBCRYPTO_DETAIL_RETRY_LIMIT ||
            k_h != 0ULL) {
            abort();
        }
    } else if (!allowlisted) {
        /* SF-01 hard oracle: ANY non-allowlisted order MUST be rejected! */
        if (dst.code != MBCRYPTO_ERR_INVALID_LEN ||
            dst.detail != MBCRYPTO_DETAIL_INVALID_ORDER ||
            k_h != 0ULL) {
            abort();
        }
    } else if (!secret_ok) {
        if (dst.code != MBCRYPTO_ERR_INVALID_LEN ||
            dst.detail != MBCRYPTO_DETAIL_INVALID_SECRET ||
            k_h != 0ULL) {
            abort();
        }
    } else {
        if (dst.code != MBCRYPTO_OK || k_h == 0ULL) {
            abort();
        }

        uint64_t k_limbs[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        uint8_t k_got[32], k_ref[32];
        if (mbcrypto_secret_read_u64_le4_domain(domain, k_h, k_limbs).code != MBCRYPTO_OK) {
            abort();
        }
        le4_to_be32(k_limbs, k_got);
        mbcrypto_wipe_u64_array(k_limbs, 4U);

        /* Range check: 1 <= k < order */
        if (be32_is_zero(k_got) || be32_cmp(k_got, order32) >= 0) {
            abort();
        }

        /* Independent OpenSSL RFC 6979 bit-for-bit parity */
        if (!ref_rfc6979_sha256(secret32, digest32, order32, retry_idx, k_ref)) {
            abort();
        }
        if (memcmp(k_got, k_ref, 32U) != 0) {
            abort();
        }

        if (mbcrypto_secret_wipe_free_domain(domain, k_h).code != MBCRYPTO_OK) {
            abort();
        }
        if (mbcrypto_secret_arena_slot_is_wiped_domain(domain, k_h) != 1) {
            abort();
        }
    }

    if (mbcrypto_secret_wipe_free_domain(domain, sec_h).code != MBCRYPTO_OK) {
        abort();
    }
    if (mbcrypto_secret_arena_slot_is_wiped_domain(domain, sec_h) != 1) {
        abort();
    }

    if (mbcrypto_secret_arena_active_count() != baseline_active) {
        abort();
    }
    return 0;
}
