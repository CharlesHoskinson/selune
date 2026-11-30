#ifndef MBCRYPTO_H
#define MBCRYPTO_H

/*
 * MoonBit Agentic Platform — Optional Keyed Crypto C ABI v1 (Architecture Sec 16)
 *
 * Security boundary properties:
 * - Opaque 64-bit handles: low 32 bits = 1-based slot id, high 32 bits = generation (!= 0).
 *   Handle 0 is always invalid; stale / retired handles are deterministically rejected.
 * - Secrets remain inside the foreign library slot table; callers only ever hold handles.
 * - Zero unwinding/panics across the ABI boundary; every entry point returns mbcrypto_status_t.
 * - Best-effort explicit volatile zeroization on key release and stack scratch teardown.
 *   (Note: per Sec 16, registers/compiler spills/OS paging remain outside zeroization guarantees.)
 * - In-flight cancellation protection: mbcrypto_key_free transitions the slot to RETIRING
 *   (rejecting all new calls) and waits for active in-flight operations to drain before zeroizing.
 */

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define MBCRYPTO_ABI_VERSION     1U
#define MBCRYPTO_HMAC_SHA256_LEN 32U
#define MBCRYPTO_MAX_SLOTS       1024U
#define MBCRYPTO_MAX_SCOPES      256U
#define MBCRYPTO_MAX_KEY_LEN     (16U * 1024U * 1024U)   /* 16 MiB */
#define MBCRYPTO_MAX_MSG_LEN     (256U * 1024U * 1024U)  /* 256 MiB */

/* PROPOSED ABI v1, for keyed operations only (Architecture Sec 16) */
typedef uint64_t mbcrypto_handle_t; /* slot + generation */

typedef struct {
    uint32_t code;
    uint32_t detail;
} mbcrypto_status_t;

/* Status codes */
enum {
    MBCRYPTO_OK                  = 0U,
    MBCRYPTO_ERR_NULL_ARG        = 1U,
    MBCRYPTO_ERR_INVALID_HANDLE  = 2U,
    MBCRYPTO_ERR_STALE_HANDLE    = 3U,
    MBCRYPTO_ERR_CAPACITY        = 4U,
    MBCRYPTO_ERR_INVALID_LEN     = 5U,
    MBCRYPTO_ERR_INTERNAL        = 6U,
    MBCRYPTO_ERR_PANIC_CONTAINED = 7U,
    MBCRYPTO_ERR_OUT_OF_BOUNDS   = 8U,
    MBCRYPTO_ERR_REENTRANT_CALL  = 9U,
    MBCRYPTO_ERR_ESCAPED_VIEW    = 10U
};

/* Status detail codes */
enum {
    MBCRYPTO_DETAIL_NONE                 = 0U,
    MBCRYPTO_DETAIL_WAITED_IN_FLIGHT     = 1U,
    MBCRYPTO_DETAIL_NULL_KEY             = 2U,
    MBCRYPTO_DETAIL_NULL_OUT             = 3U,
    MBCRYPTO_DETAIL_NULL_MSG             = 4U,
    MBCRYPTO_DETAIL_SLOT_RANGE           = 5U,
    MBCRYPTO_DETAIL_GEN_MISMATCH         = 6U,
    MBCRYPTO_DETAIL_SLOT_RETIRING        = 7U,
    MBCRYPTO_DETAIL_SLOT_FREE            = 8U,
    MBCRYPTO_DETAIL_LEN_LIMIT            = 9U,
    MBCRYPTO_DETAIL_TRAP_CAUGHT          = 10U,
    MBCRYPTO_DETAIL_SLOT_EXHAUSTED       = 11U,
    MBCRYPTO_DETAIL_NEG_OFFSET           = 12U,
    MBCRYPTO_DETAIL_NEG_LEN              = 13U,
    MBCRYPTO_DETAIL_OOB_SLICE            = 14U,
    MBCRYPTO_DETAIL_REENTRY_DENIED       = 15U,
    MBCRYPTO_DETAIL_VIEW_EXPIRED         = 16U,
    MBCRYPTO_DETAIL_VIEW_THREAD_MISMATCH = 17U,
    MBCRYPTO_DETAIL_SCOPE_CAPACITY       = 18U
};

/* Core ABI v1 functions (exact signatures from Architecture Sec 16) */
mbcrypto_status_t mbcrypto_hmac_sha256_key_new(
    const uint8_t *key, size_t key_len, mbcrypto_handle_t *out);

mbcrypto_status_t mbcrypto_hmac_sha256(
    mbcrypto_handle_t h, const uint8_t *msg, size_t len, uint8_t out32[32]);

mbcrypto_status_t mbcrypto_key_free(mbcrypto_handle_t h);

/* Scoped foreign byte view guards (SCR-016):
 * Confines every borrowed view to its synchronous foreign call on its owning thread,
 * rejects len > total - offset before pointer arithmetic, and forbids callback reentry. */
mbcrypto_status_t mbcrypto_scope_enter(uint64_t *out_scope_id);
mbcrypto_status_t mbcrypto_scope_validate(uint64_t scope_id);
mbcrypto_status_t mbcrypto_scope_exit(uint64_t scope_id);
uint32_t mbcrypto_active_scopes_count(void);

mbcrypto_status_t mbcrypto_hmac_sha256_slice(
    mbcrypto_handle_t h,
    uint64_t scope_id,
    const uint8_t *backing,
    size_t total,
    size_t offset,
    size_t len,
    uint8_t out32[32]);

mbcrypto_status_t mbcrypto_ct_equal_slice(
    uint64_t scope_id,
    const uint8_t *backing,
    size_t total,
    size_t offset,
    size_t len,
    const uint8_t *other,
    size_t other_len,
    int *out_eq);

/* Utility and diagnostics (never expose secret material) */
uint32_t mbcrypto_abi_version(void);
int mbcrypto_ct_equal32(const uint8_t a[32], const uint8_t b[32]);
uint32_t mbcrypto_active_slots_count(void);

/* Flat-return C shims for MoonBit native FFI (which prefers scalar returns) */
uint64_t mbcrypto_mbt_key_new(const uint8_t *key, int32_t key_len, uint64_t *out_status);
uint64_t mbcrypto_mbt_hmac_sha256(mbcrypto_handle_t h, const uint8_t *msg, int32_t msg_len, uint8_t *out32);
uint64_t mbcrypto_mbt_key_free(mbcrypto_handle_t h);
uint64_t mbcrypto_mbt_scope_enter(uint64_t *out_status);
uint64_t mbcrypto_mbt_scope_validate(uint64_t scope_id);
uint64_t mbcrypto_mbt_scope_exit(uint64_t scope_id);
uint32_t mbcrypto_mbt_active_scopes_count(void);
uint64_t mbcrypto_mbt_hmac_sha256_slice(
    mbcrypto_handle_t h,
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    uint8_t *out32);
uint64_t mbcrypto_mbt_ct_equal_slice(
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    const uint8_t *other,
    int32_t other_len,
    int32_t *out_eq);

#ifdef MBCRYPTO_TEST_HOOKS
typedef void (*mbcrypto_hook_fn)(void *ctx);
void mbcrypto_test_set_in_flight_hook(mbcrypto_hook_fn fn, void *ctx);
int mbcrypto_test_slot_is_zeroed(mbcrypto_handle_t h);
int mbcrypto_test_slot_is_exhausted(mbcrypto_handle_t h);
mbcrypto_handle_t mbcrypto_test_set_slot_generation(mbcrypto_handle_t h, uint32_t gen);
mbcrypto_status_t mbcrypto_test_trigger_panic_containment(void);
#endif

#ifdef __cplusplus
}
#endif

#endif /* MBCRYPTO_H */
