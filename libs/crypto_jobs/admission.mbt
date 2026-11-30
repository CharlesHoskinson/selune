///|
/// Bounded worker job admission controller enforcing:
/// - physical key+nonce resolution across aliases (`seal.admit`),
/// - atomic joint admission denial on alias collision and admission of physically
///   independent pairs (`seal.admit`),
/// - strict one-use physical nonce reservation history (`seal.reserve`),
/// - deterministic `@ct.ResourceCeiling` gas/byte/work-unit/item enforcement (`SCR-036`).

///|
pub const GAS_BASE_JOB : Int64 = 500L
pub const GAS_PER_PAYLOAD_BYTE : Int64 = 2L
pub const GAS_PER_AAD_BYTE : Int64 = 1L
pub const GAS_PER_RECIPIENT_WRAP : Int64 = 1500L
pub const GAS_RELEASE_SIGN : Int64 = 1000L

///|
/// Deterministic resource cost for a single independent cryptographic job.
#derive(Eq, Debug)
pub(all) struct JobResourceCost {
  total_bytes : Int
  work_units : Int64
  gas : Int64
}

///|
/// Compute deterministic gas, work-unit, and byte cost for an artifact encryption job.
pub fn estimate_encryption_job_cost(
  payload_bytes : Int,
  aad_bytes : Int,
  recipient_count : Int,
) -> JobResourceCost {
  let safe_payload = if payload_bytes < 0 { 0 } else { payload_bytes }
  let safe_aad = if aad_bytes < 0 { 0 } else { aad_bytes }
  let safe_rcp = if recipient_count < 0 { 0 } else { recipient_count }
  let total_bytes = safe_payload + safe_aad + safe_rcp * 112
  let work_units = 10L +
    safe_rcp.to_int64() * 5L +
    (safe_payload / 64).to_int64() +
    (safe_aad / 64).to_int64()
  let gas = GAS_BASE_JOB +
    safe_payload.to_int64() * GAS_PER_PAYLOAD_BYTE +
    safe_aad.to_int64() * GAS_PER_AAD_BYTE +
    safe_rcp.to_int64() * GAS_PER_RECIPIENT_WRAP +
    GAS_RELEASE_SIGN
  { total_bytes, work_units, gas }
}

///|
/// Admission descriptor for an independent encryption job.
#derive(Eq, Debug)
pub(all) struct EncryptionJobSpec {
  request_id : String
  key_alias : String
  expected_key_epoch : Int64?
  nonce : FixedArray[Byte]
  intent_digest : @ct.Digest32
  payload_bytes : Int
  aad_bytes : Int
  recipient_count : Int
}

///|
/// An admitted encryption job holding its durable physical nonce reservation.
#derive(Eq, Debug)
pub(all) struct AdmittedJob {
  submission_index : Int
  request_id : String
  key_alias : String
  reservation : NonceReservation
  cost : JobResourceCost
}

///|
/// Detailed rejection reason for a denied job or joint parallel admission.
#derive(Eq, Debug)
pub(all) struct AdmissionRejection {
  submission_index : Int
  request_id : String
  key_alias : String
  code : @ct.ProtocolErrorCode
  physical_identity : @ct.NonceIdentity?
  conflicting_request_id : String
  reason : String
}

///|
/// Outcome of selective batch admission where independent jobs progress while colliding
/// aliases, duplicate historical nonces, policy violations, or over-budget jobs are rejected.
#derive(Eq, Debug)
pub(all) struct SelectiveBatchAdmission {
  admitted : Array[AdmittedJob]
  rejected : Array[AdmissionRejection]
  total_bytes : Int
  total_work_units : Int64
  total_gas : Int64
}

///|
fn check_single_job_ceiling(
  ceiling : @ct.ResourceCeiling,
  recipient_count : Int,
  cost : JobResourceCost,
  cum_bytes : Int,
  cum_work : Int64,
  cum_gas : Int64,
) -> @ct.ProtocolErrorCode? {
  if recipient_count <= 0 {
    return Some(InvalidEncoding)
  }
  if recipient_count > ceiling.max_items {
    return Some(SizeLimitExceeded)
  }
  if cost.total_bytes < 0 || cum_bytes + cost.total_bytes > ceiling.max_bytes {
    return Some(SizeLimitExceeded)
  }
  if cum_work + cost.work_units > ceiling.max_work_units {
    return Some(OutOfGas)
  }
  if cum_gas + cost.gas > ceiling.max_gas {
    return Some(OutOfGas)
  }
  None
}

///|
/// Verify the `seal.admit` acceptance control invariant:
/// the set of admitted jobs contains at most one owner of each physical `(key_id, nonce)` pair,
/// and all admitted request IDs are distinct.
pub fn verify_unique_physical_nonce_owners(
  admitted : Array[AdmittedJob],
) -> Bool {
  let seen_phys : Map[String, String] = Map([])
  let seen_reqs : Map[String, Bool] = Map([])
  for job in admitted {
    if seen_reqs.contains(job.request_id) {
      return false
    }
    seen_reqs.set(job.request_id, true)
    let pkey = job.reservation.identity.key_id +
      "|" +
      job.reservation.identity.nonce_hex
    if seen_phys.contains(pkey) {
      return false
    }
    seen_phys.set(pkey, job.request_id)
  }
  true
}

///|
/// Atomic parallel batch admission (`seal.admit`, `seal.reserve`):
/// Resolves ALL jobs to their physical `(key_id, key_epoch, nonce)` across aliases FIRST.
/// If ANY two jobs in the parallel batch resolve to the same physical `(key_id, nonce)` —
/// even via different aliases — or if ANY job targets an already-reserved physical nonce,
/// violates key policy, or exceeds `ceiling`, the ENTIRE joint admission is rejected and
/// ZERO nonces are reserved.
pub fn admit_parallel_batch_atomic(
  provider : KeyProvider,
  ceiling : @ct.ResourceCeiling,
  jobs : Array[EncryptionJobSpec],
) -> Result[Array[AdmittedJob], AdmissionRejection] {
  if jobs.is_empty() {
    return Err({
      submission_index: 0,
      request_id: "",
      key_alias: "",
      code: InvalidEncoding,
      physical_identity: None,
      conflicting_request_id: "",
      reason: "empty_batch",
    })
  }
  if jobs.length() > ceiling.max_items {
    return Err({
      submission_index: 0,
      request_id: jobs[0].request_id,
      key_alias: jobs[0].key_alias,
      code: SizeLimitExceeded,
      physical_identity: None,
      conflicting_request_id: "",
      reason: "batch_exceeds_max_items",
    })
  }

  let seen_req_ids : Map[String, Int] = Map([])
  let seen_phys_nonces : Map[String, String] = Map([])
  let resolved_costs : Array[JobResourceCost] = []
  let mut cum_bytes = 0
  let mut cum_work = 0L
  let mut cum_gas = 0L

  // Phase 1: Validate resource ceilings, key policies, alias collisions, and historical nonces
  // BEFORE mutating provider reservation state.
  for i = 0; i < jobs.length(); i = i + 1 {
    let job = jobs[i]
    if job.request_id.length() == 0 || job.nonce.length() != 12 {
      return Err({
        submission_index: i,
        request_id: job.request_id,
        key_alias: job.key_alias,
        code: InvalidEncoding,
        physical_identity: None,
        conflicting_request_id: "",
        reason: "invalid_request_or_nonce",
      })
    }
    if seen_req_ids.contains(job.request_id) {
      return Err({
        submission_index: i,
        request_id: job.request_id,
        key_alias: job.key_alias,
        code: ConflictDetected,
        physical_identity: None,
        conflicting_request_id: job.request_id,
        reason: "duplicate_request_id_in_batch",
      })
    }
    seen_req_ids.set(job.request_id, i)

    let cost = estimate_encryption_job_cost(
      job.payload_bytes,
      job.aad_bytes,
      job.recipient_count,
    )
    match
      check_single_job_ceiling(
        ceiling,
        job.recipient_count,
        cost,
        cum_bytes,
        cum_work,
        cum_gas,
      ) {
      Some(err_code) =>
        return Err({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code: err_code,
          physical_identity: None,
          conflicting_request_id: "",
          reason: "resource_ceiling_exceeded",
        })
      None => ()
    }
    cum_bytes = cum_bytes + cost.total_bytes
    cum_work = cum_work + cost.work_units
    cum_gas = cum_gas + cost.gas
    resolved_costs.push(cost)

    let handle = match
      provider.resolve_handle(job.key_alias, job.expected_key_epoch) {
      Err(code) =>
        return Err({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code,
          physical_identity: None,
          conflicting_request_id: "",
          reason: "key_handle_resolution_failed",
        })
      Ok(h) => h
    }
    if handle.policy.suite != ChaCha20Poly1305 || !handle.policy.allows(Seal) {
      return Err({
        submission_index: i,
        request_id: job.request_id,
        key_alias: job.key_alias,
        code: UnauthorizedOperation,
        physical_identity: None,
        conflicting_request_id: "",
        reason: "key_policy_disallows_seal",
      })
    }
    let nid : @ct.NonceIdentity = {
      key_id: handle.physical_key_id,
      key_epoch: handle.policy.key_epoch,
      nonce_hex: fixed_to_hex(job.nonce),
    }
    let pkey = nid.key_id + "|" + nid.nonce_hex

    // seal.admit: deny joint admission if two jobs resolve to the same physical (key, nonce)
    match seen_phys_nonces.get(pkey) {
      Some(other_req_id) =>
        return Err({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code: ConflictDetected,
          physical_identity: Some(nid),
          conflicting_request_id: other_req_id,
          reason: "joint_admission_physical_alias_collision",
        })
      None => seen_phys_nonces.set(pkey, job.request_id)
    }

    // seal.reserve: reject if physical (key, nonce) was ALREADY reserved previously
    match provider.lookup_reservation(nid.key_id, nid.nonce_hex) {
      Some(prev) =>
        return Err({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code: NonceAlreadyReserved,
          physical_identity: Some(nid),
          conflicting_request_id: prev.request_id,
          reason: "physical_nonce_already_reserved",
        })
      None => ()
    }
    match provider.lookup_request(job.request_id) {
      Some(_) =>
        return Err({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code: ConflictDetected,
          physical_identity: Some(nid),
          conflicting_request_id: job.request_id,
          reason: "request_id_already_exists",
        })
      None => ()
    }
  }

  // Phase 2: All jobs are verified physically disjoint and unreserved; durably reserve them.
  let admitted : Array[AdmittedJob] = []
  for i = 0; i < jobs.length(); i = i + 1 {
    let job = jobs[i]
    match
      provider.reserve_nonce(
        job.request_id,
        job.intent_digest,
        job.key_alias,
        job.expected_key_epoch,
        job.nonce,
      ) {
      Err(code) =>
        return Err({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code,
          physical_identity: None,
          conflicting_request_id: "",
          reason: "reservation_commit_failed",
        })
      Ok(reservation) =>
        admitted.push({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          reservation,
          cost: resolved_costs[i],
        })
    }
  }
  Ok(admitted)
}

///|
/// Convenience pair wrapper directly exercising `seal.admit`:
/// rejects joint admission of two encryption jobs that alias the same physical key+nonce,
/// and admits any physically independent pair.
pub fn admit_joint_pair(
  provider : KeyProvider,
  ceiling : @ct.ResourceCeiling,
  job_a : EncryptionJobSpec,
  job_b : EncryptionJobSpec,
) -> Result[(AdmittedJob, AdmittedJob), AdmissionRejection] {
  match admit_parallel_batch_atomic(provider, ceiling, [job_a, job_b]) {
    Err(rej) => Err(rej)
    Ok(admitted) => Ok((admitted[0], admitted[1]))
  }
}

///|
/// Selective deterministic batch admission for mixed worker queues:
/// Evaluates jobs in canonical submission order, admitting physically independent jobs
/// within `ceiling` and deterministically rejecting alias collisions (`ConflictDetected`),
/// historical nonce reuse (`NonceAlreadyReserved`), policy failures, and ceiling overruns.
/// Guarantees `verify_unique_physical_nonce_owners(result.admitted) == true`.
pub fn admit_batch_selective(
  provider : KeyProvider,
  ceiling : @ct.ResourceCeiling,
  jobs : Array[EncryptionJobSpec],
) -> SelectiveBatchAdmission {
  let admitted : Array[AdmittedJob] = []
  let rejected : Array[AdmissionRejection] = []
  let batch_phys_owners : Map[String, String] = Map([])
  let mut cum_bytes = 0
  let mut cum_work = 0L
  let mut cum_gas = 0L

  for i = 0; i < jobs.length(); i = i + 1 {
    let job = jobs[i]
    if admitted.length() >= ceiling.max_items {
      rejected.push({
        submission_index: i,
        request_id: job.request_id,
        key_alias: job.key_alias,
        code: SizeLimitExceeded,
        physical_identity: None,
        conflicting_request_id: "",
        reason: "max_items_reached",
      })
      continue
    }
    if job.request_id.length() == 0 || job.nonce.length() != 12 {
      rejected.push({
        submission_index: i,
        request_id: job.request_id,
        key_alias: job.key_alias,
        code: InvalidEncoding,
        physical_identity: None,
        conflicting_request_id: "",
        reason: "invalid_request_or_nonce",
      })
      continue
    }
    let cost = estimate_encryption_job_cost(
      job.payload_bytes,
      job.aad_bytes,
      job.recipient_count,
    )
    match
      check_single_job_ceiling(
        ceiling,
        job.recipient_count,
        cost,
        cum_bytes,
        cum_work,
        cum_gas,
      ) {
      Some(err_code) => {
        rejected.push({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code: err_code,
          physical_identity: None,
          conflicting_request_id: "",
          reason: "resource_ceiling_exceeded",
        })
        continue
      }
      None => ()
    }

    let nid = match
      provider.resolve_nonce_identity(
        job.key_alias,
        job.expected_key_epoch,
        job.nonce,
      ) {
      Err(code) => {
        rejected.push({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code,
          physical_identity: None,
          conflicting_request_id: "",
          reason: "key_handle_resolution_failed",
        })
        continue
      }
      Ok(id) => id
    }

    let pkey = nid.key_id + "|" + nid.nonce_hex
    match batch_phys_owners.get(pkey) {
      Some(owner_req) => {
        rejected.push({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code: ConflictDetected,
          physical_identity: Some(nid),
          conflicting_request_id: owner_req,
          reason: "batch_alias_collision",
        })
        continue
      }
      None => ()
    }

    match
      provider.reserve_nonce(
        job.request_id,
        job.intent_digest,
        job.key_alias,
        job.expected_key_epoch,
        job.nonce,
      ) {
      Err(code) => {
        let prev_owner = match
          provider.lookup_reservation(nid.key_id, nid.nonce_hex) {
          Some(r) => r.request_id
          None => ""
        }
        rejected.push({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          code,
          physical_identity: Some(nid),
          conflicting_request_id: prev_owner,
          reason: "provider_nonce_reservation_rejected",
        })
      }
      Ok(reservation) => {
        batch_phys_owners.set(pkey, job.request_id)
        cum_bytes = cum_bytes + cost.total_bytes
        cum_work = cum_work + cost.work_units
        cum_gas = cum_gas + cost.gas
        admitted.push({
          submission_index: i,
          request_id: job.request_id,
          key_alias: job.key_alias,
          reservation,
          cost,
        })
      }
    }
  }

  {
    admitted,
    rejected,
    total_bytes: cum_bytes,
    total_work_units: cum_work,
    total_gas: cum_gas,
  }
}
