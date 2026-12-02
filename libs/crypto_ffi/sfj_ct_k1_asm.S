/* Secret CT x86-64 Jasmin secp256k1 signing kernel (no-op on non-x86-64). */
#if defined(__x86_64__)
#include "sfj_ct_deps/x86_k1_point_ct_s.h"
#else
	.section ".note.GNU-stack","",%progbits
#endif
