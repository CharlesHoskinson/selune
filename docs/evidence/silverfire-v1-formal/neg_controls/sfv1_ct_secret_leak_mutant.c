/*
 * Silverfire v1.0.0 negative control: secret-dependent branch and variable-time
 * modulo leak in Adler-16 checksum reduction.
 * Must be REFUTED by LLVM-IR relational CT SMT verification (Z3 and cvc5).
 */

#include <stdint.h>

uint64_t sfv1_ct_secret_leak_mutant(
    uint64_t secret_choice,
    uint64_t secret_a,
    uint64_t pub_mod,
    volatile uint64_t *sink
) {
    if (secret_choice & 1ULL) {
        *sink = 1ULL;
        return secret_a / (pub_mod | 1ULL);
    }
    return secret_a ^ 0x5A5AULL;
}
