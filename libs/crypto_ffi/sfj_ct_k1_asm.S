/* Secret CT x86-64 / ARMv8-A Jasmin secp256k1 signing kernel. */
#if defined(__x86_64__)
#include "sfj_ct_deps/x86_k1_point_ct_s.h"
#elif defined(__aarch64__)
#include "sfj_ct_deps/arm_k1_point_ct_s.h"
#else
	.section ".note.GNU-stack","",%progbits
#endif
