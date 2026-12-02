/* Weak secret CT signing bridge for standalone crypto_ecdsa vault builds. */
#if defined(__GNUC__) || defined(__clang__)
#define SFJ_CT_BRIDGE_LINKAGE __attribute__((visibility("hidden"), weak))
#endif
#include "sfj_ct_deps/sf_jasmin_ct_bridge_c.h"
