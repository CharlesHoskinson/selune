///|
/// Hand-rolled PlutusData CBOR encoder and decoder matching the Plutus Core CDDL specification,
/// with strict 64-byte leaf/chunk bounds, overflow-safe length checks, iterative encoding,
/// and cumulative resource budgets shared with the FLAT decoder.

///|
pub const PLUTUS_CBOR_MAX_BYTESTRING_CHUNK : Int = 64

///|
#derive(Eq, Debug)
pub(all) struct CborDecodeLimits {
  max_bytes : Int
  max_nodes : Int
  max_depth : Int
  max_integer_bits : Int
}

///|
pub fn CborDecodeLimits::default() -> CborDecodeLimits {
  {
    max_bytes: 262144,
    max_nodes: 200000,
    max_depth: 256,
    max_integer_bits: 65536,
  }
}

///|
priv struct DecodeBudget {
  max_bytes : Int
  max_nodes : Int
  max_depth : Int
  max_integer_bits : Int
  mut bytes_used : Int
  mut nodes_used : Int
}

///|
fn DecodeBudget::new(
  max_bytes : Int,
  max_nodes : Int,
  max_depth : Int,
  max_integer_bits : Int,
) -> DecodeBudget {
  {
    max_bytes,
    max_nodes,
    max_depth,
    max_integer_bits,
    bytes_used: 0,
    nodes_used: 0,
  }
}

///|
fn DecodeBudget::consume_node(self : DecodeBudget) -> Unit raise CodecErr {
  if self.nodes_used >= self.max_nodes {
    codec_err("decode node limit exceeded")
  }
  self.nodes_used = self.nodes_used + 1
}

///|
fn DecodeBudget::consume_bytes(
  self : DecodeBudget,
  n : Int,
) -> Unit raise CodecErr {
  if n < 0 || n > self.max_bytes - self.bytes_used {
    codec_err("decode byte budget exceeded")
  }
  self.bytes_used = self.bytes_used + n
}

///|
fn write_cbor_type_arg(buf : Array[Byte], major_bits : Int, val : UInt64) -> Unit {
  if val < 24UL {
    buf.push((major_bits | val.to_int()).to_byte())
  } else if val <= 0xffUL {
    buf.push((major_bits | 24).to_byte())
    buf.push((val & 0xffUL).to_int().to_byte())
  } else if val <= 0xffffUL {
    buf.push((major_bits | 25).to_byte())
    buf.push(((val >> 8) & 0xffUL).to_int().to_byte())
    buf.push((val & 0xffUL).to_int().to_byte())
  } else if val <= 0xffffffffUL {
    buf.push((major_bits | 26).to_byte())
    for i = 3; i >= 0; i = i - 1 {
      buf.push(((val >> (i * 8)) & 0xffUL).to_int().to_byte())
    }
  } else {
    buf.push((major_bits | 27).to_byte())
    for i = 7; i >= 0; i = i - 1 {
      buf.push(((val >> (i * 8)) & 0xffUL).to_int().to_byte())
    }
  }
}

///|
fn encode_cbor_bytestring(buf : Array[Byte], bs : Bytes) -> Unit {
  let len = bs.length()
  if len <= PLUTUS_CBOR_MAX_BYTESTRING_CHUNK {
    write_cbor_type_arg(buf, 0x40, len.to_uint64())
    for b in bs {
      buf.push(b)
    }
  } else {
    buf.push((0x5f).to_byte())
    let mut offset = 0
    while offset < len {
      let rem = len - offset
      let chunk_len = if rem > PLUTUS_CBOR_MAX_BYTESTRING_CHUNK {
        PLUTUS_CBOR_MAX_BYTESTRING_CHUNK
      } else {
        rem
      }
      write_cbor_type_arg(buf, 0x40, chunk_len.to_uint64())
      for i = 0; i < chunk_len; i = i + 1 {
        buf.push(bs[offset + i])
      }
      offset = offset + chunk_len
    }
    buf.push((0xff).to_byte())
  }
}

///|
fn encode_cbor_integer(buf : Array[Byte], n : BigInt) -> Unit {
  if n == k_bigint_zero {
    buf.push((0x00).to_byte())
  } else if n > k_bigint_zero {
    match bigint_nonneg_to_uint64_opt(n) {
      Some(v) => write_cbor_type_arg(buf, 0x00, v)
      None => {
        write_cbor_type_arg(buf, 0xc0, 2UL)
        encode_cbor_bytestring(buf, bigint_nonneg_to_be_bytes_min(n, false))
      }
    }
  } else {
    let abs_minus_one = -n - k_bigint_one
    match bigint_nonneg_to_uint64_opt(abs_minus_one) {
      Some(v) => write_cbor_type_arg(buf, 0x20, v)
      None => {
        write_cbor_type_arg(buf, 0xc0, 3UL)
        encode_cbor_bytestring(
          buf,
          bigint_nonneg_to_be_bytes_min(abs_minus_one, false),
        )
      }
    }
  }
}

///|
priv enum CborEncodeTask {
  EmitData(PlutusData, Int)
  EmitBreak
}

///|
/// Iterative stack-safe PlutusData CBOR encoder with optional depth/byte guards.
fn encode_plutus_data_into_checked(
  buf : Array[Byte],
  data : PlutusData,
  max_depth : Int?,
  max_bytes : Int?,
) -> Unit raise CodecErr {
  let stack : Array[CborEncodeTask] = [EmitData(data, 0)]
  while stack.length() > 0 {
    match stack.pop() {
      None => break
      Some(EmitBreak) => {
        buf.push((0xff).to_byte())
        match max_bytes {
          Some(mb) => if buf.length() > mb { codec_err("CBOR encoded output exceeds byte limit") }
          None => ()
        }
      }
      Some(EmitData(cur, depth)) => {
        match max_depth {
          Some(md) => if depth > md { codec_err("CBOR encode nesting depth exceeds limit") }
          None => ()
        }
        match cur {
          Constr(tag, fields) => {
            if tag <= 6UL {
              write_cbor_type_arg(buf, 0xc0, 121UL + tag)
            } else if tag <= 127UL {
              write_cbor_type_arg(buf, 0xc0, 1280UL + (tag - 7UL))
            } else {
              write_cbor_type_arg(buf, 0xc0, 102UL)
              write_cbor_type_arg(buf, 0x80, 2UL)
              write_cbor_type_arg(buf, 0x00, tag)
            }
            if fields.length() == 0 {
              write_cbor_type_arg(buf, 0x80, 0UL)
            } else {
              buf.push((0x9f).to_byte())
              stack.push(EmitBreak)
              let mut i = fields.length() - 1
              while i >= 0 {
                stack.push(EmitData(fields[i], depth + 1))
                i = i - 1
              }
            }
          }
          Map(pairs) => {
            write_cbor_type_arg(buf, 0xa0, pairs.length().to_uint64())
            let mut i = pairs.length() - 1
            while i >= 0 {
              stack.push(EmitData(pairs[i].1, depth + 1))
              stack.push(EmitData(pairs[i].0, depth + 1))
              i = i - 1
            }
          }
          List(items) =>
            if items.length() == 0 {
              write_cbor_type_arg(buf, 0x80, 0UL)
            } else {
              buf.push((0x9f).to_byte())
              stack.push(EmitBreak)
              let mut i = items.length() - 1
              while i >= 0 {
                stack.push(EmitData(items[i], depth + 1))
                i = i - 1
              }
            }
          I(n) => encode_cbor_integer(buf, n)
          B(bs) => encode_cbor_bytestring(buf, bs)
        }
        match max_bytes {
          Some(mb) => if buf.length() > mb { codec_err("CBOR encoded output exceeds byte limit") }
          None => ()
        }
      }
    }
  }
}

///|
/// Encode PlutusData into CBOR bytes per the Plutus Core CDDL specification (iterative, stack-safe).
pub fn encode_plutus_data_cbor(data : PlutusData) -> Bytes {
  let buf : Array[Byte] = []
  try {
    encode_plutus_data_into_checked(buf, data, None, None)
  } catch {
    _ => ()
  }
  Bytes::from_array(buf)
}

///|
/// Encode PlutusData into CBOR bytes with explicit balanced nesting-depth and output-byte limits.
pub fn encode_plutus_data_cbor_checked(
  data : PlutusData,
  max_depth? : Int = 256,
  max_bytes? : Int = 262144,
) -> Result[Bytes, String] {
  let buf : Array[Byte] = []
  try {
    encode_plutus_data_into_checked(buf, data, Some(max_depth), Some(max_bytes))
    Ok(Bytes::from_array(buf))
  } catch {
    Syntax(e) => Err(e)
    FreeVar(_, m) => Err(m)
  }
}

///|
priv struct CborReader {
  data : Bytes
  mut pos : Int
  budget : DecodeBudget
}

///|
fn CborReader::read_byte(self : CborReader) -> Int raise CodecErr {
  if self.pos < 0 || self.pos >= self.data.length() {
    codec_err("unexpected end of CBOR input")
  } else {
    let b = self.data[self.pos].to_int() & 0xff
    self.pos = self.pos + 1
    b
  }
}

///|
fn CborReader::read_bytes(self : CborReader, n : Int) -> Bytes raise CodecErr {
  if n < 0 ||
    self.pos < 0 ||
    self.pos > self.data.length() ||
    n > self.data.length() - self.pos {
    codec_err("unexpected end of CBOR input")
  }
  self.budget.consume_bytes(n)
  let out = Bytes::makei(n, fn(i) { self.data[self.pos + i] })
  self.pos = self.pos + n
  out
}

///|
fn CborReader::read_arg(self : CborReader, add : Int) -> UInt64 raise CodecErr {
  if add < 24 {
    add.to_uint64()
  } else if add == 24 {
    self.read_byte().to_uint64()
  } else if add == 25 || add == 26 || add == 27 {
    let width = if add == 25 { 2 } else if add == 26 { 4 } else { 8 }
    if self.pos < 0 ||
      self.pos > self.data.length() ||
      width > self.data.length() - self.pos {
      codec_err("unexpected end of CBOR argument")
    }
    let mut acc = 0UL
    for i = 0; i < width; i = i + 1 {
      acc = (acc << 8) | (self.data[self.pos + i].to_int() & 0xff).to_uint64()
    }
    self.pos = self.pos + width
    acc
  } else {
    codec_err("invalid CBOR additional info")
  }
}

///|
/// Decode a strict Plutus CBOR bytestring token (major type 2):
/// - definite length MUST be <= 64 bytes (matching Plutus Core CDDL & encoder)
/// - indefinite length MUST contain only definite major-type-2 chunks, each <= 64 bytes
/// - total payload bounded by cumulative DecodeBudget and optional `max_total_len`.
fn decode_cbor_bytestring_payload(
  r : CborReader,
  add : Int,
  max_total_len : Int?,
) -> Bytes raise CodecErr {
  let max_chunk = PLUTUS_CBOR_MAX_BYTESTRING_CHUNK.to_uint64()
  if add == 31 {
    let chunks : Array[Byte] = []
    while true {
      let next = r.read_byte()
      if next == 0xff {
        break
      }
      if (next >> 5) != 2 {
        codec_err("invalid chunk in CBOR indefinite bytestring")
      }
      let chunk_add = next & 0x1f
      if chunk_add == 31 {
        codec_err("nested indefinite CBOR bytestring chunk not allowed")
      }
      let chunk_len_u64 = r.read_arg(chunk_add)
      if chunk_len_u64 > max_chunk {
        codec_err("CBOR bytestring chunk exceeds 64-byte Plutus limit")
      }
      let chunk_len = chunk_len_u64.to_int()
      match max_total_len {
        Some(limit) =>
          if chunk_len > limit - chunks.length() {
            codec_err("CBOR bytestring payload exceeds limit")
          }
        None => ()
      }
      let chunk = r.read_bytes(chunk_len)
      for b in chunk {
        chunks.push(b)
      }
    }
    Bytes::from_array(chunks)
  } else {
    let len_u64 = r.read_arg(add)
    if len_u64 > max_chunk {
      codec_err("CBOR definite bytestring exceeds 64-byte Plutus limit")
    }
    let len = len_u64.to_int()
    match max_total_len {
      Some(limit) =>
        if len > limit {
          codec_err("CBOR bytestring payload exceeds limit")
        }
      None => ()
    }
    r.read_bytes(len)
  }
}

///|
/// Decode a standalone major-type-2 bytestring token (used by bignum tags 2 & 3
/// without allowing arbitrary recursive CBOR items).
fn decode_cbor_bytestring_token(
  r : CborReader,
  max_total_len : Int?,
) -> Bytes raise CodecErr {
  let initial = r.read_byte()
  if (initial >> 5) != 2 {
    codec_err("expected CBOR bytestring token")
  }
  decode_cbor_bytestring_payload(r, initial & 0x1f, max_total_len)
}

///|
fn decode_cbor_array_items(
  r : CborReader,
  depth : Int,
) -> Array[PlutusData] raise CodecErr {
  if depth > r.budget.max_depth {
    codec_err("CBOR nesting depth exceeds limit")
  }
  let initial = r.read_byte()
  if (initial >> 5) != 4 {
    codec_err("expected CBOR array")
  }
  let add = initial & 0x1f
  let items : Array[PlutusData] = []
  if add == 31 {
    while true {
      if r.pos >= r.data.length() {
        codec_err("unterminated CBOR indefinite array")
      }
      if (r.data[r.pos].to_int() & 0xff) == 0xff {
        r.pos = r.pos + 1
        break
      }
      items.push(decode_cbor_item(r, depth + 1))
    }
    items
  } else {
    let len_u64 = r.read_arg(add)
    let rem_bytes = (r.data.length() - r.pos).to_uint64()
    let rem_nodes = (r.budget.max_nodes - r.budget.nodes_used).to_uint64()
    if len_u64 > rem_bytes || len_u64 > rem_nodes {
      codec_err("CBOR array length exceeds remaining input or node budget")
    }
    let len = len_u64.to_int()
    for _i = 0; _i < len; _i = _i + 1 {
      items.push(decode_cbor_item(r, depth + 1))
    }
    items
  }
}

///|
fn decode_cbor_item(r : CborReader, depth : Int) -> PlutusData raise CodecErr {
  if depth > r.budget.max_depth {
    codec_err("CBOR nesting depth exceeds limit")
  }
  r.budget.consume_node()
  let initial = r.read_byte()
  let major = initial >> 5
  let add = initial & 0x1f
  match major {
    0 => PlutusData::I(uint64_to_bigint(r.read_arg(add)))
    1 => PlutusData::I(-uint64_to_bigint(r.read_arg(add)) - k_bigint_one)
    2 => PlutusData::B(decode_cbor_bytestring_payload(r, add, None))
    4 => {
      r.pos = r.pos - 1
      PlutusData::List(decode_cbor_array_items(r, depth))
    }
    5 => {
      let pairs : Array[(PlutusData, PlutusData)] = []
      if add == 31 {
        while true {
          if r.pos >= r.data.length() {
            codec_err("unterminated CBOR indefinite map")
          }
          if (r.data[r.pos].to_int() & 0xff) == 0xff {
            r.pos = r.pos + 1
            break
          }
          let k = decode_cbor_item(r, depth + 1)
          let v = decode_cbor_item(r, depth + 1)
          pairs.push((k, v))
        }
      } else {
        let len_u64 = r.read_arg(add)
        let rem_pairs = ((r.data.length() - r.pos) / 2).to_uint64()
        let rem_nodes = ((r.budget.max_nodes - r.budget.nodes_used) / 2).to_uint64()
        if len_u64 > rem_pairs || len_u64 > rem_nodes {
          codec_err("CBOR map length exceeds remaining input or node budget")
        }
        let len = len_u64.to_int()
        for _i = 0; _i < len; _i = _i + 1 {
          let k = decode_cbor_item(r, depth + 1)
          let v = decode_cbor_item(r, depth + 1)
          pairs.push((k, v))
        }
      }
      PlutusData::Map(pairs)
    }
    6 => {
      let tag = r.read_arg(add)
      if tag >= 121UL && tag <= 127UL {
        PlutusData::Constr(tag - 121UL, decode_cbor_array_items(r, depth + 1))
      } else if tag >= 1280UL && tag <= 1400UL {
        PlutusData::Constr(
          7UL + (tag - 1280UL),
          decode_cbor_array_items(r, depth + 1),
        )
      } else if tag == 102UL {
        let hdr = r.read_byte()
        if (hdr >> 5) != 4 || (hdr & 0x1f) == 31 || r.read_arg(hdr & 0x1f) != 2UL {
          codec_err("CBOR tag 102 expected definite 2-element array")
        }
        let disc_hdr = r.read_byte()
        if (disc_hdr >> 5) != 0 || (disc_hdr & 0x1f) == 31 {
          codec_err("CBOR tag 102 discriminator must be unsigned integer")
        }
        let disc = r.read_arg(disc_hdr & 0x1f)
        PlutusData::Constr(disc, decode_cbor_array_items(r, depth + 1))
      } else if tag == 2UL {
        let max_bn_bytes = (r.budget.max_integer_bits + 7) / 8
        let bs = decode_cbor_bytestring_token(r, Some(max_bn_bytes))
        let n = be_bytes_to_bigint(bs)
        if n.bit_length() > r.budget.max_integer_bits {
          codec_err("CBOR tag 2 bignum exceeds integer bit-width limit")
        }
        PlutusData::I(n)
      } else if tag == 3UL {
        let max_bn_bytes = (r.budget.max_integer_bits + 7) / 8
        let bs = decode_cbor_bytestring_token(r, Some(max_bn_bytes))
        let mag = be_bytes_to_bigint(bs)
        if mag.bit_length() > r.budget.max_integer_bits {
          codec_err("CBOR tag 3 bignum exceeds integer bit-width limit")
        }
        PlutusData::I(-mag - k_bigint_one)
      } else {
        codec_err("unsupported CBOR tag for PlutusData")
      }
    }
    _ => codec_err("unsupported CBOR major type for PlutusData")
  }
}

///|
/// Decode CBOR bytes into PlutusData with explicit admission limits, rejecting trailing bytes.
pub fn decode_plutus_data_cbor_with_limits(
  bytes : Bytes,
  limits : CborDecodeLimits,
) -> Result[PlutusData, String] {
  if bytes.length() > limits.max_bytes {
    return Err("CBOR input exceeds byte limit")
  }
  try {
    let budget = DecodeBudget::new(
      limits.max_bytes,
      limits.max_nodes,
      limits.max_depth,
      limits.max_integer_bits,
    )
    let r : CborReader = { data: bytes, pos: 0, budget }
    let d = decode_cbor_item(r, 0)
    if r.pos != r.data.length() {
      Err("trailing bytes after PlutusData CBOR")
    } else {
      Ok(d)
    }
  } catch {
    Syntax(e) => Err(e)
    FreeVar(_, m) => Err(m)
  }
}

///|
/// Decode CBOR bytes into PlutusData using default admission limits, rejecting trailing bytes.
pub fn decode_plutus_data_cbor(bytes : Bytes) -> Result[PlutusData, String] {
  decode_plutus_data_cbor_with_limits(bytes, CborDecodeLimits::default())
}
