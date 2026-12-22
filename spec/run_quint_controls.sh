#!/usr/bin/env bash
# V032-H-041: Bounded Protocol Controls & Adversarial Quint Runner
# Pure bash + quint + jq + sha256sum (zero Python).
# Runs CustodyWalAnchor, VaultSplitFfiProtocol, and silverfire_multicore with
# pinned seeds, 2,000 traces x <=20 steps on every safe model, explicit action
# witness reachability checks (including scaled ancestor-window + compaction
# witness `WitWindowCrossedAndCompacted`), and ALL 11 declared defect negative
# controls (Custody x2, VaultSplit x1, MTM1..MTM8) refuted within <= 5
# transitions while verifying exact Quint invariant-violation output and frozen
# base..head commit/tree/runner/model bindings (`R1-22`).
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT_PATH="${ROOT_DIR}/receipts/quint-controls-v032.json"
MAX_SAMPLES=2000
MAX_STEPS=20
CONTROL_MAX_STEPS=5
BASE_REF=""
HEAD_REF="HEAD"
INCLUDE_DIRTY=0
CHECK_PATHS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out)
      OUT_PATH="$2"
      shift 2
      ;;
    --base)
      BASE_REF="$2"
      shift 2
      ;;
    --head)
      HEAD_REF="$2"
      shift 2
      ;;
    --include-dirty)
      INCLUDE_DIRTY=1
      shift 1
      ;;
    --check-path)
      CHECK_PATHS+=("$2")
      shift 2
      ;;
    --help|-h)
      echo "Usage: $0 [--out PATH] [--base GIT_REF] [--head GIT_REF] [--include-dirty] [--check-path REPO_REL_PATH]..."
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      exit 2
      ;;
  esac
done

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
STOP_FLAG="${RUNTIME_DIR}/disk-governor/STOP"
if [[ -e "${STOP_FLAG}" ]]; then
  echo "ERROR: ${STOP_FLAG} exists; aborting Quint run." >&2
  exit 1
fi

for req_bin in quint jq sha256sum git; do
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

# Protocol-governed path classification (stateful FFI, durable custody, worker ownership)
is_protocol_governed_path() {
  local p="$1"
  case "${p}" in
    libs/*custody*/*|libs/*ffi*/*|ffi/*|libs/*_mt/*|libs/*_mt_web/*|spec/CustodyWalAnchor.qnt|spec/VaultSplitFfiProtocol.qnt|models/quint/silverfire_multicore.qnt)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

# Validate affected paths against the changed-path map
# (fail closed if a stateful FFI, durable custody, or worker-ownership path has no mapped model).
resolve_model_for_path() {
  local p="$1"
  case "${p}" in
    libs/crypto_custody/*|spec/CustodyWalAnchor.qnt)
      echo "CustodyWalAnchor"
      ;;
    libs/crypto_ffi/*|ffi/c/*|ffi/conformance/vectors.json|spec/VaultSplitFfiProtocol.qnt)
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

GIT_HEAD="$(git -C "${ROOT_DIR}" rev-parse --verify "${HEAD_REF}^{commit}")"
GIT_TREE_SHA="$(git -C "${ROOT_DIR}" rev-parse --verify "${GIT_HEAD}^{tree}")"

if [[ -z "${BASE_REF}" ]]; then
  BASE_REF="$(git -C "${ROOT_DIR}" describe --tags --abbrev=0 "${GIT_HEAD}^" 2>/dev/null || echo "${GIT_HEAD}~1")"
fi
BASE_SHA="$(git -C "${ROOT_DIR}" rev-parse --verify "${BASE_REF}^{commit}")"

RUNNER_PATH="spec/run_quint_controls.sh"
RUNNER_SHA256="$(sha256sum "${ROOT_DIR}/${RUNNER_PATH}" | awk '{print $1}')"

# R1-22 / B-07: Default --check-path strictly from frozen commit range BASE_SHA..GIT_HEAD
# without mixing uncommitted worktree noise unless --include-dirty is explicitly passed.
if [[ ${#CHECK_PATHS[@]} -eq 0 ]]; then
  while IFS= read -r changed_p; do
    [[ -n "${changed_p}" ]] || continue
    if is_protocol_governed_path "${changed_p}"; then
      CHECK_PATHS+=("${changed_p}")
    fi
  done < <(
    {
      git -C "${ROOT_DIR}" diff --diff-filter=ACMR --name-only "${BASE_SHA}..${GIT_HEAD}" 2>/dev/null || true
      if [[ "${INCLUDE_DIRTY}" -eq 1 ]]; then
        git -C "${ROOT_DIR}" diff --diff-filter=ACMR --name-only HEAD 2>/dev/null || true
      fi
    } | sort -u
  )
fi

if [[ ${#CHECK_PATHS[@]} -eq 0 ]]; then
  echo "ERROR: no protocol-governed paths resolved from --check-path or frozen git diff (${BASE_REF}..${HEAD_REF}); refusing vacuous check!" >&2
  exit 1
fi

CHECKED_PATHS_JSONL="${TMP_DIR}/checked_paths.jsonl"
: > "${CHECKED_PATHS_JSONL}"
for cp in "${CHECK_PATHS[@]}"; do
  mapped="$(resolve_model_for_path "${cp}")"
  if [[ -z "${mapped}" ]]; then
    echo "ERROR: affected path '${cp}' lacks a mapped bounded protocol model!" >&2
    exit 1
  fi
  jq -cn --arg path "${cp}" --arg model_id "${mapped}" '{path: $path, model_id: $model_id}' >> "${CHECKED_PATHS_JSONL}"
done

QUINT_VERSION="$(quint --version 2>/dev/null | tr -d '\r\n')"
GENERATED_AT_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"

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

# Helper: run one defect negative control with strict Quint invariant-violation verification.
# Verifies exit code 1 + [violation] Found an issue + target invariant name +
# "error: Invariant violated" (never a QNT syntax/type/runtime error) + steps <= max_steps_allowed.
run_defect_control() {
  local model_id="$1"
  local rel_file="$2"
  local ctrl_mod="$3"
  local invariant="$4"
  local seed="$5"
  local max_allowed="$6"
  local scope_label="$7"
  local scope_note="$8"
  local det_rel_file="$9"
  local det_mod="${10}"
  local out_jsonl="${11}"
  local full_file="${ROOT_DIR}/${rel_file}"

  local det_passed=0
  local det_file_sha256=""
  if [[ -n "${det_rel_file}" && -n "${det_mod}" ]]; then
    local det_full="${ROOT_DIR}/${det_rel_file}"
    if [[ ! -f "${det_full}" ]]; then
      echo "ERROR: Deterministic control file missing: ${det_rel_file}" >&2
      exit 1
    fi
    det_file_sha256="$(sha256sum "${det_full}" | awk '{print $1}')"
    local dt_log="${TMP_DIR}/${model_id}_${ctrl_mod}_dtest.log"
    run_scoped quint test --main="${det_mod}" --seed="${seed}" "${det_full}" >"${dt_log}" 2>&1
    det_passed="$(grep -Eo '[0-9]+ passing' "${dt_log}" | awk '{print $1}' | tail -n 1 || echo 0)"
    if [[ -z "${det_passed}" || "${det_passed}" -lt 1 ]]; then
      echo "ERROR: Deterministic negative-control test failed in ${det_rel_file}::${det_mod}!" >&2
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
    --max-steps="${max_allowed}" \
    --seed="${seed}" >"${ctrl_log}" 2>&1 || rc=$?

  if grep -q "error: \[QNT" "${ctrl_log}"; then
    echo "ERROR: Tool/syntax error in negative control ${ctrl_mod} (not a valid refutation)!" >&2
    cat "${ctrl_log}" >&2
    exit 1
  fi
  if [[ "${rc}" -ne 1 ]] ||
     ! grep -q "\[violation\] Found an issue" "${ctrl_log}" ||
     ! grep -q "error: Invariant violated" "${ctrl_log}" ||
     ! grep -qF "${invariant}" "${ctrl_log}"; then
    echo "ERROR: Negative control ${ctrl_mod} did NOT produce exact Quint invariant violation for ${invariant} within <= ${max_allowed} transitions (rc=${rc})!" >&2
    tail -n 35 "${ctrl_log}" >&2
    exit 1
  fi

  local steps
  steps="$(grep -Eo '^\[State [0-9]+\]' "${ctrl_log}" | sed -E 's/\[State ([0-9]+)\]/\1/' | sort -n | tail -n 1 || echo 0)"
  if [[ -z "${steps}" || "${steps}" -lt 1 || "${steps}" -gt "${max_allowed}" ]]; then
    echo "ERROR: Negative control ${ctrl_mod} counterexample steps=${steps} outside [1..${max_allowed}]!" >&2
    exit 1
  fi

  echo "  [ctrl] ${model_id} :: ${ctrl_mod} refuted ${invariant} in ${steps} transition(s) (<= ${max_allowed}, scope=${scope_label}, det_tests=${det_passed}, seed=${seed})"
  jq -cn \
    --arg module "${ctrl_mod}" \
    --arg invariant "${invariant}" \
    --arg seed "${seed}" \
    --arg scope "${scope_label}" \
    --arg scope_note "${scope_note}" \
    --arg det_file "${det_rel_file}" \
    --arg det_file_sha256 "${det_file_sha256}" \
    --argjson steps "${steps}" \
    --argjson max_steps_allowed "${max_allowed}" \
    --argjson deterministic_tests_passed "${det_passed}" \
    '{
      module: $module,
      invariant: $invariant,
      seed: $seed,
      scope: $scope,
      scope_note: $scope_note,
      deterministic_file: $det_file,
      deterministic_file_sha256: $det_file_sha256,
      refuted: true,
      violation_matched: true,
      steps: $steps,
      max_steps_allowed: $max_steps_allowed,
      deterministic_tests_passed: $deterministic_tests_passed
    }' >> "${out_jsonl}"
}

echo "==> Selune V032-H-041 Bounded Protocol Controls (quint ${QUINT_VERSION}, ${MAX_SAMPLES}x${MAX_STEPS}, range=${BASE_REF}..${HEAD_REF}, dirty=${INCLUDE_DIRTY}, checked_paths=${#CHECK_PATHS[@]})"

# 1. CustodyWalAnchor (durable custody)
run_safe_model \
  "CustodyWalAnchor" \
  "spec/CustodyWalAnchor.qnt" \
  "CustodyWalAnchorSafe" \
  "SafetyInv" \
  "0x53454c01" \
  "WitCommitPair,WitTruncateOk,WitTruncateFailFenced,WitAnchorWriteFailFenced,WitRollbackRejected,WitCleanReopenAfterCrash,WitWindowCrossedAndCompacted" \
  "${TMP_DIR}/m1_safe.json"
: > "${TMP_DIR}/m1_ctrls.jsonl"
run_defect_control "CustodyWalAnchor" "spec/CustodyWalAnchor.qnt" "CustodyWalAnchorBuggyLag" "SafetyInv" "0x53454c11" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Single-commit lagging anchor refutation within <=5 transitions" "spec/CustodyWalAnchor.qnt" "CustodyWalAnchorBuggyLag" "${TMP_DIR}/m1_ctrls.jsonl"
run_defect_control "CustodyWalAnchor" "spec/CustodyWalAnchor.qnt" "CustodyWalAnchorBuggyTruncate" "SafetyInv" "0x53454c12" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Unverified short-write truncate refutation within <=5 transitions" "spec/CustodyWalAnchor.qnt" "CustodyWalAnchorBuggyTruncate" "${TMP_DIR}/m1_ctrls.jsonl"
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
run_defect_control "VaultSplitFfiProtocol" "spec/VaultSplitFfiProtocol.qnt" "VaultSplitFfiBuggyUnbound" "NoLinearKeyExtraction" "0x53454c13" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Unbound split-FFI linear key extraction refutation within <=5 transitions" "spec/VaultSplitFfiProtocol.qnt" "VaultSplitFfiBuggyUnbound" "${TMP_DIR}/m2_ctrls.jsonl"
jq --slurpfile controls "${TMP_DIR}/m2_ctrls.jsonl" '. + {controls: $controls}' "${TMP_DIR}/m2_safe.json" > "${TMP_DIR}/m2.json"

# 3. silverfire_multicore (worker ownership) — ALL 8 declared mutants MTM1..MTM8
run_safe_model \
  "silverfire_multicore" \
  "models/quint/silverfire_multicore.qnt" \
  "silverfire_multicore" \
  "invAll" \
  "0x53454c03" \
  "witnessParallelCanonicalCommit,witnessTimeoutQuiescenceAndStaleDrop,witnessWorkerCrashFailClosed,witnessWarmPoolMultiBatch,witnessLyingWorkerCaught,witnessReapRetryRecovered" \
  "${TMP_DIR}/m3_safe.json"
: > "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM1" "invAll" "0x53454c21" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Duplicate/poison commit refutation within <=5 transitions" "models/quint/silverfire_multicore_mutants/mtm1_dup_or_poison_commit.qnt" "silverfire_multicore_mtm1" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM2" "invAll" "0x53454c22" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Stale-epoch reply acceptance refutation within <=5 transitions" "models/quint/silverfire_multicore_mutants/mtm2_accept_stale_epoch.qnt" "silverfire_multicore_mtm2" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM3" "invAll" "0x53454c23" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Pre-reap return refutation within <=5 transitions" "models/quint/silverfire_multicore_mutants/mtm3_return_before_reap.qnt" "silverfire_multicore_mtm3" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM4" "invAll" "0x53454c24" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Dead-worker fake rejection refutation within <=5 transitions" "models/quint/silverfire_multicore_mutants/mtm4_worker_dead_fake_reject.qnt" "silverfire_multicore_mtm4" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM5" "invAll" "0x53454c25" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Completion-order merge refutation within <=5 transitions from pre-seeded reachable 3-slot Assigned state (4 transitions)" "models/quint/silverfire_multicore.qnt" "MTM5" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM6" "invAll" "0x53454c26" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Secret key dispatch isolation refutation within <=5 transitions" "models/quint/silverfire_multicore_mutants/mtm6_dispatch_secret_to_worker.qnt" "silverfire_multicore_mtm6" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM7" "invAll" "0x53454c27" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Skipped parent re-verification refutation within <=5 transitions from pre-seeded reachable slot-2 Assigned state (2 transitions)" "models/quint/silverfire_multicore.qnt" "MTM7" "${TMP_DIR}/m3_ctrls.jsonl"
run_defect_control "silverfire_multicore" "models/quint/silverfire_multicore.qnt" "MTM8" "invAll" "0x53454c28" "${CONTROL_MAX_STEPS}" "le_5_transitions" "Skipped waitpid reap retry refutation within <=5 transitions" "models/quint/silverfire_multicore_mutants/mtm8_skip_reap_retry.qnt" "silverfire_multicore_mtm8" "${TMP_DIR}/m3_ctrls.jsonl"
jq --slurpfile controls "${TMP_DIR}/m3_ctrls.jsonl" '. + {controls: $controls}' "${TMP_DIR}/m3_safe.json" > "${TMP_DIR}/m3.json"

INCLUDE_DIRTY_JSON="false"
if [[ "${INCLUDE_DIRTY}" -eq 1 ]]; then
  INCLUDE_DIRTY_JSON="true"
fi

mkdir -p "$(dirname "${OUT_PATH}")"
jq -n \
  --arg schema_version "selune.quint-controls.v1" \
  --arg requirement_id "V032-H-041" \
  --arg evidence_ceiling "L1" \
  --arg quint_version "${QUINT_VERSION}" \
  --arg generated_at_utc "${GENERATED_AT_UTC}" \
  --arg base_ref "${BASE_REF}" \
  --arg base_sha "${BASE_SHA}" \
  --arg head_ref "${HEAD_REF}" \
  --arg git_head "${GIT_HEAD}" \
  --arg git_tree_sha "${GIT_TREE_SHA}" \
  --argjson include_dirty "${INCLUDE_DIRTY_JSON}" \
  --arg runner_path "${RUNNER_PATH}" \
  --arg runner_sha256 "${RUNNER_SHA256}" \
  --argjson max_samples "${MAX_SAMPLES}" \
  --argjson max_steps "${MAX_STEPS}" \
  --argjson control_max_steps "${CONTROL_MAX_STEPS}" \
  --slurpfile checked_affected_paths "${CHECKED_PATHS_JSONL}" \
  --slurpfile m1 "${TMP_DIR}/m1.json" \
  --slurpfile m2 "${TMP_DIR}/m2.json" \
  --slurpfile m3 "${TMP_DIR}/m3.json" \
  '{
    schema_version: $schema_version,
    requirement_id: $requirement_id,
    evidence_ceiling: $evidence_ceiling,
    quint_version: $quint_version,
    generated_at_utc: $generated_at_utc,
    base_ref: $base_ref,
    base_sha: $base_sha,
    head_ref: $head_ref,
    git_head: $git_head,
    git_tree_sha: $git_tree_sha,
    include_dirty: $include_dirty,
    runner_path: $runner_path,
    runner_sha256: $runner_sha256,
    checked_affected_paths: $checked_affected_paths,
    sampling_policy: {
      max_samples: $max_samples,
      max_steps: $max_steps,
      control_max_steps: $control_max_steps,
      sampling_limits_note: "L1 bounded randomized simulation (2,000 traces x <=20 transitions per safe model with pinned seeds; CustodyWalAnchor scales JOURNAL_MAX_CHAIN_HISTORY to ANCESTOR_WINDOW=3 so window+1 compaction is reached within 20 steps) plus all 11/11 deterministic and randomized defect negative controls refuted within <=5 transitions (MTM5 & MTM7 use pre-seeded reachable compact initial states proved valid under invAll); does not establish unbounded temporal proof or implementation equivalence."
    },
    changed_path_map: [
      {
        scope: "durable_custody",
        paths: ["libs/crypto_custody/", "spec/CustodyWalAnchor.qnt"],
        model_id: "CustodyWalAnchor"
      },
      {
        scope: "stateful_ffi",
        paths: ["libs/crypto_ffi/", "libs/crypto_ffi/csrc/", "ffi/c/", "ffi/conformance/vectors.json", "spec/VaultSplitFfiProtocol.qnt"],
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
echo "==> PASS: 3/3 safe models (${MAX_SAMPLES}x${MAX_STEPS}), ${TOTAL_WITNESSES}/${TOTAL_WITNESSES} witnesses reached, ${TOTAL_CONTROLS}/${TOTAL_CONTROLS} controls refuted within <=${CONTROL_MAX_STEPS} transitions."
echo "==> Receipt written to ${OUT_PATH} (sha256=${OUT_SHA})"
