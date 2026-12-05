///|
/// Pure-MoonBit SelûneCraft v3 chunk worker runtime and pool driver (`SWB3-059`).
/// Replaces `games/selunecraft/web/gen_worker.js` with zero hand-written JS:
/// - Handles the `selune.web.v3/3` startup handshake (`SWB3-048`)
/// - Generates deterministic 24,604-byte `"SC3C"` worker chunk envelopes via `@scweb.mc_gen_chunk_with_params`
/// - Bridges `libs/jenevelle/worker.WorkerPool` with targeted per-key sync fallback (`SWB3-053`)
///   and authoritative pre-generation hydration (`SWB3-055`).

///|
pub const SELUNECRAFT_WORKER_MODULE_ID : String = "selunecraft_worker_v3"

///|
/// Reconstructs a 64-bit world seed from `(seed_lo, seed_hi)`.
pub fn seed_from_halves(seed_lo : Int, seed_hi : Int) -> UInt64 {
  seed_lo.reinterpret_as_uint().to_uint64() |
  (seed_hi.reinterpret_as_uint().to_uint64() << 32)
}

///|
/// Splits a 64-bit world seed into `(seed_lo, seed_hi)`.
pub fn seed_to_halves(seed : UInt64) -> (Int, Int) {
  let lo = (seed & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  let hi = ((seed >> 32) & 0xFFFFFFFFUL).to_uint().reinterpret_as_int()
  (lo, hi)
}

///|
/// Encodes the versioned `selune.web.v3/3` worker startup handshake (`SWB3-048`).
pub fn build_handshake_bytes(bundle_digest : String) -> Bytes {
  @jworker.encode_wire_handshake({
    abi_version: @jworker.WORKER_ABI_VERSION,
    module_id: SELUNECRAFT_WORKER_MODULE_ID,
    bundle_digest,
    schema_version: @jworker.WORKER_SCHEMA_VERSION,
  })
}

///|
/// Generates a canonical 24,604-byte `"SC3C"` worker chunk envelope using the
/// exact `@world.generate_chunk` / `@scweb.mc_gen_chunk_with_params` pipeline.
pub fn generate_worker_chunk_envelope(
  cx : Int,
  cz : Int,
  residency : UInt64,
  seed_lo : Int,
  seed_hi : Int,
  gen_ver : Int,
) -> Bytes {
  let seed = seed_from_halves(seed_lo, seed_hi)
  let params : @world.GenParams = {
    ..@world.GenParams::default(seed),
    generator_version: gen_ver,
  }
  @scweb.mc_gen_chunk_with_params(
    params,
    cx,
    cz,
    residency.reinterpret_as_int64(),
  )
}

///|
/// Pure MoonBit worker inbound frame handler: decodes a 52-byte `"JV3Q"`
/// request, generates the canonical 24,604-byte `"SC3C"` chunk envelope,
/// validates it, and encodes the `"JV3R"` reply frame.
pub fn handle_wire_request_bytes(req_bytes : Bytes) -> Bytes {
  match @jworker.decode_wire_request(req_bytes) {
    Err(_) => @jworker.encode_wire_crash("malformed worker request frame")
    Ok(tag) => {
      let env = generate_worker_chunk_envelope(
        tag.cx,
        tag.cz,
        tag.residency,
        tag.seed_lo,
        tag.seed_hi,
        tag.gen_ver,
      )
      match
        @jworker.validate_worker_envelope(
          env,
          tag.cx,
          tag.cz,
          tag.residency,
          tag.seed_lo,
          tag.seed_hi,
        ) {
        Ok(_) => @jworker.encode_wire_chunk_reply(tag, env)
        Err(_) =>
          @jworker.encode_wire_job_error(
            tag, "generated envelope failed self-validation",
          )
      }
    }
  }
}

///|
/// Ready chunk produced either off-thread by the worker or by targeted/dead sync fallback.
#derive(Eq, Debug)
pub(all) struct CompletedV3Chunk {
  cx : Int
  cz : Int
  residency : UInt64
  envelope : Bytes
  from_worker : Bool
}

///|
/// Main-thread SelûneCraft v3 worker client wrapping `@jworker.WorkerPool`.
pub struct V3WorkerClient {
  priv pool : @jworker.WorkerPool
  priv mut sync_fallbacks_executed : Int
  priv mut worker_completions : Int
}

///|
pub fn V3WorkerClient::new(
  port : &@jworker.WorkerPort,
  config : @jworker.WorkerModuleConfig,
  max_retries? : Int = @jworker.WORKER_DEFAULT_MAX_RETRIES,
) -> V3WorkerClient {
  {
    pool: @jworker.WorkerPool::new(port, config, max_retries~),
    sync_fallbacks_executed: 0,
    worker_completions: 0,
  }
}

///|
pub fn V3WorkerClient::start(
  self : V3WorkerClient,
) -> Result[Unit, @jworker.WorkerError] {
  self.pool.start()
}

///|
pub fn V3WorkerClient::pool(self : V3WorkerClient) -> @jworker.WorkerPool {
  self.pool
}

///|
pub fn V3WorkerClient::worker_completions(self : V3WorkerClient) -> Int {
  self.worker_completions
}

///|
pub fn V3WorkerClient::sync_fallbacks_executed(self : V3WorkerClient) -> Int {
  self.sync_fallbacks_executed
}

///|
/// Drains `(ChunkKey, residency)` pairs that timed out or failed so the app
/// shell can call `mc_v3_requeue_gen_request` (zero permanent terrain holes).
pub fn V3WorkerClient::take_requeue_keys(
  self : V3WorkerClient,
) -> Array[(@jworker.ChunkKey, UInt64)] {
  self.pool.take_requeue_keys()
}

///|
/// Marks an authoritatively hydrated (OPFS/IDB) chunk as loaded before generation (`SWB3-055`).
pub fn V3WorkerClient::mark_hydrated(
  self : V3WorkerClient,
  cx : Int,
  cz : Int,
  residency : UInt64,
) -> Unit {
  self.pool.mark_loaded(cx, cz, residency)
}

///|
pub fn V3WorkerClient::evict_chunk(
  self : V3WorkerClient,
  cx : Int,
  cz : Int,
) -> Unit {
  self.pool.evict_chunk(cx, cz)
}

///|
pub fn V3WorkerClient::request_chunk(
  self : V3WorkerClient,
  cx : Int,
  cz : Int,
  residency : UInt64,
  seed : UInt64,
  gen_ver : Int,
) -> Result[Bool, @jworker.WorkerError] {
  let (seed_lo, seed_hi) = seed_to_halves(seed)
  self.pool.enqueue_chunk(cx, cz, residency, seed_lo, seed_hi, gen_ver)
}

///|
/// Advances the pool, publishes valid off-thread worker replies, runs targeted
/// synchronous fallback ONLY for exhausted live keys (`SWB3-053`), and runs
/// bounded fallback (`max_dead_fallback_per_frame`) ONLY when the worker is `Unavailable`.
pub fn V3WorkerClient::poll_completed(
  self : V3WorkerClient,
  seed : UInt64,
  gen_ver : Int,
  max_dead_fallback_per_frame? : Int = 2,
) -> Array[CompletedV3Chunk] {
  let out : Array[CompletedV3Chunk] = []
  let (seed_lo, seed_hi) = seed_to_halves(seed)
  let settlements = self.pool.tick()
  for s in settlements {
    match s {
      Published(tag, payload) => {
        self.worker_completions = self.worker_completions + 1
        out.push({
          cx: tag.cx,
          cz: tag.cz,
          residency: tag.residency,
          envelope: payload,
          from_worker: true,
        })
      }
      TargetedFallback(key, residency, _) => {
        let env = generate_worker_chunk_envelope(
          key.cx,
          key.cz,
          residency,
          seed_lo,
          seed_hi,
          gen_ver,
        )
        self.pool.mark_loaded(key.cx, key.cz, residency)
        self.sync_fallbacks_executed = self.sync_fallbacks_executed + 1
        out.push({
          cx: key.cx,
          cz: key.cz,
          residency,
          envelope: env,
          from_worker: false,
        })
      }
      _ => ()
    }
  }
  // Drain targeted list bookkeeping and bounded dead-worker fallback if Unavailable.
  let _ = self.pool.take_targeted_fallbacks()
  let dead_jobs = self.pool.take_dead_worker_fallbacks(
    max_dead_fallback_per_frame,
  )
  for job in dead_jobs {
    let env = generate_worker_chunk_envelope(
      job.cx,
      job.cz,
      job.residency,
      job.seed_lo,
      job.seed_hi,
      job.gen_ver,
    )
    self.pool.mark_loaded(job.cx, job.cz, job.residency)
    self.sync_fallbacks_executed = self.sync_fallbacks_executed + 1
    out.push({
      cx: job.cx,
      cz: job.cz,
      residency: job.residency,
      envelope: env,
      from_worker: false,
    })
  }
  out
}

///|
pub fn V3WorkerClient::replace_world(
  self : V3WorkerClient,
) -> Array[@jworker.Settlement] {
  self.pool.replace_world()
}

///|
pub fn V3WorkerClient::respawn(
  self : V3WorkerClient,
) -> Result[Unit, @jworker.WorkerError] {
  self.pool.respawn()
}
