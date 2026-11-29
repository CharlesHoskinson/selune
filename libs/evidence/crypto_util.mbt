///|
/// Pure UTF-8 SHA-256 returning lowercase hex string (64 chars).
/// Matches Python hashlib.sha256(s.encode("utf-8")).hexdigest() byte-for-byte.
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///|
/// SHA-256 over raw bytes.
pub fn sha256_bytes(data : Bytes) -> FixedArray[Byte] {
  @crypto.sha256(data)
}

///|
/// Lowercase hex encoding of a FixedArray[Byte].
pub fn fixed_bytes_to_hex(data : FixedArray[Byte]) -> String {
  @crypto.bytes_to_hex_string(data)
}

///|
/// Convert FixedArray[Byte] to immutable Bytes.
pub fn fixed_to_bytes(arr : FixedArray[Byte]) -> Bytes {
  Bytes::from_array(arr)
}

///|
/// RFC 2104 HMAC-SHA256 implemented explicitly over SHA-256.
/// Correctly handles keys longer than the 64-byte block size (hashes key first)
/// and keys shorter than 64 bytes (zero-pads to 64 bytes).
/// Note: intended for local deterministic testing & attestation envelopes;
/// production secret keys belong behind an audited FFI/HSM boundary (Sec 16).
pub fn hmac_sha256_fixed(key : Bytes, msg : Bytes) -> FixedArray[Byte] {
  let block_size = 64
  let key_block : FixedArray[Byte] = FixedArray::make(block_size, b'\x00')
  if key.length() > block_size {
    let hashed = @crypto.sha256(key)
    for i = 0; i < hashed.length(); i = i + 1 {
      key_block[i] = hashed[i]
    }
  } else {
    for i = 0; i < key.length(); i = i + 1 {
      key_block[i] = key[i]
    }
  }
  let inner_buf : FixedArray[Byte] = FixedArray::make(
    block_size + msg.length(),
    b'\x00',
  )
  for i = 0; i < block_size; i = i + 1 {
    inner_buf[i] = (key_block[i].to_int() ^ 0x36).to_byte()
  }
  for i = 0; i < msg.length(); i = i + 1 {
    inner_buf[block_size + i] = msg[i]
  }
  let inner_hash = @crypto.sha256(inner_buf)
  let outer_buf : FixedArray[Byte] = FixedArray::make(
    block_size + inner_hash.length(),
    b'\x00',
  )
  for i = 0; i < block_size; i = i + 1 {
    outer_buf[i] = (key_block[i].to_int() ^ 0x5c).to_byte()
  }
  for i = 0; i < inner_hash.length(); i = i + 1 {
    outer_buf[block_size + i] = inner_hash[i]
  }
  @crypto.sha256(outer_buf)
}

///|
/// RFC 2104 HMAC-SHA256 returning immutable Bytes (32 bytes).
pub fn hmac_sha256_bytes(key : Bytes, msg : Bytes) -> Bytes {
  fixed_to_bytes(hmac_sha256_fixed(key, msg))
}

///|
/// RFC 2104 HMAC-SHA256 returning lowercase hex string (64 chars).
pub fn hmac_sha256_hex(key : Bytes, msg : Bytes) -> String {
  @crypto.bytes_to_hex_string(hmac_sha256_fixed(key, msg))
}

///|
/// Constant-time byte comparison for MAC verification.
pub fn constant_time_eq_bytes(a : Bytes, b : Bytes) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    diff = diff | (a[i].to_int() ^ b[i].to_int())
  }
  diff == 0
}

///|
/// Deterministic local content-addressed signing key derivation for local testing.
/// Returns (keyid, 32-byte key), matching Python sandbox_runner.derive_local_signing_key byte-for-byte.
pub fn derive_local_signing_key(seed : String) -> (String, Bytes) {
  let key_fixed = @crypto.sha256(
    @utf8.encode("moonbit-agentic-local-key/1:" + seed),
  )
  let key_bytes = fixed_to_bytes(key_fixed)
  let fp_hex = @crypto.bytes_to_hex_string(@crypto.sha256(key_bytes))
  let fp16 = string_slice_ascii(fp_hex, 0, 16)
  ("hmac-sha256:local:" + fp16, key_bytes)
}

///|
fn string_slice_ascii(s : String, start : Int, end_excl : Int) -> String {
  let buf = StringBuilder()
  let lim = if end_excl < s.length() { end_excl } else { s.length() }
  for i = start; i < lim; i = i + 1 {
    buf.write_char(s.code_unit_at(i).to_int().unsafe_to_char())
  }
  buf.to_string()
}

///|
let b64_alphabet : String = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

///|
/// RFC 4648 standard Base64 encoding.
pub fn base64_encode(data : Bytes) -> String {
  let len = data.length()
  let buf = StringBuilder()
  let mut i = 0
  while i < len {
    let b0 = data[i].to_int()
    let has1 = i + 1 < len
    let has2 = i + 2 < len
    let b1 = if has1 { data[i + 1].to_int() } else { 0 }
    let b2 = if has2 { data[i + 2].to_int() } else { 0 }
    let triple = (b0 << 16) | (b1 << 8) | b2
    let c0 = (triple >> 18) & 0x3f
    let c1 = (triple >> 12) & 0x3f
    let c2 = (triple >> 6) & 0x3f
    let c3 = triple & 0x3f
    buf.write_char(b64_alphabet.code_unit_at(c0).to_int().unsafe_to_char())
    buf.write_char(b64_alphabet.code_unit_at(c1).to_int().unsafe_to_char())
    if has1 {
      buf.write_char(b64_alphabet.code_unit_at(c2).to_int().unsafe_to_char())
    } else {
      buf.write_char('=')
    }
    if has2 {
      buf.write_char(b64_alphabet.code_unit_at(c3).to_int().unsafe_to_char())
    } else {
      buf.write_char('=')
    }
    i = i + 3
  }
  buf.to_string()
}

///|
fn b64_val(code : Int) -> Int {
  if code >= 65 && code <= 90 {
    code - 65
  } else if code >= 97 && code <= 122 {
    code - 97 + 26
  } else if code >= 48 && code <= 57 {
    code - 48 + 52
  } else if code == 43 {
    62
  } else if code == 47 {
    63
  } else {
    -1
  }
}

///|
/// RFC 4648 standard Base64 decoding.
pub fn base64_decode(input : String) -> Result[Bytes, String] {
  let len = input.length()
  if len == 0 {
    return Ok(Bytes::from_array([]))
  }
  if len % 4 != 0 {
    return Err("invalid base64 length")
  }
  let out : Array[Byte] = []
  let mut i = 0
  while i < len {
    let c0 = input.code_unit_at(i).to_int()
    let c1 = input.code_unit_at(i + 1).to_int()
    let c2 = input.code_unit_at(i + 2).to_int()
    let c3 = input.code_unit_at(i + 3).to_int()
    let v0 = b64_val(c0)
    let v1 = b64_val(c1)
    if v0 < 0 || v1 < 0 {
      return Err("invalid base64 character")
    }
    if c2 == 61 {
      // '==' padding, must be at end
      if c3 != 61 || i + 4 != len {
        return Err("invalid base64 padding")
      }
      out.push(((v0 << 2) | (v1 >> 4)).to_byte())
    } else if c3 == 61 {
      // '=' padding, must be at end
      if i + 4 != len {
        return Err("invalid base64 padding")
      }
      let v2 = b64_val(c2)
      if v2 < 0 {
        return Err("invalid base64 character")
      }
      out.push(((v0 << 2) | (v1 >> 4)).to_byte())
      out.push((((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte())
    } else {
      let v2 = b64_val(c2)
      let v3 = b64_val(c3)
      if v2 < 0 || v3 < 0 {
        return Err("invalid base64 character")
      }
      out.push(((v0 << 2) | (v1 >> 4)).to_byte())
      out.push((((v1 & 0x0f) << 4) | (v2 >> 2)).to_byte())
      out.push((((v2 & 0x03) << 6) | v3).to_byte())
    }
    i = i + 4
  }
  Ok(Bytes::from_array(out))
}

///|
fn hex_digit_lower(n : Int) -> Char {
  let d = n & 0x0f
  if d < 10 {
    (48 + d).unsafe_to_char()
  } else {
    (87 + d).unsafe_to_char()
  }
}

///|
/// Canonical JSON string literal escaping matching Python json.dumps(..., ensure_ascii=True).
pub fn json_string(s : String) -> String {
  let buf = StringBuilder()
  buf.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let cu = s.code_unit_at(i).to_int()
    if cu == 34 {
      buf.write_string("\\\"")
    } else if cu == 92 {
      buf.write_string("\\\\")
    } else if cu == 8 {
      buf.write_string("\\b")
    } else if cu == 12 {
      buf.write_string("\\f")
    } else if cu == 10 {
      buf.write_string("\\n")
    } else if cu == 13 {
      buf.write_string("\\r")
    } else if cu == 9 {
      buf.write_string("\\t")
    } else if cu < 0x20 || cu >= 0x7f {
      buf.write_string("\\u")
      buf.write_char(hex_digit_lower(cu >> 12))
      buf.write_char(hex_digit_lower(cu >> 8))
      buf.write_char(hex_digit_lower(cu >> 4))
      buf.write_char(hex_digit_lower(cu))
    } else {
      buf.write_char(cu.unsafe_to_char())
    }
  }
  buf.write_char('"')
  buf.to_string()
}

///|
/// Serialize an Array[String] as a compact canonical JSON array.
pub fn json_string_array(items : Array[String]) -> String {
  let buf = StringBuilder()
  buf.write_char('[')
  for i = 0; i < items.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(json_string(items[i]))
  }
  buf.write_char(']')
  buf.to_string()
}

///|
/// Copy and lexicographically sort an Array[String] without mutating the input.
pub fn sorted_strings(items : Array[String]) -> Array[String] {
  let copy : Array[String] = []
  for item in items {
    copy.push(item)
  }
  copy.sort()
  copy
}

///|
/// Strip an optional "<prefix>sha256:" prefix to obtain the raw hex digest.
pub fn extract_sha256_hex(digest : String) -> String {
  let marker = "sha256:"
  let mlen = marker.length()
  let slen = digest.length()
  if slen < mlen {
    return digest
  }
  for i = 0; i <= slen - mlen; i = i + 1 {
    let mut ok = true
    for j = 0; j < mlen; j = j + 1 {
      if digest.code_unit_at(i + j) != marker.code_unit_at(j) {
        ok = false
        break
      }
    }
    if ok {
      return string_slice_ascii(digest, i + mlen, slen)
    }
  }
  digest
}
