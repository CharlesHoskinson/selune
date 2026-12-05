/*
 * Silverfire AArch64 Public secp256k1 Field Operations TU
 *
 * Strictly separate from secp256k1_field_ct.c (public verification path only).
 * Computes square root mod p_k1 via a^((p+1)/4) mod p (253 sqr + 13 mul).
 */

#include "sf_jasmin_abi.h"
#include "secp256k1_field.h"

static void sfj_k1_fp_sqr_n_pub(uint64_t r[4], const uint64_t a[4], int n)
{
    r[0] = a[0]; r[1] = a[1]; r[2] = a[2]; r[3] = a[3];
    for (int i = 0; i < n; ++i) {
        sfj_k1_fp_sqr_inline(r, r);
    }
}

SFJ_HIDDEN uint64_t sfj_k1_fp_sqrt_pub(uint64_t out[4], const uint64_t a[4])
{
    uint64_t ac[4] = { a[0], a[1], a[2], a[3] };
    uint64_t x2[4], x3[4], x6[4], x9[4], x11[4], x22[4], x44[4], x88[4];
    uint64_t x176[4], x220[4], x223[4], t[4], chk[4];

    sfj_k1_fp_canon_limbs(ac);

    /* x2 = a^(2^2 - 1) */
    sfj_k1_fp_sqr_inline(t, ac);
    sfj_k1_fp_mul_inline(x2, t, ac);

    /* x3 = a^(2^3 - 1) */
    sfj_k1_fp_sqr_inline(t, x2);
    sfj_k1_fp_mul_inline(x3, t, ac);

    /* x6 = x3^(2^3) * x3 */
    sfj_k1_fp_sqr_n_pub(t, x3, 3);
    sfj_k1_fp_mul_inline(x6, t, x3);

    /* x9 = x6^(2^3) * x3 */
    sfj_k1_fp_sqr_n_pub(t, x6, 3);
    sfj_k1_fp_mul_inline(x9, t, x3);

    /* x11 = x9^(2^2) * x2 */
    sfj_k1_fp_sqr_n_pub(t, x9, 2);
    sfj_k1_fp_mul_inline(x11, t, x2);

    /* x22 = x11^(2^11) * x11 */
    sfj_k1_fp_sqr_n_pub(t, x11, 11);
    sfj_k1_fp_mul_inline(x22, t, x11);

    /* x44 = x22^(2^22) * x22 */
    sfj_k1_fp_sqr_n_pub(t, x22, 22);
    sfj_k1_fp_mul_inline(x44, t, x22);

    /* x88 = x44^(2^44) * x44 */
    sfj_k1_fp_sqr_n_pub(t, x44, 44);
    sfj_k1_fp_mul_inline(x88, t, x44);

    /* x176 = x88^(2^88) * x88 */
    sfj_k1_fp_sqr_n_pub(t, x88, 88);
    sfj_k1_fp_mul_inline(x176, t, x88);

    /* x220 = x176^(2^44) * x44 */
    sfj_k1_fp_sqr_n_pub(t, x176, 44);
    sfj_k1_fp_mul_inline(x220, t, x44);

    /* x223 = x220^(2^3) * x3 */
    sfj_k1_fp_sqr_n_pub(t, x220, 3);
    sfj_k1_fp_mul_inline(x223, t, x3);

    /* t = x223^(2^23) * x22 */
    sfj_k1_fp_sqr_n_pub(t, x223, 23);
    sfj_k1_fp_mul_inline(t, t, x22);

    /* t = t^(2^6) * x2 */
    sfj_k1_fp_sqr_n_pub(t, t, 6);
    sfj_k1_fp_mul_inline(t, t, x2);

    /* r = t^(2^2) */
    sfj_k1_fp_sqr_inline(t, t);
    sfj_k1_fp_sqr_inline(t, t);

    /* Verify r^2 == a (mod p) */
    sfj_k1_fp_sqr_inline(chk, t);
    uint64_t diff = (chk[0] ^ ac[0]) | (chk[1] ^ ac[1]) |
                    (chk[2] ^ ac[2]) | (chk[3] ^ ac[3]);
    uint64_t is_eq = 1ULL - ((diff | (0ULL - diff)) >> 63);
    uint64_t mask = 0ULL - is_eq;

    out[0] = t[0] & mask;
    out[1] = t[1] & mask;
    out[2] = t[2] & mask;
    out[3] = t[3] & mask;
    return is_eq;
}
