#!/usr/bin/env bash
# Validate a coordinator Markdown plan and its optional JSON companion.
set -euo pipefail
export LC_ALL=C

fail() {
  printf 'GAMEPLAN_LINT=FAIL %s\n' "$*" >&2
  exit 1
}

if (( $# < 1 || $# > 3 )); then
  printf 'Usage: %s GAMEPLAN.md [gameplan.json [workspace-root]]\n' "$0" >&2
  exit 2
fi

plan=$1
[[ -r "$plan" && -f "$plan" ]] || fail "unreadable plan: $plan"
twin=${2:-"$(dirname -- "$plan")/gameplan.json"}

clean=$(awk '
  {
    rest=$0; out=""
    while (length(rest)) {
      if (comment) {
        stop=index(rest, "-->")
        if (!stop) break
        rest=substr(rest,stop+3); comment=0
      } else {
        start=index(rest,"<!--")
        if (!start) {out=out rest; break}
        out=out substr(rest,1,start-1) " "; rest=substr(rest,start+4); comment=1
      }
    }
    print out
  }
  END {if(comment) exit 1}
' < "$plan") || fail 'unterminated HTML comment'
if grep -Eq '<[[:alpha:]_][^<>]*>|YYYY-MM-DD' <<< "$clean"; then
  fail 'unfilled template field'
fi

# Require real sections and a real roster. Text in prose cannot supply roster rows.
rows=$(awk '
  function trim(s) {gsub(/^[ \t]+|[ \t]+$/, "", s); return s}
  /^##[ \t]/ {
    if ($0 ~ /^## 1\. Spec-to-Cell Coverage Matrix[ \t]*$/) coverage++
    if ($0 ~ /^## 2\. Active Fleet Roster([ \t]|$)/) { roster++; section=1 }
    else section=0
    if ($0 ~ /^## 1\. Spec-to-Cell Coverage Matrix[ \t]*$/) section=2
    if ($0 ~ /^## 3\. Formal-Method QA/) { formal++; section=3 }
    if ($0 ~ /^## 4\. Ordered Backfill Queue/) { queue++; section=4 }
    if ($0 ~ /^## 5\. Heartbeat, Stall Recovery & Exit Gates/) { gates++; section=5 }
    next
  }
  section==2 && /^\|/ && $0 !~ /^\|[ \t]*(Requirement|:?-+)/ {covered++}
  section==3 && /^- / {formal_entries++}
  section==4 && /^\|/ && $0 !~ /^\|[ \t]*(Task|:?-+)/ {queue_entries++}
  section==5 && /^- / {exit_checks++}
  /^- \*\*Workspace Root:\*\*/ {
    roots++; field=$0; sub(/^- \*\*Workspace Root:\*\*[ \t]*/, "", field)
    if (trim(field) !~ /^\//) bad=1
    else print "R\t" trim(field)
  }
  /^- \*\*Frozen Paths:\*\*/ {
    frozen++; field=$0; sub(/^- \*\*Frozen Paths:\*\*[ \t]*/, "", field)
    if (trim(field)=="") bad=1
    else print "F\t" trim(field)
  }
  /^- \*\*Host Budget:\*\*/ {
    if (match($0, /RAM free [1-9][0-9]* MiB/)) ram=substr($0,RSTART+9,RLENGTH-13)+0
    if (match($0, /disk free [1-9][0-9]* GiB/)) disk=substr($0,RSTART+10,RLENGTH-14)+0
    budget++
  }
  /^- \*\*Standing Rules:\*\*/ {
    if ($0 ~ /tokenoptimizer/ && $0 ~ /<= *2 idle/ && $0 ~ /5-minute heartbeat/ && $0 ~ /30-minute hang/) rules++
  }
  /^- \*\*Gameplan JSON SHA-256:\*\*/ {
    pins++; field=$0; sub(/^- \*\*Gameplan JSON SHA-256:\*\*[ \t]*/, "", field)
    if (trim(field)=="") bad=1
    else print "P\t" trim(field)
  }
  section==1 && /^\|/ {
    if ($0 ~ /^\|[ \t]*Cell[ \t]*\|/) {header++; next}
    if ($0 ~ /^\|[ \t]*:?-+/) next
    if (split($0, col, "|")!=8) {bad=1; next}
    id=trim(col[2]); role=trim(col[3]); paths=trim(col[4]); cap=trim(col[5])
    if (id !~ /^[A-Za-z0-9_.-]+$/ || seen[id]++ ||
        paths=="" || cap !~ /^[1-9][0-9]*$/ || trim(col[6])=="" || trim(col[7])=="") {
      bad=1; next
    }
    if (role=="coordinator") coordinators++
    else if (role=="warden") {wardens++; if(paths!="none") bad=1}
    else if (role=="worker") workers++
    else {bad=1; next}
    caps+=cap
    print "W\t" id "\t" role "\t" paths "\t" cap
  }
  END {
    if (bad || coverage!=1 || roster!=1 || formal!=1 || queue!=1 || gates!=1 ||
        roots!=1 || frozen!=1 || budget!=1 || rules!=1 || pins!=1 || header!=1 ||
        covered<1 || formal_entries<1 || queue_entries<1 || exit_checks<1 ||
        ram<=0 || disk<50 || caps>ram*0.75 ||
        coordinators!=1 || wardens!=1 || workers<1) exit 1
  }
' <<< "$clean") || fail 'missing sections, invalid fleet roster, or host budget exceeded'

base=$(awk -F '\t' '$1=="R" {print $2}' <<< "$rows")
root=$(realpath -e -- "$base") || fail "unavailable workspace root: $base"
[[ -d "$root" ]] || fail "workspace root is not a directory: $root"
if (( $# == 3 )); then
  [[ $(realpath -e -- "$3") == "$root" ]] || fail 'workspace root argument differs from the plan'
fi

normalize_path() {
  local raw=$1 part normalized= prefix=$root
  local -a parts
  raw=${raw#"${raw%%[![:space:]]*}"}
  raw=${raw%"${raw##*[![:space:]]}"}
  if [[ $raw == \`*\` ]]; then raw=${raw:1:${#raw}-2}; fi
  [[ "$raw" =~ ^[A-Za-z0-9._/-]+$ && "$raw" != /* ]] ||
    fail "expected a portable workspace-relative path: $raw"
  IFS=/ read -r -a parts <<< "$raw"
  for part in "${parts[@]}"; do
    case "$part" in ''|.) continue ;; ..|*.) fail "unsafe path component: $raw" ;; esac
    [[ ! -e "$prefix" || -d "$prefix" ]] || fail "non-directory path ancestor: $prefix"
    prefix="$prefix/$part"
    [[ ! -L "$prefix" ]] || fail "symlink in write or freeze claim: $prefix"
    normalized="${normalized:+$normalized/}$part"
  done
  [[ -n "$normalized" ]] || fail "root write or freeze claim: $raw"
  printf '%s\n' "$normalized"
}

normalize_list() {
  local paths=$1 part normalized
  local -a list
  if [[ $paths == none ]]; then return 0; fi
  [[ $paths != *, && $paths != ,* ]] || fail "empty path in list: $paths"
  IFS=, read -r -a list <<< "$paths"
  for part in "${list[@]}"; do
    normalized=$(normalize_path "$part") || exit 1
    printf '%s\n' "$normalized"
  done
}

overlaps() {
  local a=${1,,} b=${2,,}
  [[ "$a" == "$b" || "$a" == "$b/"* || "$b" == "$a/"* ]]
}

declare -a owners=() paths=() frozen=()
md_roster=()
pin=
while IFS=$'\t' read -r kind a b c d; do
  case "$kind" in
    F)
      norm=$(normalize_list "$a") || exit 1
      if [[ -n "$norm" ]]; then mapfile -t frozen <<< "$norm"; fi
      ;;
    P) pin=$a ;;
    W)
      norm=$(normalize_list "$c") || exit 1
      md_roster+=("$a"$'\t'"$b"$'\t'"$d")
      if [[ -n "$norm" ]]; then
        while IFS= read -r path; do
          owners+=("$a")
          paths+=("$path")
          md_roster+=("$a"$'\t'"$path")
        done <<< "$norm"
      fi
      ;;
  esac
done <<< "$rows"
for i in "${!paths[@]}"; do
  for frozen_path in "${frozen[@]}"; do
    if overlaps "${paths[i]}" "$frozen_path"; then fail "write claim overlaps frozen tree: ${paths[i]} and $frozen_path"; fi
  done
  for (( j=i+1; j<${#paths[@]}; j++ )); do
    if [[ ${owners[i]} != "${owners[j]}" ]] && overlaps "${paths[i]}" "${paths[j]}"; then
      fail "overlapping owners ${owners[i]}:${paths[i]} and ${owners[j]}:${paths[j]}"
    fi
  done
done

if [[ -e "$twin" || -L "$twin" || $# -ge 2 || "$pin" != none ]]; then
  [[ -r "$twin" && -f "$twin" && ! -L "$twin" ]] || fail "unreadable or aliased JSON companion: $twin"
  command -v jq >/dev/null || fail 'jq is required for the JSON companion'
  [[ $(wc -c < "$twin") -le 65536 ]] || fail 'JSON companion exceeds 65536 bytes'
  raw=$(cat -- "$twin" && printf '\034') || fail 'cannot read JSON companion'
  raw=${raw%$'\034'}
  digest=$(printf '%s' "$raw" | sha256sum)
  [[ $pin =~ ^[0-9a-f]{64}$ && ${digest%% *} == "$pin" && $(sha256sum < "$twin") == "$digest" ]] ||
    fail 'JSON companion SHA-256 does not match'
  jq -e 'type=="object" and (.schema=="selune-coordinator-gameplan/1" or .schema=="selune-coordinator-gameplan/2") and
    (.cells|type=="array") and (.tasks|type=="array") and (.frozen_paths|type=="array")' <<< "$raw" >/dev/null ||
    fail 'invalid JSON companion shape'
  machine_rows=$(jq -er '.cells[] | [.id,.role,.memory_cap_mb] | @tsv' <<< "$raw") || fail 'invalid JSON roster'
  json_roster=()
  while IFS= read -r row; do json_roster+=("$row"); done <<< "$machine_rows"
  machine_paths=$(jq -r '.cells[] as $cell | $cell.write_paths[] | [$cell.id,.] | @tsv' <<< "$raw") || fail 'invalid JSON cell paths'
  if [[ -n "$machine_paths" ]]; then
    while IFS=$'\t' read -r id path; do
      norm=$(normalize_path "$path") || exit 1
      json_roster+=("$id"$'\t'"$norm")
    done <<< "$machine_paths"
  fi
  [[ $(printf '%s\n' "${md_roster[@]}" | sort) == "$(printf '%s\n' "${json_roster[@]}" | sort)" ]] ||
    fail 'Markdown roster and JSON companion differ'
  machine_frozen=$(jq -r '.frozen_paths[] | [.] | @tsv' <<< "$raw")
  json_frozen=()
  if [[ -n "$machine_frozen" ]]; then
    while IFS= read -r path; do json_frozen+=("$(normalize_path "$path")") || exit 1; done <<< "$machine_frozen"
  fi
  [[ $(printf '%s\n' "${frozen[@]}" | sort) == "$(printf '%s\n' "${json_frozen[@]}" | sort)" ]] ||
    fail 'Markdown and JSON freeze claims differ'
  machine_tasks=$(jq -r '.tasks[] | select(.status != "done" and .status != "failed") | .write_paths[] | [.] | @tsv' <<< "$raw") || fail 'invalid JSON task paths'
  if [[ -n "$machine_tasks" ]]; then
    while IFS= read -r path; do
      norm=$(normalize_path "$path") || exit 1
      for frozen_path in "${frozen[@]}"; do
        if overlaps "$norm" "$frozen_path"; then fail "task path overlaps frozen tree: $norm and $frozen_path"; fi
      done
    done <<< "$machine_tasks"
  fi
  if jq -e '.warden_armed_tick0 == true' <<< "$raw" >/dev/null; then
    receipt="$(dirname -- "$twin")/tick0-receipt.json"
    [[ -r "$receipt" && -f "$receipt" && ! -L "$receipt" ]] || fail 'armed Warden needs tick0-receipt.json beside the companion'
    receipt_json=$(cat -- "$receipt" && printf '\034') || fail 'cannot read Tick-0 receipt'
    receipt_json=${receipt_json%$'\034'}
    recorded=$(printf '%s' "$receipt_json" | sha256sum)
    expected=$(jq -er '.tick0_receipt_sha256' <<< "$raw") || fail 'missing Tick-0 digest'
    [[ ${recorded%% *} == "$expected" && $(sha256sum < "$receipt") == "$recorded" ]] ||
      fail 'Tick-0 receipt SHA-256 does not match'
    jq -e --argjson gp "$raw" '
      (.schema=="selune-coordinator-tick0/1" or .schema=="selune-coordinator-tick0/2") and
      .ok==true and .run_id==$gp.run_id and
      (.observed_at_s|type=="number" and floor==. and .>=0) and
      .observed_at_s <= $gp.last_heartbeat_s and
      (.warden_id as $id | any($gp.cells[]; .id==$id and .role=="warden"))
    ' <<< "$receipt_json" >/dev/null || fail 'Tick-0 receipt has the wrong run, Warden, or timestamp'
    tick0_schema=$(jq -r '.schema' <<< "$receipt_json")
    if [[ $tick0_schema == "selune-coordinator-tick0/1" ]]; then
      # /1 carries no Warden result. Accept it for fleets armed before /2, with no gate credit.
      [[ ${GAMEPLAN_LINT_REQUIRE_TICK0_V2:-0} == 1 ]] &&
        fail 'Tick-0 receipt is legacy /1; re-arm with selune-coordinator-tick0/2 (GAMEPLAN_LINT_REQUIRE_TICK0_V2=1)'
      printf 'GAMEPLAN_LINT_WARN tick0 receipt is legacy /1: not bound to a Warden tick, no gate credit\n' >&2
    else
      # /2 binds the baseline to the bytes of a real Warden tick report and its verdict.
      jq -e '
        (.warden_tick|type=="object") and
        (.warden_tick.path|type=="string" and length>0) and
        (.warden_tick.sha256|type=="string" and test("^[0-9a-f]{64}$")) and
        (.warden_tick.gate_pass==true) and
        (.warden_tick.critical==0) and (.warden_tick.high==0) and
        (.warden_tick.scope|type=="string" and length>0) and
        (.warden_tick.tree|type=="string" and test("^[0-9a-f]{40,64}$"))
      ' <<< "$receipt_json" >/dev/null ||
        fail 'Tick-0 /2 receipt needs warden_tick {path, sha256, gate_pass=true, critical=0, high=0, scope, tree}'
      tick_path=$(jq -r '.warden_tick.path' <<< "$receipt_json")
      [[ $tick_path == /* ]] || tick_path="$(dirname -- "$receipt")/$tick_path"
      [[ -r "$tick_path" && -f "$tick_path" && ! -L "$tick_path" ]] || fail "Tick-0 Warden report is missing: $tick_path"
      tick_sha=$(sha256sum < "$tick_path")
      [[ ${tick_sha%% *} == "$(jq -r '.warden_tick.sha256' <<< "$receipt_json")" ]] ||
        fail 'Tick-0 Warden report SHA-256 does not match the receipt'
      jq -e --argjson r "$receipt_json" '
        .schema=="selune.warden.tick.v1" and
        .gate_pass==true and .gate_pass==$r.warden_tick.gate_pass and
        (.counts.critical|type=="number") and .counts.critical==$r.warden_tick.critical and
        (.counts.high|type=="number") and .counts.high==$r.warden_tick.high and
        ((.scope // "all")==$r.warden_tick.scope) and
        ((.host.dirty_count // -1)==0)
      ' "$tick_path" >/dev/null || fail 'Tick-0 receipt verdict differs from its Warden report, or the report is not a clean native tick'
      # Bind the report's time to the receipt and its checkout to the recorded tree.
      tick_ts=$(jq -r '.timestamp_utc // empty' "$tick_path")
      tick_s=$(date -u -d "$tick_ts" +%s 2>/dev/null) || fail 'Tick-0 Warden report has no parseable timestamp_utc'
      obs_s=$(jq -r '.observed_at_s' <<< "$receipt_json")
      (( tick_s <= obs_s + 300 && obs_s - tick_s <= 900 )) ||
        fail 'Tick-0 Warden report time is more than 15 minutes from the receipt observed_at_s'
      tick_root=$(jq -r '.repo_root // empty' "$tick_path")
      tick_head=$(jq -r '.host.git_head // empty' "$tick_path")
      [[ -n $tick_root && -n $tick_head ]] || fail 'Tick-0 Warden report lacks repo_root or host.git_head'
      if [[ -d $tick_root ]]; then
        live_tree=$(git -C "$tick_root" rev-parse --verify -q "$tick_head^{tree}") ||
          fail "Tick-0 Warden head $tick_head does not resolve in $tick_root"
        [[ $live_tree == "$(jq -r '.warden_tick.tree' <<< "$receipt_json")" ]] ||
          fail 'Tick-0 receipt tree differs from the tree of the Warden report head'
      else
        fail "Tick-0 Warden root $tick_root is not on this host; run lint where the tree can be re-derived"
      fi
    fi
  fi
  selune=./bin/selune
  if [[ -n ${COORDINATOR_BIN:-} ]]; then
    [[ -x "$COORDINATOR_BIN" ]] || fail "unavailable standalone coordinator: $COORDINATOR_BIN"
    "$COORDINATOR_BIN" lint --json "$raw" || fail 'native coordinator rejected the JSON companion'
  elif [[ -x "$selune" ]]; then
    if help=$("$selune" coordinator --help 2>&1); then
      [[ "$help" == *coordinator* && "$help" == *lint* ]] || fail 'unexpected Selune coordinator help output'
      "$selune" coordinator lint --json "$raw" || fail 'native coordinator rejected the JSON companion'
    elif [[ "$help" == *"Unknown command: coordinator"* || "$help" == *"unknown command: coordinator"* || "$help" == *"unknown command 'coordinator'"* || "$help" == *"Unknown subcommand: coordinator"* || "$help" == *"unknown subcommand: coordinator"* ]]; then
      if jq -e '.schema=="selune-coordinator-gameplan/2"' <<< "$raw" >/dev/null; then fail 'function reservations require native coordinator lint'; fi
      printf 'GAMEPLAN_LINT=STATIC_ONLY native coordinator is absent\n'
    else
      printf '%s\n' "$help" >&2
      fail 'Selune coordinator could not start'
    fi
  else
    if jq -e '.schema=="selune-coordinator-gameplan/2"' <<< "$raw" >/dev/null; then fail 'function reservations require native coordinator lint'; fi
      printf 'GAMEPLAN_LINT=STATIC_ONLY native coordinator is absent\n'
  fi
else
  printf 'GAMEPLAN_LINT=STATIC_ONLY JSON companion is absent\n'
fi
printf 'GAMEPLAN_LINT=PASS file=%s\n' "$plan"
