///|
/// Standalone Encrypted-Artifact Registry and bounded multi-worker deterministic executor
/// (`SCR-036`, `seal.admit`, `seal.reserve`).
/// Exercises:
/// - RFC 8439 ChaCha20-Poly1305 AEAD payload sealing & opening
/// - RFC 7748 X25519 + HKDF-SHA256 + ChaCha20-Poly1305 per-recipient CEK wrapping
/// - FIPS 180-4 SHA-256 ciphertext & recipient-envelope commitments
/// - RFC 8032 Ed25519 release signing binding suite + context + recipients + commitment
/// - Cancellation, worker restart mid-encryption, cold restart + key reimport,
///   bad contexts, altered envelopes, wrong recipient keys, and worker-count determinism.

///|
pub const ARTIFACT_BUNDLE_VERSION : Int = 1

///|
/// Domain-separated application context bound into AEAD AAD, wrap AAD, and release signature.
#derive(Eq, Debug)
pub(all) struct ArtifactContext {
  registry_id : String
  artifact_id : String
  release_version : Int
  content_type : String
  domain_label : String
}

///|
pub fn ArtifactContext::canonical_bytes(self : ArtifactContext) -> Bytes {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:artifact-context")
  enc.write_string(self.registry_id)
  enc.write_string(self.artifact_id)
  enc.write_u32_be(self.release_version)
  enc.write_string(self.content_type)
  enc.write_string(self.domain_label)
  enc.to_bytes()
}

///|
pub fn ArtifactContext::digest(self : ArtifactContext) -> @ct.Digest32 {
  sha256_digest(self.canonical_bytes())
}

///|
pub fn ArtifactContext::artifact_key(self : ArtifactContext) -> String {
  self.artifact_id + "@v" + self.release_version.to_string()
}

///|
/// Build canonical AEAD Additional Authenticated Data binding suites and full artifact context.
pub fn build_artifact_aead_aad(
  context : ArtifactContext,
  aead_suite : @ct.CryptoSuite,
  wrap_suite : @ct.CryptoSuite,
  sig_suite : @ct.CryptoSuite,
) -> Bytes {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:artifact-aead-aad")
  enc.write_u32_be(ARTIFACT_BUNDLE_VERSION)
  enc.write_u32_be(aead_suite.wire_tag())
  enc.write_u32_be(wrap_suite.wire_tag())
  enc.write_u32_be(sig_suite.wire_tag())
  enc.write_bytes(context.canonical_bytes())
  enc.to_bytes()
}

///|
/// Compute canonical SHA-256 ciphertext commitment binding suite, context, nonce, ciphertext, and tag.
pub fn compute_ciphertext_commitment(
  aead_suite : @ct.CryptoSuite,
  context : ArtifactContext,
  nonce : FixedArray[Byte],
  ciphertext : Bytes,
  aead_tag : FixedArray[Byte],
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:ciphertext-commitment")
  enc.write_u32_be(aead_suite.wire_tag())
  enc.write_bytes(context.canonical_bytes())
  enc.write_fixed(nonce)
  enc.write_bytes(ciphertext)
  enc.write_fixed(aead_tag)
  sha256_digest(enc.to_bytes())
}

///|
/// Compute canonical SHA-256 commitment over the full canonically ordered recipient envelope list.
pub fn compute_envelopes_commitment(
  envelopes : Array[RecipientEnvelope],
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:envelopes-commitment")
  enc.write_u32_be(envelopes.length())
  for env in envelopes {
    enc.write_string(env.recipient_id)
    enc.write_u32_be(env.wrap_suite.wire_tag())
    enc.write_fixed(env.ephemeral_public_key)
    enc.write_fixed(env.wrap_nonce)
    enc.write_bytes(env.wrapped_cek_ciphertext)
    enc.write_fixed(env.wrapped_cek_tag)
  }
  sha256_digest(enc.to_bytes())
}

///|
/// Build canonical versioned domain-separated Ed25519 release signing transcript binding
/// the suites, context, nonce, ciphertext commitment, recipient envelopes commitment, and signer identity.
pub fn build_release_signing_transcript(
  aead_suite : @ct.CryptoSuite,
  wrap_suite : @ct.CryptoSuite,
  sig_suite : @ct.CryptoSuite,
  context : ArtifactContext,
  nonce : FixedArray[Byte],
  ciphertext_commitment : @ct.Digest32,
  envelopes_commitment : @ct.Digest32,
  signer_key_id : String,
  signer_key_epoch : Int64,
) -> Bytes {
  let header : @ct.TranscriptHeader = {
    protocol_id: "selune.crypto_jobs.artifact_release",
    version: ARTIFACT_BUNDLE_VERSION,
    suite: sig_suite,
    role: "publisher",
    message_type: "signed_release_v1",
  }
  let enc = CanonicalEncoder::new()
  enc.write_string(header.protocol_id)
  enc.write_u32_be(header.version)
  enc.write_u32_be(header.suite.wire_tag())
  enc.write_string(header.role)
  enc.write_string(header.message_type)
  enc.write_u32_be(aead_suite.wire_tag())
  enc.write_u32_be(wrap_suite.wire_tag())
  enc.write_u32_be(sig_suite.wire_tag())
  enc.write_bytes(context.canonical_bytes())
  enc.write_fixed(nonce)
  enc.write_bytes(ciphertext_commitment.to_bytes())
  enc.write_bytes(envelopes_commitment.to_bytes())
  enc.write_string(signer_key_id)
  enc.write_i64_be(signer_key_epoch)
  enc.to_bytes()
}

///|
/// Immutable signed encrypted-artifact release bundle stored by `ArtifactRegistry`.
#derive(Eq, Debug)
pub(all) struct SealedArtifactBundle {
  version : Int
  aead_suite : @ct.CryptoSuite
  wrap_suite : @ct.CryptoSuite
  sig_suite : @ct.CryptoSuite
  context : ArtifactContext
  nonce : FixedArray[Byte]
  ciphertext : Bytes
  aead_tag : FixedArray[Byte]
  ciphertext_commitment : @ct.Digest32
  envelopes : Array[RecipientEnvelope]
  envelopes_commitment : @ct.Digest32
  signer_key_id : String
  signer_key_epoch : Int64
  release_signature : FixedArray[Byte]
  bundle_digest : @ct.Digest32
}

///|
/// Compute deterministic canonical digest over all fields of a `SealedArtifactBundle` (excluding `bundle_digest`).
pub fn compute_bundle_digest(
  version : Int,
  aead_suite : @ct.CryptoSuite,
  wrap_suite : @ct.CryptoSuite,
  sig_suite : @ct.CryptoSuite,
  context : ArtifactContext,
  nonce : FixedArray[Byte],
  ciphertext : Bytes,
  aead_tag : FixedArray[Byte],
  ciphertext_commitment : @ct.Digest32,
  envelopes : Array[RecipientEnvelope],
  envelopes_commitment : @ct.Digest32,
  signer_key_id : String,
  signer_key_epoch : Int64,
  release_signature : FixedArray[Byte],
) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:sealed-artifact-bundle")
  enc.write_u32_be(version)
  enc.write_u32_be(aead_suite.wire_tag())
  enc.write_u32_be(wrap_suite.wire_tag())
  enc.write_u32_be(sig_suite.wire_tag())
  enc.write_bytes(context.canonical_bytes())
  enc.write_fixed(nonce)
  enc.write_bytes(ciphertext)
  enc.write_fixed(aead_tag)
  enc.write_bytes(ciphertext_commitment.to_bytes())
  enc.write_u32_be(envelopes.length())
  for env in envelopes {
    enc.write_string(env.recipient_id)
    enc.write_u32_be(env.wrap_suite.wire_tag())
    enc.write_fixed(env.ephemeral_public_key)
    enc.write_fixed(env.wrap_nonce)
    enc.write_bytes(env.wrapped_cek_ciphertext)
    enc.write_fixed(env.wrapped_cek_tag)
  }
  enc.write_bytes(envelopes_commitment.to_bytes())
  enc.write_string(signer_key_id)
  enc.write_i64_be(signer_key_epoch)
  enc.write_fixed(release_signature)
  sha256_digest(enc.to_bytes())
}

///|
/// Strictly verify a signed encrypted-artifact release bundle against expected context and publisher Ed25519 key.
/// Deterministically rejects bad contexts, altered suites, reordered/altered envelopes,
/// modified ciphertext/tag/commitments, and forged or malleable Ed25519 signatures.
pub fn verify_release_bundle(
  bundle : SealedArtifactBundle,
  expected_context : ArtifactContext,
  publisher_ed25519_public_key : FixedArray[Byte],
) -> Result[Unit, @ct.ProtocolErrorCode] {
  if publisher_ed25519_public_key.length() != 32 {
    return Err(InvalidEncoding)
  }
  if bundle.version != ARTIFACT_BUNDLE_VERSION ||
    bundle.nonce.length() != 12 ||
    bundle.aead_tag.length() != 16 ||
    bundle.release_signature.length() != 64 ||
    bundle.signer_key_id.length() == 0 ||
    bundle.signer_key_epoch <= 0L {
    return Err(InvalidEncoding)
  }
  if bundle.aead_suite != ChaCha20Poly1305 ||
    bundle.wrap_suite != X25519Wrap ||
    bundle.sig_suite != Ed25519Pure {
    return Err(UnauthorizedOperation)
  }
  if bundle.context != expected_context {
    return Err(BoundaryMismatch)
  }
  if bundle.envelopes.is_empty() {
    return Err(InvalidEncoding)
  }
  for i = 0; i < bundle.envelopes.length(); i = i + 1 {
    let env = bundle.envelopes[i]
    if env.recipient_id.length() == 0 ||
      env.wrap_suite != X25519Wrap ||
      env.ephemeral_public_key.length() != 32 ||
      env.wrap_nonce.length() != 12 ||
      env.wrapped_cek_ciphertext.length() != 32 ||
      env.wrapped_cek_tag.length() != 16 {
      return Err(InvalidEncoding)
    }
    if i > 0 {
      let cmp = lex_compare(
        bundle.envelopes[i - 1].recipient_id,
        env.recipient_id,
      )
      if cmp == 0 {
        return Err(ConflictDetected)
      }
      if cmp > 0 {
        return Err(InvalidFieldOrder)
      }
    }
  }
  let expected_ct_commit = compute_ciphertext_commitment(
    bundle.aead_suite,
    bundle.context,
    bundle.nonce,
    bundle.ciphertext,
    bundle.aead_tag,
  )
  if bundle.ciphertext_commitment != expected_ct_commit {
    return Err(InvalidProof)
  }
  let expected_env_commit = compute_envelopes_commitment(bundle.envelopes)
  if bundle.envelopes_commitment != expected_env_commit {
    return Err(InvalidProof)
  }
  let transcript = build_release_signing_transcript(
    bundle.aead_suite,
    bundle.wrap_suite,
    bundle.sig_suite,
    bundle.context,
    bundle.nonce,
    bundle.ciphertext_commitment,
    bundle.envelopes_commitment,
    bundle.signer_key_id,
    bundle.signer_key_epoch,
  )
  if !ed25519_verify(
      publisher_ed25519_public_key,
      transcript,
      bundle.release_signature,
    ) {
    return Err(InvalidProof)
  }
  let expected_bundle_digest = compute_bundle_digest(
    bundle.version,
    bundle.aead_suite,
    bundle.wrap_suite,
    bundle.sig_suite,
    bundle.context,
    bundle.nonce,
    bundle.ciphertext,
    bundle.aead_tag,
    bundle.ciphertext_commitment,
    bundle.envelopes,
    bundle.envelopes_commitment,
    bundle.signer_key_id,
    bundle.signer_key_epoch,
    bundle.release_signature,
  )
  if bundle.bundle_digest != expected_bundle_digest {
    return Err(InvalidProof)
  }
  Ok(())
}

///|
/// Verify a signed release bundle and recover plaintext for an authorized recipient.
/// Enforces release signature + commitment integrity BEFORE unwrapping CEK and decrypting payload.
pub fn open_artifact_for_recipient(
  bundle : SealedArtifactBundle,
  expected_context : ArtifactContext,
  publisher_ed25519_public_key : FixedArray[Byte],
  recipient_id : String,
  recipient_x25519_secret_key : FixedArray[Byte],
) -> Result[Bytes, @ct.ProtocolErrorCode] {
  match
    verify_release_bundle(
      bundle,
      expected_context,
      publisher_ed25519_public_key,
    ) {
    Err(code) => return Err(code)
    Ok(_) => ()
  }
  if recipient_id.length() == 0 || recipient_x25519_secret_key.length() != 32 {
    return Err(InvalidEncoding)
  }
  let recipient_pub = match x25519_public_key(recipient_x25519_secret_key) {
    None => return Err(InvalidEncoding)
    Some(pk) => pk
  }
  let mut matched_env : RecipientEnvelope? = None
  for env in bundle.envelopes {
    if env.recipient_id == recipient_id {
      matched_env = Some(env)
      break
    }
  }
  let env = match matched_env {
    None => return Err(UnauthorizedOperation)
    Some(e) => e
  }
  let shared = match
    x25519_scalarmult(recipient_x25519_secret_key, env.ephemeral_public_key) {
    None => return Err(InvalidProof)
    Some(s) => s
  }
  let ctx_digest = bundle.context.digest()
  let wrap_key = match
    derive_recipient_wrap_key(
      shared,
      ctx_digest,
      recipient_id,
      env.ephemeral_public_key,
      recipient_pub,
    ) {
    None => {
      zeroize_fixed(shared)
      return Err(InvalidProof)
    }
    Some(wk) => wk
  }
  zeroize_fixed(shared)
  let wrap_aad = build_recipient_wrap_aad(
    ctx_digest,
    recipient_id,
    env.ephemeral_public_key,
    recipient_pub,
  )
  let cek_bytes = match
    chacha20_poly1305_open(
      wrap_key,
      env.wrap_nonce,
      wrap_aad,
      env.wrapped_cek_ciphertext,
      env.wrapped_cek_tag,
    ) {
    None => {
      zeroize_fixed(wrap_key)
      return Err(UnauthorizedOperation)
    }
    Some(b) => b
  }
  zeroize_fixed(wrap_key)
  let cek = match bytes_to_fixed(cek_bytes, 32) {
    None => return Err(InvalidProof)
    Some(k) => k
  }
  let artifact_aad = build_artifact_aead_aad(
    bundle.context,
    bundle.aead_suite,
    bundle.wrap_suite,
    bundle.sig_suite,
  )
  let opened = chacha20_poly1305_open(
    cek,
    bundle.nonce,
    artifact_aad,
    bundle.ciphertext,
    bundle.aead_tag,
  )
  zeroize_fixed(cek)
  match opened {
    None => Err(InvalidProof)
    Some(pt) => Ok(pt)
  }
}

///|
/// Deterministic fault injection hooks for testing cancellation and mid-encryption worker restarts.
#derive(Eq, Debug)
pub(all) enum JobFault {
  NoFault
  CancelBeforeReserve
  CancelDuringSealing
  CancelDuringWrapping
  CrashDuringSealing
  CrashDuringWrapping
  CrashDuringSigning
}

///|
/// Deterministic multi-worker completion schedule modes to prove worker-count and schedule parity.
#derive(Eq, Debug)
pub(all) enum WorkerScheduleMode {
  ForwardLaneOrder
  ReverseLaneOrder
  InterleavedRoundRobin
}

///|
/// Application request to seal, wrap, sign, and register an encrypted artifact.
#derive(Eq, Debug)
pub(all) struct ArtifactSealRequest {
  request_id : String
  key_alias : String
  expected_key_epoch : Int64?
  signer_alias : String
  expected_signer_epoch : Int64?
  nonce : FixedArray[Byte]
  context : ArtifactContext
  plaintext : Bytes
  recipients : Array[RecipientSpec]
  wrap_seed : FixedArray[Byte]
  fault : JobFault
}

///|
/// Compute canonical intent digest for an `ArtifactSealRequest`.
pub fn compute_seal_intent_digest(req : ArtifactSealRequest) -> @ct.Digest32 {
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:artifact-seal-intent")
  enc.write_string(req.request_id)
  enc.write_string(req.key_alias)
  enc.write_string(req.signer_alias)
  enc.write_fixed(req.nonce)
  enc.write_bytes(req.context.canonical_bytes())
  enc.write_bytes(sha256_digest(req.plaintext).to_bytes())
  enc.write_u32_be(req.recipients.length())
  sha256_digest(enc.to_bytes())
}

///|
/// Terminal outcome of an independent artifact encryption job.
#derive(Eq, Debug)
pub(all) enum ArtifactJobOutcome {
  Committed(SealedArtifactBundle)
  Rejected(@ct.ProtocolErrorCode, String)
  Cancelled(String, Bool) // (stage, nonce_was_reserved_and_burned)
  WorkerCrashed(String, @ct.NonceIdentity)
}

///|
/// Per-job audit record emitted in canonical submission order.
#derive(Eq, Debug)
pub(all) struct JobExecutionRecord {
  submission_index : Int
  request_id : String
  artifact_key : String
  assigned_worker : Int
  gas_charged : Int64
  outcome : ArtifactJobOutcome
}

///|
/// Deterministic batch execution summary across bounded workers.
#derive(Eq, Debug)
pub(all) struct ArtifactBatchResult {
  worker_count : Int
  schedule_mode : WorkerScheduleMode
  records : Array[JobExecutionRecord]
  committed_count : Int
  rejected_count : Int
  cancelled_count : Int
  crashed_count : Int
  total_gas : Int64
  batch_digest : @ct.Digest32
  registry_state_digest : @ct.Digest32
}

///|
/// Concurrent recipient opening request.
#derive(Eq, Debug)
pub(all) struct RecipientOpenRequest {
  recipient_id : String
  x25519_secret_key : FixedArray[Byte]
  expected_context : ArtifactContext
}

///|
/// Per-recipient opening result in canonical submission order.
#derive(Eq, Debug)
pub(all) struct RecipientOpenRecord {
  submission_index : Int
  recipient_id : String
  assigned_worker : Int
  result : Result[Bytes, @ct.ProtocolErrorCode]
}

///|
/// Deterministic summary of concurrent recipient openings across bounded workers.
#derive(Eq, Debug)
pub(all) struct ConcurrentOpenResult {
  worker_count : Int
  schedule_mode : WorkerScheduleMode
  records : Array[RecipientOpenRecord]
  opened_count : Int
  denied_count : Int
  outcome_digest : @ct.Digest32
}

///|
/// Standalone Encrypted-Artifact Registry owning committed signed releases and bounded worker dispatch.
pub struct ArtifactRegistry {
  registry_id : String
  ceiling : @ct.ResourceCeiling
  priv committed : Map[String, SealedArtifactBundle]
  priv history : Array[JobExecutionRecord]
}

///|
pub fn ArtifactRegistry::new(
  registry_id : String,
  ceiling : @ct.ResourceCeiling,
) -> ArtifactRegistry {
  { registry_id, ceiling, committed: Map([]), history: [] }
}

///|
pub fn ArtifactRegistry::registry_id(self : ArtifactRegistry) -> String {
  self.registry_id
}

///|
pub fn ArtifactRegistry::committed_count(self : ArtifactRegistry) -> Int {
  self.committed.length()
}

///|
pub fn ArtifactRegistry::get_artifact(
  self : ArtifactRegistry,
  artifact_id : String,
  release_version : Int,
) -> SealedArtifactBundle? {
  let key = artifact_id + "@v" + release_version.to_string()
  self.committed.get(key)
}

///|
/// Compute canonical SHA-256 digest over all committed releases in deterministic UTF-8 key order.
pub fn ArtifactRegistry::state_digest(self : ArtifactRegistry) -> @ct.Digest32 {
  let keys : Array[String] = []
  self.committed.each(fn(k, _v) { keys.push(k) })
  sort_strings_lex(keys)
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:artifact-registry-state")
  enc.write_string(self.registry_id)
  enc.write_u32_be(keys.length())
  for k in keys {
    let b = self.committed.get(k).unwrap()
    enc.write_string(k)
    enc.write_bytes(b.bundle_digest.to_bytes())
  }
  sha256_digest(enc.to_bytes())
}

///|
/// Snapshot committed bundles into a fresh restarted `ArtifactRegistry` instance.
/// Uncommitted or crashed in-flight work is never carried across restart.
pub fn ArtifactRegistry::simulate_restart(
  self : ArtifactRegistry,
) -> ArtifactRegistry {
  let fresh = ArtifactRegistry::new(self.registry_id, self.ceiling)
  let keys : Array[String] = []
  self.committed.each(fn(k, _v) { keys.push(k) })
  sort_strings_lex(keys)
  for k in keys {
    let b = self.committed.get(k).unwrap()
    fresh.committed.set(k, b)
  }
  fresh
}

///|
fn build_worker_execution_order(
  item_count : Int,
  worker_count : Int,
  mode : WorkerScheduleMode,
) -> Array[(Int, Int)] {
  // Returns array of `(item_idx, assigned_worker)` in the simulated worker execution order.
  let lanes : Array[Array[Int]] = []
  for _w = 0; _w < worker_count; _w = _w + 1 {
    lanes.push([])
  }
  for idx = 0; idx < item_count; idx = idx + 1 {
    let w = idx % worker_count
    lanes[w].push(idx)
  }
  let order : Array[(Int, Int)] = []
  match mode {
    ForwardLaneOrder =>
      for w = 0; w < worker_count; w = w + 1 {
        for idx in lanes[w] {
          order.push((idx, w))
        }
      }
    ReverseLaneOrder =>
      for w = worker_count - 1; w >= 0; w = w - 1 {
        let lane = lanes[w]
        for j = lane.length() - 1; j >= 0; j = j - 1 {
          order.push((lane[j], w))
        }
      }
    InterleavedRoundRobin => {
      let mut max_len = 0
      for w = 0; w < worker_count; w = w + 1 {
        if lanes[w].length() > max_len {
          max_len = lanes[w].length()
        }
      }
      for round = 0; round < max_len; round = round + 1 {
        for w = worker_count - 1; w >= 0; w = w - 1 {
          if round < lanes[w].length() {
            order.push((lanes[w][round], w))
          }
        }
      }
    }
  }
  order
}

///|
fn compute_batch_records_digest(
  records : Array[JobExecutionRecord],
) -> @ct.Digest32 {
  // Intentionally excludes `assigned_worker` so the digest asserts strict worker-count
  // and schedule determinism over semantic outputs, error codes, and bundles!
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:artifact-batch-records")
  enc.write_u32_be(records.length())
  for r in records {
    enc.write_u32_be(r.submission_index)
    enc.write_string(r.request_id)
    enc.write_string(r.artifact_key)
    enc.write_i64_be(r.gas_charged)
    match r.outcome {
      Committed(bundle) => {
        enc.write_u32_be(1)
        enc.write_bytes(bundle.bundle_digest.to_bytes())
      }
      Rejected(code, reason) => {
        enc.write_u32_be(2)
        enc.write_u32_be(code.code())
        enc.write_string(reason)
      }
      Cancelled(stage, burned) => {
        enc.write_u32_be(3)
        enc.write_string(stage)
        enc.write_u32_be(if burned { 1 } else { 0 })
      }
      WorkerCrashed(stage, nid) => {
        enc.write_u32_be(4)
        enc.write_string(stage)
        enc.write_string(nid.key_id)
        enc.write_i64_be(nid.key_epoch)
        enc.write_string(nid.nonce_hex)
      }
    }
  }
  sha256_digest(enc.to_bytes())
}

///|
priv struct AdmittedArtifactWork {
  submission_index : Int
  req : ArtifactSealRequest
  admitted : AdmittedJob
}

///|
/// Execute a batch of independent artifact encryption jobs across `worker_count` bounded workers.
/// Enforces provider key/nonce/resource contracts, `seal.admit` alias exclusion, `seal.reserve`
/// one-use durable history, cancellation/crash handling, and canonical publication order so
/// results are bit-for-bit identical across worker counts and completion schedules.
pub fn ArtifactRegistry::execute_batch(
  self : ArtifactRegistry,
  provider : KeyProvider,
  requests : Array[ArtifactSealRequest],
  worker_count : Int,
  schedule_mode? : WorkerScheduleMode = ForwardLaneOrder,
) -> Result[ArtifactBatchResult, @ct.ProtocolErrorCode] {
  if worker_count <= 0 {
    return Err(InvalidEncoding)
  }
  let n = requests.length()
  let outcomes : Array[JobExecutionRecord?] = Array::make(n, None)

  // Phase 1: Pre-admission filtering (context registry binding, pre-reserve cancel, duplicate artifact key,
  // recipient validity, signer policy precheck) so invalid jobs do NOT spuriously burn nonces.
  let admission_specs : Array[EncryptionJobSpec] = []
  let admission_orig_indices : Array[Int] = []
  let pending_artifact_keys : Map[String, Bool] = Map([])

  for i = 0; i < n; i = i + 1 {
    let req = requests[i]
    let art_key = req.context.artifact_key()
    if req.fault == CancelBeforeReserve {
      outcomes[i] = Some({
        submission_index: i,
        request_id: req.request_id,
        artifact_key: art_key,
        assigned_worker: -1,
        gas_charged: 0L,
        outcome: Cancelled("before_reserve", false),
      })
      continue
    }
    if req.context.registry_id != self.registry_id ||
      req.context.artifact_id.length() == 0 ||
      req.context.release_version <= 0 {
      outcomes[i] = Some({
        submission_index: i,
        request_id: req.request_id,
        artifact_key: art_key,
        assigned_worker: -1,
        gas_charged: 0L,
        outcome: Rejected(BoundaryMismatch, "artifact_context_registry_mismatch"),
      })
      continue
    }
    if self.committed.contains(art_key) || pending_artifact_keys.contains(art_key) {
      outcomes[i] = Some({
        submission_index: i,
        request_id: req.request_id,
        artifact_key: art_key,
        assigned_worker: -1,
        gas_charged: 0L,
        outcome: Rejected(ConflictDetected, "artifact_release_already_exists"),
      })
      continue
    }
    if req.wrap_seed.length() != 32 {
      outcomes[i] = Some({
        submission_index: i,
        request_id: req.request_id,
        artifact_key: art_key,
        assigned_worker: -1,
        gas_charged: 0L,
        outcome: Rejected(InvalidEncoding, "invalid_wrap_seed_length"),
      })
      continue
    }
    match canonicalize_recipients(req.recipients) {
      Err(code) => {
        outcomes[i] = Some({
          submission_index: i,
          request_id: req.request_id,
          artifact_key: art_key,
          assigned_worker: -1,
          gas_charged: 0L,
          outcome: Rejected(code, "invalid_recipients"),
        })
        continue
      }
      Ok(_) => ()
    }
    // Check sealing key supports Wrap as well as Seal before reserving nonce
    match provider.resolve_handle(req.key_alias, req.expected_key_epoch) {
      Err(code) => {
        outcomes[i] = Some({
          submission_index: i,
          request_id: req.request_id,
          artifact_key: art_key,
          assigned_worker: -1,
          gas_charged: 0L,
          outcome: Rejected(code, "sealing_key_handle_rejected"),
        })
        continue
      }
      Ok(h) =>
        if h.policy.suite != ChaCha20Poly1305 ||
          !h.policy.allows(Seal) ||
          !h.policy.allows(Wrap) {
          outcomes[i] = Some({
            submission_index: i,
            request_id: req.request_id,
            artifact_key: art_key,
            assigned_worker: -1,
            gas_charged: 0L,
            outcome: Rejected(
              UnauthorizedOperation,
              "sealing_key_policy_disallows_seal_or_wrap",
            ),
          })
          continue
        }
    }
    // Check signer handle & Sign policy before reserving sealing nonce
    match provider.resolve_handle(req.signer_alias, req.expected_signer_epoch) {
      Err(code) => {
        outcomes[i] = Some({
          submission_index: i,
          request_id: req.request_id,
          artifact_key: art_key,
          assigned_worker: -1,
          gas_charged: 0L,
          outcome: Rejected(code, "signer_key_handle_rejected"),
        })
        continue
      }
      Ok(sh) =>
        if sh.policy.suite != Ed25519Pure || !sh.policy.allows(Sign) {
          outcomes[i] = Some({
            submission_index: i,
            request_id: req.request_id,
            artifact_key: art_key,
            assigned_worker: -1,
            gas_charged: 0L,
            outcome: Rejected(
              UnauthorizedOperation,
              "signer_key_policy_disallows_sign",
            ),
          })
          continue
        }
    }

    let aad = build_artifact_aead_aad(
      req.context,
      ChaCha20Poly1305,
      X25519Wrap,
      Ed25519Pure,
    )
    pending_artifact_keys.set(art_key, true)
    admission_specs.push({
      request_id: req.request_id,
      key_alias: req.key_alias,
      expected_key_epoch: req.expected_key_epoch,
      nonce: req.nonce,
      intent_digest: compute_seal_intent_digest(req),
      payload_bytes: req.plaintext.length(),
      aad_bytes: aad.length(),
      recipient_count: req.recipients.length(),
    })
    admission_orig_indices.push(i)
  }

  // Phase 2: Admission & durable physical nonce reservation (`seal.admit`, `seal.reserve`)
  let adm = admit_batch_selective(provider, self.ceiling, admission_specs)
  for rej in adm.rejected {
    let orig_i = admission_orig_indices[rej.submission_index]
    let req = requests[orig_i]
    outcomes[orig_i] = Some({
      submission_index: orig_i,
      request_id: req.request_id,
      artifact_key: req.context.artifact_key(),
      assigned_worker: -1,
      gas_charged: 0L,
      outcome: Rejected(rej.code, rej.reason),
    })
  }

  let work_items : Array[AdmittedArtifactWork] = []
  for a in adm.admitted {
    let orig_i = admission_orig_indices[a.submission_index]
    work_items.push({
      submission_index: orig_i,
      req: requests[orig_i],
      admitted: a,
    })
  }

  // Phase 3: Execute admitted independent jobs across bounded workers in `schedule_mode`.
  // Each worker writes ONLY into its own `work_results[idx]` slot so execution order
  // cannot perturb canonical publication order or output digests.
  let work_results : Array[(Int, ArtifactJobOutcome)?] = Array::make(
    work_items.length(),
    None,
  )
  let exec_order = build_worker_execution_order(
    work_items.length(),
    worker_count,
    schedule_mode,
  )

  for step in exec_order {
    let (item_idx, worker_id) = step
    let item = work_items[item_idx]
    let req = item.req
    let res = item.admitted.reservation

    if req.fault == CancelDuringSealing {
      let _ = provider.mark_reservation_cancelled(res, "during_sealing")
      work_results[item_idx] = Some((worker_id, Cancelled("during_sealing", true)))
      continue
    }
    if req.fault == CrashDuringSealing {
      let _ = provider.mark_reservation_crashed(res, "during_sealing")
      work_results[item_idx] = Some(
        (worker_id, WorkerCrashed("during_sealing", res.identity)),
      )
      continue
    }

    let aad = build_artifact_aead_aad(
      req.context,
      ChaCha20Poly1305,
      X25519Wrap,
      Ed25519Pure,
    )
    let sealed_res = match
      provider.seal_and_wrap_reserved(
        res,
        aad,
        req.plaintext,
        req.recipients,
        req.context.digest(),
        req.wrap_seed,
      ) {
      Err(code) => {
        let _ = provider.mark_reservation_cancelled(res, "seal_or_wrap_failed")
        work_results[item_idx] = Some(
          (worker_id, Rejected(code, "seal_and_wrap_failed")),
        )
        continue
      }
      Ok(sp) => sp
    }

    if req.fault == CancelDuringWrapping {
      let _ = provider.mark_reservation_cancelled(
        sealed_res.reservation,
        "during_wrapping",
      )
      work_results[item_idx] = Some(
        (worker_id, Cancelled("during_wrapping", true)),
      )
      continue
    }
    if req.fault == CrashDuringWrapping {
      let _ = provider.mark_reservation_crashed(
        sealed_res.reservation,
        "during_wrapping",
      )
      work_results[item_idx] = Some(
        (worker_id, WorkerCrashed("during_wrapping", res.identity)),
      )
      continue
    }

    let ct_commit = compute_ciphertext_commitment(
      ChaCha20Poly1305,
      req.context,
      sealed_res.nonce,
      sealed_res.ciphertext,
      sealed_res.aead_tag,
    )
    let env_commit = compute_envelopes_commitment(sealed_res.envelopes)

    if req.fault == CrashDuringSigning {
      let _ = provider.mark_reservation_crashed(
        sealed_res.reservation,
        "during_signing",
      )
      work_results[item_idx] = Some(
        (worker_id, WorkerCrashed("during_signing", res.identity)),
      )
      continue
    }

    let signer_handle = match
      provider.resolve_handle(req.signer_alias, req.expected_signer_epoch) {
      Err(code) => {
        let _ = provider.mark_reservation_cancelled(
          sealed_res.reservation,
          "signer_unavailable",
        )
        work_results[item_idx] = Some(
          (worker_id, Rejected(code, "signer_unavailable")),
        )
        continue
      }
      Ok(h) => h
    }
    let transcript = build_release_signing_transcript(
      ChaCha20Poly1305,
      X25519Wrap,
      Ed25519Pure,
      req.context,
      sealed_res.nonce,
      ct_commit,
      env_commit,
      signer_handle.physical_key_id,
      signer_handle.policy.key_epoch,
    )
    let sig_res = match
      provider.sign_release_transcript(
        req.signer_alias,
        req.expected_signer_epoch,
        transcript,
      ) {
      Err(code) => {
        let _ = provider.mark_reservation_cancelled(
          sealed_res.reservation,
          "release_sign_failed",
        )
        work_results[item_idx] = Some(
          (worker_id, Rejected(code, "release_sign_failed")),
        )
        continue
      }
      Ok(sr) => sr
    }

    let bdigest = compute_bundle_digest(
      ARTIFACT_BUNDLE_VERSION,
      ChaCha20Poly1305,
      X25519Wrap,
      Ed25519Pure,
      req.context,
      sealed_res.nonce,
      sealed_res.ciphertext,
      sealed_res.aead_tag,
      ct_commit,
      sealed_res.envelopes,
      env_commit,
      sig_res.signer_key_id,
      sig_res.signer_key_epoch,
      sig_res.signature,
    )
    let bundle : SealedArtifactBundle = {
      version: ARTIFACT_BUNDLE_VERSION,
      aead_suite: ChaCha20Poly1305,
      wrap_suite: X25519Wrap,
      sig_suite: Ed25519Pure,
      context: req.context,
      nonce: sealed_res.nonce,
      ciphertext: sealed_res.ciphertext,
      aead_tag: sealed_res.aead_tag,
      ciphertext_commitment: ct_commit,
      envelopes: sealed_res.envelopes,
      envelopes_commitment: env_commit,
      signer_key_id: sig_res.signer_key_id,
      signer_key_epoch: sig_res.signer_key_epoch,
      release_signature: sig_res.signature,
      bundle_digest: bdigest,
    }
    work_results[item_idx] = Some((worker_id, Committed(bundle)))
  }

  // Phase 4: Deterministic canonical publication in submission order
  for item_idx = 0; item_idx < work_items.length(); item_idx = item_idx + 1 {
    let item = work_items[item_idx]
    let (worker_id, outcome) = work_results[item_idx].unwrap()
    match outcome {
      Committed(bundle) => {
        let _ = provider.mark_reservation_committed(
          item.admitted.reservation,
          bundle.bundle_digest,
        )
        self.committed.set(bundle.context.artifact_key(), bundle)
      }
      _ => ()
    }
    outcomes[item.submission_index] = Some({
      submission_index: item.submission_index,
      request_id: item.req.request_id,
      artifact_key: item.req.context.artifact_key(),
      assigned_worker: worker_id,
      gas_charged: item.admitted.cost.gas,
      outcome,
    })
  }

  let records : Array[JobExecutionRecord] = []
  let mut committed_count = 0
  let mut rejected_count = 0
  let mut cancelled_count = 0
  let mut crashed_count = 0
  let mut total_gas = 0L
  for i = 0; i < n; i = i + 1 {
    let rec = outcomes[i].unwrap()
    total_gas = total_gas + rec.gas_charged
    match rec.outcome {
      Committed(_) => committed_count = committed_count + 1
      Rejected(_, _) => rejected_count = rejected_count + 1
      Cancelled(_, _) => cancelled_count = cancelled_count + 1
      WorkerCrashed(_, _) => crashed_count = crashed_count + 1
    }
    records.push(rec)
    self.history.push(rec)
  }

  Ok({
    worker_count,
    schedule_mode,
    records,
    committed_count,
    rejected_count,
    cancelled_count,
    crashed_count,
    total_gas,
    batch_digest: compute_batch_records_digest(records),
    registry_state_digest: self.state_digest(),
  })
}

///|
/// Execute concurrent recipient openings across `worker_count` bounded workers and `schedule_mode`,
/// collecting results in canonical submission order with a worker-count-invariant digest.
pub fn concurrent_open_recipients(
  bundle : SealedArtifactBundle,
  publisher_ed25519_public_key : FixedArray[Byte],
  requests : Array[RecipientOpenRequest],
  worker_count : Int,
  schedule_mode? : WorkerScheduleMode = ForwardLaneOrder,
) -> Result[ConcurrentOpenResult, @ct.ProtocolErrorCode] {
  if worker_count <= 0 {
    return Err(InvalidEncoding)
  }
  let n = requests.length()
  let slots : Array[RecipientOpenRecord?] = Array::make(n, None)
  let order = build_worker_execution_order(n, worker_count, schedule_mode)
  for step in order {
    let (idx, worker_id) = step
    let r = requests[idx]
    let res = open_artifact_for_recipient(
      bundle,
      r.expected_context,
      publisher_ed25519_public_key,
      r.recipient_id,
      r.x25519_secret_key,
    )
    slots[idx] = Some({
      submission_index: idx,
      recipient_id: r.recipient_id,
      assigned_worker: worker_id,
      result: res,
    })
  }
  let records : Array[RecipientOpenRecord] = []
  let mut opened_count = 0
  let mut denied_count = 0
  let enc = CanonicalEncoder::new()
  enc.write_string("selune:v0.3.0:concurrent-open-result")
  enc.write_u32_be(n)
  for i = 0; i < n; i = i + 1 {
    let rec = slots[i].unwrap()
    enc.write_u32_be(rec.submission_index)
    enc.write_string(rec.recipient_id)
    match rec.result {
      Ok(pt) => {
        opened_count = opened_count + 1
        enc.write_u32_be(1)
        enc.write_bytes(sha256_digest(pt).to_bytes())
      }
      Err(code) => {
        denied_count = denied_count + 1
        enc.write_u32_be(2)
        enc.write_u32_be(code.code())
      }
    }
    records.push(rec)
  }
  Ok({
    worker_count,
    schedule_mode,
    records,
    opened_count,
    denied_count,
    outcome_digest: sha256_digest(enc.to_bytes()),
  })
}

// ============================================================================
// Standalone Encrypted-Artifact Registry Acceptance Fixture Driver (`SCR-036`)
// ============================================================================

///|
/// Structured report emitted by the standalone encrypted-artifact fixture application.
#derive(Eq, Debug)
pub(all) struct AcceptanceFixtureReport {
  checks_passed : Int
  primary_release_digest : @ct.Digest32
  ciphertext_commitment : @ct.Digest32
  envelopes_commitment : @ct.Digest32
  worker_parity_digest_1 : @ct.Digest32
  worker_parity_digest_2 : @ct.Digest32
  worker_parity_digest_4 : @ct.Digest32
  worker_parity_digest_8 : @ct.Digest32
  concurrent_open_digest : @ct.Digest32
  reimport_duplicate_rejected : Bool
  alias_joint_admission_denied : Bool
}

///|
fn make_deterministic_key32(tag : Int) -> FixedArray[Byte] {
  let out = FixedArray::make(32, b'\x00')
  for i = 0; i < 32; i = i + 1 {
    out[i] = ((tag * 37 + i * 13 + 7) & 0xff).to_byte()
  }
  out
}

///|
fn make_deterministic_nonce12(seq : Int) -> FixedArray[Byte] {
  let out = FixedArray::make(12, b'\x00')
  out[0] = b'\x03'
  out[1] = b'\x00'
  out[8] = ((seq >> 24) & 0xff).to_byte()
  out[9] = ((seq >> 16) & 0xff).to_byte()
  out[10] = ((seq >> 8) & 0xff).to_byte()
  out[11] = (seq & 0xff).to_byte()
  out
}

///|
fn run_worker_count_parity_trial(
  worker_count : Int,
  mode : WorkerScheduleMode,
) -> Result[(@ct.Digest32, @ct.Digest32), String] {
  let provider = KeyProvider::new("parity-provider")
  let aead_key = make_deterministic_key32(41)
  let sign_seed = make_deterministic_key32(42)
  let _ = match
    provider.import_aead_key("seal-main", aead_key, 1L, [Seal, Wrap]) {
    Ok(h) => h
    Err(_) => return Err("parity: import aead failed")
  }
  let _ = match provider.add_alias("seal-main", "seal-mirror") {
    Ok(h) => h
    Err(_) => return Err("parity: add alias failed")
  }
  let _ = match
    provider.import_signing_key("pub-signer", sign_seed, 1L, [Sign, Verify]) {
    Ok(h) => h
    Err(_) => return Err("parity: import signer failed")
  }
  let r_alice_pk = x25519_public_key(make_deterministic_key32(51)).unwrap()
  let r_bob_pk = x25519_public_key(make_deterministic_key32(52)).unwrap()
  let r_carol_pk = x25519_public_key(make_deterministic_key32(53)).unwrap()
  let recipients : Array[RecipientSpec] = [
    { recipient_id: "carol", x25519_public_key: r_carol_pk },
    { recipient_id: "alice", x25519_public_key: r_alice_pk },
    { recipient_id: "bob", x25519_public_key: r_bob_pk },
  ]
  let reqs : Array[ArtifactSealRequest] = []
  for i = 0; i < 6; i = i + 1 {
    let ctx : ArtifactContext = {
      registry_id: "selune-artifact-reg",
      artifact_id: "pkg-release-" + i.to_string(),
      release_version: 1,
      content_type: "application/vnd.selune.bundle+bin",
      domain_label: "selune.v030.artifact",
    }
    let payload = @utf8.encode("selune-deterministic-payload-" + i.to_string())
    reqs.push({
      request_id: "parity-req-" + i.to_string(),
      key_alias: if i % 2 == 0 { "seal-main" } else { "seal-mirror" },
      expected_key_epoch: Some(1L),
      signer_alias: "pub-signer",
      expected_signer_epoch: Some(1L),
      nonce: make_deterministic_nonce12(100 + i),
      context: ctx,
      plaintext: payload,
      recipients,
      wrap_seed: make_deterministic_key32(60 + i),
      fault: NoFault,
    })
  }
  // Include an alias collision on nonce 100 in the batch to prove deterministic rejection parity
  reqs.push({
    request_id: "parity-req-alias-clash",
    key_alias: "seal-mirror",
    expected_key_epoch: Some(1L),
    signer_alias: "pub-signer",
    expected_signer_epoch: Some(1L),
    nonce: make_deterministic_nonce12(100),
    context: {
      registry_id: "selune-artifact-reg",
      artifact_id: "pkg-release-clash",
      release_version: 1,
      content_type: "application/vnd.selune.bundle+bin",
      domain_label: "selune.v030.artifact",
    },
    plaintext: b"clash-payload",
    recipients,
    wrap_seed: make_deterministic_key32(79),
    fault: NoFault,
  })

  let reg = ArtifactRegistry::new(
    "selune-artifact-reg",
    @ct.ResourceCeiling::default_v030(),
  )
  match reg.execute_batch(provider, reqs, worker_count, schedule_mode=mode) {
    Err(_) => Err("parity: execute_batch failed")
    Ok(res) => {
      if res.committed_count != 6 || res.rejected_count != 1 {
        return Err("parity: unexpected committed/rejected counts")
      }
      Ok((res.batch_digest, res.registry_state_digest))
    }
  }
}

///|
/// Standalone end-to-end encrypted-artifact registry acceptance fixture (`SCR-036`, `seal.admit`, `seal.reserve`).
/// Invoked by `libs/crypto_jobs/cmd/main.mbt` and tests to verify all required controls.
pub fn run_standalone_acceptance_fixture() -> Result[
  AcceptanceFixtureReport,
  String,
] {
  let mut passed = 0
  let ceiling = @ct.ResourceCeiling::default_v030()

  // 1. Setup isolated provider with aliased AEAD key + Ed25519 publisher signer
  let provider = KeyProvider::new("standalone-artifact-provider")
  let aead_key = make_deterministic_key32(1)
  let sign_seed = make_deterministic_key32(2)
  let _ = match
    provider.import_aead_key("k-seal-primary", aead_key, 1L, [Seal, Wrap]) {
    Ok(h) => h
    Err(_) => return Err("failed to import aead key")
  }
  let _ = match provider.add_alias("k-seal-primary", "k-seal-alias") {
    Ok(h) => h
    Err(_) => return Err("failed to add alias")
  }
  let signer_info = match
    provider.import_signing_key("k-release-signer", sign_seed, 1L, [
      Sign,
      Verify,
    ]) {
    Ok(h) => h
    Err(_) => return Err("failed to import signing key")
  }
  let publisher_pub = hex_to_fixed(signer_info.public_key_hex, 32).unwrap()

  // Non-exportability custody check
  match provider.export_secret("k-seal-primary") {
    Err(ExportForbidden) => passed = passed + 1
    _ => return Err("non-exportable key allowed export")
  }

  // 2. seal.admit: deny joint admission across aliases for same physical (key, nonce),
  // then admit physically independent pair.
  let clash_nonce = make_deterministic_nonce12(1)
  let job_a : EncryptionJobSpec = {
    request_id: "admit-a",
    key_alias: "k-seal-primary",
    expected_key_epoch: Some(1L),
    nonce: clash_nonce,
    intent_digest: sha256_digest(b"intent-a"),
    payload_bytes: 128,
    aad_bytes: 64,
    recipient_count: 2,
  }
  let job_b_alias : EncryptionJobSpec = {
    request_id: "admit-b-alias",
    key_alias: "k-seal-alias",
    expected_key_epoch: Some(1L),
    nonce: clash_nonce,
    intent_digest: sha256_digest(b"intent-b"),
    payload_bytes: 128,
    aad_bytes: 64,
    recipient_count: 2,
  }
  let alias_denied = match
    admit_joint_pair(provider, ceiling, job_a, job_b_alias) {
    Err(rej) => rej.code == ConflictDetected && provider.reservation_count() == 0
    Ok(_) => false
  }
  if !alias_denied {
    return Err("seal.admit failed to reject aliased joint admission atomically")
  }
  passed = passed + 1

  let job_b_indep : EncryptionJobSpec = {
    ..job_b_alias,
    request_id: "admit-b-indep",
    nonce: make_deterministic_nonce12(2),
  }
  match admit_joint_pair(provider, ceiling, job_a, job_b_indep) {
    Ok((aa, ab)) => {
      if !verify_unique_physical_nonce_owners([aa, ab]) {
        return Err("unique physical nonce owner invariant violated")
      }
      passed = passed + 1
    }
    Err(_) => return Err("seal.admit failed to admit physically independent pair")
  }

  // 3. Recipients setup (3 authorized + 1 unauthorized outsider)
  let alice_sk = make_deterministic_key32(10)
  let bob_sk = make_deterministic_key32(11)
  let carol_sk = make_deterministic_key32(12)
  let mallory_sk = make_deterministic_key32(13)
  let recipients : Array[RecipientSpec] = [
    {
      recipient_id: "carol",
      x25519_public_key: x25519_public_key(carol_sk).unwrap(),
    },
    {
      recipient_id: "alice",
      x25519_public_key: x25519_public_key(alice_sk).unwrap(),
    },
    {
      recipient_id: "bob",
      x25519_public_key: x25519_public_key(bob_sk).unwrap(),
    },
  ]

  // 4. Execute batch with primary artifact, cancellation, and mid-encryption worker crash
  let registry = ArtifactRegistry::new("selune-v030-registry", ceiling)
  let primary_ctx : ArtifactContext = {
    registry_id: "selune-v030-registry",
    artifact_id: "selune-release-tarball",
    release_version: 1,
    content_type: "application/x-selune-artifact",
    domain_label: "selune.v030.release",
  }
  let primary_pt = @utf8.encode(
    "Selune v0.3.0 signed encrypted artifact payload for concurrent recipients",
  )
  let crash_nonce = make_deterministic_nonce12(20)
  let cancel_after_nonce = make_deterministic_nonce12(21)
  let cancel_before_nonce = make_deterministic_nonce12(22)
  let primary_nonce = make_deterministic_nonce12(10)

  let batch1 = match
    registry.execute_batch(
      provider,
      [
        {
          request_id: "art-primary-1",
          key_alias: "k-seal-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "k-release-signer",
          expected_signer_epoch: Some(1L),
          nonce: primary_nonce,
          context: primary_ctx,
          plaintext: primary_pt,
          recipients,
          wrap_seed: make_deterministic_key32(30),
          fault: NoFault,
        },
        {
          request_id: "art-crashed-mid-seal",
          key_alias: "k-seal-primary",
          expected_key_epoch: Some(1L),
          signer_alias: "k-release-signer",
          expected_signer_epoch: Some(1L),
          nonce: crash_nonce,
          context: { ..primary_ctx, artifact_id: "crashed-artifact" },
          plaintext: b"interrupted payload",
          recipients,
          wrap_seed: make_deterministic_key32(31),
          fault: CrashDuringWrapping,
        },
        {
          request_id: "art-cancel-after",
          key_alias: "k-seal-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "k-release-signer",
          expected_signer_epoch: Some(1L),
          nonce: cancel_after_nonce,
          context: { ..primary_ctx, artifact_id: "cancelled-after" },
          plaintext: b"cancelled payload",
          recipients,
          wrap_seed: make_deterministic_key32(32),
          fault: CancelDuringSealing,
        },
        {
          request_id: "art-cancel-before",
          key_alias: "k-seal-alias",
          expected_key_epoch: Some(1L),
          signer_alias: "k-release-signer",
          expected_signer_epoch: Some(1L),
          nonce: cancel_before_nonce,
          context: { ..primary_ctx, artifact_id: "cancelled-before" },
          plaintext: b"cancelled early",
          recipients,
          wrap_seed: make_deterministic_key32(33),
          fault: CancelBeforeReserve,
        },
      ],
      4,
      schedule_mode=ReverseLaneOrder,
    ) {
    Err(_) => return Err("batch1 execution failed")
    Ok(r) => r
  }
  if batch1.committed_count != 1 ||
    batch1.crashed_count != 1 ||
    batch1.cancelled_count != 2 {
    return Err("batch1 counts mismatch")
  }
  passed = passed + 1

  let primary_bundle = match
    registry.get_artifact("selune-release-tarball", 1) {
    None => return Err("primary bundle missing from registry")
    Some(b) => b
  }
  // Crashed and cancelled artifacts MUST NOT appear in committed registry
  if registry.get_artifact("crashed-artifact", 1) != None ||
    registry.get_artifact("cancelled-after", 1) != None {
    return Err("uncommitted artifact leaked into registry")
  }
  passed = passed + 1

  // 5. Concurrent recipients opening + wrong recipient key + unauthorized recipient + bad context
  let open_reqs : Array[RecipientOpenRequest] = [
    {
      recipient_id: "alice",
      x25519_secret_key: alice_sk,
      expected_context: primary_ctx,
    },
    {
      recipient_id: "bob",
      x25519_secret_key: bob_sk,
      expected_context: primary_ctx,
    },
    {
      recipient_id: "carol",
      x25519_secret_key: carol_sk,
      expected_context: primary_ctx,
    },
    // Wrong recipient secret key (Bob trying Alice's envelope)
    {
      recipient_id: "alice",
      x25519_secret_key: bob_sk,
      expected_context: primary_ctx,
    },
    // Unauthorized outsider not in recipient list
    {
      recipient_id: "mallory",
      x25519_secret_key: mallory_sk,
      expected_context: primary_ctx,
    },
    // Bad context (altered domain label)
    {
      recipient_id: "alice",
      x25519_secret_key: alice_sk,
      expected_context: { ..primary_ctx, domain_label: "wrong.domain" },
    },
  ]
  let open1 = match
    concurrent_open_recipients(
      primary_bundle,
      publisher_pub,
      open_reqs,
      1,
      schedule_mode=ForwardLaneOrder,
    ) {
    Ok(r) => r
    Err(_) => return Err("concurrent open (w=1) failed")
  }
  let open4 = match
    concurrent_open_recipients(
      primary_bundle,
      publisher_pub,
      open_reqs,
      4,
      schedule_mode=InterleavedRoundRobin,
    ) {
    Ok(r) => r
    Err(_) => return Err("concurrent open (w=4) failed")
  }
  if open1.opened_count != 3 ||
    open1.denied_count != 3 ||
    open1.outcome_digest != open4.outcome_digest {
    return Err("concurrent recipient open counts or determinism mismatch")
  }
  for idx = 0; idx < 3; idx = idx + 1 {
    match open1.records[idx].result {
      Ok(pt) =>
        if !ct_equal_bytes(pt, primary_pt) {
          return Err("decrypted plaintext mismatch")
        }
      Err(_) => return Err("authorized recipient failed to open")
    }
  }
  if open1.records[3].result != Err(UnauthorizedOperation) ||
    open1.records[4].result != Err(UnauthorizedOperation) ||
    open1.records[5].result != Err(BoundaryMismatch) {
    return Err("unexpected denial error code for wrong key / outsider / bad context")
  }
  passed = passed + 1

  // 6. Altered envelope rejection
  let bad_envs : Array[RecipientEnvelope] = []
  for env in primary_bundle.envelopes {
    let ct_copy = FixedArray::make(env.wrapped_cek_ciphertext.length(), b'\x00')
    for k = 0; k < env.wrapped_cek_ciphertext.length(); k = k + 1 {
      ct_copy[k] = env.wrapped_cek_ciphertext[k]
    }
    if env.recipient_id == "bob" {
      ct_copy[0] = (ct_copy[0].to_int() ^ 0x80).to_byte()
    }
    bad_envs.push({
      ..env,
      wrapped_cek_ciphertext: Bytes::from_array(ct_copy),
    })
  }
  let tampered_bundle : SealedArtifactBundle = {
    ..primary_bundle,
    envelopes: bad_envs,
  }
  match
    open_artifact_for_recipient(
      tampered_bundle,
      primary_ctx,
      publisher_pub,
      "alice",
      alice_sk,
    ) {
    Err(InvalidProof) => passed = passed + 1
    _ => return Err("altered envelope was not deterministically rejected")
  }

  // 7. Cold restart + key reimport under brand-new alias -> previously reserved & crashed nonces MUST stay rejected (`seal.reserve`)
  let journal = provider.export_durable_journal()
  let restarted_provider = match
    KeyProvider::restore_from_durable_journal(journal) {
    Ok(p) => p
    Err(_) => return Err("journal restore failed")
  }
  let restarted_registry = registry.simulate_restart()
  // Reimport the exact same physical AEAD key bytes under a brand-new alias & bumped epoch
  let _ = match
    restarted_provider.import_aead_key("k-seal-reimported", aead_key, 2L, [
      Seal,
      Wrap,
    ]) {
    Ok(h) => h
    Err(_) => return Err("reimport aead key failed")
  }
  let _ = match
    restarted_provider.import_signing_key("k-signer-reimported", sign_seed, 2L, [
      Sign,
      Verify,
    ]) {
    Ok(h) => h
    Err(_) => return Err("reimport signing key failed")
  }

  let post_restart = match
    restarted_registry.execute_batch(
      restarted_provider,
      [
        // Retry with crashed worker's nonce after restart + reimport -> MUST reject NonceAlreadyReserved
        {
          request_id: "post-restart-dup-crashed",
          key_alias: "k-seal-reimported",
          expected_key_epoch: Some(2L),
          signer_alias: "k-signer-reimported",
          expected_signer_epoch: Some(2L),
          nonce: crash_nonce,
          context: { ..primary_ctx, artifact_id: "crashed-artifact" },
          plaintext: b"retry with old nonce",
          recipients,
          wrap_seed: make_deterministic_key32(35),
          fault: NoFault,
        },
        // Retry with previously committed primary nonce after reimport -> MUST reject NonceAlreadyReserved
        {
          request_id: "post-restart-dup-committed",
          key_alias: "k-seal-reimported",
          expected_key_epoch: Some(2L),
          signer_alias: "k-signer-reimported",
          expected_signer_epoch: Some(2L),
          nonce: primary_nonce,
          context: { ..primary_ctx, artifact_id: "dup-committed-attempt" },
          plaintext: b"retry with primary nonce",
          recipients,
          wrap_seed: make_deterministic_key32(36),
          fault: NoFault,
        },
        // Retry with fresh nonce (or previously CancelBeforeReserve nonce) -> MUST succeed!
        {
          request_id: "post-restart-fresh-recovery",
          key_alias: "k-seal-reimported",
          expected_key_epoch: Some(2L),
          signer_alias: "k-signer-reimported",
          expected_signer_epoch: Some(2L),
          nonce: cancel_before_nonce,
          context: { ..primary_ctx, artifact_id: "recovered-artifact" },
          plaintext: b"recovered after restart with fresh nonce",
          recipients,
          wrap_seed: make_deterministic_key32(37),
          fault: NoFault,
        },
      ],
      2,
    ) {
    Ok(r) => r
    Err(_) => return Err("post-restart batch failed")
  }
  let reimport_dup_rejected = match
    (post_restart.records[0].outcome, post_restart.records[1].outcome) {
    (Rejected(NonceAlreadyReserved, _), Rejected(NonceAlreadyReserved, _)) =>
      true
    _ => false
  }
  if !reimport_dup_rejected || post_restart.committed_count != 1 {
    return Err("post-restart duplicate nonce rejection or fresh recovery failed")
  }
  passed = passed + 1

  // 8. RB-21 cross-artifact CEK isolation: recipient of Artifact A (Alice-only) unwraps cek_A
  //    and attempts to decrypt Artifact B (Bob-only, same provider master key) -> MUST FAIL!
  let iso_ctx_a : ArtifactContext = {
    ..primary_ctx,
    artifact_id: "rb21-iso-a",
    release_version: 1,
  }
  let iso_ctx_b : ArtifactContext = {
    ..primary_ctx,
    artifact_id: "rb21-iso-b",
    release_version: 1,
  }
  let iso_batch = match
    restarted_registry.execute_batch(
      restarted_provider,
      [
        {
          request_id: "rb21-seal-a",
          key_alias: "k-seal-reimported",
          expected_key_epoch: Some(2L),
          signer_alias: "k-signer-reimported",
          expected_signer_epoch: Some(2L),
          nonce: make_deterministic_nonce12(201),
          context: iso_ctx_a,
          plaintext: b"artifact-A-secret-for-alice-only",
          recipients: [
            {
              recipient_id: "alice",
              x25519_public_key: x25519_public_key(alice_sk).unwrap(),
            },
          ],
          wrap_seed: make_deterministic_key32(90),
          fault: NoFault,
        },
        {
          request_id: "rb21-seal-b",
          key_alias: "k-seal-reimported",
          expected_key_epoch: Some(2L),
          signer_alias: "k-signer-reimported",
          expected_signer_epoch: Some(2L),
          nonce: make_deterministic_nonce12(202),
          context: iso_ctx_b,
          plaintext: b"artifact-B-secret-for-bob-only",
          recipients: [
            {
              recipient_id: "bob",
              x25519_public_key: x25519_public_key(bob_sk).unwrap(),
            },
          ],
          wrap_seed: make_deterministic_key32(90),
          fault: NoFault,
        },
      ],
      2,
    ) {
    Ok(r) => r
    Err(_) => return Err("rb21 isolation batch failed")
  }
  if iso_batch.committed_count != 2 {
    return Err("rb21 isolation batch did not commit both artifacts")
  }
  let iso_bundle_a = restarted_registry.get_artifact("rb21-iso-a", 1).unwrap()
  let iso_bundle_b = restarted_registry.get_artifact("rb21-iso-b", 1).unwrap()
  // Unwrap Alice's per-artifact CEK from Artifact A
  let env_a = iso_bundle_a.envelopes[0]
  let alice_pub = x25519_public_key(alice_sk).unwrap()
  let sh_a = x25519_scalarmult(alice_sk, env_a.ephemeral_public_key).unwrap()
  let wk_a = derive_recipient_wrap_key(
    sh_a,
    iso_ctx_a.digest(),
    "alice",
    env_a.ephemeral_public_key,
    alice_pub,
  ).unwrap()
  let waad_a = build_recipient_wrap_aad(
    iso_ctx_a.digest(),
    "alice",
    env_a.ephemeral_public_key,
    alice_pub,
  )
  let cek_a_bytes = chacha20_poly1305_open(
    wk_a,
    env_a.wrap_nonce,
    waad_a,
    env_a.wrapped_cek_ciphertext,
    env_a.wrapped_cek_tag,
  ).unwrap()
  let cek_a = bytes_to_fixed(cek_a_bytes, 32).unwrap()
  if ct_equal_fixed(cek_a, aead_key) {
    return Err("RB-21 violation: unwrapped CEK equals provider master key")
  }
  let aad_b = build_artifact_aead_aad(
    iso_ctx_b,
    iso_bundle_b.aead_suite,
    iso_bundle_b.wrap_suite,
    iso_bundle_b.sig_suite,
  )
  match
    chacha20_poly1305_open(
      cek_a,
      iso_bundle_b.nonce,
      aad_b,
      iso_bundle_b.ciphertext,
      iso_bundle_b.aead_tag,
    ) {
    None => ()
    Some(_) =>
      return Err(
        "RB-21 violation: Artifact A CEK decrypted Artifact B under same provider key",
      )
  }
  passed = passed + 1

  // 9. Multi-worker determinism parity across worker counts 1, 2, 4, 8 and different schedules
  let (d1, s1) = match run_worker_count_parity_trial(1, ForwardLaneOrder) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let (d2, s2) = match run_worker_count_parity_trial(2, ReverseLaneOrder) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let (d4, s4) = match run_worker_count_parity_trial(4, InterleavedRoundRobin) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  let (d8, s8) = match run_worker_count_parity_trial(8, ReverseLaneOrder) {
    Ok(p) => p
    Err(e) => return Err(e)
  }
  if d1 != d2 || d1 != d4 || d1 != d8 || s1 != s2 || s1 != s4 || s1 != s8 {
    return Err("worker-count determinism parity failed")
  }
  passed = passed + 1

  Ok({
    checks_passed: passed,
    primary_release_digest: primary_bundle.bundle_digest,
    ciphertext_commitment: primary_bundle.ciphertext_commitment,
    envelopes_commitment: primary_bundle.envelopes_commitment,
    worker_parity_digest_1: d1,
    worker_parity_digest_2: d2,
    worker_parity_digest_4: d4,
    worker_parity_digest_8: d8,
    concurrent_open_digest: open1.outcome_digest,
    reimport_duplicate_rejected: reimport_dup_rejected,
    alias_joint_admission_denied: alias_denied,
  })
}
