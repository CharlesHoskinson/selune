///|
test "Draft 2020-12 graph manifest schema validator accepts valid & rejects invalid docs" {
  let sha = "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
  let valid_json =
    #|{
    #|  "schema": "moonbit-graph-manifest/1",
    #|  "revision": "rev:abcdef0123456",
    #|  "toolchain_digest": "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "fact_schema": "moonbit-source-facts/1",
    #|  "shards": {
    #|    "packages/auth": "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    #|  },
    #|  "knowledge_layer": null,
    #|  "manifest_digest": "man:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    #|}
  let parsed = @json.parse(valid_json)
  assert_eq(validate_graph_manifest_schema(parsed), Ok(()))
  assert_true(is_re_sha256(sha))

  // Reject unexpected extra property (additionalProperties: false)
  let bad_extra =
    #|{
    #|  "schema": "moonbit-graph-manifest/1",
    #|  "revision": "rev:abcdef0123456",
    #|  "toolchain_digest": "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "fact_schema": "moonbit-source-facts/1",
    #|  "shards": {},
    #|  "knowledge_layer": null,
    #|  "extra_bad_field": 1
    #|}
  assert_true(validate_graph_manifest_schema(@json.parse(bad_extra)) is Err(_))

  // Reject invalid revision pattern
  let bad_rev =
    #|{
    #|  "schema": "moonbit-graph-manifest/1",
    #|  "revision": "rev:XYZ",
    #|  "toolchain_digest": "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "fact_schema": "moonbit-source-facts/1",
    #|  "shards": {},
    #|  "knowledge_layer": null
    #|}
  assert_true(validate_graph_manifest_schema(@json.parse(bad_rev)) is Err(_))
}

///|
test "Draft 2020-12 context pack & evidence schema validators enforce structural invariants" {
  let valid_pack =
    #|{
    #|  "schema": "moonbit-context-pack/1",
    #|  "pack_id": "ctx:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "revision": "rev:abcdef0123456",
    #|  "toolchain_digest": "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "task": { "kind": "inspect", "target": "auth.verify" },
    #|  "shared_prefix": ["stable-prefix"],
    #|  "authoritative": [
    #|    {
    #|      "definition": "def:packages/auth/fn/verify",
    #|      "signature": "pub fn verify(tok : String) -> Bool",
    #|      "provenance": "compiler_resolved",
    #|      "depth": 0
    #|    }
    #|  ],
    #|  "dependencies": [],
    #|  "dependents": [],
    #|  "tests": [],
    #|  "obligations": [],
    #|  "knowledge": [],
    #|  "excluded": [],
    #|  "unsupported": [],
    #|  "flagged": [],
    #|  "expansion_handles": [
    #|    { "handle": "exp:h1", "kind": "body", "target": "def:packages/auth/fn/verify", "estimated_tokens": 42 }
    #|  ],
    #|  "limits": { "max_depth": 2, "max_entities": 64, "token_budget": 12000, "estimated_tokens": 128 }
    #|}
  assert_eq(validate_context_pack_schema(@json.parse(valid_pack)), Ok(()))

  let valid_ev =
    #|{
    #|  "schema": "moonbit-evidence/1",
    #|  "evidence_id": "ev:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "subject": {
    #|    "candidate": "cand:sha256:abc123",
    #|    "closure_digest": "cl:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|    "definitions": ["def:packages/auth/fn/verify"]
    #|  },
    #|  "claim": {
    #|    "obligation": "compile:packages/auth",
    #|    "specification_digest": "spec:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    #|  },
    #|  "method": "moon-check",
    #|  "toolchain_digest": "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "limits": { "timeout_s": 60 },
    #|  "assumptions": ["hermetic-bwrap"],
    #|  "result": "passed",
    #|  "receipt_digest": "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "cacheable": true
    #|}
  assert_eq(validate_evidence_schema(@json.parse(valid_ev)), Ok(()))

  // Timeout evidence with cacheable=true must be rejected (allOf rule)
  let bad_ev_cache =
    #|{
    #|  "schema": "moonbit-evidence/1",
    #|  "evidence_id": "ev:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "subject": {
    #|    "candidate": "cand:sha256:abc123",
    #|    "closure_digest": "cl:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|    "definitions": ["def:packages/auth/fn/verify"]
    #|  },
    #|  "claim": {
    #|    "obligation": "compile:packages/auth",
    #|    "specification_digest": "spec:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    #|  },
    #|  "method": "moon-check",
    #|  "toolchain_digest": "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "limits": { "timeout_s": 60 },
    #|  "assumptions": ["hermetic-bwrap"],
    #|  "result": "timeout",
    #|  "receipt_digest": "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "cacheable": true
    #|}
  assert_true(validate_evidence_schema(@json.parse(bad_ev_cache)) is Err(_))

  // Duplicate definitions must be rejected (uniqueItems: true)
  let bad_ev_dup =
    #|{
    #|  "schema": "moonbit-evidence/1",
    #|  "evidence_id": "ev:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "subject": {
    #|    "candidate": "cand:sha256:abc123",
    #|    "closure_digest": "cl:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|    "definitions": ["def:packages/auth/fn/verify", "def:packages/auth/fn/verify"]
    #|  },
    #|  "claim": {
    #|    "obligation": "compile:packages/auth",
    #|    "specification_digest": "spec:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    #|  },
    #|  "method": "moon-check",
    #|  "toolchain_digest": "tc:sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef",
    #|  "limits": { "timeout_s": 60 },
    #|  "assumptions": ["hermetic-bwrap"],
    #|  "result": "passed",
    #|  "receipt_digest": "sha256:0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef"
    #|}
  assert_true(validate_evidence_schema(@json.parse(bad_ev_dup)) is Err(_))
}

///|
test "Raw HTTP header parser normalizes header names case-insensitively" {
  let hdrs = parse_raw_headers(
    "Content-Type: application/json\r\nX-Stateless-Instance: replica-B\r\nCache-Control: public, max-age=300\r\n",
  )
  assert_eq(hdrs.get("content-type"), Some("application/json"))
  assert_eq(hdrs.get("x-stateless-instance"), Some("replica-B"))
  assert_eq(hdrs.get("cache-control"), Some("public, max-age=300"))
  assert_true(hdrs.get("mcp-session-id") is None)
}
