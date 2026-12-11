///|
/// Binary wire framing for zero-JSON transferable ArrayBuffer messaging between
/// the main-thread `WorkerPool` and the compiled MoonBit worker entry (`SWB3-048`..`SWB3-057`).

///|
pub const WIRE_REQUEST_BYTES : Int = 52

///|
const WIRE_REPLY_HANDSHAKE : Byte = b'\x01'

///|
const WIRE_REPLY_CHUNK : Byte = b'\x02'

///|
const WIRE_REPLY_JOB_ERROR : Byte = b'\x03'

///|
const WIRE_REPLY_CRASH : Byte = b'\x04'

///|
fn write_u32_le(buf : FixedArray[Byte], offset : Int, value : UInt) -> Unit {
  buf[offset] = (value & 0xFFU).to_byte()
  buf[offset + 1] = ((value >> 8) & 0xFFU).to_byte()
  buf[offset + 2] = ((value >> 16) & 0xFFU).to_byte()
  buf[offset + 3] = ((value >> 24) & 0xFFU).to_byte()
}

///|
fn write_u64_le(buf : FixedArray[Byte], offset : Int, value : UInt64) -> Unit {
  for i in 0..<8 {
    buf[offset + i] = ((value >> (i * 8)) & 0xFFUL).to_byte()
  }
}

///|
fn read_u32_le(bytes : Bytes, offset : Int) -> UInt {
  let b0 = bytes[offset].to_uint()
  let b1 = bytes[offset + 1].to_uint()
  let b2 = bytes[offset + 2].to_uint()
  let b3 = bytes[offset + 3].to_uint()
  b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

///|
fn read_u64_le(bytes : Bytes, offset : Int) -> UInt64 {
  let mut acc = 0UL
  for i in 0..<8 {
    acc = acc | (bytes[offset + i].to_uint64() << (i * 8))
  }
  acc
}

///|
fn write_tag_at(
  buf : FixedArray[Byte],
  offset : Int,
  tag : WorkerRequestTag,
) -> Unit {
  write_u32_le(buf, offset, tag.worker_gen)
  write_u64_le(buf, offset + 4, tag.req_id)
  write_u64_le(buf, offset + 12, tag.world_epoch)
  write_i32_le(buf, offset + 20, tag.cx)
  write_i32_le(buf, offset + 24, tag.cz)
  write_u64_le(buf, offset + 28, tag.residency)
  write_i32_le(buf, offset + 36, tag.seed_lo)
  write_i32_le(buf, offset + 40, tag.seed_hi)
  write_i32_le(buf, offset + 44, tag.gen_ver)
}

///|
fn read_tag_at(bytes : Bytes, offset : Int) -> WorkerRequestTag {
  {
    worker_gen: read_u32_le(bytes, offset),
    req_id: read_u64_le(bytes, offset + 4),
    world_epoch: read_u64_le(bytes, offset + 12),
    cx: read_i32_le(bytes, offset + 20),
    cz: read_i32_le(bytes, offset + 24),
    residency: read_u64_le(bytes, offset + 28),
    seed_lo: read_i32_le(bytes, offset + 36),
    seed_hi: read_i32_le(bytes, offset + 40),
    gen_ver: read_i32_le(bytes, offset + 44),
  }
}

///|
fn ascii_bytes_of_string(s : String) -> Bytes {
  let out = FixedArray::make(s.length(), b'\x00')
  for i in 0..<s.length() {
    let cu = s[i].to_int()
    out[i] = (if cu <= 127 { cu } else { 63 }).to_byte()
  }
  Bytes::from_array(out)
}

///|
fn string_of_ascii_bytes(bytes : Bytes, offset : Int, len : Int) -> String {
  let sb = StringBuilder(capacity=len)
  for i in 0..<len {
    sb.write_char(bytes[offset + i].to_int().unsafe_to_char())
  }
  sb.to_string()
}

///|
/// Encodes a 52-byte `"JV3Q"` host->worker request frame.
pub fn encode_wire_request(tag : WorkerRequestTag) -> Bytes {
  let out = FixedArray::make(WIRE_REQUEST_BYTES, b'\x00')
  out[0] = b'J'
  out[1] = b'V'
  out[2] = b'3'
  out[3] = b'Q'
  write_tag_at(out, 4, tag)
  Bytes::from_array(out)
}

///|
/// Decodes a 52-byte `"JV3Q"` host->worker request frame.
pub fn decode_wire_request(
  bytes : Bytes,
) -> Result[WorkerRequestTag, WorkerError] {
  if bytes.length() != WIRE_REQUEST_BYTES {
    return Err(BadEnvelopeLength(bytes.length()))
  }
  if bytes[0] != b'J' ||
    bytes[1] != b'V' ||
    bytes[2] != b'3' ||
    bytes[3] != b'Q' {
    return Err(BadEnvelopeMagic)
  }
  Ok(read_tag_at(bytes, 4))
}

///|
/// Encodes a `"JV3R"` worker->host startup handshake frame (`SWB3-048`).
pub fn encode_wire_handshake(hs : WorkerHandshake) -> Bytes {
  let b_abi = ascii_bytes_of_string(hs.abi_version)
  let b_mod = ascii_bytes_of_string(hs.module_id)
  let b_dig = ascii_bytes_of_string(hs.bundle_digest)
  let total = 5 + 4 + 4 + b_abi.length() + 4 + b_mod.length() + 4 + b_dig.length()
  let out = FixedArray::make(total, b'\x00')
  out[0] = b'J'
  out[1] = b'V'
  out[2] = b'3'
  out[3] = b'R'
  out[4] = WIRE_REPLY_HANDSHAKE
  write_i32_le(out, 5, hs.schema_version)
  let mut pos = 9
  write_i32_le(out, pos, b_abi.length())
  pos = pos + 4
  for i in 0..<b_abi.length() {
    out[pos + i] = b_abi[i]
  }
  pos = pos + b_abi.length()
  write_i32_le(out, pos, b_mod.length())
  pos = pos + 4
  for i in 0..<b_mod.length() {
    out[pos + i] = b_mod[i]
  }
  pos = pos + b_mod.length()
  write_i32_le(out, pos, b_dig.length())
  pos = pos + 4
  for i in 0..<b_dig.length() {
    out[pos + i] = b_dig[i]
  }
  Bytes::from_array(out)
}

///|
/// Encodes a `"JV3R"` worker->host chunk payload reply frame wrapping the
/// canonical 24,604-byte `"SC3C"` worker envelope.
pub fn encode_wire_chunk_reply(
  tag : WorkerRequestTag,
  envelope : Bytes,
) -> Bytes {
  let total = 5 + 48 + 4 + envelope.length()
  let out = FixedArray::make(total, b'\x00')
  out[0] = b'J'
  out[1] = b'V'
  out[2] = b'3'
  out[3] = b'R'
  out[4] = WIRE_REPLY_CHUNK
  write_tag_at(out, 5, tag)
  write_i32_le(out, 53, envelope.length())
  for i in 0..<envelope.length() {
    out[57 + i] = envelope[i]
  }
  Bytes::from_array(out)
}

///|
/// Encodes a `"JV3R"` worker->host job error frame.
pub fn encode_wire_job_error(tag : WorkerRequestTag, reason : String) -> Bytes {
  let b_msg = ascii_bytes_of_string(reason)
  let total = 5 + 48 + 4 + b_msg.length()
  let out = FixedArray::make(total, b'\x00')
  out[0] = b'J'
  out[1] = b'V'
  out[2] = b'3'
  out[3] = b'R'
  out[4] = WIRE_REPLY_JOB_ERROR
  write_tag_at(out, 5, tag)
  write_i32_le(out, 53, b_msg.length())
  for i in 0..<b_msg.length() {
    out[57 + i] = b_msg[i]
  }
  Bytes::from_array(out)
}

///|
/// Encodes a `"JV3R"` worker->host runtime crash frame.
pub fn encode_wire_crash(reason : String) -> Bytes {
  let b_msg = ascii_bytes_of_string(reason)
  let total = 5 + 4 + b_msg.length()
  let out = FixedArray::make(total, b'\x00')
  out[0] = b'J'
  out[1] = b'V'
  out[2] = b'3'
  out[3] = b'R'
  out[4] = WIRE_REPLY_CRASH
  write_i32_le(out, 5, b_msg.length())
  for i in 0..<b_msg.length() {
    out[9 + i] = b_msg[i]
  }
  Bytes::from_array(out)
}

///|
/// Decodes a `"JV3R"` worker->host binary reply frame into `WorkerReplyMsg`.
pub fn decode_wire_reply(bytes : Bytes) -> Result[WorkerReplyMsg, WorkerError] {
  if bytes.length() < 9 {
    return Err(BadEnvelopeLength(bytes.length()))
  }
  if bytes[0] != b'J' ||
    bytes[1] != b'V' ||
    bytes[2] != b'3' ||
    bytes[3] != b'R' {
    return Err(BadEnvelopeMagic)
  }
  let kind = bytes[4]
  if kind == WIRE_REPLY_HANDSHAKE {
    let schema_version = read_i32_le(bytes, 5)
    let mut pos = 9
    if pos + 4 > bytes.length() {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    let abi_len = read_i32_le(bytes, pos)
    pos = pos + 4
    if abi_len < 0 || pos + abi_len + 4 > bytes.length() {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    let abi_version = string_of_ascii_bytes(bytes, pos, abi_len)
    pos = pos + abi_len
    let mod_len = read_i32_le(bytes, pos)
    pos = pos + 4
    if mod_len < 0 || pos + mod_len + 4 > bytes.length() {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    let module_id = string_of_ascii_bytes(bytes, pos, mod_len)
    pos = pos + mod_len
    let dig_len = read_i32_le(bytes, pos)
    pos = pos + 4
    if dig_len < 0 || pos + dig_len != bytes.length() {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    let bundle_digest = string_of_ascii_bytes(bytes, pos, dig_len)
    Ok(
      HandshakeReply({
        abi_version,
        module_id,
        bundle_digest,
        schema_version,
      }),
    )
  } else if kind == WIRE_REPLY_CHUNK {
    if bytes.length() < 57 {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    let tag = read_tag_at(bytes, 5)
    let payload_len = read_i32_le(bytes, 53)
    if payload_len < 0 || 57 + payload_len != bytes.length() {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    let payload_arr = FixedArray::make(payload_len, b'\x00')
    for i in 0..<payload_len {
      payload_arr[i] = bytes[57 + i]
    }
    Ok(ChunkPayload(tag, TransferBytes::new(Bytes::from_array(payload_arr))))
  } else if kind == WIRE_REPLY_JOB_ERROR {
    if bytes.length() < 57 {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    let tag = read_tag_at(bytes, 5)
    let msg_len = read_i32_le(bytes, 53)
    if msg_len < 0 || 57 + msg_len != bytes.length() {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    Ok(JobError(tag, string_of_ascii_bytes(bytes, 57, msg_len)))
  } else if kind == WIRE_REPLY_CRASH {
    let msg_len = read_i32_le(bytes, 5)
    if msg_len < 0 || 9 + msg_len != bytes.length() {
      return Err(BadEnvelopeLength(bytes.length()))
    }
    Ok(RuntimeCrash(string_of_ascii_bytes(bytes, 9, msg_len)))
  } else {
    Err(BadEnvelopeMagic)
  }
}
