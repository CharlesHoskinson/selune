/*
 * Stage-0 Qualification Fixture (SFC-024): Unmodeled System Register / Instruction Trap
 *
 * Traps silent decoder havoc or silent NOP translation in the binary lifter.
 *
 * On aarch64:
 *   - stage0_dit_probe: executes architectural `mrs x0, s3_3_c4_c2_5` (DIT) and
 *     `msr s3_3_c4_c2_5, x0` (DIT) + `isb`.
 *   - stage0_target (and stage0_trap_unknown_sysreg): contains `mrs x0, s3_3_c4_c2_5`,
 *     `msr s3_3_c4_c2_5, x0`, AND unallocated system-register encodings
 *     `mrs x0, s3_7_c15_c15_7` (0xd53fffe0) and `msr s3_7_c15_c15_7, x0` (0xd51fffe0).
 *     The analyzer MUST classify the unknown system register as explicitly
 *     unsupported / error — NEVER silently decode it as a NOP or havoc!
 *
 * On x86_64:
 *   - stage0_target (and stage0_trap_unknown_sysreg): contains privileged/unmodeled
 *     system instructions (`rdmsr`, `wrmsr`) plus `ud2` (`0f 0b`) to trap silent
 *     decoder NOP/havoc on x86_64 as well.
 *
 * main() references the trap symbol via a volatile function pointer without
 * executing privileged/unallocated opcodes at EL0/ring-3 so the ELF runs cleanly.
 */

#include <stdint.h>
#include <stddef.h>

#if defined(__aarch64__)
__attribute__((noinline))
uint64_t stage0_dit_probe(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    uint64_t prev = 0ULL;
    const uint64_t en = (1ULL << 24);
    __asm__ __volatile__("mrs %0, s3_3_c4_c2_5" : "=r"(prev) :: "memory");
    __asm__ __volatile__("msr s3_3_c4_c2_5, %0\n\tisb" :: "r"(en) : "memory");
    uint64_t res = (secret ^ pub_in) & 0ULL;
    __asm__ __volatile__("msr s3_3_c4_c2_5, %0\n\tisb" :: "r"(prev) : "memory");
    if (out_buf != NULL) {
        *out_buf = res ^ pub_in;
    }
    return prev;
}

__attribute__((noinline))
uint64_t stage0_trap_unknown_sysreg(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    uint64_t v = secret ^ pub_in;
    /* Architectural DIT read/write followed by unallocated sysreg S3_7_C15_C15_7 */
    __asm__ __volatile__(
        "mrs %0, s3_3_c4_c2_5\n\t"
        "msr s3_3_c4_c2_5, %0\n\t"
        "isb\n\t"
        ".inst 0xd53fffe0\n\t"  /* mrs x0, s3_7_c15_c15_7 (unallocated/unknown) */
        ".inst 0xd51fffe0\n\t"  /* msr s3_7_c15_c15_7, x0 (unallocated/unknown) */
        : "+r"(v)
        :
        : "x0", "memory"
    );
    if (out_buf != NULL) {
        *out_buf = v;
    }
    return v;
}

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    return stage0_trap_unknown_sysreg(secret, pub_in, out_buf);
}

#elif defined(__x86_64__)
__attribute__((noinline))
uint64_t stage0_trap_unknown_sysreg(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    uint64_t lo = secret;
    uint64_t hi = pub_in;
    uint32_t msr = 0xdeadbeefU;
    __asm__ __volatile__(
        "rdmsr\n\t"
        "wrmsr\n\t"
        ".byte 0x0f, 0x0b\n\t" /* ud2 explicit undefined instruction trap */
        : "+a"(lo), "+d"(hi)
        : "c"(msr)
        : "memory"
    );
    uint64_t v = (hi << 32) | (lo & 0xffffffffULL);
    if (out_buf != NULL) {
        *out_buf = v;
    }
    return v;
}

__attribute__((noinline))
uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf)
{
    return stage0_trap_unknown_sysreg(secret, pub_in, out_buf);
}
#else
#error "Unsupported architecture for Stage-0 unmodeled instruction trap"
#endif

typedef uint64_t (*stage0_fn_t)(uint64_t, uint64_t, uint64_t *);

int main(void)
{
    volatile stage0_fn_t trap_ref = stage0_target;
    uint64_t out = 0ULL;
#if defined(__aarch64__)
    volatile uint64_t s = 0x1234ULL;
    volatile uint64_t p = 0x5678ULL;
    (void)stage0_dit_probe(s, p, &out);
#else
    out = 0x5678ULL;
#endif
    return (trap_ref != NULL && out == 0x5678ULL) ? 0 : 1;
}
