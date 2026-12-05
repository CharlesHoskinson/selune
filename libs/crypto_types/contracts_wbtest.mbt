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
  let cd_g0 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
  let cd_other = "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  let good_rcpt : ProofReceipt = {
    ..empty_rcpt,
    goals: [
      {
        symbol: "f",
        goal_id: "g0",
        source_span: "a.mbt:1",
        verdict: Proved,
        assumptions: [],
        contract_digest: cd_g0,
      },
    ],
  }
  assert_true(good_rcpt.is_strictly_proved(MachineInt, "cand1"))
  assert_true(
    good_rcpt.is_strictly_proved_for_goal_contracts(MachineInt, "cand1", [
      ("g0", cd_g0),
    ]),
  )
  // Reject non-64-hex or empty contract_digest
  let bad_cd_rcpt : ProofReceipt = {
    ..good_rcpt,
    goals: [{ ..good_rcpt.goals[0], contract_digest: "not-64-hex", }],
  }
  assert_false(bad_cd_rcpt.is_strictly_proved(MachineInt, "cand1"))
  assert_false(
    bad_cd_rcpt.is_strictly_proved_for_goal_contracts(MachineInt, "cand1", [
      ("g0", cd_g0),
    ]),
  )
  // Reject mismatched goal contract_digest
  assert_false(
    good_rcpt.is_strictly_proved_for_goal_contracts(MachineInt, "cand1", [
      ("g0", cd_other),
    ]),
  )
  // Reject extra unexpected goal (even if Proved!) and extra unproved sibling goal
  let extra_proved_rcpt : ProofReceipt = {
    ..good_rcpt,
    goals: good_rcpt.goals +
    [
      {
        symbol: "h",
        goal_id: "g_extra",
        source_span: "a.mbt:2",
        verdict: Proved,
        assumptions: [],
        contract_digest: cd_other,
      },
    ],
  }
  assert_false(
    extra_proved_rcpt.is_strictly_proved_for_goal_contracts(
      MachineInt,
      "cand1",
      [("g0", cd_g0)],
    ),
  )
  let extra_unproved_rcpt : ProofReceipt = {
    ..good_rcpt,
    goals: good_rcpt.goals +
    [
      {
        symbol: "h",
        goal_id: "g_bad",
        source_span: "a.mbt:2",
        verdict: Unknown,
        assumptions: [],
        contract_digest: cd_other,
      },
    ],
  }
  assert_false(extra_unproved_rcpt.is_strictly_proved(MachineInt, "cand1"))
  // Reject duplicate goal_ids
  let dup_rcpt : ProofReceipt = {
    ..good_rcpt,
    goals: [good_rcpt.goals[0], good_rcpt.goals[0]],
  }
  assert_false(
    dup_rcpt.is_strictly_proved_for_goal_contracts(MachineInt, "cand1", [
      ("g0", cd_g0),
    ]),
  )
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

///|
test "A4: Digest32 defensive copy prevents external array mutation aliasing" {
  let src = FixedArray::make(32, b'\x11')
  let d = Digest32::from_fixed(src).unwrap()
  // Mutating the source array after construction must not alter Digest32
  src[0] = b'\xFF'
  src[31] = b'\xAA'
  let out = d.to_bytes()
  assert_eq(out.length(), 32)
  assert_eq(out[0], b'\x11')
  assert_eq(out[31], b'\x11')
  // Round-trip through immutable Bytes produces an equal independent Digest32
  let d2 = Digest32::from_bytes(out).unwrap()
  assert_eq(d2, d)
  assert_eq(
    d2.to_hex(),
    "1111111111111111111111111111111111111111111111111111111111111111",
  )
}
