#!/usr/bin/env bash
# Runs all 46 Jenevelle 2D Parallax requirements (SWBP-001..SWBP-046) through
# openspec/changes/jenevelle-parallax-2d/checks/requirement with strict structured
# output parsing (`P2D-R1-L01`), enforcing exit-code vs verdict compatibility plus
# explicit negative controls (mismatched dispatch, malformed output, incompatible status).
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "${SCRIPT_DIR}/../../.." && pwd)"
CHANGE="${REPO_ROOT}/openspec/changes/jenevelle-parallax-2d"
export PARALLAX_TARGET_DIR="${PARALLAX_TARGET_DIR:-${TMPDIR:-$HOME/.cache/ai-scratch}/parallax-accept-build}"

# Strict parser (`P2D-R1-L01`): validates structured verdict=, requirement=, capability=, tier=
# and verifies exact compatibility with exit code:
#   rc=0  -> verdict MUST be "passed" or "proved"
#   rc=69 -> verdict MUST be "unknown" or "unsupported"
# Any missing token, malformed output, or mismatched exit-code/verdict returns "invalid".
classify_requirement_output() {
  node -e '
const rc = Number(process.argv[1]);
const expCap = process.argv[2];
const expReq = process.argv[3];
const raw = process.argv[4] || "";
const lines = raw.split(/\r?\n/).map((l) => l.trim()).filter(Boolean);
const last = lines.length > 0 ? lines[lines.length - 1] : "";
const kv = Object.create(null);
for (const tok of last.split(/\s+/)) {
  const eq = tok.indexOf("=");
  if (eq > 0) kv[tok.slice(0, eq)] = tok.slice(eq + 1);
}
const v = kv.verdict || "";
const req = kv.requirement || "";
const cap = kv.capability || "";
const tier = kv.tier || "";
const validTier = tier === "L0" || tier === "L1" || tier === "L2" || tier === "L3";
if (!v || req !== expReq || cap !== expCap || !validTier) {
  console.log("invalid");
  process.exit(0);
}
if (rc === 0 && (v === "passed" || v === "proved")) {
  console.log(v);
  process.exit(0);
}
if (rc === 69 && (v === "unknown" || v === "unsupported")) {
  console.log(v);
  process.exit(0);
}
console.log("invalid");
' "$1" "$2" "$3" "$4"
}

PASS=0
PROVED=0
UNKNOWN=0
FAIL=0

while read -r cap req; do
  set +e
  out="$(cd "${CHANGE}" && bash checks/requirement "${cap}" "${req}" 2>&1)"
  rc=$?
  set -e
  cls="$(classify_requirement_output "${rc}" "${cap}" "${req}" "${out}")"
  case "${cls}" in
    proved)
      PROVED=$((PROVED + 1))
      echo "  [PROVED rc=0] ${req} (${cap}): ${out}"
      ;;
    passed)
      PASS=$((PASS + 1))
      echo "  [PASSED rc=0] ${req} (${cap}): ${out}"
      ;;
    unknown|unsupported)
      UNKNOWN=$((UNKNOWN + 1))
      echo "  [HONEST-${cls^^} rc=69] ${req} (${cap}): ${out}"
      ;;
    *)
      FAIL=$((FAIL + 1))
      echo "  [FAIL rc=${rc} cls=${cls}] ${req} (${cap}): ${out}"
      ;;
  esac
done < <(node -e '
const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8"));
for (const r of d.requirements) console.log(r.check[2], r.check[3]);
' "${CHANGE}/requirements.json")

# Negative Control 1: Mismatched capability/requirement dispatch must exit 64
set +e
(cd "${CHANGE}" && bash checks/requirement scroll-factor-and-camera-sync SWBP-045 >/dev/null 2>&1)
neg_dispatch_rc=$?
set -e

# Negative Control 2: Malformed rc=0 output missing verdict= must be rejected ("invalid")
neg_malformed="$(classify_requirement_output 0 scroll-factor-and-camera-sync SWBP-001 "ok all good")"

# Negative Control 3: Incompatible exit code + verdict pairs must be rejected ("invalid")
neg_incompat_0="$(classify_requirement_output 0 jenevelle-integration-and-proofs SWBP-045 "verdict=unknown requirement=SWBP-045 capability=jenevelle-integration-and-proofs tier=L0")"
neg_incompat_69="$(classify_requirement_output 69 jenevelle-integration-and-proofs SWBP-045 "verdict=passed requirement=SWBP-045 capability=jenevelle-integration-and-proofs tier=L0")"

echo "SUMMARY: passed=${PASS} proved=${PROVED} honest_unknown=${UNKNOWN} failed=${FAIL} total=$((PASS + PROVED + UNKNOWN + FAIL)) neg_dispatch_rc=${neg_dispatch_rc} neg_malformed=${neg_malformed} neg_incompat_0=${neg_incompat_0} neg_incompat_69=${neg_incompat_69}"
if [ "${FAIL}" -ne 0 ] || [ "${neg_dispatch_rc}" -ne 64 ] || [ "${neg_malformed}" != "invalid" ] || [ "${neg_incompat_0}" != "invalid" ] || [ "${neg_incompat_69}" != "invalid" ]; then
  exit 1
fi
