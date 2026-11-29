///| Tests for `hoskinson/agentic_syntax`:
/// - Pure MoonBit extraction across `.mbt`, `.mbti`, `moon.pkg`, `.mbtp`
/// - Exact JSON round-trip & decoding of real `mbt-ts-bridge` output
/// - Edit target anchors (`DeclAnchor`, `NameAnchor`, `SignatureAnchor`, `BodyAnchor`) + safe splicing
/// - Trait coherence set & protected obligation extraction

///|
test "detect_file_kind covers .mbt, .mbti, moon.pkg, .mbtp" {
  assert_eq(@agentic_syntax.detect_file_kind("auth/verify.mbt"), @agentic_syntax.Mbt)
  assert_eq(@agentic_syntax.detect_file_kind("auth/pkg.generated.mbti"), @agentic_syntax.Mbti)
  assert_eq(@agentic_syntax.detect_file_kind("auth/moon.pkg"), @agentic_syntax.MoonPkg)
  assert_eq(@agentic_syntax.detect_file_kind("ledger/props.mbtp"), @agentic_syntax.Mbtp)
}

///|
test "extract_source on .mbt extracts structs, derives, externs, methods, tests, and edit anchors" {
  let src =
    #|///| Token model
    #|#derive(Show, Eq)
    #|pub(all) struct Token {
    #|  raw : String
    #|}
    #|
    #|pub extern "c" fn native_len(n : Int) -> Int = "c_native_len"
    #|
    #|pub fn Token::is_valid(self : Token) -> Bool {
    #|  self.raw.length() > 0
    #|}
    #|
    #|pub impl Eq for Token with equal(self, other) {
    #|  self.raw == other.raw
    #|}
    #|
    #|test "valid token" {
    #|  let t : Token = { raw: "ok" }
    #|  assert_true(t.is_valid())
    #|}
    #|
  let ex = @agentic_syntax.extract_source(src, path="auth/token.mbt")
  assert_eq(ex.file_kind, @agentic_syntax.Mbt)
  assert_false(ex.has_error)
  assert_eq(ex.declarations.length(), 5)

  let tok = @agentic_syntax.find_declaration(ex, "Token").unwrap()
  assert_eq(tok.kind, "struct")
  assert_eq(tok.visibility, "pub(all)")
  assert_eq(tok.derives, ["Show", "Eq"])

  let ext = @agentic_syntax.find_declaration(ex, "native_len").unwrap()
  assert_true(ext.is_extern)
  assert_eq(ex.foreign_exports.length(), 1)
  assert_eq(ex.foreign_exports[0].symbol, "c_native_len")

  // Test ReplaceBody using exact BodyAnchor!
  let body_anchor = @agentic_syntax.find_edit_anchor(
    ex,
    "Token::is_valid",
    @agentic_syntax.BodyAnchor,
  ).unwrap()
  let patched = @agentic_syntax.apply_anchor_replacement(
    src,
    body_anchor,
    "{\n  self.raw.length() > 3\n}",
  ).unwrap()
  assert_true(patched.contains("self.raw.length() > 3"))
  assert_true(patched.contains("pub fn Token::is_valid(self : Token) -> Bool"))

  // Protected obligations include test
  let obs = @agentic_syntax.extract_protected_obligations(ex)
  assert_eq(obs.length(), 1)
  assert_eq(obs[0].kind, "test")
  assert_eq(obs[0].name, "valid token")
}

///|
test "extract_source on .mbti extracts package, imports, and trait coherence impls" {
  let mbti =
    #|// Generated using `moon info`
    #|package "hoskinson/ledgerflow/auth"
    #|
    #|import {
    #|  "hoskinson/ledgerflow/clock",
    #|}
    #|
    #|pub fn verify(String, Int64) -> Bool
    #|pub impl Eq for Token
    #|pub impl Show for Token
    #|
  let ex = @agentic_syntax.extract_source(mbti, path="auth/pkg.generated.mbti")
  assert_eq(ex.file_kind, @agentic_syntax.Mbti)
  assert_eq(ex.package_name, Some("hoskinson/ledgerflow/auth"))
  assert_eq(ex.imports.length(), 1)
  assert_eq(ex.imports[0].pkg, "hoskinson/ledgerflow/clock")
  let coh = @agentic_syntax.extract_trait_coherence_set(ex)
  assert_eq(coh, ["pub impl Eq for Token", "pub impl Show for Token"])
}

///|
test "extract_source on moon.pkg extracts main/test imports and foreign link exports" {
  let pkg =
    #|import {
    #|  "hoskinson/ledgerflow/clock" @clk,
    #|}
    #|import {
    #|  "moonbitlang/core/quickcheck",
    #|} for "test"
    #|options(
    #|  link: {
    #|    "js": { "exports": ["verify", "is_valid"] },
    #|  },
    #|)
    #|
  let ex = @agentic_syntax.extract_source(pkg, path="auth/moon.pkg")
  assert_eq(ex.file_kind, @agentic_syntax.MoonPkg)
  assert_eq(ex.imports.length(), 2)
  assert_eq(ex.imports[0].alias_, Some("@clk"))
  assert_eq(ex.imports[1].for_kind, "test")
  assert_eq(ex.foreign_exports.length(), 2)
  assert_eq(ex.foreign_exports[0].target, "js")
  assert_eq(ex.foreign_exports[0].symbol, "verify")
}

///|
test "extract_source on .mbtp extracts predicate, logic_fn, and lemma as protected obligations" {
  let mbtp =
    #|pub predicate non_neg(x : Int) {
    #|  x >= 0
    #|}
    #|pub fn add_bal(a : Int, b : Int) -> Int {
    #|  a + b
    #|}
    #|pub lemma bal_ok(a : Int, b : Int) where { witness: a + b } {
    #|  ()
    #|}
    #|
  let ex = @agentic_syntax.extract_source(mbtp, path="ledger/inv.mbtp")
  assert_eq(ex.file_kind, @agentic_syntax.Mbtp)
  assert_eq(ex.declarations.length(), 3)
  let obs = @agentic_syntax.extract_protected_obligations(ex)
  assert_eq(obs.length(), 3)
  assert_eq(obs[0].kind, "predicate")
  assert_eq(obs[1].kind, "logic_fn")
  assert_eq(obs[2].kind, "lemma")
}

///|
test "parse_bridge_json decodes real mbt-ts-bridge JSON and round-trips losslessly" {
  let bridge_json =
    #|{"schema":"moonbit-syntax-extract/1","grammar":"tree-sitter-moonbit","file_kind":"mbt","path":"sample.mbt","has_error":false,"error_count":0,"errors":[],"package_name":null,"imports":[],"foreign_exports":[{"kind":"extern_fn","name":"native_len","target":"extern \"c\"","symbol":"c_native_len","span":{"start_byte":0,"end_byte":58,"start_row":0,"start_col":0,"end_row":0,"end_col":58}}],"declarations":[{"kind":"fn","name":"verify","receiver":null,"trait_name":null,"target_type":null,"visibility":"pub","is_async":false,"is_extern":false,"extern_linkage":null,"extern_source":null,"attributes":[],"derives":[],"has_body":true,"span":{"start_byte":60,"end_byte":105,"start_row":2,"start_col":0,"end_row":4,"end_col":1},"name_span":{"start_byte":67,"end_byte":73,"start_row":2,"start_col":7,"end_row":2,"end_col":13},"signature_span":{"start_byte":60,"end_byte":95,"start_row":2,"start_col":0,"end_row":2,"end_col":35},"body_span":{"start_byte":96,"end_byte":105,"start_row":2,"start_col":36,"end_row":4,"end_col":1},"signature_text":"pub fn verify(s : String) -> Bool","body_text":"{\n  true\n}","anchors":{"decl":{"start_byte":60,"end_byte":105,"start_line":3,"end_line":5},"name":{"start_byte":67,"end_byte":73,"start_line":3,"end_line":3},"signature":{"start_byte":60,"end_byte":95,"start_line":3,"end_line":3},"body":{"start_byte":96,"end_byte":105,"start_line":3,"end_line":5}}}]}
  let decoded = @agentic_syntax.parse_bridge_json(bridge_json)
  assert_eq(decoded.grammar, "tree-sitter-moonbit")
  assert_eq(decoded.declarations.length(), 1)
  assert_eq(decoded.declarations[0].name, "verify")
  assert_eq(decoded.foreign_exports[0].symbol, "c_native_len")

  // Round-trip through to_json_string -> parse_bridge_json
  let reencoded = @agentic_syntax.to_json_string(decoded)
  let reparsed = @agentic_syntax.parse_bridge_json(reencoded)
  assert_eq(reparsed, decoded)
}
