///|
/// Pure-MoonBit atomic revision publisher (`R1-H02`, `SWB4-241`, `SWB4-242`,
/// `SWB4-245`, `SWB4-246`).
///
/// Storage protocol:
/// 1. Delegates ALL durable state (blobs, active pointer, admitted history) to an
///    injected `&DurableAssetStore` — ZERO process-local `Map` source of truth!
/// 2. Writes immutable content-addressed GLB bytes into isolated `v4_assets/` namespace.
/// 3. Reads back staged bytes and verifies exact byte equality (`@opfs.bytes_equal`)
///    and SHA-256 digest (`@idb.sha256_bytes`) BEFORE touching metadata.
/// 4. Executes a SINGLE atomic metadata compare-and-swap (`cas_commit_metadata`) that
///    reads the durable active revision AND compares `expected_base_revision` INSIDE
///    the same IndexedDB `ReadWrite` transaction, advancing strictly through
///    `@proofs.v3_next_revision`.
/// 5. On any fault or refusal, leaves the durable active pointer unchanged and exposes
///    the exact retained durable revision + typed error + recovery action in `WorkbenchStatus`.

///|
pub struct AssetPublisher {
  priv store : &DurableAssetStore
  priv mut current_epoch : Int
  priv mut last_status : WorkbenchStatus
}

///|
/// Opens an `AssetPublisher` backed by any shared or browser `&DurableAssetStore`.
/// Hydrates initial `WorkbenchStatus` strictly from persisted durable metadata.
pub fn AssetPublisher::open(
  store : &DurableAssetStore,
  epoch? : Int = 1,
) -> AssetPublisher {
  let durable_active = match store.read_active_metadata() {
    Ok(v) => v
    Err(_) => None
  }
  let init_status : WorkbenchStatus = {
    retained_revision: match durable_active {
      Some(r) => Some(r.revision)
      None => None
    },
    retained_digest: match durable_active {
      Some(r) => Some(r.artifact_digest)
      None => None
    },
    authority: store.authority(),
    last_verdict: match durable_active {
      Some(_) => Passed
      None => Unknown
    },
    last_error: None,
    recovery_action: NoActionNeeded,
    last_commit_succeeded: true,
  }
  { store, current_epoch: epoch, last_status: init_status }
}

///|
/// Convenience constructor creating a single-cluster durable store (backwards-compatible).
pub fn AssetPublisher::new(
  authority? : @opfs.StorageAuthority = @opfs.OpfsAuthority,
  revision_ceiling? : Int = V4_DEFAULT_REVISION_CEILING,
  epoch? : Int = 1,
) -> AssetPublisher {
  let cluster = SharedDurableAssetCluster::new(authority~, revision_ceiling~)
  let store = cluster.open_writer("v4-asset-publisher-default")
  AssetPublisher::open(store, epoch~)
}

///|
pub fn AssetPublisher::namespace_id(self : AssetPublisher) -> String {
  self.store.namespace_id()
}

///|
pub fn AssetPublisher::authority(
  self : AssetPublisher,
) -> @opfs.StorageAuthority {
  self.store.authority()
}

///|
pub fn AssetPublisher::set_authority(
  self : AssetPublisher,
  authority : @opfs.StorageAuthority,
) -> Unit {
  self.store.set_authority(authority)
  self.last_status = { ..self.last_status, authority }
}

///|
pub fn AssetPublisher::inject_fault(
  self : AssetPublisher,
  fault : AssetStorageFault?,
) -> Unit {
  self.store.inject_fault(fault)
}

///|
pub fn AssetPublisher::current_epoch(self : AssetPublisher) -> Int {
  self.current_epoch
}

///|
pub fn AssetPublisher::advance_epoch(self : AssetPublisher) -> Int {
  self.current_epoch = self.current_epoch + 1
  self.current_epoch
}

///|
/// Reads the authoritative active reference directly from durable storage.
pub fn AssetPublisher::active_reference(
  self : AssetPublisher,
) -> ActiveAssetReference? {
  match self.store.read_active_metadata() {
    Ok(v) => v
    Err(_) => None
  }
}

///|
/// Reads the authoritative active revision directly from durable storage (`0` if none).
pub fn AssetPublisher::active_revision(self : AssetPublisher) -> Int {
  match self.active_reference() {
    Some(r) => r.revision
    None => 0
  }
}

///|
/// Reads the authoritative active digest directly from durable storage.
pub fn AssetPublisher::active_digest(self : AssetPublisher) -> String? {
  match self.active_reference() {
    Some(r) => Some(r.artifact_digest)
    None => None
  }
}

///|
/// Reads the active artifact payload bytes directly from the durable `v4_assets/` store.
pub fn AssetPublisher::read_active_payload(self : AssetPublisher) -> Bytes? {
  match self.active_reference() {
    Some(r) =>
      match self.store.read_blob(r.namespace_key) {
        Ok(b) => b
        Err(_) => None
      }
    None => None
  }
}

///|
pub fn AssetPublisher::has_blob(
  self : AssetPublisher,
  digest : String,
) -> Bool {
  self.store.has_blob(v4_asset_storage_key(digest))
}

///|
/// Removes a content-addressed blob from the durable store (for testing
/// removed-artifact rollback negative controls under `SWB4-246`).
pub fn AssetPublisher::remove_blob_for_test(
  self : AssetPublisher,
  digest : String,
) -> Bool {
  match self.store.remove_blob(v4_asset_storage_key(digest)) {
    Ok(removed) => removed
    Err(_) => false
  }
}

///|
pub fn AssetPublisher::workbench_status(
  self : AssetPublisher,
) -> WorkbenchStatus {
  self.last_status
}

///|
pub fn AssetPublisher::idb_transcript_count(self : AssetPublisher) -> Int {
  self.store.idb_transcript_count()
}

///|
fn AssetPublisher::record_failure(
  self : AssetPublisher,
  err : PublishError,
  verdict : EvidenceVerdict,
  action : RecoveryAction,
) -> PublishError {
  let durable_active = self.active_reference()
  self.last_status = {
    retained_revision: match durable_active {
      Some(r) => Some(r.revision)
      None => None
    },
    retained_digest: match durable_active {
      Some(r) => Some(r.artifact_digest)
      None => None
    },
    authority: self.store.authority(),
    last_verdict: verdict,
    last_error: Some(err),
    recovery_action: action,
    last_commit_succeeded: false,
  }
  err
}

///|
fn AssetPublisher::record_success(
  self : AssetPublisher,
  active_ref : ActiveAssetReference,
) -> Unit {
  self.last_status = {
    retained_revision: Some(active_ref.revision),
    retained_digest: Some(active_ref.artifact_digest),
    authority: self.store.authority(),
    last_verdict: Passed,
    last_error: None,
    recovery_action: NoActionNeeded,
    last_commit_succeeded: true,
  }
}

///|
fn corrupt_first_byte(src : Bytes) -> Bytes {
  let n = src.length()
  if n == 0 {
    return Bytes::from_array([b'\xFF'])
  }
  let arr : Array[Byte] = Array(capacity=n)
  for i = 0; i < n; i = i + 1 {
    if i == 0 {
      arr.push((src[i].to_uint() ^ 0xFFU).to_byte())
    } else {
      arr.push(src[i])
    }
  }
  Bytes::from_array(arr)
}

///|
/// Atomically publishes a validated candidate artifact (`R1-H02`, `SWB4-241`,
/// `SWB4-242`, `SWB4-245`).
///
/// The authoritative compare-and-swap check (`durable_rev == expected_base_revision`)
/// executes strictly INSIDE `store.cas_commit_metadata`'s single atomic metadata
/// transaction, never trusting any process-local cached revision!
pub fn AssetPublisher::publish(
  self : AssetPublisher,
  candidate : PublishCandidate,
) -> Result[ActiveAssetReference, PublishError] {
  // 1. Storage authority and availability check
  if !v4_storage_authority_allows_publish(self.store.authority()) {
    return Err(
      self.record_failure(
        StorageAuthorityUnavailable(
          "unsaved authority cannot commit durable asset",
        ),
        Failed,
        SwitchStorageAuthority,
      ),
    )
  }
  match self.store.peek_fault() {
    Some(StorageUnavailable(msg)) => {
      let _ = self.store.take_fault()
      return Err(
        self.record_failure(
          StorageAuthorityUnavailable(msg),
          ToolError,
          RetryAfterStorageRestore,
        ),
      )
    }
    _ => ()
  }

  // 2. Compute real SHA-256 over payload bytes and verify validation evidence (SWB4-241)
  let actual_sha = @idb.sha256_bytes(candidate.payload)
  match
    v4_validation_evidence_matches(
      candidate.manifest,
      actual_sha,
      candidate.validation,
    ) {
    Ok(_) => ()
    Err(e) =>
      return Err(self.record_failure(e, Failed, RevalidateCandidateArtifact))
  }

  // 3. Verify exporter/loader optional extension profile negotiation (SWB4-225)
  match
    v4_extension_profile_negotiated(
      candidate.manifest.extension_profile,
      candidate.loader_declared_extensions,
    ) {
    Ok(_) => ()
    Err(e) =>
      return Err(self.record_failure(e, Failed, RevalidateCandidateArtifact))
  }

  // 4. Stage immutable content-addressed bytes in dedicated `v4_assets/` namespace
  let storage_key = v4_asset_storage_key(actual_sha)
  if !v4_is_isolated_asset_namespace(storage_key) {
    return Err(
      self.record_failure(
        BlobWriteFailed("storage key escapes v4_assets namespace: " + storage_key),
        Failed,
        InspectRetainedRevision,
      ),
    )
  }
  match self.store.peek_fault() {
    Some(BlobWriteFailure(reason)) => {
      let _ = self.store.take_fault()
      return Err(
        self.record_failure(
          BlobWriteFailed(reason),
          ToolError,
          RetryAfterStorageRestore,
        ),
      )
    }
    _ => ()
  }
  let created_new_blob = match
    self.store.write_immutable_blob(storage_key, candidate.payload) {
    Ok(created) => created
    Err(e) =>
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
  }

  // 5. Readback SHA-256 and exact-byte verification BEFORE metadata CAS update
  let staged_readback = match self.store.read_blob(storage_key) {
    Ok(Some(raw)) =>
      match self.store.peek_fault() {
        Some(CorruptReadbackByte) => {
          let _ = self.store.take_fault()
          corrupt_first_byte(raw)
        }
        _ => raw
      }
    Ok(None) =>
      return Err(
        self.record_failure(
          ReadbackVerificationFailed(expected=actual_sha, actual="<missing>"),
          Failed,
          RetryAfterStorageRestore,
        ),
      )
    Err(e) =>
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
  }
  let readback_sha = @idb.sha256_bytes(staged_readback)
  if !@opfs.bytes_equal(staged_readback, candidate.payload) ||
    readback_sha != actual_sha {
    if created_new_blob {
      let _ = self.store.remove_blob(storage_key)
    }
    return Err(
      self.record_failure(
        ReadbackVerificationFailed(expected=actual_sha, actual=readback_sha),
        Failed,
        RetryAfterStorageRestore,
      ),
    )
  }

  // 6. Interruption fault check BEFORE atomic metadata CAS commit (R1-H02 / SWB4-242)
  // Note: leaves orphan immutable blob staged on disk while durable metadata stays intact!
  match self.store.peek_fault() {
    Some(InterruptBetweenStageAndCommit) => {
      let _ = self.store.take_fault()
      return Err(
        self.record_failure(
          CommitInterrupted(
            "process interrupted after staging blob before metadata CAS commit",
          ),
          Cancelled,
          RetryAfterStorageRestore,
        ),
      )
    }
    _ => ()
  }

  // 7. Single atomic IndexedDB metadata compare-and-swap (reads durable rev & compares
  //    expected_base_revision strictly INSIDE the atomic transaction!)
  let candidate_ref : ActiveAssetReference = {
    revision: 0, // assigned atomically inside cas_commit_metadata via v3_next_revision
    epoch: self.current_epoch,
    scene_revision: candidate.manifest.scene_revision,
    artifact_digest: actual_sha,
    validation_digest: candidate.validation.report_sha256,
    namespace_key: storage_key,
    manifest: candidate.manifest,
    restored_from_revision: None,
  }
  let committed_ref = match
    self.store.cas_commit_metadata(
      candidate.expected_base_revision,
      candidate_ref,
      Some(candidate.validation),
    ) {
    Ok(r) => r
    Err(RevisionConflict(expected~, actual~)) => {
      if created_new_blob {
        let _ = self.store.remove_blob(storage_key)
      }
      return Err(
        self.record_failure(
          RevisionConflict(expected~, actual~),
          Failed,
          RefreshBaseRevisionAndRetry,
        ),
      )
    }
    Err(RevisionExhausted(cur)) => {
      if created_new_blob {
        let _ = self.store.remove_blob(storage_key)
      }
      return Err(
        self.record_failure(
          RevisionExhausted(cur),
          Failed,
          InspectRetainedRevision,
        ),
      )
    }
    Err(e) => {
      if created_new_blob {
        let _ = self.store.remove_blob(storage_key)
      }
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
    }
  }

  // 8. Interruption fault check AFTER durable metadata CAS commit (R1-H02)
  //    Caller receives interruption error, while durable storage already holds committed_ref
  //    so a fresh reloaded instance recovers committed_ref cleanly!
  match self.store.peek_fault() {
    Some(InterruptAfterMetadataCommit) => {
      let _ = self.store.take_fault()
      return Err(
        self.record_failure(
          CommitInterrupted(
            "process interrupted after durable metadata CAS commit",
          ),
          Cancelled,
          InspectRetainedRevision,
        ),
      )
    }
    _ => ()
  }

  self.record_success(committed_ref)
  Ok(committed_ref)
}

///|
/// Restores a prior known-good artifact ONLY by issuing a NEW validated monotonic
/// revision via `@proofs.v3_next_revision` INSIDE the atomic metadata CAS transaction
/// (`R1-H02`, `SWB4-246`). Never decrements the revision counter.
pub fn AssetPublisher::restore_snapshot(
  self : AssetPublisher,
  target_digest : String,
  expected_base_revision : Int,
  authority : RollbackAuthority,
  requested_revision_override? : Int? = None,
) -> Result[ActiveAssetReference, PublishError] {
  let durable_rev = self.active_revision()

  // Explicitly refuse any caller attempting a non-monotonic/decrementing rollback
  match requested_revision_override {
    Some(req_rev) =>
      if req_rev <= durable_rev {
        return Err(
          self.record_failure(
            NonMonotonicRollbackRejected(requested=req_rev, current=durable_rev),
            Failed,
            InspectRetainedRevision,
          ),
        )
      }
    None => ()
  }

  // Verify rollback authority & epoch freshness
  if !authority.authorized || authority.epoch != self.current_epoch {
    return Err(
      self.record_failure(
        RollbackAuthorityStale(
          expected_epoch=self.current_epoch,
          actual_epoch=authority.epoch,
        ),
        Failed,
        InspectRetainedRevision,
      ),
    )
  }

  // Verify storage authority availability
  if !v4_storage_authority_allows_publish(self.store.authority()) {
    return Err(
      self.record_failure(
        StorageAuthorityUnavailable("unsaved authority cannot commit rollback"),
        Failed,
        SwitchStorageAuthority,
      ),
    )
  }

  // Verify target digest exists in durable admitted history AND has verified immutable bytes
  let (prior, prior_val) = match self.store.read_history_metadata(target_digest) {
    Ok(Some(pair)) => pair
    Ok(None) =>
      return Err(
        self.record_failure(
          RollbackArtifactMissing(
            "target digest was never admitted: " + target_digest,
          ),
          Failed,
          InspectRetainedRevision,
        ),
      )
    Err(e) =>
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
  }

  let storage_key = v4_asset_storage_key(target_digest)
  let blob_bytes = match self.store.read_blob(storage_key) {
    Ok(Some(b)) => b
    Ok(None) =>
      return Err(
        self.record_failure(
          RollbackArtifactMissing(
            "artifact bytes removed from v4_assets: " + target_digest,
          ),
          Failed,
          InspectRetainedRevision,
        ),
      )
    Err(e) =>
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
  }
  let readback_sha = @idb.sha256_bytes(blob_bytes)
  if readback_sha != target_digest {
    return Err(
      self.record_failure(
        ReadbackVerificationFailed(expected=target_digest, actual=readback_sha),
        Failed,
        InspectRetainedRevision,
      ),
    )
  }
  match v4_validation_evidence_matches(prior.manifest, readback_sha, prior_val) {
    Ok(_) => ()
    Err(e) =>
      return Err(self.record_failure(e, Failed, RevalidateCandidateArtifact))
  }

  // Validate pure rollback predicate before submitting atomic metadata CAS
  let (rb_ok, _preview_next) = v4_rollback_cas_step(
    expected_base_revision,
    expected_base_revision,
    self.store.revision_ceiling(),
    prior.revision,
    true,
    true,
    true,
  )
  if !rb_ok {
    return Err(
      self.record_failure(
        RevisionExhausted(expected_base_revision),
        Failed,
        InspectRetainedRevision,
      ),
    )
  }

  let candidate_ref : ActiveAssetReference = {
    revision: 0, // assigned strictly monotonically inside cas_commit_metadata
    epoch: self.current_epoch,
    scene_revision: prior.scene_revision,
    artifact_digest: target_digest,
    validation_digest: prior.validation_digest,
    namespace_key: storage_key,
    manifest: prior.manifest,
    restored_from_revision: Some(prior.revision),
  }
  let restored_ref = match
    self.store.cas_commit_metadata(expected_base_revision, candidate_ref, None) {
    Ok(r) => r
    Err(RevisionConflict(expected~, actual~)) =>
      return Err(
        self.record_failure(
          RevisionConflict(expected~, actual~),
          Failed,
          RefreshBaseRevisionAndRetry,
        ),
      )
    Err(RevisionExhausted(cur)) =>
      return Err(
        self.record_failure(
          RevisionExhausted(cur),
          Failed,
          InspectRetainedRevision,
        ),
      )
    Err(e) =>
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
  }

  self.record_success(restored_ref)
  Ok(restored_ref)
}

///|
/// Semantic inspector audit detecting misleading UI/workbench badges (`SWB4-245` negative control).
/// Refuses any UI state that presents a `Passed`/`Proved` badge after a failed commit or
/// disagrees with the durable store's active revision or active artifact digest.
pub fn audit_workbench_consistency(
  reported_badge : EvidenceVerdict,
  reported_active_rev : Int?,
  reported_active_digest : String?,
  publisher : AssetPublisher,
) -> Result[Unit, ConsistencyViolation] {
  let status = publisher.workbench_status()
  if !status.last_commit_succeeded && reported_badge.is_admissible_pass() {
    return Err(MisleadingSuccessBadge(reported=reported_badge))
  }
  let durable_rev = match publisher.active_reference() {
    Some(r) => Some(r.revision)
    None => None
  }
  if reported_active_rev != durable_rev {
    return Err(
      ActiveRevisionDrift(reported=reported_active_rev, durable=durable_rev),
    )
  }
  let durable_digest = publisher.active_digest()
  if reported_active_digest != durable_digest {
    return Err(
      ActiveDigestDrift(reported=reported_active_digest, durable=durable_digest),
    )
  }
  Ok(())
}
