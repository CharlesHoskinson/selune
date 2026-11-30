///|
/// Strict Deterministic CBOR (RFC 8949 Section 4.2.1) and domain-separated signed envelopes
/// for Dreamscape v0.3.0 capabilities extensions, enrollment, trust transitions, and approvals.
/// Rejects maps, tags, floats, negative integers, indefinite lengths, non-shortest integer/length
/// encodings, excessive nesting/lengths before allocation, and trailing bytes.

///|
pub const MAX_SIGNED_PREIMAGE_BYTES : Int = 4096

///|
pub const MAX_PERSIST_STATE_BYTES : Int = 262144

///|
pub const MAX_CBOR_DEPTH : Int = 16

///|
pub const MAX_CBOR_ARRAY_ITEMS : Int = 64

///|
pub const MAX_PERSIST_ARRAY_ITEMS : Int = 4096

///|
pub const DOMAIN_REQUEST_V1 : String = "dreamscape.request.v1"

///|
pub const DOMAIN_APPROVAL_V1 : String = "dreamscape.approval.v1"

///|
pub const DOMAIN_SHARE_V1 : String = "dreamscape.share.v1"

///|
pub const DOMAIN_REVOCATION_V1 : String = "dreamscape.revocation.v1"

///|
pub const DOMAIN_ENROLL_V1 : String = "dreamscape.enroll.v1"

///|
pub const DOMAIN_RENEW_V1 : String = "dreamscape.renew.v1"

///|
pub const DOMAIN_TRUST_TRANSITION_V1 : String = "dreamscape.trust-transition.v1"

///|
pub const DOMAIN_HOLDER_TRANSFER_V1 : String = "dreamscape.holder-transfer.v1"

///|
pub const DOMAIN_HOLDER_ACCEPT_V1 : String = "dreamscape.holder-accept.v1"

///|
pub const DOMAIN_TEAM_APPROVAL_V1 : String = "dreamscape.team-approval.v1"

///|
#derive(Eq, Debug)
pub(all) enum CborVal {
  Uint(UInt64)
  ByteStr(Bytes)
  Text(String)
  Arr(Array[CborVal])
  Null
}

///|
fn cbor_write_head(out : Array[Byte], major : Int, val : UInt64) -> Unit {
  let maj = (major & 0x07) << 5
  if val < 24UL {
    out.push((maj | val.to_int()).to_byte())
  } else if val <= 0xffUL {
    out.push((maj | 24).to_byte())
    out.push((val & 0xffUL).to_byte())
  } else if val <= 0xffffUL {
    out.push((maj | 25).to_byte())
    out.push(((val >> 8) & 0xffUL).to_byte())
    out.push((val & 0xffUL).to_byte())
  } else if val <= 0xffffffffUL {
    out.push((maj | 26).to_byte())
    out.push(((val >> 24) & 0xffUL).to_byte())
    out.push(((val >> 16) & 0xffUL).to_byte())
    out.push(((val >> 8) & 0xffUL).to_byte())
    out.push((val & 0xffUL).to_byte())
  } else {
    out.push((maj | 27).to_byte())
    for i = 7; i >= 0; i = i - 1 {
      out.push(((val >> (i * 8)) & 0xffUL).to_byte())
    }
  }
}

///|
fn cbor_encode_into(out : Array[Byte], v : CborVal) -> Unit {
  match v {
    Uint(n) => cbor_write_head(out, 0, n)
    ByteStr(bs) => {
      cbor_write_head(out, 2, bs.length().to_uint64())
      for i = 0; i < bs.length(); i = i + 1 {
        out.push(bs[i])
      }
    }
    Text(s) => {
      let utf8 = @utf8.encode(s)
      cbor_write_head(out, 3, utf8.length().to_uint64())
      for i = 0; i < utf8.length(); i = i + 1 {
        out.push(utf8[i])
      }
    }
    Arr(items) => {
      cbor_write_head(out, 4, items.length().to_uint64())
      for item in items {
        cbor_encode_into(out, item)
      }
    }
    Null => out.push(b'\xf6')
  }
}

///|
/// Deterministically encode a `CborVal` per RFC 8949 Section 4.2.1.
pub fn cbor_encode(v : CborVal) -> Bytes {
  let out : Array[Byte] = []
  cbor_encode_into(out, v)
  Bytes::from_array(out)
}

///|
priv struct CborCursor {
  buf : Bytes
  mut pos : Int
}

///|
fn cbor_read_arg(cur : CborCursor, ai : Int) -> Result[UInt64, PkiError] {
  if ai < 24 {
    Ok(ai.to_uint64())
  } else if ai == 24 {
    if cur.pos + 1 > cur.buf.length() {
      return Err(PkiError::CborNonCanonical("truncated 1-byte CBOR arg"))
    }
    let v = cur.buf[cur.pos].to_uint64()
    cur.pos = cur.pos + 1
    if v < 24UL {
      return Err(PkiError::CborNonCanonical("non-shortest 1-byte CBOR integer"))
    }
    Ok(v)
  } else if ai == 25 {
    if cur.pos + 2 > cur.buf.length() {
      return Err(PkiError::CborNonCanonical("truncated 2-byte CBOR arg"))
    }
    let v = (cur.buf[cur.pos].to_uint64() << 8) |
      cur.buf[cur.pos + 1].to_uint64()
    cur.pos = cur.pos + 2
    if v <= 0xffUL {
      return Err(PkiError::CborNonCanonical("non-shortest 2-byte CBOR integer"))
    }
    Ok(v)
  } else if ai == 26 {
    if cur.pos + 4 > cur.buf.length() {
      return Err(PkiError::CborNonCanonical("truncated 4-byte CBOR arg"))
    }
    let v = (cur.buf[cur.pos].to_uint64() << 24) |
      (cur.buf[cur.pos + 1].to_uint64() << 16) |
      (cur.buf[cur.pos + 2].to_uint64() << 8) |
      cur.buf[cur.pos + 3].to_uint64()
    cur.pos = cur.pos + 4
    if v <= 0xffffUL {
      return Err(PkiError::CborNonCanonical("non-shortest 4-byte CBOR integer"))
    }
    Ok(v)
  } else if ai == 27 {
    if cur.pos + 8 > cur.buf.length() {
      return Err(PkiError::CborNonCanonical("truncated 8-byte CBOR arg"))
    }
    let mut v = 0UL
    for i = 0; i < 8; i = i + 1 {
      v = (v << 8) | cur.buf[cur.pos + i].to_uint64()
    }
    cur.pos = cur.pos + 8
    if v <= 0xffffffffUL {
      return Err(PkiError::CborNonCanonical("non-shortest 8-byte CBOR integer"))
    }
    Ok(v)
  } else if ai == 31 {
    Err(PkiError::CborNonCanonical("indefinite-length CBOR forbidden"))
  } else {
    Err(PkiError::CborNonCanonical("reserved CBOR additional info forbidden"))
  }
}

///|
fn cbor_decode_item(
  cur : CborCursor,
  depth : Int,
  max_str_bytes : Int,
  max_arr_items : Int,
) -> Result[CborVal, PkiError] {
  if depth > MAX_CBOR_DEPTH {
    return Err(PkiError::SizeLimitExceeded("CBOR nesting depth exceeded"))
  }
  if cur.pos >= cur.buf.length() {
    return Err(PkiError::CborNonCanonical("unexpected EOF in CBOR"))
  }
  let ib = cur.buf[cur.pos].to_int()
  cur.pos = cur.pos + 1
  let major = (ib >> 5) & 0x07
  let ai = ib & 0x1f
  match major {
    0 =>
      match cbor_read_arg(cur, ai) {
        Ok(n) => Ok(CborVal::Uint(n))
        Err(e) => Err(e)
      }
    1 =>
      Err(
        PkiError::CborNonCanonical("negative CBOR integers outside Dreamscape profile"),
      )
    2 => {
      let len_u = match cbor_read_arg(cur, ai) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      if len_u > max_str_bytes.to_uint64() {
        return Err(PkiError::SizeLimitExceeded("CBOR byte string exceeds cap"))
      }
      let len = len_u.to_int()
      if len < 0 || len > cur.buf.length() - cur.pos {
        return Err(PkiError::CborNonCanonical("CBOR byte string truncated"))
      }
      let out = match checked_slice_bytes(cur.buf, cur.pos, len) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      cur.pos = cur.pos + len
      Ok(CborVal::ByteStr(out))
    }
    3 => {
      let len_u = match cbor_read_arg(cur, ai) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      if len_u > max_str_bytes.to_uint64() {
        return Err(PkiError::SizeLimitExceeded("CBOR text string exceeds cap"))
      }
      let len = len_u.to_int()
      if len < 0 || len > cur.buf.length() - cur.pos {
        return Err(PkiError::CborNonCanonical("CBOR text string truncated"))
      }
      let raw = match checked_slice_bytes(cur.buf, cur.pos, len) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      cur.pos = cur.pos + len
      match parse_der_utf8_string(raw) {
        Ok(s) => Ok(CborVal::Text(s))
        Err(_) => Err(PkiError::CborNonCanonical("invalid UTF-8 in CBOR text"))
      }
    }
    4 => {
      let count_u = match cbor_read_arg(cur, ai) {
        Ok(n) => n
        Err(e) => return Err(e)
      }
      if count_u > max_arr_items.to_uint64() {
        return Err(PkiError::SizeLimitExceeded("CBOR array exceeds item cap"))
      }
      let count = count_u.to_int()
      if count < 0 || count > cur.buf.length() - cur.pos {
        return Err(
          PkiError::CborNonCanonical("CBOR array length exceeds remaining bytes"),
        )
      }
      let items : Array[CborVal] = []
      for _i = 0; _i < count; _i = _i + 1 {
        match cbor_decode_item(cur, depth + 1, max_str_bytes, max_arr_items) {
          Ok(v) => items.push(v)
          Err(e) => return Err(e)
        }
      }
      Ok(CborVal::Arr(items))
    }
    5 => Err(PkiError::CborNonCanonical("CBOR maps forbidden in signed objects"))
    6 => Err(PkiError::CborNonCanonical("CBOR tags forbidden in signed objects"))
    7 =>
      if ai == 22 {
        Ok(CborVal::Null)
      } else {
        Err(
          PkiError::CborNonCanonical(
            "CBOR floats/booleans/unknown simple values forbidden",
          ),
        )
      }
    _ => Err(PkiError::CborNonCanonical("unknown CBOR major type"))
  }
}

///|
/// Decode strict deterministic CBOR under caller-specified size/item bounds, verifying canonical re-encode.
pub fn cbor_decode_canonical_bounded(
  raw : Bytes,
  max_bytes : Int,
  max_items : Int,
) -> Result[CborVal, PkiError] {
  if raw.length() == 0 {
    return Err(PkiError::CborNonCanonical("empty CBOR buffer"))
  }
  if raw.length() > max_bytes {
    return Err(PkiError::SizeLimitExceeded("CBOR payload exceeds cap"))
  }
  let cur : CborCursor = { buf: raw, pos: 0 }
  let val = match cbor_decode_item(cur, 0, max_bytes, max_items) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if cur.pos != raw.length() {
    return Err(PkiError::CborNonCanonical("trailing bytes after CBOR item"))
  }
  let reencoded = cbor_encode(val)
  if !ct_bytes_eq(reencoded, raw) {
    return Err(PkiError::CborNonCanonical("CBOR re-encode mismatch"))
  }
  Ok(val)
}

///|
/// Decode strict deterministic CBOR for signed wire objects (4096-byte cap), rejecting trailing bytes
/// and verifying exact re-encode match.
pub fn cbor_decode_canonical(raw : Bytes) -> Result[CborVal, PkiError] {
  cbor_decode_canonical_bounded(
    raw,
    MAX_SIGNED_PREIMAGE_BYTES,
    MAX_CBOR_ARRAY_ITEMS,
  )
}

///|
/// Construct the exact domain-separated signing preimage: `UTF8(domain) || 0x00 || body_bytes`.
/// Enforces the 4096-byte preimage ceiling.
pub fn build_domain_preimage(
  domain : String,
  body_bytes : Bytes,
) -> Result[Bytes, PkiError] {
  let dom_bytes = @utf8.encode(domain)
  let total = dom_bytes.length() + 1 + body_bytes.length()
  if total > MAX_SIGNED_PREIMAGE_BYTES {
    return Err(
      PkiError::SizeLimitExceeded("signed preimage exceeds 4096-byte ceiling"),
    )
  }
  Ok(concat_bytes([dom_bytes, Bytes::from_array([b'\x00']), body_bytes]))
}

///|
/// Encode a canonical signed envelope `[body_bytes, signature_bytes]`.
pub fn encode_signed_envelope(
  body_bytes : Bytes,
  signature_bytes : Bytes,
) -> Result[Bytes, PkiError] {
  if signature_bytes.length() != 64 {
    return Err(PkiError::SignatureInvalid("envelope signature must be 64 bytes"))
  }
  Ok(
    cbor_encode(
      CborVal::Arr([
        CborVal::ByteStr(body_bytes),
        CborVal::ByteStr(signature_bytes),
      ]),
    ),
  )
}

///|
/// Decode and verify a canonical signed envelope `[body_bytes, signature_bytes]` against
/// `domain` and `public_key`. Also re-checks canonical CBOR of `body_bytes`.
pub fn verify_signed_envelope(
  envelope_bytes : Bytes,
  domain : String,
  public_key : Bytes,
) -> Result[(Bytes, CborVal), PkiError] {
  let env = match cbor_decode_canonical(envelope_bytes) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (body_bytes, sig_bytes) = match env {
    CborVal::Arr(items) =>
      if items.length() != 2 {
        return Err(
          PkiError::CborNonCanonical("signed envelope must be 2-element array"),
        )
      } else {
        match (items[0], items[1]) {
          (CborVal::ByteStr(b), CborVal::ByteStr(s)) => (b, s)
          _ =>
            return Err(
              PkiError::CborNonCanonical(
                "signed envelope must contain [body_bytes, signature_bytes]",
              ),
            )
        }
      }
    _ =>
      return Err(PkiError::CborNonCanonical("signed envelope must be CBOR array"))
  }
  let preimage = match build_domain_preimage(domain, body_bytes) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  match ed25519_verify_strict(public_key, preimage, sig_bytes) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let body_val = match cbor_decode_canonical(body_bytes) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok((body_bytes, body_val))
}
