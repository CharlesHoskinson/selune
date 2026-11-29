///|
fn test_key() -> @auth.SigningKey {
  match @auth.SigningKey::from_string("ledgerflow-unit-test-hmac-key-001") {
    Ok(k) => k
    Err(_) => abort("valid test signing key")
  }
}

///|
test "normalize_subject canonicalizes casing and colons" {
  assert_eq(@auth.normalize_subject("  Alice::Ops  "), "alice:ops")
  assert_eq(@auth.normalize_subject(":::Treasury:Admin:::"), "treasury:admin")
  assert_eq(@auth.normalize_subject("   "), "")
}

///|
test "extract_principal strips prefix and normalizes" {
  assert_eq(@auth.extract_principal("Principal Alice::Ops"), "alice:ops")
  assert_eq(@auth.extract_principal("Bearer  Bob:Audit "), "bob:audit")
  assert_eq(@auth.extract_principal("Carol"), "carol")
}

///|
test "verify authenticates HMAC-SHA256 token and enforces clock expiry" {
  let key = test_key()
  let other_key = match @auth.SigningKey::from_string("different-issuer-secret-key-999") {
    Ok(k) => k
    Err(_) => abort("valid other key")
  }
  let tok = match @auth.issue_token(
    key,
    "Alice:Ops",
    ["ledger:read", "ledger:write"],
    1000L,
    60000L,
  ) {
    Ok(t) => t
    Err(_) => abort("expected issued token")
  }
  let clk = @clock.FakeClock::new(60999L)
  match @auth.verify(key, tok, clk) {
    Ok(claims) => {
      assert_eq(claims.subject, "alice:ops")
      assert_eq(claims.issued_at_ms, 1000L)
      assert_eq(claims.expires_at_ms, 61000L)
      assert_eq(@auth.has_scope(claims, "ledger:write"), true)
      assert_eq(@auth.has_scope(claims, "admin"), false)
    }
    Err(_) => abort("expected valid token before expiry")
  }
  // Wrong signing key MUST fail
  assert_eq(@auth.verify(other_key, tok, clk) is Err(InvalidSignature), true)
  // Exact expiry boundary (now == exp) MUST fail
  clk.set_ms(61000L)
  assert_eq(@auth.verify(key, tok, clk) is Err(ExpiredToken(61000L, 61000L)), true)
}

///|
test "verify rejects tampered signature, duplicate fields, and numeric overflow" {
  let key = test_key()
  let clk = @clock.FakeClock::new(2000L)
  let tok = match @auth.issue_token(key, "alice", ["ledger:read"], 1000L, 5000L) {
    Ok(t) => t
    Err(_) => abort("expected token")
  }
  let tampered = @auth.Token::new(tok.as_string() + "deadbeef")
  assert_eq(@auth.verify(key, tampered, clk) is Err(InvalidSignature), true)
  assert_eq(@auth.verify(key, @auth.Token::new("garbage"), clk) is Err(MalformedToken), true)

  // Duplicate field attack
  let dup = @auth.Token::new("sub=alice;sub=admin;scopes=ledger:read;iat=1000;exp=9000;sig=00")
  assert_eq(@auth.verify(key, dup, clk) is Err(DuplicateClaimField("sub")), true)

  // Int64 overflow in exp field
  let ovf = @auth.Token::new(
    "sub=alice;scopes=ledger:read;iat=1000;exp=99999999999999999999999;sig=00",
  )
  assert_eq(@auth.verify(key, ovf, clk) is Err(NumericOverflow("exp")), true)

  // Weak key rejected
  assert_eq(@auth.SigningKey::from_string("short") is Err(WeakSigningKey), true)
}
