///|
/// Pure MoonBit FLAT binary decoder for DeBruijn-indexed UPLC programs with explicit
/// finite admission limits, Plutus language/version gating, O(n) varint decoding,
/// strict filler alignment, and shared cumulative FLAT+CBOR resource budgets.

///|
#derive(Eq, Debug)
pub(all) struct FlatDecodeLimits {
  max_bytes : Int
  max_depth : Int
  max_nodes : Int
  max_type_tags : Int
  max_integer_bits : Int
  max_cbor_depth : Int
}

///|
pub fn FlatDecodeLimits::default() -> FlatDecodeLimits {
  {
    max_bytes: 262144,
    max_depth: 512,
    max_nodes: 200000,
    max_type_tags: 256,
    max_integer_bits: 65536,
    max_cbor_depth: 256,
  }
}

///|
#derive(Eq, Debug)
pub(all) enum FlatDecodeError {
  InputTooLarge(Int, Int)
  NestingDepthExceeded(Int)
  NodeCountExceeded(Int)
  TypeTagLimitExceeded(Int)
  IntegerBitWidthExceeded(Int)
  ByteBudgetExceeded(Int)
  InvalidVersion(Version)
  UnsupportedConstructForVersion(String, Version)
  UnsupportedBuiltinForLanguage(String, PlutusVersion)
  InvalidVarint(String)
  MisalignedFiller(String)
  TrailingBytes(Int)
  TrailingTypeTags(Int)
  InvalidUtf8(String)
  InvalidCborData(String)
  MalformedEncoding(String)
}

///|
pub fn FlatDecodeError::to_message(self : FlatDecodeError) -> String {
  match self {
    InputTooLarge(got, max) =>
      "FLAT input length " +
      got.to_string() +
      " exceeds limit " +
      max.to_string()
    NestingDepthExceeded(max) =>
      "FLAT nesting depth exceeds limit " + max.to_string()
    NodeCountExceeded(max) =>
      "FLAT AST/data node count exceeds limit " + max.to_string()
    TypeTagLimitExceeded(max) =>
      "FLAT constant type-tag length exceeds limit " + max.to_string()
    IntegerBitWidthExceeded(max) =>
      "FLAT integer bit-width exceeds limit " + max.to_string()
    ByteBudgetExceeded(max) =>
      "FLAT cumulative byte budget exceeds limit " + max.to_string()
    InvalidVersion(v) =>
      "unsupported UPLC program version " +
      v.major.to_string() +
      "." +
      v.minor.to_string() +
      "." +
      v.patch.to_string()
    UnsupportedConstructForVersion(name, v) =>
      name +
      " is not allowed in UPLC version " +
      v.major.to_string() +
      "." +
      v.minor.to_string() +
      "." +
      v.patch.to_string()
    UnsupportedBuiltinForLanguage(name, lang) =>
      "builtin " + name + " is not allowed in " + lang.to_string()
    InvalidVarint(m) => "invalid FLAT varint: " + m
    MisalignedFiller(m) => "invalid FLAT filler: " + m
    TrailingBytes(rem) =>
      "trailing bytes after FLAT program (" + rem.to_string() + " bytes)"
    TrailingTypeTags(rem) =>
      "trailing FLAT constant type tags (" + rem.to_string() + " tags)"
    InvalidUtf8(m) => "invalid UTF-8: " + m
    InvalidCborData(m) => "invalid PlutusData CBOR: " + m
    MalformedEncoding(m) => m
  }
}

///|
fn PlutusVersion::to_string(self : PlutusVersion) -> String {
  match self {
    V1 => "PlutusV1"
    V2 => "PlutusV2"
    V3 => "PlutusV3"
  }
}

///|
priv suberror FlatErr {
  Decode(FlatDecodeError)
}

///|
fn[T] flat_err(e : FlatDecodeError) -> T raise FlatErr {
  raise Decode(e)
}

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
  mut pos : Int32
  mut used_bits : Int32
  limits : FlatDecodeLimits
  budget : DecodeBudget
  language : PlutusVersion
  variant : BuiltinVariant
  mut version : Version
}

///|
fn FlatReader::consume_node(self : FlatReader) -> Unit raise FlatErr {
  if self.budget.nodes_used >= self.budget.max_nodes {
    flat_err(NodeCountExceeded(self.limits.max_nodes))
  }
  self.budget.nodes_used = self.budget.nodes_used + 1
}

///|
fn FlatReader::consume_bytes(self : FlatReader, n : Int) -> Unit raise FlatErr {
  if n < 0 || n > self.budget.max_bytes - self.budget.bytes_used {
    flat_err(ByteBudgetExceeded(self.limits.max_bytes))
  }
  self.budget.bytes_used = self.budget.bytes_used + n
}

///|
fn FlatReader::check_depth(self : FlatReader, depth : Int) -> Unit raise FlatErr {
  if depth > self.limits.max_depth {
    flat_err(NestingDepthExceeded(self.limits.max_depth))
  }
}

///|
fn FlatReader::bit(self : FlatReader) -> Bool raise FlatErr {
  if self.pos < 0 || self.pos >= self.buffer.length() {
    flat_err(MalformedEncoding("unexpected end of FLAT input"))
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
fn FlatReader::bits(self : FlatReader, n : Int) -> Int raise FlatErr {
  let mut res = 0
  for _i = 0; _i < n; _i = _i + 1 {
    res = (res << 1) | (if self.bit() { 1 } else { 0 })
  }
  res
}

///|
fn FlatReader::word(self : FlatReader) -> Int raise FlatErr {
  let mut res = 0
  let mut shift = 0
  while true {
    let b = self.bits(8)
    let payload = b & 0x7f
    if shift == 28 && payload > 0x07 {
      flat_err(InvalidVarint("FLAT word overflows Int"))
    }
    res = res | (payload << shift)
    if (b & 0x80) == 0 {
      break
    }
    if shift >= 28 {
      flat_err(InvalidVarint("FLAT word overflows Int"))
    }
    shift = shift + 7
  }
  res
}

///|
fn FlatReader::word_uint(self : FlatReader) -> UInt raise FlatErr {
  let mut res = 0U
  let mut shift = 0
  while true {
    let b = self.bits(8)
    let payload = b & 0x7f
    if shift == 28 && payload > 0x0f {
      flat_err(InvalidVarint("FLAT uint word overflows UInt"))
    }
    res = res | (payload.reinterpret_as_uint() << shift)
    if (b & 0x80) == 0 {
      break
    }
    if shift >= 28 {
      flat_err(InvalidVarint("FLAT uint word overflows UInt"))
    }
    shift = shift + 7
  }
  res
}

///|
fn FlatReader::word_uint64(self : FlatReader) -> UInt64 raise FlatErr {
  let mut res = 0UL
  let mut shift = 0
  while true {
    let b = self.bits(8)
    let payload = b & 0x7f
    if shift == 63 && payload > 0x01 {
      flat_err(InvalidVarint("FLAT uint64 word overflows UInt64"))
    }
    res = res | (payload.to_uint64() << shift)
    if (b & 0x80) == 0 {
      break
    }
    if shift >= 63 {
      flat_err(InvalidVarint("FLAT uint64 word overflows UInt64"))
    }
    shift = shift + 7
  }
  res
}

///|
/// Linear-time O(k) FLAT arbitrary-precision varint decoder with strict bit-width bound.
fn FlatReader::big_word(self : FlatReader) -> BigInt raise FlatErr {
  let max_bits = self.limits.max_integer_bits
  // Allow +1 bit for zigzag encoding; cap total chunks to reject padded-zero varint bombs.
  let max_chunks = (max_bits + 7) / 7 + 1
  let chunks : Array[Int] = []
  while true {
    let b = self.bits(8)
    chunks.push(b & 0x7f)
    if chunks.length() > max_chunks {
      flat_err(IntegerBitWidthExceeded(max_bits))
    }
    if (b & 0x80) == 0 {
      break
    }
  }
  // Pack 7-bit LSB-first chunks into little-endian bytes in O(k) time.
  let le_bytes : Array[Byte] = []
  let mut bit_buf = 0
  let mut bit_cnt = 0
  for c in chunks {
    bit_buf = bit_buf | (c << bit_cnt)
    bit_cnt = bit_cnt + 7
    while bit_cnt >= 8 {
      le_bytes.push((bit_buf & 0xff).to_byte())
      bit_buf = bit_buf >> 8
      bit_cnt = bit_cnt - 8
    }
  }
  if bit_cnt > 0 && bit_buf != 0 {
    le_bytes.push((bit_buf & 0xff).to_byte())
  }
  while le_bytes.length() > 0 && le_bytes[le_bytes.length() - 1] == b'\x00' {
    ignore(le_bytes.pop())
  }
  let n = le_bytes.length()
  if n == 0 {
    return k_bigint_zero
  }
  let be_bytes = Bytes::makei(n, fn(i) { le_bytes[n - 1 - i] })
  let res = @bigint.BigInt::from_octets(be_bytes[:])
  if res.bit_length() > max_bits + 1 {
    flat_err(IntegerBitWidthExceeded(max_bits))
  }
  res
}

///|
fn FlatReader::filler(self : FlatReader) -> Unit raise FlatErr {
  let max_zeros = 7 - self.used_bits
  for _i = 0; _i < max_zeros; _i = _i + 1 {
    if self.bit() {
      flat_err(MisalignedFiller("non-zero padding bit before terminator"))
    }
  }
  if !self.bit() {
    flat_err(MisalignedFiller("expected terminating 1 bit at byte boundary"))
  }
  if self.used_bits != 0 {
    flat_err(MisalignedFiller("reader not byte-aligned after filler"))
  }
}

///|
fn FlatReader::bytes(self : FlatReader) -> Bytes raise FlatErr {
  self.filler()
  if self.used_bits != 0 {
    flat_err(MisalignedFiller("bytes() requires byte alignment after filler"))
  }
  let out : Array[Byte] = []
  while true {
    if self.pos < 0 || self.pos >= self.buffer.length() {
      flat_err(MalformedEncoding("unexpected end of FLAT byte chunks"))
    }
    let chunk_len = self.buffer[self.pos].to_int() & 0xff
    self.pos = self.pos + 1
    if chunk_len == 0 {
      break
    }
    if chunk_len > self.buffer.length() - self.pos {
      flat_err(MalformedEncoding("unexpected end of FLAT byte chunk payload"))
    }
    self.consume_bytes(chunk_len)
    for i = 0; i < chunk_len; i = i + 1 {
      out.push(self.buffer[self.pos + i])
    }
    self.pos = self.pos + chunk_len
  }
  Bytes::from_array(out)
}

///|
fn parse_flat_type(
  r : FlatReader,
  tags : Array[Int],
  idx_ref : Ref[Int],
  depth : Int,
) -> PlutusType raise FlatErr {
  r.check_depth(depth)
  r.consume_node()
  if idx_ref.val >= tags.length() {
    flat_err(MalformedEncoding("truncated FLAT constant type tag list"))
  }
  let tag = tags[idx_ref.val]
  idx_ref.val = idx_ref.val + 1
  match tag {
    0 => PlutusType::Integer
    1 => PlutusType::ByteString
    2 => PlutusType::String
    3 => PlutusType::Unit
    4 => PlutusType::Bool
    5 => PlutusType::List(parse_flat_type(r, tags, idx_ref, depth + 1))
    6 => {
      let fst = parse_flat_type(r, tags, idx_ref, depth + 1)
      let snd = parse_flat_type(r, tags, idx_ref, depth + 1)
      PlutusType::Pair(fst, snd)
    }
    7 => {
      if idx_ref.val >= tags.length() {
        flat_err(MalformedEncoding("truncated FLAT type application"))
      }
      let next_tag = tags[idx_ref.val]
      idx_ref.val = idx_ref.val + 1
      if next_tag == 5 {
        PlutusType::List(parse_flat_type(r, tags, idx_ref, depth + 1))
      } else if next_tag == 12 {
        PlutusType::Array(parse_flat_type(r, tags, idx_ref, depth + 1))
      } else if next_tag == 7 {
        if idx_ref.val >= tags.length() {
          flat_err(MalformedEncoding("truncated FLAT nested type application"))
        }
        let inner = tags[idx_ref.val]
        idx_ref.val = idx_ref.val + 1
        if inner == 6 {
          let fst = parse_flat_type(r, tags, idx_ref, depth + 1)
          let snd = parse_flat_type(r, tags, idx_ref, depth + 1)
          PlutusType::Pair(fst, snd)
        } else {
          flat_err(MalformedEncoding("unknown FLAT nested type tag"))
        }
      } else {
        flat_err(MalformedEncoding("unknown FLAT applied type tag"))
      }
    }
    8 => PlutusType::Data
    13 => PlutusType::Value
    _ => flat_err(MalformedEncoding("unknown FLAT type tag"))
  }
}

///|
fn decode_flat_constant_items(
  r : FlatReader,
  elem_t : PlutusType,
  depth : Int,
) -> Array[Constant] raise FlatErr {
  r.check_depth(depth)
  let items : Array[Constant] = []
  while r.bit() {
    items.push(decode_flat_constant_value(r, elem_t, depth + 1))
  }
  items
}

///|
fn decode_flat_value_constant(r : FlatReader) -> LedgerValue raise FlatErr {
  let entries : Array[LedgerCurrencyEntry] = []
  let mut prev_ccy : Bytes? = None
  let mut total_size = 0
  while r.bit() {
    r.consume_node()
    let ccy = r.bytes()
    if ccy.length() > 32 {
      flat_err(MalformedEncoding("FLAT Value currency exceeds 32 bytes"))
    }
    match prev_ccy {
      Some(prev) =>
        if compare_bytes(prev, ccy) >= 0 {
          flat_err(
            MalformedEncoding("FLAT Value currency keys not strictly ascending"),
          )
        }
      None => ()
    }
    prev_ccy = Some(ccy)
    let toks : Array[LedgerTokenEntry] = []
    let mut prev_tok : Bytes? = None
    while r.bit() {
      r.consume_node()
      let tok = r.bytes()
      if tok.length() > 32 {
        flat_err(MalformedEncoding("FLAT Value token name exceeds 32 bytes"))
      }
      match prev_tok {
        Some(prev) =>
          if compare_bytes(prev, tok) >= 0 {
            flat_err(
              MalformedEncoding("FLAT Value token keys not strictly ascending"),
            )
          }
        None => ()
      }
      prev_tok = Some(tok)
      let qty = zigzag_decode(r.big_word())
      if qty == k_bigint_zero || !is_valid_value_quantity(qty) {
        flat_err(MalformedEncoding("FLAT Value quantity invalid"))
      }
      toks.push({ name: tok, quantity: qty })
    }
    if toks.length() == 0 {
      flat_err(MalformedEncoding("FLAT Value empty currency token list"))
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
) -> Constant raise FlatErr {
  r.check_depth(depth)
  r.consume_node()
  match typ {
    Integer => {
      let decoded = zigzag_decode(r.big_word())
      let mag_bits = if decoded < k_bigint_zero {
        (-decoded).bit_length()
      } else {
        decoded.bit_length()
      }
      if mag_bits > r.limits.max_integer_bits {
        flat_err(IntegerBitWidthExceeded(r.limits.max_integer_bits))
      }
      Constant::Integer(decoded)
    }
    ByteString => Constant::ByteString(r.bytes())
    String => {
      let bs = r.bytes()
      try {
        Constant::String(strict_utf8_decode(bs))
      } catch {
        Syntax(e) => flat_err(InvalidUtf8(e))
        FreeVar(_, m) => flat_err(InvalidUtf8(m))
      }
    }
    Unit => Constant::Unit
    Bool => Constant::Boolean(r.bit())
    Data => {
      let raw_cbor = r.bytes()
      // Share the exact same cumulative DecodeBudget between FLAT and embedded CBOR Data,
      // while enforcing both `max_cbor_depth` and `flat_depth + cbor_depth <= max_depth`.
      let cbor_start_depth = if r.limits.max_cbor_depth < r.limits.max_depth &&
        depth < r.limits.max_depth - r.limits.max_cbor_depth {
        r.limits.max_depth - r.limits.max_cbor_depth
      } else {
        depth
      }
      let cbor_reader : CborReader = {
        data: raw_cbor,
        pos: 0,
        budget: r.budget,
      }
      let pd_res : Result[PlutusData, String] = try {
        Ok(decode_cbor_item(cbor_reader, cbor_start_depth))
      } catch {
        Syntax(e) => Err(e)
        FreeVar(_, m) => Err(m)
      }
      let pd = match pd_res {
        Ok(d) => d
        Err(e) => flat_err(InvalidCborData(e))
      }
      if cbor_reader.pos != cbor_reader.data.length() {
        flat_err(InvalidCborData("trailing bytes after PlutusData CBOR"))
      }
      Constant::Data(pd)
    }
    List(elem_t) =>
      Constant::ProtoList(
        elem_t,
        decode_flat_constant_items(r, elem_t, depth + 1),
      )
    Array(elem_t) =>
      Constant::ProtoArray(
        elem_t,
        decode_flat_constant_items(r, elem_t, depth + 1),
      )
    Pair(fst_t, snd_t) => {
      let fst = decode_flat_constant_value(r, fst_t, depth + 1)
      let snd = decode_flat_constant_value(r, snd_t, depth + 1)
      Constant::ProtoPair(fst_t, snd_t, fst, snd)
    }
    Value => Constant::Value(decode_flat_value_constant(r))
    _ => flat_err(MalformedEncoding("unsupported FLAT constant type"))
  }
}

///|
fn decode_flat_term_list(
  r : FlatReader,
  depth : Int,
) -> Array[Term] raise FlatErr {
  r.check_depth(depth)
  let items : Array[Term] = []
  while r.bit() {
    items.push(decode_flat_term(r, depth + 1))
  }
  items
}

///|
fn decode_flat_term(r : FlatReader, depth : Int32) -> Term raise FlatErr {
  r.check_depth(depth)
  r.consume_node()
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
      let tags : Array[Int32] = []
      while r.bit() {
        if tags.length() >= r.limits.max_type_tags {
          flat_err(TypeTagLimitExceeded(r.limits.max_type_tags))
        }
        tags.push(r.bits(4))
      }
      let idx_ref : Ref[Int32] = { val: 0, }
      let typ = parse_flat_type(r, tags, idx_ref, depth + 1)
      if idx_ref.val != tags.length() {
        flat_err(TrailingTypeTags(tags.length() - idx_ref.val))
      }
      if !r.language.allows_constant_type(typ) {
        flat_err(UnsupportedConstructForVersion("constant type", r.version))
      }
      Term::Constant(decode_flat_constant_value(r, typ, depth + 1))
    }
    5 => Term::Force(decode_flat_term(r, depth + 1))
    6 => Term::Error
    7 => {
      let fn_tag = r.bits(7)
      match DefaultFunction::from_tag(fn_tag) {
        Some(f) => {
          if !r.variant.admits_builtin(r.language, f) {
            flat_err(UnsupportedBuiltinForLanguage(f.name(), r.language))
          }
          Term::Builtin(f)
        }
        None =>
          flat_err(
            MalformedEncoding("unknown FLAT builtin tag: " + fn_tag.to_string()),
          )
      }
    }
    8 => {
      if !r.language.allows_sop() || !r.version.supports_sop() {
        flat_err(UnsupportedConstructForVersion("constr", r.version))
      }
      let ctag = r.word_uint64()
      Term::Constr(ctag, decode_flat_term_list(r, depth + 1))
    }
    9 => {
      if !r.language.allows_sop() || !r.version.supports_sop() {
        flat_err(UnsupportedConstructForVersion("case", r.version))
      }
      let scrut = decode_flat_term(r, depth + 1)
      Term::Case(scrut, decode_flat_term_list(r, depth + 1))
    }
    _ =>
      flat_err(MalformedEncoding("invalid FLAT term tag: " + tag.to_string()))
  }
}

///|
/// The first variable of `term` whose de Bruijn index is 0 or is larger than the
/// number of enclosing `lam` binders, if one exists.
fn first_free_var(term : Term) -> Int32? {
  let stack : Array[(Term, Int32)] = [(term, 0)]
  while true {
    match stack.pop() {
      None => break
      Some((t, binders)) =>
        match t {
          Var(i) => if i < 1 || i > binders { return Some(i) }
          Lambda(body) => stack.push((body, binders + 1))
          Delay(inner) | Force(inner) => stack.push((inner, binders))
          Apply(f, a) => {
            stack.push((a, binders))
            stack.push((f, binders))
          }
          Constr(_, fields) =>
            for i = fields.length() - 1; i >= 0; i = i - 1 {
              stack.push((fields[i], binders))
            }
          Case(scrut, branches) => {
            for i = branches.length() - 1; i >= 0; i = i - 1 {
              stack.push((branches[i], binders))
            }
            stack.push((scrut, binders))
          }
          Constant(_) | Builtin(_) | Error => ()
        }
    }
  }
  None
}

///|
/// Strictly decode a FLAT-encoded DeBruijn UPLC program under explicit finite admission limits
/// and Plutus language profile, returning a structured `FlatDecodeError` on every violation.
pub fn decode_flat_program_strict(
  bytes : Bytes,
  language~ : PlutusVersion = V3,
  limits~ : FlatDecodeLimits = FlatDecodeLimits::default(),
) -> Result[Program, FlatDecodeError] {
  decode_flat_variant(bytes, language, limits, Conway)
}

///|
/// Decode upstream test files with the integer limit bounded by the input cap.
pub fn decode_upstream_test_program(bytes : Bytes) -> Result[Program, String] {
  let limits = FlatDecodeLimits::default()
  match
    decode_flat_variant(
      bytes,
      V3,
      { ..limits, max_integer_bits: limits.max_bytes * 8, },
      VariantG,
    ) {
    Ok(p) => Ok(p)
    Err(e) => Err(e.to_message())
  }
}

///|
fn decode_flat_variant(
  bytes : Bytes,
  language : PlutusVersion,
  limits : FlatDecodeLimits,
  variant : BuiltinVariant,
) -> Result[Program, FlatDecodeError] {
  if bytes.length() > limits.max_bytes {
    return Err(InputTooLarge(bytes.length(), limits.max_bytes))
  }
  try {
    let budget = DecodeBudget::new(
      limits.max_bytes,
      limits.max_nodes,
      limits.max_depth,
      limits.max_integer_bits,
    )
    let r : FlatReader = {
      buffer: bytes,
      pos: 0,
      used_bits: 0,
      limits,
      budget,
      language,
      variant,
      version: Version::v1_0_0(),
    }
    let major = r.word_uint()
    let minor = r.word_uint()
    let patch = r.word_uint()
    let version : Version = { major, minor, patch, }
    if !variant.admits_version(language, version) {
      return Err(InvalidVersion(version))
    }
    r.version = version
    let term = decode_flat_term(r, 0)
    r.filler()
    if r.pos != r.buffer.length() || r.used_bits != 0 {
      return Err(TrailingBytes(r.buffer.length() - r.pos))
    }
    // Upstream refuses an open term when it decodes a script.
    if variant is VariantG {
      match first_free_var(term) {
        Some(idx) =>
          return Err(
            MalformedEncoding("free variable: index " + idx.to_string()),
          )
        None => ()
      }
    }
    Ok({ version, term, })
  } catch {
    Decode(e) => Err(e)
  }
}

///|
/// Decode a FLAT-encoded DeBruijn UPLC program under default Plutus V3 admission limits.
pub fn decode_flat_program(bytes : Bytes) -> Result[Program, String] {
  match decode_flat_program_strict(bytes, language=V3, limits=FlatDecodeLimits::default()) {
    Ok(prog) => Ok(prog)
    Err(e) => Err(e.to_message())
  }
}
