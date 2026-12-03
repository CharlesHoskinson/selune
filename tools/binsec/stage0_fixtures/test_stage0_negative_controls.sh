#!/usr/bin/env bash
# Stage-0 Negative-Control & Fail-Closed Self-Test (SFC-024)
# Pure bash (zero Python).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../.." && pwd)"
VERIFY_SH="${SCRIPT_DIR}/build_and_verify_stage0.sh"

TMP_ROOT="/mnt/ai-scratch/selune-stage0-selftest"
if [ ! -d "/mnt/ai-scratch" ] || [ ! -w "/mnt/ai-scratch" ]; then
  TMP_ROOT="/tmp/selune-stage0-selftest"
fi
rm -rf "${TMP_ROOT:?}"
mkdir -p "${TMP_ROOT:?}"
trap 'rm -rf "${TMP_ROOT:?}"' EXIT

echo "=== Negative Control 1: Fail-Closed when BINSEC is absent ==="
MISSING_JSON="${TMP_ROOT}/missing-tool.json"
set +e
env -i HOME="/nonexistent-home-c03" PATH="/usr/bin:/bin" \
  "$VERIFY_SH" --cc clang --out-dir "${TMP_ROOT}/missing-out" --json-out "$MISSING_JSON" \
  > "${TMP_ROOT}/missing.log" 2>&1
RC=$?
set -e
if [ "$RC" -eq 0 ]; then
  echo "FAIL: build_and_verify_stage0.sh exited 0 when binsec was missing!" >&2
  exit 1
fi
MISSING_STATUS="$(jq -r '.status' "$MISSING_JSON")"
MISSING_QUAL="$(jq -r '.stage0_qualified' "$MISSING_JSON")"
if [ "$MISSING_STATUS" != "missing_tool" ] || [ "$MISSING_QUAL" != "false" ]; then
  echo "FAIL: expected status=missing_tool & stage0_qualified=false, got status=$MISSING_STATUS qual=$MISSING_QUAL" >&2
  exit 1
fi
echo "PASS|neg_control_missing_tool|rc=${RC}|status=${MISSING_STATUS}|stage0_qualified=${MISSING_QUAL}"

echo "=== Negative Control 2: Lock & Receipt JSON Integrity + Non-Upgradable Guard ==="
for f in \
  "${REPO_ROOT}/tools/toolchain-locks/binsec-tool-lock.json" \
  "${REPO_ROOT}/tools/toolchain-locks/jasmin-ocaml-lock.json" \
  "${REPO_ROOT}/receipts/sfc024-stage0-tool-qual-v040.json"; do
  jq empty "$f"
  ce="$(jq -r '.evidence_ceiling' "$f")"
  ptc="$(jq -r '.promotes_to_ct' "$f")"
  if [ "$ce" != "L0" ] || [ "$ptc" != "false" ]; then
    echo "FAIL: $f violates L0 non-upgradable policy (ceiling=$ce promotes_to_ct=$ptc)" >&2
    exit 1
  fi
done

EXPORT_ACTUAL="$(sha256sum "${REPO_ROOT}/tools/toolchain-locks/opam-selune-v040-5.3.0.export" | awk '{print $1}')"
EXPORT_PINNED="$(jq -r '.opam_switch.export_sha256' "${REPO_ROOT}/tools/toolchain-locks/binsec-tool-lock.json")"
if [ "$EXPORT_ACTUAL" != "$EXPORT_PINNED" ]; then
  echo "FAIL: opam export digest mismatch actual=$EXPORT_ACTUAL pinned=$EXPORT_PINNED" >&2
  exit 1
fi

CLOSES_LEN="$(jq '.closes | length' "${REPO_ROOT}/receipts/sfc024-stage0-tool-qual-v040.json")"
UPGRADES_LEN="$(jq '.upgrades | length' "${REPO_ROOT}/receipts/sfc024-stage0-tool-qual-v040.json")"
if [ "$CLOSES_LEN" -ne 0 ] || [ "$UPGRADES_LEN" -ne 0 ]; then
  echo "FAIL: SFC-024 receipt must not close or upgrade any row (closes=$CLOSES_LEN upgrades=$UPGRADES_LEN)" >&2
  exit 1
fi
echo "PASS|lock_and_receipt_integrity|export_sha256=${EXPORT_ACTUAL}|closes=0|upgrades=0"

echo "=== Positive + Planted-Leak Live Run (clang) ==="
LIVE_JSON="${TMP_ROOT}/live-clang.json"
"$VERIFY_SH" --cc clang --out-dir "${TMP_ROOT}/live-out" --json-out "$LIVE_JSON"
LIVE_QUAL="$(jq -r '.stage0_qualified' "$LIVE_JSON")"
LIVE_FAILS="$(jq -r '.fail_count' "$LIVE_JSON")"
if [ "$LIVE_QUAL" != "true" ] || [ "$LIVE_FAILS" -ne 0 ]; then
  echo "FAIL: live Stage-0 run failed (qual=$LIVE_QUAL fails=$LIVE_FAILS)" >&2
  exit 1
fi
echo "PASS|live_stage0_self_test|qualified=${LIVE_QUAL}|pass=$(jq -r '.pass_count' "$LIVE_JSON")|fail=${LIVE_FAILS}"
