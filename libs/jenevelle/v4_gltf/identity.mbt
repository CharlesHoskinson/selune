///|
/// Asset identity admission (`SWB4-047`): verifies publication manifest integrity
/// and SHA-256 payload digest BEFORE invoking any GLB envelope or scene decoder.

///|
fn is_valid_sha256_hex(s : String) -> Bool {
  if s.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let ch = s[i]
    let is_digit = ch >= '0' && ch <= '9'
    let is_lower_hex = ch >= 'a' && ch <= 'f'
    if !is_digit && !is_lower_hex {
      return false
    }
  }
  true
}

///|
fn constant_scan_hex_equal(a : String, b : String) -> Bool {
  if a.length() != b.length() {
    return false
  }
  let mut diff = 0
  for i = 0; i < a.length(); i = i + 1 {
    if a[i] != b[i] {
      diff = diff | 1
    }
  }
  diff == 0
}

///|
/// Validates a `V4PublicationManifest` before checking payload bytes (`SWB4-047`).
pub fn validate_publication_manifest(
  manifest : V4PublicationManifest,
) -> Result[Unit, V4GlbError] {
  if manifest.scene_revision <= 0 {
    return Err(
      V4GlbError::InvalidManifest(
        "scene_revision \{manifest.scene_revision} must be positive",
      ),
    )
  }
  if manifest.asset_filename.is_empty() {
    return Err(
      V4GlbError::InvalidManifest("asset_filename must not be empty"),
    )
  }
  if !is_valid_sha256_hex(manifest.payload_sha256) {
    return Err(
      V4GlbError::InvalidManifest(
        "payload_sha256 must be 64 lowercase hex characters",
      ),
    )
  }
  if !is_valid_sha256_hex(manifest.validation_digest) {
    return Err(
      V4GlbError::InvalidManifest(
        "validation_digest must be 64 lowercase hex characters",
      ),
    )
  }
  if manifest.expected_byte_length < V4_GLB_MIN_BYTES {
    return Err(
      V4GlbError::InvalidManifest(
        "expected_byte_length \{manifest.expected_byte_length} below minimum GLB size",
      ),
    )
  }
  let seen_ids : Map[String, Bool] = Map([])
  let seen_indices : Map[Int, Bool] = Map([])
  for i = 0; i < manifest.clip_map.length(); i = i + 1 {
    let (cid, idx) = manifest.clip_map[i]
    if cid.is_empty() || idx < 0 {
      return Err(
        V4GlbError::InvalidManifest(
          "clip_map[\{i}] has invalid entry (\{cid}, \{idx})",
        ),
      )
    }
    if seen_ids.contains(cid) || seen_indices.contains(idx) {
      return Err(
        V4GlbError::InvalidManifest(
          "clip_map contains duplicate clip_id \{cid} or animation index \{idx}",
        ),
      )
    }
    seen_ids[cid] = true
    seen_indices[idx] = true
  }
  Ok(())
}

///|
/// Computes the canonical SHA-256 hex digest of a GLB payload using pure MoonBit `@idb.sha256_bytes`.
pub fn compute_glb_sha256(payload : Bytes) -> String {
  @idb.sha256_bytes(payload)
}

///|
/// Verifies publication manifest and SHA-256 payload digest BEFORE any GLB decoding (`SWB4-047`).
/// Returns the verified digest on match, or a typed `DigestMismatch` / `InvalidManifest` refusal.
pub fn verify_manifest_and_payload(
  manifest : V4PublicationManifest,
  payload : Bytes,
) -> Result[String, V4GlbError] {
  match validate_publication_manifest(manifest) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let actual_digest = @idb.sha256_bytes(payload)
  if !constant_scan_hex_equal(manifest.payload_sha256, actual_digest) {
    return Err(
      V4GlbError::DigestMismatch(
        expected=manifest.payload_sha256,
        actual=actual_digest,
      ),
    )
  }
  if payload.length() != manifest.expected_byte_length {
    return Err(
      V4GlbError::LengthMismatch(
        declared=manifest.expected_byte_length.reinterpret_as_uint(),
        actual=payload.length(),
      ),
    )
  }
  Ok(actual_digest)
}

///|
/// End-to-end verified admission: validates publication manifest + SHA-256 BEFORE decoding,
/// then decodes under `manifest.extension_profile` and binds `manifest.clip_map` (`SWB4-047`).
pub fn admit_published_glb(
  manifest : V4PublicationManifest,
  payload : Bytes,
) -> Result[V4NormalizedAsset, V4GlbError] {
  match verify_manifest_and_payload(manifest, payload) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  decode_glb_asset(
    payload,
    profile=manifest.extension_profile,
    scene_revision=manifest.scene_revision,
    clip_map=manifest.clip_map,
  )
}
