///|
/// Positive and negative witness tests for the proved Q05 + Q14-30 toolchain
/// lock kernels (`hoskinson/agentic_toolchain/proofs`).

///|
test "Q05-01 proved digest framing and length-prefix bounds witnesses" {
  // Positive witnesses
  assert_true(q05_digest_framing_valid(3, true, true, true, true, true))
  assert_true(q05_length_prefix_entry_bounds(14, 64))
  // Negative / hypothesis-drop witnesses
  assert_false(q05_digest_framing_valid(0, true, true, true, true, true))
  assert_false(q05_digest_framing_valid(2, false, true, true, true, true))
  assert_false(q05_digest_framing_valid(2, true, false, true, true, true))
  assert_false(q05_digest_framing_valid(2, true, true, false, true, true))
  assert_false(q05_digest_framing_valid(2, true, true, true, false, true))
  assert_false(q05_digest_framing_valid(2, true, true, true, true, false))
  assert_false(q05_length_prefix_entry_bounds(0, 64))
  assert_false(q05_length_prefix_entry_bounds(1048577, 64))
  assert_false(q05_length_prefix_entry_bounds(14, 63))
  assert_false(q05_length_prefix_entry_bounds(14, 65))
}

///|
test "Q05-02 & Q05-03 proved core ownership and scoped override isolation witnesses" {
  // Core owns default shared tool
  assert_true(q05_core_owns_tool_pin(true, false, false))
  // Core owns tool with recorded override
  assert_true(q05_core_owns_tool_pin(true, true, true))
  // Negative: unregistered tool rejected
  assert_false(q05_core_owns_tool_pin(false, false, false))
  assert_false(q05_core_owns_tool_pin(false, true, true))
  // Negative: lane declares unrecorded override
  assert_false(q05_core_owns_tool_pin(true, true, false))

  // Scoped override positive witness (matching lane, tool, core record, concrete hash)
  assert_true(q05_scoped_override_allowed(true, true, 2, 2, 5, 5, true, 3))
  // Cross-lane leakage rejected
  assert_false(q05_scoped_override_allowed(true, true, 1, 2, 5, 5, true, 3))
  // Wrong tool rejected
  assert_false(q05_scoped_override_allowed(true, true, 2, 2, 4, 5, true, 3))
  // Unrecorded override or tampered pin rejected
  assert_false(q05_scoped_override_allowed(true, false, 2, 2, 5, 5, true, 3))
  assert_false(q05_scoped_override_allowed(true, true, 2, 2, 5, 5, false, 3))
  assert_false(q05_scoped_override_allowed(true, true, 2, 2, 5, 5, true, 0))
  assert_false(q05_scoped_override_allowed(true, true, 2, 2, 5, 5, true, 2))
}

///|
test "Q05-04 & Q05-05 proved doctor and backend pre-exec binary sha256 gates" {
  // Positive on x86_64 (1) and aarch64 (2)
  assert_eq(q05_doctor_binary_gate(1, 3, true, true, true), 1)
  assert_eq(q05_doctor_binary_gate(2, 3, true, false, true), 1)
  assert_eq(q05_backend_preexec_gate(1, 3, true, true, true), 1)
  assert_eq(q05_backend_preexec_gate(2, 3, true, true, true), 1)
  // Negative: version matches but sha256 differs -> doctor fails (2), backend tool-error (9)
  assert_eq(q05_doctor_binary_gate(1, 3, true, true, false), 2)
  assert_eq(q05_backend_preexec_gate(1, 3, true, true, false), 9)
  // Negative: missing arch pin (0), NEEDS-RUN (1), invalid arch (0/3), missing binary
  assert_eq(q05_doctor_binary_gate(1, 0, true, true, true), 2)
  assert_eq(q05_doctor_binary_gate(1, 1, true, true, true), 2)
  assert_eq(q05_doctor_binary_gate(3, 3, true, true, true), 2)
  assert_eq(q05_doctor_binary_gate(1, 3, false, true, true), 2)
  assert_eq(q05_backend_preexec_gate(2, 0, true, true, true), 9)
  assert_eq(q05_backend_preexec_gate(2, 1, true, true, true), 9)
  assert_eq(q05_backend_preexec_gate(0, 3, true, true, true), 9)
  assert_eq(q05_backend_preexec_gate(2, 3, false, true, true), 9)
}

///|
test "Q05-06, Q05-07..09 & Q14-30 proved release gate, install checksum, and prelude pin gates" {
  // Q05-06: executed tool with concrete sha256 passes; NEEDS-RUN or missing fails
  assert_eq(q05_release_gate_pin_admissible(true, 1, 3), 1)
  assert_eq(q05_release_gate_pin_admissible(true, 1, 1), 2)
  assert_eq(q05_release_gate_pin_admissible(true, 2, 0), 2)
  assert_eq(q05_release_gate_pin_admissible(true, 2, 2), 2)
  // Q05-06 negative control: unused tool carrying NEEDS-RUN passes; malformed pin fails
  assert_eq(q05_release_gate_pin_admissible(false, 1, 1), 1)
  assert_eq(q05_release_gate_pin_admissible(false, 2, 0), 1)
  assert_eq(q05_release_gate_pin_admissible(false, 1, 2), 2)
  assert_eq(q05_release_gate_pin_admissible(false, 9, 1), 2)

  // Q05-07..09: install/CI/container checksum gate
  assert_eq(q05_install_checksum_gate(true, 1, 3, true), 1)
  assert_eq(q05_install_checksum_gate(false, 1, 3, true), 2)
  assert_eq(q05_install_checksum_gate(true, 1, 1, true), 2)
  assert_eq(q05_install_checksum_gate(true, 1, 3, false), 2)
  assert_eq(q05_install_checksum_gate(true, 0, 3, true), 2)

  // Q14-30: prelude sha256 pin gate
  assert_eq(q14_prelude_pin_gate(3, true, true), 1)
  assert_eq(q14_prelude_pin_gate(3, true, false), 2)
  assert_eq(q14_prelude_pin_gate(3, false, true), 2)
  assert_eq(q14_prelude_pin_gate(1, true, true), 2)
  assert_eq(q14_prelude_pin_gate(0, true, true), 2)
}

///|
test "Q03-03 proved toolchain reader conformance pin gate positive and drop witnesses" {
  // Non-reader tool passes regardless of conformance record fields.
  assert_true(
    q03_toolchain_reader_pin_gate(
      false, 1, false, false, false, 2, false, 0, 0, 21, false,
    ),
  )
  // Positive witness: verified passing reader bound to canonical 21-vector corpus.
  assert_true(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 1, true, 21, 21, 21, true,
    ),
  )
  assert_true(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 0, true, 21, 21, 21, true,
    ),
  )
  // Hypothesis-drop controls (dropping any single required premise fails closed):
  // Non-concrete pin (NEEDS-RUN=1, Missing=0)
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 1, true, true, true, 1, true, 21, 21, 21, true,
    ),
  )
  // Missing conformance record
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, false, true, true, 1, true, 21, 21, 21, true,
    ),
  )
  // Reader name mismatch
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, false, true, 1, true, 21, 21, 21, true,
    ),
  )
  // Binary SHA-256 mismatch
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, false, 1, true, 21, 21, 21, true,
    ),
  )
  // Non-passing verdicts (failed=2, timeout=5, unknown=6, tool-error=9)
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 2, true, 21, 21, 21, true,
    ),
  )
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 6, true, 21, 21, 21, true,
    ),
  )
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 9, true, 21, 21, 21, true,
    ),
  )
  // Stale/tampered corpus digest
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 1, false, 21, 21, 21, true,
    ),
  )
  // Incomplete vector count
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 1, true, 20, 21, 21, true,
    ),
  )
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 1, true, 20, 20, 21, true,
    ),
  )
  // Zero published vectors
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 1, true, 0, 0, 0, true,
    ),
  )
  // Non-empty failures
  assert_false(
    q03_toolchain_reader_pin_gate(
      true, 3, true, true, true, 1, true, 21, 21, 21, false,
    ),
  )
}

///|
test "Q14-30 proved prelude directory-binding and verified-dir gate witnesses" {
  // Positive witness: clean normalized dir, no traversal, derived file, matching parent.
  assert_true(prelude_dir_matches_verified_file(true, true, true, true))
  assert_eq(q14_prelude_verified_dir_gate(3, true, true, true), 1)
  // Hypothesis-drop controls for directory binding:
  assert_false(prelude_dir_matches_verified_file(false, true, true, true))
  assert_false(prelude_dir_matches_verified_file(true, false, true, true))
  assert_false(prelude_dir_matches_verified_file(true, true, false, true))
  assert_false(prelude_dir_matches_verified_file(true, true, true, false))
  // Combined gate drops (missing pin, NEEDS-RUN, differing dir, missing file, bad hash):
  assert_eq(q14_prelude_verified_dir_gate(0, true, true, true), 2)
  assert_eq(q14_prelude_verified_dir_gate(1, true, true, true), 2)
  assert_eq(q14_prelude_verified_dir_gate(2, true, true, true), 2)
  assert_eq(q14_prelude_verified_dir_gate(3, false, true, true), 2)
  assert_eq(q14_prelude_verified_dir_gate(3, true, false, true), 2)
  assert_eq(q14_prelude_verified_dir_gate(3, true, true, false), 2)
}

///|
test "Q05-05 (W1-09 r3) proved mandatory exec single-lock gate positive and drop witnesses" {
  // Positive witnesses (x86_64 and aarch64)
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 1, 3, true, true), 1)
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 2, 3, true, true), 1)
  // Hypothesis-drop controls (every single missing premise returns 9 = tool-error):
  // Lock resolution failed (missing / invalid / malformed lock)
  assert_eq(q05_mandatory_exec_single_lock_gate(false, true, 1, 3, true, true), 9)
  // Second lock resolution dropped lane lock (not reusing single resolved lock)
  assert_eq(q05_mandatory_exec_single_lock_gate(true, false, 1, 3, true, true), 9)
  // Unsupported arch
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 0, 3, true, true), 9)
  // Missing moon pin (0), NEEDS-RUN (1), malformed (2)
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 1, 0, true, true), 9)
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 1, 1, true, true), 9)
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 1, 2, true, true), 9)
  // Missing binary or mismatched sha256
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 1, 3, false, true), 9)
  assert_eq(q05_mandatory_exec_single_lock_gate(true, true, 1, 3, true, false), 9)
}

///|
test "Q05-05 (W1-09 fu) proved exec path coherence gate positive and drop witnesses" {
  // Positive: canonical absolute path is coherent whether cwd differs or not.
  assert_true(q05_exec_path_coherent(true, true, true, true))
  assert_true(q05_exec_path_coherent(true, true, true, false))
  // Positive: relative path is coherent ONLY when cwd does not differ from caller.
  assert_true(q05_exec_path_coherent(true, true, false, false))
  // Drop controls: relative path with separate cwd, empty path, or embedded NUL rejected.
  assert_false(q05_exec_path_coherent(true, true, false, true))
  assert_false(q05_exec_path_coherent(false, true, true, false))
  assert_false(q05_exec_path_coherent(true, false, true, false))
}
