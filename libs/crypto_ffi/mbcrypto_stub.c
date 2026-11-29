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
