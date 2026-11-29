import Lean
import commit_queue_proofs
import commit_queue_param_proofs
import cell_lifecycle_proofs
import cell_lifecycle_gc_hardened_proofs
import selunecraft_survival_proofs
import selunecraft_sanctuary_proofs
import sqlite_graph_adapter_proofs

/-!
  Independent Lean 4.35.0 kernel axiom audit over all 52 Selûne formal safety theorems:
    - 7 concrete commit-queue theorems (`commit_queue_proofs`)
    - 7 parametric commit-queue theorems (`commit_queue_param_proofs`)
    - 11 parametric worktree-cell lifecycle theorems (`cell_lifecycle_proofs`)
    - 6 GC-hardened worktree-cell theorems (`cell_lifecycle_gc_hardened_proofs`)
    - 7 SelûneCraft v2 survival & crafting theorems (`selunecraft_survival_proofs`)
    - 6 SelûneCraft v2 sanctuary & 10-track OST theorems (`selunecraft_sanctuary_proofs`)
    - 8 SQLite primary storage + OGS/Graphify adapter theorems (`sqlite_graph_adapter_proofs`)

  Enforces at elaboration time during `lake build` that every theorem exists,
  uses ZERO `sorryAx`, and depends ONLY on Lean's three standard logical axioms
  (`[propext, Classical.choice, Quot.sound]`). Any violation fails `lake build`.
-/

open Lean

namespace SeluneProofAudit

def allowedAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

def auditedTheorems : List Name := [
  -- Concrete commit queue (`spec/commit_queue_proofs.lean`, 7 theorems)
  `commit_queue.inv_no_bad_accepted_revision_holds,
  `commit_queue.inv_read_set_matched_at_commit_holds,
  `commit_queue.inv_evidence_matches_closure_holds,
  `commit_queue.inv_no_accepted_commit_lost_holds,
  `commit_queue.inv_cancelled_never_publishes_holds,
  `commit_queue.all_invariants_holds,
  `commit_queue.inv_all_holds,
  -- Parametric commit queue (`spec/commit_queue_param_proofs.lean`, 7 theorems)
  `commit_queue_param.inv_no_bad_accepted_revision_holds,
  `commit_queue_param.inv_read_set_matched_at_commit_holds,
  `commit_queue_param.inv_evidence_matches_closure_holds,
  `commit_queue_param.inv_no_accepted_commit_lost_holds,
  `commit_queue_param.inv_cancelled_never_publishes_holds,
  `commit_queue_param.all_invariants_holds,
  `commit_queue_param.inv_all_holds,
  -- Parametric worktree cell lifecycle (`spec/cell_lifecycle_proofs.lean`, 11 theorems)
  `cell_lifecycle_param.invNeverDeleteLiveLease_holds,
  `cell_lifecycle_param.invNoDeleteBeforeSeal_holds,
  `cell_lifecycle_param.invProcsDeadOnceSealed_holds,
  `cell_lifecycle_param.invReclaimedClean_holds,
  `cell_lifecycle_param.invUnmanagedUntouched_holds,
  `cell_lifecycle_param.invSubmittedNeverLost_holds,
  `cell_lifecycle_param.invMonotonicMainCas_holds,
  `cell_lifecycle_param.invSubmittedHasCommit_holds,
  `cell_lifecycle_param.invExclusiveValSlot_holds,
  `cell_lifecycle_param.invFencedExcludesLiveLease_holds,
  `cell_lifecycle_param.invAllSafety_holds,
  -- GC-hardened worktree cell lifecycle (`spec/cell_lifecycle_gc_hardened_proofs.lean`, 6 theorems)
  `cell_lifecycle_gc_hardened.invMonotonicFence_holds,
  `cell_lifecycle_gc_hardened.invStartingCellSafe_holds,
  `cell_lifecycle_gc_hardened.invRow3NeverDeletesRegistered_holds,
  `cell_lifecycle_gc_hardened.invSalvageNeverLostAcrossCrash_holds,
  `cell_lifecycle_gc_hardened.invSealedConfirmedDead_holds,
  `cell_lifecycle_gc_hardened.invAllGcHardened_holds,
  -- SelûneCraft v2 survival & crafting (`spec/selunecraft_survival_proofs.lean`, 7 theorems)
  `survival_crafting.inv_items_conserved_holds,
  `survival_crafting.inv_vitals_bounded_holds,
  `survival_crafting.inv_durability_monotone_holds,
  `survival_crafting.inv_chest_conserved_holds,
  `survival_crafting.inv_furnace_bounded_holds,
  `survival_crafting.inv_capacity_holds,
  `survival_crafting.inv_all_holds,
  -- SelûneCraft v2 sanctuary & 10-track OST (`spec/selunecraft_sanctuary_proofs.lean`, 6 theorems)
  `sanctuary_and_ost.inv_daytime_spawn_holds,
  `sanctuary_and_ost.inv_starter_sword_holds,
  `sanctuary_and_ost.inv_shrine_sanctuary_holds,
  `sanctuary_and_ost.inv_ost_valid_track_holds,
  `sanctuary_and_ost.inv_ost_hysteresis_holds,
  `sanctuary_and_ost.inv_sanctuary_ost_all_holds,
  -- SQLite primary storage + OGS/Graphify adapter (`spec/sqlite_graph_adapter_proofs.lean`, 8 theorems)
  `sqlite_graph_adapter.inv_atomic_ogs_projection_holds,
  `sqlite_graph_adapter.inv_op_log_append_only_holds,
  `sqlite_graph_adapter.inv_evidence_events_append_only_holds,
  `sqlite_graph_adapter.inv_candidate_lifecycle_no_resurrection_holds,
  `sqlite_graph_adapter.inv_no_unqualified_proves_holds,
  `sqlite_graph_adapter.inv_provenance_isolation_holds,
  `sqlite_graph_adapter.inv_stale_kg_fail_open_holds,
  `sqlite_graph_adapter.inv_all_holds
]

#eval show MetaM Unit from do
  let env ← getEnv
  for decl in auditedTheorems do
    if !env.contains decl then
      throwError "ProofAudit: missing expected theorem {decl}"
    let axioms ← Lean.collectAxioms decl
    for ax in axioms do
      if ax == ``sorryAx then
        throwError "ProofAudit: forbidden sorryAx found in {decl}"
      if !allowedAxioms.contains ax then
        throwError "ProofAudit: non-standard axiom {ax} found in {decl}"
  IO.println s!"PROOF_AUDIT_OK: {auditedTheorems.length}/{auditedTheorems.length} theorems verified; axioms=[propext, Classical.choice, Quot.sound]; 0 sorry"

end SeluneProofAudit

-- Explicit `#print axioms` audit trail for each top-level safety conjunction
#print axioms commit_queue.inv_all_holds
#print axioms commit_queue_param.inv_all_holds
#print axioms cell_lifecycle_param.invAllSafety_holds
#print axioms cell_lifecycle_gc_hardened.invAllGcHardened_holds
#print axioms survival_crafting.inv_all_holds
#print axioms sanctuary_and_ost.inv_sanctuary_ost_all_holds
#print axioms sqlite_graph_adapter.inv_all_holds
