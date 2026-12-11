///|
/// Deterministic fake-clock mock `WorkerPort` for native/js/wasm-gc unit & fault tests.

///|
#derive(Eq, Debug)
pub(all) struct PostedWorkerRequest {
  worker_gen : UInt
  tag : WorkerRequestTag
  had_transfer : Bool
}

///|
pub struct MockWorkerPort {
  priv mut clock_ms : Int64
  priv mut next_gen : UInt
  priv mut fail_next_spawn : String?
  priv auto_handshake : Bool
  priv posted : Array[PostedWorkerRequest]
  priv inbox : Array[(UInt, WorkerReplyMsg)]
  priv terminated : Array[UInt]
}

///|
pub fn MockWorkerPort::new(
  auto_handshake? : Bool = true,
) -> MockWorkerPort {
  {
    clock_ms: 0L,
    next_gen: 1U,
    fail_next_spawn: None,
    auto_handshake,
    posted: [],
    inbox: [],
    terminated: [],
  }
}

///|
pub fn MockWorkerPort::advance_ms(self : MockWorkerPort, delta : Int64) -> Unit {
  if delta > 0L {
    self.clock_ms = self.clock_ms + delta
  }
}

///|
pub fn MockWorkerPort::set_fail_next_spawn(
  self : MockWorkerPort,
  reason : String?,
) -> Unit {
  self.fail_next_spawn = reason
}

///|
pub fn MockWorkerPort::posted_requests(
  self : MockWorkerPort,
) -> Array[PostedWorkerRequest] {
  self.posted
}

///|
pub fn MockWorkerPort::terminated_generations(
  self : MockWorkerPort,
) -> Array[UInt] {
  self.terminated
}

///|
pub fn MockWorkerPort::deliver_handshake(
  self : MockWorkerPort,
  worker_gen : UInt,
  hs : WorkerHandshake,
) -> Unit {
  self.inbox.push((worker_gen, HandshakeReply(hs)))
}

///|
pub fn MockWorkerPort::deliver_chunk_payload(
  self : MockWorkerPort,
  worker_gen : UInt,
  tag : WorkerRequestTag,
  transfer : TransferBytes,
) -> Unit {
  self.inbox.push((worker_gen, ChunkPayload(tag, transfer)))
}

///|
pub fn MockWorkerPort::deliver_valid_chunk(
  self : MockWorkerPort,
  worker_gen : UInt,
  tag : WorkerRequestTag,
  fill_byte? : Byte = b'\x01',
) -> Unit {
  let voxels = Bytes::from_array(FixedArray::make(WORKER_VOXEL_BYTES, fill_byte))
  match
    encode_worker_envelope(
      tag.cx,
      tag.cz,
      tag.residency.reinterpret_as_int64(),
      tag.seed_lo,
      tag.seed_hi,
      voxels,
    ) {
    Ok(env) =>
      self.inbox.push((worker_gen, ChunkPayload(tag, TransferBytes::new(env))))
    Err(_) => ()
  }
}

///|
pub fn MockWorkerPort::deliver_job_error(
  self : MockWorkerPort,
  worker_gen : UInt,
  tag : WorkerRequestTag,
  reason : String,
) -> Unit {
  self.inbox.push((worker_gen, JobError(tag, reason)))
}

///|
pub fn MockWorkerPort::deliver_crash(
  self : MockWorkerPort,
  worker_gen : UInt,
  reason : String,
) -> Unit {
  self.inbox.push((worker_gen, RuntimeCrash(reason)))
}

///|
pub impl WorkerPort for MockWorkerPort with spawn(self, cfg) {
  match self.fail_next_spawn {
    Some(reason) => {
      self.fail_next_spawn = None
      Err(WorkerUnavailable(reason))
    }
    None => {
      let gen_id = self.next_gen
      self.next_gen = self.next_gen + 1U
      if self.auto_handshake {
        self.inbox.push(
          (
            gen_id,
            HandshakeReply({
              abi_version: cfg.abi_version,
              module_id: "selunecraft_worker",
              bundle_digest: cfg.expected_digest,
              schema_version: cfg.schema_version,
            }),
          ),
        )
      }
      Ok(gen_id)
    }
  }
}

///|
pub impl WorkerPort for MockWorkerPort with post_request(
  self,
  worker_gen,
  tag,
  transfer,
) {
  let had_transfer = match transfer {
    Some(tb) =>
      match tb.take_transfer() {
        Ok(_) => true
        Err(err) => return Err(err)
      }
    None => false
  }
  self.posted.push({ worker_gen, tag, had_transfer })
  Ok(())
}

///|
pub impl WorkerPort for MockWorkerPort with drain_messages(self) {
  let out : Array[(UInt, WorkerReplyMsg)] = []
  for item in self.inbox {
    out.push(item)
  }
  self.inbox.clear()
  out
}

///|
pub impl WorkerPort for MockWorkerPort with terminate(self, worker_gen) {
  self.terminated.push(worker_gen)
}

///|
pub impl WorkerPort for MockWorkerPort with now_ms(self) {
  self.clock_ms
}
