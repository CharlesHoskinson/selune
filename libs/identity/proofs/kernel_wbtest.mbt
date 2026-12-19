///|
/// Executable positive and negative witness tests for the Q03 `moon prove` kernel.

///|
test "q03 kernel: authoritative MoonBit identity governance (Q03-01)" {
  assert_true(q03_identity_authority_allowed(true, false, true))
  assert_false(q03_identity_authority_allowed(true, true, true))
  assert_false(q03_identity_authority_allowed(false, false, true))
  assert_false(q03_identity_authority_allowed(true, false, false))
}

///|
test "q03 kernel: reader conformance pin gate (Q03-03)" {
  assert_true(
    q03_reader_pin_allowed(true, true, 1, true, true, 21, 21, 21, true, true),
  )
  assert_true(
    q03_reader_pin_allowed(true, true, 0, true, true, 21, 21, 21, true, true),
  )
  // Missing receipt, mismatched reader name, failing/inconclusive/NEEDS-RUN verdict,
  // changed exercised corpus, mismatched expected digest, subset vector count, partial pass,
  // empty published corpus, bad binary pin, non-empty failures
  assert_false(
    q03_reader_pin_allowed(false, true, 1, true, true, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, false, 1, true, true, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 2, true, true, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 5, true, true, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 9, true, true, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, -1, true, true, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 1, false, true, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 1, true, false, 21, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 1, true, true, 20, 21, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 1, true, true, 1, 1, 21, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 1, true, true, 0, 0, 0, true, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 1, true, true, 21, 21, 21, false, true),
  )
  assert_false(
    q03_reader_pin_allowed(true, true, 1, true, true, 21, 21, 21, true, false),
  )
}

///|
test "q03 kernel: priority paragraph kind and digest field exclusion (Q03-05, Q03-06, Q03-07, Q03-10)" {
  assert_eq(q03_priority_paragraph_kind(0), 0)
  assert_eq(q03_priority_paragraph_kind(1), 1)
  assert_eq(q03_priority_paragraph_kind(2), 1)
  assert_eq(q03_priority_paragraph_kind(3), 1)
  assert_eq(q03_priority_paragraph_kind(-1), -1)
  assert_eq(q03_priority_paragraph_kind(4), -1)

  assert_true(q03_field_affects_digest(0))
  for f = 1; f <= 6; f = f + 1 {
    assert_false(q03_field_affects_digest(f))
  }
  assert_false(q03_field_affects_digest(-1))
  assert_false(q03_field_affects_digest(7))

  // Shared byte-level digest-input projection: domain || 0x00 || statement_utf8
  let domain = Bytes::from_array([b'd', b'r', b'w'])
  let stmt_a = Bytes::from_array([b'T', b'h', b'e', b'.'])
  let stmt_b = Bytes::from_array([b'T', b'h', b'e', b'!'])
  let p_must = Bytes::from_array([b'M', b'U', b'S', b'T'])
  let p_should = Bytes::from_array([b'S', b'H', b'O', b'U', b'L', b'D'])
  let chk_a = Bytes::from_array([b'a'])
  let chk_b = Bytes::from_array([b'b', b'c'])
  let ceil_a = Bytes::from_array([b'L', b'0'])
  let ceil_b = Bytes::from_array([b'L', b'3'])

  let proj = q03_project_digest_input_bytes(
    domain, stmt_a, 0, p_must, chk_a, 10, ceil_a,
  )
  assert_eq(proj.length(), 8)
  assert_eq(proj[0], b'd')
  assert_eq(proj[1], b'r')
  assert_eq(proj[2], b'w')
  assert_eq(proj[3], b'\x00')
  assert_eq(proj[4], b'T')
  assert_eq(proj[5], b'h')
  assert_eq(proj[6], b'e')
  assert_eq(proj[7], b'.')

  // Independence of EVERY excluded field (priority, check, timeout, evidence_ceiling)
  assert_true(
    q03_digest_input_projection_independent(
      domain, stmt_a, 0, p_must, chk_a, 10, ceil_a, stmt_a, 1, p_should, chk_a,
      10, ceil_a,
    ),
  )
  assert_true(
    q03_digest_input_projection_independent(
      domain, stmt_a, 0, p_must, chk_a, 10, ceil_a, stmt_a, 0, p_must, chk_b, 10,
      ceil_a,
    ),
  )
  assert_true(
    q03_digest_input_projection_independent(
      domain, stmt_a, 0, p_must, chk_a, 10, ceil_a, stmt_a, 0, p_must, chk_a, 30,
      ceil_a,
    ),
  )
  assert_true(
    q03_digest_input_projection_independent(
      domain, stmt_a, 0, p_must, chk_a, 10, ceil_a, stmt_a, 0, p_must, chk_a, 10,
      ceil_b,
    ),
  )
  // Statement sensitivity: changing even 1 byte in statement changes projection
  assert_false(
    q03_digest_input_projection_independent(
      domain, stmt_a, 0, p_must, chk_a, 10, ceil_a, stmt_b, 0, p_must, chk_a, 10,
      ceil_a,
    ),
  )
  let proj_b = q03_project_digest_input_bytes(
    domain, stmt_b, 0, p_must, chk_a, 10, ceil_a,
  )
  assert_true(q03_projected_bytes_equal(proj, proj))
  assert_false(q03_projected_bytes_equal(proj, proj_b))
}

///|
test "q03 kernel: 500-char cap without waiver and overflow-safe sum (Q03-08)" {
  assert_true(q03_new_requirement_length_ok(0, false))
  assert_true(q03_new_requirement_length_ok(500, false))
  assert_true(q03_new_requirement_length_ok(500, true))
  assert_false(q03_new_requirement_length_ok(501, false))
  assert_false(q03_new_requirement_length_ok(501, true))
  assert_false(q03_new_requirement_length_ok(-1, true))

  // 484 + 2 ("\n\n") + 14 ("Priority MUST.") = 500 -> accepted
  assert_true(q03_generated_total_len_ok(484, 14, false))
  // 485 + 2 + 14 = 501 -> rejected even with waiver
  assert_false(q03_generated_total_len_ok(485, 14, false))
  assert_false(q03_generated_total_len_ok(485, 14, true))
  // Zero/negative/huge lengths safely rejected
  assert_false(q03_generated_total_len_ok(0, 14, false))
  assert_false(q03_generated_total_len_ok(100, 0, false))
  assert_false(q03_generated_total_len_ok(2147483647, 14, false))
}

///|
test "q03 kernel: legacy overlong requirement migration (Q03-09)" {
  assert_true(q03_legacy_migration_valid(501, 2, true, true, true, true))
  assert_false(q03_legacy_migration_valid(500, 2, true, true, true, true))
  assert_false(q03_legacy_migration_valid(600, 1, true, true, true, true))
  assert_false(q03_legacy_migration_valid(600, 2, false, true, true, true))
  assert_false(q03_legacy_migration_valid(600, 2, true, false, true, true))
  assert_false(q03_legacy_migration_valid(600, 2, true, true, false, true))
  assert_false(q03_legacy_migration_valid(600, 2, true, true, true, false))
}

///|
test "q03 kernel: validator binary pin, receipt identity binding, and fail-closed spec gate (Q03-11..Q03-15)" {
  assert_true(
    q03_validator_binary_pin_valid(true, true, false, true, true, true),
  )
  assert_false(
    q03_validator_binary_pin_valid(false, true, false, true, true, true),
  )
  assert_false(
    q03_validator_binary_pin_valid(true, false, false, true, true, true),
  )
  assert_false(
    q03_validator_binary_pin_valid(true, true, true, true, true, true),
  )
  assert_false(
    q03_validator_binary_pin_valid(true, true, false, false, true, true),
  )
  assert_false(
    q03_validator_binary_pin_valid(true, true, false, true, false, true),
  )
  assert_false(
    q03_validator_binary_pin_valid(true, true, false, true, true, false),
  )

  // Validator receipt identity and gate-tree binding (Q03-14 + Q03-15)
  assert_true(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 1, true, false, true, true, true, true,
    ),
  )
  assert_true(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 0, true, false, true, true, true, true,
    ),
  )
  // Single fault in each binding dimension fails closed
  assert_false(
    q03_validator_receipt_bound_to_pin(
      false, true, true, true, 1, true, false, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, false, true, true, 1, true, false, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, false, true, 1, true, false, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, false, 1, true, false, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, -1, true, false, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 5, true, false, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 1, false, false, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 1, true, true, true, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 1, true, false, false, true, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 1, true, false, true, false, true, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 1, true, false, true, true, false, true,
    ),
  )
  assert_false(
    q03_validator_receipt_bound_to_pin(
      true, true, true, true, 1, true, false, true, true, true, false,
    ),
  )

  // All clear -> passes
  assert_true(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, true, true,
    ),
  )
  // Single fault in each dimension fails closed
  assert_false(
    q03_spec_gate_passes(
      false, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 1, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 1, 0, 0, 0, 0, 15, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 1, 0, 0, 0, 15, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 1, 0, 0, 15, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 1, 0, 15, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 1, 15, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 0, true, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, false, true, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, false, 1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, -1, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 5, true, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, false, false, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, true, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, true, false,
    ),
  )
}
