/*
 * MoonBit 1.0 RC1 native C-FFI stub bridging hoskinson/agentic_crypto_ffi
 * to the C ABI v1 implementation in csrc/mbcrypto.c.
 */

#include <moonbit.h>
#ifndef SELUNE_RELEASE_BUILD
#define SELUNE_RELEASE_BUILD 1
#endif
#define MBCRYPTO_ENABLE_SFJ_CT 1
#include "csrc/mbcrypto.c"

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_key_new(
    const uint8_t *key, int32_t key_len, uint64_t *out_status)
{
    return mbcrypto_mbt_key_new(key, key_len, out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_hmac_sha256(
    uint64_t handle, const uint8_t *msg, int32_t msg_len, uint8_t *out32)
{
    return mbcrypto_mbt_hmac_sha256(handle, msg, msg_len, out32);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_key_free(uint64_t handle) {
    return mbcrypto_mbt_key_free(handle);
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_abi_version(void) {
    return mbcrypto_abi_version();
}

MOONBIT_FFI_EXPORT
int32_t moonbit_mbcrypto_ct_equal32(const uint8_t *a, const uint8_t *b) {
    return mbcrypto_ct_equal32(a, b);
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_active_slots_count(void) {
    return mbcrypto_active_slots_count();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_scope_enter(uint64_t *out_status) {
    return mbcrypto_mbt_scope_enter(out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_scope_validate(uint64_t scope_id) {
    return mbcrypto_mbt_scope_validate(scope_id);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_scope_exit(uint64_t scope_id) {
    return mbcrypto_mbt_scope_exit(scope_id);
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_active_scopes_count(void) {
    return mbcrypto_mbt_active_scopes_count();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_hmac_sha256_slice(
    uint64_t handle,
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    uint8_t *out32)
{
    return mbcrypto_mbt_hmac_sha256_slice(
        handle, scope_id, backing, total, offset, len, out32);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_ct_equal_slice(
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    const uint8_t *other,
    int32_t other_len,
    int32_t *out_eq)
{
    return mbcrypto_mbt_ct_equal_slice(
        scope_id, backing, total, offset, len, other, other_len, out_eq);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_alloc(
    int32_t len, int32_t *out_mlocked, uint64_t *out_status)
{
    return mbcrypto_mbt_secret_alloc_domain(
        MBCRYPTO_DOMAIN_GENERAL, len, MBCRYPTO_ALLOC_BEST_EFFORT, out_mlocked, out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_alloc_with_flags(
    int32_t len, uint32_t alloc_flags, int32_t *out_mlocked, uint64_t *out_status)
{
    return mbcrypto_mbt_secret_alloc_domain(
        MBCRYPTO_DOMAIN_GENERAL, len, alloc_flags, out_mlocked, out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_load(
    uint64_t handle, const uint8_t *src, int32_t len)
{
    return mbcrypto_mbt_secret_load_domain(MBCRYPTO_DOMAIN_GENERAL, handle, src, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_read(
    uint64_t handle, uint8_t *dst, int32_t len)
{
    return mbcrypto_mbt_secret_read_domain(MBCRYPTO_DOMAIN_GENERAL, handle, dst, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_read_u64_le4(
    uint64_t handle, uint64_t *out4, int32_t out4_len)
{
    return mbcrypto_mbt_secret_read_u64_le4_domain(
        MBCRYPTO_DOMAIN_GENERAL, handle, out4, out4_len);
}

MOONBIT_FFI_EXPORT
void moonbit_mbcrypto_wipe_u64_array(uint64_t *buf, int32_t len) {
    mbcrypto_mbt_wipe_u64_array(buf, len);
}

MOONBIT_FFI_EXPORT
void moonbit_mbcrypto_wipe_byte_array(uint8_t *buf, int32_t len) {
    mbcrypto_mbt_wipe_byte_array(buf, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_rfc6979_sha256_derive_k(
    uint64_t secret_handle,
    const uint8_t *digest32,
    int32_t digest_len,
    const uint8_t *order_be32,
    int32_t order_len,
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_status)
{
    return mbcrypto_mbt_rfc6979_sha256_derive_k_domain(
        MBCRYPTO_DOMAIN_GENERAL,
        secret_handle,
        digest32,
        digest_len,
        order_be32,
        order_len,
        retry_idx,
        alloc_flags,
        out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_ecdsa_sign_scalar_ct(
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
        MBCRYPTO_DOMAIN_GENERAL,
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
uint64_t moonbit_mbcrypto_ecdsa_sign_s_rfc6979_ct(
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
        MBCRYPTO_DOMAIN_GENERAL,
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
uint64_t moonbit_mbcrypto_secret_arena_read_count(void) {
    return mbcrypto_secret_arena_read_count();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_wipe_free(uint64_t handle) {
    return mbcrypto_mbt_secret_wipe_free_domain(MBCRYPTO_DOMAIN_GENERAL, handle);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_wipe_all(void) {
    return mbcrypto_mbt_secret_wipe_all_domain(MBCRYPTO_DOMAIN_GENERAL);
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_secret_arena_active_count(void) {
    return mbcrypto_secret_arena_active_count();
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_secret_arena_domain_active_count(uint32_t domain) {
    return mbcrypto_secret_arena_domain_active_count(domain);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_arena_wipe_count(void) {
    return mbcrypto_secret_arena_wipe_count();
}

MOONBIT_FFI_EXPORT
int32_t moonbit_mbcrypto_secret_slot_is_wiped(uint64_t handle) {
    return mbcrypto_mbt_secret_slot_is_wiped_domain(MBCRYPTO_DOMAIN_GENERAL, handle);
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_secret_arena_policy_flags(void) {
    return mbcrypto_secret_arena_policy_flags();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_global_gen_epoch(void) {
    return mbcrypto_global_gen_epoch();
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_key_arena_policy_flags(void) {
    return mbcrypto_mbt_key_arena_policy_flags();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_alloc_from_bytes(
    uint32_t curve_id,
    const uint8_t *secret32,
    int32_t secret_len,
    uint32_t alloc_flags,
    uint64_t *out_token,
    uint64_t *out_generation)
{
    return mbcrypto_mbt_vault_handle_alloc_from_bytes(
        curve_id, secret32, secret_len, alloc_flags, out_token, out_generation);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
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
        curve_id, token, expected_generation, digest32, digest_len,
        retry_idx, normalize_low_s, out_r_be32, out_r_len,
        out_s_be32, out_s_len, out_was_high_s);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_sign_schnorr_bip340_ct(
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *msg,
    int32_t msg_len,
    const uint8_t *aux32,
    int32_t aux_len,
    const uint8_t *expected_pub_xonly32,
    int32_t pub_len,
    uint8_t *out_sig64,
    int32_t out_sig_len)
{
    return mbcrypto_mbt_vault_handle_sign_schnorr_bip340_ct(
        token, expected_generation, msg, msg_len,
        aux32, aux_len, expected_pub_xonly32, pub_len,
        out_sig64, out_sig_len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_schnorr_sign_bip340_ct_domain(
    uint64_t d_handle,
    const uint8_t *msg,
    int32_t msg_len,
    const uint8_t *aux32,
    int32_t aux_len,
    const uint8_t *expected_pub_xonly32,
    int32_t pub_len,
    uint8_t *out_sig64,
    int32_t out_sig_len)
{
    return mbcrypto_mbt_schnorr_sign_bip340_ct_domain(
        MBCRYPTO_DOMAIN_GENERAL, d_handle, msg, msg_len,
        aux32, aux_len, expected_pub_xonly32, pub_len,
        out_sig64, out_sig_len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_derive_pub_and_fp_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint8_t *out_pub_sec1_33,
    int32_t out_pub_len,
    uint8_t *out_fp32,
    int32_t out_fp_len)
{
    return mbcrypto_mbt_vault_handle_derive_pub_and_fp_ct(
        curve_id, token, expected_generation,
        out_pub_sec1_33, out_pub_len, out_fp32, out_fp_len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_sign_s_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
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
    return mbcrypto_mbt_vault_handle_sign_s_rfc6979_ct(
        curve_id, token, expected_generation, r_be32, r_len,
        digest32, digest_len, retry_idx, normalize_low_s,
        out_s_be32, out_s_len, out_was_high_s);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_sign_scalar_ct(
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
        curve_id, d_token, d_expected_generation, k_token, k_expected_generation,
        r_be32, r_len, digest32, digest_len, normalize_low_s,
        out_s_be32, out_s_len, out_was_high_s);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_derive_rfc6979_k(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_k_token,
    uint64_t *out_k_generation)
{
    return mbcrypto_mbt_vault_handle_derive_rfc6979_k(
        curve_id, d_token, d_expected_generation, digest32, digest_len,
        retry_idx, alloc_flags, out_k_token, out_k_generation);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_vault_handle_read_u64_le4(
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
uint64_t moonbit_mbcrypto_vault_handle_wipe_and_free(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    return mbcrypto_mbt_vault_handle_wipe_and_free(
        curve_id, token, expected_generation);
}

MOONBIT_FFI_EXPORT
int32_t moonbit_mbcrypto_vault_handle_is_live(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation)
{
    return mbcrypto_mbt_vault_handle_is_live(
        curve_id, token, expected_generation);
}

MOONBIT_FFI_EXPORT
int32_t moonbit_mbcrypto_c_source_sha256(uint8_t *out_buf, int32_t out_cap) {
    return mbcrypto_mbt_c_source_sha256(out_buf, out_cap);
}

MOONBIT_FFI_EXPORT
int32_t moonbit_mbcrypto_build_fingerprint(uint8_t *out_buf, int32_t out_cap) {
    return mbcrypto_mbt_build_fingerprint(out_buf, out_cap);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_verify_source_file_sha256(
    const uint8_t *path_utf8,
    int32_t path_len,
    uint8_t *out_live_hex64,
    int32_t out_cap)
{
    return mbcrypto_mbt_verify_source_file_sha256(
        path_utf8, path_len, out_live_hex64, out_cap);
}
