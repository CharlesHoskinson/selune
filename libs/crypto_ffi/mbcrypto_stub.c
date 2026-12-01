/*
 * MoonBit 1.0 RC1 native C-FFI stub bridging hoskinson/agentic_crypto_ffi
 * to the C ABI v1 implementation in csrc/mbcrypto.c.
 */

#include <moonbit.h>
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
    return mbcrypto_mbt_secret_alloc(len, out_mlocked, out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_alloc_with_flags(
    int32_t len, uint32_t alloc_flags, int32_t *out_mlocked, uint64_t *out_status)
{
    return mbcrypto_mbt_secret_alloc_with_flags(len, alloc_flags, out_mlocked, out_status);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_load(
    uint64_t handle, const uint8_t *src, int32_t len)
{
    return mbcrypto_mbt_secret_load(handle, src, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_read(
    uint64_t handle, uint8_t *dst, int32_t len)
{
    return mbcrypto_mbt_secret_read(handle, dst, len);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_read_u64_le4(
    uint64_t handle, uint64_t *out4, int32_t out4_len)
{
    return mbcrypto_mbt_secret_read_u64_le4(handle, out4, out4_len);
}

MOONBIT_FFI_EXPORT
void moonbit_mbcrypto_wipe_u64_array(uint64_t *buf, int32_t len) {
    mbcrypto_mbt_wipe_u64_array(buf, len);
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
    return mbcrypto_mbt_rfc6979_sha256_derive_k(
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
uint64_t moonbit_mbcrypto_secret_arena_read_count(void) {
    return mbcrypto_secret_arena_read_count();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_wipe_free(uint64_t handle) {
    return mbcrypto_mbt_secret_wipe_free(handle);
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_wipe_all(void) {
    return mbcrypto_mbt_secret_wipe_all();
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_secret_arena_active_count(void) {
    return mbcrypto_secret_arena_active_count();
}

MOONBIT_FFI_EXPORT
uint64_t moonbit_mbcrypto_secret_arena_wipe_count(void) {
    return mbcrypto_secret_arena_wipe_count();
}

MOONBIT_FFI_EXPORT
int32_t moonbit_mbcrypto_secret_slot_is_wiped(uint64_t handle) {
    return mbcrypto_mbt_secret_slot_is_wiped(handle);
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_secret_arena_policy_flags(void) {
    return mbcrypto_secret_arena_policy_flags();
}

MOONBIT_FFI_EXPORT
uint32_t moonbit_mbcrypto_key_arena_policy_flags(void) {
    return mbcrypto_mbt_key_arena_policy_flags();
}
