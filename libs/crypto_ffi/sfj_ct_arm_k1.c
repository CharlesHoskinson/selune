/* Secret CT AArch64 secp256k1 signing kernel thin wrapper over ARMv8-A Jasmin (DIT guarded). */
#if defined(__aarch64__)
#define SFJ_ARM64_JASMIN_KERNELS 1
#if defined(__clang__)
#pragma clang attribute push (__attribute__((target("+nofp,+nosimd"))), apply_to = function)
#endif
#include "sfj_ct_deps/arm_k1_point_ct_c.h"
#if defined(__clang__)
#pragma clang attribute pop
#endif
#else
typedef int sfj_ct_arm_k1_unused_t;
#endif
