#!/usr/bin/env bash
# bootstrap.sh: single canonical entrypoint for the bootstrap skill.
# Modes: plan (default, zero persistent writes), status, up (provision & verify), teardown.
# Never invokes sudo. Writes persistent artifacts only on WORK_ROOT (/mnt/d on odin)
# and disposable temp work only on RAM scratch (/mnt/ai-scratch or /tmp/bootstrap-tmp).
set -euo pipefail
export LC_ALL=C

SCRIPT_DIR="$(cd -- "$(dirname -- "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
SKILL_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
# shellcheck source=../hosts/odin.conf
[ -f "$SKILL_DIR/hosts/odin.conf" ] && source "$SKILL_DIR/hosts/odin.conf"

MODE="plan"
if [ $# -gt 0 ]; then
  case "$1" in
    plan|status|up|teardown) MODE="$1"; shift ;;
  esac
fi

TARGET=""
GOAL=""
SELUNE_ROOT=""
CELLS="${DEFAULT_CELLS:-10}"
RAMDISK_GIB="${RAMDISK_SIZE_GIB:-16}"
WORKSPACE="${DEFAULT_WORKSPACE:-ws-selune}"
RUN_DIR=""
GOLDEN_BUILD=""
DEEP_DB=0
SKIP_DOCTOR=0
SKIP_WARDEN=0
HYDRATE=0
ISSUE_LEASE=0
APPLY_TEARDOWN=0

usage() {
  cat <<'EOF'
Usage: bootstrap.sh [plan|status|up|teardown] [OPTIONS]

Options:
  --target PATH          Target repository path (default: current git root)
  --goal TEXT            Optional objective (without goal, provisions cells and holds dispatch)
  --selune-root DIR      Selune checkout containing ./bin/selune
  --cells N              Requested cell count (default: 10 on odin)
  --ramdisk-gib N        Dreamscape ramdisk size in GiB (default: 16)
  --workspace WS         Active Dreamscape workspace (default: ws-selune)
  --run DIR              Explicit run directory (for status, resume, or teardown)
  --golden-build DIR     Optional golden build directory for cells create-batch
  --deep-db              Run PRAGMA integrity_check + foreign_key_check
  --hydrate              Attempt Dreamscape context hydrate when noswap tmpfs is live
  --issue-lease          Issue lead freshness lease after DB verification
  --skip-doctor          Skip slow ./bin/selune doctor (fast local checks only)
  --skip-warden          Skip Warden Tick-0 arming (diagnostic runs only)
  --apply                Execute teardown (teardown mode defaults to --dry-run)
  -h, --help             Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --target) TARGET="$2"; shift 2 ;;
    --goal) GOAL="$2"; shift 2 ;;
    --selune-root) SELUNE_ROOT="$2"; shift 2 ;;
    --cells) CELLS="$2"; shift 2 ;;
    --ramdisk-gib) RAMDISK_GIB="$2"; shift 2 ;;
    --workspace) WORKSPACE="$2"; shift 2 ;;
    --run) RUN_DIR="$2"; shift 2 ;;
    --golden-build) GOLDEN_BUILD="$2"; shift 2 ;;
    --deep-db) DEEP_DB=1; shift ;;
    --hydrate) HYDRATE=1; shift ;;
    --issue-lease) ISSUE_LEASE=1; shift ;;
    --skip-doctor) SKIP_DOCTOR=1; shift ;;
    --skip-warden) SKIP_WARDEN=1; shift ;;
    --apply) APPLY_TEARDOWN=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) printf 'bootstrap: unknown argument: %s\n' "$1" >&2; exit 2 ;;
  esac
done

if [ "$MODE" = "teardown" ]; then
  [ -n "$RUN_DIR" ] || { printf 'bootstrap teardown: --run DIR is required\n' >&2; exit 2; }
  TD_ARGS=(--run "$RUN_DIR")
  [ "$APPLY_TEARDOWN" -eq 1 ] && TD_ARGS+=(--apply) || TD_ARGS+=(--dry-run)
  exec "$SCRIPT_DIR/teardown.sh" "${TD_ARGS[@]}"
fi

# Resolve target safely (never auto-select an exclusive peer worktree).
if [ -z "$TARGET" ]; then
  CAND="$(git rev-parse --show-toplevel 2>/dev/null || echo "$PWD")"
  if [ "$CAND" = "${EXCLUSIVE_PEER_PATHS:-}" ]; then
    printf 'bootstrap: refusing to auto-select exclusive peer worktree %s (pass --target explicitly if intended)\n' "$CAND" >&2
    exit 1
  fi
  TARGET="$CAND"
fi

if [ -z "$SELUNE_ROOT" ]; then
  if [ -x "$TARGET/bin/selune" ]; then
    SELUNE_ROOT="$TARGET"
  elif [ -x "$HOME/code/selune-sf110/bin/selune" ]; then
    SELUNE_ROOT="$HOME/code/selune-sf110"
  elif [ -x "$HOME/code/selune/bin/selune" ]; then
    SELUNE_ROOT="$HOME/code/selune"
  fi
fi

# Source agent-env.sh first, then pin disposable scratch to RAM disk.
# shellcheck source=/dev/null
[ -r "$HOME/.config/ai-scratch/agent-env.sh" ] && source "$HOME/.config/ai-scratch/agent-env.sh" 2>/dev/null || true

RUN_ID="bootstrap-$(date -u +%Y%m%d-%H%M%S)"
RESUMED="no"
if [ -n "$RUN_DIR" ] && [ -f "$RUN_DIR/bootstrap-state.json" ]; then
  RESUMED="yes"
  RUN_ID="$(jq -r '.run_id // empty' "$RUN_DIR/bootstrap-state.json")"
elif [ -z "$RUN_DIR" ]; then
  RUN_DIR="${WORK_ROOT:-/mnt/d/sf-swarm/bootstrap-project}/runs/$RUN_ID"
fi

# Choose verified RAM scratch directory (0700, non-symlink).
SCRATCH_TIER="tmp-fallback"
SCRATCH_PARENT="${TMP_SCRATCH_BASE:-/tmp/bootstrap-tmp}"
if mountpoint -q "${RAMDISK_MOUNT:-/mnt/ai-scratch}" 2>/dev/null; then
  RPCT="$(df --output=pcent "${RAMDISK_MOUNT:-/mnt/ai-scratch}" 2>/dev/null | tail -n 1 | tr -dc '0-9')"
  if [ -w "${RAMDISK_MOUNT:-/mnt/ai-scratch}" ] && [ "${RPCT:-100}" -lt 80 ]; then
    SCRATCH_TIER="ramdisk"
    SCRATCH_PARENT="${RAMDISK_MOUNT:-/mnt/ai-scratch}/tmp"
  fi
fi

# Create a fresh private probe directory for plan/status so live run scratch is never reused or deleted.
CREATED_PROBE_DIR=""
mkdir -p "$SCRATCH_PARENT"
if [ "$MODE" = "plan" ] || [ "$MODE" = "status" ]; then
  SCRATCH_DIR="$(mktemp -d "${SCRATCH_PARENT}/probe.XXXXXX")"
  chmod 0700 "$SCRATCH_DIR"
  CREATED_PROBE_DIR="$SCRATCH_DIR"
else
  SCRATCH_DIR="$SCRATCH_PARENT/$RUN_ID"
  if [ ! -e "$SCRATCH_DIR" ]; then
    mkdir -m 0700 "$SCRATCH_DIR"
  elif [ -L "$SCRATCH_DIR" ] || [ "$(stat -c %u "$SCRATCH_DIR")" != "$(id -u)" ]; then
    printf 'bootstrap: unsafe scratch dir %s\n' "$SCRATCH_DIR" >&2
    exit 1
  fi
fi
export TMPDIR="$SCRATCH_DIR"
export SQLITE_TMPDIR="$SCRATCH_DIR"

# 1. Run preflight
PRE_ARGS=(--target "$TARGET" --cells "$CELLS" --ramdisk-gib "$RAMDISK_GIB")
[ -n "$SELUNE_ROOT" ] && PRE_ARGS+=(--selune-root "$SELUNE_ROOT")
[ "$SKIP_DOCTOR" -eq 1 ] && PRE_ARGS+=(--skip-doctor)
PRE_FILE="$SCRATCH_DIR/preflight.json"
PRE_RC=0
"$SCRIPT_DIR/preflight.sh" "${PRE_ARGS[@]}" --out "$PRE_FILE" >/dev/null || PRE_RC=$?

# 2. Run DB & Dreamscape 16 GiB ramdisk preflight
DB_ARGS=(--workspace "$WORKSPACE" --mount "${RAMDISK_MOUNT:-/mnt/ai-scratch}" --size-gib "$RAMDISK_GIB")
[ -n "$SELUNE_ROOT" ] && DB_ARGS+=(--selune-root "$SELUNE_ROOT")
[ "$DEEP_DB" -eq 1 ] && DB_ARGS+=(--deep)
[ "$HYDRATE" -eq 1 ] && [ "$MODE" = "up" ] && DB_ARGS+=(--hydrate)
[ "$ISSUE_LEASE" -eq 1 ] && [ "$MODE" = "up" ] && DB_ARGS+=(--issue-lease --session "$RUN_ID")
[ -f "$RUN_DIR/cells/registry.db" ] && DB_ARGS+=(--cells-registry "$RUN_DIR/cells/registry.db")
DB_FILE="$SCRATCH_DIR/databases.json"
DB_RC=0
"$SCRIPT_DIR/db_preflight.sh" "${DB_ARGS[@]}" --out "$DB_FILE" >/dev/null || DB_RC=$?

# Extract summary metrics for ready report.
PRE_VERDICT="$(jq -r '.verdict' "$PRE_FILE")"
DB_VERDICT="$(jq -r '.verdict' "$DB_FILE")"
RAM_STATE="$(jq -r '.ramdisk.state' "$DB_FILE")"
RAM_VERDICT="$(jq -r '.ramdisk.verdict' "$DB_FILE")"
RAM_REG="$(jq -r '.ramdisk.registry' "$DB_FILE")"
OWNER_ACT="$(jq -r '.ramdisk.owner_action' "$DB_FILE")"
BOOT_ID="$(jq -r '.boot_id' "$PRE_FILE" | cut -c1-8)"
PROVISION_MAX="$(jq -r '.admission.provision_max' "$PRE_FILE")"
HOT_WORKERS="$(jq -r '.admission.hot_workers' "$PRE_FILE")"

WARDEN_VERDICT="unknown"
WARDEN_TICK="none"
WARDEN_CRIT=0
WARDEN_HIGH=0
WARDEN_TIMER_STR="skipped"
CELLS_VERDICT="unknown"
CELLS_PROV=0
CANARY_VERDICT="unknown"
DISPATCH_STATE="hold"

# 3. Execute provisioning only in "up" mode and when blocking preflight passed.
if [ "$MODE" = "up" ]; then
  if [ "$PRE_RC" -ne 0 ] || [ "$DB_RC" -ne 0 ]; then
    printf 'BOOTSTRAP BLOCKED run=%s preflight=%s databases=%s\n' "$RUN_ID" "$PRE_VERDICT" "$DB_VERDICT" >&2
    cat "$PRE_FILE" >&2
    cat "$DB_FILE" >&2
    exit 1
  fi
  case "$RUN_DIR" in
    /mnt/d|/mnt/d/*) mountpoint -q /mnt/d || { printf 'bootstrap: /mnt/d not mounted\n' >&2; exit 1; } ;;
  esac
  mkdir -p "$RUN_DIR/warden" "$RUN_DIR/logs"
  cp "$PRE_FILE" "$RUN_DIR/preflight.json"
  cp "$DB_FILE" "$RUN_DIR/databases.json"

  # Warden Tick 0 (target must already be clean).
  if [ "$SKIP_WARDEN" -eq 0 ] && [ -n "$SELUNE_ROOT" ] && [ -x "$SELUNE_ROOT/bin/selune" ]; then
    WSCOPE="project"
    [ "$(readlink -f "$TARGET")" = "$(readlink -f "$SELUNE_ROOT")" ] && WSCOPE="all"
    WLOG="$RUN_DIR/warden/WARDEN-LOG.md"
    WTICK="$RUN_DIR/warden/tick0.json"
    "$SELUNE_ROOT/bin/selune" warden init --root "$TARGET" --log "$WLOG" --session "$RUN_ID" >/dev/null
    "$SELUNE_ROOT/bin/selune" warden tick --root "$TARGET" --log "$WLOG" --scope "$WSCOPE" --json --append > "$WTICK"
    WARDEN_TICK="$WTICK"
    WARDEN_CRIT="$(jq -r '.counts.critical // 0' "$WTICK")"
    WARDEN_HIGH="$(jq -r '.counts.high // 0' "$WTICK")"
    if jq -e '.gate_pass == true and .counts.critical == 0 and .counts.high == 0' "$WTICK" >/dev/null 2>&1; then
      WARDEN_VERDICT="passed"
      WTICK_SHA="$(sha256sum "$WTICK" | awk '{print $1}')"
      WTREE="$(git -C "$TARGET" rev-parse HEAD^{tree} 2>/dev/null || echo unknown)"
      jq -n \
        --arg run_id "$RUN_ID" \
        --argjson obs "$(date +%s)" \
        --arg path "$WTICK" \
        --arg sha "$WTICK_SHA" \
        --arg scope "$WSCOPE" \
        --arg tree "$WTREE" \
        '{schema:"selune-coordinator-tick0/2",run_id:$run_id,warden_id:"warden",observed_at_s:$obs,ok:true,
          warden_tick:{path:$path,sha256:$sha,gate_pass:true,critical:0,high:0,scope:$scope,tree:$tree}}' \
        > "$RUN_DIR/tick0-receipt.json"
    else
      WARDEN_VERDICT="failed"
    fi
  fi

  # Hold cell provisioning whenever Warden Tick 0 failed or was skipped.
  if [ "$WARDEN_VERDICT" != "passed" ]; then
    CELLS_VERDICT="unknown"
    DISPATCH_STATE="hold"
  elif [ "$PROVISION_MAX" -gt 0 ] && [ -n "$SELUNE_ROOT" ] && [ -x "$SELUNE_ROOT/bin/selune" ]; then
    LC_ARGS=(--selune-root "$SELUNE_ROOT" --target "$TARGET" --run "$RUN_DIR" --count "$PROVISION_MAX" --scratch "$SCRATCH_DIR" --apply)
    [ -n "$GOLDEN_BUILD" ] && LC_ARGS+=(--golden-build "$GOLDEN_BUILD")
    [ -n "$GOAL" ] && [ "$HOT_WORKERS" -gt 0 ] && LC_ARGS+=(--goal "$GOAL")
    CELLS_OUT="$RUN_DIR/cells.json"
    if "$SCRIPT_DIR/launch_cells.sh" "${LC_ARGS[@]}" > "$CELLS_OUT"; then
      CELLS_VERDICT="passed"
      CELLS_PROV="$(jq -r '.provisioned' "$CELLS_OUT")"
      CANARY_VERDICT="$(jq -r '.canary_verdict' "$CELLS_OUT")"
      # launch_cells.sh provisions and drafts briefs only; dispatch stays hold until manual/lead launch.
      DISPATCH_STATE="$(jq -r '.dispatch // "hold"' "$CELLS_OUT")"
    else
      CELLS_VERDICT="failed"
    fi
  fi

  # Write durable journal on /mnt/d (zero secrets, zero recalled text).
  jq -n \
    --arg schema "selune-bootstrap/1" \
    --arg run_id "$RUN_ID" \
    --arg boot_id "$BOOT_ID" \
    --arg selune_root "${SELUNE_ROOT:-none}" \
    --arg target "$TARGET" \
    --arg run_dir "$RUN_DIR" \
    --arg cells_root "$RUN_DIR/cells" \
    --arg scratch_dir "$SCRATCH_DIR" \
    --arg scratch_tier "$SCRATCH_TIER" \
    --arg ramdisk_mount "${RAMDISK_MOUNT:-/mnt/ai-scratch}" \
    --arg ramdisk_state "$RAM_STATE" \
    --arg warden_verdict "$WARDEN_VERDICT" \
    --arg cells_verdict "$CELLS_VERDICT" \
    --argjson cells_provisioned "$CELLS_PROV" \
    --argjson hot_workers "$HOT_WORKERS" \
    '{
      schema: $schema,
      run_id: $run_id,
      boot_id: $boot_id,
      selune_root: $selune_root,
      target: $target,
      run_dir: $run_dir,
      cells_root: $cells_root,
      scratch_dir: $scratch_dir,
      scratch_tier: $scratch_tier,
      ramdisk_mount: $ramdisk_mount,
      ramdisk_state: $ramdisk_state,
      warden_verdict: $warden_verdict,
      cells_verdict: $cells_verdict,
      cells_provisioned: $cells_provisioned,
      hot_workers: $hot_workers
    }' > "$RUN_DIR/bootstrap-state.json"
fi

# 4. Print compact ready report (<= 16 lines).
STATUS_BANNER="READY"
if [ "$PRE_RC" -ne 0 ] || [ "$DB_RC" -ne 0 ] || [ "$WARDEN_VERDICT" = "failed" ] || [ "$CELLS_VERDICT" = "failed" ]; then
  STATUS_BANNER="BLOCKED"
elif [ "$RAM_STATE" != "mounted" ]; then
  STATUS_BANNER="DEGRADED"
fi

DS_ACTIVE_OK="$(jq '[.databases[] | select(.family=="dreamscape" and .blocking==true and .verdict=="passed")] | length' "$DB_FILE")"
DS_ACTIVE_TOT="$(jq '[.databases[] | select(.family=="dreamscape" and .blocking==true)] | length' "$DB_FILE")"
DS_OPT_OK="$(jq '[.databases[] | select(.family=="dreamscape" and .blocking==false and .verdict=="passed")] | length' "$DB_FILE")"
DS_OPT_UNK="$(jq '[.databases[] | select(.family=="dreamscape" and .blocking==false and .verdict=="unknown")] | length' "$DB_FILE")"
DBOS_OK="$(jq '[.databases[] | select(.family=="dbos" and .verdict=="passed")] | length' "$DB_FILE")"
DBOS_SVC="$(jq -r '.dbos_service' "$DB_FILE")"
REG_V="$(jq -r '([.databases[] | select(.family=="cells")][0].verdict) // "unknown"' "$DB_FILE")"

RECEIPT_LINE="none (ephemeral probe cleaned)"
if [ "$MODE" = "up" ]; then
  RECEIPT_LINE="$RUN_DIR/bootstrap-state.json"
elif [ "$MODE" = "status" ] && [ -f "$RUN_DIR/bootstrap-state.json" ]; then
  RECEIPT_LINE="$RUN_DIR/bootstrap-state.json"
fi

cat <<EOF
BOOTSTRAP ${STATUS_BANNER} mode=${MODE} run=${RUN_ID} target=${TARGET} resumed=${RESUMED}
skills:     tokenoptimizer,moonbit,coordinator,warden
disk:       $(jq -r '.disk.root_verdict' "$PRE_FILE")  root=$(jq -r '.disk.root_avail_gib' "$PRE_FILE")G (STOP=50G, flag=$(jq -r 'if .disk.stop_present then "present" else "absent" end' "$PRE_FILE")) work=$(jq -r '.disk.work_mount' "$PRE_FILE") ($(jq -r '.disk.work_avail_gib' "$PRE_FILE")G, $(jq -r '.disk.work_fstype' "$PRE_FILE"))
scratch:    passed  dir=$([ -n "$CREATED_PROBE_DIR" ] && echo "ephemeral(cleaned)" || echo "$SCRATCH_DIR") tier=${SCRATCH_TIER} boot_id=${BOOT_ID}
toolchain:  $(jq -r '.toolchain.verdict' "$PRE_FILE")  moonc=$(jq -r '.toolchain.moonc_version' "$PRE_FILE") vendor=$(jq -r '.toolchain.vendor_verdict' "$PRE_FILE") doctor_t1=$(jq -r '.toolchain.doctor_tier1_verdict' "$PRE_FILE") tokopt=$(jq -r '.toolchain.tokopt_gate_verdict' "$PRE_FILE")
tier2:      $(jq -r '.tier2.verdict' "$PRE_FILE")  available=$(jq -r '.tier2.available | join(",")' "$PRE_FILE") missing=$(jq -r '.tier2.missing | join(",")' "$PRE_FILE")
ramdisk:    ${RAM_VERDICT}  state=${RAM_STATE} size_gib=${RAMDISK_GIB} mount=${RAMDISK_MOUNT:-/mnt/ai-scratch} registry=${RAM_REG}
databases:  ${DB_VERDICT}  active=${DS_ACTIVE_OK}/${DS_ACTIVE_TOT} (${WORKSPACE}, hydrated=$(jq -r '.hydration.hydrated' "$DB_FILE"), cutover=$(jq -r '.cutover' "$DB_FILE")) optional_ok=${DS_OPT_OK} optional_unknown=${DS_OPT_UNK} dbos=${DBOS_OK}/3 (svc=${DBOS_SVC}) registry=${REG_V}
lease:      $(jq -r '.lease.verdict' "$DB_FILE")  session=$(jq -r '.lease.session' "$DB_FILE") budget=8192
warden:     ${WARDEN_VERDICT}  tick0=${WARDEN_TICK} critical=${WARDEN_CRIT} high=${WARDEN_HIGH} timer=${WARDEN_TIMER_STR}
cells:      ${CELLS_VERDICT}  provisioned=${CELLS_PROV}/${CELLS} max_cells=${PROVISION_MAX} hot_workers=${HOT_WORKERS} canary=${CANARY_VERDICT} dispatch=${DISPATCH_STATE}
manual:     gameplan+write_paths, coordinator lint, fleet_live_check, staggered worker dispatch
receipts:   ${RECEIPT_LINE}
owner-act:  ${OWNER_ACT}
teardown:   ${SCRIPT_DIR}/teardown.sh --run ${RUN_DIR} --apply
EOF

# Remove only the private probe directory created by this plan/status invocation.
if [ -n "$CREATED_PROBE_DIR" ] && [ -d "$CREATED_PROBE_DIR" ]; then
  rm -rf -- "${CREATED_PROBE_DIR:?}"
fi
[ "$STATUS_BANNER" != "BLOCKED" ]
