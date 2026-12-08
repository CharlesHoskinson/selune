#ifndef WALZER_SPSC_H
#define WALZER_SPSC_H

/*
 * Lock-free, wait-free Single-Producer / Single-Consumer (SPSC) ring buffer
 * for BachBit real-time audio control and MIDI event transport.
 *
 * Threading & MoonBit Non-Atomic RC Safety Contract:
 *   MoonBit's native C backend (`moonbit.h`) uses non-atomic 27-bit Perceus
 *   reference counting (`struct moonbit_object { int32_t rc; uint32_t meta; }`).
 *   Therefore, game/UI/MIDI producer threads MUST NEVER touch MoonBit-managed
 *   heap objects or invoke `moonbit_incref`/`moonbit_decref`.
 *
 *   Instead, producer threads push plain-old-data `WalzerRtEvent` records into
 *   this C11 atomic SPSC ring buffer (wait-free, zero allocations, zero locks),
 *   and the owning real-time audio thread drains the ring before calling
 *   `walzer_process_planar()`.
 */

#include <stdatomic.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#ifndef WALZER_CACHELINE_BYTES
#define WALZER_CACHELINE_BYTES 64
#endif

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
#define WALZER_ALIGN_CACHELINE _Alignas(WALZER_CACHELINE_BYTES)
#elif defined(__GNUC__) || defined(__clang__)
#define WALZER_ALIGN_CACHELINE __attribute__((aligned(WALZER_CACHELINE_BYTES)))
#elif defined(_MSC_VER)
#define WALZER_ALIGN_CACHELINE __declspec(align(WALZER_CACHELINE_BYTES))
#else
#define WALZER_ALIGN_CACHELINE
#endif

typedef enum WalzerRtEventKind {
  WALZER_EV_NOP = 0,
  WALZER_EV_NOTE_ON = 1,
  WALZER_EV_NOTE_OFF = 2,
  WALZER_EV_NOTE_CHOKE = 3,
  WALZER_EV_CONTROL_CHANGE = 4,
  WALZER_EV_PITCH_BEND = 5,
  WALZER_EV_INTENSITY = 6,
  WALZER_EV_TRACK_TRIM = 7,
  WALZER_EV_SEEK = 8,
  WALZER_EV_CUT = 9,
  WALZER_EV_SWAP_SCORE = 10,
  WALZER_EV_MIDI1_RAW = 11
} WalzerRtEventKind;

/*
 * Fixed 32-byte POD event record matching both C11 native ring slots and the
 * WebAssembly linear-memory ABI event slab layout.
 */
typedef struct WalzerRtEvent {
  uint32_t sample_offset; /* Bounded [0, frames - 1] inside the target block. */
  uint16_t kind;          /* WalzerRtEventKind */
  uint8_t channel;        /* MIDI channel 0..15 or track index low byte */
  uint8_t key;            /* MIDI note/CC number or track index high byte */
  int32_t note_id;        /* Polyphonic voice/note identifier (-1 if wildcard) */
  float value;            /* Velocity/parameter/trim/intensity scalar */
  uint32_t aux_u32;       /* Packed MIDI bytes or track index */
  uint32_t reserved;      /* Must be zero (keeps payload_u64 8-byte aligned) */
  uint64_t payload_u64;   /* Frame coordinate or C-owned opaque blob handle */
} WalzerRtEvent;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(WalzerRtEvent) == 32, "WalzerRtEvent must be 32 bytes");
#endif

typedef struct WalzerSpscRing {
  uint32_t capacity; /* Must be a power of two >= 2. */
  uint32_t mask;     /* capacity - 1 */
  WalzerRtEvent *slots;

  /* Producer-owned write index on its own cache line to prevent false sharing. */
  WALZER_ALIGN_CACHELINE _Atomic uint32_t tail;

  /* Consumer-owned read index on its own cache line. */
  WALZER_ALIGN_CACHELINE _Atomic uint32_t head;
} WalzerSpscRing;

static inline bool walzer_spsc_is_pow2(uint32_t v) {
  return v >= 2u && (v & (v - 1u)) == 0u;
}

static inline bool walzer_spsc_init(
    WalzerSpscRing *ring,
    WalzerRtEvent *backing_slots,
    uint32_t capacity_pow2) {
  if (!ring || !backing_slots || !walzer_spsc_is_pow2(capacity_pow2)) {
    return false;
  }
  ring->capacity = capacity_pow2;
  ring->mask = capacity_pow2 - 1u;
  ring->slots = backing_slots;
  atomic_init(&ring->tail, 0u);
  atomic_init(&ring->head, 0u);
  return true;
}

static inline uint32_t walzer_spsc_available(const WalzerSpscRing *ring) {
  uint32_t tail = atomic_load_explicit(&ring->tail, memory_order_acquire);
  uint32_t head = atomic_load_explicit(&ring->head, memory_order_acquire);
  return (uint32_t)(tail - head);
}

static inline uint32_t walzer_spsc_free_space(const WalzerSpscRing *ring) {
  return ring->capacity - walzer_spsc_available(ring);
}

/* Wait-free single-producer push (callable from game, UI, or MIDI thread). */
static inline bool walzer_spsc_push(
    WalzerSpscRing *ring,
    const WalzerRtEvent *event) {
  uint32_t tail = atomic_load_explicit(&ring->tail, memory_order_relaxed);
  uint32_t head = atomic_load_explicit(&ring->head, memory_order_acquire);
  if ((uint32_t)(tail - head) >= ring->capacity) {
    return false;
  }
  ring->slots[tail & ring->mask] = *event;
  atomic_store_explicit(&ring->tail, tail + 1u, memory_order_release);
  return true;
}

/* Wait-free single-consumer pop (callable exclusively from audio thread). */
static inline bool walzer_spsc_pop(
    WalzerSpscRing *ring,
    WalzerRtEvent *out_event) {
  uint32_t head = atomic_load_explicit(&ring->head, memory_order_relaxed);
  uint32_t tail = atomic_load_explicit(&ring->tail, memory_order_acquire);
  if (head == tail) {
    return false;
  }
  *out_event = ring->slots[head & ring->mask];
  atomic_store_explicit(&ring->head, head + 1u, memory_order_release);
  return true;
}

#ifdef __cplusplus
}
#endif

#endif /* WALZER_SPSC_H */
