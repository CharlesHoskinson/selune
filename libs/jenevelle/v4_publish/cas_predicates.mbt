///|
/// Pure, side-effect-free CAS, revision, validation, extension-profile, and
/// hot-reload predicates exported for formal verification (Worker N04) and used
/// directly by `AssetPublisher` and `HotReloadCoordinator`.

///|
/// Canonical SHA-256 hex digest over raw artifact bytes (backed by `@idb.sha256_bytes`).
pub fn v4_sha256_bytes(data : Bytes) -> String {
  @idb.sha256_bytes(data)
}

///|
/// Canonical content-addressed storage path inside the dedicated `v4_assets` namespace.
pub fn v4_asset_storage_key(digest : String) -> String {
  V4_ASSETS_NAMESPACE + "/" + digest + ".glb"
}

///|
/// Verifies a storage key lives strictly inside `v4_assets/` and never collides
/// with v3 chunk storage namespaces (`r.*.screg`, `jenevelle-opfs`, `world_chunks_v3`).
pub fn v4_is_isolated_asset_namespace(key : String) -> Bool {
  key.has_prefix(V4_ASSETS_NAMESPACE + "/") && key.has_suffix(".glb") &&
  !key.contains("..")
}

///|
/// Monotonic revision step backed directly by the proved v3 kernel
/// `@proofs.v3_next_revision`. Refuses negative revisions and ceiling overflow.
pub fn v4_next_asset_revision(
  durable : Int,
  ceiling? : Int = V4_DEFAULT_REVISION_CEILING,
) -> Result[Int, PublishError] {
  let max_ceil = if ceiling < 0 { 0 } else { ceiling }
  if durable < 0 || durable >= max_ceil {
    return Err(RevisionExhausted(durable))
  }
  let (admit, next_rev) = @proofs.v3_next_revision(durable, max_ceil)
  if !admit {
    return Err(RevisionExhausted(durable))
  }
  Ok(next_rev)
}

///|
/// Pure compare-and-swap transition predicate for atomic asset publication (`SWB4-242`).
/// Mirrors `AtomicPublicationModel` / `v4_publish_cas_valid`:
/// - Requires `evidence_valid && bytes_verified`
/// - Requires exact base-revision match `expected_base_rev == current_rev`
/// - Advances strictly by `+1` via `@proofs.v3_next_revision` when below `ceiling`
/// - Otherwise returns `(false, current_rev)` leaving state unchanged.
pub fn v4_publish_cas_step(
  current_rev : Int,
  expected_base_rev : Int,
  ceiling : Int,
  evidence_valid : Bool,
  bytes_verified : Bool,
) -> (Bool, Int) {
  if !evidence_valid || !bytes_verified {
    return (false, current_rev)
  }
  if current_rev < 0 || ceiling < 0 || current_rev > ceiling {
    return (false, current_rev)
  }
  if expected_base_rev != current_rev {
    return (false, current_rev)
  }
  @proofs.v3_next_revision(current_rev, ceiling)
}

///|
/// Pure compare-and-swap transition predicate for monotonic snapshot rollback (`SWB4-246`).
/// Restores a prior known-good payload ONLY by issuing a strictly newer monotonic
/// revision (`current_rev + 1`), NEVER decrementing the active revision counter.
pub fn v4_rollback_cas_step(
  current_rev : Int,
  expected_base_rev : Int,
  ceiling : Int,
  target_prior_rev : Int,
  authority_current : Bool,
  target_admitted : Bool,
  target_bytes_verified : Bool,
) -> (Bool, Int) {
  if !authority_current || !target_admitted || !target_bytes_verified {
    return (false, current_rev)
  }
  if current_rev <= 0 || target_prior_rev <= 0 || target_prior_rev > current_rev {
    return (false, current_rev)
  }
  if expected_base_rev != current_rev || ceiling < current_rev {
    return (false, current_rev)
  }
  @proofs.v3_next_revision(current_rev, ceiling)
}

///|
/// Checks whether a browser storage authority permits durable asset publication.
/// `OpfsAuthority` and `IndexedDbAuthority` permit durable commits; `UnsavedAuthority`
/// refuses publication rather than claiming durability.
pub fn v4_storage_authority_allows_publish(
  authority : @opfs.StorageAuthority,
) -> Bool {
  match authority {
    @opfs.OpfsAuthority | @opfs.IndexedDbAuthority => true
    @opfs.UnsavedAuthority => false
  }
}

///|
fn array_contains_string(arr : Array[String], needle : String) -> Bool {
  for item in arr {
    if item == needle {
      return true
    }
  }
  false
}

///|
/// Verifies exporter/loader extension profile negotiation (`SWB4-225`).
/// Both exporter profile and loader must explicitly declare every used/required extension.
pub fn v4_extension_profile_negotiated(
  profile : ExtensionProfileContract,
  loader_declared : Array[String],
) -> Result[Unit, PublishError] {
  if profile.profile_id == "" {
    return Err(ExtensionProfileRejected("empty extension profile_id"))
  }
  for ext in profile.extensions_required {
    if !array_contains_string(profile.extensions_used, ext) {
      return Err(
        ExtensionProfileRejected(
          "required extension missing from extensions_used: " + ext,
        ),
      )
    }
    if !array_contains_string(loader_declared, ext) {
      return Err(
        ExtensionProfileRejected("loader does not declare required extension: " + ext),
      )
    }
  }
  for ext in profile.extensions_used {
    if !array_contains_string(loader_declared, ext) {
      return Err(
        ExtensionProfileRejected("loader does not declare used extension: " + ext),
      )
    }
  }
  Ok(())
}

///|
/// Verifies validation evidence binds the exact payload SHA-256, validation report
/// SHA-256, scene revision, zero validator errors, and admissible verdict (`SWB4-241`).
pub fn v4_validation_evidence_matches(
  manifest : ArtifactManifest,
  actual_payload_sha256 : String,
  validation : ValidationEvidence,
) -> Result[Unit, PublishError] {
  if manifest.scene_revision <= 0 {
    return Err(UnvalidatedArtifact("scene_revision must be positive"))
  }
  if manifest.glb_sha256 == "" || manifest.validation_sha256 == "" ||
    manifest.source_scene_digest == "" {
    return Err(UnvalidatedArtifact("manifest missing required digests"))
  }
  if manifest.clip_map.length() == 0 {
    return Err(UnvalidatedArtifact("manifest clip_map is empty"))
  }
  if !manifest.sample_rate.is_valid() {
    return Err(UnvalidatedArtifact("manifest sample_rate is invalid"))
  }
  if manifest.tool_digests.blender_sha256 == "" ||
    manifest.tool_digests.gltf_validator_sha256 == "" ||
    manifest.tool_digests.exporter_script_sha256 == "" {
    return Err(UnvalidatedArtifact("manifest missing required tool_digests"))
  }
  if !validation.verdict.is_admissible_pass() {
    return Err(
      UnvalidatedArtifact(
        "validation verdict is not admissible pass: " +
        validation.verdict.to_wire_string(),
      ),
    )
  }
  if validation.error_count != 0 {
    return Err(
      UnvalidatedArtifact(
        "validation reported non-zero errors: " +
        validation.error_count.to_string(),
      ),
    )
  }
  if validation.scene_revision != manifest.scene_revision {
    return Err(
      SceneRevisionMismatch(
        manifest_rev=manifest.scene_revision,
        evidence_rev=validation.scene_revision,
      ),
    )
  }
  if manifest.glb_sha256 != actual_payload_sha256 {
    return Err(
      DigestMismatch(expected=manifest.glb_sha256, actual=actual_payload_sha256),
    )
  }
  if validation.payload_sha256 != actual_payload_sha256 {
    return Err(
      DigestMismatch(
        expected=validation.payload_sha256,
        actual=actual_payload_sha256,
      ),
    )
  }
  if validation.report_sha256 != manifest.validation_sha256 {
    return Err(
      ValidationDigestMismatch(
        expected=manifest.validation_sha256,
        actual=validation.report_sha256,
      ),
    )
  }
  Ok(())
}

///|
/// Pure publish-time hot-reload offer admissibility predicate (`SWB4-243`).
/// Rejects stale epochs, revisions older than the active scene, or unvalidated digests.
pub fn v4_hot_reload_offer_admissible(
  active_rev : Int,
  active_epoch : Int,
  offer_rev : Int,
  offer_epoch : Int,
  offer_digest_validated : Bool,
) -> Bool {
  if !offer_digest_validated {
    return false
  }
  if offer_epoch != active_epoch {
    return false
  }
  if offer_rev <= 0 || offer_rev < active_rev {
    return false
  }
  true
}

///|
/// Pure activation-time decode ticket verification predicate (`SWB4-243`).
/// Mirrors `HotReloadModel`: a completion from an earlier revision/epoch/ticket
/// or mismatched digest/clip cannot replace the active scene.
pub fn v4_decode_ticket_matches(
  ticket : DecodeTicket,
  completion : DecodeCompletion,
  current_epoch : Int,
  current_active_rev : Int,
) -> Bool {
  completion.decoded_ok &&
  completion.ticket_id == ticket.ticket_id &&
  completion.revision == ticket.revision &&
  completion.epoch == ticket.epoch &&
  completion.scene_revision == ticket.scene_revision &&
  completion.artifact_digest == ticket.artifact_digest &&
  completion.clip_id == ticket.clip_id &&
  completion.epoch == current_epoch &&
  completion.revision >= current_active_rev
}
