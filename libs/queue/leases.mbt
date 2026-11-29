///|
/// Short-lived hotspot lease with monotonic fencing token (Architecture Sec 7).
#derive(Eq, Debug)
pub(all) struct Lease {
  resource_id : String
  holder : String
  acquired_at_ms : Int64
  expires_at_ms : Int64
  fencing_token : UInt64
}

///|
/// Deterministic clock-injected hotspot lease manager (zero direct wall-clock calls).
pub struct LeaseManager {
  active : Map[String, Lease]
  mut next_token : UInt64
}

///|
pub fn LeaseManager::new() -> LeaseManager {
  { active: Map([]), next_token: 1UL }
}

///|
/// Reap all leases expired at `now_ms`.
pub fn LeaseManager::reap_expired(
  self : LeaseManager,
  now_ms : Int64,
) -> Array[Lease] {
  let expired : Array[Lease] = []
  let keys : Array[String] = []
  self.active.each((k, v) => {
    if now_ms >= v.expires_at_ms {
      expired.push(v)
      keys.push(k)
    }
  })
  for k in keys {
    ignore(self.active.remove(k))
  }
  expired
}

///|
/// Acquire a short lease on `resource_id` for `holder`.
/// Automatically reclaims an expired lease; rejects if currently held by another holder.
pub fn LeaseManager::acquire(
  self : LeaseManager,
  resource_id : String,
  holder : String,
  now_ms : Int64,
  ttl_ms : Int64,
) -> Result[Lease, Lease] {
  let effective_ttl = if ttl_ms <= 0L { 1L } else { ttl_ms }
  match self.active.get(resource_id) {
    Some(existing) =>
      if now_ms < existing.expires_at_ms {
        return Err(existing)
      }
    None => ()
  }
  let token = self.next_token
  self.next_token = self.next_token + 1UL
  let lease : Lease = {
    resource_id,
    holder,
    acquired_at_ms: now_ms,
    expires_at_ms: now_ms + effective_ttl,
    fencing_token: token,
  }
  self.active[resource_id] = lease
  Ok(lease)
}

///|
/// Renew an existing lease if holder and fencing token match and it has not expired.
pub fn LeaseManager::renew(
  self : LeaseManager,
  resource_id : String,
  holder : String,
  fencing_token : UInt64,
  now_ms : Int64,
  ttl_ms : Int64,
) -> Result[Lease, String] {
  let effective_ttl = if ttl_ms <= 0L { 1L } else { ttl_ms }
  match self.active.get(resource_id) {
    None => Err("no active lease on \{resource_id}")
    Some(existing) =>
      if now_ms >= existing.expires_at_ms {
        ignore(self.active.remove(resource_id))
        Err("lease expired on \{resource_id}")
      } else if existing.holder != holder ||
        existing.fencing_token != fencing_token {
        Err("lease holder or fencing token mismatch on \{resource_id}")
      } else {
        let updated : Lease = {
          resource_id,
          holder,
          acquired_at_ms: existing.acquired_at_ms,
          expires_at_ms: now_ms + effective_ttl,
          fencing_token,
        }
        self.active[resource_id] = updated
        Ok(updated)
      }
  }
}

///|
/// Release a lease held by `holder`. Returns true iff `holder` actually held it.
pub fn LeaseManager::release(
  self : LeaseManager,
  resource_id : String,
  holder : String,
) -> Bool {
  match self.active.get(resource_id) {
    Some(existing) =>
      if existing.holder == holder {
        ignore(self.active.remove(resource_id))
        true
      } else {
        false
      }
    None => false
  }
}

///|
/// Release all leases held by `holder` (used on commit, failure, cancellation, or cleanup).
pub fn LeaseManager::release_all_for(
  self : LeaseManager,
  holder : String,
) -> Int {
  let to_remove : Array[String] = []
  self.active.each((k, v) => if v.holder == holder { to_remove.push(k) })
  for k in to_remove {
    ignore(self.active.remove(k))
  }
  to_remove.length()
}

///|
/// Current non-expired holder of `resource_id`, if any.
pub fn LeaseManager::holder_of(
  self : LeaseManager,
  resource_id : String,
  now_ms : Int64,
) -> String? {
  match self.active.get(resource_id) {
    Some(existing) =>
      if now_ms < existing.expires_at_ms {
        Some(existing.holder)
      } else {
        None
      }
    None => None
  }
}

///|
/// True iff `holder` holds active (non-expired) leases on every resource in `resources`.
pub fn LeaseManager::holds_all(
  self : LeaseManager,
  holder : String,
  resources : Array[String],
  now_ms : Int64,
) -> Bool {
  for r in resources {
    match self.holder_of(r, now_ms) {
      Some(h) => if h != holder { return false }
      None => return false
    }
  }
  true
}

///|
/// Verify a fencing token is still live and matches `holder`.
pub fn LeaseManager::validate_token(
  self : LeaseManager,
  resource_id : String,
  holder : String,
  fencing_token : UInt64,
  now_ms : Int64,
) -> Bool {
  match self.active.get(resource_id) {
    Some(existing) =>
      now_ms < existing.expires_at_ms &&
      existing.holder == holder &&
      existing.fencing_token == fencing_token
    None => false
  }
}
