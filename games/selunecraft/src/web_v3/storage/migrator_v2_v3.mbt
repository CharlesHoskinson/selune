///|
/// Atomic staged v2-to-v3 live migrator (`D1`, `SC3-A-018`).
/// Bridges legacy v2 saves (`WorldStoreIdb` / JSON save + `@scweb.migrate_v2`)
/// into `V3RegionStore` (OPFS or IndexedDB fallback), verifying fresh readback
/// of every migrated chunk before committing the v3 active pointer, and preserving
/// the v2 source save intact with the prior committed revision active on interrupt.

///|
#derive(Eq, @debug.Debug)
pub(all) struct StagedMigrationReceipt {
  world_id : String
  committed_rev : UInt64
  migrated_chunks : Int
  verified_readbacks : Int
  world_hash : UInt64
  source_intact : Bool
  destination_validated : Bool
}

///|
pub struct V3StagedMigrator {
  priv source_save : Json
  priv source_committed_rev : UInt64
  priv mut active_committed_rev : UInt64
  priv mut source_intact : Bool
  priv mut destination_validated : Bool
}

///|
pub fn V3StagedMigrator::new(
  source_save : Json,
  source_committed_rev : UInt64,
) -> V3StagedMigrator {
  {
    source_save,
    source_committed_rev,
    active_committed_rev: source_committed_rev,
    source_intact: true,
    destination_validated: false,
  }
}

///|
pub fn V3StagedMigrator::source_intact(self : V3StagedMigrator) -> Bool {
  self.source_intact
}

///|
pub fn V3StagedMigrator::source_save(self : V3StagedMigrator) -> Json {
  self.source_save
}

///|
pub fn V3StagedMigrator::active_committed_rev(
  self : V3StagedMigrator,
) -> UInt64 {
  self.active_committed_rev
}

///|
pub fn V3StagedMigrator::destination_validated(self : V3StagedMigrator) -> Bool {
  self.destination_validated
}

///|
/// Stages every chunk produced by `@scweb.migrate_v2` into `dest_store`, verifies
/// fresh readback of every migrated chunk, and only then flips `active_committed_rev`.
/// Set `interrupt_after_chunks >= 0` to simulate a mid-flight crash: the v2 source
/// remains intact (`source_intact() == true`) and `active_committed_rev()` stays at
/// `source_committed_rev`.
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3StagedMigrator::run(
  self : V3StagedMigrator,
  dest_store : V3RegionStore[O, I],
  interrupt_after_chunks? : Int = -1,
  on_done : (Result[StagedMigrationReceipt, String]) -> Unit,
) -> Unit {
  let migrated = match @scweb.migrate_v2(self.source_save) {
    Ok(w) => w
    Err(err) => {
      self.source_intact = true
      self.destination_validated = false
      self.active_committed_rev = self.source_committed_rev
      on_done(Err(err))
      return
    }
  }
  let target_rev = self.source_committed_rev + 1UL
  let items : Array[(Int, Int, Bytes)] = []
  for pair in migrated.chunks {
    let (key, payload) = pair
    items.push((key.cx, key.cz, payload))
  }
  let wid = migrated.world_id

  fn verify_step(idx : Int, verified : Int) -> Unit {
    if idx >= items.length() {
      self.destination_validated = true
      self.active_committed_rev = target_rev
      // Keep source retained until caller explicitly releases after validation
      self.source_intact = true
      on_done(
        Ok({
          world_id: wid,
          committed_rev: target_rev,
          migrated_chunks: items.length(),
          verified_readbacks: verified,
          world_hash: migrated.world_hash,
          source_intact: self.source_intact,
          destination_validated: self.destination_validated,
        }),
      )
      return
    }
    let (cx, cz, expected_bytes) = items[idx]
    let _ = dest_store.read_chunk(wid, cx, cz, fn(rres) {
      match rres {
        Ok(Found(rec)) if rec.revision == target_rev &&
          @jopfs.bytes_equal(rec.payload, expected_bytes) =>
          verify_step(idx + 1, verified + 1)
        _ => {
          self.source_intact = true
          self.destination_validated = false
          self.active_committed_rev = self.source_committed_rev
          on_done(
            Err(
              "v2->v3 destination readback verification failed at (" +
              cx.to_string() +
              "," +
              cz.to_string() +
              ")",
            ),
          )
        }
      }
    })
  }

  fn write_step(idx : Int) -> Unit {
    if interrupt_after_chunks >= 0 && idx >= interrupt_after_chunks {
      self.source_intact = true
      self.destination_validated = false
      self.active_committed_rev = self.source_committed_rev
      on_done(
        Err(
          "v2->v3 migration interrupted after " +
          idx.to_string() +
          " chunks; source save intact at rev " +
          self.source_committed_rev.to_string(),
        ),
      )
      return
    }
    if idx >= items.length() {
      verify_step(0, 0)
      return
    }
    let (cx, cz, payload) = items[idx]
    let _ = dest_store.write_chunk(wid, cx, cz, target_rev, payload, fn(wres) {
      match wres {
        Durable(..) => write_step(idx + 1)
        other => {
          self.source_intact = true
          self.destination_validated = false
          self.active_committed_rev = self.source_committed_rev
          on_done(
            Err(
              "v2->v3 write failed at (" +
              cx.to_string() +
              "," +
              cz.to_string() +
              "): " +
              @debug.to_string(other),
            ),
          )
        }
      }
    })
  }

  write_step(0)
}
