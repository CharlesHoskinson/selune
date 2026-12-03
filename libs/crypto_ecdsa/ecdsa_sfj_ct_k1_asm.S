/*
 * Weak-linkage x86-64 / ARMv8-A Jasmin CT secp256k1 signing assembly wrapper
 * (plus ARM64 workspace stack trampoline) for standalone libs/crypto_ecdsa
 * builds. Overridden by strong symbols from libs/crypto_ffi when linked together.
 */
#if defined(__x86_64__)
#define global weak
#include "sfj_ct_deps/x86_k1_point_ct_s.h"
#undef global
#elif defined(__aarch64__)
#define global weak
#include "sfj_ct_deps/arm_k1_point_ct_s.h"
#include "sfj_ct_deps/sfj_arm64_ws_stack_s.h"
#undef global
#endif
    .section ".note.GNU-stack", "", %progbits
