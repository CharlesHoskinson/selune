///| SQLite-backed PersistentEvidenceCache directly wired into `hoskinson/agentic_evidence`
/// and `hoskinson/agentic_cache`:
/// - Mandatory supervisor-provisioned trusted_writers (>=32B secrets; NO defaults) (P0-08)
/// - HMAC-SHA256 writer authentication on write & re-verification on read (P0-08)
/// - Optional DSSE attestation verification on store & reuse (P0-04)
/// - Exact metadata match on read (method, specification_digest, obligation, closure, toolchain)
/// - Audit-only exclusion for timeout, tool-error, cancelled, unknown, unsupported
/// - Flaky obligation quarantine & rollback supersession persistence
/// - Mandatory >=1% deterministic seeded sampled rerun verification (fail-closed CacheDriftError)

///|
enum PersistentCacheError {
  TrustConfigFailure(String)
  InvalidConfig(String)
  UntrustedWriter(String)
  CacheIntegrityError(String)
  EvidencePolicyError(String)
  CacheDriftError(
    cache_key~ : String,
    obligation~ : String,
    cached_status~ : @ev.EvidenceStatus,
    fresh_status~ : @ev.EvidenceStatus
  )
  SqliteError(String)
}

///|
fn PersistentCacheError::message(self : PersistentCacheError) -> String {
  match self {
    TrustConfigFailure(m) => "TrustConfigurationError: " + m
    InvalidConfig(m) => "ValueError: " + m
    UntrustedWriter(m) => "UntrustedWriterError: " + m
    CacheIntegrityError(m) => "CacheIntegrityError: " + m
    EvidencePolicyError(m) => "EvidencePolicyError: " + m
    CacheDriftError(cache_key~, obligation~, cached_status~, fresh_status~) =>
      "CacheDriftError: key=" +
      cache_key +
      " obligation=" +
      obligation +
      " cached=" +
      cached_status.as_str() +
      " fresh=" +
      fresh_status.as_str()
    SqliteError(m) => "SqliteError: " + m
  }
}

///|
struct PersistentEvidenceCache {
  db_handle : Int64
  sample_rate_bps : Int
  seed : Int64
  trusted_writers : Map[String, Bytes]
  attestation_verify_key : Bytes?
  mut hit_counter : Int
  mut sampled_reruns : Int
  mut drift_events : Int
}

///|
fn PersistentEvidenceCache::open(
  db_path : String,
  trusted_writers~ : Map[String, Bytes],
  sample_rate_bps? : Int = @cache.MIN_SAMPLE_RATE_BPS,
  seed? : Int64 = 0x5EEDCAFE,
  attestation_verify_key? : Bytes? = None,
) -> Result[PersistentEvidenceCache, PersistentCacheError] {
  if trusted_writers.length() == 0 {
    return Err(
      TrustConfigFailure(
        "PersistentEvidenceCache requires non-empty supervisor-provisioned trusted_writers",
      ),
    )
  }
  let validated : Map[String, Bytes] = Map([])
  let mut werr : PersistentCacheError? = None
  trusted_writers.each(fn(wid, sec) {
    if werr is Some(_) {
      return
    }
    if trim_ws(wid).length() == 0 {
      werr = Some(TrustConfigFailure("Empty writer_id in trusted_writers"))
      return
    }
    if sec.length() < @cache.MIN_WRITER_KEY_BYTES {
      werr = Some(
        TrustConfigFailure(
          "Writer '" +
          wid +
          "' secret must be >= " +
          @cache.MIN_WRITER_KEY_BYTES.to_string() +
          " bytes",
        ),
      )
      return
    }
    validated[wid] = sec
  })
  match werr {
    Some(e) => return Err(e)
    None => ()
  }
  if sample_rate_bps < @cache.MIN_SAMPLE_RATE_BPS ||
    sample_rate_bps > @cache.FULL_SAMPLE_RATE_BPS {
    return Err(
      InvalidConfig(
        "sample_rate_bps must be in [100, 10000] (>=1% mandatory), got " +
        sample_rate_bps.to_string(),
      ),
    )
  }
  match attestation_verify_key {
    Some(k) if k.length() < MIN_KEY_BYTES =>
      return Err(
        TrustConfigFailure(
          "attestation_verify_key must be >= " +
          MIN_KEY_BYTES.to_string() +
          " bytes",
        ),
      )
    _ => ()
  }
  let pb = @utf8.encode(db_path)
  let h = ffi_sqlite_open(pb, pb.length())
  if h == 0L {
    return Err(SqliteError("Failed to open SQLite cache DB: " + db_path))
  }
  Ok({
    db_handle: h,
    sample_rate_bps,
    seed,
    trusted_writers: validated,
    attestation_verify_key,
    hit_counter: 0,
    sampled_reruns: 0,
    drift_events: 0,
  })
}

///|
fn PersistentEvidenceCache::close(self : PersistentEvidenceCache) -> Unit {
  ffi_sqlite_close(self.db_handle)
}

///|
fn PersistentEvidenceCache::audit(
  self : PersistentEvidenceCache,
  event_type : String,
  cache_key? : String? = None,
  obligation? : String? = None,
  status? : String? = None,
  writer_id? : String? = None,
  detail? : String = "",
) -> Unit {
  let empty = @utf8.encode("")
  let ev_b = @utf8.encode(event_type)
  let (has_ck, ck_b) = match cache_key {
    Some(s) => (1, @utf8.encode(s))
    None => (0, empty)
  }
  let (has_ob, ob_b) = match obligation {
    Some(s) => (1, @utf8.encode(s))
    None => (0, empty)
  }
  let (has_st, st_b) = match status {
    Some(s) => (1, @utf8.encode(s))
    None => (0, empty)
  }
  let (has_wid, wid_b) = match writer_id {
    Some(s) => (1, @utf8.encode(s))
    None => (0, empty)
  }
  let det_b = @utf8.encode(detail)
  ignore(
    ffi_sqlite_audit(
      self.db_handle,
      ev_b,
      ev_b.length(),
      has_ck,
      ck_b,
      ck_b.length(),
      has_ob,
      ob_b,
      ob_b.length(),
      has_st,
      st_b,
      st_b.length(),
      has_wid,
      wid_b,
      wid_b.length(),
      det_b,
      det_b.length(),
      ffi_unix_time_f64(),
    ),
  )
}

///|
fn PersistentEvidenceCache::quarantine_obligation(
  self : PersistentEvidenceCache,
  obligation : String,
  reason : String,
) -> Unit {
  let ob_b = @utf8.encode(obligation)
  let rs_b = @utf8.encode(reason)
  ignore(
    ffi_sqlite_quarantine(
      self.db_handle,
      ob_b,
      ob_b.length(),
      rs_b,
      rs_b.length(),
      ffi_unix_time_f64(),
    ),
  )
  self.audit("quarantine", obligation=Some(obligation), detail=reason)
}

///|
fn PersistentEvidenceCache::is_quarantined(
  self : PersistentEvidenceCache,
  obligation : String,
) -> Bool {
  let ob_b = @utf8.encode(obligation)
  ffi_sqlite_is_quarantined(self.db_handle, ob_b, ob_b.length()) != 0
}

///|
fn PersistentEvidenceCache::supersede(
  self : PersistentEvidenceCache,
  target_evidence_id : String,
  superseded_by : String,
  reason : String,
) -> Unit {
  let t_b = @utf8.encode(target_evidence_id)
  let b_b = @utf8.encode(superseded_by)
  let r_b = @utf8.encode(reason)
  ignore(
    ffi_sqlite_supersede(
      self.db_handle,
      t_b,
      t_b.length(),
      b_b,
      b_b.length(),
      r_b,
      r_b.length(),
      ffi_unix_time_f64(),
    ),
  )
  self.audit(
    "supersede",
    detail=target_evidence_id + "->" + superseded_by + ":" + reason,
  )
}

///|
fn PersistentEvidenceCache::is_superseded(
  self : PersistentEvidenceCache,
  target_evidence_id : String,
) -> Bool {
  let t_b = @utf8.encode(target_evidence_id)
  ffi_sqlite_is_superseded(self.db_handle, t_b, t_b.length()) != 0
}

///|
fn PersistentEvidenceCache::delete_entry(
  self : PersistentEvidenceCache,
  cache_key : String,
) -> Unit {
  let ck_b = @utf8.encode(cache_key)
  ignore(ffi_sqlite_delete_entry(self.db_handle, ck_b, ck_b.length()))
}

///|
fn PersistentEvidenceCache::verify_writer_sig(
  self : PersistentEvidenceCache,
  writer_id : String,
  cache_key : String,
  evidence_id : String,
  writer_sig : String,
) -> Bool {
  match self.trusted_writers.get(writer_id) {
    None => false
    Some(secret) => {
      let expected = @cache.sign_cache_write(
        writer_id,
        secret,
        cache_key,
        evidence_id,
      )
      @ev.constant_time_eq_bytes(
        @utf8.encode(expected),
        @utf8.encode(writer_sig),
      )
    }
  }
}

///|
fn PersistentEvidenceCache::store(
  self : PersistentEvidenceCache,
  writer_id : String,
  writer_sig : String,
  cache_key : String,
  record : @ev.EvidenceRecord,
  attestation? : @ev.DsseEnvelope? = None,
) -> Result[String, PersistentCacheError] {
  match validate_evidence_record_strict(record) {
    Err(e) => return Err(EvidencePolicyError(e))
    Ok(_) => ()
  }
  let obligation = record.claim().obligation()
  let method_name = record.method_name()
  let spec_digest = record.claim().specification_digest()
  let status = record.result()
  let status_str = status.as_str()

  if !self.trusted_writers.contains(writer_id) {
    self.audit(
      "reject_untrusted_writer",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
      detail="not in trusted registry",
    )
    return Err(
      UntrustedWriter("Untrusted cache writer rejected: '" + writer_id + "'"),
    )
  }
  if !self.verify_writer_sig(
      writer_id,
      cache_key,
      record.evidence_id(),
      writer_sig,
    ) {
    self.audit(
      "reject_invalid_writer_sig",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
      detail="HMAC verification failed",
    )
    return Err(
      UntrustedWriter(
        "Invalid writer HMAC signature for '" + writer_id + "'",
      ),
    )
  }

  match (attestation, self.attestation_verify_key) {
    (Some(att), Some(vkey)) =>
      match verify_intoto_slsa_envelope(att, vkey) {
        Err(e) => return Err(CacheIntegrityError(e))
        Ok(att_rec) =>
          if att_rec.evidence_id() != record.evidence_id() {
            return Err(
              CacheIntegrityError(
                "Attestation evidence_id does not match record being stored",
              ),
            )
          }
      }
    _ => ()
  }

  if self.is_quarantined(obligation) {
    self.audit(
      "audit_only_quarantined",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
      detail="flaky quarantined",
    )
    return Ok("audit_only_quarantined")
  }

  if !status.is_cache_servable() {
    self.audit(
      "audit_only_non_servable",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
      detail="status=" + status_str,
    )
    return Ok("audit_only_non_servable")
  }

  let ck_b = @utf8.encode(cache_key)
  let ob_b = @utf8.encode(obligation)
  let meth_b = @utf8.encode(method_name)
  let spec_b = @utf8.encode(spec_digest)
  let st_b = @utf8.encode(status_str)
  let wid_b = @utf8.encode(writer_id)
  let wsig_b = @utf8.encode(writer_sig)
  let rec_b = @utf8.encode(record.to_canonical_json())
  let (has_att, att_b) = match attestation {
    Some(att) => (1, @utf8.encode(att.to_canonical_json()))
    None => (0, @utf8.encode(""))
  }
  let rc = ffi_sqlite_store_entry(
    self.db_handle,
    ck_b,
    ck_b.length(),
    ob_b,
    ob_b.length(),
    meth_b,
    meth_b.length(),
    spec_b,
    spec_b.length(),
    st_b,
    st_b.length(),
    wid_b,
    wid_b.length(),
    wsig_b,
    wsig_b.length(),
    rec_b,
    rec_b.length(),
    has_att,
    att_b,
    att_b.length(),
    ffi_unix_time_f64(),
  )
  if rc != 0 {
    return Err(SqliteError("Failed to insert cache entry"))
  }
  self.audit(
    "store",
    cache_key=Some(cache_key),
    obligation=Some(obligation),
    status=Some(status_str),
    writer_id=Some(writer_id),
    detail=record.evidence_id(),
  )
  Ok("cached")
}

///|
fn read_sqlite_row_col(row_handle : Int64, col : Int) -> String? {
  let len = ffi_sqlite_row_col_len(row_handle, col)
  if len < 0 {
    return None
  }
  if len == 0 {
    return Some("")
  }
  let buf = FixedArray::make(len, b'\x00')
  let n = ffi_sqlite_row_col_copy(row_handle, col, buf, len)
  Some(decode_buf_utf8(buf, n))
}

///|
fn PersistentEvidenceCache::lookup(
  self : PersistentEvidenceCache,
  cache_key : String,
  obligation : String,
  rerun_fn : () -> Result[@ev.EvidenceRecord, String],
  expected_method~ : String,
  expected_spec_digest~ : String,
  expected_closure_digest~ : String,
  expected_toolchain_digest~ : String,
) -> Result[(String, @ev.EvidenceRecord?), PersistentCacheError] {
  if self.is_quarantined(obligation) {
    self.audit(
      "lookup_bypass_quarantined",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
    )
    return Ok(("bypassed_quarantined", None))
  }

  let ck_b = @utf8.encode(cache_key)
  let row_h = ffi_sqlite_get_entry(self.db_handle, ck_b, ck_b.length())
  if row_h == 0L {
    return Ok(("miss", None))
  }
  let status_str = read_sqlite_row_col(row_h, 0).unwrap_or("")
  let writer_id = read_sqlite_row_col(row_h, 1).unwrap_or("")
  let writer_sig = read_sqlite_row_col(row_h, 2).unwrap_or("")
  let record_json = read_sqlite_row_col(row_h, 3).unwrap_or("")
  let att_json_opt = read_sqlite_row_col(row_h, 4)
  ffi_sqlite_row_free(row_h)

  let cached_record = match parse_and_validate_evidence_json(record_json) {
    Ok(r) => r
    Err(e) => {
      self.delete_entry(cache_key)
      self.audit(
        "evict_corrupt_record",
        cache_key=Some(cache_key),
        obligation=Some(obligation),
        status=Some(status_str),
        writer_id=Some(writer_id),
        detail=e,
      )
      return Ok(("miss", None))
    }
  }

  if !self.verify_writer_sig(
      writer_id,
      cache_key,
      cached_record.evidence_id(),
      writer_sig,
    ) {
    self.delete_entry(cache_key)
    self.audit(
      "evict_untrusted_on_read",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
    )
    return Ok(("miss", None))
  }

  match self.attestation_verify_key {
    Some(vkey) =>
      match att_json_opt {
        None => {
          self.delete_entry(cache_key)
          self.audit(
            "evict_missing_attestation",
            cache_key=Some(cache_key),
            obligation=Some(obligation),
            status=Some(status_str),
            writer_id=Some(writer_id),
          )
          return Ok(("miss", None))
        }
        Some(att_json) =>
          match parse_dsse_envelope_json(att_json) {
            Err(e) => {
              self.delete_entry(cache_key)
              self.audit(
                "evict_invalid_attestation",
                cache_key=Some(cache_key),
                obligation=Some(obligation),
                status=Some(status_str),
                writer_id=Some(writer_id),
                detail=e,
              )
              return Ok(("miss", None))
            }
            Ok(env) =>
              match verify_intoto_slsa_envelope(env, vkey) {
                Err(e) => {
                  self.delete_entry(cache_key)
                  self.audit(
                    "evict_invalid_attestation",
                    cache_key=Some(cache_key),
                    obligation=Some(obligation),
                    status=Some(status_str),
                    writer_id=Some(writer_id),
                    detail=e,
                  )
                  return Ok(("miss", None))
                }
                Ok(att_rec) =>
                  if att_rec.evidence_id() != cached_record.evidence_id() {
                    self.delete_entry(cache_key)
                    self.audit(
                      "evict_invalid_attestation",
                      cache_key=Some(cache_key),
                      obligation=Some(obligation),
                      status=Some(status_str),
                      writer_id=Some(writer_id),
                      detail="attestation evidence_id mismatch",
                    )
                    return Ok(("miss", None))
                  }
              }
          }
      }
    None => ()
  }

  // Defense-in-depth metadata agreement check (P0-04 / C03)
  if cached_record.method_name() != expected_method ||
    cached_record.claim().obligation() != obligation ||
    cached_record.claim().specification_digest() != expected_spec_digest ||
    cached_record.subject().closure_digest() != expected_closure_digest ||
    cached_record.toolchain_digest() != expected_toolchain_digest {
    self.delete_entry(cache_key)
    self.audit(
      "evict_metadata_mismatch",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
    )
    return Ok(("miss", None))
  }

  let row_status_servable = match @ev.EvidenceStatus::parse(status_str) {
    Ok(st) => st.is_cache_servable()
    Err(_) => false
  }
  if !row_status_servable || !cached_record.result().is_cache_servable() {
    self.delete_entry(cache_key)
    self.audit(
      "lookup_refuse_non_servable",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
    )
    return Ok(("bypassed_non_servable", None))
  }

  self.hit_counter = self.hit_counter + 1
  if @cache.should_sample_hit(
      self.seed,
      self.hit_counter,
      cache_key,
      self.sample_rate_bps,
    ) {
    self.sampled_reruns = self.sampled_reruns + 1
    let fresh_record = match rerun_fn() {
      Ok(r) => r
      Err(e) => return Err(EvidencePolicyError("Sampled rerun failed: " + e))
    }
    let fresh_status = fresh_record.result()
    if fresh_status != cached_record.result() {
      self.drift_events = self.drift_events + 1
      self.delete_entry(cache_key)
      self.audit(
        "cache_drift_detected",
        cache_key=Some(cache_key),
        obligation=Some(obligation),
        status=Some(fresh_status.as_str()),
        writer_id=Some(writer_id),
        detail="cached=" +
        cached_record.result().as_str() +
        " fresh=" +
        fresh_status.as_str(),
      )
      return Err(
        CacheDriftError(
          cache_key~,
          obligation~,
          cached_status=cached_record.result(),
          fresh_status~,
        ),
      )
    }
    self.audit(
      "sampled_hit_verified",
      cache_key=Some(cache_key),
      obligation=Some(obligation),
      status=Some(status_str),
      writer_id=Some(writer_id),
    )
    return Ok(("sampled_hit_verified", Some(cached_record)))
  }

  Ok(("hit", Some(cached_record)))
}
