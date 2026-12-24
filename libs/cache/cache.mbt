///|
pub const SCHEMA_CACHE_KEY_V2 : String = "moonbit-cache-key/2"

///|
/// Minimum mandatory sampled rerun rate: 100 bps = 1% (Architecture Sec 8, M3 Gate).
pub const MIN_SAMPLE_RATE_BPS : Int = 100

///|
/// Full 100% sampled rerun verification test mode (10,000 bps).
pub const FULL_SAMPLE_RATE_BPS : Int = 10000

///|
/// Minimum key length in bytes for supervisor-provisioned writer keys (P0-08).
pub const MIN_WRITER_KEY_BYTES : Int = 32

///|
/// Complete inputs that uniquely determine a cacheable validation verdict (P0-04 / C03).
/// Binds obligation, validation method, specification_digest, closure_digest,
/// toolchain_digest, flags, and sandbox execution_policy so entries from different
/// methods or specifications can NEVER collide or be cross-rebound.
#derive(Eq, Debug)
pub(all) struct CacheKeyInput {
  obligation : String
  method_name : String
  specification_digest : String
  closure_digest : String
  toolchain_digest : String
  flags : Array[String]
  execution_policy : String
}

///|
/// Compute content-addressed cache key:
/// "sha256:" + sha256(canonical_json({
///   closure_digest, execution_policy, flags, method, obligation,
///   schema, specification_digest, toolchain_digest
/// }))
/// Matches schemas/moonbit-evidence.v1.schema.json (^sha256:[0-9a-f]{64}$) and Python sandbox_runner byte-for-byte.
pub fn compute_cache_key(input : CacheKeyInput) -> String {
  let buf = StringBuilder()
  buf.write_string("{\"closure_digest\":")
  buf.write_string(@ev.json_string(input.closure_digest))
  buf.write_string(",\"execution_policy\":")
  buf.write_string(@ev.json_string(input.execution_policy))
  buf.write_string(",\"flags\":")
  buf.write_string(@ev.json_string_array(input.flags))
  buf.write_string(",\"method\":")
  buf.write_string(@ev.json_string(input.method_name))
  buf.write_string(",\"obligation\":")
  buf.write_string(@ev.json_string(input.obligation))
  buf.write_string(",\"schema\":")
  buf.write_string(@ev.json_string(SCHEMA_CACHE_KEY_V2))
  buf.write_string(",\"specification_digest\":")
  buf.write_string(@ev.json_string(input.specification_digest))
  buf.write_string(",\"toolchain_digest\":")
  buf.write_string(@ev.json_string(input.toolchain_digest))
  buf.write_char('}')
  "sha256:" + @ev.sha256_utf8_hex(buf.to_string())
}

///|
/// Errors raised by the content-addressed evidence cache.
#derive(Eq, Debug)
pub(all) enum CacheError {
  InvalidSampleRateBps(Int)
  EmptyTrustedWriters
  WeakWriterKey(writer_id~ : String, length~ : Int)
  UntrustedWriter(String)
  InvalidWriterSignature(String)
  EvidenceIntegrityError(@ev.EvidenceError)
  CacheDriftError(
    cache_key~ : String,
    obligation~ : String,
    cached_status~ : @ev.EvidenceStatus,
    fresh_status~ : @ev.EvidenceStatus
  )
  CacheUnavailable(String)
}

///|
/// Outcome of attempting to store a validation record in the cache.
#derive(Eq, Debug)
pub(all) enum StoreOutcome {
  Cached(String)
  RecordedAuditOnlyNonServable(
    cache_key~ : String,
    status~ : @ev.EvidenceStatus
  )
  RecordedAuditOnlyQuarantined(cache_key~ : String, obligation~ : String)
}

///|
/// Outcome of querying the evidence cache.
#derive(Eq, Debug)
pub(all) enum LookupOutcome {
  Hit(@ev.EvidenceRecord)
  SampledHitVerified(cached~ : @ev.EvidenceRecord, fresh~ : @ev.EvidenceRecord)
  Miss
  BypassedQuarantined(String)
  BypassedNonServable(@ev.EvidenceStatus)
  FreshDueToCacheUnavailable(@ev.EvidenceRecord)
}

///|
#derive(Eq, Debug)
pub(all) enum AuditEventKind {
  Stored
  AuditOnlyNonServable
  AuditOnlyQuarantined
  RejectedUntrustedWriter
  RejectedInvalidSignature
  RejectedMetadataMismatch
  Quarantined
  Unquarantined
  LookupBypassedQuarantined
  LookupRefusedNonServable
  SampledHitVerifiedEvent
  CacheDriftDetected
  CacheUnavailableFallback
}

///|
#derive(Eq, Debug)
pub(all) struct CacheAuditEvent {
  kind : AuditEventKind
  cache_key : String
  obligation : String
  writer_id : String
  detail : String
}

///|
/// Supervisor-provisioned registry of trusted validation workers authorized to write cache verdicts (P0-08).
struct TrustedWriterRegistry {
  keys : Map[String, Bytes]
}

///|
pub fn TrustedWriterRegistry::new() -> TrustedWriterRegistry {
  { keys: Map([]) }
}

///|
/// Register a supervisor-provisioned writer key (enforces >= 32 bytes secret length).
pub fn TrustedWriterRegistry::register_checked(
  self : TrustedWriterRegistry,
  writer_id : String,
  secret_key : Bytes,
) -> Result[Unit, CacheError] {
  if writer_id.length() == 0 {
    return Err(UntrustedWriter(""))
  }
  if secret_key.length() < MIN_WRITER_KEY_BYTES {
    return Err(WeakWriterKey(writer_id~, length=secret_key.length()))
  }
  self.keys[writer_id] = secret_key
  Ok(())
}

///|
pub fn TrustedWriterRegistry::revoke(
  self : TrustedWriterRegistry,
  writer_id : String,
) -> Unit {
  self.keys.remove(writer_id)
}

///|
pub fn TrustedWriterRegistry::is_trusted(
  self : TrustedWriterRegistry,
  writer_id : String,
) -> Bool {
  self.keys.contains(writer_id)
}

///|
pub fn TrustedWriterRegistry::count(self : TrustedWriterRegistry) -> Int {
  self.keys.length()
}

///|
/// Produce an authenticated write MAC binding (writer_id, cache_key, evidence_id).
pub fn sign_cache_write(
  writer_id : String,
  secret_key : Bytes,
  cache_key : String,
  evidence_id : String,
) -> String {
  let msg = @utf8.encode(
    "moonbit-cache-write/1|" + writer_id + "|" + cache_key + "|" + evidence_id,
  )
  @ev.hmac_sha256_hex(secret_key, msg)
}

///|
fn TrustedWriterRegistry::verify_write(
  self : TrustedWriterRegistry,
  writer_id : String,
  cache_key : String,
  evidence_id : String,
  provided_sig : String,
) -> Result[Unit, CacheError] {
  match self.keys.get(writer_id) {
    None => Err(UntrustedWriter(writer_id))
    Some(secret) => {
      let expected = sign_cache_write(writer_id, secret, cache_key, evidence_id)
      let ok = @ev.constant_time_eq_bytes(
        @utf8.encode(expected),
        @utf8.encode(provided_sig),
      )
      if ok {
        Ok(())
      } else {
        Err(InvalidWriterSignature(writer_id))
      }
    }
  }
}

///|
/// Deterministic seeded sampling decision matching Python sandbox_runner._should_sample byte-for-byte.
pub fn should_sample_hit(
  seed : Int64,
  hit_index : Int,
  cache_key : String,
  sample_rate_bps : Int,
) -> Bool {
  if sample_rate_bps >= FULL_SAMPLE_RATE_BPS {
    return true
  }
  let preimage = @utf8.encode(
    seed.to_string() + ":" + hit_index.to_string() + ":" + cache_key,
  )
  let digest = @crypto.sha256(preimage)
  let mut acc : UInt64 = 0UL
  for i = 0; i < 8; i = i + 1 {
    acc = (acc << 8) | digest[i].to_uint64()
  }
  (acc % 10000UL) < sample_rate_bps.to_uint64()
}

///|
// Keep the existing opaque type name available to downstream type annotations.
#warnings("-missing_priv")
struct CachedEntry {
  writer_id : String
  writer_sig : String
  record : @ev.EvidenceRecord
}

///|
/// Content-addressed evidence cache enforcing:
/// 1. Supervisor-provisioned trusted-writer authentication (fail-closed if empty/untrusted)
/// 2. Full input binding (obligation, method, specification_digest, closure_digest, toolchain_digest, flags, execution_policy)
/// 3. Audit-only recording for timeout, tool-error, cancelled, unknown, unsupported
/// 4. Flaky test quarantine exclusion (never cached or served)
/// 5. Mandatory >=1% deterministic seeded sampled rerun verification (fail-closed CacheDriftError)
/// 6. Graceful fallback to fresh runs when cache is unavailable (Sec 22)
struct EvidenceCache {
  sample_rate_bps : Int
  seed : Int64
  writers : TrustedWriterRegistry
  entries : Map[String, CachedEntry]
  quarantined : Map[String, String]
  audit : Array[CacheAuditEvent]
  mut unavailable : Bool
  mut hit_count : Int
  mut miss_count : Int
  mut sampled_rerun_count : Int
  mut drift_detected_count : Int
}

///|
/// Construct a new EvidenceCache.
/// Rejects sample_rate_bps outside [100, 10000] AND rejects an empty TrustedWriterRegistry (P0-08).
pub fn EvidenceCache::new(
  writers~ : TrustedWriterRegistry,
  sample_rate_bps? : Int = MIN_SAMPLE_RATE_BPS,
  seed? : Int64 = 0x5EEDCAFE,
) -> Result[EvidenceCache, CacheError] {
  if writers.count() == 0 {
    return Err(EmptyTrustedWriters)
  }
  if sample_rate_bps < MIN_SAMPLE_RATE_BPS ||
    sample_rate_bps > FULL_SAMPLE_RATE_BPS {
    return Err(InvalidSampleRateBps(sample_rate_bps))
  }
  Ok({
    sample_rate_bps,
    seed,
    writers,
    entries: Map([]),
    quarantined: Map([]),
    audit: [],
    unavailable: false,
    hit_count: 0,
    miss_count: 0,
    sampled_rerun_count: 0,
    drift_detected_count: 0,
  })
}

///|
fn EvidenceCache::record_audit(
  self : EvidenceCache,
  kind : AuditEventKind,
  cache_key : String,
  obligation : String,
  writer_id : String,
  detail : String,
) -> Unit {
  self.audit.push({ kind, cache_key, obligation, writer_id, detail })
}

///|
/// Simulate or toggle cache backend availability (Sec 22 failure behavior testing).
pub fn EvidenceCache::set_unavailable(
  self : EvidenceCache,
  unavailable : Bool,
) -> Unit {
  self.unavailable = unavailable
}

///|
/// Add a flaky obligation to the quarantine list and evict any existing cached entries for it.
pub fn EvidenceCache::quarantine(
  self : EvidenceCache,
  obligation : String,
  reason : String,
) -> Unit {
  self.quarantined[obligation] = reason
  let to_evict : Array[String] = []
  self.entries.each(fn(k, v) {
    if v.record.claim().obligation() == obligation {
      to_evict.push(k)
    }
  })
  for k in to_evict {
    self.entries.remove(k)
  }
  self.record_audit(Quarantined, "", obligation, "", reason)
}

///|
pub fn EvidenceCache::unquarantine(
  self : EvidenceCache,
  obligation : String,
) -> Unit {
  self.quarantined.remove(obligation)
  self.record_audit(Unquarantined, "", obligation, "", "removed from quarantine")
}

///|
pub fn EvidenceCache::is_quarantined(
  self : EvidenceCache,
  obligation : String,
) -> Bool {
  self.quarantined.contains(obligation)
}

///|
/// Store an evidence record in the cache.
/// - Enforces trusted-writer MAC verification.
/// - Verifies record integrity.
/// - Records timeout/tool-error/cancelled/unknown/unsupported and quarantined obligations
///   in the audit log ONLY, never inserting them as servable cache verdicts.
pub fn EvidenceCache::store(
  self : EvidenceCache,
  writer_id~ : String,
  writer_sig~ : String,
  cache_key~ : String,
  record~ : @ev.EvidenceRecord,
) -> Result[StoreOutcome, CacheError] {
  if self.unavailable {
    return Err(CacheUnavailable("evidence cache backend unavailable"))
  }
  let obligation = record.claim().obligation()
  match record.verify_integrity() {
    Err(e) => return Err(EvidenceIntegrityError(e))
    Ok(_) => ()
  }
  match
    self.writers.verify_write(
      writer_id,
      cache_key,
      record.evidence_id(),
      writer_sig,
    ) {
    Err(UntrustedWriter(w)) => {
      self.record_audit(
        RejectedUntrustedWriter,
        cache_key,
        obligation,
        w,
        "writer not registered",
      )
      return Err(UntrustedWriter(w))
    }
    Err(InvalidWriterSignature(w)) => {
      self.record_audit(
        RejectedInvalidSignature,
        cache_key,
        obligation,
        w,
        "invalid writer MAC",
      )
      return Err(InvalidWriterSignature(w))
    }
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  if self.is_quarantined(obligation) {
    self.record_audit(
      AuditOnlyQuarantined,
      cache_key,
      obligation,
      writer_id,
      record.evidence_id(),
    )
    return Ok(RecordedAuditOnlyQuarantined(cache_key~, obligation~))
  }

  let status = record.result()
  if !status.is_cache_servable() {
    self.record_audit(
      AuditOnlyNonServable,
      cache_key,
      obligation,
      writer_id,
      status.as_str() + ":" + record.evidence_id(),
    )
    return Ok(RecordedAuditOnlyNonServable(cache_key~, status~))
  }

  self.entries[cache_key] = { writer_id, writer_sig, record }
  self.record_audit(
    Stored,
    cache_key,
    obligation,
    writer_id,
    status.as_str() + ":" + record.evidence_id(),
  )
  Ok(Cached(cache_key))
}

///|
/// Lookup a cache entry with mandatory >=1% deterministic sampled rerun verification
/// and strict defense-in-depth metadata + writer MAC re-verification on read (P0-04, P0-08).
pub fn EvidenceCache::lookup(
  self : EvidenceCache,
  key_input~ : CacheKeyInput,
  rerun_fresh~ : () -> @ev.EvidenceRecord,
) -> Result[LookupOutcome, CacheError] {
  let cache_key = compute_cache_key(key_input)
  let obligation = key_input.obligation
  if self.unavailable {
    return Err(CacheUnavailable("evidence cache backend unavailable"))
  }
  if self.is_quarantined(obligation) {
    self.miss_count = self.miss_count + 1
    self.record_audit(
      LookupBypassedQuarantined,
      cache_key,
      obligation,
      "",
      "flaky quarantined",
    )
    return Ok(BypassedQuarantined(obligation))
  }
  match self.entries.get(cache_key) {
    None => {
      self.miss_count = self.miss_count + 1
      Ok(Miss)
    }
    Some(entry) => {
      // Defense-in-depth: re-verify writer trust, MAC, record integrity, and exact claim/method/spec match!
      match
        self.writers.verify_write(
          entry.writer_id,
          cache_key,
          entry.record.evidence_id(),
          entry.writer_sig,
        ) {
        Err(_) => {
          self.entries.remove(cache_key)
          self.miss_count = self.miss_count + 1
          self.record_audit(
            RejectedUntrustedWriter,
            cache_key,
            obligation,
            entry.writer_id,
            "writer revoked or MAC invalid; evicted on read",
          )
          return Ok(Miss)
        }
        Ok(_) => ()
      }
      if entry.record.verify_integrity() is Err(_) ||
        entry.record.method_name() != key_input.method_name ||
        entry.record.claim().obligation() != key_input.obligation ||
        entry.record.claim().specification_digest() !=
        key_input.specification_digest ||
        entry.record.subject().closure_digest() != key_input.closure_digest ||
        entry.record.toolchain_digest() != key_input.toolchain_digest {
        self.entries.remove(cache_key)
        self.miss_count = self.miss_count + 1
        self.record_audit(
          RejectedMetadataMismatch,
          cache_key,
          obligation,
          entry.writer_id,
          "cached entry metadata mismatch; evicted on read",
        )
        return Ok(Miss)
      }
      let cached_status = entry.record.result()
      if !cached_status.is_cache_servable() {
        self.entries.remove(cache_key)
        self.miss_count = self.miss_count + 1
        self.record_audit(
          LookupRefusedNonServable,
          cache_key,
          obligation,
          entry.writer_id,
          cached_status.as_str(),
        )
        return Ok(BypassedNonServable(cached_status))
      }

      self.hit_count = self.hit_count + 1
      if should_sample_hit(
          self.seed,
          self.hit_count,
          cache_key,
          self.sample_rate_bps,
        ) {
        self.sampled_rerun_count = self.sampled_rerun_count + 1
        let fresh = rerun_fresh()
        let fresh_status = fresh.result()
        if fresh_status != cached_status {
          self.drift_detected_count = self.drift_detected_count + 1
          self.entries.remove(cache_key)
          self.record_audit(
            CacheDriftDetected,
            cache_key,
            obligation,
            entry.writer_id,
            "cached=" +
            cached_status.as_str() +
            ",fresh=" +
            fresh_status.as_str(),
          )
          return Err(
            CacheDriftError(
              cache_key~,
              obligation~,
              cached_status~,
              fresh_status~,
            ),
          )
        }
        self.record_audit(
          SampledHitVerifiedEvent,
          cache_key,
          obligation,
          entry.writer_id,
          cached_status.as_str(),
        )
        return Ok(SampledHitVerified(cached=entry.record, fresh~))
      }
      Ok(Hit(entry.record))
    }
  }
}

///|
/// End-to-end cache-integrated validation helper:
/// - If cache is unavailable (Sec 22): runs `run_fresh()` directly without fabricating verdicts.
/// - On cache hit (or sampled hit verified): emits exact cache-provenance record bound to the
///   original verified evidence/receipt, method, spec, closure, and toolchain (never minting
///   fake fresh execution receipts for skipped commands!).
/// - On miss / bypassed: runs fresh check and stores via trusted writer (audit-only if non-servable/quarantined).
/// - On `CacheDriftError`: propagates error immediately (fails closed!).
pub fn EvidenceCache::lookup_or_run(
  self : EvidenceCache,
  writer_id~ : String,
  writer_secret~ : Bytes,
  key_input~ : CacheKeyInput,
  candidate~ : String,
  definitions~ : Array[String],
  run_fresh~ : () -> @ev.EvidenceRecord,
) -> Result[(LookupOutcome, @ev.EvidenceRecord), CacheError] {
  let cache_key = compute_cache_key(key_input)
  match self.lookup(key_input~, rerun_fresh=run_fresh) {
    Err(CacheUnavailable(msg)) => {
      let fresh = run_fresh()
      self.record_audit(
        CacheUnavailableFallback,
        cache_key,
        key_input.obligation,
        writer_id,
        msg,
      )
      Ok((FreshDueToCacheUnavailable(fresh), fresh))
    }
    Err(e) => Err(e)
    Ok(Hit(cached)) => {
      let scoped = match
        cached.scope_for_cache_reuse(
          candidate,
          definitions,
          cache_key~,
          expected_method=key_input.method_name,
          expected_obligation=key_input.obligation,
          expected_spec_digest=key_input.specification_digest,
          expected_closure_digest=key_input.closure_digest,
          expected_toolchain_digest=key_input.toolchain_digest,
          sampled_verified=false,
        ) {
        Ok(r) => r
        Err(e) => return Err(EvidenceIntegrityError(e))
      }
      Ok((Hit(scoped), scoped))
    }
    Ok(SampledHitVerified(cached~, fresh~)) => {
      let scoped = match
        cached.scope_for_cache_reuse(
          candidate,
          definitions,
          cache_key~,
          expected_method=key_input.method_name,
          expected_obligation=key_input.obligation,
          expected_spec_digest=key_input.specification_digest,
          expected_closure_digest=key_input.closure_digest,
          expected_toolchain_digest=key_input.toolchain_digest,
          sampled_verified=true,
        ) {
        Ok(r) => r
        Err(e) => return Err(EvidenceIntegrityError(e))
      }
      Ok((SampledHitVerified(cached=scoped, fresh~), scoped))
    }
    Ok(outcome) => {
      let fresh = run_fresh()
      let sig = sign_cache_write(
        writer_id,
        writer_secret,
        cache_key,
        fresh.evidence_id(),
      )
      match self.store(writer_id~, writer_sig=sig, cache_key~, record=fresh) {
        Err(CacheUnavailable(_)) =>
          Ok((FreshDueToCacheUnavailable(fresh), fresh))
        Err(e) => Err(e)
        Ok(_) => Ok((outcome, fresh))
      }
    }
  }
}

///|
pub fn EvidenceCache::hits(self : EvidenceCache) -> Int {
  self.hit_count
}

///|
pub fn EvidenceCache::misses(self : EvidenceCache) -> Int {
  self.miss_count
}

///|
pub fn EvidenceCache::sampled_reruns(self : EvidenceCache) -> Int {
  self.sampled_rerun_count
}

///|
pub fn EvidenceCache::drift_count(self : EvidenceCache) -> Int {
  self.drift_detected_count
}

///|
pub fn EvidenceCache::cached_count(self : EvidenceCache) -> Int {
  self.entries.length()
}

///|
pub fn EvidenceCache::audit_log(self : EvidenceCache) -> Array[CacheAuditEvent] {
  let out : Array[CacheAuditEvent] = []
  for item in self.audit {
    out.push(item)
  }
  out
}
