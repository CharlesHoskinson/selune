/* Public verify-only x86-64 Jasmin P-256 kernel (no-op on non-x86-64). */
#if defined(__x86_64__)
#include "sfj_pub_deps/x86_p256_point_pub_s.h"
#else
	.section ".note.GNU-stack","",%progbits
#endif
