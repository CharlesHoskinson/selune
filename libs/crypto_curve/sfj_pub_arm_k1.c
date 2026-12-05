/* Public verify-only AArch64 secp256k1 kernel TU (no-op on non-AArch64). */
#if defined(__aarch64__)
#define SFJ_PUB_ONLY 1
#define SFJ_SECP_PUB_ONLY 1
#include "sfj_pub_deps/arm_k1_point_pub_c.h"
#else
typedef int sfj_pub_arm_k1_unused_t;
#endif
