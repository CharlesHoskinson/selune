///|
/// Generated ABI manifest admission gate (`SWB4-021`) and Phase 0 transport
/// isolation selection (`transfer-backed` default; `shared` gated on COOP+COEP).

///|
#derive(Eq, Debug)
pub(all) struct AbiManifest {
  flavor : WasmFlavor
  abi_version : Int
  abi_version_string : String
  manifest_payload : String
  digest_sha256 : String
  requested_transport : TransportMode
  release_loader_brotli_bytes : Int
}

///|
#derive(Eq, Debug)
pub(all) struct PinnedAbiExpectation {
  flavor : WasmFlavor
  expected_abi_version : Int
  expected_abi_version_string : String
  expected_digest_sha256 : String
  max_loader_brotli_bytes : Int
}

///|
#derive(Eq, Debug)
pub(all) struct AdmittedBootstrap {
  flavor : WasmFlavor
  abi_version : Int
  abi_version_string : String
  digest_sha256 : String
  transport_mode : TransportMode
  phase0_decision_sha256 : String
}

///|
#derive(Eq, Debug)
pub(all) enum BootstrapStatus {
  Pending
  Admitted(AdmittedBootstrap)
  Refused(code~ : String, reason~ : String)
}

///|
/// Computes the canonical 64-lowercase-hex SHA-256 digest of a manifest payload
/// reusing v3 `@idb.sha256_string`.
pub fn compute_manifest_digest(payload : String) -> String {
  @idb.sha256_string(payload)
}

///|
/// Returns true iff `s` is an exact 64-character lowercase hexadecimal SHA-256 string.
pub fn is_valid_sha256_hex(s : String) -> Bool {
  let bytes = @idb.string_to_utf8_bytes(s)
  if bytes.length() != 64 {
    return false
  }
  for i = 0; i < 64; i = i + 1 {
    let b = bytes[i].to_int()
    let is_digit = b >= 48 && b <= 57
    let is_lower_hex = b >= 97 && b <= 102
    if !(is_digit || is_lower_hex) {
      return false
    }
  }
  true
}

///|
/// Full-width 64-byte comparison of two SHA-256 hex strings so a difference in
/// the final digest word (or any byte) is never truncated or ignored.
pub fn sha256_full_digest_equal(a : String, b : String) -> Bool {
  let ba = @idb.string_to_utf8_bytes(a)
  let bb = @idb.string_to_utf8_bytes(b)
  if ba.length() != 64 || bb.length() != 64 {
    return false
  }
  let mut diff = 0
  for i = 0; i < 64; i = i + 1 {
    diff = diff | (ba[i].to_int() ^ bb[i].to_int())
  }
  diff == 0
}

///|
/// Selects transport mode honoring Phase 0 decision (`transfer-backed` default;
/// `shared` admitted only under `crossOriginIsolated && COOP && COEP`) via the
/// dual-prelude proved kernel `@v4_proofs.v4_shared_transport_admit`.
pub fn select_transport_mode(
  requested : TransportMode,
  isolation : IsolationProfile,
) -> Result[TransportMode, RenderError] {
  let want = match requested {
    TransferBacked => 0
    SharedMemory => 1
  }
  let coi = if isolation.cross_origin_isolated { 1 } else { 0 }
  let coop = if isolation.coop_same_origin { 1 } else { 0 }
  let coep = if isolation.coep_require_corp { 1 } else { 0 }
  let admitted = @v4_proofs.v4_shared_transport_admit(want, coi, coop, coep)
  match requested {
    TransferBacked => Ok(TransferBacked)
    SharedMemory =>
      if admitted == 1 {
        Ok(SharedMemory)
      } else {
        Err(SharedTransportRequiresIsolation)
      }
  }
}

///|
/// Pure ABI manifest admission check (`SWB4-021`).
/// Verifies flavor, integer ABI version, ABI version string, full 64-hex SHA-256
/// digest against both the pinned expectation AND the recomputed payload digest,
/// release loader Brotli budget, and Phase 0 transport isolation precondition.
pub fn admit_abi_manifest(
  manifest : AbiManifest,
  expected : PinnedAbiExpectation,
  isolation : IsolationProfile,
) -> Result[AdmittedBootstrap, RenderError] {
  if manifest.flavor != expected.flavor {
    return Err(
      AbiFlavorMismatch(
        expected=expected.flavor.label(),
        actual=manifest.flavor.label(),
      ),
    )
  }
  if manifest.abi_version != expected.expected_abi_version {
    return Err(
      AbiVersionMismatch(
        expected=expected.expected_abi_version,
        actual=manifest.abi_version,
      ),
    )
  }
  if manifest.abi_version_string != expected.expected_abi_version_string {
    return Err(
      AbiVersionStringMismatch(
        expected=expected.expected_abi_version_string,
        actual=manifest.abi_version_string,
      ),
    )
  }
  if !is_valid_sha256_hex(expected.expected_digest_sha256) {
    return Err(AbiDigestInvalidFormat(expected.expected_digest_sha256))
  }
  if !is_valid_sha256_hex(manifest.digest_sha256) {
    return Err(AbiDigestInvalidFormat(manifest.digest_sha256))
  }
  if !sha256_full_digest_equal(
      manifest.digest_sha256,
      expected.expected_digest_sha256,
    ) {
    return Err(
      AbiDigestMismatch(
        expected=expected.expected_digest_sha256,
        actual=manifest.digest_sha256,
      ),
    )
  }
  let computed = compute_manifest_digest(manifest.manifest_payload)
  if !sha256_full_digest_equal(manifest.digest_sha256, computed) {
    return Err(
      AbiPayloadTampered(declared=manifest.digest_sha256, computed=computed),
    )
  }
  if manifest.release_loader_brotli_bytes < 0 ||
    manifest.release_loader_brotli_bytes > expected.max_loader_brotli_bytes {
    return Err(
      LoaderBudgetExceeded(
        actual=manifest.release_loader_brotli_bytes,
        limit=expected.max_loader_brotli_bytes,
      ),
    )
  }
  match select_transport_mode(manifest.requested_transport, isolation) {
    Err(e) => Err(e)
    Ok(transport_mode) =>
      Ok({
        flavor: manifest.flavor,
        abi_version: manifest.abi_version,
        abi_version_string: manifest.abi_version_string,
        digest_sha256: manifest.digest_sha256,
        transport_mode,
        phase0_decision_sha256: PHASE0_DECISION_SHA256,
      })
  }
}

///|
/// Stateful startup gate enforcing `SWB4-021`: zero imports activate when
/// admission fails, and the refusal is emitted as a typed `V4RuntimeEvent`.
pub struct BootstrapGate {
  mut status : BootstrapStatus
  mut imports_activated : Bool
  events : Array[V4RuntimeEvent]
}

///|
pub fn BootstrapGate::new() -> BootstrapGate {
  { status: Pending, imports_activated: false, events: [] }
}

///|
pub fn BootstrapGate::status(self : BootstrapGate) -> BootstrapStatus {
  self.status
}

///|
pub fn BootstrapGate::imports_activated(self : BootstrapGate) -> Bool {
  self.imports_activated
}

///|
pub fn BootstrapGate::events(self : BootstrapGate) -> Array[V4RuntimeEvent] {
  self.events
}

///|
pub fn BootstrapGate::attempt_startup(
  self : BootstrapGate,
  manifest : AbiManifest,
  expected : PinnedAbiExpectation,
  isolation : IsolationProfile,
) -> Result[AdmittedBootstrap, RenderError] {
  match admit_abi_manifest(manifest, expected, isolation) {
    Ok(admitted) => {
      self.status = Admitted(admitted)
      self.imports_activated = true
      Ok(admitted)
    }
    Err(err) => {
      let (code, reason) = match err {
        AbiVersionMismatch(expected~, actual~) =>
          (
            "ABI_VERSION_MISMATCH",
            "expected ABI " + expected.to_string() + ", got " + actual.to_string(),
          )
        AbiVersionStringMismatch(expected~, actual~) =>
          (
            "ABI_VERSION_STRING_MISMATCH",
            "expected " + expected + ", got " + actual,
          )
        AbiFlavorMismatch(expected~, actual~) =>
          ("ABI_FLAVOR_MISMATCH", "expected " + expected + ", got " + actual)
        AbiDigestInvalidFormat(bad) =>
          ("ABI_DIGEST_INVALID", "invalid sha256 hex: " + bad)
        AbiDigestMismatch(expected~, actual~) =>
          (
            "ABI_DIGEST_MISMATCH",
            "manifest digest mismatch: expected " + expected + ", got " + actual,
          )
        AbiPayloadTampered(declared~, computed~) =>
          (
            "ABI_PAYLOAD_TAMPERED",
            "manifest payload tampered: declared " + declared + ", computed " + computed,
          )
        LoaderBudgetExceeded(actual~, limit~) =>
          (
            "LOADER_BUDGET_EXCEEDED",
            "loader brotli bytes " +
            actual.to_string() +
            " exceeds limit " +
            limit.to_string(),
          )
        SharedTransportRequiresIsolation =>
          (
            "SHARED_TRANSPORT_UNISOLATED",
            "shared transport requires crossOriginIsolated + COOP + COEP",
          )
        _ => ("ABI_REFUSED", "manifest admission failed")
      }
      self.status = Refused(code~, reason~)
      self.imports_activated = false
      self.events.push(
        RefusalRecorded(
          code~,
          reason~,
          verdict=Failed,
          revision_sha256=manifest.digest_sha256,
        ),
      )
      Err(err)
    }
  }
}
