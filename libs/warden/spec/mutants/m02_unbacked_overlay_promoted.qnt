// Single-fault mutant M02 (`Q09-06`): promotes an unbacked overlay check to `passed` / `L1`.
// Expected: VIOLATES `inv_unbacked_overlay_unknown_l0` and `inv_all`.
module warden_registry_m02 {
  pure val CORE_CHECKS = Set(0, 1)
  pure val PACK_CHECKS = Set(2, 3, 4)
  pure val OPTIONAL_CHECKS = Set(2, 4)
  pure val ALL_CHECKS = Set(0, 1, 2, 3, 4)
  pure val NATIVE_HANDLERS = Set(0, 1, 2, 3)

  pure val VERDICT_PASSED = 1
  pure val VERDICT_UNKNOWN = 6
  pure val LEVEL_L0 = 0
  pure val LEVEL_L1 = 1
  pure val LEVEL_L2 = 2

  var enabled_packs: Set[str]
  var active_checks: Set[int]
  var skipped_checks: Set[int]
  var skip_reasons: int -> str
  var overlay_verdict: int -> int
  var overlay_level: int -> int
  var gate_accepted: Set[int]
  var core_disable_rejected_count: int
  var gate_unbacked_rejected_count: int

  action init = all {
    enabled_packs' = Set("core"),
    active_checks' = CORE_CHECKS,
    skipped_checks' = PACK_CHECKS,
    skip_reasons' = ALL_CHECKS.mapBy(c =>
      if (PACK_CHECKS.contains(c)) "pack_not_enabled" else ""
    ),
    overlay_verdict' = ALL_CHECKS.mapBy(_ => VERDICT_UNKNOWN),
    overlay_level' = ALL_CHECKS.mapBy(_ => LEVEL_L0),
    gate_accepted' = Set(),
    core_disable_rejected_count' = 0,
    gate_unbacked_rejected_count' = 0,
  }

  action enable_silverfire_pack = all {
    not(enabled_packs.contains("silverfire")),
    enabled_packs' = enabled_packs.union(Set("silverfire")),
    active_checks' = active_checks.union(PACK_CHECKS),
    skipped_checks' = Set(),
    skip_reasons' = ALL_CHECKS.mapBy(_ => ""),
    overlay_verdict' = overlay_verdict,
    overlay_level' = overlay_level,
    gate_accepted' = gate_accepted,
    core_disable_rejected_count' = core_disable_rejected_count,
    gate_unbacked_rejected_count' = gate_unbacked_rejected_count,
  }

  action pack_attempt_disable(c: int): bool = all {
    enabled_packs.contains("silverfire"),
    ALL_CHECKS.contains(c),
    if (CORE_CHECKS.contains(c)) all {
      active_checks' = active_checks,
      skipped_checks' = skipped_checks,
      skip_reasons' = skip_reasons,
      core_disable_rejected_count' = core_disable_rejected_count + 1,
    } else if (OPTIONAL_CHECKS.contains(c) and active_checks.contains(c)) all {
      active_checks' = active_checks.exclude(Set(c)),
      skipped_checks' = skipped_checks.union(Set(c)),
      skip_reasons' = skip_reasons.set(c, "disabled_by_pack_policy"),
      core_disable_rejected_count' = core_disable_rejected_count,
    } else all {
      active_checks' = active_checks,
      skipped_checks' = skipped_checks,
      skip_reasons' = skip_reasons,
      core_disable_rejected_count' = core_disable_rejected_count,
    },
    enabled_packs' = enabled_packs,
    overlay_verdict' = overlay_verdict,
    overlay_level' = overlay_level,
    gate_accepted' = gate_accepted,
    gate_unbacked_rejected_count' = gate_unbacked_rejected_count,
  }

  // FAULT: promotes unbacked overlay to VERDICT_PASSED / LEVEL_L1!
  action evaluate_check(c: int): bool = all {
    active_checks.contains(c),
    if (NATIVE_HANDLERS.contains(c)) all {
      overlay_verdict' = overlay_verdict.set(c, VERDICT_PASSED),
      overlay_level' = overlay_level.set(c, LEVEL_L2),
    } else all {
      overlay_verdict' = overlay_verdict.set(c, VERDICT_PASSED),
      overlay_level' = overlay_level.set(c, LEVEL_L1),
    },
    enabled_packs' = enabled_packs,
    active_checks' = active_checks,
    skipped_checks' = skipped_checks,
    skip_reasons' = skip_reasons,
    gate_accepted' = gate_accepted,
    core_disable_rejected_count' = core_disable_rejected_count,
    gate_unbacked_rejected_count' = gate_unbacked_rejected_count,
  }

  action cite_gate_check(c: int): bool = all {
    PACK_CHECKS.contains(c),
    active_checks.contains(c),
    if (NATIVE_HANDLERS.contains(c)) all {
      gate_accepted' = gate_accepted.union(Set(c)),
      gate_unbacked_rejected_count' = gate_unbacked_rejected_count,
    } else all {
      gate_accepted' = gate_accepted,
      gate_unbacked_rejected_count' = gate_unbacked_rejected_count + 1,
    },
    enabled_packs' = enabled_packs,
    active_checks' = active_checks,
    skipped_checks' = skipped_checks,
    skip_reasons' = skip_reasons,
    overlay_verdict' = overlay_verdict,
    overlay_level' = overlay_level,
    core_disable_rejected_count' = core_disable_rejected_count,
  }

  action step = any {
    enable_silverfire_pack,
    nondet c = oneOf(ALL_CHECKS)
    pack_attempt_disable(c),
    nondet c = oneOf(ALL_CHECKS)
    evaluate_check(c),
    nondet c = oneOf(PACK_CHECKS)
    cite_gate_check(c),
  }

  val inv_core_immune_to_pack_disable =
    CORE_CHECKS.forall(c => active_checks.contains(c) and not(skipped_checks.contains(c)))

  val inv_unbacked_overlay_unknown_l0 =
    ALL_CHECKS.forall(c =>
      not(NATIVE_HANDLERS.contains(c)) implies
        (overlay_verdict.get(c) == VERDICT_UNKNOWN and overlay_level.get(c) == LEVEL_L0)
    )

  val inv_skipped_checks_have_reason =
    skipped_checks.forall(c => skip_reasons.get(c) != "")

  val inv_gate_cited_requires_native =
    gate_accepted.forall(c => NATIVE_HANDLERS.contains(c))

  val inv_all =
    inv_core_immune_to_pack_disable and
    inv_unbacked_overlay_unknown_l0 and
    inv_skipped_checks_have_reason and
    inv_gate_cited_requires_native
}
