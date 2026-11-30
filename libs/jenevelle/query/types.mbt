///|
/// Pure TEA query cache types: identifiers, policies, budgets, effects,
/// snapshots, paginated items, optimistic patches, and typed errors
/// (`SWB2-016`..`SWB2-023`).

///|
/// Observer handle identity (e.g., mounted component/view subscription).
#derive(Eq, Debug)
pub(all) struct ObserverId {
  id : String
}

///|
pub fn ObserverId::new(id : String) -> ObserverId {
  { id, }
}

///|
/// Imperative waiter identity that keeps an active flight alive until settlement.
#derive(Eq, Debug)
pub(all) struct WaiterId {
  id : String
}

///|
pub fn WaiterId::new(id : String) -> WaiterId {
  { id, }
}

///|
/// Retained prefetch pin identity that keeps a flight/entry alive until cancelled.
#derive(Eq, Debug)
pub(all) struct PinId {
  id : String
}

///|
pub fn PinId::new(id : String) -> PinId {
  { id, }
}

///|
/// Monotonically issued optimistic mutation identifier (`SWB2-020`).
#derive(Eq, Debug)
pub(all) struct MutationId {
  id : Int
}

///|
pub fn MutationId::new(id : Int) -> MutationId {
  { id, }
}

///|
/// Document visibility input for focus refresh coalescing (`SWB2-022`).
#derive(Eq, Debug)
pub(all) enum VisibilityState {
  Visible
  Hidden
}

///|
/// Host network connectivity input for reconnect refresh coalescing (`SWB2-022`).
#derive(Eq, Debug)
pub(all) enum ConnectivityState {
  Online
  Offline
}

///|
/// Data settlement status of a cache entry (`SWB2-018`).
#derive(Eq, Debug)
pub(all) enum EntryStatus {
  Pending
  Success
  Error
}

///|
/// Active transport fetch state of a cache entry (`SWB2-017`, `SWB2-018`).
#derive(Eq, Debug)
pub(all) enum FetchStatus {
  Idle
  Fetching
}

///|
/// Reason a query flight was scheduled.
#derive(Eq, Debug)
pub(all) enum FetchReason {
  Initial
  StaleRevalidate
  Prefetch
  Invalidation
  FocusReconnect
  DependencyReady
}

///|
/// Scoped invalidation target (`SWB2-019`).
#derive(Eq, Debug)
pub(all) enum InvalidationTarget {
  Exact(QueryKey)
  Tag(QueryTag)
  Prefix(QueryKeyPrefix)
}

///|
/// Typed error returned by pure `QueryCache` operations (`SWB2-016`..`SWB2-023`).
#derive(Eq, Debug)
pub(all) enum QueryError {
  InvalidKey(String)
  CycleDetected(Array[QueryKey])
  AdmissionBudgetExceeded(
    resource~ : String,
    requested~ : Int,
    used~ : Int,
    capacity~ : Int,
  )
  NegativeDuration(field~ : String, value~ : Int)
  ClockRegression(previous_ms~ : Int, received_ms~ : Int)
  UnknownMutation(MutationId)
}

///|
/// Global finite resource caps and default retention timings for `QueryCache` (`SWB2-023`).
#derive(Eq, Debug)
pub(all) struct CacheConfig {
  max_entries : Int
  max_pages_per_key : Int
  max_charged_bytes : Int
  max_observers_per_entry : Int
  max_active_flights : Int
  max_pending_mutations : Int
  max_tags_per_entry : Int
  max_key_bytes : Int
  default_stale_time_ms : Int
  default_gc_time_ms : Int
}

///|
pub fn CacheConfig::default() -> CacheConfig {
  {
    max_entries: 256,
    max_pages_per_key: 32,
    max_charged_bytes: 16 * 1024 * 1024,
    max_observers_per_entry: 64,
    max_active_flights: 64,
    max_pending_mutations: 64,
    max_tags_per_entry: 32,
    max_key_bytes: 4096,
    default_stale_time_ms: 0,
    default_gc_time_ms: 300_000,
  }
}

///|
/// Per-query freshness, retention, refresh, tagging, and pagination policy.
#derive(Eq, Debug)
pub(all) struct QueryOptions {
  stale_time_ms : Int
  gc_time_ms : Int
  refetch_on_focus : Bool
  refetch_on_reconnect : Bool
  refetch_on_invalidate : Bool
  tags : Array[QueryTag]
  max_pages : Int?
}

///|
pub fn QueryOptions::default() -> QueryOptions {
  {
    stale_time_ms: 0,
    gc_time_ms: 300_000,
    refetch_on_focus: true,
    refetch_on_reconnect: true,
    refetch_on_invalidate: true,
    tags: [],
    max_pages: None,
  }
}

///|
/// Single retained page in a paginated/cursor query (`SWB2-021`).
#derive(Eq, Debug)
pub(all) struct PageItem[V] {
  cursor : String
  next_cursor : String?
  value : V
  charged_bytes : Int
}

///|
/// Pure key-level optimistic patch applied over a key's confirmed base (`SWB2-020`).
pub(all) struct OptimisticKeyPatch[V] {
  key : QueryKey
  apply : (V?) -> V?
  charged_bytes : Int
}

///|
/// Helper creating an `OptimisticKeyPatch` that transforms an existing `Some(v)` value.
pub fn[V] OptimisticKeyPatch::map_value(
  key : QueryKey,
  apply : (V) -> V,
  charged_bytes~ : Int = 0,
) -> OptimisticKeyPatch[V] {
  {
    key,
    apply: fn(cur) {
      match cur {
        Some(v) => Some(apply(v))
        None => None
      }
    },
    charged_bytes,
  }
}

///|
/// Helper creating an `OptimisticKeyPatch` that sets a value regardless of base presence.
pub fn[V] OptimisticKeyPatch::set_value(
  key : QueryKey,
  value : V,
  charged_bytes~ : Int = 0,
) -> OptimisticKeyPatch[V] {
  { key, apply: fn(_) { Some(value) }, charged_bytes }
}

///|
/// Pure, data-only TEA effects emitted by `QueryCache` transitions (`SWB2-017`..`SWB2-023`).
/// Contains ZERO JS Promises, callbacks, or host handles.
#derive(Eq, Debug)
pub(all) enum QueryEffect[V] {
  StartFlight(
    key~ : QueryKey,
    entry_gen~ : Int,
    flight_id~ : Int,
    reason~ : FetchReason,
  )
  CancelFlight(key~ : QueryKey, entry_gen~ : Int, flight_id~ : Int)
  StartPageFlight(
    key~ : QueryKey,
    cursor~ : String,
    entry_gen~ : Int,
    flight_id~ : Int,
  )
  CancelPageFlight(
    key~ : QueryKey,
    cursor~ : String,
    entry_gen~ : Int,
    flight_id~ : Int,
  )
  DispatchMutation(
    mutation_id~ : MutationId,
    affected_keys~ : Array[QueryKey],
    tag~ : String,
  )
  NotifyObservers(
    key~ : QueryKey,
    observer_ids~ : Array[ObserverId],
    value~ : V?,
  )
}

///|
/// Read-only pure snapshot of a single cache entry at a specific monotonic time.
#derive(Eq, Debug)
pub(all) struct QuerySnapshot[V] {
  key : QueryKey
  status : EntryStatus
  fetch_status : FetchStatus
  data : V?
  confirmed_base : V?
  is_stale : Bool
  last_error : String?
  updated_at_ms : Int?
  entry_gen : Int
  active_flight_id : Int?
  observer_count : Int
  waiter_count : Int
  pin_count : Int
  pending_patch_count : Int
  page_count : Int
}

///|
/// Read-only cache resource accounting snapshot (`SWB2-023`).
#derive(Eq, Debug)
pub(all) struct CacheStats {
  entry_count : Int
  max_entries : Int
  used_charged_bytes : Int
  max_charged_bytes : Int
  active_flight_count : Int
  max_active_flights : Int
  pending_mutation_count : Int
  max_pending_mutations : Int
  visibility : VisibilityState
  connectivity : ConnectivityState
  last_now_ms : Int
}
