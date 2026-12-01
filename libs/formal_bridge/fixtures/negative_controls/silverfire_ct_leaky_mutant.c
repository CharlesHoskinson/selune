/*
 * Deliberate leaky C negative-control mutant derived from `silverfire_ct_kernels.c`.
 * Introduces all three forbidden CT leak classes:
 *   1. Secret-dependent conditional branch (`if (secret & 1ULL)`),
 *   2. Secret-dependent memory lookup (`table[secret & 15ULL]`),
 *   3. Variable-time unsigned hardware division (`secret / (pub_div | 1ULL)`).
 * Must be REFUTED by static LLVM-IR taint + both Z3 and cvc5 QF_BV solvers.
 */

#include <stdint.h>

uint64_t sf_leaky_kernel(
    uint64_t secret,
    const uint64_t table[16],
    uint64_t pub_div,
    volatile uint64_t *sink
) {
    uint64_t acc = 0;
    if (secret & 1ULL) {
        *sink = table[secret & 15ULL];
        acc = secret / (pub_div | 1ULL);
    } else {
        *sink = 0;
        acc = table[0];
    }
    return acc;
}
