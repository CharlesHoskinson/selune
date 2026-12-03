/*
 * Stage-0 Qualification Fixture (SFC-024): Forced Timeout Control
 *
 * Constructs an exponential symbolic path-exploration state space (2^24
 * public-input-driven or secret-free branch splits without early leak) so that
 * under a short analyzer timeout budget, the analyzer MUST report `timeout` /
 * incomplete exploration and the Stage-0 gate MUST reject admission fail-closed.
 * Compiles deterministically on both aarch64 and x86_64.
 */

#include <stdint.h>
#include <stddef.h>

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    /* Public-dependent branch explosion (2^24 distinct control paths, zero secret leak)
     * so constant-time check cannot short-circuit on an immediate CT violation and
     * instead exhausts the tight symbolic execution timeout budget. */
    uint64_t acc = (secret ^ 0x55aa55aa55aa55aaULL) & 0ULL;
    uint64_t x = pub_in;
    for (unsigned i = 0U; i < 24U; i++) {
        uint64_t bit = (x >> i) & 1ULL;
        if (bit != 0ULL) {
            acc = (acc * 0x9e3779b97f4a7c15ULL) + (uint64_t)(i + 1U);
            __asm__ __volatile__("" : "+r"(acc) :: "memory");
        } else {
            acc = (acc ^ 0xbf58476d1ce4e5b9ULL) + (uint64_t)(i + 3U);
            __asm__ __volatile__("" : "+r"(acc) :: "memory");
        }
        x ^= (acc >> 13);
    }
    if (out_buf != NULL) {
        *out_buf = acc;
    }
    return acc;
}

int main(void)
{
    volatile uint64_t s = 0x1111222233334444ULL;
    volatile uint64_t p = 0x00abcdefULL;
    uint64_t out = 0ULL;
    uint64_t r = stage0_target(s, p, &out);
    return (r == out) ? 0 : 1;
}
