import Lean
import jenevelle_v4_model_proofs
import JenevelleV4Kernels
import jenevelle_v5.material_admission.material_admission_proofs
import jenevelle_v5.light_budget.light_budget_proofs
import jenevelle_v5.environment_publication.environment_publication_proofs
import jenevelle_v5.post_graph.post_graph_proofs
import jenevelle_v5.capture_pair.capture_pair_proofs
import jenevelle_v5.gpu_lifecycle.gpu_lifecycle_proofs
import jenevelle_v5.cloud_evidence.cloud_evidence_proofs
import jenevelle_v5.progressive_startup.progressive_startup_proofs
import jenevelle_v5.evidence_gate.evidence_gate_proofs
import JenevelleV5Kernels

/-!
  Dedicated Lean 4.35.0 Kernel Axiom Audit for Jenevelle v4 (RC4) & Jenevelle v5
  (`spec/JenevelleProofAudit.lean`, closes `SWB5-126` & `WD-SF-014`).

  Isolated from shared upstream `spec/ProofAudit.lean` so upstream Selûne ledgers
  (`selune-ecdsa`, `selunecraft-v3`, `selune-wasm-signing`, `selune-cardano-ledger`)
  retain their exact pinned `spec/ProofAudit.lean` SHA-256 with zero stale pins.

  Audits all 132 Jenevelle theorems:
    - 45 Jenevelle v4 Veil 2.0 `quint_module` `holds%` theorems (14 models, migrated from `ProofAudit.lean`)
    - 32 Jenevelle v4 pure-policy kernel theorems (`JenevelleV4Kernels`, migrated from `ProofAudit.lean`)
    - 34 Jenevelle v5 Veil 2.0 `quint_module` `holds%` theorems (9 models: 25 atomic + 9 `inv_all`)
    - 21 Jenevelle v5 pure-policy kernel theorems (`JenevelleV5Kernels`: all 8 `v5_proofs` contracts)

  Enforces at elaboration time during `lake build JenevelleProofAudit` that:
    1. Every audited theorem exists in the Lean kernel environment,
    2. Every audited theorem uses ZERO `sorryAx`, and
    3. Every audited theorem depends ONLY on Lean's three standard logical axioms
       (`[propext, Classical.choice, Quot.sound]`).
-/

open Lean

namespace JenevelleProofAudit

def allowedAxioms : List Name := [``propext, ``Classical.choice, ``Quot.sound]

def auditedTheorems : List Name := [
  -- Jenevelle v4 Veil 2.0 `quint_module` model proofs (`spec/jenevelle_v4_model_proofs.lean`, 45 theorems)
  `scene_graph.inv_acyclic_holds,
  `scene_graph.inv_known_parents_holds,
  `scene_graph.inv_all_holds,
  `animation_transition.inv_guarded_start_holds,
  `animation_transition.inv_blend_schedule_holds,
  `animation_transition.inv_all_holds,
  `worker_reply.inv_valid_generation_holds,
  `worker_reply.inv_not_cancelled_holds,
  `worker_reply.inv_queue_bounded_holds,
  `worker_reply.inv_all_holds,
  `renderer_backend.inv_ordered_selection_holds,
  `renderer_backend.inv_static_fallback_ready_holds,
  `renderer_backend.inv_all_holds,
  `renderer_recovery.inv_snapshot_preserved_holds,
  `renderer_recovery.inv_generation_invalidated_holds,
  `renderer_recovery.inv_all_holds,
  `arena_ownership.inv_immutable_while_leased_holds,
  `arena_ownership.inv_generation_fenced_holds,
  `arena_ownership.inv_all_holds,
  `renderer_generation.inv_handle_generation_holds,
  `renderer_generation.inv_envelope_validated_holds,
  `renderer_generation.inv_all_holds,
  `glb_accessor.inv_valid_envelope_holds,
  `glb_accessor.inv_accessor_within_view_holds,
  `glb_accessor.inv_accessor_aligned_holds,
  `glb_accessor.inv_all_holds,
  `review_identity.inv_scene_identity_match_holds,
  `review_identity.inv_clip_identity_match_holds,
  `review_identity.inv_all_holds,
  `review_gate.inv_stage_evidence_current_holds,
  `review_gate.inv_human_final_approval_holds,
  `review_gate.inv_all_holds,
  `job_settlement.inv_no_cancelled_settlement_holds,
  `job_settlement.inv_no_superseded_settlement_holds,
  `job_settlement.inv_single_terminal_result_holds,
  `job_settlement.inv_all_holds,
  `publication_evidence.inv_validation_required_holds,
  `publication_evidence.inv_payload_identity_bound_holds,
  `publication_evidence.inv_all_holds,
  `atomic_publication.inv_no_partial_active_holds,
  `atomic_publication.inv_single_step_advance_holds,
  `atomic_publication.inv_all_holds,
  `hot_reload.inv_no_stale_ticket_replace_holds,
  `hot_reload.inv_active_digest_verified_holds,
  `hot_reload.inv_all_holds,
  -- Jenevelle v4 pure-policy kernels (`spec/JenevelleV4Kernels.lean`, 32 theorems)
  `JenevelleV4.topoStepAcyclic,
  `JenevelleV4.sceneGraphAdmitsAdvances,
  `JenevelleV4.sceneGraphRefusesInvalid,
  `JenevelleV4.animTransitionValid,
  `JenevelleV4.animTransitionRefusesInvalid,
  `JenevelleV4.sliceFitsEndBound,
  `JenevelleV4.sliceFitsSound,
  `JenevelleV4.sliceFitsRefusesInvalid,
  `JenevelleV4.sliceFits_refuses_align_65537,
  `JenevelleV4.slabSubsliceSound,
  `JenevelleV4.workerReplyValid,
  `JenevelleV4.workerReplyRefusesStale,
  `JenevelleV4.backendSelectAllBranches,
  `JenevelleV4.contextRecoveryPreservesSnapshot,
  `JenevelleV4.handleGenRefusesInvalid,
  `JenevelleV4.leaseLifecycleSound,
  `JenevelleV4.leaseRetireRefusesStaleGen,
  `JenevelleV4.glbHeaderRefusesInvalid,
  `JenevelleV4.glbHeaderChunkExact,
  `JenevelleV4.glbAccessorSpanBound,
  `JenevelleV4.glbAccessorRefusesOverrun,
  `JenevelleV4.reviewIdentityRefusesMismatch,
  `JenevelleV4.reviewMatches_accepts_equiv_rational_rate,
  `JenevelleV4.reviewMatches_refuses_artifact_mismatch,
  `JenevelleV4.stageStepSound,
  `JenevelleV4.humanApprovalRequiresHumanActor,
  `JenevelleV4.captureSampleRefusesInvalid,
  `JenevelleV4.jobSettlementRefusesStaleOrDuplicate,
  `JenevelleV4.pubEvidenceRefusesUnvalidated,
  `JenevelleV4.publishCasStepBounded,
  `JenevelleV4.rollbackCasStepBounded,
  `JenevelleV4.hotReloadRefusesStaleOrUnverified,
  -- Jenevelle v5 Veil 2.0 `quint_module` model proofs (`spec/jenevelle_v5/*/*_proofs.lean`, 34 theorems across 9 models)
  `material_admission.inv_invalid_material_never_activates_holds,
  `material_admission.inv_material_bytes_are_canonical_holds,
  `material_admission.inv_binding_matches_full_key_holds,
  `material_admission.inv_all_holds,
  `light_budget.inv_light_selection_is_bounded_and_stable_holds,
  `light_budget.inv_oversized_shadow_is_refused_holds,
  `light_budget.inv_shadow_writes_precede_reads_holds,
  `light_budget.inv_all_holds,
  `environment_publication.inv_active_environment_is_complete_holds,
  `environment_publication.inv_absent_hdr_uses_analytic_environment_holds,
  `environment_publication.inv_oversized_environment_bake_is_refused_holds,
  `environment_publication.inv_all_holds,
  `post_graph.inv_selected_profile_is_supported_holds,
  `post_graph.inv_post_reads_final_resolve_holds,
  `post_graph.inv_graph_refuses_invalid_edges_holds,
  `post_graph.inv_targets_share_generation_holds,
  `post_graph.inv_all_holds,
  `capture_pair.inv_compared_capture_has_matching_identity_holds,
  `capture_pair.inv_sealed_tolerance_uses_reference_envelope_holds,
  `capture_pair.inv_all_holds,
  `gpu_lifecycle.inv_recovery_preserves_snapshot_holds,
  `gpu_lifecycle.inv_submitted_handles_are_current_holds,
  `gpu_lifecycle.inv_startup_fallback_replaces_bound_canvas_holds,
  `gpu_lifecycle.inv_all_holds,
  `cloud_evidence.inv_hardware_claim_has_observed_facts_holds,
  `cloud_evidence.inv_no_eligible_run_has_inconclusive_verdict_holds,
  `cloud_evidence.inv_invalid_credentials_block_unstarted_rows_holds,
  `cloud_evidence.inv_cloud_class_matches_observed_renderer_holds,
  `cloud_evidence.inv_terminal_matrix_keeps_all_cases_holds,
  `cloud_evidence.inv_all_holds,
  `progressive_startup.inv_gpu_work_follows_hydration_holds,
  `progressive_startup.inv_all_holds,
  `evidence_gate.inv_evidence_scope_is_preserved_holds,
  `evidence_gate.inv_all_holds,
  -- Jenevelle v5 pure-policy kernels (`spec/JenevelleV5Kernels.lean`, 20 theorems)
  `JenevelleV5.alignUpCheckedSound,
  `JenevelleV5.alignUpCheckedRefusesZeroAlign,
  `JenevelleV5.alignUpCheckedPositiveWitness,
  `JenevelleV5.alignUpCheckedDropLimit1023,
  `JenevelleV5.checkedRecordOffsetSound,
  `JenevelleV5.checkedRecordOffsetWitnessAndDrops,
  `JenevelleV5.ownsDisjointSliceSound,
  `JenevelleV5.ownsDisjointSliceRefusesOverlap,
  `JenevelleV5.ownsDisjointSliceWitnessAndDrops,
  `JenevelleV5.fitsByteBudgetIff,
  `JenevelleV5.fitsByteBudgetWitnessAndDrops,
  `JenevelleV5.graphAdmissibleSound,
  `JenevelleV5.graphAdmissibleRefusesFeedback,
  `JenevelleV5.graphAdmissibleWitnessAndDrops,
  `JenevelleV5.captureIdentityEqualSound,
  `JenevelleV5.captureIdentityEqualWitnessAndDrops,
  `JenevelleV5.generationEqualIff,
  `JenevelleV5.generationEqualRefusesPreceding,
  `JenevelleV5.canAttachEvidenceSound,
  `JenevelleV5.canAttachEvidenceRefusesTierUpgrade,
  `JenevelleV5.canAttachEvidenceWitnessAndDrops
]

#eval show MetaM Unit from do
  let env ← getEnv
  for decl in auditedTheorems do
    if !env.contains decl then
      throwError "JenevelleProofAudit: missing expected theorem {decl}"
    let axioms ← Lean.collectAxioms decl
    for ax in axioms do
      if ax == ``sorryAx then
        throwError "JenevelleProofAudit: forbidden sorryAx found in {decl}"
      if !allowedAxioms.contains ax then
        throwError "JenevelleProofAudit: non-standard axiom {ax} found in {decl}"
  IO.println s!"JENEVELLE_PROOF_AUDIT_OK: {auditedTheorems.length}/{auditedTheorems.length} theorems verified; axioms=[propext, Classical.choice, Quot.sound]; 0 sorry"

end JenevelleProofAudit

#print axioms material_admission.inv_all_holds
#print axioms light_budget.inv_all_holds
#print axioms environment_publication.inv_all_holds
#print axioms post_graph.inv_all_holds
#print axioms capture_pair.inv_all_holds
#print axioms gpu_lifecycle.inv_all_holds
#print axioms cloud_evidence.inv_all_holds
#print axioms progressive_startup.inv_all_holds
#print axioms evidence_gate.inv_all_holds
#print axioms JenevelleV5.alignUpCheckedSound
#print axioms JenevelleV5.checkedRecordOffsetSound
#print axioms JenevelleV5.ownsDisjointSliceSound
#print axioms JenevelleV5.fitsByteBudgetIff
#print axioms JenevelleV5.graphAdmissibleSound
#print axioms JenevelleV5.captureIdentityEqualSound
#print axioms JenevelleV5.generationEqualIff
#print axioms JenevelleV5.canAttachEvidenceSound
