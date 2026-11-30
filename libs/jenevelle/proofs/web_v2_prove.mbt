///|
/// Formally verified pure-Int arithmetic kernels for Jenevelle v2
/// (`libs/jenevelle/proofs/web_v2_prove.mbt`).
/// Discharged via `moon prove` (Z3) under both the default mathematical-Int
/// prelude and the 32-bit machine-Int prelude (`prelude_proof_machine_int`).
///
/// Each kernel proves a scoped pure-Int decision/transition sub-invariant;
/// wider behavioral, network, cache, and IndexedDB guarantees are tracked
/// separately in `libs/jenevelle/obligations_v2.mars`.

///|
/// `SWB2-004` arithmetic sub-invariant: Wasm-GC DOM handle slot generation
/// advancement with fail-closed retirement at `limit`.
/// For `0 <= generation <= limit <= 2147483647` and `1 <= limit`, returns
/// `(generation + 1, false)` below `limit` and `(generation, true)` at `limit`
/// so a retired slot never wraps.
pub fn advance_dom_slot_generation(
  generation : Int,
  limit : Int,
) -> (Int, Bool) where {
  proof_require: 0 <= generation &&
  generation <= limit &&
  1 <= limit &&
  limit <= 2147483647,
  proof_ensure: res => {
    match res {
      (next_gen, retired) =>
        0 <= next_gen &&
        next_gen <= limit &&
        (if generation < limit {
          next_gen == generation + 1 && !retired
        } else {
          next_gen == generation && retired
        })
    }
  },
} {
  if generation < limit {
    (generation + 1, false)
  } else {
    (generation, true)
  }
}

///|
/// `SWB2-009` / `SWB2-013` / `SWB2-014` arithmetic sub-invariant: overflow-safe
/// capped exponential retry/reconnect backoff doubling.
/// For `0 <= delay <= cap <= 2147483647`, compares `delay <= cap - delay`
/// before doubling so 32-bit machine integers never overflow `2147483647`.
pub fn grow_retry_delay(delay : Int, cap : Int) -> Int where {
  proof_require: 0 <= delay && delay <= cap && cap <= 2147483647,
  proof_ensure: res => {
    0 <= res &&
    res <= cap &&
    (if delay <= cap - delay {
      res == delay + delay
    } else {
      res == cap
    })
  },
} {
  if delay <= cap - delay {
    delay + delay
  } else {
    cap
  }
}

///|
/// `SWB2-012` / `SWB2-023` arithmetic sub-invariant: overflow-safe byte-budget
/// admission for WebSocket/SSE queues and `QueryCache` charged-byte accounting.
/// For `0 <= used <= capacity <= 2147483647` and `0 <= incoming <= 2147483647`,
/// admits iff `incoming <= capacity - used`, returning `(true, used + incoming)`
/// on admission and `(false, used)` on rejection.
pub fn admit_charged_bytes(
  used : Int,
  capacity : Int,
  incoming : Int,
) -> (Bool, Int) where {
  proof_require: 0 <= used &&
  used <= capacity &&
  capacity <= 2147483647 &&
  0 <= incoming &&
  incoming <= 2147483647,
  proof_ensure: res => {
    match res {
      (admitted, next_used) =>
        0 <= next_used &&
        next_used <= capacity &&
        (if incoming <= capacity - used {
          admitted && next_used == used + incoming
        } else {
          !admitted && next_used == used
        })
    }
  },
} {
  if incoming <= capacity - used {
    (true, used + incoming)
  } else {
    (false, used)
  }
}

///|
/// `SWB2-018` arithmetic sub-invariant: monotonic elapsed duration and
/// `staleTime` / `gcTime` threshold comparison for `QueryCache`.
/// For `0 <= recorded <= now <= 2147483647` and `0 <= threshold <= 2147483647`,
/// returns `(elapsed, reached)` with `elapsed == now - recorded` in `[0, now]`
/// and `reached` true iff `elapsed >= threshold`.
pub fn elapsed_for_cache(
  recorded : Int,
  now : Int,
  threshold : Int,
) -> (Int, Bool) where {
  proof_require: 0 <= recorded &&
  recorded <= now &&
  now <= 2147483647 &&
  0 <= threshold &&
  threshold <= 2147483647,
  proof_ensure: res => {
    match res {
      (elapsed, reached) =>
        0 <= elapsed &&
        elapsed <= now &&
        elapsed == now - recorded &&
        (if elapsed >= threshold {
          reached
        } else {
          !reached
        })
    }
  },
} {
  let elapsed = now - recorded
  if elapsed >= threshold {
    (elapsed, true)
  } else {
    (elapsed, false)
  }
}

///|
/// `SWB2-028` arithmetic sub-invariant: durable storage revision advancement
/// with fail-closed exhaustion at `limit`.
/// For `0 <= revision <= limit <= 2147483647` and `1 <= limit`, returns
/// `(revision + 1, false)` below `limit` and `(revision, true)` at `limit`.
pub fn advance_storage_revision(
  revision : Int,
  limit : Int,
) -> (Int, Bool) where {
  proof_require: 0 <= revision &&
  revision <= limit &&
  1 <= limit &&
  limit <= 2147483647,
  proof_ensure: res => {
    match res {
      (next_rev, exhausted) =>
        0 <= next_rev &&
        next_rev <= limit &&
        (if revision < limit {
          next_rev == revision + 1 && !exhausted
        } else {
          next_rev == revision && exhausted
        })
    }
  },
} {
  if revision < limit {
    (revision + 1, false)
  } else {
    (revision, true)
  }
}
