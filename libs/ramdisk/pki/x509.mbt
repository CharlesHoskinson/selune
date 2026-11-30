///|
/// Strict Dreamscape X.509 v3 certificate encoder, strict bounded DER parser,
/// RFC 8410 Ed25519 interoperability parser, read-only JSON inspector,
/// and pinned certificate chain / role / Name Constraints / attenuation validator (`DMT-004`, `DMT-005`).

///|
/// Build canonical RFC 8410 Ed25519 SubjectPublicKeyInfo DER (44 bytes).
pub fn build_ed25519_spki_der(public_key : Bytes) -> Result[Bytes, PkiError] {
  match ed25519_validate_public_key(public_key) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let oid = match der_oid(OID_ED25519) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let alg_id = der_sequence([oid])
  let pk_bits = der_bit_string(public_key, unused_bits=0)
  Ok(der_sequence([alg_id, pk_bits]))
}

///|
/// Parse and strictly validate RFC 8410 Ed25519 AlgorithmIdentifier (no parameters allowed).
fn parse_ed25519_alg_id(reader : DerReader) -> Result[Bytes, PkiError] {
  let (alg_r, elem) = match reader.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let oid_elem = match alg_r.read_expected(TAG_OID) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let oid = match parse_der_oid(oid_elem.value) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if oid != OID_ED25519 {
    return Err(
      PkiError::DerMalformed("signature/key algorithm must be Ed25519 (1.3.101.112)"),
    )
  }
  // RFC 8410 Section 3: algorithm parameters MUST be absent (even NULL is rejected!).
  if !alg_r.is_eof() {
    return Err(
      PkiError::DerNonCanonical("Ed25519 AlgorithmIdentifier must omit parameters"),
    )
  }
  Ok(elem.raw)
}

///|
/// Parse strict RFC 8410 Ed25519 SubjectPublicKeyInfo DER and return the validated 32-byte public key.
pub fn parse_ed25519_spki_der(spki_der : Bytes) -> Result[Bytes, PkiError] {
  let r = match DerReader::new(spki_der) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let (spki_r, _) = match r.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  match parse_ed25519_alg_id(spki_r) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let bits_elem = match spki_r.read_expected(TAG_BIT_STRING) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match spki_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (unused, pk) = match parse_der_bit_string(bits_elem.value) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if unused != 0 || pk.length() != 32 {
    return Err(
      PkiError::DerMalformed("Ed25519 SPKI BIT STRING must have 0 unused bits and 32 octets"),
    )
  }
  match ed25519_validate_public_key(pk) {
    Err(e) => return Err(e)
    Ok(_) => Ok(pk)
  }
}

///|
/// Parsed generic RFC 8410 Ed25519 X.509 v3 certificate (for independent OpenSSL/RFC 8410 interop tests).
#derive(Eq, Debug)
pub(all) struct ParsedGenericEd25519Cert {
  serial_magnitude : Bytes
  tbs_der : Bytes
  spki_der : Bytes
  public_key : Bytes
  not_before_s : Int64
  not_after_s : Int64
  signature : Bytes
}

///|
/// Parse any strict DER RFC 8410 Ed25519 X.509 v3 certificate without Dreamscape-specific extensions.
/// Verifies strict DER, inner/outer Ed25519 OID with absent params, SPKI, times, and signature shape.
pub fn parse_generic_ed25519_cert(
  der : Bytes,
) -> Result[ParsedGenericEd25519Cert, PkiError] {
  if der.length() > MAX_CERT_DER_BYTES {
    return Err(PkiError::SizeLimitExceeded("certificate DER exceeds 4608 bytes"))
  }
  let top = match DerReader::new(der) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let (cert_r, _) = match top.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match top.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (tbs_r, tbs_elem) = match cert_r.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tbs_elem.raw.length() > MAX_TBS_DER_BYTES {
    return Err(PkiError::SizeLimitExceeded("TBS DER exceeds 4096 bytes"))
  }
  let outer_alg = match parse_ed25519_alg_id(cert_r) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let sig_elem = match cert_r.read_expected(TAG_BIT_STRING) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match cert_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (sig_unused, signature) = match parse_der_bit_string(sig_elem.value) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if sig_unused != 0 || signature.length() != 64 {
    return Err(
      PkiError::DerMalformed("Ed25519 signature BIT STRING must have 0 unused bits and 64 octets"),
    )
  }
  // TBS version [0] EXPLICIT INTEGER 2
  let (ver_r, _) = match tbs_r.enter(TAG_CTX_EXPLICIT_0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ver_int = match ver_r.read_expected(TAG_INTEGER) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match ver_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ver_val = match parse_der_nonneg_int64(ver_int.value) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if ver_val != 2L {
    return Err(PkiError::DerMalformed("X.509 version must be v3 (2)"))
  }
  let ser_elem = match tbs_r.read_expected(TAG_INTEGER) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let serial_magnitude = match parse_der_positive_integer_magnitude(ser_elem.value) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let inner_alg = match parse_ed25519_alg_id(tbs_r) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !ct_bytes_eq(inner_alg, outer_alg) {
    return Err(
      PkiError::DerNonCanonical("inner and outer signatureAlgorithm mismatch"),
    )
  }
  // issuer Name
  match tbs_r.read_expected(TAG_SEQUENCE) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // validity SEQUENCE { notBefore, notAfter }
  let (val_r, _) = match tbs_r.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let nb_elem = match val_r.read_tlv() {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let na_elem = match val_r.read_tlv() {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match val_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let not_before_s = match parse_der_x509_time(nb_elem) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let not_after_s = match parse_der_x509_time(na_elem) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  if not_before_s >= not_after_s {
    return Err(PkiError::DerMalformed("certificate notBefore >= notAfter"))
  }
  // subject Name
  match tbs_r.read_expected(TAG_SEQUENCE) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  // SPKI
  let spki_elem = match tbs_r.read_expected(TAG_SEQUENCE) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let public_key = match parse_ed25519_spki_der(spki_elem.raw) {
    Ok(pk) => pk
    Err(e) => return Err(e)
  }
  Ok({
    serial_magnitude,
    tbs_der: tbs_elem.raw,
    spki_der: spki_elem.raw,
    public_key,
    not_before_s,
    not_after_s,
    signature,
  })
}

///|
/// Verify a generic RFC 8410 Ed25519 certificate's signature against `issuer_public_key`.
pub fn verify_generic_ed25519_cert_sig(
  cert : ParsedGenericEd25519Cert,
  issuer_public_key : Bytes,
) -> Result[Unit, PkiError] {
  ed25519_verify_strict(issuer_public_key, cert.tbs_der, cert.signature)
}

///|
/// Build exact Dreamscape single-RDN Name DER: `SEQUENCE { SET { SEQUENCE { OID CN, UTF8String cn } } }`.
pub fn build_single_cn_dn(cn : String) -> Result[Bytes, PkiError] {
  let cn_oid = match der_oid(OID_COMMON_NAME) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let atv = der_sequence([cn_oid, der_utf8_string(cn)])
  let rdn = der_set([atv])
  Ok(der_sequence([rdn]))
}

///|
/// Parse exact Dreamscape single-RDN Name DER returning the UTF8String CN value.
fn parse_single_cn_dn(elem : DerElement) -> Result[String, PkiError] {
  let name_r = match DerReader::new(elem.value) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let (rdn_r, _) = match name_r.enter(TAG_SET) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match name_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (atv_r, _) = match rdn_r.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match rdn_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let oid_e = match atv_r.read_expected(TAG_OID) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let oid = match parse_der_oid(oid_e.value) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  if oid != OID_COMMON_NAME {
    return Err(PkiError::DerMalformed("DN attribute must be CN (2.5.4.3)"))
  }
  let val_e = match atv_r.read_expected(TAG_UTF8_STRING) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match atv_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  parse_der_utf8_string(val_e.value)
}

///|
/// Certificate generation template for Dreamscape X.509 v3 issuance.
#derive(Eq, Debug)
pub(all) struct CertTemplate {
  serial : Bytes // 16-byte positive nonzero serial
  subject_id : Bytes // 16-byte random ID (for Session, MUST equal capabilities.session_id)
  issuer_cn : String // parent's exact CN (for Master self-signed, equals subject CN)
  issuer_ski : Bytes // 32-byte parent SKI (for Master self-signed, equals SHA-256(spki_der))
  subject_public_key : Bytes // 32-byte Ed25519 public key
  not_before_s : Int64
  not_after_s : Int64
  capabilities : CapPayload
  permitted_uri_hosts : Array[String] // required on Team & Tenant CAs, empty on Master & leaves
}

///|
fn build_extension_der(
  oid : String,
  critical : Bool,
  extn_value : Bytes,
) -> Result[Bytes, PkiError] {
  let oid_der = match der_oid(oid) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let parts : Array[Bytes] = [oid_der]
  if critical {
    parts.push(der_boolean(true))
  }
  // In DER, default FALSE for critical MUST be omitted (X.690 Section 11.5).
  parts.push(der_octet_string(extn_value))
  Ok(der_sequence(parts))
}

///|
/// Build strict canonical Dreamscape X.509 v3 `TBSCertificate` DER bytes.
pub fn build_dreamscape_tbs(tpl : CertTemplate) -> Result[Bytes, PkiError] {
  match validate_cap_payload(tpl.capabilities) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  if tpl.serial.length() != 16 {
    return Err(PkiError::InvalidInput("Dreamscape serial must be 16 bytes"))
  }
  if tpl.subject_id.length() != 16 {
    return Err(PkiError::InvalidInput("subject_id must be 16 bytes"))
  }
  if tpl.issuer_ski.length() != 32 {
    return Err(PkiError::InvalidInput("issuer_ski must be 32 bytes"))
  }
  if tpl.not_before_s >= tpl.not_after_s {
    return Err(PkiError::InvalidInput("not_before_s must be < not_after_s"))
  }
  let lifetime = tpl.not_after_s - tpl.not_before_s
  let role = tpl.capabilities.role
  if lifetime > role.max_lifetime_s() {
    return Err(
      PkiError::AttenuationViolation("certificate lifetime exceeds role ceiling"),
    )
  }
  match (role, tpl.capabilities.session_id) {
    (PkiRole::Session, Some(sid)) =>
      if !ct_bytes_eq(sid, tpl.subject_id) {
        return Err(
          PkiError::InvalidInput(
            "Session leaf subject_id must match capabilities session_id",
          ),
        )
      }
    _ => ()
  }

  let id_hex = bytes_to_hex(tpl.subject_id)
  let inst_hex = bytes_to_hex(tpl.capabilities.instance_id)
  let subject_cn = format_subject_cn(role, id_hex)

  let ver_der = der_tlv(TAG_CTX_EXPLICIT_0, der_nonneg_int64(2L))
  let ser_der = match der_positive_integer_bytes(tpl.serial) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let alg_oid = match der_oid(OID_ED25519) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let alg_der = der_sequence([alg_oid])
  let issuer_der = match build_single_cn_dn(tpl.issuer_cn) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let nb_der = match der_x509_time(tpl.not_before_s) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let na_der = match der_x509_time(tpl.not_after_s) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let validity_der = der_sequence([nb_der, na_der])
  let subject_der = match build_single_cn_dn(subject_cn) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let spki_der = match build_ed25519_spki_der(tpl.subject_public_key) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let ski_bytes = sha256(spki_der)

  let exts : Array[Bytes] = []
  // 1. Critical Basic Constraints
  let bc_val = match role.expected_path_len() {
    Some(plen) => der_sequence([der_boolean(true), der_nonneg_int64(plen.to_int64())])
    None => der_sequence([]) // CA=FALSE omitted per DER default!
  }
  match build_extension_der(OID_BASIC_CONSTRAINTS, true, bc_val) {
    Ok(b) => exts.push(b)
    Err(e) => return Err(e)
  }
  // 2. Critical Key Usage
  let ku_mask = if role.is_ca() { KU_CA_MASK } else { KU_DIGITAL_SIGNATURE }
  let ku_val = match der_key_usage_bit_string(ku_mask) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match build_extension_der(OID_KEY_USAGE, true, ku_val) {
    Ok(b) => exts.push(b)
    Err(e) => return Err(e)
  }
  // 3. Critical Name Constraints (Team & Tenant CAs ONLY)
  match role {
    PkiRole::Team | PkiRole::Tenant => {
      if tpl.permitted_uri_hosts.length() == 0 {
        return Err(
          PkiError::InvalidInput("Team/Tenant CA requires permitted_uri_hosts"),
        )
      }
      if role == PkiRole::Tenant {
        if tpl.permitted_uri_hosts.length() != 1 {
          return Err(
            PkiError::InvalidInput("Tenant CA must have exact 1 permitted URI host"),
          )
        }
        let expected_host = format_uri_host(inst_hex, tpl.capabilities.tenant)
        if tpl.permitted_uri_hosts[0] != expected_host {
          return Err(
            PkiError::NameConstraintViolation(
              "Tenant CA Name Constraint must match tenant URI host",
            ),
          )
        }
      }
      let subtrees : Array[Bytes] = []
      for i = 0; i < tpl.permitted_uri_hosts.length(); i = i + 1 {
        let host = tpl.permitted_uri_hosts[i]
        for j = 0; j < i; j = j + 1 {
          if tpl.permitted_uri_hosts[j] == host {
            return Err(
              PkiError::InvalidInput("duplicate host in Name Constraints"),
            )
          }
        }
        let gn = match der_ia5_implicit(TAG_CTX_PRIMITIVE_6, host) {
          Ok(b) => b
          Err(e) => return Err(e)
        }
        subtrees.push(der_sequence([gn]))
      }
      let nc_val = der_sequence([der_tlv(TAG_CTX_CONSTRUCTED_0, concat_bytes(subtrees))])
      match build_extension_der(OID_NAME_CONSTRAINTS, true, nc_val) {
        Ok(b) => exts.push(b)
        Err(e) => return Err(e)
      }
    }
    _ =>
      if tpl.permitted_uri_hosts.length() != 0 {
        return Err(
          PkiError::InvalidInput("Name Constraints only permitted on Team/Tenant CAs"),
        )
      }
  }
  // 4. Critical EKU (Session & Approval leaves ONLY)
  match role {
    PkiRole::Session => {
      let eku_oid = match der_oid(OID_EKU_SESSION) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      match build_extension_der(OID_EKU, true, der_sequence([eku_oid])) {
        Ok(b) => exts.push(b)
        Err(e) => return Err(e)
      }
    }
    PkiRole::Approval => {
      let eku_oid = match der_oid(OID_EKU_APPROVAL) {
        Ok(b) => b
        Err(e) => return Err(e)
      }
      match build_extension_der(OID_EKU, true, der_sequence([eku_oid])) {
        Ok(b) => exts.push(b)
        Err(e) => return Err(e)
      }
    }
    _ => ()
  }
  // 5. Critical Dreamscape Capabilities (extnValue = DER OCTET STRING wrapping canonical CBOR)
  let cap_cbor = match encode_cap_payload_cbor(tpl.capabilities) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match
    build_extension_der(
      OID_DREAMSCAPE_CAPABILITIES,
      true,
      der_octet_string(cap_cbor),
    ) {
    Ok(b) => exts.push(b)
    Err(e) => return Err(e)
  }
  // 6. Non-critical SKI = OCTET STRING(SHA-256(spki_der))
  match build_extension_der(OID_SKI, false, der_octet_string(ski_bytes)) {
    Ok(b) => exts.push(b)
    Err(e) => return Err(e)
  }
  // 7. Non-critical AKI = SEQUENCE { [0] IMPLICIT issuer_ski }
  let aki_val = der_sequence([der_tlv(TAG_CTX_PRIMITIVE_0, tpl.issuer_ski)])
  match build_extension_der(OID_AKI, false, aki_val) {
    Ok(b) => exts.push(b)
    Err(e) => return Err(e)
  }
  // 8. Non-critical SAN = SEQUENCE { [6] IMPLICIT dreamscape://... }
  let san_uri = format_dreamscape_uri(
    inst_hex,
    tpl.capabilities.tenant,
    role,
    id_hex,
  )
  let san_gn = match der_ia5_implicit(TAG_CTX_PRIMITIVE_6, san_uri) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  match build_extension_der(OID_SAN, false, der_sequence([san_gn])) {
    Ok(b) => exts.push(b)
    Err(e) => return Err(e)
  }

  let exts_seq = der_tlv(TAG_CTX_EXPLICIT_3, der_sequence(exts))
  let tbs = der_sequence([
    ver_der, ser_der, alg_der, issuer_der, validity_der, subject_der, spki_der,
    exts_seq,
  ])
  if tbs.length() > MAX_TBS_DER_BYTES {
    return Err(PkiError::SizeLimitExceeded("assembled TBS DER exceeds 4096 bytes"))
  }
  Ok(tbs)
}

///|
/// Assemble complete signed X.509 v3 DER certificate from `tbs_der` and 64-byte Ed25519 signature.
pub fn assemble_dreamscape_cert(
  tbs_der : Bytes,
  signature : Bytes,
) -> Result[Bytes, PkiError] {
  if tbs_der.length() > MAX_TBS_DER_BYTES {
    return Err(PkiError::SizeLimitExceeded("TBS DER exceeds 4096 bytes"))
  }
  if signature.length() != 64 {
    return Err(PkiError::SignatureInvalid("Ed25519 signature must be 64 bytes"))
  }
  let alg_oid = match der_oid(OID_ED25519) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let alg_der = der_sequence([alg_oid])
  let sig_bits = der_bit_string(signature, unused_bits=0)
  let cert = der_sequence([tbs_der, alg_der, sig_bits])
  if cert.length() > MAX_CERT_DER_BYTES {
    return Err(PkiError::SizeLimitExceeded("certificate DER exceeds 4608 bytes"))
  }
  Ok(cert)
}

///|
/// Parsed and profile-validated Dreamscape X.509 v3 certificate.
#derive(Eq, Debug)
pub(all) struct ParsedDreamscapeCert {
  raw_der : Bytes
  der_sha256_hex : String
  tbs_der : Bytes
  serial_magnitude : Bytes
  issuer_cn : String
  subject_cn : String
  subject_id_hex : String
  not_before_s : Int64
  not_after_s : Int64
  spki_der : Bytes
  public_key : Bytes
  signature : Bytes
  is_ca : Bool
  path_len : Int?
  key_usage : Int
  ski : Bytes
  aki : Bytes
  san_uri : String
  san_host : String
  permitted_uri_hosts : Array[String]
  eku_oid : String?
  capabilities : CapPayload
}

///|
/// Strictly parse and profile-validate a Dreamscape X.509 v3 certificate DER (`DMT-004`).
/// Note: Cryptographic signature verification against the issuer is performed in `verify_certificate_chain`.
pub fn parse_dreamscape_cert(
  der : Bytes,
) -> Result[ParsedDreamscapeCert, PkiError] {
  if der.length() > MAX_CERT_DER_BYTES {
    return Err(PkiError::SizeLimitExceeded("certificate DER exceeds 4608 bytes"))
  }
  let top = match DerReader::new(der) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let (cert_r, _) = match top.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match top.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (tbs_r, tbs_elem) = match cert_r.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if tbs_elem.raw.length() > MAX_TBS_DER_BYTES {
    return Err(PkiError::SizeLimitExceeded("TBS DER exceeds 4096 bytes"))
  }
  let outer_alg = match parse_ed25519_alg_id(cert_r) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let sig_elem = match cert_r.read_expected(TAG_BIT_STRING) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match cert_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (sig_unused, signature) = match parse_der_bit_string(sig_elem.value) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if sig_unused != 0 || signature.length() != 64 {
    return Err(
      PkiError::DerMalformed("signature BIT STRING must have 0 unused bits and 64 bytes"),
    )
  }

  // TBS fields
  let (ver_r, _) = match tbs_r.enter(TAG_CTX_EXPLICIT_0) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let ver_int = match ver_r.read_expected(TAG_INTEGER) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match ver_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let ver_val = match parse_der_nonneg_int64(ver_int.value) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  if ver_val != 2L {
    return Err(PkiError::DerMalformed("certificate must be X.509 v3"))
  }
  let ser_elem = match tbs_r.read_expected(TAG_INTEGER) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let serial_magnitude = match parse_der_positive_integer_magnitude(ser_elem.value) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if serial_magnitude.length() > 16 {
    return Err(PkiError::DerMalformed("serial exceeds 16 octets"))
  }
  let inner_alg = match parse_ed25519_alg_id(tbs_r) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  if !ct_bytes_eq(inner_alg, outer_alg) {
    return Err(
      PkiError::DerNonCanonical("inner and outer signature algorithms mismatch"),
    )
  }
  let issuer_elem = match tbs_r.read_expected(TAG_SEQUENCE) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let issuer_cn = match parse_single_cn_dn(issuer_elem) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let (val_r, _) = match tbs_r.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let nb_elem = match val_r.read_tlv() {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let na_elem = match val_r.read_tlv() {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  match val_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let not_before_s = match parse_der_x509_time(nb_elem) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let not_after_s = match parse_der_x509_time(na_elem) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  if not_before_s >= not_after_s {
    return Err(PkiError::DerMalformed("notBefore >= notAfter"))
  }
  let subject_elem = match tbs_r.read_expected(TAG_SEQUENCE) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let subject_cn = match parse_single_cn_dn(subject_elem) {
    Ok(s) => s
    Err(e) => return Err(e)
  }
  let spki_elem = match tbs_r.read_expected(TAG_SEQUENCE) {
    Ok(e) => e
    Err(e) => return Err(e)
  }
  let public_key = match parse_ed25519_spki_der(spki_elem.raw) {
    Ok(pk) => pk
    Err(e) => return Err(e)
  }
  let computed_ski = sha256(spki_elem.raw)

  // Reject issuerUniqueID / subjectUniqueID; next MUST be [3] EXPLICIT extensions.
  let (exts_wrap_r, _) = match tbs_r.enter(TAG_CTX_EXPLICIT_3) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match tbs_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let (exts_r, _) = match exts_wrap_r.enter(TAG_SEQUENCE) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  match exts_wrap_r.expect_eof() {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let seen_oids : Array[String] = []
  let mut bc_seen : (Bool, Int?)? = None
  let mut ku_seen : Int? = None
  let mut ski_seen : Bytes? = None
  let mut aki_seen : Bytes? = None
  let mut san_seen : String? = None
  let mut nc_seen : Array[String]? = None
  let mut eku_seen : String? = None
  let mut cap_seen : CapPayload? = None

  while !exts_r.is_eof() {
    let (ext_r, _) = match exts_r.enter(TAG_SEQUENCE) {
      Ok(v) => v
      Err(e) => return Err(e)
    }
    let oid_e = match ext_r.read_expected(TAG_OID) {
      Ok(e) => e
      Err(e) => return Err(e)
    }
    let oid = match parse_der_oid(oid_e.value) {
      Ok(s) => s
      Err(e) => return Err(e)
    }
    // Reject ANY duplicate extension OID!
    for prev in seen_oids {
      if prev == oid {
        return Err(
          PkiError::DuplicateExtension("duplicate X.509 extension OID: " + oid),
        )
      }
    }
    seen_oids.push(oid)

    let mut is_critical = false
    match ext_r.peek_tag() {
      Some(t) =>
        if t == TAG_BOOLEAN {
          let b_e = match ext_r.read_expected(TAG_BOOLEAN) {
            Ok(e) => e
            Err(e) => return Err(e)
          }
          let bv = match parse_der_boolean(b_e.value) {
            Ok(v) => v
            Err(e) => return Err(e)
          }
          if !bv {
            return Err(
              PkiError::DerNonCanonical(
                "DEFAULT FALSE critical boolean must be omitted in DER",
              ),
            )
          }
          is_critical = true
        }
      None => return Err(PkiError::DerMalformed("truncated X.509 extension"))
    }
    let val_oct = match ext_r.read_expected(TAG_OCTET_STRING) {
      Ok(e) => e
      Err(e) => return Err(e)
    }
    match ext_r.expect_eof() {
      Err(e) => return Err(e)
      Ok(_) => ()
    }

    if oid == OID_BASIC_CONSTRAINTS {
      if !is_critical {
        return Err(PkiError::DerMalformed("Basic Constraints must be critical"))
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let (bc_r, _) = match r0.enter(TAG_SEQUENCE) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let mut ca_flag = false
      let mut plen : Int? = None
      match bc_r.peek_tag() {
        Some(t) =>
          if t == TAG_BOOLEAN {
            let b_e = match bc_r.read_expected(TAG_BOOLEAN) {
              Ok(e) => e
              Err(e) => return Err(e)
            }
            let bv = match parse_der_boolean(b_e.value) {
              Ok(v) => v
              Err(e) => return Err(e)
            }
            if !bv {
              return Err(
                PkiError::DerNonCanonical("BasicConstraints cA=FALSE must be omitted in DER"),
              )
            }
            ca_flag = true
          }
        None => ()
      }
      if !bc_r.is_eof() {
        if !ca_flag {
          return Err(
            PkiError::DerMalformed("pathLenConstraint forbidden when cA=FALSE"),
          )
        }
        let pl_e = match bc_r.read_expected(TAG_INTEGER) {
          Ok(e) => e
          Err(e) => return Err(e)
        }
        let pl_v = match parse_der_nonneg_int64(pl_e.value) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        if pl_v > 2L {
          return Err(PkiError::ExcessPathLen("pathLenConstraint exceeds maximum 2"))
        }
        plen = Some(pl_v.to_int())
      }
      match bc_r.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      bc_seen = Some((ca_flag, plen))
    } else if oid == OID_KEY_USAGE {
      if !is_critical {
        return Err(PkiError::DerMalformed("Key Usage must be critical"))
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let bs = match r0.read_expected(TAG_BIT_STRING) {
        Ok(e) => e
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let km = match parse_der_key_usage(bs.value) {
        Ok(m) => m
        Err(e) => return Err(e)
      }
      ku_seen = Some(km)
    } else if oid == OID_SKI {
      if is_critical {
        return Err(PkiError::DerMalformed("SKI must be non-critical"))
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let oct = match r0.read_expected(TAG_OCTET_STRING) {
        Ok(e) => e
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      if oct.value.length() != 32 {
        return Err(PkiError::DerMalformed("SKI must be 32-byte SHA-256(SPKI DER)"))
      }
      ski_seen = Some(oct.value)
    } else if oid == OID_AKI {
      if is_critical {
        return Err(PkiError::DerMalformed("AKI must be non-critical"))
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let (aki_r, _) = match r0.enter(TAG_SEQUENCE) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let ki = match aki_r.read_expected(TAG_CTX_PRIMITIVE_0) {
        Ok(e) => e
        Err(e) => return Err(e)
      }
      match aki_r.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      if ki.value.length() != 32 {
        return Err(PkiError::DerMalformed("AKI keyIdentifier must be 32 bytes"))
      }
      aki_seen = Some(ki.value)
    } else if oid == OID_SAN {
      if is_critical {
        return Err(PkiError::DerMalformed("SAN must be non-critical"))
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let (san_r, _) = match r0.enter(TAG_SEQUENCE) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let gn = match san_r.read_expected(TAG_CTX_PRIMITIVE_6) {
        Ok(e) => e
        Err(e) => return Err(e)
      }
      // Require EXACT one URI SAN!
      match san_r.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let uri_s = match parse_der_ia5_string(gn.value) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      san_seen = Some(uri_s)
    } else if oid == OID_NAME_CONSTRAINTS {
      if !is_critical {
        return Err(PkiError::DerMalformed("Name Constraints must be critical"))
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let (nc_r, _) = match r0.enter(TAG_SEQUENCE) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let (perm_r, _) = match nc_r.enter(TAG_CTX_CONSTRUCTED_0) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match nc_r.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let hosts : Array[String] = []
      while !perm_r.is_eof() {
        let (st_r, _) = match perm_r.enter(TAG_SEQUENCE) {
          Ok(v) => v
          Err(e) => return Err(e)
        }
        let gn = match st_r.read_expected(TAG_CTX_PRIMITIVE_6) {
          Ok(e) => e
          Err(e) => return Err(e)
        }
        match st_r.expect_eof() {
          Err(e) => return Err(e)
          Ok(_) => ()
        }
        let h = match parse_der_ia5_string(gn.value) {
          Ok(s) => s
          Err(e) => return Err(e)
        }
        for prev_h in hosts {
          if prev_h == h {
            return Err(
              PkiError::NameConstraintViolation(
                "duplicate host in Name Constraints",
              ),
            )
          }
        }
        hosts.push(h)
      }
      if hosts.length() == 0 {
        return Err(
          PkiError::NameConstraintViolation("empty permittedSubtrees in Name Constraints"),
        )
      }
      nc_seen = Some(hosts)
    } else if oid == OID_EKU {
      if !is_critical {
        return Err(PkiError::WrongEku("leaf Extended Key Usage must be critical"))
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let (eku_r, _) = match r0.enter(TAG_SEQUENCE) {
        Ok(v) => v
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let eku_e = match eku_r.read_expected(TAG_OID) {
        Ok(e) => e
        Err(e) => return Err(e)
      }
      // Require exact ONE EKU OID!
      match eku_r.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let eku_s = match parse_der_oid(eku_e.value) {
        Ok(s) => s
        Err(e) => return Err(e)
      }
      eku_seen = Some(eku_s)
    } else if oid == OID_DREAMSCAPE_CAPABILITIES {
      if !is_critical {
        return Err(
          PkiError::DerMalformed("Dreamscape capabilities extension must be critical"),
        )
      }
      let r0 = match DerReader::new(val_oct.value) {
        Ok(r) => r
        Err(e) => return Err(e)
      }
      let inner_oct = match r0.read_expected(TAG_OCTET_STRING) {
        Ok(e) => e
        Err(e) => return Err(e)
      }
      match r0.expect_eof() {
        Err(e) => return Err(e)
        Ok(_) => ()
      }
      let cap = match decode_cap_payload_cbor(inner_oct.value) {
        Ok(c) => c
        Err(e) => return Err(e)
      }
      cap_seen = Some(cap)
    } else if is_critical {
      return Err(
        PkiError::UnknownCriticalExtension("unknown critical extension OID: " + oid),
      )
    } else {
      return Err(
        PkiError::DerMalformed("extension OID outside Dreamscape profile: " + oid),
      )
    }
  }

  // Enforce mandatory extensions and profile invariants!
  let (is_ca, path_len) = match bc_seen {
    Some(v) => v
    None => return Err(PkiError::DerMalformed("missing Basic Constraints"))
  }
  let key_usage = match ku_seen {
    Some(v) => v
    None => return Err(PkiError::DerMalformed("missing Key Usage"))
  }
  let ski = match ski_seen {
    Some(v) => v
    None => return Err(PkiError::DerMalformed("missing SKI"))
  }
  if !ct_bytes_eq(ski, computed_ski) {
    return Err(PkiError::DerMalformed("SKI does not equal SHA-256(SPKI DER)"))
  }
  let aki = match aki_seen {
    Some(v) => v
    None => return Err(PkiError::DerMalformed("missing AKI"))
  }
  let san_uri = match san_seen {
    Some(v) => v
    None => return Err(PkiError::DerMalformed("missing URI SAN"))
  }
  let capabilities = match cap_seen {
    Some(v) => v
    None => return Err(PkiError::DerMalformed("missing Dreamscape capabilities"))
  }
  let role = capabilities.role

  // Check lifetime ceiling.
  if not_after_s - not_before_s > role.max_lifetime_s() {
    return Err(
      PkiError::AttenuationViolation("certificate lifetime exceeds role limit"),
    )
  }
  // Check BasicConstraints & pathLen exact match for role.
  if is_ca != role.is_ca() {
    return Err(PkiError::InvalidRoleOrder("BasicConstraints cA mismatches role"))
  }
  match (role.expected_path_len(), path_len) {
    (Some(exp), Some(got)) =>
      if got > exp {
        return Err(PkiError::ExcessPathLen("pathLenConstraint exceeds role ceiling"))
      } else if got != exp {
        return Err(PkiError::ExcessPathLen("pathLenConstraint mismatches role profile"))
      }
    (Some(_), None) =>
      return Err(PkiError::ExcessPathLen("CA missing required pathLenConstraint"))
    (None, Some(_)) =>
      return Err(PkiError::ExcessPathLen("leaf cannot have pathLenConstraint"))
    (None, None) => ()
  }
  // Check KeyUsage exact match for role.
  let expected_ku = if role.is_ca() { KU_CA_MASK } else { KU_DIGITAL_SIGNATURE }
  if key_usage != expected_ku {
    return Err(PkiError::DerMalformed("KeyUsage does not match role profile"))
  }
  // Check EKU exact match for role.
  match role {
    PkiRole::Session =>
      match eku_seen {
        Some(oid) =>
          if oid != OID_EKU_SESSION {
            return Err(PkiError::WrongEku("Session leaf requires Session EKU"))
          }
        None => return Err(PkiError::WrongEku("Session leaf missing EKU"))
      }
    PkiRole::Approval =>
      match eku_seen {
        Some(oid) =>
          if oid != OID_EKU_APPROVAL {
            return Err(PkiError::WrongEku("Approval leaf requires Approval EKU"))
          }
        None => return Err(PkiError::WrongEku("Approval leaf missing EKU"))
      }
    _ =>
      if eku_seen != None {
        return Err(PkiError::WrongEku("CA certificate must not carry leaf EKU"))
      }
  }
  // Check SAN consistency with Subject DN and capabilities.
  let (san_host, san_tenant, san_inst_hex, san_role_seg, san_id_hex) = match
    parse_dreamscape_uri(san_uri) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let cap_inst_hex = bytes_to_hex(capabilities.instance_id)
  if san_inst_hex != cap_inst_hex {
    return Err(PkiError::DerMalformed("SAN instance-hex mismatches capabilities"))
  }
  if san_tenant != capabilities.tenant {
    return Err(PkiError::DerMalformed("SAN tenant mismatches capabilities"))
  }
  if san_role_seg != role.uri_segment() {
    return Err(PkiError::InvalidRoleOrder("SAN role segment mismatches capabilities"))
  }
  let expected_subject_cn = format_subject_cn(role, san_id_hex)
  if subject_cn != expected_subject_cn {
    return Err(
      PkiError::DerMalformed("subject CN does not match dmt-<role>-<id-hex>"),
    )
  }
  match (role, capabilities.session_id) {
    (PkiRole::Session, Some(sid)) =>
      if bytes_to_hex(sid) != san_id_hex {
        return Err(
          PkiError::DerMalformed("Session leaf SAN id mismatches session_id"),
        )
      }
    _ => ()
  }

  // Check Name Constraints presence & host syntax for Team/Tenant CAs.
  let permitted_uri_hosts : Array[String] = match role {
    PkiRole::Team =>
      match nc_seen {
        Some(hs) => {
          let expected_suffix = "." + cap_inst_hex + ".dreamscape.invalid"
          for h in hs {
            if h.length() <= expected_suffix.length() {
              return Err(
                PkiError::NameConstraintViolation("malformed Team CA permitted host"),
              )
            }
            let pref_len = h.length() - expected_suffix.length()
            for i = 0; i < expected_suffix.length(); i = i + 1 {
              if h[pref_len + i] != expected_suffix[i] {
                return Err(
                  PkiError::NameConstraintViolation(
                    "Team CA Name Constraint host outside instance",
                  ),
                )
              }
            }
            let lbl_sb = StringBuilder()
            for i = 0; i < pref_len; i = i + 1 {
              lbl_sb.write_char(Int::unsafe_to_char(h[i].to_int()))
            }
            if !is_valid_tenant_label(lbl_sb.to_string()) {
              return Err(
                PkiError::NameConstraintViolation(
                  "Team CA Name Constraint host has invalid tenant label",
                ),
              )
            }
          }
          // Every Team CA capability rule tenant must be covered by its permitted URI hosts!
          for r in capabilities.rules {
            match r.tenant {
              Some(rt) => {
                let r_host = format_uri_host(cap_inst_hex, Some(rt))
                if !host_in_list(r_host, hs) {
                  return Err(
                    PkiError::NameConstraintViolation(
                      "Team CA capability rule tenant outside Name Constraints",
                    ),
                  )
                }
              }
              None => ()
            }
          }
          hs
        }
        None =>
          return Err(
            PkiError::NameConstraintViolation("Team CA missing critical Name Constraints"),
          )
      }
    PkiRole::Tenant =>
      match nc_seen {
        Some(hs) => {
          if hs.length() != 1 || hs[0] != san_host {
            return Err(
              PkiError::NameConstraintViolation(
                "Tenant CA Name Constraints must equal exact tenant URI host",
              ),
            )
          }
          hs
        }
        None =>
          return Err(
            PkiError::NameConstraintViolation(
              "Tenant CA missing critical Name Constraints",
            ),
          )
      }
    _ =>
      match nc_seen {
        Some(_) =>
          return Err(
            PkiError::NameConstraintViolation(
              "Name Constraints only permitted on Team/Tenant CAs",
            ),
          )
        None => []
      }
  }

  Ok({
    raw_der: der,
    der_sha256_hex: sha256_hex(der),
    tbs_der: tbs_elem.raw,
    serial_magnitude,
    issuer_cn,
    subject_cn,
    subject_id_hex: san_id_hex,
    not_before_s,
    not_after_s,
    spki_der: spki_elem.raw,
    public_key,
    signature,
    is_ca,
    path_len,
    key_usage,
    ski,
    aki,
    san_uri,
    san_host,
    permitted_uri_hosts,
    eku_oid: eku_seen,
    capabilities,
  })
}

///|
fn json_escape(s : String) -> String {
  let sb = StringBuilder()
  sb.write_char('"')
  for i = 0; i < s.length(); i = i + 1 {
    let c = s[i].to_int()
    if c == 34 {
      sb.write_string("\\\"")
    } else if c == 92 {
      sb.write_string("\\\\")
    } else if c == 10 {
      sb.write_string("\\n")
    } else if c == 13 {
      sb.write_string("\\r")
    } else {
      sb.write_char(Int::unsafe_to_char(c))
    }
  }
  sb.write_char('"')
  sb.to_string()
}

///|
/// Emit read-only JSON inspection view directly from validated DER (`cert inspect --json`).
pub fn cert_inspect_json(der : Bytes) -> Result[String, PkiError] {
  let c = match parse_dreamscape_cert(der) {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sb = StringBuilder()
  sb.write_string("{")
  sb.write_string("\"der_sha256\":")
  sb.write_string(json_escape(c.der_sha256_hex))
  sb.write_string(",\"role\":")
  sb.write_string(json_escape(c.capabilities.role.uri_segment()))
  sb.write_string(",\"subject_cn\":")
  sb.write_string(json_escape(c.subject_cn))
  sb.write_string(",\"issuer_cn\":")
  sb.write_string(json_escape(c.issuer_cn))
  sb.write_string(",\"san_uri\":")
  sb.write_string(json_escape(c.san_uri))
  sb.write_string(",\"serial_hex\":")
  sb.write_string(json_escape(bytes_to_hex(c.serial_magnitude)))
  sb.write_string(",\"ski_hex\":")
  sb.write_string(json_escape(bytes_to_hex(c.ski)))
  sb.write_string(",\"aki_hex\":")
  sb.write_string(json_escape(bytes_to_hex(c.aki)))
  sb.write_string(",\"is_ca\":")
  sb.write_string(if c.is_ca { "true" } else { "false" })
  sb.write_string(",\"path_len\":")
  match c.path_len {
    Some(p) => sb.write_string(p.to_string())
    None => sb.write_string("null")
  }
  sb.write_string(",\"not_before_utc_s\":")
  sb.write_string(c.not_before_s.to_string())
  sb.write_string(",\"not_after_utc_s\":")
  sb.write_string(c.not_after_s.to_string())
  sb.write_string(",\"tenant\":")
  match c.capabilities.tenant {
    Some(t) => sb.write_string(json_escape(t))
    None => sb.write_string("null")
  }
  sb.write_string(",\"namespace\":")
  match c.capabilities.namespace_str {
    Some(ns) => sb.write_string(json_escape(ns))
    None => sb.write_string("null")
  }
  sb.write_string(",\"rule_count\":")
  sb.write_string(c.capabilities.rules.length().to_string())
  sb.write_string("}")
  Ok(sb.to_string())
}

///|
/// Explicitly pinned Master trust anchor record (contains ONLY public certificate DER + metadata).
#derive(Eq, Debug)
pub(all) struct PinnedAnchor {
  anchor_der : Bytes
  der_sha256_hex : String
  instance_id : Bytes
  trust_epoch : Int64
  activate_utc_s : Int64
  retire_utc_s : Int64? // None = active indefinitely until rotated
}

///|
/// Result of a full pinned certificate chain verification (`DMT-004`, `DMT-005`).
#derive(Eq, Debug)
pub(all) struct VerifiedChain {
  leaf : ParsedDreamscapeCert
  chain : Array[ParsedDreamscapeCert] // ordered [target, ..., pinned_master]
  anchor_sha256_hex : String
  trust_epoch : Int64
  effective_not_before_s : Int64
  effective_not_after_s : Int64
  effective_quotas : CapQuotas
}

///|
/// Project a `VerifiedChain` to the frozen `@authority_contracts.CertScope` contract (`RB-04`).
/// Uses `cap_safe_scope_mask` (single-rule or full-namespace intersection; NEVER unions masks
/// across unrelated workspaces). For concrete target projection use `to_contract_scope_for_target`.
pub fn VerifiedChain::to_contract_scope(
  self : VerifiedChain,
  is_coordinator? : Bool = false,
) -> @authority_contracts.CertScope {
  let cap = self.leaf.capabilities
  let tenant_str = match cap.tenant {
    Some(t) => t
    None => ""
  }
  let ns_str = match cap.namespace_str {
    Some(ns) => ns
    None =>
      if tenant_str.length() > 0 {
        @authority_contracts.canonical_tenant_namespace(tenant_str, None)
      } else {
        ""
      }
  }
  let plen = match self.leaf.path_len {
    Some(p) => p
    None => -1
  }
  let inst_hex = bytes_to_hex(cap.instance_id)
  let safe_inst_hex = if inst_hex.length() ==
    @authority_contracts.INSTANCE_ID_HEX_LEN {
    inst_hex
  } else {
    ""
  }
  {
    instance_id_hex: safe_inst_hex,
    tenant_id: tenant_str,
    namespace_prefix: ns_str,
    role: cap.role.to_contract_role(is_coordinator~),
    path_len: plen,
    capability_mask: pki_mask_to_contract_mask(cap_safe_scope_mask(cap)),
    limits: self.effective_quotas.to_tenant_limits(),
    not_before_ms: self.effective_not_before_s * 1000L,
    not_after_ms: self.effective_not_after_s * 1000L,
  }
}

///|
/// Authorize one concrete PKI operation bit on one concrete `(tenant, workspace, kind, resource_id)`
/// across EVERY certificate in the verified chain (`RB-04`).
pub fn VerifiedChain::authorizes_concrete(
  self : VerifiedChain,
  tenant : String,
  workspace : String?,
  kind : ResourceKind,
  resource_id : String?,
  required_bit : UInt64,
) -> Bool {
  if self.chain.length() == 0 {
    return false
  }
  for cert in self.chain {
    if !cap_authorizes_concrete(
      cert.capabilities,
      tenant,
      workspace,
      kind,
      resource_id,
      required_bit,
    ) {
      return false
    }
  }
  true
}

///|
/// Project a `VerifiedChain` to `@authority_contracts.CertScope` for ONE concrete target
/// `(tenant, workspace, kind, resource_id)` using per-rule intersection across the full chain (`RB-04`).
pub fn VerifiedChain::to_contract_scope_for_target(
  self : VerifiedChain,
  tenant : String,
  workspace : String?,
  kind : ResourceKind,
  resource_id? : String? = None,
  is_coordinator? : Bool = false,
) -> @authority_contracts.CertScope {
  let cap = self.leaf.capabilities
  let plen = match self.leaf.path_len {
    Some(p) => p
    None => -1
  }
  let mut eff_pki_mask = VALID_PKI_CAP_MASK
  if self.chain.length() == 0 {
    eff_pki_mask = 0UL
  } else {
    for cert in self.chain {
      let m = cap_effective_mask_for_target(
        cert.capabilities,
        tenant,
        workspace,
        kind,
        resource_id,
      )
      eff_pki_mask = eff_pki_mask & m
    }
  }
  let ns_prefix = @authority_contracts.canonical_tenant_namespace(
    tenant, workspace,
  )
  let inst_hex = bytes_to_hex(cap.instance_id)
  let safe_inst_hex = if inst_hex.length() ==
    @authority_contracts.INSTANCE_ID_HEX_LEN {
    inst_hex
  } else {
    ""
  }
  {
    instance_id_hex: safe_inst_hex,
    tenant_id: tenant,
    namespace_prefix: ns_prefix,
    role: cap.role.to_contract_role(is_coordinator~),
    path_len: plen,
    capability_mask: pki_mask_to_contract_mask(eff_pki_mask),
    limits: self.effective_quotas.to_tenant_limits(),
    not_before_ms: self.effective_not_before_s * 1000L,
    not_after_ms: self.effective_not_after_s * 1000L,
  }
}

///|
fn host_in_list(host : String, allowed : Array[String]) -> Bool {
  for h in allowed {
    if h == host {
      return true
    }
  }
  false
}

///|
/// Validate an explicitly ordered certificate chain `[target, ..., master_root]` against
/// pinned trust anchors, trusted UTC time, clock high-water mark, DER profile, PureEdDSA
/// signatures, allowed role order, path length, Name Constraints, and strict attenuation.
pub fn verify_certificate_chain(
  chain_ders : Array[Bytes],
  pinned_anchors : Array[PinnedAnchor],
  trusted_utc_s : Int64,
  clock_high_water_s : Int64,
  expected_target_role? : PkiRole? = None,
) -> Result[VerifiedChain, PkiError] {
  if trusted_utc_s < clock_high_water_s {
    return Err(
      PkiError::ClockRollback("trusted UTC time regressed below persistent high-water"),
    )
  }
  if chain_ders.length() == 0 || chain_ders.length() > MAX_CERT_CHAIN_LEN {
    return Err(
      PkiError::ExcessPathLen("certificate chain length must be 1..4"),
    )
  }
  // Deduplicate by exact DER bytes!
  for i = 0; i < chain_ders.length(); i = i + 1 {
    for j = 0; j < i; j = j + 1 {
      if ct_bytes_eq(chain_ders[i], chain_ders[j]) {
        return Err(
          PkiError::DerNonCanonical("duplicate certificate DER in chain"),
        )
      }
    }
  }
  // Parse every cert strictly.
  let parsed : Array[ParsedDreamscapeCert] = []
  for der in chain_ders {
    match parse_dreamscape_cert(der) {
      Ok(c) => parsed.push(c)
      Err(e) => return Err(e)
    }
  }
  let target = parsed[0]
  match expected_target_role {
    Some(exp_role) =>
      if target.capabilities.role != exp_role {
        return Err(
          PkiError::InvalidRoleOrder("target certificate role does not match expected role"),
        )
      }
    None => ()
  }
  let root = parsed[parsed.length() - 1]
  if root.capabilities.role != PkiRole::Master {
    return Err(PkiError::InvalidRoleOrder("chain root must have Master role"))
  }

  // Root MUST match an active pinned trust anchor (NEVER trust an unpinned root!).
  let mut matched_anchor : PinnedAnchor? = None
  for anc in pinned_anchors {
    if anc.der_sha256_hex == root.der_sha256_hex &&
      ct_bytes_eq(anc.anchor_der, root.raw_der) {
      let after_activate = trusted_utc_s >= anc.activate_utc_s
      let before_retire = match anc.retire_utc_s {
        Some(ret) => trusted_utc_s < ret
        None => true
      }
      if after_activate && before_retire {
        matched_anchor = Some(anc)
        break
      }
    }
  }
  let active_anchor = match matched_anchor {
    Some(a) => a
    None =>
      return Err(
        PkiError::UnpinnedAnchor(
          "chain root does not match any active pinned trust anchor",
        ),
      )
  }

  // Verify root self-binding and self-signature.
  if root.issuer_cn != root.subject_cn || !ct_bytes_eq(root.aki, root.ski) {
    return Err(PkiError::WrongIssuer("Master anchor must be self-issued"))
  }
  if !(root.not_before_s <= trusted_utc_s && trusted_utc_s < root.not_after_s) {
    return Err(
      PkiError::CertificateExpired("Master anchor outside valid UTC interval"),
    )
  }
  match ed25519_verify_strict(root.public_key, root.tbs_der, root.signature) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }

  let mut eff_nb = root.not_before_s
  let mut eff_na = root.not_after_s
  let mut eff_quotas = root.capabilities.quotas

  // Walk from root down to target: parent = parsed[i], child = parsed[i - 1].
  for i = parsed.length() - 1; i >= 1; i = i - 1 {
    let parent = parsed[i]
    let child = parsed[i - 1]

    // Validity window check: not_before <= trusted_utc < not_after, AND child inside parent!
    if !(child.not_before_s <= trusted_utc_s && trusted_utc_s < child.not_after_s) {
      return Err(
        PkiError::CertificateExpired("certificate outside valid UTC interval"),
      )
    }
    if child.not_before_s < parent.not_before_s ||
      child.not_after_s > parent.not_after_s {
      return Err(
        PkiError::AttenuationViolation(
          "child validity interval exceeds parent validity interval",
        ),
      )
    }
    if child.not_before_s > eff_nb {
      eff_nb = child.not_before_s
    }
    if child.not_after_s < eff_na {
      eff_na = child.not_after_s
    }

    // Permitted role order & CA depth / pathLen check.
    if !parent.is_ca {
      return Err(PkiError::ExcessPathLen("non-CA certificate cannot issue children"))
    }
    if !role_transition_allowed(parent.capabilities.role, child.capabilities.role) {
      return Err(
        PkiError::InvalidRoleOrder(
          "disallowed issuer->subject role transition in chain",
        ),
      )
    }
    // Count intermediate CA certs strictly below `parent` in the chain.
    let mut sub_ca_count = 0
    for k = 0; k < i; k = k + 1 {
      if parsed[k].is_ca {
        sub_ca_count = sub_ca_count + 1
      }
    }
    match parent.path_len {
      Some(plen) =>
        if sub_ca_count > plen {
          return Err(
            PkiError::ExcessPathLen("intermediate CA depth exceeds parent pathLen"),
          )
        }
      None =>
        return Err(PkiError::ExcessPathLen("parent CA missing pathLen constraint"))
    }

    // Issuer DN and AKI -> SKI binding.
    if child.issuer_cn != parent.subject_cn {
      return Err(
        PkiError::WrongIssuer("child issuer DN does not match parent subject DN"),
      )
    }
    if !ct_bytes_eq(child.aki, parent.ski) {
      return Err(PkiError::WrongIssuer("child AKI does not match parent SKI"))
    }

    // Cryptographic signature verification using parent's PureEdDSA public key.
    match ed25519_verify_strict(parent.public_key, child.tbs_der, child.signature) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }

    // Name Constraints enforcement for every CA ancestor with permitted_uri_hosts.
    if parent.permitted_uri_hosts.length() > 0 {
      if !host_in_list(child.san_host, parent.permitted_uri_hosts) {
        return Err(
          PkiError::NameConstraintViolation(
            "child URI SAN host violates parent Name Constraints",
          ),
        )
      }
      for ch in child.permitted_uri_hosts {
        if !host_in_list(ch, parent.permitted_uri_hosts) {
          return Err(
            PkiError::NameConstraintViolation(
              "child permitted Name Constraints exceed parent Name Constraints",
            ),
          )
        }
      }
    }

    // Strict child capability attenuation (`DMT-005`).
    match check_cap_attenuation(child.capabilities, parent.capabilities) {
      Err(e) => return Err(e)
      Ok(_) => ()
    }
    eff_quotas = CapQuotas::intersect(eff_quotas, child.capabilities.quotas)
  }

  Ok({
    leaf: target,
    chain: parsed,
    anchor_sha256_hex: active_anchor.der_sha256_hex,
    trust_epoch: active_anchor.trust_epoch,
    effective_not_before_s: eff_nb,
    effective_not_after_s: eff_na,
    effective_quotas: eff_quotas,
  })
}
