#!/bin/sh
# Reproducible Lean 4.36.0 / Veil v4.36.0 build and kernel axiom audit for `spec/`.
# Pure POSIX sh + lake/lean + sha256sum (zero Python).
#
# Enforces clean git working tree by default (fail-closed for CI & release).
# Pass `--allow-dirty` only during pre-commit sync; receipt records `working_tree_dirty`,
# `git_tree_sha` (via `git write-tree`), and `lean_file_sha256` for every `spec/*.lean`.
#
# Usage:
#   (cd spec && ./verify_lean.sh [--allow-dirty] [--receipt <path>])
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
MEM_MAX="${SELUNE_MEMORY_MAX:-16G}"
SWAP_MAX="${SELUNE_SWAP_MAX:-2G}"
ALLOW_DIRTY=0

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      echo "Usage: $0 [--allow-dirty] [--receipt <path>]"
      exit 0
      ;;
    --allow-dirty)
      ALLOW_DIRTY=1
      shift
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

hash_file() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" | awk '{print $1}'
  else
    echo "[verify_lean] ERROR: neither sha256sum nor shasum found on PATH" >&2
    exit 1
  fi
}

# Refuse heavy work while the host disk governor holds its STOP flag.
STOP_FLAG="${XDG_RUNTIME_DIR:-/run/user/$(id -u 2>/dev/null || echo 0)}/disk-governor/STOP"
if [ -e "$STOP_FLAG" ]; then
  echo "[verify_lean] ERROR: disk governor STOP flag present ($STOP_FLAG); free disk space first" >&2
  exit 4
fi

# Ambient LEAN_PATH is never honoured; Lake sets the search path from spec/.
unset LEAN_PATH

if ! command -v lake >/dev/null 2>&1; then
  echo "[verify_lean] ERROR: 'lake' not found on PATH" >&2
  exit 1
fi
if ! command -v lean >/dev/null 2>&1; then
  echo "[verify_lean] ERROR: 'lean' not found on PATH" >&2
  exit 1
fi

# Fail closed on dirty working tree unless --allow-dirty is explicitly supplied.
DIRTY_LINES="$(git -C "$REPO_ROOT" status --porcelain 2>/dev/null || true)"
if [ -n "$DIRTY_LINES" ]; then
  GIT_DIRTY="true"
  if [ "$ALLOW_DIRTY" -ne 1 ]; then
    echo "[verify_lean] ERROR: git working tree is dirty; commit/stash changes or pass --allow-dirty" >&2
    printf '%s\n' "$DIRTY_LINES" | head -n 20 >&2
    exit 3
  fi
else
  GIT_DIRTY="false"
fi

BUILD_LOG="$(mktemp "${TMPDIR:-/tmp}/selune-lean-build-XXXXXX.log")"
AUDIT_LOG="$(mktemp "${TMPDIR:-/tmp}/selune-lean-audit-XXXXXX.log")"
ECDSA_AUDIT_LOG="$(mktemp "${TMPDIR:-/tmp}/selune-ecdsa-audit-XXXXXX.log")"
TMP_IDX="$(mktemp "${TMPDIR:-/tmp}/selune-git-idx-XXXXXX")"
SHA_JSON="$(mktemp "${TMPDIR:-/tmp}/selune-lean-sha-XXXXXX.json")"
cleanup() {
  rm -f "${BUILD_LOG:?}" "${AUDIT_LOG:?}" "${ECDSA_AUDIT_LOG:?}" "${TMP_IDX:?}" "${SHA_JSON:?}"
}
trap cleanup EXIT INT TERM

TS_UTC="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
GIT_HEAD="$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || echo unknown)"
GIT_HEAD_TREE="$(git -C "$REPO_ROOT" rev-parse 'HEAD^{tree}' 2>/dev/null || echo unknown)"
if [ "$GIT_DIRTY" = "false" ]; then
  GIT_TREE_SHA="$(git -C "$REPO_ROOT" write-tree 2>/dev/null || echo unknown)"
else
  GIT_REAL_IDX="$(cd "$REPO_ROOT" && git rev-parse --path-format=absolute --git-path index 2>/dev/null || true)"
  if [ -n "$GIT_REAL_IDX" ] && [ -f "$GIT_REAL_IDX" ]; then
    cp "$GIT_REAL_IDX" "$TMP_IDX"
    GIT_INDEX_FILE="$TMP_IDX" git -C "$REPO_ROOT" add -u 2>/dev/null || true
    GIT_INDEX_FILE="$TMP_IDX" git -C "$REPO_ROOT" add -- spec 2>/dev/null || true
    GIT_TREE_SHA="$(GIT_INDEX_FILE="$TMP_IDX" git -C "$REPO_ROOT" write-tree 2>/dev/null || echo unknown)"
  else
    GIT_TREE_SHA="$(git -C "$REPO_ROOT" write-tree 2>/dev/null || echo unknown)"
  fi
fi
# Resolve Lean from spec/ so elan reads spec/lean-toolchain, not the caller's directory.
LEAN_VER="$( (cd "$SCRIPT_DIR" && lean --version) 2>/dev/null | head -n 1 | tr '"' "'" || true)"
[ -n "$LEAN_VER" ] || LEAN_VER="unknown"

# Hash every .lean file under spec/ (excluding .lake/) in deterministic sorted order.
LEAN_FILES="$(find "$SCRIPT_DIR" -path '*/.lake' -prune -o -name '*.lean' -print | LC_ALL=C sort)"
{
  printf '{\n'
  _first=1
  for _f in $LEAN_FILES; do
    _rel="spec/${_f#"${SCRIPT_DIR}/"}"
    _sha="$(hash_file "$_f")"
    if [ "$_first" -eq 0 ]; then
      printf ',\n'
    fi
    printf '    "%s": "%s"' "$_rel" "$_sha"
    _first=0
  done
  printf '\n  }'
} >"$SHA_JSON"

cd "$SCRIPT_DIR"

# The pinned quint-lean needs a carried patch on Lean 4.36.0 (see the script header).
"$SCRIPT_DIR/patches/apply-quint-lean-lean436.sh"

BUILD_RC=0
run_scoped lake build >"$BUILD_LOG" 2>&1 || BUILD_RC=$?
cat "$BUILD_LOG"

LAKE_JOBS="$(sed -n 's/.*Build completed successfully (\([0-9][0-9]*\) jobs).*/\1/p' "$BUILD_LOG" | tail -n 1)"
if [ -z "$LAKE_JOBS" ]; then
  LAKE_JOBS=0
fi

SORRY_WARNINGS="$(grep -c "declaration uses 'sorry'" "$BUILD_LOG" || true)"

ECDSA_AUDIT_RC=0
if [ "$BUILD_RC" -eq 0 ] && [ -f "$SCRIPT_DIR/EcdsaProofAudit.lean" ]; then
  run_scoped lake env lean EcdsaProofAudit.lean >"$ECDSA_AUDIT_LOG" 2>&1 || ECDSA_AUDIT_RC=$?
  cat "$ECDSA_AUDIT_LOG"
else
  ECDSA_AUDIT_RC=1
fi

ECDSA_THEOREMS_AUDITED="$(sed -n 's/.*ECDSA_PROOF_AUDIT_OK: \([0-9][0-9]*\)\/.*/\1/p' "$ECDSA_AUDIT_LOG" | tail -n 1)"
if [ -z "$ECDSA_THEOREMS_AUDITED" ]; then
  ECDSA_THEOREMS_AUDITED=0
fi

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

SORRY_AX_HITS_ALL="$(grep -c "sorryAx" "$AUDIT_LOG" || true)"
SORRY_AX_HITS_ECDSA="$(grep -c "sorryAx" "$ECDSA_AUDIT_LOG" || true)"
TOTAL_SORRY=$((SORRY_WARNINGS + SORRY_AX_HITS_ALL + SORRY_AX_HITS_ECDSA))

FINAL_RC=0
STATUS_WORD="failed"
if [ "$BUILD_RC" -eq 0 ] \
  && [ "$ECDSA_AUDIT_RC" -eq 0 ] \
  && [ "$AUDIT_RC" -eq 0 ] \
  && [ "$TOTAL_SORRY" -eq 0 ] \
  && [ "$ECDSA_THEOREMS_AUDITED" -gt 0 ] \
  && [ "$THEOREMS_AUDITED" -gt 0 ] \
  && grep -q "ECDSA_PROOF_AUDIT_OK:" "$ECDSA_AUDIT_LOG" \
  && grep -q "PROOF_AUDIT_OK:" "$AUDIT_LOG"; then
  STATUS_WORD="proved"
  FINAL_RC=0
else
  STATUS_WORD="failed"
  FINAL_RC=1
fi

if [ "$ALLOW_DIRTY" -eq 1 ]; then
  ALLOW_DIRTY_JSON="true"
  CMD_STR="(cd spec && ./verify_lean.sh --allow-dirty)"
else
  ALLOW_DIRTY_JSON="false"
  CMD_STR="(cd spec && ./verify_lean.sh)"
fi

LEAN_SHA_BLOCK="$(cat "$SHA_JSON")"
mkdir -p "$(dirname "$RECEIPT_PATH")"
cat >"$RECEIPT_PATH" <<EOF
{
  "command": "${CMD_STR}",
  "timestamp_utc": "${TS_UTC}",
  "git_head": "${GIT_HEAD}",
  "git_head_tree": "${GIT_HEAD_TREE}",
  "git_tree": "${GIT_TREE_SHA}",
  "git_tree_sha": "${GIT_TREE_SHA}",
  "working_tree_dirty": ${GIT_DIRTY},
  "allow_dirty": ${ALLOW_DIRTY_JSON},
  "lean_version": "${LEAN_VER}",
  "memory_max": "${MEM_MAX}",
  "lake_jobs": ${LAKE_JOBS},
  "ecdsa_theorems_audited": ${ECDSA_THEOREMS_AUDITED},
  "theorems_audited": ${THEOREMS_AUDITED},
  "axioms": ["propext", "Classical.choice", "Quot.sound"],
  "sorry_count": ${TOTAL_SORRY},
  "build_exit_code": ${BUILD_RC},
  "ecdsa_audit_exit_code": ${ECDSA_AUDIT_RC},
  "audit_exit_code": ${AUDIT_RC},
  "lean_file_sha256": ${LEAN_SHA_BLOCK},
  "status": "${STATUS_WORD}"
}
EOF

echo "[verify_lean] receipt=${RECEIPT_PATH} status=${STATUS_WORD} lake_jobs=${LAKE_JOBS} ecdsa_theorems_audited=${ECDSA_THEOREMS_AUDITED} theorems_audited=${THEOREMS_AUDITED} sorry=${TOTAL_SORRY} git_tree_sha=${GIT_TREE_SHA}"
exit "$FINAL_RC"
