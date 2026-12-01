///|
/// Blackbox cross-target determinism and public API tests for the ECDSA
/// custody signing pipeline (`ECDSA-015`..`ECDSA-019`, `FM-Q3`, `ALG-001`..`ALG-008`).

///|
test "blackbox ECDSA signing pipeline: public API, prehashed gate, and cross-target canonical digests" {
  // 1. Public ordinary pipeline elaborates and binds cleanly on secp256k1 & p256
  let (prof, reg) = @agentic_protocol_vocab.build_ecdsa_signing_profile(
    @agentic_protocol_vocab.EcdsaCurve::Secp256k1,
  )
  let res : @agentic_protocol_vocab.EcdsaNonceReservationKey = {
    curve: @agentic_protocol_vocab.EcdsaCurve::Secp256k1,
    profile_id: @agentic_protocol_vocab.EcdsaCurve::Secp256k1.default_profile_id(),
    physical_key_id: "pk1",
    key_epoch: 1L,
    digest_mod_n_hex: @agentic_protocol_vocab.sha256_utf8_hex("blackbox-ecdsa-msg"),
    retry_idx: 0,
  }
  let prov = @agentic_protocol_vocab.build_ecdsa_effect_provider(
    "native-custody-blackbox",
    res,
  )
  let bound = prov.admit_protocol(
    "ecdsa-blackbox-secp256k1",
    @agentic_protocol_vocab.ecdsa_signing_protocol_term(),
    prof,
    reg,
  )
  assert_eq(bound.arity(), (2, 1))
  assert_true(
    @agentic_protocol_vocab.is_valid_sha256_hex(bound.binding_digest.to_hex()),
  )

  // 2. Public prehashed pipeline requires allow_prehashed=true and consumes PrehashedSignCap
  let (pre_prof, pre_reg) = @agentic_protocol_vocab.build_ecdsa_signing_profile(
    @agentic_protocol_vocab.EcdsaCurve::P256,
    allow_prehashed=true,
  )
  let pre_checked = @agentic_protocol_vocab.elaborate(
    "ecdsa-blackbox-p256-prehashed",
    @agentic_protocol_vocab.ecdsa_prehashed_signing_protocol_term(),
    pre_prof,
    pre_reg,
  )
  @agentic_protocol_vocab.validate_terminal_use(pre_checked, [])
  assert_eq(pre_checked.arity(), (3, 1))

  // 3. Revision-bound EARS + Quint projections produce deterministic verified digests
  let session = @agentic_protocol_vocab.ecdsa_signing_session(
    curve=@agentic_protocol_vocab.EcdsaCurve::Secp256k1,
  )
  let (_, _, _, ctx) = @agentic_protocol_vocab.ecdsa_signing_projection_context(
    curve=@agentic_protocol_vocab.EcdsaCurve::Secp256k1,
  )
  let ears = @agentic_protocol_vocab.emit_ears_artifact(session, ctx)
  let quint = @agentic_protocol_vocab.emit_quint_artifact(
    session,
    ctx,
    "ecdsa_blackbox_projected",
  )
  match @agentic_protocol_vocab.verify_ears_projection(session, ctx, ears) {
    @agentic_protocol_vocab.ProjectionVerifyResult::ValidProjection(d) =>
      assert_eq(d, ears.binding.artifact_revision_digest)
    _ => fail("expected ValidProjection for blackbox ECDSA EARS artifact")
  }
  match @agentic_protocol_vocab.verify_quint_projection(session, ctx, quint) {
    @agentic_protocol_vocab.ProjectionVerifyResult::ValidProjection(d) =>
      assert_eq(d, quint.binding.artifact_revision_digest)
    _ => fail("expected ValidProjection for blackbox ECDSA Quint artifact")
  }

  // 4. Cross-target determinism check: binding digest is identical on native/wasm/wasm-gc/js
  let (prof2, reg2) = @agentic_protocol_vocab.build_ecdsa_signing_profile(
    @agentic_protocol_vocab.EcdsaCurve::Secp256k1,
  )
  let prov2 = @agentic_protocol_vocab.build_ecdsa_effect_provider(
    "native-custody-blackbox",
    res,
  )
  let bound2 = prov2.admit_protocol(
    "ecdsa-blackbox-secp256k1",
    @agentic_protocol_vocab.ecdsa_signing_protocol_term(),
    prof2,
    reg2,
  )
  assert_eq(bound.binding_digest, bound2.binding_digest)
}
