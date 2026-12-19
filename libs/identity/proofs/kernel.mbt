///|
/// Pure `moon prove`-verified Q03 Sentence Layer & Identity kernel
/// (`hoskinson/agentic_identity/proofs`).
///
/// Imported and called directly by production `libs/identity` (`q03_types.mbt`,
/// `q03_vectors.mbt`, `q03_spec_layer.mbt`) with zero drift (WD-SF-007, WD-SF-008, WD-SF-009).
/// Zero external imports, zero `proof_axiomatized` assumptions.
/// Proved under BOTH default mathematical-integer prelude AND `--machine-int` prelude.

///|
/// Q03-01: Authoritative MoonBit identity governance gate.
/// Only the single shared MoonBit identity library (`hoskinson/agentic_identity`)
/// passing conformance vectors is authoritative; any Python prototype or
/// non-conforming independent implementation is strictly rejected.
pub fn q03_identity_authority_allowed(
  is_authoritative_moonbit_lib : Bool,
  is_python_prototype : Bool,
  conforms_to_vectors : Bool,
) -> Bool where {
  proof_ensure: res => (!is_python_prototype || !res) &&
    (is_authoritative_moonbit_lib || !res) &&
    (conforms_to_vectors || !res) &&
    res ==
    (is_authoritative_moonbit_lib && !is_python_prototype && conforms_to_vectors),
} {
  is_authoritative_moonbit_lib && !is_python_prototype && conforms_to_vectors
}

///|
/// Q03-03: Reader conformance gate prior to toolchain lock pinning.
/// Requires a present Receipt with matching non-empty reader name, a passing verdict
/// (`proved` = 0 or `passed` = 1), exact match between BOTH the exercised vector
/// corpus digest and caller-expected digest against the canonical published corpus,
/// exact count equality (`passed_vectors == total_vectors == published_vectors > 0`),
/// a valid reader binary pin, and zero conformance failures.
pub fn q03_reader_pin_allowed(
  receipt_present : Bool,
  reader_name_matches : Bool,
  verdict_code : Int,
  exercised_corpus_matches_published : Bool,
  expected_digest_matches_published : Bool,
  passed_vectors : Int,
  total_vectors : Int,
  published_vectors : Int,
  binary_pin_valid : Bool,
  failures_empty : Bool,
) -> Bool where {
  proof_ensure: res => (receipt_present || !res) &&
    (reader_name_matches || !res) &&
    (valid_q03_verdict_code(verdict_code) || !res) &&
    (is_q03_passing_verdict(verdict_code) || !res) &&
    (!is_q03_inconclusive_verdict(verdict_code) || !res) &&
    (exercised_corpus_matches_published || !res) &&
    (expected_digest_matches_published || !res) &&
    (!(published_vectors <= 0) || !res) &&
    (!(total_vectors != published_vectors) || !res) &&
    (!(passed_vectors != total_vectors) || !res) &&
    (binary_pin_valid || !res) &&
    (failures_empty || !res) &&
    res ==
    (receipt_present &&
    reader_name_matches &&
    is_q03_passing_verdict(verdict_code) &&
    exercised_corpus_matches_published &&
    expected_digest_matches_published &&
    published_vectors > 0 &&
    total_vectors == published_vectors &&
    passed_vectors == total_vectors &&
    binary_pin_valid &&
    failures_empty),
} {
  receipt_present &&
  reader_name_matches &&
  (verdict_code == 0 || verdict_code == 1) &&
  exercised_corpus_matches_published &&
  expected_digest_matches_published &&
  published_vectors > 0 &&
  total_vectors == published_vectors &&
  passed_vectors == total_vectors &&
  binary_pin_valid &&
  failures_empty
}

///|
/// Q03-05 / Q03-06: Deterministic priority paragraph template selector.
/// Returns:
/// - `0` for mandatory (`MUST`) -> `"Priority MUST."`
/// - `1` for non-mandatory (`SHOULD`, `MAY`, `Custom(P)`) -> `"Priority P. The check of this requirement MUST run."`
/// - `-1` for invalid priority code.
pub fn q03_priority_paragraph_kind(priority_code : Int) -> Int where {
  proof_ensure: res => (priority_code != 0 || res == 0) &&
    (!(1 <= priority_code && priority_code <= 3) || res == 1) &&
    (valid_priority_code(priority_code) || res == -1) &&
    (-1 <= res && res <= 1),
} {
  if priority_code == 0 {
    0
  } else if 1 <= priority_code && priority_code <= 3 {
    1
  } else {
    -1
  }
}

///|
/// Q03-07 / Q03-10: Strict field inclusion predicate for `sha256-ears-utf8-v1`.
/// ONLY field `0` (`statement`) contributes bytes to the digest.
/// Trailing priority paragraph (`1`) and runner fields (`check` = 2, `timeout` = 3,
/// `evidence_ceiling` = 4), plus display/link metadata (`5`, `6`) and unknown codes,
/// NEVER affect the digest.
pub fn q03_field_affects_digest(field_code : Int) -> Bool where {
  proof_ensure: res => (field_code != 0 || res) &&
    (!is_non_identity_excluded_field(field_code) || !res) &&
    (valid_req_field_code(field_code) || !res) &&
    res == (field_code == 0),
} {
  field_code == 0
}

///|
/// Q03-01 / Q03-07 / Q03-10: Shared canonical digest-input byte projection.
///
/// Projects a requirement record's identity sentence (`statement_utf8`) together
/// with ALL excluded non-identity fields (`priority_code`, `priority_paragraph_utf8`,
/// `runner_check_utf8`, `runner_timeout`, `runner_evidence_ceiling_utf8`) into the
/// exact canonical byte array entering `sha256-ears-utf8-v1`:
///   `domain_bytes || 0x00 || statement_utf8`.
///
/// Proved scope (under both mathematical-integer and `--machine-int` preludes):
/// - For all valid-length inputs (`valid_digest_input_lengths`), output length is
///   strictly `domain_bytes.length() + 1 + statement_utf8.length()`, prefix matches
///   `domain_bytes`, byte at `domain_bytes.length()` is `0x00`, and suffix matches
///   `statement_utf8` byte-for-byte.
/// - Excluded fields (`priority`, `check`, `timeout`, `evidence_ceiling`) never
///   contribute any byte to the projected digest input.
/// - Does NOT claim a formal proof of SHA-256 collision resistance.
pub fn q03_project_digest_input_bytes(
  domain_bytes : Bytes,
  statement_utf8 : Bytes,
  priority_code : Int,
  priority_paragraph_utf8 : Bytes,
  runner_check_utf8 : Bytes,
  runner_timeout : Int,
  runner_evidence_ceiling_utf8 : Bytes,
) -> FixedArray[Byte] where {
  proof_ensure: res =>
    if !valid_digest_input_lengths(
        domain_bytes.length(),
        statement_utf8.length(),
      ) {
      res.length() == 0
    } else {
      res.length() == domain_bytes.length() + 1 + statement_utf8.length() &&
      (∀ i : Int, (0 <= i && i < domain_bytes.length()) →
        res[i] == domain_bytes[i]) &&
      res[domain_bytes.length()] == b'\x00' &&
      (∀ j : Int, (0 <= j && j < statement_utf8.length()) →
        res[domain_bytes.length() + 1 + j] == statement_utf8[j]) &&
      (∀ i : Int, (domain_bytes.length() + 1 <= i &&
        i < domain_bytes.length() + 1 + statement_utf8.length()) →
        res[i] == statement_utf8[i - (domain_bytes.length() + 1)])
    },
} {
  let _ = priority_code
  let _ = priority_paragraph_utf8
  let _ = runner_check_utf8
  let _ = runner_timeout
  let _ = runner_evidence_ceiling_utf8
  let dlen = domain_bytes.length()
  let slen = statement_utf8.length()
  if dlen < 0 || dlen > 1000000000 || slen < 0 || slen > 1000000000 {
    FixedArray::make(0, b'\x00')
  } else {
    let total = dlen + 1 + slen
    let buf = FixedArray::make(total, b'\x00')
    for i = 0; i < dlen; i = i + 1 {
      buf[i] = domain_bytes[i]
    } where {
      proof_invariant: 0 <= i && i <= dlen && buf.length() == total,
      proof_invariant: ∀ k : Int, (0 <= k && k < i) → buf[k] == domain_bytes[k],
      proof_reasoning: "Copies domain_bytes[0..dlen) verbatim into buf[0..dlen).",
    }
    buf[dlen] = b'\x00'
    let off = dlen + 1
    for j = 0; j < slen; j = j + 1 {
      buf[off + j] = statement_utf8[j]
    } where {
      proof_invariant: 0 <= j && j <= slen && buf.length() == total,
      proof_invariant: ∀ k : Int, (0 <= k && k < dlen) →
        buf[k] == domain_bytes[k],
      proof_invariant: buf[dlen] == b'\x00',
      proof_invariant: ∀ k : Int, (0 <= k && k < j) →
        buf[off + k] == statement_utf8[k],
      proof_invariant: ∀ i : Int, (off <= i && i < off + j) →
        buf[i] == statement_utf8[i - off],
      proof_reasoning: "Copies statement_utf8[0..slen) verbatim into buf[dlen+1..total) while preserving prefix and NUL separator.",
    }
    buf
  }
}

///|
/// Q03-07 / Q03-10: Proved byte-for-byte equality check over projected digest inputs.
pub fn q03_projected_bytes_equal(
  a : FixedArray[Byte],
  b : FixedArray[Byte],
) -> Bool where {
  proof_ensure: res =>
    if a.length() != b.length() {
      !res
    } else if res {
      ∀ i : Int, (0 <= i && i < a.length()) → a[i] == b[i]
    } else {
      ∃ i : Int, 0 <= i && i < a.length() && a[i] != b[i]
    },
} {
  let n = a.length()
  if n != b.length() {
    false
  } else {
    let mut eq = true
    for i = 0; i < n; i = i + 1 {
      if eq && a[i] != b[i] {
        eq = false
      }
    } where {
      proof_invariant: 0 <= i && i <= n,
      proof_invariant: if eq {
        ∀ k : Int, (0 <= k && k < i) → a[k] == b[k]
      } else {
        ∃ k : Int, 0 <= k && k < i && a[k] != b[k]
      },
      proof_reasoning: "Tracks byte-for-byte equality across [0, i) or an explicit first differing index witness.",
    }
    eq
  }
}

///|
/// Q03-07 / Q03-10: Formal excluded-field independence and statement sensitivity
/// proof on the shared projection `q03_project_digest_input_bytes`.
///
/// Proved scope (under both mathematical-integer and `--machine-int` preludes):
/// - Calls `q03_project_digest_input_bytes` on both records' full field tuples
///   and compares the exact projected byte arrays via `q03_projected_bytes_equal`.
/// - Returns `true` iff both inputs satisfy `valid_digest_input_lengths` and
///   have byte-identical `statement_utf8`.
/// - Explicitly proves independence of EVERY excluded field (`priority_code`,
///   `priority_paragraph_utf8`, `runner_check_utf8`, `runner_timeout`,
///   `runner_evidence_ceiling_utf8`) and sensitivity to any change in `statement_utf8`.
/// - Does NOT claim a formal proof of SHA-256 collision resistance.
pub fn q03_digest_input_projection_independent(
  domain_bytes : Bytes,
  statement_utf8_a : Bytes,
  priority_code_a : Int,
  priority_paragraph_utf8_a : Bytes,
  runner_check_utf8_a : Bytes,
  runner_timeout_a : Int,
  runner_evidence_ceiling_utf8_a : Bytes,
  statement_utf8_b : Bytes,
  priority_code_b : Int,
  priority_paragraph_utf8_b : Bytes,
  runner_check_utf8_b : Bytes,
  runner_timeout_b : Int,
  runner_evidence_ceiling_utf8_b : Bytes,
) -> Bool where {
  proof_ensure: res =>
    if !valid_digest_input_lengths(
        domain_bytes.length(),
        statement_utf8_a.length(),
      ) ||
      !valid_digest_input_lengths(
        domain_bytes.length(),
        statement_utf8_b.length(),
      ) {
      !res
    } else {
      res == same_bytes(statement_utf8_a, statement_utf8_b) &&
      (!(same_bytes(statement_utf8_a, statement_utf8_b) &&
        priority_code_a != priority_code_b) ||
        res) &&
      (!(same_bytes(statement_utf8_a, statement_utf8_b) &&
        diff_bytes(priority_paragraph_utf8_a, priority_paragraph_utf8_b)) ||
        res) &&
      (!(same_bytes(statement_utf8_a, statement_utf8_b) &&
        diff_bytes(runner_check_utf8_a, runner_check_utf8_b)) ||
        res) &&
      (!(same_bytes(statement_utf8_a, statement_utf8_b) &&
        runner_timeout_a != runner_timeout_b) ||
        res) &&
      (!(same_bytes(statement_utf8_a, statement_utf8_b) &&
        diff_bytes(
          runner_evidence_ceiling_utf8_a,
          runner_evidence_ceiling_utf8_b,
        )) ||
        res) &&
      (!diff_bytes(statement_utf8_a, statement_utf8_b) || !res)
    },
} {
  let dlen = domain_bytes.length()
  let slen_a = statement_utf8_a.length()
  let slen_b = statement_utf8_b.length()
  if dlen < 0 ||
    dlen > 1000000000 ||
    slen_a < 0 ||
    slen_a > 1000000000 ||
    slen_b < 0 ||
    slen_b > 1000000000 {
    false
  } else {
    let proj_a = q03_project_digest_input_bytes(
      domain_bytes,
      statement_utf8_a,
      priority_code_a,
      priority_paragraph_utf8_a,
      runner_check_utf8_a,
      runner_timeout_a,
      runner_evidence_ceiling_utf8_a,
    )
    let proj_b = q03_project_digest_input_bytes(
      domain_bytes,
      statement_utf8_b,
      priority_code_b,
      priority_paragraph_utf8_b,
      runner_check_utf8_b,
      runner_timeout_b,
      runner_evidence_ceiling_utf8_b,
    )
    q03_projected_bytes_equal(proj_a, proj_b)
  }
}

///|
/// Q03-08: Strict 500-character cap for generated new requirement text
/// (identity sentence + blank line + trailing priority paragraph).
/// Accepts `0 <= text_char_len <= 500`; strictly rejects `text_char_len > 500`
/// and negative lengths EVEN WHEN `waiver_requested` is `true` (no waiver).
pub fn q03_new_requirement_length_ok(
  text_char_len : Int,
  waiver_requested : Bool,
) -> Bool where {
  proof_ensure: res => (!(text_char_len > 500) || !res) &&
    (!(text_char_len < 0) || !res) &&
    (!(text_char_len == 500) || res) &&
    (!(text_char_len == 501) || !res) &&
    (!(text_char_len > 500 && waiver_requested) || !res) &&
    res == within_new_req_char_cap(text_char_len),
} {
  let _ = waiver_requested
  0 <= text_char_len && text_char_len <= 500
}

///|
/// Q03-08: Overflow-safe combined length guard for `statement + "\n\n" + priority_paragraph`.
/// Guards both individual lengths within `0..500` before adding the 2-char `"\n\n"`
/// separator so 32-bit machine integer addition can never overflow.
pub fn q03_generated_total_len_ok(
  statement_char_len : Int,
  priority_para_char_len : Int,
  waiver_requested : Bool,
) -> Bool where {
  proof_ensure: res => (!(statement_char_len <= 0) || !res) &&
    (!(priority_para_char_len <= 0) || !res) &&
    (!(statement_char_len > 500 || priority_para_char_len > 500) || !res) &&
    (!(0 < statement_char_len &&
      statement_char_len <= 500 &&
      0 < priority_para_char_len &&
      priority_para_char_len <= 500 &&
      statement_char_len + 2 + priority_para_char_len > 500) ||
      !res) &&
    (!(0 < statement_char_len &&
      statement_char_len <= 500 &&
      0 < priority_para_char_len &&
      priority_para_char_len <= 500 &&
      statement_char_len + 2 + priority_para_char_len > 500 &&
      waiver_requested) ||
      !res) &&
    res ==
    (statement_char_len > 0 &&
    statement_char_len <= 500 &&
    priority_para_char_len > 0 &&
    priority_para_char_len <= 500 &&
    statement_char_len + 2 + priority_para_char_len <= 500),
} {
  let _ = waiver_requested
  if statement_char_len <= 0 ||
    statement_char_len > 500 ||
    priority_para_char_len <= 0 ||
    priority_para_char_len > 500 {
    false
  } else {
    statement_char_len + 2 + priority_para_char_len <= 500
  }
}

///|
/// Q03-09: Legacy overlong (> 500 chars) requirement migration guard.
/// Requires the legacy requirement to exceed 500 chars, be split into at least
/// 2 compliant replacement rows (`<= 500` chars each), with fresh distinct UIDs,
/// an explicit alias record mapping the old UID, and untouched legacy digest.
pub fn q03_legacy_migration_valid(
  legacy_char_len : Int,
  replacement_count : Int,
  all_replacements_within_cap : Bool,
  all_uids_fresh_and_distinct : Bool,
  alias_maps_old_uid : Bool,
  legacy_digest_preserved : Bool,
) -> Bool where {
  proof_ensure: res => (!(legacy_char_len <= 500) || !res) &&
    (!(replacement_count < 2) || !res) &&
    (all_replacements_within_cap || !res) &&
    (all_uids_fresh_and_distinct || !res) &&
    (alias_maps_old_uid || !res) &&
    (legacy_digest_preserved || !res) &&
    res ==
    (legacy_char_len > 500 &&
    replacement_count >= 2 &&
    all_replacements_within_cap &&
    all_uids_fresh_and_distinct &&
    alias_maps_old_uid &&
    legacy_digest_preserved),
} {
  legacy_char_len > 500 &&
  replacement_count >= 2 &&
  all_replacements_within_cap &&
  all_uids_fresh_and_distinct &&
  alias_maps_old_uid &&
  legacy_digest_preserved
}

///|
/// Q03-15: Toolchain lock validator engine binary SHA-256 pin guard.
/// Requires actual target engine bytes (`bytes_present == true`) of a compiled
/// engine binary (never missing bytes and never a wrapper/launcher script) whose
/// pinned and SHA-256-recomputed digests are both valid and equal.
pub fn q03_validator_binary_pin_valid(
  bytes_present : Bool,
  is_compiled_binary : Bool,
  is_script_or_wrapper : Bool,
  pinned_hash_valid : Bool,
  observed_hash_valid : Bool,
  digests_equal : Bool,
) -> Bool where {
  proof_ensure: res => (bytes_present || !res) &&
    (is_compiled_binary || !res) &&
    (!is_script_or_wrapper || !res) &&
    (pinned_hash_valid || !res) &&
    (observed_hash_valid || !res) &&
    (digests_equal || !res) &&
    res ==
    (bytes_present &&
    is_compiled_binary &&
    !is_script_or_wrapper &&
    pinned_hash_valid &&
    observed_hash_valid &&
    digests_equal),
} {
  bytes_present &&
  is_compiled_binary &&
  !is_script_or_wrapper &&
  pinned_hash_valid &&
  observed_hash_valid &&
  digests_equal
}

///|
/// Q03-14 / Q03-15: Validator receipt identity and independent gate-tree binding guard.
/// Requires:
/// - SHA-256-verified and strictly decoded validator Receipt bytes (`receipt_bytes_verified`)
/// - caller `ValidatorReceiptStatus` strictly matching decoded Receipt data and gate tree (`status_matches_receipt`)
/// - decoded Receipt vetting flag (`validator_vetted`) and present Receipt (`receipt_present`)
/// - decoded Receipt passing 10-word verdict (`proved` = 0 or `passed` = 1)
/// - decoded Receipt tree matching the independent gate-context active tree (`receipt_matches_gate_tree`)
/// - no Python prototype fallback (`!python_fallback`, honoring `T-OWN-04`)
/// - verified compiled engine binary bytes and pin (`binary_bytes_present`, `pin_valid`)
/// - exact binding of BOTH decoded Receipt engine name and verified compiled binary SHA-256 to the pinned engine
pub fn q03_validator_receipt_bound_to_pin(
  receipt_bytes_verified : Bool,
  status_matches_receipt : Bool,
  validator_vetted : Bool,
  receipt_present : Bool,
  verdict_code : Int,
  receipt_matches_gate_tree : Bool,
  python_fallback : Bool,
  binary_bytes_present : Bool,
  pin_valid : Bool,
  validator_name_matches : Bool,
  validator_binary_sha_matches : Bool,
) -> Bool where {
  proof_ensure: res => (receipt_bytes_verified || !res) &&
    (status_matches_receipt || !res) &&
    (validator_vetted || !res) &&
    (receipt_present || !res) &&
    (valid_q03_verdict_code(verdict_code) || !res) &&
    (is_q03_passing_verdict(verdict_code) || !res) &&
    (!is_q03_inconclusive_verdict(verdict_code) || !res) &&
    (receipt_matches_gate_tree || !res) &&
    (!python_fallback || !res) &&
    (binary_bytes_present || !res) &&
    (pin_valid || !res) &&
    (validator_name_matches || !res) &&
    (validator_binary_sha_matches || !res) &&
    res ==
    (receipt_bytes_verified &&
    status_matches_receipt &&
    validator_vetted &&
    receipt_present &&
    is_q03_passing_verdict(verdict_code) &&
    receipt_matches_gate_tree &&
    !python_fallback &&
    binary_bytes_present &&
    pin_valid &&
    validator_name_matches &&
    validator_binary_sha_matches),
} {
  receipt_bytes_verified &&
  status_matches_receipt &&
  validator_vetted &&
  receipt_present &&
  (verdict_code == 0 || verdict_code == 1) &&
  receipt_matches_gate_tree &&
  !python_fallback &&
  binary_bytes_present &&
  pin_valid &&
  validator_name_matches &&
  validator_binary_sha_matches
}

///|
/// Q03-11 / Q03-12 / Q03-13 / Q03-14 / Q03-15: Fail-closed Spec Gate master guard.
/// Rejects (`false`) on ANY of:
/// - empty manifest
/// - any statement drift (`statement_drift_count != 0`, Q03-11)
/// - any unresolved/ambiguous anchor (`unresolved_anchor_count != 0`, Q03-12)
/// - any priority paragraph violation (`priority_violation_count != 0`, Q03-05/06)
/// - any overlong new requirement (`overlong_count != 0`, Q03-08)
/// - strict OpenSpec non-zero exit, defects, or zero checked requirements (Q03-13)
/// - unvetted validator, missing Receipt, non-passing/inconclusive/NEEDS-RUN verdict,
///   stale tree, or unvetted Python prototype fallback (Q03-14, T-OWN-04)
/// - missing bytes, wrapper-script, or mismatched validator engine binary SHA-256 pin (Q03-15)
/// - validator Receipt not bound to the exact pinned engine name and verified binary digest
pub fn q03_spec_gate_passes(
  manifest_nonempty : Bool,
  statement_drift_count : Int,
  unresolved_anchor_count : Int,
  priority_violation_count : Int,
  overlong_count : Int,
  openspec_exit_code : Int,
  openspec_defect_count : Int,
  openspec_checked_count : Int,
  validator_vetted : Bool,
  validator_receipt_present : Bool,
  validator_verdict_code : Int,
  validator_tree_current : Bool,
  validator_python_fallback : Bool,
  validator_pin_valid : Bool,
  validator_identity_bound : Bool,
) -> Bool where {
  proof_ensure: res => (manifest_nonempty || !res) &&
    (!(statement_drift_count != 0) || !res) &&
    (!(unresolved_anchor_count != 0) || !res) &&
    (!(priority_violation_count != 0) || !res) &&
    (!(overlong_count != 0) || !res) &&
    (!(openspec_exit_code != 0) || !res) &&
    (!(openspec_defect_count != 0) || !res) &&
    (!(openspec_checked_count <= 0) || !res) &&
    (validator_vetted || !res) &&
    (validator_receipt_present || !res) &&
    (is_q03_passing_verdict(validator_verdict_code) || !res) &&
    (!is_q03_inconclusive_verdict(validator_verdict_code) || !res) &&
    (validator_tree_current || !res) &&
    (!validator_python_fallback || !res) &&
    (validator_pin_valid || !res) &&
    (validator_identity_bound || !res) &&
    res ==
    (manifest_nonempty &&
    statement_drift_count == 0 &&
    unresolved_anchor_count == 0 &&
    priority_violation_count == 0 &&
    overlong_count == 0 &&
    openspec_exit_code == 0 &&
    openspec_defect_count == 0 &&
    openspec_checked_count > 0 &&
    validator_vetted &&
    validator_receipt_present &&
    is_q03_passing_verdict(validator_verdict_code) &&
    validator_tree_current &&
    !validator_python_fallback &&
    validator_pin_valid &&
    validator_identity_bound),
} {
  manifest_nonempty &&
  statement_drift_count == 0 &&
  unresolved_anchor_count == 0 &&
  priority_violation_count == 0 &&
  overlong_count == 0 &&
  openspec_exit_code == 0 &&
  openspec_defect_count == 0 &&
  openspec_checked_count > 0 &&
  validator_vetted &&
  validator_receipt_present &&
  (validator_verdict_code == 0 || validator_verdict_code == 1) &&
  validator_tree_current &&
  !validator_python_fallback &&
  validator_pin_valid &&
  validator_identity_bound
}
