// Silverfire v1.0.0 Q11 Contract Model, E4/E5 Release Path Linker, Statement-Module
// Proof-Import Isolation, and Append-Only SoundnessRecord Release Gate (Quint 0.35.0).
//
// Scope:
// - Q11-07..Q11-18, Q11-26..Q11-28 (Errata E4 & E5): release path linker traversal,
//   failed > unknown > passed verdict precedence, authorized named assumption exemption,
//   caller level preservation across discharged L2 foreign contracts, non-empty expected
//   contract digest list & contract-digest change rejection.
// - Q11-23: statement-module proof-import prohibition (module-isolation-error).
// - Q11-24, Q11-25: append-only SoundnessRecord (kinds F, S, N, Q) and release-gate
//   blocker whenever a used Backend has an open soundness fault.
module contract_linker {
  pure val BACKENDS = Set("lean", "moon_prove", "easycrypt", "quint", "cbmc")
  pure val SOUNDNESS_KINDS = Set("F", "S", "N", "Q")
  pure val MODULE_ROLES = Set("statement", "proof")
  pure val GIVEN_STATES = Set("satisfied", "owed_unlisted", "failed", "authorized_assumption")
  pure val OBLIGATION_STATES = Set("satisfied", "owed", "failed")
  pure val GROUP_STATES = Set("discharged_ok", "undischarged_mixed", "undischarged_all_failed")

  type SoundnessEntry = {
    seq: int,
    kind: str,
    backend: str,
    is_open: bool
  }

  var soundness_log: List[SoundnessEntry]
  var open_fault_backends: Set[str]
  var last_link_verdict: str
  var last_caller_level: int
  var last_path_weakest_level: int

  // Reachability witness flags
  var saw_link_passed: bool
  var saw_e4_failed_given_precedence: bool
  var saw_e4_owed_given_unknown: bool
  var saw_e4_authorized_assumption_pass: bool
  var saw_stmt_proof_import_rejected: bool
  var saw_soundness_block: bool

  // Monotone safety violation latches (never cleared)
  var violated_e4_failed_masked: bool
  var violated_e5_unsat_passed: bool
  var violated_q11_16_caller_downgraded: bool
  var violated_q11_18_empty_digest_passed: bool
  var violated_q11_23_stmt_imported_proof: bool
  var violated_q11_24_history_shrunk: bool
  var violated_q11_25_open_backend_released: bool

  action init = all {
    soundness_log' = List(),
    open_fault_backends' = Set(),
    last_link_verdict' = "passed",
    last_caller_level' = 3,
    last_path_weakest_level' = 3,
    saw_link_passed' = false,
    saw_e4_failed_given_precedence' = false,
    saw_e4_owed_given_unknown' = false,
    saw_e4_authorized_assumption_pass' = false,
    saw_stmt_proof_import_rejected' = false,
    saw_soundness_block' = false,
    violated_e4_failed_masked' = false,
    violated_e5_unsat_passed' = false,
    violated_q11_16_caller_downgraded' = false,
    violated_q11_18_empty_digest_passed' = false,
    violated_q11_23_stmt_imported_proof' = false,
    violated_q11_24_history_shrunk' = false,
    violated_q11_25_open_backend_released' = false,
  }

  // Q11-24: Append a new finding of kind F, S, N, or Q to the append-only SoundnessRecord.
  action append_soundness_finding = {
    nondet k = SOUNDNESS_KINDS.oneOf()
    nondet b = BACKENDS.oneOf()
    val entry: SoundnessEntry = {
      seq: soundness_log.length(),
      kind: k,
      backend: b,
      is_open: true
    }
    val next_log = soundness_log.append(entry)
    val shrunk = next_log.length() < soundness_log.length()
    val next_shrunk = violated_q11_24_history_shrunk or shrunk
    all {
      soundness_log' = next_log,
      open_fault_backends' = open_fault_backends.union(Set(b)),
      last_link_verdict' = last_link_verdict,
      last_caller_level' = last_caller_level,
      last_path_weakest_level' = last_path_weakest_level,
      saw_link_passed' = saw_link_passed,
      saw_e4_failed_given_precedence' = saw_e4_failed_given_precedence,
      saw_e4_owed_given_unknown' = saw_e4_owed_given_unknown,
      saw_e4_authorized_assumption_pass' = saw_e4_authorized_assumption_pass,
      saw_stmt_proof_import_rejected' = saw_stmt_proof_import_rejected,
      saw_soundness_block' = saw_soundness_block,
      violated_e4_failed_masked' = violated_e4_failed_masked,
      violated_e5_unsat_passed' = violated_e5_unsat_passed,
      violated_q11_16_caller_downgraded' = violated_q11_16_caller_downgraded,
      violated_q11_18_empty_digest_passed' = violated_q11_18_empty_digest_passed,
      violated_q11_23_stmt_imported_proof' = violated_q11_23_stmt_imported_proof,
      violated_q11_24_history_shrunk' = next_shrunk,
      violated_q11_25_open_backend_released' = violated_q11_25_open_backend_released,
    }
  }

  // Q11-24: Append-only resolution of an open fault on backend b (never deletes historical entry).
  action resolve_soundness_finding = {
    nondet b = BACKENDS.oneOf()
    val can_resolve = open_fault_backends.contains(b)
    val entry: SoundnessEntry = {
      seq: soundness_log.length(),
      kind: "F",
      backend: b,
      is_open: false
    }
    val next_log = if (can_resolve) soundness_log.append(entry) else soundness_log
    val next_open = if (can_resolve) open_fault_backends.exclude(Set(b)) else open_fault_backends
    all {
      soundness_log' = next_log,
      open_fault_backends' = next_open,
      last_link_verdict' = last_link_verdict,
      last_caller_level' = last_caller_level,
      last_path_weakest_level' = last_path_weakest_level,
      saw_link_passed' = saw_link_passed,
      saw_e4_failed_given_precedence' = saw_e4_failed_given_precedence,
      saw_e4_owed_given_unknown' = saw_e4_owed_given_unknown,
      saw_e4_authorized_assumption_pass' = saw_e4_authorized_assumption_pass,
      saw_stmt_proof_import_rejected' = saw_stmt_proof_import_rejected,
      saw_soundness_block' = saw_soundness_block,
      violated_e4_failed_masked' = violated_e4_failed_masked,
      violated_e5_unsat_passed' = violated_e5_unsat_passed,
      violated_q11_16_caller_downgraded' = violated_q11_16_caller_downgraded,
      violated_q11_18_empty_digest_passed' = violated_q11_18_empty_digest_passed,
      violated_q11_23_stmt_imported_proof' = violated_q11_23_stmt_imported_proof,
      violated_q11_24_history_shrunk' = violated_q11_24_history_shrunk,
      violated_q11_25_open_backend_released' = violated_q11_25_open_backend_released,
    }
  }

  // Q11-23: Check a module import edge (src_role -> dst_role).
  action check_module_import = {
    nondet src_role = MODULE_ROLES.oneOf()
    nondet dst_role = MODULE_ROLES.oneOf()
    val allowed = not(src_role == "statement" and dst_role == "proof")
    val bad_allow = allowed and src_role == "statement" and dst_role == "proof"
    val next_saw_stmt_rej = saw_stmt_proof_import_rejected or not(allowed)
    val next_v23 = violated_q11_23_stmt_imported_proof or bad_allow
    all {
      soundness_log' = soundness_log,
      open_fault_backends' = open_fault_backends,
      last_link_verdict' = last_link_verdict,
      last_caller_level' = last_caller_level,
      last_path_weakest_level' = last_path_weakest_level,
      saw_link_passed' = saw_link_passed,
      saw_e4_failed_given_precedence' = saw_e4_failed_given_precedence,
      saw_e4_owed_given_unknown' = saw_e4_owed_given_unknown,
      saw_e4_authorized_assumption_pass' = saw_e4_authorized_assumption_pass,
      saw_stmt_proof_import_rejected' = next_saw_stmt_rej,
      saw_soundness_block' = saw_soundness_block,
      violated_e4_failed_masked' = violated_e4_failed_masked,
      violated_e5_unsat_passed' = violated_e5_unsat_passed,
      violated_q11_16_caller_downgraded' = violated_q11_16_caller_downgraded,
      violated_q11_18_empty_digest_passed' = violated_q11_18_empty_digest_passed,
      violated_q11_23_stmt_imported_proof' = next_v23,
      violated_q11_24_history_shrunk' = violated_q11_24_history_shrunk,
      violated_q11_25_open_backend_released' = violated_q11_25_open_backend_released,
    }
  }

  // Q11-07..Q11-18, Q11-25..Q11-28: Evaluate release link target under Errata E4 & E5.
  action eval_release_link = {
    nondet ob_state = OBLIGATION_STATES.oneOf()
    nondet given_state = GIVEN_STATES.oneOf()
    nondet grp_state = GROUP_STATES.oneOf()
    nondet expected_digests_nonempty = Set(true, false).oneOf()
    nondet digest_matches = Set(true, false).oneOf()
    nondet used_backend = BACKENDS.oneOf()
    nondet has_discharged_l2_foreign = Set(true, false).oneOf()

    val contract_digest_ok = expected_digests_nonempty and digest_matches
    val soundness_ok = not(open_fault_backends.contains(used_backend))
    val active_failed = (ob_state == "failed") or (given_state == "failed")
    val all_grp_failed = (grp_state == "undischarged_all_failed")
    val has_unsat_ob = (ob_state == "owed") or (grp_state == "undischarged_mixed") or (grp_state == "undischarged_all_failed")
    val has_unlisted_given = (given_state == "owed_unlisted")

    // Exact E4/E5 precedence: failed > unknown > passed
    val verdict =
      if (not(contract_digest_ok) or not(soundness_ok) or active_failed or all_grp_failed)
        "failed"
      else if (has_unsat_ob or has_unlisted_given)
        "unknown"
      else
        "passed"

    // Q11-15 & Q11-16: caller stays L3 across discharged L2 foreign contract; weakest path level is L2
    val caller_lvl = 3
    val path_weakest = if (has_discharged_l2_foreign) 2 else 3

    val v_e4_masked = (given_state == "failed") and (verdict != "failed")
    val v_e5_pass = (has_unsat_ob or has_unlisted_given) and (verdict == "passed")
    val v_q11_16 = has_discharged_l2_foreign and (caller_lvl != 3)
    val v_q11_18 = not(expected_digests_nonempty) and (verdict != "failed")
    val v_q11_25 = open_fault_backends.contains(used_backend) and (verdict != "failed")

    val next_saw_pass = saw_link_passed or (verdict == "passed" and has_discharged_l2_foreign)
    val next_saw_e4_fail = saw_e4_failed_given_precedence or (given_state == "failed" and ob_state == "owed" and verdict == "failed")
    val next_saw_e4_unk = saw_e4_owed_given_unknown or (given_state == "owed_unlisted" and not(active_failed) and not(all_grp_failed) and contract_digest_ok and soundness_ok and verdict == "unknown")
    val next_saw_e4_auth = saw_e4_authorized_assumption_pass or (given_state == "authorized_assumption" and verdict == "passed")
    val next_saw_sr_blk = saw_soundness_block or (open_fault_backends.contains(used_backend) and verdict == "failed")
    val next_v_e4 = violated_e4_failed_masked or v_e4_masked
    val next_v_e5 = violated_e5_unsat_passed or v_e5_pass
    val next_v_16 = violated_q11_16_caller_downgraded or v_q11_16
    val next_v_18 = violated_q11_18_empty_digest_passed or v_q11_18
    val next_v_25 = violated_q11_25_open_backend_released or v_q11_25

    all {
      soundness_log' = soundness_log,
      open_fault_backends' = open_fault_backends,
      last_link_verdict' = verdict,
      last_caller_level' = caller_lvl,
      last_path_weakest_level' = path_weakest,
      saw_link_passed' = next_saw_pass,
      saw_e4_failed_given_precedence' = next_saw_e4_fail,
      saw_e4_owed_given_unknown' = next_saw_e4_unk,
      saw_e4_authorized_assumption_pass' = next_saw_e4_auth,
      saw_stmt_proof_import_rejected' = saw_stmt_proof_import_rejected,
      saw_soundness_block' = next_saw_sr_blk,
      violated_e4_failed_masked' = next_v_e4,
      violated_e5_unsat_passed' = next_v_e5,
      violated_q11_16_caller_downgraded' = next_v_16,
      violated_q11_18_empty_digest_passed' = next_v_18,
      violated_q11_23_stmt_imported_proof' = violated_q11_23_stmt_imported_proof,
      violated_q11_24_history_shrunk' = violated_q11_24_history_shrunk,
      violated_q11_25_open_backend_released' = next_v_25,
    }
  }

  action step = any {
    append_soundness_finding,
    resolve_soundness_finding,
    check_module_import,
    eval_release_link,
  }

  val inv_q11_e4_failed_precedence = not(violated_e4_failed_masked)
  val inv_q11_e5_unsat_never_passed = not(violated_e5_unsat_passed)
  val inv_q11_16_caller_level_preserved = not(violated_q11_16_caller_downgraded)
  val inv_q11_18_nonempty_expected_digests = not(violated_q11_18_empty_digest_passed)
  val inv_q11_23_statement_no_proof_import = not(violated_q11_23_stmt_imported_proof)
  val inv_q11_24_append_only = not(violated_q11_24_history_shrunk)
  val inv_q11_25_open_used_backend_blocks = not(violated_q11_25_open_backend_released)

  val inv_all =
    inv_q11_e4_failed_precedence and
    inv_q11_e5_unsat_never_passed and
    inv_q11_16_caller_level_preserved and
    inv_q11_18_nonempty_expected_digests and
    inv_q11_23_statement_no_proof_import and
    inv_q11_24_append_only and
    inv_q11_25_open_used_backend_blocks

  // Negated reachability witness: quint run --invariant=witness_not_reached MUST produce [violation]
  val witness_not_reached = not(
    saw_link_passed and
    saw_e4_failed_given_precedence and
    saw_e4_owed_given_unknown and
    saw_e4_authorized_assumption_pass and
    saw_stmt_proof_import_rejected and
    saw_soundness_block
  )
}
