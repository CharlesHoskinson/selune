/*
 * Stage-0 Qualification Fixture (SFC-024): Planted Variable-Latency Divide Operand
 *
 * Expected analyzer verdict: REJECT (secret operand reaches hardware UDIV / DIV).
 * Compiles deterministically on both aarch64 and x86_64.
 */

#include <stdint.h>
#include <stddef.h>

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    uint64_t divisor = (secret | 1ULL);
    uint64_t dividend = (pub_in | 0x100000000ULL);
    uint64_t q = 0ULL;

#if defined(__aarch64__)
    __asm__ __volatile__(
        "udiv %0, %1, %2"
        : "=r"(q)
        : "r"(dividend), "r"(divisor)
        : "memory"
    );
#elif defined(__x86_64__)
    uint64_t rdx_zero = 0ULL;
    __asm__ __volatile__(
        "divq %3"
        : "=a"(q), "+d"(rdx_zero)
        : "a"(dividend), "r"(divisor)
        : "cc", "memory"
    );
#else
    q = dividend / divisor;
#endif

    if (out_buf != NULL) {
        *out_buf = q;
    }
    return q;
}

int main(void)
{
    volatile uint64_t s = 0x1234567ULL;
    volatile uint64_t p = 0xabcdef012345ULL;
    uint64_t out = 0ULL;
    uint64_t r = stage0_target(s, p, &out);
    return (r == out) ? 0 : 1;
}
