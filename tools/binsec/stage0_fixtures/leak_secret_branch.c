/*
 * Stage-0 Qualification Fixture (SFC-024): Planted Secret-Dependent Branch
 *
 * Expected analyzer verdict: REJECT (INSECURE / CT violation on control flow).
 * Compiles deterministically on both aarch64 and x86_64.
 */

#include <stdint.h>
#include <stddef.h>

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    uint64_t acc = pub_in ^ 0x9e3779b97f4a7c15ULL;
    /* Planted secret-dependent branch; inline asm barriers prevent if-conversion. */
    if (((secret ^ pub_in) & 1ULL) != 0ULL) {
        acc = (acc * 0xbf58476d1ce4e5b9ULL) ^ 0x13579bdf2468ace0ULL;
        __asm__ __volatile__("" : "+r"(acc) :: "memory");
    } else {
        acc = (acc + 0x94d049bb133111ebULL) ^ 0x0fedcba987654321ULL;
        __asm__ __volatile__("" : "+r"(acc) :: "memory");
    }
    if (out_buf != NULL) {
        *out_buf = acc;
    }
    return acc;
}

int main(void)
{
    volatile uint64_t s = 0x0123456789abcdefULL;
    volatile uint64_t p = 0x1122334455667788ULL;
    uint64_t out = 0ULL;
    uint64_t r = stage0_target(s, p, &out);
    return (r == out) ? 0 : 1;
}
