///|
/// Domain-separated versioned transcript framer (`SCR-008`, `SCR-017`).
///
/// Frames the domain magic, protocol ID, version, suite wire tag, role,
/// message type, field count, and every `(label, payload)` field with strict
/// minimal-length boundaries so changing any header component or moving a
/// single byte across any field boundary alters the framed bytes and digest.

///|
/// 16-byte fixed domain separation magic for Selune v1 canonical transcripts.
pub let transcript_domain_magic : Bytes = b"SELUNE-TX-V1\x00\x00\x00\x01"

///|
#derive(Eq, Debug)
pub(all) struct TranscriptField {
  label : String
  payload : Bytes
}

///|
#derive(Eq, Debug)
pub struct Transcript {
  priv header : @ct.TranscriptHeader
  priv fields : Array[TranscriptField]
}

///|
pub fn Transcript::new(header : @ct.TranscriptHeader) -> Transcript {
  { header, fields: [], }
}

///|
pub fn Transcript::from_parts(
  header : @ct.TranscriptHeader,
  fields : Array[TranscriptField],
) -> Transcript {
  let copy : Array[TranscriptField] = Array(capacity=fields.length())
  for f in fields {
    copy.push(f)
  }
  { header, fields: copy, }
}

///|
pub fn Transcript::header(self : Transcript) -> @ct.TranscriptHeader {
  self.header
}

///|
pub fn Transcript::fields(self : Transcript) -> Array[TranscriptField] {
  let copy : Array[TranscriptField] = Array(capacity=self.fields.length())
  for f in self.fields {
    copy.push(f)
  }
  copy
}

///|
pub fn Transcript::clone(self : Transcript) -> Transcript {
  Transcript::from_parts(self.header, self.fields)
}

///|
pub fn Transcript::with_protocol_id(
  self : Transcript,
  protocol_id : String,
) -> Transcript {
  Transcript::from_parts({ ..self.header, protocol_id, }, self.fields)
}

///|
pub fn Transcript::with_version(
  self : Transcript,
  version : Int32,
) -> Transcript {
  Transcript::from_parts({ ..self.header, version, }, self.fields)
}

///|
pub fn Transcript::with_suite(
  self : Transcript,
  suite : @ct.CryptoSuite,
) -> Transcript {
  Transcript::from_parts({ ..self.header, suite, }, self.fields)
}

///|
pub fn Transcript::with_role(self : Transcript, role : String) -> Transcript {
  Transcript::from_parts({ ..self.header, role, }, self.fields)
}

///|
pub fn Transcript::with_message_type(
  self : Transcript,
  message_type : String,
) -> Transcript {
  Transcript::from_parts({ ..self.header, message_type, }, self.fields)
}

///|
pub fn Transcript::append_bytes(
  self : Transcript,
  label : String,
  payload : Bytes,
) -> Unit {
  self.fields.push({ label, payload, })
}

///|
pub fn Transcript::append_text(
  self : Transcript,
  label : String,
  text : String,
) -> Unit raise CodecError {
  self.fields.push({ label, payload: utf8_encode_strict(text), })
}

///|
pub fn Transcript::append_u32(
  self : Transcript,
  label : String,
  value : UInt32,
) -> Unit {
  self.fields.push({ label, payload: encode_u32_be(value), })
}

///|
pub fn Transcript::append_u64(
  self : Transcript,
  label : String,
  value : UInt64,
) -> Unit {
  self.fields.push({ label, payload: encode_u64_be(value), })
}

///|
pub fn Transcript::append_digest32(
  self : Transcript,
  label : String,
  digest : @ct.Digest32,
) -> Unit {
  self.fields.push({ label, payload: digest.to_bytes(), })
}

///|
pub fn Transcript::append_canonical(
  self : Transcript,
  label : String,
  value : CanonicalValue,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> Unit raise CodecError {
  let encoded = encode_canonical(value, ceiling~)
  self.fields.push({ label, payload: encoded, })
}

///|
/// Encode the transcript into canonical, unambiguously framed bytes.
pub fn Transcript::frame(
  self : Transcript,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> Bytes raise CodecError {
  if self.header.version < 0 {
    raise CodecError::invalid_encoding(
      0, "transcript version must be non-negative",
    )
  }
  if ceiling.max_bytes < 0 {
    raise CodecError::size_limit_exceeded(0, "negative max_bytes ceiling")
  }
  if ceiling.max_items < 0 {
    raise CodecError::size_limit_exceeded(0, "negative max_items ceiling")
  }
  let writer = CanonicalWriter::new(ceiling~)
  writer.write_raw_bytes(transcript_domain_magic)
  writer.write_text(self.header.protocol_id)
  writer.write_u32_be(self.header.version.reinterpret_as_uint())
  writer.write_u8(self.header.suite.wire_tag().to_byte())
  writer.write_text(self.header.role)
  writer.write_text(self.header.message_type)
  writer.charge_items(self.fields.length())
  writer.write_length(self.fields.length())
  for f in self.fields {
    writer.write_text(f.label)
    writer.write_bytes(f.payload)
  }
  writer.to_bytes()
}

///|
/// Compute the pure-MoonBit SHA-256 digest of the framed transcript bytes.
pub fn Transcript::digest(
  self : Transcript,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> @ct.Digest32 raise CodecError {
  sha256_digest(self.frame(ceiling~))
}

///|
/// Compute the lowercase hex SHA-256 digest of the framed transcript bytes.
pub fn Transcript::digest_hex(
  self : Transcript,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> String raise CodecError {
  self.digest(ceiling~).to_hex()
}

///|
/// Decode and strictly validate framed canonical transcript bytes.
/// Guarantees exact round-trip: `decode_transcript(b, c).frame(c) == b`.
pub fn decode_transcript(
  input : Bytes,
  ceiling~ : @ct.ResourceCeiling = @ct.ResourceCeiling::default_v030(),
) -> Transcript raise CodecError {
  let reader = CanonicalReader::new(input, ceiling~)
  let magic = reader.read_exact_bytes(transcript_domain_magic.length())
  if magic != transcript_domain_magic {
    raise CodecError::invalid_encoding(0, "invalid transcript domain magic")
  }
  let protocol_id = reader.read_text()
  let version_pos = reader.position()
  let version_u32 = reader.read_u32_be()
  if version_u32 > 0x7FFF_FFFFU {
    raise CodecError::invalid_encoding(
      version_pos, "transcript version exceeds signed Int32 range",
    )
  }
  let suite_pos = reader.position()
  let suite_tag = reader.read_u8().to_int()
  let suite = match @ct.CryptoSuite::from_wire_tag(suite_tag) {
    Some(s) => s
    None =>
      raise CodecError::invalid_encoding(
        suite_pos, "unknown CryptoSuite wire tag in transcript header",
      )
  }
  let role = reader.read_text()
  let message_type = reader.read_text()
  let count = reader.read_length(ceiling.max_items)
  reader.charge_items(count)
  if count > reader.remaining() / 2 {
    raise CodecError::invalid_encoding(
      reader.position(),
      "truncated transcript fields (insufficient remaining bytes)",
    )
  }
  let fields : Array[TranscriptField] = Array(capacity=count)
  for i = 0; i < count; i = i + 1 {
    let label = reader.read_text()
    let payload = reader.read_bytes()
    fields.push({ label, payload, })
  }
  reader.finish()
  {
    header: {
      protocol_id,
      version: version_u32.reinterpret_as_int(),
      suite,
      role,
      message_type,
    },
    fields,
  }
}
