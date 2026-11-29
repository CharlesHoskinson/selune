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
/// Deterministic clock-injected hotspot lease manager backed by `@rt.TxRef`
/// optimistic STM (`active_tx`, `next_token_tx`) so lease acquisition, renewal,
/// expiration, and release compose atomically with `CommitQueue` transactions.
pub struct LeaseManager {
  active_tx : @rt.TxRef[Map[String, Lease]]
  next_token_tx : @rt.TxRef[UInt64]
}

///|
fn clone_lease_map(src : Map[String, Lease]) -> Map[String, Lease] {
  let out : Map[String, Lease] = Map([])
  src.each((k, v) => out[k] = v)
  out
}

///|
pub fn LeaseManager::new() -> LeaseManager {
  {
    active_tx: @rt.TxRef::new(Map([])),
    next_token_tx: @rt.TxRef::new(1UL),
  }
}

///|
/// Return the monotonic STM `(active_version, next_token_version)` pair for observability/testing.
pub fn LeaseManager::tx_versions(self : LeaseManager) -> (UInt64, UInt64) {
  (self.active_tx.version(), self.next_token_tx.version())
}

///|
/// Reap all leases expired at `now_ms` atomically via `@rt.run_tx_with_retry`.
pub fn LeaseManager::reap_expired(
  self : LeaseManager,
  now_ms : Int64,
) -> Array[Lease] {
  match
    @rt.run_tx_with_retry(4, tx => {
      let cur = tx.get(self.active_tx)
      let expired : Array[Lease] = []
      let keys : Array[String] = []
      cur.each((k, v) => {
        if now_ms >= v.expires_at_ms {
          expired.push(v)
          keys.push(k)
        }
      })
      if !keys.is_empty() {
        let next = clone_lease_map(cur)
        for k in keys {
          ignore(next.remove(k))
        }
        tx.set(self.active_tx, next)
      }
      expired
    }) {
    TxCommitted(expired) => expired
    _ => []
  }
}

///|
/// Acquire a short lease on `resource_id` for `holder` atomically via `@rt.run_tx_with_retry`.
/// Automatically reclaims an expired lease; rejects if currently held by another holder.
pub fn LeaseManager::acquire(
  self : LeaseManager,
  resource_id : String,
  holder : String,
  now_ms : Int64,
  ttl_ms : Int64,
) -> Result[Lease, Lease] {
  let effective_ttl = if ttl_ms <= 0L { 1L } else { ttl_ms }
  match
    @rt.run_tx_with_retry(4, tx => {
      let cur = tx.get(self.active_tx)
      match cur.get(resource_id) {
        Some(existing) =>
          if now_ms < existing.expires_at_ms {
            return Err(existing)
          }
        None => ()
      }
      let token = tx.get(self.next_token_tx)
      tx.set(self.next_token_tx, token + 1UL)
      let lease : Lease = {
        resource_id,
        holder,
        acquired_at_ms: now_ms,
        expires_at_ms: now_ms + effective_ttl,
        fencing_token: token,
      }
      let next = clone_lease_map(cur)
      next[resource_id] = lease
      tx.set(self.active_tx, next)
      Ok(lease)
    }) {
    TxCommitted(res) => res
    _ =>
      match self.active_tx.unsafe_get().get(resource_id) {
        Some(existing) => Err(existing)
        None =>
          Err({
            resource_id,
            holder: "",
            acquired_at_ms: now_ms,
            expires_at_ms: now_ms,
            fencing_token: 0UL,
          })
      }
  }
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
  match
    @rt.run_tx_with_retry(4, tx => {
      let cur = tx.get(self.active_tx)
      match cur.get(resource_id) {
        None => Err("no active lease on \{resource_id}")
        Some(existing) =>
          if now_ms >= existing.expires_at_ms {
            let next = clone_lease_map(cur)
            ignore(next.remove(resource_id))
            tx.set(self.active_tx, next)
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
            let next = clone_lease_map(cur)
            next[resource_id] = updated
            tx.set(self.active_tx, next)
            Ok(updated)
          }
      }
    }) {
    TxCommitted(res) => res
    _ => Err("stm conflict renewing lease on \{resource_id}")
  }
}

///|
/// Release a lease held by `holder`. Returns true iff `holder` actually held it.
pub fn LeaseManager::release(
  self : LeaseManager,
  resource_id : String,
  holder : String,
) -> Bool {
  match
    @rt.run_tx_with_retry(4, tx => {
      let cur = tx.get(self.active_tx)
      match cur.get(resource_id) {
        Some(existing) =>
          if existing.holder == holder {
            let next = clone_lease_map(cur)
            ignore(next.remove(resource_id))
            tx.set(self.active_tx, next)
            true
          } else {
            false
          }
        None => false
      }
    }) {
    TxCommitted(released) => released
    _ => false
  }
}

///|
/// Release all leases held by `holder` (composes inside enclosing `CommitQueue` transactions).
pub fn LeaseManager::release_all_for(
  self : LeaseManager,
  holder : String,
) -> Int {
  match
    @rt.run_tx_with_retry(4, tx => {
      let cur = tx.get(self.active_tx)
      let to_remove : Array[String] = []
      cur.each((k, v) => if v.holder == holder { to_remove.push(k) })
      if !to_remove.is_empty() {
        let next = clone_lease_map(cur)
        for k in to_remove {
          ignore(next.remove(k))
        }
        tx.set(self.active_tx, next)
      }
      to_remove.length()
    }) {
    TxCommitted(n) => n
    _ => 0
  }
}

///|
/// Current non-expired holder of `resource_id`, if any.
pub fn LeaseManager::holder_of(
  self : LeaseManager,
  resource_id : String,
  now_ms : Int64,
) -> String? {
  match self.active_tx.unsafe_get().get(resource_id) {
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
  match self.active_tx.unsafe_get().get(resource_id) {
    Some(existing) =>
      now_ms < existing.expires_at_ms &&
      existing.holder == holder &&
      existing.fencing_token == fencing_token
    None => false
  }
}
