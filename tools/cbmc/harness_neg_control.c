/*
 * CBMC Negative Control Harness (MUST BE REFUTED BY CBMC)
 *
 * Injects a deliberate 1-bit off-by-one boundary defect into RFC 6979 candidate
 * selection: accepting `cand <= order` instead of strict `cand < order` (by
 * adding `cand == order` into the validity predicate).
 *
 * Against the exact SF-01 postcondition ("cand >= order MUST be rejected"),
 * CBMC MUST exit non-zero (exit code 10, VERIFICATION FAILED) and synthesize
 * the exact 256-bit counterexample `cand == CURVE_ORDER_SECP256K1.order`.
 *
 * Purpose: proves the CBMC verification harness and assertion pipeline are
 * non-vacuous and catch 1-bit cryptographic boundary regressions.
 */

#include <stddef.h>
#include <stdint.h>

#include "mbcrypto.c"

void explicit_bzero(void *s, size_t n) {
    volatile unsigned char *p = (volatile unsigned char *)s;
    for (size_t i = 0U; i < n; ++i) {
        p[i] = 0U;
    }
}

extern uint8_t nondet_u8(void);
extern uint32_t nondet_u32(void);
extern uint64_t nondet_u64(void);

static int ref_u256_lt(const uint64_t a[4], const uint64_t b[4]) {
    if (a[3] != b[3]) return a[3] < b[3];
    if (a[2] != b[2]) return a[2] < b[2];
    if (a[1] != b[1]) return a[1] < b[1];
    return a[0] < b[0];
}

/* Deliberately defective mutant of mbcrypto_rfc6979_select_candidate_ct:
 * accepts cand <= order (off-by-one at cand == order) instead of cand < order. */
static void buggy_rfc6979_select_candidate_off_by_one(
    uint8_t k_out[32],
    const uint8_t cand_v[32],
    const uint64_t order[4],
    uint32_t retry_idx,
    uint32_t *accepted,
    uint64_t *found_mask)
{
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

    /* INJECTED 1-BIT OFF-BY-ONE DEFECT: accept cand == order as well as cand < order. */
    uint64_t eq_diff =
        (c0 ^ order[0]) | (c1 ^ order[1]) | (c2 ^ order[2]) | (c3 ^ order[3]);
    uint64_t is_eq_order = 1ULL ^ ((eq_diff | (0ULL - eq_diff)) >> 63);
    uint64_t le_order = borrow | is_eq_order;

    uint64_t valid = is_nz & le_order;
    uint64_t acc_xor = (uint64_t)(*accepted) ^ (uint64_t)retry_idx;
    uint64_t eq_retry = 1ULL ^ (((acc_xor | (0ULL - acc_xor)) >> 63) & 1ULL);
    uint64_t not_found = 1ULL ^ (*found_mask & 1ULL);
    uint64_t take = valid & eq_retry & not_found;
    uint64_t take_mask = 0ULL - take;
    uint64_t keep_mask = ~take_mask;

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

int main(void) {
    uint8_t k_out[32];
    uint8_t cand_v[32];
    uint64_t cand[4];
    for (size_t i = 0U; i < 32U; ++i) {
        k_out[i] = 0U;
        cand_v[i] = nondet_u8();
    }

    const uint64_t *order = CURVE_ORDER_SECP256K1.n;
    uint32_t accepted = 0U;
    uint64_t found_mask = 0ULL;

    buggy_rfc6979_select_candidate_off_by_one(
        k_out, cand_v, order, 0U, &accepted, &found_mask);

    load_u256_be_to_le4(cand_v, cand);
    if (!ref_u256_lt(cand, order)) {
        __CPROVER_assert(
            accepted == 0U && found_mask == 0ULL,
            "NEG_CONTROL_EXPECTED_FAILURE: cand >= order must never be accepted");
    }
    return 0;
}
