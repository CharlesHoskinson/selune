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
pub const GEN_CHUNK_PAYLOAD_BYTES : Int32 = 532

///|
fn splitmix64(x0 : UInt64) -> UInt64 {
  let mut z = x0 + 0x9e3779b97f4a7c15UL
  z = (z ^ (z >> 30)) * 0xbf58476d1ce4e5b9UL
  z = (z ^ (z >> 27)) * 0x94d049bb133111ebUL
  z ^ (z >> 31)
}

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
/// Deterministic off-thread chunk generation payload exported to the worker.
/// Layout: 4B magic "SC3C" + 4B cx + 4B cz + 8B residency + 256B heights + 256B biomes.
pub fn mc_gen_chunk(cx : Int32, cz : Int32, residency : Int64) -> Bytes {
  let out = FixedArray::make(GEN_CHUNK_PAYLOAD_BYTES, b'\x00')
  out[0] = b'S'
  out[1] = b'C'
  out[2] = b'3'
  out[3] = b'C'
  write_i32_le(out, 4, cx)
  write_i32_le(out, 8, cz)
  write_i64_le(out, 12, residency)
  let cx_u = cx.to_int64().reinterpret_as_uint64()
  let cz_u = cz.to_int64().reinterpret_as_uint64()
  let chunk_seed = splitmix64((cx_u * 0x517cc1b727220a95UL) ^ cz_u)
  for lz in 0..<16 {
    for lx in 0..<16 {
      let cell_idx = lz * 16 + lx
      let h = splitmix64(chunk_seed ^ cell_idx.to_uint64())
      let surface_y = 48UL + (h & 0x3FUL)
      let biome_id = (h >> 8) & 0x0FUL
      out[20 + cell_idx] = surface_y.to_byte()
      out[276 + cell_idx] = biome_id.to_byte()
    }
  }
  Bytes::from_array(out)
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
  priv render_thread_gen_calls : Int32
  priv render_thread_blocking_waits : Int32
  priv mut frames_advanced : Int32
}

///|
pub fn GenWorkerCoordinator::new(
  world_id : String,
  worker_available? : Bool = true,
  create_error? : String = "worker creation failed",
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
    frames_advanced: 0,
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
pub fn GenWorkerCoordinator::frames_advanced(
  self : GenWorkerCoordinator,
) -> Int32 {
  self.frames_advanced
}

///|
/// Enqueues an off-thread generation request for `(active_world_id, key, residency)`.
/// Never runs generation on the render thread. If the worker could not be created
/// or has crashed, reports `Some(Failed(reason))` immediately and publishes nothing.
pub fn GenWorkerCoordinator::enqueue(
  self : GenWorkerCoordinator,
  key : StreamChunkKey,
  residency : Int64,
) -> GenReply? {
  let req : GenRequest = { world_id: self.active_world_id, key, residency }
  match self.worker_state {
    Ready => {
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
/// Advances one render frame without blocking on any in-flight worker request.
pub fn GenWorkerCoordinator::step_render_frame(
  self : GenWorkerCoordinator,
) -> Int32 {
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
/// Runs one off-thread worker job to completion and returns its envelope.
pub fn run_worker_job(req : GenRequest) -> GenReplyEnvelope {
  let payload = mc_gen_chunk(req.key.cx, req.key.cz, req.residency)
  { request: req, reply: Ok(payload) }
}
