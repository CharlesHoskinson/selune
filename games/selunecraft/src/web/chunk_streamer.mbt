///|
/// Signed 32-bit chunk coordinate key (self-contained for T4A streaming/worker/horizon).
#derive(Eq, Compare, Hash, Debug)
pub(all) struct StreamChunkKey {
  cx : Int32
  cz : Int32
}

///|
pub const STREAM_CHUNK_MIN : Int64 = -2147483648L

///|
pub const STREAM_CHUNK_MAX : Int64 = 2147483647L

///|
pub const DEFAULT_STREAMING_RADIUS : Int32 = 8

///|
pub const DEFAULT_EVICTION_DISTANCE : Int32 = 10

///|
pub fn StreamChunkKey::block_origin(self : StreamChunkKey) -> (Int64, Int64) {
  (self.cx.to_int64() * 16L, self.cz.to_int64() * 16L)
}

///|
pub fn StreamChunkKey::chebyshev_dist(
  self : StreamChunkKey,
  other : StreamChunkKey,
) -> Int64 {
  let dx = (self.cx.to_int64() - other.cx.to_int64()).abs()
  let dz = (self.cz.to_int64() - other.cz.to_int64()).abs()
  if dx >= dz {
    dx
  } else {
    dz
  }
}

///|
/// Squared Euclidean distance in chunk coordinates (Int64, overflow-safe across signed Int32).
pub fn StreamChunkKey::sq_dist(
  self : StreamChunkKey,
  other : StreamChunkKey,
) -> Int64 {
  let dx = self.cx.to_int64() - other.cx.to_int64()
  let dz = self.cz.to_int64() - other.cz.to_int64()
  dx * dx + dz * dz
}

///|
pub fn chunk_key_from_world_pos(x : Double, z : Double) -> StreamChunkKey {
  let cx = @math.floor(x / 16.0).to_int64()
  let cz = @math.floor(z / 16.0).to_int64()
  let clamped_x = if cx < STREAM_CHUNK_MIN {
    STREAM_CHUNK_MIN
  } else if cx > STREAM_CHUNK_MAX {
    STREAM_CHUNK_MAX
  } else {
    cx
  }
  let clamped_z = if cz < STREAM_CHUNK_MIN {
    STREAM_CHUNK_MIN
  } else if cz > STREAM_CHUNK_MAX {
    STREAM_CHUNK_MAX
  } else {
    cz
  }
  { cx: clamped_x.to_int(), cz: clamped_z.to_int() }
}

///|
/// Streaming and eviction radius configuration (in chunks, Chebyshev metric).
#derive(Eq, Debug)
pub(all) struct StreamSettings {
  streaming_radius : Int32
  eviction_distance : Int32
}

///|
pub fn StreamSettings::default() -> StreamSettings {
  {
    streaming_radius: DEFAULT_STREAMING_RADIUS,
    eviction_distance: DEFAULT_EVICTION_DISTANCE,
  }
}

///|
/// Scheduling action produced by `ChunkStreamer`.
#derive(Eq, Debug)
pub(all) enum StreamAction {
  Load(StreamChunkKey, Int64)
  Evict(StreamChunkKey)
}

///|
priv struct ChunkEntry {
  residency : Int64
  mut loaded : Bool
  mut dirty_rev : Int64
  mut active_deps : Int32
}

///|
/// Result of checking movement or a raycast against pending chunk boundaries.
#derive(Eq, Debug)
pub(all) struct PendingBlockResult {
  blocked : Bool
  stop_pos : (Double, Double, Double)
  blocked_chunk : StreamChunkKey?
  distance : Double
}

///|
/// Signed-key chunk streamer with dirty-aware eviction and pending boundary checks.
pub struct ChunkStreamer {
  priv mut settings : StreamSettings
  priv mut next_residency : Int64
  priv mut last_player : StreamChunkKey
  priv entries : Map[StreamChunkKey, ChunkEntry]
  priv durable_revs : Map[StreamChunkKey, Int64]
  priv pending_loads : Map[StreamChunkKey, Int64]
  priv in_flight : Map[StreamChunkKey, Int64]
  priv fallback_sync_queue : Map[StreamChunkKey, Int64]
  priv retry_counts : Map[StreamChunkKey, Int32]
  priv pending_evicts : Map[StreamChunkKey, Int64]
}

///|
pub fn ChunkStreamer::new(
  settings? : StreamSettings = StreamSettings::default(),
) -> ChunkStreamer {
  {
    settings,
    next_residency: 1L,
    last_player: { cx: 0, cz: 0 },
    entries: Map([]),
    durable_revs: Map([]),
    pending_loads: Map([]),
    in_flight: Map([]),
    fallback_sync_queue: Map([]),
    retry_counts: Map([]),
    pending_evicts: Map([]),
  }
}

///|
pub fn ChunkStreamer::settings(self : ChunkStreamer) -> StreamSettings {
  self.settings
}

///|
pub fn ChunkStreamer::resident_count(self : ChunkStreamer) -> Int32 {
  self.entries.length()
}

///|
pub fn ChunkStreamer::loaded_count(self : ChunkStreamer) -> Int32 {
  let mut count = 0
  for _, entry in self.entries {
    if entry.loaded {
      count += 1
    }
  }
  count
}

///|
pub fn ChunkStreamer::is_resident(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Bool {
  self.entries.contains(key)
}

///|
pub fn ChunkStreamer::is_loaded(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Bool {
  match self.entries.get(key) {
    Some(entry) => entry.loaded
    None => false
  }
}

///|
/// Returns `true` while a chunk is not yet loaded (scheduled in flight or absent).
pub fn ChunkStreamer::is_pending(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Bool {
  match self.entries.get(key) {
    Some(entry) => !entry.loaded
    None => true
  }
}

///|
pub fn ChunkStreamer::residency_of(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Int64? {
  match self.entries.get(key) {
    Some(entry) => Some(entry.residency)
    None => None
  }
}

///|
pub fn ChunkStreamer::durable_revision(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Int64 {
  self.durable_revs.get(key).unwrap_or(0L)
}

///|
pub fn ChunkStreamer::dirty_revision(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Int64 {
  match self.entries.get(key) {
    Some(entry) => entry.dirty_rev
    None => self.durable_revision(key)
  }
}

///|
pub fn ChunkStreamer::is_dirty(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Bool {
  match self.entries.get(key) {
    Some(entry) => entry.dirty_rev > self.durable_revision(key)
    None => false
  }
}

///|
///|
/// Returns the number of live, unloaded pending chunk loads, including queued
/// `pending_loads`, dispatched `in_flight` requests, and exhausted
/// `fallback_sync_queue` entries (excluding stale entries), so the HUD never
/// hides stranded loads (`SC3-A-012`, `SC3-A-019`).
pub fn ChunkStreamer::pending_load_count(self : ChunkStreamer) -> Int32 {
  let mut count = 0
  for key, res in self.pending_loads {
    match self.entries.get(key) {
      Some(entry) if !entry.loaded && entry.residency == res => count += 1
      _ => ()
    }
  }
  for key, res in self.in_flight {
    if !self.pending_loads.contains(key) {
      match self.entries.get(key) {
        Some(entry) if !entry.loaded && entry.residency == res => count += 1
        _ => ()
      }
    }
  }
  for key, res in self.fallback_sync_queue {
    if !self.pending_loads.contains(key) && !self.in_flight.contains(key) {
      match self.entries.get(key) {
        Some(entry) if !entry.loaded && entry.residency == res => count += 1
        _ => ()
      }
    }
  }
  count
}

///|
/// Returns the number of live exhausted chunks queued for bounded sync fallback.
pub fn ChunkStreamer::fallback_sync_count(self : ChunkStreamer) -> Int32 {
  let mut count = 0
  for key, res in self.fallback_sync_queue {
    match self.entries.get(key) {
      Some(entry) if !entry.loaded && entry.residency == res => count += 1
      _ => ()
    }
  }
  count
}

///|
/// Drains up to `max_count` exhausted chunks from `fallback_sync_queue` ordered
/// nearest-first so ONLY keys that exhausted worker retries run sync fallback.
pub fn ChunkStreamer::drain_fallback_sync_loads(
  self : ChunkStreamer,
  max_count : Int32,
) -> Array[(StreamChunkKey, Int64)] {
  if max_count <= 0 || self.fallback_sync_queue.is_empty() {
    return []
  }
  let valid : Array[(StreamChunkKey, Int64)] = []
  let stale : Array[StreamChunkKey] = []
  for key, res in self.fallback_sync_queue {
    match self.entries.get(key) {
      Some(entry) if !entry.loaded && entry.residency == res =>
        valid.push((key, res))
      _ => stale.push(key)
    }
  }
  for key in stale {
    self.fallback_sync_queue.remove(key)
  }
  let player = self.last_player
  valid.sort_by((a, b) => {
    let da = a.0.sq_dist(player)
    let db = b.0.sq_dist(player)
    if da != db {
      da.compare(db)
    } else {
      Compare::compare(a.0, b.0)
    }
  })
  let take = if valid.length() < max_count { valid.length() } else { max_count }
  let out : Array[(StreamChunkKey, Int64)] = []
  for i in 0..<take {
    let item = valid[i]
    self.fallback_sync_queue.remove(item.0)
    self.in_flight[item.0] = item.1
    out.push(item)
  }
  out
}

///|
/// Moves an active in-flight chunk back into `pending_loads` without consuming
/// a retry attempt (e.g. on worker restart or benign cancellation).
pub fn ChunkStreamer::clear_in_flight_to_pending(
  self : ChunkStreamer,
  cx : Int32,
  cz : Int32,
  residency : Int64,
) -> Bool {
  let key : StreamChunkKey = { cx, cz }
  self.in_flight.remove(key)
  match self.entries.get(key) {
    Some(entry) if !entry.loaded && entry.residency == residency => {
      self.pending_loads[key] = residency
      true
    }
    _ => false
  }
}

///|
/// Returns the number of live in-flight chunk loads currently awaiting completion.
pub fn ChunkStreamer::in_flight_count(self : ChunkStreamer) -> Int32 {
  let mut count = 0
  for key, res in self.in_flight {
    match self.entries.get(key) {
      Some(entry) if !entry.loaded && entry.residency == res => count += 1
      _ => ()
    }
  }
  count
}

///|
/// Returns the retry count recorded for `key` under its current residency.
pub fn ChunkStreamer::retry_count_of(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Int32 {
  self.retry_counts.get(key).unwrap_or(0)
}

///|
/// Requeues a failed in-flight chunk load into `pending_loads` if `residency`
/// still matches the active unloaded entry and its retry count is strictly below
/// `max_retries`. When retries are exhausted for a live entry, moves the key
/// into `fallback_sync_queue` (never dropping it) and returns `false` (`SC3-A-019`).
pub fn ChunkStreamer::requeue_failed_load(
  self : ChunkStreamer,
  cx : Int32,
  cz : Int32,
  residency : Int64,
  max_retries : Int32,
) -> Bool {
  let key : StreamChunkKey = { cx, cz }
  self.in_flight.remove(key)
  match self.entries.get(key) {
    Some(entry) if !entry.loaded && entry.residency == residency => {
      let prev = self.retry_counts.get(key).unwrap_or(0)
      if max_retries <= 0 || prev >= max_retries {
        self.fallback_sync_queue[key] = residency
        return false
      }
      self.retry_counts[key] = prev + 1
      self.pending_loads[key] = residency
      true
    }
    _ => false
  }
}

///|
/// Drains up to `max_count` queued chunk loads ordered **nearest-first** by
/// squared distance to the latest player chunk (`last_player`), breaking ties
/// deterministically by coordinate order (`SC3-A-016`). Enqueue/cancel are O(1)
/// map updates and drain sorts the pending set nearest-first, recording drained
/// items in `in_flight` until `mark_loaded`, `requeue_failed_load`, or eviction.
pub fn ChunkStreamer::drain_pending_loads(
  self : ChunkStreamer,
  max_count : Int32,
) -> Array[(StreamChunkKey, Int64)] {
  if max_count <= 0 || self.pending_loads.is_empty() {
    return []
  }
  let valid : Array[(StreamChunkKey, Int64)] = []
  let stale : Array[StreamChunkKey] = []
  for key, res in self.pending_loads {
    match self.entries.get(key) {
      Some(entry) if !entry.loaded && entry.residency == res =>
        valid.push((key, res))
      _ => stale.push(key)
    }
  }
  for key in stale {
    self.pending_loads.remove(key)
  }
  let player = self.last_player
  valid.sort_by((a, b) => {
    let da = a.0.sq_dist(player)
    let db = b.0.sq_dist(player)
    if da != db {
      da.compare(db)
    } else {
      Compare::compare(a.0, b.0)
    }
  })
  let take = if valid.length() < max_count { valid.length() } else { max_count }
  let out : Array[(StreamChunkKey, Int64)] = []
  for i in 0..<take {
    let item = valid[i]
    self.pending_loads.remove(item.0)
    self.in_flight[item.0] = item.1
    out.push(item)
  }
  out
}

///|
pub fn ChunkStreamer::pending_evict_count(self : ChunkStreamer) -> Int32 {
  self.pending_evicts.length()
}

///|
/// Drains up to `max_count` queued chunk evictions paired with their evicted
/// residency tokens. Any key that has been re-scheduled into `entries` is
/// automatically cancelled and never returned.
pub fn ChunkStreamer::drain_pending_evicts_with_residency(
  self : ChunkStreamer,
  max_count : Int32,
) -> Array[(StreamChunkKey, Int64)] {
  if max_count <= 0 || self.pending_evicts.is_empty() {
    return []
  }
  let valid : Array[(StreamChunkKey, Int64)] = []
  let cancelled : Array[StreamChunkKey] = []
  for key, res in self.pending_evicts {
    if self.entries.contains(key) {
      cancelled.push(key)
    } else {
      valid.push((key, res))
    }
  }
  for key in cancelled {
    self.pending_evicts.remove(key)
  }
  valid.sort_by((a, b) => Compare::compare(a.0, b.0))
  let take = if valid.length() < max_count { valid.length() } else { max_count }
  let out : Array[(StreamChunkKey, Int64)] = []
  for i in 0..<take {
    let item = valid[i]
    self.pending_evicts.remove(item.0)
    out.push(item)
  }
  out
}

///|
/// Drains up to `max_count` queued chunk evictions in deterministic order.
/// Evictions cancelled by a subsequent re-schedule are never returned.
pub fn ChunkStreamer::drain_pending_evicts(
  self : ChunkStreamer,
  max_count : Int32,
) -> Array[StreamChunkKey] {
  let pairs = self.drain_pending_evicts_with_residency(max_count)
  let out : Array[StreamChunkKey] = []
  for item in pairs {
    out.push(item.0)
  }
  out
}

///|
pub fn ChunkStreamer::mark_loaded(
  self : ChunkStreamer,
  key : StreamChunkKey,
  residency : Int64,
) -> Bool {
  match self.entries.get(key) {
    Some(entry) =>
      if entry.residency == residency {
        entry.loaded = true
        self.pending_loads.remove(key)
        self.in_flight.remove(key)
        self.fallback_sync_queue.remove(key)
        self.retry_counts.remove(key)
        true
      } else {
        false
      }
    None => false
  }
}

///|
pub fn ChunkStreamer::mark_dirty(
  self : ChunkStreamer,
  key : StreamChunkKey,
  rev : Int64,
) -> Unit {
  match self.entries.get(key) {
    Some(entry) =>
      if rev > entry.dirty_rev {
        entry.dirty_rev = rev
      }
    None => ()
  }
}

///|
pub fn ChunkStreamer::mark_durable(
  self : ChunkStreamer,
  key : StreamChunkKey,
  rev : Int64,
) -> Unit {
  let cur = self.durable_revision(key)
  if rev > cur {
    self.durable_revs[key] = rev
  }
}

///|
pub fn ChunkStreamer::add_dependency(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Unit {
  match self.entries.get(key) {
    Some(entry) => entry.active_deps += 1
    None => ()
  }
}

///|
pub fn ChunkStreamer::remove_dependency(
  self : ChunkStreamer,
  key : StreamChunkKey,
) -> Unit {
  match self.entries.get(key) {
    Some(entry) =>
      if entry.active_deps > 0 {
        entry.active_deps -= 1
      }
    None => ()
  }
}

///|
fn ChunkStreamer::schedule_missing_around(
  self : ChunkStreamer,
  player : StreamChunkKey,
  radius : Int32,
) -> Array[StreamAction] {
  let eff_radius = if radius < 0 { 0L } else { radius.to_int64() }
  let pcx = player.cx.to_int64()
  let pcz = player.cz.to_int64()
  let candidates : Array[StreamChunkKey] = []
  let mut dz = -eff_radius
  while dz <= eff_radius {
    let cz64 = pcz + dz
    if cz64 >= STREAM_CHUNK_MIN && cz64 <= STREAM_CHUNK_MAX {
      let mut dx = -eff_radius
      while dx <= eff_radius {
        let cx64 = pcx + dx
        if cx64 >= STREAM_CHUNK_MIN && cx64 <= STREAM_CHUNK_MAX {
          let key : StreamChunkKey = { cx: cx64.to_int(), cz: cz64.to_int() }
          if !self.entries.contains(key) {
            candidates.push(key)
          }
        }
        dx += 1L
      }
    }
    dz += 1L
  }
  candidates.sort_by((a, b) => {
    let da = a.chebyshev_dist(player)
    let db = b.chebyshev_dist(player)
    if da != db {
      da.compare(db)
    } else {
      Compare::compare(a, b)
    }
  })
  let actions : Array[StreamAction] = []
  for key in candidates {
    let residency = self.next_residency
    self.next_residency += 1L
    let durable = self.durable_revision(key)
    self.entries[key] = {
      residency,
      loaded: false,
      dirty_rev: durable,
      active_deps: 0,
    }
    // Cancel any queued eviction for this key immediately on re-schedule (RC3-H2)
    self.pending_evicts.remove(key)
    self.in_flight.remove(key)
    self.fallback_sync_queue.remove(key)
    self.retry_counts.remove(key)
    self.pending_loads[key] = residency
    actions.push(Load(key, residency))
  }
  actions
}

///|
/// Schedules every missing in-domain chunk within the configured streaming radius
/// around `player` using signed `(cx, cz)` keys.
pub fn ChunkStreamer::on_open(
  self : ChunkStreamer,
  player : StreamChunkKey,
) -> Array[StreamAction] {
  self.last_player = player
  self.schedule_missing_around(player, self.settings.streaming_radius)
}

///|
/// Updates streaming settings, schedules missing in-domain chunks within
/// `settings.streaming_radius`, and evicts clean chunks beyond
/// `settings.eviction_distance` with no active dependency and whose edit revision
/// is at or below `durable_revision(key)`.
pub fn ChunkStreamer::update(
  self : ChunkStreamer,
  player : StreamChunkKey,
  settings : StreamSettings,
) -> Array[StreamAction] {
  self.last_player = player
  self.settings = settings
  let eff_radius = if settings.streaming_radius < 0 {
    0
  } else {
    settings.streaming_radius
  }
  let eff_evict = if settings.eviction_distance < eff_radius {
    eff_radius.to_int64()
  } else {
    settings.eviction_distance.to_int64()
  }
  let actions = self.schedule_missing_around(player, eff_radius)
  let to_evict : Array[StreamChunkKey] = []
  for key, entry in self.entries {
    if key.chebyshev_dist(player) > eff_evict {
      let durable = self.durable_revision(key)
      if entry.dirty_rev <= durable && entry.active_deps == 0 {
        to_evict.push(key)
      }
    }
  }
  to_evict.sort_by((a, b) => Compare::compare(a, b))
  for key in to_evict {
    let evicted_res = match self.entries.get(key) {
      Some(entry) => entry.residency
      None => 0L
    }
    self.entries.remove(key)
    self.pending_loads.remove(key)
    self.in_flight.remove(key)
    self.fallback_sync_queue.remove(key)
    self.retry_counts.remove(key)
    self.pending_evicts[key] = evicted_res
    actions.push(Evict(key))
  }
  actions
}

///|
fn trace_pending_boundary(
  origin : (Double, Double, Double),
  dir : (Double, Double, Double),
  max_dist : Double,
  pending_fn : (StreamChunkKey) -> Bool,
  backoff_eps : Double,
) -> PendingBlockResult {
  let (ox, oy, oz) = origin
  let (dx, dy, dz) = dir
  let start_key = chunk_key_from_world_pos(ox, oz)
  if pending_fn(start_key) {
    return {
      blocked: true,
      stop_pos: origin,
      blocked_chunk: Some(start_key),
      distance: 0.0,
    }
  }
  let len_sq = dx * dx + dy * dy + dz * dz
  if max_dist <= 0.0 || len_sq <= 1.0e-24 {
    return {
      blocked: false,
      stop_pos: origin,
      blocked_chunk: None,
      distance: 0.0,
    }
  }
  let inv_len = 1.0 / len_sq.sqrt()
  let ux = dx * inv_len
  let uy = dy * inv_len
  let uz = dz * inv_len
  let end_pos = (
    ox + ux * max_dist,
    oy + uy * max_dist,
    oz + uz * max_dist,
  )
  let huge = max_dist + 1.0e9
  let mut cx = start_key.cx
  let mut cz = start_key.cz
  let (step_x, init_t_max_x, t_delta_x) = if ux > 1.0e-12 {
    let next_bound = (cx.to_double() + 1.0) * 16.0
    (1, (next_bound - ox) / ux, 16.0 / ux)
  } else if ux < -1.0e-12 {
    let next_bound = cx.to_double() * 16.0
    (-1, (next_bound - ox) / ux, -16.0 / ux)
  } else {
    (0, huge, huge)
  }
  let (step_z, init_t_max_z, t_delta_z) = if uz > 1.0e-12 {
    let next_bound = (cz.to_double() + 1.0) * 16.0
    (1, (next_bound - oz) / uz, 16.0 / uz)
  } else if uz < -1.0e-12 {
    let next_bound = cz.to_double() * 16.0
    (-1, (next_bound - oz) / uz, -16.0 / uz)
  } else {
    (0, huge, huge)
  }
  let mut t_max_x = init_t_max_x
  let mut t_max_z = init_t_max_z
  let corner_eps = 1.0e-12
  for ;; {
    let t_next = if t_max_x <= t_max_z { t_max_x } else { t_max_z }
    if t_next > max_dist {
      return {
        blocked: false,
        stop_pos: end_pos,
        blocked_chunk: None,
        distance: max_dist,
      }
    }
    let hit_x = (t_max_x - t_next).abs() <= corner_eps && step_x != 0
    let hit_z = (t_max_z - t_next).abs() <= corner_eps && step_z != 0
    if hit_x && hit_z {
      let kx : StreamChunkKey = { cx: cx + step_x, cz }
      let kz : StreamChunkKey = { cx, cz: cz + step_z }
      let kxz : StreamChunkKey = { cx: cx + step_x, cz: cz + step_z }
      let blocked_opt : StreamChunkKey? = if pending_fn(kx) {
        Some(kx)
      } else if pending_fn(kz) {
        Some(kz)
      } else if pending_fn(kxz) {
        Some(kxz)
      } else {
        None
      }
      match blocked_opt {
        Some(bk) => {
          let t_stop = if t_next > backoff_eps {
            t_next - backoff_eps
          } else {
            0.0
          }
          return {
            blocked: true,
            stop_pos: (ox + ux * t_stop, oy + uy * t_stop, oz + uz * t_stop),
            blocked_chunk: Some(bk),
            distance: t_stop,
          }
        }
        None => {
          cx += step_x
          cz += step_z
          t_max_x += t_delta_x
          t_max_z += t_delta_z
        }
      }
    } else if hit_x {
      let next_key : StreamChunkKey = { cx: cx + step_x, cz }
      if pending_fn(next_key) {
        let t_stop = if t_next > backoff_eps {
          t_next - backoff_eps
        } else {
          0.0
        }
        return {
          blocked: true,
          stop_pos: (ox + ux * t_stop, oy + uy * t_stop, oz + uz * t_stop),
          blocked_chunk: Some(next_key),
          distance: t_stop,
        }
      }
      cx += step_x
      t_max_x += t_delta_x
    } else if hit_z {
      let next_key : StreamChunkKey = { cx, cz: cz + step_z }
      if pending_fn(next_key) {
        let t_stop = if t_next > backoff_eps {
          t_next - backoff_eps
        } else {
          0.0
        }
        return {
          blocked: true,
          stop_pos: (ox + ux * t_stop, oy + uy * t_stop, oz + uz * t_stop),
          blocked_chunk: Some(next_key),
          distance: t_stop,
        }
      }
      cz += step_z
      t_max_z += t_delta_z
    } else {
      return {
        blocked: false,
        stop_pos: end_pos,
        blocked_chunk: None,
        distance: max_dist,
      }
    }
  }
}

///|
/// Traces a ray against pending chunk boundaries and stops at the first pending
/// boundary encountered within `max_dist`.
pub fn raycast_blocked_by_pending(
  origin : (Double, Double, Double),
  dir : (Double, Double, Double),
  max_dist : Double,
  pending_fn : (StreamChunkKey) -> Bool,
) -> PendingBlockResult {
  trace_pending_boundary(origin, dir, max_dist, pending_fn, 0.0)
}

///|
/// Clamps a player movement segment `[from, to]` so it stops at the first
/// pending chunk boundary without entering the pending chunk.
pub fn movement_blocked_by_pending(
  from : (Double, Double, Double),
  to : (Double, Double, Double),
  pending_fn : (StreamChunkKey) -> Bool,
) -> PendingBlockResult {
  let (fx, fy, fz) = from
  let (tx, ty, tz) = to
  let dx = tx - fx
  let dy = ty - fy
  let dz = tz - fz
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  trace_pending_boundary(from, (dx, dy, dz), dist, pending_fn, 1.0e-4)
}

///|
/// Returns `true` if a block edit from `origin` targeting `target_block` is
/// blocked either because the target chunk is pending or because the line of
/// sight crosses a pending chunk.
pub fn edit_blocked_by_pending(
  origin : (Double, Double, Double),
  target_block : (Int32, Int32, Int32),
  pending_fn : (StreamChunkKey) -> Bool,
) -> Bool {
  let (bx, by, bz) = target_block
  let target_pos = (
    bx.to_double() + 0.5,
    by.to_double() + 0.5,
    bz.to_double() + 0.5,
  )
  let target_key = chunk_key_from_world_pos(target_pos.0, target_pos.2)
  if pending_fn(target_key) {
    return true
  }
  let (ox, oy, oz) = origin
  let dx = target_pos.0 - ox
  let dy = target_pos.1 - oy
  let dz = target_pos.2 - oz
  let dist = (dx * dx + dy * dy + dz * dz).sqrt()
  raycast_blocked_by_pending(origin, (dx, dy, dz), dist, pending_fn).blocked
}
