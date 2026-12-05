///|
/// Immutable per-world storage authority registry (`SWB3-044`, `SWB3-045`).
/// Creation probes `OPFS -> IndexedDB -> Unsaved` once and persists the chosen
/// authority; reopening refuses writable access whenever the recorded authority
/// is unavailable (never silently downgrading an OPFS world to IDB or memory).

///|
pub struct AuthorityRegistry {
  priv recorded : Map[String, @jopfs.StorageAuthority]
}

///|
pub fn AuthorityRegistry::new() -> AuthorityRegistry {
  { recorded: {} }
}

///|
pub fn AuthorityRegistry::get(
  self : AuthorityRegistry,
  world_id : String,
) -> @jopfs.StorageAuthority? {
  self.recorded.get(world_id)
}

///|
pub fn AuthorityRegistry::record(
  self : AuthorityRegistry,
  world_id : String,
  authority : @jopfs.StorageAuthority,
) -> Unit {
  if !self.recorded.contains(world_id) {
    self.recorded.set(world_id, authority)
  }
}

///|
/// Validates a reopen attempt against the recorded authority (`SWB3-045`).
pub fn AuthorityRegistry::check_reopen(
  self : AuthorityRegistry,
  world_id : String,
  opfs_ok : Bool,
  idb_ok : Bool,
) -> Result[@jopfs.StorageAuthority, @jopfs.OpfsError] {
  match self.recorded.get(world_id) {
    None => {
      let chosen : @jopfs.StorageAuthority = if opfs_ok {
        OpfsAuthority
      } else if idb_ok {
        IndexedDbAuthority
      } else {
        UnsavedAuthority
      }
      self.recorded.set(world_id, chosen)
      Ok(chosen)
    }
    Some(OpfsAuthority) =>
      if opfs_ok {
        Ok(OpfsAuthority)
      } else {
        Err(
          AuthorityUnavailable(
            "recorded OPFS authority unavailable on reopen for " + world_id,
          ),
        )
      }
    Some(IndexedDbAuthority) =>
      if idb_ok {
        Ok(IndexedDbAuthority)
      } else {
        Err(
          AuthorityUnavailable(
            "recorded IndexedDB authority unavailable on reopen for " + world_id,
          ),
        )
      }
    Some(UnsavedAuthority) => Ok(UnsavedAuthority)
  }
}
