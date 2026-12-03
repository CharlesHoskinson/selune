/*
 * Silverfire Jasmin Runtime CPU Capability Dispatch & PSTATE.DIT Guard
 *
 * IMPORTANT: Compile this translation unit WITHOUT target extensions
 * (-mno-adx -mno-bmi2 on x86-64; baseline -march=armv8-a on aarch64)
 * and WITHOUT dispatch-crossing LTO (-fno-lto).
 */

#include "sf_jasmin_abi.h"

#if defined(SELUNE_RELEASE_BUILD) && defined(SFJ_TEST_HOOKS)
#error "SFJ_TEST_HOOKS is forbidden in SELUNE_RELEASE_BUILD"
#endif

#if defined(__GNUC__) || defined(__clang__)
#define SFJ_DISPATCH_WEAK_HIDDEN __attribute__((visibility("hidden"), weak))
#define SFJ_DISPATCH_NOINLINE __attribute__((noinline))
#else
#define SFJ_DISPATCH_WEAK_HIDDEN SFJ_HIDDEN
#define SFJ_DISPATCH_NOINLINE
#endif

#if !defined(SFJ_PUB_ONLY) && defined(__linux__) && defined(__aarch64__)
#include <sys/auxv.h>
#ifndef HWCAP_DIT
#define HWCAP_DIT (1UL << 24)
#endif
#endif

#if defined(__x86_64__) || defined(_M_X64)

static int g_sfj_adx_bmi2_state = -1;

static void sfj_cpuid_query(uint32_t leaf,
                            uint32_t subleaf,
                            uint32_t *eax,
                            uint32_t *ebx,
                            uint32_t *ecx,
                            uint32_t *edx)
{
    uint32_t a = 0U, b = 0U, c = 0U, d = 0U;
    __asm__ __volatile__(
        "cpuid"
        : "=a"(a), "=b"(b), "=c"(c), "=d"(d)
        : "a"(leaf), "c"(subleaf));
    *eax = a;
    *ebx = b;
    *ecx = c;
    *edx = d;
}

SFJ_HIDDEN int sfj_cpu_has_adx_bmi2(void)
{
    int cached = __atomic_load_n(&g_sfj_adx_bmi2_state, __ATOMIC_ACQUIRE);
    if (cached >= 0) {
        return cached;
    }

    uint32_t max_leaf = 0U, b0 = 0U, c0 = 0U, d0 = 0U;
    sfj_cpuid_query(0U, 0U, &max_leaf, &b0, &c0, &d0);

    int ok = 0;
    if (max_leaf >= 7U) {
        uint32_t a7 = 0U, b7 = 0U, c7 = 0U, d7 = 0U;
        sfj_cpuid_query(7U, 0U, &a7, &b7, &c7, &d7);
        /* Leaf 7 subleaf 0 EBX: bit 8 = BMI2, bit 19 = ADX. */
        const uint32_t want = (1U << 8) | (1U << 19);
        ok = ((b7 & want) == want) ? 1 : 0;
    }

    __atomic_store_n(&g_sfj_adx_bmi2_state, ok, __ATOMIC_RELEASE);
    return ok;
}

#ifndef SFJ_PUB_ONLY
SFJ_HIDDEN SFJ_DISPATCH_NOINLINE int sfj_cpu_has_arm_dit(void)
{
    return 0;
}

SFJ_HIDDEN uint64_t sfj_arm_dit_enter(void)
{
    return 0ULL;
}

SFJ_HIDDEN void sfj_arm_dit_leave(uint64_t saved_dit)
{
    (void)saved_dit;
}

SFJ_DISPATCH_WEAK_HIDDEN int sfj_arm_dit_is_active(void);
SFJ_DISPATCH_WEAK_HIDDEN int sfj_arm_dit_is_active(void)
{
    return 0;
}

#ifdef SFJ_TEST_HOOKS
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_override(int override_val);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_override(int override_val)
{
    (void)override_val;
}

SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_readback_override(int mode);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_readback_override(int mode)
{
    (void)mode;
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_hwcap_query_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_hwcap_query_count(void)
{
    return 0ULL;
}

SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_reset_dit_counters(void);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_reset_dit_counters(void)
{
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_enter_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_enter_count(void)
{
    return 0ULL;
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_leave_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_leave_count(void)
{
    return 0ULL;
}
#endif

SFJ_HIDDEN int sfj_dit_posture(void)
{
    /* Never claim "enforced" on x86-64 without platform DOITM attestation. */
    return SFJ_DIT_ASSUMED;
}
#endif /* !SFJ_PUB_ONLY */

#elif defined(__aarch64__)

SFJ_HIDDEN int sfj_cpu_has_adx_bmi2(void)
{
    return 0;
}

#ifndef SFJ_PUB_ONLY
static int g_sfj_arm_dit_state = -1;
#ifdef SFJ_TEST_HOOKS
static int g_sfj_arm_dit_override = -1;
/*
 * Test-only MRS DIT readback override (SFC-025 negative control, strictly
 * compiled out in release builds):
 *   < 0 : disabled (use real hardware MRS DIT bit-24 readback)
 *     0 : force sfj_arm_dit_is_active() to return 0 (fails post-set readback
 *         inside sfj_arm_dit_enter before returning an acquired token)
 *   > 0 : allow N genuine readbacks, then force subsequent readbacks to 0
 *         (mode=1 fails bridge dit_before; mode=2 fails bridge dit_after)
 */
static int g_sfj_arm_dit_readback_override = -1;
static uint64_t g_sfj_test_hwcap_query_count = 0ULL;
static uint64_t g_sfj_test_dit_enter_count = 0ULL;
static uint64_t g_sfj_test_dit_leave_count = 0ULL;

SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_override(int override_val);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_override(int override_val)
{
    __atomic_store_n(&g_sfj_arm_dit_override, override_val, __ATOMIC_RELEASE);
}

SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_readback_override(int mode);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_readback_override(int mode)
{
    __atomic_store_n(&g_sfj_arm_dit_readback_override, mode, __ATOMIC_RELEASE);
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_hwcap_query_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_hwcap_query_count(void)
{
    return __atomic_load_n(&g_sfj_test_hwcap_query_count, __ATOMIC_ACQUIRE);
}

SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_reset_dit_counters(void);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_reset_dit_counters(void)
{
    __atomic_store_n(&g_sfj_test_dit_enter_count, 0ULL, __ATOMIC_RELEASE);
    __atomic_store_n(&g_sfj_test_dit_leave_count, 0ULL, __ATOMIC_RELEASE);
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_enter_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_enter_count(void)
{
    return __atomic_load_n(&g_sfj_test_dit_enter_count, __ATOMIC_ACQUIRE);
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_leave_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_leave_count(void)
{
    return __atomic_load_n(&g_sfj_test_dit_leave_count, __ATOMIC_ACQUIRE);
}
#endif

SFJ_HIDDEN SFJ_DISPATCH_NOINLINE int sfj_cpu_has_arm_dit(void)
{
#ifdef SFJ_TEST_HOOKS
    int ov = __atomic_load_n(&g_sfj_arm_dit_override, __ATOMIC_ACQUIRE);
    if (ov >= 0) {
        return ov ? 1 : 0;
    }
#endif
    int cached = __atomic_load_n(&g_sfj_arm_dit_state, __ATOMIC_ACQUIRE);
    if (cached >= 0) {
        return cached;
    }

    int ok = 0;
#if defined(__linux__)
    unsigned long hwcap = getauxval(AT_HWCAP);
    ok = ((hwcap & HWCAP_DIT) != 0UL) ? 1 : 0;
#ifdef SFJ_TEST_HOOKS
    __atomic_add_fetch(&g_sfj_test_hwcap_query_count, 1ULL, __ATOMIC_RELAXED);
#endif
#endif
    __atomic_store_n(&g_sfj_arm_dit_state, ok, __ATOMIC_RELEASE);
    return ok;
}

/*
 * Read back live PSTATE.DIT bit 24 from system register DIT (s3_3_c4_c2_5).
 * Returns 1 iff HWCAP_DIT is enabled and bit 24 currently reads back as 1.
 */
SFJ_DISPATCH_WEAK_HIDDEN int sfj_arm_dit_is_active(void);
SFJ_DISPATCH_WEAK_HIDDEN int sfj_arm_dit_is_active(void)
{
    if (!sfj_cpu_has_arm_dit()) {
        return 0;
    }
    uint64_t val = 0ULL;
    __asm__ __volatile__("mrs %0, s3_3_c4_c2_5" : "=r"(val) :: "memory");
    int active = ((val & (1ULL << 24)) != 0ULL) ? 1 : 0;
#ifdef SFJ_TEST_HOOKS
    int rb_ov = __atomic_load_n(&g_sfj_arm_dit_readback_override, __ATOMIC_ACQUIRE);
    if (rb_ov == 0) {
        return 0;
    }
    if (rb_ov > 0) {
        int rem = __atomic_sub_fetch(&g_sfj_arm_dit_readback_override, 1, __ATOMIC_ACQ_REL);
        if (rem < 0) {
            __atomic_store_n(&g_sfj_arm_dit_readback_override, 0, __ATOMIC_RELEASE);
            return 0;
        }
    }
#endif
    return active;
}

/*
 * Enable PSTATE.DIT (bit 24 of system register DIT = s3_3_c4_c2_5) when
 * HWCAP_DIT is supported, and verify bit-24 activation via MRS readback.
 * Returns previous DIT register value ORed with bit 0 so sfj_arm_dit_leave
 * restores the exact prior state, or 0 if unavailable / readback failed.
 */
SFJ_HIDDEN uint64_t sfj_arm_dit_enter(void)
{
    if (!sfj_cpu_has_arm_dit()) {
        return 0ULL;
    }
    uint64_t prev = 0ULL;
    const uint64_t enable_dit = (1ULL << 24);
    __asm__ __volatile__("mrs %0, s3_3_c4_c2_5" : "=r"(prev) :: "memory");
    __asm__ __volatile__("msr s3_3_c4_c2_5, %0\n\tisb" :: "r"(enable_dit) : "memory");
    if (!sfj_arm_dit_is_active()) {
        uint64_t restore = prev & ~1ULL;
        __asm__ __volatile__("msr s3_3_c4_c2_5, %0\n\tisb" :: "r"(restore) : "memory");
        return 0ULL;
    }
#ifdef SFJ_TEST_HOOKS
    __atomic_add_fetch(&g_sfj_test_dit_enter_count, 1ULL, __ATOMIC_RELAXED);
#endif
    return (prev & ~1ULL) | 1ULL;
}

SFJ_HIDDEN void sfj_arm_dit_leave(uint64_t saved_dit)
{
    if ((saved_dit & 1ULL) == 0ULL) {
        return;
    }
    uint64_t restore = saved_dit & ~1ULL;
    __asm__ __volatile__("msr s3_3_c4_c2_5, %0\n\tisb" :: "r"(restore) : "memory");
#ifdef SFJ_TEST_HOOKS
    __atomic_add_fetch(&g_sfj_test_dit_leave_count, 1ULL, __ATOMIC_RELAXED);
#endif
}

SFJ_HIDDEN int sfj_dit_posture(void)
{
    if (!sfj_cpu_has_arm_dit()) {
        return SFJ_DIT_UNAVAILABLE;
    }
    /* Report SFJ_DIT_ENFORCED strictly from live MRS DIT bit-24 readback. */
    return sfj_arm_dit_is_active() ? SFJ_DIT_ENFORCED : SFJ_DIT_UNAVAILABLE;
}
#endif /* !SFJ_PUB_ONLY */

#else

SFJ_HIDDEN int sfj_cpu_has_adx_bmi2(void)
{
    return 0;
}

#ifndef SFJ_PUB_ONLY
SFJ_HIDDEN SFJ_DISPATCH_NOINLINE int sfj_cpu_has_arm_dit(void)
{
    return 0;
}

SFJ_HIDDEN uint64_t sfj_arm_dit_enter(void)
{
    return 0ULL;
}

SFJ_HIDDEN void sfj_arm_dit_leave(uint64_t saved_dit)
{
    (void)saved_dit;
}

SFJ_DISPATCH_WEAK_HIDDEN int sfj_arm_dit_is_active(void);
SFJ_DISPATCH_WEAK_HIDDEN int sfj_arm_dit_is_active(void)
{
    return 0;
}

#ifdef SFJ_TEST_HOOKS
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_override(int override_val);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_override(int override_val)
{
    (void)override_val;
}

SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_readback_override(int mode);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_set_arm_dit_readback_override(int mode)
{
    (void)mode;
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_hwcap_query_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_hwcap_query_count(void)
{
    return 0ULL;
}

SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_reset_dit_counters(void);
SFJ_DISPATCH_WEAK_HIDDEN void sfj_test_reset_dit_counters(void)
{
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_enter_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_enter_count(void)
{
    return 0ULL;
}

SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_leave_count(void);
SFJ_DISPATCH_WEAK_HIDDEN uint64_t sfj_test_get_dit_leave_count(void)
{
    return 0ULL;
}
#endif

SFJ_HIDDEN int sfj_dit_posture(void)
{
    return SFJ_DIT_UNAVAILABLE;
}
#endif /* !SFJ_PUB_ONLY */

#endif

#ifndef SFJ_PUB_ONLY
SFJ_HIDDEN const char *sfj_dit_posture_name(int posture)
{
    switch (posture) {
    case SFJ_DIT_ENFORCED:
        return "enforced";
    case SFJ_DIT_ASSUMED:
        return "assumed";
    case SFJ_DIT_NOT_RUN:
        return "not_run";
    default:
        return "unavailable";
    }
}
#endif /* !SFJ_PUB_ONLY */
