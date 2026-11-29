///| Cross-target (native, wasm, js) unit tests for `libs/syntax/cmd` helpers.

///|
test "splice_bytes replaces exact UTF-8 byte ranges" {
  let orig = @utf8.encode("fn f() { 1 }")
  let rep = @utf8.encode("{ 2 + 2 }")
  let spliced = splice_bytes(orig, 7, 12, rep)
  assert_eq(@utf8.decode_lossy(spliced), "fn f() { 2 + 2 }")
}

///|
test "replace_first_brace inserts text after opening brace only once" {
  assert_eq(
    replace_first_brace("{ a { b } }", " /* c */"),
    "{ /* c */ a { b } }",
  )
}

///|
test "repeat_str and path helpers work across targets" {
  assert_eq(repeat_str("ab", 3), "ababab")
  assert_eq(path_join("/repo", "libs/syntax"), "/repo/libs/syntax")
  assert_eq(path_parent("/repo/libs/syntax"), "/repo/libs")
}
