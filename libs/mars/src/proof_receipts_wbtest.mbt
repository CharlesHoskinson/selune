///|
/// Whitebox tests for strict `ProofReceipt` (`SCR-010`) and `ReleaseProvenance`
/// (`SCR-023`) validators, including SOL-V030-02 exact contract identity,
/// prover-summary vs goal-record count consistency, split-VC subgoal coverage,
/// expected goal IDs, required dependencies/imported contracts, and
/// independently pinned dependency policy enforcement, plus all four SCR-010
/// negative controls.

let sha_default_prelude : String = "2c17e3da5a0cb51e94246d646c610a5ae92ec2ccf8eaa16f3930c5c718dd7620"
let sha_machine_prelude : String = "98d786c01f87a8eb14333f6a08128520a25a7c0b877d74490ee923e616177bea"
let sha_pkg_cfg : String = "1111111111111111111111111111111111111111111111111111111111111111"
let sha_dep_cfg : String = "2222222222222222222222222222222222222222222222222222222222222222"
let sha_leaf_cfg : String = "2323232323232323232323232323232323232323232323232323232323232323"
let sha_whyml : String = "96f474fef9787d7dc08b4488c6110741f885ec27056512dff4a3bd9e806f551b"
let sha_dep_whyml : String = "3333333333333333333333333333333333333333333333333333333333333333"
let sha_leaf_whyml : String = "3434343434343434343434343434343434343434343434343434343434343434"
let sha_cand : String = "4444444444444444444444444444444444444444444444444444444444444444"
let sha_contract_adc : String = "5555555555555555555555555555555555555555555555555555555555555555"
let sha_contract_adc_other : String = "5656565656565656565656565656565656565656565656565656565656565656"
let sha_contract_gas : String = "6666666666666666666666666666666666666666666666666666666666666666"
let sha_contract_fence : String = "7777777777777777777777777777777777777777777777777777777777777777"
let sha_contract_leaf : String = "8888888888888888888888888888888888888888888888888888888888888888"

///|
fn has_proof_rej(
  res : ProofValidationResult,
  code : ProofRejectionCode,
) -> Bool {
  for r in res.rejections {
    if r.code == code {
      return true
    }
  }
  false
}

///|
fn has_rel_rej(
  res : ReleaseValidationResult,
  code : ReleaseRejectionCode,
) -> Bool {
  for r in res.rejections {
    if r.code == code {
      return true
    }
  }
  false
}

///|
fn make_valid_dep_receipt() -> ProofReceipt {
  {
    package_name: "acme/limb_math",
    package_config_digest: sha_dep_cfg,
    target: Native,
    prelude: MachineInt,
    prelude_digest: sha_machine_prelude,
    toolchain_version: "moonc v1.0.0-rc1+3c0520448",
    core_library_version: "1.0.0-rc1+3c0520448",
    why3_driver_version: "why3 1.7.2",
    solver_version: "z3 5.3.3; cvc5 1.4.2",
    whyml_digest: sha_dep_whyml,
    candidate_digest: sha_cand,
    summary: { valid: 1, failed: 0 },
    dependencies: [],
    imported_contracts: [],
    goals: [
      {
        symbol: "widening_adc_limb26",
        goal_id: "widening_adc_limb26'vc",
        source_span: "limb_math.mbt:10:1-30:1",
        contract_digest: sha_contract_adc,
        verdict: Proved,
        assumptions: [],
      },
    ],
    parent_leaf_sets: [
      {
        parent_goal_id: "widening_adc_limb26'vc",
        leaf_count: 1,
        leaf_ids: ["widening_adc_limb26'vc"],
      },
    ],
  }
}

///|
fn make_valid_dep_policy() -> ProofGatePolicy {
  {
    required_prelude: MachineInt,
    expected_prelude_digest: sha_machine_prelude,
    known_unbounded_prelude_digest: sha_default_prelude,
    expected_package_config_digest: sha_dep_cfg,
    expected_candidate_digest: sha_cand,
    expected_whyml_digest: sha_dep_whyml,
    expected_target: Native,
    expected_toolchain_version: "moonc v1.0.0-rc1+3c0520448",
    expected_core_library_version: "1.0.0-rc1+3c0520448",
    expected_why3_driver_version: "why3 1.7.2",
    expected_solver_version: "z3 5.3.3; cvc5 1.4.2",
    required_symbols: ["widening_adc_limb26"],
    expected_goal_ids: ["widening_adc_limb26'vc"],
    expected_contract_digests: [
      { symbol: "widening_adc_limb26", contract_digest: sha_contract_adc },
    ],
    required_dependencies: [],
    required_imported_contracts: [],
    allow_assumptions: false,
    require_transitive_closure: true,
  }
}

///|
fn make_valid_policy(
  required_prelude : ProofPrelude,
  expected_prelude_digest : String,
  required_symbols : Array[String],
  expected_goal_ids : Array[String],
) -> ProofGatePolicy {
  {
    required_prelude,
    expected_prelude_digest,
    known_unbounded_prelude_digest: sha_default_prelude,
    expected_package_config_digest: sha_pkg_cfg,
    expected_candidate_digest: sha_cand,
    expected_whyml_digest: sha_whyml,
    expected_target: Native,
    expected_toolchain_version: "moonc v1.0.0-rc1+3c0520448",
    expected_core_library_version: "1.0.0-rc1+3c0520448",
    expected_why3_driver_version: "why3 1.7.2",
    expected_solver_version: "z3 5.3.3; cvc5 1.4.2",
    required_symbols,
    expected_goal_ids,
    expected_contract_digests: [],
    required_dependencies: [],
    required_imported_contracts: [],
    allow_assumptions: false,
    require_transitive_closure: true,
  }
}

///|
fn make_valid_caller_receipt(dep : ProofReceipt) -> ProofReceipt {
  {
    package_name: "acme/crypto_kernels",
    package_config_digest: sha_pkg_cfg,
    target: Native,
    prelude: MachineInt,
    prelude_digest: sha_machine_prelude,
    toolchain_version: "moonc v1.0.0-rc1+3c0520448",
    core_library_version: "1.0.0-rc1+3c0520448",
    why3_driver_version: "why3 1.7.2",
    solver_version: "z3 5.3.3; cvc5 1.4.2",
    whyml_digest: sha_whyml,
    candidate_digest: sha_cand,
    summary: { valid: 2, failed: 0 },
    dependencies: [dep.package_name],
    imported_contracts: [
      {
        package_name: dep.package_name,
        symbol: "widening_adc_limb26",
        contract_digest: sha_contract_adc,
        receipt_digest: dep.canonical_digest(),
        expected_goal_ids: ["widening_adc_limb26'vc"],
      },
    ],
    goals: [
      {
        symbol: "charge_gas_exact",
        goal_id: "charge_gas_exact'vc",
        source_span: "kernels.mbt:100:1-125:1",
        contract_digest: sha_contract_gas,
        verdict: Proved,
        assumptions: [],
      },
      {
        symbol: "advance_ticket_fence",
        goal_id: "advance_ticket_fence'vc",
        source_span: "kernels.mbt:200:1-225:1",
        contract_digest: sha_contract_fence,
        verdict: Proved,
        assumptions: [],
      },
    ],
    parent_leaf_sets: [
      {
        parent_goal_id: "charge_gas_exact'vc",
        leaf_count: 1,
        leaf_ids: ["charge_gas_exact'vc"],
      },
      {
        parent_goal_id: "advance_ticket_fence'vc",
        leaf_count: 1,
        leaf_ids: ["advance_ticket_fence'vc"],
      },
    ],
  }
}

///|
test "positive_strict_machine_int_receipt_and_independently_pinned_deps_pass" {
  let dep = make_valid_dep_receipt()
  let dep_policy = make_valid_dep_policy()
  let caller = make_valid_caller_receipt(dep)
  let base_pol = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )
  let policy : ProofGatePolicy = {
    ..base_pol,
    expected_contract_digests: [
      { symbol: "charge_gas_exact", contract_digest: sha_contract_gas },
      { symbol: "advance_ticket_fence", contract_digest: sha_contract_fence },
    ],
    required_dependencies: [dep.package_name],
    required_imported_contracts: [
      {
        package_name: dep.package_name,
        symbol: "widening_adc_limb26",
        contract_digest: sha_contract_adc,
        expected_goal_ids: ["widening_adc_limb26'vc"],
      },
    ],
  }
  let res = validate_proof_receipt_with_deps(
    caller,
    policy,
    [dep],
    [(dep.package_name, dep_policy)],
  )
  assert_true(res.ok)
  assert_eq(res.proved_goal_count, 2)
  assert_eq(res.rejections.length(), 0)
  assert_true(caller.is_strictly_proved(policy))
  assert_true(
    check_receipt_reuse_allowed(
      caller, sha_whyml, sha_cand, sha_machine_prelude, sha_pkg_cfg,
    ),
  )
}

///|
test "sol_v030_02_reject_summary_count_mismatch_cut_split_leaves_and_extra_bogus_goal" {
  let dep = make_valid_dep_receipt()
  let base = make_valid_caller_receipt(dep)
  let root_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )

  // Summary claims 63 valid conditions while receipt only lists 2 goal records -> REJECTED!
  let mismatched : ProofReceipt = { ..base, summary: { valid: 63, failed: 0 } }
  let res_mis = validate_proof_receipt(mismatched, root_policy)
  assert_false(res_mis.ok)
  assert_true(has_proof_rej(res_mis, GoalSummaryCountMismatch))
  assert_false(
    check_receipt_reuse_allowed(
      mismatched, sha_whyml, sha_cand, sha_machine_prelude, sha_pkg_cfg,
    ),
  )

  // Split leaf policy pins ALL 3 exact leaf goal IDs -> PASS
  let split_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    [
      "charge_gas_exact'vc.0.0", "charge_gas_exact'vc.0.1", "advance_ticket_fence'vc",
    ],
  )
  let split_ok : ProofReceipt = {
    ..base,
    summary: { valid: 3, failed: 0 },
    goals: [
      {
        symbol: "charge_gas_exact",
        goal_id: "charge_gas_exact'vc.0.0",
        source_span: "kernels.mbt:100:1-125:1",
        contract_digest: sha_contract_gas,
        verdict: Proved,
        assumptions: [],
      },
      {
        symbol: "charge_gas_exact",
        goal_id: "charge_gas_exact'vc.0.1",
        source_span: "kernels.mbt:100:1-125:1",
        contract_digest: sha_contract_gas,
        verdict: Proved,
        assumptions: [],
      },
      {
        symbol: "advance_ticket_fence",
        goal_id: "advance_ticket_fence'vc",
        source_span: "kernels.mbt:200:1-225:1",
        contract_digest: sha_contract_fence,
        verdict: Proved,
        assumptions: [],
      },
    ],
    parent_leaf_sets: [
      {
        parent_goal_id: "charge_gas_exact'vc",
        leaf_count: 2,
        leaf_ids: ["charge_gas_exact'vc.0.0", "charge_gas_exact'vc.0.1"],
      },
      {
        parent_goal_id: "advance_ticket_fence'vc",
        leaf_count: 1,
        leaf_ids: ["advance_ticket_fence'vc"],
      },
    ],
  }
  let res_split = validate_proof_receipt(split_ok, split_policy)
  assert_true(res_split.ok)
  assert_eq(res_split.proved_goal_count, 3)

  // Parent-goal comparison (R9-03): a root-only policy accepts the same
  // parents proved as split leaves, because splitting is not stable
  // between prover runs. Exact leaf matching is superseded.
  let res_no_prefix = validate_proof_receipt(split_ok, root_policy)
  assert_true(res_no_prefix.ok)

  // Cut-receipt negative control: drop split leaf `.0.1` and adjust summary.valid=2 -> REJECTED!
  let cut_rec : ProofReceipt = {
    ..split_ok,
    summary: { valid: 2, failed: 0 },
    goals: [split_ok.goals[0], split_ok.goals[2]],
  }
  let res_cut = validate_proof_receipt(cut_rec, split_policy)
  assert_false(res_cut.ok)
  assert_true(has_proof_rej(res_cut, MissingExpectedGoalId))

  // Padded-receipt negative control: append `bogus'vc` and adjust summary.valid=4 -> REJECTED!
  let padded_goals = split_ok.goals.copy()
  padded_goals.push({
    symbol: "bogus",
    goal_id: "bogus'vc",
    source_span: "kernels.mbt:1:1-2:1",
    contract_digest: sha_contract_gas,
    verdict: Proved,
    assumptions: [],
  })
  let padded_rec : ProofReceipt = {
    ..split_ok,
    summary: { valid: 4, failed: 0 },
    goals: padded_goals,
  }
  let res_pad = validate_proof_receipt(padded_rec, split_policy)
  assert_false(res_pad.ok)
  assert_true(has_proof_rej(res_pad, UnexpectedGoalInReceipt))

  // One split subgoal timed out -> REJECTED with NonProvedVerdict + MissingExpectedGoalId
  let split_bad : ProofReceipt = {
    ..split_ok,
    summary: { valid: 2, failed: 1 },
    goals: [
      split_ok.goals[0],
      { ..split_ok.goals[1], verdict: Timeout },
      split_ok.goals[2],
    ],
  }
  let res_split_bad = validate_proof_receipt(split_bad, split_policy)
  assert_false(res_split_bad.ok)
  assert_true(has_proof_rej(res_split_bad, NonProvedVerdict))
  assert_true(has_proof_rej(res_split_bad, MissingExpectedGoalId))
}

///|
test "r9_03_parent_goal_comparison_is_deterministic_and_fail_closed" {
  let dep = make_valid_dep_receipt()
  let base = make_valid_caller_receipt(dep)
  let root_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )
  let split_goals : Array[GoalVerdictRecord] = [
    {
      symbol: "charge_gas_exact",
      goal_id: "charge_gas_exact'vc.0.0",
      source_span: "kernels.mbt:100:1-125:1",
      contract_digest: sha_contract_gas,
      verdict: Proved,
      assumptions: [],
    },
    {
      symbol: "charge_gas_exact",
      goal_id: "charge_gas_exact'vc.0.1",
      source_span: "kernels.mbt:100:1-125:1",
      contract_digest: sha_contract_gas,
      verdict: Proved,
      assumptions: [],
    },
    {
      symbol: "advance_ticket_fence",
      goal_id: "advance_ticket_fence'vc",
      source_span: "kernels.mbt:200:1-225:1",
      contract_digest: sha_contract_fence,
      verdict: Proved,
      assumptions: [],
    },
  ]
  let split_rec : ProofReceipt = {
    ..base,
    summary: { valid: 3, failed: 0 },
    goals: split_goals,
    parent_leaf_sets: derive_parent_leaf_sets(split_goals),
  }
  // Split receipt against root policy and root receipt against split
  // policy both pass: the split shape is not part of the verdict.
  assert_true(validate_proof_receipt(split_rec, root_policy).ok)
  let split_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    [
      "charge_gas_exact'vc.0.0", "charge_gas_exact'vc.0.1",
      "advance_ticket_fence'vc",
    ],
  )
  assert_true(validate_proof_receipt(base, split_policy).ok)
  // One split leaf timed out: rejected, never upgraded.
  let bad_goals = split_goals.copy()
  bad_goals[1] = { ..bad_goals[1], verdict: Timeout }
  let bad_rec : ProofReceipt = {
    ..split_rec,
    summary: { valid: 2, failed: 1 },
    goals: bad_goals,
  }
  let bad_res = validate_proof_receipt(bad_rec, split_policy)
  assert_false(bad_res.ok)
  assert_true(has_proof_rej(bad_res, NonProvedVerdict))
  // One split leaf missing while both sides split: rejected.
  let cut_rec : ProofReceipt = {
    ..split_rec,
    summary: { valid: 2, failed: 0 },
    goals: [split_goals[0], split_goals[2]],
  }
  assert_false(validate_proof_receipt(cut_rec, split_policy).ok)
  assert_true(
    has_proof_rej(validate_proof_receipt(cut_rec, split_policy), MissingExpectedGoalId),
  )
  // Auditor case (R9-03 second part): the same cut receipt against an
  // unsplit (root) policy is rejected structurally, because the recorded
  // leaf set still lists both leaves while the goals list only one.
  let cut_root_res = validate_proof_receipt(cut_rec, root_policy)
  assert_false(cut_root_res.ok)
  assert_true(has_proof_rej(cut_root_res, IncompleteLeafSet))
  // Non-contiguous recorded leaves (0 and 2, recorded n=2) are rejected.
  let gap_goals : Array[GoalVerdictRecord] = [
    split_goals[0],
    {
      symbol: "charge_gas_exact",
      goal_id: "charge_gas_exact'vc.0.2",
      source_span: "kernels.mbt:100:1-125:1",
      contract_digest: sha_contract_gas,
      verdict: Proved,
      assumptions: [],
    },
    split_goals[2],
  ]
  let gap_rec : ProofReceipt = {
    ..split_rec,
    summary: { valid: 3, failed: 0 },
    goals: gap_goals,
    parent_leaf_sets: derive_parent_leaf_sets(gap_goals),
  }
  let gap_res = validate_proof_receipt(gap_rec, root_policy)
  assert_false(gap_res.ok)
  assert_true(has_proof_rej(gap_res, IncompleteLeafSet))
  // A recorded leaf_count that disagrees with its leaf ids is rejected.
  let miscount_rec : ProofReceipt = {
    ..split_rec,
    parent_leaf_sets: [
      {
        parent_goal_id: "charge_gas_exact'vc",
        leaf_count: 3,
        leaf_ids: ["charge_gas_exact'vc.0.0", "charge_gas_exact'vc.0.1"],
      },
      {
        parent_goal_id: "advance_ticket_fence'vc",
        leaf_count: 1,
        leaf_ids: ["advance_ticket_fence'vc"],
      },
    ],
  }
  assert_false(validate_proof_receipt(miscount_rec, root_policy).ok)
  assert_true(
    has_proof_rej(
      validate_proof_receipt(miscount_rec, root_policy),
      IncompleteLeafSet,
    ),
  )
  // A different parent goal set is rejected in both directions.
  let other_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "other_parent'vc"],
  )
  assert_false(validate_proof_receipt(split_rec, other_policy).ok)
  assert_true(
    has_proof_rej(
      validate_proof_receipt(split_rec, other_policy),
      MissingExpectedGoalId,
    ),
  )
  assert_true(
    has_proof_rej(
      validate_proof_receipt(split_rec, other_policy),
      UnexpectedGoalInReceipt,
    ),
  )
}

///|
test "sol_v030_02_reject_same_name_symbol_different_contract_digest" {
  // Dependency proves same symbol name (`widening_adc_limb26`) and same goal_id,
  // but with a DIFFERENT normalized `contract_digest` than what the caller imported.
  let dep_base = make_valid_dep_receipt()
  let dep_diff_contract : ProofReceipt = {
    ..dep_base,
    goals: [
      {
        symbol: "widening_adc_limb26",
        goal_id: "widening_adc_limb26'vc",
        source_span: "limb_math.mbt:10:1-30:1",
        contract_digest: sha_contract_adc_other,
        verdict: Proved,
        assumptions: [],
      },
    ],
  }
  let dep_policy : ProofGatePolicy = {
    ..make_valid_dep_policy(),
    expected_contract_digests: [
      { symbol: "widening_adc_limb26", contract_digest: sha_contract_adc_other },
    ],
  }
  // Caller imports `sha_contract_adc` while dependency proved `sha_contract_adc_other`
  let caller = make_valid_caller_receipt(dep_diff_contract)
  let policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )
  let res = validate_proof_receipt_with_deps(
    caller,
    policy,
    [dep_diff_contract],
    [(dep_diff_contract.package_name, dep_policy)],
  )
  assert_false(res.ok)
  assert_true(has_proof_rej(res, ImportedContractMismatch))
  assert_true(has_proof_rej(res, ContractDigestMismatch))
  assert_true(has_proof_rej(res, DependencyContractNotDischarged))
}

///|
test "sol_v030_02_reject_missing_or_empty_expected_goal_ids_and_missing_dep_policy" {
  let dep = make_valid_dep_receipt()
  let dep_policy = make_valid_dep_policy()
  let caller = make_valid_caller_receipt(dep)
  let policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )

  // (a) Dependency receipt WITHOUT an independently pinned dependency policy -> STRICT REJECTION
  let no_dep_pol = validate_proof_receipt_with_deps(caller, policy, [dep], [])
  assert_false(no_dep_pol.ok)
  assert_true(has_proof_rej(no_dep_pol, MissingDependencyPolicy))

  // (b) Dependency policy with unpinned (empty) expected_whyml_digest -> STRICT REJECTION
  let unpinned_dep_pol : ProofGatePolicy = {
    ..dep_policy,
    expected_whyml_digest: "",
  }
  let res_unpinned = validate_proof_receipt_with_deps(
    caller,
    policy,
    [dep],
    [(dep.package_name, unpinned_dep_pol)],
  )
  assert_false(res_unpinned.ok)
  assert_true(has_proof_rej(res_unpinned, MissingOrStaleWhy3Digest))

  // (c) Missing expected goal ID in ImportedContractRef -> STRICT REJECTION
  let caller_missing_imp_gid : ProofReceipt = {
    ..caller,
    imported_contracts: [
      {
        package_name: dep.package_name,
        symbol: "widening_adc_limb26",
        contract_digest: sha_contract_adc,
        receipt_digest: dep.canonical_digest(),
        expected_goal_ids: [
          "widening_adc_limb26'vc", "widening_adc_limb26'vc_overflow",
        ],
      },
    ],
  }
  let res_miss_imp = validate_proof_receipt_with_deps(
    caller_missing_imp_gid,
    policy,
    [dep],
    [(dep.package_name, dep_policy)],
  )
  assert_false(res_miss_imp.ok)
  assert_true(has_proof_rej(res_miss_imp, MissingExpectedGoalId))
  assert_true(has_proof_rej(res_miss_imp, DependencyContractNotDischarged))

  // (d) Empty expected_goal_ids in ImportedContractRef -> STRICT REJECTION
  let caller_empty_imp_gids : ProofReceipt = {
    ..caller,
    imported_contracts: [
      {
        package_name: dep.package_name,
        symbol: "widening_adc_limb26",
        contract_digest: sha_contract_adc,
        receipt_digest: dep.canonical_digest(),
        expected_goal_ids: [],
      },
    ],
  }
  let res_empty_imp = validate_proof_receipt_with_deps(
    caller_empty_imp_gids,
    policy,
    [dep],
    [(dep.package_name, dep_policy)],
  )
  assert_false(res_empty_imp.ok)
  assert_true(has_proof_rej(res_empty_imp, MissingExpectedGoalId))

  // (e) Missing expected goal ID in top-level ProofGatePolicy -> STRICT REJECTION
  let stricter_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    [
      "charge_gas_exact'vc", "advance_ticket_fence'vc", "admit_gas_step'vc",
    ],
  )
  let res_miss_top = validate_proof_receipt(caller, stricter_policy)
  assert_false(res_miss_top.ok)
  assert_true(has_proof_rej(res_miss_top, MissingExpectedGoalId))

  // (f) Receipt omitting required dependency / imported contract -> REJECTED
  let req_dep_policy : ProofGatePolicy = {
    ..policy,
    required_dependencies: [dep.package_name],
    required_imported_contracts: [
      {
        package_name: dep.package_name,
        symbol: "widening_adc_limb26",
        contract_digest: sha_contract_adc,
        expected_goal_ids: ["widening_adc_limb26'vc"],
      },
    ],
  }
  let stripped_caller : ProofReceipt = {
    ..caller,
    dependencies: [],
    imported_contracts: [],
  }
  let res_stripped = validate_proof_receipt(stripped_caller, req_dep_policy)
  assert_false(res_stripped.ok)
  assert_true(has_proof_rej(res_stripped, MissingRequiredDependency))
  assert_true(has_proof_rej(res_stripped, ImportedContractMismatch))
}

///|
test "reject_empty_goal_inventory_and_all_five_non_proved_verdicts" {
  let dep = make_valid_dep_receipt()
  let base = make_valid_caller_receipt(dep)
  let policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact"],
    ["charge_gas_exact'vc"],
  )

  // Empty goal inventory
  let empty_rec : ProofReceipt = {
    ..base,
    summary: { valid: 0, failed: 0 },
    goals: [],
  }
  let empty_res = validate_proof_receipt(empty_rec, policy)
  assert_false(empty_res.ok)
  assert_true(has_proof_rej(empty_res, EmptyGoalInventory))
  assert_false(
    check_receipt_reuse_allowed(
      empty_rec, sha_whyml, sha_cand, sha_machine_prelude, sha_pkg_cfg,
    ),
  )

  // Every non-Proved verdict is rejected AND retained verbatim (never upgraded)
  let non_proved : Array[ProofGoalVerdict] = [
    Timeout,
    Unknown,
    Unsupported,
    Disproved,
    ToolError,
  ]
  for v in non_proved {
    let rec : ProofReceipt = {
      ..base,
      summary: { valid: 0, failed: 1 },
      goals: [
        {
          symbol: "charge_gas_exact",
          goal_id: "charge_gas_exact'vc",
          source_span: "kernels.mbt:100:1-125:1",
          contract_digest: sha_contract_gas,
          verdict: v,
          assumptions: [],
        },
      ],
    }
    let res = validate_proof_receipt(rec, policy)
    assert_false(res.ok)
    assert_eq(res.proved_goal_count, 0)
    assert_true(has_proof_rej(res, NonProvedVerdict))
    assert_eq(res.retained_outcomes.length(), 1)
    assert_eq(res.retained_outcomes[0], ("charge_gas_exact'vc", v))
    assert_false(
      check_receipt_reuse_allowed(
        rec, sha_whyml, sha_cand, sha_machine_prelude, sha_pkg_cfg,
      ),
    )
  }

  // Unapproved assumption (e.g. proof_axiomatized)
  let ax_rec : ProofReceipt = {
    ..base,
    summary: { valid: 1, failed: 0 },
    goals: [
      {
        symbol: "charge_gas_exact",
        goal_id: "charge_gas_exact'vc",
        source_span: "kernels.mbt:100:1-125:1",
        contract_digest: sha_contract_gas,
        verdict: Proved,
        assumptions: ["proof_axiomatized"],
      },
    ],
  }
  let ax_res = validate_proof_receipt(ax_rec, policy)
  assert_false(ax_res.ok)
  assert_true(has_proof_rej(ax_res, UnapprovedAssumption))
}

///|
test "scr010_neg_control_1_imported_false_contract_direct_and_transitive" {
  // Direct imported false contract (Disproved)
  let bad_dep_base = make_valid_dep_receipt()
  let dep_policy = make_valid_dep_policy()
  let bad_dep : ProofReceipt = {
    ..bad_dep_base,
    summary: { valid: 0, failed: 1 },
    goals: [
      {
        symbol: "widening_adc_limb26",
        goal_id: "widening_adc_limb26'vc",
        source_span: "limb_math.mbt:10:1-30:1",
        contract_digest: sha_contract_adc,
        verdict: Disproved,
        assumptions: [],
      },
    ],
  }
  let caller = make_valid_caller_receipt(bad_dep)
  let policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )
  let res = validate_proof_receipt_with_deps(
    caller,
    policy,
    [bad_dep],
    [(bad_dep.package_name, dep_policy)],
  )
  assert_false(res.ok)
  assert_true(has_proof_rej(res, DependencyContractNotDischarged))
  assert_true(has_proof_rej(res, NonProvedVerdict))

  // Transitive false contract (caller -> mid -> leaf, where leaf is Disproved)
  let bad_leaf : ProofReceipt = {
    ..bad_dep_base,
    package_name: "acme/leaf_scalar",
    package_config_digest: sha_leaf_cfg,
    whyml_digest: sha_leaf_whyml,
    summary: { valid: 0, failed: 1 },
    goals: [
      {
        symbol: "leaf_bound",
        goal_id: "leaf_bound'vc",
        source_span: "leaf.mbt:1:1-10:1",
        contract_digest: sha_contract_leaf,
        verdict: Disproved,
        assumptions: [],
      },
    ],
  }
  let leaf_policy : ProofGatePolicy = {
    ..dep_policy,
    expected_package_config_digest: sha_leaf_cfg,
    expected_whyml_digest: sha_leaf_whyml,
    required_symbols: ["leaf_bound"],
    expected_goal_ids: ["leaf_bound'vc"],
    expected_contract_digests: [
      { symbol: "leaf_bound", contract_digest: sha_contract_leaf },
    ],
  }
  let mid_dep : ProofReceipt = {
    ..bad_dep_base,
    dependencies: [bad_leaf.package_name],
    imported_contracts: [
      {
        package_name: bad_leaf.package_name,
        symbol: "leaf_bound",
        contract_digest: sha_contract_leaf,
        receipt_digest: bad_leaf.canonical_digest(),
        expected_goal_ids: ["leaf_bound'vc"],
      },
    ],
  }
  let caller2 = make_valid_caller_receipt(mid_dep)
  let res2 = validate_proof_receipt_with_deps(
    caller2,
    policy,
    [mid_dep, bad_leaf],
    [(mid_dep.package_name, dep_policy), (bad_leaf.package_name, leaf_policy)],
  )
  assert_false(res2.ok)
  assert_true(has_proof_rej(res2, DependencyContractNotDischarged))

  // MachineInt caller importing DefaultUnbounded dependency is rejected
  let unbounded_dep : ProofReceipt = {
    ..bad_dep_base,
    prelude: DefaultUnbounded,
    prelude_digest: sha_default_prelude,
  }
  let unbounded_dep_policy : ProofGatePolicy = {
    ..dep_policy,
    required_prelude: DefaultUnbounded,
    expected_prelude_digest: sha_default_prelude,
  }
  let caller3 = make_valid_caller_receipt(unbounded_dep)
  let res3 = validate_proof_receipt_with_deps(
    caller3,
    policy,
    [unbounded_dep],
    [(unbounded_dep.package_name, unbounded_dep_policy)],
  )
  assert_false(res3.ok)
  assert_true(has_proof_rej(res3, PreludePolicyMismatch))

  // Tampered dependency receipt digest after binding
  let valid_dep = make_valid_dep_receipt()
  let tampered_caller : ProofReceipt = {
    ..make_valid_caller_receipt(valid_dep),
    imported_contracts: [
      {
        package_name: valid_dep.package_name,
        symbol: "widening_adc_limb26",
        contract_digest: sha_contract_adc,
        receipt_digest: "deadbeef",
        expected_goal_ids: ["widening_adc_limb26'vc"],
      },
    ],
  }
  let res4 = validate_proof_receipt_with_deps(
    tampered_caller,
    policy,
    [valid_dep],
    [(valid_dep.package_name, dep_policy)],
  )
  assert_false(res4.ok)
  assert_true(has_proof_rej(res4, DependencyReceiptDigestMismatch))
}

///|
test "scr010_neg_control_2_zero_goal_target_symbol_and_3_unrelated_proved_sibling" {
  let dep = make_valid_dep_receipt()
  let base = make_valid_caller_receipt(dep)

  // Negative Control #2: target symbol with zero goals
  let zero_goal_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "unverified_scalar_reduce"],
    ["charge_gas_exact'vc"],
  )
  let zero_res = validate_proof_receipt(base, zero_goal_policy)
  assert_false(zero_res.ok)
  assert_true(has_proof_rej(zero_res, MissingRequiredSymbol))

  // Negative Control #3: unrelated proved sibling in same package does NOT satisfy required target
  let sibling_only : ProofReceipt = {
    ..base,
    summary: { valid: 1, failed: 0 },
    goals: [
      {
        symbol: "unrelated_trivial_sibling",
        goal_id: "unrelated_trivial_sibling'vc",
        source_span: "kernels.mbt:10:1-15:1",
        contract_digest: sha_contract_gas,
        verdict: Proved,
        assumptions: [],
      },
    ],
  }
  let target_policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["advance_ticket_fence"],
    ["advance_ticket_fence'vc"],
  )
  let sib_res = validate_proof_receipt(sibling_only, target_policy)
  assert_false(sib_res.ok)
  assert_true(has_proof_rej(sib_res, MissingRequiredSymbol))
  assert_true(has_proof_rej(sib_res, MissingExpectedGoalId))
}

///|
test "scr010_neg_control_4_missing_changed_or_masquerading_prelude_and_stale_digests" {
  let dep = make_valid_dep_receipt()
  let base = make_valid_caller_receipt(dep)
  let policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )

  // 4a. DefaultUnbounded rejected under MachineInt policy
  let unbounded_rec : ProofReceipt = {
    ..base,
    prelude: DefaultUnbounded,
    prelude_digest: sha_default_prelude,
  }
  let r1 = validate_proof_receipt(unbounded_rec, policy)
  assert_false(r1.ok)
  assert_true(has_proof_rej(r1, PreludePolicyMismatch))
  assert_true(has_proof_rej(r1, PreludeDigestMismatch))

  // 4b. DefaultUnbounded prelude digest masquerading under MachineInt enum tag
  let masquerade_rec : ProofReceipt = {
    ..base,
    prelude: MachineInt,
    prelude_digest: sha_default_prelude,
  }
  let unpinned_digest_policy : ProofGatePolicy = {
    ..policy,
    expected_prelude_digest: "",
  }
  let r2 = validate_proof_receipt(masquerade_rec, unpinned_digest_policy)
  assert_false(r2.ok)
  assert_true(has_proof_rej(r2, PreludeDigestMismatch))

  // 4c. Missing prelude or empty prelude_digest
  let missing_rec : ProofReceipt = { ..base, prelude: Missing, prelude_digest: "" }
  let r3 = validate_proof_receipt(missing_rec, policy)
  assert_false(r3.ok)
  assert_true(has_proof_rej(r3, PreludePolicyMismatch))
  assert_true(has_proof_rej(r3, PreludeDigestMismatch))

  // 4d. Changed prelude_digest
  let changed_rec : ProofReceipt = {
    ..base,
    prelude_digest: "9999999999999999999999999999999999999999999999999999999999999999",
  }
  let r4 = validate_proof_receipt(changed_rec, policy)
  assert_false(r4.ok)
  assert_true(has_proof_rej(r4, PreludeDigestMismatch))

  // Stale candidate digest and unavailable/changed Why3 digest
  let stale_cand : ProofReceipt = { ..base, candidate_digest: "stale_cand" }
  assert_true(
    has_proof_rej(validate_proof_receipt(stale_cand, policy), StaleCandidateDigest),
  )
  let missing_whyml : ProofReceipt = { ..base, whyml_digest: "" }
  assert_true(
    has_proof_rej(
      validate_proof_receipt(missing_whyml, policy),
      MissingOrStaleWhy3Digest,
    ),
  )
  assert_false(
    check_receipt_reuse_allowed(
      base, "changed_whyml", sha_cand, sha_machine_prelude, sha_pkg_cfg,
    ),
  )
  assert_false(
    check_receipt_reuse_allowed(
      base, "", sha_cand, sha_machine_prelude, sha_pkg_cfg,
    ),
  )
}

///|
test "scr010_dependency_cycle_and_duplicate_goal_id_rejected" {
  let dep = make_valid_dep_receipt()
  let dep_policy = make_valid_dep_policy()
  let policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact"],
    ["charge_gas_exact'vc"],
  )

  // Duplicate goal_id rejected
  let dup_rec : ProofReceipt = {
    ..make_valid_caller_receipt(dep),
    summary: { valid: 2, failed: 0 },
    goals: [
      {
        symbol: "charge_gas_exact",
        goal_id: "charge_gas_exact'vc",
        source_span: "k.mbt:1:1-5:1",
        contract_digest: sha_contract_gas,
        verdict: Proved,
        assumptions: [],
      },
      {
        symbol: "charge_gas_exact",
        goal_id: "charge_gas_exact'vc",
        source_span: "k.mbt:1:1-5:1",
        contract_digest: sha_contract_gas,
        verdict: Proved,
        assumptions: [],
      },
    ],
  }
  assert_true(
    has_proof_rej(validate_proof_receipt(dup_rec, policy), DuplicateGoalId),
  )

  // Cyclic dependency A -> B -> A terminates cleanly with rejection
  let cyc_b : ProofReceipt = {
    ..dep,
    package_name: "acme/pkg_b",
    dependencies: ["acme/crypto_kernels"],
  }
  let cyc_a : ProofReceipt = {
    ..make_valid_caller_receipt(cyc_b),
    dependencies: ["acme/pkg_b"],
    imported_contracts: [],
  }
  let cyc_res = validate_proof_receipt_with_deps(
    cyc_a,
    policy,
    [cyc_b],
    [(cyc_b.package_name, dep_policy)],
  )
  assert_false(cyc_res.ok)
  assert_true(has_proof_rej(cyc_res, TransitiveDependencyCycleOrUnproved))
}

///|
fn make_valid_release_fixture() -> (
  ReleaseProvenance,
  ReleaseBaselineExpectation,
  Array[ProofValidationResult],
) {
  let dep = make_valid_dep_receipt()
  let dep_policy = make_valid_dep_policy()
  let caller = make_valid_caller_receipt(dep)
  let policy = make_valid_policy(
    MachineInt,
    sha_machine_prelude,
    ["charge_gas_exact", "advance_ticket_fence"],
    ["charge_gas_exact'vc", "advance_ticket_fence'vc"],
  )
  let proof_res = validate_proof_receipt_with_deps(
    caller,
    policy,
    [dep],
    [(dep.package_name, dep_policy)],
  )
  let receipt_entries : Array[DigestEntry] = [
    { name: "crypto_kernels_machine_int", sha256: proof_res.receipt_digest },
  ]
  let dep_entries : Array[DigestEntry] = [
    {
      name: "moonbitlang/x@0.5.9",
      sha256: "410bc5f928d84944c11a2f9be22070d1785fb65e5b80917ba92b2e67c910ce86",
    },
  ]
  let corpus_entries : Array[DigestEntry] = [
    {
      name: "kat_vectors_v1",
      sha256: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
    },
    {
      name: "diff_corpus_4target",
      sha256: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
    },
  ]
  let flags : Array[String] = ["--release", "--deny-warn", "--frozen"]
  let targets : Array[TargetArch] = [Native, Wasm, WasmGc, Js]
  let artifacts : Array[TargetArtifactRecord] = [
    {
      target: Native,
      artifact_name: "release-native.bin",
      build1_unsigned_digest: "n111",
      build2_unsigned_digest: "n111",
      checks_passed: true,
    },
    {
      target: Wasm,
      artifact_name: "release.wasm",
      build1_unsigned_digest: "w222",
      build2_unsigned_digest: "w222",
      checks_passed: true,
    },
    {
      target: WasmGc,
      artifact_name: "release-gc.wasm",
      build1_unsigned_digest: "g333",
      build2_unsigned_digest: "g333",
      checks_passed: true,
    },
    {
      target: Js,
      artifact_name: "release.mjs",
      build1_unsigned_digest: "j444",
      build2_unsigned_digest: "j444",
      checks_passed: true,
    },
  ]
  let attestations : Array[SignedAttestation] = [
    {
      signer_id: "release-key-ed25519",
      target: Native,
      attested_artifact_digest: "n111",
      signature_verified: true,
    },
    {
      signer_id: "release-key-ed25519",
      target: Wasm,
      attested_artifact_digest: "w222",
      signature_verified: true,
    },
    {
      signer_id: "release-key-ed25519",
      target: WasmGc,
      attested_artifact_digest: "g333",
      signature_verified: true,
    },
    {
      signer_id: "release-key-ed25519",
      target: Js,
      attested_artifact_digest: "j444",
      signature_verified: true,
    },
  ]
  let audit_sha = "cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  let prov : ReleaseProvenance = {
    release_version: "0.3.0",
    candidate_digest: sha_cand,
    sources_digest: "dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd",
    toolchain_digest: "eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee",
    dependencies: dep_entries,
    build_flags: flags,
    test_corpus_digests: corpus_entries,
    selected_targets: targets,
    target_artifacts: artifacts,
    attestations,
    proof_receipt_digests: receipt_entries,
    secret_ops: {
      claims_production_secret_ops: true,
      kat_vectors_digest: "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
      kat_passed: true,
      differential_tests_digest: "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
      differential_passed: true,
      timing_evidence_digest: "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
      timing_evidence_passed: true,
      independent_audit_digest: audit_sha,
      independent_audit_passed: true,
    },
    budget: {
      max_frame_bytes: 1048576,
      max_nesting_depth: 32,
      max_items: 256,
      threat_model_digest: "1234567890abcdef1234567890abcdef1234567890abcdef1234567890abcdef",
    },
  }
  let expected : ReleaseBaselineExpectation = {
    expected_candidate_digest: sha_cand,
    expected_sources_digest: prov.sources_digest,
    expected_toolchain_digest: prov.toolchain_digest,
    expected_dependencies: dep_entries,
    expected_build_flags: flags,
    expected_test_corpus_digests: corpus_entries,
    expected_proof_receipt_digests: receipt_entries,
    expected_audit_digest: audit_sha,
    required_targets: targets,
  }
  (prov, expected, [proof_res])
}

///|
test "scr023_valid_release_provenance_passes_all_four_targets" {
  let (prov, expected, proofs) = make_valid_release_fixture()
  let res = validate_release_provenance(prov, expected, proofs)
  assert_true(res.ok)
  assert_eq(res.verified_targets.length(), 4)
  assert_eq(res.rejections.length(), 0)
  assert_eq(check_release_invalidation(prov, prov).length(), 0)
}

///|
test "scr023_reject_reproducibility_attestation_input_corpus_proof_secret_and_budget_failures" {
  let (prov, expected, proofs) = make_valid_release_fixture()

  // 1. Altered build input (sources_digest or flags)
  let bad_input : ReleaseProvenance = { ..prov, sources_digest: "altered_src" }
  let r_in = validate_release_provenance(bad_input, expected, proofs)
  assert_false(r_in.ok)
  assert_true(has_rel_rej(r_in, BuildInputChanged))
  assert_true(
    check_release_invalidation(prov, bad_input).contains(BuildInputChanged),
  )

  // 2. Altered test corpus digest
  let bad_corpus : ReleaseProvenance = {
    ..prov,
    test_corpus_digests: [{ name: "kat_vectors_v1", sha256: "mutated" }],
  }
  let r_corp = validate_release_provenance(bad_corpus, expected, proofs)
  assert_false(r_corp.ok)
  assert_true(has_rel_rej(r_corp, TestCorpusChanged))
  assert_true(
    check_release_invalidation(prov, bad_corpus).contains(TestCorpusChanged),
  )

  // 3. Reproducibility mismatch (build1 != build2)
  let bad_arts = prov.target_artifacts.copy()
  bad_arts[1] = { ..bad_arts[1], build2_unsigned_digest: "w222_diverged" }
  let bad_repro : ReleaseProvenance = { ..prov, target_artifacts: bad_arts }
  let r_rep = validate_release_provenance(bad_repro, expected, proofs)
  assert_false(r_rep.ok)
  assert_true(has_rel_rej(r_rep, ReproducibilityMismatch))
  assert_true(
    check_release_invalidation(prov, bad_repro).contains(ReproducibilityMismatch),
  )

  // 4. Signed attestation digest mismatch and invalid signature
  let bad_atts = prov.attestations.copy()
  bad_atts[0] = {
    ..bad_atts[0],
    attested_artifact_digest: "wrong_digest",
    signature_verified: false,
  }
  let bad_att_prov : ReleaseProvenance = { ..prov, attestations: bad_atts }
  let r_att = validate_release_provenance(bad_att_prov, expected, proofs)
  assert_false(r_att.ok)
  assert_true(has_rel_rej(r_att, AttestationMissingOrDigestMismatch))
  assert_true(has_rel_rej(r_att, AttestationSignatureInvalid))

  // 5. Failing or changed proof receipt invalidates release
  let failed_proofs : Array[ProofValidationResult] = [
    { ..proofs[0], ok: false },
  ]
  let r_pr = validate_release_provenance(prov, expected, failed_proofs)
  assert_false(r_pr.ok)
  assert_true(has_rel_rej(r_pr, ProofReceiptChangedOrMissing))

  // 6. Secret-ops evidence incomplete or audit record altered
  let bad_sec : ReleaseProvenance = {
    ..prov,
    secret_ops: {
      ..prov.secret_ops,
      timing_evidence_passed: false,
      independent_audit_digest: "changed_audit",
    },
  }
  let r_sec = validate_release_provenance(bad_sec, expected, proofs)
  assert_false(r_sec.ok)
  assert_true(has_rel_rej(r_sec, SecretOpsEvidenceIncomplete))
  assert_true(has_rel_rej(r_sec, AuditRecordChanged))
  assert_true(
    check_release_invalidation(prov, bad_sec).contains(AuditRecordChanged),
  )

  // 7. Missing threat model / non-positive parser budget
  let bad_budget : ReleaseProvenance = {
    ..prov,
    budget: { ..prov.budget, max_nesting_depth: 0, threat_model_digest: "" },
  }
  let r_bud = validate_release_provenance(bad_budget, expected, proofs)
  assert_false(r_bud.ok)
  assert_true(has_rel_rej(r_bud, MissingThreatModelOrParserBudget))
}
