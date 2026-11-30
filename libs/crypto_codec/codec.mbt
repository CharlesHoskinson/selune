///|
/// Strict canonical binary codec (`SCR-008`, `SCR-017`).
///
/// Guarantees:
/// - Bijective round-trip: if `decode_canonical(b, c)` returns `v`, then
///   `encode_canonical(v, c) == b` byte-for-byte.
/// - Minimal unsigned varint / length encoding (rejects non-minimal lengths
///   with `NonMinimalLength`).
/// - Fixed-width explicit integers (no floating-point ambiguity).
/// - Strict RFC 3629 UTF-8 text and map/record keys.
/// - Strictly ascending unique keys in UTF-8 / unsigned-byte lexicographical
///   order (rejects duplicates and out-of-order keys with `InvalidFieldOrder`).
/// - Strict `ResourceCeiling` enforcement (`max_bytes`, `max_items`, `max_depth`)
///   BEFORE container/buffer allocation.
/// - Zero trailing bytes (rejects surplus bytes with `TrailingBytes`).

///|
pub const TAG_NULL : Byte = b'\x00'

///|
pub const TAG_BOOL : Byte = b'\x01'

///|
pub const TAG_U8 : Byte = b'\x02'

///|
pub const TAG_U16 : Byte = b'\x03'

///|
pub const TAG_U32 : Byte = b'\x04'

///|
pub const TAG_U64 : Byte = b'\x05'

///|
pub const TAG_I32 : Byte = b'\x06'

///|
pub const TAG_I64 : Byte = b'\x07'

///|
pub const TAG_UVARINT : Byte = b'\x08'

///|
pub const TAG_BYTES : Byte = b'\x10'

///|
pub const TAG_TEXT : Byte = b'\x11'

///|
pub const TAG_ARRAY : Byte = b'\x20'

///|
pub const TAG_MAP : Byte = b'\x21'

///|
pub const TAG_RECORD : Byte = b'\x22'

///|
pub const TAG_BYTES_MAP : Byte = b'\x23'

///|
#derive(Eq, Debug)
pub(all) enum CanonicalValue {
  Null
  Bool(Bool)
  U8(Byte)
  U16(UInt16)
  U32(UInt32)
  U64(UInt64)
  I32(Int32)
  I64(Int64)
  UVarint(UInt64)
  Bytes(Bytes)
  Text(String)
  Array(Array[CanonicalValue])
  Map(Array[(String, CanonicalValue)])
  Record(Array[(String, CanonicalValue)])
  BytesMap(Array[(Bytes, CanonicalValue)])
}

///|
/// Deterministic merge sort over `(key_bytes, payload)` pairs by unsigned
/// lexicographical byte order.
fn[V] merge_sort_keyed(items : Array[(Bytes, V)]) -> Array[(Bytes, V)] {
  let n = items.length()
  if n <= 1 {
    let copy : Array[(Bytes, V)] = Array(capacity=n)
    for item in items {
      copy.push(item)
    }
    return copy
  }
  let mid = n / 2
  let left_in : Array[(Bytes, V)] = Array(capacity=mid)
  let right_in : Array[(Bytes, V)] = Array(capacity=n - mid)
  for i = 0; i < mid; i = i + 1 {
    left_in.push(items[i])
  }
  for i = mid; i < n; i = i + 1 {
    right_in.push(items[i])
  }
  let left = merge_sort_keyed(left_in)
  let right = merge_sort_keyed(right_in)
  let merged : Array[(Bytes, V)] = Array(capacity=n)
  let mut li = 0
  let mut ri = 0
  while li < left.length() && ri < right.length() {
    if compare_bytes_lex(left[li].0, right[ri].0) <= 0 {
      merged.push(left[li])
      li = li + 1
    } else {
      merged.push(right[ri])
      ri = ri + 1
    }
  }
  while li < left.length() {
    merged.push(left[li])
    li = li + 1
  }
  while ri < right.length() {
    merged.push(right[ri])
    ri = ri + 1
  }
  merged
}

///|
fn sort_unique_string_entries(
  entries : Array[(String, CanonicalValue)],
) -> Array[(String, CanonicalValue)] raise CodecError {
  let keyed : Array[(Bytes, (String, CanonicalValue))] = Array(
    capacity=entries.length(),
  )
  for entry in entries {
    let kb = utf8_encode_strict(entry.0)
    keyed.push((kb, entry))
  }
  let sorted = merge_sort_keyed(keyed)
  let out : Array[(String, CanonicalValue)] = Array(capacity=sorted.length())
  for i = 0; i < sorted.length(); i = i + 1 {
    if i > 0 && compare_bytes_lex(sorted[i - 1].0, sorted[i].0) == 0 {
      raise CodecError::invalid_field_order(
        i, "duplicate map/record key in canonical constructor",
      )
    }
    out.push(sorted[i].1)
  }
  out
}

///|
/// Build a canonically sorted `Map`, rejecting duplicate keys with
/// `InvalidFieldOrder` and invalid UTF-16 surrogates with `InvalidEncoding`.
pub fn CanonicalValue::map_sorted(
  entries : Array[(String, CanonicalValue)],
) -> CanonicalValue raise CodecError {
  Map(sort_unique_string_entries(entries))
}

///|
/// Build a canonically sorted `Record`, rejecting duplicate field names with
/// `InvalidFieldOrder` and invalid UTF-16 surrogates with `InvalidEncoding`.
pub fn CanonicalValue::record_sorted(
  fields : Array[(String, CanonicalValue)],
) -> CanonicalValue raise CodecError {
  Record(sort_unique_string_entries(fields))
}

///|
/// Build a canonically sorted `BytesMap`, rejecting duplicate byte keys with
/// `InvalidFieldOrder`.
pub fn CanonicalValue::bytes_map_sorted(
  entries : Array[(Bytes, CanonicalValue)],
) -> CanonicalValue raise CodecError {
  let sorted = merge_sort_keyed(entries)
  for i = 1; i < sorted.length(); i = i + 1 {
    if compare_bytes_lex(sorted[i - 1].0, sorted[i].0) == 0 {
      raise CodecError::invalid_field_order(
        i, "duplicate bytes map key in canonical constructor",
      )
    }
  }
  BytesMap(sorted)
}

///|
/// Low-level bounded canonical binary writer enforcing `ResourceCeiling`.
pub struct CanonicalWriter {
  priv ceiling : @ct.ResourceCeiling
  priv buf : Array[Byte]
  priv mut total_items : Int32
}

///|
pub fn CanonicalWriter::new(
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> CanonicalWriter {
  { ceiling, buf: [], total_items: 0, }
}

///|
pub fn CanonicalWriter::length(self : CanonicalWriter) -> Int32 {
  self.buf.length()
}

///|
pub fn CanonicalWriter::to_bytes(self : CanonicalWriter) -> Bytes {
  Bytes::from_array(self.buf)
}

///|
fn CanonicalWriter::ensure_can_write(
  self : CanonicalWriter,
  add : Int32,
) -> Unit raise CodecError {
  if self.ceiling.max_bytes < 0 ||
    add < 0 ||
    add > self.ceiling.max_bytes - self.buf.length() {
    raise CodecError::size_limit_exceeded(
      self.buf.length(),
      "encoded output exceeds max_bytes ceiling",
    )
  }
}

///|
pub fn CanonicalWriter::charge_items(
  self : CanonicalWriter,
  count : Int32,
) -> Unit raise CodecError {
  if self.ceiling.max_items < 0 ||
    count < 0 ||
    count > self.ceiling.max_items - self.total_items {
    raise CodecError::size_limit_exceeded(
      self.buf.length(),
      "item count exceeds max_items ceiling",
    )
  }
  self.total_items = self.total_items + count
}

///|
pub fn CanonicalWriter::write_byte(
  self : CanonicalWriter,
  b : Byte,
) -> Unit raise CodecError {
  self.ensure_can_write(1)
  self.buf.push(b)
}

///|
pub fn CanonicalWriter::write_raw_bytes(
  self : CanonicalWriter,
  src : Bytes,
) -> Unit raise CodecError {
  let n = src.length()
  self.ensure_can_write(n)
  for i = 0; i < n; i = i + 1 {
    self.buf.push(src[i])
  }
}

///|
pub fn CanonicalWriter::write_bool(
  self : CanonicalWriter,
  v : Bool,
) -> Unit raise CodecError {
  self.write_byte(if v { b'\x01' } else { b'\x00' })
}

///|
pub fn CanonicalWriter::write_u8(
  self : CanonicalWriter,
  v : Byte,
) -> Unit raise CodecError {
  self.write_byte(v)
}

///|
pub fn CanonicalWriter::write_u16_be(
  self : CanonicalWriter,
  v : UInt16,
) -> Unit raise CodecError {
  self.ensure_can_write(2)
  let n = v.to_int()
  self.buf.push(((n >> 8) & 0xFF).to_byte())
  self.buf.push((n & 0xFF).to_byte())
}

///|
pub fn CanonicalWriter::write_u32_be(
  self : CanonicalWriter,
  v : UInt32,
) -> Unit raise CodecError {
  self.ensure_can_write(4)
  self.buf.push(((v >> 24) & 0xFFU).to_byte())
  self.buf.push(((v >> 16) & 0xFFU).to_byte())
  self.buf.push(((v >> 8) & 0xFFU).to_byte())
  self.buf.push((v & 0xFFU).to_byte())
}

///|
pub fn CanonicalWriter::write_u64_be(
  self : CanonicalWriter,
  v : UInt64,
) -> Unit raise CodecError {
  self.ensure_can_write(8)
  self.buf.push(((v >> 56) & 0xFFUL).to_byte())
  self.buf.push(((v >> 48) & 0xFFUL).to_byte())
  self.buf.push(((v >> 40) & 0xFFUL).to_byte())
  self.buf.push(((v >> 32) & 0xFFUL).to_byte())
  self.buf.push(((v >> 24) & 0xFFUL).to_byte())
  self.buf.push(((v >> 16) & 0xFFUL).to_byte())
  self.buf.push(((v >> 8) & 0xFFUL).to_byte())
  self.buf.push((v & 0xFFUL).to_byte())
}

///|
pub fn CanonicalWriter::write_u32_le(
  self : CanonicalWriter,
  v : UInt32,
) -> Unit raise CodecError {
  self.ensure_can_write(4)
  self.buf.push((v & 0xFFU).to_byte())
  self.buf.push(((v >> 8) & 0xFFU).to_byte())
  self.buf.push(((v >> 16) & 0xFFU).to_byte())
  self.buf.push(((v >> 24) & 0xFFU).to_byte())
}

///|
pub fn CanonicalWriter::write_u64_le(
  self : CanonicalWriter,
  v : UInt64,
) -> Unit raise CodecError {
  self.ensure_can_write(8)
  self.buf.push((v & 0xFFUL).to_byte())
  self.buf.push(((v >> 8) & 0xFFUL).to_byte())
  self.buf.push(((v >> 16) & 0xFFUL).to_byte())
  self.buf.push(((v >> 24) & 0xFFUL).to_byte())
  self.buf.push(((v >> 32) & 0xFFUL).to_byte())
  self.buf.push(((v >> 40) & 0xFFUL).to_byte())
  self.buf.push(((v >> 48) & 0xFFUL).to_byte())
  self.buf.push(((v >> 56) & 0xFFUL).to_byte())
}

///|
pub fn CanonicalWriter::write_i32_be(
  self : CanonicalWriter,
  v : Int32,
) -> Unit raise CodecError {
  self.write_u32_be(v.reinterpret_as_uint())
}

///|
pub fn CanonicalWriter::write_i64_be(
  self : CanonicalWriter,
  v : Int64,
) -> Unit raise CodecError {
  self.write_u64_be(v.reinterpret_as_uint64())
}

///|
pub fn CanonicalWriter::write_uvarint(
  self : CanonicalWriter,
  v : UInt64,
) -> Unit raise CodecError {
  self.ensure_can_write(uvarint_encoded_len(v))
  encode_uvarint_to(self.buf, v)
}

///|
pub fn CanonicalWriter::write_length(
  self : CanonicalWriter,
  len : Int32,
) -> Unit raise CodecError {
  if len < 0 {
    raise CodecError::invalid_encoding(self.buf.length(), "negative length")
  }
  self.write_uvarint(len.to_uint64())
}

///|
pub fn CanonicalWriter::write_bytes(
  self : CanonicalWriter,
  src : Bytes,
) -> Unit raise CodecError {
  self.write_length(src.length())
  self.write_raw_bytes(src)
}

///|
pub fn CanonicalWriter::write_text(
  self : CanonicalWriter,
  text : String,
) -> Unit raise CodecError {
  let utf8 = utf8_encode_strict(text)
  self.write_bytes(utf8)
}

///|
pub fn CanonicalWriter::write_digest32(
  self : CanonicalWriter,
  digest : @ct.Digest32,
) -> Unit raise CodecError {
  self.write_raw_bytes(digest.to_bytes())
}

///|
fn CanonicalWriter::write_string_keyed_entries(
  self : CanonicalWriter,
  tag : Byte,
  entries : Array[(String, CanonicalValue)],
  depth : Int32,
) -> Unit raise CodecError {
  let next_depth = depth + 1
  if self.ceiling.max_depth < 0 || next_depth > self.ceiling.max_depth {
    raise CodecError::depth_limit_exceeded(
      self.buf.length(),
      "container nesting depth exceeds max_depth ceiling",
    )
  }
  self.charge_items(entries.length())
  self.write_byte(tag)
  self.write_length(entries.length())
  let mut prev_key : Bytes? = None
  for entry in entries {
    let key_bytes = utf8_encode_strict(entry.0)
    match prev_key {
      Some(prev) => {
        let cmp = compare_bytes_lex(prev, key_bytes)
        if cmp == 0 {
          raise CodecError::invalid_field_order(
            self.buf.length(),
            "duplicate map/record key",
          )
        } else if cmp > 0 {
          raise CodecError::invalid_field_order(
            self.buf.length(),
            "out-of-order map/record key",
          )
        }
      }
      None => ()
    }
    prev_key = Some(key_bytes)
    self.write_bytes(key_bytes)
    self.write_value_inner(entry.1, next_depth)
  }
}

///|
fn CanonicalWriter::write_value_inner(
  self : CanonicalWriter,
  value : CanonicalValue,
  depth : Int32,
) -> Unit raise CodecError {
  if self.ceiling.max_depth < 0 || depth > self.ceiling.max_depth {
    raise CodecError::depth_limit_exceeded(
      self.buf.length(),
      "value nesting depth exceeds max_depth ceiling",
    )
  }
  match value {
    Null => self.write_byte(TAG_NULL)
    Bool(v) => {
      self.write_byte(TAG_BOOL)
      self.write_bool(v)
    }
    U8(v) => {
      self.write_byte(TAG_U8)
      self.write_u8(v)
    }
    U16(v) => {
      self.write_byte(TAG_U16)
      self.write_u16_be(v)
    }
    U32(v) => {
      self.write_byte(TAG_U32)
      self.write_u32_be(v)
    }
    U64(v) => {
      self.write_byte(TAG_U64)
      self.write_u64_be(v)
    }
    I32(v) => {
      self.write_byte(TAG_I32)
      self.write_i32_be(v)
    }
    I64(v) => {
      self.write_byte(TAG_I64)
      self.write_i64_be(v)
    }
    UVarint(v) => {
      self.write_byte(TAG_UVARINT)
      self.write_uvarint(v)
    }
    Bytes(b) => {
      self.write_byte(TAG_BYTES)
      self.write_bytes(b)
    }
    Text(s) => {
      self.write_byte(TAG_TEXT)
      self.write_text(s)
    }
    Array(items) => {
      let next_depth = depth + 1
      if next_depth > self.ceiling.max_depth {
        raise CodecError::depth_limit_exceeded(
          self.buf.length(),
          "array nesting depth exceeds max_depth ceiling",
        )
      }
      self.charge_items(items.length())
      self.write_byte(TAG_ARRAY)
      self.write_length(items.length())
      for item in items {
        self.write_value_inner(item, next_depth)
      }
    }
    Map(entries) => self.write_string_keyed_entries(TAG_MAP, entries, depth)
    Record(fields) => self.write_string_keyed_entries(TAG_RECORD, fields, depth)
    BytesMap(entries) => {
      let next_depth = depth + 1
      if next_depth > self.ceiling.max_depth {
        raise CodecError::depth_limit_exceeded(
          self.buf.length(),
          "bytes map nesting depth exceeds max_depth ceiling",
        )
      }
      self.charge_items(entries.length())
      self.write_byte(TAG_BYTES_MAP)
      self.write_length(entries.length())
      let mut prev_key : Bytes? = None
      for entry in entries {
        let key_bytes = entry.0
        match prev_key {
          Some(prev) => {
            let cmp = compare_bytes_lex(prev, key_bytes)
            if cmp == 0 {
              raise CodecError::invalid_field_order(
                self.buf.length(),
                "duplicate bytes map key",
              )
            } else if cmp > 0 {
              raise CodecError::invalid_field_order(
                self.buf.length(),
                "out-of-order bytes map key",
              )
            }
          }
          None => ()
        }
        prev_key = Some(key_bytes)
        self.write_bytes(key_bytes)
        self.write_value_inner(entry.1, next_depth)
      }
    }
  }
}

///|
pub fn CanonicalWriter::write_value(
  self : CanonicalWriter,
  value : CanonicalValue,
) -> Unit raise CodecError {
  if self.ceiling.max_bytes < 0 {
    raise CodecError::size_limit_exceeded(0, "negative max_bytes ceiling")
  }
  if self.ceiling.max_items < 0 {
    raise CodecError::size_limit_exceeded(0, "negative max_items ceiling")
  }
  if self.ceiling.max_depth < 0 {
    raise CodecError::depth_limit_exceeded(0, "negative max_depth ceiling")
  }
  self.write_value_inner(value, 0)
}

///|
/// Low-level bounded canonical binary reader enforcing `ResourceCeiling`,
/// minimal lengths, strict key ordering, and zero trailing bytes.
pub struct CanonicalReader {
  priv input : Bytes
  priv mut pos : Int32
  priv ceiling : @ct.ResourceCeiling
  priv mut total_items : Int32
}

///|
pub fn CanonicalReader::new(
  input : Bytes,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> CanonicalReader raise CodecError {
  if ceiling.max_bytes < 0 || input.length() > ceiling.max_bytes {
    raise CodecError::size_limit_exceeded(
      0, "input length exceeds max_bytes ceiling",
    )
  }
  if ceiling.max_items < 0 {
    raise CodecError::size_limit_exceeded(0, "negative max_items ceiling")
  }
  if ceiling.max_depth < 0 {
    raise CodecError::depth_limit_exceeded(0, "negative max_depth ceiling")
  }
  { input, pos: 0, ceiling, total_items: 0, }
}

///|
pub fn CanonicalReader::position(self : CanonicalReader) -> Int32 {
  self.pos
}

///|
pub fn CanonicalReader::remaining(self : CanonicalReader) -> Int32 {
  self.input.length() - self.pos
}

///|
pub fn CanonicalReader::is_eof(self : CanonicalReader) -> Bool {
  self.pos == self.input.length()
}

///|
/// Enforce zero trailing bytes at the end of a canonical message.
pub fn CanonicalReader::finish(self : CanonicalReader) -> Unit raise CodecError {
  if self.pos != self.input.length() {
    raise CodecError::trailing_bytes(
      self.pos,
      "unexpected trailing bytes after canonical payload",
    )
  }
}

///|
pub fn CanonicalReader::charge_items(
  self : CanonicalReader,
  count : Int32,
) -> Unit raise CodecError {
  if count < 0 || count > self.ceiling.max_items - self.total_items {
    raise CodecError::size_limit_exceeded(
      self.pos,
      "decoded item count exceeds max_items ceiling",
    )
  }
  self.total_items = self.total_items + count
}

///|
pub fn CanonicalReader::read_byte(
  self : CanonicalReader,
) -> Byte raise CodecError {
  if self.pos >= self.input.length() {
    raise CodecError::invalid_encoding(self.pos, "unexpected EOF reading byte")
  }
  let b = self.input[self.pos]
  self.pos = self.pos + 1
  b
}

///|
pub fn CanonicalReader::read_exact_bytes(
  self : CanonicalReader,
  n : Int32,
) -> Bytes raise CodecError {
  if n < 0 {
    raise CodecError::invalid_encoding(self.pos, "negative exact byte length")
  }
  if n > self.ceiling.max_bytes {
    raise CodecError::size_limit_exceeded(
      self.pos,
      "requested byte count exceeds max_bytes ceiling",
    )
  }
  if n > self.remaining() {
    raise CodecError::invalid_encoding(
      self.pos,
      "unexpected EOF reading exact bytes",
    )
  }
  let out : Array[Byte] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    out.push(self.input[self.pos + i])
  }
  self.pos = self.pos + n
  Bytes::from_array(out)
}

///|
pub fn CanonicalReader::read_bool(
  self : CanonicalReader,
) -> Bool raise CodecError {
  let start = self.pos
  let b = self.read_byte()
  if b == b'\x00' {
    false
  } else if b == b'\x01' {
    true
  } else {
    raise CodecError::invalid_encoding(
      start, "non-canonical boolean byte (expected 0x00 or 0x01)",
    )
  }
}

///|
pub fn CanonicalReader::read_u8(
  self : CanonicalReader,
) -> Byte raise CodecError {
  self.read_byte()
}

///|
pub fn CanonicalReader::read_u16_be(
  self : CanonicalReader,
) -> UInt16 raise CodecError {
  let (v, next_pos) = decode_u16_be_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
pub fn CanonicalReader::read_u32_be(
  self : CanonicalReader,
) -> UInt32 raise CodecError {
  let (v, next_pos) = decode_u32_be_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
pub fn CanonicalReader::read_u64_be(
  self : CanonicalReader,
) -> UInt64 raise CodecError {
  let (v, next_pos) = decode_u64_be_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
pub fn CanonicalReader::read_u32_le(
  self : CanonicalReader,
) -> UInt32 raise CodecError {
  let (v, next_pos) = decode_u32_le_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
pub fn CanonicalReader::read_u64_le(
  self : CanonicalReader,
) -> UInt64 raise CodecError {
  let (v, next_pos) = decode_u64_le_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
pub fn CanonicalReader::read_i32_be(
  self : CanonicalReader,
) -> Int32 raise CodecError {
  let (v, next_pos) = decode_i32_be_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
pub fn CanonicalReader::read_i64_be(
  self : CanonicalReader,
) -> Int64 raise CodecError {
  let (v, next_pos) = decode_i64_be_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
pub fn CanonicalReader::read_uvarint(
  self : CanonicalReader,
) -> UInt64 raise CodecError {
  let (v, next_pos) = decode_uvarint_at(self.input, self.pos)
  self.pos = next_pos
  v
}

///|
/// Decode a strictly minimal length prefix and check it against `max_allowed`
/// BEFORE any allocation.
pub fn CanonicalReader::read_length(
  self : CanonicalReader,
  max_allowed : Int32,
) -> Int32 raise CodecError {
  let start = self.pos
  let (v, next_pos) = decode_uvarint_at(self.input, self.pos)
  if max_allowed < 0 || v > max_allowed.to_uint64() {
    raise CodecError::size_limit_exceeded(
      start, "length prefix exceeds configured ceiling",
    )
  }
  self.pos = next_pos
  v.to_int()
}

///|
pub fn CanonicalReader::read_bytes(
  self : CanonicalReader,
) -> Bytes raise CodecError {
  let len = self.read_length(self.ceiling.max_bytes)
  self.read_exact_bytes(len)
}

///|
pub fn CanonicalReader::read_text(
  self : CanonicalReader,
) -> String raise CodecError {
  let len = self.read_length(self.ceiling.max_bytes)
  if len > self.remaining() {
    raise CodecError::invalid_encoding(
      self.pos,
      "unexpected EOF reading UTF-8 text payload",
    )
  }
  let s = utf8_decode_slice_strict(self.input, self.pos, len)
  self.pos = self.pos + len
  s
}

///|
pub fn CanonicalReader::read_digest32(
  self : CanonicalReader,
) -> @ct.Digest32 raise CodecError {
  let start = self.pos
  let raw = self.read_exact_bytes(32)
  match @ct.Digest32::from_bytes(raw) {
    Some(d) => d
    None =>
      raise CodecError::invalid_encoding(start, "invalid 32-byte digest length")
  }
}

///|
fn CanonicalReader::read_string_keyed_entries(
  self : CanonicalReader,
  depth : Int32,
) -> Array[(String, CanonicalValue)] raise CodecError {
  let next_depth = depth + 1
  if next_depth > self.ceiling.max_depth {
    raise CodecError::depth_limit_exceeded(
      self.pos,
      "container nesting depth exceeds max_depth ceiling",
    )
  }
  let count = self.read_length(self.ceiling.max_items)
  self.charge_items(count)
  if count > self.remaining() / 2 {
    raise CodecError::invalid_encoding(
      self.pos,
      "truncated map/record entries (insufficient remaining bytes)",
    )
  }
  let entries : Array[(String, CanonicalValue)] = Array(capacity=count)
  let mut has_prev = false
  let mut prev_start = 0
  let mut prev_len = 0
  for i = 0; i < count; i = i + 1 {
    let key_offset = self.pos
    let key_len = self.read_length(self.ceiling.max_bytes)
    if key_len > self.remaining() {
      raise CodecError::invalid_encoding(
        self.pos,
        "truncated map/record key bytes",
      )
    }
    let key_start = self.pos
    let key = utf8_decode_slice_strict(self.input, key_start, key_len)
    self.pos = self.pos + key_len
    if has_prev {
      let cmp = compare_byte_slices_lex(
        self.input,
        prev_start,
        prev_len,
        key_start,
        key_len,
      )
      if cmp == 0 {
        raise CodecError::invalid_field_order(
          key_offset, "duplicate map/record key",
        )
      } else if cmp > 0 {
        raise CodecError::invalid_field_order(
          key_offset, "out-of-order map/record key",
        )
      }
    }
    has_prev = true
    prev_start = key_start
    prev_len = key_len
    let value = self.read_value_inner(next_depth)
    entries.push((key, value))
  }
  entries
}

///|
fn CanonicalReader::read_value_inner(
  self : CanonicalReader,
  depth : Int32,
) -> CanonicalValue raise CodecError {
  if depth > self.ceiling.max_depth {
    raise CodecError::depth_limit_exceeded(
      self.pos,
      "value nesting depth exceeds max_depth ceiling",
    )
  }
  let tag_pos = self.pos
  let tag = self.read_byte()
  if tag == TAG_NULL {
    Null
  } else if tag == TAG_BOOL {
    Bool(self.read_bool())
  } else if tag == TAG_U8 {
    U8(self.read_u8())
  } else if tag == TAG_U16 {
    U16(self.read_u16_be())
  } else if tag == TAG_U32 {
    U32(self.read_u32_be())
  } else if tag == TAG_U64 {
    U64(self.read_u64_be())
  } else if tag == TAG_I32 {
    I32(self.read_i32_be())
  } else if tag == TAG_I64 {
    I64(self.read_i64_be())
  } else if tag == TAG_UVARINT {
    UVarint(self.read_uvarint())
  } else if tag == TAG_BYTES {
    Bytes(self.read_bytes())
  } else if tag == TAG_TEXT {
    Text(self.read_text())
  } else if tag == TAG_ARRAY {
    let next_depth = depth + 1
    if next_depth > self.ceiling.max_depth {
      raise CodecError::depth_limit_exceeded(
        tag_pos, "array nesting depth exceeds max_depth ceiling",
      )
    }
    let count = self.read_length(self.ceiling.max_items)
    self.charge_items(count)
    if count > self.remaining() {
      raise CodecError::invalid_encoding(
        self.pos,
        "truncated array elements (insufficient remaining bytes)",
      )
    }
    let items : Array[CanonicalValue] = Array(capacity=count)
    for i = 0; i < count; i = i + 1 {
      items.push(self.read_value_inner(next_depth))
    }
    Array(items)
  } else if tag == TAG_MAP {
    Map(self.read_string_keyed_entries(depth))
  } else if tag == TAG_RECORD {
    Record(self.read_string_keyed_entries(depth))
  } else if tag == TAG_BYTES_MAP {
    let next_depth = depth + 1
    if next_depth > self.ceiling.max_depth {
      raise CodecError::depth_limit_exceeded(
        tag_pos, "bytes map nesting depth exceeds max_depth ceiling",
      )
    }
    let count = self.read_length(self.ceiling.max_items)
    self.charge_items(count)
    if count > self.remaining() / 2 {
      raise CodecError::invalid_encoding(
        self.pos,
        "truncated bytes map entries (insufficient remaining bytes)",
      )
    }
    let entries : Array[(Bytes, CanonicalValue)] = Array(capacity=count)
    let mut has_prev = false
    let mut prev_start = 0
    let mut prev_len = 0
    for i = 0; i < count; i = i + 1 {
      let key_offset = self.pos
      let key_len = self.read_length(self.ceiling.max_bytes)
      if key_len > self.remaining() {
        raise CodecError::invalid_encoding(
          self.pos,
          "truncated bytes map key payload",
        )
      }
      let key_start = self.pos
      let key_bytes = self.read_exact_bytes(key_len)
      if has_prev {
        let cmp = compare_byte_slices_lex(
          self.input,
          prev_start,
          prev_len,
          key_start,
          key_len,
        )
        if cmp == 0 {
          raise CodecError::invalid_field_order(
            key_offset, "duplicate bytes map key",
          )
        } else if cmp > 0 {
          raise CodecError::invalid_field_order(
            key_offset, "out-of-order bytes map key",
          )
        }
      }
      has_prev = true
      prev_start = key_start
      prev_len = key_len
      let value = self.read_value_inner(next_depth)
      entries.push((key_bytes, value))
    }
    BytesMap(entries)
  } else {
    raise CodecError::invalid_encoding(tag_pos, "unknown canonical value tag")
  }
}

///|
pub fn CanonicalReader::read_value(
  self : CanonicalReader,
) -> CanonicalValue raise CodecError {
  self.read_value_inner(0)
}

///|
/// Encode a `CanonicalValue` into strictly canonical binary bytes.
pub fn encode_canonical(
  value : CanonicalValue,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> Bytes raise CodecError {
  let writer = CanonicalWriter::new(ceiling~)
  writer.write_value(value)
  writer.to_bytes()
}

///|
/// Decode strictly canonical binary bytes into a `CanonicalValue`.
/// Enforces exact consumption (zero trailing bytes), minimal lengths,
/// sorted unique keys, strict UTF-8, and `ResourceCeiling`.
pub fn decode_canonical(
  input : Bytes,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> CanonicalValue raise CodecError {
  let reader = CanonicalReader::new(input, ceiling~)
  let value = reader.read_value()
  reader.finish()
  value
}

///|
/// Compute the SHA-256 digest of a value's canonical binary encoding.
pub fn canonical_digest(
  value : CanonicalValue,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> @ct.Digest32 raise CodecError {
  sha256_digest(encode_canonical(value, ceiling~))
}
