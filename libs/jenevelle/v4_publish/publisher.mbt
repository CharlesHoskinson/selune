///|
/// Pure-MoonBit atomic revision publisher (`SWB4-241`, `SWB4-242`, `SWB4-245`, `SWB4-246`).
///
/// Storage protocol:
/// 1. Verify storage authority boundary (`@opfs.StorageAuthority`) and validation evidence.
/// 2. Write immutable content-addressed GLB bytes into dedicated `v4_assets/` namespace.
/// 3. Read back staged bytes and verify exact byte equality (`@opfs.bytes_equal`) and
///    SHA-256 digest (`@idb.sha256_bytes`) BEFORE updating any active pointer.
/// 4. Perform a single transactional IndexedDB metadata compare-and-swap via `@idb.TxPlan`,
///    advancing the monotonic revision strictly through `@proofs.v3_next_revision`.
/// 5. On any fault or refusal, keep the previous durable revision active and expose
///    the exact typed failure + recovery action in `WorkbenchStatus`.

///|
pub struct AssetPublisher {
  priv namespace_id : String
  priv mut authority : @opfs.StorageAuthority
  priv idb_port : @idb.MockIndexedDbPort
  priv blob_store : Map[String, Bytes]
  priv mut active : ActiveAssetReference?
  priv admitted_history : Map[String, ActiveAssetReference]
  priv admitted_validations : Map[String, ValidationEvidence]
  priv mut current_epoch : Int
  priv revision_ceiling : Int
  priv mut injected_fault : AssetStorageFault?
  priv mut last_status : WorkbenchStatus
}

///|
fn v4_assets_idb_schema() -> @idb.IdbSchema {
  {
    db_name: V4_ASSETS_IDB_NAME,
    version: 1,
    stores: [
      { name: V4_ASSETS_META_STORE, key_path: None, indexes: [] },
      { name: V4_ASSETS_HISTORY_STORE, key_path: None, indexes: [] },
    ],
    migrations: [],
  }
}

///|
pub fn AssetPublisher::new(
  authority? : @opfs.StorageAuthority = @opfs.OpfsAuthority,
  revision_ceiling? : Int = V4_DEFAULT_REVISION_CEILING,
  epoch? : Int = 1,
) -> AssetPublisher {
  let idb_port = @idb.MockIndexedDbPort::new(
    client_id="v4-asset-publisher",
    revision_limit=revision_ceiling,
  )
  let schema = v4_assets_idb_schema()
  let _ = @idb.IndexedDbPort::open(idb_port, schema, fn(_state) { () }, fn(_res) { () })
  let init_status : WorkbenchStatus = {
    retained_revision: None,
    retained_digest: None,
    authority,
    last_verdict: Unknown,
    last_error: None,
    recovery_action: NoActionNeeded,
    last_commit_succeeded: true,
  }
  {
    namespace_id: V4_ASSETS_NAMESPACE,
    authority,
    idb_port,
    blob_store: {},
    active: None,
    admitted_history: {},
    admitted_validations: {},
    current_epoch: epoch,
    revision_ceiling,
    injected_fault: None,
    last_status: init_status,
  }
}

///|
pub fn AssetPublisher::namespace_id(self : AssetPublisher) -> String {
  self.namespace_id
}

///|
pub fn AssetPublisher::authority(
  self : AssetPublisher,
) -> @opfs.StorageAuthority {
  self.authority
}

///|
pub fn AssetPublisher::set_authority(
  self : AssetPublisher,
  authority : @opfs.StorageAuthority,
) -> Unit {
  self.authority = authority
  self.last_status = { ..self.last_status, authority }
}

///|
pub fn AssetPublisher::inject_fault(
  self : AssetPublisher,
  fault : AssetStorageFault?,
) -> Unit {
  self.injected_fault = fault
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
pub fn AssetPublisher::active_reference(
  self : AssetPublisher,
) -> ActiveAssetReference? {
  self.active
}

///|
pub fn AssetPublisher::active_revision(self : AssetPublisher) -> Int {
  match self.active {
    Some(r) => r.revision
    None => 0
  }
}

///|
pub fn AssetPublisher::active_digest(self : AssetPublisher) -> String? {
  match self.active {
    Some(r) => Some(r.artifact_digest)
    None => None
  }
}

///|
pub fn AssetPublisher::read_active_payload(self : AssetPublisher) -> Bytes? {
  match self.active {
    Some(r) => self.blob_store.get(r.namespace_key)
    None => None
  }
}

///|
pub fn AssetPublisher::has_blob(
  self : AssetPublisher,
  digest : String,
) -> Bool {
  self.blob_store.contains(v4_asset_storage_key(digest))
}

///|
/// Removes a content-addressed blob from the store (for testing removed-artifact
/// rollback negative controls under `SWB4-246`).
pub fn AssetPublisher::remove_blob_for_test(
  self : AssetPublisher,
  digest : String,
) -> Bool {
  let key = v4_asset_storage_key(digest)
  if self.blob_store.contains(key) {
    self.blob_store.remove(key)
    true
  } else {
    false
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
  self.idb_port.transcript().length()
}

///|
fn AssetPublisher::record_failure(
  self : AssetPublisher,
  err : PublishError,
  verdict : EvidenceVerdict,
  action : RecoveryAction,
) -> PublishError {
  self.last_status = {
    retained_revision: match self.active {
      Some(r) => Some(r.revision)
      None => None
    },
    retained_digest: match self.active {
      Some(r) => Some(r.artifact_digest)
      None => None
    },
    authority: self.authority,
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
    authority: self.authority,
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
fn AssetPublisher::commit_metadata_idb(
  self : AssetPublisher,
  next_ref : ActiveAssetReference,
) -> Result[Unit, PublishError] {
  match self.injected_fault {
    Some(MetadataTxAbort(reason)) => {
      self.injected_fault = None
      self.idb_port.inject_fault(@idb.CommitAbortAfterWrite(reason))
    }
    _ => ()
  }

  let pointer_value = @idb.TextVal(
    "rev=" + next_ref.revision.to_string() + "|epoch=" +
    next_ref.epoch.to_string() + "|scene_rev=" +
    next_ref.scene_revision.to_string() + "|digest=" + next_ref.artifact_digest +
    "|val=" + next_ref.validation_digest + "|key=" + next_ref.namespace_key,
  )
  let plan = @idb.TxPlan::new(
    [V4_ASSETS_META_STORE, V4_ASSETS_HISTORY_STORE],
    @idb.ReadWrite,
    [
      @idb.Put(
        store=V4_ASSETS_META_STORE,
        key=@idb.StringKey("active"),
        value=pointer_value,
      ),
      @idb.Put(
        store=V4_ASSETS_HISTORY_STORE,
        key=@idb.IntKey(next_ref.revision),
        value=pointer_value,
      ),
    ],
    durability=@idb.StrictDurability,
  )

  let mut tx_err : PublishError? = None
  let mut tx_committed = false
  let _ = @idb.IndexedDbPort::run_tx(self.idb_port, plan, fn(res) {
    match res {
      Ok(outcome) =>
        if outcome.committed {
          tx_committed = true
        } else {
          tx_err = Some(MetadataCommitFailed("idb transaction did not commit"))
        }
      Err(idb_err) =>
        tx_err = Some(MetadataCommitFailed("idb tx failed: " + @debug.to_string(idb_err)))
    }
  })

  match tx_err {
    Some(e) => Err(e)
    None =>
      if tx_committed {
        Ok(())
      } else {
        Err(MetadataCommitFailed("idb transaction callback did not settle"))
      }
  }
}

///|
/// Atomically publishes a validated candidate artifact (`SWB4-241`, `SWB4-242`, `SWB4-245`).
pub fn AssetPublisher::publish(
  self : AssetPublisher,
  candidate : PublishCandidate,
) -> Result[ActiveAssetReference, PublishError] {
  // 1. Storage authority and availability check
  if !v4_storage_authority_allows_publish(self.authority) {
    return Err(
      self.record_failure(
        StorageAuthorityUnavailable("unsaved authority cannot commit durable asset"),
        Failed,
        SwitchStorageAuthority,
      ),
    )
  }
  match self.injected_fault {
    Some(StorageUnavailable(msg)) => {
      self.injected_fault = None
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

  // 4. Verify compare-and-swap base revision and compute monotonic next revision (SWB4-242)
  let current_rev = self.active_revision()
  if candidate.expected_base_revision != current_rev {
    return Err(
      self.record_failure(
        RevisionConflict(expected=candidate.expected_base_revision, actual=current_rev),
        Failed,
        RefreshBaseRevisionAndRetry,
      ),
    )
  }
  let (cas_ok, next_rev) = v4_publish_cas_step(
    current_rev,
    candidate.expected_base_revision,
    self.revision_ceiling,
    true,
    true,
  )
  if !cas_ok {
    return Err(
      self.record_failure(
        RevisionExhausted(current_rev),
        Failed,
        InspectRetainedRevision,
      ),
    )
  }

  // 5. Stage immutable content-addressed bytes in dedicated `v4_assets/` namespace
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
  match self.injected_fault {
    Some(BlobWriteFailure(reason)) => {
      self.injected_fault = None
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
  let existed_before = self.blob_store.contains(storage_key)
  if !existed_before {
    self.blob_store[storage_key] = candidate.payload
  }

  // 6. Readback SHA-256 and exact-byte verification BEFORE metadata CAS update
  let staged_readback = match self.blob_store.get(storage_key) {
    Some(raw) =>
      match self.injected_fault {
        Some(CorruptReadbackByte) => {
          self.injected_fault = None
          corrupt_first_byte(raw)
        }
        _ => raw
      }
    None =>
      return Err(
        self.record_failure(
          ReadbackVerificationFailed(expected=actual_sha, actual="<missing>"),
          Failed,
          RetryAfterStorageRestore,
        ),
      )
  }
  let readback_sha = @idb.sha256_bytes(staged_readback)
  if !@opfs.bytes_equal(staged_readback, candidate.payload) ||
    readback_sha != actual_sha {
    if !existed_before {
      self.blob_store.remove(storage_key)
    }
    return Err(
      self.record_failure(
        ReadbackVerificationFailed(expected=actual_sha, actual=readback_sha),
        Failed,
        RetryAfterStorageRestore,
      ),
    )
  }

  // 7. Interruption fault check between staging and atomic pointer commit (SWB4-242 negative control)
  match self.injected_fault {
    Some(InterruptBetweenStageAndCommit) => {
      self.injected_fault = None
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

  // 8. Single transactional IndexedDB metadata compare-and-swap
  let next_ref : ActiveAssetReference = {
    revision: next_rev,
    epoch: self.current_epoch,
    scene_revision: candidate.manifest.scene_revision,
    artifact_digest: actual_sha,
    validation_digest: candidate.validation.report_sha256,
    namespace_key: storage_key,
    manifest: candidate.manifest,
    restored_from_revision: None,
  }
  match self.commit_metadata_idb(next_ref) {
    Ok(_) => ()
    Err(e) =>
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
  }

  self.active = Some(next_ref)
  self.admitted_history[actual_sha] = next_ref
  self.admitted_validations[actual_sha] = candidate.validation
  self.record_success(next_ref)
  Ok(next_ref)
}

///|
/// Restores a prior known-good artifact ONLY by issuing a NEW validated monotonic
/// revision via `@proofs.v3_next_revision` (`SWB4-246`). Never decrements the revision counter.
pub fn AssetPublisher::restore_snapshot(
  self : AssetPublisher,
  target_digest : String,
  expected_base_revision : Int,
  authority : RollbackAuthority,
  requested_revision_override? : Int? = None,
) -> Result[ActiveAssetReference, PublishError] {
  let current_rev = self.active_revision()

  // Explicitly refuse any caller attempting a non-monotonic/decrementing rollback
  match requested_revision_override {
    Some(req_rev) =>
      if req_rev <= current_rev {
        return Err(
          self.record_failure(
            NonMonotonicRollbackRejected(requested=req_rev, current=current_rev),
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
  if !v4_storage_authority_allows_publish(self.authority) {
    return Err(
      self.record_failure(
        StorageAuthorityUnavailable("unsaved authority cannot commit rollback"),
        Failed,
        SwitchStorageAuthority,
      ),
    )
  }

  // Verify expected base revision matches active durable revision
  if expected_base_revision != current_rev {
    return Err(
      self.record_failure(
        RevisionConflict(expected=expected_base_revision, actual=current_rev),
        Failed,
        RefreshBaseRevisionAndRetry,
      ),
    )
  }

  // Verify target digest was previously admitted AND still has verified bytes + validation evidence
  let prior = match self.admitted_history.get(target_digest) {
    Some(r) => r
    None =>
      return Err(
        self.record_failure(
          RollbackArtifactMissing("target digest was never admitted: " + target_digest),
          Failed,
          InspectRetainedRevision,
        ),
      )
  }
  let prior_val = match self.admitted_validations.get(target_digest) {
    Some(v) => v
    None =>
      return Err(
        self.record_failure(
          UnvalidatedArtifact("missing validation evidence for target: " + target_digest),
          Failed,
          RevalidateCandidateArtifact,
        ),
      )
  }
  let storage_key = v4_asset_storage_key(target_digest)
  let blob_bytes = match self.blob_store.get(storage_key) {
    Some(b) => b
    None =>
      return Err(
        self.record_failure(
          RollbackArtifactMissing("artifact bytes removed from v4_assets: " + target_digest),
          Failed,
          InspectRetainedRevision,
        ),
      )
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

  // Advance revision monotonically via pure CAS rollback predicate (`@proofs.v3_next_revision`)
  let (cas_ok, next_rev) = v4_rollback_cas_step(
    current_rev,
    expected_base_revision,
    self.revision_ceiling,
    prior.revision,
    true,
    true,
    true,
  )
  if !cas_ok || next_rev <= current_rev {
    return Err(
      self.record_failure(
        RevisionExhausted(current_rev),
        Failed,
        InspectRetainedRevision,
      ),
    )
  }

  let restored_ref : ActiveAssetReference = {
    revision: next_rev,
    epoch: self.current_epoch,
    scene_revision: prior.scene_revision,
    artifact_digest: target_digest,
    validation_digest: prior.validation_digest,
    namespace_key: storage_key,
    manifest: prior.manifest,
    restored_from_revision: Some(prior.revision),
  }
  match self.commit_metadata_idb(restored_ref) {
    Ok(_) => ()
    Err(e) =>
      return Err(self.record_failure(e, ToolError, RetryAfterStorageRestore))
  }

  self.active = Some(restored_ref)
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
