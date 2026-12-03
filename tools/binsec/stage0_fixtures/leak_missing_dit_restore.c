/*
 * Stage-0 Qualification Fixture (SFC-024): Planted Missing ARM64 DIT Restore
 *
 * On aarch64: saves PSTATE.DIT (s3_3_c4_c2_5), enables bit 24, and on a public
 * error path (pub_in == 0xbadULL) returns early WITHOUT restoring the saved DIT
 * bit. Expected analyzer verdict on aarch64: REJECT (SFC-004 violation).
 *
 * On x86_64: PSTATE.DIT does not exist; compiles cleanly with a deterministic
 * architecture marker (STAGE0_ARCH_X86_64_NO_DIT) so cross-arch builds stay green.
 */

#include <stdint.h>
#include <stddef.h>

#if defined(__aarch64__)
__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    uint64_t saved_dit = 0ULL;
    const uint64_t enable_dit = (1ULL << 24);
    __asm__ __volatile__("mrs %0, s3_3_c4_c2_5" : "=r"(saved_dit) :: "memory");
    __asm__ __volatile__("msr s3_3_c4_c2_5, %0\n\tisb" :: "r"(enable_dit) : "memory");

    uint64_t acc = (secret ^ pub_in) & 0xffULL;
    if (pub_in == 0xbadULL) {
        /* Deliberate defect: error path skips msr s3_3_c4_c2_5 restore! */
        if (out_buf != NULL) {
            *out_buf = 0ULL;
        }
        return 3ULL; /* SFJ_ERROR */
    }

    __asm__ __volatile__("msr s3_3_c4_c2_5, %0\n\tisb" :: "r"(saved_dit) : "memory");
    if (out_buf != NULL) {
        *out_buf = acc;
    }
    return 0ULL;
}
#else
const uint64_t STAGE0_ARCH_X86_64_NO_DIT = 1ULL;

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    (void)secret;
    uint64_t res = (pub_in == 0xbadULL) ? 3ULL : 0ULL;
    if (out_buf != NULL) {
        *out_buf = 0ULL;
    }
    return res;
}
#endif

int main(void)
{
    volatile uint64_t s = 0x55aa55aa55aa55aaULL;
    volatile uint64_t p = 0x10ULL; /* non-error path for clean process exit */
    uint64_t out = 0ULL;
    uint64_t rc = stage0_target(s, p, &out);
    return (rc == 0ULL) ? 0 : 1;
}
