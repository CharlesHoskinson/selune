///|
/// Dreamscape Formal Arithmetic & Guard Kernels (`libs/ramdisk/proofs`).
/// Defines 13 MARS kernel guard contracts corresponding to `libs/ramdisk/obligations.mars`:
///   `admit_memory_growth`, `admit_resize_usage`, `scratch_cutover`,
///   `automatic_eviction_eligible`, `admit_packet_item`, `freshness_window`,
///   `advance_compaction_epoch`, `next_generation_if_current`,
///   `admit_taxonomy_rank_step`, `admit_graph_expansion`, `supersede_chain_step`,
///   `latest_receipt_supersedes`, and `admit_preview_budget`.
/// Also defines 4 auxiliary transitivity and path-acyclicity lemmas
/// (`taxonomy_rank_chain_strict`, `taxonomy_rank_path_strict`,
/// `supersede_chain_strict` as proof-only specification lemmas, plus
/// `supersede_chain_path_strict` which is also invoked by `k15_facts_handoff.mbt`).
/// Proof discharge is established only by running `moon prove --deny-warn proofs`
/// under both default `prelude_proof` and `prelude_proof_machine_int` and auditing
/// the emitted `.mlw` artifacts—never by this header comment.

///|
/// KernelMemoryAdmission (SRC-002, SRC-012)
/// Returns `(admitted, next_used)`.
/// Never subtracts `reserve` from `available` until `reserve <= available` succeeds.
pub fn admit_memory_growth(
  available : Int64,
  reserve : Int64,
  quota : Int64,
  used : Int64,
  growth : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_used) =>
      if available < 0L ||
        reserve < 0L ||
        quota < 0L ||
        used < 0L ||
        growth < 0L ||
        used > quota ||
        reserve > available {
        !admitted && next_used == used
      } else {
        admitted ==
        (growth <= available - reserve && growth <= quota - used) &&
        (if admitted {
          next_used == used + growth &&
          next_used >= used &&
          next_used <= quota &&
          available - growth >= reserve
        } else {
          next_used == used && next_used <= quota
        })
      }
  },
} {
  if available < 0L ||
    reserve < 0L ||
    quota < 0L ||
    used < 0L ||
    growth < 0L ||
    used > quota {
    (false, used)
  } else if reserve > available {
    (false, used)
  } else if growth <= available - reserve && growth <= quota - used {
    (true, used + growth)
  } else {
    (false, used)
  }
}

///|
/// KernelResizeBounds (SRC-004)
/// Accepts iff `used < requested` and (`requested <= ceiling` or `approved_override == 1`)
/// for valid inputs (`used >= 0`, `requested > 0`, `ceiling > 0`, `approved_override in {0, 1}`).
/// An override never permits `requested <= used`.
pub fn admit_resize_usage(
  used : Int64,
  requested : Int64,
  ceiling : Int64,
  approved_override : Int,
) -> Bool where {
  proof_ensure: res =>
    if used < 0L || requested <= 0L || ceiling <= 0L {
      !res
    } else if approved_override != 0 && approved_override != 1 {
      !res
    } else if used < requested {
      res == (requested <= ceiling || approved_override == 1)
    } else {
      !res
    },
} {
  if used < 0L ||
    requested <= 0L ||
    ceiling <= 0L ||
    (approved_override != 0 && approved_override != 1) {
    false
  } else {
    used < requested && (requested <= ceiling || approved_override == 1)
  }
}

///|
/// KernelScratchOccupancy (SRC-018)
/// Triggers fallback iff `used >= size - floor(size / 5)` (computed without multiplication),
/// which equals the exact mathematical condition `5 * used >= 4 * size` for all positive
/// `Int64` sizes up to `9223372036854775807L` (proved directly when `5 * size` fits in `Int64`,
/// and via exact quotient/remainder reduction `size = 5q + r`, `used = 4q + du` across the full
/// `Int64` range). Fails safe (`true`) on invalid non-positive `size` or negative `used`.
pub fn scratch_cutover(size : Int64, used : Int64) -> Bool where {
  proof_ensure: res =>
    if size <= 0L || used < 0L {
      res
    } else {
      res == (used >= size - size / 5L) &&
      size - size / 5L == 4L * (size / 5L) + size % 5L &&
      size == 5L * (size / 5L) + size % 5L &&
      size % 5L >= 0L &&
      size % 5L <= 4L &&
      // Exact equivalence with 5 * used >= 4 * size across the full Int64 range:
      // 5 * used - 4 * size = 5 * (used - 4*(size/5)) - 4 * (size%5).
      (if used < 4L * (size / 5L) { !res } else { true }) &&
      (if used >= 4L * (size / 5L) && used - 4L * (size / 5L) <= 4L {
        res == (5L * (used - 4L * (size / 5L)) >= 4L * (size % 5L))
      } else {
        true
      }) &&
      (if used >= 4L * (size / 5L) && used - 4L * (size / 5L) >= 5L {
        res
      } else {
        true
      }) &&
      // Direct unreduced check whenever 5 * used and 4 * size fit in signed 64-bit Int64:
      (if used <= size && size <= 1844674407370955161L {
        res == (5L * used >= 4L * size)
      } else {
        true
      })
    },
} {
  if size <= 0L || used < 0L {
    true
  } else {
    used >= size - size / 5L
  }
}

///|
/// KernelPinnedRetention (SRC-020, SRC-024)
/// Returns `true` iff `tier in [1, 3]`, `is_protected == 0`, and `outside_retention == 1`.
/// Every tier 0 input is unconditionally ineligible.
pub fn automatic_eviction_eligible(
  tier : Int,
  is_protected : Int,
  outside_retention : Int,
) -> Bool where {
  proof_ensure: res =>
    res == (tier > 0 && tier <= 3 && is_protected == 0 && outside_retention == 1) &&
    (if tier == 0 { !res } else { true }) &&
    (if is_protected != 0 { !res } else { true }) &&
    (if outside_retention != 1 { !res } else { true }),
} {
  tier > 0 && tier <= 3 && is_protected == 0 && outside_retention == 1
}

///|
/// KernelTokenAccounting (SRC-025, SRC-026)
/// Returns `(admitted, next_used)` in 32-bit `Int` tokens without overflow.
pub fn admit_packet_item(
  used : Int,
  budget : Int,
  cost : Int,
) -> (Bool, Int) where {
  proof_ensure: res => match res {
    (admitted, next_used) =>
      if used < 0 || budget < 0 || cost < 0 || used > budget {
        !admitted && next_used == used
      } else {
        admitted == (cost <= budget - used) &&
        next_used >= 0 &&
        next_used <= budget &&
        (if admitted {
          next_used == used + cost && next_used >= used
        } else {
          next_used == used
        })
      }
  },
} {
  if used < 0 || budget < 0 || cost < 0 || used > budget {
    (false, used)
  } else if cost <= budget - used {
    (true, used + cost)
  } else {
    (false, used)
  }
}

///|
/// KernelLeaseAge (SRC-032)
/// Returns fresh iff `now - issued < limit` for `0 <= issued <= now` and `limit > 0`.
/// At equality (`now - issued == limit`), the lease has expired.
/// Subtraction `now - issued` is always in `[0, now]`.
pub fn freshness_window(
  issued : Int64,
  now : Int64,
  limit : Int64,
) -> Bool where {
  proof_ensure: res =>
    if issued < 0L || now < issued || limit <= 0L {
      !res
    } else {
      now - issued >= 0L &&
      now - issued <= now &&
      res == (now - issued < limit) &&
      (if now - issued == limit { !res } else { true })
    },
} {
  if issued < 0L || now < issued || limit <= 0L {
    false
  } else {
    now - issued < limit
  }
}

///|
/// KernelCompactionEpoch (SRC-029, SRC-030)
/// Returns `(next_epoch, saturated)`.
/// Strictly increases when `epoch < limit`, saturates at `limit`, and never wraps.
pub fn advance_compaction_epoch(
  epoch : Int64,
  limit : Int64,
) -> (Int64, Bool) where {
  proof_ensure: res => match res {
    (next_epoch, saturated) =>
      if epoch < 0L || limit < 1L || epoch > limit {
        next_epoch == epoch && saturated
      } else if epoch < limit {
        !saturated &&
        next_epoch == epoch + 1L &&
        next_epoch > epoch &&
        next_epoch <= limit
      } else {
        saturated && next_epoch == epoch && next_epoch == limit
      }
  },
} {
  if epoch < 0L || limit < 1L || epoch > limit {
    (epoch, true)
  } else if epoch < limit {
    (epoch + 1L, false)
  } else {
    (epoch, true)
  }
}

///|
/// KernelGenerationCas (SRC-013)
/// Returns `(accepted, next_generation)`.
/// Guards against `Int64` max overflow (`9223372036854775807L`); stale or exhausted
/// proposals return `(false, current)`.
pub fn next_generation_if_current(
  expected : Int64,
  current : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (accepted, next_gen) =>
      if expected < 0L || current < 0L {
        !accepted && next_gen == current
      } else if expected == current && current < 9223372036854775807L {
        accepted && next_gen == current + 1L && next_gen > current
      } else {
        !accepted && next_gen == current
      }
  },
} {
  if expected < 0L || current < 0L {
    (false, current)
  } else if expected == current && current < 9223372036854775807L {
    (true, current + 1L)
  } else {
    (false, current)
  }
}

///|
/// KernelOntologyDagCycleGuard (SRC-039)
/// Admits an ontology rank step iff `bound >= 1`, `src_rank, dst_rank in [0, bound]`,
/// and `src_rank < dst_rank`. Self-loops (`src_rank == dst_rank`) are always rejected.
pub fn admit_taxonomy_rank_step(
  src_rank : Int64,
  dst_rank : Int64,
  bound : Int64,
) -> Bool where {
  proof_ensure: res =>
    if bound < 1L ||
      src_rank < 0L ||
      dst_rank < 0L ||
      src_rank > bound ||
      dst_rank > bound {
      !res
    } else {
      res == (src_rank < dst_rank) && (if src_rank == dst_rank { !res } else { true })
    },
} {
  if bound < 1L ||
    src_rank < 0L ||
    dst_rank < 0L ||
    src_rank > bound ||
    dst_rank > bound {
    false
  } else {
    src_rank < dst_rank
  }
}

///|
/// [Formal specification lemma — proof-only; no production runtime caller]
/// KernelOntologyDagCycleGuard 2-step path transitivity lemma (SRC-039, Fable N7):
/// Proves 2-step strict transitivity of production guard `admit_taxonomy_rank_step`
/// (`r0 -> r1` and `r1 -> r2` admissible implies `r0 < r2`, composed step `r0 -> r2`
/// admissible, `r0 != r2`, and closing edge `r2 -> r0` inadmissible). Combined with
/// induction on path length, no valid rank certificate can encode a directed cycle.
pub fn taxonomy_rank_chain_strict(
  r0 : Int64,
  r1 : Int64,
  r2 : Int64,
  bound : Int64,
) -> Bool where {
  proof_ensure: res =>
    if bound < 1L ||
      r0 < 0L ||
      r0 > bound ||
      r1 < 0L ||
      r1 > bound ||
      r2 < 0L ||
      r2 > bound {
      !res
    } else {
      res == (r0 < r1 && r1 < r2) &&
      (if res { r0 < r2 && r0 != r2 && !(r2 < r0) } else { true })
    },
} {
  if admit_taxonomy_rank_step(r0, r1, bound) &&
    admit_taxonomy_rank_step(r1, r2, bound) {
    let composed = admit_taxonomy_rank_step(r0, r2, bound)
    let closing = admit_taxonomy_rank_step(r2, r0, bound)
    proof_assert composed
    proof_assert !closing
    proof_assert r0 < r2
    true
  } else {
    false
  }
}

///|
/// [Formal specification lemma — proof-only; no production runtime caller]
/// KernelOntologyDagCycleGuard multi-step path acyclicity lemma (SRC-039, Fable N7):
/// Bidirectional specification contract over production guard `admit_taxonomy_rank_step`:
/// for `bound >= 1` and `n = ranks.length() >= 2`, returns `true` iff every adjacent edge
/// `ranks[k - 1] -> ranks[k]` (`1 <= k < n`) satisfies `admit_taxonomy_rank_step(_, _, bound)`
/// (so unconditional refusal cannot satisfy the contract). Whenever accepted, proves by loop
/// invariant that `0 <= ranks[0] < ranks[n - 1] <= bound`, hence `ranks[0] != ranks[n - 1]`
/// (directed cycles of any length are impossible).
pub fn taxonomy_rank_path_strict(
  ranks : FixedArray[Int64],
  bound : Int64,
) -> Bool where {
  proof_ensure: res =>
    if bound < 1L || ranks.length() < 2 {
      !res
    } else {
      (if res {
        (∀ k : Int, (k >= 1 && k < ranks.length()) →
          (ranks[k - 1] >= 0L &&
          ranks[k - 1] <= bound &&
          ranks[k] >= 0L &&
          ranks[k] <= bound &&
          ranks[k - 1] < ranks[k])) &&
        ranks[0] >= 0L &&
        ranks[0] <= bound &&
        ranks[ranks.length() - 1] >= 0L &&
        ranks[ranks.length() - 1] <= bound &&
        ranks[0] < ranks[ranks.length() - 1] &&
        ranks[0] != ranks[ranks.length() - 1]
      } else {
        ∃ k : Int, k >= 1 &&
          k < ranks.length() &&
          !(ranks[k - 1] >= 0L &&
          ranks[k - 1] <= bound &&
          ranks[k] >= 0L &&
          ranks[k] <= bound &&
          ranks[k - 1] < ranks[k])
      }) &&
      (if ranks[0] == ranks[ranks.length() - 1] { !res } else { true })
    },
} {
  let n = ranks.length()
  if bound < 1L || n < 2 {
    false
  } else if !admit_taxonomy_rank_step(ranks[0], ranks[1], bound) {
    false
  } else {
    let mut ok = true
    for i = 2; i < n; i = i + 1 {
      if ok && !admit_taxonomy_rank_step(ranks[i - 1], ranks[i], bound) {
        ok = false
      }
    } where {
      proof_invariant: i >= 2 && i <= n,
      proof_invariant: if ok {
        (∀ k : Int, (k >= 1 && k < i) →
          (ranks[k - 1] >= 0L &&
          ranks[k - 1] <= bound &&
          ranks[k] >= 0L &&
          ranks[k] <= bound &&
          ranks[k - 1] < ranks[k])) &&
        ranks[0] >= 0L &&
        ranks[0] <= bound &&
        ranks[i - 1] >= 0L &&
        ranks[i - 1] <= bound &&
        ranks[0] < ranks[i - 1]
      } else {
        ∃ k : Int, k >= 1 &&
          k < i &&
          !(ranks[k - 1] >= 0L &&
          ranks[k - 1] <= bound &&
          ranks[k] >= 0L &&
          ranks[k] <= bound &&
          ranks[k - 1] < ranks[k])
      },
      proof_reasoning: "Each step increments i toward n; while ok holds, every checked step in [1, i) satisfies admit_taxonomy_rank_step and transitivity preserves ranks[0] < ranks[i - 1]; once ok turns false, the failing step index witnesses an invalid adjacent step in [1, i).",
    }
    if ok {
      let closing = admit_taxonomy_rank_step(ranks[n - 1], ranks[0], bound)
      proof_assert !closing
      true
    } else {
      false
    }
  }
}

///|
/// KernelGraphHopBudgetBound (SRC-040)
/// Returns `(admitted, next_hop, next_used)`.
/// Admits iff `hop < max_hops` and `cost <= limit - used` within valid bounds.
/// On admission returns `(true, hop + 1, used + cost)` with `next_hop <= max_hops`
/// and `next_used <= limit`; on refusal returns `(false, hop, used)`.
pub fn admit_graph_expansion(
  hop : Int64,
  max_hops : Int64,
  used : Int64,
  limit : Int64,
  cost : Int64,
) -> (Bool, Int64, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_hop, next_used) =>
      if hop < 0L ||
        max_hops < 0L ||
        hop > max_hops ||
        used < 0L ||
        limit < 0L ||
        used > limit ||
        cost < 0L {
        !admitted && next_hop == hop && next_used == used
      } else {
        admitted == (hop < max_hops && cost <= limit - used) &&
        next_hop <= max_hops &&
        next_used <= limit &&
        (if admitted {
          next_hop == hop + 1L &&
          next_hop > hop &&
          next_used == used + cost &&
          next_used >= used
        } else {
          next_hop == hop && next_used == used
        })
      }
  },
} {
  if hop < 0L ||
    max_hops < 0L ||
    hop > max_hops ||
    used < 0L ||
    limit < 0L ||
    used > limit ||
    cost < 0L {
    (false, hop, used)
  } else if hop < max_hops && cost <= limit - used {
    (true, hop + 1L, used + cost)
  } else {
    (false, hop, used)
  }
}

///|
/// KernelSupersedeChainStep (SRC-045)
/// For nonnegative `Int64` sequence numbers `predecessor` and `replacement`,
/// accepts iff `predecessor < replacement`. Self-links (`predecessor == replacement`),
/// backwards links (`predecessor > replacement`), and negative inputs fail closed.
pub fn supersede_chain_step(
  predecessor : Int64,
  replacement : Int64,
) -> Bool where {
  proof_ensure: res =>
    if predecessor < 0L || replacement < 0L {
      !res
    } else {
      res == (predecessor < replacement) &&
      (if predecessor == replacement { !res } else { true }) &&
      (if res {
        replacement > predecessor && !(replacement < predecessor)
      } else {
        true
      })
    },
} {
  if predecessor < 0L || replacement < 0L {
    false
  } else {
    predecessor < replacement
  }
}

///|
/// [Formal specification lemma — proof-only; no production runtime caller]
/// KernelSupersedeChainStep 2-step strict transitivity lemma (SRC-045, Fable N7):
/// Proves that whenever `s0 -> s1` and `s1 -> s2` are accepted by production guard
/// `supersede_chain_step`, the composed step `s0 -> s2` is accepted, `s0 < s2`,
/// `s0 != s2`, and the closing edge `s2 -> s0` is rejected.
pub fn supersede_chain_strict(
  s0 : Int64,
  s1 : Int64,
  s2 : Int64,
) -> Bool where {
  proof_ensure: res =>
    if s0 < 0L || s1 < 0L || s2 < 0L {
      !res
    } else {
      res == (s0 < s1 && s1 < s2) &&
      (if res { s0 < s2 && s0 != s2 && !(s2 < s0) } else { true })
    },
} {
  if supersede_chain_step(s0, s1) && supersede_chain_step(s1, s2) {
    let composed = supersede_chain_step(s0, s2)
    let closing = supersede_chain_step(s2, s0)
    proof_assert composed
    proof_assert !closing
    proof_assert s0 < s2
    true
  } else {
    false
  }
}

///|
/// [Formal specification lemma — also invoked by `k15_facts_handoff.mbt::propose_supersede_existing_fact`]
/// KernelSupersedeChainStep multi-step path acyclicity lemma (SRC-045):
/// Bidirectional contract: for `n = seqs.length() >= 2`, returns `true` iff every
/// adjacent step `seqs[k - 1] -> seqs[k]` (`1 <= k < n`) satisfies
/// `supersede_chain_step` (so unconditional refusal cannot satisfy the contract).
/// Whenever accepted, proves by loop invariant that `0 <= seqs[0] < seqs[n - 1]`,
/// hence `seqs[0] != seqs[n - 1]` and the closing step `seqs[n - 1] -> seqs[0]`
/// is rejected (no cycle of any length can exist).
pub fn supersede_chain_path_strict(seqs : FixedArray[Int64]) -> Bool where {
  proof_ensure: res =>
    if seqs.length() < 2 {
      !res
    } else {
      (if res {
        (∀ k : Int, (k >= 1 && k < seqs.length()) →
          (seqs[k - 1] >= 0L && seqs[k] >= 0L && seqs[k - 1] < seqs[k])) &&
        seqs[0] >= 0L &&
        seqs[seqs.length() - 1] >= 0L &&
        seqs[0] < seqs[seqs.length() - 1] &&
        seqs[0] != seqs[seqs.length() - 1]
      } else {
        ∃ k : Int, k >= 1 &&
          k < seqs.length() &&
          !(seqs[k - 1] >= 0L && seqs[k] >= 0L && seqs[k - 1] < seqs[k])
      }) &&
      (if seqs[0] == seqs[seqs.length() - 1] { !res } else { true })
    },
} {
  let n = seqs.length()
  if n < 2 {
    false
  } else if !supersede_chain_step(seqs[0], seqs[1]) {
    false
  } else {
    let mut ok = true
    for i = 2; i < n; i = i + 1 {
      if ok && !supersede_chain_step(seqs[i - 1], seqs[i]) {
        ok = false
      }
    } where {
      proof_invariant: i >= 2 && i <= n,
      proof_invariant: if ok {
        (∀ k : Int, (k >= 1 && k < i) →
          (seqs[k - 1] >= 0L && seqs[k] >= 0L && seqs[k - 1] < seqs[k])) &&
        seqs[0] >= 0L &&
        seqs[i - 1] >= 0L &&
        seqs[0] < seqs[i - 1]
      } else {
        ∃ k : Int, k >= 1 &&
          k < i &&
          !(seqs[k - 1] >= 0L && seqs[k] >= 0L && seqs[k - 1] < seqs[k])
      },
      proof_reasoning: "Each step increments i toward n; while ok holds, every checked step in [1, i) satisfies supersede_chain_step and strict transitivity preserves 0 <= seqs[0] < seqs[i - 1]; once ok turns false, the failing step index witnesses an invalid adjacent step in [1, i).",
    }
    if ok {
      let closing = supersede_chain_step(seqs[n - 1], seqs[0])
      proof_assert !closing
      true
    } else {
      false
    }
  }
}

///|
/// KernelLatestReceiptSupersedes (SRC-060)
/// For nonnegative `Int64` current and proposed verified run positions, replaces iff
/// `current < proposed` and returns `(true, proposed)` or `(false, current)`.
/// Replays at or below `current` cannot regress it, including at `Int64::max_value`.
pub fn latest_receipt_supersedes(
  current : Int64,
  proposed : Int64,
) -> (Bool, Int64) where {
  proof_ensure: res => match res {
    (replaced, next_pos) =>
      if current < 0L || proposed < 0L {
        !replaced && next_pos == current
      } else {
        replaced == (current < proposed) &&
        next_pos >= current &&
        (if replaced {
          next_pos == proposed && next_pos > current
        } else {
          next_pos == current && proposed <= current
        }) &&
        (if proposed <= current {
          !replaced && next_pos == current
        } else {
          true
        }) &&
        (if current == 9223372036854775807L &&
          proposed <= 9223372036854775807L {
          !replaced && next_pos == current
        } else {
          true
        })
      }
  },
} {
  if current < 0L || proposed < 0L {
    (false, current)
  } else if current < proposed {
    (true, proposed)
  } else {
    (false, current)
  }
}

///|
/// KernelPreviewBudgetReservation (SRC-064)
/// For nonnegative `Int64` counters with `attempts <= attempt_cap`,
/// `reserved <= spend_cap`, and `request >= 0`, accepts iff
/// `attempts < attempt_cap` and `request <= spend_cap - reserved`.
/// Returns `(true, attempts + 1, reserved + request)` within both caps on admission,
/// or `(false, attempts, reserved)` on refusal. Overflow-safe up to `Int64::max_value`.
pub fn admit_preview_budget(
  attempts : Int64,
  attempt_cap : Int64,
  reserved : Int64,
  spend_cap : Int64,
  request : Int64,
) -> (Bool, Int64, Int64) where {
  proof_ensure: res => match res {
    (admitted, next_attempts, next_reserved) =>
      if attempts < 0L ||
        attempt_cap < 0L ||
        attempts > attempt_cap ||
        reserved < 0L ||
        spend_cap < 0L ||
        reserved > spend_cap ||
        request < 0L {
        !admitted && next_attempts == attempts && next_reserved == reserved
      } else {
        admitted == (attempts < attempt_cap && request <= spend_cap - reserved) &&
        next_attempts <= attempt_cap &&
        next_reserved <= spend_cap &&
        (if admitted {
          next_attempts == attempts + 1L &&
          next_attempts > attempts &&
          next_reserved == reserved + request &&
          next_reserved >= reserved
        } else {
          next_attempts == attempts && next_reserved == reserved
        })
      }
  },
} {
  if attempts < 0L ||
    attempt_cap < 0L ||
    attempts > attempt_cap ||
    reserved < 0L ||
    spend_cap < 0L ||
    reserved > spend_cap ||
    request < 0L {
    (false, attempts, reserved)
  } else if attempts < attempt_cap && request <= spend_cap - reserved {
    (true, attempts + 1L, reserved + request)
  } else {
    (false, attempts, reserved)
  }
}
