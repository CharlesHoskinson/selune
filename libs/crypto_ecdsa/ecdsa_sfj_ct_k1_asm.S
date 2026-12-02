/*
 * Weak-linkage x86-64 Jasmin ADX/BMI2 CT secp256k1 signing assembly wrapper
 * for standalone libs/crypto_ecdsa builds. Overridden by strong symbols from
 * libs/crypto_ffi when linked together. Empty on non-x86-64 architectures.
 */
#if defined(__x86_64__)
#define global weak
#include "sfj_ct_deps/x86_k1_point_ct_s.h"
#undef global
#else
    .section ".note.GNU-stack", "", %progbits
#endif
