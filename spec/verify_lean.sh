#!/bin/sh
# Reproducible Lean 4.35.0 / Veil 2.0 build and kernel axiom audit for `spec/`.
# Pure POSIX sh + lake/lean (zero Python).
#
# Usage:
#   (cd spec && ./verify_lean.sh [--receipt <path>])
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)"

# Prepend user toolchain dirs when present.
for _dir in \
  "${HOME:-}/.elan/bin" \
  "${HOME:-}/.moon/bin" \
  "${HOME:-}/.local/bin" \
  "${HOME:-}/.local/share/mise/installs/node/latest/bin"; do
  if [ -d "$_dir" ]; then
    case ":${PATH}:" in
      *":${_dir}:"*) ;;
      *) PATH="${_dir}:${PATH}" ;;
    esac
  fi
done
export PATH
export LC_ALL="${LC_ALL:-C}"
export TZ="${TZ:-UTC}"

RECEIPT_PATH="$SCRIPT_DIR/receipts/lean-build-receipt.json"
MEM_MAX="${SELUNE_MEMORY_MAX:-8G}"
SWAP_MAX="${SELUNE_SWAP_MAX:-2G}"

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      echo "Usage: $0 [--receipt <path>]"
      exit 0
      ;;
    --receipt)
      if [ $# -lt 2 ]; then
        echo "[verify_lean] ERROR: --receipt requires a path" >&2
        exit 2
      fi
      RECEIPT_PATH="$2"
      shift 2
      ;;
    *)
      echo "[verify_lean] ERROR: unknown option '$1'" >&2
      exit 2
      ;;
  esac
done

run_scoped() {
  if [ "${SELUNE_NO_SCOPE:-0}" != "1" ] \
    && [ "$(uname -s)" = "Linux" ] \
    && command -v systemd-run >/dev/null 2>&1 \
    && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then
    systemd-run --user --scope --quiet \
      -p "MemoryMax=${MEM_MAX}" \
      -p "MemorySwapMax=${SWAP_MAX}" \
      -- "$@"
  else
    "$@"
  fi
}

if ! command -v lake >/dev/null 2>&1; then
  echo "[verify_lean] ERROR: 'lake' not found on PATH" >&2
  exit 1
fi
if ! command -v lean >/dev/null 2>&1; then
  echo "[verify_lean] ERROR: 'lean' not found on PATH" >&2
  exit 1
fi

BUILD_LOG="$(mktemp "${TMPDIR:-/tmp}/selune-lean-build-XXXXXX.log")"
AUDIT_LOG="$(mktemp "${TMPDIR:-/tmp}/selune-lean-audit-XXXXXX.log")"
cleanup() {
  rm -f "${BUILD_LOG:?}" "${AUDIT_LOG:?}"
}
trap cleanup EXIT INT TERM

TS_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
GIT_HEAD="$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
GIT_TREE="$(git -C "$REPO_ROOT" rev-parse 'HEAD^{tree}' 2>/dev/null || echo unknown)"
LEAN_VER="$(lean --version 2>/dev/null | head -n 1 | tr '"' "'" || echo unknown)"

cd "$SCRIPT_DIR"

BUILD_RC=0
run_scoped lake build >"$BUILD_LOG" 2>&1 || BUILD_RC=$?
cat "$BUILD_LOG"

LAKE_JOBS="$(sed -n 's/.*Build completed successfully (\([0-9][0-9]*\) jobs).*/\1/p' "$BUILD_LOG" | tail -n 1)"
if [ -z "$LAKE_JOBS" ]; then
  LAKE_JOBS=0
fi

SORRY_WARNINGS="$(grep -c "declaration uses 'sorry'" "$BUILD_LOG" || true)"

AUDIT_RC=0
if [ "$BUILD_RC" -eq 0 ] && [ -f "$SCRIPT_DIR/ProofAudit.lean" ]; then
  run_scoped lake env lean ProofAudit.lean >"$AUDIT_LOG" 2>&1 || AUDIT_RC=$?
  cat "$AUDIT_LOG"
else
  AUDIT_RC=1
fi

THEOREMS_AUDITED="$(sed -n 's/.*PROOF_AUDIT_OK: \([0-9][0-9]*\)\/.*/\1/p' "$AUDIT_LOG" | tail -n 1)"
if [ -z "$THEOREMS_AUDITED" ]; then
  THEOREMS_AUDITED=0
fi
SORRY_AX_HITS="$(grep -c "sorryAx" "$AUDIT_LOG" || true)"
TOTAL_SORRY=$((SORRY_WARNINGS + SORRY_AX_HITS))

FINAL_RC=0
STATUS_WORD="failed"
if [ "$BUILD_RC" -eq 0 ] \
  && [ "$AUDIT_RC" -eq 0 ] \
  && [ "$TOTAL_SORRY" -eq 0 ] \
  && [ "$THEOREMS_AUDITED" -gt 0 ] \
  && grep -q "PROOF_AUDIT_OK:" "$AUDIT_LOG"; then
  STATUS_WORD="proved"
  FINAL_RC=0
else
  STATUS_WORD="failed"
  FINAL_RC=1
fi

mkdir -p "$(dirname "$RECEIPT_PATH")"
cat >"$RECEIPT_PATH" <<EOF
{
  "command": "(cd spec && ./verify_lean.sh)",
  "timestamp_utc": "${TS_UTC}",
  "git_head": "${GIT_HEAD}",
  "git_tree": "${GIT_TREE}",
  "lean_version": "${LEAN_VER}",
  "memory_max": "${MEM_MAX}",
  "lake_jobs": ${LAKE_JOBS},
  "theorems_audited": ${THEOREMS_AUDITED},
  "axioms": ["propext", "Classical.choice", "Quot.sound"],
  "sorry_count": ${TOTAL_SORRY},
  "build_exit_code": ${BUILD_RC},
  "audit_exit_code": ${AUDIT_RC},
  "status": "${STATUS_WORD}"
}
EOF

echo "[verify_lean] receipt=${RECEIPT_PATH} status=${STATUS_WORD} lake_jobs=${LAKE_JOBS} theorems_audited=${THEOREMS_AUDITED} sorry=${TOTAL_SORRY}"
exit "$FINAL_RC"
