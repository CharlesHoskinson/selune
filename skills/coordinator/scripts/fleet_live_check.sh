#!/usr/bin/env bash
# fleet_live_check.sh: compare a coordinator plan with live evidence (Warden tick report, cell registry).
# The native "coordinator audit" checks the plan snapshot only; this is the host-adapter check the
# coordinator skill requires at Tick 0, at every wave gate and on each heartbeat.
#
# Usage: fleet_live_check.sh --plan gameplan.json --tick warden-tick.json [--registry registry.db]
#                            [--receipt tick0-receipt.json] [--root CHECKOUT] [--now EPOCH_S] [--stale-min 15]
# Prints one JSON object {ok, findings[]} and exits 1 when any HIGH finding is present, 2 on bad input.
set -euo pipefail

plan="" tick="" registry="" receipt="" root="" now="$(date +%s)" stale_min=15
while [[ $# -gt 0 ]]; do
  case "$1" in
    --plan) plan="$2"; shift 2 ;;
    --tick) tick="$2"; shift 2 ;;
    --registry) registry="$2"; shift 2 ;;
    --receipt) receipt="$2"; shift 2 ;;
    --root) root="$2"; shift 2 ;;
    --now) now="$2"; shift 2 ;;
    --stale-min) stale_min="$2"; shift 2 ;;
    -h|--help) sed -n '2,8p' "$0"; exit 0 ;;
    *) printf 'fleet_live_check: unknown argument %s\n' "$1" >&2; exit 2 ;;
  esac
done
[[ -r "$plan" && -r "$tick" ]] || { printf 'fleet_live_check: --plan and --tick must be readable files\n' >&2; exit 2; }
command -v jq >/dev/null || { printf 'fleet_live_check: jq is required\n' >&2; exit 2; }
jq -e '.schema=="selune.warden.tick.v1"' "$tick" >/dev/null ||
  { printf 'fleet_live_check: %s is not a native Warden tick report (selune.warden.tick.v1)\n' "$tick" >&2; exit 2; }

findings='[]'
add() { # severity id message
  findings=$(jq -c --arg s "$1" --arg i "$2" --arg m "$3" '. + [{severity:$s,id:$i,message:$m}]' <<< "$findings")
}

# 1. The Warden verdict, not the plan's copy of it.
# gate_pass must be the JSON boolean true and agree with numeric zero counts.
gate_pass=$(jq -r 'if .gate_pass == true then "true" else "not-true:\(.gate_pass|tojson)" end' "$tick")
crit=$(jq -r '.counts.critical | if type=="number" then . else "invalid" end' "$tick")
high=$(jq -r '.counts.high | if type=="number" then . else "invalid" end' "$tick")
if [[ $gate_pass != true || $crit != 0 || $high != 0 ]]; then
  add HIGH LIVE-GATE "Warden gate_pass=$gate_pass (critical=$crit, high=$high); no wave may dispatch"
fi
tick_ts=$(jq -r '.timestamp_utc // empty' "$tick")
if tick_s=$(date -u -d "$tick_ts" +%s 2>/dev/null) && [[ -n $tick_ts ]]; then
  if (( now - tick_s > stale_min * 60 )); then
    add HIGH LIVE-TICK-STALE "Warden tick is $(( (now - tick_s) / 60 )) min old (limit $stale_min)"
  elif (( tick_s - now > 60 )); then
    add HIGH LIVE-TICK-STALE "Warden tick timestamp $tick_ts is in the future"
  fi
else
  add HIGH LIVE-TICK-STALE "Warden tick has no parseable timestamp_utc"
fi
# The tick must describe the checkout under review.
if [[ -n $root ]]; then
  tick_root=$(jq -r '.repo_root // empty' "$tick")
  tick_head=$(jq -r '.host.git_head // empty' "$tick")
  live_head=$(git -C "$root" rev-parse HEAD 2>/dev/null || true)
  tick_full=""
  if (( ${#tick_head} >= 7 )); then tick_full=$(git -C "$root" rev-parse --verify -q "$tick_head^{commit}" 2>/dev/null || true); fi
  if [[ $(realpath -m -- "$tick_root") != "$(realpath -m -- "$root")" ]]; then
    add HIGH LIVE-TICK-ROOT "Warden tick root $tick_root is not $root"
  elif [[ -z $tick_full || -z $live_head || $tick_full != "$live_head" ]]; then
    add HIGH LIVE-TICK-ROOT "Warden tick head ${tick_head:-none} is not the checkout HEAD ${live_head:-unknown}"
  fi
fi
# Dispatch needs a /2 baseline bound to a real Warden report (lint accepts /1 only for compatibility).
if [[ -n $receipt ]]; then
  rschema=$(jq -r '.schema // empty' "$receipt" 2>/dev/null || true)
  if [[ $rschema != "selune-coordinator-tick0/2" ]]; then
    add HIGH LIVE-TICK0-LEGACY "Tick-0 receipt schema is ${rschema:-unreadable}; re-arm with selune-coordinator-tick0/2 before the next wave"
  else
    # Re-verify the /2 binding at dispatch, not only at lint time.
    bpath=$(jq -r '.warden_tick.path // empty' "$receipt")
    [[ $bpath == /* ]] || bpath="$(dirname -- "$receipt")/$bpath"
    bsha=$(sha256sum < "$bpath" 2>/dev/null | cut -d' ' -f1 || true)
    if [[ -z $bsha || $bsha != "$(jq -r '.warden_tick.sha256 // empty' "$receipt")" ]] ||
       ! jq -e '.gate_pass==true and .counts.critical==0 and .counts.high==0' "$bpath" >/dev/null 2>&1; then
      add HIGH LIVE-TICK0-BINDING "Tick-0 receipt does not bind a readable, passing Warden report with the recorded SHA-256"
    elif [[ -n $root ]]; then
      btree=$(jq -r '.warden_tick.tree // empty' "$receipt")
      bhead=$(jq -r '.host.git_head // empty' "$bpath")
      ltree=$(git -C "$root" rev-parse --verify -q "$bhead^{tree}" 2>/dev/null || true)
      [[ -n $ltree && $ltree == "$btree" ]] ||
        add HIGH LIVE-TICK0-BINDING "Tick-0 receipt tree $btree is not the tree of its report head in $root"
    fi
  fi
fi

# 2. A task that claims the Warden baseline passed while the Warden says otherwise.
if [[ $gate_pass != true ]]; then
  while IFS= read -r id; do
    [[ -n $id ]] && add HIGH LIVE-CLAIM "task $id claims a passing Warden baseline but the tick has gate_pass=$gate_pass"
  done < <(jq -r '.tasks[] | select((.id|test("WARDEN|TICK0";"i")) and .status=="done" and (.observed_verdict=="passed" or .claimed_verdict=="passed")) | .id' "$plan")
fi

# 3. Work that cannot move: open tasks with none ready or running.
read -r open ready running idle < <(jq -r '
  (.tasks | map({key:.id, value:.status}) | from_entries) as $st |
  [.tasks[] | select(.status!="done" and .status!="failed")] as $open |
  [ $open[] | select(.status=="queued" and all((.depends_on // [])[]; $st[.]=="done")) ] as $ready |
  [ $open[] | select(.status=="running") ] as $run |
  [ .cells[] | select(.role=="worker" and .state=="idle") ] as $idle |
  "\($open|length) \($ready|length) \($run|length) \($idle|length)"' "$plan")
if (( open > 0 && ready == 0 && running == 0 )); then
  blockers=$(jq -r '[.tasks[] | select(.status=="blocked") | .id] | join(", ")' "$plan")
  add HIGH LIVE-BLOCKED "$open open task(s), none ready or running; blocked on: ${blockers:-unknown}. Resolve the blocker (often an owner decision) before reporting the fleet as healthy"
fi
if (( ready > 0 && idle > 2 )); then
  # Advisory only: this count ignores write-grant compatibility; native WD-COORD-001 decides eligibility.
  add MEDIUM LIVE-BACKFILL "$ready dependency-ready task(s) and $idle idle worker(s): run coordinator backfill and apply its proposal through the cell manager"
fi

# 4. Plan cells against the cell registry (optional).
if [[ -n $registry ]]; then
  command -v sqlite3 >/dev/null || { printf 'fleet_live_check: sqlite3 is required for --registry\n' >&2; exit 2; }
  [[ -r $registry ]] || { printf 'fleet_live_check: cannot read %s\n' "$registry" >&2; exit 2; }
  # The cell manager stores the plan cell id (impl-01, warden, ...) in column "task" and its own id in "cell".
  reg=$(sqlite3 -readonly -json "$registry" 'select cell, task, state, cgroup_observed from cells') ||
    { printf 'fleet_live_check: registry query failed: %s\n' "$registry" >&2; exit 2; }
  [[ -n $reg ]] || reg='[]'
  while IFS=$'\t' read -r id st; do
    [[ -n $id ]] && add MEDIUM LIVE-UNSUPERVISED "plan cell $id is $st but its registry row is $(jq -r --arg i "$id" 'map(select(.task==$i or .cell==$i))[0].state // "absent"' <<< "$reg") with no observed cgroup: its live state is unverified"
  done < <(jq -r --argjson reg "$reg" '
    .cells[] | select(.role=="worker" and (.state=="active" or .assigned_task != "")) |
    .id as $i | select(([$reg[] | select((.task==$i or .cell==$i) and .cgroup_observed==1 and .state=="running")] | length) == 0) |
    [.id, .state] | @tsv' "$plan")
fi

ok=$(jq -r 'all(.[]; .severity!="HIGH")' <<< "$findings")
jq -n --argjson f "$findings" --argjson ok "$ok" --arg plan "$plan" --arg tick "$tick" \
  '{schema:"selune-fleet-live-check/1", ok:$ok, plan:$plan, tick:$tick, findings:$f}'
[[ $ok == true ]]
