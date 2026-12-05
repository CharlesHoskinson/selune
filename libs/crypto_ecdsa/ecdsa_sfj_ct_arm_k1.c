/* Weak secret CT AArch64 secp256k1 kernel thin wrapper over ARMv8-A Jasmin for standalone crypto_ecdsa builds. */
#if defined(__aarch64__)
#define SFJ_ARM64_JASMIN_KERNELS 1
#if defined(__GNUC__) || defined(__clang__)
#define SFJ_K1_CT_IN_DIT_LINKAGE __attribute__((visibility("hidden"), weak, noinline))
#pragma weak sfj_k1_scalar_mul_base_ct_arm
#pragma weak sfj_k1_sign_core_ct_arm
#endif
#if defined(__clang__)
#pragma clang attribute push (__attribute__((target("+nofp,+nosimd"))), apply_to = function)
#endif
#include "sfj_ct_deps/arm_k1_point_ct_c.h"
#if defined(__clang__)
#pragma clang attribute pop
#endif
#else
typedef int ecdsa_sfj_ct_arm_k1_unused_t;
#endif
