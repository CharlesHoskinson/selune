#!/usr/bin/env bash
set -euo pipefail

# Silverfire C11 Bounded Model Checking (CBMC) Verification Runner
# Zero-Python executable runner: executes all positive CBMC proofs plus the
# mandatory non-vacuity negative control and emits a structured JSON receipt.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"

OUT_PATH="/mnt/ai-scratch/selune-cbmc/cbmc-receipt.json"
CBMC_BIN="${CBMC_BIN:-}"
BITWUZLA_BIN="${BITWUZLA_BIN:-}"
SOLVER_MODE="auto"
MEMORY_MAX="12G"
MEMORY_SWAP_MAX="2G"
KEEP_RAW_JSON=0

usage() {
  cat <<'EOF'
Usage: tools/cbmc/run_cbmc.sh [OPTIONS]

Options:
  --out PATH           Write JSON receipt to PATH
                       (default: /mnt/ai-scratch/selune-cbmc/cbmc-receipt.json)
  --cbmc-bin PATH      Path to cbmc binary (default: auto-detect PATH / ~/.local/bin/cbmc)
  --bitwuzla-bin PATH  Path to bitwuzla binary (default: auto-detect PATH / ~/.local/bin/bitwuzla)
  --solver MODE        auto | cadical | bitwuzla (default: auto; uses bitwuzla for SF-01
                       when available and cadical for arena/sfmt/neg-control)
  --memory-max SIZE    systemd-run MemoryMax cap per CBMC invocation (default: 12G)
  --help               Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --out)
      [[ $# -ge 2 ]] || { echo "error: --out requires PATH" >&2; exit 2; }
      OUT_PATH="$2"
      shift 2
      ;;
    --cbmc-bin)
      [[ $# -ge 2 ]] || { echo "error: --cbmc-bin requires PATH" >&2; exit 2; }
      CBMC_BIN="$2"
      shift 2
      ;;
    --bitwuzla-bin)
      [[ $# -ge 2 ]] || { echo "error: --bitwuzla-bin requires PATH" >&2; exit 2; }
      BITWUZLA_BIN="$2"
      shift 2
      ;;
    --solver)
      [[ $# -ge 2 ]] || { echo "error: --solver requires MODE" >&2; exit 2; }
      SOLVER_MODE="$2"
      shift 2
      ;;
    --memory-max)
      [[ $# -ge 2 ]] || { echo "error: --memory-max requires SIZE" >&2; exit 2; }
      MEMORY_MAX="$2"
      shift 2
      ;;
    --help|-h)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

case "${SOLVER_MODE}" in
  auto|cadical|bitwuzla) ;;
  *)
    echo "error: invalid --solver '${SOLVER_MODE}' (expected auto|cadical|bitwuzla)" >&2
    exit 2
    ;;
esac

# Resolve binaries.
if [[ -z "${CBMC_BIN}" ]]; then
  if command -v cbmc >/dev/null 2>&1; then
    CBMC_BIN="$(command -v cbmc)"
  elif [[ -x "${HOME}/.local/bin/cbmc" ]]; then
    CBMC_BIN="${HOME}/.local/bin/cbmc"
  else
    echo "error: cbmc binary not found in PATH or ~/.local/bin/cbmc" >&2
    exit 127
  fi
fi

if [[ -z "${BITWUZLA_BIN}" ]]; then
  if command -v bitwuzla >/dev/null 2>&1; then
    BITWUZLA_BIN="$(command -v bitwuzla)"
  elif [[ -x "${HOME}/.local/bin/bitwuzla" ]]; then
    BITWUZLA_BIN="${HOME}/.local/bin/bitwuzla"
  fi
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "error: jq is required to parse CBMC --json-ui output" >&2
  exit 127
fi

# Ensure bitwuzla's directory is on PATH so CBMC's --bitwuzla flag locates it.
if [[ -n "${BITWUZLA_BIN}" ]]; then
  export PATH="$(dirname "${BITWUZLA_BIN}"):${PATH}"
fi

# Honor disk governor STOP flag when present.
if [[ -e "/run/user/$(id -u)/disk-governor/STOP" ]]; then
  echo "error: disk-governor STOP flag is active; refusing to run CBMC" >&2
  exit 1
fi

CBMC_VERSION="$("${CBMC_BIN}" --version 2>/dev/null | head -n 1 || echo "unknown")"
BITWUZLA_VERSION=""
if [[ -n "${BITWUZLA_BIN}" && -x "${BITWUZLA_BIN}" ]]; then
  BITWUZLA_VERSION="$("${BITWUZLA_BIN}" --version 2>/dev/null | head -n 1 || echo "")"
fi

# Detect whether memory-capped systemd-run user scopes are usable in this environment.
USE_SYSTEMD_SCOPE=0
if command -v systemd-run >/dev/null 2>&1; then
  if systemd-run --user --scope -p MemoryMax=64M -- true >/dev/null 2>&1; then
    USE_SYSTEMD_SCOPE=1
  fi
fi

TMP_BASE="${TMPDIR:-/tmp}"
if [[ -d "/mnt/ai-scratch" && -w "/mnt/ai-scratch" ]]; then
  TMP_BASE="/mnt/ai-scratch"
fi
WORK_DIR="$(mktemp -d "${TMP_BASE}/cbmc-run-XXXXXX")"
cleanup() {
  if [[ "${KEEP_RAW_JSON}" -eq 0 && -n "${WORK_DIR:-}" && -d "${WORK_DIR}" ]]; then
    rm -rf "${WORK_DIR:?}"
  fi
}
trap cleanup EXIT

mkdir -p "$(dirname "${OUT_PATH}")"

sha256_of() {
  sha256sum "$1" | awk '{print $1}'
}

run_cbmc_cmd() {
  if [[ "${USE_SYSTEMD_SCOPE}" -eq 1 ]]; then
    systemd-run --user --scope -p "MemoryMax=${MEMORY_MAX}" -p "MemorySwapMax=${MEMORY_SWAP_MAX}" -- "$@"
  else
    "$@"
  fi
}

HARNESS_JSON_LINES="${WORK_DIR}/harnesses.jsonl"
: > "${HARNESS_JSON_LINES}"

POSITIVE_TOTAL=0
POSITIVE_PASSED=0
NEG_CONTROL_REFUTED=0
TOTAL_PROPS_PROVED=0
TOTAL_UNWIND_FAILS=0
TOTAL_ELAPSED_MS=0

run_harness() {
  local name="$1"
  local rel_file="$2"
  local target_sources_csv="$3"
  local expected="$4"       # "success" or "failure"
  local expected_fail_re="$5"
  local solver_choice="$6"  # "cadical" or "bitwuzla"
  shift 6
  local extra_flags=("$@")

  local abs_file="${REPO_ROOT}/${rel_file}"
  local raw_json="${WORK_DIR}/${name}.json"
  local raw_err="${WORK_DIR}/${name}.err"
  local solver_args=()

  if [[ "${solver_choice}" == "bitwuzla" ]]; then
    if [[ -n "${BITWUZLA_BIN}" && -x "${BITWUZLA_BIN}" ]]; then
      solver_args=(--bitwuzla)
    else
      solver_choice="cadical"
      solver_args=(--sat-solver cadical)
    fi
  else
    solver_choice="cadical"
    solver_args=(--sat-solver cadical)
  fi

  local full_args=("${extra_flags[@]}" "${solver_args[@]}" --json-ui "${abs_file}")
  local t0 t1 rc elapsed_ms
  t0="$(date +%s%3N)"
  set +e
  run_cbmc_cmd "${CBMC_BIN}" "${full_args[@]}" > "${raw_json}" 2> "${raw_err}"
  rc=$?
  set -e
  t1="$(date +%s%3N)"
  elapsed_ms=$((t1 - t0))
  TOTAL_ELAPSED_MS=$((TOTAL_ELAPSED_MS + elapsed_ms))

  local cprover_status="error"
  local props_total=0
  local props_passed=0
  local props_failed=0
  local unwind_fails=0
  local matched_fail="false"
  local failed_samples_json="[]"

  if jq -e 'type == "array"' "${raw_json}" >/dev/null 2>&1; then
    cprover_status="$(jq -r '[ .[] | select(.cProverStatus != null) | .cProverStatus ] | last // "error"' "${raw_json}")"
    props_total="$(jq -r '[ .[] | select(.result != null) | .result[] ] | length' "${raw_json}")"
    props_passed="$(jq -r '[ .[] | select(.result != null) | .result[] | select(.status == "SUCCESS") ] | length' "${raw_json}")"
    props_failed="$(jq -r '[ .[] | select(.result != null) | .result[] | select(.status == "FAILURE") ] | length' "${raw_json}")"
    unwind_fails="$(jq -r '[ .[] | select(.result != null) | .result[] | select(.status == "FAILURE" and (.property | test("unwind"))) ] | length' "${raw_json}")"
    failed_samples_json="$(jq -c '[ .[] | select(.result != null) | .result[] | select(.status == "FAILURE") | {property, description} ] | .[:5]' "${raw_json}")"
    if [[ -n "${expected_fail_re}" ]]; then
      if jq -e --arg re "${expected_fail_re}" \
        '[ .[] | select(.result != null) | .result[] | select(.status == "FAILURE" and (.description | test($re))) ] | length > 0' \
        "${raw_json}" >/dev/null 2>&1; then
        matched_fail="true"
      fi
    fi
  fi

  local harness_ok="false"
  if [[ "${expected}" == "success" ]]; then
    POSITIVE_TOTAL=$((POSITIVE_TOTAL + 1))
    if [[ "${rc}" -eq 0 && "${cprover_status}" == "success" && "${props_failed}" -eq 0 && "${unwind_fails}" -eq 0 && "${props_total}" -gt 0 ]]; then
      harness_ok="true"
      POSITIVE_PASSED=$((POSITIVE_PASSED + 1))
      TOTAL_PROPS_PROVED=$((TOTAL_PROPS_PROVED + props_passed))
    fi
  else
    # Negative control MUST exit 10 (VERIFICATION FAILED), have 0 unwinding failures,
    # and specifically trigger the injected failure assertion.
    if [[ "${rc}" -eq 10 && "${cprover_status}" == "failure" && "${unwind_fails}" -eq 0 && "${matched_fail}" == "true" ]]; then
      harness_ok="true"
      NEG_CONTROL_REFUTED=1
    fi
  fi
  TOTAL_UNWIND_FAILS=$((TOTAL_UNWIND_FAILS + unwind_fails))

  local file_sha
  file_sha="$(sha256_of "${abs_file}")"

  local flags_json
  flags_json="$(printf '%s\n' "${extra_flags[@]}" "${solver_args[@]}" --json-ui | jq -R . | jq -s .)"
  local sources_json
  sources_json="$(printf '%s' "${target_sources_csv}" | tr ',' '\n' | jq -R . | jq -s .)"

  jq -n -c \
    --arg name "${name}" \
    --arg file "${rel_file}" \
    --arg file_sha256 "${file_sha}" \
    --argjson target_sources "${sources_json}" \
    --arg expected "${expected}" \
    --arg solver "${solver_choice}" \
    --argjson flags "${flags_json}" \
    --argjson exit_code "${rc}" \
    --arg cprover_status "${cprover_status}" \
    --argjson elapsed_ms "${elapsed_ms}" \
    --argjson properties_total "${props_total}" \
    --argjson properties_passed "${props_passed}" \
    --argjson properties_failed "${props_failed}" \
    --argjson unwinding_failures "${unwind_fails}" \
    --argjson matched_expected_failure "${matched_fail}" \
    --argjson failed_samples "${failed_samples_json}" \
    --argjson passed "${harness_ok}" \
    '{
      name: $name,
      file: $file,
      file_sha256: $file_sha256,
      target_sources: $target_sources,
      expected: $expected,
      solver: $solver,
      flags: $flags,
      exit_code: $exit_code,
      cprover_status: $cprover_status,
      elapsed_ms: $elapsed_ms,
      properties_total: $properties_total,
      properties_passed: $properties_passed,
      properties_failed: $properties_failed,
      unwinding_failures: $unwinding_failures,
      matched_expected_failure: $matched_expected_failure,
      failed_samples: $failed_samples,
      passed: $passed
    }' >> "${HARNESS_JSON_LINES}"

  printf '[cbmc] %-22s solver=%-8s expected=%-7s status=%-7s props=%d/%d unwind_fail=%d time=%dms -> %s\n' \
    "${name}" "${solver_choice}" "${expected}" "${cprover_status}" \
    "${props_passed}" "${props_total}" "${unwind_fails}" "${elapsed_ms}" \
    "$([[ "${harness_ok}" == "true" ]] && echo "PASS" || echo "FAIL")"
}

# Select solver per harness according to --solver mode.
SF01_SOLVER="bitwuzla"
ARENA_SOLVER="cadical"
SFMT_SOLVER="cadical"
NEG_SOLVER="cadical"
if [[ "${SOLVER_MODE}" == "cadical" ]]; then
  SF01_SOLVER="cadical"
elif [[ "${SOLVER_MODE}" == "bitwuzla" ]]; then
  SF01_SOLVER="bitwuzla"
  ARENA_SOLVER="bitwuzla"
  SFMT_SOLVER="bitwuzla"
  NEG_SOLVER="bitwuzla"
fi

# 1. Positive harness: SF-01 U256 CT arithmetic & RFC 6979 candidate selection.
run_harness \
  "mbcrypto_sf01" \
  "tools/cbmc/harness_mbcrypto_sf01.c" \
  "libs/crypto_ffi/csrc/mbcrypto.c,libs/crypto_ffi/csrc/mbcrypto.h" \
  "success" \
  "" \
  "${SF01_SOLVER}" \
  -I"${REPO_ROOT}/libs/crypto_ffi/csrc" \
  --c11 --drop-unused-functions \
  --bounds-check --pointer-check --pointer-overflow-check \
  --signed-overflow-check --div-by-zero-check --undefined-shift-check \
  --unwinding-assertions

# 2. Positive harness: Secret & ECDSA Vault guarded arena safety.
run_harness \
  "mbcrypto_arena" \
  "tools/cbmc/harness_mbcrypto_arena.c" \
  "libs/crypto_ffi/csrc/mbcrypto.c,libs/crypto_ffi/csrc/mbcrypto.h" \
  "success" \
  "" \
  "${ARENA_SOLVER}" \
  -I"${REPO_ROOT}/libs/crypto_ffi/csrc" \
  --c11 --drop-unused-functions \
  --bounds-check --pointer-check --pointer-overflow-check \
  --signed-overflow-check --conversion-check \
  --div-by-zero-check --undefined-shift-check \
  --unwinding-assertions

# 3. Positive harness: SFMT wire header, handle token, triple framing & pool helpers.
run_harness \
  "sfmt_pool" \
  "tools/cbmc/harness_sfmt_pool.c" \
  "ffi/c/src/silverfire_client.c,ffi/c/include/silverfire.h,libs/silverfire_mt/csrc/sfmt_pool.c" \
  "success" \
  "" \
  "${SFMT_SOLVER}" \
  -I"${REPO_ROOT}/ffi/c/include" \
  -I"${REPO_ROOT}/ffi/c/src" \
  -I"${REPO_ROOT}/libs/silverfire_mt/csrc" \
  --c11 --drop-unused-functions \
  --bounds-check --pointer-check --pointer-overflow-check \
  --signed-overflow-check --unsigned-overflow-check --conversion-check \
  --div-by-zero-check --undefined-shift-check \
  --unwind 18 --unwinding-assertions

# 4. Mandatory negative control: deliberate 1-bit off-by-one (cand <= order) MUST FAIL.
run_harness \
  "neg_control" \
  "tools/cbmc/harness_neg_control.c" \
  "libs/crypto_ffi/csrc/mbcrypto.c,libs/crypto_ffi/csrc/mbcrypto.h" \
  "failure" \
  "NEG_CONTROL_EXPECTED_FAILURE" \
  "${NEG_SOLVER}" \
  -I"${REPO_ROOT}/libs/crypto_ffi/csrc" \
  --c11 --drop-unused-functions \
  --bounds-check --pointer-check --pointer-overflow-check \
  --signed-overflow-check --div-by-zero-check --undefined-shift-check \
  --unwinding-assertions

OVERALL_VERDICT="FAIL"
FINAL_RC=1
if [[ "${POSITIVE_PASSED}" -eq "${POSITIVE_TOTAL}" && "${POSITIVE_TOTAL}" -eq 3 && "${NEG_CONTROL_REFUTED}" -eq 1 && "${TOTAL_UNWIND_FAILS}" -eq 0 ]]; then
  OVERALL_VERDICT="PASS"
  FINAL_RC=0
fi

REPO_COMMIT="$(git -C "${REPO_ROOT}" rev-parse HEAD 2>/dev/null || echo "unknown")"
GENERATED_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
HOST_ARCH="$(uname -m)"

jq -s \
  --arg schema "silverfire.cbmc.receipt.v1" \
  --arg generated_utc "${GENERATED_UTC}" \
  --arg host_arch "${HOST_ARCH}" \
  --arg repo_commit "${REPO_COMMIT}" \
  --arg cbmc_binary "${CBMC_BIN}" \
  --arg cbmc_version "${CBMC_VERSION}" \
  --arg bitwuzla_binary "${BITWUZLA_BIN}" \
  --arg bitwuzla_version "${BITWUZLA_VERSION}" \
  --arg solver_mode "${SOLVER_MODE}" \
  --arg sha_mbcrypto_c "$(sha256_of "${REPO_ROOT}/libs/crypto_ffi/csrc/mbcrypto.c")" \
  --arg sha_mbcrypto_h "$(sha256_of "${REPO_ROOT}/libs/crypto_ffi/csrc/mbcrypto.h")" \
  --arg sha_sf_client_c "$(sha256_of "${REPO_ROOT}/ffi/c/src/silverfire_client.c")" \
  --arg sha_sf_h "$(sha256_of "${REPO_ROOT}/ffi/c/include/silverfire.h")" \
  --arg sha_sfmt_pool_c "$(sha256_of "${REPO_ROOT}/libs/silverfire_mt/csrc/sfmt_pool.c")" \
  --argjson positive_total "${POSITIVE_TOTAL}" \
  --argjson positive_passed "${POSITIVE_PASSED}" \
  --argjson neg_refuted "$([[ "${NEG_CONTROL_REFUTED}" -eq 1 ]] && echo true || echo false)" \
  --argjson total_props_proved "${TOTAL_PROPS_PROVED}" \
  --argjson total_unwind_fails "${TOTAL_UNWIND_FAILS}" \
  --argjson total_elapsed_ms "${TOTAL_ELAPSED_MS}" \
  --arg verdict "${OVERALL_VERDICT}" \
  '{
    schema: $schema,
    generated_utc: $generated_utc,
    host_arch: $host_arch,
    repo_commit: $repo_commit,
    toolchain: {
      cbmc_binary: $cbmc_binary,
      cbmc_version: $cbmc_version,
      bitwuzla_binary: $bitwuzla_binary,
      bitwuzla_version: $bitwuzla_version,
      solver_mode: $solver_mode
    },
    source_sha256: {
      "libs/crypto_ffi/csrc/mbcrypto.c": $sha_mbcrypto_c,
      "libs/crypto_ffi/csrc/mbcrypto.h": $sha_mbcrypto_h,
      "ffi/c/src/silverfire_client.c": $sha_sf_client_c,
      "ffi/c/include/silverfire.h": $sha_sf_h,
      "libs/silverfire_mt/csrc/sfmt_pool.c": $sha_sfmt_pool_c
    },
    harnesses: .,
    summary: {
      positive_total: $positive_total,
      positive_passed: $positive_passed,
      negative_control_refuted: $neg_refuted,
      total_properties_proved: $total_props_proved,
      total_unwinding_failures: $total_unwind_fails,
      total_elapsed_ms: $total_elapsed_ms,
      verdict: $verdict
    }
  }' "${HARNESS_JSON_LINES}" > "${OUT_PATH}"

echo "[cbmc] receipt=${OUT_PATH} verdict=${OVERALL_VERDICT} positive=${POSITIVE_PASSED}/${POSITIVE_TOTAL} neg_control_refuted=${NEG_CONTROL_REFUTED} total_props_proved=${TOTAL_PROPS_PROVED} unwind_fails=${TOTAL_UNWIND_FAILS} elapsed_ms=${TOTAL_ELAPSED_MS}"
exit "${FINAL_RC}"
