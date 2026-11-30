///|
/// Exhaustive boundary, security-regression, and overflow whitebox tests for all
/// Dreamscape v0.3.0 multi-tenant `moon prove` kernels in `multitenant_prove.mbt`.

let mt_i64_max : Int64 = 9223372036854775807L
let mt_i64_min : Int64 = -9223372036854775807L - 1L
let mt_i32_max : Int = 2147483647
let mt_i32_min : Int = -2147483647 - 1

///|
fn ascii_codes(s : String) -> FixedArray[Int] {
  let n = s.length()
  let out : FixedArray[Int] = FixedArray::make(n, 0)
  for i = 0; i < n; i = i + 1 {
    out[i] = s.code_unit_at(i).to_int()
  }
  out
}

///|
test "mt_kernel_01_mask_and_namespace_attenuation" {
  // Valid 13-bit coordinator -> reader seat mask attenuation
  let parent_mask : FixedArray[Int] = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0]
  let child_reader : FixedArray[Int] = [1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  let child_escalated : FixedArray[Int] = [1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 1, 0, 0]
  let child_corrupt : FixedArray[Int] = [1, 2, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  assert_true(mask_attenuates(parent_mask, child_reader, 13))
  assert_true(mask_attenuates(parent_mask, parent_mask, 13))
  assert_false(mask_attenuates(parent_mask, child_escalated, 13))
  assert_false(mask_attenuates(parent_mask, child_corrupt, 13))
  assert_false(mask_attenuates(parent_mask, child_reader, 12))
  assert_false(mask_attenuates(parent_mask, child_reader, 0))
  assert_false(mask_attenuates(parent_mask, child_reader, 65))

  // 64-bit max width boundary accepted; 65-bit rejected
  let w64_p : FixedArray[Int] = FixedArray::make(64, 1)
  let w64_c : FixedArray[Int] = FixedArray::make(64, 0)
  w64_c[63] = 1
  assert_true(mask_attenuates(w64_p, w64_c, 64))
  let w65 : FixedArray[Int] = FixedArray::make(65, 1)
  assert_false(mask_attenuates(w65, w65, 65))

  // Namespace attenuation: exact match and segment-boundary narrowing
  let ns_tenant = ascii_codes("tenant:pfm")
  let ns_ws = ascii_codes("tenant:pfm/ws-k15")
  let ns_confusion = ascii_codes("tenant:pfm2")
  let ns_trailing = ascii_codes("tenant:pfm/")
  let ns_space = ascii_codes("tenant:pfm /ws")
  let ns_empty : FixedArray[Int] = []
  assert_true(namespace_attenuates(ns_tenant, ns_tenant))
  assert_true(namespace_attenuates(ns_tenant, ns_ws))
  // Prefix-confusion attack MUST be rejected (`tenant:pfm` cannot admit `tenant:pfm2`)
  assert_false(namespace_attenuates(ns_tenant, ns_confusion))
  // Trailing slash, empty, whitespace, and >128 bytes rejected
  assert_false(namespace_attenuates(ns_tenant, ns_trailing))
  assert_false(namespace_attenuates(ns_trailing, ns_ws))
  assert_false(namespace_attenuates(ns_tenant, ns_space))
  assert_false(namespace_attenuates(ns_empty, ns_tenant))
  let ns_128 : FixedArray[Int] = FixedArray::make(128, 97)
  let ns_129 : FixedArray[Int] = FixedArray::make(129, 97)
  assert_true(namespace_attenuates(ns_128, ns_128))
  assert_false(namespace_attenuates(ns_128, ns_129))
  assert_false(namespace_attenuates(ns_129, ns_129))
}

///|
test "mt_kernel_01_capability_attenuates_and_non_escalation" {
  let parent_mask : FixedArray[Int] = [1, 1, 1, 1, 1, 1, 0, 0, 0, 1, 0, 0, 0]
  let seat_mask : FixedArray[Int] = [1, 1, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  let escalated_mask : FixedArray[Int] = [1, 1, 0, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0]
  let parent_ns = ascii_codes("tenant:pfm")
  let child_ns = ascii_codes("tenant:pfm/pfm-muse")
  let confused_ns = ascii_codes("tenant:pfm2")

  // Valid Coordinator CA (role=3, pathLen=0) -> SessionLeaf (role=4, pathLen=0)
  assert_true(
    capability_attenuates(
      true, parent_mask, seat_mask, 13, parent_ns, child_ns, 1, 1, 7L, 7L, -1L,
      42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L, 4096L,
      1024L, 3600000L, 600000L,
    ),
  )

  // Explicit verified-signature premise: false ALWAYS rejects
  assert_false(
    capability_attenuates(
      false, parent_mask, seat_mask, 13, parent_ns, child_ns, 1, 1, 7L, 7L, -1L,
      42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L, 4096L,
      1024L, 3600000L, 600000L,
    ),
  )

  // Broader mask rejected
  assert_false(
    capability_attenuates(
      true, parent_mask, escalated_mask, 13, parent_ns, child_ns, 1, 1, 7L, 7L,
      -1L, 42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L,
      4096L, 1024L, 3600000L, 600000L,
    ),
  )

  // Broader namespace (prefix confusion) rejected
  assert_false(
    capability_attenuates(
      true, parent_mask, seat_mask, 13, parent_ns, confused_ns, 1, 1, 7L, 7L,
      -1L, 42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L,
      4096L, 1024L, 3600000L, 600000L,
    ),
  )

  // Cross-tenant selector escalation & tenant wildcard on Tenant/Coordinator/Leaf rejected
  assert_false(
    capability_attenuates(
      true, parent_mask, seat_mask, 13, parent_ns, child_ns, 1, 1, 7L, 8L, -1L,
      42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L, 4096L,
      1024L, 3600000L, 600000L,
    ),
  )
  assert_false(
    capability_attenuates(
      true, parent_mask, seat_mask, 13, parent_ns, child_ns, 1, 1, -1L, -1L,
      -1L, 42L, 1, 2, 2, 1, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L,
      4096L, 1024L, 3600000L, 600000L,
    ),
  )

  // pathLen=0 CA cannot issue another CA (role 2 -> 3 requires parent_path_len > child_path_len)
  assert_false(
    capability_attenuates(
      true, parent_mask, seat_mask, 13, parent_ns, child_ns, 1, 1, 7L, 7L, -1L,
      42L, 2, 3, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L, 4096L,
      1024L, 3600000L, 600000L,
    ),
  )

  // Validity window & quota escalation rejected
  assert_false(
    capability_attenuates(
      true, parent_mask, seat_mask, 13, parent_ns, child_ns, 1, 1, 7L, 7L, -1L,
      42L, 3, 4, 0, 0, 1000L, 5000L, 999L, 4000L, 67108864L, 33554432L, 4096L,
      1024L, 3600000L, 600000L,
    ),
  )
  assert_false(
    capability_attenuates(
      true, parent_mask, seat_mask, 13, parent_ns, child_ns, 1, 1, 7L, 7L, -1L,
      42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 67108865L, 4096L,
      1024L, 3600000L, 600000L,
    ),
  )

  // Corollary: operation allowed iff child attenuated & op_bit held by child (hence parent)
  assert_eq(
    capability_child_cannot_exceed_parent(
      true, parent_mask, seat_mask, 13, 3, parent_ns, child_ns, 1, 1, 7L, 7L,
      -1L, 42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L,
      4096L, 1024L, 3600000L, 600000L,
    ),
    (true, true),
  )
  assert_eq(
    capability_child_cannot_exceed_parent(
      true, parent_mask, seat_mask, 13, 6, parent_ns, child_ns, 1, 1, 7L, 7L,
      -1L, 42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L, 33554432L,
      4096L, 1024L, 3600000L, 600000L,
    ),
    (true, false),
  )
  assert_eq(
    capability_child_cannot_exceed_parent(
      true, parent_mask, escalated_mask, 13, 6, parent_ns, child_ns, 1, 1, 7L,
      7L, -1L, 42L, 3, 4, 0, 0, 1000L, 5000L, 1200L, 4000L, 67108864L,
      33554432L, 4096L, 1024L, 3600000L, 600000L,
    ),
    (false, false),
  )
}

///|
test "mt_kernel_02_quota_reserve_both_ceilings_and_overflow" {
  // Exact boundary admissions against tighter tenant or session ceiling
  assert_eq(quota_reserve(20L, 100L, 10L, 50L, 40L), (true, 60L, 50L))
  assert_eq(quota_reserve(80L, 100L, 10L, 50L, 20L), (true, 100L, 30L))
  assert_eq(quota_reserve(0L, 0L, 0L, 0L, 0L), (true, 0L, 0L))

  // Off-by-one refusals preserve BOTH counters
  assert_eq(quota_reserve(20L, 100L, 10L, 50L, 41L), (false, 20L, 10L))
  assert_eq(quota_reserve(80L, 100L, 10L, 50L, 21L), (false, 80L, 10L))

  // Int64::max overflow traps (naive addition would wrap)
  assert_eq(
    quota_reserve(mt_i64_max - 5L, mt_i64_max, 0L, mt_i64_max, 5L),
    (true, mt_i64_max, 5L),
  )
  assert_eq(
    quota_reserve(mt_i64_max - 5L, mt_i64_max, 0L, mt_i64_max, 6L),
    (false, mt_i64_max - 5L, 0L),
  )
  assert_eq(
    quota_reserve(1L, mt_i64_max, 1L, mt_i64_max, mt_i64_max),
    (false, 1L, 1L),
  )

  // Invalid / negative / already-over-ceiling inputs preserve both counters
  assert_eq(quota_reserve(-1L, 100L, 0L, 50L, 1L), (false, -1L, 0L))
  assert_eq(quota_reserve(10L, 100L, 0L, 50L, -1L), (false, 10L, 0L))
  assert_eq(quota_reserve(101L, 100L, 0L, 50L, 0L), (false, 101L, 0L))
  assert_eq(quota_reserve(10L, 100L, 51L, 50L, 0L), (false, 10L, 51L))
  assert_eq(
    quota_reserve(mt_i64_min, mt_i64_max, mt_i64_min, mt_i64_max, 1L),
    (false, mt_i64_min, mt_i64_min),
  )
}

///|
test "mt_kernel_03_epoch_advance_and_current_at_publish" {
  // Normal contiguous advance and stale/future rejection
  assert_eq(epoch_advance(0L, 0L, 10L), (true, 1L))
  assert_eq(epoch_advance(9L, 9L, 10L), (true, 10L))
  assert_eq(epoch_advance(10L, 10L, 10L), (false, 10L))
  assert_eq(epoch_advance(0L, 1L, 10L), (false, 1L))
  assert_eq(epoch_advance(2L, 1L, 10L), (false, 1L))

  // Int64::max boundary: advances to max, then fails closed without wrap
  assert_eq(
    epoch_advance(mt_i64_max - 1L, mt_i64_max - 1L, mt_i64_max),
    (true, mt_i64_max),
  )
  assert_eq(
    epoch_advance(mt_i64_max, mt_i64_max, mt_i64_max),
    (false, mt_i64_max),
  )
  assert_eq(epoch_advance(-1L, 0L, 10L), (false, 0L))
  assert_eq(epoch_advance(0L, 0L, 0L), (false, 0L))
  assert_eq(epoch_advance(11L, 11L, 10L), (false, 11L))

  // current_at_publish: exact match across all 5 revisions + high-water + not_revoked
  assert_true(
    current_at_publish(1L, 1L, 0L, 0L, 4L, 4L, 4L, 2L, 2L, 9L, 9L, true),
  )
  assert_true(
    current_at_publish(1L, 1L, 0L, 0L, 5L, 5L, 4L, 2L, 2L, 9L, 9L, true),
  )
  // Any single stale epoch, rollback below high-water, revocation, or negative rejects
  assert_false(
    current_at_publish(0L, 1L, 0L, 0L, 4L, 4L, 4L, 2L, 2L, 9L, 9L, true),
  )
  assert_false(
    current_at_publish(1L, 1L, 0L, 1L, 4L, 4L, 4L, 2L, 2L, 9L, 9L, true),
  )
  assert_false(
    current_at_publish(1L, 1L, 0L, 0L, 3L, 4L, 4L, 2L, 2L, 9L, 9L, true),
  )
  assert_false(
    current_at_publish(1L, 1L, 0L, 0L, 3L, 3L, 4L, 2L, 2L, 9L, 9L, true),
  )
  assert_false(
    current_at_publish(1L, 1L, 0L, 0L, 4L, 4L, 4L, 1L, 2L, 9L, 9L, true),
  )
  assert_false(
    current_at_publish(1L, 1L, 0L, 0L, 4L, 4L, 4L, 2L, 2L, 8L, 9L, true),
  )
  assert_false(
    current_at_publish(1L, 1L, 0L, 0L, 4L, 4L, 4L, 2L, 2L, 9L, 9L, false),
  )
  assert_false(
    current_at_publish(-1L, -1L, 0L, 0L, 4L, 4L, 4L, 2L, 2L, 9L, 9L, true),
  )

  // Corollary: advancing holder epoch unconditionally fences prior holder publication
  assert_eq(
    epoch_advance_fences_prior_publish(1L, 0L, 10L, 4L, 4L, 2L, 9L),
    (true, false),
  )
  assert_eq(
    epoch_advance_fences_prior_publish(
      1L, mt_i64_max, mt_i64_max, 4L, 4L, 2L, 9L,
    ),
    (false, false),
  )
}

///|
test "mt_kernel_04_lease_admit_exit_precedence_and_boundaries" {
  // Valid admission increments turns by 1 and tokens by req_tokens with exit 0
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 3L, 5L, 5L, 7L, 7L, 1000L, 1999L, 1000L, 0, 10,
      100L, 500L, 400L,
    ),
    (true, 0, 1, 500L),
  )

  // DMT-018 precedence: auth failure ALWAYS returns exit 3 even when lease is also expired
  assert_eq(
    lease_admit(
      false, 1L, 9L, 2L, 9L, 3L, 9L, 5L, 6L, 7L, 8L, 1000L, 5000L, 1000L, 10,
      10, 500L, 500L, 999L,
    ),
    (false, 3, 10, 500L),
  )

  // Exact expiry boundary (now - issued == ttl) returns exit 5 with zero mutation
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 3L, 5L, 5L, 7L, 7L, 1000L, 2000L, 1000L, 4, 10,
      100L, 500L, 50L,
    ),
    (false, 5, 4, 100L),
  )

  // Mismatched tenant / workspace / leaf / fence / rev each return exit 5 with zero mutation
  assert_eq(
    lease_admit(
      true, 1L, 2L, 2L, 2L, 3L, 3L, 5L, 5L, 7L, 7L, 1000L, 1500L, 1000L, 4, 10,
      100L, 500L, 50L,
    ),
    (false, 5, 4, 100L),
  )
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 9L, 3L, 3L, 5L, 5L, 7L, 7L, 1000L, 1500L, 1000L, 4, 10,
      100L, 500L, 50L,
    ),
    (false, 5, 4, 100L),
  )
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 9L, 5L, 5L, 7L, 7L, 1000L, 1500L, 1000L, 4, 10,
      100L, 500L, 50L,
    ),
    (false, 5, 4, 100L),
  )
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 3L, 5L, 6L, 7L, 7L, 1000L, 1500L, 1000L, 4, 10,
      100L, 500L, 50L,
    ),
    (false, 5, 4, 100L),
  )
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 3L, 5L, 5L, 7L, 8L, 1000L, 1500L, 1000L, 4, 10,
      100L, 500L, 50L,
    ),
    (false, 5, 4, 100L),
  )

  // Turn ceiling (including i32_max) and token ceiling (including i64_max overflow trap)
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 3L, 5L, 5L, 7L, 7L, 1000L, 1500L, 1000L,
      mt_i32_max, mt_i32_max, 100L, 500L, 50L,
    ),
    (false, 5, mt_i32_max, 100L),
  )
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 3L, 5L, 5L, 7L, 7L, 1000L, 1500L, 1000L, 1, 10,
      mt_i64_max - 5L, mt_i64_max, 6L,
    ),
    (false, 5, 1, mt_i64_max - 5L),
  )
  assert_eq(
    lease_admit(
      true, 1L, 1L, 2L, 2L, 3L, 3L, 5L, 5L, 7L, 7L, 1000L, 1500L, 1000L, 1, 10,
      mt_i64_max - 5L, mt_i64_max, 5L,
    ),
    (true, 0, 2, mt_i64_max),
  )
}

///|
test "mt_kernel_05_consume_once_and_replay_refusal" {
  let empty : FixedArray[Int64] = []
  let (ok1, c1, p1, ids1) = consume_once(empty, 0, 4, 101L, true, 0L)
  assert_true(ok1)
  assert_eq(c1, 1)
  assert_eq(p1, 1L)
  assert_eq(ids1.length(), 1)
  assert_eq(ids1[0], 101L)

  // Immediate replay of 101L rejected with zero advance
  let (ok_dup1, c_dup1, p_dup1, ids_dup1) = consume_once(
    ids1, c1, 4, 101L, true, p1,
  )
  assert_false(ok_dup1)
  assert_eq(c_dup1, 1)
  assert_eq(p_dup1, 1L)
  assert_eq(ids_dup1.length(), 1)
  assert_eq(ids_dup1[0], 101L)

  // Distinct ID 202L admitted; prior ID 101L preserved and STILL rejected on later replay
  let (ok2, c2, p2, ids2) = consume_once(ids1, c1, 4, 202L, true, p1)
  assert_true(ok2)
  assert_eq(c2, 2)
  assert_eq(p2, 2L)
  assert_eq(ids2[0], 101L)
  assert_eq(ids2[1], 202L)
  let (ok_dup_old, c_dup_old, p_dup_old, _) = consume_once(
    ids2, c2, 4, 101L, true, p2,
  )
  assert_false(ok_dup_old)
  assert_eq(c_dup_old, 2)
  assert_eq(p_dup_old, 2L)

  // Unbound, negative, capacity-full, and i64_max-saturated calls rejected
  let (ok_unbound, _, p_unbound, _) = consume_once(ids2, c2, 4, 303L, false, p2)
  assert_false(ok_unbound)
  assert_eq(p_unbound, 2L)
  let (ok_neg, _, p_neg, _) = consume_once(ids2, c2, 4, -1L, true, p2)
  assert_false(ok_neg)
  assert_eq(p_neg, 2L)
  let (ok_full, _, p_full, _) = consume_once(ids2, c2, 2, 303L, true, p2)
  assert_false(ok_full)
  assert_eq(p_full, 2L)
  let (ok_sat, _, p_sat, _) = consume_once(
    ids2, c2, 4, 303L, true, mt_i64_max,
  )
  assert_false(ok_sat)
  assert_eq(p_sat, mt_i64_max)

  // Two-step replay refusal lemma witness
  assert_eq(consume_once_rejects_replay(empty, 0, 4, 999L, true, 10L), (true, false, 11L, 11L))
  assert_eq(consume_once_rejects_replay(ids2, c2, 4, 101L, true, 10L), (false, false, 10L, 10L))
}

///|
test "mt_kernel_06_publish_generation_atomic_pointer_and_failures" {
  // Bootstrap 0 -> 1 and graph ingest 1 -> 2
  assert_eq(
    publish_generation(0L, 1L, true, true, true, true, true),
    (true, 1L),
  )
  assert_eq(
    publish_generation(1L, 2L, true, true, true, true, true),
    (true, 2L),
  )
  assert_eq(
    publish_generation(mt_i64_max - 1L, mt_i64_max, true, true, true, true, true),
    (true, mt_i64_max),
  )

  // Each failed readiness/guard/approval gate preserves active_gen
  assert_eq(
    publish_generation(1L, 2L, false, true, true, true, true),
    (false, 1L),
  )
  assert_eq(
    publish_generation(1L, 2L, true, false, true, true, true),
    (false, 1L),
  )
  assert_eq(
    publish_generation(1L, 2L, true, true, false, true, true),
    (false, 1L),
  )
  assert_eq(
    publish_generation(1L, 2L, true, true, true, false, true),
    (false, 1L),
  )
  assert_eq(
    publish_generation(1L, 2L, true, true, true, true, false),
    (false, 1L),
  )

  // Non-contiguous candidate, replay candidate, negative active_gen, and i64_max saturation
  assert_eq(
    publish_generation(1L, 3L, true, true, true, true, true),
    (false, 1L),
  )
  assert_eq(
    publish_generation(1L, 1L, true, true, true, true, true),
    (false, 1L),
  )
  assert_eq(
    publish_generation(-1L, 0L, true, true, true, true, true),
    (false, -1L),
  )
  assert_eq(
    publish_generation(mt_i64_max, mt_i64_max, true, true, true, true, true),
    (false, mt_i64_max),
  )
}

///|
test "mt_kernel_07_validate_frame_length_wire_negotiation" {
  // Supported versions (v1, v2) with bounded nonzero frame lengths
  assert_true(validate_frame_length(true, 1, 65536, 1))
  assert_true(validate_frame_length(true, 1, 65536, 65536))
  assert_true(validate_frame_length(true, 2, 1048576, 1048576))
  assert_true(validate_frame_length(true, 2, 1, 1))

  // Unnegotiated connection rejected before decoding
  assert_false(validate_frame_length(false, 1, 65536, 64))
  assert_false(validate_frame_length(false, 2, 1048576, 64))

  // Unsupported versions rejected
  assert_false(validate_frame_length(true, 0, 65536, 64))
  assert_false(validate_frame_length(true, 3, 65536, 64))
  assert_false(validate_frame_length(true, -1, 65536, 64))

  // Zero, negative, over-negotiated-max, and over-hard-ceiling frames rejected
  assert_false(validate_frame_length(true, 1, 65536, 0))
  assert_false(validate_frame_length(true, 1, 65536, -1))
  assert_false(validate_frame_length(true, 1, 65536, 65537))
  assert_false(validate_frame_length(true, 2, 1048576, 1048577))
  assert_false(validate_frame_length(true, 2, 1048577, 1048576))
  assert_false(validate_frame_length(true, 2, 0, 1))
  assert_false(validate_frame_length(true, 2, mt_i32_max, 1))
  assert_false(validate_frame_length(true, 2, 1048576, mt_i32_min))
}
