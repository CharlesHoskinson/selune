#!/usr/bin/env bash
# V032-H-041: Bounded Protocol Controls & Adversarial Quint Runner
# Pure bash + quint + jq + sha256sum (zero Python).
# Runs CustodyWalAnchor, VaultSplitFfiProtocol, and silverfire_multicore with
# pinned seeds, 2,000 traces x <=20 steps on every safe model, explicit action
# witness reachability checks, and deterministic defect negative controls
# refuting their target invariant within <= 5 transitions.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_PATH="${ROOT_DIR}/receipts/quint-controls-v032.json"
MAX_SAMPLES=2000
MAX_STEPS=20
CONTROL_MAX_STEPS=5
CHECK_PATHS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out)
      OUT_PATH="$2"
      shift 2
      ;;
    --check-path)
      CHECK_PATHS+=("$2")
      shift 2
      ;;
    --help|-h)
      echo "Usage: $0 [--out PATH] [--check-path REPO_REL_PATH]..."
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

if [[ -e "/run/user/1000/disk-governor/STOP" ]]; then
  echo "ERROR: /run/user/1000/disk-governor/STOP exists; aborting Quint run." >&2
  exit 1
fi

for req_bin in quint jq sha256sum; do
  if ! command -v "${req_bin}" >/dev/null 2>&1; then
    echo "ERROR: required tool '${req_bin}' not found on PATH." >&2
    exit 1
  fi
done

run_scoped() {
  if [[ "${SELUNE_INSIDE_CAPPED_SCOPE:-0}" == "1" ]]; then
    "$@"
  elif command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- true >/dev/null 2>&1; then
    systemd-run --user --scope -p MemoryMax=16G -p MemorySwapMax=2G -- "$@"
  else
    "$@"
  fi
}

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/selune-quint-controls-XXXXXX")"
cleanup() {
  if [[ -n "${TMP_DIR:-}" && -d "${TMP_DIR}" ]]; then
    rm -rf "${TMP_DIR:?}"
  fi
}
trap cleanup EXIT

# Validate any explicit --check-path arguments against the changed-path map
# (fail closed if a stateful FFI, durable custody, or worker-ownership path has no mapped model).
resolve_model_for_path() {
  local p="$1"
  case "${p}" in
    libs/crypto_custody/*|spec/CustodyWalAnchor.qnt)
      echo "CustodyWalAnchor"
      ;;
    libs/crypto_ffi/csrc/*|libs/crypto_ffi/*|ffi/c/*|spec/VaultSplitFfiProtocol.qnt)
      echo "VaultSplitFfiProtocol"
      ;;
    libs/silverfire_mt/*|libs/silverfire_mt_web/*|models/quint/silverfire_multicore.qnt)
      echo "silverfire_multicore"
      ;;
    *)
      echo ""
      ;;
  esac
}

if [[ ${#CHECK_PATHS[@]} -gt 0 ]]; then
  for cp in "${CHECK_PATHS[@]}"; do
    mapped="$(resolve_model_for_path "${cp}")"
    if [[ -z "${mapped}" ]]; then
      echo "ERROR: affected path '${cp}' lacks a mapped bounded protocol model!" >&2
      exit 1
    fi
  done
fi

QUINT_VERSION="$(quint --version 2>/dev/null | tr -d '\r\n')"
GENERATED_AT_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
GIT_HEAD="$(git -C "${ROOT_DIR}" rev-parse HEAD 2>/dev/null || echo unknown)"

# Helper: run one safe model (typecheck + quint test + quint run 2000x20 + witnesses)
# Outputs JSON object for the model to "$out_json".
run_safe_model() {
  local model_id="$1"
  local rel_file="$2"
  local safe_mod="$3"
  local invariant="$4"
  local seed="$5"
  local witnesses_csv="$6"
  local out_json="$7"
  local full_file="${ROOT_DIR}/${rel_file}"

  if [[ ! -f "${full_file}" ]]; then
    echo "ERROR: Quint model file missing: ${rel_file}" >&2
    exit 1
  fi
  local file_sha
  file_sha="$(sha256sum "${full_file}" | awk '{print $1}')"

  echo "  [safe] ${model_id} (${rel_file} :: ${safe_mod}, ${MAX_SAMPLES}x${MAX_STEPS}, seed=${seed})"
  run_scoped quint typecheck "${full_file}" >"${TMP_DIR}/${model_id}_typecheck.log" 2>&1

  local test_log="${TMP_DIR}/${model_id}_test.log"
  run_scoped quint test --main="${safe_mod}" --seed="${seed}" "${full_file}" >"${test_log}" 2>&1
  local unit_passed
  unit_passed="$(grep -Eo '[0-9]+ passing' "${test_log}" | awk '{print $1}' | tail -n 1 || echo 0)"
  if [[ -z "${unit_passed}" || "${unit_passed}" -lt 1 ]]; then
    echo "ERROR: ${model_id} (${safe_mod}) reported 0 passing deterministic tests!" >&2
    cat "${test_log}" >&2
    exit 1
  fi

  IFS=',' read -r -a wit_arr <<<"${witnesses_csv}"
  local run_log="${TMP_DIR}/${model_id}_safe_run.log"
  run_scoped quint run "${full_file}" \
    --main="${safe_mod}" \
    --invariant="${invariant}" \
    --max-samples="${MAX_SAMPLES}" \
    --max-steps="${MAX_STEPS}" \
    --seed="${seed}" \
    --verbosity=2 \
    --witnesses "${wit_arr[@]}" >"${run_log}" 2>&1

  if grep -q "error: \[QNT" "${run_log}"; then
    echo "ERROR: Quint tool error on ${model_id}!" >&2
    cat "${run_log}" >&2
    exit 1
  fi
  if ! grep -q "\[ok\] No violation found" "${run_log}"; then
    echo "ERROR: Safe model ${model_id} failed invariant ${invariant}!" >&2
    tail -n 40 "${run_log}" >&2
    exit 1
  fi

  local wit_jsonl="${TMP_DIR}/${model_id}_witnesses.jsonl"
  : > "${wit_jsonl}"
  for w in "${wit_arr[@]}"; do
    local obs
    obs="$(grep -Eo "^${w} was observed in [0-9]+ trace" "${run_log}" | awk '{print $5}' | tail -n 1 || echo 0)"
    if [[ -z "${obs}" || "${obs}" -lt 1 ]]; then
      echo "ERROR: Witness '${w}' had 0 observed traces in ${model_id}!" >&2
      grep "was observed in" "${run_log}" >&2 || true
      exit 1
    fi
    jq -cn --arg name "${w}" --argjson observed "${obs}" '{name: $name, observed_traces: $observed}' >> "${wit_jsonl}"
  done

  jq -n \
    --arg id "${model_id}" \
    --arg file "${rel_file}" \
    --arg sha256 "${file_sha}" \
    --arg safe_module "${safe_mod}" \
    --arg invariant "${invariant}" \
    --arg seed "${seed}" \
    --argjson max_samples "${MAX_SAMPLES}" \
    --argjson max_steps "${MAX_STEPS}" \
    --argjson unit_tests_passed "${unit_passed}" \
    --slurpfile witnesses "${wit_jsonl}" \
    '{
      model_id: $id,
      file: $file,
      sha256: $sha256,
      safe_module: $safe_module,
      invariant: $invariant,
      seed: $seed,
      max_samples: $max_samples,
      max_steps: $max_steps,
      safe_status: "passed",
      unit_tests_passed: $unit_tests_passed,
      witnesses: $witnesses
    }' > "${out_json}"
}

# Helper: run one <=5-step defect negative control.
# Verifies exit code 1 + [violation] (never a QNT syntax error) + steps <= CONTROL_MAX_STEPS.
run_defect_control() {
  local model_id="$1"
  local rel_file="$2"
  local ctrl_mod="$3"
  local invariant="$4"
  local seed="$5"
  local has_det_test="$6"
  local out_jsonl="$7"
  local full_file="${ROOT_DIR}/${rel_file}"

  local det_passed=0
  if [[ "${has_det_test}" == "yes" ]]; then
    local dt_log="${TMP_DIR}/${model_id}_${ctrl_mod}_dtest.log"
    run_scoped quint test --main="${ctrl_mod}" --seed="${seed}" "${full_file}" >"${dt_log}" 2>&1
    det_passed="$(grep -Eo '[0-9]+ passing' "${dt_log}" | awk '{print $1}' | tail -n 1 || echo 0)"
    if [[ -z "${det_passed}" || "${det_passed}" -lt 1 ]]; then
      echo "ERROR: Deterministic negative-control test failed in ${ctrl_mod}!" >&2
      cat "${dt_log}" >&2
      exit 1
    fi
  fi

  local ctrl_log="${TMP_DIR}/${model_id}_${ctrl_mod}_run.log"
  local rc=0
  run_scoped quint run "${full_file}" \
    --main="${ctrl_mod}" \
    --invariant="${invariant}" \
    --max-samples="${MAX_SAMPLES}" \
    --max-steps="${CONTROL_MAX_STEPS}" \
    --seed="${seed}" >"${ctrl_log}" 2>&1 || rc=$?

  if grep -q "error: \[QNT" "${ctrl_log}"; then
    echo "ERROR: Tool/syntax error in negative control ${ctrl_mod} (not a valid refutation)!" >&2
    cat "${ctrl_log}" >&2
    exit 1
  fi
  if [[ "${rc}" -ne 1 ]] || ! grep -q "\[violation\] Found an issue" "${ctrl_log}"; then
    echo "ERROR: Negative control ${ctrl_mod} FAILED to refute ${invariant} within <= ${CONTROL_MAX_STEPS} transitions (rc=${rc})!" >&2
    tail -n 30 "${ctrl_log}" >&2
    exit 1
  fi

  local steps
  steps="$(grep -Eo '^\[State [0-9]+\]' "${ctrl_log}" | sed -E 's/\[State ([0-9]+)\]/\1/' | sort -n | tail -n 1 || echo 0)"
  if [[ -z "${steps}" || "${steps}" -lt 1 || "${steps}" -gt "${CONTROL_MAX_STEPS}" ]]; then
    echo "ERROR: Negative control ${ctrl_mod} counterexample steps=${steps} outside [1..${CONTROL_MAX_STEPS}]!" >&2
    exit 1
  fi

  echo "  [ctrl] ${model_id} :: ${ctrl_mod} refuted ${invariant} in ${steps} transition(s) (<= ${CONTROL_MAX_STEPS}, seed=${seed})"
  jq -cn \
    --arg module "${ctrl_mod}" \
    --arg invariant "${invariant}" \
    --arg seed "${seed}" \
    --argjson steps "${steps}" \
    --argjson max_steps_allowed "${CONTROL_MAX_STEPS}" \
    --argjson deterministic_tests_passed "${det_passed}" \
    '{
      module: $module,
      invariant: $invariant,
      seed: $seed,
      refuted: true,
      steps: $steps,
      max_steps_allowed: $max_steps_allowed,
      deterministic_tests_passed: $deterministic_tests_passed
    }' >> "${out_jsonl}"
}

echo "==> Selune V032-H-041 Bounded Protocol Controls (quint ${QUINT_VERSION}, ${MAX_SAMPLES}x${MAX_STEPS}, controls <=${CONTROL_MAX_STEPS} steps)"

# 1. CustodyWalAnchor (durable custody)
run_safe_model \
  "CustodyWalAnchor" \
  "spec/CustodyWalAnchor.qnt" \
  "CustodyWalAnchorSafe" \
  "SafetyInv" \
  "0x53454c01" \
  "WitCommitPair,WitTruncateOk,WitTruncateFailFenced,WitAnchorWriteFailFenced,WitRollbackRejected,WitCleanReopenAfterCrash" \
  "${TMP_DIR}/m1_safe.json"
: > "${TMP_DIR}/m1_ctrls.jsonl"
run_defect_control "CustodyWalAnchor" "spec/CustodyWalAnchor.qnt" "CustodyWalAnchorBuggyLag" "SafetyInv" "0x53454c11" "yes" "${TMP_DIR}/m1_ctrls.jsonl"
run_defect_control "CustodyWalAnchor" "spec/CustodyWalAnchor.qnt" "CustodyWalAnchorBuggyTruncate" "SafetyInv" "0x53454c12" "yes" "${TMP_DIR}/m1_ctrls.jsonl"
jq --slurpfile controls "${TMP_DIR}/m1_ctrls.jsonl" '. + {controls: $controls}' "${TMP_DIR}/m1_safe.json" > "${TMP_DIR}/m1.json"

# 2. VaultSplitFfiProtocol (stateful FFI)
run_safe_model \
  "VaultSplitFfiProtocol" \
  "spec/VaultSplitFfiProtocol.qnt" \
  "VaultSplitFfiSafe" \
  "NoLinearKeyExtraction" \
  "0x53454c02" \
  "WitHonestRelease,WitBlockedForgeDigest,WitBlockedForgeR,WitBlockedReplayK,WitBlockedWrongD,WitAllFourAttacksBlocked" \
  "${TMP_DIR}/m2_safe.json"
: > "${TMP_DIR}/m2_ctrls.jsonl"
run_defect_control "VaultSplitFfiProtocol" "spec/VaultSplitFfiProtocol.qnt" "VaultSplitFfiBuggyUnbound" "NoLinearKeyExtraction" "0x53454c13" "yes" "${TMP_DIR}/m2_ctrls.jsonl"
jq --slurpfile controls "${TMP_DIR}/m2_ctrls.jsonl" '. + {controls: $controls}' "${TMP_DIR}/m2_safe.json" > "${TMP_DIR}/m2.json"

# 3. silverfire_multicore (worker ownership)
run_safe_model \
  "silverfire_multicore" \
  "models/quint/silverfire_multicore.qnt" \
  "silverfire_multicore" \
  "invAll" \
  "0x53454c03" \
  "witnessParallelCanonicalCommit,witnessTimeoutQuiescenceAndStaleDrop,witnessWorkerCrashFailClosed,witnessWarmPoolMultiBatch,witnessLyingWorkerCaught,witnessReapRetryRecovered" \
  "${TMP_DIR}/m3_safe.json"
: > "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM1" "invAll" "0x53454c21" "no" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM2" "invAll" "0x53454c22" "no" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM3" "invAll" "0x53454c23" "no" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM4" "invAll" "0x53454c24" "no" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM6" "invAll" "0x53454c26" "no" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM8" "invAll" "0x53454c28" "no" "${TMP_DIR}/m3_ctrls.jsonl"
jq --slurpfile controls "${TMP_DIR}/m3_ctrls.jsonl" '. + {controls: $controls}' "${TMP_DIR}/m3_safe.json" > "${TMP_DIR}/m3.json"

mkdir -p "$(dirname "${OUT_PATH}")"
jq -n \
  --arg schema_version "selune.quint-controls.v1" \
  --arg requirement_id "V032-H-041" \
  --arg evidence_ceiling "L1" \
  --arg quint_version "${QUINT_VERSION}" \
  --arg generated_at_utc "${GENERATED_AT_UTC}" \
  --arg git_head "${GIT_HEAD}" \
  --argjson max_samples "${MAX_SAMPLES}" \
  --argjson max_steps "${MAX_STEPS}" \
  --argjson control_max_steps "${CONTROL_MAX_STEPS}" \
  --slurpfile m1 "${TMP_DIR}/m1.json" \
  --slurpfile m2 "${TMP_DIR}/m2.json" \
  --slurpfile m3 "${TMP_DIR}/m3.json" \
  '{
    schema_version: $schema_version,
    requirement_id: $requirement_id,
    evidence_ceiling: $evidence_ceiling,
    quint_version: $quint_version,
    generated_at_utc: $generated_at_utc,
    git_head: $git_head,
    sampling_policy: {
      max_samples: $max_samples,
      max_steps: $max_steps,
      control_max_steps: $control_max_steps,
      sampling_limits_note: "L1 bounded randomized simulation (2,000 traces x <=20 transitions per safe model with pinned seeds) plus deterministic defect negative controls refuted within <=5 transitions; does not establish unbounded temporal proof or implementation equivalence."
    },
    changed_path_map: [
      {
        scope: "durable_custody",
        paths: ["libs/crypto_custody/", "spec/CustodyWalAnchor.qnt"],
        model_id: "CustodyWalAnchor"
      },
      {
        scope: "stateful_ffi",
        paths: ["libs/crypto_ffi/csrc/", "ffi/c/", "spec/VaultSplitFfiProtocol.qnt"],
        model_id: "VaultSplitFfiProtocol"
      },
      {
        scope: "worker_ownership",
        paths: ["libs/silverfire_mt/", "libs/silverfire_mt_web/", "models/quint/silverfire_multicore.qnt"],
        model_id: "silverfire_multicore"
      }
    ],
    models: ($m1 + $m2 + $m3),
    all_passed: true
  }' > "${OUT_PATH}"

TOTAL_WITNESSES="$(jq '[.models[].witnesses | length] | add' "${OUT_PATH}")"
TOTAL_CONTROLS="$(jq '[.models[].controls | length] | add' "${OUT_PATH}")"
OUT_SHA="$(sha256sum "${OUT_PATH}" | awk '{print $1}')"
echo "==> PASS: 3/3 safe models (${MAX_SAMPLES}x${MAX_STEPS}), ${TOTAL_WITNESSES}/${TOTAL_WITNESSES} witnesses reached, ${TOTAL_CONTROLS}/${TOTAL_CONTROLS} controls refuted <=${CONTROL_MAX_STEPS} steps."
echo "==> Receipt written to ${OUT_PATH} (sha256=${OUT_SHA})"
