/* Public verify-only AArch64 P-256 kernel TU (no-op on non-AArch64). */
#if defined(__aarch64__)
#define SFJ_PUB_ONLY 1
#define SFJ_P256_PUB_ONLY 1
#include "sfj_pub_deps/aarch64/arm_p256_point_pub_c.h"
#else
typedef int sfj_pub_arm_p256_unused_t;
#endif
