///|
/// Pure MoonBit TEA `QueryCache[V]` reducer with canonical collision-safe lookup,
/// shared flight deduplication, generation/flight guards, injected monotonic
/// `staleTime`/`gcTime` SWR & GC, scoped exact/tag/prefix invalidation,
/// ordered optimistic patch rollback & write serialization, dependent query
/// gating & cycle detection, cursor-scoped bounded pagination, focus/reconnect
/// coalescing, and deterministic bounded eviction (`SWB2-016`..`SWB2-023`).
///
/// ZERO JS FFI, ZERO Promises, ZERO wall-clock globals, ZERO host handles.

///|
const MAX_I32 : Int = 2147483647

///|
/// Guarded caller wrapper delegating to formally verified `@proofs.elapsed_for_cache`
/// (`obligations_v2.mars::KernelElapsedTimeBoundary`).
fn v3_elapsed_for_cache(
  recorded : Int,
  now : Int,
  threshold : Int,
) -> (Int, Bool) {
  let safe_now = if now < 0 { 0 } else { now }
  let safe_rec = if recorded < 0 {
    0
  } else if recorded > safe_now {
    safe_now
  } else {
    recorded
  }
  let safe_threshold = if threshold < 0 { 0 } else { threshold }
  @proofs.elapsed_for_cache(safe_rec, safe_now, safe_threshold)
}

///|
/// Guarded caller wrapper delegating to formally verified `@proofs.admit_charged_bytes`
/// (`obligations_v2.mars::KernelByteBudgetAdmission`).
fn v3_admit_charged_bytes(
  used : Int,
  capacity : Int,
  incoming : Int,
) -> (Bool, Int) {
  if capacity < 0 || used < 0 || incoming < 0 || used > capacity {
    return (false, used)
  }
  @proofs.admit_charged_bytes(used, capacity, incoming)
}

///|
#derive(Eq)
priv enum MutationRunState {
  Queued
  InFlight
}

///|
priv struct PendingMutation[V] {
  id : MutationId
  tag : String
  affected_keys : Array[QueryKey]
  patches : Array[(QueryKey, (V?) -> V?)]
  charged_bytes : Int
  mut state : MutationRunState
}

///|
priv struct CacheEntry[V] {
  key : QueryKey
  key_hash : Int
  mut entry_gen : Int
  mut active_flight_id : Int?
  mut active_page_flights : Array[(String, Int)]
  mut status : EntryStatus
  mut confirmed_base : V?
  mut visible_value : V?
  mut base_charged_bytes : Int
  pages : Array[PageItem[V]]
  mut pages_charged_bytes : Int
  mut last_error : String?
  mut updated_at_ms : Int?
  mut invalidated : Bool
  mut deferred_fetch_reason : FetchReason?
  mut stale_time_ms : Int
  mut gc_time_ms : Int
  mut refetch_on_focus : Bool
  mut refetch_on_reconnect : Bool
  mut refetch_on_invalidate : Bool
  mut max_pages : Int
  mut tags : Array[QueryTag]
  observers : Array[ObserverId]
  waiters : Array[WaiterId]
  prefetch_pins : Array[PinId]
  mut idle_since_ms : Int?
  mut last_access_seq : Int
}

///|
fn[V] CacheEntry::has_owners(self : CacheEntry[V]) -> Bool {
  self.observers.length() > 0 ||
  self.waiters.length() > 0 ||
  self.prefetch_pins.length() > 0
}

///|
fn[V] CacheEntry::total_charged_bytes(self : CacheEntry[V]) -> Int {
  self.base_charged_bytes + self.pages_charged_bytes
}

///|
fn[V] CacheEntry::is_stale_at_with(
  self : CacheEntry[V],
  now_ms : Int,
  stale_time_ms : Int,
) -> Bool {
  if self.invalidated {
    return true
  }
  match self.updated_at_ms {
    None => true
    Some(rec) => {
      let safe_rec = if rec < 0 { 0 } else if rec > now_ms { now_ms } else { rec }
      let (_, reached) = v3_elapsed_for_cache(
        safe_rec,
        now_ms,
        stale_time_ms,
      )
      reached
    }
  }
}

///|
fn[V] CacheEntry::is_stale_at(self : CacheEntry[V], now_ms : Int) -> Bool {
  self.is_stale_at_with(now_ms, self.stale_time_ms)
}

///|
/// Pure TEA `QueryCache[V]` state container (`SWB2-016`..`SWB2-023`).
pub struct QueryCache[V] {
  priv config : CacheConfig
  priv hasher : (QueryKey) -> Int
  priv slots : Array[CacheEntry[V]?]
  priv buckets : Map[Int, Array[Int]]
  priv dep_edges : Array[(QueryKey, Array[QueryKey])]
  priv pending_mutations : Array[PendingMutation[V]]
  priv mut entry_count : Int
  priv mut used_charged_bytes : Int
  priv mut active_flight_count : Int
  priv mut next_entry_gen : Int
  priv mut next_flight_id : Int
  priv mut next_mutation_id : Int
  priv mut access_seq : Int
  priv mut visibility : VisibilityState
  priv mut connectivity : ConnectivityState
  priv mut pending_reconnect_refresh : Bool
  priv mut last_now_ms : Int
}

///|
fn clamp_non_neg(v : Int) -> Int {
  if v < 0 { 0 } else { v }
}

///|
fn normalize_config(cfg : CacheConfig) -> CacheConfig {
  {
    max_entries: clamp_non_neg(cfg.max_entries),
    max_pages_per_key: if cfg.max_pages_per_key < 1 {
      1
    } else {
      cfg.max_pages_per_key
    },
    max_charged_bytes: clamp_non_neg(cfg.max_charged_bytes),
    max_observers_per_entry: clamp_non_neg(cfg.max_observers_per_entry),
    max_active_flights: clamp_non_neg(cfg.max_active_flights),
    max_pending_mutations: clamp_non_neg(cfg.max_pending_mutations),
    max_tags_per_entry: clamp_non_neg(cfg.max_tags_per_entry),
    max_key_bytes: if cfg.max_key_bytes < 1 { 1 } else { cfg.max_key_bytes },
    default_stale_time_ms: clamp_non_neg(cfg.default_stale_time_ms),
    default_gc_time_ms: clamp_non_neg(cfg.default_gc_time_ms),
  }
}

///|
/// Creates a new pure `QueryCache[V]` with the default FNV-1a bucket hash.
pub fn[V] QueryCache::new(
  config~ : CacheConfig = CacheConfig::default(),
  visibility~ : VisibilityState = Visible,
  connectivity~ : ConnectivityState = Online,
) -> QueryCache[V] {
  QueryCache::with_hasher(
    default_key_hash,
    config~,
    visibility~,
    connectivity~,
  )
}

///|
/// Creates a new pure `QueryCache[V]` with an injected hash function (e.g. to test
/// hash-collision isolation under `SWB2-016`).
pub fn[V] QueryCache::with_hasher(
  hasher : (QueryKey) -> Int,
  config~ : CacheConfig = CacheConfig::default(),
  visibility~ : VisibilityState = Visible,
  connectivity~ : ConnectivityState = Online,
) -> QueryCache[V] {
  {
    config: normalize_config(config),
    hasher,
    slots: [],
    buckets: Map([]),
    dep_edges: [],
    pending_mutations: [],
    entry_count: 0,
    used_charged_bytes: 0,
    active_flight_count: 0,
    next_entry_gen: 1,
    next_flight_id: 1,
    next_mutation_id: 1,
    access_seq: 0,
    visibility,
    connectivity,
    pending_reconnect_refresh: false,
    last_now_ms: 0,
  }
}

///|
/// Returns the current resource accounting and signal state of the cache.
pub fn[V] QueryCache::stats(self : QueryCache[V]) -> CacheStats {
  {
    entry_count: self.entry_count,
    max_entries: self.config.max_entries,
    used_charged_bytes: self.used_charged_bytes,
    max_charged_bytes: self.config.max_charged_bytes,
    active_flight_count: self.active_flight_count,
    max_active_flights: self.config.max_active_flights,
    pending_mutation_count: self.pending_mutations.length(),
    max_pending_mutations: self.config.max_pending_mutations,
    visibility: self.visibility,
    connectivity: self.connectivity,
    last_now_ms: self.last_now_ms,
  }
}

///|
fn[V] QueryCache::advance_clock(
  self : QueryCache[V],
  now_ms : Int,
) -> Result[Unit, QueryError] {
  if now_ms < 0 {
    return Err(NegativeDuration(field="now_ms", value=now_ms))
  }
  if now_ms < self.last_now_ms {
    return Err(ClockRegression(previous_ms=self.last_now_ms, received_ms=now_ms))
  }
  self.last_now_ms = now_ms
  Ok(())
}

///|
fn[V] QueryCache::alloc_entry_gen(self : QueryCache[V]) -> Int {
  let g = self.next_entry_gen
  if self.next_entry_gen < MAX_I32 {
    self.next_entry_gen += 1
  }
  g
}

///|
fn[V] QueryCache::alloc_flight_id(self : QueryCache[V]) -> Int {
  let id = self.next_flight_id
  if self.next_flight_id < MAX_I32 {
    self.next_flight_id += 1
  }
  id
}

///|
fn[V] QueryCache::alloc_mutation_id(self : QueryCache[V]) -> MutationId {
  let id = self.next_mutation_id
  if self.next_mutation_id < MAX_I32 {
    self.next_mutation_id += 1
  }
  { id, }
}

///|
fn[V] QueryCache::next_seq(self : QueryCache[V]) -> Int {
  if self.access_seq < MAX_I32 {
    self.access_seq += 1
  }
  self.access_seq
}

///|
fn[V] QueryCache::validate_key_and_encode(
  self : QueryCache[V],
  key : QueryKey,
) -> Result[(QueryKey, String), QueryError] {
  if key.schema.is_empty() {
    return Err(InvalidKey("query schema must be non-empty"))
  }
  if key.decoder_version < 0 {
    return Err(InvalidKey("decoder_version must be non-negative"))
  }
  let canon = key.canonicalize()
  let enc = canon.canonical_encoding()
  if enc.length() > self.config.max_key_bytes {
    return Err(
      AdmissionBudgetExceeded(
        resource="key_bytes",
        requested=enc.length(),
        used=0,
        capacity=self.config.max_key_bytes,
      ),
    )
  }
  Ok((canon, enc))
}

///|
fn[V] QueryCache::validate_options(
  self : QueryCache[V],
  options : QueryOptions,
) -> Result[Array[QueryTag], QueryError] {
  if options.stale_time_ms < 0 {
    return Err(
      NegativeDuration(field="stale_time_ms", value=options.stale_time_ms),
    )
  }
  if options.gc_time_ms < 0 {
    return Err(NegativeDuration(field="gc_time_ms", value=options.gc_time_ms))
  }
  match options.max_pages {
    Some(mp) =>
      if mp < 1 {
        return Err(NegativeDuration(field="max_pages", value=mp))
      }
    None => ()
  }
  let canon_tags = canonicalize_tags(options.tags)
  if canon_tags.length() > self.config.max_tags_per_entry {
    return Err(
      AdmissionBudgetExceeded(
        resource="tags_per_entry",
        requested=canon_tags.length(),
        used=0,
        capacity=self.config.max_tags_per_entry,
      ),
    )
  }
  Ok(canon_tags)
}

///|
fn[V] QueryCache::resolve_max_pages(
  self : QueryCache[V],
  options : QueryOptions,
) -> Int {
  match options.max_pages {
    Some(mp) =>
      if mp < self.config.max_pages_per_key {
        mp
      } else {
        self.config.max_pages_per_key
      }
    None => self.config.max_pages_per_key
  }
}

///|
fn[V] QueryCache::find_slot_canon(
  self : QueryCache[V],
  canon_key : QueryKey,
) -> Int? {
  let h = (self.hasher)(canon_key)
  match self.buckets.get(h) {
    None => None
    Some(bucket) => {
      for slot_id in bucket {
        match self.slots[slot_id] {
          Some(entry) =>
            if entry.key == canon_key {
              return Some(slot_id)
            }
          None => ()
        }
      }
      None
    }
  }
}

///|
fn[V] QueryCache::insert_entry(
  self : QueryCache[V],
  entry : CacheEntry[V],
) -> Int {
  let mut slot_id = -1
  let n = self.slots.length()
  let mut i = 0
  while i < n {
    match self.slots[i] {
      None => {
        slot_id = i
        break
      }
      Some(_) => ()
    }
    i += 1
  }
  if slot_id < 0 {
    slot_id = n
    self.slots.push(Some(entry))
  } else {
    self.slots[slot_id] = Some(entry)
  }
  let h = entry.key_hash
  match self.buckets.get(h) {
    Some(bucket) => bucket.push(slot_id)
    None => self.buckets.set(h, [slot_id])
  }
  self.entry_count += 1
  slot_id
}

///|
fn[V] QueryCache::remove_slot(self : QueryCache[V], slot_id : Int) -> Unit {
  match self.slots[slot_id] {
    None => ()
    Some(entry) => {
      let reclaimed = entry.total_charged_bytes()
      if reclaimed >= self.used_charged_bytes {
        self.used_charged_bytes = 0
      } else {
        self.used_charged_bytes -= reclaimed
      }
      match entry.active_flight_id {
        Some(_) =>
          if self.active_flight_count > 0 {
            self.active_flight_count -= 1
          }
        None => ()
      }
      let pf_count = entry.active_page_flights.length()
      if pf_count >= self.active_flight_count {
        self.active_flight_count = 0
      } else {
        self.active_flight_count -= pf_count
      }
      match self.buckets.get(entry.key_hash) {
        Some(bucket) => {
          let next_bucket : Array[Int] = []
          for sid in bucket {
            if sid != slot_id {
              next_bucket.push(sid)
            }
          }
          if next_bucket.is_empty() {
            self.buckets.remove(entry.key_hash)
          } else {
            self.buckets.set(entry.key_hash, next_bucket)
          }
        }
        None => ()
      }
      self.slots[slot_id] = None
      if self.entry_count > 0 {
        self.entry_count -= 1
      }
    }
  }
}

///|
fn[V] QueryCache::live_slots_sorted(self : QueryCache[V]) -> Array[Int] {
  let pairs : Array[(Int, QueryKey)] = []
  let n = self.slots.length()
  let mut i = 0
  while i < n {
    match self.slots[i] {
      Some(entry) => pairs.push((i, entry.key))
      None => ()
    }
    i += 1
  }
  let sorted = stable_sort_by(pairs, fn(a, b) { query_key_compare(a.1, b.1) })
  let out : Array[Int] = []
  for p in sorted {
    out.push(p.0)
  }
  out
}

///|
fn[V] QueryCache::has_pending_mutation_for_key(
  self : QueryCache[V],
  canon_key : QueryKey,
) -> Bool {
  for m in self.pending_mutations {
    for k in m.affected_keys {
      if k == canon_key {
        return true
      }
    }
  }
  false
}

///|
fn[V] QueryCache::pending_patch_count_for_key(
  self : QueryCache[V],
  canon_key : QueryKey,
) -> Int {
  let mut count = 0
  for m in self.pending_mutations {
    for k in m.affected_keys {
      if k == canon_key {
        count += 1
      }
    }
  }
  count
}

///|
fn[V] QueryCache::is_entry_protected(
  self : QueryCache[V],
  entry : CacheEntry[V],
) -> Bool {
  entry.has_owners() ||
  entry.active_flight_id != None ||
  !entry.active_page_flights.is_empty() ||
  self.has_pending_mutation_for_key(entry.key)
}

///|
fn keys_contain(keys : Array[QueryKey], target : QueryKey) -> Bool {
  for k in keys {
    if k == target {
      return true
    }
  }
  false
}

///|
fn keys_overlap(a : Array[QueryKey], b : Array[QueryKey]) -> Bool {
  for ka in a {
    if keys_contain(b, ka) {
      return true
    }
  }
  false
}

///|
/// Collects all unprotected idle entry slots (excluding `excluded_keys`), sorted
/// deterministically by `(last_access_seq ASC, key LEX ASC)`.
fn[V] QueryCache::evictable_slots_ordered(
  self : QueryCache[V],
  excluded_keys : Array[QueryKey],
) -> Array[(Int, Int, QueryKey, Int)] {
  let candidates : Array[(Int, Int, QueryKey, Int)] = []
  let n = self.slots.length()
  let mut i = 0
  while i < n {
    match self.slots[i] {
      Some(entry) =>
        if !self.is_entry_protected(entry) &&
          !keys_contain(excluded_keys, entry.key) {
          candidates.push(
            (i, entry.last_access_seq, entry.key, entry.total_charged_bytes()),
          )
        }
      None => ()
    }
    i += 1
  }
  stable_sort_by(candidates, fn(a, b) {
    if a.1 < b.1 {
      -1
    } else if a.1 > b.1 {
      1
    } else {
      query_key_compare(a.2, b.2)
    }
  })
}

///|
/// Atomically verifies and performs deterministic LRU + lexical eviction of
/// unprotected idle entries to satisfy `need_new_entries` and `incoming_bytes`.
/// If budgets still cannot be met, evicts NOTHING and returns `Err(AdmissionBudgetExceeded)`.
fn[V] QueryCache::ensure_budget_and_evict(
  self : QueryCache[V],
  need_new_entries : Int,
  incoming_bytes : Int,
  base_used_bytes : Int,
  excluded_keys : Array[QueryKey],
) -> Result[Unit, QueryError] {
  if incoming_bytes < 0 {
    return Err(
      NegativeDuration(field="charged_bytes", value=incoming_bytes),
    )
  }
  if need_new_entries > self.config.max_entries {
    return Err(
      AdmissionBudgetExceeded(
        resource="entries",
        requested=need_new_entries,
        used=self.entry_count,
        capacity=self.config.max_entries,
      ),
    )
  }
  if incoming_bytes > self.config.max_charged_bytes {
    return Err(
      AdmissionBudgetExceeded(
        resource="charged_bytes",
        requested=incoming_bytes,
        used=base_used_bytes,
        capacity=self.config.max_charged_bytes,
      ),
    )
  }
  let evictable = self.evictable_slots_ordered(excluded_keys)
  let need_free_entries = if self.entry_count + need_new_entries >
    self.config.max_entries {
    self.entry_count + need_new_entries - self.config.max_entries
  } else {
    0
  }
  if need_free_entries > evictable.length() {
    return Err(
      AdmissionBudgetExceeded(
        resource="entries",
        requested=need_new_entries,
        used=self.entry_count,
        capacity=self.config.max_entries,
      ),
    )
  }
  // Simulate eviction to verify charged-byte feasibility before modifying state.
  let mut sim_used = base_used_bytes
  let mut sim_evict_count = 0
  let total_candidates = evictable.length()
  while sim_evict_count < total_candidates {
    let entries_ok = sim_evict_count >= need_free_entries
    let (bytes_ok, _) = v3_admit_charged_bytes(
      sim_used,
      self.config.max_charged_bytes,
      incoming_bytes,
    )
    if entries_ok && bytes_ok {
      break
    }
    let freed = evictable[sim_evict_count].3
    if freed >= sim_used {
      sim_used = 0
    } else {
      sim_used -= freed
    }
    sim_evict_count += 1
  }
  let (final_bytes_ok, _) = v3_admit_charged_bytes(
    sim_used,
    self.config.max_charged_bytes,
    incoming_bytes,
  )
  if !final_bytes_ok {
    return Err(
      AdmissionBudgetExceeded(
        resource="charged_bytes",
        requested=incoming_bytes,
        used=base_used_bytes,
        capacity=self.config.max_charged_bytes,
      ),
    )
  }
  // Commit exact simulated evictions in deterministic LRU + lexical order.
  let mut i = 0
  while i < sim_evict_count {
    self.remove_slot(evictable[i].0)
    i += 1
  }
  Ok(())
}

///|
fn[V] QueryCache::recompute_entry_visible(
  self : QueryCache[V],
  entry : CacheEntry[V],
) -> Unit {
  let mut cur = entry.confirmed_base
  for m in self.pending_mutations {
    for pair in m.patches {
      if pair.0 == entry.key {
        cur = (pair.1)(cur)
      }
    }
  }
  entry.visible_value = cur
}

///|
fn[V] QueryCache::snapshot_of_entry(
  self : QueryCache[V],
  entry : CacheEntry[V],
  now_ms : Int,
) -> QuerySnapshot[V] {
  let fetching = match entry.active_flight_id {
    Some(_) => true
    None => entry.active_page_flights.length() > 0
  }
  {
    key: entry.key,
    status: entry.status,
    fetch_status: if fetching { Fetching } else { Idle },
    data: entry.visible_value,
    confirmed_base: entry.confirmed_base,
    is_stale: entry.is_stale_at(now_ms),
    last_error: entry.last_error,
    updated_at_ms: entry.updated_at_ms,
    entry_gen: entry.entry_gen,
    active_flight_id: entry.active_flight_id,
    observer_count: entry.observers.length(),
    waiter_count: entry.waiters.length(),
    pin_count: entry.prefetch_pins.length(),
    pending_patch_count: self.pending_patch_count_for_key(entry.key),
    page_count: entry.pages.length(),
  }
}

///|
fn[V] QueryCache::make_new_entry(
  self : QueryCache[V],
  canon_key : QueryKey,
  options : QueryOptions,
  canon_tags : Array[QueryTag],
) -> CacheEntry[V] {
  {
    key: canon_key,
    key_hash: (self.hasher)(canon_key),
    entry_gen: self.alloc_entry_gen(),
    active_flight_id: None,
    active_page_flights: [],
    status: Pending,
    confirmed_base: None,
    visible_value: None,
    base_charged_bytes: 0,
    pages: [],
    pages_charged_bytes: 0,
    last_error: None,
    updated_at_ms: None,
    invalidated: false,
    deferred_fetch_reason: None,
    stale_time_ms: options.stale_time_ms,
    gc_time_ms: options.gc_time_ms,
    refetch_on_focus: options.refetch_on_focus,
    refetch_on_reconnect: options.refetch_on_reconnect,
    refetch_on_invalidate: options.refetch_on_invalidate,
    max_pages: self.resolve_max_pages(options),
    tags: canon_tags,
    observers: [],
    waiters: [],
    prefetch_pins: [],
    idle_since_ms: None,
    last_access_seq: self.next_seq(),
  }
}

///|
fn[V] QueryCache::update_entry_options(
  self : QueryCache[V],
  entry : CacheEntry[V],
  options : QueryOptions,
  canon_tags : Array[QueryTag],
) -> Unit {
  entry.stale_time_ms = options.stale_time_ms
  entry.gc_time_ms = options.gc_time_ms
  entry.refetch_on_focus = options.refetch_on_focus
  entry.refetch_on_reconnect = options.refetch_on_reconnect
  entry.refetch_on_invalidate = options.refetch_on_invalidate
  entry.max_pages = self.resolve_max_pages(options)
  if !canon_tags.is_empty() {
    let merged = entry.tags.copy()
    for t in canon_tags {
      merged.push(t)
    }
    let next_tags = canonicalize_tags(merged)
    if next_tags.length() <= self.config.max_tags_per_entry {
      entry.tags = next_tags
    } else {
      entry.tags = canon_tags
    }
  }
}

///|
fn[V] record_deferred_fetch(
  entry : CacheEntry[V],
  reason : FetchReason,
) -> Unit {
  match entry.deferred_fetch_reason {
    None => entry.deferred_fetch_reason = Some(reason)
    Some(FocusReconnect) =>
      if reason != FocusReconnect {
        entry.deferred_fetch_reason = Some(reason)
      }
    Some(_) => ()
  }
}

///|
fn[V] QueryCache::try_start_flight(
  self : QueryCache[V],
  entry : CacheEntry[V],
  reason : FetchReason,
  effects : Array[QueryEffect[V]],
) -> Result[Bool, QueryError] {
  match entry.active_flight_id {
    Some(_) => {
      entry.deferred_fetch_reason = None
      return Ok(false)
    }
    None => ()
  }
  if !self.are_dependencies_resolved(entry.key) {
    return Ok(false)
  }
  if self.has_pending_mutation_for_key(entry.key) {
    if entry.has_owners() {
      record_deferred_fetch(entry, reason)
    }
    return Ok(false)
  }
  if self.active_flight_count >= self.config.max_active_flights {
    return Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=self.active_flight_count,
        capacity=self.config.max_active_flights,
      ),
    )
  }
  let fid = self.alloc_flight_id()
  entry.active_flight_id = Some(fid)
  entry.deferred_fetch_reason = None
  self.active_flight_count += 1
  effects.push(
    StartFlight(key=entry.key, entry_gen=entry.entry_gen, flight_id=fid, reason~),
  )
  Ok(true)
}

///|
/// Starts a flight when capacity and gates allow; otherwise records a deferred
/// refetch reason on `entry` without aborting batch transitions (`SWB2-017`,
/// `SWB2-019`, `SWB2-022`, `SWB2-023`).
fn[V] QueryCache::try_start_or_defer_flight(
  self : QueryCache[V],
  entry : CacheEntry[V],
  reason : FetchReason,
  effects : Array[QueryEffect[V]],
) -> Bool {
  match entry.active_flight_id {
    Some(_) => {
      entry.deferred_fetch_reason = None
      return false
    }
    None => ()
  }
  if !self.are_dependencies_resolved(entry.key) {
    return false
  }
  if self.has_pending_mutation_for_key(entry.key) {
    if entry.has_owners() {
      record_deferred_fetch(entry, reason)
    }
    return false
  }
  if self.active_flight_count >= self.config.max_active_flights {
    if entry.has_owners() {
      record_deferred_fetch(entry, reason)
    }
    return false
  }
  let fid = self.alloc_flight_id()
  entry.active_flight_id = Some(fid)
  entry.deferred_fetch_reason = None
  self.active_flight_count += 1
  effects.push(
    StartFlight(key=entry.key, entry_gen=entry.entry_gen, flight_id=fid, reason~),
  )
  true
}

///|
fn[V] QueryCache::cancel_entry_flights(
  self : QueryCache[V],
  entry : CacheEntry[V],
  effects : Array[QueryEffect[V]],
) -> Unit {
  let old_gen = entry.entry_gen
  let mut cancelled_any = false
  match entry.active_flight_id {
    Some(fid) => {
      entry.active_flight_id = None
      if self.active_flight_count > 0 {
        self.active_flight_count -= 1
      }
      effects.push(CancelFlight(key=entry.key, entry_gen=old_gen, flight_id=fid))
      cancelled_any = true
    }
    None => ()
  }
  if !entry.active_page_flights.is_empty() {
    let pfs = entry.active_page_flights
    entry.active_page_flights = []
    for pf in pfs {
      if self.active_flight_count > 0 {
        self.active_flight_count -= 1
      }
      effects.push(
        CancelPageFlight(
          key=entry.key,
          cursor=pf.0,
          entry_gen=old_gen,
          flight_id=pf.1,
        ),
      )
    }
    cancelled_any = true
  }
  if cancelled_any {
    entry.entry_gen = self.alloc_entry_gen()
  }
}

///|
fn[V] QueryCache::default_options(self : QueryCache[V]) -> QueryOptions {
  {
    stale_time_ms: self.config.default_stale_time_ms,
    gc_time_ms: self.config.default_gc_time_ms,
    refetch_on_focus: true,
    refetch_on_reconnect: true,
    refetch_on_invalidate: true,
    tags: [],
    max_pages: None,
  }
}

///|
/// Dependency registry helpers (`SWB2-021`).
fn[V] QueryCache::direct_dependencies_with_override(
  self : QueryCache[V],
  key : QueryKey,
  override_child : QueryKey?,
  override_parents : Array[QueryKey],
) -> Array[QueryKey] {
  match override_child {
    Some(oc) => if oc == key { return override_parents }
    None => ()
  }
  for edge in self.dep_edges {
    if edge.0 == key {
      return edge.1
    }
  }
  []
}

///|
fn[V] QueryCache::detect_cycle_dfs(
  self : QueryCache[V],
  current : QueryKey,
  path : Array[QueryKey],
  visited : Array[QueryKey],
  override_child : QueryKey?,
  override_parents : Array[QueryKey],
) -> Array[QueryKey]? {
  let parents = self.direct_dependencies_with_override(
    current,
    override_child,
    override_parents,
  )
  for p in parents {
    let plen = path.length()
    let mut idx = 0
    while idx < plen {
      if path[idx] == p {
        let chain : Array[QueryKey] = []
        let mut j = idx
        while j < plen {
          chain.push(path[j])
          j += 1
        }
        chain.push(p)
        return Some(chain)
      }
      idx += 1
    }
    if !keys_contain(visited, p) {
      path.push(p)
      match
        self.detect_cycle_dfs(
          p,
          path,
          visited,
          override_child,
          override_parents,
        ) {
        Some(chain) => return Some(chain)
        None => ()
      }
      let _ = path.pop()
      visited.push(p)
    }
  }
  None
}

///|
/// Registers dependent query edges `child -> parents` (`SWB2-021`).
/// Deterministically detects cycles without mutating state or emitting I/O.
pub fn[V] QueryCache::register_dependencies(
  self : QueryCache[V],
  child : QueryKey,
  parents : Array[QueryKey],
) -> Result[Unit, QueryError] {
  let (canon_child, _) = match self.validate_key_and_encode(child) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let canon_parents : Array[QueryKey] = []
  for p in parents {
    let (cp, _) = match self.validate_key_and_encode(p) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if !keys_contain(canon_parents, cp) {
      canon_parents.push(cp)
    }
  }
  let path = [canon_child]
  let visited : Array[QueryKey] = []
  match
    self.detect_cycle_dfs(
      canon_child,
      path,
      visited,
      Some(canon_child),
      canon_parents,
    ) {
    Some(chain) => return Err(CycleDetected(chain))
    None => ()
  }
  let n = self.dep_edges.length()
  let mut i = 0
  while i < n {
    if self.dep_edges[i].0 == canon_child {
      self.dep_edges[i] = (canon_child, canon_parents)
      return Ok(())
    }
    i += 1
  }
  self.dep_edges.push((canon_child, canon_parents))
  Ok(())
}

///|
/// Evaluates a registered or ad-hoc dependency specification for cycles (`SWB2-021`).
pub fn[V] QueryCache::validate_dependency_graph(
  self : QueryCache[V],
  root : QueryKey,
  extra_edges~ : Array[(QueryKey, Array[QueryKey])] = [],
) -> Result[Unit, QueryError] {
  let (canon_root, _) = match self.validate_key_and_encode(root) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  // Merge existing edges with extra_edges without mutating self.
  let merged : Array[(QueryKey, Array[QueryKey])] = self.dep_edges.copy()
  for pair in extra_edges {
    let (c, _) = match self.validate_key_and_encode(pair.0) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let ps : Array[QueryKey] = []
    for p in pair.1 {
      let (cp, _) = match self.validate_key_and_encode(p) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      if !keys_contain(ps, cp) {
        ps.push(cp)
      }
    }
    let mut replaced = false
    let mlen = merged.length()
    let mut i = 0
    while i < mlen {
      if merged[i].0 == c {
        merged[i] = (c, ps)
        replaced = true
        break
      }
      i += 1
    }
    if !replaced {
      merged.push((c, ps))
    }
  }
  fn lookup(k : QueryKey) -> Array[QueryKey] {
    for edge in merged {
      if edge.0 == k {
        return edge.1
      }
    }
    []
  }
  fn dfs(
    cur : QueryKey,
    path : Array[QueryKey],
    visited : Array[QueryKey],
  ) -> Array[QueryKey]? {
    for p in lookup(cur) {
      let plen = path.length()
      let mut idx = 0
      while idx < plen {
        if path[idx] == p {
          let chain : Array[QueryKey] = []
          let mut j = idx
          while j < plen {
            chain.push(path[j])
            j += 1
          }
          chain.push(p)
          return Some(chain)
        }
        idx += 1
      }
      if !keys_contain(visited, p) {
        path.push(p)
        match dfs(p, path, visited) {
          Some(chain) => return Some(chain)
          None => ()
        }
        let _ = path.pop()
        visited.push(p)
      }
    }
    None
  }
  match dfs(canon_root, [canon_root], []) {
    Some(chain) => Err(CycleDetected(chain))
    None => Ok(())
  }
}

///|
/// Returns true iff all registered transitive dependencies of `key` currently have
/// settled successful data in the cache (`SWB2-021`).
pub fn[V] QueryCache::are_dependencies_resolved(
  self : QueryCache[V],
  key : QueryKey,
) -> Bool {
  let canon = key.canonicalize()
  let visited : Array[QueryKey] = [canon]
  let stack : Array[QueryKey] = self.direct_dependencies_with_override(
    canon,
    None,
    [],
  ).copy()
  while !stack.is_empty() {
    let dep = match stack.pop() {
      Some(k) => k
      None => break
    }
    if keys_contain(visited, dep) {
      continue
    }
    visited.push(dep)
    match self.find_slot_canon(dep) {
      None => return false
      Some(sid) =>
        match self.slots[sid] {
          None => return false
          Some(entry) => {
            let has_val = match entry.confirmed_base {
              Some(_) => true
              None => entry.pages.length() > 0
            }
            if entry.status != Success || !has_val {
              return false
            }
          }
        }
    }
    let next_deps = self.direct_dependencies_with_override(dep, None, [])
    for nd in next_deps {
      if !keys_contain(visited, nd) {
        stack.push(nd)
      }
    }
  }
  true
}

///|
/// Side-effect-free inspection of a cache entry at `now_ms`.
pub fn[V] QueryCache::peek(
  self : QueryCache[V],
  key : QueryKey,
  now_ms~ : Int = self.last_now_ms,
) -> QuerySnapshot[V]? {
  let canon = key.canonicalize()
  match self.find_slot_canon(canon) {
    None => None
    Some(sid) =>
      match self.slots[sid] {
        None => None
        Some(entry) => Some(self.snapshot_of_entry(entry, now_ms))
      }
  }
}

///|
/// Attaches an observer to `key`, coalescing onto any active flight or scheduling
/// at most one initial / stale-revalidation flight (`SWB2-016`, `SWB2-017`, `SWB2-018`).
pub fn[V] QueryCache::observe(
  self : QueryCache[V],
  key : QueryKey,
  observer : ObserverId,
  options~ : QueryOptions = self.default_options(),
  now_ms~ : Int,
) -> Result[(QuerySnapshot[V], Array[QueryEffect[V]]), QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (canon_key, _) = match self.validate_key_and_encode(key) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let canon_tags = match self.validate_options(options) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match self.validate_dependency_graph(canon_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Pre-validate observer and flight capacity BEFORE evicting, inserting, or mutating.
  let existing_slot = self.find_slot_canon(canon_key)
  let mut already = false
  let mut need_flight = false
  match existing_slot {
    Some(sid) =>
      match self.slots[sid] {
        Some(entry) => {
          for o in entry.observers {
            if o == observer {
              already = true
              break
            }
          }
          if !already &&
            entry.observers.length() >= self.config.max_observers_per_entry {
            return Err(
              AdmissionBudgetExceeded(
                resource="observers_per_entry",
                requested=1,
                used=entry.observers.length(),
                capacity=self.config.max_observers_per_entry,
              ),
            )
          }
          let has_data = match entry.confirmed_base {
            Some(_) => true
            None => false
          }
          if entry.active_flight_id == None &&
            (!has_data || entry.is_stale_at_with(now_ms, options.stale_time_ms)) {
            need_flight = true
          }
        }
        None => return Err(InvalidKey("internal slot missing"))
      }
    None => {
      if self.config.max_observers_per_entry < 1 {
        return Err(
          AdmissionBudgetExceeded(
            resource="observers_per_entry",
            requested=1,
            used=0,
            capacity=self.config.max_observers_per_entry,
          ),
        )
      }
      need_flight = true
    }
  }
  let can_start_now = need_flight &&
    self.are_dependencies_resolved(canon_key) &&
    !self.has_pending_mutation_for_key(canon_key)
  if can_start_now && self.active_flight_count >= self.config.max_active_flights {
    return Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=self.active_flight_count,
        capacity=self.config.max_active_flights,
      ),
    )
  }
  let slot_id = match existing_slot {
    Some(sid) => sid
    None => {
      match self.ensure_budget_and_evict(1, 0, self.used_charged_bytes, []) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let entry = self.make_new_entry(canon_key, options, canon_tags)
      self.insert_entry(entry)
    }
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Err(InvalidKey("internal slot missing"))
  }
  if !already {
    entry.observers.push(observer)
  }
  self.update_entry_options(entry, options, canon_tags)
  entry.idle_since_ms = None
  entry.last_access_seq = self.next_seq()
  let effects : Array[QueryEffect[V]] = []
  let has_data = match entry.confirmed_base {
    Some(_) => true
    None => false
  }
  if !has_data {
    match self.try_start_flight(entry, Initial, effects) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  } else if entry.is_stale_at(now_ms) {
    match self.try_start_flight(entry, StaleRevalidate, effects) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok((self.snapshot_of_entry(entry, now_ms), effects))
}

///|
/// Reads an entry at monotonic `now_ms`, applying `staleTime` SWR semantics:
/// returns cached data before `staleTime` with zero refresh, or returns stale data
/// and schedules at most one background revalidation at or after `staleTime` (`SWB2-018`).
pub fn[V] QueryCache::read(
  self : QueryCache[V],
  key : QueryKey,
  now_ms~ : Int,
) -> Result[(QuerySnapshot[V]?, Array[QueryEffect[V]]), QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (canon_key, _) = match self.validate_key_and_encode(key) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return Ok((None, []))
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok((None, []))
  }
  let need_flight = entry.active_flight_id == None && entry.is_stale_at(now_ms)
  let can_start_now = need_flight &&
    self.are_dependencies_resolved(canon_key) &&
    !self.has_pending_mutation_for_key(canon_key)
  if can_start_now && self.active_flight_count >= self.config.max_active_flights {
    return Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=self.active_flight_count,
        capacity=self.config.max_active_flights,
      ),
    )
  }
  entry.last_access_seq = self.next_seq()
  let effects : Array[QueryEffect[V]] = []
  if entry.is_stale_at(now_ms) {
    let reason = match entry.confirmed_base {
      Some(_) => StaleRevalidate
      None => Initial
    }
    match self.try_start_flight(entry, reason, effects) {
      Ok(started) => if started { entry.idle_since_ms = None }
      Err(e) => return Err(e)
    }
  }
  Ok((Some(self.snapshot_of_entry(entry, now_ms)), effects))
}

///|
/// Attaches an imperative waiter that coalesces onto the current flight and keeps
/// it alive until settlement even if observers detach (`SWB2-017`).
pub fn[V] QueryCache::add_waiter(
  self : QueryCache[V],
  key : QueryKey,
  waiter : WaiterId,
  options~ : QueryOptions = self.default_options(),
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (canon_key, _) = match self.validate_key_and_encode(key) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let canon_tags = match self.validate_options(options) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match self.validate_dependency_graph(canon_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let existing_slot = self.find_slot_canon(canon_key)
  let need_flight = match existing_slot {
    Some(sid) =>
      match self.slots[sid] {
        Some(entry) =>
          entry.active_flight_id == None &&
          (match entry.confirmed_base {
            None => true
            Some(_) => entry.is_stale_at_with(now_ms, options.stale_time_ms)
          })
        None => true
      }
    None => true
  }
  let can_start_now = need_flight &&
    self.are_dependencies_resolved(canon_key) &&
    !self.has_pending_mutation_for_key(canon_key)
  if can_start_now && self.active_flight_count >= self.config.max_active_flights {
    return Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=self.active_flight_count,
        capacity=self.config.max_active_flights,
      ),
    )
  }
  let slot_id = match existing_slot {
    Some(sid) => sid
    None => {
      match self.ensure_budget_and_evict(1, 0, self.used_charged_bytes, []) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let entry = self.make_new_entry(canon_key, options, canon_tags)
      self.insert_entry(entry)
    }
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  let mut present = false
  for w in entry.waiters {
    if w == waiter {
      present = true
      break
    }
  }
  if !present {
    entry.waiters.push(waiter)
  }
  self.update_entry_options(entry, options, canon_tags)
  entry.idle_since_ms = None
  entry.last_access_seq = self.next_seq()
  let effects : Array[QueryEffect[V]] = []
  let need_fetch = match entry.confirmed_base {
    None => true
    Some(_) => entry.is_stale_at(now_ms)
  }
  if need_fetch {
    let reason = match entry.confirmed_base {
      None => Initial
      Some(_) => StaleRevalidate
    }
    match self.try_start_flight(entry, reason, effects) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(effects)
}

///|
/// Starts or joins a flight via a retained prefetch pin (`SWB2-017`).
pub fn[V] QueryCache::prefetch(
  self : QueryCache[V],
  key : QueryKey,
  pin : PinId,
  options~ : QueryOptions = self.default_options(),
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (canon_key, _) = match self.validate_key_and_encode(key) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let canon_tags = match self.validate_options(options) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match self.validate_dependency_graph(canon_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let existing_slot = self.find_slot_canon(canon_key)
  let need_flight = match existing_slot {
    Some(sid) =>
      match self.slots[sid] {
        Some(entry) =>
          entry.active_flight_id == None &&
          (match entry.confirmed_base {
            None => true
            Some(_) => entry.is_stale_at_with(now_ms, options.stale_time_ms)
          })
        None => true
      }
    None => true
  }
  let can_start_now = need_flight &&
    self.are_dependencies_resolved(canon_key) &&
    !self.has_pending_mutation_for_key(canon_key)
  if can_start_now && self.active_flight_count >= self.config.max_active_flights {
    return Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=self.active_flight_count,
        capacity=self.config.max_active_flights,
      ),
    )
  }
  let slot_id = match existing_slot {
    Some(sid) => sid
    None => {
      match self.ensure_budget_and_evict(1, 0, self.used_charged_bytes, []) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let entry = self.make_new_entry(canon_key, options, canon_tags)
      self.insert_entry(entry)
    }
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  let mut present = false
  for p in entry.prefetch_pins {
    if p == pin {
      present = true
      break
    }
  }
  if !present {
    entry.prefetch_pins.push(pin)
  }
  self.update_entry_options(entry, options, canon_tags)
  entry.idle_since_ms = None
  entry.last_access_seq = self.next_seq()
  let effects : Array[QueryEffect[V]] = []
  let need_fetch = match entry.confirmed_base {
    None => true
    Some(_) => entry.is_stale_at(now_ms)
  }
  if need_fetch {
    match self.try_start_flight(entry, Prefetch, effects) {
      Ok(_) => ()
      Err(e) => return Err(e)
    }
  }
  Ok(effects)
}

///|
fn[V] QueryCache::after_owner_removed(
  self : QueryCache[V],
  entry : CacheEntry[V],
  now_ms : Int,
  effects : Array[QueryEffect[V]],
) -> Unit {
  if entry.observers.is_empty() {
    match entry.deferred_fetch_reason {
      Some(Invalidation) | Some(FocusReconnect) =>
        entry.deferred_fetch_reason = None
      _ => ()
    }
  }
  if !entry.has_owners() {
    entry.deferred_fetch_reason = None
    self.cancel_entry_flights(entry, effects)
    if !self.has_pending_mutation_for_key(entry.key) {
      entry.idle_since_ms = Some(now_ms)
    }
  }
}

///|
fn[V] QueryCache::detach_observer_raw(
  self : QueryCache[V],
  canon_key : QueryKey,
  observer : ObserverId,
  now_ms : Int,
  effects : Array[QueryEffect[V]],
) -> Unit {
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return
  }
  let kept : Array[ObserverId] = []
  for o in entry.observers {
    if o != observer {
      kept.push(o)
    }
  }
  entry.observers.clear()
  for o in kept {
    entry.observers.push(o)
  }
  self.after_owner_removed(entry, now_ms, effects)
}

///|
/// Detaches an observer. Keeps any active flight alive while other observers,
/// waiters, or prefetch pins remain; emits exactly one `CancelFlight` when
/// the final owner leaves (`SWB2-017`).
pub fn[V] QueryCache::detach_observer(
  self : QueryCache[V],
  key : QueryKey,
  observer : ObserverId,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_key = key.canonicalize()
  let prev_flights = self.active_flight_count
  let effects : Array[QueryEffect[V]] = []
  self.detach_observer_raw(canon_key, observer, now_ms, effects)
  if self.active_flight_count < prev_flights {
    self.drain_deferred_flights(now_ms, effects)
  }
  Ok(effects)
}

///|
/// Removes an imperative waiter; cancels flight if it was the final owner (`SWB2-017`).
pub fn[V] QueryCache::remove_waiter(
  self : QueryCache[V],
  key : QueryKey,
  waiter : WaiterId,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_key = key.canonicalize()
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return Ok([])
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  let prev_flights = self.active_flight_count
  let kept : Array[WaiterId] = []
  for w in entry.waiters {
    if w != waiter {
      kept.push(w)
    }
  }
  entry.waiters.clear()
  for w in kept {
    entry.waiters.push(w)
  }
  let effects : Array[QueryEffect[V]] = []
  self.after_owner_removed(entry, now_ms, effects)
  if self.active_flight_count < prev_flights {
    self.drain_deferred_flights(now_ms, effects)
  }
  Ok(effects)
}

///|
/// Releases/cancels a prefetch pin; aborts the active flight once the final owner leaves (`SWB2-017`).
pub fn[V] QueryCache::cancel_prefetch(
  self : QueryCache[V],
  key : QueryKey,
  pin : PinId,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_key = key.canonicalize()
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return Ok([])
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  let prev_flights = self.active_flight_count
  let kept : Array[PinId] = []
  for p in entry.prefetch_pins {
    if p != pin {
      kept.push(p)
    }
  }
  entry.prefetch_pins.clear()
  for p in kept {
    entry.prefetch_pins.push(p)
  }
  let effects : Array[QueryEffect[V]] = []
  self.after_owner_removed(entry, now_ms, effects)
  if self.active_flight_count < prev_flights {
    self.drain_deferred_flights(now_ms, effects)
  }
  Ok(effects)
}

///|
/// Rebinds an observer from `old_key` to `new_key` in one transition (e.g. when a
/// dependent query's input or filter changes, `SWB2-021`).
pub fn[V] QueryCache::rebind_observer(
  self : QueryCache[V],
  observer : ObserverId,
  old_key : QueryKey,
  new_key : QueryKey,
  options~ : QueryOptions = self.default_options(),
  now_ms~ : Int,
) -> Result[(QuerySnapshot[V], Array[QueryEffect[V]]), QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (canon_new, _) = match self.validate_key_and_encode(new_key) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match self.validate_options(options) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  match self.validate_dependency_graph(canon_new) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_old = old_key.canonicalize()
  if canon_old == canon_new {
    return self.observe(new_key, observer, options~, now_ms~)
  }
  // Pre-validate `new_key` admission accounting for resources freed by detaching `old_key`,
  // so `rebind_observer` never returns `Err` after emitting a `CancelFlight` on `old_key`.
  let mut freed_flights = 0
  let mut old_becomes_evictable = false
  match self.find_slot_canon(canon_old) {
    Some(old_sid) =>
      match self.slots[old_sid] {
        Some(old_entry) => {
          let mut remaining_obs = 0
          for o in old_entry.observers {
            if o != observer {
              remaining_obs += 1
            }
          }
          let would_have_owners = remaining_obs > 0 ||
            !old_entry.waiters.is_empty() ||
            !old_entry.prefetch_pins.is_empty()
          if !would_have_owners {
            match old_entry.active_flight_id {
              Some(_) => freed_flights += 1
              None => ()
            }
            freed_flights += old_entry.active_page_flights.length()
            if self.is_entry_protected(old_entry) &&
              !self.has_pending_mutation_for_key(old_entry.key) {
              old_becomes_evictable = true
            }
          }
        }
        None => ()
      }
    None => ()
  }
  let new_existing_slot = self.find_slot_canon(canon_new)
  let mut new_need_flight = false
  match new_existing_slot {
    Some(sid) =>
      match self.slots[sid] {
        Some(entry) => {
          let mut already = false
          for o in entry.observers {
            if o == observer {
              already = true
              break
            }
          }
          if !already &&
            entry.observers.length() >= self.config.max_observers_per_entry {
            return Err(
              AdmissionBudgetExceeded(
                resource="observers_per_entry",
                requested=1,
                used=entry.observers.length(),
                capacity=self.config.max_observers_per_entry,
              ),
            )
          }
          let has_data = match entry.confirmed_base {
            Some(_) => true
            None => false
          }
          if entry.active_flight_id == None &&
            (!has_data || entry.is_stale_at_with(now_ms, options.stale_time_ms)) {
            new_need_flight = true
          }
        }
        None => return Err(InvalidKey("internal slot missing"))
      }
    None => {
      if self.config.max_observers_per_entry < 1 {
        return Err(
          AdmissionBudgetExceeded(
            resource="observers_per_entry",
            requested=1,
            used=0,
            capacity=self.config.max_observers_per_entry,
          ),
        )
      }
      if self.config.max_entries < 1 {
        return Err(
          AdmissionBudgetExceeded(
            resource="entries",
            requested=1,
            used=self.entry_count,
            capacity=self.config.max_entries,
          ),
        )
      }
      if self.entry_count + 1 > self.config.max_entries {
        let evictable_after = self.evictable_slots_ordered([]).length() +
          (if old_becomes_evictable { 1 } else { 0 })
        if evictable_after < 1 {
          return Err(
            AdmissionBudgetExceeded(
              resource="entries",
              requested=1,
              used=self.entry_count,
              capacity=self.config.max_entries,
            ),
          )
        }
      }
      new_need_flight = true
    }
  }
  let projected_flights = if freed_flights >= self.active_flight_count {
    0
  } else {
    self.active_flight_count - freed_flights
  }
  let new_can_start = new_need_flight &&
    self.are_dependencies_resolved(canon_new) &&
    !self.has_pending_mutation_for_key(canon_new)
  if new_can_start && projected_flights >= self.config.max_active_flights {
    return Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=projected_flights,
        capacity=self.config.max_active_flights,
      ),
    )
  }
  let prev_flights = self.active_flight_count
  let effects : Array[QueryEffect[V]] = []
  self.detach_observer_raw(canon_old, observer, now_ms, effects)
  match self.observe(new_key, observer, options~, now_ms~) {
    Ok((snap, es)) => {
      for e in es {
        effects.push(e)
      }
      if self.active_flight_count < prev_flights {
        self.drain_deferred_flights(now_ms, effects)
      }
      Ok((snap, effects))
    }
    Err(e) => Err(e)
  }
}

///|
/// Drains owned stale entries whose refetch was deferred by the active-flight
/// cap or a pending mutation, starting them in canonical lexical order while
/// capacity and gates allow (`SWB2-017`, `SWB2-019`, `SWB2-020`, `SWB2-022`, `SWB2-023`).
fn[V] QueryCache::drain_deferred_flights(
  self : QueryCache[V],
  now_ms : Int,
  effects : Array[QueryEffect[V]],
) -> Unit {
  let ordered = self.live_slots_sorted()
  for sid in ordered {
    match self.slots[sid] {
      None => ()
      Some(entry) =>
        match entry.deferred_fetch_reason {
          None => ()
          Some(reason) =>
            if entry.active_flight_id != None || !entry.has_owners() {
              entry.deferred_fetch_reason = None
            } else {
              let owner_still_valid = match reason {
                Invalidation =>
                  !entry.observers.is_empty() && entry.refetch_on_invalidate
                FocusReconnect =>
                  !entry.observers.is_empty() &&
                  (entry.refetch_on_focus || entry.refetch_on_reconnect)
                _ => true
              }
              if !owner_still_valid || !entry.is_stale_at(now_ms) {
                entry.deferred_fetch_reason = None
              } else {
                let gate_open = match reason {
                  FocusReconnect =>
                    self.visibility == Visible && self.connectivity == Online
                  _ => true
                }
                if gate_open &&
                  self.are_dependencies_resolved(entry.key) &&
                  !self.has_pending_mutation_for_key(entry.key) &&
                  self.active_flight_count < self.config.max_active_flights {
                  let started = self.try_start_or_defer_flight(
                    entry,
                    reason,
                    effects,
                  )
                  if started {
                    entry.idle_since_ms = None
                  }
                }
              }
            }
        }
    }
  }
}

///|
/// Wakes any observed/owned dependent queries whose dependencies are now resolved.
fn[V] QueryCache::wake_ready_dependents(
  self : QueryCache[V],
  now_ms : Int,
  effects : Array[QueryEffect[V]],
) -> Unit {
  let ordered = self.live_slots_sorted()
  for sid in ordered {
    match self.slots[sid] {
      None => ()
      Some(entry) =>
        if entry.has_owners() &&
          entry.active_flight_id == None &&
          entry.is_stale_at(now_ms) &&
          !self.direct_dependencies_with_override(entry.key, None, []).is_empty() &&
          self.are_dependencies_resolved(entry.key) {
          let started = self.try_start_or_defer_flight(
            entry,
            DependencyReady,
            effects,
          )
          if started {
            entry.idle_since_ms = None
          }
        }
    }
  }
}

///|
fn format_query_error(err : QueryError) -> String {
  match err {
    AdmissionBudgetExceeded(resource~, requested~, used~, capacity~) =>
      "AdmissionBudgetExceeded(resource=" +
      resource +
      ", requested=" +
      requested.to_string() +
      ", used=" +
      used.to_string() +
      ", capacity=" +
      capacity.to_string() +
      ")"
    InvalidKey(msg) => "InvalidKey(" + msg + ")"
    CycleDetected(_) => "CycleDetected"
    NegativeDuration(field~, value~) =>
      "NegativeDuration(" + field + "=" + value.to_string() + ")"
    ClockRegression(previous_ms~, received_ms~) =>
      "ClockRegression(" +
      previous_ms.to_string() +
      "->" +
      received_ms.to_string() +
      ")"
    UnknownMutation(id) => "UnknownMutation(" + id.id.to_string() + ")"
  }
}

///|
/// Handles successful completion of a query flight (`SWB2-017`, `SWB2-018`, `SWB2-020`, `SWB2-023`).
/// Applies ONLY if `(entry_gen, flight_id)` matches the entry's current active flight.
/// Evicted or superseded completions are ignored cleanly.
pub fn[V] QueryCache::flight_succeeded(
  self : QueryCache[V],
  key : QueryKey,
  entry_gen : Int,
  flight_id : Int,
  value : V,
  charged_bytes~ : Int = 0,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if charged_bytes < 0 {
    return Err(NegativeDuration(field="charged_bytes", value=charged_bytes))
  }
  let canon_key = key.canonicalize()
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return Ok([])
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  // Generation + flight ID guard: ignore obsolete completions cleanly.
  if entry.entry_gen != entry_gen || entry.active_flight_id != Some(flight_id) {
    return Ok([])
  }
  entry.active_flight_id = None
  if self.active_flight_count > 0 {
    self.active_flight_count -= 1
  }
  // Check byte budget before admitting new confirmed_base.
  let old_bytes = entry.base_charged_bytes
  let base_without_old = if old_bytes >= self.used_charged_bytes {
    0
  } else {
    self.used_charged_bytes - old_bytes
  }
  let over_budget_err : String? = match
    self.ensure_budget_and_evict(
      0,
      charged_bytes,
      base_without_old,
      [entry.key],
    ) {
    Ok(_) => {
      // Recompute used bytes after any evictions, then admit via v3_admit_charged_bytes.
      let post_evict_base = if old_bytes >= self.used_charged_bytes {
        0
      } else {
        self.used_charged_bytes - old_bytes
      }
      let (admitted, next_used) = v3_admit_charged_bytes(
        post_evict_base,
        self.config.max_charged_bytes,
        charged_bytes,
      )
      if admitted {
        self.used_charged_bytes = next_used
        None
      } else {
        Some(
          format_query_error(
            QueryError::AdmissionBudgetExceeded(
              resource="charged_bytes",
              requested=charged_bytes,
              used=post_evict_base,
              capacity=self.config.max_charged_bytes,
            ),
          ),
        )
      }
    }
    Err(e) => Some(format_query_error(e))
  }
  match over_budget_err {
    Some(err_msg) => {
      // Over-budget completion frees its flight slot, transitions the failing entry
      // into an explicit error/SWR state, notifies observers, and IMMEDIATELY drains
      // deferred flights so queued observed keys are never stranded (`SWB2-017`, `SWB2-023`).
      entry.last_error = Some(err_msg)
      match entry.confirmed_base {
        Some(_) => entry.status = Success
        None => entry.status = Error
      }
      entry.waiters.clear()
      if !self.is_entry_protected(entry) {
        entry.idle_since_ms = Some(now_ms)
      }
      let effects : Array[QueryEffect[V]] = []
      if !entry.observers.is_empty() {
        effects.push(
          NotifyObservers(
            key=entry.key,
            observer_ids=entry.observers.copy(),
            value=entry.visible_value,
          ),
        )
      }
      self.drain_deferred_flights(now_ms, effects)
      return Ok(effects)
    }
    None => ()
  }
  entry.base_charged_bytes = charged_bytes
  entry.confirmed_base = Some(value)
  entry.status = Success
  entry.last_error = None
  entry.updated_at_ms = Some(now_ms)
  entry.invalidated = false
  entry.deferred_fetch_reason = None
  entry.last_access_seq = self.next_seq()
  // Reapply any pending optimistic patches in exact issue order (SWB2-020).
  self.recompute_entry_visible(entry)
  // Waiters are fulfilled once the flight settles.
  entry.waiters.clear()
  if !self.is_entry_protected(entry) {
    entry.idle_since_ms = Some(now_ms)
  }
  let effects : Array[QueryEffect[V]] = []
  if !entry.observers.is_empty() {
    effects.push(
      NotifyObservers(
        key=entry.key,
        observer_ids=entry.observers.copy(),
        value=entry.visible_value,
      ),
    )
  }
  self.drain_deferred_flights(now_ms, effects)
  self.wake_ready_dependents(now_ms, effects)
  Ok(effects)
}

///|
/// Handles failed completion of a query flight (`SWB2-017`, `SWB2-018`).
/// Preserves last successful data under SWR while exposing `last_error`.
pub fn[V] QueryCache::flight_failed(
  self : QueryCache[V],
  key : QueryKey,
  entry_gen : Int,
  flight_id : Int,
  error : String,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_key = key.canonicalize()
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return Ok([])
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  if entry.entry_gen != entry_gen || entry.active_flight_id != Some(flight_id) {
    return Ok([])
  }
  entry.active_flight_id = None
  if self.active_flight_count > 0 {
    self.active_flight_count -= 1
  }
  entry.last_error = Some(error)
  match entry.confirmed_base {
    Some(_) => entry.status = Success
    None => entry.status = Error
  }
  entry.waiters.clear()
  if !self.is_entry_protected(entry) {
    entry.idle_since_ms = Some(now_ms)
  }
  let effects : Array[QueryEffect[V]] = []
  if !entry.observers.is_empty() {
    effects.push(
      NotifyObservers(
        key=entry.key,
        observer_ids=entry.observers.copy(),
        value=entry.visible_value,
      ),
    )
  }
  self.drain_deferred_flights(now_ms, effects)
  Ok(effects)
}

///|
/// Collects unprotected idle entries whose idle elapsed duration has reached `gc_time_ms`
/// (`SWB2-018`). Returns removed canonical keys in deterministic lexical order.
pub fn[V] QueryCache::collect_garbage(
  self : QueryCache[V],
  now_ms~ : Int,
) -> Result[Array[QueryKey], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let ordered = self.live_slots_sorted()
  let removed : Array[QueryKey] = []
  for sid in ordered {
    match self.slots[sid] {
      None => ()
      Some(entry) =>
        if !self.is_entry_protected(entry) {
          match entry.idle_since_ms {
            None => ()
            Some(idle_since) => {
              let safe_idle = if idle_since < 0 {
                0
              } else if idle_since > now_ms {
                now_ms
              } else {
                idle_since
              }
              let (_, expired) = v3_elapsed_for_cache(
                safe_idle,
                now_ms,
                entry.gc_time_ms,
              )
              if expired {
                removed.push(entry.key)
                self.remove_slot(sid)
              }
            }
          }
        }
    }
  }
  Ok(removed)
}

///|
fn[V] entry_matches_target(
  entry : CacheEntry[V],
  target : InvalidationTarget,
) -> Bool {
  match target {
    Exact(k) => entry.key == k.canonicalize()
    Tag(t) => {
      let ct = t.canonicalize()
      for et in entry.tags {
        if et == ct {
          return true
        }
      }
      false
    }
    Prefix(p) => p.matches(entry.key)
  }
}

///|
/// Evaluates a union of exact, tag, and structural prefix invalidation targets in one
/// reducer turn (`SWB2-019`). Marks only matching entries stale, bumps `entry_gen` to
/// reject superseded completions, schedules at most one replacement flight per active
/// eligible key, and leaves inactive entries stale on demand without fetching.
pub fn[V] QueryCache::invalidate(
  self : QueryCache[V],
  targets : Array[InvalidationTarget],
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if targets.is_empty() {
    return Ok([])
  }
  let ordered = self.live_slots_sorted()
  let matched_slots : Array[Int] = []
  let effects : Array[QueryEffect[V]] = []
  // Pass 1: mark ALL matching entries stale and cancel superseded flights first
  // so freed flight slots are available before starting replacements.
  for sid in ordered {
    match self.slots[sid] {
      None => ()
      Some(entry) => {
        let mut matched = false
        for target in targets {
          if entry_matches_target(entry, target) {
            matched = true
            break
          }
        }
        if matched {
          matched_slots.push(sid)
          entry.invalidated = true
          // Cancel/retire superseded flight(s) and always bump entry_gen.
          let had_flights = entry.active_flight_id != None ||
            !entry.active_page_flights.is_empty()
          if had_flights {
            self.cancel_entry_flights(entry, effects)
          } else {
            entry.entry_gen = self.alloc_entry_gen()
          }
        }
      }
    }
  }
  // Pass 2: start replacement flights while capacity allows; defer over-cap
  // or mutation-blocked observed entries without ever dropping collected effects.
  for sid in matched_slots {
    match self.slots[sid] {
      None => ()
      Some(entry) =>
        if !entry.observers.is_empty() && entry.refetch_on_invalidate {
          let started = self.try_start_or_defer_flight(
            entry,
            Invalidation,
            effects,
          )
          if started {
            entry.idle_since_ms = None
          }
        }
    }
  }
  // Pass 3: drain any previously deferred entries if Pass 1 freed extra slots.
  self.drain_deferred_flights(now_ms, effects)
  Ok(effects)
}

///|
pub fn[V] QueryCache::invalidate_exact(
  self : QueryCache[V],
  key : QueryKey,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  self.invalidate([Exact(key)], now_ms~)
}

///|
pub fn[V] QueryCache::invalidate_tag(
  self : QueryCache[V],
  tag : QueryTag,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  self.invalidate([Tag(tag)], now_ms~)
}

///|
pub fn[V] QueryCache::invalidate_prefix(
  self : QueryCache[V],
  prefix : QueryKeyPrefix,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  self.invalidate([Prefix(prefix)], now_ms~)
}

///|
/// Optimistic mutation serialization helper (`SWB2-020`).
fn[V] QueryCache::can_dispatch_mutation_at(
  self : QueryCache[V],
  idx : Int,
) -> Bool {
  let m = self.pending_mutations[idx]
  if m.state != Queued {
    return false
  }
  let n = self.pending_mutations.length()
  let mut j = 0
  while j < n {
    if j != idx {
      let other = self.pending_mutations[j]
      if other.state == InFlight &&
        keys_overlap(m.affected_keys, other.affected_keys) {
        return false
      }
      if other.state == Queued &&
        other.id.id < m.id.id &&
        keys_overlap(m.affected_keys, other.affected_keys) {
        return false
      }
    }
    j += 1
  }
  true
}

///|
fn[V] QueryCache::promote_ready_mutations(
  self : QueryCache[V],
  effects : Array[QueryEffect[V]],
) -> Unit {
  let n = self.pending_mutations.length()
  let mut i = 0
  while i < n {
    if self.can_dispatch_mutation_at(i) {
      let m = self.pending_mutations[i]
      m.state = InFlight
      effects.push(
        DispatchMutation(
          mutation_id=m.id,
          affected_keys=m.affected_keys.copy(),
          tag=m.tag,
        ),
      )
    }
    i += 1
  }
}

///|
/// Applies an optimistic mutation across one or more affected keys in one atomic
/// reducer transition (`SWB2-020`, `SWB2-023`).
/// Overlapping writes are serialized in issue order while all pending optimistic
/// patches remain immediately visible in deterministic issue order.
pub fn[V] QueryCache::begin_optimistic_mutation(
  self : QueryCache[V],
  patches : Array[OptimisticKeyPatch[V]],
  tag~ : String = "",
  now_ms~ : Int,
) -> Result[(MutationId, Array[QueryEffect[V]]), QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if patches.is_empty() {
    return Err(InvalidKey("optimistic mutation requires at least one patch"))
  }
  if self.pending_mutations.length() >= self.config.max_pending_mutations {
    return Err(
      AdmissionBudgetExceeded(
        resource="pending_mutations",
        requested=1,
        used=self.pending_mutations.length(),
        capacity=self.config.max_pending_mutations,
      ),
    )
  }
  let canon_patches : Array[(QueryKey, (V?) -> V?)] = []
  let unique_keys : Array[(QueryKey, String)] = []
  let mut total_bytes = 0
  for p in patches {
    if p.charged_bytes < 0 {
      return Err(NegativeDuration(field="charged_bytes", value=p.charged_bytes))
    }
    let (ck, enc) = match self.validate_key_and_encode(p.key) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    if p.charged_bytes > MAX_I32 - total_bytes {
      return Err(
        AdmissionBudgetExceeded(
          resource="charged_bytes",
          requested=MAX_I32,
          used=self.used_charged_bytes,
          capacity=self.config.max_charged_bytes,
        ),
      )
    }
    total_bytes += p.charged_bytes
    canon_patches.push((ck, p.apply))
    let mut seen = false
    for uk in unique_keys {
      if uk.0 == ck {
        seen = true
        break
      }
    }
    if !seen {
      unique_keys.push((ck, enc))
    }
  }
  let sorted_keys = stable_sort_by(unique_keys, fn(a, b) {
    query_key_compare(a.0, b.0)
  })
  let affected_keys : Array[QueryKey] = []
  let mut missing_entries = 0
  for pair in sorted_keys {
    affected_keys.push(pair.0)
    match self.find_slot_canon(pair.0) {
      None => missing_entries += 1
      Some(_) => ()
    }
  }
  match
    self.ensure_budget_and_evict(
      missing_entries,
      total_bytes,
      self.used_charged_bytes,
      affected_keys,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (admitted, next_used) = v3_admit_charged_bytes(
    self.used_charged_bytes,
    self.config.max_charged_bytes,
    total_bytes,
  )
  if !admitted {
    return Err(
      AdmissionBudgetExceeded(
        resource="charged_bytes",
        requested=total_bytes,
        used=self.used_charged_bytes,
        capacity=self.config.max_charged_bytes,
      ),
    )
  }
  self.used_charged_bytes = next_used
  // Create any missing entries now that budgets are guaranteed.
  let def_opts = self.default_options()
  for pair in sorted_keys {
    match self.find_slot_canon(pair.0) {
      Some(sid) =>
        match self.slots[sid] {
          Some(entry) => {
            entry.idle_since_ms = None
            entry.last_access_seq = self.next_seq()
          }
          None => ()
        }
      None => {
        let entry = self.make_new_entry(pair.0, def_opts, [])
        let _ = self.insert_entry(entry)
      }
    }
  }
  let mid = self.alloc_mutation_id()
  self.pending_mutations.push({
    id: mid,
    tag,
    affected_keys,
    patches: canon_patches,
    charged_bytes: total_bytes,
    state: Queued,
  })
  let effects : Array[QueryEffect[V]] = []
  for k in affected_keys {
    match self.find_slot_canon(k) {
      Some(sid) =>
        match self.slots[sid] {
          Some(entry) => {
            self.recompute_entry_visible(entry)
            if !entry.observers.is_empty() {
              effects.push(
                NotifyObservers(
                  key=entry.key,
                  observer_ids=entry.observers.copy(),
                  value=entry.visible_value,
                ),
              )
            }
          }
          None => ()
        }
      None => ()
    }
  }
  self.promote_ready_mutations(effects)
  Ok((mid, effects))
}

///|
fn[V] QueryCache::find_pending_mutation_idx(
  self : QueryCache[V],
  mutation_id : MutationId,
) -> Int? {
  let n = self.pending_mutations.length()
  let mut i = 0
  while i < n {
    if self.pending_mutations[i].id == mutation_id {
      return Some(i)
    }
    i += 1
  }
  None
}

///|
/// Settles an optimistic mutation successfully with optional server-confirmed values
/// `Array[(key, value, charged_bytes)]` (`SWB2-020`).
/// Removes only that mutation's layer, updates confirmed bases with generation bumps
/// to retire stale reads, reapplies remaining pending layers in issue order, and
/// dispatches the next serialized overlapping write if queued.
/// Late callbacks for already-settled mutations are ignored cleanly.
pub fn[V] QueryCache::settle_mutation_success(
  self : QueryCache[V],
  mutation_id : MutationId,
  confirmed_updates : Array[(QueryKey, V, Int)],
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let idx = match self.find_pending_mutation_idx(mutation_id) {
    Some(i) => i
    None =>
      if mutation_id.id <= 0 || mutation_id.id >= self.next_mutation_id {
        return Err(UnknownMutation(mutation_id))
      } else {
        // Late callback for an already settled/failed mutation: ignore cleanly.
        return Ok([])
      }
  }
  // Canonicalize and deduplicate confirmed updates (last update per key wins).
  let dedup_updates : Array[(QueryKey, String, V, Int)] = []
  for upd in confirmed_updates {
    if upd.2 < 0 {
      return Err(NegativeDuration(field="charged_bytes", value=upd.2))
    }
    let (ck, enc) = match self.validate_key_and_encode(upd.0) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let mut found = false
    let dlen = dedup_updates.length()
    let mut j = 0
    while j < dlen {
      if dedup_updates[j].0 == ck {
        dedup_updates[j] = (ck, enc, upd.1, upd.2)
        found = true
        break
      }
      j += 1
    }
    if !found {
      dedup_updates.push((ck, enc, upd.1, upd.2))
    }
  }
  let mutation = self.pending_mutations[idx]
  // Pre-validate entry and byte headroom accounting for reclaimed mutation bytes + replaced bases.
  let mut missing_entries = 0
  let mut reclaimed_base_bytes = 0
  let mut incoming_base_bytes = 0
  let protected_keys = mutation.affected_keys.copy()
  for upd in dedup_updates {
    if !keys_contain(protected_keys, upd.0) {
      protected_keys.push(upd.0)
    }
    if upd.3 > MAX_I32 - incoming_base_bytes {
      return Err(
        AdmissionBudgetExceeded(
          resource="charged_bytes",
          requested=MAX_I32,
          used=self.used_charged_bytes,
          capacity=self.config.max_charged_bytes,
        ),
      )
    }
    incoming_base_bytes += upd.3
    match self.find_slot_canon(upd.0) {
      None => missing_entries += 1
      Some(sid) =>
        match self.slots[sid] {
          Some(entry) =>
            if entry.base_charged_bytes > MAX_I32 - reclaimed_base_bytes {
              reclaimed_base_bytes = MAX_I32
            } else {
              reclaimed_base_bytes += entry.base_charged_bytes
            }
          None => missing_entries += 1
        }
    }
  }
  let total_reclaimed = if reclaimed_base_bytes >
    MAX_I32 - mutation.charged_bytes {
    MAX_I32
  } else {
    mutation.charged_bytes + reclaimed_base_bytes
  }
  let base_after_reclaim = if total_reclaimed >= self.used_charged_bytes {
    0
  } else {
    self.used_charged_bytes - total_reclaimed
  }
  match
    self.ensure_budget_and_evict(
      missing_entries,
      incoming_base_bytes,
      base_after_reclaim,
      protected_keys,
    ) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  // Subtract mutation bytes and ALL replaced base charges FIRST, then validate
  // aggregate byte admission ONCE via @proofs.admit_charged_bytes before publishing
  // any settled base or final charged_bytes (SWB2-020, SWB2-023).
  let post_evict_base = if total_reclaimed >= self.used_charged_bytes {
    0
  } else {
    self.used_charged_bytes - total_reclaimed
  }
  let (admitted, final_used_bytes) = v3_admit_charged_bytes(
    post_evict_base,
    self.config.max_charged_bytes,
    incoming_base_bytes,
  )
  if !admitted {
    return Err(
      AdmissionBudgetExceeded(
        resource="charged_bytes",
        requested=incoming_base_bytes,
        used=post_evict_base,
        capacity=self.config.max_charged_bytes,
      ),
    )
  }
  // Atomically remove settled mutation and publish aggregate final byte charge
  // together with every confirmed base.
  let _ = self.pending_mutations.remove(idx)
  self.used_charged_bytes = final_used_bytes
  let effects : Array[QueryEffect[V]] = []
  let def_opts = self.default_options()
  for upd in dedup_updates {
    let slot_id = match self.find_slot_canon(upd.0) {
      Some(sid) => sid
      None => {
        let entry = self.make_new_entry(upd.0, def_opts, [])
        self.insert_entry(entry)
      }
    }
    match self.slots[slot_id] {
      None => ()
      Some(entry) => {
        entry.base_charged_bytes = upd.3
        entry.confirmed_base = Some(upd.2)
        entry.status = Success
        entry.last_error = None
        entry.updated_at_ms = Some(now_ms)
        entry.invalidated = false
        entry.deferred_fetch_reason = None
        entry.last_access_seq = self.next_seq()
        // Retire older in-flight reads so stale reads cannot replace accepted base.
        let had_flights = entry.active_flight_id != None ||
          !entry.active_page_flights.is_empty()
        if had_flights {
          self.cancel_entry_flights(entry, effects)
        } else {
          entry.entry_gen = self.alloc_entry_gen()
        }
      }
    }
  }
  // Recompute visible values for all affected + confirmed keys in canonical order.
  let sorted_touched = stable_sort_by(protected_keys, query_key_compare)
  for k in sorted_touched {
    match self.find_slot_canon(k) {
      Some(sid) =>
        match self.slots[sid] {
          Some(entry) => {
            self.recompute_entry_visible(entry)
            if !self.is_entry_protected(entry) {
              entry.idle_since_ms = Some(now_ms)
            }
            if !entry.observers.is_empty() {
              effects.push(
                NotifyObservers(
                  key=entry.key,
                  observer_ids=entry.observers.copy(),
                  value=entry.visible_value,
                ),
              )
            }
          }
          None => ()
        }
      None => ()
    }
  }
  self.promote_ready_mutations(effects)
  self.drain_deferred_flights(now_ms, effects)
  self.wake_ready_dependents(now_ms, effects)
  Ok(effects)
}

///|
/// Settles an optimistic mutation with failure/rollback (`SWB2-020`).
/// Removes ONLY that failed patch, recomputes visible views by reapplying remaining
/// patches over `confirmed_base`, and dispatches the next serialized write if queued.
pub fn[V] QueryCache::settle_mutation_failure(
  self : QueryCache[V],
  mutation_id : MutationId,
  error : String,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  ignore(error)
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let idx = match self.find_pending_mutation_idx(mutation_id) {
    Some(i) => i
    None =>
      if mutation_id.id <= 0 || mutation_id.id >= self.next_mutation_id {
        return Err(UnknownMutation(mutation_id))
      } else {
        // Late failure callback for already-settled mutation: ignore cleanly.
        return Ok([])
      }
  }
  let mutation = self.pending_mutations.remove(idx)
  if mutation.charged_bytes >= self.used_charged_bytes {
    self.used_charged_bytes = 0
  } else {
    self.used_charged_bytes -= mutation.charged_bytes
  }
  let effects : Array[QueryEffect[V]] = []
  for k in mutation.affected_keys {
    match self.find_slot_canon(k) {
      Some(sid) =>
        match self.slots[sid] {
          Some(entry) => {
            self.recompute_entry_visible(entry)
            if !self.is_entry_protected(entry) {
              entry.idle_since_ms = Some(now_ms)
            }
            if !entry.observers.is_empty() {
              effects.push(
                NotifyObservers(
                  key=entry.key,
                  observer_ids=entry.observers.copy(),
                  value=entry.visible_value,
                ),
              )
            }
          }
          None => ()
        }
      None => ()
    }
  }
  self.promote_ready_mutations(effects)
  self.drain_deferred_flights(now_ms, effects)
  Ok(effects)
}

///|
/// Schedules a cursor-scoped paginated fetch for `(base_key, cursor)` (`SWB2-021`).
/// Deduplicates repeated requests for the same `(base_key, cursor)` while in flight.
pub fn[V] QueryCache::fetch_page(
  self : QueryCache[V],
  base_key : QueryKey,
  cursor : String,
  options~ : QueryOptions = self.default_options(),
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let (canon_key, _) = match self.validate_key_and_encode(base_key) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let canon_tags = match self.validate_options(options) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  match self.validate_dependency_graph(canon_key) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if !self.are_dependencies_resolved(canon_key) {
    return Ok([])
  }
  let existing_slot = self.find_slot_canon(canon_key)
  let mut already_in_flight = false
  match existing_slot {
    Some(sid) =>
      match self.slots[sid] {
        Some(entry) =>
          for pf in entry.active_page_flights {
            if pf.0 == cursor {
              already_in_flight = true
              break
            }
          }
        None => ()
      }
    None => ()
  }
  if !already_in_flight &&
    self.active_flight_count >= self.config.max_active_flights {
    return Err(
      AdmissionBudgetExceeded(
        resource="active_flights",
        requested=1,
        used=self.active_flight_count,
        capacity=self.config.max_active_flights,
      ),
    )
  }
  let slot_id = match existing_slot {
    Some(sid) => sid
    None => {
      match self.ensure_budget_and_evict(1, 0, self.used_charged_bytes, []) {
        Ok(_) => ()
        Err(e) => return Err(e)
      }
      let entry = self.make_new_entry(canon_key, options, canon_tags)
      self.insert_entry(entry)
    }
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  self.update_entry_options(entry, options, canon_tags)
  entry.last_access_seq = self.next_seq()
  if already_in_flight {
    // Deduplicate identical (base_key, cursor) flight.
    return Ok([])
  }
  let fid = self.alloc_flight_id()
  entry.active_page_flights.push((cursor, fid))
  entry.idle_since_ms = None
  self.active_flight_count += 1
  Ok(
    [
      StartPageFlight(
        key=entry.key,
        cursor~,
        entry_gen=entry.entry_gen,
        flight_id=fid,
      ),
    ],
  )
}

///|
/// Handles successful completion of a cursor-scoped page fetch (`SWB2-021`, `SWB2-023`).
/// Scopes results strictly to `(base_key, cursor)` and enforces `max_pages` deterministically.
pub fn[V] QueryCache::page_flight_succeeded(
  self : QueryCache[V],
  base_key : QueryKey,
  cursor : String,
  entry_gen : Int,
  flight_id : Int,
  value : V,
  next_cursor~ : String? = None,
  charged_bytes~ : Int = 0,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if charged_bytes < 0 {
    return Err(NegativeDuration(field="charged_bytes", value=charged_bytes))
  }
  let canon_key = base_key.canonicalize()
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return Ok([])
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  if entry.entry_gen != entry_gen {
    return Ok([])
  }
  let mut pf_idx = -1
  let pflen = entry.active_page_flights.length()
  let mut i = 0
  while i < pflen {
    if entry.active_page_flights[i].0 == cursor &&
      entry.active_page_flights[i].1 == flight_id {
      pf_idx = i
      break
    }
    i += 1
  }
  if pf_idx < 0 {
    return Ok([])
  }
  let _ = entry.active_page_flights.remove(pf_idx)
  if self.active_flight_count > 0 {
    self.active_flight_count -= 1
  }
  // Check if replacing an existing cursor page or appending a new page.
  let mut existing_page_idx = -1
  let plen = entry.pages.length()
  let mut j = 0
  while j < plen {
    if entry.pages[j].cursor == cursor {
      existing_page_idx = j
      break
    }
    j += 1
  }
  let cap = entry.max_pages
  let mut reclaimed_page_bytes = 0
  if existing_page_idx >= 0 {
    reclaimed_page_bytes = entry.pages[existing_page_idx].charged_bytes
  } else if plen >= cap {
    let drop_count = plen + 1 - cap
    let mut k = 0
    while k < drop_count && k < plen {
      reclaimed_page_bytes += entry.pages[k].charged_bytes
      k += 1
    }
  }
  let base_after_reclaim = if reclaimed_page_bytes >= self.used_charged_bytes {
    0
  } else {
    self.used_charged_bytes - reclaimed_page_bytes
  }
  let page_over_budget_err : String? = match
    self.ensure_budget_and_evict(
      0,
      charged_bytes,
      base_after_reclaim,
      [entry.key],
    ) {
    Ok(_) => {
      let post_evict_base = if reclaimed_page_bytes >= self.used_charged_bytes {
        0
      } else {
        self.used_charged_bytes - reclaimed_page_bytes
      }
      let (admitted, next_used) = v3_admit_charged_bytes(
        post_evict_base,
        self.config.max_charged_bytes,
        charged_bytes,
      )
      if admitted {
        self.used_charged_bytes = next_used
        None
      } else {
        Some(
          format_query_error(
            QueryError::AdmissionBudgetExceeded(
              resource="charged_bytes",
              requested=charged_bytes,
              used=post_evict_base,
              capacity=self.config.max_charged_bytes,
            ),
          ),
        )
      }
    }
    Err(e) => Some(format_query_error(e))
  }
  match page_over_budget_err {
    Some(err_msg) => {
      // Over-budget page completion settles into explicit error state, preserves prior
      // pages/base, notifies observers, and immediately drains deferred flights (`SWB2-021`, `SWB2-023`).
      entry.last_error = Some(err_msg)
      if entry.pages.is_empty() && entry.confirmed_base is None {
        entry.status = Error
      }
      if !self.is_entry_protected(entry) {
        entry.idle_since_ms = Some(now_ms)
      }
      let effects : Array[QueryEffect[V]] = []
      if !entry.observers.is_empty() {
        effects.push(
          NotifyObservers(
            key=entry.key,
            observer_ids=entry.observers.copy(),
            value=entry.visible_value,
          ),
        )
      }
      self.drain_deferred_flights(now_ms, effects)
      return Ok(effects)
    }
    None => ()
  }
  let page_item : PageItem[V] = { cursor, next_cursor, value, charged_bytes }
  if existing_page_idx >= 0 {
    entry.pages[existing_page_idx] = page_item
  } else {
    entry.pages.push(page_item)
    while entry.pages.length() > cap {
      let _ = entry.pages.remove(0)
    }
  }
  let mut pages_bytes_sum = 0
  for pg in entry.pages {
    pages_bytes_sum += pg.charged_bytes
  }
  entry.pages_charged_bytes = pages_bytes_sum
  entry.status = Success
  entry.last_error = None
  entry.updated_at_ms = Some(now_ms)
  entry.invalidated = false
  entry.deferred_fetch_reason = None
  entry.last_access_seq = self.next_seq()
  if !self.is_entry_protected(entry) {
    entry.idle_since_ms = Some(now_ms)
  }
  let effects : Array[QueryEffect[V]] = []
  if !entry.observers.is_empty() {
    effects.push(
      NotifyObservers(
        key=entry.key,
        observer_ids=entry.observers.copy(),
        value=entry.visible_value,
      ),
    )
  }
  self.drain_deferred_flights(now_ms, effects)
  self.wake_ready_dependents(now_ms, effects)
  Ok(effects)
}

///|
/// Handles failed completion of a cursor-scoped page fetch (`SWB2-021`).
pub fn[V] QueryCache::page_flight_failed(
  self : QueryCache[V],
  base_key : QueryKey,
  cursor : String,
  entry_gen : Int,
  flight_id : Int,
  error : String,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let canon_key = base_key.canonicalize()
  let slot_id = match self.find_slot_canon(canon_key) {
    Some(sid) => sid
    None => return Ok([])
  }
  let entry = match self.slots[slot_id] {
    Some(e) => e
    None => return Ok([])
  }
  if entry.entry_gen != entry_gen {
    return Ok([])
  }
  let mut pf_idx = -1
  let pflen = entry.active_page_flights.length()
  let mut i = 0
  while i < pflen {
    if entry.active_page_flights[i].0 == cursor &&
      entry.active_page_flights[i].1 == flight_id {
      pf_idx = i
      break
    }
    i += 1
  }
  if pf_idx < 0 {
    return Ok([])
  }
  let _ = entry.active_page_flights.remove(pf_idx)
  if self.active_flight_count > 0 {
    self.active_flight_count -= 1
  }
  entry.last_error = Some(error)
  if entry.pages.is_empty() && entry.confirmed_base is None {
    entry.status = Error
  }
  if !self.is_entry_protected(entry) {
    entry.idle_since_ms = Some(now_ms)
  }
  let effects : Array[QueryEffect[V]] = []
  self.drain_deferred_flights(now_ms, effects)
  Ok(effects)
}

///|
/// Returns the retained ordered pages for `base_key` (`SWB2-021`).
pub fn[V] QueryCache::pages_of(
  self : QueryCache[V],
  base_key : QueryKey,
) -> Array[PageItem[V]] {
  let canon = base_key.canonicalize()
  match self.find_slot_canon(canon) {
    None => []
    Some(sid) =>
      match self.slots[sid] {
        None => []
        Some(entry) => entry.pages.copy()
      }
  }
}

///|
/// Returns the `next_cursor` from the last retained page of `base_key`, if any (`SWB2-021`).
pub fn[V] QueryCache::next_cursor_of(
  self : QueryCache[V],
  base_key : QueryKey,
) -> String? {
  let pages = self.pages_of(base_key)
  let n = pages.length()
  if n == 0 {
    None
  } else {
    pages[n - 1].next_cursor
  }
}

///|
/// Internal coalesced refresh driver for focus & reconnect transitions (`SWB2-022`).
fn[V] QueryCache::run_coalesced_refresh(
  self : QueryCache[V],
  allow_focus : Bool,
  allow_reconnect : Bool,
  now_ms : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  if self.visibility != Visible || self.connectivity != Online {
    return Ok([])
  }
  let effects : Array[QueryEffect[V]] = []
  let ordered = self.live_slots_sorted()
  for sid in ordered {
    match self.slots[sid] {
      None => ()
      Some(entry) => {
        let enabled = (allow_focus && entry.refetch_on_focus) ||
          (allow_reconnect && entry.refetch_on_reconnect)
        if enabled &&
          !entry.observers.is_empty() &&
          entry.active_flight_id == None &&
          entry.is_stale_at(now_ms) {
          let started = self.try_start_or_defer_flight(
            entry,
            FocusReconnect,
            effects,
          )
          if started {
            entry.idle_since_ms = None
          }
        }
      }
    }
  }
  self.drain_deferred_flights(now_ms, effects)
  Ok(effects)
}

///|
/// Updates visibility state (`Visible | Hidden`) and coalesces eligible stale active
/// refreshes when both visible and online (`SWB2-022`).
pub fn[V] QueryCache::set_visibility(
  self : QueryCache[V],
  state : VisibilityState,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let prev = self.visibility
  self.visibility = state
  if state == Visible && self.connectivity == Online {
    let had_pending_reconnect = self.pending_reconnect_refresh
    self.pending_reconnect_refresh = false
    let became_visible = prev == Hidden
    if became_visible || had_pending_reconnect {
      return self.run_coalesced_refresh(
        became_visible,
        had_pending_reconnect,
        now_ms,
      )
    }
  }
  Ok([])
}

///|
/// Updates connectivity state (`Online | Offline`). Coming online while `Hidden`
/// defers refresh until `Visible` arrives (`SWB2-022`).
pub fn[V] QueryCache::set_connectivity(
  self : QueryCache[V],
  state : ConnectivityState,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let prev = self.connectivity
  self.connectivity = state
  if state == Offline {
    self.pending_reconnect_refresh = false
    return Ok([])
  }
  if state == Online && prev == Offline {
    if self.visibility == Hidden {
      self.pending_reconnect_refresh = true
      return Ok([])
    }
    self.pending_reconnect_refresh = false
    return self.run_coalesced_refresh(false, true, now_ms)
  }
  Ok([])
}

///|
/// Applies simultaneous visibility and connectivity transitions in one turn,
/// coalescing into at most one flight per eligible stale active key (`SWB2-022`).
pub fn[V] QueryCache::apply_host_signals(
  self : QueryCache[V],
  visibility : VisibilityState,
  connectivity : ConnectivityState,
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  let prev_vis = self.visibility
  let prev_conn = self.connectivity
  self.visibility = visibility
  self.connectivity = connectivity
  if connectivity == Offline {
    self.pending_reconnect_refresh = false
    return Ok([])
  }
  if visibility == Hidden {
    if prev_conn == Offline && connectivity == Online {
      self.pending_reconnect_refresh = true
    }
    return Ok([])
  }
  let allow_focus = prev_vis == Hidden || visibility == Visible
  let allow_reconnect = prev_conn == Offline || self.pending_reconnect_refresh
  self.pending_reconnect_refresh = false
  if prev_vis == Hidden || prev_conn == Offline || allow_reconnect {
    self.run_coalesced_refresh(allow_focus, allow_reconnect, now_ms)
  } else {
    Ok([])
  }
}

///|
/// Explicit focus wakeup signal (e.g. window `focus` event while already visible).
/// Deduplicates against any active flight and respects visibility + connectivity gates (`SWB2-022`).
pub fn[V] QueryCache::on_focus(
  self : QueryCache[V],
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  if self.visibility != Visible || self.connectivity != Online {
    return Ok([])
  }
  let had_pending = self.pending_reconnect_refresh
  self.pending_reconnect_refresh = false
  self.run_coalesced_refresh(true, had_pending, now_ms)
}

///|
/// Explicit reconnect wakeup signal. Defers if hidden; deduplicates against active flights (`SWB2-022`).
pub fn[V] QueryCache::on_reconnect(
  self : QueryCache[V],
  now_ms~ : Int,
) -> Result[Array[QueryEffect[V]], QueryError] {
  match self.advance_clock(now_ms) {
    Ok(_) => ()
    Err(e) => return Err(e)
  }
  self.connectivity = Online
  if self.visibility == Hidden {
    self.pending_reconnect_refresh = true
    return Ok([])
  }
  self.pending_reconnect_refresh = false
  self.run_coalesced_refresh(false, true, now_ms)
}
