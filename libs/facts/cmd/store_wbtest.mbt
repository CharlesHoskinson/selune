///|
test "Audit P2 #2: SqliteFactStore::read_shard accepts pre-upgrade full-JSON SHA-256 shards and rejects tampered blobs" {
  let tmp = match host_mkdtemp("selune-facts-p2-2-") {
    Some(d) => d
    None => fail("host_mkdtemp failed")
  }
  defer host_rm_rf(tmp)

  let store = SqliteFactStore::open(tmp)
  defer store.close()

  let shard = make_test_pkg_shard(test_rev1, "clock", "a")
  let canon = @facts.canonicalize_shard_json(shard)
  let raw = @facts.canonical_json_string(canon)
  let legacy_dig = @facts.compute_legacy_shard_json_digest(canon)
  let new_dig = @facts.compute_shard_json_digest(canon)
  assert_true(legacy_dig != new_dig)

  // Write pre-upgrade shard blob under its legacy full-JSON SHA-256 digest
  let legacy_hex = legacy_dig[7:].to_owned()
  let blob_path = tmp + "/shards/" + legacy_hex + ".json"
  ignore(atomic_write_blob(blob_path, raw, skip_if_exists=false))
  let rc = sql_exec(
    store.db,
    "INSERT INTO shards(shard_digest, package, revision, toolchain_digest, fact_schema, shard_key_digest, blob_path, byte_size, entity_count, edge_count, created_at_unix_s) VALUES ('" +
    legacy_dig +
    "', 'clock', '" +
    test_rev1 +
    "', '" +
    test_tc1 +
    "', 'moonbit-source-facts/1', '" +
    legacy_dig +
    "', 'shards/" +
    legacy_hex +
    ".json', " +
    raw.length().to_string() +
    ", 2, 1, 1000);",
  )
  assert_eq(rc, 0)

  // read_shard MUST accept the valid pre-upgrade shard!
  let loaded = store.read_shard(legacy_dig)
  assert_eq(
    @facts.canonical_json_string(@facts.canonicalize_shard_json(loaded)),
    raw,
  )

  // Republishing a manifest referencing the pre-upgrade shard MUST succeed!
  let man = store.publish_manifest(
    test_rev1,
    test_tc1,
    [("clock", legacy_dig)],
    now_unix_s=1001L,
  )
  assert_eq(@facts.validate_graph_manifest_json(man).length(), 0)

  // Tampered shard matching neither digest MUST still fail!
  let bad_hex = repeat_char("7", 64)
  let bad_dig = "sha256:" + bad_hex
  ignore(
    atomic_write_blob(
      tmp + "/shards/" + bad_hex + ".json",
      raw,
      skip_if_exists=false,
    ),
  )
  let mut rejected = false
  try {
    ignore(store.read_shard(bad_dig))
  } catch {
    Fact(msg) if msg.contains("Corrupt shard blob") => rejected = true
    _ => ()
  }
  assert_true(rejected)
}
