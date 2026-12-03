///|
/// Portable (`wasm`, `wasm-gc`, `js`) deterministic serial backend for `hoskinson/silverfire_mt`.
/// Shares the exact SFMT framing, operation evaluator, and canonical digest code,
/// using portable Montgomery batch inversion (`@crypto_curve.batch_verify_*`) for ECDSA chunks.

///|
fn eval_chunk_crypto_accel(
  op : MtOpKind,
  items : Array[Bytes],
  _flags : Int,
) -> Array[(Int, Bytes)] {
  eval_chunk_crypto_portable(op, items)
}

///|
pub struct MtPool {
  priv workers : Int
  priv chunk_size : Int
  priv auto_chunk : Bool
  priv deadline_ms : Int
  priv mut open : Bool
  priv mut cancelled : Bool
  priv mut epoch : UInt64
  priv mut verify_ok_policy : WorkerOkVerifyPolicy
}

///|
pub fn MtPool::open(cfg : MtBatchConfig) -> Result[MtPool, MtBatchError] {
  let (workers, eff_chunk, eff_deadline) = match
    validate_batch_config(cfg, false) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    workers,
    chunk_size: eff_chunk,
    auto_chunk: cfg.chunk_size == 0,
    deadline_ms: eff_deadline,
    open: true,
    cancelled: false,
    epoch: 0UL,
    verify_ok_policy: TrustWorker,
  })
}

///|
pub fn MtPool::open_serial(
  chunk_size? : Int = 0,
  deadline_ms? : Int = DEFAULT_DEADLINE_MS,
) -> Result[MtPool, MtBatchError] {
  MtPool::open(
    MtBatchConfig::default(
      workers=1,
      chunk_size~,
      deadline_ms~,
      worker_bin="",
    ),
  )
}

///|
pub fn MtPool::route(self : MtPool) -> MtExecutionRoute {
  ignore(self)
  Serial
}

///|
pub fn MtPool::set_verify_ok_policy(
  self : MtPool,
  policy : WorkerOkVerifyPolicy,
) -> Unit {
  self.verify_ok_policy = policy
}

///|
pub fn MtPool::verify_ok_policy(self : MtPool) -> WorkerOkVerifyPolicy {
  self.verify_ok_policy
}

///|
pub fn MtPool::open_pinned(
  cfg : MtBatchConfig,
  expected_build_digest : Bytes,
) -> Result[MtPool, MtBatchError] {
  if expected_build_digest.length() != 32 {
    return Err(InvalidConfig("expected_build_digest must be 32 bytes"))
  }
  MtPool::open(cfg)
}

///|
pub fn MtPool::is_open(self : MtPool) -> Bool {
  self.open
}

///|
pub fn MtPool::cancel(self : MtPool) -> Unit {
  self.cancelled = true
  self.open = false
}

///|
pub fn MtPool::worker_pids(self : MtPool) -> Array[Int] {
  ignore(self)
  []
}

///|
pub fn MtPool::close(self : MtPool) -> Unit {
  self.open = false
}

///|
pub fn MtPool::run_batch(
  self : MtPool,
  op : MtOpKind,
  items : Array[Bytes],
  deadline_ms? : Int,
  verify_ok_policy? : WorkerOkVerifyPolicy,
) -> Result[MtBatchReceipt, MtBatchError] {
  if self.cancelled {
    return Err(Cancelled)
  }
  if !self.open {
    return Err(InvalidConfig("MtPool is closed"))
  }
  match deadline_ms {
    Some(ms) =>
      if ms < 0 {
        return Err(InvalidConfig("deadline_ms must be >= 0"))
      }
    None => ()
  }
  let eff_policy = match verify_ok_policy {
    Some(p) => p
    None => self.verify_ok_policy
  }
  match eff_policy {
    SpotCheckEvery(stride) =>
      if stride <= 0 {
        return Err(InvalidConfig("SpotCheckEvery stride must be >= 1"))
      }
    _ => ()
  }
  ignore(self.workers)
  ignore(self.deadline_ms)
  self.epoch = self.epoch + 1UL
  let eff_chunk = if self.auto_chunk {
    op.default_chunk_size()
  } else {
    self.chunk_size
  }
  run_batch_serial_with_meta(op, items, eff_chunk, self.epoch)
}
