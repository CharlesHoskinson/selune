///|
fn sample_tc() -> String {
  "tc:sha256:4c7b95c28c3b9dfe5e652470d93a2200485d2b70b56f278c61e6af34ea66fdeb"
}

///|
fn hex64(ch : String) -> String {
  let sb = StringBuilder()
  for i = 0; i < 64; i = i + 1 {
    sb.write_string(ch)
  }
  sb.to_string()
}

///|
fn make_test_shard(
  rev : String,
  pkg : String,
  tag : String,
  calls_target? : String,
) -> @agentic_facts.FactShard {
  let lid = "def:\{pkg}/fn/run"
  let vid = "ver:\{pkg}:run:\{tag}"
  let ents : Array[@agentic_facts.EntityRecord] = [
    {
      entity_id: lid,
      entity_type: @agentic_facts.EntityType::LogicalDefinition,
      revision: rev,
      package_name: pkg,
      provenance: @agentic_facts.ProvenanceClass::CompilerResolved,
      logical_id: Some(lid),
      interface_digest: None,
      body_digest: None,
      closure_digest: None,
      name: Some("run"),
      kind: Some("fn"),
      visibility: Some("pub"),
      signature: None,
      doc_comment: None,
      span: Some({
        file_path: "packages/\{pkg}/lib.mbt",
        start_line: 1,
        start_col: 0,
        end_line: 1,
        end_col: 3,
      }),
      extra_props: [],
      provenance_meta: None,
    },
    {
      entity_id: vid,
      entity_type: @agentic_facts.EntityType::DefinitionVersion,
      revision: rev,
      package_name: pkg,
      provenance: @agentic_facts.ProvenanceClass::CompilerResolved,
      logical_id: Some(lid),
      interface_digest: Some("if:sha256:" + hex64(tag)),
      body_digest: Some("body:sha256:" + hex64(tag)),
      closure_digest: Some("cl:sha256:" + hex64(tag)),
      name: Some("run"),
      kind: Some("fn"),
      visibility: Some("pub"),
      signature: Some("pub fn \{pkg}_run() -> Unit"),
      doc_comment: Some("Entrypoint for \{pkg}."),
      span: Some({
        file_path: "packages/\{pkg}/lib.mbt",
        start_line: 1,
        start_col: 0,
        end_line: 5,
        end_col: 1,
      }),
      extra_props: [],
      provenance_meta: None,
    },
  ]
  let edges : Array[@agentic_facts.EdgeRecord] = [
    {
      edge_id: "edge:\{pkg}:ver",
      rel_type: @agentic_facts.RelationshipType::VERSION_OF,
      revision: rev,
      from_revision: rev,
      from_id: vid,
      to_revision: rev,
      to_id: lid,
      provenance: @agentic_facts.ProvenanceClass::CompilerResolved,
      call_site_file: None,
      call_site_line: None,
      call_site_col: None,
      extra_props: [],
      provenance_meta: None,
    },
  ]
  match calls_target {
    Some(target) => {
      edges.push({
        edge_id: "edge:\{pkg}:calls:compiler",
        rel_type: @agentic_facts.RelationshipType::CALLS,
        revision: rev,
        from_revision: rev,
        from_id: vid,
        to_revision: rev,
        to_id: target,
        provenance: @agentic_facts.ProvenanceClass::CompilerResolved,
        call_site_file: Some("packages/\{pkg}/lib.mbt"),
        call_site_line: Some(3),
        call_site_col: Some(4),
        extra_props: [],
        provenance_meta: None,
      })
      edges.push({
        edge_id: "edge:\{pkg}:calls:llm",
        rel_type: @agentic_facts.RelationshipType::CALLS,
        revision: rev,
        from_revision: rev,
        from_id: vid,
        to_revision: rev,
        to_id: target,
        provenance: @agentic_facts.ProvenanceClass::LlmInferred,
        call_site_file: None,
        call_site_line: None,
        call_site_col: None,
        extra_props: [],
        provenance_meta: Some({
          extractor: Some("graphify"),
          source_document_hash: None,
          model_id: Some("graphify-v1"),
          prompt_version: Some("p1"),
        }),
      })
    }
    None => ()
  }
  {
    schema: @agentic_facts.fact_schema_v1,
    revision: rev,
    toolchain_digest: sample_tc(),
    package_name: pkg,
    shard_key: Some({
      package_source_digest: "sha256:" + hex64(tag),
      dependency_interface_digests: [],
      toolchain_digest: sample_tc(),
      schema_version: @agentic_facts.fact_schema_v1,
    }),
    entities: ents,
    edges,
  }
}

///|
test "ontology cardinalities: 13 entities, 12 relationships, 8 provenance classes, 10 evidence statuses" {
  assert_eq(@agentic_facts.all_entity_types().length(), 13)
  assert_eq(@agentic_facts.all_relationship_types().length(), 12)
  assert_eq(@agentic_facts.all_provenance_classes().length(), 8)
  assert_eq(@agentic_facts.all_evidence_statuses().length(), 10)
  assert_false(
    @agentic_facts.EvidenceStatus::Timeout.can_upgrade_to(
      @agentic_facts.EvidenceStatus::Passed,
    ),
  )
  assert_false(
    @agentic_facts.EvidenceStatus::Failed.can_upgrade_to(
      @agentic_facts.EvidenceStatus::Proved,
    ),
  )
  assert_false(@agentic_facts.EvidenceStatus::Timeout.is_cacheable())
  assert_false(@agentic_facts.EvidenceStatus::ToolError.is_cacheable())
  assert_true(@agentic_facts.EvidenceStatus::Passed.is_cacheable())
  // Verify UTF-8 SHA-256 matches standard test vector
  assert_eq(
    @agentic_facts.sha256_utf8_hex("abc"),
    "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
  )
}

///|
test "reject unqualified proves edge and merged provenance" {
  let mut rejected_proves = false
  try {
    let _ = @agentic_facts.parse_relationship_type("proves")
  } catch {
    @agentic_facts.FactError::UnqualifiedProvesForbidden(_) =>
      rejected_proves = true
    _ => ()
  }
  assert_true(rejected_proves)

  let mut rejected_upper = false
  try {
    let _ = @agentic_facts.parse_relationship_type("PROVES")
  } catch {
    @agentic_facts.FactError::UnqualifiedProvesForbidden(_) =>
      rejected_upper = true
    _ => ()
  }
  assert_true(rejected_upper)

  let mut rejected_merged = false
  try {
    let _ = @agentic_facts.parse_provenance_class(
      "compiler_resolved+llm_inferred",
    )
  } catch {
    @agentic_facts.FactError::MergedProvenanceForbidden(_) =>
      rejected_merged = true
    _ => ()
  }
  assert_true(rejected_merged)
}

///|
test "reject cross-revision edge and forbidden confidence score on ingestion" {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let rev2 = "rev:2222222222222222222222222222222222222222"
  let store = @agentic_facts.ShardedObjectStore::new()
  let bad_shard = make_test_shard(rev1, "auth", "a")
  bad_shard.edges[0] = { ..bad_shard.edges[0], to_revision: rev2, }

  let mut xrev_rejected = false
  try {
    let _ = store.write_shard(bad_shard)
  } catch {
    @agentic_facts.FactError::CrossRevisionEdge(_) => xrev_rejected = true
    _ => ()
  }
  assert_true(xrev_rejected)

  let bad_conf = make_test_shard(rev1, "auth", "a")
  bad_conf.edges[0] = {
    ..bad_conf.edges[0],
    extra_props: [("confidence", "0.9")],
  }
  let mut conf_rejected = false
  try {
    let _ = store.write_shard(bad_conf)
  } catch {
    @agentic_facts.FactError::MergedProvenanceForbidden(_) =>
      conf_rejected = true
    _ => ()
  }
  assert_true(conf_rejected)
}

///|
test "structural sharing: editing 1 of 3 packages writes 1 new shard + 1 new manifest" {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let rev2 = "rev:2222222222222222222222222222222222222222"
  let tc = sample_tc()
  let secret = "publish-pipeline-hmac-secret-key"
  let store = @agentic_facts.ShardedObjectStore::new()

  let s_clock = make_test_shard(rev1, "clock", "a")
  let s_auth = make_test_shard(
    rev1,
    "auth",
    "b",
    calls_target="ver:clock:run:a",
  )
  let s_api = make_test_shard(rev1, "api", "c", calls_target="ver:auth:run:b")

  let (d_clock, w1) = store.write_shard(s_clock)
  let (d_auth, w2) = store.write_shard(s_auth)
  let (d_api, w3) = store.write_shard(s_api)
  assert_true(w1 && w2 && w3)
  assert_eq(store.total_shard_writes(), 3)

  let man1 = store.publish_manifest(
    rev1,
    tc,
    [("clock", d_clock), ("auth", d_auth), ("api", d_api)],
    hmac_key=secret,
  )
  assert_eq(store.manifest_count(), 1)

  let looked = store.lookup_manifest(rev1, tc, hmac_key=secret)
  assert_eq(looked, Some(man1))
  let mut bad_sig_rejected = false
  try {
    let _ = @agentic_facts.verify_manifest(man1, secret_key="wrong-secret")
  } catch {
    @agentic_facts.FactError::ManifestSignatureInvalid(_) =>
      bad_sig_rejected = true
    _ => ()
  }
  assert_true(bad_sig_rejected)

  // Edit ONLY 'api' in rev2: freshly indexed rev2 shards for untouched 'clock'
  // and 'auth' share the EXACT SAME revision-agnostic shard digests with zero new writes!
  let s_clock_v2 = make_test_shard(rev2, "clock", "a")
  let s_auth_v2 = make_test_shard(
    rev2,
    "auth",
    "b",
    calls_target="ver:clock:run:a",
  )
  let (d_clock_reuse, w_clock_reuse) = store.write_shard(s_clock_v2)
  assert_eq(d_clock_reuse, d_clock)
  assert_false(w_clock_reuse)
  let (d_auth_reuse, w_auth_reuse) = store.write_shard(s_auth_v2)
  assert_eq(d_auth_reuse, d_auth)
  assert_false(w_auth_reuse)

  let s_api_v2 = make_test_shard(
    rev2,
    "api",
    "d",
    calls_target="ver:auth:run:b",
  )
  let (d_api_v2, w_new) = store.write_shard(s_api_v2)
  assert_true(w_new)
  assert_true(d_api_v2 != d_api)
  assert_eq(store.total_shard_writes(), 4)

  // publish_manifest enforces shard package and toolchain integrity without clobbering stored shards
  let mut bad_pkg_rejected = false
  try {
    let _ = store.publish_manifest(
      rev2,
      tc,
      [("auth", d_clock), ("clock", d_auth), ("api", d_api_v2)],
      hmac_key=secret,
    )
  } catch {
    @agentic_facts.FactError::SchemaValidationFailed(_) =>
      bad_pkg_rejected = true
    _ => ()
  }
  assert_true(bad_pkg_rejected)

  let tc_other = "tc:sha256:" + hex64("9")
  let mut bad_tc_rejected = false
  try {
    let _ = store.publish_manifest(
      rev2,
      tc_other,
      [("clock", d_clock), ("auth", d_auth), ("api", d_api_v2)],
      hmac_key=secret,
    )
  } catch {
    @agentic_facts.FactError::SchemaValidationFailed(_) =>
      bad_tc_rejected = true
    _ => ()
  }
  assert_true(bad_tc_rejected)

  let man2 = store.publish_manifest(
    rev2,
    tc,
    [("clock", d_clock_reuse), ("auth", d_auth_reuse), ("api", d_api_v2)],
    parent_revision=rev1,
    hmac_key=secret,
  )
  assert_eq(store.manifest_count(), 2)
  assert_eq(man2.shards[1], ("auth", d_auth))
  assert_eq(man2.shards[2], ("clock", d_clock))

  // Stored shard was NOT clobbered; rev1 and rev2 each project their own revision view
  assert_eq(store.get_shard(d_clock).unwrap().revision, rev1)
  let (rev1_ents, _) = store.export_revision_facts(rev1)
  let (rev2_ents, _) = store.export_revision_facts(rev2)
  assert_eq(rev1_ents.length(), 6)
  assert_eq(rev2_ents.length(), 6)
  for e in rev1_ents {
    assert_eq(e.revision, rev1)
  }
  for e in rev2_ents {
    assert_eq(e.revision, rev2)
  }

  // Distinct provenance classes preserved between auth -> clock (NEVER merged)
  let between = store.edges_between(rev1, "ver:auth:run:b", "ver:clock:run:a")
  assert_eq(between.length(), 2)
  let auth_only = store.traverse_dependencies(
    rev1,
    "ver:auth:run:b",
    true,
    2,
    authoritative_only=true,
  )
  assert_eq(auth_only.length(), 1)
  assert_eq(
    auth_only[0].1.provenance,
    @agentic_facts.ProvenanceClass::CompilerResolved,
  )
}

///|
test "candidate overlays resolve locally and expire cleanly with orphan shard GC" {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let tc = sample_tc()
  let store = @agentic_facts.ShardedObjectStore::new()

  let (d_clock, _) = store.write_shard(make_test_shard(rev1, "clock", "a"))
  let (d_auth, _) = store.write_shard(make_test_shard(rev1, "auth", "b"))
  let man1 = store.publish_manifest(rev1, tc, [
    ("clock", d_clock),
    ("auth", d_auth),
  ])
  let base_digest = man1.manifest_digest.unwrap()

  let cand_auth = make_test_shard(rev1, "auth", "e")
  let _ = store.create_overlay(
    "cand:ephemeral-1",
    base_digest,
    [("auth", cand_auth)],
    60L,
    1000L,
  )
  assert_eq(store.shard_count(), 3)

  let eff = store.resolve_overlay_shards("cand:ephemeral-1", 1030L)
  assert_eq(eff.get("clock"), Some(d_clock))
  assert_true(eff.get("auth") != Some(d_auth))

  let mut expired_err = false
  try {
    let _ = store.resolve_overlay_shards("cand:ephemeral-1", 1061L)
  } catch {
    @agentic_facts.FactError::OverlayExpired(_) => expired_err = true
    _ => ()
  }
  assert_true(expired_err)

  let (exp_cnt, gc_cnt) = store.expire_and_gc_overlays(1061L)
  assert_eq(exp_cnt, 1)
  assert_eq(gc_cnt, 1)
  assert_eq(store.shard_count(), 2)
}

///|
test "schema versioning: v1 accepted and forward-incompatible v2 rejected" {
  assert_eq(
    @agentic_facts.check_json_schema_version(
      "{\"schema\":\"moonbit-source-facts/1\"}", @agentic_facts.fact_schema_v1,
    ),
    "moonbit-source-facts/1",
  )
  let mut v2_rejected = false
  try {
    let _ = @agentic_facts.check_json_schema_version(
      "{\"schema\":\"moonbit-source-facts/2\"}", @agentic_facts.fact_schema_v1,
    )
  } catch {
    @agentic_facts.FactError::UnsupportedSchemaVersion(_) => v2_rejected = true
    _ => ()
  }
  assert_true(v2_rejected)

  let mut man_v2_rejected = false
  try {
    let _ = @agentic_facts.check_json_schema_version(
      "{\"schema\":\"moonbit-graph-manifest/2\"}", @agentic_facts.manifest_schema_v1,
    )
  } catch {
    @agentic_facts.FactError::UnsupportedSchemaVersion(_) =>
      man_v2_rejected = true
    _ => ()
  }
  assert_true(man_v2_rejected)
}

///|
test "distinct provenance classes for the same entity_id are preserved" {
  let rev1 = "rev:1111111111111111111111111111111111111111"
  let tc = sample_tc()
  let store = @agentic_facts.ShardedObjectStore::new()
  let base = make_test_shard(rev1, "clock", "a")
  let parser_copy : @agentic_facts.EntityRecord = {
    ..base.entities[0],
    provenance: @agentic_facts.ProvenanceClass::ParserExtracted,
  }
  let ents = base.entities.copy()
  ents.push(parser_copy)
  let shard : @agentic_facts.FactShard = { ..base, entities: ents }
  let (dig, _) = store.write_shard(shard)
  let _ = store.publish_manifest(rev1, tc, [("clock", dig)])
  let (exported, _) = store.export_revision_facts(rev1)
  let mut matches = 0
  for e in exported {
    if e.entity_id == "def:clock/fn/run" {
      matches = matches + 1
    }
  }
  assert_eq(matches, 2)
}
