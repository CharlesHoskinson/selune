///|
/// `IndexedDbPort` trait, revision step mirror (`SWB2-028`), static transaction
/// plan validator (`SWB2-025`), and shared continuation/backup helpers.

///|
/// Guarded caller wrapper delegating to formally verified `@proofs.advance_storage_revision`
/// (`obligations_v2.mars::KernelStorageRevisionStep`).
pub fn v4_advance_storage_revision(
  revision : Int,
  limit : Int,
) -> (Int, Bool) {
  if limit < 1 || revision < 0 || revision > limit {
    return (revision, true)
  }
  @proofs.advance_storage_revision(revision, limit)
}

///|
/// Computes the next durable `RevisionToken` inside a committing `readwrite`
/// transaction (`SWB2-028`). Never wraps an exhausted revision: at `revision == limit`,
/// atomically rolls over to `(epoch + 1, 1)` only when `allow_epoch_rollover`
/// is true and `epoch < limit`; otherwise returns `Err(RevisionExhausted(current))`.
pub fn compute_next_revision(
  current : RevisionToken,
  limit : Int,
  allow_epoch_rollover : Bool,
) -> Result[RevisionToken, IdbError] {
  if limit < 1 || current.revision < 0 || current.epoch < 1 {
    return Err(RevisionExhausted(current))
  }
  let (next_rev, exhausted) = if current.revision > limit {
    (current.revision, true)
  } else {
    @proofs.advance_storage_revision(current.revision, limit)
  }
  if !exhausted {
    Ok({ epoch: current.epoch, revision: next_rev })
  } else if allow_epoch_rollover {
    let (next_epoch, epoch_exhausted) = if current.epoch > limit {
      (current.epoch, true)
    } else {
      @proofs.advance_storage_revision(current.epoch, limit)
    }
    if !epoch_exhausted {
      Ok({ epoch: next_epoch, revision: 1 })
    } else {
      Err(RevisionExhausted(current))
    }
  } else {
    Err(RevisionExhausted(current))
  }
}

///|
fn store_in_scope(stores : Array[String], target : String) -> Bool {
  for s in stores {
    if s == target {
      return true
    }
  }
  false
}

///|
/// Validates one `TxStep` (used both statically before opening a transaction
/// and dynamically for steps returned by `ThenStep` inside the transaction).
pub fn validate_tx_step(
  schema : IdbSchema,
  scope : Array[String],
  mode : TxMode,
  step : TxStep,
) -> Result[Unit, IdbError] {
  match step {
    Get(store~, ..) =>
      if !store_in_scope(scope, store) {
        Err(TxAborted("undeclared store in Get: " + store))
      } else {
        Ok(())
      }
    Put(store~, key~, value~) =>
      if mode == ReadOnly {
        Err(TxAborted("Put not permitted in ReadOnly transaction"))
      } else if !store_in_scope(scope, store) {
        Err(TxAborted("undeclared store in Put: " + store))
      } else {
        match schema.find_store(store) {
          None => Err(TxAborted("unknown store: " + store))
          Some(spec) => validate_inline_key(spec, key, value)
        }
      }
    Add(store~, key~, value~) =>
      if mode == ReadOnly {
        Err(TxAborted("Add not permitted in ReadOnly transaction"))
      } else if !store_in_scope(scope, store) {
        Err(TxAborted("undeclared store in Add: " + store))
      } else {
        match schema.find_store(store) {
          None => Err(TxAborted("unknown store: " + store))
          Some(spec) => validate_inline_key(spec, key, value)
        }
      }
    Delete(store~, ..) =>
      if mode == ReadOnly {
        Err(TxAborted("Delete not permitted in ReadOnly transaction"))
      } else if !store_in_scope(scope, store) {
        Err(TxAborted("undeclared store in Delete: " + store))
      } else {
        Ok(())
      }
    Clear(store~) =>
      if mode == ReadOnly {
        Err(TxAborted("Clear not permitted in ReadOnly transaction"))
      } else if !store_in_scope(scope, store) {
        Err(TxAborted("undeclared store in Clear: " + store))
      } else {
        Ok(())
      }
    Count(store~, index~, range~) => {
      if !store_in_scope(scope, store) {
        return Err(TxAborted("undeclared store in Count: " + store))
      }
      match validate_key_range(range) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match index {
        None => Ok(())
        Some(ix_name) =>
          match schema.find_store(store) {
            None => Err(TxAborted("unknown store: " + store))
            Some(spec) =>
              match spec.find_index(ix_name) {
                Some(_) => Ok(())
                None =>
                  Err(
                    TxAborted(
                      "unknown index " + ix_name + " on store " + store,
                    ),
                  )
              }
          }
      }
    }
    ReadRange(query) => {
      if !store_in_scope(scope, query.store) {
        return Err(TxAborted("undeclared store in ReadRange: " + query.store))
      }
      if query.limit <= 0 {
        return Err(InvalidContinuation("range query limit must be positive"))
      }
      match validate_key_range(query.range) {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      match query.index {
        None => Ok(())
        Some(ix_name) =>
          match schema.find_store(query.store) {
            None => Err(TxAborted("unknown store: " + query.store))
            Some(spec) =>
              match spec.find_index(ix_name) {
                Some(_) => Ok(())
                None =>
                  Err(
                    TxAborted(
                      "unknown index " + ix_name + " on store " + query.store,
                    ),
                  )
              }
          }
      }
    }
    ThenStep(first~, ..) => validate_tx_step(schema, scope, mode, first)
    Sequence(steps) => {
      for s in steps {
        match validate_tx_step(schema, scope, mode, s) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      }
      Ok(())
    }
  }
}

///|
fn validate_no_static_pending_blob(step : TxStep) -> Result[Unit, IdbError] {
  match step {
    Put(value=PendingBlobRef(..), ..) | Add(value=PendingBlobRef(..), ..) =>
      Err(
        TxAborted(
          "PendingBlobRef is only valid inside a ThenStep continuation within the originating transaction",
        ),
      )
    ThenStep(first~, ..) => validate_no_static_pending_blob(first)
    Sequence(steps) => {
      for s in steps {
        match validate_no_static_pending_blob(s) {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
      }
      Ok(())
    }
    _ => Ok(())
  }
}

///|
/// Validates an entire `TxPlan` strictly BEFORE opening any `IDBTransaction`
/// (`SWB2-025`).
pub fn validate_tx_plan(schema : IdbSchema, plan : TxPlan) -> Result[Unit, IdbError] {
  if plan.stores.length() == 0 {
    return Err(TxAborted("transaction plan must declare at least one store"))
  }
  for store_name in plan.stores {
    if store_name == meta_store_name {
      return Err(TxAborted("cannot directly access reserved meta store"))
    }
    match schema.find_store(store_name) {
      None => return Err(TxAborted("undeclared schema store: " + store_name))
      Some(_) => ()
    }
  }
  for step in plan.steps {
    match validate_tx_step(schema, plan.stores, plan.mode, step) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    match validate_no_static_pending_blob(step) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
  }
  Ok(())
}

///|
/// Validates that a `CursorContinuation` strictly matches the database, store,
/// index, range digest, direction, and live committed revision (`SWB2-026`).
pub fn validate_continuation(
  db_name : String,
  query : RangeQuery,
  current_rev : RevisionToken,
  cont : CursorContinuation,
) -> Result[Unit, IdbError] {
  let expected_digest = range_query_digest(
    db_name,
    query.store,
    query.index,
    query.range,
    query.direction,
  )
  if cont.db_name != db_name {
    return Err(InvalidContinuation("continuation db_name mismatch"))
  }
  if cont.store_name != query.store {
    return Err(InvalidContinuation("continuation store_name mismatch"))
  }
  if cont.index_name != query.index {
    return Err(InvalidContinuation("continuation index_name mismatch"))
  }
  if cont.direction != query.direction {
    return Err(InvalidContinuation("continuation direction mismatch"))
  }
  if cont.range_digest != expected_digest {
    return Err(InvalidContinuation("continuation range_digest mismatch"))
  }
  if cont.revision != current_rev {
    return Err(InvalidContinuation("stale continuation after revision change"))
  }
  Ok(())
}

///|
/// Validates that a decoded `BackupEnvelope` is compatible with the currently
/// open `IdbSchema` strictly BEFORE opening a restore transaction (`SWB2-029`).
pub fn validate_backup_for_schema(
  schema : IdbSchema,
  envelope : BackupEnvelope,
) -> Result[Unit, IdbError] {
  if envelope.db_name != schema.db_name {
    return Err(
      CorruptBackup(
        "backup db_name mismatch: expected " +
        schema.db_name +
        ", got " +
        envelope.db_name,
      ),
    )
  }
  if envelope.schema_version > schema.version {
    return Err(UnsupportedBackupVersion(envelope.schema_version))
  }
  for snap in envelope.stores {
    match schema.find_store(snap.name) {
      None =>
        return Err(
          CorruptBackup("backup references unknown store: " + snap.name),
        )
      Some(spec) =>
        for rec in snap.records {
          match rec.value {
            PendingBlobRef(..) =>
              return Err(
                CorruptBackup(
                  "backup contains unmaterialized PendingBlobRef in store " +
                  snap.name,
                ),
              )
            _ => ()
          }
          match validate_inline_key(spec, rec.key, rec.value) {
            Err(TxAborted(msg)) =>
              return Err(CorruptBackup("backup inline key invalid: " + msg))
            Err(e) => return Err(e)
            Ok(_) => ()
          }
        }
    }
  }
  Ok(())
}

///|
/// Asynchronous, transactional, host-agnostic IndexedDB storage port
/// (`SWB2-024`–`SWB2-030`). Additive alongside v1 `BrowserStorage`.
pub(open) trait IndexedDbPort {
  open(
    Self,
    schema : IdbSchema,
    on_state : (OpenState) -> Unit,
    on_done : (Result[OpenOutcome, IdbError]) -> Unit,
  ) -> @web.AbortHandle
  close(Self) -> Unit
  run_tx(
    Self,
    plan : TxPlan,
    on_done : (Result[TxOutcome, IdbError]) -> Unit,
  ) -> @web.AbortHandle
  read_range(
    Self,
    query : RangeQuery,
    on_done : (Result[RangePage, IdbError]) -> Unit,
  ) -> @web.AbortHandle
  storage_estimate(
    Self,
    on_done : (StorageEstimateOutcome) -> Unit,
  ) -> @web.AbortHandle
  request_persistence(
    Self,
    on_done : (PersistenceOutcome) -> Unit,
  ) -> @web.AbortHandle
  with_exclusive_lock(
    Self,
    name : String,
    work : (() -> Unit) -> Unit,
    on_done : (Result[Unit, IdbError]) -> Unit,
  ) -> @web.AbortHandle
  subscribe_revisions(
    Self,
    on_notice : (RevisionNotice) -> Unit,
  ) -> @web.AbortHandle
  reconcile_revision(
    Self,
    on_done : (Result[ReconcileOutcome, IdbError]) -> Unit,
  ) -> @web.AbortHandle
  export_backup(
    Self,
    on_done : (Result[BackupExportOutcome, IdbError]) -> Unit,
  ) -> @web.AbortHandle
  import_backup(
    Self,
    raw_backup : Bytes,
    expected_rev : RevisionToken,
    on_done : (Result[BackupRestoreOutcome, IdbError]) -> Unit,
  ) -> @web.AbortHandle
}
