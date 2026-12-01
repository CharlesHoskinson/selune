///|
/// Pure MoonBit FLAT binary decoder for DeBruijn-indexed UPLC programs.

///|
fn zigzag_encode(n : BigInt) -> BigInt {
  if n >= k_bigint_zero { n << 1 } else { -(n << 1) - k_bigint_one }
}

///|
fn zigzag_decode(n : BigInt) -> BigInt {
  let shifted = n >> 1
  if (n & k_bigint_one) != k_bigint_zero { -shifted - k_bigint_one } else { shifted }
}

///|
/// Strict RFC 3629 UTF-8 validation and decoding into a MoonBit String.
fn strict_utf8_decode(bs : Bytes) -> String raise CodecErr {
  let buf = StringBuilder()
  let n = bs.length()
  let mut i = 0
  while i < n {
    let b0 = bs[i].to_int() & 0xff
    if b0 <= 0x7f {
      buf.write_char(Int::unsafe_to_char(b0))
      i = i + 1
    } else if b0 >= 0xc2 && b0 <= 0xdf {
      if i + 1 >= n {
        codec_err("truncated 2-byte UTF-8 sequence")
      }
      let b1 = bs[i + 1].to_int() & 0xff
      if (b1 & 0xc0) != 0x80 {
        codec_err("invalid UTF-8 continuation byte")
      }
      buf.write_char(Int::unsafe_to_char(((b0 & 0x1f) << 6) | (b1 & 0x3f)))
      i = i + 2
    } else if b0 >= 0xe0 && b0 <= 0xef {
      if i + 2 >= n {
        codec_err("truncated 3-byte UTF-8 sequence")
      }
      let b1 = bs[i + 1].to_int() & 0xff
      let b2 = bs[i + 2].to_int() & 0xff
      if (b1 & 0xc0) != 0x80 || (b2 & 0xc0) != 0x80 {
        codec_err("invalid UTF-8 continuation byte")
      }
      if (b0 == 0xe0 && b1 < 0xa0) || (b0 == 0xed && b1 > 0x9f) {
        codec_err("invalid or surrogate 3-byte UTF-8 sequence")
      }
      buf.write_char(
        Int::unsafe_to_char(
          ((b0 & 0x0f) << 12) | ((b1 & 0x3f) << 6) | (b2 & 0x3f),
        ),
      )
      i = i + 3
    } else if b0 >= 0xf0 && b0 <= 0xf4 {
      if i + 3 >= n {
        codec_err("truncated 4-byte UTF-8 sequence")
      }
      let b1 = bs[i + 1].to_int() & 0xff
      let b2 = bs[i + 2].to_int() & 0xff
      let b3 = bs[i + 3].to_int() & 0xff
      if (b1 & 0xc0) != 0x80 || (b2 & 0xc0) != 0x80 || (b3 & 0xc0) != 0x80 {
        codec_err("invalid UTF-8 continuation byte")
      }
      if (b0 == 0xf0 && b1 < 0x90) || (b0 == 0xf4 && b1 > 0x8f) {
        codec_err("invalid 4-byte UTF-8 codepoint range")
      }
      buf.write_char(
        Int::unsafe_to_char(
          ((b0 & 0x07) << 18) |
          ((b1 & 0x3f) << 12) |
          ((b2 & 0x3f) << 6) |
          (b3 & 0x3f),
        ),
      )
      i = i + 4
    } else {
      codec_err("invalid UTF-8 leading byte")
    }
  }
  buf.to_string()
}

///|
priv struct FlatReader {
  buffer : Bytes
  mut pos : Int
  mut used_bits : Int
}

///|
fn FlatReader::bit(self : FlatReader) -> Bool raise CodecErr {
  if self.pos >= self.buffer.length() {
    codec_err("unexpected end of FLAT input")
  }
  let mask = 128 >> self.used_bits
  let b = ((self.buffer[self.pos].to_int() & 0xff) & mask) != 0
  if self.used_bits == 7 {
    self.used_bits = 0
    self.pos = self.pos + 1
  } else {
    self.used_bits = self.used_bits + 1
  }
  b
}

///|
fn FlatReader::bits(self : FlatReader, n : Int) -> Int raise CodecErr {
  let mut res = 0
  for _i = 0; _i < n; _i = _i + 1 {
    res = (res << 1) | (if self.bit() { 1 } else { 0 })
  }
  res
}

///|
let k_max_flat_depth : Int = 2048

///|
fn FlatReader::word(self : FlatReader) -> Int raise CodecErr {
  let mut res = 0
  let mut shift = 0
  while true {
    let b = self.bits(8)
    let payload = b & 0x7f
    if shift == 28 && payload > 0x07 {
      codec_err("FLAT word overflows Int")
    }
    res = res | (payload << shift)
    if (b & 0x80) == 0 {
      break
    }
    shift = shift + 7
    if shift > 28 {
      codec_err("FLAT word overflows Int")
    }
  }
  res
}

///|
fn FlatReader::word_uint(self : FlatReader) -> UInt raise CodecErr {
  let mut res = 0U
  let mut shift = 0
  while true {
    let b = self.bits(8)
    let payload = b & 0x7f
    if shift == 28 && payload > 0x0f {
      codec_err("FLAT uint word overflows UInt")
    }
    res = res | (payload.reinterpret_as_uint() << shift)
    if (b & 0x80) == 0 {
      break
    }
    shift = shift + 7
    if shift > 28 {
      codec_err("FLAT uint word overflows UInt")
    }
  }
  res
}

///|
fn FlatReader::word_uint64(self : FlatReader) -> UInt64 raise CodecErr {
  let mut res = 0UL
  let mut shift = 0
  while true {
    let b = self.bits(8)
    let payload = b & 0x7f
    if shift == 63 && payload > 0x01 {
      codec_err("FLAT uint64 word overflows UInt64")
    }
    res = res | (payload.to_uint64() << shift)
    if (b & 0x80) == 0 {
      break
    }
    shift = shift + 7
    if shift > 63 {
      codec_err("FLAT uint64 word overflows UInt64")
    }
  }
  res
}

///|
fn FlatReader::big_word(self : FlatReader) -> BigInt raise CodecErr {
  let chunks : Array[Int] = []
  while true {
    let b = self.bits(8)
    chunks.push(b & 0x7f)
    if (b & 0x80) == 0 {
      break
    }
  }
  let mut acc = k_bigint_zero
  let mut i = chunks.length() - 1
  while i >= 0 {
    acc = (acc << 7) + @bigint.BigInt::from_int(chunks[i])
    i = i - 1
  }
  acc
}

///|
fn FlatReader::filler(self : FlatReader) -> Unit raise CodecErr {
  let max_zeros = 7 - self.used_bits
  for _i = 0; _i < max_zeros; _i = _i + 1 {
    if self.bit() {
      codec_err("misaligned FLAT filler")
    }
  }
  if !self.bit() {
    codec_err("invalid FLAT filler: expected terminating 1 bit")
  }
}

///|
fn FlatReader::bytes(self : FlatReader) -> Bytes raise CodecErr {
  self.filler()
  let out : Array[Byte] = []
  while true {
    if self.pos >= self.buffer.length() {
      codec_err("unexpected end of FLAT byte chunks")
    }
    let chunk_len = self.buffer[self.pos].to_int() & 0xff
    self.pos = self.pos + 1
    if chunk_len == 0 {
      break
    }
    if self.pos + chunk_len > self.buffer.length() {
      codec_err("unexpected end of FLAT byte chunk payload")
    }
    for i = 0; i < chunk_len; i = i + 1 {
      out.push(self.buffer[self.pos + i])
    }
    self.pos = self.pos + chunk_len
  }
  Bytes::from_array(out)
}

///|
fn parse_flat_type(
  tags : Array[Int],
  idx_ref : Ref[Int],
  depth : Int,
) -> PlutusType raise CodecErr {
  if depth > k_max_flat_depth {
    codec_err("FLAT nesting depth exceeds limit")
  }
  if idx_ref.val >= tags.length() {
    codec_err("truncated FLAT constant type tag list")
  }
  let tag = tags[idx_ref.val]
  idx_ref.val = idx_ref.val + 1
  match tag {
    0 => PlutusType::Integer
    1 => PlutusType::ByteString
    2 => PlutusType::String
    3 => PlutusType::Unit
    4 => PlutusType::Bool
    5 => PlutusType::List(parse_flat_type(tags, idx_ref, depth + 1))
    6 => {
      let fst = parse_flat_type(tags, idx_ref, depth + 1)
      let snd = parse_flat_type(tags, idx_ref, depth + 1)
      PlutusType::Pair(fst, snd)
    }
    7 => {
      if idx_ref.val >= tags.length() {
        codec_err("truncated FLAT type application")
      }
      let next_tag = tags[idx_ref.val]
      idx_ref.val = idx_ref.val + 1
      if next_tag == 5 {
        PlutusType::List(parse_flat_type(tags, idx_ref, depth + 1))
      } else if next_tag == 12 {
        PlutusType::Array(parse_flat_type(tags, idx_ref, depth + 1))
      } else if next_tag == 7 {
        if idx_ref.val >= tags.length() {
          codec_err("truncated FLAT nested type application")
        }
        let inner = tags[idx_ref.val]
        idx_ref.val = idx_ref.val + 1
        if inner == 6 {
          let fst = parse_flat_type(tags, idx_ref, depth + 1)
          let snd = parse_flat_type(tags, idx_ref, depth + 1)
          PlutusType::Pair(fst, snd)
        } else {
          codec_err("unknown FLAT nested type tag")
        }
      } else {
        codec_err("unknown FLAT applied type tag")
      }
    }
    8 => PlutusType::Data
    13 => PlutusType::Value
    _ => codec_err("unknown FLAT type tag")
  }
}

///|
fn decode_flat_constant_items(
  r : FlatReader,
  elem_t : PlutusType,
  depth : Int,
) -> Array[Constant] raise CodecErr {
  if depth > k_max_flat_depth {
    codec_err("FLAT nesting depth exceeds limit")
  }
  let items : Array[Constant] = []
  while r.bit() {
    items.push(decode_flat_constant_value(r, elem_t, depth + 1))
  }
  items
}

///|
fn decode_flat_value_constant(r : FlatReader) -> LedgerValue raise CodecErr {
  let entries : Array[LedgerCurrencyEntry] = []
  let mut prev_ccy : Bytes? = None
  let mut total_size = 0
  while r.bit() {
    let ccy = r.bytes()
    if ccy.length() > 32 {
      codec_err("FLAT Value currency exceeds 32 bytes")
    }
    match prev_ccy {
      Some(prev) =>
        if compare_bytes(prev, ccy) >= 0 {
          codec_err("FLAT Value currency keys not strictly ascending")
        }
      None => ()
    }
    prev_ccy = Some(ccy)
    let toks : Array[LedgerTokenEntry] = []
    let mut prev_tok : Bytes? = None
    while r.bit() {
      let tok = r.bytes()
      if tok.length() > 32 {
        codec_err("FLAT Value token name exceeds 32 bytes")
      }
      match prev_tok {
        Some(prev) =>
          if compare_bytes(prev, tok) >= 0 {
            codec_err("FLAT Value token keys not strictly ascending")
          }
        None => ()
      }
      prev_tok = Some(tok)
      let qty = zigzag_decode(r.big_word())
      if qty == k_bigint_zero || !is_valid_value_quantity(qty) {
        codec_err("FLAT Value quantity invalid")
      }
      toks.push({ name: tok, quantity: qty })
    }
    if toks.length() == 0 {
      codec_err("FLAT Value empty currency token list")
    }
    total_size = total_size + toks.length()
    entries.push({ currency: ccy, tokens: toks })
  }
  { entries, size: total_size }
}

///|
fn decode_flat_constant_value(
  r : FlatReader,
  typ : PlutusType,
  depth : Int,
) -> Constant raise CodecErr {
  if depth > k_max_flat_depth {
    codec_err("FLAT nesting depth exceeds limit")
  }
  match typ {
    Integer => Constant::Integer(zigzag_decode(r.big_word()))
    ByteString => Constant::ByteString(r.bytes())
    String => Constant::String(strict_utf8_decode(r.bytes()))
    Unit => Constant::Unit
    Bool => Constant::Boolean(r.bit())
    Data => {
      let cbor_reader : CborReader = { data: r.bytes(), pos: 0 }
      let pd = decode_cbor_item(cbor_reader, 0)
      if cbor_reader.pos != cbor_reader.data.length() {
        codec_err("trailing bytes after PlutusData CBOR")
      }
      Constant::Data(pd)
    }
    List(elem_t) =>
      Constant::ProtoList(elem_t, decode_flat_constant_items(r, elem_t, depth + 1))
    Array(elem_t) =>
      Constant::ProtoArray(elem_t, decode_flat_constant_items(r, elem_t, depth + 1))
    Pair(fst_t, snd_t) => {
      let fst = decode_flat_constant_value(r, fst_t, depth + 1)
      let snd = decode_flat_constant_value(r, snd_t, depth + 1)
      Constant::ProtoPair(fst_t, snd_t, fst, snd)
    }
    Value => Constant::Value(decode_flat_value_constant(r))
    _ => codec_err("unsupported FLAT constant type")
  }
}

///|
fn decode_flat_term_list(
  r : FlatReader,
  depth : Int,
) -> Array[Term] raise CodecErr {
  if depth > k_max_flat_depth {
    codec_err("FLAT nesting depth exceeds limit")
  }
  let items : Array[Term] = []
  while r.bit() {
    items.push(decode_flat_term(r, depth + 1))
  }
  items
}

///|
fn decode_flat_term(r : FlatReader, depth : Int) -> Term raise CodecErr {
  if depth > k_max_flat_depth {
    codec_err("FLAT nesting depth exceeds limit")
  }
  let tag = r.bits(4)
  match tag {
    0 => Term::Var(r.word())
    1 => Term::Delay(decode_flat_term(r, depth + 1))
    2 => Term::Lambda(decode_flat_term(r, depth + 1))
    3 => {
      let f = decode_flat_term(r, depth + 1)
      let a = decode_flat_term(r, depth + 1)
      Term::Apply(f, a)
    }
    4 => {
      let tags : Array[Int] = []
      while r.bit() {
        tags.push(r.bits(4))
      }
      let idx_ref : Ref[Int] = { val: 0 }
      let typ = parse_flat_type(tags, idx_ref, 0)
      if idx_ref.val != tags.length() {
        codec_err("trailing FLAT constant type tags")
      }
      Term::Constant(decode_flat_constant_value(r, typ, 0))
    }
    5 => Term::Force(decode_flat_term(r, depth + 1))
    6 => Term::Error
    7 => {
      let fn_tag = r.bits(7)
      match DefaultFunction::from_tag(fn_tag) {
        Some(f) => Term::Builtin(f)
        None => codec_err("unknown FLAT builtin tag: " + fn_tag.to_string())
      }
    }
    8 => {
      let ctag = r.word_uint64()
      Term::Constr(ctag, decode_flat_term_list(r, depth + 1))
    }
    9 => {
      let scrut = decode_flat_term(r, depth + 1)
      Term::Case(scrut, decode_flat_term_list(r, depth + 1))
    }
    _ => codec_err("invalid FLAT term tag: " + tag.to_string())
  }
}

///|
/// Decode a FLAT-encoded DeBruijn UPLC program.
pub fn decode_flat_program(bytes : Bytes) -> Result[Program, String] {
  try {
    let r : FlatReader = { buffer: bytes, pos: 0, used_bits: 0 }
    let major = r.word_uint()
    let minor = r.word_uint()
    let patch = r.word_uint()
    let term = decode_flat_term(r, 0)
    r.filler()
    if r.pos != r.buffer.length() || r.used_bits != 0 {
      codec_err("trailing bytes after FLAT program")
    }
    Ok({ version: { major, minor, patch }, term })
  } catch {
    Syntax(e) => Err(e)
    FreeVar(_, m) => Err(m)
  }
}
