///|
/// Non-native (`js`, `wasm`, `wasm-gc`) manifest fallback for
/// `TrustedArtifactRegistry::repo_default()`: browser/WASM targets lack direct
/// POSIX repository disk access, so entries are promoted strictly from valid
/// manifest digests while `disk_verified` remains honestly `false` (`B6.5`).

///|
fn platform_build_repo_default_registry(
  manifest : TrustedArtifactRegistry,
) -> TrustedArtifactRegistry {
  let out : Array[PinnedArtifactEntry] = []
  for e in manifest.entries {
    let valid_pin = !ct_digests_equal(e.artifact_sha256, @ct.Digest32::zero()) &&
      digest32_from_hex(e.statement_digest) is Some(_) &&
      digest32_from_hex(e.trusted_revision_digest) is Some(_) &&
      e.claim_id != "" &&
      e.target_id != "" &&
      e.source_path != ""
    out.push({ ..e, status_verified: valid_pin })
  }
  { entries: out, disk_verified: false }
}
