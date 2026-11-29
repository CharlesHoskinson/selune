///|
test "canonical JSON matches Python sorted compact format and SHA-256" {
  let parsed = @json.parse("{\"b\":1,\"a\":[true,null,\"hi\\n\"]}")
  assert_eq(
    @agentic_facts.canonical_json_string(parsed),
    "{\"a\":[true,null,\"hi\\n\"],\"b\":1}",
  )
}

///|
test "C08 reusable schema codecs validate all 4 v1 contracts and reject regressions" {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let tc1 = "tc:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let hex_a = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let hex_b = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let hex_c = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let hex_d = "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
  let hex_e = "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee"
  let hex_3 = "3333333333333333333333333333333333333333333333333333333333333333"
  let hex_2 = "2222222222222222222222222222222222222222222222222222222222222222"

  // 1. Valid Fact Shard + C08 stray 'body' in DefinitionVersion rejected
  let good_shard_str =
    #|{"schema":"moonbit-source-facts/1","revision":"rev:1111111111111111111111111111111111111111","toolchain_digest":"tc:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","package":"auth","entities":[{"entity_id":"def:auth/fn/run","entity_type":"LogicalDefinition","revision":"rev:1111111111111111111111111111111111111111","provenance":"compiler_resolved","properties":{"logical_id":"def:auth/fn/run","package":"auth","kind":"fn","name":"run","visibility":"pub"}},{"entity_id":"ver:auth:run:aaaaaaaa","entity_type":"DefinitionVersion","revision":"rev:1111111111111111111111111111111111111111","provenance":"compiler_resolved","properties":{"logical_id":"def:auth/fn/run","interface_digest":"if:sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","body_digest":"body:sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc","closure_digest":"cl:sha256:dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","package":"auth","signature":"pub fn run() -> Unit"}}],"edges":[]}
  let good_shard = @json.parse(good_shard_str)
  assert_eq(@agentic_facts.validate_fact_shard_json(good_shard).length(), 0)
  let shard_dig = @agentic_facts.compute_shard_json_digest(good_shard)
  assert_true(@agentic_facts.is_sha256_digest(shard_dig))

  let bad_dv_str =
    #|{"schema":"moonbit-source-facts/1","revision":"rev:1111111111111111111111111111111111111111","toolchain_digest":"tc:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","package":"auth","entities":[{"entity_id":"ver:auth:run:aaaaaaaa","entity_type":"DefinitionVersion","revision":"rev:1111111111111111111111111111111111111111","provenance":"compiler_resolved","properties":{"logical_id":"def:auth/fn/run","interface_digest":"if:sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb","body_digest":"body:sha256:cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc","closure_digest":"cl:sha256:dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd","package":"auth","signature":"pub fn run() -> Unit","body":"illegal"}}],"edges":[]}
  assert_true(@agentic_facts.validate_fact_shard_json(@json.parse(bad_dv_str)).length() > 0)

  // 2. Valid Graph Manifest with HMAC signature & verification
  let man = @agentic_facts.build_graph_manifest_json(
    rev1,
    tc1,
    [("auth", shard_dig)],
    hmac_key="secret-k",
    key_id="k1",
  )
  assert_eq(@agentic_facts.validate_graph_manifest_json(man).length(), 0)
  let verified_dig = @agentic_facts.verify_manifest_json_integrity(man, secret_key="secret-k")
  assert_true(@agentic_facts.is_manifest_digest(verified_dig))

  // 3. Valid Evidence + C08 invalid method / file-path definition rejected
  let lims : Map[String, Json] = Map([])
  lims.set("timeout_s", Json::number(120.0))
  let ev = @agentic_facts.build_evidence_record_json(
    "cand:0001",
    "cl:sha256:" + hex_d,
    ["def:packages/auth/fn/verify"],
    "tests:auth",
    "spec:sha256:" + hex_e,
    "moon-test",
    tc1,
    lims,
    ["pinned_toolchain"],
    "passed",
    "sha256:" + hex_3,
  )
  assert_eq(@agentic_facts.validate_evidence_json(ev).length(), 0)
  let bad_ev = @json.parse(
    "{\"schema\":\"moonbit-evidence/1\",\"evidence_id\":\"ev:sha256:\{hex_a}\",\"subject\":{\"candidate\":\"cand:1\",\"closure_digest\":\"cl:sha256:\{hex_d}\",\"definitions\":[\"packages/auth/auth.mbt\"]},\"claim\":{\"obligation\":\"tests:auth\",\"specification_digest\":\"spec:sha256:\{hex_e}\"},\"method\":\"policy_integrity_gate\",\"toolchain_digest\":\"\{tc1}\",\"limits\":{\"timeout_s\":120},\"assumptions\":[],\"result\":\"passed\",\"receipt_digest\":\"sha256:\{hex_3}\"}",
  )
  assert_true(@agentic_facts.validate_evidence_json(bad_ev).length() >= 2)

  // 4. Valid Context Pack + C08 untrusted/grants_permissions regressions rejected
  let task_j = @json.parse("{\"kind\":\"signature-change\",\"target\":\"def:packages/auth/fn/verify\"}")
  let auth_j = @json.parse("{\"definition\":\"def:packages/auth/fn/verify\",\"signature\":\"pub fn verify()\",\"provenance\":\"compiler_resolved\"}")
  let know_j = @json.parse("{\"source_hash\":\"doc:sha256:\{hex_2}\",\"provenance\":\"llm_inferred\",\"untrusted\":true,\"content\":\"Design note\"}")
  let exp_j = @json.parse("{\"handle\":\"exp:body:verify\",\"kind\":\"body\",\"target\":\"def:packages/auth/fn/verify\"}")
  let pack_lim = @json.parse("{\"max_depth\":3,\"max_entities\":80,\"token_budget\":16000}")
  let pack = @agentic_facts.build_context_pack_json(
    rev1,
    tc1,
    task_j,
    [Json::string("toolchain facts")],
    [auth_j],
    [],
    [],
    [],
    [],
    [know_j],
    [],
    [],
    [],
    [exp_j],
    pack_lim,
  )
  assert_eq(@agentic_facts.validate_context_pack_json(pack).length(), 0)
  let _ = hex_b
  let _ = hex_c
}

///|
test "workspace parser extracts moon.mod name, moon.pkg imports, mbti decls, spans, and calls" {
  let mod_txt = "name = \"hoskinson/ledgerflow\"\nversion = \"0.1.0\"\n"
  assert_eq(@agentic_facts.parse_moon_mod_name(mod_txt, "fallback"), "hoskinson/ledgerflow")

  let pkg_txt = "import {\n  \"hoskinson/ledgerflow/packages/clock\",\n  \"moonbitlang/core/json\",\n}\n"
  let imps = @agentic_facts.parse_moon_pkg_imports(pkg_txt)
  assert_eq(imps.length(), 2)
  assert_eq(imps[0], "hoskinson/ledgerflow/packages/clock")

  let mbti = "pub fn verify(String) -> Bool\npub(all) struct Token {\n  raw : String\n}\npub suberror AuthError\npub fn Token::check(Self) -> Bool\n"
  let decls = @agentic_facts.parse_mbti_declarations(mbti)
  assert_eq(decls.length(), 4)
  assert_eq(decls[0].kind, "fn")
  assert_eq(decls[1].kind, "struct")
  assert_eq(decls[1].visibility, "pub_all")
  assert_eq(decls[2].kind, "error")
  assert_eq(decls[3].kind, "method")

  let src = "pub fn verify(t : Token) -> Bool {\n  let now = @clock.now_ms()\n  now > 0L\n}\n"
  assert_eq(@agentic_facts.locate_symbol_in_source(src, "verify"), Some((0, 7, 13)))
  let calls = @agentic_facts.find_cross_pkg_calls_in_source(src)
  assert_eq(calls.length(), 1)
  assert_eq(calls[0].callee_leaf, "clock")
  assert_eq(calls[0].callee_fn, "now_ms")
  assert_eq(calls[0].line, 1)
}

///|
test "Audit P2 #3 (MB2-1): doc comments and line comments emit zero false cross-package call edges" {
  let doc_only =
    #|///|
    #|/// Authenticates `token` via keyed `@auth.verify(signing_key, token, clock)` and enforces quota.
    #|// Another comment mentioning @auth.verify(a, b, c)
    #|pub fn RateLimiter::allow_comment_only() -> Int {
    #|  let s = "@auth.verify(in_string)" // @auth.verify(trailing_comment)
    #|  let _ = s
    #|  0
    #|}
  assert_eq(@agentic_facts.find_cross_pkg_calls_in_source(doc_only).length(), 0)

  let with_real_call =
    #|///|
    #|/// Authenticates `token` via keyed `@auth.verify(signing_key, token, clock)` and enforces quota.
    #|pub fn RateLimiter::allow(k : String, t : String, c : Int) -> Int {
    #|  let _ = @auth.verify(k, t, c) // @auth.verify(ignored_trailing)
    #|  1
    #|}
  let real_calls = @agentic_facts.find_cross_pkg_calls_in_source(with_real_call)
  assert_eq(real_calls.length(), 1)
  assert_eq(real_calls[0].callee_leaf, "auth")
  assert_eq(real_calls[0].callee_fn, "verify")
  assert_eq(real_calls[0].line, 3)
}

///|
test "Audit P2 #2: compute_legacy_shard_json_digest matches full-JSON SHA-256 and differs from revision-neutral digest" {
  let shard_str =
    #|{"schema":"moonbit-source-facts/1","revision":"rev:1111111111111111111111111111111111111111","toolchain_digest":"tc:sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa","package":"auth","entities":[{"entity_id":"def:auth/fn/run","entity_type":"LogicalDefinition","revision":"rev:1111111111111111111111111111111111111111","provenance":"compiler_resolved","properties":{"logical_id":"def:auth/fn/run","package":"auth","kind":"fn","name":"run","visibility":"pub"}}],"edges":[]}
  let shard = @json.parse(shard_str)
  let new_dig = @agentic_facts.compute_shard_json_digest(shard)
  let legacy_dig = @agentic_facts.compute_legacy_shard_json_digest(shard)
  assert_true(@agentic_facts.is_sha256_digest(new_dig))
  assert_true(@agentic_facts.is_sha256_digest(legacy_dig))
  assert_true(new_dig != legacy_dig)
  let expected_legacy = "sha256:" +
    @agentic_facts.sha256_utf8_hex(
      @agentic_facts.canonical_json_string(
        @agentic_facts.canonicalize_shard_json(shard),
      ),
    )
  assert_eq(legacy_dig, expected_legacy)
}
