/* Weak CPU capability + ARMv8.4 DIT dispatch TU for standalone crypto_ecdsa builds.
 * Overridden by strong libs/crypto_ffi/sfj_ct_dispatch.c in combined binaries,
 * and completely unreferenced / GC'd out of verify-only selune_mcw. */
#if defined(__GNUC__) || defined(__clang__)
#pragma weak sfj_cpu_has_adx_bmi2
#pragma weak sfj_cpu_has_arm_dit
#pragma weak sfj_arm_dit_enter
#pragma weak sfj_arm_dit_leave
#pragma weak sfj_dit_posture
#pragma weak sfj_dit_posture_name
#endif
#include "sfj_ct_deps/sf_jasmin_dispatch_c.h"
