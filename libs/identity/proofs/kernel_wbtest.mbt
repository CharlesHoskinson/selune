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
  assert_true(q03_reader_pin_allowed(true, 1, true, 21, 21, true))
  assert_true(q03_reader_pin_allowed(true, 0, true, 21, 21, true))
  // Missing receipt, failing/inconclusive/NEEDS-RUN verdict, partial pass, wrong digest, bad binary pin
  assert_false(q03_reader_pin_allowed(false, 1, true, 21, 21, true))
  assert_false(q03_reader_pin_allowed(true, 2, true, 21, 21, true))
  assert_false(q03_reader_pin_allowed(true, 5, true, 21, 21, true))
  assert_false(q03_reader_pin_allowed(true, 9, true, 21, 21, true))
  assert_false(q03_reader_pin_allowed(true, -1, true, 21, 21, true))
  assert_false(q03_reader_pin_allowed(true, 1, false, 21, 21, true))
  assert_false(q03_reader_pin_allowed(true, 1, true, 20, 21, true))
  assert_false(q03_reader_pin_allowed(true, 1, true, 0, 0, true))
  assert_false(q03_reader_pin_allowed(true, 1, true, 21, 21, false))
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

  // Changing priority, check, timeout preserves identity digest input
  assert_true(q03_digest_input_invariant(42, 0, 100, 10, 42, 1, 200, 30))
  // Changing statement hash changes identity digest input
  assert_false(q03_digest_input_invariant(42, 0, 100, 10, 43, 0, 100, 10))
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
test "q03 kernel: validator binary pin and fail-closed spec gate (Q03-11..Q03-15)" {
  assert_true(q03_validator_binary_pin_valid(true, false, true, true, true))
  assert_false(q03_validator_binary_pin_valid(false, false, true, true, true))
  assert_false(q03_validator_binary_pin_valid(true, true, true, true, true))
  assert_false(q03_validator_binary_pin_valid(true, false, false, true, true))
  assert_false(q03_validator_binary_pin_valid(true, false, true, false, true))
  assert_false(q03_validator_binary_pin_valid(true, false, true, true, false))

  // All clear -> passes
  assert_true(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, true,
    ),
  )
  // Single fault in each dimension fails closed
  assert_false(
    q03_spec_gate_passes(
      false, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 1, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 1, 0, 0, 0, 0, 15, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 1, 0, 0, 0, 15, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 1, 0, 0, 15, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 1, 0, 15, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 1, 15, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 0, true, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, false, true, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, false, 1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, -1, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 5, true, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, false, false, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, true, true,
    ),
  )
  assert_false(
    q03_spec_gate_passes(
      true, 0, 0, 0, 0, 0, 0, 15, true, true, 1, true, false, false,
    ),
  )
}
