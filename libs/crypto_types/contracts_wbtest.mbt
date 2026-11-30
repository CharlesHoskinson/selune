///|
test "crypto_types: suite tags, error codes, digest32, key policy, and strict proof receipt" {
  assert_eq(
    CryptoSuite::from_wire_tag(CryptoSuite::Ed25519Pure.wire_tag()),
    Some(Ed25519Pure),
  )
  assert_eq(CryptoSuite::from_wire_tag(99), None)
  assert_eq(ProtocolErrorCode::Ok.code(), 0)
  assert_eq(ProtocolErrorCode::OutOfGas.code(), 3001)

  let z = Digest32::zero()
  assert_eq(
    z.to_hex(),
    "0000000000000000000000000000000000000000000000000000000000000000",
  )
  assert_eq(Digest32::from_bytes(z.to_bytes()), Some(z))
  assert_eq(Digest32::from_bytes(b"short"), None)

  let pol : KeyPolicy = {
    key_id: "k-1",
    suite: Ed25519Pure,
    key_epoch: 1L,
    exportable: false,
    revoked: false,
    allowed_ops: [Sign, Verify],
  }
  assert_true(pol.allows(Sign))
  assert_false(pol.allows(Seal))
  let revoked_pol = { ..pol, revoked: true, }
  assert_false(revoked_pol.allows(Sign))

  let empty_rcpt : ProofReceipt = {
    package_name: "p",
    target: Native,
    prelude: MachineInt,
    toolchain_version: "0.1.20261126",
    solver_version: "z3-5.3.3",
    whyml_digest: "abc",
    candidate_digest: "cand1",
    dependencies: [],
    goals: [],
  }
  // SCR-010: empty goal inventory MUST fail strict gate
  assert_false(empty_rcpt.is_strictly_proved(MachineInt, "cand1"))
  let good_rcpt : ProofReceipt = {
    ..empty_rcpt,
    goals: [
      {
        symbol: "f",
        goal_id: "g0",
        source_span: "a.mbt:1",
        verdict: Proved,
        assumptions: [],
      },
    ],
  }
  assert_true(good_rcpt.is_strictly_proved(MachineInt, "cand1"))
  // Reject default unbounded prelude as evidence for machine-int policy
  assert_false(
    { ..good_rcpt, prelude: DefaultUnbounded, }.is_strictly_proved(
      MachineInt,
      "cand1",
    ),
  )
  // Reject stale candidate digest
  assert_false(good_rcpt.is_strictly_proved(MachineInt, "cand2"))
}
