///| Pure MoonBit SHA-256 hashing over UTF-8 bytes via `moonbitlang/x/crypto`.
/// Verified byte-identical to FIPS 180-4 / `sha256sum` on wasm, js, and native targets.
pub fn sha256_bytes_hex(bytes : Bytes) -> String {
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///| Encode UTF-16 MoonBit `String` to UTF-8 bytes and return 64-char lowercase hex SHA-256.
pub fn sha256_utf8_hex(input : String) -> String {
  let bytes = @utf8.encode(input)
  @crypto.bytes_to_hex_string(@crypto.sha256(bytes))
}

///| Domain-separated SHA-256 digest over UTF-8 `"<domain>\n<payload>"`.
pub fn sha256_domain_hex(domain : String, payload : String) -> String {
  sha256_utf8_hex(domain + "\n" + payload)
}

///| Validate that a string is a 64-character lowercase hexadecimal SHA-256 digest.
pub fn is_valid_sha256_hex(hex : String) -> Bool {
  if hex.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let ch = hex[i].to_int()
    let is_digit = ch >= 48 && ch <= 57
    let is_lower_hex = ch >= 97 && ch <= 102
    if !(is_digit || is_lower_hex) {
      return false
    }
  }
  true
}

///| Sort and deduplicate an array of strings lexicographically (returns a new array).
pub fn sort_dedup(items : Array[String]) -> Array[String] {
  let copy : Array[String] = []
  for item in items {
    copy.push(item)
  }
  copy.sort()
  let out : Array[String] = []
  for item in copy {
    if out.length() == 0 || out[out.length() - 1] != item {
      out.push(item)
    }
  }
  out
}
