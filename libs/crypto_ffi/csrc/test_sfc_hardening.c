/*
 * Silverfire v0.4.0 Native C Hardening & Negative-Control Suite
 * Covers SFC-023 (portable helper correctness + workspace wipe),
 *        SFC-025 (ARM64 FEAT_DIT single-cache + fail-closed before secret loads),
 *        SFC-026 (async signal masking + live SIGUSR1 post-wipe deferral).
 *
 * Strictly compiled with -DSFJ_TEST_HOOKS=1 -DMBCRYPTO_TEST_HOOKS=1 (NEVER
 * linked into release binaries; release builds reject these macros via #error).
 */

#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif

#include <assert.h>
#include <errno.h>
#include <pthread.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/wait.h>
#include <unistd.h>

#include "mbcrypto.h"
#include "sf_jasmin_abi.h"

/* External bridge + test-hook declarations (from sf_jasmin_dispatch.c / sf_jasmin_ct_bridge.c). */
extern SFJ_HIDDEN int32_t sfj_vault_ct_available(void);
extern SFJ_HIDDEN int32_t sfj_vault_last_dit_posture(void);
extern SFJ_HIDDEN int32_t sfj_vault_sign_core_ct(
    uint32_t curve_id,
    uint64_t out_r[4],
    uint64_t out_s[4],
    const uint64_t d[4],
    const uint64_t k[4],
    const uint64_t z[4]);
extern SFJ_HIDDEN int32_t sfj_vault_scalar_mul_base_ct(
    uint32_t curve_id,
    uint64_t out_x[4],
    uint64_t out_y[4],
    const uint64_t k[4]);
#if defined(__aarch64__)
extern SFJ_HIDDEN const uint64_t sfj_k1_ct_comb_table[];
extern SFJ_HIDDEN uint64_t sfj_k1_scalar_mul_base_ct_arm(
    uint64_t out_xy[8], const uint64_t k_in[4], const uint64_t *comb_tbl);
extern SFJ_HIDDEN uint64_t sfj_k1_sign_core_ct_arm(
    uint64_t out_rs[8], const uint64_t d_in[4], const uint64_t k_in[4],
    const uint64_t z_in[4], const uint64_t *comb_tbl);
extern SFJ_HIDDEN void sfj_p256_scalar_mul_base_ct_arm(
    uint64_t out_x[4], uint64_t out_y[4], const uint64_t k[4]);
extern SFJ_HIDDEN int32_t sfj_p256_sign_core_ct_arm(
    uint64_t out_r[4], uint64_t out_s[4], const uint64_t k[4],
    const uint64_t d[4], const uint64_t z[4]);
#endif

#ifdef SFJ_TEST_HOOKS
extern SFJ_HIDDEN void sfj_test_set_arm_dit_override(int override_val);
extern SFJ_HIDDEN void sfj_test_set_arm_dit_readback_override(int mode);
extern SFJ_HIDDEN uint64_t sfj_test_get_hwcap_query_count(void);
extern SFJ_HIDDEN void sfj_test_reset_dit_counters(void);
extern SFJ_HIDDEN uint64_t sfj_test_get_dit_enter_count(void);
extern SFJ_HIDDEN uint64_t sfj_test_get_dit_leave_count(void);
extern SFJ_HIDDEN void sfj_test_set_fail_sigmask_enter(int fail);
typedef void (*sfj_test_midsign_hook_fn)(const sfj_arm64_sign_ws_t *ws, void *ctx);
extern SFJ_HIDDEN void sfj_test_set_midsign_hook(sfj_test_midsign_hook_fn fn, void *ctx);
#endif
#ifdef MBCRYPTO_TEST_HOOKS
extern void mbcrypto_test_set_midsign_hook(mbcrypto_hook_fn fn, void *ctx);
#endif

static int g_pass = 0;
static int g_fail = 0;

#define CHECK(cond, msg)                                                      \
    do {                                                                      \
        if (cond) {                                                           \
            g_pass++;                                                         \
        } else {                                                              \
            g_fail++;                                                         \
            fprintf(stderr, "FAIL [%s:%d]: %s\n", __FILE__, __LINE__, (msg)); \
        }                                                                     \
    } while (0)

/* =========================================================================
 * SFC-023: Portable SHA-256 & CIOS Montgomery Helper Verification
 * ========================================================================= */

static void sha256_be32_to_bytes(const uint32_t st[8], uint8_t out[32])
{
    for (size_t i = 0U; i < 8U; ++i) {
        out[i * 4U + 0U] = (uint8_t)(st[i] >> 24);
        out[i * 4U + 1U] = (uint8_t)(st[i] >> 16);
        out[i * 4U + 2U] = (uint8_t)(st[i] >> 8);
        out[i * 4U + 3U] = (uint8_t)(st[i]);
    }
}

static void sha256_oneshot_via_ws(const uint8_t *msg, size_t len, uint8_t out[32])
{
    uint32_t st[8] = {
        0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU,
        0x510e527fU, 0x9b05688cU, 0x1f83d9abU, 0x5be0cd19U
    };
    uint32_t w[64];
    uint8_t block[64];
    size_t off = 0U;

    while (len - off >= 64U) {
        memset(w, 0xA5, sizeof(w));
        mbcrypto_sha256_compress_sw_ws(st, msg + off, w);
        uint32_t w_or = 0U;
        for (size_t i = 0U; i < 64U; ++i) {
            w_or |= w[i];
        }
        CHECK(w_or == 0U, "SFC-023: sha256_compress_sw_ws wipes all 64 workspace words");
        off += 64U;
    }

    size_t rem = len - off;
    memset(block, 0, sizeof(block));
    if (rem > 0U) {
        memcpy(block, msg + off, rem);
    }
    block[rem] = 0x80U;
    if (rem >= 56U) {
        memset(w, 0x5A, sizeof(w));
        mbcrypto_sha256_compress_sw_ws(st, block, w);
        uint32_t w_or = 0U;
        for (size_t i = 0U; i < 64U; ++i) {
            w_or |= w[i];
        }
        CHECK(w_or == 0U, "SFC-023: sha256_compress_sw_ws wipes workspace on pad block 1");
        memset(block, 0, sizeof(block));
    }
    uint64_t bit_len = (uint64_t)len * 8ULL;
    for (size_t i = 0U; i < 8U; ++i) {
        block[56U + i] = (uint8_t)(bit_len >> (56U - i * 8U));
    }
    memset(w, 0xCC, sizeof(w));
    mbcrypto_sha256_compress_sw_ws(st, block, w);
    uint32_t w_or = 0U;
    for (size_t i = 0U; i < 64U; ++i) {
        w_or |= w[i];
    }
    CHECK(w_or == 0U, "SFC-023: sha256_compress_sw_ws wipes workspace on final block");
    sha256_be32_to_bytes(st, out);
}

static void test_sfc023_portable_helpers(void)
{
    /* FIPS 180-4 SHA-256 KATs */
    static const uint8_t kat_empty[32] = {
        0xe3,0xb0,0xc4,0x42,0x98,0xfc,0x1c,0x14,0x9a,0xfb,0xf4,0xc8,0x99,0x6f,0xb9,0x24,
        0x27,0xae,0x41,0xe4,0x64,0x9b,0x93,0x4c,0xa4,0x95,0x99,0x1b,0x78,0x52,0xb8,0x55
    };
    static const uint8_t kat_abc[32] = {
        0xba,0x78,0x16,0xbf,0x8f,0x01,0xcf,0xea,0x41,0x41,0x40,0xde,0x5d,0xae,0x22,0x23,
        0xb0,0x03,0x61,0xa3,0x96,0x17,0x7a,0x9c,0xb4,0x10,0xff,0x61,0xf2,0x00,0x15,0xad
    };
    static const uint8_t kat_2blk[32] = {
        0x24,0x8d,0x6a,0x61,0xd2,0x06,0x38,0xb8,0xe5,0xc0,0x26,0x93,0x0c,0x3e,0x60,0x39,
        0xa3,0x3c,0xe4,0x59,0x64,0xff,0x21,0x67,0xf6,0xec,0xed,0xd4,0x19,0xdb,0x06,0xc1
    };

    uint8_t digest[32];
    sha256_oneshot_via_ws((const uint8_t *)"", 0U, digest);
    CHECK(memcmp(digest, kat_empty, 32U) == 0, "SFC-023: SHA-256(\"\") KAT via sw_ws");

    sha256_oneshot_via_ws((const uint8_t *)"abc", 3U, digest);
    CHECK(memcmp(digest, kat_abc, 32U) == 0, "SFC-023: SHA-256(\"abc\") KAT via sw_ws");

    const char *s2 = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq";
    sha256_oneshot_via_ws((const uint8_t *)s2, strlen(s2), digest);
    CHECK(memcmp(digest, kat_2blk, 32U) == 0, "SFC-023: SHA-256 2-block KAT via sw_ws");

    /* CIOS Montgomery multiplication KATs & edge cases for secp256k1 & P-256 orders */
    static const uint64_t k1_n[4] = {
        0xBFD25E8CD0364141ULL, 0xBAAEDCE6AF48A03BULL,
        0xFFFFFFFFFFFFFFFEULL, 0xFFFFFFFFFFFFFFFFULL
    };
    static const uint64_t k1_r[4] = {
        0x402DA1732FC9BEBFULL, 0x4551231950B75FC4ULL,
        0x0000000000000001ULL, 0x0000000000000000ULL
    };
    static const uint64_t k1_r2[4] = {
        0x896CF21467D7D140ULL, 0x741496C20E7CF878ULL,
        0xE697F5E45BCD07C6ULL, 0x9D671CD581C69BC5ULL
    };
    static const uint64_t k1_n0 = 0x4B0DFF665588B13FULL;

    static const uint64_t p256_n[4] = {
        0xF3B9CAC2FC632551ULL, 0xBCE6FAADA7179E84ULL,
        0xFFFFFFFFFFFFFFFFULL, 0xFFFFFFFF00000000ULL
    };
    static const uint64_t p256_r[4] = {
        0x0C46353D039CDAAFULL, 0x4319055258E8617BULL,
        0x0000000000000000ULL, 0x00000000FFFFFFFFULL
    };
    static const uint64_t p256_r2[4] = {
        0x83244C95BE79EEA2ULL, 0x4699799C49BD6FA6ULL,
        0x2845B2392B6BEC59ULL, 0x66E12D94F3D95620ULL
    };
    static const uint64_t p256_n0 = 0xCCD1C8AAEE00BC4FULL;

    static const uint64_t one[4] = { 1ULL, 0ULL, 0ULL, 0ULL };
    uint64_t out[4], tmp[4], t[5], diff[4];

    /* Check 1 * R^2 * R^-1 == R mod n and (-1)*(-1) == 1 mod n (exercises carry/sub paths) */
    const uint64_t *mods[2] = { k1_n, p256_n };
    const uint64_t *rs[2]   = { k1_r, p256_r };
    const uint64_t *r2s[2]  = { k1_r2, p256_r2 };
    const uint64_t n0s[2]   = { k1_n0, p256_n0 };

    for (int ci = 0; ci < 2; ++ci) {
        uint64_t n_minus_1[4] = {
            mods[ci][0] - 1ULL, mods[ci][1], mods[ci][2], mods[ci][3]
        };

        memset(t, 0x77, sizeof(t));
        memset(diff, 0x00, sizeof(diff));
        mbcrypto_ct_mont_mul_mod_u256_ws(out, one, r2s[ci], mods[ci], n0s[ci], t, diff);
        CHECK(memcmp(out, rs[ci], 32U) == 0, "SFC-023: mont_mul(1, R^2) == R mod n");
        CHECK((t[0] | t[1] | t[2] | t[3] | t[4]) == 0ULL,
              "SFC-023: mont_mul wipes all 5 workspace t limbs");
        CHECK((diff[0] | diff[1] | diff[2] | diff[3]) == 0ULL,
              "SFC-023: mont_mul leaves diff workspace clean");

        /* (n-1) -> Montgomery form, square in-place (aliasing out == a == b), convert back -> 1 */
        mbcrypto_ct_mont_mul_mod_u256_ws(tmp, n_minus_1, r2s[ci], mods[ci], n0s[ci], t, diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(tmp, tmp, tmp, mods[ci], n0s[ci], t, diff);
        mbcrypto_ct_mont_mul_mod_u256_ws(out, tmp, one, mods[ci], n0s[ci], t, diff);
        CHECK(memcmp(out, one, 32U) == 0,
              "SFC-023: mont_mul((n-1), (n-1)) == 1 mod n with out==a==b aliasing");
        CHECK((t[0] | t[1] | t[2] | t[3] | t[4]) == 0ULL,
              "SFC-023: mont_mul wipes t after aliasing square");

        /* Associativity & commutativity across 32 deterministic triples */
        uint64_t seed = 0x9e3779b97f4a7c15ULL ^ (uint64_t)(ci + 1);
        for (int iter = 0; iter < 32; ++iter) {
            uint64_t a[4], b[4], c[4], am[4], bm[4], cm[4], ab[4], bc[4], lhs[4], rhs[4];
            for (int j = 0; j < 4; ++j) {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; a[j] = seed;
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; b[j] = seed;
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17; c[j] = seed;
            }
            /* Keep strictly < mod */
            a[3] &= 0x7FFFFFFFULL;
            b[3] &= 0x7FFFFFFFULL;
            c[3] &= 0x7FFFFFFFULL;
            mbcrypto_ct_mont_mul_mod_u256_ws(am, a, r2s[ci], mods[ci], n0s[ci], t, diff);
            mbcrypto_ct_mont_mul_mod_u256_ws(bm, b, r2s[ci], mods[ci], n0s[ci], t, diff);
            mbcrypto_ct_mont_mul_mod_u256_ws(cm, c, r2s[ci], mods[ci], n0s[ci], t, diff);
            mbcrypto_ct_mont_mul_mod_u256_ws(ab, am, bm, mods[ci], n0s[ci], t, diff);
            mbcrypto_ct_mont_mul_mod_u256_ws(lhs, ab, cm, mods[ci], n0s[ci], t, diff);
            mbcrypto_ct_mont_mul_mod_u256_ws(bc, bm, cm, mods[ci], n0s[ci], t, diff);
            mbcrypto_ct_mont_mul_mod_u256_ws(rhs, am, bc, mods[ci], n0s[ci], t, diff);
            CHECK(memcmp(lhs, rhs, 32U) == 0, "SFC-023: mont_mul associativity (a*b)*c == a*(b*c)");
        }
    }
}

/* =========================================================================
 * Shared RFC 6979 Appendix A.2.5 KAT vectors & locked workspace helpers
 * ========================================================================= */

static const uint64_t KAT_D[4] = {
    0x7b8a622b120f6721ULL, 0x4e50c3db36e89b12ULL,
    0x6b5c215767b1d693ULL, 0xc9afa9d845ba7516ULL
};
static const uint64_t KAT_Z[4] = {
    0x62113d8a62add1bfULL, 0x1a831d0268e98915ULL,
    0xe2ade1d694f41fc7ULL, 0xaf2bdbe1aa9b6ec1ULL
};
static const uint64_t KAT_K[4] = {
    0x4d6129493d8aad60ULL, 0x3b17aa873382b0f2ULL,
    0x086538398355dd4cULL, 0xa6e3c57dd01abe90ULL
};
static const uint64_t KAT_K1_R[4] = {
    0x6d970889fcd7a6c8ULL, 0x783b870845fb8aadULL,
    0x503a26ce83cc165cULL, 0x432310e32cb80eb6ULL
};
static const uint64_t KAT_K1_S[4] = {
    0x056ce89b02bfab69ULL, 0xa6e05074d85863d4ULL,
    0x74a6305d93ed071cULL, 0x530128b6b81c5488ULL
};
static const uint64_t KAT_P256_R[4] = {
    0xc34d0ea84eaf3716ULL, 0x9d2c877b56aaf991ULL,
    0x1140dd9cd45e81d6ULL, 0xefd48b2aacb6a8fdULL
};
static const uint64_t KAT_P256_S[4] = {
    0x4dc4ab2f843acda8ULL, 0xf3e900dbb9aff406ULL,
    0xd436c7a1b6e29f65ULL, 0xf7cb1c942d657c41ULL
};

static size_t count_nonzero_bytes(const void *ptr, size_t len)
{
    const volatile uint8_t *p = (const volatile uint8_t *)ptr;
    size_t nz = 0U;
    for (size_t i = 0U; i < len; ++i) {
        if (p[i] != 0U) {
            nz++;
        }
    }
    return nz;
}

static void fill_canary_u64(uint64_t p[4], uint64_t tag)
{
    for (size_t i = 0U; i < 4U; ++i) {
        p[i] = tag ^ (0x1111111111111111ULL * (uint64_t)(i + 1U));
    }
}

/* =========================================================================
 * SFC-025: ARM64 FEAT_DIT Single-Cache & Fail-Closed Before Secret Loads
 * ========================================================================= */

#if defined(__aarch64__) && defined(SFJ_TEST_HOOKS)
static void test_sfc025_feat_dit_fail_closed(sfj_arm64_sign_ws_t *ws, void *prot_none_page)
{
    const uint64_t *trap_d = (const uint64_t *)prot_none_page;
    const uint64_t *trap_k = (const uint64_t *)((const uint8_t *)prot_none_page + 64U);
    const uint64_t *trap_z = (const uint64_t *)((const uint8_t *)prot_none_page + 128U);
    uint64_t r[4], s[4];

    /* 1. HWCAP_DIT is queried once via getauxval(AT_HWCAP) and cached thereafter. */
    int has_dit = sfj_cpu_has_arm_dit();
    CHECK(has_dit == 1, "SFC-025: ARM64 host exposes HWCAP_DIT");
    uint64_t q1 = sfj_test_get_hwcap_query_count();
    for (int i = 0; i < 16; ++i) {
        CHECK(sfj_cpu_has_arm_dit() == 1, "SFC-025: cached sfj_cpu_has_arm_dit == 1");
    }
    uint64_t q2 = sfj_test_get_hwcap_query_count();
    CHECK(q1 <= 1ULL && q2 == q1,
          "SFC-025: getauxval(AT_HWCAP) cached once across repeated capability queries");

    /* 2. Positive baseline: KAT parity with DIT=ENFORCED and exact prior restore. */
    sfj_test_reset_dit_counters();
    CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws) == SFJ_OK,
          "SFC-025: baseline K1 sign succeeds with FEAT_DIT active");
    CHECK(memcmp(r, KAT_K1_R, 32U) == 0 && memcmp(s, KAT_K1_S, 32U) == 0,
          "SFC-025: baseline K1 RFC 6979 KAT parity");
    CHECK(sfj_vault_last_dit_posture() == SFJ_DIT_ENFORCED,
          "SFC-025: baseline posture == SFJ_DIT_ENFORCED");
    CHECK(sfj_arm_dit_is_active() == 0, "SFC-025: baseline restored PSTATE.DIT=0");
    CHECK(sfj_test_get_dit_enter_count() == 1ULL && sfj_test_get_dit_leave_count() == 1ULL,
          "SFC-025: baseline single-outer DIT frame (1 enter, 1 leave)");

    /* 3. Negative control A: Masked HWCAP_DIT == 0 with PROT_NONE secret pointers.
     *    Any attempt to load d/k/z before aborting raises SIGSEGV from hardware MMU. */
    sfj_test_set_arm_dit_override(0);
    sfj_test_reset_dit_counters();
    CHECK(sfj_cpu_has_arm_dit() == 0, "SFC-025 neg-A: masked HWCAP_DIT reports 0");
    CHECK(sfj_vault_ct_available() == 0, "SFC-025 neg-A: vault CT unavailable");
    CHECK(sfj_arm_dit_enter() == 0ULL, "SFC-025 neg-A: dit_enter returns 0 without MSR");

    fill_canary_u64(r, 0xdeadbeefcafebabeULL);
    fill_canary_u64(s, 0xfeedface0badc0deULL);
    CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, trap_d, trap_k, trap_z, ws) == -1,
          "SFC-025 neg-A: K1 sign aborts with typed -1 before touching PROT_NONE secrets");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "SFC-025 neg-A: K1 outputs zeroed (zero signature emitted)");
    CHECK(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE,
          "SFC-025 neg-A: K1 posture == SFJ_DIT_UNAVAILABLE");

    fill_canary_u64(r, 0xdeadbeef12345678ULL);
    fill_canary_u64(s, 0xfeedface87654321ULL);
    CHECK(sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, r, s, trap_d, trap_k, trap_z, ws) == -1,
          "SFC-025 neg-A: P-256 sign aborts with typed -1 before touching PROT_NONE secrets");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "SFC-025 neg-A: P-256 outputs zeroed");
    CHECK(sfj_vault_scalar_mul_base_ct_ws(SFJ_K1_ECDSA, r, s, trap_k, ws) == -1,
          "SFC-025 neg-A: scalar_mul_base aborts with typed -1 before touching PROT_NONE k");
    CHECK(sfj_test_get_dit_enter_count() == 0ULL && sfj_test_get_dit_leave_count() == 0ULL,
          "SFC-025 neg-A: zero DIT transitions executed when HWCAP_DIT masked");
    sfj_test_set_arm_dit_override(-1);

    /* 4. Negative control B: HWCAP_DIT == 1, but post-set MRS DIT readback != 1
     *    inside sfj_arm_dit_enter (mode=0) with PROT_NONE secret pointers. */
    sfj_test_set_arm_dit_readback_override(0);
    sfj_test_reset_dit_counters();
    CHECK(sfj_cpu_has_arm_dit() == 1, "SFC-025 neg-B: HWCAP_DIT remains 1");
    CHECK(sfj_arm_dit_enter() == 0ULL,
          "SFC-025 neg-B: dit_enter returns 0ULL when MRS DIT readback != 1");

    fill_canary_u64(r, 0xaaaa5555aaaa5555ULL);
    fill_canary_u64(s, 0x5555aaaa5555aaaaULL);
    CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, trap_d, trap_k, trap_z, ws) == SFJ_ERROR,
          "SFC-025 neg-B: K1 sign aborts with SFJ_ERROR on failed enter readback before PROT_NONE secret loads");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "SFC-025 neg-B: K1 outputs zeroed");
    CHECK(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE,
          "SFC-025 neg-B: posture == SFJ_DIT_UNAVAILABLE");
    CHECK(count_nonzero_bytes(ws, sizeof(*ws)) == 0U,
          "SFC-025 neg-B: workspace remains all-zero");

    fill_canary_u64(r, 0x1111222233334444ULL);
    fill_canary_u64(s, 0x5555666677778888ULL);
    CHECK(sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, r, s, trap_d, trap_k, trap_z, ws) == SFJ_ERROR,
          "SFC-025 neg-B: P-256 sign aborts with SFJ_ERROR on failed enter readback before PROT_NONE secret loads");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "SFC-025 neg-B: P-256 outputs zeroed");

    fill_canary_u64(r, 0x9999aaaabbbbccccULL);
    fill_canary_u64(s, 0xddddeeeeffff0000ULL);
    CHECK(sfj_vault_scalar_mul_base_ct_ws(SFJ_P256_ECDSA, r, s, trap_k, ws) == SFJ_ERROR,
          "SFC-025 neg-B: scalar_mul_base aborts with SFJ_ERROR on failed enter readback before PROT_NONE k");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "SFC-025 neg-B: scalar_mul_base outputs zeroed");

    sfj_test_set_arm_dit_readback_override(-1);
    CHECK(sfj_arm_dit_is_active() == 0,
          "SFC-025 neg-B: hardware PSTATE.DIT cleanly restored to 0 after failed enter readback");

    /* 5. Negative control C: dit_enter succeeds (acquired token), then bridge
     *    dit_before readback returns 0 (mode=1) with PROT_NONE secret pointers. */
    sfj_test_set_arm_dit_readback_override(1);
    sfj_test_reset_dit_counters();
    fill_canary_u64(r, 0x0f0f0f0f0f0f0f0fULL);
    fill_canary_u64(s, 0xf0f0f0f0f0f0f0f0ULL);
    CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, trap_d, trap_k, trap_z, ws) == SFJ_ERROR,
          "SFC-025 neg-C: bridge dit_before failure aborts with SFJ_ERROR before PROT_NONE secret loads");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "SFC-025 neg-C: outputs zeroed");
    CHECK(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE,
          "SFC-025 neg-C: posture == SFJ_DIT_UNAVAILABLE");
    CHECK(sfj_test_get_dit_enter_count() == 1ULL && sfj_test_get_dit_leave_count() == 1ULL,
          "SFC-025 neg-C: acquired DIT token restored via sfj_arm_dit_leave on !dit_before error exit");
    sfj_test_set_arm_dit_readback_override(-1);
    CHECK(sfj_arm_dit_is_active() == 0,
          "SFC-025 neg-C: hardware PSTATE.DIT restored to 0");

    /* 6. Negative control D: post-secret dit_after readback returns 0 (mode=2).
     *    Outputs must be scrubbed and SFJ_ERROR returned. */
    sfj_test_set_arm_dit_readback_override(2);
    sfj_test_reset_dit_counters();
    CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws) == SFJ_ERROR,
          "SFC-025 neg-D: post-secret dit_after failure returns SFJ_ERROR");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "SFC-025 neg-D: outputs scrubbed to zero on dit_after failure");
    CHECK(sfj_vault_last_dit_posture() == SFJ_DIT_UNAVAILABLE,
          "SFC-025 neg-D: posture == SFJ_DIT_UNAVAILABLE");
    CHECK(count_nonzero_bytes(ws, sizeof(*ws)) == 0U,
          "SFC-025 neg-D: workspace wiped to all-zero");
    CHECK(sfj_test_get_dit_enter_count() == 1ULL && sfj_test_get_dit_leave_count() == 1ULL,
          "SFC-025 neg-D: DIT restored via sfj_arm_dit_leave on !dit_after exit");
    sfj_test_set_arm_dit_readback_override(-1);
    CHECK(sfj_arm_dit_is_active() == 0,
          "SFC-025 neg-D: hardware PSTATE.DIT restored to 0");
}
#endif

/* =========================================================================
 * SFC-026: Async Signal Masking & Live SIGUSR1 Mid-Sign Deferral
 * ========================================================================= */

static volatile sig_atomic_t g_sigusr1_count = 0;
static volatile sig_atomic_t g_handler_saw_ws_nonzero = 0;
static volatile sig_atomic_t g_handler_saw_dit_active = 0;
static volatile sig_atomic_t g_handler_saw_out_nonzero = 0;
static const sfj_arm64_sign_ws_t *volatile g_watched_ws = NULL;
static const uint64_t *volatile g_watched_out_r = NULL;
static const uint64_t *volatile g_watched_out_s = NULL;
static volatile sig_atomic_t g_check_out_zero_in_handler = 0;

static void sigusr1_inspector_handler(int signo)
{
    (void)signo;
    const sfj_arm64_sign_ws_t *ws = g_watched_ws;
    if (ws != NULL) {
        const volatile uint8_t *p = (const volatile uint8_t *)ws;
        uint8_t acc = 0U;
        for (size_t i = 0U; i < sizeof(*ws); ++i) {
            acc |= p[i];
        }
        if (acc != 0U) {
            g_handler_saw_ws_nonzero = 1;
        }
    }
    if (g_check_out_zero_in_handler) {
        const volatile uint64_t *pr = (const volatile uint64_t *)g_watched_out_r;
        const volatile uint64_t *ps = (const volatile uint64_t *)g_watched_out_s;
        uint64_t acc = 0ULL;
        if (pr != NULL) {
            acc |= pr[0] | pr[1] | pr[2] | pr[3];
        }
        if (ps != NULL) {
            acc |= ps[0] | ps[1] | ps[2] | ps[3];
        }
        if (acc != 0ULL) {
            g_handler_saw_out_nonzero = 1;
        }
    }
#if defined(__aarch64__)
    if (sfj_arm_dit_is_active() != 0) {
        g_handler_saw_dit_active = 1;
    }
#endif
    g_sigusr1_count++;
}

typedef struct {
    int expect_ws_nonzero;
    int hook_ran;
    int sigusr1_blocked;
    int sync_faults_unblocked;
    int sigusr1_pending_after_kill;
    int sigusr1_deferred_during_hook;
    int ws_was_nonzero_before_wipe;
    int dit_active_during_hook;
} midsign_probe_t;

static void midsign_raise_sigusr1_hook(const sfj_arm64_sign_ws_t *ws, void *ctx)
{
    midsign_probe_t *probe = (midsign_probe_t *)ctx;
    probe->hook_ran++;

    sigset_t cur;
    sigemptyset(&cur);
    if (pthread_sigmask(SIG_SETMASK, NULL, &cur) == 0) {
        probe->sigusr1_blocked =
            (sigismember(&cur, SIGUSR1) == 1 &&
             sigismember(&cur, SIGTERM) == 1 &&
             sigismember(&cur, SIGINT) == 1 &&
             sigismember(&cur, SIGALRM) == 1) ? 1 : 0;
        probe->sync_faults_unblocked =
            (sigismember(&cur, SIGSEGV) == 0 &&
             sigismember(&cur, SIGBUS) == 0 &&
             sigismember(&cur, SIGFPE) == 0 &&
             sigismember(&cur, SIGILL) == 0 &&
             sigismember(&cur, SIGTRAP) == 0 &&
             sigismember(&cur, SIGABRT) == 0) ? 1 : 0;
    }

    if (ws != NULL && count_nonzero_bytes(ws, sizeof(*ws)) > 0U) {
        probe->ws_was_nonzero_before_wipe = 1;
    }

#if defined(__aarch64__)
    probe->dit_active_during_hook = sfj_arm_dit_is_active();
#else
    probe->dit_active_during_hook = 1;
#endif

    sig_atomic_t before = g_sigusr1_count;
    (void)pthread_kill(pthread_self(), SIGUSR1);
    sig_atomic_t after = g_sigusr1_count;
    probe->sigusr1_deferred_during_hook = (after == before) ? 1 : 0;

    sigset_t pend;
    sigemptyset(&pend);
    if (sigpending(&pend) == 0) {
        probe->sigusr1_pending_after_kill = (sigismember(&pend, SIGUSR1) == 1) ? 1 : 0;
    }
}

typedef struct {
    pthread_t target_tid;
    volatile int stop;
    uint64_t sent_count;
} sigusr1_bomber_ctx_t;

static void *sigusr1_bomber_thread(void *arg)
{
    sigusr1_bomber_ctx_t *ctx = (sigusr1_bomber_ctx_t *)arg;
    while (!__atomic_load_n(&ctx->stop, __ATOMIC_ACQUIRE)) {
        (void)pthread_kill(ctx->target_tid, SIGUSR1);
        ctx->sent_count++;
        /* Short pause avoids starving single-core schedulers while still hitting mid-sign. */
        struct timespec ts = { 0, 2000L }; /* 2 us */
        (void)nanosleep(&ts, NULL);
    }
    return NULL;
}

static void assert_caller_mask_intact(const char *label)
{
    sigset_t cur;
    sigemptyset(&cur);
    CHECK(pthread_sigmask(SIG_SETMASK, NULL, &cur) == 0, label);
    CHECK(sigismember(&cur, SIGUSR1) == 0, label);
    CHECK(sigismember(&cur, SIGUSR2) == 1, label);
}

static void test_sfc026_signal_masking(sfj_arm64_sign_ws_t *ws, void *prot_none_page)
{
    struct sigaction sa, old_sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = sigusr1_inspector_handler;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = 0;
    CHECK(sigaction(SIGUSR1, &sa, &old_sa) == 0, "SFC-026: install SIGUSR1 inspector");

    /* Pre-block SIGUSR2 and unblock SIGUSR1 as caller's baseline signal mask. */
    sigset_t orig_mask, caller_mask;
    sigemptyset(&caller_mask);
    sigaddset(&caller_mask, SIGUSR2);
    CHECK(pthread_sigmask(SIG_SETMASK, &caller_mask, &orig_mask) == 0,
          "SFC-026: set caller baseline signal mask (SIGUSR2 blocked, SIGUSR1 unblocked)");

    uint64_t r[4], s[4];
    g_watched_ws = ws;
    g_watched_out_r = r;
    g_watched_out_s = s;
    g_check_out_zero_in_handler = 0;

    /* 1. Negative control for inspector sensitivity: unmasked SIGUSR1 with dirty ws MUST detect residue. */
    g_sigusr1_count = 0;
    g_handler_saw_ws_nonzero = 0;
    g_handler_saw_dit_active = 0;
    ws->out_pair[0] = 0xdeadbeefcafebabeULL;
    CHECK(pthread_kill(pthread_self(), SIGUSR1) == 0, "SFC-026 neg: unmasked SIGUSR1 send");
    CHECK(g_sigusr1_count == 1, "SFC-026 neg: unmasked SIGUSR1 delivered immediately");
    CHECK(g_handler_saw_ws_nonzero == 1,
          "SFC-026 neg: inspector detects non-zero workspace residue when signals are unmasked");
    CHECK(sfj_arm64_ws_wipe_verify_all(ws) == 0ULL, "SFC-026 neg: clean ws");

#ifdef SFJ_TEST_HOOKS
    /* 2. Deterministic mid-sign live SIGUSR1 deferral on secp256k1 signing. */
    if (sfj_vault_ct_available()) {
        midsign_probe_t probe;
        memset(&probe, 0, sizeof(probe));
        probe.expect_ws_nonzero = 1;
        g_sigusr1_count = 0;
        g_handler_saw_ws_nonzero = 0;
        g_handler_saw_dit_active = 0;
        g_check_out_zero_in_handler = 0;

        sfj_test_set_midsign_hook(midsign_raise_sigusr1_hook, &probe);
        int32_t rc = sfj_vault_sign_core_ct_ws(
            SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws);
        sfj_test_set_midsign_hook(NULL, NULL);

        CHECK(rc == SFJ_OK, "SFC-026: K1 sign with live mid-sign SIGUSR1 succeeds");
        CHECK(memcmp(r, KAT_K1_R, 32U) == 0 && memcmp(s, KAT_K1_S, 32U) == 0,
              "SFC-026: K1 signature matches RFC 6979 KAT");
        CHECK(probe.hook_ran == 1, "SFC-026: K1 mid-sign hook ran");
        CHECK(probe.sigusr1_blocked == 1,
              "SFC-026: K1 async signals (SIGUSR1/TERM/INT/ALRM) blocked inside secret region");
        CHECK(probe.sync_faults_unblocked == 1,
              "SFC-026: K1 fatal synchronous faults (SEGV/BUS/FPE/ILL/TRAP/ABRT) remain unmasked");
        CHECK(probe.ws_was_nonzero_before_wipe == 1,
              "SFC-026: K1 workspace genuinely held non-zero state when SIGUSR1 was raised");
        CHECK(probe.dit_active_during_hook == 1,
              "SFC-026: K1 PSTATE.DIT active during mid-sign hook");
        CHECK(probe.sigusr1_deferred_during_hook == 1,
              "SFC-026: K1 live SIGUSR1 deferred (not delivered mid-sign)");
        CHECK(probe.sigusr1_pending_after_kill == 1,
              "SFC-026: K1 live SIGUSR1 observed pending while blocked");
        CHECK(g_sigusr1_count == 1,
              "SFC-026: K1 deferred SIGUSR1 delivered immediately upon post-wipe mask restore");
        CHECK(g_handler_saw_ws_nonzero == 0,
              "SFC-026: K1 SIGUSR1 handler observed ZERO secret residue across all 3456 workspace bytes");
        CHECK(g_handler_saw_dit_active == 0,
              "SFC-026: K1 SIGUSR1 handler observed PSTATE.DIT already restored");
        assert_caller_mask_intact("SFC-026: K1 caller mask preserved post-sign");

        /* 3. Deterministic mid-sign live SIGUSR1 deferral on P-256 signing. */
        memset(&probe, 0, sizeof(probe));
        g_sigusr1_count = 0;
        g_handler_saw_ws_nonzero = 0;
        g_handler_saw_dit_active = 0;
        sfj_test_set_midsign_hook(midsign_raise_sigusr1_hook, &probe);
        rc = sfj_vault_sign_core_ct_ws(
            SFJ_P256_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws);
        sfj_test_set_midsign_hook(NULL, NULL);

        CHECK(rc == SFJ_OK, "SFC-026: P-256 sign with live mid-sign SIGUSR1 succeeds");
        CHECK(memcmp(r, KAT_P256_R, 32U) == 0 && memcmp(s, KAT_P256_S, 32U) == 0,
              "SFC-026: P-256 signature matches RFC 6979 KAT");
        CHECK(probe.sigusr1_blocked == 1 && probe.sync_faults_unblocked == 1,
              "SFC-026: P-256 signal mask policy verified");
        CHECK(probe.sigusr1_deferred_during_hook == 1 && probe.sigusr1_pending_after_kill == 1,
              "SFC-026: P-256 live SIGUSR1 deferred until post-wipe");
        CHECK(g_sigusr1_count == 1 && g_handler_saw_ws_nonzero == 0 && g_handler_saw_dit_active == 0,
              "SFC-026: P-256 SIGUSR1 delivered post-wipe with zero residue");
        assert_caller_mask_intact("SFC-026: P-256 caller mask preserved post-sign");

        /* 4. Error-path signal mask restoration: SFJ_RETRY (k == 0) with live SIGUSR1. */
        static const uint64_t zero4[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        memset(&probe, 0, sizeof(probe));
        g_sigusr1_count = 0;
        g_handler_saw_ws_nonzero = 0;
        g_handler_saw_dit_active = 0;
        g_handler_saw_out_nonzero = 0;
        g_check_out_zero_in_handler = 1;
        sfj_test_set_midsign_hook(midsign_raise_sigusr1_hook, &probe);
        rc = sfj_vault_sign_core_ct_ws(
            SFJ_K1_ECDSA, r, s, KAT_D, zero4, KAT_Z, ws);
        sfj_test_set_midsign_hook(NULL, NULL);
        g_check_out_zero_in_handler = 0;

        CHECK(rc == SFJ_RETRY, "SFC-026 error-path: k==0 returns SFJ_RETRY");
        CHECK(probe.sigusr1_deferred_during_hook == 1 && g_sigusr1_count == 1,
              "SFC-026 error-path: SFJ_RETRY defers SIGUSR1 until post-wipe restore");
        CHECK(g_handler_saw_ws_nonzero == 0 && g_handler_saw_out_nonzero == 0,
              "SFC-026 error-path: SFJ_RETRY handler sees zero ws & output residue");
        assert_caller_mask_intact("SFC-026 error-path: SFJ_RETRY restores caller mask");

#if defined(__aarch64__)
        /* 5. Error-path signal mask restoration: dit_after failure (mode=2) with live SIGUSR1.
         *    SIGUSR1 MUST be delivered only AFTER ws wipe AND out_r/out_s scrub! */
        memset(&probe, 0, sizeof(probe));
        g_sigusr1_count = 0;
        g_handler_saw_ws_nonzero = 0;
        g_handler_saw_dit_active = 0;
        g_handler_saw_out_nonzero = 0;
        g_check_out_zero_in_handler = 1;
        sfj_test_set_arm_dit_readback_override(2);
        sfj_test_set_midsign_hook(midsign_raise_sigusr1_hook, &probe);
        rc = sfj_vault_sign_core_ct_ws(
            SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws);
        sfj_test_set_midsign_hook(NULL, NULL);
        sfj_test_set_arm_dit_readback_override(-1);
        g_check_out_zero_in_handler = 0;

        CHECK(rc == SFJ_ERROR, "SFC-026 error-path: dit_after failure returns SFJ_ERROR");
        CHECK(probe.sigusr1_deferred_during_hook == 1 && g_sigusr1_count == 1,
              "SFC-026 error-path: dit_after failure defers SIGUSR1 until post-scrub restore");
        CHECK(g_handler_saw_ws_nonzero == 0 && g_handler_saw_out_nonzero == 0,
              "SFC-026 error-path: dit_after handler sees zero ws & scrubbed outputs");
        assert_caller_mask_intact("SFC-026 error-path: dit_after restores caller mask");

        /* 6. Error-path signal mask restoration: dit_before failure (mode=0) */
        sfj_test_set_arm_dit_readback_override(0);
        rc = sfj_vault_sign_core_ct_ws(
            SFJ_K1_ECDSA, r, s,
            (const uint64_t *)prot_none_page,
            (const uint64_t *)prot_none_page,
            (const uint64_t *)prot_none_page, ws);
        sfj_test_set_arm_dit_readback_override(-1);
        CHECK(rc == SFJ_ERROR, "SFC-026 error-path: dit_before failure returns SFJ_ERROR");
        assert_caller_mask_intact("SFC-026 error-path: dit_before restores caller mask");
#endif

        /* 7. Fail-closed sigmask_enter failure aborts BEFORE loading PROT_NONE secrets. */
        sfj_test_set_fail_sigmask_enter(1);
        fill_canary_u64(r, 0xcafebabedeadbeefULL);
        fill_canary_u64(s, 0x123456789abcdef0ULL);
        rc = sfj_vault_sign_core_ct_ws(
            SFJ_K1_ECDSA, r, s,
            (const uint64_t *)prot_none_page,
            (const uint64_t *)((const uint8_t *)prot_none_page + 64U),
            (const uint64_t *)((const uint8_t *)prot_none_page + 128U),
            ws);
        sfj_test_set_fail_sigmask_enter(0);
        CHECK(rc == SFJ_ERROR,
              "SFC-026 fail-closed: sigmask_enter failure aborts with SFJ_ERROR before PROT_NONE secret loads");
        CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
              "SFC-026 fail-closed: outputs zeroed on sigmask_enter failure");
        assert_caller_mask_intact("SFC-026 fail-closed: caller mask untouched on sigmask_enter failure");

        /* 8. Live multi-thread async SIGUSR1 bombardment across 200 signs (K1 + P-256). */
        g_sigusr1_count = 0;
        g_handler_saw_ws_nonzero = 0;
        g_handler_saw_dit_active = 0;
        g_check_out_zero_in_handler = 0;

        sigusr1_bomber_ctx_t bomber;
        bomber.target_tid = pthread_self();
        bomber.stop = 0;
        bomber.sent_count = 0ULL;
        pthread_t tid;
        CHECK(pthread_create(&tid, NULL, sigusr1_bomber_thread, &bomber) == 0,
              "SFC-026 stress: spawn live SIGUSR1 sender thread");

        int all_kats_ok = 1;
        for (int iter = 0; iter < 200; ++iter) {
            if ((iter & 1) == 0) {
                if (sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws) != SFJ_OK ||
                    memcmp(r, KAT_K1_R, 32U) != 0 || memcmp(s, KAT_K1_S, 32U) != 0) {
                    all_kats_ok = 0;
                }
            } else {
                if (sfj_vault_sign_core_ct_ws(SFJ_P256_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws) != SFJ_OK ||
                    memcmp(r, KAT_P256_R, 32U) != 0 || memcmp(s, KAT_P256_S, 32U) != 0) {
                    all_kats_ok = 0;
                }
            }
        }
        __atomic_store_n(&bomber.stop, 1, __ATOMIC_RELEASE);
        CHECK(pthread_join(tid, NULL) == 0, "SFC-026 stress: join SIGUSR1 sender thread");
        CHECK(all_kats_ok == 1, "SFC-026 stress: all 200 concurrent K1/P-256 signs matched KATs");
        CHECK(g_sigusr1_count > 0,
              "SFC-026 stress: live async SIGUSR1 signals were delivered during 200-sign loop");
        CHECK(g_handler_saw_ws_nonzero == 0,
              "SFC-026 stress: ZERO SIGUSR1 deliveries saw non-zero workspace residue");
        CHECK(g_handler_saw_dit_active == 0,
              "SFC-026 stress: ZERO SIGUSR1 deliveries saw active PSTATE.DIT");
        assert_caller_mask_intact("SFC-026 stress: caller mask preserved after 200 bombarded signs");
    }
#endif

    g_watched_ws = NULL;
    g_watched_out_r = NULL;
    g_watched_out_s = NULL;
    (void)pthread_sigmask(SIG_SETMASK, &orig_mask, NULL);
    (void)sigaction(SIGUSR1, &old_sa, NULL);
}

/* =========================================================================
 * SFC-025 / SFC-026: Standalone ARM64 CT Wrapper Parity (sigmask + DIT + wipe)
 * ========================================================================= */

#if defined(__aarch64__) && defined(SFJ_TEST_HOOKS)
static void test_standalone_arm64_wrapper_parity(void *prot_none_page)
{
    const uint64_t *trap_d = (const uint64_t *)prot_none_page;
    const uint64_t *trap_k = (const uint64_t *)((const uint8_t *)prot_none_page + 64U);
    const uint64_t *trap_z = (const uint64_t *)((const uint8_t *)prot_none_page + 128U);
    uint64_t r[4], s[4], rs[8], xy[8];

    sigset_t orig_mask, caller_mask;
    sigemptyset(&caller_mask);
    sigaddset(&caller_mask, SIGUSR2);
    CHECK(pthread_sigmask(SIG_SETMASK, &caller_mask, &orig_mask) == 0,
          "standalone parity: install caller baseline mask");

    /* 1. Positive KAT parity for both standalone sign wrappers + DIT/mask restore */
    CHECK(sfj_p256_sign_core_ct_arm(r, s, KAT_K, KAT_D, KAT_Z) == SFJ_OK,
          "standalone parity: sfj_p256_sign_core_ct_arm succeeds with active DIT");
    CHECK(memcmp(r, KAT_P256_R, 32U) == 0 && memcmp(s, KAT_P256_S, 32U) == 0,
          "standalone parity: sfj_p256_sign_core_ct_arm matches RFC 6979 KAT");
    CHECK(sfj_arm_dit_is_active() == 0, "standalone parity: P-256 sign restored DIT=0");
    assert_caller_mask_intact("standalone parity: P-256 sign preserved caller mask");

    CHECK(sfj_k1_sign_core_ct_arm(rs, KAT_D, KAT_K, KAT_Z, sfj_k1_ct_comb_table) == SFJ_OK,
          "standalone parity: sfj_k1_sign_core_ct_arm succeeds with active DIT");
    CHECK(memcmp(rs, KAT_K1_R, 32U) == 0 && memcmp(rs + 4, KAT_K1_S, 32U) == 0,
          "standalone parity: sfj_k1_sign_core_ct_arm matches RFC 6979 KAT");
    CHECK(sfj_arm_dit_is_active() == 0, "standalone parity: K1 sign restored DIT=0");
    assert_caller_mask_intact("standalone parity: K1 sign preserved caller mask");

    /* 2. Fail closed when HWCAP_DIT == 0 before touching PROT_NONE secret pointers */
    sfj_test_set_arm_dit_override(0);
    fill_canary_u64(r, 0x123456789abcdef0ULL);
    fill_canary_u64(s, 0x0fedcba987654321ULL);
    CHECK(sfj_p256_sign_core_ct_arm(r, s, trap_k, trap_d, trap_z) == SFJ_ERROR,
          "standalone parity: P-256 sign fails closed with HWCAP_DIT=0 before PROT_NONE secrets");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "standalone parity: P-256 sign zeroes outputs on HWCAP_DIT=0");
    assert_caller_mask_intact("standalone parity: P-256 sign restores caller mask on HWCAP_DIT=0");

    fill_canary_u64(r, 0xaaaa1111bbbb2222ULL);
    fill_canary_u64(s, 0xcccc3333dddd4444ULL);
    sfj_p256_scalar_mul_base_ct_arm(r, s, trap_k);
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "standalone parity: P-256 scalar_mul zeroes outputs on HWCAP_DIT=0 before PROT_NONE k");
    assert_caller_mask_intact("standalone parity: P-256 scalar_mul restores caller mask on HWCAP_DIT=0");

    fill_canary_u64(rs, 0xdeadbeef00001111ULL);
    fill_canary_u64(rs + 4, 0xfeedface22223333ULL);
    CHECK(sfj_k1_sign_core_ct_arm(rs, trap_d, trap_k, trap_z, sfj_k1_ct_comb_table) == (uint64_t)SFJ_ERROR,
          "standalone parity: K1 sign fails closed with HWCAP_DIT=0 before PROT_NONE secrets");
    CHECK((rs[0] | rs[1] | rs[2] | rs[3] | rs[4] | rs[5] | rs[6] | rs[7]) == 0ULL,
          "standalone parity: K1 sign zeroes outputs on HWCAP_DIT=0");
    assert_caller_mask_intact("standalone parity: K1 sign restores caller mask on HWCAP_DIT=0");

    fill_canary_u64(xy, 0x5555666677778888ULL);
    fill_canary_u64(xy + 4, 0x9999aaaabbbbccccULL);
    CHECK(sfj_k1_scalar_mul_base_ct_arm(xy, trap_k, sfj_k1_ct_comb_table) == 0ULL,
          "standalone parity: K1 scalar_mul fails closed with HWCAP_DIT=0 before PROT_NONE k");
    CHECK((xy[0] | xy[1] | xy[2] | xy[3] | xy[4] | xy[5] | xy[6] | xy[7]) == 0ULL,
          "standalone parity: K1 scalar_mul zeroes outputs on HWCAP_DIT=0");
    sfj_test_set_arm_dit_override(-1);

    /* 3. Fail closed when DIT readback fails (mode=0 and mode=1) */
    sfj_test_set_arm_dit_readback_override(1);
    fill_canary_u64(r, 0x1111111111111111ULL);
    fill_canary_u64(s, 0x2222222222222222ULL);
    CHECK(sfj_p256_sign_core_ct_arm(r, s, trap_k, trap_d, trap_z) == SFJ_ERROR,
          "standalone parity: P-256 sign fails closed on dit_before readback=0 before PROT_NONE secrets");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "standalone parity: P-256 sign zeroes outputs on dit_before readback=0");
    sfj_test_set_arm_dit_readback_override(-1);
    CHECK(sfj_arm_dit_is_active() == 0, "standalone parity: DIT restored after dit_before fail");
    assert_caller_mask_intact("standalone parity: caller mask restored after dit_before fail");

    /* 4. Fail closed when sigmask_enter fails */
    sfj_test_set_fail_sigmask_enter(1);
    fill_canary_u64(r, 0x3333333333333333ULL);
    fill_canary_u64(s, 0x4444444444444444ULL);
    CHECK(sfj_p256_sign_core_ct_arm(r, s, trap_k, trap_d, trap_z) == SFJ_ERROR,
          "standalone parity: P-256 sign fails closed when sigmask_enter fails");
    CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
          "standalone parity: P-256 sign zeroes outputs on sigmask_enter failure");
    fill_canary_u64(rs, 0x5555555555555555ULL);
    fill_canary_u64(rs + 4, 0x6666666666666666ULL);
    CHECK(sfj_k1_sign_core_ct_arm(rs, trap_d, trap_k, trap_z, sfj_k1_ct_comb_table) == (uint64_t)SFJ_ERROR,
          "standalone parity: K1 sign fails closed when sigmask_enter fails");
    CHECK((rs[0] | rs[1] | rs[2] | rs[3] | rs[4] | rs[5] | rs[6] | rs[7]) == 0ULL,
          "standalone parity: K1 sign zeroes outputs on sigmask_enter failure");
    sfj_test_set_fail_sigmask_enter(0);
    assert_caller_mask_intact("standalone parity: caller mask untouched on sigmask_enter failure");

    (void)pthread_sigmask(SIG_SETMASK, &orig_mask, NULL);
}
#endif

/* =========================================================================
 * SFC-026: Fail-Closed Host Fault-Signal Posture Check
 * ========================================================================= */

static void synthetic_excluded_sig_handler(int signo)
{
    (void)signo;
}

static void synthetic_excluded_siginfo_handler(int signo, siginfo_t *info, void *ucontext)
{
    (void)signo;
    (void)info;
    (void)ucontext;
}

static void test_host_fault_signal_posture(sfj_arm64_sign_ws_t *ws, void *prot_none_page)
{
    const uint64_t *trap_d = (const uint64_t *)prot_none_page;
    const uint64_t *trap_k = (const uint64_t *)((const uint8_t *)prot_none_page + 64U);
    const uint64_t *trap_z = (const uint64_t *)((const uint8_t *)prot_none_page + 128U);
    uint64_t r[4], s[4];

    CHECK(sfj_host_signal_posture_check() == SFJ_OK,
          "SFC-026 posture: baseline host posture (all 7 excluded fault signals SIG_DFL) passes");

    static const int excluded_sigs[7] = {
        SIGSEGV, SIGBUS, SIGFPE, SIGILL, SIGTRAP, SIGSYS, SIGABRT
    };
    for (size_t i = 0U; i < 7U; ++i) {
        struct sigaction sa, old_sa;
        memset(&sa, 0, sizeof(sa));
        sa.sa_handler = synthetic_excluded_sig_handler;
        sigemptyset(&sa.sa_mask);
        sa.sa_flags = 0;
        CHECK(sigaction(excluded_sigs[i], &sa, &old_sa) == 0,
              "SFC-026 posture: install synthetic handler on catchable excluded signal");
        CHECK(sfj_host_signal_posture_check() == SFJ_ERROR,
              "SFC-026 posture: non-default user handler on excluded signal rejected by posture check");

        fill_canary_u64(r, 0xabcdef0123456789ULL);
        fill_canary_u64(s, 0x9876543210fedcbaULL);
        CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, trap_d, trap_k, trap_z, ws) == SFJ_ERROR,
              "SFC-026 posture: vault sign fails closed with SFJ_ERROR before PROT_NONE secrets when excluded handler installed");
        CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
              "SFC-026 posture: vault sign zeroes outputs when excluded handler installed");
#if defined(__aarch64__)
        fill_canary_u64(r, 0x1122334455667788ULL);
        fill_canary_u64(s, 0x8877665544332211ULL);
        CHECK(sfj_p256_sign_core_ct_arm(r, s, trap_k, trap_d, trap_z) == SFJ_ERROR,
              "SFC-026 posture: standalone P-256 sign fails closed when excluded handler installed");
        CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
              "SFC-026 posture: standalone P-256 sign zeroes outputs when excluded handler installed");
#endif
        CHECK(sigaction(excluded_sigs[i], &old_sa, NULL) == 0,
              "SFC-026 posture: restore SIG_DFL on excluded signal");
        CHECK(sfj_host_signal_posture_check() == SFJ_OK,
              "SFC-026 posture: posture check recovers to SFJ_OK after restoring SIG_DFL");
    }

    /* Also check SA_SIGINFO and SIG_IGN dispositions on SIGABRT */
    {
        struct sigaction sa, old_sa;
        memset(&sa, 0, sizeof(sa));
        sa.sa_sigaction = synthetic_excluded_siginfo_handler;
        sigemptyset(&sa.sa_mask);
        sa.sa_flags = SA_SIGINFO;
        CHECK(sigaction(SIGABRT, &sa, &old_sa) == 0, "SFC-026 posture: install SA_SIGINFO handler on SIGABRT");
        CHECK(sfj_host_signal_posture_check() == SFJ_ERROR,
              "SFC-026 posture: SA_SIGINFO handler on SIGABRT rejected");
        (void)sigaction(SIGABRT, &old_sa, NULL);

        memset(&sa, 0, sizeof(sa));
        sa.sa_handler = SIG_IGN;
        sigemptyset(&sa.sa_mask);
        CHECK(sigaction(SIGABRT, &sa, &old_sa) == 0, "SFC-026 posture: install SIG_IGN on SIGABRT");
        CHECK(sfj_host_signal_posture_check() == SFJ_ERROR,
              "SFC-026 posture: SIG_IGN disposition on SIGABRT rejected");
        (void)sigaction(SIGABRT, &old_sa, NULL);
        CHECK(sfj_host_signal_posture_check() == SFJ_OK,
              "SFC-026 posture: posture check restored after SIG_IGN test");
    }

    /* Verify normal signing succeeds again after restoring default posture */
    if (sfj_vault_ct_available()) {
        CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws) == SFJ_OK &&
              memcmp(r, KAT_K1_R, 32U) == 0 && memcmp(s, KAT_K1_S, 32U) == 0,
              "SFC-026 posture: signing resumes cleanly once all 7 excluded signals are SIG_DFL");
    }
}

/* =========================================================================
 * SFC-001 / SFC-026: Per-Slot Below-Workspace PROT_NONE Guard Pages &
 * Post-Return Host Fault-Signal Posture Re-Verification
 * ========================================================================= */

static int child_probe_expect_sigsegv(volatile uint8_t *addr, int do_write)
{
    fflush(stdout);
    fflush(stderr);
    pid_t pid = fork();
    if (pid < 0) {
        return 0;
    }
    if (pid == 0) {
        struct sigaction dfl;
        memset(&dfl, 0, sizeof(dfl));
        dfl.sa_handler = SIG_DFL;
        sigemptyset(&dfl.sa_mask);
        (void)sigaction(SIGSEGV, &dfl, NULL);
        if (do_write) {
            *addr = 0x5AU;
        } else {
            volatile uint8_t v = *addr;
            (void)v;
        }
        _exit(0);
    }
    int status = 0;
    if (waitpid(pid, &status, 0) < 0) {
        return 0;
    }
    return (WIFSIGNALED(status) && WTERMSIG(status) == SIGSEGV) ? 1 : 0;
}

typedef struct {
    int signo;
    struct sigaction old_sa;
    int installed;
    int fired;
} midsign_posture_tamper_ctx_t;

static void sfj_midsign_install_fault_handler(const sfj_arm64_sign_ws_t *ws, void *raw_ctx)
{
    (void)ws;
    midsign_posture_tamper_ctx_t *ctx = (midsign_posture_tamper_ctx_t *)raw_ctx;
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = synthetic_excluded_sig_handler;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = 0;
    ctx->fired++;
    if (sigaction(ctx->signo, &sa, &ctx->old_sa) == 0) {
        ctx->installed = 1;
    }
}

#ifdef MBCRYPTO_TEST_HOOKS
static void mbcrypto_midsign_install_fault_handler(void *raw_ctx)
{
    midsign_posture_tamper_ctx_t *ctx = (midsign_posture_tamper_ctx_t *)raw_ctx;
    struct sigaction sa;
    memset(&sa, 0, sizeof(sa));
    sa.sa_handler = synthetic_excluded_sig_handler;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = 0;
    ctx->fired++;
    if (sigaction(ctx->signo, &sa, &ctx->old_sa) == 0) {
        ctx->installed = 1;
    }
}
#endif

static int ws_bytes_all_zero(const sfj_arm64_sign_ws_t *ws)
{
    const volatile uint8_t *p = (const volatile uint8_t *)ws;
    uint8_t acc = 0U;
    for (size_t i = 0U; i < sizeof(*ws); ++i) {
        acc |= p[i];
    }
    return acc == 0U;
}

static void test_arm64_ws_below_guard_and_post_return_posture(sfj_arm64_sign_ws_t *ws)
{
    long ps = sysconf(_SC_PAGESIZE);
    size_t page_sz = (ps > 0L) ? (size_t)ps : 4096U;
    size_t slot_data_bytes =
        ((sizeof(sfj_arm64_sign_ws_t) + page_sz - 1U) / page_sz) * page_sz;
    size_t min_stride = slot_data_bytes + page_sz;

    /* (a) Acquire all 8 pool slots and verify every slot is page-aligned, mlocked,
     * separated by at least one PROT_NONE guard page, and faults with SIGSEGV
     * on read/write directly below and above the workspace mapping. */
    sfj_arm64_sign_ws_t *pool_slots[8];
    for (size_t i = 0U; i < 8U; ++i) {
        pool_slots[i] = sfj_arm64_ws_acquire_standalone();
        CHECK(pool_slots[i] != NULL, "SFC-001 guard: acquire fallback pool slot");
        CHECK((((uintptr_t)pool_slots[i]) & (page_sz - 1U)) == 0U,
              "SFC-001 guard: pool slot is page-aligned");
    }
    CHECK(sfj_arm64_ws_pool_is_mlocked() == 1,
          "SFC-001 guard: fallback workspace pool is mlocked");
    for (size_t i = 1U; i < 8U; ++i) {
        uintptr_t prev = (uintptr_t)pool_slots[i - 1U];
        uintptr_t cur = (uintptr_t)pool_slots[i];
        uintptr_t gap = (cur > prev) ? (cur - prev) : (prev - cur);
        CHECK(gap >= (uintptr_t)min_stride,
              "SFC-001 guard: adjacent pool slots separated by PROT_NONE guard page");
    }

    static const size_t probe_idxs[3] = { 0U, 1U, 7U };
    for (size_t k = 0U; k < 3U; ++k) {
        uint8_t *base = (uint8_t *)pool_slots[probe_idxs[k]];
        CHECK(child_probe_expect_sigsegv((volatile uint8_t *)(base - 1U), 0) == 1,
              "SFC-001 guard: read at ws-1 hits below-workspace PROT_NONE guard page (SIGSEGV)");
        CHECK(child_probe_expect_sigsegv((volatile uint8_t *)(base - 1U), 1) == 1,
              "SFC-001 guard: write at ws-1 hits below-workspace PROT_NONE guard page (SIGSEGV)");
        CHECK(child_probe_expect_sigsegv((volatile uint8_t *)(base - 1344U), 1) == 1,
              "SFC-001 guard: write at ws-1344 (~4.7 KiB rt_sigframe reach) hits below PROT_NONE guard (SIGSEGV)");
        CHECK(child_probe_expect_sigsegv((volatile uint8_t *)(base - page_sz), 0) == 1,
              "SFC-001 guard: read at ws-page_sz hits below-workspace PROT_NONE guard page (SIGSEGV)");
        CHECK(child_probe_expect_sigsegv((volatile uint8_t *)(base + slot_data_bytes), 1) == 1,
              "SFC-001 guard: write at ws+slot_data_bytes hits above-workspace PROT_NONE guard page (SIGSEGV)");
    }

    for (size_t i = 0U; i < 8U; ++i) {
        sfj_arm64_ws_release_fallback(pool_slots[i]);
    }

    /* (b) Post-return host fault-signal posture check in sf_jasmin_ct_bridge.c:
     * mid-sign installation of a non-SIG_DFL handler on SIGABRT MUST fail closed
     * with SFJ_ERROR AFTER wiping ws and restoring the caller's signal mask. */
#ifdef SFJ_TEST_HOOKS
    if (sfj_vault_ct_available()) {
        uint64_t r[4], s[4];
        sigset_t mask_before, mask_after;
        CHECK(pthread_sigmask(SIG_SETMASK, NULL, &mask_before) == 0,
              "SFC-026 post-return: snapshot caller sigmask before sfj sign");

        midsign_posture_tamper_ctx_t tctx;
        memset(&tctx, 0, sizeof(tctx));
        tctx.signo = SIGABRT;

        fill_canary_u64(r, 0x123456789abcdef0ULL);
        fill_canary_u64(s, 0x0fedcba987654321ULL);
        sfj_test_set_midsign_hook(sfj_midsign_install_fault_handler, &tctx);
        int32_t rc = sfj_vault_sign_core_ct_ws(
            SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws);
        sfj_test_set_midsign_hook(NULL, NULL);

        CHECK(tctx.fired == 1 && tctx.installed == 1,
              "SFC-026 post-return: mid-sign hook installed SIGABRT handler during sfj K1 sign");
        CHECK(rc == SFJ_ERROR,
              "SFC-026 post-return: sfj K1 sign rejects mid-sign fault-handler change with SFJ_ERROR");
        CHECK((r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL,
              "SFC-026 post-return: sfj K1 sign scrubs r and s outputs on posture violation");
        CHECK(ws_bytes_all_zero(ws),
              "SFC-026 post-return: sfj K1 sign wipes workspace before failing closed");
        CHECK(pthread_sigmask(SIG_SETMASK, NULL, &mask_after) == 0 &&
              sigismember(&mask_after, SIGUSR1) == sigismember(&mask_before, SIGUSR1),
              "SFC-026 post-return: sfj K1 sign restores caller sigmask before returning");
        if (tctx.installed) {
            CHECK(sigaction(SIGABRT, &tctx.old_sa, NULL) == 0,
                  "SFC-026 post-return: restore SIGABRT SIG_DFL after sfj K1 test");
        }

        /* Repeat for sfj_vault_sign_core_ct_ws (P-256) and sfj_vault_scalar_mul_base_ct_ws (K1) */
        memset(&tctx, 0, sizeof(tctx));
        tctx.signo = SIGABRT;
        fill_canary_u64(r, 0x5555aaaa5555aaaaULL);
        fill_canary_u64(s, 0xaaaa5555aaaa5555ULL);
        sfj_test_set_midsign_hook(sfj_midsign_install_fault_handler, &tctx);
        rc = sfj_vault_sign_core_ct_ws(
            SFJ_P256_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws);
        sfj_test_set_midsign_hook(NULL, NULL);
        CHECK(tctx.fired == 1 && tctx.installed == 1 && rc == SFJ_ERROR &&
              (r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL &&
              ws_bytes_all_zero(ws),
              "SFC-026 post-return: sfj P-256 sign rejects mid-sign SIGABRT change, scrubs outputs, wipes ws");
        if (tctx.installed) {
            (void)sigaction(SIGABRT, &tctx.old_sa, NULL);
        }

        memset(&tctx, 0, sizeof(tctx));
        tctx.signo = SIGABRT;
        fill_canary_u64(r, 0x1111222233334444ULL);
        fill_canary_u64(s, 0x5555666677778888ULL);
        sfj_test_set_midsign_hook(sfj_midsign_install_fault_handler, &tctx);
        rc = sfj_vault_scalar_mul_base_ct_ws(SFJ_K1_ECDSA, r, s, KAT_K, ws);
        sfj_test_set_midsign_hook(NULL, NULL);
        CHECK(tctx.fired == 1 && tctx.installed == 1 && rc == SFJ_ERROR &&
              (r[0] | r[1] | r[2] | r[3] | s[0] | s[1] | s[2] | s[3]) == 0ULL &&
              ws_bytes_all_zero(ws),
              "SFC-026 post-return: sfj scalar_mul_base rejects mid-sign SIGABRT change, scrubs outputs, wipes ws");
        if (tctx.installed) {
            (void)sigaction(SIGABRT, &tctx.old_sa, NULL);
        }

        CHECK(sfj_vault_sign_core_ct_ws(SFJ_K1_ECDSA, r, s, KAT_D, KAT_K, KAT_Z, ws) == SFJ_OK &&
              memcmp(r, KAT_K1_R, 32U) == 0 && memcmp(s, KAT_K1_S, 32U) == 0,
              "SFC-026 post-return: sfj signing recovers once SIGABRT restored to SIG_DFL");
    }
#endif

    /* (c) Post-return host fault-signal posture check in mbcrypto.c:
     * verify BOTH accelerated and pure-C11 fallback vault signing reject mid-sign
     * SIGABRT handler installation after wipe-verify and mask restore. */
#ifdef MBCRYPTO_TEST_HOOKS
    {
        uint8_t d_be[32];
        uint8_t digest32[32];
        memset(d_be, 0, sizeof(d_be));
        d_be[31] = 0x2AU;
        memset(digest32, 0x3CU, sizeof(digest32));

        mbcrypto_handle_t d_h = 0ULL;
        int d_mlocked = 0;
        mbcrypto_status_t st = mbcrypto_secret_alloc_domain(
            MBCRYPTO_DOMAIN_ECDSA_VAULT, 32U, MBCRYPTO_ALLOC_STRICT_GUARDED,
            &d_h, &d_mlocked);
        CHECK(st.code == MBCRYPTO_OK && d_h != 0ULL && d_mlocked == 1,
              "SFC-026 mbcrypto post-return: allocate strict guarded vault key slot");
        if (st.code == MBCRYPTO_OK && d_h != 0ULL) {
            st = mbcrypto_secret_load_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, d_h, d_be, 32U);
            CHECK(st.code == MBCRYPTO_OK,
                  "SFC-026 mbcrypto post-return: load test scalar into vault slot");

            for (int force_sw = 0; force_sw <= 1; ++force_sw) {
                uint8_t out_r[32], out_s[32];
                int was_high_s = 1;
                memset(out_r, 0xAA, sizeof(out_r));
                memset(out_s, 0xBB, sizeof(out_s));

                midsign_posture_tamper_ctx_t mctx;
                memset(&mctx, 0, sizeof(mctx));
                mctx.signo = SIGABRT;

                mbcrypto_test_set_force_sfj_unavailable(force_sw);
                mbcrypto_test_set_midsign_hook(mbcrypto_midsign_install_fault_handler, &mctx);
                st = sf_ecdsa_vault_sign_attempt_rfc6979_ct(
                    MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1,
                    d_h, digest32, 0U, 1, out_r, out_s, &was_high_s);
                mbcrypto_test_set_midsign_hook(NULL, NULL);
                mbcrypto_test_set_force_sfj_unavailable(0);

                uint8_t zero_or = 0U;
                for (size_t i = 0U; i < 32U; ++i) {
                    zero_or |= out_r[i] | out_s[i];
                }
                CHECK(mctx.fired == 1 && mctx.installed == 1,
                      "SFC-026 mbcrypto post-return: mid-sign hook installed SIGABRT handler");
                CHECK(st.code == MBCRYPTO_ERR_INTERNAL && zero_or == 0U && was_high_s == 0,
                      "SFC-026 mbcrypto post-return: vault sign fails closed and zeroes outputs on mid-sign handler change");
                CHECK(mbcrypto_test_vault_scratch_all_wiped() == 1,
                      "SFC-026 mbcrypto post-return: vault scratch verified wiped on mid-sign handler change");
                if (mctx.installed) {
                    CHECK(sigaction(SIGABRT, &mctx.old_sa, NULL) == 0,
                          "SFC-026 mbcrypto post-return: restore SIGABRT SIG_DFL");
                }
            }

            uint8_t ok_r[32], ok_s[32];
            int ok_high = 0;
            st = sf_ecdsa_vault_sign_attempt_rfc6979_ct(
                MBCRYPTO_DOMAIN_ECDSA_VAULT, MBCRYPTO_CURVE_SECP256K1,
                d_h, digest32, 0U, 1, ok_r, ok_s, &ok_high);
            uint8_t nz = 0U;
            for (size_t i = 0U; i < 32U; ++i) {
                nz |= ok_r[i] | ok_s[i];
            }
            CHECK(st.code == MBCRYPTO_OK && nz != 0U,
                  "SFC-026 mbcrypto post-return: vault sign succeeds once SIGABRT restored to SIG_DFL");
            (void)mbcrypto_secret_wipe_free_domain(MBCRYPTO_DOMAIN_ECDSA_VAULT, d_h);
        }
    }
#endif
}

/* =========================================================================
 * B-20 / Release Isolation: Release-Safe test_cc_wrapper.sh Negative Controls
 * ========================================================================= */

static int run_wrapper_probe(const char *wrapper_path, const char *rel_env,
                             const char *const argv_extra[], char *out_buf, size_t out_cap)
{
    int pipefd[2];
    if (pipe(pipefd) != 0) {
        return -1;
    }
    pid_t pid = fork();
    if (pid < 0) {
        close(pipefd[0]);
        close(pipefd[1]);
        return -1;
    }
    if (pid == 0) {
        close(pipefd[0]);
        dup2(pipefd[1], STDOUT_FILENO);
        close(pipefd[1]);
        if (rel_env != NULL) {
            setenv("SELUNE_RELEASE_BUILD", rel_env, 1);
        } else {
            unsetenv("SELUNE_RELEASE_BUILD");
        }
        char *args[16];
        size_t n = 0U;
        args[n++] = (char *)wrapper_path;
        args[n++] = (char *)"/bin/echo";
        for (size_t i = 0U; argv_extra[i] != NULL && n + 1U < 16U; ++i) {
            args[n++] = (char *)argv_extra[i];
        }
        args[n] = NULL;
        execv(wrapper_path, args);
        _exit(127);
    }
    close(pipefd[1]);
    size_t used = 0U;
    ssize_t rlen;
    while (used + 1U < out_cap &&
           (rlen = read(pipefd[0], out_buf + used, out_cap - 1U - used)) > 0) {
        used += (size_t)rlen;
    }
    out_buf[used] = '\0';
    close(pipefd[0]);
    int status = 0;
    if (waitpid(pid, &status, 0) < 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0) {
        return -1;
    }
    return 0;
}

static void test_release_cc_wrapper_negative_control(void)
{
    char wrapper_path[512];
    const char *src = __FILE__;
    const char *slash = strrchr(src, '/');
    if (slash != NULL) {
        size_t dirlen = (size_t)(slash - src);
        snprintf(wrapper_path, sizeof(wrapper_path),
                 "%.*s/../../crypto_custody/scripts/test_cc_wrapper.sh",
                 (int)dirlen, src);
    } else {
        snprintf(wrapper_path, sizeof(wrapper_path),
                 "../../crypto_custody/scripts/test_cc_wrapper.sh");
    }
    if (access(wrapper_path, X_OK) != 0) {
        /* Fallback when compiled from repo root */
        snprintf(wrapper_path, sizeof(wrapper_path),
                 "libs/crypto_custody/scripts/test_cc_wrapper.sh");
    }
    CHECK(access(wrapper_path, X_OK) == 0, "B-20 release guard: locate executable test_cc_wrapper.sh");
    if (access(wrapper_path, X_OK) != 0) {
        return;
    }

    char out[512];
    /* Case 1: SELUNE_RELEASE_BUILD=1 env + debug test path -> ZERO test hooks! */
    {
        const char *extra[] = { "-o", "/repo/_build/native/debug/test/foo.o", "-c", "foo.c", NULL };
        CHECK(run_wrapper_probe(wrapper_path, "1", extra, out, sizeof(out)) == 0 &&
              strstr(out, "SELUNE_CUSTODY_TEST_HOOKS") == NULL &&
              strstr(out, "-DSELUNE_RELEASE_BUILD") != NULL,
              "B-20 release guard: SELUNE_RELEASE_BUILD=1 blocks test hooks even for _build/*/debug/test/*");
    }
    /* Case 2: -DSELUNE_RELEASE_BUILD arg + debug test path -> ZERO test hooks! */
    {
        const char *extra[] = { "-DSELUNE_RELEASE_BUILD", "-o", "/repo/_build/native/debug/test/foo.o", "-c", "foo.c", NULL };
        CHECK(run_wrapper_probe(wrapper_path, NULL, extra, out, sizeof(out)) == 0 &&
              strstr(out, "SELUNE_CUSTODY_TEST_HOOKS") == NULL,
              "B-20 release guard: -DSELUNE_RELEASE_BUILD arg blocks test hooks even for _build/*/debug/test/*");
    }
    /* Case 3: /release/test/ output path -> ZERO test hooks! */
    {
        const char *extra[] = { "-o", "/repo/_build/native/release/test/foo.o", "-c", "foo.c", NULL };
        CHECK(run_wrapper_probe(wrapper_path, NULL, extra, out, sizeof(out)) == 0 &&
              strstr(out, "SELUNE_CUSTODY_TEST_HOOKS") == NULL &&
              strstr(out, "-DSELUNE_RELEASE_BUILD") != NULL,
              "B-20 release guard: _build/*/release/test/* blocks test hooks and injects -DSELUNE_RELEASE_BUILD");
    }
    /* Case 4: checkout under /test/ directory compiling production build -> ZERO test hooks! */
    {
        const char *extra[] = { "-o", "/home/user/test/selune/_build/native/debug/build/foo.o", "-c", "foo.c", NULL };
        CHECK(run_wrapper_probe(wrapper_path, NULL, extra, out, sizeof(out)) == 0 &&
              strstr(out, "SELUNE_CUSTODY_TEST_HOOKS") == NULL &&
              strstr(out, "-DSELUNE_RELEASE_BUILD") != NULL,
              "B-20 path anchor: non-anchored /test/ checkout dir NEVER receives test hooks");
    }
    /* Case 5 (positive control): debug _build/<target>/debug/test/ with no release flag DOES inject hooks */
    {
        const char *extra[] = { "-o", "/repo/_build/native/debug/test/foo.o", "-c", "foo.c", NULL };
        CHECK(run_wrapper_probe(wrapper_path, NULL, extra, out, sizeof(out)) == 0 &&
              strstr(out, "-DSELUNE_CUSTODY_TEST_HOOKS") != NULL,
              "B-20 path anchor positive: anchored _build/*/debug/test/* in debug mode injects -DSELUNE_CUSTODY_TEST_HOOKS");
    }
}

int main(void)
{
    long ps = sysconf(_SC_PAGESIZE);
    size_t page_sz = (ps > 0L) ? (size_t)ps : 4096U;
    size_t ws_sz = ((sizeof(sfj_arm64_sign_ws_t) + page_sz - 1U) / page_sz) * page_sz;
    size_t ws_map_sz = ws_sz + 2U * page_sz;

    void *ws_map = mmap(NULL, ws_map_sz, PROT_NONE,
                        MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (ws_map == MAP_FAILED) {
        perror("mmap ws");
        return 1;
    }
    void *ws_mem = (void *)((uint8_t *)ws_map + page_sz);
    if (mprotect(ws_mem, ws_sz, PROT_READ | PROT_WRITE) != 0) {
        perror("mprotect ws");
        munmap(ws_map, ws_map_sz);
        return 1;
    }
    (void)mlock(ws_mem, ws_sz);
    memset(ws_mem, 0, ws_sz);
    sfj_arm64_sign_ws_t *ws = (sfj_arm64_sign_ws_t *)ws_mem;

    void *prot_none_page = mmap(NULL, page_sz, PROT_NONE,
                                MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    if (prot_none_page == MAP_FAILED) {
        perror("mmap prot_none");
        munlock(ws_mem, ws_sz);
        munmap(ws_map, ws_map_sz);
        return 1;
    }

    test_sfc023_portable_helpers();
#if defined(__aarch64__) && defined(SFJ_TEST_HOOKS)
    test_sfc025_feat_dit_fail_closed(ws, prot_none_page);
    test_standalone_arm64_wrapper_parity(prot_none_page);
#endif
    test_sfc026_signal_masking(ws, prot_none_page);
    test_host_fault_signal_posture(ws, prot_none_page);
    test_arm64_ws_below_guard_and_post_return_posture(ws);
    test_release_cc_wrapper_negative_control();

    (void)munlock(ws_mem, ws_sz);
    (void)munmap(ws_map, ws_map_sz);
    (void)munmap(prot_none_page, page_sz);

    printf("SFC_HARDENING_SUMMARY: passed=%d failed=%d total=%d\n",
           g_pass, g_fail, g_pass + g_fail);
    return (g_fail == 0) ? 0 : 1;
}
