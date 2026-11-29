///|
pub const IN_TOTO_STATEMENT_V1 : String = "https://in-toto.io/Statement/v1"

///|
pub const SLSA_PROVENANCE_V1 : String = "https://slsa.dev/provenance/v1"

///|
pub const DSSE_PAYLOAD_TYPE_IN_TOTO : String = "application/vnd.in-toto+json"

///|
#derive(Eq, Debug)
pub(all) struct DsseSignature {
  keyid : String
  sig : String
}

///|
#derive(Eq, Debug)
pub(all) struct DsseEnvelope {
  payload_type : String
  payload : String
  signatures : Array[DsseSignature]
}

///|
/// DSSE Pre-Authentication Encoding (PAE):
/// "DSSEv1 " + len(payloadType) + " " + payloadType + " " + len(payload) + " " + payload
pub fn dsse_pae(payload_type : String, payload_bytes : Bytes) -> Bytes {
  let pt_bytes = @utf8.encode(payload_type)
  let prefix = @utf8.encode(
    "DSSEv1 " +
    pt_bytes.length().to_string() +
    " " +
    payload_type +
    " " +
    payload_bytes.length().to_string() +
    " ",
  )
  let total = prefix.length() + payload_bytes.length()
  let out : FixedArray[Byte] = FixedArray::make(total, b'\x00')
  for i = 0; i < prefix.length(); i = i + 1 {
    out[i] = prefix[i]
  }
  for i = 0; i < payload_bytes.length(); i = i + 1 {
    out[prefix.length() + i] = payload_bytes[i]
  }
  fixed_to_bytes(out)
}

///|
/// Build canonical in-toto Statement v1 + SLSA Provenance v1.0 JSON wrapping an EvidenceRecord.
/// Byte-for-byte identical to Python sandbox_runner.sign_intoto_slsa_envelope statement payload!
pub fn build_intoto_slsa_statement_json(
  record : EvidenceRecord,
  flags : Array[String],
  builder_id? : String = "https://moonbit.agentic/bwrap-sandbox/v1",
) -> String {
  let ev_hex = extract_sha256_hex(record.evidence_id())
  let tc_hex = extract_sha256_hex(record.toolchain_digest())
  let cl_hex = extract_sha256_hex(record.subject().closure_digest())

  // Top-level keys in alphabetical order: _type, predicate, predicateType, subject
  let buf = StringBuilder()
  buf.write_string("{\"_type\":")
  buf.write_string(json_string(IN_TOTO_STATEMENT_V1))
  // predicate keys alphabetical: buildDefinition, evidence, runDetails
  buf.write_string(",\"predicate\":{\"buildDefinition\":{")
  // buildDefinition keys alphabetical: buildType, externalParameters, internalParameters, resolvedDependencies
  buf.write_string("\"buildType\":\"https://moonbit.agentic/validate/v1\"")
  buf.write_string(",\"externalParameters\":{")
  // candidate, definitions, limits, method, obligation, specification_digest
  buf.write_string("\"candidate\":")
  buf.write_string(json_string(record.subject().candidate()))
  buf.write_string(",\"definitions\":")
  buf.write_string(json_string_array(record.subject().definitions()))
  buf.write_string(",\"limits\":")
  buf.write_string(record.limits().to_canonical_json())
  buf.write_string(",\"method\":")
  buf.write_string(json_string(record.method_name()))
  buf.write_string(",\"obligation\":")
  buf.write_string(json_string(record.claim().obligation()))
  buf.write_string(",\"specification_digest\":")
  buf.write_string(json_string(record.claim().specification_digest()))
  buf.write_string("},\"internalParameters\":{")
  // closure_digest, flags, toolchain_digest
  buf.write_string("\"closure_digest\":")
  buf.write_string(json_string(record.subject().closure_digest()))
  buf.write_string(",\"flags\":")
  buf.write_string(json_string_array(flags))
  buf.write_string(",\"toolchain_digest\":")
  buf.write_string(json_string(record.toolchain_digest()))
  buf.write_string("},\"resolvedDependencies\":[")
  // Each dependency keys alphabetical: digest, uri
  buf.write_string("{\"digest\":{\"sha256\":")
  buf.write_string(json_string(tc_hex))
  buf.write_string("},\"uri\":\"moonbit:toolchain\"},")
  buf.write_string("{\"digest\":{\"sha256\":")
  buf.write_string(json_string(cl_hex))
  buf.write_string("},\"uri\":\"moonbit:closure\"}]}")
  // evidence
  buf.write_string(",\"evidence\":")
  buf.write_string(record.to_canonical_json())
  // runDetails keys alphabetical: builder, metadata
  buf.write_string(",\"runDetails\":{\"builder\":{\"id\":")
  buf.write_string(json_string(builder_id))
  buf.write_string("},\"metadata\":{\"invocationId\":")
  buf.write_string(json_string(record.evidence_id()))
  buf.write_string(",\"receiptDigest\":")
  buf.write_string(json_string(record.receipt_digest()))
  buf.write_string("}}}")
  // predicateType & subject
  buf.write_string(",\"predicateType\":")
  buf.write_string(json_string(SLSA_PROVENANCE_V1))
  buf.write_string(",\"subject\":[{\"digest\":{\"sha256\":")
  buf.write_string(json_string(ev_hex))
  buf.write_string("},\"name\":")
  buf.write_string(json_string(record.subject().candidate()))
  buf.write_string("}]}")
  buf.to_string()
}

///|
/// Sign an EvidenceRecord into a DSSE in-toto/SLSA Provenance v1.0 envelope using HMAC-SHA256.
pub fn sign_intoto_slsa(
  record : EvidenceRecord,
  signing_key : Bytes,
  keyid : String,
  flags : Array[String],
  builder_id? : String = "https://moonbit.agentic/bwrap-sandbox/v1",
) -> DsseEnvelope {
  let statement_json = build_intoto_slsa_statement_json(
    record,
    flags,
    builder_id~,
  )
  let payload_bytes = @utf8.encode(statement_json)
  let pae = dsse_pae(DSSE_PAYLOAD_TYPE_IN_TOTO, payload_bytes)
  let sig_bytes = hmac_sha256_bytes(signing_key, pae)
  {
    payload_type: DSSE_PAYLOAD_TYPE_IN_TOTO,
    payload: base64_encode(payload_bytes),
    signatures: [{ keyid, sig: base64_encode(sig_bytes) }],
  }
}

///|
/// Verify a DSSE envelope signature using constant-time HMAC-SHA256 over PAE.
/// Returns the verified UTF-8 statement JSON on success, or AttestationError on failure.
pub fn verify_intoto_slsa(
  envelope : DsseEnvelope,
  signing_key : Bytes,
) -> Result[String, EvidenceError] {
  if envelope.payload_type != DSSE_PAYLOAD_TYPE_IN_TOTO {
    return Err(
      AttestationError("unexpected payloadType: " + envelope.payload_type),
    )
  }
  if envelope.signatures.length() == 0 {
    return Err(AttestationError("envelope has no signatures"))
  }
  let payload_bytes = match base64_decode(envelope.payload) {
    Ok(b) => b
    Err(e) => return Err(AttestationError("invalid payload base64: " + e))
  }
  let pae = dsse_pae(envelope.payload_type, payload_bytes)
  let expected_sig = hmac_sha256_bytes(signing_key, pae)
  let mut matched = false
  for entry in envelope.signatures {
    match base64_decode(entry.sig) {
      Ok(raw) =>
        if constant_time_eq_bytes(raw, expected_sig) {
          matched = true
          break
        }
      Err(_) => continue
    }
  }
  if !matched {
    return Err(AttestationError("DSSE signature verification failed"))
  }
  // Decode ASCII/UTF-8 JSON payload
  let decoded = @utf8.decode(payload_bytes) catch {
    _ => return Err(AttestationError("payload is not valid UTF-8"))
  }
  Ok(decoded)
}

///|
/// Canonical JSON serialization of a DSSE envelope.
pub fn DsseEnvelope::to_canonical_json(self : DsseEnvelope) -> String {
  // Alphabetical keys: payload, payloadType, signatures
  let buf = StringBuilder()
  buf.write_string("{\"payload\":")
  buf.write_string(json_string(self.payload))
  buf.write_string(",\"payloadType\":")
  buf.write_string(json_string(self.payload_type))
  buf.write_string(",\"signatures\":[")
  for i = 0; i < self.signatures.length(); i = i + 1 {
    if i > 0 {
      buf.write_char(',')
    }
    let s = self.signatures[i]
    buf.write_string("{\"keyid\":")
    buf.write_string(json_string(s.keyid))
    buf.write_string(",\"sig\":")
    buf.write_string(json_string(s.sig))
    buf.write_char('}')
  }
  buf.write_string("]}")
  buf.to_string()
}
