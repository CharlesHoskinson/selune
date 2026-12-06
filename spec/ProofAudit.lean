import Lean
import commit_queue_proofs
import commit_queue_param_proofs
import cell_lifecycle_proofs
import cell_lifecycle_gc_hardened_proofs
import selunecraft_survival_proofs
import selunecraft_sanctuary_proofs
import sqlite_graph_adapter_proofs
import ecdsa_algebra_proofs
import wasm_signing_algebra_proofs
import silverfire_field_bv_proofs
import SilverfireFieldBVStatements
import cardano_conway_proofs
import SelunecraftV3Lemmas
import JenevelleV3Kernels
import jenevelle_v4_model_proofs
import JenevelleV4Kernels

/-!
  Independent Lean 4.35.0 kernel axiom & statement-binding audit over all 332 Selûne
  formal safety, algebra, bitvector-kernel, SelûneCraft v3, Jenevelle v3, and Jenevelle v4 theorems:
    - 7 concrete commit-queue theorems (`commit_queue_proofs`)
    - 7 parametric commit-queue theorems (`commit_queue_param_proofs`)
    - 11 parametric worktree-cell lifecycle theorems (`cell_lifecycle_proofs`)
    - 6 GC-hardened worktree-cell theorems (`cell_lifecycle_gc_hardened_proofs`)
    - 7 SelûneCraft v2 survival & crafting theorems (`selunecraft_survival_proofs`)
    - 6 SelûneCraft v2 sanctuary & 10-track OST theorems (`selunecraft_sanctuary_proofs`)
    - 8 SQLite primary storage + OGS/Graphify adapter theorems (`sqlite_graph_adapter_proofs`)
    - 73 ECDSA algebraic, curve-group, MoonBit RCB transcription, negative-control,
      premise-drop & constant-verification theorems (`ecdsa_algebra_proofs`)
    - 28 Wasm signing blinding algebra, BIP-340 parity, witness & premise-drop
      theorems (`wasm_signing_algebra_proofs`)
    - 44 Silverfire field, Solinas, CIOS Montgomery, Fe9 reduction, low-S & 64-bit CT
      bitvector theorems (`silverfire_field_bv_proofs`)
    - 18 Cardano Conway ledger theorems (`cardano_conway_proofs`: C1, C2, C3, C4 + controls)
    - 31 SelûneCraft v3 pure-kernel theorems (`SelunecraftV3Lemmas`: SC3-A-002, B-001, B-004, C-001, C-007)
    - 9 Jenevelle v3 pure-policy kernel theorems (`JenevelleV3Kernels`: revisions, worker cap, audio caps, arena bounds, handle epoch)
    - 45 Jenevelle v4 Veil 2.0 `quint_module` reachable-state theorems (`jenevelle_v4_model_proofs`: 14 Quint models, 31 atomic invariants + 14 `inv_all` conjunctions)
    - 32 Jenevelle v4 pure-policy kernel theorems (`JenevelleV4Kernels`: scene graph, animation, slice/slab bounds with `align <= 65536`, worker tickets, 3-branch backend fallback, arena lease, GLB bounds, 12-arg review identity, stage gate, CAS arithmetic, hot-reload)

  Enforces at elaboration time during `lake build` that every audited Silverfire/ECDSA
  theorem matches its pinned statement in `SilverfireFieldBVStatements`, every theorem
  exists, uses ZERO `sorryAx`, and depends ONLY on Lean's three standard logical axioms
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
  `sqlite_graph_adapter.inv_all_holds,
  -- ECDSA algebraic soundness (`spec/ecdsa_algebra_proofs.lean`, 73 theorems: L1, L2, L3, curve-group, MoonBit RCB links, negative controls, premise drops, real secp256k1/P-256 + witnesses)
  `EcdsaAlgebra.ecdsa_sign_verify_correct,
  `EcdsaAlgebra.ecdsa_key_binding_r_ne_zero,
  `EcdsaAlgebra.ecdsa_sign_verify_witness_n67,
  `EcdsaAlgebra.ecdsa_sign_verify_drop_s_ne_zero,
  `EcdsaAlgebra.ecdsa_sign_verify_drop_hQ,
  `EcdsaAlgebra.ecdsa_sign_verify_drop_hs_eq,
  `EcdsaAlgebra.ecdsa_sign_verify_drop_r_key_independence,
  `EcdsaAlgebra.ecdsa_sign_verify_drop_k_ne_zero,
  `EcdsaAlgebra.nonce_reuse_extracts_key,
  `EcdsaAlgebra.nonce_reuse_extracts_key_witness_n67,
  `EcdsaAlgebra.nonce_reuse_drop_r_ne_zero,
  `EcdsaAlgebra.ecdsa_malleability_equiv,
  `EcdsaAlgebra.strict_low_s_exclusive,
  `EcdsaAlgebra.strict_low_s_iff_not_neg,
  `EcdsaAlgebra.normalizeLowS_satisfies_strict_low_s,
  `EcdsaAlgebra.strict_low_s_witness_n67,
  `EcdsaAlgebra.ecdsa_sign_then_verify_curve_group,
  `EcdsaAlgebra.ecdsa_malleability_drop_hx_neg,
  `EcdsaAlgebra.ecdsa_verify_eq_drop_s_ne_zero,
  `EcdsaAlgebra.strict_low_s_drop_odd_n,
  `EcdsaAlgebra.strict_low_s_drop_s_lo,
  `EcdsaAlgebra.strict_low_s_drop_s_hi,
  `EcdsaAlgebra.normalizeLowS_eq_div2,
  `EcdsaAlgebra.normalizeLowS_idempotent,
  `EcdsaAlgebra.normalizeLowS_orbit_inv,
  `EcdsaAlgebra.normalizeLowS_section_retraction,
  `EcdsaAlgebra.zmod_nat_sub_eq_neg,
  `EcdsaAlgebra.lowSZMod_algebraic_laws,
  `EcdsaAlgebra.ecdsa_verify_lowSZMod_equiv,
  `EcdsaAlgebra.origin_not_onCurveProj,
  `EcdsaAlgebra.rcbGenAdd_onCurveProj,
  `EcdsaAlgebra.rcbGenAdd_z_ne_zero_chord,
  `EcdsaAlgebra.rcbGenAdd_z_ne_zero_tangent,
  `EcdsaAlgebra.rcb_a0_complete_add,
  `EcdsaAlgebra.rcb_a0_double,
  `EcdsaAlgebra.rcb_am3_complete_add,
  `EcdsaAlgebra.rcb_am3_double,
  `EcdsaAlgebra.rcb_mixed_add_finite_q,
  `EcdsaAlgebra.f79_neg7_noncube,
  `EcdsaAlgebra.f79_curve_y_ne_zero,
  `EcdsaAlgebra.f79_a0_witness,
  `EcdsaAlgebra.f79_am3_b3_no_two_torsion,
  `EcdsaAlgebra.f79_am3_witness,
  `EcdsaAlgebra.secp256k1_p_prime,
  `EcdsaAlgebra.p256_p_prime,
  `EcdsaAlgebra.secp256k1_no_two_torsion,
  `EcdsaAlgebra.p256_no_two_torsion,
  `EcdsaAlgebra.secp256k1_rcb_complete_add,
  `EcdsaAlgebra.secp256k1_rcb_double,
  `EcdsaAlgebra.secp256k1_generator_witness,
  `EcdsaAlgebra.p256_rcb_complete_add,
  `EcdsaAlgebra.p256_rcb_double,
  `EcdsaAlgebra.p256_generator_witness,
  `EcdsaAlgebra.mbt_p256_rcb_add_eq_alg4,
  `EcdsaAlgebra.mbt_p256_rcb_add_mixed_eq_alg5,
  `EcdsaAlgebra.mbt_p256_rcb_double_eq_alg6,
  `EcdsaAlgebra.mbt_secp_rcb_add_eq_alg7,
  `EcdsaAlgebra.mbt_secp_rcb_add_mixed_eq_alg8,
  `EcdsaAlgebra.mbt_secp_rcb_double_eq_alg9,
  `EcdsaAlgebra.mutAdd_satisfies_weak_onCurve_closure,
  `EcdsaAlgebra.mutAdd_fails_onCurveProj_f79,
  `EcdsaAlgebra.mutAdd_fails_onCurveProj_secp256k1,
  `EcdsaAlgebra.audit_drop_no2_identity_fails,
  `EcdsaAlgebra.rcb_a0_drop_no2_double_fails,
  `EcdsaAlgebra.rcb_am3_drop_no2_identity_fails,
  `EcdsaAlgebra.rcb_drop_char_ne_2,
  `EcdsaAlgebra.rcb_mixed_add_drop_qz_eq_1,
  `EcdsaAlgebra.CurvePtF79.xCoord_neg,
  `EcdsaAlgebra.CurvePtF79.add_ofScalar,
  `EcdsaAlgebra.CurvePtF79.smul_eq_iterAdd,
  `EcdsaAlgebra.ecdsa_sign_then_verify_f79_curve_group,
  `EcdsaAlgebra.invFermat_two_real_primes,
  `EcdsaAlgebra.domain_constants_limbs_verified,
  -- Wasm signing blinding algebra, BIP-340 parity & secp256k1_n primality (`spec/wasm_signing_algebra_proofs.lean`, 28 theorems)
  `WasmSigningAlgebra.secp256k1_n_prime,
  `WasmSigningAlgebra.widened_384_scalar_bounds_secp256k1,
  `WasmSigningAlgebra.natSmul_zero_pt,
  `WasmSigningAlgebra.natSmul_add,
  `WasmSigningAlgebra.natSmul_mul,
  `WasmSigningAlgebra.natSmul_neg_sub,
  `WasmSigningAlgebra.scalar_blind_equality,
  `WasmSigningAlgebra.scalar_blind_equality_witness_f79,
  `WasmSigningAlgebra.scalar_blind_equality_witness_secp256k1_n,
  `WasmSigningAlgebra.scalar_blind_equality_drop_annihilates,
  `WasmSigningAlgebra.onCurveProj_implies_validProjective,
  `WasmSigningAlgebra.projective_scale_equality,
  `WasmSigningAlgebra.projective_scale_equality_witness_secp256k1,
  `WasmSigningAlgebra.projective_scale_drop_lambda_ne_zero,
  `WasmSigningAlgebra.projective_scale_drop_valid_point,
  `WasmSigningAlgebra.inverse_blind_equality,
  `WasmSigningAlgebra.inverse_blind_equality_witness_n67_and_secp256k1,
  `WasmSigningAlgebra.inverse_blind_drop_b_ne_zero,
  `WasmSigningAlgebra.inverse_blind_drop_k_ne_zero,
  `WasmSigningAlgebra.masked_ecdsa_equation,
  `WasmSigningAlgebra.masked_ecdsa_equation_witness_zero_share,
  `WasmSigningAlgebra.masked_ecdsa_drop_share_sum,
  `WasmSigningAlgebra.masked_ecdsa_drop_b_ne_zero,
  `WasmSigningAlgebra.masked_ecdsa_drop_k_ne_zero,
  `WasmSigningAlgebra.masked_ecdsa_drop_unblind_mutant,
  `WasmSigningAlgebra.zmod_neg_flips_parity_odd_prime,
  `WasmSigningAlgebra.bip340_reduced_nonce_parity_invariance,
  `WasmSigningAlgebra.bip340_reduced_nonce_parity_witness_f79,
  -- Silverfire field, Solinas, CIOS Montgomery, Fe9 reduction, low-S & 64-bit CT bitvector kernels (`spec/silverfire_field_bv_proofs.lean`, 44 theorems)
  `SilverfireFieldBV.pinned_primes_limb_representations_match,
  `SilverfireFieldBV.secp256k1_2_261_mod_p,
  `SilverfireFieldBV.secp256k1_fold261_congruence,
  `SilverfireFieldBV.secp256k1_fe9_mul_no_u64_overflow,
  `SilverfireFieldBV.secp256k1_fe9_mul_bound_tight,
  `SilverfireFieldBV.secp256k1_fe9_mul_drop_30bit_overflow,
  `SilverfireFieldBV.secp256k1_fe9_fold261_stage2_no_u64_overflow,
  `SilverfireFieldBV.p256_solinas_word_identity,
  `SilverfireFieldBV.p256_solinas_16word_matrix_sound,
  `SilverfireFieldBV.p256_solinas_stage4_carry_fold,
  `SilverfireFieldBV.mont_p256_constants_valid,
  `SilverfireFieldBV.mont_n256_constants_valid,
  `SilverfireFieldBV.mont_nk1_constants_valid,
  `SilverfireFieldBV.mont_pk1_m0inv32_valid,
  `SilverfireFieldBV.mont_redc_sound,
  `SilverfireFieldBV.mont_redc_sound_p256_w64_witness,
  `SilverfireFieldBV.mont_cios_mac32_tight_bound,
  `SilverfireFieldBV.mont_reduce_u512_single_sub_exact,
  `SilverfireFieldBV.low_s_range_and_negation,
  `SilverfireFieldBV.pinned_curve_orders_half_exact,
  `SilverfireFieldBV.ct_select_u64_and_or,
  `SilverfireFieldBV.ct_select_u64_xor,
  `SilverfireFieldBV.ct_select_u64_forms_equiv,
  `SilverfireFieldBV.u64_add_carry_bv,
  `SilverfireFieldBV.u64_add_carry_iff_ge_pow64,
  `SilverfireFieldBV.sbb_borrow_bit_u64_exact,
  `SilverfireFieldBV.adc_carry_bit_u64_exact,
  `SilverfireFieldBV.fe9_is_zero_mask_u64_exact,
  `SilverfireFieldBV.silverfire_adc_u64_exact,
  `SilverfireFieldBV.silverfire_fe9_limb29_no_overflow,
  `SilverfireFieldBV.ciosPass_spec,
  `SilverfireFieldBV.ciosMul_sound,
  `SilverfireFieldBV.ciosMul_p_k1_sound,
  `SilverfireFieldBV.ciosMul_n_k1_sound,
  `SilverfireFieldBV.ciosMul_p_256_sound,
  `SilverfireFieldBV.ciosMul_n_256_sound,
  `SilverfireFieldBV.ciosMul_drop_t8_fails,
  `SilverfireFieldBV.fe9_secp_reduce_d17_sound,
  `SilverfireFieldBV.fe9_secp_reduce_d17_mutate_31264_fails,
  `SilverfireFieldBV.fe9_p256_unpack_18x29_to_16x32_exact,
  `SilverfireFieldBV.fe9_p256_repack_8x32_to_9x29_exact,
  `SilverfireFieldBV.fe9_p256_solinas_stages345_sound,
  `SilverfireFieldBV.fe9_p256_reduce_d17_sound,
  `SilverfireFieldBV.fe9_p256_reduce_d17_mutate_add1_fails,
  -- Cardano Conway ledger (`spec/cardano_conway_proofs.lean`, 18 theorems: C1, C2, C3, C4 + controls)
  `CardanoConway.conway_global_ada_conserved_valid,
  `CardanoConway.conway_valid_drop_donation_breaks_conservation,
  `CardanoConway.conway_global_ada_conserved_collateral,
  `CardanoConway.conway_multiasset_conserved,
  `CardanoConway.conway_epoch_refund_conserved,
  `CardanoConway.ratify_threshold_exact_rat,
  `CardanoConway.ratify_zero_denom_rejected,
  `CardanoConway.ratify_unguarded_zero_denom_bug,
  `CardanoConway.ratify_zero_thresh_accepted,
  `CardanoConway.ratify_threshold_monotone_yes,
  `CardanoConway.ratify_two_thirds_u64_overflow_witness,
  `CardanoConway.delaying_action_isolation,
  `CardanoConway.foldl_ratifyStep_delayed_halts_enactment,
  `CardanoConway.delaying_action_drop_guard_bug,
  `CardanoConway.forest_prune_single_refund,
  `CardanoConway.utxo_frame_preserves_pure_refs_valid,
  `CardanoConway.utxo_frame_preserves_pure_refs_collateral,
  `CardanoConway.utxo_frame_drop_disjoint_bug,
  -- SelûneCraft v3 pure-kernel lemmas (`spec/SelunecraftV3Lemmas.lean`, 30 theorems)
  `SelunecraftV3Lemmas.bits_for_zero_and_one,
  `SelunecraftV3Lemmas.bits_for_sound,
  `SelunecraftV3Lemmas.bits_for_minimal,
  `SelunecraftV3Lemmas.bits_for_index_fits,
  `SelunecraftV3Lemmas.bits_for_witness_2_5_17,
  `SelunecraftV3Lemmas.four_bits_insufficient_for_17,
  `SelunecraftV3Lemmas.unpack_pack_index,
  `SelunecraftV3Lemmas.palette_roundtrip,
  `SelunecraftV3Lemmas.pack_4bit_loses_index_16,
  `SelunecraftV3Lemmas.VertexAttrs.inRange_iff_Valid,
  `SelunecraftV3Lemmas.pack_unpack_roundtrip,
  `SelunecraftV3Lemmas.pack_rejects_out_of_range,
  `SelunecraftV3Lemmas.pack_reserved_bits_zero,
  `SelunecraftV3Lemmas.tier_order_monotone,
  `SelunecraftV3Lemmas.starter_drops_for_all_tools,
  `SelunecraftV3Lemmas.wood_cannot_drop_stone,
  `SelunecraftV3Lemmas.wood_cannot_drop_moonsteel,
  `SelunecraftV3Lemmas.phase_clock_mod8,
  `SelunecraftV3Lemmas.phase_step,
  `SelunecraftV3Lemmas.phase_period_8,
  `SelunecraftV3Lemmas.phase_roundtrip,
  `SelunecraftV3Lemmas.clock_tick_midnight_only,
  `SelunecraftV3Lemmas.phase_16_midnights_witness,
  `SelunecraftV3Lemmas.duplicate_transition_on_load_breaks_roundtrip,
  `SelunecraftV3Lemmas.effective_seed_default_fast_path,
  `SelunecraftV3Lemmas.splitmix64_injective,
  `SelunecraftV3Lemmas.lookup_assoc_map_eq,
  `SelunecraftV3Lemmas.chunk_gen_order_independent,
  `SelunecraftV3Lemmas.column_noise_deterministic,
  `SelunecraftV3Lemmas.column_noise_order_independent,
  `SelunecraftV3Lemmas.column_noise_sensitivity_witness,
  -- Jenevelle v3 pure-policy kernels (`spec/JenevelleV3Kernels.lean`, 9 theorems)
  `JenevelleV3.nextRevisionBounded,
  `JenevelleV3.nextRevisionAtCeiling,
  `JenevelleV3.staleAckKeepsIntent,
  `JenevelleV3.admitWorkerBounded,
  `JenevelleV3.thirdTimeoutDrains,
  `JenevelleV3.priorityRespectsHurtCap,
  `JenevelleV3.ordinaryRespectsCategoryCap,
  `JenevelleV3.uploadEndBound,
  `JenevelleV3.staleHandleRefused,
  -- Jenevelle v4 Veil 2.0 `quint_module` model proofs (`spec/jenevelle_v4_model_proofs.lean`, 45 theorems across 14 models)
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
  `JenevelleV4.hotReloadRefusesStaleOrUnverified
]

-- Pinned statement-signature bindings for ALL 31 SelûneCraft v3 theorems (`LOW-3`/`LOW-6`):
-- ensures none of the audited v3 propositions can be silently weakened or altered.
example : SelunecraftV3Lemmas.bits_for 0 = 0 ∧ SelunecraftV3Lemmas.bits_for 1 = 0 :=
  SelunecraftV3Lemmas.bits_for_zero_and_one

example : ∀ (n : Nat), n ≥ 2 →
    2 ^ SelunecraftV3Lemmas.bits_for n ≥ n ∧ SelunecraftV3Lemmas.bits_for n ≥ 1 :=
  SelunecraftV3Lemmas.bits_for_sound

example : ∀ (n : Nat), n ≥ 2 →
    2 ^ (SelunecraftV3Lemmas.bits_for n - 1) < n :=
  SelunecraftV3Lemmas.bits_for_minimal

example : ∀ (n i : Nat), n ≥ 2 → i < n → i < 2 ^ SelunecraftV3Lemmas.bits_for n :=
  SelunecraftV3Lemmas.bits_for_index_fits

example : SelunecraftV3Lemmas.bits_for 2 = 1 ∧ SelunecraftV3Lemmas.bits_for 5 = 3 ∧
    SelunecraftV3Lemmas.bits_for 17 = 5 :=
  SelunecraftV3Lemmas.bits_for_witness_2_5_17

example : ¬ (2 ^ 4 ≥ 17) :=
  SelunecraftV3Lemmas.four_bits_insufficient_for_17

example : ∀ (w : Nat) (idxs : List Nat) (k : Nat) (hk : k < idxs.length),
    (∀ j (hj : j < idxs.length), idxs[j]'hj < 2 ^ w) →
    SelunecraftV3Lemmas.unpack_index w (SelunecraftV3Lemmas.pack_indices w idxs) k = idxs[k]'hk :=
  SelunecraftV3Lemmas.unpack_pack_index

example : ∀ (palette : Array SelunecraftV3Lemmas.PaletteEntry) (idxs : List Nat) (k : Nat),
    palette.size ≥ 2 → ∀ (hk : k < idxs.length)
    (hvalid : ∀ j (hj : j < idxs.length), idxs[j]'hj < palette.size),
    SelunecraftV3Lemmas.decode_paletted_voxel palette
      (SelunecraftV3Lemmas.pack_indices (SelunecraftV3Lemmas.bits_for palette.size) idxs) k =
      some (palette[idxs[k]'hk]'(hvalid k hk)) :=
  fun palette idxs k hge hk hvalid =>
    SelunecraftV3Lemmas.palette_roundtrip palette idxs k hge hk hvalid

example : SelunecraftV3Lemmas.unpack_index 4 (SelunecraftV3Lemmas.pack_indices 4 [16]) 0 = 0 ∧
    SelunecraftV3Lemmas.unpack_index 4 (SelunecraftV3Lemmas.pack_indices 4 [16]) 0 ≠ 16 :=
  SelunecraftV3Lemmas.pack_4bit_loses_index_16

example : ∀ (a : SelunecraftV3Lemmas.VertexAttrs), a.inRange = true ↔ a.Valid :=
  SelunecraftV3Lemmas.VertexAttrs.inRange_iff_Valid

example : ∀ (a : SelunecraftV3Lemmas.VertexAttrs), a.Valid →
    SelunecraftV3Lemmas.pack_vertex a = some (SelunecraftV3Lemmas.pack_word0 a, SelunecraftV3Lemmas.pack_word1 a) ∧
    SelunecraftV3Lemmas.unpack_vertex (SelunecraftV3Lemmas.pack_word0 a) (SelunecraftV3Lemmas.pack_word1 a) = a :=
  SelunecraftV3Lemmas.pack_unpack_roundtrip

example : ∀ (a : SelunecraftV3Lemmas.VertexAttrs), ¬ a.Valid →
    SelunecraftV3Lemmas.pack_vertex a = none :=
  SelunecraftV3Lemmas.pack_rejects_out_of_range

example : ∀ (a : SelunecraftV3Lemmas.VertexAttrs), a.Valid →
    (SelunecraftV3Lemmas.pack_word0 a >>> 31) = 0 ∧
    (SelunecraftV3Lemmas.pack_word1 a >>> 22) = 0 :=
  SelunecraftV3Lemmas.pack_reserved_bits_zero

example :
    (∀ tool_tier required_tier : Nat,
      (SelunecraftV3Lemmas.can_drop tool_tier required_tier = true ↔ tool_tier ≥ required_tier)) ∧
    (∀ t1 t2 req : Nat, t1 ≤ t2 →
      SelunecraftV3Lemmas.can_drop t1 req = true → SelunecraftV3Lemmas.can_drop t2 req = true) ∧
    (∀ tool r1 r2 : Nat, r1 ≤ r2 →
      SelunecraftV3Lemmas.can_drop tool r2 = true → SelunecraftV3Lemmas.can_drop tool r1 = true) :=
  SelunecraftV3Lemmas.tier_order_monotone

example : ∀ (tool_tier : Nat),
    SelunecraftV3Lemmas.can_drop tool_tier SelunecraftV3Lemmas.TIER_STARTER = true :=
  SelunecraftV3Lemmas.starter_drops_for_all_tools

example : SelunecraftV3Lemmas.can_drop SelunecraftV3Lemmas.TIER_WOOD SelunecraftV3Lemmas.TIER_STONE = false :=
  SelunecraftV3Lemmas.wood_cannot_drop_stone

example : SelunecraftV3Lemmas.can_drop SelunecraftV3Lemmas.TIER_WOOD SelunecraftV3Lemmas.TIER_MOONSTEEL = false :=
  SelunecraftV3Lemmas.wood_cannot_drop_moonsteel

example : ∀ (phase : Nat), phase < SelunecraftV3Lemmas.LUNAR_PHASES →
    SelunecraftV3Lemmas.advance_phase phase true = (phase + 1) % SelunecraftV3Lemmas.LUNAR_PHASES ∧
    SelunecraftV3Lemmas.advance_phase phase true < SelunecraftV3Lemmas.LUNAR_PHASES ∧
    SelunecraftV3Lemmas.advance_phase phase false = phase :=
  SelunecraftV3Lemmas.phase_clock_mod8

example : ∀ (start_phase n : Nat),
    SelunecraftV3Lemmas.phase_after_midnights start_phase n =
      (start_phase + n) % SelunecraftV3Lemmas.LUNAR_PHASES :=
  SelunecraftV3Lemmas.phase_step

example : ∀ (start_phase : Nat), start_phase < SelunecraftV3Lemmas.LUNAR_PHASES →
    SelunecraftV3Lemmas.phase_after_midnights start_phase SelunecraftV3Lemmas.LUNAR_PHASES = start_phase :=
  SelunecraftV3Lemmas.phase_period_8

example : ∀ (c : SelunecraftV3Lemmas.WorldClock),
    SelunecraftV3Lemmas.load_clock (SelunecraftV3Lemmas.save_clock c) = c :=
  SelunecraftV3Lemmas.phase_roundtrip

example : ∀ (c : SelunecraftV3Lemmas.WorldClock), c.phase < SelunecraftV3Lemmas.LUNAR_PHASES →
    (((c.tick_in_day + 1) % c.day_length = c.midnight_tick) →
      (SelunecraftV3Lemmas.step_clock c).phase = (c.phase + 1) % SelunecraftV3Lemmas.LUNAR_PHASES) ∧
    (((c.tick_in_day + 1) % c.day_length ≠ c.midnight_tick) →
      (SelunecraftV3Lemmas.step_clock c).phase = c.phase) :=
  SelunecraftV3Lemmas.clock_tick_midnight_only

example : SelunecraftV3Lemmas.phase_after_midnights 0 8 = 0 ∧
    SelunecraftV3Lemmas.phase_after_midnights 0 16 = 0 :=
  SelunecraftV3Lemmas.phase_16_midnights_witness

example : ∀ (c : SelunecraftV3Lemmas.WorldClock),
    (SelunecraftV3Lemmas.buggy_load_clock (SelunecraftV3Lemmas.save_clock c)).phase ≠ c.phase :=
  SelunecraftV3Lemmas.duplicate_transition_on_load_breaks_roundtrip

example : ∀ (seed : UInt64) (cfg : SelunecraftV3Lemmas.GenParamsConfig),
    cfg.generator_version = SelunecraftV3Lemmas.GEN_VERSION_V3 →
    cfg.datapack_digest = SelunecraftV3Lemmas.DEFAULT_DATAPACK_DIGEST →
    cfg.enable_noise_caves = true →
    cfg.enable_tunnels = true →
    cfg.enable_aquifers = true →
    cfg.eff_digest = cfg.default_eff_digest →
    SelunecraftV3Lemmas.effective_seed seed cfg = seed :=
  SelunecraftV3Lemmas.effective_seed_default_fast_path

example : ∀ (a b : UInt64),
    SelunecraftV3Lemmas.splitmix64 a = SelunecraftV3Lemmas.splitmix64 b → a = b :=
  SelunecraftV3Lemmas.splitmix64_injective

example : ∀ {α β : Type} [DecidableEq α] (f : α → β) (xs : List α) (k : α),
    k ∈ xs → SelunecraftV3Lemmas.lookup_assoc (xs.map (fun c => (c, f c))) k = some (f k) :=
  SelunecraftV3Lemmas.lookup_assoc_map_eq

example : ∀ {α β : Type} [DecidableEq α] (f : α → β) (xs ys : List α) (k : α),
    k ∈ xs → k ∈ ys →
    SelunecraftV3Lemmas.lookup_assoc (xs.map (fun c => (c, f c))) k =
      SelunecraftV3Lemmas.lookup_assoc (ys.map (fun c => (c, f c))) k :=
  SelunecraftV3Lemmas.chunk_gen_order_independent

example : ∀ (s1 s2 : UInt64) (c1 c2 : SelunecraftV3Lemmas.GenParamsConfig) (x1 x2 z1 z2 : Int),
    s1 = s2 → c1 = c2 → x1 = x2 → z1 = z2 →
    SelunecraftV3Lemmas.column_noise s1 c1 x1 z1 =
      SelunecraftV3Lemmas.column_noise s2 c2 x2 z2 :=
  SelunecraftV3Lemmas.column_noise_deterministic

example : ∀ (seed : UInt64) (cfg : SelunecraftV3Lemmas.GenParamsConfig)
    (xs ys : List (Int × Int)) (coord : Int × Int),
    coord ∈ xs → coord ∈ ys →
    SelunecraftV3Lemmas.lookup_assoc
      (xs.map (fun c => (c, SelunecraftV3Lemmas.column_noise seed cfg c.1 c.2))) coord =
    SelunecraftV3Lemmas.lookup_assoc
      (ys.map (fun c => (c, SelunecraftV3Lemmas.column_noise seed cfg c.1 c.2))) coord :=
  SelunecraftV3Lemmas.column_noise_order_independent

example :
    SelunecraftV3Lemmas.column_noise 1 SelunecraftV3Lemmas.defaultV3Config 0 0 ≠
      SelunecraftV3Lemmas.column_noise 2 SelunecraftV3Lemmas.defaultV3Config 0 0 ∧
    SelunecraftV3Lemmas.column_noise 1 { SelunecraftV3Lemmas.defaultV3Config with generator_version := 2 } 0 0 ≠
      SelunecraftV3Lemmas.column_noise 1 { SelunecraftV3Lemmas.defaultV3Config with generator_version := 3 } 0 0 ∧
    SelunecraftV3Lemmas.column_noise 1 { SelunecraftV3Lemmas.defaultV3Config with enable_noise_caves := false, pack_digest_lo := 0 } 0 0 ≠
      SelunecraftV3Lemmas.column_noise 1 { SelunecraftV3Lemmas.defaultV3Config with enable_noise_caves := false, pack_digest_lo := 1 } 0 0 ∧
    SelunecraftV3Lemmas.column_noise 1 { SelunecraftV3Lemmas.defaultV3Config with datapack_digest := "custom-v3", pack_digest_lo := 0 } 0 0 ≠
      SelunecraftV3Lemmas.column_noise 1 { SelunecraftV3Lemmas.defaultV3Config with datapack_digest := "custom-v3", pack_digest_lo := 1 } 0 0 ∧
    SelunecraftV3Lemmas.column_noise 1 SelunecraftV3Lemmas.defaultV3Config 0 0 ≠
      SelunecraftV3Lemmas.column_noise 1 SelunecraftV3Lemmas.defaultV3Config (-1) 0 ∧
    SelunecraftV3Lemmas.column_noise 1 SelunecraftV3Lemmas.defaultV3Config 0 0 ≠
      SelunecraftV3Lemmas.column_noise 1 SelunecraftV3Lemmas.defaultV3Config 0 1 :=
  SelunecraftV3Lemmas.column_noise_sensitivity_witness

-- Pinned statement-signature bindings for ALL 9 Jenevelle v3 policy-kernel theorems:
example : ∀ {durable ceiling next : Nat},
    JenevelleV3.nextRevision durable ceiling = some next →
    durable < next ∧ next ≤ ceiling :=
  JenevelleV3.nextRevisionBounded

example : ∀ (ceiling : Nat),
    JenevelleV3.nextRevision ceiling ceiling = none :=
  JenevelleV3.nextRevisionAtCeiling

example : ∀ {current completed durable : Nat},
    completed < current →
    ¬ JenevelleV3.remainingWriteCanClear current completed durable :=
  JenevelleV3.staleAckKeepsIntent

example : ∀ {outstanding : Nat},
    outstanding ≤ 4 →
    JenevelleV3.admitWorker outstanding ≤ 4 :=
  JenevelleV3.admitWorkerBounded

example : ∀ (outstanding : Nat),
    JenevelleV3.timeOutWorker outstanding 2 = (0, false) :=
  JenevelleV3.thirdTimeoutDrains

example : ∀ {cueActive categoryActive categoryLimit priority : Nat},
    1 ≤ cueActive →
    ¬ JenevelleV3.admitVoice cueActive 1 categoryActive categoryLimit priority :=
  JenevelleV3.priorityRespectsHurtCap

example : ∀ {cueActive cueLimit categoryActive categoryLimit priority : Nat},
    priority < 10 →
    categoryLimit ≤ categoryActive →
    ¬ JenevelleV3.admitVoice cueActive cueLimit categoryActive categoryLimit priority :=
  JenevelleV3.ordinaryRespectsCategoryCap

example : ∀ {capacity offset count : Nat},
    JenevelleV3.uploadFits capacity offset count →
    offset + count ≤ capacity :=
  JenevelleV3.uploadEndBound

example : ∀ {host generation incomingHost incomingGeneration : Nat},
    generation ≠ incomingGeneration →
    ¬ JenevelleV3.acceptHandle host generation incomingHost incomingGeneration :=
  JenevelleV3.staleHandleRefused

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
#print axioms EcdsaAlgebra.ecdsa_sign_verify_correct
#print axioms EcdsaAlgebra.ecdsa_sign_verify_witness_n67
#print axioms EcdsaAlgebra.ecdsa_sign_verify_drop_s_ne_zero
#print axioms EcdsaAlgebra.ecdsa_malleability_equiv
#print axioms EcdsaAlgebra.strict_low_s_exclusive
#print axioms EcdsaAlgebra.origin_not_onCurveProj
#print axioms EcdsaAlgebra.rcbGenAdd_onCurveProj
#print axioms EcdsaAlgebra.rcbGenAdd_z_ne_zero_chord
#print axioms EcdsaAlgebra.rcbGenAdd_z_ne_zero_tangent
#print axioms EcdsaAlgebra.rcb_a0_complete_add
#print axioms EcdsaAlgebra.rcb_a0_double
#print axioms EcdsaAlgebra.rcb_am3_complete_add
#print axioms EcdsaAlgebra.rcb_am3_double
#print axioms EcdsaAlgebra.rcb_mixed_add_finite_q
#print axioms EcdsaAlgebra.f79_curve_y_ne_zero
#print axioms EcdsaAlgebra.f79_a0_witness
#print axioms EcdsaAlgebra.f79_am3_witness
#print axioms EcdsaAlgebra.secp256k1_p_prime
#print axioms EcdsaAlgebra.p256_p_prime
#print axioms EcdsaAlgebra.secp256k1_no_two_torsion
#print axioms EcdsaAlgebra.p256_no_two_torsion
#print axioms EcdsaAlgebra.secp256k1_rcb_complete_add
#print axioms EcdsaAlgebra.secp256k1_rcb_double
#print axioms EcdsaAlgebra.secp256k1_generator_witness
#print axioms EcdsaAlgebra.p256_rcb_complete_add
#print axioms EcdsaAlgebra.p256_rcb_double
#print axioms EcdsaAlgebra.p256_generator_witness
#print axioms EcdsaAlgebra.ecdsa_key_binding_r_ne_zero
#print axioms EcdsaAlgebra.nonce_reuse_extracts_key
#print axioms EcdsaAlgebra.ecdsa_sign_then_verify_curve_group
#print axioms EcdsaAlgebra.ecdsa_sign_then_verify_f79_curve_group
#print axioms EcdsaAlgebra.lowSZMod_algebraic_laws
#print axioms EcdsaAlgebra.ecdsa_verify_lowSZMod_equiv
#print axioms EcdsaAlgebra.mbt_p256_rcb_add_eq_alg4
#print axioms EcdsaAlgebra.mbt_secp_rcb_add_eq_alg7
#print axioms EcdsaAlgebra.mutAdd_fails_onCurveProj_secp256k1
#print axioms EcdsaAlgebra.audit_drop_no2_identity_fails
#print axioms EcdsaAlgebra.invFermat_two_real_primes
#print axioms EcdsaAlgebra.domain_constants_limbs_verified
#print axioms SilverfireFieldBV.secp256k1_2_261_mod_p
#print axioms SilverfireFieldBV.secp256k1_fe9_mul_no_u64_overflow
#print axioms SilverfireFieldBV.p256_solinas_word_identity
#print axioms SilverfireFieldBV.p256_solinas_16word_matrix_sound
#print axioms SilverfireFieldBV.mont_p256_constants_valid
#print axioms SilverfireFieldBV.mont_n256_constants_valid
#print axioms SilverfireFieldBV.mont_nk1_constants_valid
#print axioms SilverfireFieldBV.mont_pk1_m0inv32_valid
#print axioms SilverfireFieldBV.mont_redc_sound
#print axioms SilverfireFieldBV.low_s_range_and_negation
#print axioms SilverfireFieldBV.ct_select_u64_and_or
#print axioms SilverfireFieldBV.ct_select_u64_xor
#print axioms SilverfireFieldBV.ct_select_u64_forms_equiv
#print axioms SilverfireFieldBV.u64_add_carry_bv
#print axioms SilverfireFieldBV.sbb_borrow_bit_u64_exact
#print axioms SilverfireFieldBV.adc_carry_bit_u64_exact
#print axioms SilverfireFieldBV.fe9_is_zero_mask_u64_exact
#print axioms SilverfireFieldBV.silverfire_adc_u64_exact
#print axioms SilverfireFieldBV.silverfire_fe9_limb29_no_overflow
#print axioms SilverfireFieldBV.ciosMul_sound
#print axioms SilverfireFieldBV.ciosMul_p_k1_sound
#print axioms SilverfireFieldBV.ciosMul_n_k1_sound
#print axioms SilverfireFieldBV.ciosMul_p_256_sound
#print axioms SilverfireFieldBV.ciosMul_n_256_sound
#print axioms SilverfireFieldBV.ciosMul_drop_t8_fails
#print axioms SilverfireFieldBV.fe9_secp_reduce_d17_sound
#print axioms SilverfireFieldBV.fe9_secp_reduce_d17_mutate_31264_fails
#print axioms SilverfireFieldBV.fe9_p256_solinas_stages345_sound
#print axioms SilverfireFieldBV.fe9_p256_reduce_d17_sound
#print axioms SilverfireFieldBV.fe9_p256_reduce_d17_mutate_add1_fails
#print axioms CardanoConway.conway_global_ada_conserved_valid
#print axioms CardanoConway.conway_global_ada_conserved_collateral
#print axioms CardanoConway.conway_multiasset_conserved
#print axioms CardanoConway.conway_epoch_refund_conserved
#print axioms CardanoConway.ratify_threshold_exact_rat
#print axioms CardanoConway.ratify_zero_denom_rejected
#print axioms CardanoConway.ratify_zero_thresh_accepted
#print axioms CardanoConway.ratify_two_thirds_u64_overflow_witness
#print axioms CardanoConway.delaying_action_isolation
#print axioms CardanoConway.forest_prune_single_refund
#print axioms CardanoConway.utxo_frame_preserves_pure_refs_valid
#print axioms CardanoConway.utxo_frame_preserves_pure_refs_collateral
#print axioms WasmSigningAlgebra.secp256k1_n_prime
#print axioms WasmSigningAlgebra.widened_384_scalar_bounds_secp256k1
#print axioms WasmSigningAlgebra.scalar_blind_equality
#print axioms WasmSigningAlgebra.projective_scale_equality
#print axioms WasmSigningAlgebra.inverse_blind_equality
#print axioms WasmSigningAlgebra.masked_ecdsa_equation
#print axioms WasmSigningAlgebra.bip340_reduced_nonce_parity_invariance
#print axioms SelunecraftV3Lemmas.bits_for_sound
#print axioms SelunecraftV3Lemmas.palette_roundtrip
#print axioms SelunecraftV3Lemmas.pack_unpack_roundtrip
#print axioms SelunecraftV3Lemmas.tier_order_monotone
#print axioms SelunecraftV3Lemmas.phase_clock_mod8
#print axioms SelunecraftV3Lemmas.effective_seed_default_fast_path
#print axioms SelunecraftV3Lemmas.splitmix64_injective
#print axioms SelunecraftV3Lemmas.column_noise_order_independent
#print axioms JenevelleV3.nextRevisionBounded
#print axioms JenevelleV3.nextRevisionAtCeiling
#print axioms JenevelleV3.staleAckKeepsIntent
#print axioms JenevelleV3.admitWorkerBounded
#print axioms JenevelleV3.thirdTimeoutDrains
#print axioms JenevelleV3.priorityRespectsHurtCap
#print axioms JenevelleV3.ordinaryRespectsCategoryCap
#print axioms JenevelleV3.uploadEndBound
#print axioms JenevelleV3.staleHandleRefused
#print axioms scene_graph.inv_all_holds
#print axioms animation_transition.inv_all_holds
#print axioms worker_reply.inv_all_holds
#print axioms renderer_backend.inv_all_holds
#print axioms renderer_recovery.inv_all_holds
#print axioms arena_ownership.inv_all_holds
#print axioms renderer_generation.inv_all_holds
#print axioms glb_accessor.inv_all_holds
#print axioms review_identity.inv_all_holds
#print axioms review_gate.inv_all_holds
#print axioms job_settlement.inv_all_holds
#print axioms publication_evidence.inv_all_holds
#print axioms atomic_publication.inv_all_holds
#print axioms hot_reload.inv_all_holds
#print axioms JenevelleV4.sliceFitsSound
#print axioms JenevelleV4.sliceFits_refuses_align_65537
#print axioms JenevelleV4.slabSubsliceSound
#print axioms JenevelleV4.backendSelectAllBranches
#print axioms JenevelleV4.glbAccessorRefusesOverrun
#print axioms JenevelleV4.reviewIdentityRefusesMismatch
#print axioms JenevelleV4.publishCasStepBounded
#print axioms JenevelleV4.rollbackCasStepBounded
#print axioms JenevelleV4.hotReloadRefusesStaleOrUnverified
