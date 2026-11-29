///|
/// Opaque signed bearer token string.
pub struct Token {
  raw : String
}

///|
pub fn Token::new(raw : String) -> Token {
  { raw, }
}

///|
pub fn Token::as_string(self : Token) -> String {
  self.raw
}

///|
/// Private HMAC-SHA256 issuer signing key (minimum 16 UTF-8 bytes).
pub struct SigningKey {
  priv key_bytes : Bytes
}

///|
pub fn SigningKey::from_string(secret : String) -> Result[SigningKey, AuthError] {
  let bytes = @utf8.encode(secret)
  if bytes.length() < 16 {
    return Err(WeakSigningKey)
  }
  Ok({ key_bytes: bytes })
}

///|
/// Verified identity and authorization claims decoded from a `Token`.
pub struct Claims {
  subject : String
  scopes : Array[String]
  issued_at_ms : Int64
  expires_at_ms : Int64
  signature : String
}

///|
#derive(Eq, Debug)
pub(all) enum AuthError {
  MalformedToken
  DuplicateClaimField(String)
  NumericOverflow(String)
  InvalidSignature
  ExpiredToken(Int64, Int64)
  EmptySubject
  InvalidTtl(Int64)
  WeakSigningKey
  MissingScope(String)
}

///|
/// Canonicalizes an external subject identifier:
/// - trims surrounding whitespace
/// - lowercases ASCII letters
/// - collapses consecutive `:` delimiters and strips leading/trailing `:`
pub fn normalize_subject(raw : String) -> String {
  let trimmed = raw.trim().to_owned()
  let buf = StringBuilder()
  let mut prev_colon = true
  for ch in trimmed {
    let lower = if ch >= 'A' && ch <= 'Z' {
      Int::unsafe_to_char(ch.to_int() + 32)
    } else {
      ch
    }
    if lower == ' ' || lower == '\t' || lower == '\n' || lower == '\r' {
      continue
    }
    if lower == ':' {
      if !prev_colon {
        buf.write_char(':')
        prev_colon = true
      }
    } else {
      buf.write_char(lower)
      prev_colon = false
    }
  }
  let s = buf.to_string()
  if s.has_suffix(":") {
    match s.strip_suffix(":") {
      Some(v) => v.to_owned()
      None => s
    }
  } else {
    s
  }
}

///|
/// Extracts and canonicalizes a principal name from a header value.
/// Calls `normalize_subject` directly (used in Worked Example B concurrent replay tests).
pub fn extract_principal(raw_header : String) -> String {
  let trimmed = raw_header.trim().to_owned()
  let stripped = match trimmed.strip_prefix("Principal ") {
    Some(rest) => rest.to_owned()
    None =>
      match trimmed.strip_prefix("Bearer ") {
        Some(rest) => rest.to_owned()
        None => trimmed
      }
  }
  normalize_subject(stripped)
}

///|
/// Computes a keyed HMAC-SHA256 authentication tag over the UTF-8 payload.
pub fn sign_payload(key : SigningKey, payload : String) -> String {
  let msg = @utf8.encode("ledgerflow-hmac-v2:" + payload)
  @crypto.bytes_to_hex_string(
    @crypto.hmac(@crypto.SHA256::new(), key.key_bytes[:], msg[:]),
  )
}

///|
fn ct_equal_ascii(a : String, b : String) -> Bool {
  let ba = @utf8.encode(a)
  let bb = @utf8.encode(b)
  if ba.length() != bb.length() {
    return false
  }
  let mut diff : Byte = b'\x00'
  for i = 0; i < ba.length(); i = i + 1 {
    diff = diff | (ba[i] ^ bb[i])
  }
  diff == b'\x00'
}

///|
fn has_delimiter(s : String) -> Bool {
  for ch in s {
    if ch == ';' || ch == '=' || ch == '\n' || ch == '\r' {
      return true
    }
  }
  false
}

///|
fn join_scopes(scopes : Array[String]) -> Result[String, AuthError] {
  let buf = StringBuilder()
  for i = 0; i < scopes.length(); i = i + 1 {
    let sc = scopes[i].trim().to_owned()
    if has_delimiter(sc) {
      return Err(MalformedToken)
    }
    if i > 0 {
      buf.write_char(',')
    }
    buf.write_string(sc)
  }
  Ok(buf.to_string())
}

///|
fn split_csv(s : String) -> Array[String] {
  let out : Array[String] = []
  if s.length() == 0 {
    return out
  }
  for part in s.split(",") {
    let p = part.trim().to_owned()
    if p.length() > 0 {
      out.push(p)
    }
  }
  out
}

///|
/// Overflow-checked strict base-10 Int64 parser.
fn parse_int64_checked(s : String, field : String) -> Result[Int64, AuthError] {
  if s.length() == 0 {
    return Err(MalformedToken)
  }
  let max_div10 = 922337203685477580L
  let min_div10 = -922337203685477580L
  let mut neg = false
  let mut started = false
  let mut acc = 0L
  for ch in s {
    if !started && ch == '-' {
      neg = true
      started = true
      continue
    }
    if ch < '0' || ch > '9' {
      return Err(MalformedToken)
    }
    let digit = (ch.to_int() - '0'.to_int()).to_int64()
    started = true
    if neg {
      if acc < min_div10 || (acc == min_div10 && digit > 8L) {
        return Err(NumericOverflow(field))
      }
      acc = acc * 10L - digit
    } else {
      if acc > max_div10 || (acc == max_div10 && digit > 7L) {
        return Err(NumericOverflow(field))
      }
      acc = acc * 10L + digit
    }
  }
  if !started || (neg && s == "-") {
    return Err(MalformedToken)
  }
  Ok(acc)
}

///|
/// Issues an HMAC-SHA256 authenticated token for `subject` with `scopes` and TTL.
pub fn issue_token(
  key : SigningKey,
  subject : String,
  scopes : Array[String],
  issued_at_ms : Int64,
  ttl_ms : Int64,
) -> Result[Token, AuthError] {
  if ttl_ms <= 0L {
    return Err(InvalidTtl(ttl_ms))
  }
  if issued_at_ms > 9223372036854775807L - ttl_ms {
    return Err(NumericOverflow("exp"))
  }
  let norm = normalize_subject(subject)
  if norm.length() == 0 {
    return Err(EmptySubject)
  }
  if has_delimiter(norm) {
    return Err(MalformedToken)
  }
  let scope_str = match join_scopes(scopes) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let exp = issued_at_ms + ttl_ms
  let payload = "sub=" +
    norm +
    ";scopes=" +
    scope_str +
    ";iat=" +
    issued_at_ms.to_string() +
    ";exp=" +
    exp.to_string()
  let sig = sign_payload(key, payload)
  Ok(Token::new(payload + ";sig=" + sig))
}

///|
/// Authenticates an HMAC-SHA256 bearer token under `key` and enforces live expiry
/// against the explicit trusted `clock`. Rejects duplicate fields, numeric overflow,
/// invalid signatures, and expired tokens (`clock.now_ms() >= claims.expires_at_ms`).
pub fn[C : @clock.Clock] verify(
  key : SigningKey,
  token : Token,
  clock : C,
) -> Result[Claims, AuthError] {
  let mut sub : String? = None
  let mut scopes_raw : String? = None
  let mut iat_opt : Int64? = None
  let mut exp_opt : Int64? = None
  let mut sig_opt : String? = None

  for part in token.raw.split(";") {
    let seg = part.to_owned()
    match seg.strip_prefix("sub=") {
      Some(v) =>
        match sub {
          Some(_) => return Err(DuplicateClaimField("sub"))
          None => sub = Some(v.to_owned())
        }
      None =>
        match seg.strip_prefix("scopes=") {
          Some(v) =>
            match scopes_raw {
              Some(_) => return Err(DuplicateClaimField("scopes"))
              None => scopes_raw = Some(v.to_owned())
            }
          None =>
            match seg.strip_prefix("iat=") {
              Some(v) =>
                match iat_opt {
                  Some(_) => return Err(DuplicateClaimField("iat"))
                  None =>
                    match parse_int64_checked(v.to_owned(), "iat") {
                      Ok(n) => iat_opt = Some(n)
                      Err(e) => return Err(e)
                    }
                }
              None =>
                match seg.strip_prefix("exp=") {
                  Some(v) =>
                    match exp_opt {
                      Some(_) => return Err(DuplicateClaimField("exp"))
                      None =>
                        match parse_int64_checked(v.to_owned(), "exp") {
                          Ok(n) => exp_opt = Some(n)
                          Err(e) => return Err(e)
                        }
                    }
                  None =>
                    match seg.strip_prefix("sig=") {
                      Some(v) =>
                        match sig_opt {
                          Some(_) => return Err(DuplicateClaimField("sig"))
                          None => sig_opt = Some(v.to_owned())
                        }
                      None => return Err(MalformedToken)
                    }
                }
            }
        }
    }
  }

  let (raw_sub, sc_str, iat, exp, sig) = match
    (sub, scopes_raw, iat_opt, exp_opt, sig_opt) {
    (Some(s), Some(sc), Some(i), Some(e), Some(sg)) => (s, sc, i, e, sg)
    _ => return Err(MalformedToken)
  }

  let norm_sub = normalize_subject(raw_sub)
  if norm_sub.length() == 0 {
    return Err(EmptySubject)
  }

  let payload = "sub=" +
    raw_sub +
    ";scopes=" +
    sc_str +
    ";iat=" +
    iat.to_string() +
    ";exp=" +
    exp.to_string()
  let expected_sig = sign_payload(key, payload)
  if !ct_equal_ascii(sig, expected_sig) {
    return Err(InvalidSignature)
  }
  let now = clock.now_ms()
  if exp <= iat || @clock.is_expired(exp, now) {
    return Err(ExpiredToken(exp, now))
  }
  Ok({
    subject: norm_sub,
    scopes: split_csv(sc_str),
    issued_at_ms: iat,
    expires_at_ms: exp,
    signature: sig,
  })
}

///|
pub fn has_scope(claims : Claims, required : String) -> Bool {
  for s in claims.scopes {
    if s == required {
      return true
    }
  }
  false
}
