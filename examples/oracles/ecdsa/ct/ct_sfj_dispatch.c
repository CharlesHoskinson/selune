/* Thin wrapper linking shipped CPU/DIT dispatch TU into ecdsa_ct_harness,
 * plus a harness-only forced-fallback override so fallback CT workloads
 * genuinely disable native hardware acceleration across both x86-64 (ADX/BMI2)
 * and ARM64 (PSTATE.DIT) without adding any runtime disable hook to production
 * vault builds. */
#define sfj_cpu_has_adx_bmi2 sfj_cpu_has_adx_bmi2_shipped
#define sfj_cpu_has_arm_dit sfj_cpu_has_arm_dit_shipped
#include "../../../../libs/crypto_ffi/sfj_ct_dispatch.c"
#undef sfj_cpu_has_adx_bmi2
#undef sfj_cpu_has_arm_dit

static int g_ct_harness_force_sw_fallback = 0;

void ct_harness_set_force_sw_fallback(int force)
{
    __atomic_store_n(&g_ct_harness_force_sw_fallback, force ? 1 : 0, __ATOMIC_RELEASE);
}

int ct_harness_get_force_sw_fallback(void)
{
    return __atomic_load_n(&g_ct_harness_force_sw_fallback, __ATOMIC_ACQUIRE);
}

SFJ_HIDDEN int sfj_cpu_has_adx_bmi2(void);
SFJ_HIDDEN int sfj_cpu_has_adx_bmi2(void)
{
    if (__atomic_load_n(&g_ct_harness_force_sw_fallback, __ATOMIC_ACQUIRE) != 0) {
        return 0;
    }
    return sfj_cpu_has_adx_bmi2_shipped();
}

SFJ_HIDDEN int sfj_cpu_has_arm_dit(void);
SFJ_HIDDEN int sfj_cpu_has_arm_dit(void)
{
    if (__atomic_load_n(&g_ct_harness_force_sw_fallback, __ATOMIC_ACQUIRE) != 0) {
        return 0;
    }
    return sfj_cpu_has_arm_dit_shipped();
}
