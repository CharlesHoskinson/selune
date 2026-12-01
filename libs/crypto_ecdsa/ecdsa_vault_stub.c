/*
 * Native-only C-FFI stub for hoskinson/agentic_crypto_ecdsa sealed GuardedSecretVault
 * (`F-02`, `SOL-03`, `CAG-23/24`).
 *
 * Includes the single C11 source of truth (`../crypto_ffi/csrc/mbcrypto.c`) with weak
 * symbol linkage so that:
 * 1. Standalone native builds of `libs/crypto_ecdsa` link the real guarded mmap +
 *    mlock + MADV_DONTFORK + MADV_DONTDUMP + explicit_bzero arena + RFC 6979 DRBG.
 * 2. Combined binaries that also link `libs/crypto_ffi/mbcrypto_stub.c` (strong linkage)
 *    resolve every `mbcrypto_*` call into the single process-global arena in `crypto_ffi`.
 * 3. Verify-only binaries built with `-ffunction-sections -fdata-sections -Wl,--gc-sections`
 *    (such as `selune_mcw.exe`) garbage-collect 100% of this stub (0 defined symbols).
 */

#ifndef _POSIX_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#endif
#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE
#endif

#if defined(__GNUC__) || defined(__clang__)
#define MBCRYPTO_LINKAGE __attribute__((weak))
#endif

#include "../crypto_ffi/csrc/mbcrypto.c"
#include <moonbit.h>

MOONBIT_FFI_EXPORT
uint32_t moonbit_ecdsa_vault_policy_flags(void) {
    return mbcrypto_secret_arena_policy_flags();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_alloc_strict(
    const uint8_t *src, int32_t len, uint64_t *out_status)
{
    int32_t mlocked = 0;
    uint64_t status = 0ULL;
    uint64_t handle = mbcrypto_mbt_secret_alloc_with_flags(
        len, MBCRYPTO_ALLOC_STRICT_GUARDED, &mlocked, &status);
    if (status != 0ULL || handle == 0ULL) {
        if (out_status != NULL) {
            *out_status = status != 0ULL
                ? status
                : (((uint64_t)MBCRYPTO_ERR_INTERNAL << 32) | (uint64_t)MBCRYPTO_DETAIL_ARENA_INIT_FAILED);
        }
        return 0ULL;
    }
    if (mlocked == 0) {
        (void)mbcrypto_mbt_secret_wipe_free(handle);
        if (out_status != NULL) {
            *out_status = ((uint64_t)MBCRYPTO_ERR_INTERNAL << 32) | (uint64_t)MBCRYPTO_DETAIL_MLOCK_REQUIRED;
        }
        return 0ULL;
    }
    uint64_t load_status = mbcrypto_mbt_secret_load(handle, src, len);
    if (load_status != 0ULL) {
        (void)mbcrypto_mbt_secret_wipe_free(handle);
        if (out_status != NULL) {
            *out_status = load_status;
        }
        return 0ULL;
    }
    if (out_status != NULL) {
        *out_status = 0ULL;
    }
    return handle;
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_free(uint64_t handle) {
    return mbcrypto_mbt_secret_wipe_free(handle);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_read_u64_le4(
    uint64_t handle, uint64_t *out4, int32_t out4_len)
{
    return mbcrypto_mbt_secret_read_u64_le4(handle, out4, out4_len);
}

MOONBIT_FFI_EXPORT
void moonbit_ecdsa_vault_wipe_u64_array(uint64_t *buf, int32_t len) {
    mbcrypto_mbt_wipe_u64_array(buf, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_rfc6979_derive_k(
    uint64_t secret_handle,
    const uint8_t *digest32,
    int32_t digest_len,
    const uint8_t *order_be32,
    int32_t order_len,
    uint32_t retry_idx,
    uint64_t *out_status)
{
    return mbcrypto_mbt_rfc6979_sha256_derive_k(
        secret_handle,
        digest32,
        digest_len,
        order_be32,
        order_len,
        retry_idx,
        MBCRYPTO_ALLOC_STRICT_GUARDED,
        out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_sign_scalar_ct(
    uint32_t curve_id,
    uint64_t d_handle,
    uint64_t k_handle,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    return mbcrypto_mbt_ecdsa_sign_scalar_ct_domain(
        MBCRYPTO_DOMAIN_ECDSA_VAULT,
        curve_id,
        d_handle,
        k_handle,
        r_be32,
        r_len,
        digest32,
        digest_len,
        normalize_low_s,
        out_s_be32,
        out_s_len,
        out_was_high_s);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_sign_s_rfc6979_ct(
    uint32_t curve_id,
    uint64_t d_handle,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    return mbcrypto_mbt_ecdsa_sign_s_rfc6979_ct_domain(
        MBCRYPTO_DOMAIN_ECDSA_VAULT,
        curve_id,
        d_handle,
        r_be32,
        r_len,
        digest32,
        digest_len,
        retry_idx,
        normalize_low_s,
        out_s_be32,
        out_s_len,
        out_was_high_s);
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_ecdsa_vault_active_count(void) {
    return mbcrypto_secret_arena_active_count();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_read_count(void) {
    return mbcrypto_secret_arena_read_count();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_wipe_count(void) {
    return mbcrypto_secret_arena_wipe_count();
}
