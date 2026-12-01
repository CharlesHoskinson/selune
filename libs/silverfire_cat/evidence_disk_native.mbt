///|
/// Native on-disk artifact verification pass (`B6.5`):
/// Reads the REAL cited proof, model, oracle, and CT receipt files from disk,
/// computes their live SHA-256 digests, compares against the pinned manifest
/// digests, and fails closed if ANY cited artifact is missing or mismatched.

///|
fn read_repo_artifact_bytes_native(
  source_path : String,
  repo_root : String,
) -> Result[Bytes, String] {
  if repo_root != "" {
    let full = repo_root + "/" + source_path
    if !@fs.path_exists(full) {
      return Err("path does not exist: " + full)
    }
    return try {
      Ok(@fs.read_file_to_bytes(full))
    } catch {
      _ => Err("failed reading bytes from: " + full)
    }
  }
  let p_from_pkg = "../../" + source_path
  if @fs.path_exists(p_from_pkg) {
    return try {
      Ok(@fs.read_file_to_bytes(p_from_pkg))
    } catch {
      _ => Err("failed reading bytes from: " + p_from_pkg)
    }
  }
  if @fs.path_exists(source_path) {
    return try {
      Ok(@fs.read_file_to_bytes(source_path))
    } catch {
      _ => Err("failed reading bytes from: " + source_path)
    }
  }
  Err(
    "artifact not found at '" +
    p_from_pkg +
    "' or '" +
    source_path +
    "'",
  )
}

///|
/// Verify every entry in `registry` against actual files on disk under `repo_root`
/// (auto-resolving `../..` or `.` when `repo_root == ""`).
/// Fails closed with `Err(UnverifiedEvidence)` if ANY cited file is missing,
/// unreadable, empty, or its live SHA-256 disagrees with the pinned digest (`B6.5`).
pub fn verify_registry_on_disk_native(
  registry : TrustedArtifactRegistry,
  repo_root? : String = "",
) -> Result[TrustedArtifactRegistry, CatError] {
  registry.verify_with_reader(fn(path) {
    read_repo_artifact_bytes_native(path, repo_root)
  })
}

///|
/// Verify the repository's default evidence manifest against actual files on disk (`B6.5`).
/// Starts from `TrustedArtifactRegistry::repo_manifest_unverified()` (all `status_verified: false`),
/// computes live SHA-256 of every cited receipt/proof file on disk, and fails closed
/// if any cited file is missing or mismatched.
pub fn verify_evidence_registry_on_disk_native(
  repo_root? : String = "",
) -> Result[TrustedArtifactRegistry, CatError] {
  verify_registry_on_disk_native(
    TrustedArtifactRegistry::repo_manifest_unverified(),
    repo_root~,
  )
}

///|
/// Native platform builder for `TrustedArtifactRegistry::repo_default()`:
/// live re-hashes every cited file on disk so `status_verified` is NEVER set
/// unconditionally from comparing two compile-time constants (`B6.5`).
fn platform_build_repo_default_registry(
  manifest : TrustedArtifactRegistry,
) -> TrustedArtifactRegistry {
  let out : Array[PinnedArtifactEntry] = []
  let mut all_ok = !manifest.entries.is_empty()
  for e in manifest.entries {
    let matched = match read_repo_artifact_bytes_native(e.source_path, "") {
      Ok(bytes) =>
        bytes.length() > 0 &&
        ct_digests_equal(@pv.sha256_bytes(bytes), e.artifact_sha256)
      Err(_) => false
    }
    if !matched {
      all_ok = false
    }
    out.push({ ..e, status_verified: matched })
  }
  { entries: out, disk_verified: all_ok }
}
