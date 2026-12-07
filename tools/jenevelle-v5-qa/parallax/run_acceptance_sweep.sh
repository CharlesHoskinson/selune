#!/usr/bin/env bash
# Runs all 46 Jenevelle 2D Parallax requirements (SWBP-001..SWBP-046) through
# openspec/changes/jenevelle-parallax-2d/checks/requirement plus negative
# dispatch control, preserving exact verdicts (passed, proved, unknown).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/../../.." && pwd)"
CHANGE="${REPO_ROOT}/openspec/changes/jenevelle-parallax-2d"
export PARALLAX_TARGET_DIR="${PARALLAX_TARGET_DIR:-${TMPDIR:-$HOME/.cache/ai-scratch}/parallax-accept-build}"

PASS=0
PROVED=0
UNKNOWN=0
FAIL=0

while read -r cap req; do
  set +e
  out="$(cd "${CHANGE}" && bash checks/requirement "${cap}" "${req}" 2>&1)"
  rc=$?
  set -e
  if [ "$rc" -eq 0 ]; then
    if [[ "$out" == *"verdict=proved"* ]]; then
      PROVED=$((PROVED + 1))
    else
      PASS=$((PASS + 1))
    fi
    echo "  [OK rc=0] ${req} (${cap}): ${out}"
  elif [ "$rc" -eq 69 ]; then
    UNKNOWN=$((UNKNOWN + 1))
    echo "  [HONEST-UNKNOWN rc=69] ${req} (${cap}): ${out}"
  else
    FAIL=$((FAIL + 1))
    echo "  [FAIL rc=${rc}] ${req} (${cap}): ${out}"
  fi
done < <(node -e '
const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
for (const r of d.requirements) console.log(r.check[2], r.check[3]);
' "${CHANGE}/requirements.json")

set +e
(cd "${CHANGE}" && bash checks/requirement scroll-factor-and-camera-sync SWBP-045 >/dev/null 2>&1)
neg_rc=$?
set -e

echo "SUMMARY: passed=${PASS} proved=${PROVED} honest_unknown=${UNKNOWN} failed=${FAIL} total=$((PASS + PROVED + UNKNOWN + FAIL)) neg_mismatch_rc=${neg_rc}"
if [ "${FAIL}" -ne 0 ] || [ "${neg_rc}" -ne 64 ]; then
  exit 1
fi
