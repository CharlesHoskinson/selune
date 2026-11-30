///|
/// Dreamscape v0.3.0 Proof-of-Possession, Canonical Signed Envelopes,
/// Operation Verb/Bit Registry, Concrete Target Validation, and
/// Single-Use Connection Challenge Registry (`DMT-007`, `DMT-009`, `DMT-024`).

///|
pub const MAX_SIGNED_PREIMAGE_BYTES : Int = 4096

///|
pub const MAX_CHALLENGE_TTL_S : Int64 = 60L

///|
pub const MAX_APPROVAL_TTL_S : Int64 = 300L

///|
pub const DOMAIN_REQUEST_V1 : String = "dreamscape.request.v1"

///|
pub const DOMAIN_APPROVAL_V1 : String = "dreamscape.approval.v1"

///|
pub const DOMAIN_SHARE_V1 : String = "dreamscape.share.v1"

///|
pub const DOMAIN_REVOCATION_V1 : String = "dreamscape.revocation.v1"

///|
pub const DOMAIN_ENROLL_V1 : String = "dreamscape.enroll.v1"

///|
pub const DOMAIN_TRUST_TRANSITION_V1 : String = "dreamscape.trust-transition.v1"

///|
pub const DOMAIN_HOLDER_TRANSFER_V1 : String = "dreamscape.holder-transfer.v1"

///|
pub const DOMAIN_HOLDER_ACCEPT_V1 : String = "dreamscape.holder-accept.v1"

///|
/// Frozen capability bit re-exports referencing `@contracts` as the single source of truth (`RB-04`).
pub const CAP_CONTEXT_PIN : UInt64 = @contracts.CAP_CONTEXT_PIN

///|
pub const CAP_KG_RESET : UInt64 = @contracts.CAP_KG_RESET

///|
pub const CAP_FLUSH_DELETE : UInt64 = @contracts.CAP_FLUSH_DELETE

///|
pub const CAP_PURGE_CACHES : UInt64 = @contracts.CAP_PURGE_CACHES

///|
pub const CAP_MOUNT_REGISTER : UInt64 = @contracts.CAP_MOUNT_REGISTER

///|
pub const CAP_PLAN_APPROVE : UInt64 = @contracts.CAP_PLAN_APPROVE

///|
pub const CAP_PROVIDER_RECOVER : UInt64 = @contracts.CAP_PROVIDER_RECOVER

///|
pub const CAP_ALL_KNOWN_MASK : UInt64 = @contracts.CAP_ALL_KNOWN_MASK

///|
/// Resource target kind per `SOL-MULTITENANT-CA-DESIGN.md` Section 2.
pub const TARGET_KIND_TENANT : Int = 0

///|
pub const TARGET_KIND_WORKSPACE : Int = 1

///|
pub const TARGET_KIND_MOUNT : Int = 2

///|
pub const TARGET_KIND_WORKTREE : Int = 3

///|
pub const TARGET_KIND_PUBLISHED_VIEW : Int = 4

///|
pub const TARGET_KIND_HOST : Int = 5

///|
#derive(Eq, Debug)
pub(all) struct SignedEnvelope {
  body_bytes : Bytes
  signature_bytes : Bytes
}

///|
#derive(Eq, Debug)
pub(all) struct OperationSpec {
  capability_bit : Int
  command_verb : String
}

///|
#derive(Eq, Debug)
pub(all) struct ConcreteTarget {
  tenant : String
  workspace : String?
  kind : Int
  resource_id : String?
}

///|
/// Canonical `request` signed body (`SOL-MULTITENANT-CA-DESIGN.md` line 113).
#derive(Eq, Debug)
pub(all) struct RequestBody {
  instance_id : Bytes // 16 bytes
  cert_der_sha256 : Bytes // 32 bytes
  session_id : Bytes // 16 bytes
  connection_challenge : Bytes // 32 bytes
  request_id : Bytes // 16 bytes
  operation : OperationSpec
  target : ConcreteTarget
  args_sha256 : Bytes // 32 bytes
  expires_utc_s : Int64
  lease_id : Bytes? // 32 bytes when present
  approval_sha256 : Bytes? // 32 bytes when present
  share_sha256 : Bytes? // 32 bytes when present
}

///|
/// Canonical `approval` signed body (`SOL-MULTITENANT-CA-DESIGN.md` line 116).
#derive(Eq, Debug)
pub(all) struct ApprovalBody {
  instance_id : Bytes // 16 bytes
  approval_id : Bytes // 16 bytes
  approval_cert_der_sha256 : Bytes // 32 bytes
  session_cert_der_sha256 : Bytes // 32 bytes
  operation : OperationSpec
  target : ConcreteTarget
  args_sha256 : Bytes // 32 bytes
  reviewed_plan_sha256 : Bytes // 32 bytes
  target_revision_sha256 : Bytes // 32 bytes
  expires_utc_s : Int64
}

///|
/// Canonical `revoke` entry and batch (`SOL-MULTITENANT-CA-DESIGN.md` line 122).
pub const REVOKE_KIND_CERT : Int = 0

///|
pub const REVOKE_KIND_SESSION : Int = 1

///|
pub const REVOKE_KIND_GRANT : Int = 2

///|
pub const REVOKE_KIND_TENANT_CA_VERSION : Int = 3

///|
#derive(Eq, Debug)
pub(all) struct RevocationEntry {
  kind : Int
  target_id : Bytes // canonical bytes: cert="ski:serial" utf8, session=16B, grant=16B, ca_ver=32B
  reason : Int
}

///|
#derive(Eq, Debug)
pub(all) struct RevocationBatchBody {
  instance_id : Bytes // 16 bytes
  issuer_cert_der_sha256 : Bytes // 32 bytes
  sequence : Int64
  previous_sha256 : Bytes // 32 bytes
  issued_utc_s : Int64
  next_update_utc_s : Int64
  entries : Array[RevocationEntry]
}

///|
/// Canonical `transfer` and `accept` signed bodies (`SOL-MULTITENANT-CA-DESIGN.md` line 128).
#derive(Eq, Debug)
pub(all) struct HolderTransferBody {
  instance_id : Bytes // 16 bytes
  tenant : String
  workspace : String
  transfer_id : Bytes // 16 bytes
  expected_epoch : Int64
  next_epoch : Int64
  expected_k15_head_sha256 : Bytes // 32 bytes
  outgoing_writer_cert_sha256 : Bytes // 32 bytes
  incoming_writer_cert_sha256 : Bytes // 32 bytes
  incoming_spki_sha256 : Bytes // 32 bytes
  authorizing_cert_sha256 : Bytes // 32 bytes
  expires_utc_s : Int64
}

///|
#derive(Eq, Debug)
pub(all) struct HolderAcceptBody {
  instance_id : Bytes // 16 bytes
  transfer_body_sha256 : Bytes // 32 bytes
  incoming_challenge : Bytes // 32 bytes
}

// ============================================================================
// Domain-Separated Preimage & Envelope Signing / Verification
// ============================================================================

///|
pub fn build_signed_preimage(
  domain : String,
  body_bytes : Bytes,
) -> Result[Bytes, ServiceDenial] {
  let dom_bytes = str_to_utf8(domain)
  let total = dom_bytes.length() + 1 + body_bytes.length()
  if total > MAX_SIGNED_PREIMAGE_BYTES {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "PREIMAGE_OVERSIZED",
        "signed preimage exceeds 4096-byte limit",
      ),
    )
  }
  Ok(concat_bytes([dom_bytes, b"\x00", body_bytes]))
}

///|
pub fn sign_canonical_envelope(
  domain : String,
  body_bytes : Bytes,
  signer_seed : Bytes,
) -> Result[SignedEnvelope, ServiceDenial] {
  // Confirm body_bytes itself is canonical CBOR
  match cbor_decode_canonical_exact(body_bytes, MAX_SIGNED_PREIMAGE_BYTES) {
    Ok(_) => ()
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_BODY", e),
      )
  }
  let preimage = match build_signed_preimage(domain, body_bytes) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let sig = match ed25519_sign(signer_seed, preimage) {
    Ok(s) => s
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::RuntimeUnavailable, "SIGN_FAILED", e),
      )
  }
  Ok({ body_bytes, signature_bytes: sig })
}

///|
pub fn encode_signed_envelope(env : SignedEnvelope) -> Result[Bytes, ServiceDenial] {
  let arr = CborValue::CArray([
    CborValue::CBytes(env.body_bytes),
    CborValue::CBytes(env.signature_bytes),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "ENVELOPE_ENCODE_FAILED",
          e,
        ),
      )
  }
}

///|
pub fn decode_signed_envelope(raw : Bytes) -> Result[SignedEnvelope, ServiceDenial] {
  let cbor = match
    cbor_decode_canonical_exact(raw, MAX_SIGNED_PREIMAGE_BYTES + 128) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "ENVELOPE_NONCANONICAL",
          e,
        ),
      )
  }
  match cbor {
    CArray(items) =>
      if items.length() != 2 {
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "ENVELOPE_ARITY_MISMATCH",
            "signed envelope must have exactly 2 fields",
          ),
        )
      } else {
        match (items[0], items[1]) {
          (CBytes(body), CBytes(sig)) =>
            if sig.length() != 64 {
              Err(
                make_denial(
                  @contracts.DenialCode::AuthorizationDenied,
                  "INVALID_SIGNATURE_LENGTH",
                  "Ed25519 signature must be 64 bytes",
                ),
              )
            } else {
              Ok({ body_bytes: body, signature_bytes: sig })
            }
          _ =>
            Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "ENVELOPE_TYPE_MISMATCH",
                "signed envelope fields must be byte strings",
              ),
            )
        }
      }
    _ =>
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "ENVELOPE_NOT_ARRAY",
          "signed envelope must be array",
        ),
      )
  }
}

///|
/// Re-encode & byte-compare canonical body, check 4096B preimage cap, then
/// perform strict RFC 8032 PureEdDSA verification.
pub fn verify_signed_envelope(
  domain : String,
  env : SignedEnvelope,
  public_key : Bytes,
) -> Result[CborValue, ServiceDenial] {
  let decoded_body = match
    cbor_decode_canonical_exact(env.body_bytes, MAX_SIGNED_PREIMAGE_BYTES) {
    Ok(v) => v
    Err(e) =>
      return Err(
        make_denial(@contracts.DenialCode::InvalidInput, "NONCANONICAL_BODY", e),
      )
  }
  let preimage = match build_signed_preimage(domain, env.body_bytes) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if !ed25519_verify_strict(public_key, preimage, env.signature_bytes) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "POP_SIGNATURE_INVALID",
        "proof-of-possession signature verification failed",
      ),
    )
  }
  Ok(decoded_body)
}

// ============================================================================
// Registered Operation Table & Concrete Target Validator
// ============================================================================

///|
/// Validate that `[capability_bit, canonical_command_verb]` matches the exact
/// registered capability table and reject verb/bit mismatches or unknown bits.
pub fn validate_operation_spec(op : OperationSpec) -> Result[UInt64, ServiceDenial] {
  if op.capability_bit < 0 || op.capability_bit >= 20 {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "UNKNOWN_CAPABILITY_BIT",
        "unknown capability bit rejected",
      ),
    )
  }
  let expected_bit = match op.command_verb {
    "context:recall" => 0
    "context:hydrate_read" => 1
    "context:hydrate_publish" => 2
    "kg:query" => 3
    "kg:ingest" => 4
    "checkpoint:write" => 5
    "context:fence" => 6
    "context:handoff" => 7
    "flush:write" => 8
    "cert:issue_seat" => 9
    "holder:transfer" => 10
    "cert:revoke" => 11
    "tenant:bootstrap" => 12
    "context:pin" => 13
    "kg:reset" => 14
    "flush:delete" => 15
    "purge:caches" => 16
    "mount:register" => 17
    "plan:approve" => 18
    "sign:recover" => 19
    _ => -1
  }
  if expected_bit < 0 {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "UNROUTED_OPERATION",
        "unregistered command verb rejected",
      ),
    )
  }
  if op.capability_bit != expected_bit {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "OPERATION_VERB_BIT_MISMATCH",
        "command verb does not match declared capability bit",
      ),
    )
  }
  Ok(1UL << op.capability_bit)
}

///|
/// Operations that MUST carry a valid, unconsumed, live-plan-bound owner approval (`DMT-009`).
pub fn operation_requires_owner_approval(op : OperationSpec) -> Bool {
  op.command_verb == "context:pin" ||
  op.command_verb == "kg:reset" ||
  op.command_verb == "flush:delete" ||
  op.command_verb == "purge:caches" ||
  op.command_verb == "mount:register"
}

///|
/// Operations that are strictly read-only and MUST NOT advance workspace generation,
/// `target_revision_hex`, or `effect_count` (`RB-13`).
pub fn operation_is_read_only(op : OperationSpec) -> Bool {
  op.command_verb == "context:recall" ||
  op.command_verb == "context:hydrate_read" ||
  op.command_verb == "kg:query"
}

///|
/// Operations that mutate workspace/tenant durable state (generation / revision / effect_count).
pub fn operation_is_mutating(op : OperationSpec) -> Bool {
  op.command_verb == "context:hydrate_publish" ||
  op.command_verb == "kg:ingest" ||
  op.command_verb == "checkpoint:write" ||
  op.command_verb == "context:handoff" ||
  op.command_verb == "flush:write" ||
  op.command_verb == "context:pin" ||
  op.command_verb == "kg:reset" ||
  op.command_verb == "flush:delete" ||
  op.command_verb == "purge:caches" ||
  op.command_verb == "mount:register"
}

///|
/// Operations that require an active leaf-bound freshness lease (`DMT-016`, `DMT-017`).
pub fn operation_requires_fresh_lease(op : OperationSpec) -> Bool {
  operation_is_mutating(op) ||
  op.command_verb == "kg:query" ||
  op.command_verb == "context:hydrate_read" ||
  op.command_verb == "sign:recover"
}

///|
/// Convert a service `TARGET_KIND_*` integer to `@pki.ResourceKind` for per-rule authorization (`RB-04`).
pub fn target_kind_to_pki(kind : Int) -> Result[@pki.ResourceKind, ServiceDenial] {
  if kind == TARGET_KIND_TENANT {
    Ok(@pki.ResourceKind::Tenant)
  } else if kind == TARGET_KIND_WORKSPACE {
    Ok(@pki.ResourceKind::Workspace)
  } else if kind == TARGET_KIND_MOUNT {
    Ok(@pki.ResourceKind::Mount)
  } else if kind == TARGET_KIND_WORKTREE {
    Ok(@pki.ResourceKind::Worktree)
  } else if kind == TARGET_KIND_PUBLISHED_VIEW {
    Ok(@pki.ResourceKind::PublishedView)
  } else if kind == TARGET_KIND_HOST {
    Ok(@pki.ResourceKind::Host)
  } else {
    Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNKNOWN_TARGET_KIND",
        "unknown target kind rejected",
      ),
    )
  }
}

///|
/// Total 1-to-1 inverse map from service contract bit (`0..19`) to PKI capability bit (`RB-04`).
/// Strictly separates `flush:write` (bit 8 -> `PKI_CAP_FLUSH_WRITE`) from
/// `flush:delete` (bit 15 -> `PKI_CAP_FLUSH_DELETE`).
pub fn contract_bit_to_pki_bit(bit : Int) -> UInt64 {
  match bit {
    0 => @pki.PKI_CAP_CONTEXT_RECALL
    1 => @pki.PKI_CAP_CONTEXT_HYDRATE
    2 => @pki.PKI_CAP_CONTEXT_HYDRATE_PUBLISH
    3 => @pki.PKI_CAP_KG_QUERY
    4 => @pki.PKI_CAP_KG_INGEST
    5 => @pki.PKI_CAP_CHECKPOINT_WRITE
    6 => @pki.PKI_CAP_CONTEXT_FENCE
    7 => @pki.PKI_CAP_CONTEXT_HANDOFF
    8 => @pki.PKI_CAP_FLUSH_WRITE
    9 => @pki.PKI_CAP_CERT_ISSUE
    10 => @pki.PKI_CAP_HOLDER_TRANSFER
    11 => @pki.PKI_CAP_CERT_REVOKE
    12 => @pki.PKI_CAP_TENANT_BOOTSTRAP
    13 => @pki.PKI_CAP_CONTEXT_PIN
    14 => @pki.PKI_CAP_KG_RESET
    15 => @pki.PKI_CAP_FLUSH_DELETE
    16 => @pki.PKI_CAP_PURGE_CACHES
    17 => @pki.PKI_CAP_MOUNT_REGISTER
    18 => @pki.PKI_CAP_PLAN_APPROVE
    19 => @pki.PKI_CAP_PROVIDER_RECOVER
    _ => 0UL
  }
}

///|
/// Operations that require active exclusive workspace holder authority (`DMT-024`).
pub fn operation_requires_active_holder(op : OperationSpec) -> Bool {
  op.command_verb == "context:hydrate_publish" ||
  op.command_verb == "kg:ingest" ||
  op.command_verb == "checkpoint:write" ||
  op.command_verb == "context:handoff" ||
  op.command_verb == "flush:write" ||
  op.command_verb == "flush:delete" ||
  op.command_verb == "kg:reset" ||
  op.command_verb == "cert:issue_seat" ||
  op.command_verb == "sign:recover"
}

///|
fn is_valid_tenant_label(s : String) -> Bool {
  let cs = s.to_array()
  if cs.length() == 0 || cs.length() > 32 {
    return false
  }
  for i = 0; i < cs.length(); i = i + 1 {
    let c = cs[i].to_int()
    let is_lower = c >= 97 && c <= 122
    let is_digit = c >= 48 && c <= 57
    let is_dash = c == 45
    if !is_lower && !is_digit && !is_dash {
      return false
    }
    if (i == 0 || i == cs.length() - 1) && is_dash {
      return false
    }
  }
  true
}

///|
fn is_valid_resource_id(s : String) -> Bool {
  let cs = s.to_array()
  if cs.length() == 0 || cs.length() > 64 {
    return false
  }
  for i = 0; i < cs.length(); i = i + 1 {
    let c = cs[i].to_int()
    let ok_first = (c >= 65 && c <= 90) ||
      (c >= 97 && c <= 122) ||
      (c >= 48 && c <= 57) ||
      c == 95 ||
      c == 45
    let ok_rest = ok_first || c == 46
    if i == 0 && !ok_first {
      return false
    }
    if i > 0 && !ok_rest {
      return false
    }
  }
  true
}

///|
/// Validate concrete target components per `SOL-MULTITENANT-CA-DESIGN.md` Section 2:
/// Requests MUST supply concrete IDs in all positions required by `kind` and null in absent positions.
/// Wildcards (`*`) are strictly forbidden in requests.
pub fn validate_concrete_target(
  target : ConcreteTarget,
) -> Result[Unit, ServiceDenial] {
  if !is_valid_tenant_label(target.tenant) {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "INVALID_TARGET_TENANT",
        "target tenant label invalid",
      ),
    )
  }
  if target.kind == TARGET_KIND_TENANT {
    if target.workspace is Some(_) || target.resource_id is Some(_) {
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_TARGET_SHAPE",
          "tenant target must omit workspace and resource_id",
        ),
      )
    }
    Ok(())
  } else if target.kind == TARGET_KIND_WORKSPACE {
    match (target.workspace, target.resource_id) {
      (Some(ws), None) =>
        if is_valid_resource_id(ws) {
          Ok(())
        } else {
          Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "INVALID_WORKSPACE_ID",
              "workspace id invalid or wildcard",
            ),
          )
        }
      _ =>
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_TARGET_SHAPE",
            "workspace target requires concrete workspace and null resource_id",
          ),
        )
    }
  } else if target.kind == TARGET_KIND_MOUNT || target.kind == TARGET_KIND_HOST {
    match (target.workspace, target.resource_id) {
      (None, Some(rid)) =>
        if is_valid_resource_id(rid) {
          Ok(())
        } else {
          Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "INVALID_RESOURCE_ID",
              "resource id invalid or wildcard",
            ),
          )
        }
      _ =>
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_TARGET_SHAPE",
            "mount/host target requires null workspace and concrete resource_id",
          ),
        )
    }
  } else if target.kind == TARGET_KIND_WORKTREE ||
    target.kind == TARGET_KIND_PUBLISHED_VIEW {
    match (target.workspace, target.resource_id) {
      (Some(ws), Some(rid)) =>
        if is_valid_resource_id(ws) && is_valid_resource_id(rid) {
          Ok(())
        } else {
          Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "INVALID_RESOURCE_ID",
              "worktree/view target IDs invalid or wildcard",
            ),
          )
        }
      _ =>
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_TARGET_SHAPE",
            "worktree/view target requires both workspace and resource_id",
          ),
        )
    }
  } else {
    Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "UNKNOWN_TARGET_KIND",
        "unknown target kind rejected",
      ),
    )
  }
}

///|
/// Verify a concrete target lies within the certificate's `tenant_id` and `namespace_prefix`.
pub fn target_within_cert_scope(
  target : ConcreteTarget,
  scope : @contracts.CertScope,
) -> Bool {
  if scope.namespace_prefix.length() > @contracts.MAX_NAMESPACE_LEN {
    return false
  }
  if target.tenant != scope.tenant_id {
    return false
  }
  let wildcard_ns = "tenant:" + scope.tenant_id + "/*"
  if scope.namespace_prefix == wildcard_ns {
    return true
  }
  match target.workspace {
    Some(ws) => scope.namespace_prefix == "tenant:" + scope.tenant_id + "/" + ws
    None =>
      scope.namespace_prefix == "tenant:" + scope.tenant_id ||
      scope.namespace_prefix == wildcard_ns
  }
}

// ============================================================================
// Canonical CBOR Codecs for Request, Approval, Revocation, Transfer, Accept
// ============================================================================

///|
fn encode_operation_cbor(op : OperationSpec) -> CborValue {
  CborValue::CArray([
    CborValue::CInt(op.capability_bit.to_int64()),
    CborValue::CText(op.command_verb),
  ])
}

///|
fn decode_operation_cbor(v : CborValue) -> Result[OperationSpec, ServiceDenial] {
  match v {
    CArray(items) =>
      if items.length() != 2 {
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_OPERATION_ARITY",
            "operation must have 2 fields",
          ),
        )
      } else {
        match (items[0], items[1]) {
          (CInt(bit), CText(verb)) =>
            Ok({ capability_bit: bit.to_int(), command_verb: verb })
          _ =>
            Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "INVALID_OPERATION_TYPES",
                "operation field types invalid",
              ),
            )
        }
      }
    _ =>
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_OPERATION",
          "operation must be array",
        ),
      )
  }
}

///|
fn encode_target_cbor(t : ConcreteTarget) -> CborValue {
  let ws_v = match t.workspace {
    Some(w) => CborValue::CText(w)
    None => CborValue::CNull
  }
  let rid_v = match t.resource_id {
    Some(r) => CborValue::CText(r)
    None => CborValue::CNull
  }
  CborValue::CArray([
    CborValue::CText(t.tenant),
    ws_v,
    CborValue::CInt(t.kind.to_int64()),
    rid_v,
  ])
}

///|
fn decode_target_cbor(v : CborValue) -> Result[ConcreteTarget, ServiceDenial] {
  match v {
    CArray(items) =>
      if items.length() != 4 {
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_TARGET_ARITY",
            "target must have 4 fields",
          ),
        )
      } else {
        let tenant = match items[0] {
          CText(s) => s
          _ =>
            return Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "INVALID_TARGET_TYPES",
                "target tenant must be text",
              ),
            )
        }
        let workspace = match items[1] {
          CNull => None
          CText(s) => Some(s)
          _ =>
            return Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "INVALID_TARGET_TYPES",
                "target workspace must be text or null",
              ),
            )
        }
        let kind = match items[2] {
          CInt(k) => k.to_int()
          _ =>
            return Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "INVALID_TARGET_TYPES",
                "target kind must be integer",
              ),
            )
        }
        let resource_id = match items[3] {
          CNull => None
          CText(s) => Some(s)
          _ =>
            return Err(
              make_denial(
                @contracts.DenialCode::InvalidInput,
                "INVALID_TARGET_TYPES",
                "target resource_id must be text or null",
              ),
            )
        }
        Ok({ tenant, workspace, kind, resource_id })
      }
    _ =>
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_TARGET",
          "target must be array",
        ),
      )
  }
}

///|
fn expect_fixed_bytes(
  v : CborValue,
  expected_len : Int,
  field : String,
) -> Result[Bytes, ServiceDenial] {
  match v {
    CBytes(bs) =>
      if bs.length() == expected_len {
        Ok(bs)
      } else {
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_FIELD_LENGTH",
            "field " + field + " has wrong byte length",
          ),
        )
      }
    _ =>
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_FIELD_TYPE",
          "field " + field + " must be byte string",
        ),
      )
  }
}

///|
fn expect_opt_fixed_bytes(
  v : CborValue,
  expected_len : Int,
  field : String,
) -> Result[Bytes?, ServiceDenial] {
  match v {
    CNull => Ok(None)
    CBytes(bs) =>
      if bs.length() == expected_len {
        Ok(Some(bs))
      } else {
        Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_FIELD_LENGTH",
            "optional field " + field + " has wrong byte length",
          ),
        )
      }
    _ =>
      Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_FIELD_TYPE",
          "optional field " + field + " must be bytes or null",
        ),
      )
  }
}

///|
pub fn encode_request_body(r : RequestBody) -> Result[Bytes, ServiceDenial] {
  let lease_v = match r.lease_id {
    Some(b) => CborValue::CBytes(b)
    None => CborValue::CNull
  }
  let appr_v = match r.approval_sha256 {
    Some(b) => CborValue::CBytes(b)
    None => CborValue::CNull
  }
  let share_v = match r.share_sha256 {
    Some(b) => CborValue::CBytes(b)
    None => CborValue::CNull
  }
  let arr = CborValue::CArray([
    CborValue::CInt(1L),
    CborValue::CBytes(r.instance_id),
    CborValue::CBytes(r.cert_der_sha256),
    CborValue::CBytes(r.session_id),
    CborValue::CBytes(r.connection_challenge),
    CborValue::CBytes(r.request_id),
    encode_operation_cbor(r.operation),
    encode_target_cbor(r.target),
    CborValue::CBytes(r.args_sha256),
    CborValue::CInt(r.expires_utc_s),
    lease_v,
    appr_v,
    share_v,
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn decode_request_body(cbor : CborValue) -> Result[RequestBody, ServiceDenial] {
  let items = match cbor {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "REQUEST_NOT_ARRAY",
          "request body must be array",
        ),
      )
  }
  if items.length() != 13 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "REQUEST_ARITY_MISMATCH",
        "request body must have exactly 13 fields",
      ),
    )
  }
  match items[0] {
    CInt(1L) => ()
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "REQUEST_VERSION_UNSUPPORTED",
          "request body version must be 1",
        ),
      )
  }
  let instance_id = match expect_fixed_bytes(items[1], 16, "instance_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let cert_der_sha256 = match
    expect_fixed_bytes(items[2], 32, "cert_der_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let session_id = match expect_fixed_bytes(items[3], 16, "session_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let connection_challenge = match
    expect_fixed_bytes(items[4], 32, "connection_challenge") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let request_id = match expect_fixed_bytes(items[5], 16, "request_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let operation = match decode_operation_cbor(items[6]) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let target = match decode_target_cbor(items[7]) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let args_sha256 = match expect_fixed_bytes(items[8], 32, "args_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let expires_utc_s = match items[9] {
    CInt(ts) => ts
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_EXPIRES",
          "expires_utc_s must be int",
        ),
      )
  }
  let lease_id = match expect_opt_fixed_bytes(items[10], 32, "lease_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let approval_sha256 = match
    expect_opt_fixed_bytes(items[11], 32, "approval_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let share_sha256 = match expect_opt_fixed_bytes(items[12], 32, "share_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  Ok({
    instance_id,
    cert_der_sha256,
    session_id,
    connection_challenge,
    request_id,
    operation,
    target,
    args_sha256,
    expires_utc_s,
    lease_id,
    approval_sha256,
    share_sha256,
  })
}

///|
pub fn encode_approval_body(a : ApprovalBody) -> Result[Bytes, ServiceDenial] {
  let arr = CborValue::CArray([
    CborValue::CInt(1L),
    CborValue::CBytes(a.instance_id),
    CborValue::CBytes(a.approval_id),
    CborValue::CBytes(a.approval_cert_der_sha256),
    CborValue::CBytes(a.session_cert_der_sha256),
    encode_operation_cbor(a.operation),
    encode_target_cbor(a.target),
    CborValue::CBytes(a.args_sha256),
    CborValue::CBytes(a.reviewed_plan_sha256),
    CborValue::CBytes(a.target_revision_sha256),
    CborValue::CInt(a.expires_utc_s),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn decode_approval_body(
  cbor : CborValue,
) -> Result[ApprovalBody, ServiceDenial] {
  let items = match cbor {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "APPROVAL_NOT_ARRAY",
          "approval body must be array",
        ),
      )
  }
  if items.length() != 11 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "APPROVAL_ARITY_MISMATCH",
        "approval body must have 11 fields",
      ),
    )
  }
  match items[0] {
    CInt(1L) => ()
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "APPROVAL_VERSION_UNSUPPORTED",
          "approval body version must be 1",
        ),
      )
  }
  let instance_id = match expect_fixed_bytes(items[1], 16, "instance_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let approval_id = match expect_fixed_bytes(items[2], 16, "approval_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let approval_cert_der_sha256 = match
    expect_fixed_bytes(items[3], 32, "approval_cert_der_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let session_cert_der_sha256 = match
    expect_fixed_bytes(items[4], 32, "session_cert_der_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let operation = match decode_operation_cbor(items[5]) {
    Ok(o) => o
    Err(e) => return Err(e)
  }
  let target = match decode_target_cbor(items[6]) {
    Ok(t) => t
    Err(e) => return Err(e)
  }
  let args_sha256 = match expect_fixed_bytes(items[7], 32, "args_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let reviewed_plan_sha256 = match
    expect_fixed_bytes(items[8], 32, "reviewed_plan_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let target_revision_sha256 = match
    expect_fixed_bytes(items[9], 32, "target_revision_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let expires_utc_s = match items[10] {
    CInt(ts) => ts
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_APPROVAL_EXPIRES",
          "approval expires_utc_s must be int",
        ),
      )
  }
  Ok({
    instance_id,
    approval_id,
    approval_cert_der_sha256,
    session_cert_der_sha256,
    operation,
    target,
    args_sha256,
    reviewed_plan_sha256,
    target_revision_sha256,
    expires_utc_s,
  })
}

///|
pub fn encode_revocation_batch_body(
  b : RevocationBatchBody,
) -> Result[Bytes, ServiceDenial] {
  let entries_cbor : Array[CborValue] = []
  for e in b.entries {
    entries_cbor.push(
      CborValue::CArray([
        CborValue::CInt(e.kind.to_int64()),
        CborValue::CBytes(e.target_id),
        CborValue::CInt(e.reason.to_int64()),
      ]),
    )
  }
  let arr = CborValue::CArray([
    CborValue::CInt(1L),
    CborValue::CBytes(b.instance_id),
    CborValue::CBytes(b.issuer_cert_der_sha256),
    CborValue::CInt(b.sequence),
    CborValue::CBytes(b.previous_sha256),
    CborValue::CInt(b.issued_utc_s),
    CborValue::CInt(b.next_update_utc_s),
    CborValue::CArray(entries_cbor),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn decode_revocation_batch_body(
  cbor : CborValue,
) -> Result[RevocationBatchBody, ServiceDenial] {
  let items = match cbor {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "REVOCATION_NOT_ARRAY",
          "revocation batch must be array",
        ),
      )
  }
  if items.length() != 8 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "REVOCATION_ARITY_MISMATCH",
        "revocation batch must have 8 fields",
      ),
    )
  }
  match items[0] {
    CInt(1L) => ()
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "REVOCATION_VERSION_UNSUPPORTED",
          "revocation version must be 1",
        ),
      )
  }
  let instance_id = match expect_fixed_bytes(items[1], 16, "instance_id") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let issuer_cert_der_sha256 = match
    expect_fixed_bytes(items[2], 32, "issuer_cert_der_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let sequence = match items[3] {
    CInt(s) => s
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_SEQUENCE",
          "revocation sequence must be int",
        ),
      )
  }
  let previous_sha256 = match
    expect_fixed_bytes(items[4], 32, "previous_sha256") {
    Ok(v) => v
    Err(e) => return Err(e)
  }
  let issued_utc_s = match items[5] {
    CInt(t) => t
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_ISSUED_UTC",
          "issued_utc_s must be int",
        ),
      )
  }
  let next_update_utc_s = match items[6] {
    CInt(t) => t
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_NEXT_UPDATE",
          "next_update_utc_s must be int",
        ),
      )
  }
  let raw_entries = match items[7] {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_ENTRIES",
          "revocation entries must be array",
        ),
      )
  }
  let entries : Array[RevocationEntry] = []
  for re in raw_entries {
    match re {
      CArray(pair) =>
        if pair.length() != 3 {
          return Err(
            make_denial(
              @contracts.DenialCode::InvalidInput,
              "INVALID_ENTRY_ARITY",
              "revocation entry must have 3 fields",
            ),
          )
        } else {
          match (pair[0], pair[1], pair[2]) {
            (CInt(k), CBytes(tid), CInt(rsn)) => {
              let kind = k.to_int()
              if kind < REVOKE_KIND_CERT || kind > REVOKE_KIND_TENANT_CA_VERSION {
                return Err(
                  make_denial(
                    @contracts.DenialCode::InvalidInput,
                    "INVALID_REVOKE_KIND",
                    "unknown revocation entry kind",
                  ),
                )
              }
              if rsn < 0L || rsn > 255L {
                return Err(
                  make_denial(
                    @contracts.DenialCode::InvalidInput,
                    "INVALID_REVOKE_REASON",
                    "revocation reason out of bounded range",
                  ),
                )
              }
              entries.push({ kind, target_id: tid, reason: rsn.to_int() })
            }
            _ =>
              return Err(
                make_denial(
                  @contracts.DenialCode::InvalidInput,
                  "INVALID_ENTRY_TYPES",
                  "revocation entry field types invalid",
                ),
              )
          }
        }
      _ =>
        return Err(
          make_denial(
            @contracts.DenialCode::InvalidInput,
            "INVALID_ENTRY",
            "revocation entry must be array",
          ),
        )
    }
  }
  Ok({
    instance_id,
    issuer_cert_der_sha256,
    sequence,
    previous_sha256,
    issued_utc_s,
    next_update_utc_s,
    entries,
  })
}

///|
pub fn encode_holder_transfer_body(
  t : HolderTransferBody,
) -> Result[Bytes, ServiceDenial] {
  let arr = CborValue::CArray([
    CborValue::CInt(1L),
    CborValue::CBytes(t.instance_id),
    CborValue::CText(t.tenant),
    CborValue::CText(t.workspace),
    CborValue::CBytes(t.transfer_id),
    CborValue::CInt(t.expected_epoch),
    CborValue::CInt(t.next_epoch),
    CborValue::CBytes(t.expected_k15_head_sha256),
    CborValue::CBytes(t.outgoing_writer_cert_sha256),
    CborValue::CBytes(t.incoming_writer_cert_sha256),
    CborValue::CBytes(t.incoming_spki_sha256),
    CborValue::CBytes(t.authorizing_cert_sha256),
    CborValue::CInt(t.expires_utc_s),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn decode_holder_transfer_body(
  cbor : CborValue,
) -> Result[HolderTransferBody, ServiceDenial] {
  let items = match cbor {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "TRANSFER_NOT_ARRAY",
          "holder transfer must be array",
        ),
      )
  }
  if items.length() != 13 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "TRANSFER_ARITY_MISMATCH",
        "holder transfer must have 13 fields",
      ),
    )
  }
  match items[0] {
    CInt(1L) => ()
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "TRANSFER_VERSION_UNSUPPORTED",
          "holder transfer version must be 1",
        ),
      )
  }
  let instance_id = match expect_fixed_bytes(items[1], 16, "instance_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let tenant = match items[2] {
    CText(s) => s
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_TENANT",
          "transfer tenant must be text",
        ),
      )
  }
  let workspace = match items[3] {
    CText(s) => s
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_WORKSPACE",
          "transfer workspace must be text",
        ),
      )
  }
  let transfer_id = match expect_fixed_bytes(items[4], 16, "transfer_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let expected_epoch = match items[5] {
    CInt(v) => v
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_EXPECTED_EPOCH",
          "expected_epoch must be int",
        ),
      )
  }
  let next_epoch = match items[6] {
    CInt(v) => v
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_NEXT_EPOCH",
          "next_epoch must be int",
        ),
      )
  }
  let expected_k15_head_sha256 = match
    expect_fixed_bytes(items[7], 32, "expected_k15_head_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let outgoing_writer_cert_sha256 = match
    expect_fixed_bytes(items[8], 32, "outgoing_writer_cert_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let incoming_writer_cert_sha256 = match
    expect_fixed_bytes(items[9], 32, "incoming_writer_cert_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let incoming_spki_sha256 = match
    expect_fixed_bytes(items[10], 32, "incoming_spki_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let authorizing_cert_sha256 = match
    expect_fixed_bytes(items[11], 32, "authorizing_cert_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let expires_utc_s = match items[12] {
    CInt(v) => v
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "INVALID_TRANSFER_EXPIRES",
          "transfer expires_utc_s must be int",
        ),
      )
  }
  Ok({
    instance_id,
    tenant,
    workspace,
    transfer_id,
    expected_epoch,
    next_epoch,
    expected_k15_head_sha256,
    outgoing_writer_cert_sha256,
    incoming_writer_cert_sha256,
    incoming_spki_sha256,
    authorizing_cert_sha256,
    expires_utc_s,
  })
}

///|
pub fn encode_holder_accept_body(
  a : HolderAcceptBody,
) -> Result[Bytes, ServiceDenial] {
  let arr = CborValue::CArray([
    CborValue::CInt(1L),
    CborValue::CBytes(a.instance_id),
    CborValue::CBytes(a.transfer_body_sha256),
    CborValue::CBytes(a.incoming_challenge),
  ])
  match cbor_encode(arr) {
    Ok(bs) => Ok(bs)
    Err(e) =>
      Err(make_denial(@contracts.DenialCode::InvalidInput, "CBOR_ENCODE_FAILED", e))
  }
}

///|
pub fn decode_holder_accept_body(
  cbor : CborValue,
) -> Result[HolderAcceptBody, ServiceDenial] {
  let items = match cbor {
    CArray(a) => a
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "ACCEPT_NOT_ARRAY",
          "holder accept must be array",
        ),
      )
  }
  if items.length() != 4 {
    return Err(
      make_denial(
        @contracts.DenialCode::InvalidInput,
        "ACCEPT_ARITY_MISMATCH",
        "holder accept must have 4 fields",
      ),
    )
  }
  match items[0] {
    CInt(1L) => ()
    _ =>
      return Err(
        make_denial(
          @contracts.DenialCode::InvalidInput,
          "ACCEPT_VERSION_UNSUPPORTED",
          "holder accept version must be 1",
        ),
      )
  }
  let instance_id = match expect_fixed_bytes(items[1], 16, "instance_id") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let transfer_body_sha256 = match
    expect_fixed_bytes(items[2], 32, "transfer_body_sha256") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let incoming_challenge = match
    expect_fixed_bytes(items[3], 32, "incoming_challenge") {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  Ok({ instance_id, transfer_body_sha256, incoming_challenge })
}

// ============================================================================
// Server-Side Single-Use Connection Challenge Registry (`DMT-007`, `DMT-031`)
// ============================================================================

///|
#derive(Eq, Debug)
pub(all) struct ConnectionChallengeRecord {
  challenge_hex : String
  challenge_bytes : Bytes
  peer : PeerCredentials
  instance_id : Bytes
  boot_id : String
  connection_id : String
  profile_id : String
  issued_utc_s : Int64
  expires_utc_s : Int64
  issued_mono_ms : Int64
  expires_mono_ms : Int64
  mut consumed : Bool
}

///|
pub(all) struct ChallengeRegistry {
  records : Map[String, ConnectionChallengeRecord]
}

///|
pub fn ChallengeRegistry::new() -> ChallengeRegistry {
  { records: {} }
}

///|
/// Issue a random single-use 32-byte connection challenge bound to peer,
/// instance, boot_id, connection_id, and negotiated profile, capped at 60s.
pub fn ChallengeRegistry::issue(
  self : ChallengeRegistry,
  peer : PeerCredentials,
  instance_id : Bytes,
  boot_id : String,
  connection_id : String,
  profile_id : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
  requested_ttl_s : Int64,
) -> Result[ConnectionChallengeRecord, ServiceDenial] {
  let ttl_s = if requested_ttl_s <= 0L || requested_ttl_s > MAX_CHALLENGE_TTL_S {
    MAX_CHALLENGE_TTL_S
  } else {
    requested_ttl_s
  }
  let rand = match os_random_bytes(32) {
    Ok(b) => b
    Err(e) =>
      return Err(
        make_denial(
          @contracts.DenialCode::RuntimeUnavailable,
          "ENTROPY_UNAVAILABLE",
          e,
        ),
      )
  }
  let ch_hex = bytes_to_hex(rand)
  let rec : ConnectionChallengeRecord = {
    challenge_hex: ch_hex,
    challenge_bytes: rand,
    peer,
    instance_id,
    boot_id,
    connection_id,
    profile_id,
    issued_utc_s: now_utc_s,
    expires_utc_s: now_utc_s + ttl_s,
    issued_mono_ms: now_mono_ms,
    expires_mono_ms: now_mono_ms + ttl_s * 1000L,
    consumed: false,
  }
  self.records.set(ch_hex, rec)
  Ok(rec)
}

///|
/// Validate and atomically consume a connection challenge.
/// Rejects unknown, already-consumed, wrong-peer, wrong-connection, wrong-boot,
/// wrong-profile, UTC-expired, or monotonic-expired challenges.
pub fn ChallengeRegistry::validate_and_consume(
  self : ChallengeRegistry,
  challenge_bytes : Bytes,
  peer : PeerCredentials,
  instance_id : Bytes,
  boot_id : String,
  connection_id : String,
  profile_id : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
) -> Result[Unit, ServiceDenial] {
  if challenge_bytes.length() != 32 {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_INVALID_LENGTH",
        "connection challenge must be 32 bytes",
      ),
    )
  }
  let ch_hex = bytes_to_hex(challenge_bytes)
  let rec = match self.records.get(ch_hex) {
    Some(r) => r
    None =>
      return Err(
        make_denial(
          @contracts.DenialCode::AuthorizationDenied,
          "CHALLENGE_UNKNOWN",
          "unknown connection challenge",
        ),
      )
  }
  if rec.consumed {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_REPLAYED",
        "connection challenge already consumed",
      ),
    )
  }
  if rec.peer.uid != peer.uid || rec.peer.gid != peer.gid {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_PEER_MISMATCH",
        "connection challenge bound to different OS peer",
      ),
    )
  }
  if !constant_time_eq_bytes(rec.instance_id, instance_id) {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_INSTANCE_MISMATCH",
        "connection challenge bound to different instance",
      ),
    )
  }
  if rec.boot_id != boot_id {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_BOOT_MISMATCH",
        "connection challenge bound to previous boot",
      ),
    )
  }
  if rec.connection_id != connection_id {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_CONNECTION_MISMATCH",
        "connection challenge presented on a different connection",
      ),
    )
  }
  if rec.profile_id != profile_id {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_PROFILE_MISMATCH",
        "connection challenge replayed across negotiated wire/MCP profiles",
      ),
    )
  }
  if now_utc_s < rec.issued_utc_s || now_utc_s > rec.expires_utc_s {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_EXPIRED_UTC",
        "connection challenge expired or clock rolled back",
      ),
    )
  }
  if now_mono_ms < rec.issued_mono_ms || now_mono_ms > rec.expires_mono_ms {
    return Err(
      make_denial(
        @contracts.DenialCode::AuthorizationDenied,
        "CHALLENGE_EXPIRED_MONO",
        "connection challenge monotonic deadline exceeded",
      ),
    )
  }
  rec.consumed = true
  self.records.set(ch_hex, rec)
  Ok(())
}

///|
/// Register a pre-generated 32-byte server challenge bound to peer, instance, boot_id,
/// connection_id, and the exact negotiated wire/MCP profile (used after Hello negotiation).
pub fn ChallengeRegistry::register_bound(
  self : ChallengeRegistry,
  challenge_bytes : Bytes,
  peer : PeerCredentials,
  instance_id : Bytes,
  boot_id : String,
  connection_id : String,
  profile_id : String,
  now_utc_s : Int64,
  now_mono_ms : Int64,
  requested_ttl_s : Int64,
) -> Result[ConnectionChallengeRecord, ServiceDenial] {
  if challenge_bytes.length() != 32 {
    return Err(
      make_denial(
        @contracts.DenialCode::RuntimeUnavailable,
        "INVALID_SERVER_CHALLENGE",
        "server challenge must be 32 bytes",
      ),
    )
  }
  let ttl_s = if requested_ttl_s <= 0L || requested_ttl_s > MAX_CHALLENGE_TTL_S {
    MAX_CHALLENGE_TTL_S
  } else {
    requested_ttl_s
  }
  let ch_hex = bytes_to_hex(challenge_bytes)
  let rec : ConnectionChallengeRecord = {
    challenge_hex: ch_hex,
    challenge_bytes,
    peer,
    instance_id,
    boot_id,
    connection_id,
    profile_id,
    issued_utc_s: now_utc_s,
    expires_utc_s: now_utc_s + ttl_s,
    issued_mono_ms: now_mono_ms,
    expires_mono_ms: now_mono_ms + ttl_s * 1000L,
    consumed: false,
  }
  self.records.set(ch_hex, rec)
  Ok(rec)
}

///|
/// Fence (invalidate) all outstanding challenges for a disconnected connection.
pub fn ChallengeRegistry::fence_connection(
  self : ChallengeRegistry,
  connection_id : String,
) -> Int {
  let mut count = 0
  self.records.each(fn(_k, rec) {
    if rec.connection_id == connection_id && !rec.consumed {
      rec.consumed = true
      count = count + 1
    }
  })
  count
}
