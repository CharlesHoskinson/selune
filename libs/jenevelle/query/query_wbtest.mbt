///|
/// Comprehensive white-box tests for `hoskinson/jenevelle/query` covering
/// ALL 8 requirements (`SWB2-016`..`SWB2-023`) and ALL 16 OpenSpec scenarios
/// across `native`, `js`, and `wasm-gc`.

///|
fn make_key(
  partition : String,
  schema : String,
  decoder_version : Int,
  segments : Array[KeySegment],
) -> QueryKey {
  QueryKey::new(partition~, schema~, decoder_version~, segments)
}

///|
fn extract_flight_token(
  effects : Array[QueryEffect[Int]],
) -> (QueryKey, Int, Int)? {
  for eff in effects {
    match eff {
      StartFlight(key~, entry_gen~, flight_id~, ..) =>
        return Some((key, entry_gen, flight_id))
      _ => ()
    }
  }
  None
}

///|
fn count_start_flights(effects : Array[QueryEffect[Int]]) -> Int {
  let mut c = 0
  for eff in effects {
    match eff {
      StartFlight(..) => c += 1
      _ => ()
    }
  }
  c
}

///|
fn count_cancel_flights(effects : Array[QueryEffect[Int]]) -> Int {
  let mut c = 0
  for eff in effects {
    match eff {
      CancelFlight(..) => c += 1
      _ => ()
    }
  }
  c
}

///|
test "SWB2-016 lexical string comparator uses UTF-16 code units instead of RC1 shortlex" {
  // Under RC1 shortlex, "b" < "ab" because len("b") < len("ab").
  // Under explicit UTF-16 lexical order, "ab" < "b" because 'a' (97) < 'b' (98).
  assert_eq(query_lexical_compare("ab", "b"), -1)
  assert_eq(query_lexical_compare("b", "ab"), 1)
  assert_eq(query_lexical_compare("a", "aa"), -1)
  assert_eq(query_lexical_compare("aa", "a"), 1)
  assert_eq(query_lexical_compare("same", "same"), 0)
  assert_eq(query_lexical_compare("", "a"), -1)
  assert_eq(query_lexical_compare("a\u{0000}z", "a\u{0001}a"), -1)
}

///|
test "SWB2-016 canonical identity: map key order invariance, partition and decoder version isolation" {
  let k1 = make_key("acct-1", "users", 1, [
    MapSeg([
      ("z", IntSeg(3)),
      ("ab", StrSeg("first")),
      ("b", BoolSeg(true)),
      (
        "nested",
        ListSeg([
          MapSeg([("y", NullSeg), ("x", IntSeg(1))]),
          StrSeg("tail"),
        ]),
      ),
    ]),
  ])
  let k2 = make_key("acct-1", "users", 1, [
    MapSeg([
      ("b", BoolSeg(true)),
      (
        "nested",
        ListSeg([
          MapSeg([("x", IntSeg(1)), ("y", NullSeg)]),
          StrSeg("tail"),
        ]),
      ),
      ("z", IntSeg(3)),
      ("ab", StrSeg("first")),
    ]),
  ])
  // Equivalent parameters in different map orders share exact canonical identity.
  assert_eq(k1, k2)
  assert_eq(k1.canonical_encoding(), k2.canonical_encoding())
  assert_eq(keys_canonically_equal(k1, k2), true)
  assert_eq(default_key_hash(k1), default_key_hash(k2))
  // MapSeg keys are sorted lexically ("ab" before "b"), not shortlex ("b" before "ab").
  match k1.segments[0] {
    MapSeg(entries) => {
      assert_eq(entries[0].0, "ab")
      assert_eq(entries[1].0, "b")
      assert_eq(entries[2].0, "nested")
      assert_eq(entries[3].0, "z")
    }
    _ => fail("expected MapSeg")
  }
  // Distinct account partition and distinct decoder_version stay isolated.
  let k_acct2 = make_key("acct-2", "users", 1, k1.segments)
  let k_v2 = make_key("acct-1", "users", 2, k1.segments)
  assert_eq(k1 == k_acct2, false)
  assert_eq(k1 == k_v2, false)
  assert_eq(k1.canonical_encoding() == k_acct2.canonical_encoding(), false)
  assert_eq(k1.canonical_encoding() == k_v2.canonical_encoding(), false)
  // Type discriminants & delimiter injection cannot collide.
  let k_int = make_key("a:b", "c", 1, [IntSeg(1)])
  let k_str = make_key("a", "b:c", 1, [StrSeg("1")])
  assert_eq(k_int.canonical_encoding() == k_str.canonical_encoding(), false)
  // List order is significant.
  let k_list1 = make_key("p", "s", 1, [ListSeg([IntSeg(1), IntSeg(2)])])
  let k_list2 = make_key("p", "s", 1, [ListSeg([IntSeg(2), IntSeg(1)])])
  assert_eq(k_list1 == k_list2, false)
  // Strict validation catches empty schema, negative version, duplicate map keys, excessive depth.
  assert_eq(QueryKey::try_new(partition="p", schema="", []) is Err(_), true)
  assert_eq(
    QueryKey::try_new(partition="p", schema="s", decoder_version=-1, []) is Err(_),
    true,
  )
  assert_eq(
    QueryKey::try_new(partition="p", schema="s", [
      MapSeg([("dup", IntSeg(1)), ("dup", IntSeg(2))]),
    ]) is Err(_),
    true,
  )
  assert_eq(
    QueryKey::try_new(
      partition="p",
      schema="s",
      [ListSeg([ListSeg([IntSeg(1)])])],
      max_depth=1,
    ) is Err(_),
    true,
  )
  // In cache, k1 and k2 coalesce onto one entry while k_acct2 and k_v2 stay distinct.
  let cache : QueryCache[Int] = QueryCache::new()
  let (_, e1) = cache.observe(k1, ObserverId::new("o1"), now_ms=1).unwrap()
  let (tk1, g1, f1) = extract_flight_token(e1).unwrap()
  assert_eq(tk1, k1)
  let (_, e2) = cache.observe(k2, ObserverId::new("o2"), now_ms=1).unwrap()
  assert_eq(count_start_flights(e2), 0)
  let _ = cache.flight_succeeded(k1, g1, f1, 100, now_ms=2).unwrap()
  // acct-2 and v2 do not reuse acct-1 v1's cached value.
  let (snap_acct2, e_acct2) = cache
    .observe(k_acct2, ObserverId::new("o3"), now_ms=2)
    .unwrap()
  assert_eq(snap_acct2.data, None)
  assert_eq(count_start_flights(e_acct2), 1)
  let (snap_v2, e_v2) = cache
    .observe(k_v2, ObserverId::new("o4"), now_ms=2)
    .unwrap()
  assert_eq(snap_v2.data, None)
  assert_eq(count_start_flights(e_v2), 1)
}

///|
test "SWB2-016 forced hash collision keeps distinct canonical keys, data, and flights separate" {
  // Inject a constant hash function that forces every key into bucket 42.
  let cache : QueryCache[Int] = QueryCache::with_hasher(fn(_) { 42 })
  let k_a = make_key("acct-1", "item", 1, [StrSeg("alpha")])
  let k_b = make_key("acct-1", "item", 1, [StrSeg("beta")])
  let k_c = make_key("acct-2", "item", 1, [StrSeg("alpha")])
  let (_, ea) = cache.observe(k_a, ObserverId::new("o1"), now_ms=1).unwrap()
  let (_, eb) = cache.observe(k_b, ObserverId::new("o2"), now_ms=1).unwrap()
  let (_, ec) = cache.observe(k_c, ObserverId::new("o3"), now_ms=1).unwrap()
  let (_, ga, fa) = extract_flight_token(ea).unwrap()
  let (_, gb, fb) = extract_flight_token(eb).unwrap()
  let (_, gc, fc) = extract_flight_token(ec).unwrap()
  assert_eq(fa != fb && fb != fc && fa != fc, true)
  let _ = cache.flight_succeeded(k_a, ga, fa, 11, now_ms=2).unwrap()
  let _ = cache.flight_succeeded(k_b, gb, fb, 22, now_ms=2).unwrap()
  let _ = cache.flight_succeeded(k_c, gc, fc, 33, now_ms=2).unwrap()
  assert_eq(cache.peek(k_a, now_ms=2).unwrap().data, Some(11))
  assert_eq(cache.peek(k_b, now_ms=2).unwrap().data, Some(22))
  assert_eq(cache.peek(k_c, now_ms=2).unwrap().data, Some(33))
  assert_eq(cache.stats().entry_count, 3)
}

///|
test "SWB2-017 shared observers, prefetch pin retention, waiter survival, and final-owner cancel" {
  let cache : QueryCache[Int] = QueryCache::new()
  let key = make_key("acct-1", "feed", 1, [StrSeg("home")])
  let (_, e1) = cache.observe(key, ObserverId::new("o1"), now_ms=1).unwrap()
  assert_eq(count_start_flights(e1), 1)
  let (_, gen1, fid1) = extract_flight_token(e1).unwrap()
  // Second observer and pinned prefetch coalesce onto the exact same flight.
  let (_, e2) = cache.observe(key, ObserverId::new("o2"), now_ms=1).unwrap()
  assert_eq(count_start_flights(e2), 0)
  let ep = cache.prefetch(key, PinId::new("pin-1"), now_ms=1).unwrap()
  assert_eq(count_start_flights(ep), 0)
  // Detaching both observers keeps the flight alive while pinned.
  let d1 = cache.detach_observer(key, ObserverId::new("o1"), now_ms=2).unwrap()
  assert_eq(count_cancel_flights(d1), 0)
  let d2 = cache.detach_observer(key, ObserverId::new("o2"), now_ms=3).unwrap()
  assert_eq(count_cancel_flights(d2), 0)
  assert_eq(cache.peek(key, now_ms=3).unwrap().active_flight_id, Some(fid1))
  // Cancelling the final owner (prefetch pin) emits exactly one CancelFlight.
  let dp = cache.cancel_prefetch(key, PinId::new("pin-1"), now_ms=4).unwrap()
  assert_eq(dp, [CancelFlight(key~, entry_gen=gen1, flight_id=fid1)])
  assert_eq(cache.peek(key, now_ms=4).unwrap().active_flight_id, None)
  // Late completion of aborted flight is cleanly rejected.
  let late = cache.flight_succeeded(key, gen1, fid1, 999, now_ms=5).unwrap()
  assert_eq(late, [])
  assert_eq(cache.peek(key, now_ms=5).unwrap().data, None)

  // Verify survivor-only observer delivery and waiter survival.
  let k2 = make_key("acct-1", "profile", 1, [IntSeg(7)])
  let (_, s1) = cache.observe(k2, ObserverId::new("a"), now_ms=6).unwrap()
  let (_, g2, f2) = extract_flight_token(s1).unwrap()
  let _ = cache.observe(k2, ObserverId::new("b"), now_ms=6).unwrap()
  let _ = cache.add_waiter(k2, WaiterId::new("w1"), now_ms=6).unwrap()
  let _ = cache.detach_observer(k2, ObserverId::new("a"), now_ms=7).unwrap()
  let notify_effs = cache.flight_succeeded(k2, g2, f2, 42, now_ms=8).unwrap()
  assert_eq(
    notify_effs,
    [NotifyObservers(key=k2, observer_ids=[ObserverId::new("b")], value=Some(42))],
  )
  assert_eq(cache.peek(k2, now_ms=8).unwrap().waiter_count, 0)
}

///|
test "SWB2-017 obsolete completion rejected after invalidation and after eviction-recreation" {
  let cache : QueryCache[Int] = QueryCache::new()
  let opts : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 100,
    gc_time_ms: 10,
  }
  let key = make_key("acct-1", "doc", 1, [IntSeg(1)])
  let (_, e1) = cache
    .observe(key, ObserverId::new("o1"), options=opts, now_ms=1)
    .unwrap()
  let (_, g1, f1) = extract_flight_token(e1).unwrap()
  // Invalidate while flight 1 is in flight -> cancels flight 1 and starts replacement flight 2.
  let inv = cache.invalidate_exact(key, now_ms=2).unwrap()
  assert_eq(count_cancel_flights(inv), 1)
  assert_eq(count_start_flights(inv), 1)
  let (_, g2, f2) = extract_flight_token(inv).unwrap()
  assert_eq(g2 > g1, true)
  assert_eq(f2 > f1, true)
  // Replacement completes first, then obsolete flight 1 completes last.
  let _ = cache.flight_succeeded(key, g2, f2, 200, now_ms=3).unwrap()
  let obsolete = cache.flight_succeeded(key, g1, f1, 100, now_ms=4).unwrap()
  assert_eq(obsolete, [])
  assert_eq(cache.peek(key, now_ms=4).unwrap().data, Some(200))

  // Evict at gcTime, recreate the same canonical key, and replay old (g2, f2).
  let _ = cache.detach_observer(key, ObserverId::new("o1"), now_ms=5).unwrap()
  let removed = cache.collect_garbage(now_ms=15).unwrap()
  assert_eq(removed, [key])
  let (_, e3) = cache
    .observe(key, ObserverId::new("o2"), options=opts, now_ms=16)
    .unwrap()
  let (_, g3, f3) = extract_flight_token(e3).unwrap()
  assert_eq(g3 > g2, true)
  assert_eq(f3 > f2, true)
  // Stale completion from pre-eviction generation cannot touch recreated entry.
  let dup = cache.flight_succeeded(key, g2, f2, 777, now_ms=17).unwrap()
  assert_eq(dup, [])
  assert_eq(cache.peek(key, now_ms=17).unwrap().data, None)
}

///|
test "SWB2-018 staleTime exact boundary, SWR failed refresh preservation, and gcTime idle collection" {
  // Direct pure-Int kernel boundary verification.
  assert_eq(v3_elapsed_for_cache(10, 29, 20), (19, false))
  assert_eq(v3_elapsed_for_cache(10, 30, 20), (20, true))

  let cache : QueryCache[Int] = QueryCache::new()
  let opts : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 20,
    gc_time_ms: 50,
  }
  let key = make_key("acct-1", "metrics", 1, [StrSeg("cpu")])
  let (_, e1) = cache
    .observe(key, ObserverId::new("o1"), options=opts, now_ms=0)
    .unwrap()
  let (_, g1, f1) = extract_flight_token(e1).unwrap()
  let _ = cache.flight_succeeded(key, g1, f1, 55, now_ms=10).unwrap()

  // Strictly before staleTime (tick 29: elapsed = 19 < 20): fresh, zero refresh.
  let (snap29, eff29) = cache.read(key, now_ms=29).unwrap()
  assert_eq(snap29.unwrap().data, Some(55))
  assert_eq(snap29.unwrap().is_stale, false)
  assert_eq(eff29, [])

  // Exactly at staleTime (tick 30: elapsed = 20 >= 20): returns stale data + 1 background refresh.
  let (snap30, eff30) = cache.read(key, now_ms=30).unwrap()
  assert_eq(snap30.unwrap().data, Some(55))
  assert_eq(snap30.unwrap().is_stale, true)
  assert_eq(count_start_flights(eff30), 1)
  let (_, g2, f2) = extract_flight_token(eff30).unwrap()
  // Second read during active refresh emits zero additional flights.
  let (_, eff30_dup) = cache.read(key, now_ms=30).unwrap()
  assert_eq(eff30_dup, [])
  // Failed background refresh preserves last successful value and exposes last_error.
  let _ = cache.flight_failed(key, g2, f2, "503 unavailable", now_ms=35).unwrap()
  let after_fail = cache.peek(key, now_ms=35).unwrap()
  assert_eq(after_fail.data, Some(55))
  assert_eq(after_fail.status, Success)
  assert_eq(after_fail.last_error, Some("503 unavailable"))

  // Clock regression is rejected with typed ClockRegression error.
  assert_eq(
    cache.read(key, now_ms=34),
    Err(ClockRegression(previous_ms=35, received_ms=34)),
  )

  // Idle gcTime collection + reattachment cancellation + expired callback guard.
  let _ = cache.detach_observer(key, ObserverId::new("o1"), now_ms=40).unwrap()
  // Before gcTime (tick 89: elapsed = 49 < 50): entry survives.
  assert_eq(cache.collect_garbage(now_ms=89).unwrap(), [])
  assert_eq(cache.peek(key, now_ms=89) is Some(_), true)
  // Reattach before gcTime cancels the idle deadline.
  let _ = cache
    .observe(key, ObserverId::new("o2"), options=opts, now_ms=89)
    .unwrap()
  assert_eq(cache.collect_garbage(now_ms=100).unwrap(), [])
  assert_eq(cache.peek(key, now_ms=100) is Some(_), true)
  // Detach again at tick 100; at tick 150 (elapsed = 50 >= 50) entry is collected.
  let _ = cache.detach_observer(key, ObserverId::new("o2"), now_ms=100).unwrap()
  assert_eq(cache.collect_garbage(now_ms=149).unwrap(), [])
  assert_eq(cache.collect_garbage(now_ms=150).unwrap(), [key])
  assert_eq(cache.peek(key, now_ms=150), None)
  // Expired callback cannot recreate evicted entry.
  let ghost = cache.flight_succeeded(key, g2, f2, 999, now_ms=155).unwrap()
  assert_eq(ghost, [])
  assert_eq(cache.peek(key, now_ms=155), None)
}

///|
test "SWB2-019 scoped tag, structural prefix, batched deduplication, and exact invalidation" {
  let cache : QueryCache[Int] = QueryCache::new()
  let tag_p1 = QueryTag::new(partition="acct-1", name="todos")
  let tag_p2 = QueryTag::new(partition="acct-2", name="todos")
  let opts_p1 : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 1000,
    tags: [tag_p1],
  }
  let opts_p1_notag : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 1000,
  }
  let opts_p2 : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 1000,
    tags: [tag_p2],
  }
  let k_active = make_key("acct-1", "todos", 1, [
    StrSeg("list"),
    StrSeg("open"),
  ])
  let k_inactive = make_key("acct-1", "todos", 1, [
    StrSeg("list"),
    StrSeg("closed"),
  ])
  let k_adjacent = make_key("acct-1", "todos", 1, [
    StrSeg("list_archived"),
    StrSeg("open"),
  ])
  let k_other_part = make_key("acct-2", "todos", 1, [
    StrSeg("list"),
    StrSeg("open"),
  ])
  let k_other_ver = make_key("acct-1", "todos", 2, [
    StrSeg("list"),
    StrSeg("open"),
  ])

  // Populate all 5 entries as fresh.
  let (_, e_act) = cache
    .observe(k_active, ObserverId::new("o1"), options=opts_p1, now_ms=1)
    .unwrap()
  let (_, g_act, f_act) = extract_flight_token(e_act).unwrap()
  let _ = cache.flight_succeeded(k_active, g_act, f_act, 1, now_ms=2).unwrap()

  let (_, e_inact) = cache
    .observe(k_inactive, ObserverId::new("o_tmp"), options=opts_p1, now_ms=2)
    .unwrap()
  let (_, g_in, f_in) = extract_flight_token(e_inact).unwrap()
  let _ = cache.flight_succeeded(k_inactive, g_in, f_in, 2, now_ms=3).unwrap()
  let _ = cache
    .detach_observer(k_inactive, ObserverId::new("o_tmp"), now_ms=3)
    .unwrap()

  let (_, e_adj) = cache
    .observe(k_adjacent, ObserverId::new("o2"), options=opts_p1_notag, now_ms=3)
    .unwrap()
  let (_, g_adj, f_adj) = extract_flight_token(e_adj).unwrap()
  let _ = cache.flight_succeeded(k_adjacent, g_adj, f_adj, 3, now_ms=4).unwrap()

  let (_, e_p2) = cache
    .observe(k_other_part, ObserverId::new("o3"), options=opts_p2, now_ms=4)
    .unwrap()
  let (_, g_p2, f_p2) = extract_flight_token(e_p2).unwrap()
  let _ = cache.flight_succeeded(k_other_part, g_p2, f_p2, 4, now_ms=5).unwrap()

  let (_, e_v2) = cache
    .observe(k_other_ver, ObserverId::new("o4"), options=opts_p1_notag, now_ms=5)
    .unwrap()
  let (_, g_v2, f_v2) = extract_flight_token(e_v2).unwrap()
  let _ = cache.flight_succeeded(k_other_ver, g_v2, f_v2, 5, now_ms=6).unwrap()

  // Batched invalidation combining tag + structural prefix in ONE turn.
  let prefix = QueryKeyPrefix::new(partition="acct-1", schema="todos", [
    StrSeg("list"),
  ])
  let inv_effs = cache
    .invalidate([Tag(tag_p1), Prefix(prefix)], now_ms=10)
    .unwrap()
  // k_active matched BOTH tag and prefix -> exactly ONE deduplicated StartFlight!
  assert_eq(count_start_flights(inv_effs), 1)
  let (started_key, _, _) = extract_flight_token(inv_effs).unwrap()
  assert_eq(started_key, k_active)
  // Inactive entry became stale without starting a fetch.
  assert_eq(cache.peek(k_inactive, now_ms=10).unwrap().is_stale, true)
  assert_eq(cache.peek(k_inactive, now_ms=10).unwrap().active_flight_id, None)
  // Adjacent textual prefix, other partition, and other decoder version stay fresh!
  assert_eq(cache.peek(k_adjacent, now_ms=10).unwrap().is_stale, false)
  assert_eq(cache.peek(k_other_part, now_ms=10).unwrap().is_stale, false)
  assert_eq(cache.peek(k_other_ver, now_ms=10).unwrap().is_stale, false)

  // Scenario: Exact match between two keys sharing one prefix in one partition.
  let kx1 = make_key("acct-1", "users", 1, [StrSeg("org"), IntSeg(1)])
  let kx2 = make_key("acct-1", "users", 1, [StrSeg("org"), IntSeg(2)])
  let (_, ex1) = cache
    .observe(kx1, ObserverId::new("ox1"), options=opts_p1_notag, now_ms=11)
    .unwrap()
  let (_, gx1, fx1) = extract_flight_token(ex1).unwrap()
  let _ = cache.flight_succeeded(kx1, gx1, fx1, 10, now_ms=12).unwrap()
  let (_, ex2) = cache
    .observe(kx2, ObserverId::new("ox2"), options=opts_p1_notag, now_ms=12)
    .unwrap()
  let (_, gx2, fx2) = extract_flight_token(ex2).unwrap()
  let _ = cache.flight_succeeded(kx2, gx2, fx2, 20, now_ms=13).unwrap()
  let exact_effs = cache.invalidate_exact(kx1, now_ms=14).unwrap()
  assert_eq(count_start_flights(exact_effs), 1)
  assert_eq(extract_flight_token(exact_effs).unwrap().0, kx1)
  assert_eq(cache.peek(kx1, now_ms=14).unwrap().is_stale, true)
  assert_eq(cache.peek(kx2, now_ms=14).unwrap().is_stale, false)
}

///|
test "SWB2-020 overlapping optimistic patches serialize, rollback in both orders, and survive refetch race" {
  let cache : QueryCache[Int] = QueryCache::new()
  let opts : QueryOptions = { ..QueryOptions::default(), stale_time_ms: 1000 }
  let key = make_key("acct-1", "counter", 1, [StrSeg("c1")])
  let key_other = make_key("acct-1", "counter", 1, [StrSeg("c2")])
  let (_, e0) = cache
    .observe(key, ObserverId::new("o1"), options=opts, now_ms=1)
    .unwrap()
  let (_, g0, f0) = extract_flight_token(e0).unwrap()
  let _ = cache.flight_succeeded(key, g0, f0, 10, now_ms=2).unwrap()

  // Enqueue M1 (+1) and M2 (*2) on overlapping key, plus M3 on disjoint key_other.
  let (m1, em1) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v + 1 })],
      tag="inc",
      now_ms=3,
    )
    .unwrap()
  assert_eq(cache.peek(key, now_ms=3).unwrap().data, Some(11))
  assert_eq(
    em1.contains(DispatchMutation(mutation_id=m1, affected_keys=[key], tag="inc")),
    true,
  )

  let (m2, em2) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v * 2 })],
      tag="dbl",
      now_ms=4,
    )
    .unwrap()
  // Both patches visible in issue order: (10 + 1) * 2 = 22.
  assert_eq(cache.peek(key, now_ms=4).unwrap().data, Some(22))
  // M2 is serialized (queued) behind overlapping M1 -> NOT dispatched yet!
  assert_eq(
    em2.contains(DispatchMutation(mutation_id=m2, affected_keys=[key], tag="dbl")),
    false,
  )

  // Disjoint mutation M3 on key_other dispatches immediately without waiting on M1.
  let (m3, em3) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::set_value(key_other, 50)],
      tag="other",
      now_ms=4,
    )
    .unwrap()
  assert_eq(
    em3.contains(
      DispatchMutation(mutation_id=m3, affected_keys=[key_other], tag="other"),
    ),
    true,
  )
  let _ = cache
    .settle_mutation_success(m3, [(key_other, 50, 4)], now_ms=4)
    .unwrap()

  // Fail M1: ONLY M1 is removed, M2 stays visible over confirmed base 10 -> 10 * 2 = 20, and M2 dispatches!
  let fail_m1 = cache.settle_mutation_failure(m1, "conflict", now_ms=5).unwrap()
  assert_eq(cache.peek(key, now_ms=5).unwrap().data, Some(20))
  assert_eq(cache.peek(key, now_ms=5).unwrap().confirmed_base, Some(10))
  assert_eq(
    fail_m1.contains(
      DispatchMutation(mutation_id=m2, affected_keys=[key], tag="dbl"),
    ),
    true,
  )

  // Settle M2 successfully with server value 21 -> base and visible both become 21.
  let _ = cache.settle_mutation_success(m2, [(key, 21, 8)], now_ms=6).unwrap()
  assert_eq(cache.peek(key, now_ms=6).unwrap().data, Some(21))
  assert_eq(cache.peek(key, now_ms=6).unwrap().confirmed_base, Some(21))

  // Late callback from M1 cannot overwrite accepted base 21.
  let late_m1 = cache
    .settle_mutation_success(m1, [(key, 11, 8)], now_ms=7)
    .unwrap()
  assert_eq(late_m1, [])
  assert_eq(cache.peek(key, now_ms=7).unwrap().data, Some(21))

  // Reverse failure order: M4 (+1) succeeds with 22, M5 (*2) fails -> settles at 22.
  let (m4, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v + 1 })],
      tag="inc2",
      now_ms=8,
    )
    .unwrap()
  let (m5, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v * 2 })],
      tag="dbl2",
      now_ms=9,
    )
    .unwrap()
  assert_eq(cache.peek(key, now_ms=9).unwrap().data, Some(44))
  let ok_m4 = cache
    .settle_mutation_success(m4, [(key, 22, 8)], now_ms=10)
    .unwrap()
  assert_eq(
    ok_m4.contains(
      DispatchMutation(mutation_id=m5, affected_keys=[key], tag="dbl2"),
    ),
    true,
  )
  assert_eq(cache.peek(key, now_ms=10).unwrap().data, Some(44))
  let _ = cache.settle_mutation_failure(m5, "500", now_ms=11).unwrap()
  assert_eq(cache.peek(key, now_ms=11).unwrap().data, Some(22))

  // Scenario: Refetch race while optimistic patch is pending + multi-key atomic patch.
  let k_race = make_key("acct-1", "item", 1, [IntSeg(9)])
  let k_list = make_key("acct-1", "list", 1, [StrSeg("all")])
  let (_, er) = cache
    .observe(k_race, ObserverId::new("or"), options=opts, now_ms=12)
    .unwrap()
  let (_, gr, fr) = extract_flight_token(er).unwrap()
  // Start multi-key optimistic patch while refetch (gr, fr) is in flight!
  let (m_multi, _) = cache
    .begin_optimistic_mutation(
      [
        OptimisticKeyPatch::map_value(k_race, fn(v) { v + 5 }),
        OptimisticKeyPatch::set_value(k_list, 1),
      ],
      tag="multi",
      now_ms=13,
    )
    .unwrap()
  assert_eq(cache.peek(k_list, now_ms=13).unwrap().data, Some(1))
  // Query refetch completes with base 30 while m_multi is still pending -> reapplied -> 35!
  let _ = cache.flight_succeeded(k_race, gr, fr, 30, now_ms=14).unwrap()
  assert_eq(cache.peek(k_race, now_ms=14).unwrap().confirmed_base, Some(30))
  assert_eq(cache.peek(k_race, now_ms=14).unwrap().data, Some(35))
  // Rollback multi-key mutation restores both keys atomically.
  let _ = cache.settle_mutation_failure(m_multi, "abort", now_ms=15).unwrap()
  assert_eq(cache.peek(k_race, now_ms=15).unwrap().data, Some(30))
  assert_eq(cache.peek(k_list, now_ms=15).unwrap().data, None)
}

///|
test "SWB2-021 dependent query gating, deterministic cycle rejection, rebinding, and cursor pagination" {
  let cache : QueryCache[Int] = QueryCache::new()
  let k_parent = make_key("acct-1", "session", 1, [StrSeg("me")])
  let k_child = make_key("acct-1", "orders", 1, [StrSeg("by-session")])
  let k_a = make_key("acct-1", "node", 1, [StrSeg("A")])
  let k_b = make_key("acct-1", "node", 1, [StrSeg("B")])
  let k_c = make_key("acct-1", "node", 1, [StrSeg("C")])

  // Register valid dependency child -> [parent].
  assert_eq(cache.register_dependencies(k_child, [k_parent]), Ok(()))
  // Observing child while parent is unresolved schedules ZERO I/O.
  let (_, child_effs) = cache
    .observe(k_child, ObserverId::new("o-child"), now_ms=1)
    .unwrap()
  assert_eq(count_start_flights(child_effs), 0)

  // Registering a cycle returns Err(CycleDetected(chain)) with zero I/O and leaves graph intact.
  assert_eq(cache.register_dependencies(k_a, [k_b]), Ok(()))
  assert_eq(cache.register_dependencies(k_b, [k_c]), Ok(()))
  match cache.register_dependencies(k_c, [k_a]) {
    Err(CycleDetected(chain)) => {
      assert_eq(chain.length() >= 4, true)
      assert_eq(chain[0], k_c)
      assert_eq(chain[chain.length() - 1], k_c)
    }
    _ => fail("expected CycleDetected")
  }
  // Self-cycle rejected immediately.
  assert_eq(
    cache.register_dependencies(k_a, [k_a]),
    Err(CycleDetected([k_a, k_a])),
  )
  assert_eq(cache.stats().active_flight_count, 0)

  // Resolving parent wakes observed child automatically!
  let (_, pe) = cache
    .observe(k_parent, ObserverId::new("o-parent"), now_ms=2)
    .unwrap()
  let (_, gp, fp) = extract_flight_token(pe).unwrap()
  let wake_effs = cache.flight_succeeded(k_parent, gp, fp, 7, now_ms=3).unwrap()
  assert_eq(count_start_flights(wake_effs), 1)
  let (woken_key, gc1, fc1) = extract_flight_token(wake_effs).unwrap()
  assert_eq(woken_key, k_child)

  // Rebind observer to a new dependent key while old child flight is in flight.
  let k_child2 = make_key("acct-1", "orders", 1, [StrSeg("by-session-2")])
  let (_, rebind_effs) = cache
    .rebind_observer(ObserverId::new("o-child"), k_child, k_child2, now_ms=4)
    .unwrap()
  assert_eq(
    rebind_effs.contains(
      CancelFlight(key=k_child, entry_gen=gc1, flight_id=fc1),
    ),
    true,
  )
  assert_eq(count_start_flights(rebind_effs), 1)
  // Late completion of old child flight cannot reach observer.
  assert_eq(cache.flight_succeeded(k_child, gc1, fc1, 888, now_ms=5).unwrap(), [])

  // Scenario: Paginated cursor scope isolation across filter change + max_pages cap.
  let pg_opts : QueryOptions = { ..QueryOptions::default(), max_pages: Some(2) }
  let k_filter_old = make_key("acct-1", "search", 1, [
    MapSeg([("filter", StrSeg("open"))]),
  ])
  let k_filter_new = make_key("acct-1", "search", 1, [
    MapSeg([("filter", StrSeg("closed"))]),
  ])
  let old_pf = cache
    .fetch_page(k_filter_old, "c0", options=pg_opts, now_ms=10)
    .unwrap()
  // Duplicate request for same (base_key, cursor) deduplicates to zero extra flights.
  assert_eq(
    cache.fetch_page(k_filter_old, "c0", options=pg_opts, now_ms=10).unwrap(),
    [],
  )
  let (old_g, old_f) = match old_pf[0] {
    StartPageFlight(entry_gen~, flight_id~, ..) => (entry_gen, flight_id)
    _ => fail("expected StartPageFlight")
  }

  // Filter changes to k_filter_new; fetch 3 pages with cap 2 -> retains pages 2 and 3.
  let p1 = cache
    .fetch_page(k_filter_new, "n1", options=pg_opts, now_ms=11)
    .unwrap()
  let (ng1, nf1) = match p1[0] {
    StartPageFlight(entry_gen~, flight_id~, ..) => (entry_gen, flight_id)
    _ => fail("expected StartPageFlight")
  }
  let _ = cache
    .page_flight_succeeded(
      k_filter_new,
      "n1",
      ng1,
      nf1,
      101,
      next_cursor=Some("n2"),
      charged_bytes=10,
      now_ms=12,
    )
    .unwrap()
  assert_eq(cache.next_cursor_of(k_filter_new), Some("n2"))

  let p2 = cache
    .fetch_page(k_filter_new, "n2", options=pg_opts, now_ms=13)
    .unwrap()
  let (ng2, nf2) = match p2[0] {
    StartPageFlight(entry_gen~, flight_id~, ..) => (entry_gen, flight_id)
    _ => fail("expected StartPageFlight")
  }
  let _ = cache
    .page_flight_succeeded(
      k_filter_new,
      "n2",
      ng2,
      nf2,
      102,
      next_cursor=Some("n3"),
      charged_bytes=10,
      now_ms=14,
    )
    .unwrap()

  let p3 = cache
    .fetch_page(k_filter_new, "n3", options=pg_opts, now_ms=15)
    .unwrap()
  let (ng3, nf3) = match p3[0] {
    StartPageFlight(entry_gen~, flight_id~, ..) => (entry_gen, flight_id)
    _ => fail("expected StartPageFlight")
  }
  let _ = cache
    .page_flight_succeeded(
      k_filter_new,
      "n3",
      ng3,
      nf3,
      103,
      next_cursor=Some("n4"),
      charged_bytes=10,
      now_ms=16,
    )
    .unwrap()

  // Old filter's page completes late AFTER filter change -> isolated in old filter's key!
  let _ = cache
    .page_flight_succeeded(
      k_filter_old,
      "c0",
      old_g,
      old_f,
      999,
      next_cursor=Some("c1"),
      charged_bytes=10,
      now_ms=17,
    )
    .unwrap()

  let new_pages = cache.pages_of(k_filter_new)
  assert_eq(new_pages.length(), 2)
  assert_eq(new_pages[0].cursor, "n2")
  assert_eq(new_pages[0].value, 102)
  assert_eq(new_pages[1].cursor, "n3")
  assert_eq(new_pages[1].value, 103)
  let old_pages = cache.pages_of(k_filter_old)
  assert_eq(old_pages.length(), 1)
  assert_eq(old_pages[0].cursor, "c0")
  assert_eq(old_pages[0].value, 999)
}

///|
test "SWB2-022 focus and reconnect refresh coalescing and hidden-online visibility gate" {
  // Scenario 1: Coalesced wakeups (stale active vs fresh active vs inactive vs disabled).
  let cache : QueryCache[Int] = QueryCache::new(
    visibility=Hidden,
    connectivity=Offline,
  )
  let k_stale_active = make_key("p", "q", 1, [StrSeg("stale-active")])
  let k_stale_disabled = make_key("p", "q", 1, [StrSeg("stale-disabled")])
  let k_fresh_active = make_key("p", "q", 1, [StrSeg("fresh-active")])
  let k_stale_inactive = make_key("p", "q", 1, [StrSeg("stale-inactive")])

  let opts_stale : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 10,
  }
  let opts_disabled : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 10,
    refetch_on_focus: false,
    refetch_on_reconnect: false,
  }
  let opts_fresh : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 1000,
  }

  // Seed all 4 entries at t=1..2.
  let (_, e1) = cache
    .observe(k_stale_active, ObserverId::new("o1"), options=opts_stale, now_ms=1)
    .unwrap()
  let (_, g1, f1) = extract_flight_token(e1).unwrap()
  let _ = cache.flight_succeeded(k_stale_active, g1, f1, 1, now_ms=2).unwrap()

  let (_, e2) = cache
    .observe(
      k_stale_disabled,
      ObserverId::new("o2"),
      options=opts_disabled,
      now_ms=2,
    )
    .unwrap()
  let (_, g2, f2) = extract_flight_token(e2).unwrap()
  let _ = cache.flight_succeeded(k_stale_disabled, g2, f2, 2, now_ms=2).unwrap()

  let (_, e3) = cache
    .observe(k_fresh_active, ObserverId::new("o3"), options=opts_fresh, now_ms=2)
    .unwrap()
  let (_, g3, f3) = extract_flight_token(e3).unwrap()
  let _ = cache.flight_succeeded(k_fresh_active, g3, f3, 3, now_ms=2).unwrap()

  let (_, e4) = cache
    .observe(
      k_stale_inactive,
      ObserverId::new("o4"),
      options=opts_stale,
      now_ms=2,
    )
    .unwrap()
  let (_, g4, f4) = extract_flight_token(e4).unwrap()
  let _ = cache.flight_succeeded(k_stale_inactive, g4, f4, 4, now_ms=2).unwrap()
  let _ = cache
    .detach_observer(k_stale_inactive, ObserverId::new("o4"), now_ms=2)
    .unwrap()

  // Advance to t=20 (stale_time=10 elapsed). Simultaneous focus + online arrive together!
  let wake1 = cache.apply_host_signals(Visible, Online, now_ms=20).unwrap()
  assert_eq(count_start_flights(wake1), 1)
  assert_eq(extract_flight_token(wake1).unwrap().0, k_stale_active)
  // Repeated focus + reconnect wakeups emit ZERO duplicate flights.
  assert_eq(cache.on_focus(now_ms=21).unwrap(), [])
  assert_eq(cache.on_reconnect(now_ms=22).unwrap(), [])
  assert_eq(cache.apply_host_signals(Visible, Online, now_ms=23).unwrap(), [])

  // Scenario 2: Visibility gate (online while Hidden defers until Visible).
  let c2 : QueryCache[Int] = QueryCache::new(
    visibility=Hidden,
    connectivity=Offline,
  )
  let k_vis = make_key("p", "q", 1, [StrSeg("gated")])
  let opts_reconnect_only : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 5,
    refetch_on_focus: false,
    refetch_on_reconnect: true,
  }
  let (_, ev) = c2
    .observe(k_vis, ObserverId::new("ov"), options=opts_reconnect_only, now_ms=1)
    .unwrap()
  let (_, gv, fv) = extract_flight_token(ev).unwrap()
  let _ = c2.flight_succeeded(k_vis, gv, fv, 10, now_ms=2).unwrap()

  // Come online while still Hidden at t=20 -> waits (ZERO flights!).
  assert_eq(c2.set_connectivity(Online, now_ms=20).unwrap(), [])
  // Become Visible at t=25 -> refreshes eligible stale key ONCE!
  let vis_wake = c2.set_visibility(Visible, now_ms=25).unwrap()
  assert_eq(count_start_flights(vis_wake), 1)
  assert_eq(extract_flight_token(vis_wake).unwrap().0, k_vis)
  // Duplicate Visible transition starts nothing.
  assert_eq(c2.set_visibility(Visible, now_ms=26).unwrap(), [])
}

///|
test "SWB2-023 bounded budgets, LRU + lexical eviction, typed over-budget failure, and pure TEA replay" {
  // Pure-Int byte admission mirror check.
  assert_eq(v3_admit_charged_bytes(60, 100, 40), (true, 100))
  assert_eq(v3_admit_charged_bytes(60, 100, 41), (false, 60))

  // Entry & charged-byte cap test.
  let cfg : CacheConfig = {
    ..CacheConfig::default(),
    max_entries: 2,
    max_charged_bytes: 100,
  }
  let cache : QueryCache[Int] = QueryCache::new(config=cfg)
  let k_prot = make_key("p", "r", 1, [StrSeg("protected")])
  let k_idle = make_key("p", "r", 1, [StrSeg("idle")])
  let k_new = make_key("p", "r", 1, [StrSeg("new")])

  // Fill entry 1 (protected, 40 bytes) and entry 2 (idle, 50 bytes).
  let (_, e1) = cache.observe(k_prot, ObserverId::new("o1"), now_ms=1).unwrap()
  let (_, g1, f1) = extract_flight_token(e1).unwrap()
  let _ = cache
    .flight_succeeded(k_prot, g1, f1, 1, charged_bytes=40, now_ms=2)
    .unwrap()

  let (_, e2) = cache.observe(k_idle, ObserverId::new("o2"), now_ms=3).unwrap()
  let (_, g2, f2) = extract_flight_token(e2).unwrap()
  let _ = cache
    .flight_succeeded(k_idle, g2, f2, 2, charged_bytes=50, now_ms=4)
    .unwrap()
  let _ = cache.detach_observer(k_idle, ObserverId::new("o2"), now_ms=5).unwrap()
  assert_eq(cache.stats().used_charged_bytes, 90)

  // Inserting 3rd entry evicts idle k_idle while keeping protected k_prot intact!
  let (_, e3) = cache.observe(k_new, ObserverId::new("o3"), now_ms=6).unwrap()
  let (_, g3, f3) = extract_flight_token(e3).unwrap()
  assert_eq(cache.peek(k_idle, now_ms=6), None)
  assert_eq(cache.peek(k_prot, now_ms=6).unwrap().data, Some(1))
  assert_eq(cache.stats().entry_count, 2)
  assert_eq(cache.stats().used_charged_bytes, 40)

  // Now BOTH entries are protected (o1 and o3). Inserting a 4th key fails with typed error!
  let k_over = make_key("p", "r", 1, [StrSeg("overflow")])
  assert_eq(
    cache.observe(k_over, ObserverId::new("o4"), now_ms=7),
    Err(
      AdmissionBudgetExceeded(
        resource="entries",
        requested=1,
        used=2,
        capacity=2,
      ),
    ),
  )

  // Over-budget payload (70 bytes + 40 protected = 110 > 100) settles cleanly into explicit Error
  // state with AdmissionBudgetExceeded, notifies observers, and leaves budget & protected data intact.
  let over_effs = cache
    .flight_succeeded(k_new, g3, f3, 3, charged_bytes=70, now_ms=8)
    .unwrap()
  assert_eq(
    over_effs,
    [NotifyObservers(key=k_new, observer_ids=[ObserverId::new("o3")], value=None)],
  )
  let snap_over = cache.peek(k_new, now_ms=8).unwrap()
  assert_eq(snap_over.status, Error)
  assert_eq(snap_over.data, None)
  assert_eq(snap_over.active_flight_id, None)
  match snap_over.last_error {
    Some(msg) => assert_eq(msg.contains("AdmissionBudgetExceeded"), true)
    None => fail("expected AdmissionBudgetExceeded last_error on over-budget completion")
  }
  assert_eq(cache.stats().used_charged_bytes, 40)
  assert_eq(cache.peek(k_prot, now_ms=8).unwrap().data, Some(1))

  // Over-budget optimistic patch fails cleanly without mutating visible data.
  assert_eq(
    cache.begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(k_prot, fn(v) { v + 1 }, charged_bytes=61)],
      tag="too-big",
      now_ms=9,
    ),
    Err(
      AdmissionBudgetExceeded(
        resource="charged_bytes",
        requested=61,
        used=40,
        capacity=100,
      ),
    ),
  )
  assert_eq(cache.peek(k_prot, now_ms=9).unwrap().data, Some(1))

  // Pure TEA wiring (`tea_wire.mbt`): dispatch_msg + effects_to_command + SubSpec helpers.
  let wire_cache : QueryCache[Int] = QueryCache::new()
  let wk = make_key("acct-1", "tea", 1, [StrSeg("wire")])
  let (_, init_effs) = wire_cache
    .observe(wk, ObserverId::new("tea-obs"), now_ms=10)
    .unwrap()
  let (_, wg, wf) = extract_flight_token(init_effs).unwrap()
  let mut started_count = 0
  let mut cancelled_count = 0
  let notified_values : Array[Int?] = []
  let interp : QueryEffectInterpreter[Int, QueryMsg[Int]] = {
    owner: "query-owner",
    start_flight: fn(key, eg, fid, _reason, dispatch) {
      started_count += 1
      dispatch(
        FlightSucceeded(
          key~,
          entry_gen=eg,
          flight_id=fid,
          value=77,
          charged_bytes=8,
          now_ms=11,
        ),
      )
      @web.AbortHandle::noop()
    },
    start_page_flight: fn(_k, _c, _g, _f, _d) { @web.AbortHandle::noop() },
    dispatch_mutation: fn(_m, _ks, _t, _d) { @web.AbortHandle::noop() },
    on_cancel_flight: fn(_k, _g, _f) { cancelled_count += 1 },
    on_cancel_page_flight: fn(_k, _c, _g, _f) { () },
    on_notify_observers: fn(_k, _obs, v) { notified_values.push(v) },
    lift: fn(m) { m },
  }
  let cmd = effects_to_command(init_effs, interp)
  // Execute the generated @web.Command::PerformScoped directly without any host/Promise.
  let captured_msgs : Array[QueryMsg[Int]] = []
  match cmd {
    @web.Command::PerformScoped(owner~, key~, mode~, run~) => {
      assert_eq(owner, "query-owner")
      assert_eq(key, flight_command_key(wk))
      assert_eq(mode, @web.CommandMode::Latest)
      let _ = run(fn(m) { captured_msgs.push(m) })
    }
    _ => fail("expected PerformScoped command")
  }
  assert_eq(started_count, 1)
  assert_eq(
    captured_msgs,
    [
      FlightSucceeded(
        key=wk,
        entry_gen=wg,
        flight_id=wf,
        value=77,
        charged_bytes=8,
        now_ms=11,
      ),
    ],
  )
  // Feed message back through pure dispatch_msg and run NotifyObservers command.
  let next_effs = wire_cache.dispatch_msg(captured_msgs[0]).unwrap()
  let next_cmd = effects_to_command(next_effs, interp)
  match next_cmd {
    @web.Command::PerformScoped(run~, ..) => {
      let _ = run(fn(_) { () })
    }
    _ => fail("expected PerformScoped notify command")
  }
  assert_eq(notified_values, [Some(77)])
  assert_eq(cancelled_count, 0)
  // Verify pure SubSpec helpers bridge visibility, connectivity, focus, and GC into QueryMsg.
  let sub_msgs : Array[QueryMsg[Int]] = []
  let v_sub = visibility_sub(
    "vis",
    fn(cb) {
      cb(Hidden, 12)
      fn() { () }
    },
    fn(m) { m },
  )
  let c_sub = connectivity_sub(
    "conn",
    fn(cb) {
      cb(Offline, 13)
      fn() { () }
    },
    fn(m) { m },
  )
  let f_sub = focus_sub(
    "foc",
    fn(cb) {
      cb(14)
      fn() { () }
    },
    fn(m) { m },
  )
  let g_sub = gc_tick_sub(
    "gc",
    fn(cb) {
      cb(15)
      fn() { () }
    },
    fn(m) { m },
  )
  for sub in [v_sub, c_sub, f_sub, g_sub] {
    match sub.kind {
      @web.SubKind::Custom(start~) => {
        let stop = start(fn(m) { sub_msgs.push(m) })
        stop()
      }
      _ => fail("expected Custom sub")
    }
  }
  assert_eq(
    sub_msgs,
    [
      VisibilityChanged(state=Hidden, now_ms=12),
      ConnectivityChanged(state=Offline, now_ms=13),
      FocusTriggered(now_ms=14),
      CollectGarbage(now_ms=15),
    ],
  )
  for m in sub_msgs {
    let _ = wire_cache.dispatch_msg(m).unwrap()
  }
  assert_eq(wire_cache.stats().visibility, Hidden)
  assert_eq(wire_cache.stats().connectivity, Offline)
  assert_eq(wire_cache.stats().last_now_ms, 15)
}

///|
test "SWB2-016 structural lexical key/tag ordering and duplicate map normalization" {
  let k_ab = make_key("p", "s", 1, [StrSeg("ab")])
  let k_b = make_key("p", "s", 1, [StrSeg("b")])
  // True UTF-16 lexical order: "ab" < "b" even though canonical encoding length-prefix of "b" is smaller!
  assert_eq(query_key_compare(k_ab, k_b), -1)
  assert_eq(query_key_compare(k_b, k_ab), 1)
  let t_ab = QueryTag::new(partition="p", name="ab")
  let t_b = QueryTag::new(partition="p", name="b")
  assert_eq(query_tag_compare(t_ab, t_b), -1)
  assert_eq(canonicalize_tags([t_b, t_ab, t_b]), [t_ab, t_b])
  // Duplicate MapSeg keys normalize deterministically to last entry in canonicalize_segment.
  let norm = canonicalize_segment(
    MapSeg([("k", IntSeg(1)), ("a", IntSeg(0)), ("k", IntSeg(2))]),
  )
  assert_eq(norm, MapSeg([("a", IntSeg(0)), ("k", IntSeg(2))]))
}

///|
test "SWB2-017 retained prefetch settles unobserved and waiter cancellation aborts final owner" {
  let cache : QueryCache[Int] = QueryCache::new()
  let opts : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 100,
    gc_time_ms: 20,
  }
  let k_pf = make_key("acct-1", "prefetch", 1, [StrSeg("warm")])
  let (_, e1) = cache
    .observe(k_pf, ObserverId::new("o1"), options=opts, now_ms=1)
    .unwrap()
  let (_, g1, f1) = extract_flight_token(e1).unwrap()
  assert_eq(
    cache.prefetch(k_pf, PinId::new("p1"), options=opts, now_ms=1).unwrap(),
    [],
  )
  assert_eq(cache.detach_observer(k_pf, ObserverId::new("o1"), now_ms=2).unwrap(), [])
  // Unobserved flight still settles cleanly because pin p1 retains it.
  assert_eq(cache.flight_succeeded(k_pf, g1, f1, 314, now_ms=5).unwrap(), [])
  assert_eq(cache.peek(k_pf, now_ms=5).unwrap().data, Some(314))
  // Still protected from GC while pin p1 is held, even past gc_time_ms.
  assert_eq(cache.collect_garbage(now_ms=50).unwrap(), [])
  assert_eq(cache.peek(k_pf, now_ms=50).unwrap().data, Some(314))
  // Releasing pin p1 starts idle clock at t=50; collected at t=70.
  assert_eq(cache.cancel_prefetch(k_pf, PinId::new("p1"), now_ms=50).unwrap(), [])
  assert_eq(cache.collect_garbage(now_ms=69).unwrap(), [])
  assert_eq(cache.collect_garbage(now_ms=70).unwrap(), [k_pf])

  // Waiter keeps flight alive after observer detaches, and removing waiter cancels flight.
  let k_w = make_key("acct-1", "wait", 1, [StrSeg("one")])
  let (_, ew) = cache.observe(k_w, ObserverId::new("o1"), now_ms=71).unwrap()
  let (_, gw, fw) = extract_flight_token(ew).unwrap()
  assert_eq(cache.add_waiter(k_w, WaiterId::new("w1"), now_ms=71).unwrap(), [])
  assert_eq(cache.detach_observer(k_w, ObserverId::new("o1"), now_ms=72).unwrap(), [])
  let cancel_w = cache.remove_waiter(k_w, WaiterId::new("w1"), now_ms=73).unwrap()
  assert_eq(cancel_w, [CancelFlight(key=k_w, entry_gen=gw, flight_id=fw)])
}

///|
test "SWB2-020 two pending optimistic patches preserve issue order across refetch and resist GC" {
  let cache : QueryCache[Int] = QueryCache::new()
  let opts : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 10,
    gc_time_ms: 5,
  }
  let key = make_key("acct-1", "score", 1, [IntSeg(1)])
  let (_, e1) = cache
    .observe(key, ObserverId::new("o1"), options=opts, now_ms=1)
    .unwrap()
  let (_, g1, f1) = extract_flight_token(e1).unwrap()
  let (m1, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v + 1 })],
      tag="plus1",
      now_ms=2,
    )
    .unwrap()
  let (m2, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v * 3 })],
      tag="times3",
      now_ms=3,
    )
    .unwrap()
  // Refetch settles with base 10 while both patches are pending -> (10 + 1) * 3 = 33!
  let _ = cache.flight_succeeded(key, g1, f1, 10, now_ms=4).unwrap()
  assert_eq(cache.peek(key, now_ms=4).unwrap().confirmed_base, Some(10))
  assert_eq(cache.peek(key, now_ms=4).unwrap().data, Some(33))
  // Even after observer detaches, pending optimistic mutations protect entry from GC.
  let _ = cache.detach_observer(key, ObserverId::new("o1"), now_ms=5).unwrap()
  assert_eq(cache.collect_garbage(now_ms=50).unwrap(), [])
  assert_eq(cache.peek(key, now_ms=50).unwrap().data, Some(33))
  // Fail m1 -> 10 * 3 = 30; fail m2 -> 10; now idle and collected after gc_time_ms=5.
  let _ = cache.settle_mutation_failure(m1, "err1", now_ms=51).unwrap()
  assert_eq(cache.peek(key, now_ms=51).unwrap().data, Some(30))
  let _ = cache.settle_mutation_failure(m2, "err2", now_ms=52).unwrap()
  assert_eq(cache.peek(key, now_ms=52).unwrap().data, Some(10))
  assert_eq(cache.collect_garbage(now_ms=57).unwrap(), [key])
}

///|
test "SWB2-021 ad-hoc cyclic dependency validation and refreshed cursor progression" {
  let cache : QueryCache[Int] = QueryCache::new()
  let k1 = make_key("p", "g", 1, [IntSeg(1)])
  let k2 = make_key("p", "g", 1, [IntSeg(2)])
  // Validate cyclic spec without mutating registry.
  assert_eq(
    cache.validate_dependency_graph(k1, extra_edges=[(k1, [k2]), (k2, [k1])]),
    Err(CycleDetected([k1, k2, k1])),
  )
  // Refreshing page 1 with a changed next_cursor updates next_cursor_of cleanly.
  let pg_key = make_key("p", "feed", 1, [StrSeg("latest")])
  let f1 = cache.fetch_page(pg_key, "p1", now_ms=1).unwrap()
  let (g1, id1) = match f1[0] {
    StartPageFlight(entry_gen~, flight_id~, ..) => (entry_gen, flight_id)
    _ => fail("expected StartPageFlight")
  }
  let _ = cache
    .page_flight_succeeded(
      pg_key,
      "p1",
      g1,
      id1,
      10,
      next_cursor=Some("cursor-old"),
      now_ms=2,
    )
    .unwrap()
  assert_eq(cache.next_cursor_of(pg_key), Some("cursor-old"))
  let f2 = cache.fetch_page(pg_key, "p1", now_ms=3).unwrap()
  let (g2, id2) = match f2[0] {
    StartPageFlight(entry_gen~, flight_id~, ..) => (entry_gen, flight_id)
    _ => fail("expected StartPageFlight")
  }
  let _ = cache
    .page_flight_succeeded(
      pg_key,
      "p1",
      g2,
      id2,
      11,
      next_cursor=Some("cursor-new"),
      now_ms=4,
    )
    .unwrap()
  assert_eq(cache.next_cursor_of(pg_key), Some("cursor-new"))
  assert_eq(cache.pages_of(pg_key).length(), 1)
  assert_eq(cache.pages_of(pg_key)[0].value, 11)
}

///|
test "SWB2-023 deterministic LRU eviction, lexical tie-break, and cross-target pure TEA replay" {
  // Verify LRU eviction with deterministic lexical tie-break ("ab" evicted before "b").
  let cfg : CacheConfig = { ..CacheConfig::default(), max_entries: 2 }
  let cache : QueryCache[Int] = QueryCache::new(config=cfg)
  let k_b = make_key("p", "evict", 1, [StrSeg("b")])
  let k_ab = make_key("p", "evict", 1, [StrSeg("ab")])
  let k_c = make_key("p", "evict", 1, [StrSeg("c")])
  // Insert k_b first, then k_ab; detach both so both are idle.
  let (_, eb) = cache.observe(k_b, ObserverId::new("o1"), now_ms=1).unwrap()
  let (_, gb, fb) = extract_flight_token(eb).unwrap()
  let _ = cache.flight_succeeded(k_b, gb, fb, 1, now_ms=2).unwrap()
  let _ = cache.detach_observer(k_b, ObserverId::new("o1"), now_ms=2).unwrap()

  let (_, eab) = cache.observe(k_ab, ObserverId::new("o2"), now_ms=3).unwrap()
  let (_, gab, fab) = extract_flight_token(eab).unwrap()
  let _ = cache.flight_succeeded(k_ab, gab, fab, 2, now_ms=4).unwrap()
  let _ = cache.detach_observer(k_ab, ObserverId::new("o2"), now_ms=4).unwrap()

  // Force equal last_access_seq to verify pure lexical tie-break ("ab" < "b").
  match cache.find_slot_canon(k_b) {
    Some(sid) =>
      match cache.slots[sid] {
        Some(e) => e.last_access_seq = 10
        None => ()
      }
    None => ()
  }
  match cache.find_slot_canon(k_ab) {
    Some(sid) =>
      match cache.slots[sid] {
        Some(e) => e.last_access_seq = 10
        None => ()
      }
    None => ()
  }
  // Inserting k_c evicts k_ab (lexically smaller than k_b), NOT shortlex k_b!
  let _ = cache.observe(k_c, ObserverId::new("o3"), now_ms=5).unwrap()
  assert_eq(cache.peek(k_ab, now_ms=5), None)
  assert_eq(cache.peek(k_b, now_ms=5).unwrap().data, Some(1))

  // Deterministic multi-step pure replay trace (asserted identically on native, js, wasm-gc).
  let replay : QueryCache[Int] = QueryCache::new(
    config={ ..CacheConfig::default(), max_entries: 4, max_charged_bytes: 256 },
    visibility=Hidden,
    connectivity=Offline,
  )
  let rk = make_key("acct-replay", "orders", 1, [
    MapSeg([("limit", IntSeg(10)), ("after", StrSeg("a"))]),
  ])
  let ropts : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 15,
    gc_time_ms: 40,
    tags: [QueryTag::new(partition="acct-replay", name="orders")],
  }
  let trace : Array[QueryEffect[Int]] = []
  let (_, t1) = replay
    .observe(rk, ObserverId::new("r1"), options=ropts, now_ms=0)
    .unwrap()
  for e in t1 {
    trace.push(e)
  }
  let t2 = replay
    .dispatch_msg(
      FlightSucceeded(
        key=rk,
        entry_gen=1,
        flight_id=1,
        value=100,
        charged_bytes=16,
        now_ms=5,
      ),
    )
    .unwrap()
  for e in t2 {
    trace.push(e)
  }
  let (mid, t3) = replay
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(rk, fn(v) { v + 7 }, charged_bytes=4)],
      tag="bump",
      now_ms=6,
    )
    .unwrap()
  for e in t3 {
    trace.push(e)
  }
  let t4 = replay
    .dispatch_msg(
      MutationSucceeded(
        mutation_id=mid,
        confirmed=[(rk, 107, 16)],
        now_ms=10,
      ),
    )
    .unwrap()
  for e in t4 {
    trace.push(e)
  }
  let t5 = replay
    .dispatch_msg(ConnectivityChanged(state=Online, now_ms=25))
    .unwrap()
  for e in t5 {
    trace.push(e)
  }
  let t6 = replay
    .dispatch_msg(VisibilityChanged(state=Visible, now_ms=30))
    .unwrap()
  for e in t6 {
    trace.push(e)
  }
  assert_eq(
    trace,
    [
      StartFlight(key=rk, entry_gen=1, flight_id=1, reason=Initial),
      NotifyObservers(
        key=rk,
        observer_ids=[ObserverId::new("r1")],
        value=Some(100),
      ),
      NotifyObservers(
        key=rk,
        observer_ids=[ObserverId::new("r1")],
        value=Some(107),
      ),
      DispatchMutation(mutation_id=MutationId::new(1), affected_keys=[rk], tag="bump"),
      NotifyObservers(
        key=rk,
        observer_ids=[ObserverId::new("r1")],
        value=Some(107),
      ),
      StartFlight(key=rk, entry_gen=2, flight_id=2, reason=FocusReconnect),
    ],
  )

  // Live integration with Jenevelle v1 @web.TestHarness (zero host objects or Promises).
  let harness_cache : QueryCache[Int] = QueryCache::new()
  let hk = make_key("acct-1", "tea-rt", 1, [StrSeg("live")])
  let (_, init_e) = harness_cache
    .observe(hk, ObserverId::new("view"), now_ms=0)
    .unwrap()
  let h_interp : QueryEffectInterpreter[Int, QueryMsg[Int]] = {
    owner: "qc",
    start_flight: fn(key, eg, fid, _reason, dispatch) {
      dispatch(
        FlightSucceeded(
          key~,
          entry_gen=eg,
          flight_id=fid,
          value=512,
          charged_bytes=8,
          now_ms=1,
        ),
      )
      @web.AbortHandle::noop()
    },
    start_page_flight: fn(_k, _c, _g, _f, _d) { @web.AbortHandle::noop() },
    dispatch_mutation: fn(_m, _ks, _t, _d) { @web.AbortHandle::noop() },
    on_cancel_flight: fn(_k, _g, _f) { () },
    on_cancel_page_flight: fn(_k, _c, _g, _f) { () },
    on_notify_observers: fn(_k, _obs, _v) { () },
    lift: fn(m) { m },
  }
  let harness = @web.TestHarness::mount(
    0,
    fn(model, msg) {
      let effs = harness_cache.dispatch_msg(msg).unwrap_or([])
      let next_val = match harness_cache.peek(hk) {
        Some(snap) => snap.data.unwrap_or(model)
        None => model
      }
      (next_val, [effects_to_command(effs, h_interp)])
    },
    fn(model) { @web.VNode::Text(model.to_string()) },
    init_cmds=[effects_to_command(init_e, h_interp)],
  ).unwrap()
  let _ = harness.settle().unwrap()
  assert_eq(harness.model(), 512)
  assert_eq(harness_cache.peek(hk).unwrap().data, Some(512))
}

///|
test "SWB2-017/022/023 focus refresh under flight cap defers over-cap keys without dropping StartFlight" {
  // Astra H5 scenario: 2 stale observed keys (k_a, k_b) and 1 free flight slot
  // (max_active_flights=2 with k_c already in flight).
  let cfg : CacheConfig = { ..CacheConfig::default(), max_active_flights: 2 }
  let cache : QueryCache[Int] = QueryCache::new(config=cfg)
  let opts : QueryOptions = { ..QueryOptions::default(), stale_time_ms: 10 }
  let k_a = make_key("acct-1", "item", 1, [StrSeg("a")])
  let k_b = make_key("acct-1", "item", 1, [StrSeg("b")])
  let k_c = make_key("acct-1", "item", 1, [StrSeg("c")])

  // Seed k_a and k_b as completed observed entries at t=2.
  let (_, ea0) = cache
    .observe(k_a, ObserverId::new("oa"), options=opts, now_ms=1)
    .unwrap()
  let (_, ga0, fa0) = extract_flight_token(ea0).unwrap()
  let _ = cache.flight_succeeded(k_a, ga0, fa0, 10, now_ms=2).unwrap()

  let (_, eb0) = cache
    .observe(k_b, ObserverId::new("ob"), options=opts, now_ms=2)
    .unwrap()
  let (_, gb0, fb0) = extract_flight_token(eb0).unwrap()
  let _ = cache.flight_succeeded(k_b, gb0, fb0, 20, now_ms=2).unwrap()

  // Occupy 1 of 2 flight slots with k_c -> exactly 1 free flight slot remains.
  let (_, ec0) = cache
    .observe(k_c, ObserverId::new("oc"), options=opts, now_ms=3)
    .unwrap()
  let (_, gc0, fc0) = extract_flight_token(ec0).unwrap()
  assert_eq(cache.stats().active_flight_count, 1)

  // At t=20 both k_a and k_b are stale. Focus refresh starts k_a cleanly, returns
  // its StartFlight (NEVER Err / dropped command), and defers k_b cleanly!
  let focus_effs = cache.on_focus(now_ms=20).unwrap()
  assert_eq(count_start_flights(focus_effs), 1)
  let (started_key, ga1, fa1) = extract_flight_token(focus_effs).unwrap()
  assert_eq(started_key, k_a)
  assert_eq(
    focus_effs,
    [StartFlight(key=k_a, entry_gen=ga1, flight_id=fa1, reason=FocusReconnect)],
  )
  assert_eq(cache.stats().active_flight_count, 2)
  assert_eq(cache.peek(k_a, now_ms=20).unwrap().active_flight_id, Some(fa1))
  assert_eq(cache.peek(k_b, now_ms=20).unwrap().active_flight_id, None)

  // Subsequent read on k_a deduplicates against the ACTUALLY emitted flight fa1,
  // and repeated focus wakeup emits zero duplicates and zero errors.
  let (_, read_a_effs) = cache.read(k_a, now_ms=21).unwrap()
  assert_eq(read_a_effs, [])
  assert_eq(cache.on_focus(now_ms=21).unwrap(), [])

  // When k_c finishes and frees a slot, deferred k_b starts immediately in the
  // completion's returned effects!
  let c_done_effs = cache.flight_succeeded(k_c, gc0, fc0, 30, now_ms=22).unwrap()
  assert_eq(count_start_flights(c_done_effs), 1)
  let (woken_b, gb1, fb1) = extract_flight_token(c_done_effs).unwrap()
  assert_eq(woken_b, k_b)
  assert_eq(
    c_done_effs.contains(
      StartFlight(key=k_b, entry_gen=gb1, flight_id=fb1, reason=FocusReconnect),
    ),
    true,
  )
  assert_eq(cache.stats().active_flight_count, 2)
  assert_eq(cache.peek(k_b, now_ms=22).unwrap().active_flight_id, Some(fb1))

  // Complete both k_a and k_b cleanly.
  let _ = cache.flight_succeeded(k_a, ga1, fa1, 11, now_ms=23).unwrap()
  let _ = cache.flight_succeeded(k_b, gb1, fb1, 21, now_ms=24).unwrap()
  assert_eq(cache.stats().active_flight_count, 0)
  assert_eq(cache.peek(k_a, now_ms=24).unwrap().data, Some(11))
  assert_eq(cache.peek(k_b, now_ms=24).unwrap().data, Some(21))

  // Also verify deferred FocusReconnect respects visibility gate if hidden before slot frees.
  let cache2 : QueryCache[Int] = QueryCache::new(config=cfg)
  let (_, e2a) = cache2
    .observe(k_a, ObserverId::new("oa"), options=opts, now_ms=1)
    .unwrap()
  let (_, g2a, f2a) = extract_flight_token(e2a).unwrap()
  let _ = cache2.flight_succeeded(k_a, g2a, f2a, 1, now_ms=2).unwrap()
  let (_, e2b) = cache2
    .observe(k_b, ObserverId::new("ob"), options=opts, now_ms=2)
    .unwrap()
  let (_, g2b, f2b) = extract_flight_token(e2b).unwrap()
  let _ = cache2.flight_succeeded(k_b, g2b, f2b, 2, now_ms=2).unwrap()
  let (_, e2c) = cache2
    .observe(k_c, ObserverId::new("oc"), options=opts, now_ms=3)
    .unwrap()
  let (_, g2c, f2c) = extract_flight_token(e2c).unwrap()
  let f_effs = cache2.on_focus(now_ms=20).unwrap()
  assert_eq(count_start_flights(f_effs), 1)
  assert_eq(cache2.set_visibility(Hidden, now_ms=21).unwrap(), [])
  // Slot frees while Hidden -> deferred FocusReconnect waits!
  let hidden_done = cache2
    .flight_succeeded(k_c, g2c, f2c, 3, now_ms=22)
    .unwrap()
  assert_eq(count_start_flights(hidden_done), 0)
  assert_eq(cache2.peek(k_b, now_ms=22).unwrap().active_flight_id, None)
  // Becoming Visible starts k_b once.
  let vis_effs = cache2.set_visibility(Visible, now_ms=23).unwrap()
  assert_eq(count_start_flights(vis_effs), 1)
  assert_eq(extract_flight_token(vis_effs).unwrap().0, k_b)
}

///|
test "SWB2-017/019/023 invalidate_tag under max_active_flights=2 defers cleanly and observe/rebind are atomic" {
  // Fable M3 scenario: max_active_flights=2.
  // Entry A (tag T) has flight f1; Entry B (tag T) is observed & idle;
  // Entry C (no tag T) has flight f2; Entry D (tag T, sorted after B) is observed & idle.
  let cfg : CacheConfig = { ..CacheConfig::default(), max_active_flights: 2 }
  let cache : QueryCache[Int] = QueryCache::new(config=cfg)
  let tag_t = QueryTag::new(partition="acct-1", name="T")
  let opts_t : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 1000,
    tags: [tag_t],
  }
  let opts_other : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 1000,
  }
  let k_a = make_key("acct-1", "rec", 1, [StrSeg("A")])
  let k_b = make_key("acct-1", "rec", 1, [StrSeg("B")])
  let k_c = make_key("acct-1", "rec", 1, [StrSeg("C")])
  let k_d = make_key("acct-1", "rec", 1, [StrSeg("D")])
  let k_new = make_key("acct-1", "rec", 1, [StrSeg("E")])

  // Seed idle confirmed entries B and D (tag T).
  let (_, eb) = cache
    .observe(k_b, ObserverId::new("ob"), options=opts_t, now_ms=1)
    .unwrap()
  let (_, gb0, fb0) = extract_flight_token(eb).unwrap()
  let _ = cache.flight_succeeded(k_b, gb0, fb0, 20, now_ms=2).unwrap()

  let (_, ed) = cache
    .observe(k_d, ObserverId::new("od"), options=opts_t, now_ms=2)
    .unwrap()
  let (_, gd0, fd0) = extract_flight_token(ed).unwrap()
  let _ = cache.flight_succeeded(k_d, gd0, fd0, 40, now_ms=3).unwrap()

  // Start active flights f1 on A (tag T) and f2 on C (no tag T).
  let (_, ea) = cache
    .observe(k_a, ObserverId::new("oa"), options=opts_t, now_ms=4)
    .unwrap()
  let (_, ga1, fa1) = extract_flight_token(ea).unwrap()
  let (_, ec) = cache
    .observe(k_c, ObserverId::new("oc"), options=opts_other, now_ms=5)
    .unwrap()
  let (_, gc2, fc2) = extract_flight_token(ec).unwrap()
  assert_eq(cache.stats().active_flight_count, 2)
  assert_eq(cache.stats().entry_count, 4)

  // Invalidate tag T at t=10: MUST return Ok with CancelFlight(f1) + StartFlight(f3),
  // mark ALL matching entries (A, B, AND D sorted after B) stale with bumped entry_gen,
  // and defer B and D with ZERO dropped commands and ZERO phantom flights!
  let inv_effs = cache.invalidate_tag(tag_t, now_ms=10).unwrap()
  assert_eq(count_cancel_flights(inv_effs), 1)
  assert_eq(count_start_flights(inv_effs), 1)
  assert_eq(
    inv_effs.contains(CancelFlight(key=k_a, entry_gen=ga1, flight_id=fa1)),
    true,
  )
  let (started_a, ga3, fa3) = extract_flight_token(inv_effs).unwrap()
  assert_eq(started_a, k_a)
  assert_eq(ga3 > ga1, true)
  assert_eq(fa3 > fc2, true)
  assert_eq(cache.stats().active_flight_count, 2)
  assert_eq(cache.peek(k_a, now_ms=10).unwrap().active_flight_id, Some(fa3))
  assert_eq(cache.peek(k_b, now_ms=10).unwrap().is_stale, true)
  assert_eq(cache.peek(k_b, now_ms=10).unwrap().entry_gen > gb0, true)
  assert_eq(cache.peek(k_b, now_ms=10).unwrap().active_flight_id, None)
  assert_eq(cache.peek(k_d, now_ms=10).unwrap().is_stale, true)
  assert_eq(cache.peek(k_d, now_ms=10).unwrap().entry_gen > gd0, true)
  assert_eq(cache.peek(k_d, now_ms=10).unwrap().active_flight_id, None)
  assert_eq(cache.peek(k_c, now_ms=10).unwrap().active_flight_id, Some(fc2))

  // Fable M3 `observe` at flight cap: rejects atomically BEFORE inserting k_new
  // or attaching any observer -> ZERO leaked entry, ZERO leaked observer!
  assert_eq(
    cache.observe(k_new, ObserverId::new("oe"), now_ms=11),
    Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=2,
        capacity=2,
      ),
    ),
  )
  assert_eq(cache.peek(k_new, now_ms=11), None)
  assert_eq(cache.stats().entry_count, 4)
  assert_eq(cache.stats().active_flight_count, 2)

  // Observing an existing stale entry at flight cap also rejects atomically with
  // ZERO leaked observer on k_b!
  assert_eq(
    cache.observe(k_b, ObserverId::new("ob2"), options=opts_t, now_ms=11),
    Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=2,
        capacity=2,
      ),
    ),
  )
  assert_eq(cache.peek(k_b, now_ms=11).unwrap().observer_count, 1)

  // `add_waiter`, `prefetch`, `fetch_page`, and `rebind_observer` are likewise atomic.
  assert_eq(
    cache.add_waiter(k_new, WaiterId::new("w1"), now_ms=11),
    Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=2,
        capacity=2,
      ),
    ),
  )
  assert_eq(
    cache.prefetch(k_new, PinId::new("p1"), now_ms=11),
    Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=2,
        capacity=2,
      ),
    ),
  )
  assert_eq(
    cache.fetch_page(k_new, "c0", now_ms=11),
    Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=2,
        capacity=2,
      ),
    ),
  )
  assert_eq(
    cache.rebind_observer(ObserverId::new("ob"), k_b, k_new, now_ms=11),
    Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=2,
        capacity=2,
      ),
    ),
  )
  assert_eq(cache.peek(k_new, now_ms=11), None)
  assert_eq(cache.peek(k_b, now_ms=11).unwrap().observer_count, 1)

  // Free slot 1 via C completing -> deferred B starts cleanly!
  let c_effs = cache.flight_succeeded(k_c, gc2, fc2, 30, now_ms=12).unwrap()
  assert_eq(count_start_flights(c_effs), 1)
  let (woken_b, gb2, fb2) = extract_flight_token(c_effs).unwrap()
  assert_eq(woken_b, k_b)
  assert_eq(
    c_effs.contains(
      StartFlight(key=k_b, entry_gen=gb2, flight_id=fb2, reason=Invalidation),
    ),
    true,
  )
  assert_eq(cache.stats().active_flight_count, 2)
  assert_eq(cache.peek(k_d, now_ms=12).unwrap().active_flight_id, None)

  // Free slot 2 via A failing -> deferred D starts cleanly!
  let a_fail_effs = cache
    .flight_failed(k_a, ga3, fa3, "503", now_ms=13)
    .unwrap()
  assert_eq(count_start_flights(a_fail_effs), 1)
  let (woken_d, gd2, fd2) = extract_flight_token(a_fail_effs).unwrap()
  assert_eq(woken_d, k_d)
  assert_eq(
    a_fail_effs.contains(
      StartFlight(key=k_d, entry_gen=gd2, flight_id=fd2, reason=Invalidation),
    ),
    true,
  )
  assert_eq(cache.stats().active_flight_count, 2)

  // Complete B and D -> both refresh to new data cleanly.
  let _ = cache.flight_succeeded(k_b, gb2, fb2, 200, now_ms=14).unwrap()
  let _ = cache.flight_succeeded(k_d, gd2, fd2, 400, now_ms=15).unwrap()
  assert_eq(cache.stats().active_flight_count, 0)
  assert_eq(cache.peek(k_b, now_ms=15).unwrap().data, Some(200))
  assert_eq(cache.peek(k_d, now_ms=15).unwrap().data, Some(400))
}

///|
test "SWB2-020/023 atomic multi-base byte admission (0, 100) -> (100, 0) at cap 100" {
  // Astra H6 scenario: at a 100-byte cap, settling two bases from (0, 100) to (100, 0)
  // MUST subtract all replaced charges first, validate aggregate admission ONCE via
  // @proofs.admit_charged_bytes, and publish final charged_bytes == 100 (never 0!).
  let cfg : CacheConfig = { ..CacheConfig::default(), max_charged_bytes: 100 }
  let cache : QueryCache[Int] = QueryCache::new(config=cfg)
  let opts : QueryOptions = { ..QueryOptions::default(), stale_time_ms: 1000 }
  let k1 = make_key("acct-1", "blob", 1, [IntSeg(1)])
  let k2 = make_key("acct-1", "blob", 1, [IntSeg(2)])

  // Populate k1 with 0 bytes and k2 with 100 bytes -> total used = 100.
  let (_, e1) = cache
    .observe(k1, ObserverId::new("o1"), options=opts, now_ms=1)
    .unwrap()
  let (_, g1, f1) = extract_flight_token(e1).unwrap()
  let _ = cache
    .flight_succeeded(k1, g1, f1, 1, charged_bytes=0, now_ms=2)
    .unwrap()

  let (_, e2) = cache
    .observe(k2, ObserverId::new("o2"), options=opts, now_ms=2)
    .unwrap()
  let (_, g2, f2) = extract_flight_token(e2).unwrap()
  let _ = cache
    .flight_succeeded(k2, g2, f2, 2, charged_bytes=100, now_ms=3)
    .unwrap()
  assert_eq(cache.stats().used_charged_bytes, 100)

  // Start multi-key mutation and settle (0, 100) -> (100, 0) with growing base FIRST.
  let (m1, _) = cache
    .begin_optimistic_mutation(
      [
        OptimisticKeyPatch::set_value(k1, 10, charged_bytes=0),
        OptimisticKeyPatch::set_value(k2, 20, charged_bytes=0),
      ],
      tag="swap-sizes",
      now_ms=4,
    )
    .unwrap()
  let _ = cache
    .settle_mutation_success(m1, [(k1, 10, 100), (k2, 20, 0)], now_ms=5)
    .unwrap()
  assert_eq(cache.stats().used_charged_bytes, 100)
  assert_eq(cache.peek(k1, now_ms=5).unwrap().confirmed_base, Some(10))
  assert_eq(cache.peek(k2, now_ms=5).unwrap().confirmed_base, Some(20))

  // Verify exact internal sum matches used_charged_bytes == 100.
  let mut sum_bytes = 0
  for sid in cache.live_slots_sorted() {
    match cache.slots[sid] {
      Some(entry) => sum_bytes += entry.total_charged_bytes()
      None => ()
    }
  }
  assert_eq(sum_bytes, 100)

  // Over-budget multi-base settlement (100, 0) -> (50, 51) at cap 100 fails atomically
  // without removing the mutation or corrupting either base or charged_bytes.
  let (m2, _) = cache
    .begin_optimistic_mutation(
      [
        OptimisticKeyPatch::set_value(k1, 11, charged_bytes=0),
        OptimisticKeyPatch::set_value(k2, 21, charged_bytes=0),
      ],
      tag="over-cap",
      now_ms=6,
    )
    .unwrap()
  assert_eq(
    cache.settle_mutation_success(m2, [(k1, 11, 50), (k2, 21, 51)], now_ms=7),
    Err(
      AdmissionBudgetExceeded(
        resource="charged_bytes",
        requested=101,
        used=0,
        capacity=100,
      ),
    ),
  )
  assert_eq(cache.stats().pending_mutation_count, 1)
  assert_eq(cache.stats().used_charged_bytes, 100)
  assert_eq(cache.peek(k1, now_ms=7).unwrap().confirmed_base, Some(10))
  assert_eq(cache.peek(k2, now_ms=7).unwrap().confirmed_base, Some(20))

  // Exact-cap settlement (100, 0) -> (40, 60) succeeds cleanly with used_charged_bytes == 100.
  let _ = cache
    .settle_mutation_success(m2, [(k1, 11, 40), (k2, 21, 60)], now_ms=8)
    .unwrap()
  assert_eq(cache.stats().pending_mutation_count, 0)
  assert_eq(cache.stats().used_charged_bytes, 100)
  assert_eq(cache.peek(k1, now_ms=8).unwrap().confirmed_base, Some(11))
  assert_eq(cache.peek(k2, now_ms=8).unwrap().confirmed_base, Some(21))
}

///|
test "SWB2-019/020 stale observed entry with no dependencies refetches after pending mutation settles" {
  // Fable L8 scenario: an observed entry with NO dependency list is invalidated while
  // an optimistic mutation is pending -> refetch is blocked by the pending mutation,
  // then automatically starts once the mutation settles (failure OR success without
  // a server-confirmed base for that key).
  let cache : QueryCache[Int] = QueryCache::new()
  let opts : QueryOptions = { ..QueryOptions::default(), stale_time_ms: 1000 }
  let key = make_key("acct-1", "profile", 1, [StrSeg("me")])

  // Seed fresh observed entry (no dependencies registered).
  let (_, e0) = cache
    .observe(key, ObserverId::new("o1"), options=opts, now_ms=1)
    .unwrap()
  let (_, g0, f0) = extract_flight_token(e0).unwrap()
  let _ = cache.flight_succeeded(key, g0, f0, 10, now_ms=2).unwrap()

  // Case 1: Invalidation blocked by pending mutation -> mutation FAILS -> refetch starts!
  let (m1, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v + 5 })],
      tag="edit-fail",
      now_ms=3,
    )
    .unwrap()
  assert_eq(cache.peek(key, now_ms=3).unwrap().data, Some(15))
  let inv1 = cache.invalidate_exact(key, now_ms=4).unwrap()
  assert_eq(count_start_flights(inv1), 0)
  assert_eq(cache.peek(key, now_ms=4).unwrap().is_stale, true)
  assert_eq(cache.peek(key, now_ms=4).unwrap().active_flight_id, None)

  let fail_effs = cache.settle_mutation_failure(m1, "conflict", now_ms=5).unwrap()
  assert_eq(cache.peek(key, now_ms=5).unwrap().data, Some(10))
  assert_eq(count_start_flights(fail_effs), 1)
  let (refetch_k1, g1, f1) = extract_flight_token(fail_effs).unwrap()
  assert_eq(refetch_k1, key)
  assert_eq(
    fail_effs.contains(
      StartFlight(key~, entry_gen=g1, flight_id=f1, reason=Invalidation),
    ),
    true,
  )
  let _ = cache.flight_succeeded(key, g1, f1, 12, now_ms=6).unwrap()
  assert_eq(cache.peek(key, now_ms=6).unwrap().data, Some(12))
  assert_eq(cache.peek(key, now_ms=6).unwrap().is_stale, false)

  // Case 2: Invalidation blocked by pending mutation -> mutation SUCCEEDS without
  // returning a confirmed base for `key` (empty confirmed list) -> refetch starts!
  let (m2, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v + 1 })],
      tag="edit-204",
      now_ms=7,
    )
    .unwrap()
  let inv2 = cache.invalidate_exact(key, now_ms=8).unwrap()
  assert_eq(count_start_flights(inv2), 0)
  let ok_empty_effs = cache
    .settle_mutation_success(m2, [], now_ms=9)
    .unwrap()
  assert_eq(count_start_flights(ok_empty_effs), 1)
  let (refetch_k2, g2, f2) = extract_flight_token(ok_empty_effs).unwrap()
  assert_eq(refetch_k2, key)
  let _ = cache.flight_succeeded(key, g2, f2, 13, now_ms=10).unwrap()
  assert_eq(cache.peek(key, now_ms=10).unwrap().data, Some(13))

  // Case 3: Chained overlapping mutations m3 + m4 -> refetch waits until BOTH settle!
  let (m3, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v + 1 })],
      tag="m3",
      now_ms=11,
    )
    .unwrap()
  let (m4, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::map_value(key, fn(v) { v + 2 })],
      tag="m4",
      now_ms=12,
    )
    .unwrap()
  assert_eq(cache.invalidate_exact(key, now_ms=13).unwrap(), [])
  // Settling m3 leaves m4 pending -> zero StartFlight yet!
  let m3_fail = cache.settle_mutation_failure(m3, "e3", now_ms=14).unwrap()
  assert_eq(count_start_flights(m3_fail), 0)
  // Settling m4 clears the last pending mutation -> refetch starts!
  let m4_fail = cache.settle_mutation_failure(m4, "e4", now_ms=15).unwrap()
  assert_eq(count_start_flights(m4_fail), 1)
  let (_, g3, f3) = extract_flight_token(m4_fail).unwrap()
  let _ = cache.flight_succeeded(key, g3, f3, 14, now_ms=16).unwrap()

  // Case 4: Mutation success WITH a server-confirmed base for `key` clears
  // staleness and deferred refetch -> zero redundant StartFlight!
  let (m5, _) = cache
    .begin_optimistic_mutation(
      [OptimisticKeyPatch::set_value(key, 99)],
      tag="m5-confirmed",
      now_ms=17,
    )
    .unwrap()
  assert_eq(cache.invalidate_exact(key, now_ms=18).unwrap(), [])
  let m5_ok = cache
    .settle_mutation_success(m5, [(key, 99, 8)], now_ms=19)
    .unwrap()
  assert_eq(count_start_flights(m5_ok), 0)
  assert_eq(cache.peek(key, now_ms=19).unwrap().confirmed_base, Some(99))
  assert_eq(cache.peek(key, now_ms=19).unwrap().is_stale, false)
}

///|
test "V7 Astra H5 (SWB2-017/021/023): over-budget flight_succeeded and page_flight_succeeded drain deferred flights immediately" {
  // Part A: flight_succeeded over byte budget with max_active_flights=1 MUST immediately
  // return StartFlight for the deferred observed key without extra cache activity!
  let cfg : CacheConfig = {
    ..CacheConfig::default(),
    max_active_flights: 1,
    max_charged_bytes: 100,
  }
  let cache : QueryCache[Int] = QueryCache::new(config=cfg)
  let opts : QueryOptions = {
    ..QueryOptions::default(),
    stale_time_ms: 100,
    tags: [QueryTag::new(partition="p", name="group")],
  }
  let k_a = make_key("p", "r", 1, [StrSeg("a")])
  let k_b = make_key("p", "r", 1, [StrSeg("b")])

  let (_, ea) = cache
    .observe(k_a, ObserverId::new("oa"), options=opts, now_ms=0)
    .unwrap()
  let (_, ga, fa) = extract_flight_token(ea).unwrap()
  let _ = cache.flight_succeeded(k_a, ga, fa, 10, charged_bytes=30, now_ms=1).unwrap()

  let (_, eb) = cache
    .observe(k_b, ObserverId::new("ob"), options=opts, now_ms=2)
    .unwrap()
  let (_, gb, fb) = extract_flight_token(eb).unwrap()
  let _ = cache.flight_succeeded(k_b, gb, fb, 20, charged_bytes=30, now_ms=3).unwrap()

  // Invalidate both -> max_active_flights=1 starts k_a and defers k_b.
  let inv_effs = cache
    .invalidate_tag(QueryTag::new(partition="p", name="group"), now_ms=4)
    .unwrap()
  assert_eq(count_start_flights(inv_effs), 1)
  let (started_k, ga2, fa2) = extract_flight_token(inv_effs).unwrap()
  assert_eq(started_k, k_a)
  assert_eq(cache.stats().active_flight_count, 1)

  // k_a completes over budget (80 bytes + 30 bytes on protected k_b = 110 > 100):
  // MUST keep k_a's prior SWR value (10), record AdmissionBudgetExceeded error,
  // notify k_a observers, AND immediately emit StartFlight for deferred k_b!
  let over_effs = cache
    .flight_succeeded(k_a, ga2, fa2, 999, charged_bytes=80, now_ms=5)
    .unwrap()
  let mut saw_notify_a = false
  let mut started_b_token : (Int, Int)? = None
  for eff in over_effs {
    match eff {
      NotifyObservers(key~, ..) => if key == k_a { saw_notify_a = true }
      StartFlight(key~, entry_gen~, flight_id~, ..) =>
        if key == k_b {
          started_b_token = Some((entry_gen, flight_id))
        }
      _ => ()
    }
  }
  assert_eq(saw_notify_a, true)
  let (gb2, fb2) = match started_b_token {
    Some(tok) => tok
    None => fail("deferred k_b was stranded after over-budget flight_succeeded on k_a")
  }
  let snap_a = cache.peek(k_a, now_ms=5).unwrap()
  assert_eq(snap_a.data, Some(10)) // SWR preserved
  assert_eq(snap_a.status, Success)
  match snap_a.last_error {
    Some(msg) => assert_eq(msg.contains("AdmissionBudgetExceeded"), true)
    None => fail("expected AdmissionBudgetExceeded last_error on k_a")
  }
  assert_eq(cache.stats().active_flight_count, 1) // k_b now active!
  assert_eq(cache.stats().used_charged_bytes, 60)

  // Deferred k_b finishes cleanly!
  let _ = cache.flight_succeeded(k_b, gb2, fb2, 21, charged_bytes=30, now_ms=6).unwrap()
  assert_eq(cache.peek(k_b, now_ms=6).unwrap().data, Some(21))
  assert_eq(cache.stats().active_flight_count, 0)

  // Part B: page_flight_succeeded over byte budget with max_active_flights=1 MUST also
  // immediately drain and return StartFlight for a deferred observed key!
  let k_pg = make_key("p", "r", 1, [StrSeg("pages")])
  let pg_effs = cache.fetch_page(k_pg, "c0", now_ms=7).unwrap()
  let mut pg_tok : (Int, Int)? = None
  for eff in pg_effs {
    match eff {
      StartPageFlight(key~, cursor~, entry_gen~, flight_id~) =>
        if key == k_pg && cursor == "c0" {
          pg_tok = Some((entry_gen, flight_id))
        }
      _ => ()
    }
  }
  let (gpg, fpg) = pg_tok.unwrap()
  // While k_pg page flight occupies the single active slot, invalidate k_b -> k_b is deferred!
  let inv_b = cache.invalidate_exact(k_b, now_ms=8).unwrap()
  assert_eq(count_start_flights(inv_b), 0)

  // k_pg page flight completes over budget (90 bytes + 60 protected > 100):
  // MUST record error on k_pg AND immediately start deferred k_b!
  let pg_over_effs = cache
    .page_flight_succeeded(
      k_pg,
      "c0",
      gpg,
      fpg,
      500,
      next_cursor=Some("c1"),
      charged_bytes=90,
      now_ms=9,
    )
    .unwrap()
  let mut started_b_after_page = false
  for eff in pg_over_effs {
    match eff {
      StartFlight(key~, ..) => if key == k_b { started_b_after_page = true }
      _ => ()
    }
  }
  assert_eq(started_b_after_page, true)
  let snap_pg = cache.peek(k_pg, now_ms=9).unwrap()
  assert_eq(snap_pg.status, Error)
  match snap_pg.last_error {
    Some(msg) => assert_eq(msg.contains("AdmissionBudgetExceeded"), true)
    None => fail("expected AdmissionBudgetExceeded last_error on k_pg")
  }
  assert_eq(cache.stats().active_flight_count, 1)
}
