///|
/// Production asynchronous browser durable asset publisher (`R2-H01`, `SWB4-241`,
/// `SWB4-242`, `SWB4-245`, `SWB4-246`).
///
/// Hard durability guarantees (ZERO in-memory `Map` for payloads or metadata):
/// 1. Validates candidate manifest, SHA-256 payload digest (`@idb.sha256_bytes`),
///    Khronos validation evidence (`v4_validation_evidence_matches`), and extension
///    profile negotiation (`v4_extension_profile_negotiated`) in pure MoonBit.
/// 2. Stages immutable bytes into real browser OPFS (`navigator.storage.getDirectory()`
///    -> `opfs_dir` -> unique `.tmp-<sha>-<nonce>` -> write-once `v4_asset_<sha>.glb`,
///    NEVER deleting an existing immutable blob on CAS conflict or abort), then reads
///    the persisted bytes back from OPFS and verifies exact byte equality and SHA-256.
/// 3. Opens real async `@idb.BrowserIndexedDb` (`IndexedDbPort::open`) and executes ONE
///    strict `ReadWrite` `@idb.TxPlan` with `@idb.ThenStep` (`Get("active")` -> compare
///    durable revision against `expected_base_revision` and advance monotonically via
///    `@proofs.v3_next_revision` -> `Put("active")` + history records, OR abort tx on
///    conflict), invoking `on_done` ONLY AFTER `tx.oncomplete` / `tx.onabort` settles!

///|
pub const V4_BROWSER_OPFS_DIR : String = "jenevelle_v4_assets"

///|
pub fn v4_browser_opfs_filename(digest : String) -> String {
  "v4_asset_" + digest + ".glb"
}

///|
pub struct BrowserDurablePublisher {
  priv db_name : String
  priv opfs_dir : String
  priv revision_ceiling : Int
  priv mut current_epoch : Int
}

///|
pub fn BrowserDurablePublisher::new(
  db_name? : String = V4_ASSETS_IDB_NAME,
  opfs_dir? : String = V4_BROWSER_OPFS_DIR,
  revision_ceiling? : Int = V4_DEFAULT_REVISION_CEILING,
  epoch? : Int = 1,
) -> BrowserDurablePublisher {
  { db_name, opfs_dir, revision_ceiling, current_epoch: epoch }
}

///|
pub fn BrowserDurablePublisher::is_supported() -> Bool {
  @idb.BrowserIndexedDb::is_supported() && browser_opfs_host_is_supported()
}

///|
pub fn BrowserDurablePublisher::db_name(self : BrowserDurablePublisher) -> String {
  self.db_name
}

///|
pub fn BrowserDurablePublisher::opfs_dir(
  self : BrowserDurablePublisher,
) -> String {
  self.opfs_dir
}

///|
pub fn BrowserDurablePublisher::current_epoch(
  self : BrowserDurablePublisher,
) -> Int {
  self.current_epoch
}

///|
pub fn BrowserDurablePublisher::advance_epoch(
  self : BrowserDurablePublisher,
) -> Int {
  self.current_epoch = self.current_epoch + 1
  self.current_epoch
}

///|
fn v4_browser_idb_schema(db_name : String) -> @idb.IdbSchema {
  {
    db_name,
    version: 1,
    stores: [
      { name: V4_ASSETS_META_STORE, key_path: None, indexes: [] },
      { name: V4_ASSETS_HISTORY_STORE, key_path: None, indexes: [] },
    ],
    migrations: [],
  }
}

///|
/// Asynchronously opens real browser IndexedDB and reads the durable active
/// `ActiveAssetReference?` (`on_done` fires ONLY after `open` + `ReadOnly` tx settle).
pub fn BrowserDurablePublisher::read_active_async(
  self : BrowserDurablePublisher,
  on_done : (Result[ActiveAssetReference?, PublishError]) -> Unit,
) -> Unit {
  if !BrowserDurablePublisher::is_supported() {
    on_done(
      Err(
        StorageAuthorityUnavailable(
          "BrowserDurablePublisher requires live browser OPFS + IndexedDB",
        ),
      ),
    )
    return
  }
  let idb_port = @idb.BrowserIndexedDb::new(
    revision_limit=self.revision_ceiling,
  )
  let schema = v4_browser_idb_schema(self.db_name)
  let _ = @idb.IndexedDbPort::open(idb_port, schema, fn(_st) { () }, fn(open_res) {
    match open_res {
      Err(e) => {
        @idb.IndexedDbPort::close(idb_port)
        on_done(
          Err(
            StorageAuthorityUnavailable(
              "idb open failed: " + @debug.to_string(e),
            ),
          ),
        )
      }
      Ok(_) => {
        let plan = @idb.TxPlan::new(
          [V4_ASSETS_META_STORE],
          @idb.ReadOnly,
          [@idb.Get(store=V4_ASSETS_META_STORE, key=@idb.StringKey("active"))],
          durability=@idb.StrictDurability,
        )
        let _ = @idb.IndexedDbPort::run_tx(idb_port, plan, fn(tx_res) {
          @idb.IndexedDbPort::close(idb_port)
          match tx_res {
            Err(e) =>
              on_done(
                Err(
                  MetadataCommitFailed(
                    "idb read_active failed: " + @debug.to_string(e),
                  ),
                ),
              )
            Ok(outcome) =>
              if outcome.results.length() == 0 {
                on_done(Ok(None))
              } else {
                match outcome.results[0] {
                  @idb.ValueResult(None) => on_done(Ok(None))
                  @idb.ValueResult(Some(@idb.JsonVal(j))) =>
                    match decode_active_ref_json(j) {
                      Ok(r) => on_done(Ok(Some(r)))
                      Err(e) => on_done(Err(e))
                    }
                  _ =>
                    on_done(
                      Err(
                        MetadataCommitFailed(
                          "unexpected active metadata format in IndexedDB",
                        ),
                      ),
                    )
                }
              }
          }
        })
      }
    }
  })
}

///|
/// Asynchronously reads an immutable content-addressed GLB payload directly from
/// browser OPFS and verifies its SHA-256 via pure MoonBit `@idb.sha256_bytes`.
pub fn BrowserDurablePublisher::read_blob_async(
  self : BrowserDurablePublisher,
  digest : String,
  on_done : (Result[Bytes?, PublishError]) -> Unit,
) -> Unit {
  if !BrowserDurablePublisher::is_supported() {
    on_done(
      Err(
        StorageAuthorityUnavailable(
          "BrowserDurablePublisher requires live browser OPFS + IndexedDB",
        ),
      ),
    )
    return
  }
  let filename = v4_browser_opfs_filename(digest)
  browser_opfs_host_read_blob(
    self.opfs_dir,
    filename,
    fn(bytes) {
      let actual_sha = @idb.sha256_bytes(bytes)
      if actual_sha != digest {
        on_done(
          Err(ReadbackVerificationFailed(expected=digest, actual=actual_sha)),
        )
      } else {
        on_done(Ok(Some(bytes)))
      }
    },
    fn() { on_done(Ok(None)) },
    fn(err_msg) { on_done(Err(BlobWriteFailed("OPFS read failed: " + err_msg))) },
  )
}

///|
/// Asynchronously reads the durable active revision from IndexedDB and verifies
/// its immutable GLB bytes from OPFS.
pub fn BrowserDurablePublisher::read_active_payload_async(
  self : BrowserDurablePublisher,
  on_done : (Result[(ActiveAssetReference, Bytes)?, PublishError]) -> Unit,
) -> Unit {
  self.read_active_async(fn(active_res) {
    match active_res {
      Err(e) => on_done(Err(e))
      Ok(None) => on_done(Ok(None))
      Ok(Some(active_ref)) =>
        self.read_blob_async(active_ref.artifact_digest, fn(blob_res) {
          match blob_res {
            Err(e) => on_done(Err(e))
            Ok(None) =>
              on_done(
                Err(
                  ReadbackVerificationFailed(
                    expected=active_ref.artifact_digest,
                    actual="<missing_opfs_blob>",
                  ),
                ),
              )
            Ok(Some(bytes)) => on_done(Ok(Some((active_ref, bytes))))
          }
        })
    }
  })
}

///|
/// Asynchronously publishes a validated candidate artifact to real browser OPFS
/// + strict single-transaction IndexedDB CAS (`R2-H01`, `SWB4-241`, `SWB4-242`).
///
/// Write-once OPFS immutability: NEVER deletes `v4_asset_<sha256>.glb` on CAS
/// conflict or abort; `on_done` fires strictly AFTER `tx.oncomplete` / `tx.onabort`.
pub fn BrowserDurablePublisher::publish_async(
  self : BrowserDurablePublisher,
  candidate : PublishCandidate,
  on_done : (Result[ActiveAssetReference, PublishError]) -> Unit,
) -> Unit {
  if !BrowserDurablePublisher::is_supported() {
    on_done(
      Err(
        StorageAuthorityUnavailable(
          "BrowserDurablePublisher requires live browser OPFS + IndexedDB",
        ),
      ),
    )
    return
  }

  // 1. Pure MoonBit SHA-256 + validation evidence + extension profile checks BEFORE I/O
  let actual_sha = @idb.sha256_bytes(candidate.payload)
  match
    v4_validation_evidence_matches(
      candidate.manifest,
      actual_sha,
      candidate.validation,
    ) {
    Ok(_) => ()
    Err(e) => {
      on_done(Err(e))
      return
    }
  }
  match
    v4_extension_profile_negotiated(
      candidate.manifest.extension_profile,
      candidate.loader_declared_extensions,
    ) {
    Ok(_) => ()
    Err(e) => {
      on_done(Err(e))
      return
    }
  }

  let storage_key = v4_asset_storage_key(actual_sha)
  if !v4_is_isolated_asset_namespace(storage_key) {
    on_done(
      Err(
        BlobWriteFailed("storage key escapes v4_assets namespace: " + storage_key),
      ),
    )
    return
  }
  let opfs_filename = v4_browser_opfs_filename(actual_sha)

  // 2. Stage write-once immutable bytes into real browser OPFS (Web Locks serialized
  //    per-digest + SHA-256 existence verify + bounded retry; lock released BEFORE IDB CAS!)
  browser_opfs_host_stage_immutable(
    self.opfs_dir,
    opfs_filename,
    actual_sha,
    candidate.payload,
    fn(readback) {
      // 3. Verify readback bytes & SHA-256 in pure MoonBit BEFORE touching IndexedDB
      let readback_sha = @idb.sha256_bytes(readback)
      if !@opfs.bytes_equal(readback, candidate.payload) ||
        readback_sha != actual_sha {
        on_done(
          Err(
            ReadbackVerificationFailed(expected=actual_sha, actual=readback_sha),
          ),
        )
        return
      }

      // 4. Open real async BrowserIndexedDb and execute single atomic ThenStep CAS transaction
      let idb_port = @idb.BrowserIndexedDb::new(
        revision_limit=self.revision_ceiling,
      )
      let schema = v4_browser_idb_schema(self.db_name)
      let _ = @idb.IndexedDbPort::open(idb_port, schema, fn(_st) { () }, fn(
        open_res,
      ) {
        match open_res {
          Err(e) => {
            @idb.IndexedDbPort::close(idb_port)
            on_done(
              Err(
                StorageAuthorityUnavailable(
                  "idb open failed: " + @debug.to_string(e),
                ),
              ),
            )
          }
          Ok(_) => {
            let mut cas_conflict : (Int, Int)? = None
            let mut cas_exhausted : Int? = None
            let mut committed_ref : ActiveAssetReference? = None
            let ceiling = self.revision_ceiling
            let epoch = self.current_epoch
            let expected_base_rev = candidate.expected_base_revision

            let cas_step = @idb.ThenStep(
              first=@idb.Get(
                store=V4_ASSETS_META_STORE,
                key=@idb.StringKey("active"),
              ),
              next=fn(first_res) {
                let durable_rev = match first_res {
                  @idb.ValueResult(None) => 0
                  @idb.ValueResult(Some(@idb.JsonVal(j))) =>
                    match decode_active_ref_json(j) {
                      Ok(existing) => existing.revision
                      Err(_) =>
                        return Err(
                          @idb.TxAborted(
                            "corrupt durable active metadata during browser CAS",
                          ),
                        )
                    }
                  _ =>
                    return Err(
                      @idb.TxAborted(
                        "unexpected active metadata format during browser CAS",
                      ),
                    )
                }

                // In-transaction CAS check against durable IndexedDB state
                if durable_rev != expected_base_rev {
                  cas_conflict = Some((expected_base_rev, durable_rev))
                  return Err(
                    @idb.RevisionConflict(
                      expected={ epoch: 0, revision: expected_base_rev },
                      actual={ epoch: 0, revision: durable_rev },
                    ),
                  )
                }

                let (admit, next_rev) = v4_publish_cas_step(
                  durable_rev,
                  expected_base_rev,
                  ceiling,
                  true,
                  true,
                )
                if !admit {
                  cas_exhausted = Some(durable_rev)
                  return Err(
                    @idb.RevisionExhausted({ epoch: 0, revision: durable_rev }),
                  )
                }

                let final_ref : ActiveAssetReference = {
                  revision: next_rev,
                  epoch,
                  scene_revision: candidate.manifest.scene_revision,
                  artifact_digest: actual_sha,
                  validation_digest: candidate.validation.report_sha256,
                  namespace_key: storage_key,
                  manifest: candidate.manifest,
                  restored_from_revision: None,
                }
                committed_ref = Some(final_ref)
                let active_val = @idb.JsonVal(encode_active_ref_json(final_ref))
                Ok([
                  @idb.Put(
                    store=V4_ASSETS_META_STORE,
                    key=@idb.StringKey("active"),
                    value=active_val,
                  ),
                  @idb.Put(
                    store=V4_ASSETS_HISTORY_STORE,
                    key=@idb.StringKey("rev:" + next_rev.to_string()),
                    value=active_val,
                  ),
                  @idb.Put(
                    store=V4_ASSETS_HISTORY_STORE,
                    key=@idb.StringKey("digest:" + actual_sha),
                    value=@idb.JsonVal(
                      encode_history_entry_json(final_ref, candidate.validation),
                    ),
                  ),
                ])
              },
            )

            let plan = @idb.TxPlan::new(
              [V4_ASSETS_META_STORE, V4_ASSETS_HISTORY_STORE],
              @idb.ReadWrite,
              [cas_step],
              durability=@idb.StrictDurability,
            )

            let _ = @idb.IndexedDbPort::run_tx(idb_port, plan, fn(tx_res) {
              @idb.IndexedDbPort::close(idb_port)
              match tx_res {
                Ok(outcome) =>
                  if outcome.committed {
                    match committed_ref {
                      Some(r) => on_done(Ok(r))
                      None =>
                        on_done(
                          Err(
                            MetadataCommitFailed(
                              "browser CAS committed without active ref",
                            ),
                          ),
                        )
                    }
                  } else {
                    on_done(
                      Err(
                        MetadataCommitFailed(
                          "browser CAS transaction did not commit",
                        ),
                      ),
                    )
                  }
                Err(idb_err) =>
                  match cas_conflict {
                    Some((exp, act)) =>
                      on_done(Err(RevisionConflict(expected=exp, actual=act)))
                    None =>
                      match cas_exhausted {
                        Some(cur) => on_done(Err(RevisionExhausted(cur)))
                        None =>
                          on_done(
                            Err(
                              MetadataCommitFailed(
                                "browser CAS tx failed: " +
                                @debug.to_string(idb_err),
                              ),
                            ),
                          )
                      }
                  }
              }
            })
          }
        }
      })
    },
    fn(err_msg) { on_done(Err(BlobWriteFailed("OPFS stage failed: " + err_msg))) },
  )
}

///|
/// Asynchronously restores a prior known-good artifact from durable IndexedDB
/// history + OPFS immutable bytes by issuing a strictly NEW monotonic revision
/// inside one atomic IndexedDB CAS transaction (`R2-H01`, `SWB4-246`).
pub fn BrowserDurablePublisher::rollback_async(
  self : BrowserDurablePublisher,
  target_digest : String,
  expected_base_revision : Int,
  authority : RollbackAuthority,
  on_done : (Result[ActiveAssetReference, PublishError]) -> Unit,
) -> Unit {
  if !BrowserDurablePublisher::is_supported() {
    on_done(
      Err(
        StorageAuthorityUnavailable(
          "BrowserDurablePublisher requires live browser OPFS + IndexedDB",
        ),
      ),
    )
    return
  }
  if !authority.authorized || authority.epoch != self.current_epoch {
    on_done(
      Err(
        RollbackAuthorityStale(
          expected_epoch=self.current_epoch,
          actual_epoch=authority.epoch,
        ),
      ),
    )
    return
  }

  // 1. Read prior admitted history entry from durable IndexedDB
  let idb_read = @idb.BrowserIndexedDb::new(
    revision_limit=self.revision_ceiling,
  )
  let schema = v4_browser_idb_schema(self.db_name)
  let _ = @idb.IndexedDbPort::open(idb_read, schema, fn(_st) { () }, fn(
    open_res,
  ) {
    match open_res {
      Err(e) => {
        @idb.IndexedDbPort::close(idb_read)
        on_done(
          Err(
            StorageAuthorityUnavailable(
              "idb open for rollback history failed: " + @debug.to_string(e),
            ),
          ),
        )
      }
      Ok(_) => {
        let hist_plan = @idb.TxPlan::new(
          [V4_ASSETS_HISTORY_STORE],
          @idb.ReadOnly,
          [
            @idb.Get(
              store=V4_ASSETS_HISTORY_STORE,
              key=@idb.StringKey("digest:" + target_digest),
            ),
          ],
          durability=@idb.StrictDurability,
        )
        let _ = @idb.IndexedDbPort::run_tx(idb_read, hist_plan, fn(hist_res) {
          @idb.IndexedDbPort::close(idb_read)
          let (prior, prior_val) = match hist_res {
            Err(e) => {
              on_done(
                Err(
                  MetadataCommitFailed(
                    "idb rollback history read failed: " + @debug.to_string(e),
                  ),
                ),
              )
              return
            }
            Ok(outcome) =>
              if outcome.results.length() == 0 {
                on_done(
                  Err(
                    RollbackArtifactMissing(
                      "target digest not in durable history: " + target_digest,
                    ),
                  ),
                )
                return
              } else {
                match outcome.results[0] {
                  @idb.ValueResult(Some(@idb.JsonVal(j))) =>
                    match decode_history_entry_json(j) {
                      Ok(pair) => pair
                      Err(e) => {
                        on_done(Err(e))
                        return
                      }
                    }
                  _ => {
                    on_done(
                      Err(
                        RollbackArtifactMissing(
                          "target digest not in durable history: " +
                          target_digest,
                        ),
                      ),
                    )
                    return
                  }
                }
              }
          }

          // 2. Verify immutable OPFS blob still exists and SHA-256 + validation match
          self.read_blob_async(target_digest, fn(blob_res) {
            match blob_res {
              Err(e) => {
                on_done(Err(e))
                return
              }
              Ok(None) => {
                on_done(
                  Err(
                    RollbackArtifactMissing(
                      "artifact bytes removed from browser OPFS: " +
                      target_digest,
                    ),
                  ),
                )
                return
              }
              Ok(Some(bytes)) => {
                let sha = @idb.sha256_bytes(bytes)
                match
                  v4_validation_evidence_matches(prior.manifest, sha, prior_val) {
                  Ok(_) => ()
                  Err(e) => {
                    on_done(Err(e))
                    return
                  }
                }
              }
            }

            // 3. Execute single atomic IndexedDB ThenStep rollback CAS (monotonic +1!)
            let idb_tx = @idb.BrowserIndexedDb::new(
              revision_limit=self.revision_ceiling,
            )
            let _ = @idb.IndexedDbPort::open(idb_tx, schema, fn(_st) { () }, fn(
              open2,
            ) {
              match open2 {
                Err(e) => {
                  @idb.IndexedDbPort::close(idb_tx)
                  on_done(
                    Err(
                      StorageAuthorityUnavailable(
                        "idb open for rollback CAS failed: " +
                        @debug.to_string(e),
                      ),
                    ),
                  )
                }
                Ok(_) => {
                  let mut cas_conflict : (Int, Int)? = None
                  let mut cas_exhausted : Int? = None
                  let mut committed_ref : ActiveAssetReference? = None
                  let ceiling = self.revision_ceiling
                  let epoch = self.current_epoch

                  let cas_step = @idb.ThenStep(
                    first=@idb.Get(
                      store=V4_ASSETS_META_STORE,
                      key=@idb.StringKey("active"),
                    ),
                    next=fn(first_res) {
                      let durable_rev = match first_res {
                        @idb.ValueResult(None) => 0
                        @idb.ValueResult(Some(@idb.JsonVal(j))) =>
                          match decode_active_ref_json(j) {
                            Ok(existing) => existing.revision
                            Err(_) =>
                              return Err(
                                @idb.TxAborted(
                                  "corrupt active metadata during rollback CAS",
                                ),
                              )
                          }
                        _ =>
                          return Err(
                            @idb.TxAborted(
                              "unexpected active metadata during rollback CAS",
                            ),
                          )
                      }

                      if durable_rev != expected_base_revision {
                        cas_conflict = Some(
                          (expected_base_revision, durable_rev),
                        )
                        return Err(
                          @idb.RevisionConflict(
                            expected={ epoch: 0, revision: expected_base_revision },
                            actual={ epoch: 0, revision: durable_rev },
                          ),
                        )
                      }

                      let (admit, next_rev) = v4_rollback_cas_step(
                        durable_rev,
                        expected_base_revision,
                        ceiling,
                        prior.revision,
                        true,
                        true,
                        true,
                      )
                      if !admit || next_rev <= durable_rev {
                        cas_exhausted = Some(durable_rev)
                        return Err(
                          @idb.RevisionExhausted({
                            epoch: 0,
                            revision: durable_rev,
                          }),
                        )
                      }

                      let restored_ref : ActiveAssetReference = {
                        revision: next_rev,
                        epoch,
                        scene_revision: prior.scene_revision,
                        artifact_digest: target_digest,
                        validation_digest: prior.validation_digest,
                        namespace_key: v4_asset_storage_key(target_digest),
                        manifest: prior.manifest,
                        restored_from_revision: Some(prior.revision),
                      }
                      committed_ref = Some(restored_ref)
                      let active_val = @idb.JsonVal(
                        encode_active_ref_json(restored_ref),
                      )
                      Ok([
                        @idb.Put(
                          store=V4_ASSETS_META_STORE,
                          key=@idb.StringKey("active"),
                          value=active_val,
                        ),
                        @idb.Put(
                          store=V4_ASSETS_HISTORY_STORE,
                          key=@idb.StringKey("rev:" + next_rev.to_string()),
                          value=active_val,
                        ),
                      ])
                    },
                  )

                  let plan = @idb.TxPlan::new(
                    [V4_ASSETS_META_STORE, V4_ASSETS_HISTORY_STORE],
                    @idb.ReadWrite,
                    [cas_step],
                    durability=@idb.StrictDurability,
                  )
                  let _ = @idb.IndexedDbPort::run_tx(idb_tx, plan, fn(tx_res) {
                    @idb.IndexedDbPort::close(idb_tx)
                    match tx_res {
                      Ok(outcome) =>
                        if outcome.committed {
                          match committed_ref {
                            Some(r) => on_done(Ok(r))
                            None =>
                              on_done(
                                Err(
                                  MetadataCommitFailed(
                                    "browser rollback committed without active ref",
                                  ),
                                ),
                              )
                          }
                        } else {
                          on_done(
                            Err(
                              MetadataCommitFailed(
                                "browser rollback tx did not commit",
                              ),
                            ),
                          )
                        }
                      Err(idb_err) =>
                        match cas_conflict {
                          Some((exp, act)) =>
                            on_done(
                              Err(RevisionConflict(expected=exp, actual=act)),
                            )
                          None =>
                            match cas_exhausted {
                              Some(cur) => on_done(Err(RevisionExhausted(cur)))
                              None =>
                                on_done(
                                  Err(
                                    MetadataCommitFailed(
                                      "browser rollback CAS failed: " +
                                      @debug.to_string(idb_err),
                                    ),
                                  ),
                                )
                            }
                        }
                    }
                  })
                }
              }
            })
          })
        })
      }
    }
  })
}
