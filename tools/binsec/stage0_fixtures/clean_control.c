/*
 * Stage-0 Qualification Fixture (SFC-024): Clean Constant-Time Erased Control
 *
 * Positive control with:
 *   - zero secret-dependent branches (pure bitwise constant-time mix),
 *   - zero secret-indexed memory loads,
 *   - zero variable-latency hardware division instructions,
 *   - explicit stack scratch zeroization with readback compiler barrier,
 *   - clean return returning only a public-derived status (secret erased).
 *
 * Compiles deterministically on both aarch64 and x86_64.
 */

#include <stdint.h>
#include <stddef.h>

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    volatile uint64_t scratch[4];
    uint64_t s0 = secret ^ 0x243f6a8885a308d3ULL;
    uint64_t s1 = (secret + pub_in) ^ 0x13198a2e03707344ULL;
    uint64_t mask = (uint64_t)(-(int64_t)(pub_in & 1ULL));
    uint64_t sel = (s0 & mask) | (s1 & ~mask);

    scratch[0] = s0;
    scratch[1] = s1;
    scratch[2] = sel;
    scratch[3] = sel ^ pub_in;

    /* Public-only digest output independent of secret after scratch wipe. */
    uint64_t pub_tag = (pub_in * 0x9e3779b97f4a7c15ULL) ^ 0xa4093822299f31d0ULL;

    /* Explicit literal-zero stack erasure + readback barrier. */
    scratch[0] = 0ULL;
    scratch[1] = 0ULL;
    scratch[2] = 0ULL;
    scratch[3] = 0ULL;
    __asm__ __volatile__("" : : "r"(scratch) : "memory");

    /* Clear transient local variables and secret argument register before returning. */
    secret = 0ULL;
    s0 = 0ULL;
    s1 = 0ULL;
    sel = 0ULL;
    __asm__ __volatile__("" : "+r"(secret), "+r"(s0), "+r"(s1), "+r"(sel) :: "memory");

    if (out_buf != NULL) {
        *out_buf = pub_tag;
    }
    return pub_tag;
}

int main(void)
{
    volatile uint64_t s = 0x0123456789abcdefULL;
    volatile uint64_t p = 0xfeedface12345678ULL;
    uint64_t out = 0ULL;
    uint64_t r = stage0_target(s, p, &out);
    return (r == out) ? 0 : 1;
}
