///|
/// Immutable per-world storage authority registry (`SWB3-044`, `SWB3-045`, `Audit P0-2`, `Audit P2-15`).
/// Resolves world authority WITHOUT publishing a new world's authority until its
/// durable metadata write commits; existing-world reopens fail closed whenever
/// authority metadata cannot be verified.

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
/// Publishes a newly created world's authority ONLY after metadata commit succeeds (`Audit P2-15`).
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
/// Evaluates a reopen or creation attempt against the recorded authority (`SWB3-044`, `SWB3-045`)
/// WITHOUT mutating `self.recorded` yet (caller publishes via `record` only after metadata commit!).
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
