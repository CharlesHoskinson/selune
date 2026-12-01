///|
/// Portable (`wasm`, `wasm-gc`, `js`) deterministic serial backend for `hoskinson/silverfire_mt`.
/// Shares the exact SFMT framing, operation evaluator, and canonical digest code.

///|
pub struct MtPool {
  priv workers : Int
  priv chunk_size : Int
  priv deadline_ms : Int
  priv mut open : Bool
  priv mut cancelled : Bool
  priv mut epoch : UInt64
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
    deadline_ms: eff_deadline,
    open: true,
    cancelled: false,
    epoch: 0UL,
  })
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
  ignore(self.workers)
  ignore(self.deadline_ms)
  self.epoch = self.epoch + 1UL
  run_batch_serial_with_meta(op, items, self.chunk_size, self.epoch)
}
