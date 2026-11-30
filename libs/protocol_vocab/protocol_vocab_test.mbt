///|
/// Blackbox public-API integration tests verifying external consumers can use
/// `hoskinson/agentic_protocol_vocab` end-to-end across all 4 targets (`native`,
/// `wasm`, `wasm-gc`, `js`) with bit-for-bit identical digests.

///|
test "blackbox: cross-target deterministic digests and end-to-end vocabulary pipeline" {
  let (profile, reg) = @agentic_protocol_vocab.build_seal_profile()
  let term = @agentic_protocol_vocab.ProtocolTerm::Seq(
    Step("seal", ["n1"]),
    Seq(Convert("conv_writer_to_publisher"), Step("commit_publish", [])),
  )
  let checked = @agentic_protocol_vocab.elaborate(
    "blackbox-seal-commit",
    term,
    profile,
    reg,
  )
  @agentic_protocol_vocab.validate_terminal_use(checked, [])

  let phys : @ct.NonceIdentity = {
    key_id: "k-bb-1",
    key_epoch: 1L,
    nonce_hex: "00112233445566778899aabb",
  }
  let prov = @agentic_protocol_vocab.EffectProvider::new("prov-bb", [
    ("n1", NonceRes(phys)),
  ])
  let bound = prov.admit_protocol("blackbox-seal-commit", term, profile, reg)
  assert_eq(bound.arity(), (3, 1))
  assert_eq(bound.resolved_effects.length(), 1)

  let sess = @agentic_protocol_vocab.pilot_signing_session()
  let proj = @agentic_protocol_vocab.project_roles(sess)
  assert_eq(proj.reachable_clause_ids.length(), 5)
  let ears = @agentic_protocol_vocab.emit_ears_artifact(sess)
  let quint = @agentic_protocol_vocab.emit_quint_artifact(sess, "phases")
  assert_eq(
    @agentic_protocol_vocab.verify_ears_projection(sess, ears),
    ValidProjection(ears.binding.artifact_revision_digest),
  )
  assert_eq(
    @agentic_protocol_vocab.verify_quint_projection(sess, quint),
    ValidProjection(quint.binding.artifact_revision_digest),
  )
  // Digest length and determinism check across all 4 targets
  assert_eq(ears.binding.artifact_revision_digest.to_hex().length(), 64)
  assert_eq(
    ears.binding.artifact_revision_digest,
    quint.binding.artifact_revision_digest,
  )
  assert_eq(
    ears.binding.artifact_revision_digest.to_hex(),
    "94c4dd5ee29733520bc53a86ca24dce3badee8a7bfdb985447797319c7c447e7",
  )
  assert_eq(
    bound.binding_digest.to_hex(),
    "297dd36e59edd83b555565d12a9218be7adc9e15a5caae04c933dff7fc02870b",
  )
}
