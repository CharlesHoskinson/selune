///|
/// Hand-rolled PlutusData CBOR encoder and decoder matching the Plutus Core CDDL specification.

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
  if len <= 64 {
    write_cbor_type_arg(buf, 0x40, len.to_uint64())
    for b in bs {
      buf.push(b)
    }
  } else {
    buf.push((0x5f).to_byte())
    let mut offset = 0
    while offset < len {
      let chunk_len = if len - offset > 64 { 64 } else { len - offset }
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
fn encode_plutus_data_into(buf : Array[Byte], data : PlutusData) -> Unit {
  match data {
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
        for f in fields {
          encode_plutus_data_into(buf, f)
        }
        buf.push((0xff).to_byte())
      }
    }
    Map(pairs) => {
      write_cbor_type_arg(buf, 0xa0, pairs.length().to_uint64())
      for p in pairs {
        encode_plutus_data_into(buf, p.0)
        encode_plutus_data_into(buf, p.1)
      }
    }
    List(items) =>
      if items.length() == 0 {
        write_cbor_type_arg(buf, 0x80, 0UL)
      } else {
        buf.push((0x9f).to_byte())
        for item in items {
          encode_plutus_data_into(buf, item)
        }
        buf.push((0xff).to_byte())
      }
    I(n) => encode_cbor_integer(buf, n)
    B(bs) => encode_cbor_bytestring(buf, bs)
  }
}

///|
/// Encode PlutusData into CBOR bytes per the Plutus Core CDDL specification.
pub fn encode_plutus_data_cbor(data : PlutusData) -> Bytes {
  let buf : Array[Byte] = []
  encode_plutus_data_into(buf, data)
  Bytes::from_array(buf)
}

///|
priv struct CborReader {
  data : Bytes
  mut pos : Int
}

///|
fn CborReader::read_byte(self : CborReader) -> Int raise CodecErr {
  if self.pos >= self.data.length() {
    codec_err("unexpected end of CBOR input")
  } else {
    let b = self.data[self.pos].to_int() & 0xff
    self.pos = self.pos + 1
    b
  }
}

///|
fn CborReader::read_bytes(self : CborReader, n : Int) -> Bytes raise CodecErr {
  if n < 0 || self.pos + n > self.data.length() {
    codec_err("unexpected end of CBOR input")
  } else {
    let out = Array::makei(n, fn(i) { self.data[self.pos + i] })
    self.pos = self.pos + n
    Bytes::from_array(out)
  }
}

///|
fn CborReader::read_arg(self : CborReader, add : Int) -> UInt64 raise CodecErr {
  if add < 24 {
    add.to_uint64()
  } else if add == 24 {
    self.read_byte().to_uint64()
  } else if add == 25 || add == 26 || add == 27 {
    let width = if add == 25 { 2 } else if add == 26 { 4 } else { 8 }
    let bs = self.read_bytes(width)
    let mut acc = 0UL
    for i = 0; i < width; i = i + 1 {
      acc = (acc << 8) | (bs[i].to_int() & 0xff).to_uint64()
    }
    acc
  } else {
    codec_err("invalid CBOR additional info")
  }
}

///|
let k_max_cbor_depth : Int = 512

///|
fn decode_cbor_array_items(
  r : CborReader,
  depth : Int,
) -> Array[PlutusData] raise CodecErr {
  if depth > k_max_cbor_depth {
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
    if len_u64 > 1000000UL {
      codec_err("CBOR array length exceeds bound")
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
  if depth > k_max_cbor_depth {
    codec_err("CBOR nesting depth exceeds limit")
  }
  let initial = r.read_byte()
  let major = initial >> 5
  let add = initial & 0x1f
  match major {
    0 => PlutusData::I(uint64_to_bigint(r.read_arg(add)))
    1 => PlutusData::I(-uint64_to_bigint(r.read_arg(add)) - k_bigint_one)
    2 =>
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
          let chunk_len_u64 = r.read_arg(next & 0x1f)
          if chunk_len_u64 > 10000000UL {
            codec_err("CBOR bytestring chunk exceeds bound")
          }
          for b in r.read_bytes(chunk_len_u64.to_int()) {
            chunks.push(b)
          }
        }
        PlutusData::B(Bytes::from_array(chunks))
      } else {
        let len_u64 = r.read_arg(add)
        if len_u64 > 10000000UL {
          codec_err("CBOR bytestring exceeds bound")
        }
        PlutusData::B(r.read_bytes(len_u64.to_int()))
      }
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
        if len_u64 > 1000000UL {
          codec_err("CBOR map length exceeds bound")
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
        PlutusData::Constr(7UL + (tag - 1280UL), decode_cbor_array_items(r, depth + 1))
      } else if tag == 102UL {
        let hdr = r.read_byte()
        if (hdr >> 5) != 4 || r.read_arg(hdr & 0x1f) != 2UL {
          codec_err("CBOR tag 102 expected 2-element array")
        }
        let disc_hdr = r.read_byte()
        if (disc_hdr >> 5) != 0 {
          codec_err("CBOR tag 102 discriminator must be unsigned integer")
        }
        let disc = r.read_arg(disc_hdr & 0x1f)
        PlutusData::Constr(disc, decode_cbor_array_items(r, depth + 1))
      } else if tag == 2UL {
        match decode_cbor_item(r, depth + 1) {
          B(bs) => PlutusData::I(be_bytes_to_bigint(bs))
          _ => codec_err("CBOR tag 2 expected bytestring")
        }
      } else if tag == 3UL {
        match decode_cbor_item(r, depth + 1) {
          B(bs) => PlutusData::I(-be_bytes_to_bigint(bs) - k_bigint_one)
          _ => codec_err("CBOR tag 3 expected bytestring")
        }
      } else {
        codec_err("unsupported CBOR tag for PlutusData")
      }
    }
    _ => codec_err("unsupported CBOR major type for PlutusData")
  }
}

///|
/// Decode CBOR bytes into PlutusData, rejecting trailing bytes.
pub fn decode_plutus_data_cbor(bytes : Bytes) -> Result[PlutusData, String] {
  try {
    let r : CborReader = { data: bytes, pos: 0 }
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
