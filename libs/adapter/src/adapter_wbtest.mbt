///| Whitebox tests for internal helpers in hoskinson/agentic_adapter/src.

///|
test "sha256_utf8_hex matches standard RFC vector for abc" {
  assert_eq(
    sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
test "normalize_extension adds leading dot and trims whitespace" {
  assert_eq(normalize_extension("mbt"), ".mbt")
  assert_eq(normalize_extension(".rs"), ".rs")
  assert_eq(normalize_extension("  pyi  "), ".pyi")
  assert_eq(normalize_extension("   "), "")
}

///|
test "trust tier priority orders Tier A < Tier B < Tier C" {
  assert_true(TierACompiler.priority() < TierBLspScip.priority())
  assert_true(TierBLspScip.priority() < TierCTreesitter.priority())
  assert_eq(parse_trust_tier("tier_a_compiler"), Some(TierACompiler))
  assert_eq(parse_trust_tier("tier_b_lsp_scip"), Some(TierBLspScip))
  assert_eq(parse_trust_tier("tier_c_treesitter"), Some(TierCTreesitter))
  assert_eq(parse_trust_tier("tier_z_invalid"), None)
}

///|
test "escape_json escapes quotes, backslashes, and control characters" {
  assert_eq(escape_json("a\"b\\c\nd\te"), "a\\\"b\\\\c\\nd\\te")
}

///|
test "array_has_duplicates detects duplicate entries" {
  assert_eq(array_has_duplicates([".mbt", ".mbti"]), None)
  assert_eq(array_has_duplicates([".ts", ".tsx", ".ts"]), Some(".ts"))
}
