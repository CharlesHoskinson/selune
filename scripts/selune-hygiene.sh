#!/usr/bin/env bash
# Selûne Unified Pre-Commit & Pre-Freeze Hygiene Gate (SIM-1, Zero Python)
# Combines Warden gate, all tracked MARS ledger `--fresh` checks, llm-wiki + SIM
# lint, optional native Halmos prose lint (`--docs` / `--full`), repo-wide `.mbti`
# freshness (`--full`), and read-only scratch headroom telemetry (SIM-3).
set -euo pipefail

resolve_script_dir() {
  local src="${BASH_SOURCE[0]}"
  while [ -L "$src" ]; do
    local dir
    dir="$(cd -P "$(dirname "$src")" && pwd)"
    src="$(readlink "$src")"
    [[ "$src" != /* ]] && src="$dir/$src"
  done
  cd -P "$(dirname "$src")" && pwd
}

SCRIPT_DIR="$(resolve_script_dir)"
REPO_ROOT="$(cd -P "$SCRIPT_DIR/.." && pwd)"
SELUNE_BIN="$REPO_ROOT/bin/selune"

for _p in \
  "${MOON_HOME:-$HOME/.moon}/bin" \
  "$HOME/.local/bin"; do
  if [ -d "$_p" ] && [[ ":$PATH:" != *":$_p:"* ]]; then
    PATH="$_p:$PATH"
  fi
done
export PATH
export LC_ALL="${LC_ALL:-C}"
export TZ="${TZ:-UTC}"

die() {
  echo "[hygiene] ERROR: $*" >&2
  exit 1
}

info() {
  echo "[hygiene] $*"
}

usage() {
  cat <<'EOF'
Usage: selune hygiene [OPTIONS]
       selune hygiene --ct-report [--revision REF] [--harness-digests FILE]

The separate read-only CT report compares the four receipts at the selected
Git commit. It does not run or change the release gates. Digest files are
JSON objects keyed by aarch64 or x86_64 with independent sha256:<hex> values.

Unified SIM-1 pre-commit & pre-freeze gate (pure POSIX bash + native MoonBit,
zero Python). Runs all selected checks without short-circuiting and exits 1 if
any enabled check fails.

Core checks (always on unless skipped):
  1. ./bin/selune warden gate [--strict]
  2. ./bin/selune mars check <ledger> --fresh  (across all tracked .mars ledgers)
  3. ./bin/selune wiki lint && ./bin/selune wiki sim lint

Options:
  --docs            Also run native Halmos prose lint on key documentation files
  --full            Run core checks + --docs + repo-wide mbti-refresh --check + SIM-3 scratch telemetry
  --strict          Forward --strict to warden gate and halmos-lint
  --v030-only       Limit MARS sweep to v0.3.0/openspec ledgers plus spec/SELUNE.mars
  --doc <PATH>      Lint specific doc file(s) with halmos-lint (implies --docs; repeatable)
  --scratch-status  Include read-only SIM-3 scratch & /tmp headroom check
  --skip-warden     Skip Warden gate (recorded as SKIP in summary)
  --skip-mars       Skip MARS ledger sweep (recorded as SKIP in summary)
  --skip-wiki       Skip wiki & SIM lint (recorded as SKIP in summary)
  -h, --help        Show this help message
EOF
}

RUN_DOCS=0
RUN_FULL=0
STRICT=0
V030_ONLY=0
RUN_SCRATCH=0
SKIP_WARDEN=0
SKIP_MARS=0
SKIP_WIKI=0
CUSTOM_DOCS=()

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help|help)
      usage
      exit 0
      ;;
    --docs)
      RUN_DOCS=1
      shift
      ;;
    --full)
      RUN_FULL=1
      RUN_DOCS=1
      RUN_SCRATCH=1
      shift
      ;;
    --strict)
      STRICT=1
      shift
      ;;
    --v030-only)
      V030_ONLY=1
      shift
      ;;
    --scratch-status)
      RUN_SCRATCH=1
      shift
      ;;
    --doc)
      [ $# -ge 2 ] || die "--doc requires a file path"
      RUN_DOCS=1
      CUSTOM_DOCS+=("$2")
      shift 2
      ;;
    --doc=*)
      RUN_DOCS=1
      CUSTOM_DOCS+=("${1#--doc=}")
      shift
      ;;
    --skip-warden)
      SKIP_WARDEN=1
      shift
      ;;
    --skip-mars)
      SKIP_MARS=1
      shift
      ;;
    --skip-wiki)
      SKIP_WIKI=1
      shift
      ;;
    *)
      die "Unknown option '$1'. Run './bin/selune hygiene --help'."
      ;;
  esac
done

[ -x "$SELUNE_BIN" ] || die "Selûne CLI not found or not executable at $SELUNE_BIN"

START_EPOCH="$(date +%s)"
OVERALL_FAILED=0

WARDEN_STATUS="SKIP"
MARS_STATUS="SKIP"
MARS_DETAIL="skipped"
PANIC_STATUS="SKIP"
PANIC_DETAIL="skipped"
WIKI_STATUS="SKIP"
DOCS_STATUS="SKIP"
DOCS_DETAIL="not requested (pass --docs or --full)"
MBTI_STATUS="SKIP"
MBTI_DETAIL="not requested (pass --full)"

# ---------------------------------------------------------------------------
# 1. Warden gate
# ---------------------------------------------------------------------------
if [ "$SKIP_WARDEN" -eq 0 ]; then
  echo "=== [hygiene] 1. Warden Gate ==="
  warden_args=(warden gate)
  [ "$STRICT" -eq 1 ] && warden_args+=(--strict)
  rc=0
  "$SELUNE_BIN" "${warden_args[@]}" || rc=$?
  if [ "$rc" -eq 0 ]; then
    WARDEN_STATUS="PASS"
  else
    WARDEN_STATUS="FAIL(rc=${rc})"
    OVERALL_FAILED=1
  fi
fi

# ---------------------------------------------------------------------------
# 2. MARS check --fresh across all tracked v0.3.0 & platform .mars ledgers
# ---------------------------------------------------------------------------
if [ "$SKIP_MARS" -eq 0 ]; then
  echo "=== [hygiene] 2. MARS Ledger Sweep (--fresh) ==="
  MARS_LEDGERS=()
  if [ "$V030_ONLY" -eq 1 ]; then
    for candidate in \
      "spec/SELUNE.mars" \
      "openspec/changes/selune-v030/obligations.mars" \
      "openspec/changes/selune-v030/verification/multicore/obligations.mars" \
      "openspec/changes/selune-ecdsa/obligations.mars" \
      "openspec/changes/selune-cardano-ledger/obligations.mars"; do
      [ -f "$REPO_ROOT/$candidate" ] && MARS_LEDGERS+=("$candidate")
    done
  elif git -C "$REPO_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    while IFS= read -r m; do
      [ -n "$m" ] && [ -f "$REPO_ROOT/$m" ] && MARS_LEDGERS+=("$m")
    done < <(git -C "$REPO_ROOT" ls-files --cached --others --exclude-standard '*.mars' | LC_ALL=C sort -u)
  else
    while IFS= read -r m; do
      [ -n "$m" ] && MARS_LEDGERS+=("${m#"$REPO_ROOT"/}")
    done < <(
      find "$REPO_ROOT" -maxdepth 5 \
        \( -name '.git' -o -name '_build' -o -name '.mooncakes' -o -name 'tools' \) -prune \
        -o -type f -name '*.mars' -print | LC_ALL=C sort
    )
  fi

  mars_passed=0
  mars_failed=0
  mars_failed_list=()

  if [ "${#MARS_LEDGERS[@]}" -eq 0 ]; then
    MARS_STATUS="FAIL"
    MARS_DETAIL="0 ledgers found"
    OVERALL_FAILED=1
    echo "[hygiene] ERROR: no tracked .mars ledgers discovered under $REPO_ROOT" >&2
  else
    for ledger in "${MARS_LEDGERS[@]}"; do
      rc=0
      out=""
      out="$("$SELUNE_BIN" mars check "$REPO_ROOT/$ledger" --fresh 2>&1)" || rc=$?
      if [ "$rc" -eq 0 ]; then
        mars_passed=$((mars_passed + 1))
        printf '  [PASS] %s (%s)\n' "$ledger" "$(printf '%s\n' "$out" | tail -n 1)"
      else
        mars_failed=$((mars_failed + 1))
        mars_failed_list+=("$ledger")
        printf '  [FAIL] %s (rc=%d)\n' "$ledger" "$rc" >&2
        printf '%s\n' "$out" | sed 's/^/         /' >&2
      fi
    done
    MARS_DETAIL="${mars_passed}/${#MARS_LEDGERS[@]} passed, ${mars_failed} failed"
    if [ "$mars_failed" -eq 0 ]; then
      MARS_STATUS="PASS"
    else
      MARS_STATUS="FAIL"
      OVERALL_FAILED=1
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 2b. Panic wasm-gc gate (U1P, rc2): the `test "panic ..."` tests of
# crypto_codec (7) and crypto_field (3) are unsupported on native under rc2.
# `./bin/selune test` runs them on wasm-gc and fails unless exactly 7 and 3
# executed and passed; unsupported is never counted as passed.
# ---------------------------------------------------------------------------
echo "=== [hygiene] 2b. Panic Wasm-GC Gate (crypto_codec=7, crypto_field=3) ==="
panic_rc=0
"$SELUNE_BIN" test crypto_codec || panic_rc=$?
"$SELUNE_BIN" test crypto_field || panic_rc=$?
if [ "$panic_rc" -eq 0 ]; then
  PANIC_STATUS="PASS"
  PANIC_DETAIL="wasm-gc panic counts 7 and 3 executed"
else
  PANIC_STATUS="FAIL(rc=${panic_rc})"
  PANIC_DETAIL="wasm-gc panic count mismatch or test failure"
  OVERALL_FAILED=1
fi

# ---------------------------------------------------------------------------
# 3. Wiki lint && Wiki SIM lint
# ---------------------------------------------------------------------------
if [ "$SKIP_WIKI" -eq 0 ]; then
  echo "=== [hygiene] 3. Wiki & SIM Lint ==="
  if [ ! -d "$REPO_ROOT/llm-wiki" ]; then
    WIKI_STATUS="SKIP(no llm-wiki/)"
    info "llm-wiki/ not present; skipping wiki lint."
  else
    wiki_rc=0
    sim_rc=0
    "$SELUNE_BIN" wiki lint || wiki_rc=$?
    "$SELUNE_BIN" wiki sim lint || sim_rc=$?
    if [ "$wiki_rc" -eq 0 ] && [ "$sim_rc" -eq 0 ]; then
      WIKI_STATUS="PASS"
    else
      WIKI_STATUS="FAIL(wiki=${wiki_rc},sim=${sim_rc})"
      OVERALL_FAILED=1
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 4. Native Halmos prose lint (--docs / --full)
# ---------------------------------------------------------------------------
if [ "$RUN_DOCS" -eq 1 ]; then
  echo "=== [hygiene] 4. Native Halmos Prose Lint ==="
  DOC_TARGETS=()
  if [ "${#CUSTOM_DOCS[@]}" -gt 0 ]; then
    for d in "${CUSTOM_DOCS[@]}"; do
      if [ -f "$d" ]; then
        DOC_TARGETS+=("$d")
      elif [ -f "$REPO_ROOT/$d" ]; then
        DOC_TARGETS+=("$REPO_ROOT/$d")
      else
        die "Requested --doc file not found: $d"
      fi
    done
  else
    for candidate in \
      "README.md" \
      "docs/ALGEBRAIC-CRYPTO-SKELETON.md" \
      "docs/ECDSA-MODELING-WORKFLOW.md" \
      "docs/CARDANO-CONWAY-WORKFLOW.md" \
      "docs/MARS.md" \
      "docs/DEVEX-ONBOARDING.md" \
      "docs/TRUSTED-BASE.md"; do
      [ -f "$REPO_ROOT/$candidate" ] && DOC_TARGETS+=("$REPO_ROOT/$candidate")
    done
  fi

  if [ "${#DOC_TARGETS[@]}" -eq 0 ]; then
    DOCS_STATUS="SKIP"
    DOCS_DETAIL="no target docs found"
  else
    hl_args=(halmos-lint)
    [ "$STRICT" -eq 1 ] && hl_args+=(--strict)
    rc=0
    "$SELUNE_BIN" "${hl_args[@]}" "${DOC_TARGETS[@]}" || rc=$?
    DOCS_DETAIL="${#DOC_TARGETS[@]} doc(s) checked"
    if [ "$rc" -eq 0 ]; then
      DOCS_STATUS="PASS"
    else
      DOCS_STATUS="FAIL(rc=${rc})"
      OVERALL_FAILED=1
    fi
  fi
fi

# ---------------------------------------------------------------------------
# 5. Repo-wide .mbti freshness check (--full)
# ---------------------------------------------------------------------------
if [ "$RUN_FULL" -eq 1 ]; then
  echo "=== [hygiene] 5. Repo-Wide .mbti Freshness Check ==="
  rc=0
  "$SELUNE_BIN" mbti-refresh --check || rc=$?
  if [ "$rc" -eq 0 ]; then
    MBTI_STATUS="PASS"
    MBTI_DETAIL="all pkg.generated.mbti fresh"
  else
    MBTI_STATUS="FAIL(rc=${rc})"
    MBTI_DETAIL="stale pkg.generated.mbti detected"
    OVERALL_FAILED=1
  fi
fi

# ---------------------------------------------------------------------------
# 6. SIM-3 Read-only scratch & host headroom advisory (--full / --scratch-status)
# ---------------------------------------------------------------------------
if [ "$RUN_SCRATCH" -eq 1 ]; then
  echo "=== [hygiene] 6. SIM-3 Scratch & Host Headroom (Read-Only) ==="
  if [ -f "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/disk-governor/STOP" ]; then
    echo "  [WARN] disk-governor STOP flag is present! Free disk space before heavy builds." >&2
  else
    echo "  [OK]   disk-governor STOP flag absent"
  fi
  if [ -d /mnt/ai-scratch ]; then
    scratch_df="$(df -h /mnt/ai-scratch 2>/dev/null | awk 'NR==2 {printf "%s/%s (%s used)", $3, $2, $5}')"
    echo "  [INFO] /mnt/ai-scratch usage: ${scratch_df:-unavailable}"
    if [ -d /mnt/ai-scratch/mbt-cells ]; then
      cell_dirs="$(find /mnt/ai-scratch/mbt-cells -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l | tr -d ' ')"
      echo "  [INFO] /mnt/ai-scratch/mbt-cells directories: ${cell_dirs}"
    fi
  fi
  if [ -d /tmp ]; then
    tmp_mib="$((du -sm /tmp 2>/dev/null || true) | awk 'NR==1 {print $1}')"
    if [[ ! "${tmp_mib:-}" =~ ^[0-9]+$ ]]; then
      echo "  [INFO] /tmp usage: unavailable"
    elif [ "$tmp_mib" -gt 1024 ]; then
      echo "  [WARN] /tmp usage: ${tmp_mib} MiB (exceeds 1024 MiB RAM/GPU cap)" >&2
    else
      echo "  [OK]   /tmp usage: ${tmp_mib} MiB (<= 1024 MiB cap)"
    fi
  fi
fi

# Freshness (lead 2026-12-11 14:33): non-strict, so unknown is listed in the JSON below but does not fail hygiene; only `update freshness --strict` fails on unknown.
bash "$REPO_ROOT/scripts/selune-update.sh" freshness --lock "$REPO_ROOT/toolchain.lock" --holds-file "$REPO_ROOT/toolchain.holds.json" ${SELUNE_UPDATE_UPSTREAM_FILE:+--upstream-file "$SELUNE_UPDATE_UPSTREAM_FILE"} --json || OVERALL_FAILED=1

END_EPOCH="$(date +%s)"
ELAPSED=$((END_EPOCH - START_EPOCH))

echo ""
echo "============================================================"
echo "Selûne Hygiene Summary (elapsed=${ELAPSED}s, strict=${STRICT})"
printf '  %-16s %s\n' "warden gate:" "$WARDEN_STATUS"
printf '  %-16s %s (%s)\n' "mars --fresh:" "$MARS_STATUS" "$MARS_DETAIL"
printf '  %-16s %s (%s)\n' "panic wasm-gc:" "$PANIC_STATUS" "$PANIC_DETAIL"
printf '  %-16s %s\n' "wiki + sim:" "$WIKI_STATUS"
printf '  %-16s %s (%s)\n' "halmos-lint:" "$DOCS_STATUS" "$DOCS_DETAIL"
printf '  %-16s %s (%s)\n' "mbti check:" "$MBTI_STATUS" "$MBTI_DETAIL"
echo "============================================================"

if [ "$OVERALL_FAILED" -ne 0 ]; then
  echo "[hygiene] VERDICT: FAIL — resolve failing gates above before commit or freeze." >&2
  exit 1
fi
info "VERDICT: PASS"
