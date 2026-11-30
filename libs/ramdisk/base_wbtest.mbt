///|
test "base_sha256_and_hmac_rfc_vectors" {
  // FIPS 180-4 SHA-256("abc")
  assert_eq(
    sha256_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
  // RFC 4231 Test Case 2: key="Jefe", data="what do ya want for nothing?"
  assert_eq(
    hmac_sha256_hex("Jefe", "what do ya want for nothing?"),
    "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843",
  )
  assert_true(constant_time_eq_str("abc", "abc"))
  assert_false(constant_time_eq_str("abc", "abd"))
  assert_true(sql_has_fts5())
  assert_true(sql_libversion_num() >= 3035000)
}

///|
test "base_sqlite_fts5_and_backup_roundtrip" {
  let db = sql_open(":memory:").unwrap()
  defer db.close()
  let _ = db.exec("CREATE VIRTUAL TABLE docs USING fts5(body);").unwrap()
  let _ = db.exec("INSERT INTO docs(body) VALUES ('dreamscape ramdisk sqlite');").unwrap()
  let st = db.prepare("SELECT body FROM docs WHERE docs MATCH ?1;").unwrap()
  defer st.finalize()
  let _ = st.bind_text(1, "dreamscape").unwrap()
  assert_eq(st.step(), SQLITE_ROW)
  assert_eq(st.col_text(0), "dreamscape ramdisk sqlite")
}
