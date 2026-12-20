/*
 * Silverfire v1.0.0 IR-level C Constant-Time Kernel Models
 * (`docs/evidence/silverfire-v1-formal/kernels/silverfire_v1_ct_kernels.c`).
 *
 * Mirrors genuine Silverfire v1.0.0 kernels:
 *   - `sfv1_adler16_pack_ct` / `sfv1_adler16_step_ct`: branchless bounded
 *     Adler-16 rolling checksum mirroring `examples/silverfire-noncrypto/checksum.mbt`
 *     and `libs/crypto_jasmin/jazz/x86_64/noncrypto_bounded_checksum.jazz` (Q14-08/Q14-09).
 *   - `sfv1_ct_select_u64`: branchless constant-time select mirroring
 *     `libs/silverfire_ct/` and `libs/crypto_jasmin/csrc/sf_jasmin_ct_bridge.c` (Q12/Q15).
 *   - `sfv1_public_flag_dispatch`: public-branch sensitivity control.
 *
 * Verified at LLVM-IR scope (L2, `ir_only: true`) with Z3 and cvc5, plus CBMC.
 */

#include <stdint.h>

uint64_t sfv1_adler16_pack_ct(uint64_t s1, uint64_t s2) {
    uint64_t lo = s1 & 0xFFULL;
    uint64_t hi = s2 & 0xFFULL;
    return (hi << 8) | lo;
}

uint64_t sfv1_adler16_step_ct(uint64_t s1, uint64_t s2, uint64_t byte_val) {
    uint64_t a = s1 & 0xFFULL;
    uint64_t b = s2 & 0xFFULL;
    uint64_t v = byte_val & 0xFFULL;
    uint64_t sum1 = a + v;
    /* Branchless conditional subtract by 251: ge1 is 1 iff sum1 >= 251 */
    uint64_t ge1 = ((sum1 + 5ULL) >> 8) & 1ULL;
    uint64_t r1 = sum1 - (ge1 * 251ULL);
    uint64_t ge1b = ((r1 + 5ULL) >> 8) & 1ULL;
    uint64_t ns1 = r1 - (ge1b * 251ULL);
    uint64_t sum2 = b + ns1;
    uint64_t ge2 = ((sum2 + 5ULL) >> 8) & 1ULL;
    uint64_t r2 = sum2 - (ge2 * 251ULL);
    uint64_t ge2b = ((r2 + 5ULL) >> 8) & 1ULL;
    uint64_t ns2 = r2 - (ge2b * 251ULL);
    return (ns2 << 8) | ns1;
}

uint64_t sfv1_ct_select_u64(uint64_t choice, uint64_t if_true, uint64_t if_false) {
    uint64_t c = choice & 1ULL;
    uint64_t mask = c * 0xFFFFFFFFFFFFFFFFULL;
    return if_false ^ (mask & (if_true ^ if_false));
}

uint64_t sfv1_public_flag_dispatch(uint64_t secret_data, uint64_t public_flag, volatile uint64_t *sink) {
    if (public_flag & 1ULL) {
        *sink = 1ULL;
        return secret_data ^ 0x5A5AULL;
    }
    return secret_data ^ 0xA5A5ULL;
}
