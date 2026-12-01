///|
/// Deterministic, W-invariant slot-order merge, poison-initialized slot table,
/// `first_error_slot` calculation, SHA-256 `canonical_digest`, and binary receipt
/// encoding for cross-boundary `wasm-gc` / `js` host pools (`libs/silverfire_mt_web/`).

///|
let canonical_digest_domain : Bytes = b"SFMT-RECEIPT-V1\x00"

///|
fn update_hasher_u32_le(h : @codec.Sha256Hasher, v : UInt) -> Unit {
  h.update_byte((v & 0xFFU).to_byte())
  h.update_byte(((v >> 8) & 0xFFU).to_byte())
  h.update_byte(((v >> 16) & 0xFFU).to_byte())
  h.update_byte(((v >> 24) & 0xFFU).to_byte())
}

///|
/// Compute the W-invariant, chunk-invariant, target-invariant SHA-256 canonical digest
/// over slot-ordered `(slot, code, payload)` tuples, matching `libs/silverfire_mt/ops.mbt`
/// byte-for-byte:
/// `SHA-256("SFMT-RECEIPT-V1\0" || u32_le(op_tag) || u32_le(N) ||
///          N * (u32_le(slot) || u32_le(code) || u32_le(payload_len) || payload))`.
/// Intentionally excludes `workers_used`, `chunk_size`, and `epoch` so native `MtPool`
/// and web `MtWebPool` produce identical 32-byte digests across all `W ∈ {1..32}`.
pub fn compute_canonical_digest(
  op : MtOpKind,
  verdicts : Array[MtSlotVerdict],
) -> Bytes {
  let h = @codec.Sha256Hasher::new()
  h.update(canonical_digest_domain)
  update_hasher_u32_le(h, op.to_wire_u32())
  update_hasher_u32_le(h, verdicts.length().reinterpret_as_uint())
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    update_hasher_u32_le(h, v.slot.reinterpret_as_uint())
    update_hasher_u32_le(h, v.code.reinterpret_as_uint())
    update_hasher_u32_le(h, v.payload.length().reinterpret_as_uint())
    h.update(v.payload)
  }
  h.finalize_bytes()
}

///|
/// Find the lowest slot index with `code != 0`, or `-1` if every verdict has `code == 0`.
pub fn compute_first_error_slot(verdicts : Array[MtSlotVerdict]) -> Int {
  for i = 0; i < verdicts.length(); i = i + 1 {
    if verdicts[i].code != 0 {
      return verdicts[i].slot
    }
  }
  -1
}

///|
/// Poison-initialized sequential slot accumulator enforcing:
/// - Exact epoch match (stale replies rejected without corrupting state)
/// - Exact op_kind match
/// - Every slot written AT MOST ONCE (rejects duplicates & overlapping chunks)
/// - Every slot in `[0 .. total_items)` covered BEFORE finalizing (rejects missing slots)
/// - Single deterministic slot-ordered commit scan producing `first_error_slot` and `canonical_digest`
pub struct SlotAccumulator {
  priv expected_epoch : UInt64
  priv expected_op : MtOpKind
  priv total_items : Int
  priv workers_used : Int
  priv chunk_size : Int
  priv slots : FixedArray[MtSlotVerdict?]
  priv mut filled_count : Int
}

///|
pub fn SlotAccumulator::new(
  expected_epoch : UInt64,
  expected_op : MtOpKind,
  total_items : Int,
  workers_used : Int,
  chunk_size : Int,
) -> Result[SlotAccumulator, MtBatchError] {
  if total_items < 0 || total_items > MAX_BATCH_ITEMS {
    return Err(
      ProtocolError(
        "total_items outside [0, " + MAX_BATCH_ITEMS.to_string() + "]",
      ),
    )
  }
  if workers_used < MIN_WORKERS || workers_used > MAX_WORKERS {
    return Err(InvalidConfig("workers_used outside [1, 32]"))
  }
  if chunk_size < MIN_CHUNK_SIZE || chunk_size > MAX_CHUNK_SIZE {
    return Err(InvalidConfig("chunk_size outside [1, 256]"))
  }
  Ok({
    expected_epoch,
    expected_op,
    total_items,
    workers_used,
    chunk_size,
    slots: FixedArray::make(total_items, None),
    filled_count: 0,
  })
}

///|
pub fn SlotAccumulator::filled(self : SlotAccumulator) -> Int {
  self.filled_count
}

///|
pub fn SlotAccumulator::remaining(self : SlotAccumulator) -> Int {
  self.total_items - self.filled_count
}

///|
/// Admit one decoded `ChunkResponse`.
/// Returns `Ok(false)` when a stale-epoch response is safely discarded,
/// `Ok(true)` when the chunk is validated and buffered, or `Err(ProtocolError)` on
/// op mismatch, out-of-range slots, duplicate slots, or future epoch.
pub fn SlotAccumulator::admit_chunk_response(
  self : SlotAccumulator,
  resp : ChunkResponse,
) -> Result[Bool, MtBatchError] {
  if resp.epoch < self.expected_epoch {
    // Stale-epoch reply safely ignored per SAFE-MULTICORE-SPEC.md
    return Ok(false)
  }
  if resp.epoch > self.expected_epoch {
    return Err(ProtocolError("unexpected future epoch in CHUNK_RESP"))
  }
  if resp.op != self.expected_op {
    return Err(ProtocolError("op_kind mismatch in CHUNK_RESP"))
  }
  let n = resp.verdicts.length()
  // Overflow-free bounds check (guards start_slot = 0x7FFFFFFF without Int32 wraparound).
  if n <= 0 ||
    resp.start_slot < 0 ||
    n > self.total_items ||
    resp.start_slot > self.total_items - n {
    return Err(ProtocolError("CHUNK_RESP slot range out of batch bounds"))
  }
  // Pre-validate EVERY slot before mutating state so failed admission is atomic.
  for i = 0; i < n; i = i + 1 {
    let v = resp.verdicts[i]
    let expected_slot = resp.start_slot + i
    if v.slot != expected_slot {
      return Err(ProtocolError("CHUNK_RESP verdict slot order mismatch"))
    }
    if self.slots[expected_slot] is Some(_) {
      return Err(
        ProtocolError(
          "duplicate CHUNK_RESP verdict for slot " + expected_slot.to_string(),
        ),
      )
    }
  }
  for i = 0; i < n; i = i + 1 {
    let v = resp.verdicts[i]
    self.slots[v.slot] = Some(v)
    self.filled_count = self.filled_count + 1
  }
  Ok(true)
}

///|
/// Finalize the slot table in exact ascending slot order `[0 .. total_items)`.
/// Fails closed with `ProtocolError` if any slot remains unpopulated (poison table invariant).
pub fn SlotAccumulator::finalize(
  self : SlotAccumulator,
) -> Result[MtBatchReceipt, MtBatchError] {
  if self.filled_count != self.total_items {
    return Err(
      ProtocolError(
        "incomplete batch coverage: filled " +
        self.filled_count.to_string() +
        " of " +
        self.total_items.to_string() +
        " slots",
      ),
    )
  }
  let verdicts : Array[MtSlotVerdict] = Array(capacity=self.total_items)
  for i = 0; i < self.total_items; i = i + 1 {
    match self.slots[i] {
      Some(v) => verdicts.push(v)
      None =>
        return Err(
          ProtocolError("poisoned missing verdict at slot " + i.to_string()),
        )
    }
  }
  let first_error_slot = compute_first_error_slot(verdicts)
  let canonical_digest = compute_canonical_digest(self.expected_op, verdicts)
  Ok({
    workers_used: self.workers_used,
    chunk_size: self.chunk_size,
    epoch: self.expected_epoch,
    item_count: self.total_items,
    first_error_slot,
    canonical_digest,
    verdicts,
  })
}

///|
/// Merge an arbitrary out-of-order array of raw SFMT `CHUNK_RESP` wire frames into
/// a single deterministic `MtBatchReceipt`. Stale-epoch frames are ignored; missing,
/// duplicate, malformed, or wrong-op frames fail closed.
pub fn merge_chunk_response_frames(
  expected_epoch : UInt64,
  expected_op : MtOpKind,
  total_items : Int,
  workers_used : Int,
  chunk_size : Int,
  frames : Array[Bytes],
) -> Result[MtBatchReceipt, MtBatchError] {
  let acc = match
    SlotAccumulator::new(
      expected_epoch, expected_op, total_items, workers_used, chunk_size,
    ) {
    Err(e) => return Err(e)
    Ok(a) => a
  }
  for i = 0; i < frames.length(); i = i + 1 {
    let decoded = match decode_chunk_response_frame(frames[i]) {
      Err(e) => return Err(e)
      Ok(r) => r
    }
    match acc.admit_chunk_response(decoded) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  acc.finalize()
}

///|
/// Canonical binary encoding of `MtBatchReceipt` for zero-string `wasm-gc` / `js` host interop:
/// `magic "SFMR"(4) || workers_used(4) || chunk_size(4) || epoch(8) || item_count(4) ||
///  first_error_slot(i32 LE, 4) || canonical_digest(32) ||
///  item_count * (slot(4) || code(u8, 1) || payload_len(4) || payload)`
pub const SFMR_RECEIPT_MAGIC : UInt = 0x53464D52U

///|
pub fn encode_batch_receipt_bytes(
  receipt : MtBatchReceipt,
) -> Result[Bytes, MtBatchError] {
  if receipt.canonical_digest.length() != 32 {
    return Err(ProtocolError("receipt canonical_digest must be 32 bytes"))
  }
  if receipt.item_count != receipt.verdicts.length() {
    return Err(ProtocolError("receipt item_count mismatch"))
  }
  let buf : Array[Byte] = Array(
    capacity=60 + receipt.verdicts.length() * 41,
  )
  push_u32_le(buf, SFMR_RECEIPT_MAGIC)
  push_u32_le(buf, receipt.workers_used.reinterpret_as_uint())
  push_u32_le(buf, receipt.chunk_size.reinterpret_as_uint())
  push_u64_le(buf, receipt.epoch)
  push_u32_le(buf, receipt.item_count.reinterpret_as_uint())
  push_u32_le(buf, receipt.first_error_slot.reinterpret_as_uint())
  push_raw_bytes(buf, receipt.canonical_digest)
  for i = 0; i < receipt.verdicts.length(); i = i + 1 {
    let v = receipt.verdicts[i]
    if v.code < 0 || v.code > 255 {
      return Err(ProtocolError("receipt verdict code outside [0, 255]"))
    }
    push_u32_le(buf, v.slot.reinterpret_as_uint())
    buf.push((v.code & 0xFF).to_byte())
    push_u32_le(buf, v.payload.length().reinterpret_as_uint())
    push_raw_bytes(buf, v.payload)
  }
  Ok(Bytes::from_array(buf))
}

///|
/// Decode and validate a canonical binary `MtBatchReceipt`.
pub fn decode_batch_receipt_bytes(
  raw : Bytes,
) -> Result[MtBatchReceipt, MtBatchError] {
  if raw.length() < 60 {
    return Err(ProtocolError("truncated SFMR receipt header"))
  }
  if read_u32_le(raw, 0) != SFMR_RECEIPT_MAGIC {
    return Err(ProtocolError("invalid SFMR receipt magic"))
  }
  let workers_used = read_u32_le(raw, 4).reinterpret_as_int()
  let chunk_size = read_u32_le(raw, 8).reinterpret_as_int()
  let epoch = read_u64_le(raw, 12)
  let item_count_u = read_u32_le(raw, 20)
  let first_error_slot = read_u32_le(raw, 24).reinterpret_as_int()
  let canonical_digest = slice_bytes(raw, 28, 32)
  let limit = raw.length()
  if item_count_u > MAX_BATCH_ITEMS.reinterpret_as_uint() {
    return Err(ProtocolError("item_count exceeds MAX_BATCH_ITEMS in SFMR receipt"))
  }
  let item_count = item_count_u.reinterpret_as_int()
  if item_count < 0 || item_count > (limit - 60) / 9 {
    return Err(ProtocolError("item_count exceeds SFMR receipt byte bounds"))
  }
  let verdicts : Array[MtSlotVerdict] = Array(capacity=item_count)
  let mut pos = 60
  for i = 0; i < item_count; i = i + 1 {
    if limit - pos < 9 {
      return Err(ProtocolError("truncated verdict in SFMR receipt"))
    }
    let slot = read_u32_le(raw, pos).reinterpret_as_int()
    pos = pos + 4
    let code = raw[pos].to_int()
    pos = pos + 1
    let plen_u = read_u32_le(raw, pos)
    pos = pos + 4
    if plen_u > MAX_FRAME_BYTES.reinterpret_as_uint() {
      return Err(ProtocolError("verdict payload length exceeds MAX_FRAME_BYTES in SFMR receipt"))
    }
    let plen = plen_u.reinterpret_as_int()
    if slot != i || plen < 0 || plen > limit - pos {
      return Err(ProtocolError("corrupted verdict in SFMR receipt"))
    }
    verdicts.push({ slot, code, payload: slice_bytes(raw, pos, plen) })
    pos = pos + plen
  }
  if pos != limit {
    return Err(ProtocolError("trailing bytes in SFMR receipt"))
  }
  Ok({
    workers_used,
    chunk_size,
    epoch,
    item_count,
    first_error_slot,
    canonical_digest,
    verdicts,
  })
}

///|
/// Binary merge-bundle wire entrypoint for `wasm-gc` / `js` hosts:
/// Input layout:
///   `expected_epoch(u64 LE, 8) || expected_op(u32 LE, 4) || total_items(u32 LE, 4) ||
///    workers_used(u32 LE, 4) || chunk_size(u32 LE, 4) || frame_count(u32 LE, 4) ||
///    frame_count * (frame_len(u32 LE, 4) || raw_chunk_resp_frame)`
/// Returns canonical encoded `SFMR` receipt bytes on success, or an encoded `SFMT` `ERROR` frame on failure.
pub fn merge_response_bundle_binary(raw_bundle : Bytes) -> Bytes {
  let err_reply = fn(code : Int, msg : String) -> Bytes {
    match
      encode_error_frame({
        epoch: 0UL,
        worker_id: 0,
        start_slot: 0,
        item_count: 0,
        error_code: code,
        message: msg,
      }) {
      Ok(b) => b
      Err(_) => Bytes::from_array([])
    }
  }
  let limit = raw_bundle.length()
  if limit < 28 {
    return err_reply(1, "truncated merge bundle header")
  }
  let expected_epoch = read_u64_le(raw_bundle, 0)
  let expected_op = match MtOpKind::from_wire_u32(read_u32_le(raw_bundle, 8)) {
    Some(o) => o
    None => return err_reply(2, "unknown op_kind in merge bundle")
  }
  let total_items_u = read_u32_le(raw_bundle, 12)
  if total_items_u > MAX_BATCH_ITEMS.reinterpret_as_uint() {
    return err_reply(10, "total_items exceeds MAX_BATCH_ITEMS in merge bundle")
  }
  let total_items = total_items_u.reinterpret_as_int()
  let workers_used = read_u32_le(raw_bundle, 16).reinterpret_as_int()
  let chunk_size = read_u32_le(raw_bundle, 20).reinterpret_as_int()
  let frame_count_u = read_u32_le(raw_bundle, 24)
  if frame_count_u > MAX_BUNDLE_FRAMES.reinterpret_as_uint() {
    return err_reply(3, "frame_count exceeds MAX_BUNDLE_FRAMES in merge bundle")
  }
  let frame_count = frame_count_u.reinterpret_as_int()
  if frame_count < 0 || frame_count > (limit - 28) / 4 {
    return err_reply(3, "frame_count exceeds merge bundle byte bounds")
  }
  let max_single_frame_u = (SFMT_HEADER_BYTES + MAX_FRAME_BYTES).reinterpret_as_uint()
  let frames : Array[Bytes] = Array(capacity=frame_count)
  let mut pos = 28
  for _i = 0; _i < frame_count; _i = _i + 1 {
    if limit - pos < 4 {
      return err_reply(4, "truncated frame_len in merge bundle")
    }
    let flen_u = read_u32_le(raw_bundle, pos)
    pos = pos + 4
    if flen_u > max_single_frame_u {
      return err_reply(5, "frame_len exceeds MAX_FRAME_BYTES in merge bundle")
    }
    let flen = flen_u.reinterpret_as_int()
    if flen < 0 || flen > limit - pos {
      return err_reply(5, "truncated frame body in merge bundle")
    }
    frames.push(slice_bytes(raw_bundle, pos, flen))
    pos = pos + flen
  }
  if pos != limit {
    return err_reply(6, "trailing bytes in merge bundle")
  }
  match
    merge_chunk_response_frames(
      expected_epoch, expected_op, total_items, workers_used, chunk_size, frames,
    ) {
    Ok(receipt) =>
      match encode_batch_receipt_bytes(receipt) {
        Ok(b) => b
        Err(_) => err_reply(7, "failed to encode receipt")
      }
    Err(ProtocolError(m)) => err_reply(10, m)
    Err(InvalidConfig(m)) => err_reply(11, m)
    Err(_) => err_reply(12, "merge failed")
  }
}
