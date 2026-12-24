#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:${MOON_HOME:-$HOME/.moon}/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"
export LC_ALL=C TZ=UTC

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MAX_STEPS="${MAX_STEPS:-40}"
MAX_SAMPLES="${MAX_SAMPLES:-3000}"
SEED="${SEED:-7}"
OUT_JSON="${OUT_JSON:-}"

# Format: mod|ordered_checks|witness|mutant_specs (comma-separated mutant_stem:target_inv)
MODELS=(
  "material_admission|inv_invalid_material_never_activates,inv_material_bytes_are_canonical,inv_binding_matches_full_key,inv_all|wit_material_admission|admit_unsupported_extension:inv_invalid_material_never_activates,pack_in_input_order:inv_material_bytes_are_canonical,drop_binding_generation:inv_binding_matches_full_key"
  "light_budget|inv_light_selection_is_bounded_and_stable,inv_oversized_shadow_is_refused,inv_shadow_writes_precede_reads,inv_all|wit_light_budget|break_light_tie_by_arrival:inv_light_selection_is_bounded_and_stable,accept_one_extra_shadow_slice:inv_oversized_shadow_is_refused,schedule_shadow_read_before_write:inv_shadow_writes_precede_reads"
  "environment_publication|inv_active_environment_is_complete,inv_absent_hdr_uses_analytic_environment,inv_oversized_environment_bake_is_refused,inv_all|wit_environment_publication|activate_old_environment_generation:inv_active_environment_is_complete,choose_blank_environment:inv_absent_hdr_uses_analytic_environment,allocate_over_budget_environment:inv_oversized_environment_bake_is_refused"
  "post_graph|inv_selected_profile_is_supported,inv_post_reads_final_resolve,inv_graph_refuses_invalid_edges,inv_targets_share_generation,inv_all|wit_post_graph|ignore_format_renderability:inv_selected_profile_is_supported,use_opaque_resolve_as_final:inv_post_reads_final_resolve,admit_attachment_feedback:inv_graph_refuses_invalid_edges,activate_stale_target_set:inv_targets_share_generation"
  "capture_pair|inv_compared_capture_has_matching_identity,inv_sealed_tolerance_uses_reference_envelope,inv_all|wit_capture_pair|omit_capture_color_profile:inv_compared_capture_has_matching_identity,omit_cross_renderer_pair:inv_sealed_tolerance_uses_reference_envelope"
  "gpu_lifecycle|inv_recovery_preserves_snapshot,inv_submitted_handles_are_current,inv_startup_fallback_replaces_bound_canvas,inv_all|wit_gpu_lifecycle|reset_clip_during_recovery:inv_recovery_preserves_snapshot,submit_retired_generation:inv_submitted_handles_are_current,reuse_webgpu_canvas_at_startup:inv_startup_fallback_replaces_bound_canvas"
  "cloud_evidence|inv_hardware_claim_has_observed_facts,inv_no_eligible_run_has_inconclusive_verdict,inv_invalid_credentials_block_unstarted_rows,inv_cloud_class_matches_observed_renderer,inv_terminal_matrix_keeps_all_cases,inv_all|wit_cloud_evidence|accept_hardware_without_graphics_record:inv_hardware_claim_has_observed_facts,promote_software_to_native_pass:inv_no_eligible_run_has_inconclusive_verdict,request_session_without_credentials:inv_invalid_credentials_block_unstarted_rows,classify_from_requested_gpu:inv_cloud_class_matches_observed_renderer,drop_timed_out_matrix_row:inv_terminal_matrix_keeps_all_cases"
  "progressive_startup|inv_gpu_work_follows_hydration,inv_all|wit_progressive_startup|fetch_shader_before_hydration:inv_gpu_work_follows_hydration"
  "evidence_gate|inv_evidence_scope_is_preserved,inv_all|wit_evidence_gate|promote_model_receipt_to_implementation:inv_evidence_scope_is_preserved"
)

MODE="${1:-all}"

total_models=0
total_witnesses=0
total_mutants=0
killed_mutants=0
failures=0

for entry in "${MODELS[@]}"; do
  IFS='|' read -r mod checks witness muts <<< "${entry}"
  mod_dir="${SCRIPT_DIR}/${mod}"
  src="${mod_dir}/${mod}.qnt"
  ir="${mod_dir}/${mod}.ir.json"
  total_models=$((total_models + 1))

  if [[ "${MODE}" == "all" || "${MODE}" == "compile" ]]; then
    quint compile --target json --flatten=false --main "${mod}" \
      --init init --step step --invariant "${checks}" \
      "${src}" > "${ir}"
  fi

  if [[ "${MODE}" == "all" || "${MODE}" == "verify" ]]; then
    # 1. Typecheck base model
    if ! out="$(quint typecheck "${src}" 2>&1)"; then
      echo "FAIL typecheck ${mod}: ${out}" >&2
      failures=$((failures + 1))
      continue
    fi

    # 2. Positive safety check on every invariant and inv_all
    IFS=',' read -ra chk_arr <<< "${checks}"
    for inv in "${chk_arr[@]}"; do
      if ! out="$(quint run --main "${mod}" --init init --step step --invariant "${inv}" \
          --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${src}" 2>&1)"; then
        echo "FAIL safety ${mod}.${inv}: ${out}" >&2
        failures=$((failures + 1))
      fi
    done

    # 3. Reachability witness check via negated witness invariant (must return counterexample, rc=1)
    set +e
    neg_out="$(quint run --main "${mod}" --init init --step step --invariant "not_${witness}" \
        --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${src}" 2>&1)"
    neg_rc=$?
    set -e
    if [[ ${neg_rc} -ne 1 ]] || ! grep -q '\[violation\]' <<< "${neg_out}"; then
      echo "FAIL witness ${mod} (not_${witness}) rc=${neg_rc}: ${neg_out}" >&2
      failures=$((failures + 1))
    else
      total_witnesses=$((total_witnesses + 1))
    fi

    # 4. Strict single-fault mutant checks
    IFS=',' read -ra mut_arr <<< "${muts}"
    for mspec in "${mut_arr[@]}"; do
      IFS=':' read -r mstem target_inv <<< "${mspec}"
      mfile="${mod_dir}/mutants/${mstem}.qnt"
      total_mutants=$((total_mutants + 1))

      if ! mout="$(quint typecheck "${mfile}" 2>&1)"; then
        echo "FAIL mutant-typecheck ${mod}/${mstem}: ${mout}" >&2
        failures=$((failures + 1))
        continue
      fi

      # 4a. Target invariant MUST violate with [violation] (counterexample, rc=1)
      set +e
      viol_out="$(quint run --main "${mod}" --init init --step step --invariant "${target_inv}" \
          --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${mfile}" 2>&1)"
      viol_rc=$?
      set -e
      if [[ ${viol_rc} -ne 1 ]] || ! grep -q '\[violation\]' <<< "${viol_out}" || grep -q 'error: \[QNT' <<< "${viol_out}"; then
        echo "FAIL mutant-target ${mod}/${mstem} (${target_inv}) rc=${viol_rc}: ${viol_out}" >&2
        failures=$((failures + 1))
        continue
      fi

      # 4b. Aggregate inv_all MUST also violate with [violation] (counterexample, rc=1)
      set +e
      all_out="$(quint run --main "${mod}" --init init --step step --invariant inv_all \
          --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${mfile}" 2>&1)"
      all_rc=$?
      set -e
      if [[ ${all_rc} -ne 1 ]] || ! grep -q '\[violation\]' <<< "${all_out}" || grep -q 'error: \[QNT' <<< "${all_out}"; then
        echo "FAIL mutant-inv-all ${mod}/${mstem} rc=${all_rc}: ${all_out}" >&2
        failures=$((failures + 1))
        continue
      fi

      # 4c. Every non-target atomic invariant MUST hold (strict single-fault isolation)
      iso_ok=1
      for other_inv in "${chk_arr[@]}"; do
        if [[ "${other_inv}" == "${target_inv}" || "${other_inv}" == "inv_all" ]]; then
          continue
        fi
        if ! iso_out="$(quint run --main "${mod}" --init init --step step --invariant "${other_inv}" \
            --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${mfile}" 2>&1)"; then
          echo "FAIL mutant-isolation ${mod}/${mstem} unexpectedly broke ${other_inv}: ${iso_out}" >&2
          failures=$((failures + 1))
          iso_ok=0
        fi
      done
      if [[ ${iso_ok} -eq 1 ]]; then
        killed_mutants=$((killed_mutants + 1))
      fi
    done

    echo "OK model=${mod} checks=${#chk_arr[@]} witness=${witness} mutants=${#mut_arr[@]}"
  fi
done

echo "SUMMARY models=${total_models} witnesses=${total_witnesses} mutants=${killed_mutants}/${total_mutants} failures=${failures}"
if [[ ${failures} -ne 0 ]]; then
  exit 1
fi
