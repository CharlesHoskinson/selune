///| Native whitebox tests for `selune_warden` conditional check execution vs
/// explicit `"no-applicable-inputs"` skip recording (`W2-08`).

///|
fn find_skipped_reason(
  skipped : Array[@warden.SkippedCheckEntry],
  id : String,
) -> String? {
  for sk in skipped {
    if sk.id == id {
      return Some(sk.reason)
    }
  }
  None
}

///|
test "w2_08_r3_zero_crypto_workspace_records_conditional_checks_as_skipped_no_applicable_inputs" {
  let zero_root = "/tmp/selune-warden-w208-zero-crypto"
  assert_true(
    write_file_text(zero_root + "/README.md", "clean workspace with zero crypto files\n"),
  )

  let rep = run_live_tick(
    zero_root,
    "docs/warden/WARDEN-LOG.md",
    "crypto",
    false,
    false,
    "",
    "",
    false,
    false,
    "",
    -1L,
    [],
  )
  let reg = @warden.WardenCheckRegistry::default_registry()
  // Complete disjoint partition invariant MUST hold
  assert_true(@warden.validate_tick_inventory_partition(reg, rep.inventory) is Ok(_))
  assert_true(
    @warden.validate_tick_receipt_inventory_json(@warden.render_json_report(rep))
    is Ok(_),
  )

  // Every conditional crypto/MARS/mirror/receipt scan with ZERO applicable target files
  // MUST appear in skipped_checks with reason "no-applicable-inputs", NOT executed_checks!
  let expected_no_input_skips : Array[String] = [
    "WD-API-001",
    "WD-CAG-004",
    "WD-ERR-001",
    "WD-CAG-006",
    "WD-ARENA-001",
    "WD-CAG-003",
    "WD-CAG-005",
    "WD-MARS-001",
    "WD-MARS-002",
    "WD-MARS-003",
    "WD-DRIFT-001",
    "WD-STALE-001",
    "WD-RCPT-001",
  ]
  for id in expected_no_input_skips {
    assert_false(rep.inventory.executed_checks.contains(id))
    assert_eq(
      find_skipped_reason(rep.inventory.skipped_checks, id),
      Some(@warden.NO_APPLICABLE_INPUTS_REASON),
    )
  }

  // Meanwhile attribution scan DID inspect README.md -> MUST appear in executed_checks!
  assert_true(rep.inventory.executed_checks.contains("WD-ATTR-001"))
  assert_true(rep.inventory.executed_checks.contains("WD-ATTR-002"))
}

///|
test "w2_08_r3_workspace_with_crypto_mbti_records_wd_api_001_as_executed_and_siblings_without_inputs_as_skipped" {
  let api_root = "/tmp/selune-warden-w208-with-api"
  assert_true(
    write_file_text(
      api_root + "/libs/crypto_ffi/pkg.generated.mbti",
      "package \"hoskinson/crypto_ffi\"\n",
    ),
  )

  let rep = run_live_tick(
    api_root,
    "docs/warden/WARDEN-LOG.md",
    "crypto",
    false,
    false,
    "",
    "",
    false,
    false,
    "",
    -1L,
    [],
  )
  let reg = @warden.WardenCheckRegistry::default_registry()
  assert_true(@warden.validate_tick_inventory_partition(reg, rep.inventory) is Ok(_))
  // WD-API-001 inspected libs/crypto_ffi/pkg.generated.mbti -> executed!
  assert_true(rep.inventory.executed_checks.contains("WD-API-001"))
  assert_eq(find_skipped_reason(rep.inventory.skipped_checks, "WD-API-001"), None)
  // Sibling checks with zero applicable files remain skipped with "no-applicable-inputs"!
  assert_false(rep.inventory.executed_checks.contains("WD-CAG-004"))
  assert_eq(
    find_skipped_reason(rep.inventory.skipped_checks, "WD-CAG-004"),
    Some(@warden.NO_APPLICABLE_INPUTS_REASON),
  )
  assert_false(rep.inventory.executed_checks.contains("WD-ARENA-001"))
  assert_eq(
    find_skipped_reason(rep.inventory.skipped_checks, "WD-ARENA-001"),
    Some(@warden.NO_APPLICABLE_INPUTS_REASON),
  )
}
