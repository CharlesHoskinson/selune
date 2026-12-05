/*
 * Tribble — Selune Multi-Layer Continuous Fuzzing Stack
 * Target 1 (c_mbcrypto_stateful): Stateful libFuzzer + ASan/UBSan + OpenSSL
 * differential harness for libs/crypto_ffi/csrc/mbcrypto.c.
 *
 * Exercises a 16-handle secret table (GENERAL + ECDSA_VAULT domains),
 * 8-handle HMAC key table, and 4-slot scope table via a fuzzed opcode stream.
 *
 * Oracles:
 *  - Zero ASan/UBSan violations or leaks.
 *  - Bit-for-bit HMAC-SHA-256 parity against OpenSSL EVP_sha256() for both
 *    direct and scoped-slice APIs.
 *  - Exact secret readback and u64_le4 limb parity + explicit limb wipe.
 *  - Cross-domain, stale, zero, and forged handles are ALWAYS rejected.
 *  - OOB / wraparound slices and expired/forged scopes are ALWAYS rejected.
 *  - Per-iteration cleanup leaves active_count == 0, active_slots == 0,
 *    active_scopes == 0, and vault scratch wiped.
 */

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#include <openssl/evp.h>
#include <openssl/hmac.h>

#include "mbcrypto.h"

#define SEC_TABLE_SIZE   16U
#define HMAC_TABLE_SIZE   8U
#define SCOPE_TABLE_SIZE  4U
#define MAX_OPS_PER_RUN  64U

typedef struct {
    const uint8_t *data;
    size_t len;
    size_t pos;
} fuzz_reader_t;

static int reader_u8(fuzz_reader_t *c, uint8_t *out) {
    if (c->pos >= c->len) return 0;
    *out = c->data[c->pos++];
    return 1;
}

static int reader_u32(fuzz_reader_t *c, uint32_t *out) {
    if (c->len - c->pos < 4U) return 0;
    uint32_t v = ((uint32_t)c->data[c->pos + 0U]) |
                 ((uint32_t)c->data[c->pos + 1U] << 8) |
                 ((uint32_t)c->data[c->pos + 2U] << 16) |
                 ((uint32_t)c->data[c->pos + 3U] << 24);
    c->pos += 4U;
    *out = v;
    return 1;
}

static int reader_u64(fuzz_reader_t *c, uint64_t *out) {
    uint32_t lo = 0U, hi = 0U;
    if (!reader_u32(c, &lo) || !reader_u32(c, &hi)) return 0;
    *out = ((uint64_t)hi << 32) | (uint64_t)lo;
    return 1;
}

static size_t reader_take_bytes(fuzz_reader_t *c, uint8_t *dst, size_t max_len) {
    size_t avail = c->len - c->pos;
    size_t n = avail < max_len ? avail : max_len;
    if (n > 0U) {
        memcpy(dst, c->data + c->pos, n);
        c->pos += n;
    }
    return n;
}

typedef struct {
    mbcrypto_handle_t h;
    mbcrypto_handle_t stale_h;
    uint32_t domain;
    size_t len;
    uint8_t shadow[MBCRYPTO_SECRET_ARENA_MAX_LEN];
    int live;
    int loaded;
} sec_entry_t;

typedef struct {
    mbcrypto_handle_t h;
    mbcrypto_handle_t stale_h;
    size_t key_len;
    uint8_t key_shadow[128];
    int live;
} hmac_entry_t;

typedef struct {
    uint64_t id;
    uint64_t stale_id;
    int live;
} scope_entry_t;

static void openssl_hmac_sha256(
    const uint8_t *key, size_t key_len,
    const uint8_t *msg, size_t msg_len,
    uint8_t out32[32])
{
    static const uint8_t empty_byte = 0U;
    const uint8_t *kptr = (key_len > 0U && key != NULL) ? key : &empty_byte;
    const uint8_t *mptr = (msg_len > 0U && msg != NULL) ? msg : &empty_byte;
    unsigned int out_len = 0U;
    unsigned char *res = HMAC(
        EVP_sha256(),
        kptr,
        (int)key_len,
        mptr,
        msg_len,
        out32,
        &out_len);
    if (res == NULL || out_len != 32U) {
        abort();
    }
}

static uint32_t other_domain(uint32_t d) {
    return (d == MBCRYPTO_DOMAIN_GENERAL)
        ? MBCRYPTO_DOMAIN_ECDSA_VAULT
        : MBCRYPTO_DOMAIN_GENERAL;
}

static int is_live_secret_handle(const sec_entry_t tbl[SEC_TABLE_SIZE], mbcrypto_handle_t h) {
    for (uint32_t i = 0U; i < SEC_TABLE_SIZE; ++i) {
        if (tbl[i].live && tbl[i].h == h) return 1;
    }
    return 0;
}

static int is_live_hmac_handle(const hmac_entry_t tbl[HMAC_TABLE_SIZE], mbcrypto_handle_t h) {
    for (uint32_t i = 0U; i < HMAC_TABLE_SIZE; ++i) {
        if (tbl[i].live && tbl[i].h == h) return 1;
    }
    return 0;
}

static int is_live_scope(const scope_entry_t tbl[SCOPE_TABLE_SIZE], uint64_t id) {
    for (uint32_t i = 0U; i < SCOPE_TABLE_SIZE; ++i) {
        if (tbl[i].live && tbl[i].id == id) return 1;
    }
    return 0;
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

enum {
    OP_SECRET_ALLOC        = 0,
    OP_SECRET_LOAD         = 1,
    OP_SECRET_READ         = 2,
    OP_SECRET_CROSS_DOMAIN = 3,
    OP_SECRET_STALE_FORGED = 4,
    OP_SECRET_WIPE_FREE    = 5,
    OP_SECRET_WIPE_ALL     = 6,
    OP_HMAC_KEY_NEW        = 7,
    OP_HMAC_COMPUTE_DIFF   = 8,
    OP_HMAC_KEY_FREE       = 9,
    OP_SCOPE_ENTER         = 10,
    OP_SCOPE_EXIT          = 11,
    OP_HMAC_SLICE_DIFF     = 12,
    OP_CT_EQUAL_SLICE      = 13,
    OP_VAULT_SIGN_SCALAR   = 14,
    OP_COUNT               = 15
};

int LLVMFuzzerTestOneInput(const uint8_t *data, size_t size) {
    if (size == 0U || size > 4096U) {
        return 0;
    }

    fuzz_reader_t cur = { data, size, 0U };
    sec_entry_t secs[SEC_TABLE_SIZE];
    hmac_entry_t hmacs[HMAC_TABLE_SIZE];
    scope_entry_t scopes[SCOPE_TABLE_SIZE];

    memset(secs, 0, sizeof(secs));
    memset(hmacs, 0, sizeof(hmacs));
    memset(scopes, 0, sizeof(scopes));

    uint32_t ops = 0U;
    while (cur.pos < cur.len && ops < MAX_OPS_PER_RUN) {
        uint8_t op_raw = 0U;
        if (!reader_u8(&cur, &op_raw)) break;
        uint8_t op = (uint8_t)(op_raw % OP_COUNT);
        ops++;

        switch (op) {
        case OP_SECRET_ALLOC: {
            uint8_t slot_b = 0U, dom_b = 0U, len_b = 0U, flags_b = 0U;
            if (!reader_u8(&cur, &slot_b) || !reader_u8(&cur, &dom_b) ||
                !reader_u8(&cur, &len_b) || !reader_u8(&cur, &flags_b)) {
                break;
            }
            uint32_t idx = slot_b % SEC_TABLE_SIZE;
            if (secs[idx].live) {
                mbcrypto_status_t wst = mbcrypto_secret_wipe_free_domain(
                    secs[idx].domain, secs[idx].h);
                if (wst.code != MBCRYPTO_OK) abort();
                secs[idx].stale_h = secs[idx].h;
                secs[idx].h = 0ULL;
                secs[idx].live = 0;
                secs[idx].loaded = 0;
            }

            uint32_t domain;
            int valid_domain = 1;
            switch (dom_b & 3U) {
            case 0U: domain = MBCRYPTO_DOMAIN_GENERAL; break;
            case 1U: domain = MBCRYPTO_DOMAIN_ECDSA_VAULT; break;
            case 2U: domain = 0U; valid_domain = 0; break;
            default: domain = 3U; valid_domain = 0; break;
            }

            size_t req_len;
            switch (len_b & 7U) {
            case 0U: req_len = 0U; break;       /* invalid: too short */
            case 1U: req_len = 32U; break;      /* scalar size */
            case 2U: req_len = 256U; break;     /* max valid */
            case 3U: req_len = 257U; break;     /* invalid: too long */
            default: req_len = (size_t)len_b; break;
            }

            uint32_t alloc_flags;
            int valid_flags = 1;
            switch (flags_b & 3U) {
            case 0U: alloc_flags = MBCRYPTO_ALLOC_BEST_EFFORT; break;
            case 1U: alloc_flags = MBCRYPTO_ALLOC_REQUIRE_MLOCK; break;
            case 2U: alloc_flags = MBCRYPTO_ALLOC_STRICT_GUARDED; break;
            default: alloc_flags = 0x80U; valid_flags = 0; break;
            }

            mbcrypto_handle_t h = 0ULL;
            int mlocked = 0;
            mbcrypto_status_t st = mbcrypto_secret_alloc_domain(
                domain, req_len, alloc_flags, &h, &mlocked);

            if (!valid_domain) {
                if (st.code == MBCRYPTO_OK || h != 0ULL) abort();
            } else if (!valid_flags) {
                if (st.code == MBCRYPTO_OK || h != 0ULL) abort();
            } else if (req_len < MBCRYPTO_SECRET_ARENA_MIN_LEN ||
                       req_len > MBCRYPTO_SECRET_ARENA_MAX_LEN) {
                if (st.code != MBCRYPTO_ERR_INVALID_LEN || h != 0ULL) abort();
            } else if (st.code == MBCRYPTO_OK) {
                if (h == 0ULL) abort();
                uint32_t qlen = 0U;
                int qmlock = 0;
                mbcrypto_status_t qst = mbcrypto_secret_query_domain(
                    domain, h, &qlen, &qmlock);
                if (qst.code != MBCRYPTO_OK || qlen != req_len) abort();
                secs[idx].h = h;
                secs[idx].domain = domain;
                secs[idx].len = req_len;
                secs[idx].live = 1;
                secs[idx].loaded = 0;
                memset(secs[idx].shadow, 0, sizeof(secs[idx].shadow));
            } else {
                if (h != 0ULL) abort();
            }
            break;
        }

        case OP_SECRET_LOAD: {
            uint8_t slot_b = 0U, mode_b = 0U;
            if (!reader_u8(&cur, &slot_b) || !reader_u8(&cur, &mode_b)) break;
            uint32_t idx = slot_b % SEC_TABLE_SIZE;
            if (!secs[idx].live) break;

            uint8_t buf[MBCRYPTO_SECRET_ARENA_MAX_LEN];
            memset(buf, 0xA5, sizeof(buf));
            size_t send_len = secs[idx].len;
            if ((mode_b & 7U) == 0U) {
                /* Mismatched length must fail closed */
                send_len = (secs[idx].len == 1U) ? 2U : (secs[idx].len - 1U);
            }
            size_t got = reader_take_bytes(&cur, buf, send_len);
            if (got < send_len) {
                memset(buf + got, (int)(mode_b ^ 0x5AU), send_len - got);
            }
            mbcrypto_status_t st = mbcrypto_secret_load_domain(
                secs[idx].domain, secs[idx].h, buf, send_len);
            if (send_len != secs[idx].len) {
                if (st.code != MBCRYPTO_ERR_INVALID_LEN) abort();
            } else {
                if (st.code != MBCRYPTO_OK) abort();
                memcpy(secs[idx].shadow, buf, send_len);
                secs[idx].loaded = 1;
            }
            break;
        }

        case OP_SECRET_READ: {
            uint8_t slot_b = 0U, mode_b = 0U;
            if (!reader_u8(&cur, &slot_b) || !reader_u8(&cur, &mode_b)) break;
            uint32_t idx = slot_b % SEC_TABLE_SIZE;
            if (!secs[idx].live) break;

            uint8_t out[MBCRYPTO_SECRET_ARENA_MAX_LEN];
            memset(out, 0, sizeof(out));
            size_t req_len = secs[idx].len;
            if ((mode_b & 7U) == 0U) {
                req_len = (secs[idx].len == 1U) ? 2U : (secs[idx].len - 1U);
            }
            mbcrypto_status_t st = mbcrypto_secret_read_domain(
                secs[idx].domain, secs[idx].h, out, req_len);
            if (req_len != secs[idx].len) {
                if (st.code != MBCRYPTO_ERR_INVALID_LEN) abort();
            } else {
                if (st.code != MBCRYPTO_OK) abort();
                if (secs[idx].loaded && memcmp(out, secs[idx].shadow, req_len) != 0) {
                    abort();
                }
            }

            if (secs[idx].len == 32U && secs[idx].loaded) {
                uint64_t limbs[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
                uint64_t expected[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
                mbcrypto_status_t lst = mbcrypto_secret_read_u64_le4_domain(
                    secs[idx].domain, secs[idx].h, limbs);
                if (lst.code != MBCRYPTO_OK) abort();
                be32_to_le4(secs[idx].shadow, expected);
                if (memcmp(limbs, expected, sizeof(limbs)) != 0) abort();
                mbcrypto_wipe_u64_array(limbs, 4U);
                if ((limbs[0] | limbs[1] | limbs[2] | limbs[3]) != 0ULL) abort();
            }
            break;
        }

        case OP_SECRET_CROSS_DOMAIN: {
            uint8_t slot_b = 0U;
            if (!reader_u8(&cur, &slot_b)) break;
            uint32_t idx = slot_b % SEC_TABLE_SIZE;
            if (!secs[idx].live) break;

            uint32_t wrong_dom = other_domain(secs[idx].domain);
            uint8_t tmp[MBCRYPTO_SECRET_ARENA_MAX_LEN];
            memset(tmp, 0, sizeof(tmp));
            uint32_t qlen = 0U;
            int qmlock = 0;

            if (mbcrypto_secret_query_domain(wrong_dom, secs[idx].h, &qlen, &qmlock).code == MBCRYPTO_OK) {
                abort();
            }
            if (mbcrypto_secret_read_domain(wrong_dom, secs[idx].h, tmp, secs[idx].len).code == MBCRYPTO_OK) {
                abort();
            }
            if (mbcrypto_secret_load_domain(wrong_dom, secs[idx].h, tmp, secs[idx].len).code == MBCRYPTO_OK) {
                abort();
            }
            if (mbcrypto_secret_wipe_free_domain(wrong_dom, secs[idx].h).code == MBCRYPTO_OK) {
                abort();
            }
            /* Original handle MUST remain live and intact in its real domain. */
            if (mbcrypto_secret_query_domain(secs[idx].domain, secs[idx].h, &qlen, &qmlock).code != MBCRYPTO_OK) {
                abort();
            }
            break;
        }

        case OP_SECRET_STALE_FORGED: {
            uint8_t slot_b = 0U, kind_b = 0U;
            if (!reader_u8(&cur, &slot_b) || !reader_u8(&cur, &kind_b)) break;
            uint32_t idx = slot_b % SEC_TABLE_SIZE;
            mbcrypto_handle_t bad_h = 0ULL;
            if ((kind_b & 3U) == 0U) {
                bad_h = 0ULL;
            } else if ((kind_b & 3U) == 1U && secs[idx].stale_h != 0ULL) {
                bad_h = secs[idx].stale_h;
            } else {
                if (!reader_u64(&cur, &bad_h)) bad_h = 0xDEADBEEFCAFEBABEULL;
            }
            if (is_live_secret_handle(secs, bad_h)) break;

            uint8_t tmp[32];
            memset(tmp, 0, sizeof(tmp));
            uint32_t dom = (kind_b & 4U) ? MBCRYPTO_DOMAIN_ECDSA_VAULT : MBCRYPTO_DOMAIN_GENERAL;
            if (mbcrypto_secret_read_domain(dom, bad_h, tmp, 32U).code == MBCRYPTO_OK) abort();
            if (mbcrypto_secret_load_domain(dom, bad_h, tmp, 32U).code == MBCRYPTO_OK) abort();
            if (mbcrypto_secret_wipe_free_domain(dom, bad_h).code == MBCRYPTO_OK) abort();
            break;
        }

        case OP_SECRET_WIPE_FREE: {
            uint8_t slot_b = 0U;
            if (!reader_u8(&cur, &slot_b)) break;
            uint32_t idx = slot_b % SEC_TABLE_SIZE;
            if (!secs[idx].live) break;

            mbcrypto_handle_t old_h = secs[idx].h;
            uint32_t old_dom = secs[idx].domain;
            mbcrypto_status_t st = mbcrypto_secret_wipe_free_domain(old_dom, old_h);
            if (st.code != MBCRYPTO_OK) abort();
            if (mbcrypto_secret_arena_slot_is_wiped_domain(old_dom, old_h) != 1) abort();
            /* Double-free MUST fail closed */
            if (mbcrypto_secret_wipe_free_domain(old_dom, old_h).code == MBCRYPTO_OK) abort();

            secs[idx].stale_h = old_h;
            secs[idx].h = 0ULL;
            secs[idx].live = 0;
            secs[idx].loaded = 0;
            break;
        }

        case OP_SECRET_WIPE_ALL: {
            uint8_t mode_b = 0U;
            if (!reader_u8(&cur, &mode_b)) break;
            uint32_t which = mode_b % 3U;
            if (which == 0U) {
                uint32_t vault_before = mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT);
                if (mbcrypto_secret_wipe_all().code != MBCRYPTO_OK) abort();
                if (mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_GENERAL) != 0U) abort();
                /* Domain isolation: general wipe_all MUST NOT affect ECDSA_VAULT slots */
                if (mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) != vault_before) abort();
                for (uint32_t i = 0U; i < SEC_TABLE_SIZE; ++i) {
                    if (secs[i].live && secs[i].domain == MBCRYPTO_DOMAIN_GENERAL) {
                        secs[i].stale_h = secs[i].h;
                        secs[i].h = 0ULL;
                        secs[i].live = 0;
                        secs[i].loaded = 0;
                    }
                }
            } else if (which == 1U) {
                uint32_t gen_before = mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_GENERAL);
                if (mbcrypto_secret_wipe_all_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT).code != MBCRYPTO_OK) abort();
                if (mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_ECDSA_VAULT) != 0U) abort();
                /* Domain isolation: vault wipe_all MUST NOT affect GENERAL slots */
                if (mbcrypto_secret_arena_domain_active_count(MBCRYPTO_DOMAIN_GENERAL) != gen_before) abort();
                for (uint32_t i = 0U; i < SEC_TABLE_SIZE; ++i) {
                    if (secs[i].live && secs[i].domain == MBCRYPTO_DOMAIN_ECDSA_VAULT) {
                        secs[i].stale_h = secs[i].h;
                        secs[i].h = 0ULL;
                        secs[i].live = 0;
                        secs[i].loaded = 0;
                    }
                }
            } else {
                if (mbcrypto_secret_wipe_all_domain(MBCRYPTO_DOMAIN_GENERAL).code != MBCRYPTO_OK) abort();
                if (mbcrypto_secret_wipe_all_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT).code != MBCRYPTO_OK) abort();
                if (mbcrypto_secret_arena_active_count() != 0U) abort();
                for (uint32_t i = 0U; i < SEC_TABLE_SIZE; ++i) {
                    if (secs[i].live) {
                        secs[i].stale_h = secs[i].h;
                        secs[i].h = 0ULL;
                        secs[i].live = 0;
                        secs[i].loaded = 0;
                    }
                }
            }
            break;
        }

        case OP_HMAC_KEY_NEW: {
            uint8_t slot_b = 0U, klen_b = 0U;
            if (!reader_u8(&cur, &slot_b) || !reader_u8(&cur, &klen_b)) break;
            uint32_t idx = slot_b % HMAC_TABLE_SIZE;
            if (hmacs[idx].live) {
                if (mbcrypto_key_free(hmacs[idx].h).code != MBCRYPTO_OK) abort();
                hmacs[idx].stale_h = hmacs[idx].h;
                hmacs[idx].h = 0ULL;
                hmacs[idx].live = 0;
            }
            size_t klen = (size_t)(klen_b % 129U);
            uint8_t kbuf[128];
            size_t got = reader_take_bytes(&cur, kbuf, klen);
            if (got < klen) memset(kbuf + got, (int)(klen_b ^ 0x3CU), klen - got);

            mbcrypto_handle_t h = 0ULL;
            const uint8_t *kptr = (klen == 0U && (slot_b & 0x80U)) ? NULL : kbuf;
            mbcrypto_status_t st = mbcrypto_hmac_sha256_key_new(kptr, klen, &h);
            if (st.code == MBCRYPTO_OK) {
                if (h == 0ULL) abort();
                hmacs[idx].h = h;
                hmacs[idx].key_len = klen;
                if (klen > 0U) memcpy(hmacs[idx].key_shadow, kbuf, klen);
                hmacs[idx].live = 1;
            } else {
                if (h != 0ULL) abort();
            }
            break;
        }

        case OP_HMAC_COMPUTE_DIFF: {
            uint8_t slot_b = 0U, mlen_b = 0U;
            if (!reader_u8(&cur, &slot_b) || !reader_u8(&cur, &mlen_b)) break;
            uint32_t idx = slot_b % HMAC_TABLE_SIZE;
            size_t mlen = (size_t)mlen_b;
            uint8_t msg[256];
            size_t got = reader_take_bytes(&cur, msg, mlen);
            if (got < mlen) memset(msg + got, 0x42, mlen - got);

            uint8_t mac[32], ref[32];
            memset(mac, 0, sizeof(mac));
            memset(ref, 0, sizeof(ref));

            if (hmacs[idx].live) {
                const uint8_t *mptr = (mlen == 0U && (slot_b & 0x40U)) ? NULL : msg;
                mbcrypto_status_t st = mbcrypto_hmac_sha256(hmacs[idx].h, mptr, mlen, mac);
                if (st.code != MBCRYPTO_OK) abort();
                openssl_hmac_sha256(hmacs[idx].key_shadow, hmacs[idx].key_len, msg, mlen, ref);
                if (memcmp(mac, ref, 32U) != 0) abort();
                if (mbcrypto_ct_equal32(mac, ref) != 1) abort();
                ref[mlen & 31U] ^= 0x01U;
                if (mbcrypto_ct_equal32(mac, ref) != 0) abort();
            } else {
                mbcrypto_handle_t bad = hmacs[idx].stale_h;
                if (!is_live_hmac_handle(hmacs, bad)) {
                    if (mbcrypto_hmac_sha256(bad, msg, mlen, mac).code == MBCRYPTO_OK) abort();
                }
            }
            break;
        }

        case OP_HMAC_KEY_FREE: {
            uint8_t slot_b = 0U;
            if (!reader_u8(&cur, &slot_b)) break;
            uint32_t idx = slot_b % HMAC_TABLE_SIZE;
            if (!hmacs[idx].live) break;

            mbcrypto_handle_t old_h = hmacs[idx].h;
            if (mbcrypto_key_free(old_h).code != MBCRYPTO_OK) abort();
            if (mbcrypto_test_slot_is_zeroed(old_h) != 1) abort();
            if (mbcrypto_key_free(old_h).code == MBCRYPTO_OK) abort();
            hmacs[idx].stale_h = old_h;
            hmacs[idx].h = 0ULL;
            hmacs[idx].live = 0;
            break;
        }

        case OP_SCOPE_ENTER: {
            uint8_t slot_b = 0U;
            if (!reader_u8(&cur, &slot_b)) break;
            uint32_t idx = slot_b % SCOPE_TABLE_SIZE;

            int any_live = 0;
            for (uint32_t i = 0U; i < SCOPE_TABLE_SIZE; ++i) {
                if (scopes[i].live) {
                    if (slot_b & 0x80U) {
                        if (mbcrypto_scope_exit(scopes[i].id).code != MBCRYPTO_OK) abort();
                        scopes[i].stale_id = scopes[i].id;
                        scopes[i].id = 0ULL;
                        scopes[i].live = 0;
                    } else {
                        any_live = 1;
                    }
                }
            }

            uint64_t sid = 0ULL;
            mbcrypto_status_t st = mbcrypto_scope_enter(&sid);
            if (any_live) {
                /* SCR-016: reentrant scope entry on same thread MUST fail closed */
                if (st.code != MBCRYPTO_ERR_REENTRANT_CALL ||
                    st.detail != MBCRYPTO_DETAIL_REENTRY_DENIED ||
                    sid != 0ULL) {
                    abort();
                }
            } else {
                if (st.code != MBCRYPTO_OK || sid == 0ULL) abort();
                if (mbcrypto_scope_validate(sid).code != MBCRYPTO_OK) abort();
                scopes[idx].id = sid;
                scopes[idx].live = 1;
            }
            break;
        }

        case OP_SCOPE_EXIT: {
            uint8_t slot_b = 0U;
            if (!reader_u8(&cur, &slot_b)) break;
            uint32_t idx = slot_b % SCOPE_TABLE_SIZE;
            if (!scopes[idx].live) break;

            uint64_t old_id = scopes[idx].id;
            if (mbcrypto_scope_exit(old_id).code != MBCRYPTO_OK) abort();
            if (mbcrypto_scope_validate(old_id).code == MBCRYPTO_OK) abort();
            if (mbcrypto_scope_exit(old_id).code == MBCRYPTO_OK) abort();
            scopes[idx].stale_id = old_id;
            scopes[idx].id = 0ULL;
            scopes[idx].live = 0;
            break;
        }

        case OP_HMAC_SLICE_DIFF: {
            uint8_t hslot_b = 0U, sslot_b = 0U, total_b = 0U, off_b = 0U, len_b = 0U, mode_b = 0U;
            if (!reader_u8(&cur, &hslot_b) || !reader_u8(&cur, &sslot_b) ||
                !reader_u8(&cur, &total_b) || !reader_u8(&cur, &off_b) ||
                !reader_u8(&cur, &len_b) || !reader_u8(&cur, &mode_b)) {
                break;
            }
            uint32_t hidx = hslot_b % HMAC_TABLE_SIZE;
            uint32_t sidx = sslot_b % SCOPE_TABLE_SIZE;

            uint8_t backing[256];
            size_t total = (size_t)total_b;
            size_t got = reader_take_bytes(&cur, backing, total);
            if (got < total) memset(backing + got, 0x77, total - got);

            size_t offset = (size_t)off_b;
            size_t slen = (size_t)len_b;
            if ((mode_b & 7U) == 1U) {
                /* Overflow probe: offset + len wraps size_t */
                offset = SIZE_MAX - 3U;
                slen = 8U;
            } else if ((mode_b & 7U) == 2U && total > 0U) {
                /* Valid in-bounds slice */
                offset = off_b % (total + 1U);
                slen = len_b % (total - offset + 1U);
            }

            uint64_t sid = scopes[sidx].live ? scopes[sidx].id : scopes[sidx].stale_id;
            int scope_ok = is_live_scope(scopes, sid);
            int key_ok = hmacs[hidx].live;
            int bounds_ok = (offset <= total && slen <= total - offset);

            uint8_t mac[32], ref[32];
            memset(mac, 0, sizeof(mac));
            mbcrypto_status_t st = mbcrypto_hmac_sha256_slice(
                key_ok ? hmacs[hidx].h : hmacs[hidx].stale_h,
                sid, backing, total, offset, slen, mac);

            if (scope_ok && key_ok && bounds_ok) {
                if (st.code != MBCRYPTO_OK) abort();
                openssl_hmac_sha256(
                    hmacs[hidx].key_shadow, hmacs[hidx].key_len,
                    backing + offset, slen, ref);
                if (memcmp(mac, ref, 32U) != 0) abort();
            } else {
                if (st.code == MBCRYPTO_OK) abort();
            }
            break;
        }

        case OP_CT_EQUAL_SLICE: {
            uint8_t sslot_b = 0U, total_b = 0U, off_b = 0U, len_b = 0U, mode_b = 0U;
            if (!reader_u8(&cur, &sslot_b) || !reader_u8(&cur, &total_b) ||
                !reader_u8(&cur, &off_b) || !reader_u8(&cur, &len_b) ||
                !reader_u8(&cur, &mode_b)) {
                break;
            }
            uint32_t sidx = sslot_b % SCOPE_TABLE_SIZE;
            uint8_t backing[256], other[256];
            size_t total = (size_t)total_b;
            size_t got = reader_take_bytes(&cur, backing, total);
            if (got < total) memset(backing + got, 0x33, total - got);

            size_t offset = (size_t)off_b;
            size_t slen = (size_t)len_b;
            if ((mode_b & 3U) != 0U && total > 0U) {
                offset = off_b % (total + 1U);
                slen = len_b % (total - offset + 1U);
            }
            size_t other_len = (mode_b & 4U) ? slen : (size_t)(len_b ^ 1U);
            if (other_len > sizeof(other)) other_len = sizeof(other);
            if (offset <= total && slen <= total - offset && other_len == slen) {
                if (slen > 0U) memcpy(other, backing + offset, slen);
                if ((mode_b & 8U) && slen > 0U) other[slen - 1U] ^= 0x01U;
            } else {
                memset(other, 0x99, other_len);
            }

            uint64_t sid = scopes[sidx].live ? scopes[sidx].id : scopes[sidx].stale_id;
            int scope_ok = is_live_scope(scopes, sid);
            int bounds_ok = (offset <= total && slen <= total - offset);
            int eq = -1;
            mbcrypto_status_t st = mbcrypto_ct_equal_slice(
                sid, backing, total, offset, slen, other, other_len, &eq);

            if (scope_ok && bounds_ok) {
                if (st.code != MBCRYPTO_OK) abort();
                int expected = (slen == other_len &&
                    (slen == 0U || memcmp(backing + offset, other, slen) == 0)) ? 1 : 0;
                if (eq != expected) abort();
            } else {
                if (st.code == MBCRYPTO_OK) abort();
            }
            break;
        }

        case OP_VAULT_SIGN_SCALAR: {
            uint8_t slot_b = 0U, curve_b = 0U, retry_b = 0U, low_s_b = 0U;
            if (!reader_u8(&cur, &slot_b) || !reader_u8(&cur, &curve_b) ||
                !reader_u8(&cur, &retry_b) || !reader_u8(&cur, &low_s_b)) {
                break;
            }
            uint32_t idx = slot_b % SEC_TABLE_SIZE;
            if (!secs[idx].live) break;

            uint8_t r_be[32], dig[32], out_s[32];
            memset(r_be, 0x11, sizeof(r_be));
            memset(dig, 0x22, sizeof(dig));
            memset(out_s, 0, sizeof(out_s));
            reader_take_bytes(&cur, r_be, 32U);
            reader_take_bytes(&cur, dig, 32U);

            uint32_t curve_id = (curve_b % 3U); /* 0=invalid, 1=secp256k1, 2=p256 */
            int was_high_s = 0;
            mbcrypto_status_t st = sf_ecdsa_vault_sign_s_rfc6979_ct(
                secs[idx].domain,
                curve_id,
                secs[idx].h,
                r_be,
                dig,
                (uint32_t)(retry_b % 20U),
                (low_s_b & 1U) ? 1 : 0,
                out_s,
                &was_high_s);

            if (curve_id == 0U && st.code == MBCRYPTO_OK) abort();
            if (mbcrypto_test_vault_scratch_all_wiped() != 1) abort();
            break;
        }

        default:
            break;
        }
    }

    /* Deterministic per-iteration teardown */
    for (uint32_t i = 0U; i < HMAC_TABLE_SIZE; ++i) {
        if (hmacs[i].live) {
            if (mbcrypto_key_free(hmacs[i].h).code != MBCRYPTO_OK) abort();
        }
    }
    for (uint32_t i = 0U; i < SCOPE_TABLE_SIZE; ++i) {
        if (scopes[i].live) {
            if (mbcrypto_scope_exit(scopes[i].id).code != MBCRYPTO_OK) abort();
        }
    }
    if (mbcrypto_secret_wipe_all_domain(MBCRYPTO_DOMAIN_GENERAL).code != MBCRYPTO_OK) abort();
    if (mbcrypto_secret_wipe_all_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT).code != MBCRYPTO_OK) abort();

    if (mbcrypto_secret_arena_active_count() != 0U) abort();
    if (mbcrypto_active_slots_count() != 0U) abort();
    if (mbcrypto_active_scopes_count() != 0U) abort();
    if (mbcrypto_test_vault_scratch_all_wiped() != 1) abort();

    return 0;
}
