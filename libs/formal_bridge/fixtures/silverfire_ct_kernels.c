/*
 * IR-level C constant-time kernel models for `hoskinson/formal_bridge`.
 * These functions are checked-in C models mirroring Silverfire's scalar CT
 * primitives (`ct_select_u64`, `adc_u64`, `fe9_eq_mask`, 29-bit limb multiply-fold,
 * and a public-branch sensitivity control). Verified at LLVM-IR scope (L2,
 * `ir_only: true`); assembly lowering is verified separately via dudect/disasm.
 */

#include <stdint.h>

uint64_t sf_ct_select_u64(uint64_t choice, uint64_t if_true, uint64_t if_false) {
    uint64_t c = choice & 1ULL;
    uint64_t mask = (uint64_t)0 - c;
    return if_false ^ (mask & (if_true ^ if_false));
}

uint64_t sf_adc_u64_val(uint64_t a, uint64_t b, uint64_t carry_in) {
    uint64_t cin = carry_in & 1ULL;
    uint64_t mask32 = 0xFFFFFFFFULL;
    uint64_t lo_sum = (a & mask32) + (b & mask32) + cin;
    uint64_t hi_sum = (a >> 32) + (b >> 32) + (lo_sum >> 32);
    return ((hi_sum & mask32) << 32) | (lo_sum & mask32);
}

uint64_t sf_fe9_eq_mask(const uint64_t a[9], const uint64_t b[9]) {
    uint64_t diff = 0ULL;
    diff |= a[0] ^ b[0];
    diff |= a[1] ^ b[1];
    diff |= a[2] ^ b[2];
    diff |= a[3] ^ b[3];
    diff |= a[4] ^ b[4];
    diff |= a[5] ^ b[5];
    diff |= a[6] ^ b[6];
    diff |= a[7] ^ b[7];
    diff |= a[8] ^ b[8];
    uint64_t nz = (diff | ((uint64_t)0 - diff)) >> 63;
    return (uint64_t)0 - (nz ^ 1ULL);
}

uint64_t sf_fe9_limb29_mul_fold(uint64_t a0, uint64_t b0, uint64_t a1, uint64_t b1) {
    const uint64_t m29 = 0x1FFFFFFFULL;
    uint64_t p0 = (a0 & m29) * (b0 & m29);
    uint64_t p1 = (a1 & m29) * (b1 & m29);
    uint64_t sum = p0 + p1;
    return (sum & m29) ^ (sum >> 29);
}

uint64_t sf_branch_on_flag(uint64_t secret_data, uint64_t flag, volatile uint64_t *sink) {
    if (flag & 1ULL) {
        *sink = 1ULL;
        return secret_data ^ 0x5555ULL;
    }
    return secret_data ^ 0xAAAAULL;
}
