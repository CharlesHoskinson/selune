///|
/// Pure `moon prove`-verified kernels for M0 3-run determinism and SARIF 2.1.0
/// severity mapping (Owner Formal-Verification Directive, zero imports,
/// zero `proof_axiomatized` assumptions).

///|
/// M0 3-run determinism equality transitivity:
/// whenever run 1 matches run 2 (`a == b`) and run 2 matches run 3 (`b == c`),
/// run 1 is guaranteed to match run 3 (`a == c`).
pub fn m0_three_run_transitive(a : Int, b : Int, c : Int) -> Bool where {
  proof_require: a == b && b == c,
  proof_ensure: res => res && a == c,
} {
  a == c
}

///|
/// M0 3-run determinism gate kernel:
/// returns true iff all three run digests agree pairwise (`a == b && b == c && a == c`).
pub fn m0_three_run_agree(a : Int, b : Int, c : Int) -> Bool where {
  proof_ensure: res => res == (a == b && b == c && a == c),
} {
  a == b && b == c
}

///|
/// Sec 8 10-value status vocabulary -> bounded SARIF 2.1.0 severity level:
///   status codes: 0=proved, 1=passed -> 1 (note)
///                 2=failed, 3=disproved, 4=counterexample, 9=tool-error -> 3 (error)
///                 5=timeout, 6=unknown, 7=unsupported, 8=cancelled, other -> 2 (warning)
/// Proves totality and strict bounds (`0 <= sev && sev <= 3`) over all `Int`,
/// and guarantees non-passing statuses are never upgraded to note (`sev >= 2`).
pub fn sarif_severity_of_status(status_code : Int) -> Int where {
  proof_ensure: sev =>
    0 <= sev &&
    sev <= 3 &&
    ((status_code != 0 && status_code != 1) || sev == 1) &&
    ((status_code == 0 || status_code == 1) || sev >= 2),
} {
  if status_code == 0 || status_code == 1 {
    1
  } else if status_code == 2 ||
    status_code == 3 ||
    status_code == 4 ||
    status_code == 9 {
    3
  } else {
    2
  }
}

///|
/// Clamp any raw severity integer into the canonical SARIF severity range `[0, 3]`.
pub fn clamp_sarif_severity(raw : Int) -> Int where {
  proof_ensure: sev => 0 <= sev && sev <= 3,
} {
  if raw < 0 {
    0
  } else if raw > 3 {
    3
  } else {
    raw
  }
}

///|
/// Q05-01: Canonical sorted length-prefixed `ToolchainDigest` framing guard.
/// Requires at least one entry (the core lock), non-empty strictly-sorted
/// distinct UTF-8 paths (order-independent across input permutations), valid
/// 64-hex SHA-256 digests on every entry, and verified lane-lock bindings.
pub fn q05_digest_framing_valid(
  entry_count : Int,
  has_core_lock : Bool,
  all_paths_nonempty : Bool,
  all_paths_strictly_sorted : Bool,
  all_hashes_valid_sha256 : Bool,
  all_lane_refs_verified : Bool,
) -> Bool where {
  proof_ensure: res => (!(entry_count <= 0) || !res) &&
    (has_core_lock || !res) &&
    (all_paths_nonempty || !res) &&
    (all_paths_strictly_sorted || !res) &&
    (all_hashes_valid_sha256 || !res) &&
    (all_lane_refs_verified || !res) &&
    res ==
    (entry_count >= 1 &&
    has_core_lock &&
    all_paths_nonempty &&
    all_paths_strictly_sorted &&
    all_hashes_valid_sha256 &&
    all_lane_refs_verified),
} {
  entry_count >= 1 &&
  has_core_lock &&
  all_paths_nonempty &&
  all_paths_strictly_sorted &&
  all_hashes_valid_sha256 &&
  all_lane_refs_verified
}

///|
/// Q05-01: Length-prefix framing entry byte-length guard (injective framing,
/// machine-int safe bounds preventing 32-bit overflow).
/// Requires a non-empty bounded UTF-8 path (`1 <= path_byte_len <= 1048576`)
/// and an exact 64-byte lowercase hex SHA-256 digest (`hash_byte_len == 64`).
pub fn q05_length_prefix_entry_bounds(
  path_byte_len : Int,
  hash_byte_len : Int,
) -> Bool where {
  proof_ensure: res => (!(path_byte_len <= 0) || !res) &&
    (!(path_byte_len > 1048576) || !res) &&
    (!(hash_byte_len != 64) || !res) &&
    (!res || path_byte_len + hash_byte_len == path_byte_len + 64) &&
    (!res || path_byte_len + hash_byte_len > path_byte_len) &&
    res == (1 <= path_byte_len && path_byte_len <= 1048576 && hash_byte_len == 64),
} {
  1 <= path_byte_len && path_byte_len <= 1048576 && hash_byte_len == 64
}

///|
/// Q05-02: Core lock owns the canonical tool pin registry.
/// - Any tool not registered in the core lock is strictly rejected.
/// - Un-overridden shared tools resolve directly from the core registry.
/// - A lane declaration for a tool requires both core registration AND an
///   explicit scoped override recorded in the core lock.
pub fn q05_core_owns_tool_pin(
  tool_registered_in_core : Bool,
  lane_declares_tool : Bool,
  override_recorded_in_core : Bool,
) -> Bool where {
  proof_ensure: res => (tool_registered_in_core || !res) &&
    (!(lane_declares_tool && !override_recorded_in_core) || !res) &&
    (!(tool_registered_in_core && !lane_declares_tool) || res) &&
    res ==
    (tool_registered_in_core &&
    (!lane_declares_tool || override_recorded_in_core)),
} {
  tool_registered_in_core && (!lane_declares_tool || override_recorded_in_core)
}

///|
/// Q05-03: Scoped lane lock override isolation guard (zero cross-lane leakage).
/// Permits a lane override iff:
/// - the tool is registered in the core lock,
/// - the core lock records a scoped override entry for that exact lane and tool,
/// - the lane's requested pin matches the core-recorded scoped entry, and
/// - the override pin state is valid (`ConcreteSha256` = 3 or `NeedsRun` = 1;
///   never `Missing` = 0 or `InvalidFormat` = 2).
pub fn q05_scoped_override_allowed(
  tool_registered_in_core : Bool,
  override_recorded_in_core : Bool,
  requested_lane_id : Int,
  recorded_lane_id : Int,
  requested_tool_id : Int,
  recorded_tool_id : Int,
  override_matches_core_record : Bool,
  override_pin_state : Int,
) -> Bool where {
  proof_ensure: res => (tool_registered_in_core || !res) &&
    (override_recorded_in_core || !res) &&
    (!(requested_lane_id < 0 || requested_tool_id < 0) || !res) &&
    (!(requested_lane_id != recorded_lane_id) || !res) &&
    (!(requested_tool_id != recorded_tool_id) || !res) &&
    (override_matches_core_record || !res) &&
    (!(override_pin_state != 1 && override_pin_state != 3) || !res) &&
    res ==
    (tool_registered_in_core &&
    override_recorded_in_core &&
    requested_lane_id >= 0 &&
    requested_tool_id >= 0 &&
    requested_lane_id == recorded_lane_id &&
    requested_tool_id == recorded_tool_id &&
    override_matches_core_record &&
    (override_pin_state == 1 || override_pin_state == 3)),
} {
  tool_registered_in_core &&
  override_recorded_in_core &&
  requested_lane_id >= 0 &&
  requested_tool_id >= 0 &&
  requested_lane_id == recorded_lane_id &&
  requested_tool_id == recorded_tool_id &&
  override_matches_core_record &&
  (override_pin_state == 1 || override_pin_state == 3)
}

///|
/// Q05-04: Doctor per-architecture binary SHA-256 verification gate.
/// Returns 1 (`passed`) iff the active architecture is supported, the pin is a
/// concrete SHA-256 digest (`pin_state == 3`), the binary exists, and its live
/// SHA-256 matches the pin. Returns 2 (`failed`) otherwise.
/// Explicitly proves that a version-only match (`version_matches == true`)
/// NEVER suffices when `sha256_matches == false`.
pub fn q05_doctor_binary_gate(
  arch_code : Int,
  pin_state : Int,
  binary_exists : Bool,
  version_matches : Bool,
  sha256_matches : Bool,
) -> Int where {
  proof_ensure: res => valid_lock_verdict_code(res) &&
    (res == 1 || res == 2) &&
    (valid_arch_code(arch_code) || res == 2) &&
    (is_concrete_sha256_pin(pin_state) || res == 2) &&
    (binary_exists || res == 2) &&
    (sha256_matches || res == 2) &&
    (!(version_matches && !sha256_matches) || res == 2) &&
    (is_passing_lock_verdict(res) ==
    (valid_arch_code(arch_code) &&
    is_concrete_sha256_pin(pin_state) &&
    binary_exists &&
    sha256_matches)),
} {
  if (arch_code == 1 || arch_code == 2) &&
    pin_state == 3 &&
    binary_exists &&
    sha256_matches {
    1
  } else {
    let _ = version_matches
    2
  }
}

///|
/// Q05-05: Backend pre-execution per-architecture binary SHA-256 gate.
/// Returns 1 (`passed`, execution permitted) iff the active architecture is
/// supported, the pin is a concrete SHA-256 digest (`pin_state == 3`), the
/// binary exists, and its live SHA-256 matches the pin.
/// Otherwise returns 9 (`tool-error`) and strictly blocks execution.
pub fn q05_backend_preexec_gate(
  arch_code : Int,
  pin_state : Int,
  binary_exists : Bool,
  version_matches : Bool,
  sha256_matches : Bool,
) -> Int where {
  proof_ensure: res => valid_lock_verdict_code(res) &&
    (res == 1 || res == 9) &&
    (valid_arch_code(arch_code) || res == 9) &&
    (is_concrete_sha256_pin(pin_state) || res == 9) &&
    (binary_exists || res == 9) &&
    (sha256_matches || res == 9) &&
    (!(version_matches && !sha256_matches) || res == 9) &&
    (is_passing_lock_verdict(res) ==
    (valid_arch_code(arch_code) &&
    is_concrete_sha256_pin(pin_state) &&
    binary_exists &&
    sha256_matches)),
} {
  if (arch_code == 1 || arch_code == 2) &&
    pin_state == 3 &&
    binary_exists &&
    sha256_matches {
    1
  } else {
    let _ = version_matches
    9
  }
}

///|
/// Q05-06: Release gate `NEEDS-RUN` admissibility rule.
/// - Any tool executed by the active release gate MUST carry a concrete
///   SHA-256 pin (`pin_state == 3`); `NEEDS-RUN` (`1`), `Missing` (`0`), or
///   `InvalidFormat` (`2`) returns `2` (`failed`).
/// - An unused tool (`!tool_executed_by_gate`) may carry `NEEDS-RUN` (`1`) or
///   be unpinned (`0`) for that arch without blocking the gate, while malformed
///   pins (`2`) or invalid architecture codes always return `2` (`failed`).
pub fn q05_release_gate_pin_admissible(
  tool_executed_by_gate : Bool,
  arch_code : Int,
  pin_state : Int,
) -> Int where {
  proof_ensure: res => valid_lock_verdict_code(res) &&
    (res == 1 || res == 2) &&
    (valid_arch_code(arch_code) || res == 2) &&
    (valid_pin_state(pin_state) || res == 2) &&
    (!(tool_executed_by_gate && pin_state == 1) || res == 2) &&
    (!(tool_executed_by_gate && !is_concrete_sha256_pin(pin_state)) || res == 2) &&
    (!(pin_state == 2) || res == 2) &&
    (is_passing_lock_verdict(res) ==
    (valid_arch_code(arch_code) &&
    valid_pin_state(pin_state) &&
    ((tool_executed_by_gate && is_concrete_sha256_pin(pin_state)) ||
    (!tool_executed_by_gate && pin_state != 2)))),
} {
  if !(arch_code == 1 || arch_code == 2) {
    2
  } else if !(0 <= pin_state && pin_state <= 3) {
    2
  } else if tool_executed_by_gate {
    if pin_state == 3 {
      1
    } else {
      2
    }
  } else if pin_state == 2 {
    2
  } else {
    1
  }
}

///|
/// Q05-07 / Q05-08 / Q05-09: CI workflow, container build, and installer
/// fail-closed lock & checksum verification gate.
/// Returns 1 (`passed`) iff the tool is pinned in the resolved lock with a
/// concrete SHA-256 for the active architecture AND the fetched/installed
/// artifact SHA-256 matches the lock pin. Otherwise returns 2 (`failed`).
pub fn q05_install_checksum_gate(
  tool_in_resolved_lock : Bool,
  arch_code : Int,
  pin_state : Int,
  checksum_matches : Bool,
) -> Int where {
  proof_ensure: res => valid_lock_verdict_code(res) &&
    (res == 1 || res == 2) &&
    (tool_in_resolved_lock || res == 2) &&
    (valid_arch_code(arch_code) || res == 2) &&
    (is_concrete_sha256_pin(pin_state) || res == 2) &&
    (checksum_matches || res == 2) &&
    (is_passing_lock_verdict(res) ==
    (tool_in_resolved_lock &&
    valid_arch_code(arch_code) &&
    is_concrete_sha256_pin(pin_state) &&
    checksum_matches)),
} {
  if tool_in_resolved_lock &&
    (arch_code == 1 || arch_code == 2) &&
    pin_state == 3 &&
    checksum_matches {
    1
  } else {
    2
  }
}

///|
/// Q14-30: `moon prove` machine-integer prelude (`prelude_proof_machine_int`)
/// SHA-256 pin verification gate.
/// Returns 1 (`passed`) iff the lock pins a concrete SHA-256 (`pin_state == 3`),
/// the prelude file exists, and its live SHA-256 matches the pin.
/// Otherwise returns 2 (`failed`) and blocks `moon prove` execution.
pub fn q14_prelude_pin_gate(
  pin_state : Int,
  prelude_file_exists : Bool,
  sha256_matches : Bool,
) -> Int where {
  proof_ensure: res => valid_lock_verdict_code(res) &&
    (res == 1 || res == 2) &&
    (is_concrete_sha256_pin(pin_state) || res == 2) &&
    (prelude_file_exists || res == 2) &&
    (sha256_matches || res == 2) &&
    (is_passing_lock_verdict(res) ==
    (is_concrete_sha256_pin(pin_state) &&
    prelude_file_exists &&
    sha256_matches)),
} {
  if pin_state == 3 && prelude_file_exists && sha256_matches {
    1
  } else {
    2
  }
}

///|
/// Q03-03: Toolchain reader conformance gate prior to pinning any declared
/// requirement-identity reader (`drwatt`, `dw`, `mars`, `mars1`, or any
/// explicitly declared reader tool).
/// - Non-reader tools (`!is_requirement_reader`) pass unaffected.
/// - Any requirement reader requires a concrete binary SHA-256 pin (`pin_state == 3`),
///   a present conformance record with matching reader name and binary SHA-256,
///   a passing 10-word verdict (`0 = proved` or `1 = passed`), an exact match
///   against the recomputed canonical published EARS vector corpus SHA-256,
///   `published_vectors > 0 && total_vectors == published_vectors && passed_vectors == total_vectors`,
///   and zero recorded failures.
pub fn q03_toolchain_reader_pin_gate(
  is_requirement_reader : Bool,
  pin_state : Int,
  record_present : Bool,
  reader_name_matches : Bool,
  binary_sha256_matches : Bool,
  verdict_code : Int,
  corpus_digest_matches_published : Bool,
  passed_vectors : Int,
  total_vectors : Int,
  published_vectors : Int,
  failures_empty : Bool,
) -> Bool where {
  proof_ensure: res => (is_requirement_reader || res) &&
    (!is_requirement_reader ||
    ((is_concrete_sha256_pin(pin_state) || !res) &&
    (record_present || !res) &&
    (reader_name_matches || !res) &&
    (binary_sha256_matches || !res) &&
    (valid_lock_verdict_code(verdict_code) || !res) &&
    (is_passing_lock_verdict(verdict_code) || !res) &&
    (corpus_digest_matches_published || !res) &&
    (!(published_vectors <= 0) || !res) &&
    (!(total_vectors != published_vectors) || !res) &&
    (!(passed_vectors != total_vectors) || !res) &&
    (failures_empty || !res) &&
    res ==
    (is_concrete_sha256_pin(pin_state) &&
    record_present &&
    reader_name_matches &&
    binary_sha256_matches &&
    is_passing_lock_verdict(verdict_code) &&
    corpus_digest_matches_published &&
    published_vectors > 0 &&
    total_vectors == published_vectors &&
    passed_vectors == total_vectors &&
    failures_empty))),
} {
  if !is_requirement_reader {
    true
  } else {
    pin_state == 3 &&
    record_present &&
    reader_name_matches &&
    binary_sha256_matches &&
    (verdict_code == 0 || verdict_code == 1) &&
    corpus_digest_matches_published &&
    published_vectors > 0 &&
    total_vectors == published_vectors &&
    passed_vectors == total_vectors &&
    failures_empty
  }
}

///|
/// Q14-30: Machine-integer prelude directory-to-file binding predicate.
/// Returns true iff the exported `MOON_PROVE_PRELUDE_OVERRIDE` directory is
/// normalized and non-empty, contains no path traversal (`..`, NUL, backslash),
/// the checked prelude file is strictly derived from that exact directory
/// (`<clean_dir>/moonbit_builtin_prelude.mlw`), and the exported override
/// directory equals the verified file's parent directory.
pub fn prelude_dir_matches_verified_file(
  dir_normalized_clean : Bool,
  no_path_traversal : Bool,
  verified_file_derived_from_dir : Bool,
  exported_dir_equals_verified_parent : Bool,
) -> Bool where {
  proof_ensure: res => (dir_normalized_clean || !res) &&
    (no_path_traversal || !res) &&
    (verified_file_derived_from_dir || !res) &&
    (exported_dir_equals_verified_parent || !res) &&
    res ==
    (dir_normalized_clean &&
    no_path_traversal &&
    verified_file_derived_from_dir &&
    exported_dir_equals_verified_parent),
} {
  dir_normalized_clean &&
  no_path_traversal &&
  verified_file_derived_from_dir &&
  exported_dir_equals_verified_parent
}

///|
/// Q14-30: Combined prelude directory-binding and SHA-256 pin verification gate.
/// Returns `1` (`passed`) iff the lock pins a concrete SHA-256 (`pin_state == 3`),
/// the checked prelude file is derived from the exact clean exported override
/// directory (`dir_binding_ok`), the file exists, and its live SHA-256 matches
/// the lock pin. Otherwise returns `2` (`failed`) and blocks `moon prove`.
pub fn q14_prelude_verified_dir_gate(
  pin_state : Int,
  dir_binding_ok : Bool,
  prelude_file_exists : Bool,
  sha256_matches : Bool,
) -> Int where {
  proof_ensure: res => valid_lock_verdict_code(res) &&
    (res == 1 || res == 2) &&
    (is_concrete_sha256_pin(pin_state) || res == 2) &&
    (dir_binding_ok || res == 2) &&
    (prelude_file_exists || res == 2) &&
    (sha256_matches || res == 2) &&
    (is_passing_lock_verdict(res) ==
    (is_concrete_sha256_pin(pin_state) &&
    dir_binding_ok &&
    prelude_file_exists &&
    sha256_matches)),
} {
  if pin_state == 3 && dir_binding_ok && prelude_file_exists && sha256_matches {
    1
  } else {
    2
  }
}

///|
/// Q05-05 (W1-09 r3): Mandatory default active-architecture binary verification
/// gate with single resolved lock reuse.
/// Returns `1` (`passed`, execution permitted) iff:
/// - the core + lane lock resolved cleanly (`lock_resolved_ok == true`),
/// - that single resolved lock is reused through execution (`single_lock_reused == true`),
/// - the active architecture is supported (`1 = x86_64` or `2 = aarch64`),
/// - the active-architecture tool pin is a concrete SHA-256 (`pin_state == 3`;
///   never Missing = 0, NEEDS-RUN = 1, or InvalidFormat = 2),
/// - the binary exists on disk (`binary_exists == true`), and
/// - its live SHA-256 matches the resolved lock pin (`sha256_matches == true`).
/// Otherwise returns `9` (`tool-error`) with ZERO silent fallthrough.
pub fn q05_mandatory_exec_single_lock_gate(
  lock_resolved_ok : Bool,
  single_lock_reused : Bool,
  arch_code : Int,
  pin_state : Int,
  binary_exists : Bool,
  sha256_matches : Bool,
) -> Int where {
  proof_ensure: res => valid_lock_verdict_code(res) &&
    (res == 1 || res == 9) &&
    (lock_resolved_ok || res == 9) &&
    (single_lock_reused || res == 9) &&
    (valid_arch_code(arch_code) || res == 9) &&
    (is_concrete_sha256_pin(pin_state) || res == 9) &&
    (binary_exists || res == 9) &&
    (sha256_matches || res == 9) &&
    (is_passing_lock_verdict(res) ==
    (lock_resolved_ok &&
    single_lock_reused &&
    valid_arch_code(arch_code) &&
    is_concrete_sha256_pin(pin_state) &&
    binary_exists &&
    sha256_matches)),
} {
  if lock_resolved_ok &&
    single_lock_reused &&
    (arch_code == 1 || arch_code == 2) &&
    pin_state == 3 &&
    binary_exists &&
    sha256_matches {
    1
  } else {
    9
  }
}

///|
/// Q05-05 (W1-09 fu): Checked-vs-executed binary path coherence guard.
/// Ensures that a verified binary path cannot refer to one file during
/// pre-execution SHA-256 verification and a different file after `chdir(cwd)`:
/// requires a non-empty path with no NUL byte that is either absolute
/// (`path_is_absolute == true`) or executed without changing directory away
/// from the caller's cwd (`!cwd_differs_from_caller`).
pub fn q05_exec_path_coherent(
  path_nonempty : Bool,
  no_nul_byte : Bool,
  path_is_absolute : Bool,
  cwd_differs_from_caller : Bool,
) -> Bool where {
  proof_ensure: res => (path_nonempty || !res) &&
    (no_nul_byte || !res) &&
    (!(cwd_differs_from_caller && !path_is_absolute) || !res) &&
    res ==
    (path_nonempty &&
    no_nul_byte &&
    (path_is_absolute || !cwd_differs_from_caller)),
} {
  path_nonempty &&
  no_nul_byte &&
  (path_is_absolute || !cwd_differs_from_caller)
}

///|
test "verified M0 transitivity and SARIF severity kernels match runtime behavior" {
  assert_true(m0_three_run_transitive(42, 42, 42))
  assert_true(m0_three_run_agree(7, 7, 7))
  assert_false(m0_three_run_agree(7, 7, 8))
  assert_false(m0_three_run_agree(6, 7, 7))
  assert_eq(sarif_severity_of_status(0), 1)
  assert_eq(sarif_severity_of_status(1), 1)
  assert_eq(sarif_severity_of_status(2), 3)
  assert_eq(sarif_severity_of_status(3), 3)
  assert_eq(sarif_severity_of_status(4), 3)
  assert_eq(sarif_severity_of_status(5), 2)
  assert_eq(sarif_severity_of_status(6), 2)
  assert_eq(sarif_severity_of_status(7), 2)
  assert_eq(sarif_severity_of_status(8), 2)
  assert_eq(sarif_severity_of_status(9), 3)
  assert_eq(sarif_severity_of_status(-1), 2)
  assert_eq(sarif_severity_of_status(99), 2)
  assert_eq(clamp_sarif_severity(-5), 0)
  assert_eq(clamp_sarif_severity(2), 2)
  assert_eq(clamp_sarif_severity(99), 3)
}
