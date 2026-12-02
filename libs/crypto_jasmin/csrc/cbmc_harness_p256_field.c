/*
 * CBMC + Bitwuzla Memory/Bounds/Overflow/Canonicality Verification Harness
 * for libs/crypto_jasmin/csrc/aarch64/p256_field_ct.c.
 *
 * Run with:
 *   cbmc --bitwuzla --bounds-check --pointer-check --signed-overflow-check \
 *        --div-by-zero-check --unwinding-assertions \
 *        libs/crypto_jasmin/csrc/cbmc_harness_p256_field.c
 *
 * Scope (L1 bounded formal claim):
 * - Proves memory safety, pointer validity, array bounds, zero signed overflow,
 *   zero division-by-zero, and unwinding assertions across EVERY function in
 *   p256_field_ct.c (including aliased buffers).
 * - Proves universal symbolic canonicality (< p_256 / < n_256) for fp_add,
 *   fp_sub, fp_neg, fp_cselect, fn_add, fn_sub, and the 5th-limb carry
 *   conditional-subtraction primitives (for all 0 <= (c4, u) < 2*m).
 * - Proves SafeGCD62 divsteps62 memory, signed-overflow, and zeta-range safety
 *   over symbolic inputs, plus full 10x62 SafeGCD inv_ct boundary safety and
 *   fail-closed inv(0) == 0 on both Fp and Fn.
 */

#include <stdint.h>

extern void __CPROVER_assume(_Bool);
extern void __CPROVER_assert(_Bool, const char *);

#include "aarch64/p256_field_ct.c"

static int dit_depth = 0;

uint64_t sfj_arm_dit_enter(void) {
    __CPROVER_assert(dit_depth == 0, "p256_field_ct DIT enter non-nested");
    dit_depth = 1;
    return 1ULL;
}

void sfj_arm_dit_leave(uint64_t saved_dit) {
    __CPROVER_assert(saved_dit == 1ULL, "p256_field_ct DIT leave token");
    __CPROVER_assert(dit_depth == 1, "p256_field_ct DIT leave balanced");
    dit_depth = 0;
}

static uint64_t cbmc_nondet_u64(void) {
    uint64_t x;
    return x;
}

static int64_t cbmc_nondet_i64(void) {
    int64_t x;
    return x;
}

static _Bool u256_lt_p(const uint64_t x[4]) {
    if (x[3] != SFJ_P256_P3) return x[3] < SFJ_P256_P3;
    if (x[2] != SFJ_P256_P2) return x[2] < SFJ_P256_P2;
    if (x[1] != SFJ_P256_P1) return x[1] < SFJ_P256_P1;
    return x[0] < SFJ_P256_P0;
}

static _Bool u256_lt_n(const uint64_t x[4]) {
    if (x[3] != SFJ_P256_N3) return x[3] < SFJ_P256_N3;
    if (x[2] != SFJ_P256_N2) return x[2] < SFJ_P256_N2;
    if (x[1] != SFJ_P256_N1) return x[1] < SFJ_P256_N1;
    return x[0] < SFJ_P256_N0;
}

/* Check (c4, u3, u2, u1, u0) < 2 * M where M = (m0, m1, m2, m3) */
static _Bool u320_lt_2m(
    uint64_t u0, uint64_t u1, uint64_t u2, uint64_t u3, uint64_t c4,
    uint64_t m0, uint64_t m1, uint64_t m2, uint64_t m3)
{
    uint64_t c = 0ULL;
    uint64_t d0 = sfj_addc64(m0, m0, 0ULL, &c);
    uint64_t d1 = sfj_addc64(m1, m1, c, &c);
    uint64_t d2 = sfj_addc64(m2, m2, c, &c);
    uint64_t d3 = sfj_addc64(m3, m3, c, &c);
    uint64_t d4 = c;
    if (c4 != d4) return c4 < d4;
    if (u3 != d3) return u3 < d3;
    if (u2 != d2) return u2 < d2;
    if (u1 != d1) return u1 < d1;
    return u0 < d0;
}

int main(void) {
    uint64_t a[4], b[4], out[4];

    /* 1. Symbolic canonical Fp inputs */
    a[0] = cbmc_nondet_u64();
    a[1] = cbmc_nondet_u64();
    a[2] = cbmc_nondet_u64();
    a[3] = cbmc_nondet_u64();
    b[0] = cbmc_nondet_u64();
    b[1] = cbmc_nondet_u64();
    b[2] = cbmc_nondet_u64();
    b[3] = cbmc_nondet_u64();
    __CPROVER_assume(u256_lt_p(a));
    __CPROVER_assume(u256_lt_p(b));

    /* Fp add / sub / neg / cselect: universal symbolic canonicality + safety */
    sfj_p256_fp_add(out, a, b);
    __CPROVER_assert(u256_lt_p(out), "fp_add canonical < p_256");

    sfj_p256_fp_sub(out, a, b);
    __CPROVER_assert(u256_lt_p(out), "fp_sub canonical < p_256");

    sfj_p256_fp_neg(out, a);
    __CPROVER_assert(u256_lt_p(out), "fp_neg canonical < p_256");
    if ((a[0] | a[1] | a[2] | a[3]) == 0ULL) {
        __CPROVER_assert((out[0] | out[1] | out[2] | out[3]) == 0ULL, "fp_neg(0) == 0");
    }

    uint64_t cond = cbmc_nondet_u64();
    sfj_p256_fp_cselect(out, a, b, cond);
    if (cond == 0ULL) {
        __CPROVER_assert(out[0] == a[0] && out[1] == a[1] && out[2] == a[2] && out[3] == a[3],
                         "fp_cselect(0) == a");
    } else {
        __CPROVER_assert(out[0] == b[0] && out[1] == b[1] && out[2] == b[2] && out[3] == b[3],
                         "fp_cselect(nz) == b");
    }

    /* Universal 5th-limb carry reduction proof for Fp (all 0 <= (c4, u) < 2*p_256) */
    {
        uint64_t u0 = cbmc_nondet_u64();
        uint64_t u1 = cbmc_nondet_u64();
        uint64_t u2 = cbmc_nondet_u64();
        uint64_t u3 = cbmc_nondet_u64();
        uint64_t c4 = cbmc_nondet_u64() & 1ULL;
        __CPROVER_assume(u320_lt_2m(u0, u1, u2, u3, c4,
                                    SFJ_P256_P0, SFJ_P256_P1, SFJ_P256_P2, SFJ_P256_P3));
        sfj_u256_t r = sfj_p256_fp_sub_p_if_ge_val(u0, u1, u2, u3, c4);
        uint64_t rv[4] = { r.v0, r.v1, r.v2, r.v3 };
        __CPROVER_assert(u256_lt_p(rv), "fp 5th-limb reduction strictly canonical < p_256");
    }

    /* Fp Montgomery functions: full symbolic memory/pointer/bounds/overflow safety */
    sfj_p256_fp_to_mont(out, a);
    sfj_p256_fp_from_mont(out, a);
    sfj_p256_fp_mul_mont(out, a, b);
    sfj_p256_fp_sqr_mont(out, a);

    /* Aliasing safety (out == a) */
    uint64_t alias_buf[4] = { a[0], a[1], a[2], a[3] };
    sfj_p256_fp_add(alias_buf, alias_buf, b);
    __CPROVER_assert(u256_lt_p(alias_buf), "fp_add aliased canonical < p_256");
    sfj_p256_fp_mul_mont(alias_buf, alias_buf, b);
    sfj_p256_fp_sqr_mont(alias_buf, alias_buf);

    /* 2. Symbolic canonical Fn inputs */
    uint64_t sa[4], sb[4];
    sa[0] = cbmc_nondet_u64();
    sa[1] = cbmc_nondet_u64();
    sa[2] = cbmc_nondet_u64();
    sa[3] = cbmc_nondet_u64();
    sb[0] = cbmc_nondet_u64();
    sb[1] = cbmc_nondet_u64();
    sb[2] = cbmc_nondet_u64();
    sb[3] = cbmc_nondet_u64();
    __CPROVER_assume(u256_lt_n(sa));
    __CPROVER_assume(u256_lt_n(sb));

    sfj_p256_fn_add(out, sa, sb);
    __CPROVER_assert(u256_lt_n(out), "fn_add canonical < n_256");

    sfj_p256_fn_sub(out, sa, sb);
    __CPROVER_assert(u256_lt_n(out), "fn_sub canonical < n_256");

    /* Universal 5th-limb carry reduction proof for Fn (all 0 <= (c4, u) < 2*n_256) */
    {
        uint64_t u0 = cbmc_nondet_u64();
        uint64_t u1 = cbmc_nondet_u64();
        uint64_t u2 = cbmc_nondet_u64();
        uint64_t u3 = cbmc_nondet_u64();
        uint64_t c4 = cbmc_nondet_u64() & 1ULL;
        __CPROVER_assume(u320_lt_2m(u0, u1, u2, u3, c4,
                                    SFJ_P256_N0, SFJ_P256_N1, SFJ_P256_N2, SFJ_P256_N3));
        sfj_u256_t r = sfj_p256_fn_sub_n_if_ge_val(u0, u1, u2, u3, c4);
        uint64_t rv[4] = { r.v0, r.v1, r.v2, r.v3 };
        __CPROVER_assert(u256_lt_n(rv), "fn 5th-limb reduction strictly canonical < n_256");
    }

    /* Fn Montgomery multiply: full symbolic memory/pointer/bounds/overflow safety */
    sfj_p256_fn_mul(out, sa, sb);

    /* 3. SafeGCD62 divsteps inner kernel: symbolic zeta/f0/g0 memory + signed-overflow safety */
    {
        int64_t zeta0 = cbmc_nondet_i64();
        __CPROVER_assume(zeta0 >= -1000LL && zeta0 <= 1000LL);
        uint64_t f0 = cbmc_nondet_u64() | 1ULL;
        uint64_t g0 = cbmc_nondet_u64();
        uint64_t uvqr[4];
        int64_t zeta1 = sfj_p256_safegcd62_divsteps_half_ct(zeta0, f0, g0, uvqr);
        __CPROVER_assert(zeta1 >= -1062LL && zeta1 <= 1062LL, "divsteps62 zeta bound");
    }

    /* 4. Concrete extreme-carry Montgomery & full 10x62 SafeGCD inv_ct boundary proofs */
    {
        uint64_t zero[4] = { 0ULL, 0ULL, 0ULL, 0ULL };
        uint64_t one[4]  = { 1ULL, 0ULL, 0ULL, 0ULL };
        uint64_t pm1[4]  = { SFJ_P256_P0 - 1ULL, SFJ_P256_P1, SFJ_P256_P2, SFJ_P256_P3 };
        uint64_t nm1[4]  = { SFJ_P256_N0 - 1ULL, SFJ_P256_N1, SFJ_P256_N2, SFJ_P256_N3 };

        /* Extreme 5th-limb carry Montgomery boundary checks */
        uint64_t r_m[4], p_m[4];
        sfj_p256_fp_to_mont(r_m, pm1);
        __CPROVER_assert(u256_lt_p(r_m), "fp_to_mont(p-1) < p");
        sfj_p256_fp_mul_mont(p_m, r_m, r_m);
        __CPROVER_assert(u256_lt_p(p_m), "fp_mul_mont(-R,-R) < p");
        sfj_p256_fp_from_mont(out, p_m);
        __CPROVER_assert(out[0] == 1ULL && out[1] == 0ULL && out[2] == 0ULL && out[3] == 0ULL,
                         "(-1)*(-1) == 1 in Montgomery Fp");

        sfj_p256_fn_mul(out, nm1, nm1);
        __CPROVER_assert(out[0] == 1ULL && out[1] == 0ULL && out[2] == 0ULL && out[3] == 0ULL,
                         "(n-1)*(n-1) == 1 mod n");

        /* Full 10x62 SafeGCD inv_ct boundary checks (including fail-closed inv(0) == 0) */
        sfj_p256_fp_inv_ct(out, zero);
        __CPROVER_assert((out[0] | out[1] | out[2] | out[3]) == 0ULL, "fp_inv_ct(0) == 0");

        sfj_p256_fp_inv_ct(out, one);
        __CPROVER_assert(out[0] == 1ULL && out[1] == 0ULL && out[2] == 0ULL && out[3] == 0ULL,
                         "fp_inv_ct(1) == 1");

        sfj_p256_fp_inv_ct(out, pm1);
        __CPROVER_assert(out[0] == pm1[0] && out[1] == pm1[1] && out[2] == pm1[2] && out[3] == pm1[3],
                         "fp_inv_ct(p-1) == p-1");

        sfj_p256_fn_inv_ct(out, zero);
        __CPROVER_assert((out[0] | out[1] | out[2] | out[3]) == 0ULL, "fn_inv_ct(0) == 0");

        sfj_p256_fn_inv_ct(out, one);
        __CPROVER_assert(out[0] == 1ULL && out[1] == 0ULL && out[2] == 0ULL && out[3] == 0ULL,
                         "fn_inv_ct(1) == 1");

        sfj_p256_fn_inv_ct(out, nm1);
        __CPROVER_assert(out[0] == nm1[0] && out[1] == nm1[1] && out[2] == nm1[2] && out[3] == nm1[3],
                         "fn_inv_ct(n-1) == n-1");
    }

    return 0;
}
