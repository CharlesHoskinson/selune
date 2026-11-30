///|
/// Deterministic RFC 8949 CBOR codec for Dreamscape v0.3.0 signed objects & wire frames.
///
/// Enforces:
/// - Definite lengths ONLY (indefinite lengths rejected)
/// - Shortest integer encodings ONLY (non-minimal encodings rejected)
/// - Rejects CBOR maps (major 5), tags (major 6), floats and unknown simple values (major 7)
/// - Rejects trailing bytes, excess nesting depth, and oversized pre-allocations
/// - `cbor_decode_canonical_exact` re-encodes and byte-compares before verification

///|
pub const CBOR_MAX_NESTING_DEPTH : Int = 16

///|
pub const CBOR_MAX_ARRAY_ITEMS : Int = 256

///|
#derive(Eq, Debug)
pub(all) enum CborValue {
  CInt(Int64)
  CBytes(Bytes)
  CText(String)
  CArray(Array[CborValue])
  CBool(Bool)
  CNull
}

///|
fn cbor_write_head(buf : Array[Byte], major : Int, val : UInt64) -> Unit {
  let maj = (major & 0x07) << 5
  if val <= 23UL {
    buf.push((maj | val.to_int()).to_byte())
  } else if val <= 0xFFUL {
    buf.push((maj | 24).to_byte())
    buf.push((val & 0xFFUL).to_byte())
  } else if val <= 0xFFFFUL {
    buf.push((maj | 25).to_byte())
    buf.push(((val >> 8) & 0xFFUL).to_byte())
    buf.push((val & 0xFFUL).to_byte())
  } else if val <= 0xFFFFFFFFUL {
    buf.push((maj | 26).to_byte())
    buf.push(((val >> 24) & 0xFFUL).to_byte())
    buf.push(((val >> 16) & 0xFFUL).to_byte())
    buf.push(((val >> 8) & 0xFFUL).to_byte())
    buf.push((val & 0xFFUL).to_byte())
  } else {
    buf.push((maj | 27).to_byte())
    for i = 7; i >= 0; i = i - 1 {
      buf.push(((val >> (i * 8)) & 0xFFUL).to_byte())
    }
  }
}

///|
fn cbor_encode_into(
  v : CborValue,
  buf : Array[Byte],
  depth : Int,
) -> Result[Unit, String] {
  if depth > CBOR_MAX_NESTING_DEPTH {
    return Err("CBOR nesting depth exceeded")
  }
  match v {
    CInt(n) =>
      if n >= 0L {
        cbor_write_head(buf, 0, n.reinterpret_as_uint64())
        Ok(())
      } else {
        // Negative integer encoding: major 1 stores (-1 - n)
        let mag = (-1L - n).reinterpret_as_uint64()
        cbor_write_head(buf, 1, mag)
        Ok(())
      }
    CBytes(bs) => {
      cbor_write_head(buf, 2, bs.length().to_int64().reinterpret_as_uint64())
      for i = 0; i < bs.length(); i = i + 1 {
        buf.push(bs[i])
      }
      Ok(())
    }
    CText(s) => {
      let bs = str_to_utf8(s)
      cbor_write_head(buf, 3, bs.length().to_int64().reinterpret_as_uint64())
      for i = 0; i < bs.length(); i = i + 1 {
        buf.push(bs[i])
      }
      Ok(())
    }
    CArray(items) => {
      if items.length() > CBOR_MAX_ARRAY_ITEMS {
        return Err("CBOR array item cap exceeded")
      }
      cbor_write_head(buf, 4, items.length().to_int64().reinterpret_as_uint64())
      for item in items {
        match cbor_encode_into(item, buf, depth + 1) {
          Ok(_) => ()
          Err(e) => return Err(e)
        }
      }
      Ok(())
    }
    CBool(b) => {
      buf.push(if b { b'\xF5' } else { b'\xF4' })
      Ok(())
    }
    CNull => {
      buf.push(b'\xF6')
      Ok(())
    }
  }
}

///|
pub fn cbor_encode(v : CborValue) -> Result[Bytes, String] {
  let buf : Array[Byte] = []
  match cbor_encode_into(v, buf, 0) {
    Ok(_) => Ok(Bytes::makei(buf.length(), fn(i) { buf[i] }))
    Err(e) => Err(e)
  }
}

///|
fn cbor_read_arg(
  data : Bytes,
  pos : Int,
  ai : Int,
) -> Result[(UInt64, Int), String] {
  if ai < 24 {
    Ok((ai.to_int64().reinterpret_as_uint64(), pos))
  } else if ai == 24 {
    if pos + 1 > data.length() {
      return Err("truncated 1-byte CBOR argument")
    }
    let v = data[pos].to_uint64()
    if v < 24UL {
      return Err("non-canonical 1-byte CBOR integer")
    }
    Ok((v, pos + 1))
  } else if ai == 25 {
    if pos + 2 > data.length() {
      return Err("truncated 2-byte CBOR argument")
    }
    let v = (data[pos].to_uint64() << 8) | data[pos + 1].to_uint64()
    if v <= 0xFFUL {
      return Err("non-canonical 2-byte CBOR integer")
    }
    Ok((v, pos + 2))
  } else if ai == 26 {
    if pos + 4 > data.length() {
      return Err("truncated 4-byte CBOR argument")
    }
    let v = (data[pos].to_uint64() << 24) |
      (data[pos + 1].to_uint64() << 16) |
      (data[pos + 2].to_uint64() << 8) |
      data[pos + 3].to_uint64()
    if v <= 0xFFFFUL {
      return Err("non-canonical 4-byte CBOR integer")
    }
    Ok((v, pos + 4))
  } else if ai == 27 {
    if pos + 8 > data.length() {
      return Err("truncated 8-byte CBOR argument")
    }
    let mut v = 0UL
    for i = 0; i < 8; i = i + 1 {
      v = (v << 8) | data[pos + i].to_uint64()
    }
    if v <= 0xFFFFFFFFUL {
      return Err("non-canonical 8-byte CBOR integer")
    }
    Ok((v, pos + 8))
  } else if ai == 31 {
    Err("indefinite-length CBOR rejected")
  } else {
    Err("reserved CBOR additional info rejected")
  }
}

///|
fn cbor_decode_at(
  data : Bytes,
  pos : Int,
  depth : Int,
  max_bytes : Int,
) -> Result[(CborValue, Int), String] {
  if depth > CBOR_MAX_NESTING_DEPTH {
    return Err("CBOR nesting depth exceeded")
  }
  if pos >= data.length() {
    return Err("unexpected end of CBOR input")
  }
  let ib = data[pos].to_int()
  let major = (ib >> 5) & 0x07
  let ai = ib & 0x1F
  let next_pos = pos + 1
  if major == 0 {
    let (v, p2) = match cbor_read_arg(data, next_pos, ai) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if v > 0x7FFFFFFFFFFFFFFFUL {
      return Err("CBOR unsigned integer exceeds signed 63-bit cap")
    }
    Ok((CInt(v.reinterpret_as_int64()), p2))
  } else if major == 1 {
    let (v, p2) = match cbor_read_arg(data, next_pos, ai) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if v > 0x7FFFFFFFFFFFFFFFUL {
      return Err("CBOR negative integer out of Int64 range")
    }
    let n = -1L - v.reinterpret_as_int64()
    Ok((CInt(n), p2))
  } else if major == 2 {
    let (len_u, p2) = match cbor_read_arg(data, next_pos, ai) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if len_u > max_bytes.to_int64().reinterpret_as_uint64() {
      return Err("CBOR byte string exceeds cap before allocation")
    }
    let len = len_u.to_int()
    if p2 + len > data.length() {
      return Err("truncated CBOR byte string")
    }
    Ok((CBytes(slice_bytes(data, p2, len)), p2 + len))
  } else if major == 3 {
    let (len_u, p2) = match cbor_read_arg(data, next_pos, ai) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if len_u > max_bytes.to_int64().reinterpret_as_uint64() {
      return Err("CBOR text string exceeds cap before allocation")
    }
    let len = len_u.to_int()
    if p2 + len > data.length() {
      return Err("truncated CBOR text string")
    }
    let raw = slice_bytes(data, p2, len)
    match utf8_to_str(raw) {
      Ok(s) => Ok((CText(s), p2 + len))
      Err(e) => Err("invalid UTF-8 in CBOR text: " + e)
    }
  } else if major == 4 {
    let (count_u, p2) = match cbor_read_arg(data, next_pos, ai) {
      Ok(r) => r
      Err(e) => return Err(e)
    }
    if count_u > CBOR_MAX_ARRAY_ITEMS.to_int64().reinterpret_as_uint64() {
      return Err("CBOR array count exceeds cap before allocation")
    }
    let count = count_u.to_int()
    if count > data.length() - p2 {
      return Err("CBOR array count exceeds remaining input bytes")
    }
    let items : Array[CborValue] = []
    let mut cur = p2
    for _i = 0; _i < count; _i = _i + 1 {
      let (item, nxt) = match cbor_decode_at(data, cur, depth + 1, max_bytes) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      items.push(item)
      cur = nxt
    }
    Ok((CArray(items), cur))
  } else if major == 5 {
    Err("CBOR maps are forbidden in Dreamscape canonical profile")
  } else if major == 6 {
    Err("CBOR tags are forbidden in Dreamscape canonical profile")
  } else {
    // Major 7: only false (20), true (21), null (22) allowed; floats & others forbidden
    if ai == 20 {
      Ok((CBool(false), next_pos))
    } else if ai == 21 {
      Ok((CBool(true), next_pos))
    } else if ai == 22 {
      Ok((CNull, next_pos))
    } else {
      Err("CBOR float or unsupported simple value forbidden")
    }
  }
}

///|
/// Decode deterministic CBOR, reject trailing bytes, and verify exact canonical re-encoding.
pub fn cbor_decode_canonical_exact(
  data : Bytes,
  max_bytes : Int,
) -> Result[CborValue, String] {
  if data.length() == 0 {
    return Err("empty CBOR input")
  }
  if data.length() > max_bytes {
    return Err("CBOR payload exceeds byte limit")
  }
  let (val, end_pos) = match cbor_decode_at(data, 0, 0, max_bytes) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  if end_pos != data.length() {
    return Err("trailing bytes after CBOR object")
  }
  let reencoded = match cbor_encode(val) {
    Ok(bs) => bs
    Err(e) => return Err(e)
  }
  if !constant_time_eq_bytes(data, reencoded) {
    return Err("non-canonical CBOR byte representation")
  }
  Ok(val)
}
