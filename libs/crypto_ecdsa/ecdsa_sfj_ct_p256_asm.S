/*
 * Weak-linkage x86-64 / ARMv8-A Jasmin CT P-256 signing assembly wrapper
 * for standalone libs/crypto_ecdsa builds. Overridden by strong symbols from
 * libs/crypto_ffi when linked together.
 */
#if defined(__x86_64__)
#define global weak
#include "sfj_ct_deps/x86_p256_point_ct_s.h"
#undef global
#elif defined(__aarch64__)
#define global weak
#include "sfj_ct_deps/arm_p256_point_ct_s.h"
#undef global
#else
    .section ".note.GNU-stack", "", %progbits
#endif
