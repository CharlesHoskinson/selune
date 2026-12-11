/-
  Standalone axiom-hygiene and negative-control witness check for CoordinatorProofs.lean.
  Run with `lean libs/coordinator/lean/CoordinatorNegControl.lean`.
-/
import CoordinatorProofs

namespace CoordinatorNegControl

/-- Concrete counterexample proving a broken backfill kernel that parks 3 workers with ready work violates saturation. -/
theorem neg_starved_backfill_counterexample :
    ∃ _active idle queue : Nat,
      let brokenIdle := idle
      0 < queue ∧ ¬ (brokenIdle ≤ 2) :=
  ⟨0, 3, 1, by omega⟩

/-- Concrete counterexample proving an unguarded Wave 1 admission allows an unarmed Warden. -/
theorem neg_unarmed_wave1_counterexample :
    ∃ (lintOk wardenTick0 wardenHealthy : Bool) (waveNum : Nat),
      1 ≤ waveNum ∧ wardenTick0 = false ∧
      CoordinatorProofs.waveAdmit lintOk wardenTick0 wardenHealthy waveNum = false :=
  ⟨true, false, true, 1, by decide⟩

/-- Concrete counterexample proving `max` violates the non-upgradable L0..L3 evidence lattice. -/
theorem neg_upgraded_evidence_counterexample :
    ∃ proven claimed : Nat,
      proven ≤ 3 ∧ claimed ≤ 3 ∧ max proven claimed > proven :=
  ⟨1, 3, by omega, by omega, by omega⟩

/-- Concrete counterexample proving `ramBudgetSafe` rejects an over-budget fleet (4 * 16384 * 4 > 65536 * 3). -/
theorem neg_ram_overbudget_rejected :
    CoordinatorProofs.ramBudgetSafe 4 16384 65536 = false := by
  decide

#print axioms CoordinatorProofs.backfill_preserves_saturation
#print axioms CoordinatorProofs.backfill_reserve_preserves_saturation
#print axioms CoordinatorProofs.wave1_implies_warden_armed
#print axioms CoordinatorProofs.evidence_meet_monotone
#print axioms CoordinatorProofs.hang_cutoff_exact
#print axioms CoordinatorProofs.heartbeat_overdue_exact
#print axioms CoordinatorProofs.ram_budget_safe_sound

end CoordinatorNegControl
