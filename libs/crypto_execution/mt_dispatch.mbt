///|
/// Safe Multicore Chunk Dispatch, Immutable Slot-Index Placement, W-Invariant
/// Canonical Merge, and Strict Error-Class Separation (`SAFE-MULTICORE-SPEC.md`).
///
/// Pure portable MoonBit (zero FFI, zero C files) supporting all 4 targets
/// (`native`, `wasm`, `wasm-gc`, `js`). Preserves 100% backward compatibility
/// with `public_precheck_parallel_lanes`, `verify_checked_txs_parallel_lanes`,
/// and RB-26 per-lane digests while adding:
/// - Pluggable `PrecheckChunkExecutor` boundary (`execute_chunk` AND full
///   epoch-aware `dispatch_chunks` / wire-batch runner matching `selune-mcw`)
/// - Canonical raw-bytes wire encoding (`encode_raw_tx_item` /
///   `worker_verify_raw_tx_item` / `decode_checked_tx_verdict`) matching
///   `SAFE-MULTICORE-SPEC.md`'s fixed-order `MtSlotVerdict` contract
/// - Strictly W-invariant & chunk-size-invariant `canonical_slot_digest`
/// - Strict separation of whole-batch `MulticoreInfraError` from application
///   `PrecheckError` (resolving deterministically to `min failing slot`)

///|
pub const MT_MAX_WORKERS : Int = 32

///|
pub const MT_DEFAULT_CHUNK_SIZE : Int = 16

///|
pub const MT_MAX_CHUNK_SIZE : Int = 256

///|
pub const MT_MAX_ITEM_BYTES : Int = 4 * 1024 * 1024

///|
/// Whole-batch infrastructure and protocol failures from multicore dispatch.
/// NEVER masquerades as an application `PrecheckError` and NEVER permits
/// partial state commits (`SAFE-MULTICORE-SPEC.md`).
#derive(Eq, Debug)
pub(all) enum MulticoreInfraError {
  InvalidConfig(String)
  WorkerLost(worker_id~ : Int, start_slot~ : Int, item_count~ : Int)
  DeadlineExceeded(elapsed_ms~ : Int)
  ProtocolError(String)
  Cancelled
  StaleEpoch(expected~ : UInt64, actual~ : UInt64)
  DuplicateSlotReply(Int)
  OutOfRangeSlot(slot~ : Int, batch_len~ : Int)
  MissingSlotVerdict(Int)
  ChunkRangeMismatch(
    expected_start~ : Int,
    expected_count~ : Int,
    actual_start~ : Int,
    actual_count~ : Int
  )
}

///|
/// Per-slot immutable precheck outcome placed at its canonical block slot index.
#derive(Eq, Debug)
pub(all) enum PrecheckSlotOutcome {
  Accepted(CheckedTx)
  Rejected(PrecheckError)
}

///|
/// Fixed-order wire slot verdict matching `SAFE-MULTICORE-SPEC.md`'s `MtSlotVerdict`:
/// - `slot`: canonical batch slot index `0..n-1`
/// - `code`: `0` = valid/accepted, `1..16` = deterministic `PrecheckError` code
/// - `payload`: canonical verification proof/envelope bytes (`code == 0`) or
///   canonical error detail bytes (`code != 0`)
#derive(Eq, Debug)
pub(all) struct WireSlotVerdict {
  slot : Int
  code : Int
  payload : Bytes
}

///|
/// Dynamic chunk lease issued to a worker for contiguous slots `[start_slot .. start_slot + items.length())`.
#derive(Eq, Debug)
pub(all) struct PrecheckChunkLease {
  epoch : UInt64
  worker_id : Int
  start_slot : Int
  items : Array[RawTx]
}

///|
/// Chunk completion reply carrying monotonic `epoch`, `worker_id`, slot range,
/// and per-slot outcomes for fail-closed validation and immutable placement.
#derive(Eq, Debug)
pub(all) struct PrecheckChunkReply {
  epoch : UInt64
  worker_id : Int
  start_slot : Int
  item_count : Int
  slot_outcomes : Array[(Int, PrecheckSlotOutcome)]
}

///|
/// Pluggable chunk-execution boundary for `public_precheck_multicore`.
///
/// Supports BOTH simple chunk executors (`execute_chunk`) AND full epoch-aware
/// out-of-order / wire-protocol batch dispatchers (`dispatch_chunks`) such as
/// `libs/silverfire_mt`'s `selune-mcw` pool.
pub(all) struct PrecheckChunkExecutor {
  execute_chunk : (Int, Array[RawTx]) -> Result[
    Array[CheckedTx],
    (Int, PrecheckError),
  ]
  dispatch_chunks : ((UInt64, Int, Array[PrecheckChunkLease]) -> Result[
    Array[PrecheckChunkReply],
    MulticoreInfraError,
  ])?
}

///|
/// Whole-batch result of `public_precheck_multicore`.
///
/// Infrastructure faults are returned strictly as `Err(MulticoreInfraError)`.
/// Application invalidity sets `first_error_slot >= 0`, `first_error = Some(...)`,
/// and keeps `parallel.checked` empty so partial invalid batches cannot commit.
#derive(Eq, Debug)
pub(all) struct MulticorePrecheckOutput {
  parallel : ParallelPrecheckOutput
  slot_outcomes : Array[PrecheckSlotOutcome]
  verdicts : Array[WireSlotVerdict]
  first_error_slot : Int
  first_error : (Int, PrecheckError)?
  canonical_batch_digest : Bytes
  canonical_slot_digest : @ct.Digest32
  workers_used : Int
  chunk_size : Int
  epoch : UInt64
  chunks_dispatched : Int
}

///|
pub fn MulticorePrecheckOutput::is_all_valid(
  self : MulticorePrecheckOutput,
) -> Bool {
  self.first_error_slot == -1
}

///|
pub fn MulticorePrecheckOutput::into_checked_result(
  self : MulticorePrecheckOutput,
) -> Result[Array[CheckedTx], (Int, PrecheckError)] {
  match self.first_error {
    None => Ok(self.parallel.checked)
    Some(pair) => Err(pair)
  }
}

///|
pub fn MulticorePrecheckOutput::into_parallel_result(
  self : MulticorePrecheckOutput,
) -> Result[ParallelPrecheckOutput, (Int, PrecheckError)] {
  match self.first_error {
    None => Ok(self.parallel)
    Some(pair) => Err(pair)
  }
}

// ============================================================================
// Binary Reader & Canonical Wire Serialization (`SAFE-MULTICORE-SPEC.md`)
// ============================================================================

///|
priv struct ByteCursor {
  data : Bytes
  mut pos : Int
}

///|
fn ByteCursor::new(data : Bytes) -> ByteCursor {
  { data, pos: 0 }
}

///|
fn ByteCursor::remaining(self : ByteCursor) -> Int {
  self.data.length() - self.pos
}

///|
fn ByteCursor::ensure_eof(
  self : ByteCursor,
  label : String,
) -> Result[Unit, MulticoreInfraError] {
  if self.pos != self.data.length() {
    Err(
      MulticoreInfraError::ProtocolError(
        label + ": trailing bytes (" + self.remaining().to_string() + ")",
      ),
    )
  } else {
    Ok(())
  }
}

///|
fn ByteCursor::read_u8(
  self : ByteCursor,
  label : String,
) -> Result[Byte, MulticoreInfraError] {
  if self.remaining() < 1 {
    return Err(
      MulticoreInfraError::ProtocolError(label + ": truncated u8"),
    )
  }
  let b = self.data[self.pos]
  self.pos = self.pos + 1
  Ok(b)
}

///|
fn ByteCursor::read_bool(
  self : ByteCursor,
  label : String,
) -> Result[Bool, MulticoreInfraError] {
  match self.read_u8(label) {
    Err(e) => Err(e)
    Ok(b) =>
      if b == b'\x00' {
        Ok(false)
      } else if b == b'\x01' {
        Ok(true)
      } else {
        Err(
          MulticoreInfraError::ProtocolError(
            label + ": invalid bool byte " + b.to_int().to_string(),
          ),
        )
      }
  }
}

///|
fn ByteCursor::read_u32_be(
  self : ByteCursor,
  label : String,
) -> Result[Int, MulticoreInfraError] {
  if self.remaining() < 4 {
    return Err(
      MulticoreInfraError::ProtocolError(label + ": truncated u32_be"),
    )
  }
  let b0 = self.data[self.pos].to_int().reinterpret_as_uint()
  let b1 = self.data[self.pos + 1].to_int().reinterpret_as_uint()
  let b2 = self.data[self.pos + 2].to_int().reinterpret_as_uint()
  let b3 = self.data[self.pos + 3].to_int().reinterpret_as_uint()
  self.pos = self.pos + 4
  let u = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
  Ok(u.reinterpret_as_int())
}

///|
fn ByteCursor::read_u32_le(
  self : ByteCursor,
  label : String,
) -> Result[Int, MulticoreInfraError] {
  if self.remaining() < 4 {
    return Err(
      MulticoreInfraError::ProtocolError(label + ": truncated u32_le"),
    )
  }
  let b0 = self.data[self.pos].to_int().reinterpret_as_uint()
  let b1 = self.data[self.pos + 1].to_int().reinterpret_as_uint()
  let b2 = self.data[self.pos + 2].to_int().reinterpret_as_uint()
  let b3 = self.data[self.pos + 3].to_int().reinterpret_as_uint()
  self.pos = self.pos + 4
  let u = b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
  Ok(u.reinterpret_as_int())
}

///|
fn ByteCursor::read_i64_be(
  self : ByteCursor,
  label : String,
) -> Result[Int64, MulticoreInfraError] {
  if self.remaining() < 8 {
    return Err(
      MulticoreInfraError::ProtocolError(label + ": truncated i64_be"),
    )
  }
  let mut acc = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = (acc << 8) | self.data[self.pos + i].to_int().to_uint64()
  }
  self.pos = self.pos + 8
  Ok(acc.reinterpret_as_int64())
}

///|
fn ByteCursor::read_exact_bytes(
  self : ByteCursor,
  n : Int,
  label : String,
) -> Result[Bytes, MulticoreInfraError] {
  if n < 0 || n > self.remaining() {
    return Err(
      MulticoreInfraError::ProtocolError(
        label + ": length out of bounds (" + n.to_string() + ")",
      ),
    )
  }
  let out = FixedArray::make(n, b'\x00')
  for i = 0; i < n; i = i + 1 {
    out[i] = self.data[self.pos + i]
  }
  self.pos = self.pos + n
  Ok(Bytes::from_array(out))
}

///|
fn ByteCursor::read_len_bytes(
  self : ByteCursor,
  label : String,
) -> Result[Bytes, MulticoreInfraError] {
  match self.read_u32_be(label) {
    Err(e) => Err(e)
    Ok(n) =>
      if n < 0 || n > MT_MAX_ITEM_BYTES || n > self.remaining() {
        Err(
          MulticoreInfraError::ProtocolError(
            label + ": invalid byte length " + n.to_string(),
          ),
        )
      } else {
        self.read_exact_bytes(n, label)
      }
  }
}

///|
fn ByteCursor::read_len_str(
  self : ByteCursor,
  label : String,
) -> Result[String, MulticoreInfraError] {
  match self.read_len_bytes(label) {
    Err(e) => Err(e)
    Ok(raw) =>
      try Ok(@utf8.decode(raw)) catch {
        _ =>
          Err(
            MulticoreInfraError::ProtocolError(label + ": invalid UTF-8 string"),
          )
      }
  }
}

///|
fn ByteCursor::read_str_array(
  self : ByteCursor,
  label : String,
) -> Result[Array[String], MulticoreInfraError] {
  let count = match self.read_u32_be(label) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if count < 0 || count > self.remaining() {
    return Err(
      MulticoreInfraError::ProtocolError(label + ": invalid string array count"),
    )
  }
  let out : Array[String] = []
  for _i = 0; _i < count; _i = _i + 1 {
    match self.read_len_str(label) {
      Err(e) => return Err(e)
      Ok(s) => out.push(s)
    }
  }
  Ok(out)
}

///|
fn ByteCursor::read_i64_array(
  self : ByteCursor,
  label : String,
) -> Result[Array[Int64], MulticoreInfraError] {
  let count = match self.read_u32_be(label) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if count < 0 || count > self.remaining() / 8 {
    return Err(
      MulticoreInfraError::ProtocolError(label + ": invalid i64 array count"),
    )
  }
  let out : Array[Int64] = []
  for _i = 0; _i < count; _i = _i + 1 {
    match self.read_i64_be(label) {
      Err(e) => return Err(e)
      Ok(v) => out.push(v)
    }
  }
  Ok(out)
}

///|
fn ByteCursor::read_opt_str(
  self : ByteCursor,
  label : String,
) -> Result[String?, MulticoreInfraError] {
  match self.read_bool(label) {
    Err(e) => Err(e)
    Ok(false) => Ok(None)
    Ok(true) =>
      match self.read_len_str(label) {
        Err(e) => Err(e)
        Ok(s) => Ok(Some(s))
      }
  }
}

///|
fn ByteCursor::read_opt_bytes(
  self : ByteCursor,
  label : String,
) -> Result[Bytes?, MulticoreInfraError] {
  match self.read_bool(label) {
    Err(e) => Err(e)
    Ok(false) => Ok(None)
    Ok(true) =>
      match self.read_len_bytes(label) {
        Err(e) => Err(e)
        Ok(b) => Ok(Some(b))
      }
  }
}

///|
fn push_u32_le(buf : Array[Byte], v : Int) -> Unit {
  let u = v.reinterpret_as_uint()
  buf.push((u & 0xFFU).reinterpret_as_int().to_byte())
  buf.push(((u >> 8) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push(((u >> 16) & 0xFFU).reinterpret_as_int().to_byte())
  buf.push(((u >> 24) & 0xFFU).reinterpret_as_int().to_byte())
}

///|
fn mt_lex_cmp(a : String, b : String) -> Int {
  let ca = a.to_array()
  let cb = b.to_array()
  let n = if ca.length() < cb.length() { ca.length() } else { cb.length() }
  for i = 0; i < n; i = i + 1 {
    if ca[i] < cb[i] {
      return -1
    }
    if ca[i] > cb[i] {
      return 1
    }
  }
  if ca.length() < cb.length() {
    -1
  } else if ca.length() > cb.length() {
    1
  } else {
    0
  }
}

///|
fn clone_raw_tx(raw : RawTx) -> RawTx {
  {
    ..raw,
    declared_reads: raw.declared_reads.copy(),
    declared_writes: raw.declared_writes.copy(),
    auth_dependency_keys: raw.auth_dependency_keys.copy(),
    payload: clone_tx_payload(raw.payload),
  }
}

///|
fn decode_tx_payload_from_cursor(
  cur : ByteCursor,
) -> Result[TxPayload, MulticoreInfraError] {
  let tag = match cur.read_u8("tx_payload.tag") {
    Err(e) => return Err(e)
    Ok(t) => t
  }
  if tag == b'\x01' {
    let inputs = match cur.read_str_array("utxo.inputs") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let out_count = match cur.read_u32_be("utxo.outputs.len") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if out_count < 0 || out_count > cur.remaining() {
      return Err(
        MulticoreInfraError::ProtocolError("utxo.outputs: invalid count"),
      )
    }
    let outputs : Array[UtxoOutput] = []
    for _i = 0; _i < out_count; _i = _i + 1 {
      let utxo_id = match cur.read_len_str("utxo.output.id") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let owner = match cur.read_len_str("utxo.output.owner") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let owner_pubkey_hex = match cur.read_len_str("utxo.output.pk") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let amount = match cur.read_i64_be("utxo.output.amount") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      outputs.push({ utxo_id, owner, owner_pubkey_hex, amount })
    }
    let fee = match cur.read_i64_be("utxo.fee") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let base_gas = match cur.read_i64_be("utxo.base_gas") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let step_gas_charges = match cur.read_i64_array("utxo.step_gas") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let extra_undeclared_write = match cur.read_opt_str("utxo.extra_write") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let require_absent_keys = match cur.read_str_array("utxo.req_absent") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let blind_write_key = match cur.read_opt_str("utxo.blind_key") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let blind_write_value = match cur.read_opt_bytes("utxo.blind_val") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let read_range_prefix = match cur.read_opt_str("utxo.range_prefix") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let read_rolling_root = match cur.read_bool("utxo.rolling_root") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let require_state_suite_check = match cur.read_bool("utxo.suite_check") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    Ok(
      TxPayload::Utxo({
        inputs,
        outputs,
        fee,
        base_gas,
        step_gas_charges,
        extra_undeclared_write,
        require_absent_keys,
        blind_write_key,
        blind_write_value,
        read_range_prefix,
        read_rolling_root,
        require_state_suite_check,
      }),
    )
  } else if tag == b'\x02' {
    let sub = match cur.read_u8("account.tag") {
      Err(e) => return Err(e)
      Ok(t) => t
    }
    if sub == b'\x01' {
      let from = match cur.read_len_str("account.transfer.from") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let to = match cur.read_len_str("account.transfer.to") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let to_pubkey_hex = match cur.read_len_str("account.transfer.to_pk") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let amount = match cur.read_i64_be("account.transfer.amount") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let expected_nonce = match cur.read_i64_be("account.transfer.nonce") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let fee = match cur.read_i64_be("account.transfer.fee") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let step_gas_charges = match cur.read_i64_array("account.transfer.gas") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      Ok(
        TxPayload::Account(
          AccountTx::Transfer(
            from~,
            to~,
            to_pubkey_hex~,
            amount~,
            expected_nonce~,
            fee~,
            step_gas_charges~,
          ),
        ),
      )
    } else if sub == b'\x02' {
      let account = match cur.read_len_str("account.rotate.account") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let expected_nonce = match cur.read_i64_be("account.rotate.nonce") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let new_key_id = match cur.read_len_str("account.rotate.new_key_id") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let new_pubkey_hex = match cur.read_len_str("account.rotate.new_pk") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let fee = match cur.read_i64_be("account.rotate.fee") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let gas = match cur.read_i64_be("account.rotate.gas") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      Ok(
        TxPayload::Account(
          AccountTx::RotateKey(
            account~,
            expected_nonce~,
            new_key_id~,
            new_pubkey_hex~,
            fee~,
            gas~,
          ),
        ),
      )
    } else if sub == b'\x03' {
      let suite_tag = match cur.read_u32_be("account.activate.suite") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let suite = match @ct.CryptoSuite::from_wire_tag(suite_tag) {
        None =>
          return Err(
            MulticoreInfraError::ProtocolError(
              "account.activate: unknown suite tag",
            ),
          )
        Some(s) => s
      }
      let min_height = match cur.read_i64_be("account.activate.min_height") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let gas = match cur.read_i64_be("account.activate.gas") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      Ok(
        TxPayload::Account(
          AccountTx::ActivateSuite(suite~, min_height~, gas~),
        ),
      )
    } else if sub == b'\x04' {
      let key = match cur.read_len_str("account.mutate.key") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let create_value = match cur.read_opt_bytes("account.mutate.create") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let delete_key = match cur.read_bool("account.mutate.delete") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let expect_absent = match cur.read_bool("account.mutate.absent") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let blind_write = match cur.read_bool("account.mutate.blind") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let undeclared_target = match cur.read_opt_str("account.mutate.undecl") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let gas = match cur.read_i64_be("account.mutate.gas") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      Ok(
        TxPayload::Account(
          AccountTx::MutateSlot(
            key~,
            create_value~,
            delete_key~,
            expect_absent~,
            blind_write~,
            undeclared_target~,
            gas~,
          ),
        ),
      )
    } else if sub == b'\x05' {
      let prefix = match cur.read_len_str("account.audit.prefix") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let use_rolling_root = match cur.read_bool("account.audit.rolling") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let gas = match cur.read_i64_be("account.audit.gas") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      Ok(
        TxPayload::Account(
          AccountTx::GlobalAudit(prefix~, use_rolling_root~, gas~),
        ),
      )
    } else {
      Err(
        MulticoreInfraError::ProtocolError(
          "account.tag: unknown variant " + sub.to_int().to_string(),
        ),
      )
    }
  } else if tag == b'\x03' {
    match cur.read_u32_be("quint.slot") {
      Err(e) => Err(e)
      Ok(n) => Ok(TxPayload::QuintSlot(n))
    }
  } else if tag == b'\x04' {
    match cur.read_len_bytes("custom.bytes") {
      Err(e) => Err(e)
      Ok(b) => Ok(TxPayload::Custom(b))
    }
  } else {
    Err(
      MulticoreInfraError::ProtocolError(
        "tx_payload.tag: unknown variant " + tag.to_int().to_string(),
      ),
    )
  }
}

///|
/// Canonically serializes `(RawTx, PrecheckContext)` into a self-contained binary
/// work item for out-of-process `selune-mcw` workers (`SAFE-MULTICORE-SPEC.md`).
pub fn encode_raw_tx_item(raw : RawTx, ctx : PrecheckContext) -> Bytes {
  let buf : Array[Byte] = []
  // 8-byte versioned magic: "SFMT_TX1"
  for b in @utf8.encode("SFMT_TX1") {
    buf.push(b)
  }
  // PrecheckContext (canonical deterministic key order)
  push_len_str(buf, ctx.chain_id)
  push_len_str(buf, ctx.profile_id)
  push_len_str(buf, ctx.verifier_id)
  push_len_bytes(buf, ctx.parent_root.to_bytes())
  push_i64(buf, ctx.block_height)
  push_u32(buf, ctx.active_suites.length())
  for entry in ctx.active_suites {
    push_u32(buf, entry.suite.wire_tag())
    push_i64(buf, entry.activation_height)
  }
  let reg_keys : Array[String] = []
  for k, _ in ctx.registered_keys {
    reg_keys.push(k)
  }
  reg_keys.sort_by(mt_lex_cmp)
  push_u32(buf, reg_keys.length())
  for k in reg_keys {
    push_len_str(buf, k)
    match ctx.registered_keys.get(k) {
      Some(pk) => push_len_bytes(buf, pk)
      None => push_len_bytes(buf, b"")
    }
  }
  push_u32(buf, ctx.max_tx_bytes)
  push_i64(buf, ctx.block_gas_cap)
  // Full RawTx envelope + payload
  push_len_str(buf, raw.tx_id)
  push_u32(buf, raw.slot)
  push_len_str(buf, raw.chain_id)
  push_len_str(buf, raw.profile_id)
  push_len_str(buf, raw.verifier_id)
  push_len_bytes(buf, raw.parent_root.to_bytes())
  push_u32(buf, raw.suite.wire_tag())
  push_len_str(buf, raw.sender)
  push_len_str(buf, raw.auth_key_id)
  push_len_str(buf, raw.sender_pubkey_hex)
  push_i64(buf, raw.nonce)
  push_len_str(buf, raw.signature_hex)
  push_i64(buf, raw.tx_gas_limit)
  push_str_array(buf, raw.declared_reads)
  push_str_array(buf, raw.declared_writes)
  push_bool(buf, raw.uses_range_or_global_read)
  push_bool(buf, raw.state_dependent_auth)
  push_str_array(buf, raw.auth_dependency_keys)
  push_i64(buf, raw.work_units)
  let payload_bytes = canonical_encode_tx_payload(raw.payload)
  push_len_bytes(buf, payload_bytes)
  Bytes::from_array(buf)
}

///|
/// Strictly decodes a raw-bytes work item emitted by `encode_raw_tx_item`.
/// Rejects wrong magic, truncation, invalid UTF-8, invalid suite tags, or trailing bytes.
pub fn decode_raw_tx_item(
  data : Bytes,
) -> Result[(RawTx, PrecheckContext), MulticoreInfraError] {
  if data.length() > MT_MAX_ITEM_BYTES {
    return Err(
      MulticoreInfraError::ProtocolError("raw_tx_item exceeds MT_MAX_ITEM_BYTES"),
    )
  }
  let cur = ByteCursor::new(data)
  let magic = match cur.read_exact_bytes(8, "raw_tx_item.magic") {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  if !ct_bytes_eq(magic, @utf8.encode("SFMT_TX1")) {
    return Err(
      MulticoreInfraError::ProtocolError("raw_tx_item: invalid magic header"),
    )
  }
  let ctx_chain = match cur.read_len_str("ctx.chain_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let ctx_profile = match cur.read_len_str("ctx.profile_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let ctx_verifier = match cur.read_len_str("ctx.verifier_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let ctx_parent_bytes = match cur.read_len_bytes("ctx.parent_root") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let ctx_parent_root = match @ct.Digest32::from_bytes(ctx_parent_bytes) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError("ctx.parent_root: expected 32 bytes"),
      )
    Some(d) => d
  }
  let ctx_height = match cur.read_i64_be("ctx.block_height") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let suite_count = match cur.read_u32_be("ctx.active_suites.len") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if suite_count < 0 || suite_count > cur.remaining() / 12 {
    return Err(
      MulticoreInfraError::ProtocolError("ctx.active_suites: invalid count"),
    )
  }
  let active_suites : Array[SuiteActivation] = []
  for _i = 0; _i < suite_count; _i = _i + 1 {
    let stag = match cur.read_u32_be("ctx.suite.tag") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let suite = match @ct.CryptoSuite::from_wire_tag(stag) {
      None =>
        return Err(
          MulticoreInfraError::ProtocolError("ctx.suite: unknown wire tag"),
        )
      Some(s) => s
    }
    let activation_height = match cur.read_i64_be("ctx.suite.height") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    active_suites.push({ suite, activation_height })
  }
  let key_count = match cur.read_u32_be("ctx.registered_keys.len") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  if key_count < 0 || key_count > cur.remaining() {
    return Err(
      MulticoreInfraError::ProtocolError("ctx.registered_keys: invalid count"),
    )
  }
  let registered_keys : Map[String, Bytes] = Map([])
  for _i = 0; _i < key_count; _i = _i + 1 {
    let k = match cur.read_len_str("ctx.reg_key.id") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    let pk = match cur.read_len_bytes("ctx.reg_key.pk") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    registered_keys[k] = pk
  }
  let max_tx_bytes = match cur.read_u32_be("ctx.max_tx_bytes") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let block_gas_cap = match cur.read_i64_be("ctx.block_gas_cap") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let ctx : PrecheckContext = {
    chain_id: ctx_chain,
    profile_id: ctx_profile,
    verifier_id: ctx_verifier,
    parent_root: ctx_parent_root,
    block_height: ctx_height,
    active_suites,
    registered_keys,
    max_tx_bytes,
    block_gas_cap,
  }
  let tx_id = match cur.read_len_str("raw.tx_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let slot = match cur.read_u32_be("raw.slot") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let chain_id = match cur.read_len_str("raw.chain_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let profile_id = match cur.read_len_str("raw.profile_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let verifier_id = match cur.read_len_str("raw.verifier_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let raw_parent_bytes = match cur.read_len_bytes("raw.parent_root") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let parent_root = match @ct.Digest32::from_bytes(raw_parent_bytes) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError("raw.parent_root: expected 32 bytes"),
      )
    Some(d) => d
  }
  let raw_suite_tag = match cur.read_u32_be("raw.suite") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let suite = match @ct.CryptoSuite::from_wire_tag(raw_suite_tag) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError("raw.suite: unknown wire tag"),
      )
    Some(s) => s
  }
  let sender = match cur.read_len_str("raw.sender") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let auth_key_id = match cur.read_len_str("raw.auth_key_id") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let sender_pubkey_hex = match cur.read_len_str("raw.sender_pubkey_hex") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let nonce = match cur.read_i64_be("raw.nonce") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let signature_hex = match cur.read_len_str("raw.signature_hex") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let tx_gas_limit = match cur.read_i64_be("raw.tx_gas_limit") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let declared_reads = match cur.read_str_array("raw.declared_reads") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let declared_writes = match cur.read_str_array("raw.declared_writes") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let uses_range_or_global_read = match cur.read_bool("raw.range_read") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let state_dependent_auth = match cur.read_bool("raw.state_dep_auth") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let auth_dependency_keys = match cur.read_str_array("raw.auth_deps") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let work_units = match cur.read_i64_be("raw.work_units") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let payload_raw = match cur.read_len_bytes("raw.payload") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  match cur.ensure_eof("raw_tx_item") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let pcur = ByteCursor::new(payload_raw)
  let payload = match decode_tx_payload_from_cursor(pcur) {
    Err(e) => return Err(e)
    Ok(p) => p
  }
  match pcur.ensure_eof("raw.payload") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  Ok(
    (
      {
        tx_id,
        slot,
        chain_id,
        profile_id,
        verifier_id,
        parent_root,
        suite,
        sender,
        auth_key_id,
        sender_pubkey_hex,
        nonce,
        signature_hex,
        tx_gas_limit,
        declared_reads,
        declared_writes,
        uses_range_or_global_read,
        state_dependent_auth,
        auth_dependency_keys,
        work_units,
        payload,
      },
      ctx,
    ),
  )
}

///|
/// Canonically encodes a `PrecheckError` into a fixed-order `WireSlotVerdict`
/// (`code` in `1..=16`, injective binary payload).
pub fn encode_precheck_error_verdict(
  slot : Int,
  err : PrecheckError,
) -> WireSlotVerdict {
  let buf : Array[Byte] = []
  let code = match err {
    PrecheckError::WrongChain(expected~, actual~) => {
      push_len_str(buf, expected)
      push_len_str(buf, actual)
      1
    }
    PrecheckError::WrongProfile(expected~, actual~) => {
      push_len_str(buf, expected)
      push_len_str(buf, actual)
      2
    }
    PrecheckError::WrongVerifier(expected~, actual~) => {
      push_len_str(buf, expected)
      push_len_str(buf, actual)
      3
    }
    PrecheckError::WrongParent => 4
    PrecheckError::SizeExceeded(actual~, limit~) => {
      push_u32(buf, actual)
      push_u32(buf, limit)
      5
    }
    PrecheckError::InvalidGasLimit(v) => {
      push_i64(buf, v)
      6
    }
    PrecheckError::InvalidGasComponent(s) => {
      push_len_str(buf, s)
      7
    }
    PrecheckError::InvalidAmountOrFee(s) => {
      push_len_str(buf, s)
      8
    }
    PrecheckError::InvalidWorkUnits(v) => {
      push_i64(buf, v)
      9
    }
    PrecheckError::SuiteNotRegistered(suite) => {
      push_u32(buf, suite.wire_tag())
      10
    }
    PrecheckError::SuiteNotActive(suite~, height~, activation_height~) => {
      push_u32(buf, suite.wire_tag())
      push_i64(buf, height)
      push_i64(buf, activation_height)
      11
    }
    PrecheckError::UnknownSignerKey(s) => {
      push_len_str(buf, s)
      12
    }
    PrecheckError::InvalidPublicKey(s) => {
      push_len_str(buf, s)
      13
    }
    PrecheckError::SignerKeyMismatch => 14
    PrecheckError::MalformedSignature(s) => {
      push_len_str(buf, s)
      15
    }
    PrecheckError::InvalidSlot(s) => {
      push_u32(buf, s)
      16
    }
  }
  { slot, code, payload: Bytes::from_array(buf) }
}

///|
/// Strictly decodes a non-zero `WireSlotVerdict` back into its exact `PrecheckError`.
/// Rejects code 0, unknown codes, truncation, invalid UTF-8, or trailing bytes.
pub fn decode_precheck_error_verdict(
  verdict : WireSlotVerdict,
) -> Result[PrecheckError, MulticoreInfraError] {
  if verdict.code <= 0 || verdict.code > 16 {
    return Err(
      MulticoreInfraError::ProtocolError(
        "invalid PrecheckError wire code: " + verdict.code.to_string(),
      ),
    )
  }
  let cur = ByteCursor::new(verdict.payload)
  let err : PrecheckError = match verdict.code {
    1 => {
      let expected = match cur.read_len_str("err.wrong_chain.expected") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let actual = match cur.read_len_str("err.wrong_chain.actual") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      PrecheckError::WrongChain(expected~, actual~)
    }
    2 => {
      let expected = match cur.read_len_str("err.wrong_profile.expected") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let actual = match cur.read_len_str("err.wrong_profile.actual") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      PrecheckError::WrongProfile(expected~, actual~)
    }
    3 => {
      let expected = match cur.read_len_str("err.wrong_verifier.expected") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let actual = match cur.read_len_str("err.wrong_verifier.actual") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      PrecheckError::WrongVerifier(expected~, actual~)
    }
    4 => PrecheckError::WrongParent
    5 => {
      let actual = match cur.read_u32_be("err.size.actual") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let limit = match cur.read_u32_be("err.size.limit") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      PrecheckError::SizeExceeded(actual~, limit~)
    }
    6 =>
      match cur.read_i64_be("err.gas_limit") {
        Err(e) => return Err(e)
        Ok(v) => PrecheckError::InvalidGasLimit(v)
      }
    7 =>
      match cur.read_len_str("err.gas_component") {
        Err(e) => return Err(e)
        Ok(s) => PrecheckError::InvalidGasComponent(s)
      }
    8 =>
      match cur.read_len_str("err.amount_or_fee") {
        Err(e) => return Err(e)
        Ok(s) => PrecheckError::InvalidAmountOrFee(s)
      }
    9 =>
      match cur.read_i64_be("err.work_units") {
        Err(e) => return Err(e)
        Ok(v) => PrecheckError::InvalidWorkUnits(v)
      }
    10 => {
      let stag = match cur.read_u32_be("err.suite_not_reg") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      match @ct.CryptoSuite::from_wire_tag(stag) {
        None =>
          return Err(
            MulticoreInfraError::ProtocolError("err.suite_not_reg: unknown suite"),
          )
        Some(s) => PrecheckError::SuiteNotRegistered(s)
      }
    }
    11 => {
      let stag = match cur.read_u32_be("err.suite_not_active.suite") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let suite = match @ct.CryptoSuite::from_wire_tag(stag) {
        None =>
          return Err(
            MulticoreInfraError::ProtocolError("err.suite_not_active: unknown suite"),
          )
        Some(s) => s
      }
      let height = match cur.read_i64_be("err.suite_not_active.height") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let activation_height = match
        cur.read_i64_be("err.suite_not_active.act_height") {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      PrecheckError::SuiteNotActive(suite~, height~, activation_height~)
    }
    12 =>
      match cur.read_len_str("err.unknown_signer") {
        Err(e) => return Err(e)
        Ok(s) => PrecheckError::UnknownSignerKey(s)
      }
    13 =>
      match cur.read_len_str("err.invalid_pk") {
        Err(e) => return Err(e)
        Ok(s) => PrecheckError::InvalidPublicKey(s)
      }
    14 => PrecheckError::SignerKeyMismatch
    15 =>
      match cur.read_len_str("err.malformed_sig") {
        Err(e) => return Err(e)
        Ok(s) => PrecheckError::MalformedSignature(s)
      }
    _ =>
      match cur.read_u32_be("err.invalid_slot") {
        Err(e) => return Err(e)
        Ok(s) => PrecheckError::InvalidSlot(s)
      }
  }
  match cur.ensure_eof("precheck_error_verdict") {
    Err(e) => Err(e)
    Ok(_) => Ok(err)
  }
}

///|
fn encode_checked_tx_verdict_payload(checked : CheckedTx) -> Bytes {
  let buf : Array[Byte] = []
  // 8-byte magic: "SFMT_OK1"
  for b in @utf8.encode("SFMT_OK1") {
    buf.push(b)
  }
  push_u32(buf, checked.slot())
  push_len_bytes(buf, checked.payload_digest().to_bytes())
  push_len_bytes(buf, checked.sender_pubkey())
  push_len_bytes(buf, checked.payload_bytes())
  Bytes::from_array(buf)
}

///|
fn outcome_to_wire_verdict(
  slot : Int,
  outcome : PrecheckSlotOutcome,
) -> WireSlotVerdict {
  match outcome {
    PrecheckSlotOutcome::Accepted(checked) =>
      { slot, code: 0, payload: encode_checked_tx_verdict_payload(checked) }
    PrecheckSlotOutcome::Rejected(err) =>
      encode_precheck_error_verdict(slot, err)
  }
}

///|
/// Pure verification-only worker entrypoint matching `selune-mcw`:
/// decodes `(RawTx, PrecheckContext)` from `item_bytes`, executes full
/// `public_precheck` (including strict RFC 8032 Ed25519 signature verification),
/// and emits a fixed-order `WireSlotVerdict` (`code == 0` on success, `1..16` on
/// deterministic application rejection). Framing errors fail closed as `ProtocolError`.
pub fn worker_verify_raw_tx_item(
  slot : Int,
  item_bytes : Bytes,
) -> Result[WireSlotVerdict, MulticoreInfraError] {
  let (raw, ctx) = match decode_raw_tx_item(item_bytes) {
    Err(e) => return Err(e)
    Ok(pair) => pair
  }
  match public_precheck(raw, ctx) {
    Ok(checked) =>
      Ok({ slot, code: 0, payload: encode_checked_tx_verdict_payload(checked) })
    Err(err) => Ok(encode_precheck_error_verdict(slot, err))
  }
}

///|
/// Package-private parent-side verdict decoder (strictly NOT `pub`, so external
/// callers cannot mint package-abstract `CheckedTx` values from arbitrary public
/// verdict bytes).
///
/// Trust boundary (explicit verification TCB):
/// - The process-isolated, binary-SHA-256-pinned `selune_mcw` worker (admitted
///   via `READY` executable digest, KAT-verified `table_digest`, and the live
///   `nm --defined-only` verify-only gate) is inside the verification TCB for
///   `verdict.code == 0` Ed25519 signature admission.
/// - On `verdict.code == 0`: validates magic, exact slot, payload digest, sender
///   public key, canonical signing bytes, signature length, and all immutable
///   `PrecheckContext` bindings (rejecting corrupted or mismatched worker wire
///   payloads with `ProtocolError`) before minting a `CheckedTx` identical to
///   `public_precheck(raw, ctx)` without redundant parent scalar multiplication.
/// - On `verdict.code != 0`: strictly decodes the canonical `PrecheckError`.
fn decode_checked_tx_verdict(
  raw : RawTx,
  ctx : PrecheckContext,
  verdict : WireSlotVerdict,
) -> Result[PrecheckSlotOutcome, MulticoreInfraError] {
  if verdict.code != 0 {
    return match decode_precheck_error_verdict(verdict) {
      Err(e) => Err(e)
      Ok(app_err) => Ok(PrecheckSlotOutcome::Rejected(app_err))
    }
  }
  let cur = ByteCursor::new(verdict.payload)
  let magic = match cur.read_exact_bytes(8, "verdict_ok.magic") {
    Err(e) => return Err(e)
    Ok(m) => m
  }
  if !ct_bytes_eq(magic, @utf8.encode("SFMT_OK1")) {
    return Err(
      MulticoreInfraError::ProtocolError("verdict_ok: invalid magic header"),
    )
  }
  let encoded_tx_slot = match cur.read_u32_be("verdict_ok.slot") {
    Err(e) => return Err(e)
    Ok(v) => v
  }
  let worker_digest_bytes = match cur.read_len_bytes("verdict_ok.digest") {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let worker_pk_bytes = match cur.read_len_bytes("verdict_ok.pk") {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  let worker_canonical_bytes = match cur.read_len_bytes("verdict_ok.canonical") {
    Err(e) => return Err(e)
    Ok(b) => b
  }
  match cur.ensure_eof("verdict_ok") {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // Deep-copy raw inputs and verify ALL immutable structural & digest bindings fail-closed
  let raw_snap = clone_raw_tx(raw)
  if raw_snap.slot < 0 ||
    encoded_tx_slot != raw_snap.slot ||
    raw_snap.chain_id != ctx.chain_id ||
    raw_snap.profile_id != ctx.profile_id ||
    raw_snap.verifier_id != ctx.verifier_id ||
    raw_snap.parent_root != ctx.parent_root ||
    raw_snap.tx_gas_limit <= 0L ||
    raw_snap.work_units <= 0L ||
    !(validate_payload_nonneg_bounds(raw_snap.payload) is None) {
    return Err(
      MulticoreInfraError::ProtocolError(
        "verdict_ok: worker accepted structurally invalid tx",
      ),
    )
  }
  match ctx.suite_activation_height(raw_snap.suite) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError(
          "verdict_ok: worker accepted unregistered suite",
        ),
      )
    Some(act_h) =>
      if ctx.block_height < act_h {
        return Err(
          MulticoreInfraError::ProtocolError(
            "verdict_ok: worker accepted inactive suite",
          ),
        )
      }
  }
  let reg_pk = match ctx.registered_keys.get(raw_snap.auth_key_id) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError(
          "verdict_ok: worker accepted unknown signer key",
        ),
      )
    Some(pk) => pk
  }
  let declared_pk = match hex_to_bytes_strict(raw_snap.sender_pubkey_hex) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError(
          "verdict_ok: worker accepted malformed pubkey hex",
        ),
      )
    Some(b) => b
  }
  if !ct_bytes_eq(reg_pk, declared_pk) || !ct_bytes_eq(reg_pk, worker_pk_bytes) {
    return Err(
      MulticoreInfraError::ProtocolError(
        "verdict_ok: worker pubkey binding mismatch",
      ),
    )
  }
  match hex_to_bytes_strict(raw_snap.signature_hex) {
    Some(sig_b) if sig_b.length() == 64 => ()
    _ =>
      return Err(
        MulticoreInfraError::ProtocolError(
          "verdict_ok: worker accepted non-64-byte signature",
        ),
      )
  }
  let canonical_bytes = canonical_encode_tx_signing_bytes(raw_snap, ctx)
  if canonical_bytes.length() > ctx.max_tx_bytes ||
    !ct_bytes_eq(canonical_bytes, worker_canonical_bytes) {
    return Err(
      MulticoreInfraError::ProtocolError(
        "verdict_ok: canonical signing bytes mismatch",
      ),
    )
  }
  let payload_digest = sha256_domain("selune.v030.tx_payload.v1", [
    canonical_bytes,
  ])
  if !ct_bytes_eq(payload_digest.to_bytes(), worker_digest_bytes) {
    return Err(
      MulticoreInfraError::ProtocolError("verdict_ok: payload_digest mismatch"),
    )
  }
  let checked : CheckedTx = {
    tx_id: raw_snap.tx_id,
    slot: raw_snap.slot,
    chain_id: raw_snap.chain_id,
    profile_id: raw_snap.profile_id,
    verifier_id: raw_snap.verifier_id,
    parent_root: raw_snap.parent_root,
    block_height: ctx.block_height,
    suite: raw_snap.suite,
    payload_bytes: canonical_bytes,
    payload_digest,
    sender: raw_snap.sender,
    auth_key_id: raw_snap.auth_key_id,
    sender_pubkey: reg_pk,
    sender_pubkey_hex: bytes_to_hex(reg_pk),
    nonce: raw_snap.nonce,
    tx_gas_limit: raw_snap.tx_gas_limit,
    declared_reads: raw_snap.declared_reads.copy(),
    declared_writes: raw_snap.declared_writes.copy(),
    uses_range_or_global_read: raw_snap.uses_range_or_global_read,
    state_dependent_auth: raw_snap.state_dependent_auth,
    auth_dependency_keys: raw_snap.auth_dependency_keys.copy(),
    work_units: raw_snap.work_units,
    payload: clone_tx_payload(raw_snap.payload),
  }
  Ok(PrecheckSlotOutcome::Accepted(checked))
}

///|
/// Encodes a chunk request payload per `SAFE-MULTICORE-SPEC.md` Section 2:
/// `item_count` length-prefixed public byte items (`u32_le len || bytes`).
pub fn encode_chunk_request_payload(items : Array[Bytes]) -> Bytes {
  let buf : Array[Byte] = []
  for item in items {
    push_u32_le(buf, item.length())
    for i = 0; i < item.length(); i = i + 1 {
      buf.push(item[i])
    }
  }
  Bytes::from_array(buf)
}

///|
/// Decodes a chunk request payload per `SAFE-MULTICORE-SPEC.md` Section 2,
/// validating exact `expected_count`, byte bounds, and zero trailing bytes.
pub fn decode_chunk_request_payload(
  payload : Bytes,
  expected_count : Int,
) -> Result[Array[Bytes], MulticoreInfraError] {
  if expected_count < 0 || payload.length() > MT_MAX_ITEM_BYTES {
    return Err(
      MulticoreInfraError::ProtocolError("chunk_req: invalid count or frame size"),
    )
  }
  let cur = ByteCursor::new(payload)
  let out : Array[Bytes] = []
  for _i = 0; _i < expected_count; _i = _i + 1 {
    let n = match cur.read_u32_le("chunk_req.item_len") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if n < 0 || n > cur.remaining() {
      return Err(
        MulticoreInfraError::ProtocolError("chunk_req: item length out of bounds"),
      )
    }
    match cur.read_exact_bytes(n, "chunk_req.item_bytes") {
      Err(e) => return Err(e)
      Ok(b) => out.push(b)
    }
  }
  match cur.ensure_eof("chunk_req") {
    Err(e) => Err(e)
    Ok(_) => Ok(out)
  }
}

///|
/// Encodes a chunk response payload per `SAFE-MULTICORE-SPEC.md` Section 2:
/// `item_count` fixed-order verdicts (`u8 status || u32_le detail_len || detail_bytes`).
pub fn encode_chunk_response_payload(verdicts : Array[WireSlotVerdict]) -> Bytes {
  let buf : Array[Byte] = []
  for v in verdicts {
    let status_byte = (v.code & 0xFF).to_byte()
    buf.push(status_byte)
    push_u32_le(buf, v.payload.length())
    for i = 0; i < v.payload.length(); i = i + 1 {
      buf.push(v.payload[i])
    }
  }
  Bytes::from_array(buf)
}

///|
/// Decodes a chunk response payload per `SAFE-MULTICORE-SPEC.md` Section 2
/// into fixed-order `WireSlotVerdict`s matching `[start_slot .. start_slot + expected_count)`.
pub fn decode_chunk_response_payload(
  payload : Bytes,
  start_slot : Int,
  expected_count : Int,
) -> Result[Array[WireSlotVerdict], MulticoreInfraError] {
  if start_slot < 0 || expected_count < 0 || payload.length() > MT_MAX_ITEM_BYTES {
    return Err(
      MulticoreInfraError::ProtocolError(
        "chunk_resp: invalid slot range or frame size",
      ),
    )
  }
  let cur = ByteCursor::new(payload)
  let out : Array[WireSlotVerdict] = []
  for j = 0; j < expected_count; j = j + 1 {
    let status = match cur.read_u8("chunk_resp.status") {
      Err(e) => return Err(e)
      Ok(b) => b.to_int()
    }
    let detail_len = match cur.read_u32_le("chunk_resp.detail_len") {
      Err(e) => return Err(e)
      Ok(v) => v
    }
    if detail_len < 0 || detail_len > cur.remaining() {
      return Err(
        MulticoreInfraError::ProtocolError(
          "chunk_resp: detail_len out of bounds",
        ),
      )
    }
    let detail = match cur.read_exact_bytes(detail_len, "chunk_resp.detail") {
      Err(e) => return Err(e)
      Ok(b) => b
    }
    out.push({ slot: start_slot + j, code: status, payload: detail })
  }
  match cur.ensure_eof("chunk_resp") {
    Err(e) => Err(e)
    Ok(_) => Ok(out)
  }
}

// ============================================================================
// W-Invariant & Chunk-Size-Invariant Canonical Slot Digest
// ============================================================================

///|
/// Computes a strictly W-invariant, chunk-size-invariant, completion-order-invariant
/// SHA-256 commitment over slot-ordered `(slot, code, payload)` wire verdicts.
pub fn compute_canonical_slot_digest_from_verdicts(
  verdicts : Array[WireSlotVerdict],
) -> @ct.Digest32 {
  let chunks : Array[Bytes] = [u32_be_bytes(verdicts.length())]
  for v in verdicts {
    chunks.push(u32_be_bytes(v.slot))
    chunks.push(u32_be_bytes(v.code))
    chunks.push(u32_be_bytes(v.payload.length()))
    chunks.push(v.payload)
  }
  sha256_domain("selune.v030.mt_canonical_slots.v1", chunks)
}

///|
/// Computes the strictly W-invariant canonical slot commitment from slot-ordered
/// `PrecheckSlotOutcome`s (`0..n-1`).
pub fn compute_canonical_slot_digest_from_outcomes(
  outcomes : Array[PrecheckSlotOutcome],
) -> @ct.Digest32 {
  let verdicts : Array[WireSlotVerdict] = []
  for i = 0; i < outcomes.length(); i = i + 1 {
    verdicts.push(outcome_to_wire_verdict(i, outcomes[i]))
  }
  compute_canonical_slot_digest_from_verdicts(verdicts)
}

///|
/// Computes the strictly W-invariant canonical slot commitment for a verified
/// `Array[CheckedTx]` in canonical slot order `0..n-1`. Identical across
/// `W ∈ {1, 2, 4, 8, 16}` and `chunk_size ∈ {1, 4, 8, 16, 32}`.
pub fn canonical_slot_digest(checked : Array[CheckedTx]) -> @ct.Digest32 {
  let verdicts : Array[WireSlotVerdict] = []
  for i = 0; i < checked.length(); i = i + 1 {
    verdicts.push({
      slot: i,
      code: 0,
      payload: encode_checked_tx_verdict_payload(checked[i]),
    })
  }
  compute_canonical_slot_digest_from_verdicts(verdicts)
}

// ============================================================================
// Pluggable Executor Constructors & Deterministic Schedule Shuffling
// ============================================================================

///|
fn splitmix64_next(state : Ref[UInt64]) -> UInt64 {
  state.val = state.val + 0x9E3779B97F4A7C15UL
  let mut z = state.val
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
fn execute_chunk_serial_fastfail(
  ctx : PrecheckContext,
  start_slot : Int,
  items : Array[RawTx],
) -> Result[Array[CheckedTx], (Int, PrecheckError)] {
  let out : Array[CheckedTx] = []
  for j = 0; j < items.length(); j = j + 1 {
    match public_precheck(items[j], ctx) {
      Ok(c) => out.push(c)
      Err(e) => return Err((start_slot + j, e))
    }
  }
  Ok(out)
}

///|
/// Serial local executor checking every slot directly via `public_precheck`.
pub fn PrecheckChunkExecutor::serial_local(
  ctx : PrecheckContext,
) -> PrecheckChunkExecutor {
  {
    execute_chunk: fn(start_slot, items) {
      execute_chunk_serial_fastfail(ctx, start_slot, items)
    },
    dispatch_chunks: Some(fn(epoch, _workers, leases) {
      let replies : Array[PrecheckChunkReply] = []
      for lease in leases {
        let slot_outcomes : Array[(Int, PrecheckSlotOutcome)] = []
        for j = 0; j < lease.items.length(); j = j + 1 {
          let s = lease.start_slot + j
          let out = match public_precheck(lease.items[j], ctx) {
            Ok(c) => PrecheckSlotOutcome::Accepted(c)
            Err(e) => PrecheckSlotOutcome::Rejected(e)
          }
          slot_outcomes.push((s, out))
        }
        replies.push({
          epoch,
          worker_id: lease.worker_id,
          start_slot: lease.start_slot,
          item_count: lease.items.length(),
          slot_outcomes,
        })
      }
      Ok(replies)
    }),
  }
}

///|
/// Wraps a simple chunk-execution callback `(start_slot, chunk_raws) -> Result[Array[CheckedTx], (Int, PrecheckError)]`.
pub fn PrecheckChunkExecutor::from_chunk_fn(
  execute_chunk : (Int, Array[RawTx]) -> Result[
    Array[CheckedTx],
    (Int, PrecheckError),
  ],
) -> PrecheckChunkExecutor {
  { execute_chunk, dispatch_chunks: None }
}

///|
/// Wraps a full epoch-aware chunk dispatcher (for worker pools, randomized
/// out-of-order schedules, or fault-injection harnesses).
pub fn PrecheckChunkExecutor::from_dispatch_fn(
  ctx : PrecheckContext,
  dispatch_fn : (UInt64, Int, Array[PrecheckChunkLease]) -> Result[
    Array[PrecheckChunkReply],
    MulticoreInfraError,
  ],
) -> PrecheckChunkExecutor {
  {
    execute_chunk: fn(start_slot, items) {
      execute_chunk_serial_fastfail(ctx, start_slot, items)
    },
    dispatch_chunks: Some(dispatch_fn),
  }
}

///|
/// Direct zero-rewrite bridge for `libs/silverfire_mt`'s `MtPool::run_batch`:
/// encodes every `RawTx` with `encode_raw_tx_item`, passes the encoded `Array[Bytes]`
/// to `wire_runner(epoch, workers, chunk_size, items)`, and validates + decodes
/// every returned `WireSlotVerdict` via package-private `decode_checked_tx_verdict`.
/// Callers MUST bind `wire_runner` ONLY to an authenticated, binary-pinned
/// `selune_mcw` verification pool (which is inside the Ed25519 verdict TCB).
pub fn PrecheckChunkExecutor::from_wire_batch_fn(
  ctx : PrecheckContext,
  wire_runner : (UInt64, Int, Int, Array[Bytes]) -> Result[
    Array[WireSlotVerdict],
    MulticoreInfraError,
  ],
) -> PrecheckChunkExecutor {
  {
    execute_chunk: fn(start_slot, items) {
      execute_chunk_serial_fastfail(ctx, start_slot, items)
    },
    dispatch_chunks: Some(fn(epoch, workers, leases) {
      let all_raws : Array[RawTx] = []
      let encoded : Array[Bytes] = []
      let mut inferred_chunk_size = 1
      for lease in leases {
        if lease.items.length() > inferred_chunk_size {
          inferred_chunk_size = lease.items.length()
        }
        for raw in lease.items {
          all_raws.push(raw)
          encoded.push(encode_raw_tx_item(raw, ctx))
        }
      }
      let verdicts = match
        wire_runner(epoch, workers, inferred_chunk_size, encoded) {
        Err(e) => return Err(e)
        Ok(v) => v
      }
      let n = all_raws.length()
      let by_slot : Array[PrecheckSlotOutcome?] = Array::make(n, None)
      for v in verdicts {
        if v.slot < 0 || v.slot >= n {
          return Err(
            MulticoreInfraError::OutOfRangeSlot(slot=v.slot, batch_len=n),
          )
        }
        if !(by_slot[v.slot] is None) {
          return Err(MulticoreInfraError::DuplicateSlotReply(v.slot))
        }
        let decoded = match
          decode_checked_tx_verdict(all_raws[v.slot], ctx, v) {
          Err(e) => return Err(e)
          Ok(o) => o
        }
        by_slot[v.slot] = Some(decoded)
      }
      let replies : Array[PrecheckChunkReply] = []
      for lease in leases {
        let slot_outcomes : Array[(Int, PrecheckSlotOutcome)] = []
        for j = 0; j < lease.items.length(); j = j + 1 {
          let s = lease.start_slot + j
          match by_slot[s] {
            None => return Err(MulticoreInfraError::MissingSlotVerdict(s))
            Some(out) => slot_outcomes.push((s, out))
          }
        }
        replies.push({
          epoch,
          worker_id: lease.worker_id,
          start_slot: lease.start_slot,
          item_count: lease.items.length(),
          slot_outcomes,
        })
      }
      Ok(replies)
    }),
  }
}

///|
/// Portable 4-target local wire-protocol round-trip executor:
/// `encode_raw_tx_item` -> `encode_chunk_request_payload` -> `decode_chunk_request_payload`
/// -> `worker_verify_raw_tx_item` (real RFC 8032 Ed25519) -> `encode_chunk_response_payload`
/// -> `decode_chunk_response_payload` -> `decode_checked_tx_verdict`.
pub fn PrecheckChunkExecutor::wire_roundtrip_local(
  ctx : PrecheckContext,
) -> PrecheckChunkExecutor {
  {
    execute_chunk: fn(start_slot, items) {
      execute_chunk_serial_fastfail(ctx, start_slot, items)
    },
    dispatch_chunks: Some(fn(epoch, _workers, leases) {
      let replies : Array[PrecheckChunkReply] = []
      for lease in leases {
        let req_items : Array[Bytes] = []
        for raw in lease.items {
          req_items.push(encode_raw_tx_item(raw, ctx))
        }
        let req_frame = encode_chunk_request_payload(req_items)
        let worker_items = match
          decode_chunk_request_payload(req_frame, lease.items.length()) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        let worker_verdicts : Array[WireSlotVerdict] = []
        for j = 0; j < worker_items.length(); j = j + 1 {
          match
            worker_verify_raw_tx_item(lease.start_slot + j, worker_items[j]) {
            Err(e) => return Err(e)
            Ok(v) => worker_verdicts.push(v)
          }
        }
        let resp_frame = encode_chunk_response_payload(worker_verdicts)
        let decoded_verdicts = match
          decode_chunk_response_payload(
            resp_frame,
            lease.start_slot,
            lease.items.length(),
          ) {
          Err(e) => return Err(e)
          Ok(v) => v
        }
        let slot_outcomes : Array[(Int, PrecheckSlotOutcome)] = []
        for j = 0; j < decoded_verdicts.length(); j = j + 1 {
          let v = decoded_verdicts[j]
          let out = match decode_checked_tx_verdict(lease.items[j], ctx, v) {
            Err(e) => return Err(e)
            Ok(o) => o
          }
          slot_outcomes.push((v.slot, out))
        }
        replies.push({
          epoch,
          worker_id: lease.worker_id,
          start_slot: lease.start_slot,
          item_count: lease.items.length(),
          slot_outcomes,
        })
      }
      Ok(replies)
    }),
  }
}

///|
/// Deterministic out-of-order chunk-completion executor using Fisher-Yates shuffle
/// seeded by `seed` over full real-Ed25519 wire-roundtrip chunk execution.
pub fn PrecheckChunkExecutor::shuffled_local(
  ctx : PrecheckContext,
  seed : UInt64,
) -> PrecheckChunkExecutor {
  let base = PrecheckChunkExecutor::wire_roundtrip_local(ctx)
  {
    execute_chunk: base.execute_chunk,
    dispatch_chunks: Some(fn(epoch, workers, leases) {
      let replies = match base.dispatch_chunks {
        None => return Err(MulticoreInfraError::ProtocolError("missing base dispatcher"))
        Some(f) =>
          match f(epoch, workers, leases) {
            Err(e) => return Err(e)
            Ok(r) => r
          }
      }
      let prng : Ref[UInt64] = { val: seed ^ (epoch * 0x517CC1B727220A95UL) }
      let n = replies.length()
      let mut i = n - 1
      while i > 0 {
        let j = (splitmix64_next(prng) % (i + 1).to_uint64()).to_int()
        let tmp = replies[i]
        replies[i] = replies[j]
        replies[j] = tmp
        i = i - 1
      }
      Ok(replies)
    }),
  }
}

// ============================================================================
// Dynamic Chunk Leasing + Immutable Slot Placement + Canonical Merge
// ============================================================================

///|
/// Partitions `raws[0..n)` into contiguous dynamic chunk leases of size at most
/// `chunk_size`, deep-copying every `RawTx` and tagging each lease with `epoch`.
pub fn build_precheck_chunk_leases(
  raws : Array[RawTx],
  workers : Int,
  chunk_size : Int,
  epoch : UInt64,
) -> Result[Array[PrecheckChunkLease], MulticoreInfraError] {
  if workers < 1 || workers > MT_MAX_WORKERS {
    return Err(
      MulticoreInfraError::InvalidConfig(
        "workers must be in 1..=" + MT_MAX_WORKERS.to_string(),
      ),
    )
  }
  if chunk_size < 1 || chunk_size > MT_MAX_CHUNK_SIZE {
    return Err(
      MulticoreInfraError::InvalidConfig(
        "chunk_size must be in 1..=" + MT_MAX_CHUNK_SIZE.to_string(),
      ),
    )
  }
  if epoch == 0UL {
    return Err(MulticoreInfraError::InvalidConfig("epoch must be >= 1"))
  }
  let n = raws.length()
  let leases : Array[PrecheckChunkLease] = []
  let mut start = 0
  let mut chunk_idx = 0
  while start < n {
    let end = if start + chunk_size < n { start + chunk_size } else { n }
    let items : Array[RawTx] = []
    for i = start; i < end; i = i + 1 {
      items.push(clone_raw_tx(raws[i]))
    }
    leases.push({
      epoch,
      worker_id: chunk_idx % workers,
      start_slot: start,
      items,
    })
    start = end
    chunk_idx = chunk_idx + 1
  }
  Ok(leases)
}

///|
fn verify_checked_tx_bindings(
  checked : CheckedTx,
  raw : RawTx,
  ctx : PrecheckContext,
) -> Result[Unit, MulticoreInfraError] {
  if checked.slot() != raw.slot ||
    checked.tx_id() != raw.tx_id ||
    checked.chain_id() != ctx.chain_id ||
    raw.chain_id != ctx.chain_id ||
    checked.profile_id() != ctx.profile_id ||
    raw.profile_id != ctx.profile_id ||
    checked.verifier_id() != ctx.verifier_id ||
    raw.verifier_id != ctx.verifier_id ||
    checked.parent_root() != ctx.parent_root ||
    raw.parent_root != ctx.parent_root ||
    checked.block_height() != ctx.block_height ||
    checked.suite() != raw.suite {
    return Err(
      MulticoreInfraError::ProtocolError("checked_tx context binding mismatch"),
    )
  }
  if checked.sender() != raw.sender ||
    checked.auth_key_id() != raw.auth_key_id {
    return Err(
      MulticoreInfraError::ProtocolError("checked_tx signer binding mismatch"),
    )
  }
  let reg_pk = match ctx.registered_keys.get(raw.auth_key_id) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError(
          "checked_tx signer key missing from context",
        ),
      )
    Some(pk) => pk
  }
  let declared_pk = match hex_to_bytes_strict(raw.sender_pubkey_hex) {
    None =>
      return Err(
        MulticoreInfraError::ProtocolError(
          "checked_tx raw sender_pubkey_hex malformed",
        ),
      )
    Some(pk) => pk
  }
  if !ct_bytes_eq(reg_pk, declared_pk) ||
    !ct_bytes_eq(checked.sender_pubkey(), reg_pk) ||
    checked.sender_pubkey_hex() != bytes_to_hex(reg_pk) {
    return Err(
      MulticoreInfraError::ProtocolError(
        "checked_tx sender_pubkey binding mismatch",
      ),
    )
  }
  if checked.nonce() != raw.nonce {
    return Err(
      MulticoreInfraError::ProtocolError("checked_tx nonce binding mismatch"),
    )
  }
  if checked.tx_gas_limit() != raw.tx_gas_limit ||
    checked.work_units() != raw.work_units ||
    checked.declared_reads() != raw.declared_reads ||
    checked.declared_writes() != raw.declared_writes ||
    checked.uses_range_or_global_read() != raw.uses_range_or_global_read ||
    checked.state_dependent_auth() != raw.state_dependent_auth ||
    checked.auth_dependency_keys() != raw.auth_dependency_keys {
    return Err(
      MulticoreInfraError::ProtocolError("checked_tx envelope binding mismatch"),
    )
  }
  if checked.payload() != raw.payload {
    return Err(
      MulticoreInfraError::ProtocolError("checked_tx payload binding mismatch"),
    )
  }
  let expected_payload_bytes = canonical_encode_tx_signing_bytes(raw, ctx)
  if checked.payload_bytes() != expected_payload_bytes {
    return Err(
      MulticoreInfraError::ProtocolError(
        "checked_tx payload_bytes binding mismatch",
      ),
    )
  }
  let expected_digest = sha256_domain("selune.v030.tx_payload.v1", [
    expected_payload_bytes,
  ])
  if checked.payload_digest() != expected_digest {
    return Err(
      MulticoreInfraError::ProtocolError("checked_tx payload_digest mismatch"),
    )
  }
  Ok(())
}

///|
fn build_rb26_lane_reports(
  ordered_checked : Array[CheckedTx],
  workers : Int,
) -> Array[PrecheckLaneReport] {
  let lane_reports : Array[PrecheckLaneReport] = []
  let mut lane = workers - 1
  while lane >= 0 {
    let (slots, lane_digest) = compute_expected_lane_digest(
      ordered_checked, workers, lane,
    )
    lane_reports.push({
      lane_id: lane,
      slots_checked: slots,
      ed25519_verifications: slots.length(),
      lane_digest,
    })
    lane = lane - 1
  }
  lane_reports
}

///|
/// Executes multicore ahead-of-cursor public precheck over `raws` using dynamic
/// chunk leasing, fail-closed epoch/range/duplicate/missing-slot validation,
/// immutable slot-index placement, and strict sequential `0..n-1` canonical merge.
///
/// Guarantees:
/// - **Strict error separation:** infrastructure/protocol faults ALWAYS return
///   `Err(MulticoreInfraError)` (never masquerading as `PrecheckError`).
/// - **Lowest failing slot determinism:** application invalidity ALWAYS resolves
///   `first_error_slot = min { i | slot i invalid }` regardless of completion order.
/// - **W-invariance & chunk-size invariance:** `canonical_slot_digest` and
///   `canonical_batch_digest` are byte-for-byte identical across all
///   `W ∈ 1..=32`, `chunk_size ∈ 1..=256`, and arbitrary chunk completion orders!
pub fn public_precheck_multicore(
  raws : Array[RawTx],
  ctx : PrecheckContext,
  workers : Int,
  chunk_size : Int,
  runner : PrecheckChunkExecutor,
  epoch? : UInt64 = 1UL,
) -> Result[MulticorePrecheckOutput, MulticoreInfraError] {
  let leases = match build_precheck_chunk_leases(raws, workers, chunk_size, epoch) {
    Err(e) => return Err(e)
    Ok(ls) => ls
  }
  let n = raws.length()
  let raw_snaps : Array[RawTx] = []
  for raw in raws {
    raw_snaps.push(clone_raw_tx(raw))
  }
  if n == 0 {
    let empty_digest = compute_canonical_slot_digest_from_verdicts([])
    let empty_lanes = build_rb26_lane_reports([], workers)
    return Ok({
      parallel: {
        checked: [],
        lanes: empty_lanes,
        total_ed25519_verifications: 0,
      },
      slot_outcomes: [],
      verdicts: [],
      first_error_slot: -1,
      first_error: None,
      canonical_batch_digest: empty_digest.to_bytes(),
      canonical_slot_digest: empty_digest,
      workers_used: workers,
      chunk_size,
      epoch,
      chunks_dispatched: 0,
    })
  }

  let replies : Array[PrecheckChunkReply] = match runner.dispatch_chunks {
    Some(dispatch_fn) =>
      match dispatch_fn(epoch, workers, leases) {
        Err(infra_err) => return Err(infra_err)
        Ok(rs) => rs
      }
    None => {
      // Fast-fail `execute_chunk` boundary: run all chunks so multi-error batches
      // still resolve to global `min failing slot` and W/chunk-invariant digests!
      let collected : Array[PrecheckChunkReply] = []
      for lease in leases {
        let slot_outcomes : Array[(Int, PrecheckSlotOutcome)] = []
        match (runner.execute_chunk)(lease.start_slot, lease.items) {
          Ok(checked_chunk) => {
            if checked_chunk.length() != lease.items.length() {
              return Err(
                MulticoreInfraError::ChunkRangeMismatch(
                  expected_start=lease.start_slot,
                  expected_count=lease.items.length(),
                  actual_start=lease.start_slot,
                  actual_count=checked_chunk.length(),
                ),
              )
            }
            for j = 0; j < checked_chunk.length(); j = j + 1 {
              slot_outcomes.push(
                (lease.start_slot + j, PrecheckSlotOutcome::Accepted(checked_chunk[j])),
              )
            }
          }
          Err((err_slot, app_err)) => {
            if err_slot < lease.start_slot ||
              err_slot >= lease.start_slot + lease.items.length() {
              return Err(
                MulticoreInfraError::OutOfRangeSlot(slot=err_slot, batch_len=n),
              )
            }
            for j = 0; j < lease.items.length(); j = j + 1 {
              let s = lease.start_slot + j
              if s == err_slot {
                slot_outcomes.push((s, PrecheckSlotOutcome::Rejected(app_err)))
              } else {
                let out = match public_precheck(lease.items[j], ctx) {
                  Ok(c) => PrecheckSlotOutcome::Accepted(c)
                  Err(e) => PrecheckSlotOutcome::Rejected(e)
                }
                slot_outcomes.push((s, out))
              }
            }
          }
        }
        collected.push({
          epoch,
          worker_id: lease.worker_id,
          start_slot: lease.start_slot,
          item_count: lease.items.length(),
          slot_outcomes,
        })
      }
      collected
    }
  }

  // Poison-initialized immutable slot table (`None` = unpopulated poison sentinel).
  let slot_table : Array[PrecheckSlotOutcome?] = Array::make(n, None)
  for reply in replies {
    if reply.epoch != epoch {
      return Err(
        MulticoreInfraError::StaleEpoch(expected=epoch, actual=reply.epoch),
      )
    }
    if reply.start_slot < 0 ||
      reply.item_count < 0 ||
      reply.start_slot + reply.item_count > n ||
      reply.slot_outcomes.length() != reply.item_count {
      return Err(
        MulticoreInfraError::ChunkRangeMismatch(
          expected_start=reply.start_slot,
          expected_count=reply.item_count,
          actual_start=reply.start_slot,
          actual_count=reply.slot_outcomes.length(),
        ),
      )
    }
    for pair in reply.slot_outcomes {
      let (slot, outcome) = pair
      if slot < 0 ||
        slot >= n ||
        slot < reply.start_slot ||
        slot >= reply.start_slot + reply.item_count {
        return Err(MulticoreInfraError::OutOfRangeSlot(slot~, batch_len=n))
      }
      if !(slot_table[slot] is None) {
        return Err(MulticoreInfraError::DuplicateSlotReply(slot))
      }
      match outcome {
        PrecheckSlotOutcome::Accepted(checked) =>
          match verify_checked_tx_bindings(checked, raw_snaps[slot], ctx) {
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        PrecheckSlotOutcome::Rejected(_) => ()
      }
      slot_table[slot] = Some(outcome)
    }
  }

  // Strict sequential canonical slot-order merge `0..n-1` (fails closed on any poison `None`).
  let slot_outcomes : Array[PrecheckSlotOutcome] = []
  let verdicts : Array[WireSlotVerdict] = []
  let ordered_checked : Array[CheckedTx] = []
  let mut first_error_slot = -1
  let mut first_error : (Int, PrecheckError)? = None
  let mut accepted_count = 0

  for i = 0; i < n; i = i + 1 {
    let outcome = match slot_table[i] {
      None => return Err(MulticoreInfraError::MissingSlotVerdict(i))
      Some(o) => o
    }
    slot_outcomes.push(outcome)
    verdicts.push(outcome_to_wire_verdict(i, outcome))
    match outcome {
      PrecheckSlotOutcome::Accepted(checked) => {
        accepted_count = accepted_count + 1
        if first_error_slot == -1 {
          ordered_checked.push(checked)
        }
      }
      PrecheckSlotOutcome::Rejected(err) =>
        if first_error_slot == -1 {
          first_error_slot = i
          first_error = Some((i, err))
        }
    }
  }

  let slot_digest = compute_canonical_slot_digest_from_verdicts(verdicts)
  let parallel : ParallelPrecheckOutput = if first_error_slot == -1 {
    {
      checked: ordered_checked,
      lanes: build_rb26_lane_reports(ordered_checked, workers),
      total_ed25519_verifications: n,
    }
  } else {
    { checked: [], lanes: [], total_ed25519_verifications: accepted_count }
  }

  Ok({
    parallel,
    slot_outcomes,
    verdicts,
    first_error_slot,
    first_error,
    canonical_batch_digest: slot_digest.to_bytes(),
    canonical_slot_digest: slot_digest,
    workers_used: workers,
    chunk_size,
    epoch,
    chunks_dispatched: leases.length(),
  })
}
