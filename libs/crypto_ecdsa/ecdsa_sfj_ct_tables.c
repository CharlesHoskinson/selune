/* Weak secret CT Booth comb tables for standalone crypto_ecdsa vault builds.
 * Overridden by strong libs/crypto_ffi/sfj_ct_tables.c in combined binaries,
 * and completely unreferenced / GC'd out of verify-only selune_mcw. */
#if defined(__GNUC__) || defined(__clang__)
#pragma weak sfj_k1_ct_table_sha256
#pragma weak sfj_k1_ct_comb_table
#pragma weak sfj_p256_precomp_ct_meta
#pragma weak sfj_p256_precomp_ct_table
#endif
#include "sfj_ct_deps/sf_precomp_secp_ct_c.h"
#include "sfj_ct_deps/sf_precomp_p256_ct_c.h"
