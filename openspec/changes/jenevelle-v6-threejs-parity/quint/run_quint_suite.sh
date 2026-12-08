#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:$PATH"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MAX_SAMPLES="${QUINT_MAX_SAMPLES:-2000}"
MAX_STEPS="${QUINT_MAX_STEPS:-20}"

TMP_OUT="$(mktemp)"
trap 'rm -f "${TMP_OUT:?}"' EXIT

MAIN_FILES=(
  "scene_and_postfx.qnt"
  "renderer_lifecycle.qnt"
  "media_and_assets.qnt"
)

# Format: REQ_ID|FILE|MODULE|INVARIANT|WITNESS|MUTANT_FILE|MUTANT_MODULE
CHECKS=(
  "SWB6-001|scene_and_postfx.qnt|scene_and_postfx|inv_swb6_001|witness_swb6_001|mutants/mut_swb6_001.qnt|mut_swb6_001"
  "SWB6-007|scene_and_postfx.qnt|scene_and_postfx|inv_swb6_007|witness_swb6_007|mutants/mut_swb6_007.qnt|mut_swb6_007"
  "SWB6-028|renderer_lifecycle.qnt|renderer_lifecycle|inv_swb6_028|witness_swb6_028|mutants/mut_swb6_028.qnt|mut_swb6_028"
  "SWB6-031|renderer_lifecycle.qnt|renderer_lifecycle|inv_swb6_031|witness_swb6_031|mutants/mut_swb6_031.qnt|mut_swb6_031"
  "SWB6-032|renderer_lifecycle.qnt|renderer_lifecycle|inv_swb6_032|witness_swb6_032|mutants/mut_swb6_032.qnt|mut_swb6_032"
  "SWB6-055|scene_and_postfx.qnt|scene_and_postfx|inv_swb6_055|witness_swb6_055|mutants/mut_swb6_055.qnt|mut_swb6_055"
  "SWB6-065|media_and_assets.qnt|media_and_assets|inv_swb6_065|witness_swb6_065|mutants/mut_swb6_065.qnt|mut_swb6_065"
  "SWB6-070|media_and_assets.qnt|media_and_assets|inv_swb6_070|witness_swb6_070|mutants/mut_swb6_070.qnt|mut_swb6_070"
  "SWB6-080|media_and_assets.qnt|media_and_assets|inv_swb6_080|witness_swb6_080|mutants/mut_swb6_080.qnt|mut_swb6_080"
)

tc_pass=0
tc_total=0
inv_pass=0
wit_pass=0
mut_pass=0
req_total="${#CHECKS[@]}"
failures=0

echo "[typecheck] checking main modules and mutants..."
for rel in "${MAIN_FILES[@]}"; do
  tc_total=$((tc_total + 1))
  if quint typecheck "$SCRIPT_DIR/$rel" >"$TMP_OUT" 2>&1; then
    tc_pass=$((tc_pass + 1))
    echo "  PASS typecheck $rel"
  else
    failures=$((failures + 1))
    echo "  FAIL typecheck $rel"
    cat "$TMP_OUT"
  fi
done

for entry in "${CHECKS[@]}"; do
  IFS='|' read -r req file mod inv wit mfile mmod <<< "$entry"
  tc_total=$((tc_total + 1))
  if quint typecheck "$SCRIPT_DIR/$mfile" >"$TMP_OUT" 2>&1; then
    tc_pass=$((tc_pass + 1))
    echo "  PASS typecheck $mfile"
  else
    failures=$((failures + 1))
    echo "  FAIL typecheck $mfile"
    cat "$TMP_OUT"
  fi
done

echo "[verify] running $req_total invariants, witnesses, and single-fault mutants (max-samples=$MAX_SAMPLES max-steps=$MAX_STEPS)..."
for entry in "${CHECKS[@]}"; do
  IFS='|' read -r req file mod inv wit mfile mmod <<< "$entry"

  # 1. Safety invariant must PASS (exit 0 + [ok])
  if quint run "$SCRIPT_DIR/$file" --main "$mod" --invariant "$inv" \
      --max-samples="$MAX_SAMPLES" --max-steps="$MAX_STEPS" --verbosity=1 >"$TMP_OUT" 2>&1 \
      && grep -q '\[ok\]' "$TMP_OUT"; then
    inv_pass=$((inv_pass + 1))
    inv_status="PASS"
  else
    failures=$((failures + 1))
    inv_status="FAIL"
    echo "  FAIL invariant $req ($inv):"
    cat "$TMP_OUT"
  fi

  # 2. Positive witness must be REACHABLE (exit non-zero + [violation] on not(witness))
  if quint run "$SCRIPT_DIR/$file" --main "$mod" --invariant "not($wit)" \
      --max-samples="$MAX_SAMPLES" --max-steps="$MAX_STEPS" --verbosity=1 >"$TMP_OUT" 2>&1; then
    failures=$((failures + 1))
    wit_status="UNREACHED"
    echo "  FAIL witness $req ($wit) was not reached:"
    cat "$TMP_OUT"
  elif grep -q '\[violation\]' "$TMP_OUT"; then
    wit_pass=$((wit_pass + 1))
    wit_status="REACHED"
  else
    failures=$((failures + 1))
    wit_status="ERROR"
    echo "  FAIL witness $req ($wit) exited without [violation]:"
    cat "$TMP_OUT"
  fi

  # 3. Single-fault mutant must be KILLED (exit non-zero + [violation] on exact invariant)
  if quint run "$SCRIPT_DIR/$mfile" --main "$mmod" --invariant "$inv" \
      --max-samples="$MAX_SAMPLES" --max-steps="$MAX_STEPS" --verbosity=1 >"$TMP_OUT" 2>&1; then
    failures=$((failures + 1))
    mut_status="SURVIVED"
    echo "  FAIL mutant $req ($mfile) survived $inv:"
    cat "$TMP_OUT"
  elif grep -q '\[violation\]' "$TMP_OUT"; then
    mut_pass=$((mut_pass + 1))
    mut_status="KILLED"
  else
    failures=$((failures + 1))
    mut_status="ERROR"
    echo "  FAIL mutant $req ($mfile) exited without [violation]:"
    cat "$TMP_OUT"
  fi

  echo "  $req | inv=$inv_status | witness=$wit_status | mutant=$mut_status"
done

overall="PASS"
if [ "$failures" -ne 0 ] || [ "$tc_pass" -ne "$tc_total" ] || \
   [ "$inv_pass" -ne "$req_total" ] || [ "$wit_pass" -ne "$req_total" ] || \
   [ "$mut_pass" -ne "$req_total" ]; then
  overall="FAIL"
fi

printf '{"suite":"jenevelle-v6-quint","max_samples":%d,"max_steps":%d,"typechecked":%d,"typecheck_total":%d,"invariants_passed":%d,"invariants_total":%d,"witnesses_reached":%d,"witnesses_total":%d,"mutants_killed":%d,"mutants_total":%d,"status":"%s"}\n' \
  "$MAX_SAMPLES" "$MAX_STEPS" "$tc_pass" "$tc_total" \
  "$inv_pass" "$req_total" "$wit_pass" "$req_total" "$mut_pass" "$req_total" "$overall"

[ "$overall" = "PASS" ]
