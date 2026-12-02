/*
 * NIST P-256 public-only AArch64 C11 translation unit (unreachable from signing vault).
 * Implements sfj_p256_fp_sqrt_pub via optimal addition chain for (p_256 + 1) / 4:
 *   (p_256 + 1) / 4 = (2^32 - 1) * 2^222 + 2^190 + 2^94
 * Cost: 253 squarings + 7 multiplications (+ 1 squaring check + to/from Montgomery).
 */

#include "p256_field.h"

static inline void sfj_p256_fp_sqr_n_mont(uint64_t out[4], const uint64_t a[4], unsigned n) {
    uint64_t cur[4] = { a[0], a[1], a[2], a[3] };
    for (unsigned i = 0U; i < n; ++i) {
        sfj_p256_fp_sqr_mont_inline(cur, cur);
    }
    out[0] = cur[0]; out[1] = cur[1]; out[2] = cur[2]; out[3] = cur[3];
}

uint64_t sfj_p256_fp_sqrt_pub(uint64_t out[4], const uint64_t a[4]) {
    uint64_t am[4], x2[4], x4[4], x8[4], x16[4], x32[4], t[4], y[4], chk[4];

    /* Enter Montgomery domain: am = a * R mod p */
    sfj_p256_fp_to_mont_inline(am, a);

    /* x2 = am^(2^2 - 1) = am^3 */
    sfj_p256_fp_sqr_mont_inline(t, am);
    sfj_p256_fp_mul_mont_inline(x2, t, am);

    /* x4 = am^(2^4 - 1) */
    sfj_p256_fp_sqr_n_mont(t, x2, 2U);
    sfj_p256_fp_mul_mont_inline(x4, t, x2);

    /* x8 = am^(2^8 - 1) */
    sfj_p256_fp_sqr_n_mont(t, x4, 4U);
    sfj_p256_fp_mul_mont_inline(x8, t, x4);

    /* x16 = am^(2^16 - 1) */
    sfj_p256_fp_sqr_n_mont(t, x8, 8U);
    sfj_p256_fp_mul_mont_inline(x16, t, x8);

    /* x32 = am^(2^32 - 1) */
    sfj_p256_fp_sqr_n_mont(t, x16, 16U);
    sfj_p256_fp_mul_mont_inline(x32, t, x16);

    /* y = am^((2^32 - 1)*2^32 + 1) */
    sfj_p256_fp_sqr_n_mont(t, x32, 32U);
    sfj_p256_fp_mul_mont_inline(y, t, am);

    /* y = am^((2^32 - 1)*2^128 + 2^96 + 1) */
    sfj_p256_fp_sqr_n_mont(t, y, 96U);
    sfj_p256_fp_mul_mont_inline(y, t, am);

    /* y = am^((2^32 - 1)*2^222 + 2^190 + 2^94) = am^((p+1)/4) */
    sfj_p256_fp_sqr_n_mont(y, y, 94U);

    /* Check y^2 == am in Montgomery domain */
    sfj_p256_fp_sqr_mont_inline(chk, y);
    uint64_t diff = (chk[0] ^ am[0]) | (chk[1] ^ am[1]) | (chk[2] ^ am[2]) | (chk[3] ^ am[3]);
    if (diff != 0ULL) {
        out[0] = 0ULL;
        out[1] = 0ULL;
        out[2] = 0ULL;
        out[3] = 0ULL;
        return 0ULL;
    }

    /* Convert candidate root back to canonical normal form [0, p-1] */
    sfj_p256_fp_from_mont_inline(out, y);
    return 1ULL;
}
