#ifndef WALZER_MBT_H
#define WALZER_MBT_H

/*
 * BachBit Native C11 / C++ Game Engine ABI (v1.0)
 *
 * Links against the MoonBit 1.0 RC1 static archive produced by
 * `pkgtype(kind: "foreign_library")` on `--target native` plus the C11
 * real-time bridge stub.
 *
 * CRITICAL THREADING & PERCEUS RC OWNERSHIP RULES:
 * 1. Host Startup: Call `walzer_abi_handshake(WALZER_ABI_MAJOR, WALZER_ABI_MINOR, &info)`
 *    once before creating handles. The implementation invokes `moonbit_init()`
 *    exactly once (via `pthread_once` / `InitOnceExecuteOnce`).
 * 2. Audio-Thread Affinity: MoonBit native reference counting (`moonbit.h`) is
 *    strictly single-threaded and non-atomic. A `WalzerHandle*` and all internal
 *    MoonBit heap allocations belong exclusively to ONE owning audio thread.
 *    NEVER call `walzer_process_planar`, `walzer_load_wzr3`, or `walzer_destroy`
 *    concurrently from two threads.
 * 3. Lock-Free Control & Live MIDI: Game, UI, and MIDI threads MUST enqueue
 *    events exclusively through `walzer_enqueue_event()` (backed by `WalzerSpscRing`
 *    in `bachbit_spsc.h`). The audio thread drains queued events wait-free inside
 *    `walzer_process_planar()`.
 * 4. Cross-Thread PCM Sample Sharing: `WalzerSamplePool*` is managed in C11 using
 *    `_Atomic uint32_t` reference counts and exposed to MoonBit only as an
 *    unmanaged `#external` handle, preventing cross-thread `moonbit_incref` races.
 * 5. Caller-Owned Output Buffers: Unlike raw-pointer returning ABIs,
 *    `walzer_process_planar()` writes directly into caller-owned planar `out_l`
 *    and `out_r` buffers and returns an explicit `WalzerProcessStatus` code.
 */

#include <stddef.h>
#include <stdint.h>
#include "bachbit_spsc.h"

#ifdef __cplusplus
extern "C" {
#endif

#define WALZER_ABI_MAJOR 1
#define WALZER_ABI_MINOR 0
#define WALZER_MAX_BLOCK_FRAMES 4096u
#define WALZER_WASM_SLAB_BYTES 1048576u
#define WALZER_WZR3_MAGIC 0x575A5233u /* "WZR3" */

#define WALZER_FEATURE_WAV_CODEC   (1u << 0)
#define WALZER_FEATURE_SMF_CODEC   (1u << 1)
#define WALZER_FEATURE_WZR3_BINARY (1u << 2)
#define WALZER_FEATURE_TPDF_DITHER (1u << 3)
#define WALZER_FEATURE_LIVE_MIDI   (1u << 4)
#define WALZER_FEATURE_PLANAR_RT   (1u << 5)

typedef enum WalzerStatus {
  WALZER_OK = 0,
  WALZER_ERR_ABI_MISMATCH = -1,
  WALZER_ERR_MALFORMED_CODEC = -2,
  WALZER_ERR_TRUNCATED_INPUT = -3,
  WALZER_ERR_CHECKSUM_MISMATCH = -4,
  WALZER_ERR_INVALID_ARGUMENT = -5,
  WALZER_ERR_INVALID_HANDLE = -6,
  WALZER_ERR_NON_FINITE_SAMPLE = -7,
  WALZER_ERR_BUFFER_OVERFLOW = -8,
  WALZER_ERR_RING_FULL = -9
} WalzerStatus;

typedef enum WalzerProcessStatus {
  WALZER_PROCESS_CONTINUE = 1,
  WALZER_PROCESS_TAIL = 3,
  WALZER_PROCESS_SLEEP = 4,
  WALZER_PROCESS_ERR_INVALID = -1,
  WALZER_PROCESS_ERR_BOUNDS = -2,
  WALZER_PROCESS_ERR_ABI_MISMATCH = -3
} WalzerProcessStatus;

typedef struct WalzerAbiInfo {
  uint32_t abi_major;
  uint32_t abi_minor;
  uint32_t max_block_frames;
  uint32_t slab_bytes;
  uint32_t wzr_magic;
  uint32_t features;
} WalzerAbiInfo;

typedef struct WalzerHandle WalzerHandle;
typedef struct WalzerSamplePool WalzerSamplePool;

/*
 * Negotiates ABI compatibility and initializes the MoonBit runtime once.
 * Returns WALZER_ERR_ABI_MISMATCH if `expected_major != WALZER_ABI_MAJOR`
 * without mutating any engine state.
 */
int32_t walzer_abi_handshake(
    uint32_t expected_major,
    uint32_t expected_minor,
    WalzerAbiInfo *out_info);

/*
 * C11 atomic-refcounted immutable PCM sample pool (safe to stage on a loader
 * thread and read from the audio thread without touching MoonBit RC headers).
 */
WalzerSamplePool *walzer_sample_pool_create(void);
void walzer_sample_pool_retain(WalzerSamplePool *pool);
void walzer_sample_pool_release(WalzerSamplePool *pool);
int32_t walzer_sample_pool_stage_pcm(
    WalzerSamplePool *pool,
    const uint8_t *id_utf8,
    size_t id_len,
    float sample_rate,
    const float *left,
    const float *right, /* NULL for mono */
    size_t frames);

/*
 * Engine lifecycle (audio-thread owned; `pool` may be NULL if synthesis-only).
 */
WalzerHandle *walzer_create(
    double sample_rate,
    uint32_t max_block_frames,
    WalzerSamplePool *pool);
void walzer_destroy(WalzerHandle *handle);

/*
 * Wait-free single-producer event submission (safe from game/UI/MIDI thread).
 * Copies `event` into the handle's internal C11 `WalzerSpscRing`.
 */
int32_t walzer_enqueue_event(WalzerHandle *handle, const WalzerRtEvent *event);

/*
 * Loads a binary WZR3 score payload (audio-thread or staged off-thread before
 * audio start). On validation or CRC32 failure, leaves active engine state
 * completely unaltered and returns a negative WalzerStatus code.
 */
int32_t walzer_load_wzr3(
    WalzerHandle *handle,
    const uint8_t *wzr3_bytes,
    size_t wzr3_len);

/*
 * Real-time allocation-free planar stereo render callback.
 * Drains the handle's lock-free SPSC ring plus optional caller-supplied
 * sample-sorted `events[0..event_count)`, renders `frames` (1..=4096) into
 * caller-owned `out_l` and `out_r`, and returns a `WalzerProcessStatus`.
 */
int32_t walzer_process_planar(
    WalzerHandle *handle,
    float *out_l,
    float *out_r,
    uint32_t frames,
    const WalzerRtEvent *sorted_events,
    uint32_t event_count);

/*
 * Query helpers (audio-thread only; wait-free).
 */
double walzer_position_seconds(const WalzerHandle *handle);
uint64_t walzer_frame_cursor(const WalzerHandle *handle);
uint32_t walzer_generation(const WalzerHandle *handle);
uint64_t walzer_last_block_checksum_f32(const WalzerHandle *handle);
const uint8_t *walzer_last_error_ptr(const WalzerHandle *handle, size_t *out_len);

/*
 * Offline codec helpers (safe on dedicated worker threads that own their own
 * MoonBit runtime instance or serialized through the host loader).
 */
int32_t walzer_encode_wav_pcm16(
    const float *left,
    const float *right,
    uint32_t frames,
    uint32_t sample_rate,
    uint32_t enable_tpdf_dither,
    uint64_t dither_seed,
    uint8_t *out_buf,
    size_t out_cap,
    size_t *out_written);

int32_t walzer_encode_wav_f32(
    const float *left,
    const float *right,
    uint32_t frames,
    uint32_t sample_rate,
    uint8_t *out_buf,
    size_t out_cap,
    size_t *out_written);

#ifdef __cplusplus
}
#endif

#endif /* WALZER_MBT_H */
