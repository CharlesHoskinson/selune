///|
/// Native on-disk SHA-256 verification tests for `TrustedArtifactRegistry` (`B6.5`):
/// proves that `status_verified` is NEVER set unconditionally from compile-time
/// constants, that `verify_evidence_registry_on_disk_native` re-hashes every cited
/// repository file on disk, and that missing or 1-byte-mutated files FAIL CLOSED.

///|
fn b65_cleanup_dir(dir : String) -> Unit {
  if @fs.path_exists(dir) {
    let entries = try {
      @fs.read_dir(dir)
    } catch {
      _ => []
    }
    for name in entries {
      let full = dir + "/" + name
      let is_dir = try {
        @fs.is_dir(full)
      } catch {
        _ => false
      }
      if is_dir {
        b65_cleanup_dir(full)
      } else {
        try {
          @fs.remove_file(full)
        } catch {
          _ => ()
        }
      }
    }
    try {
      @fs.remove_dir(dir)
    } catch {
      _ => ()
    }
  }
}

///|
test "B6.5 native disk re-hash: repo_manifest_unverified starts false, verify_evidence_registry_on_disk_native verifies live files and fails closed on missing or tampered artifacts" {
  // 1. Unverified manifest MUST start with status_verified = false on EVERY entry
  let unverified = TrustedArtifactRegistry::repo_manifest_unverified()
  assert_true(!unverified.is_disk_verified())
  let unverified_entries = unverified.entries()
  assert_eq(unverified_entries.length(), 9)
  for e in unverified_entries {
    assert_true(!e.status_verified)
    let stmt = digest32_from_hex(e.statement_digest).unwrap()
    let rev = digest32_from_hex(e.trusted_revision_digest).unwrap()
    assert_true(
      !unverified.matches_verified_artifact(
        e.lane,
        e.claim_id,
        e.target_id,
        e.source_path,
        e.artifact_sha256,
        stmt,
        rev,
      ),
    )
  }

  // 2. Live native disk verification succeeds on the real repository files
  let verified_reg = match verify_evidence_registry_on_disk_native() {
    Ok(reg) => reg
    Err(e) =>
      fail(
        "B6.5 live disk verification failed on pristine repo: " +
        e.code() +
        ": " +
        e.message(),
      )
  }
  assert_true(verified_reg.is_disk_verified())
  assert_eq(verified_reg.entries().length(), 9)
  for e in verified_reg.entries() {
    assert_true(e.status_verified)
  }

  // 3. On native, TrustedArtifactRegistry::repo_default() is live disk-verified
  let default_reg = TrustedArtifactRegistry::repo_default()
  assert_true(default_reg.is_disk_verified())
  for e in default_reg.entries() {
    assert_true(e.status_verified)
  }

  // 4. Negative control: missing repo root MUST fail closed with UnverifiedEvidence
  match
    verify_evidence_registry_on_disk_native(
      repo_root="/tmp/nonexistent-selune-b65-repo-root",
    ) {
    Err(UnverifiedEvidence(_, msg)) => assert_true(msg.contains("missing"))
    Err(e) => fail("B6.5 expected UnverifiedEvidence on missing file, got " + e.code())
    Ok(_) => fail("B6.5 MUST fail closed when cited artifacts are missing on disk")
  }

  // 5. Negative control: tampered pinned digest against real disk files MUST fail closed
  let raw_entries = unverified.entries()
  let first = raw_entries[0]
  let bad_hex = if first.artifact_sha256.to_hex().has_prefix("0") {
    "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
  } else {
    "0000000000000000000000000000000000000000000000000000000000000001"
  }
  let tampered_entry : PinnedArtifactEntry = {
    ..first,
    artifact_sha256: digest32_from_hex(bad_hex).unwrap(),
  }
  let tampered_reg = TrustedArtifactRegistry::from_verified_entries([
    tampered_entry,
  ])
  match verify_registry_on_disk_native(tampered_reg) {
    Err(UnverifiedEvidence(cid, msg)) => {
      assert_eq(cid, first.claim_id)
      assert_true(msg.contains("SHA-256 mismatch"))
    }
    Err(e) => fail("B6.5 expected UnverifiedEvidence on digest mismatch, got " + e.code())
    Ok(_) => fail("B6.5 MUST fail closed on live SHA-256 mismatch")
  }

  // 6. Negative control: 1-byte modified artifact file on disk MUST fail closed
  let tmp_root = "/tmp/selune-b65-tamper-disk-test"
  b65_cleanup_dir(tmp_root)
  try! @fs.create_dir(tmp_root)
  try! @fs.create_dir(tmp_root + "/examples")
  try! @fs.create_dir(tmp_root + "/examples/oracles")
  try! @fs.create_dir(tmp_root + "/examples/oracles/ecdsa")
  try! @fs.write_string_to_file(
    tmp_root + "/examples/oracles/ecdsa/frozen-corpus.json",
    "{\"tampered\":true}\n",
  )
  let oracle_only : Array[PinnedArtifactEntry] = []
  for e in raw_entries {
    if e.claim_id == "ECDSA-024" {
      oracle_only.push(e)
    }
  }
  assert_eq(oracle_only.length(), 1)
  let single_reg = TrustedArtifactRegistry::from_verified_entries(oracle_only)
  let tamper_res = verify_registry_on_disk_native(
    single_reg,
    repo_root=tmp_root,
  )
  b65_cleanup_dir(tmp_root)
  match tamper_res {
    Err(UnverifiedEvidence("ECDSA-024", msg)) =>
      assert_true(msg.contains("SHA-256 mismatch"))
    Err(e) =>
      fail(
        "B6.5 expected UnverifiedEvidence(ECDSA-024) on tampered file, got " +
        e.code() +
        ": " +
        e.message(),
      )
    Ok(_) =>
      fail("B6.5 MUST fail closed when a real receipt file on disk is tampered")
  }
}
