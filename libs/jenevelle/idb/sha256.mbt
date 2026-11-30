///|
/// Pure MoonBit FIPS 180-4 SHA-256 and versioned canonical binary backup codec
/// (`SWB2-026`, `SWB2-027`, `SWB2-029`).
/// Produces bit-identical digests and encodings across `native`, `js`, and `wasm-gc`.

// ============================================================================
// Pure MoonBit FIPS 180-4 SHA-256
// ============================================================================

///|
let sha256_k : FixedArray[UInt] = [
  0x428a2f98U, 0x71374491U, 0xb5c0fbcfU, 0xe9b5dba5U, 0x3956c25bU, 0x59f111f1U,
  0x923f82a4U, 0xab1c5ed5U, 0xd807aa98U, 0x12835b01U, 0x243185beU, 0x550c7dc3U,
  0x72be5d74U, 0x80deb1feU, 0x9bdc06a7U, 0xc19bf174U, 0xe49b69c1U, 0xefbe4786U,
  0x0fc19dc6U, 0x240ca1ccU, 0x2de92c6fU, 0x4a7484aaU, 0x5cb0a9dcU, 0x76f988daU,
  0x983e5152U, 0xa831c66dU, 0xb00327c8U, 0xbf597fc7U, 0xc6e00bf3U, 0xd5a79147U,
  0x06ca6351U, 0x14292967U, 0x27b70a85U, 0x2e1b2138U, 0x4d2c6dfcU, 0x53380d13U,
  0x650a7354U, 0x766a0abbU, 0x81c2c92eU, 0x92722c85U, 0xa2bfe8a1U, 0xa81a664bU,
  0xc24b8b70U, 0xc76c51a3U, 0xd192e819U, 0xd6990624U, 0xf40e3585U, 0x106aa070U,
  0x19a4c116U, 0x1e376c08U, 0x2748774cU, 0x34b0bcb5U, 0x391c0cb3U, 0x4ed8aa4aU,
  0x5b9cca4fU, 0x682e6ff3U, 0x748f82eeU, 0x78a5636fU, 0x84c87814U, 0x8cc70208U,
  0x90befffaU, 0xa4506cebU, 0xbef9a3f7U, 0xc67178f2U,
]

///|
let sha256_hex_digits : Array[String] = [
  "0", "1", "2", "3", "4", "5", "6", "7", "8", "9", "a", "b", "c", "d", "e", "f",
]

///|
fn rotr32(x : UInt, n : Int) -> UInt {
  (x >> n) | (x << (32 - n))
}

///|
fn sha256_compress_block(
  state : FixedArray[UInt],
  w : FixedArray[UInt],
  block_bytes : FixedArray[Byte],
  offset : Int,
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    let j = offset + i * 4
    let b0 = (block_bytes[j].to_int() & 0xFF).reinterpret_as_uint()
    let b1 = (block_bytes[j + 1].to_int() & 0xFF).reinterpret_as_uint()
    let b2 = (block_bytes[j + 2].to_int() & 0xFF).reinterpret_as_uint()
    let b3 = (block_bytes[j + 3].to_int() & 0xFF).reinterpret_as_uint()
    w[i] = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
  }
  sha256_compress_schedule(state, w)
}

///|
fn sha256_compress_bytes_slice(
  state : FixedArray[UInt],
  w : FixedArray[UInt],
  data : Bytes,
  offset : Int,
) -> Unit {
  for i = 0; i < 16; i = i + 1 {
    let j = offset + i * 4
    let b0 = (data[j].to_int() & 0xFF).reinterpret_as_uint()
    let b1 = (data[j + 1].to_int() & 0xFF).reinterpret_as_uint()
    let b2 = (data[j + 2].to_int() & 0xFF).reinterpret_as_uint()
    let b3 = (data[j + 3].to_int() & 0xFF).reinterpret_as_uint()
    w[i] = (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
  }
  sha256_compress_schedule(state, w)
}

///|
fn sha256_compress_schedule(
  state : FixedArray[UInt],
  w : FixedArray[UInt],
) -> Unit {
  for i = 16; i < 64; i = i + 1 {
    let w15 = w[i - 15]
    let w2 = w[i - 2]
    let s0 = rotr32(w15, 7) ^ rotr32(w15, 18) ^ (w15 >> 3)
    let s1 = rotr32(w2, 17) ^ rotr32(w2, 19) ^ (w2 >> 10)
    w[i] = w[i - 16] + s0 + w[i - 7] + s1
  }
  let mut a = state[0]
  let mut b = state[1]
  let mut c = state[2]
  let mut d = state[3]
  let mut e = state[4]
  let mut f = state[5]
  let mut g = state[6]
  let mut h = state[7]
  for i = 0; i < 64; i = i + 1 {
    let s1 = rotr32(e, 6) ^ rotr32(e, 11) ^ rotr32(e, 25)
    let ch = (e & f) ^ (e.lnot() & g)
    let temp1 = h + s1 + ch + sha256_k[i] + w[i]
    let s0 = rotr32(a, 2) ^ rotr32(a, 13) ^ rotr32(a, 22)
    let maj = (a & b) ^ (a & c) ^ (b & c)
    let temp2 = s0 + maj
    h = g
    g = f
    f = e
    e = d + temp1
    d = c
    c = b
    b = a
    a = temp1 + temp2
  }
  state[0] = state[0] + a
  state[1] = state[1] + b
  state[2] = state[2] + c
  state[3] = state[3] + d
  state[4] = state[4] + e
  state[5] = state[5] + f
  state[6] = state[6] + g
  state[7] = state[7] + h
}

///|
/// Computes the FIPS 180-4 SHA-256 digest of `data[start..end)` as 64 lowercase
/// hexadecimal characters without copying the underlying bytes.
pub fn sha256_bytes_range(data : Bytes, start : Int, end : Int) -> String {
  let state : FixedArray[UInt] = [
    0x6a09e667U, 0xbb67ae85U, 0x3c6ef372U, 0xa54ff53aU, 0x510e527fU, 0x9b05688cU,
    0x1f83d9abU, 0x5be0cd19U,
  ]
  let w : FixedArray[UInt] = FixedArray::make(64, 0U)
  let safe_start = if start < 0 { 0 } else if start > data.length() { data.length() } else { start }
  let safe_end = if end < safe_start { safe_start } else if end > data.length() { data.length() } else { end }
  let total_len = safe_end - safe_start
  let mut pos = safe_start
  while pos + 64 <= safe_end {
    sha256_compress_bytes_slice(state, w, data, pos)
    pos += 64
  }
  let rem = safe_end - pos
  let pad_len = if rem < 56 { 64 } else { 128 }
  let tail : FixedArray[Byte] = FixedArray::make(pad_len, b'\x00')
  for i = 0; i < rem; i = i + 1 {
    tail[i] = data[pos + i]
  }
  tail[rem] = b'\x80'
  let bit_len : UInt64 = total_len.to_int64().reinterpret_as_uint64() << 3
  let len_off = pad_len - 8
  tail[len_off] = ((bit_len >> 56) & 0xFFUL).to_int().to_byte()
  tail[len_off + 1] = ((bit_len >> 48) & 0xFFUL).to_int().to_byte()
  tail[len_off + 2] = ((bit_len >> 40) & 0xFFUL).to_int().to_byte()
  tail[len_off + 3] = ((bit_len >> 32) & 0xFFUL).to_int().to_byte()
  tail[len_off + 4] = ((bit_len >> 24) & 0xFFUL).to_int().to_byte()
  tail[len_off + 5] = ((bit_len >> 16) & 0xFFUL).to_int().to_byte()
  tail[len_off + 6] = ((bit_len >> 8) & 0xFFUL).to_int().to_byte()
  tail[len_off + 7] = (bit_len & 0xFFUL).to_int().to_byte()
  sha256_compress_block(state, w, tail, 0)
  if pad_len == 128 {
    sha256_compress_block(state, w, tail, 64)
  }
  let out = StringBuilder(capacity=64)
  for i = 0; i < 8; i = i + 1 {
    let word = state[i]
    let mut shift = 28
    while shift >= 0 {
      let nib = ((word >> shift) & 0xFU).reinterpret_as_int()
      out.write_string(sha256_hex_digits[nib])
      shift -= 4
    }
  }
  out.to_string()
}

///|
/// Computes the FIPS 180-4 SHA-256 digest of `data` as 64 lowercase hex chars.
/// Verified against NIST standard test vectors and identical across `native`,
/// `js`, and `wasm-gc`.
pub fn sha256_bytes(data : Bytes) -> String {
  sha256_bytes_range(data, 0, data.length())
}

///|
/// Encodes a MoonBit UTF-16 `String` into UTF-8 bytes (preserving surrogate pairs
/// cleanly and identically across `native`, `js`, and `wasm-gc`).
pub fn string_to_utf8_bytes(s : String) -> Bytes {
  let len = s.length()
  let buf : Array[Byte] = []
  let mut i = 0
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu < 0x80 {
      buf.push(cu.to_byte())
      i += 1
    } else if cu < 0x800 {
      buf.push((0xC0 | (cu >> 6)).to_byte())
      buf.push((0x80 | (cu & 0x3F)).to_byte())
      i += 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s.code_unit_at(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        let cp = 0x10000 + (((cu - 0xD800) << 10) | (lo - 0xDC00))
        buf.push((0xF0 | (cp >> 18)).to_byte())
        buf.push((0x80 | ((cp >> 12) & 0x3F)).to_byte())
        buf.push((0x80 | ((cp >> 6) & 0x3F)).to_byte())
        buf.push((0x80 | (cp & 0x3F)).to_byte())
        i += 2
      } else {
        buf.push((0xE0 | (cu >> 12)).to_byte())
        buf.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
        buf.push((0x80 | (cu & 0x3F)).to_byte())
        i += 1
      }
    } else {
      buf.push((0xE0 | (cu >> 12)).to_byte())
      buf.push((0x80 | ((cu >> 6) & 0x3F)).to_byte())
      buf.push((0x80 | (cu & 0x3F)).to_byte())
      i += 1
    }
  }
  Bytes::from_array(buf)
}

///|
/// Decodes UTF-8 bytes from `data[start..start + byte_len)` into a MoonBit `String`.
fn utf8_slice_to_string(
  data : Bytes,
  start : Int,
  byte_len : Int,
) -> Result[String, IdbError] {
  if start < 0 || byte_len < 0 || start + byte_len > data.length() {
    return Err(CorruptBackup("utf8 slice out of bounds"))
  }
  let end = start + byte_len
  let sb = StringBuilder(capacity=byte_len)
  let mut i = start
  while i < end {
    let b0 = data[i].to_int() & 0xFF
    if b0 < 0x80 {
      sb.write_char(b0.unsafe_to_char())
      i += 1
    } else if (b0 & 0xE0) == 0xC0 {
      if i + 1 >= end {
        return Err(CorruptBackup("truncated 2-byte utf8 sequence"))
      }
      let b1 = data[i + 1].to_int() & 0xFF
      if (b1 & 0xC0) != 0x80 {
        return Err(CorruptBackup("invalid utf8 continuation byte"))
      }
      let cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
      if cp < 0x80 {
        return Err(CorruptBackup("overlong 2-byte utf8 sequence"))
      }
      sb.write_char(cp.unsafe_to_char())
      i += 2
    } else if (b0 & 0xF0) == 0xE0 {
      if i + 2 >= end {
        return Err(CorruptBackup("truncated 3-byte utf8 sequence"))
      }
      let b1 = data[i + 1].to_int() & 0xFF
      let b2 = data[i + 2].to_int() & 0xFF
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 {
        return Err(CorruptBackup("invalid utf8 continuation byte"))
      }
      let cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
      if cp < 0x800 {
        return Err(CorruptBackup("overlong 3-byte utf8 sequence"))
      }
      sb.write_char(cp.unsafe_to_char())
      i += 3
    } else if (b0 & 0xF8) == 0xF0 {
      if i + 3 >= end {
        return Err(CorruptBackup("truncated 4-byte utf8 sequence"))
      }
      let b1 = data[i + 1].to_int() & 0xFF
      let b2 = data[i + 2].to_int() & 0xFF
      let b3 = data[i + 3].to_int() & 0xFF
      if (b1 & 0xC0) != 0x80 || (b2 & 0xC0) != 0x80 || (b3 & 0xC0) != 0x80 {
        return Err(CorruptBackup("invalid utf8 continuation byte"))
      }
      let cp = ((b0 & 0x07) << 18) |
        ((b1 & 0x3F) << 12) |
        ((b2 & 0x3F) << 6) |
        (b3 & 0x3F)
      if cp < 0x10000 || cp > 0x10FFFF {
        return Err(CorruptBackup("invalid 4-byte utf8 codepoint"))
      }
      sb.write_char(cp.unsafe_to_char())
      i += 4
    } else {
      return Err(CorruptBackup("invalid utf8 lead byte"))
    }
  }
  Ok(sb.to_string())
}

///|
/// Computes the FIPS 180-4 SHA-256 digest of the UTF-8 encoding of `s`.
pub fn sha256_string(s : String) -> String {
  sha256_bytes(string_to_utf8_bytes(s))
}

// ============================================================================
// Canonical JSON & Range Digest Formatting
// ============================================================================

///|
/// Deterministic canonical JSON stringifier sorting all object keys with
/// `idb_lexical_compare` so checksums match identically across all targets.
pub fn canonical_json_string(j : Json) -> String {
  let sb = StringBuilder()
  write_canonical_json(sb, j)
  sb.to_string()
}

///|
fn write_canonical_json(sb : StringBuilder, j : Json) -> Unit {
  match j {
    Null => sb.write_string("null")
    True => sb.write_string("true")
    False => sb.write_string("false")
    Number(_) => sb.write_string(j.stringify())
    String(_) => sb.write_string(j.stringify())
    Array(xs) => {
      sb.write_char('[')
      for i = 0; i < xs.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_canonical_json(sb, xs[i])
      }
      sb.write_char(']')
    }
    Object(map) => {
      let keys : Array[String] = []
      for k, _ in map {
        keys.push(k)
      }
      keys.sort_by(fn(a, b) { idb_lexical_compare(a, b) })
      sb.write_char('{')
      for i = 0; i < keys.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let k = keys[i]
        sb.write_string(Json::string(k).stringify())
        sb.write_char(':')
        match map.get(k) {
          Some(v) => write_canonical_json(sb, v)
          None => sb.write_string("null")
        }
      }
      sb.write_char('}')
    }
  }
}

///|
/// Canonical textual representation of an `IdbKey` for digests and transcripts.
pub fn canonical_key_string(key : IdbKey) -> String {
  let sb = StringBuilder()
  write_canonical_key(sb, key)
  sb.to_string()
}

///|
fn write_canonical_key(sb : StringBuilder, key : IdbKey) -> Unit {
  match key {
    IntKey(n) => {
      sb.write_string("I:")
      sb.write_string(n.to_string())
    }
    BytesKey(b) => {
      sb.write_string("B:")
      sb.write_string(b.length().to_string())
      sb.write_char(':')
      for i = 0; i < b.length(); i = i + 1 {
        let v = b[i].to_int() & 0xFF
        sb.write_string(sha256_hex_digits[(v >> 4) & 0xF])
        sb.write_string(sha256_hex_digits[v & 0xF])
      }
    }
    StringKey(s) => {
      sb.write_string("S:")
      sb.write_string(s.length().to_string())
      sb.write_char(':')
      sb.write_string(s)
    }
    CompositeKey(xs) => {
      sb.write_string("C[")
      for i = 0; i < xs.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_canonical_key(sb, xs[i])
      }
      sb.write_char(']')
    }
  }
}

///|
fn direction_tag(dir : CursorDirection) -> String {
  match dir {
    Next => "next"
    NextUnique => "nextunique"
    Prev => "prev"
    PrevUnique => "prevunique"
  }
}

///|
/// Computes a deterministic SHA-256 scope digest for a `RangeQuery` so
/// `CursorContinuation` tokens strictly bind to `(db, store, index, range, direction)`.
pub fn range_query_digest(
  db_name : String,
  store : String,
  index : String?,
  range : KeyRange,
  direction : CursorDirection,
) -> String {
  let sb = StringBuilder()
  sb.write_string("db=")
  sb.write_string(db_name.length().to_string())
  sb.write_char(':')
  sb.write_string(db_name)
  sb.write_string(";st=")
  sb.write_string(store.length().to_string())
  sb.write_char(':')
  sb.write_string(store)
  sb.write_string(";idx=")
  match index {
    None => sb.write_string("none")
    Some(ix) => {
      sb.write_string("some:")
      sb.write_string(ix.length().to_string())
      sb.write_char(':')
      sb.write_string(ix)
    }
  }
  sb.write_string(";dir=")
  sb.write_string(direction_tag(direction))
  sb.write_string(";rng=")
  match range {
    Unbounded => sb.write_string("unbounded")
    Only(k) => {
      sb.write_string("only(")
      write_canonical_key(sb, k)
      sb.write_char(')')
    }
    LowerBound(k, open~) => {
      sb.write_string(if open { "lo_open(" } else { "lo_closed(" })
      write_canonical_key(sb, k)
      sb.write_char(')')
    }
    UpperBound(k, open~) => {
      sb.write_string(if open { "hi_open(" } else { "hi_closed(" })
      write_canonical_key(sb, k)
      sb.write_char(')')
    }
    Bound(lo, hi, lower_open~, upper_open~) => {
      sb.write_string("bound(")
      sb.write_string(if lower_open { "1," } else { "0," })
      write_canonical_key(sb, lo)
      sb.write_char(',')
      sb.write_string(if upper_open { "1," } else { "0," })
      write_canonical_key(sb, hi)
      sb.write_char(')')
    }
  }
  sha256_string(sb.to_string())
}

// ============================================================================
// Growable Binary Buffer & Canonical Versioned Backup Codec (`SWB2-029`)
// ============================================================================

///|
priv struct ByteWriter {
  mut buf : FixedArray[Byte]
  mut len : Int
}

///|
fn ByteWriter::new(cap : Int) -> ByteWriter {
  let c = if cap < 64 { 64 } else { cap }
  { buf: FixedArray::make(c, b'\x00'), len: 0 }
}

///|
fn ByteWriter::ensure(self : ByteWriter, extra : Int) -> Unit {
  let needed = self.len + extra
  if needed <= self.buf.length() {
    return
  }
  let mut new_cap = self.buf.length() * 2
  while new_cap < needed {
    new_cap = new_cap * 2
  }
  let next = FixedArray::make(new_cap, b'\x00')
  for i = 0; i < self.len; i = i + 1 {
    next[i] = self.buf[i]
  }
  self.buf = next
}

///|
fn ByteWriter::push_byte(self : ByteWriter, b : Byte) -> Unit {
  self.ensure(1)
  self.buf[self.len] = b
  self.len += 1
}

///|
fn ByteWriter::push_u32be(self : ByteWriter, n : Int) -> Unit {
  self.ensure(4)
  self.buf[self.len] = ((n >> 24) & 0xFF).to_byte()
  self.buf[self.len + 1] = ((n >> 16) & 0xFF).to_byte()
  self.buf[self.len + 2] = ((n >> 8) & 0xFF).to_byte()
  self.buf[self.len + 3] = (n & 0xFF).to_byte()
  self.len += 4
}

///|
fn ByteWriter::push_bytes(self : ByteWriter, b : Bytes) -> Unit {
  let n = b.length()
  if n == 0 {
    return
  }
  self.ensure(n)
  for i = 0; i < n; i = i + 1 {
    self.buf[self.len + i] = b[i]
  }
  self.len += n
}

///|
fn ByteWriter::push_len_bytes(self : ByteWriter, b : Bytes) -> Unit {
  self.push_u32be(b.length())
  self.push_bytes(b)
}

///|
fn ByteWriter::push_len_str(self : ByteWriter, s : String) -> Unit {
  self.push_len_bytes(string_to_utf8_bytes(s))
}

///|
fn ByteWriter::to_bytes(self : ByteWriter) -> Bytes {
  let n = self.len
  let src = self.buf
  Bytes::makei(n, fn(i) { src[i] })
}

///|
priv struct ByteReader {
  data : Bytes
  mut pos : Int
}

///|
fn ByteReader::new(data : Bytes, start : Int) -> ByteReader {
  { data, pos: start }
}

///|
fn ByteReader::remaining(self : ByteReader) -> Int {
  self.data.length() - self.pos
}

///|
fn ByteReader::read_byte(self : ByteReader) -> Result[Int, IdbError] {
  if self.pos >= self.data.length() {
    return Err(CorruptBackup("unexpected end of backup stream"))
  }
  let b = self.data[self.pos].to_int() & 0xFF
  self.pos += 1
  Ok(b)
}

///|
fn ByteReader::read_u32be(self : ByteReader) -> Result[Int, IdbError] {
  if self.pos + 4 > self.data.length() {
    return Err(CorruptBackup("truncated u32 in backup stream"))
  }
  let b0 = self.data[self.pos].to_int() & 0xFF
  let b1 = self.data[self.pos + 1].to_int() & 0xFF
  let b2 = self.data[self.pos + 2].to_int() & 0xFF
  let b3 = self.data[self.pos + 3].to_int() & 0xFF
  self.pos += 4
  Ok((b0 << 24) | (b1 << 16) | (b2 << 8) | b3)
}

///|
fn ByteReader::read_nonneg_len(self : ByteReader) -> Result[Int, IdbError] {
  match self.read_u32be() {
    Err(e) => Err(e)
    Ok(n) =>
      if n < 0 || n > self.remaining() {
        Err(CorruptBackup("invalid or truncated length field in backup"))
      } else {
        Ok(n)
      }
  }
}

///|
fn ByteReader::read_bytes(self : ByteReader, len : Int) -> Result[Bytes, IdbError] {
  if len < 0 || self.pos + len > self.data.length() {
    return Err(CorruptBackup("truncated bytes in backup stream"))
  }
  let start = self.pos
  let src = self.data
  self.pos += len
  Ok(Bytes::makei(len, fn(i) { src[start + i] }))
}

///|
fn ByteReader::read_len_str(self : ByteReader) -> Result[String, IdbError] {
  match self.read_nonneg_len() {
    Err(e) => Err(e)
    Ok(len) => {
      let start = self.pos
      self.pos += len
      utf8_slice_to_string(self.data, start, len)
    }
  }
}

///|
fn write_backup_key(w : ByteWriter, key : IdbKey) -> Unit {
  match key {
    IntKey(n) => {
      w.push_byte(b'\x01')
      w.push_u32be(n)
    }
    BytesKey(b) => {
      w.push_byte(b'\x02')
      w.push_len_bytes(b)
    }
    StringKey(s) => {
      w.push_byte(b'\x03')
      w.push_len_str(s)
    }
    CompositeKey(xs) => {
      w.push_byte(b'\x04')
      w.push_u32be(xs.length())
      for item in xs {
        write_backup_key(w, item)
      }
    }
  }
}

///|
fn read_backup_key(r : ByteReader, depth : Int) -> Result[IdbKey, IdbError] {
  if depth > 16 {
    return Err(CorruptBackup("composite key nesting depth exceeded"))
  }
  match r.read_byte() {
    Err(e) => Err(e)
    Ok(1) =>
      match r.read_u32be() {
        Ok(n) => Ok(IntKey(n))
        Err(e) => Err(e)
      }
    Ok(2) =>
      match r.read_nonneg_len() {
        Err(e) => Err(e)
        Ok(n) =>
          match r.read_bytes(n) {
            Ok(b) => Ok(BytesKey(b))
            Err(e) => Err(e)
          }
      }
    Ok(3) =>
      match r.read_len_str() {
        Ok(s) => Ok(StringKey(s))
        Err(e) => Err(e)
      }
    Ok(4) =>
      match r.read_nonneg_len() {
        Err(e) => Err(e)
        Ok(count) => {
          if count > 256 {
            return Err(CorruptBackup("composite key element count exceeded"))
          }
          let items : Array[IdbKey] = []
          for i = 0; i < count; i = i + 1 {
            match read_backup_key(r, depth + 1) {
              Ok(k) => items.push(k)
              Err(e) => return Err(e)
            }
          }
          Ok(CompositeKey(items))
        }
      }
    Ok(_) => Err(CorruptBackup("unknown key tag in backup"))
  }
}

///|
fn write_backup_value(w : ByteWriter, val : IdbValue) -> Unit {
  match val {
    JsonVal(j) => {
      w.push_byte(b'\x01')
      w.push_len_str(canonical_json_string(j))
    }
    TextVal(s) => {
      w.push_byte(b'\x02')
      w.push_len_str(s)
    }
    BytesVal(b) => {
      w.push_byte(b'\x03')
      w.push_len_bytes(b)
    }
    BlobVal(mime~, data~) => {
      w.push_byte(b'\x04')
      w.push_len_str(mime)
      w.push_len_bytes(data)
    }
    PendingBlobRef(mime~, ..) => {
      w.push_byte(b'\x04')
      w.push_len_str(mime)
      w.push_len_bytes(Bytes::from_array([]))
    }
  }
}

///|
fn utf8_encoded_len(s : String) -> Int {
  let len = s.length()
  let mut total = 0
  let mut i = 0
  while i < len {
    let cu = s.code_unit_at(i).to_int()
    if cu < 0x80 {
      total += 1
      i += 1
    } else if cu < 0x800 {
      total += 2
      i += 1
    } else if cu >= 0xD800 && cu <= 0xDBFF && i + 1 < len {
      let lo = s.code_unit_at(i + 1).to_int()
      if lo >= 0xDC00 && lo <= 0xDFFF {
        total += 4
        i += 2
      } else {
        total += 3
        i += 1
      }
    } else {
      total += 3
      i += 1
    }
  }
  total
}

///|
fn backup_key_encoded_len(key : IdbKey) -> Int64 {
  match key {
    IntKey(_) => 5L
    BytesKey(b) => 5L + b.length().to_int64()
    StringKey(s) => 5L + utf8_encoded_len(s).to_int64()
    CompositeKey(xs) => {
      let mut total : Int64 = 5L
      for item in xs {
        total = total + backup_key_encoded_len(item)
      }
      total
    }
  }
}

///|
fn backup_value_encoded_len(val : IdbValue) -> Result[Int64, IdbError] {
  match val {
    JsonVal(j) => Ok(5L + utf8_encoded_len(canonical_json_string(j)).to_int64())
    TextVal(s) => Ok(5L + utf8_encoded_len(s).to_int64())
    BytesVal(b) => Ok(5L + b.length().to_int64())
    BlobVal(mime~, data~) =>
      Ok(9L + utf8_encoded_len(mime).to_int64() + data.length().to_int64())
    PendingBlobRef(..) =>
      Err(CorruptBackup("cannot export unmaterialized PendingBlobRef"))
  }
}

///|
fn legacy_backup_v1_key_rank(key : IdbKey) -> Int {
  match key {
    IntKey(_) => 0
    BytesKey(_) => 1
    StringKey(_) => 2
    CompositeKey(_) => 3
  }
}

///|
/// Backward-compatible v1 key comparator (`Int < Bytes < String < Composite`)
/// accepted ONLY by `decode_and_verify_backup` so existing v1 backups exported
/// prior to W3C string-before-binary ordering continue to decode cleanly.
fn legacy_backup_v1_key_compare(a : IdbKey, b : IdbKey) -> Int {
  let ra = legacy_backup_v1_key_rank(a)
  let rb = legacy_backup_v1_key_rank(b)
  if ra < rb {
    return -1
  }
  if ra > rb {
    return 1
  }
  match (a, b) {
    (IntKey(x), IntKey(y)) => if x < y { -1 } else if x > y { 1 } else { 0 }
    (BytesKey(x), BytesKey(y)) => idb_bytes_compare(x, y)
    (StringKey(x), StringKey(y)) => idb_lexical_compare(x, y)
    (CompositeKey(xs), CompositeKey(ys)) => {
      let min_len = if xs.length() < ys.length() {
        xs.length()
      } else {
        ys.length()
      }
      for i = 0; i < min_len; i = i + 1 {
        let c = legacy_backup_v1_key_compare(xs[i], ys[i])
        if c != 0 {
          return c
        }
      }
      if xs.length() < ys.length() {
        -1
      } else if xs.length() > ys.length() {
        1
      } else {
        0
      }
    }
    _ => 0
  }
}

///|
fn read_backup_value(r : ByteReader) -> Result[IdbValue, IdbError] {
  match r.read_byte() {
    Err(e) => Err(e)
    Ok(1) =>
      match r.read_len_str() {
        Err(e) => Err(e)
        Ok(raw_json) => {
          let parsed : Json? = try Some(@json.parse(raw_json)) catch {
            _ => None
          }
          match parsed {
            Some(j) => Ok(JsonVal(j))
            None => Err(CorruptBackup("invalid json value in backup"))
          }
        }
      }
    Ok(2) =>
      match r.read_len_str() {
        Ok(s) => Ok(TextVal(s))
        Err(e) => Err(e)
      }
    Ok(3) =>
      match r.read_nonneg_len() {
        Err(e) => Err(e)
        Ok(n) =>
          match r.read_bytes(n) {
            Ok(b) => Ok(BytesVal(b))
            Err(e) => Err(e)
          }
      }
    Ok(4) =>
      match r.read_len_str() {
        Err(e) => Err(e)
        Ok(mime) =>
          match r.read_nonneg_len() {
            Err(e) => Err(e)
            Ok(n) =>
              match r.read_bytes(n) {
                Ok(data) => Ok(BlobVal(mime~, data~))
                Err(e) => Err(e)
              }
          }
      }
    Ok(_) => Err(CorruptBackup("unknown value tag in backup"))
  }
}

///|
/// Canonicalizes store order (`idb_lexical_compare`) and record order
/// (`idb_key_compare`) and encodes a versioned v1 backup with SHA-256 header
/// (`SWB2-029`).
pub fn encode_backup_envelope(
  db_name : String,
  schema_version : Int,
  revision : RevisionToken,
  stores : Array[BackupStoreSnapshot],
) -> BackupExportOutcome {
  let sorted_stores : Array[BackupStoreSnapshot] = []
  let mut est_bytes = 256
  for st in stores {
    let sorted_recs : Array[BackupRecord] = []
    for rec in st.records {
      sorted_recs.push(rec)
      est_bytes += idb_value_byte_len(rec.value) + 32
    }
    sorted_recs.sort_by(fn(a, b) { idb_key_compare(a.key, b.key) })
    sorted_stores.push({ name: st.name, records: sorted_recs })
  }
  sorted_stores.sort_by(fn(a, b) { idb_lexical_compare(a.name, b.name) })

  // Encode canonical payload body first so SHA-256 covers exact payload bytes
  let payload_w = ByteWriter::new(est_bytes)
  payload_w.push_len_str(db_name)
  payload_w.push_u32be(schema_version)
  payload_w.push_u32be(revision.epoch)
  payload_w.push_u32be(revision.revision)
  payload_w.push_u32be(sorted_stores.length())
  for st in sorted_stores {
    payload_w.push_len_str(st.name)
    payload_w.push_u32be(st.records.length())
    for rec in st.records {
      write_backup_key(payload_w, rec.key)
      write_backup_value(payload_w, rec.value)
    }
  }
  let payload_bytes = payload_w.to_bytes()
  let digest = sha256_bytes(payload_bytes)

  // Framed output: "SLNBK" (5) + format_version (4) + sha256_hex (64) + payload
  let frame_w = ByteWriter::new(73 + payload_bytes.length())
  frame_w.push_byte(b'S')
  frame_w.push_byte(b'L')
  frame_w.push_byte(b'N')
  frame_w.push_byte(b'B')
  frame_w.push_byte(b'K')
  frame_w.push_u32be(backup_format_version)
  frame_w.push_bytes(string_to_utf8_bytes(digest))
  frame_w.push_bytes(payload_bytes)
  let encoded = frame_w.to_bytes()
  let envelope : BackupEnvelope = {
    format_version: backup_format_version,
    db_name,
    schema_version,
    revision,
    stores: sorted_stores,
    payload_sha256: digest,
  }
  { envelope, encoded, sha256: digest }
}

///|
/// Canonicalizes and encodes a versioned v1 backup while enforcing the exact
/// import byte ceiling (`max_bytes`, default 64 MiB) and record count ceiling
/// (`max_records`) BEFORE allocating the full output buffer or reporting
/// export success (`SWB2-029`). Returns typed `QuotaExceeded` on capacity overflow.
pub fn encode_backup_envelope_bounded(
  db_name : String,
  schema_version : Int,
  revision : RevisionToken,
  stores : Array[BackupStoreSnapshot],
  max_bytes? : Int = default_max_backup_bytes,
  max_records? : Int = default_max_backup_records,
) -> Result[BackupExportOutcome, IdbError] {
  let max_bytes_i64 = max_bytes.to_int64()
  // Framed header (73) + db_name length-prefixed + schema_version(4) + epoch(4) + revision(4) + store_count(4)
  let mut total_bytes : Int64 = 73L +
    4L +
    utf8_encoded_len(db_name).to_int64() +
    16L
  let mut total_records = 0
  if total_bytes > max_bytes_i64 {
    return Err(
      QuotaExceeded(
        "backup export exceeds maximum byte limit (" +
        total_bytes.to_string() +
        " > " +
        max_bytes.to_string() +
        ")",
      ),
    )
  }
  for st in stores {
    total_bytes = total_bytes + 4L + utf8_encoded_len(st.name).to_int64() + 4L
    if total_bytes > max_bytes_i64 {
      return Err(
        QuotaExceeded(
          "backup export exceeds maximum byte limit (" +
          total_bytes.to_string() +
          " > " +
          max_bytes.to_string() +
          ")",
        ),
      )
    }
    for rec in st.records {
      total_records += 1
      if total_records > max_records {
        return Err(
          QuotaExceeded(
            "backup export exceeds maximum record count (" +
            total_records.to_string() +
            " > " +
            max_records.to_string() +
            ")",
          ),
        )
      }
      let vlen = match backup_value_encoded_len(rec.value) {
        Err(e) => return Err(e)
        Ok(n) => n
      }
      total_bytes = total_bytes + backup_key_encoded_len(rec.key) + vlen
      if total_bytes > max_bytes_i64 {
        return Err(
          QuotaExceeded(
            "backup export exceeds maximum byte limit (" +
            total_bytes.to_string() +
            " > " +
            max_bytes.to_string() +
            ")",
          ),
        )
      }
    }
  }
  let exported = encode_backup_envelope(db_name, schema_version, revision, stores)
  if exported.encoded.length() > max_bytes {
    return Err(
      QuotaExceeded(
        "backup export exceeds maximum byte limit (" +
        exported.encoded.length().to_string() +
        " > " +
        max_bytes.to_string() +
        ")",
      ),
    )
  }
  Ok(exported)
}

///|
/// Strictly decodes and validates a binary backup BEFORE opening any restore
/// transaction (`SWB2-029`):
/// 1. Enforces byte bound (`max_bytes`) and magic header `"SLNBK"`.
/// 2. Checks format version -> `UnsupportedBackupVersion(v)` if unsupported.
/// 3. Verifies pure MoonBit SHA-256 digest over payload -> `CorruptBackup` on mismatch.
/// 4. Parses canonical stores/records, rejecting unsorted or duplicate store names
///    or primary keys, record count overruns, and trailing bytes.
pub fn decode_and_verify_backup(
  raw : Bytes,
  max_bytes? : Int = default_max_backup_bytes,
  max_records? : Int = default_max_backup_records,
) -> Result[BackupEnvelope, IdbError] {
  if raw.length() > max_bytes {
    return Err(CorruptBackup("backup exceeds maximum allowed bytes"))
  }
  if raw.length() < 73 {
    return Err(CorruptBackup("backup shorter than required header"))
  }
  if raw[0] != b'S' ||
    raw[1] != b'L' ||
    raw[2] != b'N' ||
    raw[3] != b'B' ||
    raw[4] != b'K' {
    return Err(CorruptBackup("invalid backup magic header"))
  }
  let hdr_r = ByteReader::new(raw, 5)
  let version = match hdr_r.read_u32be() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if version != backup_format_version {
    return Err(UnsupportedBackupVersion(version))
  }
  let declared_hex = match utf8_slice_to_string(raw, 9, 64) {
    Ok(s) => s
    Err(_) => return Err(CorruptBackup("invalid sha256 header encoding"))
  }
  let computed_hex = sha256_bytes_range(raw, 73, raw.length())
  if declared_hex != computed_hex {
    return Err(
      CorruptBackup(
        "sha256 mismatch: expected " + declared_hex + ", got " + computed_hex,
      ),
    )
  }
  let r = ByteReader::new(raw, 73)
  let db_name = match r.read_len_str() {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if db_name.length() == 0 {
    return Err(CorruptBackup("empty db_name in backup"))
  }
  let schema_version = match r.read_u32be() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if schema_version < 1 {
    return Err(CorruptBackup("invalid schema_version in backup"))
  }
  let epoch = match r.read_u32be() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let revision = match r.read_u32be() {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if epoch < 1 || revision < 0 {
    return Err(CorruptBackup("invalid revision token in backup"))
  }
  let store_count = match r.read_nonneg_len() {
    Ok(c) => c
    Err(e) => return Err(e)
  }
  if store_count > 1024 {
    return Err(CorruptBackup("store count exceeds limit"))
  }
  let stores : Array[BackupStoreSnapshot] = []
  let mut total_records = 0
  let mut prev_store_name : String? = None
  for s_idx = 0; s_idx < store_count; s_idx = s_idx + 1 {
    let sname = match r.read_len_str() {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    if sname.length() == 0 || sname == meta_store_name {
      return Err(CorruptBackup("invalid store name in backup: " + sname))
    }
    match prev_store_name {
      Some(prev) =>
        if idb_lexical_compare(prev, sname) >= 0 {
          return Err(CorruptBackup("stores not strictly canonically ordered"))
        }
      None => ()
    }
    prev_store_name = Some(sname)
    let rec_count = match r.read_nonneg_len() {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    if total_records + rec_count > max_records {
      return Err(CorruptBackup("backup record count exceeds maximum limit"))
    }
    total_records += rec_count
    let records : Array[BackupRecord] = []
    let mut prev_key : IdbKey? = None
    let mut asc_w3c = true
    let mut asc_legacy = true
    for r_idx = 0; r_idx < rec_count; r_idx = r_idx + 1 {
      let key = match read_backup_key(r, 0) {
        Ok(k) => k
        Err(e) => return Err(e)
      }
      match prev_key {
        Some(pk) => {
          if idb_key_compare(pk, key) >= 0 {
            asc_w3c = false
          }
          if legacy_backup_v1_key_compare(pk, key) >= 0 {
            asc_legacy = false
          }
          if !asc_w3c && !asc_legacy {
            return Err(
              CorruptBackup("duplicate or unsorted primary key in store " + sname),
            )
          }
        }
        None => ()
      }
      prev_key = Some(key)
      let value = match read_backup_value(r) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      records.push({ key, value })
    }
    stores.push({ name: sname, records })
  }
  if r.remaining() != 0 {
    return Err(CorruptBackup("trailing bytes after canonical backup payload"))
  }
  Ok({
    format_version: version,
    db_name,
    schema_version,
    revision: { epoch, revision },
    stores,
    payload_sha256: computed_hex,
  })
}
