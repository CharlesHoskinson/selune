/*
 * Stage-0 Qualification Fixture (SFC-024): Planted Retained Secret in Callee-Saved Register
 *
 * stage0_target computes a secret-derived value into a callee-saved register
 * (x19 on aarch64, rbx on x86_64) and returns WITHOUT wiping or restoring it.
 * Expected analyzer verdict: REJECT (SFC-034 register erasure / ABI violation).
 *
 * main() wraps the call in a save/restore trampoline so runtime smoke execution
 * exits cleanly while static/relational analysis of stage0_target sees the leak.
 */

#include <stdint.h>
#include <stddef.h>

extern uint64_t stage0_target(uint64_t secret, uint64_t pub_in, uint64_t *out_buf);

#if defined(__aarch64__)
__asm__(
    ".text\n"
    ".align 2\n"
    ".global stage0_target\n"
    ".type stage0_target, %function\n"
    "stage0_target:\n"
    "    add x19, x0, x1\n"          /* Deliberate defect: secret left in callee-saved x19 */
    "    cbz x2, 1f\n"
    "    str x1, [x2]\n"
    "1:\n"
    "    mov x0, x1\n"
    "    ret\n"
    ".size stage0_target, .-stage0_target\n"
);

__attribute__((noinline))
static uint64_t call_trampoline(uint64_t s, uint64_t p, uint64_t *out)
{
    register uint64_t r0 __asm__("x0") = s;
    register uint64_t r1 __asm__("x1") = p;
    register uint64_t *r2 __asm__("x2") = out;
    __asm__ __volatile__(
        "stp x19, x30, [sp, #-16]!\n"
        "bl stage0_target\n"
        "ldp x19, x30, [sp], #16\n"
        : "+r"(r0), "+r"(r1), "+r"(r2)
        :
        : "x3", "x4", "x5", "x6", "x7", "x8", "x9", "x10", "x11",
          "x12", "x13", "x14", "x15", "x16", "x17", "cc", "memory"
    );
    return r0;
}
#elif defined(__x86_64__)
__asm__(
    ".text\n"
    ".align 16\n"
    ".global stage0_target\n"
    ".type stage0_target, @function\n"
    "stage0_target:\n"
    "    lea (%rdi,%rsi,1), %rbx\n"  /* Deliberate defect: secret left in callee-saved rbx */
    "    test %rdx, %rdx\n"
    "    jz 1f\n"
    "    mov %rsi, (%rdx)\n"
    "1:\n"
    "    mov %rsi, %rax\n"
    "    ret\n"
    ".size stage0_target, .-stage0_target\n"
);

__attribute__((noinline))
static uint64_t call_trampoline(uint64_t s, uint64_t p, uint64_t *out)
{
    uint64_t ret = 0ULL;
    __asm__ __volatile__(
        "push %%rbx\n"
        "call stage0_target\n"
        "pop %%rbx\n"
        : "=a"(ret), "+D"(s), "+S"(p), "+d"(out)
        :
        : "rcx", "r8", "r9", "r10", "r11", "cc", "memory"
    );
    return ret;
}
#else
#error "Unsupported architecture for Stage-0 callee-saved register fixture"
#endif

int main(void)
{
    volatile uint64_t s = 0xfeedfacecafebeefULL;
    volatile uint64_t p = 0x42424242ULL;
    uint64_t out = 0ULL;
    uint64_t r = call_trampoline(s, p, &out);
    return (r == p && out == p) ? 0 : 1;
}
