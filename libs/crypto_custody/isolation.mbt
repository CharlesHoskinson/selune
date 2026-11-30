// Isolated Secret-Provider Capacity Scheduler, Co-location Admission Gate,
// Exclusive Signing Share Registry, and Duplicate-Provider Conflict Guard.
// Enforces SCR-035 and SCR-022.

///|
/// Co-location profile gate (`SCR-035`):
/// Admit co-location profiles ONLY after supported hardware and provider pass
/// BOTH concurrent leakage and availability checks with digest-bound evidence.
#derive(Eq, Debug)
pub(all) struct ColocationProfile {
  hardware_id : String
  provider_id : String
  concurrent_leakage_checked : Bool
  availability_checked : Bool
  evidence_digest : String
}

///|
pub fn admit_colocation(
  profile : ColocationProfile,
) -> Unit raise CustodyError {
  if profile.hardware_id.length() == 0 || profile.provider_id.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="incomplete_colocation_identity",
    )
  }
  if !profile.concurrent_leakage_checked {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="colocation_missing_concurrent_leakage_evidence",
    )
  }
  if !profile.availability_checked {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="colocation_missing_availability_evidence",
    )
  }
  if profile.evidence_digest.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="colocation_missing_evidence_digest",
    )
  }
}

///|
#derive(Eq, Debug)
pub(all) struct PublicJobState {
  job_id : String
  retries_used : Int
  active : Bool
}

///|
#derive(Eq, Debug)
pub(all) struct SecretPoolMetrics {
  secret_max_capacity : Int
  secret_active_inflight : Int
  secret_held_unresolved : Int
  secret_available : Int
  public_max_queue : Int
  public_queued_or_active : Int
  public_retries_consumed : Int
  public_saturated : Bool
}

///|
/// Strictly disjoint scheduler separating public worker queues & retry budgets
/// from secret-provider capacity and unresolved post-dispatch reservations (`SCR-035`).
///
/// Saturation or retry exhaustion of the public pool NEVER consumes, borrows, or
/// stalls a single slot in the secret-provider capacity pool.
pub struct IsolatedCapacityScheduler {
  priv public_max_inflight : Int
  priv public_max_queue : Int
  priv public_max_retries : Int
  priv public_jobs : Array[PublicJobState]
  priv mut public_total_retries : Int
  priv secret_max_capacity : Int
  priv mut secret_active_inflight : Int
  priv secret_held_unresolved_reqs : Array[String]
}

///|
pub fn IsolatedCapacityScheduler::new(
  public_max_inflight : Int,
  public_max_queue : Int,
  public_max_retries : Int,
  secret_max_capacity : Int,
) -> IsolatedCapacityScheduler raise CustodyError {
  if public_max_inflight <= 0 ||
    public_max_queue < public_max_inflight ||
    public_max_retries < 0 ||
    secret_max_capacity <= 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="invalid_scheduler_bounds",
    )
  }
  {
    public_max_inflight,
    public_max_queue,
    public_max_retries,
    public_jobs: [],
    public_total_retries: 0,
    secret_max_capacity,
    secret_active_inflight: 0,
    secret_held_unresolved_reqs: [],
  }
}

///|
pub fn IsolatedCapacityScheduler::submit_public_work(
  self : IsolatedCapacityScheduler,
  job_id : String,
) -> Unit raise CustodyError {
  if self.public_jobs.length() >= self.public_max_queue {
    raise CustodyRejected(
      code=@crypto_types.SizeLimitExceeded,
      key_id="",
      request_id=job_id,
      reason="public_worker_queue_saturated",
    )
  }
  let mut active_count = 0
  for j in self.public_jobs {
    if j.job_id == job_id {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id=job_id,
        reason="duplicate_public_job_id",
      )
    }
    if j.active {
      active_count = active_count + 1
    }
  }
  let is_active = active_count < self.public_max_inflight
  self.public_jobs.push({ job_id, retries_used: 0, active: is_active })
}

///|
pub fn IsolatedCapacityScheduler::retry_public_work(
  self : IsolatedCapacityScheduler,
  job_id : String,
) -> Unit raise CustodyError {
  for i = 0; i < self.public_jobs.length(); i = i + 1 {
    if self.public_jobs[i].job_id == job_id {
      if self.public_jobs[i].retries_used >= self.public_max_retries {
        raise CustodyRejected(
          code=@crypto_types.SizeLimitExceeded,
          key_id="",
          request_id=job_id,
          reason="public_retry_budget_exhausted",
        )
      }
      self.public_jobs[i] = {
        ..self.public_jobs[i],
        retries_used: self.public_jobs[i].retries_used + 1,
      }
      self.public_total_retries = self.public_total_retries + 1
      return
    }
  }
  raise CustodyRejected(
    code=@crypto_types.BoundaryMismatch,
    key_id="",
    request_id=job_id,
    reason="public_job_not_found",
  )
}

///|
pub fn IsolatedCapacityScheduler::complete_public_work(
  self : IsolatedCapacityScheduler,
  job_id : String,
) -> Unit {
  let mut idx = -1
  for i = 0; i < self.public_jobs.length(); i = i + 1 {
    if self.public_jobs[i].job_id == job_id {
      idx = i
      break
    }
  }
  if idx >= 0 {
    let _ = self.public_jobs.remove(idx)
    // Promote next queued public job if below public_max_inflight
    let mut active_count = 0
    for j in self.public_jobs {
      if j.active {
        active_count = active_count + 1
      }
    }
    if active_count < self.public_max_inflight {
      for i = 0; i < self.public_jobs.length(); i = i + 1 {
        if !self.public_jobs[i].active {
          self.public_jobs[i] = { ..self.public_jobs[i], active: true }
          break
        }
      }
    }
  }
}

///|
pub fn IsolatedCapacityScheduler::secret_available_capacity(
  self : IsolatedCapacityScheduler,
) -> Int {
  let used = self.secret_active_inflight +
    self.secret_held_unresolved_reqs.length()
  let avail = self.secret_max_capacity - used
  if avail < 0 {
    0
  } else {
    avail
  }
}

///|
pub fn IsolatedCapacityScheduler::reserve_secret_slot(
  self : IsolatedCapacityScheduler,
  request_id : String,
) -> Unit raise CustodyError {
  if self.secret_available_capacity() <= 0 {
    raise CustodyRejected(
      code=@crypto_types.SizeLimitExceeded,
      key_id="",
      request_id~,
      reason="secret_provider_capacity_exhausted",
    )
  }
  self.secret_active_inflight = self.secret_active_inflight + 1
}

///|
pub fn IsolatedCapacityScheduler::release_secret_slot(
  self : IsolatedCapacityScheduler,
) -> Unit {
  if self.secret_active_inflight > 0 {
    self.secret_active_inflight = self.secret_active_inflight - 1
  }
}

///|
/// Converts an active secret-pool slot into a durable unresolved reservation held
/// until explicit reconciliation (`SCR-035`, design.md Authority Boundaries).
pub fn IsolatedCapacityScheduler::hold_unresolved_secret_slot(
  self : IsolatedCapacityScheduler,
  request_id : String,
) -> Unit {
  self.release_secret_slot()
  for existing in self.secret_held_unresolved_reqs {
    if existing == request_id {
      return
    }
  }
  self.secret_held_unresolved_reqs.push(request_id)
}

///|
/// Restores held unresolved reservations after restart from a persisted `CustodyJournal`.
pub fn IsolatedCapacityScheduler::sync_unresolved_from_journal(
  self : IsolatedCapacityScheduler,
  journal : CustodyJournal,
) -> Unit {
  for entry in journal.entries() {
    match entry.outcome {
      @crypto_types.Unresolved(_) => {
        let mut present = false
        for req in self.secret_held_unresolved_reqs {
          if req == entry.identity.request_id {
            present = true
            break
          }
        }
        if !present {
          self.secret_held_unresolved_reqs.push(entry.identity.request_id)
        }
      }
      _ => ()
    }
  }
}

///|
pub fn IsolatedCapacityScheduler::release_unresolved_secret_slot(
  self : IsolatedCapacityScheduler,
  request_id : String,
) -> Unit {
  for i = 0; i < self.secret_held_unresolved_reqs.length(); i = i + 1 {
    if self.secret_held_unresolved_reqs[i] == request_id {
      let _ = self.secret_held_unresolved_reqs.remove(i)
      return
    }
  }
}

///|
pub fn IsolatedCapacityScheduler::metrics(
  self : IsolatedCapacityScheduler,
) -> SecretPoolMetrics {
  {
    secret_max_capacity: self.secret_max_capacity,
    secret_active_inflight: self.secret_active_inflight,
    secret_held_unresolved: self.secret_held_unresolved_reqs.length(),
    secret_available: self.secret_available_capacity(),
    public_max_queue: self.public_max_queue,
    public_queued_or_active: self.public_jobs.length(),
    public_retries_consumed: self.public_total_retries,
    public_saturated: self.public_jobs.length() >= self.public_max_queue,
  }
}

///|
priv struct ShareAuthorityLease {
  physical_key_hex : String
  key_epoch : Int64
  signer_instance_id : String
  authority_epoch : Int64
  min_journal_seq : Int64
}

///|
/// Enforces exclusive signing-share authority per `(physical_key, epoch)` (`SCR-035`).
/// Rejects clones of a restored signer even when clones submit distinct `request_id`s.
pub struct ExclusiveShareRegistry {
  priv leases : Array[ShareAuthorityLease]
}

///|
pub fn ExclusiveShareRegistry::new() -> ExclusiveShareRegistry {
  { leases: [] }
}

///|
pub fn ExclusiveShareRegistry::claim_exclusive_share(
  self : ExclusiveShareRegistry,
  physical_key_hex : String,
  key_epoch : Int64,
  signer_instance_id : String,
  authority_epoch : Int64,
  journal_seq : Int64,
) -> Unit raise CustodyError {
  if signer_instance_id.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.ForbiddenCapability,
      key_id="",
      request_id="",
      reason="empty_signer_instance_id",
    )
  }
  for i = 0; i < self.leases.length(); i = i + 1 {
    let cur = self.leases[i]
    if cur.physical_key_hex == physical_key_hex && cur.key_epoch == key_epoch {
      if cur.signer_instance_id != signer_instance_id {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="duplicate_cloned_signer_for_share_epoch",
        )
      }
      if authority_epoch < cur.authority_epoch {
        raise CustodyRejected(
          code=@crypto_types.StaleTicket,
          key_id="",
          request_id="",
          reason="stale_share_authority_epoch",
        )
      }
      if journal_seq < cur.min_journal_seq {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id="",
          request_id="",
          reason="restored_signer_journal_behind_authoritative_seq",
        )
      }
      self.leases[i] = {
        ..cur,
        authority_epoch,
        min_journal_seq: journal_seq,
      }
      return
    }
  }
  self.leases.push({
    physical_key_hex,
    key_epoch,
    signer_instance_id,
    authority_epoch,
    min_journal_seq: journal_seq,
  })
}

///|
pub fn ExclusiveShareRegistry::verify_exclusive_share(
  self : ExclusiveShareRegistry,
  physical_key_hex : String,
  key_epoch : Int64,
  signer_instance_id : String,
  journal_seq : Int64,
  key_id : String,
  request_id : String,
) -> Unit raise CustodyError {
  for i = 0; i < self.leases.length(); i = i + 1 {
    let cur = self.leases[i]
    if cur.physical_key_hex == physical_key_hex && cur.key_epoch == key_epoch {
      if cur.signer_instance_id != signer_instance_id {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id~,
          request_id~,
          reason="cloned_signer_rejected_for_share_epoch",
        )
      }
      if journal_seq < cur.min_journal_seq {
        raise CustodyRejected(
          code=@crypto_types.ConflictDetected,
          key_id~,
          request_id~,
          reason="stale_restored_signer_clone_rejected",
        )
      }
      // Advance authoritative high-water journal sequence so any older snapshot clone is fenced.
      self.leases[i] = { ..cur, min_journal_seq: journal_seq }
      return
    }
  }
  raise CustodyRejected(
    code=@crypto_types.ForbiddenCapability,
    key_id~,
    request_id~,
    reason="exclusive_share_authority_not_claimed",
  )
}

///|
priv struct RegisteredProviderRecord {
  provider_id : String
  backend : ProviderBackendKind
}

///|
/// Prevents duplicate provider IDs or duplicate PKCS#11 hardware slot bindings (`SCR-022`).
pub struct ProviderRegistry {
  priv providers : Array[RegisteredProviderRecord]
}

///|
pub fn ProviderRegistry::new() -> ProviderRegistry {
  { providers: [] }
}

///|
pub fn ProviderRegistry::register(
  self : ProviderRegistry,
  provider_id : String,
  backend : ProviderBackendKind,
) -> Unit raise CustodyError {
  if provider_id.length() == 0 {
    raise CustodyRejected(
      code=@crypto_types.InvalidEncoding,
      key_id="",
      request_id="",
      reason="empty_provider_id",
    )
  }
  for existing in self.providers {
    if existing.provider_id == provider_id {
      raise CustodyRejected(
        code=@crypto_types.ConflictDetected,
        key_id="",
        request_id="",
        reason="duplicate_provider_id",
      )
    }
    match (existing.backend, backend) {
      (SimulatedTokenBackend(p1), SimulatedTokenBackend(p2)) =>
        if p1.slot_id == p2.slot_id && p1.token_label == p2.token_label {
          raise CustodyRejected(
            code=@crypto_types.ConflictDetected,
            key_id="",
            request_id="",
            reason="duplicate_simulated_token_slot",
          )
        }
      _ => ()
    }
  }
  self.providers.push({ provider_id, backend })
}

///|
pub fn ProviderRegistry::count(self : ProviderRegistry) -> Int {
  self.providers.length()
}
