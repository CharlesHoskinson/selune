#!/usr/bin/env bash
# db_preflight.sh: verify Dreamscape 16 GiB ramdisk (kernel truth) and probe all
# three SQLite families read-only (Dreamscape workspaces, DBOS observe-only, Cells registry).
# Optional --hydrate (only on live noswap tmpfs + no v0.3 cutover) and --issue-lease.
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd -- "$(dirname -- "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
SKILL_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../hosts/odin.conf
[ -f "$SKILL_DIR/hosts/odin.conf" ] && source "$SKILL_DIR/hosts/odin.conf"

SELUNE_ROOT=""
WORKSPACE="${DEFAULT_WORKSPACE:-ws-selune}"
MOUNT="${RAMDISK_MOUNT:-/mnt/ai-scratch}"
SIZE_GIB="${RAMDISK_SIZE_GIB:-16}"
STATE_DIR="${DREAMSCAPE_STATE_DIR:-${DREAMSCAPE_STATE_DIR_DEFAULT:-$HOME/.local/share/dreamscape}}"
CELLS_REGISTRY=""
DEEP=0
DO_HYDRATE=0
DO_LEASE=0
SESSION_ID=""
OUT_FILE=""

usage() {
  cat <<'EOF'
Usage: db_preflight.sh [--selune-root DIR] [--workspace WS] [--mount PATH] [--size-gib N]
                       [--state-dir DIR] [--cells-registry FILE] [--deep]
                       [--hydrate] [--issue-lease --session SID] [--out FILE]
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --selune-root) SELUNE_ROOT="$2"; shift 2 ;;
    --workspace) WORKSPACE="$2"; shift 2 ;;
    --mount) MOUNT="$2"; shift 2 ;;
    --size-gib) SIZE_GIB="$2"; shift 2 ;;
    --state-dir) STATE_DIR="$2"; shift 2 ;;
    --cells-registry) CELLS_REGISTRY="$2"; shift 2 ;;
    --deep) DEEP=1; shift ;;
    --hydrate) DO_HYDRATE=1; shift ;;
    --issue-lease) DO_LEASE=1; shift ;;
    --session) SESSION_ID="$2"; shift 2 ;;
    --out) OUT_FILE="$2"; shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'db_preflight: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

command -v jq >/dev/null 2>&1 || { printf 'db_preflight: jq is required\n' >&2; exit 2; }
command -v sqlite3 >/dev/null 2>&1 || { printf 'db_preflight: sqlite3 is required\n' >&2; exit 2; }

if [ -z "$SELUNE_ROOT" ]; then
  if [ -x "$PWD/bin/selune" ]; then
    SELUNE_ROOT="$PWD"
  elif [ -x "$HOME/code/selune-sf110/bin/selune" ]; then
    SELUNE_ROOT="$HOME/code/selune-sf110"
  fi
fi

# Direct SQLite temporary spill to RAM scratch, never /.
PROBE_TMP="$(mktemp -d "${TMPDIR:-/tmp}/bs-db.XXXXXX")"
cleanup_db_tmp() {
  if [ -n "${PROBE_TMP:-}" ] && [ -d "$PROBE_TMP" ]; then
    rm -rf -- "${PROBE_TMP:?}"
  fi
}
trap cleanup_db_tmp EXIT
export SQLITE_TMPDIR="$PROBE_TMP"

probe_sqlite_ro() {
  local family="$1" label="$2" db="$3" blocking="$4"
  if [ ! -e "$db" ]; then
    jq -nc --arg f "$family" --arg l "$label" --arg p "$db" --argjson b "$blocking" \
      '{family:$f,label:$l,path:$p,blocking:$b,verdict:"unknown",detail:"absent"}'
    return 0
  fi
  if [ ! -r "$db" ]; then
    jq -nc --arg f "$family" --arg l "$label" --arg p "$db" --argjson b "$blocking" \
      '{family:$f,label:$l,path:$p,blocking:$b,verdict:"tool-error",detail:"unreadable"}'
    return 0
  fi
  local sql="PRAGMA quick_check; SELECT count(*) FROM sqlite_master;"
  local mode_label="quick"
  if [ "$DEEP" -eq 1 ]; then
    sql="PRAGMA integrity_check; PRAGMA foreign_key_check; SELECT count(*) FROM sqlite_master;"
    mode_label="deep"
  fi
  local out="" rc=0
  out="$(timeout 120 sqlite3 -readonly -cmd '.timeout 5000' "file:${db}?mode=ro" "$sql" 2>&1)" || rc=$?
  local verdict="failed"
  local detail=""
  if [ "$rc" -eq 124 ]; then
    verdict="timeout"
    detail="probe exceeded 120s"
  elif [ "$rc" -ne 0 ]; then
    verdict="tool-error"
    detail="$(printf '%s' "$out" | head -n 1)"
  else
    local first_line last_line
    first_line="$(printf '%s\n' "$out" | head -n 1)"
    last_line="$(printf '%s\n' "$out" | tail -n 1)"
    if [ "$first_line" = "ok" ] && [[ "$last_line" =~ ^[1-9][0-9]*$ ]]; then
      verdict="passed"
      detail="check=${mode_label} tables=${last_line}"
    else
      verdict="failed"
      detail="$(printf '%s' "$out" | tr '\n' ' ' | cut -c1-160)"
    fi
  fi
  local fstype
  fstype="$(findmnt -n -o FSTYPE -T "$db" 2>/dev/null | head -n 1 || echo unknown)"
  jq -nc --arg f "$family" --arg l "$label" --arg p "$db" --argjson b "$blocking" \
    --arg v "$verdict" --arg d "$detail" --arg fs "$fstype" \
    '{family:$f,label:$l,path:$p,fstype:$fs,blocking:$b,verdict:$v,detail:$d}'
}

# 1. Dreamscape 16 GiB ramdisk kernel verification
MOUNT_STATE="plan-only"
RAMDISK_VERDICT="unsupported"
NOSWAP="false"
MOUNT_FSTYPE="none"
MOUNT_PCT=0
MOUNT_DEV=""
PARENT_DEV="$(stat -c %d "$(dirname -- "$MOUNT")" 2>/dev/null || echo 0)"
REG_STATUS="absent"
OWNER_CMD="sudo mount -t tmpfs -o size=${SIZE_GIB}G,noswap,mode=0700,uid=$(id -u),gid=$(id -g) tmpfs ${MOUNT}"

if [ -d "$MOUNT" ]; then
  MOUNT_DEV="$(stat -c %d "$MOUNT" 2>/dev/null || echo 0)"
fi
if [ -f "$STATE_DIR/mount_registry.json" ]; then
  REG_DEV="$(jq -r --arg m "$MOUNT" '.entries[]? | select(.mount_path==$m) | .expected_dev_id // empty' "$STATE_DIR/mount_registry.json" 2>/dev/null | head -n 1 || true)"
  if [ -n "$REG_DEV" ]; then
    if [ "$MOUNT_DEV" = "$REG_DEV" ] && [ "$MOUNT_DEV" != "$PARENT_DEV" ]; then
      REG_STATUS="match"
    else
      REG_STATUS="stale"
    fi
  fi
fi

if mountpoint -q "$MOUNT" 2>/dev/null && [ "$MOUNT_DEV" != "$PARENT_DEV" ]; then
  MOUNT_FSTYPE="$(findmnt -n -o FSTYPE "$MOUNT" 2>/dev/null | head -n 1 || echo unknown)"
  MOUNT_OPTS="$(findmnt -n -o OPTIONS "$MOUNT" 2>/dev/null | head -n 1 || true)"
  MOUNT_PCT="$(df --output=pcent "$MOUNT" 2>/dev/null | tail -n 1 | tr -dc '0-9')"
  MOUNT_PCT="${MOUNT_PCT:-100}"
  case ",$MOUNT_OPTS," in
    *,noswap,*) NOSWAP="true" ;;
  esac
  if [ "$MOUNT_FSTYPE" = "tmpfs" ] && [ "$NOSWAP" = "true" ] && [ -w "$MOUNT" ] && [ "$MOUNT_PCT" -lt 80 ]; then
    MOUNT_STATE="mounted"
    RAMDISK_VERDICT="passed"
    OWNER_CMD="none"
  else
    MOUNT_STATE="mismatch"
    RAMDISK_VERDICT="failed"
  fi
fi

# Check v0.3.0 cutover marker before running legacy Dreamscape commands.
CUTOVER="none"
if [ -e "$STATE_DIR/format_version.v030.marker" ]; then
  CUTOVER="v030-active"
fi

# Capture plan-only dreamscape setup output when unmounted (never runs mount(2)).
# Keep stdout and stderr separate: RC3 error JSON lands on stderr under .error.code.
SETUP_CODE="not-run"
if [ "$MOUNT_STATE" != "mounted" ] && [ -n "$SELUNE_ROOT" ] && [ -x "$SELUNE_ROOT/bin/selune" ]; then
  DS_STDOUT="$PROBE_TMP/ds_setup.out"
  DS_STDERR="$PROBE_TMP/ds_setup.err"
  DS_RC=0
  timeout 30 "$SELUNE_ROOT/bin/selune" dreamscape setup --size-gib "$SIZE_GIB" --mount "$MOUNT" --dry-run --json >"$DS_STDOUT" 2>"$DS_STDERR" || DS_RC=$?
  SETUP_CODE="$(jq -r 'if .owner_action_required == true then "OWNER_ACTION_REQUIRED" else (.mode // .code // empty) end' "$DS_STDOUT" 2>/dev/null || true)"
  if [ -z "$SETUP_CODE" ]; then
    SETUP_CODE="$(jq -r '.error.code // .code // empty' "$DS_STDERR" 2>/dev/null || true)"
  fi
  [ -z "$SETUP_CODE" ] && SETUP_CODE="exit-${DS_RC}"
fi

# 2. Probe all 3 SQLite families read-only
RESULTS_FILE="$PROBE_TMP/results.jsonl"
: > "$RESULTS_FILE"

# Family 1: Dreamscape workspace DBs (always include the selected --workspace)
WS_LIST=()
SELECTED_SEEN=0
if [ -f "$STATE_DIR/workspace_registry.json" ]; then
  while IFS= read -r ws; do
    if [ -n "$ws" ]; then
      WS_LIST+=("$ws")
      [ "$ws" = "$WORKSPACE" ] && SELECTED_SEEN=1
    fi
  done < <(jq -r '.entries[]?.workspace_id // empty' "$STATE_DIR/workspace_registry.json" 2>/dev/null || true)
fi
if [ "$SELECTED_SEEN" -eq 0 ]; then
  WS_LIST+=("$WORKSPACE")
fi
for ws in "${WS_LIST[@]}"; do
  is_active="false"
  [ "$ws" = "$WORKSPACE" ] && is_active="true"
  probe_sqlite_ro "dreamscape" "${ws}/authority.sqlite" "$STATE_DIR/workspaces/${ws}/authority.sqlite" "$is_active" >> "$RESULTS_FILE"
  probe_sqlite_ro "dreamscape" "${ws}/kg.sqlite" "$STATE_DIR/workspaces/${ws}/kg.sqlite" "$is_active" >> "$RESULTS_FILE"
done

# Family 2: DBOS SQLite DBs (observe-only)
DBOS_SVC="$(systemctl --user is-active agenda-dbos.service 2>/dev/null || true)"
[ -z "$DBOS_SVC" ] && DBOS_SVC="inactive"
for dbf in workflows.sqlite agenda.sqlite agenda-state.sqlite; do
  probe_sqlite_ro "dbos" "$dbf" "$STATE_DIR/dbos/$dbf" "false" >> "$RESULTS_FILE"
done

# Family 3: Cells registry.db (two-phase)
if [ -n "$CELLS_REGISTRY" ]; then
  probe_sqlite_ro "cells" "registry.db" "$CELLS_REGISTRY" "true" >> "$RESULTS_FILE"
fi

# Evaluate blocking DB results BEFORE any requested hydration or lease action.
DBS_JSON="$(jq -s '.' "$RESULTS_FILE")"
BLOCKING_BAD="$(printf '%s' "$DBS_JSON" | jq '[.[] | select(.blocking == true and .verdict != "passed")] | length')"
OPTIONAL_OK="$(printf '%s' "$DBS_JSON" | jq '[.[] | select(.blocking == false and .verdict == "passed")] | length')"
OPTIONAL_UNKNOWN="$(printf '%s' "$DBS_JSON" | jq '[.[] | select(.blocking == false and .verdict == "unknown")] | length')"
OPTIONAL_FAILED="$(printf '%s' "$DBS_JSON" | jq '[.[] | select(.blocking == false and (.verdict == "failed" or .verdict == "timeout" or .verdict == "tool-error"))] | length')"

# 3. Optional hydration & lead recall lease (strictly gated on blocking checks + live noswap mount)
HYDRATED="no"
HYDRATE_VERDICT="unknown"
if [ "$DO_HYDRATE" -eq 1 ]; then
  if [ "$BLOCKING_BAD" -gt 0 ]; then
    HYDRATE_VERDICT="failed"
  elif [ "$MOUNT_STATE" != "mounted" ]; then
    HYDRATE_VERDICT="unsupported"
  elif [ "$CUTOVER" = "v030-active" ]; then
    HYDRATE_VERDICT="unsupported"
  elif [ -n "$SELUNE_ROOT" ] && [ -x "$SELUNE_ROOT/bin/selune" ]; then
    if timeout 60 "$SELUNE_ROOT/bin/selune" dreamscape context hydrate --workspace "$WORKSPACE" --mount "$MOUNT" --json >/dev/null 2>&1; then
      HYDRATED="yes"
      HYDRATE_VERDICT="passed"
    else
      HYDRATE_VERDICT="failed"
    fi
  else
    HYDRATE_VERDICT="tool-error"
  fi
fi

LEASE_VERDICT="unknown"
if [ "$DO_LEASE" -eq 1 ]; then
  if [ "$BLOCKING_BAD" -gt 0 ]; then
    LEASE_VERDICT="failed"
  elif [ "$CUTOVER" = "v030-active" ]; then
    LEASE_VERDICT="unsupported"
  elif [ "$MOUNT_STATE" != "mounted" ] || [ "$HYDRATED" != "yes" ]; then
    # Require kernel-verified noswap mount and successful hydration before issuing a lease.
    LEASE_VERDICT="unsupported"
  elif [ -z "$SESSION_ID" ]; then
    LEASE_VERDICT="tool-error"
  elif [ -n "$SELUNE_ROOT" ] && [ -x "$SELUNE_ROOT/bin/selune" ]; then
    if timeout 60 "$SELUNE_ROOT/bin/selune" dreamscape context recall --workspace "$WORKSPACE" --budget 8192 --issue-lease --session "$SESSION_ID" --json >/dev/null 2>&1; then
      LEASE_VERDICT="passed"
    else
      LEASE_VERDICT="failed"
    fi
  else
    LEASE_VERDICT="tool-error"
  fi
fi

# Compute overall DB verdict: fail closed on any bad blocking DB or failed/unmet requested action.
DB_OVERALL="passed"
[ "$BLOCKING_BAD" -gt 0 ] && DB_OVERALL="failed"
if [ "$DO_HYDRATE" -eq 1 ] && [ "$HYDRATE_VERDICT" != "passed" ]; then
  DB_OVERALL="failed"
fi
if [ "$DO_LEASE" -eq 1 ] && [ "$LEASE_VERDICT" != "passed" ]; then
  DB_OVERALL="failed"
fi

JSON_OUT="$(jq -n \
  --arg schema "bootstrap-databases/1" \
  --arg workspace "$WORKSPACE" \
  --arg state_dir "$STATE_DIR" \
  --arg cutover "$CUTOVER" \
  --arg mount "$MOUNT" \
  --argjson size_gib "$SIZE_GIB" \
  --arg mount_state "$MOUNT_STATE" \
  --arg ramdisk_verdict "$RAMDISK_VERDICT" \
  --arg mount_fstype "$MOUNT_FSTYPE" \
  --argjson noswap "$NOSWAP" \
  --argjson mount_pct "$MOUNT_PCT" \
  --arg reg_status "$REG_STATUS" \
  --arg setup_code "$SETUP_CODE" \
  --arg owner_cmd "$OWNER_CMD" \
  --arg dbos_svc "$DBOS_SVC" \
  --arg hydrated "$HYDRATED" \
  --arg hydrate_verdict "$HYDRATE_VERDICT" \
  --arg lease_verdict "$LEASE_VERDICT" \
  --arg session_id "${SESSION_ID:-none}" \
  --arg db_overall "$DB_OVERALL" \
  --argjson blocking_bad "$BLOCKING_BAD" \
  --argjson optional_ok "$OPTIONAL_OK" \
  --argjson optional_unknown "$OPTIONAL_UNKNOWN" \
  --argjson optional_failed "$OPTIONAL_FAILED" \
  --argjson databases "$DBS_JSON" \
  '{
    schema: $schema,
    workspace: $workspace,
    state_dir: $state_dir,
    cutover: $cutover,
    ramdisk: {
      mount: $mount,
      size_gib: $size_gib,
      state: $mount_state,
      verdict: $ramdisk_verdict,
      fstype: $mount_fstype,
      noswap: $noswap,
      used_pct: $mount_pct,
      registry: $reg_status,
      setup_code: $setup_code,
      owner_action: $owner_cmd
    },
    hydration: {
      hydrated: $hydrated,
      verdict: $hydrate_verdict
    },
    lease: {
      session: $session_id,
      budget: 8192,
      verdict: $lease_verdict
    },
    dbos_service: $dbos_svc,
    summary: {
      blocking_bad: $blocking_bad,
      optional_ok: $optional_ok,
      optional_unknown: $optional_unknown,
      optional_failed: $optional_failed
    },
    verdict: $db_overall,
    databases: $databases
  }')"

if [ -n "$OUT_FILE" ]; then
  mkdir -p "$(dirname -- "$OUT_FILE")"
  printf '%s\n' "$JSON_OUT" > "$OUT_FILE"
fi
printf '%s\n' "$JSON_OUT"
[ "$DB_OVERALL" = "passed" ]
