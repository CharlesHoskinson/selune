///|
/// Pure `moon prove`-verified CLI WAL-journal & deterministic ID prefix kernels.
/// Zero `proof_axiomatized` assumptions; zero external imports for fast Z3 verification.
///
/// WAL journal phase encoding:
///   0 = intent_logged
///   1 = ref_updated
///   2 = facts_published
///   3 = events_recorded
///   4 = completed (terminal)
///   5 = aborted_before_ref_update (terminal)

///|
/// Valid WAL-journal state transitions are strictly monotonic (`to_phase > from_phase`),
/// never leave a terminal state (`4` or `5`), and NEVER abort after `ref_updated` (`1`).
pub fn wal_transition_valid(from_phase : Int, to_phase : Int) -> Bool where {
  proof_require: from_phase >= 0 && from_phase <= 5 && to_phase >= 0 && to_phase <= 5,
  proof_ensure: res =>
    (!res || (to_phase > from_phase && from_phase != 4 && from_phase != 5)) &&
    !(res && from_phase >= 1 && to_phase == 5) &&
    !(res && from_phase == 5),
} {
  if from_phase == 0 {
    to_phase == 1 || to_phase == 5
  } else if from_phase == 1 {
    to_phase == 2
  } else if from_phase == 2 {
    to_phase == 3
  } else if from_phase == 3 {
    to_phase == 4
  } else {
    false
  }
}

///|
/// P0-02 revert supersession safety: supersession events may ONLY be recorded for
/// revert landings strictly AFTER ref update and fact publication (`phase >= 2 && phase <= 4`),
/// NEVER at `intent_logged` (`0`), `ref_updated` (`1`), or `aborted_before_ref_update` (`5`).
pub fn wal_allows_supersession(phase : Int, is_revert : Bool) -> Bool where {
  proof_require: phase >= 0 && phase <= 5,
  proof_ensure: res =>
    res == (is_revert && phase >= 2 && phase <= 4) &&
    !(res && phase == 0) &&
    !(res && phase == 5),
} {
  is_revert && phase >= 2 && phase <= 4
}

///|
/// Crash-recovery decision kernel: returns true iff an incomplete journal MUST recover
/// forward to completion (either `phase` already passed ref update `1..3`, or `phase == 0`
/// and Git ref inspection proved the intended commit landed on the branch).
/// Terminal journals (`4`, `5`) never re-run recovery.
pub fn recovery_must_commit_forward(phase : Int, ref_landed : Bool) -> Bool where {
  proof_require: phase >= 0 && phase <= 5,
  proof_ensure: res =>
    (!res || (phase != 4 && phase != 5 && (phase >= 1 || ref_landed))) &&
    !(res && phase == 0 && !ref_landed),
} {
  if phase == 4 || phase == 5 {
    false
  } else if phase >= 1 {
    true
  } else {
    ref_landed
  }
}

///|
/// Deterministic content-addressed ID prefix & digest-length invariant kernel:
///   kind 0 = "cand:sha256:" (prefix 12, hex 16, total 28)
///   kind 1 = "cand:revert:" (prefix 12, hex 16, total 28)
///   kind 2 = "hnd:val:"     (prefix 8,  hex 16, total 24)
///   kind 3 = "land:sha256:" (prefix 12, hex 16, total 28)
///   kind 4 = "ev:sha256:"   (prefix 10, hex 64, total 74)
///   kind 5 = "ctx:sha256:"  (prefix 11, hex 64, total 75)
pub fn id_prefix_invariant(
  kind : Int,
  prefix_len : Int,
  digest_hex_len : Int,
  total_len : Int,
) -> Bool where {
  proof_require: kind >= 0 && kind <= 5 && prefix_len >= 0 && digest_hex_len >= 0 && total_len >= 0,
  proof_ensure: res =>
    !res ||
    (total_len == prefix_len + digest_hex_len && total_len >= 24 && digest_hex_len >= 16),
} {
  if kind == 0 || kind == 1 || kind == 3 {
    prefix_len == 12 && digest_hex_len == 16 && total_len == 28
  } else if kind == 2 {
    prefix_len == 8 && digest_hex_len == 16 && total_len == 24
  } else if kind == 4 {
    prefix_len == 10 && digest_hex_len == 64 && total_len == 74
  } else if kind == 5 {
    prefix_len == 11 && digest_hex_len == 64 && total_len == 75
  } else {
    false
  }
}

///|
/// P1-10 strict total token budget admissibility kernel:
/// guarantees `actual_tokens <= budget` and `budget >= min_envelope_tokens >= 1`.
pub fn token_budget_admissible(
  min_envelope_tokens : Int,
  actual_tokens : Int,
  budget : Int,
) -> Bool where {
  proof_require: min_envelope_tokens >= 0 && actual_tokens >= 0 && budget >= 0,
  proof_ensure: res =>
    !res ||
    (min_envelope_tokens >= 1 && budget >= min_envelope_tokens && actual_tokens <= budget),
} {
  min_envelope_tokens >= 1 &&
  budget >= min_envelope_tokens &&
  actual_tokens >= min_envelope_tokens &&
  actual_tokens <= budget
}

///|
test "verified CLI proof kernels match runtime expectations" {
  assert_true(wal_transition_valid(0, 1))
  assert_true(wal_transition_valid(0, 5))
  assert_true(wal_transition_valid(1, 2))
  assert_true(wal_transition_valid(2, 3))
  assert_true(wal_transition_valid(3, 4))
  assert_false(wal_transition_valid(1, 5))
  assert_false(wal_transition_valid(4, 5))
  assert_false(wal_transition_valid(5, 1))
  assert_false(wal_transition_valid(2, 1))

  assert_false(wal_allows_supersession(0, true))
  assert_false(wal_allows_supersession(1, true))
  assert_true(wal_allows_supersession(2, true))
  assert_true(wal_allows_supersession(3, true))
  assert_false(wal_allows_supersession(5, true))
  assert_false(wal_allows_supersession(3, false))

  assert_false(recovery_must_commit_forward(0, false))
  assert_true(recovery_must_commit_forward(0, true))
  assert_true(recovery_must_commit_forward(1, false))
  assert_false(recovery_must_commit_forward(4, true))
  assert_false(recovery_must_commit_forward(5, true))

  assert_true(id_prefix_invariant(0, 12, 16, 28))
  assert_true(id_prefix_invariant(1, 12, 16, 28))
  assert_true(id_prefix_invariant(2, 8, 16, 24))
  assert_true(id_prefix_invariant(3, 12, 16, 28))
  assert_true(id_prefix_invariant(4, 10, 64, 74))
  assert_true(id_prefix_invariant(5, 11, 64, 75))
  assert_false(id_prefix_invariant(0, 12, 8, 20))

  assert_true(token_budget_admissible(164, 240, 256))
  assert_false(token_budget_admissible(164, 164, 128))
  assert_false(token_budget_admissible(164, 300, 256))
}
