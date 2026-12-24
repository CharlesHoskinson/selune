#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:${MOON_HOME:-$HOME/.moon}/bin:$HOME/.elan/bin:$PATH"
export LC_ALL=C TZ=UTC

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IR_DIR="${SCRIPT_DIR}/ir"
MUT_DIR="${SCRIPT_DIR}/mutants"
mkdir -p "${IR_DIR}" "${MUT_DIR}"

MAX_STEPS="${MAX_STEPS:-30}"
MAX_SAMPLES="${MAX_SAMPLES:-2000}"
SEED="${SEED:-7}"

# Format: model|ordered_checks|witness|mutant_specs (comma-separated defect:inv_name)
MODELS=(
  "scene_graph|inv_acyclic,inv_known_parents,inv_all|wit_reparent_committed|1:inv_acyclic,2:inv_known_parents"
  "animation_transition|inv_guarded_start,inv_blend_schedule,inv_all|wit_transition_completed|1:inv_guarded_start,2:inv_blend_schedule"
  "worker_reply|inv_valid_generation,inv_not_cancelled,inv_queue_bounded,inv_all|wit_valid_reply|1:inv_valid_generation,2:inv_not_cancelled,3:inv_queue_bounded"
  "renderer_backend|inv_ordered_selection,inv_static_fallback_ready,inv_all|wit_fallback_chain|1:inv_ordered_selection,2:inv_static_fallback_ready"
  "renderer_recovery|inv_snapshot_preserved,inv_generation_invalidated,inv_all|wit_recovered_snapshot|1:inv_snapshot_preserved,2:inv_generation_invalidated"
  "arena_ownership|inv_immutable_while_leased,inv_generation_fenced,inv_all|wit_publish_and_retire|1:inv_immutable_while_leased,2:inv_generation_fenced"
  "renderer_generation|inv_handle_generation,inv_envelope_validated,inv_all|wit_post_recovery_draw|1:inv_handle_generation,2:inv_envelope_validated"
  "glb_accessor|inv_valid_envelope,inv_accessor_within_view,inv_accessor_aligned,inv_all|wit_glb_admitted|1:inv_valid_envelope,2:inv_accessor_within_view,3:inv_accessor_aligned"
  "review_identity|inv_scene_identity_match,inv_clip_identity_match,inv_all|wit_current_evidence_attached|1:inv_scene_identity_match,2:inv_clip_identity_match"
  "review_gate|inv_stage_evidence_current,inv_human_final_approval,inv_all|wit_polish_approved|1:inv_stage_evidence_current,2:inv_human_final_approval"
  "job_settlement|inv_no_cancelled_settlement,inv_no_superseded_settlement,inv_single_terminal_result,inv_all|wit_settled_after_retry|1:inv_no_cancelled_settlement,2:inv_no_superseded_settlement,3:inv_single_terminal_result"
  "publication_evidence|inv_validation_required,inv_payload_identity_bound,inv_all|wit_validated_publication|1:inv_validation_required,2:inv_payload_identity_bound"
  "atomic_publication|inv_no_partial_active,inv_single_step_advance,inv_all|wit_atomic_advance_and_cas_reject|1:inv_no_partial_active,2:inv_single_step_advance"
  "hot_reload|inv_no_stale_ticket_replace,inv_active_digest_verified,inv_all|wit_hot_reload_activated|1:inv_no_stale_ticket_replace,2:inv_active_digest_verified"
)

MODE="${1:-all}"

total_models=0
total_mutants=0
total_witnesses=0
failures=0

for entry in "${MODELS[@]}"; do
  IFS='|' read -r mod checks witness muts <<< "${entry}"
  src="${SCRIPT_DIR}/${mod}.qnt"
  ir="${IR_DIR}/${mod}.ir.json"
  total_models=$((total_models + 1))

  if [[ "${MODE}" == "all" || "${MODE}" == "generate" ]]; then
    # Compile raw IR with ordered invariants
    quint compile --target json --flatten=false --main "${mod}" \
      --init init --step step --invariant "${checks}" \
      "${src}" > "${ir}"

    # Generate focused single-fault mutants keeping the same module name
    IFS=',' read -ra mut_arr <<< "${muts}"
    for mspec in "${mut_arr[@]}"; do
      IFS=':' read -r dcode invname <<< "${mspec}"
      mfile="${MUT_DIR}/${mod}_${invname}.qnt"
      sed "s/^  pure val defect = 0$/  pure val defect = ${dcode}/" "${src}" > "${mfile}"
    done
  fi

  if [[ "${MODE}" == "all" || "${MODE}" == "verify" ]]; then
    # 1. Typecheck base model
    if ! out="$(quint typecheck "${src}" 2>&1)"; then
      echo "FAIL typecheck ${mod}: ${out}" >&2
      failures=$((failures + 1))
      continue
    fi

    # 2. Positive safety check on all invariants
    if ! out="$(quint run --main "${mod}" --init init --step step --invariant inv_all \
        --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${src}" 2>&1)"; then
      echo "FAIL safety ${mod}: ${out}" >&2
      failures=$((failures + 1))
      continue
    fi

    # 3. Reachability witness check via negated witness invariant (must return counterexample, rc=1)
    set +e
    neg_out="$(quint run --main "${mod}" --init init --step step --invariant "not_${witness}" \
        --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${src}" 2>&1)"
    neg_rc=$?
    set -e
    if [[ ${neg_rc} -ne 1 ]] || ! grep -q '\[violation\]' <<< "${neg_out}"; then
      echo "FAIL witness-neg ${mod} (not_${witness}) rc=${neg_rc}: ${neg_out}" >&2
      failures=$((failures + 1))
      continue
    fi
    total_witnesses=$((total_witnesses + 1))

    # 4. Mutant checks (strict single-fault isolation)
    IFS=',' read -ra mut_arr <<< "${muts}"
    IFS=',' read -ra chk_arr <<< "${checks}"
    for mspec in "${mut_arr[@]}"; do
      IFS=':' read -r dcode invname <<< "${mspec}"
      mfile="${MUT_DIR}/${mod}_${invname}.qnt"
      total_mutants=$((total_mutants + 1))

      if ! mout="$(quint typecheck "${mfile}" 2>&1)"; then
        echo "FAIL mutant-typecheck ${mod}_${invname}: ${mout}" >&2
        failures=$((failures + 1))
        continue
      fi

      # Target invariant MUST be violated (counterexample, rc=1)
      set +e
      viol_out="$(quint run --main "${mod}" --init init --step step --invariant "${invname}" \
          --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${mfile}" 2>&1)"
      viol_rc=$?
      set -e
      if [[ ${viol_rc} -ne 1 ]] || ! grep -q '\[violation\]' <<< "${viol_out}"; then
        echo "FAIL mutant-target ${mod}_${invname} rc=${viol_rc}: ${viol_out}" >&2
        failures=$((failures + 1))
        continue
      fi

      # Non-target atomic invariants MUST hold (strict single-fault isolation)
      for other_inv in "${chk_arr[@]}"; do
        if [[ "${other_inv}" == "${invname}" || "${other_inv}" == "inv_all" ]]; then
          continue
        fi
        if ! iso_out="$(quint run --main "${mod}" --init init --step step --invariant "${other_inv}" \
            --max-steps "${MAX_STEPS}" --max-samples "${MAX_SAMPLES}" --seed "${SEED}" "${mfile}" 2>&1)"; then
          echo "FAIL mutant-isolation ${mod}_${invname} unexpectedly broke ${other_inv}: ${iso_out}" >&2
          failures=$((failures + 1))
        fi
      done
    done
    echo "OK model=${mod} witness=${witness} mutants=${#mut_arr[@]}"
  fi
done

echo "SUMMARY models=${total_models} witnesses=${total_witnesses} mutants=${total_mutants} failures=${failures}"
if [[ ${failures} -ne 0 ]]; then
  exit 1
fi
