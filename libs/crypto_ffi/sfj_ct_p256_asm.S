/* Secret CT x86-64 Jasmin P-256 signing kernel (no-op on non-x86-64). */
#if defined(__x86_64__)
#include "sfj_ct_deps/x86_p256_point_ct_s.h"
#else
	.section ".note.GNU-stack","",%progbits
#endif
