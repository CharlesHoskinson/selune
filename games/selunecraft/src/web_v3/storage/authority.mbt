///|
/// Immutable per-world storage authority registry (`SWB3-044`, `SWB3-045`).
/// Creation probes `OPFS -> IndexedDB -> Unsaved` once and persists the chosen
/// authority; reopening reads persisted authority and refuses writable access
/// whenever the recorded authority is unavailable (never silently switching
/// IDB -> OPFS or OPFS -> IDB on reload).

///|
pub const SELUNECRAFT_OPFS_NAMESPACE : String = "selunecraft-v3"

///|
pub fn encode_storage_authority(auth : @jopfs.StorageAuthority) -> String {
  match auth {
    OpfsAuthority => "opfs"
    IndexedDbAuthority => "idb"
    UnsavedAuthority => "unsaved"
  }
}

///|
pub fn decode_storage_authority(s : String) -> @jopfs.StorageAuthority? {
  if s == "opfs" {
    Some(OpfsAuthority)
  } else if s == "idb" {
    Some(IndexedDbAuthority)
  } else if s == "unsaved" {
    Some(UnsavedAuthority)
  } else {
    None
  }
}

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
/// Hydrates a persisted authority record loaded across reload/restart.
pub fn AuthorityRegistry::hydrate_persisted(
  self : AuthorityRegistry,
  world_id : String,
  authority : @jopfs.StorageAuthority,
) -> Unit {
  self.recorded.set(world_id, authority)
}

///|
/// Validates a reopen attempt against the recorded authority (`SWB3-044`, `SWB3-045`).
/// Returns `(authority, is_newly_created)`.
pub fn AuthorityRegistry::check_reopen(
  self : AuthorityRegistry,
  world_id : String,
  opfs_ok : Bool,
  idb_ok : Bool,
) -> Result[(@jopfs.StorageAuthority, Bool), @jopfs.OpfsError] {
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
      Ok((chosen, true))
    }
    Some(OpfsAuthority) =>
      if opfs_ok {
        Ok((OpfsAuthority, false))
      } else {
        Err(
          AuthorityUnavailable(
            "recorded OPFS authority unavailable on reopen for " + world_id,
          ),
        )
      }
    Some(IndexedDbAuthority) =>
      if idb_ok {
        Ok((IndexedDbAuthority, false))
      } else {
        Err(
          AuthorityUnavailable(
            "recorded IndexedDB authority unavailable on reopen for " + world_id,
          ),
        )
      }
    Some(UnsavedAuthority) => Ok((UnsavedAuthority, false))
  }
}
