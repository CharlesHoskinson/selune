///|
/// Executable black-box sanity tests confirming all 31 Z3-proved kernel functions
/// execute with exact expected results under native compilation (`moon test --deny-warn`).

///|
test "PR #1 native link plan kernels" {
  assert_eq(@formal_audit_confirmation_proofs.lib_build_schedules_zero_exes(0L), 0L)
  assert_eq(@formal_audit_confirmation_proofs.lib_build_schedules_zero_exes(1L), 1L)
  assert_eq(@formal_audit_confirmation_proofs.lib_build_schedules_zero_exes(2L), 1L)
  assert_eq(@formal_audit_confirmation_proofs.lib_build_schedules_zero_exes(3L), 1L)
  assert_true(@formal_audit_confirmation_proofs.buggy_lib_link_schedules_exe_witness())
  assert_eq(@formal_audit_confirmation_proofs.concat_preserves_multiplicity(2L, 1L), 3L)
  assert_true(@formal_audit_confirmation_proofs.set_dedup_loses_multiplicity_witness(2L, 1L))
  assert_true(
    @formal_audit_confirmation_proofs.archives_precede_dependent_before_dependency(
      3L, 5L, 2L, 2L, 0L, 0L,
    ),
  )
  assert_eq(@formal_audit_confirmation_proofs.unrelated_and_cc_flags_excluded(4L, 7L), 0L)
}

///|
test "PR #2 checked owned CString + cells_rename adapter kernels" {
  assert_eq(@formal_audit_confirmation_proofs.cstring_buf_len(0), 1)
  assert_eq(@formal_audit_confirmation_proofs.cstring_buf_len(5), 6)
  assert_eq(@formal_audit_confirmation_proofs.view_slice_index_in_bounds(10, 2, 5, 3), 5)
  assert_eq(@formal_audit_confirmation_proofs.interior_nul_relative_offset(10, 2, 5, 4), 2)
  assert_eq(@formal_audit_confirmation_proofs.utf16_surrogate_classify(0), 0)
  assert_eq(@formal_audit_confirmation_proofs.utf16_surrogate_classify(0xD800), 1)
  assert_eq(@formal_audit_confirmation_proofs.utf16_surrogate_classify(0xDC00), 2)
  assert_eq(@formal_audit_confirmation_proofs.utf16_surrogate_classify(65), 3)
  assert_eq(@formal_audit_confirmation_proofs.cells_rename_adapter_return(0, 2), 0)
  assert_eq(@formal_audit_confirmation_proofs.cells_rename_adapter_return(-1, 2), -2)
  assert_eq(@formal_audit_confirmation_proofs.cells_rename_adapter_return(-1, 13), -13)
  assert_true(@formal_audit_confirmation_proofs.buggy_direct_rename_loses_errno_witness(2))
}

///|
test "Bugfix #1 WhyML precedence + production SARIF kernels" {
  assert_eq(@formal_audit_confirmation_proofs.sarif_severity_of_status_fixed(0), 1)
  assert_eq(@formal_audit_confirmation_proofs.sarif_severity_of_status_fixed(1), 1)
  assert_eq(@formal_audit_confirmation_proofs.sarif_severity_of_status_fixed(2), 3)
  assert_eq(@formal_audit_confirmation_proofs.sarif_severity_of_status_fixed(5), 2)
  assert_true(@formal_audit_confirmation_proofs.sarif_buggy_accepts_sev4_witness())
  assert_true(@formal_audit_confirmation_proofs.sarif_fixed_accepts_3_rejects_4())
  assert_true(@formal_audit_confirmation_proofs.whyml_and_or_bug_witness())
  assert_true(@formal_audit_confirmation_proofs.whyml_and_imp_bug_witness())
  assert_true(@formal_audit_confirmation_proofs.whyml_imp_assoc_bug_witness())
}

///|
test "Bugfix #2 external object 30-bit header + memcpy kernels" {
  let h0 = @formal_audit_confirmation_proofs.ext_obj_header_encode(0U)
  assert_eq(h0 / 1073741824U, 2U)
  assert_eq(h0 % 1073741824U, 0U)
  let h_odd = @formal_audit_confirmation_proofs.ext_obj_header_encode(13U)
  assert_eq(h_odd % 1073741824U, 13U)
  let h_max = @formal_audit_confirmation_proofs.ext_obj_header_encode(1073741823U)
  assert_eq(h_max / 1073741824U, 2U)
  assert_eq(h_max % 1073741824U, 1073741823U)
  assert_true(@formal_audit_confirmation_proofs.ext_obj_header_truncation_witness())
  assert_true(@formal_audit_confirmation_proofs.ext_obj_guard_accepts_iff_30bit(1073741823U))
  assert_false(@formal_audit_confirmation_proofs.ext_obj_guard_accepts_iff_30bit(1073741824U))
  assert_eq(@formal_audit_confirmation_proofs.ext_obj_extent_fits_fnptr(1073741823U), 1073741831U)
  assert_eq(@formal_audit_confirmation_proofs.ext_obj_memcpy_byte_roundtrip(0x12345678L, 13L), 0x12345678L)
  assert_eq(@formal_audit_confirmation_proofs.ext_obj_last_drop_exact_once(1L), 1L)
  assert_eq(@formal_audit_confirmation_proofs.ext_obj_last_drop_exact_once(2L), 0L)
}

///|
test "Prototype bugs 08, 09, 06, 02 kernels" {
  assert_true(@formal_audit_confirmation_proofs.net_overflow_rejected_witness())
  assert_true(@formal_audit_confirmation_proofs.sqlite_checked_col_access(true, 2L, 1L))
  assert_false(@formal_audit_confirmation_proofs.sqlite_checked_col_access(false, 2L, 0L))
  assert_false(@formal_audit_confirmation_proofs.sqlite_checked_col_access(true, 2L, 2L))
  assert_eq(@formal_audit_confirmation_proofs.sqlite_txn_body_at_most_once(3L, true, true), 1L)
  assert_eq(@formal_audit_confirmation_proofs.sqlite_txn_body_at_most_once(3L, false, false), 0L)
  assert_true(@formal_audit_confirmation_proofs.proc_status_preserves_caps(4096L, 4096L))
  assert_eq(@formal_audit_confirmation_proofs.proc_unified_deadline_remaining(10L, 10L), 0L)
  assert_eq(@formal_audit_confirmation_proofs.proc_unified_deadline_remaining(3L, 10L), 7L)
  assert_eq(@formal_audit_confirmation_proofs.cstr_owned_borrow_live_no_retired_read(1L), 0L)
}
