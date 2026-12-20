/*
 * Silverfire v1.0.0 negative control: secret-dependent branch in Adler-16 step.
 * Must be REFUTED by LLVM-IR relational CT SMT verification (Z3 and cvc5).
 */

#include <stdint.h>

uint64_t sfv1_adler16_secret_branch_mutant(uint64_t s1, uint64_t byte_val, volatile uint64_t *sink) {
    uint64_t sum = (s1 & 0xFFULL) + (byte_val & 0xFFULL);
    if (sum >= 251ULL) {
        *sink = 1ULL;
        return sum - 251ULL;
    }
    *sink = 0ULL;
    return sum;
}
