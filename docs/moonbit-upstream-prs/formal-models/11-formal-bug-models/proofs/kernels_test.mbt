///|
/// Executable black-box sanity tests for all 3 Z3-verified formal bug-model kernels.

///|
test "perceus_kernel: guarded borrowed loop invariants and buggy witness" {
  assert_true(@formal_bug_models_proofs.no_uaf_on_borrowed_loop(1L, false, false))
  assert_true(@formal_bug_models_proofs.no_uaf_on_borrowed_loop(2L, true, true))
  assert_true(@formal_bug_models_proofs.no_double_free(1L, false, false))
  assert_true(@formal_bug_models_proofs.rc_positive_during_loop(1L, 1L, 1L, 1L))
  assert_true(@formal_bug_models_proofs.mode3_getfield_base_live(1L, true))
  assert_true(@formal_bug_models_proofs.buggy_exit_free_drops_borrowed_witness())
  // Owned local (is_borrowed=false, live_after=false) is genuinely reclaimed
  assert_eq(@formal_bug_models_proofs.guarded_rc_after_edge(1L, false, false), 0L)
}

///|
test "raii_kernel: alignment, null-guard, idempotent close, parent-child drop" {
  assert_eq(@formal_bug_models_proofs.align_up_8(0L), 0L)
  assert_eq(@formal_bug_models_proofs.align_up_8(1L), 8L)
  assert_eq(@formal_bug_models_proofs.align_up_8(4L), 8L)
  assert_eq(@formal_bug_models_proofs.align_up_8(8L), 8L)
  assert_eq(@formal_bug_models_proofs.align_up_8(12L), 16L)
  assert_eq(@formal_bug_models_proofs.align_up_8(24L), 24L)
  assert_true(@formal_bug_models_proofs.align_up_8_monotonic(4L, 12L))
  assert_true(@formal_bug_models_proofs.align_up_8_idempotent(13L))
  assert_true(@formal_bug_models_proofs.null_guarded_decref_safe(0L, 1L))
  assert_true(@formal_bug_models_proofs.null_guarded_decref_safe(4096L, 2L))
  assert_true(@formal_bug_models_proofs.idempotent_close_exact_once())
  assert_true(@formal_bug_models_proofs.parent_pin_keeps_db_alive(3L, 1L, 2L))
  assert_true(@formal_bug_models_proofs.child_before_parent_drop_order(1L))
}

///|
test "security_kernel: cstr equivalence, dirfd confinement, and WhyML precedence" {
  assert_true(@formal_bug_models_proofs.cstr_prefix_equivalence(12L, -1L))
  assert_true(@formal_bug_models_proofs.cstr_prefix_equivalence(25L, 9L))
  assert_true(@formal_bug_models_proofs.cstr_buggy_truncation_witness())
  assert_true(
    @formal_bug_models_proofs.dirfd_openat2_admit(false, false, false, false, true),
  )
  assert_false(
    @formal_bug_models_proofs.dirfd_openat2_admit(false, false, false, true, false),
  )
  assert_false(
    @formal_bug_models_proofs.dirfd_openat2_admit(false, false, true, false, true),
  )
  assert_false(
    @formal_bug_models_proofs.dirfd_openat2_admit(true, false, false, false, true),
  )
  assert_true(
    @formal_bug_models_proofs.dirfd_confinement(false, false, false, true, false),
  )
  assert_true(
    @formal_bug_models_proofs.dirfd_confinement(false, false, false, false, true),
  )
  assert_true(@formal_bug_models_proofs.whyml_precedence_bug_witness())
  assert_true(@formal_bug_models_proofs.whyml_imp_precedence_bug_witness())
  assert_true(@formal_bug_models_proofs.whyml_parenthesized_equiv(false, false, true))
  assert_true(@formal_bug_models_proofs.whyml_parenthesized_equiv(true, false, true))
}
