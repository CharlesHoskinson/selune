#!/usr/bin/env bash
set -euo pipefail
here=$(cd -- "$(dirname -- "$0")" && pwd)
root=${SELUNE_ROOT:-$(cd -- "$here/../../.." && pwd)}
change="$root/openspec/changes/queue-scheduler-trace"
if [[ ! -x "$root/bin/selune" ]]; then
  echo 'Set SELUNE_ROOT to the Selûne checkout when checking an isolated DrWatt snapshot.' >&2
  exit 2
fi
# A change-scoped DrWatt snapshot relies on the external checkout for the compiler and pinned model.
# Refuse mismatched contracts, inventories or oracles before using its relative import paths.
if [[ "$here" != "$change" ]]; then
  for input in requirements.json obligations.mars pairs.json check.sh specs/queue-scheduler/spec.md traces/{clean,bisect}.itf.json; do
    cmp "$here/$input" "$change/$input"
  done
fi
selune="$root/bin/selune"
adapter="$root/libs/sim/_build/native/release/build/hoskinson/agentic_sim/scheduler_trace/scheduler_trace.exe"
scratch=$(mktemp -d)
trap 'rm -rf "${scratch:?}"' EXIT
phase=${1:-all}
case "$phase" in capture|replay|localize|all) ;; *) exit 2 ;; esac
mkdir "$scratch/valid" "$scratch/contradiction"
for mode in clean bisect; do
  "$selune" sim capture-wave "$mode" > "$scratch/valid/$mode.itf.json"
  jq -e '."#meta" | .source == "git-moon" and .base != .head and (.candidate1 != .candidate2) and (.toolchain_digest | test("^tc:sha256:[0-9a-f]{64}$"))' "$scratch/valid/$mode.itf.json" >/dev/null
  diff <(jq -S 'del(."#meta")' "$here/traces/$mode.itf.json") <(jq -S 'del(."#meta")' "$scratch/valid/$mode.itf.json")
done
jq -e '[.states[7:][] | ."mbt::actionTaken"] == ["stepEvalSpecBatch","stepPublishBatch"]' "$scratch/valid/clean.itf.json" >/dev/null
jq -e '[.states[7:][] | ."mbt::actionTaken"] == ["stepEvalSpecBatch","stepBisectBatch","stepEvalSpecBatch","stepPublishBatch"]' "$scratch/valid/bisect.itf.json" >/dev/null

exercise() {
  "$selune" mars check "$change/obligations.mars" --fresh --exercise \
    --adapter "scheduler=$adapter" --trace-dir "SchedulerReplay=$1" --json
}
if [[ "$phase" == replay || "$phase" == all ]]; then
  exercise "$scratch/valid" > "$scratch/receipt.json"
  jq -e '.ok and (.differential.SchedulerReplay.traces | map([.file, .comparison.first_control_divergence]) | sort) ==
    [["bisect.itf.json",10],["clean.itf.json",8]]' "$scratch/receipt.json" >/dev/null
fi
if [[ "$phase" == localize || "$phase" == all ]]; then
  # Keep every observation, including the final state. Reuse candidate 1 when proposing candidate 2.
  jq '.states[4]."mbt::nondetPicks".candId.value = {"#bigint":"1"}' \
    "$scratch/valid/clean.itf.json" > "$scratch/contradiction/repeated-candidate.json"
  if exercise "$scratch/contradiction" > "$scratch/failure.json"; then exit 1; else test "$?" = 1; fi
  jq -e '.ok == false and any(.diagnostics[]; .message | contains("repeated-candidate.json: first incompatible event 4 (stepPropose): named model action failed"))' "$scratch/failure.json" >/dev/null
fi
