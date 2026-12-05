/* Public verify-only x86-64 Jasmin secp256k1 kernel (no-op on non-x86-64). */
#if defined(__x86_64__)
#include "sfj_pub_deps/x86_k1_point_pub_s.h"
#else
	.section ".note.GNU-stack","",%progbits
#endif
