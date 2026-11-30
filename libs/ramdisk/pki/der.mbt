///|
/// Strict bounded ASN.1 DER encoder and parser for Dreamscape X.509 v3 certificates.
/// Enforces minimal definite lengths, minimal integers, strict BOOLEAN (0x00/0xFF),
/// strict BIT STRING unused-bit masking, strict OID base-128 canonicality (including
/// 128-bit UUID OIDs under arc `2.25.*`), RFC 5280 UTCTime/GeneralizedTime rules,
/// and complete buffer consumption with zero trailing bytes.

///|
pub const MAX_CERT_DER_BYTES : Int = 4608

///|
pub const MAX_TBS_DER_BYTES : Int = 4096

///|
pub const MAX_CERT_CHAIN_LEN : Int = 4

///|
pub const MAX_DER_DEPTH : Int = 16

///|
pub const TAG_BOOLEAN : Int = 0x01

///|
pub const TAG_INTEGER : Int = 0x02

///|
pub const TAG_BIT_STRING : Int = 0x03

///|
pub const TAG_OCTET_STRING : Int = 0x04

///|
pub const TAG_NULL : Int = 0x05

///|
pub const TAG_OID : Int = 0x06

///|
pub const TAG_UTF8_STRING : Int = 0x0c

///|
pub const TAG_IA5_STRING : Int = 0x16

///|
pub const TAG_UTC_TIME : Int = 0x17

///|
pub const TAG_GENERALIZED_TIME : Int = 0x18

///|
pub const TAG_SEQUENCE : Int = 0x30

///|
pub const TAG_SET : Int = 0x31

///|
pub const TAG_CTX_EXPLICIT_0 : Int = 0xa0

///|
pub const TAG_CTX_EXPLICIT_3 : Int = 0xa3

///|
pub const TAG_CTX_CONSTRUCTED_0 : Int = 0xa0

///|
pub const TAG_CTX_PRIMITIVE_0 : Int = 0x80

///|
pub const TAG_CTX_PRIMITIVE_6 : Int = 0x86

///|
/// Parsed DER TLV element with exact raw TLV bytes and value slice.
#derive(Eq, Debug)
pub(all) struct DerElement {
  tag : Int
  raw : Bytes
  value : Bytes
}

///|
/// Bounded cursor over a DER byte slice.
pub struct DerReader {
  buf : Bytes
  mut pos : Int
  end : Int
  depth : Int
}

///|
pub fn DerReader::new(
  buf : Bytes,
  depth? : Int = 0,
) -> Result[DerReader, PkiError] {
  if depth > MAX_DER_DEPTH {
    return Err(PkiError::SizeLimitExceeded("DER nesting depth exceeded"))
  }
  Ok({ buf, pos: 0, end: buf.length(), depth })
}

///|
pub fn DerReader::remaining(self : DerReader) -> Int {
  self.end - self.pos
}

///|
pub fn DerReader::is_eof(self : DerReader) -> Bool {
  self.pos == self.end
}

///|
pub fn DerReader::peek_tag(self : DerReader) -> Int? {
  if self.pos < self.end {
    Some(self.buf[self.pos].to_int())
  } else {
    None
  }
}

///|
pub fn DerReader::expect_eof(self : DerReader) -> Result[Unit, PkiError] {
  if self.pos != self.end {
    Err(PkiError::DerNonCanonical("trailing bytes after DER element"))
  } else {
    Ok(())
  }
}

///|
/// Read one strict DER TLV element (rejects high-tag multi-byte outside profile,
/// indefinite lengths, non-minimal long lengths, and truncated values).
pub fn DerReader::read_tlv(self : DerReader) -> Result[DerElement, PkiError] {
  if self.pos >= self.end {
    return Err(PkiError::DerMalformed("unexpected EOF reading DER tag"))
  }
  let start = self.pos
  let tag = self.buf[self.pos].to_int()
  self.pos = self.pos + 1
  if (tag & 0x1f) == 0x1f {
    return Err(
      PkiError::DerMalformed("high-tag-number form outside Dreamscape profile"),
    )
  }
  if self.pos >= self.end {
    return Err(PkiError::DerMalformed("unexpected EOF reading DER length"))
  }
  let len_byte = self.buf[self.pos].to_int()
  self.pos = self.pos + 1
  let content_len = if len_byte < 0x80 {
    len_byte
  } else if len_byte == 0x80 {
    return Err(
      PkiError::DerNonCanonical("indefinite DER length is forbidden"),
    )
  } else {
    let num_octets = len_byte & 0x7f
    // Dreamscape max cert is 4608 bytes (fits in 2 length octets <= 65535);
    // capping at 2 octets prevents 32-bit Int wraparound attacks such as `30 84 7f ff ff ff`.
    if num_octets == 0 || num_octets > 2 {
      return Err(
        PkiError::DerMalformed(
          "DER length octet count exceeds Dreamscape 2-octet ceiling",
        ),
      )
    }
    if num_octets > self.end - self.pos {
      return Err(PkiError::DerMalformed("truncated DER length field"))
    }
    let first = self.buf[self.pos].to_int()
    if first == 0 {
      return Err(
        PkiError::DerNonCanonical("non-minimal DER length has leading zero"),
      )
    }
    let mut len_acc = 0
    for i = 0; i < num_octets; i = i + 1 {
      len_acc = (len_acc << 8) | self.buf[self.pos + i].to_int()
    }
    self.pos = self.pos + num_octets
    if len_acc < 0x80 {
      return Err(
        PkiError::DerNonCanonical("long-form DER length used for value < 128"),
      )
    }
    len_acc
  }
  if content_len < 0 || content_len > self.end - self.pos {
    return Err(PkiError::DerMalformed("DER value exceeds remaining buffer"))
  }
  let val_start = self.pos
  self.pos = self.pos + content_len
  let raw = match checked_slice_bytes(self.buf, start, self.pos - start) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let value = match checked_slice_bytes(self.buf, val_start, content_len) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({ tag, raw, value })
}

///|
pub fn DerReader::read_expected(
  self : DerReader,
  expected_tag : Int,
) -> Result[DerElement, PkiError] {
  let elem = match self.read_tlv() {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  if elem.tag != expected_tag {
    return Err(PkiError::DerMalformed("unexpected DER tag"))
  }
  Ok(elem)
}

///|
pub fn DerReader::enter(
  self : DerReader,
  expected_tag : Int,
) -> Result[(DerReader, DerElement), PkiError] {
  let elem = match self.read_expected(expected_tag) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match DerReader::new(elem.value, depth=self.depth + 1) {
    Ok(sub) => Ok((sub, elem))
    Err(e) => Err(e)
  }
}

///|
/// Parse strict DER BOOLEAN: length 1, value MUST be 0x00 (false) or 0xFF (true).
pub fn parse_der_boolean(value : Bytes) -> Result[Bool, PkiError] {
  if value.length() != 1 {
    return Err(PkiError::DerMalformed("DER BOOLEAN must be 1 byte"))
  }
  let b = value[0].to_int()
  if b == 0x00 {
    Ok(false)
  } else if b == 0xff {
    Ok(true)
  } else {
    Err(PkiError::DerNonCanonical("DER BOOLEAN must be 0x00 or 0xFF"))
  }
}

///|
/// Validate minimal DER INTEGER encoding (X.690 Section 8.3).
pub fn validate_der_integer_minimal(value : Bytes) -> Result[Unit, PkiError] {
  let n = value.length()
  if n == 0 {
    return Err(PkiError::DerMalformed("DER INTEGER cannot be empty"))
  }
  if n > 1 {
    let b0 = value[0].to_int()
    let b1 = value[1].to_int()
    if b0 == 0x00 && (b1 & 0x80) == 0 {
      return Err(
        PkiError::DerNonCanonical("DER INTEGER has redundant leading 0x00"),
      )
    }
    if b0 == 0xff && (b1 & 0x80) != 0 {
      return Err(
        PkiError::DerNonCanonical("DER INTEGER has redundant leading 0xFF"),
      )
    }
  }
  Ok(())
}

///|
/// Parse strict non-negative small DER INTEGER into `Int64` (up to 63 bits).
pub fn parse_der_nonneg_int64(value : Bytes) -> Result[Int64, PkiError] {
  match validate_der_integer_minimal(value) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if (value[0].to_int() & 0x80) != 0 {
    return Err(PkiError::DerMalformed("expected non-negative DER INTEGER"))
  }
  let mut start = 0
  if value[0].to_int() == 0 && value.length() > 1 {
    start = 1
  }
  let sig_len = value.length() - start
  if sig_len > 8 || (sig_len == 8 && (value[start].to_int() & 0x80) != 0) {
    return Err(PkiError::DerMalformed("DER INTEGER overflows Int64"))
  }
  let mut acc = 0L
  for i = start; i < value.length(); i = i + 1 {
    acc = (acc << 8) | value[i].to_int64()
  }
  Ok(acc)
}

///|
/// Parse strict positive nonzero DER INTEGER returning minimal magnitude bytes (no leading 0x00).
pub fn parse_der_positive_integer_magnitude(
  value : Bytes,
) -> Result[Bytes, PkiError] {
  match validate_der_integer_minimal(value) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if (value[0].to_int() & 0x80) != 0 {
    return Err(PkiError::DerMalformed("DER serial integer must be positive"))
  }
  let mut start = 0
  if value[0].to_int() == 0 {
    if value.length() == 1 {
      return Err(PkiError::DerMalformed("DER serial integer must be nonzero"))
    }
    start = 1
  }
  Ok(slice_bytes(value, start, value.length() - start))
}

///|
/// Parse strict DER BIT STRING returning `(unused_bits, content_bytes)`.
/// Rejects invalid unused_bits > 7 and non-zero unused trailing bits.
pub fn parse_der_bit_string(value : Bytes) -> Result[(Int, Bytes), PkiError] {
  if value.length() < 1 {
    return Err(PkiError::DerMalformed("DER BIT STRING missing unused-bits octet"))
  }
  let unused = value[0].to_int()
  if unused < 0 || unused > 7 {
    return Err(PkiError::DerNonCanonical("DER BIT STRING unused bits must be 0..7"))
  }
  if value.length() == 1 {
    if unused != 0 {
      return Err(
        PkiError::DerNonCanonical("empty DER BIT STRING must have 0 unused bits"),
      )
    }
    return Ok((0, Bytes::from_array([])))
  }
  if unused > 0 {
    let last = value[value.length() - 1].to_int()
    let mask = (1 << unused) - 1
    if (last & mask) != 0 {
      return Err(
        PkiError::DerNonCanonical("DER BIT STRING has non-zero unused bits"),
      )
    }
  }
  Ok((unused, slice_bytes(value, 1, value.length() - 1)))
}

///|
/// Parse strict minimal DER KeyUsage BIT STRING (X.690 Section 11.2.2) into bitmask.
/// Bit 0 = digitalSignature (0x80 of byte 0), bit 5 = keyCertSign, bit 6 = cRLSign.
pub fn parse_der_key_usage(value : Bytes) -> Result[Int, PkiError] {
  let (unused, payload) = match parse_der_bit_string(value) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if payload.length() == 0 || payload.length() > 2 {
    return Err(PkiError::DerMalformed("KeyUsage BIT STRING out of range"))
  }
  // X.690 Section 11.2.2: trailing 0 bits MUST be removed in DER named-bit-list BIT STRINGs.
  let last = payload[payload.length() - 1].to_int()
  let lsb_used = 1 << unused
  if (last & lsb_used) == 0 {
    return Err(
      PkiError::DerNonCanonical("KeyUsage BIT STRING has non-minimal trailing zero bits"),
    )
  }
  let mut mask = 0
  let total_bits = payload.length() * 8 - unused
  for bit = 0; bit < total_bits; bit = bit + 1 {
    let byte_idx = bit / 8
    let shift = 7 - (bit % 8)
    if ((payload[byte_idx].to_int() >> shift) & 1) != 0 {
      mask = mask | (1 << bit)
    }
  }
  Ok(mask)
}

///|
/// Validate strict ASCII IA5String bytes and return MoonBit String.
pub fn parse_der_ia5_string(value : Bytes) -> Result[String, PkiError] {
  let sb = StringBuilder()
  for i = 0; i < value.length(); i = i + 1 {
    let b = value[i].to_int()
    if b > 0x7f {
      return Err(PkiError::DerMalformed("non-ASCII byte in IA5String"))
    }
    sb.write_char(Int::unsafe_to_char(b))
  }
  Ok(sb.to_string())
}

///|
/// Validate strict UTF-8 bytes and decode to MoonBit String.
pub fn parse_der_utf8_string(value : Bytes) -> Result[String, PkiError] {
  try {
    Ok(@utf8.decode(value))
  } catch {
    _ => Err(PkiError::DerMalformed("invalid UTF-8 in DER UTF8String"))
  }
}

///|
/// Helper: add a small base-128 limb into a big-endian decimal digit buffer (`digits` base 10^9).
fn big_dec_mul_add(limbs : Array[UInt64], mul : UInt64, add : UInt64) -> Unit {
  let base : UInt64 = 1000000000UL
  let mut carry = add
  for i = 0; i < limbs.length(); i = i + 1 {
    let v = limbs[i] * mul + carry
    limbs[i] = v % base
    carry = v / base
  }
  while carry > 0UL {
    limbs.push(carry % base)
    carry = carry / base
  }
}

///|
fn big_dec_to_string(limbs : Array[UInt64]) -> String {
  if limbs.length() == 0 {
    return "0"
  }
  let sb = StringBuilder()
  let top = limbs.length() - 1
  sb.write_string(limbs[top].to_string())
  for i = top - 1; i >= 0; i = i - 1 {
    let s = limbs[i].to_string()
    for _p = s.length(); _p < 9; _p = _p + 1 {
      sb.write_char('0')
    }
    sb.write_string(s)
  }
  sb.to_string()
}

///|
/// Parse strict canonical DER OID value bytes into dotted decimal string (supports 128-bit UUID arcs).
pub fn parse_der_oid(value : Bytes) -> Result[String, PkiError] {
  if value.length() == 0 {
    return Err(PkiError::DerMalformed("empty DER OID"))
  }
  let first = value[0].to_int()
  let mut arc0 = 0
  let mut arc1_limbs : Array[UInt64] = []
  let mut pos = 0
  if (first & 0x80) == 0 {
    if first < 40 {
      arc0 = 0
      arc1_limbs = [first.to_uint64()]
    } else if first < 80 {
      arc0 = 1
      arc1_limbs = [(first - 40).to_uint64()]
    } else {
      arc0 = 2
      arc1_limbs = [(first - 80).to_uint64()]
    }
    pos = 1
  } else {
    // Multi-byte first subidentifier (> 127): arc0 = 2, arc1 = subid - 80.
    if first == 0x80 {
      return Err(
        PkiError::DerNonCanonical("overlong base-128 OID first subidentifier"),
      )
    }
    let limbs : Array[UInt64] = []
    let mut done = false
    while pos < value.length() && !done {
      let b = value[pos].to_int()
      pos = pos + 1
      big_dec_mul_add(limbs, 128UL, (b & 0x7f).to_uint64())
      if (b & 0x80) == 0 {
        done = true
      }
    }
    if !done {
      return Err(PkiError::DerMalformed("truncated DER OID subidentifier"))
    }
    // Subtract 80 from limbs (guaranteed >= 128).
    let mut borrow : UInt64 = 80UL
    let base : UInt64 = 1000000000UL
    for i = 0; i < limbs.length(); i = i + 1 {
      if limbs[i] >= borrow {
        limbs[i] = limbs[i] - borrow
        borrow = 0UL
        break
      } else {
        limbs[i] = limbs[i] + base - borrow
        borrow = 1UL
      }
    }
    while limbs.length() > 1 && limbs[limbs.length() - 1] == 0UL {
      ignore(limbs.pop())
    }
    arc0 = 2
    arc1_limbs = limbs
  }

  let sb = StringBuilder()
  sb.write_string(arc0.to_string())
  sb.write_char('.')
  sb.write_string(big_dec_to_string(arc1_limbs))

  while pos < value.length() {
    let b0 = value[pos].to_int()
    if b0 == 0x80 {
      return Err(
        PkiError::DerNonCanonical("overlong base-128 OID subidentifier"),
      )
    }
    let limbs : Array[UInt64] = []
    let mut done = false
    let mut sub_bytes = 0
    while pos < value.length() && !done {
      let b = value[pos].to_int()
      pos = pos + 1
      sub_bytes = sub_bytes + 1
      if sub_bytes > 24 {
        return Err(PkiError::SizeLimitExceeded("OID subidentifier too large"))
      }
      big_dec_mul_add(limbs, 128UL, (b & 0x7f).to_uint64())
      if (b & 0x80) == 0 {
        done = true
      }
    }
    if !done {
      return Err(PkiError::DerMalformed("truncated DER OID subidentifier"))
    }
    sb.write_char('.')
    sb.write_string(big_dec_to_string(limbs))
  }
  Ok(sb.to_string())
}

///|
/// Encode a non-negative decimal string as canonical ASN.1 base-128 subidentifier bytes.
fn encode_oid_decimal_subid(dec : String) -> Result[Array[Byte], PkiError] {
  if dec.length() == 0 {
    return Err(PkiError::InvalidInput("empty OID arc"))
  }
  if dec.length() > 1 && dec[0].to_int() == 48 {
    return Err(PkiError::InvalidInput("leading zero in OID arc"))
  }
  let digits : Array[Int] = []
  for i = 0; i < dec.length(); i = i + 1 {
    let c = dec[i].to_int()
    if c < 48 || c > 57 {
      return Err(PkiError::InvalidInput("non-digit in OID arc"))
    }
    digits.push(c - 48)
  }
  if digits.length() == 1 && digits[0] == 0 {
    return Ok([b'\x00'])
  }
  let rev_octets : Array[Int] = []
  let mut cur = digits
  while cur.length() > 0 {
    let next : Array[Int] = []
    let mut rem = 0
    for d in cur {
      let acc = rem * 10 + d
      let q = acc / 128
      rem = acc % 128
      if next.length() > 0 || q > 0 {
        next.push(q)
      }
    }
    rev_octets.push(rem)
    cur = next
  }
  let out : Array[Byte] = []
  let n = rev_octets.length()
  for i = n - 1; i >= 0; i = i - 1 {
    let v = rev_octets[i]
    if i > 0 {
      out.push((v | 0x80).to_byte())
    } else {
      out.push(v.to_byte())
    }
  }
  Ok(out)
}

///|
/// Encode dotted decimal OID string (including 128-bit `2.25.*` UUID OIDs) as DER TLV.
pub fn der_oid(oid : String) -> Result[Bytes, PkiError] {
  let parts : Array[String] = []
  let mut cur = StringBuilder()
  for i = 0; i < oid.length(); i = i + 1 {
    if oid[i].to_int() == 46 {
      parts.push(cur.to_string())
      cur = StringBuilder()
    } else {
      cur.write_char(Int::unsafe_to_char(oid[i].to_int()))
    }
  }
  parts.push(cur.to_string())
  if parts.length() < 2 {
    return Err(PkiError::InvalidInput("OID requires at least 2 arcs"))
  }
  let arc0 = match parse_small_uint(parts[0]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if arc0 < 0 || arc0 > 2 {
    return Err(PkiError::InvalidInput("OID first arc must be 0, 1, or 2"))
  }
  let arc1 = match parse_small_uint(parts[1]) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if arc0 < 2 && arc1 >= 40 {
    return Err(PkiError::InvalidInput("OID second arc >= 40 for first arc < 2"))
  }
  let body : Array[Byte] = []
  let first_subid = (arc0 * 40 + arc1).to_string()
  let first_bytes = match encode_oid_decimal_subid(first_subid) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  for b in first_bytes {
    body.push(b)
  }
  for i = 2; i < parts.length(); i = i + 1 {
    let sub = match encode_oid_decimal_subid(parts[i]) {
      Ok(b) => b
      Err(e) => return Err(e)
    }
    for b in sub {
      body.push(b)
    }
  }
  Ok(der_tlv(TAG_OID, Bytes::from_array(body)))
}

///|
fn parse_small_uint(s : String) -> Result[Int, PkiError] {
  if s.length() == 0 || s.length() > 9 {
    return Err(PkiError::InvalidInput("invalid decimal integer"))
  }
  if s.length() > 1 && s[0].to_int() == 48 {
    return Err(PkiError::InvalidInput("leading zero in decimal integer"))
  }
  let mut acc = 0
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 48 || c > 57 {
      return Err(PkiError::InvalidInput("non-digit in decimal integer"))
    }
    acc = acc * 10 + (c - 48)
  }
  Ok(acc)
}

///|
fn is_leap_year(y : Int) -> Bool {
  (y % 4 == 0 && y % 100 != 0) || y % 400 == 0
}

///|
fn days_in_month(y : Int, m : Int) -> Int {
  match m {
    1 | 3 | 5 | 7 | 8 | 10 | 12 => 31
    4 | 6 | 9 | 11 => 30
    2 => if is_leap_year(y) { 29 } else { 28 }
    _ => 0
  }
}

///|
/// Howard Hinnant's exact civil-date to Unix days since 1970-01-01.
fn days_from_civil(year : Int, month : Int, day : Int) -> Int64 {
  let y = if month <= 2 { year - 1 } else { year }
  let era = if y >= 0 { y / 400 } else { (y - 399) / 400 }
  let yoe = y - era * 400
  let m_adj = if month > 2 { month - 3 } else { month + 9 }
  let doy = (153 * m_adj + 2) / 5 + day - 1
  let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
  era.to_int64() * 146097L + doe.to_int64() - 719468L
}

///|
/// Howard Hinnant's exact Unix days since 1970-01-01 to `(year, month, day)`.
fn civil_from_days(z_in : Int64) -> (Int, Int, Int) {
  let z = z_in + 719468L
  let era = if z >= 0L { z / 146097L } else { (z - 146096L) / 146097L }
  let doe = (z - era * 146097L).to_int()
  let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
  let y = yoe + era.to_int() * 400
  let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
  let mp = (5 * doy + 2) / 153
  let d = doy - (153 * mp + 2) / 5 + 1
  let m = if mp < 10 { mp + 3 } else { mp - 9 }
  let yr = if m <= 2 { y + 1 } else { y }
  (yr, m, d)
}

///|
fn parse_fixed_digits(
  b : Bytes,
  off : Int,
  len : Int,
) -> Result[Int, PkiError] {
  let mut acc = 0
  for i = 0; i < len; i = i + 1 {
    let c = b[off + i].to_int()
    if c < 48 || c > 57 {
      return Err(PkiError::DerMalformed("non-digit in X.509 time"))
    }
    acc = acc * 10 + (c - 48)
  }
  Ok(acc)
}

///|
/// Parse strict RFC 5280 X.509 Time (`UTCTime` for 1950..2049, `GeneralizedTime` for >=2050).
/// Returns UTC seconds since Unix epoch 1970-01-01T00:00:00Z.
pub fn parse_der_x509_time(elem : DerElement) -> Result[Int64, PkiError] {
  let v = elem.value
  let (year, off) = if elem.tag == TAG_UTC_TIME {
    if v.length() != 13 || v[12].to_int() != 90 {
      return Err(PkiError::DerNonCanonical("UTCTime must be YYMMDDHHMMSSZ"))
    }
    let yy = match parse_fixed_digits(v, 0, 2) {
      Ok(n) => n
      Err(e) => return Err(e)
    }
    let full_year = if yy >= 50 { 1900 + yy } else { 2000 + yy }
    (full_year, 2)
  } else if elem.tag == TAG_GENERALIZED_TIME {
    if v.length() != 15 || v[14].to_int() != 90 {
      return Err(
        PkiError::DerNonCanonical("GeneralizedTime must be YYYYMMDDHHMMSSZ"),
      )
    }
    let yyyy = match parse_fixed_digits(v, 0, 4) {
      Ok(n) => n
      Err(e) => return Err(e)
    }
    if yyyy >= 1950 && yyyy <= 2049 {
      return Err(
        PkiError::DerNonCanonical(
          "RFC 5280 requires UTCTime for years 1950..2049",
        ),
      )
    }
    (yyyy, 4)
  } else {
    return Err(PkiError::DerMalformed("expected UTCTime or GeneralizedTime tag"))
  }

  let month = match parse_fixed_digits(v, off, 2) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let day = match parse_fixed_digits(v, off + 2, 2) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let hour = match parse_fixed_digits(v, off + 4, 2) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let min = match parse_fixed_digits(v, off + 6, 2) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let sec = match parse_fixed_digits(v, off + 8, 2) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  if month < 1 || month > 12 {
    return Err(PkiError::DerMalformed("invalid month in X.509 time"))
  }
  let dim = days_in_month(year, month)
  if day < 1 || day > dim {
    return Err(PkiError::DerMalformed("invalid day in X.509 time"))
  }
  if hour < 0 || hour > 23 || min < 0 || min > 59 || sec < 0 || sec > 59 {
    return Err(PkiError::DerMalformed("invalid HMS in X.509 time"))
  }
  let days = days_from_civil(year, month, day)
  Ok(days * 86400L + hour.to_int64() * 3600L + min.to_int64() * 60L + sec.to_int64())
}

///|
fn write_2digits(sb : StringBuilder, n : Int) -> Unit {
  sb.write_char(Int::unsafe_to_char(48 + n / 10 % 10))
  sb.write_char(Int::unsafe_to_char(48 + n % 10))
}

///|
fn write_4digits(sb : StringBuilder, n : Int) -> Unit {
  sb.write_char(Int::unsafe_to_char(48 + n / 1000 % 10))
  sb.write_char(Int::unsafe_to_char(48 + n / 100 % 10))
  sb.write_char(Int::unsafe_to_char(48 + n / 10 % 10))
  sb.write_char(Int::unsafe_to_char(48 + n % 10))
}

///|
/// Encode Unix UTC seconds as RFC 5280 DER Time (`UTCTime` for 1950..2049, `GeneralizedTime` for >=2050).
pub fn der_x509_time(utc_s : Int64) -> Result[Bytes, PkiError] {
  if utc_s < 0L {
    return Err(PkiError::InvalidInput("negative UTC timestamp unsupported"))
  }
  let days = utc_s / 86400L
  let rem = (utc_s % 86400L).to_int()
  let hour = rem / 3600
  let min = rem % 3600 / 60
  let sec = rem % 60
  let (year, month, day) = civil_from_days(days)
  let sb = StringBuilder()
  let tag = if year >= 1950 && year <= 2049 {
    write_2digits(sb, year % 100)
    TAG_UTC_TIME
  } else if year >= 2050 && year <= 9999 {
    write_4digits(sb, year)
    TAG_GENERALIZED_TIME
  } else {
    return Err(PkiError::InvalidInput("X.509 time year out of range"))
  }
  write_2digits(sb, month)
  write_2digits(sb, day)
  write_2digits(sb, hour)
  write_2digits(sb, min)
  write_2digits(sb, sec)
  sb.write_char('Z')
  Ok(der_tlv(tag, @utf8.encode(sb.to_string())))
}

///|
/// Encode one DER TLV with minimal definite length.
pub fn der_tlv(tag : Int, content : Bytes) -> Bytes {
  let len = content.length()
  let header : Array[Byte] = [tag.to_byte()]
  if len < 0x80 {
    header.push(len.to_byte())
  } else if len <= 0xff {
    header.push(b'\x81')
    header.push(len.to_byte())
  } else if len <= 0xffff {
    header.push(b'\x82')
    header.push(((len >> 8) & 0xff).to_byte())
    header.push((len & 0xff).to_byte())
  } else if len <= 0xffffff {
    header.push(b'\x83')
    header.push(((len >> 16) & 0xff).to_byte())
    header.push(((len >> 8) & 0xff).to_byte())
    header.push((len & 0xff).to_byte())
  } else {
    header.push(b'\x84')
    header.push(((len >> 24) & 0xff).to_byte())
    header.push(((len >> 16) & 0xff).to_byte())
    header.push(((len >> 8) & 0xff).to_byte())
    header.push((len & 0xff).to_byte())
  }
  concat_bytes([Bytes::from_array(header), content])
}

///|
pub fn der_sequence(items : Array[Bytes]) -> Bytes {
  der_tlv(TAG_SEQUENCE, concat_bytes(items))
}

///|
pub fn der_set(items : Array[Bytes]) -> Bytes {
  der_tlv(TAG_SET, concat_bytes(items))
}

///|
pub fn der_boolean(v : Bool) -> Bytes {
  der_tlv(TAG_BOOLEAN, Bytes::from_array([if v { b'\xff' } else { b'\x00' }]))
}

///|
pub fn der_nonneg_int64(v : Int64) -> Bytes {
  if v == 0L {
    return der_tlv(TAG_INTEGER, Bytes::from_array([b'\x00']))
  }
  let tmp : Array[Byte] = []
  let mut cur = v
  while cur > 0L {
    tmp.push((cur & 0xffL).to_byte())
    cur = cur >> 8
  }
  let out : Array[Byte] = []
  if (tmp[tmp.length() - 1].to_int() & 0x80) != 0 {
    out.push(b'\x00')
  }
  for i = tmp.length() - 1; i >= 0; i = i - 1 {
    out.push(tmp[i])
  }
  der_tlv(TAG_INTEGER, Bytes::from_array(out))
}

///|
/// Encode unsigned big-endian magnitude bytes as minimal positive DER INTEGER.
pub fn der_positive_integer_bytes(mag : Bytes) -> Result[Bytes, PkiError] {
  let mut start = 0
  while start < mag.length() && mag[start].to_int() == 0 {
    start = start + 1
  }
  if start == mag.length() {
    return Err(PkiError::InvalidInput("positive DER integer cannot be zero"))
  }
  let trimmed = slice_bytes(mag, start, mag.length() - start)
  if (trimmed[0].to_int() & 0x80) != 0 {
    Ok(der_tlv(TAG_INTEGER, concat_bytes([Bytes::from_array([b'\x00']), trimmed])))
  } else {
    Ok(der_tlv(TAG_INTEGER, trimmed))
  }
}

///|
pub fn der_octet_string(content : Bytes) -> Bytes {
  der_tlv(TAG_OCTET_STRING, content)
}

///|
pub fn der_bit_string(content : Bytes, unused_bits? : Int = 0) -> Bytes {
  der_tlv(
    TAG_BIT_STRING,
    concat_bytes([Bytes::from_array([unused_bits.to_byte()]), content]),
  )
}

///|
/// Encode a non-zero KeyUsage bitmask as minimal DER BIT STRING (X.690 Section 11.2.2).
pub fn der_key_usage_bit_string(mask : Int) -> Result[Bytes, PkiError] {
  if mask <= 0 || mask > 0x1ff {
    return Err(PkiError::InvalidInput("KeyUsage mask must be in 1..0x1ff"))
  }
  let mut highest_bit = 0
  for bit = 0; bit < 9; bit = bit + 1 {
    if ((mask >> bit) & 1) != 0 {
      highest_bit = bit
    }
  }
  let total_bits = highest_bit + 1
  let num_bytes = (total_bits + 7) / 8
  let unused = num_bytes * 8 - total_bits
  let payload : FixedArray[Byte] = FixedArray::make(num_bytes, b'\x00')
  for bit = 0; bit <= highest_bit; bit = bit + 1 {
    if ((mask >> bit) & 1) != 0 {
      let byte_idx = bit / 8
      let shift = 7 - (bit % 8)
      payload[byte_idx] = (payload[byte_idx].to_int() | (1 << shift)).to_byte()
    }
  }
  Ok(der_bit_string(Bytes::from_array(payload), unused_bits=unused))
}

///|
pub fn der_utf8_string(s : String) -> Bytes {
  der_tlv(TAG_UTF8_STRING, @utf8.encode(s))
}

///|
pub fn der_ia5_string(s : String) -> Result[Bytes, PkiError] {
  let out : FixedArray[Byte] = FixedArray::make(s.length(), b'\x00')
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 0 || c > 0x7f {
      return Err(PkiError::InvalidInput("non-ASCII character for IA5String"))
    }
    out[i] = c.to_byte()
  }
  Ok(der_tlv(TAG_IA5_STRING, Bytes::from_array(out)))
}

///|
pub fn der_ia5_implicit(tag : Int, s : String) -> Result[Bytes, PkiError] {
  let out : FixedArray[Byte] = FixedArray::make(s.length(), b'\x00')
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c < 0 || c > 0x7f {
      return Err(PkiError::InvalidInput("non-ASCII character for implicit IA5String"))
    }
    out[i] = c.to_byte()
  }
  Ok(der_tlv(tag, Bytes::from_array(out)))
}
