///| Sample MoonBit source fixture for tree-sitter bridge testing
#derive(Show, Eq)
pub(all) struct Token {
  raw : String
  issued_at : Int64
}

pub(all) enum AuthError {
  Expired
  InvalidSignature(String)
} derive(Show)

pub(open) trait Clock {
  now_ms(Self) -> Int64
}

pub const MAX_SKEW_MS : Int64 = 5000L

pub let default_issuer : String = "ledgerflow"

pub extern "c" fn native_hash_len(len : Int) -> Int = "c_native_hash_len"

pub fn Token::is_fresh(self : Token, now : Int64) -> Bool {
  let age = now - self.issued_at
  age <= MAX_SKEW_MS
}

pub fn verify(token : Token, now : Int64) -> Bool raise AuthError {
  if token.is_fresh(now) {
    true
  } else {
    raise Expired
  }
}

pub impl Eq for Token with equal(self, other) {
  self.raw == other.raw && self.issued_at == other.issued_at
}

test "token freshness" {
  let t : Token = { raw: "abc", issued_at: 100L }
  ignore(t.is_fresh(200L))
}
