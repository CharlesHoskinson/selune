#ifndef SILVERFIRE_H
#define SILVERFIRE_H

/*
 * Silverfire v1.0 C11 Foreign Function Interface.
 *
 * Host client transport and lifetime layer:
 * - Zero MoonBit runtime state in the caller process.
 * - All public verification executes in isolated posix_spawn+exec selune-mcw
 *   worker processes over bounded 32-byte SFMT v1 AF_UNIX socketpair frames.
 * - Thread-safe concurrent calls from C, C++, Rust, Go, Haskell, and JVM hosts.
 * - Strict separation between transport status (sf_status_t) and typed
 *   per-item verification outcomes (sf_verify_outcome_t).
 */

#include <stddef.h>
#include <stdint.h>

#if defined(__cplusplus)
extern "C" {
#endif

#if defined(__GNUC__) || defined(__clang__)
#define SF_API __attribute__((visibility("default")))
#else
#define SF_API
#endif

#if defined(__cplusplus)
#define SF_ALIGNOF(T) alignof(T)
#else
#define SF_ALIGNOF(T) _Alignof(T)
#endif

/* ========================================================================= */
/* Frozen Numeric ABI Constants (Shared 1:1 across C, C++, Rust, Haskell, TS)*/
/* ========================================================================= */

#define SF_ABI_MAJOR 1U
#define SF_ABI_MINOR 0U
#define SF_ABI_VERSION (((SF_ABI_MAJOR) << 16) | (SF_ABI_MINOR))

/* Fixed-width transport / lifecycle status codes (int32_t). */
typedef int32_t sf_status_t;

#define SF_OK                       ((sf_status_t)0)
#define SF_ERR_BAD_ABI              ((sf_status_t)-1)
#define SF_ERR_BAD_ARG              ((sf_status_t)-2)
#define SF_ERR_BUFFER_TOO_SMALL     ((sf_status_t)-3)
#define SF_ERR_CLOSED               ((sf_status_t)-4)
#define SF_ERR_DEADLINE             ((sf_status_t)-5)
#define SF_ERR_WORKER_FAULT         ((sf_status_t)-6)
#define SF_ERR_UNSUPPORTED          ((sf_status_t)-7)
#define SF_ERR_SPAWN_FAILED         ((sf_status_t)-8)
#define SF_ERR_HANDSHAKE_MISMATCH   ((sf_status_t)-9)
#define SF_ERR_CANCELLED            ((sf_status_t)-10)
#define SF_ERR_FORKED               ((sf_status_t)-11)

/* Fixed-width per-item cryptographic verification outcomes (int32_t). */
typedef int32_t sf_verify_outcome_t;

#define SF_VERIFY_VALID             ((sf_verify_outcome_t)0)
#define SF_VERIFY_INVALID_SIGNATURE ((sf_verify_outcome_t)1)
#define SF_VERIFY_MALFORMED_INPUT   ((sf_verify_outcome_t)2)

/* Fixed-width verification profile selectors (uint32_t). */
typedef uint32_t sf_profile_t;

#define SF_PROFILE_SECP256K1_CIP49       ((sf_profile_t)1U)
#define SF_PROFILE_SECP256K1_BITCOIN_DER ((sf_profile_t)2U)
#define SF_PROFILE_P256_DER              ((sf_profile_t)3U)

/* Runtime capability bitmask (uint64_t). */
#define SF_CAP_SHA256           (1ULL << 0)
#define SF_CAP_ECDSA_VERIFY     (1ULL << 1)
#define SF_CAP_MT_POOL          (1ULL << 2)
#define SF_CAP_CUSTODY_SIGN     (1ULL << 3)
#define SF_CAP_PROVISIONED_HMAC (1ULL << 4)

/* Protocol & resource bounds. */
#define SF_DIGEST_LEN           32U
#define SF_CIP49_PUBKEY_LEN     33U
#define SF_CIP49_SIG_LEN        64U
#define SF_MAX_WORKERS          32U
#define SF_DEFAULT_CHUNK_SIZE   16U
#define SF_MAX_CHUNK_SIZE       256U
#define SF_MAX_FRAME_BYTES            4194304U
#define SF_MAX_BATCH_ITEMS            65536U
#define SF_MAX_AGGREGATE_BATCH_BYTES  (64U * 1024U * 1024U)
#define SF_DEFAULT_DEADLINE_MS        30000U

/* ========================================================================= */
/* Opaque Handle Types                                                       */
/* ========================================================================= */

typedef struct sf_context sf_context_t;
typedef struct sf_mt_pool sf_mt_pool_t;
typedef struct sf_signer  sf_signer_t;

/* ========================================================================= */
/* Versioned Fixed-Width Value Structs                                       */
/* ========================================================================= */

/* Read-only byte span. data may be NULL only when len == 0. */
typedef struct sf_bytes_view {
  const uint8_t *data;
  size_t len;
} sf_bytes_view_t;

/* Caller-owned mutable output buffer. out_len receives written or required length. */
typedef struct sf_bytes_mut {
  uint8_t *data;
  size_t cap;
  size_t out_len;
} sf_bytes_mut_t;

/* Versioned configuration for sf_context_open. */
typedef struct sf_context_config {
  uint32_t struct_size;
  uint32_t abi_version;
  uint32_t flags;
  uint32_t default_deadline_ms;
  uint32_t max_frame_bytes;
  uint32_t reserved0;
  const char *worker_bin_path;
  uint8_t expected_build_digest[32];
  uint8_t expected_table_digest[32];
} sf_context_config_t;

/* Versioned output buffer for sf_get_build_info. */
typedef struct sf_build_info {
  uint32_t struct_size;
  uint32_t abi_version;
  uint64_t capabilities;
  uint8_t build_digest[32];
  uint8_t table_digest[32];
  char version_str[32];
  char target_str[64];
  char protocol_str[32];
} sf_build_info_t;

/* Versioned worker-pool configuration for sf_mt_pool_open. */
typedef struct sf_mt_pool_limits {
  uint32_t struct_size;
  uint32_t abi_version;
  uint32_t workers;
  uint32_t chunk_size;
  uint32_t deadline_ms;
  uint32_t flags;
} sf_mt_pool_limits_t;

/* Single verification item in a multicore batch request. */
typedef struct sf_mt_verify_item {
  sf_profile_t profile;
  uint32_t reserved0;
  sf_bytes_view_t pubkey;
  sf_bytes_view_t input;
  sf_bytes_view_t signature;
} sf_mt_verify_item_t;

/* Versioned W-invariant receipt populated by sf_mt_verify_batch. */
typedef struct sf_mt_batch_receipt {
  uint32_t struct_size;
  uint32_t abi_version;
  uint64_t batch_id;
  uint64_t epoch;
  uint32_t workers_used;
  uint32_t chunk_size;
  uint32_t item_count;
  int32_t first_error_slot;
  uint8_t canonical_digest[32];
} sf_mt_batch_receipt_t;

/* Explicit sizeof/alignof probe structure for cross-language ABI verification. */
typedef struct sf_abi_layout_info {
  uint32_t struct_size;
  uint32_t abi_version;
  uint32_t sizeof_context_config;
  uint32_t alignof_context_config;
  uint32_t sizeof_build_info;
  uint32_t alignof_build_info;
  uint32_t sizeof_pool_limits;
  uint32_t alignof_pool_limits;
  uint32_t sizeof_verify_item;
  uint32_t alignof_verify_item;
  uint32_t sizeof_batch_receipt;
  uint32_t alignof_batch_receipt;
  uint32_t sizeof_bytes_view;
  uint32_t alignof_bytes_view;
  uint32_t sizeof_bytes_mut;
  uint32_t alignof_bytes_mut;
} sf_abi_layout_info_t;

/* Populate caller-side ABI layout probe from header definitions. */
static inline sf_abi_layout_info_t sf_abi_layout_local(void) {
  sf_abi_layout_info_t info;
  info.struct_size = (uint32_t)sizeof(sf_abi_layout_info_t);
  info.abi_version = SF_ABI_VERSION;
  info.sizeof_context_config = (uint32_t)sizeof(sf_context_config_t);
  info.alignof_context_config = (uint32_t)SF_ALIGNOF(sf_context_config_t);
  info.sizeof_build_info = (uint32_t)sizeof(sf_build_info_t);
  info.alignof_build_info = (uint32_t)SF_ALIGNOF(sf_build_info_t);
  info.sizeof_pool_limits = (uint32_t)sizeof(sf_mt_pool_limits_t);
  info.alignof_pool_limits = (uint32_t)SF_ALIGNOF(sf_mt_pool_limits_t);
  info.sizeof_verify_item = (uint32_t)sizeof(sf_mt_verify_item_t);
  info.alignof_verify_item = (uint32_t)SF_ALIGNOF(sf_mt_verify_item_t);
  info.sizeof_batch_receipt = (uint32_t)sizeof(sf_mt_batch_receipt_t);
  info.alignof_batch_receipt = (uint32_t)SF_ALIGNOF(sf_mt_batch_receipt_t);
  info.sizeof_bytes_view = (uint32_t)sizeof(sf_bytes_view_t);
  info.alignof_bytes_view = (uint32_t)SF_ALIGNOF(sf_bytes_view_t);
  info.sizeof_bytes_mut = (uint32_t)sizeof(sf_bytes_mut_t);
  info.alignof_bytes_mut = (uint32_t)SF_ALIGNOF(sf_bytes_mut_t);
  return info;
}

/* ========================================================================= */
/* Exported C11 ABI Surface (17 Core Functions + Runtime Layout Probe)       */
/*                                                                           */
/* Fail-closed output contract:                                              */
/* - On entry, sf_ecdsa_verify / sf_ecdsa_verify_cip49 initialize            */
/*   *out_outcome to SF_VERIFY_MALFORMED_INPUT; sf_mt_verify_batch           */
/*   pre-fills valid out_outcomes slots to SF_VERIFY_MALFORMED_INPUT and     */
/*   resets out_receipt (first_error_slot = item_count > 0 ? 0 : -1);        */
/*   sf_sha256 / sf_hmac_sha256 / sf_capabilities zero their output buffers. */
/* - Caller buffers only contain verified results when SF_OK is returned.    */
/* - The SFMT v1 startup exchange is a version/table-warmup handshake; the   */
/*   security trust anchor is the operator-pinned worker_bin_path.           */
/* - Handles are generation-tagged opaque tokens; stale handles after close  */
/*   and slot reuse always return SF_ERR_CLOSED and never alias new owners.  */
/* - Fork/exec contract: all worker sockets, pipes, exec FDs, and process    */
/*   handles carry O_CLOEXEC/SOCK_CLOEXEC. Context and pool handles are      */
/*   bound to the creating process PID; using or closing an inherited handle */
/*   in a forked child fails closed with SF_ERR_FORKED without acquiring     */
/*   parent locks or touching parent worker sockets or PIDs.                 */
/* - Thread-exit contract: workers are spawned by a context-owned supervisor */
/*   thread whose lifetime spans the context, so the thread that opens a     */
/*   context or pool may exit while other threads continue using it safely.  */
/* ========================================================================= */

/* 1. Return packed major/minor ABI version (SF_ABI_VERSION). */
SF_API uint32_t sf_abi_version(void);

/* 2. Query effective runtime capabilities from SFMT v1 version/table-warmup handshake. */
SF_API sf_status_t sf_capabilities(sf_context_t *ctx, uint64_t *out_bits);

/* 3. Open a thread-safe Silverfire client context pinned to worker_bin_path. */
SF_API sf_status_t sf_context_open(
    const sf_context_config_t *config,
    sf_context_t **out_ctx);

/* 4. Drain in-flight work, reap worker process, and mark context closed. */
SF_API sf_status_t sf_context_close(sf_context_t *ctx);

/* 5. Copy version, target, capability mask, and handshake digests to caller buffer. */
SF_API sf_status_t sf_get_build_info(
    sf_context_t *ctx,
    sf_build_info_t *out_info);

/* 6. Bounded one-shot SHA-256 hash executed via pinned worker process. */
SF_API sf_status_t sf_sha256(
    sf_context_t *ctx,
    sf_bytes_view_t message,
    uint8_t out32[32]);

/* 7. Provisioned-key HMAC-SHA256 (SF_ERR_UNSUPPORTED until provider gate closes). */
SF_API sf_status_t sf_hmac_sha256(
    sf_context_t *ctx,
    sf_bytes_view_t key_ref,
    sf_bytes_view_t message,
    uint8_t out32[32]);

/* 8. Profile-typed ECDSA verification preserving invalid vs malformed distinction. */
SF_API sf_status_t sf_ecdsa_verify(
    sf_context_t *ctx,
    sf_profile_t profile,
    sf_bytes_view_t key,
    sf_bytes_view_t input,
    sf_bytes_view_t signature,
    sf_verify_outcome_t *out_outcome);

/* 9. Cardano CIP-49 / Plutus V3 secp256k1 verification (33B key, 32B digest, 64B sig). */
SF_API sf_status_t sf_ecdsa_verify_cip49(
    sf_context_t *ctx,
    const uint8_t key33[33],
    const uint8_t digest32[32],
    const uint8_t sig64[64],
    sf_verify_outcome_t *out_outcome);

/* 10. Open a persistent W-worker public verification pool bound to ctx. */
SF_API sf_status_t sf_mt_pool_open(
    sf_context_t *ctx,
    const sf_mt_pool_limits_t *limits,
    sf_mt_pool_t **out_pool);

/* 11. Verify a bounded batch in parallel across pool workers in canonical slot order. */
SF_API sf_status_t sf_mt_verify_batch(
    sf_mt_pool_t *pool,
    uint64_t batch_id,
    const sf_mt_verify_item_t *items,
    size_t item_count,
    sf_verify_outcome_t *out_outcomes,
    size_t out_outcomes_cap,
    sf_mt_batch_receipt_t *out_receipt);

/* 12. Cancel an active batch generation and wake/drain pool workers. */
SF_API sf_status_t sf_mt_pool_cancel(sf_mt_pool_t *pool, uint64_t batch_id);

/* 13. Wait for quiescence, reap all pool workers, and mark pool closed. */
SF_API sf_status_t sf_mt_pool_close(sf_mt_pool_t *pool);

/* 14. Open custody signer session (SF_ERR_UNSUPPORTED until provider gate closes). */
SF_API sf_status_t sf_signer_open(
    sf_context_t *ctx,
    sf_bytes_view_t key_ref,
    sf_bytes_view_t purpose,
    sf_signer_t **out_signer);

/* 15. Sign authorized transcript (SF_ERR_UNSUPPORTED until provider gate closes). */
SF_API sf_status_t sf_signer_sign_transcript(
    sf_signer_t *signer,
    sf_bytes_view_t op_id,
    sf_bytes_view_t transcript,
    sf_bytes_mut_t *out_sig,
    sf_bytes_mut_t *out_receipt);

/* 16. Close custody signer session (SF_ERR_UNSUPPORTED until provider gate closes). */
SF_API sf_status_t sf_signer_close(sf_signer_t *signer);

/* 17. Read authorized custody receipt (SF_ERR_UNSUPPORTED until provider gate closes). */
SF_API sf_status_t sf_receipt_read(
    sf_context_t *ctx,
    sf_bytes_view_t receipt_or_op_id,
    sf_bytes_mut_t *out_receipt);

/* Runtime ABI struct sizeof/alignof verification against compiled library. */
SF_API sf_status_t sf_abi_layout_check(const sf_abi_layout_info_t *layout);

#if defined(__cplusplus)
}
#endif

#endif /* SILVERFIRE_H */
