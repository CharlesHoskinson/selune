/*
 * Deliberate secret-branch C negative-control mutant derived from `silverfire_ct_kernels.c`.
 * Branches directly on a secret bit (`secret_flag & 1ULL`) with observable side effect.
 * Must be REFUTED by static LLVM-IR taint + both Z3 and cvc5 QF_BV solvers.
 */

#include <stdint.h>

uint64_t sf_secret_branch_mutant(
    uint64_t secret_data,
    uint64_t secret_flag,
    volatile uint64_t *sink
) {
    if (secret_flag & 1ULL) {
        *sink = 1ULL;
        return secret_data ^ 0x5555ULL;
    }
    return secret_data ^ 0xAAAAULL;
}
