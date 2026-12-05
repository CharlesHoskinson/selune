///|
/// Atomic staged v2-to-v3 live migrator (`D1`, `SC3-A-018`).
/// Migrates BOTH every v2 chunk AND full player/inventory/tod/lunar_phase/day_length
/// world metadata into `V3RegionStore`, verifies fresh readback of every chunk AND
/// the metadata record before flipping `active_committed_rev`, and keeps the v2
/// source intact & resumable on any mid-flight interruption.

///|
#derive(Eq, @debug.Debug)
pub(all) struct MigratedWorldMeta {
  world_id : String
  world_name : String
  seed : UInt64
  committed_rev : UInt64
  tod : Double
  lunar_phase : Int
  day_length_s : Int
  player : @scweb.MigratedPlayerState
  inventory : Array[@scweb.MigratedInvSlot]
  world_hash : UInt64
}

///|
#derive(Eq, @debug.Debug)
pub(all) struct StagedMigrationReceipt {
  world_id : String
  committed_rev : UInt64
  migrated_chunks : Int
  verified_readbacks : Int
  meta_verified : Bool
  meta : MigratedWorldMeta
  world_hash : UInt64
  source_intact : Bool
  destination_validated : Bool
}

///|
/// Detects whether a save JSON document is already a v3 save (`Audit P1-5`).
/// Checks snake_case `"v3_mode": true` matching `games/selunecraft/src/web/save.mbt:80`
/// (with legacy `"v3Mode": true` fallback).
pub fn is_v3_save_json(save : Json) -> Bool {
  match save {
    Object(obj) =>
      match obj.get("v3_mode") {
        Some(True) => true
        Some(False) => false
        _ =>
          match obj.get("v3Mode") {
            Some(True) => true
            _ => false
          }
      }
    _ => false
  }
}

///|
/// Returns `true` when `save` is a legacy v2 save that requires staged v2->v3 migration.
pub fn needs_v2_migration(save : Json) -> Bool {
  !is_v3_save_json(save)
}

///|
/// Canonical UTF-8 metadata payload for durable readback verification of
/// player/inventory/tod/moon/day_length/rev state (`SC3-A-018`).
pub fn encode_migrated_world_meta(meta : MigratedWorldMeta) -> Bytes {
  let sb = StringBuilder()
  sb.write_string("SC3META/1|")
  sb.write_string(meta.world_id)
  sb.write_string("|")
  sb.write_string(meta.world_name)
  sb.write_string("|v3_mode=true|seed=")
  sb.write_string(meta.seed.to_string())
  sb.write_string("|rev=")
  sb.write_string(meta.committed_rev.to_string())
  sb.write_string("|tod=")
  sb.write_string(meta.tod.to_string())
  sb.write_string("|moon=")
  sb.write_string(meta.lunar_phase.to_string())
  sb.write_string("|day=")
  sb.write_string(meta.day_length_s.to_string())
  sb.write_string("|hash=")
  sb.write_string(meta.world_hash.to_string())
  sb.write_string("|pos=")
  sb.write_string(meta.player.x.to_string())
  sb.write_string(",")
  sb.write_string(meta.player.y.to_string())
  sb.write_string(",")
  sb.write_string(meta.player.z.to_string())
  sb.write_string("|hp=")
  sb.write_string(meta.player.health.to_string())
  sb.write_string("|hu=")
  sb.write_string(meta.player.hunger.to_string())
  sb.write_string("|ox=")
  sb.write_string(meta.player.oxygen.to_string())
  sb.write_string("|inv=")
  for i = 0; i < meta.inventory.length(); i = i + 1 {
    let s = meta.inventory[i]
    if i > 0 {
      sb.write_string(";")
    }
    sb.write_string(s.slot.to_string())
    sb.write_string(":")
    sb.write_string(s.item_key)
    sb.write_string(":")
    sb.write_string(s.count.to_string())
    sb.write_string(":")
    sb.write_string(s.durability.to_string())
  }
  @jidb.string_to_utf8_bytes(sb.to_string())
}

///|
pub struct V3StagedMigrator {
  priv source_save : Json
  priv source_committed_rev : UInt64
  priv mut active_committed_rev : UInt64
  priv mut source_intact : Bool
  priv mut destination_validated : Bool
  priv mut committed_meta : MigratedWorldMeta?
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
    committed_meta: None,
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
pub fn V3StagedMigrator::committed_meta(
  self : V3StagedMigrator,
) -> MigratedWorldMeta? {
  self.committed_meta
}

///|
/// Stages every chunk AND full player/inventory/tod/moon metadata from `@scweb.migrate_v2`
/// into `dest_store`, verifies fresh readback of every chunk AND metadata, and ONLY THEN
/// flips `active_committed_rev`. If interrupted mid-flight (`interrupt_after_chunks >= 0`),
/// metadata is NOT committed, `source_intact()` remains `true`, `active_committed_rev()`
/// remains at `source_committed_rev`, and re-invoking `run()` cleanly resumes!
pub fn[O : @jopfs.OpfsPort, I : @jidb.IndexedDbPort] V3StagedMigrator::run(
  self : V3StagedMigrator,
  dest_store : V3RegionStore[O, I],
  interrupt_after_chunks? : Int = -1,
  on_done : (Result[StagedMigrationReceipt, String]) -> Unit,
) -> Unit {
  if is_v3_save_json(self.source_save) {
    self.source_intact = true
    self.destination_validated = false
    self.active_committed_rev = self.source_committed_rev
    on_done(Err("save already has v3_mode=true; v2->v3 migration skipped"))
    return
  }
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
  let wid = migrated.world_id
  let durable_ok = match dest_store.authority_for(wid) {
    Some(OpfsAuthority) | Some(IndexedDbAuthority) =>
      match dest_store.active_authority() {
        Some(OpfsAuthority) | Some(IndexedDbAuthority) => true
        _ => false
      }
    _ => false
  }
  if !durable_ok {
    self.source_intact = true
    self.destination_validated = false
    self.active_committed_rev = self.source_committed_rev
    on_done(
      Err(
        "v2->v3 migration requires an opened durable OPFS or IndexedDB destination store",
      ),
    )
    return
  }
  let target_rev = match @jopfs.next_chunk_revision(self.source_committed_rev) {
    Ok(r) => r
    Err(e) => {
      on_done(Err("migration revision error: " + @debug.to_string(e)))
      return
    }
  }
  let items : Array[(Int, Int, Bytes)] = []
  for pair in migrated.chunks {
    let (key, payload) = pair
    items.push((key.cx, key.cz, payload))
  }
  let meta : MigratedWorldMeta = {
    world_id: wid,
    world_name: migrated.world_name,
    seed: migrated.seed,
    committed_rev: target_rev,
    tod: migrated.tod,
    lunar_phase: migrated.lunar_phase,
    day_length_s: migrated.day_length_s,
    player: migrated.player,
    inventory: migrated.inventory,
    world_hash: migrated.world_hash,
  }
  let meta_bytes = encode_migrated_world_meta(meta)

  fn commit_and_verify_meta(verified_chunks : Int) -> Unit {
    let _ = dest_store.write_world_meta(wid, meta_bytes, fn(wres) {
      match wres {
        Err(e) => {
          self.source_intact = true
          self.destination_validated = false
          self.active_committed_rev = self.source_committed_rev
          on_done(
            Err("v2->v3 metadata write failed: " + @debug.to_string(e)),
          )
        }
        Ok(_) => {
          let _ = dest_store.read_world_meta(wid, fn(rres) {
            match rres {
              Ok(Some(rb)) if @jopfs.bytes_equal(rb, meta_bytes) => {
                self.destination_validated = true
                self.active_committed_rev = target_rev
                self.committed_meta = Some(meta)
                self.source_intact = true
                on_done(
                  Ok({
                    world_id: wid,
                    committed_rev: target_rev,
                    migrated_chunks: items.length(),
                    verified_readbacks: verified_chunks,
                    meta_verified: true,
                    meta,
                    world_hash: migrated.world_hash,
                    source_intact: self.source_intact,
                    destination_validated: self.destination_validated,
                  }),
                )
              }
              _ => {
                self.source_intact = true
                self.destination_validated = false
                self.active_committed_rev = self.source_committed_rev
                on_done(Err("v2->v3 metadata fresh readback mismatch"))
              }
            }
          })
        }
      }
    })
  }

  fn verify_step(idx : Int, verified : Int) -> Unit {
    if idx >= items.length() {
      commit_and_verify_meta(verified)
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
