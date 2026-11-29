///|
test "non-code path filter strictly blocks MoonBit source, specs, and held-out tests" {
  assert_eq(@agentic_knowledge.is_allowed_non_code_path("docs/architecture.md").0, true)
  assert_eq(@agentic_knowledge.is_allowed_non_code_path("config/service.yaml").0, true)
  assert_eq(@agentic_knowledge.is_allowed_non_code_path("packages/auth/verify.mbt").0, false)
  assert_eq(@agentic_knowledge.is_allowed_non_code_path("packages/auth/pkg.generated.mbti").0, false)
  assert_eq(@agentic_knowledge.is_allowed_non_code_path("packages/ledger/inv.mbtp").0, false)
  assert_eq(@agentic_knowledge.is_allowed_non_code_path("spec/commit_queue.qnt").0, false)
  assert_eq(@agentic_knowledge.is_allowed_non_code_path("held_out_tests/notes.md").0, false)
}

///|
test "object store key is deterministic over (doc_hash, model, prompt_version)" {
  let k1 = @agentic_knowledge.compute_object_store_key(
    "sha256:abc",
    "graphify-structural-noncode-v1",
    "noncode-describes/1",
  )
  let k2 = @agentic_knowledge.compute_object_store_key(
    "sha256:abc",
    "graphify-structural-noncode-v1",
    "noncode-describes/1",
  )
  let k3 = @agentic_knowledge.compute_object_store_key(
    "sha256:abc",
    "graphify-structural-noncode-v1",
    "noncode-describes/2",
  )
  assert_eq(k1, k2)
  assert_true(k1 != k3)
  assert_true(k1.has_prefix("sha256:"))
}

///|
test "deterministic DESCRIBES edges carry parser_extracted provenance (never llm_inferred) and reject .mbt inputs" {
  let defs : Array[@agentic_knowledge.CompilerDefRef] = [
    {
      logical_id: "def:auth/fn/verify",
      qualified_name: "auth.verify",
      signature: "pub fn verify(Token, &Clock) -> Claims?",
    },
    {
      logical_id: "def:ledger/fn/post",
      qualified_name: "ledger.post",
      signature: "pub fn post(Entry) -> Unit",
    },
  ]
  let ok_edges = @agentic_knowledge.link_non_code_document(
    "docs/architecture.md",
    "arch_auth",
    "Authentication Boundary",
    "Function auth.verify checks tokens before ledger.post runs.",
    defs,
  )
  assert_eq(ok_edges.length(), 2)
  for e in ok_edges {
    assert_eq(e.relation, "DESCRIBES")
    assert_eq(e.provenance, "parser_extracted")
    assert_true(e.provenance != "llm_inferred")
  }
  let blocked = @agentic_knowledge.link_non_code_document(
    "packages/auth/verify.mbt",
    "code_node",
    "Code",
    "auth.verify",
    defs,
  )
  assert_eq(blocked.length(), 0)
}

///|
test "manifest knowledge_layer digest staleness helper detects drift and resolves fail-open state" {
  let d1 = "sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let d2 = "sha256:bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  assert_eq(
    @agentic_knowledge.check_manifest_knowledge_staleness(Some(d1), Some(d1)),
    (false, "fresh"),
  )
  let (stale_diff, reason_diff) = @agentic_knowledge.check_manifest_knowledge_staleness(
    Some(d1),
    Some(d2),
  )
  assert_true(stale_diff)
  assert_true(reason_diff.contains("manifest_digest_mismatch"))
  let (stale_missing, _) = @agentic_knowledge.check_manifest_knowledge_staleness(
    Some(d1),
    None,
  )
  assert_true(stale_missing)

  let sig = "pub fn verify(Token) -> Bool"
  let edge : @agentic_knowledge.DescribesEdge = {
    concept_id: "c1",
    concept_label: "Auth",
    relation: "DESCRIBES",
    target_def: "def:auth/fn/verify",
    provenance: "parser_extracted",
    doc_path: "docs/auth.md",
    mention: "auth.verify",
  }
  let fresh_state = @agentic_knowledge.resolve_knowledge_state_by_manifest(
    Some(d1),
    Some(d1),
    [edge],
  )
  let r_fresh = @agentic_knowledge.query_fail_open(
    "def:auth/fn/verify", sig, fresh_state,
  )
  assert_eq(r_fresh.knowledge_status, "ok")
  assert_eq(r_fresh.describes.length(), 1)

  let stale_state = @agentic_knowledge.resolve_knowledge_state_by_manifest(
    Some(d1),
    Some(d2),
    [edge],
  )
  let r_stale = @agentic_knowledge.query_fail_open(
    "def:auth/fn/verify", sig, stale_state,
  )
  assert_eq(r_stale.knowledge_status, "degraded")
  assert_true(r_stale.knowledge_reason.contains("stale:"))
  assert_eq(r_stale.describes.length(), 0)
  assert_eq(r_stale.source_wins, true)

  let unavail_state = @agentic_knowledge.resolve_knowledge_state_by_manifest(
    None,
    None,
    [edge],
  )
  let r_unavail = @agentic_knowledge.query_fail_open(
    "def:auth/fn/verify", sig, unavail_state,
  )
  assert_eq(r_unavail.knowledge_status, "degraded")
  assert_true(r_unavail.knowledge_reason.contains("unavailable:"))
}

///|
test "fail-open degradation when knowledge layer is unavailable, stale, or corrupt (Sec 22)" {
  let sig = "pub fn verify(Token, &Clock) -> Claims?"
  let defs : Array[@agentic_knowledge.CompilerDefRef] = [
    {
      logical_id: "def:auth/fn/verify",
      qualified_name: "auth.verify",
      signature: sig,
    },
  ]
  let edges = @agentic_knowledge.link_non_code_document(
    "docs/architecture.md",
    "arch_auth",
    "Auth",
    "auth.verify validates tokens",
    defs,
  )
  let r_ok = @agentic_knowledge.query_fail_open(
    "def:auth/fn/verify",
    sig,
    @agentic_knowledge.Available(edges),
  )
  assert_eq(r_ok.knowledge_status, "ok")
  assert_eq(r_ok.describes.length(), 1)
  assert_eq(r_ok.commit_path_affected, false)
  assert_eq(r_ok.source_wins, true)

  let r_unavail = @agentic_knowledge.query_fail_open(
    "def:auth/fn/verify",
    sig,
    @agentic_knowledge.Unavailable("graphify_offline"),
  )
  assert_eq(r_unavail.knowledge_status, "degraded")
  assert_eq(r_unavail.compiler_signature, sig)
  assert_eq(r_unavail.compiler_provenance, "compiler_resolved")
  assert_eq(r_unavail.describes.length(), 0)
  assert_eq(r_unavail.commit_path_affected, false)

  let r_stale = @agentic_knowledge.query_fail_open(
    "def:auth/fn/verify",
    sig,
    @agentic_knowledge.Stale("doc_hash_changed"),
  )
  assert_eq(r_stale.knowledge_status, "degraded")
  assert_eq(r_stale.compiler_signature, sig)
  assert_eq(r_stale.commit_path_affected, false)

  let r_corrupt = @agentic_knowledge.query_fail_open(
    "def:auth/fn/verify",
    sig,
    @agentic_knowledge.Corrupt("bad_json"),
  )
  assert_eq(r_corrupt.knowledge_status, "degraded")
  assert_eq(r_corrupt.compiler_signature, sig)
  assert_eq(r_corrupt.commit_path_affected, false)
}
