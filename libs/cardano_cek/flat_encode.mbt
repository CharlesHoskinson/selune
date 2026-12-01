///|
/// Pure MoonBit FLAT binary encoder for DeBruijn-indexed UPLC programs.

///|
priv struct FlatWriter {
  buf : Array[Byte]
  mut current_byte : Int
  mut used_bits : Int
}

///|
fn FlatWriter::new() -> FlatWriter {
  { buf: [], current_byte: 0, used_bits: 0 }
}

///|
fn FlatWriter::bit(self : FlatWriter, val : Bool) -> Unit {
  if val {
    self.current_byte = self.current_byte | (128 >> self.used_bits)
  }
  if self.used_bits == 7 {
    self.buf.push(self.current_byte.to_byte())
    self.current_byte = 0
    self.used_bits = 0
  } else {
    self.used_bits = self.used_bits + 1
  }
}

///|
fn FlatWriter::bits(self : FlatWriter, n : Int, val : Int) -> Unit {
  let mut i = n
  while i > 0 {
    i = i - 1
    self.bit(((val >> i) & 1) != 0)
  }
}

///|
fn FlatWriter::word_uint(self : FlatWriter, val : UInt) -> Unit {
  let mut v = val
  while true {
    let chunk = (v & 0x7fU).reinterpret_as_int()
    v = v >> 7
    if v == 0U {
      self.bits(8, chunk)
      break
    } else {
      self.bits(8, chunk | 0x80)
    }
  }
}

///|
fn FlatWriter::word_uint64(self : FlatWriter, val : UInt64) -> Unit {
  let mut v = val
  while true {
    let chunk = (v & 0x7fUL).to_int()
    v = v >> 7
    if v == 0UL {
      self.bits(8, chunk)
      break
    } else {
      self.bits(8, chunk | 0x80)
    }
  }
}

///|
fn FlatWriter::big_word(self : FlatWriter, val : BigInt) -> Unit {
  if val == k_bigint_zero {
    self.bits(8, 0)
    return
  }
  let mask = @bigint.BigInt::from_int(0x7f)
  let chunks : Array[Int] = []
  let mut cur = val
  while cur > k_bigint_zero {
    chunks.push((cur & mask).to_int())
    cur = cur >> 7
  }
  let len = chunks.length()
  for i = 0; i < len; i = i + 1 {
    self.bits(8, if i < len - 1 { chunks[i] | 0x80 } else { chunks[i] })
  }
}

///|
fn FlatWriter::filler(self : FlatWriter) -> Unit {
  if self.used_bits == 0 {
    self.buf.push((0x01).to_byte())
  } else {
    let remaining = 8 - self.used_bits
    for _i = 0; _i < remaining - 1; _i = _i + 1 {
      self.bit(false)
    }
    self.bit(true)
  }
}

///|
fn FlatWriter::bytes(self : FlatWriter, data : Bytes) -> Unit {
  self.filler()
  let len = data.length()
  let mut offset = 0
  while offset < len {
    let rem = len - offset
    let chunk_len = if rem > 255 { 255 } else { rem }
    self.buf.push(chunk_len.to_byte())
    for i = 0; i < chunk_len; i = i + 1 {
      self.buf.push(data[offset + i])
    }
    offset = offset + chunk_len
  }
  self.buf.push((0).to_byte())
}

///|
fn encode_flat_type_tag(w : FlatWriter, tag : Int) -> Unit {
  w.bit(true)
  w.bits(4, tag)
}

///|
fn encode_flat_type_tags(
  w : FlatWriter,
  typ : PlutusType,
) -> Unit raise CodecErr {
  match typ {
    Integer => encode_flat_type_tag(w, 0)
    ByteString => encode_flat_type_tag(w, 1)
    String => encode_flat_type_tag(w, 2)
    Unit => encode_flat_type_tag(w, 3)
    Bool => encode_flat_type_tag(w, 4)
    Data => encode_flat_type_tag(w, 8)
    Value => encode_flat_type_tag(w, 13)
    List(inner) => {
      encode_flat_type_tag(w, 7)
      encode_flat_type_tag(w, 5)
      encode_flat_type_tags(w, inner)
    }
    Array(inner) => {
      encode_flat_type_tag(w, 7)
      encode_flat_type_tag(w, 12)
      encode_flat_type_tags(w, inner)
    }
    Pair(fst, snd) => {
      encode_flat_type_tag(w, 7)
      encode_flat_type_tag(w, 7)
      encode_flat_type_tag(w, 6)
      encode_flat_type_tags(w, fst)
      encode_flat_type_tags(w, snd)
    }
    _ => codec_err("unsupported constant type for FLAT encoding")
  }
}

///|
fn encode_flat_constant_value(
  w : FlatWriter,
  con : Constant,
) -> Unit raise CodecErr {
  match con {
    Integer(n) => w.big_word(zigzag_encode(n))
    ByteString(bs) => w.bytes(bs)
    String(s) => w.bytes(@utf8.encode(s))
    Unit => ()
    Boolean(b) => w.bit(b)
    Data(pd) =>
      match encode_plutus_data_cbor_checked(pd) {
        Ok(bs) => w.bytes(bs)
        Err(e) => codec_err(e)
      }
    ProtoList(_, items) | ProtoArray(_, items) => {
      for item in items {
        w.bit(true)
        encode_flat_constant_value(w, item)
      }
      w.bit(false)
    }
    ProtoPair(_, _, fst, snd) => {
      encode_flat_constant_value(w, fst)
      encode_flat_constant_value(w, snd)
    }
    Value(lv) => {
      for ce in lv.entries {
        w.bit(true)
        w.bytes(ce.currency)
        for te in ce.tokens {
          w.bit(true)
          w.bytes(te.name)
          w.big_word(zigzag_encode(te.quantity))
        }
        w.bit(false)
      }
      w.bit(false)
    }
    _ => codec_err("unsupported constant value for FLAT encoding")
  }
}

///|
fn encode_flat_term_list(
  w : FlatWriter,
  terms : Array[Term],
) -> Unit raise CodecErr {
  for t in terms {
    w.bit(true)
    encode_flat_term(w, t)
  }
  w.bit(false)
}

///|
fn encode_flat_term(w : FlatWriter, term : Term) -> Unit raise CodecErr {
  match term {
    Var(idx) => {
      if idx < 0 {
        codec_err("FLAT Var requires non-negative DeBruijn index")
      }
      w.bits(4, 0)
      w.word_uint(idx.reinterpret_as_uint())
    }
    Delay(body) => {
      w.bits(4, 1)
      encode_flat_term(w, body)
    }
    Lambda(body) => {
      w.bits(4, 2)
      encode_flat_term(w, body)
    }
    Apply(f, a) => {
      w.bits(4, 3)
      encode_flat_term(w, f)
      encode_flat_term(w, a)
    }
    Constant(c) => {
      w.bits(4, 4)
      encode_flat_type_tags(w, c.type_of())
      w.bit(false)
      encode_flat_constant_value(w, c)
    }
    Force(body) => {
      w.bits(4, 5)
      encode_flat_term(w, body)
    }
    Error => w.bits(4, 6)
    Builtin(f) => {
      w.bits(4, 7)
      w.bits(7, f.to_tag())
    }
    Constr(tag, fields) => {
      w.bits(4, 8)
      w.word_uint64(tag)
      encode_flat_term_list(w, fields)
    }
    Case(scrut, branches) => {
      w.bits(4, 9)
      encode_flat_term(w, scrut)
      encode_flat_term_list(w, branches)
    }
  }
}

///|
/// Encode a DeBruijn-indexed UPLC program into FLAT binary format.
pub fn encode_flat_program(program : Program) -> Result[Bytes, String] {
  try {
    let w = FlatWriter::new()
    w.word_uint(program.version.major)
    w.word_uint(program.version.minor)
    w.word_uint(program.version.patch)
    encode_flat_term(w, program.term)
    w.filler()
    Ok(Bytes::from_array(w.buf))
  } catch {
    Syntax(e) => Err(e)
    FreeVar(_, m) => Err(m)
  }
}
