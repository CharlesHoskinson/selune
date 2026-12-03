/* Secret CT x86-64 / ARMv8-A Jasmin P-256 signing kernel. */
#if defined(__x86_64__)
#include "sfj_ct_deps/x86_p256_point_ct_s.h"
#elif defined(__aarch64__)
#include "sfj_ct_deps/arm_p256_point_ct_s.h"
#else
	.section ".note.GNU-stack","",%progbits
#endif
