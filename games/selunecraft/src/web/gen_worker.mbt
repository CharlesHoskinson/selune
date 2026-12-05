///|
/// Outcome of an off-thread chunk generation worker request.
#derive(Eq, Debug)
pub(all) enum GenReply {
  Ok(Bytes)
  Failed(String)
}

///|
/// Identity of an in-flight chunk generation request.
#derive(Eq, Compare, Hash, Debug)
pub(all) struct GenRequest {
  world_id : String
  key : StreamChunkKey
  residency : Int64
}

///|
/// Lifecycle state of the chunk generation worker.
#derive(Eq, Debug)
pub(all) enum WorkerState {
  Ready
  CreationFailed(String)
  Crashed(String)
}

///|
/// Result of delivering a worker reply to `GenWorkerCoordinator`.
#derive(Eq, Debug)
pub(all) enum ReplyDisposition {
  Published(GenRequest, Bytes)
  ReportedFailed(GenRequest, String)
  DiscardedStale(GenRequest)
}

///|
/// Envelope pairing a generation request with its worker reply.
#derive(Eq, Debug)
pub(all) struct GenReplyEnvelope {
  request : GenRequest
  reply : GenReply
}

///|
/// Byte length of the canonical off-thread chunk payload:
/// 28-byte header ("SC3C" + cx + cz + residency + seed_lo + seed_hi) + 12288 * 2 canonical voxel bytes.
pub const GEN_CHUNK_PAYLOAD_BYTES : Int32 = 28 + @world.CHUNK_VOXEL_COUNT * 2

///|
fn write_i32_le(buf : FixedArray[Byte], offset : Int, value : Int32) -> Unit {
  let u = value.reinterpret_as_uint()
  buf[offset] = (u & 0xFFU).to_byte()
  buf[offset + 1] = ((u >> 8) & 0xFFU).to_byte()
  buf[offset + 2] = ((u >> 16) & 0xFFU).to_byte()
  buf[offset + 3] = ((u >> 24) & 0xFFU).to_byte()
}

///|
fn write_i64_le(buf : FixedArray[Byte], offset : Int, value : Int64) -> Unit {
  let u = value.reinterpret_as_uint64()
  for i in 0..<8 {
    buf[offset + i] = ((u >> (i * 8)) & 0xFFUL).to_byte()
  }
}

///|
fn read_i32_le(bytes : Bytes, offset : Int) -> Int32 {
  let b0 = bytes[offset].to_uint()
  let b1 = bytes[offset + 1].to_uint()
  let b2 = bytes[offset + 2].to_uint()
  let b3 = bytes[offset + 3].to_uint()
  (b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)).reinterpret_as_int()
}

///|
fn read_i64_le(bytes : Bytes, offset : Int) -> Int64 {
  let mut acc = 0UL
  for i in 0..<8 {
    acc = acc | (bytes[offset + i].to_uint64() << (i * 8))
  }
  acc.reinterpret_as_int64()
}

///|
/// Deterministic off-thread chunk generation payload backed by `@world.generate_chunk`.
/// Layout: 4B magic "SC3C" + 4B cx + 4B cz + 8B residency + 4B seed_lo + 4B seed_hi
/// + 24576B canonical `(id, meta)` voxel pairs from `@world.ChunkData::canonical_bytes`.
pub fn mc_gen_chunk_with_params(
  params : @world.GenParams,
  cx : Int32,
  cz : Int32,
  residency : Int64,
) -> Bytes {
  let chunk = @world.generate_chunk(params, { cx, cz })
  let canonical = chunk.canonical_bytes()
  let voxel_bytes = @world.CHUNK_VOXEL_COUNT * 2
  let out = FixedArray::make(GEN_CHUNK_PAYLOAD_BYTES, b'\x00')
  out[0] = b'S'
  out[1] = b'C'
  out[2] = b'3'
  out[3] = b'C'
  write_i32_le(out, 4, cx)
  write_i32_le(out, 8, cz)
  write_i64_le(out, 12, residency)
  let seed_lo = (params.seed & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let seed_hi = ((params.seed >> 32) & 0xFFFFFFFFUL)
    .to_uint()
    .reinterpret_as_int()
  write_i32_le(out, 20, seed_lo)
  write_i32_le(out, 24, seed_hi)
  for i in 0..<voxel_bytes {
    out[28 + i] = canonical[12 + i]
  }
  Bytes::from_array(out)
}

///|
/// Exported off-thread chunk generator calling the canonical `@world.generate_chunk`.
#export_name("mc_gen_chunk")
pub fn mc_gen_chunk(
  seed_lo : Int32,
  seed_hi : Int32,
  cx : Int32,
  cz : Int32,
  residency : Int64,
) -> Bytes {
  let lo = seed_lo.reinterpret_as_uint().to_uint64()
  let hi = seed_hi.reinterpret_as_uint().to_uint64()
  let seed = (hi << 32) | lo
  let params = @world.GenParams::default(seed)
  mc_gen_chunk_with_params(params, cx, cz, residency)
}

///|
/// Three-argument compatibility wrapper using seed `0`.
pub fn mc_gen_chunk_default_seed(
  cx : Int32,
  cz : Int32,
  residency : Int64,
) -> Bytes {
  mc_gen_chunk(0, 0, cx, cz, residency)
}

///|
/// Checks that a payload produced by `mc_gen_chunk` has a complete header
/// matching `(cx, cz, residency)`.
pub fn gen_chunk_payload_valid(
  bytes : Bytes,
  cx : Int32,
  cz : Int32,
  residency : Int64,
) -> Bool {
  if bytes.length() != GEN_CHUNK_PAYLOAD_BYTES {
    return false
  }
  if bytes[0] != b'S' || bytes[1] != b'C' || bytes[2] != b'3' || bytes[3] != b'C' {
    return false
  }
  read_i32_le(bytes, 4) == cx &&
  read_i32_le(bytes, 8) == cz &&
  read_i64_le(bytes, 12) == residency
}

///|
/// Reads the `(seed_lo, seed_hi)` header stored inside a `mc_gen_chunk` payload.
pub fn gen_chunk_payload_seed(bytes : Bytes) -> (Int32, Int32)? {
  if bytes.length() != GEN_CHUNK_PAYLOAD_BYTES {
    return None
  }
  if bytes[0] != b'S' || bytes[1] != b'C' || bytes[2] != b'3' || bytes[3] != b'C' {
    return None
  }
  Some((read_i32_le(bytes, 20), read_i32_le(bytes, 24)))
}

///|
/// Live production generation telemetry counters shared with `EngineState` / `bridge.mbt`
/// so `SC3-A-012` honestly distinguishes main-thread vs worker chunk generations.
let live_render_thread_gen_calls : Ref[Int32] = { val: 0 }

///|
let live_worker_gen_completed : Ref[Int32] = { val: 0 }

///|
/// Records one synchronous chunk generation executed on the main/render thread.
pub fn record_render_thread_gen() -> Int32 {
  live_render_thread_gen_calls.val = live_render_thread_gen_calls.val + 1
  live_render_thread_gen_calls.val
}

///|
/// Records one off-thread worker chunk generation completion applied to world state.
pub fn record_worker_gen_completed() -> Int32 {
  live_worker_gen_completed.val = live_worker_gen_completed.val + 1
  live_worker_gen_completed.val
}

///|
pub fn live_render_thread_gen_count() -> Int32 {
  live_render_thread_gen_calls.val
}

///|
pub fn live_worker_gen_completed_count() -> Int32 {
  live_worker_gen_completed.val
}

///|
pub fn reset_live_gen_counters() -> Unit {
  live_render_thread_gen_calls.val = 0
  live_worker_gen_completed.val = 0
}

///|
/// Off-thread generation coordinator: tracks active `(world_id, key, residency)`
/// requests, handles startup and runtime worker failures without publishing
/// partial chunks, and discards stale replies.
pub struct GenWorkerCoordinator {
  priv mut active_world_id : String
  priv mut worker_state : WorkerState
  priv in_flight : Map[StreamChunkKey, GenRequest]
  priv published : Map[StreamChunkKey, (Int64, Bytes)]
  priv failed_log : Array[(GenRequest, String)]
  priv mut discarded_count : Int32
  priv mut render_thread_gen_calls : Int32
  priv mut render_thread_blocking_waits : Int32
  priv mut worker_gen_completed : Int32
  priv mut frames_advanced : Int32
  priv allow_render_thread_fallback : Bool
  priv seed_lo : Int32
  priv seed_hi : Int32
}

///|
pub fn GenWorkerCoordinator::new(
  world_id : String,
  worker_available? : Bool = true,
  create_error? : String = "worker creation failed",
  allow_render_thread_fallback? : Bool = false,
  seed_lo? : Int32 = 0,
  seed_hi? : Int32 = 0,
) -> GenWorkerCoordinator {
  let state : WorkerState = if worker_available {
    Ready
  } else {
    CreationFailed(create_error)
  }
  {
    active_world_id: world_id,
    worker_state: state,
    in_flight: Map([]),
    published: Map([]),
    failed_log: [],
    discarded_count: 0,
    render_thread_gen_calls: 0,
    render_thread_blocking_waits: 0,
    worker_gen_completed: 0,
    frames_advanced: 0,
    allow_render_thread_fallback,
    seed_lo,
    seed_hi,
  }
}

///|
pub fn GenWorkerCoordinator::world_id(self : GenWorkerCoordinator) -> String {
  self.active_world_id
}

///|
pub fn GenWorkerCoordinator::worker_state(
  self : GenWorkerCoordinator,
) -> WorkerState {
  self.worker_state
}

///|
pub fn GenWorkerCoordinator::is_in_flight(
  self : GenWorkerCoordinator,
  key : StreamChunkKey,
) -> Bool {
  self.in_flight.contains(key)
}

///|
pub fn GenWorkerCoordinator::in_flight_count(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.in_flight.length()
}

///|
pub fn GenWorkerCoordinator::published_payload(
  self : GenWorkerCoordinator,
  key : StreamChunkKey,
) -> Bytes? {
  match self.published.get(key) {
    Some((_, bytes)) => Some(bytes)
    None => None
  }
}

///|
pub fn GenWorkerCoordinator::published_residency(
  self : GenWorkerCoordinator,
  key : StreamChunkKey,
) -> Int64? {
  match self.published.get(key) {
    Some((res, _)) => Some(res)
    None => None
  }
}

///|
pub fn GenWorkerCoordinator::published_count(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.published.length()
}

///|
pub fn GenWorkerCoordinator::failed_requests(
  self : GenWorkerCoordinator,
) -> Array[(GenRequest, String)] {
  self.failed_log.copy()
}

///|
pub fn GenWorkerCoordinator::discarded_stale_count(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.discarded_count
}

///|
pub fn GenWorkerCoordinator::render_thread_gen_calls(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.render_thread_gen_calls
}

///|
pub fn GenWorkerCoordinator::render_thread_blocking_waits(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.render_thread_blocking_waits
}

///|
pub fn GenWorkerCoordinator::worker_gen_completed(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.worker_gen_completed
}

///|
pub fn GenWorkerCoordinator::record_render_thread_gen(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.render_thread_gen_calls += 1
  let _ = record_render_thread_gen()
  self.render_thread_gen_calls
}

///|
pub fn GenWorkerCoordinator::record_worker_gen_completed(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.worker_gen_completed += 1
  let _ = record_worker_gen_completed()
  self.worker_gen_completed
}

///|
pub fn GenWorkerCoordinator::frames_advanced(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.frames_advanced
}

///|
/// Runs chunk generation synchronously on the render thread and increments the
/// real render-thread generation counter. Used to instrument and catch any
/// main-thread generation violation (`SC3-A-012`).
pub fn GenWorkerCoordinator::run_sync_on_render_thread(
  self : GenWorkerCoordinator,
  key : StreamChunkKey,
  residency : Int64,
) -> Bytes {
  let _ = self.record_render_thread_gen()
  mc_gen_chunk(self.seed_lo, self.seed_hi, key.cx, key.cz, residency)
}

///|
/// Synchronously blocks the render thread until all in-flight worker requests
/// finish, incrementing `render_thread_blocking_waits` and
/// `render_thread_gen_calls` for each chunk generated on the render thread.
pub fn GenWorkerCoordinator::block_on_in_flight(
  self : GenWorkerCoordinator,
) -> Int32 {
  if self.in_flight.is_empty() {
    return 0
  }
  self.render_thread_blocking_waits += 1
  let keys : Array[StreamChunkKey] = []
  for key, _ in self.in_flight {
    keys.push(key)
  }
  keys.sort_by((a, b) => Compare::compare(a, b))
  let mut completed = 0
  for key in keys {
    match self.in_flight.get(key) {
      Some(req) => {
        let bytes = self.run_sync_on_render_thread(req.key, req.residency)
        self.published[req.key] = (req.residency, bytes)
        completed += 1
      }
      None => ()
    }
  }
  self.in_flight.clear()
  completed
}

///|
/// Enqueues an off-thread generation request for `(active_world_id, key, residency)`.
/// Never runs generation on the render thread unless misconfigured with
/// `allow_render_thread_fallback = true`. If the worker could not be created
/// or has crashed, reports `Some(Failed(reason))` immediately and publishes nothing.
pub fn GenWorkerCoordinator::enqueue(
  self : GenWorkerCoordinator,
  key : StreamChunkKey,
  residency : Int64,
) -> GenReply? {
  let req : GenRequest = { world_id: self.active_world_id, key, residency }
  match self.worker_state {
    Ready =>
      if self.allow_render_thread_fallback {
        let bytes = self.run_sync_on_render_thread(key, residency)
        self.published[key] = (residency, bytes)
        Some(Ok(bytes))
      } else {
        self.in_flight[key] = req
        None
      }
    CreationFailed(reason) => {
      self.failed_log.push((req, reason))
      Some(Failed(reason))
    }
    Crashed(reason) => {
      self.failed_log.push((req, reason))
      Some(Failed(reason))
    }
  }
}

///|
/// Advances one render frame without blocking on any in-flight worker request
/// (unless misconfigured with `allow_render_thread_fallback = true`, in which
/// case blocking is instrumented and counted).
pub fn GenWorkerCoordinator::step_render_frame(
  self : GenWorkerCoordinator,
) -> Int32 {
  if self.allow_render_thread_fallback && !self.in_flight.is_empty() {
    let _ = self.block_on_in_flight()
  }
  self.frames_advanced += 1
  self.frames_advanced
}

///|
/// Cancels any active generation request and unpublishes chunk `key` on eviction.
pub fn GenWorkerCoordinator::on_evict(
  self : GenWorkerCoordinator,
  key : StreamChunkKey,
) -> Unit {
  self.in_flight.remove(key)
  self.published.remove(key)
}

///|
/// Switches the active world, invalidating all in-flight and published state
/// from the previous world so late replies are discarded.
pub fn GenWorkerCoordinator::replace_world(
  self : GenWorkerCoordinator,
  new_world_id : String,
) -> Unit {
  self.active_world_id = new_world_id
  self.in_flight.clear()
  self.published.clear()
}

///|
/// Handles a runtime worker crash after startup: fails every in-flight request
/// without publishing any partial chunk.
pub fn GenWorkerCoordinator::on_worker_crash(
  self : GenWorkerCoordinator,
  reason : String,
) -> Array[(GenRequest, String)] {
  self.worker_state = Crashed(reason)
  let failed_now : Array[(GenRequest, String)] = []
  let keys : Array[StreamChunkKey] = []
  for key, _ in self.in_flight {
    keys.push(key)
  }
  keys.sort_by((a, b) => Compare::compare(a, b))
  for key in keys {
    match self.in_flight.get(key) {
      Some(req) => {
        self.failed_log.push((req, reason))
        failed_now.push((req, reason))
      }
      None => ()
    }
  }
  self.in_flight.clear()
  failed_now
}

///|
/// Processes an incoming worker reply. Discards any reply whose `(world_id, key, residency)`
/// does not match the active in-flight request; never publishes on failure or empty payload.
pub fn GenWorkerCoordinator::on_reply(
  self : GenWorkerCoordinator,
  req : GenRequest,
  reply : GenReply,
) -> ReplyDisposition {
  if req.world_id != self.active_world_id {
    self.discarded_count += 1
    return DiscardedStale(req)
  }
  match self.in_flight.get(req.key) {
    Some(active) =>
      if active != req {
        self.discarded_count += 1
        return DiscardedStale(req)
      }
    None => {
      self.discarded_count += 1
      return DiscardedStale(req)
    }
  }
  self.in_flight.remove(req.key)
  match reply {
    Ok(bytes) =>
      if bytes.length() == 0 {
        let reason = "incomplete empty chunk payload"
        self.failed_log.push((req, reason))
        ReportedFailed(req, reason)
      } else {
        self.published[req.key] = (req.residency, bytes)
        let _ = self.record_worker_gen_completed()
        Published(req, bytes)
      }
    Failed(reason) => {
      self.failed_log.push((req, reason))
      ReportedFailed(req, reason)
    }
  }
}

///|
/// Applies a batch of `StreamAction`s from `ChunkStreamer` to this coordinator.
pub fn GenWorkerCoordinator::dispatch_stream_actions(
  self : GenWorkerCoordinator,
  actions : Array[StreamAction],
) -> Array[(GenRequest, String)] {
  let failures : Array[(GenRequest, String)] = []
  for action in actions {
    match action {
      Evict(key) => self.on_evict(key)
      Load(key, residency) =>
        match self.enqueue(key, residency) {
          Some(Failed(reason)) =>
            failures.push(({ world_id: self.active_world_id, key, residency }, reason))
          Some(Ok(_)) => ()
          None => ()
        }
    }
  }
  failures
}

///|
/// Runs one off-thread worker job to completion with an explicit 64-bit seed.
pub fn run_worker_job_with_seed(
  req : GenRequest,
  seed_lo : Int32,
  seed_hi : Int32,
) -> GenReplyEnvelope {
  let payload = mc_gen_chunk(
    seed_lo,
    seed_hi,
    req.key.cx,
    req.key.cz,
    req.residency,
  )
  { request: req, reply: Ok(payload) }
}

///|
/// Runs one off-thread worker job to completion with seed `0` and returns its envelope.
pub fn run_worker_job(req : GenRequest) -> GenReplyEnvelope {
  run_worker_job_with_seed(req, 0, 0)
}
