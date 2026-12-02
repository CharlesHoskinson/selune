/* Secret CT AArch64 P-256 signing kernel (general-purpose regs only, DIT guarded). */
#if defined(__aarch64__)
#if defined(__clang__)
#pragma clang attribute push (__attribute__((target("+nofp,+nosimd"))), apply_to = function)
#endif
#include "sfj_ct_deps/aarch64/arm_p256_point_ct_c.h"
#if defined(__clang__)
#pragma clang attribute pop
#endif
#else
typedef int sfj_ct_arm_p256_unused_t;
#endif
