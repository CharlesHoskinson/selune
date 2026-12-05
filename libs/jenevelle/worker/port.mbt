///|
/// Host-agnostic Web Worker port trait (`SWB3-048`..`SWB3-057`).
/// Zero public `Promise`s; byte-identical `.mbti` across `native`, `js`, and `wasm-gc`.

///|
pub(open) trait WorkerPort {
  /// Spawn a pinned same-origin module worker and return its unique monotonic generation ID.
  spawn(Self, WorkerModuleConfig) -> Result[UInt, WorkerError]
  /// Post a tagged generation request (and optional single-use transferable buffer) to `worker_gen`.
  post_request(Self, UInt, WorkerRequestTag, TransferBytes?) -> Result[Unit, WorkerError]
  /// Drain queued inbound messages `(worker_gen, msg)` from the host in arrival order.
  drain_messages(Self) -> Array[(UInt, WorkerReplyMsg)]
  /// Immediately terminate worker generation `worker_gen`.
  terminate(Self, UInt) -> Unit
  /// Monotonic host clock in milliseconds (never wall-clock `Date.now`).
  now_ms(Self) -> Int64
}
