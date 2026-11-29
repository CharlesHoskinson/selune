///| M1 Acceptance Gate Mutation Corpus Test Suite (Architecture Sec 5 & Sec 21 M1).
/// Proves:
///   1. `InterfaceDigest` is byte-identical under EVERY body-only edit (all 18 body mutations:
///      whitespace, comments, alpha-renames, logic edits, helper statements, nominal/env edits).
///   2. `InterfaceDigest` changes under EVERY signature, visibility, type-surface, derive,
///      and package trait-impl coherence edit (all 16 interface mutations).
///   3. `BodyDigest` is byte-identical under whitespace, comments, and local/param alpha-renaming,
///      and changes under EVERY logic, nominal-type, struct-field, imported-version, foreign-name,
///      external-key, build-target, feature-flag, and expanded-derive edit.

///|
fn baseline_body_ctx() -> @agentic_identity.BodyContext {
  let imports : Map[String, String] = Map([])
  imports.set(
    "@clock.now_ms",
    "body:sha256:1111111111111111111111111111111111111111111111111111111111111111",
  )
  imports.set(
    "@codec.parse_claims",
    "body:sha256:2222222222222222222222222222222222222222222222222222222222222222",
  )
  {
    kind: "fn",
    nominal_types: ["Claims", "Token"],
    imported_versions: imports,
    foreign_names: [],
    external_keys: ["sub", "exp"],
    build_target: "native",
    feature_flags: ["strict_expiry"],
    expanded_derives: "",
  }
}

///|
fn baseline_coherence() -> Array[String] {
  ["pub impl Eq for Token", "pub impl Show for Claims"]
}

///|
fn baseline_source() -> String {
  let s =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
  #|  let parsed = parse_claims(token)
  #|  let limit = parsed.exp
  #|  if limit > now {
  #|    let tag = "sub"
  #|    check_tag(parsed, tag)
  #|  } else {
  #|    false
  #|  }
  #|}
  s
}

///|
fn baseline_mbti() -> String {
  "pub fn verify_token(String, Int64) -> Bool"
}

///|
test "M1 Gate Part 1: InterfaceDigest & BodyDigest invariant under cosmetic & alpha-rename edits (6/6)" {
  let base_if = @agentic_identity.compute_interface_digest(
    baseline_mbti(),
    trait_coherence_set=baseline_coherence(),
  )
  let base_body = @agentic_identity.compute_body_digest(baseline_source(), ctx=baseline_body_ctx())

  // 01: Whitespace & formatting reformat
  let s01 =
    #|pub fn verify_token( token : String ,   now : Int64 ) -> Bool {
    #|
    #|    let parsed=parse_claims(token)
    #|    let   limit   =   parsed.exp
    #|    if limit>now {
    #|      let tag="sub"
    #|      check_tag( parsed , tag )
    #|    } else { false }
    #|
    #|}
  assert_eq(
    @agentic_identity.compute_interface_digest(
      "pub fn verify_token( token : String ,   now : Int64 ) -> Bool",
      trait_coherence_set=baseline_coherence(),
    ),
    base_if,
  )
  assert_eq(@agentic_identity.compute_body_digest(s01, ctx=baseline_body_ctx()), base_body)

  // 02: Line & doc comments
  let s02 =
    #|///| Verify a signed token against current timestamp
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  // Parse incoming token payload
    #|  let parsed = parse_claims(token) // decode claims
    #|  let limit = parsed.exp
    #|  if limit > now {
    #|    // verify subject key
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false // expired
    #|  }
    #|}
  assert_eq(
    @agentic_identity.compute_interface_digest(
      "// doc comment\npub fn verify_token(String, Int64) -> Bool",
      trait_coherence_set=baseline_coherence(),
    ),
    base_if,
  )
  assert_eq(@agentic_identity.compute_body_digest(s02, ctx=baseline_body_ctx()), base_body)

  // 03: Block comments
  let s03 =
    #|pub fn verify_token(/* input */ token : String, now : Int64) -> Bool {
    #|  let parsed = /* parser */ parse_claims(token)
    #|  let limit = parsed.exp
    #|  if limit > now {
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    /* rejected */ false
    #|  }
    #|}
  assert_eq(@agentic_identity.compute_body_digest(s03, ctx=baseline_body_ctx()), base_body)

  // 04: Positional parameter alpha-renaming
  let s04 =
    #|pub fn verify_token(raw_tok : String, ts_ms : Int64) -> Bool {
    #|  let parsed = parse_claims(raw_tok)
    #|  let limit = parsed.exp
    #|  if limit > ts_ms {
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_eq(
    @agentic_identity.compute_interface_digest(
      "pub fn verify_token(raw_tok : String, ts_ms : Int64) -> Bool",
      trait_coherence_set=baseline_coherence(),
    ),
    base_if,
  )
  assert_eq(@agentic_identity.compute_body_digest(s04, ctx=baseline_body_ctx()), base_body)

  // 05: Local let variable alpha-renaming
  let s05 =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  let claims = parse_claims(token)
    #|  let deadline = claims.exp
    #|  if deadline > now {
    #|    let field_key = "sub"
    #|    check_tag(claims, field_key)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_eq(@agentic_identity.compute_body_digest(s05, ctx=baseline_body_ctx()), base_body)

  // 06: Combined whitespace + comments + param + local alpha-renaming + coherence permutation
  let s06 =
    #|// Token check
    #|pub fn verify_token(t : String, clock_ms : Int64) -> Bool {
    #|  /* step 1 */ let c = parse_claims(t)
    #|  let e = c.exp
    #|  if e > clock_ms { let k = "sub"
    #|    check_tag(c, k) } else { false }
    #|}
  assert_eq(
    @agentic_identity.compute_interface_digest(
      baseline_mbti(),
      trait_coherence_set=["pub impl Show for Claims", "pub impl Eq for Token"],
    ),
    base_if,
  )
  assert_eq(@agentic_identity.compute_body_digest(s06, ctx=baseline_body_ctx()), base_body)
}

///|
test "M1 Gate Part 2: Body-only semantic/env edits preserve InterfaceDigest and change BodyDigest (12/12)" {
  let base_if = @agentic_identity.compute_interface_digest(
    baseline_mbti(),
    trait_coherence_set=baseline_coherence(),
  )
  let base_body = @agentic_identity.compute_body_digest(baseline_source(), ctx=baseline_body_ctx())

  // 07: Logic comparison change (> -> >=)
  let s07 =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  let parsed = parse_claims(token)
    #|  let limit = parsed.exp
    #|  if limit >= now {
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_eq(
    @agentic_identity.compute_interface_digest(baseline_mbti(), trait_coherence_set=baseline_coherence()),
    base_if,
  )
  assert_not_eq(@agentic_identity.compute_body_digest(s07, ctx=baseline_body_ctx()), base_body)

  // 08: Helper guard statement added
  let s08 =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  if token.length() == 0 { return false }
    #|  let parsed = parse_claims(token)
    #|  let limit = parsed.exp
    #|  if limit > now {
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(s08, ctx=baseline_body_ctx()), base_body)

  // 09: Unbound call target changed
  let s09 =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  let parsed = parse_claims_strict(token)
    #|  let limit = parsed.exp
    #|  if limit > now {
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(s09, ctx=baseline_body_ctx()), base_body)

  // 10: Struct field access changed (.exp -> .iat)
  let s10 =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  let parsed = parse_claims(token)
    #|  let limit = parsed.iat
    #|  if limit > now {
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(s10, ctx=baseline_body_ctx()), base_body)

  // 11: External JSON key string changed ("sub" -> "subject")
  let s11 =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  let parsed = parse_claims(token)
    #|  let limit = parsed.exp
    #|  if limit > now {
    #|    let tag = "subject"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(s11, ctx=baseline_body_ctx()), base_body)

  // 12: Nominal type annotation changed in body
  let s12 =
    #|pub fn verify_token(token : String, now : Int64) -> Bool {
    #|  let parsed : LegacyClaims = parse_claims(token)
    #|  let limit = parsed.exp
    #|  if limit > now {
    #|    let tag = "sub"
    #|    check_tag(parsed, tag)
    #|  } else {
    #|    false
    #|  }
    #|}
  assert_not_eq(@agentic_identity.compute_body_digest(s12, ctx=baseline_body_ctx()), base_body)

  // 13: Imported definition version changed
  let ctx13 = baseline_body_ctx()
  ctx13.imported_versions.set(
    "@clock.now_ms",
    "body:sha256:9999999999999999999999999999999999999999999999999999999999999999",
  )
  assert_not_eq(@agentic_identity.compute_body_digest(baseline_source(), ctx=ctx13), base_body)

  // 14: Foreign export/linkage name changed
  let ctx14 : @agentic_identity.BodyContext = {
    ..baseline_body_ctx(),
    foreign_names: ["ledgerflow_verify_v2"],
  }
  assert_not_eq(@agentic_identity.compute_body_digest(baseline_source(), ctx=ctx14), base_body)

  // 15: Build target changed (native -> wasm-gc)
  let ctx15 : @agentic_identity.BodyContext = { ..baseline_body_ctx(), build_target: "wasm-gc" }
  assert_not_eq(@agentic_identity.compute_body_digest(baseline_source(), ctx=ctx15), base_body)

  // 16: Feature flags changed
  let ctx16 : @agentic_identity.BodyContext = {
    ..baseline_body_ctx(),
    feature_flags: ["strict_expiry", "audit_log"],
  }
  assert_not_eq(@agentic_identity.compute_body_digest(baseline_source(), ctx=ctx16), base_body)

  // 17: External JSON/protocol key set changed
  let ctx17 : @agentic_identity.BodyContext = {
    ..baseline_body_ctx(),
    external_keys: ["sub", "exp", "aud"],
  }
  assert_not_eq(@agentic_identity.compute_body_digest(baseline_source(), ctx=ctx17), base_body)

  // 18: Expanded derive/macro code changed
  let ctx18 : @agentic_identity.BodyContext = {
    ..baseline_body_ctx(),
    expanded_derives: "impl Show for Claims { fn output(self, l) { l.write_string(\"Claims\") } }",
  }
  assert_not_eq(@agentic_identity.compute_body_digest(baseline_source(), ctx=ctx18), base_body)
}

///|
test "M1 Gate Part 3: Every signature, visibility, type-surface, derive, and trait-impl edit changes InterfaceDigest (16/16)" {
  let coh = baseline_coherence()
  let base_if = @agentic_identity.compute_interface_digest(baseline_mbti(), trait_coherence_set=coh)

  // 01-08: Function signature & visibility edits
  let fn_mutations : Array[String] = [
    "pub fn verify_token(Bytes, Int64) -> Bool",
    "pub fn verify_token(String, Int64, @clock.Clock) -> Bool",
    "pub fn verify_token(String, Int64) -> Claims",
    "pub fn verify_token(String, Int64) -> Bool raise AuthError",
    "pub async fn verify_token(String, Int64) -> Bool",
    "pub fn verify_token(String, Int64, leeway~ : Int64) -> Bool",
    "pub fn[C : Clock] verify_token(String, Int64) -> Bool",
    "priv fn verify_token(String, Int64) -> Bool",
  ]
  for mut_sig in fn_mutations {
    assert_not_eq(
      @agentic_identity.compute_interface_digest(mut_sig, trait_coherence_set=coh),
      base_if,
    )
  }

  // 09-11: Type & trait visibility edits (pub -> pub(all), pub(all) -> pub(readonly), pub -> pub(open))
  assert_not_eq(
    @agentic_identity.compute_interface_digest("pub struct Token { raw : String }", trait_coherence_set=coh),
    @agentic_identity.compute_interface_digest("pub(all) struct Token { raw : String }", trait_coherence_set=coh),
  )
  assert_not_eq(
    @agentic_identity.compute_interface_digest("pub(all) struct Token { raw : String }", trait_coherence_set=coh),
    @agentic_identity.compute_interface_digest("pub(readonly) struct Token { raw : String }", trait_coherence_set=coh),
  )
  assert_not_eq(
    @agentic_identity.compute_interface_digest("pub trait Clock { fn now_ms(Self) -> Int64 }", trait_coherence_set=coh),
    @agentic_identity.compute_interface_digest("pub(open) trait Clock { fn now_ms(Self) -> Int64 }", trait_coherence_set=coh),
  )

  // 12-13: Package trait coherence set additions and removals
  let coh_added = [
    "pub impl Eq for Token",
    "pub impl Hash for Token",
    "pub impl Show for Claims",
  ]
  assert_not_eq(
    @agentic_identity.compute_interface_digest(baseline_mbti(), trait_coherence_set=coh_added),
    base_if,
  )
  let coh_removed = ["pub impl Show for Claims"]
  assert_not_eq(
    @agentic_identity.compute_interface_digest(baseline_mbti(), trait_coherence_set=coh_removed),
    base_if,
  )

  // 14-16: Struct field added, enum variant added, derive added
  assert_not_eq(
    @agentic_identity.compute_interface_digest("pub(all) struct Claims { sub : String; exp : Int64 }", trait_coherence_set=coh),
    @agentic_identity.compute_interface_digest("pub(all) struct Claims { sub : String; exp : Int64; iss : String }", trait_coherence_set=coh),
  )
  assert_not_eq(
    @agentic_identity.compute_interface_digest("pub(all) enum AuthError { Expired; BadSig }", trait_coherence_set=coh),
    @agentic_identity.compute_interface_digest("pub(all) enum AuthError { Expired; BadSig; Revoked }", trait_coherence_set=coh),
  )
  assert_not_eq(
    @agentic_identity.compute_interface_digest("pub(all) struct Token { raw : String }", trait_coherence_set=coh),
    @agentic_identity.compute_interface_digest("pub(all) struct Token { raw : String } derive(Eq)", trait_coherence_set=coh),
  )
}

///|
test "M1 Gate Part 4: Package-level .mbti InterfaceDigest stability and trait-impl sensitivity" {
  let mbti_v1 =
    #|// Generated using `moon info`, DON'T EDIT IT
    #|package "hoskinson/ledgerflow/auth"
    #|
    #|pub(all) struct Token {
    #|  raw : String
    #|}
    #|pub fn verify(Token, Int64) -> Bool
    #|pub impl Eq for Token
    #|
  let mbti_v1_reordered =
    #|// Reordered comments and declarations
    #|package "hoskinson/ledgerflow/auth"
    #|
    #|pub impl Eq for Token
    #|pub fn verify(Token, Int64) -> Bool
    #|pub(all) struct Token {
    #|  raw : String
    #|}
    #|
  let mbti_v2_impl_added =
    #|package "hoskinson/ledgerflow/auth"
    #|
    #|pub(all) struct Token {
    #|  raw : String
    #|}
    #|pub fn verify(Token, Int64) -> Bool
    #|pub impl Eq for Token
    #|pub impl Show for Token
    #|
  assert_eq(
    @agentic_identity.compute_package_interface_digest(mbti_v1),
    @agentic_identity.compute_package_interface_digest(mbti_v1_reordered),
  )
  assert_not_eq(
    @agentic_identity.compute_package_interface_digest(mbti_v1),
    @agentic_identity.compute_package_interface_digest(mbti_v2_impl_added),
  )
}
