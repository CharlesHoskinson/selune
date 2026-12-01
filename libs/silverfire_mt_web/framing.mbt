///|
/// Strict untrusted-input SFMT binary wire framing encoder/decoder (little-endian).
/// Implements the exact wire schema in `SAFE-MULTICORE-SPEC.md` with bounded payload
/// caps (`MAX_FRAME_BYTES = 4 MiB`), exact-length checks, and zero trailing bytes.

///|
fn push_u16_le(buf : Array[Byte], v : UInt16) -> Unit {
  let u = v.to_uint()
  buf.push((u & 0xFFU).to_byte())
  buf.push(((u >> 8) & 0xFFU).to_byte())
}

///|
fn push_u32_le(buf : Array[Byte], v : UInt) -> Unit {
  buf.push((v & 0xFFU).to_byte())
  buf.push(((v >> 8) & 0xFFU).to_byte())
  buf.push(((v >> 16) & 0xFFU).to_byte())
  buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
fn push_u64_le(buf : Array[Byte], v : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    buf.push(((v >> (i * 8)) & 0xFFUL).to_byte())
  }
}

///|
fn push_raw_bytes(buf : Array[Byte], src : Bytes) -> Unit {
  for i = 0; i < src.length(); i = i + 1 {
    buf.push(src[i])
  }
}

///|
fn read_u16_le(src : Bytes, off : Int) -> UInt16 {
  let lo = src[off].to_uint()
  let hi = src[off + 1].to_uint()
  (lo | (hi << 8)).to_uint16()
}

///|
fn read_u32_le(src : Bytes, off : Int) -> UInt {
  src[off].to_uint() |
  (src[off + 1].to_uint() << 8) |
  (src[off + 2].to_uint() << 16) |
  (src[off + 3].to_uint() << 24)
}

///|
fn read_u64_le(src : Bytes, off : Int) -> UInt64 {
  let mut acc = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = acc | (src[off + i].to_uint64() << (i * 8))
  }
  acc
}

///|
fn slice_bytes(src : Bytes, off : Int, len : Int) -> Bytes {
  let out = FixedArray::make(len, b'\x00')
  for i = 0; i < len; i = i + 1 {
    out[i] = src[off + i]
  }
  Bytes::from_array(out)
}

///|
fn push_header(buf : Array[Byte], hdr : SfmtHeader) -> Unit {
  push_u32_le(buf, hdr.magic)
  push_u16_le(buf, hdr.version)
  push_u16_le(buf, hdr.msg_type.to_wire_u16())
  push_u64_le(buf, hdr.epoch)
  push_u32_le(buf, hdr.op_kind_raw)
  push_u32_le(buf, hdr.start_slot)
  push_u32_le(buf, hdr.item_count)
  push_u32_le(buf, hdr.payload_len)
}

///|
/// Encode a validated 32-byte little-endian SFMT header matching `libs/silverfire_mt/wire.mbt`.
pub fn encode_header(hdr : SfmtHeader) -> Result[Bytes, MtBatchError] {
  if hdr.magic != SFMT_MAGIC {
    return Err(ProtocolError("invalid SFMT magic on encode"))
  }
  if hdr.version != SFMT_VERSION {
    return Err(ProtocolError("unsupported SFMT version on encode"))
  }
  if (hdr.msg_type == ChunkReq || hdr.msg_type == ChunkResp) &&
    MtOpKind::from_wire_u32(hdr.op_kind_raw) is None {
    return Err(ProtocolError("unknown SFMT op_kind on encode"))
  }
  if hdr.start_slot > 0x7FFF_FFFFU {
    return Err(ProtocolError("SFMT start_slot exceeds Int31 bound on encode"))
  }
  if hdr.item_count > 0x7FFF_FFFFU {
    return Err(ProtocolError("SFMT item_count exceeds Int31 bound on encode"))
  }
  let plen = hdr.payload_len.reinterpret_as_int()
  if plen < 0 || plen > MAX_FRAME_BYTES {
    return Err(
      ProtocolError("SFMT payload_len exceeds MAX_FRAME_BYTES on encode"),
    )
  }
  let buf : Array[Byte] = Array(capacity=SFMT_HEADER_BYTES)
  push_header(buf, hdr)
  Ok(Bytes::from_array(buf))
}

///|
/// Decode and validate the 32-byte little-endian SFMT header from untrusted bytes,
/// enforcing byte-for-byte parity with `libs/silverfire_mt/wire.mbt`.
pub fn decode_header(raw : Bytes) -> Result[SfmtHeader, MtBatchError] {
  if raw.length() < SFMT_HEADER_BYTES {
    return Err(
      ProtocolError(
        "truncated SFMT header: got " + raw.length().to_string() + " bytes",
      ),
    )
  }
  let magic = read_u32_le(raw, 0)
  if magic != SFMT_MAGIC {
    return Err(ProtocolError("invalid SFMT magic"))
  }
  let version = read_u16_le(raw, 4)
  if version != SFMT_VERSION {
    return Err(ProtocolError("unsupported SFMT protocol version"))
  }
  let msg_type = match MtMsgType::from_wire_u16(read_u16_le(raw, 6)) {
    Some(m) => m
    None => return Err(ProtocolError("unknown SFMT msg_type"))
  }
  let epoch = read_u64_le(raw, 8)
  let op_kind_raw = read_u32_le(raw, 16)
  if (msg_type == ChunkReq || msg_type == ChunkResp) &&
    MtOpKind::from_wire_u32(op_kind_raw) is None {
    return Err(ProtocolError("unknown SFMT op_kind"))
  }
  let start_slot = read_u32_le(raw, 20)
  if start_slot > 0x7FFF_FFFFU {
    return Err(ProtocolError("SFMT start_slot exceeds Int31 bound"))
  }
  let item_count = read_u32_le(raw, 24)
  if item_count > 0x7FFF_FFFFU {
    return Err(ProtocolError("SFMT item_count exceeds Int31 bound"))
  }
  let payload_len = read_u32_le(raw, 28)
  if payload_len > MAX_FRAME_BYTES.reinterpret_as_uint() {
    return Err(
      ProtocolError("SFMT payload_len exceeds 4 MiB MAX_FRAME_BYTES"),
    )
  }
  Ok({
    magic,
    version,
    msg_type,
    epoch,
    op_kind_raw,
    start_slot,
    item_count,
    payload_len,
  })
}

///|
fn check_exact_frame_len(
  raw : Bytes,
  hdr : SfmtHeader,
) -> Result[Int, MtBatchError] {
  let plen = hdr.payload_len.reinterpret_as_int()
  if plen < 0 || plen > MAX_FRAME_BYTES {
    return Err(ProtocolError("SFMT payload_len out of bounds"))
  }
  let expected = SFMT_HEADER_BYTES + plen
  if raw.length() != expected {
    return Err(
      ProtocolError(
        "SFMT frame length mismatch: expected " +
        expected.to_string() +
        ", got " +
        raw.length().to_string(),
      ),
    )
  }
  Ok(plen)
}

///|
/// Encode a READY handshake frame (`worker_id(4) || pid(4) || build_digest(32) || table_digest(32)`).
pub fn encode_ready_frame(
  handshake : ReadyHandshake,
) -> Result[Bytes, MtBatchError] {
  if handshake.build_digest.length() != 32 {
    return Err(ProtocolError("READY build_digest must be 32 bytes"))
  }
  if handshake.table_digest.length() != 32 {
    return Err(ProtocolError("READY table_digest must be 32 bytes"))
  }
  let hdr : SfmtHeader = {
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: Ready,
    epoch: handshake.epoch,
    op_kind_raw: 0U,
    start_slot: 0U,
    item_count: 0U,
    payload_len: SFMT_READY_PAYLOAD_BYTES.reinterpret_as_uint(),
  }
  let buf : Array[Byte] = Array(
    capacity=SFMT_HEADER_BYTES + SFMT_READY_PAYLOAD_BYTES,
  )
  push_header(buf, hdr)
  push_u32_le(buf, handshake.worker_id)
  push_u32_le(buf, handshake.pid)
  push_raw_bytes(buf, handshake.build_digest)
  push_raw_bytes(buf, handshake.table_digest)
  Ok(Bytes::from_array(buf))
}

///|
/// Decode and validate a READY handshake frame.
pub fn decode_ready_frame(
  raw : Bytes,
) -> Result[ReadyHandshake, MtBatchError] {
  let hdr = match decode_header(raw) {
    Err(e) => return Err(e)
    Ok(h) => h
  }
  if hdr.msg_type != Ready {
    return Err(ProtocolError("expected SFMT READY frame"))
  }
  let plen = match check_exact_frame_len(raw, hdr) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if plen != SFMT_READY_PAYLOAD_BYTES ||
    hdr.item_count != 0U ||
    hdr.start_slot != 0U {
    return Err(ProtocolError("malformed READY handshake framing"))
  }
  let worker_id = read_u32_le(raw, SFMT_HEADER_BYTES)
  let pid = read_u32_le(raw, SFMT_HEADER_BYTES + 4)
  let build_digest = slice_bytes(raw, SFMT_HEADER_BYTES + 8, 32)
  let table_digest = slice_bytes(raw, SFMT_HEADER_BYTES + 40, 32)
  Ok({ epoch: hdr.epoch, worker_id, pid, build_digest, table_digest })
}

///|
/// Verify a decoded READY handshake against expected `(build_digest, table_digest)`.
pub fn verify_ready_handshake(
  handshake : ReadyHandshake,
  expected_build_digest : Bytes,
  expected_table_digest : Bytes,
) -> Result[Unit, MtBatchError] {
  if expected_build_digest.length() != 32 || expected_table_digest.length() != 32 {
    return Err(HandshakeMismatch("expected digests must be 32 bytes"))
  }
  if handshake.build_digest != expected_build_digest {
    return Err(
      HandshakeMismatch(
        "worker " + handshake.worker_id.to_string() + " build_digest mismatch",
      ),
    )
  }
  if handshake.table_digest != expected_table_digest {
    return Err(
      HandshakeMismatch(
        "worker " + handshake.worker_id.to_string() + " table_digest mismatch",
      ),
    )
  }
  Ok(())
}

///|
/// Encode a CHUNK_REQ frame (`item_count` length-prefixed public byte items `u32 len || bytes`).
pub fn encode_chunk_request_frame(
  req : ChunkRequest,
) -> Result[Bytes, MtBatchError] {
  if req.start_slot < 0 {
    return Err(ProtocolError("CHUNK_REQ start_slot must be non-negative"))
  }
  let count = req.items.length()
  if count <= 0 || count > MAX_CHUNK_SIZE {
    return Err(
      ProtocolError("CHUNK_REQ item_count must be in [1, 256]"),
    )
  }
  let mut payload_len = 0
  for i = 0; i < count; i = i + 1 {
    let ilen = req.items[i].length()
    if ilen < 0 || ilen > MAX_FRAME_BYTES - 4 {
      return Err(ProtocolError("CHUNK_REQ item exceeds MAX_FRAME_BYTES"))
    }
    if payload_len > MAX_FRAME_BYTES - 4 - ilen {
      return Err(
        ProtocolError("CHUNK_REQ total payload exceeds MAX_FRAME_BYTES"),
      )
    }
    payload_len = payload_len + 4 + ilen
  }
  let hdr : SfmtHeader = {
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: ChunkReq,
    epoch: req.epoch,
    op_kind_raw: req.op.to_wire_u32(),
    start_slot: req.start_slot.reinterpret_as_uint(),
    item_count: count.reinterpret_as_uint(),
    payload_len: payload_len.reinterpret_as_uint(),
  }
  let buf : Array[Byte] = Array(capacity=SFMT_HEADER_BYTES + payload_len)
  push_header(buf, hdr)
  for i = 0; i < count; i = i + 1 {
    let item = req.items[i]
    push_u32_le(buf, item.length().reinterpret_as_uint())
    push_raw_bytes(buf, item)
  }
  Ok(Bytes::from_array(buf))
}

///|
/// Decode and validate a CHUNK_REQ frame from untrusted bytes.
pub fn decode_chunk_request_frame(
  raw : Bytes,
) -> Result[ChunkRequest, MtBatchError] {
  let hdr = match decode_header(raw) {
    Err(e) => return Err(e)
    Ok(h) => h
  }
  if hdr.msg_type != ChunkReq {
    return Err(ProtocolError("expected SFMT CHUNK_REQ frame"))
  }
  let _ = match check_exact_frame_len(raw, hdr) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  let op = match MtOpKind::from_wire_u32(hdr.op_kind_raw) {
    Some(o) => o
    None => return Err(ProtocolError("unknown SFMT op_kind in CHUNK_REQ"))
  }
  let start_slot = hdr.start_slot.reinterpret_as_int()
  let count = hdr.item_count.reinterpret_as_int()
  if start_slot < 0 {
    return Err(ProtocolError("negative start_slot in CHUNK_REQ"))
  }
  if count <= 0 || count > MAX_CHUNK_SIZE {
    return Err(ProtocolError("CHUNK_REQ item_count outside [1, 256]"))
  }
  if start_slot > 0x7FFF_FFFF - count {
    return Err(ProtocolError("CHUNK_REQ start_slot + item_count exceeds Int31 bound"))
  }
  let items : Array[Bytes] = Array(capacity=count)
  let mut pos = SFMT_HEADER_BYTES
  let limit = raw.length()
  for _i = 0; _i < count; _i = _i + 1 {
    if limit - pos < 4 {
      return Err(ProtocolError("truncated item length in CHUNK_REQ"))
    }
    let ilen_u = read_u32_le(raw, pos)
    pos = pos + 4
    if ilen_u > MAX_FRAME_BYTES.reinterpret_as_uint() {
      return Err(ProtocolError("item length exceeds MAX_FRAME_BYTES"))
    }
    let ilen = ilen_u.reinterpret_as_int()
    if ilen < 0 || ilen > limit - pos {
      return Err(ProtocolError("truncated item payload in CHUNK_REQ"))
    }
    items.push(slice_bytes(raw, pos, ilen))
    pos = pos + ilen
  }
  if pos != limit {
    return Err(ProtocolError("trailing bytes in CHUNK_REQ payload"))
  }
  Ok({ epoch: hdr.epoch, op, start_slot, items })
}

///|
/// Encode a CHUNK_RESP frame (`item_count` fixed-order verdicts `u8 status || u32 detail_len || detail_bytes`
/// matching exact `[start_slot .. start_slot + item_count)`).
pub fn encode_chunk_response_frame(
  resp : ChunkResponse,
) -> Result[Bytes, MtBatchError] {
  if resp.start_slot < 0 {
    return Err(ProtocolError("CHUNK_RESP start_slot must be non-negative"))
  }
  let count = resp.verdicts.length()
  if count <= 0 || count > MAX_CHUNK_SIZE {
    return Err(ProtocolError("CHUNK_RESP item_count must be in [1, 256]"))
  }
  if resp.start_slot > 0x7FFF_FFFF - count {
    return Err(ProtocolError("CHUNK_RESP start_slot + item_count exceeds Int31 bound"))
  }
  let mut payload_len = 0
  for i = 0; i < count; i = i + 1 {
    let v = resp.verdicts[i]
    if v.slot != resp.start_slot + i {
      return Err(
        ProtocolError("CHUNK_RESP verdicts must match exact sequential slots"),
      )
    }
    if v.code < 0 || v.code > 255 {
      return Err(
        ProtocolError("CHUNK_RESP verdict code must fit in u8 [0, 255]"),
      )
    }
    let dlen = v.payload.length()
    if dlen < 0 || dlen > MAX_FRAME_BYTES - 5 {
      return Err(ProtocolError("CHUNK_RESP verdict payload exceeds limit"))
    }
    if payload_len > MAX_FRAME_BYTES - 5 - dlen {
      return Err(
        ProtocolError("CHUNK_RESP total payload exceeds MAX_FRAME_BYTES"),
      )
    }
    payload_len = payload_len + 5 + dlen
  }
  let hdr : SfmtHeader = {
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: ChunkResp,
    epoch: resp.epoch,
    op_kind_raw: resp.op.to_wire_u32(),
    start_slot: resp.start_slot.reinterpret_as_uint(),
    item_count: count.reinterpret_as_uint(),
    payload_len: payload_len.reinterpret_as_uint(),
  }
  let buf : Array[Byte] = Array(capacity=SFMT_HEADER_BYTES + payload_len)
  push_header(buf, hdr)
  for i = 0; i < count; i = i + 1 {
    let v = resp.verdicts[i]
    buf.push((v.code & 0xFF).to_byte())
    push_u32_le(buf, v.payload.length().reinterpret_as_uint())
    push_raw_bytes(buf, v.payload)
  }
  Ok(Bytes::from_array(buf))
}

///|
/// Decode and validate a CHUNK_RESP frame from untrusted bytes.
pub fn decode_chunk_response_frame(
  raw : Bytes,
) -> Result[ChunkResponse, MtBatchError] {
  let hdr = match decode_header(raw) {
    Err(e) => return Err(e)
    Ok(h) => h
  }
  if hdr.msg_type != ChunkResp {
    return Err(ProtocolError("expected SFMT CHUNK_RESP frame"))
  }
  let _ = match check_exact_frame_len(raw, hdr) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  let op = match MtOpKind::from_wire_u32(hdr.op_kind_raw) {
    Some(o) => o
    None => return Err(ProtocolError("unknown SFMT op_kind in CHUNK_RESP"))
  }
  let start_slot = hdr.start_slot.reinterpret_as_int()
  let count = hdr.item_count.reinterpret_as_int()
  if start_slot < 0 {
    return Err(ProtocolError("negative start_slot in CHUNK_RESP"))
  }
  if count <= 0 || count > MAX_CHUNK_SIZE {
    return Err(ProtocolError("CHUNK_RESP item_count outside [1, 256]"))
  }
  if start_slot > 0x7FFF_FFFF - count {
    return Err(ProtocolError("CHUNK_RESP start_slot + item_count exceeds Int31 bound"))
  }
  let verdicts : Array[MtSlotVerdict] = Array(capacity=count)
  let mut pos = SFMT_HEADER_BYTES
  let limit = raw.length()
  for i = 0; i < count; i = i + 1 {
    if limit - pos < 5 {
      return Err(ProtocolError("truncated verdict header in CHUNK_RESP"))
    }
    let code = raw[pos].to_int()
    pos = pos + 1
    let dlen_u = read_u32_le(raw, pos)
    pos = pos + 4
    if dlen_u > MAX_FRAME_BYTES.reinterpret_as_uint() {
      return Err(ProtocolError("verdict detail_len exceeds MAX_FRAME_BYTES"))
    }
    let dlen = dlen_u.reinterpret_as_int()
    if dlen < 0 || dlen > limit - pos {
      return Err(ProtocolError("truncated verdict payload in CHUNK_RESP"))
    }
    verdicts.push({
      slot: start_slot + i,
      code,
      payload: slice_bytes(raw, pos, dlen),
    })
    pos = pos + dlen
  }
  if pos != limit {
    return Err(ProtocolError("trailing bytes in CHUNK_RESP payload"))
  }
  Ok({ epoch: hdr.epoch, op, start_slot, verdicts })
}

///|
/// Encode a SHUTDOWN frame (zero payload).
pub fn encode_shutdown_frame(epoch : UInt64) -> Bytes {
  let buf : Array[Byte] = Array(capacity=SFMT_HEADER_BYTES)
  push_header(buf, {
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: Shutdown,
    epoch,
    op_kind_raw: 0U,
    start_slot: 0U,
    item_count: 0U,
    payload_len: 0U,
  })
  Bytes::from_array(buf)
}

///|
/// Decode and validate a SHUTDOWN frame, returning its epoch.
pub fn decode_shutdown_frame(raw : Bytes) -> Result[UInt64, MtBatchError] {
  let hdr = match decode_header(raw) {
    Err(e) => return Err(e)
    Ok(h) => h
  }
  if hdr.msg_type != Shutdown {
    return Err(ProtocolError("expected SFMT SHUTDOWN frame"))
  }
  let plen = match check_exact_frame_len(raw, hdr) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if plen != 0 || hdr.item_count != 0U || hdr.start_slot != 0U {
    return Err(ProtocolError("malformed SHUTDOWN frame"))
  }
  Ok(hdr.epoch)
}

///|
/// Encode a worker ERROR frame carrying `(worker_id, error_code, utf8_message)`.
pub fn encode_error_frame(
  err_frame : WorkerErrorFrame,
) -> Result[Bytes, MtBatchError] {
  if err_frame.worker_id < 0 ||
    err_frame.start_slot < 0 ||
    err_frame.item_count < 0 ||
    err_frame.error_code < 0 {
    return Err(ProtocolError("negative field in ERROR frame"))
  }
  let msg_bytes = @codec.utf8_encode_strict(err_frame.message) catch {
    _ => return Err(ProtocolError("invalid UTF-8 in ERROR frame message"))
  }
  let payload_len = 12 + msg_bytes.length()
  if payload_len > MAX_FRAME_BYTES {
    return Err(ProtocolError("ERROR frame exceeds MAX_FRAME_BYTES"))
  }
  let buf : Array[Byte] = Array(capacity=SFMT_HEADER_BYTES + payload_len)
  push_header(buf, {
    magic: SFMT_MAGIC,
    version: SFMT_VERSION,
    msg_type: Error,
    epoch: err_frame.epoch,
    op_kind_raw: 0U,
    start_slot: err_frame.start_slot.reinterpret_as_uint(),
    item_count: err_frame.item_count.reinterpret_as_uint(),
    payload_len: payload_len.reinterpret_as_uint(),
  })
  push_u32_le(buf, err_frame.worker_id.reinterpret_as_uint())
  push_u32_le(buf, err_frame.error_code.reinterpret_as_uint())
  push_u32_le(buf, msg_bytes.length().reinterpret_as_uint())
  push_raw_bytes(buf, msg_bytes)
  Ok(Bytes::from_array(buf))
}

///|
/// Decode and validate a worker ERROR frame.
pub fn decode_error_frame(
  raw : Bytes,
) -> Result[WorkerErrorFrame, MtBatchError] {
  let hdr = match decode_header(raw) {
    Err(e) => return Err(e)
    Ok(h) => h
  }
  if hdr.msg_type != Error {
    return Err(ProtocolError("expected SFMT ERROR frame"))
  }
  let plen = match check_exact_frame_len(raw, hdr) {
    Err(e) => return Err(e)
    Ok(n) => n
  }
  if plen < 12 {
    return Err(ProtocolError("truncated ERROR frame payload"))
  }
  let worker_id = read_u32_le(raw, SFMT_HEADER_BYTES).reinterpret_as_int()
  let error_code = read_u32_le(raw, SFMT_HEADER_BYTES + 4).reinterpret_as_int()
  let msg_len_u = read_u32_le(raw, SFMT_HEADER_BYTES + 8)
  if msg_len_u > MAX_FRAME_BYTES.reinterpret_as_uint() {
    return Err(ProtocolError("ERROR frame message length exceeds limit"))
  }
  let msg_len = msg_len_u.reinterpret_as_int()
  if msg_len < 0 || msg_len != plen - 12 {
    return Err(ProtocolError("ERROR frame message length mismatch"))
  }
  let msg_bytes = slice_bytes(raw, SFMT_HEADER_BYTES + 12, msg_len)
  let message = @codec.utf8_decode_strict(msg_bytes) catch {
    _ => return Err(ProtocolError("invalid UTF-8 in ERROR frame"))
  }
  Ok({
    epoch: hdr.epoch,
    worker_id,
    start_slot: hdr.start_slot.reinterpret_as_int(),
    item_count: hdr.item_count.reinterpret_as_int(),
    error_code,
    message,
  })
}

///|
fn is_valid_verdict_code_web(code : Int) -> Bool {
  code == VERDICT_OK ||
  code == VERDICT_INVALID_SIG ||
  code == VERDICT_MALFORMED_CRYPTO ||
  code == VERDICT_NOT_LINKED_YET ||
  code == VERDICT_INVALID_ITEM
}

///|
/// Exhaustively encode a typed `HostToWorkerMsg` onto SFMT wire bytes (`E2`).
pub fn encode_host_to_worker_msg(
  msg : HostToWorkerMsg,
) -> Result[Bytes, MtBatchError] {
  match msg {
    ChunkReq(req) => encode_chunk_request_frame(req)
    Shutdown(epoch) => Ok(encode_shutdown_frame(epoch))
  }
}

///|
/// Exhaustively decode raw SFMT bytes on the Host -> Worker channel (`E2`).
/// Rejects wrong-direction worker opcodes (`Ready`, `ChunkResp`, `Error`) and
/// unknown opcodes fail-closed.
pub fn decode_host_to_worker_frame(
  raw : Bytes,
) -> Result[HostToWorkerMsg, MtBatchError] {
  let hdr = match decode_header(raw) {
    Err(e) => return Err(e)
    Ok(h) => h
  }
  let tag = match HostToWorkerTag::from_wire_u16(hdr.msg_type.to_wire_u16()) {
    Some(t) => t
    None =>
      return Err(
        ProtocolError("wrong-direction opcode on HostToWorker channel"),
      )
  }
  match tag {
    ChunkReq =>
      match decode_chunk_request_frame(raw) {
        Ok(req) => Ok(HostToWorkerMsg::ChunkReq(req))
        Err(e) => Err(e)
      }
    Shutdown =>
      match decode_shutdown_frame(raw) {
        Ok(epoch) => Ok(HostToWorkerMsg::Shutdown(epoch))
        Err(e) => Err(e)
      }
  }
}

///|
/// Exhaustively encode a typed `WorkerToHostMsg` onto SFMT wire bytes (`E2`).
pub fn encode_worker_to_host_msg(
  msg : WorkerToHostMsg,
) -> Result[Bytes, MtBatchError] {
  match msg {
    Ready(hs) => encode_ready_frame(hs)
    ChunkResp(resp) => encode_chunk_response_frame(resp)
    Error(ef) => encode_error_frame(ef)
  }
}

///|
/// Exhaustively decode raw SFMT bytes on the Worker -> Host channel (`E2`).
/// Rejects wrong-direction host opcodes (`ChunkReq`, `Shutdown`), unknown opcodes,
/// and unknown verdict status codes outside `{0, 1, 2, 250, 251}` fail-closed.
pub fn decode_worker_to_host_frame(
  raw : Bytes,
) -> Result[WorkerToHostMsg, MtBatchError] {
  let hdr = match decode_header(raw) {
    Err(e) => return Err(e)
    Ok(h) => h
  }
  let tag = match WorkerToHostTag::from_wire_u16(hdr.msg_type.to_wire_u16()) {
    Some(t) => t
    None =>
      return Err(
        ProtocolError("wrong-direction opcode on WorkerToHost channel"),
      )
  }
  match tag {
    Ready =>
      match decode_ready_frame(raw) {
        Ok(hs) => Ok(WorkerToHostMsg::Ready(hs))
        Err(e) => Err(e)
      }
    ChunkResp =>
      match decode_chunk_response_frame(raw) {
        Ok(resp) => {
          for i = 0; i < resp.verdicts.length(); i = i + 1 {
            if !is_valid_verdict_code_web(resp.verdicts[i].code) {
              return Err(
                ProtocolError(
                  "unknown verdict code in WorkerToHost ChunkResp: " +
                  resp.verdicts[i].code.to_string(),
                ),
              )
            }
          }
          Ok(WorkerToHostMsg::ChunkResp(resp))
        }
        Err(e) => Err(e)
      }
    Error =>
      match decode_error_frame(raw) {
        Ok(ef) => Ok(WorkerToHostMsg::Error(ef))
        Err(e) => Err(e)
      }
  }
}
