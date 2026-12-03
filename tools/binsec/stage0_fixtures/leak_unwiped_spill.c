/*
 * Stage-0 Qualification Fixture (SFC-024): Planted Unwiped Secret Stack Spill
 *
 * Writes secret-derived limbs onto the local stack frame and returns WITHOUT
 * zeroing them. Expected analyzer verdict: REJECT (SFC-003 stack erasure failure).
 * Compiles deterministically on both aarch64 and x86_64.
 */

#include <stdint.h>
#include <stddef.h>

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    /* Volatile stack array forces real stack stores that survive function return. */
    volatile uint64_t secret_frame[4];
    secret_frame[0] = secret ^ 0x243f6a8885a308d3ULL;
    secret_frame[1] = (secret + pub_in) ^ 0x13198a2e03707344ULL;
    secret_frame[2] = (secret << 7) | (secret >> 57);
    secret_frame[3] = secret ^ pub_in;

    /* Deliberate defect: return public value while leaving secret_frame[] unwiped. */
    uint64_t pub_out = pub_in ^ 0xa4093822299f31d0ULL;
    __asm__ __volatile__("" : : "r"(secret_frame) : "memory");
    if (out_buf != NULL) {
        *out_buf = pub_out;
    }
    return pub_out;
}

int main(void)
{
    volatile uint64_t s = 0xdeadbeefcafebabeULL;
    volatile uint64_t p = 0x0102030405060708ULL;
    uint64_t out = 0ULL;
    uint64_t r = stage0_target(s, p, &out);
    return (r == out) ? 0 : 1;
}
