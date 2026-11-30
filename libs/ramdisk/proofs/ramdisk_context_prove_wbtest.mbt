///|
/// Exhaustive boundary & overflow whitebox tests for all 13 MARS formal kernels
/// and ontology path transitivity lemmas in `libs/ramdisk/proofs`.

let i64_max : Int64 = 9223372036854775807L
let i64_min : Int64 = -9223372036854775807L - 1L
let i32_max : Int = 2147483647
let i32_min : Int = -2147483647 - 1

///|
test "kernel_01_admit_memory_growth_boundaries_and_overflow" {
  // Exact boundary admissions
  assert_eq(admit_memory_growth(100L, 20L, 80L, 30L, 50L), (true, 80L))
  assert_eq(admit_memory_growth(100L, 20L, 200L, 30L, 80L), (true, 110L))
  assert_eq(admit_memory_growth(0L, 0L, 0L, 0L, 0L), (true, 0L))
  assert_eq(admit_memory_growth(50L, 50L, 100L, 40L, 0L), (true, 40L))

  // Off-by-one refusals preserve `used`
  assert_eq(admit_memory_growth(100L, 20L, 80L, 30L, 51L), (false, 30L))
  assert_eq(admit_memory_growth(100L, 20L, 200L, 30L, 81L), (false, 30L))

  // Reserve > available guard fires BEFORE subtraction and preserves `used`
  assert_eq(admit_memory_growth(10L, 11L, 100L, 25L, 0L), (false, 25L))
  assert_eq(admit_memory_growth(0L, i64_max, i64_max, 7L, 0L), (false, 7L))

  // Int64 max overflow traps (naive `used + growth` or `available - reserve` would wrap)
  assert_eq(
    admit_memory_growth(i64_max, 0L, i64_max, i64_max - 10L, 10L),
    (true, i64_max),
  )
  assert_eq(
    admit_memory_growth(i64_max, 0L, i64_max, i64_max - 10L, 11L),
    (false, i64_max - 10L),
  )
  assert_eq(
    admit_memory_growth(i64_max, 0L, i64_max, 1L, i64_max),
    (false, 1L),
  )
  assert_eq(
    admit_memory_growth(i64_max, i64_max, i64_max, 0L, 1L),
    (false, 0L),
  )
  assert_eq(
    admit_memory_growth(i64_max, i64_max, i64_max, 0L, 0L),
    (true, 0L),
  )

  // Invalid / negative / Int64 min inputs refuse and preserve `used`
  assert_eq(admit_memory_growth(-1L, 0L, 100L, 5L, 1L), (false, 5L))
  assert_eq(admit_memory_growth(100L, -1L, 100L, 5L, 1L), (false, 5L))
  assert_eq(admit_memory_growth(100L, 0L, -1L, 5L, 1L), (false, 5L))
  assert_eq(admit_memory_growth(100L, 0L, 100L, -1L, 1L), (false, -1L))
  assert_eq(admit_memory_growth(100L, 0L, 100L, 5L, -1L), (false, 5L))
  assert_eq(admit_memory_growth(100L, 0L, 50L, 51L, 0L), (false, 51L))
  assert_eq(
    admit_memory_growth(i64_min, i64_min, i64_min, i64_min, i64_min),
    (false, i64_min),
  )
}

///|
test "kernel_02_admit_resize_usage_boundaries_and_override" {
  // Valid requests within ceiling
  assert_true(admit_resize_usage(0L, 1L, 1L, 0))
  assert_true(admit_resize_usage(0L, 1L, 1L, 1))
  assert_true(admit_resize_usage(99L, 100L, 100L, 0))
  assert_true(admit_resize_usage(i64_max - 1L, i64_max, i64_max, 0))

  // Above ceiling requires approved_override == 1
  assert_false(admit_resize_usage(50L, 101L, 100L, 0))
  assert_true(admit_resize_usage(50L, 101L, 100L, 1))
  assert_true(admit_resize_usage(i64_max - 1L, i64_max, 1L, 1))

  // Override NEVER permits requested <= used
  assert_false(admit_resize_usage(100L, 100L, 200L, 0))
  assert_false(admit_resize_usage(100L, 100L, 200L, 1))
  assert_false(admit_resize_usage(100L, 99L, 200L, 1))
  assert_false(admit_resize_usage(250L, 250L, 100L, 1))
  assert_false(admit_resize_usage(i64_max, i64_max, i64_max, 1))

  // Invalid override values outside {0, 1} fail closed
  assert_false(admit_resize_usage(0L, 10L, 100L, -1))
  assert_false(admit_resize_usage(0L, 10L, 100L, 2))
  assert_false(admit_resize_usage(0L, 10L, 100L, i32_min))
  assert_false(admit_resize_usage(0L, 10L, 100L, i32_max))

  // Out-of-domain bounds fail closed
  assert_false(admit_resize_usage(-1L, 10L, 100L, 0))
  assert_false(admit_resize_usage(0L, 0L, 100L, 1))
  assert_false(admit_resize_usage(0L, -5L, 100L, 1))
  assert_false(admit_resize_usage(0L, 10L, 0L, 1))
  assert_false(admit_resize_usage(0L, 10L, -1L, 1))
  assert_false(admit_resize_usage(i64_min, i64_min, i64_min, 1))
}

///|
test "kernel_03_scratch_cutover_exact_ratio_and_i64_max" {
  // Exhaustive equivalence check against 5*used >= 4*size for sizes 1..25
  for size = 1L; size <= 25L; size = size + 1L {
    for used = 0L; used <= size; used = used + 1L {
      assert_eq(scratch_cutover(size, used), 5L * used >= 4L * size)
    }
  }

  // Exact boundary checks across all 5 residue classes near Int64.max
  // (5 * size would overflow Int64 here; threshold = size - size / 5 is exact)
  // r = 2: Int64.max = 5 * 1844674407370955161 + 2 => threshold = 7378697629483820646
  let thresh_max = 7378697629483820646L
  assert_false(scratch_cutover(i64_max, thresh_max - 1L))
  assert_true(scratch_cutover(i64_max, thresh_max))
  assert_true(scratch_cutover(i64_max, i64_max))

  // r = 1: i64_max - 1 => threshold = 7378697629483820645
  assert_false(scratch_cutover(i64_max - 1L, thresh_max - 2L))
  assert_true(scratch_cutover(i64_max - 1L, thresh_max - 1L))

  // r = 0: i64_max - 2 = 5 * 1844674407370955161 => threshold = 7378697629483820644
  assert_false(scratch_cutover(i64_max - 2L, thresh_max - 3L))
  assert_true(scratch_cutover(i64_max - 2L, thresh_max - 2L))

  // r = 4: i64_max - 3 = 5 * 1844674407370955160 + 4 => threshold = 7378697629483820644
  assert_false(scratch_cutover(i64_max - 3L, thresh_max - 3L))
  assert_true(scratch_cutover(i64_max - 3L, thresh_max - 2L))

  // r = 3: i64_max - 4 = 5 * 1844674407370955160 + 3 => threshold = 7378697629483820643
  assert_false(scratch_cutover(i64_max - 4L, thresh_max - 4L))
  assert_true(scratch_cutover(i64_max - 4L, thresh_max - 3L))

  // Invalid inputs & over-capacity fail safe to true (trigger fallback)
  assert_true(scratch_cutover(0L, 0L))
  assert_true(scratch_cutover(-1L, 0L))
  assert_true(scratch_cutover(i64_min, 0L))
  assert_true(scratch_cutover(100L, -1L))
  assert_true(scratch_cutover(100L, i64_min))
  assert_true(scratch_cutover(100L, 101L))
}

///|
test "kernel_04_automatic_eviction_eligible_exhaustive_matrix" {
  // Exhaustive Cartesian product across tier in [-1, 4], protected in [-1, 2], outside in [-1, 2]
  for tier = -1; tier <= 4; tier = tier + 1 {
    for prot = -1; prot <= 2; prot = prot + 1 {
      for outside = -1; outside <= 2; outside = outside + 1 {
        let got = automatic_eviction_eligible(tier, prot, outside)
        let expected = tier > 0 && tier <= 3 && prot == 0 && outside == 1
        assert_eq(got, expected)
        if tier == 0 {
          assert_false(got)
        }
      }
    }
  }
  assert_false(automatic_eviction_eligible(i32_min, 0, 1))
  assert_false(automatic_eviction_eligible(i32_max, 0, 1))
  assert_false(automatic_eviction_eligible(1, i32_min, 1))
  assert_false(automatic_eviction_eligible(1, 0, i32_max))
}

///|
test "kernel_05_admit_packet_item_32bit_boundaries_and_overflow" {
  // Normal & exact fit
  assert_eq(admit_packet_item(0, 0, 0), (true, 0))
  assert_eq(admit_packet_item(0, 100, 100), (true, 100))
  assert_eq(admit_packet_item(40, 100, 60), (true, 100))
  assert_eq(admit_packet_item(40, 100, 61), (false, 40))

  // 32-bit Int.max overflow traps (naive `used + cost <= budget` wraps!)
  assert_eq(admit_packet_item(0, i32_max, i32_max), (true, i32_max))
  assert_eq(admit_packet_item(1, i32_max, i32_max), (false, 1))
  assert_eq(admit_packet_item(i32_max - 1, i32_max, 1), (true, i32_max))
  assert_eq(admit_packet_item(i32_max - 1, i32_max, 2), (false, i32_max - 1))
  assert_eq(admit_packet_item(i32_max, i32_max, 0), (true, i32_max))
  assert_eq(admit_packet_item(i32_max, i32_max, 1), (false, i32_max))
  assert_eq(admit_packet_item(1500000000, i32_max, 1500000000), (false, 1500000000))

  // Invalid / negative / used > budget / Int.min
  assert_eq(admit_packet_item(-1, 100, 10), (false, -1))
  assert_eq(admit_packet_item(0, -1, 0), (false, 0))
  assert_eq(admit_packet_item(0, 100, -1), (false, 0))
  assert_eq(admit_packet_item(101, 100, 0), (false, 101))
  assert_eq(admit_packet_item(i32_min, i32_max, 0), (false, i32_min))
  assert_eq(admit_packet_item(0, i32_max, i32_min), (false, 0))
}

///|
test "kernel_06_freshness_window_strict_lt_and_boundaries" {
  // Fresh strictly below limit; expired at exact equality
  assert_true(freshness_window(0L, 0L, 1L))
  assert_true(freshness_window(100L, 100L, 1L))
  assert_true(freshness_window(100L, 159L, 60L))
  assert_false(freshness_window(100L, 160L, 60L))
  assert_false(freshness_window(100L, 161L, 60L))

  // Int64.max boundaries
  assert_false(freshness_window(0L, i64_max, i64_max))
  assert_true(freshness_window(1L, i64_max, i64_max))
  assert_true(freshness_window(0L, i64_max - 1L, i64_max))
  assert_true(freshness_window(i64_max, i64_max, 1L))

  // Out-of-domain inputs fail closed
  assert_false(freshness_window(-1L, 0L, 10L))
  assert_false(freshness_window(10L, 9L, 10L))
  assert_false(freshness_window(10L, 10L, 0L))
  assert_false(freshness_window(10L, 10L, -1L))
  assert_false(freshness_window(i64_min, 0L, i64_max))
  assert_false(freshness_window(0L, i64_max, i64_min))
}

///|
test "kernel_07_advance_compaction_epoch_monotonic_no_wrap" {
  // Step up to limit and saturate
  assert_eq(advance_compaction_epoch(0L, 1L), (1L, false))
  assert_eq(advance_compaction_epoch(1L, 1L), (1L, true))
  assert_eq(advance_compaction_epoch(0L, 3L), (1L, false))
  assert_eq(advance_compaction_epoch(2L, 3L), (3L, false))
  assert_eq(advance_compaction_epoch(3L, 3L), (3L, true))

  // Int64.max saturation never wraps
  assert_eq(advance_compaction_epoch(i64_max - 1L, i64_max), (i64_max, false))
  assert_eq(advance_compaction_epoch(i64_max, i64_max), (i64_max, true))

  // Out-of-domain returns (epoch, true)
  assert_eq(advance_compaction_epoch(-1L, 10L), (-1L, true))
  assert_eq(advance_compaction_epoch(0L, 0L), (0L, true))
  assert_eq(advance_compaction_epoch(0L, -5L), (0L, true))
  assert_eq(advance_compaction_epoch(11L, 10L), (11L, true))
  assert_eq(advance_compaction_epoch(i64_min, i64_max), (i64_min, true))
}

///|
test "kernel_08_next_generation_if_current_cas_and_i64_max_guard" {
  // Valid CAS steps
  assert_eq(next_generation_if_current(0L, 0L), (true, 1L))
  assert_eq(next_generation_if_current(41L, 41L), (true, 42L))
  assert_eq(
    next_generation_if_current(i64_max - 1L, i64_max - 1L),
    (true, i64_max),
  )

  // Exhausted at Int64.max refuses and preserves current without wrapping
  assert_eq(next_generation_if_current(i64_max, i64_max), (false, i64_max))

  // Stale proposals refuse and preserve current
  assert_eq(next_generation_if_current(0L, 1L), (false, 1L))
  assert_eq(next_generation_if_current(2L, 1L), (false, 1L))
  assert_eq(next_generation_if_current(i64_max - 1L, i64_max), (false, i64_max))

  // Negative / Int64.min inputs refuse and preserve current
  assert_eq(next_generation_if_current(-1L, -1L), (false, -1L))
  assert_eq(next_generation_if_current(-1L, 0L), (false, 0L))
  assert_eq(next_generation_if_current(0L, -1L), (false, -1L))
  assert_eq(next_generation_if_current(i64_min, i64_min), (false, i64_min))
}

///|
test "kernel_09_ontology_dag_rank_step_and_cycle_impossibility" {
  // Single step admission & self-loop / reverse rejection
  assert_true(admit_taxonomy_rank_step(0L, 1L, 1L))
  assert_true(admit_taxonomy_rank_step(0L, i64_max, i64_max))
  assert_true(admit_taxonomy_rank_step(i64_max - 1L, i64_max, i64_max))
  assert_false(admit_taxonomy_rank_step(0L, 0L, 1L))
  assert_false(admit_taxonomy_rank_step(5L, 5L, 10L))
  assert_false(admit_taxonomy_rank_step(i64_max, i64_max, i64_max))
  assert_false(admit_taxonomy_rank_step(2L, 1L, 10L))

  // Out-of-bounds rejection
  assert_false(admit_taxonomy_rank_step(0L, 1L, 0L))
  assert_false(admit_taxonomy_rank_step(-1L, 1L, 10L))
  assert_false(admit_taxonomy_rank_step(0L, 11L, 10L))
  assert_false(admit_taxonomy_rank_step(i64_min, 0L, i64_max))

  // 2-step transitivity lemma
  assert_true(taxonomy_rank_chain_strict(0L, 1L, 2L, 2L))
  assert_true(taxonomy_rank_chain_strict(0L, 100L, i64_max, i64_max))
  assert_false(taxonomy_rank_chain_strict(0L, 1L, 1L, 10L))
  assert_false(taxonomy_rank_chain_strict(0L, 2L, 1L, 10L))
  assert_false(taxonomy_rank_chain_strict(0L, 1L, 0L, 10L))
  assert_false(taxonomy_rank_chain_strict(1L, 1L, 2L, 10L))
  assert_false(taxonomy_rank_chain_strict(0L, 1L, 3L, 2L))
  assert_false(taxonomy_rank_chain_strict(0L, 1L, 2L, 0L))

  // Multi-step path acyclicity lemma
  let valid_2 : FixedArray[Int64] = [0L, 1L]
  let valid_5 : FixedArray[Int64] = [0L, 2L, 5L, 100L, i64_max]
  let empty_path : FixedArray[Int64] = []
  let single_node : FixedArray[Int64] = [0L]
  let self_loop : FixedArray[Int64] = [3L, 3L]
  let cycle_3 : FixedArray[Int64] = [0L, 1L, 2L, 0L]
  let non_mono : FixedArray[Int64] = [0L, 5L, 4L, 9L]
  let oob_tail : FixedArray[Int64] = [0L, 5L, 11L]
  assert_true(taxonomy_rank_path_strict(valid_2, 1L))
  assert_true(taxonomy_rank_path_strict(valid_5, i64_max))
  assert_false(taxonomy_rank_path_strict(empty_path, 10L))
  assert_false(taxonomy_rank_path_strict(single_node, 10L))
  assert_false(taxonomy_rank_path_strict(self_loop, 10L))
  assert_false(taxonomy_rank_path_strict(cycle_3, 10L))
  assert_false(taxonomy_rank_path_strict(non_mono, 10L))
  assert_false(taxonomy_rank_path_strict(oob_tail, 10L))
  assert_false(taxonomy_rank_path_strict(valid_2, 0L))
}

///|
test "kernel_10_admit_graph_expansion_hops_budget_and_overflow" {
  // Normal & exact boundary admission
  assert_eq(admit_graph_expansion(0L, 4L, 0L, 128L, 10L), (true, 1L, 10L))
  assert_eq(admit_graph_expansion(3L, 4L, 120L, 128L, 8L), (true, 4L, 128L))
  assert_eq(admit_graph_expansion(0L, 1L, 128L, 128L, 0L), (true, 1L, 128L))

  // Refusals preserve hop and used
  assert_eq(admit_graph_expansion(4L, 4L, 0L, 128L, 0L), (false, 4L, 0L))
  assert_eq(admit_graph_expansion(0L, 0L, 0L, 128L, 0L), (false, 0L, 0L))
  assert_eq(admit_graph_expansion(0L, 4L, 120L, 128L, 9L), (false, 0L, 120L))

  // Int64.max overflow traps (naive `hop + 1` or `used + cost` would wrap)
  assert_eq(
    admit_graph_expansion(i64_max - 1L, i64_max, i64_max - 5L, i64_max, 5L),
    (true, i64_max, i64_max),
  )
  assert_eq(
    admit_graph_expansion(i64_max - 1L, i64_max, i64_max - 5L, i64_max, 6L),
    (false, i64_max - 1L, i64_max - 5L),
  )
  assert_eq(
    admit_graph_expansion(i64_max, i64_max, 0L, i64_max, 0L),
    (false, i64_max, 0L),
  )
  assert_eq(
    admit_graph_expansion(0L, i64_max, 1L, i64_max, i64_max),
    (false, 0L, 1L),
  )

  // Invalid / negative / inverted / Int64.min inputs refuse and preserve (hop, used)
  assert_eq(admit_graph_expansion(-1L, 4L, 0L, 128L, 1L), (false, -1L, 0L))
  assert_eq(admit_graph_expansion(0L, -1L, 0L, 128L, 1L), (false, 0L, 0L))
  assert_eq(admit_graph_expansion(5L, 4L, 0L, 128L, 1L), (false, 5L, 0L))
  assert_eq(admit_graph_expansion(0L, 4L, -1L, 128L, 1L), (false, 0L, -1L))
  assert_eq(admit_graph_expansion(0L, 4L, 0L, -1L, 1L), (false, 0L, 0L))
  assert_eq(admit_graph_expansion(0L, 4L, 129L, 128L, 0L), (false, 0L, 129L))
  assert_eq(admit_graph_expansion(0L, 4L, 0L, 128L, -1L), (false, 0L, 0L))
  assert_eq(
    admit_graph_expansion(i64_min, i64_max, i64_min, i64_max, i64_min),
    (false, i64_min, i64_min),
  )
}

///|
test "kernel_11_supersede_chain_step_transitivity_and_acyclicity" {
  // Valid strict forward steps
  assert_true(supersede_chain_step(0L, 1L))
  assert_true(supersede_chain_step(0L, i64_max))
  assert_true(supersede_chain_step(596L, 602L))
  assert_true(supersede_chain_step(i64_max - 1L, i64_max))

  // Self-links and backwards links fail closed
  assert_false(supersede_chain_step(0L, 0L))
  assert_false(supersede_chain_step(602L, 602L))
  assert_false(supersede_chain_step(i64_max, i64_max))
  assert_false(supersede_chain_step(602L, 596L))
  assert_false(supersede_chain_step(i64_max, i64_max - 1L))

  // Negative / Int64.min inputs fail closed
  assert_false(supersede_chain_step(-1L, 0L))
  assert_false(supersede_chain_step(-2L, -1L))
  assert_false(supersede_chain_step(0L, -1L))
  assert_false(supersede_chain_step(i64_min, 0L))
  assert_false(supersede_chain_step(i64_min, i64_max))
  assert_false(supersede_chain_step(0L, i64_min))

  // 2-step strict transitivity lemma
  assert_true(supersede_chain_strict(0L, 1L, 2L))
  assert_true(supersede_chain_strict(0L, 602L, i64_max))
  assert_false(supersede_chain_strict(0L, 0L, 1L))
  assert_false(supersede_chain_strict(0L, 1L, 1L))
  assert_false(supersede_chain_strict(0L, 2L, 1L))
  assert_false(supersede_chain_strict(1L, 2L, 0L))
  assert_false(supersede_chain_strict(-1L, 0L, 1L))
  assert_false(supersede_chain_strict(0L, 1L, -1L))
  assert_false(supersede_chain_strict(i64_min, 0L, i64_max))

  // Arbitrary-length path acyclicity lemma
  let valid_2 : FixedArray[Int64] = [0L, 1L]
  let valid_5 : FixedArray[Int64] = [0L, 10L, 596L, 602L, i64_max]
  let empty_path : FixedArray[Int64] = []
  let single_node : FixedArray[Int64] = [602L]
  let self_loop : FixedArray[Int64] = [602L, 602L]
  let cycle_3 : FixedArray[Int64] = [1L, 2L, 3L, 1L]
  let plateau : FixedArray[Int64] = [1L, 2L, 2L, 4L]
  let neg_start : FixedArray[Int64] = [-1L, 0L, 1L]
  let neg_tail : FixedArray[Int64] = [0L, 1L, -2L]
  assert_true(supersede_chain_path_strict(valid_2))
  assert_true(supersede_chain_path_strict(valid_5))
  assert_false(supersede_chain_path_strict(empty_path))
  assert_false(supersede_chain_path_strict(single_node))
  assert_false(supersede_chain_path_strict(self_loop))
  assert_false(supersede_chain_path_strict(cycle_3))
  assert_false(supersede_chain_path_strict(plateau))
  assert_false(supersede_chain_path_strict(neg_start))
  assert_false(supersede_chain_path_strict(neg_tail))
}

///|
test "kernel_12_latest_receipt_supersedes_monotonic_and_i64_max" {
  // Strictly newer verified run supersedes current position
  assert_eq(latest_receipt_supersedes(0L, 1L), (true, 1L))
  assert_eq(latest_receipt_supersedes(10L, 42L), (true, 42L))
  assert_eq(latest_receipt_supersedes(0L, i64_max), (true, i64_max))
  assert_eq(latest_receipt_supersedes(i64_max - 1L, i64_max), (true, i64_max))

  // Equal or older replays NEVER regress current position
  assert_eq(latest_receipt_supersedes(0L, 0L), (false, 0L))
  assert_eq(latest_receipt_supersedes(42L, 42L), (false, 42L))
  assert_eq(latest_receipt_supersedes(42L, 41L), (false, 42L))
  assert_eq(latest_receipt_supersedes(42L, 0L), (false, 42L))

  // Overflow safety at Int64::max_value
  assert_eq(latest_receipt_supersedes(i64_max, i64_max), (false, i64_max))
  assert_eq(latest_receipt_supersedes(i64_max, i64_max - 1L), (false, i64_max))
  assert_eq(latest_receipt_supersedes(i64_max, 0L), (false, i64_max))

  // Negative / Int64.min inputs refuse and preserve current
  assert_eq(latest_receipt_supersedes(-1L, 0L), (false, -1L))
  assert_eq(latest_receipt_supersedes(-5L, 10L), (false, -5L))
  assert_eq(latest_receipt_supersedes(0L, -1L), (false, 0L))
  assert_eq(latest_receipt_supersedes(10L, i64_min), (false, 10L))
  assert_eq(latest_receipt_supersedes(i64_min, i64_max), (false, i64_min))
  assert_eq(latest_receipt_supersedes(i64_min, i64_min), (false, i64_min))
}

///|
test "kernel_13_admit_preview_budget_attempts_spend_and_overflow" {
  // Normal & exact-boundary admissions
  assert_eq(admit_preview_budget(0L, 1L, 0L, 100L, 100L), (true, 1L, 100L))
  assert_eq(admit_preview_budget(0L, 3L, 25L, 100L, 75L), (true, 1L, 100L))
  assert_eq(admit_preview_budget(2L, 3L, 100L, 100L, 0L), (true, 3L, 100L))

  // Refusals on attempt cap or spend cap preserve (attempts, reserved)
  assert_eq(admit_preview_budget(1L, 1L, 0L, 100L, 0L), (false, 1L, 0L))
  assert_eq(admit_preview_budget(0L, 0L, 0L, 100L, 0L), (false, 0L, 0L))
  assert_eq(admit_preview_budget(0L, 3L, 25L, 100L, 76L), (false, 0L, 25L))
  assert_eq(admit_preview_budget(0L, 3L, 100L, 100L, 1L), (false, 0L, 100L))

  // Int64::max_value overflow traps (naive `attempts + 1` or `reserved + request` wraps)
  assert_eq(
    admit_preview_budget(i64_max - 1L, i64_max, i64_max - 7L, i64_max, 7L),
    (true, i64_max, i64_max),
  )
  assert_eq(
    admit_preview_budget(i64_max - 1L, i64_max, i64_max - 7L, i64_max, 8L),
    (false, i64_max - 1L, i64_max - 7L),
  )
  assert_eq(
    admit_preview_budget(i64_max, i64_max, 0L, i64_max, 0L),
    (false, i64_max, 0L),
  )
  assert_eq(
    admit_preview_budget(0L, i64_max, 1L, i64_max, i64_max),
    (false, 0L, 1L),
  )
  assert_eq(
    admit_preview_budget(0L, i64_max, 0L, i64_max, i64_max),
    (true, 1L, i64_max),
  )

  // Invalid / negative / out-of-invariant / Int64.min inputs refuse and preserve counters
  assert_eq(admit_preview_budget(-1L, 1L, 0L, 100L, 1L), (false, -1L, 0L))
  assert_eq(admit_preview_budget(0L, -1L, 0L, 100L, 1L), (false, 0L, 0L))
  assert_eq(admit_preview_budget(2L, 1L, 0L, 100L, 0L), (false, 2L, 0L))
  assert_eq(admit_preview_budget(0L, 1L, -1L, 100L, 1L), (false, 0L, -1L))
  assert_eq(admit_preview_budget(0L, 1L, 0L, -1L, 0L), (false, 0L, 0L))
  assert_eq(admit_preview_budget(0L, 1L, 101L, 100L, 0L), (false, 0L, 101L))
  assert_eq(admit_preview_budget(0L, 1L, 0L, 100L, -1L), (false, 0L, 0L))
  assert_eq(
    admit_preview_budget(i64_min, i64_max, i64_min, i64_max, i64_min),
    (false, i64_min, i64_min),
  )
}

///|
test "bidirectional_witness_taxonomy_rank_path_strict" {
  // Positive witnesses: every adjacent step satisfies admit_taxonomy_rank_step -> MUST accept (kills unconditional false)
  let pos_min : FixedArray[Int64] = [0L, 1L]
  let pos_mid : FixedArray[Int64] = [1L, 4L, 9L, 10L]
  let pos_max : FixedArray[Int64] = [0L, 1L, 1000L, i64_max - 1L, i64_max]
  assert_true(taxonomy_rank_path_strict(pos_min, 1L))
  assert_true(taxonomy_rank_path_strict(pos_mid, 10L))
  assert_true(taxonomy_rank_path_strict(pos_max, i64_max))

  // Negative controls: single invalid step at start, interior, or end -> MUST reject
  let neg_start_eq : FixedArray[Int64] = [2L, 2L, 5L, 9L]
  let neg_mid_drop : FixedArray[Int64] = [0L, 5L, 3L, 9L]
  let neg_mid_eq : FixedArray[Int64] = [0L, 5L, 5L, 9L]
  let neg_end_oob : FixedArray[Int64] = [0L, 5L, 10L, 11L]
  let neg_start_neg : FixedArray[Int64] = [-1L, 2L, 5L]
  let neg_cycle : FixedArray[Int64] = [1L, 3L, 7L, 1L]
  assert_false(taxonomy_rank_path_strict(neg_start_eq, 10L))
  assert_false(taxonomy_rank_path_strict(neg_mid_drop, 10L))
  assert_false(taxonomy_rank_path_strict(neg_mid_eq, 10L))
  assert_false(taxonomy_rank_path_strict(neg_end_oob, 10L))
  assert_false(taxonomy_rank_path_strict(neg_start_neg, 10L))
  assert_false(taxonomy_rank_path_strict(neg_cycle, 10L))
}

///|
test "bidirectional_witness_supersede_chain_path_strict" {
  // Positive witnesses: every adjacent step satisfies supersede_chain_step -> MUST accept (kills unconditional false)
  let pos_min : FixedArray[Int64] = [0L, 1L]
  let pos_chain : FixedArray[Int64] = [0L, 10L, 42L, 99L]
  let pos_max : FixedArray[Int64] = [0L, 596L, 602L, i64_max - 1L, i64_max]
  assert_true(supersede_chain_path_strict(pos_min))
  assert_true(supersede_chain_path_strict(pos_chain))
  assert_true(supersede_chain_path_strict(pos_max))

  // Negative controls: single invalid step at start, interior, or end -> MUST reject
  let neg_start_eq : FixedArray[Int64] = [4L, 4L, 9L]
  let neg_mid_drop : FixedArray[Int64] = [1L, 8L, 7L, 10L]
  let neg_mid_eq : FixedArray[Int64] = [1L, 8L, 8L, 10L]
  let neg_end_drop : FixedArray[Int64] = [1L, 8L, 10L, 9L]
  let neg_interior_neg : FixedArray[Int64] = [0L, -1L, 5L]
  let neg_cycle : FixedArray[Int64] = [2L, 5L, 9L, 2L]
  assert_false(supersede_chain_path_strict(neg_start_eq))
  assert_false(supersede_chain_path_strict(neg_mid_drop))
  assert_false(supersede_chain_path_strict(neg_mid_eq))
  assert_false(supersede_chain_path_strict(neg_end_drop))
  assert_false(supersede_chain_path_strict(neg_interior_neg))
  assert_false(supersede_chain_path_strict(neg_cycle))
}

///|
test "r2c_formal_spec_lemmas_match_production_step_guards" {
  // Fable N7: Verify proof-only specification lemmas agree identically with step-wise
  // composition of their production step guards (`admit_taxonomy_rank_step`, `supersede_chain_step`).
  let rank_triples : Array[(Int64, Int64, Int64, Int64)] = [
    (0L, 1L, 2L, 2L),
    (0L, 5L, 10L, 10L),
    (1L, 1L, 2L, 10L),
    (0L, 5L, 4L, 10L),
    (-1L, 1L, 2L, 10L),
    (0L, 1L, 11L, 10L),
    (0L, 1L, 2L, 0L),
    (0L, i64_max - 1L, i64_max, i64_max),
  ]
  for t in rank_triples {
    let (r0, r1, r2, bound) = t
    let step_ok = admit_taxonomy_rank_step(r0, r1, bound) &&
      admit_taxonomy_rank_step(r1, r2, bound)
    assert_eq(taxonomy_rank_chain_strict(r0, r1, r2, bound), step_ok)
    let path : FixedArray[Int64] = [r0, r1, r2]
    assert_eq(taxonomy_rank_path_strict(path, bound), step_ok)
    if step_ok {
      assert_true(admit_taxonomy_rank_step(r0, r2, bound))
      assert_false(admit_taxonomy_rank_step(r2, r0, bound))
    }
  }

  let seq_triples : Array[(Int64, Int64, Int64)] = [
    (0L, 1L, 2L),
    (10L, 596L, 602L),
    (5L, 5L, 6L),
    (1L, 9L, 8L),
    (-1L, 1L, 2L),
    (0L, i64_max - 1L, i64_max),
  ]
  for s in seq_triples {
    let (s0, s1, s2) = s
    let step_ok = supersede_chain_step(s0, s1) && supersede_chain_step(s1, s2)
    assert_eq(supersede_chain_strict(s0, s1, s2), step_ok)
    let path : FixedArray[Int64] = [s0, s1, s2]
    assert_eq(supersede_chain_path_strict(path), step_ok)
    if step_ok {
      assert_true(supersede_chain_step(s0, s2))
      assert_false(supersede_chain_step(s2, s0))
    }
  }
}
