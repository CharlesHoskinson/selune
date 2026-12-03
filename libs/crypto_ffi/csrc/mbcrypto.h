#ifndef MBCRYPTO_H
#define MBCRYPTO_H

#if defined(SELUNE_RELEASE_BUILD) && \
    (defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS))
#error "MBCRYPTO_TEST_HOOKS / SELUNE_VAULT_TEST_HOOKS are forbidden in SELUNE_RELEASE_BUILD"
#endif

/*
 * MoonBit Agentic Platform — Optional Keyed Crypto C ABI v1 (Architecture Sec 16)
 *
 * Security boundary properties:
 * - Opaque 64-bit CSPRNG capability handles: generated from OS CSPRNG (getrandom /
 *   /dev/urandom, fail-closed if entropy unavailable) paired with a monotonically
 *   advancing process-wide generation epoch that never resets across teardown/re-init.
 *   Handle 0 is always invalid; forged, cross-domain, and stale/retired handles are
 *   deterministically rejected.
 * - Domain-isolated guarded arenas: ECDSA custody vault slots live in a dedicated
 *   guarded mmap region (MBCRYPTO_DOMAIN_ECDSA_VAULT), strictly isolated from general
 *   crypto_ffi secret slots (MBCRYPTO_DOMAIN_GENERAL) and HMAC key slots, packed within
 *   a 64 KiB RLIMIT_MEMLOCK budget (16 KiB HMAC + 16 KiB general + 28 KiB vault/scratch).
 * - Secrets remain inside the foreign library guarded arenas; callers only hold handles.
 * - Zero unwinding/panics across the ABI boundary; every entry point returns mbcrypto_status_t.
 * - Deterministic explicit_bzero + volatile readback verification on key/secret/scratch release.
 * - In-flight drain protection: both mbcrypto_key_free and process atexit cleanup wait for
 *   active in-flight operations to drain and reject new calls once shutdown begins.
 */

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef MBCRYPTO_LINKAGE
#define MBCRYPTO_LINKAGE
#endif

#define MBCRYPTO_ABI_VERSION                1U
#define MBCRYPTO_HMAC_SHA256_LEN            32U
/* Packed within a 64 KiB RLIMIT_MEMLOCK budget across all three guarded regions (4K pages):
 *   HMAC keys+ws: 256 * 64B + 8 * 512B keyed workspaces = 20 KiB
 *   General sec:   64 * 256B                            = 16 KiB
 *   ECDSA vault:   64 * 256B + 16 * 768B sign scratch   = 28 KiB
 *   Total mlocked = 64 KiB <= 64 KiB (order-independent under ulimit -l 64 on 4K hosts;
 *   80 KiB on 16K hosts; 192 KiB on 64K hosts). */
#define MBCRYPTO_MAX_SLOTS                      256U
#define MBCRYPTO_HMAC_WORKSPACE_SLOTS           8U
#define MBCRYPTO_HMAC_WORKSPACE_SLOT_BYTES      512U
#define MBCRYPTO_MAX_SCOPES                     256U
#define MBCRYPTO_SECRET_DOMAIN_MAX_SLOTS        64U
#define MBCRYPTO_SECRET_SIGN_SCRATCH_SLOTS      16U
#define MBCRYPTO_SECRET_SIGN_SCRATCH_SLOT_BYTES 768U
#define MBCRYPTO_SECRET_ARENA_MAX_SLOTS         128U
#define MBCRYPTO_SECRET_ARENA_MIN_LEN           1U
#define MBCRYPTO_SECRET_ARENA_MAX_LEN           256U
#define MBCRYPTO_RFC6979_MAX_RETRIES            16U
#define MBCRYPTO_RFC6979_MAX_RETRY_IDX          MBCRYPTO_RFC6979_MAX_RETRIES
#define MBCRYPTO_RFC6979_FIXED_EXTRA_ROUNDS     4U
#define MBCRYPTO_RFC6979_MAX_DRBG_STEPS         128U
#define MBCRYPTO_MAX_KEY_LEN                (16U * 1024U * 1024U)   /* 16 MiB */
#define MBCRYPTO_MAX_MSG_LEN                (256U * 1024U * 1024U)  /* 256 MiB */

/* PROPOSED ABI v1, for keyed operations only (Architecture Sec 16) */
typedef uint64_t mbcrypto_handle_t; /* opaque 64-bit CSPRNG capability token */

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
    MBCRYPTO_DETAIL_SCOPE_CAPACITY       = 18U,
    MBCRYPTO_DETAIL_SECRET_LEN_MISMATCH  = 19U,
    MBCRYPTO_DETAIL_WIPE_VERIFY_FAILED   = 20U,
    MBCRYPTO_DETAIL_ARENA_INIT_FAILED    = 21U,
    MBCRYPTO_DETAIL_FORKED_CHILD         = 22U,
    MBCRYPTO_DETAIL_MLOCK_REQUIRED       = 23U,
    MBCRYPTO_DETAIL_POLICY_REQUIRED      = 24U,
    MBCRYPTO_DETAIL_RETRY_LIMIT          = 25U,
    MBCRYPTO_DETAIL_INVALID_ORDER        = 26U,
    MBCRYPTO_DETAIL_INVALID_SECRET       = 27U,
    MBCRYPTO_DETAIL_DOMAIN_MISMATCH      = 28U,
    MBCRYPTO_DETAIL_ENTROPY_FAILED       = 29U,
    MBCRYPTO_DETAIL_SHUTTING_DOWN        = 30U,
    MBCRYPTO_DETAIL_INVALID_CURVE        = 31U,
    MBCRYPTO_DETAIL_ZERO_SCALAR          = 32U,
    MBCRYPTO_DETAIL_SOURCE_STAMP_MISMATCH = 33U,
    MBCRYPTO_DETAIL_BACKEND_UNAVAILABLE  = 34U,
    MBCRYPTO_DETAIL_LIFECYCLE_HOOK_FAILED = 35U,
    MBCRYPTO_DETAIL_SLOT_QUARANTINED     = 36U,
    MBCRYPTO_DETAIL_PUBKEY_MISMATCH      = 37U
};

/* Isolated secret-arena namespace domains */
enum {
    MBCRYPTO_DOMAIN_GENERAL     = 1U,
    MBCRYPTO_DOMAIN_ECDSA_VAULT = 2U
};

/* Curve identifiers for constant-time guarded C11 ECDSA scalar signing */
enum {
    MBCRYPTO_CURVE_SECP256K1 = 1U,
    MBCRYPTO_CURVE_P256      = 2U
};

/* Secret & key arena hardening policy flags */
enum {
    MBCRYPTO_ARENA_FLAG_PAGE_ALIGNED = (1U << 0),
    MBCRYPTO_ARENA_FLAG_GUARD_PAGES  = (1U << 1),
    MBCRYPTO_ARENA_FLAG_DONTFORK     = (1U << 2),
    MBCRYPTO_ARENA_FLAG_DONTDUMP     = (1U << 3),
    MBCRYPTO_ARENA_FLAG_MLOCK_ACTIVE = (1U << 4)
};

/* Allocation policy flags for mbcrypto_secret_alloc_with_flags() (SOL-03) */
enum {
    MBCRYPTO_ALLOC_BEST_EFFORT    = 0U,
    MBCRYPTO_ALLOC_REQUIRE_MLOCK  = (1U << 0),
    MBCRYPTO_ALLOC_STRICT_GUARDED = (1U << 0) | (1U << 1)
};

/* Core ABI v1 functions (exact signatures from Architecture Sec 16) */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_hmac_sha256_key_new(
    const uint8_t *key, size_t key_len, mbcrypto_handle_t *out);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_hmac_sha256(
    mbcrypto_handle_t h, const uint8_t *msg, size_t len, uint8_t out32[32]);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_key_free(mbcrypto_handle_t h);

/* Scoped foreign byte view guards (SCR-016):
 * Confines every borrowed view to its synchronous foreign call on its owning thread,
 * rejects len > total - offset before pointer arithmetic, and forbids callback reentry. */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_scope_enter(uint64_t *out_scope_id);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_scope_validate(uint64_t scope_id);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_scope_exit(uint64_t scope_id);
MBCRYPTO_LINKAGE uint32_t mbcrypto_active_scopes_count(void);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_hmac_sha256_slice(
    mbcrypto_handle_t h,
    uint64_t scope_id,
    const uint8_t *backing,
    size_t total,
    size_t offset,
    size_t len,
    uint8_t out32[32]);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_ct_equal_slice(
    uint64_t scope_id,
    const uint8_t *backing,
    size_t total,
    size_t offset,
    size_t len,
    const uint8_t *other,
    size_t other_len,
    int *out_eq);

/* Utility and diagnostics (never expose secret material) */
MBCRYPTO_LINKAGE uint32_t mbcrypto_abi_version(void);
MBCRYPTO_LINKAGE int mbcrypto_ct_equal32(const uint8_t a[32], const uint8_t b[32]);
MBCRYPTO_LINKAGE uint32_t mbcrypto_active_slots_count(void);
MBCRYPTO_LINKAGE uint32_t mbcrypto_key_arena_policy_flags(void);
/* Validate host page-size profile (4K/16K/64K) and RLIMIT_MEMLOCK envelope
 * before admitting guarded secret arenas (V032-H-019). */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_validate_arena_geometry(
    size_t page_size,
    uint64_t rlim_memlock_cur,
    size_t *out_required_lock_bytes);

/* One-shot FIPS 180-4 SHA-256 with runtime-detected hardware acceleration
 * (ARMv8 Crypto sha2 / x86_64 SHA-NI, falling back seamlessly to portable C11). */
MBCRYPTO_LINKAGE void mbcrypto_sha256_bytes(
    const uint8_t *msg, size_t len, uint8_t out32[32]);
MBCRYPTO_LINKAGE int mbcrypto_sha256_hw_enabled(void);

/* Scoped native secret arena (generation-tagged, explicit_bzero + guarded mmap + mlock):
 * Holds bounded ephemeral secret scalars / nonces (1..256 bytes) off the MoonBit GC heap
 * with deterministic compiler-barriered zeroization and volatile all-zero readback. */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_alloc(
    size_t len, mbcrypto_handle_t *out, int *out_mlocked);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_alloc_with_flags(
    size_t len, uint32_t alloc_flags, mbcrypto_handle_t *out, int *out_mlocked);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_load(
    mbcrypto_handle_t h, const uint8_t *src, size_t len);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_read(
    mbcrypto_handle_t h, uint8_t *dst, size_t len);
/* Read a 32-byte big-endian secret directly into 4 little-endian U256 limbs
 * (out4[0]=l0 bits 0..63, out4[1]=l1 bits 64..127, out4[2]=l2 bits 128..191,
 * out4[3]=l3 bits 192..255) without allocating any intermediate byte buffer. */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_read_u64_le4(
    mbcrypto_handle_t h, uint64_t out4[4]);
/* Deterministically wipe a caller uint64_t limb buffer via explicit_bzero +
 * volatile uint64_t sweep and readback barrier so the compiler cannot elide it. */
MBCRYPTO_LINKAGE void mbcrypto_wipe_u64_array(uint64_t *buf, uint32_t len);
/* Deterministically wipe a caller uint8_t byte buffer via explicit_bzero +
 * volatile uint8_t sweep and readback barrier so the compiler cannot elide it. */
MBCRYPTO_LINKAGE void mbcrypto_wipe_byte_array(uint8_t *buf, uint32_t len);
/* Constant-time, zero-division RFC 6979 Sec 3.2 HMAC-SHA-256 DRBG nonce
 * derivation for 256-bit curve orders (secp256k1, P-256). Reads the 32-byte
 * private key directly from secret_handle, derives the retry_idx-th valid
 * 1 <= k < order directly into a new guarded secret arena slot (alloc_flags),
 * and wipes all stack scratch (x, h1, K, V, t, HMAC pads/ctx) before return. */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k(
    mbcrypto_handle_t secret_handle,
    const uint8_t digest32[32],
    const uint8_t order_be32[32],
    uint32_t retry_idx,
    uint32_t alloc_flags,
    mbcrypto_handle_t *out_k_handle);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_query(
    mbcrypto_handle_t h, uint32_t *out_len, int *out_mlocked);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_wipe_free(mbcrypto_handle_t h);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_wipe_all(void);
MBCRYPTO_LINKAGE uint32_t mbcrypto_secret_arena_active_count(void);
MBCRYPTO_LINKAGE uint32_t mbcrypto_secret_arena_domain_active_count(uint32_t domain);
MBCRYPTO_LINKAGE uint64_t mbcrypto_secret_arena_wipe_count(void);
MBCRYPTO_LINKAGE uint64_t mbcrypto_secret_arena_read_count(void);
MBCRYPTO_LINKAGE int mbcrypto_secret_arena_slot_is_wiped(mbcrypto_handle_t h);
MBCRYPTO_LINKAGE uint32_t mbcrypto_secret_arena_policy_flags(void);
MBCRYPTO_LINKAGE uint64_t mbcrypto_global_gen_epoch(void);

/* Domain-isolated secret arena APIs:
 * Enforce strict namespace separation between MBCRYPTO_DOMAIN_GENERAL and
 * MBCRYPTO_DOMAIN_ECDSA_VAULT (backed by distinct guarded mmap regions). */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_alloc_domain(
    uint32_t domain, size_t len, uint32_t alloc_flags,
    mbcrypto_handle_t *out, int *out_mlocked);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_load_domain(
    uint32_t domain, mbcrypto_handle_t h, const uint8_t *src, size_t len);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_read_domain(
    uint32_t domain, mbcrypto_handle_t h, uint8_t *dst, size_t len);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_read_u64_le4_domain(
    uint32_t domain, mbcrypto_handle_t h, uint64_t out4[4]);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_query_domain(
    uint32_t domain, mbcrypto_handle_t h, uint32_t *out_len, int *out_mlocked);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_wipe_free_domain(
    uint32_t domain, mbcrypto_handle_t h);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_secret_wipe_all_domain(uint32_t domain);
MBCRYPTO_LINKAGE int mbcrypto_secret_arena_slot_is_wiped_domain(
    uint32_t domain, mbcrypto_handle_t h);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_rfc6979_sha256_derive_k_domain(
    uint32_t domain,
    mbcrypto_handle_t secret_handle,
    const uint8_t digest32[32],
    const uint8_t order_be32[32],
    uint32_t retry_idx,
    uint32_t alloc_flags,
    mbcrypto_handle_t *out_k_handle);
/* Internal constant-time RFC 6979 candidate selection kernel (SF-01).
 * Non-inlined, externally visible for objdump -d branchless CT auditing;
 * never exposes secret arena handles or key material. */
#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE void mbcrypto_rfc6979_select_candidate_ct(
    uint8_t k_out[32],
    const uint8_t cand_v[32],
    const uint64_t order[4],
    uint32_t retry_idx,
    uint32_t *accepted,
    uint64_t *found_mask);

/* Constant-time 62-bit Bernstein-Yang SafeGCD modular inversion kernels.
 * Non-inlined, externally visible for multi-compiler -O2 -S & LLVM-IR CT auditing
 * (zero conditional branches, zero division instructions, compiler-barriered masks).
 * Computes out = x^(-1) mod n for curve_id in {MBCRYPTO_CURVE_SECP256K1, MBCRYPTO_CURVE_P256}
 * (returning 0 for x == 0). Safe when out aliases x. */
#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE int64_t mbcrypto_safegcd62_divsteps_ct(
    int64_t delta,
    uint64_t f0,
    uint64_t g0,
    uint64_t out_uvqr[4]);

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE void mbcrypto_ct_modinv_u256(
    uint64_t out[4],
    const uint64_t x[4],
    uint32_t curve_id);

/* Constant-time C11 guarded arena ECDSA signing scalar primitives:
 * Compute s = k^(-1) * (z + r * d) mod n using constant-time 256-bit Montgomery
 * arithmetic and 62-bit Bernstein-Yang SafeGCD inversion (mbcrypto_ct_modinv_u256)
 * strictly inside an mlocked, guard-paged, MADV_DONTFORK|MADV_DONTDUMP workspace.
 * Wipes every intermediate scalar & stack scratch via explicit_bzero + volatile
 * readback verification before returning ONLY the public 32-byte big-endian scalar s. */
MBCRYPTO_LINKAGE mbcrypto_status_t sf_ecdsa_vault_sign_scalar_ct(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s);

/* Curve-specialized ECDSA custody vault scalar signers (MBCRYPTO_DOMAIN_ECDSA_VAULT). */
MBCRYPTO_LINKAGE mbcrypto_status_t sf_ecdsa_sign_s_ct_secp256k1(
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s);

MBCRYPTO_LINKAGE mbcrypto_status_t sf_ecdsa_sign_s_ct_p256(
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s);

/* One-shot constant-time RFC 6979 nonce derivation + scalar signing inside the
 * mlocked arena; deterministically wipes and frees the ephemeral nonce k before return. */
MBCRYPTO_LINKAGE mbcrypto_status_t sf_ecdsa_vault_sign_s_rfc6979_ct(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s);

/* Full single-call guarded vault CT ECDSA signing attempt:
 * SF-01 retry_idx+5 RFC 6979 DRBG + [k]G + r + s + optional low-S normalization
 * executed strictly inside the mlocked guarded vault arena (neither d nor k
 * ever leaves native guarded memory). */
MBCRYPTO_LINKAGE mbcrypto_status_t sf_ecdsa_vault_sign_attempt_rfc6979_ct(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_r_be32[32],
    uint8_t out_s_be32[32],
    int *out_was_high_s);

/* Full single-call guarded vault CT BIP-340 Schnorr signing (R1-01):
 * Computes P = [d]G, verifies P.x == expected_pub_xonly32 in constant time,
 * normalizes d' parity, derives t = bytes(d') XOR H_aux(aux32),
 * k0 = int(H_nonce(t || P.x || msg)) mod n, computes R = [k0]G, normalizes k
 * parity, computes e = int(H_chal(R.x || P.x || msg)) mod n, and computes
 * s = (k + e * d') mod n strictly inside the mlocked sf_sign_workspace_t
 * (zero secret stack arrays, zero heap egress). Wipes and volatile-verifies
 * the workspace on every exit path, quarantining the scratch slot on failure. */
MBCRYPTO_LINKAGE mbcrypto_status_t sf_schnorr_vault_sign_bip340_ct(
    uint32_t domain,
    mbcrypto_handle_t d_handle,
    const uint8_t *msg,
    size_t msg_len,
    const uint8_t aux32[32],
    const uint8_t expected_pub_xonly32[32],
    uint8_t out_sig64[64]);

/* Typed MBCRYPTO_DOMAIN_ECDSA_VAULT BIP-340 Schnorr signing entry point (R1-01). */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_schnorr_vault_sign_bip340_ct(
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *msg,
    size_t msg_len,
    const uint8_t aux32[32],
    const uint8_t expected_pub_xonly32[32],
    uint8_t out_sig64[64]);

/* In-vault CT derivation of compressed SEC1 public key Q = [d]G (33 bytes) and
 * public-key-only domain-separated fingerprint
 * SHA-256("selune:pubkey-fp:v1\0" || be32(curve_id) || pub_compressed33)
 * strictly inside the mlocked sf_sign_workspace_t (A1-02: zero hash of private
 * scalar d, zero secret egress). */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_derive_pub_and_fp_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint8_t out_pub_sec1_33[33],
    uint8_t out_fp32[32]);

/* Workspace-backed, stack-array-free CT Montgomery multiplication and SHA-256
 * compression kernels exposed non-inlined for multi-compiler -O2 -S & LLVM-IR
 * stack-hygiene and branchless/div-free verification (R1-02 / A1-12). */
#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE void mbcrypto_ct_mont_mul_mod_u256_ws(
    uint64_t out[4],
    const uint64_t a[4],
    const uint64_t b[4],
    const uint64_t mod[4],
    uint64_t n0_prime,
    uint64_t t[5],
    uint64_t diff[4]);

#if defined(__GNUC__) && !defined(__clang__)
__attribute__((noinline, noipa))
#elif defined(__clang__)
__attribute__((noinline))
#endif
MBCRYPTO_LINKAGE void mbcrypto_sha256_compress_sw_ws(
    uint32_t state[8],
    const uint8_t block[64],
    uint32_t w[64]);

/* Flat-return C shims for MoonBit native FFI (which prefers scalar returns) */
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_key_new(const uint8_t *key, int32_t key_len, uint64_t *out_status);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_hmac_sha256(mbcrypto_handle_t h, const uint8_t *msg, int32_t msg_len, uint8_t *out32);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_key_free(mbcrypto_handle_t h);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_scope_enter(uint64_t *out_status);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_scope_validate(uint64_t scope_id);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_scope_exit(uint64_t scope_id);
MBCRYPTO_LINKAGE uint32_t mbcrypto_mbt_active_scopes_count(void);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_hmac_sha256_slice(
    mbcrypto_handle_t h,
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    uint8_t *out32);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_ct_equal_slice(
    uint64_t scope_id,
    const uint8_t *backing,
    int32_t total,
    int32_t offset,
    int32_t len,
    const uint8_t *other,
    int32_t other_len,
    int32_t *out_eq);
/* ECDSA custody vault flat shims (bound strictly to MBCRYPTO_DOMAIN_ECDSA_VAULT). */
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_alloc_with_flags(
    int32_t len, uint32_t alloc_flags, int32_t *out_mlocked, uint64_t *out_status);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_load(
    mbcrypto_handle_t h, const uint8_t *src, int32_t len);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_read_u64_le4(
    mbcrypto_handle_t h, uint64_t *out4, int32_t out4_len);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_rfc6979_sha256_derive_k(
    mbcrypto_handle_t secret_handle,
    const uint8_t *digest32,
    int32_t digest_len,
    const uint8_t *order_be32,
    int32_t order_len,
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_status);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_wipe_free(mbcrypto_handle_t h);
/* General crypto_ffi flat shims (bound strictly to MBCRYPTO_DOMAIN_GENERAL). */
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_alloc(
    int32_t len, int32_t *out_mlocked, uint64_t *out_status);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_read(
    mbcrypto_handle_t h, uint8_t *dst, int32_t len);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_wipe_all(void);
MBCRYPTO_LINKAGE int32_t mbcrypto_mbt_secret_slot_is_wiped(mbcrypto_handle_t h);
MBCRYPTO_LINKAGE void mbcrypto_mbt_wipe_u64_array(uint64_t *buf, int32_t len);
MBCRYPTO_LINKAGE void mbcrypto_mbt_wipe_byte_array(uint8_t *buf, int32_t len);
MBCRYPTO_LINKAGE uint32_t mbcrypto_mbt_key_arena_policy_flags(void);
/* Explicit domain-parameterized flat shims */
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_alloc_domain(
    uint32_t domain, int32_t len, uint32_t alloc_flags,
    int32_t *out_mlocked, uint64_t *out_status);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_load_domain(
    uint32_t domain, mbcrypto_handle_t h, const uint8_t *src, int32_t len);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_read_domain(
    uint32_t domain, mbcrypto_handle_t h, uint8_t *dst, int32_t len);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_read_u64_le4_domain(
    uint32_t domain, mbcrypto_handle_t h, uint64_t *out4, int32_t out4_len);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_rfc6979_sha256_derive_k_domain(
    uint32_t domain,
    mbcrypto_handle_t secret_handle,
    const uint8_t *digest32,
    int32_t digest_len,
    const uint8_t *order_be32,
    int32_t order_len,
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_status);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_wipe_free_domain(
    uint32_t domain, mbcrypto_handle_t h);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_secret_wipe_all_domain(uint32_t domain);
MBCRYPTO_LINKAGE int32_t mbcrypto_mbt_secret_slot_is_wiped_domain(
    uint32_t domain, mbcrypto_handle_t h);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_ecdsa_sign_scalar_ct_domain(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    mbcrypto_handle_t k_handle,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_ecdsa_sign_s_rfc6979_ct_domain(
    uint32_t domain,
    uint32_t curve_id,
    mbcrypto_handle_t d_handle,
    const uint8_t *r_be32,
    int32_t r_len,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    int32_t normalize_low_s,
    uint8_t *out_s_be32,
    int32_t out_s_len,
    int32_t *out_was_high_s);

/* Curve- & generation-tagged opaque VaultHandle API (A7 / D6).
 * Strictly bound to MBCRYPTO_DOMAIN_ECDSA_VAULT with mandatory curve_id and
 * monotonic gen_epoch verification on every operation. */
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_alloc_from_bytes(
    uint32_t curve_id,
    const uint8_t *secret32,
    size_t len,
    uint32_t alloc_flags,
    uint64_t *out_token,
    uint64_t *out_generation);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_sign_s_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_sign_attempt_rfc6979_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t digest32[32],
    uint32_t retry_idx,
    int normalize_low_s,
    uint8_t out_r_be32[32],
    uint8_t out_s_be32[32],
    int *out_was_high_s);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_sign_scalar_ct(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    uint64_t k_token,
    uint64_t k_expected_generation,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_derive_rfc6979_k(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    const uint8_t digest32[32],
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_k_token,
    uint64_t *out_k_generation);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_read_u64_le4(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint64_t out4[4]);

MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_vault_handle_wipe_and_free(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation);

MBCRYPTO_LINKAGE int mbcrypto_vault_handle_is_live(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation);

/* Flat MoonBit shims for curve- & generation-tagged VaultHandle API. */
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_alloc_from_bytes(
    uint32_t curve_id,
    const uint8_t *secret32,
    int32_t secret_len,
    uint32_t alloc_flags,
    uint64_t *out_token,
    uint64_t *out_generation);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_sign_s_rfc6979_ct(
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
    int32_t *out_was_high_s);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_sign_attempt_rfc6979_ct(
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
    int32_t *out_was_high_s);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_sign_schnorr_bip340_ct(
    uint64_t token,
    uint64_t expected_generation,
    const uint8_t *msg,
    int32_t msg_len,
    const uint8_t *aux32,
    int32_t aux_len,
    const uint8_t *expected_pub_xonly32,
    int32_t pub_len,
    uint8_t *out_sig64,
    int32_t out_sig_len);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_schnorr_sign_bip340_ct_domain(
    uint32_t domain,
    mbcrypto_handle_t d_handle,
    const uint8_t *msg,
    int32_t msg_len,
    const uint8_t *aux32,
    int32_t aux_len,
    const uint8_t *expected_pub_xonly32,
    int32_t pub_len,
    uint8_t *out_sig64,
    int32_t out_sig_len);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_derive_pub_and_fp_ct(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint8_t *out_pub_sec1_33,
    int32_t out_pub_len,
    uint8_t *out_fp32,
    int32_t out_fp_len);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_sign_scalar_ct(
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
    int32_t *out_was_high_s);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_derive_rfc6979_k(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    const uint8_t *digest32,
    int32_t digest_len,
    uint32_t retry_idx,
    uint32_t alloc_flags,
    uint64_t *out_k_token,
    uint64_t *out_k_generation);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_read_u64_le4(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation,
    uint64_t *out4,
    int32_t out4_len);

MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_vault_handle_wipe_and_free(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation);

MBCRYPTO_LINKAGE int32_t mbcrypto_mbt_vault_handle_is_live(
    uint32_t curve_id,
    uint64_t token,
    uint64_t expected_generation);

/* Compile-time / runtime build stamp bindings (B6.6: stale .o detection). */
MBCRYPTO_LINKAGE const char *mbcrypto_c_source_sha256(void);
MBCRYPTO_LINKAGE const char *sf_mbcrypto_build_fingerprint(void);
MBCRYPTO_LINKAGE mbcrypto_status_t mbcrypto_verify_source_file_sha256(
    const char *source_path,
    char out_live_hex65[65]);
MBCRYPTO_LINKAGE int32_t mbcrypto_mbt_c_source_sha256(
    uint8_t *out_buf, int32_t out_cap);
MBCRYPTO_LINKAGE int32_t mbcrypto_mbt_build_fingerprint(
    uint8_t *out_buf, int32_t out_cap);
MBCRYPTO_LINKAGE uint64_t mbcrypto_mbt_verify_source_file_sha256(
    const uint8_t *path_utf8,
    int32_t path_len,
    uint8_t *out_live_hex64,
    int32_t out_cap);

#if defined(MBCRYPTO_TEST_HOOKS) || defined(SELUNE_VAULT_TEST_HOOKS)
#ifndef MBCRYPTO_TEST_HOOKS
#define MBCRYPTO_TEST_HOOKS 1
#endif
enum {
    MBCRYPTO_WIPE_FAULT_SCRATCH = (1U << 0),
    MBCRYPTO_WIPE_FAULT_HMAC_KEY = (1U << 1),
    MBCRYPTO_WIPE_FAULT_GENERAL_SECRET = (1U << 2),
    MBCRYPTO_WIPE_FAULT_VAULT_SECRET = (1U << 3),
    MBCRYPTO_WIPE_FAULT_HMAC_WORKSPACE = (1U << 4)
};
typedef void (*mbcrypto_hook_fn)(void *ctx);
void mbcrypto_test_set_in_flight_hook(mbcrypto_hook_fn fn, void *ctx);
int mbcrypto_test_slot_is_zeroed(mbcrypto_handle_t h);
int mbcrypto_test_slot_is_exhausted(mbcrypto_handle_t h);
mbcrypto_handle_t mbcrypto_test_set_slot_generation(mbcrypto_handle_t h, uint32_t gen);
mbcrypto_status_t mbcrypto_test_trigger_panic_containment(void);
void mbcrypto_test_fire_active_panic_trap(void);
int mbcrypto_secret_verify_wiped_for_test(mbcrypto_handle_t h);
mbcrypto_handle_t mbcrypto_test_set_secret_slot_generation(mbcrypto_handle_t h, uint32_t gen);
int mbcrypto_test_secret_slot_is_exhausted(mbcrypto_handle_t h);
const volatile uint8_t *mbcrypto_test_secret_slot_addr(mbcrypto_handle_t h);
const volatile uint8_t *mbcrypto_test_secret_guard_before_addr(void);
const volatile uint8_t *mbcrypto_test_secret_guard_after_addr(void);
void mbcrypto_test_secret_arena_teardown(void);
void mbcrypto_test_set_force_mlock_fail(int force_fail);
void mbcrypto_test_set_force_entropy_fail(int force_fail);
void mbcrypto_test_set_force_scratch_wipe_verify_fail(int force_fail);
void mbcrypto_test_set_force_wipe_verify_fail_mask(uint32_t fault_mask);
void mbcrypto_test_set_skip_wipe_mask(uint32_t skip_mask);
int mbcrypto_test_region_state(uint32_t region_kind);
int mbcrypto_test_region_mlocked(uint32_t region_kind);
uint32_t mbcrypto_test_region_last_detail(uint32_t region_kind);
uint64_t mbcrypto_test_vault_scratch_acquire_count(void);
uint64_t mbcrypto_test_hmac_ws_acquire_count(void);
int mbcrypto_test_compute_arena_geometry(
    size_t page_size,
    size_t raw_bytes,
    size_t *out_data_bytes,
    size_t *out_total_bytes);
void mbcrypto_test_set_force_atfork_fail(int force_fail);
void mbcrypto_test_set_force_atexit_fail(int force_fail);
void mbcrypto_test_reset_lifecycle_for_test(void);
void mbcrypto_test_set_override_page_size(size_t page_size);
void mbcrypto_test_set_override_rlim_memlock(int active, uint64_t limit_bytes);
void mbcrypto_test_set_force_sha256_sw(int force_sw);
void mbcrypto_test_set_force_sfj_unavailable(int force_unavail);
void mbcrypto_test_run_atexit_cleanup(void);
void mbcrypto_test_reset_shutdown_for_test(void);
uint32_t mbcrypto_test_key_in_flight_count(void);
uint32_t mbcrypto_test_secret_in_flight_count(void);
int mbcrypto_test_vault_scratch_all_wiped(void);
uint32_t mbcrypto_test_vault_scratch_quarantined_count(void);
uint8_t mbcrypto_test_vault_scratch_state(uint32_t scratch_idx);
int mbcrypto_test_hmac_ws_all_wiped(void);
uint32_t mbcrypto_test_hmac_ws_quarantined_count(void);
uint32_t mbcrypto_test_key_quarantined_count(void);
uint32_t mbcrypto_test_secret_domain_quarantined_count(uint32_t domain);
mbcrypto_status_t mbcrypto_test_sign_scalar_with_verify_r_flag(
    uint32_t curve_id,
    uint64_t d_token,
    uint64_t d_expected_generation,
    uint64_t k_token,
    uint64_t k_expected_generation,
    const uint8_t r_be32[32],
    const uint8_t digest32[32],
    int verify_r_from_k,
    int normalize_low_s,
    uint8_t out_s_be32[32],
    int *out_was_high_s);
const volatile uint8_t *mbcrypto_test_vault_slot_addr(mbcrypto_handle_t h);
const volatile uint8_t *mbcrypto_test_vault_guard_before_addr(void);
const volatile uint8_t *mbcrypto_test_vault_guard_after_addr(void);
const volatile uint8_t *mbcrypto_test_key_slot_addr(mbcrypto_handle_t h);
const volatile uint8_t *mbcrypto_test_key_guard_before_addr(void);
const volatile uint8_t *mbcrypto_test_key_guard_after_addr(void);
void mbcrypto_test_key_arena_teardown(void);
#endif

#ifdef __cplusplus
}
#endif

#endif /* MBCRYPTO_H */
