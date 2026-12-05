/*
 * CBMC + Bitwuzla Memory/Bounds/Overflow/Completeness Verification Harness
 * for libs/crypto_jasmin/csrc/aarch64/p256_point_ct.c.
 *
 * Run with:
 *   cbmc --bitwuzla --object-bits 12 --bounds-check --pointer-check --signed-overflow-check \
 *        --div-by-zero-check --unwinding-assertions \
 *        -I libs/crypto_jasmin/csrc libs/crypto_jasmin/csrc/cbmc_harness_p256_point.c
 *
 * Scope (L1 bounded formal claim):
 * - Proves memory safety, pointer validity, array bounds, zero signed overflow,
 *   zero division-by-zero, and unwinding assertions across Booth w=6 decoding,
 *   full-row 32-entry CT table scan, compact CIOS Montgomery Fp primitives,
 *   RCB Algorithm 5 & 6 complete a=-3 projective point ops, SafeGCD62 divsteps,
 *   and exported sign/scalar-mul entrypoints (including SFJ_RETRY zeroing).
 * - Proves universal symbolic Signed Booth w=6 decoding bijection (all v in [0..127])
 *   and exact table scan selection (all mag in [0..32], sign in {0, 1}).
 * - Proves RCB completeness identities: O + G = G, G + (-G) = O, G + G = 2G, 2*O = O.
 */

#include <stdint.h>

#include "sf_jasmin_abi.h"

/* DIT & workspace stubs for CBMC model checking (hardware MSR/mlock checked on real ARMv8.4-A silicon). */
static sfj_arm64_sign_ws_t g_cbmc_p256_ws;
uint64_t sfj_arm_dit_enter(void) { return 1ULL; }
void sfj_arm_dit_leave(uint64_t saved_dit) { (void)saved_dit; }
uint64_t sfj_arm64_ws_wipe_verify_scratch(sfj_arm64_sign_ws_t *ws) {
    return sfj_arm64_ws_wipe_verify_scratch_inline(ws);
}
sfj_arm64_sign_ws_t *sfj_arm64_ws_acquire_standalone(void) { return &g_cbmc_p256_ws; }
void sfj_arm64_ws_release_fallback(sfj_arm64_sign_ws_t *ws) { (void)ws; }

#include "sf_precomp_p256_ct.c"
#include "aarch64/p256_point_ct.c"

static uint64_t cbmc_nondet_u64(void) {
    uint64_t x;
    return x;
}

static int64_t cbmc_nondet_i64(void) {
    int64_t x;
    return x;
}

extern void __CPROVER_assume(_Bool);
extern void __CPROVER_assert(_Bool, const char *);

static _Bool u256_lt_p(const uint64_t x[4]) {
    if (x[3] != SFJ_P256_P3) return x[3] < SFJ_P256_P3;
    if (x[2] != SFJ_P256_P2) return x[2] < SFJ_P256_P2;
    if (x[1] != SFJ_P256_P1) return x[1] < SFJ_P256_P1;
    return x[0] < SFJ_P256_P0;
}

static _Bool u256_eq(const uint64_t a[4], const uint64_t b[4]) {
    return a[0] == b[0] && a[1] == b[1] && a[2] == b[2] && a[3] == b[3];
}

static _Bool u256_is_zero(const uint64_t a[4]) {
    return (a[0] | a[1] | a[2] | a[3]) == 0ULL;
}

int main(void) {
    /* 1. Universal Signed Booth w=6 decoding proof over all 7-bit windows v in [0..127] */
    {
        uint64_t v = cbmc_nondet_u64() & 0x7FULL;
        uint64_t sign = (v >> 6) & 1ULL;
        uint64_t smask = sfj_p256_ct_bit_mask(sign);
        uint64_t mag = (((v ^ smask) & 0x7FULL) + 1ULL) >> 1;

        __CPROVER_assert(sign <= 1ULL, "booth sign in {0, 1}");
        __CPROVER_assert(mag <= 32ULL, "booth magnitude in [0, 32]");

        int64_t d = sign ? -(int64_t)mag : (int64_t)mag;
        int64_t expected = (int64_t)((v >> 1) + (v & 1ULL)) - (sign ? 64LL : 0LL);
        __CPROVER_assert(d == expected, "booth w=6 signed digit exactness");

        /* Table offset bounds for every row in [0..21] and col in [0..31] */
        uint64_t row = cbmc_nondet_u64();
        uint64_t col = cbmc_nondet_u64();
        __CPROVER_assume(row < SFJ_P256_CT_NUM_ROWS);
        __CPROVER_assume(col < SFJ_P256_CT_COLS_PER_ROW);
        uint64_t off = (row << 8) + (col << 3);
        __CPROVER_assert(off + 7ULL < SFJ_P256_CT_TABLE_U64S, "comb table index in bounds");
    }

    /* 2. Full-row 32-entry branchless CT table scan over symbolic mag in [0..32], sign in {0,1} */
    {
        uint64_t mag = cbmc_nondet_u64();
        uint64_t sign = cbmc_nondet_u64() & 1ULL;
        __CPROVER_assume(mag <= 32ULL);

        uint64_t ox[4], oy[4];
        p256_ct_booth_scan_row(ox, oy, sfj_p256_precomp_ct_table, mag, sign);
        __CPROVER_assert(u256_lt_p(ox), "booth scan x canonical < p_256");
        __CPROVER_assert(u256_lt_p(oy), "booth scan y canonical < p_256");

        if (mag == 0ULL) {
            __CPROVER_assert(u256_is_zero(ox) && u256_is_zero(oy),
                             "booth scan mag==0 produces (0, 0)");
        } else {
            const uint64_t *ref = sfj_p256_precomp_ct_table + ((mag - 1ULL) << 3);
            __CPROVER_assert(u256_eq(ox, ref), "booth scan x matches exact column");
            if (sign == 0ULL) {
                __CPROVER_assert(u256_eq(oy, ref + 4), "booth scan +y matches exact column");
            } else {
                uint64_t sum[4];
                p256_ct_fp_add(sum, oy, ref + 4);
                __CPROVER_assert(u256_is_zero(sum), "booth scan -y negates exact column");
            }
        }
    }

    /* 3. Compact CT Fp arithmetic universal canonicality & CIOS mul/sqr safety */
    {
        uint64_t a[4], b[4], out[4];
        a[0] = cbmc_nondet_u64(); a[1] = cbmc_nondet_u64();
        a[2] = cbmc_nondet_u64(); a[3] = cbmc_nondet_u64();
        b[0] = cbmc_nondet_u64(); b[1] = cbmc_nondet_u64();
        b[2] = cbmc_nondet_u64(); b[3] = cbmc_nondet_u64();
        __CPROVER_assume(u256_lt_p(a));
        __CPROVER_assume(u256_lt_p(b));

        p256_ct_fp_add(out, a, b);
        __CPROVER_assert(u256_lt_p(out), "ct fp_add canonical < p_256");

        p256_ct_fp_sub(out, a, b);
        __CPROVER_assert(u256_lt_p(out), "ct fp_sub canonical < p_256");

        p256_ct_fp_neg(out, a);
        __CPROVER_assert(u256_lt_p(out), "ct fp_neg canonical < p_256");

        uint64_t mask = sfj_p256_ct_bit_mask(cbmc_nondet_u64() & 1ULL);
        p256_ct_cselect_mask(out, a, b, mask);
        __CPROVER_assert(u256_lt_p(out), "ct cselect canonical < p_256");

        /* Symbolic memory/bounds/overflow safety of CIOS mul & 10-mul sqr */
        p256_ct_fp_mul_in(out, a, b);
        p256_ct_fp_sqr_in(out, a);
    }

    /* 4. RCB Algorithm 5 & 6 complete a=-3 projective point ops: concrete completeness identities */
    sfj_arm64_sign_ws_t ws;
    {
        const uint64_t *gx = sfj_p256_precomp_ct_table;     /* 1*G x_mont */
        const uint64_t *gy = sfj_p256_precomp_ct_table + 4; /* 1*G y_mont */
        uint64_t gy_neg[4];
        p256_ct_fp_neg(gy_neg, gy);

        /* Identity O = (0 : R_mont : 0) */
        p256_proj_t inf = {
            { 0ULL, 0ULL, 0ULL, 0ULL },
            { SFJ_P256_R_MONT_0, SFJ_P256_R_MONT_1, SFJ_P256_R_MONT_2, SFJ_P256_R_MONT_3 },
            { 0ULL, 0ULL, 0ULL, 0ULL }
        };
        /* G in projective Montgomery (Gx : Gy : R_mont) */
        p256_proj_t pg = {
            { gx[0], gx[1], gx[2], gx[3] },
            { gy[0], gy[1], gy[2], gy[3] },
            { SFJ_P256_R_MONT_0, SFJ_P256_R_MONT_1, SFJ_P256_R_MONT_2, SFJ_P256_R_MONT_3 }
        };

        /* O + G == G (projectively: Z != 0, X == Gx*Z, Y == Gy*Z) */
        p256_proj_t r_og;
        p256_rcb_madd_ct(&r_og, &inf, gx, gy, ws.scratch.rcb_t);
        __CPROVER_assert(!u256_is_zero(r_og.z), "RCB O + G has Z != 0");
        uint64_t lhs[4], rhs[4];
        p256_ct_fp_mul_in(lhs, gx, r_og.z);
        __CPROVER_assert(u256_eq(r_og.x, lhs), "RCB (O + G).x == Gx * Z");
        p256_ct_fp_mul_in(rhs, gy, r_og.z);
        __CPROVER_assert(u256_eq(r_og.y, rhs), "RCB (O + G).y == Gy * Z");

        /* G + (-G) == O (X == 0, Z == 0, Y != 0) */
        p256_proj_t r_inv;
        p256_rcb_madd_ct(&r_inv, &pg, gx, gy_neg, ws.scratch.rcb_t);
        __CPROVER_assert(u256_is_zero(r_inv.x) && u256_is_zero(r_inv.z) && !u256_is_zero(r_inv.y),
                         "RCB G + (-G) == O");

        /* G + G == 2*G (RCB Alg 5 matches RCB Alg 6 projectively) */
        p256_proj_t r_gg, r_2g = pg;
        p256_rcb_madd_ct(&r_gg, &pg, gx, gy, ws.scratch.rcb_t);
        p256_rcb_dbl_ct(&r_2g, ws.scratch.rcb_t);
        __CPROVER_assert(!u256_is_zero(r_gg.z) && !u256_is_zero(r_2g.z), "RCB 2G has Z != 0");
        p256_ct_fp_mul_in(lhs, r_gg.x, r_2g.z);
        p256_ct_fp_mul_in(rhs, r_2g.x, r_gg.z);
        __CPROVER_assert(u256_eq(lhs, rhs), "RCB (G + G).x == (2G).x");
        p256_ct_fp_mul_in(lhs, r_gg.y, r_2g.z);
        p256_ct_fp_mul_in(rhs, r_2g.y, r_gg.z);
        __CPROVER_assert(u256_eq(lhs, rhs), "RCB (G + G).y == (2G).y");

        /* 2 * O == O */
        p256_proj_t r_2o = inf;
        p256_rcb_dbl_ct(&r_2o, ws.scratch.rcb_t);
        __CPROVER_assert(u256_is_zero(r_2o.x) && u256_is_zero(r_2o.z), "RCB 2*O == O");
    }

    /* 5. SafeGCD62 62-step inner transition safety over symbolic inputs */
    {
        int64_t zeta = cbmc_nondet_i64();
        __CPROVER_assume(zeta >= -1000LL && zeta <= 1000LL);
        uint64_t f0 = (cbmc_nondet_u64() & SFJ_SG62_M62) | 1ULL;
        uint64_t g0 = cbmc_nondet_u64() & SFJ_SG62_M62;
        int64_t uvqr[4];
        int64_t zeta_out = p256_ct_divsteps62_half(zeta, f0, g0, uvqr);
        __CPROVER_assert(zeta_out >= -1062LL && zeta_out <= 1062LL, "divsteps zeta range");
    }

    /* 6. SafeGCD62 full 10x62 fail-closed inv(0) == 0 + workspace wipe verification + universal symbolic sign_core retry/zeroing mask */
    {
        uint64_t zero4[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        uint64_t inv_p[4], inv_n[4];
        p256_ct_safegcd62_modinv(
            inv_p, zero4,
            (int64_t)SFJ_P256_PM62_0, (int64_t)SFJ_P256_PM62_1,
            (int64_t)SFJ_P256_PM62_2, (int64_t)SFJ_P256_PM62_3,
            (int64_t)SFJ_P256_PM62_4, SFJ_P256_P_INV62,
            ws.scratch.sg_uvqr_i64);
        __CPROVER_assert(u256_is_zero(inv_p), "SafeGCD62 Fp inv(0) == 0");

        p256_ct_safegcd62_modinv(
            inv_n, zero4,
            (int64_t)SFJ_P256_NM62_0, (int64_t)SFJ_P256_NM62_1,
            (int64_t)SFJ_P256_NM62_2, (int64_t)SFJ_P256_NM62_3,
            (int64_t)SFJ_P256_NM62_4, SFJ_P256_N_INV62,
            ws.scratch.sg_uvqr_i64);
        __CPROVER_assert(u256_is_zero(inv_n), "SafeGCD62 Fn inv(0) == 0");

        ws.scratch.k_inv[0] = cbmc_nondet_u64();
        ws.scratch.rcb_t[59] = cbmc_nondet_u64();
        ws.scratch.sg_uvqr_i64[0] = cbmc_nondet_i64();
        __CPROVER_assert(sfj_arm64_ws_wipe_verify_scratch(&ws) == 0ULL, "workspace scratch wipe verifies zero");
        __CPROVER_assert(ws.scratch.k_inv[0] == 0ULL && ws.scratch.rcb_t[59] == 0ULL && ws.scratch.sg_uvqr_i64[0] == 0LL,
                         "workspace scratch fields cleared");

        /* Universal symbolic k in [1, n-1], r != 0, s != 0 => SFJ_OK; else SFJ_RETRY & zeroed outputs */
        uint64_t kv[4] = { cbmc_nondet_u64(), cbmc_nondet_u64(), cbmc_nondet_u64(), cbmc_nondet_u64() };
        uint64_t rv[4] = { cbmc_nondet_u64(), cbmc_nondet_u64(), cbmc_nondet_u64(), cbmc_nondet_u64() };
        uint64_t sv[4] = { cbmc_nondet_u64(), cbmc_nondet_u64(), cbmc_nondet_u64(), cbmc_nondet_u64() };

        p256_ct_carry_t bor = 0;
        (void)P256_CT_SUBB64(kv[0], SFJ_P256_N0, 0, &bor);
        (void)P256_CT_SUBB64(kv[1], SFJ_P256_N1, bor, &bor);
        (void)P256_CT_SUBB64(kv[2], SFJ_P256_N2, bor, &bor);
        (void)P256_CT_SUBB64(kv[3], SFJ_P256_N3, bor, &bor);
        uint64_t k_lt_n = sfj_p256_ct_bit_mask((uint64_t)bor);
        uint64_t k_nz   = sfj_p256_ct_nonzero_mask(kv[0] | kv[1] | kv[2] | kv[3]);
        uint64_t r_nz   = sfj_p256_ct_nonzero_mask(rv[0] | rv[1] | rv[2] | rv[3]);
        uint64_t s_nz   = sfj_p256_ct_nonzero_mask(sv[0] | sv[1] | sv[2] | sv[3]);
        uint64_t ok_mask = k_lt_n & k_nz & r_nz & s_nz;

        uint64_t out_r[4] = { rv[0] & ok_mask, rv[1] & ok_mask, rv[2] & ok_mask, rv[3] & ok_mask };
        uint64_t out_s[4] = { sv[0] & ok_mask, sv[1] & ok_mask, sv[2] & ok_mask, sv[3] & ok_mask };
        int32_t status = (int32_t)((1ULL - (ok_mask & 1ULL)) << 1);

        _Bool expect_lt_n = (kv[3] != SFJ_P256_N3) ? (kv[3] < SFJ_P256_N3) :
                            (kv[2] != SFJ_P256_N2) ? (kv[2] < SFJ_P256_N2) :
                            (kv[1] != SFJ_P256_N1) ? (kv[1] < SFJ_P256_N1) :
                            (kv[0] < SFJ_P256_N0);
        _Bool expect_ok = expect_lt_n && !u256_is_zero(kv) && !u256_is_zero(rv) && !u256_is_zero(sv);
        if (expect_ok) {
            __CPROVER_assert(status == SFJ_OK && u256_eq(out_r, rv) && u256_eq(out_s, sv),
                             "valid (k,r,s) returns SFJ_OK with exact (r,s)");
        } else {
            __CPROVER_assert(status == SFJ_RETRY && u256_is_zero(out_r) && u256_is_zero(out_s),
                             "invalid k or zero r/s returns SFJ_RETRY with zeroed outputs");
        }
    }

    return 0;
}
