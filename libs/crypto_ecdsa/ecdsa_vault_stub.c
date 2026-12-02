/*
 * Native-only C-FFI stub for hoskinson/agentic_crypto_ecdsa sealed GuardedSecretVault
 * (`F-02`, `SOL-03`, `CAG-23/24`, `A7`, `D6`).
 *
 * Routes all vault allocations and signing operations through the curve- and
 * generation-tagged `mbcrypto_mbt_vault_handle_*` API backed by
 * `MBCRYPTO_DOMAIN_ECDSA_VAULT` (blocking untyped `crypto_ffi` secret reads/wipes
 * on live signer slots).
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

#ifndef SELUNE_RELEASE_BUILD
#define SELUNE_RELEASE_BUILD 1
#endif
#define MBCRYPTO_ENABLE_SFJ_CT 1
#include "../crypto_ffi/csrc/mbcrypto.c"
#include <moonbit.h>

MOONBIT_FFI_EXPORT
uint32_t moonbit_ecdsa_vault_policy_flags(void) {
    return mbcrypto_secret_arena_policy_flags();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_alloc_strict(
    uint32_t curve_id,
    const uint8_t *src,
    int32_t len,
    uint64_t *out_token,
    uint64_t *out_generation)
{
    return mbcrypto_mbt_vault_handle_alloc_from_bytes(
        curve_id,
        src,
        len,
        MBCRYPTO_ALLOC_STRICT_GUARDED,
        out_token,
        out_generation);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_alloc_strict_wipeable(
    uint32_t curve_id,
    uint8_t *src,
    int32_t len,
    uint64_t *out_token,
    uint64_t *out_generation)
{
    uint64_t st = mbcrypto_mbt_vault_handle_alloc_from_bytes(
        curve_id,
        src,
        len,
        MBCRYPTO_ALLOC_STRICT_GUARDED,
        out_token,
        out_generation);
    mbcrypto_mbt_wipe_byte_array(src, len);
    return st;
}

MOONBIT_FFI_EXPORT
void moonbit_ecdsa_vault_wipe_byte_array(uint8_t *buf, int32_t len) {
    mbcrypto_mbt_wipe_byte_array(buf, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_derive_pub_and_fp_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint8_t *out_pub_comp33,
    int32_t out_pub_len,
    uint8_t *out_fp32,
    int32_t out_fp_len)
{
    return mbcrypto_mbt_vault_handle_derive_pub_and_fp_ct(
        curve_id,
        token,
        expected_generation,
        out_pub_comp33,
        out_pub_len,
        out_fp32,
        out_fp_len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_sign_schnorr_bip340_ct(
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *expected_pub_xonly32,
    int32_t expected_pub_len,
    const uint8_t *msg,
    int32_t msg_len,
    const uint8_t *aux32,
    int32_t aux_len,
    uint8_t *out_sig64,
    int32_t out_sig_len)
{
    return mbcrypto_mbt_vault_handle_sign_schnorr_bip340_ct(
        token,
        expected_generation,
        msg,
        msg_len,
        aux32,
        aux_len,
        expected_pub_xonly32,
        expected_pub_len,
        out_sig64,
        out_sig_len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_free(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    return mbcrypto_mbt_vault_handle_wipe_and_free(
        curve_id, token, expected_generation);
}

MOONBIT_FFI_EXPORT
int32_t moonbit_ecdsa_vault_handle_is_live(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    return mbcrypto_mbt_vault_handle_is_live(
        curve_id, token, expected_generation);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_read_u64_le4(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint64_t *out4,
    int32_t out4_len)
{
    return mbcrypto_mbt_vault_handle_read_u64_le4(
        curve_id, token, expected_generation, out4, out4_len);
}

MOONBIT_FFI_EXPORT
void moonbit_ecdsa_vault_wipe_u64_array(uint64_t *buf, int32_t len) {
    mbcrypto_mbt_wipe_u64_array(buf, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_derive_rfc6979_k(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    uint64_t *out_k_token,
    uint64_t *out_k_generation)
{
    return mbcrypto_mbt_vault_handle_derive_rfc6979_k(
        curve_id,
        d_token,
        d_expected_generation,
        digest32,
        digest_len,
        retry_idx,
        MBCRYPTO_ALLOC_STRICT_GUARDED,
        out_k_token,
        out_k_generation);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_sign_attempt_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    int32_t normalize_low_s,
    uint8_t *out_r_be32,
    int32_t out_r_len,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    return mbcrypto_mbt_vault_handle_sign_attempt_rfc6979_ct(
        curve_id,
        token,
        expected_generation,
        digest32,
        digest_len,
        retry_idx,
        normalize_low_s,
        out_r_be32,
        out_r_len,
        out_s_be32,
        out_s_len,
        out_was_high_s);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_ecdsa_vault_handle_sign_scalar_ct(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    uint64_t k_token,
    uint64_t k_expected_generation,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s)
{
    return mbcrypto_mbt_vault_handle_sign_scalar_ct(
        curve_id,
        d_token,
        d_expected_generation,
        k_token,
        k_expected_generation,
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
