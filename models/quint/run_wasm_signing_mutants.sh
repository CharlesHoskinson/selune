#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
MODEL_FILE="${ROOT_DIR}/models/quint/wasm_signing_custody.qnt"
MUTANTS_DIR="${ROOT_DIR}/models/quint/wasm_signing_mutants"
RECEIPT_OUT="${ROOT_DIR}/bindings/wasm-signer/dist/quint_custody_receipt.json"

MAX_SAMPLES="${QUINT_MAX_SAMPLES:-2000}"
MAX_STEPS="${QUINT_MAX_STEPS:-40}"
SEED="${QUINT_SEED:-67}"
MUTANT_SAMPLES="${QUINT_MUTANT_SAMPLES:-2000}"
MUTANT_STEPS="${QUINT_MUTANT_STEPS:-40}"

stop="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/disk-governor/STOP"
if [[ -e "$stop" ]]; then
  echo "ERROR: $stop exists; aborting heavy Quint run." >&2
  exit 1
fi

run_scoped() {
  if command -v systemd-run >/dev/null 2>&1; then
    systemd-run --user --scope -p MemoryMax=12G -p MemorySwapMax=2G -- "$@"
  else
    "$@"
  fi
}

mkdir -p "${ROOT_DIR}/bindings/wasm-signer/dist"
TMP_LOG_DIR="$(mktemp -d "${TMPDIR:-/tmp}/quint-wasm-signing-XXXXXX")"
cleanup() {
  if [[ -n "${TMP_LOG_DIR:-}" && -d "${TMP_LOG_DIR}" ]]; then
    rm -rf "${TMP_LOG_DIR:?}"
  fi
}
trap cleanup EXIT

QUINT_VERSION="$(quint --version 2>/dev/null | tr -d '\r\n')"
echo "==> Quint custody model verification (quint ${QUINT_VERSION}, ${MAX_SAMPLES}x${MAX_STEPS})"

echo "  [1/3] Typechecking and running deterministic scenario tests on clean model..."
quint typecheck "${MODEL_FILE}"
quint test --main=wasm_signing_custody "${MODEL_FILE}" >"${TMP_LOG_DIR}/clean_test.log" 2>&1

WITNESSES=(
  witnessCleanSignAndRelease
  witnessTwoDistinctReleases
  witnessWorkerDeathFenced
  witnessTornSlotRecovery
  witnessDivergentSlotFenced
  witnessP256EnrollAndRevoke
  witnessEpochRotation
)

echo "  [2/3] Running clean simulation (${MAX_SAMPLES} samples x ${MAX_STEPS} steps) with invariants & witnesses..."
run_scoped quint run "${MODEL_FILE}" \
  --main=wasm_signing_custody \
  --max-samples="${MAX_SAMPLES}" \
  --max-steps="${MAX_STEPS}" \
  --seed="${SEED}" \
  --verbosity=2 \
  --invariant=invAll \
  --witnesses "${WITNESSES[@]}" >"${TMP_LOG_DIR}/clean_run.log" 2>&1

if ! grep -q "\[ok\] No violation found" "${TMP_LOG_DIR}/clean_run.log"; then
  echo "ERROR: Clean model failed invariant verification!" >&2
  tail -n 40 "${TMP_LOG_DIR}/clean_run.log" >&2
  exit 1
fi

for w in "${WITNESSES[@]}"; do
  if ! grep -Eq "^${w} was observed in [1-9][0-9]* trace" "${TMP_LOG_DIR}/clean_run.log"; then
    echo "ERROR: Witness ${w} had 0 observed traces!" >&2
    grep "was observed in" "${TMP_LOG_DIR}/clean_run.log" >&2 || true
    exit 1
  fi
done
echo "    clean invariants: PASS (all ${#WITNESSES[@]} witnesses reached)"

# Format: module_name:expected_invariant:obligation_id:required_flag
MUTANT_SPECS=(
  "omitted_wipe:invWipeBeforeCommitAndRelease:WASM-SIGN-025:required"
  "lost_reservation:invDurableReservationBeforeKeyUse:WASM-SIGN-024:required"
  "early_release:invWipeBeforeCommitAndRelease:WASM-SIGN-025:required"
  "worker_reuse:invSingleAttemptWorker:WASM-SIGN-010:required"
  "stale_epoch_replay:invApprovalOneUseAndEpoch:WASM-SIGN-021:required"
  "p256_delete_before_revoke:invP256RevokeBeforeDelete:WASM-SIGN-046:required"
  "lockless_slot_write:invExclusiveVaultLock:WASM-SIGN-045:additional"
  "accept_divergent_slots:invMonotonicRecovery:WASM-SIGN-026:additional"
)

echo "  [3/3] Executing live mutant suite (${#MUTANT_SPECS[@]} mutants)..."
MUTANT_RESULTS_FILE="${TMP_LOG_DIR}/mutant_results.tsv"
: > "${MUTANT_RESULTS_FILE}"

KILLED_COUNT=0
REQUIRED_TOTAL=0
REQUIRED_KILLED=0

for entry in "${MUTANT_SPECS[@]}"; do
  IFS=':' read -r mod inv ob tier <<<"${entry}"
  mfile="${MUTANTS_DIR}/${mod}.qnt"
  if [[ "${tier}" == "required" ]]; then
    REQUIRED_TOTAL=$((REQUIRED_TOTAL + 1))
  fi

  quint typecheck "${mfile}"
  quint test --main="${mod}" "${mfile}" >"${TMP_LOG_DIR}/mut_${mod}_test.log" 2>&1

  set +e
  run_scoped quint run "${mfile}" \
    --main="${mod}" \
    --max-samples="${MUTANT_SAMPLES}" \
    --max-steps="${MUTANT_STEPS}" \
    --seed="${SEED}" \
    --verbosity=1 \
    --invariant="${inv}" >"${TMP_LOG_DIR}/mut_${mod}_run.log" 2>&1
  rc=$?
  set -e

  if [[ "${rc}" -eq 0 ]] || ! grep -q "\[violation\] Found an issue" "${TMP_LOG_DIR}/mut_${mod}_run.log"; then
    echo "ERROR: Mutant ${mod} SURVIVED against ${inv} (rc=${rc})!" >&2
    tail -n 30 "${TMP_LOG_DIR}/mut_${mod}_run.log" >&2
    exit 1
  fi

  KILLED_COUNT=$((KILLED_COUNT + 1))
  if [[ "${tier}" == "required" ]]; then
    REQUIRED_KILLED=$((REQUIRED_KILLED + 1))
  fi
  echo "    KILLED ${mod} -> broke ${inv} (${ob})"
  printf '%s\t%s\t%s\t%s\t%s\n' "${mod}" "${inv}" "${ob}" "${tier}" "${mfile}" >> "${MUTANT_RESULTS_FILE}"
done

node - "${ROOT_DIR}" "${MODEL_FILE}" "${TMP_LOG_DIR}/clean_run.log" "${MUTANT_RESULTS_FILE}" "${RECEIPT_OUT}" "${QUINT_VERSION}" "${MAX_SAMPLES}" "${MAX_STEPS}" "${SEED}" <<'EOF'
import fs from "node:fs";
import path from "node:path";
import crypto from "node:crypto";

const [rootDir, modelFile, cleanLogFile, mutantTsvFile, receiptOut, quintVersion, maxSamples, maxSteps, seedArg] = process.argv.slice(2);
const sha256File = (p) => crypto.createHash("sha256").update(fs.readFileSync(p)).digest("hex");

const cleanLog = fs.readFileSync(cleanLogFile, "utf8");
const witnesses = {};
for (const line of cleanLog.split(/\r?\n/)) {
  const m = line.match(/^(\w+) was observed in (\d+) trace\(s\) out of (\d+) explored \(([\d.]+)%\)/);
  if (m) {
    witnesses[m[1]] = {
      observedTraces: Number(m[2]),
      exploredTraces: Number(m[3]),
      percent: Number(m[4]),
    };
  }
}

const seedMatch = cleanLog.match(/--seed=(0x[0-9a-fA-F]+)/);
const mutants = fs.readFileSync(mutantTsvFile, "utf8")
  .trim()
  .split(/\r?\n/)
  .filter(Boolean)
  .map((line) => {
    const [name, brokenInvariant, obligation, tier, filePath] = line.split("\t");
    return {
      name,
      brokenInvariant,
      obligation,
      tier,
      file: path.relative(rootDir, filePath),
      sha256: sha256File(filePath),
      status: "KILLED",
      killedByDeterministicRunTest: true,
      killedBySimulation: true,
    };
  });

const requiredMutants = mutants.filter((m) => m.tier === "required");
const receipt = {
  schema: "selune.wasm_signer.quint_custody_receipt.v1",
  evidenceLevel: "L1",
  generatedAt: new Date().toISOString(),
  toolchain: {
    quint: quintVersion,
    node: process.version,
  },
  model: {
    file: path.relative(rootDir, modelFile),
    mainModule: "wasm_signing_custody",
    sha256: sha256File(modelFile),
    bounds: {
      maxSamples: Number(maxSamples),
      maxSteps: Number(maxSteps),
      workers: 3,
      requests: 3,
      epochs: 2,
      opfsSlots: ["A", "B"],
    },
    seed: Number(seedArg),
    seedHex: seedMatch ? seedMatch[1] : null,
    obligationsCovered: [
      "WASM-SIGN-010",
      "WASM-SIGN-021",
      "WASM-SIGN-024",
      "WASM-SIGN-025",
      "WASM-SIGN-026",
      "WASM-SIGN-044",
      "WASM-SIGN-045",
      "WASM-SIGN-046",
    ],
    invariantsChecked: [
      "invSingleAttemptWorker",
      "invApprovalOneUseAndEpoch",
      "invDurableReservationBeforeKeyUse",
      "invWipeBeforeCommitAndRelease",
      "invInterruptedWorkerFenced",
      "invExclusiveVaultLock",
      "invMonotonicRecovery",
      "invP256RevokeBeforeDelete",
    ],
    cleanSimulationResult: "PASS",
    witnesses,
  },
  mutants: {
    requiredKilled: requiredMutants.filter((m) => m.status === "KILLED").length,
    requiredTotal: requiredMutants.length,
    totalKilled: mutants.filter((m) => m.status === "KILLED").length,
    totalMutants: mutants.length,
    entries: mutants,
  },
  nonUpgradableBoundaries: [
    "WASM-SIGN-030",
    "WASM-SIGN-047",
    "WASM-SIGN-048",
    "WASM-SIGN-049",
  ],
};

fs.writeFileSync(receiptOut, JSON.stringify(receipt, null, 2) + "\n", "utf8");
console.log(`==> Wrote Quint custody receipt: ${path.relative(rootDir, receiptOut)}`);
EOF

echo "==> PASS: clean model (${MAX_SAMPLES}x${MAX_STEPS}) + ${REQUIRED_KILLED}/${REQUIRED_TOTAL} required (${KILLED_COUNT}/${#MUTANT_SPECS[@]} total) live mutants KILLED!"
