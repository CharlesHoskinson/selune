#!/usr/bin/env bash
# Pure POSIX bash B8 claims-hygiene linter (ZERO Python):
#   1. Extracts symbol names cited in `x-evidence.control` lines of
#      `openspec/changes/selune-ecdsa/obligations.mars` and verifies they exist
#      in `proofs/crypto/`, `libs/crypto_proof_kernels/`, or cited `*.policy.json`
#      `required_symbols`.
#   2. Checks every `libs/.../*.mbt:A-B` or `libs/.../*.mbt:N` citation inside
#      `spec/silverfire_field_bv_proofs.lean` and `spec/ecdsa_algebra_proofs.lean`
#      for file existence, in-bounds line range, and nearby cited symbol match.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
LEDGER=""

usage() {
  cat <<'EOF'
Usage: check-control-symbols-and-citations.sh [--root DIR] [--ledger PATH]

Checks:
  1. Symbols cited in `x-evidence.control` of `openspec/changes/selune-ecdsa/obligations.mars`
     resolve in `proofs/crypto/`, `libs/crypto_proof_kernels/`, or `*.policy.json` `required_symbols`.
  2. Every `libs/.../*.mbt:A-B` or `:N` citation in `spec/silverfire_field_bv_proofs.lean`
     and `spec/ecdsa_algebra_proofs.lean` exists, is in-bounds, and matches its cited symbol.
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --root)
      [ $# -ge 2 ] || { echo "ERROR: --root requires a directory" >&2; exit 2; }
      REPO_ROOT="$2"
      shift 2
      ;;
    --ledger)
      [ $# -ge 2 ] || { echo "ERROR: --ledger requires a file path" >&2; exit 2; }
      LEDGER="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

[ -n "$LEDGER" ] || LEDGER="$REPO_ROOT/openspec/changes/selune-ecdsa/obligations.mars"
[ -f "$LEDGER" ] || { echo "[b8-lint] ERROR: ledger not found: $LEDGER" >&2; exit 1; }

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/selune-b8-lint.XXXXXX")"
trap 'rm -rf "${TMP_DIR:?}"' EXIT

SYM_FILE="${TMP_DIR}/proof_symbols.txt"
CONST_FILE="${TMP_DIR}/crypto_consts.txt"
: > "$SYM_FILE"
: > "$CONST_FILE"

# ---------------------------------------------------------------------------
# Build authoritative symbol table from:
#   - proofs/crypto/*.mbt
#   - libs/crypto_proof_kernels/*.mbt (when present)
#   - openspec/changes/selune-ecdsa/receipts/*.policy.json (`required_symbols`)
# ---------------------------------------------------------------------------
collect_mbt_symbols() {
  local dir="$1"
  local out="$2"
  [ -d "$dir" ] || return 0
  local f
  for f in "$dir"/*.mbt; do
    [ -f "$f" ] || continue
    case "$f" in
      *_test.mbt|*_wbtest.mbt) continue ;;
    esac
    awk '
      /^[[:space:]]*(pub(\([^)]*\))?[[:space:]]+)?(fn|const|let)[[:space:]]+/ {
        line = $0
        sub(/^[[:space:]]*(pub(\([^)]*\))?[[:space:]]+)?(fn|const|let)[[:space:]]+/, "", line)
        sub(/[^a-zA-Z0-9_:].*/, "", line)
        if (line != "") {
          print line
          if (index(line, "::") > 0) {
            sub(/.*::/, "", line)
            if (line != "") print line
          }
        }
      }
    ' "$f" >> "$out"
  done
}

collect_mbt_symbols "$REPO_ROOT/proofs/crypto" "$SYM_FILE"
collect_mbt_symbols "$REPO_ROOT/libs/crypto_proof_kernels" "$SYM_FILE"

POLICY_DIR="$REPO_ROOT/openspec/changes/selune-ecdsa/receipts"
if [ -d "$POLICY_DIR" ]; then
  for pf in "$POLICY_DIR"/*.policy.json; do
    [ -f "$pf" ] || continue
    if command -v jq >/dev/null 2>&1; then
      jq -r '(.required_symbols // [])[]' "$pf" 2>/dev/null >> "$SYM_FILE" || true
    else
      awk '
        /"required_symbols"[[:space:]]*:/ { in_arr=1; next }
        in_arr && /\]/ { in_arr=0; next }
        in_arr {
          line=$0
          while (match(line, /"[a-zA-Z0-9_:]+"/)) {
            s = substr(line, RSTART+1, RLENGTH-2)
            print s
            line = substr(line, RSTART+RLENGTH)
          }
        }
      ' "$pf" >> "$SYM_FILE"
    fi
  done
fi

# Collect exported crypto constants (e.g. MAX_RFC6979_RETRIES) for constant citations
for cdir in "$REPO_ROOT"/libs/crypto_*; do
  [ -d "$cdir" ] || continue
  collect_mbt_symbols "$cdir" "$CONST_FILE"
done

LC_ALL=C sort -u -o "$SYM_FILE" "$SYM_FILE"
LC_ALL=C sort -u -o "$CONST_FILE" "$CONST_FILE"

# ---------------------------------------------------------------------------
# Check 1: Verify `x-evidence.control` symbols on `moon-prove` requirements
#          (and flag any phantom kernel names anywhere in `x-evidence.control`)
# ---------------------------------------------------------------------------
CONTROL_CHECKED=0
CONTROL_ERRORS=0

CTRL_ROWS="${TMP_DIR}/control_rows.tsv"
awk '
  /^[[:space:]]*requirement[[:space:]]+/ {
    req = $2
    sub(/:$/, "", req)
    lane = ""
    next
  }
  /^[[:space:]]*end([[:space:]]|$)/ {
    req = ""
    lane = ""
    next
  }
  /x-evidence\.lane[[:space:]]+"/ {
    l = $0
    sub(/.*x-evidence\.lane[[:space:]]+"/, "", l)
    sub(/".*/, "", l)
    lane = l
    next
  }
  /x-evidence\.control[[:space:]]+"/ {
    c = $0
    sub(/.*x-evidence\.control[[:space:]]+"/, "", c)
    sub(/".*/, "", c)
    printf "%d\t%s\t%s\t%s\n", NR, req, lane, c
  }
' "$LEDGER" > "$CTRL_ROWS"

while IFS=$'\t' read -r lineno req lane ctrl_text; do
  [ -n "$ctrl_text" ] || continue

  # Always reject known phantom symbols on non-moon-prove lanes too
  if [ "$lane" != "moon-prove" ]; then
    for phantom in in_nonzero_range lt_u256_limb_guard; do
      if printf '%s\n' "$ctrl_text" | grep -Eq "(^|[^a-zA-Z0-9_])${phantom}([^a-zA-Z0-9_]|$)"; then
        if ! grep -Fxq "$phantom" "$SYM_FILE"; then
          echo "[b8-lint] FAIL control-symbol (${LEDGER}:${lineno}, ${req}): phantom symbol '${phantom}' does not exist in proofs/crypto/, libs/crypto_proof_kernels/, or *.policy.json required_symbols" >&2
          CONTROL_ERRORS=$((CONTROL_ERRORS + 1))
        fi
      fi
    done
  fi

  # For moon-prove lane rows, verify EVERY cited snake_case / UPPER_CONST symbol resolves
  if [ "$lane" = "moon-prove" ]; then
    syms="$(printf '%s\n' "$ctrl_text" | grep -Eo '\b([a-z][a-z0-9]*_[a-z0-9_]+|MAX_[A-Z0-9_]+)\b' | LC_ALL=C sort -u || true)"
    while IFS= read -r sym; do
      [ -n "$sym" ] || continue
      # Ignore non-symbol prose flags
      case "$sym" in
        machine_int) continue ;;
      esac
      CONTROL_CHECKED=$((CONTROL_CHECKED + 1))
      if grep -Fxq "$sym" "$SYM_FILE"; then
        continue
      fi
      case "$sym" in
        MAX_*)
          if grep -Fxq "$sym" "$CONST_FILE"; then
            continue
          fi
          ;;
      esac
      echo "[b8-lint] FAIL control-symbol (${LEDGER}:${lineno}, ${req}): cited symbol '${sym}' not found in proofs/crypto/, libs/crypto_proof_kernels/, or *.policy.json required_symbols" >&2
      CONTROL_ERRORS=$((CONTROL_ERRORS + 1))
    done <<< "$syms"
  fi
done < "$CTRL_ROWS"

# ---------------------------------------------------------------------------
# Check 2: Verify every `libs/.../*.mbt:A-B` or `libs/.../*.mbt:N` citation in
#          `spec/silverfire_field_bv_proofs.lean` and `spec/ecdsa_algebra_proofs.lean`
# ---------------------------------------------------------------------------
CITATIONS_CHECKED=0
CITATION_ERRORS=0

LEAN_FILES=(
  "$REPO_ROOT/spec/silverfire_field_bv_proofs.lean"
  "$REPO_ROOT/spec/ecdsa_algebra_proofs.lean"
)

for lf in "${LEAN_FILES[@]}"; do
  if [ ! -f "$lf" ]; then
    echo "[b8-lint] FAIL citation: expected Lean file missing: $lf" >&2
    CITATION_ERRORS=$((CITATION_ERRORS + 1))
    continue
  fi
  lf_rel="${lf#"$REPO_ROOT"/}"
  CITE_TMP="${TMP_DIR}/cites_$(basename "$lf").tsv"
  awk '
    {
      lines[NR] = $0
    }
    END {
      for (n = 1; n <= NR; n++) {
        line = lines[n]
        rest = line
        while (match(rest, /libs\/[a-zA-Z0-9_.\/-]+\.mbt:[0-9]+(-[0-9]+)?/)) {
          cite = substr(rest, RSTART, RLENGTH)
          after = substr(rest, RSTART + RLENGTH)
          ctx = after
          sub(/^`/, "", ctx)
          if (n < NR) {
            ctx = ctx " " lines[n + 1]
          }
          sym = ""
          # Extract symbol explicitly parenthesized right after the citation: (`foo`...) or (`Type::foo`)
          if (match(ctx, /^[[:space:]]*\([[:space:]]*`[a-zA-Z_][a-zA-Z0-9_:]*`/)) {
            m = substr(ctx, RSTART, RLENGTH)
            sub(/^[^`]*`/, "", m)
            sub(/`.*$/, "", m)
            if (m ~ /^[a-zA-Z_][a-zA-Z0-9_:]*$/) {
              sym = m
            }
          }
          printf "%d\t%s\t%s\n", n, cite, sym
          rest = after
        }
      }
    }
  ' "$lf" > "$CITE_TMP"

  while IFS=$'\t' read -r lean_ln cite cited_sym; do
    [ -n "$cite" ] || continue
    CITATIONS_CHECKED=$((CITATIONS_CHECKED + 1))
    mbt_rel="${cite%%:*}"
    range="${cite#*:}"
    start_ln="${range%%-*}"
    end_ln="${range#*-}"
    mbt_abs="${REPO_ROOT}/${mbt_rel}"

    if [ ! -f "$mbt_abs" ]; then
      echo "[b8-lint] FAIL citation (${lf_rel}:${lean_ln}): referenced file does not exist: ${mbt_rel}" >&2
      CITATION_ERRORS=$((CITATION_ERRORS + 1))
      continue
    fi
    total_ln="$(wc -l < "$mbt_abs" | tr -d ' ')"
    if [ "$start_ln" -lt 1 ] || [ "$end_ln" -lt "$start_ln" ] || [ "$end_ln" -gt "$total_ln" ]; then
      echo "[b8-lint] FAIL citation (${lf_rel}:${lean_ln}): line range ${mbt_rel}:${start_ln}-${end_ln} out of bounds (file has ${total_ln} lines)" >&2
      CITATION_ERRORS=$((CITATION_ERRORS + 1))
      continue
    fi

    if [ -n "$cited_sym" ]; then
      win_lo=$((start_ln - 30))
      [ "$win_lo" -lt 1 ] && win_lo=1
      win_hi=$((end_ln + 30))
      [ "$win_hi" -gt "$total_ln" ] && win_hi="$total_ln"
      short_sym="${cited_sym##*::}"
      # Under pipefail, grep -q can give sed SIGPIPE on a successful early match.
      window="$(sed -n "${win_lo},${win_hi}p" "$mbt_abs")"
      if ! grep -Fq "$cited_sym" <<< "$window" \
        && ! grep -Eq "(^|[^a-zA-Z0-9_])${short_sym}([^a-zA-Z0-9_]|$)" <<< "$window"; then
        echo "[b8-lint] FAIL citation (${lf_rel}:${lean_ln}): symbol '${cited_sym}' not found near ${mbt_rel}:${start_ln}-${end_ln} (checked lines ${win_lo}-${win_hi})" >&2
        CITATION_ERRORS=$((CITATION_ERRORS + 1))
      fi
    fi
  done < "$CITE_TMP"
done

echo "[b8-lint] CONTROL_AND_CITATION_LINT: control_checked=${CONTROL_CHECKED} control_errors=${CONTROL_ERRORS} citations_checked=${CITATIONS_CHECKED} citation_errors=${CITATION_ERRORS}"
if [ "$CONTROL_ERRORS" -gt 0 ] || [ "$CITATION_ERRORS" -gt 0 ]; then
  exit 1
fi
exit 0
