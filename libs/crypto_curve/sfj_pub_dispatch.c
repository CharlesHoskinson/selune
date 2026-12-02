/*
 * Verify-only CPU capability dispatch TU for hoskinson/agentic_crypto_curve.
 * Compiled separately without ADX/BMI2 and with -fno-lto (JASMIN-SF-020).
 * Defines ONLY sfj_cpu_has_adx_bmi2 (weakly so guarded vault packages can
 * supply the full strong dispatch TU when linked into the same binary).
 */
#define SFJ_PUB_ONLY 1
#if defined(__GNUC__) || defined(__clang__)
#pragma weak sfj_cpu_has_adx_bmi2
#endif
#include "sfj_pub_deps/sf_jasmin_dispatch_c.h"
