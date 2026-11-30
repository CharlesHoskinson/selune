///|
/// Monotonic Revocation Journal, Protected External High-Water Witness,
/// Rollback Detection, Local Immediate Revocation, and Freshness Guard (`DMT-014`, `DMT-015`).

///|
pub const DEFAULT_MAX_REVOCATION_SYNC_AGE_S : Int64 = 3600L

///|
pub const REVOCATION_GENESIS_PREV_HEX : String = "0000000000000000000000000000000000000000000000000000000000000000"

///|
/// Protected high-water record persisted OUTSIDE any restorable tenant snapshot.
#derive(Eq, Debug)
pub(all) struct ProtectedHighWater {
  instance_id : Bytes // 16 bytes
  mut control_epoch : Int64
  mut revocation_epoch : Int64
  mut trust_epoch : Int64
  mut high_water_utc_s : Int64
  issuer_sequences : Map[String, Int64]
}

///|
pub fn ProtectedHighWater::new(
  instance_id : Bytes,
  now_utc_s : Int64,
) -> ProtectedHighWater {
  {
    instance_id,
    control_epoch: 0L,
    revocation_epoch: 0L,
    trust_epoch: 1L,
    high_water_utc_s: now_utc_s,
    issuer_sequences: {},
  }
}

///|
fn sort_strings(xs : Array[String]) -> Array[String] {
  let out : Array[String] = []
  for x in xs {
    out.push(x)
  }
  let n = out.length()
  for i = 0; i < n; i = i + 1 {
    for j = i + 1; j < n; j = j + 1 {
      if out[j] < out[i] {
        let tmp = out[i]
        out[i] = out[j]
        out[j] = tmp
      }
    }
  }
  out
}

///|
pub fn ProtectedHighWater::encode_cbor(
  self : ProtectedHighWater,
) -> Result[Bytes, ServiceDenial] {
  let keys : Array[String] = []
  self.issuer_sequences.each(fn(k, _) { keys.push(k) })
  let sorted_keys = sort_strings(keys)
  let pairs : Array[CborValue] = []
  for k in sorted_keys {
    match self.issuer_sequences.get(k) {
      Some(seq) =>
        pairs.push(CborValue::CArray([CborValue::CText(k), CborValue::CInt(seq)]))
      None => ()
    }
  }
  let arr = CborValue::CArray([
    CborValue::CInt(1L),
    CborValue::CBytes(self.instance_id),
    CborValue::CInt(self.control_epoch),
    CborValue::CInt(self.revocation_epoch),
    CborValue::CInt(self.trust_epoch),
    CborValue::CInt(self.high_water_utc_s),
    CborValue::CArray(pairs),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_ENCODE_FAILED",
          e,
        ),
      )
  }
}

///|
pub fn decode_protected_high_water(
  raw : Bytes,
) -> Result[ProtectedHighWater, ServiceDenial] {
  let cbor = match cbor_decode_canonical_exact(raw, 65536) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_CORRUPT",
          e,
        ),
      )
  }
  let items = match cbor {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_CORRUPT",
          "high-water record must be array",
        ),
      )
  }
  if items.length() != 7 {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "HIGHWATER_CORRUPT",
        "high-water record wrong field count",
      ),
    )
  }
  match items[0] {
    CInt(1L) => ()
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_CORRUPT",
          "unsupported high-water version",
        ),
      )
  }
  let instance_id = match items[1] {
    CBytes(b) =>
      if b.length() == 16 {
        b
      } else {
        return Err(
          make_denial(
            @contracts.DenialCode::RuntimeUnavailable,
            "HIGHWATER_CORRUPT",
            "invalid instance_id in high-water",
          ),
        )
      }
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_CORRUPT",
          "high-water instance_id not bytes",
        ),
      )
  }
  let (control_epoch, revocation_epoch, trust_epoch, high_water_utc_s) = match
    (items[2], items[3], items[4], items[5]) {
    (CInt(ce), CInt(re), CInt(te), CInt(hw)) => (ce, re, te, hw)
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_CORRUPT",
          "high-water epoch fields invalid",
        ),
      )
  }
  let issuer_sequences : Map[String, Int64] = Map([])
  match items[6] {
    CArray(pairs) =>
      for pair in pairs {
        match pair {
          CArray(kv) =>
            if kv.length() == 2 {
              match (kv[0], kv[1]) {
                (CText(iss), CInt(seq)) => issuer_sequences.set(iss, seq)
                _ =>
                  return Err(
                    make_denial(
                      @contracts.DenialCode::RuntimeUnavailable,
                      "HIGHWATER_CORRUPT",
                      "invalid issuer high-water entry",
                    ),
                  )
              }
            } else {
              return Err(
                make_denial(
                  @contracts.DenialCode::RuntimeUnavailable,
                  "HIGHWATER_CORRUPT",
                  "invalid issuer high-water tuple",
                ),
              )
            }
          _ =>
            return Err(
              make_denial(
                @contracts.DenialCode::RuntimeUnavailable,
                "HIGHWATER_CORRUPT",
                "issuer high-water entry not array",
              ),
            )
        }
      }
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_CORRUPT",
          "issuer high-water table not array",
        ),
      )
  }
  Ok({
    instance_id,
    control_epoch,
    revocation_epoch,
    trust_epoch,
    high_water_utc_s,
    issuer_sequences,
  })
}

///|
pub fn save_protected_high_water(
  path : String,
  hw : ProtectedHighWater,
) -> Result[Unit, ServiceDenial] {
  let encoded = match hw.encode_cbor() {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match fs_atomic_write(path, encoded, 0o600) {
    Ok(_) => Ok(())
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_PERSIST_FAILED",
          e,
        ),
      )
  }
}

///|
pub fn load_protected_high_water(
  path : String,
) -> Result[ProtectedHighWater?, ServiceDenial] {
  if !fs_exists(path) {
    return Ok(None)
  }
  let raw = match fs_read_file(path, 65536) {
    Ok(b) => b
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "HIGHWATER_READ_FAILED",
          e,
        ),
      )
  }
  match decode_protected_high_water(raw) {
    Ok(hw) => Ok(Some(hw))
    Err(e) => Err(e)
  }
}

///|
/// Canonical persistent key for a monotonic revocation denial entry.
pub fn revocation_entry_key(kind : Int, target_hex : String) -> String {
  kind.to_string() + ":" + target_hex
}

///|
/// Validate that revocation batch entries are strictly sorted and unique by canonical encoding.
pub fn validate_revocation_entries_canonical(
  entries : Array[RevocationEntry],
) -> Result[Unit, ServiceDenial] {
  let mut prev_key = ""
  for i = 0; i < entries.length(); i = i + 1 {
    let e = entries[i]
    if e.kind == REVOKE_KIND_SESSION || e.kind == REVOKE_KIND_GRANT {
      if e.target_id.length() != 16 {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_REVOKE_TARGET_LEN",
            "session/grant revocation ID must be 16 bytes",
          ),
        )
      }
    } else if e.kind == REVOKE_KIND_TENANT_CA_VERSION {
      if e.target_id.length() != 32 {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_REVOKE_TARGET_LEN",
            "tenant CA revocation ID must be 32-byte DER SHA-256",
          ),
        )
      }
    } else if e.kind == REVOKE_KIND_CERT {
      if e.target_id.length() == 0 || e.target_id.length() > 160 {
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_REVOKE_TARGET_LEN",
            "certificate revocation ID invalid length",
          ),
        )
      }
    } else {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_REVOKE_KIND",
          "unknown revocation entry kind",
        ),
      )
    }
    let cur_key = revocation_entry_key(e.kind, bytes_to_hex(e.target_id))
    if i > 0 && cur_key <= prev_key {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "REVOCATION_ENTRIES_UNSORTED_OR_DUP",
          "revocation batch entries must be strictly sorted and unique",
        ),
      )
    }
    prev_key = cur_key
  }
  Ok(())
}

///|
/// Per-issuer revocation stream state.
#derive(Eq, Debug)
pub(all) struct IssuerRevocationCursor {
  issuer_sha256_hex : String
  last_sequence : Int64
  last_batch_sha256_hex : String
  next_update_utc_s : Int64
  last_sync_utc_s : Int64
}

///|
/// Outcome of importing a signed revocation batch (`DMT-015`).
#derive(Eq, Debug)
pub(all) enum RevocationImportOutcome {
  Applied(Int64, Int) // (new_sequence, newly_added_denials)
  DuplicateReceipt(Int64) // exact idempotent replay of current sequence
}

///|
/// Compare SQLite control state epochs and issuer sequences against the external
/// protected high-water witness. Any regression fails closed (`DMT-015`).
pub fn check_high_water_rollback(
  db_control_epoch : Int64,
  db_revocation_epoch : Int64,
  db_trust_epoch : Int64,
  db_high_water_utc_s : Int64,
  db_issuer_seqs : Map[String, Int64],
  witness : ProtectedHighWater,
  now_utc_s : Int64,
) -> Result[Unit, ServiceDenial] {
  if db_control_epoch < witness.control_epoch {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CONTROL_EPOCH_ROLLBACK",
        "control epoch lower than protected high-water witness",
      ),
    )
  }
  if db_revocation_epoch < witness.revocation_epoch {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "REVOCATION_EPOCH_ROLLBACK",
        "revocation epoch lower than protected high-water witness",
      ),
    )
  }
  if db_trust_epoch < witness.trust_epoch {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "TRUST_EPOCH_ROLLBACK",
        "trust epoch lower than protected high-water witness",
      ),
    )
  }
  if db_high_water_utc_s < witness.high_water_utc_s ||
    now_utc_s < witness.high_water_utc_s {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "CLOCK_ROLLBACK_DETECTED",
        "trusted UTC clock regressed below protected high-water mark",
      ),
    )
  }
  let mut rollback_issuer : String? = None
  witness.issuer_sequences.each(fn(iss, w_seq) {
    let db_seq = match db_issuer_seqs.get(iss) {
      Some(s) => s
      None => 0L
    }
    if db_seq < w_seq {
      rollback_issuer = Some(iss)
    }
  })
  match rollback_issuer {
    Some(_) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "ISSUER_REVOCATION_ROLLBACK",
          "issuer revocation sequence regressed below protected high-water mark",
        ),
      )
    None => Ok(())
  }
}

///|
/// Enforce revocation view freshness strictly for the issuers in ONE certificate chain (`RB-11`).
/// Prevents one tenant's short `next_update_utc_s` from causing cross-tenant DoS on unrelated tenants.
/// Expiring a view fails closed (`RuntimeUnavailable`, exit 1) while NEVER clearing known denials.
pub fn check_issuer_chain_freshness(
  chain_issuers : Array[String],
  cursors : Map[String, IssuerRevocationCursor],
  now_utc_s : Int64,
  max_sync_age_s : Int64,
) -> Result[Unit, ServiceDenial] {
  for iss in chain_issuers {
    match cursors.get(iss) {
      Some(cur) => {
        if cur.next_update_utc_s > 0L && now_utc_s > cur.next_update_utc_s {
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "REVOCATION_VIEW_STALE",
              "issuer revocation view exceeded signed next_update_utc_s",
            ),
          )
        }
        if cur.last_sync_utc_s > 0L &&
          now_utc_s - cur.last_sync_utc_s > max_sync_age_s {
          return Err(
            make_denial(
              @contracts.DenialCode::RuntimeUnavailable,
              "REVOCATION_VIEW_STALE",
              "issuer revocation view exceeded configured maximum sync age",
            ),
          )
        }
      }
      None => ()
    }
  }
  Ok(())
}

///|
/// Enforce revocation view freshness (`next_update_utc_s` and `max_sync_age_s`).
/// Expiring a view fails closed (`RuntimeUnavailable`, exit 1) while NEVER clearing known denials.
pub fn check_revocation_view_freshness(
  cursors : Map[String, IssuerRevocationCursor],
  now_utc_s : Int64,
  max_sync_age_s : Int64,
) -> Result[Unit, ServiceDenial] {
  let mut stale_reason : String? = None
  cursors.each(fn(_iss, cur) {
    if cur.next_update_utc_s > 0L && now_utc_s > cur.next_update_utc_s {
      stale_reason = Some("revocation view exceeded signed next_update_utc_s")
    }
    if cur.last_sync_utc_s > 0L && now_utc_s - cur.last_sync_utc_s > max_sync_age_s {
      stale_reason = Some("revocation view exceeded configured maximum sync age")
    }
  })
  match stale_reason {
    Some(msg) =>
      Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "REVOCATION_VIEW_STALE",
          msg,
        ),
      )
    None => Ok(())
  }
}
