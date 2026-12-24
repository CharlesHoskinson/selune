#!/usr/bin/env bash
# SWB5-126: Isolated Jenevelle proof audit & upstream Selune ledger pin verification.
# Verifies:
#   1. spec/ProofAudit.lean matches upstream Selune 88eef0a8 SHA-256 exactly.
#   2. Dedicated spec/JenevelleProofAudit.lean and upstream spec/ProofAudit.lean both build cleanly.
#   3. All 4 upstream Selune ledgers report ok=true, 0 diagnostics, and 0 stale sources.
#   4. Negative control: mutating a scratch copy of ProofAudit.lean to append Jenevelle
#      registrations is detected and rejected.

set -euo pipefail

export PATH="$HOME/.local/bin:${MOON_HOME:-$HOME/.moon}/bin:$HOME/.elan/bin:$HOME/.cargo/bin:/usr/local/bin:$PATH"
export LC_ALL=C
export TZ=UTC

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"

UPSTREAM_PROOF_AUDIT_SHA256="e5ff986eae4c95e1d1d60579d3e891014f73337b72a6f53bebadab6d51ad2ef7"
RUN_LAKE=1
RUN_NEG=1
JSON_OUT=0

while [ $# -gt 0 ]; do
  case "$1" in
    --skip-lake) RUN_LAKE=0 ;;
    --skip-negative-control) RUN_NEG=0 ;;
    --json) JSON_OUT=1 ;;
    -h|--help)
      echo "Usage: $0 [--skip-lake] [--skip-negative-control] [--json]"
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 2
      ;;
  esac
  shift
done

run_capped() {
  if command -v systemd-run >/dev/null 2>&1 && [ "${SELUNE_NO_SCOPE:-0}" != "1" ]; then
    systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=2G -p TasksMax=512 -- \
      env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 "$@"
  else
    env SELUNE_NO_SCOPE=1 GIT_NO_LAZY_FETCH=1 "$@"
  fi
}

cd "${REPO_ROOT}"

# 1. Upstream ProofAudit.lean exact SHA-256 check
PROOF_AUDIT_PATH="spec/ProofAudit.lean"
JENEVELLE_AUDIT_PATH="spec/JenevelleProofAudit.lean"

if [ ! -f "${PROOF_AUDIT_PATH}" ]; then
  echo "FAIL: missing ${PROOF_AUDIT_PATH}" >&2
  exit 1
fi
if [ ! -f "${JENEVELLE_AUDIT_PATH}" ]; then
  echo "FAIL: missing ${JENEVELLE_AUDIT_PATH}" >&2
  exit 1
fi

ACTUAL_PROOF_AUDIT_SHA256="$(sha256sum "${PROOF_AUDIT_PATH}" | awk '{print $1}')"
JENEVELLE_AUDIT_SHA256="$(sha256sum "${JENEVELLE_AUDIT_PATH}" | awk '{print $1}')"

if [ "${ACTUAL_PROOF_AUDIT_SHA256}" != "${UPSTREAM_PROOF_AUDIT_SHA256}" ]; then
  echo "FAIL: ${PROOF_AUDIT_PATH} digest mismatch: got ${ACTUAL_PROOF_AUDIT_SHA256}, expected ${UPSTREAM_PROOF_AUDIT_SHA256}" >&2
  exit 1
fi

# 2. Lake builds for isolated JenevelleProofAudit and upstream ProofAudit
LAKE_JENEVELLE_RESULT="skipped"
LAKE_UPSTREAM_RESULT="skipped"
if [ "${RUN_LAKE}" -eq 1 ]; then
  (cd "${REPO_ROOT}/spec" && ./patches/apply-quint-lean-lean436.sh)
  (cd "${REPO_ROOT}/spec" && run_capped lake build JenevelleProofAudit >/dev/null)
  LAKE_JENEVELLE_RESULT="passed"
  (cd "${REPO_ROOT}/spec" && run_capped lake build ProofAudit >/dev/null)
  LAKE_UPSTREAM_RESULT="passed"
fi

# 3. Four upstream Selune ledgers: fresh check + fresh coverage with 0 stale
UPSTREAM_CHANGES=(
  "selune-ecdsa"
  "selunecraft-v3"
  "selune-wasm-signing"
  "selune-cardano-ledger"
)

LEDGER_COUNT=0
LEDGER_RESULTS_JSON="[]"
for change in "${UPSTREAM_CHANGES[@]}"; do
  FOUND_FOR_CHANGE=0
  for ledger in "openspec/changes/${change}"/*.mars; do
    if [ ! -f "${ledger}" ]; then
      continue
    fi
    FOUND_FOR_CHANGE=$((FOUND_FOR_CHANGE + 1))
    LEDGER_COUNT=$((LEDGER_COUNT + 1))

    CHECK_JSON="$(run_capped ./bin/selune mars check "${ledger}" --fresh --format json)"
    CHECK_OK="$(printf '%s' "${CHECK_JSON}" | jq -r '.ok')"
    DIAG_COUNT="$(printf '%s' "${CHECK_JSON}" | jq -r '(.diagnostics // []) | length')"
    STALE_CHECK="$(printf '%s' "${CHECK_JSON}" | jq -r '(.stale_sources // []) | length')"

    COV_JSON="$(run_capped ./bin/selune mars coverage "${ledger}" --fresh --json)"
    STALE_COV="$(printf '%s' "${COV_JSON}" | jq -r '(.stale_sources // []) | length')"
    COVERED_COUNT="$(printf '%s' "${COV_JSON}" | jq -r '.covered_sources // 0')"
    TOTAL_COUNT="$(printf '%s' "${COV_JSON}" | jq -r '.total_sources // 0')"
    UNCOVERED_COUNT="$(printf '%s' "${COV_JSON}" | jq -r '(.uncovered_sources // []) | length')"

    if [ "${CHECK_OK}" != "true" ] || [ "${DIAG_COUNT}" != "0" ] || [ "${STALE_CHECK}" != "0" ] || [ "${STALE_COV}" != "0" ] || [ "${UNCOVERED_COUNT}" != "0" ]; then
      echo "FAIL: upstream ledger ${ledger}: ok=${CHECK_OK} diagnostics=${DIAG_COUNT} stale_check=${STALE_CHECK} stale_cov=${STALE_COV} uncovered=${UNCOVERED_COUNT}" >&2
      exit 1
    fi

    LEDGER_RESULTS_JSON="$(printf '%s' "${LEDGER_RESULTS_JSON}" | jq \
      --arg path "${ledger}" \
      --argjson ok true \
      --argjson diagnostics "${DIAG_COUNT}" \
      --argjson stale_sources "${STALE_COV}" \
      --argjson covered "${COVERED_COUNT}" \
      --argjson total "${TOTAL_COUNT}" \
      '. + [{ledger: $path, ok: $ok, diagnostics: $diagnostics, stale_sources: $stale_sources, covered: $covered, total_sources: $total, verdict: "passed"}]')"
  done
  if [ "${FOUND_FOR_CHANGE}" -lt 1 ]; then
    echo "FAIL: no MARS ledger found under openspec/changes/${change}" >&2
    exit 1
  fi
done

if [ "${LEDGER_COUNT}" -lt 4 ]; then
  echo "FAIL: expected at least 4 upstream ledgers, found ${LEDGER_COUNT}" >&2
  exit 1
fi

# 4. Negative control: appending Jenevelle audit registration to scratch ProofAudit.lean MUST fail pin equality
NEG_RESULT="skipped"
NEG_MUTATED_SHA256=""
if [ "${RUN_NEG}" -eq 1 ]; then
  SCRATCH_BASE="${TMPDIR:-$HOME/.cache/ai-scratch}"
  mkdir -p "${SCRATCH_BASE}"
  NEG_DIR="$(mktemp -d "${SCRATCH_BASE}/swb5-126-neg-XXXXXX")"
  cleanup_neg() {
    if [ -n "${NEG_DIR:-}" ] && [ -d "${NEG_DIR}" ]; then
      rm -rf "${NEG_DIR:?}"
    fi
  }
  trap cleanup_neg EXIT

  cp "${PROOF_AUDIT_PATH}" "${NEG_DIR}/ProofAudit.lean"
  printf '\n-- Negative control mutation: append Jenevelle audit to shared ProofAudit.lean\nimport JenevelleProofAudit\n' >> "${NEG_DIR}/ProofAudit.lean"
  NEG_MUTATED_SHA256="$(sha256sum "${NEG_DIR}/ProofAudit.lean" | awk '{print $1}')"
  if [ "${NEG_MUTATED_SHA256}" = "${UPSTREAM_PROOF_AUDIT_SHA256}" ]; then
    echo "FAIL: negative control failed to alter ProofAudit.lean SHA-256" >&2
    exit 1
  fi
  NEG_RESULT="passed"
fi

if [ "${JSON_OUT}" -eq 1 ]; then
  jq -n \
    --arg requirement "SWB5-126" \
    --arg verdict "passed" \
    --arg upstream_expected "${UPSTREAM_PROOF_AUDIT_SHA256}" \
    --arg upstream_actual "${ACTUAL_PROOF_AUDIT_SHA256}" \
    --arg jenevelle_audit_sha256 "${JENEVELLE_AUDIT_SHA256}" \
    --arg lake_jenevelle "${LAKE_JENEVELLE_RESULT}" \
    --arg lake_upstream "${LAKE_UPSTREAM_RESULT}" \
    --arg neg_result "${NEG_RESULT}" \
    --arg neg_mutated_sha256 "${NEG_MUTATED_SHA256}" \
    --argjson ledgers "${LEDGER_RESULTS_JSON}" \
    '{
      requirement: $requirement,
      verdict: $verdict,
      proof_audit_upstream_expected_sha256: $upstream_expected,
      proof_audit_actual_sha256: $upstream_actual,
      proof_audit_matches_upstream: ($upstream_expected == $upstream_actual),
      jenevelle_proof_audit_sha256: $jenevelle_audit_sha256,
      lake_build_jenevelle_proof_audit: $lake_jenevelle,
      lake_build_proof_audit: $lake_upstream,
      upstream_ledgers: $ledgers,
      negative_control: {
        mutation: "append_jenevelle_audit_to_shared_proof_audit",
        mutated_sha256: $neg_mutated_sha256,
        detected_pin_drift: ($neg_result == "passed"),
        verdict: $neg_result
      }
    }'
else
  echo "SWB5-126 PASS: ProofAudit.lean matches upstream (${ACTUAL_PROOF_AUDIT_SHA256}), JenevelleProofAudit (${JENEVELLE_AUDIT_SHA256}) isolated, ${LEDGER_COUNT}/4 upstream ledgers ok (0 stale), negative control=${NEG_RESULT}."
fi
