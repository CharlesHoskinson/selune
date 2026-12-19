///|
/// Runtime boundary tests and non-vacuity witness/drop controls for the Q02 proof kernel.

///|
test "Q02 proof kernel: 9-test closure ordering and Erratum E1 precedence" {
  // Test 1 (blocked) preempts everything
  assert_eq(
    classify_formal_closure_code(
      true, true, false, true, true, false, false, true, 2,
    ),
    0,
  )
  // Test 2 (assumed) preempts open/owed/stale/not-audited
  assert_eq(
    classify_formal_closure_code(
      false, true, false, true, true, false, false, true, 2,
    ),
    1,
  )
  // Test 3 (open: zero bindings)
  assert_eq(
    classify_formal_closure_code(
      false, false, false, true, true, false, false, true, 2,
    ),
    2,
  )
  // Test 4 (binding owed) preempts Test 5 (stale) and Test 6 (not-audited) (Erratum E1 / Q02-57)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, true, true, false, false, true, 2,
    ),
    3,
  )
  // Test 5 (stale-source) preempts Test 6 (not-audited) (Erratum E1 / Q02-58)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, true, false, false, true, 2,
    ),
    4,
  )
  // Test 6 (not-audited) when tests 1-5 fall through and no current receipt (Q02-05)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, false, false, true, 2,
    ),
    5,
  )
  // Test 7 (failed) when receipt outside accept set (Q02-04)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, false, true, 2,
    ),
    6,
  )
  // Test 8 (dependency owed)
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, true, 2,
    ),
    3,
  )
  // Test 9 (closed targets: 0->proved(7), 1->refuted(8), 2->model-proved(9), 3->implementation-proved(10))
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 0,
    ),
    7,
  )
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 1,
    ),
    8,
  )
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 2,
    ),
    9,
  )
  assert_eq(
    classify_formal_closure_code(
      false, false, true, false, false, true, true, false, 3,
    ),
    10,
  )
}

///|
test "Q02 proof kernel: eligibility, backend caps, exclusions, monotonicity, satisfaction" {
  // Unclosed codes 0..6 => L0 (0); closed codes 7..10 => L3 (3)
  for c in 0..<=6 {
    assert_eq(closure_eligibility_rank(c), 0)
  }
  for c in 7..<=10 {
    assert_eq(closure_eligibility_rank(c), 3)
  }
  // Backend caps
  assert_eq(backend_cap_rank(5, false, false, false, true, false), 3)
  assert_eq(backend_cap_rank(5, false, false, false, false, false), 0)
  assert_eq(backend_cap_rank(4, false, false, false, true, true), 2)
  assert_eq(backend_cap_rank(4, false, false, false, true, false), 0)
  assert_eq(backend_cap_rank(3, false, false, false, false, false), 2)
  assert_eq(backend_cap_rank(2, true, true, true, false, false), 2)
  assert_eq(backend_cap_rank(2, false, true, true, false, false), 1)
  assert_eq(backend_cap_rank(2, true, false, true, false, false), 1)
  assert_eq(backend_cap_rank(2, true, true, false, false, false), 1)
  assert_eq(backend_cap_rank(1, false, false, false, false, false), 1)
  assert_eq(backend_cap_rank(0, true, true, true, true, true), 0)

  // Exclusions fire before positive levels
  assert_eq(compute_evidence_level_rank(true, false, false, 9, 3, 3), 0)
  assert_eq(compute_evidence_level_rank(false, true, false, 9, 3, 3), 0)
  assert_eq(compute_evidence_level_rank(false, false, true, 10, 3, 3), 0)
  // Zero eligibility cannot upgrade
  assert_eq(compute_evidence_level_rank(false, false, false, 3, 3, 3), 0)
  assert_eq(compute_evidence_level_rank(false, false, false, 6, 3, 3), 0)
  // Exact min formula on closed rows
  assert_eq(compute_evidence_level_rank(false, false, false, 10, 3, 3), 3)
  assert_eq(compute_evidence_level_rank(false, false, false, 10, 2, 3), 2)
  assert_eq(compute_evidence_level_rank(false, false, false, 9, 3, 1), 1)
  // Monotonicity & neutral USES floor
  assert_eq(neutral_uses_floor_rank(), 3)
  assert_eq(combine_uses_floor_rank(3, 2), 2)
  assert_true(evidence_level_monotonic(0, 2, 1, 3, 3, 2))
  // Plain USES & USES ANY qualification reject refuted (8)
  assert_true(plain_uses_edge_closed_kernel(7))
  assert_false(plain_uses_edge_closed_kernel(8))
  assert_true(plain_uses_edge_closed_kernel(9))
  assert_true(plain_uses_edge_closed_kernel(10))
  assert_true(uses_any_member_qualifies_kernel(9, true))
  assert_false(uses_any_member_qualifies_kernel(9, false))
  assert_false(uses_any_member_qualifies_kernel(8, true))
  // Obligation satisfaction & required observations
  assert_false(obligation_is_satisfied_kernel(6, false, true, 0, 0, 0))
  assert_false(obligation_is_satisfied_kernel(8, false, true, 3, 1, 1))
  assert_true(obligation_is_satisfied_kernel(8, true, true, 3, 2, 1))
  assert_true(obligation_is_satisfied_kernel(10, false, true, 2, 2, 1))
  assert_false(obligation_is_satisfied_kernel(10, false, true, 1, 1, 2))
  assert_true(required_observation_passes_kernel(true, true))
  assert_false(required_observation_passes_kernel(true, false))
  assert_false(required_observation_passes_kernel(false, true))
}

///|
test "T07 proof kernel: domain pack L3/cap/floor, x-* admissibility, Q06 packaging & MarsAudit" {
  // Q10-02, Q10-03, Q10-04: pack evidence kind admissibility
  assert_true(pack_evidence_kind_admissible(0, true, 0))
  assert_true(pack_evidence_kind_admissible(1, true, 2))
  assert_true(pack_evidence_kind_admissible(2, true, 2))
  assert_true(pack_evidence_kind_admissible(2, true, 3))
  assert_false(pack_evidence_kind_admissible(3, true, 3)) // Q10-03: NEVER L3!
  assert_false(pack_evidence_kind_admissible(2, true, 1)) // exceeds cap
  assert_false(pack_evidence_kind_admissible(1, false, 2)) // unknown backend

  // Q10-04: pack backend cap overrides
  assert_true(pack_backend_cap_override_allowed(1, 2, true)) // lower allowed
  assert_true(pack_backend_cap_override_allowed(2, 2, true)) // keep allowed
  assert_false(pack_backend_cap_override_allowed(2, 1, true)) // raise rejected!
  assert_false(pack_backend_cap_override_allowed(1, 2, false)) // unknown backend
  assert_eq(pack_effective_backend_cap(1, 2), 1)
  assert_eq(pack_effective_backend_cap(3, 1), 1)

  // Q10-05: pack gate floor <= effective backend cap
  assert_true(pack_gate_floor_admissible(1, 2, true))
  assert_true(pack_gate_floor_admissible(2, 2, true))
  assert_false(pack_gate_floor_admissible(2, 1, true)) // floor > cap rejected!
  assert_false(pack_gate_floor_admissible(1, 2, false)) // unknown backend

  // Q10-08, Q10-09, Q10-10: x-* extension field admissibility
  assert_true(ext_field_admissible(true, false, false)) // core grammar
  assert_true(ext_field_admissible(false, true, true)) // loaded pack with type+effect
  assert_false(ext_field_admissible(false, true, false)) // missing type/effect
  assert_false(ext_field_admissible(false, false, false)) // unregistered

  // Q06-01, Q06-02, Q06-06: core module placement, license & zero forbidden imports
  assert_true(core_module_imports_admissible(true, true, false, false, false, false))
  assert_false(core_module_imports_admissible(false, true, false, false, false, false))
  assert_false(core_module_imports_admissible(true, false, false, false, false, false))
  assert_false(core_module_imports_admissible(true, true, true, false, false, false))
  assert_false(core_module_imports_admissible(true, true, false, true, false, false))
  assert_false(core_module_imports_admissible(true, true, false, false, true, false))
  assert_false(core_module_imports_admissible(true, true, false, false, false, true))

  // Q06-07: single authoritative MarsAudit.lean
  assert_false(single_mars_audit_admissible(0))
  assert_true(single_mars_audit_admissible(1))
  assert_false(single_mars_audit_admissible(2))
}

///|
test "T08 proof kernel: Q14-12..15 frozen builds, Q14-19..20 TrustCatalog, Q14-21..22 case credit, Q14-28..29 Bool-lowering" {
  // Q14-12 / Q14-13: frozen build receipt & release aggregate
  assert_true(frozen_build_receipt_admissible(true, true, true, true, true, true, 1))
  assert_false(frozen_build_receipt_admissible(false, true, true, true, true, true, 1))
  assert_false(frozen_build_receipt_admissible(true, false, true, true, true, true, 1))
  assert_false(frozen_build_receipt_admissible(true, true, false, true, true, true, 1))
  assert_false(frozen_build_receipt_admissible(true, true, true, false, true, true, 1))
  assert_false(frozen_build_receipt_admissible(true, true, true, true, false, true, 1))
  assert_false(frozen_build_receipt_admissible(true, true, true, true, true, false, 1))
  assert_false(frozen_build_receipt_admissible(true, true, true, true, true, true, 2))
  assert_false(frozen_build_receipt_admissible(true, true, true, true, true, true, 6))
  assert_true(release_frozen_builds_admissible(3, 3, 0, 0))
  assert_false(release_frozen_builds_admissible(0, 0, 0, 0))
  assert_false(release_frozen_builds_admissible(3, 2, 1, 0))
  assert_false(release_frozen_builds_admissible(3, 2, 0, 1))

  // Q14-14 / Q14-15: freeze gate requires both silverfire_mt and silverfire_mt_web
  assert_true(freeze_gate_mt_prereqs_admissible(true, true, true, true))
  assert_false(freeze_gate_mt_prereqs_admissible(false, true, true, true))
  assert_false(freeze_gate_mt_prereqs_admissible(true, false, true, true))
  assert_false(freeze_gate_mt_prereqs_admissible(true, true, false, true))
  assert_false(freeze_gate_mt_prereqs_admissible(true, true, true, false))

  // Q14-19 / Q14-20: TrustCatalog digest import & inline copy rejection
  assert_true(trust_catalog_ledger_admissible(true, true, true, 0))
  assert_false(trust_catalog_ledger_admissible(false, true, true, 0))
  assert_false(trust_catalog_ledger_admissible(true, false, true, 0))
  assert_false(trust_catalog_ledger_admissible(true, true, false, 0))
  assert_false(trust_catalog_ledger_admissible(true, true, true, 1))

  // Q14-21 / Q14-22: named-case-only credit & per-row-case completeness
  assert_true(case_proof_credit_allowed(true, true, true, false))
  assert_false(case_proof_credit_allowed(false, true, true, false))
  assert_false(case_proof_credit_allowed(true, false, true, false))
  assert_false(case_proof_credit_allowed(true, true, false, false))
  assert_false(case_proof_credit_allowed(true, true, true, true))
  assert_true(row_case_coverage_complete(3, 3, 0))
  assert_false(row_case_coverage_complete(0, 0, 0))
  assert_false(row_case_coverage_complete(3, 2, 0))
  assert_false(row_case_coverage_complete(3, 3, 1))

  // Q14-28 / Q14-29: Bool-lowering maps strictly to tool-error (9)
  assert_eq(classify_bool_lowering_verdict_code(true, false, 0), 9)
  assert_eq(classify_bool_lowering_verdict_code(true, false, 1), 9)
  assert_eq(classify_bool_lowering_verdict_code(true, false, 2), 9)
  assert_eq(classify_bool_lowering_verdict_code(true, false, 6), 9)
  assert_eq(classify_bool_lowering_verdict_code(false, true, 1), 9)
  assert_eq(classify_bool_lowering_verdict_code(false, false, 0), 0)
  assert_eq(classify_bool_lowering_verdict_code(false, false, 5), 5)
  assert_true(bool_lowering_containment_admissible(true, true, 9))
  assert_false(bool_lowering_containment_admissible(true, true, 0))
  assert_false(bool_lowering_containment_admissible(true, true, 1))
  assert_false(bool_lowering_containment_admissible(true, true, 6))
  assert_false(bool_lowering_containment_admissible(true, false, 9))
}

///|
test "T10 proof kernel: Q12-01 FFI declaration binding, Q12-02 same-tree EasyCrypt discharge, Q12-03 5-field contract match" {
  // Q12-01: MoonBit FFI declaration binding admissibility
  assert_true(ffi_boundary_decl_admissible(true, true, true, true, true))
  assert_false(ffi_boundary_decl_admissible(false, true, true, true, true))
  assert_false(ffi_boundary_decl_admissible(true, false, true, true, true))
  assert_false(ffi_boundary_decl_admissible(true, true, false, true, true))
  assert_false(ffi_boundary_decl_admissible(true, true, true, false, true))
  assert_false(ffi_boundary_decl_admissible(true, true, true, true, false))

  // Q12-03: All 5 contract dimensions (ABI, representation, alias, memory, result)
  assert_true(ffi_contract_fields_match(true, true, true, true, true))
  assert_false(ffi_contract_fields_match(false, true, true, true, true))
  assert_false(ffi_contract_fields_match(true, false, true, true, true))
  assert_false(ffi_contract_fields_match(true, true, false, true, true))
  assert_false(ffi_contract_fields_match(true, true, true, false, true))
  assert_false(ffi_contract_fields_match(true, true, true, true, false))

  // Q12-02 & Q12-03: Same-tree clean EasyCrypt proved discharge
  assert_true(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 0, true, true, true, true, true, true,
    ),
  )
  // Envelope/digest invalid
  assert_false(
    foreign_contract_discharge_admissible(
      false, true, 0, true, 0, true, true, true, true, true, true,
    ),
  )
  // Non-EasyCrypt backend
  assert_false(
    foreign_contract_discharge_admissible(
      true, false, 0, true, 0, true, true, true, true, true, true,
    ),
  )
  // Non-proved verdicts (1=passed, 2=failed, 6=unknown, 9=tool-error)
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 1, true, 0, true, true, true, true, true, true,
    ),
  )
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 2, true, 0, true, true, true, true, true, true,
    ),
  )
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 6, true, 0, true, true, true, true, true, true,
    ),
  )
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 9, true, 0, true, true, true, true, true, true,
    ),
  )
  // Other-tree / stale receipt
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, false, 0, true, true, true, true, true, true,
    ),
  )
  // Dirty tree
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 1, true, true, true, true, true, true,
    ),
  )
  // Toolchain or jasminc 2026.09.1 binary pin mismatch
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 0, false, true, true, true, true, true,
    ),
  )
  // Individual Q12-03 mismatches (ABI, representation, alias, memory, result)
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 0, true, false, true, true, true, true,
    ),
  )
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 0, true, true, false, true, true, true,
    ),
  )
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 0, true, true, true, false, true, true,
    ),
  )
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 0, true, true, true, true, false, true,
    ),
  )
  assert_false(
    foreign_contract_discharge_admissible(
      true, true, 0, true, 0, true, true, true, true, true, false,
    ),
  )

  // Post-discharge status transition & L2 level cap
  assert_eq(foreign_contract_next_status_code(true), 1)
  assert_eq(foreign_contract_next_status_code(false), 0)
  assert_eq(foreign_contract_discharged_level_rank(true), 2)
  assert_eq(foreign_contract_discharged_level_rank(false), 0)

  // W2-04: Exact L2 claimed level + independent tree, source, theorem, metadata identity
  assert_true(
    foreign_contract_identity_admissible(true, 2, true, true, true, true),
  )
  assert_false(
    foreign_contract_identity_admissible(true, 0, true, true, true, true),
  )
  assert_false(
    foreign_contract_identity_admissible(true, 1, true, true, true, true),
  )
  assert_false(
    foreign_contract_identity_admissible(true, 3, true, true, true, true),
  )
  assert_false(
    foreign_contract_identity_admissible(false, 2, true, true, true, true),
  )
  assert_false(
    foreign_contract_identity_admissible(true, 2, false, true, true, true),
  )
  assert_false(
    foreign_contract_identity_admissible(true, 2, true, false, true, true),
  )
  assert_false(
    foreign_contract_identity_admissible(true, 2, true, true, false, true),
  )
  assert_false(
    foreign_contract_identity_admissible(true, 2, true, true, true, false),
  )

  // W2-05: Reject zero declarations / zero bindings & require linked decl + artifact
  assert_true(ffi_source_report_admissible(1, 1, 0))
  assert_false(ffi_source_report_admissible(0, 0, 0))
  assert_false(ffi_source_report_admissible(1, 0, 0))
  assert_false(ffi_source_report_admissible(2, 1, 1))
  assert_true(
    foreign_linked_symbol_binding_admissible(
      true, true, true, true, true, true, true,
    ),
  )
  assert_false(
    foreign_linked_symbol_binding_admissible(
      false, true, true, true, true, true, true,
    ),
  )
  assert_false(
    foreign_linked_symbol_binding_admissible(
      true, false, true, true, true, true, true,
    ),
  )
  assert_false(
    foreign_linked_symbol_binding_admissible(
      true, true, true, true, false, true, true,
    ),
  )
  assert_false(
    foreign_linked_symbol_binding_admissible(
      true, true, true, true, true, false, true,
    ),
  )

  // W2-10: Strict moon build + pinned binary + canonical distinct MT bindings
  assert_true(
    frozen_build_strict_admissible(
      true, true, true, true, true, true, true, true, true, 1,
    ),
  )
  assert_false(
    frozen_build_strict_admissible(
      false, true, true, true, true, true, true, true, true, 1,
    ),
  )
  assert_false(
    frozen_build_strict_admissible(
      true, false, true, true, true, true, true, true, true, 1,
    ),
  )
  assert_false(
    frozen_build_strict_admissible(
      true, true, false, true, true, true, true, true, true, 1,
    ),
  )
  assert_true(
    freeze_gate_mt_distinct_admissible(true, true, true, true, true, true),
  )
  assert_false(
    freeze_gate_mt_distinct_admissible(true, true, true, true, false, true),
  )
  assert_false(
    freeze_gate_mt_distinct_admissible(true, true, true, true, true, false),
  )

  // W2-11: Exact (row, proof_target, case) binding without name borrowing
  assert_true(case_proof_binding_admissible(true, true, true, true, true))
  assert_false(case_proof_binding_admissible(false, true, true, true, true))
  assert_false(case_proof_binding_admissible(true, false, true, true, true))
  assert_false(case_proof_binding_admissible(true, true, false, true, true))
  assert_false(case_proof_binding_admissible(true, true, true, false, true))
  assert_false(case_proof_binding_admissible(true, true, true, true, false))

  // W2-12: TrustCatalog enforcement always required on Silverfire obligation ledgers
  assert_true(trust_catalog_enforcement_required(true, false, false))
  assert_true(trust_catalog_enforcement_required(true, false, true))
  assert_true(trust_catalog_enforcement_required(true, true, false))
  assert_true(trust_catalog_enforcement_required(false, true, false))
  assert_false(trust_catalog_enforcement_required(false, false, false))
  assert_false(trust_catalog_enforcement_required(false, true, true))
}

///|
test "Q07-01..Q07-09 kernel: positive witnesses and single-drop negative controls" {
  assert_true(q07_control_plane_moonbit_only_admissible(7, 7, 7, 0))
  assert_false(q07_control_plane_moonbit_only_admissible(0, 0, 0, 0))
  assert_false(q07_control_plane_moonbit_only_admissible(7, 7, 7, 1))

  assert_true(q07_language_adapter_boundary_admissible(true, true, 0))
  assert_false(q07_language_adapter_boundary_admissible(false, true, 0))
  assert_false(q07_language_adapter_boundary_admissible(true, true, 1))

  assert_true(q07_release_adapters_admissible(true, true, true, true))
  assert_false(q07_release_adapters_admissible(false, true, true, true))
  assert_false(q07_release_adapters_admissible(true, true, false, true))

  assert_true(q07_whyml_format_rejected(true, false))
  assert_false(q07_whyml_format_rejected(true, true))
  assert_true(q07_contract_row_ir_admissible(true, false, true, true, true))
  assert_false(q07_contract_row_ir_admissible(true, true, true, true, true))
  assert_false(q07_contract_row_ir_admissible(true, false, false, true, true))
  assert_false(q07_contract_row_ir_admissible(true, false, true, false, true))
  assert_false(q07_contract_row_ir_admissible(true, false, true, true, false))

  assert_true(
    q07_prover_goal_projection_admissible(true, true, true, true, 1, 1, 1, 1, false),
  )
  assert_false(
    q07_prover_goal_projection_admissible(true, true, false, true, 1, 1, 1, 1, false),
  )
  assert_false(
    q07_prover_goal_projection_admissible(true, true, true, true, 1, 0, 1, 1, false),
  )
  assert_false(
    q07_prover_goal_projection_admissible(true, true, true, true, 1, 1, 1, 1, true),
  )

  assert_true(
    q07_definition_translation_admissible(
      true, true, true, true, true, true, true, true, 1, 1, 1, 1, true, true,
    ),
  )
  assert_false(
    q07_definition_translation_admissible(
      false, true, true, true, true, true, true, true, 1, 1, 1, 1, true, true,
    ),
  )
  assert_false(
    q07_definition_translation_admissible(
      true, true, true, true, true, false, true, true, 1, 1, 1, 1, true, true,
    ),
  )

  assert_true(
    q07_caller_interface_binding_admissible(
      true, true, false, true, true, true, false,
    ),
  )
  assert_false(
    q07_caller_interface_binding_admissible(
      true, false, true, true, true, true, false,
    ),
  )
  assert_false(
    q07_caller_interface_binding_admissible(
      true, true, false, false, true, true, false,
    ),
  )
  assert_false(
    q07_caller_interface_binding_admissible(
      true, true, false, true, false, true, false,
    ),
  )
  assert_false(
    q07_caller_interface_binding_admissible(
      true, true, false, true, true, true, true,
    ),
  )
  assert_true(q07_caller_binding_aggregate_admissible(true, 0, 0))
  assert_false(q07_caller_binding_aggregate_admissible(true, 1, 0))
  assert_false(q07_caller_binding_aggregate_admissible(true, 0, 1))
}

///|
test "q11 kernel: propositional witnesses, E4/E5 release linker, digest gate, module isolation, CI suites, soundness blocker" {
  // Q11-01..04 witness requirement & exemptions
  assert_true(q11_witness_required_for_item(0, false))
  assert_true(q11_witness_required_for_item(1, false))
  assert_true(q11_witness_required_for_item(2, false))
  assert_false(q11_witness_required_for_item(3, false))
  assert_false(q11_witness_required_for_item(4, false))
  // Misclassified program-value prop cannot bypass exemption
  assert_true(q11_witness_required_for_item(3, true))
  assert_true(q11_witness_required_for_item(4, true))
  // Q11-05 provenance
  assert_true(q11_witness_provenance_valid(0))
  assert_true(q11_witness_provenance_valid(1))
  assert_false(q11_witness_provenance_valid(-1))
  assert_false(q11_witness_provenance_valid(2))
  // Q11-01..05 item admission
  assert_true(
    q11_witness_item_admissible(
      0, false, true, true, true, 0, true, true, true, true, true,
    ),
  )
  assert_false(
    q11_witness_item_admissible(
      0, false, true, true, true, 0, true, true, true, false, true,
    ),
  )
  assert_false(
    q11_witness_item_admissible(
      0, false, true, true, true, 0, true, true, true, true, false,
    ),
  )
  assert_false(
    q11_witness_item_admissible(
      0, false, false, false, false, -1, false, false, false, false, false,
    ),
  )
  assert_true(
    q11_witness_item_admissible(
      3, false, false, false, false, -1, false, false, false, false, false,
    ),
  )
  assert_false(
    q11_witness_item_admissible(
      3, true, false, false, false, -1, false, false, false, false, false,
    ),
  )
  // Q11-01: witness never raises assumption above L0
  assert_eq(q11_assumed_prop_effective_level_rank(true), 0)
  assert_eq(q11_assumed_prop_effective_level_rank(false), 0)
  // Q11-06: joint GIVEN witness
  assert_true(
    q11_joint_given_witness_admissible(
      0, false, false, false, false, -1, false, false, false,
    ),
  )
  assert_true(
    q11_joint_given_witness_admissible(
      2, true, true, true, true, 1, true, true, true,
    ),
  )
  assert_false(
    q11_joint_given_witness_admissible(
      2, true, false, true, true, 1, true, true, true,
    ),
  )
  assert_false(
    q11_joint_given_witness_admissible(
      2, true, true, true, true, 1, true, true, false,
    ),
  )
  // Q11-09..12 E4/E5 release verdict precedence
  // Failed GIVEN + owed obligation -> failed (2), NOT unknown (6)
  assert_eq(q11_release_verdict_code(false, true, false, true, true, true, true), 2)
  // All undischarged USES ANY failed -> failed (2)
  assert_eq(q11_release_verdict_code(false, false, true, true, false, true, true), 2)
  // Unsatisfied release obligation without failure -> unknown (6)
  assert_eq(q11_release_verdict_code(false, false, false, true, false, true, true), 6)
  // Unlisted owed GIVEN without failure -> unknown (6)
  assert_eq(q11_release_verdict_code(false, false, false, false, true, true, true), 6)
  // Authorized listed assumption & all satisfied -> passed (1)
  assert_eq(q11_release_verdict_code(false, false, false, false, false, true, true), 1)
  // Empty/changed contract digest or open backend soundness fault -> failed (2)
  assert_eq(q11_release_verdict_code(false, false, false, false, false, false, true), 2)
  assert_eq(q11_release_verdict_code(false, false, false, false, false, true, false), 2)
  // Q11-15 & Q11-16
  assert_eq(q11_path_weakest_level_rank(3, 2), 2)
  assert_eq(q11_caller_level_across_foreign_contract(3, true, 2), 3)
  // Q11-17 & Q11-18
  assert_true(q11_contract_digest_gate_admissible(2, true, 0, 0, 0))
  assert_false(q11_contract_digest_gate_admissible(0, true, 0, 0, 0))
  assert_false(q11_contract_digest_gate_admissible(2, true, 1, 0, 0))
  // Q11-23
  assert_true(q11_statement_module_imports_admissible(true, 0))
  assert_false(q11_statement_module_imports_admissible(true, 1))
  assert_true(q11_statement_module_imports_admissible(false, 3))
  // Q11-19..22 & Q11-25
  assert_true(q11_ci_planted_fault_matrix_admissible(13, 0, 0))
  assert_false(q11_ci_planted_fault_matrix_admissible(13, 1, 0))
  assert_false(q11_ci_planted_fault_matrix_admissible(13, 0, 1))
  assert_true(q11_ci_forged_honest_admissible(5, 5, 0, 0))
  assert_false(q11_ci_forged_honest_admissible(5, 5, 0, 1))
  assert_true(q11_ci_cached_vs_fresh_admissible(3, 0))
  assert_false(q11_ci_cached_vs_fresh_admissible(3, 1))
  assert_true(q11_release_soundness_gate_admissible(true, 0))
  assert_false(q11_release_soundness_gate_admissible(true, 1))
}
