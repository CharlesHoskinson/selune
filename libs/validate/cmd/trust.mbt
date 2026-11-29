///| Supervisor-provisioned trust configuration loader (P0-08 / C02).
/// Fail-closed: never uses source-visible default signing keys or caller-supplied writer IDs.

///|
const MIN_KEY_BYTES : Int = 32

///|
enum TrustError {
  TrustConfigurationError(String)
  UntrustedWriterError(String)
}

///|
fn TrustError::message(self : TrustError) -> String {
  match self {
    TrustConfigurationError(m) => m
    UntrustedWriterError(m) => m
  }
}

///|
struct TrustConfig {
  builder_id : String
  attestation_keyid : String
  attestation_key : Bytes
  trusted_writers : Map[String, Bytes]
}

///|
fn TrustConfig::writer_secret_for(
  self : TrustConfig,
  writer_id : String,
) -> Result[Bytes, TrustError] {
  match self.trusted_writers.get(writer_id) {
    Some(sec) => Ok(sec)
    None =>
      Err(
        UntrustedWriterError(
          "Writer '" +
          writer_id +
          "' is not provisioned in supervisor trusted_writers registry",
        ),
      )
  }
}

///|
fn parse_secret_bytes(raw : String, label : String) -> Result[Bytes, TrustError] {
  let mut text = trim_ws(raw)
  if text.length() == 0 {
    return Err(TrustConfigurationError("Empty secret material for " + label))
  }
  if text.has_prefix("hex:") {
    text = str_slice(text, 4, text.length())
  }
  let key_bytes = match hex_to_bytes(text) {
    Ok(b) => b
    Err(_) =>
      return Err(
        TrustConfigurationError(
          "Secret for " +
          label +
          " must be hex-encoded (>= " +
          MIN_KEY_BYTES.to_string() +
          " bytes)",
        ),
      )
  }
  if key_bytes.length() < MIN_KEY_BYTES {
    return Err(
      TrustConfigurationError(
        "Secret for " +
        label +
        " too short (" +
        key_bytes.length().to_string() +
        " bytes < minimum " +
        MIN_KEY_BYTES.to_string() +
        " bytes)",
      ),
    )
  }
  Ok(key_bytes)
}

///|
fn lookup_env_val(
  env_override : Map[String, String]?,
  key : String,
) -> String? {
  match env_override {
    Some(m) =>
      match m.get(key) {
        Some(v) => if v.length() > 0 { Some(v) } else { None }
        None => None
      }
    None =>
      match host_getenv_opt(key) {
        Some(v) => if v.length() > 0 { Some(v) } else { None }
        None => None
      }
  }
}

///|
fn json_to_string_map(
  obj : Map[String, Json],
  label : String,
) -> Result[Map[String, String], TrustError] {
  let out : Map[String, String] = Map([])
  let mut bad : String? = None
  obj.each(fn(k, v) {
    match v {
      String(s) => out[k] = s
      _ => bad = Some("Non-string value for " + label + "[" + k + "]")
    }
  })
  match bad {
    Some(e) => Err(TrustConfigurationError(e))
    None => Ok(out)
  }
}

///|
fn load_supervisor_trust_config(
  trust_config_path? : String? = None,
  attestation_key_file? : String? = None,
  trusted_writers_file? : String? = None,
  builder_id? : String? = None,
  env_override? : Map[String, String]? = None,
) -> Result[TrustConfig, TrustError] {
  let cfg_path : String? = match trust_config_path {
    Some(p) if p.length() > 0 => Some(p)
    _ => lookup_env_val(env_override, "SELUNE_TRUST_CONFIG")
  }
  let mut raw_att_key : Bytes? = None
  let mut att_keyid : String? = None
  let mut eff_builder_id : String? = match builder_id {
    Some(b) if b.length() > 0 => Some(b)
    _ => lookup_env_val(env_override, "SELUNE_BUILDER_ID")
  }
  let mut raw_writers : Map[String, String]? = None

  match cfg_path {
    Some(p) => {
      if !host_is_file(p) {
        return Err(
          TrustConfigurationError(
            "Supervisor trust config file not found: " + p,
          ),
        )
      }
      let txt = match read_text_file(p) {
        Ok(s) => s
        Err(e) =>
          return Err(
            TrustConfigurationError("Failed to read trust config " + p + ": " + e),
          )
      }
      let parsed = @json.parse(txt) catch {
        e =>
          return Err(
            TrustConfigurationError(
              "Failed to parse trust config " + p + ": " + e.to_string(),
            ),
          )
      }
      let doc = match parsed {
        Object(m) => m
        _ =>
          return Err(
            TrustConfigurationError("Supervisor trust config must be a JSON object"),
          )
      }
      if eff_builder_id is None {
        match doc.get("builder_id") {
          Some(String(s)) => eff_builder_id = Some(s)
          _ => ()
        }
      }
      match doc.get("attestation_keyid") {
        Some(String(s)) => att_keyid = Some(s)
        _ => ()
      }
      match doc.get("attestation_key_hex") {
        Some(String(s)) =>
          match parse_secret_bytes(s, "attestation_key_hex") {
            Ok(b) => raw_att_key = Some(b)
            Err(e) => return Err(e)
          }
        Some(_) =>
          return Err(
            TrustConfigurationError("attestation_key_hex must be a string"),
          )
        None => ()
      }
      match doc.get("trusted_writers") {
        Some(Object(wm)) =>
          match json_to_string_map(wm, "trusted_writers") {
            Ok(w) => raw_writers = Some(w)
            Err(e) => return Err(e)
          }
        Some(_) =>
          return Err(
            TrustConfigurationError(
              "trusted_writers in trust config must be an object",
            ),
          )
        None => ()
      }
    }
    None => ()
  }

  if raw_att_key is None {
    let ak_file : String? = match attestation_key_file {
      Some(p) if p.length() > 0 => Some(p)
      _ => lookup_env_val(env_override, "SELUNE_ATTESTATION_KEY_FILE")
    }
    match ak_file {
      Some(p) => {
        if !host_is_file(p) {
          return Err(
            TrustConfigurationError("Attestation key file not found: " + p),
          )
        }
        let txt = match read_text_file(p) {
          Ok(s) => s
          Err(e) => return Err(TrustConfigurationError(e))
        }
        match parse_secret_bytes(txt, "file:" + p) {
          Ok(b) => raw_att_key = Some(b)
          Err(e) => return Err(e)
        }
      }
      None =>
        match lookup_env_val(env_override, "SELUNE_ATTESTATION_KEY_HEX") {
          Some(h) =>
            match parse_secret_bytes(h, "SELUNE_ATTESTATION_KEY_HEX") {
              Ok(b) => raw_att_key = Some(b)
              Err(e) => return Err(e)
            }
          None => ()
        }
    }
  }

  if raw_writers is None {
    let tw_file : String? = match trusted_writers_file {
      Some(p) if p.length() > 0 => Some(p)
      _ => lookup_env_val(env_override, "SELUNE_TRUSTED_WRITERS_FILE")
    }
    match tw_file {
      Some(p) => {
        if !host_is_file(p) {
          return Err(
            TrustConfigurationError("Trusted writers file not found: " + p),
          )
        }
        let txt = match read_text_file(p) {
          Ok(s) => s
          Err(e) => return Err(TrustConfigurationError(e))
        }
        let parsed = @json.parse(txt) catch {
          e =>
            return Err(
              TrustConfigurationError(
                "Failed to parse trusted writers file: " + e.to_string(),
              ),
            )
        }
        let tw_obj = match parsed {
          Object(m) =>
            match m.get("writers") {
              Some(Object(inner)) => inner
              _ => m
            }
          _ =>
            return Err(
              TrustConfigurationError(
                "Trusted writers file must map writer_id -> hex key",
              ),
            )
        }
        match json_to_string_map(tw_obj, "trusted_writers") {
          Ok(w) => raw_writers = Some(w)
          Err(e) => return Err(e)
        }
      }
      None =>
        match lookup_env_val(env_override, "SELUNE_TRUSTED_WRITERS_JSON") {
          Some(raw_j) => {
            let parsed = @json.parse(raw_j) catch {
              e =>
                return Err(
                  TrustConfigurationError(
                    "Invalid SELUNE_TRUSTED_WRITERS_JSON: " + e.to_string(),
                  ),
                )
            }
            let tw_obj = match parsed {
              Object(m) => m
              _ =>
                return Err(
                  TrustConfigurationError(
                    "SELUNE_TRUSTED_WRITERS_JSON must be an object",
                  ),
                )
            }
            match json_to_string_map(tw_obj, "SELUNE_TRUSTED_WRITERS_JSON") {
              Ok(w) => raw_writers = Some(w)
              Err(e) => return Err(e)
            }
          }
          None => ()
        }
    }
  }

  let final_att_key = match raw_att_key {
    Some(k) => k
    None =>
      return Err(
        TrustConfigurationError(
          "Missing supervisor-provisioned attestation key (set --trust-config / SELUNE_TRUST_CONFIG or SELUNE_ATTESTATION_KEY_FILE)",
        ),
      )
  }
  let final_raw_writers = match raw_writers {
    Some(w) if w.length() > 0 => w
    _ =>
      return Err(
        TrustConfigurationError(
          "Missing supervisor-provisioned trusted_writers registry (fail-closed: never derived from caller writer_id)",
        ),
      )
  }
  let final_builder_id = match eff_builder_id {
    Some(b) => {
      let tb = trim_ws(b)
      if tb.length() == 0 {
        return Err(
          TrustConfigurationError(
            "Missing supervisor-provisioned builder_id (set builder_id or SELUNE_BUILDER_ID)",
          ),
        )
      }
      tb
    }
    None =>
      return Err(
        TrustConfigurationError(
          "Missing supervisor-provisioned builder_id (set builder_id or SELUNE_BUILDER_ID)",
        ),
      )
  }

  let writers_bytes : Map[String, Bytes] = Map([])
  let mut werr : TrustError? = None
  final_raw_writers.each(fn(wid, hex_key) {
    if werr is Some(_) {
      return
    }
    if trim_ws(wid).length() == 0 {
      werr = Some(TrustConfigurationError("Empty writer_id in trusted_writers"))
      return
    }
    match parse_secret_bytes(hex_key, "writer:" + wid) {
      Ok(b) => writers_bytes[wid] = b
      Err(e) => werr = Some(e)
    }
  })
  match werr {
    Some(e) => return Err(e)
    None => ()
  }

  let final_keyid = match att_keyid {
    Some(kid) if trim_ws(kid).length() > 0 => trim_ws(kid)
    _ => {
      let fp_hex = @ev.fixed_bytes_to_hex(@ev.sha256_bytes(final_att_key))
      "hmac-sha256:supervisor:" + str_slice(fp_hex, 0, 16)
    }
  }

  Ok({
    builder_id: final_builder_id,
    attestation_keyid: final_keyid,
    attestation_key: final_att_key,
    trusted_writers: writers_bytes,
  })
}
