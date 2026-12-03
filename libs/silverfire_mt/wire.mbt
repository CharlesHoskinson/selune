///|
/// Pure-MoonBit SFMT binary wire framing encoder and strict untrusted-input decoder.
/// Uses `FixedArray::blit_from_bytes` (`memcpy`) + single-pass frame builders for
/// zero double-copy overhead. Portable across `native`, `wasm`, `wasm-gc`, and `js`.

///|
#derive(Eq, Debug)
pub(all) struct SfmtHeader {
  version : Int
  msg_type : Int
  epoch : UInt64
  op_kind : UInt
  start_slot : Int
  item_count : Int
  payload_len : Int
}

///|
#derive(Eq, Debug)
pub(all) struct SfmtFrame {
  header : SfmtHeader
  payload : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct SfmtReadyPayload {
  worker_id : Int
  pid : Int
  build_digest : Bytes
  table_digest : Bytes
}

///|
/// Verified public-table digest computed after asserting both positive and
/// negative KATs for `secp256k1` and `P-256` public `G` verification tables.
/// Note: native worker handshakes pin `READY.build_digest` to the live SHA-256
/// of the `selune_mcw` executable (`sfmt_file_sha256` / `sfmt_self_exe_sha256`),
/// never a fixed protocol string.
pub fn sfmt_table_digest() -> Bytes {
  warm_public_tables_and_digest()
}

///|
fn write_u16_le(dst : FixedArray[Byte], off : Int, v : Int) -> Unit {
  dst[off] = (v & 0xFF).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFF).to_byte()
}

///|
fn write_u32_le(dst : FixedArray[Byte], off : Int, v : UInt) -> Unit {
  dst[off] = (v & 0xFFU).to_byte()
  dst[off + 1] = ((v >> 8) & 0xFFU).to_byte()
  dst[off + 2] = ((v >> 16) & 0xFFU).to_byte()
  dst[off + 3] = ((v >> 24) & 0xFFU).to_byte()
}

///|
fn write_u64_le(dst : FixedArray[Byte], off : Int, v : UInt64) -> Unit {
  for i = 0; i < 8; i = i + 1 {
    dst[off + i] = ((v >> (i * 8)) & 0xFFUL).to_byte()
  }
}

///|
fn write_header_into(
  dst : FixedArray[Byte],
  msg_type : Int,
  epoch : UInt64,
  op_kind : UInt,
  start_slot : Int,
  item_count : Int,
  payload_len : Int,
) -> Unit {
  write_u32_le(dst, 0, SFMT_MAGIC)
  write_u16_le(dst, 4, SFMT_VERSION)
  write_u16_le(dst, 6, msg_type)
  write_u64_le(dst, 8, epoch)
  write_u32_le(dst, 16, op_kind)
  write_u32_le(dst, 20, start_slot.reinterpret_as_uint())
  write_u32_le(dst, 24, item_count.reinterpret_as_uint())
  write_u32_le(dst, 28, payload_len.reinterpret_as_uint())
}

///|
fn read_u16_le(b : Bytes, off : Int) -> Int {
  b[off].to_int() | (b[off + 1].to_int() << 8)
}

///|
fn read_u32_le(b : Bytes, off : Int) -> UInt {
  b[off].to_uint() |
  (b[off + 1].to_uint() << 8) |
  (b[off + 2].to_uint() << 16) |
  (b[off + 3].to_uint() << 24)
}

///|
fn read_u64_le(b : Bytes, off : Int) -> UInt64 {
  let mut acc : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = acc | (b[off + i].to_uint64() << (i * 8))
  }
  acc
}

///|
fn slice_bytes_safe(b : Bytes, start : Int, len : Int) -> Bytes {
  if start < 0 || len <= 0 || start > b.length() || len > b.length() - start {
    return b""
  }
  let arr : FixedArray[Byte] = FixedArray::make(len, b'\x00')
  arr.blit_from_bytes(0, b, start, len)
  arr.unsafe_reinterpret_as_bytes()
}

///|
fn is_valid_msg_type(mt : Int) -> Bool {
  mt == MSG_READY ||
  mt == MSG_CHUNK_REQ ||
  mt == MSG_CHUNK_RESP ||
  mt == MSG_SHUTDOWN ||
  mt == MSG_ERROR
}

///|
/// Encode a complete SFMT frame (32-byte little-endian header + bounded payload).
pub fn encode_frame(
  msg_type : Int,
  epoch : UInt64,
  op_kind : UInt,
  start_slot : Int,
  item_count : Int,
  payload : Bytes,
) -> Result[Bytes, MtBatchError] {
  if !is_valid_msg_type(msg_type) {
    return Err(ProtocolError("invalid SFMT msg_type"))
  }
  if start_slot < 0 || item_count < 0 {
    return Err(ProtocolError("negative start_slot or item_count"))
  }
  let plen = payload.length()
  if plen > MAX_FRAME_BYTES {
    return Err(ProtocolError("SFMT payload exceeds MAX_FRAME_BYTES"))
  }
  let buf : FixedArray[Byte] = FixedArray::make(
    SFMT_HEADER_BYTES + plen,
    b'\x00',
  )
  write_header_into(buf, msg_type, epoch, op_kind, start_slot, item_count, plen)
  if plen > 0 {
    buf.blit_from_bytes(SFMT_HEADER_BYTES, payload, 0, plen)
  }
  Ok(buf.unsafe_reinterpret_as_bytes())
}

///|
/// Single-pass zero-double-copy encoder for a complete `MSG_CHUNK_REQ` frame.
pub fn encode_chunk_req_frame(
  epoch : UInt64,
  op_kind : UInt,
  items : Array[Bytes],
  start_slot : Int,
  item_count : Int,
) -> Result[Bytes, MtBatchError] {
  if start_slot < 0 || item_count < 0 || start_slot + item_count > items.length() {
    return Err(ProtocolError("chunk slice out of bounds"))
  }
  let mut plen = 0
  for i = 0; i < item_count; i = i + 1 {
    let ilen = items[start_slot + i].length()
    if ilen > MAX_FRAME_BYTES - plen - 4 {
      return Err(ProtocolError("chunk request exceeds MAX_FRAME_BYTES"))
    }
    plen = plen + 4 + ilen
  }
  let buf : FixedArray[Byte] = FixedArray::make(
    SFMT_HEADER_BYTES + plen,
    b'\x00',
  )
  write_header_into(
    buf,
    MSG_CHUNK_REQ,
    epoch,
    op_kind,
    start_slot,
    item_count,
    plen,
  )
  let mut pos = SFMT_HEADER_BYTES
  for i = 0; i < item_count; i = i + 1 {
    let item = items[start_slot + i]
    let ilen = item.length()
    write_u32_le(buf, pos, ilen.reinterpret_as_uint())
    pos = pos + 4
    if ilen > 0 {
      buf.blit_from_bytes(pos, item, 0, ilen)
      pos = pos + ilen
    }
  }
  Ok(buf.unsafe_reinterpret_as_bytes())
}

///|
/// Single-pass zero-double-copy encoder for a complete `MSG_CHUNK_RESP` frame.
pub fn encode_chunk_resp_frame(
  epoch : UInt64,
  op_kind : UInt,
  start_slot : Int,
  verdicts : Array[MtSlotVerdict],
) -> Result[Bytes, MtBatchError] {
  if start_slot < 0 {
    return Err(ProtocolError("negative start_slot"))
  }
  let mut plen = 0
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    if v.code < 0 || v.code > 255 {
      return Err(ProtocolError("verdict code must fit in u8 (0..=255)"))
    }
    let dlen = v.payload.length()
    if dlen > MAX_FRAME_BYTES - plen - 5 {
      return Err(ProtocolError("chunk response exceeds MAX_FRAME_BYTES"))
    }
    plen = plen + 5 + dlen
  }
  let buf : FixedArray[Byte] = FixedArray::make(
    SFMT_HEADER_BYTES + plen,
    b'\x00',
  )
  write_header_into(
    buf,
    MSG_CHUNK_RESP,
    epoch,
    op_kind,
    start_slot,
    verdicts.length(),
    plen,
  )
  let mut pos = SFMT_HEADER_BYTES
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    let dlen = v.payload.length()
    buf[pos] = v.code.to_byte()
    write_u32_le(buf, pos + 1, dlen.reinterpret_as_uint())
    pos = pos + 5
    if dlen > 0 {
      buf.blit_from_bytes(pos, v.payload, 0, dlen)
      pos = pos + dlen
    }
  }
  Ok(buf.unsafe_reinterpret_as_bytes())
}

///|
/// Strictly decode and validate a 32-byte SFMT header from untrusted bytes.
pub fn decode_header(raw : Bytes) -> Result[SfmtHeader, MtBatchError] {
  if raw.length() < SFMT_HEADER_BYTES {
    return Err(ProtocolError("truncated SFMT header"))
  }
  let magic = read_u32_le(raw, 0)
  if magic != SFMT_MAGIC {
    return Err(ProtocolError("bad SFMT magic"))
  }
  let version = read_u16_le(raw, 4)
  if version != SFMT_VERSION {
    return Err(ProtocolError("unsupported SFMT version"))
  }
  let msg_type = read_u16_le(raw, 6)
  if !is_valid_msg_type(msg_type) {
    return Err(ProtocolError("unknown SFMT msg_type"))
  }
  let epoch = read_u64_le(raw, 8)
  let op_kind = read_u32_le(raw, 16)
  if msg_type == MSG_CHUNK_REQ || msg_type == MSG_CHUNK_RESP {
    match MtOpKind::from_wire_tag(op_kind) {
      None => return Err(ProtocolError("unknown SFMT op_kind"))
      Some(_) => ()
    }
  } else if op_kind != 0U {
    return Err(ProtocolError("nonzero op_kind on SFMT control frame"))
  }
  let start_u = read_u32_le(raw, 20)
  let count_u = read_u32_le(raw, 24)
  let plen_u = read_u32_le(raw, 28)
  if start_u > 0x7FFF_FFFFU ||
    count_u > 0x7FFF_FFFFU ||
    start_u > 0x7FFF_FFFFU - count_u {
    return Err(
      ProtocolError("start_slot + item_count exceeds Int31 bound"),
    )
  }
  if plen_u > MAX_FRAME_BYTES.reinterpret_as_uint() {
    return Err(ProtocolError("SFMT payload_len exceeds MAX_FRAME_BYTES"))
  }
  if msg_type == MSG_READY && plen_u != SFMT_READY_PAYLOAD_BYTES.reinterpret_as_uint() {
    return Err(ProtocolError("invalid SFMT READY payload_len"))
  }
  if msg_type == MSG_SHUTDOWN && (plen_u != 0U || count_u != 0U) {
    return Err(ProtocolError("invalid SFMT SHUTDOWN payload_len or item_count"))
  }
  Ok({
    version,
    msg_type,
    epoch,
    op_kind,
    start_slot: start_u.reinterpret_as_int(),
    item_count: count_u.reinterpret_as_int(),
    payload_len: plen_u.reinterpret_as_int(),
  })
}

///|
/// Strictly decode a complete frame (header + exact payload, rejecting trailing bytes).
pub fn decode_frame(raw : Bytes) -> Result[SfmtFrame, MtBatchError] {
  let hdr = match decode_header(raw) {
    Ok(h) => h
    Err(e) => return Err(e)
  }
  let expected_total = SFMT_HEADER_BYTES + hdr.payload_len
  if raw.length() < expected_total {
    return Err(ProtocolError("truncated SFMT frame payload"))
  }
  if raw.length() > expected_total {
    return Err(ProtocolError("trailing bytes after SFMT frame"))
  }
  let payload = slice_bytes_safe(raw, SFMT_HEADER_BYTES, hdr.payload_len)
  Ok({ header: hdr, payload })
}

///|
/// Encode `READY` payload: `worker_id(u32) || pid(u32) || build_digest(32B) || table_digest(32B)`.
pub fn encode_ready_payload(
  worker_id : Int,
  pid : Int,
  build_digest : Bytes,
  table_digest : Bytes,
) -> Result[Bytes, MtBatchError] {
  if worker_id < 0 || pid < 0 {
    return Err(ProtocolError("negative worker_id or pid"))
  }
  if build_digest.length() != 32 || table_digest.length() != 32 {
    return Err(ProtocolError("READY digests must be 32 bytes"))
  }
  let buf : FixedArray[Byte] = FixedArray::make(
    SFMT_READY_PAYLOAD_BYTES,
    b'\x00',
  )
  write_u32_le(buf, 0, worker_id.reinterpret_as_uint())
  write_u32_le(buf, 4, pid.reinterpret_as_uint())
  buf.blit_from_bytes(8, build_digest, 0, 32)
  buf.blit_from_bytes(40, table_digest, 0, 32)
  Ok(buf.unsafe_reinterpret_as_bytes())
}

///|
/// Strictly decode `READY` handshake payload (exact 72 bytes).
pub fn decode_ready_payload(
  payload : Bytes,
) -> Result[SfmtReadyPayload, MtBatchError] {
  if payload.length() != SFMT_READY_PAYLOAD_BYTES {
    return Err(ProtocolError("READY payload must be exactly 72 bytes"))
  }
  let wid_u = read_u32_le(payload, 0)
  let pid_u = read_u32_le(payload, 4)
  if wid_u > 0x7FFF_FFFFU || pid_u > 0x7FFF_FFFFU {
    return Err(ProtocolError("READY worker_id or pid overflow"))
  }
  let build_digest = slice_bytes_safe(payload, 8, 32)
  let table_digest = slice_bytes_safe(payload, 40, 32)
  Ok({
    worker_id: wid_u.reinterpret_as_int(),
    pid: pid_u.reinterpret_as_int(),
    build_digest,
    table_digest,
  })
}

///|
/// Encode a chunk request payload: `item_count` entries of `u32 len || bytes`.
pub fn encode_chunk_req_payload(
  items : Array[Bytes],
  start_slot : Int,
  item_count : Int,
) -> Result[Bytes, MtBatchError] {
  if start_slot < 0 || item_count < 0 || start_slot + item_count > items.length() {
    return Err(ProtocolError("chunk slice out of bounds"))
  }
  let mut total = 0
  for i = 0; i < item_count; i = i + 1 {
    let ilen = items[start_slot + i].length()
    if ilen > MAX_FRAME_BYTES - total - 4 {
      return Err(ProtocolError("chunk request exceeds MAX_FRAME_BYTES"))
    }
    total = total + 4 + ilen
  }
  let buf : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for i = 0; i < item_count; i = i + 1 {
    let item = items[start_slot + i]
    let ilen = item.length()
    write_u32_le(buf, pos, ilen.reinterpret_as_uint())
    pos = pos + 4
    if ilen > 0 {
      buf.blit_from_bytes(pos, item, 0, ilen)
      pos = pos + ilen
    }
  }
  Ok(buf.unsafe_reinterpret_as_bytes())
}

///|
/// Strictly decode a chunk request payload (exact `item_count` items, zero trailing bytes).
pub fn decode_chunk_req_payload(
  payload : Bytes,
  expected_count : Int,
) -> Result[Array[Bytes], MtBatchError] {
  if expected_count < 0 || expected_count > MAX_CHUNK_SIZE {
    return Err(ProtocolError("invalid chunk item_count"))
  }
  let items : Array[Bytes] = Array(capacity=expected_count)
  let mut pos = 0
  let total = payload.length()
  for _i = 0; _i < expected_count; _i = _i + 1 {
    if total - pos < 4 {
      return Err(ProtocolError("truncated chunk item length"))
    }
    let len_u = read_u32_le(payload, pos)
    pos = pos + 4
    if len_u > (total - pos).reinterpret_as_uint() {
      return Err(ProtocolError("truncated chunk item body"))
    }
    let ilen = len_u.reinterpret_as_int()
    items.push(slice_bytes_safe(payload, pos, ilen))
    pos = pos + ilen
  }
  if pos != total {
    return Err(ProtocolError("trailing bytes in chunk request payload"))
  }
  Ok(items)
}

///|
/// Encode a chunk response payload: `item_count` entries of `u8 status || u32 detail_len || detail_bytes`.
pub fn encode_chunk_resp_payload(
  verdicts : Array[MtSlotVerdict],
) -> Result[Bytes, MtBatchError] {
  let mut total = 0
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    if v.code < 0 || v.code > 255 {
      return Err(ProtocolError("verdict code must fit in u8 (0..=255)"))
    }
    let dlen = v.payload.length()
    if dlen > MAX_FRAME_BYTES - total - 5 {
      return Err(ProtocolError("chunk response exceeds MAX_FRAME_BYTES"))
    }
    total = total + 5 + dlen
  }
  let buf : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  let mut pos = 0
  for i = 0; i < verdicts.length(); i = i + 1 {
    let v = verdicts[i]
    let dlen = v.payload.length()
    buf[pos] = v.code.to_byte()
    write_u32_le(buf, pos + 1, dlen.reinterpret_as_uint())
    pos = pos + 5
    if dlen > 0 {
      buf.blit_from_bytes(pos, v.payload, 0, dlen)
      pos = pos + dlen
    }
  }
  Ok(buf.unsafe_reinterpret_as_bytes())
}

///|
/// Strictly decode a chunk response payload into `[start_slot .. start_slot + expected_count)`.
pub fn decode_chunk_resp_payload(
  payload : Bytes,
  start_slot : Int,
  expected_count : Int,
) -> Result[Array[MtSlotVerdict], MtBatchError] {
  if start_slot < 0 || expected_count < 0 || expected_count > MAX_CHUNK_SIZE {
    return Err(ProtocolError("invalid chunk response range"))
  }
  let out : Array[MtSlotVerdict] = Array(capacity=expected_count)
  let mut pos = 0
  let total = payload.length()
  for i = 0; i < expected_count; i = i + 1 {
    if total - pos < 5 {
      return Err(ProtocolError("truncated chunk response entry header"))
    }
    let code = payload[pos].to_int()
    let len_u = read_u32_le(payload, pos + 1)
    pos = pos + 5
    if len_u > (total - pos).reinterpret_as_uint() {
      return Err(ProtocolError("truncated chunk response detail bytes"))
    }
    let dlen = len_u.reinterpret_as_int()
    let detail = slice_bytes_safe(payload, pos, dlen)
    pos = pos + dlen
    out.push({ slot: start_slot + i, code, payload: detail })
  }
  if pos != total {
    return Err(ProtocolError("trailing bytes in chunk response payload"))
  }
  Ok(out)
}

///|
/// Direction-indexed Host -> Worker decoded channel message (`E2`).
/// Only host-emitted frames (`ChunkReq`, `Shutdown`) inhabit this type;
/// worker-emitted tags (`READY`, `CHUNK_RESP`, `ERROR`) are statically excluded.
#derive(Eq, Debug)
pub(all) enum HostToWorkerMsg {
  ChunkReq(epoch~ : UInt64, op~ : MtOpKind, start_slot~ : Int, items~ : Array[Bytes])
  Shutdown(epoch~ : UInt64)
}

///|
/// Direction-indexed Worker -> Host decoded channel message (`E2`).
/// Only worker-emitted frames (`Ready`, `ChunkResp`, `Error`) inhabit this type;
/// host-emitted tags (`CHUNK_REQ`, `SHUTDOWN`) are statically excluded.
#derive(Eq, Debug)
pub(all) enum WorkerToHostMsg {
  Ready(epoch~ : UInt64, payload~ : SfmtReadyPayload)
  ChunkResp(epoch~ : UInt64, op~ : MtOpKind, start_slot~ : Int, verdicts~ : Array[MtSlotVerdict])
  Error(epoch~ : UInt64, detail~ : String)
}

///|
/// Exhaustively encode a typed `HostToWorkerMsg` onto the SFMT wire format (`E2`).
pub fn encode_host_to_worker_msg(
  msg : HostToWorkerMsg,
) -> Result[Bytes, MtBatchError] {
  match msg {
    ChunkReq(epoch~, op~, start_slot~, items~) => {
      if start_slot < 0 {
        return Err(ProtocolError("negative start_slot in HostToWorker ChunkReq"))
      }
      let payload = match encode_chunk_req_payload(items, 0, items.length()) {
        Ok(p) => p
        Err(e) => return Err(e)
      }
      encode_frame(
        HostToWorkerTag::ChunkReq.wire_code(),
        epoch,
        op.wire_tag(),
        start_slot,
        items.length(),
        payload,
      )
    }
    Shutdown(epoch~) =>
      encode_frame(
        HostToWorkerTag::Shutdown.wire_code(),
        epoch,
        0U,
        0,
        0,
        b"",
      )
  }
}

///|
/// Exhaustively decode a `(SfmtHeader, payload)` pair on the Host -> Worker channel (`E2`).
/// Rejects wrong-direction worker opcodes (`READY`, `CHUNK_RESP`, `ERROR`) and unknown
/// opcodes fail-closed.
pub fn decode_host_to_worker_parts(
  hdr : SfmtHeader,
  payload : Bytes,
) -> Result[HostToWorkerMsg, MtBatchError] {
  if payload.length() != hdr.payload_len {
    return Err(ProtocolError("HostToWorker payload length mismatch"))
  }
  let tag = match HostToWorkerTag::from_wire_code(hdr.msg_type) {
    Some(t) => t
    None =>
      return Err(
        ProtocolError(
          "unexpected or wrong-direction opcode on HostToWorker channel: \{hdr.msg_type}",
        ),
      )
  }
  match tag {
    ChunkReq => {
      let op = match MtOpKind::from_wire_tag(hdr.op_kind) {
        Some(o) => o
        None => return Err(ProtocolError("unknown op_kind in HostToWorker ChunkReq"))
      }
      let items = match decode_chunk_req_payload(payload, hdr.item_count) {
        Ok(it) => it
        Err(e) => return Err(e)
      }
      Ok(
        HostToWorkerMsg::ChunkReq(
          epoch=hdr.epoch,
          op~,
          start_slot=hdr.start_slot,
          items~,
        ),
      )
    }
    Shutdown => {
      if hdr.payload_len != 0 || hdr.item_count != 0 || hdr.start_slot != 0 {
        return Err(ProtocolError("malformed HostToWorker Shutdown frame"))
      }
      Ok(HostToWorkerMsg::Shutdown(epoch=hdr.epoch))
    }
  }
}

///|
/// Exhaustively decode raw frame bytes on the Host -> Worker channel (`E2`).
pub fn decode_host_to_worker_frame(
  raw : Bytes,
) -> Result[HostToWorkerMsg, MtBatchError] {
  let frame = match decode_frame(raw) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  decode_host_to_worker_parts(frame.header, frame.payload)
}

///|
/// Exhaustively encode a typed `WorkerToHostMsg` onto the SFMT wire format (`E2`).
pub fn encode_worker_to_host_msg(
  msg : WorkerToHostMsg,
) -> Result[Bytes, MtBatchError] {
  match msg {
    Ready(epoch~, payload~) => {
      let ready_bytes = match
        encode_ready_payload(
          payload.worker_id,
          payload.pid,
          payload.build_digest,
          payload.table_digest,
        ) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      encode_frame(
        WorkerToHostTag::Ready.wire_code(),
        epoch,
        0U,
        0,
        0,
        ready_bytes,
      )
    }
    ChunkResp(epoch~, op~, start_slot~, verdicts~) =>
      encode_chunk_resp_frame(epoch, op.wire_tag(), start_slot, verdicts)
    Error(epoch~, detail~) => {
      let msg_bytes = @crypto_codec.utf8_encode_strict(detail) catch {
        _ => return Err(ProtocolError("invalid UTF-8 in WorkerToHost Error detail"))
      }
      encode_frame(
        WorkerToHostTag::Error.wire_code(),
        epoch,
        0U,
        0,
        0,
        msg_bytes,
      )
    }
  }
}

///|
/// Validate that a decoded verdict code is a known SFMT v1 verdict code.
fn is_valid_verdict_code(code : Int) -> Bool {
  code == VERDICT_OK ||
  code == VERDICT_INVALID_SIG ||
  code == VERDICT_MALFORMED_CRYPTO ||
  code == VERDICT_NOT_LINKED_YET ||
  code == VERDICT_INVALID_ITEM
}

///|
/// Exhaustively decode a `(SfmtHeader, payload)` pair on the Worker -> Host channel (`E2`).
/// Rejects wrong-direction host opcodes (`CHUNK_REQ`, `SHUTDOWN`), unknown opcodes,
/// and unknown verdict status codes fail-closed.
pub fn decode_worker_to_host_parts(
  hdr : SfmtHeader,
  payload : Bytes,
) -> Result[WorkerToHostMsg, MtBatchError] {
  if payload.length() != hdr.payload_len {
    return Err(ProtocolError("WorkerToHost payload length mismatch"))
  }
  let tag = match WorkerToHostTag::from_wire_code(hdr.msg_type) {
    Some(t) => t
    None =>
      return Err(
        ProtocolError(
          "unexpected or wrong-direction opcode on WorkerToHost channel: \{hdr.msg_type}",
        ),
      )
  }
  match tag {
    Ready => {
      if hdr.payload_len != SFMT_READY_PAYLOAD_BYTES ||
        hdr.item_count != 0 ||
        hdr.start_slot != 0 {
        return Err(ProtocolError("malformed WorkerToHost Ready frame"))
      }
      let ready = match decode_ready_payload(payload) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      Ok(WorkerToHostMsg::Ready(epoch=hdr.epoch, payload=ready))
    }
    ChunkResp => {
      let op = match MtOpKind::from_wire_tag(hdr.op_kind) {
        Some(o) => o
        None =>
          return Err(ProtocolError("unknown op_kind in WorkerToHost ChunkResp"))
      }
      let verdicts = match
        decode_chunk_resp_payload(payload, hdr.start_slot, hdr.item_count) {
        Ok(vs) => vs
        Err(e) => return Err(e)
      }
      for i = 0; i < verdicts.length(); i = i + 1 {
        if !is_valid_verdict_code(verdicts[i].code) {
          return Err(
            ProtocolError(
              "unknown verdict code \{verdicts[i].code} in WorkerToHost ChunkResp",
            ),
          )
        }
      }
      Ok(
        WorkerToHostMsg::ChunkResp(
          epoch=hdr.epoch,
          op~,
          start_slot=hdr.start_slot,
          verdicts~,
        ),
      )
    }
    Error => {
      let detail = @crypto_codec.utf8_decode_strict(payload) catch {
        _ => ""
      }
      Ok(WorkerToHostMsg::Error(epoch=hdr.epoch, detail~))
    }
  }
}

///|
/// Exhaustively decode raw frame bytes on the Worker -> Host channel (`E2`).
pub fn decode_worker_to_host_frame(
  raw : Bytes,
) -> Result[WorkerToHostMsg, MtBatchError] {
  let frame = match decode_frame(raw) {
    Ok(f) => f
    Err(e) => return Err(e)
  }
  decode_worker_to_host_parts(frame.header, frame.payload)
}

///|
let k_interned_valid_bytes : Bytes = b"valid"
